"""CU-01 大件 site：北绿带上的建筑工地（真实日本工地：白色卡通围挡、黄黑警示、绿色安全网包着的脚手架、塔吊、半成品楼骨架）。
   build(seed) -> {"size", "static", "detail", "anim", "lamps"}，接口见 _tasks/city_up/PARTS.md。
   占地 90 × 70（x∈[−45,45] z∈[−35,35]），正面 +z；大门在正面 x∈[GX0, GX1]（8 米口）。
   布局：左后 = 8 层框架楼（下 5 层有梁板，上 3 层只有柱子和钢筋；南、西两面包脚手架 + 绿网）；中后 = 塔吊；右后 = 施工区（1.2 米挡土墙圈）；
   左前 = 两层集装箱办公室；中间 = 材料堆场（钢筋、模板、水泥罐）；右前 = 自卸车、照明塔。
   拍样图：在 游戏源码 目录运行 python _tasks/city_up/parts/site.py [机位…]"""
import os, sys, math
import numpy as np
_ME = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [_ME, os.path.abspath(_ME + "/../../city_machi")]
from kit import *
import flush as FL
import atlas
pi = math.pi
X, Z = V(1, 0, 0), V(0, 0, 1)

# ---------------------------------------------------------------- 布局常量
HX, HZ = 44.7, 34.7                    # 围挡中线
HH = 2.4                               # 围挡高
GX0, GX1 = 2.0, 10.0                   # 大门口
BX0, BX1, BZ0, BZ1 = -40.0, -8.0, -31.0, -13.0      # 楼的柱网外包（柱中心）
FH = 3.4; NF = 8; NSLAB = 5            # 层高、层数、有楼板的层数
COLX = np.linspace(BX0, BX1, 6); COLZ = np.array([BZ0, (BZ0 + BZ1) / 2, BZ1]); CS = .7
CRX, CRZ, CRY = 2.0, -22.0, 47.6       # 塔吊中心、回转支承面（pivot）
XN = -22.0                             # 南面安全网只包到这里（西半），东半露出框架
PX0, PX1, PZ0, PZ1 = 15.0, 42.0, -31.0, 1.0         # 施工区挡土墙圈
PGX0, PGX1 = 21.0, 27.0                # 施工区开口（南墙）
OX0, OZ = -41.0, 26.0                  # 集装箱办公室：西端、中心 z
UL, UD, UH = 5.4, 2.4, 2.6             # 一个集装箱单元

# ---------------------------------------------------------------- 颜色
def E(c, e): c = np.array(c, float); c[3] = 1 - e; return c
CONC = C(.80, .80, .77); CONCD = C(.62, .63, .63); PLY = C(.88, .64, .30); PLYD = C(.70, .48, .24)
NETG = C(.40, .72, .50); NETG2 = C(.35, .66, .46); NETD = C(.17, .36, .27)
PIPE = C(.70, .73, .76); PIPED = C(.50, .53, .57); RUST = C(.46, .31, .24); YEL = C(.97, .75, .12); YELD = C(.80, .58, .10)
HWH = C(.93, .93, .91); HIN = C(.56, .58, .61); BAND = C(.30, .63, .48); BLUEB = C(.18, .42, .74)
CRN = C(.97, .76, .12); CRND = C(.78, .58, .08); RED = C(.86, .18, .14); REDL = C(1., .16, .10, .95); WARM = C(1., .86, .62, .9)
SITE = C(.76, .73, .68); MUD = C(.70, .58, .46); PLATE = C(.40, .42, .46)
CREAM = C(.93, .92, .87); FRAME = C(.30, .40, .54); GLASS = C(.16, .22, .30)
EXC = C(.96, .63, .13); TRK = C(.18, .18, .20)


def yawof(u): return float(np.arctan2(-u[2], u[0]))


def cube(g, x0, y0, z0, x1, y1, z1, c, faces="SNEWT", layer=FLAT, lo=.8, top=None):
    """轴对齐盒，只画要的面：S +z、N −z、E +x、W −x、T 顶、B 底；下暗上亮"""
    a = dim(c, lo); b = c; t = np.clip(dim(c, 1.06), 0, 1) if top is None else top; t[3] = c[3]; w, h, d = x1 - x0, y1 - y0, z1 - z0
    if "S" in faces: g.face((x0, y0, z1), X, w, h, Z, layer, a, b)
    if "N" in faces: g.face((x1, y0, z0), -X, w, h, -Z, layer, a, b)
    if "E" in faces: g.face((x1, y0, z1), -Z, d, h, X, layer, dim(a, .93), dim(b, .93))
    if "W" in faces: g.face((x0, y0, z0), Z, d, h, -X, layer, dim(a, .93), dim(b, .93))
    if "T" in faces: g.flat((x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1), UP, layer, t)
    if "B" in faces: g.flat((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), -UP, layer, dim(a, .65))


def hz(g, x0, z0, x1, z1, y, c, layer=FLAT): g.flat((x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1), UP, layer, c)


def disc(g, p, u, n, r, c, k=10, sy=1.0):
    """竖着的圆片（围挡画、灯）：在 u / UP 张成的面里，法线 n"""
    p = np.asarray(p, float); u = np.asarray(u, float); a = np.arange(k) * 2 * pi / k; q = [p + u * np.cos(t) * r + UP * np.sin(t) * r * sy for t in a]
    for i in range(0, k - 1, 2): g.slab(p, q[i], q[i + 1], q[(i + 2) % k], FLAT, c, n=n)


def wheel(g, c, ax, r, w, col=C(.13, .13, .15), hub=C(.70, .72, .75), k=12):
    c = np.asarray(c, float); ax = np.asarray(ax, float); g.tube([c - ax * w / 2, c + ax * w / 2], r, col, k=k)
    for sg in (-1, 1): g.tube([c + ax * (w / 2 * sg), c + ax * (w / 2 * sg + .02 * sg)], r * .62, C(.24, .24, .26), k=12); g.tube([c + ax * (w / 2 * sg), c + ax * (w / 2 * sg + .05 * sg)], r * .4, hub, k=8)


def rope(g, a, b, w=.05, c=None):
    """黄黑虎绳 / 警示杆：HAZARD 层的细梁"""
    g.beam(a, b, w, w, HAZARD if c is None else FLAT, C(1, 1, 1) if c is None else c)


# ================================================================ 围挡（仮囲い）：白板 + 上绿带 + 下黄黑踢脚 + 卡通画
def hoard_run(st, dt, a, b, n, rng, mural=(), brace=True):
    a, b, n = (np.asarray(v, float) for v in (a, b, n)); L = float(np.linalg.norm(b - a)); u = (b - a) / L; o = a + n * .05
    st.face(o, u, L, HH, n, FLAT, dim(HWH, .80), HWH)
    st.face(o + n * .03, u, L, .28, n, HAZARD, C(1, 1, 1))
    st.face(o + n * .03 + UP * 1.98, u, L, .32, n, FLAT, dim(BAND, .95), BAND)
    st.face(a - n * .05, u - 0, L, HH, -n, FLAT, dim(HIN, .62), HIN)
    st.box(a + u * L / 2 + UP * HH, (L + .1, .1, .18), yawof(u), FLAT, C(.70, .72, .74))
    if brace: st.solid(a + u * L / 2, (L, HH, .5), yawof(u))
    # 板缝（每 1.8 米）、画区里不画缝
    for i in range(1, int(L / 1.8) + 1):
        s = i * 1.8
        if s > L - .2 or any(m0 - .1 < s < m1 + .1 for m0, m1 in mural): continue
        dt.face(o + u * (s - .02) + n * .03 + UP * .28, u, .04, 1.70, n, FLAT, C(.62, .64, .66))
    # 里侧单管斜撑 + 两道横管
    for s in np.arange(1.0, L - .5, 3.6):
        if not brace: break
        p = a + u * s - n * .1; dt.beam(p + UP * 2.0, p - n * 1.6 + UP * .02, .05, .05, FLAT, PIPE)
        dt.box(p - n * 1.6, (.3, .12, .3), yawof(u), FLAT, C(.55, .55, .56))
    for y in (.9, 2.0): dt.beam(a - n * .12 + UP * y, b - n * .12 + UP * y, .05, .05, FLAT, PIPED)
    # 顶上的红色警示灯（夜里亮）每 7.2 米
    for s in np.arange(2.0, L - 1, 7.2):
        p = a + u * s + n * .1 + UP * (HH - .3); dt.box(p, (.2, .2, .1), yawof(u), FLAT, C(.25, .25, .27)); disc(dt, p + n * .06 + UP * .1, u, n, .085, REDL, 8)
    st.face(o + n * .04 + UP * (HH - .07), u, L, .05, n, FLAT, C(.80, .95, 1.0, .7))
    dt.face(o + n * .06 + UP * 2.10, u, L, .035, n, FLAT, C(.35, .78, 1.0, .9))      # 绿带上的蓝色 LED 灯条（夜里一圈亮线）
    for m0, m1 in mural: mural_sec(st, dt, a, u, n, m0, m1, rng)


def mural_sec(st, dt, a, u, n, s0, s1, rng):
    """卡通画：天蓝底、白云、两层丘陵、圆树、小房子、太阳"""
    o = a + n * .05; L = s1 - s0
    st.face(o + n * .03 + u * s0 + UP * .28, u, L, 1.70, n, FLAT, C(.86, .94, .98), C(.56, .78, .94))
    ss = np.linspace(s0, s1, max(3, int(L / .7)) + 1); ph = rng.uniform(0, 6, 2)
    for k, (base, amp, fr, col, off) in enumerate(((.95, .28, .55, C(.55, .80, .46), .065), (.62, .16, .95, C(.32, .66, .36), .10))):
        top = base + amp * np.sin(ss * fr + ph[k]) + amp * .45 * np.sin(ss * fr * 2.3 + ph[k] * 2)
        for i in range(len(ss) - 1):
            p0 = o + n * off + u * ss[i] + UP * .28; p1 = o + n * off + u * ss[i + 1] + UP * .28
            st.slab(p0, p1, p1 + UP * (top[i + 1] - .28), p0 + UP * (top[i] - .28), FLAT, dim(col, .9), col, n=n)
    if L > 9: disc(st, o + n * .065 + u * (s0 + L * rng.uniform(.15, .85)) + UP * 1.62, u, n, .26, C(.99, .82, .25, .1), 12)
    for s in np.arange(s0 + rng.uniform(1, 3), s1 - 1, rng.uniform(5, 7)):
        p = o + n * .065 + u * s + UP * rng.uniform(1.45, 1.7)
        for dx, r in ((-.32, .17), (0, .25), (.3, .18)): disc(st, p + u * dx, u, n, r, C(.98, .98, .97), 10, .8)
    for s in np.arange(s0 + rng.uniform(.8, 2.0), s1 - .6, rng.uniform(2.2, 3.4)):
        p = o + n * .135 + u * s + UP * .35
        if rng.random() < .25:     # 小房子
            w = rng.uniform(.7, 1.0); cc = [C(.97, .62, .52), C(.98, .86, .50), C(.70, .80, .96)][int(rng.integers(3))]; rc = [C(.84, .30, .26), C(.30, .46, .78), C(.40, .30, .28)][int(rng.integers(3))]
            st.face(p - u * w / 2, u, w, .55, n, FLAT, cc); st.slab(p - u * (w / 2 + .12) + UP * .55, p + u * (w / 2 + .12) + UP * .55, p + UP * .95, p + UP * .95, FLAT, rc, n=n)
            dt.face(p - u * .12 + n * .03, u, .22, .34, n, FLAT, C(.45, .32, .26)); dt.face(p + u * (w / 2 - .3) + n * .03 + UP * .28, u, .16, .14, n, FLAT, C(.98, .92, .62))
        else:                      # 圆树
            h = rng.uniform(.35, .6); r = rng.uniform(.26, .4); gc = [C(.20, .58, .32), C(.42, .72, .30), C(.18, .50, .42), C(.95, .62, .70)][int(rng.integers(4))]
            st.face(p - u * .04, u, .08, h, n, FLAT, C(.55, .36, .24)); disc(st, p + n * .03 + UP * (h + r * .8), u, n, r, gc, 10)


def east_side(st, dt, rng):
    """东边（SCN-11）：场地推平以后人行道比场地高 1.2 ~ 4.8 米。下面是混凝土挡土墙，围挡站在墙顶，跟着街道分级抬高；墙顶往外多出一截，盖住坎和人行道之间的缝"""
    street = lambda z: float(np.interp(z, (-29.0, 3.0, 35.0), (1.35, 3.25, 4.75)))      # 世界 x 222、z −332 / −300 / −268 的人行道高 − 场地 0.85
    n = 14; zs = np.linspace(HZ, -HZ, n + 1); top = [max(street(a), street(b)) + .03 for a, b in zip(zs, zs[1:])]
    for i, (a, b, y) in enumerate(zip(zs, zs[1:], top)):
        cube(st, HX - .15, 0, b, HX + .55, y, a, CONC, "WET", FLAT, .7, CONCD)
        for k in range(1, int(y / 1.2) + 1): cube(dt, HX - .18, k * 1.2 - .03, b, HX - .15, k * 1.2, a, CONCD, "W")      # 模板缝
        hoard_run(st, dt, (HX, y, a), (HX, y, b), X, rng, mural=((.5, a - b - .5),) if i % 4 in (1, 2) else (), brace=False)
        st.solid((HX + .1, 0, (a + b) / 2), (a - b, y + HH, .7), pi / 2)
    for i, z in enumerate(zs):
        lo, hi = min(top[max(i - 1, 0)], top[min(i, n - 1)]), max(top[max(i - 1, 0)], top[min(i, n - 1)])
        st.box((HX, lo - .02, z), (.3, hi - lo + HH + .17, .3), 0, FLAT, C(.82, .83, .84))
        if hi - lo > .01: cube(st, HX - .15, lo, z - .01, HX + .55, hi, z + .01, CONC, "SN")      # 墙顶分级的小立面
    cube(st, HX - .15, 0, -HZ - .02, HX + .55, top[-1], -HZ, CONC, "N"); cube(st, HX - .15, 0, HZ, HX + .55, top[0], HZ + .02, CONC, "S")


def hoarding(st, dt, rng):
    fz, bz = HZ, -HZ
    hoard_run(st, dt, (-HX, 0, fz), (GX0 - .2, 0, fz), Z, rng, mural=((1.0, 22.0), (25.0, 39.4)))
    hoard_run(st, dt, (GX1 + .2, 0, fz), (HX, 0, fz), Z, rng, mural=((6.0, 32.0),))
    east_side(st, dt, rng)
    hoard_run(st, dt, (HX, 0, bz), (-HX, 0, bz), -Z, rng)
    hoard_run(st, dt, (-HX, 0, bz), (-HX, 0, fz), -X, rng, mural=((40.0, 66.0),))
    for x in (-HX,):
        for z in (-HZ, HZ): st.box((x, 0, z), (.3, HH + .15, .3), 0, FLAT, C(.82, .83, .84))


# ================================================================ 大门：门柱、闸杆、警示灯、推拉门、公告板
def gate(st, dt, lamps):
    z = HZ
    for x in (GX0, GX1):
        st.box((x, 0, z), (.36, 1.1, .36), 0, HAZARD); st.box((x, 1.1, z), (.36, 1.9, .36), 0, FLAT, dim(HWH, .9), HWH)
        dt.prism((x, 3.0, z), 8, .16, .16, .08, FLAT, C(.25, .25, .27)); dt.prism((x, 3.08, z), 8, .15, .1, .3, FLAT, REDL, E(C(1, .45, .35), .95))
        lamps.append((x, 3.1, z + .2))
    # 折叠式パネルゲート：白天收起，两扇折成「之」字贴着门柱里侧，从门口看得见；夜里拉开关门
    for x, sg in ((GX0 + .2, 1), (GX1 - .2, -1)): panel_gate(st, dt, x, z - .25, sg)
    dt.box(((GX0 + GX1) / 2, 0, z), (GX1 - GX0, .02, .14), 0, FLAT, C(.45, .47, .50))
    # 闸杆（红白）+ 立柜
    bx = GX1 - .6; dt.box((bx, 0, z - 1.0), (.4, 1.0, .35), 0, FLAT, C(.9, .9, .88)); dt.box((bx, 1.0, z - 1.0), (.42, .06, .37), 0, FLAT, C(.3, .3, .32))
    xs = np.linspace(bx - .2, GX0 + .5, 10)
    for i in range(9): dt.beam((xs[i], .88, z - 1.0), (xs[i + 1], .88, z - 1.0), .08, .08, FLAT, RED if i % 2 == 0 else C(.95, .95, .94))
    dt.prism((bx, 1.06, z - 1.0), 8, .1, .06, .18, FLAT, C(1., .62, .10, .9))
    # 门口：锥桶 + 注水护栏
    for x, zz in ((GX0 - 1.0, z + 1.2), (GX1 + 1.0, z + 1.2), (GX0 + .6, z - 2.4)): cone(dt, (x, 0, zz))
    for x in (GX0 - 3.2, GX1 + 1.6):
        for k in range(2): barrier(dt, (x + k * 1.6, 0, z + .75))
    # 公告板（施工公告）：门左边、围挡外面
    bx0, bx1 = GX0 - 6.6, GX0 - .9; zz = z + .08
    st.box(((bx0 + bx1) / 2, .6, zz + .03), (bx1 - bx0, 1.62, .06), 0, FLAT, C(.95, .95, .94))
    dt.face((bx0 + .05, 1.98, zz + .09), X, bx1 - bx0 - .1, .2, Z, FLAT, BLUEB)
    for i in range(4): atlas.put(dt, "notice_%d" % i, (bx0 + .2 + i * 1.0, .78, zz + .09), X, Z, h=1.1, e=.04)
    # 门右边：法定的工事看板一组（建築計画のお知らせ + 許可票 ×4），贴在围挡上
    zb = z + .1
    text_board(st, dt, (GX1 + .5, .95, zb), 1.9, 1.35, BLUEB, rows=6)
    for i, hc in enumerate((C(.12, .50, .30), C(.80, .22, .18), C(.20, .40, .70), C(.55, .45, .25))):
        text_board(st, dt, (GX1 + 2.55 + (i % 2) * .95, 1.0 + (1 - i // 2) * .66, zb), .88, .58, hc, rows=3)
    text_board(st, dt, (GX1 + 4.6, .95, zb), 1.2, 1.35, C(.10, .55, .32), rows=5)
    # 安全第一 绿十字牌
    gx = bx1 - .95; dt.face((gx, .8, zz + .09), X, .8, 1.1, Z, FLAT, C(.96, .96, .95)); dt.face((gx + .3, 1.12, zz + .12), X, .2, .62, Z, FLAT, C(.10, .62, .32)); dt.face((gx + .09, 1.33, zz + .12), X, .62, .2, Z, FLAT, C(.10, .62, .32))
    for x in (bx0 + .1, bx1 - .1): dt.box((x, 0, zz + .1), (.08, .6, .08), 0, FLAT, PIPE)


def panel_gate(st, dt, x, z, sg, n=5, pw=.95, ph=2.3):
    """折叠门：n 片门板（白板、上绿带、下黄黑），在 x 和 x + sg·0.24 之间来回折，往 −z 排开；底下导轮"""
    zs = [z - k * pw * .97 for k in range(n + 1)]; xs = [x + sg * (.24 if k % 2 else 0) for k in range(n + 1)]
    for k in range(n):
        a = V(xs[k], .1, zs[k]); b = V(xs[k + 1], .1, zs[k + 1]); u = b - a; nn = np.cross(UP, u); nn /= np.linalg.norm(nn); nn *= sg
        for f in (1, -1):
            o = a + nn * .03 * f
            st.slab(o, o + u, o + u + UP * ph, o + UP * ph, FLAT, dim(HWH, .82), HWH, n=nn * f)
            dt.slab(o + nn * .03 * f, o + u + nn * .03 * f, o + u + nn * .03 * f + UP * .3, o + nn * .03 * f + UP * .3, HAZARD, C(1, 1, 1), n=nn * f)
            dt.slab(o + nn * .03 * f + UP * 1.92, o + u + nn * .03 * f + UP * 1.92, o + u + nn * .03 * f + UP * 2.2, o + nn * .03 * f + UP * 2.2, FLAT, dim(BAND, .95), BAND, n=nn * f)
        st.beam(a, a + UP * ph, .06, .07, FLAT, C(.70, .72, .75))
        dt.tube([a + V(0, -.1, -.05), a + V(0, -.1, .05)], .07, C(.2, .2, .22), k=6)
    st.beam(V(xs[-1], .1, zs[-1]), V(xs[-1], .1 + ph, zs[-1]), .06, .07, FLAT, C(.70, .72, .75))
    st.solid(((x + xs[1]) / 2, 0, (zs[0] + zs[-1]) / 2), (.5, ph, zs[0] - zs[-1]))


def text_board(st, dt, o, w, h, head, rows=4, ink=C(.38, .40, .44), frame=C(.80, .82, .84), legs=0.0):
    """工事看板（朝 +z）：白底、色条标题、几行灰条代替文字、细边框；legs > 0 时下面两根腿"""
    o = np.asarray(o, float); st.box(o + V(w / 2, 0, -.02), (w + .06, h + .06, .04), 0, FLAT, frame)
    dt.face(o + V(.03, .03, .03), X, w - .06, h - .06, Z, FLAT, C(.95, .95, .94)); hh = min(.22, h * .2)
    dt.face(o + V(.03, h - .03 - hh, .06), X, w - .06, hh, Z, FLAT, head); dt.face(o + V(w * .2, h - .03 - hh * .65, .09), X, w * .6, hh * .3, Z, FLAT, C(.97, .97, .97))
    lh = (h - hh - .14) / (rows * 1.6)
    for r in range(rows):
        y = h - .1 - hh - (r + 1) * lh * 1.6; dt.face(o + V(.1, y, .06), X, w * .28, lh, Z, FLAT, dim(ink, .8)); dt.face(o + V(.14 + w * .3, y, .06), X, (w - .28 - w * .3) * (.55 + .45 * ((r * 7) % 5) / 4), lh, Z, FLAT, ink)
    if legs > 0:
        for dx in (.15, w - .15): st.box(o + V(dx, -legs, -.06), (.06, legs, .06), 0, FLAT, PIPE)


def cone(g, p, s=1.0):
    p = np.asarray(p, float); g.box(p, (.36 * s, .04, .36 * s), 0, FLAT, C(.85, .30, .12)); g.prism(p + UP * .04, 8, .14 * s, .03 * s, .66 * s, FLAT, ORANGE, C(1., .52, .22))
    g.prism(p + UP * .30 * s, 8, .1 * s, .075 * s, .14 * s, FLAT, C(.95, .95, .95), cap=False)


def barrier(g, p, yaw=0.0, c=None):
    """注水式护栏（ウォーターバリア）：黄 / 白相间"""
    p = np.asarray(p, float); c = (YEL if (int(p[0] * 7) % 2) else C(.95, .95, .93)) if c is None else c
    g.box(p, (1.5, .35, .45), yaw, FLAT, dim(c, .85), c); g.box(p + UP * .35, (1.4, .45, .28), yaw, FLAT, c, top=FLAT, topc=np.clip(dim(c, 1.04), 0, 1))


# ================================================================ 半成品楼：柱、梁、楼板；上三层只有柱子和钢筋
def cage(g, x, z, y0, h, w=.56, hoops=3, st=None):
    """柱钢筋笼：四角主筋粗一点放 static（远处也看得见那一簇锈红竖线），中间筋和箍筋放 detail"""
    c = RUST; r = w / 2
    for a in (-r, 0, r):
        for b in (-r, 0, r):
            if a == 0 and b == 0: continue
            if a != 0 and b != 0 and st is not None: st.beam((x + a, y0 - .05, z + b), (x + a, y0 + h, z + b), .06, .06, FLAT, dim(c, .85), C(.66, .40, .26)); continue
            g.beam((x + a, y0, z + b), (x + a, y0 + h, z + b), .032, .032, FLAT, dim(c, .8), c)
    for k in range(hoops):
        y = y0 + h * (k + .5) / hoops; P = [(x - r, y, z - r), (x + r, y, z - r), (x + r, y, z + r), (x - r, y, z + r)]
        for i in range(4): g.beam(P[i], P[(i + 1) % 4], .025, .025, FLAT, c)


def building(st, dt, rng, lamps):
    x0, x1, z0, z1 = BX0 - .5, BX1 + .5, BZ0 - .5, BZ1 + .5
    st.box(((x0 + x1) / 2, 0, (z0 + z1) / 2), (x1 - x0 + .6, .18, z1 - z0 + .6), 0, CONCRETE, CONCD, CONC)
    st.solid(((x0 + x1) / 2, 0, (z0 + z1) / 2), (x1 - x0 + .6, .18, z1 - z0 + .6))
    top6 = FH * (NSLAB + 1); cast7 = {(i, j) for i in range(6) for j in range(3) if (i + j) % 3 != 0 or i in (0, 5)}
    for i, x in enumerate(COLX):
        for j, z in enumerate(COLZ):
            # 1~6 层柱：一根到 6 层顶（每层下暗上亮靠分段）
            for f in range(NSLAB + 1):
                y = .18 if f == 0 else f * FH; h = (f + 1) * FH - y - (.62 if f < NSLAB else 0)
                cube(st, x - CS / 2, y, z - CS / 2, x + CS / 2, y + h, z + CS / 2, CONC, "SNEW" + ("T" if f == NSLAB and (i, j) not in cast7 else ""), CONCRETE, lo=.66)
            if (i, j) in cast7:          # 7 层：浇好的柱
                cube(st, x - CS / 2, top6, z - CS / 2, x + CS / 2, top6 + FH, z + CS / 2, C(.84, .84, .81), "SNEWT", CONCRETE, lo=.75)
                cage(dt, x, z, top6 + FH, FH * .95, hoops=2, st=st)
            else:                        # 7 层：模板箱 + 露出的钢筋
                cube(st, x - .45, top6, z - .45, x + .45, top6 + FH * .7, z + .45, PLY, "SNEWT", PLANK_V, lo=.8)
                for k in range(3): dt.box((x, top6 + .4 + k * .85, z), (.98, .08, .98), 0, FLAT, C(.42, .44, .48))
                cage(dt, x, z, top6 + FH * .7, FH * 1.25, hoops=3, st=st)
            st.solid((x, 0, z), (CS, top6 + (FH if (i, j) in cast7 else FH * .7), CS))
    # 2~6 层楼板 + 梁
    for f in range(1, NSLAB + 1):
        y = f * FH; sx0, sx1, sz0, sz1 = BX0 - CS / 2 - .25, BX1 + CS / 2 + .25, BZ0 - CS / 2 - .25, BZ1 + CS / 2 + .25
        cube(st, sx0, y - .22, sz0, sx1, y, sz1, C(.86, .86, .84), "SNEWTB", CONCRETE, lo=.9)
        st.solid(((sx0 + sx1) / 2, y - .22, (sz0 + sz1) / 2), (sx1 - sx0, .22, sz1 - sz0))
        for z in COLZ: cube(st, BX0, y - .64, z - .2, BX1, y - .22, z + .2, CONCD, "SNB", CONCRETE, lo=.75)
        for x in COLX: cube(st, x - .2, y - .64, BZ0, x + .2, y - .22, BZ1, CONCD, "EWB", CONCRETE, lo=.75)
    # 东面 1~3 层已经砌了墙、开窗洞
    for f in range(3):
        y = .18 if f == 0 else f * FH; h = (f + 1) * FH - .64 - y; xw = BX1 + .3
        holes = [(1.2 + k * 4.5, .9 - (.18 if f == 0 else 0), 2.4, 1.4) for k in range(4)]
        st.wall((xw, y, BZ1 + .2), -Z, X, BZ1 - BZ0 + .4, h, CONCRETE, C(.74, .74, .72), holes=holes, dp=.2, hi=C(.80, .80, .78))
        for q, (hx, hy, hw, hh) in enumerate(holes):
            o = V(xw - .2, y + hy, BZ1 + .2 - hx)
            if f == 0 or (f == 1 and q < 2):        # 装好的窗：铝框 + 深蓝玻璃（贴着保护膜的浅蓝）
                dt.face(o, -Z, hw, hh, X, FLAT, C(.20, .30, .42), C(.34, .48, .62)); dt.face(o + V(.02, 0, -hw / 2 + .03), -Z, .06, hh, X, FLAT, C(.78, .80, .82))
                dt.face(o + V(.02, hh - .08, 0), -Z, hw, .08, X, FLAT, C(.78, .80, .82)); dt.face(o + V(.025, .25, -.3), -Z, .8, .5, X, FLAT, C(.62, .80, .92))
            else: dt.face(o, -Z, hw, hh, X, FLAT, C(.10, .11, .13))
    # 6 层顶（只有柱子）：梁钢筋笼一段段架着；5 层顶面上的材料
    yy = top6
    for z in COLZ[::2]:
        for k in range(5):
            xa, xb = COLX[k] + .4, COLX[k + 1] - .4
            if rng.random() < .55:
                for dy in (.05, .55):
                    for dz in (-.15, .15): dt.beam((xa, yy - .62 + dy, z + dz), (xb, yy - .62 + dy, z + dz), .03, .03, FLAT, RUST)
    deck = FH * NSLAB
    for k in range(6):
        x = rng.uniform(BX0 + 2, BX1 - 3); z = rng.uniform(BZ0 + 1.5, BZ1 - 2)
        if k < 3:
            for b in range(8): dt.beam((x, deck + .08 + (b % 2) * .05, z + b * .06), (x + 4.5, deck + .08 + (b % 2) * .05, z + b * .06), .04, .04, FLAT, RUST)
        else: cube(dt, x, deck, z, x + 1.8, deck + .5, z + .9, PLY if k != 4 else C(.20, .42, .78), "SNEWT", lo=.8)
    # 1 层里面：暗、堆着几样
    for k in range(4): cube(dt, BX0 + 3 + k * 7, .18, BZ0 + 3, BX0 + 4.6 + k * 7, .18 + .6 + (k % 2) * .4, BZ0 + 4.2, [PLY, C(.92, .92, .90), C(.20, .42, .78), PIPE][k], "SNEWT", lo=.7)
    # 楼板外沿：北、东两面的临时护栏（单管两道）+ 工作灯串
    for f in range(1, NSLAB + 1):
        y = f * FH; ex = BX1 + CS / 2 + .15; nz = BZ0 - CS / 2 - .15
        for yy2 in (.5, 1.0):
            dt.beam((ex, y + yy2, BZ0 - .5), (ex, y + yy2, BZ1 + .5), .05, .05, FLAT, YEL if yy2 > .7 else PIPE)
            dt.beam((BX0 - .5, y + yy2, nz), (BX1 + .5, y + yy2, nz), .05, .05, FLAT, YEL if yy2 > .7 else PIPE)
        sz = BZ1 + CS / 2 + .15
        for yy2 in (.5, 1.0): dt.beam((XN + 1.2, y + yy2, sz), (BX1 + .5, y + yy2, sz), .05, .05, FLAT, YEL if yy2 > .7 else PIPE)
        for x in np.linspace(XN + 1.2, BX1 + .5, 8): dt.beam((x, y, sz), (x, y + 1.05, sz), .05, .05, FLAT, PIPE)
        dt.face((XN + 1.2, y + .02, sz + .03), X, BX1 + .5 - XN - 1.2, .2, Z, HAZARD, C(1, 1, 1))
        for z in np.linspace(BZ0, BZ1, 7): dt.beam((ex, y, z), (ex, y + 1.05, z), .05, .05, FLAT, PIPE)
        for x in np.linspace(BX0, BX1, 11): dt.beam((x, y, nz), (x, y + 1.05, nz), .05, .05, FLAT, PIPE)
        for x in COLX[:-1] + 3.2:
            for z in COLZ[:-1] + 4.5: st.box((x, y - .32, z), (1.4, .08, .16), 0, FLAT, C(1., .97, .88, .9))
        for x in np.linspace(BX0 + 1, BX1 - 1, 9): dt.tube([(x - 1.6, y + 1.0, nz - .02), (x, y + .85, nz - .02), (x + 1.6, y + 1.0, nz - .02)], .015, C(.2, .2, .2), k=3); dt.box((x, y + .78, nz - .02), (.12, .14, .12), 0, FLAT, WARM)
    lamps.append(((BX0 + BX1) / 2, deck + 1.5, (BZ0 + BZ1) / 2))


# ================================================================ 脚手架（枠組足場）+ 绿色安全网：包南、西两面
def scaffold(st, dt):
    lift = 1.7; nl = 14; top = lift * nl; net = lift * 13
    zi, zo = BZ1 + CS / 2 + .45, BZ1 + CS / 2 + 1.35          # 南面里外立杆
    xi, xo = BX0 - CS / 2 - .45, BX0 - CS / 2 - 1.35          # 西面
    xe = BX1 + CS / 2 + .6
    runs = [((xo, zo), (XN, zo), Z, (xi, zi), (XN, zi)), ((xo, zo), (xo, BZ0 - CS / 2 - .6), -X, (xi, zi), (xi, BZ0 - CS / 2 - .6))]
    for (a, b, n, ai, bi) in runs:
        a3 = V(a[0], 0, a[1]); b3 = V(b[0], 0, b[1]); ai3 = V(ai[0], 0, ai[1]); bi3 = V(bi[0], 0, bi[1]); L = float(np.linalg.norm(b3 - a3)); u = (b3 - a3) / L; m = int(np.ceil(L / 1.8))
        # 网：每张 1.8 宽、两种绿交替，外 / 里两面；网下摆离地 0
        for k in range(m):
            w = min(1.8, L - k * 1.8); o = a3 + u * k * 1.8 + n * .12
            for q, (y0, y1) in enumerate(((0, net / 2), (net / 2, net))):
                c = NETG if (k + q) % 2 == 0 else NETG2
                st.face(o + UP * y0, u, w, y1 - y0, n, LATTICE, dim(c, .82), c)
                st.face(o + UP * y0 - n * .02, u, w, y1 - y0, -n, FLAT, dim(NETD, .8), NETD)
        st.solid(a3 + u * L / 2 + n * .1, (L, net, .5), yawof(u))
        # 透出来的架子影子：每步一道横、每根立杆一道竖（画在网上）
        for j in range(1, 13): dt.face(a3 + n * .18 + UP * (j * lift - .05), u, L, .1, n, FLAT, dim(NETG2, .72))
        for k in range(m + 1): dt.face(a3 + n * .18 + u * (min(k * 1.8, L) - .05), u, .1, net, n, FLAT, dim(NETG2, .72))
        for f in range(1, NSLAB + 1): dt.face(a3 + n * .15 + UP * (f * FH - .64), u, L, .64, n, FLAT, dim(NETG2, .62), dim(NETG2, .8))
        for k in range(m): dt.face(a3 + n * .21 + u * (k * 1.8 + .1) + UP * (net - .12), u, min(1.6, L - k * 1.8 - .2), .08, n, FLAT, C(.90, .92, .90))
        # 立杆（只到网顶以上露出来的那段要看清；里面的也画，从楼里看得见）
        for k in range(m + 1):
            s = min(k * 1.8, L)
            for p in (a3 + u * s, ai3 + u * s): dt.beam(p, p + UP * (top + 1.1), .05, .05, FLAT, PIPE)
        # 每步：踏板 + 外侧交叉斜撑（网顶以上）+ 护栏
        for j in range(1, nl + 1):
            y = j * lift; mid = (a3 + ai3) / 2 + u * L / 2 + UP * y
            dt.box(mid, (L, .05, .5), yawof(u), FLAT, C(.62, .64, .66)) if j % 2 == 0 or j >= 12 else None
            if j >= 12:
                dt.beam(a3 + UP * y, b3 + UP * y, .05, .05, FLAT, PIPE)
                dt.face(a3 + n * .03 + UP * y, u, L, .18, n, HAZARD, C(1, 1, 1))
        for y in (top + .55, top + 1.05): dt.beam(a3 + UP * y, b3 + UP * y, .05, .05, FLAT, YEL)
        for k in range(m):
            s0, s1 = k * 1.8, min((k + 1) * 1.8, L); p0 = a3 + u * s0; p1 = a3 + u * s1
            dt.beam(p0 + UP * (net), p1 + UP * (top), .035, .035, FLAT, PIPED); dt.beam(p1 + UP * (net), p0 + UP * (top), .035, .035, FLAT, PIPED)
    # 南网东头的收口：网折进去包住架子端头（两面）
    for y0, y1, c in ((0, net / 2, NETG2), (net / 2, net, NETG)):
        st.face(V(XN + .04, y0, zo + .14), -Z, zo - zi + .14, y1 - y0, X, LATTICE, dim(c, .78), dim(c, .94)); st.face(V(XN + .02, y0, zi), Z, zo - zi + .12, y1 - y0, -X, FLAT, dim(NETD, .8), NETD)
    for j in range(1, 13): dt.face(V(XN + .075, j * lift - .05, zo + .14), -Z, zo - zi + .14, .1, X, FLAT, dim(NETG2, .72))
    # 网上的横幅：白底绿十字（安全第一）、蓝色竖幅
    o = V(-29.4, 9.5, zo + .24); dt.face(o, X, 4.2, 5.6, Z, FLAT, C(.95, .95, .94)); dt.face(o + V(1.65, 1.5, .03), X, .9, 3.0, Z, FLAT, C(.10, .60, .32)); dt.face(o + V(.6, 2.55, .03), X, 3.0, .9, Z, FLAT, C(.10, .60, .32))
    # 完成予想図（大看板）：白框、天蓝渐变、做好的楼（浅灰 + 蓝玻璃窗格）、树、上沿蓝条
    o = V(-40.4, 6.0, zo + .24); W_, H_ = 9.0, 7.0; f = lambda x, y, d: o + V(x, y, d)
    st.face(o, X, W_, H_, Z, FLAT, C(.95, .95, .94)); dt.face(f(.25, .25, .03), X, W_ - .5, H_ - 1.3, Z, FLAT, C(.86, .93, .98), C(.52, .75, .94))
    dt.face(f(0, H_ - .9, .03), X, W_, .9, Z, FLAT, BLUEB); dt.face(f(.4, H_ - .62, .06), X, 3.2, .34, Z, FLAT, C(.95, .95, .95))
    bx, bw, bh = 2.6, 3.6, 5.2
    dt.face(f(bx, .25, .06), X, bw, bh, Z, FLAT, C(.80, .82, .85), C(.94, .94, .94)); dt.face(f(bx + bw, .25, .06), X, .6, bh - .5, Z, FLAT, C(.62, .66, .72))
    for r in range(8):
        for q in range(4): dt.face(f(bx + .25 + q * .85, .7 + r * .58, .09), X, .65, .38, Z, FLAT, C(.30, .52, .78), C(.56, .74, .92))
    dt.face(f(bx - .1, .25 + bh, .09), X, bw + .2, .16, Z, FLAT, C(.70, .72, .75))
    for x, r in ((1.0, .55), (1.8, .45), (7.4, .6), (8.1, .42)): disc(dt, f(x, .25 + r * 1.3, .15), X, Z, r, C(.30, .64, .36), 10); dt.face(f(x - .05, .25, .09), X, .1, r * .8, Z, FLAT, C(.5, .34, .24))
    dt.face(f(.25, .25, .12), X, W_ - .5, .35, Z, FLAT, C(.62, .64, .66))
    # 楼梯塔（东南角外）：每步一跑斜梁
    sx = xe + .9
    for j in range(nl):
        y0, y1 = j * lift, (j + 1) * lift; za, zb = (zo - .1, zi - 3.5) if j % 2 == 0 else (zi - 3.5, zo - .1)
        for dx in (-.35, .35): dt.beam((sx + dx, y0, za), (sx + dx, y1, zb), .06, .14, FLAT, C(.55, .58, .62))
        dt.box((sx, y1 - .05, za if j % 2 else zb), (1.0, .05, .9), 0, FLAT, C(.6, .62, .64))
    for dx in (-.55, .55):
        for zz in (zo, zi - 3.8): dt.beam((sx + dx, 0, zz), (sx + dx, top + 1.1, zz), .05, .05, FLAT, PIPE)


# ================================================================ 塔吊：塔身（静态）+ 上部（spin）
def crane(st, dt, lamps):
    cx, cz = CRX, CRZ; a = .95
    st.box((cx, 0, cz), (5.0, .9, 5.0), 0, CONCRETE, CONCD, CONC); st.solid((cx, 0, cz), (2.4, CRY, 2.4))
    cube(st, cx - 1.3, .9, cz - 1.3, cx + 1.3, 1.5, cz + 1.3, CRND, "SNEWT")
    y0, y1 = 1.5, CRY - .5; n = 18; ys = np.linspace(y0, y1, n + 1); P = [(-a, -a), (a, -a), (a, a), (-a, a)]
    for px, pz in P: st.beam((cx + px, y0, cz + pz), (cx + px, y1, cz + pz), .17, .17, FLAT, CRND, CRN)
    for i in range(n):
        for f in range(4):
            p, q = P[f], P[(f + 1) % 4]; ya, yb = ys[i], ys[i + 1]
            st.beam((cx + p[0], ya, cz + p[1]), (cx + q[0], ya, cz + q[1]), .08, .08, FLAT, CRN)
            st.beam((cx + (p if i % 2 else q)[0], ya, cz + (p if i % 2 else q)[1]), (cx + (q if i % 2 else p)[0], yb, cz + (q if i % 2 else p)[1]), .07, .07, FLAT, CRND if f % 2 else CRN)
    # 塔身里的爬梯 + 休息平台
    dt.beam((cx + .6, y0, cz - .7), (cx + .6, y1, cz - .7), .05, .05, FLAT, PIPED); dt.beam((cx + .2, y0, cz - .7), (cx + .2, y1, cz - .7), .05, .05, FLAT, PIPED)
    for y in (16, 30, 42): cube(st, cx - 1.3, y, cz - 1.3, cx + 1.3, y + .12, cz + 1.3, C(.55, .57, .60), "SNEWTB")
    cube(st, cx - 1.25, y1, cz - 1.25, cx + 1.25, CRY, cz + 1.25, CRND, "SNEWT")


def crane_top():
    """塔吊上部（坐标相对回转支承中心 pivot）：转台、塔头、驾驶室、起重臂 50 米（+x）、平衡臂 + 配重、小车、吊钩 + 吊着的钢筋"""
    g = G()
    g.prism((0, 0, 0), 16, 1.35, 1.35, .7, FLAT, C(.45, .47, .50), C(.62, .64, .66))
    cube(g, -2.2, .7, -1.3, 2.0, 1.4, 1.3, CRN, "SNEWT", lo=.85)
    # 塔头：四腿到尖
    ap = V(0, 7.4, 0)
    for px, pz in ((-1, -1), (1, -1), (1, 1), (-1, 1)): g.beam((px, 1.4, pz), ap, .16, .16, FLAT, CRND, CRN)
    for y in (3.2, 5.0):
        k = 1 - (y - 1.4) / 6.0; P = [(-k, -k), (k, -k), (k, k), (-k, k)]
        for i in range(4): g.beam((P[i][0], y, P[i][1]), (P[(i + 1) % 4][0], y, P[(i + 1) % 4][1]), .07, .07, FLAT, CRN)
    g.prism(ap + V(0, -.5, 0), 8, .22, .22, .5, FLAT, C(.94, .94, .93)); g.prism(ap, 8, .2, .1, .35, FLAT, REDL)
    # 驾驶室（臂根旁）
    cx0, cx1, cz0, cz1 = 1.1, 3.1, 1.35, 3.15
    cube(g, cx0, .2, cz0, cx1, 2.6, cz1, C(.93, .93, .91), "SNWT", lo=.85)
    g.face((cx1, .2, cz1), -Z, cz1 - cz0, 2.4, X, FLAT, C(.85, .85, .83)); g.face((cx1 + .03, .9, cz1 - .15), -Z, cz1 - cz0 - .3, 1.5, X, FLAT, GLASS, C(.30, .40, .50))
    g.face((cx0 + .15, 1.0, cz1 + .03), X, 1.7, 1.3, Z, FLAT, GLASS, C(.28, .36, .46)); g.face((cx0 + .2, 2.2, cz1 + .05), X, 1.6, .18, Z, FLAT, E(C(.98, .80, .30), .4))
    g.flat((cx0, .2, cz0), (cx1, .2, cz0), (cx1, .2, cz1), (cx0, .2, cz1), -UP, FLAT, C(.4, .4, .42))
    # 起重臂：三角桁架，根 1.9 高、梢 1.0 高；每 2.5 米一节
    L = 51.0; xs = np.linspace(1.0, L, 21); hz_ = lambda x: 1.0 + 1.9 * (1 - (x - 1) / (L - 1)) + .9 * (x - 1) / (L - 1) * 0
    w = .85; yb = .9
    H = lambda x: 2.0 - 1.0 * (x - 1) / (L - 1)
    for zc in (-w, w): g.beam((1.0, yb, zc), (L, yb, zc), .16, .16, FLAT, CRND, CRN)
    g.beam((1.0, yb + H(1.0), 0), (L, yb + H(L), 0), .16, .16, FLAT, CRN)
    for i, x in enumerate(xs):
        top = V(x, yb + H(x), 0); c = CRN if (i < 19) else (RED if i % 2 else C(.95, .95, .94))
        g.beam((x, yb, -w), (x, yb, w), .07, .07, FLAT, c)
        if i < len(xs) - 1:
            xn = xs[i + 1]; topn = V(xn, yb + H(xn), 0)
            for zc in (-w, w): g.beam((x, yb, zc), topn, .07, .07, FLAT, CRND)
            g.beam((x, yb, -w if i % 2 else w), (xn, yb, w if i % 2 else -w), .05, .05, FLAT, CRND)
    cube(g, L - .2, yb - .1, -w - .2, L + .3, yb + 1.2, w + .2, RED, "SNEWT"); g.prism((L + .05, yb + 1.2, 0), 8, .2, .1, .3, FLAT, REDL)
    # 拉杆
    for x in (18.0, 36.0): g.beam(ap - V(0, .3, 0), (x, yb + H(x), 0), .07, .07, FLAT, C(.55, .55, .58))
    # 小车 + 钢丝绳 + 吊钩 + 吊着的钢筋捆
    tx = 27.0; hy = -12.5                 # 吊物底 ≈ 32 米，转一圈都高过楼顶钢筋（27 米）、脚手架（25 米）
    cube(g, tx - .9, yb - .45, -w - .1, tx + .9, yb + .05, w + .1, C(.45, .47, .50), "SNEWTB")
    for dx in (-.35, .35): g.beam((tx + dx, yb - .45, 0), (tx + dx, hy + .9, 0), .03, .03, FLAT, C(.25, .25, .27))
    g.box((tx, hy, 0), (.8, .9, .45), 0, HAZARD); g.prism((tx, hy - .1, 0), 8, .3, .3, .1, FLAT, C(.3, .3, .32))
    g.tube([(tx, hy - .1, 0), (tx, hy - .45, 0), (tx + .25, hy - .62, 0), (tx + .35, hy - .4, 0)], .06, C(.82, .62, .12), k=6)
    for dz in (-1.6, 1.6): g.beam((tx, hy - .5, 0), (tx, hy - 2.4, dz), .03, .03, FLAT, C(.85, .85, .80))
    for b in range(9): g.beam((tx - .26 + (b % 3) * .13, hy - 2.45 - (b // 3) * .12, -3.0), (tx - .26 + (b % 3) * .13, hy - 2.45 - (b // 3) * .12, 3.0), .1, .1, FLAT, dim(RUST, .85 + .08 * (b % 3)), C(.70, .42, .27))
    for dz in (-1.6, 1.6): g.box((tx, hy - 2.78, dz), (.5, .42, .08), 0, FLAT, C(.85, .85, .80))   # 吊带绕的那一圈
    # 平衡臂 + 配重 + 卷扬机
    cl = -15.0
    for zc in (-.9, .9): g.beam((-1.0, 1.0, zc), (cl, 1.0, zc), .3, .55, FLAT, CRN, CRND)
    for x in np.arange(-2.0, cl, -2.0): g.beam((x, 1.2, -.9), (x, 1.2, .9), .08, .08, FLAT, CRND)
    hz(g, cl + .2, -.8, -1.2, .8, 1.27, C(.42, .44, .46))
    for k in range(4): cube(g, cl + .1 + k * .78, -1.6, -1.35, cl + .82 + k * .78, 1.8, 1.35, C(.78, .78, .76), "SNEWTB", CONCRETE, lo=.72)
    cube(g, -8.0, 1.27, -.7, -5.6, 2.5, .7, C(.30, .32, .36), "SNEWT"); g.tube([(-6.8, 1.9, -.6), (-6.8, 1.9, .6)], .45, C(.55, .57, .60), k=10)
    cube(g, -5.2, 1.27, -.6, -3.4, 2.1, .6, CRN, "SNEWT")
    for zc in (-1.0, 1.0):
        for y in (1.8, 2.3): g.beam((-1.2, y, zc), (cl + .9, y, zc), .04, .04, FLAT, YEL)
    g.beam(ap - V(0, .3, 0), (cl + 1.5, 1.6, 0), .07, .07, FLAT, C(.55, .55, .58))
    # 平衡臂侧面的看板（蓝底白条，不写字）
    for sg in (1, -1): g.face((-4.8 if sg > 0 else -11.8, 2.0, 1.38 * sg), X * sg, 7.0, 1.6, Z * sg, FLAT, BLUEB); g.face((-4.6 if sg > 0 else -11.6, 2.5, 1.41 * sg), X * sg, 6.6, .3, Z * sg, FLAT, C(.95, .95, .95))
    g.prism((cl + .3, 2.2, 0), 8, .2, .1, .3, FLAT, REDL)
    cube(g, 4.0, yb - .55, -.35, 4.8, yb - .05, .35, C(.3, .32, .35), "SNEWT"); g.flat((4.05, yb - .56, -.3), (4.75, yb - .56, -.3), (4.75, yb - .56, .3), (4.05, yb - .56, .3), -UP, FLAT, C(1., .96, .85, .95))
    return g


# ================================================================ 施工区：挡土墙圈 + 泥地 + 土堆 + H 钢桩 + 护栏
def pit(st, dt, rng):
    x0, x1, z0, z1 = PX0, PX1, PZ0, PZ1; t = .3; hw = 1.2
    segs = [((x0, z0), (x1, z0)), ((x1, z0), (x1, z1)), ((x1, z1), (PGX1, z1)), ((PGX0, z1), (x0, z1)), ((x0, z1), (x0, z0))]
    for (ax, az), (bx, bz) in segs:
        a = V(ax, 0, az); b = V(bx, 0, bz); L = float(np.linalg.norm(b - a)); u = (b - a) / L; c = a + u * L / 2
        st.box(c, (L + t, hw, t), yawof(u), CONCRETE, dim(CONCD, .85), CONC)
        st.solid(c, (L + t, hw, .5), yawof(u))
        # 顶上单管护栏 + 虎绳
        for s in np.arange(0, L + .01, 2.0): dt.beam(a + u * s + UP * hw, a + u * s + UP * (hw + 1.0), .05, .05, FLAT, PIPE)
        dt.beam(a + UP * (hw + 1.0), b + UP * (hw + 1.0), .05, .05, FLAT, PIPE); rope(dt, a + UP * (hw + .55), b + UP * (hw + .55), .04)
    # 里侧 H 钢桩（親杭）露头
    for x in np.arange(x0 + 1.2, x1 - .5, 2.4):
        for zz in (z0 + .35,): dt.box((x, 0, zz), (.3, hw + .25, .3), 0, FLAT, C(.36, .38, .42))
    for z in np.arange(z0 + 1.2, z1 - .5, 2.4): dt.box((x1 - .35, 0, z), (.3, hw + .25, .3), 0, FLAT, C(.36, .38, .42))
    # 土堆（低多边形圆锥；水洼在 floor_spec 里）
    for (x, z, r, h) in ((36.0, -24.0, 4.2, 2.4), (30.0, -27.0, 2.6, 1.4), (20.0, -25.0, 3.0, 1.2)):
        st.prism((x, .04, z), 9, r, r * .25, h, SOIL, C(.70, .60, .56), C(.82, .72, .66), rot=rng.uniform(0, 1))
        st.solid((x, 0, z), (r * 1.1, h * .8, r * 1.1))
    # 沉砂槽、敷鉄板
    for k in range(4): plate(st, (PGX0 + 3.0, .06, z1 - 2.0 - k * 3.1), 0)


def plate(g, p, yaw, w=1.5, l=3.0):
    """敷鉄板（3 × 1.5 米）：深灰、边上浅、四角孔"""
    p = np.asarray(p, float); g.box(p, (w * 2 - .04, .04, l - .04), yaw, FLAT, PLATE, top=FLAT, topc=dim(PLATE, 1.08))


# ================================================================ 集装箱办公室（2 层 × 3 间）：窗、门、外走廊、外楼梯、空调
def offices(st, dt, rng, lamps):
    z0, z1 = OZ - UD / 2, OZ + UD / 2
    for lv in range(2):
        y = lv * UH + (.25 if lv == 0 else .25)
        for k in range(3):
            x0 = OX0 + k * UL; x1 = x0 + UL
            cube(st, x0, y, z0, x1, y + UH, z1, CREAM, "NEW" + ("T" if lv == 1 else ""), SIDING, lo=.8, top=C(.70, .72, .74))
            holes = [(.5, 1.0, 1.7, 1.1), (3.2, 1.0, 1.4, 1.1)] if k != 1 else [(.5, 1.0, 1.7, 1.1), (3.6, 0.05, .85, 2.0)]
            st.wall((x0, y, z1), X, Z, UL, UH, SIDING, dim(CREAM, .86), holes=holes, dp=.12, hi=CREAM)
            for i, (hx, hy, hw, hh) in enumerate(holes):
                o = V(x0 + hx, y + hy, z1 - .12)
                if hh > 1.5: atlas.put(dt, "door_home_1", o, X, Z, w=hw, h=hh, e=.02)
                else: atlas.put(dt, "win_curtain_%d" % ((k + lv * 3 + i) % 6), o, X, Z, w=hw, h=hh, e=.7)
                if hh < 1.5:
                    for f in (0, hw / 2 - .02, hw - .04): dt.face(o + V(f, 0, .02), X, .04, hh, Z, FLAT, C(.75, .77, .80))
            # 框：四角柱 + 上下梁（蓝灰）
            for xx in (x0 + .06, x1 - .06):
                dt.box((xx, y, z1 + .02), (.14, UH, .1), 0, FLAT, FRAME)
            dt.box(((x0 + x1) / 2, y, z1 + .02), (UL, .16, .1), 0, FLAT, FRAME); dt.box(((x0 + x1) / 2, y + UH - .21, z1 + .02), (UL, .18, .1), 0, FLAT, FRAME)
        st.solid((OX0 + 1.5 * UL, y, OZ), (3 * UL, UH, UD))
    # 底下垫的混凝土块（集装箱不落地，架在 0.25 米的块上）+ 东端墙上一扇小窗、一块所名牌
    for x in np.linspace(OX0 + .3, OX0 + 3 * UL - .3, 7):
        for z in (z0 + .3, z1 - .3): st.box((x, 0, z), (.45, .25, .45), 0, CONCRETE, C(.66, .66, .64), C(.78, .78, .76))
    xe_ = OX0 + 3 * UL
    for lv in range(2):
        y = lv * UH + .25; o = V(xe_ + .03, y + 1.1, OZ + .5); atlas.put(dt, "win_frost", o, -Z, X, w=1.0, h=.9, e=.3)
        dt.box((xe_ + .03, y + 1.05, OZ), (.06, .05, 1.1), 0, FLAT, C(.75, .77, .80))
    # 南面空调外机
    for k, (x, y) in enumerate(((OX0 + .9, 0), (OX0 + UL + 2.4, 0), (OX0 + 2 * UL + 1.0, 0))): ac(dt, (x, .0, z1 + .4))
    for k, x in enumerate((OX0 + 1.4, OX0 + UL * 2 + 4.6)): ac(dt, (x, UH + .45, z1 + .35), s=.9)
    for y in (.25, UH + .25): st.face((OX0, y, z0), Z, UD, UH, -X, SIDING, dim(CREAM, .78), dim(CREAM, .92))
    # 外走廊（上层门前）+ 外楼梯（东头）
    wy = UH + .25; wz0, wz1 = z1, z1 + 1.1; xe = OX0 + 3 * UL
    cube(st, OX0, wy - .18, wz0, xe + 1.2, wy, wz1, C(.55, .57, .60), "SEWTB", lo=.8, top=C(.62, .64, .66))
    st.solid(((OX0 + xe + 1.2) / 2, wy - .18, (wz0 + wz1) / 2), (xe + 1.2 - OX0, .18, wz1 - wz0))
    for x in np.linspace(OX0 + .1, xe + 1.1, 5): dt.beam((x, 0, wz1 - .05), (x, wy - .18, wz1 - .05), .1, .1, FLAT, FRAME)
    for yy in (.55, 1.1): dt.beam((OX0, wy + yy, wz1 - .03), (xe + 1.2, wy + yy, wz1 - .03), .05, .05, FLAT, FRAME)
    for x in np.arange(OX0 + .1, xe + 1.2, .12 * 9): dt.beam((x, wy, wz1 - .03), (x, wy + 1.1, wz1 - .03), .03, .03, FLAT, FRAME)
    sx0, sx1 = xe + .2, xe + 1.2; za, zb = z0 - 4.6, z1                 # 楼梯沿 −z 方向往下（底在北边）
    nst = 18
    for i in range(nst):
        y = wy * (i + 1) / nst; zz = za + (zb - za) * (i + .5) / nst
        dt.box(((sx0 + sx1) / 2, y - .05, zz), (sx1 - sx0, .05, (zb - za) / nst + .04), 0, FLAT, C(.58, .60, .63))
    for x in (sx0, sx1): dt.beam((x, 0, za), (x, wy, zb), .06, .22, FLAT, FRAME); dt.beam((x, .9, za), (x, wy + .9, zb), .04, .04, FLAT, FRAME)
    st.solid(((sx0 + sx1) / 2, 0, (za + zb) / 2), (zb - za, .05, sx1 - sx0), -pi / 2, h2=wy)
    dt.box((sx1 + .25, 0, zb), (.1, wy + 1.1, .1), 0, FLAT, FRAME)
    # 门灯、标志
    lamps.append((OX0 + UL + 4.0, 2.4, z1 + .6)); dt.box((OX0 + UL + 4.0, 2.25, z1 + .08), (.3, .1, .14), 0, FLAT, WARM)
    lamps.append((OX0 + UL + 4.0, UH + 2.6, z1 + .6)); dt.box((OX0 + UL + 4.0, UH + 2.5, z1 + .08), (.3, .1, .14), 0, FLAT, WARM)
    dt.face((OX0 + UL + .1, UH + .25 + 2.08, z1 + .08), X, 2.6, .36, Z, FLAT, C(.95, .95, .95)); dt.face((OX0 + UL + .15, UH + .25 + 2.12, z1 + .09), X, .28, .28, Z, FLAT, C(.10, .60, .32))
    # 仮設トイレ ×2 + 洗手台
    for k in range(2):
        x = OX0 + 3 * UL + 3.0 + k * 1.15; cube(st, x, 0, z1 - 1.2, x + 1.05, 2.35, z1, C(.25, .50, .82), "SNEWT", lo=.8, top=C(.92, .92, .92))
        dt.face((x + .12, .1, z1 + .03), X, .8, 1.95, Z, FLAT, C(.92, .93, .94)); dt.face((x + .55, 1.0, z1 + .06), X, .12, .08, Z, FLAT, C(.85, .2, .2))
    st.solid((OX0 + 3 * UL + 4.1, 0, z1 - .6), (2.3, 2.35, 1.2))


def ac(g, p, s=1.0):
    """空调外机：白壳、正面圆风扇格栅"""
    p = np.asarray(p, float); g.box(p, (.8 * s, .6 * s, .3 * s), 0, FLAT, C(.84, .85, .84), C(.92, .92, .91))
    g.tube([p + V(-.12 * s, .3 * s, .151 * s), p + V(-.12 * s, .3 * s, .16 * s)], .22 * s, C(.30, .32, .34), k=8)


# ================================================================ 车辆：挖掘机、自卸车（局部：前 +z，原点在地面中心）
def excavator(rng, swing=.5):
    g = G()
    for sx in (-1.05, 1.05):
        cube(g, sx - .32, .12, -1.7, sx + .32, .72, 1.7, TRK, "SNEWT", CORRUG, lo=.8)
        for sz in (-1.7, 1.7): g.tube([(sx - .32, .42, sz), (sx + .32, .42, sz)], .3, TRK, k=8)
        for sz in np.linspace(-1.2, 1.2, 4): g.tube([(sx + .33 * np.sign(sx), .3, sz), (sx + .36 * np.sign(sx), .3, sz)], .12, C(.4, .4, .42), k=6)
    cube(g, -.75, .45, -1.0, .75, .85, 1.0, C(.25, .25, .27), "SNEWT"); g.prism((0, .85, 0), 12, .85, .85, .2, FLAT, C(.3, .3, .32))
    u = G()
    cube(u, -1.2, 1.05, -1.6, 1.2, 1.85, 1.2, EXC, "SNEWT", lo=.85)
    u.tube([(-1.14, 1.55, -1.6), (1.14, 1.55, -1.6)], .5, dim(EXC, .9), k=10)
    cube(u, .05, 1.85, -1.7, 1.2, 2.25, -.2, dim(EXC, .95), "SNEWT"); cube(u, .2, 2.25, -1.1, .4, 2.6, -.9, C(.25, .25, .27), "SNEWT")
    for xx in (-1.15, .9): u.beam((xx, 2.25, -1.5), (xx, 2.25, -.3), .04, .04, FLAT, YEL)
    # 驾驶室（左前）
    cx0, cx1, cz0, cz1 = -1.15, -.15, -.5, 1.15
    cube(u, cx0, 1.85, cz0, cx1, 3.35, cz1, C(.30, .32, .34), "NT", lo=.9)
    for (o, uu, w, n) in (((cx0, 1.85, cz1), X, cx1 - cx0, Z), ((cx0, 1.85, cz0), Z, cz1 - cz0, -X), ((cx1, 1.85, cz1), -Z, cz1 - cz0, X)):
        o = V(*o); u.face(o, uu, w, 1.5, n, FLAT, EXC, EXC); u.face(o + n * .03 + uu * .08 + UP * .35, uu, w - .16, 1.05, n, FLAT, GLASS, C(.30, .40, .50))
    # 大臂 + 小臂 + 铲斗 + 油缸
    b0 = V(.35, 1.7, 1.0); b1 = V(.35, 4.6, 3.6); b2 = V(.35, 1.6, 5.9)
    u.beam(b0, b1, .42, .55, FLAT, EXC, dim(EXC, 1.04)); u.beam(b1, b2, .32, .42, FLAT, EXC)
    u.tube([(.35, 1.4, 1.3), (.35, 3.0, 2.7)], .09, C(.80, .82, .85), k=6); u.tube([(.35, 4.9, 3.0), (.35, 4.2, 5.0)], .08, C(.80, .82, .85), k=6)
    q = b2; u.slab(q + V(-.5, .35, -.2), q + V(.5, .35, -.2), q + V(.5, -.55, .5), q + V(-.5, -.55, .5), FLAT, C(.25, .25, .27), n=V(0, -.5, -1))
    u.slab(q + V(-.5, .35, -.2), q + V(.5, .35, -.2), q + V(.5, .4, .7), q + V(-.5, .4, .7), FLAT, C(.32, .32, .34), n=UP)
    for sx in (-.5, .5): u.slab(q + V(sx, .35, -.2), q + V(sx, .4, .7), q + V(sx, -.55, .5), q + V(sx, -.55, .5), FLAT, C(.28, .28, .30), n=V(sx, 0, 0))
    for k in range(4): u.box(q + V(-.36 + k * .24, -.62, .5), (.1, .1, .2), 0, FLAT, C(.55, .56, .58))
    u.beam(q + V(-.5, .37, -.2), q + V(.5, .37, -.2), .12, .12, FLAT, EXC)
    g.add(u, (0, 0, 0), swing); return g


def dump_truck(rng):
    g = G(); wc = C(.93, .93, .91)
    cube(g, -.45, .55, -3.0, .45, .8, 2.6, C(.18, .18, .2), "SNEWT")
    # 车头
    cube(g, -1.0, .75, 1.5, 1.0, 2.55, 3.0, wc, "NEW", lo=.82, top=wc)
    g.flat((-1.0, 2.55, 1.5), (1.0, 2.55, 1.5), (1.0, 2.55, 2.55), (-1.0, 2.55, 2.55), UP, FLAT, wc)
    g.slab((-1.0, 2.55, 2.55), (1.0, 2.55, 2.55), (1.0, 1.65, 3.0), (-1.0, 1.65, 3.0), FLAT, GLASS, C(.34, .44, .56), n=V(0, .4, 1))
    g.face((-1.0, .75, 3.0), X, 2.0, .9, Z, FLAT, dim(wc, .85), wc)
    for sx in (-1, 1): g.face((sx * 1.03, 1.6, 2.4 if sx > 0 else 1.7), -Z * sx, .7, .75, X * sx, FLAT, GLASS, C(.34, .44, .56))
    for sx in (-1, 1): g.face((sx * 1.03, 1.1, 3.0 if sx > 0 else 1.5), -Z * sx, 1.5, .14, X * sx, FLAT, C(.20, .48, .30))
    g.face((-1.0, 1.1, 3.03), X, 2.0, .14, Z, FLAT, C(.20, .48, .30)); g.face((-.6, .95, 3.06), X, 1.2, .12, Z, FLAT, C(.3, .3, .32))
    cube(g, -1.05, .45, 2.9, 1.05, .75, 3.15, C(.55, .57, .6), "SEWT")
    for sx in (-.82, .82): g.face((sx - .13, .9, 3.06), X, .26, .14, Z, FLAT, E(C(.98, .96, .86), .5))
    # 荷台 + 土
    bz0, bz1 = -3.2, 1.35; by = 1.05
    cube(g, -1.05, by, bz0, 1.05, by + .12, bz1, C(.35, .37, .40), "SNEWTB")
    for (x0, x1, z0, z1, f) in ((-1.05, -.97, bz0, bz1, "W"), (.97, 1.05, bz0, bz1, "E"), (-1.05, 1.05, bz0, bz0 + .08, "N"), (-1.05, 1.05, bz1 - .08, bz1, "S")):
        cube(g, x0, by + .12, z0, x1, by + .75, z1, C(.30, .50, .42), f + "T", lo=.82)
    for x in (-.98, .98): g.face((x, by + .12, bz1 - .1), -Z if x > 0 else Z, bz1 - bz0 - .2, .63, V(-np.sign(x), 0, 0), FLAT, C(.22, .30, .28))
    cube(g, -1.06, by + .75, bz1 - .1, 1.06, by + .95, bz1 + .35, C(.30, .50, .42), "SNEWT")
    g.prism((0, by + .5, (bz0 + bz1) / 2), 8, 1.0, .25, .75, SOIL, C(.72, .62, .55), C(.84, .74, .66), rot=.4)
    for z in (2.15, -1.3, -2.35):
        for sx in (-1, 1): wheel(g, (sx * .82, .45, z), X, .45, .32 if z > 0 else .5)
    return g


# ================================================================ 小件：水泥罐、钢筋堆、模板堆、照明塔、发电机
def silo(g, p):
    p = np.asarray(p, float); r = 1.45; c = C(.88, .89, .90)
    for dx in (-1, 1):
        for dz in (-1, 1): g.beam(p + V(dx * 1.0, 0, dz * 1.0), p + V(dx * .95, 3.4, dz * .95), .16, .16, FLAT, C(.55, .58, .62))
    for y in (1.0, 2.2):
        P = [p + V(a * 1.0, y, b * 1.0) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for i in range(4): g.beam(P[i], P[(i + 1) % 4], .07, .07, FLAT, C(.55, .58, .62))
    g.prism(p + UP * 2.0, 16, .3, r, 1.4, FLAT, dim(c, .7), dim(c, .85), cap=False)
    g.prism(p + UP * 3.4, 16, r, r, 7.0, FLAT, dim(c, .86), c, cap=False)
    g.prism(p + UP * 5.6, 16, r + .02, r + .02, .7, FLAT, BLUEB, cap=False); g.prism(p + UP * 10.4, 16, r, .5, .5, FLAT, c)
    g.prism(p + UP * 10.9, 8, .3, .3, .5, FLAT, C(.5, .5, .52))
    for a in np.linspace(0, 2 * pi, 13)[:-1]: g.beam(p + V(np.cos(a) * r, 10.4, np.sin(a) * r), p + V(np.cos(a) * r, 11.3, np.sin(a) * r), .04, .04, FLAT, YEL)
    g.tube([p + V(np.cos(a) * r, 11.3, np.sin(a) * r) for a in np.linspace(0, 2 * pi, 13)], .025, YEL, k=4)
    for dx in (-.2, .2): g.beam(p + V(dx, 3.2, r + .25), p + V(dx, 11.3, r + .25), .04, .04, FLAT, PIPED)
    g.tube([p + V(0, 2.2, .3), p + V(0, 1.4, .3), p + V(0, 1.2, 1.6)], .12, C(.4, .4, .42), k=6)
    g.solid(p, (3.0, 11.0, 3.0))


def rebar_pile(g, p, yaw, n=14, L=7.0, rng=None):
    p = np.asarray(p, float); c, s = math.cos(yaw), math.sin(yaw); X_ = V(c, 0, -s); Z_ = V(s, 0, c)
    for zz in (-2.2, 0, 2.2): g.box(p + X_ * zz * L / 6, (.22, .14, 1.5), yaw, WOOD, WOODC)
    for b in range(n):
        lay = b // 5; o = p + Z_ * (-.5 + (b % 5) * .24 + lay * .12) + UP * (.18 + lay * .09)
        g.beam(o - X_ * L / 2, o + X_ * L / 2, .07, .07, FLAT, dim(RUST, .85 + .1 * (b % 3)), RUST)


def ply_pile(g, p, yaw, h=1.0, c=PLY):
    p = np.asarray(p, float); g.box(p, (1.0, .12, 1.9), yaw, WOOD, WOODD)
    g.box(p + UP * .12, (.92, h, 1.84), yaw, PLANK_H, dim(c, .8), c, top=FLAT, topc=np.clip(dim(c, 1.06), 0, 1))
    g.solid(p, (1.0, h + .12, 1.9), yaw)


def tarp_pile(g, p, yaw, w=2.4, d=1.6, h=.9):
    """青いブルーシート盖着的一堆：顶面压低一角、颜色有深浅"""
    p = np.asarray(p, float); c = C(.20, .45, .80); cy, sy = math.cos(yaw), math.sin(yaw); X_ = V(cy, 0, -sy); Z_ = V(sy, 0, cy)
    q = lambda a, y, b: p + X_ * a + Z_ * b + UP * y; T = [q(-w / 2 + .1, h, -d / 2 + .1), q(w / 2 - .1, h * .8, -d / 2 + .1), q(w / 2 - .1, h * .9, d / 2 - .1), q(-w / 2 + .1, h * 1.05, d / 2 - .1)]
    B = [q(-w / 2, 0, -d / 2), q(w / 2, 0, -d / 2), q(w / 2, 0, d / 2), q(-w / 2, 0, d / 2)]
    for i in range(4): g.slab(B[i], B[(i + 1) % 4], T[(i + 1) % 4], T[i], FLAT, dim(c, .72), c, n=(B[i] + B[(i + 1) % 4]) / 2 - p)
    g.slab(T[0], T[1], T[2], T[3], FLAT, np.clip(dim(c, 1.12), 0, 1), n=UP)
    for k in (-1, 1): g.box(q(k * w * .3, h, 0), (.25, .12, .16), yaw, FLAT, C(.6, .6, .6))


def floodlight(st, dt, p, lamps, face=0.0):
    p = np.asarray(p, float); st.prism(p, 8, .14, .1, 9.0, FLAT, C(.62, .65, .70)); st.box(p, (1.0, .5, 1.0), 0, CONCRETE, C(.7, .7, .7))
    cy, sy = math.cos(face), math.sin(face); X_ = V(cy, 0, -sy); Z_ = V(sy, 0, cy)
    dt.beam(p + UP * 8.9 - X_ * 1.1, p + UP * 8.9 + X_ * 1.1, .1, .1, FLAT, C(.55, .58, .62))
    for k in (-.75, 0, .75):
        q = p + UP * 8.6 + X_ * k + Z_ * .2; dt.box(q, (.55, .45, .25), face, FLAT, C(.3, .32, .35)); dt.face(q - X_ * .23 + Z_ * .13 + UP * .05, X_, .46, .35, Z_, FLAT, C(1., .95, .82, .95))
    lamps.append(tuple(p + UP * 8.6 + Z_ * .5)); st.solid(p, (1.0, 9.0, 1.0))


def generator(g, p, yaw):
    p = np.asarray(p, float); g.box(p, (2.6, 1.4, 1.1), yaw, FLAT, C(.25, .48, .70), C(.30, .55, .78), top=FLAT, topc=C(.34, .60, .82))
    g.box(p + UP * 1.4, (.12, .5, .12), yaw, FLAT, C(.3, .3, .32)); g.solid(p, (2.6, 1.4, 1.1), yaw)


def hoist(st, dt, lamps):
    """工事用エレベーター（ロングスパン）：东面贴楼的格构立柱 + 笼子停在 3 层"""
    x, z = BX1 + 1.4, -21.0; top = FH * 7 + 1.0
    for dx, dz in ((-.4, -.4), (.4, -.4), (.4, .4), (-.4, .4)): st.beam((x + dx, 0, z + dz), (x + dx, top, z + dz), .1, .1, FLAT, C(.62, .65, .70))
    for y in np.arange(1.0, top, 1.5):
        dt.beam((x - .4, y, z - .4), (x - .4, y + 1.5, z + .4), .04, .04, FLAT, PIPED); dt.beam((x + .4, y, z + .4), (x + .4, y + 1.5, z - .4), .04, .04, FLAT, PIPED)
    for f in range(1, 7): dt.beam((x - .4, f * FH, z), (BX1 + .35, f * FH, z), .1, .1, FLAT, PIPE)
    cy = FH * 2; cx0 = x + .5
    cube(st, cx0, cy, z - 1.4, cx0 + 1.7, cy + 2.3, z + 1.4, C(.92, .78, .18), "SNEWT", lo=.85)
    dt.face((cx0 + 1.73, cy + 1.0, z + 1.2), -Z, 2.4, 1.0, X, FLAT, C(.30, .32, .34)); dt.face((cx0 + 1.76, cy + .1, z + 1.3), -Z, 2.6, .35, X, HAZARD, C(1, 1, 1))
    cube(st, x - 1.2, 0, z - 1.6, x + 2.6, .25, z + 1.6, C(.6, .6, .62), "SNEWT")
    dt.prism((x, top, z), 8, .1, .06, .2, FLAT, REDL)


def mixer(rng):
    """生コン車（ミキサー車）：白车头、斜置的搅拌罐（白 + 橙色螺旋带）"""
    g = G(); wc = C(.93, .93, .91)
    cube(g, -.45, .55, -3.4, .45, .8, 2.6, C(.18, .18, .2), "SNEWT")
    cube(g, -1.05, .75, 1.4, 1.05, 2.6, 3.0, wc, "NEW", lo=.82)
    g.face((-1.05, .75, 3.0), X, 2.1, .95, Z, FLAT, dim(wc, .85), wc); g.slab((-1.05, 1.7, 3.0), (1.05, 1.7, 3.0), (1.05, 2.6, 2.6), (-1.05, 2.6, 2.6), FLAT, GLASS, C(.34, .44, .56), n=V(0, .4, 1))
    g.flat((-1.05, 2.6, 1.4), (1.05, 2.6, 1.4), (1.05, 2.6, 2.6), (-1.05, 2.6, 2.6), UP, FLAT, wc)
    for sx in (-1, 1): g.face((sx * 1.08, 1.65, 2.6 if sx > 0 else 1.8), -Z * sx, .8, .7, X * sx, FLAT, GLASS, C(.34, .44, .56)); g.face((sx * 1.08, 1.15, 3.0 if sx > 0 else 1.4), -Z * sx, 1.6, .16, X * sx, FLAT, ORANGE)
    for sx in (-.82, .82): g.face((sx - .13, .95, 3.03), X, .26, .14, Z, FLAT, E(C(.98, .96, .86), .5))
    P = [V(0, 1.75, -3.3), V(0, 1.95, -2.4), V(0, 2.25, -.6), V(0, 2.45, .6), V(0, 2.55, 1.1)]; R = [.45, 1.05, 1.2, .9, .4]
    g.tube(P, R, wc, k=12)
    for t in np.linspace(.1, .85, 6): q = P[0] + (P[3] - P[0]) * t; g.tube([q + V(0, 0, -.12), q + V(0, 0, .12)], float(np.interp(t, [0, .25, .7, .9], [.5, 1.08, 1.22, .95])), ORANGE, k=12)
    cube(g, -.5, .8, 1.0, .5, 2.2, 1.35, C(.6, .62, .65), "SEWT")
    g.tube([V(0, 1.7, -3.4), V(0, 1.2, -3.9), V(.3, .9, -4.1)], .2, C(.55, .57, .6), k=6)
    for z in (2.15, -1.6, -2.65):
        for sx in (-1, 1): wheel(g, (sx * .85, .45, z), X, .45, .32 if z > 0 else .5)
    return g


def arrowboard(g, p, yaw, flip=False):
    """LED 矢印板：黑底、黄色箭头（自发光）、两角红灯"""
    p = np.asarray(p, float); cy, sy = math.cos(yaw), math.sin(yaw); X_ = V(cy, 0, -sy); Z_ = V(sy, 0, cy)
    for k in (-.55, .55): g.beam(p + X_ * k, p + X_ * k + UP * 1.0, .06, .06, FLAT, C(.3, .3, .32))
    g.box(p, (1.6, .08, .5), yaw, FLAT, C(.3, .3, .32)); o = p + UP * 1.0 - X_ * .75 + Z_ * .04
    g.box(p + UP * 1.0, (1.5, 1.0, .06), yaw, FLAT, C(.12, .12, .14)); a = C(1., .78, .12, .95); f = lambda x, y: o + X_ * ((1.5 - x) if flip else x) + UP * y + Z_ * .02
    for i in range(5): c = f(.25 + i * .14, .5); g.slab(c + UP * .06, c + UP * .06 + X_ * .08, c - UP * .06 + X_ * .08, c - UP * .06, FLAT, a, n=Z_)
    g.slab(f(1.0, .78), f(1.32, .5), f(1.32, .5), f(1.0, .22), FLAT, a, n=Z_)
    for x in (.12, 1.38): g.slab(f(x - .05, .9), f(x + .05, .9), f(x + .05, .8), f(x - .05, .8), FLAT, REDL, n=Z_)


# ================================================================ 鉄筋加工場（单坡棚）、休憩所帐篷、産廃コンテナ、H 钢堆
def shed(st, dt, p, w=10.0, d=6.0, hf=3.7, hb=3.2):
    """单坡铁皮棚：H 钢柱 6 根、前高后低、浅蓝灰波纹板顶 + 檐口板；下面加工台、弯筋机、成品筋"""
    p = np.asarray(p, float); x0, x1, z0, z1 = p[0] - w / 2, p[0] + w / 2, p[2] - d / 2, p[2] + d / 2; rc = C(.66, .75, .84)
    for x in (x0 + .15, p[0], x1 - .15):
        for z, h in ((z0 + .15, hb), (z1 - .15, hf)): st.box((x, 0, z), (.2, h, .2), 0, FLAT, C(.42, .46, .52), C(.50, .54, .60))
    for z, h in ((z0 + .15, hb), (z1 - .15, hf)): st.box((p[0], h - .3, z), (w, .3, .3), 0, FLAT, C(.42, .46, .52))
    a, b, c_, e = V(x0 - .3, hb + .05, z0 - .4), V(x1 + .3, hb + .05, z0 - .4), V(x1 + .3, hf + .05, z1 + .4), V(x0 - .3, hf + .05, z1 + .4)
    st.slab(e, c_, b, a, CORRUG, dim(rc, .9), rc, n=UP); st.slab(a, b, c_, e, FLAT, C(.40, .44, .50), n=-UP)
    st.slab(e, c_, c_ - V(0, .25, 0), e - V(0, .25, 0), FLAT, C(.94, .94, .93), n=Z); st.slab(a, b, b - V(0, .2, 0), a - V(0, .2, 0), FLAT, C(.80, .82, .84), n=-Z)
    for x, sg in ((x0 - .3, -1), (x1 + .3, 1)): st.slab(V(x, hb + .05, z0 - .4), V(x, hf + .05, z1 + .4), V(x, hf - .2, z1 + .4), V(x, hb - .15, z0 - .4), FLAT, C(.86, .88, .90), n=V(sg, 0, 0))
    st.solid((p[0], hb - .1, p[2]), (d + .8, .2, w + .6), -pi / 2, h2=hf - hb + .2)
    # 两张加工台（钢架 + 木台面）+ 台上直筋 + 弯筋机 + 成品箍筋堆
    for k, x in enumerate((x0 + 2.8, x1 - 3.0)):
        dt.box((x, .78, p[2] + .3), (3.8, .08, 1.0), 0, WOOD, WOODC)
        for dx in (-1.7, 1.7):
            for dz in (-.4, .4): dt.box((x + dx, 0, p[2] + .3 + dz), (.08, .78, .08), 0, FLAT, C(.35, .37, .40))
        for b in range(6): dt.beam((x - 1.8, .9, p[2] + .05 + b * .1), (x + 1.8, .9, p[2] + .05 + b * .1), .04, .04, FLAT, RUST)
    cube(dt, p[0] - .6, 0, p[2] - 1.9, p[0] + .6, .9, p[2] - 1.1, C(.20, .52, .36), "SNEWT", lo=.8); dt.prism((p[0], .9, p[2] - 1.5), 8, .3, .3, .06, FLAT, C(.6, .62, .65))
    for k in range(5): dt.tube([(x0 + 1.0 + k * .12, .05, z0 + 1.0), (x0 + 1.0 + k * .12, .05, z0 + 1.6), (x0 + 1.6 + k * .12, .05, z0 + 1.6)], .03, RUST, k=4)
    dt.box((x1 - 1.2, 2.3, z1 - .15), (1.8, .6, .04), 0, FLAT, C(.95, .95, .94)); dt.face((x1 - 2.05, 2.4, z1 - .10), X, .5, .4, Z, FLAT, C(.10, .60, .32))
    for x in (x0 + 2.5, x1 - 2.5): dt.box((x, hf - .45, z1 - .6), (1.4, .08, .16), 0, FLAT, C(1., .97, .88, .9))


def tent(st, dt, p, w=5.4, d=3.6):
    """休憩所：白腿两跨帐篷，蓝白条纹的人字顶；下面长桌、长凳、保冷水桶、红色烟灰桶"""
    p = np.asarray(p, float); x0, x1, z0, z1 = p[0] - w / 2, p[0] + w / 2, p[2] - d / 2, p[2] + d / 2; he, hr = 2.3, 3.0
    for x in (x0, p[0], x1):
        for z in (z0, z1): st.box((x, 0, z), (.07, he, .07), 0, FLAT, C(.90, .91, .92))
    n = 6
    for i in range(n):
        xa, xb = x0 - .15 + (w + .3) * i / n, x0 - .15 + (w + .3) * (i + 1) / n; c = C(.20, .44, .80) if i % 2 == 0 else C(.95, .95, .94)
        for za, sg in ((z0 - .2, -1), (z1 + .2, 1)):
            st.slab(V(xa, he, za), V(xb, he, za), V(xb, hr, p[2]), V(xa, hr, p[2]), FLAT, dim(c, .9), c, n=V(0, 1, sg))
            st.slab(V(xa, he, za), V(xb, he, za), V(xb, hr, p[2]), V(xa, hr, p[2]), FLAT, dim(c, .55), n=V(0, -1, -sg))
            dt.slab(V(xa, he, za), V(xb, he, za), V(xb, he - .22, za), V(xa, he - .22, za), FLAT, c, n=V(0, 0, sg))
    for x, sg in ((x0 - .15, -1), (x1 + .15, 1)): st.slab(V(x, he, z0 - .2), V(x, he, z1 + .2), V(x, hr, p[2]), V(x, hr, p[2]), FLAT, C(.88, .90, .93), n=V(sg, 0, 0))
    dt.box((p[0], .7, p[2]), (3.6, .05, .8), 0, FLAT, C(.90, .90, .88))
    for dx in (-1.6, 1.6): dt.box((p[0] + dx, 0, p[2]), (.06, .7, .7), 0, FLAT, C(.45, .47, .50))
    for dz in (-.85, .85): dt.box((p[0], .42, p[2] + dz), (3.4, .05, .3), 0, FLAT, C(.20, .44, .80)); dt.box((p[0], 0, p[2] + dz), (3.2, .42, .06), 0, FLAT, C(.45, .47, .50))
    dt.prism((p[0] - 1.0, .75, p[2]), 8, .16, .16, .4, FLAT, C(.20, .44, .80), C(.30, .55, .88)); dt.prism((x1 - .4, 0, z1 - .4), 8, .16, .16, .7, FLAT, C(.82, .20, .16))
    dt.prism((p[0] + .8, .75, p[2] + .1), 6, .05, .05, .2, FLAT, C(.95, .95, .94)); dt.prism((p[0] + 1.0, .75, p[2] - .1), 6, .05, .05, .2, FLAT, C(.95, .95, .94))
    dt.box((x0 + .6, he - .65, z0 + .1), (1.1, .7, .05), 0, FLAT, C(.96, .96, .95)); dt.face((x0 + .1, he - .25, z0 + .13), X, 1.0, .15, Z, FLAT, C(.20, .44, .80))
    for r in range(3): dt.face((x0 + .15, he - .45 - r * .1, z0 + .13), X, .8, .04, Z, FLAT, C(.35, .38, .42))


def skip(st, dt, p, yaw, c, rng):
    """産廃コンテナ（オープントップ）：外壁斜一点、上沿加强、里面暗、装着木屑 / 石膏板 / 铁管"""
    p = np.asarray(p, float); L, W, H = 4.0, 2.1, 1.35; cy, sy = math.cos(yaw), math.sin(yaw); X_ = V(cy, 0, -sy); Z_ = V(sy, 0, cy); q = lambda a, y, b: p + X_ * a + Z_ * b + UP * y
    B = [q(-L / 2 + .25, .15, -W / 2), q(L / 2 - .25, .15, -W / 2), q(L / 2 - .25, .15, W / 2), q(-L / 2 + .25, .15, W / 2)]; T = [q(-L / 2, H, -W / 2 - .05), q(L / 2, H, -W / 2 - .05), q(L / 2, H, W / 2 + .05), q(-L / 2, H, W / 2 + .05)]
    for i in range(4):
        j = (i + 1) % 4; m = (B[i] + B[j]) / 2 - p; m[1] = 0
        st.slab(B[i], B[j], T[j], T[i], FLAT, dim(c, .78), c, n=m); st.slab(B[i] + UP * .08 - m * .02, B[j] + UP * .08 - m * .02, T[j] - m * .02, T[i] - m * .02, FLAT, dim(c, .42), dim(c, .6), n=-m)
        dt.slab(T[i] - UP * .12 + m * .01, T[j] - UP * .12 + m * .01, T[j] + m * .01, T[i] + m * .01, FLAT, np.clip(dim(c, 1.12), 0, 1), n=m)
    st.box(q(0, 0, 0), (L - .3, .15, W - .2), yaw, FLAT, C(.25, .25, .27))
    st.flat(q(-L / 2 + .4, .9, -W / 2 + .2), q(L / 2 - .4, .9, -W / 2 + .2), q(L / 2 - .4, .9, W / 2 - .2), q(-L / 2 + .4, .9, W / 2 - .2), UP, FLAT, C(.50, .45, .40))
    for k in range(7):
        a = rng.uniform(-1.3, 1.3); b = rng.uniform(-.6, .6); cc = [C(.86, .84, .80), WOODC, C(.62, .64, .66), C(.92, .92, .90)][k % 4]
        dt.box(q(a, .9, b), (rng.uniform(.6, 1.4), rng.uniform(.1, .3), rng.uniform(.3, .7)), yaw + rng.uniform(-.6, .6), FLAT, dim(cc, .8), cc)
    for sg in (-1, 1): dt.box(q(sg * (L / 2 - .02), .5, 0), (.05, .5, .3), yaw, FLAT, C(.94, .94, .93))
    for sg in (-1, 1):                          # 长边的竖肋
        for a in (-1.2, 0, 1.2): dt.box(q(a, .15, sg * (W / 2 + .03)), (.12, H - .2, .08), yaw, FLAT, dim(c, .86), np.clip(dim(c, 1.08), 0, 1))
    st.solid(q(0, 0, 0), (L, H, W), yaw)


def hsteel_pile(dt, p, yaw, n=6, L=8.0):
    """H 形钢（H-300）一垛：三根枕木上两层，蓝灰防锈漆、端头浅"""
    p = np.asarray(p, float); cy, sy = math.cos(yaw), math.sin(yaw); X_ = V(cy, 0, -sy); Z_ = V(sy, 0, cy); c = C(.40, .46, .56)
    for a in (-L * .35, 0, L * .35): dt.box(p + X_ * a, (.2, .15, 2.4), yaw, WOOD, WOODC)
    for k in range(n):
        lay = k // 3; o = p + Z_ * (-.75 + (k % 3) * .75) + UP * (.15 + lay * .32); e = X_ * L / 2
        for y in (0, .28): dt.beam(o - e + UP * (y + .01), o + e + UP * (y + .01), .3, .02, FLAT, c, dim(c, 1.1))
        dt.beam(o - e + UP * .15, o + e + UP * .15, .02, .27, FLAT, dim(c, .8))
    dt.solid(p, (L, .8, 2.4), yaw)


# ================================================================ 场地地面：碎石压实地 + 敷鉄板车道
def floor_spec():
    """场地这张地：(矩形, 高, 层号, 颜色, 嵌在里面的色块)。碎石地、压实的车道、车轮印、泥地、水洼拼成一张面，不再一层压一层隔 1.5 / 2.5 厘米（SCN-11）。
       bake_up 按高度图把埋在坡下的那部分挖掉再画"""
    t = .15; h = lambda q, c: (*q, (ASPHALT, c)); lane = C(.66, .64, .61); rut = C(.56, .55, .53)
    return ((-HX + .1, -HZ + .1, HX - .1, HZ - .1), .08, ASPHALT, SITE, [
        h((GX0 - 2.6, 1.0, GX1 + 2.6, HZ - .4), lane), h((GX1 + 2.6, 2.6, 30.0, 6.6), lane), h((-40.0, -9.5, -8.0, 7.5), C(.72, .67, .60)), h((-2.0, -14.0, 14.0, -1.5), C(.70, .67, .63)),      # 压实的车道（比场地深一点、偏冷）、材料区的砂石地
        *[h((x - .3, -6, x + .3, HZ - 1), rut) for x in (GX0 - 1.2, GX1 + 1.2)],                                                                                   # 车轮印
        h((PX0 + t, PZ0 + t, PX1 - t, PZ1 - t), MUD), *[(x, z, x + w, z + d, (FLAT, C(.30, .34, .40))) for x, z, w, d in ((22.0, -14.0, 3.2, 2.0), (34.0, -10.0, 2.0, 1.4))],      # 施工区泥地、水洼
        (OX0 + 3 * UL + .2, OZ - UD / 2 - 5.2, OX0 + 3 * UL + 1.2, OZ - UD / 2 - 4.6, (FLAT, C(.6, .6, .62)))])                                                    # 办公室外楼梯脚下的垫板


def ground(st, dt, rng):
    st.solid((0, 0, 0), (2 * HX - .2, .08, 2 * HZ - .2))      # 场地面比地形高 8 厘米（不然两张面咬着闪），脚踩在场地面上
    for k in range(10): plate(st, ((GX0 + GX1) / 2, .10, HZ - 1.6 - k * 3.05), 0)
    for k in range(6): plate(st, (GX1 + 2.0 + k * 3.05, .10, 4.6), pi / 2)


def build(seed=0):
    rng = np.random.default_rng(seed + 7); st = G(); dt = G(); lamps = []
    ground(st, dt, rng); hoarding(st, dt, rng); gate(st, dt, lamps)
    building(st, dt, rng, lamps); scaffold(st, dt); crane(st, dt, lamps); pit(st, dt, rng); offices(st, dt, rng, lamps)
    st.add(excavator(rng, -.6), (33.0, .05, -20.0), 2.6); st.solids.append([33.0, 0, -20.0, 2.8, 2.5, 4.0, 2.6, 2.5])
    st.add(dump_truck(rng), (23.0, .05, 10.0), pi * .85); st.solids.append([23.0, 0, 10.0, 2.2, 2.6, 6.4, pi * .85, 2.6])
    silo(st, (-2.5, .03, -6.0)); pass
    for k, (x, z, yw) in enumerate(((-20.0, -3.0, 0.0), (-28.0, -3.5, 0.0), (-36.0, -3.0, .1))): rebar_pile(dt, (x, .03, z), yw, n=14 if k else 10); dt.solid((x, 0, z), (7.0, .5, 1.6), yw)
    for k, (x, z) in enumerate(((-14.0, 3.0), (-12.6, 3.0), (-11.2, 3.0), (-36.0, 5.0))): ply_pile(dt, (x, .03, z), 0.0, h=.6 + .25 * (k % 3), c=PLY if k != 2 else C(.80, .72, .50))
    tarp_pile(dt, (-26.0, .03, 5.5), .2); tarp_pile(dt, (-6.0, .03, 14.0), -.4, 2.0, 1.4, .7)
    for x in (-20.5, -19.2):
        for z in (4.0, 5.2): dt.box((x, .03, z), (1.1, .14, 1.1), 0, WOOD, WOODC); dt.box((x, .17, z), (1.0, .7, 1.0), 0, FLAT, C(.85, .84, .82), C(.94, .93, .91))
    generator(dt, (-6.0, .03, -5.5), pi / 2)
    floodlight(st, dt, (-4.0, .03, 10.0), lamps, -2.4); floodlight(st, dt, (40.0, .03, 12.0), lamps, 2.4); floodlight(st, dt, (12.0, .03, -32.0), lamps, -.3)
    for p in ((14.0, 0, 6.0), (14.8, 0, 6.6), (27.6, 0, 2.2), (20.4, 0, 2.2), (-9.0, 0, -8.0)): cone(dt, p)
    hoist(st, dt, lamps); st.add(mixer(rng), (9.0, .05, -7.0), .15); st.solids.append([9.0, 0, -7.0, 2.2, 3.0, 7.0, .15, 3.0])
    shed(st, dt, (-31.0, 0, 14.0)); tent(st, dt, (-11.0, 0, 12.5))
    skip(st, dt, (31.0, .03, 27.5), 0.0, C(.22, .48, .78), rng); skip(st, dt, (36.6, .03, 27.2), .08, C(.30, .58, .40), rng)
    hsteel_pile(dt, (20.0, .03, 27.0), 0.0)
    arrowboard(dt, (GX1 + 8.0, 0, HZ + 2.4), 0.0, flip=True)
    top = crane_top()
    return {"size": (90.0, 70.0), "static": st, "detail": dt, "floor": floor_spec(),
            "anim": [{"type": "spin", "g": top, "pivot": (CRX, CRY, CRZ), "axis": (0.0, 1.0, 0.0), "rpm": 0.3}],
            "lamps": lamps}


CAMS = {
    "far": ((105, 62, 115), (-2, 14, -6), 46),
    "front": ((10, 1.6, 52), (6, 5, 20), 62),
    "gate": ((-6, 1.6, 41), (2, 1.6, 34), 58),
    "inside": ((8, 1.6, 22), (-18, 7, -12), 66),
    "crane": ((60, 20, 30), (6, 40, -20), 55),
    "top": ((0, 160, 60), (0, 0, 0), 45),
    "back": ((-70, 40, -80), (-5, 12, -10), 50),
    "office": ((-20, 1.6, 40), (-30, 3, 26), 60),
    "pit": ((14, 6, 12), (32, 0, -18), 60),
    "cab": ((22, 52, 2), (4, 49, -20), 50),
    "exc": ((24, 3.5, -8), (33, 1.5, -20), 55),
    "truck": ((15, 2.2, 17), (20, 1.2, 4), 60),
    "deck": ((-2, 21, -2), (-22, 18, -22), 60),
    "gatein": ((5, 1.6, 45), (6, 1.4, 28), 62),
    "yard": ((-6, 1.6, 30), (-30, 2, 12), 62),
    "east": ((30, 1.6, 30), (25, 2, 20), 64),
    "mid": ((70, 30, 70), (-8, 10, -10), 42),
    "pillar": ((-3, 1.6, 40), (5, 1.2, 30), 60),
    "offend": ((-14, 1.8, 30), (-26, 2.2, 24), 60),
}

if __name__ == "__main__":
    from lab import shoot
    import time
    t = time.time(); d = build(); q, y, l, c, m = d["floor"]; FL.floor(d["static"], q, y, l, c, m); print("build %.1fs" % (time.time() - t))
    top = d["anim"][0]["g"]
    print("tris static %d detail %d top %d  solids %d/%d lamps %d" % (tris(d["static"]), tris(d["detail"]), tris(top), len(d["static"].solids), len(d["detail"].solids), len(d["lamps"])))
    args = sys.argv[1:]; night = 0.0; gl = False; yaw = .9; tag = ""; sun = (.52, .70, .40); ex = ()
    for a in list(args):
        if a.startswith("night"): night = 1.0; args.remove(a); tag = "n"; sun = (.02, -1.0, .02); ex = ("--lab-shadow=0.10,0.12,0.22",)
        if a == "gl": gl = True; args.remove(a)
        if a.startswith("yaw="): yaw = float(a[4:]); args.remove(a)
    cams = [(k + tag, *CAMS[k]) for k in (args or ["far", "front", "inside"])]
    shoot("cu_site", {"st": d["static"], "dt": d["detail"], "top": top}, [("st", 0, 0, 0, 0, 1), ("dt", 0, 0, 0, 0, 1), ("top", CRX, CRY, CRZ, yaw, 1)], cams, gl=gl, night=night, sun=sun, extra=ex)
