"""Pedestrian routes (life.bin graph + trails patches as assembled by owlib.nav) against solids, drawn walls, ledges and drawn floor.
Walkers use terrain height only (cl_folk.gd:390 _y), so solids above the terrain are walked through.
python nav.py  -> cache/nav.npz, totals"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../../.."))      # 默认查自己所在的工程
from gnd import *
import cols
from stand import surf, solve, walk0, UPL
ST = .5


def samples():
    n = ow.nav(); p = n["xz"]; a, b = n["frm"], n["to"]
    k = a < b
    a, b, kind = a[k], b[k], n["kind"][k]
    L = np.linalg.norm(p[b] - p[a], axis=1); m = np.maximum(1, np.ceil(L / ST).astype(int))
    e = np.repeat(np.arange(len(L)), m); q = np.arange(len(e)) - np.repeat(np.cumsum(m) - m, m)
    t = (q + .5) / m[e]
    xz = p[a[e]] + (p[b[e]] - p[a[e]]) * t[:, None]
    d = (p[b[e]] - p[a[e]]) / np.maximum(L[e], 1e-6)[:, None]
    return e, t, xz, d, L, kind, a, b, p


def wall_hits(x, z, g, rad=.25, lo=.6, hi=1.5, skip=()):
    """drawn steep surfaces between g+lo and g+hi within rad: layer index or -1"""
    C = .25
    x0, z0 = x.min() - 2, z.min() - 2; nx = int((x.max() - x0) / C) + 12
    key = lambda i, j: j.astype(np.int64) * nx + i
    out = np.full(len(x), -1, np.int16); wid = np.full(len(x), -1, np.int32)
    i0, j0 = np.floor((x - x0) / C).astype(int), np.floor((z - z0) / C).astype(int)
    off = [(a, b) for a in range(-1, 2) for b in range(-1, 2) if np.hypot(a, b) * C <= rad + .01]
    for li, nm in enumerate(cols.LAY):
        if nm in skip:
            continue
        c = cols.get(nm)
        ci, cj = np.floor((c["x"] - x0) / C).astype(int), np.floor((c["z"] - z0) / C).astype(int)
        k = (ci >= 0) & (cj >= 0) & (ci < nx)
        kk = key(ci[k], cj[k]); o = np.argsort(kk, kind="stable"); kk = kk[o]; L, Hh, I = c["lo"][k][o], c["hi"][k][o], c["id"][k][o]
        for a, b in off:
            q = key(i0 + a, j0 + b)
            s, e = np.searchsorted(kk, q), np.searchsorted(kk, q, side="right")
            cnt = e - s; w = np.nonzero(cnt)[0]
            if not len(w):
                continue
            r = np.repeat(w, cnt[w]); f = np.repeat(s[w], cnt[w]) + np.arange(cnt[w].sum()) - np.repeat(np.cumsum(cnt[w]) - cnt[w], cnt[w])
            h = (L[f] < g[r] + hi) & (Hh[f] > g[r] + lo)
            r, f = r[h], f[h]
            n = out[r] < 0
            out[r[n]] = li; wid[r[n]] = I[f[n]]
    return out, wid


if __name__ == "__main__":
    e, t, xz, d, L, kind, a, b, p = samples()
    x, z = xz.T
    g = walk0(x, z)
    say("edges", len(L), "km", round(L.sum() / 1000, 1), "samples", len(x))
    y, who = ow.solid_top(x, z, g + 1.6)
    bl = y > g + 1.2           # a wall for a body
    deck = (y > g + .15) & ~bl     # stands lower than the solid it walks on
    y2, w2 = ow.solid_top(x, z, g + 1.0)
    # body band: any solid whose range covers g+0.9
    ins = np.array(ow.solid_inside(x, g + .9, z)).astype(str) != ""
    same = np.r_[False, e[1:] == e[:-1]]
    step = np.r_[0, np.abs(np.diff(g))]; gap = np.r_[1, np.linalg.norm(np.diff(xz, axis=0), axis=1)]
    led = same & (step > .35) & (step / np.maximum(gap, .05) > .8)
    say("in solid", int(bl.sum()), "body inside solid", int(ins.sum()), "solid 0.15..1.2 over walked height", int(deck.sum()), "ledge", int(led.sum()))
    for nm, k in (("blocked", bl), ("inside", ins), ("deck", deck)):
        print("   ", nm, dict(zip(*[q.tolist() for q in np.unique(np.asarray(who)[k], return_counts=True)])), "edges", len(np.unique(e[k])))
    print("    ledge edges", len(np.unique(e[led])))
    wl, wi = wall_hits(x, z, g)
    k = wl >= 0
    say("drawn wall within 0.25 m of the line", int(k.sum()), {cols.LAY[q]: int(c) for q, c in zip(*np.unique(wl[k], return_counts=True))}, "edges", len(np.unique(e[k])))
    np.savez_compressed(CD + "nav.npz", e=e, t=t, x=x, z=z, g=g, top=y, who=np.asarray(who).astype(str), bl=bl, ins=ins, deck=deck, led=led, step=step, wl=wl, wi=wi, kind=kind, a=a, b=b)
