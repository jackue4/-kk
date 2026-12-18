"""MC-01 樱丘街区 · 临街店铺和小商业楼（12 种）。build(名, seed) -> {"main": G, "det": G}；CATALOG = {名: {"w": 面宽, "d": 进深}}。
   原点 = 地块临街边线中点，地块 x ∈ [−w/2, w/2]、z ∈ [−d, 0]，正面 +z，y=0 = 步道。伸出 z=0 的只有 2.5 米以上的檐 / 棚 / 招牌（≤ 1.2）和矮台阶、花槽、立牌（≤ 0.7）。
   main = 体块 + 门脸洞口 + 店里真空间 + 屋顶 + 招牌面 + 碰撞；det = 近景件（格门、椽子、檐沟、管线、陈列、绿植）。
   一栋的写法：S 类给「墙盒（带窗洞）/ 店内空间 / 坡屋顶 / 平屋顶 / 雨棚 / 格门 / 管线 / 陈列」这些零件，每家店各自拼，不共用一个模板。"""
import numpy as np
from kit import *
import atlas

CATALOG = {"shop_ramen": {"w": 6.4, "d": 11.0}, "shop_cafe": {"w": 8.4, "d": 12.0}, "shop_bakery": {"w": 7.0, "d": 11.0}, "shop_florist": {"w": 5.6, "d": 10.0}, "shop_books": {"w": 6.2, "d": 11.0},
           "shop_izakaya": {"w": 6.6, "d": 10.5}, "shop_barber": {"w": 5.4, "d": 10.0}, "shop_laundry": {"w": 9.2, "d": 11.0}, "shop_sweets": {"w": 9.0, "d": 13.0}, "shop_record": {"w": 5.0, "d": 10.5},
           "biz_mixed": {"w": 6.4, "d": 12.0}, "biz_glass": {"w": 11.0, "d": 13.5}}

X = V(1, 0, 0); Z = V(0, 0, 1); HP = np.pi / 2
FY = .12                                                      # 店里地面
RAFT = C(.52, .35, .25); IRON = C(.20, .20, .23); ALU = C(.80, .82, .84); BRONZE = C(.27, .23, .21); INK = C(.10, .09, .10)
LEAF_LO = C(.17, .28, .10); LEAF_HI = C(.55, .72, .33)


def E(c, e): c = np.array(c, float); c[3] = 1 - e; return c
def up1(c, k): return np.clip(dim(c, k), 0, 1)
def crop(r, have, want):
    """图集格子裁到想要的宽高比（居中）"""
    x0, y0, x1, y1 = r
    if want < have: k = want / have / 2; m = (x0 + x1) / 2; return (m - (x1 - x0) * k, y0, m + (x1 - x0) * k, y1)
    k = have / want / 2; m = (y0 + y1) / 2; return (x0, m - (y1 - y0) * k, x1, m + (y1 - y0) * k)


# ================================================================ 小零件（只往给进来的 g 里加面）
def vbar(g, p, w, h, t, c, u=X, n=Z, layer=FLAT, back=False):
    """竖条：正面 + 两侧。p = 左下角（贴着的那层面上），凸出 t"""
    p = np.asarray(p, float); f = p + n * t; g.face(f, u, w, h, n, layer, dim(c, .86), c); g.slab(p, f, f + UP * h, p + UP * h, layer, dim(c, .62), dim(c, .72), n=-u); q = p + u * w; e = f + u * w; g.slab(q, e, e + UP * h, q + UP * h, layer, dim(c, .72), dim(c, .84), n=u)
    if back: g.face(p + u * w, -u, w, h, -n, layer, dim(c, .7))


def hbar(g, p, w, h, t, c, u=X, n=Z, layer=FLAT, ends=False):
    """横条：正面 + 上亮边 + 下暗边"""
    p = np.asarray(p, float); f = p + n * t; wface(g, f, u, n, w, h, layer, dim(c, .94), c) if layer == WOOD else g.face(f, u, w, h, n, layer, dim(c, .94), c); a = UP * h; W = u * w
    g.slab(p + a, f + a, f + W + a, p + W + a, layer, up1(c, 1.14), n=UP); g.slab(p, f, f + W, p + W, layer, dim(c, .5), n=-UP)
    if ends: g.slab(p, f, f + a, p + a, layer, dim(c, .7), n=-u); g.slab(p + W, f + W, f + W + a, p + W + a, layer, dim(c, .8), n=u)


def disc(g, c, n, r, col, k=10, hi=None, rot=0.0):
    c = np.asarray(c, float); n = np.asarray(n, float); n = n / np.linalg.norm(n); a = np.cross(UP, n); a = X if np.linalg.norm(a) < .1 else a / np.linalg.norm(a); b = np.cross(n, a); t = np.arange(k) * 2 * np.pi / k + rot; P = c + (np.cos(t)[:, None] * a + np.sin(t)[:, None] * b) * r; f = lambda i: mix(col, col if hi is None else hi, .5 + .5 * np.sin(t[i % k]))
    for i in range(1, k - 1, 2): j = min(i + 2, k) % k; g.raw([P[0][None], P[i][None], P[i + 1][None], P[j][None]], [n[None]] * 4, [f(0)[None], f(i)[None], f(i + 1)[None], f(j)[None]])


def wface(g, o, u, n, w, h, layer, lo, hi, v0=0.0):
    """木纹贴图的纹路是竖的：横放的板子把 UV 转 90°，纹路顺着板走"""
    o = np.asarray(o, float); k = 1 / span(layer); a = o @ u * k; g.quads(o, o + u * w, o + u * w + UP * h, o + UP * h, n, layer, (v0, a), (v0, a + w * k), (v0 + h * k, a + w * k), (v0 + h * k, a), lo, hi)


def lap(g, o, u, n, w, h, c, step=.22, out=.065, layer=WOOD, half=None):
    """真的一片压一片的横鱼鳞板：下沿翘出来一道亮边，上头一条被上一块压出来的黑缝。half(y) 给了就按山墙斜边收（w 取中线两侧）"""
    o = np.asarray(o, float); k = max(1, round(h / step)); st = h / k; rng = np.random.default_rng(7); sp = 1 / span(layer); nn = n * .985 + UP * .17; sl = (out - .012) / st
    for i in range(k):
        y0, y1 = i * st, (i + 1) * st; c0, c1 = ((0, w), (0, w)) if half is None else tuple((w / 2 - half(y), w / 2 + half(y)) for y in (y0, min(y1, h - 1e-3))); P = lambda x, y: o + u * x + UP * y + n * (out - (y - y0) * sl); cc = dim(c, rng.uniform(.90, 1.06)); v = rng.uniform(0, 1); q = lambda x, y: (v + y * sp, x * sp); t = .80; ym = y0 + st * t; m = tuple(a * (1 - t) + b * t for a, b in zip(c0, c1)); ye = y0 + .022; e = tuple(a * .9 + b * .1 for a, b in zip(c0, c1))
        g.quads(P(e[0], ye), P(e[1], ye), P(m[1], ym), P(m[0], ym), nn, layer, q(e[0], ye), q(e[1], ye), q(m[1], ym), q(m[0], ym), cc, dim(cc, .93)); g.slab(P(c0[0], y0), P(c0[1], y0), P(e[1], ye), P(e[0], ye), FLAT, up1(cc, 1.02), n=nn); g.slab(P(m[0], ym), P(m[1], ym), P(c1[1], y1), P(c1[0], y1), FLAT, dim(cc, .42), C(.19, .10, .07), n=nn)


def slope(g, el, er, rr, rl, layer, c, th=.10, under=None, edge=None, ends=(1, 1), back=False):
    """一片坡屋面：檐口左、檐口右、屋脊右、屋脊左（从坡面外头看）。瓦面 + 檐口厚边 + 底板 + 两头山边"""
    el, er, rr, rl = (np.asarray(v, float) for v in (el, er, rr, rl)); u = (er - el) / np.linalg.norm(er - el); n = np.cross(u, rl - el); n = n / np.linalg.norm(n); n = n if n[1] > 0 else -n; dn = np.cross(n, u); dn = dn if dn[1] < 0 else -dn; k = 1 / span(layer); q = lambda p: ((p - el) @ u * k, (p - el) @ dn * k)
    edge = dim(c, .6) if edge is None else edge; t = -UP * th; g.quads(el, er, rr, rl, n, layer, q(el), q(er), q(rr), q(rl), up1(c, 1.05), dim(c, .92)); h = V(n[0], 0, n[2]); h = h / max(np.linalg.norm(h), 1e-6)
    g.slab(el + t, er + t, er, el, FLAT, edge, up1(edge, 1.25), n=h)
    if under is not None: g.slab(el + t, er + t, rr + t, rl + t, PLANK_H if layer != ROOFTAR else FLAT, dim(under, .95), dim(under, .62), n=-n)
    if ends[0]: g.slab(el + t, el, rl, rl + t, FLAT, dim(edge, .9), n=-u)
    if ends[1]: g.slab(er + t, er, rr, rr + t, FLAT, edge, n=u)


def rafters(g, x0, x1, zw, yw, ze, ye, step=.46, c=RAFT, w=.07, t=.11):
    """檐下的椽子：底 + 两侧 + 端头"""
    k = max(2, int((x1 - x0) / step))
    for i in range(k + 1):
        x = x0 + (x1 - x0 - w) * i / k; a = V(x, yw, zw); b = V(x, ye, ze); W = X * w; d = -UP * t
        g.slab(a + d, a + W + d, b + W + d, b + d, FLAT, dim(c, .55), dim(c, .9), n=-UP); g.slab(a + d, b + d, b, a, FLAT, dim(c, .72), n=-X); g.slab(a + d + W, b + d + W, b + W, a + W, FLAT, dim(c, .95), n=X); g.slab(b + d, b + d + W, b + W, b, FLAT, up1(c, 1.2), n=Z)


def gutter(g, x0, x1, y, z, c=BRONZE, drop=None, r=.065, side=1, low=.1):
    """圆管檐沟 + 落水管：drop = 落水管贴的墙面 z；side = 在左(−1) / 右(1) 头"""
    g.tube([(x0, y, z), (x1, y, z)], r, c, 7)
    for x in np.arange(x0 + .5, x1 - .2, 1.3): g.beam((x, y - r * 1.15, z + .02), (x, y + .07, z - .10), .03, .02, FLAT, dim(c, .7))
    if drop is not None: x = (x1 - .16) if side > 0 else (x0 + .16); zz = drop + .085; g.tube([(x, y - .02, z - .02), (x, y - .16, z - .05), (x, y - .40, zz + .02), (x, y - .58, zz), (x, low + .12, zz), (x, low, zz + .10)], .048, c, 6); [g.beam((x - .07, yy, zz - .03), (x + .07, yy, zz - .03), .05, .04, FLAT, dim(c, .7)) for yy in np.linspace(low + .5, y - .9, 2)]


def tiles_eave(g, x0, x1, y, z, c, step=.36, r=.058, n=Z, u=X):
    """瓦当：檐口一排圆头"""
    L = np.linalg.norm(np.asarray(x1, float) - np.asarray(x0, float)) if np.ndim(x0) else x1 - x0; a = np.asarray(x0, float) if np.ndim(x0) else V(x0, y, z); k = int(L / step)
    for i in range(k): disc(g, a + u * ((i + .5) * L / k) + n * .02 - UP * .045, n, r, up1(c, 1.04), 6, rot=.5)


def ridge(g, a, b, c, w=.26, h=.24, orn=True):
    """屋脊：两层熨斗瓦 + 圆脊 + 鬼瓦头"""
    a, b = np.asarray(a, float), np.asarray(b, float); f = (b - a) / np.linalg.norm(b - a); g.beam(a + UP * h * .3, b + UP * h * .3, w, h * .6, FLAT, dim(c, .8)); g.beam(a - f * .04 + UP * h * .78, b + f * .04 + UP * h * .78, w * .62, h * .45, FLAT, up1(c, 1.15))
    if orn:
        for p, s in ((a, -1), (b, 1)): disc(g, p + f * s * .05 + UP * h * .55, f * s, w * .72, up1(c, 1.05), 6, rot=np.pi / 6)


def pot(g, p, r=.2, h=.34, c=TERRA, plant="bush", s=1.0, rng=None, square=True, tint=None):
    """花盆 + 植物。plant: bush 阔叶灌木 / grass 直立草 / flower 花 / fern"""
    p = np.asarray(p, float); rng = rng or np.random.default_rng(int(abs(p[0] * 97 + p[2] * 31) * 10) + 3); k, ro = (4, np.pi / 4) if square else (8, 0.0); q = r * (1.35 if square else 1.0)
    g.prism(p, k, q * .74, q, h * .84, FLAT, dim(c, .7), c, cap=False, smooth=not square, rot=ro); g.prism(p + UP * h * .84, k, q * 1.12, q * 1.12, h * .16, FLAT, dim(c, .95), up1(c, 1.12), cap=False, smooth=not square, rot=ro); g.prism(p + UP * h * .84, k, q * 1.08, q * 1.08, h * .06, FLAT, C(.20, .15, .12), cap=True, rot=ro)
    green(g, p + UP * h, plant, s, rng, tint)


def green(g, p, plant="bush", s=1.0, rng=None, tint=None, k=None):
    rng = rng or np.random.default_rng(5); p = np.asarray(p, float); T = lambda c: c if tint is None else mix(c, tint, .55)
    if plant == "bush":
        for i in range(k or 7): t = i / 6; a = i * 2.4 + rng.uniform(-.3, .3); d = V(np.cos(a) * .24, .16 + .62 * t, np.sin(a) * .24) * s * V(1 - .5 * t, 1, 1 - .5 * t); g.card(p + d, (.56 - .12 * t) * s, 0 if i % 3 else 1, V(d[0], .18 * s, d[2]), T(mix(LEAF_LO, LEAF_HI, .15 + .35 * t)), T(mix(LEAF_LO, LEAF_HI, .45 + .5 * t)))
    elif plant == "grass":
        for i in range(k or 3): a = i * 2.1; g.card(p + V(np.cos(a) * .05, .26, np.sin(a) * .05) * s, .62 * s, 5, V(np.cos(a) * .4, 1, .4), E(T(LEAF_LO), 1), E(T(LEAF_HI), 1))
    elif plant == "flower":
        fc = tint if tint is not None else C(.93, .55, .66); g.card(p + UP * .10 * s, .44 * s, 0, V(0, .6, 1), LEAF_LO, mix(LEAF_LO, LEAF_HI, .7))
        for i in range(k or 3): a = i * 2.2 + .5; g.card(p + V(np.cos(a) * .10, .20 + .05 * i, np.sin(a) * .10) * s, .36 * s, 2 if i % 2 else 3, V(np.cos(a) * .5, .7, .5), dim(fc, .70), fc)


def vine(g, pts, n, size=.42, spread=.16, rng=None, nrm=Z):
    """沿折线爬的藤：小叶簇叠密，边上疏，上浅下深"""
    P = np.asarray(pts, float); rng = rng or np.random.default_rng(4); L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]); t = np.linspace(0, L[-1], n)
    for i, q in enumerate(t): p = np.array([np.interp(q, L, P[:, k]) for k in range(3)]) + rng.uniform(-1, 1, 3) * V(spread, .08, .03) + nrm * (.05 + .03 * (i % 3)); k = rng.uniform(.0, .45); g.card(p, size * rng.uniform(.6, 1.35), 7, nrm + V(rng.uniform(-.5, .5), .35, 0), mix(LEAF_LO, LEAF_HI, k), mix(LEAF_LO, LEAF_HI, k + .42))


def lantern(g, p, r=.17, h=.44, c=C(.86, .20, .14), e=.42, art=None, k=8):
    """纸灯笼：鼓形三段 + 黑口圈；p = 灯笼中心"""
    p = np.asarray(p, float); R = [.60, .90, 1.0, .90, .60]; H = [0, .18, .5, .82, 1]; K = [.66, .84, .96, 1.0, .92]
    for i in range(4): g.prism(p + UP * h * (H[i] - .5), k, r * R[i], r * R[i + 1], h * (H[i + 1] - H[i]), FLAT, E(dim(c, K[i]), e), E(dim(c, K[i + 1]), e), cap=False)
    for y in (-.5, .5): g.prism(p + UP * (h * y - .03), k, r * .60, r * .60, .06, FLAT, INK, cap=y > 0)
    disc(g, p - UP * h * .52, -UP, r * .58, INK, 6); g.beam(p + UP * h * .5, p + UP * (h * .5 + .22), .015, .015, FLAT, INK)
    if art: g.atlas(p + V(-r * .62, -h * .24, r * .99), X, Z, r * 1.24, h * .5, atlas.kind(art), crop(atlas.rect(art), atlas.aspect(art), r * 1.24 / (h * .5)), C(1, 1, 1, e))


def pendant(g, p, ytop, c=C(.20, .30, .27), r=.17, globe=False):
    p = np.asarray(p, float); g.beam(p + UP * .12, V(p[0], ytop, p[2]), .014, .014, FLAT, INK)
    if globe: g.blob(p, r * .8, C(1, .86, .62, .75), C(1, .95, .80, .8), 7, 4)
    else: g.prism(p, 8, r, r * .28, r * .85, FLAT, c, up1(c, 1.3), cap=True); disc(g, p + UP * .015, -UP, r * .9, C(1, .90, .66, .9), 8)


def ac(g, p, yaw=0.0, w=.84, h=.60, d=.30, bracket=True, pipe=None):
    """空调外机：壳 + 风扇网罩 + 散热栅 + 托架 + 包扎管"""
    o = G(); c = C(.90, .90, .87); o.bevel((0, 0, 0), (w, h, d), 0, FLAT, c, .03); z = d / 2 + .012; disc(o, (-w * .16, h * .5, z), Z, h * .40, C(.56, .58, .60), 12); disc(o, (-w * .16, h * .5, z + .008), Z, h * .36, C(.25, .27, .30), 12, C(.36, .38, .42)); disc(o, (-w * .16, h * .5, z + .02), Z, h * .10, C(.70, .72, .74), 6)
    for i in range(5): o.face((-w * .16 - h * .37, h * (.2 + .15 * i), z + .016), X, h * .74, .016, Z, FLAT, C(.80, .81, .81))
    o.face((w * .30, h * .12, z), X, w * .15, h * .76, Z, FLAT, C(.70, .71, .71), C(.80, .81, .80)); o.face((w * .32, h * .62, z + .01), X, w * .10, h * .2, Z, FLAT, C(.30, .32, .36))
    if bracket: [o.box((x, -.06, 0), (.05, .06, d * 1.1), 0, FLAT, IRON) for x in (-w * .34, w * .34)]
    if pipe is not None: o.tube([(w * .5, h * .25, 0), (w * .5 + .10, h * .25, -.02), (w * .5 + .13, h * .25 + .12, -d * .4), (w * .5 + .13, pipe, -d * .4)], .042, C(.86, .85, .80), 5)
    g.add(o, p, yaw)


def meter(g, p, u=X, n=Z, kind=0):
    """电表 / 燃气表 + 管"""
    p = np.asarray(p, float)
    if kind == 0: g.strip(p, u, n, .26, .36, .12, C(.80, .81, .80)); disc(g, p + u * .13 + UP * .24 + n * .13, n, .085, C(.30, .33, .38), 8, C(.62, .68, .74)); g.beam(p + u * .13 + UP * .36 + n * .04, p + u * .13 + UP * 2.0 + n * .04, .03, .03, FLAT, C(.75, .75, .73))
    else: g.strip(p, u, n, .34, .30, .18, C(.86, .85, .80)); g.face(p + u * .07 + UP * .12 + n * .192, u, .20, .10, n, FLAT, C(.25, .27, .30)); g.tube([p + u * .08 + UP * .30 + n * .09, p + u * .08 + UP * .55 + n * .09, p + u * .08 + UP * .60 + n * .02], .025, C(.82, .78, .66), 4); g.tube([p + u * .26 + UP * .30 + n * .09, p + u * .26 + UP * .45 + n * .09, p + u * .45 + UP * .45 + n * .09, p + u * .45 - UP * .6 + n * .09], .025, C(.82, .78, .66), 4)


def hood(g, p, u=X, n=Z, c=C(.78, .79, .80), w=.34):
    """墙上的不锈钢换气帽"""
    p = np.asarray(p, float); a, b = p + UP * w, p + u * w + UP * w; e = n * w * .62; g.slab(p + e, p + u * w + e, b, a, FLAT, c, up1(c, 1.1), n=n + UP); g.slab(p, p + e, a, a, FLAT, dim(c, .75), n=-u); g.slab(p + u * w, p + u * w + e, b, b, FLAT, dim(c, .85), n=u); g.slab(p, p + u * w, p + u * w + e, p + e, FLAT, dim(c, .25), n=-UP)


def stool(g, p, h=.62, c=REDP, r=.17):
    p = np.asarray(p, float); g.prism(p + UP * (h - .05), 8, r, r, .05, FLAT, c, up1(c, 1.1))
    for sx, sz in ((1, 1), (1, -1), (-1, 1), (-1, -1)): g.beam(p + V(sx * r * 1.1, 0, sz * r * 1.1), p + V(sx * r * .55, h - .05, sz * r * .55), .03, .03, FLAT, dim(c, .85))


def aframe(g, p, art, yaw=0.0, c=WOODC, w=.56, h=.90):
    """A 字立牌"""
    o = G(); t = .20; a, b = V(-w / 2, .04, t), V(w / 2, .04, t); n = V(0, t / h, 1); T = V(0, h, -t * .85); o.atlas(a + n * .012 + UP * .06, X, n, w, h * .86, atlas.kind(art), atlas.rect(art), C(1, 1, 1, .05), up=T / h)
    o.slab(a, b, b + T, a + T, FLAT, dim(c, .8), c, n=n)
    for x in (-w / 2, w / 2): o.beam((x, 0, t + .012), (x, h + .06, .02), .045, .04, FLAT, c); o.beam((x, 0, -t), (x, h, -.02), .04, .03, FLAT, dim(c, .7))
    o.beam((-w / 2, h + .02, .03), (w / 2, h + .02, .03), .05, .05, FLAT, up1(c, 1.1)); g.add(o, p, yaw)


def noren(g, x, y, z, w, h, art, rod=True, seg=6, c=C(1, 1, 1, .08)):
    """暖帘：折起来的布，正反两面；y = 杆高"""
    r = crop(atlas.rect(art), atlas.aspect(art) if art in atlas.T else 2.0, w / h); P = [V(x + w * i / seg, y, z + (.045 if i % 2 else -.02)) for i in range(seg + 1)]; B = [p - UP * (h + .03 * (i % 2)) + V(0, 0, .03) for i, p in enumerate(P)]; U = [r[0] + (r[2] - r[0]) * i / seg for i in range(seg + 1)]
    for i in range(seg):
        n = np.cross(P[i + 1] - P[i], UP); n = n / np.linalg.norm(n)
        for s in (1, -1): g.quads(B[i] + n * s * .004, B[i + 1] + n * s * .004, P[i + 1] + n * s * .004, P[i] + n * s * .004, n * s, atlas.kind(art), (U[i], r[3]), (U[i + 1], r[3]), (U[i + 1], r[1]), (U[i], r[1]), dim(c, .92), dim(c, .84 if i % 2 else 1.0))
    if rod: g.beam((x - .10, y + .015, z), (x + w + .10, y + .015, z), .035, .035, FLAT, C(.55, .38, .22))


def awning(g, x0, x1, y, z, out, drop, c1, c2=None, step=.36, val=.24, under=.55):
    """布雨棚：一条条竖纹 + 前帘 + 三角侧 + 底面；c2 = 条纹第二色"""
    k = max(1, round((x1 - x0) / step)) if c2 is not None else 3; W = (x1 - x0) / k
    for i in range(k):
        c = c1 if c2 is None or i % 2 == 0 else c2; a, b = V(x0 + W * i, y, z), V(x0 + W * (i + 1), y, z); e = V(0, -drop, out); v = -UP * val
        g.slab(a, b, b + e, a + e, FLAT, dim(c, .96), up1(c, 1.04), n=V(0, 1, .5)); g.slab(a + e, b + e, b + e + v, a + e + v, FLAT, c, dim(c, .88), n=Z); g.slab(a, b, b + e, a + e, FLAT, dim(c, under * .7), dim(c, under), n=V(0, -1, -.2))
        if c2 is not None: m = (a + b) / 2 + e + v; g.slab(a + e + v, b + e + v, m - UP * .07, m - UP * .07, FLAT, dim(c, .88), n=Z)
    for x, n in ((x0, -X), (x1, X)): c = c1; p = V(x, y, z); g.slab(p, p + V(0, -drop, 0), p + V(0, -drop, out), p + V(0, -drop, out), FLAT, dim(c, .8), n=n); g.slab(p + V(0, -drop, out), p + V(0, -drop - val, out), p + V(0, -drop - val, 0), p + V(0, -drop, 0), FLAT, dim(c, .75), n=n)


def strokes(g, o, text, h, c, t=.17, depth=.07, gap=.22):
    """立体英文字（C O F E）：折线描边的实心字，正面亮、侧面深。返回总宽"""
    F = {"C": (.66, [[(.66, .80), (.50, 1), (.16, 1), (0, .80), (0, .20), (.16, 0), (.50, 0), (.66, .20)]]), "O": (.70, [[(.16, 0), (.54, 0), (.70, .22), (.70, .78), (.54, 1), (.16, 1), (0, .78), (0, .22), (.16, 0)]]), "F": (.56, [[(0, -.08), (0, 1), (.60, 1)], [(.08, .52), (.48, .52)]]), "E": (.56, [[(.60, 0), (0, 0), (0, 1), (.60, 1)], [(.08, .52), (.48, .52)]])}
    o = np.asarray(o, float); x = 0.0; side = dim(c, .55)
    for ch in text:
        w, ls = F[ch]
        for l in ls:
            P = np.array(l, float); d = np.diff(P, axis=0); d /= np.linalg.norm(d, axis=1)[:, None]; N = np.stack([-d[:, 1], d[:, 0]], 1); cl = np.allclose(P[0], P[-1]); M = []
            for i in range(len(P)):
                a = N[i - 1] if i else (N[-1] if cl else N[0]); b = N[i] if i < len(N) else (N[0] if cl else N[-1]); m = a + b; m = m / (m @ m) * 2; M.append(m * t / 2)
            f = lambda p, z: o + V((x + p[0]) * h, p[1] * h, z)
            for i in range(len(d)):
                a, b, e, q = P[i] + M[i], P[i + 1] + M[i + 1], P[i + 1] - M[i + 1], P[i] - M[i]; g.slab(f(a, depth), f(b, depth), f(e, depth), f(q, depth), FLAT, c, n=Z)
                for s, r, nn in ((a, b, N[i]), (q, e, -N[i])): g.slab(f(s, 0), f(r, 0), f(r, depth), f(s, depth), FLAT, up1(side, 1.5) if nn[1] > .3 else side, n=V(nn[0], nn[1], 0))
        x += w + gap
    return (x - gap) * h


# ================================================================ 一栋房子的拼装器
class S:
    def __init__(s, name, seed): s.m = G(); s.d = G(); s.w = CATALOG[name]["w"]; s.dep = CATALOG[name]["d"]; s.h = s.w / 2; s.rng = np.random.default_rng(seed * 101 + sum(map(ord, name))); s.seed = seed; s.lf = -s.h + .06; s.rt = s.h - .06

    # ---- 墙盒：四面墙带窗洞。S/N/E/W = [(左, 下, 宽, 高, 窗画, 样式)]，坐标从外面看、相对这面墙左下角
    def walls(s, x0, x1, z0, z1, y0, y1, layer, c, S=(), N=(), E=(), W=(), dp=.14, lo=.84, side=None, skip="", fc=ALU):
        side = side or (layer, c)
        for key, hs, o, u, n, w in (("S", S, (x0, y0, z1), X, Z, x1 - x0), ("N", N, (x1, y0, z0), -X, -Z, x1 - x0), ("E", E, (x1, y0, z1), -Z, X, z1 - z0), ("W", W, (x0, y0, z0), Z, -X, z1 - z0)):
            if key in skip: continue
            la, cc = (layer, c) if key == "S" else side; o = np.asarray(o, float); s.m.wall(o, u, n, w, y1 - y0, la, dim(cc, lo), [h[:4] for h in hs], dp, hi=cc, rc=dim(cc, .66))
            for h in hs:
                if h[4]: s.win(o + u * h[0] + UP * h[1], u, n, h[2], h[3], h[4], h[5] if len(h) > 5 else "alu", dp, h[6] if len(h) > 6 else fc)

    def win(s, o, u, n, w, h, art, style, dp, fc):
        """窗：洞底贴室内画，前面窗框 / 中梃 / 窗台 / 窗栅，各种样式"""
        have = atlas.aspect(art); k = max(1, round(w / h * .75)) if art.startswith("win_") else 1; ww = w / k
        for i in range(k): s.m.atlas(o + u * ww * i - n * dp, u, n, ww, h, atlas.kind(art), crop(atlas.rect(art), have, ww / h), C(1, 1, 1, .10))
        g = s.d; f = o - n * dp * .55; b = .05
        if style == "none": return
        g.face(f, u, w, b, n, FLAT, dim(fc, .9)); g.face(f + UP * (h - b), u, w, b, n, FLAT, dim(fc, .75)); g.face(f, u, b, h, n, FLAT, dim(fc, .9)); g.face(f + u * (w - b), u, b, h, n, FLAT, dim(fc, .9))
        if style in ("alu", "rail", "box", "shut", "bars"): m = max(1, round(w / .95)); [vbar(g, f + u * (w * i / (m + 1) - .03) - n * .02, .06, h, .05, fc, u, n) for i in range(1, m + 1)]
        if style == "grid":
            for i in range(1, 3 if w > 1 else 2): vbar(g, f + u * (w * i / (3 if w > 1 else 2) - .02), .04, h, .03, fc, u, n)
            for i in (1, 2): hbar(g, f + UP * (h * i / 3 - .02), w, .04, .03, fc, u, n)
        if style == "sash": hbar(g, f + UP * (h * .5 - .03), w, .06, .05, fc, u, n); vbar(g, f + u * (w / 2 - .02), .04, h, .03, fc, u, n)
        hbar(g, o - u * .05 - UP * .06, w + .10, .06, .07 if style != "sash" else .12, up1(fc, 1.05), u, n, ends=True)
        if style == "rail":
            a = o + UP * .06 + n * .11; [hbar(g, a - u * .04 + UP * y, w + .08, .035, .03, fc, u, n) for y in (.0, .42)]; m = int(w / .16); [g.face(a + u * (w * (i + .5) / m) + n * .02, u, .022, .42, n, FLAT, dim(fc, .8), fc) for i in range(m)]
        if style == "bars": m = int(w / .13); [vbar(g, o + u * (w * (i + .5) / m - .02) - n * .01, .035, h, .04, INK, u, n) for i in range(m)]
        if style == "box": g.strip(o - u * .06 - UP * .04, u, n, w + .12, .24, .24, WOODC, WOOD); [green(g, o + u * (w * (i + .5) / 3) + UP * .2 + n * .13, "flower", .85, s.rng, (C(.94, .42, .40), C(.97, .80, .35), C(.95, .72, .82))[(i + s.seed) % 3], 2) for i in range(3)]
        if style == "shut": g.strip(o + u * (w + .03) - UP * .03, u, n, w * .5, h + .08, .09, up1(fc, 1.0)); [g.face(o + u * (w + .06) + UP * (h * (i + 1) / 5) + n * .096, u, w * .5 - .06, .018, n, FLAT, dim(fc, .6)) for i in range(4)]

    # ---- 一层：地基 + 台阶 + 店里的空间 + 碰撞
    def base(s, zf, c=C(.66, .65, .65), x0=None, x1=None, step=True):
        x0 = s.lf if x0 is None else x0; x1 = s.rt if x1 is None else x1; m = s.m; z0 = -s.dep + .1
        for o, u, n, w in (((x0, -1.6, 0), X, Z, x1 - x0), ((x1, -1.6, z0), -X, -Z, x1 - x0), ((x1, -1.6, 0), -Z, X, -z0), ((x0, -1.6, z0), Z, -X, -z0)): m.face(o, u, w, 1.6 + FY, n, CONCRETE, dim(c, .7), c)
        if step and zf < -.02: m.flat((x0, FY, 0), (x1, FY, 0), (x1, FY, zf), (x0, FY, zf), UP, CONCRETE, up1(c, 1.1)); hbar(s.d, (x0, FY - .05, 0), x1 - x0, .055, .03, up1(c, 1.22), ends=True)

    def room(s, x0, x1, zf, rd, hc, floor, fc, wc, art, cc=C(.80, .76, .68), e=.30, sides=True, wall_dp=.16, wl=PLASTER, ea=.42):
        """店里：地、顶、侧墙、后墙画。zf = 门脸墙面，rd = 往里多深，hc = 顶高"""
        m = s.m; zb = zf - rd; w = x1 - x0; h = hc - FY; zi = zf - wall_dp; s.rm = (x0, x1, zf, zb, hc)
        m.flat((x0, FY, zf), (x1, FY, zf), (x1, FY, zb), (x0, FY, zb), UP, floor, fc if floor in GROUND else E(fc, .12)); m.slab((x0, hc, zi), (x1, hc, zi), (x1, hc, zb), (x0, hc, zb), FLAT, E(dim(cc, .75), e * .8), E(cc, e), n=-UP)
        if sides: m.face((x0, FY, zi), -Z, rd - wall_dp, h, X, wl, E(dim(wc, .62), e * .7), E(wc, e)); m.face((x1, FY, zb), Z, rd - wall_dp, h, -X, wl, E(dim(wc, .62), e * .7), E(wc, e))
        ah = min(h, w / 1.2); m.atlas((x0, FY, zb), X, Z, w, ah, GOODS, crop(atlas.rect(art), 2.0, w / ah), C(1, 1, 1, ea))
        if ah < h - .01: m.face((x0, FY + ah, zb), X, w, h - ah, Z, wl, E(wc, e))

    def front(s, x0, x1, zf, y1, layer, c, holes, dp=.16, lo=.80, inner=True, y0=FY, rc=None):
        """门脸墙：holes = [(左, 下, 宽, 高)]（左从 x0 量、下从店内地面量）；里侧也补一层，人走进去回头看是实的"""
        s.m.wall((x0, y0, zf), X, Z, x1 - x0, y1 - y0, layer, dim(c, lo), holes, dp, hi=c, rc=rc)
        if inner: s.m.wall((x1, y0, zf - dp), -X, -Z, x1 - x0, min(y1, s.rm[4]) - y0, FLAT, C(.50, .47, .43, .10), [(x1 - x0 - h[0] - h[2], h[1], h[2], min(h[3], s.rm[4] - y0 - h[1] - .001)) for h in holes], reveal=False)

    def hit(s, top, shut=(), y1=None, z2=None):
        """一层碰撞：后半实心 + 两侧墙垛 + 店里地面 + 顶上实心 + 台阶；shut = 关着的窗段 [(x0, x1)]，像有玻璃一样挡住"""
        x0, x1, zf, zb, hc = s.rm; m = s.m
        if y1 is not None: s.solidbox(s.lf, s.rt, -s.dep + .1, z2, y1, top); top = y1
        z0 = -s.dep + .1; L, R = s.lf, s.rt; b = lambda a, c, y0, y1, p, q: m.solid(((a + c) / 2, y0, (p + q) / 2), (c - a, y1 - y0, q - p)) if c - a > .02 and y1 - y0 > .02 and q - p > .02 else None
        b(L, R, -1.6, top, z0, zb); b(L, max(x0, L + .5), -1.6, top, zb, zf); b(min(x1, R - .5), R, -1.6, top, zb, zf); b(x0, x1, -1.6, FY, zb, zf); b(L, R, -1.6, FY, zf, 0)
        if top - hc > .5: b(x0, x1, hc, top, zb, zf)
        for a, c in shut: b(a, c, FY, hc, zf - .5, zf)

    # ---- 坡屋顶（人字）：along = "x" 屋脊平行街（平入）/ "z" 山墙朝街（妻入）
    def gable(s, x0, x1, z0, z1, y, rise, layer, c, along="x", ov=.5, og=.35, wl=PLASTER, wc=CREAM, th=.10, under=C(.52, .36, .26), orn=True, hit=True, barge=None, vent=True):
        m = s.m; g = s.d; r, t, o, L, sp = (X, Z, V((x0 + x1) / 2, y, (z0 + z1) / 2), x1 - x0, z1 - z0) if along == "x" else (-Z, X, V((x0 + x1) / 2, y, (z0 + z1) / 2), z1 - z0, x1 - x0); h = sp / 2; k = rise / h; P = lambda a, b, yy: o + r * a + t * b + UP * yy; e = L / 2 + og; ye = -ov * k; T = th + .02; barge = barge or dim(under, .8)
        for sg in (1, -1): a, b = (-e, e) if sg > 0 else (e, -e); slope(m, P(a, sg * (h + ov), ye + T), P(b, sg * (h + ov), ye + T), P(b, 0, rise + T), P(a, 0, rise + T), layer, c, th, under, dim(c, .62))
        for sg in (1, -1): n = r * sg; m.slab(P(sg * L / 2, -h, 0), P(sg * L / 2, h, 0), P(sg * L / 2, 0, rise), P(sg * L / 2, 0, rise), wl, dim(wc, .9), n=n)
        ridge(m, P(-e, 0, rise + T), P(e, 0, rise + T), c, orn=False)
        for sg in (1, -1):
            if orn: disc(g, P(sg * (e + .06), 0, rise + T + .12), r * sg, .20, up1(c, 1.1), 6, rot=np.pi / 6)
            for q in (1, -1): g.beam(P(sg * (e - .02), q * (h + ov - .02), ye - .03), P(sg * (e - .02), 0, rise - .03), .05, .17, FLAT, barge, up1(barge, 1.15))
        if vent: n = -r if along == "x" else (r * -1); a = P(-L / 2, -.24 if along == "z" else .24, rise * .42); s.vent_gable(a, t if along == "z" else -t, -r)
        if hit:
            cx, cz = (x0 + x1) / 2, (z0 + z1) / 2; a0, a1 = (z1 + cz) / 2, (z0 + cz) / 2
            if along == "x": m.solid((cx, y - .3, a0), (h, .3, L), HP, .3 + rise); m.solid((cx, y - .3, a1), (h, .3, L), -HP, .3 + rise)
            else: m.solid(((x1 + cx) / 2, y - .3, cz), (h, .3, L), np.pi, .3 + rise); m.solid(((x0 + cx) / 2, y - .3, cz), (h, .3, L), 0, .3 + rise)

    def skirt(s, y0, y2, zf, z2, layer, c, x0=None, x1=None):
        """一层墙顶 → 二楼墙脚：两侧斜边、背面一条、顶上盖板（披檐下头不透光）"""
        m = s.m; x0 = s.lf if x0 is None else x0; x1 = s.rt if x1 is None else x1; zb = -s.dep + .1; k = dim(c, .95)
        for x, n in ((x0, -X), (x1, X)): m.slab((x, y0, zb), (x, y0, zf), (x, y2, z2), (x, y2, zb), layer, k, c, n=n)
        m.face((x1, y0, zb), -X, x1 - x0, y2 - y0, -Z, layer, k, c); m.flat((x0, y2, z2), (x1, y2, z2), (x1, y2, zb), (x0, y2, zb), UP, FLAT, dim(c, .7)); m.slab((x0, y0, zf), (x1, y0, zf), (x1, y2, z2), (x0, y2, z2), FLAT, dim(c, .5), n=V(0, 1, 1))

    def side(s, sg, top, zf, floors=(), acs=(), band=None, pipe=C(.78, .77, .74), rear=True):
        """侧墙：层间线、落水管、穿线管、换气帽、挂机；别留一整片平墙"""
        m, d = s.m, s.d; x = s.rt if sg > 0 else s.lf; n = X * sg; u = -Z * sg; zb = -s.dep + .1; L = zf - zb; o = V(x, 0, zf if sg > 0 else zb); at = lambda k: zf - L * k
        band = C(.86, .84, .80) if band is None else band
        for y in floors: hbar(m, o + UP * y, L, .09, .045, band, u, n)
        for k in (.10, .94): z = at(k); m.tube([(x + sg * .07, top - .05, z), (x + sg * .07, .15, z)], .048, pipe, 5); [d.box((x + sg * .05, y, z), (.12, .04, .14), 0, FLAT, dim(pipe, .7)) for y in np.arange(1.2, top - .4, 2.6)]
        z = at(.52); d.beam((x + sg * .04, .3, z), (x + sg * .04, top - .3, z), .035, .035, FLAT, dim(pipe, .9)); d.box((x + sg * .07, 2.2, z), (.12, .34, .26), 0, FLAT, C(.76, .77, .76)); y = top - 1.2; d.beam((x + sg * .04, y, z), (x + sg * .04, y, at(.20)), .03, .03, FLAT, dim(pipe, .9))
        for i, y in enumerate(floors): hood(d, (x, y - .55, at(.30 + .34 * (i % 2))), u, n); hood(d, (x, y - .55, at(.36 + .34 * (i % 2))), u, n, w=.2)
        for k, y in acs: ac(d, (x + sg * .20, y, at(k)), HP * sg, .80, .56, .28, pipe=y * 0 + 1.9); d.tube([(x + sg * .05, y + .1, at(k) - .55), (x + sg * .05, y - 1.6, at(k) - .55)], .04, C(.86, .85, .80), 5)

    def rear(s, at=1.9):
        """后墙脚：热水器、空调、煤气罐、管子"""
        d = s.d; zb = -s.dep + .1; x = s.rt - at; d.strip((x, 1.35, zb), -X, -Z, .42, .62, .22, C(.80, .81, .80)); d.face((x - .10, 1.75, zb - .232), -X, .22, .12, -Z, FLAT, C(.36, .37, .38)); [d.tube([(x - .08 - .12 * i, 1.35, zb - .08), (x - .08 - .12 * i, .2, zb - .08)], .022, c, 4) for i, c in enumerate((C(.78, .72, .60), C(.62, .64, .68)))]
        d.tube([(s.lf + .2, 3.0, zb - .07), (s.lf + .2, .1, zb - .07)], .05, C(.78, .77, .74), 5); hood(d, (s.lf + 2.0, 2.45, zb), -X, -Z)

    def vent_gable(s, o, u, n):
        g = s.d; o = np.asarray(o, float); g.face(o + n * .02, u, .48, .34, n, FLAT, C(.16, .14, .14)); [hbar(g, o + UP * (.03 + .08 * i) + n * .02, .48, .035, .03, C(.66, .60, .54), u, n) for i in range(4)]

    # ---- 平屋顶：女儿墙里侧 + 压顶 + 防水层
    def flat_roof(s, x0, x1, z0, z1, y, c, par=.45, cop=C(.74, .75, .77), tar=C(.62, .64, .66), t=.14, hit=True):
        m = s.m; yr = y - par; a = [(x0, z1), (x1, z1), (x1, z0), (x0, z0)]; b = [(x0 + t, z1 - t), (x1 - t, z1 - t), (x1 - t, z0 + t), (x0 + t, z0 + t)]; o = .05; e = [(x0 - o, z1 + o), (x1 + o, z1 + o), (x1 + o, z0 - o), (x0 - o, z0 - o)]; N = [Z, X, -Z, -X]; p = lambda q, yy: V(q[0], yy, q[1])
        m.flat(p(b[0], yr), p(b[1], yr), p(b[2], yr), p(b[3], yr), UP, ROOFTAR, tar)
        for i in range(4): j = (i + 1) % 4; m.slab(p(b[i], yr), p(b[j], yr), p(b[j], y + .08), p(b[i], y + .08), FLAT, dim(c, .66), dim(c, .9), n=-N[i]); m.slab(p(e[i], y + .08), p(e[j], y + .08), p(b[j], y + .08), p(b[i], y + .08), FLAT, up1(cop, 1.14), n=UP); m.slab(p(e[i], y - .05), p(e[j], y - .05), p(e[j], y + .08), p(e[i], y + .08), FLAT, cop, up1(cop, 1.06), n=N[i])
        s.yr = yr

    def solidbox(s, x0, x1, z0, z1, y0, y1): s.m.solid(((x0 + x1) / 2, y0, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0))

    # ---- 披檐：贴着墙伸出去的一片坡，带椽子、檐沟
    def pent(s, x0, x1, zw, yw, ze, ye, layer, c, under=C(.60, .42, .30), raf=True, gut=True, drop=None, side=1, gc=BRONZE, th=.09, disc_=False, step=.46, low=FY):
        slope(s.m, (x0, ye, ze), (x1, ye, ze), (x1, yw, zw), (x0, yw, zw), layer, c, th, under)
        if raf: k = (ye - yw) / (ze - zw); rafters(s.m, x0 + .05, x1 - .05, zw, yw - th - .01, ze - .06, ye - th - .01 - k * .06, step)
        if disc_: tiles_eave(s.d, x0, x1, ye - .01, ze, c)
        if gut: gutter(s.m, x0 - .02, x1 + .02, ye - th - .04, ze + .08, gc, drop, side=side, low=low)

    # ---- 门 / 大窗框
    def glaze(s, x0, x1, y0, y1, z, c, cols=2, rows=(), fw=.07, t=.07):
        """不画玻璃的框：外框 + 竖梃 + 横梃（rows = 高度比例）"""
        g = s.m; w = x1 - x0; h = y1 - y0; hbar(g, (x0, y0, z), w, fw, t, c); hbar(g, (x0, y1 - fw, z), w, fw, t, dim(c, .85))
        for i in range(cols + 1): vbar(g, (x0 + (w - fw) * i / cols, y0, z), fw, h, t * (1.1 if i in (0, cols) else .9), c)
        for r in rows: hbar(g, (x0, y0 + h * r, z), w, fw * .7, t * .8, c)

    def leaf(s, x, y, z, w, h, c, slats=7, kick=.55, mid=True, t=.045, sw=.026):
        """一扇木格推拉门：立梃、上下冒头、竖棂、下半裙板"""
        g = s.d; [vbar(g, (a, y, z), .07, h, t, c, layer=WOOD, back=False) for a in (x, x + w - .07)]; hbar(g, (x + .07, y + h - .08, z), w - .14, .08, t, c); hbar(g, (x + .07, y, z), w - .14, .09, t, c)
        if kick: g.face((x + .07, y + .09, z + t * .45), X, w - .14, kick - .09, Z, PLANK_V, dim(c, .72), dim(c, .9)); hbar(g, (x + .07, y + kick, z), w - .14, .06, t, c)
        if mid: hbar(g, (x + .07, y + h * .62, z), w - .14, .035, t * .7, c)
        for i in range(slats): vbar(g, (x + .07 + (w - .14) * (i + .5) / slats - sw / 2, y + (kick or .09), z), sw, h - (kick or .09) - .08, t * .6, up1(c, 1.04))
        g.face((x + w - .055, y + h * .42, z + t + .004), X, .03, .16, Z, FLAT, C(.18, .15, .13))

    def lattice(s, x0, x1, y0, y1, z, c, step=.11, sw=.045, t=.05, rails=3, g=None):
        """竖窗栅"""
        g = g or s.m; k = int((x1 - x0) / step); [vbar(g, (x0 + (x1 - x0) * (i + .5) / k - sw / 2, y0, z), sw, y1 - y0, t, c) for i in range(k)]; [hbar(g, (x0, y0 + (y1 - y0) * (i + .5) / rails - .02, z - .015), x1 - x0, .04, .02, dim(c, .8)) for i in range(rails)]

    def sign(s, x, y, z, w, h, art, c=WOODD, t=.10, frame=True, lamps=0, e=.12, lc=INK):
        """横匾：实心板 + 图 + 边框 + 弯颈射灯"""
        s.m.strip((x - w / 2, y, z), X, Z, w, h, t, c); b = .05 if frame else .0; s.m.atlas((x - w / 2 + b, y + b, z + t + .024), X, Z, w - 2 * b, h - 2 * b, atlas.kind(art), crop(atlas.rect(art), atlas.aspect(art) if art in atlas.T else 6.0, (w - 2 * b) / (h - 2 * b)), C(1, 1, 1, e)); g = s.d
        if frame: f = (x - w / 2, y, z + t); hbar(g, f, w, b, .045, up1(c, 1.2)); hbar(g, (f[0], y + h - b, f[2]), w, b, .045, up1(c, 1.25)); vbar(g, f, b, h, .045, up1(c, 1.1)); vbar(g, (x + w / 2 - b, y, f[2]), b, h, .045, up1(c, 1.1))
        for i in range(lamps): a = x - w / 2 + w * (i + .5) / lamps; g.tube([(a, y + h + .02, z + .02), (a, y + h + .26, z + .10), (a, y + h + .28, z + .30), (a, y + h + .18, z + .40)], .016, lc, 4); g.prism((a, y + h + .04, z + .43), 7, .10, .03, .13, FLAT, lc, up1(lc, 1.5), cap=True)

    def blade(s, x, y, z, w, h, art, t=.16, c=C(.86, .87, .88), e=.16, brk=True):
        """竖招牌：垂直墙面挑出去，两面字"""
        m = s.m; k = atlas.kind(art); r = crop(atlas.rect(art), atlas.aspect(art) if art in atlas.T else .25, w / h); z0 = z + .14; b = .03
        m.box((x, y, z0 + w / 2), (t, h, w), 0, FLAT, dim(c, .9), c, bottom=True); m.atlas((x + t / 2 + .022, y + b, z0 + w - b), -Z, X, w - 2 * b, h - 2 * b, k, r, C(1, 1, 1, e)); m.atlas((x - t / 2 - .022, y + b, z0 + b), Z, -X, w - 2 * b, h - 2 * b, k, r, C(1, 1, 1, e))
        if brk: [s.d.beam((x, y + h * q, z), (x, y + h * q, z0 + .02), .06, .06, FLAT, IRON) for q in (.12, .88)]

    def counter(s, x0, x1, z0, z1, h=.92, c=WOODC, top=C(.82, .62, .42), layer=PLANK_V, over=.06):
        g = s.d; w, d = x1 - x0, z1 - z0; p = V((x0 + x1) / 2, FY, (z0 + z1) / 2); g.box(p, (w, h - .06, d), 0, layer, E(dim(c, .5), .08), E(c, .10)); g.box(p + UP * (h - .06), (w + over * 2, .06, d + over * 2), 0, FLAT, E(dim(top, .8), .1), E(top, .14))

    def shelf(s, x0, x1, y, z, arts, rh=.36, d=.28, c=WOODC, e=.22):
        """货架：每层一条货品画 + 层板"""
        g = s.d; w = x1 - x0
        for i, a in enumerate(arts): yy = y + rh * i; k = max(1, round(w / (rh * .86 * 4))); [g.atlas((x0 + w * j / k, yy, z + d * .72), X, Z, w / k, rh * .86, GOODS, crop(atlas.rect(a), atlas.aspect(a), w / k / (rh * .86)), C(1, 1, 1, e)) for j in range(k)]; g.slab((x0, yy, z), (x1, yy, z), (x1, yy, z + d), (x0, yy, z + d), FLAT, E(up1(c, 1.1), .1), n=UP); g.face((x0, yy - .04, z + d), X, w, .04, Z, FLAT, E(c, .1))
        for x in (x0 - .04, x1): g.box((x + .02, y - .04, z + d / 2), (.04, rh * len(arts) + .04, d), 0, FLAT, E(dim(c, .85), .1), bottom=False, sides=13)

    # ---- 屋顶 / 立面上的杂件
    def antenna(s, x, y, z, h=2.0):
        g = s.d; c = C(.72, .74, .77); g.beam((x, y, z), (x, y + h, z), .035, .035, FLAT, c); g.beam((x - .55, y + h * .9, z), (x + .55, y + h * .9, z), .025, .025, FLAT, c); [g.beam((x + a, y + h * .9, z - b), (x + a, y + h * .9, z + b), .016, .016, FLAT, c) for a, b in ((-.5, .34), (-.3, .30), (-.1, .26), (.1, .24), (.3, .22), (.5, .20))]

    def laundry(s, x0, x1, y, z, n=5):
        """晾衣杆 + 衣服"""
        g = s.d; g.beam((x0, y, z), (x1, y, z), .03, .03, FLAT, C(.80, .82, .84)); pal = [C(.93, .93, .92), C(.50, .62, .78), C(.90, .78, .62), C(.82, .50, .48), C(.62, .72, .60), C(.95, .90, .74)]; x = x0 + .12; i = 0
        while x < x1 - .35 and i < n:
            w = s.rng.uniform(.32, .62); h = s.rng.uniform(.5, .85); c = pal[int(s.rng.integers(6))]
            for k in (0, 1): a = V(x + w * k / 2, y - .01, z + (.03 if k else 0)); b = V(x + w * (k + 1) / 2, y - .01, z + (0 if k else .03)); f = V(0, -h, .04); g.slab(a, b, b + f, a + f, FLAT, up1(c, 1.0), dim(c, .86), n=Z); g.slab(a, b, b + f, a + f, FLAT, dim(c, .8), n=-Z)
            x += w + .08; i += 1

    def balcony(s, x0, x1, y, z, out, c=C(.82, .83, .84), style="bars", h=1.05, slab=C(.80, .79, .77)):
        """阳台：板 + 栏杆（bars 竖杆 / panel 实板 / wood 木条）"""
        m = s.m; g = s.d; w = x1 - x0; m.box(((x0 + x1) / 2, y - .16, z + out / 2), (w, .16, out), 0, FLAT, dim(slab, .8), slab, bottom=True, sides=13); zz = z + out - .05
        if style == "panel": m.box(((x0 + x1) / 2, y, zz), (w, h, .06), 0, SIDING, dim(c, .85), c, sides=15); [m.box((x, y, z + out / 2), (.06, h, out), 0, SIDING, dim(c, .8), c, sides=12) for x in (x0 + .03, x1 - .03)]; hbar(g, (x0 - .02, y + h, zz - .05), w + .04, .05, .10, up1(c, 1.08)); return
        g.beam((x0, y + h, zz), (x1, y + h, zz), .06, .05, FLAT, c); g.beam((x0, y + .10, zz), (x1, y + .10, zz), .04, .04, FLAT, dim(c, .9)); [(g.beam((x, y + h, z), (x, y + h, zz), .06, .05, FLAT, c), g.beam((x, y + .10, z), (x, y + .10, zz), .04, .04, FLAT, dim(c, .9))) for x in (x0 + .03, x1 - .03)]
        if style == "wood": [hbar(g, (x0, y + .2 + .2 * i, zz + .0), w, .13, .03, c, layer=WOOD, ends=True) for i in range(4)]; [vbar(g, (x, y, zz - .03), .07, h, .05, dim(c, .8)) for x in (x0, (x0 + x1) / 2, x1 - .07)]; return
        n = int(w / .13); [vbar(g, (x0 + w * (i + .5) / n, y + .1, zz - .01), .022, h - .1, .022, c) for i in range(n)]
        n = int(out / .14); [vbar(g, (x, y + .1, z + out * (i + .5) / n), .022, h - .1, .022, c, Z, -X if x < 0 else X) for x in (x0 + .03, x1 - .03) for i in range(n)]

    def done(s): return {"main": s.m, "det": s.d}


def _post(g, x, z, y0, y1, w=.16, t=.10, c=WOODD): vbar(g, (x - w / 2, y0, z), w, y1 - y0, t, c, layer=WOOD)


# ================================================================ 1 拉面店：深木竖板 + 红，暖帘、红灯笼、木格推拉门、蒸汽管；二楼米灰墙 + 木带；平入黑瓦
def shop_ramen(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.42; wd = C(.62, .40, .28); wall = C(.93, .88, .78); tile = C(.36, .39, .44); zb = -D + .1
    s.base(zf, C(.60, .60, .62)); s.room(L + .5, R - .5, zf, 1.8, 2.95, WOOD, C(.52, .42, .34), C(.86, .70, .48), "shopwin_ramen", cc=C(.60, .44, .30))
    ox, ow = .35, R - L - .7; s.front(L, R, zf, 3.55, PLANK_V, wd, [(ox, 0, ow, 2.62)]); s.hit(6.4, [(L + .35, L + 2.0)], 4.0, -1.5); s.skirt(3.55, 4.0, zf, -1.5, PLANK_V, C(.56, .40, .31)); s.rear(2.7); s.walls(L, R, zb, zf, FY, 3.55, PLANK_V, C(.56, .40, .31), skip="S", N=[(1.0, .9, 1.4, 1.1, "win_frost", "bars", BRONZE), (3.9, 0, .9, 2.0, "door_home_3", "none")], W=[(2.4, 1.5, .8, .6, "win_frost", "bars", BRONZE)])
    # 门脸：左边半截木墙 + 格窗，右边三扇推拉门（开一扇），红色横梁
    a = L + .35; b = R - .35; m.face((a, FY, zf - .04), X, 1.65, .86, Z, PLANK_V, dim(wd, .6), dim(wd, .95)); hbar(d, (a, FY + .86, zf - .04), 1.65, .07, .14, C(.72, .50, .32), layer=WOOD); s.lattice(a, a + 1.65, FY + .93, 2.40, zf - .06, C(.38, .23, .16), .13)
    for x in (a, a + 1.69, b): _post(d, x, zf - .02, FY, 2.74, .15, .12, C(.36, .22, .16))
    hbar(d, (a, 2.34, zf - .02), b - a, .12, .13, C(.74, .20, .15)); s.lattice(a, b, 2.46, 2.66, zf - .10, C(.55, .36, .24), .18, .03, .04, 1)
    s.leaf(a + 1.80, FY, zf - .14, 1.0, 2.2, C(.66, .43, .28)); s.leaf(b - 1.08, FY, zf - .14, 1.0, 2.2, C(.66, .43, .28)); s.leaf(b - 1.20, FY, zf - .20, 1.0, 2.2, C(.60, .39, .25))
    noren(d, a + 1.86, 2.30, zf + .20, b - a - 2.0, .86, "noren_ramen", seg=8)
    # 店里：吧台、高凳、汤桶、吊灯
    zz = zf - 1.1; s.counter(a + .3, b - 1.35, zz - .32, zz, .98, C(.66, .30, .20), C(.80, .58, .36)); [stool(d, (x, FY, zz + .36), .68, C(.80, .22, .16), .15) for x in (a + .8, a + 1.5, a + 2.3, a + 3.0)]
    for x in (a + .7, a + 1.25): d.prism((x, FY + .98, zz - .16), 8, .20, .20, .34, FLAT, C(.62, .64, .68, .1), C(.86, .87, .88, .15))
    for x in (a + 1.9, a + 2.5): d.prism((x, FY + .98, zz - .12), 7, .07, .12, .09, FLAT, C(.80, .22, .16, .1), C(.95, .92, .86, .2))
    [pendant(d, (x, 2.22, zz + .1), 2.95, C(.70, .18, .13)) for x in (a + 1.1, a + 2.5, a + 3.9)]
    # 檐、招牌、灯笼
    s.pent(L - .02, R + .02, zf - 1.1, 4.30, .52, 3.46, KAWARA, tile, drop=zf, side=-1, disc_=True); s.sign(.35, 4.22, -.62, 4.2, .72, "fascia_ramen", C(.30, .18, .13), .12, lamps=3); [d.beam((x, 3.9, -.75), (x, 4.6, -.75), .07, .07, FLAT, IRON) for x in (-1.3, 2.0)]
    [lantern(d, (x, 2.86, .22), .19, .50, e=.40) for x in (a + .35, a + 1.15, b - .30)]
    # 蒸汽管（右侧贴墙上屋顶）、换气扇
    c = C(.78, .80, .83); x = R - .26; m.tube([(x, 3.0, zf + .02), (x, 3.0, zf + .30)], .15, c, 8); d.tube([(x, 2.96, zf + .28), (x, 3.28, zf + .30)], .15, c, 8)
    # 二楼
    z2 = -1.5; s.walls(L + .3, R - .3, zb + .5, z2, 4.0, 6.4, PLASTER, wall, lo=.9, side=(PLASTER, C(.90, .85, .76)), S=[(.7, .65, 1.7, 1.25, "win_curtain_1", "rail", C(.42, .30, .23)), (3.2, .65, 1.7, 1.25, "win_room_3", "alu", C(.42, .30, .23))], N=[(1.2, .7, 1.5, 1.1, "win_curtain_0"), (3.9, .7, .9, 1.0, "win_frost")], E=[(3.0, .8, 1.2, 1.0, "win_curtain_4")], W=[(2.5, .8, .8, .8, "win_frost")])
    for y in (4.36, 6.14): hbar(d, (L + .3, y, z2), R - L - .6, .13, .05, C(.42, .27, .19), layer=WOOD)
    for x in (L + .38, -.05, R - .38): _post(d, x, z2, 4.05, 6.3, .15, .06, C(.42, .27, .19))
    s.gable(L + .3, R - .3, zb + .5, z2, 6.4, 1.9, KAWARA, tile, "x", .62, .32, PLASTER, C(.90, .85, .76)); rafters(d, L + .02, R - .02, z2, 6.4 - .1, z2 + .56, 6.4 - .56 * 1.9 / 4.6 - .06, .5); tiles_eave(d, L, R, 6.27, z2 + .62, tile, .42); gutter(d, L, R, 6.10, z2 + .70, BRONZE, z2, side=1, low=4.2)
    x = R - .42; m.tube([(x, 3.9, z2 + .26), (x, 7.5, z2 + .26)], .15, c, 8); d.prism((x, 7.56, z2 + .26), 8, .26, .04, .16, FLAT, dim(c, .8), c); [d.beam((x - .2, y, z2 + .05), (x + .2, y, z2 + .05), .04, .2, FLAT, IRON) for y in (4.7, 6.0)]
    ac(d, (L + .75, 4.28, z2 + .32), 0, pipe=None); s.antenna(L + 1.2, 8.1, -5.6); meter(d, (R + .0, 1.5, -3.2), -Z, X); hood(d, (R, 2.5, -4.2), -Z, X)
    # 门口
    aframe(d, (b - .1, FY, .12), "menu_0", -.25); d.box((L + .42, FY, -.16), (.46, .32, .34), .1, FLAT, C(.82, .62, .12), C(.96, .76, .18), topc=C(.40, .30, .10)); d.box((L + .44, FY + .33, -.16), (.46, .32, .34), -.06, FLAT, C(.70, .20, .14), C(.86, .28, .20), topc=C(.30, .10, .08)); pot(d, (L + 1.15, FY, -.12), .15, .26, C(.40, .42, .46), "bush", .72, s.rng, False)


# ================================================================ 2 咖啡馆：棕色横鱼鳞板 + 浅木推拉门 + 立体红字 + 大窗 + 灰褐砖裙（f_027 右侧那家）
def shop_cafe(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.62; br = C(.88, .57, .37); dk = C(.52, .35, .26); lt = C(.97, .74, .50); zb = -D + .1; plas = C(.93, .91, .87)
    s.base(zf, C(.72, .71, .70)); s.room(L + 2.3, R - .35, zf, 1.8, 3.0, WOOD, C(.62, .47, .35), C(.90, .80, .64), "shopwin_cafe", cc=C(.66, .50, .36), wl=PLASTER)
    w = R - L; da, db = 2.45, 4.95; wa, wb = 5.35, w - .35; s.front(L, R, zf, 3.62, PLASTER, plas, [(da, 0, db - da, 2.78), (wa, .92, wb - wa, 1.86)], dp=.2); s.hit(6.6, [(L + 4.95, R)], 4.0, -1.9); s.skirt(3.62, 4.0, zf, -1.9, PLANK_H, C(.70, .49, .36)); s.rear(2.8); s.walls(L, R, zb, zf, FY, 3.62, PLANK_H, C(.70, .49, .36), skip="S", N=[(.9, .9, 1.5, 1.1, "win_frost"), (4.4, 0, .9, 2.0, "door_home_1", "none"), (6.2, 1.2, .8, .7, "win_frost")], E=[(2.6, 1.0, 1.4, 1.1, "win_room_2")], W=[(5.0, 1.0, 1.4, 1.1, "win_curtain_1")])
    # 左：鱼鳞板整片（两根立柱夹住）；板上一只木窗
    lap(m, (L + .18, FY, zf + .02), X, Z, 2.10, 3.30, br)
    for x, q in ((L + .10, .20), (L + 2.36, .20), (L + 5.14, .34), (R - .16, .24)): _post(d, x, zf, FY, 3.5, q, .12, dk)
    # 中：门套（深框）+ 浅木推拉门两扇（左扇推开一半）+ 上亮子 + 门头板 + 立体字
    a, b = L + da, L + db; s.leaf(b - 1.22, FY, zf - .16, 1.2, 2.2, lt, 6, .62); s.leaf(b - 1.36, FY, zf - .22, 1.2, 2.2, dim(lt, .92), 6, .62); hbar(d, (a, FY + 2.2, zf - .12), b - a, .10, .18, dk); s.lattice(a, b, FY + 2.3, FY + 2.78, zf - .14, lt, .25, .035, .05, 1); vbar(d, (a, FY, zf - .18), .09, 2.2, .16, dk); vbar(d, (b - .09, FY, zf - .18), .09, 2.2, .16, dk)
    m.strip((a - .06, 2.92, zf), X, Z, b - a + .12, .60, .09, br, WOOD); strokes(m, (a + .16, 3.04, zf + .10), "COFFEE", .37, C(.95, .36, .18, .24), .20, .08, .32)
    # 右：大窗（深褐框、三格 + 上亮子）、窗台木沿、下面灰褐长砖
    a, b = L + wa, L + wb; s.glaze(a, b, FY + .92, FY + 2.78, zf - .12, C(.24, .17, .14), 3, (.76,), .08, .10); hbar(d, (a - .12, FY + .84, zf), b - a + .22, .09, .12, C(.66, .40, .28), layer=WOOD, ends=True); m.face((L + 5.30, FY, zf + .02), X, w - 5.58, .84, Z, SIDING, C(.46, .41, .40), C(.60, .54, .52))
    d.slab((a, FY + .92, zf - .2), (b, FY + .92, zf - .2), (b, FY + .92, zf - .62), (a, FY + .92, zf - .62), FLAT, C(.78, .56, .36, .12), n=UP); m.face((a, FY, zf - .62), X, b - a, .92, -Z, FLAT, C(.6, .45, .32, .1))
    for i, x in enumerate((a + .35, a + .95, a + 1.6)): pot(d, (x, FY + .92, zf - .42), .085, .15, (WHITE, TERRA, C(.35, .45, .50))[i], ("grass", "bush", "flower")[i], .42, s.rng, False, (None, None, C(.96, .80, .40))[i])
    hbar(d, (L + 5.32, 3.08, zf), w - 5.6, .09, .05, dk, layer=WOOD); hood(d, (R - .95, 3.22, zf + .0), w=.2)
    # 店里：吧台 + 机器 + 杯架 + 吊灯 + 小圆桌
    zz = zf - 1.15; s.counter(L + 4.0, R - .9, zz - .34, zz, 1.0, C(.36, .46, .42), C(.84, .64, .42)); d.box((L + 5.3, FY + 1.0, zz - .17), (.62, .42, .34), 0, FLAT, C(.50, .52, .55, .1), C(.82, .83, .85, .15)); d.prism((L + 4.5, FY + 1.0, zz - .17), 7, .11, .08, .26, FLAT, C(.75, .55, .32, .2), C(.95, .88, .70, .3)); d.box((L + 6.5, FY + 1.0, zz - .17), (.72, .30, .30), 0, FLAT, C(.70, .52, .34, .15), C(.95, .80, .55, .25))
    [pendant(d, (x, 2.28, zz + .15), 3.0, C(.18, .30, .27)) for x in (L + 4.4, L + 5.6, L + 6.8)]; stool(d, (L + 4.7, FY, zz + .40), .66, C(.72, .48, .30)); stool(d, (L + 5.9, FY, zz + .42), .66, C(.72, .48, .30)); s.shelf(L + 2.42, L + 3.3, FY + 1.25, zf - 1.75, ["plush_row", "books_row"], .34, .22)
    # 披檐（铁皮）+ 檐沟 + 椽子
    s.pent(L - .04, R + .04, -1.9, 4.28, .46, 3.50, METALROOF, C(.36, .31, .31), drop=zf, side=1)
    # 二楼退后，山墙朝街：白灰墙 + 深木带 + 通长木窗
    z2 = -1.9; x0, x1 = L + .5, R - .9; s.walls(x0, x1, zb + .3, z2, 4.0, 6.5, PLASTER, plas, lo=.9, side=(PLASTER, C(.90, .88, .83)), S=[(1.0, .72, 2.3, 1.35, "win_curtain_0", "grid", dk), (4.4, .72, 1.5, 1.35, "win_room_0", "grid", dk)], N=[(1.0, .7, 1.4, 1.1, "win_room_1"), (4.3, .7, 1.4, 1.1, "win_curtain_2")], E=[(2.4, .8, 1.3, 1.0, "win_curtain_3", "shut")], W=[(3.6, .8, 1.3, 1.0, "win_curtain_5")])
    for y in (4.44, 6.36): hbar(d, (x0, y, z2), x1 - x0, .15, .06, dk, layer=WOOD)
    for x in (x0 + .09, x0 + 3.85, x1 - .09): _post(d, x, z2, 4.05, 6.4, .16, .07, dk)
    s.gable(x0, x1, zb + .3, z2, 6.5, 2.1, METALROOF, C(.40, .37, .38), "z", .48, .55, PLANK_H, br, vent=False)
    hw = (x1 - x0) / 2; lap(m, (x0, 6.5, z2 + .01), X, Z, x1 - x0, 1.98, br, half=lambda y: hw * max(0, 1 - y / 2.1)); d.face((x0 + hw - .30, 7.28, z2 + .10), X, .60, .46, Z, FLAT, dk); s.vent_gable(V(x0 + hw - .24, 7.34, z2 + .10), X, Z)
    for q in (-1, 1): xx = x0 - .5 if q < 0 else x1 + .5; d.tube([(xx, 6.10, z2 + .5), (xx, 6.10, zb - .2)], .06, BRONZE, 6)
    ac(d, (x1 + .42, 4.28, z2 - .9), 0, pipe=None); s.antenna(x0 + 2.2, 7.6, -7.0, 1.8); hood(d, (R, 2.4, -3.4), -Z, X); meter(d, (L, 1.4, -2.6), Z, -X, 0); meter(d, (R, .7, -5.4), -Z, X, 1)
    # 门口：壁灯、小黑板、木花架、红高凳
    d.box((L + 2.36, 2.46, zf + .22), (.13, .22, .13), 0, FLAT, C(1, .84, .55, .7), topc=INK); d.beam((L + 2.36, 2.76, zf + .12), (L + 2.36, 2.70, zf + .24), .03, .03, FLAT, INK)
    aframe(d, (L + 5.2, FY - .12, .30), "menu_1", .2); stool(d, (L + 2.1, FY, -.22), .78, REDP, .17); pot(d, (L + .5, FY, -.20), .20, .40, TERRA, "bush", 1.05, s.rng)
    for i, x in enumerate((L + 5.85, L + 6.5, L + 7.1)): pot(d, (x, 0, .28 - .03 * i), (.16, .13, .15)[i], (.30, .24, .28)[i], (C(.62, .60, .60), TERRA, TERRA)[i], ("grass", "flower", "flower")[i], (1.0, .85, .85)[i], s.rng, i > 0, (None, C(.97, .80, .30), C(.95, .72, .80))[i])


# ================================================================ 3 面包店：奶油抹灰 + 红砖裙 + 条纹雨棚 + 橱窗面包；二楼高窗带花箱，平屋顶小露台 + 砖烟囱
def shop_bakery(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.5; cr = C(.96, .88, .72); gr = C(.30, .48, .44); zb = -D + .1; w = R - L
    s.base(zf, C(.74, .70, .66)); s.room(L + .45, R - .45, zf, 1.7, 2.95, TILE_S, C(.86, .76, .64), C(.97, .88, .70), "shopwin_bakery", cc=C(.88, .78, .62))
    s.side(1, 6.9, zf, (4.0,), (), C(.97, .92, .80), C(.88, .80, .66)); s.side(-1, 6.9, zf, (4.0,), ((.40, 4.8),), C(.97, .92, .80), C(.88, .80, .66)); s.rear(2.25); s.front(L, R, zf, 4.0, PLASTER, cr, [(.45, .72, 3.5, 1.86), (4.45, 0, 1.75, 2.58)], dp=.2); s.hit(6.2, [(L + .2, L + 4.3)]); s.walls(L, R, zb, zf, FY, 4.0, SIDING, C(.90, .83, .72), skip="S", N=[(1.0, 0, .95, 2.05, "door_home_2", "none"), (3.0, 1.0, 1.6, 1.0, "win_frost", "bars")], E=[(3.0, 1.2, 1.1, .9, "win_room_1")])
    m.face((L, FY, zf + .03), X, 4.4, .66, Z, BRICK, dim(WHITE, .8), WHITE); m.face((L + 6.25, FY, zf + .03), X, w - 6.25, .66, Z, BRICK, dim(WHITE, .8), WHITE); hbar(d, (L, FY + .66, zf), 4.4, .08, .12, C(.90, .84, .74), ends=True)
    a, b = L + .45, L + 3.95; s.glaze(a, b, FY + .74, FY + 2.58, zf - .12, gr, 4, (.80,), .075, .10)
    # 橱窗斜托盘 + 立体面包
    for i, (z, y) in enumerate(((zf - .34, .80), (zf - .64, 1.10), (zf - .94, 1.40))):
        d.box(((a + b) / 2, FY, z - .10), (b - a, y - .02, .28), 0, FLAT, C(.62, .46, .32, .1), C(.80, .62, .44, .16), sides=1)
        [d.atlas((a + (b - a) * j / 3, FY + y, z + .06), X, V(0, .9, .42), (b - a) / 3, .30, GOODS, atlas.rect("bakery_tray"), C(1, 1, 1, .24), up=V(0, .42, -.9)) for j in range(3)]
    bc = C(.84, .50, .22, .28); bh = C(1.0, .82, .50, .34)
    for i in range(5): d.blob((a + .40 + i * .68, FY + .94, zf - .34), (.17, .10, .11) if i % 2 else (.12, .12, .12), bc, bh, 7, 4)
    for i in range(4): x = b + .85 + .16 * i; d.tube([(x, FY + .42, zf - 1.28), (x + .03, FY + .80, zf - 1.24), (x + .05, FY + 1.18, zf - 1.16)], [.035, .055, .03], bh, 5)
    d.prism((b + 1.1, FY, zf - 1.24), 7, .24, .30, .50, LATTICE, C(.60, .42, .26, .1), C(.80, .60, .38, .12), cap=False)
    # 门：绿框双扇，一扇敞开贴在里侧
    a, b = L + 4.45, L + 6.2; s.glaze(a, b, FY + 2.1, FY + 2.58, zf - .12, gr, 3, (), .07, .12); s.leaf(b - .86, FY, zf - .14, .84, 2.1, gr, 2, .70, True, .05, .03); vbar(d, (a, FY, zf - .12), .08, 2.1, .12, gr); vbar(d, (b - .08, FY, zf - .12), .08, 2.1, .12, gr); [pendant(d, (x, 2.25, zf - .9), 2.95, C(.85, .62, .30), .16, True) for x in (L + 1.4, L + 3.0, L + 5.2)]
    # 雨棚 + 招牌 + 腰线
    awning(d, L + .25, L + 4.15, 3.02, zf + .02, 1.05, .42, C(.83, .30, .22), C(.97, .93, .84), .33); m.slab((L + .25, 3.0, zf + .02), (L + 4.15, 3.0, zf + .02), (L + 4.15, 2.58, zf + 1.04), (L + .25, 2.58, zf + 1.04), FLAT, C(.90, .55, .48), n=V(0, 1, .4)); awning(d, L + 4.4, L + 6.3, 3.02, zf + .02, .72, .34, C(.83, .30, .22), C(.97, .93, .84), .32)
    s.sign(0, 3.16, zf, 4.5, .62, "fascia_bakery", gr, .08, lamps=3, lc=C(.22, .34, .32)); hbar(m, (L, 3.90, zf), w, .16, .14, C(.98, .94, .84), ends=True); hbar(d, (L, 4.06, zf), w, .05, .20, C(.98, .95, .88), ends=True)
    # 二楼：三扇竖窗 + 木百叶 + 花箱
    S2 = [(.75, .62, .95, 1.55, "win_curtain_0", "sash", WHITE), (2.96, .62, .95, 1.55, "win_room_2", "box", WHITE), (5.17, .62, .95, 1.55, "win_curtain_4", "sash", WHITE)]; s.walls(L, R, zb, zf, 4.0, 6.9, PLASTER, cr, lo=.94, side=(SIDING, C(.90, .83, .72)), S=S2, N=[(1.2, .8, 1.5, 1.1, "win_curtain_2"), (4.2, .8, 1.0, 1.1, "win_frost")], E=[(3.0, .8, 1.2, 1.1, "win_curtain_5")], W=[(4.0, .8, 1.2, 1.1, "win_room_5")])
    for h in S2:
        for x in (h[0] - .50, h[0] + h[2] + .06): o = V(L + x, 4.0 + h[1], zf); d.strip(o, X, Z, .44, h[3], .05, gr); [hbar(d, o + V(.05, .12 + .24 * i, .05), .34, .05, .03, up1(gr, 1.15)) for i in range(6)]
        hbar(d, (L + h[0] - .08, 4.0 + h[1] + h[3] + .04, zf), h[2] + .16, .12, .08, C(.98, .95, .88), ends=True)
    hbar(m, (L, 6.62, zf), w, .16, .12, C(.98, .94, .84), ends=True); s.flat_roof(L, R, zb, zf, 6.95, cr, .75, C(.90, .84, .74)); yr = s.yr
    # 屋顶：木地板小露台 + 花架棚 + 砖烟囱 + 楼梯间
    m.box((L + 2.3, yr, -2.5), (3.6, .12, 3.2), 0, PLANK_H, C(.60, .45, .33), C(.74, .56, .40)); m.box((R - 1.3, yr, -7.4), (2.2, 2.3, 2.8), 0, SIDING, C(.84, .78, .68), C(.93, .86, .75), top=ROOFTAR, topc=C(.62, .62, .64)); s.solidbox(R - 2.4, R - .2, -8.8, -6.0, yr, yr + 2.3); m.box((L + .7, yr, -8.6), (.7, 2.2, .7), 0, BRICK, dim(WHITE, .85), WHITE); m.box((L + .7, yr + 2.2, -8.6), (.84, .12, .84), 0, FLAT, C(.80, .74, .68)); d.prism((L + .7, yr + 2.32, -8.6), 7, .16, .13, .34, FLAT, C(.70, .36, .26), C(.82, .45, .32))
    for x in (L + .8, L + 3.8):
        for z in (-1.2, -3.8): d.beam((x, yr + .1, z), (x, yr + 2.3, z), .10, .10, WOOD, WOODC)
        d.beam((x, yr + 2.32, -.95), (x, yr + 2.32, -4.05), .08, .14, WOOD, WOODC)
    for i in range(6): d.beam((L + .5, yr + 2.42, -1.2 - .52 * i), (L + 4.1, yr + 2.42, -1.2 - .52 * i), .06, .08, FLAT, up1(WOODC, 1.1))
    for i in range(5): d.card((L + 1.0 + .6 * i, yr + 2.45, -1.2 - .5 * (i % 3)), .75, 7, V(0, 1, .3), LEAF_LO, LEAF_HI)
    pot(d, (L + .7, yr + .12, -.95), .2, .36, TERRA, "bush", 1.0, s.rng); pot(d, (L + 3.9, yr + .12, -1.0), .2, .36, C(.80, .80, .78), "grass", 1.2, s.rng); d.face((R - 1.9, yr, -5.98), X, .8, 1.9, Z, FLAT, C(.42, .52, .50), C(.50, .60, .58)); ac(d, (R - 1.3, yr + .06, -5.2), 0)
    d.tube([(R - .14, 6.2, zf + .08), (R - .14, .25, zf + .08), (R - .14, .16, zf + .2)], .05, C(.88, .82, .72), 6); meter(d, (R, 1.4, -2.2), -Z, X)
    # 门口
    aframe(d, (L + 4.2, FY, -.02), "menu_3", .15, C(.80, .58, .38)); pot(d, (L + 6.55, FY, -.16), .19, .36, C(.88, .86, .82), "bush", .95, s.rng, False); d.box((L + 1.5, 0, .22), (1.9, .30, .30), 0, PLANK_H, C(.60, .42, .28), C(.76, .54, .36), topc=C(.20, .15, .12)); [green(d, (L + .85 + .42 * i, .30, .22), "flower", .85, s.rng, (C(.96, .90, .92), C(.95, .62, .70), C(.98, .82, .42), C(.95, .62, .70))[i], 2) for i in range(4)]


# ================================================================ 4 花店：整面敞开，花桶成阶；鼠尾草绿横板，二楼阳台晾衣，爬藤；绿色铁皮单坡
FLOWERS = [C(.95, .42, .46), C(.98, .78, .30), C(.96, .70, .80), C(.95, .93, .90), C(.70, .55, .86), C(.97, .58, .36), C(.86, .28, .40)]
def bucket(g, p, fc, s=1.0, c=C(.66, .70, .74), rng=None, tall=False):
    p = np.asarray(p, float); h = .34 * s; g.prism(p, 7, .11 * s, .15 * s, h, FLAT, dim(c, .7), c, cap=False); g.prism(p + UP * h * .9, 7, .14 * s, .14 * s, .01, FLAT, C(.14, .22, .12)); g.card(p + UP * (h + .12 * s), .42 * s, 1, V(0, .6, .8), LEAF_LO, mix(LEAF_LO, LEAF_HI, .7))
    for i in range(3): a = i * 2.1 + p[0] * 3; g.card(p + V(np.cos(a) * .07, h / s + .20 + .06 * i + (.14 if tall else 0), np.sin(a) * .06) * s, (.36 if not tall else .42) * s, 2 if i != 1 else 3, V(np.cos(a) * .5, .6, .7), dim(fc, .72), fc)


def shop_florist(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.95; sg = C(.64, .74, .66); wh = C(.95, .94, .90); zb = -D + .1; w = R - L
    s.base(zf, C(.70, .69, .68)); s.room(L + .35, R - .35, zf, 1.8, 3.05, SLAB, C(.66, .64, .62), C(.88, .90, .82), "shopwin_florist", cc=C(.90, .89, .84), wl=PLANK_V)
    s.rear(); s.side(1, 6.2, -.1, (3.35,), ((.62, 4.2),), wh, wh); s.front(L, R, zf, 3.35, PLANK_V, wh, [(.35, 0, w - .7, 2.72)], dp=.16); s.hit(6.3); s.solidbox(L, R, zf, -.02, 3.35, 6.3); s.walls(L, R, zb, zf, FY, 3.35, SIDING, sg, skip="S", N=[(.8, 0, .9, 2.0, "door_home_1", "none"), (2.6, 1.0, 1.4, 1.0, "win_frost")], W=[(3.0, 1.2, 1.0, .8, "win_frost")])
    for x in (L + .20, R - .20): _post(d, x, zf, FY, 3.3, .26, .10, up1(wh, 1.02))
    # 侧翼墙（二楼挑出来压在上头，底下是门廊）
    m.box((L + .09, FY, zf / 2 - .02), (.18, 3.2, -zf - .1), 0, PLASTER, dim(wh, .8), wh); m.box((R - .09, FY, zf / 2 - .02), (.18, 3.2, -zf - .1), 0, PLASTER, dim(wh, .8), wh)
    # 阶梯花架（左右两组，中间留路）+ 店里花架
    woo = C(.74, .56, .40); rng = s.rng; n = 0
    for x0, x1 in ((L + .32, L + 1.75), (R - 1.75, R - .32)):
        for i, (z, y) in enumerate(((-.12, .0), (-.46, .26), (-.80, .52))):
            if y: d.box(((x0 + x1) / 2, FY, z), (x1 - x0, y, .32), 0, PLANK_H, dim(woo, .6), woo, sides=13)
            for j in range(3): bucket(d, (x0 + .25 + (x1 - x0 - .5) * j / 2, FY + y, z), FLOWERS[n % 7], 1.0 - .05 * i, (C(.66, .70, .74), C(.80, .80, .78), C(.46, .56, .60))[(n + i) % 3], rng, (n + i) % 4 == 1); n += 1
    for j in range(3): bucket(d, (L + .8 + j * .5, .0, .30), FLOWERS[(j * 2 + 1) % 7], .95, C(.62, .66, .70), rng)
    z = zf - 1.35; s.counter(-.2, R - .8, z - .3, z + .1, .90, C(.70, .80, .74), C(.82, .64, .44)); [bucket(d, (x, FY + .9, z - .1), FLOWERS[i + 2], .8, WHITE, rng) for i, x in enumerate((.1, 1.4))]
    s.shelf(L + .45, -.5, FY + .5, zf - 1.75, ["crate_flower", "crate_flower", "crate_flower"], .55, .3, C(.80, .64, .46), .25); [pendant(d, (x, 2.35, zf - .8), 3.05, WHITE, .2) for x in (-1.2, .2, 1.5)]
    for i in range(3): p = V(L + .8 + 1.6 * i, 2.50, zf - .42); d.prism(p, 6, .09, .13, .14, FLAT, TERRA, cap=True); d.beam(p + UP * .14, p + UP * .5, .012, .012, FLAT, INK); vine(d, [p + V(0, .16, .04), p + V(0, -.30, .10)], 5, .30, .10, s.rng)      # 门里吊盆
    # 雨棚 + 招牌
    awning(m, L + .05, R - .05, 3.28, .0, 1.0, .40, C(.24, .47, .36), C(.20, .42, .32), .42, .26); m.slab((L, 3.35, zf), (R, 3.35, zf), (R, 3.35, 0), (L, 3.35, 0), FLAT, dim(wh, .75), n=-UP); s.sign(0, 3.44, 0, 3.7, .60, "fascia_florist", C(.24, .40, .32), .07, lamps=2, lc=C(.18, .30, .25))
    # 二楼：压到街边线，中间凹阳台
    zz = -.02; a, b = L + 1.9, R - .3; s.walls(L, R, zb, zz, 3.35, 6.5, SIDING, sg, lo=.92, S=[(.45, 1.45, 1.05, 1.2, "win_curtain_3", "alu", WHITE), (1.9, .78, b - a, 2.05, None)], dp=.95, N=[(.9, 1.3, 1.5, 1.1, "win_curtain_0"), (3.3, 1.5, .9, .8, "win_frost")], E=[(3.2, 1.3, 1.2, 1.1, "win_curtain_2", "shut")], W=[(5.0, 1.3, 1.2, 1.1, "win_room_1")])
    m.wall((a, 4.13, zz - .95), X, Z, b - a, 2.05, PLASTER, dim(wh, .75), [(.35, .0, 1.8, 1.85)], .08, hi=wh); s.win(V(a + .35, 4.13, zz - .95), X, Z, 1.8, 1.85, "win_curtain_1", "alu", .08, ALU); ac(d, (b - .5, 4.14, zz - .68), 0, .74, .54, .28, False, pipe=1.6)
    hbar(d, (a, 5.08, zz - .06), b - a, .07, .07, WHITE); n = 18; [vbar(m, (a + (b - a) * (i + .5) / n, 4.13, zz - .05), .03, .95, .03, WHITE) for i in range(n)]; s.laundry(a + .1, b - .9, 5.95, zz - .45, 3)
    hbar(d, (L, 4.02, zz), w, .10, .05, wh, ends=True); [vbar(d, (x, 3.4, zz), .13, 3.05, .05, wh) for x in (L, R - .13)]
    # 单坡绿铁皮屋顶（前低后高）+ 天窗
    c = C(.34, .50, .44); slope(m, (L - .04, 6.42, .42), (R + .04, 6.42, .42), (R + .04, 8.15, zb - .3), (L - .04, 8.15, zb - .3), METALROOF, c, .12, C(.80, .80, .76)); k = (8.15 - 6.42) / (.42 - zb + .3); yf = 6.42 + k * .42 - .10; yb = 6.42 + k * (.42 - zb) - .10
    for x, nn in ((L, -X), (R, X)): m.slab((x, 6.5, zz), (x, 6.5, zb), (x, yb, zb), (x, yf + .02, zz), SIDING, sg, n=nn)
    m.slab((L, 6.5, zb), (R, 6.5, zb), (R, yb, zb), (L, yb, zb), SIDING, sg, n=-Z); m.solid((0, 6.2, (zz + zb) / 2), (zz - zb, .3, w), HP, 1.95); gutter(d, L - .04, R + .04, 6.28, .50, C(.80, .81, .80), zz, side=-1, low=3.6); rafters(d, L, R, zz, yf - .02, .36, 6.31, .55, C(.80, .80, .76))
    for x in (-1.3, 1.1): p = V(x, 6.42 + k * 3.6 + .02, .42 - 3.6); n = V(0, 1, k); n /= np.linalg.norm(n); u = V(0, k, -1) / np.hypot(1, k); m.slab(p, p + X * .9, p + X * .9 + u * 1.2, p + u * 1.2, FLAT, C(.20, .27, .34), C(.34, .44, .54), n=n); [d.beam(p + e + n * .03, p + f + n * .03, .07, .08, FLAT, C(.75, .78, .78)) for e, f in ((V(0, 0, 0), X * .9), (u * 1.2, X * .9 + u * 1.2), (V(0, 0, 0), u * 1.2), (X * .9, X * .9 + u * 1.2))]
    # 墙角爬藤：从地上的长盆爬到二楼窗边
    vine(d, [(L + .16, .35, .03), (L + .22, 2.4, .03), (L + .10, 3.9, .03), (L + .30, 5.0, .03)], 20, .42, .17, s.rng); vine(d, [(L + .25, 4.10, .04), (L + 1.5, 4.22, .04)], 9, .30, .08, s.rng); vine(d, [(L + .16, .45, .05), (L + .20, 1.3, .05)], 6, .46, .16, s.rng); d.box((L + .30, 0, .22), (.56, .34, .26), 0, FLAT, dim(TERRA, .8), TERRA, topc=C(.20, .15, .12))
    bucket(d, (L + 2.15, FY, -.22), FLOWERS[2], 1.1, C(.80, .80, .78), s.rng); d.prism((R - 1.95, FY, -.16), 7, .10, .12, .20, FLAT, C(.30, .50, .42), C(.42, .64, .54)); d.tube([(R - 1.86, FY + .05, -.16), (R - 1.62, FY + .24, -.14)], .018, C(.42, .64, .54), 4); meter(d, (R, 1.5, -3), -Z, X); hood(d, (R, 4.4, -5), -Z, X)


# ================================================================ 5 二手书店：看板建筑——铜绿正立面做成一面高牌，后头是瓦顶老木房；书车在门口
def shop_books(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.45; cu = C(.47, .64, .58); st = C(.86, .84, .78); wd = C(.50, .33, .23); zb = -D + .1; w = R - L; top = 7.5
    s.base(zf, C(.66, .65, .64)); s.room(L + .5, R - .5, zf, 1.8, 2.95, PLANK_H, C(.56, .42, .32), C(.80, .66, .46), "shopwin_books", cc=C(.70, .56, .40), wl=PLANK_V)
    m.flat((L, 3.9, zf), (R, 3.9, zf), (R, 3.9, zb), (L, 3.9, zb), UP, FLAT, C(.40, .30, .24)); s.rear(2.1); s.front(L, R, zf, 3.9, TILE_V, C(.58, .46, .38), [(.5, 0, w - 1.0, 2.6)], dp=.18); s.hit(6.6, [(L + .5, L + 1.9)]); s.walls(L, R, zb, zf, FY, 3.9, PLANK_H, C(.62, .48, .38), skip="S", N=[(.9, 0, .9, 2.0, "door_home_0", "none"), (2.8, 1.0, 1.6, 1.0, "win_frost", "bars", BRONZE)], W=[(4.4, 1.1, 1.2, 1.0, "win_curtain_1")])
    a, b = L + .5, R - .5; hbar(d, (a, FY + 2.12, zf - .12), b - a, .10, .14, wd, layer=WOOD); s.glaze(a, b, FY + 2.2, FY + 2.6, zf - .12, wd, 6, (), .05, .08); s.glaze(a, a + 1.4, FY, FY + 2.12, zf - .12, wd, 2, (.33,), .07, .10); m.face((a, FY, zf - .10), X, 1.4, .68, Z, PLANK_V, dim(wd, .6), wd); vbar(d, (b - .08, FY, zf - .12), .08, 2.12, .12, wd); s.leaf(b - 1.06, FY, zf - .18, 1.0, 2.12, wd, 3, .62)
    s.shelf(a + .06, a + 1.34, FY + .72, zf - .55, ["books_row", "books_row", "magazine"], .44, .26, wd)
    # 店里书架 + 书堆
    zz = zf - 1.75; s.shelf(a + 1.7, b - .1, FY + .1, zz, ["books_row"] * 5, .46, .30, C(.58, .40, .27), .26); s.shelf(a + .1, a + 1.5, FY + .1, zz, ["books_row"] * 5, .46, .30, C(.58, .40, .27), .26)
    cols = [C(.70, .28, .22), C(.26, .38, .52), C(.86, .78, .58), C(.32, .46, .36), C(.80, .56, .26)]
    for i in range(6): d.box((a + 2.1 + .02 * (i % 2), FY + .08 * i, zf - .75), (.36, .075, .26), .1 * (i % 3 - 1), FLAT, dim(cols[i % 5], .7), cols[i % 5], topc=C(.90, .86, .76))
    [pendant(d, (x, 2.3, zf - .9), 2.95, C(.80, .70, .48), .18) for x in (-1.2, .3, 1.7)]
    # 门口书车 ×2：斜面书格 + 轮子
    for x, yaw, l in ((L + 1.25, .06, 1.5), (R - 1.05, -.05, 1.25)):
        o = G(); [o.box((q, 0, 0), (.05, .92, .46), 0, WOOD, dim(wd, .8), up1(wd, 1.2)) for q in (-l / 2, l / 2)]
        for i, (y, z) in enumerate(((.16, .12), (.52, .0))): o.atlas((-l / 2 + .03, y, z + .10), X, V(0, .35, .94), l - .06, .30, GOODS, crop(atlas.rect("books_row"), 4.0, (l - .06) / .30), C(1, 1, 1, .06), up=V(0, .94, -.35)); o.slab((-l / 2, y, z - .22), (l / 2, y, z - .22), (l / 2, y, z + .20), (-l / 2, y, z + .20), FLAT, up1(wd, 1.15), n=UP); o.face((-l / 2, y - .05, z + .20), X, l, .10, Z, WOOD, up1(wd, 1.25))
        o.slab((-l / 2, .88, -.2), (l / 2, .88, -.2), (l / 2, .88, .14), (-l / 2, .88, .14), FLAT, up1(wd, 1.3), n=UP); q4 = atlas.rect("fascia_books"); o.atlas((-.37, .92, .0), X, Z, .74, .20, SIGN, (q4[0], q4[1], q4[0] + (q4[2] - q4[0]) * .64, q4[3]), C(1, 1, 1, .06)); [disc(o, (q, .04, .20), Z, .06, INK, 6) for q in (-l / 2 + .1, l / 2 - .1)]; d.add(o, (x, .0 if x > 0 else FY, .24 if x > 0 else -.02), yaw)
    # 招牌墙：铜绿板 + 线脚 + 三扇竖窗 + 山花
    s.sign(0, 3.02, zf, 4.9, .74, "fascia_books", C(.30, .22, .17), .10, lamps=3); hbar(m, (L, 3.92, zf), w, .14, .22, st, ends=True)
    S2 = [(w / 2 - 2.35, .75, .95, 1.6, "win_curtain_1", "sash", st), (w / 2 - .475, .75, .95, 1.6, "win_room_0", "sash", st), (w / 2 + 1.40, .75, .95, 1.6, "win_curtain_0", "sash", st)]; s.m.wall((L, 3.9, zf), X, Z, w, top - 3.9, SIDING, dim(cu, .90), [h[:4] for h in S2], .16, hi=up1(cu, 1.06))
    for h in S2: o = V(L + h[0], 3.9 + h[1], zf); s.win(o, X, Z, h[2], h[3], h[4], h[5], .16, h[6]); hbar(d, o + V(-.10, h[3] + .04, 0), h[2] + .2, .14, .10, st, ends=True); d.strip(o + V(h[2] / 2 - .07, h[3] + .02, .02), X, Z, .14, .22, .12, up1(st, 1.05)); vbar(d, o + V(-.10, 0, 0), .10, h[3], .05, st); vbar(d, o + V(h[2], 0, 0), .10, h[3], .05, st)
    for x in (L, -1.16, 1.0, R - .18): vbar(d, (x, 4.06, zf), .18, 2.75, .06, up1(cu, 1.12));
    for i in range(3): hbar(m, (L - .02 * i, 6.78 + .12 * i, zf), w + .04 * i, .12, .08 + .07 * i, up1(cu, 1.05 + .08 * i), ends=True)
    for i in range(14): d.strip((L + .12 + (w - .36) * i / 13, 6.62, zf), X, Z, .12, .15, .10, st)
    m.slab((-1.5, top, zf), (1.5, top, zf), (.75, top + .62, zf), (-.75, top + .62, zf), SIDING, up1(cu, 1.06), n=Z); m.slab((-1.5, top, zf - .25), (1.5, top, zf - .25), (.75, top + .62, zf - .25), (-.75, top + .62, zf - .25), FLAT, dim(cu, .7), n=-Z); d.beam((-.8, top + .64, zf - .12), (.8, top + .64, zf - .12), .36, .10, FLAT, st); d.beam((-1.6, top + .02, zf - .12), (-.75, top + .66, zf - .12), .34, .10, FLAT, st); d.beam((1.6, top + .02, zf - .12), (.75, top + .66, zf - .12), .34, .10, FLAT, st); disc(d, (0, top + .26, zf + .03), Z, .21, st, 12); disc(d, (0, top + .26, zf + .045), Z, .15, C(.75, .55, .30), 12)
    m.box((0, top - .02, zf - .12), (w, .08, .30), 0, FLAT, st); m.face((R, 3.9, zf - .25), -X, w, top - 3.9, -Z, FLAT, dim(cu, .6)); m.face((R, 3.9, zf), -Z, .25, top - 3.9, X, FLAT, dim(cu, .8)); m.face((L, 3.9, zf - .25), Z, .25, top - 3.9, -X, FLAT, dim(cu, .8)); s.solidbox(L, R, zf - .5, zf, 3.9, top)
    # 后头老木房 + 瓦顶
    s.walls(L + .3, R - .3, zb, zf - .5, 3.9, 6.1, PLANK_H, C(.60, .46, .36), skip="S", N=[(.8, .6, 1.6, 1.1, "win_curtain_2", "rail", BRONZE), (3.2, .6, 1.4, 1.1, "win_room_3", "alu", BRONZE)], E=[(2.0, .6, 1.4, 1.1, "win_curtain_5", "shut", BRONZE), (6.0, .6, 1.2, 1.0, "win_frost", "alu", BRONZE)], W=[(3.0, .6, 1.4, 1.1, "win_room_4", "alu", BRONZE)]); s.gable(L + .3, R - .3, zb, zf - .5, 6.1, 1.7, KAWARA, C(.42, .43, .46), "z", .30, .0, PLANK_H, C(.60, .46, .36), vent=False)
    s.gutside(6.1, 1.7, zb, zf)
    d.tube([(R - .10, 3.85, zf + .09), (R - .10, .3, zf + .09)], .045, dim(cu, .8), 6); meter(d, (L + .12, 1.45, zf), X, Z, 0); pot(d, (L + .30, FY, -.2), .13, .24, C(.45, .50, .55), "grass", .85, s.rng, False)


def _gutside(s, y, rise, zb, zf):
    k = rise / ((s.rt - s.lf - .6) / 2); [s.d.tube([(q * (s.h - .36 + .33), y - .30 * k - .02, zf - .6), (q * (s.h - .36 + .33), y - .30 * k - .02, zb)], .06, BRONZE, 6) for q in (-1, 1)]
S.gutside = _gutside


# ================================================================ 6 居酒屋：近黑木板 + 竖窗栅 + 提灯 + 犬矢来 + 酒樽；平房前檐 + 退后的二楼，庑殿瓦顶
def shop_izakaya(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.7; bk = C(.41, .31, .27); lt = C(.74, .50, .34); zb = -D + .1; w = R - L; tile = C(.30, .32, .36)
    s.base(zf, C(.46, .46, .49)); s.room(L + 2.9, R - .4, zf, 1.7, 2.85, SLAB, C(.46, .42, .40), C(.74, .52, .32), "shopwin_izakaya", cc=C(.42, .28, .20), wl=PLANK_V)
    s.front(L, R, zf, 3.45, PLANK_V, bk, [(.45, .95, 2.15, 1.25), (3.05, 0, w - 3.5, 2.45)], dp=.2); s.hit(5.9, [(L, L + 2.9)], 3.7, -2.0); s.skirt(3.45, 3.7, zf, -2.0, PLANK_V, dim(bk, 1.15)); s.rear(); s.walls(L, R, zb, zf, FY, 3.45, PLANK_V, dim(bk, 1.15), skip="S", N=[(.8, 0, .9, 2.0, "door_home_3", "none"), (3.0, 1.1, 1.4, .8, "win_frost", "bars", BRONZE)], E=[(3.5, 1.2, 1.0, .7, "win_frost", "bars", BRONZE)])
    # 左：障子透光的窗 + 竖窗栅；窗下犬矢来（弯竹栅）
    a = L + .45; m.atlas((a, FY + .95, zf - .2), X, Z, 2.15, 1.25, GOODS, crop(atlas.rect("win_shoji"), 1.0, 2.15 / 1.25), C(1, .90, .72, .40)); s.lattice(a, a + 2.15, FY + .95, FY + 2.2, zf - .08, C(.20, .15, .14), .105, .04, .10, 2); hbar(d, (a - .10, FY + .84, zf), 2.35, .11, .13, lt, layer=WOOD, ends=True); hbar(d, (a - .10, FY + 2.2, zf), 2.35, .11, .10, lt, layer=WOOD, ends=True)
    for i in range(13): x = a + .0 + 2.15 * i / 12; P = [V(x, FY, -.06), V(x, FY + .34, -.10), V(x, FY + .62, -.30), V(x, FY + .74, zf + .02)]; c = C(.78, .66, .40) if i % 2 else C(.70, .58, .34); [d.slab(P[j], P[j] + X * .09, P[j + 1] + X * .09, P[j + 1], FLAT, c, up1(c, 1.1), n=V(0, .4, 1)) for j in range(3)]
    for y, z in ((.34, -.07), (.64, -.27)): hbar(d, (a - .03, FY + y, z - .02), 2.3, .04, .04, C(.45, .34, .20))
    # 右：门，暖帘，格门
    a, b = L + 3.05, R - .45; [_post(d, x, zf - .02, FY, 2.75, .17, .12, lt) for x in (a, b)]; hbar(d, (a, FY + 2.2, zf - .10), b - a, .12, .18, lt, layer=WOOD); s.leaf(b - 1.22, FY, zf - .18, 1.2, 2.2, C(.45, .29, .20), 9, .45); s.leaf(b - 1.34, FY, zf - .24, 1.2, 2.2, C(.40, .26, .18), 9, .45); noren(d, a + .15, 2.28, zf + .16, b - a - .3, .95, "noren_izakaya", seg=8); m.face((a, FY + 2.32, zf - .12), X, b - a, .14, Z, WOOD, dim(lt, .8))
    zz = zf - 1.05; s.counter(a + .1, b - .5, zz - .32, zz, 1.0, C(.50, .33, .23), C(.74, .52, .34)); s.shelf(a + .2, b - .6, FY + 1.35, zz - .60, ["shelf_bottle", "shelf_bottle"], .42, .22, lt, .3); [pendant(d, (x, 2.2, zz + .1), 2.85, C(.75, .22, .15), .16) for x in (a + .6, a + 1.7)]; [d.prism((a + .5 + .4 * i, FY + 1.0, zz - .15), 6, .05, .035, .26, FLAT, (C(.20, .34, .24, .1), C(.42, .24, .14, .1), C(.75, .80, .78, .1))[i % 3]) for i in range(4)]
    # 檐
    s.pent(L - .03, R + .03, -2.0, 4.20, .50, 3.30, KAWARA, tile, C(.46, .31, .23), drop=zf, side=1, disc_=True, gc=C(.34, .26, .22)); [lantern(d, (x, 2.80, .16), .16, .40, C(.96, .88, .72), .45) for x in (L + .55, L + 1.15, L + 1.75)]; lantern(d, (a - .24, 2.35, zf + .40), .25, .72, C(.86, .18, .13), .40, k=12); d.beam((a - .24, 2.94, zf), (a - .24, 2.94, zf + .46), .04, .04, FLAT, INK)
    s.sign(L + 4.6, 2.74, zf, 2.5, .44, "fascia_izakaya", C(.24, .16, .13), .07); s.blade(L + .20, 4.05, -1.5, .52, 1.75, "vert_izakaya", c=C(.22, .17, .16))
    # 二楼退后：炭灰墙 + 通长障子窗 + 木栏
    z2 = -2.0; ch = C(.46, .44, .45); s.walls(L + .5, R - .5, zb + .5, z2, 3.7, 5.95, PLASTER, ch, lo=.92, side=(PLANK_V, dim(bk, 1.3)), S=[(.85, .72, w - 2.7, 1.10, "win_shoji", "none")], N=[(.9, .7, 1.4, 1.0, "win_curtain_4", "alu", BRONZE), (3.4, .7, 1.3, 1.0, "win_curtain_1", "alu", BRONZE)], E=[(2.0, .7, 1.3, 1.0, "win_curtain_0", "shut", BRONZE)]); a, b = L + 1.35, R - 1.35; s.glaze(a, b, 4.42, 5.52, z2 - .09, bk, 4, (.5,), .05, .06); hbar(d, (a - .1, 4.30, z2), b - a + .2, .12, .10, lt, layer=WOOD, ends=True)
    y = 4.42; [hbar(d, (a - .05, y + q, z2 + .20), b - a + .1, .05, .04, lt) for q in (.08, .56)]; [vbar(d, (a + (b - a) * i / 14, y, z2 + .20), .035, .58, .03, lt) for i in range(15)]
    # 庑殿瓦顶
    x0, x1, z0, z1, yy, o = L + .5, R - .5, zb + .5, z2, 5.95, .5; H = 1.9; h = (x1 - x0) / 2; k = H / h; ye = yy - o * k + .12; zA, zB = z1 - h, z0 + h; P = lambda x, z, t=0: V(x, ye + t, z); A, B, Cc, Dd = P(x0 - o, z1 + o), P(x1 + o, z1 + o), P(x1 + o, z0 - o), P(x0 - o, z0 - o); F, K = V(0, yy + H + .12, zA), V(0, yy + H + .12, zB); U = C(.42, .29, .22)
    for q in ((A, B, F, F), (B, Cc, K, F), (Cc, Dd, K, K), (Dd, A, F, K)): slope(m, *q, KAWARA, tile, .10, U, ends=(0, 0))
    ridge(m, F, K, tile); [d.beam(p + UP * .05, q + UP * .05, .20, .16, FLAT, up1(tile, 1.1)) for p, q in ((A, F), (B, F), (Cc, K), (Dd, K))]; tiles_eave(d, x0 - o, x1 + o, ye - .02, z1 + o, tile, .42); rafters(d, x0 - .4, x1 + .4, z1, yy, z1 + o - .05, ye - .12, .5); gutter(d, x0 - o, x1 + o, ye - .16, z1 + o + .08, C(.34, .26, .22), z2, side=-1, low=4.0)
    m.solid((0, 5.9, (zA + zB) / 2), (w - 1.2, 1.5, abs(zA - zB) + 2.4))
    # 门口：酒樽三个、盆栽、空调
    for i, (x, y) in enumerate(((R - .28, FY), (R - .80, FY), (R - .54, FY + .46))): p = V(x, y, -.26); d.prism(p, 9, .24, .24, .46, FLAT, C(.86, .80, .66), C(.97, .94, .84)); [d.prism(p + UP * q, 9, .25, .25, .03, FLAT, C(.58, .44, .26), cap=False) for q in (.05, .36)]; d.face(p + V(-.12, .14, .245), X, .24, .18, Z, FLAT, (C(.80, .20, .16), C(.18, .28, .50), C(.80, .20, .16))[i])
    ac(d, (R - .9, 4.02, z2 + .30), 0, pipe=None); pot(d, (L + .28, FY, -.28), .13, .26, C(.34, .36, .40), "bush", .7, s.rng, False); meter(d, (R, 1.5, -2.6), -Z, X); aframe(d, (L + 2.85, FY, -.22), "menu_2", .1, C(.46, .32, .24), .46, .78)


# ================================================================ 7 理发店：白瓷砖小方盒 + 薄铁棚 + 三色柱；二楼横条窗，屋顶晒一排毛巾
def shop_barber(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.35; wt = C(.95, .95, .94); bl = C(.22, .36, .56); zb = -D + .1; w = R - L
    s.base(zf, C(.70, .71, .73)); s.room(L + .4, R - .4, zf, 1.6, 2.85, CHECKER, WHITE, C(.80, .90, .90), "shopwin_barber", cc=C(.94, .95, .94), wl=TILE_S)
    s.side(1, 6.5, zf, (3.7,), ((.55, 4.3),), WHITE); s.side(-1, 6.5, zf, (3.7,), (), WHITE); s.rear(); s.front(L, R, zf, 3.7, TILE_S, wt, [(.4, .62, 2.6, 1.86), (3.5, 0, 1.25, 2.48)], dp=.2); s.hit(6.15, [(L, L + 3.3)]); s.walls(L, R, zb, zf, FY, 3.7, SIDING, C(.84, .85, .85), skip="S", N=[(.8, 0, .9, 2.0, "door_home_1", "none"), (2.6, 1.1, 1.3, .9, "win_frost")], E=[(3.2, 1.2, .9, .8, "win_frost")], W=[(4.0, 1.2, 1.2, .9, "win_curtain_5")])
    m.face((L, FY, zf + .025), X, 3.25, .56, Z, TILE_V, dim(bl, .75), bl); hbar(d, (L, FY + .56, zf), 3.3, .06, .07, wt, ends=True); s.glaze(L + .4, L + 3.0, FY + .62, FY + 2.48, zf - .12, C(.70, .73, .76), 2, (), .06, .10); d.face((L + .4, FY + 1.02, zf - .10), X, 2.6, .05, Z, FLAT, C(.82, .22, .20)); d.face((L + .4, FY + 1.10, zf - .10), X, 2.6, .05, Z, FLAT, bl)
    a, b = L + 3.5, L + 4.75; s.glaze(a, b, FY, FY + 2.48, zf - .12, C(.70, .73, .76), 1, (.86,), .07, .12); vbar(d, (a + .03, FY, zf - 1.0), .05, 2.1, .04, C(.70, .73, .76), Z, X)
    # 店里：理发椅两把 + 镜台 + 吊灯
    for x in (L + 1.0, L + 2.3):
        p = V(x, FY, zf - .85); rd = C(.66, .16, .16, .12); d.prism(p, 8, .22, .10, .10, FLAT, C(.65, .67, .70, .1)); d.prism(p + UP * .1, 6, .06, .06, .34, FLAT, C(.80, .82, .84, .1), cap=False); d.box(p + UP * .42, (.50, .14, .50), 0, FLAT, dim(rd, .8), rd); d.box(p + V(0, .52, -.22), (.46, .62, .12), 0, FLAT, dim(rd, .85), up1(rd, 1.15)); d.box(p + V(0, 1.16, -.22), (.26, .16, .09), 0, FLAT, rd); [d.box(p + V(q * .29, .56, .02), (.07, .18, .42), 0, FLAT, C(.82, .83, .85, .1)) for q in (-1, 1)]; d.box(p + V(0, .10, .36), (.34, .05, .18), 0, FLAT, C(.75, .77, .80, .1)); pendant(d, (x, 2.2, zf - .9), 2.85, WHITE, .16, True)
    s.counter(L + .45, L + 2.9, zf - 1.58, zf - 1.32, .85, C(.82, .84, .84), C(.95, .95, .94), FLAT, .02)
    # 铁皮薄棚 + 招牌 + 三色柱
    m.box((0, 2.80, zf + .46), (w - .1, .12, .92), 0, FLAT, C(.70, .72, .75), C(.82, .84, .86), bottom=True); d.face((L + .05, 2.835, zf + .932), X, w - .1, .05, Z, FLAT, C(.82, .22, .20)); [d.beam((x, 2.92, zf + .8), (x, 3.75, zf + .02), .03, .03, FLAT, IRON) for x in (L + .5, R - .5)]; s.sign(0, 3.30, zf, 4.2, .66, "fascia_barber", C(.92, .93, .93), .06, frame=False)
    p = V(L + 3.26, 1.15, zf + .17); H = 1.05; r = .105; k = 8; nr = 7; t = np.arange(k + 1) * 2 * np.pi / k; q = lambda i, j: p + V(np.cos(t[i] + j * .55) * r, H * j / nr, np.sin(t[i] + j * .55) * r); pc = [C(.95, .95, .95, .25), C(.84, .16, .18, .25), C(.95, .95, .95, .25), C(.16, .30, .70, .25)]
    for j in range(nr):
        for i in range(k): n = V(np.cos((t[i] + t[i + 1]) / 2 + (j + .5) * .55), 0, np.sin((t[i] + t[i + 1]) / 2 + (j + .5) * .55)); d.raw([q(i, j)[None], q(i + 1, j)[None], q(i + 1, j + 1)[None], q(i, j + 1)[None]], [n[None]] * 4, [pc[(i // 2) % 4][None]] * 4) if n[2] > -.8 else None
    for y, h0 in ((-.12, .12), (H, .14)): d.prism(p + UP * y, 8, .14, .13 if y < 0 else .10, h0, FLAT, C(.60, .63, .68), C(.84, .86, .89))
    d.beam(p + UP * -.05 - Z * .17, p - UP * .05, .06, .05, FLAT, STEEL); d.beam(p + UP * (H + .06) - Z * .17, p + UP * (H + .06), .06, .05, FLAT, STEEL)
    # 二楼：横条窗 + 蓝腰线 + 女儿墙
    s.walls(L, R, zb, zf, 3.7, 6.6, TILE_S, wt, lo=.95, side=(SIDING, C(.84, .85, .85)), S=[(.55, .85, w - 1.1, 1.2, "win_curtain_5", "alu", C(.36, .38, .42))], N=[(1.0, .8, 1.5, 1.1, "win_curtain_0"), (3.4, .8, 1.0, 1.1, "win_room_1")], E=[(2.2, .8, 1.3, 1.1, "win_curtain_2"), (5.6, .8, .8, .8, "win_frost")], W=[(4.0, .8, 1.2, 1.1, "win_room_5")]); hbar(d, (L, 4.14, zf), w, .10, .04, bl, ends=True); hbar(d, (L, 5.98, zf), w, .05, .30, C(.80, .82, .85), ends=True)
    s.flat_roof(L, R, zb, zf, 6.65, wt, .50, C(.60, .64, .70)); yr = s.yr; m.box((R - 1.2, yr, -7.6), (1.9, 2.2, 2.6), 0, CORRUG, C(.66, .70, .74), C(.76, .80, .84), top=METALROOF, topc=C(.50, .56, .64)); s.solidbox(R - 2.15, R - .25, -8.9, -6.3, yr, yr + 2.2); d.face((R - 1.65, yr, -6.28), X, .8, 1.85, Z, FLAT, C(.50, .54, .58), C(.62, .66, .70))
    for z in (-1.6, -2.7):
        for x in (L + .7, R - .7): d.beam((x, yr, z), (x, yr + 1.75, z), .05, .05, FLAT, ALU)
        d.beam((L + .7, yr + 1.7, z), (R - .7, yr + 1.7, z), .03, .03, FLAT, ALU); n = 6
        for i in range(n): x = L + .95 + i * .58; c = (C(.96, .96, .95), C(.72, .84, .92), C(.96, .96, .95), C(.95, .80, .80))[i % 4]; [d.slab((x, yr + 1.68, z), (x + .42, yr + 1.68, z), (x + .42, yr + .95, z + .05), (x, yr + .95, z + .05), FLAT, c, dim(c, .9), n=nn) for nn in (Z, -Z)]
    ac(d, (L + .8, yr + .06, -4.6), 0, bracket=True); ac(d, (L + 1.9, yr + .06, -4.6), 0); m.prism((L + 1.2, yr, -7.6), 8, .55, .55, 1.2, FLAT, C(.82, .74, .58), C(.92, .86, .72)); d.tube([(R - .14, 6.1, zf + .08), (R - .14, .22, zf + .08), (R - .14, .14, zf + .18)], .05, C(.82, .83, .84), 6); ac(d, (R - .75, 3.92, zf + .20), 0, .78, .56, .28, pipe=None); hood(d, (L + .12, 4.9, zf)) ; meter(d, (R, 1.4, -2.0), -Z, X)
    pot(d, (L + 4.95, FY, -.15), .13, .28, C(.88, .88, .86), "bush", .85, s.rng, False); d.box((L + .62, 0, .30), (.42, .08, .34), 0, FLAT, C(.36, .38, .42)); d.box((L + .62, .08, .30), (.38, 1.34, .12), 0, FLAT, C(.82, .84, .86), WHITE); [d.atlas(V(L + .62 - .17 * n[2], .12, .30 + .075 * n[2]), X * n[2], n, .34, 1.27, SIGN, atlas.rect("vert_barber"), C(1, 1, 1, .12)) for n in (Z, -Z)]; pot(d, (R - 1.95, .0, .25), .15, .27, C(.30, .42, .62), "flower", .9, s.rng, True, C(.96, .94, .94))


# ================================================================ 8 自助洗衣：整面大窗、圆门洗衣机两排、亮白灯；一层横向平屋 + 蓝色大门头；后头公寓二楼带走廊
def washer(g, p, w, h, c=C(.95, .96, .97, .36), ring=C(.70, .73, .77, .30), hi=False):
    p = np.asarray(p, float); g.face(p, X, w, h, Z, FLAT, dim(c, .80), c); g.face(p + V(.02, h - .17, .012), X, w - .04, .13, Z, FLAT, C(.30, .50, .72, .25)); g.face(p + V(w - .22, h - .15, .02), X, .15, .08, Z, FLAT, C(.96, .80, .30, .5)); q = p + V(w / 2, h * .43, .02); r = min(w, h) * .33
    disc(g, q, Z, r, ring, 12, up1(ring, 1.3)); disc(g, q + Z * .025, Z, r * .78, C(.14, .18, .24, .1), 12, C(.40, .56, .68, .2)); g.slab(q + V(-r * .5, -r * .25, .035), q + V(r * .45, -r * .40, .035), q + V(r * .35, r * .05, .035), q + V(-r * .4, r * .12, .035), FLAT, (C(.80, .42, .40, .15), C(.85, .86, .88, .15), C(.40, .52, .70, .15))[int(abs(p[0] * 7)) % 3], n=Z); g.face(p + V(w - .012, 0, .008), X, .024, h, Z, FLAT, C(.45, .48, .52, .1))


def shop_laundry(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.30; wt = C(.93, .94, .95); bl = C(.16, .46, .70); dk = C(.24, .27, .31); zb = -D + .1; w = R - L
    s.base(zf, C(.74, .75, .77)); s.room(L + .3, R - 2.0, zf, 1.8, 2.95, TILE_S, C(.82, .86, .88), C(.90, .94, .95), "shopwin_laundry", cc=C(.95, .96, .97), e=.42, wl=TILE_S)
    s.side(1, 4.1, zf, (2.95,), (), bl); s.side(-1, 4.1, zf, (2.95,), (), bl); s.rear(2.4); s.front(L, R, zf, 4.15, CORRUG, C(.82, .85, .88), [(.3, 0, w - 2.3, 2.7)], dp=.18); s.hit(3.88, [(L, L + 3.3), (L + 5.1, R - 1.9)]); s.walls(L, R, zb, zf, FY, 4.15, SIDING, C(.80, .83, .86), skip="S", N=[(1.0, 0, .95, 2.05, "door_home_1", "none"), (3.2, 1.2, 2.0, .8, "win_frost"), (6.6, 1.2, 1.4, .8, "win_frost")], W=[(4.0, 1.2, 1.6, .9, "win_frost")])
    a, b = L + .3, R - 2.0; s.glaze(a, a + 2.95, FY, FY + 2.7, zf - .12, dk, 2, (.16, .80), .08, .12); s.glaze(a + 4.85, b, FY, FY + 2.7, zf - .12, dk, 1, (.16, .80), .08, .12); hbar(d, (a, FY + 2.12, zf - .12), b - a, .09, .12, dk); hbar(d, (a, FY + 2.62, zf - .12), b - a, .09, .12, dk); d.face((a + .05, FY + 1.02, zf - .01), X, 2.85, .12, Z, FLAT, bl); d.face((a + 4.9, FY + 1.02, zf - .01), X, b - a - 4.95, .12, Z, FLAT, bl); d.face((a + .05, FY + .90, zf - .01), X, 2.85, .04, Z, FLAT, up1(bl, 1.5))
    # 后墙：下排大滚筒、上排烘干机（立体，盖在后墙画前）
    zz = zf - 1.8 + .50; k = 8; W = (b - a - .1) / k; m.face((a, FY, zz - .01), X, b - a, 2.15, Z, FLAT, C(.62, .66, .70, .12), C(.78, .82, .85, .2)); [washer(d, (a + .05 + W * i, FY + (.10 if j == 0 else 1.12), zz), W - .02, 1.0) for i in range(k) for j in (0, 1)]; m.slab((a, FY + 2.15, zz - .5), (b, FY + 2.15, zz - .5), (b, FY + 2.15, zz), (a, FY + 2.15, zz), FLAT, C(.90, .92, .94, .3), n=UP)
    for x in (a + 1.4, a + 3.4, a + 5.2): d.box((x, 2.86, zf - .72), (1.3, .06, .16), 0, FLAT, C(1, 1, .97, .95), bottom=True)
    d.box((a + 1.5, FY + .42, zf - .52), (1.7, .06, .34), 0, FLAT, C(.82, .62, .40, .1), C(.94, .74, .50, .12)); [d.box((x, FY, zf - .52), (.06, .42, .30), 0, FLAT, STEEL) for x in (a + .8, a + 2.2)]; d.prism((a + 5.5, FY, zf - .62), 7, .20, .25, .50, LATTICE, C(.80, .62, .40, .1), C(.95, .78, .54, .12), cap=False); d.blob((a + 5.5, FY + .50, zf - .62), (.22, .14, .22), C(.70, .78, .88, .1), C(.96, .97, .98, .12), 6, 3)
    # 右边实墙：蓝竖板 + 海报 + 兑币机 + 侧门
    x = R - 1.9; m.face((x, FY, zf + .03), X, 1.9, 2.75, Z, TILE_V, dim(bl, .72), bl); d.strip((x + .22, FY + .75, zf + .03), X, Z, .58, 1.15, .16, C(.90, .91, .92)); d.face((x + .30, FY + 1.42, zf + .205), X, .42, .34, Z, FLAT, C(.30, .60, .80, .5)); d.face((x + .30, FY + .95, zf + .205), X, .42, .30, Z, FLAT, C(.32, .34, .38)); d.atlas((x + 1.02, FY + 1.0, zf + .055), X, Z, .68, .90, SIGN, atlas.rect("poster_4"), C(1, 1, 1, .08))
    # 大门头：蓝板 + 字 + 挑檐 + 灯带
    m.strip((L, 2.98, zf), X, Z, w, 1.15, .34, bl); m.atlas((L + .5, 3.16, zf + .365), X, Z, 4.8, .80, SIGN, atlas.rect("fascia_laundry"), C(1, 1, 1, .22)); hbar(d, (L, 2.98, zf + .34), w, .10, .05, C(.96, .96, .96), ends=True); hbar(d, (L, 4.02, zf + .34), w, .10, .05, C(.96, .96, .96), ends=True); hbar(d, (L, 3.12, zf + .34), w, .03, .03, up1(bl, 1.5)); disc(d, (R - 1.0, 3.56, zf + .38), Z, .36, WHITE, 14); disc(d, (R - 1.0, 3.56, zf + .40), Z, .28, C(.45, .72, .88, .1), 14); disc(d, (R - 1.0, 3.56, zf + .42), Z, .13, WHITE, 10)
    s.flat_roof(L, R, zb, zf, 4.2, C(.82, .85, .88), .32, C(.88, .90, .92)); yr = s.yr
    # 一层屋顶：烘干机排气蘑菇头一排
    for i in range(5): p = V(L + 1.0 + i * 1.2, yr, -1.9); d.prism(p, 7, .14, .14, .55, FLAT, C(.70, .72, .74), C(.84, .86, .88), cap=False); d.prism(p + UP * .55, 7, .27, .05, .18, FLAT, C(.74, .76, .78), C(.92, .93, .94)); disc(d, p + UP * .55, -UP, .26, C(.30, .31, .33), 7)
    d.box((R - 1.3, yr, -1.9), (1.0, .7, .7), 0, FLAT, C(.76, .78, .80), C(.88, .90, .92)); d.face((R - 1.72, yr + .12, -1.54), X, .84, .46, Z, LATTICE, C(.50, .52, .55))
    # 后头两户公寓
    z2 = -3.3; cr = C(.90, .87, .80); s.walls(L + .2, R - .2, zb, z2, yr, 7.1, SIDING, cr, lo=.9, S=[(.5, .35, 1.7, 2.0, "win_curtain_0", "alu"), (2.9, .35, 1.0, 2.0, "win_curtain_3", "alu"), (4.9, .35, 1.7, 2.0, "win_room_3", "alu"), (7.3, .9, 1.0, 1.2, "win_frost", "alu")], N=[(.6, .2, .9, 2.0, "door_home_1", "none"), (2.2, 1.0, 1.0, .9, "win_frost", "bars"), (4.8, .2, .9, 2.0, "door_home_1", "none"), (6.6, 1.0, 1.0, .9, "win_frost", "bars")], E=[(2.5, .9, 1.3, 1.1, "win_curtain_2")], W=[(3.0, .9, 1.3, 1.1, "win_room_4")])
    s.balcony(L + .2, R - .2, yr + .22, z2, 1.0, C(.94, .95, .96), "panel", 1.0); s.solidbox(L + .2, R - .2, zb, z2, 3.8, 7.1); ac(d, (L + 2.6 + .1, yr + .25, z2 + .30), 0, .74, .54, .28, False, 2.0); ac(d, (L + 7.1, yr + .25, z2 + .30), 0, .74, .54, .28, False, 2.0); s.laundry(L + .6, L + 2.6, yr + 2.35, z2 + .62, 4); s.laundry(L + 5.0, L + 6.8, yr + 2.35, z2 + .62, 3); hbar(d, (L + .2, 6.60, z2), w - .4, .12, .04, dim(bl, .95), ends=True)
    c = C(.48, .54, .62); slope(m, (L, 7.10, z2 + .9), (R, 7.10, z2 + .9), (R, 7.95, zb - .3), (L, 7.95, zb - .3), METALROOF, c, .12, C(.86, .86, .84)); kk = .85 / (z2 + .9 - zb + .3); yf = 7.10 + kk * .9 - .1; yb = 7.10 + kk * (z2 + .9 - zb) - .1
    for x, nn in ((L + .2, -X), (R - .2, X)): m.slab((x, 7.1, z2), (x, 7.1, zb), (x, yb, zb), (x, yf + .02, z2), SIDING, cr, n=nn)
    m.slab((L + .2, 7.1, zb), (R - .2, 7.1, zb), (R - .2, yb, zb), (L + .2, yb, zb), SIDING, cr, n=-Z); gutter(d, L, R, 6.96, z2 + .98, C(.82, .83, .85), None); d.tube([(R - .3, 6.9, z2 + .95), (R - .3, 6.6, z2 + .08), (R - .3, 4.0, z2 + .08)], .045, C(.82, .83, .85), 6); s.antenna(L + 1.5, 7.6, -7.5, 1.6); m.solid((0, 6.8, (z2 + zb) / 2), (z2 - zb, .3, w - .4), HP, 1.1)
    d.tube([(R - .12, 2.9, zf + .12), (R - .12, .2, zf + .12)], .045, C(.82, .83, .85), 6); pot(d, (L + 3.5, 0, .25), .18, .34, C(.86, .87, .88), "bush", .95, s.rng, False); pot(d, (R - 1.95, FY, -.10), .13, .26, C(.35, .55, .72), "grass", .95, s.rng, True); d.atlas((L + 4.75 + .62, FY + 1.35, zf + .0), X, Z, .34, 1.0, SIGN, atlas.rect("flag_new"), C(1, 1, 1, .08)); meter(d, (R, 1.4, -2.4), -Z, X)


# ================================================================ 9 和果子：町家——灰瓦坡檐、千本格子、白墙虫笼窗、暖帘、石阶、红伞 + 红毡长凳
def shop_sweets(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -1.05; wd = C(.60, .40, .28); wh = C(.95, .93, .88); tile = C(.52, .55, .60); zb = -D + .1; w = R - L; st = C(.72, .70, .67)
    s.base(zf, st, step=True); s.room(L + 3.35, R - 1.9, zf, 1.8, 2.95, SLAB, C(.60, .56, .52), C(.92, .84, .68), "shopwin_sweets", cc=C(.62, .44, .30))
    gx, dx0, dx1 = 2.75, 3.35, 6.35; s.front(L, R, zf, 3.35, PLASTER, wh, [(.35, .72, gx - .35, 1.75), (dx0, 0, dx1 - dx0, 2.55), (dx1 + .55, .72, w - dx1 - .9, 1.75)], dp=.22); s.hit(5.35, [(L, L + 3.3), (L + 6.4, R)], 3.6, -2.0); s.rear(2.2); s.skirt(3.35, 3.6, zf, -2.0, PLASTER, wh); s.walls(L, R, zb, zf, FY, 3.35, PLASTER, wh, skip="S", side=(PLANK_V, C(.48, .36, .29)), N=[(1.0, 0, .95, 2.0, "door_home_0", "none"), (3.2, .9, 2.2, 1.2, "win_curtain_1", "rail", BRONZE), (6.5, 1.1, 1.2, .9, "win_frost", "bars", BRONZE)], E=[(3.5, 1.1, 1.6, 1.0, "win_curtain_4", "bars", BRONZE)])
    # 两侧千本格子 + 障子透光 + 木裙板
    for a, b in ((L + .35, L + gx), (L + dx1 + .55, R - .35)):
        k = max(1, round((b - a) / 1.4)); [m.atlas((a + (b - a) * i / k, FY + .72, zf - .22), X, Z, (b - a) / k, 1.75, GOODS, crop(atlas.rect("win_shoji"), 1.0, (b - a) / k / 1.75), C(1, .93, .80, .30)) for i in range(k)]; s.lattice(a, b, FY + .66, FY + 2.52, zf + .02, wd, .085, .034, .07, 2); hbar(d, (a - .08, FY + .56, zf), b - a + .16, .11, .14, up1(wd, 1.2), layer=WOOD, ends=True); hbar(d, (a - .08, FY + 2.52, zf), b - a + .16, .12, .12, up1(wd, 1.2), layer=WOOD, ends=True); m.face((a - .08, FY, zf + .03), X, b - a + .16, .56, Z, PLANK_V, dim(wd, .7), wd)
    for x in (L + .09, L + gx + .22, L + dx1 + .22, R - .09): _post(d, x, zf, FY, 3.3, .18, .10, wd)
    a, b = L + dx0, L + dx1; hbar(d, (a, FY + 2.25, zf - .10), b - a, .13, .18, wd, layer=WOOD); s.lattice(a, b, FY + 2.38, FY + 2.55, zf - .10, wd, .16, .03, .04, 1); [s.leaf(x, FY, zf - z, 1.02, 2.25, C(.78, .53, .36), 8, .0, True) for x, z in ((a + .02, .18), (b - 1.04, .18))]; noren(d, a + .25, 2.36, zf + .18, b - a - .5, 1.12, "noren_sweets", seg=8)
    # 店里：玻璃柜台式木台 + 果子盘 + 吊灯
    zz = zf - 1.05; s.counter(a + .35, b - .35, zz - .40, zz, .88, C(.62, .42, .28), C(.82, .62, .42)); pk = [C(.96, .72, .78, .15), C(.72, .84, .56, .15), C(.97, .95, .90, .15), C(.96, .84, .50, .15), C(.70, .50, .42, .12)]
    for i in range(6): x = a + .55 + i * .34; d.box((x, FY + .88, zz - .18), (.23, .025, .23), 0, FLAT, C(.22, .13, .11, .1)); d.blob((x, FY + .94, zz - .18), (.075, .055, .075), dim(pk[i % 5], .8), pk[i % 5], 6, 3)
    [pendant(d, (x, 2.3, zz + .1), 2.95, C(.94, .90, .80, .5), .19, True) for x in (a + .8, b - .8)]
    # 石阶 + 靴脱石
    m.box((L + (dx0 + dx1) / 2, 0, .10), (3.2, .075, .62), 0, CONCRETE, dim(st, .8), up1(st, 1.05)); d.bevel((L + (dx0 + dx1) / 2, FY, zf + .34), (2.2, .07, .46), 0, STONEWALL, up1(st, .95), .03)
    # 低檐 + 虫笼窗矮二楼 + 大瓦顶
    s.pent(L - .05, R + .05, -2.0, 4.02, .42, 3.12, KAWARA, tile, C(.56, .38, .27), drop=zf, side=-1, disc_=True, gc=C(.44, .36, .30), step=.42); z2 = -2.0; s.walls(L + .32, R - .32, zb + .5, z2, 3.6, 5.35, PLASTER, wh, lo=.93, side=(PLASTER, dim(wh, .97)), S=[(.9, .66, 2.0, .66, None), (w - 3.55, .66, 2.0, .66, None)], N=[(1.5, .5, 1.6, .9, "win_curtain_0", "alu", BRONZE), (5.0, .5, 1.6, .9, "win_curtain_3", "alu", BRONZE)], E=[(3.5, .5, 1.2, .8, "win_shoji", "bars", BRONZE)], W=[(4.5, .5, 1.2, .8, "win_shoji", "bars", BRONZE)])
    for x in (L + .32 + .9, L + .32 + w - 3.55): m.face((x, 4.26, z2 - .14), X, 2.0, .66, Z, FLAT, C(.16, .13, .14)); [vbar(d, (x + .06 + .155 * i, 4.26, z2 - .09), .075, .66, .10, up1(wh, .98)) for i in range(13)]
    s.sign(0, 4.12, z2 + .05, 2.5, .86, "fascia_sweets", C(.34, .22, .16), .12); hbar(d, (L + .32, 5.12, z2), w - .64, .14, .06, wd, layer=WOOD)
    s.gable(L + .32, R - .32, zb + .5, z2, 5.35, 2.5, KAWARA, tile, "x", .75, .34, PLASTER, wh, .12, C(.50, .35, .26)); kz = 2.5 / ((z2 - zb - .2) / 2); rafters(d, L + .02, R - .02, z2, 5.36, z2 + .68, 5.36 - .68 * kz, .60); gutter(d, L, R, 5.35 - .75 * kz - .06, z2 + .84, C(.44, .36, .30), z2, side=1, low=3.9); zm = (z2 + zb + .5) / 2; [d.beam((q * (w / 2 - .12), 5.35 - .6 * kz + .2, z2 + .6), (q * (w / 2 - .12), 5.35 + 2.5 + .2, zm), .22, .10, FLAT, up1(tile, 1.1)) for q in (-1, 1)]
    # 门口：红毡长凳 + 野点伞 + 竹 + 石水钵
    rd = C(.80, .16, .15); x = L + 1.55; d.box((x, FY + .22, -.42), (1.7, .20, .54), 0, FLAT, dim(rd, .80), rd, topc=up1(rd, 1.02)); [d.box((x + q, FY, -.42 + e), (.08, .22, .08), 0, FLAT, dim(wd, .8)) for q in (-.72, .72) for e in (-.2, .2)]; d.box((x + .3, FY + .42, -.42), (.36, .03, .26), .1, FLAT, INK); d.prism((x + .24, FY + .45, -.42), 7, .05, .06, .09, FLAT, C(.62, .72, .62), C(.80, .88, .80)); pot(d, (L + 2.9 - .3, FY, -.50), .12, .2, C(.34, .30, .30), "grass", .7, s.rng, False); p = V(L + 1.10, FY, -.16); d.beam(p, p + UP * 2.86, .05, .05, FLAT, C(.62, .46, .28)); k = 12; t = np.arange(k + 1) * 2 * np.pi / k; tp = p + UP * 2.88; rim = [p + V(np.cos(q) * 1.12, 2.52, np.sin(q) * 1.12) for q in t]
    d.box(p, (.34, .10, .34), 0, FLAT, C(.42, .42, .44))
    for i in range(k): n = V(np.cos(t[i] + .26) * .4, 1, np.sin(t[i] + .26) * .4); c = rd if i % 2 else up1(rd, 1.1); md = [rim[j] * .4 + tp * .6 + UP * .03 for j in (i, i + 1)]; d.slab(rim[i], rim[i + 1], md[1], md[0], FLAT, c, n=n); d.slab(md[0], md[1], tp, tp, FLAT, C(.93, .88, .78) if i % 2 else C(.90, .84, .72), n=n); d.slab(rim[i], rim[i + 1], tp, tp, FLAT, dim(c, .5), n=-n)
    pot(d, (R - .55, FY, -.45), .22, .34, C(.46, .48, .52), "bush", 1.25, s.rng, False, C(.42, .58, .30)); pot(d, (L + dx0 - .30, FY, -.60), .15, .24, C(.34, .30, .30), "grass", 1.0, s.rng, False); pot(d, (R - 1.25, FY, -.30), .15, .24, C(.62, .40, .30), "flower", .9, s.rng, False, C(.94, .62, .72)); aframe(d, (L + dx1 + .3, FY, -.35), "menu_3", -.1, wd, .44, .76); lantern(d, (b + .25, 2.45, zf + .42), .17, .46, C(.97, .92, .80), .40); d.beam((b + .25, 2.86, zf), (b + .25, 2.86, zf + .46), .04, .04, FLAT, wd)
    meter(d, (R, 1.4, -2.6), -Z, X); hood(d, (R, 2.3, -6.2), -Z, X); s.antenna(R - 2.0, 7.2, -7.4, 1.5)


# ================================================================ 10 唱片行：窄高红砖三层 + 黑门脸 + 海报满墙 + 黑胶圆牌；平顶 + 铁皮小屋
def shop_record(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.30; bk = C(.17, .17, .20); rd = C(.96, .90, .88); ye = C(.96, .72, .16); zb = -D + .1; w = R - L
    s.base(zf, C(.52, .52, .55)); s.room(L + .3, R - .3, zf, 1.7, 2.9, CHECKER, C(.62, .60, .66), C(.58, .34, .32), "shopwin_record", cc=C(.30, .28, .32), wl=PLANK_V)
    s.side(1, 9.6, zf, (3.55, 6.65), ((.40, 4.2), (.72, 7.3)), C(.80, .76, .72)); s.side(-1, 9.6, zf, (3.55, 6.65), (), C(.80, .76, .72)); s.rear(); s.front(L, R, zf, 3.55, PLANK_V, bk, [(.3, .60, 2.55, 1.95), (3.15, 0, 1.25, 2.55)], dp=.2); s.hit(9.2, [(L, L + 3.05)]); side = (PLASTER, C(.84, .79, .75)); s.walls(L, R, zb, zf, FY, 3.55, BRICK, rd, skip="S", side=side, N=[(.8, 0, .9, 2.0, "door_home_3", "none"), (2.6, 1.1, 1.2, .9, "win_frost", "bars")])
    a = L + .3; s.glaze(a, a + 2.55, FY + .60, FY + 2.55, zf - .12, bk, 2, (), .07, .10); s.glaze(L + 3.15, L + 4.4, FY, FY + 2.55, zf - .12, ye, 1, (.84,), .08, .13); m.face((a - .3, FY, zf + .02), X, 2.95, .56, Z, SHUTTER, dim(bk, .9), up1(bk, 1.5))
    # 橱窗：斜放唱片封套两排 + 立体唱片箱
    cv = [C(.90, .30, .24), C(.22, .52, .62), C(.95, .80, .32), C(.92, .90, .86), C(.44, .30, .56), C(.30, .60, .44), C(.93, .56, .40), C(.20, .24, .40)]
    for j in range(2):
        for i in range(6): p = V(a + .12 + i * .40, FY + .72 + j * .62, zf - .36 - .22 * j); u = V(0, .93, -.36) * .36; c = cv[(i * 3 + j * 5) % 8]; d.slab(p, p + X * .36, p + X * .36 + u, p + u, FLAT, E(c, .15), E(up1(c, 1.1), .2), n=V(0, .36, .93)); disc(d, p + X * .18 + u * .5 + V(0, .01, .02), V(0, .36, .93), .11, E(cv[(i + j * 3 + 2) % 8], .15), 10)
        d.face((a, FY + .66 + j * .62, zf - .34 - .22 * j), X, 2.55, .05, Z, FLAT, C(.40, .28, .20, .1))
    for i in range(2): p = V(L + 1.2 + i * 1.15, FY, zf - 1.35); d.box(p, (1.0, .78, .46), 0, PLANK_H, C(.42, .30, .22, .1), C(.62, .45, .32, .12), topc=C(.10, .10, .12)); [d.box(p + V(-.42 + .12 * q, .78, 0), (.09, .18, .36), 0, FLAT, E(cv[(q + i * 3) % 8], .12)) for q in range(8)]
    [pendant(d, (x, 2.2, zf - .9), 2.9, C(.93, .72, .20), .17) for x in (L + .95, L + 2.2, L + 3.8)]
    # 海报满墙：门垛、檐下、二楼墙面错落一片
    po = [(2.90 - .02, .75, .0)]; P = lambda x, y, hh, i, z=zf: (d.atlas((L + x, y, z + .035), X, Z, hh * .75, hh, SIGN, atlas.rect("poster_%d" % ((i + s.seed) % 12)), C(1, 1, 1, .06)), d.face((L + x - .025, y - .025, z + .012), X, hh * .75 + .05, hh + .05, Z, FLAT, C(.92, .90, .86)))
    for i, (x, y, hh) in enumerate(((.20, 4.02, .95), (1.02, 3.94, 1.12), (.14, 5.08, 1.12), (1.10, 5.18, .95), (.22, 6.32, .92), (4.50 - .18, 1.75, .56), (4.50 - .18, 1.10, .56))): P(x, y, hh, i)
    # 门头：黄字板 + 黑胶圆牌（挑出去两面）
    s.sign(L + w / 2 - .1, 2.80, zf, 4.0, .62, "fascia_record", bk, .10, lamps=2); hbar(d, (L, 3.50, zf), w, .12, .16, ye, ends=True); c = V(R - .32, 4.75, zf + .75)
    for n in (X, -X): disc(m, c + n * .05, n, .58, bk, 16); disc(d, c + n * .07, n, .50, C(.24, .24, .28), 16); disc(d, c + n * .085, n, .42, C(.13, .13, .16), 16); disc(d, c + n * .10, n, .21, ye, 12); disc(d, c + n * .115, n, .05, bk, 6)
    t = np.arange(17) * 2 * np.pi / 16; [d.slab(c + V(-.05, np.sin(t[i]) * .58, np.cos(t[i]) * .58), c + V(.05, np.sin(t[i]) * .58, np.cos(t[i]) * .58), c + V(.05, np.sin(t[i + 1]) * .58, np.cos(t[i + 1]) * .58), c + V(-.05, np.sin(t[i + 1]) * .58, np.cos(t[i + 1]) * .58), FLAT, C(.34, .34, .38), n=V(0, np.sin(t[i] + .2), np.cos(t[i] + .2))) for i in range(16)]; [d.beam((c[0], y, zf), (c[0], y, zf + .3), .05, .05, FLAT, IRON) for y in (4.5, 5.0)]
    # 二、三楼：红砖 + 黑框大窗，右边竖排；三楼整宽窗
    s.walls(L, R, zb, zf, 3.55, 9.7, BRICK, rd, lo=.96, side=side, S=[(2.3, .75, 1.7, 1.75, "win_room_0", "grid", bk), (.45, 3.75, 1.75, 1.5, "win_curtain_5", "grid", bk), (2.55, 3.75, 1.75, 1.5, "win_room_2", "grid", bk)], N=[(1.0, .8, 1.3, 1.2, "win_frost"), (1.0, 3.8, 1.3, 1.2, "win_curtain_2"), (3.0, 3.8, 1.0, 1.2, "win_frost")], E=[(2.0, 1.0, 1.2, 1.2, "win_curtain_4"), (2.0, 3.9, 1.2, 1.2, "win_curtain_1"), (6.2, 3.9, 1.0, 1.0, "win_frost")], W=[(4.0, 3.9, 1.2, 1.2, "win_room_4")], dp=.18)
    for y in (6.65, 9.28): hbar(m, (L, y, zf), w, .16, .07, C(.80, .76, .72), ends=True)
    for x, y, ww in ((.45, 7.30, 1.75), (2.55, 7.30, 1.75), (2.3, 4.30, 1.7)): hbar(d, (L + x - .1, y - .14, zf), ww + .2, .12, .12, C(.82, .78, .74), ends=True)
    s.flat_roof(L, R, zb, zf, 9.75, C(.66, .50, .46), .55, C(.66, .64, .64)); yr = s.yr; m.box((L + 1.5, yr, -6.8), (2.4, 2.3, 3.0), 0, CORRUG, C(.30, .46, .52), C(.40, .58, .64), top=METALROOF, topc=C(.46, .50, .54)); s.solidbox(L + .3, L + 2.7, -8.3, -5.3, yr, yr + 2.3); d.face((L + 1.0, yr, -5.28), X, .85, 1.9, Z, FLAT, C(.86, .62, .20), C(.95, .72, .26)); s.antenna(R - .9, yr, -7.6, 2.6)
    m.prism((R - 1.1, yr + .5, -4.0), 10, .62, .62, 1.3, FLAT, C(.82, .84, .86), C(.93, .94, .95)); d.prism((R - 1.1, yr + 1.8, -4.0), 10, .66, .10, .22, FLAT, C(.76, .79, .82), C(.90, .92, .94)); [d.beam((R - 1.1 + a, yr, -4 + b), (R - 1.1 + a, yr + .5, -4 + b), .07, .07, FLAT, IRON) for a in (-.45, .45) for b in (-.45, .45)]
    ac(d, (L + .75, yr + .06, -2.0), 0); ac(d, (L + 1.85, yr + .06, -2.0), 0); d.tube([(L + .14, 9.2, zf + .08), (L + .14, 3.75, zf + .08)], .05, C(.38, .36, .38), 6); ac(d, (R - .62, 7.0, zf + .20), 0, .78, .56, .28, pipe=None); meter(d, (R, 1.4, -2.2), -Z, X); hood(d, (R, 5.4, -5.0), -Z, X)
    # 门口：淘碟箱、小黑板
    for i in range(2): p = V(L + .75 + .95 * i, 0, .30); d.box(p, (.82, .46, .40), 0, PLANK_H, C(.52, .36, .25), C(.72, .52, .36), topc=C(.12, .11, .12)); [d.box(p + V(-.33 + .11 * q, .40, .02 * (q % 2)), (.08, .24, .32), 0, FLAT, dim(cv[(q + i * 5) % 8], .9), cv[(q + i * 5) % 8]) for q in range(7)]
    aframe(d, (R - .40, FY - .12, .28), "poster_0", -.2, bk, .52, .84)


# ================================================================ 11 小杂居楼：窄高四层——一层咖喱店 + 楼梯口，楼上办公横窗，拐角竖招牌串，逃生梯箱，屋顶水箱 + 广告架
def biz_mixed(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.40; tl = C(.82, .74, .64); dk = C(.28, .26, .28); zb = -D + .1; w = R - L; FH = 3.05; y1 = 3.75; top = y1 + FH * 3 + .6
    s.base(zf, C(.62, .61, .62)); s.room(L + .3, L + 4.35, zf, 1.7, 2.95, TILE_S, C(.76, .56, .42), C(.95, .80, .50), "shopwin_cafe", cc=C(.86, .78, .64))
    s.side(1, top, zf, (y1, y1 + FH, y1 + FH * 2), ((.34, y1 + .6),), up1(tl, 1.1)); s.side(-1, top, zf, (y1, y1 + FH, y1 + FH * 2), (), up1(tl, 1.1)); s.rear()
    s.front(L, R, zf, y1, TILE_V, dim(tl, .78), [(.3, 0, 4.05, 2.62), (4.85, 0, 1.05, 2.5)], dp=.22); s.hit(top - .6, [(L, L + 2.1)]); side = (PLASTER, C(.90, .85, .76)); s.walls(L, R, zb, zf, FY, y1, TILE_V, tl, skip="S", side=side, N=[(.8, 0, .9, 2.05, "door_home_3", "none"), (2.8, 1.1, 1.8, .9, "win_frost", "bars")])
    # 一层：黄框门脸；左固定窗 + 食品样品，右推拉门；旁边是上楼的楼梯口
    a, b = L + .3, L + 4.35; ye = C(.93, .62, .18); s.glaze(a, a + 1.8, FY, FY + 2.62, zf - .14, dk, 2, (.30, .82), .07, .12); m.face((a, FY, zf - .12), X, 1.8, .80, Z, TILE_S, C(.60, .28, .18), C(.80, .40, .24)); s.shelf(a + .08, a + 1.72, FY + .86, zf - .55, ["bakery_tray", "shelf_bottle"], .48, .26, WOODC); s.glaze(a + 1.8, b, FY + 2.12, FY + 2.62, zf - .14, dk, 3, (), .07, .12); s.leaf(b - 1.1, FY, zf - .18, 1.08, 2.12, dk, 2, .5); vbar(d, (a + 1.8, FY, zf - .14), .08, 2.12, .13, dk)
    zz = zf - 1.15; s.counter(a + 1.9, b - .2, zz - .30, zz, .98, C(.80, .42, .22), C(.88, .68, .46)); [stool(d, (x, FY, zz + .36), .66, C(.92, .64, .20), .15) for x in (a + 2.3, a + 2.95)]; [pendant(d, (x, 2.25, zz + .2), 2.95, C(.90, .60, .18)) for x in (a + 1.0, a + 2.5, a + 3.4)]
    x = L + 4.85; m.box((x + .525, FY, zf - 1.2), (1.05, 2.6, .05), 0, FLAT, C(.46, .44, .46), C(.56, .54, .56), sides=1); [d.box((x + .525, FY + .19 * i, zf - .45 - .25 * i), (1.05, .19, .26), 0, FLAT, C(.50, .49, .50), C(.72, .70, .70), sides=1) for i in range(5)]; [m.face((xx, FY, zf if nn[0] < 0 else zf - 1.2), Z if nn[0] < 0 else -Z, 1.2, 2.5, nn, FLAT, C(.52, .48, .46), C(.70, .66, .62)) if nn[0] > 0 else m.face((xx, FY, zf - 1.2), Z, 1.2, 2.5, nn, FLAT, C(.52, .48, .46), C(.70, .66, .62)) for xx, nn in ((x, X), (x + 1.05, -X))]; m.slab((x, FY + 2.5, zf), (x + 1.05, FY + 2.5, zf), (x + 1.05, FY + 2.5, zf - 1.2), (x, FY + 2.5, zf - 1.2), FLAT, C(.50, .48, .46, .2), n=-UP); s.m.solid((x + .52, FY, zf - .9), (1.2, 2.5, .6)); d.box((x + .52, FY + 2.42, zf - .5), (.5, .06, .14), 0, FLAT, C(1, .96, .84, .9), bottom=True); d.strip((L + 4.44, FY + 1.05, zf), X, Z, .34, .74, .07, C(.80, .82, .84)); [d.face((L + 4.48, FY + 1.13 + .15 * i, zf + .082), X, .26, .10, Z, FLAT, C(.36, .38, .42)) for i in range(4)]
    s.sign(L + 2.35, 2.84, zf, 4.3, .72, "fascia_curry", C(.30, .16, .12), .12, lamps=2); m.box((L + w / 2, y1 - .12, zf + .30), (w, .14, .62), 0, FLAT, C(.70, .66, .60), C(.86, .82, .76), bottom=True)
    # 二~四层：横长窗 + 层间瓷砖 + 竖壁柱，每层内景不同
    arts = ("shopwin_office", "win_curtain_5", "win_room_0"); Sx = []
    for i in range(3): Sx.append((.45, .85 + FH * i, 3.75, 1.65, arts[(i + s.seed) % 3], "alu", dk)); Sx.append((4.62, 1.25 + FH * i, .62, 1.1, "win_frost", "none", dk))
    s.walls(L, R, zb, zf, y1, top, TILE_V, tl, lo=.95, side=side, dp=.26, S=Sx, N=[(1.0, .9 + FH * i, 1.3, 1.2, ("win_curtain_5", "win_frost")[i % 2], "alu", ALU) for i in range(3)] + [(3.9, .0 + FH * i + .1, .9, 2.0, "door_home_3", "none") for i in range(3)], E=[(2.2, .9 + FH * i, 1.4, 1.3, "win_curtain_5", "alu", ALU) for i in range(1, 3)] + [(7.0, .9 + FH * i, 1.0, 1.1, "win_frost", "alu", ALU) for i in range(1, 3)], W=[(3.0, .9 + FH * i, 1.4, 1.3, "win_frost", "alu", ALU) for i in range(1, 3)])
    for i in range(3): y = y1 + FH * i; hbar(d, (L, y + .66, zf), 4.45, .12, .10, up1(tl, 1.14), ends=True); hbar(d, (L + .40, y + 2.52, zf), 3.85, .07, .16, dk, ends=True); hbar(d, (L + .45, y + .85 + 1.15, zf - .16), 3.75, .05, .05, dk); ac(d, (L + 4.92, y + .22, zf + .22), 0, .80, .58, .30, pipe=2.4)
    for x in (L, L + 4.38): vbar(m, (x, y1, zf), .16, top - y1 - .5, .09, up1(tl, 1.10), layer=TILE_V)
    # 窗贴字
    d.atlas((L + .70, y1 + .98, zf - .12), X, Z, 2.6, .43, SIGN, atlas.rect("fascia_realty"), C(1, 1, 1, .08)); d.atlas((L + .60, y1 + FH + .95, zf - .12), X, Z, .34, 1.36, SIGN, atlas.rect("vert_juku"), C(1, 1, 1, .08)); [d.atlas((L + 2.5 + .62 * i, y1 + FH * 2 + .98, zf - .12), X, Z, .52, .70, SIGN, atlas.rect("poster_%d" % (i + 5)), C(1, 1, 1, .08)) for i in range(2)]
    # 竖招牌串（右上角，一块一色）
    xb = R - .16; [s.blade(xb, y, zf, .74, 2.55, n, .18) for y, n in ((3.95, "vert_juku"), (6.65, "vert_karaoke"), (9.35, "vert_clinic"))]; d.beam((xb, 3.8, zf + .10), (xb, 12.1, zf + .10), .07, .07, FLAT, IRON)
    # 屋顶：水箱 + 广告架 + 梯间 + 空调
    s.flat_roof(L, R, zb, zf, top, tl, .60, C(.78, .74, .68)); yr = s.yr; m.box((R - 1.5, yr, -8.6), (2.4, 2.5, 3.0), 0, CONCRETE, C(.74, .71, .67), C(.84, .81, .77), top=ROOFTAR, topc=C(.62, .62, .64)); s.solidbox(R - 2.7, R - .3, -10.1, -7.1, yr, yr + 2.5); d.face((R - 2.2, yr, -7.08), X, .85, 1.95, Z, FLAT, C(.44, .50, .54), C(.54, .60, .64)); p = V(L + 1.5, yr, -7.6); [d.beam(p + V(a, 0, b), p + V(a, 1.3, b), .10, .10, FLAT, IRON) for a in (-.7, .7) for b in (-.7, .7)]; m.box(p + UP * 1.3, (1.9, .10, 1.9), 0, FLAT, IRON, bottom=True); m.prism(p + UP * 1.4, 12, .88, .88, 1.6, FLAT, C(.80, .83, .84), C(.93, .95, .95)); m.prism(p + UP * 3.0, 12, .92, .12, .34, FLAT, C(.78, .82, .84), C(.90, .93, .94)); [d.prism(p + UP * y, 12, .895, .895, .05, FLAT, C(.62, .66, .70), cap=False) for y in (1.8, 2.5)]; s.solidbox(p[0] - .95, p[0] + .95, p[2] - .95, p[2] + .95, yr, yr + 3.2); [d.beam(p + V(q, .0, .98), p + V(q, 3.0, .98), .03, .03, FLAT, STEEL) for q in (-.18, .18)]; [d.beam(p + V(-.18, .3 + .34 * i, .98), p + V(.18, .3 + .34 * i, .98), .025, .025, FLAT, STEEL) for i in range(8)]
    z = -1.3; a, b = L + .5, R - .5; bw = b - a; y = yr + 1.1; m.face((a, y, z), X, bw, 2.35, Z, FLAT, C(.94, .93, .90)); n = 3; [m.atlas((a + .04 + bw * i / n, y + .05, z + .03), X, Z, bw / n - .08, 2.25, SIGN, atlas.rect("poster_%d" % ((i * 3 + 1 + s.seed) % 12)), C(1, 1, 1, .10)) for i in range(n)]; m.face((b, y, z - .10), -X, bw, 2.35, -Z, CORRUG, C(.52, .54, .57)); [hbar(d, (a - .05, yy, z), bw + .1, .07, .08, C(.60, .62, .65), ends=True) for yy in (y - .05, y + 2.33)]
    for x in (a + .2, 0, b - .2): d.beam((x, yr, z - .16), (x, y + 2.3, z - .16), .09, .09, FLAT, IRON); d.beam((x, yr, z - 1.5), (x, y + 1.7, z - .18), .07, .07, FLAT, IRON)
    [d.beam((a, yy, z - .18), (b, yy, z - .18), .05, .05, FLAT, IRON) for yy in (yr + .6, y + 1.0)]; [ac(m, (L + .9 + 1.15 * i, yr + .06, -4.2), 0, .95, .85, .36) for i in range(3)]; s.antenna(R - .8, yr + 2.5, -9.4, 1.8)
    d.tube([(L + .25, top - .8, zf + .12), (L + .25, .2, zf + .12)], .05, C(.70, .64, .56), 6); [d.tube([(L - .0 - .07, y1 - .5 + FH * i, -8.5), (L - .07, y1 + 2.4 + FH * i, -8.5)], .05, C(.80, .80, .78), 5) for i in range(3)]; meter(d, (R, 1.4, -2.6), -Z, X); meter(d, (R, 1.4, -3.1), -Z, X); hood(d, (L, 3.0, -4.0), Z, -X)
    aframe(d, (L + 2.35, FY - .12, .30), "menu_0", .2, C(.40, .28, .22)); pot(d, (L + .48, FY, -.14), .13, .28, C(.80, .42, .22), "bush", .8, s.rng); d.atlas((L + 4.95, 2.66, zf + .03), X, Z, .85, .28, SIGN, atlas.rect("plate_addr_0"), C(1, 1, 1, .08))


# ================================================================ 12 现代小商业楼：五层——竖向格栅 + 深窗 + 两次退台绿化；一层通高玻璃店面 + 混凝土挑板
def biz_glass(s):
    m, d, L, R, D = s.m, s.d, s.lf, s.rt, s.dep; zf = -.80; con = C(.80, .79, .78); dk = C(.20, .23, .27); fin = C(.74, .58, .44); zb = -D + .1; w = R - L; y1 = 4.1; FH = 3.25
    s.base(zf, C(.70, .70, .71)); s.room(L + .5, L + 7.2, zf, 1.8, 3.35, SLAB, C(.72, .70, .68), C(.90, .88, .84), "shopwin_cafe" if s.seed % 2 else "shopwin_office", cc=C(.92, .91, .88), e=.36, wl=CONCRETE)
    s.side(1, y1 + FH * 2, zf, (y1, y1 + FH), (), up1(con, 1.1)); s.side(-1, y1 + FH * 2, zf, (y1, y1 + FH), (), up1(con, 1.1)); s.rear(2.6)
    s.front(L, R, zf, y1, CONCRETE, con, [(.5, 0, 6.7, 3.05), (8.2, 0, 1.9, 2.75)], dp=.25); s.hit(y1 + FH * 2, [(L, L + 2.7), (L + 4.9, L + 7.5)]); s.walls(L, R, zb, zf, FY, y1, CONCRETE, con, skip="S", N=[(1.2, 0, 1.0, 2.1, "door_home_3", "none"), (3.5, 1.2, 2.6, 1.0, "win_frost", "bars"), (7.4, 1.2, 1.8, 1.0, "win_frost", "bars")])
    a, b = L + .5, L + 7.2; s.glaze(a, a + 2.25, FY, FY + 3.05, zf - .16, dk, 2, (.78,), .08, .14); s.glaze(a + 4.45, b, FY, FY + 3.05, zf - .16, dk, 2, (.78,), .08, .14); hbar(d, (a, FY + 2.36, zf - .16), b - a, .09, .14, dk); hbar(d, (a, FY + 2.97, zf - .16), b - a, .09, .14, dk); [vbar(d, (x, FY, zf - .9), .05, 2.36, .04, dk, Z, nn) for x, nn in ((a + 2.28, X), (a + 4.40, -X))]
    # 店里：长桌、衣架 / 架子、人台似的展台、轨道灯
    z = zf - 1.0; s.counter(a + .5, a + 2.3, z - .35, z + .15, .80, C(.60, .60, .60), C(.86, .70, .52), FLAT); [d.box((a + .75 + .4 * i, FY + .80, z - .1), (.30, .07 + .05 * (i % 2), .24), 0, FLAT, c, up1(c, 1.15)) for i, c in enumerate((C(.36, .46, .58, .12), C(.86, .80, .70, .12), C(.70, .34, .28, .12), C(.40, .50, .42, .12)))]
    if s.seed % 2: s.shelf(b - 2.1, b - .15, FY + .35, zf - .85, ["shelf_daily", "shelf_snack", "shelf_daily"], .46, .3, C(.84, .85, .85)); s.shelf(a + .1, a + 2.2, FY + .1, zf - .62, ["shelf_candy", "shelf_daily"], .42, .3, C(.84, .85, .85))
    else:
        pc = [C(.92, .30, .24, .1), C(.24, .50, .76, .1), C(.96, .74, .22, .1), C(.36, .62, .40, .1)]
        for x0 in (a + .28, b - 2.0):
            for i in range(10): p = V(x0 + .36 * (i % 5), FY + (1.62 if i < 5 else 1.14), zf - .185); d.face(p, X, .30, .42, Z, FLAT, C(.97, .97, .94, .12)); d.face(p + V(.02, .33, .008), X, .26, .07, Z, FLAT, pc[(i * 3 + 1) % 4]); d.face(p + V(.03, .12, .008), X, .13, .17, Z, FLAT, C(.62, .68, .74, .1)); d.face(p + V(.18, .14, .008), X, .09, .03, Z, FLAT, C(.35, .36, .40, .1))
        d.box((b - 1.1, FY, z - .2), (1.5, .74, .6), 0, FLAT, C(.70, .72, .74, .1), C(.92, .92, .90, .14)); d.box((b - 1.1, FY + .74, z - .25), (.46, .32, .05), 0, FLAT, C(.20, .22, .26)); stool(d, (b - 1.4, FY, z + .45), .46, C(.30, .46, .66), .2)
    for x in (a + 1.2, a + 3.3, a + 5.6): d.box((x, 3.16, zf - .8), (.9, .05, .10), 0, FLAT, C(1, .97, .90, .95), bottom=True)
    for i in range(1): pot(d, (a + 3.4 + .75 * i, FY, z - .35), .15, .30, C(.86, .86, .85), "bush", .9, s.rng, False)
    # 右边：公用门厅（深凹）+ 名牌柱
    x0, x1 = L + 8.2, L + 10.1; zz = zf - 1.5; m.face((x0, FY, zz), X, 1.9, 2.75, Z, PLASTER, C(.70, .67, .62, .2), C(.92, .89, .83, .3)); m.atlas((x0 + .80, FY, zz + .03), X, Z, 1.0, 2.1, GOODS, atlas.rect("door_home_3"), C(1, 1, 1, .2)); d.strip((x0 + .10, FY + .95, zz), X, Z, .56, .84, .10, C(.60, .63, .67, .1)); [d.face((x0 + .13 + .27 * (i % 2), FY + .99 + .2 * (i // 2), zz + .115), X, .24, .165, Z, FLAT, C(.80, .83, .86, .15), C(.90, .92, .94, .15)) for i in range(8)]; m.face((x0, FY, zf), -Z, 1.5, 2.75, X, PLANK_V, dim(fin, .6), fin); m.face((x1, FY, zz), Z, 1.5, 2.75, -X, PLANK_V, dim(fin, .6), fin); m.slab((x0, FY + 2.75, zf), (x1, FY + 2.75, zf), (x1, FY + 2.75, zz), (x0, FY + 2.75, zz), FLAT, C(.90, .88, .82, .3), n=-UP); m.flat((x0, FY + .005, zf), (x1, FY + .005, zf), (x1, FY + .005, zz), (x0, FY + .005, zz), UP, SLAB, C(.62, .61, .60)); s.m.solid(((x0 + x1) / 2, FY, zz + .3), (1.9, 2.7, .6)); d.strip((L + 7.45, FY + 1.0, zf), X, Z, .5, 1.25, .05, dk); [d.face((L + 7.51, FY + 1.10 + .19 * i, zf + .062), X, .38, .13, Z, FLAT, C(.82, .84, .86)) for i in range(5)]
    # 混凝土挑板 + 店招
    m.box((0, y1 - .42, zf + .72), (w, .20, 1.44), 0, CONCRETE, dim(con, .9), up1(con, 1.1), bottom=True); [d.box((x, y1 - .45, zf + .75), (.24, .04, .24), 0, FLAT, C(1, .95, .84, .9), bottom=True) for x in (-4.2, -1.8, .6, 3.8)]; s.sign(L + 3.85, 3.21, zf + .02, 3.0, .50, "fascia_drug" if s.seed % 2 else "fascia_realty", dk, .06)
    # 二、三层：深窗（外墙缩进，竖格栅从挑板一直通到三层顶）
    y3 = y1 + FH * 2; g0 = L + .35; Sx = [(.35 + 2.58 * i, .55 + FH * j, 2.3, 2.1, ("win_curtain_5", "shopwin_office", "win_room_2", "win_curtain_0")[(i + 2 * j + s.seed) % 4], "none", dk) for j in range(2) for i in range(4)]; side = (CONCRETE, con)
    s.walls(L, R, zb, zf, y1, y3 + .0, CONCRETE, con, lo=.96, side=side, dp=.45, S=Sx, N=[(1.0 + 3.2 * i, .9 + FH * j, 1.9, 1.3, ("win_curtain_5", "win_frost")[(i + j) % 2], "alu", dk) for j in range(2) for i in range(3)], E=[(2.5, .9 + FH * j, 1.6, 1.3, "win_curtain_5", "alu", dk) for j in range(1, 2)], W=[(3.0, .9 + FH * j, 1.6, 1.3, "win_room_2", "alu", dk) for j in range(1, 2)])
    for q in Sx: o = V(L + q[0], y1 + q[1], zf - .36); m.face(o, X, q[2], .08, Z, FLAT, dk); m.face(o + UP * 2.02, X, q[2], .08, Z, FLAT, dk); vbar(m, o + X * (q[2] * .5 - .03), .06, 2.1, .06, dk); [vbar(d, o + X * e, .06, 2.1, .06, dk) for e in (0, q[2] - .06)]
    n = 30; [vbar(m, (L + .12 + (w - .30) * i / n, y1 - .22, zf + .16), .07, FH * 2 + .25, .22, dim(fin, 1.0 if i % 2 else .94), layer=FLAT) for i in range(n + 1) if i % 8 not in (5, 6)]; [hbar(d, (L, y, zf + .02), w, .10, .20, dk, ends=True) for y in (y1 - .20, y1 + FH, y3 - .1)]
    # 四层退 1.8 m、五层再退 1.8 m；退台栏板 + 绿化
    def terrace(y, z0, z1, x0, x1, k):
        m.flat((x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1), UP, PLANK_H, C(.62, .52, .44)); m.box(((x0 + x1) / 2, y, z0 - .22), (x1 - x0, .62, .44), 0, CONCRETE, dim(con, .85), con, topc=C(.22, .18, .14)); d.beam((x0, y + 1.1, z0 - .05), (x1, y + 1.1, z0 - .05), .05, .05, FLAT, dk); [d.beam((x0 + .03 + (x1 - x0 - .06) * i / 6, y + .6, z0 - .05), (x0 + .03 + (x1 - x0 - .06) * i / 6, y + 1.1, z0 - .05), .03, .03, FLAT, dk) for i in range(7)]
        for i in range(k): t = s.rng.uniform(.8, 1.15); x = x0 + .3 + (x1 - x0 - .6) * i / (k - 1); kd = i % 4; green(d, (x, y + .58, z0 - .22), "grass" if kd == 2 else "bush", t * (.9 if kd != 1 else 1.25), s.rng, None, 4 if kd != 2 else 2)
        for i in range(k): d.card((x0 + .2 + (x1 - x0 - .4) * i / (k - 1), y + .42 - .16 * (i % 3), z0 + .06), .62, 7, V(0, .1, 1), LEAF_LO, mix(LEAF_LO, LEAF_HI, .75))
    terrace(y3, zf, zf - 1.9, L, R, 9); y4 = y3 + FH; z4 = zf - 1.9; wl = C(.46, .47, .50); s.walls(L + .0, R - .0, zb, z4, y3, y4, TILE_V, wl, lo=.92, side=side, dp=.22, S=[(.5, .1, 2.8, 2.5, "shopwin_office", "alu", dk), (3.8, .1, 3.2, 2.5, "win_curtain_0", "alu", dk), (7.5, .1, 2.8, 2.5, "win_room_2", "alu", dk)], N=[(1.2, .9, 2.0, 1.3, "win_curtain_5", "alu", dk), (6.0, .9, 2.0, 1.3, "win_frost", "alu", dk)], E=[(2.5, .9, 1.5, 1.3, "win_curtain_2", "alu", dk)], W=[(3.0, .9, 1.5, 1.3, "win_curtain_2", "alu", dk)])
    m.box((0, y4 - .12, z4 + .30), (w, .16, .64), 0, FLAT, dim(con, .9), up1(con, 1.1), bottom=True); terrace(y4 + .04, z4, z4 - 1.8, L + .0, R - 4.2, 7); y5 = y4 + FH; z5 = z4 - 1.8; s.walls(L, R, zb, z5, y4, y5 + .2, TILE_V, wl, lo=.92, side=side, dp=.22, S=[(.6, .15, 3.0, 2.5, "win_room_0", "alu", dk), (4.2, .15, 2.4, 2.5, "win_curtain_1", "alu", dk)], N=[(1.2, .9, 2.0, 1.3, "win_curtain_5", "alu", dk), (6.0, .9, 2.0, 1.3, "win_room_1", "alu", dk)], E=[(3.0, .9, 1.5, 1.3, "win_frost", "alu", dk)])
    m.box((R - 2.1, y4, (z4 + z5) / 2), (4.2, FH + .2, 1.8), 0, CONCRETE, dim(con, .9), con, top=FLAT, sides=13); s.solidbox(L, R, zb, z4, y3 - .5, y4); s.solidbox(L, R, zb, z5, y4 - .5, y5 - .3); s.flat_roof(L, R, zb, z5, y5 + .2, con, .50, C(.70, .71, .73)); yr = s.yr
    # 屋顶机房 + 空调组 + 太阳能板
    m.box((R - 2.0, yr, -9.5), (3.2, 2.3, 3.4), 0, LATTICE, C(.44, .46, .50), C(.56, .58, .62), top=ROOFTAR, topc=C(.60, .61, .63)); s.solidbox(R - 3.6, R - .4, -11.2, -7.8, yr, yr + 2.3); [ac(d, (L + 1.0 + 1.4 * i, yr + .08, -11.6), 0, 1.05, 1.1, .42) for i in range(3)]
    for i in range(3): p = V(L + .9 + 1.9 * i, yr + .25, -7.2); u = V(0, .5, -1.5); m.slab(p, p + X * 1.7, p + X * 1.7 + u, p + u, FLAT, C(.14, .20, .34), C(.20, .30, .48), n=V(0, 1, .33)); [d.beam(p + X * 1.7 * q + V(0, .015, 0), p + X * 1.7 * q + u + V(0, .015, 0), .035, .03, FLAT, C(.66, .70, .76)) for q in (0, .33, .66, 1)]; d.beam(p + u * .5 + V(0, .015, 0), p + u * .5 + X * 1.7 + V(0, .015, 0), .03, .03, FLAT, C(.66, .70, .76))
    d.box((L + 7.7, FY, zf + .35), (.5, .55, .5), 0, CONCRETE, dim(con, .7), con, topc=C(.20, .16, .13)); green(d, (L + 7.7, FY + .5, zf + .35), "bush", 1.35, s.rng); d.box((L + 1.6, 0, .24), (2.0, .36, .36), 0, CONCRETE, dim(con, .75), con, topc=C(.20, .16, .13)); [green(d, (L + .8 + .4 * i, .36, .24), ("grass", "flower", "grass", "flower", "grass")[i], .95, s.rng, (None, C(.95, .93, .92), None, C(.80, .70, .90), None)[i], 2) for i in range(5)]


def build(name, seed=0):
    s = S(name, seed); globals()[name](s); return s.done()


def stats(seed=0): return {n: (tris(b["main"]), tris(b["det"])) for n in CATALOG for b in (build(n, seed),)}


if __name__ == "__main__":
    for n, t in stats().items(): print("%-14s main %5d  det %5d" % (n, *t))
