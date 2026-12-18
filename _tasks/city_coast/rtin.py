"""自适应三角网（RTIN，右三角最长边二分，整张无裂缝）：按层向量化，2049² 几秒。"""
import numpy as np


def errors(H, W, force):
    n = H.shape[0]; E = np.zeros((n, n), np.float32)
    h = 1
    while h <= (n - 1) // 2:
        # 轴向边的中点：一个坐标是 h 的奇数倍，另一个是 2h 的倍数
        for ax in (0, 1):
            A = H if ax == 0 else H.T; Wt = W if ax == 0 else W.T; Et = E if ax == 0 else E.T; Ft = force if ax == 0 else force.T
            r = np.arange(h, n, 2 * h); c = np.arange(0, n, 2 * h); R, C = np.ix_(r, c)
            e = np.abs((A[R - h, C] + A[R + h, C]) * 0.5 - A[R, C]) * Wt[R, C]; e = np.where(Ft[R, C], 1e9, e)
            if h > 1:
                q = h // 2
                for dr in (-q, q):
                    for dc in (-q, q):
                        cc = C + dc; ok = (cc >= 0) & (cc < n); e = np.maximum(e, np.where(ok, Et[R + dr, np.clip(cc, 0, n - 1)], 0))
            Et[R, C] = e
        # 方格中心：斜边的中点
        r = np.arange(h, n, 2 * h); R, C = np.ix_(r, r); p = (R // (2 * h) + C // (2 * h)) % 2 == 0
        m = np.where(p, (H[R - h, C - h] + H[R + h, C + h]) * 0.5, (H[R - h, C + h] + H[R + h, C - h]) * 0.5)
        e = np.abs(m - H[R, C]) * W[R, C]; e = np.where(force[R, C], 1e9, e)
        for dr, dc in ((-h, 0), (h, 0), (0, -h), (0, h)): e = np.maximum(e, E[R + dr, C + dc])
        E[R, C] = e; h *= 2
    return E


def extract(E, thr):
    n = E.shape[0] - 1; T = np.array([[0, 0, n, n, n, 0], [n, n, 0, 0, 0, n]], np.int32); out = []      # a, b（斜边两端）, c（直角）；每个 (行, 列)
    while len(T):
        a, b, c = T[:, 0:2], T[:, 2:4], T[:, 4:6]; m = (a + b) >> 1; leaf = np.abs(a - c).sum(1) <= 1
        sp = ~leaf & (E[m[:, 0], m[:, 1]] > thr); out.append(T[~sp]); a, b, c, m = a[sp], b[sp], c[sp], m[sp]
        T = np.vstack([np.hstack([c, a, m]), np.hstack([b, c, m])]) if len(a) else np.zeros((0, 6), np.int32)
    return np.vstack(out)
