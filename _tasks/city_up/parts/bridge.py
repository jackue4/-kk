"""CU-01 大件 bridge：城东海滨 ↔ 海湾新城人工岛的红色悬索桥（国际橙红）。
   局部坐标：桥沿 x，原点 = 主塔连线中点（世界 BX = 1225，地面 BY = 6，轴线 z = -240.5，和 bake_up PLACE["bridge"] 一致）；横桥向 = z，桥面宽 28（z = ±14）。
   桥面：西端 x = -150（世界 1075，接引桥 approach.py）→ 东端 x = 115（世界 1340 = 岛西沿）；再往东是贴着岛上主干道的桥面尾巴（到世界 1352，不带栏杆 / 灯）。
   纵断面（世界坐标，城里 → 引桥 → 桥 → 岛一条线，road_yw）：全是抛物线竖曲线 + 直坡，竖曲线变坡率 KV（相邻 2 米坡度差 < 0.6%）：
     城边 x 977 y 15.42（平）→ 竖曲线 → 下坡 7.5% → 湾岸线底下的凹曲线（最低 12.4，湾岸线梁底净空 ≥ 5）→ 上坡 2.5% 过西塔 → 跨中凸曲线（顶 16.7）
     → 下坡 12%（从海上铁路 x 1290 头上过，那里桥面只有 0.9 米厚的扁钢箱）→ 凹曲线 → 世界 x 1352 落到岛上主干道 y 6.0。
   横断面（半边，z ≥ 0）：0~9.5 车行道（中央 2.8 米导流带 + 每向两车道，车道中心 3.2 / 6.8）· 9.5~9.9 防撞墙 · 9.9~12.0 人行道 · 12.0~12.6 栏杆座 · 12.6~14 检修带（主缆 / 吊索面 z = ±13.2）。
   主塔 x = ±85：塔柱 y = -10（承台入水）到 TOP（两塔一样高），四段收分 + 竖向凹槽 + 每段檐口；三道横梁 + 桥下承托梁（按各自桥面高）。
   加劲桁架（4.3 米）从西端到东塔前：x 34~58 鱼腹式收成零高，再往东是扁钢箱（桥面板底 -0.9），给海上铁路（轨面 5.4、车顶 9.1、自检包络 9.8）让净空。
   西锚碇在桥面边外侧（z 14.4~25.5，海里）：底座顶和人行道齐平，上面两层锚室，主缆过 x = -122 后外撇到 z = ±18.2 斜插锚室顶；外角方尖桥头塔。
   东端自锚：岛上不放锚室——主缆从东塔鞍座斜下来，外撇到 z = ±15.9，锚进桥面端部两侧的锚箱（世界 x 1329~1338，海里，岛西沿以西）。
   主缆：中跨抛物线（离桥面最低 3 米）；吊索每 8 米一对（中跨 + 西边跨）；夜里：主缆灯环、塔顶 / 塔腰航空灯、栏杆脚灯带、桥边檐 LED 线、塔身泛光、锚箱墙灯。"""
import os, sys
import numpy as np
sys.path[:0] = [os.path.dirname(os.path.abspath(__file__)), os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "city_machi"))]
from kit import *
import flush as FL

BX, BY, BZ = 1225.0, 6.0, -240.5  # 摆放（= bake_up PLACE["bridge"]）：纵断面按世界坐标定，局部 = 世界 − 这个
L2 = 150.0                       # 西端 x = -150（世界 1075）
XE = 114.8                       # 东端桥面结构止于 x = 114.8（世界 1339.8，岛西沿 1340 往东不许有桥的东西）
TX = 85.0                        # 塔中心 x
CZ = 13.2                        # 主缆 / 吊索面 z
HALF = 14.0                      # 桥面半宽
RW = 9.5                         # 车行道半宽（车道中心 ±3.2 / ±6.8）
ZB = 9.71                        # 防撞墙中心 |z|
ZR = 12.3                        # 栏杆 |z|
CAB_R = .45                      # 主缆半径
SAG_LOW = 3.0                    # 跨中主缆离桥面
SLAB = 0.9                       # 桥面板底（相对桥面）：桁架上弦 / 扁钢箱底都从这里起

# ---- 纵断面（世界坐标）：PVI + 抛物线竖曲线。改这里，引桥 / 桥 / 车道（approach.road_profile）一起变
Y_CITY, X_CITY = 15.42, 977.0    # 城边地面、平段止点
G_A, X_SAG = -0.075, 1034.0      # 引桥下坡、湾岸线底下的凹曲线 PVI（湾岸线中线 x ≈ 1034.6）
G_B, G_C = 0.025, -0.12          # 过西塔的上坡、东段下坡（桥 ≤ 12%）
X_END, Y_END = 1352.0, 6.0       # 落到岛上主干道（世界）
KV = 0.00295                     # 竖曲线变坡率（每米坡度变化；0.6% / 2 米 = 0.003）
XTAIL = X_END - BX               # 桥面尾巴止点（局部 127）


def _pvi():
    L0 = abs(G_A) / KV; P0 = (X_CITY + L0 / 2, Y_CITY); L1 = (G_B - G_A) / KV; P1 = (X_SAG, Y_CITY + G_A * (X_SAG - P0[0]))
    L3 = abs(G_C) / KV; P3 = (X_END - L3 / 2, Y_END); x2 = (P3[1] - G_C * P3[0] - P1[1] + G_B * P1[0]) / (G_B - G_C); P2 = (x2, P1[1] + G_B * (x2 - P1[0])); L2_ = (G_B - G_C) / KV
    return [(900.0, Y_CITY, 0.0, 0.0, 0.0), (P0[0], P0[1], L0, 0.0, G_A), (P1[0], P1[1], L1, G_A, G_B), (P2[0], P2[1], L2_, G_B, G_C), (P3[0], P3[1], L3, G_C, 0.0), (1500.0, Y_END, 0.0, 0.0, 0.0)]


PVI = _pvi()


def road_yw(x):
    """世界 x → 沿桥轴线（z = -240.5）的路面世界 y：城里 15.42 平段、引桥、桥、岛上桥尾一条连续线"""
    x = np.asarray(x, float); out = np.interp(x, [v[0] for v in PVI], [v[1] for v in PVI])
    for xp, yp, L, g1, g2 in PVI[1:-1]:
        xs = xp - L / 2; m = (x >= xs) & (x <= xp + L / 2); out = np.where(m, yp + g1 * (x - xp) + (g2 - g1) * (x - xs) ** 2 / (2 * L), out)
    return out


def deck_y(x):
    """局部 x → 桥面局部标高"""
    return road_yw(np.asarray(x, float) + BX) - BY


# ---- 颜色（屏幕色 sRGB；第 4 个 = 自发光）
ORG = C(.86, .27, .16)                       # 国际橙红（受光）
ORG_S = C(.80, .25, .16, .10)                # 桥下 / 背光的橙红：带一点反弹光，不发死
ORG_T = C(.72, .22, .15, .12)                # 桁架
ORG_D = C(.46, .14, .11, .05)                # 凹槽底
ORG_C = C(.86, .27, .16, .14)                # 主缆（夜里微亮，能看出曲线）
ORG_H = C(.80, .25, .15, .10)                # 吊索
CON = C(.82, .81, .78, .05); CON_D = C(.58, .58, .58, .05); CON_W = C(.40, .42, .44)      # 混凝土 / 水线
ASP = C(.44, .45, .50); ASP_D = C(.36, .37, .42)
PAVE = C(.80, .77, .73); PAVE_D = C(.66, .64, .62)
PAINT = C(.96, .96, .94); YEL = C(.98, .74, .12)
STEEL = C(.58, .60, .64); STEEL_D = C(.30, .31, .35)
BULB = C(1.0, .88, .66, 1.0)                 # 暖白灯
LED = C(.70, .90, 1.0, .95)                  # 冷白 LED 线
AVI = C(1.0, .12, .07, 1.0)                  # 航空灯红
FOOT = C(1.0, .80, .52, .9)                  # 栏杆脚灯带

DTOP0 = 4.8                                  # 原设计塔处桥面（塔高按它定，两塔一样高）
TOP = DTOP0 + 75.0                           # 塔顶（塔柱顶）
SAD = TOP + 1.2                              # 鞍座处主缆中心
ANC = 139.5                                  # 西主缆入锚 |x|（锚室上层顶面）
SPLAY = 122.0                                # 西主缆从这里起在平面上外撇，进人行道外侧的锚室
ZA = 18.2                                    # 西锚室中心 |z|（主块内侧面 z = 14.4，让开桥面边 14）
OYW = float(deck_y(-137.0)) - .12 * 13 ** 2 / 100     # 西锚碇整体抬高（原设计桥面在锚碇处 0.2，现在随引桥抬上去）
ANC_Y = 8.2 + OYW                            # 西主缆入锚 y
ANC_E = 110.0                                # 东主缆入锚 x（桥面端部锚箱，世界 1335）
ZE = 15.9                                    # 东锚箱中心 |z|（内侧面 14.2，贴桥面边外）
ANC_YE = float(deck_y(ANC_E)) + 3.4          # 东主缆入锚 y（锚箱顶）
LEG0 = 17.2                                  # 塔柱底中心 |z|：桥面处塔柱内侧面 ≈ 14.4，桥面 / 桁架从两柱之间过，不穿柱
TR0, TR1 = 34.0, 58.0                        # 桁架东段收高：x 34 起鱼腹式收，58 收成零（世界 1259 / 1283，铁路 1290 以西）
LOW = float(deck_y(np.linspace(-TX, TX, 341)).max()) + SAG_LOW + CAB_R      # 跨中主缆最低点


def tdepth(x):
    """桁架高度系数：1 = 满高 4.3 米，0 = 收没（只剩桥面板）"""
    t = np.clip((TR1 - np.asarray(x, float)) / (TR1 - TR0), 0, 1); return t * t * (3 - 2 * t)


def cable_y(x):
    """主缆中心标高（带符号 x）：中跨抛物线；西边跨弦线下垂 2 米进锚室；东边跨（自锚）斜下来进桥面端部锚箱"""
    x = np.asarray(x, float); a = np.abs(x)
    mid = LOW + (SAD - LOW) * (a / TX) ** 2
    tw = np.clip((a - TX) / (ANC - TX), 0, 1); west = SAD + (ANC_Y - SAD) * tw - 4 * 2.0 * tw * (1 - tw)
    te = np.clip((x - TX) / (ANC_E - TX), 0, 1); east = SAD + (ANC_YE - SAD) * te - 4 * .8 * te * (1 - te)
    return np.where(a <= TX, mid, np.where(x < 0, west, east))


def cable_z(x):
    """主缆平面位置 |z|：两塔之间在 CZ；西边跨 SPLAY 以外外撇到 ZA；东边跨从塔起外撇到 ZE"""
    x = np.asarray(x, float); a = np.abs(x)
    return np.where(x < 0, CZ + (ZA - CZ) * np.clip((a - SPLAY) / (ANC - SPLAY), 0, 1), CZ + (ZE - CZ) * np.clip((x - TX) / (ANC_E - TX), 0, 1))


def cable_pts():
    west = np.unique(np.r_[np.linspace(TX, SPLAY, 7), np.linspace(SPLAY, ANC, 5)])
    return np.concatenate([-west[::-1][:-1], np.linspace(-TX, TX, 43), np.linspace(TX, ANC_E, 9)[1:]])


# ---------------------------------------------------------------- 沿桥面扫断面
def loft(g, xs, prof, lay, cols, mirror=False, Y=None, acc0=0.0):
    """prof = [(z, y)]（y 相对桥面），沿 z 增大方向走 = 面朝上，往上走 = 面朝 −z。lay / cols 每段一个（cols 项 = (起点色, 终点色) 或一个色）。
       mirror：同时出 z 取反的另半边（倒序后仍按 z 增大走，朝向一致）。Y：各点标高（不给 = deck_y）；acc0：贴图横向从几米算起"""
    xs = np.asarray(xs, float); Y = deck_y(xs) if Y is None else Y; s = np.gradient(Y, xs)
    halves = [(prof, lay, cols)]
    if mirror: halves.append(([(-z, y) for z, y in prof[::-1]], lay[::-1] if isinstance(lay, list) else lay, [(c[1], c[0]) if isinstance(c, tuple) else c for c in cols[::-1]]))
    for pf, ly, cl in halves:
        acc = acc0
        for j in range(len(pf) - 1):
            (z0, y0), (z1, y1) = pf[j], pf[j + 1]; ln = np.hypot(z1 - z0, y1 - y0); l = ly[j] if isinstance(ly, list) else ly
            if ln < 1e-6: continue
            if l is None: acc += ln; continue
            A = np.stack([xs, Y + y0, np.full_like(xs, z0)], 1); B = np.stack([xs, Y + y1, np.full_like(xs, z1)], 1)
            dz, dy = z1 - z0, y1 - y0; n = np.stack([-s * dz, np.full_like(s, dz), np.full_like(s, -dy)], 1); n /= np.linalg.norm(n, axis=1)[:, None]
            c = cl[j]; ca, cb = (c if isinstance(c, tuple) else (c, c)); ca = np.broadcast_to(np.asarray(ca, float), (len(xs), 4)); cb = np.broadcast_to(np.asarray(cb, float), (len(xs), 4))
            k = 1 / span(l); ua = np.stack([xs * k, np.full_like(xs, acc * k)], 1); ub = np.stack([xs * k, np.full_like(xs, (acc + ln) * k)], 1)
            g.raw([A[:-1], A[1:], B[1:], B[:-1]], [n[:-1], n[1:], n[1:], n[:-1]], [ca[:-1], ca[1:], cb[1:], cb[:-1]], l, [ua[:-1], ua[1:], ub[1:], ub[:-1]]); acc += ln


def bars(g, xs, z, y0, y1, w, t, c, faces=(1, 1)):
    """一排竖向扁条（栏杆立柱）：只做朝 ±z 的两面；底 / 顶相对桥面"""
    xs = np.asarray(xs, float); Y = deck_y(xs); k = len(xs)
    for sg, on in zip((-1, 1), faces):
        if not on: continue
        zz = z + sg * t / 2; a = np.stack([xs - w / 2, Y + y0, np.full(k, zz)], 1); b = a + V(w, 0, 0); d = a + np.stack([np.zeros(k), np.full(k, y1 - y0), np.zeros(k)], 1); cc = d + V(w, 0, 0); n = np.broadcast_to(V(0, 0, sg), (k, 3))
        lo = np.broadcast_to(np.asarray(dim(c, .8), float), (k, 4)); hi = np.broadcast_to(np.asarray(c, float), (k, 4))
        g.raw([a, b, cc, d], [n, n, n, n], [lo, lo, hi, hi])


def obox(g, p, t, L, w, c, c2=None):
    """沿方向 t 的方盒（6 面）：中心 p，长 L，截面 w × w（灯环、套筒）"""
    t = np.asarray(t, float); t = t / np.linalg.norm(t); a, b = p - t * L / 2, p + t * L / 2; g.beam(a, b, w, w, FLAT, c, c2)
    r = np.cross(t, UP); r = r / np.linalg.norm(r); u = np.cross(r, t); h = w / 2
    for e, sg in ((a, -1), (b, 1)): g.slab(e - r * h - u * h, e + r * h - u * h, e + r * h + u * h, e - r * h + u * h, FLAT, c if c2 is None else c2, n=t * sg)


# ---------------------------------------------------------------- 带凹槽的收分柱身（塔柱、锚碇、桥头塔）
def shaft(g, x, zc0, zc1, y0, y1, wx0, wz0, wx1, wz1, flx=1, flz=1, c0=ORG, c1=ORG, dep=.35, m=1.2, cap=True, faces=15):
    """截面中心 (x, zc) 从 y0 线性到 y1，尺寸 (wx, wz) 也线性变；每个面开 flx（朝 ±x 的面）/ flz（朝 ±z 的面）道竖向凹槽，上下各留 m 米。
       faces 位：1 = +x 面、2 = −x 面、4 = +z 面、8 = −z 面"""
    P = lambda sx, sz, top: V(x + sx * (wx1 if top else wx0) / 2, y1 if top else y0, (zc1 if top else zc0) + sz * (wz1 if top else wz0) / 2)
    F = [(1, (P(1, 1, 0), P(1, -1, 0), P(1, -1, 1), P(1, 1, 1)), V(1, 0, 0), flx), (2, (P(-1, -1, 0), P(-1, 1, 0), P(-1, 1, 1), P(-1, -1, 1)), V(-1, 0, 0), flx),
         (4, (P(-1, 1, 0), P(1, 1, 0), P(1, 1, 1), P(-1, 1, 1)), V(0, 0, 1), flz), (8, (P(1, -1, 0), P(-1, -1, 0), P(-1, -1, 1), P(1, -1, 1)), V(0, 0, -1), flz)]
    H = y1 - y0; vm = min(m / H, .3)
    for bit, (b0, b1, t1, t0), nn, nf in F:
        if not faces & bit: continue
        Q = lambda s, v: (b0 + (b1 - b0) * s) * (1 - v) + (t0 + (t1 - t0) * s) * v
        col = lambda v: mix(c0, c1, v)
        if nf <= 0:
            g.slab(b0, b1, t1, t0, FLAT, c0, c1, n=nn); continue
        r = 1 / (nf + 1 + nf * 1.6); cw = r * 1.6; s = 0.0; nrm = np.cross(b1 - b0, t0 - b0); nrm = nrm / np.linalg.norm(nrm); nrm = nrm if nrm @ nn > 0 else -nrm; off = -nrm * dep
        for i in range(nf + 1):
            g.slab(Q(s, 0), Q(s + r, 0), Q(s + r, 1), Q(s, 1), FLAT, c0, c1, n=nn); s += r
            if i == nf: break
            a0, a1 = s, s + cw
            g.slab(Q(a0, 0), Q(a1, 0), Q(a1, vm), Q(a0, vm), FLAT, c0, col(vm), n=nn); g.slab(Q(a0, 1 - vm), Q(a1, 1 - vm), Q(a1, 1), Q(a0, 1), FLAT, col(1 - vm), c1, n=nn)
            A, B, Cc, D = Q(a0, vm), Q(a1, vm), Q(a1, 1 - vm), Q(a0, 1 - vm); cd0, cd1 = dim(mix(ORG_D, c0, .3), 1.0), dim(mix(ORG_D, c1, .3), 1.0)
            if c0[0] < .7 or abs(c0[0] - c0[1]) < .2: cd0, cd1 = dim(c0, .62), dim(c1, .62)
            g.slab(A + off, B + off, Cc + off, D + off, FLAT, cd0, cd1, n=nn)
            u = (B - A) / max(np.linalg.norm(B - A), 1e-6)
            g.slab(A, A + off, D + off, D, FLAT, dim(c0, .78), dim(c1, .78), n=u); g.slab(B + off, B, Cc, Cc + off, FLAT, dim(c0, .7), dim(c1, .7), n=-u)
            g.slab(D, Cc, Cc + off, D + off, FLAT, dim(c1, .55), dim(c1, .55), n=-UP); g.slab(A + off, B + off, B, A, FLAT, np.clip(dim(c0, 1.08), 0, 1), np.clip(dim(c0, 1.08), 0, 1), n=UP)
            s = a1
    if cap: g.flat(P(-1, -1, 1), P(1, -1, 1), P(1, 1, 1), P(-1, 1, 1), UP, FLAT, np.clip(dim(c1, 1.06), 0, 1))


def gusset(g, x, z0, z1, y, h, t, c):
    """横梁下的斜撑（三角肋）：贴着塔柱内侧面 z0，往 z1 方向伸，顶在梁底 y，高 h，厚 t（x 向）"""
    for sx in (-1, 1):
        a = V(x + sx * t / 2, y, z0); b = V(x + sx * t / 2, y, z1); d = V(x + sx * t / 2, y - h, z0); g.slab(a, b, d, d, FLAT, c, dim(c, .8), n=V(sx, 0, 0))
    a0, a1 = V(x - t / 2, y, z1), V(x + t / 2, y, z1); d0, d1 = V(x - t / 2, y - h, z0), V(x + t / 2, y - h, z0); g.slab(d0, d1, a1, a0, FLAT, dim(c, .62), dim(c, .75), n=V(0, -1, np.sign(z1 - z0) * -1))


# ---------------------------------------------------------------- 主塔
def leg_dims(y):
    """塔柱在标高 y 的 (中心 |z|, wx, wz)：底 y=-3 → 顶 TOP 线性收分"""
    t = (y + 3) / (TOP + 3); return LEG0 + (CZ - LEG0) * t, 6.6 + (4.4 - 6.6) * t, 5.0 + (3.2 - 5.0) * t


def tower_col(y, sh=1.0):
    """塔身颜色：下部泛光（自发光高）往上减"""
    t = np.clip((y + 3) / (TOP + 3), 0, 1); c = dim(ORG, sh); c = np.asarray(c, float).copy(); c[3] = 1 - (.20 - .13 * t); return c


def tower(g, x, solids=True):
    """塔身两塔一样（高度不随桥面）；桥下承托梁按这座塔处的桥面高、桁架还是扁钢箱放"""
    SEC = [-3.0, 22.0, 44.0, 63.0, TOP]; dk = float(deck_y(x)); flat_deck = tdepth(x) < .05
    for sz in (-1, 1):
        for k in range(4):
            y0, y1 = SEC[k], SEC[k + 1]; st = .3 * k
            zc0, wx0, wz0 = leg_dims(y0); zc1, wx1, wz1 = leg_dims(y1)
            shaft(g, x, sz * zc0, sz * zc1, y0, y1, wx0 - st, wz0 - st, wx1 - st, wz1 - st, flx=2 if k < 2 else 1, flz=1, c0=tower_col(y0), c1=tower_col(y1), dep=.38, m=1.6)
            if k < 3:                                                                      # 段间檐口
                zc, wx, wz = leg_dims(y1); g.bevel(V(x, y1 - .9, sz * zc), (wx - st + .5, 1.0, wz - st + .5), c=tower_col(y1, 1.03), b=.12)
            if solids: zc, wx, wz = leg_dims((y0 + y1) / 2); g.solid((x, y0, sz * zc), (wx - st, y1 - y0, wz - st))
        zc, wx, wz = leg_dims(TOP); wx -= .9; wz -= .9
        g.bevel(V(x, TOP, sz * CZ), (wx + .2, 1.4, wz + .2), c=tower_col(TOP, 1.02), b=.25)                       # 塔顶帽
        g.box(V(x, TOP + 1.4, sz * CZ), (3.0, 1.6, 2.0), 0, FLAT, dim(ORG, .9), ORG)                              # 主缆鞍座罩
        g.box(V(x, TOP + 3.0, sz * CZ), (2.2, .35, 1.4), 0, FLAT, dim(ORG, .85), dim(ORG, .95))
        g.box(V(x, TOP + 3.35, sz * CZ), (.25, 1.2, .25), 0, FLAT, STEEL_D, STEEL)                                 # 航空灯杆
        g.box(V(x, TOP + 4.55, sz * CZ), (.6, .55, .6), 0, FLAT, AVI, AVI)                                           # 塔顶航空灯
        zc, wx, wz = leg_dims(44.0); g.box(V(x, 44.0, sz * (zc + wz / 2 - .3 + .35)), (.7, .55, .7), 0, FLAT, AVI, AVI)   # 塔腰航空灯（外侧）
    # 横梁：内侧面 z = zc - wz/2
    inner = lambda y: leg_dims(y)[0] - leg_dims(y)[2] / 2 + .3 * min(3, sum(y > np.array([22.0, 44.0, 63.0])))
    yd = (dk - SLAB - 2.45, dk - SLAB - .05) if flat_deck else (dk - 6.8, dk - 4.4)
    for (y0, y1, th, kind) in ((TOP - 7.6, TOP - .2, 3.8, "top"), (52.0, 55.8, 3.2, "mid"), (29.5, 33.3, 3.2, "mid"), (yd[0], yd[1], 3.4, "deck")):
        zi = inner((y0 + y1) / 2) + .5; c = tower_col((y0 + y1) / 2)
        g.bevel(V(x, y0, 0), (th, y1 - y0, 2 * zi), c=c, b=.18)
        g.flat(V(x - th / 2, y0, -zi), V(x + th / 2, y0, -zi), V(x + th / 2, y0, zi), V(x - th / 2, y0, zi), -UP, FLAT, dim(c, .7))
        if solids: g.solid((x, y0, 0), (th, y1 - y0, 2 * zi))
        if kind == "top":                                                                  # 顶梁：竖肋 + 阶梯下沿（装饰艺术风）
            for sx in (-1, 1):
                n = V(sx, 0, 0); u = V(0, 0, -sx); w = 2 * zi - 3.0; nf = 9
                for i in range(nf):
                    zz = -w / 2 + (i + .5) * w / nf
                    g.strip(V(x + sx * th / 2, y0 + .9, zz + sx * .3), u, n, .6, (y1 - y0) - 2.0, .28, c)
                g.strip(V(x + sx * th / 2, y1 - .9, zi - .3 if sx > 0 else -zi + .3), u, n, 2 * zi - .6, .5, .3, tower_col(y1, 1.04))
            st = V(x, y0 - 1.8, 0); g.bevel(st, (th - .6, 1.8, 2 * zi - 7.0), c=dim(c, .96), b=.1); g.flat(V(x - th / 2 + .3, y0 - 1.8, -zi + 3.5), V(x + th / 2 - .3, y0 - 1.8, -zi + 3.5), V(x + th / 2 - .3, y0 - 1.8, zi - 3.5), V(x - th / 2 + .3, y0 - 1.8, zi - 3.5), -UP, FLAT, dim(c, .68))
            g.bevel(V(x, y0 - 3.0, 0), (th - 1.0, 1.2, 2 * zi - 12.0), c=dim(c, .94), b=.08); g.flat(V(x - th / 2 + .5, y0 - 3.0, -zi + 6), V(x + th / 2 - .5, y0 - 3.0, -zi + 6), V(x + th / 2 - .5, y0 - 3.0, zi - 6), V(x - th / 2 + .5, y0 - 3.0, zi - 6), -UP, FLAT, dim(c, .66))
        elif kind == "mid":                                                                # 中梁：两面各两块凹板 + 斜撑
            for sx in (-1, 1):
                for zz in (-zi / 2, zi / 2):
                    w = zi - 2.4
                    p0 = V(x + sx * (th / 2 + .06), y0 + .7, zz - w / 2); p1 = V(x + sx * (th / 2 + .06), y0 + .7, zz + w / 2); hh = (y1 - y0) - 1.4
                    g.slab(p0, p1, p1 + UP * hh, p0 + UP * hh, FLAT, dim(c, .7), dim(c, .62), n=V(sx, 0, 0))
                    q0 = (p0 if sx > 0 else p1) - V(sx * .06, 0, 0); uu = V(0, 0, sx)                    # 凹板上下压条（strip 的 u 要让 u × 上 = 外法线）
                    g.strip(q0 + UP * (hh + .05), uu, V(sx, 0, 0), w, .22, .14, np.clip(dim(c, 1.06), 0, 1))
                    g.strip(q0 - UP * .27, uu, V(sx, 0, 0), w, .22, .14, dim(c, .9))
            for sz in (-1, 1):
                gusset(g, x, sz * (zi - .5), sz * (zi - .5 - 3.2), y0, 3.2, th - .4, dim(c, .95))
        else:                                                                              # 桥下承托梁 + 支座
            for zz in (-CZ, CZ, -5.0, 5.0): g.box(V(x, y1, zz), (1.6, .05 if flat_deck else .5, 1.6), 0, FLAT, STEEL_D, STEEL)
    # 承台（入水）：两个圆头 + 中间连体
    CAP = np.clip(dim(CON, 1.05), 0, 1); h2 = LEG0 + .4      # 三件的顶面原来都在 y = -3 叠着闪（900 多平方米，SCN-11）：顶面只留压顶板这一张 + 两个圆头伸出去的半圆
    for sz in (-1, 1):
        g.prism(V(x, -10.0, sz * LEG0), 14, 6.2, 5.9, 7.0, FLAT, CON_W, CON, cap=False); a = np.arange(14) * 2 * np.pi / 14; q = np.stack([x + 5.9 * np.cos(a), sz * LEG0 + 5.9 * np.sin(a)], 1)
        FL.lay(g, -3.0, FL.minus([q], [FL.ccw([(x - 6.3, -h2), (x + 6.3, -h2), (x + 6.3, h2), (x - 6.3, h2)])]), FLAT, CAP)
    g.box(V(x, -10.0, 0), (11.8, 7.0, 2 * LEG0), 0, FLAT, CON_W, CON, sides=12); FL.unlid(g)
    g.box(V(x, -3.4, 0), (12.6, .4, 2 * h2), 0, FLAT, CON, CAP)
    if solids: g.solid((x, -10.0, 0), (12.4, 7.0, 2 * LEG0 + 12.4))


# ---------------------------------------------------------------- 西锚碇 + 桥头塔（随引桥抬高 OYW）
BRONZE = C(.40, .30, .20); BRONZE_H = C(.72, .56, .32)


def anchorage(g, sx=-1, oy=OYW, solids=True):
    """西端桥边外一座：底座（z 14.4~25.5，从海底起，顶面和人行道齐平）+ 上面的锚室（两层台阶，主缆从顶上斜插进去）+ 外角一座方尖桥头塔。
       全在桥面边（z = 14）外侧，桥面 / 桁架从旁边过，不穿进去。oy = 整体抬高（引桥把西端桥面抬到 13 米左右）"""
    for sz in (-1, 1):
        zi = 14.4; zo = 25.5; zc = sz * (zi + zo) / 2; xc = sx * 137.0                       # 底座 x 122~152
        shaft(g, xc, zc, zc, -10.0, .6 + oy, 30.0, zo - zi, 29.4, zo - zi - .4, flx=3, flz=2, c0=dim(CON, .70), c1=dim(CON, .97), dep=.3, m=1.2)
        g.bevel(V(xc, .6 + oy, zc), (30.4, .5, zo - zi + .2), c=dim(CON, .9), b=.1)
        for yb in (-1.0, -1.0 + oy * .5): g.box(V(xc, yb, sz * (zo + .12)), (29.6, .3, .2), 0, FLAT, dim(ORG, .85), ORG)                 # 外侧橙红腰线（海上看）
        g.box(V(xc, -4.4, sz * (zo + .1)), (29.8, 1.6, .2), 0, FLAT, CON_W, dim(CON_W, 1.2))                                            # 水线暗带
        # 锚室：下层 x 134~148，上层 136~146；朝人行道那面开竖槽 + 铜牌 + 墙灯
        xh = sx * 141.0; zh = sz * ZA
        shaft(g, xh, zh, zh, 1.1 + oy, 5.2 + oy, 14.0, 6.6, 13.6, 6.4, flx=1, flz=3, c0=dim(CON, .9), c1=CON, dep=.22, m=.6)
        g.bevel(V(xh, 5.2 + oy, zh), (14.4, .55, 7.0), c=np.clip(dim(CON, 1.05), 0, 1), b=.1)
        shaft(g, xh, zh, zh, 5.75 + oy, 7.9 + oy, 10.0, 5.2, 9.6, 5.0, flx=0, flz=2, c0=dim(CON, .93), c1=CON, dep=.16, m=.4)
        g.bevel(V(xh, 7.9 + oy, zh), (10.3, .4, 5.4), c=np.clip(dim(CON, 1.06), 0, 1), b=.08)
        zf = sz * (ZA - 3.3) - sz * .03                                                    # 下层朝桥面那面
        g.box(V(xh, 4.3 + oy, zf - sz * .08), (13.4, .3, .16), 0, FLAT, dim(ORG, .85), ORG)                  # 橙红腰线
        for lx in (sx * 135.6, sx * 146.4):                                                  # 墙灯（暖白，夜里照人行道）
            g.box(V(lx, 2.9 + oy, zf - sz * .16), (.45, .62, .3), 0, FLAT, BULB, BULB); g.box(V(lx, 3.3 + oy, zf - sz * .2), (.7, .12, .42), 0, FLAT, STEEL_D, STEEL)
        g.box(V(xh, 2.0 + oy, zf - sz * .07), (3.6, 1.7, .14), 0, FLAT, BRONZE, BRONZE)                      # 铜牌（桥名牌位）
        for i in range(4): g.box(V(xh - 1.2 + .8 * i, 2.45 + oy, zf - sz * .15), (.42, .6, .06), 0, FLAT, dim(BRONZE_H, .9), BRONZE_H)
        g.box(V(xh, 1.55 + oy, zf - sz * .15), (3.0, .1, .06), 0, FLAT, BRONZE_H, BRONZE_H)
        # 主缆入锚口：沿缆方向的套筒 + 法兰
        p = V(sx * ANC, ANC_Y, sz * ZA); q = V(sx * (ANC - 1.0), float(cable_y(sx * (ANC - 1.0))), sz * float(cable_z(sx * (ANC - 1.0)))); d = (q - p) / np.linalg.norm(q - p)
        g.beam(p - d * .3, p + d * 2.6, 1.5, 1.5, FLAT, dim(ORG, .9), ORG)
        g.beam(p + d * 2.6, p + d * 3.0, 1.9, 1.9, FLAT, ORG, ORG)
        g.beam(p - d * .3, p + d * .2, 2.4, 2.4, FLAT, dim(ORG, .85), ORG)
        # 桥头塔（装饰艺术风方尖塔）：底座外角
        px = sx * 146.0; pz = sz * 23.4
        g.bevel(V(px, 1.1 + oy, pz), (4.4, 1.4, 4.4), c=CON, b=.15)
        shaft(g, px, pz, pz, 2.5 + oy, 18.0 + oy, 3.4, 3.4, 2.7, 2.7, flx=1, flz=1, c0=dim(ORG, .95), c1=ORG, dep=.25, m=1.0)
        g.bevel(V(px, 18.0 + oy, pz), (3.2, .6, 3.2), c=np.clip(dim(ORG, 1.05), 0, 1), b=.1)
        g.box(V(px, 18.6 + oy, pz), (1.5, 1.3, 1.5), 0, FLAT, BULB, BULB)                         # 灯亭
        g.box(V(px, 19.9 + oy, pz), (2.1, .35, 2.1), 0, FLAT, dim(ORG, .85), ORG)
        g.prism(V(px, 20.25 + oy, pz), 4, 1.45, .05, 1.6, FLAT, dim(ORG, .9), ORG, rot=np.pi / 4, smooth=False)
        if solids:
            g.solid((xc, -10.0, zc), (30.0, 11.1 + oy, zo - zi)); g.solid((xh, 1.1 + oy, zh), (14.0, 4.7, 6.6)); g.solid((xh, 5.75 + oy, zh), (10.0, 2.55, 5.2)); g.solid((px, 1.1 + oy, pz), (3.4, 16.9, 3.4))


def anchor_east(g, out):
    """东端自锚的锚箱：桥面端部两侧各一座（x 104~113 = 世界 1329~1338，z 14.2~17.6，海里），主缆斜插进箱顶；
       混凝土箱身开竖槽、橙红腰线、朝人行道一面一对墙灯 + 铜牌；外角一根矮灯柱（桥头塔的小一号），夜里给东桥头一个亮点"""
    x0, x1 = 104.0, 113.0; xc = (x0 + x1) / 2; top = float(deck_y(xc)) + 3.4
    for sz in (-1, 1):
        zc = sz * ZE; w = 3.4
        shaft(g, xc, zc, zc, -10.0, top, x1 - x0, w, x1 - x0 - .4, w - .3, flx=1, flz=2, c0=dim(CON, .72), c1=CON, dep=.22, m=.8)
        g.bevel(V(xc, top, zc), (x1 - x0 + .3, .45, w + .2), c=np.clip(dim(CON, 1.05), 0, 1), b=.1)
        g.box(V(xc, top - 1.4, zc + sz * (w / 2 - .1) + sz * .06), (x1 - x0 - .6, .3, .2), 0, FLAT, dim(ORG, .85), ORG)
        g.box(V(xc, -4.4, zc), (x1 - x0 + .2, 1.6, w + .2), 0, FLAT, CON_W, dim(CON_W, 1.2))
        zf = zc - sz * (w / 2 - .14)                                                          # 朝桥面一侧（人行道看得到）
        for lx in (x0 + 1.6, x1 - 1.6):
            y = float(deck_y(lx)) + 1.9; g.box(V(lx, y, zf - sz * .14), (.42, .55, .38), 0, FLAT, BULB, BULB); out.append((lx, y, float(zf - sz * .6)))
        y = float(deck_y(xc)) + 1.2; g.box(V(xc, y, zf - sz * .1), (2.4, 1.1, .32), 0, FLAT, BRONZE, BRONZE); g.box(V(xc, y + .35, zf - sz * .28), (2.0, .08, .05), 0, FLAT, BRONZE_H, BRONZE_H)
        p = V(ANC_E, ANC_YE, sz * ZE); q = V(ANC_E - 1.0, float(cable_y(ANC_E - 1.0)), sz * float(cable_z(ANC_E - 1.0))); d = (q - p) / np.linalg.norm(q - p)
        g.beam(p - d * .3, p + d * 2.4, 1.5, 1.5, FLAT, dim(ORG, .9), ORG); g.beam(p + d * 2.4, p + d * 2.8, 1.9, 1.9, FLAT, ORG, ORG); g.beam(p - d * .3, p + d * .2, 2.4, 2.4, FLAT, dim(ORG, .85), ORG)
        # 外角矮灯柱
        px, pz = x1 - 1.3, zc + sz * .3
        shaft(g, px, pz, pz, top + .45, top + 7.5, 1.7, 1.7, 1.4, 1.4, flx=1, flz=1, c0=dim(ORG, .95), c1=ORG, dep=.15, m=.5)
        g.box(V(px, top + 7.5, pz), (1.0, .9, 1.0), 0, FLAT, BULB, BULB); g.box(V(px, top + 8.4, pz), (1.5, .25, 1.5), 0, FLAT, dim(ORG, .85), ORG)
        g.prism(V(px, top + 8.65, pz), 4, 1.05, .04, 1.1, FLAT, dim(ORG, .9), ORG, rot=np.pi / 4, smooth=False); out.append((px - 1.5, top + 7.9, pz - sz * 2.6))   # 光落到桥头人行道上（灯柱自己有碰撞，正下方登记会被丢掉）
        g.solid((xc, -10.0, zc), (x1 - x0, top + 10.0, w)); g.solid((px, top, pz), (1.7, 8.0, 1.7))


# ---------------------------------------------------------------- 主体
XS = np.unique(np.r_[np.arange(-L2, XE, 3.0), XE])                                          # 桥面节点：每 3 米
NODES = np.arange(-144, TR1, 8.0)                                                          # 桁架节点：每 8 米（东段收高处止）
HANG = np.array([v for v in np.arange(-128, 129, 8.0) if abs(v) <= 80 or -120 <= v <= -96])


def deck_prof():
    """桥面横断面（半边）：引桥 approach.py 用同一份，接缝处对齐"""
    prof = [(0, 0), (RW - .4, 0), (RW, 0), (RW + .03, .2), (RW + .12, .82), (RW + .30, .9), (RW + .4, .22), (12.0, .22), (12.0, .30), (12.0, .38), (12.0, .5), (12.6, .5),
            (12.6, .12), (14.0, .12), (14.0, -.62), (14.0, -.76), (14.0, -SLAB), (0, -SLAB)]
    lay = [ASPHALT, ASPHALT, FLAT, FLAT, FLAT, FLAT, SLAB_L, FLAT, FLAT, FLAT, FLAT, FLAT, CONCRETE, FLAT, FLAT, FLAT, FLAT]
    cols = [ASP, (ASP, ASP_D), (dim(CON, .7), CON), CON, np.clip(dim(CON, 1.06), 0, 1), (dim(CON, .82), dim(CON, .6)), (PAVE_D, PAVE), dim(CON, .7), FOOT, CON, np.clip(dim(CON, 1.05), 0, 1),
            (CON, CON_D), (C(.50, .52, .55), C(.58, .58, .60)), (ORG, dim(ORG, .86)), LED, ORG_S, (ORG_S, dim(ORG_S, .75))]
    return prof, lay, cols


SLAB_L = NAMES.index("SLAB")                                                                # kit 的 SLAB 层号（人行道大石板）；本文件 SLAB 被桥面板厚占用


JW = .25                                                                                     # 伸缩缝半宽
DASH0 = -252.0                                                                               # 车道虚线 / 导流带斜纹的起算点（局部 x），引桥、桥全线对齐


def carriage(g, xs, joints=(), hatch=True, x1=None):
    """车行道面（|z| ≤ RW）：沥青、标线、伸缩缝拼在同一个面上，标线就是路面的一条（原来标线盖在路面上 1.2 厘米，两百米外就和路面闪，SCN-11）。
       中央导流带（两道黄实线 + 白斜纹）、车道分界白虚线（6 实 6 空）、车行道边白实线；伸缩缝钢板横贯整幅。
       xs = 桥面节点；中间加的点都落在相邻两节点的连线上，和路缘接得严"""
    xs = np.asarray(xs, float); Yn = deck_y(xs); at = lambda x: np.interp(x, xs, Yn); x0, x1 = xs[0], xs[-1] if x1 is None else x1; z1, z2, z3, z4, z5, z6 = 1.25, 1.40, 4.93, 5.07, 8.62, 8.76
    def strip(a, b, za, zb, l, c, c2=None):
        if b - a < 1e-3: return
        q = np.unique(np.r_[a, xs[(xs > a + 1e-3) & (xs < b - 1e-3)], b])
        for sz in (-1, 1): c_ = c if c2 is None else ((c, c2) if sz > 0 else (c2, c)); loft(g, q, [(za, 0), (zb, 0)] if sz > 0 else [(-zb, 0), (-za, 0)], l, [c_], Y=at(q), acc0=za if sz > 0 else -zb)
    edge = x0
    for j in [j for j in sorted(joints) if x0 + JW < j < x1 - JW] + [None]:
        a, b = edge, (x1 if j is None else j - JW)
        strip(a, b, z1, z2, FLAT, YEL); strip(a, b, z5, z6, FLAT, PAINT); strip(a, b, z6, RW, ASPHALT, ASP, ASP_D)
        cut = [a] + [float(v) for v in np.arange(np.ceil((a - DASH0 + 1e-3) / 6), (b - DASH0 - 1e-3) / 6) * 6 + DASH0] + [b]
        for p, q in zip(cut[:-1], cut[1:]):                                                    # 6 米一段：实的那段中间夹一条白
            if int(np.floor(((p + q) / 2 - DASH0) / 6)) % 2 == 0: strip(p, q, z2, z3, ASPHALT, ASP); strip(p, q, z3, z4, FLAT, PAINT); strip(p, q, z4, z5, ASPHALT, ASP)
            else: strip(p, q, z2, z5, ASPHALT, ASP)
        # 导流带（|z| ≤ 1.25）：斜纹和两条斜纹之间的沥青都是平行四边形，边落在黄线内沿上
        rows = [(a, a, ASP)]; k = 1 / span(ASPHALT)
        if hatch:
            for h in np.arange(np.ceil((a + .2 - DASH0 - 1) / 4) * 4 + DASH0 + 1, b - 2.7, 4.0): rows += [(h, h + 2.2, PAINT), (h + .32, h + 2.52, ASP)]
        rows.append((b, b, ASP))
        for (u0, v0, c), (u1, v1, _) in zip(rows[:-1], rows[1:]):
            n = 1 if c is PAINT else max(1, int(np.ceil(max(u1 - u0, v1 - v0) / 3.0)))
            for i in range(n):
                p0, q0, p1, q1 = [m0 + (m1 - m0) * (i + d) / n for m0, m1, d in ((u0, u1, 0), (v0, v1, 0), (u0, u1, 1), (v0, v1, 1))]
                if min(p1 - p0, q1 - q0) < -1e-6 or max(p1 - p0, q1 - q0) < 1e-3: continue
                P = [V(p0, at(p0), -z1), V(p1, at(p1), -z1), V(q1, at(q1), z1), V(q0, at(q0), z1)]; l = FLAT if c is PAINT else ASPHALT; w = np.cross(P[3] - P[0], P[1] - P[0]); w = w / np.linalg.norm(w)
                g.quads(*P, w if w[1] > 0 else -w, l, *[(r[0] * k, r[2] * k) for r in P], c)
        if j is None: break
        y = [float(at(j - JW)), float(at(j + JW))]; g.slab(V(j - JW, y[0], -RW), V(j + JW, y[1], -RW), V(j + JW, y[1], RW), V(j - JW, y[0], RW), FLAT, C(.40, .41, .45), n=UP); edge = j + JW      # 伸缩缝（钢梳齿）


def joint_teeth(d, joints):
    """伸缩缝上的梳齿（近处才画）：4 厘米宽的短条，高出钢板 1.2 厘米"""
    for x in joints:
        y = float(deck_y(x)) + .012
        for z in np.arange(-RW + .5, RW, 1.0): d.slab(V(x - .02, y, z - .3), V(x + .02, y, z - .3), V(x + .02, y, z + .3), V(x - .02, y, z + .3), FLAT, C(.22, .23, .26), n=UP)


JOINTS = (-148.0, -TX, TX, XE - 2.0)


def deck(g, xs=XS, joints=JOINTS):
    prof, lay, cols = deck_prof(); loft(g, xs, prof, [None, None] + lay[2:], cols, mirror=True); carriage(g, xs, joints)


def end_cap(g, x, sg):
    """桥面断面封头（朝 sg·x）：顶面每段往下到板底的梯形（离岛的海堤只有 20 厘米，不画灯线）"""
    prof = deck_prof()[0]; y = float(deck_y(x)); top = [p for p in prof[:prof.index((14.0, .12)) + 1]]
    for zs in (1, -1):
        for (z0, y0), (z1, y1) in zip(top[:-1], top[1:]):
            if abs(z1 - z0) < 1e-6: continue
            g.slab(V(x, y - SLAB, zs * z0), V(x, y - SLAB, zs * z1), V(x, y + y1, zs * z1), V(x, y + y0, zs * z0), FLAT, dim(CON, .8), CON, n=V(sg, 0, 0))


def truss(g, detail=None):
    yd = lambda x: float(deck_y(x))
    T0, T1, B0, B1 = -SLAB, -1.5, -3.7, -4.3                                               # 上弦（顶 / 底）、下弦（顶 / 底）
    Tc = (T0 + T1) / 2
    bc = lambda x: Tc + ((B0 + B1) / 2 - Tc) * float(tdepth(x))                            # 下弦中心（东段收高）
    xs = np.concatenate([[-148.0], NODES, [TR1]])
    for sz in (-1, 1):
        z = sz * CZ
        for a, b in zip(xs[:-1], xs[1:]):
            g.beam(V(a, yd(a) + Tc, z), V(b, yd(b) + Tc, z), .7, .6, FLAT, ORG_T)
            if tdepth(a) > .02 or tdepth(b) > .02: g.beam(V(a, yd(a) + bc(a), z), V(b, yd(b) + bc(b), z), .62, .6, FLAT, dim(ORG_T, .9))      # 比上弦窄 8 厘米：东头收成零高时整根藏进上弦，侧面不共面
        for i, a in enumerate(NODES):
            h = float(tdepth(a))
            if h > .15: g.beam(V(a, yd(a) + T1, z), V(a, yd(a) + bc(a) + .3, z), .5, .4, FLAT, ORG_T, dim(ORG_T, .9))
            b = xs[i + 2]
            if h > .15:
                if i % 2 == 0: g.beam(V(a, yd(a) + T1, z), V(b, yd(b) + bc(b) + .3, z), .45, .35, FLAT, dim(ORG_T, .95))
                else: g.beam(V(a, yd(a) + bc(a) + .3, z), V(b, yd(b) + T1, z), .45, .35, FLAT, dim(ORG_T, .95))
        g.box(V(TR1 + .3, yd(TR1) + T1, z), (.8, .6, .8), 0, FLAT, dim(ORG_T, .9), ORG_T)       # 收头节点板
    for a in NODES:                                                                         # 横梁（桥面下）
        g.beam(V(a, yd(a) - 1.35, -CZ), V(a, yd(a) - 1.35, CZ), .5, .7, FLAT, ORG_S)
    if detail is not None:                                                                  # 下平联（只在近处画）
        for a, b in zip(NODES[:-1], NODES[1:]):
            if tdepth(b) < .5: continue
            for z0 in (-1, 1): detail.beam(V(a, yd(a) + bc(a) - .3, z0 * CZ), V(b, yd(b) + bc(b) - .3, -z0 * CZ), .3, .25, FLAT, dim(ORG_T, .85))
            detail.beam(V(a, yd(a) - 1.75, 0), V(b, yd(b) - 1.75, 0), .4, .5, FLAT, dim(ORG_S, .9))   # 纵梁
        for a in np.arange(TR1 + 2, XE - 1, 4.0):                                          # 扁钢箱底：横向拼缝（只比底板低 3 厘米：铁路头上净空要留着）
            y = yd(a) - SLAB - .03; detail.flat(V(a - .06, y, -14), V(a + .06, y, -14), V(a + .06, y, 14), V(a - .06, y, 14), -UP, FLAT, dim(ORG_S, .55))


def cables(g, detail):
    xs = cable_pts()
    for sz in (-1, 1):
        P = np.stack([xs, cable_y(xs), sz * cable_z(xs)], 1)
        g.tube(P, CAB_R, ORG_C, k=10)                                                            # 人在跨中离缆只有 3 米，8 边能看出棱，10 边够圆
        # 吊索：每 8 米一对（一根进轮廓件，另一根 + 索夹 + 锚头进细节件）
        for x in HANG:
            yc = float(cable_y(x)); ydk = float(deck_y(x)) + .12
            for dz, gg in ((-.22, g), (.22, detail)):
                gg.beam(V(x, ydk, sz * CZ + dz), V(x, yc - CAB_R * .6, sz * CZ + dz), .11, .11, FLAT, ORG_H)
            t = V(1, float(cable_y(x + .5) - cable_y(x - .5)), 0); t /= np.linalg.norm(t)
            c0 = V(x, yc, sz * CZ); detail.tube([c0 - t * .45, c0 + t * .45], CAB_R + .08, dim(ORG_C, .9), k=8)                      # 索夹
            detail.box(V(x, ydk, sz * CZ), (.5, .55, .9), 0, FLAT, STEEL_D, STEEL)                                     # 锚头
        # 灯环：两根吊索中间各一个（跨中 + 西边跨 + 东边跨），夜里连成一串
        for x in np.arange(-124, 105, 8.0):
            if (x < 0 and abs(x) > ANC - 3) or abs(abs(x) - TX) < 3: continue
            yc = float(cable_y(x)); t = V(1, float(cable_y(x + .5) - cable_y(x - .5)), float(cable_z(x + .5) - cable_z(x - .5)) * sz); t /= np.linalg.norm(t)
            c0 = V(x, yc, sz * float(cable_z(x))); g.tube([c0 - t * .16, c0 + t * .16], CAB_R + .12, BULB, k=8)


def railing(d, x0=-L2, x1=XE):
    xs = np.unique(np.r_[XS[(XS > x0) & (XS < x1)], x0, x1]) if x0 >= -L2 else np.unique(np.r_[np.arange(x0, x1, 3.0), x1])
    loft(d, xs, [(ZR - .07, 1.36), (ZR - .07, 1.44), (ZR + .07, 1.44), (ZR + .07, 1.36)], FLAT, [ORG, np.clip(dim(ORG, 1.08), 0, 1), dim(ORG, .85)], mirror=True)   # 扶手
    loft(d, xs, [(ZR - .03, .62), (ZR - .03, .70)], FLAT, [dim(ORG, .9)], mirror=True)
    loft(d, xs, [(ZR + .03, .70), (ZR + .03, .62)], FLAT, [dim(ORG, .8)], mirror=True)
    xb = np.arange(x0 + .5, x1, 1.0)
    for z in (-ZR, ZR): bars(d, xb, z, .5, 1.36, .07, .07, dim(ORG, .95))
    xp = np.r_[np.arange(x0 + 3, x1 - 2, 6.0), x1]
    for z in (-ZR, ZR):
        Y = deck_y(xp)
        for x, y in zip(xp, Y): d.box(V(x, y + .5, z), (.16, .98, .16), 0, FLAT, dim(ORG, .85), ORG)


def lamp_at(d, x, sz, out):
    """路灯一盏：站在防撞墙顶，臂伸向车道"""
    y = float(deck_y(x)) + .9; z = sz * ZB; top = y + 8.6
    d.box(V(x, y, z), (.42, .7, .34), 0, FLAT, STEEL_D, STEEL)
    d.beam(V(x, y + .6, z), V(x, top, z), .2, .2, FLAT, dim(ORG, .9), ORG)
    hz = z - sz * 2.2; d.beam(V(x, top - .2, z), V(x, top + .15, hz), .14, .16, FLAT, ORG)
    d.box(V(x, top - .05, hz - sz * .3), (.42, .22, 1.1), 0, FLAT, STEEL_D, dim(ORG, .9))
    d.flat(V(x - .17, top - .07, hz - sz * .3 - .45), V(x + .17, top - .07, hz - sz * .3 - .45), V(x + .17, top - .07, hz - sz * .3 + .45), V(x - .17, top - .07, hz - sz * .3 + .45), -UP, FLAT, BULB)
    out.append((float(x), top - .1, float(hz - sz * .3)))


def lamps(d, out):
    """路灯：每 24 米一盏，两侧错开 12 米；躲开两塔"""
    for sz in (-1, 1):
        for x in np.arange(-132 + (6 if sz > 0 else -6), XE - 6, 24.0):
            if abs(abs(x) - TX) < 8: continue
            lamp_at(d, x, sz, out)


def solids_deck(g, xs, thick=.8, rail_x0=None):
    """桥面碰撞：每段一块斜顶盒（车行道到防撞墙内沿），两侧防撞墙 0.9、人行道 +0.22、栏杆 1.52；相邻段互相压 6 厘米不留缝，头尾不伸出去。
       thick = 盒子在桥面以下多深；桁架收没以后（铁路头上）只 0.6，盒底不低于 9.9（列车自检包络顶 9.8）。
       rail_x0：栏杆碰撞从这里起（引桥城边桥头留 5 米前庭给行人从城里人行道拐上来）"""
    for i, (a, b) in enumerate(zip(xs[:-1], xs[1:])):
        ya, yb = float(deck_y(a)), float(deck_y(b)); y0 = min(ya, yb) - (.6 if a >= TR1 else thick)
        a_, b_ = a - (.06 if i else 0), b + (.06 if i < len(xs) - 2 else 0); xm = (a_ + b_) / 2; L = b_ - a_
        ya, yb = float(deck_y(a_)), float(deck_y(b_))
        g.solid((xm, y0, 0), (L, ya - y0, 2 * RW + .1), 0, h2=yb - y0)
        for sz in (-1, 1):
            q0 = min(ya, yb) - .4; g.solid((xm, q0, sz * ZB), (L, ya + .9 - q0, .4), 0, h2=yb + .9 - q0)
            g.solid((xm, y0, sz * 11.95), (L, ya + .22 - y0, 4.1), 0, h2=yb + .22 - y0)
            ra = a_ if rail_x0 is None else max(a_, rail_x0)
            if b_ - ra < .05: continue
            yra = float(deck_y(ra)); r0 = min(yra, yb) + .22; g.solid(((ra + b_) / 2, r0, sz * ZR), (b_ - ra, yra + 1.52 - r0, .6), 0, h2=yb + 1.52 - r0)


WALK_T = 0.15                    # 岛上人行道 / 滨海步道面高出路面（= bake_up.YC）
WALK_RAMP = 0.075                # 桥尾人行道从桥上人行道（路面 +0.22）顺坡落到岛上步道面的坡度（7.5%）


def walk_y(x):
    """桥尾人行道面（局部 x → 局部 y）：桥东端 XE 处接桥上人行道（路面 +0.22），7.5% 顺坡下到岛上步道面 0.15，不低于路面 +0.05"""
    x = np.asarray(x, float); y0 = float(deck_y(XE)) + .22
    return np.maximum(np.maximum(y0 - WALK_RAMP * (x - XE), WALK_T), deck_y(x) + .05)


def tail(g, d):
    """桥面尾巴（世界 1339.8~1352）：贴在岛上主干道上的沥青坡板（最高高出路面 0.22，到 1352 齐平）+ 两侧人行道（|z| 9.9~14，
       顺坡落到岛上滨海步道面 6.15，和岛西沿的步道连成一片：桥上的人下桥直接走上步道）；防撞墙在桥端收头（黄黑端头），没有栏杆 / 灯。碰撞到 1352"""
    xs = np.unique(np.r_[np.arange(XE, XTAIL - 3.9, 2.0), XTAIL - 4.0])
    loft(g, xs, [(-9.9, 0), (-8.76, 0), (-8.62, 0), (8.62, 0), (8.76, 0), (9.9, 0)], [ASPHALT, FLAT, ASPHALT, FLAT, ASPHALT], [ASP, PAINT, ASP, PAINT, ASP], acc0=-9.9)
    y = float(deck_y(xs[-1])); g.slab(V(xs[-1], -.05, -9.9), V(xs[-1], -.05, 9.9), V(xs[-1], y, 9.9), V(xs[-1], y, -9.9), FLAT, ASP, n=V(1, 0, 0))      # 坡板比岛路高 2.5 厘米（底下的岛面 bake_up.tail_holes 挖空了）
    xw = np.unique(np.r_[np.arange(XE, XTAIL, 1.0), XTAIL]); YW = walk_y(xw); YR = deck_y(xw)
    for sz in (-1, 1):
        for a, b, wa, wb, ra, rb in zip(xw[:-1], xw[1:], YW[:-1], YW[1:], YR[:-1], YR[1:]):
            g.slab(V(a, wa, sz * 9.9), V(b, wb, sz * 9.9), V(b, wb, sz * HALF), V(a, wa, sz * HALF), SLAB_L, PAVE, n=UP)                       # 人行道面（和桥上同一种石板）
            g.slab(V(a, ra - .02, sz * 9.9), V(b, rb - .02, sz * 9.9), V(b, wb, sz * 9.9), V(a, wa, sz * 9.9), CURB, dim(CON, .85), CON, n=V(0, 0, -sz))   # 路缘石（朝车道）
            g.slab(V(a, -.05, sz * HALF), V(b, -.05, sz * HALF), V(b, wb, sz * HALF), V(a, wa, sz * HALF), CURB, dim(CON, .8), CON, n=V(0, 0, sz))
        y = float(deck_y(XE - .45)); g.box(V(XE - .42, y, sz * ZB), (.96, .95, .52), 0, HAZARD, C(1, 1, 1), top=HAZARD)                         # 防撞墙收头：黄黑端头
        w1 = float(walk_y(XTAIL)); g.slab(V(XTAIL, -.02, sz * 9.9), V(XTAIL, -.02, sz * 13.0), V(XTAIL, w1, sz * 13.0), V(XTAIL, w1, sz * 9.9), CURB, dim(CON, .85), CON, n=V(1, 0, 0))   # 人行道东头路缘（朝西环路口）
    xc = np.unique(np.r_[np.arange(XE, XTAIL, 3.0), XTAIL])
    for a, b in zip(xc[:-1], xc[1:]):
        a_, b_ = a - .06, min(b + .06, XTAIL); ya, yb = float(deck_y(a_)), float(deck_y(b_)); y0 = -.5
        g.solid(((a_ + b_) / 2, y0, 0), (b_ - a_, ya - y0, 2 * 9.95), 0, h2=yb - y0)
        wa, wb = float(walk_y(a_)), float(walk_y(b_))
        for sz in (-1, 1): g.solid(((a_ + b_) / 2, y0, sz * 11.95), (b_ - a_, wa - y0, 4.1), 0, h2=wb - y0)


def corner_east(g, d, out):
    """东桥头两角的护墙（世界 x 1336~1340，|z| 14~15.6）：岛海堤（乱石墙 + 浅色压顶 + 不锈钢栏杆）绕过来包住桥端，
       把桥面边、东锚箱和岛海堤栏杆之间的缝封死（人不会从桥头掉进海里）；顶面和人行道齐平，角上一根矮灯柱"""
    x0, x1 = XE - 3.8, XE + .2; xm = (x0 + x1) / 2; S_ = C(.74, .72, .68); Kc = C(.90, .89, .86); R_ = C(.80, .83, .86)
    ya, yb = float(deck_y(x0)) + .22, float(walk_y(x1)); zi, zo = HALF, 15.6
    for sz in (-1, 1):
        zc = sz * (zi + zo) / 2
        g.slab(V(x0, ya, sz * zi), V(x1, yb, sz * zi), V(x1, yb, sz * zo), V(x0, ya, sz * zo), SLAB_L, PAVE, n=UP)                  # 顶面石板（= 人行道面）
        g.slab(V(x0, ya, sz * zo), V(x1, yb, sz * zo), V(x1, -7.0, sz * zo), V(x0, -7.0, sz * zo), STONEWALL, S_, dim(S_, .7), n=V(0, 0, sz))   # 朝海乱石墙
        g.slab(V(x1, yb, sz * zi), V(x1, yb, sz * zo), V(x1, -.2, sz * zo), V(x1, -.2, sz * zi), STONEWALL, S_, dim(S_, .8), n=V(1, 0, 0))
        zr = sz * (zo - .3)
        g.beam(V(x0, ya + .15, zr), V(x1, yb + .15, zr), .6, .3, CURB, Kc)                                                     # 压顶
        g.beam(V(x0, ya + 1.1, zr), V(x1, yb + 1.1, zr), .07, .07, FLAT, R_); g.beam(V(x0, ya + .6, zr), V(x1, yb + .6, zr), .04, .04, FLAT, dim(R_, .9))
        for x in np.linspace(x0 + .3, x1 - .15, 4):
            y = float(np.interp(x, [x0, x1], [ya, yb])); d.beam(V(x, y + .3, zr), V(x, y + 1.1, zr), .05, .05, FLAT, dim(R_, .85))
        px, pz = x1 - .35, sz * (zi + .4); y = yb                                                                            # 角上矮灯柱（和岛上步道灯同色）
        g.prism(V(px, y, pz), 8, .14, .11, .95, FLAT, C(.30, .33, .38), C(.36, .39, .44)); g.box(V(px, y + .95, pz), (.3, .22, .3), 0, FLAT, C(1.0, .92, .80, 1.0), C(1.0, .92, .80, 1.0))
        g.box(V(px, y + 1.17, pz), (.38, .06, .38), 0, FLAT, C(.30, .33, .38)); out.append((px - .3, y + 1.05, pz - sz * .8))   # 光落在灯柱旁的人行道上（避开灯柱自己的碰撞）
        g.solid((xm, -7.0, zc), (x1 - x0, 7.0 + ya, zo - zi), 0, h2=7.0 + yb)                                                 # 护墙体（顶 = 人行道面）
        g.solid((xm, min(ya, yb), zr), (x1 - x0, ya + 1.3 - min(ya, yb), .6), 0, h2=yb + 1.3 - min(ya, yb))                # 栏杆挡人 1.3 米
        g.solid((px, y, pz), (.3, 1.25, .3))


XR = XE - 3.95                   # 东端检修带回折栏杆（局部 x，世界 1335.85）：贴着东桥头护墙西沿、横在东锚箱内侧面前


def gate_east(g, d):
    """东端检修带的回折栏杆：栏杆（|z| 12.3）外面那条 |z| 12.6~14 的检修带到这里横着封死，接上东锚箱内侧面（|z| 14.2）。
       桥尾人行道 / 东桥头护墙上的人不会顺着检修带往西走出去（锚箱以西检修带外沿没有挡，会掉进海里 / 掉到海上铁路上）。
       样子：和桥栏杆同一套橙红扶手 + 竖杆，中间一扇带「检修通道」白牌的小门（锁死），两头立柱；碰撞 1.52 米高，和桥栏杆一样"""
    y = float(deck_y(XR)); z0, z1 = ZR, 14.2                                                  # 从桥栏杆中心横到锚箱面
    for sz in (-1, 1):
        a, b = sz * z0, sz * z1
        d.beam(V(XR, y + 1.40, a), V(XR, y + 1.40, b), .14, .08, FLAT, np.clip(dim(ORG, 1.08), 0, 1), ORG)          # 扶手（和桥栏杆扶手同高同截面）
        d.beam(V(XR, y + .66, a), V(XR, y + .66, b), .06, .08, FLAT, dim(ORG, .9))
        d.beam(V(XR, y + .20, a), V(XR, y + .20, b), .06, .08, FLAT, dim(ORG, .85))
        for z in np.linspace(z0 + .25, z1 - .22, 8): d.box(V(XR, y + .2, sz * z), (.06, 1.16, .06), 0, FLAT, dim(ORG, .95))   # 竖杆
        for z in (z0 + .02, z1 - .08): d.box(V(XR, y + .12, sz * z), (.16, 1.38, .16), 0, FLAT, dim(ORG, .85), ORG)       # 两头立柱
        zm = sz * (z0 + z1) / 2
        d.box(V(XR - .05, y + .9, zm), (.03, .34, .62), 0, FLAT, C(.94, .94, .93), C(.94, .94, .93))               # 「检修通道」白牌（两面）
        d.box(V(XR - .07, y + 1.13, zm), (.02, .08, .62), 0, FLAT, ORG, ORG)
        d.box(V(XR, y + .78, sz * (z0 + .9)), (.10, .16, .08), 0, FLAT, STEEL_D, STEEL)                                    # 门锁
        g.solid((XR, y - .3, sz * (z0 + z1) / 2 + sz * .02), (.3, 1.82, z1 - z0 + .5))                                   # |z| 12.05~14.47：压住桥栏杆碰撞、伸进锚箱


def far():
    """远景简模（局部坐标，bake_up 照 PLACE["bridge"] 摆进 lo 表）：桥面闭合断面 15 米一段、桁架外包盒、两塔（每柱四段 + 四道横梁 + 承台）、
       主缆每侧一根粗管、锚碇 / 锚箱 / 桥尾 / 墩台用盒子。所有面都比整模往里收 2~5 厘米：bake_up 还没把整模从 lo 里拿掉之前两份叠着也不闪面。不带碰撞"""
    g = G(); e = .03
    xs = np.unique(np.r_[np.arange(-L2, XE, 15.0), XE])
    loft(g, xs, [(-HALF + e, -e), (HALF - e, -e), (HALF - e, -.70), (HALF - e, -SLAB + e), (-HALF + e, -SLAB + e), (-HALF + e, -.70), (-HALF + e, -e)], FLAT,          # 顶面压在路面下 3 厘米；侧面下半截 = 檐口 LED 线
         [C(.50, .51, .55), ORG, LED, ORG_S, LED, ORG])
    xt = np.unique(np.r_[np.arange(-L2 + 1, TR0, 15.0), np.linspace(TR0, TR1, 5)])                                  # 桁架外包（收高段 6 米一节）
    Y = deck_y(xt); B = Y - (SLAB + (4.3 - SLAB) * tdepth(xt)) + e; T = Y - SLAB + e; zt = CZ - .1
    for a, b, ta, tb, ba, bb in zip(xt[:-1], xt[1:], T[:-1], T[1:], B[:-1], B[1:]):
        for sz in (-1, 1): g.slab(V(a, ta, sz * zt), V(b, tb, sz * zt), V(b, bb, sz * zt), V(a, ba, sz * zt), FLAT, ORG_T, n=V(0, 0, sz))
        g.slab(V(a, ba, -zt), V(b, bb, -zt), V(b, bb, zt), V(a, ba, zt), FLAT, dim(ORG_T, .7), n=-UP)
    SEC = [-3.0, 22.0, 44.0, 63.0, TOP]
    for x in (-TX, TX):
        for sz in (-1, 1):
            for k in range(4):
                y0, y1 = SEC[k], SEC[k + 1]; st = .3 * k + .1; zc0, wx0, wz0 = leg_dims(y0); zc1, wx1, wz1 = leg_dims(y1)
                g.beam(V(x, y0, sz * zc0), V(x, y1, sz * zc1), (wx0 + wx1) / 2 - st, (wz0 + wz1) / 2 - st, FLAT, tower_col((y0 + y1) / 2))
            zc, wx, wz = leg_dims(TOP); g.box(V(x, TOP - .1, sz * zc), (wx - 1.0, 1.4, wz - 1.0), 0, FLAT, tower_col(TOP), tower_col(TOP))
            g.box(V(x, TOP + 4.6, sz * CZ), (.55, .5, .55), 0, FLAT, AVI, AVI, sides=15)                                    # 航空灯
        dk = float(deck_y(x)); flat_deck = tdepth(x) < .05; yd = (dk - SLAB - 2.45, dk - SLAB - .05) if flat_deck else (dk - 6.8, dk - 4.4)
        for y0, y1, th in ((TOP - 7.6, TOP - .2, 3.8), (52.0, 55.8, 3.2), (29.5, 33.3, 3.2), (yd[0], yd[1], 3.4)):
            zi = leg_dims((y0 + y1) / 2)[0] - leg_dims((y0 + y1) / 2)[2] / 2 + .5
            g.box(V(x, y0 + e, 0), (th - 2 * e, y1 - y0 - 2 * e, 2 * zi), 0, FLAT, tower_col((y0 + y1) / 2), tower_col((y0 + y1) / 2), sides=15)
        g.box(V(x, -3.5, 0), (12.4, .2, 2 * LEG0 + 12.0), 0, FLAT, CON, CON, sides=15)
    xc = np.r_[np.linspace(-ANC, -SPLAY, 4), np.linspace(-SPLAY, -TX, 5)[1:], np.linspace(-TX, TX, 15)[1:], np.linspace(TX, ANC_E, 5)[1:]]
    for sz in (-1, 1):
        P = np.stack([xc, cable_y(xc), sz * cable_z(xc)], 1); g.tube(P, CAB_R - .05, ORG_C, k=5)
    for sz in (-1, 1):
        zc = sz * (14.4 + 25.5) / 2; g.box(V(-137.0, -3.0, zc), (30.0 - 2 * e, 3.6 + OYW - e, 11.1 - 2 * e), 0, FLAT, dim(CON, .8), CON)
        g.box(V(-141.0, 1.1 + OYW, sz * ZA), (14.0 - 2 * e, 6.8 - e, 6.6 - 2 * e), 0, FLAT, dim(CON, .9), CON)
        g.box(V(-146.0, 1.1 + OYW, sz * 23.4), (3.3, 18.0, 3.3), 0, FLAT, dim(ORG, .95), ORG); g.box(V(-146.0, 19.1 + OYW, sz * 23.4), (1.4, 1.0, 1.4), 0, FLAT, BULB, BULB)
        top = float(deck_y(108.5)) + 3.4; g.box(V(108.5, -3.0, sz * ZE), (9.0 - 2 * e, top + 3.0 - e, 3.4 - 2 * e), 0, FLAT, dim(CON, .75), CON)
        g.box(V(XE - 1.9, -3.0, sz * 14.8), (3.8 - 2 * e, 3.0 + float(deck_y(XE - 1.9)), 1.6 - 2 * e), 0, FLAT, C(.62, .60, .57), C(.74, .72, .68))
    g.box(V(-149.0, -3.0, 0), (3.9, float(deck_y(-149.0)) - 4.3 - .05 + 3.0, 28.6), 0, FLAT, dim(CON, .75), CON, sides=15)
    xt2 = np.array([XE, XTAIL]); loft(g, xt2, [(-HALF + e, -e), (HALF - e, -e)], FLAT, [C(.50, .51, .55)])                    # 桥尾
    return g


def ends(g):
    """两头的墩台：西端过渡墩（墙式，接在两座锚碇底座中间，托桁架端 + 引桥梁端）；东端桥台（贴岛西沿海堤，托扁钢箱端）"""
    x = -149.0; top = float(deck_y(x)) - 4.3 - .05
    shaft(g, x, 0, 0, -10.0, top, 4.0, 28.8, 3.8, 28.6, flx=5, flz=0, c0=dim(CON, .70), c1=dim(CON, .95), dep=.25, m=1.0)
    g.bevel(V(x, top - .5, 0), (4.4, .5, 29.0), c=dim(CON, .9), b=.08); g.box(V(x, -4.4, 0), (4.2, 1.6, 29.0), 0, FLAT, CON_W, dim(CON_W, 1.2), sides=3)
    for zz in (-CZ, CZ): g.box(V(x + .5, top, zz), (1.4, .05, 1.4), 0, FLAT, STEEL_D, STEEL)
    g.solid((x, -10.0, 0), (4.0, top + 10.0, 28.8))
    x = XE - 1.5; top = float(deck_y(XE)) - SLAB - .02
    g.box(V(x, -7.0, 0), (3.0, top + 7.0, 28.6), 0, FLAT, CON_W, CON, sides=15); g.solid((x, -7.0, 0), (3.0, top + 7.0, 28.6))


def build(seed=0):
    s = G(); d = G(); lamp = []
    deck(s); end_cap(s, XE, 1); truss(s, d); cables(s, d)
    for x in (-TX, TX): tower(s, x)
    anchorage(s, -1); anchor_east(s, lamp); ends(s); tail(s, d); corner_east(s, d, lamp); gate_east(s, d)
    railing(d); joint_teeth(d, JOINTS); lamps(d, lamp)
    solids_deck(s, XS)
    for sz in (-1, 1):                                                                        # 西锚室墙灯：照人行道出入口
        for lx in (135.6, 146.4): lamp.append((-lx, 2.9 + OYW, sz * (ZA - 3.7)))
    return {"size": (300.0, 56.0), "static": s, "detail": d, "anim": [], "lamps": lamp, "far": far()}


def report():
    x = np.arange(-L2, XTAIL + .01, .5); y = deck_y(x); g = np.gradient(y, x); g2 = np.diff(deck_y(np.arange(-265, XTAIL + .01, 2.0))) / 2
    print("纵断面 PVI（世界 x, y, 竖曲线长）：", [(round(a, 1), round(b, 2), round(L, 1)) for a, b, L, _, _ in PVI[1:-1]])
    print("桥面 最大坡 %.2f%%  相邻 2 米坡度差最大 %.3f%%  跨中顶 %.2f（世界 x %.1f）" % (100 * np.abs(g).max(), 100 * np.abs(np.diff(g2)).max(), y.max() + BY, x[np.argmax(y)] + BX))
    for xw in (1075, 1140, 1225, 1260, 1283, 1288.64, 1290, 1291.36, 1310, 1335, 1340, 1352):
        xl = xw - BX; print("   世界 x %7.2f  路面 %6.2f  坡 %6.2f%%  结构底 %6.2f" % (xw, deck_y(xl) + BY, 100 * float(np.interp(xl, x, g)), deck_y(xl) + BY - (SLAB + (4.3 - SLAB) * float(tdepth(xl)))))
    print("西锚碇抬高 %.2f  西入锚 y %.2f  东入锚 (%.1f, %.2f)  主缆最低 %.2f（离桥面 %.2f）" % (OYW, ANC_Y + BY, ANC_E + BX, ANC_YE + BY, LOW + BY, LOW - float(deck_y(0))))


if __name__ == "__main__":
    report()
    r = build(); print({k: (tris(v) if isinstance(v, G) else v) for k, v in r.items() if k != "lamps"}, "solids", len(r["static"].solids), len(r["detail"].solids), "lamps", len(r["lamps"]))
    P = r["static"].arrays()[0]; Pd = r["detail"].arrays()[0]; print("最东顶点（世界 x）：轮廓 %.2f  细节 %.2f" % (P[:, 0].max() + BX, Pd[:, 0].max() + BX))
