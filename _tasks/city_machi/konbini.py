"""MC-01 可以走进去的便利店「ミナモマート」。build() -> {"main","det","inner","roof"}（G），W 面宽 14、D 进深 12。
   原点 = 地块临街边线中点，地块 x∈[−7,7] z∈[−12,0]，正面 +z；左侧 −x 也是临街面。店面外墙 z=−2；门头在 3.1 米以上往外挑（前 0.5、左 0.3）。
   室内：地面 .12、净高 3.3（天花 3.42）；门洞 x∈[2.0,4.2] 高 2.7；过道 ≥ 2.0。屋顶、天花、灯带在 roof（人进店整个隐藏）。
   ENTER = 进店判定盒 (x0, z0, x1, z1)；DOOR = 门洞中心。"""
import numpy as np
from kit import *
import atlas
W, D = 14.0, 12.0
ENTER = (-6.5, -11.5, 6.5, -2.2); DOOR = (3.1, .12, -2.0)
FY, CY = .12, 3.42                                             # 室内地面、天花
X, Z = V(1, 0, 0), V(0, 0, 1)
BL = C(.12, .225, .64, .06); BD = C(.055, .11, .37); BB = C(.20, .45, .86, .05); YE = C(.96, .72, .13); TAPE = C(.04, .10, .86, .12)
FR = C(.185, .165, .17); FRL = C(.30, .27, .27); CW = C(1, .95, .84); WH = C(.93, .94, .95); SHW = C(.97, .95, .92)
DX0, DX1 = 2.0, 4.2                                            # 门洞


def E(c, e): c = np.array(c, float); c[3] = 1 - e; return c


def crop(n, x0=0., y0=0., x1=1., y1=1.):
    """图集一块里的一小块（0~1，y 往下）"""
    a, b, c, d = atlas.rect(n); return (a + (c - a) * x0, b + (d - b) * y0, a + (c - a) * x1, b + (d - b) * y1)


def pic(g, n, o, u, nn, w, h, e=.06, k=1.0, sub=None): g.atlas(o, u, nn, w, h, atlas.kind(n), atlas.rect(n) if sub is None else crop(n, *sub), C(k, k, k, e))


def cube(g, x0, y0, z0, x1, y1, z1, c, faces="SEWT", layer=FLAT, lo=.8, e=0.0, top=None):
    """轴对齐盒，只画要的面：S +z、N −z、E +x、W −x、T 顶、B 底；下暗上亮"""
    a = E(dim(c, lo), e); b = E(c, e); t = E(np.clip(dim(c, 1.06), 0, 1) if top is None else top, e); w, h, d = x1 - x0, y1 - y0, z1 - z0
    if "S" in faces: g.face((x0, y0, z1), X, w, h, Z, layer, a, b)
    if "N" in faces: g.face((x1, y0, z0), -X, w, h, -Z, layer, a, b)
    if "E" in faces: g.face((x1, y0, z1), -Z, d, h, X, layer, dim(a, .94), dim(b, .94))
    if "W" in faces: g.face((x0, y0, z0), Z, d, h, -X, layer, dim(a, .94), dim(b, .94))
    if "T" in faces: g.flat((x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1), UP, layer, t)
    if "B" in faces: g.flat((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), -UP, layer, dim(a, .7))


def hz(g, x0, z0, x1, z1, y, c, n=UP, layer=FLAT): g.flat((x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1), n, layer, c)


def wallbox(g, x0, z0, x1, z1, h, y0=0.0): g.solid(((x0 + x1) / 2, y0, (z0 + z1) / 2), (x1 - x0, h, z1 - z0))


def disc(g, p, r, c, n=Z, k=8):
    p = np.asarray(p, float); n = np.asarray(n, float); u = np.cross(UP, n); a = np.arange(k) * 2 * np.pi / k; q = [p + (u * np.cos(t) + UP * np.sin(t)) * r for t in a]
    for i in range(0, k, 2): g.slab(p, q[i], q[i + 1], q[(i + 2) % k], FLAT, c, n=n)


# ---------------------------------------------------------------- 落地窗：o = 左下角（从外看）、u 右、n 外法线；只有框、腰贴
def glazing(g, o, u, n, L, k, y0=FY, y1=3.3, tr=2.72, ends=(1, 1)):
    o, u, n = np.asarray(o, float), np.asarray(u, float), np.asarray(n, float); at = lambda a, y, t=0.0: o + u * a + UP * (y - o[1]) + n * t
    g.beam(at(0, y0 + .10), at(L, y0 + .10), .16, .20, FLAT, FR); g.beam(at(0, tr), at(L, tr), .12, .09, FLAT, FR); g.beam(at(0, y1 - .05), at(L, y1 - .05), .12, .10, FLAT, dim(FR, .8))
    for i in range(k + 1):
        if (i == 0 and not ends[0]) or (i == k and not ends[1]): continue
        a = L * i / k; w = .09 if 0 < i < k else .12; g.strip(at(a - w / 2, y0, -.06), u, n, w, y1 - y0, .13, FR); g.face(at(a + w / 2, y0, -.07), -u, w, y1 - y0, -n, FLAT, dim(FR, .9), FRL)
    for y, h in ((1.02, .15), (.84, .05)): g.face(at(.05, y), u, L - .1, h, n, FLAT, TAPE); g.face(at(L - .05, y, -.01), -u, L - .1, h, -n, FLAT, TAPE)


def glass_poster(g, n, o, u, nn, w, e=.10):
    """贴在玻璃里侧的海报：外面看正面，屋里也是正面"""
    h = w * 4 / 3; o, u, nn = (np.asarray(v, float) for v in (o, u, nn)); pic(g, n, o, u, nn, w, h, e); pic(g, n, o + u * w - nn * .02, -u, -nn, w, h, .22)


def inwall(g, o, u, n, w):
    """内墙：暖白、上缘蓝腰线、踢脚（贴面都离墙 3.2 厘米，SCN-11：再近远看会闪）"""
    o, u, n = np.asarray(o, float), np.asarray(u, float), np.asarray(n, float); g.face(o + UP * FY, u, w, 1.4, n, FLAT, E(dim(CW, .80), .34), E(dim(CW, .95), .42)); g.face(o + UP * (FY + 1.4), u, w, CY - FY - 1.4, n, FLAT, E(dim(CW, .95), .42), E(CW, .50))
    for y, h in ((3.13, .15), (3.06, .03)): g.face(o + UP * y + n * .032, u, w, h, n, FLAT, C(.13, .27, .78, .35))
    g.face(o + UP * FY + n * .032, u, w, .11, n, FLAT, C(.22, .23, .29, .05))


# 摆设的落地范围（x0, z0, x1, z1）：地面按离它多远压暗，当接触影
FOOT = [(-4.5, -8.96, -3.63, -4.94), (-1.63, -8.96, -.77, -4.94), (1.235, -8.96, 2.095, -4.94), (-6.7, -11.7, 1.9, -11.0), (1.9, -11.7, 4.05, -10.9), (4.1, -9.6, 4.8, -5.0), (4.1, -5.7, 6.3, -5.0), (6.2, -9.9, 6.7, -5.1), (5.36, -2.98, 6.7, -2.3), (5.92, -4.75, 6.7, -3.15), (-6.3, -2.80, -3.1, -2.3)]


def floor(g):
    """店里地面：棋盘地砖，顶点上带接触影，靠窗一带更亮（天光），里面是灯光的暖白"""
    xs = np.unique(np.round(np.concatenate([[-6.7, 6.7, 3.1, -6.3, -2.7, .2], *[(a - .38, a - .02, c + .02, c + .38) for a, _, c, _ in FOOT[:3]], (4.08, 3.7)]), 3)); zs = np.array([-11.7, -10.95, -10.5, -9.4, -8.98, -8.0, -6.5, -5.4, -4.92, -4.5, -3.2, -2.84, -2.3]); xs = xs[(xs >= -6.7) & (xs <= 6.7)]
    def col(x, z):
        d = min(np.hypot(max(a - x, 0, x - c), max(b - z, 0, z - e)) for a, b, c, e in FOOT); k = .50 + .50 * np.clip(d / .38, 0, 1) ** .7; w = np.clip((z + 6.2) / 3.6, 0, 1); w = max(w, np.clip((-4.6 - x) / 2.0, 0, 1) * np.clip((z + 8.4) / 1.5, 0, 1)); c = C(1, .95, .87) * (1 - w) + C(1, .985, .96) * w; c[:3] *= k; return E(c, .36 + .06 * w)
    Q = np.array([[V(x, FY, z) for x in xs] for z in zs]); K = np.array([[col(x, z) for x in xs] for z in zs]); f = lambda A: [A[:-1, :-1].reshape(-1, A.shape[-1]), A[:-1, 1:].reshape(-1, A.shape[-1]), A[1:, 1:].reshape(-1, A.shape[-1]), A[1:, :-1].reshape(-1, A.shape[-1])]
    q = f(Q); g.raw(q, [np.tile(UP, (len(q[0]), 1))] * 4, f(K), CHECKER, [p[:, [0, 2]] / span(CHECKER) for p in q])


def build_main():
    g = G()
    # 地面：门前人字砖 + 一条石边 + 台口；店里棋盘地砖（窗影落在这上面）
    hz(g, -7, -1.98, 7, -.3, .02, C(.96, .95, .94), layer=HERRING); hz(g, -7, -.3, 7, 0, .02, C(.84, .83, .84), layer=CURB)
    for x0, z0, x1, z1 in ((-7, -2.3, .98, -1.86), (5.22, -2.3, 7, -1.86), (.98, -2.3, 5.22, -2.22), (.98, -2.02, 5.22, -1.86)): hz(g, x0, z0, x1, z1, FY, C(.70, .69, .70))       # SCN-11：给门槛让位，同高镶嵌
    g.face((-7, .02, -1.86), X, 14, .10, Z, FLAT, C(.42, .42, .46), C(.66, .65, .67))
    floor(g)
    inwall(g, (-6.7, 0, -11.7), X, Z, 13.4); inwall(g, (6.7, 0, -2.3), -Z, -X, 9.4); inwall(g, (-6.7, 0, -7.4), -Z, X, 4.3); inwall(g, (6.7, 0, -2.3), -X, -Z, 1.4)
    for i in range(9): pic(g, "cooler_%d" % (i % 4), (-5.6 + .82 * i, .34, -11.66), X, Z, .80, 1.62, .45)      # 远看用的冷柜底图（近处被 inner 的真冷柜挡住）
    g.face((-5.6, 1.98, -11.66), X, 7.4, .3, Z, FLAT, C(.12, .30, .80, .5))
    # 正面落地窗、转角柱、门
    glazing(g, (-6.5, FY, -2.12), X, Z, 7.4, 5, ends=(1, 0)); glazing(g, (-6.88, FY, -7.4), Z, -X, 4.9, 4)
    cube(g, -7, 0, -2.5, -6.5, 3.3, -2, BB, "SWNE", FLAT, .85); g.strip((-7.0, .12, -2.0), X, Z, .10, 3.1, .03, BL); g.strip((-7, .12, -2.5), Z, -X, .10, 3.1, .03, BL)
    for y in (1.42, 1.56): g.face((-6.88, y, -1.975), X, .36, .045, Z, FLAT, WH); g.face((-7.03, y, -2.38), Z, .36, .045, -X, FLAT, WH)
    for x, w in ((.82, .16), (5.22, .16)): cube(g, x, FY, -2.26, x + w, 3.3, -1.96, FR, "SNEW")
    cube(g, .98, 2.82, -2.24, 5.22, 3.04, -1.98, dim(FR, 1.15), "SNB"); g.beam((.98, 3.25, -2.1), (5.22, 3.25, -2.1), .12, .10, FLAT, dim(FR, .8)); hz(g, .98, -2.22, 5.22, -2.02, FY, C(.34, .33, .35))
    cube(g, 2.86, 2.86, -1.98, 3.34, 2.98, -1.92, C(.12, .12, .14), "SEWB")
    for x0, x1 in ((.96, 2.02), (4.18, 5.24)):                                                   # 停在两侧的玻璃门扇
        for x in (x0, x1 - .07): cube(g, x, FY + .02, -2.20, x + .07, 2.80, -2.14, FRL, "SNEW")
        for y in (FY + .02, 2.72): cube(g, x0 + .07, y, -2.19, x1 - .07, y + .10, -2.15, FRL, "SNT")
        for y, h in ((1.02, .15), (.84, .05)): g.face((x0 + .07, y, -2.16), X, x1 - x0 - .14, h, Z, FLAT, TAPE); g.face((x1 - .07, y, -2.18), -X, x1 - x0 - .14, h, -Z, FLAT, TAPE)
    # 右端蓝竖板墙（垃圾箱背后）
    g.face((5.38, 0, -2), X, 1.62, 3.3, Z, PLANK_V, dim(BL, .75), BL); g.strip((6.72, 0, -2), X, Z, .28, 3.3, .07, BB)
    for y in (1.42, 1.56): g.face((5.38, y, -1.975), X, 1.34, .045, Z, FLAT, WH); g.face((6.72, y, -1.91), X, .28, .045, Z, FLAT, WH)
    # 左侧后半：蓝竖板墙 + 亮蓝员工门
    g.face((-7, 0, -12), Z, 4.6, 3.3, -X, PLANK_V, dim(BL, .72), BL); cube(g, -7.06, 0, -7.62, -6.82, 3.3, -7.40, BB, "WNS")
    for y in (1.42, 1.56): g.face((-7.025, y, -10.45), Z, 2.82, .045, -X, FLAT, WH)
    g.strip((-7, FY, -11.62), Z, -X, 1.06, 2.16, .05, dim(BB, .7)); g.face((-7.085, FY + .04, -11.54), Z, .90, 2.06, -X, FLAT, dim(BB, .82), BB); g.face((-7.12, 1.45, -11.36), Z, .42, .40, -X, FLAT, C(.10, .13, .22)); cube(g, -7.155, 1.05, -10.80, -7.085, 1.20, -10.72, STEEL, "WST")
    # 右侧、背面外墙：浅灰外墙板，腰线、墙脚暗
    for o, u, n, w in (((7, 0, -2), -Z, X, 10), ((7, 0, -12), -X, -Z, 14)):
        o = np.asarray(o, float); g.face(o, u, w, .5, n, CONCRETE, C(.44, .45, .50), C(.60, .60, .63)); g.face(o + UP * .5, u, w, 4.1, n, SIDING, C(.74, .74, .75), C(.88, .87, .85)); g.face(o + UP * 3.3 + n * .03, u, w, .22, n, FLAT, BL); g.face(o + UP * .5 + n * .03, u, w, .06, n, FLAT, C(.78, .78, .78))
    # 门头灯箱：前、左两面 + 黄下沿（斜收）+ 灯带 + 压顶
    y0, y1, zf, xl = 3.32, 4.6, -1.5, -7.3; pic(g, "fascia_konbini", (xl, y0, zf), X, Z, 14.3, y1 - y0, .30)
    sw = (y1 - y0) * 4; pic(g, "fascia_konbini_side", (xl, y0, zf - sw), Z, -X, sw, y1 - y0, .30); side_plain(g, (xl, y0, -12), 10.5 - sw, y1 - y0)
    g.face((7, y0, zf), -Z, .5, y1 - y0, X, FLAT, dim(BL, .9), BL); g.face((-7, y0, -12), -X, .3, y1 - y0, -Z, FLAT, dim(BL, .8), BL)
    a = [V(xl, y0, -12), V(xl, y0, zf), V(7, y0, zf)]; b = [V(xl + .10, y0 - .16, -12), V(xl + .10, y0 - .16, zf - .16), V(7, y0 - .16, zf - .16)]; c = [V(-7, y0 - .16, -12), V(-7, y0 - .16, -2), V(7, y0 - .16, -2)]
    for i, n in ((0, -X), (1, Z)): g.slab(b[i], b[i + 1], a[i + 1], a[i], FLAT, dim(YE, .88), YE, n=n - UP * .4); g.slab(b[i], b[i + 1], c[i + 1], c[i], FLAT, C(.20, .20, .27), n=-UP)
    g.face((7, y0 - .16, zf - .16), -Z, .34, .16, X, FLAT, dim(YE, .8))
    hz(g, -6.9, -1.92, 6.9, -1.83, y0 - .19, C(1, .80, .80, .9), -UP); hz(g, -7.16, -11.8, -7.11, -2.2, y0 - .19, C(1, .80, .80, .9), -UP)
    cap = C(.80, .82, .86)
    for p, q, m in (((xl, zf), (7, zf), -Z), ((xl, -12), (xl, zf), X), ((7, zf), (7, -12), -X), ((7, -12), (xl, -12), Z)):       # 压顶 + 女儿墙里侧
        p, q = V(p[0], y1, p[1]) - m * .04, V(q[0], y1, q[1]) - m * .04; i0, i1 = p + m * .30, q + m * .30; t = UP * .07
        g.slab(p + t, q + t, i1 + t, i0 + t, FLAT, cap, n=UP); g.slab(p, q, q + t, p + t, FLAT, dim(cap, .85), n=-m); g.slab(i0 - UP * .55, i1 - UP * .55, i1 + t, i0 + t, FLAT, C(.50, .52, .58), C(.66, .67, .70), n=m)
    for o, u, n, w in (((5.3, 0, -2.31), -X, -Z, 12.0), ((-6.69, 0, -2.3), -Z, X, 5.1)):                                          # 窗顶上的封板（店里看）：蓝腰线接着绕一圈
        o = np.asarray(o, float); g.face(o + UP * 3.22, u, w, .20, n, FLAT, E(dim(CW, .9), .40)); g.face(o + UP * 3.22 + n * .032, u, w, .06, n, FLAT, C(.13, .27, .78, .35))
    # 停车挡
    for x in (-5.6, -3.9, -2.2):
        g.bevel((x, .02, -.62), (1.1, .16, .18), 0, FLAT, C(.80, .79, .76), .04)
        for s in (-.36, .36): cube(g, x + s - .12, .02, -.715, x + s + .12, .185, -.52, C(.95, .72, .12), "ST")
    # 碰撞
    wallbox(g, -7, -12, 7, -2, .12); wallbox(g, -7, -12, 7, -11.5, 4.6); wallbox(g, 6.5, -12, 7, -2, 4.6); wallbox(g, -7, -12, -6.5, -2, 4.6); wallbox(g, -7, -2.5, DX0, -2, 4.6); wallbox(g, DX1, -2.5, 7, -2, 4.6); wallbox(g, DX0, -2.5, DX1, -2, 1.78, 2.82)
    return g


def side_plain(g, o, w, h):
    """侧面灯箱接着往后的素蓝段：粉白细条 + 黄下沿，和图集里的门头接上"""
    o = np.asarray(o, float); g.face(o, Z, w, h, -X, FLAT, C(.125, .23, .67, .30), C(.16, .27, .75, .30))
    for y, hh, c in ((0, h * .16, YE), (h * .19, h * .065, C(.92, .92, 1)), (h * .955, h * .045, C(.96, .78, .84))): g.face(o + UP * y - X * .032, Z, w, hh, -X, FLAT, E(c, .3))


# ---------------------------------------------------------------- 门外近景件
def build_det():
    g = G()
    # 垃圾分类箱四个
    for i, (c, t) in enumerate(((C(.22, .50, .82), 0), (C(.90, .52, .16), 1), (C(.30, .62, .38), 0), (C(.62, .64, .68), 1))):
        x = 5.42 + i * .385; cube(g, x, .12, -1.95, x + .365, 1.02, -1.52, C(.86, .87, .89), "SEW"); cube(g, x, 1.02, -1.95, x + .365, 1.10, -1.50, C(.40, .42, .47), "SEWT"); g.face((x + .03, .70, -1.498), X, .305, .26, Z, FLAT, c)
        if t: disc(g, (x + .1825, .83, -1.475), .075, C(.07, .07, .09))
        else: g.face((x + .07, .79, -1.475), X, .225, .09, Z, FLAT, C(.07, .07, .09))
        g.face((x + .05, .22, -1.498), X, .265, .36, Z, FLAT, C(.76, .78, .81)); g.face((x + .05, .60, -1.495), X, .265, .035, Z, FLAT, c)
    # 侧墙：两台空调外机（上下错开）、电表、雨落管、通风口、壁灯
    ac(g, (-7.0, .16, -9.35)); ac(g, (-7.0, 1.78, -8.35), br=True)
    g.tube([(-7.10, .1, -9.98), (-7.10, 3.0, -9.98), (-7.04, 3.14, -9.98)], .05, C(.66, .69, .75), 6)
    for y in (.6, 1.9): g.box((-7.05, y, -9.98), (.10, .05, .16), 0, FLAT, C(.45, .47, .53))
    g.tube([(-7.06, 1.0, -8.0), (-7.06, 1.5, -8.0), (-7.06, 1.5, -7.85), (-7.06, 3.1, -7.85)], .022, C(.80, .80, .78), 4)
    cube(g, -7.16, 1.72, -10.36, -7.0, 2.14, -10.10, C(.82, .83, .82), "WSNTB"); pic(g, "sticker_meter", (-7.18, 1.78, -10.34), Z, -X, .22, .22)
    cube(g, -7.10, 2.46, -10.75, -7.0, 2.72, -10.42, C(.30, .33, .42), "WSNTB")
    for k in range(3): g.face((-7.12, 2.49 + .075 * k, -10.73), Z, .29, .035, -X, FLAT, C(.66, .69, .76))
    cube(g, -7.20, 2.38, -11.2, -7.0, 2.52, -11.0, C(1, .93, .78, .6), "WSNB"); cube(g, -7.24, 2.52, -11.24, -7.0, 2.56, -10.96, dim(FR, 1.2), "WSNT")
    # 海报框（右墙）、告示；玻璃上的大海报（正反面）
    cube(g, 5.50, 1.72, -2.0, 6.22, 2.66, -1.95, WH, "SEWTB"); pic(g, "poster_4", (5.54, 1.76, -1.918), X, Z, .64, .86, .15); pic(g, "notice_0", (6.30, 1.80, -1.97), X, Z, .34, .45, .05)
    glass_poster(g, "poster_0", (-6.36, 1.28, -2.14), X, Z, .98); glass_poster(g, "poster_6", (-1.95, 1.28, -2.14), X, Z, .98); glass_poster(g, "poster_9", (-6.86, 1.28, -6.0), Z, -X, .96)
    for x in (1.32, 4.56): pic(g, "flag_new", (x, 1.42, -2.155), X, Z, .30, .9, .1); pic(g, "flag_new", (x + .30, 1.42, -2.185), -X, -Z, .30, .9, .2)
    # 伞架、脚垫、A 字小黑板
    ux, uz = 1.30, -1.62
    for y in (.16, .62):
        for a, b in (((-.3, -.13), (.3, -.13)), ((-.3, .13), (.3, .13)), ((-.3, -.13), (-.3, .13)), ((.3, -.13), (.3, .13))): g.beam((ux + a[0], y, uz + a[1]), (ux + b[0], y, uz + b[1]), .025, .025, FLAT, STEEL)
    for a in (-.3, .3):
        for b in (-.13, .13): cube(g, ux + a - .0125, .03, uz + b - .0125, ux + a + .0125, .64, uz + b + .0125, STEEL, "SEWN")
    cube(g, ux - .31, .03, uz - .14, ux + .31, .07, uz + .14, C(.28, .30, .36), "SEWT")
    for dx, dz, c, l in ((-.2, -.05, C(.86, .30, .28), .06), (-.04, .05, C(.94, .94, .97), -.05), (.12, -.03, C(.20, .34, .70), .04), (.22, .06, C(.97, .78, .22), -.06)):
        g.prism((ux + dx, .09, uz + dz), 5, .014, .048, .62, FLAT, dim(c, .75), c, cap=False); g.tube([(ux + dx, .68, uz + dz), (ux + dx + l * .2, .86, uz + dz), (ux + dx + l, .90, uz + dz), (ux + dx + l * 1.5, .84, uz + dz)], .014, C(.24, .18, .16), 4)
    cube(g, 2.05, .02, -1.80, 4.15, .085, -.95, C(.16, .20, .38), "SEWT", top=C(.17, .22, .42)); hz(g, 2.2, -1.68, 4.0, -1.62, .105, C(.90, .90, .92)); hz(g, 2.2, -1.13, 4.0, -1.07, .105, C(.96, .74, .16))
    board(g, (5.05, .02, -.85), -.25)
    # 幟旗两面、自行车架、招牌立柱
    for x in (-6.55, -.2): nobori(g, (x, .02, -.75))
    for x in (-5.2, -4.2, -3.2): g.tube([(x, .02, -1.55), (x, .72, -1.55), (x, .80, -1.47), (x, .80, -1.18), (x, .72, -1.10), (x, .02, -1.10)], .026, C(.72, .75, .80), 5)
    pole_sign(g, (6.55, .02, -.55)); return g


def ac(g, p, br=False):
    """空调外机，背靠 −x 墙；p = 墙面上的脚点（z 中心）"""
    x, y, z = p; c = C(.88, .88, .86); cube(g, x - .34, y + .06, z - .42, x - .03, y + .66, z + .42, c, "WSNT", lo=.86); g.face((x - .36, y + .10, z - .40), Z, .52, .52, -X, FLAT, C(.20, .21, .25)); disc(g, (x - .375, y + .36, z - .14), .22, C(.34, .36, .41), -X); disc(g, (x - .39, y + .36, z - .14), .06, C(.16, .17, .20), -X, 6)
    for k in range(4): g.beam((x - .395, y + .16 + .13 * k, z - .40), (x - .395, y + .16 + .13 * k, z + .12), .012, .012, FLAT, c)
    for k in range(3): g.face((x - .36, y + .14 + .07 * k, z + .18), Z, .18, .03, -X, FLAT, C(.60, .62, .65))
    pic(g, "sticker_ac", (x - .36, y + .44, z + .20), Z, -X, .14, .14)
    for s in (-.3, .3): cube(g, x - .34, y - (.04 if br else 0), z + s - .03, x, y + .06, z + s + .03, C(.36, .38, .43), "WSNB")
    g.tube([(x - .12, y + .5, z + .42), (x - .12, y + .5, z + .52), (x - .07, y + .62, z + .56), (x - .07, y + 1.0, z + .56), (x + .02, y + 1.05, z + .56)], .035, C(.90, .88, .82), 5)


def board(g, p, yaw):
    b = G(); h, w, t = 1.0, .58, .20; r = atlas.rect("menu_1")
    for s in (1, -1):
        n = V(0, .2, s); o = lambda x, y, k=0.0: V(x * s, y, s * (t * (1 - y / h) + .02 + k)); b.slab(o(-w / 2, 0), o(w / 2, 0), o(w / 2, h), o(-w / 2, h), FLAT, C(.50, .31, .20), C(.62, .40, .26), n=n)
        b.quads(o(-w / 2 + .05, .20, .02), o(w / 2 - .05, .20, .02), o(w / 2 - .05, h - .06, .02), o(-w / 2 + .05, h - .06, .02), n / np.linalg.norm(n), atlas.kind("menu_1"), (r[0], r[3]), (r[2], r[3]), (r[2], r[1]), (r[0], r[1]), C(1, 1, 1, .06))
    g.add(b, p, yaw)


def nobori(g, p, n="flag_sale"):
    x, y, z = p; g.bevel((x, y, z), (.40, .12, .40), 0, FLAT, C(.34, .36, .44), .03); g.tube([(x, y, z), (x, y + 2.75, z)], .018, C(.92, .92, .94), 4); g.tube([(x - .02, y + 2.70, z), (x + .62, y + 2.70, z)], .012, C(.92, .92, .94), 4)
    r = atlas.rect(n); yy = np.linspace(y + .86, y + 2.68, 5); wob = lambda a, t: .05 * np.sin(t * 2.3 + a * 5) * a / .6; uv = lambda a, j: (r[0] + (r[2] - r[0]) * a / .6, r[3] + (r[1] - r[3]) * j / 4)
    for a0, a1 in ((0, .3), (.3, .6)):
        for j in range(4):
            q = ((a0, j), (a1, j), (a1, j + 1), (a0, j + 1)); P = [V(x + .02 + a, yy[t], z + wob(a, yy[t])) for a, t in q]; U = [uv(*t) for t in q]; nn = np.cross(P[1] - P[0], P[3] - P[0]); nn /= np.linalg.norm(nn)
            for s in (1, -1): g.quads(*P, nn * s, atlas.kind(n), *U, C(1, 1, 1, .08))


def pole_sign(g, p):
    """5 米招牌立柱：蓝灯箱正反两面 + P 牌"""
    x, y, z = p; g.bevel((x, y, z), (.5, .22, .5), 0, FLAT, C(.70, .70, .72), .04); g.prism((x, y + .2, z), 8, .075, .075, 3.2, FLAT, C(.52, .54, .60), C(.72, .74, .79), cap=False); w, h = 1.36, 1.58; x0, y0 = x - w + .32, y + 3.36; cube(g, x0, y0, z - .13, x0 + w, y0 + h, z + .13, BL, "SNEWTB", lo=.9)
    for s in (1, -1):
        n, u = Z * s, X * s; o = V(x0 if s > 0 else x0 + w, y0, z + s * .165); f = lambda a, b, ww, hh, c, e=.2: g.face(o + u * a + UP * b + n * (.032 if b < .5 else 0), u, ww, hh, n, FLAT, E(c, e))
        pic(g, "fascia_konbini_side", o + UP * .62 + u * .05, u, n, w - .10, .62, .35); f(.05, 1.28, w - .1, .07, C(.97, .80, .84)); f(.05, 1.39, w - .1, .07, WH); g.face(o + UP * .05 + u * .05, u, w - .1, .50, n, FLAT, E(YE, .2)); pic(g, "rs_parking", o + UP * .09 + u * .12 + n * .032, u, n, .42, .42, .15)      # 字画离灯箱面、黄底都 3 厘米以上（SCN-11）
        f(.62, .41, .50, .06, BD); f(.62, .27, .56, .07, BD); f(.62, .14, .40, .06, BD)
    for yy in (1.2, 1.35): g.prism((x, y + yy, z), 8, .078, .078, .06, FLAT, YE, cap=False)


# ---------------------------------------------------------------- 室内
SHELF = ["shelf_cup", "shelf_snack", "shelf_choco", "shelf_bottle", "shelf_can", "shelf_daily", "shelf_bread", "shelf_candy"]
LV = [(.12, .30), (.46, .30), (.80, .29), (1.12, .25)]               # 中岛四层：板面离地、层高


def tags(g, o, u, n, xs):
    """板前沿插的红白价签"""
    for a in xs: g.face(o + u * a, u, .17, .07, n, FLAT, C(.97, .97, .94, .25)); g.face(o + u * a + UP * .05 + n * .004, u, .17, .022, n, FLAT, C(.86, .18, .18, .2))


def gondola(g, x, z0, z1, seed):
    """双面中岛：x = 中心线，z0 近门端（大）→ z1 里端；宽 .86 高 1.45（都离地面 FY 算）"""
    rng = np.random.default_rng(seed); L = z0 - z1; hw = .43; cor = .05; e = .36
    cube(g, x - hw + .032, FY, z1, x + hw - .032, FY + .10, z0, C(.20, .21, .26), "EW", e=.04); cube(g, x - cor, FY + .10, z1, x + cor, FY + 1.45, z0, C(.72, .74, .80), "SNT", e=.15, top=C(.94, .95, .97))
    for z in (z0 - .03, (z0 + z1) / 2, z1 + .03): g.box((x, FY + .1, z), (.13, 1.37, .05), 0, FLAT, C(.15, .15, .18, .03), C(.24, .24, .28, .05))
    for s in (1, -1):
        n = X * s; u = -Z * s; o = lambda a, y, t: V(x + s * t, FY + y, (z0 if s > 0 else z1) - s * a); pk = rng.permutation(8)
        g.face(o(0, .1, cor + .005), u, L, 1.33, n, FLAT, C(.50, .52, .58, .12), C(.74, .76, .80, .15))
        for k, (y, h) in enumerate(LV):
            d = hw if k < 2 else .37; g.slab(o(0, y + .02, cor), o(L, y + .02, cor), o(L, y + .02, d), o(0, y + .02, d), FLAT, E(SHW, e), n=UP); 
            g.slab(o(0, y - .04, cor), o(L, y - .04, cor), o(L, y - .04, d), o(0, y - .04, d), FLAT, C(.34, .35, .42, .05), n=-UP); m = 3; w = L / m; lip = .062
            for i in range(m): nm = SHELF[pk[(i + k * 3) % 8]]; pic(g, nm, o(w * i + .006, y + .02, d - .13), u, n, w - .012, h - .015, .42, sub=(0, 0, 1, .835)); pic(g, nm, o(w * i, y - .04, d), u, n, w, lip, .40, sub=(0, .845, 1, 1))
    endcap(g, x, z0, 1, seed); endcap(g, x, z1, -1, seed + 7)
    g.solid((x, FY, (z0 + z1) / 2), (.86, 1.45, L + .74))


def endcap(g, x, z, s, seed):
    """端架：四层立体货，正对着走道，是店里看得最多的面"""
    e = G(); w, d = .88, .36; cube(e, -w / 2 + .032, 0, 0, w / 2 - .032, .10, d - .032, C(.20, .21, .26), "SEW", e=.04); cube(e, -w / 2, .1, 0, w / 2, 1.50, .03, C(.88, .87, .86), "S", e=.28)
    for sx in (-1, 1): e.box((sx * (w / 2 - .02), .1, .02), (.05, 1.44, .06), 0, FLAT, C(.15, .15, .18, .03), C(.24, .24, .28, .05))
    for k, (y, h) in enumerate(LV):
        cube(e, -w / 2, y - .03, .02, w / 2, y + .02, d, SHW, "SEWTB", e=.36); [[bottles, boxes, cans, cups], [boxes, cans, boxes, cups], [cans, bottles, cups, boxes]][seed % 3][k](e, w - .08, y + .02, d - .03, h, seed + k * (2 if seed % 2 else 1)); tags(e, V(0, y - .045, d + .012), X, Z, (-.31, .12))
    e.box((0, 1.50, .06), (w, .22, .03), 0, FLAT, E(YE, .35), E(YE, .35)); e.face((-w / 2 + .03, 1.53, .085), X, w - .06, .16, Z, FLAT, C(.84, .20, .18, .25)); pic(e, "flag_new", (-.40, 1.515, .105), X, Z, .19, .19, .35, sub=(.04, .02, .96, .325)); pic(e, "fascia_konbini", (-.20, 1.565, .10), X, Z, .60, .058, .35, sub=(.145, .85, .355, .985)); e.face((-.20, 1.645, .10), X, .60, .02, Z, FLAT, E(YE, .3))
    g.add(e, (x, FY, z), 0 if s > 0 else np.pi)


# 立体货：正面直接取 mc_goods 货架条（1000×250）里画好的那一件，按它的轮廓贴到圆柱 / 盒子上。像素坐标见 tex_goods.py 的 a_shelf
GK = [np.array([-1, -.5, .5, 1.]), np.array([-1, -.62, 0, .62, 1.])]


def wrap(g, name, cx, px, p, h, e=.40, k=1):
    """半圆柱：px = [(半径像素, y 像素), …] 从下往上；cx = 中心 x 像素；p = 底面圆心（米），h = 总高（米）。只做朝前的半圈"""
    r = atlas.rect(name); kd = atlas.kind(name); sc = h / (px[0][1] - px[-1][1]); p = np.asarray(p, float); a = GK[k]; z = np.sqrt(np.clip(1 - a * a, 0, 1)); N = [V(a[i], .12, z[i]) / np.hypot(1, .12) for i in range(len(a))]; uv = lambda x, y: (r[0] + (r[2] - r[0]) * x / 1000, r[1] + (r[3] - r[1]) * y / 250); co = C(1, 1, 1, e)
    for (r0, y0), (r1, y1) in zip(px[:-1], px[1:]):
        f = lambda i, rr, y: p + V(a[i] * rr * sc, (px[0][1] - y) * sc, z[i] * rr * sc); m = len(a) - 1
        g.raw([np.array([f(i + d, rr, y) for i in range(m)]) for d, rr, y in ((0, r0, y0), (1, r0, y0), (1, r1, y1), (0, r1, y1))], [np.array([N[i + d] for i in range(m)]) for d in (0, 1, 1, 0)], [np.tile(co, (m, 1))] * 4, kd, [np.array([uv(cx + a[i + d] * rr * .97, y) for i in range(m)]) for d, rr, y in ((0, r0, y0), (1, r0, y0), (1, r1, y1), (0, r1, y1))])


def half_lid(g, p, r, c): q = [p + V(a, 0, z) * r for a, z in ((-1, 0), (-.5, .866), (.5, .866), (1, 0))]; g.slab(*q, FLAT, c, n=UP)


def cups(g, w, y, zf, h, v):
    cx = (65, 433, 681)[v % 3]; c = [C(.22, .44, .76, .4), C(.28, .66, .58, .4), C(.92, .62, .24, .4)][v % 3]; n = 4; hh = min(h * .68, w / n * .76)
    for i in range(n): x = -w / 2 + w * (i + .5) / n; r = 53.5 * hh / 80; wrap(g, "shelf_cup", cx + 123 * (i % 2), [(43, 193.5), (53.5, 113.5)], (x, y, zf - r), hh, k=1); half_lid(g, V(x, y + hh + .003, zf - r), r * 1.04, C(.96, .95, .95, .4)); half_lid(g, V(x, y + hh + .008, zf - r * .98), r * .8, c)


def cans(g, w, y, zf, h, v):
    x0 = (8, 256, 504, 752)[v % 4]; n = 7; hh = h * .74; r = 37 * hh / 142
    for i in range(n): x = -w / 2 + w * (i + .5) / n; wrap(g, "shelf_can", x0 + 40 + 82 * (i % 3), [(35, 205), (37, 64)], (x, y, zf - r), hh, k=0); half_lid(g, V(x, y + hh + .003, zf - r), r, C(.84, .86, .90, .4))


def bottles(g, w, y, zf, h, v):
    x0 = (10, 266, 522, 726)[v % 4]; n = 8; hh = h * .93; s_ = .826; r = 33 * s_ * hh / (204 * .92)
    for i in range(n): x = -w / 2 + w * (i + .5) / n; wrap(g, "shelf_bottle", x0 + 29.7 + 64 * (i % 3), [(33 * s_, 200), (33 * s_, 81), (29 * s_, 65), (12.5 * s_, 37), (13 * s_, 18)], (x, y, zf - r), hh, k=0)


def boxes(g, w, y, zf, h, v):
    """巧克力纸盒竖着排（v 选口味）；v=3 是方盒"""
    x0, n, ww, dx, y0, c = [(14, 7, 69.6, 74, 50, C(.18, .60, .80)), (318, 7, 69.6, 74, 50, C(.78, .17, .20)), (552, 7, 69.6, 74, 50, C(.24, .13, .09)), (782, 5, 92, 106, 101, C(.93, .38, .53))][v % 4]; hh = h * (.88 if v % 4 < 3 else .58); bw = w / n; m = (3 if v % 4 < 3 else 2); W_ = bw - .012
    for i in range(n): x = -w / 2 + bw * i + .006; d = .012 * ((i * 5) % 3); a = x0 + dx * (i % m); cube(g, x, y, zf - .10 - d, x + W_, y + hh, zf - d, c, "WET", e=.32, top=np.clip(dim(c, 1.35), 0, 1)); pic(g, "shelf_choco", (x, y, zf - d), X, Z, W_, hh, .40, sub=((a + 1) / 1000, (y0 + 1) / 250, (a + ww - 1) / 1000, 204 / 250))


def lightword(g, o, w, u=X, n=Z, e=.5):
    """灯箱上的字：图集横匾里截一段店名"""
    pic(g, "fascia_konbini", o, u, n, w, w * .113, e, sub=(.215, .12, .765, .74))


def cooler_wall(g, x0, k, zf=-11.0):
    w = .82; x1 = x0 + w * k; y = FY; cube(g, x0 - .06, y, -11.7, x1 + .06, y + 2.28, zf - .04, C(.80, .82, .86), "EWT", e=.12); cube(g, x0 - .06, y, zf - .1, x1 + .06, y + .20, zf, C(.24, .26, .33), "ST", e=.05)
    for i in range(6): g.face((x0 + .3 + i * 1.2, y + .05, zf + .012), X, .8, .08, Z, FLAT, C(.11, .12, .16))
    cube(g, x0 - .06, y + 1.90, zf - .04, x1 + .06, y + 2.28, zf + .10, C(.13, .32, .82), "SEWTB", e=.45); g.face((x0 - .06, y + 1.93, zf + .115), X, x1 - x0 + .12, .035, Z, FLAT, C(.97, .97, 1, .6)); g.face((x0 - .06, y + 2.21, zf + .115), X, x1 - x0 + .12, .02, Z, FLAT, C(.97, .76, .16, .4))
    cube(g, x0 - .05, y + .20, zf - .07, x0 + .05, y + 1.90, zf + .02, C(.30, .32, .38), "SEW", e=.08)
    for i in range(k):
        a = x0 + w * i; pic(g, "cooler_%d" % (i % 4), (a + .04, y + .22, zf - .07), X, Z, w - .08, 1.66, .55)
        cube(g, a + w - .05, y + .20, zf - .07, a + w + .05, y + 1.90, zf + .02, C(.30, .32, .38), "SEW", e=.08); cube(g, a + .075, y + .78, zf - .02, a + .105, y + 1.34, zf + .05, C(.78, .80, .85), "SEW", e=.1)
    for i in range(3): lightword(g, (x0 + .5 + i * 2.45, y + 1.99, zf + .12), 1.5)
    for i in range(2): [g.face((x0 + 2.15 + i * 2.45, y + 2.02 + j * .06, zf + .12), X, .66, .028, Z, FLAT, C(.97, .80, .86, .5) if j % 2 else C(.97, .97, 1, .5)) for j in range(3)]
    g.solid(((x0 + x1) / 2, FY, -11.35), (x1 - x0 + .1, 2.28, .75))


def open_case(g, x0, x1, zf=-10.9):
    """开放冷柜：饭团便当，三层斜板"""
    y = FY; w = x1 - x0; cube(g, x0, y, zf - .15, x1, y + .52, zf, C(.90, .91, .93), "SEWT", e=.15); g.face((x0, y + .34, zf + .012), X, w, .06, Z, FLAT, C(.13, .30, .78, .2)); g.face((x0, y + .26, zf + .012), X, w, .03, Z, FLAT, C(.95, .50, .16, .2)); g.face((x0 + .1, y + .05, zf + .012), X, w - .2, .10, Z, FLAT, C(.16, .18, .23))
    for s, xx in ((1, x0), (-1, x1)):
        cube(g, min(xx, xx + s * .05), y + .52, -11.7, max(xx, xx + s * .05), y + 2.28, -11.12, C(.90, .91, .93), "SEW", e=.18)
        for t, m in ((.05, s), (0, -s)): a = xx + s * t; g.slab((a, y + .52, -11.12), (a, y + .52, zf), (a, y + .72, zf), (a, y + 1.5, -11.12), FLAT, C(.83, .87, .92, .2), n=X * m)
    cube(g, x0, y + 1.98, -11.7, x1, y + 2.28, -11.05, C(.95, .50, .16), "SB", e=.4); hz(g, x0 + .1, -11.3, x1 - .1, -11.15, y + 1.97, C(1, .97, .90, .95), -UP); g.face((x0 + .05, y + 2.04, -11.04), X, w - .1, .02, Z, FLAT, E(WH, .5)); lightword(g, (x0 + w / 2 - .7, y + 2.075, -11.03), 1.4)
    g.face((x0 + .05, y + .5, -11.62), X, w - .1, 1.48, Z, FLAT, C(.82, .88, .93, .35), C(.94, .96, .98, .5)); o = lambda x, yy, z: V(x, y + yy, z); n = V(0, .5, 1) / np.hypot(.5, 1)
    for k, (yy, z, t) in enumerate(((.60, -10.98, .34), (1.04, -11.22, .30), (1.46, -11.30, .28))):       # 斜板上的货 + 板前沿价签条
        a, b = ((.53, .90), (.10, .46), (.10, .46))[k]; r = crop("onigiri", (0, 0, .03)[k], a, (1, 1, .97)[k], b); g.quads(o(x0 + .06, yy, z), o(x1 - .06, yy, z), o(x1 - .06, yy + t, z - .20), o(x0 + .06, yy + t, z - .20), n, atlas.kind("onigiri"), (r[0], r[3]), (r[2], r[3]), (r[2], r[1]), (r[0], r[1]), C(1, 1, 1, .42))
        cube(g, x0 + .05, yy + y - .08, z - .02, x1 - .05, yy + y, z + .03, WH, "STB", e=.35); pic(g, "onigiri", (x0 + .05, y + yy - .085, z + .045), X, Z, w - .10, .09, .38, sub=(0, .91 if k == 0 else .47, 1, .99 if k == 0 else .545))
    g.solid(((x0 + x1) / 2, FY, -11.3), (w, 2.28, .8))


def counter(g):
    """L 形收银台：x 4.1~4.8、z −5.0~−9.6，前端拐到右墙；热食柜、两台收银机、背后柜"""
    y = FY; body = C(.97, .93, .87); x0, x1, z0, z1 = 4.1, 4.8, -5.0, -9.6; top = C(.86, .72, .54, .15); t = y + .99
    cube(g, x0 + .06, y, z1, x1, y + .92, z0 - .06, body, "WN", e=.42); cube(g, x0 + .06, y, z0 - .70, 6.2, y + .92, z0 - .06, body, "SE", e=.42)
    for o, u, n, w in ((V(x0 + .028, y, z1), Z, -X, z0 - z1 - .06), (V(x0 + .06, y, z0 - .028), X, Z, 6.2 - x0 - .06)):
        g.face(o, u, w, .12, n, FLAT, C(.20, .21, .27)); g.face(o + UP * .60, u, w, .14, n, FLAT, C(.10, .26, .76, .2)); g.face(o + UP * .54, u, w, .035, n, FLAT, C(.95, .50, .16, .2)); g.face(o + UP * .49, u, w, .02, n, FLAT, C(.10, .26, .76, .2))
        for i in range(1, int(w / .92) + 1): g.face(o + u * (.92 * i) + UP * .12 + n * .005, u, .015, .37, n, FLAT, C(.50, .48, .48))
    cube(g, x0, y + .92, z1, x1 + .02, t, z0, top, "SWNE", e=.16, top=C(.93, .82, .66)); cube(g, x1 + .02, y + .92, z0 - .74, 6.25, t, z0, top, "SNE", e=.16); hz(g, x0, z1, x1 + .02, z0, t, C(.96, .83, .64, .32)); hz(g, x1 + .02, z0 - .74, 6.25, z0, t, C(.96, .83, .64, .32))
    # 热食柜：玻璃罩里橙光
    hx0, hx1, hz1, hz0 = 4.16, 4.72, -6.45, -5.65; cube(g, hx0, t, hz1, hx1, t + .08, hz0, C(.28, .25, .26), "WSNE"); cube(g, hx0, t + .56, hz1, hx1, t + .66, hz0, C(.90, .30, .16), "WSNET", e=.3)
    pic(g, "hotcase", (hx0 + .05, t + .08, hz1 + .02), Z, -X, .76, .48, .6); pic(g, "hotcase", (hx0 + .05, t + .08, hz0 - .05), X, Z, .48, .48, .6, sub=(0, 0, .8, 1)); g.face((hx1 - .02, t + .08, hz0), -Z, .8, .48, X, FLAT, C(.55, .50, .48, .2))
    for a in (hx0, hx1 - .03):
        for b in (hz0 - .03, hz1): cube(g, a, t + .08, b, a + .03, t + .56, b + .03, C(.70, .68, .66), "SWEN")
    # 收银机 ×2（两面屏）、读卡器、小货架
    for z in (-7.25, -8.75):
        cube(g, 4.30, t, z - .22, 4.66, t + .10, z + .22, C(.26, .27, .32), "WSNET", e=.05); cube(g, 4.45, t + .10, z - .03, 4.50, t + .22, z + .03, C(.18, .18, .22), "WSNE")
        for s in (-1, 1):
            xx = 4.475 + s * .045; n = V(s, .25, 0); P = [V(xx, t + .20, z - .21), V(xx, t + .20, z + .21), V(xx - s * .06, t + .50, z + .21), V(xx - s * .06, t + .50, z - .21)]; g.slab(*P, FLAT, C(.15, .15, .19, .1), n=n); m = sum(P) / 4 + X * s * .012; g.slab(*[m + (p - m + X * s * .012) * .88 for p in P], FLAT, C(.30, .62, .95, .6), C(.62, .86, 1, .7), n=n)
        cube(g, 4.16, t, z + .34, 4.30, t + .07, z + .52, C(.20, .22, .28), "WSNET", e=.05, top=C(.20, .60, .42)); cube(g, 4.14, t, z - .62, 4.34, t + .20, z - .34, C(.84, .22, .20), "WSNE", e=.2); pic(g, "shelf_choco", (4.13, t + .02, z - .61), Z, -X, .26, .17, .4, sub=(.783, .42, .98, .81)); hz(g, 4.14, z - .62, 4.34, z - .34, t + .16, C(.97, .80, .34, .3))
    # 背后：矮柜 + 烟架 / 微波炉墙 + 顶灯箱菜单
    cube(g, 6.2, y, -9.9, 6.7, y + .92, -5.1, C(.82, .80, .78), "WN", e=.14); cube(g, 6.16, y + .92, -9.9, 6.7, y + .97, -5.1, top, "WNT", e=.16)
    for i in range(5): g.face((6.168, y + .10, -9.85 + i * .95), Z, .91, .76, -X, FLAT, C(.80, .77, .74, .28), C(.95, .92, .87, .34))
    for i in range(2):
        a = -9.86 + i * 2.38; pic(g, "register", (6.64, y + 1.02, a), Z, -X, 2.34, 1.46, .34); cube(g, 6.46, y + 2.48, a, 6.7, y + 2.92, a + 2.34, C(.16, .16, .20), "WSNB")
        for j in range(4): pic(g, "menu_%d" % ((i * 2 + j) % 4), (6.428, y + 2.51, a + .04 + j * .57), Z, -X, .55, .38, .55, sub=(0, .05, 1, .55))
    g.solid((4.45, FY, -7.3), (.7, 1.3, 4.6)); g.solid((5.6, FY, -5.35), (1.8, 1.3, .7)); g.solid((6.45, FY, -7.5), (.5, 1.3, 4.8))


def coffee(g):
    """右前角：咖啡机台（靠正面内墙）+ 冰柜 + 黄顶小冷柜（靠右墙）"""
    y = FY; t = y + .95; cube(g, 5.40, y, -2.95, 6.65, y + .90, -2.32, C(.50, .33, .24), "NW", e=.10); cube(g, 5.36, y + .90, -3.0, 6.68, t, -2.32, C(.90, .88, .84), "NWT", e=.15)
    for i in range(2):
        x = 5.52 + i * .48; cube(g, x, t, -2.78, x + .40, t + .66, -2.36, C(.20, .20, .23), "NWET", e=.04); g.face((x + .36, t + .40, -2.795), -X, .32, .20, -Z, FLAT, C(.94, .60, .30, .4), C(.98, .84, .60, .5)); g.face((x + .33, t + .06, -2.79), -X, .26, .26, -Z, FLAT, C(.07, .07, .09)); g.prism((x + .20, t + .06, -2.84), 7, .035, .045, .11, FLAT, WH, cap=True); cube(g, x + .04, t, -2.90, x + .36, t + .05, -2.78, C(.55, .57, .62), "NWET", e=.05)
    cube(g, 6.46, t, -2.85, 6.62, t + .40, -2.55, C(.93, .90, .84), "NW", e=.15); pic(g, "menu_2", (6.56, 1.95, -2.335), -X, -Z, .50, .66, .35); pic(g, "poster_2", (5.98, 1.95, -2.335), -X, -Z, .50, .66, .3)
    z0, z1, x0, x1, k = -3.15, -4.75, 5.92, 6.66, .07; cube(g, x0, y + .06, z1, x1, y + .80, z0, C(.94, .95, .96), "WSN", e=.16); cube(g, x0 + .04, y, z1 + .04, 6.6, y + .06, z0 - .04, C(.14, .14, .17), "WSN"); g.face((x0 - .012, y + .56, z1), Z, 1.6, .07, -X, FLAT, C(.16, .32, .78, .2)); g.face((x0 - .012, y + .50, z1), Z, 1.6, .03, -X, FLAT, C(.86, .22, .24, .2)); g.face((x0 - .016, y + .20, z0 - .42), Z, .30, .20, -X, FLAT, C(.86, .22, .24, .2))
    for a, b, c, d in ((x0, z1, x0 + k, z0), (x1 - k, z1, x1, z0), (x0 + k, z1, x1 - k, z1 + k), (x0 + k, z0 - k, x1 - k, z0)): cube(g, a, y + .80, b, c, y + .88, d, C(.22, .23, .28), "SNEWT", e=.05)
    r = atlas.rect("icebox"); g.quads(V(x0 + k, y + .78, z1 + k), V(x0 + k, y + .78, z0 - k), V(x1 - k, y + .78, z0 - k), V(x1 - k, y + .78, z1 + k), UP, atlas.kind("icebox"), (r[0], r[3]), (r[2], r[3]), (r[2], r[1]), (r[0], r[1]), C(1, 1, 1, .35)); g.beam((x0 + k, y + .87, (z0 + z1) / 2), (x1 - k, y + .87, (z0 + z1) / 2), .06, .03, FLAT, C(.30, .31, .37))
    cube(g, 6.28, y + 1.22, z1, 6.68, y + 1.27, z0, C(.86, .74, .62), "WSNTB", e=.15)
    for i, c in enumerate((C(.95, .56, .14), C(.16, .30, .78))):
        a = z1 + .06 + i * .76; cube(g, 6.335, y + 1.27, a, 6.68, y + 2.36, a + .72, c, "WSNT", e=.18); pic(g, "cooler_%d" % (1 + i * 2), (6.30, y + 1.32, a + .06), Z, -X, .60, .78, .6, sub=(.05, .278, .95, .772)); g.face((6.30, y + 2.12, a + .05), Z, .62, .20, -X, FLAT, C(.98, .78, .16, .45) if i == 0 else C(.95, .96, 1, .45)); lightword(g, (6.268, y + 2.16, a + .08), .56, Z, -X)
    g.solid((6.0, FY, -2.65), (1.4, 1.3, .7)); g.solid((6.3, FY, -3.95), (.8, 1.3, 1.7))


def magazines(g, x0, x1):
    """靠窗杂志架：朝店里（−z）两层斜板，背面素板给街上看"""
    y = FY; m = 2; ww = (x1 - x0) / m; cube(g, x0, y, -2.42, x1, y + 1.14, -2.36, C(.86, .86, .86), "SEWT", e=.14); cube(g, x0, y, -2.80, x1, y + .12, -2.42, C(.24, .25, .31), "N"); n = V(0, .4, -1) / np.hypot(.4, 1); nm = "magazine"
    for h0, c in ((.30, C(.12, .30, .78, .1)), (.44, C(.95, .52, .16, .1)), (.53, C(.12, .30, .78, .1))): g.face((x0, y + h0, -2.345), X, x1 - x0, .10 if h0 == .30 else .045, Z, FLAT, c)
    for k, (yy, z0) in enumerate(((.16, -2.80), (.48, -2.68), (.80, -2.56))):
        h = .325; z1 = z0 + .13
        for i in range(m):
            a = x1 - ww * i; j = (2 - k + i) % 3; r = crop(nm, 0, (34 + 122 * j) / 400, 1, (34 + 122 * j + 102) / 400); q = crop(nm, 0, (34 + 122 * j + 104) / 400, 1, (34 + 122 * j + 122) / 400); g.quads(V(a, y + yy, z0), V(a - ww, y + yy, z0), V(a - ww, y + yy + h - .04, z1), V(a, y + yy + h - .04, z1), n, atlas.kind(nm), (r[0], r[3]), (r[2], r[3]), (r[2], r[1]), (r[0], r[1]), C(1, 1, 1, .36)); g.atlas((a, y + yy - .045, z0 - .015), -X, -Z, ww, .05, atlas.kind(nm), q, C(1, 1, 1, .34))
    for xx, s in ((x0, -1), (x1, 1)): g.slab((xx, y, -2.80), (xx, y, -2.42), (xx, y + 1.14, -2.42), (xx, y + .30, -2.84), FLAT, C(.86, .87, .90, .15), n=X * s)
    g.solid(((x0 + x1) / 2, FY, -2.62), (x1 - x0, 1.3, .5))


def build_inner():
    g = G(); y = FY
    for i, x in enumerate((-4.065, -1.2, 1.665)): gondola(g, x, -5.30, -8.60, 3 + i)
    cooler_wall(g, -5.6, 9); open_case(g, 1.92, 4.02); counter(g); coffee(g); magazines(g, -6.3, -3.1)
    # ATM（左后角）、员工门、墙上海报、空调风口
    cube(g, -6.62, y, -11.7, -5.76, y + 1.55, -11.05, C(.90, .91, .93), "SEWT", e=.14); g.face((-6.62, y + 1.28, -11.018), X, .86, .20, Z, FLAT, C(.95, .50, .16, .4)); g.face((-6.50, y + .86, -11.018), X, .62, .34, Z, FLAT, C(.14, .16, .22)); g.face((-6.46, y + .90, -10.985), X, .40, .26, Z, FLAT, C(.26, .58, .92, .6), C(.60, .84, 1, .7)); cube(g, -6.52, y + .70, -11.05, -5.86, y + .76, -10.92, C(.40, .42, .48), "SEWT"); g.solid((-6.2, FY, -11.35), (.9, 1.55, .75))
    g.strip((4.95, y, -11.7), X, Z, .98, 2.12, .05, C(.50, .52, .58, .1)); g.face((5.0, y + .02, -11.618), X, .88, 2.04, Z, FLAT, C(.62, .70, .80, .18), C(.72, .79, .88, .22)); g.face((5.2, y + 1.45, -11.585), X, .30, .36, Z, FLAT, C(.18, .24, .36)); g.face((5.3, y + 1.12, -11.585), X, .48, .16, Z, FLAT, C(.95, .78, .20, .25))
    for i, x in enumerate((-5.3, -4.2, -2.4, -1.3, .5, 2.2, 3.1)): pic(g, "poster_%d" % ((i * 5 + 1) % 12), (x, 2.46, -11.66), X, Z, .43, .57, .30)
    for i, (z, w, yy) in enumerate(((-7.6, .80, 1.30), (-8.7, .80, 1.30), (-9.8, .62, 1.50))): pic(g, "poster_%d" % (3 + i * 4), (-6.66, yy, z), -Z, X, w, w * 4 / 3, .28)
    for o, u, n, w in (((-1.1, 2.52, -11.655), X, Z, 1.3), ((6.655, 2.62, -4.65), Z, -X, 1.35)):
        o = np.asarray(o, float); g.face(o, u, w, .34, n, FLAT, C(.10, .10, .12))
        for k in range(4): g.face(o + UP * (.05 + .07 * k) + n * .015, u, w, .022, n, FLAT, C(.34, .35, .39))
    # 吊轨 + 吊旗
    for z, xs in ((-3.75, (-5.4, -2.7, 0, 1.65)), (-9.75, (-4.065, -1.2, 1.665))):
        g.beam((-6.7, 3.30, z), (6.7, 3.30, z), .04, .05, FLAT, C(.24, .24, .28))
        for i, x in enumerate(xs):
            n = ("flag_sale", "flag_new")[i % 2]; pic(g, n, (x - .15, 2.38, z + .006), X, Z, .30, .90, .25); pic(g, n, (x + .15, 2.38, z - .006), -X, -Z, .30, .90, .25)
    # 购物篮一摞、室内脚垫
    for i in range(5): cube(g, 1.12 + .01 * (i % 2), y + .10 * i, -3.02, 1.56, y + .10 * i + .085, -2.50, C(.84, .22, .20), "SNEW", lo=.62, e=.1)
    hz(g, 1.14, -3.0, 1.54, -2.52, y + .46, C(.42, .10, .12)); cube(g, 1.08, y + .46, -3.06, 1.60, y + .52, -2.46, C(.90, .26, .22), "SNEW", e=.12); g.tube([(1.12, y + .52, -2.76), (1.14, y + .72, -2.76), (1.54, y + .72, -2.76), (1.58, y + .52, -2.76)], .012, C(.16, .16, .2), 4)
    [hz(g, *r, y + .035, C(.20, .23, .34, .04)) for r in ((2.1, -3.5, 4.1, -3.4), (2.1, -2.5, 4.1, -2.4), (2.1, -3.4, 2.2, -2.5), (4.0, -3.4, 4.1, -2.5))]; hz(g, 2.2, -3.4, 4.0, -2.5, y + .035, C(.28, .32, .46, .04))      # SCN-11：外圈和里块拼在同一高度
    return g


# ---------------------------------------------------------------- 屋顶 + 天花 + 灯（进店时整个隐藏）
def build_roof():
    g = G(); y = CY; q = lambda x0, z0, x1, z1, yy, c: hz(g, x0, z0, x1, z1, yy, c, -UP)
    q(-6.95, -11.95, 6.95, -2.05, y, C(.97, .91, .80, .44))
    for x in (-2.7, .2, 3.1): q(x - .012, -11.7, x + .012, -2.3, y - .015, C(.60, .56, .52, .1))                                 # 板缝
    for z in (-4.65, -7.0, -9.35): q(-6.7, z - .012, 6.7, z + .012, y - .015, C(.60, .56, .52, .1))
    def bar(x0, z0, x1, z1): q(x0 - .04, z0 - .04, x1 + .04, z1 + .04, y - .032, C(.64, .62, .60, .15)); q(x0, z0, x1, z1, y - .064, C(1, .985, .94, .97))
    for x in (-5.4, -2.7, .2, 3.1): bar(x - .07, -10.0, x + .07, -3.6)                                                            # 过道正上方的长灯带
    bar(-5.33, -3.74, 3.03, -3.60); bar(-5.33, -10.0, 3.03, -9.86); bar(5.2, -9.4, 5.6, -5.4)
    for x in (-4.1, -1.2):
        q(x - .45, -7.45, x + .45, -6.55, y - .032, C(.93, .92, .90, .28)); q(x - .30, -7.30, x + .30, -6.70, y - .064, C(.44, .45, .48, .05))
        for a, b, w, h in ((-.3, 0, .6, .05), (-.3, .71, .6, .05), (-.38, .08, .05, .6), (.33, .08, .05, .6)): q(x + a, -7.38 + b, x + a + w, -7.38 + b + h, y - .064, C(.12, .12, .14))
    for x, z in ((1.65, -5.0), (1.65, -8.8), (-5.9, -5.0)): q(x - .06, z - .06, x + .06, z + .06, y - .05, C(.95, .95, .95, .3)); q(x - .03, z - .03, x + .03, z + .03, y - .06, C(.16, .16, .18))
    R = 4.12; hz(g, -7.0, -11.75, 6.75, -1.8, R, C(.60, .62, .66), layer=ROOFTAR)                                                  # 屋面
    for x in (-3.5, 0, 3.5): cube(g, x - .05, R, -11.7, x + .05, R + .03, -1.85, C(.50, .52, .57), "EWT")
    for x, z in ((-4.6, -8.8), (-2.7, -8.8), (-.8, -8.8)):
        for s in (-.55, .55): cube(g, x + s - .06, R, z - .5, x + s + .06, R + .14, z + .5, C(.46, .47, .52), "SNEW")
        cube(g, x - .75, R + .14, z - .42, x + .75, R + 1.16, z + .42, C(.80, .81, .80), "SNEWT")
        for k in (0, 1): g.face((x - .66 + k * .70, R + .30, z + .452), X, .62, .70, Z, FLAT, C(.26, .28, .33))
        for k in (-.36, .36): g.prism((x + k, R + 1.16, z), 8, .27, .27, .07, FLAT, C(.56, .58, .62), C(.30, .32, .36), cap=True)
    g.tube([(-5.2, R + .5, -9.3), (-5.2, R + .25, -9.8), (.2, R + .25, -9.8), (1.6, R + .25, -9.8), (1.6, R + .02, -9.8)], .09, C(.72, .74, .78), 5)
    cube(g, 3.2, R, -9.2, 4.4, R + .45, -8.2, C(.66, .68, .72), "SNEWT"); cube(g, 4.9, R, -5.6, 5.7, R + .9, -4.8, C(.74, .75, .77), "SNEWT"); g.face((4.98, R + .15, -4.768), X, .64, .6, Z, SHUTTER, C(.50, .52, .58)); cube(g, 4.8, R + .9, -5.7, 5.8, R + .97, -4.7, C(.52, .54, .60), "SNEWTB")
    g.solid((0, CY, -7), (14, R - CY, 10)); g.solid((-2.7, R, -8.8), (5.4, 1.2, .9)); return g


def build(*_a, **_k): return {"main": build_main(), "det": build_det(), "inner": build_inner(), "roof": build_roof()}


CAMS = [("out1", (-2.5, 1.7, 9.0), (.6, 2.1, -2), 50), ("out2", (-12.5, 1.7, 4.6), (-3.0, 2.0, -5.0), 52), ("in1", (3.1, 1.72, -2.5), (1.0, 1.15, -8.5), 62), ("in2", (3.75, 1.72, -9.3), (.6, 1.05, -2.6), 62), ("in3", (.75, 1.72, -3.2), (-6.2, 1.2, -4.6), 58), ("far", (-9, 1.7, 15), (0, 2.0, -4), 45), ("bird", (-13, 11, 13), (0, 1.5, -6), 45)]
if __name__ == "__main__":
    import sys
    from lab import shoot
    b = build(); print({k: tris(v) for k, v in b.items()}); want = [a for a in sys.argv[1:] if a != "gl"]
    if "none" not in want: shoot("konb_shop", b, [(k, 0, 0, 0, 0, 1) for k in b], [c for c in CAMS if not want or c[0] in want], gl="gl" in sys.argv, ruler=False)
