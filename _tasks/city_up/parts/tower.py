"""CU-01 · 海湾之塔（海湾新城地标塔，避雷针尖约 328 米）。build(seed) -> {"size", "static", "detail", "anim", "lamps"}（接口见 _tasks/city_up/PARTS.md）。
   原点 = 120×120 广场中心、地面 y = 0，正面（入口、喷泉、主台阶）朝 +z。
   塔：六边形台座（高 1.6）上 12 根扭转的格构柱（往上收腰，48° 扭转），中间一根随轮廓收细的芯筒；约 200 米、280 米两个观景台（圆盘 + 玻璃带 + 发光环），
   顶上桅杆 + 避雷针 + 红色航空灯；塔身青 / 洋红双螺旋灯带。顶上一圈慢转的灯环走 anim（spin）。
   直接跑：python _tasks/city_up/parts/tower.py [count | shots | night | gl | near | all]   （样板间前缀 cu_tower）"""
import os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.abspath(HERE + "/../../city_machi"))
from kit import *

TAU = 2 * np.pi
Y0 = 1.6                                   # 台座顶面
A_POD = 30.0                               # 台座六边形边心距
LV_LO = [0, 10, 22, 36, 52, 70, 90, 110, 130, 150, 170, 188]
LV_HI = [210, 226, 242, 258, 272]
RP = [(0, 25.5), (12, 22.4), (30, 18.4), (55, 14.0), (90, 9.9), (120, 7.7), (142, 7.0), (160, 7.5), (176, 9.2), (188, 11.4), (196, 12.4), (210, 8.4), (236, 6.9), (262, 6.9), (272, 7.4), (284, 5.6)]
D1 = 196.0; D2 = 276.0; MAST0 = 284.5; TIP = 326.0; RING_Y = 300.5      # TIP = 避雷针尖（离台座顶）
TW = np.radians(48) / 284

WHT_T = C(.90, .92, .95, .05); WHT_L = C(.80, .83, .88, .04); CORE = C(.82, .84, .87); GLASS = C(.12, .19, .27, .40); GLASS_LIT = C(.62, .54, .44, .70)
LINE = C(.95, .97, 1.0, .9); CYAN = C(.28, .92, 1.0, .9); MAGENTA = C(1.0, .30, .78, .9); RED = C(1.0, .10, .08, 1.0); RINGL = C(.86, .95, 1.0, .55); METAL = C(.40, .43, .48); DARKM = C(.20, .22, .26)
GRANITE = C(.60, .60, .63); GRANITE_D = C(.42, .43, .47); PAVE_C = C(.82, .80, .78); WATER = C(.58, .86, .88, .10); STONE_W = C(.74, .73, .72)
LEAF_P = (C(.13, .30, .15), C(.48, .70, .28)); FLOWERS = [(C(.80, .22, .45), C(1.0, .58, .74)), (C(.85, .60, .08), C(1.0, .86, .32)), (C(.50, .36, .82), C(.80, .72, 1.0)), (C(.86, .84, .88), C(1.0, 1.0, 1.0))]


def R(y): return float(np.interp(y, [p[0] for p in RP], [p[1] for p in RP]))
def ang(i, y): return np.radians(15 + 30 * i) + TW * y
def colp(i, y, dr=0.0): a = ang(i, y); r = R(y) + dr; return V(r * np.cos(a), Y0 + y, r * np.sin(a))
def ring_dirs(k, rot=0.0): a = np.arange(k + 1) * TAU / k + rot; return np.stack([np.cos(a), 0 * a, np.sin(a)], 1)
def lerpc(a, b, t): return np.asarray(a, float) * (1 - t) + np.asarray(b, float) * t


def _ring(g, c, r0, r1, y0, y1, k, col, ct=None, rot=0.0, outer=True, inner=True, top=True, bot=False, layer=FLAT):
    """空心环（池沿、栏座、檐口）：外壁、内壁、顶面"""
    c = np.asarray(c, float); e = ring_dirs(k, rot); ct = np.clip(dim(col, 1.08), 0, 1) if ct is None else ct
    for i in range(k):
        e0, e1 = e[i], e[i + 1]; m = e0 + e1; m /= np.linalg.norm(m)
        if outer: g.slab(c + e0 * r1 + UP * y0, c + e1 * r1 + UP * y0, c + e1 * r1 + UP * y1, c + e0 * r1 + UP * y1, layer, dim(col, .82), col, n=m)
        if inner and r0 > .01: g.slab(c + e0 * r0 + UP * y0, c + e1 * r0 + UP * y0, c + e1 * r0 + UP * y1, c + e0 * r0 + UP * y1, layer, dim(col, .7), dim(col, .9), n=-m)
        if top: g.slab(c + e0 * r0 + UP * y1, c + e1 * r0 + UP * y1, c + e1 * r1 + UP * y1, c + e0 * r1 + UP * y1, layer, ct, n=UP)
        if bot: g.slab(c + e0 * r0 + UP * y0, c + e1 * r0 + UP * y0, c + e1 * r1 + UP * y0, c + e0 * r1 + UP * y0, layer, dim(col, .6), n=-UP)


def _disc(g, c, r, k, col, n=UP, layer=FLAT, rot=0.0):
    c = np.asarray(c, float); e = ring_dirs(k, rot)
    for i in range(0, k, 2): g.slab(c, c + e[i] * r, c + e[i + 1] * r, c + e[(i + 2) % k] * r, layer, col, n=n)


def _hexsolid(g, c, apo, y0, h, rot=0.0):
    """正六边形（边心距 apo）= 三个转 60° 的长方体"""
    s = 2 * apo / np.sqrt(3)
    for k in range(3): g.solid((c[0], y0, c[2]), (s, h, 2 * apo), rot + k * np.pi / 3)


# ================================================================ 塔身（static）
def _lattice(g):
    """12 根扭转格构柱 + 环梁 + X 斜撑；上段（两台之间）单向斜撑、更细"""
    n = 12
    for sec, lv, cw, rw, dw, cross in ((0, LV_LO, (1.9, 1.15), .85, .55, True), (1, LV_HI, (.95, .80), .62, .45, False)):
        m = len(lv)
        for k in range(m - 1):
            y0, y1 = lv[k], lv[k + 1]; t0 = k / (m - 1); w = cw[0] + (cw[1] - cw[0]) * t0
            c0 = lerpc(WHT_L, WHT_T, min(1, y0 / 120)); c1 = lerpc(WHT_L, WHT_T, min(1, y1 / 120))
            for i in range(n):
                g.beam(colp(i, y0), colp(i, y1), w, w, FLAT, c0, c1)
                j = (i + 1) % n
                if sec == 0 and k == 0 and i in (2, 8):         # 正门（+z）和背面那一跨底层不打 X 撑：留出门洞和雨棚，改成门式框（见下）
                    continue
                if cross:
                    g.beam(colp(i, y0, -.3), colp(j, y1, -.3), dw, dw, FLAT, dim(c0, .94), dim(c1, .94)); g.beam(colp(j, y0, -.3), colp(i, y1, -.3), dw, dw, FLAT, dim(c0, .94), dim(c1, .94))
                else:
                    g.beam(colp(i, y0, -.2), colp(j, y1, -.2), dw, dw, FLAT, dim(c0, .94), dim(c1, .94))
        for k in range(m):
            y = lv[k]
            if sec == 0 and k == 0: continue
            c = lerpc(WHT_L, WHT_T, min(1, y / 120))
            for i in range(n): g.beam(colp(i, y, .1), colp((i + 1) % n, y, .1), rw, rw * 1.2, FLAT, c, c)
            # 每隔一层环梁外侧贴一道冷白灯线（夜里塔身是一圈圈亮环，白天就是白色压条）
            if k % 2 == 0 and y < 272:
                for i in range(n):
                    a, b = colp(i, y, .1 + rw * .62), colp((i + 1) % n, y, .1 + rw * .62); m = (a + b) * V(1, 0, 1); m /= np.linalg.norm(m)
                    g.slab(a - UP * rw * .18, b - UP * rw * .18, b + UP * rw * .18, a + UP * rw * .18, FLAT, RINGL, n=m)
    # 正门 / 背门门式框：两柱之间 9 米高处一道加厚门楣（下沿一条青灯）
    for i in (2, 8):
        a, b = colp(i, 9.2, -.2), colp(i + 1, 9.2, -.2); m = (a + b) * V(1, 0, 1); m /= np.linalg.norm(m)
        g.beam(a, b, 1.3, 1.6, FLAT, WHT_L, WHT_L)
        g.slab(a + m * .7 - UP * .5, b + m * .7 - UP * .5, b + m * .7 - UP * .2, a + m * .7 - UP * .2, FLAT, CYAN, n=m)
    # 柱脚：混凝土墩 + 钢靴
    for i in range(n):
        p = colp(i, 0); a = ang(i, 0); g.bevel(p - UP * .02, (3.0, 1.1, 3.0), -a, CONCRETE, C(.78, .78, .79), .06); g.box(p + UP * 1.08, (2.3, .5, 2.3), -a, FLAT, METAL, dim(METAL, 1.2))


def _core(g):
    """芯筒：随塔身轮廓收细（远处的实心剪影靠它）；四条竖向窗缝灯"""
    ys = [8, 22, 36, 52, 70, 90, 110, 130, 150, 170, 186, 212, 228, 244, 260, 272]
    rc = lambda y: max(4.4, .47 * R(y))
    for y0, y1 in zip(ys[:-1], ys[1:]):
        t = y0 / 272; g.prism(V(0, Y0 + y0, 0), 16, rc(y0), rc(y1), y1 - y0, FLAT, dim(CORE, .92 + .06 * t), dim(CORE, .94 + .06 * t), cap=False, rot=TAU / 32)
    # 芯筒分段的深色腰线（每段接缝处一圈，大圆柱不再是一整块平面）
    for y in ys[1:-1]:
        if y == 186: continue
        _ring(g, (0, 0, 0), 0, rc(y) + .12, Y0 + y - .35, Y0 + y + .35, 16, C(.52, .55, .62), inner=False, top=False, rot=TAU / 32)
    # 竖向窗缝：四面各一条暖白发光细缝（夜里塔芯有一道亮线）
    for q in range(4):
        a = q * TAU / 4 + TAU / 8
        for y0, y1 in zip(ys[:-1], ys[1:]):
            if y0 == 186: continue
            d0 = V(np.cos(a), 0, np.sin(a)); u0 = V(-np.sin(a), 0, np.cos(a)); r0, r1 = rc(y0) * .995 + .06, rc(y1) * .995 + .06; w = .35
            g.slab(d0 * r0 - u0 * w + UP * (Y0 + y0 + .4), d0 * r0 + u0 * w + UP * (Y0 + y0 + .4), d0 * r1 + u0 * w + UP * (Y0 + y1 - .4), d0 * r1 - u0 * w + UP * (Y0 + y1 - .4), FLAT, C(.98, .92, .80, .85), n=d0)
    # 大厅里的细芯（大厅屋顶以下）
    g.prism(V(0, Y0, 0), 12, 5.0, 5.0, 8.0, CONCRETE, CORE, CORE, cap=False)


def _helix(g):
    """青 / 洋红双螺旋灯带，贴在格构外侧"""
    for sec, (ya, yb, turns) in enumerate(((6, 186, 2.0), (212, 270, .75))):
        n = int(turns * 44 + (yb - ya) / 8)
        for ph, col in ((0.0, CYAN), (np.pi, MAGENTA)):
            pts = []
            for s in np.linspace(0, 1, n + 1):
                y = ya + (yb - ya) * s; a = ph + TAU * turns * s + TW * y + (np.pi * .5 if sec else 0); r = R(y) + 1.25; pts.append(V(r * np.cos(a), Y0 + y, r * np.sin(a)))
            for a, b in zip(pts[:-1], pts[1:]): g.beam(a, b, .45, 1.5, FLAT, col, col)


def _deck(g, y, r, h_glass, upper, ring_col):
    """观景台：下托锥 + 楼板 + 玻璃带（底部室内暖光 → 上深色）+ 竖梃 + 发光环 + 上层 + 屋顶"""
    k = 32; rl = R(y - 10); Yb = Y0 + y
    g.prism(V(0, Yb - 10, 0), k, rl * .98, r - .4, 10, FLAT, dim(WHT_T, .70), dim(WHT_T, .86), cap=False)                                   # 下托锥
    for j in range(5): yy = Yb - 10 + 2 * j + 1.2; rr = rl + (r - .4 - rl) * (2 * j + 1.2) / 10; _ring(g, (0, 0, 0), rr - .1, rr + .22, yy, yy + .25, k, dim(WHT_T, .62), top=False, inner=False, bot=True)
    _ring(g, (0, 0, 0), 0, r + .35, Yb, Yb + 1.0, k, WHT_T, inner=False, top=False, bot=False)                                              # 楼板边
    _ring(g, (0, 0, 0), 0, r + .45, Yb + .85, Yb + 1.2, k, ring_col, inner=False, top=False)                                                 # 发光环（下）
    gy = Yb + 1.2; _glassband(g, gy, r, h_glass, k)
    _ring(g, (0, 0, 0), r - .3, r + .55, gy + h_glass, gy + h_glass + 1.2, k, WHT_T, ct=C(.86, .88, .92), bot=True, inner=False)          # 檐口
    _ring(g, (0, 0, 0), 0, r + .62, gy + h_glass + .45, gy + h_glass + .75, k, ring_col, inner=False, top=False)                             # 发光环（上）
    top = gy + h_glass + 1.2
    if upper:
        ru = r - 1.6; _glassband(g, top, ru, 3.2, k, lit=False); top += 3.2
        _ring(g, (0, 0, 0), 0, ru + .3, top, top + .8, k, WHT_T, inner=False, top=False)
        g.prism(V(0, top + .8, 0), k, ru + .3, R(y + 14) * .8, 2.6, FLAT, WHT_T, dim(WHT_T, 1.04), cap=True); top += 3.4
    else:
        g.prism(V(0, top, 0), k, r + .55, R(y + 8) * .85, 2.4, FLAT, WHT_T, dim(WHT_T, 1.04), cap=True); top += 2.4
    # 屋顶边四角航空灯
    for q in range(4): a = q * TAU / 4 + TAU / 8; p = V(np.cos(a), 0, np.sin(a)) * (r * .8) + UP * (top - 2.0 if not upper else top - 2.6); g.box(p, (.9, .7, .9), a, FLAT, RED, RED)
    return top


def _halo(g, y, r, r_deck, col):
    """观景台外的悬浮光环：白色环梁（外侧一道发光带）+ 12 根斜撑连回台体 —— 远处一眼认得出的两道圈"""
    k = 48; _ring(g, (0, 0, 0), r - .7, r, y, y + 1.5, k, C(.92, .94, .96, .05), ct=C(.95, .96, .98, .05), bot=True)
    _ring(g, (0, 0, 0), 0, r + .06, y + .35, y + 1.15, k, col, inner=False, top=False)                                                       # 外侧灯带（远处认得出的那道圈）
    _ring(g, (0, 0, 0), r - .76, r - .7, y + .45, y + 1.05, k, col, outer=False, top=False)
    for q in range(12):
        a = q * TAU / 12 + TAU / 24; d = V(np.cos(a), 0, np.sin(a)); g.beam(d * (r - .5) + UP * (y + .75), d * r_deck + UP * (y + 3.2), .4, .4, FLAT, C(.86, .88, .92))


def _crown(g, top, r):
    """上观景台屋顶的冠：16 片斜肋从檐口收向桅杆根部，外沿一道洋红灯线 —— 远处塔顶是一个尖冠，不是平盘子"""
    for q in range(16):
        a = q * TAU / 16 + TAU / 32; d = V(np.cos(a), 0, np.sin(a)); p0 = d * (r - .2) + UP * (top - 2.0); p1 = d * 2.95 + UP * (top + 5.5)
        g.beam(p0, p1, .45, .7, FLAT, C(.90, .92, .95, .05), C(.94, .95, .97, .05))
        n = (p1 - p0); n = np.cross(np.cross(n, UP), n); n /= np.linalg.norm(n)                       # 肋背（朝外上方）
        g.beam(p0 + n * .4, p1 + n * .4 - d * .05, .18, .12, FLAT, MAGENTA if q % 2 == 0 else CYAN)


def _glassband(g, y, r, h, k, lit=True):
    e = ring_dirs(k)
    for i in range(k):
        e0, e1 = e[i], e[i + 1]; m = e0 + e1; m /= np.linalg.norm(m)
        lo = GLASS_LIT if lit else GLASS; g.slab(e0 * r + UP * y, e1 * r + UP * y, e1 * r + UP * (y + h * .45), e0 * r + UP * (y + h * .45), FLAT, lo, lerpc(lo, GLASS, .7), n=m)
        g.slab(e0 * r + UP * (y + h * .45), e1 * r + UP * (y + h * .45), e1 * r + UP * (y + h), e0 * r + UP * (y + h), FLAT, lerpc(lo, GLASS, .7), GLASS, n=m)
        # 天花灯线 + 竖梃（外凸 8 厘米）
        a = e0 * (r + .08); b = e1 * (r + .08); g.slab(a + UP * (y + h - .55), b + UP * (y + h - .55), b + UP * (y + h - .3), a + UP * (y + h - .3), FLAT, LINE, n=m)
        u = np.cross(UP, e0); p = e0 * (r + .1); g.slab(p - u * .12 + UP * y, p + u * .12 + UP * y, p + u * .12 + UP * (y + h), p - u * .12 + UP * (y + h), FLAT, C(.84, .86, .90), n=e0)


def _mast(g):
    """桅杆：收细的圆杆（分段，每段接头一道箍）+ 两层设备平台 + 避雷针；红色航空灯在针尖、平台四角"""
    Yb = Y0 + MAST0; L = TIP - MAST0
    segs = [(0, 3.4, 2.9), (5, 2.9, 2.5), (12, 2.5, 1.9), (19, 1.9, 1.35), (26, 1.35, .95), (31, .55, .36), (37, .30, .10)]
    for j, (y0, r0, r1) in enumerate(segs):
        y1 = segs[j + 1][0] if j + 1 < len(segs) else L - .9
        g.prism(V(0, Yb + y0, 0), 12 if r0 > 1 else 8, r0, r1, y1 - y0, FLAT, dim(WHT_T, .92), WHT_T, cap=True)
        if 0 < j < 5: _ring(g, (0, 0, 0), 0, r0 + .22, Yb + y0, Yb + y0 + .6, 12, DARKM if j % 2 else C(.88, .90, .93), inner=False)
    for yy, rr in ((Yb + 10.5, 3.5), (Yb + 26, 2.3)):                                                                                     # 设备平台
        _ring(g, (0, 0, 0), 0, rr, yy, yy + .5, 12, METAL, ct=dim(METAL, 1.15), inner=False, bot=True)
        for q in range(6): a = q * TAU / 6; g.box(V(np.cos(a), 0, np.sin(a)) * (rr - .5) + UP * (yy + .5), (.6, 1.2, .5), -a, FLAT, C(.72, .74, .78), C(.82, .84, .88))
    # 航空灯：针尖（比针粗一圈，远处也看得见）+ 两层平台四角 + 桅杆根部
    g.prism(V(0, Y0 + TIP - .9, 0), 8, .42, .42, .9, FLAT, RED, RED, cap=True)
    for yy, rr in ((Yb + 11.0, 3.1), (Yb + 26.5, 2.0), (Yb + 3.2, 3.15)):
        for q in range(4): a = q * TAU / 4; g.box(V(np.cos(a), 0, np.sin(a)) * rr + UP * yy, (.5, .5, .62), a, FLAT, RED, RED)


# ================================================================ 台座、大厅、广场（static 的低处部分）
def _podium(g):
    s = 2 * A_POD / np.sqrt(3); e = ring_dirs(6)
    for i in range(6):
        e0, e1 = e[i], e[i + 1]; m = e0 + e1; m /= np.linalg.norm(m)
        g.slab(e0 * s, e1 * s, e1 * s + UP * 1.42, e0 * s + UP * 1.42, CONCRETE, C(.60, .61, .64), C(.80, .80, .82), n=m)
        g.slab(e0 * (s + .04) + UP * 1.22, e1 * (s + .04) + UP * 1.22, e1 * (s + .04) + UP * 1.32, e0 * (s + .04) + UP * 1.32, FLAT, C(.96, .93, .86, .7), n=m)     # 压顶下暖白灯线
        a = e0 * (s + .18); b = e1 * (s + .18); g.slab(a + UP * 1.40, b + UP * 1.40, b + UP * Y0, a + UP * Y0, FLAT, C(.88, .88, .87), n=m)     # 压顶
        g.slab(a + UP * Y0, b + UP * Y0, e1 * (s - .3) + UP * Y0 + UP * .001, e0 * (s - .3) + UP * Y0 + UP * .001, FLAT, C(.93, .92, .90), n=UP)
    c = UP * Y0
    for i in range(0, 6, 2): g.flat(c, e[i] * (s - .3) + c, e[i + 1] * (s - .3) + c, e[(i + 2) % 6] * (s - .3) + c, UP, SLAB, C(.86, .85, .83))
    # 塔脚下一圈深色花岗岩环 + 放射线（高出 6 厘米）
    _ring(g, (0, 0, 0), 15.5, 26.5, Y0, Y0 + .06, 36, GRANITE_D, ct=GRANITE_D, inner=False)
    _ring(g, (0, 0, 0), 15.5, 15.6, Y0, Y0 + .06, 36, GRANITE_D, top=False, outer=False)
    for i in range(12):
        a = np.radians(30 * i); d = V(np.cos(a), 0, np.sin(a)); u = V(-np.sin(a), 0, np.cos(a))
        g.flat(d * 26.5 - u * .5 + UP * (Y0 + .065), d * 26.5 + u * .5 + UP * (Y0 + .065), d * 29.0 + u * .5 + UP * (Y0 + .065), d * 29.0 - u * .5 + UP * (Y0 + .065), UP, FLAT, GRANITE)
    # 前后大台阶（10 级 × 0.16，踏步 0.35）
    for sg in (1, -1):
        for j in range(10):
            dd = (10 - j) * .35; z = sg * (A_POD + dd / 2); g.box((0, 0, z), (24, (j + 1) * .16, dd), 0 if sg > 0 else np.pi, FLAT, C(.70, .70, .71), C(.80, .80, .80), top=FLAT, topc=C(.90, .89, .87), sides=1)      # 两头贴着挡墙，侧面不画（SCN-11）
        # 台阶两侧的挡墙（台座里伸出来）
        for x in (-12.6, 12.6): g.bevel((x, 0, sg * (A_POD + 1.75)), (1.2, Y0 + .1, 3.5), 0, CONCRETE, C(.78, .78, .80), .05)


def _hall(g):
    """入口大厅：18 边玻璃鼓（下部室内暖光）+ 白色大屋顶 + 朝 +z 的门洞和雨棚"""
    k = 18; r = 14.0; h = 7.4; e = ring_dirs(k, np.radians(10)); y = Y0
    WARM = C(.80, .66, .46, .55); GL = C(.17, .26, .34, .38)
    for i in range(k):
        e0, e1 = e[i], e[i + 1]; m = e0 + e1; m /= np.linalg.norm(m)
        if abs(m[0]) < .1 and m[2] > 0:            # 门洞面：往里退 1.2 米，门框 + 两扇门
            a = e0 * r; b = e1 * r; i0 = a - m * 1.2; i1 = b - m * 1.2
            g.slab(i0 + UP * y, i1 + UP * y, i1 + UP * (y + h), i0 + UP * (y + h), FLAT, WARM, lerpc(WARM, GL, .6), n=m)
            g.slab(a + UP * y, i0 + UP * y, i0 + UP * (y + h), a + UP * (y + h), FLAT, C(.70, .72, .76), n=np.cross(UP, m)); g.slab(b + UP * y, i1 + UP * y, i1 + UP * (y + h), b + UP * (y + h), FLAT, C(.70, .72, .76), n=-np.cross(UP, m))
            g.slab(a + UP * (y + h), b + UP * (y + h), i1 + UP * (y + h), i0 + UP * (y + h), FLAT, C(.95, .93, .88, .5), n=-UP)
            u = (b - a) / np.linalg.norm(b - a); c0 = (i0 + i1) / 2 + m * .05
            for dx in (-1.9, 0, 1.9): g.box(c0 + u * dx + UP * y, (.22, 2.6, .12), 0, FLAT, DARKM, DARKM)
            g.box(c0 + UP * (y + 2.55), (4.2, .22, .14), 0, FLAT, DARKM, DARKM)
            continue
        g.slab(e0 * r + UP * y, e1 * r + UP * y, e1 * r + UP * (y + h * .5), e0 * r + UP * (y + h * .5), FLAT, WARM, lerpc(WARM, GL, .55), n=m)
        g.slab(e0 * r + UP * (y + h * .5), e1 * r + UP * (y + h * .5), e1 * r + UP * (y + h), e0 * r + UP * (y + h), FLAT, lerpc(WARM, GL, .55), GL, n=m)
        u = np.cross(UP, e0); p = e0 * (r + .12)
        g.slab(p - u * .14 + UP * y, p + u * .14 + UP * y, p + u * .14 + UP * (y + h), p - u * .14 + UP * (y + h), FLAT, C(.86, .88, .91), n=e0)     # 竖梃
        a = e0 * (r + .06); b = e1 * (r + .06); g.slab(a + UP * (y + 3.1), b + UP * (y + 3.1), b + UP * (y + 3.3), a + UP * (y + 3.3), FLAT, C(.80, .82, .86), n=m)   # 横档
    _ring(g, (0, 0, 0), 0, r + .1, y, y + .35, k, C(.30, .31, .34), inner=False, top=False, rot=np.radians(10))                                   # 踢脚
    # 屋顶：白色厚檐 + 檐下灯带 + 顶面
    _ring(g, (0, 0, 0), 0, 16.0, y + h, y + h + 1.0, 36, C(.92, .93, .94), ct=C(.84, .85, .87), inner=False, bot=False)
    _ring(g, (0, 0, 0), r, 16.0, y + h - .01, y + h, 36, C(.95, .93, .86, .35), outer=False, inner=False, top=False, bot=True)
    _ring(g, (0, 0, 0), 15.2, 15.6, y + h - .05, y + h, 36, LINE, outer=False, inner=False, top=False, bot=True)
    # 雨棚：从门口伸到台阶顶，前沿略翘；两对细柱
    z0, z1, w = 13.0, 31.2, 9.0; ya, yb = y + 5.0, y + 5.7
    P = [V(-w / 2, ya, z0), V(w / 2, ya, z0), V(w / 2, yb, z1), V(-w / 2, yb, z1)]
    g.slab(*[p + UP * .45 for p in P], FLAT, C(.90, .92, .94), n=UP)
    g.slab(*P, FLAT, C(.70, .72, .76), n=-UP)
    for sx in (-1, 1): g.slab(P[0 if sx < 0 else 1], P[3 if sx < 0 else 2], P[3 if sx < 0 else 2] + UP * .45, P[0 if sx < 0 else 1] + UP * .45, FLAT, C(.86, .88, .90), n=V(sx, 0, 0))
    g.slab(P[3], P[2], P[2] + UP * .45, P[3] + UP * .45, FLAT, C(.86, .88, .90), n=V(0, 0, 1))
    g.slab(P[3] + V(0, .12, .02), P[2] + V(0, .12, .02), P[2] + V(0, .3, .02), P[3] + V(0, .3, .02), FLAT, CYAN, n=V(0, 0, 1))                       # 前沿灯带
    for xx in (-2.5, 0, 2.5):                                                                                                                  # 雨棚底灯条
        a, b = (ya + (yb - ya) * (z - z0) / (z1 - z0) - .035 for z in (z0 + 1, z1 - .8)); g.slab(V(xx - .12, a, z0 + 1), V(xx + .12, a, z0 + 1), V(xx + .12, b, z1 - .8), V(xx - .12, b, z1 - .8), FLAT, LINE, n=-UP)      # 顺着雨棚的坡，处处离底面 3.5 厘米
    for zz in (22.0, 30.4):
        for sx in (-1, 1): yt = ya + (yb - ya) * (zz - z0) / (z1 - z0); g.beam(V(sx * (w / 2 - .5), y if zz < 30 else y - .0, zz), V(sx * (w / 2 - .5), yt, zz), .26, .26, FLAT, C(.82, .84, .88))


def _rsub(r, cut):
    """矩形 r = (x0, z0, x1, z1) 减去 cut，返回剩下的若干矩形"""
    x0, z0, x1, z1 = r; c0, d0, c1, d1 = cut
    if c0 >= x1 or c1 <= x0 or d0 >= z1 or d1 <= z0: return [r]
    out = []
    if d0 > z0: out.append((x0, z0, x1, d0))
    if d1 < z1: out.append((x0, d1, x1, z1))
    zz0, zz1 = max(z0, d0), min(z1, d1)
    if c0 > x0: out.append((x0, zz0, c0, zz1))
    if c1 < x1: out.append((c1, zz0, x1, zz1))
    return out


def _plaza(g):
    """120×120 广场铺装：小方石底（就是岛面的 PLAZA，这里不再叠一张，SCN-11）+ 10 米见方的浅色大石板棋盘（大面有尺度、不像停车格）+ 中轴深色石板带 + 喷泉外圈花岗岩环 + 外沿路缘"""
    y = 0.0
    axes = ((-7, A_POD + 3.5, 7, 60), (-7, -60, 7, -A_POD - 3.5), (-60, -4, -A_POD, 4), (A_POD, -4, 60, 4))
    for x0, z0, x1, z1 in axes:
        g.flat(V(x0, y + .06, z0), V(x1, y + .06, z0), V(x1, y + .06, z1), V(x0, y + .06, z1), UP, SLAB, C(.62, .63, .66))
    _ring(g, (0, 0, 46), 11.0, 12.4, 0, .16, 32, GRANITE_D, ct=C(.50, .51, .55), inner=True)      # 外沿离台阶最下一级（z 33.5，也是 .16 高）10 厘米，不压在一起（SCN-11）
    cuts = list(axes) + [(-14, 32, 14, 60), (-36, -34, 36, 34)]
    for ix in range(12):
        for iz in range(12):
            if (ix + iz) % 2: continue
            rs = [(-60 + 10 * ix + .25, -60 + 10 * iz + .25, -50 + 10 * ix - .25, -50 + 10 * iz - .25)]
            for c in cuts: rs = [q for r in rs for q in _rsub(r, c)]
            for x0, z0, x1, z1 in rs:
                if x1 - x0 > .3 and z1 - z0 > .3: g.flat(V(x0, y + .06, z0), V(x1, y + .06, z0), V(x1, y + .06, z1), V(x0, y + .06, z1), UP, SLAB, C(.90, .88, .85))
    for x0, z0, x1, z1 in ((-60, -60, 60, -59.6), (-60, 59.6, 60, 60), (-60, -60, -59.6, 60), (59.6, -60, 60, 60)):
        g.box(V((x0 + x1) / 2, 0, (z0 + z1) / 2), (x1 - x0, .15, z1 - z0), 0, CURB, C(.78, .78, .78), C(.86, .86, .86))


def _fountain(g):
    c = V(0, 0, 46)
    _ring(g, c, 8.4, 9.0, 0, .55, 32, STONE_W, ct=C(.90, .89, .87))
    _disc(g, c + UP * .40, 8.42, 32, WATER)
    g.prism(c + UP * .3, 12, 1.0, .8, 1.2, FLAT, STONE_W, dim(STONE_W, 1.1), cap=False)
    _ring(g, c, 2.5, 3.0, 1.5, 1.8, 16, STONE_W, ct=C(.90, .89, .87)); g.prism(c + UP * 1.2, 16, .8, 3.0, .3, FLAT, dim(STONE_W, .8), STONE_W, cap=False); _disc(g, c + UP * 1.72, 2.52, 16, WATER)
    g.prism(c + UP * 1.8, 8, .4, .3, 1.1, FLAT, STONE_W, STONE_W, cap=False); _ring(g, c, 1.0, 1.25, 3.0, 3.2, 12, STONE_W); g.prism(c + UP * 2.9, 12, .3, 1.25, .1, FLAT, STONE_W, cap=False); _disc(g, c + UP * 3.15, 1.02, 12, WATER)


# ================================================================ 细节件
def _tree(g, p, h, rng, sz=1.0):
    p = np.asarray(p, float); tw = rng.uniform(-.3, .3)
    g.tube([p, p + V(tw * .3, h * .45, 0), p + V(tw * .5, h * .7, tw * .2)], [.16 * sz, .12 * sz, .08 * sz], C(.42, .32, .26), 6)
    g.crown(p + V(tw * .5, h * .72, 0), (2.1 * sz, 1.8 * sz, 2.1 * sz), 20, 1.9 * sz, (0, 1, 1), dim(LEAF_P[0], 1.0), LEAF_P[1], rng, y0=-.5, inner=.55)


def _bed(g, D, x0, z0, x1, z1, rng, flow=0, trees=0, h=.45):
    """花坛：石沿 + 土 + 灌木团 + 花，trees 棵树沿长边"""
    cx, cz, w, d = (x0 + x1) / 2, (z0 + z1) / 2, x1 - x0, z1 - z0
    g.bevel((cx, 0, cz), (w, h, d), 0, FLAT, C(.80, .79, .77), .04, top=GRASS, topc=C(.62, .78, .48))
    # 绿篱镶边（沿长边两侧，低矮修剪）+ 中间花团
    along = w >= d; L = max(w, d); W = min(w, d)
    for sg in (-1, 1):
        o = (cx, cz + sg * (d / 2 - .45)) if along else (cx + sg * (w / 2 - .45), cz)
        g.box((o[0], h, o[1]), (L - .9, .45, .5) if along else (.5, .45, L - .9), 0, FLAT, C(.16, .34, .17), C(.30, .52, .24), top=FLAT, topc=C(.38, .60, .28))
    n = int(L / 1.35)
    for i in range(n):
        t = (i + .5) / n; q = (x0 + w * t, cz + d * rng.uniform(-.18, .18)) if along else (cx + w * rng.uniform(-.18, .18), z0 + d * t)
        c = V(q[0], h + .22, q[1]); fp = FLOWERS[(flow + i // 4) % len(FLOWERS)]
        for j in range(2):
            a = rng.uniform(0, TAU); D.card(c + V(np.cos(a) * .3, rng.uniform(-.05, .1), np.sin(a) * .3), .85, j % 2, V(np.cos(a), 1.2, np.sin(a)), dim(LEAF_P[0], 1.1), LEAF_P[1])
        for j in range(4):
            a = rng.uniform(0, TAU); r = rng.uniform(.1, .5); D.card(c + V(np.cos(a) * r, .22 + rng.uniform(0, .12), np.sin(a) * r), .55, 2 + j % 2, V(np.cos(a) * .4, 1, np.sin(a) * .4), *fp)
    for i in range(trees):
        t = (i + .5) / trees; q = (x0 + w * t, cz) if along else (cx, z0 + d * t); _tree(D, V(q[0], h, q[1]), rng.uniform(5.5, 6.8), rng)


def _bench(D, p, yaw):
    s = G(); s.box((0, .40, 0), (1.9, .08, .52), 0, WOOD, WOODC, np.clip(dim(WOODC, 1.1), 0, 1), sides=15); s.box((0, .52, -.25), (1.9, .40, .06), 0, WOOD, WOODC, dim(WOODC, 1.05), sides=3)
    for x in (-.8, .8): s.box((x, 0, -.02), (.08, .40, .50), 0, FLAT, DARKM, METAL, sides=12); s.box((x, .40, -.29), (.07, .52, .06), 0, FLAT, DARKM, METAL, sides=3)
    D.add(s, p, yaw)


def _lamp(D, p, lamps, h=5.2, two=False, d=(1, 0)):
    """路灯：d = 灯臂朝向 (x, z)（朝广场里 / 朝路），two = 两边各一臂"""
    p = np.asarray(p, float); D.tube([p, p + UP * h], [.11, .07], C(.30, .32, .36), 6)
    D.box(p, (.34, .5, .34), 0, FLAT, C(.26, .28, .31), C(.34, .36, .40))
    for sx in ((-1, 1) if two else (1,)):
        dv = V(d[0], 0, d[1]) * sx; yaw = np.arctan2(-dv[2], dv[0])
        a = p + UP * h; b = a + dv * .9 + UP * .1; D.beam(a, b, .08, .08, FLAT, C(.30, .32, .36)); D.box(b - UP * .12, (.7, .16, .26), yaw, FLAT, C(.24, .26, .30), C(.30, .32, .36)); D.box(b - UP * .16, (.6, .05, .2), yaw, FLAT, C(1.0, .94, .80, .95), C(1.0, .94, .80, .95))
        lamps.append(tuple(map(float, b - UP * .2)))


def _rail(D, a, b, h=1.1, step=2.0):
    """台座边的钢栏杆：立柱 + 扶手 + 中横杆"""
    a, b = np.asarray(a, float), np.asarray(b, float); L = np.linalg.norm(b - a); n = max(1, int(L / step))
    for i in range(n + 1): p = a + (b - a) * i / n; D.beam(p, p + UP * h, .07, .07, FLAT, C(.34, .36, .40))
    D.beam(a + UP * h, b + UP * h, .12, .06, FLAT, C(.86, .88, .91)); D.beam(a + UP * .5, b + UP * .5, .04, .04, FLAT, C(.42, .44, .48))


def _detail(D, rng, lamps):
    s = 2 * A_POD / np.sqrt(3); e = ring_dirs(6)
    # 台座栏杆：不带台阶的四条边全栏，前后两边只栏台阶两侧
    for i in range(6):
        a = e[i] * (s - .3) + UP * Y0; b = e[i + 1] * (s - .3) + UP * Y0; m = (e[i] + e[i + 1]) / 2
        if abs(m[0]) < .1:
            u = (b - a) / np.linalg.norm(b - a); mid = (a + b) / 2; _rail(D, a, mid - u * 12.6); _rail(D, mid + u * 12.6, b)
        else: _rail(D, a, b)
    # 台阶扶手
    for sg in (1, -1):
        for x in (-11.8, -4, 4, 11.8):
            z0, z1 = sg * (A_POD - .2), sg * (A_POD + 3.7); D.tube([V(x, Y0 + .95, z0), V(x, Y0 + .95, sg * A_POD), V(x, .95, z1)], .05, C(.82, .84, .88), 6)
            for zz, yy in ((sg * A_POD, Y0), (sg * (A_POD + 3.3), .2)): D.beam(V(x, yy, zz), V(x, yy + .95, zz), .06, .06, FLAT, C(.42, .44, .48))
    # 台座上：环形长椅 + 花钵 + 观光指引牌（围着塔脚）
    for i in range(12):
        a = np.radians(30 * i + 15) + TW * 0
        if abs(np.degrees(a) % 360 - 90) < 20 or abs(np.degrees(a) % 360 - 270) < 20: continue
        d = V(np.cos(a), 0, np.sin(a)); _bench(D, d * 25.2 + UP * Y0, -a - np.pi / 2)
    for i in range(6):
        a = np.radians(60 * i + 30); d = V(np.cos(a), 0, np.sin(a)); p = d * (s * .866 - 2.2) + UP * Y0
        D.prism(p, 8, .55, .75, .7, FLAT, C(.84, .82, .80), C(.92, .90, .88)); D.crown(p + UP * 1.1, (.8, .5, .8), 10, .8, (2, 3), *FLOWERS[i % 4], rng, y0=-.4)
    # 广场：花坛（喷泉两侧、两边长条、后侧），树，长椅
    beds = [(-34, 34, -18, 54, 0, 3), (18, 34, 34, 54, 1, 3), (-56, -54, -50, -10, 2, 4), (-56, 10, -50, 54, 3, 4), (50, -54, 56, -10, 1, 4), (50, 10, 56, 54, 0, 4),
            (-44, -56, -12, -50, 2, 3), (12, -56, 44, -50, 3, 3)]
    for x0, z0, x1, z1, fl, nt in beds: _bed(D, D, x0, z0, x1, z1, rng, fl, nt)
    for x0, z0, x1, z1, fl, nt in beds:
        cx, cz, w, d = (x0 + x1) / 2, (z0 + z1) / 2, x1 - x0, z1 - z0
        if w > d:
            for k in range(int(w / 9)): t = (k + .5) / int(w / 9); _bench(D, V(x0 + w * t, 0, (z1 + .9) if cz < 0 else (z0 - .9)), np.pi if cz > 0 else 0)
        else:
            for k in range(int(d / 12)): t = (k + .5) / int(d / 12); _bench(D, V((x1 + .9) if cx < 0 else (x0 - .9), 0, z0 + d * t), -np.pi / 2 if cx < 0 else np.pi / 2)
    for sx in (-1, 1):                                                                                                         # 后侧两片树阵（树池 + 长椅）
        for i in range(3):
            for j in range(2):
                p = V(sx * (25 + 9 * i), 0, -42 + 14 * j); D.box(p, (2.0, .18, 2.0), 0, FLAT, C(.30, .31, .34), C(.36, .37, .40)); D.box(p + UP * .18, (1.5, .03, 1.5), 0, FLAT, C(.32, .26, .22), C(.32, .26, .22)); _tree(D, p + UP * .2, rng.uniform(6.0, 7.4), rng, 1.1)
                if i < 2: _bench(D, p + V(sx * 4.5, 0, 0), np.pi / 2 if sx > 0 else -np.pi / 2)
    for k in range(8):                                                                                                         # 喷泉外圈长椅
        a = k * TAU / 8 + TAU / 16
        if np.sin(a) > .5 or np.sin(a) < -.5: continue
        d = V(np.cos(a), 0, np.sin(a)); _bench(D, V(0, 0, 46) + d * 12.3, -a - np.pi / 2)
    # 喷泉水柱（浅青半透感 = 平涂 + 少量自发光）
    c = V(0, 0, 46); JET = C(.86, .97, 1.0, .35)
    D.prism(c + UP * 3.15, 6, .26, .06, 4.2, FLAT, JET, C(.96, 1, 1, .4), cap=False)
    for k in range(12):
        a = k * TAU / 12; d = V(np.cos(a), 0, np.sin(a)); pts = [c + d * (2.9 + 1.6 * t) + UP * (1.8 + 2.4 * t * (1 - t) * 2.2 - .9 * t * t) for t in np.linspace(0, 1, 5)]
        D.tube(pts, np.linspace(.15, .08, 5), JET, 6)
    for k in range(12):
        a = k * TAU / 12 + TAU / 24; d = V(np.cos(a), 0, np.sin(a)); pts = [c + d * (8.6 - 2.4 * t) + UP * (.55 + 2.0 * t * (1 - t) * 2 - .1 * t) for t in np.linspace(0, 1, 4)]
        D.tube(pts, np.linspace(.11, .06, 4), JET, 6)
    # 路灯：广场四周 + 中轴两侧 + 台座四角
    for x in (-46, -24, 24, 46):
        for z in (-58.2, 58.2): _lamp(D, V(x, 0, z), lamps, d=(0, -np.sign(z)))
    for z in (-30, 30): _lamp(D, V(-58.2, 0, z), lamps, d=(1, 0)); _lamp(D, V(58.2, 0, z), lamps, d=(-1, 0))
    for z in (38, 54): _lamp(D, V(-9, 0, z), lamps, two=True); _lamp(D, V(9, 0, z), lamps, two=True)
    for z in (-40, -54): _lamp(D, V(-9, 0, z), lamps, d=(1, 0)); _lamp(D, V(9, 0, z), lamps, d=(-1, 0))
    # 入口车挡（前沿两排）
    for x in np.arange(-6, 6.1, 1.5):
        for z in (59.0,): D.prism(V(x, 0, z), 8, .14, .12, .85, FLAT, C(.32, .34, .38), C(.40, .42, .46)); D.prism(V(x, .7, z), 8, .145, .145, .07, FLAT, CYAN, CYAN, cap=False)
    # 雨棚下：售票 / 指引立牌（深色底 + 青色字条）、大厅门两侧的立式灯柱
    for sx in (-1, 1):
        p = V(sx * 3.2, Y0, 27.0); D.box(p, (.9, 2.1, .25), 0, FLAT, C(.18, .20, .24), C(.22, .24, .28))
        for j in range(4): D.box(p + V(0, .7 + j * .32, .13), (.7, .08, .02), 0, FLAT, CYAN if j % 2 else LINE, CYAN if j % 2 else LINE)
        q = V(sx * 2.9, Y0, 15.0); D.prism(q, 8, .16, .16, 2.4, FLAT, C(1.0, .94, .82, .8), C(1.0, .97, .9, .9), cap=True)


def _spin():
    """顶上慢转的灯环（坐标相对 pivot）：半径 12 米、高 1.8 米的环带，外面青 / 洋红 / 白段交替，上下沿白边；6 根辐条接到套箍上"""
    g = G(); k = 40; e = ring_dirs(k); r = 12.0; h = 1.8; t = .3
    for i in range(k):
        e0, e1 = e[i], e[i + 1]; m = e0 + e1; m /= np.linalg.norm(m); q = (i // 2) % 5
        c = CYAN if q == 0 else (MAGENTA if q == 3 else C(.90, .94, 1.0, .6))
        g.slab(e0 * r - UP * (h / 2 - .2), e1 * r - UP * (h / 2 - .2), e1 * r + UP * (h / 2 - .2), e0 * r + UP * (h / 2 - .2), FLAT, c, n=m)
        for sy in (-1, 1):                                                                                                             # 上下白边（外凸 6 厘米）
            y0, y1 = sorted((sy * (h / 2 - .2), sy * h / 2)); g.slab(e0 * (r + .06) + UP * y0, e1 * (r + .06) + UP * y0, e1 * (r + .06) + UP * y1, e0 * (r + .06) + UP * y1, FLAT, C(.92, .94, .96), n=m)
        g.slab(e0 * (r - t) - UP * h / 2, e1 * (r - t) - UP * h / 2, e1 * (r - t) + UP * h / 2, e0 * (r - t) + UP * h / 2, FLAT, C(.62, .68, .80, .3), n=-m)
        g.slab(e0 * (r - t) + UP * h / 2, e1 * (r - t) + UP * h / 2, e1 * (r + .06) + UP * h / 2, e0 * (r + .06) + UP * h / 2, FLAT, C(.90, .92, .95), n=UP)
        g.slab(e0 * (r - t) - UP * h / 2, e1 * (r - t) - UP * h / 2, e1 * (r + .06) - UP * h / 2, e0 * (r + .06) - UP * h / 2, FLAT, C(.6, .62, .66), n=-UP)
    for q in range(6): a = q * TAU / 6; d = V(np.cos(a), 0, np.sin(a)); g.beam(d * 2.6, d * (r - .25), .28, .28, FLAT, C(.86, .88, .92)); g.beam(d * 2.6 + UP * .6, d * (r - .25) + UP * .3, .16, .16, FLAT, C(.86, .88, .92))
    _ring(g, (0, 0, 0), 2.3, 2.75, -.7, .9, 12, C(.82, .84, .88), bot=True); return g


# ================================================================ 入口
def build(seed=0):
    rng = np.random.default_rng(seed + 7)
    S = G(); D = G(); lamps = []
    _plaza(S); _podium(S); _fountain(S); _hall(S); _lattice(S); _core(S); _helix(S)
    _deck(S, D1, 21.0, 6.4, True, CYAN); t2 = _deck(S, D2, 14.0, 4.8, False, MAGENTA); _crown(S, t2, 14.0)
    _halo(S, Y0 + D1 - 4.0, 28.0, 17.5, CYAN); _halo(S, Y0 + D2 - 3.0, 19.0, 11.5, MAGENTA); _mast(S)
    _detail(D, rng, lamps)
    # ---- 碰撞
    _hexsolid(S, (0, 0, 0), A_POD, 0, Y0)
    for sg in (1, -1): S.solid((0, 0, sg * (A_POD + 1.75)), (3.5, .16, 24), sg * np.pi / 2, h2=Y0)
    for i in range(12): p = (colp(i, 0) + colp(i, 14)) / 2; S.solid((p[0], Y0, p[2]), (2.4, 14, 2.4), -ang(i, 7))
    _hexsolid(S, (0, 0, 0), 14.0, Y0, 8.4)                                                                                                   # 大厅（含屋顶）
    S.solid((0, Y0 + 5.0, 22.1), (9, .6, 18.2), 0)                                                                                           # 雨棚顶
    S.solid((0, 0, 46), (17.6, .55, 17.6), 0); S.solid((0, 0, 46), (2.2, 3.3, 2.2), 0)                                                     # 喷泉池（可踩）、中心柱
    for y0, y1 in ((8, 60), (60, 130), (130, 186), (212, 272)):
        rc = max(4.4, .47 * R(y1)); _hexsolid(S, (0, 0, 0), rc * .95, Y0 + y0, y1 - y0)                                                    # 芯筒
    _hexsolid(S, (0, 0, 0), 20.5, Y0 + D1 - 10, 25); _hexsolid(S, (0, 0, 0), 13.6, Y0 + D2 - 6, 15)                                       # 两个观景台
    S.solid((0, Y0 + MAST0, 0), (5.6, 26, 5.6), 0); S.solid((0, Y0 + MAST0 + 26, 0), (2.4, 10, 2.4), 0)
    pivot = (0.0, Y0 + RING_Y, 0.0)
    return {"size": (120.0, 120.0), "static": S, "detail": D,
            "anim": [{"type": "spin", "g": _spin(), "pivot": pivot, "axis": (0.0, 1.0, 0.0), "rpm": 1.5}],
            "lamps": lamps}


if __name__ == "__main__":
    os.chdir(os.path.abspath(HERE + "/../.."))
    sys.path.insert(0, os.path.abspath(HERE + "/../../city_machi"))
    from lab import shoot
    b = build(); arg = sys.argv[1] if len(sys.argv) > 1 else "count"
    print("static", tris(b["static"]), "detail", tris(b["detail"]), "spin", tris(b["anim"][0]["g"]), "solids", len(b["static"].solids) + len(b["detail"].solids), "lamps", len(b["lamps"]))
    if arg == "count": sys.exit()
    protos = {"s": b["static"], "d": b["detail"], "r": b["anim"][0]["g"]}; py = b["anim"][0]["pivot"]
    inst = [("s", 0, 0, 0, 0, 1), ("d", 0, 0, 0, 0, 1), ("r", py[0], py[1], py[2], .3, 1)]
    far = [("far", (120, 70, 640), (0, 165, 0), 42), ("farlow", (-260, 8, 560), (0, 150, 0), 40)]
    near = [("eye", (5, 1.6, 75), (0, 9, 20), 62), ("up", (14, 1.6, 52), (0, 120, 0), 70), ("pod", (-40, 2.5, 22), (0, 9, 0), 60), ("deck", (70, 215, 80), (0, 200, 0), 50), ("top", (40, 300, 60), (0, 300, 0), 55), ("air", (95, 70, 110), (0, 4, 10), 50), ("gate", (13, 1.6, 37), (0, 5, 14), 62)]
    if arg in ("shots", "all"): shoot("cu_tower", protos, inst, far + near)
    if arg in ("night", "all"): shoot("cu_tower_n", protos, inst, far + [near[0], near[1], near[3], near[4], near[5], near[6]], night=1.0, extra=("--surf-alb=0.16", "--lab-shadow=0.30,0.34,0.50"))
    if arg in ("gl", "all"): shoot("cu_tower", protos, inst, far[:1] + near[:1], gl=True)
    if arg == "near": shoot("cu_tower", protos, inst, near)
