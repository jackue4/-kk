"""CU-01 南沙滩 · 沙滩排球主赛场（夏日、阳光、二次元青春感）。build() -> {"size","static","detail","anim","lamps"}。
   占地 80 × 50（x∈[−40,40]、z∈[−25,25]），原点 = 占地中心、沙地台面 y = 0，正面朝 +z（海 / 入口）。四周护边往下垂 3 米（木板 + 立柱 + 沙袋堆），摆在 2 米坡上不漏底。
   布局（从西到东）：西端比分大屏 → 主赛场（16×8，中心 x=−8，蓝胶带边线、1 m 广告围板、网、裁判高椅、记分台、队席）+ 南北两侧临时看台（北 8 排、南 6 排，中间走道踏步 0.16）
   → 4 根泛光灯 → 东北练习场 → 东南休闲区（遮阳伞、躺椅、海边酒吧小屋、灯串、救生员高台、冲浪板架）；南沿一排羽毛旗。"""
import os, sys
import numpy as np
sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.abspath(os.path.dirname(os.path.abspath(__file__)) + "/../../city_machi")]
from kit import *
import flush as FL

X, Z = V(1, 0, 0), V(0, 0, 1)
SAND = C(.93, .85, .70); SANDL = C(.96, .91, .79); SANDD = C(.84, .74, .58); SANDW = C(.74, .63, .49)
TAPE = C(.10, .40, .86); NAVY = C(.10, .17, .42); CYAN = C(.12, .70, .86); PINK = C(.96, .38, .58); MINT = C(.36, .84, .66); LEMON = C(.98, .84, .22); CORAL = C(.98, .50, .36)
WHITEP = C(.93, .94, .95); STEELL = C(.78, .80, .84); STEELD = C(.40, .43, .49); DRIFT = C(.76, .62, .46); DRIFTD = C(.50, .38, .28); TEAK = C(.66, .43, .27)
BULB = C(1, .86, .56, .92); LAMPW = C(1, .98, .92, .95)
DECK_L = PLASTER                                                  # 沙地底纹借抹灰层（很淡的颗粒）
MC = (-8.0, 0.0)                                                  # 主赛场中心
PC = (18.0, -12.0)                                                # 练习场中心


def E(c, e): c = np.array(c, float); c[3] = 1 - e; return c


def cube(g, x0, y0, z0, x1, y1, z1, c, faces="SNEWT", layer=FLAT, lo=.82, e=0.0, top=None):
    """轴对齐盒，只画要的面：S +z、N −z、E +x、W −x、T 顶、B 底；下暗上亮"""
    a = E(dim(c, lo), e); b = E(c, e); t = E(np.clip(dim(c, 1.06), 0, 1) if top is None else top, e); w, h, d = x1 - x0, y1 - y0, z1 - z0
    if "S" in faces: g.face((x0, y0, z1), X, w, h, Z, layer, a, b)
    if "N" in faces: g.face((x1, y0, z0), -X, w, h, -Z, layer, a, b)
    if "E" in faces: g.face((x1, y0, z1), -Z, d, h, X, layer, dim(a, .93), dim(b, .93))
    if "W" in faces: g.face((x0, y0, z0), Z, d, h, -X, layer, dim(a, .93), dim(b, .93))
    if "T" in faces: g.flat((x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1), UP, layer, t)
    if "B" in faces: g.flat((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), -UP, layer, dim(a, .7))


def hz(g, x0, z0, x1, z1, y, c, layer=FLAT): g.flat((x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1), UP, layer, c)


def tri(g, a, b, c, col, n=None, hi=None):
    """三角形（用退化四边形）"""
    g.slab(a, b, c, c, FLAT, col, col if hi is None else hi, n=n)


def fan(g, p, rx, rz, ang, cc, ce, k=8, y=.02, rng=None, j=.25):
    """地上的软边色块：中心色 cc、边缘色 ce（= 底色，边就化开了）；k 偶数"""
    a = np.arange(k) * 2 * np.pi / k; r = 1 + (rng.uniform(-j, j, k) if rng is not None else np.zeros(k)); ca, sa = np.cos(ang), np.sin(ang)
    q = [np.array([p[0] + (np.cos(t) * rx * ri) * ca - (np.sin(t) * rz * ri) * sa, y, p[1] + (np.cos(t) * rx * ri) * sa + (np.sin(t) * rz * ri) * ca]) for t, ri in zip(a, r)]; c0 = np.array([p[0], y, p[1]])
    A, B, Cq, D = [], [], [], []
    for i in range(0, k, 2): A.append(c0); B.append(q[(i + 2) % k]); Cq.append(q[i + 1]); D.append(q[i])
    m = len(A); up = np.tile(UP, (m, 1)); A, B, Cq, D = (np.array(v) for v in (A, B, Cq, D))
    ec = (lambda Q: ce(Q[:, 0], Q[:, 2])) if callable(ce) else (lambda Q: np.tile(ce, (len(Q), 1))); cc = cc(c0[0], c0[2]) if callable(cc) else cc
    g.raw([A, B, Cq, D], [up] * 4, [np.tile(cc, (m, 1)), ec(B), ec(Cq), ec(D)])


def bulbs(g, a, b, sag, n, col=BULB, wire=C(.14, .14, .16), r=.055):
    """灯串：悬链线 + n 个小灯泡（倒四棱锥 + 方头，省面）；返回中点"""
    a, b = np.asarray(a, float), np.asarray(b, float); m = 6 if np.linalg.norm(b - a) > 8 else 4; t = np.linspace(0, 1, m + 1); P = a[None] + (b - a)[None] * t[:, None] - UP[None] * (sag * 4 * t * (1 - t))[:, None]
    for i in range(m): g.beam(P[i], P[i + 1], .022, .022, FLAT, wire)
    for s in (np.arange(n) + .5) / n:
        p = a + (b - a) * s - UP * sag * 4 * s * (1 - s) - UP * .07
        g.prism(p - UP * r, 4, .001, r, r * 1.4, FLAT, col, col, cap=True, smooth=False, rot=.785)
    return a + (b - a) * .5 - UP * sag


def pole(g, p, h, r, c, k=6, top=None):
    g.prism(p, k, r, r * .85, h, FLAT, dim(c, .8), c, cap=True)
    if top is not None: g.prism(np.asarray(p, float) + UP * h, k, r * 1.3, r * .4, r * 2, FLAT, top, top)


# ---------------------------------------------------------------- 沙地台面：2 米网格、顶点色噪声（大块明暗 + 场地区更细更亮 + 护边一圈 AO）
def sand_field(seed):
    rng = np.random.default_rng(seed + 11); ph = rng.uniform(0, 6.28, 12); fr = rng.uniform(.04, .16, (6, 2))
    def f(x, z):
        n = sum(np.sin(x * fr[i, 0] + z * fr[i, 1] * (1 if i % 2 else -1) + ph[i]) * (.5 if i < 3 else .3) for i in range(6)) / 2.4
        c = mix(SAND, SANDD, np.clip(.35 + .45 * n, 0, 1)[..., None])
        inC = np.maximum(np.abs(x - MC[0]) - 13, 0) + np.maximum(np.abs(z - MC[1]) - 8.5, 0); k = np.exp(-inC * .5)[..., None]; c = mix(c, SANDL, k * .75)
        inP = np.maximum(np.abs(x - PC[0]) - 9, 0) + np.maximum(np.abs(z - PC[1]) - 5, 0); c = mix(c, SANDL, np.exp(-inP * .6)[..., None] * .45)
        dp = np.full(np.shape(x), 99.0)                                                            # 踩实的小路（到折线的距离）
        for P_, w in PATHS:
            for a, b in zip(P_[:-1], P_[1:]):
                a = np.asarray(a, float); b = np.asarray(b, float); d = b - a; t = np.clip(((x - a[0]) * d[0] + (z - a[1]) * d[1]) / (d @ d), 0, 1); dp = np.minimum(dp, np.hypot(x - a[0] - t * d[0], z - a[1] - t * d[1]) / w)
        c = c * (1 - .09 * np.exp(-dp * dp))[..., None] ** np.array([1, 1, 1.15, 0])
        ch = sum(np.exp(-((x - q[0]) ** 2 + (z - q[1]) ** 2) / (q[2] ** 2)) * q[3] for q in CHURN)            # 场内踩乱：深浅斑
        c = c * (1 + ch)[..., None] ** np.array([1, 1, 1.1, 0])
        e = np.minimum(np.minimum(40 - np.abs(x), 25 - np.abs(z)), 9); ao = np.clip(.80 + .20 * e / 1.4, .80, 1)[..., None]; c = c * np.concatenate([ao, ao, ao * .985, np.ones_like(ao)], -1); return c
    return f


PATHS = [([(-24, 25), (-24, 17), (-21.5, 10), (-21.8, 0)], 1.2), ([(-24, 17), (-12, 18.5), (2, 19.0), (12, 16), (22, 9), (27.5, 6)], 1.0), ([(7, 0), (12, -5), (14, -8)], .9), ([(22, 9), (30, 14), (33, 17)], .9)]
_r = np.random.default_rng(77)
CHURN = [(MC[0] + _r.uniform(-8.5, 8.5), MC[1] + _r.uniform(-4.5, 4.5), _r.uniform(.6, 1.3), _r.choice([-.09, -.07, -.05, .05])) for _ in range(44)] + [(MC[0] + s * _r.uniform(3, 6), MC[1] + _r.uniform(-1, 1), 1.6, -.08) for s in (-1, 1)]


def _grid(g, f, xs, zs, hole=None):
    """顶点色网格；hole = (x0, x1, z0, z1) 里的格子跳过（细网格补）"""
    Xg, Zg = np.meshgrid(xs, zs, indexing="ij"); P = np.stack([Xg, 0 * Xg, Zg], -1); Cc = f(Xg, Zg); Uv = P[..., [0, 2]] / span(DECK_L)
    i, j = np.meshgrid(np.arange(len(xs) - 1), np.arange(len(zs) - 1), indexing="ij"); i = i.ravel(); j = j.ravel()
    if hole is not None:
        mx = (xs[i] + xs[i + 1]) / 2; mz = (zs[j] + zs[j + 1]) / 2; k = ~((mx > hole[0]) & (mx < hole[1]) & (mz > hole[2]) & (mz < hole[3])); i, j = i[k], j[k]
    up = np.tile(UP, (len(i), 1))
    g.raw([P[i, j], P[i + 1, j], P[i + 1, j + 1], P[i, j + 1]], [up] * 4, [Cc[i, j], Cc[i + 1, j], Cc[i + 1, j + 1], Cc[i, j + 1]], DECK_L, [Uv[i, j], Uv[i + 1, j], Uv[i + 1, j + 1], Uv[i, j + 1]])


def deck(g, seed):
    """沙地：外圈 2.5 米格（大块明暗、小路、护边 AO 都是几十米尺度），主赛场一块 1.25 米细格（场内踩乱的深浅斑）；两块边线对齐（细格边上的点落在粗格边上，平面上不裂）"""
    f = sand_field(seed); hole = (MC[0] - 9.5, MC[0] + 10.5, MC[1] - 5.0, MC[1] + 5.0)
    _grid(g, f, np.linspace(-40, 40, 33), np.linspace(-25, 25, 21), hole)
    _grid(g, f, np.linspace(hole[0], hole[1], 17), np.linspace(hole[2], hole[3], 9))


def skirt(g, seed):
    """四周护边：木板墙 y∈[−3, 0]（竖板贴图）+ 压顶木方（能走上去，0.14 高）+ 每 5 米一根立柱；四角沙袋堆在 detail 里"""
    rim = C(.70, .52, .34)
    for (o, u, n, L) in (((-40, -3, 25), X, Z, 80), ((40, -3, -25), -X, -Z, 80), ((40, -3, 25), -Z, X, 50), ((-40, -3, -25), Z, -X, 50)):
        o = np.asarray(o, float); g.face(o + n * .02, u, L, 3.0, n, PLANK_V, dim(DRIFT, .55), dim(DRIFT, .95))
        g.beam(o + UP * 3.07 - n * .10, o + UP * 3.07 - n * .10 + u * L, .34, .14, FLAT, rim)
        g.beam(o + UP * 2.62 + n * .05, o + UP * 2.62 + n * .05 + u * L, .10, .16, FLAT, dim(DRIFTD, 1.1))
        k = int(L // 5)
        for i in range(k + 1): g.strip(o + u * (L * i / k - .11) + n * .02, u, n, .22, 3.0, .12, dim(DRIFTD, 1.15))


def sandbags(g, p, yaw, n, rows, rng):
    """沙袋墙：每个袋子 = 倒角扁盒，交错码放，颜色在麻布色上抖"""
    for r in range(rows):
        for i in range(n - r):
            x = (i - (n - r - 1) / 2) * .62 + rng.uniform(-.03, .03); c = mix(C(.80, .72, .54), C(.66, .60, .46), rng.uniform(0, 1)); cy, sy = np.cos(yaw), np.sin(yaw)
            q = np.asarray(p, float) + V(cy * x, r * .19, -sy * x); g.box(q, (.58, .2, .36), yaw + rng.uniform(-.06, .06), FLAT, dim(c, .78), c, top=FLAT, topc=np.clip(dim(c, 1.08), 0, 1))


# ---------------------------------------------------------------- 赛场
def court_lines(g, cx, cz, L, W, col, w=.08, y=.042, gp=None):
    """边线带 + 四角钉；gp = 角钉放哪（小件进细节件）"""
    gp = g if gp is None else gp
    for s in (-1, 1):
        hz(g, cx - L / 2 - w, cz + s * W / 2 - w / 2, cx + L / 2 + w, cz + s * W / 2 + w / 2, y, col)
        hz(g, cx + s * L / 2 - w / 2, cz - W / 2 + w / 2, cx + s * L / 2 + w / 2, cz + W / 2 - w / 2, y, col)
    for sx in (-1, 1):
        for sz in (-1, 1): gp.box((cx + sx * (L / 2 + .02), 0, cz + sz * (W / 2 + .02)), (.16, y + .03, .16), 0, FLAT, dim(col, .7), col)   # 角钉


def net(g, cx, cz, W, top, col=NAVY, cell=.2, gs=None):
    """网：上白带 + 下沿带 + 网格（细条）+ 张紧绳 + 红白标志杆；沿 z 方向张。网柱另做（静态件，远处也在）。gs = 白带 / 下沿带放哪（给静态件，远处看得出有网）"""
    z0, z1 = cz - W / 2, cz + W / 2; b = top - 1.0; gs = g if gs is None else gs
    gs.beam((cx, top - .035, z0), (cx, top - .035, z1), .07, .04, FLAT, WHITEP); gs.beam((cx, b + .025, z0), (cx, b + .025, z1), .05, .03, FLAT, col)
    mc = dim(col, .8); w = .007
    for z in np.arange(z0 + cell, z1 - cell / 2, cell):
        for n in (X, -X): g.slab((cx + n[0] * .004, b + .04, z - w), (cx + n[0] * .004, b + .04, z + w), (cx + n[0] * .004, top - .07, z + w), (cx + n[0] * .004, top - .07, z - w), FLAT, mc, n=n)
    for y in np.arange(b + .04 + cell, top - .07, cell):
        for n in (X, -X): g.slab((cx + n[0] * .005, y - w, z0), (cx + n[0] * .005, y - w, z1), (cx + n[0] * .005, y + w, z1), (cx + n[0] * .005, y + w, z0), FLAT, mc, n=n)
    for z in (z0, z1): g.beam((cx, b, z), (cx, top, z), .05, .03, FLAT, WHITEP)
    for s in (-1, 1):
        z = cz + s * (W / 2 + .55)
        g.beam((cx, top - .2, z - s * .12), (cx, top - .2, cz + s * W / 2), .03, .03, FLAT, STEELD)                     # 张紧绳（从柱面起）
        g.beam((cx, top - .9, z - s * .12), (cx, top - .9, cz + s * W / 2), .02, .02, FLAT, STEELD)
    for s in (-1, 1):                                                                               # 标志杆 1.8 m，红白 10 cm 一段（两段一节，省面）
        z = cz + s * (W / 2 - .08)
        for i in range(9): g.prism((cx, b + .2 + i * .2, z), 6, .012, .012, .1, FLAT, WHITEP, None, cap=False); g.prism((cx, b + .3 + i * .2, z), 6, .012, .012, .1, FLAT, REDP, None, cap=(i == 8))


def net_post(g, cx, z, top, pad, r):
    """网柱：钢柱 + （主场）蓝色护垫套 + 白顶帽；静态件"""
    if pad is not None: g.prism((cx, 0, z), 8, r, r, 2.0, FLAT, dim(pad, .8), pad); g.prism((cx, 2.0, z), 8, r, .06, .08, FLAT, pad, pad, cap=False); g.prism((cx, 2.08, z), 6, .06, .05, top + .1 - 2.08, FLAT, STEELL, WHITEP)
    else: g.prism((cx, 0, z), 8, r, r * .85, top + .12, FLAT, dim(STEELL, .8), STEELL)


def ref_stand(g, p, yaw):
    """裁判高椅：踏板 1.55 m，钢管架 + 梯子 + 扶手 + 小遮阳板"""
    s = G(); h = 1.55
    for x in (-.4, .4):
        for z in (-.35, .35): s.beam((x * 1.15, 0, z * 1.3), (x, h, z), .06, .06, FLAT, WHITEP)
    for y in (.5, 1.0): s.beam((-.43, y, -.4), (.43, y, -.4), .04, .04, FLAT, STEELL); s.beam((-.43, y, .4), (.43, y, .4), .04, .04, FLAT, STEELL)
    s.bevel((0, h, 0), (.95, .06, .85), 0, FLAT, TEAK, b=.02)
    for i in range(6): y = .26 * (i + .5); s.box((0, y - .02, .48 + .5 * (1 - y / h)), (.6, .04, .12), 0, FLAT, STEELD, STEELL)
    for x in (-.32, .32): s.beam((x, 0, 1.0), (x, h + .1, .42), .045, .045, FLAT, STEELL)
    s.box((0, h + .06, -.15), (.5, .45, .4), 0, FLAT, dim(TAPE, .75), TAPE); s.box((0, h + .5, -.33), (.5, .55, .06), 0, FLAT, dim(TAPE, .75), TAPE)
    for x in (-.46, .46): s.beam((x, h, .4), (x, h + .95, .4), .035, .035, FLAT, STEELL); s.beam((x, h + .95, .4), (x, h + .95, -.4), .035, .035, FLAT, STEELL)
    s.beam((-.46, h + 2.3, -.42), (-.46, h, -.42), .035, .035, FLAT, STEELL)
    s.slab((-.75, h + 2.35, -.7), (.75, h + 2.35, -.7), (.75, h + 2.1, .55), (-.75, h + 2.1, .55), FLAT, WHITEP, n=UP); s.slab((-.75, h + 2.1, .55), (.75, h + 2.1, .55), (.75, h + 2.35, -.7), (-.75, h + 2.35, -.7), FLAT, dim(PINK, .8), n=-UP)
    s.solid((0, 0, 0), (.95, h, .85)); g.add(s, p, yaw)


def adboards(g, x0, x1, z0, z1, gaps, seed):
    """1 米高的广告围板一圈（朝场内的面有色块「标」），每块 3 米；gaps = [(边, 位置, 宽)] 留口"""
    rng = np.random.default_rng(seed + 5); pal = [(CYAN, WHITEP, PINK), (WHITEP, TAPE, LEMON), (PINK, WHITEP, CYAN), (NAVY, LEMON, CORAL), (LEMON, NAVY, WHITEP), (MINT, WHITEP, NAVY)]; k = 0
    for side, (a, b, fixed, u, n) in enumerate(((x0, x1, z0, X, Z), (x0, x1, z1, X, -Z), (z0, z1, x0, Z, X), (z0, z1, x1, Z, -X))):
        t = a
        while t < b - .3:
            w = min(3.0, b - t); gp = [q for q in gaps if q[0] == side and t < q[1] + q[2] / 2 and t + w > q[1] - q[2] / 2]
            if gp: t = gp[0][1] + gp[0][2] / 2; continue
            bg, fg, ac = pal[k % len(pal)]; k += 1
            o = (V(t, 0, fixed) if side < 2 else V(fixed, 0, t)); c = o + u * w / 2
            # 板子是一个 0.1 厚的盒：正面（朝场内）色块、背面深蓝、顶上白边
            g.box(c, (w - .04, 1.0, .1), 0 if side < 2 else np.pi / 2, FLAT, dim(NAVY, .8), NAVY, top=FLAT, topc=WHITEP)
            f = o + n * .08; f0 = f + u * .02 if np.allclose(n, -Z) or np.allclose(n, X) else f + u * (w - .02)
            uu = u if (np.allclose(n, -Z) or np.allclose(n, X)) else -u
            g.face(f0 + UP * .04, uu, w - .04, .92, n, FLAT, E(dim(bg, .9), .3), E(bg, .3))
            g.face(f0 + uu * .25 + UP * .3 + n * .03, uu, w - .5, .4, n, FLAT, E(fg, .35))                  # 「标」：横条 + 圆点 + 斜块
            g.face(f0 + uu * .4 + UP * .2 + n * .06, uu, .6, .6, n, FLAT, E(ac, .35))
            g.face(f0 + uu * (w - .9) + UP * .12 + n * .03, uu, .5, .1, n, FLAT, ac)
            for e in (0, 1): g.beam(o + u * (.3 + e * (w - .6)) - n * .05, o + u * (.3 + e * (w - .6)) - n * .45 + UP * .02, .05, .05, FLAT, STEELD)   # 背后支脚
            t += w


def score_table(g, p, yaw):
    s = G(); cube(s, -1.0, 0, -.4, 1.0, .74, .4, WHITEP, "SNEWT"); s.face((-1.0, .02, .43), X, 2.0, .6, Z, FLAT, TAPE); s.face((-.4, .2, .46), X, .8, .3, Z, FLAT, LEMON)
    s.box((-.4, .74, -.1), (.5, .02, .35), 0, FLAT, dim(DARK, 1), C(.18, .30, .52, .6)); s.box((.4, .74, -.1), (.35, .25, .05), .2, FLAT, DARK, C(.30, .55, .9, .7))
    for x in (-.5, .5): s.prism((x, 0, -.8), 8, .2, .2, .45, FLAT, dim(NAVY, .8), NAVY); s.beam((x, .45, -.98), (x, .9, -1.0), .38, .05, FLAT, NAVY)
    s.solid((0, 0, 0), (2.0, .74, .8)); g.add(s, p, yaw)


def team_bench(g, p, yaw, col):
    s = G(); cube(s, -1.5, .42, -.22, 1.5, .48, .22, col, "SNEWT")
    for x in (-1.3, 1.3): cube(s, x - .04, 0, -.2, x + .04, .42, .2, STEELD, "SNEW")
    for x in (-1.0, .9): s.prism((x, .48, 0), 8, .13, .12, .3, FLAT, dim(WHITEP, .9), WHITEP)     # 毛巾桶 / 水桶
    s.box((0, .48, 0), (.5, .3, .32), 0, FLAT, dim(CYAN, .8), CYAN, top=FLAT, topc=WHITEP)       # 冷藏箱
    for x in (-1.3, 1.3): s.prism((x, 0, .55), 6, .03, .03, 2.3, FLAT, STEELL)
    s.slab((-1.65, 2.35, .9), (1.65, 2.35, .9), (1.65, 2.15, -.5), (-1.65, 2.15, -.5), FLAT, col, n=UP); s.slab((-1.65, 2.15, -.5), (1.65, 2.15, -.5), (1.65, 2.35, .9), (-1.65, 2.35, .9), FLAT, dim(col, .7), n=-UP)
    s.face((-1.65, 2.05, .9), X, 3.3, .3, Z, FLAT, WHITEP); g.add(s, p, yaw)


def ball(g, p, r=.11):
    g.blob(p, r, dim(LEMON, .75), LEMON, seg=6, rings=4); g.beam(np.asarray(p) + V(-r * .98, 0, 0), np.asarray(p) + V(r * .98, 0, 0), .01, r * 1.6, FLAT, TAPE)


# ---------------------------------------------------------------- 看台：前沿 z=0、往 −z 升；每排 踏步 0.48 高 × 0.84 深；中间 1.2 米走道（0.16 一级）
R, T = .48, .84


def seat_color(i, x, L, k):
    """座椅配色：大斜纹色带（远看是一片彩色波浪）"""
    pals = [(CYAN, WHITEP, PINK, LEMON), (PINK, WHITEP, CYAN, MINT)][k % 2]; q = int(np.floor((x / L + .5) * 6 + i * .35)); return pals[q % 4]


def stand(rows, L, k, seed):
    """返回 (static G, detail G)。局部：x∈[−L/2, L/2]，前沿 z=0，背面 z=−rows·T"""
    st = G(); de = G(); D = rows * T; ai = .6; top = rows * R; frame = C(.56, .60, .67); tread = C(.66, .69, .74)
    for i in range(rows):
        y = (i + 1) * R; z0 = -i * T
        for xa, xb in ((-L / 2, -ai), (ai, L / 2)):
            st.face((xa, y - R, z0), X, xb - xa, R, Z, FLAT, dim(NAVY, .75), NAVY)                   # 踢面（深蓝）
            st.face((xa, y - .07, z0 + .025), X, xb - xa, .04, Z, FLAT, C(.55, .95, 1.0, .75) if k % 2 == 0 else C(1.0, .62, .82, .75))   # 踏步口灯带
            xs_ = np.arange(xa + .25, xb - .2, .5); cs_ = [seat_color(i, x, L, k) for x in xs_]; e0 = xa        # 踏面：按座椅色带分段染色（细节件不画时，远处看台仍是一片彩色波浪）
            for j_ in range(len(xs_)):
                if j_ == len(xs_) - 1 or cs_[j_ + 1] is not cs_[j_]:
                    e1 = xb if j_ == len(xs_) - 1 else xs_[j_] + .25; hz(st, e0, z0 - T, e1, z0, y, mix(tread, cs_[j_], .6)); e0 = e1
            for x in np.arange(xa + .25, xb - .2, .5):                                                # 座椅：坐板 + 靠背（立面 + 顶）
                c = seat_color(i, x, L, k); de.flat((x - .21, y + .40, z0 - .48), (x + .21, y + .40, z0 - .48), (x + .19, y + .42, z0 - .12), (x - .19, y + .42, z0 - .12), UP, FLAT, c)
                de.slab((x - .21, y + .02, z0 - .52), (x + .21, y + .02, z0 - .52), (x + .21, y + .78, z0 - .60), (x - .21, y + .78, z0 - .60), FLAT, dim(c, .62), np.clip(dim(c, 1.02), 0, 1), n=Z)
            de.face((xa, y + .02, z0 - .14), X, xb - xa, .36, Z, FLAT, dim(STEELD, .8), STEELD)       # 座椅下的横梁
        for j in range(3):                                                                            # 走道三级
            yy = i * R + (j + 1) * .16; za = -i * T - j * .28
            st.face((-ai, yy - .16, za), X, 2 * ai, .16, Z, FLAT, dim(tread, .75), dim(tread, .9)); hz(st, -ai, za - .28, ai, za, yy, tread)
            de.face((-ai, yy - .03, za + .002), X, 2 * ai, .03, Z, FLAT, LEMON); hz(de, -ai, za - .05, ai, za + .002, yy + .004, LEMON)
            st.solid((0, 0, za - .14), (2 * ai, yy, .28))
        for sx in (-1, 1):                                                                            # 走道两侧的台阶侧面
            st.face((sx * ai, i * R, -i * T), -Z, T, R, X if sx < 0 else -X, FLAT, dim(tread, .6), dim(tread, .75))
        for xa, xb in ((-L / 2, -ai), (ai, L / 2)): st.solid(((xa + xb) / 2, 0, z0 - T / 2), (xb - xa, y, T))
    # 两端侧板（阶梯形）、背后包布（赞助色块）
    for sx in (-1, 1):
        x = sx * L / 2; n = X * sx
        for i in range(rows):
            za, zb = -i * T, -(i + 1) * T
            if sx < 0: st.face((x, 0, zb), Z, T, (i + 1) * R, n, FLAT, dim(frame, .7), frame)
            else: st.face((x, 0, za), -Z, T, (i + 1) * R, n, FLAT, dim(frame, .7), frame)
    # 背面包布（朝城市那面，远处看得最多）：深蓝裙边 + 白底 + 两道斜扫色带 + 三个圆标（白圈）+ 顶上灯箱条，竖钢柱把它分成一幅幅；底色略带自发光，背光面不发脏、夜里是一面淡淡的灯箱
    bk = G(); H = top + 1.1; zb = -D - .05; ca, cb = (CYAN, PINK) if k % 2 == 0 else (PINK, CYAN); hx = lambda x, y: V(x, y, zb)
    bk.face(hx(L / 2, 0), -X, L, .7, -Z, FLAT, dim(NAVY, .8), NAVY)
    bk.face(hx(L / 2, .7), -X, L, H - 1.3, -Z, FLAT, E(C(.84, .88, .93), .10), E(C(.93, .95, .97), .10))
    bk.face(hx(L / 2, H - .6), -X, L, .6, -Z, FLAT, E(dim(cb, .85), .15), E(cb, .15)); bk.face(hx(L / 2, H - .42) - Z * .03, -X, L, .08, -Z, FLAT, E(C(1, .97, .9), .9))
    for y0, y1, t, c in ((.85, H - 1.6, .75, ca), (1.85, H - .75, .22, cb), (.70, 1.3, .12, NAVY)):    # 斜扫色带（左低右高，平行四边形）
        bk.slab(hx(L / 2, y0) - Z * .03, hx(-L / 2, y1) - Z * .03, hx(-L / 2, y1 + t) - Z * .03, hx(L / 2, y0 + t) - Z * .03, FLAT, E(c, .22), n=-Z)
    for i in range(3):
        x = (i - 1) * L * .3; cp = V(x, H * .5 + .15, zb - .06); a8 = np.arange(9) * 2 * np.pi / 8
        for r, c, dz in ((1.25, WHITEP, 0), (1.0, (NAVY, PINK, TAPE)[i], -.03)):
            for t in range(0, 8, 2): bk.slab(cp + V(0, 0, dz), cp + V(np.cos(a8[t]) * r, np.sin(a8[t]) * r, dz), cp + V(np.cos(a8[t + 1]) * r, np.sin(a8[t + 1]) * r, dz), cp + V(np.cos(a8[t + 2]) * r, np.sin(a8[t + 2]) * r, dz), FLAT, E(c, .12), n=-Z)
        bk.slab(cp + V(-.55, -.12, -.06), cp + V(.55, -.12, -.06), cp + V(.55, .12, -.06), cp + V(-.55, .12, -.06), FLAT, E(WHITEP, .3), n=-Z)          # 圆标里的「字」横条
    for x in np.linspace(-L / 2 + .06, L / 2 - .06, 9): bk.beam(V(x, 0, zb - .10), V(x, H + .08, zb - .10), .12, .1, FLAT, STEELL)    # 竖钢柱
    bk.face(hx(-L / 2, top + .02) + Z * .05, X, L, H - top - .02, Z, FLAT, dim(NAVY, .9), NAVY)       # 包布顶段的里侧（看台上 / 场内看得见）
    st.add(bk); st.solid((0, 0, -D - .05), (L, top + 1.1, .3))
    # 顶排栏杆、两侧扶手、端头脚手架
    for x in np.linspace(-L / 2, L / 2, int(L // 2) + 1): de.beam((x, top, -D + .06), (x, top + 1.1, -D + .06), .05, .05, FLAT, frame)
    for a in (-1, 1): bulbs(de, (a * L / 2, top + 2.4, -D + .06), (0, top + 2.4, -D + .06), .35, 11)
    for x in (-L / 2, 0, L / 2): de.beam((x, top + 1.1, -D + .06), (x, top + 2.45, -D + .06), .05, .05, FLAT, frame)
    de.beam((-L / 2, top + 1.1, -D + .06), (L / 2, top + 1.1, -D + .06), .07, .07, FLAT, STEELL); de.beam((-L / 2, top + .55, -D + .06), (L / 2, top + .55, -D + .06), .04, .04, FLAT, frame)
    for sx in (-1, 1):
        x = sx * (L / 2 - .05); de.beam((x, R + 1.0, -.1), (x, top + 1.1, -D + .06), .06, .06, FLAT, STEELL)
        for i in range(rows): de.beam((x, (i + 1) * R, -(i + .5) * T), (x, (i + 1) * R + 1.0, -(i + .5) * T), .05, .05, FLAT, frame)
        xo = sx * (L / 2 + .12)
        for i in range(0, rows + 1, 2): de.beam((xo, 0, -i * T), (xo, min(i, rows) * R + .1, -i * T), .08, .08, FLAT, frame)
        for i in range(0, rows - 1, 2): de.beam((xo, .1, -i * T), (xo, (i + 2) * R, -(i + 2) * T), .05, .05, FLAT, STEELD)
        de.beam((xo, .35, 0), (xo, .35, -D), .06, .06, FLAT, STEELD)
    for sx in (-1, 1):                                                                                 # 走道扶手
        x = sx * (ai - .05); de.beam((x, R + .9, -.3), (x, top + .9, -D + .3), .05, .05, FLAT, STEELL)
        for i in range(0, rows, 2): de.beam((x, (i + 1) * R - .1, -i * T - .3), (x, (i + 1) * R + .9, -i * T - .3), .04, .04, FLAT, STEELL)
    return st, de


# ---------------------------------------------------------------- 比分大屏：两座方桁架塔 + 10.4×5.8 屏（发光底 + 7 段数字 + 色条）
def seg7(g, o, u, n, d, h, c):
    """7 段数码：o 左下角，宽 h*0.55、高 h"""
    w = h * .55; t = h * .12; S = {0: "abcdef", 1: "bc", 2: "abged", 3: "abgcd", 4: "fgbc", 5: "afgcd", 6: "afgedc", 7: "abc", 8: "abcdefg", 9: "abcdfg"}[d]
    seg = {"a": (t, h - t, w - 2 * t, t), "g": (t, h / 2 - t / 2, w - 2 * t, t), "d": (t, 0, w - 2 * t, t), "f": (0, h / 2, t, h / 2 - t / 2), "b": (w - t, h / 2, t, h / 2 - t / 2), "e": (0, t / 2, t, h / 2 - t), "c": (w - t, t / 2, t, h / 2 - t)}
    for k in S: x, y, ww, hh = seg[k]; g.face(o + u * x + UP * y, u, ww, hh, n, FLAT, c)


def scoreboard(seed):
    st = G(); de = G(); W, H, y0 = 10.4, 5.8, 3.6; tw = .7; frame = C(.20, .22, .28)
    for sx in (-1, 1):                                                                               # 桁架塔
        cx = sx * (W / 2 - .2)
        for a in (-1, 1):
            for b in (-1, 1): st.beam((cx + a * tw / 2, 0, b * tw / 2), (cx + a * tw / 2, y0 + H + .8, b * tw / 2), .08, .08, FLAT, STEELL)
        for i in range(14):
            y = i * (y0 + H + .8) / 14; y2 = y + (y0 + H + .8) / 14
            for (p0, p1) in (((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1))):
                a = V(cx + p0[0] * tw / 2, y, p0[1] * tw / 2); b = V(cx + p1[0] * tw / 2, y2, p1[1] * tw / 2); de.beam(a, b, .035, .035, FLAT, STEELL) if i % 2 == 0 else de.beam(b - V(0, y2 - y, 0), a + V(0, y2 - y, 0), .035, .035, FLAT, STEELL)
        st.box((cx, 0, 0), (1.3, .35, 1.3), 0, FLAT, C(.55, .56, .58), C(.66, .67, .69))                # 配重底座
        for a in (-1, 1): sandbags(de, (cx + a * .95, .0, 0), np.pi / 2, 3, 2, np.random.default_rng(seed + 10 + sx * 3 + a))
        st.solid((cx, 0, 0), (1.3, y0 + H + .8, 1.3))
    cube(st, -W / 2 - .15, y0 - .25, -.55, W / 2 + .15, y0 + H + .25, -.05, frame, "SEWT")           # 屏体（前面是黑边框）
    st.face((W / 2 + .15, y0 - .25, -.55), -X, W + .3, H + .5, -Z, FLAT, C(.30, .32, .38), C(.38, .40, .46))
    bg = C(.06, .10, .30, .85); o = V(-W / 2, y0, -.02); st.face(o, X, W, H, Z, FLAT, bg, C(.12, .12, .40, .85))
    lay = [(0, H - .9, W, .9, C(.96, .32, .58, .92)), (0, 0, W, .55, C(.10, .78, .92, .9)), (.3, H - 2.4, .55, 1.1, C(.98, .84, .20, .95)), (.3, H - 3.8, .55, 1.1, C(.20, .86, .70, .95)),
           (1.05, H - 2.2, 3.4, .7, C(.92, .94, 1.0, .9)), (1.05, H - 3.6, 3.4, .7, C(.92, .94, 1.0, .9)), (.3, .8, 3.0, .35, C(.98, .55, .30, .9)), (3.5, .8, 1.2, .35, C(.98, .84, .20, .9)),
           (8.95, H - .62, .2, .2, C(1, .2, .2, .98)), (.4, H - .62, 4.0, .34, C(1, 1, 1, .95)), (5.2, .15, 4.8, .25, C(.05, .2, .4, .9))]
    for i, (x, y, w, h, c) in enumerate(lay): st.face(o + X * x + UP * y + Z * (.03 if i < 8 else .06), X, w, h, Z, FLAT, c)      # 后三条压在上下两道色条上：再凸一层（SCN-11）
    for row, (a, b) in enumerate(((2, 1), (1, 9))):                                                  # 21 : 19
        yy = H - 2.55 - row * 1.4
        for i, dgt in enumerate((a, b)): seg7(st, o + X * (5.0 + i * 1.0) + UP * yy + Z * .03, X, Z, dgt, 1.1, C(1, .95, .55, .97))
        for i, dgt in enumerate(((1, 1), (0, 8))[row]): seg7(st, o + X * (7.6 + i * .75) + UP * (yy + .2) + Z * .03, X, Z, dgt, .8, C(.6, .95, 1, .95))
    for i in range(12):                                                                              # 画面里的「人群 / 场地」小亮条
        de.face(o + X * (5.0 + i * .42) + UP * (.75 + (i % 3) * .1) + Z * .03, X, .3, .12 + (i % 4) * .05, Z, FLAT, C(.5 + .04 * (i % 5), .7, 1, .8))
    cube(st, -W / 2 - .3, y0 + H + .25, -.7, W / 2 + .3, y0 + H + .7, .2, WHITEP, "SNEWT")              # 顶帽 + 下沿招牌
    st.face((-W / 2 - .3, y0 + H + .3, .23), X, W + .6, .3, Z, FLAT, C(.96, .38, .58, .3))
    cube(st, -W / 2 - .15, y0 - 1.05, -.45, W / 2 + .15, y0 - .25, -.15, PINK, "SNEWT")
    for i in range(7): de.face((-W / 2 + .6 + i * 1.45, y0 - .9, -.12), X, 1.0, .5, Z, FLAT, (WHITEP, LEMON, CYAN)[i % 3])
    for i in range(6): de.box((-W / 2 + .7 + i * 1.8, y0 + H + .7, .05), (.5, .25, .3), 0, FLAT, STEELD, STEELD, top=FLAT, topc=STEELD); de.face((-W / 2 + .45 + i * 1.8, y0 + H + .72, .23), X, .5, .2, Z, FLAT, LAMPW)
    for y in np.arange(y0 + .5, y0 + H, 1.2): de.beam((-W / 2 + .2, y, -.58), (W / 2 - .2, y, -.58), .1, .1, FLAT, frame)   # 背后横檩
    for x in np.linspace(-W / 2 + .5, W / 2 - .5, 5): de.beam((x, y0 - .2, -.58), (x, y0 + H + .2, -.58), .1, .1, FLAT, frame)
    return st, de


# ---------------------------------------------------------------- 泛光灯：锥形灯杆 + 灯架（2×3 灯头，发光面朝赛场）+ 检修爬梯
def floodlight(p, aim, h=13.0):
    st = G(); de = G(); p = np.asarray(p, float); d = np.asarray(aim, float) - p; yaw = np.arctan2(d[0], d[2])
    st.prism(p, 8, .26, .13, h, FLAT, dim(STEELL, .78), STEELL); st.box(p, (.9, .3, .9), yaw, FLAT, C(.55, .56, .58), C(.66, .67, .69)); st.solid(p, (.9, h, .9))
    hd = G(); hd.beam((-1.35, 0, 0), (1.35, 0, 0), .12, .12, FLAT, STEELD); hd.beam((-1.35, 1.1, 0), (1.35, 1.1, 0), .12, .12, FLAT, STEELD)
    for x in (-1.35, 1.35): hd.beam((x, 0, 0), (x, 1.1, 0), .1, .1, FLAT, STEELD)
    for r in range(2):
        for c in range(3):
            q = V(-.9 + c * .9, .1 + r * .55, .18); hd.box(q - V(0, 0, .25), (.72, .46, .3), 0, FLAT, C(.26, .27, .31), C(.34, .35, .40)); hd.face(q + V(-.32, .04, .06), X, .64, .38, Z, FLAT, LAMPW)
            hd.slab(q + V(-.36, .46, .06), q + V(.36, .46, .06), q + V(.36, .5, .32), q + V(-.36, .5, .32), FLAT, C(.30, .31, .35), n=UP)
    st2 = G(); st2.add(hd)
    tilt = G()                                                                                     # 灯架向下俯 18°：手动转（G.add 只有 yaw）
    P_, N_, U_, L_, C_, I_ = st2.arrays(); a = np.radians(18); M = np.array([[1, 0, 0], [0, np.cos(a), np.sin(a)], [0, -np.sin(a), np.cos(a)]]); tilt.P = [P_ @ M.T]; tilt.Nn = [N_ @ M.T]; tilt.U = [U_]; tilt.L = [L_]; tilt.C = [C_]; tilt.I = [I_]; tilt.n = len(P_)
    st.add(tilt, p + UP * (h - .2), yaw)
    for s in (-1, 1):
        q = p + V(np.sin(yaw + 1.57), 0, np.cos(yaw + 1.57)) * .3 + V(np.sin(yaw), 0, np.cos(yaw)) * s * .2; de.beam(q + UP * 2.5, q + UP * (h - .6), .04, .04, FLAT, STEELD)
    for y in np.arange(2.6, h - .6, .35): q = p + V(np.sin(yaw + 1.57), 0, np.cos(yaw + 1.57)) * .3; de.beam(q + V(np.sin(yaw), 0, np.cos(yaw)) * -.2 + UP * y, q + V(np.sin(yaw), 0, np.cos(yaw)) * .2 + UP * y, .03, .03, FLAT, STEELD)
    de.box(p + UP * 1.0 + V(np.sin(yaw), 0, np.cos(yaw)) * .3, (.45, .7, .25), yaw, FLAT, C(.62, .64, .68), C(.72, .74, .78))      # 配电箱
    return st, de, p + UP * (h - .2) + V(np.sin(yaw), 0, np.cos(yaw)) * .5


# ---------------------------------------------------------------- 羽毛旗：弯杆 + 两面旗（顶点色：底色 + 靠杆色带 + 标块）
def feather(g, p, yaw, cols, rng, h=3.9, w=.78):
    s = G(); s.prism((0, 0, 0), 6, .025, .02, h - .1, FLAT, STEELL); s.box((0, 0, 0), (.5, .08, .5), .3, FLAT, DARK, C(.26, .26, .3))
    bg, band, mark = cols; ys = np.linspace(.6, h, 9); bend = lambda y: max(0.0, (y - (h - .8)) / .8) ** 2 * .35
    cw = rng.uniform(.05, .12)
    for side, nz in ((1, Z), (-1, -Z)):
        for i in range(8):
            y0, y1 = ys[i], ys[i + 1]; wa = w * (1 - .10 * max(0, (y0 - h + .9) / .9)); wb = w * (1 - .10 * max(0, (y1 - h + .9) / .9))
            def P(x, y, ww): t = x / w; return V(x * ww / w, y - bend(y) * t * 2.2 - (y < .62) * t * .15, np.sin(t * 3.0 + y) * cw * t)
            for x0, x1, c in ((0, .16, band), (.16, w, bg)):
                cc = mark if (2 <= i <= 5 and x0 > 0 and (i % 3 == 0)) else c
                a, b, c_, d = P(x0, y0, wa), P(x1, y0, wa), P(x1, y1, wb), P(x0, y1, wb)
                if side < 0: a, b, c_, d = b, a, d, c_
                s.slab(a + nz * .004, b + nz * .004, c_ + nz * .004, d + nz * .004, FLAT, dim(cc, .92), cc, n=nz)
    s.beam((0, h - .05, 0), (w * .98, h - .05 - bend(h) * 2.2, 0), .02, .02, FLAT, STEELL)
    g.add(s, p, yaw)


# ---------------------------------------------------------------- 遮阳伞 / 躺椅 / 救生员台 / 冲浪板架 / 酒吧小屋
def umbrella(st, de, p, c1, c2, r=1.6, h=2.5, k=8, tilt=0.0):
    p = np.asarray(p, float); top = p + UP * h + V(tilt, 0, 0); a = np.arange(k + 1) * 2 * np.pi / k; rim = [top + V(np.cos(t) * r, -.55, np.sin(t) * r) for t in a]
    for i in range(k):
        c = c1 if i % 2 else c2; tri(st, top + UP * .08, rim[i + 1], rim[i], c, n=UP); tri(st, top + UP * .06, rim[i], rim[i + 1], dim(c, .62), n=-UP)
        m = (rim[i] + rim[i + 1]) / 2; tri(de, rim[i], rim[i + 1], m - UP * .16, dim(c, .9), n=m - top)
    de.beam(p, top + UP * .1, .045, .045, FLAT, WHITEP); de.prism(top + UP * .08, 6, .05, .01, .14, FLAT, c2); de.prism(p, 8, .18, .14, .1, FLAT, C(.85, .85, .87))


def lounger(g, p, yaw, c):
    s = G(); fr = WHITEP
    for x in (-.32, .32):
        s.beam((x, .28, -.9), (x, .28, .45), .04, .04, FLAT, fr); s.beam((x, .28, .45), (x, .9, 1.0), .04, .04, FLAT, fr)
        for z in (-.85, .35): s.beam((x, 0, z), (x, .28, z), .04, .04, FLAT, fr)
    s.slab((-.3, .32, -.9), (.3, .32, -.9), (.3, .32, .42), (-.3, .32, .42), FLAT, c, n=UP); s.slab((-.3, .32, .42), (.3, .32, .42), (.3, .94, .96), (-.3, .94, .96), FLAT, dim(c, 1.04), n=V(0, .7, -.7))
    for z in np.arange(-.7, .4, .3): s.flat((-.3, .35, z - .03), (.3, .35, z - .03), (.3, .35, z + .03), (-.3, .35, z + .03), UP, FLAT, WHITEP)
    s.box((0, .32, .5), (.5, .12, .25), -.9, FLAT, dim(WHITEP, .9), WHITEP)                         # 毛巾卷
    g.add(s, p, yaw)


def lifeguard(p, yaw):
    st = G(); de = G(); h = 2.4; red = C(.88, .22, .20)
    for x in (-.7, .7):
        for z in (-.7, .7): st.beam((x * 1.25, 0, z * 1.25), (x, h, z), .12, .12, FLAT, WHITEP)
    cube(st, -.95, h, -.95, .95, h + .12, .95, TEAK, "SNEWTB"); cube(st, -.95, h + .12, -.95, .95, h + 1.05, -.85, red, "SNEWT"); cube(st, -.95, h + .12, -.95, -.85, h + 1.05, .95, red, "SNEWT"); cube(st, .85, h + .12, -.95, .95, h + 1.05, .95, red, "SNEWT")
    st.face((-.94, h + .45, .98), X, 1.88, .12, Z, FLAT, WHITEP)
    for x in (-.9, .9):
        for z in (-.9, .9): de.beam((x, h + .1, z), (x, h + 2.1, z), .05, .05, FLAT, WHITEP)
    st.slab((-1.25, h + 2.2, -1.25), (1.25, h + 2.2, -1.25), (1.25, h + 2.0, 1.35), (-1.25, h + 2.0, 1.35), FLAT, red, n=UP); st.slab((-1.25, h + 2.0, 1.35), (1.25, h + 2.0, 1.35), (1.25, h + 2.2, -1.25), (-1.25, h + 2.2, -1.25), FLAT, dim(red, .65), n=-UP)
    st.face((-1.25, h + 1.9, 1.35), X, 2.5, .3, Z, FLAT, WHITEP)
    de.box((0, h + .12, -.2), (.6, .45, .5), 0, FLAT, dim(LEMON, .8), LEMON); de.box((0, h + .57, -.45), (.6, .5, .06), 0, FLAT, dim(LEMON, .8), LEMON)
    for i in range(8): y = .3 * (i + .5); de.box((0, y - .03, 1.0 + 1.1 * (1 - y / h)), (.7, .05, .16), 0, FLAT, dim(TEAK, .9), TEAK)
    for x in (-.4, .4): de.beam((x, 0, 2.1), (x, h, .95), .06, .06, FLAT, WHITEP); de.beam((x, h, .95), (x, h + 1.0, .95), .04, .04, FLAT, WHITEP)
    de.prism((1.0, h + 1.0, 1.0), 6, .03, .03, 2.2, FLAT, STEELL); de.slab((1.0, h + 3.1, 1.0), (1.0, h + 3.1, 1.75), (1.0, h + 2.6, 1.75), (1.0, h + 2.6, 1.0), FLAT, red, n=X)   # 红黄救生旗
    de.slab((1.0, h + 3.1, 1.0), (1.0, h + 3.1, 1.75), (1.0, h + 2.85, 1.75), (1.0, h + 2.85, 1.0), FLAT, LEMON, n=-X); de.slab((1.0, h + 2.85, 1.0), (1.0, h + 2.85, 1.75), (1.0, h + 2.6, 1.75), (1.0, h + 2.6, 1.0), FLAT, red, n=-X)
    de.blob((1.15, .0, -.3), (.12, 1.15, .3), dim(red, .8), red, seg=6, rings=5)                       # 救生浮板立着
    de.prism((-1.1, 0, 0), 8, .3, .3, .05, FLAT, red, red); de.prism((-1.1, .05, 0), 8, .3, .18, .06, FLAT, WHITEP)
    st.solid((0, 0, 0), (1.9, h + .12, 1.9))
    o = G(); o.add(st, p, yaw); d2 = G(); d2.add(de, p, yaw); return o, d2


def surfboard(g, p, yaw, c1, c2, h=2.1, lean=.18):
    s = G(); s.blob((0, h / 2, 0), (.27, h / 2, .035), dim(c1, .8), c1, seg=8, rings=6); s.face((-.04, .15, .036), X, .08, h - .3, Z, FLAT, c2); s.face((.04, .15, -.036), -X, .08, h - .3, -Z, FLAT, c2)
    P_, N_, U_, L_, C_, I_ = s.arrays(); M = np.array([[1, 0, 0], [0, np.cos(lean), np.sin(lean)], [0, -np.sin(lean), np.cos(lean)]]); t = G(); t.P = [P_ @ M.T]; t.Nn = [N_ @ M.T]; t.U = [U_]; t.L = [L_]; t.C = [C_]; t.I = [I_]; t.n = len(P_)
    g.add(t, p, yaw)


def surf_rack(p, yaw, rng):
    de = G(); s = G(); L = 4.4
    for x in (-L / 2, L / 2):
        s.beam((x, 0, -.45), (x, 1.5, 0), .1, .1, FLAT, TEAK); s.beam((x, 0, .45), (x, 1.5, 0), .1, .1, FLAT, TEAK)
    s.beam((-L / 2 - .1, 1.45, 0), (L / 2 + .1, 1.45, 0), .12, .12, FLAT, TEAK); s.beam((-L / 2, .35, -.35), (L / 2, .35, -.35), .1, .1, FLAT, dim(TEAK, .85))
    cols = [(CORAL, WHITEP), (CYAN, LEMON), (WHITEP, PINK), (LEMON, TAPE), (MINT, WHITEP), (PINK, NAVY)]
    for i in range(6): surfboard(s, (-L / 2 + .45 + i * .7, .05, -.32), np.pi + rng.uniform(-.05, .05), *cols[i], h=rng.uniform(1.9, 2.3), lean=.17)
    de.add(s, p, yaw); return de


def hut(p, yaw, seed):
    """海边酒吧小木屋「海の家」风：7×4.5，正面 +z 大开口吧台、粉白条纹遮篷、灯串、黑板菜单、高脚凳、木平台"""
    st = G(); de = G(); rng = np.random.default_rng(seed + 31); W, Dp, Hh = 7.0, 4.5, 3.0; wc = C(.92, .88, .80); wt = C(.36, .72, .78); fl = .2
    cube(st, -W / 2 - 1.2, 0, -Dp / 2 - .4, W / 2 + 1.2, fl, Dp / 2 + 2.6, TEAK, "SNEW", layer=PLANK_H); FL.floor(st, (-W / 2 - 1.2, -Dp / 2 - .4, W / 2 + 1.2, Dp / 2 + 2.6), fl, PLANK_H, dim(TEAK, 1.08), [(-W / 2, -Dp / 2, W / 2, Dp / 2 - .2, (FLAT, dim(TEAK, .7)))]); st.solid((0, 0, 1.1), (W + 2.4, fl, Dp + 3.0))
    g0 = V(0, fl, 0)
    st.wall(g0 + V(-W / 2, 0, Dp / 2), X, Z, W, Hh, PLANK_H, wt, holes=[(.5, 1.05, W - 1.0, 1.55)], dp=.2, hi=np.clip(dim(wt, 1.12), 0, 1))  # 正面：吧台大开口
    st.wall(g0 + V(W / 2, 0, -Dp / 2), -X, -Z, W, Hh, PLANK_H, dim(wt, .92))
    st.wall(g0 + V(W / 2, 0, Dp / 2), -Z, X, Dp, Hh, PLANK_H, dim(wt, .95), holes=[(1.2, 0, 1.0, 2.1)], dp=.15)
    st.wall(g0 + V(-W / 2, 0, -Dp / 2), Z, -X, Dp, Hh, PLANK_H, dim(wt, .95), holes=[(1.4, 1.2, 1.4, .9)], dp=.15)
    wi, wih = E(C(.62, .50, .40), .22), E(C(.86, .74, .58), .30)                                    # 屋里：四面内墙 + 顶棚（暖色、带点自发光 = 屋里开着灯；从窗 / 门 / 吧台口看进去不透空）
    st.wall(g0 + V(W / 2, 0, Dp / 2 - .2), -X, -Z, W, Hh, FLAT, wi, holes=[(.5, 1.05, W - 1.0, 1.55)], hi=wih, reveal=False)
    st.wall(g0 + V(-W / 2, 0, -Dp / 2 + .15), X, Z, W, Hh, FLAT, wi, hi=wih)
    st.wall(g0 + V(W / 2 - .15, 0, -Dp / 2), Z, -X, Dp, Hh, FLAT, dim(wi, .92), holes=[(Dp - 2.2, 0, 1.0, 2.1)], hi=dim(wih, .92), reveal=False)
    st.wall(g0 + V(-W / 2 + .15, 0, Dp / 2), -Z, X, Dp, Hh, FLAT, dim(wi, .92), holes=[(Dp - 2.8, 1.2, 1.4, .9)], hi=dim(wih, .92), reveal=False)
    st.flat(g0 + V(-W / 2, Hh, -Dp / 2), g0 + V(W / 2, Hh, -Dp / 2), g0 + V(W / 2, Hh, Dp / 2), g0 + V(-W / 2, Hh, Dp / 2), -UP, FLAT, E(C(.70, .58, .46), .25))
    for a in (-1, 1): st.solid((a * (W / 2 - .1), 0, 0), (.25, Hh + fl, Dp))
    st.solid((0, 0, -Dp / 2 + .1), (W, Hh + fl, .25)); st.solid((0, 0, Dp / 2 - .1), (W, 1.05 + fl, .25))
    # 屋顶：前高后低单坡、波纹铁皮珊瑚色、檐口白边
    yf, yb = fl + Hh + .55, fl + Hh + .05
    st.slab((-W / 2 - .5, yf, Dp / 2 + .9), (W / 2 + .5, yf, Dp / 2 + .9), (W / 2 + .5, yb, -Dp / 2 - .5), (-W / 2 - .5, yb, -Dp / 2 - .5), CORRUG, CORAL, n=UP)
    st.slab((-W / 2 - .5, yf - .02, Dp / 2 + .9), (W / 2 + .5, yf - .02, Dp / 2 + .9), (W / 2 + .5, yb - .02, -Dp / 2 - .5), (-W / 2 - .5, yb - .02, -Dp / 2 - .5), FLAT, C(.42, .32, .26), n=-UP)
    st.face((-W / 2 - .5, yf - .25, Dp / 2 + .9), X, W + 1, .3, Z, FLAT, WHITEP)
    for a in (-1, 1): st.slab((a * (W / 2 + .5), yf, Dp / 2 + .9), (a * (W / 2 + .5), yb, -Dp / 2 - .5), (a * (W / 2 + .5), yb - .3, -Dp / 2 - .5), (a * (W / 2 + .5), yf - .25, Dp / 2 + .9), FLAT, WHITEP, n=X * a)
    for a in (-1, 1): st.slab((a * W / 2, fl + Hh, Dp / 2), (a * W / 2, fl + Hh, -Dp / 2), (a * W / 2, yb, -Dp / 2), (a * W / 2, yf - .1, Dp / 2), FLAT, dim(wt, .95), n=X * a)
    st.face((-W / 2, fl + Hh, Dp / 2 + .01), X, W, .45, Z, FLAT, wc)
    # 招牌板（木板 + 色块字样：一排圆点 + 波浪条）
    sb = V(-2.2, fl + Hh + .62, Dp / 2 + .95); st.face(sb, X, 4.4, .9, Z, FLAT, C(.98, .94, .84, .35)); st.face(sb + V(.15, .62, .03), X, 4.1, .14, Z, FLAT, TAPE)
    for i, c in enumerate((CORAL, LEMON, CYAN, PINK, MINT)): disc_ = sb + V(.55 + i * .82, .35, .03); st.slab(disc_ + V(-.22, -.18, 0), disc_ + V(.22, -.18, 0), disc_ + V(.22, .22, 0), disc_ + V(-.22, .22, 0), FLAT, c, n=Z)
    for x in (-1.9, 1.9): st.beam(sb + V(x + 2.2, 0, -.02), sb + V(x + 2.2, -.6, -.4), .06, .06, FLAT, WOODD)
    # 吧台 + 条纹遮篷 + 柱子
    cube(st, -W / 2 + .5, fl, Dp / 2 + .02, W / 2 - .5, fl + 1.05, Dp / 2 + .5, wc, "SEW"); cube(st, -W / 2 + .4, fl + 1.05, Dp / 2 - .25, W / 2 - .4, fl + 1.12, Dp / 2 + .62, TEAK, "SNEWT")
    for i in range(10): de.face(V(-W / 2 + .6 + i * .6, fl + .15, Dp / 2 + .53), X, .3, .8, Z, FLAT, C(.84, .78, .66))   # 吧台竖条
    for i in range(14):
        x0 = -W / 2 - .2 + i * (W + .4) / 14; c = PINK if i % 2 == 0 else WHITEP
        st.slab((x0, fl + Hh - .2, Dp / 2 + .02), (x0 + (W + .4) / 14, fl + Hh - .2, Dp / 2 + .02), (x0 + (W + .4) / 14, fl + Hh - .75, Dp / 2 + 1.5), (x0, fl + Hh - .75, Dp / 2 + 1.5), FLAT, c, n=UP)
        st.slab((x0, fl + Hh - .75, Dp / 2 + 1.5), (x0 + (W + .4) / 14, fl + Hh - .75, Dp / 2 + 1.5), (x0 + (W + .4) / 14, fl + Hh - .2, Dp / 2 + .02), (x0, fl + Hh - .2, Dp / 2 + .02), FLAT, dim(c, .72), n=-UP)
        de.slab((x0, fl + Hh - .75, Dp / 2 + 1.5), (x0 + (W + .4) / 14, fl + Hh - .75, Dp / 2 + 1.5), (x0 + (W + .4) / 28, fl + Hh - .98, Dp / 2 + 1.5), (x0 + (W + .4) / 28, fl + Hh - .98, Dp / 2 + 1.5), FLAT, c, n=Z)
    # 室内：后墙酒架（发光冷柜 + 一排瓶子）、高脚凳
    cube(de, -W / 2 + .6, fl, -Dp / 2 + .1, -W / 2 + 2.2, fl + 1.9, -Dp / 2 + .7, C(.9, .92, .95), "SEWT"); de.face((-W / 2 + .7, fl + .2, -Dp / 2 + .73), X, 1.4, 1.6, Z, FLAT, C(.55, .85, 1, .7))
    for r in range(3):
        for i in range(4): de.box((-W / 2 + .85 + i * .33, fl + .3 + r * .52, -Dp / 2 + .55), (.18, .3, .1), 0, FLAT, (CORAL, LEMON, MINT, PINK)[(i + r) % 4], None)
    cube(de, -.5, fl + 1.3, -Dp / 2 + .1, 3.0, fl + 1.36, -Dp / 2 + .45, TEAK, "SET"); cube(de, -.5, fl + 1.9, -Dp / 2 + .1, 3.0, fl + 1.96, -Dp / 2 + .45, TEAK, "SET")
    for sh in (1.36, 1.96):
        for i in range(10): de.prism((-.3 + i * .34, fl + sh, -Dp / 2 + .28), 6, .05, .035, .26 + .06 * (i % 3), FLAT, (C(.3, .65, .5), C(.75, .45, .2), C(.85, .85, .9), C(.25, .45, .75))[i % 4], cap=True)
    for i in range(5): x = -2.4 + i * 1.2; de.prism((x, fl, Dp / 2 + 1.0), 6, .04, .04, .72, FLAT, STEELL, cap=False); de.prism((x, fl + .72, Dp / 2 + 1.0), 8, .19, .19, .06, FLAT, (CYAN, PINK, LEMON, MINT, CORAL)[i])
    # 黑板菜单（A 字立牌）：彩色粉笔横条
    mb = G(); mb.slab((-.4, 0, .25), (.4, 0, .25), (.4, 1.1, 0), (-.4, 1.1, 0), FLAT, WOODD, n=V(0, .2, 1)); mb.slab((-.33, .12, .253), (.33, .12, .253), (.33, 1.0, .053), (-.33, 1.0, .053), FLAT, C(.13, .20, .18), n=V(0, .2, 1))
    for i, (w, c) in enumerate(((.42, WHITEP), (.3, LEMON), (.48, PINK), (.25, WHITEP), (.4, CYAN), (.35, WHITEP))): y = .88 - i * .13; mb.slab((-.26, y, .31 - y * .227), (-.26 + w, y, .31 - y * .227), (-.26 + w, y + .05, .31 - (y + .05) * .227), (-.26, y + .05, .31 - (y + .05) * .227), FLAT, c, n=V(0, .2, 1))
    mb.slab((.4, 0, -.25), (-.4, 0, -.25), (-.4, 1.1, 0), (.4, 1.1, 0), FLAT, WOODD, n=V(0, .2, -1))
    de.add(mb, (W / 2 + .3, fl, Dp / 2 + 1.9), -.4)
    st.face(V(W / 2 + .03, fl + 1.3, -.9), Z, 1.2, .95, X, FLAT, C(.13, .20, .18))                                  # 侧墙大黑板
    for i, c in enumerate((WHITEP, CORAL, WHITEP, LEMON, CYAN)): de.face(V(W / 2 + .06, fl + 2.05 - i * .16, -.8), Z, .5 + .1 * (i % 3), .06, X, FLAT, c)
    # 门前两根灯串立柱 + 屋檐灯串
    lp = []
    for a in (-1, 1): q = V(a * (W / 2 + 1.0), fl, Dp / 2 + 2.4); de.beam(q, q + UP * 3.4, .1, .1, FLAT, WOODD); lp.append(q + UP * 3.3)
    bulbs(de, V(-W / 2 - .4, yf - .3, Dp / 2 + .95), V(W / 2 + .4, yf - .3, Dp / 2 + .95), .35, 16)
    bulbs(de, lp[0], V(-W / 2 - .4, yf - .3, Dp / 2 + .95), .3, 5); bulbs(de, lp[1], V(W / 2 + .4, yf - .3, Dp / 2 + .95), .3, 5)
    de.box(V(0, fl + Hh - .15, Dp / 2 - .4), (W - 1.5, .05, .1), 0, FLAT, C(1, .9, .7, .9), None)                     # 屋里灯条
    o, d2 = G(), G(); o.add(st, p, yaw); d2.add(de, p, yaw); c_, s_ = np.cos(yaw), np.sin(yaw)
    R2 = lambda q: (c_ * q[0] + s_ * q[2] + p[0], q[1] + p[1], -s_ * q[0] + c_ * q[2] + p[2])
    return o, d2, [R2(q) for q in lp], R2(V(0, fl + Hh, Dp / 2 + 1.0))


# ---------------------------------------------------------------- 地面痕迹：耙痕（成组细条）、脚印串、踩乱的场内色斑
def rake(g, p, yaw, L, n=5, gap=.22, c=SANDD, y=.03):
    """耙痕：几道略深的宽条（条太细太密时远处会闪成网点，所以宽一点、少一点）"""
    cy, sy = np.cos(yaw), np.sin(yaw); u = V(cy, 0, -sy); v = V(sy, 0, cy); p = V(p[0], y, p[1])
    for i in range(n): a = p + v * (i - n / 2) * gap - u * L / 2; g.flat(a - v * .05, a - v * .05 + u * L, a + v * .05 + u * L, a + v * .05, UP, FLAT, c)


def prints(g, rng, p, yaw, n, c, base):
    x, z = p; a = yaw
    for i in range(n):
        a += rng.uniform(-.25, .25); x += np.sin(a) * .7; z += np.cos(a) * .7
        if abs(x) > 39 or abs(z) > 24: break
        s = .14 * (1 if i % 2 else -1); fan(g, (x + np.cos(a) * s, z - np.sin(a) * s), .08, .15, -a, c, base, k=4, y=.036)


def path(g, pts, w, sf, k=.90, y=.012):
    """踩实的小路：沿折线的软边色带（中线深一点，两边 = 沙地色，所以没有硬边）"""
    P = np.asarray(pts, float); t = np.linspace(0, 1, max(2, int(np.sum(np.linalg.norm(np.diff(P, axis=0), axis=1)) / 1.5)) + 1); s_ = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]); s_ /= s_[-1]
    Q = np.stack([np.interp(t, s_, P[:, 0]), np.interp(t, s_, P[:, 1])], 1); d = np.gradient(Q, axis=0); d /= np.linalg.norm(d, axis=1)[:, None]; nrm = np.stack([-d[:, 1], d[:, 0]], 1)
    ww = w * (1 + .25 * np.sin(t * 17.0)); L3 = lambda q: np.stack([q[:, 0], np.full(len(q), y), q[:, 1]], 1)
    A = L3(Q - nrm * ww[:, None]); M = L3(Q); B = L3(Q + nrm * ww[:, None]); cA = sf(A[:, 0], A[:, 2]); cM = dim(sf(M[:, 0], M[:, 2]), k); cB = sf(B[:, 0], B[:, 2]); up = np.tile(UP, (len(t) - 1, 1))
    for (L_, R_, cl, cr) in ((A, M, cA, cM), (M, B, cM, cB)): g.raw([L_[:-1], R_[:-1], R_[1:], L_[1:]], [up] * 4, [cl[:-1], cr[:-1], cr[1:], cl[1:]])


def palm(g, p, rng, h=None, lean=None):
    """椰子树（不用叶片卡：叶子是弯的双面条带，远处也成形）：弯干 + 9 片羽叶 + 椰子"""
    h = rng.uniform(6.5, 8.5) if h is None else h; a0 = rng.uniform(0, 6.28); lean = rng.uniform(.8, 1.8) if lean is None else lean; p = np.asarray(p, float)
    t = np.linspace(0, 1, 7); D = V(np.cos(a0), 0, np.sin(a0)); P = p[None] + D[None] * (lean * t ** 2)[:, None] + UP[None] * (h * t)[:, None]
    g.tube(P, np.linspace(.22, .14, 7), C(.62, .50, .38), k=7)
    for i in (2, 4): g.prism(P[i] - UP * .06, 7, .175 - .016 * i, .19 - .016 * i, .12, FLAT, C(.52, .40, .30), C(.70, .58, .44), cap=False)
    top = P[-1]; lo = C(.16, .44, .30); hi = C(.42, .76, .38)
    for j in range(8):                                                                                # 羽叶：中肋 + 两侧一节节往叶尖斜出的小叶（锯齿轮廓，远看也是椰子树的剪影）
        b = j * 2 * np.pi / 8 + rng.uniform(-.2, .2); u = V(np.cos(b), 0, np.sin(b)); r = V(-np.sin(b), 0, np.cos(b)); L = rng.uniform(3.0, 3.9); rise = rng.uniform(.3, .9); ns = 5
        s_ = np.linspace(0, 1, ns + 1); C_ = [top + u * L * q + UP * (rise * np.sin(q * 2.2) - 1.9 * q * q) for q in s_]; W_ = .62 * np.sin(np.pi * np.clip(s_ * .9 + .1, 0, 1)) ** .5
        for i in range(ns):
            a1, a2 = C_[i], C_[i + 1]; d = a2 - a1; t0 = mix(lo, hi, .45 + .45 * (1 - s_[i])); t1 = mix(lo, hi, .35)
            for side in (-1, 1):
                o1 = a1 + r * side * W_[i] * .22 - UP * .03; o2 = a2 + d * .35 + r * side * W_[i + 1] - UP * (.22 * W_[i + 1] + .05)
                g.slab(a1, a2, o2, o1, FLAT, t1, t0, n=UP); g.slab(o1, o2, a2, a1, FLAT, dim(lo, .8), dim(lo, .62), n=-UP)
    for j in range(3): b = j * 2.1; g.blob(top + V(np.cos(b) * .2, -.25, np.sin(b) * .2), .16, C(.35, .42, .2), C(.55, .6, .25), seg=4, rings=3)
    g.solid((p[0], 0, p[2]), (.5, h * .5, .5))


def arch(g, p, yaw, span=9.0, hgt=5.2, r=.55):
    """充气拱门：半椭圆粗管，粉白分段 + 两个底座；横幅（中间一块色条）"""
    s = G(); n = 17; t = np.linspace(0, np.pi, n); P = np.stack([np.cos(t) * span / 2, np.sin(t) * hgt + r, 0 * t], 1)
    for i in range(n - 1): s.tube(P[i:i + 2] + (P[i + 1] - P[i]) * np.array([[-.02], [.02]]), r, PINK if (i // 2) % 2 == 0 else WHITEP, k=8)
    for a in (-1, 1): s.box((a * span / 2, 0, 0), (1.3, .5, 1.3), 0, FLAT, dim(TAPE, .8), TAPE, top=FLAT, topc=TAPE)
    s.face((-2.6, hgt - .9, r + .03), X, 5.2, 1.0, Z, FLAT, TAPE); s.face((2.6, hgt - .9, -r - .03), -X, 5.2, 1.0, -Z, FLAT, TAPE)
    for i, c in enumerate((LEMON, WHITEP, CYAN, WHITEP, PINK)): s.face((-2.2 + i * .95, hgt - .7, r + .06), X, .6, .6, Z, FLAT, c); s.face((2.2 - i * .95, hgt - .7, -r - .06), -X, .6, .6, -Z, FLAT, c)
    for a in (-1, 1): s.solid((a * span / 2, 0, 0), (1.3, hgt, 1.3))
    g.add(s, p, yaw)


def build(seed=0):
    rng = np.random.default_rng(seed); st = G(); de = G(); lamps = []
    deck(st, seed); skirt(st, seed); sf = sand_field(seed)
    st.solid((0, -3.0, 0), (80.0, 3.0, 50.0))                                                         # 台面整块（顶 = 0，往下 3 米），坡上不掉下去
    for cx, cz, yw in ((-40, -25, 0), (40, -25, 0), (40, 25, 0), (-40, 25, 0)):                     # 四角沙袋堆（护边内侧）
        for k, (dx, dz, a) in enumerate(((1.6 * np.sign(-cx), .5 * np.sign(-cz), 0), (.5 * np.sign(-cx), 1.6 * np.sign(-cz), np.pi / 2))): sandbags(de, (cx + dx, .04 * k, cz + dz), a, 5, 3, rng)
    # ---- 主赛场
    cx, cz = MC; L, W = 16.0, 8.0
    court_lines(st, cx, cz, L, W, TAPE, y=.06, gp=de)                                                   # 静态件里的地面带抬 6 cm（远处深度精度差，贴太近会闪）
    hz(de, cx - .04, cz - W / 2, cx + .04, cz + W / 2, .03, C(.82, .74, .58))                           # 网下的中线浅印
    bx0, bx1, bz0, bz1 = cx - 13.2, cx + 13.2, cz - 8.4, cz + 8.4
    adboards(st, bx0, bx1, bz0, bz1, [(0, cx - 12.0, 1.6), (0, cx + 12.0, 1.6), (1, cx - 12.0, 1.6), (1, cx + 12.0, 1.6), (2, cz, 2.4), (3, cz, 2.4)], seed)
    for a in (-1, 1): hz(st, bx0 + .2, cz + a * 8.0 - .35, bx1 - .2, cz + a * 8.0 + .35, .06, C(.14, .46, .88))    # 围板内侧蓝色地垫带（静态：远处也看得出赛场）
    for a in (-1, 1): hz(st, cx + a * 12.8 - .35, bz0 + .5, cx + a * 12.8 + .35, bz1 - .5, .06, C(.14, .46, .88))
    net(de, cx, cz, 8.5, 2.43, gs=st)
    for a in (-1, 1): net_post(st, cx, cz + a * 4.8, 2.43, TAPE, .17)
    ref_stand(de, (cx, 0, cz - 6.15), 0.0); score_table(de, (cx, 0, cz + 6.6), np.pi)
    team_bench(de, (cx - 6.5, 0, cz + 7.3), np.pi, CYAN); team_bench(de, (cx + 6.5, 0, cz + 7.3), np.pi, PINK)
    for q in ((cx - 4.2, .11, cz + 1.3), (cx + 13.6, .11, cz + 2.0), (cx + 6.0, .11, cz - 6.6)): ball(de, q)
    # ---- 看台（北 8 排背靠 −z，南 6 排背靠 +z）
    for rows, z, yaw, k in ((8, cz - 9.3, 0.0, 0), (6, cz + 9.3, np.pi, 1)):
        s1, d1 = stand(rows, 22.0, k, seed + k); st.add(s1, (cx, 0, z), yaw); de.add(d1, (cx, 0, z), yaw)
    # ---- 比分大屏（西端，朝东偏南）
    s1, d1 = scoreboard(seed); yb = np.pi / 2 - .22; st.add(s1, (cx - 20.5, 0, cz - 1.5), yb); de.add(d1, (cx - 20.5, 0, cz - 1.5), yb)
    # ---- 泛光灯 4 根
    for q in ((cx - 13.6, cz - 19.5), (cx + 13.6, cz - 19.5), (cx - 13.6, cz + 18.0), (cx + 13.6, cz + 18.0)):
        s1, d1, hp = floodlight((q[0], 0, q[1]), (cx + (q[0] - cx) * .2, 0, cz)); st.add(s1); de.add(d1); lamps.append(tuple(np.round(hp, 2)))
    # ---- 练习场（东北）
    px, pz = PC; court_lines(de, px, pz, 16, 8, C(.98, .80, .16), w=.06); net(de, px, pz, 8.5, 2.43, col=C(.12, .14, .18), gs=st)
    for a in (-1, 1): net_post(st, px, pz + a * 4.8, 2.43, None, .09)
    for i in range(6): rake(de, (px - 6 + i * 2.6 + rng.uniform(-.4, .4), pz + rng.uniform(-2.5, 2.5)), rng.uniform(-.3, .3), rng.uniform(2.5, 4.5), c=dim(sf(px, pz), .965))
    for i in range(3): ball(de, (px + rng.uniform(-9, 9), .11, pz + rng.uniform(-5, 5)))
    for a in (-1, 1): team_bench(de, (px + a * 5, 0, pz - 5.6), 0.0, (MINT, LEMON)[a > 0])
    # ---- 休闲区：遮阳伞 + 躺椅；海边小屋；灯串；救生员台；冲浪板架
    ucols = [(PINK, WHITEP), (CYAN, WHITEP), (LEMON, CORAL), (MINT, WHITEP), (CORAL, WHITEP), (TAPE, LEMON)]
    upos = [(9.0, 7.5), (13.5, 10.0), (9.5, 14.5), (14.0, 18.5), (19.5, 14.0), (19.0, 21.0)]
    for i, (ux, uz) in enumerate(upos):
        umbrella(st, de, (ux, 0, uz), *ucols[i], r=rng.uniform(1.4, 1.75), h=rng.uniform(2.3, 2.6), tilt=rng.uniform(-.15, .15))
        for a in (-1, 1): lounger(de, (ux + a * .85, 0, uz + .3), np.pi + rng.uniform(-.15, .15), (ucols[i][0], WHITEP, CYAN)[(i + a) % 3])
        de.box((ux, 0, uz - 1.1), (.4, .3, .3), rng.uniform(0, 1), FLAT, dim(ucols[i][0], .8), ucols[i][0], top=FLAT, topc=WHITEP)
    for i, (tx, tz, ta) in enumerate(((11.2, 12.4, .3), (16.5, 16.0, -.2), (12.0, 20.6, .9), (21.5, 17.6, .1), (6.8, 11.0, -.5), (17.0, 7.5, .6))):   # 沙滩巾（条纹）+ 拖鞋
        c1, c2 = ucols[i][0], WHITEP; u = V(np.cos(ta), 0, -np.sin(ta)); v = V(np.sin(ta), 0, np.cos(ta)); o = V(tx, .06, tz)
        for k in range(5): a = o + u * (-.8) + v * (-.45 + k * .18); de.flat(a, a + u * 1.6, a + u * 1.6 + v * .18, a + v * .18, UP, FLAT, c1 if k % 2 == 0 else c2)
        for sgn in (-1, 1): de.box(o + u * 1.05 + v * sgn * .1, (.1, .03, .26), ta, FLAT, dim(c1, .8), c1)
    hs, hd, hl, hlamp = hut((31.5, 0, 5.0), -np.pi / 2 + .25, seed); st.add(hs); de.add(hd); lamps.append(tuple(np.round(hlamp, 2)))
    pts = [V(24.0, 3.4, 20.5), V(24.5, 3.4, 12.0), V(22.0, 3.4, 4.0)]
    for q in pts: de.beam(q - UP * 3.4, q, .1, .1, FLAT, WOODD); de.prism(q - UP * 3.4, 6, .2, .16, .3, FLAT, SANDD)
    for a, b in ((pts[0], pts[1]), (pts[1], pts[2]), (pts[0], V(16.0, 3.3, 22.5)), (pts[2], V(*hl[0])), (pts[1], V(*hl[1]))): bulbs(de, a, b, .45, int(np.linalg.norm(b - a) / .7))
    de.beam(V(16.0, 0, 22.5), V(16.0, 3.4, 22.5), .1, .1, FLAT, WOODD)
    lamps += [tuple(np.round(q - UP * .4, 2)) for q in pts]
    ls, ld = lifeguard((33.0, 0, 18.5), np.pi * 0.05); st.add(ls); de.add(ld); lamps.append((33.0, 2.6, 18.5))
    de.add(surf_rack((36.5, 0, -6.0), -np.pi / 2, rng))
    # ---- 南沿一排羽毛旗、主场入口两侧也插几面
    fl_cols = [(PINK, WHITEP, CYAN), (CYAN, TAPE, WHITEP), (LEMON, CORAL, TAPE), (WHITEP, PINK, LEMON), (MINT, NAVY, WHITEP), (TAPE, LEMON, WHITEP)]
    for i, x in enumerate(np.arange(-37.5, 5.0, 3.4)): feather(de, (x, 0, 23.2), rng.uniform(-.3, .3) + .2, fl_cols[i % 6], rng)
    for i, (x, z) in enumerate(((cx - 15.0, cz + 10.5), (cx - 15.0, cz - 10.5), (cx + 15.0, cz + 10.5), (cx + 15.0, cz - 10.5), (31.0, 12.0), (27.5, 12.5))): feather(de, (x, 0, z), rng.uniform(-.6, .6), fl_cols[(i + 3) % 6], rng)
    # ---- 地面痕迹：耙痕（空地）+ 脚印串（入口 → 看台 / 小屋 / 海）
    for i in range(14):
        q = (rng.uniform(-38, 38), rng.uniform(-23, 23))
        if abs(q[0] - cx) < 15 and abs(q[1] - cz) < 17: continue
        rake(de, q, rng.uniform(0, 3.14), rng.uniform(3, 6), c=dim(sf(*q), .965))
    base = SAND
    arch(st, (-24.0, 0, 20.5), 0.0)
    for q in ((-35.0, -20.5), (-35.0, 16.5), (6.0, 20.5), (24.0, -20.0), (35.5, 12.0), (26.5, 21.5), (3.5, -21.5)): palm(st, (q[0], 0, q[1]), rng)
    for p0, a0 in (((-30, 24), np.pi), ((-6, 24), np.pi + .3), ((5, 24), np.pi - .4), ((12, 24), np.pi + .7), ((25, 24), np.pi - .9), ((30, -20), .3), ((-36, -10), 1.2)):
        prints(de, rng, p0, a0, 16, lambda x, z: dim(sf(x, z), .86), sf)
    return {"size": (80.0, 50.0), "static": st, "detail": de, "anim": [], "lamps": lamps}


if __name__ == "__main__":
    b = build(0)
    for k in ("static", "detail"): print(k, tris(b[k]), "solids", len(b[k].solids))
    print("lamps", len(b["lamps"]))
