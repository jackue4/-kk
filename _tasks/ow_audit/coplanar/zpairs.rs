// Coplanar pair finder for the offline Shibuya model (SCN-11, key "coplanar").
//   zpairs in.bin out.bin tol min_area ray_len threads
// in.bin : u32 n | f32 pos[n][9] | i32 grp[n] (pairs with the same grp >= 0 are skipped) | i32 space[n] | u8 flag[n] (1 pair, 2 blocker, 4 two sided)
//          | f32 own[4] (x0 z0 x1 z1: only overlaps whose centroid lies inside are written)
// out.bin: records of REC f32/u32: a b | centroid 3 | normal of a 3 | area at 6 tolerances | gap of b over a at the centroid | min |gap| | length | width | exposed share | open rays
// Two triangles pair up when their front normals agree within 1 degree, the gap is <= tol somewhere and the overlap there is >= min_area.
use std::collections::HashMap;
use std::io::{Read, Write};
use std::sync::{atomic::{AtomicUsize, Ordering}, Mutex};
type V = [f64; 3];
fn sub(a: V, b: V) -> V { [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
fn dot(a: V, b: V) -> f64 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
fn cross(a: V, b: V) -> V { [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
fn add(a: V, b: V, k: f64) -> V { [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k] }
fn len(a: V) -> f64 { dot(a, a).sqrt() }
const TILE: f64 = 64.0;
const COS1: f64 = 0.99984770;
const TOLS: [f64; 6] = [0.0003, 0.00054, 0.003, 0.006, 0.0268, 0.0536];
struct Tri { p: [V; 3], n: V, area: f64, id: u32, grp: i32, flag: u8, lo: [f32; 3], hi: [f32; 3] }
struct Node { lo: [f32; 3], hi: [f32; 3], a: u32, n: u32 } // n > 0 leaf (a = first), n == 0 inner (children a, a+1)
struct Bvh { nodes: Vec<Node>, ord: Vec<u32> }
fn build(t: &[Tri]) -> Bvh {
    let mut ord: Vec<u32> = (0..t.len() as u32).collect();
    let mut nodes: Vec<Node> = Vec::with_capacity(t.len());
    fn bound(t: &[Tri], o: &[u32]) -> ([f32; 3], [f32; 3]) {
        let mut lo = [f32::MAX; 3]; let mut hi = [f32::MIN; 3];
        for &i in o { for k in 0..3 { lo[k] = lo[k].min(t[i as usize].lo[k]); hi[k] = hi[k].max(t[i as usize].hi[k]); } }
        (lo, hi)
    }
    if t.is_empty() { return Bvh { nodes, ord }; }
    let (lo, hi) = bound(t, &ord);
    nodes.push(Node { lo, hi, a: 0, n: t.len() as u32 });
    let mut stack = vec![0usize];
    while let Some(i) = stack.pop() {
        let (a, n) = (nodes[i].a as usize, nodes[i].n as usize);
        if n <= 6 { continue; }
        // widest axis of the centres, median split
        let mut cl = [f32::MAX; 3]; let mut ch = [f32::MIN; 3];
        for &q in &ord[a..a + n] { let s = &t[q as usize]; for k in 0..3 { let c = s.lo[k] + s.hi[k]; cl[k] = cl[k].min(c); ch[k] = ch[k].max(c); } }
        let ax = (0..3).max_by(|&x, &y| (ch[x] - cl[x]).partial_cmp(&(ch[y] - cl[y])).unwrap()).unwrap();
        if ch[ax] - cl[ax] <= 0.0 { continue; }
        let m = n / 2;
        ord[a..a + n].select_nth_unstable_by(m, |&x, &y| { let (s, u) = (&t[x as usize], &t[y as usize]); (s.lo[ax] + s.hi[ax]).partial_cmp(&(u.lo[ax] + u.hi[ax])).unwrap() });
        let l = nodes.len();
        let (lo, hi) = bound(t, &ord[a..a + m]); nodes.push(Node { lo, hi, a: a as u32, n: m as u32 });
        let (lo, hi) = bound(t, &ord[a + m..a + n]); nodes.push(Node { lo, hi, a: (a + m) as u32, n: (n - m) as u32 });
        nodes[i].a = l as u32; nodes[i].n = 0;
        stack.push(l); stack.push(l + 1);
    }
    Bvh { nodes, ord }
}
fn blocked(b: &Bvh, t: &[Tri], o: V, d: V, l: f64) -> bool {
    let inv = [1.0 / d[0], 1.0 / d[1], 1.0 / d[2]];
    let mut st = [0u32; 64]; let mut sp = 1; st[0] = 0;
    while sp > 0 {
        sp -= 1; let nd = &b.nodes[st[sp] as usize];
        let (mut a, mut e) = (0.0f64, l);
        for k in 0..3 {
            let (x, y) = ((nd.lo[k] as f64 - 1e-4 - o[k]) * inv[k], (nd.hi[k] as f64 + 1e-4 - o[k]) * inv[k]);
            a = a.max(x.min(y)); e = e.min(x.max(y));
        }
        if a > e { continue; }
        if nd.n == 0 { st[sp] = nd.a; st[sp + 1] = nd.a + 1; sp += 2; continue; }
        for &q in &b.ord[nd.a as usize..(nd.a + nd.n) as usize] {
            let s = &t[q as usize];
            if s.flag & 2 == 0 { continue; }
            let c = dot(s.n, d);
            // the viewer sits at the far end: only faces turned to him hide the point
            if c <= 1e-9 && !(s.flag & 4 != 0 && c < -1e-9) { continue; }
            let k = dot(s.n, sub(s.p[0], o)) / c;
            if k <= 0.0 || k > l { continue; }
            let h = add(o, d, k);
            let mut inside = true;
            for j in 0..3 { let e = sub(s.p[(j + 1) % 3], s.p[j]); if dot(cross(s.n, e), sub(h, s.p[j])) > 1e-6 * len(e) { inside = false; break; } }
            if inside { return true; }
        }
    }
    false
}
fn clip(poly: &mut Vec<V>, tmp: &mut Vec<V>, n: V, d: f64) { // keep n.p + d >= 0
    tmp.clear();
    let m = poly.len();
    for i in 0..m {
        let (p, q) = (poly[i], poly[(i + 1) % m]);
        let (s, e) = (dot(n, p) + d, dot(n, q) + d);
        if s >= 0.0 { tmp.push(p); }
        if (s > 0.0 && e < 0.0) || (s < 0.0 && e > 0.0) { tmp.push(add(p, sub(q, p), s / (s - e))); }
    }
    std::mem::swap(poly, tmp);
}
fn area_c(poly: &[V], n: V) -> (f64, V) {
    if poly.len() < 3 { return (0.0, [0.0; 3]); }
    let (mut s, mut c) = (0.0, [0.0; 3]);
    for i in 1..poly.len() - 1 {
        let a = dot(cross(sub(poly[i], poly[0]), sub(poly[i + 1], poly[0])), n) * 0.5;
        s += a;
        for k in 0..3 { c[k] += a * (poly[0][k] + poly[i][k] + poly[i + 1][k]) / 3.0; }
    }
    if s.abs() < 1e-12 { return (0.0, poly[0]); }
    (s.abs(), [c[0] / s, c[1] / s, c[2] / s])
}
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let (tol, amin, rl, thr): (f64, f64, f64, usize) = (a[3].parse().unwrap(), a[4].parse().unwrap(), a[5].parse().unwrap(), a[6].parse().unwrap());
    let mut b = Vec::new(); std::fs::File::open(&a[1]).unwrap().read_to_end(&mut b).unwrap();
    let n = u32::from_le_bytes(b[0..4].try_into().unwrap()) as usize;
    let f = |i: usize| f32::from_le_bytes(b[4 + i * 4..8 + i * 4].try_into().unwrap());
    let g = |i: usize| i32::from_le_bytes(b[4 + i * 4..8 + i * 4].try_into().unwrap());
    let flag = &b[4 + n * 44..4 + n * 45];
    let own: Vec<f64> = (0..4).map(|k| f32::from_le_bytes(b[4 + n * 45 + k * 4..8 + n * 45 + k * 4].try_into().unwrap()) as f64).collect();
    let mar = rl + 0.5;
    let mut tiles: HashMap<(i32, i32, i32), Vec<u32>> = HashMap::new();
    for i in 0..n {
        let x = [f(i * 9), f(i * 9 + 3), f(i * 9 + 6)]; let z = [f(i * 9 + 2), f(i * 9 + 5), f(i * 9 + 8)];
        let mm = |v: [f32; 3]| (v[0].min(v[1]).min(v[2]) as f64, v[0].max(v[1]).max(v[2]) as f64);
        let ((x0, x1), (z0, z1)) = (mm(x), mm(z));
        let sp = g(n * 10 + i);
        let q = |v: f64| (v / TILE).floor() as i32;
        let (ia, ib) = (q((x0 - mar).max(own[0])), q((x1 + mar).min(own[2] - 1e-3)));
        let (ja, jb) = (q((z0 - mar).max(own[1])), q((z1 + mar).min(own[3] - 1e-3)));
        for u in ia..=ib { for w in ja..=jb { tiles.entry((sp, u, w)).or_default().push(i as u32); } }
    }
    let keys: Vec<_> = { let mut k: Vec<_> = tiles.iter().map(|(k, v)| (std::cmp::Reverse(v.len()), *k)).collect(); k.sort(); k.into_iter().map(|q| q.1).collect() };
    let mut dirs: Vec<V> = Vec::new(); // 24 directions, local z = normal
    for (r, m) in [(0.0f64, 1usize), (35.0, 6), (62.0, 8), (80.0, 9)] { for i in 0..m { let (p, t) = (r.to_radians(), (i as f64 + 0.37) / m as f64 * std::f64::consts::TAU); dirs.push([p.sin() * t.cos(), p.sin() * t.sin(), p.cos()]); } }
    let next = AtomicUsize::new(0);
    let out: Mutex<Vec<u8>> = Mutex::new(Vec::new());
    std::thread::scope(|sc| { for _ in 0..thr { sc.spawn(|| loop {
        let ti = next.fetch_add(1, Ordering::Relaxed);
        if ti >= keys.len() { break; }
        let key = keys[ti]; let ids = &tiles[&key];
        let o = [(key.1 as f64 + 0.5) * TILE, 0.0, (key.2 as f64 + 0.5) * TILE];
        let half = TILE * 0.5;
        let mut t: Vec<Tri> = Vec::with_capacity(ids.len());
        for &i in ids {
            let iu = i as usize; let mut p = [[0.0; 3]; 3];
            for j in 0..3 { for k in 0..3 { p[j][k] = f(iu * 9 + j * 3 + k) as f64 - o[k]; } }
            let c = cross(sub(p[2], p[0]), sub(p[1], p[0])); // outward (Godot front faces are clockwise)
            let l = len(c); if l < 2e-6 { continue; }
            let mut lo = [f32::MAX; 3]; let mut hi = [f32::MIN; 3];
            for v in &p { for k in 0..3 { lo[k] = lo[k].min(v[k] as f32); hi[k] = hi[k].max(v[k] as f32); } }
            t.push(Tri { p, n: [c[0] / l, c[1] / l, c[2] / l], area: l * 0.5, id: i, grp: g(n * 9 + iu), flag: flag[iu], lo, hi });
        }
        if t.is_empty() { continue; }
        let bvh = build(&t);
        let mut buf: Vec<u8> = Vec::new();
        let (mut poly, mut tmp): (Vec<V>, Vec<V>) = (Vec::new(), Vec::new());
        for s in &t {
            if s.flag & 1 == 0 || s.area < amin * 0.5 { continue; }
            let e = tol as f32;
            if s.hi[0] < -half as f32 - 0.1 || s.lo[0] > half as f32 + 0.1 || s.hi[2] < -half as f32 - 0.1 || s.lo[2] > half as f32 + 0.1 { continue; }
            let edge: Vec<(V, f64)> = (0..3).map(|j| { let ed = sub(s.p[(j + 1) % 3], s.p[j]); let m = cross(s.n, ed); let l = len(m).max(1e-12); let m = [-m[0] / l, -m[1] / l, -m[2] / l]; (m, -dot(m, s.p[j])) }).collect();
            // orientation: make the three half planes contain the triangle
            let cen = [(s.p[0][0] + s.p[1][0] + s.p[2][0]) / 3.0, (s.p[0][1] + s.p[1][1] + s.p[2][1]) / 3.0, (s.p[0][2] + s.p[1][2] + s.p[2][2]) / 3.0];
            let edge: Vec<(V, f64)> = edge.into_iter().map(|(m, d)| if dot(m, cen) + d < 0.0 { ([-m[0], -m[1], -m[2]], -d) } else { (m, d) }).collect();
            let sd = -dot(s.n, s.p[0]);
            let mut st = vec![0u32];
            while let Some(i) = st.pop() {
                let nd = &bvh.nodes[i as usize];
                if (0..3).any(|k| nd.lo[k] > s.hi[k] + e || nd.hi[k] < s.lo[k] - e) { continue; }
                if nd.n == 0 { st.push(nd.a); st.push(nd.a + 1); continue; }
                for &q in &bvh.ord[nd.a as usize..(nd.a + nd.n) as usize] {
                    let r = &t[q as usize];
                    if r.id <= s.id || r.flag & 1 == 0 || r.area < amin * 0.5 || (r.grp >= 0 && r.grp == s.grp) { continue; }
                    let dn = dot(s.n, r.n);
                    let both = (s.flag | r.flag) & 4 != 0;
                    if !(dn > COS1 || (both && dn < -COS1)) { continue; }
                    if (0..3).any(|k| r.lo[k] > s.hi[k] + e || r.hi[k] < s.lo[k] - e) { continue; }
                    let h = [dot(s.n, r.p[0]) + sd, dot(s.n, r.p[1]) + sd, dot(s.n, r.p[2]) + sd];
                    if h.iter().all(|&x| x > tol) || h.iter().all(|&x| x < -tol) { continue; }
                    poly.clear(); poly.extend_from_slice(&r.p);
                    for (m, d) in &edge { clip(&mut poly, &mut tmp, *m, *d); if poly.len() < 3 { break; } }
                    if poly.len() < 3 { continue; }
                    let mut ar = [0.0f64; 6]; let mut c = [0.0; 3]; let mut full: Vec<V> = Vec::new();
                    for (k, tl) in TOLS.iter().enumerate().rev() {
                        let tl = if k == 5 { tol } else { *tl };
                        clip(&mut poly, &mut tmp, s.n, sd + tl); if poly.len() < 3 { break; }
                        clip(&mut poly, &mut tmp, [-s.n[0], -s.n[1], -s.n[2]], -sd + tl); if poly.len() < 3 { break; }
                        let (x, y) = area_c(&poly, s.n); ar[k] = x;
                        if k == 5 { c = y; full = poly.clone(); if x < amin { break; } }
                        if x < amin * 0.2 { break; }
                    }
                    if ar[5] < amin { continue; }
                    if c[0] < -half || c[0] >= half || c[2] < -half || c[2] >= half { continue; }
                    let w = add(c, o, 1.0);
                    if w[0] < own[0] || w[0] >= own[2] || w[2] < own[1] || w[2] >= own[3] { continue; }
                    let gc = dot(s.n, c) + sd;
                    let gs: Vec<f64> = full.iter().map(|v| dot(s.n, *v) + sd).collect();
                    let (g0, g1) = gs.iter().fold((f64::MAX, f64::MIN), |a, &x| (a.0.min(x), a.1.max(x)));
                    let gmin = if g0 < 0.0 && g1 > 0.0 { 0.0 } else { g0.abs().min(g1.abs()) };
                    let mut ln = 0.0f64; for i in 0..full.len() { for j in 0..i { ln = ln.max(len(sub(full[i], full[j]))); } }
                    // exposure: rays from just above the upper of the two faces
                    let ux = if s.n[0].abs() < 0.9 { cross(s.n, [1.0, 0.0, 0.0]) } else { cross(s.n, [0.0, 0.0, 1.0]) }; let l = len(ux); let ux = [ux[0] / l, ux[1] / l, ux[2] / l]; let uy = cross(s.n, ux);
                    let mut pts = vec![c]; let step = (full.len() / 6).max(1);
                    for v in full.iter().step_by(step) { pts.push(add(c, sub(*v, c), 0.72)); }
                    let (mut ex, mut best) = (0, 0);
                    for p in &pts {
                        let gp = dot(s.n, *p) + sd; let base = add(*p, s.n, -gp + gp.max(0.0) + 0.0012);
                        let mut open = 0;
                        for d in &dirs { let w = add(add([0.0; 3], ux, d[0]), uy, d[1]); let w = add(w, s.n, d[2]); if !blocked(&bvh, &t, base, w, rl) { open += 1; if open >= 6 { break; } } }
                        best = best.max(open); if open >= 2 { ex += 1; }
                    }
                    buf.extend_from_slice(&s.id.to_le_bytes()); buf.extend_from_slice(&r.id.to_le_bytes());
                    let mut put = |x: f64| buf.extend_from_slice(&(x as f32).to_le_bytes());
                    for k in 0..3 { put(w[k]); } for k in 0..3 { put(s.n[k]); } for k in 0..6 { put(ar[k]); }
                    put(gc); put(gmin); put(ln); put(ar[5] / ln.max(1e-9)); put(ex as f64 / pts.len() as f64); put(best as f64);
                }
            }
        }
        out.lock().unwrap().extend_from_slice(&buf);
    }); } });
    let o = out.into_inner().unwrap();
    std::fs::File::create(&a[2]).unwrap().write_all(&o).unwrap();
    println!("tris {} tiles {} pairs {}", n, keys.len(), o.len() / 80);
}
