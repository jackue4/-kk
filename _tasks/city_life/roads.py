"""CL-01 · 车道图：外城 120 米方格路 + 中央环路 + 涩谷中心几条真实街道 → 一条条有方向的车道（靠左行驶）和路口里的转弯线。
   输出：pts（x, z）、lanes 每条 [点起, 点数, 信号 0 无 / 1 南北 / 2 东西 / 3 十字路口南北 / 4 十字路口东西, 限速, 后继 ×4]"""
import numpy as np
HW = lambda k: 13.0 if k % 2 == 0 else 8.0
EXC = [(-840, -840, -600, -600), (600, -720, 840, -480), (-840, 480, -600, 720), (-118, 262, 118, 478)]      # 最后一块 = MC-01 樱丘街区（坡道另接）；前 三个分区（CE-01 改过地形和楼）
MACHI = [(57, 250), (53.5, 272), (46, 294), (34, 315), (20, 335), (9.5, 356), (4.5, 378), (3, 400), (3, 440), (3, 480)]      # 和 city_machi/layout.py 的 MAIN 一致
POCK = [(720, 240), (-240, 720), (240, -720)]      # 异象口袋
# 中心区：路口（名字 → 位置）和路（两端、途经点、半宽）；R = 接到环路上
CN = {"sc": (-5, -2), "w109": (-108, -4), "koen": (24, -103), "meiji": (165, -12)}
CR = [("w109", "R", [(-150, 9), (-200, 24), (-246, 38)], 6.5), ("sc", "w109", [(-40, -4), (-72, -4)], 8.5), ("w109", "R", [(-140, -22), (-174, -45), (-205, -60), (-240, -74)], 6.5), ("sc", "koen", [(5, -30), (14, -68)], 7.0), ("koen", "R", [(25, -140), (25, -190), (25, -246)], 7.0),
      ("koen", "R", [(-20, -112), (-72, -124), (-135, -138), (-170, -150), (-196, -166)], 6.0), ("sc", "meiji", [(40, 3), (80, 1), (120, -4)], 8.0), ("meiji", "R", [(200, -14), (248, -25)], 8.0), ("meiji", "R", [(164, -60), (158, -130), (156, -206)], 11.0), ("meiji", "R", [(178, 20), (196, 62), (214, 104), (222, 124)], 11.0)]

# 每条路两头的车道离路口中心多远收住（米）：停在斑马线外 1.3 米。量自 city_hero/street_lines.py 的过街口（SCN-11：原来一律 15 米，109、公园通、明治通路口的车正好停在斑马线上）
CUT = [(20.1, 5), (19, 18.8), (15, 5), (19, 15.1), (21.8, 5), (19.1, 5), (19, 25.7), (27.5, 5), (15, 5), (23.8, 5)]


def rs(p, step):
    p = np.asarray(p, float); d = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; n = max(2, int(round(d[-1] / step)) + 1); t = np.linspace(0, d[-1], n); return np.stack([np.interp(t, d, p[:, 0]), np.interp(t, d, p[:, 1])], 1)
def rs3(p, y, step):
    """同 rs，再把每点的高度 y 按同样的弧长插值带过去（高架 / 桥上的车道）"""
    p = np.asarray(p, float); y = np.asarray(y, float); d = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; n = max(2, int(round(d[-1] / step)) + 1); t = np.linspace(0, d[-1], n)
    return np.stack([np.interp(t, d, p[:, 0]), np.interp(t, d, p[:, 1])], 1), np.interp(t, d, y)
def smooth(p, step=4.0, k=3):
    q = rs(p, 2.0)
    for _ in range(k * 4): q[1:-1] = (q[:-2] + q[1:-1] * 2 + q[2:]) / 4
    return rs(q, step)
def snap(p, hw):
    """把手点的路线吸到路面正中：沿垂直方向 ±9 米找离路边最远的点，再抹平"""
    import cv2, sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/../city_coast"); import grid
    r = (grid.ground()[..., 0] == 1).astype(np.uint8); D = np.minimum(cv2.distanceTransform(r, cv2.DIST_L2, 5), hw + 1); q = rs(p, 2.0)
    for _ in range(3):
        t = np.gradient(q, axis=0); t /= np.hypot(t[:, 0], t[:, 1])[:, None]; n = np.stack([t[:, 1], -t[:, 0]], 1); o = np.arange(-9, 9.1, .5); c = q[:, None] + n[:, None] * o[None, :, None]; d = D[np.clip((c[..., 1] + 1024).astype(int), 0, 2047), np.clip((c[..., 0] + 1024).astype(int), 0, 2047)]; w = np.clip(d - d.max(1, keepdims=True) + 1.2, 0, None) * np.exp(-(o / 7) ** 2)[None]; e = (w * o).sum(1) / np.maximum(w.sum(1), 1e-6)
        k = np.ones(13) / 13; e = np.convolve(np.pad(e, 6, mode="edge"), k, "valid"); q = q + n * e[:, None]
    return q
def off(p, o):
    """往行进方向的左边移 o 米（左 = up × 前 = (dz, −dx)）"""
    t = np.gradient(p, axis=0); t /= np.hypot(t[:, 0], t[:, 1])[:, None]; return p + np.stack([t[:, 1], -t[:, 0]], 1) * o
def bez(a, da, b, db):
    k = np.hypot(*(b - a)) * .42; t = np.linspace(0, 1, max(4, int(np.hypot(*(b - a)) / 2.6)))[:, None]; p1, p2 = a + da * k, b - db * k; return a * (1 - t) ** 3 + 3 * p1 * t * (1 - t) ** 2 + 3 * p2 * t * t * (1 - t) + b * t ** 3


class Net:
    def __init__(s): s.L = []      # [点, 信号, 限速, 后继, 每点高度（None = 烘焙时按地面补）]
    def add(s, p, sig, v, y=None): s.L.append([np.asarray(p, float), sig, v, [], None if y is None else np.asarray(y, float)]); return len(s.L) - 1
    def link(s, a, b, v=6.0):
        """a 的尾接到 b 的头，中间补一条弯（两头都带高度的，弯上的高度线性过渡）"""
        A, B = s.L[a][0], s.L[b][0]; da = A[-1] - A[-2]; db = B[1] - B[0]; da /= np.hypot(*da); db /= np.hypot(*db); c = bez(A[-1], da, B[0], db)
        ya, yb = s.L[a][4], s.L[b][4]; y = np.linspace(ya[-1], yb[0], len(c)) if ya is not None and yb is not None else None
        q = s.add(c, 0, v, y); s.L[a][3].append(q); s.L[q][3].append(b); return q


def build():
    N = Net(); bad = lambda x, z: any(a < x < c and b < z < d for a, b, c, d in EXC); nd = {}; into, outof = {}, {}; ok = lambda i, j: abs(i) <= 7 and abs(j) <= 7 and np.hypot(i, j) * 120 > 300 and not bad(i * 120, j * 120) and not any(np.hypot(i * 120 - x, j * 120 - z) < 40 for x, z in POCK)
    def road(a, b, p, w, sa, sb, trim=(0, 0), v=11.0, lanes=None, y=None):
        """一条双向路：a → b 的中心线 p，半宽 w；sa / sb = 到 a / b 那头的信号；lanes = [(离中线, 第几道)] 自定车道；y = 中线每点高度（高架 / 桥，CU-01）"""
        if y is None: p = rs(p, 4.0); yy = None
        else: p, yy = rs3(p, y, 4.0)
        s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; keep = (s >= trim[0]) & (s <= s[-1] - trim[1]); p = p[keep]; yy = None if yy is None else yy[keep]
        if lanes is None: lanes = [(2.4, 0), (6.4, 1)] if w > 12 else ([(2.4, 0)] if w < 7.5 else [(3.2, 0)]); lanes = [(3.2, 0), (6.8, 1)] if w > 12 else ([(1.65, 0)] if w < 5 else lanes)
        for o, k in lanes:
            f = N.add(off(p, o), sb, v, yy); r = N.add(off(p[::-1], o), sa, v, None if yy is None else yy[::-1]); outof.setdefault(a, []).append((f, k, len(lanes))); into.setdefault(b, []).append((f, k, len(lanes))); outof.setdefault(b, []).append((r, k, len(lanes))); into.setdefault(a, []).append((r, k, len(lanes)))
    # 外城方格
    for i in range(-7, 8):
        for j in range(-7, 8):
            for di, dj in ((1, 0), (0, 1)):
                a, b = (i, j), (i + di, j + dj); p = np.array([a, b], float) * 120
                if not (ok(*a) and ok(*b)) or bad(*p.mean(0)): continue
                k = j if di else i; cr = lambda n: HW(n[0] if di else n[1]) + 5.0; road(a, b, p, HW(k), 2 if di else 1, 2 if di else 1, (cr(a), cr(b)))
    # 中心区
    rim = []
    for (a, b, via, w), cut in zip(CR, CUT):
        p = [CN[a]] + via + ([CN[b]] if b != "R" else []); e = b if b != "R" else ("R", len(rim)); q = smooth(snap(p, w)); d0 = q[3] - q[0]; d1 = q[-1] - q[-4]; ax = lambda d, n: (2 if abs(d[0]) > abs(d[1]) else 1) + (2 if n == "sc" else 0)
        if b == "R": rim.append((e, q[-1]))
        road(a, e, q, w, ax(d0, a), 0 if b == "R" else ax(d1, b), cut, 9.0)
    for q, (x, z) in (((0, -3), (0, -258)), ((3, 0), (258, 0)), ((-3, 0), (-258, 0))):      # 四条大路接环路
        e = ("R", len(rim)); d = np.array([x, z]) / 258.0; rim.append((e, d * 272)); road(q, e, np.array([np.array(q) * 120.0, d * 272]), 13.0, 1 if x == 0 else 2, 0, (13 + 5, 2))
    # MC-01 樱丘坡道：(0, 480) 路口 → 环路，窄路一来一回
    import os, sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/../city_machi"); from fields import smooth as sm; import importlib.util as iu; sp_ = iu.spec_from_file_location("mc_layout", os.path.dirname(os.path.abspath(__file__)) + "/../city_machi/layout.py"); ml = iu.module_from_spec(sp_); sp_.loader.exec_module(ml); MHW = ml.MHW; m = sm(MACHI, 2.0, 60)[::-1]; m = np.vstack([[0.0, 480.0], m[m[:, 1] < 470]]); m = m[np.hypot(m[:, 0], m[:, 1]) > 264]; e = ("R", len(rim)); rim.append((e, m[-1] / np.hypot(*m[-1]) * 272)); road((0, 4), e, m, float(MHW), 1, 0, (18, 8), 7.0)      # CU-01：坡道放宽到 13 米车行道（半宽读 layout.MHW）
    # 环路：外侧车道顺着转（从 +x 往 +z），到每个接口先出后进；内侧反方向一整圈
    ev = sorted((float(np.arctan2(p[1], p[0])) % (2 * np.pi), e, np.hypot(*p) < 258) for e, p in rim); RO, RI = 263.5, 252.5; arc = lambda r, a, b: np.stack([np.cos(np.linspace(a, b, max(3, int(abs(b - a) * r / 4)))) * r, np.sin(np.linspace(a, b, max(3, int(abs(b - a) * r / 4)))) * r], 1)
    for inner in (False, True):      # 外侧接口接外圈、内侧接口接内圈（都是左转，不穿对面的车）
        E = [(t, e) for t, e, i in ev if i == inner]; r = RI if inner else RO; sg = -1 if inner else 1; E = E[::-1] if inner else E; dl = .062; seg = []
        for k, (t, e) in enumerate(E): t2 = E[(k + 1) % len(E)][0]; t2 = t + sg * ((sg * (t2 - t)) % (2 * np.pi)); seg.append((N.add(arc(r, t + sg * dl, t2 - sg * dl), 0, 10.0), E[(k + 1) % len(E)][1]))
        for k, (a, e) in enumerate(seg):
            nx = seg[(k + 1) % len(seg)][0]; N.link(a, nx, 10.0)
            for f, *_ in outof.get(e, [])[-1:]: N.link(a, f)
            for f, *_ in into.get(e, []): N.link(f, nx)
    # CU-01：湾岸线高架、引桥 + 悬索桥、海湾新城路网和 C 字高架（车道带高度；见 up_lanes.py）
    import up_lanes; UP = up_lanes.extend(N, road, into, outof)
    def spare():      # 没接上的车道：接到同号车道上（直行 / 转弯都行），再没有就算了
        for n in into:
            if n[0] == "R": continue
            for a, ka, na in into[n]:
                if N.L[a][3]: continue
                A = N.L[a][0]; da = A[-1] - A[-2]; da /= np.hypot(*da)
                for b, kb, nb in outof.get(n, []):
                    B = N.L[b][0]; db = B[1] - B[0]; db /= np.hypot(*db)
                    if da @ db > -.75 and (kb == ka or nb == 1): N.link(a, b, 5.0); break
    # 普通路口：直行同车道；左转从左道、右转从右道（窄路只有一条道）
    for n in into:
        if n[0] == "R": continue
        for a, ka, na in into[n]:
            for b, kb, nb in outof.get(n, []):
                A, B = N.L[a][0], N.L[b][0]; da, db = A[-1] - A[-2], B[1] - B[0]; da /= np.hypot(*da); db /= np.hypot(*db); c = da @ db; left = da[1] * db[0] - da[0] * db[1]
                if c < -.75: continue
                kd = "s" if c > .72 else ("l" if left > 0 else "r")
                if kd == "s" and (ka != min(kb, na - 1) if na >= nb else kb != ka): continue
                if kd == "l" and (ka != na - 1 or kb != nb - 1): continue
                if kd == "r" and (ka != 0 or kb != 0): continue
                N.link(a, b, 9.0 if kd == "s" else 5.0)
    spare(); up_lanes.finish(N, into, outof, UP); return N


def pack(N, with_y=False):
    """with_y：再多给一列每点高度（NaN = 没给，烘焙时按地面补）"""
    pts = []; rows = []; ys = []; n = 0
    for p, sig, v, nx, y in N.L:
        nx = list(dict.fromkeys(nx))[:4]
        st = 3.0
        if sig == 0:      # 路口弯道 / 掉头这种短车道：按长度加密（最短 1 米一点），车头不会一格格地转
            ln_ = float(np.hypot(*np.diff(np.asarray(p, float), axis=0).T).sum()); st = min(3.0, max(1.0, ln_ / 12.0))
        if y is None: p = rs(p, st); y = np.full(len(p), np.nan)
        else: p, y = rs3(p, y, st)
        rows.append([n, len(p), sig, int(v * 10)] + nx + [-1] * (4 - len(nx))); pts.append(p); ys.append(y); n += len(p)
    return (np.vstack(pts), np.array(rows), np.concatenate(ys)) if with_y else (np.vstack(pts), np.array(rows))


if __name__ == "__main__":
    import sys, cv2; sys.path.insert(0, __file__.replace("\\", "/").rsplit("/", 1)[0] + "/../city_coast"); import grid
    N = build(); P, Ln = pack(N); g = grid.ground()[..., 0]; b = grid.bid(); c = g[(P[:, 1] + 1024).astype(int), (P[:, 0] + 1024).astype(int)]; print("车道", len(Ln), "点", len(P), "不在路面上的点", int((c != 1).sum()), "没有后继的车道", int((Ln[:, 4] < 0).sum())); bad = P[c != 1]; print(np.unique(np.round(bad / 20) * 20, axis=0)[:40].tolist())
    q = np.array([(220, 220, 214), (120, 120, 126), (190, 205, 235), (150, 205, 160), (90, 90, 180), (0, 0, 0), (220, 220, 220)], np.uint8)[g]; q[b > 0] = 250; R = 420; q = cv2.resize(q[1024 - R:1024 + R, 1024 - R:1024 + R], None, fx=2, fy=2, interpolation=cv2.INTER_NEAREST)
    for s, k, sig, v, *_ in Ln: p = np.round((P[s:s + k] + R) * 2).astype(np.int32); cv2.polylines(q, [p], False, {0: (40, 160, 40), 1: (220, 60, 60), 2: (40, 60, 220), 3: (220, 0, 220), 4: (0, 160, 220)}[int(sig)], 1, cv2.LINE_AA); cv2.circle(q, tuple(int(v) for v in p[-1]), 3, (0, 0, 0), -1)
    cv2.imencode(".jpg", q)[1].tofile("_shots/preview/_cl_net.jpg")
