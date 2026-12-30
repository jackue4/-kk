"""CU-01 大件 approach：城东外圈大道（高台 y 15.42）→ 红色悬索桥西端（世界 x 1075）的引桥。世界坐标件：主控按 (0, 0, 0)、yaw 0 摆。
   线形：桥轴线 z = -240.5 直线；纵断面和桥共用 bridge.road_yw（城边 977 起竖曲线 → 7.5% 下坡 → 湾岸线底下凹曲线最低 12.4 → 2.5% 上坡进桥）。
   横断面和桥面一模一样（bridge.deck_prof：车行道 ±9.5、防撞墙、人行道 9.9~12.0、橙红栏杆、檐口 LED），接缝处对齐。
   结构：桥台（城边草坡顶 x 976.5~981.5，带竖槽的清水混凝土墙）+ 三排双柱墩（P1 草坡脚 x 997.5、P2 步道西排棕榈花坛 x 1024、P3 海堤外 x 1064）
         + 西端过渡墩（在 bridge.py，x 1074~1078，墩顶加两块垫石托引桥梁端）；上部两根橙红钢箱梁（z = ±6.4，梁底在桥面下 2.15 米）。
   步道（x 1000~1060）上人南北走：梁底净空 ≥ 4.2 米；墩柱只落在花坛 / 草坡 / 海里，中间人流线（x ≈ 1035）不挡；桥底一排暖光筒灯照步道。
   湾岸线从 x ≈ 1035 头上跨过（梁底 17.92），这里引桥路面 ≤ 12.73（净空 ≥ 5.19）；灯杆躲开湾岸线。
   road_profile()：给主控铺车道用的纵断面（城里一小段 + 引桥 + 桥 + 岛上桥尾）。"""
import os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); UP_DIR = os.path.abspath(HERE + "/..")
sys.path.insert(0, HERE); sys.path.insert(0, os.path.abspath(os.path.join(HERE, "..", "..", "city_machi")))
from kit import *
import viaduct as VD
import bridge as BR
import flush as FL

X0W, X1W = 976.5, 1075.0                  # 引桥起止（世界）
XA0, XA1 = X0W - BR.BX, X1W - BR.BX       # 局部（桥的局部坐标：x 减 1225、y 减 6、z 减 -240.5）
XABUT = 981.5 - BR.BX                     # 桥台前墙（钢箱梁从这里起）
PIERS = [997.5, 1024.0, 1064.0]           # 墩（世界 x）
GZ = 6.4                                  # 钢箱梁中心 |z|（也是墩柱位置）
GD = 2.15                                 # 梁底在桥面下多深
BAYSHORE = (1016.0, 1053.0)               # 湾岸线头上跨过的范围（灯杆不放）
GATE_X = XA0 + 4.6                        # 城边桥头方尖灯柱中心（世界 981.1）：前面留 3.5 米前庭，城里人行道上的人从这里拐上桥
RAIL0 = GATE_X + 1.25                     # 栏杆（看得见的 + 碰撞）从灯柱东侧起
WALL_Z = (13.6, 14.0)                     # 前庭外侧矮护墙 |z|（城边 976.5 → 灯柱西侧，挡人不滑下草坡）
BS_LIGHT = (1013.0, 1059.0)               # 湾岸线底下：防撞墙顶的护栏灯（高杆放不下：净空只有 5.2 米）
ORG_S, ORG, CON, CON_W = BR.ORG_S, BR.ORG, BR.CON, BR.CON_W
BULB = BR.BULB
JOINTS = (XA0 + 1.0, XABUT + .3)          # 伸缩缝：城边桥头、桥台后墙（都在前庭那一段）


# ---------------------------------------------------------------- 地面高（out/hmap.bin：4 米一格）
_GD = None
def ground(x, z):
    global _GD
    if _GD is None:
        f = UP_DIR + "/out/hmap.bin"
        _GD = np.frombuffer(open(f, "rb").read()[16:16 + 4 * 1024 * 1024], "<f4").reshape(1024, 1024) if os.path.exists(f) else False
    x = np.asarray(x, float); z = np.asarray(z, float)
    if _GD is False: return np.where(x < 976.5, 15.42, np.where(x < 997, 15.42 + (6.0 - 15.42) * (x - 976.5) / 20.5, np.where(x < 1060, 6.0, 1.8)))
    u = (x + 2048) / 4 - .5; v = (z + 2048) / 4 - .5; i = np.clip(np.floor(u).astype(int), 0, 1022); j = np.clip(np.floor(v).astype(int), 0, 1022); fu = np.clip(u - i, 0, 1); fv = np.clip(v - j, 0, 1)
    return (_GD[j, i] * (1 - fu) + _GD[j, i + 1] * fu) * (1 - fv) + (_GD[j + 1, i] * (1 - fu) + _GD[j + 1, i + 1] * fu) * fv


def ground_lo(x, z, r=2.0):
    return float(np.min([ground(x + a, z + b) for a in (-r, 0, r) for b in (-r, 0, r)]))


# ---------------------------------------------------------------- 给主控：纵断面
def road_profile():
    """{"x": 世界 x（960 → 1356，步长 1 米）, "y": 沿 z = -240.5 中线的路面世界 y, "half": 车行道半宽, "walk": [(x0, x1, 离中线 a, 离中线 b, 面高相对路面)]}
       x ≥ 1352 已经落到岛上主干道 y = 6.0；1340~1352 是贴在岛路上的桥面尾巴（最多高出 0.22）"""
    x = np.arange(960.0, 1356.01, 1.0)
    xe = BR.BX + BR.XE; walk = []
    for a, b, z0, z1, h in ((X0W, xe, 9.9, 12.0, .22),                    # 引桥 + 桥：防撞墙外的人行道
                            (X0W, GATE_X + BR.BX - 1.1, 12.0, WALL_Z[0], .22),  # 城边前庭（从城里人行道拐进来的那块，灯柱西侧）
                            (xe, xe + 4.0, 9.9, BR.HALF, .20),            # 桥尾人行道：顺坡下到岛上滨海步道（6.15）
                            (xe + 4.0, BR.BX + BR.XTAIL, 9.9, BR.HALF, .15)):
        walk += [(a, b, z0, z1, h), (a, b, -z1, -z0, h)]
    return {"x": x, "y": BR.road_yw(x), "half": BR.RW, "walk": walk}


# ---------------------------------------------------------------- 钢箱梁
def girders(g, xs):
    """两根橙红钢箱梁：上宽 4.4、下宽 3.2，梁底桥面下 2.15；两头封板"""
    for zc in (-GZ, GZ):
        prof = [(zc + 2.2, -BR.SLAB), (zc + 1.6, -GD), (zc - 1.6, -GD), (zc - 2.2, -BR.SLAB)]
        BR.loft(g, xs, prof, FLAT, [(ORG_S, dim(ORG_S, .62)), dim(ORG_S, .55), (dim(ORG_S, .62), ORG_S)])
        for x, sg in ((xs[0], -1), (xs[-1], 1)):
            y = float(BR.deck_y(x)); q = [V(x, y + yy, zz) for zz, yy in prof]; g.slab(q[0], q[1], q[2], q[3], FLAT, dim(ORG_S, .7), n=V(sg, 0, 0))


def girder_detail(d, xs):
    """近处：外腹板竖肋（2.5 米）、底板纵向接缝、横隔板（墩位 + 跨中）、桥底筒灯、排水管"""
    yd = lambda x: float(BR.deck_y(x))
    for x in np.arange(xs[0] + 1.25, xs[-1], 2.5):
        y = yd(x)
        for zc, sg in ((-GZ, -1), (GZ, 1)):
            for s2 in (-1, 1):                                                           # 两侧腹板各一道竖肋（朝外）
                a = V(x, y - BR.SLAB - .02, zc + s2 * 2.2); b = V(x, y - GD + .06, zc + s2 * 1.6); o = V(0, 0, s2 * .12)
                d.slab(a, b, b + o, a + o, FLAT, dim(ORG_S, .72), dim(ORG_S, .5), n=V(-1, 0, 0)); d.slab(b, a, a + o, b + o, FLAT, dim(ORG_S, .9), dim(ORG_S, .62), n=V(1, 0, 0))
    for zc in (-GZ, GZ):
        BR.loft(d, xs, [(zc + .55, -GD - .03), (zc + .49, -GD - .03)], FLAT, [dim(ORG_S, .4)]); BR.loft(d, xs, [(zc - .49, -GD - .03), (zc - .55, -GD - .03)], FLAT, [dim(ORG_S, .4)])
    xd = sorted(set([p - BR.BX for p in PIERS] + [(a + b) / 2 - BR.BX for a, b in zip([981.5] + PIERS, PIERS + [1075.0])]))
    for x in xd:                                                                           # 横隔板：两梁之间、翼缘下
        y = yd(x); d.box(V(x, y - 1.75, 0), (.3, .85, 2 * (GZ - 1.9)), 0, FLAT, dim(ORG_S, .7), dim(ORG_S, .85))
        for sg in (-1, 1): d.slab(V(x, y - BR.SLAB - .01, sg * (GZ + 2.2)), V(x, y - BR.SLAB - .01, sg * 13.6), V(x, y - 1.3, sg * (GZ + 2.05)), V(x, y - 1.3, sg * (GZ + 2.05)), FLAT, dim(ORG_S, .6), n=V(-1, 0, 0))
    for x in np.arange(xs[0] + 4.0, xs[-1] - 2, 6.0):                                       # 筒灯（两梁之间、桥面板底）
        y = yd(x) - BR.SLAB - .02; d.box(V(x, y - .14, 0), (.5, .14, .5), 0, FLAT, C(.30, .31, .35), C(.44, .45, .50))
        d.flat(V(x - .18, y - .145, -.18), V(x + .18, y - .145, -.18), V(x + .18, y - .145, .18), V(x - .18, y - .145, .18), -UP, FLAT, C(1.0, .86, .62, 1.0))
    for x in UNDER_X:                                                                       # 悬臂底下的筒灯（人行道正下方，照步道两侧）
        x = x - BR.BX; y = yd(x) - BR.SLAB - .02
        for sz in (-1, 1):
            z = sz * 10.5; d.box(V(x, y - .14, z), (.5, .14, .5), 0, FLAT, C(.30, .31, .35), C(.44, .45, .50))
            d.flat(V(x - .18, y - .145, z - .18), V(x + .18, y - .145, z - .18), V(x + .18, y - .145, z + .18), V(x - .18, y - .145, z + .18), -UP, FLAT, C(1.0, .86, .62, 1.0))
    for zc in (-GZ, GZ):                                                                    # 排水管（梁外侧，沿梁走）
        P = np.stack([xs, BR.deck_y(xs) - BR.SLAB - .35, np.full_like(xs, zc + np.sign(zc) * 2.45)], 1); d.tube(P[::2], .09, VD.PIPE, 6)


# ---------------------------------------------------------------- 墩、桥台
def pier(st, dt, xw, idx):
    """双柱墩（柱在两根钢箱梁正下方）：圆角柱 + 柱头扩大 + 支座；步道上柱脚围一圈石沿花坛，海里落在承台上"""
    x = xw - BR.BX; yb = float(BR.deck_y(x)) - GD; ring = VD.rrect(.75, 1.05, .40, k=3); sea = xw > 1060
    for sz in (-1, 1):
        z = sz * GZ; gl = ground_lo(xw, BR.BZ + z, 1.5) - BR.BY
        foot = -1.0 - BR.BY if sea else gl - .3; top = yb - .62
        e = G(); y0 = (2.7 - BR.BY) if sea else gl + .5
        VD.shaft(e, ring, foot, y0, CONCRETE, dim(CON, .55), dim(CON, .72)); VD.shaft(e, ring, y0, top, CONCRETE, dim(CON, .78), dim(CON, .9))
        e.bevel((0, top, 0), (1.9, .42, 2.5), 0, CONCRETE, dim(CON, .95), .08)
        e.box((0, top + .42, 0), (1.2, .12, 1.7), 0, FLAT, C(.13, .13, .16)); e.box((0, top + .54, 0), (1.35, .06, 1.85), 0, FLAT, BR.STEEL_D, BR.STEEL)
        st.add(e, (x, 0, z)); st.solid((x, foot, z), (1.5, top + .42 - foot, 2.1))
        f = G()                                                                             # 细节：模板缝、编号牌、排水管
        for yy in np.arange(y0 + 1.2, top - .4, 1.5): VD.shaft(f, ring, yy, yy + .04, FLAT, VD.JOINT, VD.JOINT, .012)
        if sz > 0:
            VD.plate(f, V(-.36, y0 + 1.6, -1.05 - .03), V(-1, 0, 0) * -1, V(0, 0, -1), .72, .52, 40 + idx)
            f.tube([(.80, top + .1, -.6), (.80, top - .6, -.6), (.80, y0 + .15, -.6)], .07, VD.PIPE, 6)
        dt.add(f, (x, 0, z))
        if not sea:                                                                         # 柱脚花坛（和步道上的棕榈花坛同一种石沿）
            y = gl + .5 if xw < 1000 else 6.06 - BR.BY; t = y if xw < 1000 else y + .06      # 步道上的花坛沿高出铺装 6 厘米（原来和铺装一样平，SCN-11；碰撞不动）；草嵌在石沿里
            st.box(V(x, y - .5, z), (3.4, .5 + t - y, 3.6), 0, STONEWALL, C(.90, .90, .93)); FL.unlid(st); FL.floor(st, (x - 1.7, z - 1.8, x + 1.7, z + 1.8), t, STONEWALL, C(.98, .98, .98), [(x - 1.4, z - 1.5, x + 1.4, z + 1.5, (GRASS, C(.86, 1, .86)))])
            st.solid((x, y - .5, z), (3.4, .5, 3.6))
    if sea:                                                                                 # 承台（两柱共用，水线以上一截）+ 水线暗带
        y0 = -1.0 - BR.BY; y1 = 2.7 - BR.BY; st.bevel(V(x, y0, 0), (4.2, y1 - y0, 2 * GZ + 3.6), 0, CONCRETE, dim(CON, .78), .12); st.solid((x, y0, 0), (4.2, y1 - y0, 2 * GZ + 3.6))
        dt.box(V(x, 1.5 - BR.BY, 0), (4.28, .5, 2 * GZ + 3.68), 0, FLAT, dim(CON, .38), dim(CON, .48))


def abutment(st, dt):
    """城边桥台：草坡顶上一堵带竖槽的清水混凝土墙（前墙 x 981.5），两侧翼墙顺着草坡，顶上接桥面板"""
    x0, x1 = XA0, XABUT; xc = (x0 + x1) / 2; top = float(BR.deck_y(x1)) - BR.SLAB; bot = 11.6 - BR.BY
    BR.shaft(st, xc, 0, 0, bot, top, x1 - x0, 28.0, x1 - x0, 28.0, flx=6, flz=1, c0=dim(CON, .72), c1=dim(CON, .95), dep=.18, m=.5, cap=False, faces=1 | 4 | 8)
    st.solid((xc, bot, 0), (x1 - x0, top - bot, 28.0))
    for sz in (-1, 1): dt.box(V(x1 - .02, top - .35, sz * 9.7), (.04, .3, .4), 0, FLAT, C(.95, .55, .12, .25))       # 前墙反光片


UNDER_X = (1010.0, 1022.0, 1034.0, 1046.0, 1058.0)                                          # 悬臂筒灯（世界 x，步道上方）


def gateway(st, out):
    """城边桥头一对橙红方尖灯柱（东桥头锚箱灯柱的同款大一号）：从外圈大道往东一眼看到桥的入口。
       灯柱退到 x 980~982（离城边 3.5 米），前面是一块和人行道齐平的前庭：城里人行道上的人从这里往里拐，过灯柱和防撞墙之间 2.3 米的口子上桥"""
    x = GATE_X; y = float(BR.deck_y(x)) + .22
    for sz in (-1, 1):
        z = sz * 13.3; st.bevel(V(x, y, z), (2.2, .6, 2.2), 0, CONCRETE, CON, .08)
        BR.shaft(st, x, z, z, y + .6, y + 8.6, 1.7, 1.7, 1.35, 1.35, flx=1, flz=1, c0=dim(ORG, .95), c1=ORG, dep=.15, m=.6)
        st.bevel(V(x, y + 8.6, z), (1.6, .35, 1.6), 0, FLAT, np.clip(dim(ORG, 1.05), 0, 1), .06)
        st.box(V(x, y + 8.95, z), (.95, .95, .95), 0, FLAT, BULB, BULB); st.box(V(x, y + 9.9, z), (1.45, .25, 1.45), 0, FLAT, dim(ORG, .85), ORG)
        st.prism(V(x, y + 10.15, z), 4, 1.0, .04, 1.2, FLAT, dim(ORG, .9), ORG, rot=np.pi / 4, smooth=False)
        st.box(V(x, y + 3.0, z - sz * .86), (1.1, .9, .06), 0, FLAT, BR.BRONZE, BR.BRONZE)          # 铜牌（朝路）
        st.solid((x, y, z), (2.2, 10.0, 2.2)); out.append((x, y + 9.4, z - sz * 1.2))


def forecourt(st, dt):
    """城边前庭（x 976.5 → 栏杆起点）：人行道一直铺到桥面边（|z| 9.9~14，没有栏杆座台阶），外侧一道矮护墙（清水混凝土 + 橙红扶手）
       到灯柱为止；栏杆在灯柱东侧起头，起头处封一块端板"""
    prof, lay, cols = BR.deck_prof(); k = prof.index((12.0, .22))
    pf = prof[:k] + [(14.0, .22), (14.0, -.62), (14.0, -.76), (14.0, -BR.SLAB), (0, -BR.SLAB)]
    lf = [None, None] + lay[2:k - 1] + [lay[6], lay[13], lay[14], lay[15], lay[16]]; cf = cols[:k - 1] + [cols[6], cols[13], cols[14], cols[15], cols[16]]
    xs = np.unique(np.r_[np.arange(XA0, RAIL0, 2.0), RAIL0]); BR.loft(st, xs, pf, lf, cf, mirror=True); BR.carriage(st, xs, JOINTS)
    y = float(BR.deck_y(XA0)); top = [p for p in pf[:pf.index((14.0, .22)) + 1]]
    for zs in (1, -1):                                                                        # 朝城里的端面
        for (z0, y0), (z1, y1) in zip(top[:-1], top[1:]):
            if abs(z1 - z0) < 1e-6: continue
            st.slab(V(XA0, y - BR.SLAB, zs * z0), V(XA0, y - BR.SLAB, zs * z1), V(XA0, y + y1, zs * z1), V(XA0, y + y0, zs * z0), FLAT, dim(CON, .8), CON, n=V(-1, 0, 0))
    st.slab(V(XA0, y - .76, -14), V(XA0, y - .76, 14), V(XA0, y - .62, 14), V(XA0, y - .62, -14), FLAT, BR.LED, n=V(-1, 0, 0))
    x0, x1 = XA0, GATE_X - 1.1; xm = (x0 + x1) / 2; yw = float(BR.deck_y(xm)) + .22; z0, z1 = WALL_Z
    for sz in (-1, 1):
        zc = sz * (z0 + z1) / 2
        st.bevel(V(xm, yw, zc), (x1 - x0, .95, z1 - z0), 0, CONCRETE, dim(CON, .92), .05)
        st.beam(V(x0, yw + 1.02, zc), V(x1, yw + 1.02, zc), .14, .5, FLAT, np.clip(dim(ORG, 1.05), 0, 1), ORG)
        st.solid((xm, yw - .3, zc), (x1 - x0, 1.6, z1 - z0))
        y = float(BR.deck_y(RAIL0))                                                           # 栏杆座起头的端板（朝前庭）
        dt.slab(V(RAIL0, y + .22, sz * 12.0), V(RAIL0, y + .22, sz * 12.6), V(RAIL0, y + .5, sz * 12.6), V(RAIL0, y + .5, sz * 12.0), FLAT, dim(CON, .85), n=V(-1, 0, 0))
        dt.slab(V(RAIL0, y + .12, sz * 12.6), V(RAIL0, y + .12, sz * 14.0), V(RAIL0, y + .22, sz * 14.0), V(RAIL0, y + .22, sz * 12.6), FLAT, dim(CON, .8), n=V(1, 0, 0))


def barrier_lights(d, out):
    """湾岸线底下（净空只有 5.2 米，立不了高杆）：防撞墙顶每 6 米一盏护栏灯（钢灯盒，朝车道一面发光），
       防撞墙内侧一条暖色 LED 导向带；灯光落在外侧车道中间（|z| 6）"""
    xs = np.arange(BS_LIGHT[0], BS_LIGHT[1] + .1, 6.0) - BR.BX
    for sz in (-1, 1):
        for i, x in enumerate(xs):
            x = float(x) + (3.0 if sz < 0 else 0.0)
            if x + BR.BX > BS_LIGHT[1] + .1: continue
            y = float(BR.deck_y(x)) + .9; z = sz * BR.ZB
            d.box(V(x, y, z), (.6, .2, .3), 0, FLAT, BR.STEEL_D, BR.STEEL)
            zf = z - sz * .155; d.slab(V(x - .26, y + .03, zf), V(x + .26, y + .03, zf), V(x + .26, y + .16, zf), V(x - .26, y + .16, zf), FLAT, C(1.0, .90, .72, 1.0), n=V(0, 0, -sz))
            out.append((x, y + .1, sz * 6.0))
        x0, x1 = BS_LIGHT[0] - BR.BX - 2.0, BS_LIGHT[1] - BR.BX + 4.0; xl = np.unique(np.r_[np.arange(x0, x1, 2.0), x1])
    BR.loft(d, xl, [(BR.RW + .06, .52), (BR.RW + .074, .6)], FLAT, [C(1.0, .80, .50, 1.0)], mirror=True)


def far(xs):
    """远景简模：整段一个闭合断面（桥面 + 檐口 + 两根箱梁）10 米一段、檐口 LED 线；墩 = 柱两个盒；不带碰撞"""
    g = G(); R = BR.SLAB
    prof = [(-14, .5), (14, .5), (14, -.62), (14, -.76), (14, -R), (GZ + 2.2, -R), (GZ + 1.6, -GD), (GZ - 1.6, -GD), (GZ - 2.2, -R), (-GZ + 2.2, -R), (-GZ + 1.6, -GD), (-GZ - 1.6, -GD), (-GZ - 2.2, -R), (-14, -R), (-14, -.76), (-14, -.62), (-14, .5)]
    cols = [C(.44, .45, .50), ORG, BR.LED, ORG, ORG_S, ORG_S, ORG_S, ORG_S, dim(ORG_S, .7), ORG_S, ORG_S, ORG_S, ORG_S, ORG, BR.LED, ORG]
    BR.loft(g, xs, prof, FLAT, cols)      # 檐口 LED 线并在断面里
    for xw in PIERS:
        x = xw - BR.BX; top = float(BR.deck_y(x)) - GD; foot = (-1.0 - BR.BY) if xw > 1060 else ground_lo(xw, BR.BZ, 3) - BR.BY
        for sz in (-1, 1): g.box(V(x, foot, sz * GZ), (1.5, top - foot, 2.1), 0, FLAT, dim(CON, .7), CON)
    xc = (XA0 + XABUT) / 2; g.box(V(xc, 11.6 - BR.BY, 0), (XABUT - XA0, float(BR.deck_y(XABUT)) - 12.5 + BR.BY, 28), 0, FLAT, dim(CON, .7), CON)
    out = G(); out.add(g, (BR.BX, BR.BY, BR.BZ)); return out


def build(seed=0):
    s = G(); d = G(); lamp = []
    xd = np.unique(np.r_[RAIL0, np.arange(XA0 + 8.5, XA1, 2.0), XA1]); BR.deck(s, xd, ()); forecourt(s, d)
    xg = np.unique(np.r_[np.arange(XABUT, XA1, 2.5), XA1]); girders(s, xg); girder_detail(d, xg)
    for i, xw in enumerate(PIERS): pier(s, d, xw, i + 1)
    abutment(s, d); gateway(s, lamp)
    x = XA1 - 1.0; y = float(BR.deck_y(x)) - GD; top = float(BR.deck_y(-149.0)) - 4.35       # 过渡墩顶上托梁端的垫石
    for sz in (-1, 1): s.bevel(V(x, top, sz * GZ), (2.0, y - top - .1, 3.4), 0, CONCRETE, dim(CON, .85), .06); s.solid((x, top, sz * GZ), (2.0, y - top - .1, 3.4))
    BR.railing(d, RAIL0, XA1); BR.joint_teeth(d, JOINTS); barrier_lights(d, lamp)
    for xw, sz in ((979.0, 1), (1003.0, 1), (991.0, -1), (1015.0, -1), (1063.0, -1), (1073.0, 1)):
        if BAYSHORE[0] < xw < BAYSHORE[1]: continue
        BR.lamp_at(d, xw - BR.BX, sz, lamp)
    for sz in (-1, 1):                                                                        # 防撞墙起头：黄黑防撞垫
        y = float(BR.deck_y(XA0)); s.box(V(XA0 - .45, y, sz * BR.ZB), (.9, .9, .44), 0, HAZARD, C(1, 1, 1), top=HAZARD); s.solid((XA0 - .45, y - .2, sz * BR.ZB), (.9, 1.1, .44))
    # 桥底筒灯 / 悬臂筒灯照到步道上的光：登记点放在梁底以下（路面 -2.3）。运行时 city_lamps 用 floor_at(灯 y - 0.5) 找地面，
    # 它会把底在「查询高 + 身高 1.6」以下的盒子都算上；登记在灯具真实高度（路面 -1.3）会找到桥面碰撞盒自己，光就被丢掉了
    for xw in (1004.0, 1022.0, 1040.0, 1058.0):
        lamp.append((xw - BR.BX, float(BR.deck_y(xw - BR.BX)) - 2.3, 0.0))
    for xw in UNDER_X:
        for sz in (-1, 1): lamp.append((xw - BR.BX, float(BR.deck_y(xw - BR.BX)) - 2.3, sz * 10.5))
    xc = np.unique(np.r_[np.arange(XA0, XA1, 2.0), XA1]); BR.solids_deck(s, xc, thick=1.0, rail_x0=RAIL0)
    st = G(); dt = G(); st.add(s, (BR.BX, BR.BY, BR.BZ)); dt.add(d, (BR.BX, BR.BY, BR.BZ))
    lamps = [(x + BR.BX, y + BR.BY, z + BR.BZ) for x, y, z in lamp]
    return {"size": (0.0, 0.0), "static": st, "detail": dt, "anim": [], "lamps": lamps, "far": far(np.unique(np.r_[np.arange(XA0, XA1, 10.0), XA1]))}


def report(r=None):
    r = r or build(); pf = road_profile(); x, y = pf["x"], pf["y"]
    print("引桥 static 三角 %d  detail 三角 %d  far 三角 %d  碰撞 %d  灯 %d" % (tris(r["static"]), tris(r["detail"]), tris(r["far"]), len(r["static"].solids) + len(r["detail"].solids), len(r["lamps"])))
    g = np.gradient(y, x); print("引桥最大坡 %.2f%%（x < 1075）  全线最大坡 %.2f%%" % (100 * np.abs(g[x < 1075]).max(), 100 * np.abs(g).max()))
    ys = BR.road_yw(np.arange(1023.7, 1046.31, .1)); yb = BR.road_yw(np.arange(1027.15, 1042.06, .1)); print("湾岸线下：箱梁底下路面最高 %.2f（净空 %.2f）；翼缘下最高 %.2f" % (yb.max(), 17.918 - yb.max(), ys.max()))
    xp = np.arange(1000, 1060.01, .5); print("步道上方梁底最低 %.2f（净空 %.2f）" % ((BR.road_yw(xp) - GD).min(), (BR.road_yw(xp) - GD).min() - 6.0))
    P = r["static"].arrays()[0]; print("x 范围 %.1f ~ %.1f" % (P[:, 0].min(), P[:, 0].max()))


if __name__ == "__main__":
    report()
