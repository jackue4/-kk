"""查地面漏洞：老地面（2 米网格）去掉的三角形底下，新地面有没有盖满。默认 0.25 米一格，打印漏的位置；holes.py 10 = 每米 10 格，查得到细缝。"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import life_mask, numpy as np, cv2
h, B = life_mask.load(); x0, z0, w, hh = h["rect"]; K = int(sys.argv[1]) if len(sys.argv) > 1 else 4; node = B("node", "u1").reshape(hh + 1, w + 1); P = B("st.pos", "<f4").reshape(-1, 3); I = B("st.idx", "<i4"); T = []
for t in h["st"]: T.append(I[t[4]:t[4] + t[5]] + t[2])
T = np.concatenate(T).reshape(-1, 3); a, b, c = (P[T[:, i]] for i in range(3)); n = np.cross(b - a, c - a); lay = B("st.lay", "<f4")[T[:, 0]]; up = (np.abs(n[:, 1]) > .3 * np.linalg.norm(n, axis=1)) & (lay >= 0) & (lay < 100)      # 电线、牌子不算地面
cov = np.zeros((hh * K, w * K), np.uint8); q = np.stack([a, b, c], 1)[up][:, :, [0, 2]]; q = ((q - (x0, z0)) * K - .5) * 16
for t in np.round(q).astype(np.int32): cv2.fillConvexPoly(cov, t, 1, 8, 4)
cut = np.zeros_like(cov)
for j in range(0, hh, 2):
    for i in range(0, w, 2):
        n4 = node[j, i], node[j, i + 2], node[j + 2, i + 2], node[j + 2, i]
        for tr in ((0, 1, 2), (0, 2, 3)):
            if all(n4[k] for k in tr): cv2.fillConvexPoly(cut, np.array([[(i, j), (i + 2, j), (i + 2, j + 2), (i, j + 2)][k] for k in tr], np.int32) * K, 1)
m = cv2.erode(((cut > 0) & (cov == 0)).astype(np.uint8), np.ones((2, 2), np.uint8)); k, L, S, C = cv2.connectedComponentsWithStats(m); r = sorted(((int(S[i, 4]) / K / K, round(C[i][0] / K + x0, 1), round(C[i][1] / K + z0, 1), S[i, 2] / K, S[i, 3] / K) for i in range(1, k)), reverse=True)
print("漏洞", len(r), "总面积 %.1f" % sum(v[0] for v in r)); [print(v) for v in r[:25]]
