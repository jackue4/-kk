"""CU-01 大件 · ferris：海湾新城游乐园的巨型摩天轮（参考横滨 Cosmo Clock / 台场大摩天轮，二次元化）。
   直径 88 m（外环 R 44），轮毂离地 51.3 m，32 个吊舱（放大 1.3 倍，3.4 米宽）挂在两片轮辋之间的轴上（挂点半径 43.5），A 字形双腿支座（前后两片，下横梁做成「SKY WHEEL」霓虹大字牌 + 跑马灯），
   底部上下客站房：抬高 3 m 的站台（中间是吊舱走的槽）、两片蝴蝶雨棚、进出两道楼梯、站台下的礼品店、前广场排队栏杆 / 售票亭 / 灯箱 / 拱门霓虹字。
   原点 = 占地中心，地面 y = 0，正面（入口）朝 +z；转轴沿 z。
   用法：build(seed) -> dict（见 _tasks/city_up/PARTS.md）；直接跑本文件 = 样板间出图（python _tasks/city_up/parts/ferris.py [机位…]）。"""
import os, sys, colorsys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.abspath(HERE + "/../../city_machi"))
from kit import *
import atlas as _at

# ---------------------------------------------------------------- 尺寸
HY = 51.3            # 轮毂高（吊舱放大后，最低处吊舱底锥落进槽里、舱地板齐站台）
R_OUT, R_IN = 44.0, 40.3   # 轮辋外环 / 内环
R_POD = 43.5         # 吊舱挂点半径
ZR = 2.6             # 两片轮辋的 z（±）：吊舱半宽 1.73，留 0.4 米给轮辋杆
NN, NP = 64, 32      # 轮辋节点数、吊舱数
POD_S = 1.3          # 吊舱放大（3.4 米宽、5.2 米高：远处看得出一颗颗糖果）
POD_H = 4.0 * POD_S  # 吊舱从挂点到底
DECK = 3.0           # 站台面高 = 最低处吊舱底
PIT = 2.0            # 吊舱槽底
FX, FZ = 24.0, 13.0  # 腿脚位置（±）
LW0, LT0, LW1, LT1 = 3.6, 2.6, 2.0, 1.8   # 腿截面：脚（宽 × 厚）→ 顶
X0, X1 = -16.0, 16.0 # 站房东西边
Z_SLOT = 2.15        # 槽半宽

Z = V(0, 0, 1); X = V(1, 0, 0)
WH = C(.94, .94, .93); WH2 = C(.88, .89, .91); STEEL_ = C(.74, .77, .82); NAVY = C(.16, .19, .30); CONC = C(.80, .79, .77)
PINK = C(.96, .52, .66); MINT = C(.50, .86, .70); LEMON = C(.98, .86, .42); SKY = C(.50, .70, .96)
POD_COLS = [C(.96, .50, .64), C(.98, .62, .38), C(.98, .85, .40), C(.52, .86, .60), C(.40, .80, .88), C(.48, .64, .96), C(.70, .56, .94), C(.92, .48, .84)]


def E(c, e): c = np.array(c, float); c[3] = 1 - e; return c
def up1(c, k): c = np.array(c, float); c[:3] = np.clip(c[:3] * k, 0, 1); return c
def rb(t, s=.62, v=1.0, e=0.0): r, g, b = colorsys.hsv_to_rgb(t % 1, s, v); return C(r, g, b, e)
def unit(v): v = np.asarray(v, float); return v / max(np.linalg.norm(v), 1e-9)


# ---------------------------------------------------------------- 私有小件
def tbeam(g, a, b, wa, ta, wb, tb, c, c2=None, ref=Z, cap=True):
    """渐细方杆：a→b，截面 wa×ta → wb×tb（w 沿 r = f×ref，t 沿 u = r×f）。返回 (r, u)"""
    a, b = np.asarray(a, float), np.asarray(b, float); f = unit(b - a); r = unit(np.cross(f, ref)); u = np.cross(r, f); c2 = c if c2 is None else c2
    S = ((-1, -1), (1, -1), (1, 1), (-1, 1)); A = [a + r * x * wa / 2 + u * y * ta / 2 for x, y in S]; B = [b + r * x * wb / 2 + u * y * tb / 2 for x, y in S]; ns = [-u, r, u, -r]
    for i in range(4): j = (i + 1) % 4; g.slab(A[i], A[j], B[j], B[i], FLAT, c, c2, n=ns[i])
    if cap: g.slab(B[0], B[1], B[2], B[3], FLAT, up1(c2, 1.04), n=f)
    return r, u


def strip(g, p0, p1, side, w, nrm, c):
    """贴在面上的一条薄带（灯带 / 缝）：p0→p1，side = 宽度方向"""
    p0, p1, side = (np.asarray(v, float) for v in (p0, p1, side)); h = side * w / 2
    g.slab(p0 - h, p0 + h, p1 + h, p1 - h, FLAT, c, n=nrm)


def ring_band(g, r0, r1, z, a0, a1, c, s):
    """xy 平面上 z 处的一段环带（朝 s·z）"""
    p = lambda r, a: V(r * np.cos(a), r * np.sin(a), z)
    g.slab(p(r0, a0), p(r0, a1), p(r1, a1), p(r1, a0), FLAT, c, n=V(0, 0, s))


def bulb(g, p, c, s=.16):
    g.box(np.asarray(p, float) - V(0, s / 2, 0), (s, s, s), 0.0, FLAT, c, sides=15)


def zbeam(g, a, b, w, t, c, c2=None):
    """水平杆：w 竖向、t 横向（kit 的 beam 对水平杆是 w 横 t 竖，这里换一下）"""
    tbeam(g, a, b, t, w, t, w, c, c2, ref=V(0, 1, 0), cap=False)


# ---------------------------------------------------------------- 吊舱（原点 = 挂点，往下挂；转轴沿 z）
def pod(col, seed=0):
    g = G(); y0 = -4.0; body = col; dark = dim(col, .62)
    g.tube([(0, 0, -1.25), (0, 0, 1.25)], .24, STEEL_, k=6)
    for z in (-1.0, 1.0): tbeam(g, (0, 0, z), (0, -1.05, z * .72), .36, .14, .30, .14, STEEL_, ref=Z, cap=False)
    g.prism((0, y0, 0), 12, .50, 1.20, .42, FLAT, dark, dim(col, .80), cap=False)                       # 舱底锥
    g.prism((0, y0 + .42, 0), 12, 1.24, 1.28, .46, FLAT, dim(col, .86), body)                            # 下段（顶 = 窗台）
    g.prism((0, y0 + .88, 0), 12, 1.31, 1.31, .09, FLAT, WH, WH)                                          # 白腰线
    g.prism((0, y0 + .97, 0), 12, 1.20, 1.20, 1.46, FLAT, C(.99, .82, .56, .45), C(.36, .52, .76, .14), cap=False)   # 窗：下暖上冷，夜里亮
    for i in range(6):
        a = i * np.pi / 3; q = V(1.215 * np.cos(a), 0, 1.215 * np.sin(a)); g.beam(q + V(0, y0 + .97, 0), q + V(0, y0 + 2.43, 0), .09, .09, FLAT, WH2)
    g.prism((0, y0 + 2.43, 0), 12, 1.30, 1.30, .21, FLAT, body, body, cap=False)                          # 上段
    g.prism((0, y0 + 2.64, 0), 12, 1.33, 1.33, .07, FLAT, E(up1(col, 1.12), .75), E(up1(col, 1.12), .75), cap=False)   # 舱顶灯环
    g.prism((0, y0 + 2.71, 0), 12, 1.31, .55, .52, FLAT, up1(col, 1.06), WH)                              # 圆顶
    g.prism((0, y0 + 3.23, 0), 8, .48, .32, .20, FLAT, STEEL_, WH2)
    h = G(); h.add(g, (0, 0, 0), 0.0, POD_S); return h


# ---------------------------------------------------------------- 转子（坐标相对轮毂；绕 z 转）
def rotor():
    g = G(); th = np.arange(NN + 1) * 2 * np.pi / NN
    for zp in (ZR, -ZR):
        s = np.sign(zp); O = [V(R_OUT * np.cos(a), R_OUT * np.sin(a), zp) for a in th]; I = [V(R_IN * np.cos(a), R_IN * np.sin(a), zp) for a in th]
        for j in range(NN):
            g.beam(O[j], O[j + 1], .75, 1.0, FLAT, WH, WH)
            g.beam(I[j], I[j + 1], .55, .62, FLAT, WH2, WH2)
            if j % 2 == 0: g.beam(I[j], O[j], .34, .34, FLAT, WH2)
            if j % 2 == 0: g.beam(I[j], O[j + 1], .26, .26, FLAT, WH2)
            else: g.beam(O[j], I[j + 1], .26, .26, FLAT, WH2)
            t = j / NN; zf = zp + s * .41
            ring_band(g, R_OUT - .34, R_OUT + .34, zf, th[j] + .004, th[j + 1] - .004, rb(t, .70, 1.0, .88), s)        # 外环彩虹灯带
            pa, pb = V(np.cos(th[j]), np.sin(th[j]), 0), V(np.cos(th[j + 1]), np.sin(th[j + 1]), 0); ro = R_OUT + .53            # 外环外圈面上的灯带（侧面看得见）
            g.slab(pa * ro + V(0, 0, zp - .22), pb * ro + V(0, 0, zp - .22), pb * ro + V(0, 0, zp + .22), pa * ro + V(0, 0, zp + .22), FLAT, rb(t, .55, 1.0, .85), n=pa + pb)
            ring_band(g, R_IN - .2, R_IN + .2, zp + s * .31, th[j], th[j + 1], rb(t + .5, .35, 1.0, .70), s)          # 内环淡色灯带
        for j in range(0, NN, 2):                                                                                       # 辐条：切向交叉（像自行车轮）
            k = j // 2; d = .26 * (1 if k % 2 == 0 else -1); a = th[j] + d; H = V(4.3 * np.cos(a), 4.3 * np.sin(a), s * 5.25)
            g.beam(H, I[j], .36, .36, FLAT, WH2, WH)
            f = unit(I[j] - H); side = unit(np.cross(f, V(0, 0, 1))); nrm = unit(np.cross(side, f)); nrm = nrm if nrm[2] * s > 0 else -nrm
            strip(g, H + nrm * .21 + f * 1.2, I[j] + nrm * .21, side, .2, nrm, rb(k / 32, .50, 1.0, .85) if k % 2 == 0 else E(C(.92, .96, 1.0), .80))
    for i in range(NP):                                                                                                 # 吊舱轴
        a = i * 2 * np.pi / NP; p = V(R_POD * np.cos(a), R_POD * np.sin(a), 0); g.tube([p - V(0, 0, ZR + .25), p + V(0, 0, ZR + .25)], .16, STEEL_, k=6)
    # 轮毂
    g.tube([(0, 0, -5.6), (0, 0, 5.6)], 3.0, WH2, k=16)
    for s in (1, -1):
        g.tube([(0, 0, s * 4.9), (0, 0, s * 5.6)], 4.8, WH, k=24)
        k = 24; z = s * 5.665; ang = np.arange(k + 1) * 2 * np.pi / k
        for i in range(k):                                                                                            # 轮毂徽章：彩瓣花
            a0, a1 = ang[i], ang[i + 1]
            ring_band(g, .02, 1.5, z, a0, a1, E(C(1.0, .93, .74), .80), s)
            ring_band(g, 1.5, 1.95, z, a0, a1, WH, s)
            ring_band(g, 1.95, 4.35, z, a0 + .02, a1 - .02, rb(i / k, .60, 1.0, .85) if i % 2 == 0 else E(NAVY, .0), s)
            ring_band(g, 4.35, 4.78, z, a0, a1, rb(i / k, .70, 1.0, .9), s)
    return g


# ---------------------------------------------------------------- 霓虹字（折线管，单位高 1）
FONT = {"S": (.6, [[(.6, .84), (.45, 1), (.15, 1), (0, .84), (0, .64), (.15, .52), (.45, .48), (.6, .36), (.6, .16), (.45, 0), (.15, 0), (0, .16)]]),
        "K": (.6, [[(0, 0), (0, 1)], [(.6, 1), (.04, .44)], [(.22, .62), (.62, 0)]]), "Y": (.62, [[(0, 1), (.31, .54), (.62, 1)], [(.31, .54), (.31, 0)]]),
        "W": (.82, [[(0, 1), (.18, 0), (.41, .72), (.64, 0), (.82, 1)]]), "H": (.6, [[(0, 0), (0, 1)], [(.6, 0), (.6, 1)], [(0, .5), (.6, .5)]]),
        "E": (.56, [[(.56, 1), (0, 1), (0, 0), (.56, 0)], [(0, .5), (.44, .5)]]), "L": (.52, [[(0, 1), (0, 0), (.52, 0)]]), " ": (.35, []),
        "C": (.6, [[(.6, .84), (.45, 1), (.15, 1), (0, .84), (0, .16), (.15, 0), (.45, 0), (.6, .16)]]), "M": (.72, [[(0, 0), (0, 1), (.36, .42), (.72, 1), (.72, 0)]]),
        "O": (.6, [[(.15, 0), (.45, 0), (.6, .16), (.6, .84), (.45, 1), (.15, 1), (0, .84), (0, .16), (.15, 0)]])}


def neon(g, o, text, h, cols, r=.065):
    o = np.asarray(o, float); x = 0.0; gap = .26; W = sum(FONT[c][0] for c in text) + gap * (len(text) - 1); x0 = -W / 2
    for i, ch in enumerate(text):
        w, ls = FONT[ch]; col = cols[i % len(cols)]
        for l in ls:
            P = [o + V((x0 + x + p[0]) * h, p[1] * h, 0) for p in l]; Q = [P[0]]
            for a, b in zip(P[:-1], P[1:]): Q += [a + (b - a) * .02, b - (b - a) * .02, b]                # 拐角多插两点，管子不扭
            g.tube(Q[:1] + Q[1:], r, col, k=6)
        x += w + gap
    return W * h


# ---------------------------------------------------------------- 支座 + 站房大块（static）
def marquee(g, a, b, sz):
    """A 字下横梁做成大字牌：白色箱梁 + 中间深蓝字板 + 霓虹「SKY WHEEL」+ 上下两排跑马灯（远处看得见名字，夜里是第二个亮点）"""
    a = np.asarray(a, float) + V(1.2, 0, 0); b = np.asarray(b, float) - V(1.2, 0, 0); y = a[1]; zf = a[2] + sz * .78
    zbeam(g, a, b, 2.6, 1.4, WH2, WH)
    pw = 16.0; nz = V(0, 0, sz); xs = (-pw / 2, pw / 2) if sz > 0 else (pw / 2, -pw / 2)
    g.box(V(0, y - 1.5, a[2] + sz * .5), (pw + .6, 3.0, .5), 0.0, FLAT, dim(NAVY, .8), NAVY)                                 # 字板（比梁略高，下沿外露）
    strip(g, V(xs[0], y + 1.38, zf + sz * .04), V(xs[1], y + 1.38, zf + sz * .04), UP, .12, nz, E(C(.45, .95, 1.0), .8))
    strip(g, V(xs[0], y - 1.38, zf + sz * .04), V(xs[1], y - 1.38, zf + sz * .04), UP, .12, nz, E(C(.45, .95, 1.0), .8))
    cols = [E(C(1.0, .50, .78), .95), E(C(.45, .95, 1.0), .95), E(C(1.0, .86, .40), .95)]
    h = G(); neon(h, V(0, 0, 0), "SKY WHEEL", 1.75, cols, r=.12); g.add(h, (0, y - .9, zf + sz * .16), 0.0 if sz > 0 else np.pi)
    for i in range(18):                                                                                                    # 跑马灯
        x = -pw / 2 + .4 + i * (pw - .8) / 17
        for yy in (y + 1.18, y - 1.18): bulb(g, V(x, yy, zf + sz * .1), E(C(1.0, .88, .58), .9), .2)


def frame(g):
    lerp = lambda a, b, t: np.asarray(a, float) * (1 - t) + np.asarray(b, float) * t
    for sz in (1, -1):
        foot = {sx: V(sx * FX, 1.2, sz * FZ) for sx in (1, -1)}; top = {sx: V(sx * 1.9, HY - 1.6, sz * 7.25) for sx in (1, -1)}
        at = lambda sx, y: lerp(foot[sx], top[sx], (y - 1.2) / (top[sx][1] - 1.2))
        for sx in (1, -1):
            r, u = tbeam(g, foot[sx], top[sx], LW0, LT0, LW1, LT1, dim(WH, .80), WH, ref=Z, cap=False)
            uo = u if u[2] * sz > 0 else -u
            strip(g, foot[sx] + uo * (LT0 / 2 + .03) + V(0, 1.5, 0), top[sx] + uo * (LT1 / 2 + .03), r, .42, uo, E(C(1.0, .56, .78), .7))           # 腿正面粉灯带
            ro = r if r[0] * sx > 0 else -r
            for t in (.18, .36, .54, .72):                                                                                 # 腿身分段深缝
                p = foot[sx] + (top[sx] - foot[sx]) * t; w2 = (LW0 + (LW1 - LW0) * t) / 2 + .02; t2 = (LT0 + (LT1 - LT0) * t) / 2 + .02; f = unit(top[sx] - foot[sx])
                for nn, sd, ww, off in ((uo, r, w2, t2), (-uo, r, w2, t2), (ro, u, t2, w2), (-ro, u, t2, w2)):
                    strip(g, p + nn * off - sd * ww, p + nn * off + sd * ww, f, .12, nn, dim(WH, .58))
            strip(g, foot[sx] + ro * (LW0 / 2 + .03) + V(0, 1.5, 0), top[sx] + ro * (LW1 / 2 + .03), uo, .16, ro, dim(WH, .55))                     # 外侧深缝
            g.bevel(V(sx * FX, 0, sz * FZ), (5.6, 1.2, 5.0), 0.0, CONCRETE, CONC, b=.08)                                     # 腿脚基座
            g.solid(V(sx * FX, 0, sz * FZ), (5.6, 1.2, 5.0))
            for k in range(6):                                                                                            # 腿的碰撞：沿腿一串盒子
                y0, y1 = 1.2 + k * (HY - 3) / 6, 1.2 + (k + 1) * (HY - 3) / 6; m = at(sx, (y0 + y1) / 2); wdt = LW0 - (LW0 - LW1) * (k + .5) / 6
                g.solid(V(m[0], y0, m[2]), (wdt + abs(foot[sx][0] - top[sx][0]) / 6, y1 - y0, LT0 - .2))
        for y, w in ((17.0, 1.3), (34.0, 1.0)):                                                                           # A 字横梁 + 交叉斜撑
            if y < 20: marquee(g, at(-1, y), at(1, y), sz)                                                            # 下横梁 = 字牌大梁
            else: zbeam(g, at(-1, y) + V(1.2, 0, 0), at(1, y) - V(1.2, 0, 0), w, w * .9, WH2, WH)
        for a, b in ((at(-1, 17.6), at(1, 33.4)), (at(1, 17.6), at(-1, 33.4))): g.beam(a, b, .55, .55, FLAT, WH2)
        g.bevel(V(0, HY - 3.4, sz * 7.25), (6.4, 6.4, 2.4), 0.0, FLAT, WH, b=.12)                                         # 轴承座
        g.tube([V(0, HY, sz * 7.0), V(0, HY, sz * 8.6)], 2.2, WH2, k=16)
        g.tube([V(0, HY, sz * 8.6), V(0, HY, sz * 8.9)], 1.5, E(C(1.0, .62, .80), .8), k=16)
        bulb(g, V(0, HY + 3.2, sz * 7.25), E(C(1.0, .16, .12), .95), .35)                                                 # 航空障碍灯
        g.solid(V(0, HY - 3.4, sz * 7.25), (6.4, 6.4, 2.4))
    g.tube([V(0, HY, -7.2), V(0, HY, 7.2)], 1.15, STEEL_, k=12)                                                            # 固定主轴
    for sx in (1, -1):                                                                                                    # 前后腿脚的地梁
        g.bevel(V(sx * FX, 0, 0), (1.4, .9, 2 * FZ - 5.0), 0.0, CONCRETE, CONC, b=.06)
        g.solid(V(sx * FX, 0, 0), (1.4, .9, 2 * FZ - 5.0))


def station(g):
    """站台、槽、站台下的店面墙、雨棚（大块）"""
    for s in (1, -1):
        zc = s * (Z_SLOT + 6.5) / 2; zl = 6.5 - Z_SLOT
        g.box(V(0, 0, zc), (X1 - X0, DECK - .5, zl), 0.0, PLASTER, dim(C(.93, .90, .86), .78), C(.93, .90, .86), sides=15 - (1 if s > 0 else 2))
        g.bevel(V(0, DECK - .5, s * (Z_SLOT + 8.0) / 2), (X1 - X0 + .4, .5, 8.0 - Z_SLOT), 0.0, TILE_S, WH, b=.06, top=TILE_S, topc=C(.86, .86, .88))
        strip(g, V(X0 - .2, DECK - .25, s * 8.03), V(X1 + .2, DECK - .25, s * 8.03), V(0, 1, 0), .14, V(0, 0, s), E(C(.62, .92, 1.0), .8))   # 站台檐口青灯带
        g.solid(V(0, 0, zc + s * .75), (X1 - X0, DECK, 8.0 - Z_SLOT))
        # 站台下的墙：前 = 礼品店 / 出口，后 = 机房（卷帘 + 百叶）
        if s > 0:
            holes = [(1.2, .55, 5.2, 1.75), (7.4, 0, 1.9, 2.15), (10.4, .55, 4.4, 1.75), (17.2, .55, 4.4, 1.75), (22.7, 0, 1.9, 2.15), (25.6, .55, 5.2, 1.75)]
            g.wall(V(X0, 0, 6.5), X, Z, X1 - X0, DECK - .5, PLASTER, dim(C(.95, .91, .86), .72), holes=holes, dp=.2, hi=C(.95, .91, .86))
        else:
            holes = [(2.0, 0, 3.6, 2.3), (12.0, 1.2, 8.0, .8), (26.4, 0, 3.6, 2.3)]
            g.wall(V(X1, 0, -6.5), -X, -Z, X1 - X0, DECK - .5, CONCRETE, dim(C(.84, .84, .86), .70), holes=holes, dp=.12, hi=C(.84, .84, .86))
            for x0, w, lay in ((X1 - 2.0 - 3.6, 3.6, SHUTTER), (X0 + 2.0, 3.6, SHUTTER)):
                g.face(V(x0, 0, -6.5 + .12), X, w, 2.3, -Z, lay, C(.66, .70, .76), C(.78, .80, .84)) if False else g.face(V(x0 + w, 0, -6.5 + .12), -X, w, 2.3, -Z, lay, C(.62, .66, .74), C(.80, .82, .86))
            g.face(V(4.0, 1.2, -6.5 + .12), -X, 8.0, .8, -Z, LATTICE, C(.36, .38, .44), C(.42, .44, .50))
    g.box(V(0, 0, 0), (X1 - X0, PIT, 2 * Z_SLOT), 0.0, CONCRETE, dim(CONC, .55), dim(CONC, .70), top=CONCRETE, topc=dim(C(.70, .72, .76), .85), sides=12)
    g.solid(V(0, 0, 0), (X1 - X0, PIT, 2 * Z_SLOT))
    # 雨棚：蝴蝶形，粉白条纹膜，外沿荷叶边
    nst = 16; xs = np.linspace(X0 - .6, X1 + .6, nst + 1)
    for s in (1, -1):
        zi, zo, yi, yo = s * (Z_SLOT + .3), s * 8.5, 5.45, 6.55
        for i in range(nst):
            col = C(.97, .52, .68) if i % 2 == 0 else C(.97, .96, .94)
            a, b = V(xs[i], yi, zi), V(xs[i + 1], yi, zi); c, d = V(xs[i + 1], yo, zo), V(xs[i], yo, zo)
            g.slab(a, b, c, d, FLAT, up1(col, .96), up1(col, 1.0), n=V(0, 1, 0))
            uc = E(C(1.0, .84, .88), .10) if i % 2 == 0 else E(C(1.0, .97, .93), .12); g.slab(a - V(0, .12, 0), b - V(0, .12, 0), c - V(0, .12, 0), d - V(0, .12, 0), FLAT, uc, uc, n=V(0, -1, 0))
            if i % 2 == 1:                                                                                                  # 檐下筒灯
                for t in (.35, .75): q = a + (d - a) * t + (b - a) * .5 - V(0, .135, 0); g.slab(q - V(.25, 0, .25), q + V(.25, 0, -.25), q + V(.25, 0, .25), q + V(-.25, 0, .25), FLAT, E(C(1.0, .93, .80), .9), n=V(0, -1, 0))
            m = (xs[i] + xs[i + 1]) / 2; g.slab(d - V(0, .12, 0), c - V(0, .12, 0), V(m, yo - .75, zo), V(m, yo - .75, zo), FLAT, dim(col, .9), n=V(0, 0, s))   # 荷叶边（三角）
            g.slab(d - V(0, .12, 0), c - V(0, .12, 0), V(m, yo - .75, zo), V(m, yo - .75, zo), FLAT, dim(col, .7), n=V(0, 0, -s))
        g.slab(V(xs[0], yi - .12, zi), V(xs[-1], yi - .12, zi), V(xs[-1], yi, zi), V(xs[0], yi, zi), FLAT, E(C(1.0, .62, .82), .85), n=V(0, 0, -s))     # 内沿粉灯带
        for e in (0, -1): x = xs[e]; g.slab(V(x, yi - .12, zi), V(x, yo - .12, zo), V(x, yo, zo), V(x, yi, zi), FLAT, WH, n=V(np.sign(x), 0, 0))
        for x in (-15.0, -7.5, 0.0, 7.5, 15.0):                                                                            # 立柱 + 悬挑肋
            zc = s * 7.9; yt = yi + (yo - yi) * (7.9 - abs(zi)) / (8.5 - abs(zi)) - .14
            g.tube([V(x, DECK, zc), V(x, yt, zc)], .17, WH2, k=8)
            g.beam(V(x, yt, zc), V(x, yi - .14, zi + s * .2), .16, .22, FLAT, WH2)
        g.solid(V(0, yi, s * 5.2), (X1 - X0 + 1.2, (yo - yi) / 2 + .12, 6.6))


# ---------------------------------------------------------------- 细节（detail）
def stairs(g, xc, w=4.0):
    n = 19; rise = DECK / n; run = .30; z0 = 8.0
    for i in range(n):
        y = DECK - (i + 1) * rise; z = z0 + i * run
        g.box(V(xc, y, z + run / 2), (w, rise, run), 0.0, TILE_S, C(.70, .70, .72), C(.84, .84, .86), top=TILE_S, topc=C(.88, .88, .89), sides=1)
        if i % 2 == 0: strip(g, V(xc - w / 2 + .2, y + rise - .03, z + run + .012), V(xc + w / 2 - .2, y + rise - .03, z + run + .012), V(0, 1, 0), .03, Z, E(C(1.0, .85, .55), .7))
    zb = z0 + n * run
    for sx in (-1, 1):                                                                                                 # 侧板 + 扶手
        x = xc + sx * (w / 2 + .1)
        g.slab(V(x, 0, zb), V(x, 0, z0), V(x, DECK + .15, z0), V(x, .3, zb), FLAT, dim(WH, .78), WH, n=V(sx, 0, 0))
        g.slab(V(x - sx * .2, 0, zb), V(x - sx * .2, 0, z0), V(x - sx * .2, DECK + .15, z0), V(x - sx * .2, .3, zb), FLAT, dim(WH, .6), dim(WH, .7), n=V(-sx, 0, 0))
        g.slab(V(x - sx * .2, .3, zb), V(x, .3, zb), V(x, DECK + .15, z0), V(x - sx * .2, DECK + .15, z0), FLAT, up1(WH, 1.03), n=V(0, 1, .5))
        g.slab(V(x - sx * .2, 0, zb), V(x, 0, zb), V(x, .3, zb), V(x - sx * .2, .3, zb), FLAT, dim(WH, .8), n=Z)
        g.tube([V(x - sx * .1, 1.05, zb + .3), V(x - sx * .1, 1.05 + .3, zb), V(x - sx * .1, DECK + 1.05, z0), V(x - sx * .1, DECK + 1.05, z0 - .4)], .05, STEEL_, k=6)
        for t in (.15, .5, .85):
            p = V(x - sx * .1, 0, zb + (z0 - zb) * t); p[1] = .3 + (DECK - .15) * t; g.tube([p, p + V(0, 1.0, 0)], .035, STEEL_, k=4)
    g.solid(V(xc, 0, (z0 + zb) / 2), (zb - z0, .05, w + .4), np.pi / 2, h2=DECK)


def rail(g, a, b, c=STEEL_, h=1.1, step=1.6, panel=None):
    """站台栏杆：立柱 + 顶管 + 中管，panel = 下半截色板"""
    a, b = np.asarray(a, float), np.asarray(b, float); L = np.linalg.norm(b - a); n = max(1, int(np.ceil(L / step)))
    for i in range(n + 1): p = a + (b - a) * i / n; g.box(p, (.07, h, .07), 0.0, FLAT, dim(c, .8), c, sides=15)
    g.tube([a + V(0, h, 0), b + V(0, h, 0)], .045, c, k=6); g.tube([a + V(0, h * .55, 0), b + V(0, h * .55, 0)], .03, c, k=4)
    if panel is not None:
        d = unit(b - a); nn = np.cross(V(0, 1, 0), d)
        for s in (1, -1): g.slab(a + V(0, .08, 0), b + V(0, .08, 0), b + V(0, .5, 0), a + V(0, .5, 0), FLAT, dim(panel, .86), panel, n=nn * s)


def deck_detail(g):
    for s in (1, -1):
        zo = s * 7.85
        segs = [(X0 + .2, -11.3), (-6.7, 6.7), (11.3, X1 - .2)] if s > 0 else [(X0 + .2, X1 - .2)]
        for x0, x1 in segs: rail(g, V(x0, DECK, zo), V(x1, DECK, zo), WH2, panel=C(.97, .60, .74) if s > 0 else C(.55, .80, .92))
        for x in (X0 + .2, X1 - .2): rail(g, V(x, DECK, s * (Z_SLOT + .1)), V(x, DECK, zo), WH2)
        for x0, x1 in ((X0 + .4, -3.2), (3.2, X1 - .4)): rail(g, V(x0, DECK, s * (Z_SLOT + .15)), V(x1, DECK, s * (Z_SLOT + .15)), E(C(1.0, .78, .16), .18), h=1.0, step=2.0)
        strip(g, V(-3.2, DECK + .012, s * (Z_SLOT + .35)), V(3.2, DECK + .012, s * (Z_SLOT + .35)), V(0, 0, 1), .30, V(0, 1, 0), C(.98, .80, .18))          # 乘降黄线
        strip(g, V(X0, DECK + .012, s * (Z_SLOT + .08)), V(X1, DECK + .012, s * (Z_SLOT + .08)), V(0, 0, 1), .14, V(0, 1, 0), HAZARD and C(.98, .80, .18))
        for x in (-2.6, 2.6):                                                                                      # 乘降操作台：白柜 + 粉顶 + 绿灯
            zz = s * (Z_SLOT + .65); g.bevel(V(x, DECK, zz), (.55, .95, .4), 0.0, FLAT, C(.93, .93, .95), b=.03); g.box(V(x, DECK + .95, zz), (.6, .07, .45), 0.0, FLAT, C(.97, .52, .68), C(.97, .52, .68))
            bulb(g, V(x, DECK + 1.1, zz), E(C(.4, 1.0, .6), .9), .14)
    g.bevel(V(11.5, DECK, -4.6), (2.6, 2.7, 2.4), 0.0, FLAT, C(.95, .95, .96), b=.05)                                        # 操作员小屋
    g.face(V(10.3, DECK + 1.0, -3.38), X, 2.4, 1.3, Z, FLAT, C(.42, .58, .72, .45), C(.62, .76, .90, .35))
    g.face(V(12.82, DECK + 1.0, -3.5), -Z, 2.2, 1.3, X, FLAT, C(.42, .58, .72, .45), C(.62, .76, .90, .35))
    g.box(V(11.5, DECK + 2.7, -4.6), (3.0, .18, 2.8), 0.0, FLAT, C(.97, .55, .70), C(.97, .55, .70))
    # 店里：后墙贴店景、地、顶灯
    zb = 6.5 - 1.9
    g.flat(V(X0 + .1, .02, zb), V(X1 - .1, .02, zb), V(X1 - .1, .02, 6.3), V(X0 + .1, .02, 6.3), V(0, 1, 0), TILE_S, C(.82, .78, .74))
    g.flat(V(X0 + .1, DECK - .55, 6.3), V(X1 - .1, DECK - .55, 6.3), V(X1 - .1, DECK - .55, zb), V(X0 + .1, DECK - .55, zb), V(0, -1, 0), FLAT, E(C(1.0, .95, .86), .6))
    for x0, nm in ((X0 + .2, "shopwin_sweets"), (X0 + 7.8, "shopwin_cloth"), (X0 + 15.4, "shopwin_florist"), (X0 + 23.0, "shopwin_cafe")):
        _at.put(g, nm, V(x0, .02, zb), X, Z, w=7.4, h=DECK - .6, e=.18)
    for x in (X0 + .1, X1 - .1):
        g.face(V(x, 0, zb) if x < 0 else V(x, 0, 6.3), Z if x < 0 else -Z, 1.7, DECK - .55, X if x < 0 else -X, PLASTER, C(.80, .74, .70), C(.90, .86, .80))
    for x0 in (-8.6, 6.7): g.face(V(x0, 0, 6.32), X, 1.9, 2.15, Z, FLAT, C(.30, .36, .44, .2), C(.50, .58, .70, .25))     # 门（深色玻璃）


def plaza(g, rng):
    lamps = []
    g.flat(V(-35, .03, 8.0), V(35, .03, 8.0), V(35, .03, 20), V(-35, .03, 20), V(0, 1, 0), PAVE_S, C(.86, .84, .82))           # 前广场铺地
    g.flat(V(-35, .03, -20), V(35, .03, -20), V(35, .03, -6.5), V(-35, .03, -6.5), V(0, 1, 0), PAVE_S, C(.80, .80, .80))
    for x in (-3.0, 3.0): strip(g, V(x, .045, 8.6), V(x, .045, 20), X, .35, V(0, 1, 0), C(.96, .56, .70))                  # 粉色导向线
    for x0, x1, zz in ((-35, -16.8, 8.6), (16.8, 35, 8.6)): strip(g, V(x0, .045, zz), V(x1, .045, zz), Z, .25, V(0, 1, 0), C(.55, .80, .92))
    # 拱门 + 霓虹字
    zA = 19.0
    for sx in (-1, 1):
        for k in range(10): g.bevel(V(sx * 6.4, k * .6, zA), (1.0, .6, 1.0), 0.0, FLAT, C(.97, .52, .68) if k % 2 == 0 else WH, b=.05)
        g.prism(V(sx * 6.4, 6.0, zA), 8, .55, .05, .9, FLAT, C(.98, .84, .40), C(1.0, .92, .6), rot=np.pi / 8)
        bulb(g, V(sx * 6.4, 7.0, zA), E(C(1.0, .9, .6), .9), .3); lamps.append((sx * 6.4, 6.8, zA))
        g.solid(V(sx * 6.4, 0, zA), (1.0, 6.0, 1.0))
    arc = [V(-6.4 + 12.8 * t, 5.6 + 1.6 * np.sin(np.pi * t), zA) for t in np.linspace(0, 1, 13)]
    g.tube(arc, .24, WH, k=8)
    for t in np.linspace(.04, .96, 20): q = V(-6.4 + 12.8 * t, 5.6 + 1.6 * np.sin(np.pi * t) - .32, zA + .12); bulb(g, q, E(C(1.0, .86, .55), .9), .14)
    g.bevel(V(0, 3.75, zA - .1), (12.0, 1.7, .3), 0.0, FLAT, NAVY, b=.04)
    for s in (1, -1): strip(g, V(-6.0, 3.8, zA - .1 + s * .17), V(6.0, 3.8, zA - .1 + s * .17), V(0, 1, 0), .08, V(0, 0, s), E(C(.4, .95, 1.0), .85))
    cols = [E(C(1.0, .50, .78), .95), E(C(.45, .95, 1.0), .95), E(C(1.0, .86, .40), .95)]
    for s in (1, -1):
        o = V(0, 4.05, zA - .1 + s * .25)
        if s > 0: neon(g, o, "WELCOME", 1.15, cols)                                                                  # 大梁上已经有名字，拱门写迎宾
        else: h = G(); neon(h, V(0, 0, 0), "WELCOME", 1.15, cols); g.add(h, (0, 4.05, zA - .35), np.pi)
    # 排队栏杆（之字）：入口楼梯西侧
    xa, xb = -21.0, -12.2
    for i, zz in enumerate((13.9, 15.3, 16.7, 18.1)):
        a, b = (xa, xb - 1.6) if i % 2 == 0 else (xa + 1.6, xb)
        rail(g, V(a, 0, zz), V(b, 0, zz), C(.97, .55, .70), h=1.0, step=1.5)
    rail(g, V(xb, 0, 13.9), V(xb, 0, 18.1), C(.97, .55, .70), h=1.0, step=1.5)
    # 售票亭
    g.bevel(V(-27.5, 0, 15.5), (3.4, 2.9, 2.8), 0.0, PLASTER, C(.98, .93, .86), b=.05)
    _at.put(g, "shopwin_cafe", V(-28.8, .9, 16.92), X, Z, w=2.6, h=1.3, e=.30)                                       # 窗里：店内图
    for o, u, w, h in ((V(-28.9, .82, 16.9), X, 2.8, .1), (V(-28.9, 2.2, 16.9), X, 2.8, .1), (V(-28.9, .82, 16.9), X, .1, 1.48), (V(-26.2, .82, 16.9), X, .1, 1.48), (V(-27.55, .92, 16.9), X, .1, 1.28)):
        g.strip(o, u, Z, w, h, .06, WH)                                                                            # 白窗框 + 中梃
    g.box(V(-27.5, .95, 17.15), (2.8, .08, .45), 0.0, FLAT, WH, WH)
    for i in range(7):                                                                                             # 窗上条纹小雨篷
        x0 = -29.1 + i * 3.2 / 7; x1 = x0 + 3.2 / 7; col = C(.97, .52, .68) if i % 2 == 0 else C(.98, .97, .95)
        g.slab(V(x0, 2.55, 16.92), V(x1, 2.55, 16.92), V(x1, 2.2, 17.62), V(x0, 2.2, 17.62), FLAT, dim(col, .92), col, n=V(0, .9, .45))
        g.slab(V(x0, 2.2, 17.62), V(x1, 2.2, 17.62), V(x1, 2.02, 17.62), V(x0, 2.02, 17.62), FLAT, dim(col, .85), n=Z)
    _at.put(g, "poster_3", V(-25.78, .55, 16.5), -Z, X, w=1.1, e=.2)                                                  # 侧墙海报
    for s in (1, -1):                                                                                              # 窗前立式价目牌（两面）
        _at.put(g, "menu_1", V(-24.9 - .35 * s, .35, 17.6 + s * .03), X * s, Z * s, w=.7, e=.12)
    g.box(V(-24.9, 0, 17.6), (.06, .35, .06), 0.0, FLAT, NAVY, NAVY); g.box(V(-24.9, .35, 17.6), (.8, 1.05, .05), 0.0, FLAT, NAVY, NAVY)
    g.prism(V(-27.5, 2.9, 15.5), 8, 2.45, .2, 1.4, FLAT, C(.96, .50, .64), C(.98, .72, .80), rot=np.pi / 8)
    g.prism(V(-27.5, 2.86, 15.5), 8, 2.5, 2.5, .1, FLAT, E(C(1.0, .9, .6), .8), E(C(1.0, .9, .6), .8), cap=False, rot=np.pi / 8)
    g.blob(V(-27.5, 4.45, 15.5), .28, C(.98, .80, .30), C(1.0, .92, .55), seg=6, rings=4)
    g.solid(V(-27.5, 0, 15.5), (3.4, 2.9, 2.8)); lamps.append((-27.5, 3.0, 17.4))
    # 灯箱（双面海报）+ 自动售货机
    for k, (x, nm) in enumerate(((14.0, "poster_5"), (17.2, "poster_9"), (20.4, "poster_4"), (23.6, "poster_10"))):
        z = 15.0; g.bevel(V(x, 0, z), (.16, .4, .16), 0.0, FLAT, WH2); g.bevel(V(x, .4, z), (1.5, 2.1, .24), 0.0, FLAT, WH, b=.03)
        for s in (1, -1):
            o = V(x - .66 * s, .5, z + s * .125); _at.put(g, nm, o, X * s, Z * s, w=1.32, h=1.76, e=.55)
    for k, (x, nm) in enumerate(((26.8, "vend_blue"), (28.0, "vend_red"))):
        g.bevel(V(x, 0, 9.4), (1.1, 1.85, .75), 0.0, FLAT, C(.90, .90, .92), b=.03); _at.put(g, nm, V(x - .5, .05, 9.79), X, Z, w=1.0, h=1.75, e=.35)
        g.solid(V(x, 0, 9.4), (1.1, 1.85, .75))
    # 路灯（球灯）+ 彩灯串
    poles = [(-31.0, 19.0), (-16.0, 19.5), (16.0, 19.5), (31.0, 19.0), (-31.0, 9.5), (31.0, 11.5), (-30.0, -14.0), (30.0, -14.0)]
    for x, z in poles:
        g.tube([V(x, 0, z), V(x, 4.2, z)], .09, NAVY, k=6); g.prism(V(x, 0, z), 8, .2, .15, .5, FLAT, NAVY, NAVY)
        g.blob(V(x, 4.5, z), .32, E(C(1.0, .90, .72), .85), E(C(1.0, .96, .86), .9), seg=8, rings=4); lamps.append((x, 4.5, z))
    for (x0, z0), (x1, z1) in (((-16.0, 19.5), (-6.4, 19.0)), ((6.4, 19.0), (16.0, 19.5)), ((-31.0, 19.0), (-16.0, 19.5)), ((16.0, 19.5), (31.0, 19.0))):
        P = [V(x0 + (x1 - x0) * t, 4.3 - 1.1 * np.sin(np.pi * t), z0 + (z1 - z0) * t) for t in np.linspace(0, 1, 9)]; g.tube(P, .02, NAVY, k=3)
        for i, t in enumerate(np.linspace(.06, .94, 9)): bulb(g, V(x0 + (x1 - x0) * t, 4.3 - 1.1 * np.sin(np.pi * t) - .12, z0 + (z1 - z0) * t), rb(i / 9 + rng.uniform(0, .1), .55, 1.0, .9), .15)
    # 长椅、花钵
    for x, z, yw in ((-31.5, 13.5, np.pi / 2), (31.5, 15.5, -np.pi / 2), (-9.0, -12.0, 0.0), (9.0, -12.0, 0.0)):
        b = G(); b.box(V(0, .42, 0), (1.8, .08, .5), 0.0, WOOD, WOODC); b.box(V(0, .5, -.24), (1.8, .4, .06), 0.0, WOOD, WOODC)
        for sx in (-.75, .75): b.box(V(sx, 0, 0), (.08, .42, .45), 0.0, FLAT, NAVY)
        g.add(b, (x, 0, z), yw)
    for x, z, c in ((-34.0, 9.0, PINK), (-20.0, 9.5, LEMON), (20.0, 9.5, MINT), (34.0, 9.5, SKY), (-24.0, -18.0, MINT), (-8.0, -18.0, PINK), (8.0, -18.0, LEMON), (24.0, -18.0, SKY), (-34.0, 0.0, LEMON), (34.0, 0.0, PINK)):
        g.prism(V(x, 0, z), 10, .85, 1.0, .6, FLAT, dim(c, .8), c); g.blob(V(x, .95, z), (1.05, .7, 1.05), C(.22, .46, .30), C(.46, .70, .40), seg=8, rings=4, bump=.12, seed=int(abs(x * 7 + z) + 3))
    return lamps


# ---------------------------------------------------------------- 交付
def build(seed=0):
    rng = np.random.default_rng(seed + 811)
    st = G(); frame(st); station(st)
    de = G(); deck_detail(de); stairs(de, -9.0); stairs(de, 9.0); lamps = plaza(de, rng)
    pods = [pod(c, i) for i, c in enumerate(POD_COLS)]
    return {
        "size": (88.0, 40.0),            # 地面占地 70×40（腿脚 ±26.8、广场 ±35）；轮辋在 51 m 高处伸到 ±44
        "static": st, "detail": de,
        "anim": [{"type": "wheel", "rotor": rotor(), "pod": pods[0], "pods": pods, "n": NP, "r": R_POD, "hub": (0.0, HY, 0.0), "axis": (0.0, 0.0, 1.0), "rpm": 1.0 / 15.0, "phase": 0.0}],
        "lamps": lamps,
    }


def assemble(d, ang=0.0):
    """样板间用：把转子和 32 个吊舱按角度摆好合进一个 G（运行时由主控做）"""
    a = d["anim"][0]; g = G(); R = a["rotor"]; P, N, U, L, Cc, I = R.arrays(); c, s = np.cos(ang), np.sin(ang); M = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
    r = G(); r.P = [P @ M.T]; r.Nn = [N @ M.T]; r.U = [U]; r.L = [L]; r.C = [Cc]; r.I = [I]; r.n = len(P); g.add(r, a["hub"])
    for i in range(a["n"]):
        t = ang + i * 2 * np.pi / a["n"]; g.add(a["pods"][i % len(a["pods"])], (a["hub"][0] + a["r"] * np.cos(t), a["hub"][1] + a["r"] * np.sin(t), a["hub"][2]))
    return g


if __name__ == "__main__":
    sys.path.insert(0, os.path.abspath(HERE + "/../../city_machi"))
    from lab import shoot
    d = build(); a = d["anim"][0]
    print("static", tris(d["static"]), "detail", tris(d["detail"]), "rotor", tris(a["rotor"]), "pod", tris(a["pod"]), "solids", len(d["static"].solids) + len(d["detail"].solids), "lamps", len(d["lamps"]))
    wheel = assemble(d, .05)
    protos = {"st": d["static"], "de": d["detail"], "wh": wheel}
    inst = [("st", 0, 0, 0), ("de", 0, 0, 0), ("wh", 0, 0, 0)]
    cams = {"far": ("far", (70, 40, 190), (0, 42, 0), 50), "eye": ("eye", (-6, 1.6, 34), (-2, 9, 0), 62), "mid": ("mid", (38, 12, 60), (0, 22, 0), 55),
            "top": ("top", (30, 70, 30), (0, 48, 0), 55), "deck": ("deck", (12, 4.6, 6.5), (-4, 5, 0), 62), "side": ("side", (150, 30, 10), (0, 45, 0), 45),
            "plaza": ("plaza", (-24, 2.0, 26), (-18, 2.5, 10), 62), "pod": ("pod", (-7, 4.6, 7), (0, 5.5, 0), 55), "podx": ("podx", (5, 6.5, 16), (0, 6.5, 0), 40), "back": ("back", (-50, 25, -110), (0, 40, 0), 50)}
    pick = sys.argv[1:] or ["far", "eye"]
    night = 1.0 if "night" in pick else 0.0; gl = "gl" in pick; pick = [p for p in pick if p in cams]
    # 样板间没有夜空：夜景用「反照率压到 0.16 + 暗蓝环境光」近似（和 tower 同口径），看自发光
    shoot("cu_ferris" + ("_n" if night else ""), protos, inst, [cams[p] for p in pick], gl=gl, night=night,
          **({"extra": ["--surf-alb=0.16", "--lab-shadow=0.30,0.34,0.50"]} if night else {}))
