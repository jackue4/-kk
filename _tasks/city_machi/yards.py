"""MC-01 房子背后的空地：投币停车场、菜园、儿童角、小神社、住宅中庭；露在街面上的素侧墙补窗户和竖招牌。"""
import math
from layout import *
from kit import *
import atlas
pi = math.pi
R4 = lambda x0, z0, x1, z1: ccw(np.array([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], float))
# 停车场 PARKS、菜园 GARDEN、儿童角 PLAY、小神社 SHRINE、住宅中庭 COURT 的范围在 layout.py（摆房子时要避开）
COL = {"lot": (ASPHALT, C(.64, .67, .75)), "lotw": (ASPHALT, C(1.12, 1.12, 1.10)), "path2": (PAVE_S, C(.84, .80, .75)), "sand": (SOIL, C(1.45, 1.35, 1.2)), "stone": (SLAB, C(.80, .80, .78))}


D7 = (58 - STREETS["d7"]["hw"], 58 + STREETS["d7"]["hw"])      # d7 巷子两侧路缘：小路一直铺到路边


def stalls(p):
    x0, z0, x1, z1, _ = p; n = int((x1 - x0 - 8) / 2.6); return [x0 + 1 + 2.6 * i for i in range(n + 1)], z0, z1


def regions(k):
    """给 bake 的铺地多边形：k = 0 坡道那块、1 南边那块；先写的优先"""
    o = []
    for p in (PARKS[k],):
        xs, z0, z1 = stalls(p); o += [("lotw", R4(x - .06, a, x + .06, b)) for x in xs for a, b in ((z0 + .3, z0 + 5.0), (z1 - 5.0, z1 - .3))]; o.append(("lot", R4(*p[:4])))
    if k == 0:
        x0, z0, x1, z1 = GARDEN; o += [("soilr", R4(x0 + 1 + i * 4.6, z0 + 1.2, x0 + 4.6 + i * 4.6, z1 - 5.2)) for i in range(6)] + [("path2", R4(x0, z1 - 4.4, x1 + 2, z1 - 2.8))]
    else:
        x0, z0, x1, z1 = PLAY; o += [("sand", R4(x0 + 3, z0 + 3, x0 + 9.5, z0 + 8.5)), ("path2", R4(x0 + 11, z0 + 1, x0 + 22, z1 - 2)), ("path2", R4(x0 + 22, z0 + 5, D7[0], z0 + 7.4))]
        x0, z0, x1, z1 = SHRINE; o += [("stone", R4(x0 + 9, z0 + 4.6, D7[0], z0 + 7.6)), ("path2", R4(x0 + 1, z0 + 1, x0 + 12, z1 - 2))]
        x0, z0, x1, z1 = COURT; o += [("path2", R4(D7[1], z0 + 5.6, x1 - 2, z0 + 7.2)), ("path2", R4(x0 + 17, z0 + 2, x0 + 19, z1 - 1)), ("path2", R4(x0 + 14.5, z0 + 3.4, x0 + 21.5, z0 + 9.4))]
    return o


def fence(d, a, b, h=1.5):
    """绿网围栏：立柱 + 上中下三道横管 + 稀疏竖条（不做透明）"""
    a, b = np.asarray(a, float), np.asarray(b, float); L = np.hypot(*(b - a)); n = max(1, round(L / 2.0)); g = d.st; P = [a + (b - a) * i / n for i in range(n + 1)]; Y = [d.h(*p) for p in P]; c = C(.24, .46, .36)
    for p, y in zip(P, Y): g.prism((p[0], y - .1, p[1]), 5, .035, .035, h + .15, FLAT, c)
    for (p, y), (q, w) in zip(zip(P[:-1], Y[:-1]), zip(P[1:], Y[1:])):
        for e in (.12, h * .52, h): g.beam((p[0], y + e, p[1]), (q[0], w + e, q[1]), .035, .035, FLAT, c)
        m = (p + q) / 2; yw = float(np.arctan2(-(q - p)[1], (q - p)[0])); d.solids.append([m[0], min(y, w) - .2, m[1], L / n, h + .25, .5, yw, h + .25])


def parking(d, p):
    x0, z0, x1, z1, e = p; xs, _, _ = stalls(p); cars = ["kei_car_a", "sedan_old", "kei_car_b", "taxi", "kei_car_c", "sedan_blue", "delivery_van"]; r = np.random.default_rng(int(x0 + z0))
    for i, x in enumerate(xs[:-1]):
        for z, yw in ((z0 + 2.6, 0.0), (z1 - 2.6, pi)):
            y = d.h(x + 1.3, z); d.st.bevel((x + 1.3, y, z + (-1.9 if yw == 0 else 1.9)), (1.7, .13, .18), 0, CONCRETE, C(.82, .82, .80), .03)
            if r.random() < .42: d.put(cars[int(r.integers(len(cars)))], x + 1.3, z, yw + (pi if r.random() < .3 else 0))
    fence(d, (x0 - .4, z0 - .5), (x1 - 1, z0 - .5)); fence(d, (x0 - .4, z1 + .5), (x1 - 1, z1 + .5)); fence(d, (x0 - .5, z0 - .5), (x0 - .5, z1 + .5))
    x, z = x1 - 1.2, z1 - 1.2; y = d.h(x, z); g = d.st; g.box((x, y - .2, z), (.16, 4.6, .16), 0, FLAT, C(.62, .65, .70)); g.box((x, y + 2.7, z), (.22, 2.0, 1.5), 0, FLAT, C(.97, .80, .12)); d.solids.append([x, y, z, .5, 4.4, .5, 0., 4.4])
    for sg in (1, -1): atlas.put(g, "coin_park" if sg == 1 else "coin_park", (x + .12 * sg, y + 2.8, z + .65 * sg), (0, 0, -sg), (sg, 0, 0), h=1.3 if atlas.aspect("coin_park") > .9 else 1.8)
    for q, nm in (((x1 - 1.4, z0 + 1.2), "vending_blue"), ((x1 - 2.8, z0 + 1.2), "vending_red"), ((x1 - 4.4, z0 + 1.2), "trash_bins")): d.put(nm, *q, 0.0)
    d.put("roadlamp", x0 + 1.0, (z0 + z1) / 2, pi / 2)


def garden(d):
    x0, z0, x1, z1 = GARDEN; r = np.random.default_rng(3); g = d.st
    for i in range(6):
        a = x0 + 1 + i * 4.6
        for j in range(3):
            x = a + .6 + j * 1.2; z = np.arange(z0 + 1.7, z1 - 5.5, 1.25)
            for q in z:
                y = d.h(x, q); nm = ("rape_patch", "grass_tuft", "flower_tuft", None, "bush_b", "grass_tuft")[i]
                if nm: d.put(nm, x, q, r.random() * 6, (.8 if nm != "bush_b" else .55) * r.uniform(.85, 1.1), dy=-.03)
                else:      # 番茄架
                    if j != 1: g.beam((x, y, q), (a + 1.8, y + 1.7, q), .03, .03, FLAT, C(.46, .62, .38))
                    elif q > z[0]: g.beam((x, y + 1.66, q), (x, y + 1.66, q - 1.25), .03, .03, FLAT, C(.46, .62, .38)); d.put("bush_b", x, q, r.random() * 6, .6)
    x, z = x1 - 3, z1 - 1.0; y = d.h(x, z) ; s = G(); s.box((0, -.3, 0), (3.2, 2.5, 2.2), 0, CORRUG, C(.46, .60, .58), C(.62, .76, .73)); s.slab((-1.8, 2.15, 1.35), (1.8, 2.15, 1.35), (1.8, 2.6, -1.3), (-1.8, 2.6, -1.3), METALROOF, C(.50, .54, .60), n=UP); s.slab((-1.8, 2.08, 1.35), (1.8, 2.08, 1.35), (1.8, 2.15, 1.35), (-1.8, 2.15, 1.35), FLAT, C(.36, .39, .44)); s.slab((-1.8, 2.1, 1.35), (1.8, 2.1, 1.35), (1.8, 2.5, -1.3), (-1.8, 2.5, -1.3), FLAT, C(.3, .32, .38), n=-UP); atlas.put(s, "door_slide_1", (-.9, 0, 1.14), (1, 0, 0), (0, 0, 1), w=1.7, h=1.95); s.solid((0, -.3, 0), (3.2, 2.9, 2.2)); g.add(s, (x, y, z), pi); [d.solids.append([x + 0, y - .3, z, 3.2, 2.9, 2.2, pi, 2.9])]
    d.put("crates", x - 2.6, z + .2, .2); d.put("stool_red", x - 3.6, z - .4, 0); d.put("bicycle_a", x - 5, z, 1.2); fence(d, (x0 - .6, z0 + .3), (x1 + .4, z0 + .3), 1.0)


def play(d):
    """儿童角：滑梯、沙坑、弹簧木马、单杠、长椅"""
    x0, z0, x1, z1 = PLAY; g = d.st; R_, B_, Y_ = C(.88, .34, .30), C(.28, .50, .78), C(.96, .76, .26)
    a = (x0 + 3, z0 + 3, x0 + 9.5, z0 + 8.5)
    for (xa, za), (xb, zb) in zip([(a[0], a[1]), (a[2], a[1]), (a[2], a[3]), (a[0], a[3])], [(a[2], a[1]), (a[2], a[3]), (a[0], a[3]), (a[0], a[1])]):
        y = d.h((xa + xb) / 2, (za + zb) / 2); g.bevel(((xa + xb) / 2, y - .1, (za + zb) / 2), (abs(xa - xb) + .3, .42, abs(za - zb) + .3), 0, WOOD, C(.80, .60, .42), .04)
    s = G()      # 滑梯：台 + 梯 + 弧面滑道
    for x in (-.5, .5):
        for z in (-.5, .5): s.beam((x, 0, z), (x, 2.5, z), .08, .08, FLAT, B_)
    s.bevel((0, 1.55, 0), (1.1, .1, 1.1), 0, FLAT, Y_); s.slab((-.75, 2.5, .75), (.75, 2.5, .75), (.75, 3.0, 0), (-.75, 3.0, 0), FLAT, R_, n=(0, 1, 1)); s.slab((-.75, 2.5, -.75), (.75, 2.5, -.75), (.75, 3.0, 0), (-.75, 3.0, 0), FLAT, R_, n=(0, 1, -1)); s.slab((-.75, 2.48, .75), (.75, 2.48, .75), (.75, 2.48, -.75), (-.75, 2.48, -.75), FLAT, dim(R_, .6), n=-UP)
    t = np.linspace(0, 1, 7); Q = [V(0, 1.62 * (1 - k) ** 1.15 + .18, .55 + 3.0 * k) for k in t]
    for p, q in zip(Q[:-1], Q[1:]):
        s.slab(p - V(.3, 0, 0), p + V(.3, 0, 0), q + V(.3, 0, 0), q - V(.3, 0, 0), FLAT, C(.80, .84, .88), n=UP)
        for e in (-.33, .33): s.beam(p + V(e, .1, 0), q + V(e, .1, 0), .06, .24, FLAT, R_)
    for i in range(5): s.beam((-.32, .3 + i * .3, -.6 - .5 * (1 - i / 5)), (.32, .3 + i * .3, -.6 - .5 * (1 - i / 5)), .05, .05, FLAT, Y_)
    for e in (-.34, .34): s.beam((e, 0, -1.15), (e, 2.3, -.5), .06, .06, FLAT, B_); s.beam((e * 1.5, 2.05, .5), (e * 1.5, 2.05, -.5), .05, .05, FLAT, R_)
    x, z = x0 + 15, z0 + 4.5; y = d.h(x, z); g.add(s, (x, y, z), .3); d.solids.append([x, y, z, 1.2, 1.65, 1.2, .3, 1.65])
    for i, c in enumerate((Y_, B_)):      # 弹簧木马
        x, z = x0 + 18.4 + i * 2, z0 + 9; y = d.h(x, z); g.prism((x, y, z), 8, .16, .16, .34, FLAT, C(.4, .42, .46)); g.blob((x, y + .62, z), (.24, .26, .5), dim(c, .7), c, 8, 5); g.blob((x, y + 1.0, z + .42), (.15, .2, .2), dim(c, .75), c, 7, 4); g.beam((x - .28, y + .86, z + .22), (x + .28, y + .86, z + .22), .05, .05, FLAT, R_)
    for i, hh in enumerate((1.0, 1.35, 1.7)):      # 单杠
        x = x0 + 25 + i * 1.6; z = z0 + 10.5; y = d.h(x, z); g.beam((x, y, z), (x, y + hh, z), .06, .06, FLAT, C(.30, .55, .74)); g.beam((x, y + hh, z), (x + 1.6, y + hh, z), .045, .045, FLAT, C(.78, .80, .84)); g.beam((x + 1.6, y, z), (x + 1.6, y + hh, z), .06, .06, FLAT, C(.30, .55, .74))
    d.swing(x0 + 28, z0 + 2.6, 0); [d.put("bench_wood", *q) for q in ((x0 + 12, z1 - 2.6, pi), (x0 + 19, z1 - 2.6, pi), (x0 + 6, z0 + 1.6, 0))]; d.put("streetlamp", x0 + 22.4, z0 + 4.2, 0); fence(d, (x0 - .3, z0 - .3), (x1, z0 - .3), 1.1)
    for q in np.arange(x0 + 1, x1 - 2, 2.02): d.put("hedge", q, z1 - .6, 0, sx=2.0) if not 34 < q < 38 else None


def shrine(d):
    """小神社：石参道、朱红鸟居、石灯笼一对、小社殿、绘马架、御神木"""
    x0, z0, x1, z1 = SHRINE; g = d.st; V_ = C(.86, .27, .18); z = z0 + 6.1; blk = C(.15, .14, .16); st = C(.74, .74, .72)
    def torii(x, h, w):
        s = G()
        for e in (-w / 2, w / 2): s.prism((e, 0, 0), 8, .20, .20, .34, FLAT, blk); s.prism((e, .34, 0), 8, .15, .13, h - .34, FLAT, dim(V_, .85), V_, cap=False); s.solid((e, 0, 0), (.5, h, .5))
        s.bevel((0, h * .74, 0), (w + .9, .2, .16), 0, FLAT, V_); s.bevel((0, h, 0), (w + 1.3, .22, .24), 0, FLAT, V_); s.box((0, h * .74 + .2, 0), (.3, h * .26 - .2, .14), 0, FLAT, V_)
        for sg in (-1, 1): s.slab((0, h + .22, .2), (sg * (w / 2 + .95), h + .40, .2), (sg * (w / 2 + .95), h + .58, .2), (0, h + .38, .2), FLAT, blk, n=(0, 0, 1)); s.slab((0, h + .22, -.2), (sg * (w / 2 + .95), h + .40, -.2), (sg * (w / 2 + .95), h + .58, -.2), (0, h + .38, -.2), FLAT, blk, n=(0, 0, -1)); s.slab((0, h + .38, .2), (sg * (w / 2 + .95), h + .58, .2), (sg * (w / 2 + .95), h + .58, -.2), (0, h + .38, -.2), FLAT, dim(blk, 1.5), n=UP); s.slab((sg * (w / 2 + .95), h + .40, .2), (sg * (w / 2 + .95), h + .58, .2), (sg * (w / 2 + .95), h + .58, -.2), (sg * (w / 2 + .95), h + .40, -.2), FLAT, blk, n=(sg, 0, 0))
        y = d.h(x, z); g.add(s, (x, y - .02, z), pi / 2); d.solids += [[x, y, z + e, .5, h, .5, 0., h] for e in (-w / 2, w / 2)]
    torii(x1 + .4, 4.3, 3.6); torii(x1 - 7, 3.5, 3.0); torii(x1 - 9.2, 3.5, 3.0); torii(x1 - 11.4, 3.5, 3.0)
    for x in (x1 - 14.5, x1 - 3.5):      # 石灯笼
        for e in (-2.6, 2.6): s = G(); s.bevel((0, 0, 0), (.8, .25, .8), 0, CURB, st); s.prism((0, .25, 0), 6, .17, .14, .95, CURB, st, cap=False); s.prism((0, 1.2, 0), 6, .20, .36, .16, CURB, st); s.prism((0, 1.36, 0), 6, .24, .24, .36, FLAT, C(1.0, .86, .55, .5)); [s.beam((math.cos(a) * .25, 1.36, math.sin(a) * .25), (math.cos(a) * .25, 1.74, math.sin(a) * .25), .07, .07, FLAT, st) for a in np.arange(6) * pi / 3]; s.prism((0, 1.72, 0), 6, .52, .10, .30, CURB, dim(st, .9), st); s.blob((0, 2.1, 0), .10, dim(st, .8), st, 6, 4); y = d.h(x, z + e); g.add(s, (x, y, z + e), 0); d.solids.append([x, y, z + e, .6, 2, .6, 0., 2]); d.lamps.append(["streetlamp", x, y + 1.5, z + e])
    # 社殿：石基 + 木屋 + 铜绿翘檐顶，门朝 +x
    s = G(); s.bevel((0, -.4, 0), (4.6, .95, 4.4), 0, CURB, st, .05); s.bevel((0, -.4, 2.6), (2.2, .68, .9), 0, CURB, st, .04); wd = C(.62, .40, .27); s.box((0, .55, -.3), (2.9, 2.1, 2.7), 0, PLANK_V, dim(wd, .75), wd)
    for x in (-1.5, 1.5):
        for q in (1.65, -1.65): s.beam((x, .55, q), (x, 2.75, q), .17, .17, FLAT, V_)
    atlas.put(s, "win_shoji", (-.95, .62, 1.09), (1, 0, 0), (0, 0, 1), w=1.9, h=1.75); s.bevel((0, 2.62, 1.65), (3.5, .18, .18), 0, FLAT, V_); s.bevel((0, .55, 1.75), (.95, .55, .5), 0, WOOD, wd, .03); s.tube([(0, 2.6, 1.8), (0, 1.1, 1.85)], .045, C(.93, .88, .78), 5); s.blob((0, 2.5, 1.8), .13, C(.7, .5, .12), C(.95, .75, .25), 7, 5); rope = [(-1.4 + i * .28, 2.50 - .18 * math.sin(pi * i / 10), 1.86) for i in range(11)]; s.tube(rope, .06, C(.92, .85, .66), 5)
    for i in (2, 4, 6, 8): s.slab((rope[i][0] - .09, rope[i][1] - .42, 1.88), (rope[i][0] + .09, rope[i][1] - .42, 1.88), (rope[i][0] + .07, rope[i][1], 1.88), (rope[i][0] - .07, rope[i][1], 1.88), FLAT, WHITE, n=(0, 0, 1))
    gr = C(.40, .60, .54); prof = [(0, 4.55), (.9, 3.75), (1.8, 3.15), (2.75, 2.85)]
    for sg in (1, -1):
        for (a0, b0), (a1, b1) in zip(prof[:-1], prof[1:]): s.slab((-2.5, b0, sg * a0), (2.5, b0, sg * a0), (2.5, b1, sg * a1), (-2.5, b1, sg * a1), METALROOF, dim(gr, .92), gr, n=(0, 1, sg * .5)); s.slab((-2.5, b0 - .14, sg * a0), (2.5, b0 - .14, sg * a0), (2.5, b1 - .14, sg * a1), (-2.5, b1 - .14, sg * a1), FLAT, dim(wd, .55), n=(0, -1, 0)); [s.slab((e, b0, sg * a0), (e, b1, sg * a1), (e, b1 - .22, sg * a1), (e, b0 - .22, sg * a0), FLAT, V_, n=(e, 0, 0)) for e in (-2.5, 2.5)]
        s.slab((-2.5, 2.85, sg * 2.75), (2.5, 2.85, sg * 2.75), (2.5, 2.71, sg * 2.75), (-2.5, 2.71, sg * 2.75), FLAT, dim(gr, .7), n=(0, 0, sg)); s.slab((-1.45, 2.6, -1.65 if sg < 0 else 1.05), (1.45, 2.6, -1.65 if sg < 0 else 1.05), (1.45, 3.1, -1.65 if sg < 0 else 1.05), (-1.45, 3.1, -1.65 if sg < 0 else 1.05), PLANK_V, wd, n=(0, 0, sg))
    for e in (-1.45, 1.45): s.slab((e, 2.6, -1.65), (e, 2.6, 1.05), (e, 4.2, 0), (e, 4.2, 0), PLANK_V, wd, n=(e, 0, 0)); s.beam((e * 1.72, 4.5, .28), (e * 1.72, 5.15, -.22), .09, .12, FLAT, gr); s.beam((e * 1.72, 4.5, -.28), (e * 1.72, 5.15, .22), .09, .12, FLAT, gr)
    s.bevel((0, 4.46, 0), (5.1, .2, .34), 0, FLAT, dim(gr, .8)); x = x0 + 5.0; y = d.h(x, z); g.add(s, (x, y, z), pi / 2); d.solids += [[x, y - .4, z, 4.4, .95, 4.6, 0., .95], [x - .3, y, z, 2.7, 4.2, 2.9, 0., 4.2], [x + 2.6, y - .4, z, .9, .68, 2.2, 0., .68]]
    s = G(); [s.beam((e, 0, 0), (e, 1.9, 0), .09, .09, FLAT, wd) for e in (-1.2, 1.2)]; [s.beam((-1.2, q, 0), (1.2, q, 0), .06, .06, FLAT, wd) for q in (1.0, 1.5)]; s.slab((-1.5, 1.85, .4), (1.5, 1.85, .4), (1.5, 2.15, 0), (-1.5, 2.15, 0), FLAT, gr, n=UP); s.slab((-1.5, 1.85, -.4), (1.5, 1.85, -.4), (1.5, 2.15, 0), (-1.5, 2.15, 0), FLAT, gr, n=UP); r = np.random.default_rng(2)      # 绘马架
    for q in (1.0, 1.5):
        for i in range(7): u = -1.0 + i * .33 + r.uniform(-.04, .04); w = q - .1; c = np.clip(C(.90, .72, .50) * r.uniform(.9, 1.1), 0, 1); s.slab((u - .13, w - .2, .05), (u + .13, w - .2, .05), (u + .13, w - .04, .05), (u - .13, w - .04, .05), FLAT, c, n=(0, 0, 1)); s.slab((u - .13, w - .04, .05), (u + .13, w - .04, .05), (u, w + .05, .05), (u, w + .05, .05), FLAT, c, n=(0, 0, 1))
    x, zz = x0 + 12.5, z1 - 2.4; g.add(s, (x, d.h(x, zz), zz), pi)
    for q in np.arange(x0 + 1, x1 - 1, 2.02): d.put("hedge", q, z0 - .2, 0, sx=2.0); (d.put("azalea", q, z1 - .2, q) if int(q) % 3 else d.put("bush_a", q, z1 - .3, q))
    for q, e in ((x0 + 1.2, z0 + 2), (x0 + 1.2, z1 - 2), (x0 + 13.5, z0 + 1.6)): d.put("cypress", q, e, q, 1.0)


def court(d):
    x0, z0, x1, z1 = COURT; r = np.random.default_rng(8); g = d.st
    for x, z, a in ((x0 + 15.6, z0 + 4.4, pi / 4), (x0 + 20.4, z0 + 8.4, pi * 1.25), (x0 + 8, z0 + 4.8, 0), (x0 + 30, z0 + 8.0, pi)): d.put("bench_wood", x, z, a)
    for x, z in ((x0 + 5, z0 + 2.4), (x0 + 11, z1 - 2), (x0 + 26, z0 + 2.2), (x0 + 34, z1 - 2.6)): d.put("pine_niwaki" if int(x) % 2 else "maple_red", x, z, x)
    for i in range(46):
        x, z = r.uniform(x0, x1), r.uniform(z0, z1)
        if abs(z - z0 - 6.4) < 1.5 or (x0 + 13.6 < x < x0 + 22.4): continue
        d.put(("azalea", "grass_tuft", "flower_tuft", "bush_a", "grass_tuft", "bush_b")[int(r.integers(6))], x, z, r.random() * 6)
    for q in np.arange(x0 + 1, x1 - 1, 2.02): d.put("hedge", q, z0 - .3, 0, sx=2.0)
    for x in (x0 + 2, x0 + 24): d.put("streetlamp", x, z0 + 7.9, pi)
    s = G()      # 晾衣架
    for e in (-1.6, 1.6): s.beam((e, 0, 0), (e, 1.8, 0), .05, .05, FLAT, C(.78, .80, .84)); s.beam((e, 1.7, -.4), (e, 1.7, .4), .04, .04, FLAT, C(.78, .80, .84))
    for q in (-.35, .35):
        s.beam((-1.9, 1.75, q), (1.9, 1.75, q), .035, .035, FLAT, C(.70, .74, .82))
        for i in range(5): u = -1.4 + i * .68; w, hh = r.uniform(.4, .6), r.uniform(.6, 1.1); c = [WHITE, C(.60, .74, .90), C(.96, .84, .62), C(.90, .60, .62), WHITE][int(r.integers(5))]; [s.slab((u - w / 2, 1.74 - hh, q + .02 * sg), (u + w / 2, 1.74 - hh, q + .02 * sg), (u + w / 2, 1.74, q), (u - w / 2, 1.74, q), FLAT, dim(c, .9), c, n=(0, 0, sg)) for sg in (1, -1)]
    g.add(s, (x1 - 5, d.h(x1 - 5, z0 + 10.6), z0 + 10.6), 0)


def blank_walls(d):
    """小商业楼的侧墙：旁边没有房子挡着的，每层补两扇窗 + 一条竖招牌 + 楼下海报"""
    r = np.random.default_rng(4); vs = ["vert_hotel", "vert_clinic", "vert_juku", "vert_karaoke", "vert_cafe"]; k = 0
    for t in d.sites:
        for l in t.lots:
            if not l["b"].startswith("biz_"): continue
            fl = 4 if l["b"] == "biz_mixed" else 3; c, sn = np.cos(l["yaw"]), np.sin(l["yaw"])
            for sg in (-1, 1):
                def clear(v): u = sg * (l["w"] / 2 + 1.0); x, z = l["x"] + c * u + sn * v, l["z"] - sn * u + c * v; return all(not (abs((x - m["x"]) * np.cos(m["yaw"]) - (z - m["z"]) * np.sin(m["yaw"])) < m["w"] / 2 and -m["d"] < (x - m["x"]) * np.sin(m["yaw"]) + (z - m["z"]) * np.cos(m["yaw"]) < 0) for m in t.lots if m is not l)
                if not clear(-l["d"] * .45): continue
                g = G(); X = sg * (l["w"] / 2 - SIDE.get(l["b"], .25)); n = V(sg, 0, 0); u = V(0, 0, -sg); fr = C(.30, .33, .40)
                for f in range(1, fl):
                    for v in (-l["d"] * .38, -l["d"] * .62):
                        o = V(X + sg * .04, 1.1 + f * 3.1, v + sg * .75); g.strip(o - u * .07 - UP * .07, u, n, 1.64, 1.54, .05, fr); atlas.put(g, "win_curtain_%d" % int(r.integers(6)), o + n * .085, u, n, w=1.5, h=1.4); g.strip(o + u * .72, u, n, .05, 1.4, .12, fr); g.bevel(o + u * .75 + n * .12 - UP * .16, (.26, .08, 1.75), 0, FLAT, C(.84, .84, .83), .02)
                nm = vs[k % 5]; k += 1; hh = 5.6; w = hh * atlas.aspect(nm); o = V(X + sg * .03, 3.6, -1.3 + sg * w / 2); g.strip(o - u * .08 - UP * .08, u, n, w + .16, hh + .16, .10, C(.86, .87, .89)); atlas.put(g, nm, o + n * .135, u, n, w=w, h=hh)
                for i in range(2): o = V(X + sg * .03, 1.0, -2.8 + sg * .45 - i * 1.15); atlas.put(g, "poster_%d" % int(r.integers(12)), o + n * .035, u, n, w=.9, h=1.2)
                d.st.add(g, (l["x"], l["y"], l["z"]), l["yaw"])
SIDE = {"biz_mixed": .06, "biz_glass": .06}


def dress(d): [parking(d, p) for p in PARKS]; garden(d); play(d); shrine(d); court(d); blank_walls(d)
