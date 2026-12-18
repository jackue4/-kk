"""MC-01 樱丘街区 · 商品和室内图集：content/map_shibuya/textures/mc_goods.webp（2048×2048 RGB）+ atlas_goods.json。全部程序画，自编包装。
   python _tasks/city_machi/tex_goods.py            全部重画（5 进程，几分钟）
   python _tasks/city_machi/tex_goods.py 名字前缀 …   只重画这些，其余用缓存（系统临时目录 mc_goods_cache/）拼回去
   两套画法：①平面画（Cv：形状 + 渐变 + 模糊阴影 + 字），货架、门窗、果筐用；②小光线追踪器（Room：方盒 / 圆柱 / 球 / 贴图片，吊灯和门口天光照亮，一次反弹），
   店里后墙和窗里房间用，所以透视、影子、灯光层次是真的。"""
import os, sys, json, zlib, tempfile, time
import numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont
cv2.setNumThreads(1)
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(HERE + "/../.."); OUT = ROOT + "/content/map_shibuya/textures/mc_goods.webp"; CACHE = os.path.join(tempfile.gettempdir(), "mc_goods_cache")
W = H = 2048; SS = 3; F = np.float32
FONTS = {"b": "Noto Sans SC Bold (TrueType).otf", "m": "Noto Sans SC Medium (TrueType).otf", "r": "Noto Sans SC (TrueType).otf", "s": "Source Han Serif SC Heavy (TrueType).ttf"}
_fc = {}; _cm = {}


def has(n, t):
    """这个字体有没有这几个字（思源宋体缺假名和一部分日文字，缺就换黑体）"""
    if n not in _cm:
        from fontTools.ttLib import TTFont
        _cm[n] = set(TTFont("C:/Windows/Fonts/" + FONTS[n], fontNumber=0).getBestCmap())
    return all(ord(c) in _cm[n] for c in t)
def font(n, px):
    if (n, px) not in _fc: _fc[n, px] = ImageFont.truetype("C:/Windows/Fonts/" + FONTS[n], px)
    return _fc[n, px]


# ================================================================ 颜色
def c3(c):
    if isinstance(c, str): c = c.lstrip("#"); return np.array([int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)], F)
    return np.asarray(c, F)
def mulc(c, k): return np.clip(c3(c) * np.asarray(k, F), 0, 1)
def mixc(a, b, t): return c3(a) * (1 - t) + c3(b) * t
def stops(t, st):
    x = np.array([q[0] for q in st], F); c = np.array([np.broadcast_to(c3(q[1]), 3) for q in st], F); return np.stack([np.interp(t, x, c[:, i]) for i in range(3)], -1).astype(F)
CYL = ("h", [(0, (.50, .48, .56)), (.10, (.74, .73, .80)), (.26, (1.10, 1.10, 1.08)), (.36, (1.18, 1.17, 1.13)), (.5, (1.0,) * 3), (.75, (.80, .79, .86)), (.94, (.56, .55, .66)), (1, (.66, .66, .76))])
def noise(h, w, cell, rng, octv=3):
    o = np.zeros((h, w), F); a = 1.; t = 0
    for i in range(octv): n = rng.random((max(2, int(h / cell) + 3), max(2, int(w / cell) + 3))).astype(F); o += a * cv2.resize(n, (w, h), interpolation=cv2.INTER_CUBIC); t += a; a *= .5; cell = max(cell / 2, 1.5)
    return o / t


# ================================================================ 形状：R 圆角矩形 · P 多边形 · E 椭圆 · L 折线 · S 平滑闭合曲线 · CL 平滑线
def R(x, y, w, h, r=0): return ("R", x, y, w, h, r)
def P(*p): return ("P", np.array(p, float).reshape(-1, 2))
def E(cx, cy, rx, ry): return ("E", cx, cy, rx, ry)
def L(pts, w): return ("L", np.array(pts, float).reshape(-1, 2), w)
def spline(p, n=8, closed=True):
    p = np.asarray(p, float).reshape(-1, 2); N = len(p); t = np.linspace(0, 1, n, endpoint=False)[:, None]; o = []
    g = (lambda j: p[j % N]) if closed else (lambda j: p[min(max(j, 0), N - 1)])
    for i in range(N if closed else N - 1): a, b, c, d = g(i - 1), g(i), g(i + 1), g(i + 2); o.append(.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    if not closed: o.append(p[-1:])
    return np.concatenate(o)
def S(*p, n=8): return ("P", spline(np.array(p, float).reshape(-1, 2), n))
def CL(pts, w, n=8): return ("L", spline(pts, n, False), w)
def R2(cx, cy, w, h): return P((cx - w / 2, cy - h / 2), (cx + w / 2, cy - h / 2), (cx + w / 2, cy + h / 2), (cx - w / 2, cy + h / 2))
def rot(sh, a, c=None):
    p = sh[1]; c = p.mean(0) if c is None else np.asarray(c, float); s_, c_ = np.sin(a), np.cos(a); return (sh[0], (p - c) @ np.array([[c_, s_], [-s_, c_]]) + c, *sh[2:])
def bounds(s):
    t = s[0]
    if t == "R": return s[1], s[2], s[1] + s[3], s[2] + s[4]
    if t == "E": return s[1] - s[3], s[2] - s[4], s[1] + s[3], s[2] + s[4]
    p = s[1]; w = s[2] / 2 if t == "L" else 0; return p[:, 0].min() - w, p[:, 1].min() - w, p[:, 0].max() + w, p[:, 1].max() + w


class Cv:
    """画布：W×H 逻辑单位，px_w = 成品像素宽；不给 bg 就是带透明的小件"""
    def __init__(s, W, H, px_w, bg=None, ss=SS):
        s.W, s.H = W, H; s.k = px_w * ss / W; s.w = max(2, int(round(px_w * ss))); s.h = max(2, int(round(H * s.k))); s.rgb = np.zeros((s.h, s.w, 3), F); s.a = np.zeros((s.h, s.w), F)
        if bg is not None: s.f(R(0, 0, W, H), bg)

    def mask(s, sh, X0, Y0, w, h):
        im = Image.new("L", (w, h)); d = ImageDraw.Draw(im); k = s.k; t = sh[0]
        if t == "R":
            _, x, y, ww, hh, r = sh; b = [x * k - X0, y * k - Y0, (x + ww) * k - X0 - 1, (y + hh) * k - Y0 - 1]; b[2] = max(b[0], b[2]); b[3] = max(b[1], b[3])
            if r > 0: d.rounded_rectangle(b, max(0, min(r * k, (b[2] - b[0]) / 2, (b[3] - b[1]) / 2)), 255)
            else: d.rectangle(b, 255)
        elif t == "E": _, x, y, a, b = sh; d.ellipse([(x - a) * k - X0, (y - b) * k - Y0, (x + a) * k - X0, (y + b) * k - Y0], 255)
        elif t == "P": d.polygon([tuple(q) for q in sh[1] * k - (X0, Y0)], 255)
        elif t == "L":
            q = [tuple(v) for v in sh[1] * k - (X0, Y0)]; wd = max(1, int(round(sh[2] * k))); d.line(q, 255, wd, joint="curve")
            if wd > 3:
                for x, y in (q[0], q[-1]): d.ellipse([x - wd / 2, y - wd / 2, x + wd / 2, y + wd / 2], 255)
        return np.asarray(im, F) / 255

    def paint(s, p, x0, y0, x1, y1, X0, Y0, w, h):
        if isinstance(p, list): p = ("v", [(i / (len(p) - 1), c) for i, c in enumerate(p)])
        if isinstance(p, tuple) and isinstance(p[0], str):
            if p[0] == "h": return np.broadcast_to(stops(((np.arange(w) + X0 + .5) / s.k - x0) / max(x1 - x0, 1e-6), p[1])[None], (h, w, 3))
            if p[0] == "v": return np.broadcast_to(stops(((np.arange(h) + Y0 + .5) / s.k - y0) / max(y1 - y0, 1e-6), p[1])[:, None], (h, w, 3))
            yy, xx = np.mgrid[0:h, 0:w].astype(F); u = ((xx + X0) / s.k - x0) / max(x1 - x0, 1e-6) * 2 - 1; v = ((yy + Y0) / s.k - y0) / max(y1 - y0, 1e-6) * 2 - 1; return stops(np.sqrt(u * u + v * v), p[1])
        return c3(p)

    def f(s, sh, p, a=1., mode="n", blur=0., clip=None):
        x0, y0, x1, y1 = bounds(sh); pad = blur * 3 + 1 / s.k; X0 = max(0, int(np.floor((x0 - pad) * s.k))); Y0 = max(0, int(np.floor((y0 - pad) * s.k))); X1 = min(s.w, int(np.ceil((x1 + pad) * s.k))); Y1 = min(s.h, int(np.ceil((y1 + pad) * s.k)))
        if X1 <= X0 or Y1 <= Y0: return s
        w, h = X1 - X0, Y1 - Y0; m = s.mask(sh, X0, Y0, w, h)
        if blur > 0: m = cv2.GaussianBlur(m, (0, 0), max(.3, blur * s.k), borderType=cv2.BORDER_REPLICATE if x0 <= 0 or y0 <= 0 or x1 >= s.W or y1 >= s.H else cv2.BORDER_CONSTANT)
        if clip is not None: m = m * s.mask(clip, X0, Y0, w, h)
        s.comp(X0, Y0, m * a, s.paint(p, x0, y0, x1, y1, X0, Y0, w, h), mode); return s

    def comp(s, X0, Y0, m, c, mode="n"):
        h, w = m.shape; sl = np.s_[Y0:Y0 + h, X0:X0 + w]; d = s.rgb[sl]; m3 = m[..., None]
        if mode == "m": s.rgb[sl] = d * (1 - m3 + m3 * c); return
        if mode == "s": s.rgb[sl] = 1 - (1 - np.minimum(d, 1)) * (1 - m3 * c); return
        if mode == "+": s.rgb[sl] = d + m3 * c; return
        A = s.a[sl]; na = m + A * (1 - m); s.rgb[sl] = np.where(na[..., None] > 1e-5, (c * m3 + d * (A * (1 - m))[..., None]) / np.maximum(na, 1e-5)[..., None], d); s.a[sl] = na

    def glow(s, cx, cy, rx, ry, c, a=1., mode="s", p=2.):
        x = (np.arange(s.w) / s.k - cx) / rx; y = (np.arange(s.h) / s.k - cy) / ry; r = np.sqrt(x[None] ** 2 + y[:, None] ** 2); s.comp(0, 0, (np.clip(1 - r, 0, 1) ** p * a).astype(F), c3(c), mode); return s

    def text(s, t, cx, cy, h, col, f="b", w=None, st=None, slant=0., ro=0., a=1., sh=None, vert=False, mode="n", track=0., clip=None):
        """字：中心 cx,cy，字高 h，w = 最宽；st=(描边色, 宽)；sh=(dx,dy,色) 硬影；vert 竖排"""
        f = f if has(f, t) else "b"; px = int(min(160, max(14, h * s.k * 1.25))); ft = font(f, px); pad = px // 2; sw = int(round((st[1] if st else 0) * s.k * px / max(h * s.k, 1)))
        if vert: W_, H_ = px + 2 * pad, int(px * 1.04 * len(t)) + 2 * pad
        else: W_, H_ = int(ft.getbbox(t)[2] + track * px * len(t)) + 2 * pad, px + 2 * pad
        def draw(sw):
            im = Image.new("L", (W_, H_)); d = ImageDraw.Draw(im)
            if vert:
                for i, ch in enumerate(t): d.text((W_ / 2, pad + px * 1.04 * (i + .5)), "丨" if ch == "ー" else ch, 255, ft, "mm", stroke_width=sw)
            elif track:
                x = pad
                for ch in t: d.text((x, H_ / 2), ch, 255, ft, "lm", stroke_width=sw); x += ft.getlength(ch) + track * px
            else: d.text((pad, H_ / 2), t, 255, ft, "lm", stroke_width=sw)
            return np.asarray(im, F) / 255
        M = draw(0); ys, xs = np.where(M > .3)
        if len(ys) == 0: return s
        bx0, bx1, by0, by1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1; k = h * s.k / px; kx = k if w is None else min(k, w * s.k / (bx1 - bx0))
        ca, sa = np.cos(ro), np.sin(ro); A = np.array([[ca, -sa], [sa, ca]]) @ np.array([[1, -slant], [0, 1]]) @ np.diag([kx, k]); c = np.array([(bx0 + bx1) / 2, (by0 + by1) / 2])
        cor = np.array([[0, 0], [W_, 0], [0, H_], [W_, H_]], float); Q = (cor - c) @ A.T + np.array([cx, cy]) * s.k; X0, Y0 = np.maximum(0, np.floor(Q.min(0))).astype(int); X1, Y1 = np.minimum([s.w, s.h], np.ceil(Q.max(0)) + 1).astype(int)
        if X1 <= X0 or Y1 <= Y0: return s
        ww, hh = int(X1 - X0), int(Y1 - Y0); bb = ((np.array([[bx0, by0], [bx1, by1]]) - c) * [kx, k] / s.k) + (cx, cy)
        def put(M, col, dx=0, dy=0):
            T = np.hstack([A, (np.array([cx + dx, cy + dy]) * s.k - A @ c - (X0, Y0))[:, None]]); m = cv2.warpAffine(M, T, (ww, hh), flags=cv2.INTER_LINEAR)
            if clip is not None: m = m * s.mask(clip, X0, Y0, ww, hh)
            s.comp(int(X0), int(Y0), np.clip(m * 1.15, 0, 1) * a, s.paint(col, bb[0, 0], bb[0, 1], bb[1, 0], bb[1, 1], X0, Y0, ww, hh), mode)
        O = draw(sw) if sw else M
        if sh: put(O, sh[2], sh[0], sh[1])
        if sw: put(O, st[0])
        put(M, col); return s

    def blit(s, o, x, y, w=None, h=None, tint=1., ro=0., flip=False, a=1.):
        """贴小件：左上角 x,y，给宽或高"""
        ar = o.W / o.H; w = (h * ar if h else o.W) if w is None else w; h = w / ar if h is None else h
        tw, th = max(1, int(round(w * s.k))), max(1, int(round(h * s.k))); pm = np.dstack([o.rgb * o.a[..., None], o.a])
        if flip: pm = pm[:, ::-1]
        pm = cv2.resize(pm, (tw, th), interpolation=cv2.INTER_AREA if tw < o.w else cv2.INTER_LINEAR); X, Y = int(round(x * s.k)), int(round(y * s.k))
        if ro: e = int(np.hypot(tw, th) / 2) + 2; M = cv2.getRotationMatrix2D((tw / 2, th / 2), -np.degrees(ro), 1); M[:, 2] += (e - tw / 2, e - th / 2); pm = cv2.warpAffine(pm, M, (2 * e, 2 * e)); X += tw // 2 - e; Y += th // 2 - e; tw = th = 2 * e
        X0, Y0, X1, Y1 = max(X, 0), max(Y, 0), min(X + tw, s.w), min(Y + th, s.h)
        if X1 <= X0 or Y1 <= Y0: return s
        pm = pm[Y0 - Y:Y1 - Y, X0 - X:X1 - X]; m = pm[..., 3]; s.comp(X0, Y0, m * a, pm[..., :3] / np.maximum(m, 1e-4)[..., None] * np.asarray(tint, F)); return s

    def grain(s, amt, cell, rng, sx=1., sy=1.):
        """低频手绘深浅；sx / sy = 纹理拉长倍数（木纹用）"""
        n = noise(max(4, int(s.h / sy)), max(4, int(s.w / sx)), max(2, cell * s.k), rng); n = cv2.resize(n, (s.w, s.h), interpolation=cv2.INTER_LINEAR); s.rgb *= (1 + (n[..., None] - .5) * 2 * amt); return s
    def out(s, w, h): return cv2.resize(np.clip(s.rgb, 0, 1), (w, h), interpolation=cv2.INTER_AREA)


def ball(c, x, y, rx, ry, col, hi=.7): c.f(E(x, y, rx, ry), ("r", [(0, mixc(col, "#ffffff", .25)), (.6, col), (1, mulc(col, .62))])); c.f(E(x - rx * .34, y - ry * .42, rx * .26, ry * .16), "#ffffff", hi, blur=rx * .03)


# ================================================================ 小件（带透明）。px = 成品里大概多宽
def lab_art(c, kind, cx, cy, r, c1="#f2c14a", c2="#c96a2a"):
    """包装上的小图案"""
    if kind == "noodle":
        c.f(E(cx, cy + r * .1, r * 1.1, r * .62), "#7a3a22"); c.f(E(cx, cy, r * .98, r * .5), ["#e8b04a", "#c87a2c"])
        for i in range(5): y = cy - r * .22 + i * r * .13; c.f(CL([(cx - r * .8, y), (cx - r * .35, y - r * .13), (cx + r * .1, y + r * .1), (cx + r * .75, y - r * .06)], r * .07), "#fde9a8")
        c.f(E(cx + r * .42, cy - r * .12, r * .26, r * .17), "#ffffff"); c.f(E(cx + r * .42, cy - r * .12, r * .12, r * .07), "#f08aa0"); c.f(S((cx - r * .7, cy - r * .1), (cx - r * .3, cy - r * .38), (cx - r * .1, cy - r * .05), (cx - r * .45, cy + r * .1)), "#b5482f")
        for i in range(4): c.f(E(cx - r * .1 + i * r * .13, cy + r * (.2 - .05 * (i % 2)), r * .06, r * .04), "#6fae3c")
    elif kind == "chip":
        for dx, dy, a in ((-.45, .15, -.5), (.4, .22, .6), (0, -.12, .1)):
            q = rot(S((cx + dx * r - r * .55, cy + dy * r), (cx + dx * r, cy + dy * r - r * .42), (cx + dx * r + r * .55, cy + dy * r), (cx + dx * r, cy + dy * r + r * .4)), a); c.f(("P", q[1] + (r * .05, r * .07)), (.35, .15, .05), .45); c.f(q, ["#ffe08a", "#eda93c"]); c.f(CL([(cx + dx * r - r * .35, cy + dy * r), (cx + dx * r, cy + dy * r - r * .12), (cx + dx * r + r * .35, cy + dy * r)], r * .05), "#fff3c0", .8)
    elif kind == "fruit":
        for dx, dy in ((-.38, .1), (.36, .12), (0, -.2)): ball(c, cx + dx * r, cy + dy * r, r * .42, r * .42, c1)
        c.f(S((cx, cy - r * .5), (cx + r * .45, cy - r * .85), (cx + r * .6, cy - r * .55), (cx + r * .2, cy - r * .42)), "#5fa63c")
    elif kind == "slab":
        for i in range(3):
            for j in range(2): x = cx - r * .75 + i * r * .5; y = cy - r * .42 + j * r * .42; c.f(R(x, y, r * .47, r * .39, r * .05), mulc(c2, .72)); c.f(R(x + r * .06, y + r * .05, r * .35, r * .26, r * .03), [mixc(c2, "#ffffff", .22), c2])
    elif kind == "star": c.f(P(*[(cx + np.cos(a) * r * (.95 if i % 2 == 0 else .62), cy + np.sin(a) * r * (.95 if i % 2 == 0 else .62)) for i, a in enumerate(np.linspace(0, 2 * np.pi, 24, endpoint=False))]), c1)
    elif kind == "leaf":
        for a in (-.5, .45): c.f(rot(S((cx, cy + r * .6), (cx - r * .34, cy), (cx, cy - r * .75), (cx + r * .34, cy)), a, (cx, cy + r * .6)), [mixc(c1, "#ffffff", .25), c1])
    elif kind == "wave":
        for i in range(3): c.f(CL([(cx - r, cy + i * r * .3), (cx - r * .5, cy - r * .2 + i * r * .3), (cx, cy + i * r * .3), (cx + r * .5, cy + r * .2 + i * r * .3), (cx + r, cy + i * r * .3)], r * .13), c1 if i % 2 else c2)


def cup(px, t, c1, c2, kind="noodle", tc="#ffffff"):
    c = Cv(100, 92, px); body = P(*[(3 + 9 * (i / 8), 12 + 70 * i / 8) for i in range(9)], *[(50 - 38 * np.cos(a), 82 + 7 * np.sin(a)) for a in np.linspace(0, np.pi, 12)], *[(97 - 9 * (1 - i / 8), 82 - 70 * i / 8) for i in range(9)])
    c.f(body, [mixc(c1, "#ffffff", .10), c1]); c.f(P((0, 60), (30, 52), (70, 66), (100, 56), (100, 92), (0, 92)), "#f7f3ea", clip=body); c.f(CL([(0, 59), (30, 51), (70, 65), (100, 55)], 4), c2, clip=body); lab_art(c, kind, 50, 73, 18)
    c.f(R(0, 12, 100, 7), c2, clip=body); c.text(t, 50, 39, 31, tc, w=82, st=(mulc(c1, .42), 3.4), slant=.14, ro=-.05, clip=body); c.f(body, CYL, mode="m"); c.f(R(0, 12, 100, 8), (.5, .5, .6), .6, "m", 2, clip=body)
    c.f(E(50, 12, 49.5, 8.5), "#b8b4be"); c.f(E(50, 10.6, 49, 8), ("h", [(0, "#d8d4d8"), (.3, "#ffffff"), (1, "#d2ced6")])); c.f(E(50, 10.8, 43, 6.3), mixc(c1, "#ffffff", .25)); c.f(E(46, 10.2, 30, 3.8), "#ffffff", .35); return c


def bag(px, t, c1, c2, kind="chip", tc="#ffffff", sub="", H=132, rng=None):
    rng = rng or np.random.default_rng(1); c = Cv(100, H, px); n = 10; lx = [4 - 3.2 * np.sin(i / n * np.pi) + rng.uniform(-.6, .6) for i in range(n + 1)]; rx = [96 + 3.2 * np.sin(i / n * np.pi) + rng.uniform(-.6, .6) for i in range(n + 1)]
    body = P((6, 3), *[(6 + 88 * i / 22, 3 + (1.4 if i % 2 else 0)) for i in range(23)], (94, 11), *[(rx[i], 14 + (H - 28) * i / n) for i in range(n + 1)], (94, H - 11), *[(94 - 88 * i / 22, H - 3 - (1.4 if i % 2 else 0)) for i in range(23)], (6, H - 11), *[(lx[n - i], 14 + (H - 28) * (n - i) / n) for i in range(n + 1)], (6, 11))
    c.f(body, [mixc(c1, "#ffffff", .16), c1, mulc(c1, .86)]); c.f(S((-5, H * .62), (30, H * .5), (75, H * .56), (108, H * .44), (108, H + 5), (-5, H + 5)), [c2, mulc(c2, .85)], clip=body); c.f(CL([(-5, H * .62), (30, H * .5), (75, H * .56), (108, H * .44)], 2.4), "#ffffff", .85, clip=body)
    if kind == "fruit": lab_art(c, kind, 50, H * .70, 26, c1)
    else: lab_art(c, kind, 50, H * .70, 27, c2=mulc(c1, .8))
    c.text(t, 50, H * .33, 34, tc, w=86, st=(mulc(c1, .38), 4), slant=.12, ro=-.08, clip=body)
    if sub: c.f(R(20, H * .46, 60, 12, 5), "#ffffff", clip=body); c.text(sub, 50, H * .46 + 5.8, 10, mulc(c1, .5), w=54)
    for y in (4, H - 12):
        c.f(R(4, y, 92, 8), (.80, .80, .86), .9, "m", clip=body)
        for i in range(23): c.f(R(6 + i * 4, y, 1.4, 8), "#ffffff", .35, clip=body)
    c.f(R(0, 0, 100, H), ("h", [(0, (.55, .54, .66)), (.09, (.86, .86, .92)), (.2, (1.08,) * 3), (.5, (1.02,) * 3), (.84, (.90, .90, .95)), (1, (.60, .59, .70))]), 1, "m", clip=body)
    c.f(CL([(14, 16), (19, 34), (15, 60)], 5), "#ffffff", .55, blur=1.6, clip=body); c.f(CL([(88, H * .34), (82, H * .5), (87, H * .72)], 4), "#ffffff", .30, blur=1.8, clip=body)
    for q in ([(24, 12), (34, 19), (44, 13)], [(60, 12), (70, 20), (80, 13)], [(30, H - 12), (42, H - 20), (52, H - 13)]): c.f(CL(q, 2.6), "#20203a", .28, blur=1., clip=body)
    return c


def carton(px, t, c1, c2, W=62, H=120, kind="slab", tc="#ffffff", vert=True, top=8, sub=""):
    """纸盒：正面 + 看得到的顶面"""
    c = Cv(W, H + top, px); f = R(0, top, W, H); c.f(P((0, top + 1), (3, 0), (W - 3, 0), (W, top + 1)), [mixc(c1, "#ffffff", .62), mixc(c1, "#ffffff", .38)]); c.f(f, [mixc(c1, "#ffffff", .10), c1, mulc(c1, .9)])
    if vert: c.f(R(0, top + H * .80, W, H * .20), c2); c.f(R(0, top + H * .80, W, 1.6), "#ffffff", .7); lab_art(c, kind, W * .66, top + H * .80, min(W * .33, 22), c1=mixc(c2, "#ffffff", .3)); c.text(t, W * .34, top + H * .42, min(H * .74 / max(len(t), 1), W * .52), tc, vert=True, st=(mulc(c1, .4), 2.6)); c.f(R(W * .70, top + 8, W * .18, H * .34, 2), "#ffffff", .92); c.f(R(W * .76, top + 12, W * .06, H * .26), mulc(c1, .6), .8)
    else:
        c.f(S((-4, top + H * .62), (W * .3, top + H * .5), (W * .7, top + H * .6), (W + 4, top + H * .48), (W + 4, top + H + 4), (-4, top + H + 4)), c2, clip=f); lab_art(c, kind, W * .5, top + H * .76, min(W * .28, H * .2), c1=mixc(c2, "#ffffff", .4) if kind != "fruit" else c1); c.text(t, W * .5, top + H * .28, H * .3, tc, w=W * .86, st=(mulc(c1, .4), 2.6))
        if sub: c.text(sub, W * .5, top + H * .48, H * .09, tc, w=W * .7)
    c.f(f, ("h", [(0, (1.10,) * 3), (.06, (1.02,) * 3), (.9, (.95, .95, .98)), (1, (.78, .78, .86))]), 1, "m"); c.f(R(0, top, W, 1.8), "#ffffff", .75); c.f(R(0, top + H - 3, W, 3), (.6, .6, .7), 1, "m"); return c


def bottle(px, t, liq, lc, cap="#ffffff", tc="#ffffff", H=230, W=72, clear=.35):
    c = Cv(W, H, px); m = W / 2; pts = [(m - 11, 14), (m - 11, 26), (m - 14, 34), (m - 30, 62), (m - 33, 78), (m - 33, 92), (m - 31, 96), (m - 31, 160), (m - 33, 164), (m - 33, 214), (m - 29, 224), (m - 20, 227)]; body = P(*pts, *[(W - x, y) for x, y in pts[::-1]])
    c.f(body, [mixc(liq, "#ffffff", clear), liq, mulc(liq, .82)]); c.f(R(0, 14, W, 24), mixc(liq, "#ffffff", .62), .85, clip=body)
    for y in (172, 184, 196, 208): c.f(CL([(0, y), (m, y + 4), (W, y)], 2.2), (.62, .62, .72), .6, "m", clip=body); c.f(CL([(0, y + 2.6), (m, y + 6.6), (W, y + 2.6)], 1.6), "#ffffff", .38, clip=body)
    c.f(P((0, 90), (m, 95), (W, 90), (W, 160), (m, 166), (0, 160)), [mixc(lc, "#ffffff", .12), lc], clip=body); c.f(P((0, 146), (m, 151), (W, 146), (W, 160), (m, 166), (0, 160)), mixc(lc, "#ffffff", .8), clip=body)
    if len(t) > 2: c.text(t, m, 121, 27, tc, w=55, st=(mulc(lc, .45), 2.4), clip=body)
    else: c.text(t, m, 121, 25, tc, vert=True, st=(mulc(lc, .45), 2.4))
    c.f(body, CYL, 1, "m"); c.f(R(m - 24, 64, 4.5, 24, 2), "#ffffff", .75, blur=.6); c.f(R(m - 25, 98, 4, 56, 2), "#ffffff", .42, blur=.8); c.f(R(m - 25, 168, 4, 46, 2), "#ffffff", .5, blur=.8)
    c.f(R(m - 13, 2, 26, 17, 2.5), cap); c.f(R(m - 13, 2, 26, 17, 2.5), CYL, 1, "m"); c.f(R(m - 12, 2, 24, 3, 1), "#ffffff", .5); c.f(R(m - 14, 20, 28, 4, 1), mulc(cap, .8)); return c


def can(px, t, c1, c2, tc="#ffffff", H=150, kind="wave"):
    c = Cv(80, H, px); body = P((7, 8), (3, 17), (3, H - 16), (8, H - 6), (24, H - 1), (56, H - 1), (72, H - 6), (77, H - 16), (77, 17), (73, 8)); c.f(body, "#c8ccd4"); c.f(P((3, 18), (40, 22), (77, 18), (77, H - 17), (40, H - 12), (3, H - 17)), [mixc(c1, "#ffffff", .10), c1]); c.f(P((3, H * .62), (40, H * .56), (77, H * .66), (77, H - 17), (40, H - 12), (3, H - 17)), c2); lab_art(c, kind, 40, H * .74, 20, "#ffffff", mixc(c1, "#ffffff", .4)); c.text(t, 40, H * .38, 32, tc, w=64, st=(mulc(c1, .4), 2.8), slant=.1, ro=-.04)
    c.f(body, CYL, 1, "m"); c.f(R(17, 24, 5, H - 50, 2), "#ffffff", .5, blur=1); c.f(E(40, 9, 34, 5.6), "#8e94a2"); c.f(E(40, 8, 33, 5), ["#f4f6fa", "#b9bfcc"]); c.f(E(40, 8.4, 25, 3.2), "#9aa0b0"); c.f(E(44, 8, 9, 1.8), "#e8ebf2"); return c


def pump(px, t, c1, cap="#ffffff", kind="leaf"):
    c = Cv(80, 190, px); body = S((10, 66), (22, 54), (58, 54), (70, 66), (73, 110), (71, 176), (62, 187), (18, 187), (9, 176), (7, 110)); c.f(R(35, 26, 10, 24), mulc(cap, .85)); c.f(R(12, 18, 46, 11, 4), cap); c.f(R(12, 25, 8, 9, 2), cap); c.f(R(28, 42, 24, 14, 3), cap); c.f(body, [mixc(c1, "#ffffff", .22), c1, mulc(c1, .85)]); c.f(R(17, 84, 46, 78, 5), "#ffffff", .93); lab_art(c, kind, 40, 140, 16, c1, mixc(c1, "#ffffff", .5)); c.text(t, 40, 101, 20, mulc(c1, .55), w=42); c.f(R(22, 115, 36, 2), mulc(c1, .8)); c.f(body, CYL, .85, "m"); c.f(R(12, 18, 46, 40), CYL, .5, "m"); c.f(R(15, 74, 4, 96, 2), "#ffffff", .6, blur=1); return c


def loaf(px, kind, rng):
    """面包：melon 蜜瓜包 / bun 红豆包 / baguette / croissant / toast / ring / twist / tart"""
    B = ("#f3c06a", "#d98a36", "#9a4f1e"); c = Cv(100, 72, px)
    def glaze(sh): c.f(sh, (.45, .22, .10), .8, blur=.5); c.f(sh, list(B))
    if kind in ("bun", "melon"):
        q = S((6, 46), (14, 22), (36, 9), (64, 9), (87, 22), (94, 46), (84, 64), (50, 68), (16, 64)); glaze(q)
        if kind == "melon":
            c.f(q, ["#fbe08c", "#ecb850", "#b9772a"])
            for i in range(-3, 8): c.f(CL([(i * 14, 70), (i * 14 + 22, 34), (i * 14 + 44, 6)], 2.2), "#a8692a", .75, clip=q); c.f(CL([(i * 14 + 44, 70), (i * 14 + 22, 34), (i * 14, 6)], 2.2), "#a8692a", .75, clip=q)
        else:
            for _ in range(26): c.f(E(50 + rng.uniform(-13, 13), 17 + rng.uniform(-5, 5), 1.5, 1), "#fff0c8")
        c.f(E(36, 22, 18, 7), "#fff6d0", .7, blur=3, clip=q); c.f(E(50, 72, 48, 14), (.5, .34, .3), .8, "m", 5, clip=q); c.f(CL([(10, 52), (50, 60), (90, 52)], 4), "#f6d8a0", .4, blur=2, clip=q)
    elif kind == "croissant":
        q = S((4, 56), (12, 34), (32, 17), (50, 12), (68, 17), (88, 34), (96, 56), (84, 60), (70, 46), (50, 42), (30, 46), (16, 60)); glaze(q)
        for x, a in ((20, .9), (34, .45), (50, 0), (66, -.45), (80, -.9)): c.f(rot(S((x - 9, 40), (x - 7, 14), (x + 7, 14), (x + 9, 40), (x, 52)), a, (x, 34)), ["#f9d288", "#cf7c2c"], .95, clip=q); c.f(rot(CL([(x + 9, 46), (x + 7, 26), (x + 4, 12)], 2.4), a, (x, 34)), "#7c3a14", .8, clip=q); c.f(rot(CL([(x - 4, 34), (x - 3, 18)], 3), a, (x, 34)), "#fff0c0", .7, blur=.8, clip=q)
    elif kind == "baguette":
        q = S((2, 46), (10, 32), (50, 24), (90, 28), (98, 40), (90, 52), (50, 56), (10, 58)); glaze(q)
        for x in (18, 36, 54, 72, 88): c.f(rot(S((x - 7, 40), (x, 34), (x + 7, 40), (x, 46)), -.75), "#fae3ae"); c.f(rot(CL([(x - 7, 41), (x, 47), (x + 7, 41)], 1.5), -.75), "#7c3a14", .7)
        c.f(CL([(10, 35), (50, 28), (88, 31)], 4), "#fff0c8", .45, blur=1.6, clip=q)
    elif kind == "toast":
        q = S((12, 66), (12, 36), (7, 24), (18, 9), (34, 7), (50, 10), (66, 7), (82, 9), (93, 24), (88, 36), (88, 66), (50, 69)); c.f(q, "#a4571f"); c.f(("P", (q[1] - (50, 40)) * .90 + (50, 40)), ["#fff0cc", "#f6d596"])
        for _ in range(22): c.f(E(rng.uniform(22, 78), rng.uniform(18, 60), rng.uniform(.8, 2), 1), "#e3b870", .7)
    elif kind == "ring":
        glaze(E(50, 40, 44, 27)); c1 = [("#f7b5c4", "#e2809c"), ("#6b3a22", "#42200f"), ("#fbe8b8", "#e8bb62")][int(rng.integers(3))]; c.f(E(50, 36, 42, 24), list(c1)); c.f(E(50, 37, 15, 8), "#7a3c16"); c.f(E(50, 40, 13, 5), "#e9b35c")
        for i, a in enumerate(np.linspace(0, 6.28, 17)): c.f(rot(R2(50 + np.cos(a) * 29 * rng.uniform(.8, 1.15), 36 + np.sin(a) * 16 * rng.uniform(.8, 1.1), 6, 1.8), a * 3), ["#ffffff", "#8fd0e8", "#ffe070"][i % 3])
        c.f(E(34, 23, 14, 4), "#ffffff", .5, blur=1.5)
    elif kind == "tart":
        c.f(P((8, 38), (92, 38), (82, 66), (18, 66)), ["#e0a04c", "#a9632a"])
        for i in range(11): c.f(R(12 + i * 7.6, 40, 2, 26), "#8a4a1c", .5)
        c.f(E(50, 38, 44, 13), "#f2c878"); c.f(E(50, 37, 38, 10), "#fbe9a8")
        for x, y in ((24, 33), (40, 29), (57, 29), (75, 33), (33, 39), (50, 40), (67, 39)): ball(c, x, y, 8, 8, "#e0343c")
    else:
        q = S((4, 50), (14, 30), (50, 22), (86, 30), (96, 50), (86, 60), (50, 64), (14, 60)); glaze(q)
        for x in (8, 22, 36, 50, 64, 78): c.f(CL([(x, 60), (x + 8, 44), (x + 20, 24)], 3), "#7c3a14", .7, clip=q); c.f(CL([(x + 5, 58), (x + 13, 42), (x + 24, 26)], 2), "#fff0c8", .6, clip=q)
    return c


def sleeve(px, t, c1, kind, rng):
    """袋装面包：透明袋里露出面包 + 色块标题"""
    c = Cv(110, 92, px); q = S((4, 16), (20, 9), (55, 11), (90, 9), (106, 16), (103, 50), (107, 84), (88, 87), (55, 85), (22, 87), (3, 84), (7, 50)); c.f(q, "#f0ead8"); c.blit(loaf(px, kind, rng), 10, 22, 90, tint=.97); c.f(P((0, 0), (110, 0), (110, 36), (70, 41), (0, 33)), c1, clip=q); c.f(L([(0, 34), (70, 42), (110, 37)], 2), "#ffffff", clip=q); c.text(t, 55, 24, 21, "#ffffff", w=92, st=(mulc(c1, .45), 2.4), clip=q); c.f(E(90, 68, 12, 12), "#ffe24a"); c.text("新", 90, 68, 14, "#c8281e")
    c.f(CL([(12, 42), (18, 60), (13, 80)], 4), "#ffffff", .7, blur=1.2, clip=q); c.f(CL([(60, 46), (78, 52), (96, 45)], 3), "#ffffff", .55, blur=1.1, clip=q); c.f(q, ("h", [(0, (.72, .7, .78)), (.1, (1,) * 3), (.9, (1,) * 3), (1, (.7, .68, .78))]), 1, "m"); return c


def jar(px, kind, rng, t="あめ"):
    cols = [("#f48aa6", "#d9486e"), ("#8fd0e6", "#3f94c4"), ("#ffd85c", "#eda42a"), ("#a7dc7a", "#5ba63c"), ("#c8a4ec", "#8a5cc4"), ("#ffb26e", "#e4702c")]; c = Cv(90, 130, px); b = R(6, 22, 78, 104, 12); c.f(b, "#dce8ec"); one = cols[kind % 6] if kind < 10 else None
    for j in range(9):
        for i in range(7): x = 13 + i * 11 + (j % 2) * 5 + rng.uniform(-2, 2); y = 120 - j * 10 + rng.uniform(-2, 2); a, d = one or cols[int(rng.integers(6))]; c.f(E(x, y, 7.4, 6.6), [a, d], clip=b); c.f(E(x - 2, y - 2.4, 2, 1.4), "#ffffff", .8, clip=b)
    c.f(b, CYL, .8, "m"); c.f(R(13, 30, 6, 84, 3), "#ffffff", .7, blur=1); c.f(R(22, 62, 46, 32, 4), "#fffaf0"); c.text(t, 45, 78, 19, "#b23a4a", w=40); c.f(R(8, 6, 74, 20, 5), ["#e8584a", "#b4322c"]); c.f(R(8, 6, 74, 20, 5), CYL, .7, "m"); return c


# ================================================================ 货架
def shelf_bg(W=1000, H=250, px=504):
    c = Cv(W, H, px, ["#6f7684", "#a9afba", "#c3c7cf"])
    for x in range(125, W, 250): c.f(R(x, 0, 3, H), (.75, .75, .82), .8, "m")
    c.f(R(0, 0, W, 34), (.30, .31, .42), .75, "m", 14); c.f(R(0, 186, W, 26), ["#b9bdc7", "#f3f4f6"]); return c
def tag(c, x, y, w, h, price, col="#e0362e"):
    c.f(R(x + 2, y + 3, w, h), "#4a5064", .45, blur=1.5); c.f(R(x, y, w, h, 1.5), "#fffdf4"); c.f(R(x, y, w, h * .3, 1.5), col); c.f(R(x + w * .05, y + h * .42, w * .36, h * .09), "#555a68"); c.f(R(x + w * .05, y + h * .62, w * .28, h * .09), "#8a8f9c"); c.f(R(x + w * .46, y + h * .38, w * .50, h * .56), "#ffe04a"); c.text("¥%d" % price, x + w * .71, y + h * .66, h * .5, "#c41e1a", w=w * .46)
def shelf_lip(c, rng, tags, y=212, W=1000):
    c.f(R(0, y - 2, W, 4), "#ffffff"); c.f(R(0, y + 2, W, 36), ["#eceef2", "#cfd3dc"]); c.f(R(0, y + 32, W, 6), "#7d8494"); c.f(R(0, y + 5, W, 3), "#b2b7c4")
    for x, big in tags: tag(c, x, y + 1, 82 if big else 64, 30, int(rng.integers(9, 39) * 10 + 8))
def row(c, spr, x0, n, dx, base, h, rng, back=True, jit=2., tint=1.):
    w = h * spr.W / spr.H
    for i in range(n if back else 0): c.blit(spr, x0 + i * dx + dx * .30, base - h - 9, h=h * .96, tint=(.50, .51, .62))
    for i in range(n): c.f(E(x0 + i * dx + w / 2 + 5, base, w * .56, 6), "#2c3046", .55, blur=3)
    for i in range(n): c.blit(spr, x0 + i * dx + rng.uniform(-jit, jit), base - h, h=h, tint=tint * rng.uniform(.96, 1.03))


def a_shelf(kind, rng, px=504):
    c = shelf_bg(px=px); b = 205; k = px / 1000; q = lambda w: max(24, int(w * k * 1.2)); tags = []
    if kind == "cup":
        for x, t, c1, c2, n in ((8, "麺まる", "#1f62b4", "#e8422f", 3), (376, "しお", "#2d9a86", "#f2d04a", 2), (624, "カレー", "#e2902a", "#7a3a1c", 3)):
            s = cup(q(118), t, c1, c2); w = 118
            for j in range(n): c.blit(s, x + j * (w + 5) + 7, b - 181, h=90, tint=.82)
            row(c, s, x, n, w + 5, b, 105, rng, back=False); tags.append((x + n * (w + 4) / 2 - 44, n == 3))
    elif kind == "snack":
        for x, n, t, c1, c2, k_, su in ((8, 3, "ポテパリ", "#e8452c", "#ffd24a", "chip", "うすしお味"), (340, 3, "のりパリ", "#2c8a50", "#f2e9c4", "chip", "のり塩味"), (672, 3, "コンソメ", "#f0a81e", "#fff0c0", "chip", "こいめ味")): s = bag(q(112), t, c1, c2, k_, sub=su, H=150, rng=rng); row(c, s, x, n, 109, b, 172, rng); tags.append((x + 120, 1))
    elif kind == "choco":
        for x, n, t, c1, c2, v in ((14, 4, "ショコラ", "#2d98cc", "#4a2414", 1), (318, 3, "ミルク", "#c62c34", "#f7e4c0", 1), (552, 3, "カカオ", "#3c2218", "#e2b04a", 1), (782, 2, "いちご", "#f07a9c", "#fff0f2", 0)):
            s = carton(q(76), t, c1, c2, 62, 138, "slab") if v else carton(q(100), t, "#ee6288", c2, 92, 104, "fruit", vert=False, sub="チョコレート")
            if not v: [c.blit(s, x + 4 + i * 106, b - 206, h=106, tint=.85) for i in range(n)]
            row(c, s, x, n, 74 if v else 106, b, 164 if v else 112, rng, back=bool(v), jit=1); tags.append((x + 60, v))
    elif kind == "bottle":
        for x, n, t, l, lc, cp in ((10, 4, "緑茶", "#8cab3a", "#1e7a42", "#f2f2ee"), (266, 4, "みず", "#b9dcec", "#2c7cd0", "#3c8ee0"), (522, 3, "麦茶", "#a05a26", "#d8392c", "#e8c24a"), (726, 4, "ぶどう", "#6d3a8c", "#8a4cb8", "#f4e6fa")): s = bottle(q(60), t, l, lc, cp); row(c, s, x, n, 64, b, 190, rng, jit=1); tags.append((x + 80, 1))
    elif kind == "can":
        for x, n, t, c1, c2 in ((8, 3, "コーヒー", "#3a2418", "#e6b44e"), (256, 3, "微糖", "#c62a2e", "#f4efe4"), (504, 3, "ソーダ", "#2a8ad4", "#d4f0fa"), (752, 3, "もも", "#f07a9a", "#fff0e4")): s = can(q(82), t, c1, c2); row(c, s, x, n, 82, b, 150, rng, jit=.8); tags.append((x + 80, 1))
    elif kind == "daily":
        for x, n, t, c1, k_ in ((8, 3, "シャンプー", "#3f9c86", "leaf"), (238, 3, "ボディ", "#e8789c", "fruit"), (468, 2, "せんざい", "#3a78cc", "wave")): s = pump(q(74), t, c1, kind=k_); row(c, s, x, n, 75, b, 174, rng, jit=1); tags.append((x + 70, 1))
        for j in range(3):
            for i, cc in enumerate(("#58a4d4", "#ec94ac")): c.blit(carton(q(120), "ティッシュ", cc, "#ffffff", 120, 46, "leaf", vert=False, top=10), 632 + i * 124, b - 57 - j * 47, w=120, tint=1 - .05 * j)
        s = carton(q(100), "ハミガキ", "#2f9ad0", "#f4f8fa", 104, 130, "wave", vert=False); [c.blit(s, 886, b - 60 - j * 58, w=108, h=62, tint=1 - .06 * j) for j in range(3)]; tags += [(700, 1), (905, 0)]
    elif kind == "bread":
        for x, t, c1, k_ in ((6, "メロンパン", "#4e9a46", "melon"), (256, "あんぱん", "#b8342c", "bun"), (506, "ドーナツ", "#e2709a", "ring"), (756, "クロワッサン", "#d88a24", "croissant")):
            s = sleeve(q(118), t, c1, k_, rng); [c.blit(s, x + 8 + i * 122, b - 176, w=114, tint=.70) for i in range(2)]; row(c, s, x, 2, 122, b + 2, 106, rng, back=False); tags.append((x + 80, 1))
    else:
        for x, n, t, c1, c2, k_ in ((8, 3, "グミ", "#8a4cc0", "#f6d4ff", "fruit"), (282, 3, "レモン", "#f2bc1a", "#fff8d0", "fruit")): s = bag(q(84), t, c1, c2, k_, H=140, rng=rng); [c.blit(s, x + 10 + i * 91, b - 178, h=136, tint=(.6, .6, .7)) for i in range(n)]; row(c, s, x, n, 91, b, 138, rng, back=False); tags.append((x + 90, 1))
        for i in range(4): c.f(E(615 + i * 108, b, 56, 6), "#2c3046", .55, blur=3); c.blit(jar(q(104), [0, 1, 11, 3][i], rng), 562 + i * 109, b - 156, h=156)
        tags += [(600, 0), (830, 0)]
    shelf_lip(c, rng, tags); c.glow(500, -60, 620, 190, "#fff6e0", .30); return c


# ================================================================ 冷柜、便当、杂志、图书
def a_cooler(i, rng, px=168):
    c = Cv(300, 600, px, "#2b303c"); hd = [("#2455b8", "つめた〜い"), ("#e0912a", "ドリンク"), ("#2a8c62", "お茶・水"), ("#b83242", "お酒")][i]; c.f(R(0, 0, 300, 62), [mixc(hd[0], "#ffffff", .25), hd[0]]); c.text(hd[1], 150, 31, 42, "#ffffff", w=250, st=(mulc(hd[0], .5), 4), slant=.1); c.f(R(0, 60, 300, 4), "#ffffff", .7)
    gl = R(14, 70, 272, 500); c.f(gl, ["#f4fbff", "#d6e6f0", "#bccfdd"])
    SP = [[("bt", "緑茶", "#8cab3a", "#1e7a42", "#f2f2ee"), ("bt", "みず", "#b9dcec", "#2c7cd0", "#3c8ee0"), ("cn", "ソーダ", "#2a8ad4", "#d4f0fa"), ("bt", "麦茶", "#a05a26", "#d8392c", "#e8c24a"), ("cn", "もも", "#f07a9a", "#fff0e4")], [("cn", "コーヒー", "#3a2418", "#e6b44e"), ("bt", "ぶどう", "#6d3a8c", "#8a4cb8", "#7a3fa8"), ("bt", "オレンジ", "#f2951e", "#e8661a", "#ffffff"), ("cn", "微糖", "#c62a2e", "#f4efe4"), ("bt", "レモン", "#f4dc5a", "#e8b81a", "#f8f4e0")],
          [("bt", "みず", "#b9dcec", "#2c7cd0", "#ffffff"), ("bt", "緑茶", "#8cab3a", "#1e7a42", "#f2f2ee"), ("bt", "紅茶", "#b8521e", "#7a1e24", "#e8c24a"), ("bt", "みず", "#c6e6ee", "#2ca89a", "#34b8a8"), ("bt", "麦茶", "#a05a26", "#d88a2c", "#ffffff")], [("cn", "生", "#e0b23a", "#f7f3e6"), ("cn", "レモン", "#e8cc2a", "#58b04a"), ("cn", "黒", "#22222a", "#d8a83c"), ("bt", "ソーダ", "#8fd4e4", "#2a8ad4", "#ffffff"), ("cn", "梅", "#e2567a", "#f8dce4")]][i]
    mk = lambda q: bottle(50, *q[1:]) if q[0] == "bt" else can(50, *q[1:])
    for j, y in enumerate((166, 264, 362, 460, 558)):
        c.f(R(14, y - 92, 272, 22), (.62, .68, .82), .6, "m", 6, clip=gl); q = SP[j]; n = 6 if q[0] == "cn" else 7; s1 = mk(q); s2 = mk(SP[(j + 2) % 5]) if j in (1, 3) else s1; dx = 272 / n; it = []
        for m in range(n): s = s1 if m < n // 2 + 1 else s2; h = 86 if s.H > 200 else 74; w = h * s.W / s.H; sx = min(dx * .98 / w, 1.3); it.append((s, 14 + m * dx + (dx - w * sx) / 2, w * sx, h))
        for s, x, w, h in it: c.blit(s, x + 5, y - h - 5, w, h * .97, tint=(.62, .68, .80))
        for s, x, w, h in it: c.blit(s, x, y - h, w, h, tint=1.04)
        c.f(R(14, y - 1, 272, 9), ["#ffffff", "#aebccb"]); [c.f(R(22 + m * dx * 2, y, 24, 7), ("#e0362e" if (m + j) % 3 else "#f4c81e")) for m in range(n // 2)]
    for x in (14, 280): c.f(R(x, 70, 6, 500), "#ffffff", .95); c.glow(x + 3, 320, 46, 420, "#eaf8ff", .65)
    c.f(R(0, 62, 14, 538), ["#4a5262", "#2a2f3a"]); c.f(R(286, 62, 14, 538), ["#3c4352", "#222733"]); c.f(R(0, 570, 300, 30), ["#3a4150", "#1f232d"]); c.f(R(11, 66, 3, 506), "#7c879c"); c.f(R(272, 250, 11, 150, 4), "#1c2029"); c.f(R(273, 252, 4, 146, 2), "#aab4c6"); [c.f(R(40, 578 + m * 6, 220, 2.4), "#11141b") for m in range(3)]; return c


def a_onigiri(rng, px=360):
    c = Cv(900, 300, px, ["#8e9cab", "#dfe8ee"]); c.f(R(0, 0, 900, 30), ["#f7fbff", "#d8ecf8"])
    def oni(t, col):
        o = Cv(100, 92, 60); q = S((50, 4), (64, 10), (94, 66), (90, 84), (70, 90), (30, 90), (10, 84), (6, 66), (36, 10)); o.f(q, ["#ffffff", "#e8ecf0"]); o.f(P((20, 44), (80, 44), (100, 92), (0, 92)), ["#2c3a34", "#141d1a"], clip=q); o.f(P((34, 0), (66, 0), (72, 46), (28, 46)), col, clip=q); o.text(t, 50, 31, 20, "#ffffff", w=40, st=(mulc(col, .5), 1.6)); o.f(R(30, 56, 40, 22, 3), "#ffffff"); o.f(R(34, 61, 32, 4), col); o.f(R(34, 69, 22, 3), "#8890a0"); o.f(q, ("h", [(0, (.7, .7, .8)), (.25, (1.08,) * 3), (1, (.7, .7, .82))]), 1, "m"); o.f(L([(38, 12), (14, 66)], 3), "#ffffff", .7, blur=.8); return o
    def bento(k):
        o = Cv(200, 104, 110); o.f(R(2, 14, 196, 88, 8), "#17181e"); o.f(R(8, 18, 184, 78, 5), "#2c2d36"); o.f(R(12, 22, 86, 70, 4), ["#ffffff", "#eef0f2"]); [o.f(E(16 + rng.random() * 78, 26 + rng.random() * 62, 2.6, 1.5), "#d4d8de") for _ in range(46)]; o.f(E(55, 56, 9, 9), ["#e8543e", "#a82820"])
        if k == 0: o.f(S((104, 34), (140, 24), (186, 34), (184, 62), (140, 68), (106, 60)), ["#e8a84a", "#a85a1e"]); [o.f(L([(110 + i * 15, 30), (116 + i * 15, 64)], 2), "#7a3a12", .6) for i in range(5)]; o.f(R(104, 70, 34, 22, 3), ["#ffe07a", "#f2b83a"]); o.f(S((144, 74), (166, 66), (188, 76), (182, 92), (148, 92)), ["#8cc84e", "#4a8a2e"])
        elif k == 1: [o.f(S((104 + i * 28, 36), (118 + i * 28, 26), (132 + i * 28, 36), (128 + i * 28, 56), (108 + i * 28, 56)), ["#d88a3c", "#8a4418"]) for i in range(3)]; o.f(S((102, 66), (146, 60), (190, 68), (186, 92), (106, 92)), ["#f4a45a", "#d8642a"]); [o.f(CL([(106 + i * 16, 90), (116 + i * 16, 74), (124 + i * 16, 68)], 2.4), "#fbd8a8", .8) for i in range(5)]
        else: o.f(R(104, 26, 84, 26, 3), ["#f48a5a", "#d85a34"]); [o.f(L([(108 + i * 14, 28), (116 + i * 14, 50)], 2.4), "#ffd0b0", .9) for i in range(6)]; o.f(R(104, 58, 40, 34, 3), ["#ffe07a", "#eeb030"]); o.f(R(150, 58, 38, 34, 3), ["#7cb84a", "#3f7a2c"])
        o.f(P((20, 14), (52, 14), (18, 102), (4, 102)), "#ffffff", .22); o.f(R(52, 2, 96, 24, 2), "#f6e04a" if k != 1 else "#e0442e"); o.text(["から揚げ", "焼そば", "鮭弁当"][k], 100, 14, 20, "#7a1a14" if k != 1 else "#ffffff", w=88); return o
    ons = [oni(*q) for q in (("鮭", "#ee7a3c"), ("梅", "#d83a62"), ("昆布", "#3c8c50"), ("ツナ", "#2f74c8"), ("明太", "#d82e2e"))]; bs = [bento(k) for k in range(3)]
    c.f(R(0, 30, 900, 120), ["#b8c8d6", "#eef4f8"])
    for i in range(13): c.blit(ons[min(4, i // 3)], 4 + i * 69, 46, w=70, tint=(.66, .70, .80))
    for i in range(13): x = -6 + i * 70; c.f(E(x + 38, 138, 36, 5), "#2c3850", .5, blur=3); c.blit(ons[min(4, (i * 5) // 13)], x, 62, w=76, tint=rng.uniform(.97, 1.04))
    def lip(y, pr, col):
        c.f(R(0, y, 900, 5), "#ffffff"); c.f(R(0, y + 5, 900, 19), ["#f4f6f9", "#d2d8e2"]); [tag(c, 50 + i * 176, y + 3, 84, 20, pr + i * 12, col) for i in range(5)]
    lip(140, 128, "#e0362e"); c.f(R(0, 164, 900, 110), ["#7e8ea0", "#d2dfe8"]); c.f(R(0, 160, 900, 26), (.4, .46, .6), .6, "m", 8)
    for i in range(6): k = i // 2; x = 2 + i * 150; c.blit(bs[k], x + 4, 172, w=142, tint=.72); c.f(E(x + 74, 268, 74, 6), "#2c3850", .5, blur=3); c.blit(bs[k], x, 192, w=146)
    lip(272, 398, "#2f8c4a"); c.glow(450, -40, 700, 180, "#f4fbff", .42); return c


MAGC = [("#e8483c", "#ffe24a"), ("#2c7cc8", "#ffffff"), ("#f4c422", "#d8281e"), ("#3c9a72", "#fff4d0"), ("#e87aa4", "#ffffff"), ("#2a2e3c", "#f2c14a"), ("#f4efe2", "#c8382c"), ("#78b8d8", "#1e3a68"), ("#8a5cb8", "#ffe9a8"), ("#f08a2c", "#ffffff")]
MAGT = ["街あるき", "ごはん", "さくら", "くるま", "旅", "音楽", "くらし", "花と庭", "写真", "珈琲", "鉄道", "カメラ"]
def mag(px, i, rng):
    c1, c2 = MAGC[i % 10]; c = Cv(78, 104, px); c.f(R(0, 0, 78, 104), [mixc(c1, "#ffffff", .15), c1]); k = i % 5
    if k == 0: c.f(R(0, 46, 78, 58), ["#8cc8e8", "#e8f4f4"]); [c.f(R(4 + j * 12, 62 + (j * 7) % 17, 10, 50), mulc("#5a7296", .8 + .08 * (j % 4))) for j in range(6)]; c.f(E(60, 58, 8, 8), "#ffffff")
    elif k == 1: c.f(E(39, 70, 30, 26), "#ffffff"); lab_art(c, "noodle", 39, 70, 22)
    elif k == 2: c.f(R(0, 40, 78, 64), ["#f6dce8", "#e89ab8"]); c.f(CL([(0, 96), (30, 76), (64, 50)], 4), "#5a3340"); [c.f(E(rng.uniform(6, 72), rng.uniform(44, 92), 6, 5), "#fff2f6", .95) for _ in range(16)]
    elif k == 3: c.f(R(0, 66, 78, 38), "#5c6472"); c.f(S((10, 78), (22, 62), (52, 60), (68, 76), (70, 86), (10, 86)), [c2, mulc(c2, .7)]); c.f(S((24, 74), (30, 65), (48, 64), (56, 74)), "#26303f"); [c.f(E(x, 87, 6, 6), "#1b1d24") for x in (23, 57)]
    else: lab_art(c, "leaf", 39, 70, 26, c2); c.f(E(39, 62, 12, 12), "#fff0f2")
    c.text(MAGT[i % 12], 39, 16, 25, c2, w=66, st=(mulc(c1, .45), 1.8)); c.f(R(5, 32, 30, 3), c2, .9); c.f(R(5, 38, 20, 3), c2, .7); c.f(R(48, 34, 25, 12), "#ffffff", .9); c.text("特集", 60, 40, 9, "#c8281e"); c.f(R(60, 92, 14, 9), "#ffffff"); [c.f(R(61.5 + j * 2, 93, 1, 7), "#222222") for j in range(6)]
    c.f(R(0, 0, 3, 104), "#ffffff", .5); c.f(R(0, 0, 78, 104), ("h", [(0, (1.06,) * 3), (.8, (1,) * 3), (1, (.8, .8, .88))]), 1, "m"); return c
def a_magazine(rng, px=336):
    c = Cv(600, 400, px, ["#5a6274", "#8b93a4"]); c.f(R(0, 0, 600, 30), ["#2f65c0", "#24509c"]); c.text("雑誌・コミック", 300, 15, 21, "#ffffff", track=.15); ms = [mag(64, i, rng) for i in range(24)]
    for j in range(3):
        y = 34 + j * 122; c.f(R(0, y, 600, 122), ["#3f4658", "#7b8496"]); n = [9, 8, 7][j]; h = [98, 106, 112][j]; dx = 600 / n; w = h * .75
        for i in range(n): m = ms[(j * 8 + i) % 24]; x = i * dx + (dx - w) / 2; c.f(R(x + 5, y + 12, w, h), "#141824", .5, blur=4); c.blit(m, x - 4 if i % 3 == 0 else x + 4, y + 5, h=h - 2, tint=.72); c.blit(m, x, y + 10, h=h, tint=rng.uniform(.95, 1.04))
        yy = y + 102; c.f(R(0, yy, 600, 18), "#1c2233", .45, blur=3); c.f(R(0, yy + 2, 600, 5), "#f2f5fa"); c.f(R(0, yy + 7, 600, 13), ["#c6cdd9", "#8b94a8"]); [c.f(R(14 + i * 100, yy + 8, 60, 10), ["#ffffff", "#ffe04a", "#f4f4f0"][i % 3]) for i in range(6)]
    c.glow(300, 10, 420, 200, "#fff8e4", .28); return c


BKC = ["#8c2f2a", "#2c4a78", "#e8dcc0", "#3f6b4a", "#c98a34", "#5c3a5e", "#d9d3c6", "#b5483a", "#2f7a86", "#e4b84a", "#3a3e4c", "#a8b8a0", "#e08a7a", "#6a8ab0", "#f0ead8", "#7a5a3c"]
BKT = ["春の街", "旅の本", "料理", "坂の上", "珈琲時間", "星", "海の歌", "庭", "日々", "雨音", "物語", "写真集", "歴史", "森", "猫町", "詩集"]
def books(c, x0, x1, base, hmax, rng, sc=1., tint=1., dens=.97):
    """一排竖着的书：厚薄高低不一，书脊有横线和竖排标题"""
    x = x0
    while x < x1 - 8 * sc:
        if rng.random() > dens: x += rng.uniform(8, 26) * sc; continue
        n = int(rng.integers(3, 7)) if rng.random() < .22 else 1; w = rng.uniform(10, 21) * sc; h = hmax * rng.uniform(.72, 1); col = c3(BKC[int(rng.integers(16))]) * rng.uniform(.9, 1.08); tc = "#3a2a24" if col.mean() > .62 else "#f6e8c4"; t = BKT[int(rng.integers(16))]
        for _ in range(n):
            if x + w > x1: break
            b = R(x, base - h, w - .5, h); c.f(b, np.clip(col * tint, 0, 1)); c.f(R(x, base - h + h * .07, w - .5, max(1, h * .018)), tc, .75); c.f(R(x, base - h * .13, w - .5, max(1, h * .03)), tc, .6); c.text(t, x + w / 2, base - h * .54, min(w * .76, h * .62 / len(t)), tc, vert=True, a=.92)
            c.f(b, ("h", [(0, (.60, .58, .64)), (.22, (1.16,) * 3), (.6, (1,) * 3), (1, (.58, .56, .64))]), 1, "m"); c.f(R(x, base - h, w - .5, 1.4 * sc), "#ffffff", .4); x += w
        x += rng.uniform(0, 1.5) * sc
def a_books_row(rng, px=504):
    c = Cv(1000, 250, px, ["#2a1c16", "#4b3426"]); books(c, 4, 996, 222, 196, rng, 2.1); c.f(R(0, 0, 1000, 60), (.34, .28, .34), .85, "m", 20); c.f(R(0, 219, 1000, 6), (.3, .25, .3), .8, "m", 2); c.f(R(0, 222, 1000, 28), ["#d89a5c", "#9a5f32"]); c.f(R(0, 222, 1000, 3), "#f6cf98"); [c.f(CL([(0, 230 + i * 6), (300, 232 + i * 6 + rng.uniform(-2, 2)), (700, 229 + i * 6), (1000, 231 + i * 6)], 1.2), "#7a4522", .5) for i in range(3)]; c.f(R(0, 0, 1000, 9), ["#c98a50", "#7a4a28"]); return c


def a_tray(rng, px=504):
    c = Cv(1000, 250, px, ["#6d4630", "#c08a56"]); c.f(R(0, 0, 1000, 50), (.5, .4, .4), .8, "m", 16); kinds = ["melon", "croissant", "ring", "tart", "toast", "bun"]
    for i in range(3):
        x = 8 + i * 332; c.f(R(x + 4, 128, 316, 96, 8), "#2a1810", .6, blur=6); c.f(P((x + 14, 76), (x + 306, 76), (x + 320, 204), (x, 204)), ["#c89868", "#e9c08c"]); c.f(P((x + 22, 84), (x + 298, 84), (x + 310, 196), (x + 10, 196)), ["#f6ecd8", "#fffaf0"]); c.f(R(x, 202, 320, 12, 3), ["#f2cf9c", "#a8703e"])
        for j in range(3):
            for m in range(4): s = loaf(90, kinds[i * 2 + (1 if m > 1 else 0)], rng); w = 68 + j * 7; xx = x + 20 - j * 5 + m * (70 + j * 4) + rng.uniform(-3, 3); y = 62 + j * 39; c.f(E(xx + w / 2 + 4, y + w * .66, w * .48, 7), "#5a3018", .5, blur=3); c.blit(s, xx, y, w=w, tint=.80 + .11 * j)
        c.f(R(x + 106, 206, 108, 38, 3), "#1f2a24"); c.f(R(x + 109, 209, 102, 32, 2), "#2c3a32"); c.text(["メロンパン", "ドーナツ", "食パン"][i], x + 160, 218, 14, "#fff6dc", w=92); c.text("¥%d" % [180, 220, 260][i], x + 160, 232, 13, "#ffd86a")
    c.f(R(0, 244, 1000, 6), "#8a5630"); c.glow(500, -30, 640, 260, "#ffe2a8", .34); return c


def a_plush(rng, px=504):
    """小摆件：彩陶球、花瓶、风车、木鸟、玻璃球——没有脸"""
    c = Cv(1000, 250, px, ["#8a6a58", "#d9b48c"]); c.f(R(0, 0, 1000, 44), (.45, .38, .44), .8, "m", 14); c.f(R(0, 196, 1000, 20), ["#c99a68", "#f2cf9c"]); b = 208
    def sh(x, w): c.f(E(x + 5, b, w, 7), "#3a2018", .55, blur=3)
    for i, col in enumerate(("#d8382e", "#f2c43a", "#4a9a6a")):
        x = 52 + i * 88; r = 37; sh(x, r); ball(c, x, b - r + 2, r, r, col); q = E(x, b - r + 2, r, r); c.f(CL([(x - 40, b - r + 4), (x, b - r + 16), (x + 40, b - r + 4)], 11), "#fff4e0", clip=q); [c.f(rot(R2(x - 30 + m * 12, b - r + 12, 7, 7), .78), mulc(col, .85), clip=q) for m in range(6)]; c.f(q, ("r", [(0, (1,) * 3), (.7, (1,) * 3), (1, (.62, .6, .7))]), 1, "m"); c.f(CL([(x - 7, b - 2 * r + 4), (x, b - 2 * r - 12), (x + 7, b - 2 * r + 4)], 4), "#c8302a")
    for i, col in enumerate(("#2f74b8", "#e8e2d4")):
        x = 322 + i * 78; sh(x, 26); q = S((x - 11, b - 108), (x + 11, b - 108), (x + 12, b - 84), (x + 30, b - 46), (x + 20, b - 2), (x - 20, b - 2), (x - 30, b - 46), (x - 12, b - 84))
        for d in (-1, 0, 1): c.f(CL([(x, b - 104), (x + d * 9, b - 138), (x + d * 24, b - 162 + abs(d) * 10)], 2), "#5a7a3a"); lab_art(c, "leaf", x + d * 14, b - 132, 9, "#6a9a44"); [c.f(E(x + d * 24 + np.cos(a) * 6, b - 166 + abs(d) * 10 + np.sin(a) * 6, 5.4, 5.4), ["#ffe9f0", "#f08aa8"] if i == 0 else ["#fff3b8", "#f2b02e"]) for a in np.arange(5) * 1.257]; c.f(E(x + d * 24, b - 166 + abs(d) * 10, 3, 3), "#e0782a")
        c.f(q, col); [c.f(CL([(x - 34, b - 60 + j * 14), (x - 12, b - 66 + j * 14), (x + 12, b - 54 + j * 14), (x + 34, b - 60 + j * 14)], 3.4), "#f4f8fc" if i == 0 else "#3a5a8a", clip=q) for j in range(3)]; c.f(q, CYL, 1, "m")
    for i, (c1, c2) in enumerate((("#e8584a", "#ffd9c8"), ("#4a8ad0", "#d8ecff"), ("#f4c23a", "#fff4cc"))):
        x = 486 + i * 86; sh(x, 22); c.f(L([(x, b), (x, b - 78)], 4), "#b5834e"); c.f(R(x - 16, b - 12, 32, 12, 3), ["#c88a50", "#7a4a28"])
        for a in range(8): th = a * np.pi / 4 + .2; t2 = th + .62; c.f(P((x, b - 98), (x + np.cos(th) * 46, b - 98 + np.sin(th) * 46), (x + np.cos(t2) * 31, b - 98 + np.sin(t2) * 31)), c1 if a % 2 else c2); c.f(L([(x, b - 98), (x + np.cos(th) * 46, b - 98 + np.sin(th) * 46)], 1), mulc(c1, .6), .7)
        c.f(E(x, b - 98, 6, 6), "#fff6dc")
    for i, (wl, rf) in enumerate((("#f4ead8", "#d8503a"), ("#f2c86a", "#3a6a9a"), ("#dfe8e0", "#4a8a5a"))):      # 陶房子
        x = 752 + i * 50; hh = (62, 84, 54)[i]; sh(x, 22); c.f(R(x - 20, b - hh, 40, hh), ("h", [(0, mulc(wl, 1.05)), (.7, wl), (1, mulc(wl, .7))])); c.f(P((x - 26, b - hh + 2), (x, b - hh - 26), (x + 26, b - hh + 2)), [mixc(rf, "#ffffff", .2), mulc(rf, .85)]); c.f(L([(x - 26, b - hh + 2), (x, b - hh - 26)], 2), "#ffffff", .5); c.f(R(x - 7, b - 24, 14, 24, 6), "#6a4028"); [c.f(R(x + d, b - hh + 10 + r * 20, 10, 11, 1), "#ffd88a") for d in (-14, 4) for r in range(2 if hh > 70 else 1)]
    for i, col in enumerate(()): x = 748 + i * 46; y = b - 22; sh(x, 22); c.f(P((x - 24, y - 12), (x - 36, y - 7), (x - 24, y - 3)), "#f2c43a"); c.f(S((x - 26, y - 2), (x - 14, y - 20), (x + 6, y - 22), (x + 26, y - 34), (x + 18, y + 2), (x + 4, y + 18), (x - 14, y + 16)), [mixc(col, "#ffffff", .25), col, mulc(col, .65)]); c.f(S((x - 6, y - 8), (x + 10, y - 12), (x + 14, y + 4), (x - 2, y + 6)), mulc(col, .7))
    for i, col in enumerate(("#8ad0e4", "#f0a0bc")): x = 900 + i * 64; sh(x, 25); ball(c, x, b - 48, 28, 28, col); c.f(P((x - 12, b - 34), (x, b - 58), (x + 12, b - 34)), "#4a8a5a" if i == 0 else "#ffffff", .85); c.f(E(x, b - 30, 22, 8), "#ffffff", .7, clip=E(x, b - 48, 27, 27)); c.f(R(x - 18, b - 24, 36, 23, 4), ["#a86c3c", "#6a3e20"]); c.f(R(x - 18, b - 24, 36, 2.5), "#e0ac74")
    c.f(R(0, 214, 1000, 36), ["#b97e4a", "#7e4e2a"]); c.f(R(0, 213, 1000, 3.5), "#ffe0ae"); [(c.f(R(x, 220, 58, 23, 2), "#fffaf0"), c.text("¥%d" % p, x + 29, 231, 16, "#b5322a")) for x, p in ((112, 880), (336, 1200), (544, 480), (768, 650), (904, 980))]; c.glow(500, -40, 640, 240, "#fff0cc", .30); return c


# ================================================================ 木纹、布褶、玻璃窗
def wood(c, x, y, w, h, col, rng, vert=True, plank=0, k=1., clip=None):
    """木板：长条木纹 + 板缝（深缝亮边）"""
    X0, Y0 = max(0, int(round(x * c.k))), max(0, int(round(y * c.k))); X1, Y1 = min(c.w, int(round((x + w) * c.k))), min(c.h, int(round((y + h) * c.k)))
    if X1 - X0 < 2 or Y1 - Y0 < 2: return c
    ww, hh = X1 - X0, Y1 - Y0; a, b = (hh, ww) if vert else (ww, hh); n = noise(max(4, a // 22), b, max(2.5, 5 * c.k), rng); n = cv2.resize(n, (b, a), interpolation=cv2.INTER_LINEAR); n2 = cv2.resize(noise(max(4, a // 9), b, max(6, 26 * c.k), rng, 2), (b, a)); g = np.sin((n2 * 9 + np.arange(b, dtype=F)[None] / max(b, 1) * 2) * 6.28) * .5 + .5
    v = 1 + (n - .5) * .42 * k + (g - .5) * (.13 if min(w, h) * c.k > 150 else .05) * k
    if plank:
        s = plank * c.k; i = np.floor(np.arange(b) / s).astype(int); r = rng.random(i.max() + 1) * .22 + .89; f = np.arange(b) - i * s; lw = max(1.2, c.k * 1.1); v = v * r[i][None].astype(F) * np.where(f < lw, .42, np.where(f < lw * 2.2, 1.22, 1))[None].astype(F)
    if not vert: v = v.T
    v = v[..., None]; m = np.ones((hh, ww), F) if clip is None else c.mask(clip, X0, Y0, ww, hh); cc = c3(col)[None, None] * v; cc = cc * np.where(v < 1, np.array([1.02, .98, .97], F), np.array([1.0, 1.0, .97], F)); c.comp(X0, Y0, m, np.clip(cc, 0, 1)); return c


def curtain(c, x0, x1, y0, y1, col, rng, fold=16., a=1., pat=None, gather=0., flare=0., hem=True, deep=1.):
    """布帘：随机宽窄的褶子，亮脊 + 冷暗谷，越往下越舒展；gather>0 = 收到一边（x0 侧）"""
    X0, X1, Y0, Y1 = int(x0 * c.k), min(c.w, int(x1 * c.k)), int(y0 * c.k), min(c.h, int(y1 * c.k)); w, h = X1 - X0, Y1 - Y0
    if w < 2: return c
    n = max(3, int((x1 - x0) / fold) + 3); kn = np.concatenate([[0], np.cumsum(rng.uniform(.6, 1.5, n))]); kn = kn / kn[-1] * (1 + .0); xs = (np.arange(w) + .5) / w; yy = (np.arange(h) + .5) / h; sway = (np.sin(yy * 3.1 + rng.random() * 6) * .012)[:, None]; u = np.clip(xs[None] + sway + (np.interp(xs, [0, .5, 1], [0, .012, 0])[None] * yy[:, None]), 0, .9999); ph = np.interp(u, kn, np.arange(len(kn))); f = ph % 1; i = np.minimum(ph.astype(int), n - 1); amp = rng.uniform(.7, 1.15, n)[i] * (.75 + .35 * yy[:, None])
    sh = np.interp(f, [0, .08, .30, .46, .72, .93, 1], [-1, -.62, .55, .72, .05, -.72, -1]).astype(F) * amp * deep; base = np.broadcast_to(c3(col), (h, w, 3)).copy()
    if pat is not None: base = pat(base, ph, yy[:, None] * (y1 - y0), f)
    t = sh[..., None]; lit = base * (1 + np.clip(t, 0, 1) * .16); dark = base * (1 + np.clip(t, -1, 0) * np.array([.52, .48, .38], F)); o = np.where(t > 0, lit, dark); o = o * (1.03 - .22 * yy[:, None, None] ** 2); o = o * (1 - .45 * np.exp(-yy[:, None, None] * 14)); m = np.full((h, w), a, F)
    if hem: hm = np.abs(yy - .945) < .004; o[hm] *= .80; edge = (1 - .006 * (1 - np.clip(sh, -1, 1))); m *= (yy[:, None] < edge)
    c.comp(X0, Y0, m, np.clip(o, 0, 1).astype(F)); return c


def win_bg(px, top="#2a3040", bot="#4a4a52"):
    c = Cv(200, 200, px, [top, bot]); return c
def win_fin(c, k=1.):
    """檐下的影 + 玻璃里略冷的空气"""
    c.f(R(0, 0, 200, 200), (.84, .85, .90), k, "m"); c.f(R(0, 0, 200, 26), (.42, .44, .58), .75 * k, "m", 11); c.f(R(0, 0, 10, 200), (.5, .52, .64), .5 * k, "m", 5); c.f(R(0, 0, 200, 200), "#8fb0d0", .05); return c


def a_curtain(i, rng, px=168):
    if i == 0:      # 白纱两层，中间露一条暗屋
        c = win_bg(px, "#39404e", "#5c5650"); c.glow(112, 84, 60, 70, "#ffcf8a", .35); c.f(R(84, 118, 60, 82), "#3a3438", .8); curtain(c, 0, 92, 4, 200, "#dfe2e8", rng, 11, .93); curtain(c, 112, 200, 4, 200, "#dfe2e8", rng, 11, .93)
        for a, b in ((0, 92), (112, 200)):
            c.f(L([(a, 168), (b, 168)], 1.2), "#ffffff", .5)
            for x in range(a + 5, b - 2, 9): c.f(E(x, 176, 2.6, 2.6), "#ffffff", .6); c.f(E(x, 176, 1, 1), "#8a94a8", .6)
    elif i == 1: c = win_bg(px); curtain(c, 0, 101, 5, 200, "#d8c4a0", rng, 17); curtain(c, 99, 200, 5, 200, "#d8c4a0", rng, 17); c.f(R(98.6, 6, 2, 192), "#5a4a3c", .7)
    elif i == 2:
        c = win_bg(px, "#5a626e", "#857c70"); curtain(c, 40, 160, 4, 200, "#cfd6de", rng, 9, .82, deep=.6)
        for a, b in ((0, 62), (140, 200)): c.f(R(a + 4 if a else a - 7, 8, b - a, 192), "#1c2230", .5, blur=4); curtain(c, a, b, 4, 200, "#6d84a0", rng, 13)
    elif i == 3:
        def pat(b, ph, y, f): s = f[..., None]; return np.where((s > .16) & (s < .50), c3("#5f8f6c"), np.where((s > .60) & (s < .68), c3("#8fb59a"), b)).astype(F)
        c = win_bg(px); curtain(c, 0, 118, 5, 200, "#ece4cf", rng, 25, pat=pat); c.f(R(116, 10, 12, 190), "#10141e", .55, blur=5); curtain(c, 150, 200, 5, 200, "#ece4cf", rng, 22, pat=pat); c.glow(134, 80, 26, 60, "#ffc880", .4)
    elif i == 4:    # 半拉开：暗屋里一盏灯、半截柜子
        c = win_bg(px, "#252b3a", "#3c3a42"); c.f(R(86, 30, 114, 120), ["#4b4a55", "#6a5c52"]); c.f(R(86, 150, 114, 50), ["#3c2e2a", "#2a2224"]); c.f(R(98, 44, 34, 44), "#2c2a32"); c.f(R(101, 47, 28, 38), ["#7c98b0", "#b8c4a8"]); c.f(R(146, 112, 54, 60), ["#8a5c3a", "#4c3022"]); c.f(R(146, 110, 54, 4), "#c08a58"); [c.f(R(150, 120 + j * 17, 48, 14), "#6c442a") for j in range(3)]; c.glow(172, 84, 62, 62, "#ffc470", .9); c.f(P((160, 66), (184, 66), (191, 90), (153, 90)), ["#fff0c4", "#ffd080"]); c.f(R(170, 90, 4, 18), "#5a3a26"); c.f(E(172, 109, 10, 3), "#5a3a26"); c.f(R(84, 5, 10, 195), "#0e121c", .6, blur=5); curtain(c, 0, 88, 4, 200, "#b8705c", rng, 12); curtain(c, 188, 200, 4, 200, "#b8705c", rng, 6)
    else:           # 百叶
        c = win_bg(px, "#2a303c", "#54504e"); c.glow(130, 120, 80, 80, "#ffc884", .45); n = 21
        for j in range(n):
            y = 12 + j * 9.1; t = j / n; c.f(P((2, y), (198, y), (198, y + 6.2), (2, y + 6.2)), [mulc("#f0eee8", 1.0 - .12 * t), mulc("#b4b8c2", 1.0 - .12 * t)]); c.f(R(2, y + 6.0, 196, 1.2), "#4a5060", .75); c.f(R(2, y, 196, .9), "#ffffff", .6)
        c.f(R(0, 0, 200, 11), ["#f4f2ec", "#b8bac2"]); [c.f(R(x, 10, 1.4, 190), "#7c8290", .85) for x in (34, 100, 166)]; c.f(R(182, 10, 1.2, 110), "#e8e8e8"); c.f(R(180.6, 118, 4, 11, 1.6), "#f4f2ec")
    c.f(R(0, 0, 200, 5), "#5a5450" if i != 5 else "#d8d6d2"); return win_fin(c)


def a_shoji(rng, px=168):
    c = Cv(200, 200, px, ["#e8d8b0", "#f6e6bf", "#e4cfa0"]); c.glow(100, 104, 130, 120, "#fff0c0", .5); c.f(R(0, 0, 200, 200), "#d8b888", .12)
    c.f(S((128, 200), (132, 150), (150, 136), (170, 150), (176, 200)), "#b8955c", .30, blur=5); c.f(S((20, 200), (30, 160), (48, 120), (44, 168), (64, 200)), "#8c9a5c", .22, blur=3); c.grain(.035, 5, rng)
    def bar(x, y, w, h): c.f(R(x + 1.4, y + 2, w, h), "#8a6434", .45, blur=1.2); c.f(R(x, y, w, h), ["#a87444", "#8a5a30"] if h > w else "#9c6a3c"); c.f(R(x, y, w if w > h else 1, 1 if w > h else h), "#dca878")
    for p in (6, 103):
        for i in range(1, 4): bar(p + i * 22.8 - 1.4, 8, 2.8, 184)
        for j in range(1, 7): bar(p, 8 + j * 26.4, 91, 2.8)
        wood(c, p - 4, 2, 7, 198, "#8a5a34", rng); wood(c, p + 88, 2, 7, 198, "#8a5a34", rng); c.f(R(p - 4, 2, 1.2, 198), "#d09c68"); c.f(R(p + 88, 2, 1.2, 198), "#d09c68")
    wood(c, 0, 0, 200, 9, "#7a4e2c", rng, False); wood(c, 0, 190, 200, 10, "#8a5a34", rng, False); c.f(R(0, 190, 200, 1.4), "#d8a26c"); c.f(E(92, 108, 3.4, 8), "#4a2e1a"); c.f(E(112, 108, 3.4, 8), "#4a2e1a"); return win_fin(c, .8)


def a_frost(rng, px=168):
    c = Cv(200, 200, px, ["#aebfcb", "#c4d0d4", "#9fb0ba"]); c.glow(70, 60, 120, 100, "#fff2d4", .55)
    for x, w, h, col in ((20, 18, 52, "#e8889c"), (42, 16, 66, "#5aa08c"), (64, 22, 40, "#f0c84a"), (132, 20, 60, "#4a88c8"), (158, 26, 46, "#f2ece0")): c.f(R(x, 178 - h, w, h, 5), col, .62, blur=4.5); c.f(R(x + w * .3, 168 - h, w * .4, 14, 3), "#ffffff", .5, blur=3.5)
    c.f(R(0, 176, 200, 24), "#6f7c86", .7, blur=4); n = noise(c.h, c.w, 1.5 * c.k, rng, 2); gx = cv2.GaussianBlur(n, (0, 0), 1.6 * c.k / 3); e = np.gradient(gx, axis=1) * 12 + np.gradient(gx, axis=0) * 12; c.rgb *= (1 + np.clip(e, -.045, .045))[..., None]
    for x in (0, 97, 193): c.f(R(x + 2, 0, 7, 200), "#20283a", .35, blur=2); c.f(R(x, 0, 7, 200), ("h", [(0, "#f4f5f6"), (1, "#a6adb8")]))
    c.f(R(0, 0, 200, 7), "#d8dce2"); c.f(R(0, 192, 200, 8), ["#f2f4f6", "#a6adb8"]); c.f(R(90, 96, 6, 16, 2), "#5a6270"); return win_fin(c, .8)


# ================================================================ 门
def panel(c, x, y, w, h, b=3., d=1.):
    """凹进去的门芯板：上左暗、下右亮"""
    c.f(P((x, y), (x + w, y), (x + w - b, y + b), (x + b, y + b)), (.45, .45, .52), .85 * d, "m"); c.f(P((x, y), (x + b, y + b), (x + b, y + h - b), (x, y + h)), (.62, .62, .68), .8 * d, "m"); c.f(P((x, y + h), (x + w, y + h), (x + w - b, y + h - b), (x + b, y + h - b)), "#ffffff", .42 * d); c.f(P((x + w, y), (x + w, y + h), (x + w - b, y + h - b), (x + w - b, y + b)), "#ffffff", .22 * d)
def glasspane(c, x, y, w, h, warm=.5, rng=None, dark="#232b38"):
    """门上的压花玻璃：透出里面的暖光和几块模糊的东西"""
    cl = R(x, y, w, h); c.f(cl, [mixc(dark, "#8a98a8", .35), mixc("#d8b684", "#8a98a8", .35), mixc("#8a6a48", dark, .35)]); c.f(E(x + w * .62, y + h * .36, w * .5, h * .22), "#ffe2a8", warm * .8, blur=w * .14, clip=cl); c.f(R(x + w * .06, y + h * .55, w * .3, h * .5), "#5a7a5a", .55, blur=w * .07, clip=cl); c.f(R(x + w * .55, y + h * .68, w * .34, h * .4), "#7a4a34", .6, blur=w * .07, clip=cl)
    for i in range(1, int(w / 3.2)): c.f(R(x + i * 3.2, y, .9, h), "#ffffff", .14, clip=cl); c.f(R(x + i * 3.2 + 1.2, y, .8, h), "#1c2430", .14, clip=cl)
    c.f(R(x, y, w, h * .10), (.4, .42, .5), .8, "m", 2, clip=cl); c.f(R(x, y, 1.5, h), "#0e121a", .7); c.f(R(x, y, w, 1.5), "#0e121a", .8); return
    c.f(R(x, y, w, h), [dark, mixc(dark, "#6a5a4a", .45)]); cl = R(x, y, w, h); c.f(E(x + w * .6, y + h * .5, w * .7, h * .36), "#ffc27a", warm * .62, blur=w * .22, clip=cl); c.f(R(x, y, w, h * .10), (.4, .42, .5), .8, "m", 2, clip=cl); c.f(R(x, y, 1.5, h), "#0e121a", .7); c.f(R(x, y, w, 1.5), "#0e121a", .8)
def handle(c, x, y, h, col="#c8b48a", bar=True):
    if bar: c.f(R(x + 2.5, y + 2, 5, h, 2.5), "#10121a", .5, blur=1.6); c.f(R(x, y, 5, h, 2.5), ("h", [(0, mulc(col, .75)), (.35, mixc(col, "#ffffff", .5)), (1, mulc(col, .55))])); [c.f(R(x - 1, yy, 7, 4, 1), mulc(col, .7)) for yy in (y + 5, y + h - 9)]
    else: c.f(R(x - 3, y, 11, h, 3), mulc(col, .62)); c.f(R(x - 3, y, 11, 1.4, 1), "#ffffff", .5); c.f(R(x - 16, y + h * .36, 20, 5, 2.4), "#10121a", .45, blur=1.4); c.f(R(x - 17, y + h * .32, 21, 5, 2.4), [mixc(col, "#ffffff", .5), mulc(col, .7)]); c.f(E(x + 2.5, y + h * .72, 2.4, 2.4), "#20222a")
def mailslot(c, x, y, w, h, col="#b8bcc6"): c.f(R(x + 1.5, y + 2, w, h, 2), "#10121a", .45, blur=1.4); c.f(R(x, y, w, h, 2), [mixc(col, "#ffffff", .45), col, mulc(col, .7)]); c.f(R(x + 4, y + h * .30, w - 8, h * .34, 1), "#1c2028"); c.f(R(x + 4, y + h * .62, w - 8, 1.2), "#ffffff", .7); c.text("POST", x + w / 2, y + h * .84, h * .24, "#3a404c")


def a_door(i, rng, px=160):
    c = Cv(200, 400, px, "#3a3434"); fr = ["#3c261c", "#c8cace", "#4a3a2c", "#24262c"][i]; x0, y0, w, h = 13, 13, 174, 380
    if i in (0, 2): wood(c, 0, 0, 200, 400, fr, rng)
    else: c.f(R(0, 0, 200, 400), [mulc(fr, 1.05), mulc(fr, .9)])
    c.f(R(0, 0, 3, 400), "#ffffff", .22); c.f(R(x0 - 3, y0 - 3, w + 6, h + 10), "#0e0c10", .85)
    if i == 0:
        wood(c, x0, y0, w, h, "#7c4a2c", rng, plank=21.75); c.f(R(x0, y0, w, h), ["#ffffff", "#000000"], .05)
        for j in range(4): y = 52 + j * 62; c.f(R(132, y, 26, 46), "#3a2014"); glasspane(c, 135, y + 3, 20, 40, .9)
        for y in (30, 350): c.f(R(x0, y, w, 9), "#1e1c22", .9); c.f(R(x0, y, w, 1.6), "#6a6870"); [c.f(E(x0 + 12 + k * 30, y + 4.5, 2, 2), "#7a7884") for k in range(6)]
        handle(c, 30, 168, 92, "#c09a5c"); mailslot(c, 56, 206, 62, 22, "#b08c54"); c.f(E(40, 280, 3, 3), "#c09a5c")
    elif i == 1:
        c.f(R(x0, y0, w, h), ["#f2f1ee", "#e2e2e2", "#cfd0d4"]); c.grain(.012, 40, rng)
        for x, y, ww, hh in ((28, 34, 62, 120), (110, 34, 62, 120), (28, 236, 62, 132), (110, 236, 62, 132)): c.f(R(x, y, ww, hh), "#dcdde0" if y > 200 else "#e8e8e8"); panel(c, x, y, ww, hh, 4)
        for x in (28, 110): glasspane(c, x + 8, 42, 46, 104, .55, dark="#34445a"); [c.f(R(x + 8, 42 + q * 34.6, 46, 3), "#f4f4f2") for q in (1, 2)]; c.f(R(x + 29.5, 42, 3, 104), "#f4f4f2"); curtain(c, x + 10, x + 28, 44, 144, "#cfd4dc", rng, 6, .6)
        mailslot(c, 62, 180, 76, 24); handle(c, 168, 172, 46, "#b8bcc6", False); c.f(E(100, 168, 3, 3), "#6a707c")
    elif i == 2:
        c.f(R(x0, y0, w, h), ["#3f7a5e", "#2f6650", "#275644"]); c.grain(.03, 30, rng, 1, 8); c.f(R(28, 32, 144, 132), "#244e3c"); glasspane(c, 32, 36, 136, 124, 1.); [c.f(R(32 + k * 34 - 2.5, 36, 5, 124), ["#4a8a6c", "#2f6650"]) for k in (1, 2, 3)]; [c.f(R(32, 36 + k * 41.3 - 2.5, 136, 5), ["#5a9a7a", "#2f6650"]) for k in (1, 2)]
        for x, y, ww, hh in ((28, 226, 66, 144), (106, 226, 66, 144)): c.f(R(x, y, ww, hh), "#2b5f4a"); panel(c, x, y, ww, hh, 5); wood(c, x + 12, y + 12, ww - 24, hh - 24, "#37725a", rng, k=.35); panel(c, x + 12, y + 12, ww - 24, hh - 24, 2.5, .6)
        mailslot(c, 58, 182, 70, 24, "#c8a45c"); handle(c, 166, 176, 46, "#d0a858", False); c.f(R(x0, y0, 2, h), "#8ac0a4", .6)
        c.f(E(100, 106, 33, 33), "#6a4a2c", .0)
    else:
        c.f(R(x0, y0, w, h), ["#4a4e58", "#3c4049", "#30333b"]); c.grain(.02, 24, rng, 1, 10); [(c.f(R(x0, y, w, 2), "#1c1e24"), c.f(R(x0, y + 2, w, 1.2), "#7a808e", .8)) for y in range(60, 392, 47)]
        c.f(R(142, 13, 26, 380), "#15171c"); wood(c, 144, 13, 22, 380, "#a06c42", rng); glasspane(c, 40, 34, 16, 250, .8); panel(c, 37, 31, 22, 256, 3, .7); handle(c, 122, 150, 130, "#c4c8d0"); mailslot(c, 66, 214, 46, 20, "#9aa0ac"); c.f(R(110, 296, 14, 20, 2), "#14161a"); c.f(E(117, 302, 3, 3), "#58d08c")
    c.f(R(x0, y0, w, 26), (.40, .40, .50), .72, "m", 9); c.f(R(x0, y0, 8, h), (.6, .6, .7), .6, "m", 4); c.f(R(x0, 384, w, 9), ["#a8abb2", "#62666e"]); c.f(R(0, 393, 200, 7), ["#8c8a88", "#5a5858"]); c.f(R(0, 393, 200, 1.4), "#dcdad6"); return c


def a_slide(i, rng, px=212):
    """两扇木格推拉门"""
    fr = ["#8a5632", "#b07a48", "#5a3826"][i]; c = Cv(400, 400, px, fr); wood(c, 0, 0, 400, 400, fr, rng); ox = 16
    for d, x in enumerate((ox, 197)):
        w = 187; y0, h = 28, 358; c.f(R(x + (5 if d == 0 else -8), y0, w, h), "#120c0c", .55, blur=5); wood(c, x, y0, w, h, mulc(fr, 1.12 if d == 0 else 1.0), rng); c.f(R(x, y0, 2, h), mixc(fr, "#ffffff", .45)); c.f(R(x + w - 2, y0, 2, h), mulc(fr, .45)); ix, iw = x + 17, w - 34
        if i == 0:      # 千本格子 + 纸光
            c.f(R(ix, y0 + 18, iw, 322), ["#f2d9a0", "#e8c886", "#c89c60"]); c.glow(ix + iw / 2, 190, 110, 150, "#fff2c8", .6); c.f(R(ix, y0 + 18, iw, 322), "#b07a44", .10); c.f(S((ix + 20, 370), (ix + 28, 250), (ix + 48, 224), (ix + 70, 250), (ix + 80, 370)), "#8a5c38", .30, blur=7, clip=R(ix, y0 + 18, iw, 322)) if d else None
            for k in range(17): xx = ix + 2 + k * 9.1; c.f(R(xx + 2, y0 + 18, 4, 322), "#5a341c", .45, blur=1); c.f(R(xx, y0 + 18, 4.4, 322), ("h", [(0, mixc(fr, "#ffffff", .35)), (.3, fr), (1, mulc(fr, .6))]))
            for y in (112, 206, 300): c.f(R(ix, y, iw, 7), [mixc(fr, "#ffffff", .3), mulc(fr, .72)]); c.f(R(ix, y + 7, iw, 3), "#3a2010", .5)
        elif i == 1:    # 方格 + 磨砂玻璃，下半木板
            c.f(R(ix, y0 + 18, iw, 208), ["#b8c8cc", "#dfe4da", "#c4c8ba"]); c.glow(ix + iw * .5, 150, 90, 100, "#fff0c4", .75); c.f(R(ix + 18, 196, 26, 56, 8), "#6a9a6c", .45, blur=6, clip=R(ix, y0 + 18, iw, 208)); c.f(R(ix + 92, 170, 34, 84, 8), "#a8603c", .35, blur=8, clip=R(ix, y0 + 18, iw, 208))
            for k in range(1, 5): c.f(R(ix + k * iw / 5 - 1, y0 + 18, 7, 208), "#3a2410", .35, blur=1.6); c.f(R(ix + k * iw / 5 - 3, y0 + 18, 6, 208), ("h", [(0, mixc(fr, "#ffffff", .5)), (.3, fr), (1, mulc(fr, .6))]))
            for k in range(1, 6): c.f(R(ix, y0 + 18 + k * 208 / 6 - 1, iw, 7), "#3a2410", .35, blur=1.6); c.f(R(ix, y0 + 18 + k * 208 / 6 - 3, iw, 6), [mixc(fr, "#ffffff", .45), mulc(fr, .7)])
            wood(c, ix, y0 + 244, iw, 98, mulc(fr, .88), rng, plank=iw / 6); panel(c, ix, y0 + 244, iw, 98, 4)
        else:           # 大玻璃，里面暖光小店，下裙板
            g = R(ix, y0 + 18, iw, 238); c.f(g, ["#2a2220", "#4c3426", "#33241e"]); [c.f(R(ix, 96 + k * 44, iw, 5), "#8a5a34", .9) for k in range(3)]
            for k in range(3):
                xx = ix + 4
                while xx < ix + iw - 10: ww = rng.uniform(7, 15); hh = rng.uniform(16, 34); cc = ["#c8543a", "#e8d8b0", "#5a7a52", "#3a5a80", "#d8a040", "#7a4a34"][int(rng.integers(6))]; c.f(R(xx, 96 + k * 44 - hh, ww, hh, 2), [mulc(cc, .95), mulc(cc, .55)], clip=g); c.f(R(xx + 1.5, 96 + k * 44 - hh + 3, 2, hh - 6), "#ffe9c0", .4, clip=g); xx += ww + rng.uniform(1, 5)
            c.glow(ix + iw * .5, 76, 80, 110, "#ffc070", .85); c.f(E(ix + iw * .5, 66, 15, 11), "#fff0c8"); c.f(R(ix + iw * .5 - .8, 46, 1.6, 14), "#1a1210"); c.f(R(ix, 226, iw, 58), ["#7a4e30", "#3c261a"]); c.f(R(ix, 225, iw, 3), "#e0a870")
            for k in (1, 2): c.f(R(ix + k * iw / 3 - 3, y0 + 18, 6, 238), ("h", [(0, mixc(fr, "#ffffff", .45)), (.3, fr), (1, mulc(fr, .55))]))
            c.f(R(ix, 130, iw, 6), [mixc(fr, "#ffffff", .4), mulc(fr, .7)]); wood(c, ix, y0 + 270, iw, 72, mulc(fr, 1.1), rng, False, plank=24); panel(c, ix, y0 + 270, iw, 72, 4)
        hx = x + w - 12 if d == 0 else x + 5; c.f(R(hx, 200, 8, 44, 3), "#1c1410"); c.f(R(hx + 5.6, 202, 1.6, 40), mixc(fr, "#ffffff", .5)); c.f(R(ix, y0 + 18, iw, 16), (.4, .38, .46), .7, "m", 5)
    wood(c, 0, 0, 400, 26, mulc(fr, .82), rng, False); c.f(R(0, 24, 400, 5), "#140e0e", .9); c.f(R(0, 0, 400, 2), mixc(fr, "#ffffff", .4)); c.f(R(0, 26, 400, 30), (.45, .44, .55), .65, "m", 9); c.f(R(0, 386, 400, 14), ["#6c6460", "#3a3434"]); c.f(R(0, 386, 400, 2), "#b8aca0"); return c


def a_shutter(rng, px=376):
    c = Cv(800, 400, px, ["#c6ccd2", "#b4bbc4"]); c.f(R(0, 0, 800, 400), "#3f9fb4", .0)
    c.f(S((-60, 420), (-40, 210), (120, 150), (260, 230), (420, 120), (560, 200), (700, 90), (880, 180), (880, 430)), ["#f7a8c4", "#ee6f9e"]); c.f(S((-60, 430), (-40, 300), (140, 250), (300, 320), (470, 240), (640, 310), (880, 250), (880, 440)), ["#7a5cc0", "#4a3a94"]); c.f(CL([(-20, 292), (140, 246), (300, 316), (470, 236), (640, 306), (820, 246)], 9), "#ffffff", .9)
    for x, y, r, col in ((700, 78, 52, "#ffd23c"), (96, 92, 30, "#3cc0d0"), (182, 60, 15, "#f2664a")): c.f(E(x, y, r + 7, r + 7), "#ffffff"); c.f(E(x, y, r, r), col)
    for ch, x, y, r, c1, c2 in zip("さくら坂", (170, 330, 480, 640), (208, 186, 214, 196), (-.10, .07, -.05, .09), ("#ffe24a", "#4ad0c8", "#ff9a4a", "#b8f06a"), ("#ff8a2c", "#2a7ad0", "#f0386a", "#2c9a6a")): c.text(ch, x + 8, y + 9, 168, "#22204a", ro=r, st=("#22204a", 16)); c.text(ch, x, y, 168, [c1, c2], ro=r, st=("#ffffff", 9)); c.f(CL([(x - 46, y - 52), (x - 20, y - 62)], 7), "#ffffff", .7)
    for _ in range(40):
        x, y, s, a = rng.uniform(0, 800), rng.uniform(20, 380), rng.uniform(7, 15), rng.uniform(0, 6.28); c.f(rot(S((x, y + s), (x - s * .6, y), (x - s * .2, y - s * .8), (x, y - s * .55), (x + s * .2, y - s * .8), (x + s * .6, y)), a, (x, y)), "#fff0f6" if rng.random() < .6 else "#ffc2d8", .92)
    for x in (236, 418, 560): [c.f(R(x + k * 16, 268 + k * 9, 5, 40 + (k * 31) % 60, 2.5), "#ff5c8c" if k % 2 else "#4ad0c8") for k in range(2)]
    n = 22; hh = 400 / n; y = (np.arange(c.h) / c.k % hh) / hh; v = np.interp(y, [0, .08, .16, .30, .62, .86, .95, 1], [.45, .62, 1.12, 1.10, .98, .84, .62, .45]).astype(F)[:, None, None]; c.rgb *= np.concatenate([v * .99 + .01, v * .985 + .015, v * .95 + .05], -1)
    c.f(R(0, 382, 800, 18), ["#8a929e", "#5a626e"]); c.f(R(0, 382, 800, 3), "#e8ecf0"); c.f(R(360, 386, 80, 8, 3), "#2c323c"); c.f(R(0, 0, 800, 34), (.4, .42, .55), .7, "m", 14); [c.f(R(x, 0, 10, 400), ["#8a929e", "#666e7a"]) for x in (0, 790)]; c.grain(.03, 60, rng); return c


# ================================================================ 俯看的菜筐、果筐、花桶
def a_crate(kind, rng, px=256):
    c = Cv(600, 300, px, "#3a2a22"); n = 3 if kind != "flower" else 0
    def leafy(x, y, r, cols, m=9):
        for ring in range(3):
            for k in range(m - ring * 2): a = k * 6.28 / (m - ring * 2) + ring * .5 + rng.uniform(-.2, .2); rr = r * (1 - ring * .3); q = S((x, y), (x + np.cos(a - .45) * rr * .75, y + np.sin(a - .45) * rr * .75), (x + np.cos(a) * rr, y + np.sin(a) * rr), (x + np.cos(a + .45) * rr * .75, y + np.sin(a + .45) * rr * .75)); c.f(("P", q[1] + (1.5, 2.5)), "#17301a", .45); c.f(q, [mixc(cols[ring], "#ffffff", .18), cols[ring]]); c.f(L([(x, y), (x + np.cos(a) * rr * .85, y + np.sin(a) * rr * .85)], 1.6), "#e8f4c8", .55)
    for i in range(n):
        x0 = 5 + i * 199; w = 192; wood(c, x0, 6, w, 288, "#b98552", rng, False, plank=24); c.f(R(x0 + 11, 17, w - 22, 266), "#2c1c14"); cl = R(x0 + 11, 17, w - 22, 266); typ = {"veg": ["tomato", "cabbage", "carrot"], "fruit": ["apple", "orange", "grape"]}[kind][i]
        if typ in ("tomato", "apple", "orange"):
            col = {"tomato": "#dc3a2c", "apple": "#c8283a", "orange": "#f2921e"}[typ]; r = 23
            for layer in range(2):
                for a in range(5 if layer else 6):
                    for b in range(7 if layer else 8):
                        x = x0 + 20 + a * 34 + (17 if b % 2 else 0) + layer * 12 + rng.uniform(-3, 3); y = 24 + b * 35 + layer * 14 + rng.uniform(-3, 3); rr = r * rng.uniform(.9, 1.06)
                        if x > x0 + w - 12: continue
                        c.f(E(x + 3, y + 5, rr, rr), "#1a0c0a", .5, blur=3, clip=cl); cc = mulc(col, (.62 if layer == 0 else 1) * rng.uniform(.9, 1.05)); c.f(E(x, y, rr, rr), ("r", [(0, mixc(cc, "#ffffff", .16)), (.62, cc), (1, mulc(cc, .55))]), clip=cl); c.f(E(x - rr * .34, y - rr * .4, rr * .24, rr * .17), "#ffffff", .75 if layer else .3, blur=.8, clip=cl)
                        if typ == "tomato": [c.f(L([(x, y), (x + np.cos(q) * 8, y + np.sin(q) * 8)], 2.6), "#4c9a3a", clip=cl) for q in np.arange(5) * 1.256 + rng.random()]
                        elif typ == "apple": c.f(E(x, y - 2, 5, 3.6), mulc(cc, .5), clip=cl); c.f(L([(x, y - 2), (x + 4, y - 10)], 2.2), "#5a3a1c", clip=cl); [c.f(L([(x + np.cos(q) * 8, y + np.sin(q) * 8), (x + np.cos(q) * 15, y + np.sin(q) * 15)], 1.4), "#f2a05a", .45, clip=cl) for q in np.arange(8) * .785]
                        else: c.f(E(x + 1, y + 1, 2.6, 2.2), "#5c8a2c", clip=cl)
        elif typ == "cabbage":
            for a, b in ((0, 0), (1, 0), (0, 1), (1, 1), (0, 2), (1, 2)): leafy(x0 + 56 + a * 80 + rng.uniform(-4, 4), 62 + b * 86, 47, ["#3f8a3a", "#7ab84c", "#c4e08c"])
        elif typ == "carrot":
            for b in range(15): y = 26 + b * 18 + rng.uniform(-3, 3); d = rng.uniform(-6, 6); c.f(("P", S((x0 + 62, y - 9), (x0 + 120, y - 8 + d * .3), (x0 + 176, y + d), (x0 + 120, y + 8 + d * .3), (x0 + 62, y + 9))[1] + (2, 4)), "#1a0c0a", .5, blur=2, clip=cl); c.f(S((x0 + 62, y - 9), (x0 + 120, y - 8 + d * .3), (x0 + 176, y + d), (x0 + 120, y + 8 + d * .3), (x0 + 62, y + 9)), ["#ffac52", "#ee7422", "#b04a10"], clip=cl); [c.f(L([(x0 + q, y - 6), (x0 + q + 2, y + 1)], 1.4), "#b8541a", .7, clip=cl) for q in (80, 98, 116, 134)]; [c.f(CL([(x0 + 64, y), (x0 + 40, y - 6 + k * 4), (x0 + 14, y - 12 + k * 8)], 3.4), ["#3c8a34", "#6cb84a", "#2c6a2c"][k % 3], clip=cl) for k in range(4)]
        else:
            for a in range(2):
                for b in range(3):
                    gx, gy = x0 + 56 + a * 82, 60 + b * 88; col = "#6a3a8c" if (a + b) % 2 == 0 else "#9ac04a"
                    for _ in range(58): x = gx + rng.normal(0, 18); y = gy + rng.normal(0, 21); x = float(np.clip(x, x0 + 21, x0 + w - 21)); y = float(np.clip(y, 27, 273)); c.f(E(x + 1.5, y + 2.5, 8.6, 8.6), "#140a1a", .5, clip=cl); ball(c, x, y, 8.4, 8.4, mulc(col, rng.uniform(.8, 1.1)), .6)
                    c.f(L([(gx, gy - 30), (gx + 8, gy - 44)], 4), "#7a5a34", clip=cl)
        c.f(R(x0 + 11, 17, w - 22, 14), (.35, .3, .35), .7, "m", 5); c.f(R(x0, 6, w, 2), "#f2cc98"); c.f(R(x0, 292, w, 3), "#4a2c18"); c.f(R(x0, 6, 2, 288), "#e8bc84"); c.f(R(x0 + 40, 256, 112, 34, 3), "#fffaf0"); c.f(R(x0 + 40, 256, 112, 34, 3), "#fff3d0"); c.text({"tomato": "トマト", "cabbage": "キャベツ", "carrot": "にんじん", "apple": "りんご", "orange": "みかん", "grape": "ぶどう"}[typ], x0 + 84, 273, 19, "#2c2420", w=64); c.text("¥%d" % [198, 158, 120][i], x0 + 134, 273, 18, "#d2261e", w=30)
    if kind == "flower":
        c.f(R(0, 0, 600, 300), ["#54585e", "#3c4046"]); P_ = [("#f2a0b8", "#e0587e"), ("#fff2b8", "#f4c02c"), ("#ffffff", "#d8dcea"), ("#f2664a", "#c22a26"), ("#b490e0", "#6a48ac"), ("#ffc27a", "#ee7c2c"), ("#8cb4ec", "#4668c0"), ("#ffd2e2", "#f288ac")]
        for k in range(8):
            x, y = 76 + (k % 4) * 150, 78 + (k // 4) * 146; c.f(E(x + 6, y + 10, 70, 68), "#14161a", .55, blur=7); c.f(E(x, y + 3, 62, 60), ["#b8bec8", "#6c7480"]); c.f(E(x, y + 1, 55, 53), "#20242a")
            for _ in range(22): a = rng.uniform(0, 6.28); r = rng.uniform(26, 70); q = S((x + np.cos(a) * 14, y + np.sin(a) * 14), (x + np.cos(a - .2) * r * .7, y + np.sin(a - .2) * r * .7), (x + np.cos(a) * r, y + np.sin(a) * r), (x + np.cos(a + .2) * r * .7, y + np.sin(a + .2) * r * .7)); g = ["#2c6a34", "#4c9440", "#7ab84e"][int(rng.integers(3))]; c.f(q, [mixc(g, "#ffffff", .15), g])
            a1, a2 = P_[k]; pts = [(x + np.cos(q * 2.4) * 11.5 * np.sqrt(q), y + np.sin(q * 2.4) * 11 * np.sqrt(q)) for q in range(21, -1, -1)]
            for fx, fy in pts:
                fx += rng.uniform(-2, 2); fy += rng.uniform(-2, 2); s = rng.uniform(9, 12); c.f(E(fx + 2, fy + 3.4, s, s), mulc(a2, .35), .5, blur=1.6); o = rng.random() * 6
                for p in range(6): t = o + p * 1.047; c.f(E(fx + np.cos(t) * s * .55, fy + np.sin(t) * s * .55, s * .52, s * .52), mixc(a1, a2, .25 + .5 * (np.sin(t) * .5 + .5)))
                c.f(E(fx, fy, s * .42, s * .42), a2); c.f(E(fx - 1, fy - 1.4, s * .2, s * .18), "#fff6d0")
    c.glow(140, -20, 420, 280, "#fff4d8", .20); return c


# ================================================================ 热食柜、冰柜
def fried(px, k, rng):
    c = Cv(100, 80, px)
    if k == 0: q = S((6, 48), (14, 24), (36, 10), (62, 8), (88, 22), (95, 46), (82, 66), (50, 72), (18, 66)); c.f(q, ["#e6a04a", "#b8662a", "#7a3c18"]); [c.f(E(rng.uniform(16, 84), rng.uniform(18, 60), rng.uniform(2, 6), rng.uniform(2, 4)), ["#f4c27a", "#8a4a1e", "#d88c3c"][int(rng.integers(3))], .75, blur=.6, clip=q) for _ in range(40)]
    elif k == 1: q = E(50, 44, 45, 30); c.f(q, ["#f0b860", "#c47c30", "#8a4c1c"]); [c.f(E(rng.uniform(10, 90), rng.uniform(16, 70), 1.8, 1.4), ["#ffe2a0", "#7a4218"][int(rng.integers(2))], .7, clip=q) for _ in range(80)]
    elif k == 2: q = S((6, 56), (12, 30), (34, 14), (50, 9), (66, 14), (88, 30), (94, 56), (76, 70), (24, 70)); c.f(q, ["#ffffff", "#f6efe2", "#d0c2b4"]); [c.f(CL([(50, 14), (50 + d * 14, 22), (50 + d * 24, 40)], 2), "#b8a694", .7, clip=q) for d in (-1.2, -.6, 0, .6, 1.2)]; c.f(E(50, 15, 5, 3), "#a89480")
    else: c.f(L([(50, 78), (50, 4)], 4), "#d8b074"); [(c.f(R(30, 8 + j * 19, 40, 17, 8), ["#d88a3c", "#9a4c1c"]), c.f(R(36, 10 + j * 19, 18, 4, 2), "#ffd48a", .8)) for j in range(3)]
    return c
def a_hotcase(rng, px=212):
    c = Cv(400, 400, px, "#2c2624"); c.f(R(0, 0, 400, 62), ["#f0503c", "#c82a22"]); c.text("あつあつ", 130, 32, 42, "#ffffff", st=("#7a1410", 5), slant=.08); c.f(R(236, 12, 150, 38, 19), "#ffe04a"); c.text("揚げたて", 311, 31, 25, "#b82018"); c.f(R(0, 60, 400, 4), "#ffffff", .8)
    g = R(14, 70, 372, 290); c.f(g, ["#fff0cc", "#f8cf8c", "#e0a45c"])
    for j, (y, k, n, t, pr) in enumerate(((164, 0, 6, "からあげ", 198), (262, 1, 6, "コロッケ", 120), (352, 2, 5, "肉まん", 150))):
        c.f(R(14, y - 94 if j else 70, 372, 20), (.62, .50, .42), .6, "m", 7, clip=g); c.f(P((24, y - 20), (376, y - 20), (388, y), (12, y)), ["#b08a64", "#e8cfa8"]); s = [fried(60, k, rng) for _ in range(3)]; dx = 366 / n; w = dx * 1.04
        for r in range(2):
            for m in range(n): x = 14 + m * dx + (0 if r else 8) + rng.uniform(-2, 2); yy = y - 18 + r * 14 - w * .72; c.f(E(x + w / 2, yy + w * .68, w * .46, 6), "#5a2c10", .5, blur=3); c.blit(s[m % 3], x, yy, w=w, tint=.80 if r == 0 else 1.03)
        c.f(R(14, y, 372, 4), "#ffffff"); c.f(R(14, y + 4, 372, 10), ["#e4e0da", "#a89c90"]); [tag(c, 34 + q * 190, y - 6, 92, 22, pr + q * 30) for q in range(2)]
    c.f(R(14, 70, 372, 7), "#fffbe8"); c.glow(200, 76, 260, 150, "#ffe2a0", .55); c.glow(200, 270, 260, 120, "#ffc470", .22); [c.f(R(x, 62, 12, 304), ("h", [(0, "#d8dce2"), (.4, "#8a909a"), (1, "#4a4e58")])) for x in (2, 386)]; c.f(R(0, 362, 400, 38), ["#d0d4da", "#80868f"]); c.f(R(0, 362, 400, 3), "#ffffff"); c.f(R(24, 374, 60, 16, 3), "#20242c"); c.text("65℃", 54, 382, 13, "#ff8a3c"); [c.f(E(330 + q * 24, 382, 8, 8), ("r", [(0, "#5a606c"), (1, "#22262e")])) for q in range(2)]; return c


def a_icebox(rng, px=312):
    c = Cv(800, 400, px, ["#c8d2dc", "#e4eaf0"]); q = P((56, 28), (744, 28), (792, 196), (8, 196)); c.f(q, "#8fa6b8"); cl = P((70, 40), (730, 40), (770, 186), (30, 186)); c.f(cl, ["#b8d2e2", "#eaf6fc"])
    N = [("#e8485a", "いちご"), ("#4a9ae0", "ソーダ"), ("#7a4a2c", "チョコ"), ("#f4c83a", "バニラ"), ("#58b46a", "抹茶"), ("#f08ab0", "もも"), ("#8a5cc4", "ぶどう"), ("#f2903a", "みかん")]
    for r in range(4):
        for m in range(8):
            t = r / 3; y = 42 + r * 34; w = 78 + 11 * t; x = 400 + (m - 4) * (83 + 9.5 * t) + 2; k = N[(m + (r // 2) * 3) % 8]; s = Cv(90, 46, 40); s.f(R(0, 0, 90, 46, 5), [mixc(k[0], "#ffffff", .25), k[0]]); s.f(S((50, 50), (60, 10), (96, -4), (96, 50)), "#fff8ec"); s.f(R(66, 12, 14, 22, 6), mixc(k[0], "#ffffff", .3)); s.f(R(71, 34, 4, 9), "#d8a860"); s.text(k[1], 31, 22, 19, "#ffffff", w=50, st=(mulc(k[0], .45), 2), ro=-.1); s.f(R(0, 0, 90, 4), "#ffffff", .55); s.f(R(0, 40, 90, 6), (.6, .6, .7), 1, "m"); c.f(R(x + 3, y + 5, w, 38, 4), "#2c4660", .45, blur=3, clip=cl); c.blit(s, x, y, w=w, h=40, tint=.80 + .20 * t)
    c.f(R(60, 38, 700, 18), (.5, .6, .74), .7, "m", 8, clip=cl); c.glow(400, 40, 460, 130, "#e8f8ff", .35)
    for a, b in (((70, 40), (30, 186)), ((730, 40), (770, 186)), ((400, 40), (400, 186))): c.f(L([a, b], 9), "#f4f8fb"); c.f(L([(a[0] + 4, a[1]), (b[0] + 4, b[1])], 2.4), "#7c90a2")
    c.f(L([(66, 38), (734, 38)], 8), "#dfe7ee"); c.f(P((30, 182), (770, 182), (794, 204), (6, 204)), ["#ffffff", "#c8d4de"]); c.f(R(380, 168, 40, 9, 3), "#3a4a5a")
    f = R(8, 204, 784, 168, 6); c.f(f, ["#3a9ae0", "#2474c4", "#1c5cab"]); c.f(S((-20, 300), (160, 262), (360, 320), (560, 270), (830, 316), (830, 400), (-20, 400)), "#1a55a0", clip=f); [c.f(E(rng.uniform(20, 780), rng.uniform(214, 366), r, r), "#ffffff", .85, clip=f) for r in rng.uniform(2, 6, 46)]
    for x, y, s in ((96, 280, 34), (700, 270, 38)): [(c.f(L([(x - np.cos(a) * s, y - np.sin(a) * s), (x + np.cos(a) * s, y + np.sin(a) * s)], 5), "#ffffff"), [c.f(L([(x + np.cos(a) * s * .6 * d, y + np.sin(a) * s * .6 * d), (x + d * np.cos(a + o) * s * .86, y + d * np.sin(a + o) * s * .86)], 4), "#ffffff") for d in (1, -1) for o in (.32, -.32)]) for a in (0, 1.047, 2.094)]
    c.text("アイス", 400, 282, 104, "#ffffff", st=("#123c78", 12), slant=.12, ro=-.03, sh=(5, 7, "#0e2c5a")); c.f(R(8, 204, 784, 5), "#ffffff", .7); c.f(R(8, 364, 784, 8), "#12407c", .8); c.f(R(20, 372, 760, 28), ["#4a5462", "#232a34"]); [c.f(R(60 + m * 24, 380, 14, 10, 2), "#11151c") for m in range(28)]; return c


# ================================================================ 小光线追踪器：房间 = 一个朝 z=0 开口的盒子，相机在开口外 cam 米，往里看；单位米，x 居中、y 向上、z 往里
lin = lambda c: np.maximum(c3(c), 0) ** 2.2
_nt = {}
def ntex(k=0):
    if k not in _nt:
        r = np.random.default_rng(77 + k); n = sum(cv2.resize(np.pad(r.random((q, q)).astype(F), ((0, 1), (0, 1)), "wrap"), (513, 513))[:512, :512] * a for q, a in ((8, .4), (32, .35), (128, .25))); _nt[k] = (n - n.mean()) / n.std()
    return _nt[k]
def nz(a, b, sa, sb, k=0): t = ntex(k); return t[(b * 512 / sb).astype(np.int32) & 511, (a * 512 / sa).astype(np.int32) & 511]


def surf(kind, col, a, b, o):
    """材质：a 横、b 竖（地面 b = 往里），返回线性固有色"""
    c = np.broadcast_to(lin(col), (len(a), 3)).copy(); v = 1 + .035 * nz(a, b, 1.7, 1.7)
    if kind == "wood":      # 木板：pl 板宽，dir=0 竖纹、1 横纹
        pl = o.get("pl", .14); p, q = (b, a) if o.get("dir", 1) else (a, b); i = np.floor(p / pl); f = p / pl - i; ph = i * .37; v = 1 + .13 * nz(p + ph, q + ph * 3, .35, 5.) + .07 * nz(p + ph, q, .09, 3., 1); v *= .88 + .26 * ((i * .6180339) % 1); g = o.get("gap", .05); v *= np.where(f < g, .40, np.where(f < g * 2.2, 1.18, 1))
    elif kind == "tile":
        s = o.get("s", .15); sx = o.get("sx", s); j = np.floor(b / s); aa = a + (j % 2) * sx * .5 * o.get("off", 0); i = np.floor(aa / sx); fx, fy = aa / sx - i, b / s - j; g = o.get("gap", .08); v *= .92 + .16 * ((np.sin(i * 12.9 + j * 78.2) * 43758.5) % 1); gg = (fx < g * s / sx) | (fy < g); v *= np.where(gg, 1, np.where((fy > 1 - g) | (fx < g * 2 * s / sx), 1.12, 1)); c = np.where(gg[:, None], lin(o.get("grout", "#8a8880")), c)
    elif kind == "checker": s = o.get("s", .4); k = (np.floor(a / s) + np.floor(b / s)) % 2; c = np.where(k[:, None] > .5, lin(o["col2"]), c)
    elif kind == "slat": s = o.get("s", .06); f = (a / s) % 1; v = np.where(f < .34, .22, np.where(f < .46, 1.25, 1)) * (1 + .08 * nz(a, b, .3, 4.))
    elif kind == "stripe": s = o.get("s", .1); f = (a / s) % 1; c = np.where((f < .5)[:, None], lin(o["col2"]), c)
    return np.maximum(c * v[:, None], 0).astype(F)


class Room:
    def __init__(s, px, ph, w=4.8, d=2.4, cam=8., ey=1.4, ex=0., rw=None, rh=None, y0=0., wall=("#d8c8b0", "flat", {}), side=None, floor=("#8a5a3a", "wood", {}), ceil=("#e0d8cc", "flat", {}), day=(.60, .66, .78), dayk=.55):
        s.px, s.ph = px, ph; s.w, s.h, s.d = w, w * ph / px, d; s.cam = cam; s.ex, s.ey = ex, ey; s.rw, s.rh, s.y0 = rw or w, rh or s.h, y0; s.mats = []; s.box_, s.cyl_, s.sph_, s.q_ = [], [], [], []; s.L = []; s.post = []; s.day = lin(day) * dayk * 3; side = side or wall
        s.sh = [s.mat(*q) for q in (floor, ceil, side, side, wall)]      # 地 顶 左 右 后
    def mat(s, col, kind="flat", o=None, e=0., sh=1): s.mats.append(dict(col=col, kind=kind, o=o or {}, e=e, sh=sh)); return len(s.mats) - 1
    def box(s, x0, x1, y0, y1, z0, z1, col, kind="flat", e=0., sh=1, **o): s.box_.append(((x0, y0, z0), (x1, y1, z1), s.mat(col, kind, o, e, sh))); return s
    def cyl(s, x, z, r, y0, y1, col, e=0., sh=1): s.cyl_.append((x, z, r, y0, y1, s.mat(col, "flat", {}, e, sh))); return s
    def sph(s, x, y, z, r, col, e=0., sh=1, sy=1.): s.sph_.append((x, y, z, r, s.mat(col, "flat", {}, e, sh), sy)); return s
    def pic(s, c, x, y, z, w=None, h=None, e=0., tint=1.):
        """正面朝外的贴图片：左下角 x,y，深 z"""
        w = h * c.W / c.H if w is None else w; h = w * c.H / c.W if h is None else h; s.q_.append((np.array([x, y + h, z], float), np.array([w, 0, 0.]), np.array([0, -h, 0.]), (0, 0, -1), c, e, tint)); return s
    def side(s, c, left, z0, z1, y0, y1, e=0., off=.01): x = -s.rw / 2 + off if left else s.rw / 2 - off; s.q_.append((np.array([x, y1, z0 if left else z1], float), np.array([0, 0, (z1 - z0) * (1 if left else -1)]), np.array([0, y0 - y1, 0.]), (1 if left else -1, 0, 0), c, e, 1.)); return s
    def flat(s, c, x, y, z0, z1, w, e=0.): s.q_.append((np.array([x, y, z1], float), np.array([w, 0, 0.]), np.array([0, 0, z0 - z1]), (0, 1, 0), c, e, 1.)); return s
    def light(s, x, y, z, col, p, size=(.06, .06, .06)): s.L.append((np.array([x, y, z], F), lin(col) * p, np.array(size, F))); return s
    def pend(s, x, y, z, col="#2c2a2c", p=1.1, style="cone", lc="#ffd9a0", r=.15):
        """吊灯：线 + 罩 + 亮芯"""
        s.box(x - .008, x + .008, y + .1, s.rh, z - .008, z + .008, "#1c1a1c", sh=0)
        if style == "cone":
            k = Cv(100, 70, 60); k.f(P((40, 4), (60, 4), (64, 18), (96, 56), (4, 56), (36, 18)), ("h", [(0, mulc(col, .7)), (.3, mixc(col, "#ffffff", .3)), (1, mulc(col, .5))])); k.f(E(50, 56, 46, 8), "#fff3cf"); k.f(E(50, 59, 18, 9), "#ffffff"); s.pic(k, x - r, y - .06, z - .01, w=2 * r); s.L.append((np.array([x, y - .06, z], F), lin(lc) * p, np.array((.08, .02, .08), F))); s.post.append((x, y - .03, z, r * 1.0))
        else: s.sph(x, y, z, r * .8, "#fff0cc", 2.2, 0); s.light(x, y, z, lc, p, (.1, .1, .1)); s.post.append((x, y, z, r * 1.3))
        return s
    def lantern(s, x, y, z, r=.15, col="#e2442e", p=.25, t="酒"):
        k = Cv(100, 130, 70); q = S((50, 8), (84, 18), (97, 62), (84, 108), (50, 120), (16, 108), (3, 62), (16, 18)); k.f(q, ("r", [(0, mixc(col, "#ffd080", .62)), (.5, mixc(col, "#ff9a50", .3)), (1, mulc(col, .62))])); [k.f(CL([(0, yy), (50, yy + 4), (100, yy)], 1.6), mulc(col, .5), .6, clip=q) for yy in range(18, 116, 9)]; k.text(t, 50, 63, 50, "#2a1212"); k.f(R(26, 2, 48, 11, 2), "#221a1c"); k.f(R(26, 116, 48, 11, 2), "#221a1c"); s.pic(k, x - r, y - r * 1.3, z, w=2 * r, e=.75); s.light(x, y, z - r * .5, "#ff8a50", p, (.1, .1, .05)); s.post.append((x, y, z, r * .9)); return s

    # ---- 求交
    def pack(s):
        B = [b for b in s.box_ if s.mats[b[2]]["sh"]]; s.bmn = np.array([b[0] for b in B] or [(9, 9, 99)], F); s.bmx = np.array([b[1] for b in B] or [(9, 9, 99)], F); s.bm = np.array([b[2] for b in B] or [0]); C_ = [c for c in s.cyl_ if s.mats[c[5]]["sh"]]; s.cc = np.array([c[:5] for c in C_], F).reshape(-1, 5); s.cm = np.array([c[5] for c in C_], int); Q = [q for q in s.sph_ if s.mats[q[4]]["sh"]]; s.sc = np.array([q[:4] for q in Q], F).reshape(-1, 4); s.sm = np.array([q[4] for q in Q], int); s.alb = np.array([lin(m["col"]) for m in s.mats], F)
    def hit(s, o, d, tmax=None):
        """tmax 给了 = 只问挡没挡（返回 bool）；否则返回 t, 法线, 材质号（−1 = 从门口射出去了）"""
        eps = 1e-3; iv = 1 / np.where(np.abs(d) < 1e-6, 1e-6, d); tn = None
        for a in range(3):
            t1 = (s.bmn[None, :, a] - o[:, a:a + 1]) * iv[:, a:a + 1]; t2 = (s.bmx[None, :, a] - o[:, a:a + 1]) * iv[:, a:a + 1]; lo = np.minimum(t1, t2); hi = np.maximum(t1, t2)
            if tn is None: tn, tf = lo, hi; ax = np.zeros(lo.shape, np.int8) if tmax is None else None
            else:
                if tmax is None: ax = np.where(lo > tn, a, ax)
                tn = np.maximum(tn, lo); tf = np.minimum(tf, hi)
        ok = (tn < tf) & (tn > eps); T = []
        if len(s.cc):
            ox = o[:, 0:1] - s.cc[None, :, 0]; oz = o[:, 2:3] - s.cc[None, :, 1]; A = (d[:, 0:1] ** 2 + d[:, 2:3] ** 2) + 1e-9; Bq = ox * d[:, 0:1] + oz * d[:, 2:3]; Cq = ox ** 2 + oz ** 2 - s.cc[None, :, 2] ** 2; D = Bq ** 2 - A * Cq; sq = np.sqrt(np.maximum(D, 0)); t = (-Bq - sq) / A; te = (-Bq + sq) / A; y1 = (s.cc[None, :, 3] - o[:, 1:2]) * iv[:, 1:2]; y2 = (s.cc[None, :, 4] - o[:, 1:2]) * iv[:, 1:2]; yl = np.minimum(y1, y2); yh = np.maximum(y1, y2); t0 = np.maximum(t, yl); okc = (D > 0) & (t0 < np.minimum(te, yh)) & (t0 > eps); T.append((np.where(okc, t0, 1e9), yl > t))
        if len(s.sc): oc = o[:, None] - s.sc[None, :, :3]; b = (oc * d[:, None]).sum(-1); D = b * b - ((oc ** 2).sum(-1) - s.sc[None, :, 3] ** 2); t = -b - np.sqrt(np.maximum(D, 0)); T.append((np.where((D > 0) & (t > eps), t, 1e9), None))
        if tmax is not None:
            r = (ok & (tn < tmax[:, None])).any(1)
            for t, _ in T: r |= (t < tmax[:, None]).any(1)
            return r
        n = len(o); ar = np.arange(n); tt = np.where(ok, tn, 1e9); i = tt.argmin(1); t = tt[ar, i]; a = ax[ar, i]; N = np.zeros((n, 3), F); N[ar, a] = -np.sign(d[ar, a]); m = s.bm[i].copy()
        if len(s.cc):
            tc, cap = T[0]; j = tc.argmin(1); q = tc[ar, j]; k = q < t; p = o + d * q[:, None]; nn = np.stack([(p[:, 0] - s.cc[j, 0]) / s.cc[j, 2], 0 * q, (p[:, 2] - s.cc[j, 1]) / s.cc[j, 2]], 1); cp = cap[ar, j]; nn[cp] = 0; nn[cp, 1] = -np.sign(d[cp, 1]); t = np.where(k, q, t); N = np.where(k[:, None], nn, N); m = np.where(k, s.cm[j], m)
        if len(s.sc): ts = T[-1][0]; j = ts.argmin(1); q = ts[ar, j]; k = q < t; p = o + d * q[:, None]; t = np.where(k, q, t); N = np.where(k[:, None], (p - s.sc[j, :3]) / s.sc[j, 3:4], N); m = np.where(k, s.sm[j], m)
        pl = [((0 - o[:, 1]) * iv[:, 1], (0, 1, 0), s.sh[0]), ((s.rh - o[:, 1]) * iv[:, 1], (0, -1, 0), s.sh[1]), ((-s.rw / 2 - o[:, 0]) * iv[:, 0], (1, 0, 0), s.sh[2]), ((s.rw / 2 - o[:, 0]) * iv[:, 0], (-1, 0, 0), s.sh[3]), ((s.d - o[:, 2]) * iv[:, 2], (0, 0, -1), s.sh[4]), ((0 - o[:, 2]) * iv[:, 2], (0, 0, 1), -1)]
        for q, nn, mm in pl: k = (q > eps) & (q < t); t = np.where(k, q, t); N = np.where(k[:, None], np.array(nn, F), N); m = np.where(k, mm, m)
        if s.rw > s.w + .01 or s.rh > s.h + .01: p = o + d * t[:, None]; m = np.where((m < 0) & ((np.abs(p[:, 0]) > s.w / 2) | (p[:, 1] < s.y0) | (p[:, 1] > s.y0 + s.h)), s.sh[2], m)      # 窗洞以外是墙
        return t, N.astype(F), m

    # ---- 主视线：逐件投影到屏幕小框里比深度
    def view(s, res):
        w, h = int(s.px * res), int(s.ph * res); xs = ((np.arange(w) + .5) / w - .5) * s.w; ys = s.y0 + s.h - (np.arange(h) + .5) / h * s.h; X, Y = np.meshgrid(xs.astype(F), ys.astype(F)); D = np.stack([X - s.ex, Y - s.ey, np.full_like(X, s.cam)], -1); O = np.stack([X, Y, np.zeros_like(X)], -1); D /= np.linalg.norm(D, axis=-1, keepdims=True); Z = np.full((h, w), 1e9, F); N = np.zeros((h, w, 3), F); A = np.zeros((h, w, 3), F); Em = np.zeros((h, w, 3), F); iv = 1 / np.where(np.abs(D) < 1e-6, 1e-6, D)
        def scr(P_): P_ = np.asarray(P_, float); f = s.cam / (np.maximum(P_[:, 2], -s.cam * .9) + s.cam); sx = s.ex + (P_[:, 0] - s.ex) * f; sy = s.ey + (P_[:, 1] - s.ey) * f; u = (sx / s.w + .5) * w; v = (s.y0 + s.h - sy) / s.h * h; return max(0, int(u.min()) - 1), min(w, int(u.max()) + 2), max(0, int(v.min()) - 1), min(h, int(v.max()) + 2)
        def put(sl, k, t, n, c, e): Z[sl] = np.where(k, t, Z[sl]); N[sl] = np.where(k[..., None], n, N[sl]); A[sl][k] = c; Em[sl][k] = e
        for j, (t, n, a, b) in enumerate((((0 - O[..., 1]) * iv[..., 1], (0, 1, 0), 0, 2), ((s.rh - O[..., 1]) * iv[..., 1], (0, -1, 0), 0, 2), ((-s.rw / 2 - O[..., 0]) * iv[..., 0], (1, 0, 0), 2, 1), ((s.rw / 2 - O[..., 0]) * iv[..., 0], (-1, 0, 0), 2, 1), ((s.d) * iv[..., 2], (0, 0, -1), 0, 1))):
            k = (t > 1e-4) & (t < Z); p = O + D * t[..., None]; m = s.mats[s.sh[j]]; c = surf(m["kind"], m["col"], p[..., a][k] + 10, p[..., b][k] + 10, m["o"]); put(np.s_[:, :], k, t, np.array(n, F), c, c * m["e"])
        eg = .011
        for mn, mx, mi in s.box_:
            cs = np.array([[(mn, mx)[i >> a & 1][a] for a in range(3)] for i in range(8)]); x0, x1, y0, y1 = scr(cs)
            if x1 <= x0 or y1 <= y0: continue
            sl = np.s_[y0:y1, x0:x1]; o, v = O[sl], iv[sl]; t1 = (np.array(mn, F) - o) * v; t2 = (np.array(mx, F) - o) * v; lo = np.minimum(t1, t2); tn = lo.max(-1); tf = np.maximum(t1, t2).min(-1); k = (tn < tf) & (tn > 1e-4) & (tn < Z[sl])
            if not k.any(): continue
            a = lo.argmax(-1); p = (o + D[sl] * tn[..., None])[k]; ak = a[k]; m = s.mats[mi]; n = np.zeros((*k.shape, 3), F); np.put_along_axis(n, a[..., None], -np.sign(np.take_along_axis(D[sl], a[..., None], -1)), -1); U = np.where(ak == 0, p[:, 2], p[:, 0]); V = np.where(ak == 1, p[:, 2], p[:, 1]); c = surf(m["kind"], m["col"], U + 10, V + 10, m["o"])
            if m["e"] == 0:      # 亮倒角 / 暗底边
                u0 = np.where(ak == 0, mn[2], mn[0]); u1 = np.where(ak == 0, mx[2], mx[0]); v0 = np.where(ak == 1, mn[2], mn[1]); v1 = np.where(ak == 1, mx[2], mx[1]); big = np.minimum(u1 - u0, v1 - v0) > .05; top = (np.where(ak == 1, V - v0, v1 - V) < eg) | (U - u0 < eg * .8); bot = (np.where(ak == 1, v1 - V, V - v0) < eg) | (u1 - U < eg * .8); c = c * np.where(big & top, 1.55, np.where(big & bot, .6, 1))[:, None] + np.where(big & top, .018, 0)[:, None]
            put(sl, k, tn, n, c, c * m["e"])
        for x, z, r, ya, yb, mi in s.cyl_:
            x0, x1, y0, y1 = scr([(x + i * r, y, z + j * r) for i in (-1, 1) for j in (-1, 1) for y in (ya, yb)])
            if x1 <= x0 or y1 <= y0: continue
            sl = np.s_[y0:y1, x0:x1]; o, d = O[sl], D[sl]; ox, oz = o[..., 0] - x, o[..., 2] - z; a_ = d[..., 0] ** 2 + d[..., 2] ** 2; b_ = ox * d[..., 0] + oz * d[..., 2]; q_ = b_ * b_ - a_ * (ox ** 2 + oz ** 2 - r * r); sq = np.sqrt(np.maximum(q_, 0)); t = (-b_ - sq) / a_; te = (-b_ + sq) / a_; l1, l2 = (ya - o[..., 1]) * iv[sl][..., 1], (yb - o[..., 1]) * iv[sl][..., 1]; yl, yh = np.minimum(l1, l2), np.maximum(l1, l2); t0 = np.maximum(t, yl); k = (q_ > 0) & (t0 < np.minimum(te, yh)) & (t0 > 0) & (t0 < Z[sl])
            if not k.any(): continue
            p = o + d * t0[..., None]; n = np.stack([(p[..., 0] - x) / r, 0 * t0, (p[..., 2] - z) / r], -1); cp = yl > t; n[cp] = (0, 1 if yb < s.ey else -1, 0); m = s.mats[mi]; c = surf(m["kind"], m["col"], p[..., 0][k] + 10, p[..., 1][k] + 10, m["o"]); rim = (np.abs(p[..., 1][k] - yb) < .008) & (m["e"] == 0); c = c * np.where(rim, 1.5, 1)[:, None]; put(sl, k, t0, n, c, c * m["e"])
        for x, y, z, r, mi, sy in s.sph_:
            x0, x1, y0, y1 = scr([(x + i * r, y + j * r, z + q * r) for i in (-1, 1) for j in (-1, 1) for q in (-1, 1)])
            if x1 <= x0 or y1 <= y0: continue
            sl = np.s_[y0:y1, x0:x1]; oc = O[sl] - np.array([x, y, z], F); b_ = (oc * D[sl]).sum(-1); q_ = b_ * b_ - ((oc ** 2).sum(-1) - r * r); t = -b_ - np.sqrt(np.maximum(q_, 0)); k = (q_ > 0) & (t > 0) & (t < Z[sl])
            if k.any(): p = O[sl] + D[sl] * t[..., None]; n = (p - np.array([x, y, z], F)) / r; m = s.mats[mi]; c = surf(m["kind"], m["col"], p[..., 0][k] + 10, p[..., 1][k] + 10, m["o"]); put(sl, k, t, n, c, c * m["e"])
        for o_, u, v, n, cv_, e, tint in s.q_:
            x0, x1, y0, y1 = scr([o_, o_ + u, o_ + v, o_ + u + v])
            if x1 <= x0 or y1 <= y0: continue
            sl = np.s_[y0:y1, x0:x1]; n = np.array(n, F); den = D[sl] @ n; t = ((o_ - O[sl]) @ n) / np.where(np.abs(den) < 1e-6, 1e-6, den); p = O[sl] + D[sl] * t[..., None] - o_; uu = p @ u / (u @ u); vv = p @ v / (v @ v); mu = (uu * cv_.w - .5).astype(F); mv = (vv * cv_.h - .5).astype(F); pw = max(1, (x1 - x0));
            rgb, al = cv_.rgb, cv_.a; sc = cv_.w / pw if n[0] == 0 else cv_.h / max(1, y1 - y0)
            if sc > 1.6: q = 1 / sc; pm = cv2.resize(np.dstack([rgb * al[..., None], al]), None, fx=q, fy=q, interpolation=cv2.INTER_AREA); al = pm[..., 3]; rgb = pm[..., :3] / np.maximum(al, 1e-3)[..., None]; mu = (uu * al.shape[1] - .5).astype(F); mv = (vv * al.shape[0] - .5).astype(F)
            aa = cv2.remap(al, mu, mv, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE); k = (uu >= 0) & (uu <= 1) & (vv >= 0) & (vv <= 1) & (aa > .5) & (t > 1e-4) & (t < Z[sl] + .002)
            if k.any(): c = np.clip(cv2.remap(rgb, mu, mv, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)[k] * tint, 0, 1) ** 2.2; put(sl, k, t, n, c, c * e)
        return Z, N, A, Em, O + D * np.minimum(Z, 50)[..., None]

    def direct(s, p, n, i, rng):
        pos, I, sz = s.L[i]; q = pos + (rng.random((len(p), 3)).astype(F) * 2 - 1) * sz; l = q - p; d2 = (l ** 2).sum(1) + .03; r = np.sqrt(d2); l /= r[:, None]; c = np.maximum((l * n).sum(1), 0); k = c > 0; vis = np.zeros(len(p), bool)
        if k.any(): vis[k] = ~s.hit(p[k] + n[k] * .004, l[k], r[k] - .03)
        return I[None] * (c * vis / d2)[:, None]

    def render(s, spp=48, key=.30, bloom=.5, warm=(1.03, 1.0, .95), contrast=.12, sat=1.10, seed=0, gi=1., tm=.55):
        rng = np.random.default_rng(seed); s.pack(); Z, N, A, Em, Pp = s.view(1); h, w = Z.shape; p = (Pp).reshape(-1, 3).astype(F); n = N.reshape(-1, 3); E_ = np.zeros_like(p); CH = 6000; nl = max(1, len(s.L)); spp = int(np.ceil(spp / nl) * nl)
        n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
        for c0 in range(0, len(p), CH):
            P_, N_ = p[c0:c0 + CH], n[c0:c0 + CH]; m = len(P_); t = np.where(np.abs(N_[:, 1:2]) < .9, np.array([[0, 1, 0]], F), np.array([[1, 0, 0]], F)); tx = np.cross(t, N_); tx /= np.linalg.norm(tx, axis=1, keepdims=True); ty = np.cross(N_, tx); e = np.zeros((m, 3), F); off = rng.random((m, 2)).astype(F)
            for q in range(spp):
                if s.L: e += s.direct(P_, N_, q % nl, rng) * nl
                u = (off + np.array([(q + .5) / spp, (q * .61803399) % 1], F)) % 1; r = np.sqrt(u[:, 0]); f = u[:, 1] * 6.2832; dd = tx * (r * np.cos(f))[:, None] + ty * (r * np.sin(f))[:, None] + N_ * np.sqrt(1 - u[:, 0])[:, None]; tt, nn, mm = s.hit(P_ + N_ * .004, dd.astype(F)); g = np.where((mm < 0)[:, None], s.day[None] * (.65 + .35 * np.clip(dd[:, 1:2], -1, 1)), 0); k = mm >= 0
                if k.any() and s.L: hp = P_[k] + dd[k] * tt[k][:, None]; g[k] = s.alb[mm[k]] * (np.minimum(s.direct(hp, nn[k], (q * 7 + 3) % nl, rng) * nl, 2.2) + .10 * s.day) * gi
                e += g
            E_[c0:c0 + m] = e / spp
        E_ = E_.reshape(h, w, 3); n = n.reshape(h, w, 3); Pc = p.reshape(h, w, 3)
        for st in (1, 2, 4):      # 去噪：只和同一个面上的邻居平均
            num = np.zeros_like(E_); den = np.zeros((h, w, 1), F); le = np.log(E_.mean(-1) + .02)
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1): sh = lambda a: np.roll(a, (dy * st, dx * st), (0, 1)); q = sh(Pc); wt = np.exp(-np.abs(((q - Pc) * n).sum(-1)) / .012 - np.abs(sh(le) - le) / (.5 / st ** .5)) * np.clip((sh(n) * n).sum(-1), 0, 1) ** 12 * (1, .6, .36)[abs(dx) + abs(dy)]; num += sh(E_) * wt[..., None]; den += wt[..., None]
            E_ = num / np.maximum(den, 1e-6)
        Z2, N2, A2, Em2, P2 = s.view(SS); H2, W2 = Z2.shape; gx = np.clip((np.arange(W2) + .5) / SS - .5, 0, w - 1.001); gy = np.clip((np.arange(H2) + .5) / SS - .5, 0, h - 1.001); ix, iy = gx.astype(int), gy.astype(int); fx, fy = (gx - ix).astype(F)[None], (gy - iy).astype(F)[:, None]; num = np.zeros((H2, W2, 3), F); den = np.zeros((H2, W2, 1), F)
        for dy in (0, 1):
            for dx in (0, 1): yy, xx = np.ix_(iy + dy, ix + dx); wt = (fx if dx else 1 - fx) * (fy if dy else 1 - fy) + .02; wt = wt * (np.exp(-np.abs(((Pc[yy, xx] - P2) * N2).sum(-1)) / .015) * np.clip((n[yy, xx] * N2).sum(-1), 0, 1) ** 6 + 1e-4); num += E_[yy, xx] * wt[..., None]; den += wt[..., None]
        C_ = A2 * num / den; sm = cv2.resize(C_, (w, h), interpolation=cv2.INTER_AREA).mean(-1); b = cv2.GaussianBlur(np.log(sm + .03), (0, 0), w / 20); C_ *= cv2.resize(np.exp(-tm * (b - b.mean())), (W2, H2))[..., None]      # 局部压光：灯下不烧白、角落不死黑
        C_ += Em2; lum = C_.mean(-1); ex = key / np.exp(np.mean(np.log(lum + .02))); C_ = C_ * ex * 1.0
        for x, y, z, r in s.post:      # 灯的柔光
            f = s.cam / (z + s.cam); u = ((s.ex + (x - s.ex) * f) / s.w + .5) * W2; v = (s.y0 + s.h - (s.ey + (y - s.ey) * f)) / s.h * H2; R_ = r * f / s.w * W2 * 4.5; yy, xx = np.ogrid[0:H2, 0:W2]; q = np.clip(1 - np.sqrt((xx - u) ** 2 + (yy - v) ** 2) / R_, 0, 1) ** 2.4; C_ += q[..., None] * lin("#ffcf8e") * .55 * bloom
        sm = cv2.resize(np.minimum(C_, 3), (w, h), interpolation=cv2.INTER_AREA); b = cv2.GaussianBlur(np.maximum(sm - .75, 0), (0, 0), 5) + cv2.GaussianBlur(np.maximum(sm - .75, 0), (0, 0), 14); C_ += cv2.resize(b, (W2, H2)) * bloom * .5
        y = 1 - np.exp(-1.25 * np.maximum(C_, 0)); y = y ** (1 / 2.2) * np.array(warm, F); g = y.mean(-1, keepdims=True); y = np.clip(g + (y - g) * sat, 0, 1); y = y * (1 - contrast) + contrast * (y * y * (3 - 2 * y)); y = y + (1 - y) * .035 * np.array([.9, .95, 1.2], F)
        out = cv2.resize(np.clip(y, 0, 1).astype(F), (w, h), interpolation=cv2.INTER_AREA); bl = cv2.GaussianBlur(out, (0, 0), 1.0); return np.clip(out + (out - bl) * .35, 0, 1)


# ================================================================ 店里的陈设（小件逻辑单位 = 厘米）
def sp_plant(kind, rng, px=60, pot="#f2efe8"):
    c = Cv(110, 110, px); n = [16, 12, 22][kind]
    for i in range(n):
        a = rng.uniform(-1.25, 1.25); l = rng.uniform(34, 62) * (1 - .22 * abs(a)); x, y = 55 + np.sin(a) * l * .8, 80 - np.cos(a) * l; g = ["#2f6b36", "#4f9440", "#7cb850", "#24522e"][int(rng.integers(4))]; c.f(CL([(55, 84), (55 + np.sin(a) * l * .4, 80 - np.cos(a) * l * .62), (x, y)], 1.3), mulc(g, .7)); w = [9, 13, 4][kind]; ln = [15, 18, 20][kind]; q = rot(S((x, y - ln), (x - w, y), (x, y + ln * .7), (x + w, y)), a * 1.1 + rng.uniform(-.2, .2)); c.f(q, [mixc(g, "#e8f0a0", .28), g]); c.f(rot(L([(x, y - ln * .7), (x, y + ln * .5)], .9), a * 1.1, (x, y)), "#d8eca0", .5)
    c.f(P((38, 80), (72, 80), (68, 108), (42, 108)), ("h", [(0, mulc(pot, .7)), (.3, pot), (1, mulc(pot, .55))])); c.f(R(36, 77, 38, 6, 1), mixc(pot, "#ffffff", .3)); return c
def sp_sake(col, lab, px=30, t="酒"):
    c = Cv(16, 44, px); b = S((6, 2), (10, 2), (10.4, 13), (15, 19), (15, 42), (8, 43.4), (1, 42), (1, 19), (5.6, 13)); c.f(b, col); c.f(R(1, 21, 14, 16), lab); c.text(t, 8, 29, 11, "#2a1c18"); c.f(b, CYL, 1, "m"); c.f(R(5.4, 1, 5.2, 5, 1), "#d8b04a"); c.f(R(3.4, 20, 1.4, 19, .6), "#ffffff", .55); return c
def sp_strip(t, col="#fff6dc", tc="#2a1a14", px=14, red=0):
    c = Cv(16, 52, px); c.f(R(0, 0, 16, 52), [col, mulc(col, .9)]); c.f(R(0, 0, 16, 4), "#c8382c") if red else None; c.text(t, 8, 27, min(13, 42 / len(t)), tc, vert=True, f="s"); return c
def sp_board(w, h, title, lines, px, frame="#8a5a34", bg="#26332e", tc="#f4ecd8"):
    """黑板菜单"""
    c = Cv(w, h, px); c.f(R(0, 0, w, h, 1), frame); c.f(R(2.4, 2.4, w - 4.8, h - 4.8), [mixc(bg, "#ffffff", .06), bg]); c.text(title, w / 2, h * .16, h * .17, "#ffd86a", w=w * .8)
    for i, (a, p) in enumerate(lines): y = h * (.34 + .58 * (i + .5) / len(lines)); c.text(a, w * .34, y, h * .5 / len(lines), tc, f="m", w=w * .5); c.text(p, w * .80, y, h * .46 / len(lines), "#ffb08a", f="m", w=w * .24)
    c.f(R(5, h * .27, w - 10, .8), tc, .7); return c
def sp_sign(t, w, h, bg, tc, px, f="b", sub=None, r=1., st=None):
    c = Cv(w, h, px); c.f(R(0, 0, w, h, r), [mixc(bg, "#ffffff", .12), bg]); c.text(t, w / 2, h * (.5 if not sub else .40), h * (.62 if not sub else .5), tc, f=f, w=w * .86, st=st)
    if sub: c.text(sub, w / 2, h * .80, h * .20, tc, f="m", w=w * .8, track=.1)
    return c
def sp_noren(w, h, cols, t, px, col="#2c4a7a", tc="#f6eede", n=4):
    c = Cv(w, h, px); rng = np.random.default_rng(5); d = w / n
    for i in range(n): curtain(c, i * d + .6, (i + 1) * d - .6, 0, h, col, rng, d / 2.6, deep=.6, hem=False); c.text(t[i % len(t)], (i + .5) * d, h * .52, min(d * .62, h * .6), tc, f="s")
    c.f(R(0, 0, w, h * .07), "#6a4428"); return c
def sp_frame(i, rng, px=30, w=40, h=30, fr="#3a2a22"):
    c = Cv(w, h, px); c.f(R(0, 0, w, h), fr); c.f(R(2, 2, w - 4, h - 4), "#f6f2e8"); g = R(5, 5, w - 10, h - 10)
    if i % 3 == 0: c.f(g, ["#8cc4e4", "#f6dcd0"]); c.f(S((4, h - 6), (w * .3, h * .5), (w * .5, h * .72), (w * .72, h * .42), (w - 4, h - 6)), "#5a7aa4", clip=g); c.f(E(w * .7, h * .32, 3, 3), "#fff4c0")
    elif i % 3 == 1: c.f(g, "#f2c84a"); c.f(E(w * .42, h * .52, h * .22, h * .22), "#e2523c"); c.f(R(w * .5, h * .3, w * .2, h * .46), "#2c6a9a", .9, clip=g)
    else: c.f(g, "#e8efe0"); lab_art(c, "leaf", w / 2, h * .55, h * .28, "#4a8a54")
    return c
def sp_bowls(px=24, col="#c8342c"):
    c = Cv(24, 30, px)
    for i in range(4): y = 24 - i * 5.4; c.f(P((1, y - 4), (23, y - 4), (17, y + 4), (7, y + 4)), ("h", [(0, mulc(col, .6)), (.3, mixc(col, "#ffffff", .25)), (1, mulc(col, .5))])); c.f(E(12, y - 4, 11, 1.8), "#f8f0e4"); c.f(L([(3, y - 1.4), (21, y - 1.4)], .9), "#f8f0e4", .8)
    return c
def sp_cups(px=20, col="#ffffff"): c = Cv(14, 22, px); [(c.f(P((1, y - 4), (11, y - 4), (9.6, y + 3), (2.4, y + 3)), ("h", [(0, mulc(col, .7)), (.3, col), (1, mulc(col, .66))])), c.f(E(6, y - 4, 5, 1), mulc(col, .8)), c.f(L([(11, y - 2), (13, y - 1), (10.6, y + 1)], 1), mulc(col, .85))) for y in (18, 10.4, 5)]; return c
def sp_basket(kind, rng, px=70):
    c = Cv(60, 40, px)
    if kind == "baguette":
        c = Cv(44, 76, px)
        for i in range(6): x = 9 + i * 5.2; a = (i - 2.5) * .07; q = rot(S((x - 3.4, 60), (x - 4, 24), (x, 4 + (i * 7) % 9), (x + 4, 24), (x + 3.4, 60)), a, (x, 62)); c.f(q, ["#f2bc66", "#c67c30", "#8a4c1c"]); [c.f(rot(CL([(x - 3, 18 + j * 9), (x + 3, 14 + j * 9)], 1.8), a, (x, 62)), "#fbe6b4", .95, clip=q) for j in range(5)]
        c.f(P((4, 40), (40, 40), (36, 74), (8, 74)), ["#b07c48", "#6e4624"]); [c.f(L([(4, y), (40, y)], 1), "#e0b078", .7, clip=P((4, 40), (40, 40), (36, 74), (8, 74))) for y in range(44, 74, 5)]; c.f(R(3, 38, 38, 4, 2), "#d8a468"); return c
    for r in range(2):
        for i in range(4): s = loaf(40, kind, rng); c.blit(s, 4 + i * 13 + (3 if r == 0 else 0), 2 + r * 9, w=17, tint=.82 + .2 * r)
    b = P((2, 22), (58, 22), (53, 38), (7, 38)); c.f(b, ["#b88450", "#744a28"]); [c.f(L([(0, y), (60, y)], 1), "#e2b47c", .7, clip=b) for y in (25, 29, 33, 37)]; [c.f(L([(x, 22), (x, 38)], .7), "#5a3418", .5, clip=b) for x in range(4, 58, 4)]; c.f(R(0, 20, 60, 4, 2), "#d8a66c"); return c
def sp_flowers(col, rng, px=56, wrap=None):
    c = Cv(50, 74, px); a1, a2 = mixc(col, "#ffffff", .5), c3(col)
    for i in range(12): a = rng.uniform(-.7, .7); l = rng.uniform(26, 46); g = ["#356e38", "#5a9a46", "#86bc58"][i % 3]; c.f(rot(S((25, 50 - l), (21, 50 - l * .6), (25, 52), (29, 50 - l * .6)), a, (25, 52)), g)
    for i in range(17):
        a = rng.uniform(-.62, .62); l = rng.uniform(22, 42); x, y = 25 + np.sin(a) * l, 50 - np.cos(a) * l; s = rng.uniform(4.2, 5.8); c.f(E(x + .6, y + 1.2, s, s), mulc(col, .4), .55); o = rng.random() * 6; [c.f(E(x + np.cos(o + k * 1.257) * s * .5, y + np.sin(o + k * 1.257) * s * .5, s * .56, s * .56), mixc(a1, a2, .3 + .5 * (np.sin(o + k * 1.257) * .5 + .5))) for k in range(5)]; c.f(E(x, y, s * .3, s * .3), "#fff0b0")
    if wrap: c.f(P((8, 44), (42, 44), (30, 73), (20, 73)), [wrap, mulc(wrap, .72)]); c.f(R(17, 62, 16, 3), "#e0506a")
    else: c.f(P((10, 47), (40, 47), (37, 73), (13, 73)), ("h", [(0, "#8a929c"), (.3, "#e8ecf0"), (1, "#6a727c")])); c.f(R(9, 46, 32, 2.4), "#f4f6f8")
    return c
def sp_shirt(col, rng, kind=0, px=34, pat=0, hook=1):
    """挂着的衣服侧面一排里的一件（正面看）"""
    c = Cv(50, 70, px)
    if hook: c.f(CL([(25, 8), (25, 3), (28, 1.6), (29, 4)], 1), "#b8bcc4"); c.f(L([(8, 14), (25, 8), (42, 14)], 1.4), "#8a6a4a")
    if kind == 0: q = P((18, 10), (32, 10), (42, 14), (49, 34), (42, 38), (38, 28), (38, 62), (12, 62), (12, 28), (8, 38), (1, 34), (8, 14))
    elif kind == 1: q = P((19, 10), (31, 10), (37, 14), (36, 30), (46, 68), (4, 68), (14, 30), (13, 14))
    else: q = P((17, 10), (33, 10), (43, 14), (48, 56), (41, 57), (39, 34), (40, 69), (10, 69), (11, 34), (9, 57), (2, 56), (7, 14))
    c.f(q, [mixc(col, "#ffffff", .16), col, mulc(col, .82)])
    if pat == 1: [c.f(R(0, y, 50, 3), "#ffffff", .75, clip=q) for y in range(18, 70, 8)]
    if pat == 2: [c.f(E(rng.uniform(6, 44), rng.uniform(16, 66), 2.2, 2.2), "#ffffff", .8, clip=q) for _ in range(22)]
    for x in (16, 23, 31, 37): c.f(CL([(x, 30), (x + 1, 46), (x - 1, 70)], 2), mulc(col, .55), .4, blur=.7, clip=q)
    c.f(P((20, 9), (30, 9), (25, 17)), mulc(col, .45)); return c
def sp_fold(w, rows, rng, px, pal=("#d8c8b0", "#5a7a9a", "#c86a5a", "#f2ece0", "#4a5a4a", "#e8b04a", "#8a6a9a", "#3a4050")):
    c = Cv(w, rows * 7 + 1, px); n = int(w // 34)
    for i in range(n):
        for j in range(rows): col = pal[int(rng.integers(len(pal)))]; x = (i + .5) * w / n - 15; y = rows * 7 - 6.4 - j * 6.6; c.f(R(x, y, 30, 6.4, 2), [mixc(col, "#ffffff", .3), col, mulc(col, .6)]); c.f(R(x + 10, y + 1.5, 10, 1), "#ffffff", .5)
    return c
def sp_record(i, rng, px=22, vinyl=False):
    pal = [("#e2523c", "#ffe0a0"), ("#2c4a8a", "#8ad0f0"), ("#f2c03a", "#2a2a34"), ("#1e1e26", "#e84a6a"), ("#4a9a7a", "#f6f0d8"), ("#f0e8d8", "#c8382c"), ("#7a4aa0", "#ffc0e0"), ("#e88aa0", "#fff4e0"), ("#2a7a9a", "#ffd04a")]; a, b = pal[i % 9]; c = Cv(31, 31, px); f = R(0, 0, 31, 31); c.f(f, [mixc(a, "#ffffff", .1), a]); k = i % 6
    if k == 0: [c.f(E(15.5, 17, r, r), b if j % 2 == 0 else a) for j, r in enumerate((12, 9.4, 6.8, 4.2))]
    elif k == 1: [c.f(CL([(-2, 12 + j * 4), (8, 8 + j * 4), (20, 15 + j * 4), (34, 9 + j * 4)], 1.8), b, clip=f) for j in range(5)]
    elif k == 2: c.f(P((2, 30), (16, 8), (30, 30)), b); c.f(E(22, 9, 4, 4), "#ffffff")
    elif k == 3: [c.f(R(3 + j * 4.4, 28 - (j * 7) % 15 - 6, 3, (j * 7) % 15 + 6), b) for j in range(6)]
    elif k == 4: c.f(R(0, 16, 31, 15), b); c.f(E(15.5, 16, 8, 8), "#ffffff"); c.f(E(15.5, 16, 5, 5), a)
    else: [c.f(rot(R2(15.5, 18, 24, 2.6), j * .52, (15.5, 18)), b) for j in range(6)]
    c.text(["JAZZ", "うみ", "CITY", "夜", "さくら", "POP", "風", "SOUL", "夏"][i % 9], 15.5, 4.6, 6, "#ffffff" if c3(a).mean() < .7 else "#2a2a34", w=26); c.f(R(0, 0, 31, .8), "#ffffff", .5); c.f(R(30, 0, 1, 31), "#000000", .3); return c
def sp_washer(px=70, col="#f2f4f6", inner="#4a6a8a", on=0):
    c = Cv(66, 84, px); c.f(R(0, 0, 66, 84, 2), [col, mulc(col, .86)]); c.f(R(3, 3, 60, 13, 1.5), "#2c4a7a"); c.text("洗濯乾燥", 22, 9.6, 7, "#ffffff", w=30); c.f(R(42, 5.6, 14, 7, 1), "#122030"); c.text("28", 49, 9.4, 6, "#ff8a4a" if on else "#5ad08a"); c.f(E(33, 50, 27, 27), ("r", [(0, "#b8c0ca"), (.84, "#c8ced6"), (.93, "#ffffff"), (1, "#8a929e")])); c.f(E(33, 50, 21, 21), "#1c2430"); c.f(E(33, 50, 20, 20), ("r", [(0, mixc(inner, "#101a28", .3)), (1, "#16202c")]))
    g = E(33, 50, 20, 20)
    for x, y, r, q in ((24, 60, 9, "#e87a6a"), (38, 63, 10, "#f2e8d0"), (46, 57, 7, "#5aa0d0"), (31, 66, 8, "#f2c44a"), (28, 54, 6, "#ffffff")): c.f(S((x - r, y), (x - r * .3, y - r * .8), (x + r, y - r * .3), (x + r * .6, y + r * .8), (x - r * .5, y + r * .7)), [q, mulc(q, .6)], clip=g)
    c.f(CL([(18, 40), (24, 34), (33, 32)], 2.4), "#ffffff", .55, blur=.6); c.f(R(52, 46, 6, 9, 1.5), "#8a929e"); c.f(R(0, 80, 66, 4), "#5a626e"); c.f(R(0, 0, 66, 1.2), "#ffffff"); return c
def row3(r, sprs, x0, x1, y, z, h, rng, gap=.0, jit=.1, tint=1.):
    """在 z 深处从 x0 排到 x1，踩在高 y 上"""
    x = x0; i = 0
    while True:
        s = sprs[i % len(sprs)]; hh = h * rng.uniform(1 - jit, 1 + jit * .3); w = hh * s.W / s.H
        if x + w > x1: break
        r.pic(s, x, y, z, h=hh, tint=tint * rng.uniform(.9, 1.06)); x += w + gap; i += 1
def unit(r, x0, x1, ys, z, dep, col="#8a5a34", kind="wood", back=None, top=None, th=.028, sides=True, **o):
    """靠后的架子：层板在 ys 各高度，前沿 z"""
    top = top or ys[-1] + .35
    if back: r.box(x0, x1, ys[0], top, z + dep - .02, z + dep, back)
    for y in ys: r.box(x0, x1, y - th, y, z, z + dep, col, kind, **o)
    if sides: [r.box(x, x + .035, 0 if ys[0] < .4 else ys[0] - .05, top, z - .004, z + dep, col, kind, dir=0, pl=.3) for x in (x0 - .035, x1)]; r.box(x0 - .05, x1 + .05, top, top + .035, z - .012, z + dep, col, kind, **o)
def stool(r, x, z, h=.62, col="#c8382c", leg="#3a3436"): r.cyl(x, z, .17, h, h + .06, col); r.cyl(x, z, .025, 0, h, leg); r.cyl(x, z, .15, 0, .025, leg)
def counter(r, x0, x1, z0, z1, h, body, kind="wood", top="#e0b482", topk="wood", **o): r.box(x0, x1, .08, h - .05, z0 + .04, z1, body, kind, **o); r.box(x0 - .04, x1 + .04, h - .05, h, z0 - .03, z1 + .02, top, topk, pl=.4); r.box(x0 + .03, x1 - .03, 0, .08, z0 + .09, z1, "#2a2422")


# ================================================================ 十二家店（开口 4.8 × 2.4 米，x −2.4~2.4）
def in_ramen(rng, w, h):
    r = Room(w, h, d=2.5, wall=("#d8cdb6", "tile", dict(s=.14, sx=.14, grout="#a08c70")), side=("#6e4428", "wood", dict(dir=0, pl=.18)), floor=("#5c5552", "tile", dict(s=.4, grout="#3a3634")), ceil=("#5a3a26", "wood", dict(pl=.3)), dayk=.42)
    r.box(-2.4, 2.4, 0, .95, 2.38, 2.5, "#8a5430", "wood", dir=0, pl=.16); r.box(-2.4, 2.4, 2.02, 2.4, 2.2, 2.5, "#5e3820", "wood")
    r.pic(sp_noren(300, 34, 0, "らーめん餃子", 340, "#b8322a", n=6), -1.5, 1.78, 2.19, w=3.0)
    for i, t in enumerate(("醤油", "味噌", "塩", "豚骨", "餃子", "炒飯", "冷麺", "ビール")): r.pic(sp_strip(t, red=i % 3 == 0, px=16), -2.28 + i * .20 if i < 4 else 1.52 + (i - 4) * .21, 1.46 if i % 2 else 1.50, 2.36 if 0 else 2.17, w=.175)
    unit(r, -1.35, 1.45, [1.18, 1.50], 2.26, .22, "#9a6236", top=1.72, sides=False); row3(r, [sp_bowls(24, "#c8342c"), sp_bowls(24, "#2c4a7a"), sp_cups(20, "#f0e8d8")], -1.28, .1, 1.18, 2.25, .23, rng, .02); row3(r, [sp_sake("#3a2418", "#f2e6c8", t="醤"), sp_sake("#d8d8c8", "#c8342c", t="酢"), sp_sake("#8a2a1c", "#f2c84a", t="辣")], .16, 1.42, 1.18, 2.25, .25, rng, .02); row3(r, [sp_bowls(24, "#f0e8dc"), sp_bowls(24, "#c8342c")], -1.28, 1.4, 1.50, 2.25, .19, rng, .03)
    r.box(-2.3, 2.3, 0, .86, 1.72, 2.3, "#b8bcc2", "flat"); r.box(-2.3, 2.3, .86, .90, 1.70, 2.32, "#d8dce0")      # 灶台
    for x, a, b in ((-1.75, .21, .36), (-1.2, .17, .26), (1.72, .22, .34)): r.cyl(x, 1.98, a, .9, .9 + b, "#aeb4bc"); r.cyl(x, 1.98, a + .015, .9 + b, .92 + b, "#e4e8ec"); r.cyl(x, 1.98, a - .03, .92 + b, .93 + b, "#e8c48a")
    counter(r, -2.4, 2.4, 1.02, 1.42, 1.02, "#8e4a2a", dir=0, pl=.12, top="#d89a5e"); r.box(-2.4, 2.4, 1.02, 1.2, 1.30, 1.42, "#b87844", "wood")
    for x in (-1.9, -.75, .55, 1.75): r.pic(sp_sake("#4a1e14", "#f2e6c8", t="油"), x, 1.02, 1.2, h=.2); r.cyl(x + .22, 1.2, .045, 1.02, 1.12, "#c8342c"); r.cyl(x + .33, 1.2, .04, 1.02, 1.17, "#e8dcc0")
    for x, c in ((-1.35, 1), (.05, 0), (1.2, 1)): b = Cv(34, 20, 40); b.f(P((1, 7), (33, 7), (25, 19), (9, 19)), ["#d8403a", "#8a1e1a"]); b.f(E(17, 7, 16, 4.4), "#f6ecd8"); b.f(E(17, 7, 14, 3.6), "#d8923c"); [b.f(CL([(6 + i * 4, 7), (9 + i * 4, 5.4), (12 + i * 4, 8)], .9), "#ffe9a8") for i in range(5)]; b.f(E(22, 5.6, 4, 2), "#ffffff"); b.f(E(22, 5.6, 1.8, .9), "#f2a02c"); b.f(E(11, 6, 3.6, 1.6), "#a8482c"); r.pic(b, x, 1.02, 1.1, w=.3)
    for x in (-1.95, -1.2, -.4, .4, 1.2, 1.95): stool(r, x, .66, .60, "#d23a2a")
    for x in (-1.55, 0, 1.55): r.pend(x, 2.16, 1.2, "#b8322a", .85)
    r.light(-1.2, 1.75, 1.75, "#ffe0b0", .42); r.light(1.2, 1.75, 1.75, "#ffe0b0", .42); r.side(sp_board(90, 120, "おしながき", [("醤油", "780"), ("味噌", "850"), ("特製", "980")], 80), True, .7, 1.5, .95, 1.95); r.side(sp_frame(1, rng, 60, 50, 60), False, .7, 1.2, 1.1, 1.75)
    return r, dict(key=.31, tm=.65)


def in_cafe(rng, w, h):
    r = Room(w, h, d=2.5, wall=("#c8c2b4", "brick", {}), side=("#3f5f54", "flat", {}), floor=("#b98a5c", "wood", dict(pl=.16, dir=1)), ceil=("#4a4440", "flat", {}), dayk=.60); r.mats[r.sh[4]].update(kind="tile", o=dict(s=.085, sx=.21, off=1, grout="#e8e4da"), col="#a8553c")
    unit(r, -2.15, -.35, [1.28, 1.62], 2.24, .25, "#b07a48", top=1.98, sides=False); unit(r, .55, 2.2, [1.28, 1.62], 2.24, .25, "#b07a48", top=1.98, sides=False)
    J = [jar(34, 11, rng, "豆") for _ in range(2)]; mg = [sp_cups(20, c) for c in ("#ffffff", "#e8c4a0", "#8ab0b8", "#d8705a")]
    for x0, x1 in ((-2.1, -.4), (.6, 2.15)): row3(r, mg, x0, x1, 1.28, 2.22, .25, rng, .035); row3(r, [J[0], sp_sake("#7a3a1c", "#f2e2c0", t="珈"), sp_plant(0, rng, 34), mg[1], sp_sake("#d8b46a", "#ffffff", t="蜜")], x0, x1, 1.62, 2.22, .27, rng, .05)
    r.pic(sp_board(86, 74, "COFFEE", [("ブレンド", "480"), ("カフェラテ", "540"), ("チーズケーキ", "520")], 130), -.28, 1.22, 2.44, w=.78); r.pic(sp_sign("喫茶 さくら", 80, 18, "#3a2a22", "#ffe2a8", 110, "s"), -.30, 2.02, 2.42, w=.82)
    r.box(-2.4, 2.4, 0, .88, 1.95, 2.5, "#5a4234", "wood", dir=0); r.box(-2.4, 2.4, .88, .92, 1.92, 2.5, "#e8dcc8")
    r.box(-1.75, -.95, .92, 1.28, 1.98, 2.35, "#c8ccd2"); r.box(-1.78, -.92, 1.28, 1.34, 1.95, 2.36, "#8a2e26"); r.box(-1.74, -.96, .92, .98, 1.84, 1.98, "#3a3c42"); r.box(-1.72, -.98, 1.16, 1.26, 1.96, 1.98, "#2c2e34"); [(r.box(x - .05, x + .05, 1.10, 1.15, 1.90, 1.98, "#8a9098"), r.box(x - .018, x + .018, 1.10, 1.135, 1.74, 1.90, "#2a1a14"), r.cyl(x, 1.91, .038, .98, 1.04, "#f4efe6")) for x in (-1.60, -1.35, -1.10)]; [r.cyl(x, 2.15, .045, 1.34, 1.41, "#f4efe6") for x in (-1.68, -1.56, -1.44, -1.2, -1.08)]; r.box(.95, 1.15, .92, 1.36, 2.0, 2.2, "#2c2c30"); r.cyl(1.05, 2.1, .09, 1.36, 1.54, "#6a4a30")
    counter(r, -2.4, .55, 1.05, 1.5, 1.0, "#2f5a4c", dir=0, pl=.2, top="#e2b684"); r.box(.62, 1.95, 0, .5, 1.05, 1.55, "#2f5a4c", "wood", dir=0, pl=.2); r.box(.62, 1.95, .5, 1.12, 1.50, 1.55, "#f0e2c4"); r.box(.60, 1.97, 1.12, 1.16, 1.03, 1.57, "#d8dce0"); r.box(.62, 1.95, .80, .82, 1.08, 1.5, "#f4f8fa")
    ck = []
    for a, b in (("#fff4e0", "#e0405a"), ("#5a3020", "#f4e0c0"), ("#ffe08a", "#e8a030"), ("#a8c870", "#fff8e8")): c = Cv(22, 18, 26); c.f(R(2, 6, 18, 11, 1), [a, mulc(a, .8)]); c.f(R(2, 10, 18, 2.4), b); c.f(R(2, 5, 18, 3, 1), mixc(a, "#ffffff", .4)); ball(c, 11, 3.4, 2.8, 2.8, b); ck.append(c)
    row3(r, ck, .70, 1.9, .5, 1.12, .19, rng, .03); row3(r, ck[::-1], .70, 1.9, .82, 1.12, .19, rng, .03); r.light(1.3, 1.08, 1.12, "#ffe6bc", .16, (.5, .01, .02)); [r.box(x, x + .02, .5, 1.12, 1.04, 1.06, "#b8bcc4") for x in (.62, 1.93)]
    r.pic(sp_plant(0, rng, 90, "#c86a40"), -2.35, 0, .75, h=1.05); r.pic(sp_plant(1, rng, 60), 1.88, .9, 1.9, h=.5)
    for x in (-1.55, -.75, .05): stool(r, x, .72, .66, "#b07844")
    for x in (-1.6, -.62, .76, 1.75): r.pend(x, 1.80, 1.25, "#e8e0d0" if x != .35 else "#e8e0d0", .62, "globe", r=.12)
    r.light(0, 2.2, 1.9, "#ffe0b4", .5, (1.6, .05, .1)); r.side(sp_frame(0, rng, 70, 60, 44), True, 1.2, 1.9, 1.25, 1.75); r.side(sp_frame(1, rng, 70, 50, 60), False, 1.2, 1.7, 1.2, 1.8)
    return r, dict(key=.36)


def in_bakery(rng, w, h):
    r = Room(w, h, d=2.4, wall=("#f2e2c4", "flat", {}), side=("#e8c99a", "wood", dict(dir=0, pl=.16)), floor=("#d8b088", "tile", dict(s=.3, grout="#b08a64")), ceil=("#f4e8d4", "wood", dict(pl=.24)), dayk=.6)
    unit(r, -2.2, .55, [.30, .78, 1.22, 1.64], 2.0, .38, "#b5783e", back="#8a5a34", top=2.04); kinds = ["melon", "croissant", "bun", "toast", "ring", "twist", "tart"]
    for j, y in enumerate((.30, .78, 1.22, 1.64)): row3(r, [sp_basket(kinds[(j * 2 + i) % 7], rng) for i in range(3)], -2.16, .53, y, 2.0, .33, rng, .05, .04); r.light(-.8, y + .40, 1.98, "#ffd8a0", .10, (1.2, .01, .02))
    r.pic(sp_sign("焼きたてパン", 150, 26, "#a8482c", "#fff2d4", 190, st=("#6a2414", 1.6)), -1.75, 2.09, 1.97, w=1.85)
    r.box(.75, 2.25, 1.12, 2.02, 2.30, 2.4, "#6a4028"); r.box(.80, 2.20, 1.16, 1.98, 2.28, 2.3, "#e86a2c", e=.0); o = Cv(140, 82, 130, ["#3a1e14", "#7a3418"]); o.glow(70, 60, 80, 50, "#ff9a3c", .9); [o.f(R(0, y, 140, 2), "#c8a080", .8) for y in (28, 56, 80)]; [o.blit(loaf(40, "bun", rng), 6 + i * 22, y - 15, w=21) for i in range(6) for y in (28, 56, 80)]; r.pic(o, .80, 1.16, 2.27, w=1.4, e=.35); r.box(.72, 2.28, 2.02, 2.10, 2.2, 2.4, "#c8ccd0")
    counter(r, .70, 2.4, 1.15, 1.75, .95, "#c88a4c", dir=0, pl=.18, top="#f0d0a0"); r.box(1.75, 2.15, .95, 1.22, 1.35, 1.6, "#f4f0e8"); r.box(1.78, 2.12, 1.02, 1.20, 1.33, 1.35, "#2a3444"); r.pic(sp_basket("baguette", rng), .82, .95, 1.25, h=.62); r.pic(sp_basket("melon", rng), 1.22, .95, 1.2, w=.46)
    r.box(-1.9, .1, .0, .62, .70, 1.35, "#a86c38", "wood", dir=0, pl=.2); r.box(-1.96, .16, .62, .67, .64, 1.4, "#e8b880", "wood")
    row3(r, [sp_basket(k, rng) for k in ("croissant", "ring", "melon")], -1.9, .12, .67, 1.15, .34, rng, .05, .02); row3(r, [sp_basket(k, rng) for k in ("tart", "bun", "twist")], -1.82, .12, .67, .80, .34, rng, .06, .02); r.pic(sp_basket("baguette", rng), -2.36, 0, .95, h=1.0); r.pic(sp_board(44, 60, "本日の品", [("食パン", "260"), ("メロン", "180")], 60, bg="#3a2c24"), .22, .0, .98, h=.78)
    for x in (-2.05, .42, 1.15, 1.9): r.pend(x, 1.94, 1.05, "#e8a040", .85)
    r.light(-.2, 2.25, 1.2, "#ffe8c4", .7, (1.8, .05, .4)); r.side(sp_frame(1, rng, 70, 60, 60, "#a8703c"), False, .4, .95, 1.2, 1.8); return r, dict(key=.42, warm=(1.05, 1.0, .92))


def in_books(rng, w, h):
    r = Room(w, h, d=2.6, wall=("#6a4630", "flat", {}), side=("#6a4630", "flat", {}), floor=("#a8764a", "wood", dict(pl=.13)), ceil=("#c8b090", "flat", {}), dayk=.5)
    def shelf(wm, hm, rows, px):
        c = Cv(wm * 100, hm * 100, px, "#2c1c14"); d = hm * 100 / rows
        for j in range(rows):
            y = (j + 1) * d; books(c, 3, wm * 100 - 3, y - 3, d * .80, rng, .42 if px < 400 else .40); c.f(R(0, j * d, wm * 100, d * .16), (.35, .3, .36), .7, "m", 2); c.f(R(0, y - 3, wm * 100, 3), ["#d8a06a", "#8a5830"])
        n = int(round(wm / .9)); [c.f(R(i * wm * 100 / n - 1.6, 0, 3.2, hm * 100), ("h", [(0, "#c08a58"), (1, "#6a4226")])) for i in range(n + 1)]; return c
    r.pic(shelf(3.0, 2.0, 5, 330), -2.38, .12, 2.3, w=3.0); r.box(-2.4, .64, 0, .12, 2.28, 2.6, "#7a4e2e", "wood"); r.box(-2.4, .66, 2.12, 2.20, 2.24, 2.6, "#b07a48", "wood"); r.box(.62, .68, 0, 2.14, 2.28, 2.6, "#a87040", "wood", dir=0, pl=.5)
    for sd in (True, False): r.side(shelf(1.8, 2.0, 5, 200), sd, .55, 2.3, .1, 2.1)
    r.box(.68, 2.4, 1.0, 2.4, 2.52, 2.6, "#d8c8a8"); r.pic(sp_frame(0, rng, 80, 60, 42), .95, 1.45, 2.5, w=.62); r.pic(sp_sign("新刊", 30, 14, "#c8382c", "#ffffff", 40), 1.72, 1.82, 2.5, w=.42); r.pic(sp_frame(2, rng, 60, 36, 46), 1.75, 1.2, 2.5, w=.36)
    counter(r, .85, 2.35, 1.75, 2.2, .98, "#7a4a2a", dir=0, pl=.2, top="#d8a268"); r.box(1.75, 2.15, .98, 1.22, 1.9, 2.1, "#2c3038"); r.pic(sp_plant(0, rng, 44), .95, .98, 1.8, h=.42)
    r.box(-1.65, .55, 0, .58, .75, 1.55, "#8a5632", "wood", dir=0, pl=.2); r.box(-1.72, .62, .58, .64, .70, 1.6, "#d8a46c", "wood")
    for j, z in enumerate((1.35, 1.08, .80)):
        for i in range(8 if j < 2 else 7): x = -1.58 + i * .27 + j * .02; hh = .05 + .04 * int(rng.integers(0, 4)); m = mag(40, int(rng.integers(0, 30)), rng); r.box(x, x + .21, .64, .64 + hh, z, z + .2, BKC[int(rng.integers(16))]); (r.pic(m, x, .64 + hh, z + .12, w=.2) if (i + j) % 3 == 0 else r.flat(m, x, .642 + hh, z, z + .2, .21))
    r.cyl(1.35, 1.25, .16, .0, .46, "#9a6238"); r.box(1.2, 1.5, .46, .62, 1.1, 1.4, "#4a6a8a"); ld = Cv(40, 200, 60); [ld.f(L([(x, 4), (x, 198)], 3.4), "#d8a468") for x in (5, 35)]; [ld.f(L([(5, y), (35, y)], 3), "#b8844c") for y in range(18, 196, 24)]; r.pic(ld, -.35, 0, 2.2, h=2.0)
    for x, z in ((-1.4, 1.2), (-.2, 1.2), (1.5, 1.6)): r.pend(x, 1.92, z, "#2f5a44", .95)
    r.light(-.9, 2.3, 1.9, "#ffe2b8", .8, (1.2, .05, .1)); r.light(1.5, 2.3, 2.0, "#ffe2b8", .4, (.6, .05, .1)); return r, dict(key=.31)


def in_florist(rng, w, h):
    r = Room(w, h, d=2.4, wall=("#dfe6d6", "wood", dict(dir=0, pl=.15, gap=.04)), side=("#cfdcc6", "flat", {}), floor=("#b8b0a4", "tile", dict(s=.35, grout="#8a847a")), ceil=("#eef0e8", "flat", {}), dayk=.8, day=(.62, .74, .86)); col = ["#e8446a", "#f4c02c", "#f4f4fa", "#e2502c", "#9a6ad0", "#f28a3c", "#5a82d8", "#f288ac"]
    unit(r, -2.2, 1.0, [.42, .98, 1.52], 1.92, .45, "#e8dcc4", top=2.05, kind="wood", pl=.3)
    for j, y in enumerate((.42, .98, 1.52)): row3(r, [sp_flowers(col[(i * 3 + j * 2) % 8], rng, 48) for i in range(6)], -2.18, 1.0, y, 1.9, .56 if j < 2 else .50, rng, -.02, .08)
    r.pic(sp_sign("花と緑", 60, 20, "#3f7a5a", "#ffffff", 90, "s"), 1.18, 1.92, 2.36, w=.95); r.pic(sp_board(60, 60, "花束", [("ミニ", "600"), ("季節", "1500"), ("特選", "3000")], 90, frame="#e8dcc4", bg="#3a5a4c"), 1.25, 1.18, 2.36, w=.66)
    counter(r, 1.0, 2.4, 1.45, 1.95, .92, "#6a9a7c", dir=0, pl=.17, top="#ecd2a4"); r.pic(sp_flowers("#f288ac", rng, 50, "#f6e6d0"), 1.05, .92, 1.6, h=.56); r.pic(sp_flowers("#f4c02c", rng, 50, "#bcd8e8"), 1.95, .92, 1.6, h=.56); [r.cyl(x, 1.72, .045, .92, 1.2, c) for x, c in ((1.55, "#e8a0b0"), (1.68, "#f4f0e4"), (1.81, "#a8c8a0"))]
    r.box(-1.9, .5, 0, .24, .75, 1.3, "#c8a878", "wood"); row3(r, [sp_flowers(col[(i * 5 + 1) % 8], rng, 62) for i in range(5)], -1.95, .5, .24, 1.02, .72, rng, -.03, .08); row3(r, [sp_flowers(col[(i * 3 + 2) % 8], rng, 62) for i in range(5)], -1.85, .62, .0, .58, .66, rng, .02, .10)
    r.pic(sp_plant(1, rng, 120, "#d87a4a"), 1.28, 0, .7, h=1.1); r.pic(sp_plant(2, rng, 90, "#e8e4dc"), -2.36, 0, .5, h=1.1); r.pic(sp_plant(0, rng, 60), .78, .0, .95, h=.62)
    for x in (-1.9, -1.05, -.2, .72):      # 吊着的绿植
        c = Cv(60, 80, 60); [c.f(CL([(30, 16), (30 + d * .6, 34), (30 + d, 46 + (i * 13) % 30)], 1.2), "#4a7a3a") for i, d in enumerate(range(-24, 25, 6))]; [c.f(rot(S((x_, y_ - 6), (x_ - 4, y_), (x_, y_ + 5), (x_ + 4, y_)), rng.uniform(-1, 1)), ["#7ab850", "#4a8a3c", "#a0d070"][int(rng.integers(3))]) for x_, y_ in zip(rng.normal(30, 13, 60), 18 + np.abs(rng.normal(0, 22, 60)))]; c.f(L([(30, 0), (30, 12)], .8), "#6a5a48"); c.f(P((18, 10), (42, 10), (38, 24), (22, 24)), ["#e8c8a0", "#a87a4c"]); r.pic(c, x - .24, 1.62, 1.25 + .2 * (abs(x) > 1), w=.48)
    for x in (-1.5, -.3, .95): r.pend(x, 2.02, 1.55, "#f4f0e8", .85, r=.13)
    r.light(0, 2.3, 1.0, "#fff2dc", .9, (2, .05, .3)); return r, dict(key=.44, warm=(1.0, 1.01, .97), sat=1.16)


def in_izakaya(rng, w, h):
    r = Room(w, h, d=2.4, wall=("#5a3622", "wood", dict(dir=0, pl=.2)), side=("#4a2c1c", "wood", dict(dir=0, pl=.2)), floor=("#4a4442", "tile", dict(s=.38, grout="#2c2826")), ceil=("#3a261a", "wood", dict(pl=.3)), dayk=.28)
    unit(r, -2.25, 2.25, [1.14, 1.62], 2.12, .26, "#a8683a", back="#3a2214", top=2.1, sides=True); lb = ["#f4ead0", "#e8d8a8", "#f6f2e8", "#d8483a", "#e8b84a"]; bc = ["#2c4a34", "#5a3018", "#1e2a3a", "#c8d4d0", "#3a6a8a"]; ks = [sp_sake(bc[i % 5], lb[(i * 3) % 5], t=k) for i, k in enumerate("桜月鶴波雪峰松泉")]
    row3(r, ks, -2.22, 2.2, 1.14, 2.10, .44, rng, .015, .05); row3(r, ks[::-1], -2.22, .2, 1.62, 2.10, .44, rng, .015, .05); row3(r, [sp_bowls(24, "#2c3a5a"), sp_cups(20, "#d8c8a8"), sp_bowls(24, "#8a3a2a")], .3, 2.2, 1.62, 2.10, .26, rng, .04); [r.light(x, 2.06, 2.05, "#ffc47a", .22, (.6, .01, .02)) for x in (-1.3, 1.2)]; r.light(-1.2, 1.58, 2.08, "#ffc47a", .14, (.8, .01, .02)); r.light(1.2, 1.58, 2.08, "#ffc47a", .14, (.8, .01, .02))
    r.box(-2.4, 2.4, 2.12, 2.4, 1.55, 1.65, "#6e4226", "wood")
    for i, t in enumerate(("焼鳥", "刺身", "おでん", "枝豆", "冷奴", "唐揚", "熱燗", "生", "煮込", "漬物", "玉子", "焼魚")): r.pic(sp_strip(t, px=20, red=i % 4 == 0), (i // 2 - 2) * .80 + (-.185 if i % 2 == 0 else .015), 1.76 - .015 * (i % 2), 1.53, w=.17, tint=.80) if i < 10 else None
    r.box(-2.3, 2.3, 0, .9, 1.7, 2.1, "#3a2a22"); g = Cv(80, 16, 70, "#241814"); [g.f(L([(x, 2), (x + 2, 14)], 1.6), "#8a4a24") for x in range(6, 78, 8)]; [g.f(R(x, 4, 6, 7, 2), ["#d88a3c", "#8a4418"]) for x in range(6, 76, 8)]; r.box(.4, 1.5, .9, 1.12, 1.65, 1.9, "#4a4848"); r.box(.45, 1.45, 1.12, 1.125, 1.67, 1.88, "#ff6a24", e=1.6, sh=0); r.light(.95, 1.2, 1.75, "#ff7a30", .22, (.4, .02, .05)); r.pic(g, .45, 1.11, 1.66, w=1.0)
    counter(r, -2.4, 2.4, .95, 1.4, 1.02, "#7a4426", dir=0, pl=.1, top="#e09c5c"); r.box(-2.4, 2.4, 1.02, 1.17, 1.28, 1.4, "#a8683a", "wood")
    pl = Cv(40, 16, 40); pl.f(E(20, 11, 19, 4.6), "#e8e4dc"); pl.f(E(20, 10.4, 16, 3.4), "#c8d4dc"); [pl.f(R(8 + i * 6, 4, 5, 6, 1.6), ["#e07a4a", "#b84a2c"]) for i in range(3)]; pl.f(S((27, 10), (29, 3), (34, 2), (35, 10)), "#5a9a44")
    for x in (-1.85, -.65, .5, 1.7): r.pic(pl, x, 1.02, 1.08, w=.34); r.pic(sp_sake("#e8e0d0", "#e8e0d0", t="桜"), x + .4, 1.02, 1.12, h=.22); r.cyl(x + .56, 1.12, .035, 1.02, 1.09, "#2c4a6a")
    for x in (-1.9, -1.15, -.4, .35, 1.1, 1.85): stool(r, x, .55, .56, "#5a3a28", "#2a2220")
    for i, x in enumerate((-2.0, -1.2, -.4, .4, 1.2, 2.0)): r.lantern(x, 2.02, 1.15, .15, "#e2442e" if i % 2 == 0 else "#f2ddb0", .13, "酒肴魚鳥酒飯"[i])
    for x in (-1.6, 0, 1.6): r.light(x, 2.1, .85, "#ffc080", .85, (.2, .05, .1))
    r.side(sp_frame(0, rng, 70, 50, 70, "#2a1a12"), True, .5, 1.0, 1.1, 1.85); r.side(sp_board(50, 70, "本日", [("まぐろ", "680"), ("いか", "520")], 70, bg="#241e1a"), False, .5, 1.05, 1.0, 1.8); return r, dict(key=.29, warm=(1.04, 1.0, .92), contrast=.16, bloom=.45, sat=1.0, tm=.62)


def in_barber(rng, w, h):
    r = Room(w, h, d=2.4, wall=("#f2f2ee", "tile", dict(s=.1, sx=.2, off=1, grout="#c8ccc8")), side=("#e8ecea", "flat", {}), floor=("#f0eee8", "checker", dict(s=.4, col2="#3a4a5c")), ceil=("#f4f4f0", "flat", {}), dayk=.8, day=(.62, .72, .84)); r.box(-2.4, 2.4, 0, 1.0, 2.32, 2.4, "#3a6a7c", "wood", dir=0, pl=.2)
    for i, x in enumerate((-1.55, 0, 1.55)):
        c = Cv(100, 104, 100, "#b88a54"); c.f(R(4, 4, 92, 96), ["#7c98a6", "#a8bcc2", "#8a9aa0"]); c.f(R(4, 68, 92, 32), ["#54626e", "#3c4854"]); c.f(R(58, 12, 32, 44), ["#cfe4f0", "#e8f2f4"]); c.f(R(73, 12, 2, 44), "#5a6a74"); c.f(R(58, 33, 32, 2), "#5a6a74"); c.f(R(12, 34, 30, 34), "#6a4a3a"); [c.f(R(13 + (q % 4) * 7.2, 37 + (q // 4) * 11, 5.6, 8), ["#c8543a", "#e8d8b0", "#4a7a8a", "#d8a040"][q % 4]) for q in range(12)]; c.f(P((4, 4), (34, 4), (4, 60)), "#ffffff", .30); c.f(R(0, 0, 100, 4), "#e8c088"); c.f(R(0, 0, 100, 104), "#ffffff", .02); r.pic(c, x - .5, 1.06, 2.28, w=1.0); r.box(x - .62, x + .62, .92, .97, 2.02, 2.32, "#e8eae8"); r.box(x - .55, x + .55, .62, .92, 2.1, 2.32, "#c89a64", "wood")
        row3(r, [sp_sake(q, "#ffffff", t=" ") for q in ("#3aa0b8", "#e8a040", "#f2f2f2", "#c84a5a")], x - .55, x - .05, .97, 2.12, .22, rng, .02); r.cyl(x + .40, 2.15, .04, .97, 1.13, "#d8dce0")
        for k in (-.56, .56): r.sph(x + k, 1.95, 2.2, .05, "#fff4d8", 2.4, 0); r.sph(x + k, 1.6, 2.2, .05, "#fff4d8", 2.4, 0); r.post.append((x + k, 1.78, 2.2, .07))
        r.light(x, 1.95, 2.05, "#fff0d4", .45, (.5, .05, .05))
        z = 1.2; red = ["#b8322c", "#b8322c", "#2c4a6a"][i]      # 理发椅
        r.cyl(x, z, .28, 0, .05, "#b8bec6"); r.cyl(x, z, .07, .05, .42, "#d8dce2"); r.box(x - .29, x + .29, .42, .56, z - .28, z + .24, red); r.box(x - .27, x + .27, .54, 1.12, z + .20, z + .32, red); r.box(x - .15, x + .15, 1.14, 1.32, z + .22, z + .32, red); [r.box(x + k - .04, x + k + .04, .70, .76, z - .26, z + .22, "#e4e8ec") for k in (-.34, .34)]; [r.box(x + k - .02, x + k + .02, .5, .7, z - .05, z + .02, "#b8bec6") for k in (-.34, .34)]; r.box(x - .22, x + .22, .16, .20, z - .55, z - .36, "#d8dce2")
    p = Cv(16, 70, 30); p.f(R(1, 6, 14, 58), "#ffffff"); [p.f(P((1, y), (15, y - 9), (15, y - 4), (1, y + 5)), q, clip=R(1, 6, 14, 58)) for y, q in zip(range(6, 84, 9), ["#d83a3a", "#2c5ac0"] * 5)]; p.f(R(1, 6, 14, 58), CYL, 1, "m"); p.f(R(0, 0, 16, 8, 3), ["#f4f6f8", "#9aa2ae"]); p.f(R(0, 62, 16, 8, 3), ["#f4f6f8", "#9aa2ae"]); r.pic(p, -2.3, 1.2, 1.9, h=.85)
    r.pic(sp_sign("理容 さくら坂", 110, 18, "#f6f4ee", "#b8322c", 130, "s"), -.72, 2.14, 2.2, w=1.44); r.pic(sp_plant(1, rng, 90), 1.50, 0, .85, h=.88); r.pic(sp_board(40, 56, "料金", [("カット", "3500"), ("シャンプー", "800")], 60, frame="#c8ccd0", bg="#f4f2ea", tc="#2a3440"), .62, 1.2, 2.2, h=.55)
    r.box(-2.1, 2.1, 2.34, 2.40, 1.3, 1.5, "#fffbee", e=1.3, sh=0); r.light(0, 2.28, 1.4, "#fff8ea", 1.5, (1.9, .03, .1)); return r, dict(key=.46, warm=(1.0, 1.0, .985))


def in_laundry(rng, w, h):
    r = Room(w, h, d=2.3, wall=("#dfeaf0", "flat", {}), side=("#8ac0d8", "flat", {}), floor=("#e8ecee", "checker", dict(s=.4, col2="#a8c8d8")), ceil=("#f4f6f8", "flat", {}), dayk=.8, day=(.60, .72, .86)); wc = ["#4a6a8a", "#5a5a7a", "#3a7a8a"]
    r.box(-2.3, 1.45, 0, .10, 1.65, 2.3, "#5a6a78")
    for i in range(5): x = -2.28 + i * .745; [(r.box(x, x + .735, .10 + j * .90, .10 + j * .90 + .88, 1.66, 2.3, "#e8ecf0"), r.pic(sp_washer(84, "#f2f4f6" if j else "#e4f0f6", wc[(i + j) % 3], (i + j) % 2), x + .012, .115 + j * .90, 1.645, w=.71)) for j in (0, 1)]
    r.box(-2.4, 1.5, 1.90, 2.30, 1.62, 2.3, "#2c6aa8"); r.pic(sp_sign("コインランドリー　24h", 360, 34, "#2c6aa8", "#ffffff", 330, sub=None, st=("#1a3e6a", 2)), -2.25, 1.92, 1.60, w=3.6)
    r.pic(vend_mini(rng), 1.62, 0, 1.9, h=1.78); r.box(1.6, 2.35, 0, 1.8, 1.92, 2.3, "#d8dce4"); c = Cv(30, 30, 40); c.f(E(15, 15, 14.5, 14.5), "#2c3a4a"); c.f(E(15, 15, 12.6, 12.6), "#ffffff"); [c.f(L([(15 + np.cos(a) * 10, 15 + np.sin(a) * 10), (15 + np.cos(a) * 12, 15 + np.sin(a) * 12)], 1), "#2c3a4a") for a in np.arange(12) * .5236]; c.f(L([(15, 15), (15, 6)], 1.4), "#22262e"); c.f(L([(15, 15), (21, 18)], 1.6), "#22262e"); r.pic(c, 1.82, 1.94, 2.28, w=.34)
    r.box(-1.5, .9, .40, .46, .72, 1.12, "#f2b84a"); r.box(-1.5, .9, .62, .86, 1.10, 1.14, "#f2b84a"); [r.box(x, x + .05, 0, .40, .78, 1.08, "#8a929e") for x in (-1.35, .75)]
    b = Cv(60, 46, 60); b.f(S((8, 14), (18, 4), (32, 8), (46, 3), (54, 14), (40, 22), (14, 22)), ["#ffffff", "#c8d4e4"]); b.f(S((20, 12), (30, 5), (40, 12), (34, 20), (22, 20)), ["#f2a0b0", "#c8607a"]); q = P((3, 16), (57, 16), (51, 45), (9, 45)); b.f(q, ["#58b0d8", "#2c7aa8"]); [b.f(R(x, 22, 4, 18, 2), "#1c5a84") for x in range(11, 50, 7)]; b.f(R(1, 14, 58, 5, 2), "#8ad0ee"); r.pic(b, -1.3, .46, .86, w=.52); r.pic(b, 1.25, 0, 1.0, w=.6)
    r.pic(sp_plant(0, rng, 60), -2.32, 0, .8, h=.9); r.side(sp_board(90, 70, "ご利用方法", [("洗濯 30分", "600"), ("乾燥 10分", "100")], 90, frame="#ffffff", bg="#f4f8fa", tc="#1e3a5a"), False, .5, 1.4, 1.15, 1.85); r.side(sp_frame(1, rng, 60, 50, 60, "#ffffff"), True, .6, 1.1, 1.15, 1.75)
    for x in (-1.3, .9): r.box(x - .75, x + .75, 2.35, 2.4, .95, 1.1, "#ffffff", e=1.6, sh=0); r.light(x, 2.3, 1.02, "#f4faff", 1.1, (.7, .03, .06))
    return r, dict(key=.50, warm=(.985, 1.0, 1.02))
def vend_mini(rng):
    c = Cv(72, 178, 100); c.f(R(0, 0, 72, 178, 2), ["#f4f6f8", "#d0d6de"]); c.f(R(4, 8, 64, 92, 2), ["#e8f6ff", "#c8dcec"]); cols = ["#1e7a42", "#2c7cd0", "#d8392c", "#f2c03a", "#3a2418", "#8a4cb8", "#f07a9a"]
    for j in range(3): [c.blit(can(20, "", cols[(i * 2 + j * 3) % 7], "#f4f0e8") if j else bottle(20, "茶", "#8cab3a", cols[(i + 1) % 7]), 7 + i * 10, 12 + j * 30, w=9, h=21) for i in range(6)]; c.f(R(4, 34 + j * 30, 64, 3), "#ffffff"); [c.f(R(8 + i * 10, 38 + j * 30, 7, 2.6, 1), ["#e0362e", "#2c7cd0"][i > 2]) for i in range(6)]
    c.f(R(4, 108, 40, 26, 2), "#2c6aa8"); c.text("のみもの", 24, 121, 9, "#ffffff", w=34); c.f(R(50, 108, 16, 30, 2), "#3a4250"); c.f(R(53, 112, 10, 4), "#5ad08a"); c.f(R(8, 144, 56, 22, 2), "#2a303a"); c.f(R(8, 144, 56, 3), "#8a94a2"); return c


def in_cloth(rng, w, h):
    r = Room(w, h, d=2.4, wall=("#e8e0d4", "flat", {}), side=("#d8cfc2", "flat", {}), floor=("#c8a070", "wood", dict(pl=.15)), ceil=("#f0ece4", "flat", {}), dayk=.65); pal = ["#c85a4a", "#e8dcc4", "#3a5a7a", "#e8b04a", "#5a7a5c", "#f2f0ea", "#8a5a7a", "#2c3440", "#d88aa0", "#8ab0c0"]
    r.box(-2.35, -.35, .1, 2.1, 2.3, 2.4, "#b8835a", "wood", dir=0, pl=.3); r.box(.35, 2.35, .1, 2.1, 2.3, 2.4, "#b8835a", "wood", dir=0, pl=.3)
    for x0, x1, k in ((-2.3, -.4, 0), (.4, 2.3, 3)):
        r.box(x0, x1, 1.88, 1.90, 2.0, 2.02, "#2a2624"); r.box(x0, x1, 2.02, 2.06, 1.9, 2.32, "#d8a878", "wood"); sh = [sp_shirt(pal[(i * 3 + k) % 10], rng, i % 3, 40, [0, 1, 0, 2][i % 4]) for i in range(8)]
        for i in range(11): x = x0 + .02 + i * (x1 - x0 - .42) / 10; r.pic(sh[i % 8], x, 1.05, 2.0 - i * .004, h=.86, tint=.92 + .12 * (i % 2))
        unit(r, x0 + .03, x1 - .03, [.28, .66], 1.95, .36, "#d8a878", top=1.0, sides=False); row3(r, [sp_fold(62, 4, rng, 60)], x0 + .06, x1 - .02, .28, 1.94, .30, rng, .04, .02); row3(r, [sp_fold(62, 3, rng, 60)], x0 + .06, x1 - .02, .66, 1.94, .24, rng, .04, .02); r.light((x0 + x1) / 2, 2.0, 1.85, "#ffe8c8", .35, (.8, .01, .03))
    m = Cv(60, 170, 90, "#8a5a34"); m.f(R(3, 3, 54, 164), ["#d8e2e6", "#b8c8cc", "#8a8e8c"]); m.f(R(3, 110, 54, 57), ["#b09068", "#8a6844"]); m.f(R(34, 30, 18, 50), "#c8a080", .7); m.f(P((3, 3), (30, 3), (3, 70)), "#ffffff", .32); r.pic(m, -.29, .18, 2.28, w=.58); r.pic(sp_sign("洋服と雑貨", 70, 14, "#3a3434", "#f6ead2", 80, "s"), -.33, 2.02, 2.26, w=.66)
    r.box(-.95, .95, 0, .66, .95, 1.5, "#b8835a", "wood", dir=0, pl=.32); [(r.box(x, x + .56, .10, .56, .93, .95, "#d8a878", "wood"), r.box(x + .2, x + .36, .42, .45, .915, .93, "#3a3028")) for x in (-.90, -.28, .34)]; r.box(-1.02, 1.02, .66, .72, .90, 1.55, "#d8a878", "wood"); row3(r, [sp_fold(66, 3, rng, 70)], -.95, .98, .72, 1.3, .24, rng, .06, .02); row3(r, [sp_fold(66, 2, rng, 70)], -.95, .55, .72, 1.0, .18, rng, .08, .02)
    bag_ = Cv(40, 40, 50); bag_.f(CL([(12, 18), (14, 5), (26, 5), (28, 18)], 2), "#6a3a20"); bag_.f(R(4, 16, 32, 22, 4), ["#d88a4a", "#8a4a22"]); bag_.f(R(4, 16, 32, 8, 3), "#e8a468"); bag_.f(R(18, 22, 4, 5, 1), "#f4d48a"); r.pic(bag_, .58, .72, 1.02, w=.34)
    for x, c1, k in ((-1.65, "#e8b04a", 2), (1.65, "#3a5a7a", 1)):      # 人台（只有躯干）
        t = Cv(56, 150, 80); t.f(R(26, 96, 4, 46), "#6a4428"); t.f(E(28, 144, 18, 4), "#4a2e1c"); t.f(R(24, 4, 8, 12, 2), "#e8d4b4"); t.f(E(28, 4, 5, 2.4), "#8a5a34"); g = sp_shirt(c1, rng, k, 70, 0, 0); t.blit(g, 1, 4, w=54, h=98); r.pic(t, x - .28, 0, .95, h=1.55)
    for x in (-1.75, -.6, .6, 1.75): r.box(x - .03, x + .03, 2.24, 2.36, 1.2, 1.28, "#22242a", sh=0); r.light(x, 2.18, 1.25, "#fff0d8", .95, (.06, .03, .06)); r.post.append((x, 2.22, 1.2, .07))
    r.pic(sp_plant(1, rng, 100, "#4a4a50"), -2.38, 0, .6, h=.78); r.side(sp_frame(0, rng, 60, 50, 60), True, .5, 1.1, 1.2, 1.9); r.side(sp_frame(2, rng, 60, 50, 60), False, .9, 1.5, 1.2, 1.9); return r, dict(key=.42)


def in_sweets(rng, w, h):
    r = Room(w, h, d=2.4, wall=("#f0dcc8", "flat", {}), side=("#d8b088", "wood", dict(dir=0, pl=.24)), floor=("#8a7a70", "tile", dict(s=.36, grout="#6a5c54")), ceil=("#d8b48a", "wood", dict(pl=.26)), dayk=.55)
    r.box(-2.4, 2.4, 2.1, 2.4, 2.1, 2.2, "#8a5632", "wood"); r.pic(sp_noren(230, 46, 0, "和菓子", 260, "#c24a6c", n=3), -.95, 1.60, 2.09, w=1.9); r.box(-1.05, 1.05, 0, 2.1, 2.36, 2.4, "#4a2e1e"); [r.box(x - .05, x + .05, 0, 2.1, 2.1, 2.2, "#8a5632", "wood", dir=0, pl=.4) for x in (-1.1, 1.1)]
    def bx(a, b, t): c = Cv(40, 28, 44); c.f(R(0, 0, 40, 28, 1), [mixc(a, "#ffffff", .2), a]); c.f(R(0, 0, 40, 28), a); [c.f(E(x, y, 3.6, 3.6), mixc(a, "#ffffff", .35)) for x, y in ((6, 6), (34, 22), (8, 23), (32, 6))]; c.f(R(13, 0, 14, 28), b); c.text(t, 20, 14, 9, "#3a2420", vert=len(t) > 1, f="s"); c.f(R(0, 0, 40, 1.4), "#ffffff", .5); return c
    bs = [bx("#c8445a", "#fff4e0", "桜餅"), bx("#3a6a5a", "#f6ecd0", "抹茶"), bx("#e8b4c0", "#ffffff", "花"), bx("#2c3a5a", "#f2d48a", "月"), bx("#e8c878", "#fff8e8", "栗")]
    for x0, x1 in ((-2.3, -1.25), (1.25, 2.3)): unit(r, x0, x1, [.95, 1.28, 1.61], 2.12, .24, "#c08a54", back="#e8ccaa", top=1.94); [row3(r, bs[j:] + bs[:j], x0 + .01, x1, y, 2.11, .25, rng, .015, .08) for j, y in enumerate((.95, 1.28, 1.61))]; r.light((x0 + x1) / 2, 1.9, 1.95, "#ffe2b8", .12, (.4, .01, .02))
    # 玻璃柜
    r.box(-2.0, 2.0, 0, .40, 1.02, 1.62, "#a86a3c", "wood", dir=0, pl=.2); r.box(-2.0, 2.0, .40, .98, 1.56, 1.62, "#fbf2e4"); r.box(-2.04, 2.04, .98, 1.03, .98, 1.66, "#e8bc88", "wood"); r.box(-2.0, 2.0, .68, .695, 1.10, 1.56, "#eef4f6"); [r.box(x - .012, x + .012, .40, .98, 1.02, 1.05, "#c8a070") for x in (-1.99, -.66, .66, 1.99)]
    def wg(k):
        c = Cv(64, 26, 70); c.f(P((4, 16), (60, 16), (63, 25), (1, 25)), ["#3a2420", "#6a3a2c"]); c.f(P((6, 17), (58, 17), (60, 23), (4, 23)), "#f6ecd8")
        for i in range(5):
            x = 10 + i * 11
            if k == 0: ball(c, x, 14, 5.2, 4.8, "#f2a8bc"); c.f(S((x - 5, 17), (x, 10), (x + 5, 17), (x, 20)), ["#7a9a4a", "#4a6a2c"])
            elif k == 1: [ball(c, x, 5 + j * 5, 3.2, 3, q) for j, q in enumerate(("#f2a8bc", "#fbf6ec", "#98b85a"))]; c.f(L([(x, 18), (x, 22)], .8), "#c8a068")
            elif k == 2: c.f(R(x - 4.6, 9, 9.2, 10, 1), ["#6a2a3a", "#3a141e"]); c.f(R(x - 4.6, 9, 9.2, 2, 1), "#b86a7a"); ball(c, x, 12, 1.5, 1.5, "#f4c84a")
            elif k == 3: c.f(E(x, 14, 5.4, 4.6), ["#f4c478", "#b86c2c"]); c.f(R(x - 5, 14, 10, 2), "#4a2018"); c.f(E(x - 1, 11.4, 2.4, 1), "#ffe8b8", .8)
            else: [c.f(E(x + np.cos(a) * 2.8, 13 + np.sin(a) * 2.4, 2.6, 2.2), ["#fbd0dc", "#ee90ac"]) for a in np.arange(5) * 1.257]; ball(c, x, 13, 1.3, 1.2, "#f4d04a", .3)
        return c
    row3(r, [wg(k) for k in (0, 2, 4, 1, 3)], -1.96, 1.98, .40, 1.15, .25, rng, .04, .02); row3(r, [wg(k) for k in (1, 3, 0, 4, 2)], -1.96, 1.98, .695, 1.15, .25, rng, .04, .02); [r.light(x, .95, 1.12, "#fff0d4", .13, (.6, .01, .02)) for x in (-1.2, 0, 1.2)]
    r.pic(bs[0], -1.8, 1.03, 1.3, w=.42); r.pic(bs[3], -1.3, 1.03, 1.3, w=.42); v = sp_flowers("#f4b0c4", rng, 60); r.pic(v, 1.35, 1.03, 1.35, h=.66); r.box(.55, .95, 1.03, 1.26, 1.32, 1.5, "#4a3a34"); r.pic(sp_strip("団子", px=24, red=1), -.6, 1.03, 1.2, h=.32); r.pic(sp_strip("大福", px=24, red=1), -.42, 1.03, 1.2, h=.32)
    for x in (-1.5, 0, 1.5):      # 纸灯
        k = Cv(60, 60, 60); k.f(R(3, 3, 54, 54, 3), ("r", [(0, "#fff8e0"), (1, "#f2cc90")])); [k.f(R(x_, 0, 2.4, 60), "#6a4428") for x_ in (0, 19, 38.6, 57.6)]; [k.f(R(0, y_, 60, 2.4), "#6a4428") for y_ in (0, 57.6)]; r.pic(k, x - .17, 1.99, 1.2, w=.34, e=1.0); r.box(x - .01, x + .01, 2.32, 2.4, 1.2, 1.22, "#2a1c14", sh=0); r.light(x, 1.9, 1.0, "#ffe0ac", .85, (.12, .1, .05)); r.post.append((x, 2.15, 1.2, .18))
    r.light(0, 2.3, 1.9, "#ffe8c8", .4, (1.5, .03, .1)); return r, dict(key=.40)


def in_record(rng, w, h):
    r = Room(w, h, d=2.4, wall=("#2e3a4c", "flat", {}), side=("#3a4a5e", "flat", {}), floor=("#6a4a38", "wood", dict(pl=.14)), ceil=("#2a2e38", "flat", {}), dayk=.42, day=(.52, .62, .84)); S_ = [sp_record(i, rng, 34) for i in range(18)]
    for j in range(3):
        y = .98 + j * .36; r.box(-2.3, .85, y - .03, y, 2.28, 2.4, "#b88454", "wood")
        for i in range(9): r.pic(S_[(i * 5 + j * 7) % 18], -2.26 + i * .345, y, 2.27, w=.31)
    r.light(-1.5, 2.25, 1.6, "#ffe4bc", .5, (.5, .02, .05)); r.light(0, 2.25, 1.6, "#ffe4bc", .5, (.5, .02, .05))
    ne = Cv(130, 60, 170); ne.text("レコード", 65, 20, 25, "#ff8ab4", w=112, st=("#ff3a78", 1.4)); ne.f(CL([(12, 38), (50, 43), (90, 37), (118, 42)], 2.2), "#8ae8ff"); ne.f(E(66, 52, 5, 5), "#ffe88a"); r.pic(ne, 1.0, 1.45, 2.36, w=1.28, e=2.2); r.light(1.64, 1.7, 2.15, "#ff5a94", .22, (.5, .1, .02)); r.post.append((1.64, 1.78, 2.3, .22))
    counter(r, .95, 2.4, 1.6, 2.1, .95, "#2c5a68", dir=0, pl=.18, top="#d8a268"); tt = Cv(46, 16, 60); tt.f(R(1, 7, 44, 8, 1), ["#c88a54", "#7a4c2a"]); tt.f(E(20, 6, 17, 3.6), "#1a1a20"); tt.f(E(20, 6, 6, 1.3), "#e84a3a"); tt.f(L([(40, 3), (30, 6)], 1.2), "#e4e8ee"); r.pic(tt, 1.05, .95, 1.7, w=.5); r.box(1.85, 2.2, .95, 1.32, 1.75, 2.0, "#23262e"); r.cyl(2.02, 1.745, .11, 1.0, 1.02, "#4a4e58")
    for q in (1.06, 1.20): pass
    for x in (-2.28, .55): sp = Cv(36, 90, 60, "#3a2a22"); wood(sp, 0, 0, 36, 90, "#6a4028", rng); [(sp.f(E(18, y, q, q), ("r", [(0, "#4a4e58"), (.3, "#1a1c22"), (.85, "#2c3038"), (1, "#8a929e")])), sp.f(E(18, y, q * .28, q * .28), "#6a707c")) for y, q in ((20, 8), (46, 13), (74, 13))]; r.box(x, x + .38, 0, .92, 1.75, 2.05, "#5a3a28") if x < 0 else None; r.pic(sp, x, 0, 1.74, w=.38) if x < 0 else None
    for k, (x0, x1) in enumerate(((-1.75, -.25), (-.1, 1.4))):      # 唱片箱
        r.box(x0, x1, .38, .78, .95, 1.5, "#c08a54", "wood"); r.box(x0 + .05, x1 - .05, 0, .38, 1.05, 1.45, "#4a3628"); r.box(x0 + .03, x1 - .03, .78, .785, .98, 1.47, "#2a1c14")
        for c_ in range(4):
            xx = x0 + .05 + c_ * (x1 - x0 - .06) / 4
            for q in range(5): r.pic(S_[(c_ * 4 + q * 3 + k * 5) % 18], xx, .56 + .0 * q, 1.42 - q * .09, w=.33, tint=.75 + .07 * q)
        r.box(x0 - .01, x1 + .01, .38, .70, .93, .95, "#d8a068", "wood")
    for x, t in ((-1.4, "新譜"), (.25, "中古")): r.pic(sp_sign(t, 30, 14, "#f2c03a", "#2a2420", 44), x, .42, .92, w=.4)
    r.side(sp_frame(1, rng, 80, 60, 80, "#16181e"), True, .5, 1.2, 1.0, 1.9); r.side(sp_frame(0, rng, 80, 60, 80, "#16181e"), False, .6, 1.3, 1.0, 1.9); r.pic(sp_plant(0, rng, 70), 1.48, 0, .8, h=.82)
    for x in (-1.85, -.55, .80): r.pend(x, 1.98, 1.15, "#e8a030", .95)
    return r, dict(key=.30, sat=1.14)


def in_office(rng, w, h):
    r = Room(w, h, d=2.4, wall=("#e8e6e0", "flat", {}), side=("#dcdad4", "flat", {}), floor=("#8a94a0", "tile", dict(s=.5, gap=.02, grout="#6a7480")), ceil=("#f2f2f0", "tile", dict(s=.6, gap=.02, grout="#c8c8c4")), dayk=.75, day=(.60, .70, .84)); bd = Cv(260, 110, 270, "#c8a070"); bd.f(R(3, 3, 254, 104), "#f0ead8")
    for j in range(3):      # 户型图墙
        for i in range(8):
            x, y = 7 + i * 31.4, 6 + j * 34; bd.f(R(x + .8, y + 1.2, 28, 31), "#8a7a60", .5, blur=.8); bd.f(R(x, y, 28, 31), "#ffffff"); bd.f(R(x, y, 28, 6), ["#e2523c", "#2c7ac0", "#3a9a5c", "#f2a82c"][(i + j) % 4]); bd.f(R(x + 3, y + 8.4, 22, 13.6), "#f2ecd8"); k = (i * 3 + j) % 4; [bd.f(L(q, 1), "#4a5462") for q in ([(x + 3, y + 8.4), (x + 25, y + 8.4), (x + 25, y + 22), (x + 3, y + 22), (x + 3, y + 8.4)], [(x + 10 + k * 2, y + 8.4), (x + 10 + k * 2, y + 22)], [(x + 10 + k * 2, y + 14), (x + 25, y + 14)])]; bd.f(R(x + 3.6, y + 9, 6 + k * 2, 12), "#bcd8e8"); bd.f(R(x + 3, y + 24, 12, 1.8), "#5a6472"); bd.text("%.1f万" % (5.8 + ((i * 7 + j * 5) % 9) * .7), x + 20, y + 26.6, 5.6, "#d2261e", w=13)
    r.pic(bd, -2.25, 1.0, 2.38, w=2.75); r.pic(sp_sign("お部屋さがし", 120, 18, "#2c7a5c", "#ffffff", 150), -1.75, 2.16, 2.36, w=1.75); wb = Cv(100, 70, 110, "#c8ccd2"); wb.f(R(2, 2, 96, 64), "#fbfcfc"); [wb.f(L([(8, 12 + i * 9), (8 + [40, 56, 30, 48, 36][i], 12 + i * 9)], 1.4), ["#2c4a8a", "#2c4a8a", "#d2362e", "#2c4a8a", "#3a8a4a"][i]) for i in range(5)]; wb.f(R(66, 12, 24, 20, 1), "#f6e04a"); wb.f(R(70, 40, 20, 18, 1), "#8ad0e8"); r.pic(wb, 1.0, 1.2, 2.38, w=1.1)
    for x in (.70, 1.15, 1.6, 2.02): r.box(x, x + .40, 0, .98, 2.0, 2.4, "#c4cad2"); [(r.box(x + .03, x + .37, .05 + j * .31, .05 + j * .31 + .28, 1.985, 2.0, "#d4dae0"), r.box(x + .14, x + .26, .2 + j * .31, .22 + j * .31, 1.97, 1.985, "#5a626e")) for j in range(3)]
    fl = Cv(80, 30, 80); [(fl.f(R(1 + i * 7.2, 1 + (i % 3), 6.4, 28), ["#2c5a9a", "#e2c04a", "#c84a3c", "#4a8a5c", "#f0f0ea"][i % 5]), fl.f(R(2 + i * 7.2, 6, 4.4, 8), "#ffffff", .9), fl.f(E(4.2 + i * 7.2, 22, 1.5, 1.5), "#3a4048")) for i in range(11)]; r.pic(fl, .72, .98, 2.05, w=.8); r.pic(sp_plant(0, rng, 60), 1.95, .98, 2.02, h=.5)
    for x in (-1.75, .1):      # 桌子 + 显示器 + 椅子
        r.box(x - .75, x + .75, .70, .74, 1.15, 1.85, "#f0ece4"); r.box(x - .73, x - .30, 0, .70, 1.2, 1.8, "#d8d4cc"); r.box(x + .66, x + .73, 0, .70, 1.2, 1.8, "#d8d4cc"); r.box(x - .25, x + .30, .86, 1.20, 1.55, 1.58, "#23262e"); r.box(x - .03, x + .07, .74, .88, 1.55, 1.6, "#3a3e48"); mo = Cv(50, 30, 60, ["#8ac4e8", "#dceef6"]); mo.f(R(3, 3, 18, 22), "#ffffff"); mo.f(R(24, 3, 23, 10), "#f2b04a"); mo.f(R(24, 16, 23, 9), "#ffffff"); r.pic(mo, x - .23, .88, 1.545, w=.51, e=.5); r.box(x + .4, x + .62, .74, .90, 1.3, 1.6, "#f4f4f0"); r.cyl(x - .55, 1.35, .04, .74, .86, "#e2523c")
        r.box(x - .24, x + .24, .42, .50, .62, 1.05, "#3a6a9a"); r.box(x - .22, x + .22, .52, .98, .58, .66, "#3a6a9a"); r.cyl(x, .84, .03, .06, .42, "#2a2e36"); r.cyl(x, .84, .22, 0, .05, "#2a2e36")
    r.pic(sp_plant(1, rng, 120, "#f4f4f0"), 1.22, 0, 1.0, h=1.1); r.side(sp_frame(1, rng, 80, 50, 70, "#ffffff"), True, .8, 1.4, 1.1, 1.9); r.side(sp_frame(0, rng, 80, 80, 60, "#ffffff"), False, .8, 1.6, 1.2, 1.8)
    for x in (-1.2, 1.2): r.box(x - .6, x + .6, 2.36, 2.4, 1.0, 1.25, "#ffffff", e=1.6, sh=0); r.light(x, 2.3, 1.12, "#fbfaf4", 1.1, (.55, .03, .1))
    return r, dict(key=.48, warm=(1.0, 1.0, 1.0))


# ================================================================ 收银台后墙、自动门里的便利店、窗里的房间
def in_register(rng, w, h):
    r = Room(w, h, w=3.3, d=1.6, cam=5.5, ey=1.35, wall=("#e8eaec", "flat", {}), floor=("#c8ccd2", "flat", {}), ceil=("#f4f6f8", "flat", {}), dayk=.8, day=(.66, .74, .84)); pc = Cv(150, 60, 190, "#3a4250"); cols = ["#e8e4d8", "#2c5a9a", "#c8382c", "#3a8a5c", "#e8b83a", "#6a4a8a", "#1e2430", "#e88a3c", "#7ab8d0"]
    for j in range(4):      # 小盒子架（抽象小包装，编号牌）
        y = 2 + j * 14.4; pc.f(R(1, y, 148, 13), ["#22283a", "#4a5262"])
        for i in range(18): c_ = cols[(i // 2 * 4 + j * 5) % 9]; x = 2 + i * 8.15; pc.f(R(x, y + 1, 7.3, 10.4, .5), [mixc(c_, "#ffffff", .2), c_]); pc.f(R(x + 1, y + 4, 5.3, 3.6), mixc(c_, "#ffffff", .75) if c3(c_).mean() < .75 else "#c8382c"); pc.f(R(x, y + 1, .9, 10.4), "#ffffff", .5)
        pc.f(R(1, y + 11.4, 148, 2.6), "#f4f6f8"); [pc.f(R(3 + i * 8.15, y + 11.7, 4.4, 2), "#ffe04a") for i in range(18)]
    r.box(-1.62, .50, 1.36, 2.2, 1.42, 1.6, "#2c3442"); r.pic(pc, -1.59, 1.38, 1.40, w=2.06); r.box(-1.64, .52, 2.12, 2.2, 1.28, 1.6, "#2455b8"); r.light(-.5, 2.1, 1.28, "#f4faff", .30, (.9, .01, .02))
    r.box(-1.65, 1.65, 0, .88, 1.05, 1.6, "#d8dce2"); r.box(-1.65, 1.65, .88, .92, 1.02, 1.6, "#f4f6f8")
    for x in (.62, 1.14):      # 微波炉两台上下叠
        for j in range(2): y = .92 + j * .34; r.box(x, x + .48, y, y + .32, 1.12, 1.55, "#3a3e48"); m = Cv(48, 32, 70, "#2a2d36"); m.f(R(2, 3, 32, 26, 2), ["#14161c", "#3a3230"]); m.glow(18, 18, 18, 14, "#ffb45a", .55 if j else .2); m.f(R(36, 4, 10, 6, 1), "#0e1a20"); m.text("0:30" if j else "", 41, 7, 4.4, "#5ae0a0") if j else None; [m.f(E(38.6 + (q % 2) * 5, 15 + (q // 2) * 4.6, 1.7, 1.5), "#8a929e") for q in range(6)]; m.f(R(33, 5, 1.4, 22), "#c8ccd4"); r.pic(m, x, y, 1.11, w=.48)
    pb = Cv(100, 40, 130, "#2455b8"); pb.f(R(0, 0, 50, 40), "#f2c42c"); pb.text("コーヒー", 25, 13, 12, "#4a2414", w=42); pb.text("100円", 25, 28, 14, "#d2261e", w=42); pb.text("お会計", 75, 20, 16, "#ffffff", w=40); r.pic(pb, .58, 1.72, 1.45, w=1.04); r.box(.56, 1.64, 1.70, 2.16, 1.46, 1.6, "#e0e4ea")
    cm = Cv(34, 46, 60, ["#4a4e5a", "#23262e"]); cm.f(R(3, 3, 28, 14, 1), "#101418"); cm.f(R(5, 5, 14, 10), ["#d88a4a", "#5a2c18"]); cm.f(R(10, 22, 14, 3), "#8a929e"); cm.f(R(12, 32, 9, 10, 1), "#ffffff"); cm.f(R(12, 35, 9, 4), "#c8382c"); cm.f(R(4, 42, 26, 3), "#8a929e"); r.box(-1.55, -1.15, .92, 1.34, 1.15, 1.5, "#2a2d36"); r.pic(cm, -1.55, .92, 1.14, h=.42); row3(r, [sp_cups(24, "#ffffff"), sp_cups(24, "#c8845a")], -1.08, -.55, .92, 1.15, .28, rng, .03)
    pf = Cv(60, 30, 70, "#f4f6f8"); [pf.f(R(2 + i * 11.4, 3, 10, 25, 1), [["#e2523c", "#f2b03a", "#3a8ac0", "#5aa05c", "#e88aa4"][i], mulc(["#e2523c", "#f2b03a", "#3a8ac0", "#5aa05c", "#e88aa4"][i], .8)]) for i in range(5)]; r.pic(pf, -.48, .92, 1.2, w=.6)
    r.box(-1.65, 1.65, 0, .80, .15, .60, "#f0f2f4"); r.box(-1.65, 1.65, .46, .56, .14, .15, "#2455b8"); r.box(-1.65, 1.65, .36, .41, .14, .15, "#f2c42c"); r.box(-1.65, 1.65, .80, .84, .12, .64, "#fafafa")
    for x in (-.75, .75):
        r.box(x - .22, x + .22, .84, .93, .28, .56, "#3a404c"); r.box(x - .20, x + .20, .97, 1.23, .42, .45, "#23262e"); r.box(x - .03, x + .03, .9, 1.0, .44, .47, "#23262e"); s = Cv(40, 26, 60, ["#dceaf4", "#b8d0e4"]); [s.f(R(2 + (q % 4) * 9.4, 10 + (q // 4) * 7.6, 8, 6, 1), ["#f2b03a", "#5aa0d8", "#e2624a", "#6ab87a"][q % 4]) for q in range(8)]; s.f(R(2, 2, 36, 6), "#2455b8"); r.pic(s, x - .19, .975, .415, w=.38, e=.5); r.box(x + .28, x + .42, .84, .98, .34, .46, "#e8eaee"); r.box(x - .50, x - .30, .84, .86, .3, .5, "#c8382c")
    r.box(-.22, .22, .84, 1.14, .26, .56, "#e8e0d4"); r.pic(a_hotcase(rng, 90), -.21, .84, .255, w=.42, e=.25)
    r.box(-1.3, 1.3, 2.17, 2.2, .7, .9, "#ffffff", e=1.4, sh=0); r.light(0, 2.12, .8, "#fbfdff", 1.5, (1.2, .02, .1)); return r, dict(key=.50, warm=(1.0, 1.0, 1.0))


def in_door_auto(rng, w, h):
    r = Room(w, h, w=3.6, d=5.0, cam=4.2, ey=1.4, wall=("#dfe4ea", "flat", {}), floor=("#f2f4f4", "checker", dict(s=.5, col2="#88aed0")), ceil=("#f2f4f6", "tile", dict(s=.6, gap=.03, grout="#c8ccd2")), dayk=.8, day=(.64, .74, .86))
    r.mats[r.sh[2]]["col"] = "#dfe4ea"; cl = [a_cooler(i, rng, 120) for i in range(4)]; [r.pic(cl[i], -1.75 + i * .88, .05, 4.95, w=.86, e=.35) for i in range(4)]; r.box(-1.8, 1.8, 1.8, 2.4, 4.8, 5.0, "#2455b8"); r.pic(sp_sign("DRINK　ドリンク", 200, 18, "#2455b8", "#ffffff", 120), -1.2, 1.95, 4.79, w=2.4)
    K = ["cup", "snack", "choco", "bottle", "can", "daily", "bread", "candy"]; SH = {k: a_shelf(k, rng, 170) for k in K}
    for x0, x1, z0, z1, n in ((-.62, .62, 1.6, 2.0, 4), (-.62, .62, 3.2, 3.6, 4)):
        r.box(x0, x1, 0, 1.32, z0 + .1, z1, "#c8ced8"); r.box(x0 - .02, x1 + .02, 1.32, 1.36, z0 - .02, z1, "#f4f6f8"); [r.pic(SH[K[(j * 3 + int(z0)) % 8]], x0, .04 + j * .315, z0, w=x1 - x0, e=.06) for j in range(4)]
    for sd in (True, False): [r.side(SH[K[(j * 3 + q * 2 + sd) % 8]], sd, .9 + q * 1.3, 2.15 + q * 1.3, .08 + j * .36, .08 + j * .36 + .33, e=.06, off=.03) for j in range(5) for q in range(3)]; x = -1.8 if sd else 1.78; r.box(min(x, x + .02), max(x, x + .02), 1.9, 2.2, .8, 4.8, "#2455b8" if sd else "#f2b42c")
    for x in (-.9, .9): [r.box(x - .09, x + .09, 2.36, 2.4, z, z + .9, "#ffffff", e=1.5, sh=0) for z in (.5, 1.9, 3.3)]; [r.light(x, 2.3, z, "#fafdff", .85, (.06, .03, .4)) for z in (.95, 2.35, 3.75)]
    return r, dict(key=.52, warm=(1.0, 1.0, 1.01), bloom=.4)
def door_over(im, w, h):
    """自动门：两扇玻璃 + 深色铝框 + 蓝腰线 + 贴纸"""
    c = Cv(600, 400, w); c.rgb = cv2.resize(im, (c.w, c.h), interpolation=cv2.INTER_CUBIC).astype(F); c.a[:] = 1; c.f(R(0, 0, 600, 400), "#9fc4dc", .07); c.f(R(0, 0, 600, 46), (.40, .44, .55), .55, "m", 14)
    c.f(R(0, 196, 600, 30), "#1f47c4", .93); c.f(R(0, 234, 600, 10), "#1f47c4", .93); c.f(R(0, 196, 600, 2), "#6a8af0")
    [(c.f(R(x, 122, 92, 54, 5), "#2c9a5a"), c.f(R(x + 4, 126, 84, 46, 3), "#ffffff"), c.text("自動ドア", x + 46, 142, 21, "#1e7a44", w=74), c.text("AUTOMATIC", x + 46, 161, 11, "#1e7a44", w=64)) for x in (184, 324)]
    c.f(R(44, 112, 62, 70, 4), "#f2b42c"); c.text("24", 75, 138, 34, "#1c3a8a"); c.text("時間営業", 75, 166, 13, "#1c3a8a", w=54); c.f(E(524, 146, 30, 30), "#ffffff"); c.f(E(524, 146, 27, 27), "#e0362e"); c.f(E(524, 146, 20, 20), "#ffffff"); c.text("禁煙", 524, 146, 15, "#c8281e")
    for x, ww in ((0, 18), (284, 32), (582, 18)): c.f(R(x + 4, 0, ww, 400), "#0c1018", .45, blur=4); c.f(R(x, 0, ww, 400), ("h", [(0, "#6a7280"), (.12, "#3c424e"), (.5, "#2c313b"), (1, "#1c2028")]))
    c.f(R(299, 0, 2.4, 400), "#0a0c12"); c.f(R(301.4, 0, 1.6, 400), "#7a8494"); c.f(R(0, 0, 600, 20), ["#4a505e", "#242932"]); c.f(R(0, 19, 600, 2), "#0c0e14"); c.f(R(0, 372, 600, 28), ["#4a505e", "#20242d"]); c.f(R(0, 372, 600, 2), "#8a94a4"); c.f(R(268, 4, 64, 12, 5), "#12151b"); c.f(E(300, 10, 3, 3), "#e0362e"); return c.out(w, h)


def win_room(i, rng, w, h):
    K = dict(w=1.5, rw=2.5, rh=2.3, y0=.76, d=2.6, cam=5., ey=1.30, dayk=.35); o = dict(key=.24, contrast=.16)
    if i == 0:      # 书架 + 台灯
        r = Room(w, h, wall=("#b89a74", "flat", {}), floor=("#7a4e30", "wood", {}), ceil=("#b8a88c", "flat", {}), **K); c = Cv(150, 130, 220, "#2c1c14"); [(books(c, 2, 148, 24 + j * 25.5, 21, rng, .62), c.f(R(0, 24 + j * 25.5, 150, 3), ["#d8a06a", "#7a4a28"]), c.f(R(0, 1.5 + j * 25.5, 150, 4), (.4, .35, .4), .7, "m", 1.4)) for j in range(5)]; c.f(R(0, 0, 150, 2.5), "#c08a58"); [c.f(R(x, 0, 3, 130), "#9a6238") for x in (0, 74, 147)]; r.pic(c, -1.0, .72, 2.3, w=1.5); r.box(-1.0, .52, .66, .72, 2.26, 2.6, "#9a6238"); r.box(.50, .54, .7, 2.0, 2.28, 2.6, "#9a6238"); r.pic(sp_frame(0, rng, 50), .62, 1.35, 2.58, w=.34)
        r.box(-.3, 1.0, .62, .67, .8, 1.5, "#b87a48", "wood"); r.box(-.3, 1.0, 0, .62, 1.4, 1.5, "#6a4428"); lamp(r, .52, .67, 1.1, "#f2d49a"); r.box(-.16, .14, .67, .70, .95, 1.2, "#c84a3c"); r.box(-.14, .12, .70, .735, .96, 1.18, "#e8dcc0"); r.box(-.13, .13, .735, .765, .95, 1.19, "#3a5a7a"); r.cyl(.22, 1.0, .035, .67, .76, "#f4f0e8")
    elif i == 1:    # 厨房
        r = Room(w, h, wall=("#e8e4d8", "tile", dict(s=.12, grout="#b8b4a8")), side=("#e0d4bc", "flat", {}), floor=("#a08060", "wood", {}), ceil=("#e8e4d8", "flat", {}), **K); r.box(-1, 1, 0, .86, 1.95, 2.6, "#d8c4a0", "wood", dir=0, pl=.4); r.box(-1, 1, .86, .90, 1.92, 2.6, "#c8ccd0"); r.box(-1, -.28, 1.5, 2.0, 2.15, 2.6, "#c89a68", "wood", dir=0, pl=.36); r.box(-.22, .38, 1.55, 1.75, 2.0, 2.6, "#b8bec6"); r.box(-.10, .26, 1.75, 2.0, 2.2, 2.6, "#b8bec6"); r.cyl(-.02, 2.2, .13, .92, 1.10, "#d8503a"); r.cyl(-.02, 2.2, .135, 1.10, 1.12, "#f0806a"); r.cyl(.24, 2.25, .09, .92, 1.02, "#3a3e48"); r.box(.46, 1.0, 1.42, 1.45, 2.3, 2.6, "#c89a68", "wood"); row3(r, [jar(30, 2, rng, "塩"), jar(30, 11, rng, "豆"), sp_cups(20, "#e8b04a")], .48, 1.0, 1.45, 2.28, .24, rng, .02)
        t = Cv(60, 40, 60); [(t.f(L([(x, 0), (x, 8)], 1.2), "#c8ccd2"), t.f(R(x - 1.3, 6, 2.6, 20, 1), "#d8dce2"), t.f(E(x, 30, [5, 6, 4, 6][j], [6, 5, 7, 4][j]), ["#b8bec8", "#3a3e46", "#c88a4a", "#b8bec8"][j])) for j, x in enumerate((8, 22, 37, 51))]; r.pic(t, .42, 1.05, 2.3, w=.52); row3(r, [sp_sake("#7a3018", "#f4e2b0", t="醤"), sp_sake("#e8d88a", "#5a8a3a", t="油")], -.95, -.5, .9, 2.1, .28, rng, .02); r.pic(sp_plant(0, rng, 40), -.50, .9, 2.0, h=.34); r.light(.05, 1.5, 2.1, "#fff0d0", .35); r.pend(.1, 1.72, 1.3, "#e8e4dc", .9, r=.14); r.box(-1, -.45, 0, 1.62, 1.1, 1.7, "#dfe4e6"); r.box(-1, -.44, .9, .915, 1.09, 1.1, "#8a929a")
    elif i == 2:    # 绿植窗台
        r = Room(w, h, wall=("#c8d0bc", "flat", {}), floor=("#8a5a38", "wood", {}), ceil=("#c8ccc0", "flat", {}), **K); r.pic(sp_frame(2, rng, 50), -.62, 1.15, 2.58, w=.42); r.box(.15, .95, .9, .94, 2.3, 2.6, "#b07a48"); row3(r, [sp_bowls(20, "#c8a070"), sp_frame(1, rng, 24, 24, 30)], .2, .95, .94, 2.28, .26, rng, .06); r.box(-1.2, 1.2, .0, .80, .06, .46, "#e8e0d0"); r.box(-1.2, 1.2, .80, .84, .03, .5, "#d8a870", "wood")
        for x, k, hh, p in ((-.90, 1, .70, "#c8643c"), (-.50, 2, .50, "#f2efe8"), (-.22, 0, .74, "#4a7a8a"), (.22, 1, .50, "#e8b04a"), (.36, 2, .66, "#c8643c")): r.pic(sp_plant(k, rng, 80, p), x, .84, .22 + .05 * k, h=hh)
        c = Cv(60, 90, 60); [c.f(CL([(30, 14), (30 + d * .7, 36), (30 + d, 50 + (q * 17) % 36)], 1.2), "#4a7a3a") for q, d in enumerate(range(-22, 23, 6))]; [c.f(rot(S((x_, y_ - 6), (x_ - 4, y_), (x_, y_ + 5), (x_ + 4, y_)), rng.uniform(-1, 1)), ["#7ab850", "#4a8a3c", "#a0d070"][int(rng.integers(3))]) for x_, y_ in zip(rng.normal(30, 12, 64), 18 + np.abs(rng.normal(0, 26, 64)))]; c.f(L([(30, 0), (30, 12)], .8), "#d8d0c0"); c.f(P((18, 10), (42, 10), (38, 24), (22, 24)), ["#f2e8d8", "#b8a890"]); r.pic(c, .22, 1.64, .3, w=.42); r.pend(-.30, 1.86, 1.6, "#e8a860", .9, r=.16)
    elif i == 3:    # 晾着的衣服
        r = Room(w, h, wall=("#d0d4d8", "flat", {}), floor=("#a88458", "wood", {}), ceil=("#e0e0dc", "flat", {}), **K); r.box(-.9, .1, 0, .34, 1.8, 2.6, "#e8e4dc"); r.box(-.9, .1, .34, .46, 1.75, 2.6, "#7a9ab8"); r.box(-.86, -.45, .46, .56, 2.2, 2.55, "#f4f4f0"); r.box(.45, .98, 0, 1.5, 2.1, 2.6, "#b88450", "wood", dir=0, pl=.26); r.box(-1, 1, 1.80, 1.82, .55, .57, "#d8dce0")
        for x, cc, k, p in ((-.96, "#f2f2ee", 0, 0), (-.58, "#4a7ab0", 0, 1), (-.16, "#e88a8a", 1, 0), (.22, "#f2d06a", 0, 0), (.56, "#e8eef2", 2, 2)): r.pic(sp_shirt(cc, rng, k, 80, p), x, 1.02 + .05 * (k == 0), .55, h=.80)
        sk = Cv(60, 40, 60); sk.f(L([(2, 4), (58, 4)], 2), "#58b0d8"); [(sk.f(R(x, 4, 2, 5), "#e8a040"), sk.f(P((x - 3, 8), (x + 4, 8), (x + 4, 26), (x + 8, 32), (x + 5, 36), (x - 3, 30)), q)) for x, q in zip((7, 19, 31, 43, 52), ("#ffffff", "#ffffff", "#5a6a8a", "#5a6a8a", "#e88aa0"))]; r.pic(sk, -.28, .72, .5, w=.5); r.pend(0, 1.62, 1.7, "#f4f0e8", .95, "globe", r=.16)
    elif i == 4:    # 昏暗空屋：门缝漏光
        r = Room(w, h, wall=("#8a8c98", "flat", {}), floor=("#6a5444", "wood", {}), ceil=("#8a8c94", "flat", {}), **K); d = Cv(70, 190, 90, "#5a4638"); d.f(R(6, 6, 58, 184), ["#fff0c8", "#ffd48a"]); r.pic(d, .18, 0, 2.58, w=.70, e=.8); r.box(.24, .60, .0, 1.84, 2.50, 2.54, "#7a5a44"); r.light(.75, 1.2, 2.3, "#ffc880", .55, (.05, .6, .05)); r.box(-.95, -.35, 0, .42, 1.6, 2.1, "#a8845c"); r.box(-.95, -.35, .40, .44, 1.58, 2.12, "#c8a478"); r.box(-.85, -.50, .44, .72, 1.7, 2.0, "#b08c60"); r.box(-.2, .04, 0, .55, 2.2, 2.5, "#4a4e5a"); r.cyl(0, 1.6, .16, 1.94, 1.98, "#c8c8c8"); r.pic(sp_frame(0, rng, 40), -.8, 1.2, 2.58, w=.4); o.update(key=.17)
    else:           # 猫在窗台（背影）
        r = Room(w, h, wall=("#c8a888", "flat", {}), floor=("#7a5238", "wood", {}), ceil=("#c8bca8", "flat", {}), **K); r.box(-1.2, 1.2, 0, .80, .06, .5, "#e8dcc8"); r.box(-1.2, 1.2, .80, .84, .03, .54, "#e0b480", "wood"); r.box(-.9, .5, 0, .4, 1.7, 2.5, "#6a8a7c"); r.box(-.9, .5, .4, .84, 2.3, 2.5, "#6a8a7c"); r.box(-.95, -.75, 0, .58, 1.7, 2.5, "#5a7a6c"); r.box(.35, .55, 0, .58, 1.7, 2.5, "#5a7a6c"); r.box(.1, .42, .42, .76, 2.1, 2.3, "#e8b04a"); r.pic(sp_frame(1, rng, 50), .05, 1.35, 2.58, w=.5); r.box(.62, 1.1, 0, .66, 2.0, 2.4, "#8a5a38", "wood"); lamp(r, .86, .66, 2.1, "#ffe0a8", .5); unit(r, -1.2, -.55, [1.55, 1.85], 2.35, .24, "#a87044", sides=False, top=2.12); row3(r, [sp_frame(2, rng, 24, 24, 28), sp_plant(0, rng, 30), sp_cups(20, "#d8705a")], -1.18, -.55, 1.55, 2.33, .24, rng, .03)
        k = Cv(80, 110, 120); b = S((26, 106), (18, 84), (22, 58), (32, 42), (48, 42), (58, 58), (62, 84), (56, 106)); fu = ["#4a4650", "#2c2a34", "#1e1c26"]; k.f(CL([(56, 100), (74, 102), (77, 88), (70, 78)], 6.5), "#2c2a34"); k.f(b, fu); hd = S((24, 30), (28, 18), (40, 15), (52, 18), (56, 30), (50, 42), (40, 45), (30, 42)); k.f(P((25, 26), (25, 6), (37, 17)), "#34313c"); k.f(P((55, 26), (55, 6), (43, 17)), "#34313c"); k.f(P((28, 20), (27.5, 11), (33, 17)), "#8a6a70"); k.f(P((52, 20), (52.5, 11), (47, 17)), "#8a6a70"); k.f(hd, fu); k.f(CL([(20, 80), (24, 58), (33, 44)], 2.4), "#b89a80", .55, blur=.9, clip=b); k.f(CL([(26, 28), (30, 19), (40, 16)], 2), "#b89a80", .55, blur=.7, clip=hd); k.f(R(30, 41, 20, 4, 2), "#d2463a"); r.pic(k, -.52, .835, .26, h=.78); r.pic(sp_plant(0, rng, 70, "#d87a4a"), .12, .84, .24, h=.62); r.light(-.2, 1.9, 1.6, "#ffd8a0", .75, (.2, .05, .2))
    return r, o
def lamp(r, x, y, z, col="#f2d49a", p=.75):
    c = Cv(40, 56, 60); c.f(R(18.6, 26, 2.8, 24), "#8a6238"); c.f(E(20, 52, 10, 3), "#6a4628"); c.f(P((11, 3), (29, 3), (38, 29), (2, 29)), ("h", [(0, "#e8b868"), (.4, "#fff4d0"), (1, "#e0a850")])); c.f(R(2, 27.4, 36, 1.8), "#c88a48"); r.pic(c, x - .17, y, z, w=.34, e=1.1); r.light(x, y + .34, z - .12, "#ffc478", p, (.08, .06, .03)); r.post.append((x, y + .34, z, .15))


SPP = int(os.environ.get("GOODS_SPP", "64"))
def room_art(n, rng, w, h):
    if n.startswith("win_room"): r, o = win_room(int(n[-1]), rng, w, h)
    else: r, o = globals()["in_" + n.replace("shopwin_", "")](rng, w, h)
    im = r.render(SPP, **o)
    if n == "door_auto": return door_over(im, w, h)
    if n.startswith("win_room"): c = Cv(200, 200, w); c.rgb = cv2.resize(im, (c.w, c.h), interpolation=cv2.INTER_CUBIC).astype(F); c.a[:] = 1; return win_fin(c, .7).out(w, h)
    return im


# ================================================================ 排版 + 出图
LAYOUT = {
    "shopwin_ramen": (4, 4, 504, 252), "shopwin_cafe": (516, 4, 504, 252), "shopwin_bakery": (1028, 4, 504, 252), "shopwin_books": (1540, 4, 504, 252), "shopwin_florist": (4, 264, 504, 252), "shopwin_izakaya": (516, 264, 504, 252),
    "shopwin_barber": (1028, 264, 504, 252), "shopwin_laundry": (1540, 264, 504, 252), "shopwin_cloth": (4, 524, 504, 252), "shopwin_sweets": (4, 784, 504, 252), "shopwin_record": (4, 1044, 504, 252), "shopwin_office": (4, 1304, 504, 252),
    "shelf_cup": (4, 1564, 504, 126), "shelf_snack": (4, 1700, 504, 126), "shelf_choco": (4, 1836, 504, 126), "shelf_bottle": (516, 524, 504, 126), "shelf_can": (1028, 524, 504, 126), "shelf_daily": (1540, 524, 504, 126), "shelf_bread": (516, 660, 504, 126), "shelf_candy": (1028, 660, 504, 126),
    "books_row": (1540, 660, 504, 126), "bakery_tray": (516, 796, 504, 126), "plush_row": (1028, 796, 504, 126), "onigiri": (1540, 796, 384, 128), "cooler_0": (516, 1128, 168, 336), "cooler_1": (516, 1472, 168, 336), "cooler_2": (692, 1128, 168, 336), "cooler_3": (692, 1472, 168, 336),
    "crate_flower": (1204, 1424, 256, 128), "crate_fruit": (900, 932, 256, 128), "crate_veg": (868, 1680, 256, 128), "door_auto": (868, 1128, 324, 216), "door_home_0": (868, 1352, 160, 320), "door_home_1": (1036, 1352, 160, 320), "door_home_2": (1180, 1680, 160, 320), "door_home_3": (1200, 932, 160, 320),
    "door_slide_0": (1368, 932, 212, 212), "door_slide_1": (1588, 932, 212, 212), "door_slide_2": (1808, 932, 212, 212), "hotcase": (1348, 1560, 212, 212), "icebox": (1204, 1260, 312, 156), "magazine": (516, 1816, 324, 216), "register": (848, 1816, 324, 216), "shutter_art": (516, 932, 376, 188),
    "win_curtain_0": (1348, 1780, 168, 168), "win_curtain_1": (1524, 1780, 168, 168), "win_curtain_2": (1700, 1152, 168, 168), "win_curtain_3": (1524, 1152, 168, 168), "win_curtain_4": (1876, 1152, 168, 168), "win_curtain_5": (1524, 1328, 168, 168), "win_room_0": (1568, 1504, 168, 168), "win_room_1": (1700, 1328, 168, 168),
    "win_room_2": (1876, 1328, 168, 168), "win_room_3": (1744, 1504, 168, 168), "win_room_4": (1700, 1680, 168, 168), "win_room_5": (1876, 1680, 168, 168), "win_shoji": (1700, 1856, 168, 168), "win_frost": (1876, 1856, 168, 168)}


def draw(n):
    """画一张，返回 [h, w, 3] 0~1"""
    x, y, w, h = LAYOUT[n]; rng = np.random.default_rng(zlib.crc32(n.encode())); a, _, b = n.partition("_")
    if a == "shelf": c = a_shelf(b, rng, w)
    elif a == "cooler": c = a_cooler(int(b), rng, w)
    elif n.startswith("win_curtain"): c = a_curtain(int(n[-1]), rng, w)
    elif n.startswith("door_home"): c = a_door(int(n[-1]), rng, w)
    elif n.startswith("door_slide"): c = a_slide(int(n[-1]), rng, w)
    elif a == "crate": c = a_crate(b, rng, w)
    elif n in ("onigiri", "magazine", "books_row", "bakery_tray", "plush_row", "win_shoji", "win_frost", "hotcase", "icebox", "shutter_art"): c = dict(onigiri=a_onigiri, magazine=a_magazine, books_row=a_books_row, bakery_tray=a_tray, plush_row=a_plush, win_shoji=a_shoji, win_frost=a_frost, hotcase=a_hotcase, icebox=a_icebox, shutter_art=a_shutter)[n](rng, w)
    else: return room_art(n, rng, w, h)
    return c.out(w, h)


def job(n):
    t = time.time(); im = (np.clip(draw(n), 0, 1) * 255 + .5).astype(np.uint8); p = os.path.join(CACHE, n + ".png"); Image.fromarray(im).save(p + ".tmp.png"); os.replace(p + ".tmp.png", p); return n, time.time() - t


def compose():
    A = np.full((H, W, 3), 60, np.uint8); G = 4; tab = {}
    for n, (x, y, w, h) in LAYOUT.items():
        im = np.asarray(Image.open(os.path.join(CACHE, n + ".png")).convert("RGB")); y0, y1, x0, x1 = max(0, y - G), min(H, y + h + G), max(0, x - G), min(W, x + w + G); A[y0:y1, x0:x1] = im[np.clip(np.arange(y0, y1) - y, 0, h - 1)][:, np.clip(np.arange(x0, x1) - x, 0, w - 1)]; tab[n] = [x, y, w, h, W, H]      # 四周拉 4 像素边，缩小时不串色
    Image.fromarray(A).save(OUT + ".tmp", "WEBP", quality=93, method=6); os.replace(OUT + ".tmp", OUT); j = HERE + "/atlas_goods.json"; open(j + ".tmp", "w", encoding="utf-8").write("{\n" + ",\n".join('"%s": %s' % (k, json.dumps(v)) for k, v in tab.items()) + "\n}\n"); os.replace(j + ".tmp", j)


if __name__ == "__main__":
    from multiprocessing import Pool
    os.makedirs(CACHE, exist_ok=True); pre = sys.argv[1:]; todo = [n for n in LAYOUT if not pre or any(n.startswith(p) for p in pre) or not os.path.exists(os.path.join(CACHE, n + ".png"))]; todo.sort(key=lambda n: -(n.startswith("shopwin") * 3 + n.startswith("win_room") * 2))
    with Pool(min(5, len(todo))) as p:
        for n, t in p.imap_unordered(job, todo): print("%-16s %.1fs" % (n, t), flush=True)
    compose(); print("->", OUT, os.path.getsize(OUT) // 1024, "KB")
