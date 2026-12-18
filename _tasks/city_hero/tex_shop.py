#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""HR 精品街区店面室内贴图数组 hr_shop 生成（第三轮，SHOP；约定同 hr_trim 第 10 层，见 DESIGN.md §2）。

8 种店面，每层 = 1 个开间（约 4 m）× 1 个店面高；图片上沿 = 店面顶（门头框），A = 玻璃份量（框、踢脚 A = 0）：
  0 咖啡店   1 服装精品店   2 便利店   3 药妆店   4 居酒屋   5 手机数码店   6 书店   7 面包甜品店
着色器把 16~23 层映到 shop_tex 第 0~7 层（采样、玻璃、夜里发光同第 10 层：A 份量走店面发光 shop_glow）。

输出（content/map_shibuya/textures/）：
  hr_shop.png    PC   4096×2048，4×2 拼图，每层 1024²（第 k 层在第 k//4 行、第 k%4 列）
  hr_shop_s.png  手机 2048×1024，同版式，每层 512²
  *.png.import   2d_array_texture，Basis（compress/mode=4）+ 导入器 mipmap，slices 4×2
预览（_shots/preview/）：hr_shop_preview.jpg（8 层 + 标签）、hr_shop_street.jpg（8 家连排的街景小样：白天 / 夜里 / 远看）

画法：每层在 2048² 上程序绘制（2 倍超采样），INTER_AREA 缩到 1024²。二次元写实：干净的色块 + 柔和渐变 + 少量高光 / 投影，
远看靠大色块分得出是哪种店（咖啡店暖木色 + 吊灯、便利店白亮 + 彩色货架、药妆店黄红价签、居酒屋木格栅 + 红灯笼 + 暖帘 …）。
不画真实商标；字只有数字价签和很短的虚构词。

用法：
  python _tasks/city_hero/tex_shop.py              全部重画并出图、出预览
  python _tasks/city_hero/tex_shop.py --only 0,4   只重画这几层（其余层读临时缓存）
  python _tasks/city_hero/tex_shop.py --preview    只用缓存出预览图（不写贴图）
"""
import os
import sys
import math
import tempfile

import numpy as np
import cv2
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))  # 游戏源码
OUT = os.path.join(ROOT, 'content', 'map_shibuya', 'textures')
PREV = os.path.join(ROOT, '_shots', 'preview')
CACHE = os.path.join(tempfile.gettempdir(), 'hr_shop_cache')

W = 2048          # 工作分辨率（每层）
F = 1024          # 成品每层分辨率（PC）
FS = 512          # 手机每层分辨率
NAMES = ['cafe', 'boutique', 'konbini', 'drug', 'izakaya', 'mobile', 'books', 'bakery']
LABELS = ['0 cafe', '1 boutique', '2 convenience', '3 drugstore', '4 izakaya', '5 mobile', '6 books', '7 bakery']

_g = (np.arange(W, dtype=np.float32) + 0.5)
X, Y = np.meshgrid(_g, _g)

# 通用版式（占整格的比例）
HY = 0.10          # 门头框下沿
BY = 0.955         # 踢脚上沿
FW = 0.012         # 左右立框宽


# ---------------------------------------------------------------- 基础工具（照 tex_trim.py，拷一份免得跟着别人改）
def C(*v):
    return np.array(v, np.float32) / 255.0


def lerp(a, b, t):
    return a + (b - a) * t


def sm(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def cov1(x, a, b):
    return np.clip(x - a + 0.5, 0.0, 1.0) * np.clip(b - x + 0.5, 0.0, 1.0)


def blend(img, col, c):
    c = c[..., None]
    img *= (1.0 - c)
    img += np.asarray(col, np.float32) * c
    return img


def _box(img, x0, y0, x1, y1):
    h, w = img.shape[:2]
    ix0, ix1 = max(int(math.floor(x0)), 0), min(int(math.ceil(x1)), w)
    iy0, iy1 = max(int(math.floor(y0)), 0), min(int(math.ceil(y1)), h)
    xs = np.arange(ix0, ix1, dtype=np.float32) + 0.5
    ys = np.arange(iy0, iy1, dtype=np.float32) + 0.5
    c = cov1(ys, y0, y1)[:, None] * cov1(xs, x0, x1)[None, :]
    sub = (slice(iy0, iy1), slice(ix0, ix1))
    yy, xx = np.meshgrid(np.clip((ys - y0) / max(y1 - y0, 1e-6), 0, 1), np.clip((xs - x0) / max(x1 - x0, 1e-6), 0, 1), indexing='ij')
    return sub, c, yy, xx


def rect(img, x0, y0, x1, y1, col, op=1.0, al=None, av=None):
    """矩形（像素坐标，裁到图内）。col 可以是颜色或 f(yy, xx)→(n,m,3)，yy/xx 为 0~1 局部坐标。"""
    if x1 <= x0 or y1 <= y0:
        return
    sub, c, yy, xx = _box(img, x0, y0, x1, y1)
    if c.size == 0:
        return
    c = c * op
    cc = col(yy, xx) if callable(col) else np.asarray(col, np.float32)
    img[sub] = img[sub] * (1.0 - c[..., None]) + cc * c[..., None]
    if al is not None:
        al[sub] = al[sub] * (1.0 - c) + av * c


def rmul(img, x0, y0, x1, y1, f):
    if x1 <= x0 or y1 <= y0:
        return
    sub, c, yy, xx = _box(img, x0, y0, x1, y1)
    if c.size == 0:
        return
    ff = f(yy, xx) if callable(f) else f
    k = 1.0 + (ff - 1.0) * c
    img[sub] = img[sub] * k[..., None]


def disc(img, cx, cy, rx, ry, col, op=1.0, al=None, av=None, fn=None):
    h, w = img.shape[:2]
    ix0, ix1 = max(int(math.floor(cx - rx - 2)), 0), min(int(math.ceil(cx + rx + 2)), w)
    iy0, iy1 = max(int(math.floor(cy - ry - 2)), 0), min(int(math.ceil(cy + ry + 2)), h)
    if ix1 <= ix0 or iy1 <= iy0:
        return
    xs = np.arange(ix0, ix1, dtype=np.float32) + 0.5
    ys = np.arange(iy0, iy1, dtype=np.float32) + 0.5
    yy, xx = np.meshgrid(ys, xs, indexing='ij')
    nx = (xx - cx) / rx
    ny = (yy - cy) / ry
    d = np.sqrt(nx * nx + ny * ny)
    c = np.clip((1.0 - d) * min(rx, ry) + 0.5, 0.0, 1.0) * op
    sub = (slice(iy0, iy1), slice(ix0, ix1))
    cc = fn(nx, ny, d) if fn is not None else np.asarray(col, np.float32)
    img[sub] = img[sub] * (1.0 - c[..., None]) + cc * c[..., None]
    if al is not None:
        al[sub] = al[sub] * (1.0 - c) + av * c


def glow(img, cx, cy, rx, ry, col, k):
    """加法柔光（灯晕）：中心 k，往外平方衰减到 0。"""
    h, w = img.shape[:2]
    ix0, ix1 = max(int(cx - rx), 0), min(int(cx + rx) + 1, w)
    iy0, iy1 = max(int(cy - ry), 0), min(int(cy + ry) + 1, h)
    if ix1 <= ix0 or iy1 <= iy0:
        return
    xs = np.arange(ix0, ix1, dtype=np.float32) + 0.5
    ys = np.arange(iy0, iy1, dtype=np.float32) + 0.5
    yy, xx = np.meshgrid(ys, xs, indexing='ij')
    d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    f = np.clip(1.0 - d, 0.0, 1.0) ** 2 * k
    img[iy0:iy1, ix0:ix1] += np.asarray(col, np.float32) * f[..., None]


def vg(c0, c1, p=1.0):
    return lambda yy, xx: lerp(c0, c1, (yy ** p)[..., None]).astype(np.float32)


def hg(c0, c1):
    return lambda yy, xx: lerp(c0, c1, xx[..., None]).astype(np.float32)


def shade_box(c, top=1.18, bot=0.80, edge_px=6.0, h=100.0):
    """平涂块：上沿一道亮边、往下微暗、下沿一道暗边（二次元写实的体积感）。"""
    c = np.asarray(c, np.float32)
    e = edge_px / max(h, 1.0)

    def f(yy, xx):
        k = np.where(yy < e, top, np.where(yy > 1 - e, bot, 1.04 - 0.10 * yy))
        return (c * k[..., None]).astype(np.float32)
    return f


def box(img, x0, y0, x1, y1, c, top=1.18, bot=0.80, edge=6.0, al=None, av=None, op=1.0):
    rect(img, x0, y0, x1, y1, shade_box(c, top, bot, edge, y1 - y0), op, al, av)


def shadow_below(img, y, x0, x1, depth, k=0.30):
    rmul(img, x0, y, x1, y + depth, lambda yy, xx: 1.0 - k * (1.0 - yy) ** 1.6)


def shadow_right(img, x, y0, y1, depth, k=0.25):
    rmul(img, x, y0, x + depth, y1, lambda yy, xx: 1.0 - k * (1.0 - xx) ** 1.6)


def cvmask(fn):
    """在 uint8 遮罩上用 cv2 画（抗锯齿），返回 0~1 浮点遮罩。"""
    m = np.zeros((W, W), np.uint8)
    fn(m)
    return m.astype(np.float32) / 255.0


def text(img, s, x, y, scale, col, thick, font=cv2.FONT_HERSHEY_DUPLEX, op=1.0, center=False):
    if center:
        (tw, th), _ = cv2.getTextSize(s, font, scale, thick)
        x -= tw / 2
    m = cvmask(lambda m: cv2.putText(m, s, (int(x), int(y)), font, scale, 255, thick, cv2.LINE_AA))
    blend(img, col, m * op)


def blur_region(img, y0, y1, sigma):
    y0, y1 = int(y0), int(y1)
    img[y0:y1] = cv2.GaussianBlur(img[y0:y1], (0, 0), sigma)


def P(a):
    return a * W


def shadow_person(img, cx, top, sc, col, op=0.30, blur=9.0):
    """纸后坐着的人影（障子上的剪影）。"""
    def fn(m):
        c = int(cx)
        t = int(top)
        cv2.ellipse(m, (c, int(t + 46 * sc)), (int(36 * sc), int(44 * sc)), 0, 0, 360, 255, -1, cv2.LINE_AA)
        cv2.ellipse(m, (c, int(t + 150 * sc)), (int(92 * sc), int(56 * sc)), 0, 0, 360, 255, -1, cv2.LINE_AA)
        cv2.rectangle(m, (int(c - 84 * sc), int(t + 150 * sc)), (int(c + 84 * sc), int(t + 380 * sc)), 255, -1, cv2.LINE_AA)
    m = cv2.GaussianBlur(cvmask(fn), (0, 0), blur)
    blend(img, col, m * op)


def person(img, cx, top, sc, col, op=0.30, blur=5.0, seated=False):
    """店里的人：简化的上色小人（头发 / 脸 / 上衣 / 裤子），隔着玻璃略虚、略淡。col = 上衣色。"""
    c = float(cx)
    t = float(top)
    hair = C(58, 48, 46)
    skin = C(240, 206, 178)
    pants = C(56, 62, 80)
    lay = img.copy()
    # 腿
    if not seated:
        rect(lay, c - 58 * sc, t + 400 * sc, c - 6 * sc, t + 820 * sc, pants)
        rect(lay, c + 6 * sc, t + 400 * sc, c + 58 * sc, t + 820 * sc, pants * 0.85)
        rect(lay, c - 62 * sc, t + 800 * sc, c - 4 * sc, t + 830 * sc, C(240, 240, 236))
        rect(lay, c + 4 * sc, t + 800 * sc, c + 62 * sc, t + 830 * sc, C(240, 240, 236))
    # 上身（圆肩）+ 手臂
    yb = t + (380 if seated else 420) * sc
    disc(lay, c, t + 160 * sc, 80 * sc, 46 * sc, col)
    rect(lay, c - 80 * sc, t + 160 * sc, c + 80 * sc, yb, col)
    rect(lay, c - 98 * sc, t + 170 * sc, c - 74 * sc, t + 380 * sc, col * 0.86)
    rect(lay, c + 74 * sc, t + 170 * sc, c + 98 * sc, t + 380 * sc, col * 0.80)
    rect(lay, c + 20 * sc, t + 160 * sc, c + 80 * sc, yb, col * 0.86, 0.8)
    # 头：脸 + 头发
    rect(lay, c - 14 * sc, t + 90 * sc, c + 14 * sc, t + 124 * sc, skin * 0.9)
    disc(lay, c, t + 62 * sc, 36 * sc, 44 * sc, skin)
    disc(lay, c, t + 46 * sc, 40 * sc, 34 * sc, hair)
    rect(lay, c - 40 * sc, t + 40 * sc, c - 26 * sc, t + 90 * sc, hair)
    lay = cv2.GaussianBlur(lay, (0, 0), blur * 0.6)
    def fn(mm):
        ci = int(c)
        cv2.ellipse(mm, (ci, int(t + 60 * sc)), (int(42 * sc), int(50 * sc)), 0, 0, 360, 255, -1, cv2.LINE_AA)
        cv2.rectangle(mm, (int(c - 14 * sc), int(t + 90 * sc)), (int(c + 14 * sc), int(t + 124 * sc)), 255, -1, cv2.LINE_AA)
        cv2.ellipse(mm, (ci, int(t + 160 * sc)), (int(98 * sc), int(46 * sc)), 0, 0, 360, 255, -1, cv2.LINE_AA)
        cv2.rectangle(mm, (int(c - 98 * sc), int(t + 160 * sc)), (int(c + 98 * sc), int(yb)), 255, -1, cv2.LINE_AA)
        if not seated:
            cv2.rectangle(mm, (int(c - 62 * sc), int(t + 400 * sc)), (int(c + 62 * sc), int(t + 830 * sc)), 255, -1, cv2.LINE_AA)
    m = cv2.GaussianBlur(cvmask(fn), (0, 0), blur * 0.6)
    k = (m * op)[..., None]
    img[:] = img * (1 - k) + lay * k


# ---------------------------------------------------------------- 室内常用件
def ceiling_lights(img, y0, y1, kind, col=C(255, 253, 244), n=6, x0=0.0, x1=1.0):
    """天花：kind = tube 日光灯管横排 / down 筒灯 / panel 方灯板。透视：越往里（越靠下）越小越密。"""
    H = y1 - y0
    for r, gi in enumerate((0.22, 0.52, 0.76)):
        s = 1.0 - 0.28 * r
        yc = y0 + gi * H
        if kind == 'tube':
            th = max(6.0, 22.0 * s)
            for a, b in ((0.06, 0.44), (0.56, 0.94)):
                aa, bb = 0.5 + (a - 0.5) * (0.9 + 0.1 * s), 0.5 + (b - 0.5) * (0.9 + 0.1 * s)
                xa, xb = P(lerp(x0, x1, aa)), P(lerp(x0, x1, bb))
                rect(img, xa, yc - th / 2, xb, yc + th / 2, col)
                glow(img, (xa + xb) / 2, yc, (xb - xa) * 0.62, th * 3.2, C(255, 255, 250), 0.10 * s)
        elif kind == 'down':
            for i in range(n):
                cx = P(lerp(x0, x1, (i + 0.5) / n))
                disc(img, cx, yc, 30 * s + 6, 9 * s + 3, col)
                glow(img, cx, yc + 6, 90 * s, 40 * s, C(255, 244, 214), 0.10)
        elif kind == 'panel':
            for i in range(4):
                cx = P(lerp(x0, x1, (i + 0.5) / 4))
                w = 140 * (0.85 + 0.15 * s)
                rect(img, cx - w / 2, yc - 14 * s - 4, cx + w / 2, yc + 14 * s + 4, col)


def floor_planks(img, y0, y1, c, gap_col=None, n=7):
    """木地板：横向长板，越靠下（越近）板越宽；错缝竖线。"""
    rect(img, 0, y0, W, y1, vg(c * 0.92, c * 1.04))
    H = y1 - y0
    rng = np.random.default_rng(int(y0))
    ys = [y0 + H * (i / n) ** 1.35 for i in range(n + 1)]
    gc = gap_col if gap_col is not None else c * 0.70
    for i in range(1, n):
        rect(img, 0, ys[i] - 1.5, W, ys[i] + 1.5, gc, 0.8)
    for i in range(n):
        hgt = ys[i + 1] - ys[i]
        x = rng.uniform(0, 300)
        while x < W:
            rect(img, x - 1.2, ys[i], x + 1.2, ys[i + 1], gc, 0.6)
            rmul(img, x, ys[i], x + rng.uniform(260, 520), ys[i + 1], rng.uniform(0.95, 1.05))
            x += rng.uniform(300, 560) * (0.7 + 0.3 * hgt / max(H / n, 1))


def floor_tiles(img, y0, y1, c, line=None, n=5, nx=10):
    """瓷砖地：横缝越近越疏，竖缝向中间汇聚（轻透视）。"""
    rect(img, 0, y0, W, y1, vg(c * 0.95, c * 1.02))
    H = y1 - y0
    lc = line if line is not None else c * 0.84
    for i in range(1, n):
        yy = y0 + H * (i / n) ** 1.4
        rect(img, 0, yy - 1.2, W, yy + 1.2, lc, 0.9)
    # 竖缝：底部间距 W/nx，顶部收到 0.75 倍
    m = cvmask(lambda m: [cv2.line(m, (int(W / 2 + (k * W / nx - W / 2) * 0.75), int(y0)), (int(k * W / nx), int(y1)), 255, 2, cv2.LINE_AA) for k in range(-2, nx + 3)])
    blend(img, lc, m * 0.8)


def goods_row(img, x0, x1, yb, hmax, rng, palette, kind='mix', label=True, dense=1.0):
    """货架一层的货：bottle 瓶 / box 盒 / bag 袋 / book 书 / can 罐 / jar 罐子；mix 随机混。"""
    x = x0 + rng.uniform(2, 10)
    while x < x1 - 14:
        k = kind if kind != 'mix' else ('bottle', 'box', 'bag', 'box', 'can')[rng.integers(5)]
        c = palette[rng.integers(len(palette))] * rng.uniform(0.9, 1.04)
        if k == 'bottle':
            gw, gh = rng.uniform(24, 38) * dense, hmax * rng.uniform(0.72, 0.98)
        elif k == 'box':
            gw, gh = rng.uniform(46, 90) * dense, hmax * rng.uniform(0.55, 0.9)
        elif k == 'bag':
            gw, gh = rng.uniform(58, 86) * dense, hmax * rng.uniform(0.70, 0.95)
        elif k == 'can':
            gw, gh = rng.uniform(26, 34) * dense, hmax * rng.uniform(0.45, 0.6)
        elif k == 'jar':
            gw, gh = rng.uniform(40, 60) * dense, hmax * rng.uniform(0.5, 0.75)
        else:  # book
            gw, gh = rng.uniform(12, 30), hmax * rng.uniform(0.72, 0.98)
        if x + gw > x1:
            break
        if k == 'bottle':
            nk = gw * 0.35
            rect(img, x + gw * 0.5 - nk / 2, yb - gh, x + gw * 0.5 + nk / 2, yb - gh * 0.72, c)
            rect(img, x + gw * 0.5 - nk / 2 - 1, yb - gh - 6, x + gw * 0.5 + nk / 2 + 1, yb - gh + 6, C(250, 250, 250) if rng.random() < 0.5 else c * 0.6)
            rect(img, x, yb - gh * 0.75, x + gw - 4, yb, c)
            if label:
                rect(img, x + 2, yb - gh * 0.55, x + gw - 6, yb - gh * 0.30, C(252, 252, 248), 0.92)
            rect(img, x + 2, yb - gh * 0.74, x + 6, yb - 3, np.minimum(c * 1.35 + 0.08, 1.0), 0.8)
        elif k == 'book':
            rect(img, x, yb - gh, x + gw - 2, yb, c)
            rect(img, x + 2, yb - gh * 0.85, x + gw - 4, yb - gh * 0.80, np.minimum(c * 1.5 + 0.1, 1.0), 0.8)
            rect(img, x + 2, yb - gh * 0.25, x + gw - 4, yb - gh * 0.20, np.minimum(c * 1.5 + 0.1, 1.0), 0.6)
            rect(img, x + gw - 4, yb - gh, x + gw - 2, yb, c * 0.6)
        elif k == 'bag':
            disc(img, x + gw / 2, yb - gh + gw * 0.18, gw / 2 - 3, gw * 0.22, c)
            rect(img, x + 3, yb - gh + gw * 0.18, x + gw - 3, yb, c)
            disc(img, x + gw / 2, yb - gh * 0.5, gw * 0.24, gw * 0.24, np.minimum(c * 0.5 + 0.55, 1.0), 0.9)
            rect(img, x + 3, yb - gh + gw * 0.10, x + gw - 3, yb - gh + gw * 0.16, c * 0.7)
            rect(img, x + 3, yb - gh, x + 9, yb, np.minimum(c * 1.3 + 0.06, 1.0), 0.7)
        elif k == 'can':
            rect(img, x, yb - gh, x + gw - 3, yb, c)
            rect(img, x, yb - gh, x + gw - 3, yb - gh + 5, C(220, 222, 224))
            rect(img, x + 2, yb - gh * 0.6, x + gw - 5, yb - gh * 0.45, C(250, 250, 246), 0.85)
        elif k == 'jar':
            rect(img, x + 4, yb - gh, x + gw - 6, yb - gh + 10, C(80, 70, 60))
            rect(img, x, yb - gh + 10, x + gw - 2, yb, c)
            rect(img, x + 4, yb - gh * 0.6, x + gw - 6, yb - gh * 0.3, C(244, 236, 214), 0.9)
            rect(img, x + 2, yb - gh + 12, x + 7, yb - 3, C(255, 255, 255), 0.35)
        else:  # box
            rect(img, x, yb - gh, x + gw - 4, yb, c)
            rect(img, x, yb - gh, x + gw - 4, yb - gh + 5, np.minimum(c * 1.25 + 0.05, 1.0))
            rect(img, x + gw - 10, yb - gh, x + gw - 4, yb, c * 0.72)
            if label:
                rect(img, x + gw * 0.18, yb - gh * 0.62, x + gw * 0.70, yb - gh * 0.40, np.minimum(c * 0.4 + 0.6, 1.0), 0.9)
        x += gw + rng.uniform(0, 6) * dense
        if rng.random() < 0.05:
            x += rng.uniform(20, 50)


def shelf_board(img, x0, x1, yb, c=C(246, 244, 238), th=12, front=C(200, 196, 188), shade=60):
    rect(img, x0, yb, x1, yb + th, c)
    rect(img, x0, yb + th, x1, yb + th + 8, front)
    shadow_below(img, yb + th + 8, x0, x1, shade, 0.22)


def price_tags(img, x0, x1, y, col, w=44, h=18, step=90, rng=None, mark=None):
    x = x0 + 10
    while x + w < x1:
        rect(img, x, y, x + w, y + h, col)
        if mark is not None:
            rect(img, x + 6, y + 5, x + w * 0.7, y + h - 5, mark)
        x += step * (rng.uniform(0.8, 1.2) if rng is not None else 1.0)


def pendant(img, cx, ytop, ybot, shade_w, shade_h, shade_col, rim_col, light=C(255, 236, 190), k=0.55, cord=C(50, 46, 42)):
    rect(img, cx - 2, ytop, cx + 2, ybot, cord)
    # 灯罩：半椭圆穹顶 + 下沿
    def fn(m):
        cv2.ellipse(m, (int(cx), int(ybot + shade_h)), (int(shade_w / 2), int(shade_h)), 0, 180, 360, 255, -1, cv2.LINE_AA)
    mk = cvmask(fn)
    blend(img, shade_col, mk)
    # 穹顶左上高光
    def fn2(m):
        cv2.ellipse(m, (int(cx - shade_w * 0.18), int(ybot + shade_h * 0.75)), (int(shade_w * 0.12), int(shade_h * 0.45)), -30, 0, 360, 255, -1, cv2.LINE_AA)
    blend(img, np.minimum(shade_col * 1.6 + 0.12, 1.0), cvmask(fn2) * mk * 0.55)
    rect(img, cx - shade_w / 2, ybot + shade_h - 6, cx + shade_w / 2, ybot + shade_h + 2, rim_col)
    disc(img, cx, ybot + shade_h + 4, shade_w * 0.40, 9, light)
    glow(img, cx, ybot + shade_h + 30, shade_w * 1.5, shade_w * 1.2, light, k * 0.35)
    glow(img, cx, ybot + shade_h + 8, shade_w * 0.6, 40, C(255, 250, 230), k * 0.5)


def leaves(img, cx, cy, rx, ry, n, rng, cols, lw=(26, 60), lh=(10, 22)):
    for c in cols:
        def fn(m, c=c):
            for _ in range(n // len(cols)):
                a = rng.uniform(0, 2 * math.pi)
                r = math.sqrt(rng.random())
                px, py = cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r
                ang = rng.uniform(-80, 80) + (math.degrees(a) if rng.random() < 0.6 else 0)
                cv2.ellipse(m, (int(px), int(py)), (int(rng.uniform(*lw)), int(rng.uniform(*lh))), ang, 0, 360, 255, -1, cv2.LINE_AA)
        blend(img, c, cvmask(fn))


def glass_sheen(img, al, k=1.0):
    """玻璃面：上方一点天光、两道斜向柔光带（只在 A>0 的地方，淡）。"""
    u = X / W
    g = Y / W
    s1 = np.exp(-((u * 0.45 + g * 0.9 - 0.55) / 0.10) ** 2)
    s2 = np.exp(-((u * 0.45 + g * 0.9 - 0.82) / 0.035) ** 2)
    t = (0.05 + 0.06 * (1 - sm(HY, 0.45, g)) + 0.07 * s1 + 0.06 * s2) * k
    t = (t * np.clip(al, 0, 1)).astype(np.float32)
    blend(img, C(206, 222, 236), t)


def frames(img, al, hdr, frm, kick, trough=C(255, 238, 206), hdr_hi=1.25, transom=None, door=None, kick_col2=None):
    """门头框 + 左右立框 + 踢脚（A = 0）；transom = 上亮子横档 y 比例；door = (x0, x1) 中间门（两扇、竖把手）。"""
    hy, by, fw = P(HY), P(BY), P(FW)
    rect(img, 0, 0, W, hy, lambda yy, xx: (hdr * np.where(yy < 0.06, hdr_hi, 1.05 - 0.12 * yy)[..., None]).astype(np.float32), al=al, av=0.0)
    rect(img, 0, hy * 0.48 - 2, W, hy * 0.48 + 2, hdr * 0.72)
    rect(img, 0, hy * 0.48 + 2, W, hy * 0.48 + 5, np.minimum(hdr * 1.3 + 0.04, 1.0))
    rect(img, 0, hy - 20, W, hy - 9, trough, 0.95)                       # 灯槽
    rect(img, 0, hy - 9, W, hy, hdr * 0.62)
    shadow_below(img, hy, fw, W - fw, 30, 0.22)
    rect(img, 0, hy, fw, by, lambda yy, xx: (frm * np.where(xx < 0.25, 1.30, np.where(xx > 0.75, 0.66, 1.0))[..., None]).astype(np.float32), al=al, av=0.0)
    rect(img, W - fw, hy, W, by, lambda yy, xx: (frm * np.where(xx < 0.25, 1.30, np.where(xx > 0.75, 0.66, 1.0))[..., None]).astype(np.float32), al=al, av=0.0)
    shadow_right(img, fw, hy, by, 18, 0.18)
    if transom is not None:
        ty = P(transom)
        th = 0.011 * W
        rect(img, fw, ty, W - fw, ty + th, lambda yy, xx: (frm * np.where(yy < 0.25, 1.35, np.where(yy > 0.75, 0.66, 1.0))[..., None]).astype(np.float32), al=al, av=0.0)
        shadow_below(img, ty + th, fw, W - fw, 14, 0.15)
    if door is not None:
        d0, d1 = P(door[0]), P(door[1])
        dt = P(door[2]) if len(door) > 2 else P(transom if transom else HY)
        for xa in (d0, d1):
            rect(img, xa - 10, dt, xa + 10, by, lambda yy, xx: (frm * np.where(xx < 0.3, 1.30, np.where(xx > 0.7, 0.66, 1.0))[..., None]).astype(np.float32), al=al, av=0.0)
        cxm = (d0 + d1) / 2
        rect(img, cxm - 3, dt, cxm + 3, by, frm * 0.8, al=al, av=0.0)
        for hx in (cxm - 34, cxm + 26):
            rect(img, hx, P(0.52), hx + 8, P(0.76), C(214, 216, 220), al=al, av=0.0)
            rect(img, hx, P(0.52), hx + 3, P(0.76), C(250, 250, 252), al=al, av=0.0)
    kc2 = kick_col2 if kick_col2 is not None else kick * 0.8
    rect(img, 0, by, W, W, lambda yy, xx: lerp(kick * np.where(yy < 0.10, 1.35, 1.0)[..., None], kc2, yy[..., None]).astype(np.float32), al=al, av=0.0)


def glass_alpha():
    return (cov1(Y, P(HY), P(BY)) * cov1(X, P(FW), W - P(FW))).astype(np.float32)


# ---------------------------------------------------------------- 0 咖啡店：暖木、吊灯、菜单黑板、咖啡机、小圆桌、绿植
def S0():
    rng = np.random.default_rng(100)
    img = np.zeros((W, W, 3), np.float32)
    wall = C(240, 226, 202)
    rect(img, 0, 0, W, W, vg(wall * 1.02, wall * 0.93))
    # 天花：浅橡木格栅
    cy0, cy1 = P(HY), P(0.19)
    rect(img, 0, cy0, W, cy1, vg(C(214, 178, 132), C(196, 156, 110)))
    for i in range(9):
        yy = cy0 + (cy1 - cy0) * (i / 9) ** 1.25
        rect(img, 0, yy, W, yy + 3, C(150, 108, 70), 0.7)
    shadow_below(img, cy1, 0, W, 50, 0.20)
    # 后墙下半白色小砖
    ty0, ty1 = P(0.47), P(0.60)
    rect(img, 0, ty0, W, ty1, C(246, 244, 238))
    rows = 7
    for r in range(rows + 1):
        yy = ty0 + (ty1 - ty0) * r / rows
        rect(img, 0, yy - 1.5, W, yy + 1.5, C(196, 190, 180))
        if r < rows:
            off = 0 if r % 2 == 0 else 48
            for xx in np.arange(-off, W, 96):
                rect(img, xx - 1.5, yy, xx + 1.5, yy + (ty1 - ty0) / rows, C(196, 190, 180))
    # 菜单黑板（木框）
    bx0, by0, bx1, by1 = P(0.07), P(0.23), P(0.40), P(0.42)
    box(img, bx0 - 16, by0 - 16, bx1 + 16, by1 + 16, C(132, 92, 58))
    rect(img, bx0, by0, bx1, by1, vg(C(46, 52, 50), C(38, 42, 40)))
    shadow_below(img, by1 + 16, bx0 - 16, bx1 + 16, 30, 0.25)
    chalk = C(236, 236, 226)
    rect(img, bx0 + 40, by0 + 34, bx0 + 260, by0 + 46, chalk, 0.85)
    for i, yy in enumerate(np.linspace(by0 + 90, by1 - 40, 6)):
        w = rng.uniform(150, 300)
        rect(img, bx0 + 40, yy, bx0 + 40 + w, yy + 7, chalk, 0.75)
        rect(img, bx1 - 120, yy, bx1 - 50, yy + 7, C(250, 214, 120), 0.85)
        disc(img, bx0 + 26, yy + 4, 6, 6, (C(244, 160, 170), C(160, 220, 200), C(250, 214, 120))[i % 3], 0.9)
    # 粉笔画杯子
    cxp, cyp = bx1 - 150, by0 + 60
    m = cvmask(lambda m: (cv2.ellipse(m, (int(cxp), int(cyp)), (40, 12), 0, 0, 360, 255, 4, cv2.LINE_AA),
                          cv2.line(m, (int(cxp - 40), int(cyp)), (int(cxp - 30), int(cyp + 48)), 255, 4, cv2.LINE_AA),
                          cv2.line(m, (int(cxp + 40), int(cyp)), (int(cxp + 30), int(cyp + 48)), 255, 4, cv2.LINE_AA),
                          cv2.line(m, (int(cxp - 30), int(cyp + 48)), (int(cxp + 30), int(cyp + 48)), 255, 4, cv2.LINE_AA),
                          cv2.ellipse(m, (int(cxp + 46), int(cyp + 22)), (14, 14), 0, -90, 90, 255, 4, cv2.LINE_AA)))
    blend(img, chalk, m * 0.85)
    # 右边开放木搁板：杯子、豆袋、小绿植
    sx0, sx1 = P(0.54), P(0.95)
    for yb in (P(0.31), P(0.42)):
        x = sx0 + 20
        while x < sx1 - 60:
            r = rng.random()
            if r < 0.4:      # 白杯叠
                for j in range(int(rng.integers(1, 4))):
                    rect(img, x, yb - 34 * (j + 1), x + 50, yb - 34 * j - 3, C(250, 248, 242))
                    rect(img, x, yb - 34 * (j + 1), x + 50, yb - 34 * (j + 1) + 4, C(220, 214, 204))
                x += 70
            elif r < 0.65:   # 牛皮纸豆袋
                h = rng.uniform(70, 100)
                rect(img, x, yb - h, x + 56, yb, C(198, 160, 112))
                rect(img, x + 8, yb - h * 0.6, x + 48, yb - h * 0.35, C(250, 246, 236))
                rect(img, x, yb - h, x + 56, yb - h + 8, C(170, 132, 90))
                x += 74
            elif r < 0.85:   # 玻璃罐（咖啡豆）
                h = rng.uniform(60, 84)
                rect(img, x, yb - h, x + 46, yb, C(120, 82, 56))
                rect(img, x, yb - h, x + 46, yb - h + 10, C(70, 60, 52))
                rect(img, x + 4, yb - h + 14, x + 10, yb - 4, C(255, 255, 255), 0.35)
                x += 62
            else:            # 小绿植
                rect(img, x + 6, yb - 46, x + 50, yb, C(236, 232, 224))
                leaves(img, x + 28, yb - 72, 40, 32, 18, rng, [C(78, 138, 86), C(110, 168, 100)], (14, 26), (6, 12))
                x += 70
        rect(img, sx0, yb, sx1, yb + 16, lambda yy, xx: (C(160, 116, 74) * np.where(yy < 0.3, 1.2, 1.0)[..., None]).astype(np.float32))
        shadow_below(img, yb + 16, sx0, sx1, 40, 0.22)
    # 咖啡机（不锈钢）
    mx0, mx1 = P(0.60), P(0.80)
    box(img, mx0, P(0.485), mx1, P(0.60), C(210, 214, 218), 1.25, 0.72, 10)
    rect(img, mx0, P(0.485), mx1, P(0.505), C(120, 124, 130))
    for hx in (0.65, 0.75):
        rect(img, P(hx) - 18, P(0.54), P(hx) + 18, P(0.565), C(70, 72, 78))
        rect(img, P(hx) - 14, P(0.575), P(hx) + 14, P(0.60), C(250, 248, 242))
    for i in range(4):
        rect(img, mx0 + 30 + i * 60, P(0.485) - 34, mx0 + 74 + i * 60, P(0.485), C(250, 248, 242))
    disc(img, P(0.70), P(0.523), 16, 16, C(120, 220, 160))
    # 柜台里的店员（黑围裙）：先画，柜台挡住下半身
    person(img, P(0.38), P(0.40), 0.95, C(60, 60, 64), 0.85)
    # 柜台：石材台面 + 竖条橡木正面
    ct0, ct1 = P(0.60), P(0.81)
    rect(img, 0, ct0, W, ct0 + 22, vg(C(250, 248, 244), C(226, 222, 216)))
    rect(img, 0, ct0 + 22, W, ct1, vg(C(206, 160, 108), C(178, 132, 86)))
    for xx in np.arange(0, W, 44):
        rect(img, xx, ct0 + 22, xx + 3, ct1, C(140, 98, 62), 0.8)
        rect(img, xx + 3, ct0 + 22, xx + 7, ct1, C(226, 186, 138), 0.5)
    shadow_below(img, ct0 + 22, 0, W, 26, 0.25)
    # 台面上：玻璃罩蛋糕、收银
    disc(img, P(0.25), P(0.60) - 40, 66, 60, C(232, 240, 244), 0.45)
    rect(img, P(0.25) - 50, P(0.60) - 34, P(0.25) + 50, P(0.60) - 4, C(236, 206, 160))
    rect(img, P(0.25) - 50, P(0.60) - 34, P(0.25) + 50, P(0.60) - 26, C(250, 244, 234))
    rect(img, P(0.25) - 60, P(0.60) - 6, P(0.25) + 60, P(0.60), C(240, 240, 240))
    box(img, P(0.45), P(0.60) - 60, P(0.52), P(0.60), C(60, 62, 66))
    rect(img, P(0.455), P(0.60) - 54, P(0.515), P(0.60) - 26, C(150, 200, 230))
    # 吊灯 ×3
    for cx in (0.20, 0.50, 0.80):
        pendant(img, P(cx), P(0.19), P(0.30), 150, 60, C(58, 54, 50), C(214, 176, 100), k=0.6)
    blur_region(img, P(0.19), P(0.60), 1.6)          # 后墙略虚
    # 木地板
    floor_planks(img, P(0.81), P(BY), C(178, 132, 90))
    # 近窗：坐在桌后的客人、小圆桌 + 两杯、椅子
    person(img, P(0.20), P(0.56), 1.05, C(120, 156, 200), 0.85, seated=True)
    tx = P(0.22)
    disc(img, tx, P(0.755), 190, 20, C(122, 84, 54))
    rect(img, tx - 190, P(0.755), tx + 190, P(0.755) + 12, C(96, 64, 40))
    rect(img, tx - 10, P(0.765), tx + 10, P(0.93), C(60, 50, 44))
    disc(img, tx, P(0.94), 80, 12, C(60, 50, 44))
    for dx in (-70, 60):
        rect(img, tx + dx, P(0.755) - 40, tx + dx + 44, P(0.755) - 4, C(252, 250, 246))
        rect(img, tx + dx + 44, P(0.755) - 32, tx + dx + 56, P(0.755) - 16, C(252, 250, 246))
        rect(img, tx + dx, P(0.755) - 40, tx + dx + 44, P(0.755) - 34, C(140, 96, 60))
    # 椅子（曲木）
    cxh = P(0.41)
    m = cvmask(lambda m: (cv2.ellipse(m, (int(cxh), int(P(0.70))), (70, 70), 0, 180, 360, 255, 12, cv2.LINE_AA),
                          cv2.line(m, (int(cxh - 70), int(P(0.70))), (int(cxh - 70), int(P(0.80))), 255, 12, cv2.LINE_AA),
                          cv2.line(m, (int(cxh + 70), int(P(0.70))), (int(cxh + 70), int(P(0.80))), 255, 12, cv2.LINE_AA),
                          cv2.line(m, (int(cxh - 80), int(P(0.80))), (int(cxh + 80), int(P(0.80))), 255, 16, cv2.LINE_AA),
                          cv2.line(m, (int(cxh - 70), int(P(0.80))), (int(cxh - 80), int(P(0.94))), 255, 10, cv2.LINE_AA),
                          cv2.line(m, (int(cxh + 70), int(P(0.80))), (int(cxh + 80), int(P(0.94))), 255, 10, cv2.LINE_AA)))
    blend(img, C(70, 50, 36), m)
    # 落地绿植（右）
    px_ = P(0.88)
    rect(img, px_ - 70, P(0.85), px_ + 70, P(BY), vg(C(206, 124, 84), C(170, 96, 64)))
    rect(img, px_ - 78, P(0.85), px_ + 78, P(0.865), C(222, 140, 98))
    leaves(img, px_, P(0.70), 150, 170, 90, rng, [C(56, 112, 70), C(82, 146, 88), C(118, 176, 104)], (30, 70), (12, 26))
    al = glass_alpha()
    glass_sheen(img, al, 0.9)
    frames(img, al, C(96, 68, 46), C(90, 64, 44), C(120, 110, 100), trough=C(255, 226, 170))
    return img, al


# ---------------------------------------------------------------- 1 服装精品店：白墙、轨道射灯、挂衣杆、模特、折叠台
def S1():
    rng = np.random.default_rng(101)
    img = np.zeros((W, W, 3), np.float32)
    wall = C(238, 236, 232)
    rect(img, 0, 0, W, W, vg(wall, wall * 0.96))
    # 天花白 + 黑色轨道 + 射灯
    rect(img, 0, P(HY), W, P(0.17), vg(C(250, 250, 248), C(236, 236, 234)))
    rect(img, 0, P(0.125), W, P(0.125) + 8, C(40, 40, 44))
    for i in range(7):
        cx = P((i + 0.5) / 7)
        m = cvmask(lambda m, cx=cx: cv2.ellipse(m, (int(cx), int(P(0.125) + 34)), (18, 30), 20 if i % 2 else -20, 0, 360, 255, -1, cv2.LINE_AA))
        blend(img, C(36, 36, 40), m)
        disc(img, cx + (8 if i % 2 else -8), P(0.125) + 58, 12, 6, C(255, 250, 236))
        # 墙上扇形光斑
        glow(img, cx, P(0.30), 210, 260, C(255, 246, 226), 0.10)
    shadow_below(img, P(0.17), 0, W, 40, 0.10)
    # 左墙：挂衣杆 + 衣服
    rx0, rx1 = P(0.03), P(0.46)
    ry = P(0.27)
    rect(img, rx0, ry, rx1, ry + 10, C(196, 168, 110))
    rect(img, rx0, ry, rx0 + 8, ry + 60, C(196, 168, 110))
    rect(img, rx1 - 8, ry, rx1, ry + 60, C(196, 168, 110))
    cols = [C(232, 226, 214), C(52, 64, 98), C(210, 176, 140), C(200, 150, 150), C(118, 128, 96), C(246, 246, 244), C(60, 60, 64), C(170, 190, 210)]
    x = rx0 + 30
    while x < rx1 - 70:
        c = cols[rng.integers(len(cols))]
        w = rng.uniform(70, 110)
        L = P(rng.uniform(0.17, 0.27))
        m = cvmask(lambda m, x=x, w=w, L=L: (cv2.line(m, (int(x + w / 2), int(ry + 4)), (int(x + w / 2), int(ry + 24)), 255, 3, cv2.LINE_AA),
                                              cv2.fillConvexPoly(m, np.array([[x + w * 0.5 - 4, ry + 22], [x, ry + 48], [x - 4, ry + L], [x + w + 4, ry + L], [x + w, ry + 48], [x + w * 0.5 + 4, ry + 22]], np.int32), 255, cv2.LINE_AA)))
        blend(img, c, m)
        rmul(img, x + w * 0.7, ry + 40, x + w + 4, ry + L, 0.86)
        x += w * 0.55
    shadow_below(img, ry + P(0.27), rx0, rx1, 40, 0.10)
    # 右墙：格子柜 + 叠好的针织 + 包
    gx0, gx1 = P(0.60), P(0.97)
    rect(img, gx0, P(0.22), gx1, P(0.62), C(250, 248, 244))
    soft = [C(236, 226, 210), C(196, 206, 222), C(226, 196, 190), C(150, 160, 176), C(214, 204, 176), C(186, 200, 176)]
    for r, yb in enumerate((P(0.34), P(0.48), P(0.62))):
        for cc in range(3):
            c0 = gx0 + (gx1 - gx0) * cc / 3
            c1 = gx0 + (gx1 - gx0) * (cc + 1) / 3
            rect(img, c0 + 10, yb - P(0.13), c1 - 10, yb - 6, C(234, 230, 224))
            if r == 0 and cc != 1:
                m = cvmask(lambda m, c0=c0, c1=c1, yb=yb: (cv2.ellipse(m, (int((c0 + c1) / 2), int(yb - 110)), (40, 40), 0, 180, 360, 255, 8, cv2.LINE_AA),))
                blend(img, C(150, 110, 70), m)
                box(img, (c0 + c1) / 2 - 70, yb - 110, (c0 + c1) / 2 + 70, yb - 8, (C(176, 120, 80), C(40, 44, 52), C(226, 200, 170))[cc], 1.2, 0.8, 8)
            else:
                for j in range(int(rng.integers(3, 6))):
                    c = soft[rng.integers(len(soft))]
                    yt = yb - 8 - (j + 1) * 30
                    rect(img, c0 + 24, yt, c1 - 24, yt + 26, c)
                    rect(img, c0 + 24, yt + 22, c1 - 24, yt + 28, c * 0.78)
            rect(img, c0, yb - P(0.135), c0 + 8, yb, C(226, 222, 214))
        rect(img, gx0, yb - 6, gx1, yb + 4, C(214, 210, 202))
    blur_region(img, P(0.17), P(0.66), 1.4)
    # 地板：浅橡木
    floor_planks(img, P(0.77), P(BY), C(220, 196, 164), n=6)
    # 模特 ×2
    for (cx, dress, kind) in ((P(0.26), C(206, 162, 112), 'coat'), (P(0.53), C(58, 74, 118), 'dress')):
        body = C(236, 234, 230)
        top = P(0.30)
        disc(img, cx, top + 50, 40, 50, body)                                    # 头
        disc(img, cx - 12, top + 38, 14, 20, C(255, 255, 255), 0.5)
        rect(img, cx - 14, top + 96, cx + 14, top + 130, body * 0.9)            # 颈
        if kind == 'coat':
            pts = np.array([[cx - 80, top + 140], [cx + 80, top + 140], [cx + 110, P(0.70)], [cx - 110, P(0.70)]], np.int32)
        else:
            pts = np.array([[cx - 70, top + 140], [cx + 70, top + 140], [cx + 52, top + 300], [cx + 130, P(0.66)], [cx - 130, P(0.66)], [cx - 52, top + 300]], np.int32)
        m = cvmask(lambda m, pts=pts: cv2.fillPoly(m, [pts], 255, cv2.LINE_AA))
        blend(img, dress, m)
        # 衣服明暗：右侧暗、左侧亮
        mr = m * cov1(X, cx + 20, cx + 200)
        blend(img, dress * 0.72, mr * 0.6)
        ml = m * cov1(X, cx - 200, cx - 50)
        blend(img, np.minimum(dress * 1.25 + 0.04, 1.0), ml * 0.5)
        if kind == 'coat':
            rect(img, cx - 3, top + 150, cx + 3, P(0.70), dress * 0.6)
            for by_ in (0.44, 0.52, 0.60):
                disc(img, cx + 22, P(by_), 7, 7, C(90, 70, 50))
            rect(img, cx - 80, top + 140, cx + 80, top + 160, C(244, 240, 232))  # 围巾
            rect(img, cx - 40, top + 160, cx - 10, top + 290, C(244, 240, 232))
        # 腿 + 底座
        legs = P(0.66) if kind == 'dress' else P(0.70)
        rect(img, cx - 36, legs, cx - 10, P(0.90), body * 0.92)
        rect(img, cx + 10, legs, cx + 36, P(0.90), body * 0.86)
        rect(img, cx - 4, P(0.90), cx + 4, P(0.93), C(160, 160, 164))
        disc(img, cx, P(0.935), 90, 12, C(70, 70, 74))
        # 地面柔影
        rmul(img, cx - 140, P(0.925), cx + 140, P(0.95), lambda yy, xx: 1.0 - 0.25 * np.clip(1 - np.abs(xx - 0.5) * 2, 0, 1))
    # 折叠台（右前）
    t0, t1 = P(0.66), P(0.97)
    box(img, t0, P(0.70), t1, P(0.725), C(250, 250, 248), 1.1, 0.8, 4)
    rect(img, t0 + 20, P(0.725), t1 - 20, P(0.86), vg(C(214, 196, 170), C(196, 176, 150)))
    shadow_below(img, P(0.725), t0 + 20, t1 - 20, 24, 0.20)
    for j, xs in enumerate(np.linspace(t0 + 40, t1 - 170, 3)):
        for k in range(int(rng.integers(3, 5))):
            c = soft[(j * 2 + k) % len(soft)]
            yt = P(0.70) - (k + 1) * 26
            rect(img, xs, yt, xs + 130, yt + 22, c)
            rect(img, xs, yt + 19, xs + 130, yt + 24, c * 0.78)
    rect(img, t1 - 80, P(0.70) - 110, t1 - 50, P(0.70), C(220, 226, 230))      # 花瓶
    leaves(img, t1 - 65, P(0.70) - 140, 40, 40, 14, rng, [C(96, 140, 96)], (12, 22), (5, 9))
    al = glass_alpha()
    glass_sheen(img, al, 0.9)
    frames(img, al, C(214, 214, 216), C(190, 192, 196), C(176, 176, 178), trough=C(255, 250, 238), hdr_hi=1.10)
    return img, al


# ---------------------------------------------------------------- 2 便利店：白亮日光灯、彩色货架、冷柜、窗边杂志架、ATM
def S2():
    rng = np.random.default_rng(102)
    img = np.zeros((W, W, 3), np.float32)
    rect(img, 0, 0, W, W, vg(C(246, 248, 248), C(232, 236, 238)))
    rect(img, 0, P(HY), W, P(0.18), vg(C(250, 252, 252), C(238, 242, 244)))
    ceiling_lights(img, P(HY), P(0.18), 'tube', C(255, 255, 255))
    # 后墙色带（店内导视）
    rect(img, 0, P(0.18), W, P(0.215), C(30, 150, 186))
    rect(img, 0, P(0.215), W, P(0.225), C(150, 200, 70))
    # 冷柜（右）：玻璃门 + 亮着的饮料
    fx0, fx1 = P(0.55), P(0.99)
    rect(img, fx0, P(0.23), fx1, P(0.70), C(204, 208, 214))
    nd = 3
    drinks = [C(230, 70, 60), C(250, 250, 246), C(70, 140, 220), C(250, 200, 60), C(90, 180, 100), C(240, 130, 50), C(200, 60, 110), C(120, 200, 220)]
    for i in range(nd):
        d0 = fx0 + (fx1 - fx0) * i / nd + 10
        d1 = fx0 + (fx1 - fx0) * (i + 1) / nd - 10
        rect(img, d0, P(0.24), d1, P(0.69), vg(C(240, 248, 252), C(220, 232, 240)))
        for r, yb in enumerate(np.linspace(P(0.32), P(0.68), 5)):
            goods_row(img, d0 + 8, d1 - 8, yb, 74, rng, drinks, 'bottle' if r % 2 == 0 else 'can')
            rect(img, d0, yb, d1, yb + 6, C(250, 250, 250))
        rect(img, d0 - 6, P(0.24), d0, P(0.69), C(160, 166, 172))
        rect(img, d1 - 30, P(0.40), d1 - 22, P(0.55), C(150, 156, 162))           # 门把
        glow(img, (d0 + d1) / 2, P(0.25), (d1 - d0) * 0.6, 60, C(255, 255, 255), 0.25)
    # 左：货架（零食袋、杯面、盒子）
    snacks = [C(236, 64, 60), C(250, 196, 40), C(60, 150, 220), C(250, 130, 40), C(120, 196, 80), C(240, 240, 236), C(200, 70, 150), C(90, 80, 180)]
    gx0, gx1 = P(0.02), P(0.54)
    rect(img, gx0, P(0.25), gx1, P(0.69), C(236, 238, 240))
    for r, yb in enumerate(np.linspace(P(0.33), P(0.68), 5)):
        goods_row(img, gx0 + 8, gx1 - 8, yb - 2, 90, rng, snacks, ('bag', 'box', 'can', 'bag', 'box')[r])
        shelf_board(img, gx0, gx1, yb, th=8, front=C(250, 250, 250), shade=30)
        price_tags(img, gx0, gx1, yb + 2, C(255, 240, 90), 30, 10, 80, rng)
    blur_region(img, P(0.18), P(0.70), 1.3)
    floor_tiles(img, P(0.70), P(BY), C(236, 236, 232))
    # 店员 / 顾客人影
    person(img, P(0.48), P(0.40), 1.0, C(110, 150, 200), 0.75)
    # ATM（右前）
    ax0, ax1 = P(0.70), P(0.93)
    box(img, ax0, P(0.40), ax1, P(BY), C(220, 224, 228), 1.15, 0.85, 8)
    rect(img, ax0, P(0.40), ax1, P(0.445), C(30, 150, 186))
    rect(img, ax0 + 36, P(0.47), ax1 - 36, P(0.58), C(40, 46, 56))
    rect(img, ax0 + 46, P(0.48), ax1 - 46, P(0.57), vg(C(120, 200, 250), C(60, 140, 220)))
    rect(img, ax0 + 70, P(0.50), ax1 - 120, P(0.51), C(255, 255, 255), 0.9)
    rect(img, ax0 + 70, P(0.525), ax1 - 160, P(0.533), C(255, 255, 255), 0.7)
    rect(img, ax0 + 40, P(0.60), ax1 - 40, P(0.64), C(186, 190, 196))
    for i in range(4):
        for j in range(3):
            rect(img, ax0 + 90 + j * 60, P(0.605) + i * 18 - 6, ax0 + 130 + j * 60, P(0.605) + i * 18 + 6, C(250, 250, 250))
    rect(img, ax1 - 110, P(0.615), ax1 - 60, P(0.622), C(40, 40, 44))
    shadow_right(img, ax1, P(0.40), P(BY), 40, 0.20)
    # 窗边杂志架（左前，斜放三层）
    mx0, mx1 = P(0.03), P(0.64)
    rect(img, mx0, P(0.70), mx1, P(BY), C(210, 214, 218))
    cover = [C(240, 90, 120), C(70, 160, 230), C(250, 210, 60), C(250, 250, 248), C(120, 210, 160), C(240, 140, 60), C(160, 120, 220), C(40, 50, 70)]
    for r, yb in enumerate((P(0.785), P(0.865), P(0.945))):
        x = mx0 + 14
        while x < mx1 - 100:
            w, h = rng.uniform(96, 120), P(0.075)
            c = cover[rng.integers(len(cover))]
            rect(img, x, yb - h, x + w, yb, c)
            rect(img, x + 6, yb - h + 6, x + w - 6, yb - h + 22, C(255, 255, 255) if c[0] + c[1] + c[2] < 2.2 else C(220, 40, 60))
            disc(img, x + w * 0.55, yb - h * 0.42, w * 0.26, h * 0.26, lerp(c, C(250, 220, 200), 0.6))
            rect(img, x + 8, yb - 24, x + w * 0.6, yb - 14, C(255, 255, 255), 0.8)
            rmul(img, x, yb - h, x + w, yb, lambda yy, xx: 1.08 - 0.16 * yy)
            x += w + 8
        rect(img, mx0, yb, mx1, yb + 10, C(150, 156, 164))
    # 玻璃窗贴（左上小海报）
    al = glass_alpha()
    glass_sheen(img, al, 0.8)
    box(img, P(0.05), P(0.13), P(0.17), P(0.27), C(250, 140, 40), 1.1, 0.85, 4)
    disc(img, P(0.11), P(0.19), 52, 44, C(250, 214, 120))
    disc(img, P(0.11), P(0.19), 30, 26, C(214, 120, 50))
    rect(img, P(0.065), P(0.245), P(0.155), P(0.258), C(255, 255, 255))
    frames(img, al, C(246, 246, 244), C(214, 218, 222), C(196, 200, 204), trough=C(255, 255, 255), hdr_hi=1.02)
    # 门头框里两道色条（虚构连锁配色）
    rect(img, 0, P(HY) * 0.62, W, P(HY) * 0.72, C(30, 150, 186))
    rect(img, 0, P(HY) * 0.72, W, P(HY) * 0.78, C(150, 200, 70))
    return img, al


# ---------------------------------------------------------------- 3 药妆店：满墙货架、黄底红字价签、吊牌 POP、门口货筐
def S3():
    rng = np.random.default_rng(103)
    img = np.zeros((W, W, 3), np.float32)
    rect(img, 0, 0, W, W, vg(C(248, 248, 246), C(236, 236, 234)))
    rect(img, 0, P(HY), W, P(0.17), C(250, 250, 250))
    ceiling_lights(img, P(HY), P(0.17), 'tube', C(255, 255, 255))
    cos = [C(246, 150, 180), C(250, 250, 248), C(110, 170, 236), C(90, 200, 180), C(230, 90, 130), C(250, 214, 90), C(170, 140, 220),
           C(50, 100, 200), C(236, 70, 70), C(255, 255, 255), C(100, 190, 100), C(250, 150, 60)]
    sx0, sx1 = P(0.0), P(1.0)
    rect(img, sx0, P(0.17), sx1, P(0.66), C(236, 238, 238))
    rows = np.linspace(P(0.42), P(0.655), 3)
    for r, yb in enumerate(rows):
        goods_row(img, sx0 + 4, sx1 - 4, yb - 2, 92, rng, cos, ('bottle', 'box', 'mix')[r], dense=1.15)
        shelf_board(img, sx0, sx1, yb, th=8, front=C(252, 252, 250), shade=24)
        # 黄底价签（带红色数字块）
        x = sx0 + 20
        while x < sx1 - 90:
            rect(img, x, yb + 2, x + 84, yb + 28, C(255, 222, 40))
            rect(img, x + 8, yb + 8, x + 56, yb + 22, C(220, 30, 40))
            x += rng.uniform(100, 170)
    # 货架竖隔板
    for xx in np.arange(0, W + 1, W / 3):
        rect(img, xx - 8, P(0.32), xx + 8, P(0.66), C(222, 224, 226))
    blur_region(img, P(0.17), P(0.67), 1.0)
    # 上面两层货 + 顶上红色横幅
    for yb in (P(0.245), P(0.32)):
        goods_row(img, 0, W, yb - 2, 86, rng, cos, 'bottle' if yb < P(0.3) else 'box', dense=1.1)
        shelf_board(img, 0, W, yb, th=6, front=C(252, 252, 250), shade=20)
        x = 20
        while x < W - 90:
            rect(img, x, yb + 2, x + 70, yb + 22, C(255, 222, 40))
            rect(img, x + 8, yb + 7, x + 46, yb + 17, C(220, 30, 40))
            x += rng.uniform(110, 180)
    rect(img, P(0.0), P(0.165), P(1.0), P(0.19), C(226, 40, 50))
    for xx in np.arange(30, W, 230):
        rect(img, xx, P(0.171), xx + 130, P(0.184), C(255, 236, 90))
    # 吊牌 POP（黄底红字）
    for i, (cx, yy, w) in enumerate(((0.14, 0.20, 200), (0.47, 0.215, 240), (0.80, 0.20, 210))):
        cx, yy = P(cx), P(yy)
        rect(img, cx - 2, P(HY), cx + 2, yy - 40, C(120, 120, 120))
        box(img, cx - w / 2, yy - 40, cx + w / 2, yy + 40, C(255, 216, 30), 1.1, 0.85, 4)
        rect(img, cx - w / 2 + 8, yy - 32, cx + w / 2 - 8, yy - 20, C(230, 30, 40))
        text(img, ('298', '498', '980')[i], cx, yy + 30, 1.9, C(220, 24, 36), 6, cv2.FONT_HERSHEY_DUPLEX, center=True)
    # 门口：红色塑料货筐（堆满货）+ 黄色价牌，摆三台
    floor_tiles(img, P(0.66), P(BY), C(232, 232, 230))
    # 店员（白大褂，站在货架前）
    person(img, P(0.52), P(0.36), 1.0, C(244, 244, 240), 0.8)
    for i, (b0, b1) in enumerate(((0.03, 0.33), (0.36, 0.64), (0.67, 0.97))):
        b0, b1 = P(b0), P(b1)
        yt = P(0.80)
        # 堆起来的货（大盒子 / 瓶子）
        goods_row(img, b0 + 14, b1 - 14, yt + 10, 120, rng, cos, ('box', 'bottle', 'box')[i], dense=1.3)
        goods_row(img, b0 + 30, b1 - 30, yt + 40, 90, rng, cos, ('bottle', 'box', 'bottle')[i], dense=1.3)
        bc = (C(226, 50, 56), C(40, 120, 210), C(226, 50, 56))[i]
        box(img, b0, yt + 30, b1, P(0.91), bc, 1.25, 0.75, 8)
        for xx in np.arange(b0 + 24, b1 - 20, 44):                            # 筐上的镂空格
            rect(img, xx, yt + 56, xx + 24, P(0.89), bc * 0.72)
        rect(img, b0 + 10, P(0.91), b1 - 10, P(BY), C(170, 174, 180))          # 台车
        rmul(img, b0 + 10, P(0.94), b1 - 10, P(BY), 0.8)
        # 价牌
        pc = (b0 + b1) / 2
        rect(img, pc - 3, yt - 60, pc + 3, yt + 30, C(140, 140, 144))
        box(img, pc - 120, yt - 170, pc + 120, yt - 50, C(255, 220, 30), 1.1, 0.85, 4)
        rect(img, pc - 110, yt - 160, pc + 110, yt - 138, C(230, 30, 40))
        text(img, ('198', '298', '398')[i], pc, yt - 62, 2.2, C(220, 24, 36), 7, center=True)
    al = glass_alpha()
    glass_sheen(img, al, 0.7)
    frames(img, al, C(252, 214, 40), C(206, 208, 212), C(190, 192, 196), trough=C(255, 255, 250), hdr_hi=1.08)
    rect(img, 0, P(HY) * 0.70, W, P(HY) * 0.80, C(226, 40, 50))
    return img, al


# ---------------------------------------------------------------- 4 居酒屋：木格栅 + 透光纸、中间门洞 + 藏蓝暖帘、红灯笼、暖光
def S4():
    rng = np.random.default_rng(104)
    img = np.zeros((W, W, 3), np.float32)
    # 门洞里：暖黄屋内（吧台、酒瓶架、人）
    rect(img, 0, 0, W, W, vg(C(236, 190, 128), C(170, 118, 72)))
    d0, d1 = P(0.33), P(0.67)
    # 酒瓶架
    for yb in (P(0.40), P(0.50)):
        goods_row(img, d0, d1, yb, 90, rng, [C(70, 110, 70), C(120, 70, 40), C(240, 230, 210), C(40, 60, 90), C(160, 40, 40)], 'bottle', label=True)
        rect(img, d0, yb, d1, yb + 12, C(120, 80, 48))
    person(img, P(0.52), P(0.44), 0.95, C(52, 60, 90), 0.75)
    rect(img, d0, P(0.66), d1, P(0.69), C(214, 172, 120))                    # 吧台
    rect(img, d0, P(0.69), d1, P(0.86), vg(C(130, 88, 54), C(100, 66, 40)))
    blur_region(img, P(0.20), P(0.86), 1.4)
    # 门洞地面：石子 / 地砖
    floor_tiles(img, P(0.86), P(BY), C(150, 130, 110), C(110, 94, 80), n=3, nx=8)
    # 左右：透光纸（障子）+ 木格栅
    paper = C(252, 232, 190)
    for (a, b) in ((P(0.025), P(0.31)), (P(0.69), P(0.975))):
        rect(img, a, P(HY), b, P(0.84), vg(C(255, 238, 200), C(246, 214, 160)))
        # 纸上的木格（障子框，细）
        for yy in np.arange(P(HY) + 70, P(0.84), 150):
            rect(img, a, yy, b, yy + 5, C(170, 120, 74), 0.7)
        for xx in np.linspace(a, b, 4)[1:-1]:
            rect(img, xx - 2, P(HY), xx + 2, P(0.84), C(170, 120, 74), 0.7)
        # 纸后人影
        if a < W / 2:
            shadow_person(img, (a + b) / 2, P(0.38), 1.0, C(150, 100, 60), 0.30)
    al = glass_alpha()
    glass_sheen(img, al, 0.5)
    # 粗木格栅（外，A = 0）
    wood = C(122, 82, 50)
    for (a, b) in ((P(0.0), P(0.33)), (P(0.67), P(1.0))):
        xx = a + 16
        while xx < b - 10:
            rect(img, xx, P(HY), xx + 18, P(0.86), lambda yy, xq: (wood * np.where(xq < 0.25, 1.30, np.where(xq > 0.7, 0.68, 1.0))[..., None]).astype(np.float32), al=al, av=0.0)
            xx += 44
        for yy in (P(0.25), P(0.62)):
            rect(img, a, yy, b, yy + 20, shade_box(wood, 1.25, 0.7, 4, 20), al=al, av=0.0)
        # 格栅下：木腰板
        rect(img, a, P(0.84), b, P(BY), vg(C(110, 74, 46), C(86, 58, 36)), al=al, av=0.0)
        for xx in np.arange(a + 30, b, 90):
            rect(img, xx, P(0.84), xx + 3, P(BY), C(70, 46, 28), al=al, av=0.0)
    # 门框（粗木）
    for xa in (P(0.33), P(0.67)):
        rect(img, xa - 16, P(HY), xa + 16, P(BY), shade_box(C(104, 70, 42), 1.0, 1.0, 1, 100), al=al, av=0.0)
        rect(img, xa - 16, P(HY), xa - 10, P(BY), C(150, 106, 66), al=al, av=0.0)
    # 暖帘（藏蓝、四幅、白色抽象家纹圆）
    n0, n1, ny0, ny1 = P(0.345), P(0.655), P(HY), P(0.43)
    nav = C(38, 52, 96)
    for i in range(4):
        a = n0 + (n1 - n0) * i / 4 + 3
        b = n0 + (n1 - n0) * (i + 1) / 4 - 3
        rect(img, a, ny0, b, ny1 - (8 if i % 2 else 0), lambda yy, xx: (nav * (1.06 - 0.12 * yy[..., None]) * (0.96 + 0.08 * np.sin(xx[..., None] * 9.0))).astype(np.float32), al=al, av=0.25)
    rect(img, n0, ny0, n1, ny0 + 26, C(28, 38, 70), al=al, av=0.0)
    cxn, cyn = (n0 + n1) / 2, P(0.25)
    disc(img, cxn, cyn, 92, 92, C(244, 240, 230))
    disc(img, cxn, cyn, 70, 70, nav)
    m = cvmask(lambda m: (cv2.ellipse(m, (int(cxn - 30), int(cyn)), (34, 34), 0, 200, 340, 255, 12, cv2.LINE_AA),
                          cv2.ellipse(m, (int(cxn + 30), int(cyn)), (34, 34), 0, 20, 160, 255, 12, cv2.LINE_AA)))
    blend(img, C(244, 240, 230), m)
    for i in (1, 2, 3):                                                       # 暖帘之间的缝
        xx = n0 + (n1 - n0) * i / 4
        rect(img, xx - 3, ny0 + 26, xx + 3, ny1, C(40, 30, 24), 0.6)
    shadow_below(img, ny1, n0, n1, 40, 0.25)
    # 红灯笼 ×2（发光：A = 1）
    for cx in (P(0.165), P(0.835)):
        cy, rx, ry = P(0.30), 92, 128
        rect(img, cx - 2, P(HY), cx + 2, cy - ry, C(40, 30, 24), al=al, av=0.0)
        disc(img, cx, cy, rx, ry, None, al=al, av=1.0, fn=lambda nx, ny, d: lerp(C(250, 110, 70), C(196, 34, 30), np.clip(d, 0, 1)[..., None] ** 1.5).astype(np.float32))
        for k in np.linspace(-0.8, 0.8, 7):
            yy = cy + k * ry
            hw = rx * math.sqrt(max(1 - k * k, 0))
            rect(img, cx - hw, yy - 1.5, cx + hw, yy + 1.5, C(150, 30, 24), 0.55)
        rect(img, cx - 46, cy - ry - 6, cx + 46, cy - ry + 18, C(36, 30, 28), al=al, av=0.0)
        rect(img, cx - 46, cy + ry - 18, cx + 46, cy + ry + 6, C(36, 30, 28), al=al, av=0.0)
        # 抽象家纹：圆环 + 三个点（不成字）
        m = cvmask(lambda m, cx=cx, cy=cy: (cv2.circle(m, (int(cx), int(cy)), 40, 255, 9, cv2.LINE_AA),
                                            *[cv2.circle(m, (int(cx + 18 * math.cos(a)), int(cy + 18 * math.sin(a))), 9, 255, -1, cv2.LINE_AA) for a in (-1.57, 0.52, 2.62)]))
        blend(img, C(30, 24, 22), m * 0.85)
        glow(img, cx, cy, rx * 2.2, ry * 1.9, C(255, 120, 70), 0.18)
    frames(img, al, C(128, 90, 58), C(112, 78, 48), C(120, 110, 100), trough=C(255, 214, 150))
    return img, al


# ---------------------------------------------------------------- 5 手机数码店：白亮、方灯板、大屏、配件墙、白色展台 + 立着的手机
def S5():
    rng = np.random.default_rng(105)
    img = np.zeros((W, W, 3), np.float32)
    rect(img, 0, 0, W, W, vg(C(246, 248, 250), C(234, 238, 242)))
    rect(img, 0, P(HY), W, P(0.17), C(250, 252, 252))
    ceiling_lights(img, P(HY), P(0.17), 'panel', C(255, 255, 255))
    rect(img, 0, P(0.17), W, P(0.178), C(60, 140, 230))
    # 后墙大屏 ×3
    scr = [(0.04, 0.30, 0.20, 0.37, (C(70, 60, 200), C(60, 200, 230))), (0.34, 0.66, 0.19, 0.40, (C(250, 120, 140), C(250, 210, 120))),
           (0.70, 0.96, 0.20, 0.37, (C(40, 160, 140), C(170, 230, 120)))]
    for (a, b, c, d, (c0, c1)) in scr:
        a, b, c, d = P(a), P(b), P(c), P(d)
        rect(img, a - 8, c - 8, b + 8, d + 8, C(36, 38, 44))
        rect(img, a, c, b, d, lambda yy, xx, c0=c0, c1=c1: lerp(c0, c1, (0.6 * xx + 0.4 * yy)[..., None]).astype(np.float32))
        # 屏里的抽象画面：一个大圆 + 波浪
        disc(img, a + (b - a) * 0.68, c + (d - c) * 0.45, (d - c) * 0.30, (d - c) * 0.30, C(255, 255, 255), 0.55)
        m = cvmask(lambda m, a=a, b=b, c=c, d=d: cv2.polylines(m, [np.array([[a + t * (b - a), c + (d - c) * (0.75 + 0.08 * math.sin(t * 9))] for t in np.linspace(0, 1, 40)], np.int32)], False, 255, 8, cv2.LINE_AA))
        blend(img, C(255, 255, 255), m * 0.7)
        rect(img, a + 30, c + 30, a + (b - a) * 0.4, c + 48, C(255, 255, 255), 0.9)
        glow(img, (a + b) / 2, (c + d) / 2, (b - a) * 0.7, (d - c) * 0.9, (c0 + c1) * 0.5, 0.12)
    # 配件墙（洞洞板 + 彩色手机壳包装）
    pb0, pb1 = P(0.44), P(0.62)
    rect(img, 0, pb0, W, pb1, C(226, 230, 234))
    acc = [C(250, 120, 140), C(80, 170, 240), C(250, 210, 70), C(40, 44, 52), C(170, 120, 230), C(120, 210, 160), C(250, 250, 250), C(250, 150, 80)]
    for r in range(2):
        for xx in np.arange(30, W - 60, 74):
            c = acc[rng.integers(len(acc))]
            y0 = pb0 + 20 + r * P(0.09)
            rect(img, xx, y0, xx + 56, y0 + P(0.075), C(250, 250, 250))
            rect(img, xx + 8, y0 + 12, xx + 48, y0 + P(0.075) - 10, c)
            disc(img, xx + 28, y0 + 6, 6, 6, C(150, 150, 156))
    blur_region(img, P(0.17), P(0.63), 1.2)
    floor_tiles(img, P(0.64), P(BY), C(212, 216, 222), C(186, 192, 200), n=5, nx=8)
    person(img, P(0.80), P(0.40), 1.0, C(60, 130, 220), 0.8)
    # 展台 ×2（浅橡木台面 + 白台身 + 蓝色灯带）+ 立着的手机 / 平板
    for (a, b) in ((P(0.03), P(0.47)), (P(0.53), P(0.97))):
        ty = P(0.72)
        x = a + 26
        while x < b - 80:
            if rng.random() < 0.3:
                w, h = 170, 124
            else:
                w, h = 72, 150
            rect(img, x + w / 2 - 8, ty - 26, x + w / 2 + 8, ty, C(190, 194, 200))
            rect(img, x + w / 2 - 30, ty - 8, x + w / 2 + 30, ty, C(190, 194, 200))
            box(img, x, ty - 26 - h, x + w, ty - 26, C(30, 32, 38), 1.8, 0.8, 5)
            c0, c1 = scr[rng.integers(3)][4]
            rect(img, x + 6, ty - 20 - h, x + w - 6, ty - 32, lambda yy, xx, c0=c0, c1=c1: lerp(c0, c1, yy[..., None]).astype(np.float32))
            for k in range(3 if w < 100 else 4):                                # 屏上图标格
                rect(img, x + 14 + k * (w - 24) / (3 if w < 100 else 4), ty - h + 6, x + 14 + k * (w - 24) / (3 if w < 100 else 4) + 10, ty - h + 16, C(255, 255, 255), 0.8)
            rect(img, x + 6, ty - 20 - h, x + w * 0.4, ty - 32, C(255, 255, 255), 0.18)
            x += w + 30
        box(img, a, ty, b, ty + 28, C(222, 190, 146), 1.25, 0.78, 5)
        rect(img, a + 24, ty + 28, b - 24, P(0.90), vg(C(246, 248, 250), C(214, 218, 224)))
        rect(img, a + 24, ty + 28, b - 24, ty + 40, C(70, 150, 240))
        # 台身正面：浅色渐变展示板 + 白线（像宣传面板，不写字）
        rect(img, a + 60, ty + 80, b - 60, P(0.86), hg(C(214, 228, 250), C(232, 218, 246)))
        rect(img, a + 90, ty + 120, a + 90 + (b - a) * 0.35, ty + 134, C(255, 255, 255), 0.9)
        rect(img, a + 90, ty + 156, a + 90 + (b - a) * 0.22, ty + 166, C(255, 255, 255), 0.8)
        disc(img, b - 150, (ty + 80 + P(0.86)) / 2, 60, 60, C(255, 255, 255), 0.6)
        rect(img, b - 34, ty + 40, b - 24, P(0.90), C(190, 196, 204))
        shadow_below(img, ty + 40, a + 24, b - 24, 40, 0.22)
        rmul(img, a + 4, P(0.90), b - 4, P(0.93), lambda yy, xx: 1.0 - 0.25 * (1 - yy))
    al = glass_alpha()
    glass_sheen(img, al, 0.8)
    frames(img, al, C(232, 234, 238), C(200, 204, 210), C(190, 194, 198), trough=C(250, 252, 255), hdr_hi=1.06)
    rect(img, 0, P(HY) * 0.72, W, P(HY) * 0.78, C(60, 140, 230))
    return img, al


# ---------------------------------------------------------------- 6 书店：满墙木书架、暖光、平台 + 平放书、手写 POP、木梯
def S6():
    rng = np.random.default_rng(106)
    img = np.zeros((W, W, 3), np.float32)
    rect(img, 0, 0, W, W, vg(C(246, 234, 214), C(226, 208, 182)))
    rect(img, 0, P(HY), W, P(0.16), vg(C(206, 170, 124), C(186, 148, 104)))
    for i in range(6):
        yy = P(HY) + (P(0.16) - P(HY)) * (i / 6) ** 1.2
        rect(img, 0, yy, W, yy + 3, C(140, 100, 66), 0.6)
    spines = [C(52, 70, 110), C(176, 60, 56), C(214, 170, 80), C(70, 120, 90), C(236, 228, 210), C(120, 70, 90), C(90, 140, 170),
              C(226, 120, 70), C(60, 60, 64), C(200, 196, 180), C(150, 170, 110)]
    sh0, sh1 = P(0.17), P(0.62)
    wood = C(184, 134, 88)
    rect(img, 0, sh0, W, sh1, wood * 0.74)
    rows = np.linspace(sh0, sh1, 5)
    for r in range(4):
        y0, y1 = rows[r], rows[r + 1]
        goods_row(img, 0, W, y1 - 12, (y1 - y0) - 26, rng, spines, 'book')
        rect(img, 0, y1 - 12, W, y1, shade_box(wood, 1.3, 0.7, 3, 12))
        rect(img, 0, y0, W, y0 + 18, wood * 0.45, 0.6)
    for xx in np.arange(0, W + 1, W / 4):
        rect(img, xx - 10, sh0, xx + 10, sh1, shade_box(wood, 1.0, 1.0, 1, 100))
        rect(img, xx - 10, sh0, xx - 5, sh1, wood * 1.3)
    blur_region(img, P(0.16), P(0.63), 1.0)
    # 暖光球灯
    for cx in (0.25, 0.75):
        rect(img, P(cx) - 2, P(0.16), P(cx) + 2, P(0.25), C(60, 50, 44))
        disc(img, P(cx), P(0.29), 48, 48, C(255, 244, 214))
        glow(img, P(cx), P(0.29), 300, 260, C(255, 214, 150), 0.22)
    floor_planks(img, P(0.80), P(BY), C(176, 128, 84), n=6)
    person(img, P(0.70), P(0.38), 1.0, C(170, 186, 150), 0.75)
    # 平台 + 平放 / 立着的书 + POP
    t0, t1, ty = P(0.04), P(0.62), P(0.70)
    x = t0 + 20
    while x < t1 - 140:
        if rng.random() < 0.55:   # 平放一摞
            n = int(rng.integers(3, 7))
            for j in range(n):
                c = spines[rng.integers(len(spines))]
                rect(img, x + rng.uniform(-6, 6), ty - (j + 1) * 22, x + 120 + rng.uniform(-6, 6), ty - j * 22 - 2, c)
                rect(img, x, ty - (j + 1) * 22 + 15, x + 120, ty - j * 22 - 2, C(246, 240, 226), 0.7)
            x += 140
        else:                     # 立着露封面
            c = spines[rng.integers(len(spines))]
            box(img, x, ty - 150, x + 110, ty, c, 1.1, 0.85, 4)
            rect(img, x + 14, ty - 130, x + 96, ty - 110, C(250, 246, 236), 0.9)
            disc(img, x + 55, ty - 66, 30, 30, lerp(c, C(255, 250, 230), 0.55))
            x += 130
    box(img, t0, ty, t1, ty + 22, C(190, 146, 100), 1.2, 0.8, 4)
    rect(img, t0 + 24, ty + 22, t1 - 24, P(0.90), vg(C(150, 106, 68), C(122, 84, 52)))
    shadow_below(img, ty + 22, t0 + 24, t1 - 24, 30, 0.2)
    for cx in (P(0.16), P(0.44)):
        rect(img, cx - 2, ty - 210, cx + 2, ty - 150, C(90, 80, 70))
        box(img, cx - 70, ty - 290, cx + 70, ty - 200, C(252, 250, 242), 1.05, 0.85, 3)
        m = cvmask(lambda m, cx=cx: cv2.polylines(m, [np.array([[cx - 50 + t * 100, ty - 260 + 8 * math.sin(t * 11)] for t in np.linspace(0, 1, 20)], np.int32),
                                                     np.array([[cx - 50 + t * 70, ty - 230 + 6 * math.sin(t * 13 + 1)] for t in np.linspace(0, 1, 16)], np.int32)], False, 255, 5, cv2.LINE_AA))
        blend(img, (C(220, 60, 60), C(40, 110, 180))[int(cx > W / 3)], m)
    # 木梯（右前，斜靠书架）
    m = cvmask(lambda m: (cv2.line(m, (int(P(0.80)), int(P(0.17))), (int(P(0.74)), int(P(BY))), 255, 18, cv2.LINE_AA),
                          cv2.line(m, (int(P(0.90)), int(P(0.17))), (int(P(0.86)), int(P(BY))), 255, 18, cv2.LINE_AA),
                          *[cv2.line(m, (int(lerp(P(0.80), P(0.74), t)), int(lerp(P(0.17), P(BY), t))), (int(lerp(P(0.90), P(0.86), t)), int(lerp(P(0.17), P(BY), t))), 255, 12, cv2.LINE_AA)
                            for t in np.linspace(0.08, 0.92, 8)]))
    blend(img, C(176, 126, 80), m)
    al = glass_alpha()
    glass_sheen(img, al, 0.7)
    frames(img, al, C(56, 96, 78), C(60, 96, 80), C(110, 104, 96), trough=C(255, 226, 168))
    return img, al


# ---------------------------------------------------------------- 7 面包甜品店：粉绿墙、条纹垂帘、面包筐、蛋糕冷柜
def S7():
    rng = np.random.default_rng(107)
    img = np.zeros((W, W, 3), np.float32)
    rect(img, 0, 0, W, W, vg(C(204, 234, 220), C(190, 222, 206)))
    # 下半白色护墙板
    rect(img, 0, P(0.46), W, P(0.62), C(250, 248, 242))
    for xx in np.arange(0, W, 64):
        rect(img, xx, P(0.46), xx + 3, P(0.62), C(220, 216, 206))
    rect(img, 0, P(0.455), W, P(0.465), C(244, 186, 196))
    # 面包搁板 ×2：藤编筐 + 面包
    for r, yb in enumerate((P(0.31), P(0.44))):
        rect(img, P(0.03), yb, P(0.97), yb + 14, shade_box(C(196, 150, 104), 1.2, 0.75, 3, 14))
        shadow_below(img, yb + 14, P(0.03), P(0.97), 30, 0.18)
        for i, bx0 in enumerate(np.arange(P(0.05), P(0.92), P(0.15))):
            bw = P(0.13)
            # 面包（先画，筐挡下半）
            kind = (r * 3 + i) % 4
            for j in range(4):
                cx = bx0 + bw * (0.18 + 0.22 * j)
                if kind == 0:     # 圆面包
                    disc(img, cx, yb - 66, 34, 26, None, fn=lambda nx, ny, d: lerp(C(236, 170, 90), C(180, 110, 50), np.clip(ny * 0.5 + 0.5, 0, 1)[..., None]).astype(np.float32))
                    disc(img, cx - 10, yb - 76, 10, 6, C(255, 236, 190), 0.7)
                elif kind == 1:   # 法棍（斜插）
                    m = cvmask(lambda m, cx=cx: cv2.line(m, (int(cx - 10), int(yb - 30)), (int(cx + 14), int(yb - 150)), 255, 22, cv2.LINE_AA))
                    blend(img, C(214, 150, 80), m)
                elif kind == 2:   # 可颂
                    m = cvmask(lambda m, cx=cx: cv2.ellipse(m, (int(cx), int(yb - 50)), (34, 26), 0, 180, 360, 255, 18, cv2.LINE_AA))
                    blend(img, C(226, 150, 64), m)
                else:             # 吐司
                    rect(img, cx - 30, yb - 100, cx + 30, yb - 40, C(236, 196, 140))
                    disc(img, cx, yb - 100, 30, 18, C(196, 130, 70))
            box(img, bx0, yb - 56, bx0 + bw, yb, C(206, 164, 110), 1.2, 0.8, 4)
            for yy in np.arange(yb - 50, yb, 12):
                rect(img, bx0 + 4, yy, bx0 + bw - 4, yy + 3, C(170, 126, 80), 0.6)
            text(img, ('180', '240', '320', '150')[kind], bx0 + bw / 2, yb - 12, 0.8, C(120, 70, 40), 2, center=True, op=0.0)
    # 白色搪瓷吊灯
    for cx in (0.30, 0.70):
        pendant(img, P(cx), P(HY), P(0.17), 130, 48, C(250, 250, 248), C(220, 220, 216), light=C(255, 246, 220), k=0.45, cord=C(120, 120, 120))
    blur_region(img, P(0.15), P(0.62), 1.0)
    person(img, P(0.50), P(0.34), 0.95, C(250, 250, 248), 0.75)
    # 蛋糕冷柜
    cx0, cx1 = P(0.03), P(0.97)
    cy0, cy1 = P(0.57), P(0.78)
    rect(img, cx0, cy0, cx1, cy1, vg(C(244, 250, 252), C(226, 238, 242)))
    rect(img, cx0, cy0, cx1, cy0 + 12, C(255, 255, 250))
    glow(img, W / 2, cy0 + 20, W * 0.6, 80, C(255, 255, 255), 0.20)
    cakes = [('st', C(252, 248, 240), C(230, 50, 70)), ('ch', C(110, 66, 44), C(70, 40, 28)), ('mt', C(160, 200, 120), C(250, 250, 240)),
             ('pk', C(250, 190, 200), C(255, 236, 240)), ('ch2', C(250, 236, 200), C(230, 170, 60))]
    for r, yb in enumerate((cy0 + P(0.095), cy1 - 10)):
        x = cx0 + 30
        i = r
        while x < cx1 - 110:
            kind, c0, c1 = cakes[i % len(cakes)]
            w, h = 96, P(0.055)
            rect(img, x - 6, yb - 6, x + w + 6, yb, C(255, 255, 255))           # 托盘
            if kind == 'pk':     # 圆顶慕斯
                disc(img, x + w / 2, yb - 10, w / 2, h, None, fn=lambda nx, ny, d: lerp(np.minimum(c0 * 1.1, 1), c0 * 0.85, np.clip(nx * 0.5 + 0.5, 0, 1)[..., None]).astype(np.float32))
                rect(img, x - 4, yb - 10, x + w + 4, yb - 6, C(255, 255, 255))
                disc(img, x + w / 2, yb - h - 6, 10, 10, C(230, 50, 70))
            else:                # 切块：三层
                rect(img, x, yb - h, x + w, yb - 6, c0)
                for k in (0.35, 0.68):
                    rect(img, x, yb - h + h * k, x + w, yb - h + h * k + 7, c1)
                rect(img, x, yb - h - 10, x + w, yb - h, C(255, 252, 246) if kind != 'ch' else C(90, 54, 36))
                if kind == 'st':
                    disc(img, x + w / 2, yb - h - 18, 16, 14, C(230, 50, 70))
                    disc(img, x + w / 2 - 5, yb - h - 22, 4, 3, C(255, 200, 200))
                elif kind == 'mt':
                    disc(img, x + w / 2, yb - h - 14, 12, 8, C(250, 250, 244))
                rect(img, x, yb - h - 10, x + 6, yb - 6, C(255, 255, 255), 0.35)
            x += w + 34
            i += 1
        if r == 0:
            rect(img, cx0, yb, cx1, yb + 10, C(236, 240, 242))
    # 冷柜玻璃反光 + 框
    rmul(img, cx0, cy0, cx1, cy1, lambda yy, xx: 1.0 + 0.10 * np.exp(-((xx * 0.6 + yy - 0.45) / 0.08) ** 2))
    rect(img, cx0, cy0 - 10, cx1, cy0, C(250, 250, 250))
    rect(img, cx0 - 4, cy0 - 10, cx0 + 10, cy1, C(236, 236, 234))
    rect(img, cx1 - 10, cy0 - 10, cx1 + 4, cy1, C(236, 236, 234))
    # 冷柜下身：粉色板 + 白线脚
    rect(img, cx0 - 4, cy1, cx1 + 4, P(BY), vg(C(246, 196, 206), C(232, 176, 188)))
    rect(img, cx0 - 4, cy1, cx1 + 4, cy1 + 14, C(255, 255, 255))
    for xx in np.linspace(cx0 + 120, cx1 - 120, 4):
        rect(img, xx - 2, cy1 + 30, xx + 2, P(BY) - 20, C(255, 236, 240))
    al = glass_alpha()
    glass_sheen(img, al, 0.7)
    # 条纹垂帘（波浪下沿，A 低）
    vy0, vy1 = P(HY), P(0.165)
    st = ((X // 90) % 2).astype(np.float32)
    val = cov1(Y, vy0, vy1 + 22 * np.abs(np.sin((X % 180) / 180 * np.pi)))
    col = lerp(C(250, 250, 246), C(244, 170, 184), st[..., None])
    img[:] = img * (1 - val[..., None]) + col * val[..., None]
    al[:] = al * (1 - val) + 0.15 * val
    shadow_below(img, vy1 + 18, 0, W, 30, 0.15)
    frames(img, al, C(246, 236, 222), C(236, 228, 216), C(214, 200, 190), trough=C(255, 240, 220), hdr_hi=1.05)
    rect(img, 0, P(HY) * 0.72, W, P(HY) * 0.78, C(244, 170, 184))
    return img, al


SHOPS = [S0, S1, S2, S3, S4, S5, S6, S7]


# ---------------------------------------------------------------- 输出
def to_final(img, a):
    rgba = np.dstack([np.clip(img, 0, 1), np.clip(a, 0, 1)]).astype(np.float32)
    return cv2.resize(rgba, (F, F), interpolation=cv2.INTER_AREA)


def down_small(layer):
    """1024 → 512：横向绕回补边（相邻开间平铺）、纵向夹边，Lanczos。"""
    p = np.pad(layer, ((16, 16), (0, 0), (0, 0)), mode='edge')
    p = np.pad(p, ((0, 0), (16, 16), (0, 0)), mode='wrap')
    h, w = p.shape[:2]
    out = np.zeros((h // 2, w // 2, 4), np.float32)
    for c in range(4):
        im = Image.fromarray(p[..., c].astype(np.float32), mode='F')
        out[..., c] = np.asarray(im.resize((w // 2, h // 2), Image.LANCZOS))
    return np.clip(out[8:8 + FS, 8:8 + FS], 0, 1)


def atlas(layers, n):
    A = np.zeros((n * 2, n * 4, 4), np.float32)
    for k, l in enumerate(layers):
        r, c = k // 4, k % 4
        A[r * n:(r + 1) * n, c * n:(c + 1) * n] = l
    return (np.clip(A, 0, 1) * 255.0 + 0.5).astype(np.uint8)


IMPORT = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"
metadata={{
"vram_texture": false
}}

[deps]

source_file="res://content/map_shibuya/textures/{name}"

[params]

compress/mode=4
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=4
slices/vertical=2
"""


def save_png(path, arr):
    Image.fromarray(arr, 'RGBA').save(path, optimize=False, compress_level=9)


def jpg(path, bgr_or_rgb, rgb=True, q=90):
    a = bgr_or_rgb
    if a.dtype != np.uint8:
        a = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    if rgb:
        a = a[..., ::-1]
    cv2.imencode('.jpg', np.ascontiguousarray(a), [cv2.IMWRITE_JPEG_QUALITY, q])[1].tofile(path)


def label(img, s, x, y, scale=0.8, col=(255, 255, 255)):
    cv2.putText(img, s, (x + 2, y + 2), cv2.FONT_HERSHEY_SIMPLEX, scale, (0, 0, 0), 3, cv2.LINE_AA)
    cv2.putText(img, s, (x, y), cv2.FONT_HERSHEY_SIMPLEX, scale, col, 2, cv2.LINE_AA)


def preview(layers):
    """预览：8 层原图 4×2（各 480²，带标签）+ 下排对应 A 通道小图。"""
    T = 480
    rows = []
    for r in range(2):
        cells = []
        for c in range(4):
            k = r * 4 + c
            l = layers[k]
            one = cv2.resize(l[..., :3], (T, T), interpolation=cv2.INTER_AREA)
            one = (np.clip(one, 0, 1) * 255).astype(np.uint8).copy()
            am = cv2.resize(l[..., 3], (T // 4, T // 4), interpolation=cv2.INTER_AREA)
            am = (np.clip(am, 0, 1) * 255).astype(np.uint8)
            one[T - T // 4 - 6:T - 6, T - T // 4 - 6:T - 6] = am[..., None]
            label(one, LABELS[k], 10, 30)
            cells.append(np.pad(one, ((4, 4), (4, 4), (0, 0)), constant_values=40))
        rows.append(np.concatenate(cells, 1))
    sheet = np.concatenate(rows, 0)
    jpg(os.path.join(PREV, 'hr_shop_preview.jpg'), sheet)


def _lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def _srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def shade_like_shader(l, night):
    """粗略照着色器第 10 层的算法：白天 alb = 贴图×略蓝，玻璃部分 + 0.22×shop_glow×room^2.2；夜里环境光很暗、玻璃满发光。"""
    t = l[..., :3]
    a = l[..., 3:4]
    room = t * np.array([1.0, 0.93, 0.82], np.float32)
    day = t * np.array([0.92, 0.96, 1.03], np.float32)
    glow_ = 0.9
    if not night:
        alb = t * (1 - a) + day * a
        lin = _lin(alb) * 0.95 + _lin(room) * glow_ * 0.22 * a
    else:
        alb = t * (1 - a) + (day * 0.4 + room * 0.6) * a
        lin = _lin(alb) * 0.06 + _lin(room) * glow_ * a
    return _srgb(lin)


def street(layers):
    """8 家连排的街景小样：每家一个开间，之间浅色石材墙垛，上面门头招牌位（纯色块）；白天 / 夜里两行 + 一行远看（缩到 1/6 再放大）。"""
    T = 400
    pier = 40
    fasc = 90
    fcols = [(150, 110, 80), (230, 230, 232), (250, 250, 250), (250, 214, 40), (110, 76, 50), (236, 240, 246), (56, 96, 78), (246, 220, 226)]

    def row(night):
        parts = []
        for k, l in enumerate(layers):
            sh = shade_like_shader(cv2.resize(l, (T, T), interpolation=cv2.INTER_AREA), night)
            cell = (sh * 255).astype(np.uint8)
            f = np.zeros((fasc, T, 3), np.uint8)
            f[:] = np.array(fcols[k], np.uint8) if not night else (np.array(fcols[k]) * 0.35).astype(np.uint8)
            f[fasc // 2 - 14:fasc // 2 + 14, T // 4:3 * T // 4] = (255, 255, 255) if not night else (255, 240, 200)
            col = np.concatenate([f, cell], 0)
            pc = (214, 212, 206) if not night else (40, 42, 48)
            pp = np.zeros((fasc + T, pier, 3), np.uint8)
            pp[:] = pc
            parts += [pp, col]
        parts.append(pp)
        return np.concatenate(parts, 1)
    d = row(False)
    n = row(True)
    h, w = d.shape[:2]
    far = cv2.resize(cv2.resize(d, (w // 6, h // 6), interpolation=cv2.INTER_AREA), (w, h), interpolation=cv2.INTER_NEAREST)
    sheet = np.concatenate([d, np.full((10, w, 3), 30, np.uint8), n, np.full((10, w, 3), 30, np.uint8), far], 0)
    sheet = cv2.resize(sheet, (sheet.shape[1] * 2 // 3, sheet.shape[0] * 2 // 3), interpolation=cv2.INTER_AREA)
    jpg(os.path.join(PREV, 'hr_shop_street.jpg'), sheet)


def main():
    args = sys.argv[1:]
    only = None
    prev_only = '--preview' in args
    if '--only' in args:
        only = [int(s) for s in args[args.index('--only') + 1].split(',')]
    os.makedirs(CACHE, exist_ok=True)
    layers = []
    for k, fn in enumerate(SHOPS):
        cp = os.path.join(CACHE, 's%02d.npy' % k)
        if os.path.exists(cp) and (prev_only or (only is not None and k not in only)):
            layers.append(np.load(cp))
            continue
        img, a = fn()
        l = to_final(img, a)
        np.save(cp, l)
        layers.append(l)
        g = l[..., 3] > 0.5
        print('shop %d %-8s rgb mean %.3f  glass mean %.3f  glass-area lum %.3f' % (k, NAMES[k], l[..., :3].mean(), l[..., 3].mean(), l[..., :3][g].mean()))
    preview(layers)
    street(layers)
    if prev_only:
        return
    big = atlas(layers, F)
    small = atlas([down_small(l) for l in layers], FS)
    for name, arr in (('hr_shop.png', big), ('hr_shop_s.png', small)):
        p = os.path.join(OUT, name)
        save_png(p, arr)
        ip = p + '.import'
        if not os.path.exists(ip):
            with open(ip, 'w', encoding='utf-8', newline='\n') as f:
                f.write(IMPORT.format(name=name))
        print('wrote', p, arr.shape, os.path.getsize(p))


if __name__ == '__main__':
    main()
