"""HR 涩谷十字路口精品楼 · 立面构件库（离线）。契约见 _tasks/city_hero/DESIGN.md §2~§4。
   一切顶点直接是世界坐标（x 东、y 上、z 南，原点 = 路口），网格挂原点不转不缩（DK 要求）。
   顶点：pos / nrm / uv / uv2 = (楼号, 层号) / col = (染色 rgb, a = 烘的环境遮蔽，1 = 不遮) / idx。
   绕序：Godot 顺时针为正面——face() 收「从正面看逆时针」的点（左下、右下、右上、左上），写出时翻成顺时针。
   贴图 v：V_IMG = True 时一律按「图片方向」出（v 往下增大，贴图直接采样就是正的）：
     0~5、11、12 层 v = −高度 / 跨度；6~10、15 层 v = 层号 + (1 − 层内高度比)，floor(v) 仍 = 第几层；
     13 层 2×2 格、14 层横带、100/101 招牌图集本来就是图片方向。"""
import os, json, gzip, struct, math
import numpy as np
import cv2

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(HERE + "/../..")
DATA = ROOT + "/content/map_shibuya/data/"
TEX = ROOT + "/content/map_shibuya/textures/"
V_IMG = True

# ---------------------------------------------------------------- 层号（DESIGN §2 / §4）
CONC, TILE, METAL, ALU, PANEL, STONE, CW, RIB, PUNCH, RES, SHOP, LOUVER, ROOFL, MECH, TRIM, RAIL = range(16)
SIGN, SIGN_D, SIGN2, SIGN2_D, FLAT, GLOW = 100, 101, 102, 103, 200, 201
SIGN3, SIGN3_D = 104, 105                     # 招牌第三页（sign_atlas3.json，版式和前两页不同，格子第 5 个数 = 3）
SPAN = {CONC: 4.0, TILE: 2.0, METAL: 3.0, ALU: 3.0, PANEL: 3.0, STONE: 4.0, LOUVER: 3.0, ROOFL: 8.0}
CELL_L = {CW, RIB, PUNCH, RES, SHOP, RAIL}
# 收边条（层 14 的第 k 条横带）
T_COPING, T_SLAB, T_ALU, T_DARK, T_STEEL, T_RUBBER, T_STEP, T_DOOR, T_GOLD, T_BRICK, T_HAZ, T_CANOPY, T_WOOD, T_GREEN, T_NEON, T_LED = range(16)
# 设备小图集 2×2 格：(u0, v0, u1, v1)
M_AC, M_VENT, M_BOX, M_TANK = (0, 0, .5, .5), (.5, 0, 1, .5), (0, .5, .5, 1), (.5, .5, 1, 1)
UP = np.array([0.0, 1.0, 0.0])

WHITE = (.95, .95, .94); GREY = (.62, .64, .67); DARK = (.20, .21, .24); BLACK = (.10, .10, .12); STEEL = (.55, .58, .62); CREAM = (.93, .89, .80)
# 第三轮「明亮干净」默认色：店面门头带浅银灰（深色只做点缀）、贴邻楼的实墙浅灰、屋面按楼号在几种浅色防水层里挑（从天上看不发灰发暗，和 220 米外老楼的浅屋顶接上）
FASCIA = (.86, .87, .88); PARTY = (.90, .90, .89)
ROOF_COLS = [(1.0, 1.0, .99), (.93, .97, .96), (.98, .96, .92), (.92, .95, 1.0), (.96, .96, .96), (.90, .96, .92)]


def V(*a): return np.array(a, float)
def hz(n): return V(n[0], 0, n[1]) if len(n) == 2 else np.asarray(n, float)
def right_of(n):
    """从外面看这面（外法线 n，水平）时，观众的右手方向"""
    n = hz(n); return V(n[2], 0, -n[0])


# ---------------------------------------------------------------- 城里数据（只读）
class City:
    def __init__(s):
        raw = open(DATA + "bldg.bin", "rb").read(); n = struct.unpack_from("<I", raw)[0]
        dt = np.dtype([("base", "<f4"), ("top", "<f4"), ("fh", "<f4"), ("style", "u1"), ("r", "u1"), ("g", "u1"), ("b", "u1"), ("core", "u1"), ("seed", "u1"),
                       ("x0", "<u2"), ("z0", "<u2"), ("x1", "<u2"), ("z1", "<u2"), ("pad", "<u2"), ("area", "<u4")])
        s.R = np.frombuffer(raw, dtype=dt, offset=4, count=n); s.count = n
        g = open(DATA + "grid_layers.bin", "rb").read(); assert g[:4] == b"CSG2"; sz = struct.unpack_from("<4I", g, 4); o = 20; L = []
        for k in sz[:2]: L.append(gzip.decompress(g[o:o + k])); o += k
        s.terr = (np.frombuffer(L[0], "<u2").reshape(2048, 2048).astype(np.float32) - 5000) / 100
        s.bid = np.frombuffer(L[1], "<u2").reshape(2048, 2048)
        s.meta = json.load(open(DATA + "meta.json", encoding="utf-8"))

    def rec(s, b): return s.R[b]

    def t(s, x, z):
        """地形高（双线性，x z 可以是数组）"""
        x = np.asarray(x, float) + 1024 - .5; z = np.asarray(z, float) + 1024 - .5; i = np.clip(np.floor(x).astype(int), 0, 2046); j = np.clip(np.floor(z).astype(int), 0, 2046); fx = np.clip(x - i, 0, 1); fz = np.clip(z - j, 0, 1); T = s.terr
        return T[j, i] * (1 - fx) * (1 - fz) + T[j, i + 1] * fx * (1 - fz) + T[j + 1, i] * (1 - fx) * fz + T[j + 1, i + 1] * fx * fz

    def bid_at(s, x, z):
        i = np.clip(np.floor(np.asarray(x, float)).astype(int) + 1024, 0, 2047); j = np.clip(np.floor(np.asarray(z, float)).astype(int) + 1024, 0, 2047); return s.bid[j, i]

    def mask(s, b, pad=4):
        r = s.R[b]; x0, z0, x1, z1 = int(r["x0"]) - pad, int(r["z0"]) - pad, int(r["x1"]) + pad + 1, int(r["z1"]) + pad + 1
        return (s.bid[z0:z1, x0:x1] == b), x0 - 1024, z0 - 1024


# ---------------------------------------------------------------- 平面几何
def area2(P): P = np.asarray(P); return float(np.sum(P[:, 0] * np.roll(P[:, 1], -1) - np.roll(P[:, 0], -1) * P[:, 1]) / 2)
def orient(P):
    """统一成 (x, z) 数学意义上的顺时针（面积 < 0）：沿边走 = 从外面看往右，外法线 = (−tz, tx)"""
    P = np.asarray(P, float); return P[::-1].copy() if area2(P) > 0 else P.copy()
def edge_n(P):
    d = np.roll(P, -1, 0) - P; L = np.linalg.norm(d, axis=1); t = d / L[:, None]; return t, np.stack([-t[:, 1], t[:, 0]], 1), L
def inside(P, x, z):
    """点在多边形里（偶奇规则），x z 数组"""
    x = np.asarray(x, float); z = np.asarray(z, float); c = np.zeros(x.shape, bool); n = len(P)
    for i in range(n):
        a, b = P[i], P[(i + 1) % n]
        m = ((a[1] > z) != (b[1] > z)); xi = a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1] + 1e-12); c ^= m & (x < xi)
    return c


def offset(P, o, maxm=3.0):
    """多边形整体外扩 o 米（负 = 内缩），斜接角；P 已 orient"""
    t, n, _ = edge_n(P); nm = np.roll(n, 1, 0); s = n + nm; k = 1 + (n * nm).sum(1); k = np.maximum(k, .25)
    return P + s * (o / k)[:, None]


def line_x(p, d, q, e):
    """直线 p + a d 与 q + b e 的交点"""
    m = np.array([[d[0], -e[0]], [d[1], -e[1]]]); a = np.linalg.solve(m, q - p)[0]; return p + a * d


def simplify_snap(C, eps, snap_deg=9.0):
    """轮廓 → Douglas-Peucker → 近平行的边吸到主方向 → 各边重新最小二乘、相邻交点作顶点"""
    ap = cv2.approxPolyDP(C.astype(np.float32).reshape(-1, 1, 2), eps, True).reshape(-1, 2).astype(float)
    if len(ap) < 3: return ap
    # 每条近似边对应原轮廓的一段，用那段点拟直线
    idx = [int(np.argmin(np.hypot(*(C - a).T))) for a in ap]
    n = len(ap); lines = []
    for i in range(n):
        i0, i1 = idx[i], idx[(i + 1) % n]; seg = C[i0:i1 + 1] if i1 >= i0 else np.concatenate([C[i0:], C[:i1 + 1]])
        if len(seg) < 2: seg = np.array([ap[i], ap[(i + 1) % n]])
        c = seg.mean(0); u, sv, vt = np.linalg.svd(seg - c); d = vt[0]
        if d @ (ap[(i + 1) % n] - ap[i]) < 0: d = -d
        lines.append([c, d, np.hypot(*(ap[(i + 1) % n] - ap[i]))])
    # 主方向（按边长加权，模 90°）
    ang = np.array([math.atan2(l[1][1], l[1][0]) for l in lines]); wl = np.array([l[2] for l in lines])
    best = max(np.linspace(0, math.pi / 2, 180, endpoint=False), key=lambda a0: np.sum(wl * np.cos(4 * (ang - a0))))
    for l in lines:
        a = math.atan2(l[1][1], l[1][0]); k = round((a - best) / (math.pi / 2)); a1 = best + k * math.pi / 2
        if abs(a - a1) < math.radians(snap_deg): l[1] = np.array([math.cos(a1), math.sin(a1)])
    out = []
    for i in range(n):
        a, b = lines[i - 1], lines[i]
        if abs(a[1][0] * b[1][1] - a[1][1] * b[1][0]) < 0.08: out.append((ap[i] + 0) * 1.0)   # 近平行：保留原顶点
        else: out.append(line_x(a[0], a[1], b[0], b[1]))
    return np.array(out)


def clean(P, min_len=0.6):
    """去掉过短的边和共线点"""
    P = list(map(np.asarray, P)); ch = True
    while ch and len(P) > 3:
        ch = False
        for i in range(len(P)):
            a, b, c = P[i - 1], P[i], P[(i + 1) % len(P)]
            u, v = b - a, c - b; lu, lv = np.hypot(*u), np.hypot(*v)
            spike = lu > 1e-6 and lv > 1e-6 and (u @ v) / (lu * lv) < -0.94          # 回头的尖刺
            if lu < min_len or spike or abs(u[0] * v[1] - u[1] * v[0]) < 0.02 * lu * lv:
                P.pop(i); ch = True; break
    return np.array(P)


class Foot:
    """一栋楼的占地：栅格 mask（1 米）+ 拟合出来的干净多边形"""
    UP_ = 4

    def __init__(s, city, b, eps=0.8, snap=9.0, rect=False):
        s.b = b; m, s.ox, s.oz = city.mask(b); s.m = m; up = s.UP_
        big = cv2.resize(m.astype(np.uint8) * 255, None, fx=up, fy=up, interpolation=cv2.INTER_NEAREST)
        cs, _ = cv2.findContours(big, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE); c = max(cs, key=cv2.contourArea)[:, 0, :].astype(float)
        s.contour = c / up + [s.ox + .5 / up, s.oz + .5 / up]
        s.dt = cv2.distanceTransform((big == 0).astype(np.uint8), cv2.DIST_L2, 5) / up   # 栅格外的点离栅格多远（米）
        if rect: P = orient(cv2.boxPoints(cv2.minAreaRect(s.contour.astype(np.float32))).astype(float))
        else: P = orient(clean(simplify_snap(s.contour, eps, snap)))
        s.poly = s.fit_inside(P)

    def out_dist(s, x, z):
        up = s.UP_; i = np.clip(((np.asarray(x) - s.ox) * up).astype(int), 0, s.dt.shape[1] - 1); j = np.clip(((np.asarray(z) - s.oz) * up).astype(int), 0, s.dt.shape[0] - 1); return s.dt[j, i]

    def edge_out(s, P):
        """每条边离开栅格的最大距离"""
        r = []
        for i in range(len(P)):
            a, b = P[i], P[(i + 1) % len(P)]; L = np.hypot(*(b - a)); k = max(2, int(L * 8)); w = np.linspace(0, 1, k)[:, None]; q = a * (1 - w) + b * w; r.append(float(s.out_dist(q[:, 0], q[:, 1]).max()))
        return np.array(r)

    def fit_inside(s, P, it=4):
        """每条边按自己出界的量往里平移（≤ 1 米），重算交点"""
        for _ in range(it):
            d = s.edge_out(P)
            if d.max() < .04: break
            t, n, _ = edge_n(P); d = np.minimum(d + .02, 1.0) * (d > .04)
            Q = []
            for i in range(len(P)):
                j = i - 1; pa = P[j] - n[j] * d[j]; pb = P[i] - n[i] * d[i]
                if abs(t[j][0] * t[i][1] - t[j][1] * t[i][0]) < 0.05: Q.append(pb)
                else: Q.append(line_x(pa, t[j], pb, t[i]))
            P = orient(clean(np.array(Q)))
        return P

    def max_out(s, P=None): return float(s.edge_out(s.poly if P is None else P).max())

    def max_under(s, P=None):
        """栅格里没被多边形盖住的地方离多边形最远多少米（墙往里缩得太多 = 撞到看不见的墙）"""
        P = s.poly if P is None else P; up = s.UP_; H, W = s.m.shape; pm = np.zeros((H * up, W * up), np.uint8)
        cv2.fillPoly(pm, [((P - [s.ox, s.oz]) * up).round().astype(np.int32)], 1)
        big = cv2.resize(s.m.astype(np.uint8), (W * up, H * up), interpolation=cv2.INTER_NEAREST)
        d = cv2.distanceTransform((pm == 0).astype(np.uint8), cv2.DIST_L2, 5) / up
        return float((d * (big > 0)).max())


def fillet(P, i, r, seg=8):
    """把第 i 个（凸）角换成半径 r 的圆弧（弧在原角里面）"""
    n = len(P); a, b, c = P[i - 1], P[i], P[(i + 1) % n]; u = (a - b) / np.hypot(*(a - b)); v = (c - b) / np.hypot(*(c - b)); th = math.acos(np.clip(u @ v, -1, 1))
    dt = r / math.tan(th / 2); dt = min(dt, .45 * np.hypot(*(a - b)), .45 * np.hypot(*(c - b))); r = dt * math.tan(th / 2)
    p0 = b + u * dt; p1 = b + v * dt; bis = (u + v) / np.hypot(*(u + v)); cc = b + bis * (r / math.sin(th / 2))
    a0 = math.atan2(*(p0 - cc)[::-1]); a1 = math.atan2(*(p1 - cc)[::-1]); da = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
    arc = [cc + r * np.array([math.cos(a0 + da * k / seg), math.sin(a0 + da * k / seg)]) for k in range(seg + 1)]
    return np.array(list(P[:i]) + arc + list(P[i + 1:]))


def sharp_corner(P, x, z, r=5.0):
    """(x, z) 附近 r 米内的那几个顶点（小倒角 / 小圆角）收回成一个尖角：前后两条边的直线求交（之后再按需要倒大角 / 做弧面）"""
    P = [np.asarray(p, float) for p in P]; n = len(P); near = [i for i in range(n) if np.hypot(P[i][0] - x, P[i][1] - z) < r]
    if len(near) < 2: return np.array(P)
    # 找成一串的顶点（可能跨首尾）
    st = next(i for i in near if (i - 1) % n not in near); k = 0
    while (st + k) % n in near: k += 1
    pa, a0 = P[(st - 1) % n], P[st]; b1, pb = P[(st + k - 1) % n], P[(st + k) % n]
    c = line_x(pa, (a0 - pa) / np.hypot(*(a0 - pa)), pb, (b1 - pb) / np.hypot(*(b1 - pb)))
    keep = [P[(st + k + j) % n] for j in range(n - k)]
    return np.array(keep + [c])


def chamfer(P, x, z, width):
    """把离 (x, z) 最近的那个角切成宽 width 米的斜面（转角大屏用）"""
    P = np.asarray(P, float); n = len(P); i = int(np.argmin(np.hypot(P[:, 0] - x, P[:, 1] - z)))
    a, b, c = P[i - 1], P[i], P[(i + 1) % n]; u = (a - b) / np.hypot(*(a - b)); v = (c - b) / np.hypot(*(c - b)); th = math.acos(np.clip(u @ v, -1, 1))
    t = width / (2 * math.sin(th / 2)); t = min(t, .9 * np.hypot(*(a - b)), .9 * np.hypot(*(c - b)))
    return np.array(list(P[:i]) + [b + u * t, b + v * t] + list(P[i + 1:]))


def curve_edge(P, x, z, sag=1.0, wA=5.0, wB=5.0, facet=2.7, it=900):
    """离 (x, z) 最近的那条边做成外凸弧面幕墙（QFRONT 那种）：中间贴原边线、两头往里 sag 米（抛物线），
       两头和前后两条边的折角在 wA / wB 米范围里磨圆；整段按约 facet 米切成折面（一面一跨，窗不跨折线）。
       全程在原多边形里面（凸角只会往里收），离原边最多约 sag + 磨圆量。"""
    P = orient(P); n = len(P)
    d = [np.hypot(*((P[i] + P[(i + 1) % n]) / 2 - [x, z])) for i in range(n)]; i = int(np.argmin(d))
    pa, a, b, pb = P[i - 1], P[i], P[(i + 1) % n], P[(i + 2) % n]
    L = np.hypot(*(b - a)); t = (b - a) / L; nrm = np.array([-t[1], t[0]])
    def seg(p, q):
        k = max(2, int(np.ceil(np.hypot(*(q - p)) / .1))); w = np.linspace(0, 1, k + 1)[:, None]; return p * (1 - w) + q * w
    sb = np.linspace(0, L, max(2, int(np.ceil(L / .1))) + 1); bow = a + np.outer(sb, t) - np.outer(sag * (2 * sb / L - 1) ** 2, nrm)
    C = np.concatenate([seg(pa, bow[0])[:-1], bow, seg(bow[-1], pb)[1:]]); nA = len(seg(pa, bow[0])) - 1; nB = nA + len(bow) - 1
    ds = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(C, axis=0).T))]); sA, sB = ds[nA], ds[nB]
    wA = min(wA, .45 * sA); wB = min(wB, .45 * (ds[-1] - sB))
    mv = (np.abs(ds - sA) < wA) | (np.abs(ds - sB) < wB); mv[0] = mv[-1] = False; idx = np.nonzero(mv)[0]
    for _ in range(it): C[idx] += .5 * (.5 * (C[idx - 1] + C[idx + 1]) - C[idx])
    ds = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(C, axis=0).T))])
    s0, s1 = sA - wA, sB + wB; k = max(2, int(round((s1 - s0) / facet))); ss = np.linspace(s0, s1, k + 1)
    pts = np.stack([np.interp(ss, ds, C[:, 0]), np.interp(ss, ds, C[:, 1])], 1)
    out = [P[(i + 2 + j) % n] for j in range(n - 2)]          # pb … pa（不含 a、b）
    return orient(np.array(out + list(pts)))


def earclip(P):
    """简单多边形三角化（P 任意绕向），返回索引三元组（绕向和 P 一致）"""
    P = np.asarray(P, float); idx = list(range(len(P))); sg = 1 if area2(P) > 0 else -1; T = []
    def cr(a, b, c): return ((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) * sg
    guard = 0
    while len(idx) > 3 and guard < 10000:
        guard += 1; ok = False
        for k in range(len(idx)):
            i0, i1, i2 = idx[k - 1], idx[k], idx[(k + 1) % len(idx)]; a, b, c = P[i0], P[i1], P[i2]
            if cr(a, b, c) <= 1e-9: continue
            bad = False
            for j in idx:
                if j in (i0, i1, i2): continue
                p = P[j]
                if cr(a, b, p) >= -1e-9 and cr(b, c, p) >= -1e-9 and cr(c, a, p) >= -1e-9: bad = True; break
            if bad: continue
            T.append((i0, i1, i2)); idx.pop(k); ok = True; break
        if not ok: break
    if len(idx) == 3: T.append(tuple(idx))
    return T


# ---------------------------------------------------------------- 网格
class Mesh:
    def __init__(s, bid):
        s.bid = bid; s.P = []; s.N = []; s.U = []; s.L = []; s.C = []; s.A = []; s.shop_map = None

    def face(s, pts, uvs, layer, col=WHITE, ao=1.0, n=None):
        """凸多边形一面：pts 从正面看逆时针（左下 右下 右上 左上）；n 给了就按 n 校正绕向。
           店面层（SHOP = 10）有 shop_map 时换成按店种分的 16~23（Bld.shop_layer_at，第三轮店面室内贴图数组）"""
        P = np.asarray(pts, float); U = np.asarray(uvs, float); k = len(P)
        if layer == SHOP and s.shop_map is not None: layer = s.shop_map(P)
        nn = np.cross(P[1] - P[0], P[-1] - P[0]); ln = np.linalg.norm(nn)
        if ln < 1e-10:
            nn = np.cross(P[2] - P[0], P[1] - P[0]) * -1; ln = np.linalg.norm(nn)
            if ln < 1e-10: return
        nn /= ln
        if n is not None and nn @ np.asarray(n, float) < 0: P = P[::-1]; U = U[::-1]; ao = ao[::-1] if np.ndim(ao) else ao; nn = -nn
        A = np.broadcast_to(np.asarray(ao, float), (k,))
        for i in range(1, k - 1):
            for j in (0, i + 1, i):           # 顺时针（Godot 正面）
                s.P.append(P[j]); s.U.append(U[j]); s.A.append(A[j]); s.N.append(nn)
            s.L.extend([layer] * 3); s.C.extend([col] * 3)

    def tris(s): return len(s.P) // 3

    def arrays(s):
        P = np.array(s.P, np.float32).reshape(-1, 3); N = np.array(s.N, np.float32).reshape(-1, 3); U = np.array(s.U, np.float32).reshape(-1, 2)
        L = np.array(s.L, np.float32); C = np.clip(np.round(np.array(s.C, float).reshape(-1, 3) * 255), 0, 255).astype(np.uint8)
        A = np.clip(np.round(np.array(s.A, float) * 255), 0, 255).astype(np.uint8)
        # 焊接完全相同的顶点（同位置 / 法线 / uv / 层 / 颜色）
        key = np.concatenate([np.round(P * 1000).astype(np.int64), np.round(N * 1000).astype(np.int64), np.round(U * 4096).astype(np.int64), L[:, None].astype(np.int64), C.astype(np.int64), A[:, None].astype(np.int64)], 1)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        UV2 = np.stack([np.full(len(first), float(s.bid), np.float32), L[first]], 1)
        return dict(pos=P[first], nrm=N[first], uv=U[first], uv2=UV2, col=np.concatenate([C[first], A[first][:, None]], 1), idx=inv.ravel().astype(np.int32))


# ---------------------------------------------------------------- uv 小工具
def tile_uv(pts, layer, right, up=UP):
    """0~5、11、12：世界米数 / 跨度；u 沿 right，v 沿 up（V_IMG 时往下增大）"""
    sp = SPAN.get(layer, 3.0); P = np.asarray(pts, float); u = P @ hz(right) / sp; v = P @ np.asarray(up, float) / sp
    return np.stack([u, -v if V_IMG else v], 1)


def cell_v(k, f):
    """6~10、15 层：第 k 层、层内高度比 f（0 底 1 顶）"""
    f = np.asarray(f, float); return k + (1 - f) if V_IMG else k + f


def strip_v(k, top):
    """14 层第 k 条横带：top=True 取带的上沿"""
    return (k * 64 + 2) / 1024 if top else ((k + 1) * 64 - 2) / 1024


# ---------------------------------------------------------------- 基本构件
def quad_v(M, o, n, w, h, layer, uv, col=WHITE, ao=1.0, up=UP):
    """竖直（或沿 up 的）矩形：o = 从正面看的左下角，n 外法线；uv = 四角 [左下 右下 右上 左上]"""
    r = right_of(n) if np.allclose(up, UP) else np.cross(up, hz(n)) * -1
    a = np.asarray(o, float); b = a + r * w; c = b + np.asarray(up, float) * h; d = a + np.asarray(up, float) * h
    M.face([a, b, c, d], uv, layer, col, ao, n=hz(n))


def box(M, c, n, w, h, d, layer=FLAT, col=GREY, faces="fblrt", uvmode="tile", ao=1.0, strip=None, cell=None, topcol=None, sidecol=None):
    """盒子：c = 背面底边中点，n = 外法线（水平），w 横宽 h 高 d 外伸；faces 从 f 前 b 后 l 左 r 右 t 顶 u 底 里挑。
       uvmode：tile（世界米数）、strip（层 14 第 strip 条，u 沿长边）、cell（层 13 的某格，每面整格）、none"""
    n = hz(n); n = n / np.linalg.norm(n); r = right_of(n); c = np.asarray(c, float)
    def P(a, y, e): return c + r * a + UP * y + n * e
    w2 = w / 2
    F = {"f": ([P(-w2, 0, d), P(w2, 0, d), P(w2, h, d), P(-w2, h, d)], n, r, UP),
         "b": ([P(w2, 0, 0), P(-w2, 0, 0), P(-w2, h, 0), P(w2, h, 0)], -n, -r, UP),
         "r": ([P(w2, 0, d), P(w2, 0, 0), P(w2, h, 0), P(w2, h, d)], r, -n, UP),
         "l": ([P(-w2, 0, 0), P(-w2, 0, d), P(-w2, h, d), P(-w2, h, 0)], -r, n, UP),
         "t": ([P(-w2, h, d), P(w2, h, d), P(w2, h, 0), P(-w2, h, 0)], UP, r, -n),
         "u": ([P(-w2, 0, 0), P(w2, 0, 0), P(w2, 0, d), P(-w2, 0, d)], -UP, r, n)}
    for k in faces:
        pts, nn, rr, uu = F[k]; pts = np.array(pts)
        if uvmode == "tile": uv = tile_uv(pts, layer, rr, uu)
        elif uvmode == "strip":
            # u 沿这面的长边（米），v 横带
            ex = np.linalg.norm(pts[1] - pts[0]); ey = np.linalg.norm(pts[3] - pts[0]); t0, t1 = strip_v(strip, True), strip_v(strip, False)
            uv = np.array([[0, t1], [ex, t1], [ex, t0], [0, t0]]) if ex >= ey else np.array([[0, t1], [0, t0], [ey, t0], [ey, t1]])
        elif uvmode == "cell":
            u0, v0, u1, v1 = cell; uv = np.array([[u0, v1], [u1, v1], [u1, v0], [u0, v0]])
        else: uv = np.zeros((4, 2))
        cc = col
        if k in "tu" and topcol is not None: cc = topcol
        if k in "lrb" and sidecol is not None: cc = sidecol
        M.face(pts, uv, layer, cc, ao, n=nn)


def bar(M, a, b, side, w, d, layer=FLAT, col=GREY, strip=None, ends=True):
    """沿任意轴 a→b 的方条（竖框、栏杆、桁架杆）：side = 截面的「宽」方向，w 宽 d 厚；层 14 时 u = 沿杆米数"""
    a = np.asarray(a, float); b = np.asarray(b, float); ax = b - a; L = np.linalg.norm(ax)
    if L < 1e-6: return
    ax /= L; s1 = np.asarray(side, float); s1 = s1 - ax * (s1 @ ax); s1 /= np.linalg.norm(s1); s2 = np.cross(ax, s1)
    cs = [(-1, -1), (1, -1), (1, 1), (-1, 1)]; Q = [s1 * (w / 2) * i + s2 * (d / 2) * j for i, j in cs]
    for k in range(4):
        q0, q1 = Q[k], Q[(k + 1) % 4]; nn = (q0 + q1); nn /= np.linalg.norm(nn)
        pts = [a + q0, a + q1, b + q1, b + q0]
        if layer == TRIM: t0, t1 = strip_v(strip, True), strip_v(strip, False); uv = [[0, t1], [0, t0], [L, t0], [L, t1]]
        else: uv = [[0, 0]] * 4
        M.face(pts, uv, layer, col, 1.0, n=nn)
    if ends:
        for p, sg in ((a, -1), (b, 1)): M.face([p + q for q in Q], [[0, 0]] * 4, layer if layer != TRIM else FLAT, col, 1.0, n=ax * sg)


def prism(M, cx, cz, y0, y1, r, k, layer, col, cell=None, cap=True, capcol=None, rot=0.0):
    """k 边棱柱（水箱、冷却塔、天线底座）"""
    a = [rot + 2 * math.pi * i / k for i in range(k)]; pts = [V(cx + r * math.cos(t), 0, cz + r * math.sin(t)) for t in a]
    for i in range(k):
        p, q = pts[i], pts[(i + 1) % k]; m = (p + q) / 2 - V(cx, 0, cz); n = m / np.linalg.norm(m)
        # p → q 是角度增大方向 = 从外面看往左，所以 u 反着给（不然设备贴图左右镜像）
        if cell is not None: u0, v0, u1, v1 = cell; uv = [[u1, v1], [u0, v1], [u0, v0], [u1, v0]]
        else: uv = tile_uv([p + UP * y0, q + UP * y0, q + UP * y1, p + UP * y1], layer, right_of(n))
        M.face([p + UP * y0, q + UP * y0, q + UP * y1, p + UP * y1], uv, layer, col, 1.0, n=n)
    if cap: M.face([p + UP * y1 for p in pts], [[0, 0]] * k, FLAT, capcol or col, 1.0, n=UP)


def sign_face(M, o, n, w, h, rect, layer=SIGN, col=WHITE):
    """招牌图集里的一格贴成竖直矩形：o = 左下角（从正面看），rect = (x, y, w, h) 像素（4096 制）"""
    x, y, ww, hh = rect[:4]; u0, v0, u1, v1 = (x + .5) / 4096, (y + .5) / 4096, (x + ww - .5) / 4096, (y + hh - .5) / 4096
    if len(rect) > 4 and rect[4] == 2 and layer in (SIGN, SIGN_D): layer = SIGN2 if layer == SIGN else SIGN2_D     # 第二页图集
    if len(rect) > 4 and rect[4] == 3 and layer in (SIGN, SIGN_D): layer = SIGN3 if layer == SIGN else SIGN3_D     # 第三页图集
    quad_v(M, o, n, w, h, layer, [[u0, v1], [u1, v1], [u1, v0], [u0, v0]], col)


# ---------------------------------------------------------------- 招牌格（DESIGN §3）
KINDS = ("wide", "big", "blade", "strip", "sq")


def _formula_cells():
    return {"wide": [[(k % 4) * 1024, (k // 4) * 256, 1024, 256] for k in range(32)],
            "big": [[(k % 4) * 1024, 2048 + (k // 4) * 512, 1024, 512] for k in range(8)],
            "blade": [[k * 256, 3072, 256, 1024] for k in range(8)],
            "strip": [[2048 + (k % 4) * 512, 3072 + (k // 4) * 64, 512, 64] for k in range(32)],
            "sq": [[2048 + (k % 8) * 256, 3584 + (k // 8) * 256, 256, 256] for k in range(16)]}


def atlas_cells(page=1):
    """第 page 页图集（1 = sign_atlas.json / hr_sign，2 = sign_atlas2.json / hr_sign2，3 = sign_atlas3.json / hr_sign3）。第一页没 json 就按格子公式算；
       第二、三页没 json = 没有（返回 None）。第三页版式不同、没有 big 类（缺的类给空表）"""
    p = HERE + {1: "/sign_atlas.json", 2: "/sign_atlas2.json"}.get(page, "/sign_atlas%d.json" % page)
    if os.path.exists(p):
        try:
            j = json.load(open(p, encoding="utf-8")); c = j.get("cells", {})
            if all(k in c for k in KINDS) or (page >= 3 and any(k in c for k in KINDS)):
                return {k: [list(map(int, r)) for r in c.get(k, [])] for k in KINDS}, j.get("names", {})
        except Exception as e: print(p, "读不了：", e)
    if page != 1: return None, {}
    return _formula_cells(), {}


# ---------------------------------------------------------------- 店种 → 店面室内贴图层（第三轮 shop_tex：16 + 第几层）
SHOP_BASE = 16
SHOP_KINDS = {   # 0 咖啡 1 服装 2 便利店 3 药妆 4 餐馆 / 居酒屋 5 数码 / 手机 / 游戏 6 书店 / 文具 / 教室 7 面包 / 甜品
    0: ("cafe", "kissaten", "bubble_tea", "cafe_proj", "tea"),
    1: ("fashion", "sneakers", "cosme", "eyewear", "beauty", "nail", "hair_salon", "barber", "fashion_ad", "sneaker_ad", "cosme_ad", "florist"),
    2: ("konbini", "variety", "ticket", "gold_buy", "pawn", "key_shop", "laundry", "pop_drink", "ticket_buy"),
    3: ("drug", "pharmacy", "drug_board", "clinic", "dentist"),
    4: ("ramen", "izakaya", "yakitori", "sushi", "yakiniku", "soba", "gyudon", "udon", "curry", "gyoza", "burger", "restaurant", "bar", "lantern", "ramen_proj", "gyudon_ad"),
    5: ("mobile", "electronics", "game_center", "camera", "phone_repair", "smartphone", "net_cafe", "manga_cafe", "anime_goods", "hobby", "music", "karaoke"),
    6: ("bookstore", "book", "english_school", "cram_school", "school", "stationery"),
    7: ("crepe", "bakery", "donut", "sweets", "cake"),
}
_SHOP_OF = {n: k for k, v in SHOP_KINDS.items() for n in v}
_KIND_CACHE = {}


def sign_kind(kind, c):
    """招牌格 c（[x, y, w, h(, 页)]）在它那页图集 json 里的店种名（kinds），查不到 = None"""
    if c is None or kind not in KINDS: return None
    page = int(c[4]) if len(c) > 4 else 1
    if page not in _KIND_CACHE:
        p = HERE + ("/sign_atlas.json" if page == 1 else "/sign_atlas%d.json" % page); tab = {}
        try:
            j = json.load(open(p, encoding="utf-8"))
            for k, cells in j.get("cells", {}).items():
                ks = j.get("kinds", {}).get(k, [])
                for i, r in enumerate(cells):
                    if i < len(ks): tab[(k, tuple(int(v) for v in r[:4]))] = ks[i]
        except Exception: pass
        _KIND_CACHE[page] = tab
    return _KIND_CACHE[page].get((kind, tuple(int(v) for v in c[:4])))


def shop_layer(name, seed=0):
    """店种名 → 网格层号 16~23；没名字 / 认不出 = 按 seed 散开（不全是同一种店）"""
    k = _SHOP_OF.get(name) if name else None
    if k is None: k = int(seed * 2654435761 % 4294967296) % 8
    return SHOP_BASE + k


class SignPool:
    """整片路口共用：每格只发一次（不重样）。want = 格号或名字里的一段（sign_atlas*.json 的 names）；
       reserve 里点过名的格子不给随机发；发完了返回 None，调用方改画无字灯条。
       有 sign_atlas2.json 时第二页的格接在第一页后面（同一个格号空间；格子是 [x, y, w, h, 2]，sign_face 换成层 102 / 103）。
       reuse=True 且两页都发完：可以再发一张「只给离得远（≥ REUSE_M 米）的别的楼用过」的格（负责人允许远处的楼重复用）"""
    REUSE_M = 120.0          # 第三轮：重用间距统一 ≥ 120 米

    def __init__(s, reserve=()):
        s.cells, s.names = atlas_cells(1); s.pages = 1
        for pg in (2, 3):        # 第二、三页接在后面（同一个格号空间，格子第 5 个数 = 页号）
            c2, n2 = atlas_cells(pg)
            if c2 is None: continue
            s.pages = pg
            for k in KINDS:
                n1 = len(s.cells[k]); nm = list(s.names.get(k, [])) + [""] * (n1 - len(s.names.get(k, [])))
                s.cells[k] = s.cells[k] + [r[:4] + [pg] for r in c2[k]]; s.names[k] = nm[:n1] + list(n2.get(k, [])) + [""] * (len(c2[k]) - len(n2.get(k, [])))
        s.used = {k: {} for k in s.cells}; s.order = {}; s.res = {k: set() for k in s.cells}; s.miss = []; s.pos = {}; s.extra = {k: {} for k in s.cells}
        for k, v in s.cells.items():
            o = list(range(len(v))); np.random.RandomState(len(k) * 31 + 7).shuffle(o)
            o.sort(key=lambda i: v[i][4] if len(v[i]) > 4 else 1)          # 先发第一页，再发第二、三页
            s.order[k] = o
        for kind, want in reserve:
            if isinstance(want, str) and want.startswith("#"): continue          # 用途偏好不是点名，不预留
            if s.generic(want):
                # 楼层牌「RF」这种全图集只有一格的，也预留（不然随机发的先抢走）
                hit = [i for i, n in enumerate(s.names.get(kind, [])) if n.startswith(want + " ")]
                if len(hit) == 1: s.res[kind].add(hit[0])
                continue
            i = s.find(kind, want)
            if i is not None: s.res[kind].add(i)
        s.log = []

    @staticmethod
    def generic(want): return isinstance(want, str) and len(want) <= 3 and (want.endswith("F") or want in ("B1", "B2"))

    @staticmethod
    def pref_ok(name, want):
        """want = "#袖看板|ロゴ" 这种：格名里含其中一段就算对口（用途偏好，不是点名）"""
        return isinstance(want, str) and want.startswith("#") and any(q and q in (name or "") for q in want[1:].split("|"))

    def find(s, kind, want):
        if isinstance(want, int): return want if want < len(s.cells[kind]) else None
        if isinstance(want, str) and want.startswith("#"):
            # 用途偏好：先挑对口的没用过的格，没有就挑任意没用过的格（点名预留的格不给）
            nm = s.names.get(kind, []); free = [i for i in s.order[kind] if i not in s.used[kind] and i not in s.res[kind]]
            for i in free:
                if i < len(nm) and s.pref_ok(nm[i], want): return i
            return free[0] if free else None
        nm = s.names.get(kind, []); g = s.generic(want)
        for skip_res in ((True, False) if g else (False,)):
            for i, n in enumerate(nm):
                if i in s.used[kind] or (skip_res and i in s.res[kind]): continue
                if (n.startswith(want + " ") if g else want in n): return i
        return None

    def take(s, kind, who=0, want=None, reuse=False):
        s.log.append((kind, want))
        if want is not None:
            i = s.find(kind, want)
            if i is not None and i not in s.used[kind]: s.used[kind][i] = who; return s.cells[kind][i]
            if not reuse: s.miss.append((who, kind, want)); return None
        g = want is not None and s.generic(want)
        if not g:
            for i in s.order[kind]:
                if i not in s.used[kind] and i not in s.res[kind]: s.used[kind][i] = who; return s.cells[kind][i]
        if reuse:
            # 两页都发完：挑一张只被远处别的楼用过的（离得越远越好）；「5F」这种楼层牌只在同楼层号的格里挑
            p = s.pos.get(who)
            if p is None: return None
            best = None; nm = s.names.get(kind, [])
            for i in s.order[kind]:
                if g and not (i < len(nm) and nm[i].startswith(want + " ")): continue
                users = [s.used[kind].get(i)] + s.extra[kind].get(i, [])
                if who in users: continue
                d = min((np.hypot(*(np.asarray(s.pos[u]) - p)) if u in s.pos else 0.0) for u in users)
                if s.pref_ok(nm[i] if i < len(nm) else "", want): d += 1000.0       # 用途对口的格优先（同样够远时）
                if d >= s.REUSE_M and (best is None or d > best[0]): best = (d, i)
            if best is not None: s.extra[kind].setdefault(best[1], []).append(who); return s.cells[kind][best[1]]
        if g: s.miss.append((who, kind, want))
        return None

    def left(s, kind): return len(s.cells[kind]) - len(s.used[kind])
    def report(s): return {k: "%d/%d%s" % (len(s.used[k]), len(s.cells[k]), (" +%d 重用" % sum(len(v) for v in s.extra[k].values())) if s.extra[k] else "") for k in s.cells}
    def table(s): return {k: {s.names.get(k, [str(i)] * 99)[i] if i < len(s.names.get(k, [])) and s.names[k][i] else str(i): w for i, w in sorted(v.items())} for k, v in s.used.items()}


# ---------------------------------------------------------------- 一条墙边
class Seg:
    def __init__(s, a, b, i):
        s.a = np.asarray(a, float); s.b = np.asarray(b, float); s.i = i; d = s.b - s.a; s.L = float(np.hypot(*d)); s.t2 = d / s.L; s.n2 = np.array([-s.t2[1], s.t2[0]])
        s.T = V(s.t2[0], 0, s.t2[1]); s.N = V(s.n2[0], 0, s.n2[1]); s.open = True; s.run = None; s.rs = 0.0; s.p0 = 0.0; s.g = 0.0; s.gmin = 0.0; s.gmax = 0.0; s.gd = 0.0

    def pt(s, x, y, o=0.0): return V(s.a[0], y, s.a[1]) + s.T * x + s.N * o
    def mid(s): return (s.a + s.b) / 2


class Run:
    """连续转角 < 25° 的几条边（弧面算一条）：开间在整条上分（窗不会被转角切开）。
       xs = 开间分界（沿整条的米数，0 … L），可以不等宽（bay_pat 节奏 / bay_mode="seg" 每条边自己分，折面幕墙一面一跨）；
       u(x) = 第几跨 + 跨内比例（贴图格子层用）"""
    def __init__(s, segs): s.segs = segs; s.L = sum(g.L for g in segs); s.nb = 1; s.bw = s.L; s.open = True; s.skin = None; s.xs = np.array([0.0, s.L]); s.uni = True

    def set_bays(s, xs):
        s.xs = np.asarray(xs, float); s.nb = len(s.xs) - 1; s.bw = s.L / s.nb; w = np.diff(s.xs); s.uni = bool(np.ptp(w) < 1e-3)

    def u(s, x):
        """沿整条米数 → 开间坐标（两头可以外插）"""
        x = float(x)
        if s.uni: return x / s.bw
        j = int(np.clip(np.searchsorted(s.xs, x, side="right") - 1, 0, s.nb - 1)); return j + (x - s.xs[j]) / (s.xs[j + 1] - s.xs[j])

    def cuts(s, xa, xb):
        """[xa, xb]（整条米数）按开间分界切开：[(x0, x1, u0, u1)]；等宽时不切"""
        if s.uni: return [(xa, xb, xa / s.bw, xb / s.bw)]
        inner = [x for x in s.xs[1:-1] if xa + 1e-4 < x < xb - 1e-4]; pts = [xa] + inner + [xb]; out = []
        for a, b in zip(pts[:-1], pts[1:]):
            j = int(np.clip(np.searchsorted(s.xs, (a + b) / 2, side="right") - 1, 0, s.nb - 1)); w = s.xs[j + 1] - s.xs[j]
            out.append((a, b, j + (a - s.xs[j]) / w, j + (b - s.xs[j]) / w))
        return out


def bay_split(L, bw, pat=None):
    """长 L 分成约 bw 宽的开间；pat = 相对宽度节奏（左右对称铺开），返回分界"""
    nb = max(1, int(round(L / bw)))
    if not pat: return np.linspace(0, L, nb + 1)
    w = np.array([pat[min(j, nb - 1 - j) % len(pat)] for j in range(nb)], float); w = w / w.sum() * L
    return np.concatenate([[0], np.cumsum(w)])


# ---------------------------------------------------------------- 一栋楼
class Bld:
    def __init__(s, city, b, spec, pool):
        s.city = city; s.b = b; s.S = spec; s.pool = pool; r = city.R[b]; s.base = float(r["base"]); s.top = float(r["top"])
        s.F = Foot(city, b, **spec.get("fp", {})); P = s.F.poly
        for (x, z, rad) in spec.get("fillet", []):
            i = int(np.argmin(np.hypot(P[:, 0] - x, P[:, 1] - z))); P = orient(fillet(P, i, rad, spec.get("fillet_seg", 8)))
        if spec.get("shape"): P = orient(spec["shape"](P))          # 造型：收尖角 / 大倒角 / 弧面（kit.sharp_corner / chamfer / curve_edge）
        s.poly = P; s.d = Mesh(b); s.l = Mesh(b); s.rng = np.random.RandomState(b * 7 + 3); pool.pos[b] = P.mean(0)
        s.ph = spec.get("parapet", 1.1); s.wall = spec.get("wall", (PANEL, WHITE)); s.screens = []; s.notes = []; s.memo = {}; s.D = True
        s.shop_rec = []; s.d.shop_map = s.l.shop_map = s.shop_layer_at          # 店面按店种换室内贴图（16~23）
        s.segs, s.runs = s.make_segs(P)
        s.levels()

    # ---- 边、段、临街判断、地面高
    def split_party(s, P, shut):
        """shut = 按贴墙算的边。邻楼其实只挡住一部分、露出来的一段 ≥ 6 米的长边：在邻楼尽头断开，露的那段单独成一条边、照常出立面。
        原来整条按贴墙算，低模里邻楼顶以下不出墙，露的那段是个洞（114 号楼东面 z 95~104，SCN-11）。返回 (新的一圈, 断点序号)"""
        out, cut = [], set(); n = len(P)
        for i in range(n):
            a, b = P[i], P[(i + 1) % n]; L = float(np.hypot(*(b - a))); out.append(a)
            if L < 9 or i not in shut: continue
            k = int(L * 4); q = a + (b - a) * ((np.arange(k) + .5) / k)[:, None]; n2 = np.array([a[1] - b[1], b[0] - a[0]]) / L; ids = np.array([s.city.bid_at(*(q + n2 * o).T) for o in (1.5, 3.0)]); hit = (ids != 0) & (ids != s.b)
            d = np.diff(np.r_[0, (~hit.any(0)).astype(int), 0]); free = [(p, e) for p, e in zip(np.flatnonzero(d == 1), np.flatnonzero(d == -1)) if (e - p) * L / k >= 3]
            if hit.mean() < .5 or max(((e - p) * L / k for p, e in free), default=0) < 6: continue
            m = k / L      # 断点往邻楼里伸 1 米：邻楼画出来的墙比栅格缩进一点，正好在栅格边上断会留一条缝
            for c in sorted(c for p, e in free for c, inner in ((p - m, p > 0), (e + m, e < k)) if inner): cut.add(len(out)); out.append(a + (b - a) * c / k)
        return np.array(out), cut

    def make_segs(s, P, bw=None, cut=()):
        n = len(P); segs = [Seg(P[i], P[(i + 1) % n], i) for i in range(n)]; per = 0.0
        for g in segs:
            g.p0 = per; per += g.L; k = max(3, int(g.L / 1.0)); w = (np.arange(k) + .5) / k
            q = g.a[None] * (1 - w[:, None]) + g.b[None] * w[:, None]; blocked = 0; gs = []
            g.nb_top = -1e9
            for o in (1.5, 3.0):
                qq = q + g.n2 * o; bb = s.city.bid_at(qq[:, 0], qq[:, 1]); oth = (bb != 0) & (bb != s.b); blocked += np.sum(oth)
                if oth.any(): g.nb_top = max(g.nb_top, float(s.city.R["top"][bb[oth]].max()))
            qq = q + g.n2 * 1.6; gs = s.city.t(qq[:, 0], qq[:, 1])
            g.open = blocked / (2 * k) < .5 and g.L > 1.2; g.g = float(np.median(gs)); g.gmin = float(gs.min()); g.gmax = float(gs.max()); qq = q + g.n2 * 1.0; g.gs = s.city.t(qq[:, 0], qq[:, 1]); g.gd = min(g.gmin, float(g.gs.min()))      # 门槛按离墙 1 米处的地面定：横坡大的地方，1.6 米外和门口能差半米（SCN-11）
        # 分段：转角 > 25° 断开
        brk = [i for i in range(n) if i in cut or segs[i - 1].t2 @ segs[i].t2 < math.cos(math.radians(25))]
        runs = []
        if not brk: runs = [Run(segs)]
        else:
            for j, i0 in enumerate(brk):
                i1 = brk[(j + 1) % len(brk)]; idx = list(range(i0, i1 if i1 > i0 else i1 + n)); runs.append(Run([segs[k % n] for k in idx]))
        bw = bw or s.S.get("bay", 3.2); pat = s.S.get("bay_pat"); mode = s.S.get("bay_mode", "run")
        for R in runs:
            acc = 0.0; R.open = sum(g.L for g in R.segs if g.open) > .5 * R.L
            for g in R.segs: g.run = R; g.rs = acc; acc += g.L; g.open = R.open
            if mode == "seg":       # 每条边自己分（折面 / 弧面幕墙：一面 = 一跨或几跨，窗不跨折线）
                xs = [0.0]
                for g in R.segs: xs += list(g.rs + bay_split(g.L, bw, pat)[1:])
                R.set_bays(xs)
            else: R.set_bays(bay_split(R.L, bw, pat))
        if not cut:
            Q, cut = s.split_party(P, {g.i for g in segs if not g.open})
            if cut: s.poly = Q; return s.make_segs(Q, bw, cut)
        return segs, runs

    def levels(s):
        S = s.S; op = [g for g in s.segs if g.open] or s.segs
        s.G0 = min(g.gmin for g in op); gmax = max(g.gmax for g in op)
        gf = S.get("gf", 4.5); y1 = max(s.G0 + gf, gmax + 3.4)
        fh = S.get("fh", 3.8); roof = s.top
        if roof - y1 < 2.2: s.fh = roof - s.G0; s.lv = [s.G0, roof]; s.nf = 1; return      # 平房（小亭子）
        n = max(1, int(round((roof - y1) / fh)))
        if S.get("floors"): n = S["floors"]
        s.fh = (roof - y1) / n; s.lv = [s.G0, y1] + [y1 + s.fh * (k + 1) for k in range(n)]; s.lv[-1] = roof; s.nf = len(s.lv) - 1

    # ---- 皮肤：第 k 层、这条边用什么
    def skin(s, g, k):
        S = s.S
        if not g.open and (k == 0 or s.lv[k] < g.nb_top + .3): return "blank"
        f = S.get("skin_fn")
        if f is not None:
            r = f(s, g, k)
            if r is not None: return r
        if k == 0: return S.get("ground", "shop")
        return S.get("skin", "cw")

    # ---- 墙面小工具
    def tq(s, M, g, x0, x1, y0, y1, o, layer, col=None, ao=(1, 1, 1, 1), n=None):
        """贴图层（0~5、11、12）矩形，u 用周长米数"""
        col = col or WHITE; sp = SPAN.get(layer, 3.0); u0, u1 = (g.p0 + x0) / sp, (g.p0 + x1) / sp; v0, v1 = y0 / sp, y1 / sp
        if V_IMG: v0, v1 = -v0, -v1
        M.face([g.pt(x0, y0, o), g.pt(x1, y0, o), g.pt(x1, y1, o), g.pt(x0, y1, o)], [[u0, v0], [u1, v0], [u1, v1], [u0, v1]], layer, col, ao, n=g.N if n is None else n)

    def cq(s, M, g, x0, x1, y0, y1, o, layer, k, f0=0.0, f1=1.0, col=None, ao=(1, 1, 1, 1), bw=None, n=None):
        """开间层（6~10、15）矩形：u = 第几跨，v = 第 k 层 + 层内比例"""
        col = col or WHITE; v0, v1 = cell_v(k, f0), cell_v(k, f1)
        if bw: parts = [(x0, x1, (g.rs + x0) / bw, (g.rs + x1) / bw)]
        else: parts = [(a - g.rs, b - g.rs, ua, ub) for a, b, ua, ub in g.run.cuts(g.rs + x0, g.rs + x1)]
        for xa, xb, u0, u1 in parts:
            M.face([g.pt(xa, y0, o), g.pt(xb, y0, o), g.pt(xb, y1, o), g.pt(xa, y1, o)], [[u0, v0], [u1, v0], [u1, v1], [u0, v1]], layer, col, ao, n=g.N if n is None else n)

    def mq(s, M, g, y0, y1, o0, layer, col, uvmode="tile", k=0, f0=0.0, f1=1.0, ao=(1, 1, 1, 1), inward=False):
        """整条边（两端斜接到 o0 偏移的多边形上）的竖直面"""
        Po = s.off(o0); a, b = Po[g.i], Po[(g.i + 1) % len(Po)]; xa = (a - g.a) @ g.t2; xb = (b - g.a) @ g.t2
        pts = [V(a[0], y0, a[1]), V(b[0], y0, b[1]), V(b[0], y1, b[1]), V(a[0], y1, a[1])]
        if uvmode == "tile":
            sp = SPAN.get(layer, 3.0); u0, u1 = (g.p0 + xa) / sp, (g.p0 + xb) / sp; v0, v1 = (-y0 / sp, -y1 / sp) if V_IMG else (y0 / sp, y1 / sp)
        elif uvmode == "cell":
            v0, v1 = cell_v(k, f0), cell_v(k, f1); A2, B2 = np.array([a[0], a[1]]), np.array([b[0], b[1]])
            for x0, x1, u0, u1 in g.run.cuts(g.rs + xa, g.rs + xb):
                ta, tb = (x0 - g.rs - xa) / (xb - xa), (x1 - g.rs - xa) / (xb - xa); p0 = A2 + (B2 - A2) * ta; p1 = A2 + (B2 - A2) * tb
                M.face([V(p0[0], y0, p0[1]), V(p1[0], y0, p1[1]), V(p1[0], y1, p1[1]), V(p0[0], y1, p0[1])], [[u0, v0], [u1, v0], [u1, v1], [u0, v1]], layer, col, ao, n=-g.N if inward else g.N)
            return
        elif uvmode == "strip": u0, u1 = g.p0 + xa, g.p0 + xb; v0, v1 = strip_v(k, False), strip_v(k, True)
        else: u0 = u1 = v0 = v1 = 0
        M.face(pts, [[u0, v0], [u1, v0], [u1, v1], [u0, v1]], layer, col, ao, n=-g.N if inward else g.N)

    def hq(s, M, g, y, oa, ob, layer, col, up=True, strip=None, ao=(1, 1, 1, 1)):
        """整条边上的水平面（斜接）：oa 外沿偏移、ob 内沿偏移（oa > ob）。up = 朝上（顶面）否则朝下（底面）"""
        A, B = s.off(oa), s.off(ob); i, j = g.i, (g.i + 1) % len(A)
        pts = [V(A[i][0], y, A[i][1]), V(A[j][0], y, A[j][1]), V(B[j][0], y, B[j][1]), V(B[i][0], y, B[i][1])]
        if strip is not None: t0, t1 = strip_v(strip, True), strip_v(strip, False); uv = [[g.p0, t1], [g.p0 + g.L, t1], [g.p0 + g.L, t0], [g.p0, t0]]
        else: uv = [[p[0] / 3, p[2] / 3] for p in pts]
        M.face(pts, uv, layer, col, ao, n=UP if up else -UP)

    _offc = None
    def off(s, o):
        if s._offc is None: s._offc = {}
        k = round(o, 4)
        if k not in s._offc: s._offc[k] = offset(s.poly, o)
        return s._offc[k]

    def band(s, M, g, y0, y1, out, inn=0.0, strip=T_SLAB, col=WHITE, bottom=True, layer=TRIM):
        """楼板挑檐 / 水平线条：外沿 out 米，正面 + 顶 + 底，斜接，绕整条边"""
        if layer == TRIM: s.mq(M, g, y0, y1, out, TRIM, col, "strip", k=strip)
        else: s.mq(M, g, y0, y1, out, layer, col)
        s.hq(M, g, y1, out, inn, TRIM if layer == TRIM else layer, col, True, strip if layer == TRIM else None)
        if bottom: s.hq(M, g, y0, out, inn, TRIM if layer == TRIM else layer, tuple(np.array(col) * .8), False, strip if layer == TRIM else None, ao=(.8, .8, .8, .8))

    # ================================================================ 整栋
    def build(s):
        S = s.S
        if S.get("pre"): S["pre"](s)
        for D, M in ((True, s.d), (False, s.l)):
            s.D = D
            if S.get("custom"): S["custom"](s, M, D)
            else:
                s.facades(M, D)
                s.parapet(M, D)
                s.roof(M, D)
            for f in S.get("extra", []): f(s, M, D)
        return s

    def set_poly(s, P, keep_open=False):
        """换一圈墙（退台用）：重算边、段、偏移缓存"""
        old = {g.i: g.open for g in s.segs}; s.poly = P; s._offc = {}; s.segs, s.runs = s.make_segs(P)
        if keep_open:
            for g in s.segs: g.open = True
            for R in s.runs: R.open = True

    def gnd(s, g, x0, x1, hi=False):
        """这一段墙外人行道的最低处（店面从这里起）；hi = 最高处（店面地坪跟着它）"""
        k = len(g.gs); i0 = int(np.clip(np.floor(x0 / g.L * k), 0, k - 1)); i1 = int(np.clip(np.ceil(x1 / g.L * k), i0 + 1, k)); return float(g.gs[i0:i1].max() if hi else g.gs[i0:i1].min())

    def sills(s, g, a0, a1):
        """一跨店面的地坪沿坡分 1~3 级：[(左, 右, 墙外最低, 地坪)]。地坪跟每级外面人行道的最高处走：按最低处定，坡上那头的玻璃会埋进人行道（SCN-11）"""
        lo, hi = s.gnd(g, a0, a1), s.gnd(g, a0, a1, True); n = int(np.clip(math.ceil((hi - lo) / .25 - .05), 1, min(3, max(1, int((a1 - a0) / 1.1))))); xs = np.linspace(a0, a1, n + 1); out = []
        for u, v in zip(xs[:-1], xs[1:]): l = s.gnd(g, u, v); out.append((float(u), float(v), l, max(l + .12, s.gnd(g, u, v, True) - .03)))
        return out

    def facades(s, M, D, k0=0, k1=None, ytop=None):
        S = s.S; top = s.top if ytop is None else ytop; k1 = s.nf if k1 is None else k1
        for g in s.segs:
            if not g.open:
                # 贴着邻楼的墙：邻楼顶以下实墙；高出邻楼的那几层照常画立面（不然高楼侧面一整片素混凝土）
                lay, col = S.get("party", (CONC, PARTY))
                kv = next((k for k in range(max(1, k0), k1) if s.lv[k] >= g.nb_top + .3), k1)
                yc = top + s.ph if kv >= k1 else s.lv[kv]
                s.tq(M, g, 0, g.L, s.base if k0 == 0 else s.lv[k0], yc, 0, lay, col)
                g.wall_top = top + s.ph if kv >= k1 or not S.get("party_skin", True) else 0.0     # 这面实墙已经砌到女儿墙顶：parapet() 不再画同一张外皮（两张完全重合会闪，SCN-11）
                if kv < k1 and S.get("party_skin", True):
                    for k in range(kv, k1):
                        sk = s.skin(g, k); fn = getattr(s, "sk_" + sk.split(":")[0]); fn(M, g, k, s.lv[k], s.lv[k + 1], D, sk)
                elif kv < k1: s.tq(M, g, 0, g.L, yc, top + s.ph, 0, lay, col)
                continue
            if k0 == 0:
                # 墙脚只砌到首层皮肤起画的地方：店面从 gd − .05 起、落地玻璃自己带踢脚；再高就和店面台阶 / 墙垛同一张面互相闪（SCN-11）
                gk = s.skin(g, 0).split(":")[0]; yp = g.gd - .05 if gk == "shop" else s.base if gk == "glaz" else s.lv[0]
                if yp > s.base + .01: s.tq(M, g, 0, g.L, s.base, yp, 0, S.get("plinth", (STONE,))[0], (.75, .74, .72))
            for k in range(k0, k1):
                sk = s.skin(g, k); fn = getattr(s, "sk_" + sk.split(":")[0])
                fn(M, g, k, s.lv[k], s.lv[k + 1], D, sk)
        if D: s.lines(M, k0, k1)

    def ao_split(s, M, g, x0, x1, yb, yt, o, layer, col, h=1.5, lo=.78):
        """贴地的墙：底下 h 米压暗（烘 AO）"""
        if yt - yb <= h + .05: s.tq(M, g, x0, x1, yb, yt, o, layer, col, ao=(lo, lo, 1, 1)); return
        s.tq(M, g, x0, x1, yb, yb + h, o, layer, col, ao=(lo, lo, 1, 1)); s.tq(M, g, x0, x1, yb + h, yt, o, layer, col)

    # ---- 首层店面
    def sk_shop(s, M, g, k, y0, y1, D, sk):
        S = s.S; sh = S.get("shop", {}); fasc = sh.get("fascia", 1.1); yg = y1 - fasc; dep = sh.get("depth", .6)
        nb = s.shop_nb(g); bw = g.L / nb; wl, wc = sh.get("pier", s.wall)
        fl, fc = sh.get("fascia_mat", (FLAT, sh.get("fascia_col", FASCIA)))
        if fl == FLAT: s.tq(M, g, 0, g.L, yg, y1, 0, FLAT, fc)
        else: s.tq(M, g, 0, g.L, yg, y1, 0, fl, fc)
        for j in range(nb):
            rng = s.rnd(1, g.i, j); rr = rng.rand(4)
            x0, x1 = j * bw, (j + 1) * bw; gb = s.gnd(g, x0, x1); yb = max(g.gd - .05, gb - .35); a0, a1 = x0 + .28, x1 - .28; Q = s.sills(g, a0, a1) if bw >= 1.6 else [(a0, a1, gb, gb + .12)]; gl, gh = min(q[3] for q in Q), max(q[3] for q in Q)
            if bw < 1.6 or yg - gh < 1.9:   # 太窄、坡太陡门不够高：一块墙
                s.ao_split(M, g, x0, x1, yb, yg, 0, wl, wc); continue
            s.shop_pre(g, j, (x0 + x1) / 2, (gb + yg) / 2)          # 先定店招（店种）→ 这一跨的店面室内贴图层
            if D:
                s.ao_split(M, g, x0, a0, yb, yg, 0, wl, wc); s.ao_split(M, g, a1, x1, yb, yg, 0, wl, wc)
                # 门洞四周：侧壁、顶、台阶
                for xa, nn, yf in ((a0, g.T, Q[0][3]), (a1, -g.T, Q[-1][3])):
                    p0, p1 = g.pt(xa, yf, 0), g.pt(xa, yf, -dep)
                    M.face([p0, p1, p1 + UP * (yg - yf), p0 + UP * (yg - yf)], [[0, 0]] * 4, wl if wl == FLAT else FLAT, tuple(np.array(wc) * .82), (1, .7, .7, 1), n=nn)
                M.face([g.pt(a0, yg, 0), g.pt(a1, yg, 0), g.pt(a1, yg, -dep), g.pt(a0, yg, -dep)], [[0, 0]] * 4, FLAT, (.30, .30, .32), (.9, .9, .6, .6), n=-UP)
                for i, (u, v, l, y) in enumerate(Q):
                    t0, t1 = strip_v(T_STEP, False), strip_v(T_STEP, True); f0, f1 = cell_v(0, (y - gl) / (yg - gl)), cell_v(0, 1); w = v - u
                    M.face([g.pt(u, y, 0), g.pt(v, y, 0), g.pt(v, y, -dep), g.pt(u, y, -dep)], [[0, t0], [w, t0], [w, t1], [0, t1]], TRIM, WHITE, (1, 1, .8, .8), n=UP)
                    M.face([g.pt(u, l - .05, 0), g.pt(v, l - .05, 0), g.pt(v, y, 0), g.pt(u, y, 0)], [[0, t0], [w, t0], [w, t1], [0, t1]], TRIM, (.85, .85, .85), (.8, .8, 1, 1), n=g.N)
                    # 玻璃（退进去）：几级地坪共用一张画，高的那级只裁掉脚下
                    M.face([g.pt(u, y, -dep), g.pt(v, y, -dep), g.pt(v, yg, -dep), g.pt(u, yg, -dep)], [[(u - a0) / (a1 - a0), f0], [(v - a0) / (a1 - a0), f0], [(v - a0) / (a1 - a0), f1], [(u - a0) / (a1 - a0), f1]], SHOP, sh.get("glass_col", WHITE), (.85, .85, .9, .9), n=g.N)
                    if i and abs(y - Q[i - 1][3]) > .004:      # 两级之间的踏面侧边
                        y0_, y1_ = sorted((y, Q[i - 1][3])); M.face([g.pt(u, y0_, 0), g.pt(u, y0_, -dep), g.pt(u, y1_, -dep), g.pt(u, y1_, 0)], [[0, t0], [dep, t0], [dep, t1], [0, t1]], TRIM, (.85, .85, .85), (.8, .8, 1, 1), n=-g.T if y > Q[i - 1][3] else g.T)
                # 门框（黑 / 金）
                fs = sh.get("frame", T_ALU); o = -dep + .05; c2 = (a0 + a1) / 2
                for xa, yf in ((a0 + .04, Q[0][3]), (a1 - .04, Q[-1][3])): bar(M, g.pt(xa, yf, o), g.pt(xa, yg, o), g.T, .08, .08, TRIM, WHITE, fs)
                bar(M, g.pt(a0, yg - .04, o), g.pt(a1, yg - .04, o), UP, .08, .08, TRIM, WHITE, fs, ends=False)
                for xa, yf in ([(q[0], min(q[3], p[3])) for p, q in zip(Q[:-1], Q[1:])] or ([(c2, gl)] if a1 - a0 > 2.4 else [])): bar(M, g.pt(xa, yf, o), g.pt(xa, yg - .08, o), g.T, .06, .06, TRIM, WHITE, fs, ends=False)
                if a1 - a0 > 2.4 and yg - gh > 2.9: bar(M, g.pt(a0, gh + 2.3, o), g.pt(a1, gh + 2.3, o), UP, .06, .06, TRIM, WHITE, fs, ends=False)
                # 雨棚
                if rr[0] < sh.get("canopy", .35):
                    box(M, g.pt(c2, yg - .22, 0), g.N, a1 - a0 + .3, .12, sh.get("canopy_d", 1.2), TRIM, WHITE, "flrtu", "strip", strip=T_CANOPY)
            else:
                for i, (u, v, l, y) in enumerate(Q):
                    u, v = u if i else x0, v if i < len(Q) - 1 else x1; f0, f1 = cell_v(0, (y - gl) / (yg - gl)), cell_v(0, 1); w0, w1 = (u - x0) / bw, (v - x0) / bw
                    s.tq(M, g, u, v, yb, y, 0, STONE, (.7, .7, .7))
                    M.face([g.pt(u, y, 0), g.pt(v, y, 0), g.pt(v, yg, 0), g.pt(u, yg, 0)], [[w0, f0], [w1, f0], [w1, f1], [w0, f1]], SHOP, sh.get("glass_col", WHITE), (.85, .85, .9, .9), n=g.N)
            # 店招
            s.shop_sign(M, g, (x0 + x1) / 2, bw, yg, fasc, D, rr, j)
            if rr[2] < sh.get("decal", .25) and bw > 2.6:
                c = s.take(("decal", g.i, j), "sq")
                if c is not None: sign_face(M, g.pt(x0 + .55, Q[0][3] + .88, -dep + .032 if D else .032), g.N, .7, .7, c, SIGN_D)

    def shop_nb(s, g):
        """店面开间数：开间不超过 shop.bay（再大也不超 4.5 米，店面贴图按 4 米画，宽了就横向拉伸）"""
        mx = min(s.S.get("shop", {}).get("bay", 4.4), 4.5); return max(1, int(math.ceil(g.L / mx - .15)))

    def sk_glaz(s, M, g, k, y0, y1, D, sk):
        """通高落地玻璃（咖啡店 / 旗舰店 1~2 层）："glaz" 这一层是店面玻璃（层 10，第 k 层格），层间不画楼板线，
           底下 0.3 米石材踢脚，D 档加横档和顶上一条细门头框。开间跟着本段（折面一面一跨）"""
        S = s.S; gb = g.gmin if k == 0 else y0; ya = gb + .3 if k == 0 else y0
        gc = S.get("shop", {}).get("glass_col", WHITE) if k == 0 else S.get("glass_col", WHITE); Q = [(0, g.L, ya)]
        if k == 0:
            if g.gmax - gb > .25:      # 坡上的落地玻璃：踢脚一跨一级，跟着人行道升（不然坡上那头的玻璃埋进地里，SCN-11）
                xs = [0.0] + [float(x) - g.rs for x in g.run.xs[1:-1] if .3 < x - g.rs < g.L - .3] + [g.L]
                Q = [(u, v, max(s.gnd(g, u, v) + .3, s.gnd(g, u, v, True) + .05)) for u, v in zip(xs[:-1], xs[1:])]
            for u, v, y in Q: s.tq(M, g, u, v, s.base if s.base < gb - .05 else gb - .05, y, 0, STONE, (.72, .71, .69), ao=(.7, .7, 1, 1))
        for u, v, y in Q: s.cq(M, g, u, v, y, y1, 0, SHOP if k == 0 else CW, k, 0.0 if k else .06 + .94 * (y - ya) / (y1 - ya), 1.0, gc, ao=(.9, .9, 1, 1) if k == 0 else 1.0)
        if D:
            fs = S.get("shop", {}).get("frame", T_DOOR)
            bar(M, g.pt(0, y0 + (y1 - y0) * (.0 if k else 1.0) + (.0 if k else -.04), .05), g.pt(g.L, y0 + (y1 - y0) * (.0 if k else 1.0) + (.0 if k else -.04), .05), UP, .07, .08, TRIM, WHITE, fs, ends=False)

    def shop_sign(s, M, g, xc, bw, yg, fasc, D, rng, j):
        """门头招牌：每个开间一块（wide 横招牌 / strip 灯箱条 / 无字霓虹条），D 先挑格子，l 照抄"""
        it = s.shop_plan().get((g.i, j))
        kind, want = it if it else ("neon", None)
        if (g.i, j) in getattr(s, "_span", ()): return          # 同一家店占了好几跨：招牌挂在这家的主跨上，这一跨只留门头板
        c = s.take(("shop", g.i, j), kind, want) if kind != "neon" else None
        if c is None and kind in ("wide", "strip") and s.D:
            # 第三轮：这一类发完（且附近 120 米内都用过）→ 换另一类再要一次（记在同一个 key 下，远景档 / lean_l 照抄）；再没有 → 方牌
            c = s.pool.take("strip" if kind == "wide" else "wide", s.b, None, True)
            if c is not None: s.memo[("shop", g.i, j)] = c
            else:
                q = s.take(("shop_q", g.i, j), "sq", "#袖看板|ロゴ|袖")
                if q is not None: kind = "sq"; c = q
        elif c is None and not s.D and s.memo.get(("shop_q", g.i, j)) is not None: kind = "sq"; c = s.memo[("shop_q", g.i, j)]
        if c is None: kind = "neon"
        elif kind != "sq": kind = "wide" if c[2] / max(c[3], 1) < 6 else "strip"
        if kind == "sq":
            if not D: return        # 方牌只进精细档
            h = min(fasc - .12, bw - .6); dd = .14
            box(M, g.pt(xc, yg + (fasc - h) / 2, 0), g.N, h + .08, h + .08, dd, FLAT, (.12, .12, .14), "lrtu")
            sign_face(M, g.pt(xc - h / 2, yg + (fasc - h) / 2 + .04, dd + .004), g.N, h, h, c, SIGN)
            col = [(1, .55, .25), (.35, .85, 1), (1, .35, .6), (.95, .9, .6)][int(rng[3] * 4) % 4]
            for q0, q1 in ((xc - bw / 2 + .4, xc - h / 2 - .15), (xc + h / 2 + .15, xc + bw / 2 - .4)):
                if q1 - q0 > .3: bar(M, g.pt(q0, yg + .12, .06), g.pt(q1, yg + .12, .06), UP, .05, .05, GLOW, col)
            return
        if kind == "wide":
            h = min(fasc - .14, (bw - .5) / 4); w = h * 4; dd = .24 if D else .12
            if D: box(M, g.pt(xc, yg + (fasc - h) / 2, 0), g.N, w + .08, h + .08, dd, FLAT, (.12, .12, .14), "lrtu")
            sign_face(M, g.pt(xc - w / 2, yg + (fasc - h) / 2 + .04, dd + .004), g.N, w, h, c, SIGN)
        elif kind == "strip":
            w = min(bw - .7, 5.2); h = w / 8; dd = .16 if D else .1
            if D: box(M, g.pt(xc, yg + (fasc - h) / 2, 0), g.N, w + .06, h + .06, dd, FLAT, (.85, .85, .85), "lrtu")
            sign_face(M, g.pt(xc - w / 2, yg + (fasc - h) / 2 + .03, dd + .004), g.N, w, h, c, SIGN)
        elif D:
            col = [(1, .55, .25), (.35, .85, 1), (1, .35, .6), (.95, .9, .6)][int(rng[3] * 4) % 4]
            bar(M, g.pt(xc - bw / 2 + .4, yg + .12, .06), g.pt(xc + bw / 2 - .4, yg + .12, .06), UP, .05, .05, GLOW, col)

    def shop_plan(s):
        """首层店招排位：朝路口、离路口近的开间先拿 spec.shop.names 里点名的招牌（("wide", "名字片段") / ("strip", "1F") …）"""
        if getattr(s, "_plan", None) is not None: return s._plan
        sh = s.S.get("shop", {}); q = list(sh.get("names", [])); bays = []
        # 第三轮：一家店可以占 1~3 跨（spec.shop.span 给跨数循环；默认按楼型：大商业 / 转角楼的店宽、临街小楼的店窄），
        # 招牌只挂在这家的主跨（2 跨 = 第一跨，3 跨 = 中间那跨），其余跨记进 s._span（只留门头板，不再是无字霓虹条；不进 _plan，shop_pre 照旧）
        typ = s.S.get("type", "B")
        pat = sh.get("span", {"A": [2, 3, 2], "D": [2, 1, 2], "B": [1, 2, 1], "C": [2, 3], "E": [2, 3], "R": [1, 2]}.get(typ, [1]))
        span = {}; n = 0
        for g in s.segs:
            if not g.open or s.skin(g, 0) != "shop": continue
            nb = s.shop_nb(g); bw = g.L / nb
            if bw < 2.4: continue
            j0 = 0
            while j0 < nb:
                k = min(pat[n % len(pat)], nb - j0); n += 1; lead = j0 + (1 if k == 3 else 0)
                p = g.a + g.t2 * (lead + .5) * bw; d = np.asarray(s.S.get("focus", (-5.0, -2.0))) - p; dist = np.hypot(*d)
                bays.append((-(g.n2 @ d / dist) * 40 + dist, g.i, lead)); span[(g.i, lead)] = [j for j in range(j0, j0 + k) if j != lead]
                j0 += k
        bays.sort(); s._plan = {}; s._span = set()
        # 第三轮：商业楼（A / B / D，点过名的）点名用完后剩下的店也挂店招（横招牌 / 灯箱条交替，不点名），
        # 不再一排无字霓虹条；spec.shop.fill = False 关掉（小亭子、GIGADEN 这种整面一家的）
        fill = sh.get("fill", bool(q) and typ in ("A", "B", "D"))
        for n, (_, i, j) in enumerate(bays):
            if q: s._plan[(i, j)] = q.pop(0)
            elif fill: s._plan[(i, j)] = ("wide", None) if n % 3 != 1 else ("strip", None)
            else: continue
            s._span.update((i, jj) for jj in span[(i, j)])
        return s._plan

    # ---- 上层皮肤
    def sk_cw(s, M, g, k, y0, y1, D, sk):
        s.cq(M, g, 0, g.L, y0, y1, 0, CW, k, col=s.S.get("glass_col", WHITE))

    def sk_rib(s, M, g, k, y0, y1, D, sk):
        S = s.S; H = y1 - y0; a, b = S.get("rib_f", (.30, .84)); wl, wc = S.get("rib_wall", s.wall)
        if not D: s.cq(M, g, 0, g.L, y0, y1, 0, RIB, k, col=S.get("glass_col", WHITE)); return
        dep = .25
        s.mq(M, g, y0, y0 + a * H, 0, wl, wc); s.mq(M, g, y0 + b * H, y1, 0, wl, wc, ao=(.9, .9, 1, 1))
        s.hq(M, g, y0 + a * H, 0, -dep, FLAT, tuple(np.array(wc) * .95), True)
        s.hq(M, g, y0 + b * H, 0, -dep, FLAT, tuple(np.array(wc) * .6), False, ao=(.8, .8, .7, .7))
        s.mq(M, g, y0 + a * H, y0 + b * H, -dep, RIB, S.get("glass_col", WHITE), "cell", k, a, b, ao=(.85, .85, .8, .8))

    def sk_punch(s, M, g, k, y0, y1, D, sk, layer=PUNCH, fx=(.2, .8), fy=(.27, .86), dep=.24):
        S = s.S; H = y1 - y0; wl, wc = S.get("punch_wall", s.wall); R = g.run
        if not D or len(R.segs) > 1 or R.bw < 1.5:
            if layer == PUNCH: s.cq(M, g, 0, g.L, y0, y1, 0, PUNCH, k)
            else: s.tq(M, g, 0, g.L, y0, y1, 0, wl, wc)
            return
        ya, yb = y0 + fy[0] * H, y0 + fy[1] * H
        s.tq(M, g, 0, g.L, y0, ya, 0, wl, wc); s.tq(M, g, 0, g.L, yb, y1, 0, wl, wc, ao=(.92, .92, 1, 1))
        W_ = np.diff(R.xs); xs = [R.xs[j] + fx[0] * W_[j] for j in range(R.nb)]; xe = [R.xs[j] + fx[1] * W_[j] for j in range(R.nb)]
        prev = 0.0
        for j in range(R.nb):
            s.tq(M, g, prev, xs[j], ya, yb, 0, wl, wc); prev = xe[j]
            a0, a1 = xs[j], xe[j]; rc = tuple(np.array(wc) * .8)
            for xa, nn in ((a0, g.T), (a1, -g.T)):
                p0, p1 = g.pt(xa, ya, 0), g.pt(xa, ya, -dep); M.face([p0, p1, p1 + UP * (yb - ya), p0 + UP * (yb - ya)], [[0, 0]] * 4, FLAT, rc, (1, .72, .72, 1), n=nn)
            M.face([g.pt(a0, yb, 0), g.pt(a1, yb, 0), g.pt(a1, yb, -dep), g.pt(a0, yb, -dep)], [[0, 0]] * 4, FLAT, tuple(np.array(wc) * .55), (1, 1, .7, .7), n=-UP)
            M.face([g.pt(a0, ya, 0), g.pt(a1, ya, 0), g.pt(a1, ya, -dep), g.pt(a0, ya, -dep)], [[0, 0]] * 4, FLAT, tuple(np.array(wc) * .97), (1, 1, .8, .8), n=UP)
            gc = S.get("glass_col", WHITE)
            if layer == PUNCH: s.cq(M, g, a0, a1, ya, yb, -dep, PUNCH, k, fy[0], fy[1], gc, ao=(.85, .85, .8, .8))
            else: s.cq(M, g, a0, a1, ya, yb, -dep, layer, k, fy[0], fy[1], gc, ao=(.85, .85, .8, .8))
            if S.get("sills", True): bar(M, g.pt(a0 - .06, ya - .04, .045), g.pt(a1 + .06, ya - .04, .045), UP, .08, .09, TRIM, WHITE, T_STEP)     # 窗台条贴墙外（原来伸进洞口 2 厘米，和窗洞底面同高）
        s.tq(M, g, prev, g.L, ya, yb, 0, wl, wc)

    def sk_slit(s, M, g, k, y0, y1, D, sk):
        """石材墙 + 竖向细长窗（百货楼）"""
        s.sk_punch(M, g, k, y0, y1, D, sk, layer=CW, fx=(.36, .64), fy=(.06, .97), dep=.3)

    def sk_res(s, M, g, k, y0, y1, D, sk):
        S = s.S; s.cq(M, g, 0, g.L, y0, y1, 0, RES, k)
        if not D or k < 1 or len(g.run.segs) > 1 or g.L < 3: return
        dp = S.get("balc", 1.0); x0, x1 = .25, g.L - .25; rng = np.random.RandomState(s.b * 13 + g.i * 31 + k)
        q = s.band_at(g, k); bo = q[2] if q else 0.0        # 阳台板从楼板线外沿接出去（SCN-11：原来从墙面起，两张底面只差 2 厘米）
        box(M, g.pt((x0 + x1) / 2, y0 - .02, bo), g.N, x1 - x0, .18, dp - bo, CONC, (.86, .86, .85), "flrtu", ao=1.0)
        rh = 1.1; yr = y0 + .16; R = g.run
        # 栏杆两面：正面 + 背面（从楼里往外看也有）
        for o, nn in ((dp - .04, g.N), (dp - .06, -g.N)):
            pts = [g.pt(x0, yr, o), g.pt(x1, yr, o), g.pt(x1, yr + rh, o), g.pt(x0, yr + rh, o)]; u0, u1 = R.u(g.rs + x0), R.u(g.rs + x1)
            M.face(pts, [[u0, cell_v(k, 0)], [u1, cell_v(k, 0)], [u1, cell_v(k, 1)], [u0, cell_v(k, 1)]], RAIL, WHITE, 1.0, n=nn)
        for xa in (x0 + .03, x1 - .03):
            for sg in (1, -1):
                p0, p1 = g.pt(xa, yr, 0), g.pt(xa, yr, dp - .05); M.face([p0, p1, p1 + UP * rh, p0 + UP * rh], [[0, cell_v(k, 0)], [dp / R.bw, cell_v(k, 0)], [dp / R.bw, cell_v(k, 1)], [0, cell_v(k, 1)]], RAIL, WHITE, 1.0, n=g.T * sg)
        # 隔板（每两跨）+ 空调外机
        for j in range(1, R.nb):
            if j % 2 == 0:
                xa = R.xs[j]
                for sg in (1, -1): p0, p1 = g.pt(xa, yr, .02), g.pt(xa, yr, dp - .1); M.face([p0, p1, p1 + UP * (y1 - y0 - .3), p0 + UP * (y1 - y0 - .3)], [[0, strip_v(T_CANOPY, False)], [dp, strip_v(T_CANOPY, False)], [dp, strip_v(T_CANOPY, True)], [0, strip_v(T_CANOPY, True)]], TRIM, WHITE, 1.0, n=g.T * sg)
        for j in range(R.nb):
            if rng.rand() < S.get("ac", .45): s.ac(M, g.pt(R.xs[j] + (.3 + .4 * rng.rand()) * (R.xs[j + 1] - R.xs[j]), yr, max(.05, bo + .03)), g.N)

    def ac(s, M, p, n, sc=1.0):
        """空调外机 0.8 × 0.6 × 0.3：正面风扇格栅（13 层左上格），其余浅灰"""
        box(M, p, n, .8 * sc, .6 * sc, .3 * sc, MECH, (.92, .92, .9), "f", "cell", cell=M_AC)
        box(M, p, n, .8 * sc, .6 * sc, .3 * sc, FLAT, (.82, .82, .8), "lrt", ao=1.0)

    def sk_shopup(s, M, g, k, y0, y1, D, sk):
        """二层也是通透店面（咖啡店 / 服装店）：店面玻璃层，开间 4.4 米左右"""
        nb = max(1, int(math.ceil(g.L / 4.5 - .15))); bw = g.L / nb
        for j in range(nb):
            M.face([g.pt(j * bw, y0, 0), g.pt((j + 1) * bw, y0, 0), g.pt((j + 1) * bw, y1, 0), g.pt(j * bw, y1, 0)], [[0, cell_v(k, 0)], [1, cell_v(k, 0)], [1, cell_v(k, 1)], [0, cell_v(k, 1)]], SHOP, s.S.get("glass_col", WHITE), 1.0, n=g.N)
            if D and j > 0: bar(M, g.pt(j * bw, y0, .06), g.pt(j * bw, y1, .06), g.T, .1, .12, TRIM, WHITE, s.S.get("shop", {}).get("frame", T_DOOR), ends=False)

    def sk_louver(s, M, g, k, y0, y1, D, sk): s.tq(M, g, 0, g.L, y0, y1, 0, LOUVER, s.S.get("louver_col", (.75, .76, .78)))
    def sk_wall(s, M, g, k, y0, y1, D, sk): wl, wc = s.wall; s.tq(M, g, 0, g.L, y0, y1, 0, wl, wc)
    def sk_tile(s, M, g, k, y0, y1, D, sk):
        """"tile:层:r:g:b" = 这一层这面用指定贴图层 + 染色的实墙（同一栋楼不同面换材质）"""
        q = sk.split(":"); s.tq(M, g, 0, g.L, y0, y1, 0, int(q[1]), tuple(float(v) for v in q[2:5]))
    def sk_blank(s, M, g, k, y0, y1, D, sk): s.sk_wall(M, g, k, y0, y1, D, sk)
    def sk_none(s, M, g, k, y0, y1, D, sk): pass

    # ---- 楼层线、竖框、转角柱（只有 d）
    def band_at(s, g, k):
        """第 k 层底下那条楼板线：(下沿, 上沿, 挑出多少米)，没有 = None。挂在墙上的东西都照它让开（SCN-11：招牌面、阳台板、空调正好落在线条的面上会闪）"""
        S = s.S
        if s.nf < 2 or k < 1 or k >= s.nf: return None
        if k == 1: return (s.lv[1] - .05, s.lv[1] + .32, S.get("shop_band_out", .35)) if g.open and s.skin(g, 0) != "glaz" else None
        B = S.get("bands", {"cw", "punch", "res", "slit", "wall"})
        return (s.lv[k] - .04, s.lv[k] + .26, S.get("band_out", .22)) if s.skin(g, k - 1).split(":")[0] in B or s.skin(g, k).split(":")[0] in B else None

    def bands_in(s, g, y0, y1):
        """高度 [y0, y1] 碰到的楼板线"""
        q = [s.band_at(g, k) for k in range(1, s.nf)]; return [r for r in q if r is not None and r[0] < y1 and r[1] > y0]

    def fins_in(s, g, y0, y1):
        """高度 [y0, y1] 那几层的竖框挑出多少米，没有 = 0：贴墙的牌要装在竖框外面（SCN-13：原来竖框从海报里穿出来）"""
        f = s.S.get("fins")
        if not f or not g.open or not any(s.lv[k] < y1 and s.lv[k + 1] > y0 and s.skin(g, k).split(":")[0] in f.get("on", {"cw"}) for k in range(1, s.nf)): return 0.0
        return f.get("d", .3) * (f.get("major_d", 2.2) if f.get("major", 0) else 1.0)

    def lines(s, M, k0=0, k1=None):
        S = s.S; fins = S.get("fins"); k1 = s.nf if k1 is None else k1
        if s.nf < 2: return
        for g in s.segs:
            for k in range(1 if k0 == 0 else k0 + 1, max(k1, 2 if k0 == 0 else 0)):
                q = s.band_at(g, k)
                if q is not None: s.band(M, g, *q, strip=S.get("shop_band", T_SLAB) if k == 1 else S.get("band_strip", T_SLAB))
        if fins:
            for R in s.runs:
                if not R.open: continue
                every = fins.get("every", 1); fx = []; major = fins.get("major", 0)
                for j in range(R.nb):
                    for q in range(0, every):
                        if j == 0 and q == 0: continue
                        fx.append((R.xs[j] + (R.xs[j + 1] - R.xs[j]) * q / every, major and q == 0 and j % major == 0))
                d0 = fins.get("d", .3); w0 = fins.get("w", .12)
                for xr, big in fx:
                    acc = 0.0; joint = None
                    for gi, g in enumerate(R.segs):
                        if abs(xr - acc) < .06 and gi > 0: joint = R.segs[gi - 1]; break
                        if acc <= xr < acc + g.L - .06: break
                        acc += g.L
                    else: continue
                    x = xr - acc; ks = [k for k in range(max(1, k0), k1) if s.skin(g, k).split(":")[0] in fins.get("on", {"cw"})]
                    if not ks: continue
                    ya, yb = s.lv[min(ks)] + (.3 if min(ks) == 1 else 0), s.lv[max(ks) + 1] - (0 if max(ks) + 1 < s.nf else -s.ph + .12)
                    d, w = (d0 * fins.get("major_d", 2.2), w0 * fins.get("major_w", 1.6)) if big else (d0, w0)
                    if joint is not None:    # 折线上：沿两面法线的平均方向伸出
                        nn = joint.n2 + g.n2; nn /= np.linalg.norm(nn); N3 = V(nn[0], 0, nn[1]); p0 = V(g.a[0], 0, g.a[1]) + N3 * (d / 2)
                        bar(M, p0 + UP * ya, p0 + UP * yb, V(-nn[1], 0, nn[0]), w, d, TRIM, WHITE, fins.get("major_strip" if big else "strip", fins.get("strip", T_ALU)))
                    else:
                        bar(M, g.pt(x, ya, d / 2), g.pt(x, yb, d / 2), g.T, w, d, TRIM, WHITE, fins.get("major_strip" if big else "strip", fins.get("strip", T_ALU)))
        if S.get("corners"):
            cl, cc = S.get("corner_mat", s.wall); n = len(s.segs)
            for i, g in enumerate(s.segs):
                h = s.segs[i - 1]
                if not (g.open and h.open) or g.run is h.run: continue
                nn = g.n2 + h.n2; nn /= np.linalg.norm(nn); p = g.a - nn * .45
                ya = s.lv[max(1, k0)] + (.3 if k0 <= 1 else 0); yb = (s.top + s.ph) if k1 >= s.nf else s.lv[k1]
                box(M, V(p[0], ya, p[1]), hz(nn), .9, yb - ya, .62, cl, cc, "flr")

    # ---- 女儿墙、屋面
    def parapet(s, M, D):
        S = s.S; pl, pc = S.get("parapet_mat", s.wall); top = s.top; ph = s.ph
        for g in s.segs:
            if (g.open or (g.nb_top + .3 < top and s.S.get("party_skin", True))) and getattr(g, "wall_top", 0.0) < top + ph - .02: s.mq(M, g, top, top + ph, 0, pl, pc)
            s.hq(M, g, top + ph, .06, -.3, TRIM, WHITE, True, T_COPING)
            if D: s.mq(M, g, top + ph - .1, top + ph, .06, TRIM, WHITE, "strip", k=T_COPING)
            s.mq(M, g, top, top + ph, -.3, CONC, (.66, .66, .66), ao=(.75, .75, 1, 1), inward=True)

    def roof(s, M, D, P=None, y=None):
        P = s.off(-.3) if P is None else P; y = s.top if y is None else y
        for t in earclip(P):
            pts = [V(P[i][0], y, P[i][1]) for i in t]; M.face(pts, [[p[0] / 8, p[2] / 8] for p in pts], ROOFL, s.S.get("roof_col", ROOF_COLS[s.b % len(ROOF_COLS)]), 1.0, n=UP)

    def take(s, key, kind, want=None, reuse=False):
        """招牌格：精细档先发，lo 档照抄同一格（两档一致）；reuse = 两页都发完时可以用远处别的楼用过的格"""
        if s.D:
            pre = getattr(s, "_pre", {}).pop(key, None)
            if pre is not None and pre[0] == kind and pre[1] == want: s.memo[key] = pre[2]; return pre[2]     # shop_pre 先拿过的同一格
            c = s.pool.take(kind, s.b, want, reuse); s.memo[key] = c; return c
        return s.memo.get(key)

    # ---- 店面按店种换室内贴图（第三轮：shop_tex 8 层 → 网格层号 16~23；DESIGN「第三轮」）
    def shop_pre(s, g, j, xc, yc):
        """sk_shop 画这一跨玻璃之前：按 shop_plan 先拿店招格（和 shop_sign 同 key / 同参数，shop_sign 再 take 时原样拿回，不多占格），
           由招牌的店种（sign_atlas*.json kinds）定这一跨的店面层，记下位置给 shop_layer_at 用（d 档记，l 档照用）"""
        it = s.shop_plan().get((g.i, j)); kind, want = it if it else ("neon", None); c = None
        if kind != "neon":
            key = ("shop", g.i, j)
            if s.D:
                c = s.pool.take(kind, s.b, want, False)
                if c is not None:
                    if not hasattr(s, "_pre"): s._pre = {}
                    s._pre[key] = (kind, want, c)
            else: c = s.memo.get(key)
        if s.D:
            p = g.pt(xc, yc, 0); s.shop_rec.append((float(p[0]), float(p[2]), float(yc), shop_layer(sign_kind(kind, c), s.b * 31 + g.i * 7 + j)))

    def shop_layer_at(s, P):
        """Mesh.face 的钩子：店面面片（层 10）换成离它最近的那一跨记下的店种层；附近没有（glaz / shopup / 亭子）= 这栋楼的默认店种"""
        c = np.asarray(P, float).mean(0); best = None
        for x, z, y, lay in s.shop_rec:
            d = math.hypot(c[0] - x, c[2] - z)
            if abs(c[1] - y) < 6.0 and d < 6.0 and (best is None or d < best[0]): best = (d, lay)
        if best is not None: return best[1]
        return shop_layer(s.S.get("shop", {}).get("kind"), s.b * 131 + 17)

    def rnd(s, *key):
        """按 (楼, key…) 定的随机数（两档一致）"""
        h = s.b * 1000003
        for k in key: h = (h * 31 + int(k) + 7) % 2147483647
        return np.random.RandomState(h)

    # ---- 找边：离 (x, z) 最近、朝向接近 dirn 的边
    def seg_near(s, x, z, dirn=None):
        best = None
        for g in s.segs:
            ab = g.b - g.a; t = np.clip(((np.array([x, z]) - g.a) @ ab) / (ab @ ab), 0, 1); d = np.hypot(*(g.a + ab * t - [x, z]))
            if dirn is not None: d += 30 * (1 - g.n2 @ np.asarray(dirn) / np.linalg.norm(dirn))
            if best is None or d < best[0]: best = (d, g, t * g.L)
        return best[1], best[2]
