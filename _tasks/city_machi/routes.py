"""导出漫游自检的路线 routes.json（跟着 layout 走，改了路网重跑）；顺带查「看到的地面」和「踩的地面」差多少。"""
import json, numpy as np, life_mask
from layout import *
import bake_machi as bm
R = {k: np.asarray(v["p"]).tolist() for k, v in STREETS.items()}; m = STREETS["main"]["p"]; t = np.gradient(m, axis=0); t /= np.hypot(*t.T)[:, None]; n = np.stack([-t[:, 1], t[:, 0]], 1)
for nm, o in (("main_side_w", MHW + 2.6), ("main_side_e", -(MHW + 2.6)), ("bike_w", MLANE + .15 + MBIKE / 2), ("bike_e", -(MLANE + .15 + MBIKE / 2))): R[nm] = (m + n * o)[(np.hypot(*m.T) > 280) & (m[:, 1] < 452)].tolist()
for s in bm.stairs_for(None): a = np.asarray(s["a"]); R[s["id"]] = [(a - s["u"] * 2).tolist(), (a + s["u"] * 14).tolist()]; R[s["id"]] += [(9.5, 301.5)] if s["id"] == "park_n" else []
R["d_stair"] = [(58, 552), (58, 594)]; R["shrine"] = [(57, SHRINE[1] + 6.1), (SHRINE[0] + 10, SHRINE[1] + 6.1)]; R["play"] = [(57, PLAY[1] + 6.2), (PLAY[0] + 23.5, PLAY[1] + 6.2), (PLAY[0] + 15.5, PLAY[1] + 6.2)]; R["court"] = [(60, COURT[1] + 6.4), (COURT[2] - 3, COURT[1] + 6.4)]
q = PARKS[0]; R["coinpark"] = [(108, (q[1] + q[3]) / 2), (q[0] + 4, (q[1] + q[3]) / 2)]; R["garden"] = [(105, GARDEN[3] - 3.6), (GARDEN[0] + 1, GARDEN[3] - 3.6)]
json.dump({k: [[round(float(a), 2), round(float(b), 2)] for a, b in v] for k, v in R.items()}, open(H + "/routes.json", "w")) if "H" in globals() else json.dump({k: [[round(float(a), 2), round(float(b), 2)] for a, b in v] for k, v in R.items()}, open(__file__.replace("routes.py", "routes.json"), "w"))
h, B = life_mask.load(); P = B("st.pos", "<f4").reshape(-1, 3); I = B("st.idx", "<i4"); L = B("st.lay", "<f4"); N = B("st.nrm", "<f4").reshape(-1, 3); T = np.concatenate([I[q[4]:q[4] + q[5]] + q[2] for q in h["st"]]).reshape(-1, 3); k = np.isin(L[T[:, 0]], [0, 1, 2, 3, 16, 17, 24, 25]) & (N[T[:, 0], 1] > .8); c = P[T[k]].mean(1); x0, z0, w, hh = h["rect"]; te = B("terr", "<u2").reshape(hh, w) / 100. - 50; ow = B("own", "u1").reshape(hh, w) > 0
u = c[:, 0] - x0 - .5; v = c[:, 2] - z0 - .5; i = np.clip(np.floor(u).astype(int), 0, w - 2); j = np.clip(np.floor(v).astype(int), 0, hh - 2); fu, fv = u - i, v - j; y = te[j, i] * (1 - fu) * (1 - fv) + te[j, i + 1] * fu * (1 - fv) + te[j + 1, i] * (1 - fu) * fv + te[j + 1, i + 1] * fu * fv; a = ow[j, i] & ow[j, i + 1] & ow[j + 1, i] & ow[j + 1, i + 1]; d = (c[:, 1] - y)[a]; c = c[a]
print("地面三角 %d，画面比脚下高：中位 %.3f，|差|>0.12 米 %d 个，>0.3 米 %d 个" % (len(d), np.median(d), (np.abs(d) > .12).sum(), (np.abs(d) > .3).sum())); S = []
for q in np.argsort(-np.abs(d))[:3000]:
    if all(np.hypot(c[q, 0] - s[0], c[q, 2] - s[1]) > 5 for s in S): S.append((round(float(c[q, 0]), 1), round(float(c[q, 2]), 1), round(float(d[q]), 2)))
print(S[:24])
