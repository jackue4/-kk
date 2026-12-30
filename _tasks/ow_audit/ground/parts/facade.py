"""Drawn facades of the ordinary buildings (city_bld) against their 1 m collision footprint (bid map).
For every wall column 1.2 m above the ground outside: signed distance from the drawn wall to the footprint edge.
 out > 0 : wall drawn outside the collision (walk-through strip between drawn wall and collision), in < 0: collision outside the drawn wall (invisible wall)
python facade.py [n]   -> cache/facade.npz + totals"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
import cv2, cols
S = 4       # sub cells per metre


def run():
    G = ow.grid(); bid = G["bid"] if isinstance(G, dict) else G.bid
    H = 1024
    m = ow.layer("city_bld")
    f, a = m.face(); T = m.tri()
    k = (np.abs(f[:, 1]) < .3) & (a > .01)
    T, f, ids = T[k], f[k], m.aux[k].astype(int)
    # wall segments: bottom edge = two extreme points along the horizontal tangent
    t = np.stack([-f[:, 2], f[:, 0]], 1); t /= np.linalg.norm(t, axis=1)[:, None]
    P = T[:, :, [0, 2]]; d = (P * t[:, None]).sum(2)
    i0, i1 = d.argmin(1), d.argmax(1); r = np.arange(len(T))
    A, B = P[r, i0], P[r, i1]
    key = np.round(np.c_[ids, A, B], 2); _, u = np.unique(key, axis=0, return_index=True)
    A, B, f, ids = A[u], B[u], f[u], ids[u]
    L = np.linalg.norm(B - A, axis=1); n = np.maximum(1, np.ceil(L / .5).astype(int))
    w = np.repeat(np.arange(len(L)), n); q = np.arange(len(w)) - np.repeat(np.cumsum(n) - n, n)
    x, z = (A[w] + (B - A)[w] * ((q + .5) / n[w])[:, None]).T
    nx, nz, ids = f[w, 0], f[w, 2], ids[w]; ln = (L / n)[w]
    # only samples that face open ground: 0.3 m outside is no other building of the drawn mesh -> use bid of a point 0.3 out and 6 out
    b = ow.buildings()
    out = np.full(len(x), np.nan)
    # march inwards from the drawn wall until the building's own footprint cell is met (max 6 m), or outwards when already inside
    s = np.arange(0, 6.01, .1)
    done = np.zeros(len(x), bool)
    own0 = ow.bid_at(x - nx * .02, z - nz * .02) == ids
    for v in s:
        h = ow.bid_at(x - nx * (v + .02), z - nz * (v + .02)) == ids
        w_ = h & ~done & ~own0
        out[w_] = v; done |= w_
    for v in s:
        h = ow.bid_at(x + nx * (v + .02), z + nz * (v + .02)) != ids
        w_ = h & ~done & own0
        out[w_] = -v; done |= w_
    g = ow.ground(x + nx * .3, z + nz * .3)
    base = b["base"][ids]
    open_ = (ow.bid_at(x + nx * .3, z + nz * .3) == 0) & (b["top"][ids] > g + 2)
    np.savez_compressed(CD + "facade.npz", x=x, z=z, nx=nx, nz=nz, id=ids, d=out, ln=ln, g=g, open=open_)
    return x, z, ids, out, ln, open_


if __name__ == "__main__":
    x, z, ids, d, ln, op = run()
    far = np.maximum(np.abs(x), np.abs(z)) > 704
    for nm, k in (("|xz|<=704", ~far), ("beyond 704", far)):
        k = k & op
        v = d[k]; l = ln[k]
        say(nm, "wall m", round(l.sum()), "nan", int(np.isnan(v).sum()), "pct", np.nanpercentile(v, [1, 5, 25, 50, 75, 95, 99, 100]).round(2).tolist(),
            {">%.1f" % t: round(100 * l[v > t].sum() / l.sum(), 1) for t in (.5, 1, 1.5, 2, 3)}, {"<-%.1f" % t: round(100 * l[v < -t].sum() / l.sum(), 1) for t in (.5, 1, 2)}, "buildings", len(np.unique(ids[k])))
