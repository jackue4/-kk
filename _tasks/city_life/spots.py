"""CL-01 · 行人的活动点：聊天角 / 大圈子 / 舞台 / 橱窗 / 看海 / 买东西 / 座位 / 沙滩巾 / 沙排。
   每个点记 [x, 坐面高, z, 朝向, 种类, 地段, 连到哪个路网点]，人从路网点直走过去、玩够了再走回来。bake_life.nav() 里分两步调。"""
import os, numpy as np, cv2
CHAT, BIG, STAGE, SHOP, VIEW, BUY, SEAT, LIE, VOLLEY = range(9); NAMES = "聊天 大圈子 舞台 橱窗 看海 买东西 座位 沙滩巾 沙排".split()

KEEP = np.load(os.path.dirname(os.path.abspath(__file__)) + "/nav_keep.npz")      # SCN-11 定稿的路网点 p = [行, 列]、活动点 s = [行, 列, 种类]、朝向 yaw（SCN-12 从那版 life.bin 抽的）


def order(ok, old, rg):
    """合格的格子排先后：定稿里的点还合格就排最前，剩下的打乱。不然哪儿动了一格，全城的路网和活动点都跟着换一遍，照路网摆的岛上摊位也得跟着挪"""
    c = np.argwhere(ok); rg.shuffle(c); return np.concatenate([old[ok[old[:, 0], old[:, 1]]], c])


def kept(k): return KEEP["s"][KEEP["s"][:, 2] == k][:, :2]


def turn(j, i, rg): return YAW.get((int(j), int(i))) or rg.uniform(0, 6.28)


YAW = {(int(j), int(i)): float(a) for (j, i, _), a in zip(KEEP["s"], KEEP["yaw"])}


def thin(c, gap, got=None):
    """撒点：每格最多一个，互相隔开 gap 米；c = [[j, i]…]"""
    h = {} if got is None else got; r = []
    for j, i in c:
        a, b = int(i // gap), int(j // gap)
        if any((i - q[0]) ** 2 + (j - q[1]) ** 2 < gap * gap for p in range(a - 1, a + 2) for w in range(b - 1, b + 2) for q in h.get((p, w), ())): continue
        h.setdefault((a, b), []).append((i, j)); r.append((j, i))
    return r


def early(big, inst, rg, hand=(), calm=()):
    """先占地的：舞台、大圈子、沙排场。占住的圆从路网里抠掉，走路的人自然绕开。hand = 手点的 [x, z, 朝向, 种类]（三个分区）；calm 里不跳舞、不围大圈"""
    S = [[x, -1, z, y, k] for x, z, y, k in hand]; got = {}; stage = {}
    for x, z, y, k in hand:
        if k in (STAGE, BIG): cv2.circle(big, (int(x + 2048), int(z + 2048)), 4 if k == STAGE else 2, 0, -1); got.setdefault((int((x + 2048) // 24), int((z + 2048) // 24)), []).append((x + 2048, z + 2048)); k == STAGE and stage.setdefault((int((x + 2048) // 52), int((z + 2048) // 52)), []).append((x + 2048, z + 2048))
    for q in inst.get("vnet", []): S.append([q[0], -1, q[2], q[3], VOLLEY]); cv2.circle(big, (int(q[0] + 2048), int(q[2] + 2048)), 7, 0, -1)
    for lim, gap, k, r in ((7.0, 52, STAGE, 4), (3.5, 24, BIG, 2)):
        D = cv2.distanceTransform(big, cv2.DIST_L2, 5)
        for a, b, c, d in calm: D[b + 2048:d + 2048, a + 2048:c + 2048] = 0
        for j, i in thin(order(D > lim, kept(k), rg), gap, got if k == BIG else stage): S.append([i - 2047.5, -1, j - 2047.5, turn(j, i, rg), k]); cv2.circle(big, (int(i), int(j)), r, 0, -1)
    return S


def late(S, big0, big, N_, zn, E, inst, vend, dbd, shop, hh, pave, sand, seats, rg, calm=()):
    """再找不挡路的：离走路的线 1.2 米以上；最后每个点连到最近、中间没东西挡的路网点"""
    L = np.zeros_like(big)
    for q in range(len(N_)):
        for w, k in E[q].items():
            if w > q: cv2.line(L, tuple(int(v) for v in N_[q] + 2048), tuple(int(v) for v in N_[w] + 2048), 1, 1)
    Dn = cv2.distanceTransform(1 - L, cv2.DIST_L2, 5); D = cv2.distanceTransform(big, cv2.DIST_L2, 5); got = {}
    for s in S: got.setdefault((int((s[0] + 2048) // 9), int((s[2] + 2048) // 9)), []).append((s[0] + 2048, s[2] + 2048))
    gy, gx = np.gradient(cv2.GaussianBlur(dbd, (0, 0), 1.5))
    for j, i in thin(order((dbd > 1.4) & (dbd < 2.3) & (D > .6) & (Dn > .8) & shop, kept(SHOP), rg), 12): S.append([i - 2047.5, -1, j - 2047.5, float(np.arctan2(-gx[j, i], -gy[j, i])), SHOP])
    gy, gx = np.gradient(cv2.GaussianBlur(D, (0, 0), 1.2)); c = order(pave & (D > .8) & (D < 2.2) & (hh > 3), kept(VIEW), rg); v = -np.stack([gx[c[:, 0], c[:, 1]], gy[c[:, 0], c[:, 1]]], 1); v /= np.linalg.norm(v, axis=1, keepdims=True) + 1e-6; far = np.clip(c[:, ::-1] + v * 14, 0, 4095).astype(int); ok = hh[far[:, 1], far[:, 0]] < hh[c[:, 0], c[:, 1]] - 1.2; yw = {(int(a), int(b)): float(np.arctan2(*w)) for (a, b), w in zip(c[ok], v[ok])}
    for j, i in thin(c[ok], 8): S.append([i - 2047.5, -1, j - 2047.5, yw[(int(j), int(i))], VIEW])
    for a, b, c, d in calm: Dn[b + 2048:d + 2048, a + 2048:c + 2048] = 0      # 安静的地方只有手点的几处
    for j, i in thin(order((D > 1.0) & (Dn > 1.2) & (D < 8), kept(CHAT), rg), 9, got): S.append([i - 2047.5, -1, j - 2047.5, turn(j, i, rg), CHAT])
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
