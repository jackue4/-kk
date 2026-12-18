# -*- coding: utf-8 -*-
"""建模共用：几何器 g、颜色、高度表 / 实心格、通用构件（窗、墙、屋顶、塔、栏杆、灯……）"""
import math
import random

import numpy as np

import layout as L
from geo import *
from layout import PY, TY, SUNK, local

g = Geo()
rng = random.Random(20261211)
TAU = 2 * math.pi

# ---------- 颜色 ----------
WHITE = hexc('#f6f9ff')
PALE = hexc('#dfe8f7')
MIST = hexc('#c3d1ea')
STEEL = hexc('#8fa3c8')
NAVY = hexc('#2a4390')
DEEP = hexc('#1b2a63')
INK = hexc('#141b40')
COBALT = hexc('#2f6bff')
SKYB = hexc('#7cc8ff')
CYAN = hexc('#36e4ff')
MAG = hexc('#ff4fa3')
YEL = hexc('#ffd84a')
VIO = hexc('#8b5cff')
MINT = hexc('#4cf0b0')
GOLD = hexc('#ffd567')
ORANGE = hexc('#ff8a3c')
RED = hexc('#f2493d')
GLASSC = hexc('#69b9ff')
GRASSC = hexc('#7fce6e')
HEDGE = hexc('#4fb565')
PAVE = hexc('#d9e2f2')
PAVE2 = hexc('#bccce8')
BARK = hexc('#7a5560')
SAKURA = hexc('#ffb3d1')
ROCKC = hexc('#a9a4c4')

# ---------- 高度表 / 实心格 ----------
GX0, GX1, GZ0, GZ1, GS = -112.0, 112.0, -172.0, 100.0, 0.5
gw, gh = int((GX1 - GX0) / GS), int((GZ1 - GZ0) / GS)
XX, ZZ = np.meshgrid(GX0 + (np.arange(gw) + 0.5) * GS, GZ0 + (np.arange(gh) + 0.5) * GS)
H = np.full((gh, gw), -999.0)
S = np.zeros((gh, gw))
INFO = {}


OFF = [0.0, 0.0]          # shift 里头的平移（x, z）：高度表 / 实心格 / INFO 里的世界坐标都要加上


class shift:
    """with shift(0, -12): 这里头建的东西整块平移（模型、高度表、实心格、树、灯一起）"""

    def __init__(self, dx, dz):
        self.d = (dx, dz)

    def __enter__(self):
        OFF[0] += self.d[0]
        OFF[1] += self.d[1]
        g.push(self.d[0], 0, self.d[1])

    def __exit__(self, *a):
        g.pop()
        OFF[0] -= self.d[0]
        OFF[1] -= self.d[1]


def _o(poly):
    return [(p[0] + OFF[0], p[1] + OFF[1]) for p in poly]


def h_poly(poly, y):
    H[inside(_o(poly), XX, ZZ)] = y


def h_disc(x, z, r, y):
    x, z = x + OFF[0], z + OFF[1]
    H[(XX - x) ** 2 + (ZZ - z) ** 2 <= r * r] = y


def h_ramp(x0, x1, z0, y0, z1, y1):
    x0, x1, z0, z1 = x0 + OFF[0], x1 + OFF[0], z0 + OFF[1], z1 + OFF[1]
    m = (XX >= x0) & (XX <= x1) & (ZZ >= min(z0, z1)) & (ZZ <= max(z0, z1))
    t = np.clip((ZZ - z0) / (z1 - z0), 0, 1)
    H[m] = (y0 + (y1 - y0) * t)[m]


def s_poly(poly, top):
    m = inside(_o(poly), XX, ZZ)
    S[m] = np.maximum(S[m], top)


def s_disc(x, z, r, top):
    x, z = x + OFF[0], z + OFF[1]
    m = (XX - x) ** 2 + (ZZ - z) ** 2 <= r * r
    S[m] = np.maximum(S[m], top)


def s_box(x, z, sx, sz, top, yaw=0.0):
    c, s = math.cos(yaw), math.sin(yaw)
    dx, dz = XX - x - OFF[0], ZZ - z - OFF[1]
    lx = dx * c - dz * s
    lz = dx * s + dz * c
    m = (np.abs(lx) <= sx / 2) & (np.abs(lz) <= sz / 2)
    S[m] = np.maximum(S[m], top)


def s_ring(x, z, r0, r1, top):
    x, z = x + OFF[0], z + OFF[1]
    d = np.hypot(XX - x, ZZ - z)
    m = (d >= r0) & (d <= r1)
    S[m] = np.maximum(S[m], top)


def ang_pt(deg, r, x=0.0, z=0.0):
    """0 = 北，顺时针"""
    a = math.radians(deg)
    return (x + r * math.sin(a), z - r * math.cos(a))


def hash01(a, b):
    v = math.sin(a * 127.1 + b * 311.7) * 43758.5453
    return v - math.floor(v)


# ---------- 通用构件 ----------

def window(x, y, w, h, arched=False, glow=0.0, frame_col=WHITE, sill=True):
    """贴在 z = 0 的墙上、朝 +z 的一扇窗"""
    if arched:
        poly = arch(w, h, 10, x, y)
        poly = poly[:2] + poly[3:-1]
    else:
        poly = [(x - w / 2, y), (x + w / 2, y), (x + w / 2, y + h), (x - w / 2, y + h)]
    uv = [((p[0] - x) / 1.2 + glow * 7.0, (p[1] - y) / 1.5) for p in poly]
    g.poly_panel(poly, 0.07, GLASSC, WIN, 1.0 + glow, uv=uv)
    g.frame(inset(poly, -0.16), 0.16, 0.0, 0.2, frame_col)
    if sill:
        g.box(x, y - 0.26, 0.16, w + 0.6, 0.16, 0.44, PALE)


def bays(W, H0, floors, bay, pil=0.5, top_arch=True, wall=WHITE, pilc=PALE, skip=(), neon=None, dy=0.0):
    """一面带窗的墙：局部 x 从 0 到 W，朝 +z。skip = 不开窗的开间下标"""
    nb = max(1, round(W / bay))
    bw = W / nb
    fh = H0 / floors
    g.quad((0, 0, 0), (W, 0, 0), (W, H0, 0), (0, H0, 0), (0, 0, 1), wall, BRICK, 0.0)
    for i in range(nb + 1):
        g.box(i * bw, 0, 0.2, pil, H0, 0.5, pilc, skip='n')
        g.box(i * bw, 0, 0.28, pil + 0.25, 0.9, 0.66, MIST, skip='n')
    for f in range(floors):
        y = f * fh
        if f > 0:
            g.box(W / 2, y - 0.2, 0.16, W, 0.4, 0.42, MIST, skip='n')
        for i in range(nb):
            if i in skip:
                continue
            ar = top_arch and f == floors - 1
            window((i + 0.5) * bw, y + 1.05, bw - pil - 0.9, fh - 1.9, ar, glow=hash01(i, f))
    # dy：侧面两面墙的檐口高 4 厘米，转角搭着的地方不在同一平面
    g.box(W / 2, H0 + dy, 0.1, W + 0.8, 0.45, 1.2, WHITE, skip='n', bottom=True)
    g.box(W / 2, H0 + 0.45 + dy, 0.2, W + 1.2, 0.35, 1.6, NAVY, skip='n', bottom=True)
    g.box(W / 2, H0 + 0.8 + dy, 0.1, W + 0.8, 0.28, 1.2, WHITE, skip='n')
    if neon is not None:
        g.box(W / 2, H0 - 0.2, 0.41, W, 0.12, 0.2, neon, NEON, skip='n', bottom=True)


def house(x, y, z, sx, sz, h, floors, yaw=0.0, bay=4.0, neon=CYAN, skip_front=()):
    """四面有窗的一栋（中心 x, z）"""
    with g.at(x, y, z, yaw):
        with g.at(-sx / 2, 0, sz / 2, 0):
            bays(sx, h, floors, bay, neon=neon, skip=skip_front)
        with g.at(sx / 2, 0, sz / 2, math.pi / 2):
            bays(sz, h, floors, bay, neon=neon, dy=0.04)
        with g.at(-sx / 2, 0, -sz / 2, -math.pi / 2):
            bays(sz, h, floors, bay, neon=neon, dy=0.04)
        with g.at(sx / 2, 0, -sz / 2, math.pi):
            bays(sx, h, floors, bay)
        g.cap(rect(-sx / 2, -sz / 2, sx / 2, sz / 2), h + 0.58, MIST)


def mansard(sx, sz, y, h, inn, over=0.9, col=NAVY):
    a = rect(-sx / 2 - over, -sz / 2 - over, sx / 2 + over, sz / 2 + over)
    b = rect(-sx / 2 + inn, -sz / 2 + inn, sx / 2 - inn, sz / 2 - inn)
    g.loft([(a, y), (b, y + h)], col, ROOF)
    g.cap(b, y + h, MIST)
    g.sweep([(p[0], y + h, p[1]) for p in b], [(-0.25, 0), (0.25, 0), (0.25, 0.45), (-0.25, 0.45)], WHITE, closed=True, caps=False)
    for p in b:
        g.lathe([(0.4, 0), (0.15, 0.8), (0.3, 1.1), (0.0, 2.2)], GOLD, 8, x=p[0], y=y + h, z=p[1])


def gable(sx, sz, y, h, over=0.8, col=NAVY):
    """人字顶，屋脊沿 x"""
    hx, hz = sx / 2 + over, sz / 2 + over
    for s in (1, -1):
        n = np.array([0, hz, s * h])
        n = n / np.linalg.norm(n)
        g.quad((-hx, y, s * hz), (hx, y, s * hz), (hx, y + h, 0), (-hx, y + h, 0), tuple(n), col, ROOF)
        g.quad((-hx, y - 0.35, s * hz), (hx, y - 0.35, s * hz), (hx, y, s * hz), (-hx, y, s * hz), (0, 0, s), WHITE)
    for s in (1, -1):
        x = s * sx / 2
        g.add([(x, y - 0.3, hz - over), (x, y - 0.3, -hz + over), (x, y + h - 0.3, 0)], [(s, 0, 0)] * 3, [(0, 0), (sz, 0), (sz / 2, h)], [0, 1, 2], WHITE, BRICK)
        g.sweep([(s * hx, y, hz), (s * hx, y + h, 0), (s * hx, y, -hz)], [(-0.2, -0.25), (0.2, -0.25), (0.2, 0.25), (-0.2, 0.25)], WHITE, up=(1, 0, 0))
        with g.at(x, y + h * 0.36, 0, s * math.pi / 2):
            g.poly_panel(circle(0, 0, 0.9, 16), 0.07, GLASSC, WIN, 2.0)
            g.frame(circle(0, 0, 1.1, 16), 0.22, 0, 0.2, WHITE)
    g.sweep([(-hx, y + h, 0), (hx, y + h, 0)], [(-0.3, -0.1), (0.3, -0.1), (0.3, 0.3), (-0.3, 0.3)], WHITE)


def dormer(x, y, z):
    """屋顶上的老虎窗（朝 +z）"""
    with g.at(x, y, z):
        g.box(0, 0, -1.2, 2.4, 2.3, 2.6, WHITE)
        with g.at(0, 0, 0.1):
            window(0, 0.35, 1.3, 1.7, True, 3.0)
        for s in (1, -1):
            n = np.array([1.3 * s, 1.5, 0])
            n = n / np.linalg.norm(n)
            g.quad((s * 1.5, 2.2, 0.35), (s * 1.5, 2.2, -2.6), (0, 3.5, -2.6), (0, 3.5, 0.35), tuple(n), NAVY, ROOF)
        g.add([(-1.5, 2.2, 0.3), (1.5, 2.2, 0.3), (0, 3.5, 0.3)], [(0, 0, 1)] * 3, [(0, 0), (1, 0), (0.5, 1)], [0, 1, 2], WHITE)
        g.sphere(0, 3.7, 0.3, 0.22, GOLD, 8, 6)


def turret(x, y, z, r, h, cone, floors=4):
    g.lathe([(r + 0.5, 0), (r + 0.5, 1.2), (r, 1.6)], [MIST, PALE], 24, x=x, y=y, z=z)
    g.lathe([(r, 1.6), (r, h)], WHITE, 24, BRICK, x=x, y=y, z=z)
    fh = (h - 2.0) / floors
    for f in range(floors):
        for k in range(8):
            a = TAU * (k + 0.5) / 8
            with g.at(x + r * math.sin(a), y + 2.2 + f * fh, z + r * math.cos(a), a):
                window(0, 0.3, 1.1, fh - 1.5, True, hash01(k, f))
        if f:
            g.lathe([(r, 0), (r + 0.3, 0.1), (r + 0.3, 0.4), (r, 0.5)], MIST, 24, x=x, y=y + 1.6 + f * fh, z=z)
    g.lathe([(r, 0), (r + 0.9, 0.8), (r + 0.9, 1.3)], [WHITE, NAVY], 24, x=x, y=y + h - 0.4, z=z)
    g.lathe([(r + 0.95, 0.25), (r + 0.95, 0.42)], CYAN, 24, NEON, x=x, y=y + h + 0.1, z=z)
    g.lathe([(r + 1.1, 0), (r * 0.62, cone * 0.42), (0.0, cone)], NAVY, 24, ROOF, x=x, y=y + h + 0.9, z=z)
    g.lathe([(0.25, 0), (0.12, 1.2), (0.45, 1.5), (0.45, 1.7), (0.0, 3.2)], GOLD, 10, x=x, y=y + h + 0.9 + cone - 0.6, z=z)


def column(x, y, z, r, h):
    g.box(x, y, z, r * 2.8, 0.5, r * 2.8, MIST)
    g.lathe([(r * 1.25, 0.5), (r, 0.9), (r * 0.9, h - 1.2), (r * 1.2, h - 0.9)], WHITE, 14, x=x, y=y, z=z)
    g.box(x, y + h - 0.9, z, r * 2.8, 0.9, r * 2.8, WHITE, bottom=True)
    g.lathe([(r * 1.1, h - 1.7), (r * 1.1, h - 1.4)], CYAN, 14, NEON, x=x, y=y, z=z)


def balustrade(path, y, closed=False):
    """白栏杆：沿 path（xz）"""
    p3 = [(p[0], y, p[1]) for p in path]
    g.sweep(p3, [(-0.16, 0.95), (0.16, 0.95), (0.16, 1.12), (-0.16, 1.12)], WHITE, closed=closed)
    g.sweep(p3, [(-0.2, 0.0), (0.2, 0.0), (0.2, 0.2), (-0.2, 0.2)], PALE, closed=closed)
    q = resample(path, 0.8, closed)
    for i, a in enumerate(q):
        if i % 5 == 0:
            g.box(a[0], y, a[1], 0.52, 1.28, 0.52, WHITE)
            g.sphere(a[0], y + 1.4, a[1], 0.18, GOLD, 8, 6)
        else:
            g.lathe([(0.09, 0.2), (0.16, 0.45), (0.08, 0.75), (0.1, 0.95)], WHITE, 6, x=a[0], y=y, z=a[1])


def planter(x, z, w, d, yaw=0.0, y=0.0, h=0.55):
    with g.at(x, y, z, yaw):
        g.cbox(0, 0, 0, w, h, d, WHITE, 0.08, top=PALE)
        g.cbox(0, h - 0.1, 0, w - 0.3, 0.75, d - 0.3, HEDGE, 0.25, LEAF, 1.0)


def lamp(x, z, y=0.0, yaw=0.0):
    """校园灯：白杆 + 悬空的光环"""
    g.lathe([(0.32, 0), (0.32, 0.3), (0.12, 0.45), (0.09, 4.4)], [MIST, WHITE, WHITE], 10, x=x, y=y, z=z)
    g.lathe([(0.14, 1.2), (0.14, 1.35)], CYAN, 10, NEON, x=x, y=y, z=z)
    with g.at(x, y + 4.75, z, yaw):
        g.ring([(0.62, -0.1), (0.74, -0.1), (0.74, 0.1), (0.62, 0.1)], WHITE, 20)
        g.ring([(0.5, -0.07), (0.62, -0.07), (0.62, 0.07), (0.5, 0.07)], hexc('#fff3c4'), 20, kind=NEON)
    INFO.setdefault('lamps', []).append([round(x + OFF[0], 2), y, round(z + OFF[1], 2)])


def bench(x, z, yaw, y=0.0):
    with g.at(x, y, z, yaw):
        g.cbox(0, 0.42, 0, 2.2, 0.14, 0.62, WHITE, 0.05, bottom=True)
        g.cbox(0, 0.6, -0.28, 2.2, 0.5, 0.1, COBALT, 0.04, bottom=True)
        for s in (-1, 1):
            g.box(s * 0.85, 0, 0, 0.14, 0.42, 0.5, NAVY)
        g.box(0, 0.36, 0.26, 2.1, 0.06, 0.06, CYAN, NEON)
    s_box(x, z, 2.2, 0.8, y + 0.56, yaw)


def blob(x, y, z, r, col, sy=0.85, seg=14, rings=9, nk=0.14, seed=0, kind=LEAF, prm=0.0):
    """带点起伏的球团（法线还是球的：明暗分界干净）"""
    th = np.linspace(-math.pi / 2, math.pi / 2, rings + 1)
    ph = np.linspace(0, TAU, seg + 1)
    T, F = np.meshgrid(th, ph, indexing='ij')
    n = np.stack([np.cos(T) * np.cos(F), np.sin(T), np.cos(T) * np.sin(F)], -1).reshape(-1, 3)
    d = np.zeros(len(n))
    rr = random.Random(seed)
    for k in range(5):
        v = np.array([rr.gauss(0, 1) for _ in range(3)])
        v = v / np.linalg.norm(v) * rr.uniform(2.5, 4.5)
        d += np.sin(n @ v + rr.uniform(0, 6)) / 5
    P = n * (r * (1 + nk * d))[:, None] * np.array([1, sy, 1]) + (x, y, z)
    I = []
    m = seg + 1
    for a in range(rings):
        i = np.arange(seg) + a * m
        I.append(np.column_stack([i, i + 1, i + m + 1, i, i + m + 1, i + m]).reshape(-1))
    UV = np.stack([F, T], -1).reshape(-1, 2)
    g.add(P, n, UV, np.concatenate(I), col, kind, prm)


def octo(cx, cz, ap):
    r = ap / math.cos(math.pi / 8)
    return [(cx + r * math.cos(math.pi / 4 * k - math.pi / 8), cz + r * math.sin(math.pi / 4 * k - math.pi / 8)) for k in range(8)]
