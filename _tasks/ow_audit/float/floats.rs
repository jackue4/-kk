// Finds geometry that touches nothing: triangles that share a voxel are one piece, the piece that holds the ground is the world, the rest floats.
//   a layer name ending in + is instanced: all triangles of one instance count as one piece
//   floats <dir> <voxel> <grow> <threads> <layer> <layer> ...   reads <layer>.tri (f32 x9), writes <dir>/comp.bin (u32 piece per triangle, layers in the given order)
use std::sync::{atomic::{AtomicU32, AtomicUsize, Ordering::Relaxed}, Mutex};
fn find(p: &[AtomicU32], mut a: u32) -> u32 {
    loop { let q = p[a as usize].load(Relaxed); if q == a { return a; } let r = p[q as usize].load(Relaxed); if r != q { let _ = p[a as usize].compare_exchange(q, r, Relaxed, Relaxed); } a = q; }
}
fn union(p: &[AtomicU32], a: u32, b: u32) {
    let (mut a, mut b) = (a, b);
    loop { a = find(p, a); b = find(p, b); if a == b { return; } if a < b { std::mem::swap(&mut a, &mut b); }
        if p[a as usize].compare_exchange(a, b, Relaxed, Relaxed).is_ok() { return; } }
}
const TILE: f32 = 32.0;
fn mix(k: u64) -> usize { let k = (k ^ (k >> 32)).wrapping_mul(0x9E3779B97F4A7C15); ((k ^ (k >> 29)).wrapping_mul(0xBF58476D1CE4E5B9) >> 34) as usize }
fn main() {
    let a: Vec<String> = std::env::args().collect();
    let (dir, vox, grow, th) = (&a[1], a[2].parse::<f32>().unwrap(), a[3].parse::<f32>().unwrap(), a[4].parse::<usize>().unwrap());
    let t0 = std::time::Instant::now();
    let mut t: Vec<[f32; 9]> = vec![];
    let mut same: Vec<(usize, Vec<u8>)> = vec![];
    for n in &a[5..] {
        let (n, one) = match n.strip_suffix('+') { Some(q) => (q, true), None => (n.as_str(), false) };
        if one { same.push((t.len(), std::fs::read(format!("{}/{}.grp", dir, n)).unwrap())); }
        let b = std::fs::read(format!("{}/{}.tri", dir, n)).unwrap();
        t.extend(b.chunks_exact(36).map(|c| { let mut r = [0f32; 9]; for k in 0..9 { r[k] = f32::from_le_bytes(c[k * 4..k * 4 + 4].try_into().unwrap()); } r }));
    }
    eprintln!("read {:.1}s", t0.elapsed().as_secs_f32());
    let par: Vec<AtomicU32> = (0..t.len() as u32).map(AtomicU32::new).collect();
    for (o, g) in &same { for i in 1..g.len() / 4 { if g[i * 4..i * 4 + 4] == g[i * 4 - 4..i * 4] { union(&par, (o + i) as u32, (o + i - 1) as u32); } } }
    let mut bins: std::collections::HashMap<(i32, i32), Vec<u32>> = Default::default();
    for (i, r) in t.iter().enumerate() {
        if r.iter().any(|v| !v.is_finite()) { continue; }
        let f = |k: usize| (((r[k].min(r[k + 3]).min(r[k + 6]) - grow) / TILE).floor() as i32, ((r[k].max(r[k + 3]).max(r[k + 6]) + grow) / TILE).floor() as i32);
        let (x, z) = (f(0), f(2));
        for i0 in x.0..=x.1 { for j in z.0..=z.1 { bins.entry((i0, j)).or_default().push(i as u32); } }
    }
    let mut bins: Vec<_> = bins.into_iter().collect();
    bins.sort_by_key(|b| std::cmp::Reverse(b.1.len()));
    eprintln!("bins {:.1}s", t0.elapsed().as_secs_f32());
    let next = AtomicUsize::new(0); let tot = Mutex::new(0usize);
    let m = (TILE / vox).round() as i32;
    std::thread::scope(|s| for _ in 0..th { s.spawn(|| {
        let mut keys: Vec<u64> = vec![]; let mut vals: Vec<u32> = vec![]; let mut used;
        loop {
            let q = next.fetch_add(1, Relaxed); if q >= bins.len() { break; }
            let ((tx, tz), list) = (&bins[q].0, &bins[q].1);
            keys.clear(); keys.resize(1 << 16, u64::MAX); vals.clear(); vals.resize(1 << 16, 0); used = 0usize;
            let lim = [(tx * m, tx * m + m - 1), (i32::MIN, i32::MAX), (tz * m, tz * m + m - 1)];
            for &ti in list {
                let r = &t[ti as usize]; let p = [[r[0], r[1], r[2]], [r[3], r[4], r[5]], [r[6], r[7], r[8]]];
                let e = |i: usize, j: usize| [p[i][0] - p[j][0], p[i][1] - p[j][1], p[i][2] - p[j][2]];
                let (u, v) = (e(1, 0), e(2, 0));
                let n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
                let w = if n[0].abs() > n[1].abs() && n[0].abs() > n[2].abs() { 0 } else if n[1].abs() > n[2].abs() { 1 } else { 2 };
                let (iu, iv) = ((w + 1) % 3, (w + 2) % 3);
                let rng = |k: usize| { let lo = p[0][k].min(p[1][k]).min(p[2][k]) - grow; let hi = p[0][k].max(p[1][k]).max(p[2][k]) + grow;
                    (((lo / vox).floor() as i32).max(lim[k].0), ((hi / vox).floor() as i32).min(lim[k].1), lo, hi) };
                let (ru, rv, rw) = (rng(iu), rng(iv), rng(w));
                let flat = false; if n[w].abs() < 1e-9 { continue; }
                let (gu, gv) = if flat { (0., 0.) } else { (-n[iu] / n[w], -n[iv] / n[w]) };
                let sg = if n[w] < 0. { -1f32 } else { 1f32 };
                let h = vox * 0.5 + grow;
                for cu in ru.0..=ru.1 { for cv in rv.0..=rv.1 {
                    let (x, y) = ((cu as f32 + 0.5) * vox, (cv as f32 + 0.5) * vox);
                    if !flat { let mut out = false;
                        for k in 0..3 { let (a, b) = (&p[k], &p[(k + 1) % 3]);
                            let (ex, ey) = ((b[iu] - a[iu]) * sg, (b[iv] - a[iv]) * sg);
                            let d = ex * (y - a[iv]) - ey * (x - a[iu]);
                            if d < -h * (ex.abs() + ey.abs()) - 1e-7 { out = true; break; } }
                        if out { continue; } }
                    let (mut lo, mut hi) = (rw.2, rw.3);
                    if !flat { let c = p[0][w] + gu * (x - p[0][iu]) + gv * (y - p[0][iv]); let s = h * (gu.abs() + gv.abs()) + grow; lo = lo.max(c - s); hi = hi.min(c + s); }
                    for cw in ((lo / vox).floor() as i32).max(lim[w].0)..=((hi / vox).floor() as i32).min(lim[w].1) {
                        let mut c = [0i32; 3]; c[iu] = cu; c[iv] = cv; c[w] = cw;
                        let key = ((c[0] - tx * m) as u64) << 48 | ((c[2] - tz * m) as u64) << 32 | (c[1] + (1 << 20)) as u32 as u64;
                        let mut s = mix(key) & (keys.len() - 1);
                        loop { if keys[s] == key { union(&par, ti, vals[s]); vals[s] = ti; break; }
                            if keys[s] == u64::MAX { keys[s] = key; vals[s] = ti; used += 1; break; } s = (s + 1) & (keys.len() - 1); }
                        if used * 2 > keys.len() { let (ok, ov) = (std::mem::take(&mut keys), std::mem::take(&mut vals)); let l = ok.len() * 2; keys.resize(l, u64::MAX); vals.resize(l, 0);
                            for i in 0..ok.len() { if ok[i] != u64::MAX { let mut s = mix(ok[i]) & (l - 1); while keys[s] != u64::MAX { s = (s + 1) & (l - 1); } keys[s] = ok[i]; vals[s] = ov[i]; } } }
                    }
                } }
            }
            *tot.lock().unwrap() += used; if q % 1000 == 0 { eprintln!("tile {} of {} tris {} voxels {} at {:.1}s", q, bins.len(), list.len(), used, t0.elapsed().as_secs_f32()); }
        }
    }); });
    let out: Vec<u8> = (0..t.len() as u32).flat_map(|i| find(&par, i).to_le_bytes()).collect();
    std::fs::write(format!("{}/comp.bin", dir), out).unwrap();
    println!("tris {} tiles {} voxels {}", t.len(), bins.len(), tot.lock().unwrap());
}
