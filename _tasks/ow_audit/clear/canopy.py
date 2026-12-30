"""Storefront canopies of the outer grid (hb_center.bin parts o<bid>, _tasks/harbor/retrofit.py): free height between the pavement and the
underside, sampled over every canopy underside face. rows() -> one per building side"""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
from clearlib import *


def rows(step=1.0):
    m = ow.mesh("center"); n, a = m.face(); names = np.array([str(m.block_name(int(np.flatnonzero(m.blk == k)[0]))) if (m.blk == k).any() else "" for k in range(int(m.blk.max()) + 1)])
    own = np.array([s.split(":")[-1].startswith("o") and s.split(":")[-1][1:2].isdigit() for s in names])
    T = m.tri().astype(float); k = np.flatnonzero(own[m.blk] & (n[:, 1] < -.95) & (a > 1.))
    R, P = [], []
    for i in k:
        A, B, C = T[i]; L = max(np.linalg.norm(B - A), np.linalg.norm(C - A), np.linalg.norm(C - B)); q = int(np.clip(np.ceil(L / step), 2, 80)); u, v = np.meshgrid(np.arange(q + 1) / q, np.arange(q + 1) / q); w = u + v <= 1; u, v = u[w], v[w]
        P.append(A + (B - A) * u[:, None] + (C - A) * v[:, None]); R.append(np.full(len(u), i))
    R, P = np.concatenate(R), np.concatenate(P); g = ow.ground(P[:, 0], P[:, 2]); bid = ow.bid_at(P[:, 0], P[:, 2]); cl = P[:, 1] - g
    return names, m, R, P, np.where(bid > 0, 99., cl), g


if __name__ == "__main__":
    names, m, R, P, cl, g = rows(); ok = (cl < 12) & (cl > -3); print("samples", ok.sum(), {q: int((cl[ok] < q).sum()) for q in (0., 1., 1.6, 2.2, 2.6, 3.)})
    b = m.blk[R]; out = []
    for k in np.unique(b[ok & (cl < 2.6)]):
        i = np.flatnonzero((b == k) & ok); j = i[cl[i].argmin()]; low = i[cl[i] < 2.6]; c = np.unique(np.floor(P[low][:, [0, 2]]), axis=0); out.append(dict(part=str(names[k]), clear=round(float(cl[j]), 2), at=r2(P[j]), low_m2=len(c), of_m2=len(np.unique(np.floor(P[i][:, [0, 2]]), axis=0)), walk_blocked_m2=len(np.unique(np.floor(P[i][cl[i] < 1.8][:, [0, 2]]), axis=0))))
    out.sort(key=lambda q: q["clear"]); print(len(out), "building parts with canopy lower than 2.6 m; < 1.8 m:", sum(q["clear"] < 1.8 for q in out), "area < 2.6 m2", sum(q["low_m2"] for q in out), "of", sum(q["of_m2"] for q in out))
    for q in out[:40]: print(q)
    save("raw_canopy.json", out)
