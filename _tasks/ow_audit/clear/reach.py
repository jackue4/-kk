"""Which elevated decks of the core can be walked onto from the street. Runtime foot rule (city_level.gd:1255 _fl, STEP_UP 1.2, BODY_HEAD 1.6), 0.5 m grid.
python reach.py -> raw_reach.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *
X0, Z0, X1, Z1, C = -260., -320., 360., 330., .5
UP_, HEAD = 1.2, 1.6

if __name__ == "__main__":
    nx, nz = int((X1 - X0) / C), int((Z1 - Z0) / C); x = X0 + (np.arange(nx) + .5) * C; z = Z0 + (np.arange(nz) + .5) * C
    X, Z = np.meshgrid(x, z); fx, fz = X.ravel(), Z.ravel(); g = ow.ground(fx, fz); bid = ow.bid_at(fx, fz); B = ow.buildings()
    o = ow.solids("elev", "center", "plaza", "machi", "cu", "coast"); p, i, t, b = o._pairs(fx, fz); keep = ow._domain(o, fx, fz, i, p); p, i, t, b = p[keep], i[keep], t[keep], b[keep]
    k = bid[...] > 0; bp = np.flatnonzero(k); p = np.r_[p, bp]; t = np.r_[t, B["top"][bid[bp]]]; b = np.r_[b, B["base"][bid[bp]] - 5]; own = np.r_[i, np.full(len(bp), -2)]
    q = np.argsort(p, kind="stable"); p, t, b, own = p[q], t[q], b[q], own[q]; n = np.bincount(p, minlength=len(fx)); K = int(n.max()); st = np.r_[0, np.cumsum(n)]; j = np.arange(len(p)) - st[p]
    T = np.full((len(fx), K + 1), -1e9, np.float32); Bt = np.full((len(fx), K + 1), 1e9, np.float32); O = np.full((len(fx), K + 1), -1, np.int32); T[:, 0] = g; Bt[:, 0] = -1e9
    T[p, j + 1] = t; Bt[p, j + 1] = b; O[p, j + 1] = own; print("cells", len(fx), "layers", K)

    def floor(c, y):
        lim = np.maximum(y, g[c]) + HEAD; v = np.where(Bt[c] < lim[:, None], T[c], -1e9); a = v.argmax(1); return a, v[np.arange(len(c)), a]
    seen = np.zeros((len(fx), K + 1), bool); s = np.array([int((26 - Z0) / C) * nx + int((22 - X0) / C)]); a, y = floor(s, g[s]); seen[s, a] = True; fc, fy, w = s, y, 0
    while len(fc):
        nc, ny = [], []; ix, iz = fc % nx, fc // nx
        for d, m in ((1, ix < nx - 1), (-1, ix > 0), (nx, iz < nz - 1), (-nx, iz > 0)):
            c = fc[m] + d; y0 = fy[m]; a, y = floor(c, y0); ok = (y - y0 <= UP_) & ~seen[c, a]; c, a, y = c[ok], a[ok], y[ok]; key = c.astype(np.int64) * (K + 1) + a; _, u = np.unique(key, return_index=True); seen[c[u], a[u]] = True; nc.append(c[u]); ny.append(y[u])
        fc, fy = np.concatenate(nc), np.concatenate(ny); w += 1
    print("waves", w, "ground reached %.3f" % (seen[:, 0].sum() / (T[:, 0] > -1e8).sum()))
    E = ow.elevated_solids(True); raw = np.asarray(ow.meta()["props"]["elevated"], float); kept = np.flatnonzero(raw[:, 6] != 1); base = {q: k for k, q in enumerate(o.names)}
    r, c = np.nonzero(O >= 0); sid = O[r, c]; on = seen[r, c]; src = o.src[sid]; row = o.row[sid]; rows = []
    e = src == base["elev"]
    for m, s_ in enumerate(E):
        if s_[8]: continue
        h = e & (row == m); free = h & (bid[r] == 0); rec = int(kept[int(s_[7])]); rows.append(dict(rec=rec, kind=int(raw[rec, 6]), cells=int(h.sum()), open_cells=int(free.sum()), reached=int((h & on).sum())))
    for nm, y in (("center", 10.34), ("plaza", 11.89)):
        h = (src == base[nm]) & (np.abs(T[r, c] - y) < .02); print("control", nm, "deck cells", int(h.sum()), "reached", int((h & on).sum()))
    h = (src == base["machi"]) & (np.abs(o.s[sid, 5] - 4.5) < .02) if hasattr(o, "s") else np.zeros(len(r), bool); print("control shuto deck cells", int(h.sum()), "reached", int((h & on).sum()))
    save("raw_reach.json", rows)
    for kd, nm in ((0, "rail"), (3, "foot")):
        q = [v for v in rows if v["kind"] == kd]; print(nm, "records", len(q), "open cells", sum(v["open_cells"] for v in q), "reached cells", sum(v["reached"] for v in q), "records with any reached cell", [v["rec"] for v in q if v["reached"]], "records without open cells", sum(v["open_cells"] == 0 for v in q))
