"""MC-01 首都高高架部件。坐标就是传进来的坐标（折线 P3 给世界坐标就出世界坐标），单位米，y 向上。
   deck(P3, w)            沿桥面中心线（N×3，桥面标高）扫出：沥青 + 标线、两侧护墙、隔音屏、灯杆、箱梁、检修道、排水管。箱梁底 = 桥面 − DEPTH（1.95）
   pier(h, w)             T 形墩：原点在墩脚中心，顺桥向 = ±z、横桥向 = x；h = 桥面标高 − 墩脚标高（自己扣掉箱梁厚）。摆放 yaw = pier_yaw(走向)
   ramp_wall(P3, w, gy)   桥面离地 < 4 米的落地段：两侧挡墙实心匝道，gy = 地面标高（一个数，或每个点一个）。路面和 deck 同宽同线，头尾直接接上
   end_gate()             匝道收费口：原点在路中心地面，车从 +z 往 −z 开进去，正面朝 +z；路宽 9.4，整体占 x ±6.65、z −4.6~6.9
   station(P3, s)         折线上弧长 s 处的 (点, yaw)：放桥墩、门架用。"""
import numpy as np
from kit import *
import atlas
X, Z = V(1, 0, 0), V(0, 0, 1)
DEPTH = 1.95                                                  # 桥面到箱梁底
ASPH = C(.46, .475, .53); ASPH2 = C(.40, .415, .47); PAINT = C(1.08, 1.08, 1.06); YEL = C(1.10, .82, .20)
CON = C(.83, .83, .82, .05); COND = C(.68, .67, .68, .15); JOINT = C(.27, .28, .34)          # 背光面给一点自发光 = 地面反弹光，桥底不发死
STL = C(.70, .80, .79, .14); STLD = C(.52, .61, .62, .13); STLX = C(.25, .30, .35, .06); PANEL = C(.80, .88, .89); PFR = C(.40, .50, .55); PIPE = C(.74, .76, .78)
BARH = 1.10                                                   # 护墙高


def arcs(P): return np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
def at(P, s): q = arcs(P); return np.stack([np.interp(s, q, P[:, i]) for i in range(3)], -1)
def station(P3, s):
    """弧长 s 处的点和朝向：yaw 使局部 +z 对着行进方向"""
    P = np.asarray(P3, float); p = at(P, s); t = at(P, min(s + .5, arcs(P)[-1])) - at(P, max(s - .5, 0)); return p, float(np.arctan2(t[0], t[2]))
def resample(P3, step):
    """等距重采样，原来的折点都留着（弯道不走样）"""
    P = np.asarray(P3, float); s = arcs(P); n = max(1, int(round(s[-1] / step))); k = np.linspace(0, s[-1], n + 1); k = np.unique(np.round(np.concatenate([k, [v for v in s if np.abs(k - v).min() > step * .3]]), 4)); return at(P, k), k
def frames(P):
    t = np.gradient(P, axis=0) if len(P) > 2 else np.repeat(np.diff(P, axis=0), len(P), 0); h = np.hypot(t[:, 0], t[:, 2])[:, None]; return np.concatenate([-t[:, 2:3] / h, 0 * h, t[:, 0:1] / h], 1), t / np.linalg.norm(t, axis=1)[:, None]


def loft(g, P, prof, lay, cols, s=None, R=None, flip=False):
    """沿线扫掠，颜色按断面点给（能做檐下暗、边缘亮）。prof = [(右, 上)]，从左往右走法线朝上；flip 反过来。lay：一个数或每段一个"""
    if R is None: R, _ = frames(P)
    s = arcs(P) if s is None else s; s = s - s[0] if len(s) == len(P) else arcs(P); acc = 0.0; K = [np.broadcast_to(np.asarray(c, float), (len(P), 4)) for c in cols]
    for j in range(len(prof) - 1):
        (x0, y0), (x1, y1) = prof[j], prof[j + 1]; ln = np.hypot(x1 - x0, y1 - y0); l = lay[j] if isinstance(lay, (list, tuple)) else lay
        if ln < 1e-6: continue
        if l is None: acc += ln; continue
        A, B = P + R * x0 + UP * y0, P + R * x1 + UP * y1; n = (R * -(y1 - y0) + UP * (x1 - x0)) / ln * (-1 if flip else 1); k = 1 / span(l); u = lambda a: np.stack([s * k, np.full_like(s, a * k)], 1); ua, ub = u(acc), u(acc + ln); c0, c1 = (K[2 * j], K[2 * j + 1]) if len(K) == 2 * (len(prof) - 1) else (K[j], K[j + 1])
        g.raw([A[:-1], A[1:], B[1:], B[:-1]], [n[:-1], n[1:], n[1:], n[:-1]], [c0[:-1], c0[1:], c1[1:], c1[:-1]], l, [ua[:-1], ua[1:], ub[1:], ub[:-1]]); acc += ln


def capend(g, P, R, t, prof, lay, c, i, sg):
    """断面封头（扇形）"""
    q = [P[i] + R[i] * x + UP * y for x, y in prof]; m = sum(q) / len(q)
    for a, b in zip(q, q[1:] + q[:1]): g.slab(m, a, b, b, lay, c, n=t[i] * sg)


# ---------------------------------------------------------------- 路面：标线和沥青并排，不叠
def road(g, P, s, w, joints=()):
    b = w / 2 - .30; e = b - .62; R, _ = frames(P); half = .075
    loft(g, P, [(-b, 0), (-e - .15, 0), (-e, 0), (-half, 0)], ASPHALT, [ASPH2, ASPH, PAINT, PAINT, ASPH, ASPH], s, R); loft(g, P, [(half, 0), (e, 0), (e + .15, 0), (b, 0)], ASPHALT, [ASPH, ASPH, PAINT, PAINT, ASPH, ASPH2], s, R)
    L = s[-1]; cut = [0.0]; col = []; on = False; x = 0.0                               # 中线：6 米实 6 米空
    while x < L - 1e-6: x = min(x + (6.0 if on else 6.0), L); cut.append(x); col.append(PAINT if on else ASPH); on = not on
    for a, c_, c in zip(cut[:-1], cut[1:], col):
        k = np.unique(np.concatenate([[a, c_], s[(s > a + .01) & (s < c_ - .01)]])); q = at(P, k); r = np.stack([np.interp(k, s, R[:, i]) for i in range(3)], 1); loft(g, q, [(-half, 0), (half, 0)], ASPHALT, [c, c], k, r)
    for j in joints:                                                                   # 伸缩缝：钢梳齿条，高出 6.5 厘米
        p, yaw = station(P, j); g.box(p, (2 * b, .065, .34), yaw, FLAT, C(.36, .37, .42), C(.50, .52, .57)); g.flat(*[p + UP * .13 + V(np.cos(yaw) * a + np.sin(yaw) * d, 0, -np.sin(yaw) * a + np.cos(yaw) * d) - UP * .06 for a, d in ((-b, -.03), (b, -.03), (b, .03), (-b, .03))], UP, FLAT, C(.12, .12, .15))


def barrier(g, P, s, w, side, skirt=.42, refl=True):
    """混凝土护墙：内侧斜面、压顶亮边、外侧滴水线；side = ±1"""
    h = w / 2; R, t = frames(P); sg = side; pts = [(h - .30, 0), (h - .30, .16), (h - .235, BARH - .06), (h - .205, BARH), (h - .03, BARH), (h, BARH - .05), (h, -skirt), (h - .12, -skirt - .06)]
    cs = [dim(CON, .62), dim(CON, .78), dim(CON, .78), CON, np.clip(dim(CON, 1.08), 0, 1), np.clip(dim(CON, 1.12), 0, 1), np.clip(dim(CON, 1.12), 0, 1), np.clip(dim(CON, 1.12), 0, 1), np.clip(dim(CON, 1.12), 0, 1), CON, CON, dim(CON, .80), dim(CON, .50), dim(CON, .44)]
    loft(g, P, [(x * sg, y) for x, y in pts], [CONCRETE] * 2 + [FLAT] * 3 + [CONCRETE, FLAT], cs, s, R, flip=sg < 0)
    for y, hh, c in ((-.10, .05, dim(CON, .48)), (.62, .22, STL)): loft(g, P, [((h + .02) * sg, y + hh), ((h + .02) * sg, y)], FLAT, [c, dim(c, .9)], s, R, flip=sg < 0)      # 外侧：一道阴影缝 + 一条蓝灰色带
    L = s[-1]
    for a in np.arange(2.5, L - 1, 5.0):                                                # 5 米一道竖缝；内侧反光点
        p, yaw = station(P, a); r = V(np.cos(yaw), 0, -np.sin(yaw)); r = r * np.sign(r @ np.array([np.interp(a, s, R[:, i]) for i in range(3)])) * sg; f = V(np.sin(yaw), 0, np.cos(yaw)); o = p + r * (h + .025) - f * .02
        g.slab(o - UP * skirt, o + f * .04 - UP * skirt, o + f * .04 + UP * (BARH - .06), o + UP * (BARH - .06), FLAT, JOINT, dim(JOINT, 1.2), n=r)
        if refl and int(a / 5) % 2 == 0: g.box(p + r * (h - .12) + UP * BARH, (.05, .16, .10), yaw, FLAT, C(.95, .55, .12, .25))
    for i, q in ((0, -1), (-1, 1)): capend(g, P, R, t, [(x * sg, y) for x, y in pts], FLAT, dim(CON, .9), i, q)


def screen(g, P, s, w, side, a, b):
    """隔音屏：H 形立柱每 2 米，浅色不透明板两层（下板深、上板浅），顶框；内弯一点"""
    n = max(1, int(round((b - a) / 2.0))); k = np.linspace(a, b, n + 1); Q = at(P, k); R0, _ = frames(P); R = np.stack([np.interp(k, s, R0[:, i]) for i in range(3)], 1) * side; x = w / 2 - .12; y0, y1, y2 = BARH, BARH + .78, BARH + 1.62; in_ = .16
    for (ya, xa, ca), (yb, xb, cb) in (((y0 + .05, x, dim(STL, .92)), (y1 - .03, x, STL)), ((y1 + .03, x, dim(PANEL, .93)), (y2, x - in_, PANEL))):
        for s_ in (1, -1):
            A, B = Q + R * (xa + .015 * s_) + UP * ya, Q + R * (xb + .015 * s_) + UP * yb; nn = R[:-1] * s_; g.raw([A[:-1], A[1:], B[1:], B[:-1]], [nn] * 4, [np.tile(ca, (n, 1)), np.tile(ca, (n, 1)), np.tile(cb, (n, 1)), np.tile(cb, (n, 1))], FLAT)
    for i in range(n + 1):
        q = Q[i]; g.beam(q + R[i] * x + UP * y0, q + R[i] * x + UP * y1, .12, .10, FLAT, PFR); g.beam(q + R[i] * x + UP * y1, q + R[i] * (x - in_) + UP * (y2 + .06), .12, .10, FLAT, PFR)
    for i in range(n):
        for y, d, t in ((y1, x, .07), (y2 + .03, x - in_, .09)): g.beam(Q[i] + R[i] * d + UP * y, Q[i + 1] + R[i + 1] * d + UP * y, t, t, FLAT, PFR)


def lamp(g, p, r):
    """桥上的灯：杆在护墙外侧，弯臂伸到路面上；r = 指向路中心的单位向量"""
    b = p - r * .02; c = C(.70, .74, .78); g.box(b - UP * .1, (.24, .34, .24), np.arctan2(r[0], r[2]), FLAT, STLD, STL); pts = [b, b + UP * 5.2, b + UP * 6.3 + r * .25, b + UP * 6.85 + r * .95, b + UP * 6.98 + r * 1.9]; g.tube(pts, [.085, .065, .055, .05, .045], c, 6)
    e = pts[-1]; a = np.arctan2(r[0], r[2]); g.box(e + r * .28 - UP * .05, (.26, .11, .78), a, FLAT, C(.50, .54, .60), C(.78, .80, .84)); n = V(np.cos(a), 0, -np.sin(a)); q = e + r * .28 - UP * .065; g.slab(q - n * .10 - r * .32, q + n * .10 - r * .32, q + n * .10 + r * .32, q - n * .10 + r * .32, FLAT, C(1, .97, .88, .85), n=-UP); g.lamps.append(tuple(q - UP * .1))


# ---------------------------------------------------------------- 箱梁（桥下看得最多的面）
def girder(g, P, s, w, rich=True):
    """翼缘底（混凝土，越靠里越暗）+ 钢箱梁（竖加劲肋、上下翼缘板、接缝）+ 检修道 + 排水管"""
    h = w / 2; R, t = frames(P); bx, by, tx, ty = 1.75, -DEPTH, 2.05, -.66; L = s[-1]
    loft(g, P, [(-h + .12, -.48), (-3.3, -.56), (-tx, ty)], CONCRETE, [dim(COND, .96), dim(COND, .74), dim(COND, .74), dim(COND, .46)], s, R, flip=True); loft(g, P, [(tx, ty), (3.3, -.56), (h - .12, -.48)], CONCRETE, [dim(COND, .46), dim(COND, .74), dim(COND, .74), dim(COND, .96)], s, R, flip=True)
    for sg in (-1, 1):                                                                  # 上翼缘板、腹板、下翼缘板
        F = sg > 0; loft(g, P, [((tx + .16) * sg, ty), ((tx + .16) * sg, ty - .09), (tx * sg, ty - .09), (bx * sg, by + .10), ((bx + .16) * sg, by + .10), ((bx + .16) * sg, by)], FLAT, [STLD, STLD, STLX, STLX, dim(STLD, .62), STL, np.clip(dim(STL, 1.2), 0, 1), np.clip(dim(STL, 1.1), 0, 1), STL, dim(STL, .9)], s, R, flip=not F)
    c = dim(STLD, .92); loft(g, P, [(-bx - .16, by), (-.6, by), (.6, by), (bx + .16, by)], FLAT, [dim(STL, .82), c, c, c, c, dim(STL, .82)], s, R, flip=True)
    for sg in (-.6, .6): loft(g, P, [(sg - .03, by - .02), (sg + .03, by - .02)], FLAT, [STLX, STLX], s, R, flip=True)
    if not rich:
        for i, q in ((0, -1), (-1, 1)): capend(g, P, R, t, [(-h + .1, -.02), (h - .1, -.02), (h - .12, -.48), (tx, ty), (bx, by), (-bx, by), (-tx, ty), (-h + .12, -.48)], FLAT, COND, i, q)
        return
    k = np.arange(1.25, L, 2.5); Q = at(P, k); r = np.stack([np.interp(k, s, R[:, i]) for i in range(3)], 1); f = np.stack([np.interp(k, s, t[:, i]) for i in range(3)], 1)
    for q, rr, ff, i in zip(Q, r, f, range(len(k))):
        for sg in (-1, 1):                                                              # 竖肋：外边亮、两侧一明一暗
            a0, a1 = q + rr * tx * sg + UP * (ty - .09), q + rr * bx * sg + UP * (by + .10); o = rr * sg * .15; e = ff * .025
            g.slab(a1 + o - e, a1 + o + e, a0 + o + e, a0 + o - e, FLAT, STL, dim(STLD, .8), n=rr * sg); g.slab(a1 - ff * .025, a1 + o - e, a0 + o - e, a0 - ff * .025, FLAT, dim(STL, .86), dim(STLX, .9), n=-ff); g.slab(a1 + ff * .025, a1 + o + e, a0 + o + e, a0 + ff * .025, FLAT, dim(STL, .72), dim(STLX, .8), n=ff)
        if i % 2 == 0:                                                                  # 翼缘底横梁（挑梁）+ 底板接缝
            for sg in (-1, 1): a, b = q + rr * (tx + .05) * sg, q + rr * (h - .35) * sg; g.slab(a + UP * -1.18, b + UP * -.66, b + UP * -.50, a + UP * (ty - .02), FLAT, dim(STLD, .72), n=ff); g.slab(a + UP * -1.18, b + UP * -.66, b + UP * -.50, a + UP * (ty - .02), FLAT, dim(STLD, .88), n=-ff); g.slab(a + UP * -1.18 - ff * .07, a + UP * -1.18 + ff * .07, b + UP * -.66 + ff * .07, b + UP * -.66 - ff * .07, FLAT, STLD, STL, n=-UP)
            if i % 4 == 0:                                                              # 10 米一道拼接：腹板拼接板 + 底板拼接板
                for sg in (-1, 1):
                    lo, up = q + rr * (bx + .05 + .04) * sg + UP * (by + .24), q + rr * (tx - .04 + .04) * sg + UP * (ty - .22); nn = rr * sg - UP * .2; e = ff * .34
                    for z in (-1, 1): m = ff * .72 * z; g.slab(lo + m - e, lo + m + e, up + m + e, up + m - e, FLAT, dim(STL, .86), dim(STLD, .92), n=nn)
                for x in (-1.15, 1.15): o = q + rr * x + UP * (by - .03); g.slab(o - rr * .42 - ff * .45, o + rr * .42 - ff * .45, o + rr * .42 + ff * .45, o - rr * .42 + ff * .45, FLAT, dim(STL, .86), n=-UP)
            if i % 6 == 2:                                                              # 桥底灯
                o = q + UP * (by - .12); a = float(np.arctan2(ff[0], ff[2])); g.box(o, (.34, .12, 1.3), a, FLAT, C(.50, .54, .58)); u = rr * .11; v = ff * .58; o = o - UP * .012; g.slab(o - u - v, o + u - v, o + u + v, o - u + v, FLAT, C(1, .98, .92, .8), n=-UP)
            g.slab(q + rr * -bx - ff * .04 + UP * (by - .02), q + rr * bx - ff * .04 + UP * (by - .02), q + rr * bx + ff * .04 + UP * (by - .02), q + rr * -bx + ff * .04 + UP * (by - .02), FLAT, STLX, n=-UP)
    # 检修道（右侧）：格栅板 + 两道扶手 + 立杆；排水管 + 电缆管（左侧）
    x0, x1, y = 2.25, 2.95, -1.52; loft(g, P, [(x0, y), (x1, y)], FLAT, [STLD, STL], s, R); loft(g, P, [(x0, y - .06), (x1, y - .06)], FLAT, [dim(STLX, .9), dim(STLD, .9)], s, R, flip=True); loft(g, P, [(x1, y), (x1, y - .07)], FLAT, [np.clip(dim(STL, 1.15), 0, 1), STL], s, R)
    for q, rr, ff, i in zip(Q, r, f, range(len(k))):
        if i % 2: continue
        g.beam(q + rr * (x1 - .03) + UP * y, q + rr * (x1 - .03) + UP * (ty + .02), .045, .045, FLAT, PFR); g.beam(q + rr * (bx + .1) + UP * (y - .10), q + rr * x1 + UP * (y - .10), .07, .07, FLAT, STLX)
        o = q - rr * 2.42 + UP * -1.36; g.beam(o + rr * .5, o - rr * .22, .05, .05, FLAT, STLX)
    R2 = lambda d, yy: P + R * d + UP * yy
    for yy in (-1.20, -.92): g.tube(R2(x1 - .03, yy), .024, PFR, 4)
    g.tube(R2(-2.40, -1.24), .085, PIPE, 6); g.tube(R2(-2.58, -1.30), .035, C(.86, .50, .20), 4); g.tube(R2(-2.20, -1.29), .05, dim(PIPE, .6), 4)
    for i, q in ((0, -1), (-1, 1)): capend(g, P, R, t, [(-h + .1, -.02), (h - .1, -.02), (h - .12, -.48), (tx, ty), (bx, by), (-bx, by), (-tx, ty), (-h + .12, -.48)], FLAT, COND, i, q)


def solids_road(g, P, w, thick=1.6, gy=None):
    """碰撞：逐段桥面（长边沿局部 +x，h2 = 另一头顶高）+ 两侧护墙（高 1.3）"""
    R, _ = frames(P); gy = None if gy is None else np.broadcast_to(np.asarray(gy, float), (len(P),))
    hd = np.arctan2(np.diff(P[:, 2]), np.diff(P[:, 0])); tu = np.abs((np.diff(hd) + np.pi) % (2 * np.pi) - np.pi); tu = np.r_[0, tu, 0]      # 每个折点的转角
    for i in range(len(P) - 1):
        a, b = P[i], P[i + 1]; d = b - a; L = np.hypot(d[0], d[2]); yaw = float(np.arctan2(-d[2], d[0])); m = (a + b) / 2; y0 = min(a[1], b[1]) - thick if gy is None else min(gy[i], gy[i + 1]) - .5
        ex = .12 + w * max(tu[i], tu[i + 1])      # 弯道：每段是弦上的直盒，弯外侧两段之间会裂开 半宽 × 转角，加长盖住（车道 / 载具不会在缝里掉一下）
        g.solid((m[0], y0, m[2]), (L + ex, a[1] - y0, w), yaw, b[1] - y0)
        y1 = min(a[1], b[1]) - .4
        for sg in (-1, 1): q = m + (R[i] + R[i + 1]) / 2 * sg * (w / 2 - .25); g.solid((q[0], y1, q[2]), (L + ex, a[1] + 1.3 - y1, .5), yaw, b[1] + 1.3 - y1)


def deck(P3, w=9.4, step=5.0, screens=True, lamps=True, joint=25.0, seed=0, rich=True):
    """桥面一段。screens：隔音屏左右交替出现（每 24 米一片 16 米）；lamps：每 30 米一盏，左右交替；rich=False = 远看 / 手机简化档（不要竖肋、挑梁、检修道、管线、隔音屏）"""
    g = G(); P, s = resample(P3, step); L = s[-1]; R, _ = frames(P); road(g, P, s, w, np.arange(joint / 2, L - 1, joint)); girder(g, P, s, w, rich)
    for sg in (-1, 1): barrier(g, P, s, w, sg)
    if screens and rich:
        k = 0; a = 3.0
        while a + 10 < L: screen(g, P, s, w, 1 if (k + seed) % 2 else -1, a, min(a + 16, L - 1)); a += 18 if k % 3 else 24; k += 1
    if lamps:
        for i, a in enumerate(np.arange(min(12.0, L / 2), L, 30.0)): p = at(P, a); r = np.array([np.interp(a, s, R[:, j]) for j in range(3)]); sg = 1 if (i + seed) % 2 == 0 else -1; lamp(g, p + r * sg * (w / 2 + .02) + UP * .35, -r * sg / np.linalg.norm(r))
    solids_road(g, P, w); return g


# ---------------------------------------------------------------- 桥墩
def rrect(a, b, r, k=3):
    """圆角矩形一圈点 (x, z) + 法线"""
    out = []
    for cx, cz, t0 in ((a - r, b - r, 0), (-a + r, b - r, 90), (-a + r, -b + r, 180), (a - r, -b + r, 270)):
        for t in np.radians(np.linspace(t0, t0 + 90, k)): out.append((cx + r * np.cos(t), cz + r * np.sin(t), np.cos(t), np.sin(t)))
    return out
def shaft(g, ring, y0, y1, layer, c0, c1, off=0.0, hazard=False):
    """柱身一段：ring = rrect(...)，off 往外加厚；UV 按周长连续"""
    q = np.array(ring + ring[:1]); P = np.stack([q[:, 0] + q[:, 2] * off, 0 * q[:, 0], q[:, 1] + q[:, 3] * off], 1); N = np.stack([q[:, 2], 0 * q[:, 0], q[:, 3]], 1); u = arcs(P) / (span(layer) if not hazard else 1.0); k = 1 / span(layer); n = len(P) - 1; A, B = P + UP * y0, P + UP * y1; o = np.ones(n)
    g.raw([A[:-1], A[1:], B[1:], B[:-1]], [N[:-1], N[1:], N[1:], N[:-1]], [np.tile(c, (n, 1)) for c in (c0, c0, c1, c1)], HAZARD if hazard else layer, [np.stack([u[:-1], -y0 * k * o], 1), np.stack([u[1:], -y0 * k * o], 1), np.stack([u[1:], -y1 * k * o], 1), np.stack([u[:-1], -y1 * k * o], 1)])


def pier(h, w=9.4, number=0):
    """T 形墩：圆角柱 + 两头上翘的盖梁 + 支座 + 排水管 + 黄黑反光带 + 编号牌。h = 桥面 − 墩脚"""
    g = G(); top = h - DEPTH; yb = top - .30; ch = 1.55; yc = yb - ch; a, b = 1.30, .95; ring = rrect(a, b, .42); D2 = 1.10; W2 = w / 2 - .75
    shaft(g, ring, -.6, .5, CONCRETE, dim(CON, .42), dim(CON, .62)); shaft(g, ring, .5, 3.2, CONCRETE, dim(CON, .62), dim(CON, .84)); shaft(g, ring, 3.2, yc + .05, CONCRETE, dim(CON, .84), dim(CON, .60))
    shaft(g, ring, .55, 1.75, FLAT, C(1, 1, 1), C(1, 1, 1), .03, hazard=True); shaft(g, ring, 1.75, 1.83, FLAT, C(.93, .93, .95), C(.93, .93, .95), .03); shaft(g, ring, .47, .55, FLAT, C(.93, .93, .95), C(.93, .93, .95), .03)
    for y in np.arange(3.6, yc - .6, 2.4): shaft(g, ring, y, y + .05, FLAT, JOINT, JOINT, .012)                       # 模板缝
    # 基座台
    g.bevel((0, -.45, 0), (3.5, .60, 2.8), 0, CONCRETE, dim(CON, .78), .08)
    # 盖梁：下沿斜、倒角；正背面 + 底面 + 顶面 + 端面
    be = .10
    for s in (1, -1):
        z = D2 * s; n = Z * s
        ym = yb - .62; hi = dim(CON, .92); lo = dim(CON, .58); md = dim(CON, .72)
        g.slab(V(-W2, ym, z), V(W2, ym, z), V(W2, yb - be, z), V(-W2, yb - be, z), CONCRETE, md, hi, n=n); g.slab(V(-a - .25, yc, z), V(a + .25, yc, z), V(W2, ym, z), V(-W2, ym, z), CONCRETE, lo, md, n=n)
        g.slab(V(-W2, yb - be, z), V(W2, yb - be, z), V(W2 - be, yb, z - be * s), V(-W2 + be, yb, z - be * s), FLAT, np.clip(dim(CON, 1.1), 0, 1), n=n + UP)
        g.slab(V(-W2, yb - be - .10, z + .012 * s), V(W2, yb - be - .10, z + .012 * s), V(W2, yb - be - .06, z + .012 * s), V(-W2, yb - be - .06, z + .012 * s), FLAT, JOINT, n=n)
    for s in (1, -1):
        x = W2 * s; g.slab(V(x, yb - .62, D2), V(x, yb - .62, -D2), V(x, yb - be, -D2), V(x, yb - be, D2), CONCRETE, dim(CON, .70), dim(CON, .9), n=X * s); g.slab(V(x, yb - be, D2), V(x, yb - be, -D2), V(x - be * s, yb, -D2 + be), V(x - be * s, yb, D2 - be), FLAT, np.clip(dim(CON, 1.1), 0, 1), n=X * s + UP)
        i = (a + .25) * s; g.slab(V(i, yc, D2), V(i, yc, -D2), V(x, yb - .62, -D2), V(x, yb - .62, D2), CONCRETE, dim(CON, .44), dim(CON, .66), n=V(s * .2, -1, 0))
    g.slab(V(-a - .25, yc, D2), V(a + .25, yc, D2), V(a + .25, yc, -D2), V(-a - .25, yc, -D2), CONCRETE, dim(CON, .40), n=-UP); g.flat((-W2 + be, yb, -D2 + be), (W2 - be, yb, -D2 + be), (W2 - be, yb, D2 - be), (-W2 + be, yb, D2 - be), UP, CONCRETE, dim(CON, .70))
    # 支座两组 + 防震挡块 + 限位钢件
    for x in (-1.45, 1.45):
        g.box((x, yb, 0), (.95, .10, .95), 0, FLAT, C(.60, .60, .62)); g.box((x, yb + .10, 0), (.70, .12, .70), 0, FLAT, C(.13, .13, .16)); g.box((x, yb + .22, 0), (.86, .08, .86), 0, FLAT, STLD, STL); g.box((x * 1.62, yb, 0), (.42, .46, 1.0), 0, FLAT, dim(CON, .7), dim(CON, .9))
    # 排水管：从盖梁顶绕到柱侧直落；检修爬梯；编号牌
    x = a + .14; g.tube([(W2 - .9, yb + .5, -D2 - .14), (W2 - .9, yb - .55, -D2 - .14), (W2 - 1.3, yc + .30, -D2 - .14), (x, yc - .25, -.62), (x, yc - .8, -.5), (x, .75, -.5), (x + .12, .35, -.5)], .085, PIPE, 6)
    for y in np.arange(1.9, yc - 1, 2.2): g.box((x - .04, y, -.5), (.22, .06, .26), 0, FLAT, C(.42, .44, .50))
    for s in (1, -1):
        n = Z * s; u = X * s; o = V(-.36 * s, 2.15, (b + .03) * s); g.face(o - u * .04 - UP * .04 - n * .012, u, .80, .60, n, FLAT, C(.90, .91, .93)); plate(g, o, u, n, .72, .52, number)
        if h > 9: atlas.put(g, "notice_%d" % (1 + number % 3), V(-.22 * s, 2.95, (b + .02) * s), u, n, w=.44)
    g.solid((0, -.5, 0), (2 * a, yc + .7, 2 * b)); g.solid((0, yc, 0), (2 * W2, ch, 2 * D2)); return g


SEG = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcdfg", "P": "abefg", "-": "g"}
def digits(g, o, u, n, h, txt, c):
    """编号：七段字，几何薄片"""
    w = h * .52; t = h * .17
    for ch in txt:
        for k in SEG[ch]: x, y, ww, hh = {"a": (0, h - t, w, t), "d": (0, 0, w, t), "g": (0, (h - t) / 2, w, t), "f": (0, h / 2, t, h / 2), "e": (0, 0, t, h / 2), "b": (w - t, h / 2, t, h / 2), "c": (w - t, 0, t, h / 2)}[k]; g.face(o + u * x + UP * y, u, ww, hh, n, FLAT, c)
        o = o + u * (w + h * .16)
def plate(g, o, u, n, w, h, number):
    g.face(o, u, w, h, n, FLAT, C(.08, .36, .27)); g.face(o + n * .012 + UP * (h - .13) + u * .05, u, w - .1, .035, n, FLAT, C(.94, .95, .95)); digits(g, o + n * .015 + u * .09 + UP * .10, u, n, .24, "P-%02d" % (number % 100), C(.95, .96, .96))


# ---------------------------------------------------------------- 落地匝道
def ramp_wall(P3, w=9.4, ground_y=0.0, step=3.0, posts=True):
    """挡墙实心匝道：3 米一块预制板（竖缝 + 横向凹槽）、扶壁柱、压顶线、墙脚泛水孔"""
    g = G(); P, s = resample(P3, step); R, t = frames(P); L = s[-1]; src = np.asarray(P3, float); gy = np.full(len(P), float(ground_y)) if np.ndim(ground_y) == 0 else np.interp(s, arcs(src), np.asarray(ground_y, float)); road(g, P, s, w); h = w / 2
    for sg in (-1, 1):
        barrier(g, P, s, w, sg, skirt=.28); RR = R * sg; x = h - .07; Q = P + RR * x; H = np.maximum(P[:, 1] - .28 - gy, 0.0); u = s / span(CONCRETE); k = 1 / span(CONCRETE); nn = (RR[:-1] + RR[1:]) / 2
        base = Q.copy(); base[:, 1] = gy - .3; lip = Q.copy(); lip[:, 1] = gy + np.minimum(.5, H); tp = Q.copy(); tp[:, 1] = gy + H
        for A, B, ca, cb in ((base, lip, dim(CON, .42), dim(CON, .64)), (lip, tp, dim(CON, .64), dim(CON, .86))):
            va, vb = -A[:, 1] * k, -B[:, 1] * k; n = len(P) - 1; g.raw([A[:-1], A[1:], B[1:], B[:-1]], [nn] * 4, [np.tile(c, (n, 1)) for c in (ca, ca, cb, cb)], CONCRETE, [np.stack([u[:-1], va[:-1]], 1), np.stack([u[1:], va[1:]], 1), np.stack([u[1:], vb[1:]], 1), np.stack([u[:-1], vb[:-1]], 1)])
        for i in range(len(P)):                                                         # 扶壁 / 竖缝、横槽、泛水孔
            f = t[i] * V(1, 0, 1); f /= np.linalg.norm(f); r = RR[i]; q = V(Q[i][0], gy[i], Q[i][2])
            if H[i] > .25:
                o = q + r * .012 - f * .03; g.slab(o, o + f * .06, o + f * .06 + UP * H[i], o + UP * H[i], FLAT, JOINT, n=r)
            if i % 2 == 0 and H[i] > .9 and posts:
                yaw = np.arctan2(r[0], r[2]); g.box(q - UP * .3 + r * .05, (.46, H[i] + .28, .34), yaw, CONCRETE, dim(CON, .60), CON, top=FLAT, topc=np.clip(dim(CON, 1.1), 0, 1))
            if i < len(P) - 1 and min(H[i], H[i + 1]) > 1.3:
                m = (Q[i] + Q[i + 1]) / 2; c = V(m[0], (gy[i] + gy[i + 1]) / 2 + .55, m[2]); g.slab(c + r * .015 - f * .06, c + r * .015 + f * .06, c + r * .015 + f * .06 + UP * .12, c + r * .015 - f * .06 + UP * .12, FLAT, C(.14, .15, .19), n=r); e = f * .02; g.slab(c + r * .013 - e * 2 - UP * .5, c + r * .013 + e * 2 - UP * .5, c + r * .013 + e, c + r * .013 - e, FLAT, dim(CON, .50), dim(CON, .46), n=r)
        for dy in (1.25, 2.45):                                                         # 横向凹槽（跟地面平行）
            for i in range(len(P) - 1):
                if min(H[i], H[i + 1]) > dy + .25: a, b = V(Q[i][0], gy[i] + dy, Q[i][2]) + RR[i] * .012, V(Q[i + 1][0], gy[i + 1] + dy, Q[i + 1][2]) + RR[i + 1] * .012; g.slab(a, b, b + UP * .05, a + UP * .05, FLAT, dim(JOINT, 1.15), n=RR[i])
    for i, q in ((0, -1), (-1, 1)):                                                     # 端头封板
        a, b = P[i] - R[i] * (h - .07), P[i] + R[i] * (h - .07)
        if P[i][1] - gy[i] < .35:
            for sg in (-1, 1):
                o = P[i] + R[i] * sg * (h - .15) + t[i] * q * .30; yaw = float(np.arctan2(t[i][0], t[i][2])); ring = rrect(.24, .34, .16); e = G(); shaft(e, ring, 0, .14, FLAT, dim(CON, .6), dim(CON, .8), .06); shaft(e, ring, .14, 1.02, FLAT, C(1, 1, 1), C(1, 1, 1), 0, hazard=True); shaft(e, ring, 1.02, 1.12, FLAT, WHITE, WHITE); e.flat((-.15, 1.12, -.25), (.15, 1.12, -.25), (.15, 1.12, .25), (-.15, 1.12, .25), UP, FLAT, WHITE); g.add(e, o, yaw)
        if P[i][1] - gy[i] > .1: g.slab(V(a[0], gy[i] - .3, a[2]), V(b[0], gy[i] - .3, b[2]), b - UP * .01, a - UP * .01, CONCRETE, dim(CON, .5), dim(CON, .8), n=t[i] * q)
    solids_road(g, P, w, gy=gy); return g


# ---------------------------------------------------------------- 收费口
def cush(g, x, z):
    """黄黑防撞桶：桶身 + 两道黑箍 + 圆顶"""
    g.prism((x, 0, z), 10, .34, .31, .86, FLAT, dim(YELP, .78), YELP, cap=False); g.prism((x, .86, z), 10, .31, .16, .12, FLAT, YELP, np.clip(dim(YELP, 1.1), 0, 1))
    for y in (.22, .56): g.prism((x, y, z), 10, .345 - y * .035, .345 - (y + .17) * .035, .17, FLAT, C(.13, .13, .16), cap=False)
def booth(g, x, z, s):
    """收费亭：s = 窗口朝哪边（±1 = ±x 那侧是车道）"""
    y = .22; w, d, hh = 1.35, 2.3, 2.45; x0, x1, z0, z1 = x - w / 2, x + w / 2, z - d / 2, z + d / 2; c = C(.90, .91, .90); gl = C(.17, .24, .32); HH = [(.18, .95, w - .36, 1.02)]
    for o, u, n, ww in ((V(x0, y, z1), X, Z, w), (V(x1, y, z0), -X, -Z, w), (V(x1, y, z1), -Z, X, d), (V(x0, y, z0), Z, -X, d)):
        q = [(.15, .95, ww - .30, 1.05)]; g.wall(o, u, n, ww, hh, FLAT, dim(c, .86), q, .10, hi=c); g.face(o + u * .15 + UP * .95 - n * .10, u, ww - .3, 1.05, n, FLAT, dim(gl, .9), C(.36, .48, .58)); g.face(o + UP * .62 + n * .015, u, ww, .16, n, FLAT, C(.07, .42, .30)); g.face(o + n * .012, u, ww, .10, n, FLAT, C(.34, .35, .40))
        if ww > 2: g.box(o + u * ww / 2 + UP * .95 - n * .05, (.05, 1.05, .05), 0, FLAT, C(.70, .72, .74))
        m = o + u * (ww / 2 - .28) + UP * .98 - n * .085; g.face(m, u, .34, .52, n, FLAT, C(.30, .36, .46), C(.42, .48, .58))
    g.box((x, y + hh, z), (w + .5, .10, d + .6), 0, FLAT, C(.34, .36, .42), bottom=True); g.bevel((x, y + hh + .10, z), (w + .36, .22, d + .46), 0, FLAT, C(.08, .46, .33), .05); g.flat((x - .4, y + hh - .012, z - .6), (x + .4, y + hh - .012, z - .6), (x + .4, y + hh - .012, z + .6), (x - .4, y + hh - .012, z + .6), -UP, FLAT, C(1, .97, .88, .7))
    xx = x + s * (w / 2 + .10); g.box((xx, y + .92, z), (.22, .05, .9), 0, FLAT, STEEL, bottom=True); g.box((x, y + hh + .32, z - .6), (.5, .26, .7), 0, FLAT, C(.70, .72, .74), C(.84, .85, .85)); g.lamps.append((x, y + hh - .1, z)); g.solid((x, 0, z), (w + .1, 3.0, d + .1))


def end_gate():
    """收费口：门架绿牌 + 两个小亭（路两侧）+ 栏杆 + 防撞桶 + 车道灯；路面归 ramp_wall / 地面"""
    g = G(); hw = 4.7; H = 6.2
    # 两侧安全岛：路缘亮边，岛头黄黑
    for s in (-1, 1):
        x = s * (hw + 1.0); g.bevel((x, 0, -.4), (1.9, .22, 8.4), 0, CONCRETE, C(.80, .80, .79), .05); g.prism((x, 0, 3.8), 12, .95, .90, .22, FLAT, YELP, C(.98, .80, .22)); [g.box((x + dx, .22, 4.15), (.24, .015, .7), 0, FLAT, C(.14, .14, .17)) for dx in (-.45, 0, .45)]
        booth(g, x, -1.2, -s); cush(g, x - .38, 3.25); cush(g, x + .38, 3.25); cush(g, x, 3.95); g.solid((x, 0, -.4), (1.9, .22, 8.4)); g.solid((x, 0, 3.6), (1.4, 1.3, 1.2))
        for z0, z1 in ((.5, 2.4),):                                                     # 岛上护栏
            for zz in np.linspace(z0, z1, 3): g.prism((x + s * .7, .22, zz), 6, .045, .045, .92, FLAT, C(.92, .92, .94), cap=True)
            for yy in (.70, 1.08): g.beam((x + s * .7, yy, z0), (x + s * .7, yy, z1), .06, .06, FLAT, C(.92, .92, .94))
        # 门架立柱：下粗上细 + 法兰 + 黄黑套
        px = s * (hw + 1.5); g.bevel((px, 0, -3.6), (.9, .55, .9), 0, CONCRETE, dim(CON, .85), .06); g.box((px, .55, -3.6), (.34, H + 1.1 - .55, .34), 0, FLAT, C(.62, .65, .70), C(.78, .80, .84)); g.box((px, .55, -3.6), (.56, .06, .56), 0, FLAT, C(.48, .50, .56)); g.box((px, .95, -3.6), (.37, 1.2, .37), 0, HAZARD, C(1, 1, 1)); g.solid((px, 0, -3.6), (.9, H + 1.1, .9))
        g.beam((px, H - .9, -3.6), (px - s * .9, H, -3.6), .14, .14, FLAT, C(.66, .69, .74))
    # 桁架横梁
    xe = hw + 1.5; c = C(.74, .76, .80)
    for y in (H, H + .95):
        for z in (-3.95, -3.25): g.beam((-xe - .2, y, z), (xe + .2, y, z), .12, .12, FLAT, c)
    n = 8; xs = np.linspace(-xe, xe, n + 1)
    for i in range(n):
        a, b = (H, H + .95) if i % 2 else (H + .95, H)
        for z in (-3.95, -3.25): g.beam((xs[i], a, z), (xs[i + 1], b, z), .07, .07, FLAT, dim(c, .88))
        if i % 2 == 0:
            for y in (H, H + .95): g.beam((xs[i], y, -3.95), (xs[i + 1], y, -3.25), .05, .05, FLAT, dim(c, .8))
    # 绿牌（4.8×2.4）+ 边框 + 上方照明臂；左右车道灯箱
    w, h = 4.8, 2.4; o = V(-w / 2, H - .55, -3.06); g.box((0, H - .62, -3.12), (w + .14, h + .14, .08), 0, FLAT, C(.90, .91, .92), C(.95, .96, .96)); atlas.put(g, "gantry_2", o, X, Z, w=w, h=h); g.face(o + V(w + .07, -.07, -.10), -X, w + .14, h + .14, -Z, FLAT, C(.50, .53, .58))
    for x in (-1.5, 0, 1.5): g.beam((x, H + 1.9, -3.1), (x, H + 2.15, -2.4), .04, .04, FLAT, C(.50, .53, .58)); g.box((x, H + 2.08, -2.36), (.62, .10, .20), 0, FLAT, C(.82, .84, .86))
    for s in (-1, 1):
        x = s * 3.75; g.box((x, H - .50, -3.18), (1.25, 1.15, .16), 0, FLAT, C(.13, .14, .17), bottom=True); q = V(x, H + .06, -3.085); c = C(.30, .98, .50, .8); g.slab(q + V(-.09, .05, 0), q + V(.09, .05, 0), q + V(.09, .42, 0), q + V(-.09, .42, 0), FLAT, c, n=Z); g.slab(q + V(0, -.40, 0), q + V(.34, .05, 0), q + V(-.34, .05, 0), q + V(-.34, .05, 0), FLAT, c, n=Z)
    # 栏杆机：红白杆（抬起 70°）+ 机箱
    for s in (-1, 1):
        x = s * (hw + .32); z = 1.0; g.box((x, .22, z), (.36, .98, .42), 0, FLAT, dim(YELP, .8), YELP); g.box((x, 1.20, z), (.42, .06, .48), 0, FLAT, C(.20, .20, .24)); g.face((x - .12, .55, z + .22), X, .24, .34, Z, FLAT, C(.16, .17, .21)); d = V(-s * np.cos(np.radians(72)), np.sin(np.radians(72)), 0); p = V(x, 1.05, z + .28)
        for i in range(6): g.beam(p + d * .52 * i, p + d * .52 * (i + 1), .10, .05, FLAT, C(.95, .95, .95) if i % 2 else C(.86, .20, .17))
    # 路侧：黑黄隔离墩 + 交通锥
    for s in (-1, 1):
        for k in range(3): x, z = s * (hw - .35), 4.8 + k * .95; g.box((x, 0, z), (.36, .03, .36), 0, FLAT, C(.16, .16, .19)); g.prism((x, .03, z), 8, .14, .035, .68, FLAT, C(.90, .32, .12), C(.96, .42, .16)); g.prism((x, .28, z), 8, .112, .085, .16, FLAT, C(.96, .96, .96), cap=False)
    return g


def demo(gy=0.0, h0=9.5):
    """样板：60 米缓弯"""
    t = np.linspace(0, 1, 9); P = np.stack([-34 + 60 * t, 0 * t + gy + h0, -2.5 * np.sin(t * np.pi * .9)], 1); return P


if __name__ == "__main__":
    import sys
    from lab import shoot
    P = demo(); a = np.linspace(0, 1, 13); r = np.stack([-30 + 46 * a, 4.2 * (1 - a) ** 1.0 + .0, np.full(13, 34.0)], 1); r[-1, 1] = 0; r[:, 1] = 4.2 * (1 - (3 * a ** 2 - 2 * a ** 3))
    pr = {"deck": deck(P), "pier": pier(9.5, number=7), "ramp": ramp_wall(r, 9.4, 0.0), "gate": end_gate()}; print({k: tris(v) for k, v in pr.items()}, "deck len", arcs(P)[-1])
    inst = [("deck", 0, 0, 0, 0, 1), ("ramp", 0, 0, 0, 0, 1), ("gate", 60, 0, 0, 0, 1)]
    for s in (8, 33, 55): p, yaw = station(P, s); inst.append(("pier", p[0], 0, p[2], yaw, 1))
    cams = [("under", (-3, 1.6, 8.5), (-12, 8.2, -3), 58), ("below", (-14, 1.6, -.4), (6, 7.8, -1.2), 60), ("side", (2, 1.7, 25), (-6, 6.5, 0), 50), ("top", (-30, 11.3, 1.6), (10, 9.8, -2), 60), ("ramp", (-22, 1.7, 49), (-4, 1.6, 36), 52), ("rampt", (20, 2.0, 33), (-10, 2.0, 34), 50), ("gate", (55.5, 1.7, 15), (60.3, 3.4, -2), 52), ("pier", (9, 1.6, 8), (4.5, 4.6, -1), 55)]
    want = [v for v in sys.argv[1:] if v != "gl"]
    if "none" not in want: shoot("konb_via", pr, inst, [c for c in cams if not want or c[0] in want], gl="gl" in sys.argv)
