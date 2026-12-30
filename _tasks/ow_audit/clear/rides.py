"""Moving rides (wheels, spinning parts, drop tower, coaster, crane, turbines): swept volume against everything drawn.
python rides.py -> raw_rides.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *


def pts_of(T, step=.7):
    """points spread over each triangle: (row, point)"""
    e = np.linalg.norm(T - np.roll(T, 1, 1), axis=2).max(1); n = np.clip(np.ceil(e / step).astype(int), 1, 40); R, P = [], []
    for k in np.unique(n):
        i = np.flatnonzero(n == k); a, b = np.meshgrid(np.arange(k + 1), np.arange(k + 1), indexing="ij"); m = a + b <= k; u, v = a[m] / k, b[m] / k
        P.append((T[i][:, None, 0] * (1 - u - v)[None, :, None] + T[i][:, None, 1] * u[None, :, None] + T[i][:, None, 2] * v[None, :, None]).reshape(-1, 3)); R.append(np.repeat(i, len(u)))
    return np.concatenate(R), np.concatenate(P)


if __name__ == "__main__":
    out = []
    for r in ow.rides():
        b = r["box"]; print("==", r["name"], r["type"], r2(b)); H = {}
        if r["type"] == "train":
            m = r["mesh"].bounds(); s = np.arange(0, r["len"], .5); X = ow.ride_pose(r, s).reshape(-1, 3, 4); A = np.stack([X[:, :, 2], X[:, :, 1], X[:, :, 0]], 1); lo = m[0] + [.05, .25, .05]; hi = m[1] + [0., .9, 0.]
            c = X[:, :, 3] + np.einsum('nij,j->ni', X[:, :, :3], (lo + hi) / 2); h = np.tile(((hi - lo) / 2)[[2, 1, 0]], (len(s), 1)); print("  car", r2(lo), r2(hi), "len %.0f" % r["len"])
            for g in group(sweep_hits((c, A, h), s, skip=("trees", "hama_plants"), tile=64.)):
                print("   s %.0f-%.0f" % (g["s0"], g["s1"]), g["layer"], g["block"], "n", g["n"], "deep", g["deep"], r2(g["lo"]), r2(g["hi"]), sorted(g["lays"])[:5]); out.append(dict(ride=r["name"], layer=g["layer"], block=g["block"], n=g["n"], deep=g["deep"], s0=g["s0"], s1=g["s1"], lo=r2(g["lo"]), hi=r2(g["hi"])))
            i = np.unique(np.round(s / 2).astype(int)); g = ow.ground(X[:, 0, 3], X[:, 2, 3]); print("  lowest over floor 6.15: %.2f" % (X[:, 1, 3].min() - 6.15))
            continue
        for nm in ow.names("near"):
            if nm in ("hama_plants",): continue
            m = ow.mesh(nm, (b[0], b[2], b[3], b[5]))
            if not len(m): continue
            T = m.tri().astype(float); q = np.flatnonzero((T.min(1) <= b[3:]).all(1) & (T.max(1) >= b[:3]).all(1))
            if not len(q): continue
            R, P = pts_of(T[q])
            if r["type"] in ("wheel", "spin"):
                v = P - r["pivot"]; ax = r["axis"]; h = v @ ax; rad = np.linalg.norm(v - h[:, None] * ax, axis=1)
                if "along" in r: lo, hi = r["along"]
                else: lo, hi = (-1.8, 1.8) if r["type"] == "wheel" else (-.8, .8)
                inn = (rad < r["radius"]) & (h > lo) & (h < hi)
                if r["type"] == "wheel":      # pods hang under the rim points
                    a = np.linspace(0, 2 * np.pi, 360, endpoint=False); e = np.cross([0, 1., 0], ax); rim = r["pivot"] + r["r"] * (np.cos(a)[:, None] * e + np.sin(a)[:, None] * np.array([0, 1., 0]))
                    pb = np.array([p.bounds() for p in r["pods"]]) if r.get("pods") else np.array([[[-1.4, -2.9, -1.4], [1.4, 0, 1.4]]]); plo, phi = pb[:, 0].min(0), pb[:, 1].max(0); w = max(abs(plo[[0, 2]]).max(), abs(phi[[0, 2]]).max())
                    cand = np.flatnonzero((rad < r["r"] + 5) & (rad > r["r"] - 5) & (np.abs(h) < w)); 
                    if len(cand): d = P[cand][:, None] - rim[None, ::4]; ok = ((np.abs(d @ e) < w) & (d[..., 1] > plo[1]) & (d[..., 1] < phi[1])).any(1); inn[cand[ok]] = True
            else:
                M = r["mesh"].pos; R0 = ow._ry(r["yaw"]); w = (M @ R0.T); lo = np.minimum(r["a"], r["b"]) + w.min(0); hi = np.maximum(r["a"], r["b"]) + w.max(0); inn = ((P > lo + .05) & (P < hi - .05)).all(1)
            if not inn.any(): continue
            t = q[np.unique(R[inn])]
            for k in np.unique(m.blk[t]):
                z = t[m.blk[t] == k]; Q = T[z].reshape(-1, 3); print("  ", nm, m.block_name(z[0]), "n", len(z), r2(Q.min(0)), r2(Q.max(0)), "lay", np.unique(m.lay[z])[:5]); out.append(dict(ride=r["name"], layer=nm, block=m.block_name(z[0]), n=len(z), deep=0, lo=r2(Q.min(0)), hi=r2(Q.max(0))))
    save("raw_rides.json", out)
