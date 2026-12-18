# -*- coding: utf-8 -*-
"""六座超能传送门（局部坐标：门在原点、朝 +z，门心离地 GATE_C）：统一的六角阵台 + 双层光环，每座再套上目的地的地标"""
from ctx import *


def gate_common(c, c2):
    GY = L.GATE_Y
    hexo = ngon(0, 0, 8.0, 6, 0)
    g.loft([(hexo, -0.1), (hexo, 0.22)], NAVY)
    g.cap(hexo, 0.22, PALE, TILE, 1.2)
    g.loft([(inset(hexo, -0.06), 0.06), (inset(hexo, -0.06), 0.15)], c, NEON)
    hexi = ngon(0, 0, 6.9, 6, 0)
    g.loft([(hexi, 0.22), (hexi, GY - 0.06), (inset(hexi, 0.08), GY)], WHITE)
    g.cap(inset(hexi, 0.08), GY, PAVE, TILE, 1.2)
    a, b = ngon(0, 0, 6.2, 6, 0), ngon(0, 0, 6.0, 6, 0)
    for k in range(6):
        j = (k + 1) % 6
        g.add([(a[k][0], GY + 0.07, a[k][1]), (a[j][0], GY + 0.07, a[j][1]), (b[j][0], GY + 0.07, b[j][1]), (b[k][0], GY + 0.07, b[k][1])],
              [(0, 1, 0)] * 4, [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 2, 0, 2, 3], c, NEON)
    ro, ri, cy = L.GATE_RO, L.GATE_RI, L.GATE_C
    th = math.asin((cy - GY + 0.1) / ((ro + ri) / 2))
    a0, a1 = -th, math.pi + th
    g.ring([(ri + 0.12, -0.55), (ro - 0.2, -0.75), (ro, -0.45), (ro, 0.45), (ro - 0.2, 0.75), (ri + 0.12, 0.55)], WHITE, 64, a0, a1, y=cy)
    g.ring([(ri, -0.32), (ri + 0.16, -0.36), (ri + 0.16, 0.36), (ri, 0.32)], c, 64, a0, a1, y=cy, kind=NEON)
    nseg = 9
    for k in range(nseg):
        m = a0 + (a1 - a0) * (k + 0.5) / nseg
        hw = (a1 - a0) / nseg * 0.30
        g.ring([(ri + 0.3, -0.86), (ro + 0.14, -0.8), (ro + 0.3, -0.4), (ro + 0.3, 0.4), (ro + 0.14, 0.8), (ri + 0.3, 0.86)], NAVY, 6, m - hw, m + hw, y=cy, caps=True)
        for f in (1, -1):
            g.ring([(ri + 0.48, f * 0.80), (ro - 0.1, f * 0.78), (ro - 0.1, f * 0.96), (ri + 0.48, f * 0.98)], c if k % 2 == 0 else c2, 4, m - hw * 0.55, m + hw * 0.55, y=cy, kind=NEON, caps=True)
    for s in (-1, 1):
        x = s * (math.cos(th) * (ro + ri) / 2 + 0.2)
        g.cbox(x, GY, 0, 2.4, 1.5, 2.6, WHITE, 0.25)
        g.cbox(x, GY, 0, 2.8, 0.5, 3.0, NAVY, 0.15)
        g.box(x, GY + 0.95, 0, 2.5, 0.16, 2.7, c, NEON, skip='t')


def crystal(x, y, z, r, h, c, lean=(0, 0)):
    with g.at(x, y, z, 0, lean[0], lean[1]):
        g.loft([(ngon(0, 0, r * 0.7, 6, 0.2), 0), (ngon(0, 0, r, 6, 0.2), h * 0.62), (ngon(0, 0, 0.01, 6, 0.2), h)], [c, mix(c, WHITE, 0.35)])


def gate_arena(c, c2):
    """斗法场：两柄插地巨剑 + 紫晶簇 + 金冠"""
    for s in (-1, 1):
        with g.at(s * 8.3, 0.0, -0.6, 0, 0, -s * 0.10):
            for zz, sg in ((0.3, 1), (-0.3, -1)):
                for e in (-1, 1):
                    n = np.array([e * 0.3, 0, sg * 1.05])
                    n /= np.linalg.norm(n)
                    g.add([(0, -0.1, zz), (e * 1.05, -0.1, 0), (e * 1.05, 8.6, 0), (0, 8.6, zz)], [tuple(n)] * 4, [(0, 0), (1, 0), (1, 9), (0, 9)], [0, 1, 2, 0, 2, 3],
                          hexc('#eeebff') if e > 0 else hexc('#b9b2f2'))
            g.box(0, 0.5, 0, 0.26, 7.4, 0.74, c, NEON)
            g.cbox(0, 8.5, 0, 4.4, 0.8, 0.9, GOLD, 0.25, bottom=True)
            g.sphere(0, 8.9, 0.45, 0.5, c2, 12, 8, NEON)
            for e in (-1, 1):
                g.loft([(rect(e * 2.1 - 0.35, -0.35, e * 2.1 + 0.35, 0.35), 8.4), (rect(e * 2.5 - 0.1, -0.1, e * 2.5 + 0.1, 0.1), 10.4)], GOLD, cap=GOLD)
            g.cyl(0, 9.3, 0, 0.36, 2.8, DEEP, 10)
            for k in range(4):
                g.lathe([(0.42, 0), (0.42, 0.22)], GOLD, 10, y=9.5 + k * 0.65)
            g.sphere(0, 12.5, 0, 0.62, GOLD, 12, 8)
        for k, (dx, dz, r, h, l) in enumerate(((1.6, 1.8, 0.75, 3.2, 0.25), (0.4, 2.6, 0.5, 2.0, 0.35), (2.2, -1.4, 0.6, 2.6, 0.2), (-0.2, -2.2, 0.45, 1.8, -0.2))):
            crystal(s * (8.0 + dx * 0.6), 0.0, dz, r, h, c if k % 2 == 0 else mix(c, c2, 0.5), (0.1 * (1 if dz > 0 else -1), -s * l))
    for (a, h) in ((90, 3.4), (72, 2.4), (108, 2.4), (56, 1.6), (124, 1.6)):
        t = math.radians(a)
        with g.at(math.cos(t) * 6.4, L.GATE_C + math.sin(t) * 6.4, 0, 0, 0, t - math.pi / 2):
            g.loft([(ngon(0, 0, 0.6, 4, 0), 0), (ngon(0, 0, 0.75, 4, 0), h * 0.35), (ngon(0, 0, 0.01, 4, 0), h)], [GOLD, mix(GOLD, WHITE, 0.3)])
    g.sphere(0, L.GATE_C + 6.3, 0.75, 0.7, c2, 12, 8, NEON)


def deco_tower(x, z, w, h, col, c, seed):
    """纽约装饰艺术风的小摩天楼：一层层收分"""
    y = 0.0
    for kw, kh in ((1.0, 0.42), (0.8, 0.26), (0.6, 0.18), (0.4, 0.14)):
        ww, hh = w * kw, h * kh
        g.box(x, y, z, ww, hh, ww, col, WIN, 6.0 + seed, cell=(0.62, 0.8), top=PALE)
        for sx in (-1, 1):
            for sz in (-1, 1):
                g.box(x + sx * ww * 0.45, y, z + sz * ww * 0.45, ww * 0.18, hh + 0.3, ww * 0.18, mul(col, 1.1))
        g.box(x, y + hh - 0.12, z, ww * 1.08 + 0.2, 0.3, ww * 1.08 + 0.2, GOLD, bottom=True)
        y += hh
    for k in range(4):
        r = w * (0.2 - 0.045 * k)
        g.lathe([(r, 0), (r * 0.82, 0.55)], PALE if k % 2 else GOLD, 12, x=x, y=y + 0.2 + k * 0.55, z=z)
        g.disc(x, y + 0.75 + k * 0.55, z, r * 0.82, GOLD, 12)
        g.lathe([(r * 1.05, 0.1), (r * 1.05, 0.22)], c, 12, NEON, x=x, y=y + 0.25 + k * 0.55, z=z)
    g.tube((x, y + 2.2, z), (x, y + 5.2, z), 0.16, GOLD, 6, r1=0.03)


def gate_ny(c, c2):
    deco_tower(-8.3, -0.4, 3.2, 12.5, hexc('#cfd8ee'), c, 1)
    deco_tower(8.3, -0.4, 3.0, 10.0, hexc('#f0dfc4'), c2, 2)
    deco_tower(11.6, -2.8, 2.0, 6.8, hexc('#cfc8f2'), c, 3)
    deco_tower(-11.8, -2.8, 2.2, 8.0, hexc('#b8cdf0'), c, 1)
    GR = hexc('#6fd9b8')
    g.ring([(6.2, -0.95), (6.95, -0.95), (6.95, 0.95), (6.2, 0.95)], GR, 24, math.radians(46), math.radians(134), y=L.GATE_C, caps=True)
    for k in range(7):
        t = math.radians(51 + 13 * k)
        with g.at(math.cos(t) * 6.8, L.GATE_C + math.sin(t) * 6.8, 0, 0, 0, t - math.pi / 2):
            h = 2.6 + 1.4 * math.sin(math.pi * (k + 0.5) / 7)
            g.loft([(rect(-0.36, -0.4, 0.36, 0.4), 0), (rect(-0.02, -0.02, 0.02, 0.02), h)], GR)
    for k in range(6):
        a = TAU * k / 6 + math.pi / 6
        with g.at(6.98 * math.sin(a), 0.22, 6.98 * math.cos(a), a):
            for m in range(10):
                g.box(-2.7 + m * 0.6, 0.02, 0, 0.6, 0.2, 0.2, YEL if m % 2 else INK)


def gate_shibuya(c, c2):
    # 右：109 那样的圆柱楼
    with g.at(8.4, 0, -0.6):
        g.lathe([(2.0, 0), (2.0, 12.2)], hexc('#eef2fb'), 28, PANEL, 1.4)
        g.lathe([(2.1, 2.4), (2.1, 3.0)], c, 28, NEON)
        for k in range(5):
            g.lathe([(2.08, 4.2 + k * 1.5), (2.08, 5.1 + k * 1.5)], hexc('#4f78d8'), 28, WIN, 4.0, cell=(0.7, 0.9))
        g.lathe([(2.2, 12.2), (2.2, 13.0), (1.7, 13.0)], [WHITE, MIST], 28)
        g.lathe([(2.28, 12.45), (2.28, 12.7)], c, 28, NEON)
        g.disc(0, 13.0, 0, 1.7, MIST, 28)
        g.cbox(0, 13.0, 0.2, 3.4, 2.4, 0.5, INK, 0.1)
        g.box(0, 13.3, 0.5, 3.0, 1.8, 0.1, c, SCREEN, 5.0)
    # 左：一摞广告牌的窄楼
    with g.at(-8.4, 0, -0.6):
        g.cbox(0, 0, -0.4, 3.2, 10.6, 2.4, hexc('#e6eaf8'), 0.15, PANEL, 1.2)
        for k, (w, h, y, cc, e) in enumerate(((3.6, 2.2, 1.6, c2, 1.0), (3.0, 1.6, 4.1, YEL, 2.0), (3.8, 2.4, 6.1, c, 3.0), (2.6, 1.4, 8.9, MINT, 4.0))):
            g.cbox((k % 2 - 0.5) * 0.4, y, 0.95, w, h, 0.4, INK, 0.08, bottom=True)
            g.box((k % 2 - 0.5) * 0.4, y + 0.14, 1.16, w - 0.3, h - 0.28, 0.1, cc, SCREEN, e)
        g.cbox(1.9, 2.0, 0.4, 0.5, 6.6, 1.2, INK, 0.08, bottom=True)
        g.box(2.18, 2.2, 0.4, 0.1, 6.2, 0.9, MAG, NEON)
        g.tube((-0.8, 10.6, -0.4), (-0.8, 13.6, -0.4), 0.07, STEEL, 6)
        g.sphere(-0.8, 13.6, -0.4, 0.16, RED, 8, 6, NEON)
    GY = L.GATE_Y
    for ang in (0.0, math.pi / 4, -math.pi / 4):
        with g.at(0, GY + (0.14 if ang else 0.07), 3.1, ang):
            for k in range(7):
                x = -2.4 + k * 0.8
                if ang != 0.0 and abs(x) < 1.0:
                    continue
                g.add([(x - 0.22, 0, -1.5), (x + 0.22, 0, -1.5), (x + 0.22, 0, 1.5), (x - 0.22, 0, 1.5)], [(0, 1, 0)] * 4, [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 2, 0, 2, 3],
                      hexc('#ff9cc9') if ang else hexc('#9fb4dc'))
    g.ring([(6.8, -0.12), (7.0, -0.12), (7.0, 0.12), (6.8, 0.12)], c2, 24, math.radians(40), math.radians(140), y=L.GATE_C, kind=NEON, caps=True)
    g.ring([(7.25, -0.1), (7.4, -0.1), (7.4, 0.1), (7.25, 0.1)], c, 20, math.radians(55), math.radians(125), y=L.GATE_C, kind=NEON, caps=True)


def gate_tokyo(c, c2):
    """东京铁塔：四条腿骑在环上"""
    RD = hexc('#ff4b2f')
    WH = hexc('#fff3ec')
    lv = [(0.0, 7.6, 3.4), (5.0, 6.4, 2.6), (8.6, 4.9, 2.0), (12.2, 2.4, 1.5), (16.5, 1.15, 0.85), (22.0, 0.42, 0.36)]

    def at(y):
        for (y0, x0, z0), (y1, x1, z1) in zip(lv[:-1], lv[1:]):
            if y <= y1:
                t = (y - y0) / (y1 - y0)
                return x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
        return lv[-1][1:]
    step = [0, 2.5, 5.0, 6.8, 8.6, 10.4, 12.2, 13.7, 15.1, 16.5, 18.4, 20.2, 22.0]
    for k, (y0, y1) in enumerate(zip(step[:-1], step[1:])):
        a, b = at(y0), at(y1)
        col = RD if (k // 2) % 2 == 0 else WH
        r = 0.38 if y0 < 12 else 0.22
        for sx in (-1, 1):
            for sz in (-1, 1):
                g.tube((sx * a[0], y0, sz * a[1]), (sx * b[0], y1, sz * b[1]), r, col, 6)
            g.tube((sx * a[0], y0, -a[1]), (sx * b[0], y1, b[1]), 0.13, col, 5)
            g.tube((sx * a[0], y0, a[1]), (sx * b[0], y1, -b[1]), 0.13, col, 5)
            g.tube((sx * b[0], y1, -b[1]), (sx * b[0], y1, b[1]), 0.14, col, 5)
        if y0 >= 12:
            for sz in (-1, 1):
                g.tube((-a[0], y0, sz * a[1]), (b[0], y1, sz * b[1]), 0.1, col, 5)
                g.tube((a[0], y0, sz * a[1]), (-b[0], y1, sz * b[1]), 0.1, col, 5)
                g.tube((-b[0], y1, sz * b[1]), (b[0], y1, sz * b[1]), 0.11, col, 5)
    for y, w, h in ((12.2, 2.9, 1.5), (16.5, 1.6, 0.9)):
        g.cbox(0, y, 0, w * 2, 0.3, w * 1.5, WH, 0.1, bottom=True)
        g.box(0, y + 0.3, 0, w * 1.86, h - 0.5, w * 1.36, hexc('#4f78d8'), WIN, 4.0, cell=(0.5, 0.8))
        g.cbox(0, y + h - 0.2, 0, w * 2, 0.35, w * 1.5, RD, 0.1, bottom=True)
        g.box(0, y + 0.1, 0, w * 2.06, 0.12, w * 1.56, hexc('#ffd9a0'), NEON, skip='t')
    g.tube((0, 22.0, 0), (0, 25.6, 0), 0.2, WH, 8, r1=0.05)
    g.sphere(0, 25.6, 0, 0.24, RED, 8, 6, NEON)
    for sx in (-1, 1):
        for sz in (-1, 1):
            g.cbox(sx * 7.6, -0.05, sz * 3.4, 1.8, 1.0, 1.8, WH, 0.15)
            g.box(sx * 7.6, 0.5, sz * 3.4, 1.9, 0.12, 1.9, c, NEON, skip='t')


def gate_sf(c, c2):
    """金门大桥：门立在桥塔里，脚下就是桥面，主缆从塔顶垂到阵台前后"""
    OR = hexc('#f0562a')
    OD = hexc('#d8431c')
    hT = 17.5
    for s in (-1, 1):
        x = s * 7.4
        for y0, y1, w, d in ((0, 6.2, 1.9, 1.7), (6.2, 12.0, 1.6, 1.45), (12.0, hT, 1.35, 1.25)):
            g.cbox(x, y0, 0, w, y1 - y0, d, OR, 0.18, bottom=True)
            for e in (-1, 1):
                g.box(x + e * w * 0.26, y0 + 0.4, 0, w * 0.16, y1 - y0 - 0.8, d + 0.16, OD)
        g.cbox(x, hT, 0, 1.8, 0.5, 1.7, OR, 0.12)
        g.box(x, hT + 0.5, 0, 0.9, 0.5, 0.9, OD)
        g.sphere(x, hT + 1.25, 0, 0.26, RED, 8, 6, NEON)
        g.cbox(x, 0, 0, 3.0, 0.9, 2.8, hexc('#c9cfdf'), 0.2)
        for sz in (-1, 1):
            pts = []
            for t in np.linspace(0, 1, 13):
                pts.append((x, hT + 0.4 - (hT - 1.2) * (1 - (1 - t) ** 1.9), sz * (0.6 + 7.4 * t)))
            for a, b in zip(pts[:-1], pts[1:]):
                g.tube(a, b, 0.15, OR, 6)
            for p in pts[1:-1]:
                g.tube(p, (x, 0.7, p[2]), 0.05, OR, 4)
            g.box(x, 0.15, sz * 4.3, 0.2, 0.9, 7.0, OR)
            g.box(x, 1.05, sz * 4.3, 0.34, 0.14, 7.0, OD, bottom=True)
            g.cbox(x, -0.05, sz * 8.0, 1.0, 1.4, 1.0, hexc('#c9cfdf'), 0.15)
            g.sphere(x, 1.6, sz * 8.0, 0.3, hexc('#fff0c0'), 10, 8, NEON)
    for y, hh in ((11.9, 1.5), (15.6, 1.3)):
        g.cbox(0, y, 0, 13.6, hh, 1.1, OR, 0.15, bottom=True)
        for k in range(9):
            g.box(-5.6 + k * 1.4, y + 0.2, 0, 0.5, hh - 0.4, 1.26, OD, bottom=True)
        for s in (-1, 1):
            g.box(s * 6.0, y - 0.7, 0, 1.4, 0.7, 1.0, OR, bottom=True)
            g.box(s * 6.4, y - 1.3, 0, 0.7, 0.6, 0.9, OR, bottom=True)
    GY = L.GATE_Y
    for k in range(4):
        z = 1.0 + k * 1.2
        g.add([(-0.14, GY + 0.14, z), (0.14, GY + 0.14, z), (0.14, GY + 0.14, z + 0.8), (-0.14, GY + 0.14, z + 0.8)], [(0, 1, 0)] * 4,
              [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 2, 0, 2, 3], YEL)


def hex_frame(r, w, d, col, kind, y, z, a0):
    """竖着的六角框"""
    o = [(p[0], p[1] + y) for p in ngon(0, 0, r, 6, a0)]
    inn = inset(o, w)
    for k in range(6):
        j = (k + 1) % 6
        for f in (1, -1):
            zz = z + f * d / 2
            g.add([(o[k][0], o[k][1], zz), (o[j][0], o[j][1], zz), (inn[j][0], inn[j][1], zz), (inn[k][0], inn[k][1], zz)], [(0, 0, f)] * 4,
                  [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 2, 0, 2, 3], col, kind)
        for p, q, sg in ((o[k], o[j], 1), (inn[k], inn[j], -1)):
            m = (np.add(p, q) / 2 - (0, y))
            m = m / np.linalg.norm(m) * sg
            g.add([(p[0], p[1], z - d / 2), (q[0], q[1], z - d / 2), (q[0], q[1], z + d / 2), (p[0], p[1], z + d / 2)], [(m[0], m[1], 0)] * 4,
                  [(0, 0), (1, 0), (1, 1), (0, 1)], [0, 1, 2, 0, 2, 3], col, kind)


def gate_sim(c, c2):
    """试炼模拟舱：环后面两层六角框、两侧扫描塔、悬空的线框方块"""
    cy = L.GATE_C + 0.2
    q = 0.0
    hex_frame(8.2, 0.55, 0.5, WHITE, PLAIN, cy, -1.4, q)
    hex_frame(8.34, 0.16, 0.7, c, NEON, cy, -1.4, q)
    hex_frame(9.6, 0.4, 0.4, NAVY, PLAIN, cy, -2.8, q)
    hex_frame(9.74, 0.14, 0.56, c2, NEON, cy, -2.8, q)
    for s in (-1, 1):
        with g.at(s * 8.7, 0, 1.4):
            g.loft([(ngon(0, 0, 1.5, 6), 0), (ngon(0, 0, 1.5, 6), 0.8), (ngon(0, 0, 0.8, 6), 1.4)], [NAVY, WHITE])
            g.loft([(ngon(0, 0, 0.8, 6), 1.4), (ngon(0, 0, 0.55, 6), 8.6)], WHITE, PANEL, 1.0, cap=PALE)
            for k in range(4):
                h = ngon(0, 0, 1.04 - k * 0.07, 6)
                g.loft([(h, 2.4 + k * 1.6), (h, 2.75 + k * 1.6)], c if k % 2 == 0 else c2, NEON, cap=c, bottom=True)
            g.sphere(0, 9.4, 0, 0.75, hexc('#e6fffb'), 16, 10)
            g.ring([(0.95, -0.08), (1.12, -0.08), (1.12, 0.08), (0.95, 0.08)], c, 24, y=9.4, kind=NEON)
    for (x, y, z, a, b) in ((-6.8, 12.4, 0.4, 1.3, 0.5), (7.2, 13.0, -0.4, 1.0, 0.9), (0.2, 15.2, -0.6, 1.5, 0.3), (-10.2, 9.6, -0.6, 0.8, 1.1), (10.6, 8.4, 0.2, 0.7, 0.2)):
        with g.at(x, y, z, b, 0.4, b):
            for s1 in (-1, 1):
                for s2 in (-1, 1):
                    g.box(s1 * a / 2, -a / 2, s2 * a / 2, 0.1, a, 0.1, c, NEON, bottom=True)
                    g.box(0, s1 * a / 2 - 0.05, s2 * a / 2, a, 0.1, 0.1, c, NEON, bottom=True)
                    g.box(s1 * a / 2, s2 * a / 2 - 0.05, 0, 0.1, 0.1, a, c, NEON, bottom=True)


GATE_FN = dict(arena=gate_arena, ny=gate_ny, shibuya=gate_shibuya, tokyo=gate_tokyo, sf=gate_sf, sim=gate_sim)


def gates():
    for i, d in enumerate(L.GATES):
        g.grp('gate%d' % i)
        c, c2 = hexc(d['col']), hexc(d['col2'])
        gate_common(c, c2)
        GATE_FN[d['key']](c, c2)
        # 转动的内环：一圈断开的灯段 + 小箭头
        g.grp('rotor%d' % i)
        for k in range(8):
            a = TAU * k / 8
            g.ring([(L.GATE_RI - 0.42, -0.16), (L.GATE_RI - 0.28, -0.16), (L.GATE_RI - 0.28, 0.16), (L.GATE_RI - 0.42, 0.16)], c2 if k % 2 else c, 6, a, a + 0.42, kind=NEON, caps=True)
            for f in (1, -1):
                with g.at(math.cos(a + 0.62) * (L.GATE_RI - 0.5), math.sin(a + 0.62) * (L.GATE_RI - 0.5), 0, 0, 0, a + 0.62):
                    g.add([(-0.36, 0, f * 0.12), (0.2, -0.22, f * 0.12), (0.2, 0.22, f * 0.12)], [(0, 0, f)] * 3, [(0, 0), (1, 0), (0, 1)], [0, 1, 2], WHITE, NEON)
        x, z, yaw = d['x'], d['z'], d['yaw']
        for r, y in ((8.0, 0.22), (6.9, L.GATE_Y)):
            h_poly([local(x, z, yaw, p[0], p[1]) for p in ngon(0, 0, r, 6, 0)], y)
        th = math.asin((L.GATE_C - L.GATE_Y + 0.1) / ((L.GATE_RO + L.GATE_RI) / 2))
        for s in (-1, 1):
            p = local(x, z, yaw, s * (math.cos(th) * 5.85 + 0.5), 0)
            s_box(p[0], p[1], 2.8, 3.0, 2.2, yaw)
            k = d['key']
            if k == 'tokyo':
                for sz in (-1, 1):
                    q = local(x, z, yaw, s * 7.6, sz * 3.4)
                    s_box(q[0], q[1], 1.8, 1.8, 6.0, yaw)
            elif k == 'sf':
                q = local(x, z, yaw, s * 7.4, 0)
                s_box(q[0], q[1], 2.6, 2.6, 15.0, yaw)
            elif k == 'sim':
                q = local(x, z, yaw, s * 8.7, 1.4)
                s_disc(q[0], q[1], 1.5, 8.0)
            elif k == 'arena':
                q = local(x, z, yaw, s * 8.3, -0.4)
                s_box(q[0], q[1], 2.4, 2.0, 8.0, yaw)
            else:
                q = local(x, z, yaw, s * 8.4, -0.6)
                s_box(q[0], q[1], 3.4, 3.0, 10.0, yaw)
