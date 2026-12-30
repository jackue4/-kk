"""TT-01 精细化（2026-12-11 负责人：「场景的建组要精致一点，材质细腻点，优化一下整体表现，可以有一些霓虹灯牌自动播报在场景中」）
bake.py 在建完楼 / 铁塔 / 高架之后调：
- building()：楼的细节网格——女儿墙、檐线、阳台、雨棚、楼顶机房 / 水箱 / 空调 / 天线、高楼顶冠灯带
- street_props() / crystals()：街上的电线杆 + 电线、斑马线、自动售货机、广场上的红晶簇
- neon()：霓虹——竖招牌、店头横招牌、楼顶广告、外墙 LED 大屏（轮播 + 底下一条滚动播报）、擂台上空的悬浮播报屏；顺带记下每块牌子照到地上的光
- atlases()：霓虹用的三张图（字牌 / 轮播画面 / 滚动字幕），字体 Noto Sans SC Bold（OFL）
店名、播报内容都是编的，不用现实里的品牌。
"""
import math
import os

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

N, HALF = 1024, 512
K_DETAIL = 5
(D_CONC, D_RAIL, D_SLAB, D_AC, D_TANK, D_AWN, D_METAL, D_PENT, D_CROWN, D_STAIR, D_COVER, D_VEND, D_CRYSTAL, D_ZEBRA, D_LANT) = range(15)
DT = 128.0                       # 细节网格切块（米）
FONT = r"C:\Windows\Fonts\Noto Sans SC Bold (TrueType).otf"


def du2(style, val=0.0, bid=0):
    return (float(K_DETAIL * 32 + style + 256 * (bid % 4096)), float(val))


class Ctx:
    def __init__(self, T, mesh_cls, main, main_tile, solid, bmask, road, rnd):
        self.T, self.Mesh, self.main, self.main_tile = T, mesh_cls, main, main_tile
        self.solid, self.bmask, self.road, self.rnd = solid, bmask, road, rnd
        self.det, self.neo = {}, {}
        self.spill = []              # (x, z, 半径, 颜色, 强度)：霓虹照在地上的光
        self.n = {}

    def _t(self, d, x, z, s):
        return d.setdefault((int(math.floor((x + HALF) / s)), int(math.floor((z + HALF) / s))), self.Mesh())

    def m_main(self, x, z):
        return self._t(self.main, x, z, self.main_tile)

    def m_det(self, x, z):
        return self._t(self.det, x, z, DT)

    def m_neo(self, x, z):
        return self._t(self.neo, x, z, DT)

    def count(self, k, v=1):
        self.n[k] = self.n.get(k, 0) + v

    def is_(self, mask, x, z):
        i, j = int(math.floor(x + HALF)), int(math.floor(z + HALF))
        return 0 <= i < N and 0 <= j < N and bool(mask[j, i])

    def block(self, c, u, hu, hv, top):
        """碰撞：格子中心落在方块里的抬到 top"""
        R = int(hu + hv) + 2
        for j in range(int(c[1] + HALF) - R, int(c[1] + HALF) + R + 1):
            for i in range(int(c[0] + HALF) - R, int(c[0] + HALF) + R + 1):
                if 0 <= i < N and 0 <= j < N:
                    dx, dz = i + 0.5 - HALF - c[0], j + 0.5 - HALF - c[1]
                    if abs(dx * u[0] + dz * u[1]) <= hu and abs(-dx * u[1] + dz * u[0]) <= hv:
                        self.solid[j, i] = np.fmax(self.solid[j, i], top)


def edges(ring):
    """外环 → [(p, q, 长, d, n_out, 起点的周长)]；环是 x-z 面积为正，外法线 = (dz, -dx)"""
    per = 0.0
    out = []
    for k in range(len(ring)):
        p, q = ring[k], ring[(k + 1) % len(ring)]
        el = math.dist(p, q)
        if el > 1e-6:
            d = ((q[0] - p[0]) / el, (q[1] - p[1]) / el)
            out.append((p, q, el, d, (d[1], -d[0]), per))
        per += el
    return out


def inset(ring, t):
    """环往里缩 t（尖角限 2.5 倍）"""
    k = len(ring)
    out = []
    for i in range(k):
        a, b, c = ring[i - 1], ring[i], ring[(i + 1) % k]
        l1, l2 = math.dist(a, b) or 1.0, math.dist(b, c) or 1.0
        n1 = ((b[1] - a[1]) / l1, -(b[0] - a[0]) / l1)
        n2 = ((c[1] - b[1]) / l2, -(c[0] - b[0]) / l2)
        s = 1.0 + n1[0] * n2[0] + n1[1] * n2[1]
        f = min(1.0 / max(s, 0.16), 2.5)
        out.append((b[0] - (n1[0] + n2[0]) * f * t, b[1] - (n1[1] + n2[1]) * f * t))
    return out


def ledge(m, e, y0, y1, t, u2, s0=0.0, s1=None):
    """沿墙一条凸出 t 的线脚（外面 + 顶 + 底）"""
    p, q, el, d, n, _per = e
    s1 = el if s1 is None else s1
    ex = t * 0.98 if s0 <= 0 else 0.0
    ey = t * 0.98 if s1 >= el else 0.0
    a = (p[0] + d[0] * (s0 - ex), p[1] + d[1] * (s0 - ex))
    b = (p[0] + d[0] * (s1 + ey), p[1] + d[1] * (s1 + ey))
    ao, bo = (a[0] + n[0] * t, a[1] + n[1] * t), (b[0] + n[0] * t, b[1] + n[1] * t)
    L, h = s1 - s0, y1 - y0
    nn = (n[0], 0.0, n[1])
    m.quad((ao[0], y0, ao[1]), (bo[0], y0, bo[1]), (bo[0], y1, bo[1]), (ao[0], y1, ao[1]), nn, ((0, 0), (L, 0), (L, h), (0, h)), u2)
    m.quad((a[0], y1, a[1]), (b[0], y1, b[1]), (bo[0], y1, bo[1]), (ao[0], y1, ao[1]), (0.0, 1.0, 0.0), ((0, 0), (L, 0), (L, t), (0, t)), u2)
    m.quad((a[0], y0, a[1]), (b[0], y0, b[1]), (bo[0], y0, bo[1]), (ao[0], y0, ao[1]), (0.0, -1.0, 0.0), ((0, 0), (L, 0), (L, t), (0, t)), u2)


def ax(u):
    return ((u[0], 0.0, u[1]), (0.0, 1.0, 0.0), (-u[1], 0.0, u[0]))


def cylinder(m, c, r, y0, y1, u2, k=10, top=True):
    for i in range(k):
        a0, a1 = math.tau * i / k, math.tau * (i + 1) / k
        p0, p1 = (c[0] + math.cos(a0) * r, c[1] + math.sin(a0) * r), (c[0] + math.cos(a1) * r, c[1] + math.sin(a1) * r)
        am = (a0 + a1) / 2
        w = math.tau * r / k
        m.quad((p0[0], y0, p0[1]), (p1[0], y0, p1[1]), (p1[0], y1, p1[1]), (p0[0], y1, p0[1]), (math.cos(am), 0.0, math.sin(am)),
               ((i * w, 0), ((i + 1) * w, 0), ((i + 1) * w, y1 - y0), (i * w, y1 - y0)), u2)
        if top:
            m.tri((c[0], y1, c[1]), (p0[0], y1, p0[1]), (p1[0], y1, p1[1]), (0.0, 1.0, 0.0), u2=u2)


def roof_spots(rt):
    """楼顶 1 米格的「离边距离」图"""
    o = np.array(rt["outer"])
    lo = np.floor(o.min(0)).astype(int) - 1
    hi = np.ceil(o.max(0)).astype(int) + 2      # 右 / 下也要留一圈空，不然正南正北的楼没有边、距离全错
    w = np.zeros((hi[1] - lo[1], hi[0] - lo[0]), np.uint8)
    cv2.fillPoly(w, [np.round((o - lo - 0.5) * 16).astype(np.int32)], 1, shift=4)
    for h in rt["holes"]:
        cv2.fillPoly(w, [np.round((np.array(h) - lo - 0.5) * 16).astype(np.int32)], 0, shift=4)
    return cv2.distanceTransform(w, cv2.DIST_L2, 5), lo


def area_of(r):
    a = np.asarray(r)
    return abs(0.5 * float(np.sum(a[:, 0] * np.roll(a[:, 1], -1) - np.roll(a[:, 0], -1) * a[:, 1])))


# ================================================================ 楼的细节

def building(cx, b):
    rt = b["rt"]
    rnd, T = cx.rnd, cx.T
    outer, g, roof, sty, bid, h = rt["outer"], rt["g"], rt["roof"], rt["style"], rt["bid"], b["h"]
    if b.get("temple") or b.get("mori"):
        return
    es = edges(outer)
    xs, zs = [p[0] for p in outer], [p[1] for p in outer]
    c0 = (sum(xs) / len(xs), sum(zs) / len(zs))
    mm, md = cx.m_main(*c0), cx.m_det(*c0)
    area = area_of(outer)
    res = sty in (6, 7, 8)
    trim = du2(D_CONC, sty, bid)
    # ---- 女儿墙
    ph = 0.6 if h < 28 else 1.1
    ins = inset(outer, 0.38)
    for k, (p, q) in enumerate(zip(outer, outer[1:] + outer[:1])):
        el = math.dist(p, q)
        if el < 0.25:
            continue
        d = ((q[0] - p[0]) / el, (q[1] - p[1]) / el)
        n = (d[1], 0.0, -d[0])
        pi, qi = ins[k], ins[(k + 1) % len(ins)]
        y1 = roof + ph
        uv = ((0, 0), (el, 0), (el, ph), (0, ph))
        mm.quad((p[0], roof, p[1]), (q[0], roof, q[1]), (q[0], y1, q[1]), (p[0], y1, p[1]), n, uv, trim)
        mm.quad((pi[0], roof, pi[1]), (qi[0], roof, qi[1]), (qi[0], y1, qi[1]), (pi[0], y1, pi[1]), (-n[0], 0.0, -n[2]), uv, trim)
        mm.quad((p[0], y1, p[1]), (q[0], y1, q[1]), (qi[0], y1, qi[1]), (pi[0], y1, pi[1]), (0.0, 1.0, 0.0), uv, trim)
    crown = h >= 40 and rnd.random() < 0.65
    col = rnd.randrange(4)
    for e in es:
        if e[2] < 2.2:
            continue
        ledge(mm if h > 28 else md, e, roof - 0.28, roof + 0.02, 0.2, trim)
        if h > 5.0:
            ledge(md, e, 4.32 + g, 4.58 + g, 0.26, trim)
        if crown:
            ledge(mm, e, roof - 2.1, roof - 1.55, 0.14, du2(D_CROWN, col, bid))
    # ---- 阳台（公寓，10~34 米高，最长的两条朝外的边）
    if res and 9.5 <= h <= 34:
        cand = [e for e in es if e[2] >= 6.5 and not cx.is_(cx.bmask, (e[0][0] + e[1][0]) / 2 + e[4][0] * 2.5, (e[0][1] + e[1][1]) / 2 + e[4][1] * 2.5)]
        for e in sorted(cand, key=lambda e: -e[2])[:2]:
            p, q, el, d, n, _ = e
            for k in range(2, int((h - 1.0) / 3.0)):
                y = g + 3.0 * k
                s0, s1 = 0.8, el - 0.8
                D = 1.15
                ledge(md, e, y - 0.16, y + 0.03, D, du2(D_SLAB, sty, bid), s0, s1)
                a = (p[0] + d[0] * s0, p[1] + d[1] * s0)
                bb = (p[0] + d[0] * s1, p[1] + d[1] * s1)
                ao, bo = (a[0] + n[0] * D, a[1] + n[1] * D), (bb[0] + n[0] * D, bb[1] + n[1] * D)
                L = s1 - s0
                for sg in (1, -1):
                    t = 0.03 * sg
                    md.quad((ao[0] + n[0] * t, y, ao[1] + n[1] * t), (bo[0] + n[0] * t, y, bo[1] + n[1] * t), (bo[0] + n[0] * t, y + 1.05, bo[1] + n[1] * t),
                            (ao[0] + n[0] * t, y + 1.05, ao[1] + n[1] * t), (n[0] * sg, 0.0, n[1] * sg), ((0, 0), (L, 0), (L, 1.05), (0, 1.05)), du2(D_RAIL, sty, bid))
                # 两头 + 每 6.8 米一道隔板
                for s in [0.0] + [float(x) for x in np.arange(6.8, L - 2.0, 6.8)] + [L]:
                    w0 = (a[0] + d[0] * s, a[1] + d[1] * s)
                    w1 = (w0[0] + n[0] * D, w0[1] + n[1] * D)
                    hh = 1.05 if s in (0.0, L) else 2.3
                    for sg in (1, -1):
                        md.quad((w0[0], y, w0[1]), (w1[0], y, w1[1]), (w1[0], y + hh, w1[1]), (w0[0], y + hh, w0[1]), (d[0] * sg, 0.0, d[1] * sg),
                                ((0, 0), (D, 0), (D, hh), (0, hh)), du2(D_SLAB, sty, bid))
                cx.count("阳台")
    # ---- 雨棚 / 自动售货机（贴着店面，6 米一间，和着色器里的店面对齐）
    if h > 4.2:
        for e in es:
            p, q, el, d, n, per = e
            if el < 4.5:
                continue
            for sx in range(int(math.ceil((per - 0.1) / 6.0)), int((per + el) / 6.0) + 1):
                s0, s1 = sx * 6.0 + 0.1 - per, sx * 6.0 + 5.1 - per
                if s0 < 0.1 or s1 > el - 0.1:
                    continue
                mx, mz = p[0] + d[0] * (s0 + s1) / 2, p[1] + d[1] * (s0 + s1) / 2
                if cx.is_(cx.bmask, mx + n[0] * 2.4, mz + n[1] * 2.4):
                    continue
                r = rnd.random()
                if r < 0.26:
                    y1, y0, D = g + 3.5, g + 3.0, 1.35

                    def A(s, o, y):
                        return (p[0] + d[0] * s + n[0] * o, y, p[1] + d[1] * s + n[1] * o)
                    u2 = du2(D_AWN, rnd.randrange(5), bid)
                    nn = (n[0] * 0.35, 0.94, n[1] * 0.35)
                    uv = ((0, 0), (5, 0), (5, D), (0, D))
                    md.quad(A(s0, 0, y1), A(s1, 0, y1), A(s1, D, y0), A(s0, D, y0), nn, uv, u2)
                    md.quad(A(s0, 0, y1 - 0.06), A(s1, 0, y1 - 0.06), A(s1, D, y0 - 0.06), A(s0, D, y0 - 0.06), (-nn[0], -nn[1], -nn[2]), uv, u2)
                    md.quad(A(s0, D, y0 - 0.32), A(s1, D, y0 - 0.32), A(s1, D, y0), A(s0, D, y0), (n[0], 0.0, n[1]), ((0, 0), (5, 0), (5, 0.3), (0, 0.3)), u2)
                    cx.count("雨棚")
                elif r < 0.34:
                    for q_ in range(rnd.choice((1, 2))):
                        s = s0 + 0.8 + q_ * 1.2
                        x, z = p[0] + d[0] * s + n[0] * 0.42, p[1] + d[1] * s + n[1] * 0.42
                        gy = T.at(x, z)
                        md.box((x, gy + 0.92, z), (0.5, 0.95, 0.36), du2(D_METAL, 1 + rnd.randrange(3)), ax(d))
                        f = (x + n[0] * 0.375, z + n[1] * 0.375)
                        # 从外面看，右手边 = (nz, -nx) = -d
                        md.quad((f[0] + d[0] * 0.46, gy + 0.12, f[1] + d[1] * 0.46), (f[0] - d[0] * 0.46, gy + 0.12, f[1] - d[1] * 0.46),
                                (f[0] - d[0] * 0.46, gy + 1.8, f[1] - d[1] * 0.46), (f[0] + d[0] * 0.46, gy + 1.8, f[1] + d[1] * 0.46),
                                (n[0], 0.0, n[1]), ((0, 0), (1, 0), (1, 1), (0, 1)), du2(D_VEND, rnd.randrange(3)))
                        cx.spill.append((x + n[0] * 1.2, z + n[1] * 1.2, 2.6, (0.75, 0.9, 1.0), 0.5))
                        cx.count("自动售货机")
    # ---- 楼顶
    if area < 45:
        return
    dt, lo = roof_spots(rt)
    u = max(es, key=lambda e: e[2])[3]

    def spot(r0, r1=1e9):
        ys, xs_ = np.nonzero((dt >= r0) & (dt < r1))
        if len(ys) == 0:
            return None
        k = rnd.randrange(len(ys))
        return (float(xs_[k] + lo[0] + 0.5), float(ys[k] + lo[1] + 0.5))

    def box(c, hu, hv, y0, y1, u2, solid=True, near=False):
        (md if near else mm).box((c[0], (y0 + y1) / 2, c[1]), (hu, (y1 - y0) / 2, hv), u2, ax(u))
        if solid:
            cx.block(c, u, hu, hv, y1)
    if h >= 28:
        j, i = divmod(int(np.argmax(dt)), dt.shape[1])
        r = float(dt[j, i])
        c = (i + lo[0] + 0.5, j + lo[1] + 0.5)
        if r > 4:
            s = min(r * 0.62, 11.0)
            y1 = roof + (3.2 if h < 60 else 5.0)
            box(c, s, s * 0.72, roof, y1, du2(D_PENT, sty, bid))
            box(c, s * 0.5, s * 0.36, y1, y1 + 1.8, du2(D_PENT, sty, bid))
            if h >= 45:
                H = 9.0 + h * 0.08
                mm.bar((c[0], y1 + 1.8, c[1]), (c[0], y1 + 1.8 + H, c[1]), 0.35, du2(D_METAL, 0.0, bid))
                mm.box((c[0], y1 + 2.0 + H, c[1]), (0.35, 0.35, 0.35), (float(7 * 32), 0.0))
            cx.count("楼顶机房")
        for _ in range(3):
            c = spot(2.4)
            if c:
                box(c, 1.3, 0.9, roof, roof + 1.5, du2(D_AC, 0.0, bid), near=True)
    elif not b.get("clean"):
        if h >= 9 and area >= 120:
            c = spot(2.6)
            if c:
                box(c, 1.6, 1.3, roof, roof + 2.5, du2(D_PENT, sty, bid))
                cx.count("楼顶梯屋")
        if area >= 150 and rnd.random() < 0.4:
            c = spot(2.4)
            if c:
                for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    mm.bar((c[0] + sx * 0.75, roof, c[1] + sz * 0.75), (c[0] + sx * 0.75, roof + 1.2, c[1] + sz * 0.75), 0.14, du2(D_METAL, 0.0, bid))
                cylinder(mm, c, 1.15, roof + 1.2, roof + 3.0, du2(D_TANK, 0.0, bid))
                cx.block(c, u, 1.0, 1.0, roof + 3.0)
                cx.count("水箱")
        for _ in range(rnd.choice((1, 2, 2, 3))):
            c = spot(1.3, 2.6)
            if c:
                box(c, 0.55, 0.32, roof + 0.08, roof + 0.92, du2(D_AC, 0.0, bid), solid=False, near=True)
        if rnd.random() < 0.3:
            c = spot(1.4)
            if c:
                md.bar((c[0], roof, c[1]), (c[0], roof + 3.6, c[1]), 0.09, du2(D_METAL, 0.0, bid))
                for k in range(3):
                    y = roof + 2.3 + k * 0.5
                    md.bar((c[0] - u[0] * 0.8, y, c[1] - u[1] * 0.8), (c[0] + u[0] * 0.8, y, c[1] + u[1] * 0.8), 0.06, du2(D_METAL, 0.0, bid))


# ================================================================ 街上的东西

def street_props(cx, RLO, lines, streets_u, streets_v):
    """战斗街区：小街边的电线杆 + 电线、路口的斑马线"""
    T, rnd = cx.T, cx.rnd
    O, U, V = RLO["O"], RLO["U"], RLO["V"]
    for p, q, w in lines:
        if w > 18.5:
            continue
        p, q = np.asarray(p, float), np.asarray(q, float)
        L = float(np.hypot(*(q - p)))
        d = (q - p) / L
        n = np.array([-d[1], d[0]])
        prev = None
        s = 8.0
        while s < L:
            c = p + d * s + n * (w / 2 - 0.9)
            s += 27.0
            ok = cx.is_(RLO["street_mask"], *c) and not cx.is_(RLO["asph"], *c) and not cx.is_(RLO["disk"], *c) and not cx.is_(cx.bmask, *c)
            if not ok:
                prev = None
                continue
            if not np.isnan(cx.solid[int(c[1] + HALF), int(c[0] + HALF)]):
                continue
            g = T.at(*c)
            m = cx.m_det(*c)
            m.bar((c[0], g - 0.3, c[1]), (c[0], g + 9.6, c[1]), 0.32, du2(D_METAL, 4))
            for y, hw in ((9.0, 1.0), (8.2, 0.75)):
                m.box((c[0], g + y, c[1]), (hw, 0.07, 0.07), du2(D_METAL, 4), ax(tuple(n)))
            if rnd.random() < 0.6:
                cylinder(m, (c[0] + n[0] * 0.5, c[1] + n[1] * 0.5), 0.34, g + 6.9, g + 7.9, du2(D_METAL, 5), k=8)
            if prev is not None and math.dist(prev[0], c) < 60:
                for y, o in ((9.1, 0.9), (9.1, -0.9), (8.3, 0.6), (7.2, 0.15)):
                    a = np.array([prev[0][0] + n[0] * o, prev[1] + y, prev[0][1] + n[1] * o])
                    b = np.array([c[0] + n[0] * o, g + y, c[1] + n[1] * o])
                    K = 6
                    sag = 0.55 + 0.25 * rnd.random()
                    pts = [a + (b - a) * (k / K) - np.array([0, 4 * sag * (k / K) * (1 - k / K), 0]) for k in range(K + 1)]
                    for x0, x1 in zip(pts[:-1], pts[1:]):
                        m.bar(tuple(x0), tuple(x1), 0.05, du2(D_METAL, 5))
            prev = (c, g)
            cx.count("电线杆")
    # 斑马线：街网每个路口四边
    for u, wu in streets_u:
        for v, wv in streets_v:
            for (sg, along, acr, w_road, off) in ((1, U, V, wv, wu / 2), (-1, U, V, wv, wu / 2), (1, V, U, wu, wv / 2), (-1, V, U, wu, wv / 2)):
                c = O + U * u + V * v + along * sg * (off + 1.6)
                half = w_road / 2 - 3.4
                if not cx.is_(RLO["asph"], *c) or math.dist(c, O) < 52:
                    continue
                k = -half
                while k < half:
                    a = c + acr * (k + 0.3)
                    if cx.is_(RLO["asph"], *a):
                        cs = [a + along * sx * 1.5 + acr * sz * 0.27 for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                        pts = [(float(x[0]), T.at(*x) + 0.05, float(x[1])) for x in cs]
                        cx.m_det(*a).quad(*pts, (0.0, 1.0, 0.0), ((0, 0), (3, 0), (3, 0.5), (0, 0.5)), du2(D_ZEBRA))
                        cx.count("斑马线条")
                    k += 1.05


def crystals(cx, plaza, avoid, pick, rng, every=66.0, dmin=9, fmin=10, sc=1.0):
    """清空的广场 / 战斗街区的空当：从地里扎出来的红晶簇（当掩体），约 every 米一簇"""
    T, rnd = cx.T, cx.rnd
    din = cv2.distanceTransform(plaza.astype(np.uint8), cv2.DIST_L2, 5)
    free = cv2.distanceTransform((~cx.bmask).astype(np.uint8), cv2.DIST_L2, 5)
    ok = (din > dmin) & (free > fmin) & np.isnan(cx.solid)
    ok[:45] = ok[-45:] = False
    ok[:, :45] = ok[:, -45:] = False
    ys, xs = np.nonzero(ok)
    for x, y in pick(list(zip(xs + 0.5, ys + 0.5)), every, rng):
        c = (x - HALF, y - HALF)
        if any(math.dist(c, a[:2]) < a[2] for a in avoid):
            continue
        g = T.at(*c)
        m = cx.m_main(*c)
        k = rnd.randint(4, 6)
        for i in range(k):
            a = math.tau * i / (k - 1) + rnd.uniform(-0.4, 0.4)
            main = i == 0
            r0 = 0.0 if main else rnd.uniform(0.8, 1.5)
            H = (rnd.uniform(4.2, 6.4) if main else rnd.uniform(1.6, 3.4)) * sc
            rad = (rnd.uniform(0.75, 1.05) if main else rnd.uniform(0.4, 0.65)) * sc
            tilt = 0.12 if main else rnd.uniform(0.3, 0.6)
            o = np.array([c[0] + math.cos(a) * r0, g - 0.5, c[1] + math.sin(a) * r0])
            dr = np.array([math.cos(a) * tilt, 1.0, math.sin(a) * tilt])
            dr /= np.linalg.norm(dr)
            e1 = np.cross(dr, [0.3, 0.1, 0.9])
            e1 /= np.linalg.norm(e1)
            e2 = np.cross(dr, e1)
            K = 5
            ang = [math.tau * q / K for q in range(K)]
            ring0 = [o + (e1 * math.cos(t) + e2 * math.sin(t)) * rad * 0.8 for t in ang]
            ring1 = [o + dr * H * 0.68 + (e1 * math.cos(t) + e2 * math.sin(t)) * rad for t in ang]
            tip = o + dr * (H + 0.5)
            for q in range(K):
                q2 = (q + 1) % K
                mid = (ring0[q] + ring0[q2]) / 2 - o
                nn = np.cross(ring1[q2] - ring0[q], ring1[q] - ring0[q2])
                nn = nn / (np.linalg.norm(nn) or 1)
                nn = nn if nn @ mid > 0 else -nn
                m.quad(tuple(ring0[q]), tuple(ring0[q2]), tuple(ring1[q2]), tuple(ring1[q]), tuple(nn), ((0, 0), (1, 0), (1, 0.68), (0, 0.68)), du2(D_CRYSTAL, q))
                n2 = np.cross(ring1[q2] - ring1[q], tip - ring1[q])
                n2 = n2 / (np.linalg.norm(n2) or 1)
                n2 = n2 if n2 @ mid > 0 else -n2
                m.tri(tuple(ring1[q]), tuple(ring1[q2]), tuple(tip), tuple(n2), (0, 0.68), (1, 0.68), (0.5, 1.0), du2(D_CRYSTAL, q))
        cx.block(c, (1.0, 0.0), 1.5, 1.5, g + 3.0 * sc)
        cx.spill.append((c[0], c[1], 5.5 * sc, (1.0, 0.22, 0.30), 0.8))
        cx.count("红晶簇")


# ================================================================ 霓虹

NEON = [(1.0, 0.25, 0.60), (0.25, 0.90, 1.0), (0.66, 0.42, 1.0), (1.0, 0.70, 0.25), (1.0, 0.25, 0.25), (0.35, 1.0, 0.70), (1.0, 0.82, 0.95), (0.35, 0.55, 1.0)]
VERT = ["居酒屋", "ラーメン", "寿司", "丹药铺", "喫茶店", "法宝行", "カラオケ", "焼肉", "书店", "飞剑维修", "温泉", "夜市", "灵符堂", "道场", "电玩城", "旅館",
        "烧鸟", "武具屋", "古着", "占卜", "酒場", "和菓子", "影楼", "拳馆", "唱片", "药局", "异能屋", "剪刀铺", "麻辣烫", "小钢珠", "咖啡", "花店"]
HORI = ["深夜食堂", "异能用品店", "月下酒场", "飞剑快修", "丹药・灵符", "星屑ラーメン", "红叶喫茶", "格斗俱乐部", "学院购买部", "御剑驾校", "东麻布市场", "二十四时营业",
        "夜樱花店", "电波唱片", "铁塔前书店", "赤晶研究所", "うどん一番星", "风见理发", "虚空便利店", "芝公园食堂", "雷光拳馆", "云海旅社", "猫又古董", "银河ゲーム",
        "灵能诊所", "紫夜咖啡", "斩铁刀具", "霓虹裁缝", "彗星影院", "空港快递", "朝雾茶屋", "百鬼夜行"]
TICKER = ["【超能学院广播站】今夜东京塔上空有红晶碎片漂浮，请各位学员结伴行动　◆　东麻布中央擂台现已开放，欢迎前来切磋　◆　",
          "【空域提醒】御剑飞行请保持在五百六十米以下，飞得更高将返回主城　◆　首都高环状线通行正常，桥面桥下均可通行　◆　",
          "【天气】今夜晴，东南风二级，适合练剑　◆　铁塔大展望台视野良好，推荐登塔观景　◆　收到请回复，收到请回复　◆　",
          "【学院通知】破损的红晶请勿徒手触碰　◆　夜间巡逻队招募中，报名请到增上寺门前集合　◆　本站二十四小时为您播报　◆　"]
# 面的编码 UV2.x = 种类 + 8 × 图号 + 512 × 颜色 + 4096 × 相位；UV2.y = 宽高比。种类：0 框 1 竖牌 2 横牌 3 轮播画面 4 滚动字幕


def ncode(kind, slot, color, phase):
    return float(kind + 8 * (slot % 64) + 512 * (color % 8) + 4096 * (phase % 16))


NFRAME = (ncode(0, 0, 0, 0), 1.0)
NBID = 256.0                     # UV2.y = 宽高比 + 256 × (楼号 + 1)；0 = 不挂在楼上。以后楼塌了，着色器照这个把招牌一起收掉
_own = [0]                       # 正在给哪栋楼挂招牌（楼号 + 1）


def nframe():
    return (NFRAME[0], 1.0 + NBID * _own[0])


def face(m, c, n, w, h, code, asp=None):
    """立着的一块面：中心 c、朝 n（水平）、宽 w 高 h；UV 左上 (0,0)。从 n 那头看过来，右手边 = (nz, -nx)"""
    r = (n[1], -n[0])

    def P(sx, sy):
        return (c[0] + r[0] * sx * w / 2, c[1] + sy * h / 2, c[2] + r[1] * sx * w / 2)
    m.quad(P(-1, -1), P(1, -1), P(1, 1), P(-1, 1), (n[0], 0.0, n[1]), ((0, 1), (1, 1), (1, 0), (0, 0)), (code, (asp if asp is not None else w / h) + NBID * _own[0]))


def nbox(m, c, u, hu, hy, hv):
    m.box(c, (hu, hy, hv), nframe(), ax(u))


def neon(cx, blds, RLO, spawn, tower):
    rnd = cx.rnd
    O = RLO["O"]
    hot = [(O[0], O[1], 230.0), (spawn[0], spawn[1], 150.0), (tower[0], tower[1], 200.0)]      # 这几处附近多放

    def heat(x, z):
        return max(max(0.0, 1.0 - math.dist((x, z), (a, b)) / r) for a, b, r in hot)

    def facing_road(e, reach=16):
        mx, mz = (e[0][0] + e[1][0]) / 2, (e[0][1] + e[1][1]) / 2
        for s in range(2, reach):
            x, z = mx + e[4][0] * s, mz + e[4][1] * s
            if cx.is_(cx.bmask, x, z):
                return 0
            if cx.is_(cx.road, x, z) or cx.is_(RLO["street_mask"], x, z) or cx.is_(RLO["boss_mask"], x, z):
                return s
        return 0

    screens = []
    for b in blds:
        if b.get("temple") or b.get("mori") or b["name"] == "Foot Town":
            continue
        rt = b["rt"]
        _own[0] = rt["bid"] + 1
        g, roof, h = rt["g"], rt["roof"], b["h"]
        es = edges(rt["outer"])
        in_z = cx.is_(RLO["zone"], *rt["outer"][0])
        road_es = [e for e in es if e[2] >= 5.0 and facing_road(e)]
        for e in road_es:
            p, q, el, d, n, per = e
            mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
            ht = heat(*mid)
            # 竖招牌：靠一头的墙角，伸出墙外
            if h >= 6.4 and rnd.random() < (0.30 + 0.45 * ht if in_z else 0.16 + 0.35 * ht):
                for s in ([1.3] if el < 16 else [1.3, el - 1.3]):
                    w = 1.15 if h < 12 else (1.5 if h < 24 else 1.9)
                    hh = min(w * 4.0, h - 4.9 + 0.8)
                    if hh < 2.4:
                        continue
                    w = hh / 4.0
                    y = g + 4.9 + hh / 2 + (rnd.uniform(0, max(0.0, min(h - 5.5 - hh, 6.0))) if h > 12 else 0.0)
                    x, z = p[0] + d[0] * s + n[0] * (0.28 + w / 2), p[1] + d[1] * s + n[1] * (0.28 + w / 2)
                    m = cx.m_neo(x, z)
                    col, slot, ph = rnd.randrange(8), rnd.randrange(32), rnd.randrange(16)
                    nbox(m, (x, y, z), n, w / 2 + 0.07, hh / 2 + 0.07, 0.16)
                    for sg in (1, -1):
                        face(m, (x + d[0] * 0.175 * sg, y, z + d[1] * 0.175 * sg), (d[0] * sg, d[1] * sg), w, hh, ncode(1, slot, col, ph))
                    for yy in (y - hh * 0.32, y + hh * 0.32):
                        m.box((x - n[0] * (w / 2 + 0.16), yy, z - n[1] * (w / 2 + 0.16)), (0.2, 0.05, 0.05), nframe(), ax(n))
                    cx.spill.append((x + n[0] * 1.5, z + n[1] * 1.5, 5.0, NEON[col], 0.42))
                    cx.count("竖招牌")
            # 店头横招牌：6 米一间，对齐店面
            if h >= 5.0:
                for sx in range(int(math.ceil((per - 0.1) / 6.0)), int((per + el) / 6.0) + 1):
                    s0, s1 = sx * 6.0 + 0.25 - per, sx * 6.0 + 4.95 - per
                    if s0 < 0.1 or s1 > el - 0.1 or rnd.random() > (0.40 if in_z else 0.2) + 0.25 * ht:
                        continue
                    w = s1 - s0
                    hh = w / 4.0
                    x, z = p[0] + d[0] * (s0 + s1) / 2, p[1] + d[1] * (s0 + s1) / 2
                    y = g + 3.62 + hh / 2
                    m = cx.m_neo(x, z)
                    col = rnd.randrange(8)
                    nbox(m, (x + n[0] * 0.14, y, z + n[1] * 0.14), d, w / 2 + 0.06, hh / 2 + 0.06, 0.14)
                    face(m, (x + n[0] * 0.3, y, z + n[1] * 0.3), n, w, hh, ncode(2, rnd.randrange(32), col, rnd.randrange(16)))
                    cx.spill.append((x + n[0] * 2.0, z + n[1] * 2.0, 4.2, NEON[col], 0.32))
                    cx.count("横招牌")
        # 楼顶广告牌
        if 6.5 <= h <= 48 and road_es and not b.get("clean"):
            e = max(road_es, key=lambda e: e[2] + 12 * heat(*e[0]))
            p, q, el, d, n, per = e
            mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
            if el >= 7.5 and rnd.random() < 0.18 + 0.5 * heat(*mid):
                w = min(el * 0.82, 15.0)
                kind = 2 if rnd.random() < 0.6 else 3
                asp = 4.0 if kind == 2 else 16.0 / 9.0
                hh = min(w / asp, 7.0)
                w = hh * asp
                y = roof + 1.5 + hh / 2
                x, z = mid[0] - n[0] * 0.9, mid[1] - n[1] * 0.9
                m = cx.m_neo(x, z)
                nbox(m, (x - n[0] * 0.2, y, z - n[1] * 0.2), d, w / 2 + 0.15, hh / 2 + 0.15, 0.18)
                face(m, (x, y, z), n, w, hh, ncode(kind, rnd.randrange(32 if kind == 2 else 16), rnd.randrange(8), rnd.randrange(16)))
                for s in np.linspace(-w / 2 + 0.5, w / 2 - 0.5, max(int(w / 3), 2)):
                    bx, bz = x + d[0] * s - n[0] * 0.25, z + d[1] * s - n[1] * 0.25
                    m.bar((bx, roof, bz), (bx, y, bz), 0.16, nframe())
                    m.bar((bx - n[0] * 1.5, roof, bz - n[1] * 1.5), (bx, y, bz), 0.12, nframe())
                cx.count("楼顶广告")
        # LED 大屏候选：20 米以上的楼、朝着广场 / 出生点 / 大路的长墙
        if h >= 20 and area_of(rt["outer"]) > 180:
            for e in es:
                if e[2] < 10:
                    continue
                mid = ((e[0][0] + e[1][0]) / 2, (e[0][1] + e[1][1]) / 2)
                if any(cx.is_(cx.bmask, mid[0] + e[4][0] * s, mid[1] + e[4][1] * s) for s in (4, 8, 12)):
                    continue
                sc = 0.0
                for a, bz, r in hot:
                    v = (a - mid[0], bz - mid[1])
                    L = math.hypot(*v) or 1.0
                    dot = (v[0] * e[4][0] + v[1] * e[4][1]) / L
                    if dot > 0.35:
                        sc = max(sc, dot * max(0.0, 1.0 - L / (r * 1.5)) + 0.05)
                if facing_road(e, 24):
                    sc += 0.12
                if sc > 0.1:
                    screens.append((sc + rnd.random() * 0.05, e, g, h, _own[0]))
    # 大屏：分数高的先放，彼此隔 45 米以上，最多 16 块
    screens.sort(key=lambda t: -t[0])
    put = []
    for sc, e, g, h, own in screens:
        _own[0] = own
        p, q, el, d, n, per = e
        mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
        if len(put) >= 16 or any(math.dist(mid, o) < 45 for o in put):
            continue
        w = min(el * 0.84, 24.0, (h - 9.0) / 0.5625 * 0.9)
        if w < 8:
            continue
        put.append(mid)
        hh = w * 0.5625
        tk = max(w / 13.0, 0.9)
        y = min(g + max(8.0, h * 0.5), g + h - hh / 2 - 1.5)
        y = max(y, g + 6.0 + tk + hh / 2)
        m = cx.m_neo(*mid)
        x, z = mid[0] + n[0] * 0.5, mid[1] + n[1] * 0.5
        nbox(m, (mid[0] + n[0] * 0.22, y - tk / 2, mid[1] + n[1] * 0.22), d, w / 2 + 0.3, (hh + tk) / 2 + 0.4, 0.22)
        face(m, (x, y, z), n, w, hh, ncode(3, rnd.randrange(16), 0, rnd.randrange(16)))
        face(m, (x, y - hh / 2 - tk / 2 - 0.1, z), n, w, tk, ncode(4, rnd.randrange(4), rnd.choice((0, 1, 3, 6)), rnd.randrange(16)))
        cx.spill.append((mid[0] + n[0] * 8, mid[1] + n[1] * 8, 11.0, (0.75, 0.6, 1.0), 0.4))
        cx.count("LED大屏")
    _own[0] = 0
    # 擂台的播报：正对铁塔的大街口两边各立一块大屏（像门柱，铁塔从中间露出来）+ 头顶一圈滚动字幕（离地 15 米，不挡打架）
    u, v = RLO["to_t"], np.array([-RLO["to_t"][1], RLO["to_t"][0]])
    for k, sg in enumerate((1, -1)):
        c = O + u * 34.0 + v * sg * 22.0
        g = cx.T.at(*c)
        m = cx.m_neo(*c)
        n = (O - c) / np.hypot(*(O - c))
        n = (float(n[0]), float(n[1]))
        d = (-n[1], n[0])
        w, hh, tk = 11.2, 6.3, 1.15
        y = g + 5.2 + tk + hh / 2
        nbox(m, (c[0], y - tk / 2, c[1]), d, w / 2 + 0.3, (hh + tk) / 2 + 0.35, 0.3)
        face(m, (c[0] + n[0] * 0.36, y, c[1] + n[1] * 0.36), n, w, hh, ncode(3, k * 8, 0, k * 8))
        face(m, (c[0] + n[0] * 0.36, y - hh / 2 - tk / 2 - 0.08, c[1] + n[1] * 0.36), n, w, tk, ncode(4, k * 2, k, 0))
        face(m, (c[0] - n[0] * 0.36, y, c[1] - n[1] * 0.36), (-n[0], -n[1]), w, hh, ncode(3, k * 8 + 4, 0, k * 8 + 3))
        for s_ in (-w / 2 + 0.6, w / 2 - 0.6):
            x, z = c[0] + d[0] * s_, c[1] + d[1] * s_
            m.box((x, g + 3.0, z), (0.38, 3.4, 0.38), nframe(), ax(d))
            cx.block((x, z), d, 0.7, 0.7, g + 12.5)
        cx.spill.append((c[0] + n[0] * 6, c[1] + n[1] * 6, 11.0, (0.80, 0.55, 1.0), 0.45))
        cx.count("擂台大屏")
    ticker_ring(cx, O, cx.T.at(*O) + 15.0, 15.0, 1.5, 0, 0, 56)
    # 铁塔大展望台底下一圈：全城都看得见的播报
    ticker_ring(cx, tower, cx.T.at(*tower) + 128.0, 27.0, 4.2, 0, 3, 72)
    cx.spill.append((O[0], O[1], 18.0, (0.9, 0.35, 0.75), 0.28))


def ticker_ring(cx, O, y0, R, tk, slot, col, K):
    """一圈滚动字幕（内外两面）"""
    m = cx.m_neo(O[0], O[1])
    tot = 2 * R * math.sin(math.pi / K) * K
    for k in range(K):
        a0, a1 = math.tau * k / K, math.tau * (k + 1) / K
        p0, p1 = (O[0] + R * math.cos(a0), O[1] + R * math.sin(a0)), (O[0] + R * math.cos(a1), O[1] + R * math.sin(a1))
        am = (a0 + a1) / 2
        for sg in (1, -1):
            # 从外面看，角度增大的方向在左边 → 外圈 u 递减
            ua, ub = (1 - k / K, 1 - (k + 1) / K) if sg > 0 else (k / K, (k + 1) / K)
            m.quad((p0[0], y0 - tk / 2, p0[1]), (p1[0], y0 - tk / 2, p1[1]), (p1[0], y0 + tk / 2, p1[1]), (p0[0], y0 + tk / 2, p0[1]),
                   (math.cos(am) * sg, 0.0, math.sin(am) * sg), ((ua, 1), (ub, 1), (ub, 0), (ua, 0)), (ncode(4, slot, col, 0), tot / tk))
    cx.count("环形字幕")


def lanterns(cx, a, b, off, step):
    """参道两边的石灯笼：从 a 到 b，离中线 off、每 step 一对（底座 + 竿 + 火袋 + 笠）"""
    a, b = np.asarray(a, float), np.asarray(b, float)
    L = float(np.hypot(*(b - a)))
    d = (b - a) / L
    n = np.array([-d[1], d[0]])
    s = 0.0
    while s <= L:
        for sg in (1, -1):
            c = a + d * s + n * sg * off
            j, i = int(c[1] + HALF), int(c[0] + HALF)
            if not np.isnan(cx.solid[j - 1:j + 2, i - 1:i + 2]).all():
                continue
            g = cx.T.at(*c)
            m = cx.m_main(*c)
            axx = ax((float(d[0]), float(d[1])))
            x, z = float(c[0]), float(c[1])
            st = du2(D_CONC, 5)
            m.box((x, g + 0.15, z), (0.62, 0.35, 0.62), st, axx)
            m.box((x, g + 1.0, z), (0.26, 0.6, 0.26), st, axx)
            m.box((x, g + 1.68, z), (0.50, 0.10, 0.50), st, axx)
            m.box((x, g + 2.06, z), (0.36, 0.28, 0.36), du2(D_LANT), axx)
            m.box((x, g + 2.42, z), (0.66, 0.09, 0.66), st, axx)
            m.box((x, g + 2.58, z), (0.36, 0.10, 0.36), st, axx)
            cx.block((x, z), (float(d[0]), float(d[1])), 0.75, 0.75, g + 2.6)
            cx.spill.append((x, z, 4.5, (1.0, 0.62, 0.26), 0.75))
            cx.count("石灯笼")
        s += step


# ================================================================ 霓虹的图

def _fit(text, w, h, vertical):
    """最大能放下的字号"""
    for sz in range(int(min(w, h) * 2), 8, -2):
        f = ImageFont.truetype(FONT, sz)
        if vertical:
            if sz <= w and sz * 1.04 * len(text) <= h:
                return f, sz
        else:
            bb = f.getbbox(text)
            if bb[2] - bb[0] <= w and sz <= h:
                return f, sz
    return ImageFont.truetype(FONT, 10), 10


def _sign(text, w, h, vertical):
    """一块字牌 → RGB：R = 字的白芯（字往里缩）、G = 字、B = 边框灯管"""
    S = 2
    im = Image.new("L", (w * S, h * S), 0)
    d = ImageDraw.Draw(im)
    pad = int(min(w, h) * 0.17) * S
    f, sz = _fit(text, w * S - 2 * pad, h * S - 2 * pad, vertical)
    if vertical:
        step = min(sz * 1.12, (h * S - 2 * pad) / len(text))
        y = (h * S - step * len(text)) / 2 + step / 2
        for ch in text:
            if ch == "ー":                # 竖排的长音符要转 90 度
                t = Image.new("L", (sz, sz), 0)
                ImageDraw.Draw(t).text((sz / 2, sz / 2), ch, font=f, fill=255, anchor="mm")
                t = t.rotate(90)
                im.paste(t, (int(w * S / 2 - sz / 2), int(y - sz / 2)), t)
            else:
                d.text((w * S / 2, y), ch, font=f, fill=255, anchor="mm")
            y += step
    else:
        d.text((w * S / 2, h * S / 2), text, font=f, fill=255, anchor="mm")
    fill = np.array(im.resize((w, h), Image.LANCZOS))
    core = cv2.GaussianBlur(cv2.erode(np.array(im), np.ones((3 * S - 1, 3 * S - 1), np.uint8)), (0, 0), 1.0)
    core = np.array(Image.fromarray(core).resize((w, h), Image.LANCZOS))
    bo = Image.new("L", (w * S, h * S), 0)
    k = int(min(w, h) * 0.055) * S
    ImageDraw.Draw(bo).rounded_rectangle((k, k, w * S - k, h * S - k), radius=k * 2, outline=255, width=max(int(min(w, h) * 0.03) * S, 4))
    return np.stack([core, fill, np.array(bo.resize((w, h), Image.LANCZOS))], -1)


SLIDES = [
    ("超能学院广播站", "正在播报", "ON AIR", 0), ("东麻布中央擂台", "今夜开放 · 欢迎切磋", "ARENA", 4), ("东京铁塔", "333 米 · 点灯中", "TOWER", 3),
    ("红晶警戒", "芝公园一带 · 二级", "WARNING", 4), ("空域提醒", "御剑请低于 560 米", "SKY", 1), ("今夜天气", "晴 · 东南风二级", "WEATHER", 7),
    ("首都高环状线", "通行正常", "TRAFFIC", 5), ("新学期招生", "超能学院欢迎你", "JOIN US", 2), ("百鬼夜行祭", "本周末 · 增上寺", "FESTIVAL", 0),
    ("飞剑快修", "立等可取 · 包你起飞", "SWORD", 1), ("深夜食堂", "营业至天亮", "MIDNIGHT", 3), ("银河电玩", "新机台入荷", "GAME", 5),
    ("夜间巡逻队", "招募中 · 待遇优厚", "PATROL", 7), ("灵符大甩卖", "买三送一", "SALE", 4), ("猫又占卜", "今夜大吉", "LUCKY", 2), ("请文明御剑", "礼让行人", "NOTICE", 6)]


def _slide(i, title, sub, en, col):
    W, H, S = 512, 288, 2
    c1 = np.array(NEON[col])
    c2 = np.array(NEON[(col + 2 + i % 3) % 8])
    im = Image.new("RGB", (W * S, H * S))
    d = ImageDraw.Draw(im)

    def rgb(c, k=1.0):
        return tuple(int(max(0, min(255, v * 255 * k))) for v in c)
    d.rectangle((0, 0, W * S, H * S), fill=rgb(c1 * 0.14 + np.array((0.04, 0.02, 0.10))))
    kind = i % 4
    if kind == 0:
        for k in range(9, 0, -1):
            r = k * 46 * S
            d.ellipse((W * S * 0.80 - r, H * S * 0.5 - r, W * S * 0.80 + r, H * S * 0.5 + r), fill=rgb(c1 * (0.16 + 0.09 * (k % 2)) + c2 * 0.03 * k))
    elif kind == 1:
        for k in range(14):
            x = (k * 62 - 120) * S
            d.polygon([(x, H * S), (x + 34 * S, H * S), (x + 234 * S, 0), (x + 200 * S, 0)], fill=rgb(c1 * 0.30 if k % 2 else c2 * 0.18))
    elif kind == 2:
        # 铁塔剪影
        cx_, bt = W * S * 0.82, H * S
        d.ellipse((cx_ - 110 * S, 30 * S, cx_ + 110 * S, 250 * S), fill=rgb(c2, 0.55))
        d.polygon([(cx_ - 62 * S, bt), (cx_ - 30 * S, 150 * S), (cx_ - 9 * S, 60 * S), (cx_, 8 * S), (cx_ + 9 * S, 60 * S), (cx_ + 30 * S, 150 * S), (cx_ + 62 * S, bt),
                   (cx_ + 40 * S, bt), (cx_, 190 * S), (cx_ - 40 * S, bt)], fill=rgb((0.95, 0.16, 0.20)))
        d.rectangle((cx_ - 34 * S, 140 * S, cx_ + 34 * S, 158 * S), fill=(255, 245, 235))
        d.rectangle((cx_ - 14 * S, 78 * S, cx_ + 14 * S, 88 * S), fill=(255, 245, 235))
    else:
        rr = np.random.default_rng(i)
        for k in range(46):
            x, y, s = rr.uniform(0, W) * S, rr.uniform(0, H) * S, rr.uniform(8, 34) * S
            d.polygon([(x, y - s), (x + s * 0.42, y), (x, y + s), (x - s * 0.42, y)], fill=rgb(c1 * rr.uniform(0.2, 0.6) if k % 2 else c2 * rr.uniform(0.15, 0.4)))
    d.rectangle((0, 0, W * S, 34 * S), fill=rgb(c1, 0.85))
    d.text((16 * S, 17 * S), en, font=ImageFont.truetype(FONT, 22 * S), fill=(255, 255, 255), anchor="lm")
    d.text((W * S - 16 * S, 17 * S), "超能学院", font=ImageFont.truetype(FONT, 18 * S), fill=(255, 255, 255), anchor="rm")
    f, _ = _fit(title, int(W * S * 0.86), 92 * S, False)
    d.text((24 * S, 128 * S), title, font=f, fill=(255, 255, 255), anchor="lm", stroke_width=5 * S, stroke_fill=rgb(c1 * 0.25))
    d.rectangle((24 * S, 198 * S, 134 * S, 204 * S), fill=rgb(c1))
    f2, _ = _fit(sub, int(W * S * 0.8), 40 * S, False)
    d.text((24 * S, 238 * S), sub, font=f2, fill=rgb(c1 * 0.4 + 0.6), anchor="lm", stroke_width=3 * S, stroke_fill=rgb(c1 * 0.18))
    return im.resize((W, H), Image.LANCZOS)


def atlases(out_dir, check=False):
    """三张 PNG 输出到与数据目录同级的 textures，供 Godot 按原布局导入。"""
    a = np.zeros((2048, 2048, 3), np.uint8)
    for k, t in enumerate(VERT[:32]):
        x, y = (k % 16) * 128, (k // 16) * 512
        a[y:y + 512, x:x + 128] = _sign(t, 128, 512, True)
    for k, t in enumerate(HORI[:32]):
        x, y = (k % 4) * 512, 1024 + (k // 4) * 128
        a[y:y + 128, x:x + 512] = _sign(t, 512, 128, False)
    sl = Image.new("RGB", (2048, 1152))
    for k, (t, sub, en, col) in enumerate(SLIDES):
        sl.paste(_slide(k, t, sub, en, col), ((k % 4) * 512, (k // 4) * 288))
    tk = Image.new("L", (4096, 256), 0)
    f = ImageFont.truetype(FONT, 46)
    for k, t in enumerate(TICKER):
        w = int(ImageDraw.Draw(tk).textlength(t, font=f))
        # 拉成正好 4096 宽，左右接得上
        row = Image.new("L", (w, 64), 0)
        ImageDraw.Draw(row).text((0, 31), t, font=f, fill=255, anchor="lm")
        tk.paste(row.resize((4096, 64), Image.LANCZOS), (0, k * 64))
    # PF-113c：霓虹走地图美术包的正式导入，避免进场解码三张原图并在 CPU 生成多级纹理。
    texture_dir = os.path.join(os.path.dirname(os.path.normpath(out_dir)), "textures")
    # 复烘检查只在内存编码，连目录也不创建，防止 --check 意外改写已迁移的源图。
    if not check:
        os.makedirs(texture_dir, exist_ok=True)
    encoded = {}
    for im, nm in ((Image.fromarray(a), "neon_text"), (sl, "neon_slides"), (tk, "neon_ticker")):
        if check:
            import io
            target = io.BytesIO()
        else:
            target = os.path.join(texture_dir, nm + ".png")
        im.save(target, format="PNG", optimize=True)
        if check:
            encoded[nm] = target.getvalue()
    return encoded
