"""CL-01 · 行人的活动点：聊天角 / 大圈子 / 舞台 / 橱窗 / 看海 / 买东西 / 座位 / 沙滩巾 / 沙排。
   每个点记 [x, 坐面高, z, 朝向, 种类, 地段, 连到哪个路网点]，人从路网点直走过去、玩够了再走回来。bake_life.nav() 里分两步调。"""
import numpy as np, cv2
CHAT, BIG, STAGE, SHOP, VIEW, BUY, SEAT, LIE, VOLLEY = range(9); NAMES = "聊天 大圈子 舞台 橱窗 看海 买东西 座位 沙滩巾 沙排".split()


def thin(c, gap, got=None):
    """撒点：每格最多一个，互相隔开 gap 米；c = [[j, i]…]"""
    h = {} if got is None else got; r = []
    for j, i in c:
        a, b = int(i // gap), int(j // gap)
        if any((i - q[0]) ** 2 + (j - q[1]) ** 2 < gap * gap for p in range(a - 1, a + 2) for w in range(b - 1, b + 2) for q in h.get((p, w), ())): continue
        h.setdefault((a, b), []).append((i, j)); r.append((j, i))
    return r


def early(big, inst, rg):
    """先占地的：舞台、大圈子、沙排场。占住的圆从路网里抠掉，走路的人自然绕开"""
    D = cv2.distanceTransform(big, cv2.DIST_L2, 5); S = []; got = {}
    for q in inst.get("vnet", []): S.append([q[0], -1, q[2], q[3], VOLLEY]); cv2.circle(big, (int(q[0] + 2048), int(q[2] + 2048)), 7, 0, -1)
    for lim, gap, k, r in ((7.0, 52, STAGE, 4), (3.5, 24, BIG, 2)):
        D = cv2.distanceTransform(big, cv2.DIST_L2, 5); c = np.argwhere(D > lim); rg.shuffle(c)
        for j, i in thin(c, gap, got if k == BIG else None): S.append([i - 2047.5, -1, j - 2047.5, rg.uniform(0, 6.28), k]); cv2.circle(big, (int(i), int(j)), r, 0, -1)
    return S


def late(S, big0, big, N_, zn, E, inst, vend, dbd, shop, hh, pave, sand, seats, rg):
    """再找不挡路的：离走路的线 1.2 米以上；最后每个点连到最近、中间没东西挡的路网点"""
    L = np.zeros_like(big)
    for q in range(len(N_)):
        for w, k in E[q].items():
            if w > q: cv2.line(L, tuple(int(v) for v in N_[q] + 2048), tuple(int(v) for v in N_[w] + 2048), 1, 1)
    Dn = cv2.distanceTransform(1 - L, cv2.DIST_L2, 5); D = cv2.distanceTransform(big, cv2.DIST_L2, 5); got = {}
    for s in S: got.setdefault((int((s[0] + 2048) // 9), int((s[2] + 2048) // 9)), []).append((s[0] + 2048, s[2] + 2048))
    gy, gx = np.gradient(cv2.GaussianBlur(dbd, (0, 0), 1.5)); c = np.argwhere((dbd > 1.4) & (dbd < 2.3) & (D > .6) & (Dn > .8) & shop); rg.shuffle(c)
    for j, i in thin(c, 12): S.append([i - 2047.5, -1, j - 2047.5, float(np.arctan2(-gx[j, i], -gy[j, i])), SHOP])
    gy, gx = np.gradient(cv2.GaussianBlur(D, (0, 0), 1.2)); c = np.argwhere(pave & (D > .8) & (D < 2.2) & (hh > 3)); rg.shuffle(c); v = -np.stack([gx[c[:, 0], c[:, 1]], gy[c[:, 0], c[:, 1]]], 1); v /= np.linalg.norm(v, axis=1, keepdims=True) + 1e-6; far = np.clip(c[:, ::-1] + v * 14, 0, 4095).astype(int); ok = hh[far[:, 1], far[:, 0]] < hh[c[:, 0], c[:, 1]] - 1.2; yw = {(int(a), int(b)): float(np.arctan2(*w)) for (a, b), w in zip(c[ok], v[ok])}
    for j, i in thin(c[ok], 8): S.append([i - 2047.5, -1, j - 2047.5, yw[(int(j), int(i))], VIEW])
    c = np.argwhere((D > 1.0) & (Dn > 1.2) & (D < 8)); rg.shuffle(c)
    for j, i in thin(c, 9, got): S.append([i - 2047.5, -1, j - 2047.5, rg.uniform(0, 6.28), CHAT])
    for k, d in (("gacha", 1.15), ("florist", 1.5), ("fruit", 1.5)): S += [[q[0] + np.sin(q[3]) * d, -1, q[2] + np.cos(q[3]) * d, q[3] + np.pi, BUY] for q in inst.get(k, [])]
    S += [[a + np.sin(y) * 1.15, -1, b + np.cos(y) * 1.15, y + np.pi, BUY] for a, b, y in vend]; S += [[q[0], q[1], q[2], q[3], SEAT] for q in seats]; S += [[q[0], -1, q[2], q[3], LIE] for q in inst.get("towel", [])]
    H = {}
    for q, (x, z) in enumerate(N_):
        if E[q]: H.setdefault((int(x // 16), int(z // 16)), []).append(q)
    R = []; n = np.zeros(9, int); lost = np.zeros(9, int)
    for x, y, z, yaw, k in S:
        best = -1; c = sorted((np.hypot(N_[q][0] - x, N_[q][1] - z), q) for a in range(int(x // 16) - 1, int(x // 16) + 2) for b in range(int(z // 16) - 1, int(z // 16) + 2) for q in H.get((a, b), ())); skip = {SEAT: 1.3, LIE: 1.2, BUY: .6, VOLLEY: 2.0}.get(k, .5)
        for d, q in c[:8]:
            if d > 15: break
            u = np.arange(skip, max(d, skip + .1), .4) / max(d, .5); p = np.array([x, z]) + (N_[q] - (x, z)) * np.minimum(u, 1)[:, None] + 2048
            if (big0[p[:, 1].astype(int), p[:, 0].astype(int)] > 0).all(): best = q; break
        if best < 0 or (k in (SHOP, VIEW, BUY, CHAT) and not big0[int(z + 2048), int(x + 2048)]): lost[k] += 1; continue
        n[k] += 1; R.append([x, y, z, yaw, k, zn[best], best])
    print("活动点", {a: int(b) for a, b in zip(NAMES, n)}, "连不上的", lost.tolist()); return np.array(R)
