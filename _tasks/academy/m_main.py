# -*- coding: utf-8 -*-
"""主楼 + 钟塔 + 侧翼 + 后排高塔；东西两栋大屏楼"""
from ctx import *


def podium():
    """主楼那层台地 + 大台阶 + 两道瀑布"""
    g.grp('main')
    poly = [(-60, -56), (60, -56), (62, -60), (62, -84), (51, -95.5), (20, -100), (-20, -100), (-51, -95.5), (-62, -84), (-62, -60)]
    g.loft([(poly, -0.1), (poly, 0.9)], NAVY)
    g.loft([(poly, 0.9), (poly, PY - 0.8)], WHITE, PANEL, 3.0)
    g.loft([(inset(poly, -0.25), PY - 0.8), (inset(poly, -0.25), PY)], PALE)
    g.loft([(inset(poly, -0.31), PY - 0.62), (inset(poly, -0.31), PY - 0.5)], CYAN, NEON)
    g.cap(inset(poly, -0.25), PY, PAVE, TILE, 2.5)
    h_poly(poly, PY)
    n = 12
    z0, z1 = -44.0, -55.75      # 最上面一级接到台面的边为止（台面从 -55.75 起），同一高度不叠两层
    rise = PY / n
    for k in range(n):
        zz = z0 + (z1 - z0) * k / n
        dz = (z1 - z0) / n
        y = rise * (k + 1)
        g.quad((-9, y - rise, zz), (9, y - rise, zz), (9, y, zz), (-9, y, zz), (0, 0, 1), MIST)
        g.quad((-9, y, zz), (9, y, zz), (9, y, zz + dz), (-9, y, zz + dz), (0, 1, 0), WHITE if k % 2 else PAVE)
        if k % 3 == 2:
            g.quad((-8.8, y - 0.14, zz + 0.07), (8.8, y - 0.14, zz + 0.07), (8.8, y - 0.04, zz + 0.07), (-8.8, y - 0.04, zz + 0.07), (0, 0, 1), CYAN, NEON)
    h_ramp(-9, 9, z0, 0.0, z1, PY)
    for s in (-1, 1):
        x = s * 10.2
        for (a, b, h) in ((-44, -48, 1.9), (-48, -52, 3.5), (-52, -56.4, 5.1)):
            g.cbox(x, -0.1, (a + b) / 2, 2.4, h + 0.1, abs(b - a), WHITE, 0.12, top=PALE)
            g.box(x, h - 0.35, (a + b) / 2, 2.52, 0.14, abs(b - a) - 0.3, CYAN, NEON, skip='t')
            g.sphere(x, h + 0.75, (a + b) / 2, 1.0, HEDGE, 14, 8, LEAF, 1.0)
            s_box(x, (a + b) / 2, 2.4, abs(b - a), h)
        # 瀑布
        wx = s * 25.0
        g.box(wx, -0.1, -55.8, 9.4, PY + 0.5, 1.2, WHITE, PANEL, 2.0)
        g.quad((wx - 3.6, 0.1, -55.1), (wx + 3.6, 0.1, -55.1), (wx + 3.6, PY + 0.05, -55.1), (wx - 3.6, PY + 0.05, -55.1), (0, 0, 1), SKYB, WATER, 1.0)
        g.box(wx, PY - 0.2, -55.5, 7.6, 0.35, 1.5, PALE, bottom=True)
        for e in (-1, 1):
            g.cbox(wx + e * 4.4, -0.1, -55.2, 1.1, PY + 1.4, 1.1, WHITE, 0.12)
            g.box(wx + e * 4.4, 1.0, -54.6, 0.22, PY - 1.0, 0.12, CYAN, NEON)
        basin = [(wx + 5.2 * math.cos(a), -54.8 + 4.4 * math.sin(a)) for a in np.linspace(0, math.pi, 20)]
        g.loft([(basin, -0.1), (basin, 0.5), (inset(basin, 0.45), 0.5)], WHITE)
        g.cap(inset(basin, 0.4), 0.3, SKYB, WATER, 0.0)
        s_poly(basin, 0.55)
        balustrade([(s * 11.6, -56.2), (s * 20.0, -56.2)], PY)
        balustrade([(s * 30.0, -56.2), (s * 59.6, -56.2), (s * 61.6, -60), (s * 61.6, -83.5), (s * 51, -94.8)], PY)
        s_box(s * 15.8, -56.2, 8.6, 0.6, PY + 1.1)
        s_box(s * 45.0, -56.2, 30.0, 0.6, PY + 1.1)
        s_box(s * 25.0, -55.6, 10.0, 1.6, PY + 0.5)
        s_box(s * 61.6, -71.5, 0.6, 24.0, PY + 1.1)
    balustrade([(-50, -95), (-20, -99.4), (20, -99.4), (50, -95)], PY)


def main_hall():
    g.grp('main')
    hx, z0, z1, h = 26.0, -64.0, -84.0, 15.0
    cz = (z0 + z1) / 2
    house(0, PY, cz, hx * 2, z0 - z1, h, 3, bay=4.0, skip_front=(4, 5, 6, 7, 8))
    with g.at(0, PY, cz):
        mansard(hx * 2, z0 - z1, h + 1.0, 4.6, 4.2)
        for x in (-20, -14.5, 14.5, 20):
            dormer(x, h + 1.6, (z0 - z1) / 2 - 0.2)
    s_box(0, cz, hx * 2 + 1, z0 - z1 + 1, PY + h + 1)
    for s in (-1, 1):
        turret(s * hx, PY, z0 + 0.6, 3.4, 18.5, 9.5)
        s_disc(s * hx, z0 + 0.6, 4.0, PY + 18)
        turret(s * hx, PY, z1 - 0.6, 3.0, 17.0, 8.0)
        s_disc(s * hx, z1 - 0.6, 3.5, PY + 17)
    # ---- 门楼 ----
    bx, bz0, bz1, bh = 9.5, -58.6, -64.0, 14.0
    with g.at(0, PY, 0):
        w = 8.6
        ah = 11.0
        ar = arch(w, ah, 18)
        ar = ar[:2] + ar[3:-1]
        arc = [(w / 2 * math.cos(a), ah - w / 2 + w / 2 * math.sin(a)) for a in np.linspace(math.pi, 0, 25)]
        for x0, x1 in ((-bx, -w / 2), (w / 2, bx)):
            g.quad((x0, 0, bz0), (x1, 0, bz0), (x1, bh, bz0), (x0, bh, bz0), (0, 0, 1), WHITE, BRICK)
        for a, b in zip(arc[:-1], arc[1:]):
            g.add([(a[0], a[1], bz0), (b[0], b[1], bz0), (b[0], bh, bz0), (a[0], bh, bz0)], [(0, 0, 1)] * 4,
                  [(a[0], a[1]), (b[0], b[1]), (b[0], bh), (a[0], bh)], [0, 1, 2, 0, 2, 3], WHITE, BRICK)
            mx, my = -(a[0] + b[0]) / 2, (ah - w / 2) - (a[1] + b[1]) / 2
            l = math.hypot(mx, my)
            g.quad((a[0], a[1], bz0), (b[0], b[1], bz0), (b[0], b[1], bz0 - 1.8), (a[0], a[1], bz0 - 1.8), (mx / l, my / l, 0), PALE)
        for s in (-1, 1):
            g.quad((s * w / 2, 0, bz0), (s * w / 2, 0, bz0 - 1.8), (s * w / 2, ah - w / 2, bz0 - 1.8), (s * w / 2, ah - w / 2, bz0), (-s, 0, 0), PALE)
            g.quad((s * bx, 0, bz0), (s * bx, 0, bz1), (s * bx, bh, bz1), (s * bx, bh, bz0), (s, 0, 0), WHITE, BRICK)
        with g.at(0, 0, bz0 - 1.7):
            g.poly_panel(ar, 0, GLASSC, GLASS, 1.0)
            for x in (-2.15, 0, 2.15):
                g.box(x, 0, 0.1, 0.18, ah - 1.6, 0.2, NAVY)
            g.box(0, 6.6, 0.1, w, 0.24, 0.22, NAVY)
            g.box(0, 3.6, 0.1, w, 0.14, 0.2, NAVY)
            for x in (-0.35, 0.35):
                g.box(x, 1.2, 0.25, 0.1, 1.6, 0.1, GOLD)
        with g.at(0, -0.05, bz0):
            g.frame(inset(ar, -0.55), 0.55, 0, 0.35, PALE)
            g.frame(inset(ar, -0.75), 0.12, 0.1, 0.45, GOLD)
        g.box(0, bh, (bz0 + bz1) / 2 + 0.2, bx * 2 + 1.2, 0.6, 7.2, WHITE, bottom=True)
        g.box(0, bh + 0.6, (bz0 + bz1) / 2 + 0.2, bx * 2 + 1.6, 0.36, 7.6, NAVY, bottom=True)
        tri = [(-bx - 0.6, bh + 1.0), (bx + 0.6, bh + 1.0), (0, bh + 5.2)]
        g.poly_panel(tri, bz0 + 0.1, WHITE, PLAIN)
        g.frame(tri, 0.5, bz0 + 0.1, bz0 + 0.6, PALE)
        for s in (1, -1):
            nn = np.array([s * 4.7, bx + 1.0, 0])
            nn /= np.linalg.norm(nn)
            g.quad((s * (bx + 1.0), bh + 0.9, bz0 + 0.9), (s * (bx + 1.0), bh + 0.9, bz1 - 3), (0, bh + 5.6, bz1 - 3), (0, bh + 5.6, bz0 + 0.9), tuple(nn), NAVY, ROOF)
        g.lathe([(0.35, 0), (0.15, 0.8), (0.4, 1.2), (0.0, 2.6)], GOLD, 10, x=0, y=bh + 5.4, z=bz0 + 0.7)
        for s in (-1, 1):
            for x in (6.0, 8.5):
                column(s * x, 0, bz0 + 1.5, 0.62, bh)
        g.box(0, 0, bz0 + 1.4, bx * 2 + 1.6, 0.25, 3.2, PALE)
    # 楼顶霓虹大字的架子
    for x in (-10.5, -6.0, 6.0, 10.5):
        y0 = PY + bh + 5.6 - abs(x) * 0.49
        g.tube((x, y0, bz0 - 2.6), (x, 30.4, bz0 - 2.6), 0.16, STEEL, 6)
    for y in (25.4, 29.8):
        g.box(0, y, bz0 - 2.6, 23.6, 0.22, 0.3, STEEL, bottom=True)
    INFO['logo'] = [0.0, 27.8, bz0 - 2.2 + OFF[1]]
    INFO['emblem'] = [0.0, PY + bh + 2.5, bz0 + 0.8 + OFF[1]]
    s_box(0, -61.2, bx * 2, 4.6, PY + bh)
    for s in (-1, 1):
        s_box(s * 7.2, -57.2, 4.4, 1.6, PY + bh)

    # ---- 钟塔 ----
    tz = -77.0
    tw = 11.0
    h1 = 26.0
    with g.at(0, PY, tz):
        body = rrect(-tw / 2, -tw / 2, tw / 2, tw / 2, 0.8, 2)
        g.loft([(body, 0), (body, h1)], WHITE, BRICK)
        for sx in (-1, 1):
            for sz in (-1, 1):
                px, pz = sx * (tw / 2 - 0.4), sz * (tw / 2 - 0.4)
                g.cbox(px, 0, pz, 2.0, h1 + 10.6, 2.0, PALE, 0.25)
                g.lathe([(1.3, 0), (0.9, 0.6), (0.0, 4.2)], NAVY, 8, ROOF, x=px, y=h1 + 10.6, z=pz)
                g.sphere(px, h1 + 15.0, pz, 0.28, GOLD, 8, 6)
        for k in range(4):
            with g.at(0, 0, 0, k * math.pi / 2):
                with g.at(0, 0, tw / 2):
                    for x in (-2.2, 0, 2.2):
                        window(x, 14.0, 1.1, 10.5, True, 2.0, PALE, sill=False)
                        g.box(x, 13.4, 0.2, 1.8, 0.35, 0.5, MIST, bottom=True)
                    g.cbox(0, h1, 0.0, 9.0, 9.6, 1.4, WHITE, 0.25, bottom=True)
                    g.ring([(3.75, 0.7), (4.35, 0.7), (4.35, 1.05), (3.75, 1.05)], GOLD, 48, y=h1 + 4.8)
                    g.ring([(3.58, 0.72), (3.75, 0.72), (3.75, 0.98), (3.58, 0.98)], CYAN, 48, y=h1 + 4.8, kind=NEON)
        g.box(0, h1 - 0.6, 0, tw + 1.6, 0.6, tw + 1.6, MIST, bottom=True)
        y = h1 + 9.6
        g.box(0, y - 0.15, 0, tw + 2.7, 0.15, tw + 2.7, CYAN, NEON, bottom=True, skip='t')
        g.box(0, y, 0, tw + 2.6, 0.8, tw + 2.6, WHITE)
        g.box(0, y + 0.8, 0, tw + 3.2, 0.5, tw + 3.2, NAVY, bottom=True)
        g.box(0, y + 1.3, 0, tw + 2.0, 0.4, tw + 2.0, WHITE)
        y += 1.7
        for k in range(8):
            a = TAU * (k + 0.5) / 8
            g.lathe([(0.62, 0), (0.42, 0.5), (0.38, 6.2), (0.62, 6.8)], WHITE, 10, x=4.3 * math.sin(a), y=y, z=4.3 * math.cos(a))
        g.disc(0, y + 6.8, 0, 5.2, MIST, 32, up=False)
        g.lathe([(5.2, 6.8), (5.6, 7.1), (5.6, 7.7)], [PALE, NAVY], 32, y=y)
        g.lathe([(5.68, 7.2), (5.68, 7.4)], CYAN, 32, NEON, y=y)
        g.lathe([(5.9, 7.7), (4.2, 10.6), (2.3, 15.0), (0.5, 21.0), (0.0, 23.5)], NAVY, 24, ROOF, y=y)
        g.lathe([(0.4, 20.5), (0.2, 22.5), (0.7, 23.3), (0.7, 23.7), (0.15, 24.6), (0.0, 29.0)], GOLD, 10, y=y)
        g.lathe([(3.0, 0), (2.6, 0.5), (2.6, 0.8), (1.2, 1.2)], [PALE, WHITE, CYAN], 16, [PLAIN, PLAIN, NEON], y=y)
    INFO['belfry'] = [0.0, PY + y + 3.8, tz + OFF[1]]
    INFO['clock'] = {'x': 0.0, 'y': PY + h1 + 4.8, 'z': tz + OFF[1], 'off': tw / 2 + 0.78, 'r': 3.55}
    INFO['halo'] = [0.0, PY + y + 12.0, tz + OFF[1]]
    INFO['tower_top'] = PY + y + 29.0
    s_box(0, -77.0, 12.6, 12.6, PY + 40)


def wings():
    g.grp('wings')
    for s in (-1, 1):
        x, z, yaw = s * 44.0, -73.0, -s * 0.16
        h = 10.0
        house(x, PY, z, 25.0, 15.0, h, 2, yaw, bay=4.2, neon=MAG if s < 0 else CYAN)
        with g.at(x, PY, z, yaw):
            gable(25.0, 15.0, h + 1.0, 5.2)
        s_box(x, z, 26, 16, PY + h + 3, yaw)
        INFO.setdefault('banners', []).append(dict(x=x, y=PY + 5.2, z=z + OFF[1], yaw=yaw, off=8.1))
        # 玻璃连廊
        g.box(s * 29.3, PY + 5.2, -72.0, 7.4, 0.4, 4.6, WHITE, bottom=True)
        g.box(s * 29.3, PY + 5.6, -72.0, 7.0, 3.0, 4.0, GLASSC, GLASS, 1.0)
        g.box(s * 29.3, PY + 8.6, -72.0, 7.4, 0.4, 4.6, NAVY, bottom=True)
        g.box(s * 29.3, PY + 5.3, -69.66, 7.2, 0.14, 0.1, CYAN, NEON)
        # 背后原来还有四根玻璃高塔（spire），2026-12-11 用户嫌远处密密麻麻，拆了


def spire(x, y, z, r, h, c):
    """后排的现代六角高塔：白骨架 + 蓝玻璃 + 霓虹腰线"""
    q = math.pi / 6
    hexa = ngon(x, z, r, 6, q)
    g.loft([(ngon(x, z, r + 0.8, 6, q), y), (ngon(x, z, r + 0.8, 6, q), y + 2.4)], WHITE, cap=PALE)
    g.loft([(hexa, y + 2.4), (ngon(x, z, r * 0.86, 6, q), y + h)], GLASSC, WIN, 5.0, cap=PALE, cell=(1.5, 1.6))
    for p0, p1 in zip(ngon(x, z, r + 0.06, 6, q), ngon(x, z, r * 0.86 + 0.06, 6, q)):
        g.tube((p0[0], y + 2.4, p0[1]), (p1[0], y + h + 1.2, p1[1]), 0.36, WHITE, 6)
    for k in range(1, 4):
        yy = y + 2.4 + (h - 2.4) * k / 4
        rr = r * (1 - 0.14 * k / 4)
        g.loft([(ngon(x, z, rr + 0.25, 6, q), yy), (ngon(x, z, rr + 0.25, 6, q), yy + 0.5)], NAVY)
        g.loft([(ngon(x, z, rr + 0.33, 6, q), yy + 0.15), (ngon(x, z, rr + 0.33, 6, q), yy + 0.35)], c, NEON)
    g.loft([(ngon(x, z, r * 0.95, 6, q), y + h), (ngon(x, z, r * 0.5, 6, q), y + h + 2.6)], NAVY, cap=NAVY)
    g.tube((x, y + h + 2.4, z), (x, y + h + 9, z), 0.16, WHITE, 6, r1=0.04)
    g.lathe([(r * 1.3, 0), (r * 1.42, 0), (r * 1.42, 0.35), (r * 1.3, 0.35)], c, 20, NEON, x=x, y=y + h + 1.0, z=z)
    g.lathe([(r * 1.42, -0.1), (r * 1.55, -0.1), (r * 1.55, 0.45), (r * 1.42, 0.45)], WHITE, 20, x=x, y=y + h + 1.0, z=z)


# ====================================================================
#  两栋大屏楼：西 = 公告屏 + 超能商店，东 = 排行榜屏 + 储物站
# ====================================================================
def led_building(sx):
    g.grp('west' if sx < 0 else 'east')
    W, D, HH = L.BLD_W, L.BLD_D, L.BLD_H
    x, z = sx * L.BLD_POS[0], L.BLD_POS[1]
    yaw = L.bld_yaw(sx)
    acc, acc2 = (MAG, YEL) if sx < 0 else (COBALT, CYAN)
    with g.at(x, 0, z, yaw):
        g.slab(rrect(-W / 2 - 0.8, -D / 2 - 0.8, W / 2 + 0.8, D / 2 + 1.6, 3.4), -0.1, 0.25, PAVE2, TILE, 1.0, side=MIST)
        shop = rrect(-W / 2 + 1.2, -D / 2 + 0.6, W / 2 - 1.2, D / 2 - 1.3, 2.4)
        g.loft([(shop, 0.25), (shop, 0.75)], NAVY)
        g.loft([(shop, 0.75), (shop, 4.4)], GLASSC, GLASS, 2.0)
        for px in (-W / 2 + 1.4, -W / 6, W / 6, W / 2 - 1.4):
            g.cyl(px, 0.25, D / 2 - 0.6, 0.42, 4.2, WHITE, 14)
            g.lathe([(0.5, 0.9), (0.5, 1.05)], acc, 14, NEON, x=px, y=0.25, z=D / 2 - 0.6)
        # 门
        g.cbox(0, 0.25, D / 2 - 1.25, 3.8, 3.7, 0.5, NAVY, 0.15)
        g.quad((-1.45, 0.3, D / 2 - 0.92), (1.45, 0.3, D / 2 - 0.92), (1.45, 3.5, D / 2 - 0.92), (-1.45, 3.5, D / 2 - 0.92), (0, 0, 1), hexc('#bfe9ff'), GLASS, 3.0)
        g.box(0, 0.3, D / 2 - 0.86, 0.1, 3.2, 0.1, NAVY)
        # 雨棚：条纹
        for sgn in (-1, 1):
            cx = sgn * (W / 4 + 0.5)
            aw = W / 2 - 3.6
            g.quad((cx - aw / 2, 3.2, D / 2 + 0.9), (cx + aw / 2, 3.2, D / 2 + 0.9), (cx + aw / 2, 4.1, D / 2 - 1.0), (cx - aw / 2, 4.1, D / 2 - 1.0), (0, 0.9, 0.43), acc, STRIPE, 0.8)
            g.quad((cx - aw / 2, 2.85, D / 2 + 0.9), (cx + aw / 2, 2.85, D / 2 + 0.9), (cx + aw / 2, 3.2, D / 2 + 0.9), (cx - aw / 2, 3.2, D / 2 + 0.9), (0, 0, 1), acc, STRIPE, 0.8)
        # 二层以上：白色圆角盒子
        body = rrect(-W / 2, -D / 2, W / 2, D / 2, 3.0)
        g.cap(body, 4.4, MIST, up=False)
        g.loft([(body, 4.4), (body, 5.1)], NAVY)
        g.loft([(inset(body, -0.08), 4.65), (inset(body, -0.08), 4.85)], acc, NEON)
        g.loft([(body, 5.1), (body, HH)], WHITE, PANEL, 2.2)
        g.loft([(inset(body, -0.18), HH), (inset(body, -0.18), HH + 0.9), (inset(body, 0.35), HH + 0.9), (inset(body, 0.35), HH + 0.2)], [NAVY, WHITE, MIST])
        g.loft([(inset(body, -0.26), HH + 0.35), (inset(body, -0.26), HH + 0.55)], acc2, NEON)
        g.cap(inset(body, 0.3), HH + 0.2, MIST, TILE, 2.0)
        # 大屏的框
        zz = D / 2
        g.cbox(0, 5.5, zz - 0.2, 17.8, 8.0, 1.0, INK, 0.2, bottom=True)
        g.frame([(-8.9, 5.5), (8.9, 5.5), (8.9, 13.5), (-8.9, 13.5)], 0.3, zz + 0.3, zz + 0.45, acc)
        for ex in (-1, 1):
            for ey in (-1, 1):
                cx, cy = ex * 8.9, 9.5 + ey * 4.0
                g.box(cx - ex * 0.65, cy - 0.25, zz + 0.35, 1.8, 0.5, 0.5, acc2, NEON, bottom=True)
                g.box(cx, cy + 0.25 if ey < 0 else cy - 1.55, zz + 0.35, 0.5, 1.3, 0.5, acc2, NEON, bottom=True)
        p = local(x, z, yaw, 0, zz + 0.5)
        INFO.setdefault('screens', {})['notice' if sx < 0 else 'rank'] = dict(pos=[round(p[0], 3), 9.5, round(p[1], 3)], yaw=yaw, w=16.8, h=7.2)
        for e in (-1, 1):
            with g.at(e * W / 2, 5.6, 0, e * math.pi / 2):
                for k in range(2):
                    for f in range(2):
                        window(-1.6 + k * 3.2, 0.4 + f * 4.0, 2.0, 2.8, False, hash01(k, f + 7))
        # 竖招牌：靠广场的那个角上
        e = 1 if sx < 0 else -1
        with g.at(e * (W / 2 + 0.1), 6.0, D / 2 + 0.4):
            g.cbox(0, 0, 0, 0.5, 8.6, 2.2, INK, 0.1, bottom=True)
            g.box(0, 0.2, 1.12, 0.36, 8.2, 0.1, acc, NEON)
            g.box(0, 0.2, -1.12, 0.36, 8.2, 0.1, acc, NEON)
        p = local(x, z, yaw, e * (W / 2 + 0.1), D / 2 + 0.4)
        INFO.setdefault('blades', []).append(dict(pos=[round(p[0], 3), 10.3, round(p[1], 3)], yaw=yaw, side=sx))
        # 屋顶：招牌架、空调、水箱、天线
        for px in (-6.5, -2.2, 2.2, 6.5):
            g.box(px, HH + 0.2, 2.2, 0.22, 5.2, 0.22, STEEL)
            g.tube((px, HH + 4.8, 2.2), (px, HH + 0.3, -0.4), 0.09, STEEL, 6)
        g.box(0, HH + 1.0, 2.2, 14.2, 0.2, 0.3, STEEL, bottom=True)
        g.box(0, HH + 5.2, 2.2, 14.2, 0.2, 0.3, STEEL, bottom=True)
        p = local(x, z, yaw, 0, 2.6)
        INFO.setdefault('roof_signs', []).append(dict(pos=[round(p[0], 3), HH + 3.2, round(p[1], 3)], yaw=yaw, side=sx))
        for px, pz in ((-7.5, -2.6), (-5.0, -2.8), (6.8, -2.6)):
            g.cbox(px, HH + 0.2, pz, 2.0, 1.3, 1.6, PALE, 0.1)
            g.disc(px, HH + 1.57, pz, 0.55, STEEL, 14)
        g.cyl(2.6, HH + 1.0, -2.6, 1.3, 2.4, WHITE, 18, top=PALE)
        g.lathe([(1.4, 0), (0.0, 1.0)], NAVY, 18, x=2.6, y=HH + 3.4, z=-2.6)
        for a in (0.7, 2.3, 3.9, 5.5):
            g.tube((2.6 + math.cos(a), HH + 0.2, -2.6 + math.sin(a)), (2.6 + math.cos(a), HH + 1.1, -2.6 + math.sin(a)), 0.1, STEEL, 6)
        g.tube((-9, HH, -3.5), (-9, HH + 7, -3.5), 0.12, WHITE, 6, r1=0.04)
        g.sphere(-9, HH + 7, -3.5, 0.22, RED, 8, 6, NEON)
        for px in (-W / 2 + 0.2, W / 2 - 0.2):
            g.cbox(px, 0.25, D / 2 + 0.9, 1.6, 0.6, 1.6, WHITE, 0.1)
            g.sphere(px, 1.25, D / 2 + 0.9, 0.85, HEDGE, 12, 8, LEAF, 1.0)
        if sx < 0:
            for k, c in enumerate((CYAN, MAG, YEL)):
                vending(5.2 + k * 1.5, 0.25, D / 2 - 0.5, c)
        else:
            for k in range(6):
                locker(-9.2 + k * 1.0, 0.25, D / 2 - 0.6, COBALT if k % 2 else WHITE)
        # 门口左 / 右手边的信息终端（公告 / 排行榜）：靠广场那一侧
        tx = 6.4 * e
        terminal(tx, 0.0, D / 2 + 4.6, acc)
    s_box(x, z, W - 1.6, D - 1.0, HH, yaw)
    a = local(x, z, yaw, 6.4 * e, D / 2 + 4.6)
    s_box(a[0], a[1], 1.6, 1.2, 1.6, yaw)
    sp = INFO.setdefault('spots', {})
    sp['notice' if sx < 0 else 'rank'] = [round(v, 2) for v in local(x, z, yaw, 6.4 * e, D / 2 + 6.2)]
    sp['shop' if sx < 0 else 'store'] = [round(v, 2) for v in local(x, z, yaw, -3.2 * e, D / 2 + 1.8)]
    INFO.setdefault('terminals', []).append([round(a[0], 2), round(a[1], 2), yaw])


def vending(x, y, z, c):
    with g.at(x, y, z):
        g.cbox(0, 0, 0, 1.25, 2.1, 0.9, c, 0.08)
        g.box(-0.12, 0.75, 0.46, 0.8, 1.15, 0.06, hexc('#eafcff'), NEON)
        for r in range(3):
            for k in range(4):
                g.box(-0.42 + k * 0.2, 0.8 + r * 0.38, 0.52, 0.12, 0.26, 0.06, [RED, YEL, MINT, COBALT][(k + r) % 4])
        g.box(-0.12, 0.25, 0.46, 0.8, 0.28, 0.06, INK)
        g.box(0.45, 1.1, 0.46, 0.2, 0.5, 0.08, INK)
        g.box(0, 1.94, 0.46, 1.1, 0.1, 0.08, WHITE, NEON)


def locker(x, y, z, c):
    with g.at(x, y, z):
        g.cbox(0, 0, 0, 0.96, 2.5, 0.8, c, 0.06)
        for k in range(3):
            g.box(0, 0.12 + k * 0.8, 0.43, 0.78, 0.68, 0.08, mul(c, 0.86) if c != WHITE else PALE)
            g.box(0.28, 0.4 + k * 0.8, 0.48, 0.08, 0.14, 0.06, CYAN, NEON)


def terminal(x, y, z, c):
    with g.at(x, y, z):
        g.lathe([(0.9, -0.05), (0.9, 0.15), (0.35, 0.35), (0.28, 0.95)], [NAVY, WHITE, WHITE], 8)
        g.lathe([(0.94, 0.02), (0.94, 0.1)], c, 8, NEON)
        with g.at(0, 1.05, 0.0, 0, -0.5):
            g.cbox(0, 0, 0, 1.5, 0.9, 0.14, WHITE, 0.06, bottom=True)
            g.box(0, 0.08, 0.09, 1.3, 0.74, 0.06, c, SCREEN, 0.0)
