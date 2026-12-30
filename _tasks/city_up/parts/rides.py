"""CU-01 海湾新城游乐园 · 游乐小件（rides）：旋转木马、跳楼机、飞椅、游乐园大门、小吃摊、气球推车。
   接口见 _tasks/city_up/PARTS.md：build() 顶层 static / detail 留空，各件在 "items" 里，每件 {size, static, detail, anim, lamps}。
   每件原点 = 占地中心、地面 y = 0、正面朝 +z。转盘 rpm 为正 = 绕 +y 右手转（俯视逆时针），木马 / 飞椅都朝这个方向跑。
   样板间：python _tasks/city_up/parts/rides.py [机位…] [gl] [night]"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(HERE + "/../../city_machi"))
from kit import *
import numpy as np
import atlas

TAU = 2 * np.pi
# ---- 色板：大面低饱和（象牙白、石色、海军蓝），点缀高饱和（珊瑚红、柠檬黄、天蓝、薄荷、丁香紫、粉），夜里靠灯泡和霓虹面
IVORY = C(.95, .92, .85); STONE = C(.78, .76, .72); NAVY = C(.17, .21, .38); GOLD = C(.92, .72, .34); BRASS = C(.86, .70, .40)
CORAL = C(.91, .33, .32); PINK = C(.96, .56, .70); SKY = C(.40, .70, .93); LEMON = C(.98, .83, .30); MINT = C(.45, .84, .70)
LILAC = C(.64, .52, .88); TEAL = C(.13, .58, .64); ORANGE2 = C(.97, .56, .22); CREAMW = C(.97, .95, .90)
BULB = C(1.0, .88, .60, .9); BULBW = C(1.0, .95, .85, .9); RED_L = C(1.0, .25, .18, 1.0)


def lit(c, e, k=0.0):
    """同色加自发光；k = 往白里提多少"""
    c = mix(c, C(1, 1, 1), k); c[3] = 1 - e; return c


def ofs(c, k): c = np.array(c, float); c[:3] = np.clip(c[:3] * k, 0, 1); return c


# ================================================================ 私有几何小函数
def rev(g, prof, k, col, ctr=(0, 0, 0), rot=0.0, flip=False):
    """旋转面：prof = [(半径, 高)]，沿轮廓往上走时法线朝外；flip = 朝里（从里面 / 下面看的面）。col：一个色 / 每段一个色的列表 / f(段, 角序号)"""
    ctr = np.asarray(ctr, float); a = np.arange(k + 1) * TAU / k + rot; ca, sa = np.cos(a), np.sin(a)
    for j in range(len(prof) - 1):
        (r0, y0), (r1, y1) = prof[j], prof[j + 1]; dr, dy = r1 - r0, y1 - y0; L = np.hypot(dr, dy)
        if L < 1e-6: continue
        nr, ny = dy / L, -dr / L
        if flip: nr, ny = -nr, -ny
        A = ctr + np.stack([r0 * ca, np.full(k + 1, y0), r0 * sa], 1); B = ctr + np.stack([r1 * ca, np.full(k + 1, y1), r1 * sa], 1); N = np.stack([nr * ca, np.full(k + 1, ny), nr * sa], 1)
        if callable(col): cc = np.array([col(j, i) for i in range(k)], float)
        else: cc = np.broadcast_to(np.asarray(col[j] if isinstance(col, list) else col, float), (k, 4))
        g.raw([A[:-1], A[1:], B[1:], B[:-1]], [N[:-1], N[1:], N[1:], N[:-1]], [cc, cc, cc, cc])


def disc(g, ctr, r, k, c, layer=FLAT, down=False, rot=0.0):
    ctr = np.asarray(ctr, float); a = np.arange(k + 1) * TAU / k + rot; P = ctr + np.stack([r * np.cos(a), 0 * a, r * np.sin(a)], 1); n = V(0, -1, 0) if down else UP
    for i in range(0, k, 2): g.flat(ctr, P[i], P[i + 1], P[min(i + 2, k)], n, layer, c)


def tri(g, T, c, ctr=None):
    """直接塞三角形（不走 quads，省掉退化的半个四边形）：T = (k, 3, 3)；ctr 给了就把法线翻成背着 ctr。绕序跟 quads 一样（从法线一侧看顺时针）"""
    T = np.array(T, float).reshape(-1, 3, 3); k = len(T); n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); n /= np.maximum(np.linalg.norm(n, axis=1)[:, None], 1e-9)
    if ctr is not None: n *= np.where(((T.mean(1) - np.asarray(ctr, float)) * n).sum(1) < 0, -1.0, 1.0)[:, None]
    ccw = (np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]) * n).sum(1) > 0; T[ccw] = T[ccw][:, [0, 2, 1]]
    g.P.append(T.reshape(-1, 3)); g.Nn.append(np.repeat(n, 3, 0)); g.U.append(np.zeros((3 * k, 2))); g.L.append(np.full(3 * k, float(FLAT)))
    g.C.append(np.broadcast_to(np.asarray(c, float), (3 * k, 4)).copy()); g.I.append(g.n + np.arange(3 * k)); g.n += 3 * k


_OCT = None


def bulb(g, p, s=.13, c=BULB):
    """灯泡：八面体（8 个三角，比转 45° 的方块少 4 个、轮廓更圆），竖向略长"""
    global _OCT
    if _OCT is None:
        t, b = V(0, .62, 0), V(0, -.62, 0); e = [V(.5 * np.cos(a), 0, .5 * np.sin(a)) for a in np.arange(4) * TAU / 4 + TAU / 8]
        _OCT = np.array([[t, e[(i + 1) % 4], e[i]] for i in range(4)] + [[b, e[i], e[(i + 1) % 4]] for i in range(4)])
    p = np.asarray(p, float); tri(g, _OCT * s + p, c, p)


def ring_pts(r, y, n, rot=0.0, a0=0.0, a1=TAU):
    a = a0 + (np.arange(n) + .5) * (a1 - a0) / n + rot; return [V(r * np.cos(t), y, r * np.sin(t)) for t in a]


def scallop(g, r, y, h0, dip, n, per, cols, both=True, rot=0.0):
    """垂边（帐篷的波浪下摆）：顶在 y，平的部分高 h0，每个波往下再垂 dip；cols 轮流上色；both = 里外两面"""
    k = n * per; a = np.arange(k + 1) * TAU / k + rot; f = (np.arange(k + 1) % per) / per; yb = y - h0 - dip * np.sin(np.pi * f)
    T = np.stack([r * np.cos(a), np.full(k + 1, y), r * np.sin(a)], 1); B = np.stack([r * np.cos(a), yb, r * np.sin(a)], 1); N = np.stack([np.cos(a), 0 * a, np.sin(a)], 1)
    cc = np.array([cols[(i // per) % len(cols)] for i in range(k)], float); cb = cc.copy(); cb[:, :3] *= .82
    g.raw([B[:-1], B[1:], T[1:], T[:-1]], [N[:-1], N[1:], N[1:], N[:-1]], [cb, cb, cc, cc])
    if both: ci = cc.copy(); ci[:, :3] *= .7; g.raw([B[:-1], B[1:], T[1:], T[:-1]], [-N[:-1], -N[1:], -N[1:], -N[:-1]], [ci, ci, ci, ci])
    return [V(r * np.cos(t), y - h0 - dip + .02, r * np.sin(t)) for t in a[:-1][::per] + np.pi / n]


def shield(g, c0, u, n, c, ce):
    """顶棚上的盾形小牌：下方上尖（五边形）两面 + 中间一块亮的圆宝石"""
    P = [c0 - u * .42, c0 + u * .42, c0 + u * .42 + UP * .5, c0 + UP * .85, c0 - u * .42 + UP * .5]
    for sg, cc in ((1, c), (-1, ofs(c, .7))):
        o = n * .03 * sg; g.slab(P[0] + o, P[1] + o, P[2] + o, P[4] + o, FLAT, ofs(cc, .9), cc, n=n * sg); g.slab(P[4] + o, P[2] + o, P[3] + o, P[3] + o, FLAT, cc, n=n * sg)
    g.slab(c0 - u * .2 + n * .05 + UP * .18, c0 + u * .2 + n * .05 + UP * .18, c0 + u * .2 + n * .05 + UP * .58, c0 - u * .2 + n * .05 + UP * .58, FLAT, ce, n=n)


def side(m):
    """八棱柱某一面的 (右方向 u, 外法线 n)：m = 面中心的角"""
    n = V(np.cos(m), 0, np.sin(m)); return np.cross(UP, n), n


def addm(dst, src, M, t):
    """带任意 3×3 转动并进来（飞椅链子要往外甩，G.add 只能绕 y 转）"""
    P, N, U, L, Cc, I = src.arrays(); M = np.asarray(M, float); dst.P.append(P @ M.T + np.asarray(t, float)); Nn = N @ M.T; dst.Nn.append(Nn / np.maximum(np.linalg.norm(Nn, axis=1)[:, None], 1e-9))
    dst.U.append(U); dst.L.append(L); dst.C.append(Cc); dst.I.append(I + dst.n); dst.n += len(P)


def Ry(a): c, s = np.cos(a), np.sin(a); return np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]])   # 绕 y：x→(c,0,s)
def Rz(a): c, s = np.cos(a), np.sin(a); return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def planter(g, p, yaw, w, d, rng, h=.5, cols=None):
    """花坛：倒角石槽 + 深色土面 + 两团灌木 + 灌木表面撒一把小花（八面体点，三色），朝向 yaw"""
    cols = cols or [C(.98, .55, .72), C(.98, .96, .92), C(.99, .82, .30)]; q = G()
    q.bevel(V(0, 0, 0), (w, h, d), 0, FLAT, ofs(IVORY, .9), .03, bed=(.06 - w / 2, w / 2 - .06, .06 - d / 2, d / 2 - .06, C(.30, .22, .17)))
    nb = max(1, int(round(w / 1.1))); xs = (np.arange(nb) + .5) / nb - .5
    for k, ox in enumerate(xs):
        c = V(ox * w, h + .04, 0); r = np.array([w / nb * .56, .26 + .05 * (k % 2), d * .40]); q.blob(c, r, C(.17, .38, .24), C(.42, .68, .36), seg=7, rings=3, bump=.12, seed=k + 5)
        for j in range(9):
            th = rng.uniform(.25, 1.15); ph = rng.uniform(0, TAU); D = V(np.sin(th) * np.cos(ph), np.cos(th), np.sin(th) * np.sin(ph))
            bulb(q, c + D * r * 1.02, .085, lit(cols[j % len(cols)], .12))
    g.add(q, p, yaw)


def post(g, x, z, y0, h, r, c, k=6, cap=None):
    g.prism(V(x, y0, z), k, r, r, h, FLAT, ofs(c, .8), c)
    if cap is not None: bulb(g, (x, y0 + h + r * 1.2, z), r * 2.6, cap)


def arc_fence(g, r, h, a0, a1, step, c, cap=GOLD, rail=None):
    """圆弧栏杆（a0→a1，角度弧度；z = r sin a）"""
    n = max(2, int(abs(a1 - a0) * r / step) + 1); a = np.linspace(a0, a1, n); rail = c if rail is None else rail
    for t in a: post(g, r * np.cos(t), r * np.sin(t), 0, h, .05, c, 6, cap)
    m = max(4, int(abs(a1 - a0) * r / 1.2)); b = np.linspace(a0, a1, m)
    for y in (h - .04, h * .5): g.tube([V(r * np.cos(t), y, r * np.sin(t)) for t in b], .035, rail, 6)


def line_fence(g, p0, p1, h, step, c, cap=None, rail=None):
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float); n = max(2, int(np.linalg.norm(p1 - p0) / step) + 1); rail = c if rail is None else rail
    for t in np.linspace(0, 1, n): q = p0 + (p1 - p0) * t; post(g, q[0], q[2], 0, h, .05, c, 6, cap)
    for y in (h - .04, h * .5): g.tube([p0 + V(0, y, 0), p1 + V(0, y, 0)], .035, rail, 6)


# ---- 方块拼字：5×7 格的笔画（中线折线，两头各伸出半个笔宽），一笔 = 一根方条，正面整面发光
FONT = {
    "A": [[(.7, .6), (2.5, 6.4), (4.3, .6)], [(1.4, 2.6), (3.6, 2.6)]],
    "B": [[(.6, .6), (.6, 6.4)], [(.6, 6.4), (3.3, 6.4), (4.2, 5.5), (4.2, 4.5), (3.3, 3.6), (.6, 3.6)], [(3.3, 3.6), (4.4, 2.7), (4.4, 1.5), (3.5, .6), (.6, .6)]],
    "C": [[(4.4, 6.4), (1.6, 6.4), (.6, 5.4), (.6, 1.6), (1.6, .6), (4.4, .6)]],
    "D": [[(.6, .6), (.6, 6.4)], [(.6, 6.4), (2.9, 6.4), (4.4, 4.9), (4.4, 2.1), (2.9, .6), (.6, .6)]],
    "E": [[(.6, .6), (.6, 6.4)], [(.6, 6.4), (4.4, 6.4)], [(.6, 3.5), (3.6, 3.5)], [(.6, .6), (4.4, .6)]],
    "F": [[(.6, .6), (.6, 6.4)], [(.6, 6.4), (4.4, 6.4)], [(.6, 3.5), (3.6, 3.5)]],
    "G": [[(4.4, 5.6), (3.6, 6.4), (1.6, 6.4), (.6, 5.4), (.6, 1.6), (1.6, .6), (4.4, .6), (4.4, 3.2), (2.8, 3.2)]],
    "I": [[(2.5, .6), (2.5, 6.4)], [(1.2, 6.4), (3.8, 6.4)], [(1.2, .6), (3.8, .6)]],
    "K": [[(.6, .6), (.6, 6.4)], [(.6, 3.0), (4.4, 6.4)], [(2.0, 4.2), (4.4, .6)]],
    "L": [[(.6, 6.4), (.6, .6), (4.4, .6)]],
    "N": [[(.6, .6), (.6, 6.4), (4.4, .6), (4.4, 6.4)]],
    "O": [[(1.6, 6.4), (3.4, 6.4), (4.4, 5.4), (4.4, 1.6), (3.4, .6), (1.6, .6), (.6, 1.6), (.6, 5.4), (1.6, 6.4)]],
    "P": [[(.6, .6), (.6, 6.4)], [(.6, 6.4), (3.4, 6.4), (4.4, 5.4), (4.4, 4.2), (3.4, 3.2), (.6, 3.2)]],
    "R": [[(.6, .6), (.6, 6.4)], [(.6, 6.4), (3.4, 6.4), (4.4, 5.4), (4.4, 4.4), (3.4, 3.4), (.6, 3.4)], [(2.4, 3.4), (4.4, .6)]],
    "S": [[(4.4, 6.4), (1.6, 6.4), (.6, 5.4), (.6, 4.4), (1.6, 3.5), (3.4, 3.5), (4.4, 2.6), (4.4, 1.6), (3.4, .6), (.6, .6)]],
    "T": [[(.3, 6.4), (4.7, 6.4)], [(2.5, 6.4), (2.5, .6)]],
    "U": [[(.6, 6.4), (.6, 1.6), (1.6, .6), (3.4, .6), (4.4, 1.6), (4.4, 6.4)]],
    "W": [[(.4, 6.4), (1.2, .6), (2.5, 3.6), (3.8, .6), (4.6, 6.4)]],
    "Y": [[(.6, 6.4), (2.5, 3.4)], [(4.4, 6.4), (2.5, 3.4)], [(2.5, 3.6), (2.5, .6)]],
}


def bar(g, a, b, w, z0, z1, cs, cf, cb):
    """xy 平面里一根方条（a→b，宽 w，两头伸出 w/2），厚 z0→z1；正面 cf、侧面 cs、背面 cb"""
    a, b = np.asarray(a, float), np.asarray(b, float); t = b - a; L = np.linalg.norm(t); t = t / L if L > 1e-6 else np.array([0., 1.]); n = np.array([-t[1], t[0]]); e = w / 2
    q = [a - t * e - n * e, b + t * e - n * e, b + t * e + n * e, a - t * e + n * e]; F = [V(p[0], p[1], z1) for p in q]; Bk = [V(p[0], p[1], z0) for p in q]
    g.slab(F[0], F[1], F[2], F[3], FLAT, cf, n=V(0, 0, 1)); g.slab(Bk[0], Bk[3], Bk[2], Bk[1], FLAT, cb, n=V(0, 0, -1))
    for i in range(4):
        j = (i + 1) % 4; d = (q[j] + q[i]) / 2 - (q[0] + q[2]) / 2; nn = V(d[0], d[1], 0); sc = ofs(cs, .86 + .14 * np.sign(d[1]) * (abs(d[1]) > abs(d[0])))
        g.slab(Bk[i], Bk[j], F[j], F[i], FLAT, sc, n=nn)


def neon(c, k=1.7):
    """往饱和里推：夜里自发光 ×2 时不至于冲成白"""
    c = np.array(c, float); m = c[:3].max(); c[:3] = np.clip(m - (m - c[:3]) * k, 0, 1); return c


def word(text, h, d, cols, track=1.0, glow=.9):
    """一行方块字：字高 h（7 格），厚 d；中心在 x = 0、字底 y = 0、正面 z = d/2。cols 轮流给每个字上色。返回 (G, 总宽)"""
    s = h / 7; g = G(); xs = []; x = 0.0; ci = 0
    for ch in text:
        if ch == " ": x += 3 * s; continue
        xs.append((ch, x, cols[ci % len(cols)])); ci += 1; x += (5 + track) * s
    W = x - track * s
    for ch, x0, c in xs:
        cf = lit(neon(c), glow * .85, .05); cs = lit(ofs(neon(c, 1.3), .8), .3); cb = lit(ofs(c, .55), .15)
        for poly in FONT[ch]:
            for p, q in zip(poly[:-1], poly[1:]): bar(g, (x0 - W / 2 + p[0] * s, p[1] * s), (x0 - W / 2 + q[0] * s, q[1] * s), 1.2 * s, -d / 2, d / 2, cs, cf, cb)
    return g, W


# ================================================================ 旋转木马（直径 16 米）
def horse(body, mane, saddle, pose=0.0):
    """木马：朝 +z，原点在立杆上、身子中心；约 1.7 米长"""
    g = G(); hoof = C(.30, .22, .18); gold = GOLD
    g.blob(V(0, 0, 0), (.26, .27, .56), ofs(body, .8), body, seg=6, rings=4)
    g.beam(V(0, .05, .38), V(0, .58, .70), .22, .26, FLAT, body)                       # 脖子
    g.beam(V(0, .62, .64), V(0, .42, 1.0), .19, .22, FLAT, body)                       # 头
    g.beam(V(0, .14, .30), V(0, .74, .62), .07, .16, FLAT, mane)                       # 鬃毛
    g.box(V(0, .24, -.06), (.48, .07, .46), 0, FLAT, saddle, top=FLAT, topc=ofs(saddle, 1.1))   # 鞍
    g.box(V(0, .05, -.05), (.56, .22, .38), 0, FLAT, ofs(saddle, .9))                  # 鞍褥
    g.beam(V(0, .08, -.50), V(0, -.36, -.78), .09, .12, FLAT, mane)                    # 尾
    k = .35 * np.sin(pose)
    for x, a, b, c in ((.11, V(.11, -.12, .36), V(.11, -.42, .62 + k), V(.11, -.66, .50 + k)), (-.11, V(-.11, -.12, .36), V(-.11, -.46, .52), V(-.11, -.74, .44))):
        g.beam(a, b, .08, .09, FLAT, body); g.beam(b, c, .07, .08, FLAT, body, hoof)
    for x in (.11, -.11): g.beam(V(x, -.14, -.34), V(x, -.70, -.66 + k * .5), .09, .1, FLAT, body)
    return g


def carousel(seed=0):
    rng = np.random.default_rng(seed); st, de, sp = G(), G(), G()
    # ---- 静：石台 + 三级台阶 + 外圈铜栏杆
    rev(st, [(8.7, 0), (8.7, .34), (8.55, .48), (7.7, .48)], 32, [ofs(STONE, .72), STONE, ofs(STONE, 1.05)])
    rev(st, [(8.72, .30), (8.72, .36)], 32, GOLD)
    for i, (h, z) in enumerate(((.32, 8.72), (.16, 9.1))): st.bevel(V(0, 0, z), (3.4 + .4 * i, h, .76 if i == 0 else .4), 0, FLAT, STONE, .02)
    arc_fence(de, 9.9, 1.05, np.radians(100), np.radians(440), 1.6, CREAMW, GOLD, BRASS)
    for a in (0, np.pi / 3, -np.pi / 3): st.solid((0, 0, 0), (15.0, .48, 8.66), a)     # 三块转 60° 的长方 = 半径 7.5~8.66 的十二边形
    st.solid((0, 0, 8.9), (3.4, .32, .8))
    # 转盘本身会转、不写碰撞；但盘面和中柱是绕轴对称的，用静止的盒子顶住（人站上去在 0.86 米，不会陷进转盘里；中柱挡人）
    for a in (0, np.pi / 3, -np.pi / 3): st.solid((0, .48, 0), (13.4, .38, 7.75), a)
    st.solid((0, .86, 0), (2.8, 5.4, 2.8)); st.solid((0, .86, 0), (2.8, 5.4, 2.8), np.pi / 4)
    # 入口拱：两根柱 + 拱牌 CAROUSEL + 灯泡
    for x in (-1.9, 1.9):
        de.bevel(V(x, 0, 9.9), (.34, 2.9, .34), 0, FLAT, CREAMW, .03); de.prism(V(x, 2.9, 9.9), 8, .2, 0, .5, FLAT, CORAL); bulb(de, (x, 3.5, 9.9), .18, BULB)
    de.bevel(V(0, 2.25, 9.9), (4.2, .72, .16), 0, FLAT, NAVY, .02)
    wg, _ = word("CAROUSEL", .42, .08, [LEMON, PINK, SKY, MINT], glow=.85); de.add(wg, (0, 2.4, 10.04))
    for x in np.linspace(-1.95, 1.95, 11): bulb(de, (x, 3.05, 9.9), .12)
    for x in np.linspace(-1.95, 1.95, 11): bulb(de, (x, 2.22, 10.0), .09, BULBW)
    # 外圈小花坛 + 票价牌
    for a in (np.radians(60), np.radians(120)):
        x, z = 11.0 * np.cos(a), 11.0 * np.sin(a); planter(de, V(x, 0, z), -a + np.pi / 2, 1.6, .8, rng)
    # ---- 转盘（anim spin，pivot = 原点）
    rev(sp, [(7.75, .5), (7.75, .80), (7.6, .86)], 32, lambda j, i: ofs([CORAL, IVORY][i % 2], .85 if j == 0 else 1.0) if j == 0 else GOLD)
    disc(sp, V(0, .86, 0), 7.6, 32, C(.78, .60, .44), WOOD)
    rev(sp, [(1.62, .86), (1.62, 1.1)], 8, GOLD, rot=np.pi / 8)
    sp.prism(V(0, 1.1, 0), 8, 1.55, 1.55, 5.2, FLAT, ofs(IVORY, .9), IVORY, cap=False, rot=np.pi / 8)
    for i in range(8):
        m = i * TAU / 8 + np.pi / 4; u, n = side(m); c0 = n * 1.432
        sp.face(c0 + n * .03 - u * .4 + UP * 2.0, u, .8, 2.4, n, FLAT, lit(SKY, .35, .2), lit(LILAC, .35, .3))
        sp.strip(c0 - u * .46 + UP * 1.9, u, n, .92, .1, .05, GOLD); sp.strip(c0 - u * .46 + UP * 4.4, u, n, .92, .1, .05, GOLD)
        sp.face(c0 + n * .03 - u * .45 + UP * 4.9, u, .9, .6, n, FLAT, [CORAL, TEAL][i % 2], [CORAL, TEAL][i % 2])
        bulb(sp, c0 + n * .06 + UP * 4.62, .12)
    # 顶棚：外圈立面板 + 波浪下摆 + 伞面条纹 + 底面放射条
    rev(sp, [(8.25, 5.45), (8.25, 6.2)], 32, lambda j, i: [TEAL, ofs(TEAL, .9)][i % 2])
    rev(sp, [(8.25, 5.45), (8.25, 6.2)], 16, ofs(TEAL, .55), flip=True)
    rev(sp, [(8.32, 5.40), (8.32, 5.48)], 32, GOLD); rev(sp, [(8.32, 6.14), (8.32, 6.22)], 32, GOLD); rev(sp, [(8.3, 6.02), (8.3, 6.08)], 32, lit(PINK, .9, .2))
    tips = scallop(sp, 8.27, 5.42, .18, .42, 24, 3, [GOLD, CORAL])
    stripe = lambda j, i: ofs([CORAL, CREAMW][i % 2], (.92, 1.0, 1.04, 1.06)[j])
    rev(sp, [(8.35, 6.2), (6.4, 7.0), (3.6, 8.0), (1.2, 8.7), (0, 8.85)], 24, stripe, rot=.0)
    rev(sp, [(8.25, 5.5), (1.55, 6.3)], 24, lambda j, i: lit([C(.99, .70, .58), C(1, .95, .86)][i % 2], .45), flip=True)
    for p in ring_pts(8.3, 5.83, 36): bulb(sp, p * V(1.008, 1, 1.008), .16)
    for p in tips: bulb(sp, p, .1)
    for i in range(12):
        a = i * TAU / 12
        for r in (6.8, 4.9, 3.0): bulb(sp, V(r * np.cos(a), 5.5 + (8.25 - r) / 6.7 * .8 - .1, r * np.sin(a)), .11, BULBW)
        u, n = side(a); c0 = V(8.3 * np.cos(a), 6.2, 8.3 * np.sin(a))                       # 顶上一圈小盾牌
        shield(sp, c0, u, n, GOLD, lit([PINK, SKY, LEMON][i % 3], .9, .2))
    # 顶尖
    sp.prism(V(0, 8.7, 0), 12, .9, .9, .55, FLAT, ofs(GOLD, .85), GOLD, cap=False); rev(sp, [(.95, 9.25), (.7, 9.6), (.25, 9.85), (0, 9.9)], 12, CORAL)
    sp.prism(V(0, 9.85, 0), 6, .07, .05, 1.2, FLAT, GOLD); bulb(sp, (0, 11.12, 0), .22, GOLD)
    sp.slab(V(0, 10.95, 0), V(0, 10.55, 0), V(.9, 10.75, 0), V(.9, 10.75, 0), FLAT, CORAL, n=V(0, 0, 1)); sp.slab(V(0, 10.95, 0), V(0, 10.55, 0), V(.9, 10.75, 0), V(.9, 10.75, 0), FLAT, CORAL, n=V(0, 0, -1))
    # 木马 + 铜立杆：外圈 12、内圈 8
    pal = [(CREAMW, GOLD, CORAL), (C(.96, .80, .86), LILAC, SKY), (C(.30, .24, .26), C(.90, .88, .84), LEMON), (C(.82, .90, .96), PINK, MINT), (C(.94, .88, .74), C(.70, .44, .26), TEAL)]
    for ring, (r, n, top, y0) in enumerate(((6.35, 12, 5.72, 1.75), (4.4, 6, 5.95, 1.95))):
        for i in range(n):
            a = (i + .5 * ring) * TAU / n; x, z = r * np.cos(a), r * np.sin(a); b, m, s = pal[(i * 2 + ring) % len(pal)]
            sp.prism(V(x, .86, z), 6, .045, .045, top - .86, FLAT, BRASS, ofs(BRASS, 1.12), cap=False); sp.prism(V(x, .86, z), 6, .09, .06, .12, FLAT, GOLD)
            sp.add(horse(b, m, s, i * 1.7 + ring), (x, y0 + .28 * np.sin(i * 2.1 + ring), z), np.pi - a)
    lamps = [(0, 5.0, 9.2), (6.5, 5.0, 4.6), (-6.5, 5.0, 4.6), (0, 2.8, 10.3), (6.5, 5.0, -4.6), (-6.5, 5.0, -4.6)]
    sp.solids = []
    return {"size": (22.0, 23.0), "static": st, "detail": de, "anim": [{"type": "spin", "g": sp, "pivot": (0.0, 0.0, 0.0), "axis": (0.0, 1.0, 0.0), "rpm": 4.0}], "lamps": lamps}


# ================================================================ 跳楼机（60 米塔）
def drop(seed=0):
    st, de, ga = G(), G(), G(); H = 55.0; hw = 1.2
    # 底座圆台 + 台阶 + 四根斜撑
    rev(st, [(7.0, 0), (7.0, .76), (6.85, .9), (2.0, .9)], 24, [ofs(STONE, .72), ofs(STONE, 1.03), ofs(STONE, 1.06)])
    rev(st, [(7.03, .62), (7.03, .7)], 24, lit(SKY, .7, .3))
    for i in range(4): st.bevel(V(0, 0, 7.0 + .14 + i * .3 - .15), (3.4, .9 - (i + 1) * .16 + .02, .3), 0, FLAT, STONE, .02)      # 原来还有第五级，正好和园路一样高（SCN-11）
    # 四角灯塔柱（原来的斜撑会和升降的座舱圈穿插，改成座舱圈外面的立柱）：石墩 + 往里略收的柱身 + 霓虹顶 + 灯泡串
    for i in range(4):
        a = i * TAU / 4 + np.pi / 4; d = V(np.cos(a), 0, np.sin(a)); p0 = d * 5.7 + UP * .9; p1 = d * 4.9 + UP * 9.4
        st.bevel(p0, (1.2, .6, 1.2), -a, FLAT, ofs(STONE, .95), .04); st.beam(p0 + UP * .6, p1, .5, .5, FLAT, IVORY, ofs(IVORY, 1.04))
        for y, c in ((3.6, GOLD), (6.6, GOLD)): q = p0 + (p1 - p0) * ((y - .9) / 8.5); st.box(q, (.66, .22, .66), -a, FLAT, c)
        st.prism(p1, 8, .42, .42, .5, FLAT, lit(C(.35, .92, .95), .85, .15), cap=False); st.prism(p1 + UP * .5, 8, .5, .05, .9, FLAT, CORAL, ofs(CORAL, 1.06)); bulb(st, p1 + UP * 1.55, .2, BULB)
        for k in range(1, 8): bulb(de, p0 + (p1 - p0) * (k / 8) - d * .27 + UP * .3, .11, lit([PINK, LEMON, SKY][k % 3], .9, .4))
    # 塔身：段色交替 + 四角立柱 + 每 7 米一道箍 + 每面导轨和竖灯带
    seg = 5.0; n = int(np.ceil((H - .9) / seg))
    for i in range(n):
        y0 = .9 + i * seg; h = min(seg, H - y0); c = [IVORY, TEAL][i % 2] if i < n - 2 else [CREAMW, CORAL][i % 2]      # 顶上两段红白（航空警示色）
        st.box(V(0, y0, 0), (2 * hw, h, 2 * hw), 0, FLAT, ofs(c, .92), c, sides=15)
    for sx, sz in ((1, 1), (1, -1), (-1, 1), (-1, -1)): st.beam(V(sx * hw, .9, sz * hw), V(sx * hw, H, sz * hw), .32, .32, FLAT, CREAMW)
    for k, y in enumerate(np.arange(7.0, H - 1, 7.0)):
        st.bevel(V(0, y, 0), (2 * hw + .3, .32, 2 * hw + .3), 0, FLAT, NAVY, .03); cn = lit([C(.35, .92, .95), PINK][k % 2], .9, .1)     # 箍的对角 ≤ 1.91，座舱圈内径 1.95 擦得过
        for u, nn in (S_, N_, E_, W_): st.face(nn * (hw + .17) - u * (hw + .1) + UP * (y + .1), u, 2 * hw + .2, .12, nn, FLAT, cn, cn)
    for u, nn in (S_, N_, E_, W_):
        c0 = nn * hw
        for s_ in (-.55, .55): st.beam(c0 + u * s_ + nn * .09 + UP * .9, c0 + u * s_ + nn * .09 + UP * H, .14, .18, FLAT, STEEL)
        de.face(c0 + nn * .05 - u * .12 + UP * 1.4, u, .24, H - 2.0, nn, FLAT, lit(PINK, .95, .25), lit(C(.35, .92, .95), .95, .2))
    # 塔顶机房 + 霓虹环 + DROP 字 + 天线 + 航空灯
    st.bevel(V(0, H, 0), (4.6, 3.4, 4.6), 0, FLAT, IVORY, .06); st.bevel(V(0, H - .5, 0), (3.4, .5, 3.4), 0, FLAT, NAVY, .03)
    for u, nn in (S_, N_, E_, W_):
        st.face(nn * 2.33 - u * 2.3 + UP * (H + 2.6), u, 4.6, .34, nn, FLAT, lit(C(.35, .92, .95), .95, .2), lit(C(.35, .92, .95), .95, .2))
        st.face(nn * 2.33 - u * 2.3 + UP * (H + .2), u, 4.6, .14, nn, FLAT, lit(PINK, .95, .2), lit(PINK, .95, .2))
    for yaw in (0, np.pi):
        wg, _ = word("DROP", 1.4, .16, [CORAL, LEMON, SKY, MINT], glow=.9); st.add(wg, V(0, H + .75, 0) + V(np.sin(yaw), 0, np.cos(yaw)) * 2.38, yaw)
    st.prism(V(0, H + 3.4, 0), 4, 3.0, 1.6, .9, FLAT, CORAL, ofs(CORAL, 1.05), rot=np.pi / 4)
    st.prism(V(0, H + 4.3, 0), 8, .5, .5, .5, FLAT, NAVY); st.prism(V(0, H + 4.8, 0), 6, .12, .05, 3.2, FLAT, STEEL); bulb(st, (0, H + 8.1, 0), .3, RED_L)
    for sx, sz in ((1, 1), (1, -1), (-1, 1), (-1, -1)): bulb(de, (sx * 2.3, H + 3.45, sz * 2.3), .22, RED_L)
    # 排队栏杆、操作亭、入口灯柱
    for x in (-1.9, 1.9): line_fence(de, (x, 0, 8.6), (x, 0, 11.8), 1.05, 1.2, CREAMW, GOLD, BRASS)
    m = np.radians(68); u, nn = side(m); bp = nn * 6.2 + UP * .9; yb = np.pi / 2 - m                      # 操作亭：正面（窗）朝外，避开四角立柱
    de.bevel(bp, (2.0, 2.5, 1.6), yb, FLAT, CREAMW, .04); de.box(bp + UP * 2.5, (2.3, .16, 1.9), yb, FLAT, CORAL)
    de.face(bp + nn * .82 - u * .7 + UP * 1.1, u, 1.4, .9, nn, FLAT, lit(C(.98, .86, .62), .6), lit(C(.98, .86, .62), .6))
    de.bevel(bp + nn * 1.0 + UP * .95, (1.5, .06, .3), yb, FLAT, C(.70, .50, .34), .02)
    for x in (-3.0, 3.0):
        de.prism(V(x, 0, 11.6), 6, .08, .06, 3.4, FLAT, NAVY); de.prism(V(x, 3.4, 11.6), 8, .26, .14, .36, FLAT, lit(LEMON, .9, .4))
    for a in np.arange(24) * TAU / 24: bulb(de, (7.06 * np.cos(a), .45, 7.06 * np.sin(a)), .1, lit(SKY, .9, .5))
    st.solid((0, 0, 0), (12.4, .9, 12.4)); st.solid((0, 0, 0), (12.4, .9, 12.4), np.pi / 4); st.solid((0, .9, 0), (2 * hw + .7, H + 3.4 - .9, 2 * hw + .7))
    for i in range(4): a = i * TAU / 4 + np.pi / 4; d = V(np.cos(a), 0, np.sin(a)); st.solid(d * 5.5 + UP * .9, (.9, 4.0, .9), -a)
    # ---- 座舱圈（anim slide）：原点 = 座圈板面中心
    rev(ga, [(1.95, -.6), (3.3, -.6), (3.45, -.35), (3.45, .06), (2.35, .06), (2.35, 1.7), (1.95, 1.9), (1.95, -.6)], 12, [ofs(IVORY, .78), lit(C(.35, .92, .95), .8, .2), lit(C(.35, .92, .95), .8, .2), IVORY, CORAL, ofs(CORAL, 1.05), ofs(NAVY, .6)], rot=np.pi / 12)
    rev(ga, [(2.6, -.64), (3.05, -.64)], 12, lit(PINK, .9, .2), rot=np.pi / 12)                              # 底面一圈霓虹：从下往上看座舱圈不是一块黑
    for a in np.arange(12) * TAU / 12 + np.pi / 12: bulb(ga, (2.25 * np.cos(a), -.66, 2.25 * np.sin(a)), .1, BULBW)
    sc = [CORAL, LEMON, SKY, MINT, PINK, LILAC]
    for i in range(12):
        a = i * TAU / 12; seat = G(); c = sc[i % len(sc)]
        seat.bevel(V(0, .38, .02), (.52, .1, .48), 0, FLAT, c, .02); seat.bevel(V(0, .38, -.24), (.54, 1.05, .12), 0, FLAT, ofs(c, .9), .03); seat.box(V(0, 1.15, -.25), (.32, .3, .14), 0, FLAT, NAVY)
        for x in (-.18, .18): seat.tube([V(x, 1.28, -.2), V(x, 1.18, .12), V(x, .82, .26), V(x, .62, .22)], .045, LEMON, 6)
        seat.box(V(0, .06, -.12), (.3, .32, .3), 0, FLAT, STEEL)
        ga.add(seat, (2.85 * np.cos(a), 0, 2.85 * np.sin(a)), np.pi / 2 - a)
        bulb(ga, (3.47 * np.cos(a + np.pi / 12), -.42, 3.47 * np.sin(a + np.pi / 12)), .1, BULBW)
    lamps = [(-3.0, 3.6, 11.6), (3.0, 3.6, 11.6), (0, 1.5, 5.0)]
    return {"size": (16.0, 24.0), "static": st, "detail": de, "anim": [{"type": "slide", "g": ga, "a": (0.0, 1.55, 0.0), "b": (0.0, 49.0, 0.0), "period": 22.0}], "lamps": lamps}


# ================================================================ 飞椅（中心塔 + 吊椅转盘）
def swing(seed=0):
    st, de, sp = G(), G(), G(); TOP = 10.0
    rev(st, [(4.6, 0), (4.6, .46), (4.45, .55), (1.2, .55)], 24, [ofs(STONE, .72), STONE, ofs(STONE, 1.05)])
    bands = [LILAC, IVORY, LILAC, IVORY]; y = .55
    for i, h in enumerate((2.5, 2.25, 2.05, 1.85)): st.prism(V(0, y, 0), 12, 1.02 - .04 * i, .98 - .04 * i, h, FLAT, ofs(bands[i], .9), bands[i], cap=False); rev(st, [(1.08 - .04 * i, y + h - .14), (1.08 - .04 * i, y + h + .04)], 12, GOLD); y += h
    st.prism(V(0, y, 0), 12, .92, 1.25, TOP - y - .02, FLAT, NAVY, ofs(NAVY, 1.2), cap=True)      # 塔顶喇叭口（原来段高加起来正好顶到 10 米，这一截高度是负的）
    for i in range(12):
        a = i * TAU / 12; d = V(np.cos(a), 0, np.sin(a))
        for yy in (1.8, 4.2, 6.6): bulb(de, d * (1.06 - .04 * (yy > 4)) + UP * yy, .12, lit([PINK, SKY, LEMON][i % 3], .9, .4))
    arc_fence(de, 11.6, 1.05, np.radians(97), np.radians(443), 1.6, CREAMW, GOLD, BRASS)
    for x in (-1.6, 1.6): de.bevel(V(x, 0, 11.6), (.3, 2.6, .3), 0, FLAT, CREAMW, .03); bulb(de, (x, 2.75, 11.6), .2, lit(LEMON, .9, .4))
    de.bevel(V(0, 2.0, 11.6), (3.62, .62, .14), 0, FLAT, NAVY, .02); wg, _ = word("SKY SWING", .36, .07, [SKY, PINK, LEMON, MINT], glow=.85); de.add(wg, (0, 2.13, 11.72))
    for x in np.linspace(-1.6, 1.6, 9): bulb(de, (x, 2.68, 11.6), .11)
    for a in (0, np.pi / 3, -np.pi / 3): st.solid((0, 0, 0), (7.96, .55, 4.6), a)
    st.solid((0, .55, 0), (1.9, TOP - .55, 1.9)); st.solid((0, .55, 0), (1.9, TOP - .55, 1.9), np.pi / 4)
    # ---- 转盘（anim spin，pivot = (0, TOP, 0)）
    stripe = lambda j, i: ofs([SKY, CREAMW][i % 2], (.95, 1.02, 1.06)[j])
    rev(sp, [(6.4, .35), (4.0, 1.45), (1.4, 2.5), (0, 2.8)], 16, stripe)
    rev(sp, [(6.3, .3), (1.3, 1.25)], 16, lambda j, i: lit([C(.99, .80, .40), C(1, .97, .92)][i % 2], .55), flip=True)
    rev(sp, [(6.38, -.25), (6.38, .38)], 32, lambda j, i: [PINK, ofs(PINK, .92)][i % 2]); rev(sp, [(6.38, -.25), (6.38, .38)], 16, ofs(PINK, .55), flip=True)
    rev(sp, [(1.36, -.3), (1.36, 1.2)], 12, GOLD)
    tips = scallop(sp, 6.34, -.22, .12, .34, 16, 3, [LEMON, SKY])
    for p in ring_pts(6.42, .07, 32): bulb(sp, p, .16)
    rev(sp, [(6.41, .26), (6.41, .32)], 32, lit(C(.35, .92, .95), .9, .2))                                     # 围板上沿一道青色霓虹（夜里轮廓）
    for p in tips: bulb(sp, p, .11)
    sp.prism(V(0, 2.75, 0), 10, .55, .5, .45, FLAT, GOLD); rev(sp, [(.55, 3.2), (.3, 3.55), (0, 3.65)], 10, PINK); sp.prism(V(0, 3.6, 0), 6, .06, .04, 1.0, FLAT, GOLD); bulb(sp, (0, 4.66, 0), .2, lit(LEMON, .9, .3))
    for i in range(8):
        a = i * TAU / 8; d = V(np.cos(a), 0, np.sin(a)); bulb(sp, d * 6.42 + UP * .55, .24, lit([PINK, SKY, LEMON, MINT][i % 4], .9, .3)); sp.prism(d * 6.42 + UP * .6, 6, .12, 0, .5, FLAT, GOLD)
    # 吊椅：链长 5.6，甩出 36°；椅子朝运动方向
    L = 5.6; th = np.radians(36); cs = [CORAL, LEMON, SKY, MINT, PINK, LILAC, ORANGE2, TEAL]
    for i in range(16):
        a = i * TAU / 16; ch = G(); c = cs[i % len(cs)]
        for x in (-.2, .2): ch.beam(V(x * .5, 0, 0), V(x, -L, 0), .03, .03, FLAT, STEEL)
        ch.bevel(V(0, -L - .08, 0), (.5, .08, .5), 0, FLAT, c, .02); ch.bevel(V(0, -L - .08, .24), (.5, .66, .08), 0, FLAT, ofs(c, .92), .02)
        ch.beam(V(-.22, -L + .25, -.24), V(.22, -L + .25, -.24), .04, .04, FLAT, LEMON); ch.beam(V(0, -L - .08, -.25), V(0, -L - .55, -.36), .05, .05, FLAT, STEEL); ch.beam(V(-.16, -L - .55, -.36), V(.16, -L - .55, -.36), .06, .03, FLAT, STEEL)
        for x in (-.25, .25): ch.beam(V(x, -L - .06, .22), V(x, -L + .3, -.2), .03, .03, FLAT, STEEL)
        M = Ry(a) @ Rz(th); addm(sp, ch, M, V(5.7 * np.cos(a), .25, 5.7 * np.sin(a)))
    lamps = [(-1.6, 2.8, 11.6), (1.6, 2.8, 11.6), (0, 3.0, 6.0)]
    return {"size": (24.0, 24.0), "static": st, "detail": de, "anim": [{"type": "spin", "g": sp, "pivot": (0.0, TOP, 0.0), "axis": (0.0, 1.0, 0.0), "rpm": 9.0}], "lamps": lamps}


# ================================================================ 游乐园大门（宽约 30 米，BAY LAND 立体字）
def booth(g, x, z, flip):
    """售票亭：3.2 宽 × 2.4 深，正面朝 +z 开窗"""
    w, d, h = 3.2, 2.4, 2.7; o = V(x - w / 2, 0, z + d / 2)
    g.bevel(V(x, 0, z), (w + .1, .5, d + .1), 0, FLAT, CORAL, .03)
    g.wall(o + UP * .5, V(1, 0, 0), V(0, 0, 1), w, h - .5, FLAT, ofs(IVORY, .86), [(.45, .55, 2.3, 1.05)], .14, hi=IVORY)
    g.face(o + V(.45, 1.05, -.13), V(1, 0, 0), 2.3, 1.05, V(0, 0, 1), FLAT, lit(C(.98, .86, .64), .55), lit(C(.98, .90, .74), .55))
    for xx in np.linspace(.45 + 2.3 / 3, .45 + 2.3 * 2 / 3, 2): g.strip(o + V(xx - .02, 1.05, 0), V(1, 0, 0), V(0, 0, 1), .04, 1.05, .03, NAVY)
    g.bevel(V(x, 1.0, z + d / 2 + .18), (2.6, .06, .36), 0, FLAT, C(.70, .50, .34), .02)
    g.box(V(x, .5, z), (w, h - .5, d), 0, FLAT, ofs(IVORY, .86), IVORY, sides=2 | 4 | 8)
    b = V(x + w / 2, 0, z - d / 2 - .02); X = V(-1, 0, 0); N = V(0, 0, -1)                   # 背面（园里那一侧）：员工门 + 小窗 + 一道色带，别是一整面白墙
    g.strip(b + X * .35, X, N, 1.0, 2.15, .05, NAVY); g.face(b + X * .45 + N * .06 + UP * 1.2, X, .8, .5, N, FLAT, lit(C(.98, .88, .66), .5))
    g.box(b + X * .5 + N * .08 + UP * 1.0, (.06, .06, .06), 0, FLAT, GOLD)
    g.face(b + X * 1.6 + N * .01 + UP * 1.45, X, 1.3, .7, N, FLAT, ofs(NAVY, 1.1)); g.face(b + X * 1.65 + N * .02 + UP * 1.5, X, 1.2, .6, N, FLAT, lit(C(.98, .86, .64), .45))
    g.face(b + N * .005 + UP * .5, X, w, .18, N, FLAT, CORAL)
    g.bevel(V(x, h, z), (w + .5, .22, d + .5), 0, FLAT, NAVY, .04)
    g.prism(V(x, h + .22, z), 4, 2.1, .4, .7, FLAT, CORAL, ofs(CORAL, 1.06), rot=np.pi / 4)
    g.bevel(V(x, h + .25, z + d / 2 + .1), (2.6, .62, .1), 0, FLAT, NAVY, .02); wg, _ = word("TICKET", .38, .06, [LEMON, CREAMW], glow=.9); g.add(wg, (x, h + .37, z + d / 2 + .2))
    for k in range(9): bulb(g, (x - 1.35 + k * .3375, h + .97, z + d / 2 + .1), .1)
    for k in range(5):                                                       # 窗上小遮阳棚：条纹
        q = o + V(.4 + k * .48, 2.22, .02); g.slab(q, q + V(.48, 0, 0), q + V(.48, -.26, .45), q + V(0, -.26, .45), FLAT, [CORAL, CREAMW][k % 2], n=V(0, 1, .6)); g.slab(q, q + V(.48, 0, 0), q + V(.48, -.26, .45), q + V(0, -.26, .45), FLAT, ofs([CORAL, CREAMW][k % 2], .7), n=V(0, -1, -.6))
    g.solid((x, 0, z), (w + .1, h, d + .1))


def gate(seed=0):
    rng = np.random.default_rng(seed + 3); st, de = G(), G(); PX = 12.6
    for sx in (-1, 1):
        x = sx * PX
        st.bevel(V(x, 0, 0), (3.9, .9, 3.9), 0, FLAT, STONE, .05); st.bevel(V(x, .9, 0), (3.1, 10.2, 3.1), 0, FLAT, IVORY, .05)
        for u, nn in (S_, N_, (E_ if sx > 0 else W_)):
            X = V(x, 0, 0)
            for s_ in (-.95, .95): st.strip(X + nn * 1.55 + u * (s_ - .16) + UP * 1.4, u, nn, .32, 8.4, .06, CORAL)
            st.strip(X + nn * 1.55 - u * .42 + UP * 2.6, u, nn, .84, 6.4, .04, NAVY)
            st.face(X + nn * 1.62 - u * .3 + UP * 2.75, u, .6, 6.1, nn, FLAT, lit(C(.35, .92, .95), .85, .1), lit(PINK, .85, .1))
        for y in (1.3, 5.6, 9.8): st.bevel(V(x, y, 0), (3.3, .3, 3.3), 0, FLAT, GOLD, .03)
        st.bevel(V(x, 11.1, 0), (3.8, .5, 3.8), 0, FLAT, NAVY, .05)
        st.prism(V(x, 11.6, 0), 8, 1.25, 1.25, 1.5, FLAT, lit(LEMON, .55, .35), lit(C(.99, .9, .6), .6, .4), cap=False, rot=np.pi / 8)
        for i in range(8): a = i * TAU / 8 + np.pi / 8; st.beam(V(1.3 * np.cos(a) + x, 11.6, 1.3 * np.sin(a)), V(1.3 * np.cos(a) + x, 13.1, 1.3 * np.sin(a)), .16, .16, FLAT, CREAMW)
        st.prism(V(x, 13.1, 0), 8, 1.75, .05, 2.4, FLAT, CORAL, ofs(CORAL, 1.08), rot=np.pi / 8); st.prism(V(x, 15.4, 0), 6, .07, .05, 1.4, FLAT, GOLD); bulb(st, (x, 16.9, 0), .28, GOLD)
        st.slab(V(x, 16.7, 0), V(x, 16.15, 0), V(x + 1.2, 16.4, 0), V(x + 1.2, 16.4, 0), FLAT, [SKY, PINK][sx > 0], n=V(0, 0, 1)); st.slab(V(x, 16.7, 0), V(x, 16.15, 0), V(x + 1.2, 16.4, 0), V(x + 1.2, 16.4, 0), FLAT, [SKY, PINK][sx > 0], n=V(0, 0, -1))
        for y in np.linspace(1.6, 10.6, 13):
            for zz in (1.58, -1.58): bulb(de, (x - sx * 1.58, y, zz), .12)
        st.solid((x, 0, 0), (3.9, 13.2, 3.9))
    # 横梁 + 立体字
    st.bevel(V(0, 10.35, 0), (2 * PX - 3.0, .85, .9), 0, FLAT, NAVY, .05)
    for z in (.48, -.48): st.face(V(-(PX - 1.5), 10.62, z), V(1, 0, 0) if z > 0 else V(-1, 0, 0), 2 * PX - 3.0, .1, V(0, 0, np.sign(z)), FLAT, lit(C(.35, .92, .95), .9, .2)) if z > 0 else st.face(V(PX - 1.5, 10.62, z), V(-1, 0, 0), 2 * PX - 3.0, .1, V(0, 0, -1), FLAT, lit(C(.35, .92, .95), .9, .2))
    wg, W = word("BAY LAND", 2.4, .5, [PINK, LEMON, SKY, ORANGE2, MINT, C(.42, .62, .98), LILAC], glow=.92); st.add(wg, (0, 11.2, 0))
    for x in np.linspace(-(PX - 1.8), PX - 1.8, 23): bulb(de, (x, 10.28, .47), .13)
    # 彩虹拱：五条色带（里到外 紫 蓝 绿 黄 红），夜里微亮；外沿一排灯泡
    yc, ay, ax = 11.6, 6.4, PX - 1.0; ts = np.linspace(0, np.pi, 33); band = [LILAC, SKY, MINT, LEMON, CORAL]; k0, k1 = -.8, .8; ks = np.linspace(k0, k1, 6)
    P = lambda t, k: V((ax + k) * np.cos(t), yc + (ay + k) * np.sin(t), 0)
    for i in range(32):
        t0, t1 = ts[i], ts[i + 1]
        for b in range(5):
            c = lit(band[b], .22)
            for z, nz in ((.35, 1), (-.35, -1)): st.slab(P(t0, ks[b]) + V(0, 0, z), P(t1, ks[b]) + V(0, 0, z), P(t1, ks[b + 1]) + V(0, 0, z), P(t0, ks[b + 1]) + V(0, 0, z), FLAT, c, n=V(0, 0, nz))
        for k, sg, c in ((k1, 1, ofs(CORAL, .9)), (k0, -1, ofs(LILAC, .75))):
            a, b = P(t0, k), P(t1, k); nn = np.array([np.cos((t0 + t1) / 2) / (ax + k), np.sin((t0 + t1) / 2) / (ay + k), 0]); nn = nn / np.linalg.norm(nn) * sg
            st.slab(a + V(0, 0, .35), b + V(0, 0, .35), b - V(0, 0, .35), a - V(0, 0, .35), FLAT, c, n=nn)
    for t in np.linspace(.12, np.pi - .12, 27): q = P(t, k1 + .08); bulb(de, q, .16)
    for t in np.linspace(.3, np.pi - .3, 9): q = P(t, k0 - .05); bulb(de, q + V(0, 0, .36), .12, BULBW)
    # 售票亭、闸机、栏杆、外侧围栏、花坛
    booth(de, -8.4, .6, False); booth(de, 8.4, .6, True)
    for i, x in enumerate(np.arange(-5.6, 5.7, 1.6)):
        de.bevel(V(x, 0, .3), (.3, 1.0, 1.3), 0, FLAT, STEEL, .03); de.box(V(x, 1.0, .3), (.32, .04, 1.32), 0, FLAT, NAVY)
        de.box(V(x, .95, .85), (.2, .08, .12), 0, FLAT, lit(C(.3, 1, .5) if i % 3 else C(1, .35, .3), .95, .2))
        if x < 5.0:
            for a in (0, 2.09, 4.19): de.beam(V(x + .16, .9, .3), V(x + .16 + .55 * abs(np.cos(a)) + .05, .9 + .3 * np.sin(a), .3 + .3 * np.sin(a) * 0), .05, .05, FLAT, ofs(STEEL, 1.1))
    for sx in (-1, 1):
        line_fence(de, (sx * 6.6, 0, .3), (sx * 6.8, 0, .3), 1.1, 1.0, CREAMW)
        line_fence(de, (sx * 10.1, 0, .3), (sx * 10.9, 0, .3), 1.1, 1.0, CREAMW, GOLD, BRASS)
        for x0 in (14.6, 15.8):
            de.bevel(V(sx * x0, 0, 0), (1.1, .6, .6), 0, FLAT, STONE, .03); de.bevel(V(sx * (x0 - .62), 0, 0), (.24, 1.9, .24), 0, FLAT, IVORY, .03)
        for x in np.linspace(14.1, 16.3, 9): de.beam(V(sx * x, .6, 0), V(sx * x, 1.7, 0), .04, .04, FLAT, NAVY)
        de.beam(V(sx * 14.0, 1.7, 0), V(sx * 16.3, 1.7, 0), .06, .06, FLAT, GOLD)
        st.solid((sx * 15.2, 0, 0), (2.4, 1.7, .6))
        planter(de, V(sx * 12.6, 0, 3.1), 0, 3.2, 1.4, rng, .55)
    # 三角彩旗串：前后各一串，从柱身垂到中间
    for z in (1.7, -1.7):
        n = 34; pts = [V(-(PX - 1.6) + (2 * PX - 3.2) * i / (n - 1), 9.6 - 1.4 * np.sin(np.pi * i / (n - 1)), z) for i in range(n)]
        de.tube(pts, .015, NAVY, 3)
        for i, p in enumerate(pts[1:-1]):
            c = [CORAL, LEMON, SKY, MINT, PINK][i % 5]
            for nz in (1, -1): de.slab(p - V(.22, 0, 0), p + V(.22, 0, 0), p - V(0, .55, 0), p - V(0, .55, 0), FLAT, c if nz > 0 else ofs(c, .85), n=V(0, 0, nz))
    lamps = [(-PX, 11.0, 2.2), (PX, 11.0, 2.2), (-8.4, 3.0, 2.2), (8.4, 3.0, 2.2), (0, 10.2, 1.0)]
    return {"size": (33.0, 8.0), "static": st, "detail": de, "anim": [], "lamps": lamps}


# ================================================================ 小吃摊（可丽饼 / 章鱼烧：帐篷 + 灯笼）
def stall(seed=0):
    rng = np.random.default_rng(seed); st, de = G(), G()
    # 五套：招牌字、两色、后墙（菜单 + 货架图）、前裙板图（None = 只画色块）、立旗。图都取街区图集里对得上的（甜品菜单、巧克力 / 糖果 / 杯面架、热柜、水果箱、冰柜）
    name, pal, wall, skirt, flag = [("CREPE", (CORAL, CREAMW), ("menu_3", "shelf_choco"), "crate_fruit", True),
                                    ("ICE", (C(.22, .48, .82), CREAMW), ("menu_3", "shelf_candy"), "icebox", False),
                                    ("TAKO", (C(.98, .70, .18), C(.95, .42, .20)), ("menu_2", "hotcase"), None, True),
                                    ("CAFE", (C(.22, .62, .44), CREAMW), ("menu_1", "shelf_cup"), None, False),
                                    ("SWEET", (PINK, CREAMW), ("menu_3", "shelf_candy"), "crate_fruit", True)][seed % 5]
    W, D = 3.0, 1.3; wd = C(.76, .54, .36)
    # 摊身：木板竖拼 + 色带裙边 + 台面
    st.box(V(0, 0, 0), (W, .95, D), 0, PLANK_V, ofs(wd, .7), wd)
    st.bevel(V(0, .95, .05), (W + .16, .07, D + .3), 0, FLAT, C(.86, .70, .52), .02)
    de.box(V(0, .62, D / 2 + .02), (W - .1, .22, .02), 0, FLAT, pal[0], sides=1)
    de.box(V(0, .04, D / 2 + .02), (W, .1, .02), 0, FLAT, ofs(wd, .45), sides=1)
    de.box(V(0, .14, D / 2 + .02), (W - .3, .44, .02), 0, FLAT, ofs(pal[1], .9), sides=1)
    if skirt:
        fw = min(1.5, .36 * atlas.aspect(skirt)); atlas.put(de, skirt, V(-fw / 2, .18, D / 2 + .06), V(1, 0, 0), V(0, 0, 1), w=fw, h=.36, e=.2)
        for sx in (-1, 1): de.box(V(sx * (fw / 2 + .5), .2, D / 2 + .05), (.5, .32, .02), 0, FLAT, ofs(pal[0], .95), sides=1)
    else:
        for k in range(5): de.box(V(-1.2 + k * .6, .2, D / 2 + .05), (.36, .32, .02), 0, FLAT, [pal[0], ofs(pal[1], .85)][k % 2], sides=1)
    # 四根柱 + 帐篷（两坡条纹，前坡长、伸出台面）
    for x in (-W / 2 + .06, W / 2 - .06):
        for z in (D / 2 + .2, -D / 2 + .05): st.beam(V(x, 1.0, z), V(x, 2.35 + (.1 if z < 0 else 0), z), .07, .07, FLAT, C(.55, .38, .26))
    ridge = (2.8, -.25); front = (2.2, 1.35); back = (2.35, -1.05); n = 8; x0 = -W / 2 - .2; dx = (W + .4) / n
    for i in range(n):
        c = pal[i % 2]; xa, xb = x0 + i * dx, x0 + (i + 1) * dx
        for (ya, za), (yb, zb), nz in ((ridge, front, 1), (ridge, back, -1)):
            A, B, Cc, Dd = V(xa, ya, za), V(xb, ya, za), V(xb, yb, zb), V(xa, yb, zb); nrm = V(0, abs(zb - za), (ya - yb) * nz)
            st.slab(A, B, Cc, Dd, FLAT, ofs(c, .96), c, n=nrm); st.slab(A, B, Cc, Dd, FLAT, lit(ofs(c, .85), .4), n=-nrm)
    for sx in (-1, 1):                                                       # 两头山墙三角
        x = sx * (W / 2 + .2); A, B, Cc = V(x, ridge[0], ridge[1]), V(x, front[0], front[1]), V(x, back[0], back[1])
        st.slab(A, B, Cc, Cc, FLAT, ofs(pal[0], .9), pal[0], n=V(sx, 0, 0)); st.slab(A, B, Cc, Cc, FLAT, lit(ofs(pal[0], .7), .3), n=V(-sx, 0, 0))   # 山墙用主色（米色在背光里发灰）
    # 前檐波浪垂边（双面）
    for i in range(n * 2):
        xa = x0 + i * dx / 2; xb = xa + dx / 2; c = pal[(i // 2) % 2]; y, z = front[0], front[1]
        for nz, cc in ((1, ofs(c, .92)), (-1, ofs(c, .6))): de.slab(V(xa, y, z), V(xb, y, z), V(xb, y - .22, z), V(xa, y - .14 - .12 * (i % 2 == 0), z), FLAT, cc, n=V(0, 0, nz))
    # 招牌：屋脊前立一块，暖光
    de.bevel(V(0, 2.62, .5), (1.9, .55, .08), -0.0, FLAT, NAVY, .02); de.face(V(-.88, 2.66, .57), V(1, 0, 0), 1.76, .47, V(0, 0, 1), FLAT, lit(C(.99, .92, .74), .7), lit(C(.99, .92, .74), .7))
    wg, _ = word(name, .3, .04, [pal[0] if seed % 5 != 2 else CORAL], glow=.55); de.add(wg, (0, 2.74, .60))
    # 灯笼：檐下一排红纸灯笼（亮）
    for i, x in enumerate(np.linspace(-1.2, 1.2, 4)):
        y, z = 1.86, 1.25; de.beam(V(x, front[0] - .05, z), V(x, y + .34, z), .015, .015, FLAT, BLACK)
        rev(de, [(0, y + .34), (.09, y + .34), (.09, y + .30), (.17, y + .26), (.2, y + .17), (.17, y + .07), (.09, y + .03), (.09, y), (0, y)], 6, [BLACK, BLACK, lit(C(.95, .30, .22), .75), lit(C(.98, .34, .24), .85), lit(C(.98, .34, .24), .85), lit(C(.95, .30, .22), .75), BLACK, BLACK], rot=.3)
    # 台面上的东西：铁板（章鱼烧窝）、可丽饼筒架、调味瓶、纸盒；暖光灯泡；菜单立牌；侧边煤气罐和冷藏箱
    de.box(V(-.6, 1.02, -.05), (1.0, .12, .6), 0, FLAT, C(.18, .18, .2));
    for i in range(4):
        for j in range(3): de.flat(V(-1.0 + i * .22, 1.145, -.25 + j * .18), V(-.88 + i * .22, 1.145, -.25 + j * .18), V(-.88 + i * .22, 1.145, -.13 + j * .18), V(-1.0 + i * .22, 1.145, -.13 + j * .18), UP, FLAT, C(.86, .56, .30))
    de.box(V(.55, 1.02, .1), (.5, .3, .26), 0, FLAT, C(.62, .44, .30))
    for i, c in enumerate((C(.98, .92, .78), C(.98, .82, .86), C(.96, .90, .70))): de.prism(V(.4 + i * .15, 1.32, .1), 6, .02, .07, .26, FLAT, c, ofs(c, 1.05))
    for i, c in enumerate((C(.8, .2, .15), C(.95, .78, .2), C(.25, .5, .3))): de.prism(V(1.05 + i * .1, 1.02, -.15), 6, .03, .03, .2, FLAT, c)
    for x in (-.6, .6): de.beam(V(x, 2.45, .3), V(x, 2.1, .3), .01, .01, FLAT, BLACK); bulb(de, (x, 2.04, .3), .12, BULBW)
    de.box(V(0, .95, -.5), (W - .2, .5, .3), 0, FLAT, C(.80, .70, .58))                # 后面一排货架
    st.box(V(0, .95, -.68), (W, 1.4, .06), 0, FLAT, ofs(pal[1], .8), pal[1])               # 后挡板（夜里透出暖光）
    atlas.put(de, wall[0], V(-1.38, 1.22, -.63), V(1, 0, 0), V(0, 0, 1), h=.9, e=.3)                       # 后墙：左边菜单板、右边货架图（暖光）
    bw = 1.85 if atlas.aspect(wall[1]) > 2 else .95; atlas.put(de, wall[1], V(-.6 + (1.85 - bw) / 2, 1.45, -.63), V(1, 0, 0), V(0, 0, 1), w=bw, h=min(.85, bw / atlas.aspect(wall[1]) * 1.15), e=.3)
    if flag:                                                                 # のぼり旗：竿 + 横杆 + 旗面两面
        fx, fz = W / 2 + .4, D / 2 + .45; de.prism(V(fx, 0, fz), 6, .03, .025, 2.55, FLAT, C(.85, .85, .88)); de.prism(V(fx, 0, fz), 8, .14, .12, .1, FLAT, C(.25, .25, .28))
        de.beam(V(fx, 2.5, fz), V(fx - .5, 2.5, fz), .025, .025, FLAT, C(.85, .85, .88))
        for nz in (1, -1): atlas.put(de, "flag_new", V(fx - .5 if nz > 0 else fx - .03, 1.0, fz + .012 * nz), V(nz, 0, 0), V(0, 0, nz), w=.47, h=1.45, e=.15)
    de.beam(V(1.75, 0, 1.0), V(1.62, .9, .9), .04, .04, FLAT, C(.45, .32, .22)); de.beam(V(1.75, 0, .6), V(1.62, .9, .7), .04, .04, FLAT, C(.45, .32, .22))
    atlas.put(de, wall[0], V(1.43, .2, 1.07), V(.9, 0, .44) / np.linalg.norm([.9, .44]), V(.44, .1, -.9) * -1 / np.linalg.norm([.44, .9]), h=.72)
    de.prism(V(-1.75, 0, -.35), 8, .16, .16, .62, FLAT, C(.85, .3, .25)); de.prism(V(-1.75, .62, -.35), 8, .16, .05, .1, FLAT, C(.85, .3, .25))
    de.bevel(V(-1.78, 0, .3), (.42, .38, .62), 0, FLAT, C(.3, .55, .85), .03)
    for x in (-.9, .9): de.prism(V(x, 0, 1.35), 8, .18, .18, .45, FLAT, C(.6, .42, .3)); de.prism(V(x, .45, 1.35), 8, .2, .2, .04, FLAT, C(.85, .3, .25))
    st.solid((0, 0, 0), (W + .2, 2.3, D + .2))
    lamps = [(0, 2.0, .9)]
    return {"size": (3.8, 3.2), "static": st, "detail": de, "anim": [], "lamps": lamps}


# ================================================================ 气球推车
def balloon(seed=0):
    rng = np.random.default_rng(seed + 7); st, de = G(), G()
    st.bevel(V(0, .32, 0), (1.2, .55, .7), 0, FLAT, PINK, .03); de.box(V(0, .42, .375), (1.18, .14, .01), 0, FLAT, CREAMW, sides=1); de.box(V(0, .42, -.375), (1.18, .14, .01), 0, FLAT, CREAMW, sides=2)
    st.bevel(V(0, .87, 0), (1.3, .05, .8), 0, FLAT, CREAMW, .02)
    for sx in (-1, 1):
        st.tube([V(sx * .66, .3, 0), V(sx * .72, .3, 0)], .3, NAVY, 10); de.tube([V(sx * .73, .3, 0), V(sx * .75, .3, 0)], .1, GOLD, 6)
    de.tube([V(-.55, .75, -.35), V(-.55, .95, -.6), V(.55, .95, -.6), V(.55, .75, -.35)], .025, STEEL, 5)
    de.beam(V(0, .9, -.15), V(0, .0, -.35), .04, .04, FLAT, STEEL)
    st.prism(V(0, .9, 0), 6, .03, .025, 1.2, FLAT, STEEL)
    # 小遮阳伞
    rev(st, [(.75, 1.75), (0, 2.05)], 8, lambda j, i: [LEMON, CREAMW][i % 2]); rev(st, [(.75, 1.75), (0, 2.0)], 8, ofs(LEMON, .7), flip=True)
    cols = [CORAL, LEMON, SKY, MINT, PINK, LILAC, ORANGE2, C(.95, .95, .97)]; top = V(0, 2.1, 0); n = 13
    for i in range(n):
        a = i * 2.39996 + rng.uniform(-.2, .2); r = .12 + .42 * np.sqrt((i + .5) / n); y = 1.75 + .55 * (1 - (i + .5) / n) + rng.uniform(-.08, .08); c = cols[i % len(cols)]
        p = V(r * np.cos(a), y + .6, r * np.sin(a)); rr = rng.uniform(.17, .21)
        st.blob(p, (rr, rr * 1.18, rr), lit(ofs(c, .86), .12), lit(mix(c, C(1, 1, 1), .25), .18), seg=8, rings=5)
        de.prism(p - V(0, rr * 1.18 + .04, 0), 5, .015, .04, .05, FLAT, c)
        de.beam(p - V(0, rr * 1.18, 0), top + V(0, 0, 0), .006, .006, FLAT, C(.9, .9, .9))
        if i == 2: st.box(p + V(-rr * .55, rr * .9, 0), (.12, .16, .08), .785, FLAT, c); st.box(p + V(rr * .55, rr * .9, 0), (.12, .16, .08), .785, FLAT, c)   # 猫耳气球
    de.bevel(V(.35, .9, .2), (.3, .12, .2), 0, FLAT, C(.85, .85, .9), .02)
    return {"size": (2.0, 1.6), "static": st, "detail": de, "anim": [], "lamps": []}


def build(seed=0):
    items = {"carousel": carousel(seed), "drop": drop(seed), "swing": swing(seed), "gate": gate(seed), "stall": stall(seed), "balloon": balloon(seed)}
    return {"size": (0.0, 0.0), "static": G(), "detail": G(), "anim": [], "lamps": [], "items": items}


# ================================================================ 样板间
LAYOUT = {"gate": (0, 34, 0), "carousel": (-21, 2, 0), "swing": (21, 0, 0), "drop": (0, -22, 0), "balloon": (4, 24, -.4)}
STALLS = [(-8, 22, .35, 0), (-4.2, 23.5, .12, 1), (8.5, 21.5, -.4, 2), (12.5, 19, -.7, 3), (-12, 19.5, .6, 4)]


def scene(night=False):
    b = build(); it = b["items"]; pr = {}; ins = []
    for k, (x, z, yaw) in LAYOUT.items():
        d = it[k]; pr[k + "_s"] = d["static"]; pr[k + "_d"] = d["detail"]; ins += [(k + "_s", x, 0, z, yaw, 1), (k + "_d", x, 0, z, yaw, 1)]
        for j, a in enumerate(d["anim"]):
            nm = "%s_a%d" % (k, j)
            if a["type"] == "spin": pr[nm] = a["g"]; p = a["pivot"]; ins.append((nm, x + p[0], p[1], z + p[2], .3, 1))
            if a["type"] == "slide":
                pr[nm] = a["g"]
                for f in (.7, 0.0): p = np.asarray(a["a"]) * (1 - f) + np.asarray(a["b"]) * f; ins.append((nm, x + p[0], p[1], z + p[2], 0, 1))   # 半空一份 + 落地一份（看穿插）
    for x, z, yaw, sd in STALLS:
        d = stall(sd); pr["st%d_s" % sd] = d["static"]; pr["st%d_d" % sd] = d["detail"]; ins += [("st%d_s" % sd, x, 0, z, yaw, 1), ("st%d_d" % sd, x, 0, z, yaw, 1)]
    return pr, ins


CAMS = [("far", (0, 24, 92), (0, 14, -4), 52), ("eye", (0, 1.6, 52), (0, 7.5, 33), 72), ("car", (-17, 1.6, 15.5), (-21, 3.6, 2), 70),
        ("swg", (17, 1.7, 16), (21, 5.2, 0), 72), ("drop", (8, 1.6, -6), (0, 20, -22), 70), ("stall", (-5.2, 1.6, 27.5), (-7, 1.5, 22), 62),
        ("bal", (2.4, 1.6, 27.2), (4, 2, 24), 60), ("gon", (9, 36, -10), (0, 35, -22), 55), ("top", (-40, 46, 60), (0, 8, 0), 50),
        ("gbk", (7, 1.6, 22), (-2, 6, 34), 70), ("dbase", (9, 1.6, -8), (0, 4, -22), 72), ("stall2", (10.5, 1.6, 25.5), (11, 1.5, 19.5), 62), ("stall3", (-13.5, 1.6, 24.5), (-11, 1.5, 19.5), 62)]

if __name__ == "__main__":
    from lab import shoot
    b = build()
    for k, d in b["items"].items():
        print(k, "size", d["size"], "static", tris(d["static"]), "detail", tris(d["detail"]), "anim", [(a["type"], tris(a["g"])) for a in d["anim"]], "solids", len(d["static"].solids) + len(d["detail"].solids), "lamps", len(d["lamps"]))
    want = [a for a in sys.argv[1:] if a not in ("gl", "night")]; night = 1.0 if "night" in sys.argv else 0.0
    if "none" not in want:
        pr, ins = scene()     # 夜景：样板间的天不会黑，只看自发光
        kw = dict(extra=("--surf-alb=0.16", "--lab-shadow=0.30,0.34,0.50")) if night else {}      # 和 ferris / tower 同一套夜景口径：反照率压暗、环境偏蓝
        shoot("cu_rides" + ("_n" if night else ""), pr, ins, [c for c in CAMS if not want or c[0] in want], gl="gl" in sys.argv, night=night, **kw)
