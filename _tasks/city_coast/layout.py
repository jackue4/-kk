"""CO-01 涩谷海岸 · 布局（离线）：海岸线、山、公路、铁路、天空轨道的平面和纵断面，全部由这里的控制点算出来。
   坐标同游戏：x 东、z 南、y 上，米。城市正方形 ±960 不动，四边高度 15.42，外面这一圈是新的。
   公路「热海峠线」的平面直接用用户给的真实数据（_tasks/worlds/atami_coast：熱海箱根峠線，OSM），相似变换搬到城北。"""
import json
import numpy as np, cv2

HERE = __file__.replace("\\", "/").rsplit("/", 1)[0]
ROOT = HERE + "/../.."
CELL = 2.0
HALF = 2048.0
N = 2049                     # 顶点格，x = -2048 + 2 i
EDGE_Y = 15.42
SEA = 2.0
CITY = 960.0
AX = np.arange(N) * CELL - HALF
XX, ZZ = np.meshgrid(AX, AX)


def smooth1(a, s, closed=False):
    if s <= 0: return a.copy()
    r = int(s * 3.5) + 1; k = np.exp(-0.5 * (np.arange(-r, r + 1) / s) ** 2); k /= k.sum()
    a = np.asarray(a, float)
    b = a[:, None] if a.ndim == 1 else a
    if closed:
        p = np.vstack([b[-r:], b, b[:r]])
    else:                    # 端点做点对称延拓：首尾位置、方向都不变
        p = np.vstack([2 * b[0] - b[r:0:-1], b, 2 * b[-1] - b[-2:-r - 2:-1]])
    o = np.stack([np.convolve(p[:, i], k, "valid") for i in range(b.shape[1])], 1)
    return o[:, 0] if a.ndim == 1 else o


def arc(p):
    return np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])


def resample(p, step, extra=None):
    p = np.asarray(p, float); s = arc(p); n = max(2, int(round(s[-1] / step)) + 1); t = np.linspace(0, s[-1], n)
    o = np.stack([np.interp(t, s, p[:, i]) for i in range(p.shape[1])], 1)
    return o if extra is None else (o, np.interp(t, s, extra))


def catmull(P, step=2.0, closed=False):
    """过控制点的向心 Catmull-Rom，再按弧长重采样"""
    P = np.asarray(P, float)
    Q = np.vstack([P[-1], P, P[0], P[1]]) if closed else np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for i in range(1, len(Q) - 2):
        a, b, c, d = Q[i - 1:i + 3]
        t0 = 0; t1 = t0 + np.linalg.norm(b - a) ** .5; t2 = t1 + np.linalg.norm(c - b) ** .5; t3 = t2 + np.linalg.norm(d - c) ** .5
        n = max(4, int(np.linalg.norm(c - b) / 1.0)); t = np.linspace(t1, t2, n, endpoint=False)[:, None]
        A1 = (t1 - t) / (t1 - t0) * a + (t - t0) / (t1 - t0) * b; A2 = (t2 - t) / (t2 - t1) * b + (t - t1) / (t2 - t1) * c
        A3 = (t3 - t) / (t3 - t2) * c + (t - t2) / (t3 - t2) * d
        B1 = (t2 - t) / (t2 - t0) * A1 + (t - t0) / (t2 - t0) * A2; B2 = (t3 - t) / (t3 - t1) * A2 + (t - t1) / (t3 - t1) * A3
        out.append((t2 - t) / (t2 - t1) * B1 + (t - t1) / (t2 - t1) * B2)
    out.append(P[:1] if closed else P[-1:])
    return resample(np.vstack(out), step)


def radius(p):
    d1 = np.gradient(p[:, :2], axis=0); d2 = np.gradient(d1, axis=0)
    k = np.abs(d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]) / np.maximum((d1 ** 2).sum(1) ** 1.5, 1e-9)
    return 1 / np.maximum(k, 1e-6)


def relax_radius(p, rmin, it=600):
    """把弯急过 rmin 的地方抹到够大（只动急弯附近）"""
    p = p.copy()
    for _ in range(it):
        r = radius(p); bad = r < rmin; bad[:3] = bad[-3:] = False
        if not bad.any(): break
        w = smooth1(bad.astype(float), 4); w = np.clip(w * 3, 0, 1)[:, None]; w[:2] = w[-2:] = 0
        p = p * (1 - w) + smooth1(p, 5) * w
    return resample(p, 2.0)


def grade_limit(s, y, g, pins=()):
    """纵断面：坡度不超过 g，先平滑再夹；pins = [(s, y)] 必须经过"""
    y = y.copy(); ds = np.diff(s)
    for _ in range(60):
        y = smooth1(y, 8)
        for ps, py in pins:
            i = int(np.argmin(np.abs(s - ps))); w = np.exp(-((s - ps) / 30.0) ** 2); y += (py - y[i]) * w
        dy = np.diff(y); lim = np.clip(dy, -g * ds, g * ds); err = np.concatenate([[0], np.cumsum(lim - dy)]); y = y + err - np.linspace(0, err[-1], len(y))
    return y


def hermite(p0, d0, p1, d1, n=64, k=1.0):
    t = np.linspace(0, 1, n)[:, None]; L = np.linalg.norm(np.subtract(p1, p0)) * k
    p0, p1 = np.array(p0, float), np.array(p1, float); m0 = np.array(d0, float) * L; m1 = np.array(d1, float) * L
    return (2 * t**3 - 3 * t**2 + 1) * p0 + (t**3 - 2 * t**2 + t) * m0 + (-2 * t**3 + 3 * t**2) * p1 + (t**3 - t**2) * m1


# ------------------------------------------------------------------ 海岸线（顺时针，闭合）
COAST = [(1062, -940), (1062, -600), (1062, -200), (1062, 200), (1062, 600), (1062, 930), (1046, 1070), (985, 1168), (860, 1186), (600, 1174), (330, 1190), (60, 1204),
         (-200, 1190), (-430, 1182), (-620, 1176), (-820, 1190), (-980, 1216), (-1130, 1186), (-1290, 1090), (-1400, 960), (-1452, 800), (-1500, 620),
         (-1476, 430), (-1540, 250), (-1512, 60), (-1580, -120), (-1610, -300), (-1540, -470), (-1600, -650), (-1560, -830), (-1640, -1010), (-1600, -1200),
         (-1650, -1400), (-1560, -1600), (-1380, -1690), (-1150, -1640), (-930, -1720), (-700, -1690), (-480, -1770), (-240, -1700), (0, -1750), (250, -1690),
         (480, -1740), (720, -1660), (930, -1600), (1040, -1450), (1070, -1250), (1078, -1080)]


def coastline():
    p = catmull(COAST, 4.0, True)[:-1]
    rng = np.random.default_rng(7); n = len(p)
    # 北岸西岸是岩岸：加一点参差；东边码头、南边沙滩保持干净
    rough = np.clip((-p[:, 1] - 1000) / 300, 0, 1) + np.clip((-p[:, 0] - 1250) / 150, 0, 1); rough = np.clip(rough, 0, 1)
    d = np.gradient(p, axis=0); nrm = np.stack([d[:, 1], -d[:, 0]], 1); nrm /= np.linalg.norm(nrm, axis=1)[:, None]
    nz = smooth1(rng.normal(size=n), 6, True) * 22 + smooth1(rng.normal(size=n), 2, True) * 6
    return p + nrm * (nz * smooth1(rough, 10, True))[:, None]


# ------------------------------------------------------------------ 公路
# 热海峠線（熱海箱根峠線）真实数据：4.6 公里、爬 240 米、10 个发卡弯、平均坡 5~6%。每 30 米才一个点，缩进城北这条 740 米宽的带子里发卡弯会糊掉，
# 所以平面按它的特征重排：六连发卡（腿长 210、腿距 52）→ 山脊 → 高架桥 → 隧道 → 峠顶
def switchback(x0, x1, z0, dz, n):
    """n 条腿，从东往西进第一条；返回控制点（弯头是半圆）"""
    out = []; r = dz * 0.5
    for i in range(n):
        z = z0 - dz * i; west = i % 2 == 0; a, b = (x1, x0) if west else (x0, x1)
        wob = 7.0 * (1 if west else -1)
        out += [(a, z), (a + (b - a) * 0.33, z - wob * 0.5), (a + (b - a) * 0.67, z + wob * 0.4), (b, z)]
        if i < n - 1:
            sx = -1 if west else 1
            for t in (45, 90, 135):
                t = np.radians(t); out.append((b + sx * r * 1.05 * np.sin(t), z - r + r * np.cos(t)))
    return out


ROADS = {}


def road(name, pts, w, y=None, g=0.09, rmin=26.0, kind="coast", plan_smooth=5.0, **kw):
    p = catmull(pts, 2.0); p = resample(smooth1(p, plan_smooth), 2.0); p = relax_radius(p, rmin)
    s = arc(p); ys = np.interp(s / s[-1], [a for a, _ in y], [b for _, b in y]) if y is not None else None
    if ys is not None:
        ys = grade_limit(s, ys, g, [(0.0, y[0][1]), (s[-1], y[-1][1])])
    r = {"name": name, "p": p, "s": s, "y": ys, "w": w, "kind": kind, "tunnels": [], "bridges": []}; r.update(kw); ROADS[name] = r
    return r


def frac_near(p, s, q):
    return float(s[int(np.argmin(((p - np.asarray(q, float)) ** 2).sum(1)))])


def build_roads():
    ROADS.clear()
    # 1 南岸海滨大道（国道 134 的样子）：城东南角 → 江之岛口 → 西南角，再爬上西崖
    P = [(960, 930), (960, 985), (966, 1040), (940, 1092), (880, 1112), (760, 1113), (480, 1113), (240, 1113), (0, 1113), (-240, 1113), (-480, 1113), (-640, 1113), (-780, 1116), (-900, 1124),
         (-1010, 1112), (-1110, 1050), (-1190, 950), (-1228, 830), (-1205, 700), (-1190, 590), (-1235, 480), (-1325, 400), (-1352, 290), (-1290, 190), (-1262, 80), (-1330, -30),
         (-1410, -130), (-1425, -270), (-1352, -380), (-1290, -480), (-1318, -610), (-1400, -700), (-1415, -830), (-1330, -920), (-1262, -1010), (-1290, -1130), (-1330, -1230), (-1290, -1325), (-1200, -1352)]
    p = catmull(P, 2.0); s = arc(p); T = s[-1]
    f = lambda q: frac_near(p, s, q) / T
    r = road("coast", P, 10.0, [(0, EDGE_Y), (f((960, 985)), EDGE_Y), (f((900, 1110)), 7.0), (f((480, 1113)), 6.2), (f((-480, 1113)), 6.2), (f((-760, 1116)), 6.6), (f((-985, 1118)), 14.6), (f((-1110, 1050)), 17.0),
                                (f((-1190, 590)), 40.0), (f((-1352, 290)), 60), (f((-1410, -130)), 88), (f((-1290, -480)), 112), (f((-1400, -760)), 132), (f((-1290, -1130)), 160), (f((-1290, -1325)), 170), (1, 171)], g=0.085, rmin=32)
    # 2 热海峠線：六连发卡 → 山脊 → 高架桥 → 隧道 → 峠顶
    SW = switchback(330, 540, -1066, 52, 7)
    P2 = [(962, -930), (964, -990), (968, -1050), (930, -1088), (850, -1096), (740, -1082), (640, -1068)] + SW + [(230, -1392), (140, -1420), (50, -1404), (-40, -1380), (-150, -1392), (-260, -1418), (-370, -1392),
          (-480, -1372), (-590, -1400), (-700, -1436), (-800, -1420), (-880, -1370), (-905, -1300), (-965, -1268), (-1015, -1310), (-1010, -1385), (-1030, -1450), (-1095, -1470), (-1150, -1425), (-1200, -1352)]
    p = catmull(P2, 2.0); s = arc(p); T = s[-1]; f = lambda q: frac_near(p, s, q) / T
    road("touge", P2, 8.6, [(0, EDGE_Y), (f((964, -990)), EDGE_Y), (f((740, -1082)), 16.6), (f((540, -1066)), 19.5), (f((435, -1378)), 112), (f((230, -1392)), 122), (f((-150, -1392)), 132), (f((-480, -1372)), 142), (f((-800, -1420)), 150), (f((-1010, -1385)), 162), (1, 171)],
         g=0.095, rmin=17.0, plan_smooth=3.0)
    # 3 北岬海岸路 + 长隧道：东北角 → 北岸崖路 → 穿山隧道回到城北大道
    P3 = [(966, -1045), (990, -1110), (1012, -1190), (1018, -1290), (985, -1420), (900, -1520), (760, -1580), (620, -1640), (470, -1668), (300, -1622), (140, -1640), (-20, -1672), (-180, -1640), (-330, -1652), (-440, -1630), (-480, -1540), (-480, -1400), (-480, -1200), (-480, -1060), (-480, -960)]
    # 4 连接路：城西、城北
    t = ROADS["touge"]; y0 = float(np.interp(frac_near(t["p"], t["s"], (966, -1045)), t["s"], t["y"]))
    road("north", P3, 8.6, [(0, y0), (0.06, y0 - 1.5), (0.12, 13), (0.45, 11), (0.72, 12.5), (0.86, 14), (1, EDGE_Y)], g=0.08, rmin=40)
    road("west_link", [(-960, 480), (-1030, 480), (-1100, 500), (-1150, 545), (-1193, 610)], 8.0, None, rmin=30)
    road("north_link", [(480, -960), (480, -1000), (484, -1035), (497, -1067)], 8.0, None, rmin=26)
    for x in (720, 480, 240, 0, -240, -480, -720):
        road("s%d" % x, [(x, 960), (x, 1030), (x, 1113)], 9.0, None, rmin=200, plan_smooth=0)
    # 5 江之岛大桥
    road("island", [(-600, 1113), (-600, 1180), (-585, 1290), (-560, 1400), (-545, 1480)], 8.0, None, rmin=120)
    return ROADS


# 镇子南北支路的纵断面跟着街区地面走（地面 = terrain.py 南岸剖面 + 海滨大道往下拉，街区中间实测，s = z - 960）。
# 原来是 984→1078 一条直坡，比街区地面高出最多 1.6 米，横巷口成了 35% 的路堤坡、路边还起了护栏
TOWN_S = [22, 28, 34, 40, 46, 52, 58, 64, 70, 76, 82, 88, 94, 100, 106, 112, 118]
TOWN_Y = [15.37, 14.81, 14.22, 13.59, 12.93, 12.24, 11.52, 10.77, 10.01, 9.26, 8.56, 7.93, 7.41, 7.01, 6.75, 6.58, 6.49]
ISLE = (-530.0, 1575.0)
WHEEL = (1030.0, 37.5, -474.0)      # 滨水步道摩天轮的轮轴。原来在 z = -330，湾岸线高架两幅桥面从转盘里穿过去；这里离桥面 50 米，两边的营地（z -444、-504）都在底座 22 米以外（SCN-11）
XDROP, XFLAT = .095, 9.0      # 道口：路面（网格另加 3 厘米）比轨顶低 6.5 厘米，铺板和轨顶齐平；斜穿的那处沿公路前后各放平 9 米
ALL = []
RAILS = {}
PADS = [(-1232.0, -1372.0, 26.0, 171.0), (-1275.0, -1418.0, 40.0, 171.0)]      # 峠顶观景台 / 车站


def island_line():
    a = np.linspace(0, 2 * np.pi, 120, endpoint=False); rng = np.random.default_rng(3); n = smooth1(rng.normal(size=120), 3, True) * 16
    r = 128 + 26 * np.cos(2 * a + 0.6) + n
    return np.stack([ISLE[0] + np.cos(a) * r * 1.12, ISLE[1] + np.sin(a) * r * 0.92], 1)


def build_rails():
    """落地的铁轨（走廊）：东侧海上高架 → 东南角道口 → 南岸江之电 → 钻过海滨大道 → 西崖脚下。天空轨道在 sky.py"""
    RAILS.clear(); ALL.clear()
    P = [(1290, -800), (1290, -400), (1290, 0), (1290, 400), (1288, 640), (1268, 800), (1210, 940), (1110, 1040), (1000, 1082), (900, 1088), (600, 1088), (300, 1088), (0, 1088), (-300, 1088), (-600, 1088), (-800, 1089), (-900, 1096), (-1000, 1128), (-1100, 1130),
         (-1210, 1068), (-1300, 980), (-1365, 860), (-1405, 720), (-1432, 590), (-1425, 440), (-1466, 290), (-1462, 130), (-1492, -20), (-1532, -180), (-1540, -330), (-1500, -460)]
    p = catmull(P, 2.0); p = resample(smooth1(p, 14), 2.0); s = arc(p); T = s[-1]; f = lambda q: frac_near(p, s, q) / T
    y = np.interp(s / T, [0, f((1210, 940)), f((1000, 1082)), f((900, 1088)), f((-800, 1089)), f((-1000, 1128)), f((-1300, 980)), f((-1430, 590)), 1], [5.4, 5.4, 6.9, 6.9, 6.9, 7.2, 9.0, 10.0, 12.0])
    r = {"name": "rail", "p": p, "s": s, "y": grade_limit(s, y, 0.03), "w": 4.4, "kind": "wrail", "tunnels": [], "bridges": [], "shoulder": 1.0, "wall": 5.0, "clear": 6.2}
    r["bridges"].append((0.0, frac_near(p, s, (1060, 1064)), 0)); RAILS["rail"] = r
    R = ROADS; at = lambda r, q: frac_near(r["p"], r["s"], q)
    yat = lambda r, q: float(np.interp(at(r, q), r["s"], r["y"]))
    for k, v in R.items(): v.setdefault("shoulder", 1.0); v.setdefault("wall", 5.0); v.setdefault("clear", 6.4)
    c = R["coast"]; c["kind"] = "mount"; R["touge"]["kind"] = "mount"; R["north"]["kind"] = "mount2"
    # 支路的纵断面：两头接到主路 / 城边的高度，过铁轨的地方和轨面一样高
    def prof(n, knots, g=0.12): v = R[n]; s = v["s"]; v["y"] = grade_limit(s, np.interp(s, [a for a, _ in knots], [b for _, b in knots]), g, [(0, knots[0][1]), (s[-1], knots[-1][1])])
    w = R["west_link"]; e = w["p"][-1]; prof("west_link", [(0, EDGE_Y), (44, EDGE_Y), (w["s"][-1], yat(c, e))]); w["kind"] = "mount2"
    w = R["north_link"]; e = w["p"][-1]; prof("north_link", [(0, EDGE_Y), (20, EDGE_Y), (w["s"][-1], yat(R["touge"], e))]); w["kind"] = "flat"
    for w in (R["west_link"], R["north_link"]): s = w["s"]; y = w["y"].copy(); i = int(np.argmin(np.abs(s - 60))); k = s < s[i]; h = R['coast' if w is R['west_link'] else 'touge']; D = np.hypot(w['p'][:, None, 0] - h['p'][None, :, 0], w['p'][:, None, 1] - h['p'][None, :, 1]); j = D.argmin(1); m = D.min(1) < h['w'] / 2 + w['w'] / 2 + 2.5; yh = h['y'][j]; i = int(np.nonzero(m)[0][0]); y = np.where(m, yh, EDGE_Y + (yh[i] - EDGE_Y) * np.clip((s - 20) / (s[i] - 20), 0, 1)); z = smooth1(y, 4); y = np.where(m, yh, z); y[s < 16] = EDGE_Y; w["y"] = y; print('接入坡', round((yh[i] - EDGE_Y) / (s[i] - 20), 3))      # 还在城边大道范围里的一段是平的
    for n, v in R.items():
        if n[0] == "s" and n[1:].lstrip("-").isdigit():
            s = v["s"]; x = v["p"][0, 0]; yy = np.interp(s, [0, 16] + TOWN_S + [121, 125, 138, 153], [EDGE_Y, EDGE_Y] + TOWN_Y + [6.5, 6.9, 6.9, yat(c, (x, 1113))]); v["y"] = smooth1(yy, 4); v["y"][s < 17] = EDGE_Y; v["kind"] = "flat"
    v = R["island"]; s = v["s"]; v["y"] = smooth1(np.interp(s, [0, 8, 60, s[-1] * .5, s[-1] - 30, s[-1]], [yat(c, (-600, 1113)), yat(c, (-600, 1113)), 8.2, 9.6, 6.6, 6.2]), 8); v["kind"] = "flat"; v["bridges"] = [(18.0, s[-1] - 34, 0)]
    # 海滨大道：东南角过铁轨的地方高度对齐；西南角从铁轨上面跨过去（跨线桥）
    rs, cs = r["p"], c["p"]
    D = np.hypot(cs[:, None, 0] - rs[None, :, 0], cs[:, None, 1] - rs[None, :, 1]); XG = []
    while True:
        i, j = np.unravel_index(np.argmin(D), D.shape)
        if D[i, j] > 2.5: break
        XG.append((i, j)); D[max(0, i - 60):i + 60] = 99
    XG.sort(); c["cross"] = XG
    i, j = XG[0]; c["y"] = c["y"] + (r["y"][j] - c["y"][i]) * np.exp(-((c["s"] - c["s"][i]) / 85) ** 2)
    # SCN-11：铁轨 45° 斜穿这里，铺板沿公路占 ±8.4 米。整块铺板底下的路面都得是平的，不然铺板和钢轨被还在下坡的路面埋掉
    sc = c["s"][i]; yx = r["y"][j] - XDROP; k = smooth1(np.interp(c["s"], [0, 46, sc - XFLAT - 11, sc], [EDGE_Y, EDGE_Y, yx, yx]), 3.5); t_ = np.clip((c["s"] - sc - XFLAT) / 40, 0, 1); t_ = t_ * t_ * (3 - 2 * t_)
    c["y"] = np.where(c["s"] < sc - XFLAT, k, yx * (1 - t_) + c["y"] * t_); c["y"][c["s"] < 36] = EDGE_Y
    # 南北支路过铁轨：前后 5 米放平到同一个高度，再用 12 米接回原来的纵断面
    for n, v in R.items():
        if n[0] == "s" and n[1:].lstrip("-").isdigit():
            m = int(np.argmin(np.abs(v["p"][:, 1] - 1088))); yr = r["y"][int(np.argmin(np.hypot(*(rs - v["p"][m]).T)))] - XDROP; t_ = np.clip((np.abs(v["s"] - v["s"][m]) - 5) / 12, 0, 1); t_ = t_ * t_ * (3 - 2 * t_); v["y"] = yr * (1 - t_) + v["y"] * t_
    for i, j in XG[1:]: print("跨线桥 净空", round(c["y"][i] - r["y"][j], 1)); c["bridges"].append((c["s"][i] - 34, c["s"][i] + 34, 0))
    S = lambda r, a, b: (at(r, a), at(r, b))
    c["tunnels"] += [S(c, (-1408, -110), (-1425, -275)), S(c, (-1400, -700), (-1395, -855))]
    c["bridges"] += [(*S(c, (-1322, 222), (-1262, 96)), 34)]
    t = R["touge"]; t["tunnels"] += [S(t, (-610, -1408), (-778, -1428))]; t["bridges"] += [(*S(t, (-70, -1383), (-210, -1410)), 46)]
    n = R["north"]; n["tunnels"] += [S(n, (-480, -1545), (-480, -1010))]
    ALL.extend([R["north"], r, R["touge"], c] + [v for k, v in R.items() if k not in ("north", "touge", "coast")])


def draw_rails(img):
    for r in ALL:
        q = np.round((r["p"] + HALF) / CELL).astype(np.int32); cv2.polylines(img, [q], False, (60, 120, 60) if r["name"] == "rail" else (70, 70, 78), 2 if r["name"] == "rail" else 4)


if __name__ == "__main__":
    build_roads()
    for k, r in ROADS.items():
        rr = radius(r["p"]); g = np.abs(np.gradient(r["y"], r["s"])).max() if r["y"] is not None else 0
        print("%-11s 长 %5.0f  最小半径 %4.1f  最大坡 %.3f" % (k, r["s"][-1], rr[2:-2].min(), g))
    im = np.full((1024, 1024, 3), (214, 170, 90), np.uint8); t = lambda p: ((np.asarray(p) + HALF) / 4).round().astype(np.int32)
    cv2.fillPoly(im, [t(coastline())], (150, 190, 150)); cv2.rectangle(im, tuple(int(v) for v in t((-960, -960))), tuple(int(v) for v in t((960, 960))), (190, 190, 190), -1)
    for k, r in ROADS.items(): cv2.polylines(im, [t(r["p"])], False, (30, 30, 230) if k == "touge" else (40, 40, 40), 2, cv2.LINE_AA)
    cv2.imencode(".jpg", im)[1].tofile(ROOT + "/_shots/preview/_coast_plan.jpg")
