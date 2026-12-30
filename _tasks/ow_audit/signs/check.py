"""Hero building signs that hide one another.
  python check.py [--out file.json] [--strips]      --strips: also the shop strips (1 m2 or more), slower
big  = flat sign face on a wall of 6 m2 or more (posters, big screens)
over = share of that face covered by other signs standing out of the wall in front of it: blades (faces square to the wall, taken as
       their thickness plus 0.5 m either side, the part you lose when you walk past) and flat signs less than 1.6 m in front of it.
front = share of that face with balconies, slabs, fins, rails or any other part of the building less than 2.5 m in front of it."""
import json, os, sys; sys.dont_write_bytecode = True
os.environ.setdefault("OW_SRC", os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + "/../../.."))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "lib"))
import numpy as np
import owlib as ow


def faces():
    m = ow.layer("hero"); t = m.tri(); lay = np.round(m.lay).astype(int); bid = np.round(m.aux).astype(int)
    k = np.nonzero((lay >= 100) & (lay <= 115))[0]; k = k[:-1][(np.diff(k) == 1)]      # a sign is two neighbouring triangles
    out = []; last = -9
    for a in k:
        if a == last + 1: continue
        p = np.r_[t[a], t[a + 1]].astype(float); n = np.cross(p[1] - p[0], p[2] - p[0]); L = np.linalg.norm(n)
        n2 = np.cross(p[4] - p[3], p[5] - p[3]); L2 = np.linalg.norm(n2)
        if L < 1e-3 or L2 < 1e-3 or abs(L - L2) > .02 * L or n @ n2 < .999 * L * L2 or abs(n[1]) > .2 * L: continue
        last = a; n /= -L; u = np.array([-n[2], 0, n[0]]); u /= np.linalg.norm(u)
        out.append((int(bid[a]), p.mean(0), n, u, np.ptp(p @ u), np.ptp(p[:, 1]), int(lay[a])))
    return out


MIN = 1.0 if "--strips" in sys.argv else 6.0


def front(f):
    """24 x 14 points per big face, looked at square on: is anything of the building in the way?"""
    m = ow.layer("hero"); t = m.tri().astype(float); bid = np.round(m.aux).astype(int); lay = np.round(m.lay).astype(int); lo, hi = t.min(1), t.max(1); out = []
    for b, c, n, u, w, h, _ in f:
        if w * h < MIN or (w * h < 6 and w < 4 * h): continue
        a = c + n * .05; e = c + n * 2.5; ext = abs(u) * w / 2 + np.array([0, h / 2, 0])
        k = (bid == b) & ((lo < np.maximum(a, e) + ext) & (hi > np.minimum(a, e) - ext)).all(1); v = t[k]; q = lay[k]
        ny = 14 if h > 1 else 5; gx, gy = np.meshgrid((np.arange(24) + .5) / 24 - .5, (np.arange(ny) + .5) / ny - .5); o = a + gx.reshape(-1, 1) * w * u + gy.reshape(-1, 1) * h * np.array([0, 1., 0])
        hit = np.zeros(len(o), bool); e1, e2 = v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]; p = np.cross(n, e2); det = (e1 * p).sum(1); ok = abs(det) > 1e-9; inv = np.where(ok, 1 / np.where(ok, det, 1), 0); who = {}
        for i, x in enumerate(o):
            r = x - v[:, 0]; U = (r * p).sum(1) * inv; z = np.cross(r, e1); V = (z @ n) * inv; T = (e2 * z).sum(1) * inv
            g = ok & (U >= 0) & (V >= 0) & (U + V <= 1) & (T > 0) & (T < 2.45) & ~((q >= 100) & (q <= 115))
            if g.any(): hit[i] = True; j = np.nonzero(g)[0][0]; who[int(q[j])] = who.get(int(q[j]), 0) + 1
        if hit.mean() > .02: out.append((round(float(hit.mean()), 2), b, [round(float(y), 1) for y in c], [round(float(y), 2) for y in n], "%.1fx%.1f" % (w, h), who))
    return sorted(out, key=lambda r: -r[0])


def main():
    f = faces(); by = {}; res = []
    for x in f: by.setdefault(x[0], []).append(x)
    for b, L in by.items():
        for x in L:
            _, c, n, u, w, h, lay = x
            if w * h < 6: continue
            grid = np.zeros((40, 40), bool); who = []
            for y in L:
                if y is x: continue
                d = y[1] - c; off = d @ n; s = d @ u; dy = d[1]; same = n @ y[2]
                if same > .95 and .03 < off < 1.6: hw = y[4] / 2; kind = "flat"
                elif abs(same) < .2 and .02 < off < 2.2 and y[4] < 3: hw = .62; kind = "blade"
                else: continue
                x0, x1 = (s - hw + w / 2) / w * 40, (s + hw + w / 2) / w * 40; y0, y1 = (dy - y[5] / 2 + h / 2) / h * 40, (dy + y[5] / 2 + h / 2) / h * 40
                a, b0, c0, d0 = [int(np.clip(round(v), 0, 40)) for v in (x0, x1, y0, y1)]
                if b0 > a and d0 > c0: grid[c0:d0, a:b0] = True; who.append([kind, round(float(y[4]), 2), round(float(y[5]), 2), [round(float(v), 1) for v in y[1]]])
            if grid.mean() > .04: res.append(dict(bid=b, at=[round(float(v), 2) for v in c], n=[round(float(v), 2) for v in n], w=round(float(w), 2), h=round(float(h), 2), over=round(float(grid.mean()), 2), by=who))
    res.sort(key=lambda r: -r["over"] * r["w"] * r["h"]); print("sign faces", len(f), " big", sum(x[4] * x[5] >= 6 for x in f), " covered", len(res))
    for r in res[:60]: print(r["bid"], r["at"], "n", r["n"], "%.1fx%.1f" % (r["w"], r["h"]), "over", r["over"], r["by"][:2])
    q = front(f); print("faces with parts of the building in front", len(q), " big", sum(float(r[4].split("x")[0]) * float(r[4].split("x")[1]) >= 6 for r in q))
    for r in q: print(*r)
    if "--out" in sys.argv: json.dump(res, open(sys.argv[sys.argv.index("--out") + 1], "w"), indent=0)


if __name__ == "__main__": main()
