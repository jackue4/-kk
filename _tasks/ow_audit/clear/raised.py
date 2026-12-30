"""Every raised solid (underside > 1.5 m over ground) of every source against the building volumes (1 m id grid).
python raised.py -> raw_raised.json"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *


def grid_pts(s, step=.25):
    """sample points inside each solid's footprint: (row index, x, z, top at point)"""
    out = []
    for i, r in enumerate(s):
        a = np.linspace(-r[4], r[4], max(2, int(np.ceil(2 * r[4] / step)) + 1)) * .999; b = np.linspace(-r[5], r[5], max(2, int(np.ceil(2 * r[5] / step)) + 1)) * .999
        A, C = np.meshgrid(a, b, indexing="ij"); A, C = A.ravel(), C.ravel(); t = (A / r[4] + 1) / 2
        out.append(np.c_[np.full(len(A), i), r[0] + r[2] * A - r[3] * C, r[1] + r[3] * A + r[2] * C, r[6] + (r[7] - r[6]) * t])
    return np.concatenate(out)


if __name__ == "__main__":
    B = ow.buildings(); rows = []
    for src in list(ow.SOLID_SRC) + ["elev"]:
        s = np.asarray(ow.solid_boxes(src), float); g = ow.ground(s[:, 0], s[:, 1]); up = np.flatnonzero((s[:, 8] - g > 1.5) & (np.abs(s[:, 0]) < 1030) & (np.abs(s[:, 1]) < 1030))
        if not len(up): print(src, len(s), "raised 0"); continue
        q = grid_pts(s[up]); i = ow.bid_at(q[:, 1], q[:, 2]); r = q[:, 0].astype(int); bot = s[up][r, 8]
        ok = (i > 0) & (B["base"][i] < q[:, 3] - .05) & (B["top"][i] > bot + .05)
        n = np.bincount(r, minlength=len(up)); k = np.bincount(r[ok], minlength=len(up)); f = k / n; h = np.flatnonzero(k > 0)
        print(src, len(s), "raised", len(up), "touch a building", len(h), "of which > 10% of area", (f > .1).sum())
        for j in h:
            b, c = np.unique(i[ok & (r == j)], return_counts=True); m = b[c.argmax()]; w = s[up[j]]
            rows.append(dict(src=src, row=int(up[j]), share=round(float(f[j]), 2), bid=int(m), state=str(B["state"][m]), btop=round(float(B["top"][m]), 1), at=r2([w[0], (w[6] + w[7]) / 2, w[1]]), size=r2([2 * w[4], 2 * w[5], (w[6] + w[7]) / 2 - w[8]]), over=round(float(w[8] - g[up[j]]), 1)))
    save("raw_raised.json", rows)
    for r in rows:
        if r["src"] != "elev": print(r)
