# -*- coding: utf-8 -*-
"""岛、铺地、下沉广场、南边迎宾台"""
from ctx import *


def lobe(sx, k=1.0):
    out = []
    for i in range(72):
        a = TAU * i / 72
        c, s = math.cos(a), math.sin(a)
        rr = (abs(c / 50.0) ** 4 + abs(s / 54.0) ** 4) ** -0.25 * k
        out.append((sx * L.ARENA_CX + rr * c, L.ARENA_CZ + rr * s))
    return out


CAMPUS = chaikin([(float(a), float(b)) for a, b in L.CAMPUS], 2)
NECK = {s: (rect(88, -56, 120, 8) if s > 0 else rect(-120, -56, -88, 8)) for s in (-1, 1)}
LOBE = {s: lobe(s) for s in (-1, 1)}


def rim(poly, others):
    """岛边：白色船舷 + 青色灯线 + 护栏；落在别的块里面的那些段不要"""
    pts = resample(poly, 1.2)
    P = np.asarray(pts)
    hid = np.zeros(len(pts), bool)
    for o in others:
        hid |= inside(o, P[:, 0], P[:, 1])
    runs = []
    n = len(pts)
    if not hid.any():
        runs = [pts + [pts[0]]]
    else:
        st = int(np.argmax(hid))
        cur = []
        for k in range(n + 1):
            i = (st + k) % n
            if hid[i] or k == n:
                if len(cur) > 1:
                    runs.append(cur)
                cur = []
            else:
                cur.append(pts[i])
    for r in runs:
        a = np.asarray(r[0])
        b = np.asarray(r[1])
        d = b - a
        rt = np.array([-d[1], d[0]])
        rt /= np.linalg.norm(rt)
        q = (a + b) / 2 + rt * 0.5
        if inside(poly, np.array([q[0]]), np.array([q[1]]))[0]:
            r = r[::-1]
        path = [(p[0], 0.0, p[1]) for p in r]
        g.sweep(path, [(-0.9, 0.0), (0.55, 0.0), (0.75, -0.25), (0.75, -1.5), (0.15, -1.8), (-0.9, -1.8)],
                [PAVE2, WHITE, WHITE, PALE, None, None], caps=False)
        g.sweep(path, [(0.15, -1.75), (0.42, -1.75), (0.42, -2.15), (0.15, -2.15)], CYAN, NEON, caps=False)
        g.sweep(path, [(0.3, -2.1), (0.3, -4.6), (-1.6, -7.0), (-2.0, -7.0), (-2.0, -2.1)], [NAVY, DEEP, None, None, None], PANEL, 3.0, caps=False)
        g.sweep(path, [(0.1, 0.92), (0.28, 0.92), (0.28, 1.06), (0.1, 1.06)], WHITE, caps=False)
        g.sweep(path, [(0.14, 0.5), (0.24, 0.5), (0.24, 0.56), (0.14, 0.56)], CYAN, NEON, caps=False)
        acc = 0.0
        for i in range(len(r) - 1):
            acc += math.dist(r[i], r[i + 1])
            if acc >= 3.2:
                acc = 0.0
                g.box(r[i][0], 0, r[i][1], 0.22, 1.1, 0.22, WHITE)


def under(poly, cx, cz, seed):
    """岛底的石头：一层层往下收"""
    r = random.Random(seed)
    base = [(cx + (p[0] - cx) * 0.975, cz + (p[1] - cz) * 0.975) for p in resample(poly, 5.0)]
    lv = [(-5.0, 1.0), (-11.0, 0.93), (-18.0, 0.76), (-27.0, 0.52), (-37.0, 0.28), (-46.0, 0.06)]
    rings = []
    for y, k in lv:
        ring = []
        for p in base:
            j = 1.0 + (r.random() - 0.5) * 0.10
            ring.append((cx + (p[0] - cx) * k * j, cz + (p[1] - cz) * k * j))
        rings.append((ring, y))
    g.loft(rings, [mul(ROCKC, 1.0), mul(ROCKC, 0.94), mul(ROCKC, 0.86), mul(ROCKC, 0.78), mul(ROCKC, 0.7)], ROCK)


def flip_last(n):
    """最近加的 n 段：法线反过来（朝里的墙）"""
    for k in range(1, n + 1):
        g.cur['N'][-k] = -g.cur['N'][-k]


def curb(r, y=0.0):
    g.disc(0, y + 0.07, 0, r + 0.18, WHITE, 96, r0=r - 0.18)
    g.lathe([(r + 0.18, -0.1), (r + 0.18, y + 0.07)], MIST, 96)


def smooth_path(p, it=3):
    p = [np.asarray(q, float) for q in p]
    for _ in range(it):
        o = [p[0]]
        for i in range(len(p) - 1):
            o += [p[i] * 0.75 + p[i + 1] * 0.25, p[i] * 0.25 + p[i + 1] * 0.75]
        o.append(p[-1])
        p = o
    return [tuple(q) for q in p]


def road(path, w, y=0.0):
    p = resample(smooth_path(path), 1.5, closed=False)
    lft, rgt = [], []
    for i in range(len(p)):
        a = np.asarray(p[max(0, i - 1)])
        b = np.asarray(p[min(len(p) - 1, i + 1)])
        d = (b - a) / np.linalg.norm(b - a)
        n = np.array([-d[1], d[0]])
        lft.append(np.asarray(p[i]) + n * w / 2)
        rgt.append(np.asarray(p[i]) - n * w / 2)
    for i in range(len(p) - 1):
        q = [lft[i], lft[i + 1], rgt[i + 1], rgt[i]]
        g.add([(v[0], y, v[1]) for v in q], [(0, 1, 0)] * 4, [(v[0], v[1]) for v in q], [0, 1, 2, 0, 2, 3], PAVE, TILE, 2.0)


def ground():
    g.grp('ground')
    hole = circle(0, 0, L.PLAZA_R, 72)
    g.cap(CAMPUS, -0.1, GRASSC, GRASS, 0, holes=[hole])
    for s in (-1, 1):
        g.cap(NECK[s], -0.14, GRASSC, GRASS)       # 三块草地互相搭着：各低一点，不在同一个平面上
        g.cap(LOBE[s], -0.18, GRASSC, GRASS)
    h_poly(CAMPUS, 0.0)
    rim(CAMPUS, [NECK[1], NECK[-1], LOBE[1], LOBE[-1]])
    for s in (-1, 1):
        rim(NECK[s], [CAMPUS, LOBE[s]])
        rim(LOBE[s], [CAMPUS, NECK[s]])
    g.grp('hull')
    under(CAMPUS, 0, -36, 3)
    for s in (-1, 1):
        under(LOBE[s], s * L.ARENA_CX, L.ARENA_CZ, 5 + s)
    for x, z, r in ((0, -36, 16), (L.ARENA_CX, L.ARENA_CZ, 11), (-L.ARENA_CX, L.ARENA_CZ, 11)):
        y = -44
        g.lathe([(r * 0.35, -9), (r * 0.8, -7), (r, -2), (r, 4), (r * 0.7, 8)], [DEEP, NAVY, WHITE, NAVY], 28, x=x, y=y, z=z)
        g.lathe([(r * 1.04, 0.2), (r * 1.04, 1.6)], CYAN, 28, NEON, x=x, y=y, z=z)

    g.grp('ground')
    # ---- 铺地：块与块搭着的地方一律错开高度（差 2 厘米以上），同一平面不叠两层（2026-12-11 用户：不要 z-fighting）----
    #   广场环 0 · 横路 0.02 · 斜路 0.03 · 大屏楼前坪 0.045 · 迎宾引道 0.02 · 东南花园 / 水池圆坪 0.06；贴在上面的线从 0.10 起
    g.disc(0, 0.0, 0, 52.0, PAVE, 96, TILE, 2.0, r0=L.PLAZA_R)
    g.disc(0, 0.0, 0, 82.0, PAVE, 96, TILE, 2.0, r0=52.0, a0=math.radians(180 - 8), a1=math.radians(360 + 8))
    g.disc(0, -0.02, 0, 88.0, PAVE2, 96, TILE, 2.0, r0=82.0, a0=math.radians(180 - 2), a1=math.radians(360 + 2))
    g.cap(rect(-9, -102.4, 9, -86.5), 0.02, PAVE, TILE, 2.0)      # 门弧背后到主楼大台阶的引道
    for s in (-1, 1):
        g.cap(rect(s * 8.6 - 0.2, -101.9, s * 8.6 + 0.2, -88.2), 0.12, CYAN, NEON)
    g.cap(rect(-9, 50.5, 9, 59), 0.02, PAVE, TILE, 2.0)
    for s in (-1, 1):
        road([(s * 39, 0.0), (s * 62, -0.5), (s * 80, -5.0), (s * 89, -13.0), (s * 93.5, -23.0)], 8.0, 0.02)
        g.cap(rect(87.5, -35, 100.4, -20.5) if s > 0 else rect(-100.4, -35, -87.5, -20.5), 0.045, PAVE, TILE, 2.0)      # 擂台石阶脚下
        x, z = s * L.BLD_POS[0], L.BLD_POS[1]
        yaw = L.bld_yaw(s)
        poly = [local(x, z, yaw, a, b) for a, b in ((-15, -8), (15, -8), (15, 10), (9, 18), (-9, 18), (-15, 10))]
        g.cap(poly, 0.045, PAVE, TILE, 2.0)
        road([(s * 33, 39.0), (s * 48, 48.0), (s * 66, 57.0)], 5.5, 0.03)
    g.disc(L.GARDEN_SE[0], 0.06, L.GARDEN_SE[1], 11.0, PAVE, 48, TILE, 2.0)
    g.disc(L.POND[0], 0.06, L.POND[1], 11.0, PAVE, 48, TILE, 2.0, r0=6.8)
    # 门前弧场的两道蓝色导引线（绕着六座门）
    for r, w, c in ((48.6, 0.5, COBALT), (47.8, 0.2, CYAN)):
        g.disc(0, 0.10, 0, r + w / 2, c, 96, NEON if c == CYAN else PLAIN, 0.0, r0=r - w / 2)
    # 六座门：从广场到门前的光带
    for d in L.GATES:
        c = hexc(d['col'])
        x0, z0 = ang_pt(d['ang'], L.PLAZA_R + 0.5)
        x1, z1 = d['x'], d['z']
        dx, dz = x1 - x0, z1 - z0
        l = math.hypot(dx, dz)
        dx, dz = dx / l, dz / l
        px, pz = -dz, dx
        for e in (-1, 1):
            a = (x0 + px * e * 2.6, z0 + pz * e * 2.6)
            b = (x0 + dx * (l - 7.6) + px * e * 2.6, z0 + dz * (l - 7.6) + pz * e * 2.6)
            q = [(a[0] + px * 0.12, a[1] + pz * 0.12), (b[0] + px * 0.12, b[1] + pz * 0.12), (b[0] - px * 0.12, b[1] - pz * 0.12), (a[0] - px * 0.12, a[1] - pz * 0.12)]
            g.add([(v[0], 0.14, v[1]) for v in q], [(0, 1, 0)] * 4, [(0, 0), (l, 0), (l, 1), (0, 1)], [0, 1, 2, 0, 2, 3], c, NEON)
        # 中间一串箭头：往门里跑
        q = [(x0 + px * 1.1, z0 + pz * 1.1), (x0 + dx * (l - 7.8) + px * 1.1, z0 + dz * (l - 7.8) + pz * 1.1),
             (x0 + dx * (l - 7.8) - px * 1.1, z0 + dz * (l - 7.8) - pz * 1.1), (x0 - px * 1.1, z0 - pz * 1.1)]
        g.add([(v[0], 0.14, v[1]) for v in q], [(0, 1, 0)] * 4, [(0, 0), (l - 7.8, 0), (l - 7.8, 1), (0, 1)], [0, 1, 2, 0, 2, 3], c, FLOW, 1.0)

    # ---- 下沉的集结广场 ----
    R = L.PLAZA_R
    g.disc(0, -0.4, 0, R, WHITE, 96, TILE, 1.0, r0=R - 1.0)
    g.lathe([(R, -0.4), (R, 0.0)], MIST, 96)
    flip_last(1)
    g.lathe([(R - 1.0, -0.8), (R - 1.0, -0.4)], MIST, 96)
    flip_last(1)
    g.lathe([(R - 1.05, -0.66), (R - 1.05, -0.52)], CYAN, 96, NEON)
    flip_last(1)
    g.disc(0, 0.07, 0, R + 0.5, WHITE, 96, r0=R - 0.02)
    g.disc(0, SUNK, 0, R - 1.0, PAVE, 96, SEAL, 0.0)
    h_disc(0, 0, R, -0.4)
    h_disc(0, 0, R - 1.0, SUNK)


# ====================================================================
#  南边的迎宾台（出生点）
# ====================================================================
def terrace():
    g.grp('south')
    poly = rrect(-16, 44, 16, 66, 3.0, 4)
    g.loft([(poly, -0.1), (poly, 0.6)], NAVY)
    g.loft([(poly, 0.6), (poly, TY - 0.5)], WHITE, PANEL, 2.5)
    g.loft([(inset(poly, -0.2), TY - 0.5), (inset(poly, -0.2), TY)], PALE)
    g.loft([(inset(poly, -0.26), TY - 0.36), (inset(poly, -0.26), TY - 0.26)], CYAN, NEON)
    g.cap(inset(poly, -0.2), TY, PAVE, TILE, 2.0)
    h_poly(poly, TY)
    # 台面正中一个校徽圆盘
    g.grp('ground')      # 贴地的圈归到不投影的那组：太阳低的时候会在地上投一圈断断续续的影子
    g.disc(0, TY + 0.07, 54, 5.2, COBALT, 48, r0=4.9)
    g.disc(0, TY + 0.07, 54, 4.6, CYAN, 48, NEON, r0=4.5)
    g.grp('south')
    # 最上面一级正好接到台面的边（z = 43.8）：以前伸进台面 0.7 米、同一个高度叠着两层，走上去一片闪
    n, zt = 6, 43.8
    dz = (zt - 36.5) / n
    for k in range(n):
        y = TY * (k + 1) / n
        zz = 36.5 + dz * k
        g.quad((-8, y - TY / n, zz), (8, y - TY / n, zz), (8, y, zz), (-8, y, zz), (0, 0, -1), MIST)
        g.quad((-8, y, zz), (8, y, zz), (8, y, zz + dz), (-8, y, zz + dz), (0, 1, 0), WHITE if k % 2 else PAVE)
    h_ramp(-8, 8, 36.5, 0.0, zt, TY)
    for s in (-1, 1):
        g.cbox(s * 9.0, -0.1, 40.4, 2.0, TY + 0.5, 8.0, WHITE, 0.15, top=PALE)
        g.box(s * 9.0, TY - 0.1, 40.4, 2.12, 0.12, 7.6, CYAN, NEON, skip='t')
        s_box(s * 9.0, 40.4, 2.0, 8.0, TY + 0.4)
        planter(s * 9.0, 38.2, 1.5, 2.6, y=TY + 0.4, h=0.35)
        planter(s * 9.0, 42.2, 1.5, 2.6, y=TY + 0.4, h=0.35)
        totem(s * 13.0, TY, 46.4, COBALT if s < 0 else MAG)
        s_box(s * 13.0, 46.4, 3.4, 2.6, TY + 10)
        balustrade([(s * 10.4, 44.1), (s * 13.0, 44.1), (s * 15.2, 44.9), (s * 15.9, 47), (s * 15.9, 63), (s * 14.8, 65.2), (s * 13, 65.9), (s * 9.4, 65.9)], TY)
        s_box(s * 15.9, 55, 0.7, 22, TY + 1.2)
        s_box(s * 12.4, 65.9, 7.4, 0.7, TY + 1.2)
        s_box(s * 13.0, 44.1, 5.6, 0.6, TY + 1.2)
        lamp(s * 12.4, 61.5, TY)
        lamp(s * 12.4, 51.0, TY)
        planter(s * 13.8, 56.5, 2.2, 4.2, y=TY)
        s_box(s * 13.8, 56.5, 2.2, 4.2, TY + 1.2)
    # 校门：出生点背后的大拱（门外是云海和光桥）
    with g.at(0, TY, 65.0):
        for s in (-1, 1):
            with g.at(s * 7.6, 0, 0):
                g.cbox(0, 0, 0, 2.6, 9.0, 2.6, WHITE, 0.3)
                g.cbox(0, 0, 0, 3.2, 1.2, 3.2, NAVY, 0.2)
                g.box(0, 1.6, 0, 2.74, 0.2, 2.74, CYAN, NEON, skip='t')
                for f in (1, -1):
                    g.box(0, 2.6, f * 1.32, 1.0, 5.2, 0.06, COBALT, PANEL, 0.8)
                g.cbox(0, 9.0, 0, 3.4, 0.8, 3.4, NAVY, 0.2, bottom=True)
                g.lathe([(1.3, 0), (0.9, 0.4), (0.0, 2.6)], GOLD, 6, y=9.8)
        arc = [(7.6 * math.cos(a), 8.2 + 3.4 * math.sin(a), 0.0) for a in np.linspace(0.12, math.pi - 0.12, 25)]
        g.sweep(arc, [(-0.7, -0.5), (0.7, -0.5), (0.7, 0.5), (-0.7, 0.5)], WHITE, up=(0, 0, 1))
        g.sweep([(p[0] * 0.91, p[1] - 0.62, 0) for p in arc], [(-0.12, -0.4), (0.12, -0.4), (0.12, 0.4), (-0.12, 0.4)], CYAN, NEON, up=(0, 0, 1))
    for s in (-1, 1):
        s_box(s * 7.6, 65.0, 2.8, 2.8, TY + 9)
    INFO['school_gate'] = [0.0, TY + 9.6, 65.0 + OFF[1]]
    # 光桥：从校门伸向云海
    for k in range(8):
        w = 8.0 - k * 0.4
        g.cbox(0, TY - 0.7, 68.6 + k * 3.6, w, 0.4, 3.0, WHITE, 0.1, bottom=True)
        g.box(0, TY - 0.62, 68.6 + k * 3.6, w + 0.1, 0.16, 3.1, CYAN, NEON, skip='t')


def totem(x, y, z, c):
    """迎宾图腾：两片错开的板夹一条光带，正面挂竖幅（贴图在游戏里贴）"""
    with g.at(x, y, z):
        g.cbox(0, 0, 0, 3.4, 0.5, 2.6, NAVY, 0.15)
        g.cbox(-0.2, 0.5, 0, 2.2, 10.0, 0.7, WHITE, 0.25)
        g.cbox(0.9, 0.5, -0.35, 1.2, 11.4, 0.5, c, 0.2)
        g.box(1.0, 0.5, 0.2, 0.14, 10.6, 0.14, CYAN, NEON)
        for k in range(3):
            g.box(0.9, 12.1 + k * 0.5, -0.35, 1.2 - k * 0.25, 0.18, 0.5, CYAN if c != CYAN else MAG, NEON, bottom=True)
    INFO.setdefault('totems', []).append([x + OFF[0], y, z + OFF[1]])
