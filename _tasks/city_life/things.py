"""CL-01 · 街上 / 海边的小件（原创造型，原点在脚下、正面朝 +z；挂墙的原点在墙面上、+z 朝外）。牌面取 cl_tags（层号 101）。车在 wheels.py。"""
import sys, os, json
H_ = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, H_ + "/../city_coast")
import numpy as np
from geo import *
from scene import WHITE, DARK, GREY, STEEL, YEL, WOODC
R = json.load(open(H_ + "/tags.json")); X, Z = V(1, 0, 0), V(0, 0, 1); Y = V(0, 1, 0); MET = C(.80, .83, .88); INK = C(.20, .22, .28); RED = C(.86, .22, .22); W2 = C(.97, .97, .98)
pi = np.pi


def tag(g, o, u, w, h, n, nm, c=C(1, 1, 1), hh=1.0):
    x, y, w2, h2 = R[nm]; h2 *= hh; e = .0012; o, u = np.asarray(o, float), np.asarray(u, float); up = V(0, h, 0); g.quads(o, o + u * w, o + u * w + up, o + up, n, 101, (x + e, y + h2 - e), (x + w2 - e, y + h2 - e), (x + w2 - e, y + e), (x + e, y + e), c)
def two(g, o, w, h, nm, t=.04, c=C(1, 1, 1), hh=1.0):
    """正反两面都有图的板：o = 左下角，朝 ±z"""
    o = np.asarray(o, float); tag(g, o + Z * t, X, w, h, Z, nm, c, hh); tag(g, o + X * w - Z * t, -X, w, h, -Z, nm, c, hh)
def disc(g, c, r, n, col, k=14):
    """立着的圆片，朝 n（水平）"""
    c, n = np.asarray(c, float), np.asarray(n, float); u = np.cross(Y, n); a = np.arange(k + 1) * 2 * pi / k; p = c + np.outer(np.cos(a) * r, u) + np.outer(np.sin(a) * r, Y)
    for i in range(0, k, 2): g.slab(c, p[i], p[i + 1], p[(i + 2) % k], FLAT, col, n=n)
def rtag(g, c, r, n, nm):
    x, y, w2, h2 = R[nm]; h2 *= 128 / 144; c, n = np.asarray(c, float), np.asarray(n, float); u = np.cross(Y, n); a = np.arange(13) * pi / 6; q = lambda i: (x + w2 * (.5 + .47 * np.cos(a[i])), y + h2 * (.5 - .47 * np.sin(a[i]))); p = c + np.outer(np.cos(a) * r, u) + np.outer(np.sin(a) * r, Y); m = (x + w2 / 2, y + h2 / 2)
    for i in range(0, 12, 2): g.quads(c, p[i], p[i + 1], p[(i + 2) % 12], n, 101, m, q(i), q(i + 1), q((i + 2) % 12), C(1, 1, 1))
def fan(g, c, r, z, col, bar):
    """空调外机的风扇口"""
    disc(g, c, r, Z, col, 12); c = np.asarray(c, float) + Z * .012
    for a in (0, 1.05, 2.1): d = V(np.cos(a), np.sin(a), 0) * r * .92; g.beam(c - d, c + d, .02, .02, FLAT, bar)
def wheel(g, c, r, w, rim=MET, k=12, spoke=False):
    """轮子：轴沿 x"""
    c = np.asarray(c, float); a = np.arange(k + 1) * 2 * pi / k; ri = np.stack([0 * a, np.cos(a), np.sin(a)], 1); e = X * w / 2; b = .82 if spoke else .62
    for i in range(k):
        g.slab(c + ri[i] * r - e, c + ri[i + 1] * r - e, c + ri[i + 1] * r + e, c + ri[i] * r + e, FLAT, DARK, n=ri[i] + ri[i + 1])
        for s in (1, -1): g.slab(c + ri[i] * r * b + e * s, c + ri[i + 1] * r * b + e * s, c + ri[i + 1] * r + e * s, c + ri[i] * r + e * s, FLAT, DARK, n=X * s)
    if spoke:
        for i in range(0, k // 2, 2): g.beam(c - ri[i] * r * .85, c + ri[i] * r * .85, .02, .02, FLAT, MET)
    else:
        for s in (1, -1): disc(g, c + X * (w / 2 + .01) * s, r * .64, X * s, rim, k); disc(g, c + X * (w / 2 + .02) * s, r * .20, X * s, dim(rim, .7), 6)


def bike(g, o, yaw, c):
    b = G(); [wheel(b, (0, .33, z), .33, .05, k=10, spoke=True) for z in (-.52, .52)]; T = lambda a, d, w=.045: b.beam(V(*a), V(*d), w, w, FLAT, c)
    T((0, .33, -.52), (0, .42, -.02)); T((0, .42, -.02), (0, .78, .40)); T((0, .42, -.02), (0, .80, -.20)); T((0, .33, .52), (0, .98, .36)); T((0, .33, -.52), (0, .74, -.18))
    b.box((0, .80, -.24), (.14, .07, .26), 0, FLAT, INK); b.beam(V(-.26, 1.0, .30), V(.26, 1.0, .30), .04, .04, FLAT, INK); b.box((0, .76, .58), (.34, .24, .26), 0, FLAT, C(.62, .52, .42), C(.78, .68, .56)); b.box((0, .70, -.56), (.16, .03, .36), 0, FLAT, MET); g.add(b, o, yaw)


def scooter(c):
    T = -2
    g = G(); [wheel(g, (0, .26, z), .26, .12, k=10) for z in (-.56, .60)]; g.box((0, .30, -.02), (.30, .10, .62), 0, T, dim(c, .8))
    g.slab(V(-.17, .36, .30), V(.17, .36, .30), V(.15, .98, .44), V(-.15, .98, .44), T, c, n=V(0, .2, -1)); g.slab(V(-.17, .36, .36), V(.17, .36, .36), V(.15, .98, .50), V(-.15, .98, .50), T, c, n=V(0, 0, 1))
    g.box((0, .34, -.52), (.36, .40, .62), 0, T, dim(c, .86), c); g.box((0, .74, -.50), (.30, .09, .62), 0, FLAT, INK); g.beam(V(-.30, 1.02, .40), V(.30, 1.02, .40), .05, .05, FLAT, INK); g.blob((0, .98, .50), (.13, .13, .09), C(1, .98, .86, .4), C(1, 1, .94, .4), 8, 5)
    [g.box((s * .30, 1.10, .36), (.13, .10, .03), 0, FLAT, MET) for s in (1, -1)]; g.beam(V(0, .30, .60), V(0, 1.0, .42), .07, .07, FLAT, MET); g.box((0, .56, -.84), (.16, .10, .06), 0, FLAT, C(.95, .20, .18, .4)); return g


def street():
    o = {}; g = G()      # 人行道护栏 2.4 米一节
    for x in (-1.12, 1.12): g.prism((x, 0, 0), 6, .045, .045, .86, FLAT, MET, W2)
    for y in (.42, .62, .82): g.beam(V(-1.12, y, 0), V(1.12, y, 0), .05, .05, FLAT, W2)
    g.box((0, .46, 0), (.50, .34, .03), 0, FLAT, C(.36, .70, .86)); g.box((0, .56, 0), (.36, .12, .045), 0, FLAT, WHITE); o["rail"] = g
    g = G(); g.prism((0, 0, 0), 8, .10, .08, .80, FLAT, C(.34, .40, .50), C(.46, .52, .62)); g.prism((0, .62, 0), 8, .092, .090, .08, FLAT, YEL, cap=False); g.blob((0, .82, 0), (.10, .09, .10), C(.46, .52, .62), C(.60, .66, .76), 8, 4); o["boll"] = g
    g = G(); [bike(g, (-.75 + i * .52, 0, .05 * (i % 2)), .10 * (i - 1.5), c) for i, c in enumerate((C(.92, .36, .38), C(.36, .70, .74), C(.98, .78, .34), C(.94, .94, .96)))]
    [g.beam(V(-1.1, .05 + y, -.5), V(1.15, .05 + y, -.5), .04, .04, FLAT, MET) for y in (0, .45)]; [g.beam(V(x, 0, -.5), V(x, .5, -.5), .04, .04, FLAT, MET) for x in (-1.1, 1.15)]; o["bikes"] = g
    g = G(); bike(g, (0, 0, 0), 0, C(.46, .72, .52)); o["bike"] = g
    o["moto"] = scooter(C(1, 1, 1))
    g = G(); g.box((0, 0, 0), (1.05, .10, .46), 0, FLAT, GREY); g.box((0, .10, 0), (1.0, 1.18, .42), 0, FLAT, C(.70, .78, .74), C(.80, .87, .83)); g.box((0, 1.28, 0), (1.08, .07, .50), 0, FLAT, C(.62, .70, .68)); tag(g, (-.42, .34, .215), X, .40, .55, Z, "p2"); tag(g, (.04, .34, .215), X, .40, .55, Z, "p1"); o["ubox"] = g      # 路边配电箱，贴着海报
    g = G(); r = RED; g.prism((0, 0, 0), 12, .25, .25, .16, FLAT, dim(r, .6)); g.prism((0, .16, 0), 12, .21, .21, 1.02, FLAT, dim(r, .86), r, False); g.prism((0, 1.18, 0), 12, .26, .26, .07, FLAT, r); g.prism((0, 1.25, 0), 12, .24, .06, .14, FLAT, r, dim(r, 1.1)); g.box((0, .98, .205), (.26, .045, .03), 0, FLAT, DARK)
    g.face(V(-.09, .62, .222), X, .18, .22, Z, FLAT, WHITE); [g.face(V(-.06, y, .228), X, .12, .025, Z, FLAT, r) for y in (.72, .77)]; g.face(V(-.0125, .66, .228), X, .025, .1, Z, FLAT, r); o["post"] = g      # 圆筒邮筒
    g = G()
    for i, c in enumerate((C(.40, .66, .86), C(.98, .78, .34), C(.52, .78, .50))): x = -.56 + i * .56; g.box((x, 0, 0), (.50, .92, .46), 0, FLAT, dim(c, .84), c); g.box((x, .92, 0), (.53, .08, .49), 0, FLAT, WHITE); g.prism((x, 1.0, 0), 10, .13, .13, .006, FLAT, DARK); g.face(V(x - .12, .50, .235), X, .24, .18, Z, FLAT, WHITE)
    o["bins"] = g
    g = G(); [g.prism((x, 0, -.55), 6, .05, .05, 2.55, FLAT, MET, cap=False) for x in (-1.7, 1.7)]; g.box((0, 2.55, 0), (4.0, .10, 1.7), 0, FLAT, C(.30, .60, .56), C(.36, .68, .62), bottom=True); g.face(V(-1.65, .35, -.56), X, 2.2, 2.0, Z, FLAT, C(.78, .92, .96), C(.90, .98, 1)); g.face(V(1.65, .35, -.57), -X, 3.3, 2.0, -Z, FLAT, C(.74, .88, .93)); tag(g, (.65, .45, -.55), X, 1.0, 1.4, Z, "p4", C(1, 1, 1, .25))
    g.box((-.4, .44, -.30), (2.0, .07, .40), 0, WOOD, WOODC); [g.box((x, 0, -.30), (.07, .44, .34), 0, FLAT, GREY) for x in (-1.2, .4)]; g.prism((2.35, 0, .35), 8, .05, .05, 2.7, FLAT, MET, cap=False); g.prism((2.35, 0, .35), 10, .22, .22, .12, FLAT, GREY); two(g, (2.05, 1.75, .35), .60, .68, "bus"); o["bus"] = g      # 公交站
    g = G(); g.prism((0, 0, 0), 8, .07, .06, 3.2, FLAT, RED, dim(RED, 1.1), cap=False); disc(g, (0, 2.85, -.01), .31, -Z, GREY); rtag(g, (0, 2.85, .02), .31, Z, "hyd"); g.box((.0, 1.5, .05), (.26, .5, .03), 0, FLAT, WHITE); o["hyd"] = g
    for nm, t, sq in (("snop", "nop", 0), ("sped", "ped", 1)):
        g = G(); g.prism((0, 0, 0), 6, .045, .045, 3.0, FLAT, MET, W2, False); h = .79 if t == "park" else .70
        if sq: g.box((0, 2.35, .02), (.70, h, .03), 0, FLAT, GREY, sides=14); tag(g, (-.35, 2.35, .045), X, .70, h, Z, t, hh=1 if t == "park" else 128 / 144)
        else: rtag(g, (0, 2.65, .05), .34, Z, t); disc(g, (0, 2.65, .03), .34, -Z, GREY)
        o[nm] = g
    g = G(); c = C(1, .46, .22); g.box((0, 0, 0), (.42, .05, .42), 0, FLAT, INK); g.prism((0, .05, 0), 10, .16, .035, .66, FLAT, c, dim(c, 1.08)); g.prism((0, .28, 0), 10, .128, .098, .14, FLAT, WHITE, cap=False); o["cone"] = g
    g = G(); [g.beam(V(x, 0, s * .28), V(x, .98, 0), .05, .05, FLAT, YEL) for x in (-.7, .7) for s in (1, -1)]; [g.box((0, y, .03), (1.6, .18, .04), 0, HAZARD, WHITE) for y in (.72, .40)]; g.blob((.6, 1.05, 0), (.08, .09, .08), C(1, .50, .20, .6), C(1, .70, .30, .6), 8, 4); o["barr"] = g      # 施工围挡
    g = G(); g.box((0, 0, 0), (2.2, .48, .62), 0, BRICK, C(.96, .80, .68), C(1, .88, .76)); g.box((0, .44, 0), (2.08, .06, .50), 0, FLAT, C(.46, .36, .30)); rg = np.random.default_rng(3)
    for i in range(9):
        x = -.9 + i * .225; z = (i % 2 - .5) * .20; g.blob((x, .62, z), (.19, .20, .19), C(.26, .56, .34), C(.50, .78, .40), 6, 4); cc = [C(.98, .50, .62), C(1, .84, .42), C(.66, .54, .96), C(1, .97, .94)][i % 4]
        for _ in range(3): g.blob((x + rg.uniform(-.13, .13), .78 + rg.uniform(-.04, .06), z + rg.uniform(-.12, .12)), .065, dim(cc, .9), cc, 5, 3)
    o["fbox"] = g      # 花箱
    g = G(); g.prism((0, 0, 0), 8, .16, .12, 6.4, FLAT, C(.62, .66, .72), MET); [g.beam(V(0, y, 0), V(0, y, 3.2), .12, .12, FLAT, MET) for y in (6.1, 5.3)]
    for k in range(1): q = G(); q.box((0, 4.75, 0), (3.2, 1.5, .08), 0, FLAT, GREY, sides=14); tag(q, (-1.6, 4.75, .05), X, 3.2, 1.40, Z, "d%d" % k, C(1, 1, 1, .12)); h = G(); h.add(g); h.add(q, (-.10, 0, 2.6), -pi / 2); o["sdir"] = h      # 悬臂蓝路牌：杆在原点，臂朝 +z（路中间），牌面朝 -x（迎着车）
    return o


def shopside():
    o = {}
    for i in range(1):      # 立牌 / 竖旗 / 挂牌：别的图案靠每份的贴图偏移
        g = G(); w = .58; h = .94; x, y, w2, h2 = R["a%d" % i]; e = .001
        for s in (1, -1): q = G(); q.slab(V(-w / 2, 0, .22), V(w / 2, 0, .22), V(w / 2, h, .04), V(-w / 2, h, .04), FLAT, WOODC, n=V(0, .2, 1)); q.quads(V(-w / 2, .06, .225), V(w / 2, .06, .225), V(w / 2, h, .055), V(-w / 2, h, .055), V(0, .18, .98), 101, (x + e, y + h2 - e), (x + w2 - e, y + h2 - e), (x + w2 - e, y + e), (x + e, y + e), C(1, 1, 1)); g.add(q, (0, 0, 0), 0 if s > 0 else pi)
        o["ab"] = g
        g = G(); g.prism((0, 0, 0), 8, .17, .15, .10, FLAT, WHITE); g.prism((0, .1, 0), 6, .022, .018, 2.5, FLAT, MET, cap=False); g.beam(V(0, 2.5, 0), V(.62, 2.5, 0), .025, .025, FLAT, MET); two(g, (.03, .72, 0), .58, 1.74, "v%d" % i, .012); o["nb"] = g      # 竖旗
        g = G(); q = G(); q.box((0, 0, 0), (1.06, 3.18, .22), 0, FLAT, C(.28, .29, .35), sides=12, bottom=True); two(q, (-.53, 0, 0), 1.06, 3.18, "v%d" % i, .112, C(1, 1, 1, .34)); g.add(q, (0, -1.59, .80), pi / 2); [g.beam(V(0, y, 0), V(0, y, .30), .07, .07, FLAT, INK) for y in (-1.1, 1.1)]; o["bl"] = g      # 挂墙竖招牌（牌面朝 ±x）
    g = G()
    for x, c in ((-.40, C(.98, .42, .30)), (.40, C(1, .74, .26))): g.box((x, 0, 0), (.74, .30, .50), 0, WOOD, C(.82, .64, .46), C(.92, .74, .54)); g.box((x, .30, 0), (.66, .02, .42), 0, FLAT, C(.50, .36, .28)); [g.blob((x - .22 + .22 * (k % 3), .36, -.10 + .20 * (k // 3)), .105, dim(c, .84), c, 7, 4) for k in range(6)]
    g.box((0, .0, -.5), (1.6, .62, .46), 0, WOOD, C(.76, .58, .42), C(.86, .68, .50)); [g.blob((-.62 + .25 * k, .70, -.5), (.13, .12, .16), dim(c, .84), c, 7, 4) for k, c in enumerate((C(.52, .78, .36), C(.60, .84, .40), C(.64, .44, .78), C(.68, .46, .80), C(.98, .60, .64), C(1, .66, .70)))]; o["fruit"] = g      # 水果摊
    g = G(); g.box((0, 0, 0), (1.5, .08, .8), 0, WOOD, WOODC); rg = np.random.default_rng(8)
    for k in range(10):
        x, z = -.6 + (k % 5) * .30, -.18 + (k // 5) * .36; y = .08 + (.26 if k < 5 else 0); cc = [C(.98, .46, .60), C(1, .82, .36), C(.60, .52, .96), C(1, .96, .94), C(.98, .62, .36)][k % 5]
        if k < 5: g.box((x, .08, z), (.28, .26, .30), 0, FLAT, C(.86, .88, .90))
        g.prism((x, y, z), 8, .09, .12, .22, FLAT, C(.70, .80, .86), C(.84, .92, .96)); g.blob((x, y + .34, z), (.14, .13, .14), C(.30, .60, .36), C(.52, .80, .42), 6, 4); [g.blob((x + rg.uniform(-.10, .10), y + .44 + rg.uniform(-.04, .05), z + rg.uniform(-.10, .10)), .055, dim(cc, .9), cc, 5, 3) for _ in range(4)]
    o["florist"] = g
    g = G(); g.prism((0, 0, 0), 8, .20, .18, .04, FLAT, INK); g.prism((0, .04, 0), 6, .035, .035, .68, FLAT, INK, cap=False); g.prism((0, .72, 0), 14, .40, .40, .04, FLAT, C(.98, .96, .93)); g.prism((.12, .76, .05), 8, .05, .06, .10, FLAT, WHITE); g.prism((-.12, .76, -.06), 8, .05, .06, .10, FLAT, C(.98, .70, .64)); g.prism((0, .7, 0), 6, .025, .025, 1.75, FLAT, WHITE, cap=False)
    for s, yw in ((-.74, pi / 2), (.74, -pi / 2)):
        q = G(); c = C(.96, .82, .56); q.box((0, .42, 0), (.40, .05, .40), 0, FLAT, c); q.box((0, .62, -.19), (.40, .28, .04), 0, FLAT, c); [q.box((a, 0, b), (.04, .42, .04), 0, FLAT, INK) for a in (-.17, .17) for b in (-.17, .17)]; [q.box((a, .42, -.19), (.04, .48, .04), 0, FLAT, INK) for a in (-.17, .17)]; g.add(q, (s, 0, 0), yw)
    for i in range(8):
        a = i * pi / 4; b = a + pi / 4; c = C(.32, .66, .62) if i % 2 else C(1, .98, .92); A = V(1.15 * np.cos(a), 2.12, 1.15 * np.sin(a)); B = V(1.15 * np.cos(b), 2.12, 1.15 * np.sin(b)); T = V(0, 2.55, 0); d = Y * .02
        g.slab(T, A, B, T, FLAT, c, n=Y); g.slab(T - d, A - d, B - d, T - d, FLAT, dim(c, .80), n=-Y); g.slab(A, B, B - Y * .12, A - Y * .12, FLAT, c, n=(A + B) * V(1, 0, 1))
    o["cafe"] = g
    g = G(); c = [C(.96, .40, .52), C(.40, .72, .88), C(1, .80, .36), C(.56, .78, .52)]
    for i in range(4):
        x = -.66 + i * .44; g.box((x, 0, 0), (.40, .62, .40), 0, FLAT, dim(c[i], .86), c[i]); g.box((x, .62, 0), (.40, .52, .40), 0, FLAT, C(.90, .96, 1), WHITE); g.face(V(x - .15, .68, .205), X, .30, .38, Z, FLAT, C(.62, .82, .92), C(.86, .96, 1))
        [g.blob((x - .09 + .09 * (k % 3), .74 + .08 * (k // 3), .20), .042, dim(c[(i + k) % 4], .9), c[(i + k) % 4], 5, 3) for k in range(6)]; disc(g, (x, .42, .21), .08, Z, WHITE, 8); g.box((x, 1.14, 0), (.42, .06, .42), 0, FLAT, WHITE)
    o["gacha"] = g      # 扭蛋机一排
    g = G(); k = C(.90, .92, .94); g.box((0, 0, 0), (1.2, .12, .34), 0, FLAT, MET); g.box((0, .12, 0), (1.1, .66, .32), 0, FLAT, k, WHITE); fan(g, (-.18, .45, .17), .25, 0, C(.46, .52, .58), WHITE); o["acf"] = g      # 地上的空调外机
    g = G(); g.box((0, -.30, .28), (.92, .60, .34), 0, FLAT, k, C(.98, .98, .98), bottom=True); fan(g, (-.14, 0, .455), .22, 0, C(.48, .54, .60), k); [g.beam(V(x, -.33, 0), V(x, -.33, .46), .04, .04, FLAT, GREY) for x in (-.34, .34)]; g.beam(V(.44, -.1, .1), V(.62, -.1, .04), .06, .06, FLAT, C(.94, .92, .88)); g.beam(V(.62, -.1, .04), V(.62, -1.6, .04), .07, .05, FLAT, C(.94, .92, .88)); o["acw"] = g      # 挂墙空调
    for c1, c2 in ((C(1, 1, 1), WHITE),):      # 条纹雨篷 3.2 米（深色条 = 染色）
        g = G()
        for k in range(8):
            a, b = -1.6 + k * .4, -1.2 + k * .4; c = c1 if k % 2 == 0 else c2; d = Y * .03; T = -2 if k % 2 == 0 else FLAT
            g.slab(V(a, 0, .02), V(b, 0, .02), V(b, -.42, 1.05), V(a, -.42, 1.05), T, c, n=V(0, 1, .4)); g.slab(V(a, 0, .02) - d, V(b, 0, .02) - d, V(b, -.42, 1.05) - d, V(a, -.42, 1.05) - d, T, dim(c, .78), n=V(0, -1, -.4))
            for z, n, q in ((1.05, Z, c), (1.045, -Z, dim(c, .8))): g.slab(V(a, -.42, z), V(b, -.42, z), V(b - .04, -.60, z), V(a + .04, -.60, z), T, q, n=n)
        [g.slab(V(s * 1.6, 0, .02), V(s * 1.6, -.42, 1.05), V(s * 1.6, -.42, .02), V(s * 1.6, -.42, .02), -2, c1, n=V(s, 0, 0)) for s in (1, -1)]; o["awn"] = g
    n = 13; p = [V(-6.5 + 13 * i / n, -1.1 * (1 - ((i / n) * 2 - 1) ** 2), 0) for i in range(n + 1)]; g = G()
    for i in range(n): g.beam(p[i], p[i + 1], .025, .025, FLAT, INK); m = (p[i] + p[i + 1]) / 2; c = [C(.98, .44, .48), C(1, .82, .36), C(.44, .78, .86), C(.62, .84, .52), C(.98, .66, .82)][i % 5]; [g.slab(m - X * .30, m + X * .30, m - Y * .62, m - Y * .62, FLAT, c, n=Z * s) for s in (1, -1)]
    o["bunt"] = g      # 跨街的三角彩旗 13 米
    g = G(); p = [V(-6.5 + 13 * i / 10, -.9 * (1 - ((i / 10) * 2 - 1) ** 2), 0) for i in range(11)]; [g.beam(p[i], p[i + 1], .025, .025, FLAT, INK) for i in range(10)]
    for i in range(1, 10): c = C(1, .50, .34, .55) if i % 2 else C(1, .90, .70, .60); g.prism(p[i] - Y * .20, 8, .12, .12, .05, FLAT, INK); g.blob(p[i] - Y * .46, (.24, .28, .24), dim(c, .92), c, 9, 6); g.prism(p[i] - Y * .78, 8, .12, .12, .05, FLAT, INK)
    o["lstr"] = g      # 跨街灯笼串
    g = G(); [g.beam(V(x, .0, -.2), V(x, 1.5, -.2), .05, .05, FLAT, MET) for x in (-.8, .8)]; g.beam(V(-.9, 1.5, -.2), V(.9, 1.5, -.2), .04, .04, FLAT, MET)
    for i, c in enumerate((C(.94, .48, .50), C(.98, .84, .52), C(.50, .72, .86), C(.60, .78, .58), C(.80, .66, .92), C(.98, .97, .94))): x = -.70 + i * .28; g.box((x, .62, -.2), (.10, .82, .34), 0, FLAT, dim(c, .84), c, bottom=True); g.beam(V(x, 1.44, -.2), V(x, 1.5, -.2), .02, .02, FLAT, INK)
    o["rack"] = g      # 衣架
    return o


def coast():
    o = {}
    for a, b, c in ((C(1, 1, 1), W2, C(.40, .72, .90)),):      # 毛巾 + 泳圈 + 包
        g = G(); [g.box((0, 0, -.9 + k * .30), (.90, .03, .30), 0, -2 if k % 2 else FLAT, a if k % 2 else b) for k in range(7)]; n = 12; q = lambda A, B: V(np.cos(A) * (.34 + .12 * np.cos(B)) + .95, .12 + .12 * np.sin(B), np.sin(A) * (.34 + .12 * np.cos(B)) + .3)
        for k in range(n):
            a0, a1 = k * 2 * pi / n, (k + 1) * 2 * pi / n; m = (a0 + a1) / 2
            for j in range(6): b0, b1 = j * pi / 3, (j + 1) * pi / 3; e = (b0 + b1) / 2; g.slab(q(a0, b0), q(a1, b0), q(a1, b1), q(a0, b1), -2 if k % 4 < 2 else FLAT, W2, n=V(np.cos(m) * np.cos(e), np.sin(e), np.sin(m) * np.cos(e)))
        g.box((-.75, 0, -.5), (.36, .30, .22), .4, FLAT, dim(c, .85), c); o["towel"] = g
    g = G(); pal = [C(.98, .42, .42), W2, C(1, .82, .36), W2, C(.40, .72, .90), W2]; q = lambda A, B: V(np.sin(B) * np.cos(A), np.cos(B), np.sin(B) * np.sin(A))
    for k in range(12):
        for j in range(6): a0, a1, b0, b1 = k * pi / 6, (k + 1) * pi / 6, j * pi / 6, (j + 1) * pi / 6; v = [q(a0, b0), q(a1, b0), q(a1, b1), q(a0, b1)]; g.raw([(V(0, .30, 0) + x * .30)[None] for x in v], [x[None] for x in v], [pal[k // 2][None]] * 4)
    o["ball"] = g
    for i, (a, b) in enumerate(((C(.40, .76, .86), W2), (C(.98, .58, .50), C(1, .92, .70)))):      # 插在沙里的冲浪板两块
        g = G()
        for s, x in ((0, -.36), (1, .36)):
            c1, c2 = (a, b) if s == 0 else (b, a); ph = np.linspace(0, 1, 9); w = .27 * np.sin(pi * np.clip(ph * .92 + .06, 0, 1)) ** .6; y = ph * 2.1 - .15
            for k in range(8):
                for z, nn in ((.035, Z), (-.035, -Z)): [g.slab(V(x - w[k] * f, y[k], z * e), V(x + w[k] * f, y[k], z * e), V(x + w[k + 1] * f, y[k + 1], z * e), V(x - w[k + 1] * f, y[k + 1], z * e), FLAT, c, n=nn) for f, e, c in ((1, 1, c2 if k in (2, 5) else c1), (.16, 1.1, WHITE))]
        o["surf%d" % i] = g
    g = G(); w = C(.98, .97, .95); [g.beam(V(sx * 1.0, 0, sz * .8), V(sx * .62, 2.1, sz * .5), .11, .11, WOOD, w) for sx in (1, -1) for sz in (1, -1)]; g.box((0, 2.1, 0), (1.5, .10, 1.2), 0, WOOD, w); g.box((0, 2.2, -.05), (.8, .42, .6), 0, FLAT, RED, dim(RED, 1.1)); g.box((0, 2.62, -.38), (.8, .6, .07), 0, FLAT, RED); [g.beam(V(x, 2.2, -.5), V(x, 3.7, -.5), .06, .06, FLAT, w) for x in (-.7, .7)]
    [g.slab(V(-.95 + .19 * k, 3.6, .7), V(-.76 + .19 * k, 3.6, .7), V(-.76 + .19 * k, 3.8, -.7), V(-.95 + .19 * k, 3.8, -.7), FLAT, RED if k % 2 else WHITE, n=Y) for k in range(10)]; g.slab(V(-.95, 3.58, .7), V(.95, 3.58, .7), V(.95, 3.78, -.7), V(-.95, 3.78, -.7), FLAT, C(.8, .8, .84), n=-Y); [g.beam(V(-.5, y, .88 - y * .12), V(.5, y, .88 - y * .12), .07, .07, WOOD, w) for y in (.45, .9, 1.35, 1.8)]; o["guard"] = g      # 救生员高椅
    g = G(); s_ = C(.94, .84, .62); s2 = C(1, .92, .74); g.box((0, 0, 0), (1.0, .26, 1.0), 0, FLAT, s_, s2)
    for x, z in ((-.45, -.45), (.45, -.45), (-.45, .45), (.45, .45)): g.prism((x, 0, z), 8, .20, .17, .55, FLAT, s_, s2); g.prism((x, .55, z), 8, .19, .02, .28, FLAT, s_, s2)
    g.prism((0, .26, 0), 8, .26, .22, .55, FLAT, s_, s2); g.prism((0, .81, 0), 8, .24, .02, .34, FLAT, s_, s2); g.beam(V(0, 1.1, 0), V(0, 1.5, 0), .02, .02, FLAT, INK); [g.slab(V(0, 1.5, 0), V(.28, 1.42, 0), V(0, 1.32, 0), V(0, 1.32, 0), FLAT, RED, n=n) for n in (Z, -Z)]; c = C(.40, .72, .90); g.prism((.95, 0, .3), 10, .13, .17, .28, FLAT, dim(c, .85), c); g.beam(V(.7, .02, .75), V(1.05, .35, .85), .04, .04, FLAT, YEL); o["castle"] = g
    g = G(); bl = C(.36, .66, .90); [g.prism((x, -.2, 0), 6, .06, .06, 2.7, FLAT, WHITE, cap=False) for x in (-4.6, 4.6)]; [g.beam(V(-4.6, y, 0), V(4.6, y, 0), w, w, FLAT, W2) for y, w in ((1.45, .05), (2.4, .05), (1.65, .018), (1.85, .018), (2.05, .018), (2.25, .018))]; [g.beam(V(x, 1.45, 0), V(x, 2.4, 0), .02, .02, FLAT, W2) for x in np.arange(-4.2, 4.6, .42)]; [g.box((0, -.02, z), (9, .05, .07), 0, FLAT, bl) for z in (-7, 7)]; [g.box((x, -.02, 0), (.07, .05, 14), 0, FLAT, bl) for x in (-4.5, 4.5)]; o["vnet"] = g      # 沙滩排球场
    g = G(); c = C(.98, .78, .50); g.box((0, .48, 0), (2.2, 1.75, 4.2), 0, FLAT, dim(c, .92), c); g.box((0, 2.23, 0), (2.3, .12, 4.3), 0, FLAT, WHITE); g.box((0, .48, 2.55), (2.0, 1.1, .95), 0, FLAT, WHITE); g.slab(V(-.95, 1.58, 3.0), V(.95, 1.58, 3.0), V(.95, 2.2, 2.12), V(-.95, 2.2, 2.12), FLAT, C(.52, .70, .82), n=V(0, .6, 1)); [wheel(g, (x, .38, z), .38, .22) for x in (-.98, .98) for z in (-1.3, 2.3)]
    g.face(V(1.115, 1.1, 1.3), -Z, 2.6, 1.0, X, FLAT, C(.36, .28, .26)); g.box((1.35, 1.02, 0), (.5, .07, 2.6), 0, WOOD, WOODC)
    for k in range(8): q = RED if k % 2 else WHITE; z0, z1 = 1.4 - k * .35, 1.05 - k * .35; [g.slab(V(1.12, 2.28 - d, z0), V(1.12, 2.28 - d, z1), V(2.2, 1.98 - d, z1), V(2.2, 1.98 - d, z0), FLAT, cc, n=n) for d, cc, n in ((0, q, Y), (.02, dim(q, .8), -Y))]
    tag(g, (1.12, .56, 1.95), -Z, .30, .42, X, "menu"); tag(g, (-1.115, .75, -1.2), Z, 2.4, 1.2, -X, "a3", hh=.45); g.prism((0, 2.35, -.8), 8, .05, .22, .55, FLAT, C(.94, .76, .48)); g.blob((0, 3.02, -.8), (.30, .26, .30), C(1, .74, .80), C(1, .90, .92), 8, 5); o["truck"] = g      # 冰淇淋餐车
    g = G(); [g.prism((x, -.2, 0), 6, .04, .04, 2.1, FLAT, MET, cap=False) for x in (-1.6, 1.6)]; g.beam(V(-1.7, 1.85, 0), V(1.7, 1.85, 0), .035, .035, FLAT, W2)
    for i, (c, w_, h_) in enumerate(((C(1, .97, .94), .56, .8), (C(.50, .74, .90), .42, .62), (C(.98, .66, .62), .42, .62), (C(1, .84, .48), .70, .95), (C(.70, .84, .62), .36, .5))): x = -1.2 + i * .62; [g.slab(V(x - w_ / 2, 1.84, s * .012), V(x + w_ / 2, 1.84, s * .012), V(x + w_ / 2, 1.84 - h_, s * .012), V(x - w_ / 2, 1.84 - h_, s * .012), FLAT, c, dim(c, .95), n=Z * s) for s in (1, -1)]
    o["wash"] = g      # 晾衣竿
    g = G(); ye = C(1, .80, .40); [g.box((x, y, z), (.62, .36, .44), yw, FLAT, dim(k, .84), k) for x, y, z, yw, k in ((0, 0, 0, 0, C(.40, .64, .82)), (.04, .36, 0, .1, ye), (.72, 0, .05, .2, ye))]; g.blob((-.65, .12, .1), (.40, .16, .34), C(.30, .52, .50), C(.46, .70, .64), 8, 4, .2); [g.blob((-.9 + i * .22, .20, .35), .09, C(.96, .50, .30), C(1, .66, .40), 6, 4) for i in range(4)]; o["fish"] = g      # 渔港杂物
    g = G(); g.blob((0, 0, 0), (.42, .42, .42), C(.96, .44, .30), C(1, .60, .40), 10, 6); g.prism((0, .36, 0), 6, .04, .03, .5, FLAT, WHITE); g.blob((0, .9, 0), .07, C(1, .4, .3, .8), C(1, .6, .5, .8), 6, 4); o["buoy"] = g
    return o


def decals():
    """贴地的小东西：井盖、转向箭头、樱花瓣、落叶（都是几片平的几何）"""
    o = {}; F = lambda g, p, c, y=.012: g.slab(*[V(a, y, b) for a, b in p], FLAT, c, n=Y); g = G(); n = 16; a = np.arange(n + 1) * 2 * pi / n; cs, sn = np.cos(a), np.sin(a)
    for r0, r1, c in ((.36, .42, C(.42, .44, .50)), (.30, .36, C(.60, .62, .68)), (.16, .30, C(.50, .53, .60)), (0, .16, C(.64, .67, .73))): [F(g, [(r0 * cs[i], r0 * sn[i]), (r1 * cs[i], r1 * sn[i]), (r1 * cs[i + 1], r1 * sn[i + 1]), (r0 * cs[i + 1], r0 * sn[i + 1])], c) for i in range(n)]
    for b in np.arange(8) * pi / 4: u = np.array([np.cos(b), np.sin(b)]); v = np.array([-u[1], u[0]]); F(g, [u * .18 + v * .02, u * .28 + v * .035, u * .28 - v * .035, u * .18 - v * .02], C(.74, .77, .82), .014)
    o["hole"] = g; w = C(.95, .95, .94); g = G(); F(g, [(-.09, -2), (.09, -2), (.09, 1), (-.09, 1)], w); F(g, [(-.42, .9), (.42, .9), (0, 2.4), (0, 2.4)], w); o["arr0"] = g      # 直行（朝 +z）
    for nm, s in (("arrl", 1), ("arrr", -1)): g = G(); F(g, [(-.09, -2), (.09, -2), (.09, .9), (-.09, .9)], w); F(g, [(-.09 * s, .72), (-.09 * s, .9), (.75 * s, 1.3), (.75 * s, 1.12)], w); F(g, [(.68 * s, .75), (.68 * s, 1.66), (1.35 * s, 1.5), (1.35 * s, 1.5)], w); o[nm] = g
    for nm, pal, seed in (("petal", (C(1, .80, .88), C(1, .90, .94), C(.98, .68, .80)), 1), ("leaf", (C(.62, .80, .36), C(.84, .80, .36), C(.46, .68, .34)), 2)):
        g = G(); r = np.random.default_rng(seed)
        for i in range(34): d = r.uniform(0, 1) ** .7 * 2.0; b, t = r.uniform(0, 6.28, 2); c = np.array([d * np.cos(b), d * np.sin(b)]); u = np.array([np.cos(t), np.sin(t)]); v = np.array([-u[1], u[0]]) * .55; L = r.uniform(.05, .085); F(g, [c - u * L, c + v * L, c + u * L, c - v * L], pal[r.integers(3)], .010 + i * .0002)
        o[nm] = g
    return o


def protos(): o = street(); o.update(shopside()); o.update(coast()); o.update(decals()); return o
if __name__ == "__main__":
    import wheels; t = 0
    for k, g in list(protos().items()) + list(wheels.cars().items()): a = g.weld(); t += len(a[5]) // 3; print("%-8s %5d" % (k, len(a[5]) // 3), end="  ")
    print("\n合计", t)
