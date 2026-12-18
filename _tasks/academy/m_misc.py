# -*- coding: utf-8 -*-
"""超能核心、天环、花园、绿化、擂台、要实例化的小件"""
from ctx import *


# ====================================================================
#  集结广场中央：超能核心
# ====================================================================
def core():
    g.grp('core')
    y = SUNK
    g.lathe([(6.4, 0), (6.4, 0.35), (6.0, 0.45)], [NAVY, WHITE], 48, y=y)
    g.disc(0, y + 0.45, 0, 6.0, SKYB, 48, WATER, 0.0, r0=3.4)
    g.lathe([(6.46, 0.1), (6.46, 0.2)], CYAN, 48, NEON, y=y)
    g.lathe([(3.4, 0.2), (3.4, 1.0), (2.9, 1.3)], [WHITE, PALE], 32, y=y)
    g.lathe([(3.47, 0.6), (3.47, 0.75)], MAG, 32, NEON, y=y)
    g.lathe([(2.9, 1.3), (2.1, 1.5), (1.5, 2.4), (1.3, 3.4), (1.8, 3.8), (1.8, 4.0), (0.6, 4.1)], [WHITE, WHITE, NAVY, GOLD, WHITE, CYAN], 24,
            [PLAIN, PLAIN, PLAIN, PLAIN, PLAIN, NEON], y=y)
    for k in range(4):
        with g.at(0, y, 0, TAU * k / 4 + math.pi / 4):
            g.sweep([(0, 0.4, 5.6), (0, 2.0, 5.4), (0, 3.6, 4.6), (0, 4.6, 3.5)], [(-0.35, -0.3), (0.35, -0.3), (0.35, 0.3), (-0.35, 0.3)], WHITE, up=(1, 0, 0))
            g.sweep([(0, 0.6, 5.98), (0, 2.1, 5.78), (0, 3.8, 4.92), (0, 4.85, 3.84)], [(-0.12, -0.12), (0.12, -0.12), (0.12, 0.12), (-0.12, 0.12)], CYAN, NEON, up=(1, 0, 0))
            g.sphere(0, 4.8, 3.4, 0.45, GOLD, 12, 8)
    s_disc(0, 0, 6.3, 1.0)
    INFO['core'] = [0, y + 8.6, 0]
    for name, r, w, c in (('core_a', 5.2, 0.5, WHITE), ('core_b', 4.2, 0.4, GOLD), ('core_c', 3.3, 0.34, WHITE)):
        g.grp(name)
        g.ring([(r - w / 2, -w * 0.55), (r + w / 2, -w * 0.55), (r + w / 2, w * 0.55), (r - w / 2, w * 0.55)], c, 64)
        cc = MAG if name == 'core_b' else CYAN
        g.ring([(r - w / 2 - 0.08, -0.1), (r - w / 2, -0.1), (r - w / 2, 0.1), (r - w / 2 - 0.08, 0.1)], cc, 64, kind=NEON)
        g.ring([(r + w / 2, -0.07), (r + w / 2 + 0.08, -0.07), (r + w / 2 + 0.08, 0.07), (r + w / 2, 0.07)], cc, 64, kind=NEON)
        for k in range(6):
            a = TAU * k / 6
            q = w * 0.5 + 0.16      # 比两侧的光带再凸出来一截，别贴着
            g.ring([(r - q, -q), (r + q, -q), (r + q, q), (r - q, q)], NAVY, 4, a - 0.07, a + 0.07, caps=True)
    g.grp('core_x')
    g.loft([(ngon(0, 0, 0.01, 8), -2.1), (ngon(0, 0, 1.25, 8), -0.3), (ngon(0, 0, 1.25, 8), 0.4), (ngon(0, 0, 0.01, 8), 2.4)],
           [hexc('#31b8ff'), hexc('#8ff0ff'), hexc('#d8fbff')], NEON, 2.0)


def halo():
    """钟塔上空的天环（两圈断开的发光环，游戏里慢慢转）"""
    for name, r, w, c, n in (('halo_a', 11.0, 0.9, CYAN, 12), ('halo_b', 14.2, 0.55, MAG, 8)):
        g.grp(name)
        for k in range(n):
            a = TAU * k / n
            b = a + TAU / n * 0.82
            for rr, ww, y0, y1, col, kd in ((r, w, -0.12, 0.12, WHITE, PLAIN), (r + w * 0.5 + 0.14, 0.16, -0.16, 0.16, c, NEON), (r - w * 0.5 - 0.14, 0.16, -0.16, 0.16, c, NEON)):
                g.lathe([(rr + ww / 2, y0), (rr + ww / 2, y1), (rr - ww / 2, y1), (rr - ww / 2, y0), (rr + ww / 2, y0)], col, 9, kd, a0=a, a1=b)
            if k % 3 == 0:
                m = (a + b) / 2
                with g.at(math.cos(m) * r, 0, math.sin(m) * r, -m):
                    g.cbox(0, -0.3, 0, w + 0.8, 0.6, 1.8, NAVY, 0.1, bottom=True)
                    g.box(0, -0.36, 0, w * 0.6, 0.74, 1.0, c, NEON, bottom=True)


# ====================================================================
#  两个小花园
# ====================================================================
def gardens():
    g.grp('props')
    x, z = L.POND
    g.lathe([(7.4, -0.05), (7.4, 0.45), (6.9, 0.55), (6.5, 0.45), (6.5, 0.1)], [WHITE, WHITE, WHITE, PALE], 40, x=x, z=z)
    g.disc(x, 0.25, z, 6.6, SKYB, 40, WATER, 0.0)
    s_ring(x, z, 6.3, 7.5, 0.55)
    s_disc(x, z, 6.3, 0.35)
    g.lathe([(2.2, 0.0), (2.2, 0.7), (1.9, 0.9)], [MIST, WHITE], 24, x=x, z=z)
    g.disc(x, 0.9, z, 1.9, GRASSC, 24, GRASS)
    for k in range(8):
        a = TAU * k / 8 + 0.2
        px, pz = x + 4.4 * math.cos(a), z + 4.4 * math.sin(a)
        g.disc(px, 0.33, pz, 0.6 + 0.2 * (k % 3), hexc('#5cc98a'), 12)
        if k % 2 == 0:
            g.lathe([(0.0, 0.34), (0.34, 0.42), (0.2, 0.75), (0.0, 0.7)], SAKURA, 8, x=px + 0.2, z=pz)
    # 东南：灵田温室拱门
    fx, fz, yaw = L.FARM
    gg = hexc('#49d68c')
    with g.at(fx, 0, fz, yaw):
        g.slab(rrect(-6.4, -3.0, 6.4, 3.4, 1.2), -0.1, 0.10, PAVE2, TILE, 1.0)
        w, hh = 8.0, 7.0
        for s in (-1, 1):
            g.cbox(s * (w / 2 + 0.55), 0, 0, 1.1, hh, 1.4, WHITE, 0.2)
            g.cbox(s * (w / 2 + 0.55), 0, 0, 1.6, 0.9, 1.9, NAVY, 0.15)
            g.box(s * (w / 2 + 0.03), 0.9, 0.5, 0.14, hh - 0.9, 0.4, gg, NEON)
            g.cbox(s * (w / 2 + 2.6), 0, -0.3, 2.2, 1.0, 1.8, WHITE, 0.12)
            g.sphere(s * (w / 2 + 2.6), 1.7, -0.3, 1.15, HEDGE, 14, 9, LEAF, 1.0)
        g.cbox(0, hh, 0, w + 2.6, 1.0, 1.6, WHITE, 0.2, bottom=True)
        g.box(0, hh + 0.4, 0.8, w + 1.6, 0.16, 0.14, gg, NEON, bottom=True)
        for s in (-1, 1):
            with g.at(s * 0.5, hh + 1.0, 0, 0, 0, -s * 0.5):
                g.loft([(rect(-0.2, -0.14, 0.2, 0.14), 0), (rect(-0.8, -0.14, 0.8, 0.14), 1.2), (rect(-0.05, -0.05, 0.05, 0.05), 2.8)], gg)
    d = local(fx, fz, yaw, 0, -8.6)
    with g.at(d[0], 0, d[1]):
        r = 6.6
        g.lathe([(r, -0.05), (r, 1.0), (r - 0.2, 1.1)], WHITE, 20)
        g.lathe([(r + 0.07, 0.5), (r + 0.07, 0.65)], gg, 20, NEON)
        g.sphere(0, 1.0, 0, r - 0.2, hexc('#8fe0c8'), 20, 6, GLASS, 4.0, th0=0.0, th1=math.pi / 2)
        for k in range(10):
            a = TAU * k / 10
            arc = [((r - 0.15) * math.cos(t) * math.cos(a), 1.0 + (r - 0.15) * math.sin(t), (r - 0.15) * math.cos(t) * math.sin(a)) for t in np.linspace(0, math.pi / 2, 8)]
            for p, q in zip(arc[:-1], arc[1:]):
                g.tube(p, q, 0.12, WHITE, 5)
        for t in (0.45, 0.95):
            g.lathe([((r - 0.08) * math.cos(t), 0.95 + (r - 0.1) * math.sin(t)), ((r - 0.08) * math.cos(t), 1.17 + (r - 0.1) * math.sin(t))], WHITE, 20)
    s_disc(d[0], d[1], 6.6, 6.5)
    for s in (-1, 1):
        a = local(fx, fz, yaw, s * 4.6, 0)
        s_box(a[0], a[1], 1.7, 1.9, 7.0, yaw)
        a = local(fx, fz, yaw, s * 6.6, -0.3)
        s_box(a[0], a[1], 2.2, 1.8, 1.6, yaw)


TREES = []       # [x, y, z, 缩放, 转, 种类 0 樱花 1 绿]


def tree(x, z, s=1.0, kind=0, y=0.0, solid=True):
    TREES.append([round(x + OFF[0], 2), y, round(z + OFF[1], 2), round(s * rng.uniform(0.9, 1.12), 3), round(rng.uniform(0, TAU), 3), kind])
    if solid:
        s_disc(x, z, 0.7, y + 5.0)


def tree_bed(x, z, r=1.8, y=0.0):
    g.lathe([(r, -0.05), (r, 0.4), (r - 0.25, 0.45), (r - 0.3, 0.38)], [WHITE, WHITE, PALE], 8, x=x, y=y, z=z)
    g.disc(x, y + 0.38, z, r - 0.28, GRASSC, 8, GRASS)
    s_disc(x, z, r, y + 0.5)


def flower(x, z, y=-0.1):
    iz, ix = int((z - GZ0) / GS), int((x - GX0) / GS)
    if S[iz, ix] > 0 or H[iz, ix] != 0.0:
        return
    if math.hypot(x, z) < 89 and z < 10 or math.hypot(x, z) < 53.5 or abs(x) < 11:
        return
    if abs(abs(x) - L.BLD_POS[0]) < 17 and abs(z - L.BLD_POS[1]) < 21:
        return
    if abs(z - (39.5 + (abs(x) - 33) * 0.55)) < 4.8:
        return
    for (fx, fz) in (L.POND, L.FARM[:2]):
        if math.hypot(x - fx, z - fz) < 11.5:
            return
    c = rng.choice([SAKURA, hexc('#fff3a8'), WHITE, hexc('#c7b4ff')])
    for k in range(4):
        dx, dz = rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6)
        h = rng.uniform(0.25, 0.45)
        g.box(x + dx, y, z + dz, 0.06, h, 0.06, HEDGE, skip='t')
        g.lathe([(0.0, h), (0.17, h + 0.08), (0.0, h + 0.13)], c, 6, x=x + dx, y=y, z=z + dz)


def scenery():
    g.grp('props')
    # 广场外圈（半径 33 ~ 45 的走道）：南半圈八盏灯，十二张长椅沿走道中线；40 来人也铺得开
    for a in (120, 137, 153, 167, 193, 207, 223, 240):
        x, z = ang_pt(a, 50.4)
        lamp(x, z, 0, -math.radians(a))
        s_disc(x, z, 0.35, 4.0)
    for a in (28.5, 53.5, 80, 128, 145, 160, 200, 215, 232, 280, 306.5, 331.5):
        x, z = ang_pt(a, 43.2)
        bench(x, z, math.radians(180 - a))
    for s in (-1, 1):
        # 引道两边的樱花大道（真树坛）
        for (x, z, k) in ((20.0, 57.5, 1.1), (24.5, 65.0, 1.0), (21.5, 73.0, 1.1), (21.5, 81.5, 1.0), (31.0, 75.0, 0.95)):
            tree(s * x, z, k, 0)
            tree_bed(s * x, z, 1.7)
        # 门外侧、楼背后、花园里的树
        for (x, z, k, kd) in ((76, 41, 1.1, 0), (93, 47, 1.0, 1), (91, 70, 1.0, 0), (74, 78, 0.95, 1), (46, 79, 0.9, 0),
                              (92, 8, 1.0, 0), (92, 28, 0.9, 1), (91, -44, 1.05, 0), (88, -62, 1.1, 1), (80, -78, 1.0, 0), (66, -92, 1.0, 1), (46, -104, 0.95, 0),
                              (84, -100, 0.95, 1), (14.5, -93, 0.95, 0), (14.5, -100.5, 0.9, 0), (28, -98, 0.95, 0)):
            tree(s * x, z, k, kd)
        with shift(0, L.NZ):
            for (x, z, k, kd) in ((16, -60, 0.85, 0), (34, -60.5, 0.9, 0), (56, -61, 1.0, 1), (58.5, -80, 1.0, 0), (43, -88, 1.0, 1), (26.5, -92, 0.9, 1)):
                tree(s * x, z, k, kd, PY)
            for x in (13.5, 19.5, 31.5, 38, 48, 57):
                lamp(s * x, -58.4, PY)
                s_disc(s * x, -58.4, 0.35, PY + 4)
        for (x, z, w, d, yw) in ((12.6, 57.6, 4.2, 1.2, 0.0), (40.0, 36.5, 5.0, 1.2, s * 0.78)):
            planter(s * x, z, w, d, yw)
            s_box(s * x, z, w, d, 1.2, yw)
        for (x, z) in ((58, 5.2), (79, 1.6), (86, -19.5), (90.5, -38)):
            lamp(s * x, z)
            s_disc(s * x, z, 0.35, 4.0)
        for k in range(60):
            flower(s * rng.uniform(34, 98), rng.uniform(36, 82))
        for k in range(30):
            flower(s * rng.uniform(12, 86), rng.uniform(-114, -70))
    x, z = L.POND
    tree(x, z, 1.25, 0, 0.9, solid=False)
    for a in (110, 170, 240, 300):
        px, pz = ang_pt(a, 12.8, x, z)
        tree(px, pz, 0.9, 0)
    bench(x + 5.6, z + 8.0, math.pi * 0.8)
    bench(x + 9.0, z - 5.0, -math.pi * 0.45)
    # 擂台那两块草地上的树
    for s in (-1, 1):
        for k in range(18):
            a = TAU * k / 18
            px = s * L.ARENA_CX + 46.0 * math.cos(a)
            pz = L.ARENA_CZ + 50.0 * math.sin(a)
            dx, dz = abs(px - s * L.ARENA_CX), abs(pz - L.ARENA_CZ)
            if abs(px) < 108 or max(dx, dz, (dx + dz) * 0.7071) < 44.0 or (dx < 10 and pz > 0):
                continue
            TREES.append([round(px, 2), 0, round(pz, 2), round(rng.uniform(0.9, 1.2), 2), round(rng.uniform(0, 6), 2), k % 2])


# ====================================================================
#  擂台（形状同 hub_arena.gd 的高度表）
# ====================================================================
POSTS = []


def fence(a, b, y, c):
    a, b = np.asarray(a), np.asarray(b)
    l = np.linalg.norm(b - a)
    if l < 0.5:
        return
    p = [(a[0], y, a[1]), (b[0], y, b[1])]
    g.sweep(p, [(-0.14, 0.0), (0.14, 0.0), (0.14, 0.35), (-0.14, 0.35)], NAVY)
    g.sweep(p, [(-0.05, 0.35), (0.05, 0.35), (0.05, 1.25), (-0.05, 1.25)], hexc('#a7d8ff'), GLASS, 4.0)
    g.sweep(p, [(-0.14, 1.25), (0.14, 1.25), (0.14, 1.4), (-0.14, 1.4)], WHITE)
    g.sweep(p, [(-0.2, 0.42), (0.2, 0.42), (0.2, 0.52), (-0.2, 0.52)], c, NEON)
    n = max(1, int(l / 4))
    for k in range(n + 1):
        q = a + (b - a) * k / n
        if min([math.dist(q, o) for o in POSTS] + [9.0]) > 0.5:      # 拐角两段栏杆共用一根柱子
            POSTS.append((q[0], q[1]))
            g.box(q[0], y, q[1], 0.34, 1.55, 0.34, WHITE)


def arenas():
    g.grp('arena')
    R, HH, CZ = L.ARENA_R, L.ARENA_H, L.ARENA_CZ
    for s in (-1, 1):
        cx = s * L.ARENA_CX
        c, c2 = (CYAN, COBALT) if s < 0 else (MAG, VIO)
        o = octo(cx, CZ, R)
        g.loft([(o, -0.1), (o, 0.8)], NAVY)
        g.loft([(o, 0.8), (o, HH - 0.5)], WHITE, PANEL, 3.0)
        g.loft([(inset(o, -0.2), HH - 0.5), (inset(o, -0.2), HH + 0.07)], PALE)
        g.loft([(inset(o, -0.26), HH - 0.34), (inset(o, -0.26), HH - 0.18)], c, NEON)
        g.cap(inset(o, -0.2), HH + 0.07, PALE, TILE, 2.0, holes=[octo(cx, CZ, 34.0)])
        a, b = octo(cx, CZ, 34.6), octo(cx, CZ, 34.2)
        for k in range(8):
            j = (k + 1) % 8
            g.add([(a[k][0], HH + 0.14, a[k][1]), (a[j][0], HH + 0.14, a[j][1]), (b[j][0], HH + 0.14, b[j][1]), (b[k][0], HH + 0.14, b[k][1])],
                  [(0, 1, 0)] * 4, [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 2, 0, 2, 3], c, NEON)
        f = octo(cx, CZ, 38.9)
        inward = 4 if s > 0 else 0     # 边 k（顶点 k → k+1）的外法线朝 45° × k；朝中心那条边
        for k in range(8):
            p, q = np.asarray(f[k]), np.asarray(f[(k + 1) % 8])
            segs = [(p, q)]
            if k == inward or k == 2:
                d = (q - p) / np.linalg.norm(q - p)
                m = (p + q) / 2
                segs = [(p, m - d * 6.0), (m + d * 6.0, q)]
            for a0, b0 in segs:
                fence(a0, b0, HH, c)
        for k in range(8):
            px, pz = f[k]
            with g.at(px, HH, pz, math.pi / 2 - (math.pi / 4 * k - math.pi / 8)):
                g.cbox(0, 0, 0, 2.0, 0.8, 2.0, NAVY, 0.15)
                g.loft([(ngon(0, 0, 0.9, 6), 0.8), (ngon(0, 0, 0.5, 6), 7.5)], WHITE, PANEL, 1.2, cap=PALE)
                for m in range(3):
                    h = ngon(0, 0, 0.96 - m * 0.1, 6)
                    g.loft([(h, 2.0 + m * 1.9), (h, 2.3 + m * 1.9)], c if m % 2 == 0 else c2, NEON, cap=c, bottom=True)
                g.loft([(ngon(0, 0, 0.1, 4), 8.0), (ngon(0, 0, 0.85, 4), 8.9), (ngon(0, 0, 0.02, 4), 10.4)], [c, mix(c, WHITE, 0.4)], NEON)
        for k in range(5):
            hk = HH - 0.5 * (k + 1)
            xm = cx - s * (R + 2.0 * k + 1.0)
            y0 = hk - 0.5 if k < 4 else -0.1
            g.box(xm, y0, CZ, 2.0, hk - y0, 8.2, WHITE if k % 2 else PAVE)
            g.box(xm - s * 0.98, hk - 0.2, CZ, 0.16, 0.1, 8.2, c, NEON)
            zm = CZ + R + 2.0 * k + 1.0
            g.box(cx, y0, zm, 8.2, hk - y0, 2.0, WHITE if k % 2 else PAVE)
            g.box(cx, hk - 0.2, zm + 0.98, 8.2, 0.1, 0.16, c, NEON)
            for e in (-1, 1):
                g.cbox(xm, -0.1, CZ + e * 5.0, 2.0, hk + 1.3, 1.8, PALE, 0.1)
                g.cbox(cx + e * 5.0, -0.1, zm, 1.8, hk + 1.3, 2.0, PALE, 0.1)
        px = cx + s * 41.5
        with g.at(px, 0, CZ, -s * math.pi / 2):
            for e in (-1, 1):
                g.cbox(e * 14, -0.1, 0, 3.4, 18.0, 3.0, WHITE, 0.4)
                g.cbox(e * 14, -0.1, 0, 4.4, 4.0, 4.0, NAVY, 0.3)
                g.box(e * 14, 5.0, 0, 3.5, 0.3, 3.1, c, NEON, skip='t')
                g.box(e * 14, 14.0, 0, 3.5, 0.3, 3.1, c2, NEON, skip='t')
                g.loft([(ngon(e * 14, 0, 2.2, 4, math.pi / 4), 17.9), (ngon(e * 14, 0, 0.1, 4, math.pi / 4), 22.0)], NAVY)
            g.cbox(0, 8.2, 0, 25.0, 9.2, 1.2, INK, 0.2, bottom=True)
            g.frame([(-12.5, 8.2), (12.5, 8.2), (12.5, 17.4), (-12.5, 17.4)], 0.35, 0.6, 0.85, c)
        INFO.setdefault('arena_screens', []).append(dict(pos=[px - s * 0.85, 12.8, CZ], yaw=-s * math.pi / 2, w=23.6, h=8.0, side=s))


# ====================================================================
#  要实例化的小件：树、云、远城、无人机、飞艇、浮岛
# ====================================================================
def instanced():
    # 树：树冠用白（游戏里按实例色染成樱粉 / 嫩绿），树干 kind = PLAIN
    g.grp('tree')
    g.tube((0, -0.2, 0), (0.12, 1.5, 0.05), 0.34, BARK, 8, r1=0.26)
    g.tube((0.12, 1.5, 0.05), (-0.1, 2.9, 0.1), 0.26, BARK, 8, r1=0.18)
    for ex, ey, ez in ((1.2, 3.6, 0.3), (-1.2, 3.7, -0.4), (0.1, 3.9, 1.1), (0.0, 4.2, -1.0)):
        g.tube((0.0, 2.3, 0.06), (ex, ey, ez), 0.16, BARK, 6, r1=0.07)
    for k, (x, y, z, r, sh) in enumerate(((0.0, 4.6, 0.0, 1.75, 1.0), (1.45, 4.0, 0.35, 1.25, 0.96), (-1.4, 4.1, -0.45, 1.3, 1.0), (0.2, 4.1, 1.45, 1.2, 0.98), (-0.1, 4.3, -1.4, 1.25, 0.97),
                                          (0.9, 5.2, -0.6, 1.1, 1.0), (-0.8, 5.3, 0.6, 1.1, 1.0), (-1.2, 3.5, 1.1, 0.8, 0.95), (1.3, 3.4, -1.0, 0.8, 0.95))):
        blob(x, y, z, r, (sh, sh, sh), 0.82, 11, 7, 0.16, 11 + k, LEAF, 0.0)
    for v in range(2):
        g.grp('cloud%d' % v)
        rr = random.Random(50 + v)
        for k in range(9):
            t = k / 8 - 0.5
            r = 0.62 * (1 - abs(t) * 1.1) + rr.uniform(0.06, 0.2)
            blob(t * 2.6 + rr.uniform(-0.1, 0.1), r * 0.55 + rr.uniform(0, 0.12), rr.uniform(-0.35, 0.35), r, WHITE, 0.8, 12, 8, 0.10, 100 * v + k, PLAIN)
    g.grp('drone')
    g.sphere(0, 0, 0, 0.5, WHITE, 16, 10, sy=0.72)
    g.sphere(0, 0.02, 0.3, 0.3, INK, 12, 8)
    g.sphere(0, 0.04, 0.5, 0.13, CYAN, 10, 6, NEON)
    g.lathe([(0.8, -0.05), (0.8, 0.05)], NAVY, 20)
    g.disc(0, 0.06, 0, 0.8, NAVY, 20, r0=0.62)
    g.disc(0, -0.06, 0, 0.8, NAVY, 20, r0=0.62, up=False)
    g.lathe([(0.83, -0.03), (0.83, 0.03)], CYAN, 20, NEON)
    for s in (-1, 1):
        g.box(s * 0.2, 0.3, -0.1, 0.05, 0.4, 0.05, WHITE)
        g.sphere(s * 0.2, 0.74, -0.1, 0.07, MAG, 8, 6, NEON)
    g.grp('blimp')
    P = [(0.01, -8.0), (1.1, -7.4), (2.0, -5.8), (2.6, -3.2), (2.8, 0.0), (2.6, 3.0), (1.9, 5.6), (0.9, 7.6), (0.01, 8.4)]
    for (r0, x0), (r1, x1), col in zip(P[:-1], P[1:], (NAVY, COBALT, WHITE, WHITE, WHITE, WHITE, COBALT, NAVY)):
        g.tube((x0, 0, 0), (x1, 0, 0), r0, col, 24, r1=r1)
    for a in range(4):
        with g.at(-6.6, 0, 0, 0, TAU * a / 4 + math.pi / 4):
            g.box(0, 1.2, 0, 2.2, 1.9, 0.14, MAG if a % 2 else NAVY)
    g.cbox(0.4, -3.7, 0, 4.2, 1.1, 1.5, WHITE, 0.3, bottom=True)
    g.box(0.4, -3.2, 0, 4.3, 0.4, 1.6, GLASSC, WIN, 4.0, cell=(0.5, 0.4), skip='t')
    for s in (-1, 1):
        g.cbox(0.2, -1.9, s * 2.62, 8.6, 3.4, 0.3, INK, 0.08, bottom=True)
        g.tube((-2.0, -3.0, s * 0.8), (-2.0, -3.0, s * 1.9), 0.1, STEEL, 6)
        g.tube((-2.6, -3.0, s * 1.9), (-1.4, -3.0, s * 1.9), 0.4, NAVY, 10)
    # 背景浮岛：石头 + 草 + 小亭
    g.grp('islet')
    rr = random.Random(9)
    base = [(9.0 * (1 + 0.16 * math.sin(3 * a + 1) + rr.uniform(-0.05, 0.05)) * math.cos(a), 7.6 * (1 + 0.12 * math.sin(2 * a)) * math.sin(a)) for a in np.linspace(0, TAU, 28, endpoint=False)]
    sc = lambda k: [(p[0] * k, p[1] * k) for p in base]
    g.loft([(sc(0.06), -14), (sc(0.45), -8), (sc(0.85), -3), (base, -0.6), (base, 0)], [mul(ROCKC, 0.75), mul(ROCKC, 0.85), ROCKC, GRASSC], [ROCK, ROCK, ROCK, PLAIN], cap=GRASSC, cap_kind=GRASS)
    for k in range(6):
        a = TAU * k / 6
        g.cyl(2.6 * math.cos(a) - 1.0, 0, 2.6 * math.sin(a), 0.2, 3.2, WHITE, 8)
    g.lathe([(3.6, 3.2), (3.6, 3.5), (0.2, 5.6), (0.0, 7.0)], [WHITE, NAVY, GOLD], 16, [PLAIN, ROOF, PLAIN], x=-1.0)
    g.lathe([(3.68, 3.3), (3.68, 3.42)], CYAN, 16, NEON, x=-1.0)
