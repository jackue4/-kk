"""CU-01 涩谷全城升级 · 新场地烘焙 → content/map_shibuya/data/cu_sites.bin（MCH1，和 machi.bin 同一种容器，scripts/city_machi/mc_data.gd 能读）。
   内容：
     1. 海湾新城人工岛（x 1340~1920，z -650~250，地面 y = 6）：路网按街道规范（DESIGN.md §1），海堤、滨海步道、行道树、路灯；
     2. 岛上的塔楼群（用城里同一份楼体着色器 city_bldg：自带 bdata 表，楼体画法和全城一样，跟着氛围走）；
     3. 各个大件（_tasks/city_up/parts/*.py 的 build()）：悬索桥、地标塔、游乐园、工地、沙排赛场，按 PLACE 摆；
   数据块：
     st.*  / head.st  轮廓件网格（mc_surf），64 米一格；dt.* / head.dt 细节件（近处才画）；lf.* / head.lf 叶簇卡片（mc_leaf）
     tw.pos / tw.nrm / tw.uv2 / tw.idx + head.tw_rows  塔楼（city_bldg，UV2 = (楼号, 0)）
     an.<i>.*  + head.anim   会动的件（转盘 / 摩天轮 / 跳楼机 / 过山车）
     solids / cell_start / cell_idx + head.grid  实心盒（碰撞，同 machi）
     head.lamps  夜里地上的灯光；head.sites  场地范围（自检、刷点避让用）
   用法（游戏源码目录）：python _tasks/city_up/bake_up.py [--no-parts]"""
import sys, os, json, importlib, importlib.util, time
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(HERE + "/../..")
sys.path.insert(0, HERE + "/../city_machi"); sys.path.insert(0, HERE + "/parts")
from kit import *
import kit, flush as FL
from bake_machi import to_solid, index_solids

OUT = ROOT + "/content/map_shibuya/data/cu_sites.bin"
T0 = time.time()
say = lambda *a: print("[%5.1fs]" % (time.time() - T0), *a, flush=True)

# ---------------------------------------------------------------- 岛
X0, X1, Z0, Z1 = 1340.0, 1920.0, -650.0, 250.0
Y = 6.0            # 车行道面
YC = 0.15          # 路缘石高：人行道 / 绿地面 = Y + YC
CELL = 2.0         # 布置栅格
NX, NZ = int((X1 - X0) / CELL), int((Z1 - Z0) / CELL)
SEA, WALK, ROAD, GRASSZ, PLAZA, PROM, MEDIAN = 0, 1, 2, 3, 4, 5, 6
LAY = {WALK: (SLAB, C(.88, .87, .85)), ROAD: (ASPHALT, C(.60, .61, .64)), GRASSZ: (GRASS, C(1, 1, 1)), PLAZA: (PAVE_S, C(.84, .80, .76)), PROM: (HERRING, C(1, 1, 1)), MEDIAN: (GRASS, C(.92, .98, .90))}

# 路（车行道，x0 x1 z0 z1）：按规范 A 主干道 / B 次干道 / C 支路
BLVD_Z = -240.5                      # 主干道（接悬索桥，正对城里 z = -240.5 那条 26 米外圈大道：城里一路往东望到桥和地标塔）：车行道 26 米（含 3 米中央绿带）+ 两侧人行道各 7 米 = 楼到楼 40 米
AVE_X = 1600.0                       # 南区南北向次干道：车行道 16 米
ROADS = [
    ("A", X0, 1762.0, BLVD_Z - 13, BLVD_Z + 13),          # 主干道：西头接桥、东头进地标塔广场前的回车环
    ("C", X0 + 14, X1 - 14, Z0 + 14, Z0 + 26),             # 环岛路（北）：车行道 12 米，外侧 14 米滨海步道
    ("C", X0 + 14, X1 - 14, Z1 - 26, Z1 - 14),             # 环岛路（南）
    ("C", X0 + 14, X0 + 26, Z0 + 14, Z1 - 14),             # 环岛路（西）
    ("C", X1 - 26, X1 - 14, Z0 + 14, Z1 - 14),             # 环岛路（东）
    ("B", AVE_X - 8, AVE_X + 8, BLVD_Z + 13, Z1 - 26),     # 南区次干道
    ("B", X0 + 26, X1 - 26, 42.0, 58.0),                   # 南区东西向次干道
]
TOWER_PLAZA = (1770.0, 1894.0, BLVD_Z - 62, BLVD_Z + 62)           # 地标塔广场（主干道正对着它收尾）
PARK = (X0 + 26 + 6, 1756.0, Z0 + 26 + 6, BLVD_Z - 13 - 7)   # 游乐园（北半岛）


BLOCKS = [(X0 + 32, AVE_X - 14, BLVD_Z + 19, 36.0), (AVE_X + 14, X1 - 32, TOWER_PLAZA[3] + 12, 36.0), (X0 + 32, AVE_X - 14, 64.0, Z1 - 32), (AVE_X + 14, X1 - 32, 64.0, Z1 - 32), (1780.0, X1 - 32, Z0 + 32, TOWER_PLAZA[2] - 12)]


def layout():
    M = np.full((NZ, NX), WALK, np.uint8)
    xs = X0 + (np.arange(NX) + .5) * CELL; zs = Z0 + (np.arange(NZ) + .5) * CELL; XX, ZZ = np.meshgrid(xs, zs)
    inr = lambda r: (XX > r[0]) & (XX < r[1]) & (ZZ > r[2]) & (ZZ < r[3])
    M[(XX < X0 + 14) | (XX > X1 - 14) | (ZZ < Z0 + 14) | (ZZ > Z1 - 14)] = PROM
    M[inr(PARK)] = GRASSZ
    M[inr(TOWER_PLAZA)] = PLAZA
    park_paths(M, XX, ZZ, inr)
    for k, a, b, c, d in ROADS: M[inr((a, b, c, d))] = ROAD
    M[inr((X0 + 34, 1750.0, BLVD_Z - 1.5, BLVD_Z + 1.5))] = MEDIAN      # 从西环路口斑马线（x 1368~1372）东边开始，人行横道整条落在沥青上
    M[inr((AVE_X - 12, AVE_X + 12, BLVD_Z - 1.5, BLVD_Z + 1.5))] = ROAD          # 次干道路口：中央带断开（比路口两边各多 4 米，左转的车不擦分隔带头）
    # 回车环：主干道东头一个半径 22 米的环岛，中间圆形花坛
    r = np.hypot(XX - 1748.0, ZZ - BLVD_Z); M[(r < 24) & (XX > 1720)] = ROAD; M[r < 9] = MEDIAN
    # 南区街块：人行道 6 米以内是石板，往里是暖色方砖的街坊广场；中间留口袋公园（草坪）
    for (a, b, c, d) in BLOCKS[:4]: M[inr((a + 6, b - 6, c + 6, d - 6))] = PLAZA
    for (a, b, c, d) in [(X0 + 32, AVE_X - 14, BLVD_Z + 19, 36.0), (AVE_X + 14, X1 - 32, TOWER_PLAZA[3] + 12, 36.0), (X0 + 32, AVE_X - 14, 64.0, Z1 - 32), (AVE_X + 14, X1 - 32, 64.0, Z1 - 32)]:
        cx, cz = (a + b) / 2, (c + d) / 2; M[inr((cx - 18, cx + 18, cz - 14, cz + 14))] = GRASSZ
    # C 字高架两头的匝道（双幅共 19 米宽，比底下的环路 12 米宽）：桥面离地 1.2 米以内的那段，底下也铺成车行道（不然匝道脚压进人行道 / 步道的台面）
    em, ey = elev_prof(); lo_ = em[ey < Y + 1.2]
    if len(lo_):
        near = np.zeros(M.shape, bool); R_ = EGAP + EW / 2 + 1.0
        for q in lo_[::2]: near |= (XX - q[0]) ** 2 + (ZZ - q[1]) ** 2 < R_ * R_
        M[near & (M != SEA)] = ROAD
    return M, XX, ZZ


# 游乐园园路：大门 → 中央广场（旋转木马）→ 一圈 8 米环路串起各个游乐设施，每个设施门口一块铺装
PARK_HUB = (1540.0, BLVD_Z - 125.0, 30.0)
PARK_RING = (1564.0, -448.0, 150.0, 125.0, 4.5)              # 椭圆环路：中心、两个半轴、半宽


def park_paths(M, XX, ZZ, inr):
    """栅格上只铺方的（门内小吃街、东侧摊位排）；弯的园路和圆广场在 park_geo 里平滑扫出来，不走 2 米格（不然边是锯齿）"""
    M[inr((1440.0, 1580.0, BLVD_Z - 62, BLVD_Z - 43))] = PLAZA
    M[inr((1648.0, 1672.0, BLVD_Z - 175, BLVD_Z - 95))] = PLAZA
    M[inr((1553.0, 1567.0, BLVD_Z - 43, BLVD_Z - 20))] = PLAZA


PARK_DISCS = [(PARK_HUB[0], PARK_HUB[1], PARK_HUB[2]), (1736.0, BLVD_Z - 170, 18), (1446.0, BLVD_Z - 200, 20), (1470.0, -580.0, 26), (1540.0, BLVD_Z - 64, 12)]


def park_lines():
    cx, cz, ax, az, hw = PARK_RING; hx, hz, hr = PARK_HUB; a = np.linspace(0, 2 * np.pi, 241)
    ring = np.stack([cx + ax * np.cos(a), 0 * a, cz + az * np.sin(a)], 1)
    L = [(ring, hw)]
    seg = lambda p, q: (np.stack([np.linspace(p[0], q[0], 30), np.zeros(30), np.linspace(p[1], q[1], 30)], 1), hw)
    L += [seg((1560.0, BLVD_Z - 43), (1560.0, hz + hr - 2)), seg((hx - hr + 2, hz), (cx - ax * np.sqrt(max(0, 1 - ((hz - cz) / az) ** 2)) + 1, hz)), seg((hx + hr - 2, hz), (cx + ax * np.sqrt(max(0, 1 - ((hz - cz) / az) ** 2)) - 1, hz)),
          seg((hx, hz - hr + 2), (hx, cz - az * np.sqrt(max(0, 1 - ((hx - cx) / ax) ** 2)) + 1)),
          seg((1587.0, hz - 4.0), (1587.0, -474.0))]          # 东西园路 → 过山车站房前广场（站房在件里 x −73~−33、z 37~47）
    return L


def park_geo(g):
    """园路：小方砖路面 + 两侧浅色石砌边（高出草地 12 厘米）；中央广场和各设施门口是圆形铺装。
       所有路面都在 yt 一个高度上拼：圆广场 > 环路 > 直路 > 石边，后面的让开前面的（原来一层压一层、差 5~6 毫米，远看成片闪，SCN-11）。
       yt 别改：mc_surf 的 fair_close 按 y > 6.245 认园路，hb_fair 的摊位也按这个高度摆"""
    yt = Y + YC + .12; pav = C(.88, .82, .74); dark = dim(pav, .82); edge = C(.93, .92, .90); lo = C(.70, .69, .68); e = .35; k = 1 / span(PAVE_S)
    a = np.arange(48) * 2 * np.pi / 48; circ = lambda x, z, r: np.stack([x + r * np.cos(a), z + r * np.sin(a)], 1)
    band = lambda p, q: [np.array([p[i], q[i], q[(i + 1) % len(q)], p[(i + 1) % len(p)]]) for i in range(len(p))]
    discs = [FL.ccw(circ(*q)) for q in PARK_DISCS]; ways = []
    for P, hw in park_lines():
        if np.hypot(*(P[0] - P[-1])[[0, 2]]) < .01: t = np.roll(P[:-1], -1, 0) - np.roll(P[:-1], 1, 0); t = np.vstack([t, t[:1]])      # 环路：首尾同一个朝向，接口不留楔形缝
        else: P = P[[0, -1]]; t = np.repeat(P[1:] - P[:1], 2, 0)                                                     # 直路一段就够
        t = t / np.hypot(t[:, 0], t[:, 2])[:, None]; R = np.stack([-t[:, 2], t[:, 0]], 1); S = VD.arcs(P) * k; off = lambda d, P=P, R=R: P[:, [0, 2]] + R * d
        A, B = np.c_[off(-hw), S, S * 0 + (.12 + e) * k], np.c_[off(hw), S, S * 0 + (.12 + e + 2 * hw) * k]; ways.append((off, hw, [np.array([A[i], A[i + 1], B[i + 1], B[i]]) for i in range(len(P) - 1)]))
    cuts = [[FL.ccw(q) for q in w[2]] for w in ways]
    def skirt(p, q, n, Ks):
        for u, v in FL.clear(p, q, Ks): a_, b_ = p + (q - p) * u, p + (q - p) * v; g.slab(V(a_[0], yt - .12, a_[1]), V(b_[0], yt - .12, b_[1]), V(b_[0], yt, b_[1]), V(a_[0], yt, a_[1]), FLAT, lo, n=V(n[0], 0, n[1]))
    for j, (off, hw, qs) in enumerate(ways):
        FL.lay(g, yt, FL.minus(qs, discs + [c for w in cuts[:j] for c in w]), PAVE_S, pav); rest = discs + [c for i, w in enumerate(cuts) if i != j for c in w]
        for sg in (-1, 1):
            a0, a1 = off(sg * hw), off(sg * (hw + e)); FL.lay(g, yt, FL.minus([np.array([a0[i], a0[i + 1], a1[i + 1], a1[i]]) for i in range(len(a0) - 1)], rest), FLAT, edge)
            for i in range(len(a1) - 1): skirt(a1[i], a1[i + 1], a1[i] - a0[i], rest)
    for x, z, r in PARK_DISCS:
        FL.lay(g, yt, [circ(x, z, r * .58)] + band(circ(x, z, r * .62), circ(x, z, r)), PAVE_S, pav); FL.lay(g, yt, band(circ(x, z, r * .58), circ(x, z, r * .62)), PAVE_S, dark)      # 广场上一圈同心的深色砖带
        rest = [c for w in cuts for c in w]; q = circ(x, z, r + e); FL.lay(g, yt, FL.minus(band(circ(x, z, r), q), rest), FLAT, edge)
        for i in range(48): skirt(q[i], q[(i + 1) % 48], (q[i] + q[(i + 1) % 48]) / 2 - (x, z), rest)


def groves(g, M, sites, rng):
    """游乐园草坪上的树丛：离园路 6 米以上、不压设施；一丛 4~9 棵"""
    import plants, cv2
    pk = (M == GRASSZ); xs = X0 + (np.arange(NX) + .5) * CELL; zs = Z0 + (np.arange(NZ) + .5) * CELL
    d = cv2.distanceTransform(pk.astype(np.uint8), cv2.DIST_L2, 5) * CELL; kinds = [plants.CATALOG[k]["lods"][1] for k in ("green_a", "green_b", "green_a", "sakura_a", "maple_red")]
    blk = [(a - 6, c - 6, b + 6, e + 6) for nm, a, c, b, e, _ in sites if nm not in ("island", "bridge", "tower", "site", "beach")]
    lines = np.vstack([P[:, [0, 2]] for P, _ in park_lines()])
    near_path = lambda x, z: np.hypot(lines[:, 0] - x, lines[:, 1] - z).min() < 9 or any(np.hypot(x - a, z - b) < r + 5 for a, b, r in PARK_DISCS)
    ok = lambda x, z: not any(a < x < b and c < z < e for a, c, b, e in blk) and PARK[0] < x < PARK[1] and PARK[2] < z < PARK[3] and not near_path(x, z)
    n = 0
    for _ in range(70):
        x, z = rng.uniform(PARK[0], PARK[1]), rng.uniform(PARK[2], PARK[3])
        for _ in range(int(rng.integers(4, 10))):
            q, w = x + rng.normal(0, 9), z + rng.normal(0, 9); i, j = int((q - X0) / CELL), int((w - Z0) / CELL)
            if 0 <= i < NX and 0 <= j < NZ and d[j, i] > 6 and ok(q, w): g.add(kinds[int(rng.integers(len(kinds)))], (q, Y + YC, w), float(rng.uniform(0, 6.28)), float(rng.uniform(.85, 1.25))); n += 1
    say("游乐园树丛", n)


def greedy(mask):
    """布尔栅格 → 合并的矩形 [(i0, j0, i1, j1)]（列 i、行 j，右开）"""
    m = mask.copy(); out = []; H, W = m.shape
    for j in range(H):
        i = 0
        while i < W:
            if not m[j, i]: i += 1; continue
            i1 = i
            while i1 < W and m[j, i1]: i1 += 1
            j1 = j + 1
            while j1 < H and m[j1, i:i1].all(): j1 += 1
            m[j:j1, i:i1] = False; out.append((i, j, i1, j1)); i = i1
    return out


def ground(g, M, gc=None, marks=(), inlay=(), holes=()):
    """路面 / 人行道 / 草地按材质合并成大矩形；路缘石（gc，细节档）只在近处画。
       marks 车行道上的标线、inlay 件里要的铺地（都是 (x0, z0, x1, z1, (层号, 颜色))）嵌在地面里、和地面一样高；holes 上面另有路面盖着的地方，挖空（SCN-11）"""
    hs = [(*h, False) for h in holes]
    for t, (lay, col) in LAY.items():
        y = Y if t == ROAD else Y + YC + (.01 if t in (GRASSZ, MEDIAN) else 0.0)
        for i0, j0, i1, j1 in greedy(M == t):
            a, b = X0 + i0 * CELL, X0 + i1 * CELL; c, d = Z0 + j0 * CELL, Z0 + j1 * CELL
            if t != ROAD: FL.floor(g, (a, c, b, d), y, lay, col, [*inlay, *hs]); continue
            xs, zs = {a, b}, {c, d}      # 先在斑马线两头切断，斑马线的碎格子不蔓延到整条路
            for x0, z0, x1, z1 in ZEBRA if len(marks) else ():
                if z0 == z1: zs |= {v for v in (z0 - 2, z0 + 2) if c < v < d and x1 > a and x0 < b}
                else: xs |= {v for v in (x0 - 2, x0 + 2) if a < v < b and z1 > c and z0 < d}
            xs, zs = sorted(xs), sorted(zs)
            for x0, x1 in zip(xs[:-1], xs[1:]):
                for z0, z1 in zip(zs[:-1], zs[1:]): FL.floor(g, (x0, z0, x1, z1), y, lay, col, [*marks, *hs])
    # 路缘石：车行道和非车行道的分界上立一条 0.15 米的面 + 0.2 米宽的石条
    if gc is None: return
    hid = lambda x, z: any(a < x < c and b < z < d for a, b, c, d in holes)
    R = M == ROAD; K = C(.80, .79, .77)
    for j in range(NZ):
        for i in range(NX):
            if not R[j, i]: continue
            x, z = X0 + i * CELL, Z0 + j * CELL
            if hid(x + 1, z + 1): continue
            for di, dj, o, u, n in ((1, 0, V(x + CELL, Y, z), V(0, 0, 1), V(-1, 0, 0)), (-1, 0, V(x, Y, z + CELL), V(0, 0, -1), V(1, 0, 0)), (0, 1, V(x + CELL, Y, z + CELL), V(-1, 0, 0), V(0, 0, -1)), (0, -1, V(x, Y, z), V(1, 0, 0), V(0, 0, 1))):
                ii, jj = i + di, j + dj
                if 0 <= ii < NX and 0 <= jj < NZ and not R[jj, ii] and M[jj, ii] != SEA:
                    gc.face(o, u, CELL, YC + (.01 if M[jj, ii] in (GRASSZ, MEDIAN) else 0.0), n, CURB, dim(K, .8), K)     # 草面比人行道高 1 厘米：立面要顶到草面，不然漏一道缝看见底下的海
    # 人行道 / 广场 / 步道（Y + YC）接草地（高 1 厘米）：交界也立一道 1 厘米的面，同上
    Gm = np.isin(M, (GRASSZ, MEDIAN)); Lw = np.isin(M, (WALK, PLAZA, PROM)); y0 = Y + YC; S_ = C(.40, .52, .30)
    for j, i in zip(*np.nonzero(Gm)):
        x, z = X0 + i * CELL, Z0 + j * CELL
        for di, dj, o, u, n in ((1, 0, V(x + CELL, y0, z + CELL), V(0, 0, -1), V(1, 0, 0)), (-1, 0, V(x, y0, z), V(0, 0, 1), V(-1, 0, 0)), (0, 1, V(x, y0, z + CELL), V(1, 0, 0), V(0, 0, 1)), (0, -1, V(x + CELL, y0, z), V(-1, 0, 0), V(0, 0, -1))):     # 朝向 = u × 上 = n（同路缘石）
            ii, jj = i + di, j + dj
            if 0 <= ii < NX and 0 <= jj < NZ and Lw[jj, ii]: gc.face(o, u, CELL, .01, n, FLAT, S_, S_)


def tail_holes():
    """悬索桥桥尾（bridge.tail：世界 x 1339.8~1352、|z| 14；沥青坡板到 1348）盖着的那块岛面：挖空"""
    z = BLVD_Z; return [(X0, z - 14, X0 + 8, z + 14), (X0 + 8, z - 14, X0 + 12, z - 9.9), (X0 + 8, z + 9.9, X0 + 12, z + 14)]


def ramp_feet():
    """C 字高架两头四条匝道的落地脚：(中心 x, 起点 z, 桥面离地 0.4 米处的 z)。桥面头上只比环路高 2 厘米，底下的环路挖空"""
    m, yy = elev_prof(); n = int(np.argmax(yy > Y + .4)); return [(float(q[0][0]) + sg * EGAP, float(q[0][1]), float(q[n][1])) for q in (m, m[::-1]) for sg in (-1, 1)]


def paint():
    """标线：主干道双黄线以外每向 3 道白虚线；次干道 / 支路中线；路口斑马线。返回 [(x0, z0, x1, z1, (层号, 颜色))]，ground() 嵌进车行道（后写的盖先写的）"""
    W = C(.95, .95, .93); Yl = C(.96, .76, .18); out = []
    def band(a, b, c, d, col): out.append((a, c, b, d, (FLAT, col)))
    def dash_x(a, b, z, col, w=.15, on=6.0, off=6.0):
        x = a
        while x < b: band(x, min(x + on, b), z - w / 2, z + w / 2, col); x += on + off
    def dash_z(a, b, x, col, w=.15, on=6.0, off=6.0):
        z = a
        while z < b: band(x - w / 2, x + w / 2, z, min(z + on, b), col); z += on + off
    xa, xb = X0 + 2, 1722.0
    for sg in (-1, 1):
        for xa_, xb_ in ((xa, AVE_X - 12), (AVE_X + 12, xb)): band(xa_, xb_, BLVD_Z + sg * 1.5 - .08, BLVD_Z + sg * 1.5 + .08, Yl)
        for k in (1, 2): dash_x(xa, xb, BLVD_Z + sg * (1.5 + 3.5 * k), W)      # 第三条就是外侧白边线，不再画一条贴着它的虚线
        band(xa, xb, BLVD_Z + sg * 12.6 - .08, BLVD_Z + sg * 12.6 + .08, W)
    dash_z(BLVD_Z + 40, Z1 - 40, AVE_X, Yl, .3, 1e9, 0)
    for k, a, b, c, d in ROADS:
        if k == "C":
            if b - a > d - c: dash_x(a + 14, b - 14, (c + d) / 2, W, .15, 4, 4)
            else: dash_z(c + 14, d - 14, (a + b) / 2, W, .15, 4, 4)
    dash_x(X0 + 40, X1 - 40, 50.0, Yl, .3, 1e9, 0)
    lines, out = out, []; n0 = len(ZEBRA)
    # 斑马线：主干道和南北次干道交叉口四边、环岛路接主干道处
    def zebra_x(x0, z0, z1, w=4.0):       # 横跨南北走向的车行道（条纹沿 z 排）
        ZEBRA.append((x0 + w / 2, z0, x0 + w / 2, z1)); z = z0 + .6
        while z < z1 - .6: band(x0, x0 + w, z, z + .5, W); z += 1.0
    def zebra_z(z0, x0, x1, w=4.0):
        ZEBRA.append((x0, z0 + w / 2, x1, z0 + w / 2)); x = x0 + .6
        while x < x1 - .6: band(x, x + .5, z0, z0 + w, W); x += 1.0
    zebra_z(BLVD_Z + 13 + 1, AVE_X - 8, AVE_X + 8)
    zebra_x(AVE_X - 8 - 6, BLVD_Z - 13, BLVD_Z + 13); zebra_x(AVE_X + 8 + 2, BLVD_Z - 13, BLVD_Z + 13)
    zebra_x(AVE_X - 8 - 6, 42, 58); zebra_x(AVE_X + 8 + 2, 42, 58); zebra_z(58 + 1, AVE_X - 8, AVE_X + 8); zebra_z(42 - 5, AVE_X - 8, AVE_X + 8)
    # 西环路口（主干道接桥）、东西次干道两头（环路口）：行人过街
    zebra_x(X0 + 26 + 2, BLVD_Z - 13, BLVD_Z + 13); zebra_z(BLVD_Z - 13 - 5, X0 + 14, X0 + 26)
    zebra_x(X0 + 26 + 2, 42, 58); zebra_x(X1 - 26 - 6, 42, 58)
    # SCN-11：车道线到路口、到斑马线外沿一米为止（原来白边线在路口里打叉，虚线从斑马线中间穿过去）；断完剩不到 1.2 米的不画
    ew = [r[1:] for r in ROADS if r[2] - r[1] > r[4] - r[3]]; ns = [r[1:] for r in ROADS if r[2] - r[1] <= r[4] - r[3]]      # 东西向、南北向；碰上（丁字口只挨着边也算）就是路口
    stop = [(e - 1, f + 1, c - 1, d + 1) for a, b, c, d in ew for e, f, g_, h in ns if a < f + .5 and e < b + .5 and c < h + .5 and g_ < d + .5]
    zb = [(x0 - 3, x1 + 3, z0, z1) if x0 == x1 else (x0, x1, z0 - 3, z1 + 3) for x0, z0, x1, z1 in ZEBRA[n0:]]
    for x0, x1, z0, z1 in zb:      # 斑马线和它挨着的路口之间也不留线头
        for a, b, c, d in list(stop):
            if x0 < b + 6 and x1 > a - 6 and z0 < d + 6 and z1 > c - 6: stop.append((min(x0, a), max(x1, b), z0, z1) if x1 - x0 < z1 - z0 else (x0, x1, min(z0, c), max(z1, d)))
        stop.append((x0, x1, z0, z1))
    keep = []
    for x0, z0, x1, z1, col in lines:
        parts = [(x0, z0, x1, z1)]
        for a, b, c, d in stop:
            nxt = []
            for q in parts:
                if q[0] >= b or q[2] <= a or q[1] >= d or q[3] <= c: nxt.append(q); continue
                nxt += [(q[0], q[1], a, q[3]), (b, q[1], q[2], q[3])] if x1 - x0 > z1 - z0 else [(q[0], q[1], q[2], c), (q[0], d, q[2], q[3])]
            parts = [q for q in nxt if q[2] > q[0] and q[3] > q[1]]
        keep += [(*q, col) for q in parts if max(q[2] - q[0], q[3] - q[1]) > 1.2]
    return keep + out


ZEBRA = []      # 斑马线：(x0, z0, x1, z1) 过街中线（行人路网用）


def seawall(g, d):
    """海堤：外沿往下到 y = -1 的石墙 + 压顶 + 不锈钢栏杆（挡人）；每 4 米一根灯柱"""
    top = Y + YC; S = C(.74, .72, .68); Kc = C(.90, .89, .86); R = C(.80, .83, .86)
    ring = [V(X0, 0, Z0), V(X1, 0, Z0), V(X1, 0, Z1), V(X0, 0, Z1)]
    for k in range(4):
        a0, b0 = ring[k], ring[(k + 1) % 4]; u = (b0 - a0) / np.linalg.norm(b0 - a0); n = V(u[2], 0, -u[0]); L0 = float(np.linalg.norm(b0 - a0))
        g.face(a0 + V(0, -1.0, 0), u, L0, top + 1.0, n, STONEWALL, dim(S, .7), S)
        # 桥头（西边、主干道正对悬索桥）留口：压顶、栏杆、挡人碰撞、灯都断开，车和人直接上桥
        gaps = [(Z1 - (BLVD_Z + SEA_GAP), Z1 - (BLVD_Z - SEA_GAP))] if k == 3 else []
        segs = [(0.0, L0)]
        for ga, gb in gaps: segs = [q for a_, b_ in segs for q in ((a_, min(b_, ga)), (max(a_, gb), b_)) if q[1] - q[0] > 1.0]
        for t0, t1 in segs: _seawall_run(g, d, a0 + u * t0, a0 + u * t1, u, n, top, Kc, R, ends=(t0 > 0, t1 < L0))


SEA_GAP = 15.0          # 桥头海堤开口半宽（桥面半宽 14 + 0.5 余量 + 路缘）


def _seawall_run(g, d, a, b, u, n, top, Kc, R, ends=(False, False)):
    """一段海堤压顶 + 栏杆 + 挡人碰撞 + 灯（a → b）"""
    L = float(np.linalg.norm(b - a))
    if True:
        g.beam(a + V(0, top + .15, 0) + n * .05 - u * (0 if ends[0] else .3), b + V(0, top + .15, 0) + n * .05 + u * (0 if ends[1] else .3), .9, .3, CURB, Kc)
        # 栏杆：扶手 + 立柱
        q = -n * .45
        g.beam(a + q + V(0, top + 1.1, 0), b + q + V(0, top + 1.1, 0), .07, .07, FLAT, R)
        g.beam(a + q + V(0, top + .6, 0), b + q + V(0, top + .6, 0), .04, .04, FLAT, dim(R, .9))
        m = int(L / 2.0)
        for i in range(m + 1):
            p = a + u * (L * i / m) + q; d.beam(p + V(0, top + .3, 0), p + V(0, top + 1.1, 0), .05, .05, FLAT, dim(R, .85))
        # 挡人：沿边 1.3 米高、0.6 米厚
        c = (a + b) / 2 + q; yaw = float(np.arctan2(-u[2], u[0])); g.solid((c[0], top, c[2]), (L + .6, 1.3, .6), yaw)
        # 灯
        for i in range(0, m, 12):
            p = a + u * (L * i / m) - n * 1.2; lamp(d, p, top, -n); g.lamps.append((float(p[0]), top + 6.0, float(p[2])))


def lamp(g, p, y, face):
    """海滨路灯：6 米细杆 + 横臂 + 扁灯头（灯头发光）"""
    P = C(.30, .33, .38); g.prism(V(p[0], y, p[2]), 8, .09, .07, 6.0, FLAT, P, dim(P, 1.1), False)
    h = V(p[0], y + 6.0, p[2]) + face * .9; g.beam(V(p[0], y + 5.9, p[2]), h, .08, .08, FLAT, P); g.box(h - V(0, .08, 0), (.55, .12, .3), float(np.arctan2(-face[2], face[0])), FLAT, P, top=FLAT, topc=P)
    g.flat(h + V(-.24, -.085, -.12), h + V(.24, -.085, -.12), h + V(.24, -.085, .12), h + V(-.24, -.085, .12), V(0, -1, 0), FLAT, C(1, .95, .85, 1.0))


def deck_solids(g, M):
    """岛的地面碰撞：整块填到车行道面 y = 6；人行道 / 绿地 / 广场再高 0.15"""
    for i0, j0, i1, j1 in greedy(np.ones((NZ // 10, NX // 10), bool)):
        a, b = X0 + i0 * 20, X0 + i1 * 20; c, d = Z0 + j0 * 20, Z0 + j1 * 20; g.solid(((a + b) / 2, -2.0, (c + d) / 2), (b - a, Y + 2.0, d - c))
    for i0, j0, i1, j1 in greedy(M != ROAD):
        a, b = X0 + i0 * CELL, X0 + i1 * CELL; c, d = Z0 + j0 * CELL, Z0 + j1 * CELL; g.solid(((a + b) / 2, Y - .5, (c + d) / 2), (b - a, .5 + YC, d - c))


def trees(g, M, rng):
    """行道树：主干道两侧 + 中央绿带、次干道两侧、滨海步道；用 MC-01 的榉树远档（卡少）"""
    import plants
    T = plants.CATALOG["green_b"]["lods"]; Sk = plants.CATALOG["sakura_a"]["lods"]; pts = []
    for x in np.arange(X0 + 40, 1700, 12.0):
        pts += [(x, BLVD_Z - 13 - 2.2, 0), (x, BLVD_Z + 13 + 2.2, 0)]
    for z in np.arange(BLVD_Z + 30, Z1 - 40, 12.0): pts += [(AVE_X - 8 - 2.2, z, 0), (AVE_X + 8 + 2.2, z, 0)]
    for x in np.arange(X0 + 30, X1 - 30, 14.0): pts += [(x, Z0 + 8, 1), (x, Z1 - 8, 1)]
    for z in np.arange(Z0 + 30, Z1 - 30, 14.0): pts += [(X0 + 8, z, 1), (X1 - 8, z, 1)]
    for x, z, sk in pts:
        if not tree_ok(M, x, z): continue
        lod = Sk[2] if sk else T[1]; a, k = float(rng.uniform(0, 6.28)), float(rng.uniform(.9, 1.15))
        if abs(x - 1667.5) < 13 and z > 232: continue      # 港湾斜拉桥的桥头（中心 x 1667.5、半宽 10.8）盖着这一段步道：不种（随机数照抽，后面的树一棵不变，SCN-11）
        g.add(lod, (x, Y + YC, z), a, k)


_TREES = []
_ELEV = None
def tree_ok(M, x, z, r=1.8, gap=5.5):
    """树能不能种在 (x, z)：脚下一圈不是车行道 / 中央带；不在桥头；不在高架匝道低段（桥面离地 < 12 米）底下；离已种的树 ≥ gap"""
    global _ELEV
    i0, i1 = int((x - r - X0) / CELL), int((x + r - X0) / CELL); j0, j1 = int((z - r - Z0) / CELL), int((z + r - Z0) / CELL)
    if i0 < 0 or j0 < 0 or i1 >= NX or j1 >= NZ: return False
    if np.isin(M[j0:j1 + 1, i0:i1 + 1], (ROAD, MEDIAN)).any(): return False
    if x < X0 + 40 and abs(z - BLVD_Z) < 22: return False
    if _ELEV is None: _ELEV = elev_prof()
    m, yy = _ELEV; d = np.hypot(m[:, 0] - x, m[:, 1] - z); k = int(np.argmin(d))
    if d[k] < EGAP + EW / 2 + 3.0 and yy[k] - Y < 12.0: return False
    if any((x - a) ** 2 + (z - b) ** 2 < gap * gap for a, b in _TREES): return False
    _TREES.append((x, z)); return True


# ---------------------------------------------------------------- 塔楼（city_bldg）
class Towers:
    def __init__(s): s.P = []; s.N = []; s.U = []; s.I = []; s.n = 0; s.rows = []; s.crown = G()
    def quad(s, a, b, c, d, n, bid):
        s.P += [a, b, c, d]; s.N += [n] * 4; s.U += [(bid, 0)] * 4; k = s.n; s.I += [k, k + 2, k + 1, k, k + 3, k + 2]; s.n += 4
    def box(s, x, z, w, d, y0, y1, bid):
        a, b, c, e = x - w / 2, x + w / 2, z - d / 2, z + d / 2
        P = lambda X, Yy, Z: (X, Yy, Z)
        s.quad(P(a, y0, e), P(b, y0, e), P(b, y1, e), P(a, y1, e), (0, 0, 1), bid)
        s.quad(P(b, y0, c), P(a, y0, c), P(a, y1, c), P(b, y1, c), (0, 0, -1), bid)
        s.quad(P(b, y0, e), P(b, y0, c), P(b, y1, c), P(b, y1, e), (1, 0, 0), bid)
        s.quad(P(a, y0, c), P(a, y0, e), P(a, y1, e), P(a, y1, c), (-1, 0, 0), bid)
        s.quad(P(a, y1, e), P(b, y1, e), P(b, y1, c), P(a, y1, c), (0, 1, 0), bid)
    def tower(s, x, z, w, d, h, style, col, seed, rng, kind):
        bid = len(s.rows); base = Y + YC; fh = float(rng.choice([3.8, 4.0, 4.2])); s.rows.append([base, base + h, fh, style, *col, seed])
        if kind == 0:      # 三段收分
            t = [(1.0, .55), (.86, .82), (.72, 1.0)]
        elif kind == 1:    # 一段直上 + 顶上一截收
            t = [(1.0, .92), (.8, 1.0)]
        else:              # 双塔片 / 中层楼
            t = [(1.0, 1.0)]
        y0 = base; secs = []
        for k, (sc, f) in enumerate(t):
            y1 = base + h * f; secs.append((sc, y0, y1))
            if kind == 2: s.box(x - w * .22, z, w * .42, d, y0, y1, bid); s.box(x + w * .26, z, w * .38, d * .8, y0, y1 - h * .12, bid)
            elif kind == 3: s.box(x, z, w, d, y0, y1, bid)
            else: s.box(x, z, w * sc, d * sc, y0, y1, bid)
            y0 = y1
        # 楼顶：设备框、天线、顶冠灯带（kit，mc_surf）
        tw, td = (w * t[-1][0], d * t[-1][0]) if kind != 2 else (w * .42, d)
        cx = x - w * .22 if kind == 2 else x; top = base + h; F = C(.82, .84, .87); acc = [C(.30, .95, 1.0, 1.0), C(1.0, .40, .75, 1.0), C(1.0, .82, .35, 1.0), C(.62, .55, 1.0, 1.0)][seed % 4]
        g = s.crown; e = .25
        if kind == 3:
            if rng.random() < .7: g.box(V(cx + rng.uniform(-.2, .2) * tw, top, z + rng.uniform(-.2, .2) * td), (tw * .3, 2.4, td * .3), 0, METALROOF, dim(F, .8), F, top=FLAT, topc=C(.55, .57, .6))
            g.beam(V(cx - tw / 2, top + .5, z - td / 2 - .05), V(cx + tw / 2, top + .5, z - td / 2 - .05), .1, 1.0, FLAT, dim(F, .9)); s.solids.append([x, base - .5, z, w, h + .5, d, 0.0, h + .5]); return
        for sx, sz, L, uu, nn in ((0, td / 2 + e, tw, V(1, 0, 0), V(0, 0, 1)), (0, -td / 2 - e, tw, V(-1, 0, 0), V(0, 0, -1)), (tw / 2 + e, 0, td, V(0, 0, -1), V(1, 0, 0)), (-tw / 2 - e, 0, td, V(0, 0, 1), V(-1, 0, 0))):
            o = V(cx + sx, top - 1.4, z + sz) - uu * L / 2; g.face(o, uu, L, .35, nn, FLAT, acc)          # 顶冠一圈灯带（夜里亮）
        if rng.random() < .55:                                   # 设备框
            g.box(V(cx, top, z), (tw * .55, 4.5, td * .5), 0, METALROOF, dim(F, .8), F, top=FLAT, topc=C(.55, .57, .6)); s.solids.append([cx, top, z, tw * .55, 4.5, td * .5, 0.0, 4.5])
        if rng.random() < .5:                                    # 天线 + 红灯
            mast = 14 + 10 * rng.random(); g.prism(V(cx + tw * .2, top, z - td * .15), 6, .5, .2, mast, FLAT, C(.85, .87, .9)); g.box(V(cx + tw * .2, top + mast - .1, z - td * .15), (.6, .6, .6), 0, FLAT, C(1, .15, .1, 1.0))
        elif rng.random() < .5:                                  # 停机坪
            g.prism(V(cx, top + .1, z), 16, min(tw, td) * .38, min(tw, td) * .38, .25, FLAT, C(.32, .34, .38)); g.flat(V(cx - 1.6, top + .37, z - .3), V(cx + 1.6, top + .37, z - .3), V(cx + 1.6, top + .37, z + .3), V(cx - 1.6, top + .37, z + .3), UP, FLAT, C(.95, .95, .9))
        if kind != 2:
            for sc, a0, a1 in secs: s.solids.append([x, a0 - (.5 if a0 == base else 0), z, w * sc, a1 - a0 + (.5 if a0 == base else 0), d * sc, 0.0, a1 - a0 + (.5 if a0 == base else 0)])
        else: (s.solids.append([x - w * .22, base - .5, z, w * .42, h + .5, d, 0.0, h + .5]), s.solids.append([x + w * .26, base - .5, z, w * .38, h * .88 + .5, d * .8, 0.0, h * .88 + .5]))
    solids = []
    def arrays(s):
        return np.array(s.P, "f4"), np.array(s.N, "f4"), np.array(s.U, "f4"), np.array(s.I, "i4")


MID_PAL = [(163, 143, 123), (187, 203, 218), (156, 161, 167), (209, 198, 183), (166, 172, 177), (208, 219, 214), (177, 157, 141), (224, 219, 209), (213, 198, 178),
           (189, 189, 187), (236, 210, 204), (204, 194, 178), (224, 199, 194), (218, 203, 183), (139, 141, 146), (197, 201, 206), (200, 194, 189), (235, 209, 203), (234, 229, 222), (237, 237, 232)]


def el_gap_box(x0, x1, z0, z1):
    """楼的占地框离岛上高架桥面外沿多远（负 = 压进桥面）；只看桥面离地 3 米以上那段"""
    m, yy = elev_prof(); m = m[yy > Y + 3]; dx = np.maximum(np.maximum(x0 - m[:, 0], m[:, 0] - x1), 0); dz = np.maximum(np.maximum(z0 - m[:, 1], m[:, 1] - z1), 0)
    return float(np.hypot(dx, dz).min()) - (EGAP + EW / 2)


EL_CLEAR = 3.0      # 楼和高架桥面外沿至少留这么多


def towers(rng):
    """每个街块：四角四栋塔楼（往地标塔那边越来越高），四条边上排中层楼（城里同一套配色和立面），中间留口袋公园"""
    T = Towers(); T.solids = []; T.trees = []
    pal = [(150, 185, 225), (120, 160, 215), (165, 205, 225), (190, 200, 215), (110, 150, 200), (175, 190, 205)]
    blocks = [(X0 + 32, AVE_X - 14, BLVD_Z + 19, 36.0), (AVE_X + 14, X1 - 32, TOWER_PLAZA[3] + 12, 36.0), (X0 + 32, AVE_X - 14, 64.0, Z1 - 32), (AVE_X + 14, X1 - 32, 64.0, Z1 - 32), (1780.0, X1 - 32, Z0 + 32, TOWER_PLAZA[2] - 12)]
    for bi, (a, b, c, d) in enumerate(blocks):
        cx, cz = (a + b) / 2, (c + d) / 2; taken = [(cx - 22, cx + 22, cz - 18, cz + 18)]
        for qx, qz in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
            if bi == 4 and qz < 0 and qx < 0: continue
            w = float(rng.uniform(30, 44)); dd = float(rng.uniform(30, 42))
            x = cx + qx * ((b - a) / 2 - w / 2 - 4); z = cz + qz * ((d - c) / 2 - dd / 2 - 4)
            for _ in range(12):      # 环路转角处高架的圆弧会切进街角：塔楼往街块里收、同时缩一点，直到让开
                g = el_gap_box(x - w / 2, x + w / 2, z - dd / 2, z + dd / 2)
                if g >= EL_CLEAR: break
                k = min(EL_CLEAR - g, 4.0); x -= qx * k; z -= qz * k; w -= k * .5; dd -= k * .5
            near = np.hypot(x - 1830, z - BLVD_Z); h = float(np.clip(80 + 170 * np.exp(-near / 260) + rng.uniform(-20, 30), 70, 245))
            style = int(rng.choice([0, 0, 0, 4, 4, 2])); col = [v / 255 for v in pal[int(rng.integers(len(pal)))]]
            T.tower(x, z, w, dd, h, style, col, int(rng.integers(256)), rng, int(rng.choice([0, 0, 1, 1, 2]))); taken.append((x - w / 2 - 5, x + w / 2 + 5, z - dd / 2 - 5, z + dd / 2 + 5))
        # 中层楼：沿四条边（离人行道边 2 米），宽 18~36、进深 16~24、高 14~48
        for side in range(4):
            L = (b - a) if side < 2 else (d - c); t = 4.0
            while t < L - 18:
                w = float(rng.uniform(18, 36)); dp = float(rng.uniform(16, 24)); h = float(rng.choice([14, 18, 22, 26, 32, 40, 48]) + rng.uniform(-1, 1)); w = min(w, L - 4 - t)
                if w < 14: break
                m = t + w / 2
                if side == 0: x, z, ww, dd = a + m, c + 2 + dp / 2, w, dp
                elif side == 1: x, z, ww, dd = a + m, d - 2 - dp / 2, w, dp
                elif side == 2: x, z, ww, dd = a + 2 + dp / 2, c + m, dp, w
                else: x, z, ww, dd = b - 2 - dp / 2, c + m, dp, w
                box = (x - ww / 2, x + ww / 2, z - dd / 2, z + dd / 2)
                if el_gap_box(*box) >= EL_CLEAR and not any(box[0] < q[1] and box[1] > q[0] and box[2] < q[3] and box[3] > q[2] for q in taken):
                    st_ = int(rng.choice([1, 1, 2, 2, 3, 3, 4, 0])); col = [v / 255 for v in MID_PAL[int(rng.integers(len(MID_PAL)))]]
                    T.tower(x, z, ww, dd, h, st_, col, int(rng.integers(256)), rng, 3); taken.append(box)
                    # 楼前人行道上的行道树
                    for k in range(int(w // 10)):
                        q = t + 5 + k * 10
                        T.trees.append((a + q, c - 3.2) if side == 0 else (a + q, d + 3.2) if side == 1 else (a - 3.2, c + q) if side == 2 else (b + 3.2, c + q))
                t += w + float(rng.uniform(3, 8))
        # 街坊广场里的树阵：16 米一棵，躲开楼（外扩 4 米）和口袋公园
        if bi < 4:
            for x in np.arange(a + 14, b - 13, 16.0):
                for z in np.arange(c + 14, d - 13, 16.0):
                    if not any(q[0] - 4 < x < q[1] + 4 and q[2] - 4 < z < q[3] + 4 for q in taken[1:]) and not (abs(x - cx) < 22 and abs(z - cz) < 18): T.trees.append((float(x), float(z)))
    return T


# ---------------------------------------------------------------- 岛上高架（C 字形：西环路 → 南环路 → 东环路，两头匝道落回环路）
import viaduct as VD
EW = 9.4; EGAP = 4.8          # 单幅桥面宽、两幅中心到总中线
EL_Y = Y + 13.5               # 桥面标高（桥下净空约 11 米）


def elev_line():
    """中线（x, z）：西环路中间往南 → 南环路往东 → 东环路往北；圆角半径 40"""
    xw, zs, xe = X0 + 20.0, Z1 - 20.0, X1 - 20.0; za, zb = BLVD_Z + 34.0, TOWER_PLAZA[3] + 30.0
    P = [(xw, za)]
    for a0, c in ((0.0, (xw + 40, zs - 40)), (np.pi / 2, (xe - 40, zs - 40))):
        for k in np.linspace(0, np.pi / 2, 9): a = a0 + k; P.append((c[0] - 40 * np.cos(a), c[1] + 40 * np.sin(a)))
    P.append((xe, zb)); P = np.array(P); return VD.resample(np.stack([P[:, 0], P[:, 0] * 0, P[:, 1]], 1), 2.0)[0][:, [0, 2]]


EL_RAMP = 230.0
def elev_prof():
    """高架中线（x, z）和桥面标高：两头各 230 米 smoothstep 从路面升到 EL_Y"""
    m = elev_line(); L = VD.arcs(np.stack([m[:, 0], 0 * m[:, 0], m[:, 1]], 1)); LE = L[-1]
    e = np.clip(np.minimum(L, LE - L) / EL_RAMP, 0, 1); e = e * e * (3 - 2 * e); return m, Y + .02 + (EL_Y - Y - .02) * e


def elevated(st, dt, fr):
    m, yy = elev_prof(); L = VD.arcs(np.stack([m[:, 0], 0 * m[:, 0], m[:, 1]], 1)); LE = L[-1]; ramp = EL_RAMP
    t = np.gradient(m, axis=0); t /= np.hypot(*t.T)[:, None]; r = np.stack([-t[:, 1], t[:, 0]], 1)
    for sg in (-1, 1):
        q = m + r * EGAP * sg; P = np.stack([q[:, 0], yy, q[:, 1]], 1); hi = np.flatnonzero(yy - Y >= 4.2); k0, k1 = int(hi[0]), int(hi[-1])
        br = P[k0:k1 + 1]; s = VD.arcs(br); n = max(1, round(s[-1] / 46))
        for i in range(n):
            a, b = s[-1] * i / n, s[-1] * (i + 1) / n; w = np.r_[a, s[(s > a + .5) & (s < b - .5)], b]; qq = VD.at(br, w); c = qq.mean(0)
            dt.add(VD.deck(qq - c, EW, rich=False, seed=i + (sg > 0)), tuple(c))      # 简化档：一条 C 字高架全上细节档要 20 万三角，手机吃不消
            far_deck(fr, qq)
        for sl in (slice(0, k0 + 1), slice(k1, None)):
            qq = P[sl]; c = np.array([qq[:, 0].mean(), 0, qq[:, 2].mean()]); st.add(VD.ramp_wall(qq - c, EW, Y - .0), tuple(c))
    for x, z, _ in ramp_feet(): st.slab(V(x - EW / 2, Y - .05, z), V(x + EW / 2, Y - .05, z), V(x + EW / 2, Y + .02, z), V(x - EW / 2, Y + .02, z), FLAT, VD.ASPH, n=V(0, 0, -1))      # 匝道头 2 厘米的小坎：底下的环路挖空了，立面封上
    # 桥墩：桥面够高的段，约 34 米一跨，两幅合一个 T 形墩（墩在环路正中央分隔带上）；环路路口（东西次干道两头、南北次干道南头）让开 15 米，车要在路口转弯
    JN = np.array([(X0 + 20.0, 50.0), (X1 - 20.0, 50.0), (AVE_X, Z1 - 20.0)])
    at = lambda x: np.array([np.interp(x, L, m[:, 0]), np.interp(x, L, m[:, 1])])
    def pier_ok(q):      # 离路口 15 米以上；要么正压在环路中线上（车道离中线 3.4），要么整个站在路外（离中线 8.3 以上）
        o = min(abs(q[0] - (X0 + 20.0)), abs(q[0] - (X1 - 20.0)), abs(q[1] - (Z1 - 20.0)))
        return np.hypot(*(JN - q).T).min() >= 15 and (o < .5 or o > 8.3)
    xs = [next((x + dx for dx in (0, 4, -4, 8, -8, 12, -12, 16, -16) if pier_ok(at(x + dx))), None) for x in np.arange(0, LE, 34.0) if ramp * .55 < x < LE - ramp * .55]; xs = [x for x in xs if x is not None]
    # 盖梁伸在两边车道上空：头尾两座改站在桥面高 9.85 米的地方（盖梁底离路面 6 米）。原来站在匝道更矮处，盖梁离车道只有 4.3 / 4.8 米（SCN-11）
    e0 = float(np.interp(9.85, yy[:len(yy) // 2] - Y, L[:len(yy) // 2])); e1 = LE - e0; xs = [x for x in xs if e0 + 1 < x < e1 - 1]
    if xs[0] - e0 < 26: xs[:1] = [] if xs[1] - e0 <= 46 else [(e0 + xs[1]) / 2]
    if e1 - xs[-1] < 26: xs[-1:] = [] if e1 - xs[-2] <= 46 else [(e1 + xs[-2]) / 2]
    for npier, x in enumerate([e0] + xs + [e1]):
        c = at(x); q = abs(np.array([c[0] - (X0 + 20.0), c[0] - (X1 - 20.0), c[1] - (Z1 - 20.0)])).min(); up = YC if q > 6 else 0.0      # 站在路外的墩：基座放在人行道面上（原来基座顶正好和人行道一样平，SCN-11）
        h = float(np.interp(x, L, yy)) - Y - up; i = int(np.argmin(np.hypot(*(m - c).T))); tt = m[min(i + 1, len(m) - 1)] - m[max(i - 1, 0)]
        g = G(); g.add(VD.pier(h, EGAP * 2 + EW, number=101 + npier), (0, 0, 0), float(np.arctan2(tt[0], tt[1]))); st.add(g, (c[0], Y + up, c[1]))
    return m


def far_deck(g, P):
    """远看的简模：箱梁 + 桥面 + 两侧护墙，10 米一段（近处由细节件盖掉，远近不同时画）"""
    P, s = VD.resample(P, 10.0); R, _ = VD.frames(P); h = EW / 2; G1 = C(.80, .80, .80); G2 = C(.55, .55, .58)
    VD.loft(g, P, [(-h, 1.1), (-h, 0), (h, 0), (h, 1.1)], [FLAT, ASPHALT, FLAT], [G1, G1, C(.46, .475, .53), C(.46, .475, .53), G1, G1], s)
    VD.loft(g, P, [(h, 1.1), (h, -.6), (h * .6, -1.95), (-h * .6, -1.95), (-h, -.6), (-h, 1.1)], [FLAT] * 5, [G1, dim(G1, .8), dim(G1, .8), G2, G2, G2, G2, G2, dim(G1, .8), G1], s, flip=True)


# ---------------------------------------------------------------- 大件摆放：件名 → [(x, z, y, yaw, 名字?)]（y = 件的地面 y；None = 按岛面）
PLACE = {
    "bridge": [(1225.0, BLVD_Z, Y, 0.0)],                  # 塔在 1140 / 1310；纵断面按世界坐标定在 bridge.road_yw（改摆放要同步改 bridge.BX / BY / BZ）
    "approach": [(0.0, 0.0, 0.0, 0.0)],          # 悬索桥引桥（城边 x 976.5 → 桥西端 1075）：件里直接给世界坐标
    "tower": [(1832.0, BLVD_Z, Y + YC, -np.pi / 2)],        # 正面（+z）转到朝 -x：对着主干道和桥
    "ferris": [(1470.0, Z0 + 70, Y + YC, 0.0)],
    "coaster": [(1640.0, -520.0, Y + YC, 0.0)],
    "site": [(177.0, -303.0, None, 0.0)],
    "bayshore": [(0.0, 0.0, 0.0, 0.0)],          # 东岸湾岸线高架：件里直接给世界坐标
    "beach": [(40.0, 1181.0, 4.0, 0.0)],         # 沙滩只有 z 1158~1206 这一条（北是步道护岸、南是海）；台面抬到 4.0，三面下台阶到沙地（beach_steps）
}
RIDES = {"gate": (1560.0, BLVD_Z - 30.0, 0.0), "carousel": (PARK_HUB[0], PARK_HUB[1], 0.0), "drop": (1736.0, BLVD_Z - 170, 0.0), "swing": (1446.0, BLVD_Z - 200, 0.0), "balloon": (1540.0, BLVD_Z - 64, 0.0)}
STALLS = [(1470.0 + 26 * i, BLVD_Z - 52, 0.0) for i in range(4)] + [(1636.0, BLVD_Z - 110 - 22 * i, np.pi / 2) for i in range(3)]


UPDIR = os.path.dirname(os.path.abspath(__file__))     # 别用 HERE：import * 进来的模块会盖掉它


def hmap():
    b = open(UPDIR + "/out/hmap.bin", "rb").read(); n = 1024; Gd = np.frombuffer(b[16:16 + 4 * n * n], "<f4").reshape(n, n); return Gd


def ground_y(Gd, x, z, w, d, yaw):
    """件的占地上原来的地面高：取中位数（坡上的件自带护边）"""
    c, s_ = np.cos(yaw), np.sin(yaw); pts = []
    for u in np.linspace(-w / 2, w / 2, 9):
        for v in np.linspace(-d / 2, d / 2, 7):
            X = x + c * u + s_ * v; Z = z - s_ * u + c * v; pts.append(Gd[int((Z + 2048) / 4), int((X + 2048) / 4)])
    return float(np.median(pts)), float(np.min(pts)), float(np.max(pts))


def buried(Gd, x, z, y, rect, cell=2.0):
    """件自带的地面里，原来的地形已经顶到（或离得不到 6 厘米）的那些格子：[(x0, z0, x1, z1, False)] 局部坐标，挖掉不画 —— 不然两张面在坡上咬着闪（SCN-11）"""
    a, b, c, d = rect; xs = np.append(np.arange(a, c - .5, cell), c); zs = np.append(np.arange(b, d - .5, cell), d); XX, ZZ = np.meshgrid(xs + x, zs + z); u, v = (XX + 2048) / 4, (ZZ + 2048) / 4; i, j = u.astype(int), v.astype(int); u, v = u - i, v - j
    H = (Gd[j, i] * (1 - u) + Gd[j, i + 1] * u) * (1 - v) + (Gd[j + 1, i] * (1 - u) + Gd[j + 1, i + 1] * u) * v; m = np.maximum(np.maximum(H[:-1, :-1], H[1:, :-1]), np.maximum(H[:-1, 1:], H[1:, 1:])) > y - .06
    return [(float(xs[i0]), float(zs[j0]), float(xs[i1]), float(zs[j1]), False) for i0, j0, i1, j1 in FL._greedy(m)]


def steps(g, x, z, dx, dz, w, y0, y1, Gd=None):
    """从 (x, y0, z) 沿 (dx, dz) 往下走到 y1 的整跑台阶：踏步 0.34、踢面 ≤ 0.17，木踏板 + 石侧墙，逐级碰撞"""
    n = max(1, int(np.ceil((y0 - y1) / .17))); rise = (y0 - y1) / n; yaw = float(np.arctan2(dx, dz)); wood = C(.74, .56, .38); side = C(.86, .84, .80)
    for i in range(n):
        cx, cz = x + dx * (.34 * i + .17), z + dz * (.34 * i + .17); top = y0 - rise * (i + 1); bot = y1 - .6
        g.box((cx, bot, cz), (w, top - bot, .34), yaw, PLANK_H, dim(wood, .8), wood, top=PLANK_H, topc=wood, sides=13); g.solid((cx, bot, cz), (w, top - bot, .34), yaw)
    L = .34 * n; ox, oz = dz, -dx
    for sg in (-1, 1):
        a = (x + ox * sg * (w / 2 + .15), z + oz * sg * (w / 2 + .15)); g.beam(V(a[0], y0 + .45, a[1]), V(a[0] + dx * L, y1 + .45, a[1] + dz * L), .08, .08, FLAT, C(.95, .95, .96))


def beach_steps(g, x, z, y):
    """沙排台面（80×50，台面 y）东西两头各一跑 8 米宽下到沙地；落点高度按高度图"""
    Gd = hmap(); h = lambda X, Z: float(Gd[int((Z + 2048) / 4), int((X + 2048) / 4)])
    for sx, sz, dx, dz, w in ((x - 40.0, z + 6.0, -1.0, 0.0, 8.0), (x + 40.0, z + 6.0, 1.0, 0.0, 8.0)):      # 南沿紧贴海水，不往那边下
        y1 = h(sx + dx * 4, sz + dz * 4); y1 = max(y1, 1.9)
        if y - y1 > .2: steps(g, sx, sz, dx, dz, w, y, y1)


MODS = {}      # 件名 → 载进来的模块（导出车道用：湾岸线 lines()、引桥 road_profile()）


def lane_export():
    """车流烘焙（_tasks/city_life/up_lanes.py）要的几何：湾岸线中线 3D、引桥 + 悬索桥纵断面"""
    o = {}
    if "bayshore" in MODS:
        b = MODS["bayshore"]; Ln = b.lines(); o.update(bs_c=np.asarray(Ln["c"], "f8"), bs_off=np.array([b.OFF, b.W, getattr(b, "LANE_E", 4.68)]))
    if "approach" in MODS and hasattr(MODS["approach"], "road_profile"):
        r = MODS["approach"].road_profile(); o.update(rp_x=np.asarray(r["x"], "f8"), rp_y=np.asarray(r["y"], "f8"), rp_half=np.array([float(r.get("half", 10.0))]))
        if r.get("walk"): o["rp_walk"] = np.asarray(r["walk"], "f8")
    return o


def clip_grid(A, size):
    """跨格的三角形沿格线（x、z = size 的整数倍）切开，切出来的凸多边形扇形三角化。
       为什么：split() 按三角形中心分格，运行时 cu_sites._chunk 拿「整格」当包围盒（可见距离靠它一刀切开远近两张表）。
       岛面是 greedy 合出来的大矩形（一条车道几百米只有 2 个三角形），整条挂在中心那一格上：镜头看不到那一格时整条被视锥剔掉，
       脚下露出 6 米下面的海（12-18 负责人报的「走近有裂缝」）。切开以后每块几何都不出自己的格，包围盒就是对的。
       新点按重心线性插值所有顶点属性 —— 就是 GPU 原本在那里插出来的值，画面不变。"""
    P, N, U, L, Cc, I = A; t = I.reshape(-1, 3)
    cols = [P, N, U, L[:, None], Cc]; w = [c.shape[1] for c in cols]; V_ = np.concatenate([c.astype(np.float64) for c in cols], 1)
    x, z = P[t][:, :, 0], P[t][:, :, 2]; e = 1e-4
    cross = (np.floor((x.min(1) + e) / size) != np.floor((x.max(1) - e) / size)) | (np.floor((z.min(1) + e) / size) != np.floor((z.max(1) - e) / size))
    if not cross.any(): return A
    def cut(poly, ax, c):
        """凸多边形（顶点属性行）被 坐标 ax = c 切成两半"""
        lo, hi = [], []; n = len(poly)
        for k in range(n):
            a, b = poly[k], poly[(k + 1) % n]; da, db = a[ax] - c, b[ax] - c
            (lo if da <= 0 else hi).append(a)
            if da == 0: hi.append(a)
            if (da < 0 < db) or (db < 0 < da):
                q = a + (b - a) * (da / (da - db)); q[ax] = c; lo.append(q); hi.append(q)
        return [p for p in (lo, hi) if len(p) >= 3]
    newV = []; newI = []; base = len(V_)
    for tri in t[cross]:
        polys = [[V_[i] for i in tri]]
        for ax in (0, 2):
            out = []
            for pg in polys:
                cs = np.array([p[ax] for p in pg]); k0, k1 = int(np.floor((cs.min() + e) / size)) + 1, int(np.floor((cs.max() - e) / size))
                parts = [pg]
                for k in range(k0, k1 + 1):
                    nxt = []
                    for pp in parts: nxt += cut(pp, ax, k * size)
                    parts = nxt
                out += parts
            polys = out
        for pg in polys:
            # 去掉退化的（面积 ≈ 0）：切在顶点上会多出零面积三角
            q = np.array([p[[0, 2]] for p in pg]); area = .5 * abs(np.dot(q[:, 0], np.roll(q[:, 1], -1)) - np.dot(q[:, 1], np.roll(q[:, 0], -1)))
            pos = np.array([p[:3] for p in pg]); n3 = np.linalg.norm(np.cross(pos[1:] - pos[0], np.roll(pos[1:], -1, 0) - pos[0]), axis=1).sum()
            if area < 1e-6 and n3 < 1e-6: continue
            o = base + len(newV); newV += pg
            for k in range(1, len(pg) - 1): newI += [o, o + k, o + k + 1]
    keep = t[~cross].ravel(); V2 = np.concatenate([V_, np.array(newV)]) if newV else V_
    o = 0; outs = []
    for c, k in zip(cols, w): outs.append(V2[:, o:o + k].astype(c.dtype)); o += k
    outs[3] = outs[3][:, 0]
    return (*outs, np.concatenate([keep, np.array(newI, keep.dtype)]))


def overhang(B, Tb, size):
    """每块顶点超出自己那一格的最大距离（米）"""
    P = B[0]; worst = 0.0
    for e in Tb:
        q = P[e[2]:e[2] + e[3]]; x0, z0 = e[0] * size, e[1] * size
        worst = max(worst, float(np.maximum(x0 - q[:, 0], q[:, 0] - x0 - size).max()), float(np.maximum(z0 - q[:, 2], q[:, 2] - z0 - size).max()))
    return worst


def main():
    rng = np.random.default_rng(20261217); st = G(); dt = G(); anims = []; sites = []
    M, XX, ZZ = layout(); say("岛布置", M.shape); marks = paint(); inlay = []
    lo = G(); ground(lo, M, holes=tail_holes())        # 手机 / 远景简模：岛面大块 + 岛边四面 + 几件地标的轮廓
    for a, b, c, d, n in ((X0, X1, Z1, Z1, V(0, 0, 1)), (X1, X0, Z0, Z0, V(0, 0, -1)), (X1, X1, Z1, Z0, V(1, 0, 0)), (X0, X0, Z0, Z1, V(-1, 0, 0))):
        lo.flat(V(a, -1.0, c), V(b, -1.0, d), V(b, Y + YC, d), V(a, Y + YC, c), n, STONEWALL, C(.80, .82, .86))
    seawall(st, dt); deck_solids(st, M); trees(st, M, rng)
    T = towers(rng); st.add(T.crown); st.solids += T.solids; say("塔楼 / 中层楼", len(T.rows))
    import plants
    for x, z in T.trees:
        if tree_ok(M, x, z): st.add(plants.CATALOG["green_a"]["lods"][1], (x, Y + YC, z), float(rng.uniform(0, 6.28)), float(rng.uniform(.85, 1.1)))
    sites.append(["island", X0, Z0, X1, Z1, Y])
    fr = G(); elevated(st, dt, fr); say("高架 三角", tris(fr))
    Gd = hmap() if os.path.exists(UPDIR + "/out/hmap.bin") else None
    def put(nm, d, x, z, y, yaw):
        if y is None:
            w, dd = d.get("size", (40, 40)); y, ylo, yhi = ground_y(Gd, x, z, w, dd, yaw); say("  %s 地面 中 %.2f 低 %.2f 高 %.2f" % (nm, y, ylo, yhi))
        if "floor" in d: q, fy, l, col, mk = d["floor"]; f = G(); FL.floor(f, q, fy, l, col, [*mk, *(buried(Gd, x, z, y + fy, q) if Gd is not None else [])]); st.add(f, (x, y, z), yaw)      # 工地的地面（yaw = 0）
        st.add(d.get("static", G()), (x, y, z), yaw); dt.add(d.get("detail", G()), (x, y, z), yaw)
        if nm in ("tower", "ferris") and "far" not in d: lo.add(d.get("static", G()), (x, y, z), yaw)      # 没有专门远景简模的地标整模进远景（桥有 far，下一行加）
        if "far" in d: lo.add(d["far"], (x, y, z), yaw)          # 湾岸线自带远景简模
        c, s_ = np.cos(yaw), np.sin(yaw); R = lambda p: (c * p[0] + s_ * p[2] + x, p[1] + y, -s_ * p[0] + c * p[2] + z)
        for l in d.get("lamps", []): st.lamps.append(R(l))
        for a, b, a1, b1, t in d.get("inlay", []): p, q = R((a, 0, b)), R((a1, 0, b1)); inlay.append((min(p[0], q[0]), min(p[2], q[2]), max(p[0], q[0]), max(p[2], q[2]), t))      # 件要的铺地：嵌进岛面（只认 90 度整数倍的 yaw）
        for a in d.get("anim", []):
            a = dict(a); a["_xyz"] = (x, y, z); a["_yaw"] = yaw; a["_nm"] = nm; anims.append(a)
        w, dd = d.get("size", (40, 40)); sites.append([nm, x - max(w, dd) / 2, z - max(w, dd) / 2, x + max(w, dd) / 2, z + max(w, dd) / 2, y])
    if "--no-parts" not in sys.argv:
        for nm, places in PLACE.items():
            try:
                sp = importlib.util.spec_from_file_location("cu_part_" + nm, UPDIR + "/parts/%s.py" % nm); mod = importlib.util.module_from_spec(sp); sp.loader.exec_module(mod); MODS[nm] = mod; d = mod.build(0)      # 按路径载：site 和标准库同名
            except Exception as e: say("  缺件 %s：%r" % (nm, e)); continue
            say("  件 %s 轮廓 %d 细节 %d 碰撞 %d 会动 %d" % (nm, tris(d.get("static", G())), tris(d.get("detail", G())), len(d.get("static", G()).solids) + len(d.get("detail", G()).solids), len(d.get("anim", []))))
            for x, z, y, yaw in places: put(nm, d, x, z, y, yaw)
        try:
            R_ = importlib.import_module("rides").build(0); items = R_.get("items", {})
            for k, (x, z, yaw) in RIDES.items():
                if k in items: put(k, items[k], x, z, Y + YC, yaw)
            if "stall" in items:
                for x, z, yaw in STALLS: put("stall", items["stall"], x, z, Y + YC, yaw)
        except Exception as e: say("  缺件 rides：%s" % e)
    n0 = tris(st), tris(dt); ground(st, M, dt, marks, inlay, tail_holes() + [(x - EW / 2, z0, x + EW / 2, z1) for x, z0, z1 in ramp_feet()])
    st.flat(V(X0 + .3, Y - .8, Z0 + .3), V(X1 - .3, Y - .8, Z0 + .3), V(X1 - .3, Y - .8, Z1 - .3), V(X0 + .3, Y - .8, Z1 - .3), UP, ASPHALT, C(.60, .61, .64))      # 垫底：拼缝上偶尔漏的一两个像素看见的是暗沥青，不是底下的海
    say("岛面 三角", tris(st) - n0[0], tris(dt) - n0[1]); n0 = tris(st); park_geo(st); say("园路 三角", tris(st) - n0); groves(st, M, sites, rng)
    if "--no-parts" not in sys.argv:
        for x, z, y, _ in PLACE["beach"]: beach_steps(st, x, z, y)
    pk = Pack()
    lo.add(fr); CH = {"st": 128.0, "lf": 128.0, "fr": 64.0, "lff": 64.0, "lo": 128.0, "lfl": 128.0, "dt": 64.0, "lfd": 64.0}
    for nm, g in (("st", st), ("dt", dt), ("fr", fr), ("lo", lo)):
        A, n0 = FL.sound(g.weld()); P, N, U, L, Cc, I = A; t = I.reshape(-1, 3); lf = L[t[:, 0]] >= 200; say("  %s 去掉空三角 %d" % (nm, n0))
        for sub, m in ((nm, ~lf), ({"st": "lf", "dt": "lfd", "fr": "lff", "lo": "lfl"}[nm], lf)):
            if not m.any(): pk.head[sub] = []; continue
            tt = t[m]; u, inv = np.unique(tt, return_inverse=True); As = (P[u], N[u], U[u], L[u], Cc[u], inv.ravel())
            if sub == nm: n0 = len(As[5]) // 3; As = clip_grid(As, CH[sub]); say("  %s 跨格三角切开：%d → %d" % (sub, n0, len(As[5]) // 3))     # 树叶卡片不切（本来就不跨格）
            B, Tb = split(As, CH[sub]); oh = overhang(B, Tb, CH[sub])
            if oh > .05: say("  !! %s 有几何超出自己那一格 %.2f 米（运行时包围盒 = 整格，会被剔掉）" % (sub, oh))
            for q, e in enumerate(Tb):
                v0, nv, i0, ni = e[2], e[3], e[4], e[5]; pk.mesh("%s@%d" % (sub, q), [x[v0:v0 + nv] for x in B[:5]] + [B[5][i0:i0 + ni]]); e[2], e[4] = 0, 0
            pk.head[sub] = Tb; pk.head[sub + "_c"] = CH[sub]; pk.head[sub + "_pc"] = 1; say("网格 %s：三角 %d 块 %d" % (sub, len(B[5]) // 3, len(Tb)))
    tp, tn, tu, ti = T.arrays(); pk.put("tw.pos", tp, "<f4"); pk.put("tw.nrm", tn, "<f4"); pk.put("tw.uv2", tu, "<f4"); pk.put("tw.idx", ti, "<i4"); pk.head["tw_rows"] = T.rows
    AH = []
    for i, a in enumerate(anims):
        h = {k: v for k, v in a.items() if not isinstance(v, (G, list)) or k == "pivot"}; h["path"] = [list(map(float, p)) for p in a.get("path", [])]
        for k in ("g", "rotor", "pod"):
            if isinstance(a.get(k), G):
                A = a[k].weld(); pk.mesh("an.%d.%s" % (i, k), A)
        # 摩天轮：几种颜色的吊舱各一份，运行时按序号轮着用
        pods = [p for p in a.get("pods", []) if isinstance(p, G)]
        for j, p in enumerate(pods): pk.mesh("an.%d.pod%d" % (i, j), p.weld())
        h["pods"] = len(pods)
        AH.append(h)
    pk.head["anim"] = AH
    S9 = [to_solid(b) for g in (st, dt) for b in g.solids]      # fr（远景简模）不收碰撞：细节件里的桥面已经有
    gr, cs, ci = index_solids(S9); pk.head["grid"] = gr; pk.put("solids", S9, "<f4"); pk.put("cell_start", cs, "<i4"); pk.put("cell_idx", ci, "<i4"); say("实心盒", len(S9), "格", gr)
    pk.head["lamps"] = [list(map(float, l)) for l in st.lamps + dt.lamps]; pk.head["sites"] = sites; pk.head["rect"] = [X0, Z0, X1, Z1]
    say("写盘 %.2f MB → %s" % (pk.save(OUT) / 1e6, OUT))
    em, ey = elev_prof(); np.savez_compressed(UPDIR + "/out/island.npz", M=M, rect=np.array([X0, Z0, X1, Z1, CELL, Y, YC]), S9=np.asarray(S9, "f4"), el_m=em, el_y=ey, el_gap=np.array([EGAP, EW]),
        sites=np.array([[float(v) for v in q[1:6]] for q in sites], "f4"), site_nm=np.array([str(q[0]) for q in sites]), cls=np.array([WALK, ROAD, GRASSZ, PLAZA, PROM, MEDIAN]), zebra=np.array(ZEBRA, "f4").reshape(-1, 4), **lane_export())
    say("岛布置 → out/island.npz（车道 / 行人烘焙用）")


if __name__ == "__main__": main()
