"""HR 涩谷十字路口精品楼 · 每栋楼的设计（只照真楼的形，名字全原创）。kit.Bld 读这里的 spec：
   fp 占地拟合参数 · fillet 圆角 · gf 首层高 · fh 标准层高 · bay 开间 · skin / skin_fn 每层每边用什么皮肤 · wall 实墙材质 ·
   shop 首层店面 · fins 竖框 · corners 转角柱 · parapet 女儿墙高 · extra 额外构件（大屏、竖招牌、灯箱条、大幅广告、屋顶设备、屋顶广告架）。
   大屏（会放游戏画面的 LED）不画屏面，只写进 head.boards（kind 0），网格里给一圈深色钢框 / 背板。"""
import math
import numpy as np
from kit import *

# 处理顺序 = 招牌格分配优先级（离路口近、显眼的先拿）
ORDER = [48, 32, 195, 248, 33, 9, 266, 265, 269, 267, 270, 161, 34, 216, 4, 84, 63]
FP = {33: dict(eps=0.7), 34: dict(eps=1.6), 9: dict(eps=1.2), 265: dict(rect=True), 266: dict(eps=1.0), 267: dict(eps=1.0), 269: dict(rect=True), 270: dict(eps=1.0), 48: dict(eps=0.8), 63: dict(eps=1.5)}
CROSS = np.array([-5.0, -2.0])

# ---------------------------------------------------------------- 小工具
def gx(B, x, z, dirn=None):
    """离 (x, z) 最近（朝向接近 dirn）的边和沿边位置"""
    return B.seg_near(x, z, dirn)


def wall_gap(B, g, x, w):
    """g 这面的平面上 [x − w/2, x + w/2] 这一段，墙（弧面 / 折面）往里退了多少米（平面大屏背板要补多厚）"""
    c = g.a + g.t2 * x; best = 0.0; P = B.poly; n = len(P)
    for i in range(n):
        a, b = P[i], P[(i + 1) % n]
        for f in np.linspace(0, 1, 9):
            q = a * (1 - f) + b * f; al = (q - c) @ g.t2; dp = (q - c) @ g.n2
            if abs(al) <= w / 2 + .05 and -6 < dp < 0: best = max(best, -dp)
    return best


def wall_depth(B, g, x):
    """从 g 平面上 x 处沿 −法线往里打一条线，碰到墙（多边形）有多深"""
    p = g.a + g.t2 * x; d = -g.n2; P = B.poly; n = len(P); best = None
    for i in range(n):
        a, b = P[i], P[(i + 1) % n]; e = b - a; m = np.array([[d[0], -e[0]], [d[1], -e[1]]])
        if abs(np.linalg.det(m)) < 1e-9: continue
        t, u = np.linalg.solve(m, a - p)
        if -1e-6 <= u <= 1 + 1e-6 and t > -.05 and (best is None or t < best): best = t
    return max(0.0, best or 0.0)


def backer(B, M, g, x, y0, y1, w, front, col, k=10):
    """平面大屏挂在弧面 / 折面上：背板正面是平的，后面顺着墙收（上下两面是梳子形的一条条，侧面只在两头）"""
    xs = np.linspace(x - w / 2, x + w / 2, k + 1); ds = [wall_depth(B, g, xx) for xx in xs]
    M.face([g.pt(xs[0], y0, front), g.pt(xs[-1], y0, front), g.pt(xs[-1], y1, front), g.pt(xs[0], y1, front)], [[0, 0]] * 4, FLAT, col, 1.0, n=g.N)
    for i in range(k):
        a, b = xs[i], xs[i + 1]; da, db = ds[i], ds[i + 1]
        M.face([g.pt(a, y1, front), g.pt(b, y1, front), g.pt(b, y1, -db), g.pt(a, y1, -da)], [[0, 0]] * 4, FLAT, col, 1.0, n=UP)
        M.face([g.pt(a, y0, -da), g.pt(b, y0, -db), g.pt(b, y0, front), g.pt(a, y0, front)], [[0, 0]] * 4, FLAT, tuple(np.array(col) * .8), 1.0, n=-UP)
    for xx, dd, sg in ((xs[0], ds[0], -1), (xs[-1], ds[-1], 1)):
        if dd > .02: M.face([g.pt(xx, y0, -dd), g.pt(xx, y0, front), g.pt(xx, y1, front), g.pt(xx, y1, -dd)], [[0, 0]] * 4, FLAT, tuple(np.array(col) * .9), 1.0, n=g.T * sg)


def screen(B, M, D, g, x, yc, w, h, ad, frame=(.13, .14, .16), out=0.0):
    """LED 大屏：屏面交给 city_props（boards kind 0，屏心在墙外 0.25 米），网格只做背板 + 外框。
       弧面 / 折面上：背板往里补到墙（wall_gap），侧面看不到缝。out = 整块往外挑（转角屏挂在支架上）；
       背板比盖住的楼板线再外 7 厘米（SCN-11：原来线条从黑框里戳出来 / 差几毫米闪）"""
    out = max([out] + [q[2] + .07 - .14 for q in B.bands_in(g, yc - h / 2 - .7, yc + h / 2 + .7)])
    if D: p = g.pt(x, yc, .25 + out); B.screens.append([B.b, p[0], p[1], p[2], g.n2[0], g.n2[1], w, h, 0, ad])
    gap = wall_gap(B, g, x, w + 1.4)
    if gap < .05: box(M, g.pt(x, yc - h / 2 - .7, 0), g.N, w + 1.4, h + 1.4, .14 + out, FLAT, frame, "flrtu")
    else: backer(B, M, g, x, yc - h / 2 - .7, yc + h / 2 + .7, w + 1.4, .14 + out, frame)
    if D:   # 顶上一排小射灯 + 底下检修走道
        box(M, g.pt(x, yc - h / 2 - .95, out), g.N, w + 1.0, .12, .9, FLAT, (.30, .31, .34), "flrtu")
        for i in range(int(w / 2.2) + 1): bar(M, g.pt(x - w / 2 + i * w / int(w / 2.2), yc - h / 2 - .83, .85 + out), g.pt(x - w / 2 + i * w / int(w / 2.2), yc - h / 2 - .2, .85 + out), g.T, .04, .04, FLAT, (.30, .31, .34), ends=False)
        for sx in (-1, 1):   # 顶上两盏射灯臂
            xx = x + sx * (w / 2 - 1.0); bar(M, g.pt(xx, yc + h / 2 + .7, .1 + out), g.pt(xx, yc + h / 2 + 1.0, 1.3 + out), g.T, .08, .08, FLAT, (.25, .25, .27))


def blade(B, M, D, g, x, y0, h=4.0, body=(.95, .95, .95), key=None, want=None, reuse=False, lean=False):
    """竖招牌：垂直于墙伸出（外沿 ≤ 1.4 米），两面同一格；支架 = 深色钢。lean = 省面版（自动楼加密用：一根不带端面的支架、没有顶灯条）"""
    c = B.take(("blade", g.i, round(x, 1), round(y0, 1)) if key is None else key, "blade", want, reuse)
    w = h / 4; th = .24; o0 = .38
    if c is None: return False
    box(M, g.pt(x, y0 - .06, o0 - .04), g.N, th + .06, h + .12, w + .08, FLAT, body, "ftub")
    # 两面：+T 那面（右手边 = 朝墙），−T 那面（右手边 = 朝外）
    sign_face(M, g.pt(x + th / 2 + .03, y0, o0 + w), g.T, w, h, c, SIGN)
    sign_face(M, g.pt(x - th / 2 - .03, y0, o0), -g.T, w, h, c, SIGN)
    if D and lean:
        bar(M, g.pt(x, y0 + h * .5, 0), g.pt(x, y0 + h * .5, o0), UP, .08, .08, FLAT, (.2, .2, .22), ends=False)
    elif D:
        for y in (y0 + .35, y0 + h - .35): bar(M, g.pt(x, y, 0), g.pt(x, y, o0), UP, .08, .08, FLAT, (.2, .2, .22))
        bar(M, g.pt(x, y0 + h + .1, o0), g.pt(x, y0 + h + .1, o0 + w), g.T, .06, .06, GLOW, (1, .95, .85), ends=False)
    return True


def hidden(B, g, x0, x1, y0, y1):
    """这块地方是不是已经给大幅广告盖住（auto.extras 先登记 B._big）：盖住的灯箱条 / 窗贴只占格不画，不然和大牌叠在一起、远景档还共面（SCN-11）"""
    return any(i == g.i and x0 < b and x1 > a and y0 < d and y1 > c for i, a, b, c, d in getattr(B, "_big", ()))


def lightbox(B, M, D, g, x, y, kind, w=None, h=None, key=None, out=.2, body=(.15, .15, .17), want=None, neon_col=None, reuse=False, draw=True):
    """贴墙灯箱（wide 4:1 / strip 8:1 / big 2:1）：盒子四边 + 正面招牌（正面不画盒面，免得和字打架）。
       跨过楼板线的牌比线条再外 7 厘米（SCN-11：原来牌面和线条只差 1~2 厘米，线条粗的还会从牌里戳出来）"""
    c = B.take(("lb", kind, g.i, round(x, 1), round(y, 1)) if key is None else key, kind, want, reuse)
    if c is None: return False
    r = {"wide": 4.0, "strip": 8.0, "big": 2.0, "sq": 1.0}[kind]
    if w is None: w = h * r
    if h is None: h = w / r
    if not draw or (kind == "strip" and hidden(B, g, x - w / 2, x + w / 2, y, y + h + .1)): return False
    if kind == "strip" and any(B.lv[k] < y + h and B.lv[k + 1] > y and (B.skin(g, k) or "").startswith("res") for k in range(1, min(B.nf, len(B.lv) - 1))): return False      # 阳台那层只占格不挂：整条缩在栏板后面（SCN-13）
    B.__dict__.setdefault("_flat", []).append((g.i, x - w / 2 - .05, x + w / 2 + .05, y, y + h + .1))
    dd = max([out, B.fins_in(g, y, y + h + .1) + .05] + [q[2] + .07 for q in B.bands_in(g, y, y + h + .1)]) if D else min(out, .12)
    if D: box(M, g.pt(x, y, 0), g.N, w + .1, h + .1, dd, FLAT, body, "lrtu")
    sign_face(M, g.pt(x - w / 2, y + .05, dd + .004), g.N, w, h, c, SIGN if kind != "sq" else SIGN_D)
    if D and neon_col is not None:
        bar(M, g.pt(x - w / 2 - .12, y - .02, dd * .5), g.pt(x + w / 2 + .12, y - .02, dd * .5), UP, .05, .05, GLOW, neon_col)
    if D and kind == "big":   # 外框四条
        f = (.2, .21, .24)
        for a, b in (((-w / 2 - .1, y), (w / 2 + .1, y)), ((-w / 2 - .1, y + h + .1), (w / 2 + .1, y + h + .1))): bar(M, g.pt(x + a[0], a[1] + .05, dd + .06), g.pt(x + b[0], b[1] + .05, dd + .06), UP, .14, .1, FLAT, f)
        for a in (-w / 2 - .05, w / 2 + .05): bar(M, g.pt(x + a, y, dd + .06), g.pt(x + a, y + h + .1, dd + .06), g.T, .12, .1, FLAT, f, ends=False)
    return True


def decal(B, M, D, g, x, y, sz, o, key, want=None, reuse=False):
    c = B.take(key, "sq", want, reuse)
    if c is not None and stuck(B, g, x - sz / 2, x + sz / 2, y, y + sz, o, D): sign_face(M, g.pt(x - sz / 2, y, o), g.N, sz, sz, c, SIGN_D)


def stuck(B, g, x0, x1, y0, y1, o, D=True):
    """贴纸登记：同一面、同一深度（差不到 5 厘米）压着已经贴上的那张就不贴（SCN-11：两张贴纸共面会闪）"""
    L = B.__dict__.setdefault("_decs", {}).setdefault(D, [])
    if any(i == g.i and x0 < b and x1 > a and y0 < d and y1 > c and abs(o - q) < .05 for i, a, b, c, d, q in L): return False
    L.append((g.i, x0, x1, y0, y1, o)); return True


def neon(M, g, x0, x1, y, col, o=.08):
    bar(M, g.pt(x0, y, o), g.pt(x1, y, o), UP, .05, .05, GLOW, col)


def billboard(B, M, D, g, x, w, kind="big", lift=1.0, back=(.22, .23, .26), key=None, legs_d=2.4, o=-2.5, want=None):
    """屋顶广告架：钢桁架（层 200 方条）架起一块 big / wide，面朝 g 的外法线；架子整个在屋顶上（o < 0 = 往楼里退）"""
    c = B.take(("bb", g.i, round(x, 1)) if key is None else key, kind, want)
    if c is None: return False
    r = {"big": 2.0, "wide": 4.0}[kind]; h = w / r; y0 = B.top + B.ph + lift; st = (.36, .37, .40)
    sign_face(M, g.pt(x - w / 2, y0, o + .02), g.N, w, h, c, SIGN)
    box(M, g.pt(x, y0 - .1, o - .25), g.N, w + .3, h + .25, .25, FLAT, back, "blrtu")
    if D:
        n = max(2, int(w / 3.2) + 1)
        for i in range(n):
            xi = x + (w - .32) * (i / (n - 1) - .5)      # 收进牌宽以内 16 厘米：贴着牌边的立柱在切角楼上正好和邻面女儿墙共面（SCN-11）
            bar(M, g.pt(xi, B.top, o - .3), g.pt(xi, y0 + h, o - .3), g.T, .2, .2, FLAT, st)
            bar(M, g.pt(xi, B.top, o - .3 - legs_d), g.pt(xi, y0 + h * .7, o - .3 - legs_d), g.T, .16, .16, FLAT, st)
            bar(M, g.pt(xi, B.top + .2, o - .3 - legs_d), g.pt(xi, y0 + h * .65, o - .35), g.T, .1, .1, FLAT, st, ends=False)
            if i < n - 1:
                xj = x + (w - .32) * ((i + 1) / (n - 1) - .5)
                bar(M, g.pt(xi, B.top + .3, o - .335), g.pt(xj, y0 - .2, o - .335), UP, .08, .08, FLAT, st, ends=False)
        bar(M, g.pt(x - w / 2, y0 - .25, o - .3), g.pt(x + w / 2, y0 - .25, o - .3), UP, .16, .16, FLAT, st)
        box(M, g.pt(x, y0 - .45, o), g.N, w, .08, .9, FLAT, (.3, .3, .32), "flrtu")      # 检修走道
        for i in range(int(w / 3) + 1):                                                    # 射灯
            xi = x - w / 2 + .5 + i * (w - 1) / max(1, int(w / 3)); bar(M, g.pt(xi, y0 - .35, o + .05), g.pt(xi, y0 - .2, o + .8), g.T, .1, .1, FLAT, (.15, .15, .16))
    else:
        bar(M, g.pt(x - w / 2 + .5, B.top, o - .3), g.pt(x - w / 2 + .5, y0, o - .3), g.T, .3, .3, FLAT, st)
        bar(M, g.pt(x + w / 2 - .5, B.top, o - .3), g.pt(x + w / 2 - .5, y0, o - .3), g.T, .3, .3, FLAT, st)
    return True


def name_box(B, M, D, g, x, h=2.0, o=-.6, key=None, want=None):
    """楼名灯箱：女儿墙上立一块 wide（前后两面），下面两根短腿"""
    c = B.take(("name", g.i) if key is None else key, "wide", want)
    if c is None: return
    w = h * 4; y0 = B.top + B.ph + .5
    sign_face(M, g.pt(x - w / 2, y0, o + .16), g.N, w, h, c, SIGN)
    box(M, g.pt(x, y0 - .08, o - .16), g.N, w + .16, h + .16, .32, FLAT, (.12, .12, .14), "blrtu")
    for a in (-w / 3, w / 3): bar(M, g.pt(x + a, B.top, o), g.pt(x + a, y0, o), g.T, .18, .18, FLAT, (.3, .3, .33))


def rail_ring(B, M, D, P, y, h=1.1, o=0.0, glass=True, posts=True):
    """一圈栏杆（观景台 / 屋顶检修）：玻璃栏板两面 + 扶手；P 多边形（orient 过的）"""
    n = len(P)
    for i in range(n):
        a, b = P[i], P[(i + 1) % n]; L = float(np.hypot(*(b - a)))
        if L < .3: continue
        t = (b - a) / L; nn = np.array([-t[1], t[0]]); A, Bb = V(a[0], y, a[1]), V(b[0], y, b[1]); N3 = V(nn[0], 0, nn[1])
        if glass:
            for sg in (1, -1):
                M.face([A, Bb, Bb + UP * h, A + UP * h], [[0, cell_v(0, 0)], [L / 1.6, cell_v(0, 0)], [L / 1.6, cell_v(0, 1)], [0, cell_v(0, 1)]], RAIL, WHITE, 1.0, n=N3 * sg)
        if D:
            bar(M, A + UP * (h + .03), Bb + UP * (h + .03), UP, .07, .07, TRIM, WHITE, T_STEEL, ends=False)
            if posts:
                for k in range(max(1, int(L / 1.8))):          # 每条边只画起点那头的柱（终点 = 下一条边的起点）
                    p = A + (Bb - A) * (k / max(1, int(L / 1.8))); bar(M, p, p + UP * h, V(t[0], 0, t[1]), .05, .05, TRIM, WHITE, T_STEEL, ends=False)


def roof_items(B, M, D, items, P=None, y=None, seed=0, margin=2.2, avoid=()):
    """屋顶设备：按清单随机摆在屋面里（离女儿墙 margin 米），互相不压；lo 档只留大件"""
    P = B.off(-margin) if P is None else offset(P, -margin); y = B.top if y is None else y; rng = B.rnd(77, seed); placed = list(avoid)
    xmin, zmin = P.min(0); xmax, zmax = P.max(0)
    g0 = B.segs[int(np.argmax([g.L for g in B.segs]))]; ang = math.atan2(g0.n2[1], g0.n2[0])
    for it in items:
        kind = it[0]; sz = it[1]; rad = math.hypot(sz[0], sz[1]) / 2
        if not D and kind not in ("stair", "tower", "tank", "mech"): continue
        for _ in range(60):
            x = xmin + rng.rand() * (xmax - xmin); z = zmin + rng.rand() * (zmax - zmin)
            if not inside(P, np.array([x]), np.array([z]))[0]: continue
            cs = [(x + math.cos(a) * rad, z + math.sin(a) * rad) for a in np.linspace(0, 2 * math.pi, 8, endpoint=False)]
            if not inside(P, np.array([c[0] for c in cs]), np.array([c[1] for c in cs])).all(): continue
            if any(math.hypot(x - px, z - pz) < rad + pr + .8 for px, pz, pr in placed): continue
            placed.append((x, z, rad)); break
        else: continue
        n = V(math.cos(ang), 0, math.sin(ang)); c = V(x, y, z) - n * sz[1] / 2
        if kind == "mech":   # 设备箱：长边通风百叶、短边配电箱板
            w, d, h = sz[0], sz[1], sz[2]
            box(M, c, n, w, h, d, MECH, (.86, .86, .84), "fb", "cell", cell=M_VENT); box(M, c, n, w, h, d, MECH, (.82, .82, .8), "lr", "cell", cell=M_BOX)
            box(M, c, n, w, h, d, FLAT, (.62, .63, .65), "t")
            if D: box(M, c - n * .1 + V(0, -.0, 0), n, w + .2, .15, d + .2, FLAT, (.35, .35, .37), "flrb")
        elif kind == "ac":   # 一排空调外机，钢架垫高
            k = max(2, int(sz[0] / 1.0)); box(M, c, n, sz[0] + .2, .25, sz[1], FLAT, (.4, .41, .44), "flrtb")
            for i in range(k): B.ac(M, c + right_of(n) * (-sz[0] / 2 + .5 + i * (sz[0] - 1) / max(1, k - 1)) + UP * .25, n, 1.2)
        elif kind == "tank":  # 水箱：八棱柱 + 四条腿
            r = sz[0] / 2; h = sz[2]; prism(M, x, z, y + 1.0, y + 1.0 + h, r, 8, MECH, (.9, .9, .9), cell=M_TANK, capcol=(.7, .72, .74))
            if D:
                for a in range(4): q = V(x, y, z) + V(math.cos(a * math.pi / 2 + .785), 0, math.sin(a * math.pi / 2 + .785)) * r * .8; bar(M, q, q + UP * 1.0, V(1, 0, 0), .15, .15, FLAT, (.35, .35, .37), ends=False)
                bar(M, V(x + r, y + 1, z), V(x + r, y + 1 + h + .8, z), V(0, 0, 1), .05, .05, TRIM, WHITE, T_STEEL)
        elif kind == "tower":  # 冷却塔：百叶外壳 + 顶上风筒
            w, d, h = sz[0], sz[1], sz[2]; box(M, c, n, w, h, d, LOUVER, (.78, .82, .86), "fblr"); box(M, c, n, w, h, d, FLAT, (.55, .57, .6), "t")
            prism(M, x, z, y + h, y + h + .7, min(w, d) * .38, 10, FLAT, (.48, .5, .53), capcol=(.12, .12, .13))
        elif kind == "stair":  # 楼梯间 / 电梯机房
            w, d, h = sz[0], sz[1], sz[2]; wl, wc = B.wall
            box(M, c, n, w, h, d, wl if wl != CW else CONC, wc if wl != CW else (.8, .8, .8), "fblr"); box(M, c, n, w, h, d, ROOFL, (.75, .75, .75), "t")
            if D:
                box(M, c + n * d + right_of(n) * (w / 2 - 1.0), n, .9, 2.1, .04, TRIM, WHITE, "f", "strip", strip=T_DOOR)
                box(M, c + UP * h - n * .1, n, w + .2, .15, d + .2, FLAT, (.9, .9, .9), "flrb")
        elif kind == "mast":   # 天线杆 + 横担
            hh = sz[2]; bar(M, V(x, y, z), V(x, y + hh, z), V(1, 0, 0), .14, .14, FLAT, (.75, .76, .78))
            if D:
                for k in range(3): yy = y + hh * (.55 + .15 * k); bar(M, V(x - .6, yy, z), V(x + .6, yy, z), UP, .05, .05, FLAT, (.75, .76, .78))
                bar(M, V(x, y + hh, z), V(x, y + hh + .3, z), V(1, 0, 0), .08, .08, GLOW, (1, .2, .15))
        elif kind == "dish":
            prism(M, x, z, y, y + 1.2, .12, 6, FLAT, (.6, .6, .62)); prism(M, x, z, y + 1.2, y + 1.3, sz[0] / 2, 10, FLAT, (.9, .9, .9), rot=.3)
        elif kind == "skylight":
            w, d, h = sz[0], sz[1], sz[2]; box(M, c, n, w, h, d, CW, (.8, .85, .9), "fblr", "cell", cell=(0, 0, w / 2.5, 1)); box(M, c, n, w, h, d, FLAT, (.4, .5, .6), "t")
    return placed


def tenants(B, M, D, g, x, floors, w=4.6, out=.18, body=(.12, .12, .14), y_off=.35):
    """各层租户灯箱条：第 k 层（日本叫 k+1 F）挂那层的 strip（图集里写着几楼），挂在窗下实墙上"""
    for k in floors:
        lbl = "B1" if k < 0 else "%dF" % (k + 1)
        lightbox(B, M, D, g, x, B.lv[max(k, 0)] + y_off, "strip", w=w, key=("ten", g.i, k, round(x, 1)), out=out, body=body, want=lbl, reuse=True)


def vneon(M, D, g, x, y0, y1, col, o=.1):
    """竖向霓虹管（墙角、柱边）"""
    if D: bar(M, g.pt(x, y0, o), g.pt(x, y1, o), g.T, .06, .06, GLOW, col)


def wall_ac(B, M, D, g, x, y, sc=1.0):
    """墙上挂的空调外机 + 两根托架"""
    if not D: return
    for a, b, o in B.bands_in(g, y - .07, y + .6 * sc): y = b + .08 if a < y else y        # 坐在楼板线上面，不插进线条里（SCN-11）
    fins = B.S.get("fins")
    if fins or (B.skin(g, max(1, int(np.searchsorted(B.lv, y, side="right")) - 1)) or "").startswith("res"):      # 竖鳍 / 阳台隔板正好切过外机：挪到两道之间（SCN-11）
        ev = fins.get("every", 1) if fins else 1; xs = g.run.xs - g.rs; ls = [float(p + (q - p) * i / ev) for p, q in zip(xs[:-1], xs[1:]) for i in range(ev)] + [float(xs[-1])]
        i = int(np.argmin([abs(x - q) for q in ls])); m = .4 * sc + .24
        if abs(x - ls[i]) < m: x = ls[i] + (m if x >= ls[i] else -m)
    # 外机不压招牌：挪到最近的空处，没有就不装（SCN-13）
    no = [(a, b) for i, a, b, c, d in getattr(B, "_flat", []) + getattr(B, "_big", []) if i == g.i and y - .1 < d and y + .6 * sc > c]; hw = .4 * sc + .12
    free = [q for q in [x] + [a - hw for a, b in no] + [b + hw for a, b in no] if hw < q < g.L - hw and not any(a < q + hw - .01 and b > q - hw + .01 for a, b in no)]
    if no and not free: return
    if no: x = min(free, key=lambda q: abs(q - x))
    B.ac(M, g.pt(x, y, 0), g.N, sc)
    for a in (-.3, .3): bar(M, g.pt(x + a * sc, y - .04, 0), g.pt(x + a * sc, y - .04, .34 * sc), UP, .04, .06, FLAT, (.3, .3, .32), ends=False)


def downpipe(M, D, g, x, y0, y1):
    if D: bar(M, g.pt(x, y0, .12), g.pt(x, y1, .12), g.T, .1, .1, FLAT, (.55, .56, .58))


def proj_sign(B, M, D, g, x, y, sz=1.1, want=None, key=None, body=(.92, .92, .9), reuse=True):
    """方形突出招牌（药店 / 咖啡标 / 理发那种）：垂直于墙伸出的灯箱，两面同一格 sq；两根支架"""
    c = B.take(("ps", g.i, round(x, 1), round(y, 1)) if key is None else key, "sq", "#袖看板|袖|ロゴ|入口|薬|交番" if want is None else want, reuse)
    if c is None: return False
    if not D: return True          # 第三轮：方形突出招牌只进精细档（远景 / 网页档只留竖招牌、横招牌、大幅广告）
    th = .2; o0 = .3
    box(M, g.pt(x, y - .05, o0 - .03), g.N, th + .04, sz + .1, sz + .08, FLAT, body, "ftub")
    sign_face(M, g.pt(x + th / 2 + .02, y, o0 + sz), g.T, sz, sz, c, SIGN)
    sign_face(M, g.pt(x - th / 2 - .02, y, o0), -g.T, sz, sz, c, SIGN)
    if D:
        for yy in (y + .2, y + sz - .2): bar(M, g.pt(x, yy, 0), g.pt(x, yy, o0), UP, .06, .06, FLAT, (.2, .2, .22))
    return True


def blades_row(B, M, D, g, floors, every=2, h=None, x0=None, x1=None, phase=0, reuse=True, skip=()):
    """沿 g 每 every 个开间分界挂一块竖招牌（2~6 层那段）：高度跨 1~1.5 层，左右交错高低。skip = 贴墙大广告占的几段 [(a, b)]，只占格不挂（SCN-13）"""
    R = g.run; xs = [x - g.rs for x in R.xs[1:-1] if g.rs + .8 < x < g.rs + g.L - .8]
    if not xs: xs = [g.L / 2]
    xs = xs[phase::every]; y0 = B.lv[min(floors)] + .3; y1 = B.lv[max(floors) + 1] - .3; n = 0
    for i, x in enumerate(xs):
        if x0 is not None and x < x0: continue
        if x1 is not None and x > x1: continue
        if any(a < x < b for a, b in skip): B.take(("br", g.i, i, round(x, 1)), "blade", None, reuse); continue
        hh = h or min(y1 - y0, (B.fh * (1.6 if i % 2 else 1.25)))
        yy = y0 + (0 if i % 2 else min(B.fh * .6, max(0, y1 - y0 - hh)))
        n += blade(B, M, D, g, x, yy, hh, body=[(.95, .95, .95), (.15, .15, .17), (.85, .2, .2)][i % 3], key=("br", g.i, i, round(x, 1)), reuse=reuse)
    return n


def floor_strips(B, M, D, g, floors, w=4.6, gap=1.2, out=.16, y_off=.32, reuse=True, body=(.12, .12, .14)):
    """每个商业层一条（长立面几条）楼层灯箱条，挂在窗台下的实墙上"""
    n = max(1, int((g.L - 1.0 + gap) // (w + gap))); tot = n * w + (n - 1) * gap; xa = (g.L - tot) / 2 + w / 2
    for k in floors:
        if k + 1 >= len(B.lv): continue
        for j in range(n):
            if not D and not B.S.get("strips_l", False): continue   # 第三轮：楼层灯箱条只进精细档（spec 给 strips_l=True 才进远景档）
            lightbox(B, M, D, g, xa + j * (w + gap), B.lv[k] + y_off, "strip", w=w, key=("fs", g.i, k, j), out=out, body=body, want=None, reuse=reuse)


def win_decals(B, M, D, g, floors, prob=.35, sz=.8, o=-.22, seed=0, reuse=True, fy=.45):
    """窗贴：在开间中间的窗上贴方形贴纸（租户 logo、营业中…）"""
    if not D: return               # 第三轮：窗贴只进精细档
    R = g.run; rng = B.rnd(91, g.i, seed)
    for k in floors:
        if k + 1 >= len(B.lv): continue
        for j in range(R.nb):
            xa, xb = R.xs[j] - g.rs, R.xs[j + 1] - g.rs
            if xa < -.01 or xb > g.L + .01 or rng.rand() > prob: continue
            y = B.lv[k] + (B.lv[k + 1] - B.lv[k]) * fy; c = B.take(("wd", g.i, k, j), "sq", "#貼り紙|窓貼り|POP|ポスター|チラシ", reuse)
            xc = (xa + xb) / 2
            if c is not None and not hidden(B, g, xc - sz / 2, xc + sz / 2, y, y + sz) and stuck(B, g, xc - sz / 2, xc + sz / 2, y, y + sz, o): sign_face(M, g.pt(xc - sz / 2, y, o), g.N, sz, sz, c, SIGN_D)


def pier_posters(B, M, D, g, prob=.7, sz=.56, y=1.15, o=.02, seed=0, reuse=True):
    """首层店面开间之间的墙垛上贴海报 / 价目板 / 招租（只进精细档）：开间分界照 kit.Bld.sk_shop（shop_nb 等分）"""
    if not D or B.skin(g, 0).split(":")[0] != "shop": return 0
    nb = B.shop_nb(g); bw = g.L / nb; rng = B.rnd(93, g.i, seed); n = 0
    if bw < 1.6: return 0
    for j in range(nb + 1):
        x = j * bw
        if rng.rand() > prob: continue
        x = min(max(x, sz / 2 + .02), g.L - sz / 2 - .02)
        c = B.take(("pp", g.i, j), "sq", "#貼り紙|ポスター|チラシ|POP|黒板|価格|料金", reuse)
        if c is not None: sign_face(M, g.pt(x - sz / 2, B.gnd(g, max(0, x - .3), min(g.L, x + .3)) + y, o), g.N, sz, sz, c, SIGN_D); n += 1
    return n


def led_band(B, M, D, segs, y, h=.24, o=.3, col=(1, .95, .85)):
    """沿一串墙面（弧面也行，斜接）的 LED 跑马灯带"""
    for g in segs: B.mq(M, g, y, y + h, o, TRIM, col, "strip", k=T_LED)
    if D:
        for g in segs: B.hq(M, g, y + h, o, 0, FLAT, (.2, .2, .22), True); B.hq(M, g, y, o, 0, FLAT, (.2, .2, .22), False)


def crown_screen(B, M, D, segs, h=2.6, back=1.2, col=(.72, .74, .78)):
    """屋顶设备遮挡百叶（女儿墙往里退 back 米，高 h）"""
    y0 = B.top; y1 = B.top + B.ph + h
    for g in segs:
        B.mq(M, g, y0, y1, -back, LOUVER, col)
        if D: B.mq(M, g, y0, y1, -back - .15, CONC, (.5, .5, .52), inward=True); B.hq(M, g, y1, -back + .05, -back - .2, TRIM, WHITE, True, T_COPING)


# ---------------------------------------------------------------- 各楼
def s48():
    """西北角 · QFRONT 那种：朝路口的南立面做成外凸弧面玻璃幕墙（折面一面一跨，两头磨圆接到西南斜面和东立面），
       中间那面挂超大 LED（上下各一条跑马灯带顺着弧面），1~2 层通高玻璃咖啡店 + 玻璃雨棚，两侧铝板带形窗 + 设备层百叶，
       顶上设备遮挡百叶 + 楼名灯箱。原创名「STELLA FRONT」"""
    def shape(P): return curve_edge(P, -12, -30.4, sag=1.0, wA=6.0, wB=4.5, facet=2.6)
    def pre(B):
        B._front = [g for g in B.segs if g.open and 2.0 < g.L < 3.2]
        c = np.array([-6.0, -4.0]); B._gc = max(B._front, key=lambda g: g.n2 @ ((c - g.mid()) / np.linalg.norm(c - g.mid())))
    def skin(B, g, k):
        fr = g in B._front
        if fr:
            if k <= 1: return "glaz"
            return "cw"
        if k == 1: return "shopup" if g.n2[0] > .5 else "rib"
        if k == B.nf - 1 or k == 7: return "louver"
        if k >= 2: return "rib"
        return None
    def ex(B, M, D):
        F = B._front; gc = B._gc; g6, _ = gx(B, -2, -44, (1, 0)); gd, _ = gx(B, -28, -41, (-.7, .7)); gw, _ = gx(B, -31, -47, (-1, 0))
        yc = B.lv[3] + 6.0; sw, sh = 13.0, 7.4
        screen(B, M, D, gc, gc.L / 2, yc, sw, sh, 3, frame=(.16, .17, .2))
        led_band(B, M, D, F, yc - sh / 2 - 1.5, .26, .32); led_band(B, M, D, F, yc + sh / 2 + 1.2, .26, .32, col=(.85, .95, 1))
        led_band(B, M, D, F, B.lv[2] - .55, .2, .25, col=(1, .8, .55))
        # 1~2 层咖啡店：通高玻璃 + 一圈顺着弧面的玻璃雨棚 + 店招 + 窗贴 + 方形突出招牌
        for g in F: B.band(M, g, B.lv[1] - .45, B.lv[1] - .33, 1.3, 0, strip=T_CANOPY)
        lightbox(B, M, D, gc, gc.L / 2, B.lv[2] - 1.7, "wide", w=4.0, out=.25, want="そらまめ", body=(.25, .18, .12), neon_col=(1, .8, .5))
        fi = sorted(F, key=lambda g: g.p0)
        decal(B, M, D, fi[2], fi[2].L / 2, B.lv[1] + 1.5, 1.0, .03, ("48d1",), want="そらまめ珈琲 ロゴ")
        decal(B, M, D, fi[-3], fi[-3].L / 2, B.lv[0] + 1.2, .9, .03, ("48d2",), want="OPEN")
        proj_sign(B, M, D, fi[1], fi[1].L / 2, B.lv[1] + .9, 1.2, key=("48ps",))
        # 两侧：竖招牌一列 + 楼层灯箱条
        blades_row(B, M, D, g6, [2, 3, 4, 5], every=2)
        floor_strips(B, M, D, gd, [2, 3, 4, 5], w=4.2) if gd.L > 5 else None
        vneon(M, D, fi[0], .2, B.lv[2], B.top - .4, (.6, .85, 1)); vneon(M, D, fi[-1], fi[-1].L - .2, B.lv[2], B.top - .4, (.6, .85, 1))
        # 顶：设备遮挡百叶一圈 + 弧面正上方楼名灯箱 + 设备
        crown_screen(B, M, D, [g for g in B.segs if g not in F], 2.4, 1.4)
        name_box(B, M, D, gc, gc.L / 2, h=2.3, want="STELLA FRONT", o=-.9)
        roof_items(B, M, D, [("stair", (5, 3.5, 3.4)), ("tower", (3.2, 3.2, 2.6)), ("tower", (3.2, 3.2, 2.6)), ("mech", (4.5, 2.5, 2.0)), ("ac", (4.5, 1.2, 1)), ("ac", (3.5, 1.2, 1)), ("mast", (0, 0, 9)), ("dish", (1.4, 0, 0))], seed=1, margin=3.0)
    return dict(name="STELLA FRONT", type="A", fp=FP[48], shape=shape, pre=pre, gf=4.5, fh=3.8, bay=2.6, bay_mode="seg", skin="cw", skin_fn=skin,
                wall=(ALU, (.85, .87, .9)), rib_wall=(ALU, (.88, .9, .93)), rib_f=(.28, .86), glass_col=(.92, .96, 1.0), louver_col=(.7, .72, .76),
                fins=dict(strip=T_ALU, w=.08, d=.3, every=1, major=4, major_d=2.0, on={"cw"}), band_out=.12, band_strip=T_ALU, bands={"cw", "louver"},
                shop=dict(fascia=.85, bay=4.2, frame=T_GOLD, canopy=0, decal=0, fascia_col=(.1, .1, .12), pier=(STONE, (.84, .82, .78)), kind="cafe", names=[("wide", "STRIDE"), ("wide", "メガネ")]),
                parapet=1.2, parapet_mat=(ALU, (.82, .84, .88)), extra=[ex])


def s32():
    """东北角 · MAGNET 那种转角楼：朝路口的西南角切成 12.5 米宽的斜面，主屏挂在斜面上正对路口；
       西立面（临西边马路）白铝板带形窗、南立面玻璃幕墙 + 竖肋、东立面灰瓷砖单窗——两条街两种立面；
       屋顶：斜面后面一块观景台（木地板 + 玻璃栏板 + 遮阳伞），台子后面立大广告架朝路口。原创名「ORBIT GATE」"""
    def shape(P): return chamfer(sharp_corner(P, 27.3, -13.9, 4.0), 27.0, -14.0, 12.5)
    def pre(B):
        B._gch, _ = gx(B, 29.5, -16.5, (-.7, .7)); B._g0, _ = gx(B, 27, -40, (-1, 0)); B._g2, _ = gx(B, 38, -11, (0, 1)); B._g3, _ = gx(B, 45, -35, (1, 0))
    def skin(B, g, k):
        if g is B._gch:
            if k <= 1: return "glaz"
            return "tile:3:.74:.76:.80"
        if g is B._g2 and k >= 1: return "cw"
        if g is B._g3 and k >= 1: return "punch"
        if g is B._g0 and k == B.nf - 1: return "cw"
        if g.L < 7 and k >= 1: return "wall"
        return None
    def ex(B, M, D):
        gch, g0, g2, g3 = B._gch, B._g0, B._g2, B._g3
        sw = gch.L - 1.2; sh = sw * 9 / 16
        screen(B, M, D, gch, gch.L / 2, B.lv[4] + 2.4, sw, sh, 19, out=.3)
        led_band(B, M, D, [gch], B.lv[4] + 2.4 + sh / 2 + 1.3, .26, .5)
        lightbox(B, M, D, gch, gch.L / 2, B.lv[2] + .35, "wide", w=7.2, out=.3, want="ORBIT GATE")
        screen(B, M, D, g0, g0.L - 17.0, B.lv[3] + 4.6, 15.0, 8.4, 9)
        screen(B, M, D, g3, g3.L - 14, B.lv[6] + 1.6, 10.0, 5.6, 7)
        # 斜面两边竖霓虹、各层租户、竖招牌
        vneon(M, D, gch, .25, B.lv[2], B.top + B.ph, (1, .45, .7)); vneon(M, D, gch, gch.L - .25, B.lv[2], B.top + B.ph, (1, .45, .7))
        blade(B, M, D, g0, 5.0, B.lv[1] + .8, 4.4, want="らーめん")
        blades_row(B, M, D, g0, [2, 3, 4], every=3, x0=8, x1=g0.L - 26)
        tenants(B, M, D, g3, g3.L - 4.0, [2, 3, 4, 5, 6], w=5.2)
        tenants(B, M, D, g2, g2.L / 2, [1, 2, 3, 4, 5, 6, 7], w=min(5.2, g2.L - 1.2))
        floor_strips(B, M, D, g0, [1], w=4.6, gap=6.0)
        win_decals(B, M, D, g3, [1, 2, 3], prob=.3, o=-.22)
        # 屋顶：观景台在斜面后面（木地板、玻璃栏板一圈、遮阳伞），后面广告架朝路口，再后面设备
        rail_ring(B, M, D, B.off(-.45), B.top, 1.15)
        a = gch.a; t0 = gch.t2; n0 = gch.n2; dep = 8.0
        q = [a + t0 * .6 - n0 * .5, a + t0 * (gch.L - .6) - n0 * .5, a + t0 * (gch.L - .6) - n0 * dep, a + t0 * .6 - n0 * dep]
        M.face([V(p[0], B.top + .06, p[1]) for p in q], [[0, strip_v(T_WOOD, False)], [gch.L, strip_v(T_WOOD, False)], [gch.L, strip_v(T_WOOD, True)], [0, strip_v(T_WOOD, True)]], TRIM, WHITE, 1.0, n=UP)
        if D:
            for i in range(3):
                c = a + t0 * (2.5 + i * 3.6) - n0 * 4.0
                prism(M, c[0], c[1], B.top, B.top + 2.3, .04, 4, FLAT, (.3, .3, .3), cap=False); prism(M, c[0], c[1], B.top + 2.2, B.top + 2.35, 1.2, 8, FLAT, [(.95, .5, .3), (.95, .95, .9), (.3, .6, .8)][i])
        billboard(B, M, D, gch, gch.L / 2, gch.L - 1.0, "big", lift=.6, o=-dep - .6, want="ドラゴン", legs_d=2.0)
        lightbox(B, M, D, g2, g2.L * .5, B.top + B.ph + .15, "strip", w=min(5.6, g2.L - 1), out=.12, want="RF", key=("rf",))
        roof_items(B, M, D, [("stair", (5, 3.2, 3.2)), ("mech", (5, 2.5, 2.2)), ("ac", (5, 1.2, 1)), ("tank", (2.4, 2.4, 2.2)), ("ac", (4, 1.2, 1)), ("tower", (3, 3, 2.4))], seed=2,
                   avoid=[(float((a - n0 * 6 + t0 * gch.L / 2)[0]), float((a - n0 * 6 + t0 * gch.L / 2)[1]), 9.5)])
    return dict(name="ORBIT GATE", type="D", shape=shape, pre=pre, gf=4.6, fh=3.75, bay=3.0, bay_pat=[1.5, 1, 1, 1], skin="rib", skin_fn=skin, wall=(ALU, (.94, .94, .93)),
                rib_wall=(ALU, (.95, .95, .94)), rib_f=(.32, .86), punch_wall=(TILE, (.92, .92, .91)), glass_col=(.9, .94, 1.0), corners=True, corner_mat=(ALU, (.9, .9, .9)),
                fins=dict(strip=T_ALU, w=.12, d=.45, every=1, on={"cw"}), bands={"punch", "cw", "wall", "tile"},
                parapet=1.15, parapet_mat=(ALU, (.93, .93, .92)),
                shop=dict(fascia=1.1, bay=4.4, frame=T_DOOR, canopy=.3, decal=.2, names=[("wide", "デイリーポート"), ("wide", "カラオケ")]), extra=[ex])


def s195():
    """西南角 · 涩谷站前大楼那种：朝路口的东立面整面深色金属板当底，上面一块宽屏、下面两块错开（左低右高）——三屏构图；
       东北斜角一整列租户灯箱 + 一串竖招牌，北立面每层灯箱条，西面设备层百叶 + 空调。原创名「EKIMAE TERRACE」"""
    def skin(B, g, k):
        if g.i == B._g5 and k >= 1: return "wall"
        if k == B.nf - 1 and g.n2[0] < -.5: return "louver"
        if k == 1 and g.open: return "tile:1:.88:.86:.82"
        return None
    def ex(B, M, D):
        g, _ = gx(B, -45, 35, (1, 0))
        L = g.L; top_y = B.top - 6.2
        screen(B, M, D, g, L * .5, top_y, 18.0, 10.0, 4)
        screen(B, M, D, g, L * .27, B.lv[3] + .4, 11.0, 6.2, 11)
        screen(B, M, D, g, L * .74, B.lv[4] + 1.2, 11.0, 6.2, 15)
        led_band(B, M, D, [g], top_y - 5.0 - 1.35, .24, .3, col=(.85, .95, 1))
        g8, _ = gx(B, -49, 13, (.7, -.7)); g9, _ = gx(B, -56, 11, (0, -1)); g3, _ = gx(B, -60, 43, (-.8, .6)); g6, _ = gx(B, -46, 17, (.7, -.7))
        tenants(B, M, D, g8, g8.L / 2, [1, 2, 3, 4, 5, 6, 7], w=5.0)
        for i, k in enumerate((1, 3, 5)): blade(B, M, D, g, L - 1.1, B.lv[k] + .5, 6.0, key=("195bl", k), want=["ほぐし処", None, None][i], reuse=True, body=[(.95, .95, .95), (.85, .2, .2), (.15, .15, .17)][i])
        for i, k in enumerate((2, 4)): blade(B, M, D, g9, g9.L - 1.2, B.lv[k] + .6, 5.4, key=("195b9", k), want=["案内 B1", None][i], reuse=True)
        lightbox(B, M, D, g9, g9.L * .45, B.lv[3] + .4, "big", w=7.4, want="mofu 9")
        lightbox(B, M, D, g9, g9.L * .45, B.lv[5] + .6, "wide", w=6.0, want="マンガコスモ")
        floor_strips(B, M, D, g9, [2, 6, 7], w=4.2, gap=.8)
        lightbox(B, M, D, g, L * .1, B.lv[1] + .5, "wide", w=4.6, want="買取ラボ")
        lightbox(B, M, D, g, L * .5, B.lv[1] + .5, "wide", w=4.6, key=("195w2",), reuse=True)
        for k in (1, 2): proj_sign(B, M, D, g6, g6.L / 2, B.lv[k] + 1.0, 1.1, key=("195ps", k))
        decal(B, M, D, g8, g8.L * .3, B.lv[0] + 1.2, .8, -.55, ("195a",), want="薬")
        decal(B, M, D, g, 7.0, B.lv[0] + 1.2, .8, -.55, ("195b",), want="TAX FREE")
        decal(B, M, D, g, 11.0, B.lv[0] + 1.2, .8, -.55, ("195c",), want="モフモバイル アプリ")
        win_decals(B, M, D, g3, [2, 3, 4], prob=.25)
        vneon(M, D, g8, .2, B.lv[1] + .3, B.lv[8], (1, .6, .2)); vneon(M, D, g8, g8.L - .2, B.lv[1] + .3, B.lv[8], (1, .6, .2))
        for k in (2, 4, 6): wall_ac(B, M, D, g3, g3.L * .3, B.lv[k] + .2); wall_ac(B, M, D, g3, g3.L * .7, B.lv[k] + .2)
        downpipe(M, D, g3, .5, B.lv[0], B.top)
        crown_screen(B, M, D, [g3, g9], 2.0, 1.2)
        roof_items(B, M, D, [("stair", (4.5, 3.2, 3.2)), ("tower", (3, 3, 2.5)), ("mech", (5, 2.5, 2.0)), ("ac", (4, 1.2, 1)), ("ac", (3, 1.2, 1)), ("mast", (0, 0, 7)), ("tank", (2.2, 2.2, 2))], seed=3, margin=2.8)
    def pre(B): g, _ = gx(B, -45, 35, (1, 0)); B._g5 = g.i
    return dict(name="EKIMAE TERRACE", type="A", gf=4.5, fh=3.9, bay=2.8, bay_pat=[1.35, 1, 1], skin="rib", skin_fn=skin, pre=pre, wall=(ALU, (.80, .84, .90)), rib_wall=(TILE, (.90, .89, .86)),
                rib_f=(.3, .85), corners=True, corner_mat=(TILE, (.84, .82, .78)), parapet=1.1, parapet_mat=(TILE, (.84, .82, .78)), bands={"wall", "louver", "tile"},
                shop=dict(fascia=1.2, bay=4.2, canopy=.4, decal=0, names=[("wide", "モフモバイル"), ("wide", "ハルカゼ"), ("wide", "あさひな銀行"), ("wide", "いなほ"), ("strip", "B2")]), extra=[ex])


def s248():
    """西北第二排小商业楼：2 层通透店面，上面单窗 + 各层租户灯箱条、竖招牌、窗贴、墙上空调。原创名「NOVA 248」"""
    def skin(B, g, k):
        if k == 1: return "shopup"
        return None
    def ex(B, M, D):
        g1, _ = gx(B, -58, -23, (0, 1)); g4, _ = gx(B, -48, -28, (.7, .7)); g0, _ = gx(B, -64, -33, (-1, 0)); g5, _ = gx(B, -48, -33, (.7, -.7)); g7, _ = gx(B, -54, -40, (.7, -.7))
        screen(B, M, D, g1, g1.L * .5, B.lv[4] + 1.0, 6.0, 3.4, 12)
        blade(B, M, D, g4, .9, B.lv[2] + .3, 5.2, want="案内 3F"); blade(B, M, D, g1, g1.L - 1.0, B.lv[2] + .5, 4.4, want="ひみつ基地")
        tenants(B, M, D, g4, g4.L / 2 + .6, [2, 3, 4, 5], w=4.2)
        lightbox(B, M, D, g5, g5.L / 2, B.lv[1] + .42, "wide", w=4.6, out=.42, want="英会話")
        lightbox(B, M, D, g0, g0.L * .5, B.lv[2] + 1.0, "big", w=10.0, want="NOIR ÉTAGE 冬")
        for j, w in enumerate(("SALE", "新発売")): decal(B, M, D, g1, 2.6 + j * 3.1, B.lv[1] + 1.3, 1.0, .03, ("dc248", j), want=w)
        for k in (2, 3, 4, 5):
            wall_ac(B, M, D, g7, g7.L * .25, B.lv[k] + .3, .9); wall_ac(B, M, D, g5, g5.L * .75, B.lv[k] + .3, .9)
        vneon(M, D, g4, .25, B.lv[1] + .3, B.top, (.4, 1, .8)); vneon(M, D, g4, g4.L - .25, B.lv[1] + .3, B.top, (.4, 1, .8))
        billboard(B, M, D, g4, g4.L / 2, 6.0, "wide", lift=.4, o=-1.8, want="PLAY PALACE")
        # 招牌加密：南面每两跨一块竖招牌（2~5 层）、窗贴、二层门头灯箱条，东南斜面方形突出招牌
        blades_row(B, M, D, g1, [2, 3, 4, 5], every=1, x1=g1.L - 2.5)       # 第三轮：每跨一块
        win_decals(B, M, D, g1, [2, 3, 4, 5], prob=.4); win_decals(B, M, D, g4, [3, 5], prob=.4, seed=1); win_decals(B, M, D, g0, [2, 3, 4], prob=.3, seed=2)
        floor_strips(B, M, D, g5, [2, 3, 4], w=3.6) if g5.L > 4.5 else None
        for k in (2, 4): proj_sign(B, M, D, g4, g4.L - .6, B.lv[k] + 1.2, 1.0, key=("248ps", k))
        pier_posters(B, M, D, g1, prob=.8); pier_posters(B, M, D, g4, prob=.8, seed=1)      # 第三轮：首层墙垛海报
        roof_items(B, M, D, [("stair", (3.5, 2.8, 3)), ("ac", (3, 1.2, 1)), ("tank", (2, 2, 1.8)), ("ac", (2.5, 1.2, 1))], seed=4, avoid=[(-48, -30, 5)])
    return dict(name="NOVA 248", type="B", gf=4.4, fh=3.9, bay=2.6, bay_pat=[1.35, 1, 1], skin="punch", skin_fn=skin, wall=(TILE, (.95, .93, .9)), glass_col=(.95, .97, 1),
                shop=dict(fascia=1.0, bay=4.0, canopy=.5, decal=0, names=[("wide", "NOIR ÉTAGE"), ("wide", "焼肉"), ("strip", "B1"), ("wide", "IRONWAVE")]), corners=False,
                parapet=1.0, parapet_mat=(TILE, (.93, .91, .88)), extra=[ex])


def s33():
    """48 北边的两层小店：拉面店面 + 雨棚 + 竖招牌，二层公寓阳台 + 空调。原创名「KOMOREBI 33」"""
    def ex(B, M, D):
        g, _ = gx(B, -37, -55, (-1, 0)); g2, _ = gx(B, -36, -49.5, (-.42, .91))
        blade(B, M, D, g, 1.6, B.lv[1] + .2, 3.8, want="やきとり")
        lightbox(B, M, D, g2, g2.L / 2, B.lv[1] + .35, "strip", w=4.0, want="2F", key=("33s",))
        decal(B, M, D, g2, 1.2, B.lv[0] + .9, .9, -.55, ("33d",), want="ランチ")
        proj_sign(B, M, D, g2, g2.L - .5, B.lv[1] + .6, 1.0, key=("33ps",))
        win_decals(B, M, D, g, [1], prob=.5, o=.03, fy=.55)
        pier_posters(B, M, D, g, prob=.8); pier_posters(B, M, D, g2, prob=.8, seed=1)        # 第三轮：首层墙垛海报
        roof_items(B, M, D, [("ac", (2.5, 1.2, 1)), ("tank", (1.6, 1.6, 1.5))], seed=5, margin=1.2)
    return dict(name="KOMOREBI 33", type="B", fp=FP[33], gf=4.5, fh=3.4, bay=2.6, skin="res", wall=(PANEL, (.93, .86, .78)), ac=.6, balc=.9,
                shop=dict(fascia=1.0, bay=3.6, canopy=.8, decal=0, frame=T_WOOD, names=[("wide", "かざぐるま"), ("strip", "1F ベーカリー")]), parapet=1.0,
                parapet_mat=(PANEL, (.92, .85, .76)), extra=[ex])


def s9():
    """东南站侧长条低层：一排店面朝广场，上面带形窗 + 灯箱条，屋顶大广告架朝路口。原创名「HACHI ARCADE」"""
    def ex(B, M, D):
        g0, _ = gx(B, 45, 40, (-1, 0)); g11, _ = gx(B, 50, 21, (0, -1)); g9, _ = gx(B, 64, 52.5, (0, -1))
        tenants(B, M, D, g0, 7.0, [1, 2], w=6.0)
        lightbox(B, M, D, g0, 30, B.lv[1] + .5, "big", w=8.0, want="なぎさライン")
        lightbox(B, M, D, g0, 17, B.lv[2] + .3, "wide", w=6.0, want="サウンドポケット")
        blade(B, M, D, g0, 2.0, B.lv[1] + .5, 4.4, want="ほろよい")
        billboard(B, M, D, g11, g11.L / 2, 10.0, "big", lift=.5, o=-2.0, want="STARLIGHT")
        billboard(B, M, D, g0, 18, 12.0, "big", lift=.5, o=-2.0, want="白桃")
        decal(B, M, D, g11, 2.0, B.lv[0] + 1.3, .9, -.55, ("9a",), want="タクシー")
        decal(B, M, D, g9, 3.0, B.lv[0] + 1.3, .9, -.55, ("9b",), want="コインロッカー")
        for x in (8, 20.4, 32): downpipe(M, D, g0, x, B.lv[1], B.top + B.ph)
        blades_row(B, M, D, g0, [1, 2], every=1, x0=4, x1=g0.L - 4, skip=[(25.3, 34.7), (13.3, 20.7)])       # 第三轮：每跨一块；两块贴墙大广告前面空出来
        pier_posters(B, M, D, g0, prob=.7); pier_posters(B, M, D, g11, prob=.7, seed=1)
        floor_strips(B, M, D, g11, [1, 2], w=4.4, gap=1.0)
        win_decals(B, M, D, g0, [1, 2], prob=.35, o=-.24)
        for k, x in ((1, 12.0), (2, 26.0)): proj_sign(B, M, D, g0, x, B.lv[k] + 1.0, 1.0, key=("9ps", k))
        roof_items(B, M, D, [("ac", (4, 1.2, 1)), ("ac", (3, 1.2, 1)), ("ac", (3, 1.2, 1)), ("mech", (4, 2.2, 1.8)), ("stair", (3.5, 3, 3))], seed=6, avoid=[(48, 24, 7), (47, 43, 8)])
    return dict(name="HACHI ARCADE", type="B", fp=FP[9], gf=4.4, fh=3.6, bay=3.0, bay_pat=[1.4, 1, 1, 1], skin="rib", wall=(PANEL, (.9, .9, .88)), rib_wall=(PANEL, (.88, .9, .92)), rib_f=(.34, .84),
                focus=(30, 10), shop=dict(fascia=1.1, bay=4.4, canopy=.55, decal=0, names=[("wide", "ひなた屋"), ("wide", "ティーポム"), ("wide", "波千鳥"), ("wide", "ことのは"), ("strip", "1F どんぶり")]),
                parapet=1.0, parapet_mat=(PANEL, (.9, .9, .88)), extra=[ex])


def s161():
    """西南后排大型电器卖场：红白外墙，满墙横灯条（红 / 黄），顶上大招牌。原创名「GIGADEN」（图集 wide 13 ギガデン）"""
    def ex(B, M, D):
        g0, _ = gx(B, -92, 12.5, (0, -1))
        lightbox(B, M, D, g0, g0.L / 2, B.lv[B.nf - 2] + .6, "wide", w=7.6, body=(.85, .1, .1), want="ギガデン")
        if D:   # 无字的红黄灯条：每层一条，像电器城那样满墙
            for k in range(1, B.nf - 2):
                col = (1, .85, .1) if k % 2 else (1, .25, .2)
                box(M, g0.pt(g0.L / 2, B.lv[k] + .5, 0), g0.N, g0.L - 1.2, .7, .25, FLAT, (.9, .9, .9), "lrtu")
                M.face([g0.pt(.6, B.lv[k] + .5, .25), g0.pt(g0.L - .6, B.lv[k] + .5, .25), g0.pt(g0.L - .6, B.lv[k] + 1.2, .25), g0.pt(.6, B.lv[k] + 1.2, .25)], [[0, 0]] * 4, GLOW, col, 1.0, n=g0.N)
        else:
            for k in range(1, B.nf - 2): M.face([g0.pt(.6, B.lv[k] + .5, .12), g0.pt(g0.L - .6, B.lv[k] + .5, .12), g0.pt(g0.L - .6, B.lv[k] + 1.2, .12), g0.pt(.6, B.lv[k] + 1.2, .12)], [[0, 0]] * 4, GLOW, (1, .85, .1) if k % 2 else (1, .25, .2), 1.0, n=g0.N)
        blades_row(B, M, D, g0, [1, 2, 3], every=2, x0=1.0)       # 第三轮：每 2 跨一块
        roof_items(B, M, D, [("mech", (4, 2.4, 2)), ("ac", (3, 1.2, 1))], seed=7, avoid=[(-92, 14, 5)])
    return dict(name="GIGADEN", type="B", gf=4.5, fh=4.0, bay=3.0, skin="wall", wall=(PANEL, (.86, .2, .18)), party=(CONC, (.8, .78, .76)),
                shop=dict(fascia=1.0, bay=4.5, canopy=0, decal=0, fascia_col=(.95, .85, .1), names=[]), parapet=1.0, parapet_mat=(PANEL, (.95, .95, .95)),
                bands={"wall"}, band_strip=T_COPING, extra=[ex])


def s34():
    """北面百货楼：暖米色石材 + 竖向细长窗，东立面高处一块大幅电影广告，南面一块动画广告。原创名「SAKURA DEPT.」"""
    def ex(B, M, D):
        g6, _ = gx(B, 5, -70, (1, 0)); g3, _ = gx(B, -33, -63, (-.22, .97)); g0, _ = gx(B, -46, -90, (-1, 0)); g8, _ = gx(B, -3, -99, (.22, -.97))
        lightbox(B, M, D, g6, g6.L * .25, B.lv[4] + .4, "big", w=14.0, want="蒼穹")
        lightbox(B, M, D, g3, g3.L / 2, B.lv[2] + .6, "big", w=9.0, want="ネオンブレイカー")
        lightbox(B, M, D, g6, g6.L * .62, B.lv[B.nf - 1] + .6, "wide", w=8.0, want="シネマ", body=(.2, .18, .15))
        decal(B, M, D, g6, 3.0, B.lv[0] + 1.2, .8, -.55, ("34a",), want="ATM")
        decal(B, M, D, g6, 9.0, B.lv[0] + 1.2, .8, -.55, ("34b",), want="フロアガイド")
        blades_row(B, M, D, g6, [2, 3], every=3, h=2 * B.fh - .6, x0=g6.L * .45)
        blades_row(B, M, D, g3, [3, 4], every=4, h=2 * B.fh - .6, phase=1)
        roof_items(B, M, D, [("stair", (6, 4, 3.6)), ("stair", (4, 3, 3.2)), ("tower", (3.5, 3.5, 2.8)), ("tower", (3.5, 3.5, 2.8)), ("mech", (6, 3, 2.2)), ("mech", (5, 2.5, 2)),
                              ("ac", (5, 1.2, 1)), ("ac", (4, 1.2, 1)), ("tank", (2.6, 2.6, 2.4)), ("skylight", (8, 4, 1.0)), ("mast", (0, 0, 10))], seed=8)
    def skin(B, g, k):
        if not g.open: return None
        if k == 1 and g.n2[0] > .6: return "shopup"          # 东面二层通高橱窗
        if k == B.nf - 1: return "cw"                         # 顶层餐厅层：一圈玻璃
        return None
    return dict(name="SAKURA DEPT.", type="A", fp=FP[34], gf=5.6, fh=4.0, bay=3.4, bay_pat=[1.6, 1, 1, 1], skin="slit", skin_fn=skin, bands={"slit", "cw", "wall"}, wall=(STONE, (.95, .9, .82)), punch_wall=(STONE, (.95, .9, .82)),
                glass_col=(.85, .9, .95), corners=True, corner_mat=(STONE, (.9, .85, .77)), focus=(5, -60),
                shop=dict(fascia=1.3, bay=5.4, frame=T_GOLD, canopy=.25, decal=0, fascia_col=(.24, .2, .16), names=[("wide", "FLEUR")]),
                parapet=1.2, parapet_mat=(STONE, (.92, .87, .79)), band_strip=T_STEP, extra=[ex])


def s216():
    """西北后排写字楼：深灰金属板 + 带形窗，各层诊所 / 事务所灯箱。原创名「KITE TOWER」"""
    def ex(B, M, D):
        g8, _ = gx(B, -79, -35, (1, 0)); g6, _ = gx(B, -88, -22.5, (0, 1))
        tenants(B, M, D, g8, 4.0, [2, 3, 4, 5, 6, 7], w=4.8, body=(.1, .1, .12))
        blades_row(B, M, D, g8, [1, 2, 3, 4], every=2, x0=8.0)
        win_decals(B, M, D, g6, [1, 2, 3], prob=.3)
        lightbox(B, M, D, g6, g6.L * .5, B.lv[4] + .4, "wide", w=6.0, want="ことり内科")
        decal(B, M, D, g6, 2.0, B.lv[0] + 1.3, .9, -.55, ("216p",), want="P 駐車場")
        roof_items(B, M, D, [("stair", (5, 3.5, 3.4)), ("tower", (3, 3, 2.6)), ("mech", (4.5, 2.5, 2)), ("ac", (4, 1.2, 1)), ("dish", (1.6, 0, 0)), ("mast", (0, 0, 8))], seed=9)
    return dict(name="KITE TOWER", type="C", gf=4.5, fh=3.7, bay=3.0, bay_pat=[1.5, 1, 1, 1], skin="rib", wall=(STONE, (.93, .91, .87)), rib_wall=(ALU, (.88, .90, .93)), rib_f=(.36, .82),
                glass_col=(.84, .9, .97), corners=True, corner_mat=(METAL, (.46, .48, .52)), focus=(-60, -30),
                shop=dict(fascia=.9, bay=5.0, canopy=.2, decal=0, names=[("wide", "ひだまり"), ("wide", "歯科")]), parapet=1.1, parapet_mat=(ALU, (.86, .88, .9)), extra=[ex])


def s4():
    """东北后排：蓝灰幕墙酒店 + 楼层线 + 竖框。原创名「HOTEL AZUR GATE」（图集 wide 15）"""
    def ex(B, M, D):
        g1, _ = gx(B, 36, -71, (0, 1)); g0, _ = gx(B, 33, -76, (-1, 0))
        name_box(B, M, D, g1, g1.L / 2, h=1.6, want="AZUR")
        roof_items(B, M, D, [("stair", (4, 3, 3.2)), ("mech", (4, 2.2, 2)), ("ac", (3, 1.2, 1))], seed=10, margin=1.6)
    return dict(name="HOTEL AZUR GATE", type="C", gf=4.5, fh=3.7, bay=2.7, bay_pat=[1, 1, .55], skin="cw", wall=(ALU, (.80, .86, .93)), glass_col=(.82, .9, 1.0), fins=dict(strip=T_ALU, w=.14, d=.4, every=1, major=3, major_d=2.0, major_strip=T_DARK),
                band_out=.28, band_strip=T_ALU, shop=dict(fascia=.9, bay=4.0, canopy=0, decal=0, frame=T_GOLD, names=[]), parapet=1.0, parapet_mat=(ALU, (.78, .84, .92)), extra=[ex])


def s84():
    """东北后排：银色铝板带形窗 + 深色竖向线条，旅馆竖招牌。原创名「NORTH LINE 84」"""
    def ex(B, M, D):
        g0, _ = gx(B, 36, -88, (-1, 0))
        blade(B, M, D, g0, g0.L * .25, B.lv[2] + .4, 5.6, want="ビジネスホテル")
        roof_items(B, M, D, [("stair", (4, 3, 3.2)), ("tower", (2.8, 2.8, 2.4)), ("ac", (3, 1.2, 1))], seed=11, margin=1.6)
    return dict(name="NORTH LINE 84", type="C", gf=4.5, fh=3.85, bay=2.7, bay_pat=[1, 1, 1.45], skin="rib", wall=(TILE, (.96, .95, .92)), rib_wall=(TILE, (.96, .95, .92)), rib_f=(.3, .88),
                fins=dict(strip=T_DARK, w=.2, d=.35, every=1, on={"rib"}), corners=True, corner_mat=(METAL, (.35, .36, .4)),
                shop=dict(fascia=.9, bay=4.6, canopy=.3, decal=0, names=[]), parapet=1.0, parapet_mat=(ALU, (.8, .82, .85)), extra=[ex])


# ---------------------------------------------------------------- 小亭子：地铁口 / 岗亭 / 售票亭
def kiosk_subway(open_dir):
    def custom(B, M, D):
        top = B.top; y0 = B.lv[0]; gv = [g for g in B.segs]; P = B.poly
        ge = max(gv, key=lambda g: g.n2 @ np.asarray(open_dir))         # 入口那头
        for g in gv:
            if g is ge:   # 入口：里面是有灯的楼梯间（浅色墙往里渐暗、天花灯带、往下的台阶和扶手），不是黑洞
                din = max(1.5, max(float((g.a - q) @ g.n2) for q in P) - .3); yb = y0 - 2.8; yt = top - .55; xl, xr = .12, g.L - .12
                ns = 14; st = (din - .7) / ns
                # 楼梯间里面有灯：墙和天花用自发光纯色（201），白天夜里都不会是一块黑；越往里越暗
                M.face([g.pt(xl, yb, -din), g.pt(xr, yb, -din), g.pt(xr, yt, -din), g.pt(xl, yt, -din)], [[0, 0]] * 4, GLOW, (.20, .21, .23), 1.0, n=g.N)
                for xa, nn in ((xl, g.T), (xr, -g.T)):
                    for f0, f1, c in ((0, .5, (.36, .37, .39)), (.5, 1, (.25, .26, .28))):    # 12-17 集成：夜里原值偏白，再降一档
                        p0, p1 = g.pt(xa, yb, -din * f0), g.pt(xa, yb, -din * f1)
                        M.face([p0, p1, p1 + UP * (yt - yb), p0 + UP * (yt - yb)], [[0, 0]] * 4, GLOW, c, 1.0, n=nn)
                M.face([g.pt(xl, yt, 0), g.pt(xr, yt, 0), g.pt(xr, yt, -din), g.pt(xl, yt, -din)], [[0, 0]] * 4, GLOW, (.40, .40, .39), 1.0, n=-UP)
                for x0_, x1_ in ((0, xl), (xr, g.L)): B.tq(M, g, x0_, x1_, B.base, yt, 0, ALU, (.85, .86, .88))
                M.face([g.pt(xl, y0 + .02, 0), g.pt(xr, y0 + .02, 0), g.pt(xr, y0 + .02, -.7), g.pt(xl, y0 + .02, -.7)], [[0, strip_v(T_HAZ, False)], [g.L, strip_v(T_HAZ, False)], [g.L, strip_v(T_HAZ, True)], [0, strip_v(T_HAZ, True)]], TRIM, WHITE, 1.0, n=UP)
                for j in range(ns):   # 台阶：踏面 + 踢面
                    oa, ob = -.7 - j * st, -.7 - (j + 1) * st; yy = y0 - (j + 1) * (2.8 / ns)
                    M.face([g.pt(xl, yy, oa), g.pt(xr, yy, oa), g.pt(xr, yy, ob), g.pt(xl, yy, ob)], [[0, strip_v(T_STEP, False)], [g.L, strip_v(T_STEP, False)], [g.L, strip_v(T_STEP, True)], [0, strip_v(T_STEP, True)]], TRIM, WHITE, max(.4, 1 - j * .04), n=UP)
                    M.face([g.pt(xl, yy, oa), g.pt(xr, yy, oa), g.pt(xr, yy + 2.8 / ns, oa), g.pt(xl, yy + 2.8 / ns, oa)], [[0, 0]] * 4, FLAT, (.6, .6, .62), max(.35, .9 - j * .04), n=g.N)
                if D:
                    for xa in (xl + .12, xr - .12): bar(M, g.pt(xa, y0 + .9, -.3), g.pt(xa, yb + .9, -din), g.T, .06, .06, TRIM, WHITE, T_STEEL)
                    bar(M, g.pt(g.L / 2 - .8, yt - .04, -.3), g.pt(g.L / 2 + .8, yt - .04, -.3), UP, .08, .08, GLOW, (1, .98, .92), ends=False)
                    bar(M, g.pt(g.L / 2, yt - .04, -.6), g.pt(g.L / 2, yt - .04, -din + .2), g.T, .1, .06, GLOW, (1, .98, .92), ends=False)
                B.tq(M, g, 0, g.L, yt, top, 0, ALU, (.85, .86, .88))
                M.face([g.pt(.5, yt + .08, .02), g.pt(g.L - .5, yt + .08, .02), g.pt(g.L - .5, yt + .18, .02), g.pt(.5, yt + .18, .02)], [[0, 0]] * 4, GLOW, (.2, .75, .45), 1.0, n=g.N)
                continue
            s_ = B.tq; s_(M, g, 0, g.L, B.base, y0 + 1.0, 0, STONE, (.78, .76, .73), ao=(.8, .8, 1, 1))
            B.cq(M, g, 0, g.L, y0 + 1.0, top - .55, 0, CW, 0, col=(.9, .95, 1.0), bw=1.4)
            B.tq(M, g, 0, g.L, top - .55, top, 0, ALU, (.85, .86, .88))
            if D:
                for k in range(int(g.L / 1.4) + 1): x = min(g.L - .05, max(.05, k * g.L / max(1, int(g.L / 1.4)))); bar(M, g.pt(x, y0 + 1.0, .03), g.pt(x, top - .55, .03), g.T, .06, .06, TRIM, WHITE, T_ALU, ends=False)
        # 顶：挑出 0.35 的薄板
        for g in gv: B.band(M, g, top - .25, top, .35, -.0, strip=T_COPING)
        B.roof(M, D, B.poly, top)
        g = max(gv, key=lambda g: g.L)
        # 入口上方的方牌（站名 / 线路标）立在顶上
        c = B.take(("subsign",), "sq", "地下鉄") if B.b == 269 else None
        if c is not None:
            p = ge.pt(ge.L / 2, top, -.3); box(M, p, ge.N, .12, 1.0, .12, FLAT, (.3, .3, .32), "flrtb")
            sign_face(M, ge.pt(ge.L / 2 - .45, top + .95, -.18), ge.N, .9, .9, c, SIGN)
            sign_face(M, ge.pt(ge.L / 2 + .45, top + .95, -.42), -ge.N, .9, .9, c, SIGN)
            box(M, ge.pt(ge.L / 2, top + .9, -.4), ge.N, 1.0, 1.0, .2, FLAT, (.2, .2, .22), "lrtu")
    return custom


def kiosk_box(kind):
    """岗亭 / 售票亭 / 花店：实墙 + 窗 + 雨棚 + 店招"""
    def custom(B, M, D):
        top = B.top; y0 = B.lv[0]; gv = B.segs; wl, wc = B.wall; g_main = max(gv, key=lambda g: g.L * (1 + g.n2 @ (CROSS - B.poly.mean(0)) / np.linalg.norm(CROSS - B.poly.mean(0))))
        for g in gv:
            B.tq(M, g, 0, g.L, B.base, y0 + .9, 0, wl, tuple(np.array(wc) * .92), ao=(.8, .8, 1, 1))
            if g.L > 2.0: B.cq(M, g, 0, g.L, y0 + .9, top - .7, 0, SHOP if g is g_main and kind != "koban" else PUNCH, 0, .25, .9, bw=max(1.6, g.L / max(1, round(g.L / 2.4))))
            else: B.tq(M, g, 0, g.L, y0 + .9, top - .7, 0, wl, wc)
            B.tq(M, g, 0, g.L, top - .7, top, 0, wl, wc)
            B.band(M, g, top - .12, top, .25 if D else .15, strip=T_COPING)
        B.roof(M, D, B.poly, top)
        if kind == "koban":
            g = g_main; c = B.take(("kb",), "sq", "交番")
            if c is not None: sign_face(M, g.pt(g.L / 2 - .45, top - .62, .05), g.N, .9, .9, c, SIGN)
            if D:
                prism(M, *(B.poly.mean(0)), top, top + .5, .12, 6, FLAT, (.5, .5, .5)); prism(M, *(B.poly.mean(0)), top + .5, top + .8, .22, 8, GLOW, (1, .15, .1))
                box(M, g.pt(g.L / 2, top - .85, 0), g.N, g.L - .6, .1, 1.0, TRIM, WHITE, "flrtu", "strip", strip=T_CANOPY)
        else:
            g = g_main
            if kind == "flower": lightbox(B, M, D, g, g.L / 2, top - .66, "strip", w=min(4.4, g.L - .8), out=.1, want="1F 花屋")
            else: lightbox(B, M, D, g, g.L / 2, top - .62, "wide", w=min(2.4, g.L - .6), out=.1, want="クレープ")
            if D: box(M, g.pt(g.L / 2, top - .95, 0), g.N, g.L - .4, .1, 1.1, TRIM, WHITE, "flrtu", "strip", strip=T_CANOPY)
            gs = [h for h in gv if h is not g and h.L > 2]
            if gs and kind == "flower": decal(B, M, D, gs[0], gs[0].L / 2, y0 + 1.3, .8, .03, ("kd", B.b), want="路上喫煙")
        if D: B.ac(M, gv[-1].pt(gv[-1].L / 2, y0 + .1, 0), gv[-1].N, 1.0)
    return custom


def s_kiosk(b):
    n = {265: ("METRO EXIT A", kiosk_subway((-1, 0))), 269: ("METRO EXIT B", kiosk_subway((1, 0))), 266: ("街角案内所", kiosk_box("koban")),
         267: ("CREPE STAND", kiosk_box("crepe")), 270: ("FLOWER STAND", kiosk_box("flower"))}[b]
    wall = {266: (TILE, (.92, .9, .86)), 267: (PANEL, (.3, .5, .75)), 270: (PANEL, (.35, .6, .4))}.get(b, (ALU, WHITE))
    return dict(name=n[0], type="K", fp=FP.get(b, {}), gf=3.6, custom=n[1], wall=wall, parapet=0.0)


# ---------------------------------------------------------------- 63 天际线超高层
def s63():
    """东南远处 · 站上方超高层：裙楼 + 三段退台 + 斜切顶冠 + 竖向细肋玻璃 + 顶上观景台。原创名「SKYLINE GATE」"""
    def custom(B, M, D):
        S = B.S; P0 = B.poly.copy(); top = B.top
        tiers = [(0, 0.0, None), (B.lv[4], 2.5, None), (B.lv[24], 6.0, None), (B.lv[40], 10.0, "crown")]
        glass = [(.86, .93, 1.0), (.86, .93, 1.0), (.80, .90, 1.0), (.90, .96, 1.0)]
        B._mech = {B.lv.index(t[0]) - 1 for t in tiers[2:]}
        # 裙楼 0~3 层（站房，西侧贴着站）
        for ti, (ys, ins, tag) in enumerate(tiers):
            k0 = 0 if ti == 0 else B.lv.index(ys); k1 = B.lv.index(tiers[ti + 1][0]) if ti + 1 < len(tiers) else B.nf
            B.set_poly(orient(offset(P0, -ins)), keep_open=ti > 0); S["glass_col"] = glass[ti]
            if ti == len(tiers) - 1:
                kc = B.lv.index(min(B.lv, key=lambda v: abs(v - (top - 26)))); B.facades(M, D, k0, kc, ytop=B.lv[kc] - B.ph)
                crown(B, M, D, B.lv[kc], top)
            else:
                yt = B.lv[k1]; B.facades(M, D, k0, k1, ytop=yt - B.ph)
                # 退台：外圈到下一圈之间的平台 + 栏杆
                Pn = orient(offset(P0, -tiers[ti + 1][1]))
                terrace(B, M, D, B.poly, Pn, yt)
        B.set_poly(P0)

    def terrace(B, M, D, Po, Pi, y):
        """退台平台：外圈 Po、内圈 Pi 之间铺屋面，外沿一圈压顶 + 玻璃栏板"""
        n = len(Po)
        for i in range(n):
            a, b, c, d = Po[i], Po[(i + 1) % n], Pi[(i + 1) % n], Pi[i]
            M.face([V(a[0], y, a[1]), V(b[0], y, b[1]), V(c[0], y, c[1]), V(d[0], y, d[1])], [[a[0] / 8, a[1] / 8], [b[0] / 8, b[1] / 8], [c[0] / 8, c[1] / 8], [d[0] / 8, d[1] / 8]], ROOFL, (.8, .8, .8), 1.0, n=UP)
        for g in B.segs: B.band(M, g, y - .5, y, .3, 0, strip=T_COPING)
        rail_ring(B, M, D, offset(Po, -.25), y, 1.2, posts=False)

    def crown(B, M, D, yc, top):
        """斜切顶冠：朝西南、东南两面往里斜 7 米；顶上观景台（玻璃栏板 + 外挑 1.2 米的钢檐）"""
        P = B.poly; t, nn, L = edge_n(P); ins = np.array([7.0 if (v @ np.array([-.37, -.93]) > .8 or v @ np.array([.93, -.37]) > .8) else 0.0 for v in nn])
        Q = []
        for i in range(len(P)):
            j = i - 1; pa = P[j] - nn[j] * ins[j]; pb = P[i] - nn[i] * ins[i]
            Q.append(pb if abs(t[j][0] * t[i][1] - t[j][1] * t[i][0]) < .05 else line_x(pa, t[j], pb, t[i]))
        Q = np.array(Q); n = len(P); hh = top - yc; nfl = max(1, int(round(hh / 3.8)))
        for i in range(n):
            a, b, c, d = P[i], P[(i + 1) % n], Q[(i + 1) % n], Q[i]; Lb = float(np.hypot(*(b - a))); Lt = float(np.hypot(*(c - d)))
            pts = [V(a[0], yc, a[1]), V(b[0], yc, b[1]), V(c[0], top, c[1]), V(d[0], top, d[1])]
            off0 = (d - a) @ t[i]; bw = 1.6
            nrm = np.cross(pts[1] - pts[0], pts[3] - pts[0]); nrm /= np.linalg.norm(nrm)
            M.face(pts, [[0, cell_v(0, 0) * nfl], [Lb / bw, cell_v(0, 0) * nfl], [(off0 + Lt) / bw, 0], [off0 / bw, 0]] if V_IMG else [[0, 0], [Lb / bw, 0], [(off0 + Lt) / bw, nfl], [off0 / bw, nfl]], CW, (.85, .92, 1.0), 1.0, n=nrm)
        # 顶：屋面 + 外挑钢檐 + 观景台栏杆 + 顶上发光线
        for tt in earclip(Q):
            pts = [V(Q[k][0], top, Q[k][1]) for k in tt]; M.face(pts, [[p[0] / 8, p[2] / 8] for p in pts], ROOFL, (.8, .8, .8), 1.0, n=UP)
        Qo = offset(Q, 1.2); Qi = Q
        for i in range(n):
            a, b, c, d = Qo[i], Qo[(i + 1) % n], Qi[(i + 1) % n], Qi[i]
            for y, up in ((top + .05, True), (top - .45, False)):
                M.face([V(a[0], y, a[1]), V(b[0], y, b[1]), V(c[0], y, c[1]), V(d[0], y, d[1])], [[0, 0]] * 4, FLAT, (.85, .86, .88) if up else (.45, .46, .5), 1.0, n=UP if up else -UP)
            ab = b - a; Lq = float(np.hypot(*ab)); tq_ = ab / Lq; nq = V(-tq_[1], 0, tq_[0])
            M.face([V(a[0], top - .45, a[1]), V(b[0], top - .45, b[1]), V(b[0], top + .05, b[1]), V(a[0], top + .05, a[1])], [[0, strip_v(T_LED, False)], [Lq, strip_v(T_LED, False)], [Lq, strip_v(T_LED, True)], [0, strip_v(T_LED, True)]], TRIM, WHITE, 1.0, n=nq)
        rail_ring(B, M, D, offset(Qo, -.15), top + .05, 1.3, posts=D)
        Qg = offset(Qo, .02)
        for i in range(n):      # 观景台檐口下沿一圈灯（夜里勾出天际线）
            a, b = Qg[i], Qg[(i + 1) % n]; bar(M, V(a[0], top - .55, a[1]), V(b[0], top - .55, b[1]), UP, .1, .1, GLOW, (.75, .9, 1), ends=False)
        for i in range(n):      # 斜切顶冠的棱线：竖向灯条
            sd = P[i] - P.mean(0); sd = V(-sd[1], 0, sd[0])
            bar(M, V(P[i][0], yc, P[i][1]), V(Q[i][0], top - .5, Q[i][1]), sd, .16, .16, GLOW, (.85, .93, 1), ends=False)
        if D:
            c0 = Q.mean(0); box(M, V(c0[0], top, c0[1]), V(1, 0, 0), 14, 4.0, 10, ALU, (.85, .87, .9), "fblr"); box(M, V(c0[0], top, c0[1]), V(1, 0, 0), 14, 4.0, 10, ROOFL, (.7, .7, .7), "t")
            bar(M, V(c0[0] + 4, top + 4, c0[1] + 4), V(c0[0] + 4, top + 16, c0[1] + 4), V(1, 0, 0), .3, .3, FLAT, (.8, .8, .82)); bar(M, V(c0[0] + 4, top + 16, c0[1] + 4), V(c0[0] + 4, top + 16.6, c0[1] + 4), V(1, 0, 0), .2, .2, GLOW, (1, .25, .2))
    def skin(B, g, k):
        if k == 0: return None
        if k < 4: return "rib"
        if k in getattr(B, "_mech", ()): return "louver"
        return "cw"
    return dict(name="SKYLINE GATE", type="E", fp=FP[63], gf=4.5, fh=3.8, bay=3.0, skin="cw", skin_fn=skin, custom=custom, wall=(ALU, (.90, .92, .95)), rib_wall=(STONE, (.94, .94, .93)),
                glass_col=(.86, .93, 1.0), louver_col=(.80, .82, .86), fins=dict(strip=T_ALU, w=.1, d=.35, every=2, major=4, major_d=2.6, major_w=2.0), band_out=.12, bands={"rib", "louver"},
                shop=dict(fascia=1.2, bay=4.4, canopy=.3, signs=.0, decal=0),
                parapet=1.2, parapet_mat=(ALU, (.82, .85, .88)))


SPECS = {48: s48, 32: s32, 195: s195, 248: s248, 33: s33, 9: s9, 161: s161, 34: s34, 216: s216, 4: s4, 84: s84, 63: s63}


def spec(b):
    if b in (265, 266, 267, 269, 270): return s_kiosk(b)
    S = SPECS[b](); S.setdefault("fp", FP.get(b, {})); return S
