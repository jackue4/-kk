"""竖缝检查：同一平面位置上，路面和侧沟 / 路面自己高低差 > 3 厘米的地方（会漏天）。"""
import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import life_mask, numpy as np
h, B = life_mask.load(); P = B("st.pos", "<f4").reshape(-1, 3); I = B("st.idx", "<i4"); L = B("st.lay", "<f4"); N = B("st.nrm", "<f4").reshape(-1, 3)
T = np.concatenate([I[t[4]:t[4] + t[5]] + t[2] for t in h["st"]]).reshape(-1, 3); lay = L[T[:, 0]]; m = np.isin(lay, [0, 1, 4]) & (N[T[:, 0], 1] > .6); T = T[m]; lay = lay[m]
pts = np.concatenate([P[T].reshape(-1, 3), (P[T] + P[T[:, [1, 2, 0]]]).reshape(-1, 3) / 2]); LL = np.concatenate([np.repeat(lay, 3)] * 2); k = np.round(pts[:, [0, 2]] / .05).astype(int); o = np.lexsort(k.T); k = k[o]; y = pts[o, 1]; LL = LL[o]; c = np.flatnonzero(np.any(np.diff(k, axis=0) != 0, 1)) + 1; R = []
for a, b in zip(np.r_[0, c], np.r_[c, len(k)]):
    d = y[a:b].max() - y[a:b].min()
    if .045 < d < 1.2: R.append((round(float(d), 2), [round(float(v), 1) for v in k[a] * .05], sorted(set(LL[a:b].astype(int).tolist()))))
R.sort(key=lambda r: -r[0]); S = []
for r in R:
    if all(np.hypot(*(np.array(r[1]) - s[1])) > 6 for s in S): S.append(r)
print("高差点", len(R)); print(*S[:20], sep="\n")
