"""Shared helpers of the clearance audit (key: clear). Reads the offline world model ../lib/owlib.py, writes only into this folder.
tri_box      : exact triangle / oriented box test (separating axes)
sweep_hits   : every drawn triangle that enters a chain of oriented boxes, scene loaded tile by tile
group        : hits -> one row per owner (layer, block, instance)"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
import sys; sys.dont_write_bytecode = True
import os, json, numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "lib"))
import owlib as ow

WALLS = ("city_bld", "hero")


def tri_box(T, c, A, h):
    """T (K,3,3) world triangles, c (K,3), A (K,3,3) box axes as rows, h (K,3) half sizes -> bool (K)"""
    L = np.einsum('kij,kaj->kia', T - c[:, None], A)
    lo, hi = L.min(1), L.max(1)
    ok = ((lo <= h) & (hi >= -h)).all(1)
    i = np.flatnonzero(ok)
    if not len(i): return ok
    L, H = L[i], h[i]
    e = np.stack([L[:, 1] - L[:, 0], L[:, 2] - L[:, 1], L[:, 0] - L[:, 2]], 1)
    n = np.cross(e[:, 0], e[:, 1])
    g = np.abs((n * L[:, 0]).sum(1)) <= (H * np.abs(n)).sum(1) + 1e-9
    for k in range(3):
        for a in range(3):
            u = np.zeros((len(L), 3)); b, d = (a + 1) % 3, (a + 2) % 3
            u[:, b], u[:, d] = -e[:, k, d], e[:, k, b]
            p = np.einsum('kij,kj->ki', L, u); r = (H * np.abs(u)).sum(1) + 1e-9
            g &= (p.min(1) <= r) & (p.max(1) >= -r)
    ok[i] = g
    return ok


def box_frame(s, y0=None, y1=None):
    """solid rows (N,9) -> centre (N,3), axes (N,3,3) (along, up, across), half (N,3); sloped tops use the mean top"""
    s = np.asarray(s, float); t = (s[:, 6] + s[:, 7]) * .5
    c = np.stack([s[:, 0], (t + s[:, 8]) * .5, s[:, 1]], 1)
    z = np.zeros(len(s)); o = np.ones(len(s))
    A = np.stack([np.stack([s[:, 2], z, s[:, 3]], 1), np.stack([z, o, z], 1), np.stack([-s[:, 3], z, s[:, 2]], 1)], 1)
    return c, A, np.stack([s[:, 4], (t - s[:, 8]) * .5, s[:, 5]], 1)


def sheared(s):
    """solid rows -> frames whose 'along' axis follows the slope of the top (for long sloped decks and train bodies).
    half height is the vertical half thickness, floor and roof are parallel (bottom column = lowest point)"""
    s = np.asarray(s, float); dy = (s[:, 7] - s[:, 6]) * .5; hl = s[:, 4]
    th = np.minimum(s[:, 6], s[:, 7]) - s[:, 8]
    t = (s[:, 6] + s[:, 7]) * .5
    c = np.stack([s[:, 0], t - th * .5, s[:, 1]], 1)
    f = np.stack([s[:, 2] * hl, dy, s[:, 3] * hl], 1); l = np.linalg.norm(f, axis=1); f /= l[:, None]
    r = np.stack([-s[:, 3], 0 * dy, s[:, 2]], 1); u = np.cross(r, f); u *= np.sign(u[:, 1])[:, None]
    return c, np.stack([f, u, r], 1), np.stack([l, np.abs(th * .5 * u[:, 1]), s[:, 5]], 1)


def sweep_hits(frames, s, skip=(), only=None, ymin=-1e9, tile=96., drop=None, tiers=("near",), group=8, depth=(0., .1, .3, .8)):
    """frames = (c, A, h) in path order, s = arc length per box. Returns list of dict per hit triangle:
    layer block aux tri(3,3) k0 k1 (first/last box index) deep (largest shrink that still hits)"""
    c, A, h = frames
    r = np.einsum('kij,ki->kj', np.abs(A), h)
    lo, hi = c - r, c + r
    cx = np.floor(c[:, 0] / tile).astype(int); cz = np.floor(c[:, 2] / tile).astype(int)
    out = []
    keys = np.unique(np.stack([cx, cz], 1), axis=0)
    names = [n for n in ow.names(tiers) if n not in skip and (only is None or n in only)]
    for tx, tz in keys:
        I = np.flatnonzero((cx == tx) & (cz == tz))
        bx = (lo[I, 0].min(), lo[I, 2].min(), hi[I, 0].max(), hi[I, 2].max()); y0, y1 = lo[I, 1].min(), hi[I, 1].max()
        for nm in names:
            m = ow.mesh(nm, bx)
            if not len(m): continue
            T = m.tri(); a, b = T.min(1), T.max(1)
            q = np.flatnonzero((a[:, 1] <= y1) & (b[:, 1] >= y0) & (b[:, 1] >= ymin))
            if not len(q): continue
            a, b = a[q], b[q]
            got = {}
            for g in range(0, len(I), group):
                J = I[g:g + group]
                l0, h0 = lo[J].min(0), hi[J].max(0)
                w = np.flatnonzero((a <= h0).all(1) & (b >= l0).all(1))
                if not len(w): continue
                P, K = np.nonzero((a[w][:, None] <= hi[J][None]).all(2) & (b[w][:, None] >= lo[J][None]).all(2))
                if not len(P): continue
                tq, kq = q[w[P]], J[K]
                ok = np.zeros(len(tq), bool); dp = np.zeros(len(tq))
                for j in range(0, len(tq), 200000):
                    v = slice(j, j + 200000); t, k = T[tq[v]].astype(float), kq[v]
                    f = tri_box(t, c[k], A[k], h[k]); ok[v] = f; e = np.zeros(len(t))
                    for d in depth[1:]:
                        z = np.flatnonzero(f & (h[k].min(1) > d))
                        e[z[tri_box(t[z], c[k[z]], A[k[z]], h[k[z]] - d)]] = d
                    dp[v] = e
                for t, k, d in zip(tq[ok], kq[ok], dp[ok]):
                    o = got.get(t)
                    if o is None: got[t] = [k, k, d]
                    else: o[0] = min(o[0], k); o[1] = max(o[1], k); o[2] = max(o[2], d)
            for t, (k0, k1, d) in got.items():
                out.append(dict(layer=nm, block=m.block_name(t), aux=float(m.aux[t]), lay=float(m.lay[t]), tri=T[t].astype(float), s0=float(s[k0]), s1=float(s[k1]), deep=float(d)))
    return out


def group(H, gap=12.):
    """merge hit triangles of one owner (layer, block, aux) whose arc ranges are closer than gap"""
    by = {}
    for q in H: by.setdefault((q["layer"], q["block"], q["aux"]), []).append(q)
    out = []
    for (l, b, a), v in by.items():
        v.sort(key=lambda q: q["s0"]); cur = None
        for q in v:
            if cur is None or q["s0"] > cur["s1"] + gap:
                cur = dict(layer=l, block=b, aux=a, s0=q["s0"], s1=q["s1"], n=0, deep=0., lo=q["tri"].min(0), hi=q["tri"].max(0), lays=set()); out.append(cur)
            cur["s1"] = max(cur["s1"], q["s1"]); cur["n"] += 1; cur["deep"] = max(cur["deep"], q["deep"]); cur["lays"].add(q["lay"])
            cur["lo"] = np.minimum(cur["lo"], q["tri"].min(0)); cur["hi"] = np.maximum(cur["hi"], q["tri"].max(0))
    return sorted(out, key=lambda q: q["s0"])


def r2(v): return [round(float(x), 2) for x in np.atleast_1d(v)]


def save(name, rows):
    with open(os.path.join(HERE, name), "w", encoding="utf-8") as f: json.dump(rows, f, ensure_ascii=False, indent=1)
