#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""HR 精品街区立面贴图数组 hr_trim 生成（契约：_tasks/city_hero/DESIGN.md §2）。

输出（content/map_shibuya/textures/）：
  hr_trim.png    PC   4096²，4×4 拼图，每层 1024²（第 k 层在第 k//4 行、第 k%4 列）
  hr_trim_s.png  手机 2048²，同版式，每层 512²（逐层 Lanczos 缩，按层的平铺方式补边防接缝）
  *.png.import   2d_array_texture，Basis（compress/mode=4）+ 导入器 mipmap，slices 4×4

画法：每层在 2048² 上程序绘制（2 倍超采样），INTER_AREA 缩到 1024² 抗锯齿。
所有图「图像上方 = 墙面上方」（和 cu_skin 一样，着色器采样用 (u, -v) 或 (u, 1 - fract(v))）。
第 14 层每条横带内同样是上方 = 墙面上方。第 13 层空调外机那格按 4:3（宽:高，0.8 m × 0.6 m）的面画，
映到正方形格子后风扇格栅是正圆。

用法：
  python _tasks/city_hero/tex_trim.py               全部重画并出图、出预览
  python _tasks/city_hero/tex_trim.py --only 6,10   只重画这几层（其余层读临时缓存），调画面用
  python _tasks/city_hero/tex_trim.py --preview     只用缓存出预览图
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
CACHE = os.path.join(tempfile.gettempdir(), 'hr_trim_cache')

W = 2048          # 工作分辨率（每层）
F = 1024          # 成品每层分辨率（PC）
FS = 512          # 手机每层分辨率
NAMES = ['conc', 'tile', 'metal', 'alu', 'panel', 'stone', 'cw', 'rib', 'punch', 'res',
         'shop', 'louver', 'roof', 'mech', 'trim', 'rail']
# 平铺方式：wrap = 上下左右都平铺；cell = 窗格（也是平铺）；atlas = 2×2 小图集；band = 横带（只横向平铺）
WRAP = ['wrap'] * 6 + ['wrap'] * 5 + ['wrap', 'wrap', 'atlas', 'band', 'wrap']

_g = (np.arange(W, dtype=np.float32) + 0.5)
X, Y = np.meshgrid(_g, _g)


# ---------------------------------------------------------------- 基础工具
def C(*v):
    return np.array(v, np.float32) / 255.0


def lerp(a, b, t):
    return a + (b - a) * t


def sm(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def cov1(x, a, b):
    """像素中心 x 落在 [a, b) 的覆盖度（1 px 抗锯齿）。"""
    return np.clip(x - a + 0.5, 0.0, 1.0) * np.clip(b - x + 0.5, 0.0, 1.0)


def tn(cx, cy, seed, w=W, h=W):
    """可平铺值噪声 [0,1]：cx×cy 个格点，三次插值。w、h 须是 cx、cy 的整数倍。"""
    rng = np.random.default_rng(seed)
    g = rng.random((cy, cx)).astype(np.float32)
    p = np.pad(g, 2, mode='wrap')
    sx, sy = w // cx, h // cy
    big = cv2.resize(p, ((cx + 4) * sx, (cy + 4) * sy), interpolation=cv2.INTER_CUBIC)
    return big[2 * sy:2 * sy + h, 2 * sx:2 * sx + w]


def fbm(c, oct_, seed, w=W, h=W, cy=None):
    cy = c if cy is None else cy
    s = np.zeros((h, w), np.float32)
    tot = 0.0
    amp = 1.0
    for i in range(oct_):
        s += tn(c << i, cy << i, seed + i * 17, w, h) * amp
        tot += amp
        amp *= 0.5
    return s / tot


def blend(img, col, c):
    c = c[..., None]
    img *= (1.0 - c)
    img += np.asarray(col, np.float32) * c
    return img


def mulf(img, f):
    img *= f[..., None] if np.ndim(f) == 2 else f
    return img


def _box(img, x0, y0, x1, y1):
    h, w = img.shape[:2]
    ix0, ix1 = int(math.floor(x0)), int(math.ceil(x1))
    iy0, iy1 = int(math.floor(y0)), int(math.ceil(y1))
    xs = np.arange(ix0, ix1, dtype=np.float32) + 0.5
    ys = np.arange(iy0, iy1, dtype=np.float32) + 0.5
    c = cov1(ys, y0, y1)[:, None] * cov1(xs, x0, x1)[None, :]
    sub = np.ix_(np.arange(iy0, iy1) % h, np.arange(ix0, ix1) % w)
    yy, xx = np.meshgrid(np.clip((ys - y0) / max(y1 - y0, 1e-6), 0, 1), np.clip((xs - x0) / max(x1 - x0, 1e-6), 0, 1), indexing='ij')
    return sub, c, yy, xx


def rect(img, x0, y0, x1, y1, col, op=1.0, al=None, av=None):
    """矩形（像素坐标，可越界自动绕回）。col 可以是颜色或 f(yy, xx)→(n,m,3)，yy/xx 为 0~1 局部坐标。"""
    if x1 <= x0 or y1 <= y0:
        return
    sub, c, yy, xx = _box(img, x0, y0, x1, y1)
    c = c * op
    cc = col(yy, xx) if callable(col) else np.asarray(col, np.float32)
    img[sub] = img[sub] * (1.0 - c[..., None]) + cc * c[..., None]
    if al is not None:
        al[sub] = al[sub] * (1.0 - c) + av * c


def rmul(img, x0, y0, x1, y1, f):
    """矩形区域乘系数；f 可以是数或 f(yy, xx)→(n,m)。"""
    if x1 <= x0 or y1 <= y0:
        return
    sub, c, yy, xx = _box(img, x0, y0, x1, y1)
    ff = f(yy, xx) if callable(f) else f
    k = 1.0 + (ff - 1.0) * c
    img[sub] = img[sub] * k[..., None]


def disc(img, cx, cy, rx, ry, col, op=1.0, al=None, av=None, fn=None):
    """椭圆（像素坐标，绕回）。fn(nx, ny, d) 可返回颜色场（nx, ny 为 -1~1 的归一坐标）。"""
    h, w = img.shape[:2]
    ix0, ix1 = int(math.floor(cx - rx - 2)), int(math.ceil(cx + rx + 2))
    iy0, iy1 = int(math.floor(cy - ry - 2)), int(math.ceil(cy + ry + 2))
    xs = np.arange(ix0, ix1, dtype=np.float32) + 0.5
    ys = np.arange(iy0, iy1, dtype=np.float32) + 0.5
    yy, xx = np.meshgrid(ys, xs, indexing='ij')
    nx = (xx - cx) / rx
    ny = (yy - cy) / ry
    d = np.sqrt(nx * nx + ny * ny)
    c = np.clip((1.0 - d) * min(rx, ry) + 0.5, 0.0, 1.0) * op
    sub = np.ix_(np.arange(iy0, iy1) % h, np.arange(ix0, ix1) % w)
    cc = fn(nx, ny, d) if fn is not None else np.asarray(col, np.float32)
    img[sub] = img[sub] * (1.0 - c[..., None]) + cc * c[..., None]
    if al is not None:
        al[sub] = al[sub] * (1.0 - c) + av * c


def dmul(img, cx, cy, rx, ry, f, soft=1.0):
    h, w = img.shape[:2]
    ix0, ix1 = int(math.floor(cx - rx - 2)), int(math.ceil(cx + rx + 2))
    iy0, iy1 = int(math.floor(cy - ry - 2)), int(math.ceil(cy + ry + 2))
    xs = np.arange(ix0, ix1, dtype=np.float32) + 0.5
    ys = np.arange(iy0, iy1, dtype=np.float32) + 0.5
    yy, xx = np.meshgrid(ys, xs, indexing='ij')
    d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    c = np.clip((1.0 - d) * min(rx, ry) / soft + 0.5, 0.0, 1.0) if soft <= 1.0 else sm(1.0, 1.0 - soft / min(rx, ry), d)
    ff = f(d) if callable(f) else f
    sub = np.ix_(np.arange(iy0, iy1) % h, np.arange(ix0, ix1) % w)
    img[sub] = img[sub] * (1.0 + (ff - 1.0) * c)[..., None]


def groove(d, gap, hl, dark=0.66, hi=1.07):
    """板缝：d = 离接缝起点的像素距离；先 gap 宽的暗缝，再 hl 宽的受光边。"""
    return 1.0 + (dark - 1.0) * cov1(d, -0.5, gap) + (hi - 1.0) * cov1(d, gap, gap + hl)


def new(col, h=W, w=W):
    img = np.empty((h, w, 3), np.float32)
    img[:] = np.asarray(col, np.float32)
    return img


# ---------------------------------------------------------------- 0 清水混凝土 4 m
def L0():
    ppm = W / 4.0
    pw, ph = 2.0 * ppm, 1.0 * ppm          # 2 m × 1 m 模板
    img = new(C(184, 186, 184))
    ix = (X // pw).astype(np.int32) % 2
    iy = (Y // ph).astype(np.int32) % 4
    rng = np.random.default_rng(10)
    tone = rng.uniform(-0.028, 0.028, (4, 2)).astype(np.float32)
    warm = rng.uniform(-0.010, 0.010, (4, 2)).astype(np.float32)
    dx = X % pw
    dy = Y % ph
    f = 1.0 + tone[iy, ix]
    f *= 1.0 - 0.040 * (dy / ph) ** 1.6                       # 每块板往下略深（轻微脏旧）
    f *= 1.0 + 0.040 * (fbm(4, 4, 11) - 0.5) * 2.0             # 大尺度色差
    f *= 1.0 + 0.020 * (fbm(32, 3, 12) - 0.5) * 2.0            # 细云纹
    edge = np.minimum(np.minimum(dx, pw - dx), np.minimum(dy, ph - dy))
    f *= 1.0 - 0.030 * np.clip(1.0 - edge / 18.0, 0, 1)         # 模板边浆色略深
    f *= groove(dx, 3.0, 2.0, 0.62, 1.06) * groove(dy, 3.0, 2.0, 0.60, 1.07)
    mulf(img, f)
    img[..., 0] *= 1.0 + warm[iy, ix]
    img[..., 2] *= 1.0 - warm[iy, ix]
    # 气孔：稀疏小暗点
    rng2 = np.random.default_rng(13)
    for _ in range(260):
        cx, cy = rng2.uniform(0, W, 2)
        r = rng2.uniform(1.5, 3.2)
        dmul(img, cx, cy, r, r * 0.8, 0.80)
    # 对拉螺栓孔：每块 3×2
    for py in range(4):
        for px in range(2):
            for hx in (0.25, 1.0, 1.75):
                for hy in (0.25, 0.75):
                    cx = px * pw + hx * ppm
                    cy = py * ph + hy * ppm
                    r = 12.0
                    # 孔下方极淡的流痕
                    rmul(img, cx - 6, cy + r, cx + 6, cy + r + 150,
                         lambda yy, xx: 1.0 - 0.035 * (1.0 - yy) * np.exp(-((xx - 0.5) / 0.3) ** 2))
                    dmul(img, cx, cy + 1.0, r + 3.5, r + 3.5, 1.05)              # 锥口外沿亮圈
                    disc(img, cx, cy, r, r, None,
                         fn=lambda nx, ny, d: (C(184, 186, 184) * (0.46 + 0.34 * np.clip((ny + 1) * 0.5, 0, 1) ** 1.5)[..., None]).astype(np.float32))
                    disc(img, cx, cy - 1.0, r * 0.38, r * 0.38, C(70, 72, 72), 0.85)  # 孔芯
    return img, np.ones((W, W), np.float32)


# ---------------------------------------------------------------- 1 米白瓷砖 2 m
def L1():
    ppm = W / 2.0
    tw = W / 8.0                  # 250 mm
    th = W / 30.0                 # 66.7 mm
    grout = 7.0
    row = (Y // th).astype(np.int32)
    off = (row % 2) * (tw * 0.5)
    xx = (X + off) % W
    col = (xx // tw).astype(np.int32)
    dx = xx % tw
    dy = Y % th
    rng = np.random.default_rng(21)
    tone = rng.uniform(-0.035, 0.035, (30, 8)).astype(np.float32)
    hue = rng.uniform(-0.012, 0.012, (30, 8)).astype(np.float32)
    base = C(228, 222, 208)
    img = new(base)
    f = 1.0 + tone[row % 30, col % 8]
    f *= 1.03 - 0.05 * (dy / th)                                  # 釉面上亮下暗
    f *= 1.0 + 0.025 * (fbm(4, 3, 22) - 0.5) * 2.0
    f *= 1.0 + 0.06 * cov1(dy, grout, grout + 2.5)                 # 砖上沿高光
    f *= 1.0 - 0.05 * cov1(dy, th - 3.0, th)                       # 砖下沿暗
    f *= 1.0 - 0.04 * cov1(dx, tw - 3.0, tw)
    mulf(img, f)
    img[..., 0] *= 1.0 + hue[row % 30, col % 8]
    img[..., 2] *= 1.0 - hue[row % 30, col % 8]
    g = np.maximum(cov1(dy, -0.5, grout), cov1(dx, -0.5, grout))
    gcol = new(C(188, 184, 175))
    gf = 0.86 + 0.14 * np.clip(dy / grout, 0, 1)                   # 灰缝上半被砖遮暗
    mulf(gcol, np.where(cov1(dy, -0.5, grout) > 0, gf, 1.0).astype(np.float32))
    img = img * (1.0 - g[..., None]) + gcol * g[..., None]
    return img, np.ones((W, W), np.float32)


# ---------------------------------------------------------------- 2 深灰金属板 3 m
def L2():
    ppm = W / 3.0
    P = W / 6.0                   # 0.5 m 一条
    bw = 0.042 * ppm              # 压条宽
    img = new(C(86, 90, 97))
    dx = X % P
    strip = (X // P).astype(np.int32) % 6
    rng = np.random.default_rng(31)
    tone = rng.uniform(-0.02, 0.02, 6).astype(np.float32)
    t = np.clip((dx - bw) / (P - bw), 0, 1)
    f = 1.0 + tone[strip] + 0.045 * np.sin(np.pi * t) - 0.02
    f *= 1.025 - 0.05 * (Y / W)                                   # 3 m 板往下略暗
    f *= 1.0 + 0.025 * (fbm(6, 3, 32, cy=6) - 0.5) * 2.0
    # 板内浅肋
    for k in (1, 2, 3):
        r = bw + k * (P - bw) / 4.0
        f *= 1.0 - 0.07 * cov1(dx, r, r + 2.5) + 0.05 * cov1(dx, r + 2.5, r + 5.0)
    # 压条（凸出）：左亮、面、右暗、右侧投影
    inb = cov1(dx, -0.5, bw)
    prof = np.where(dx < 4.5, 1.55, np.where(dx > bw - 6, 0.60, 1.18 - 0.12 * dx / bw))
    f = f * (1 - inb) + prof * inb
    sh = cov1(dx, bw, bw + 16) * (1.0 - np.clip((dx - bw) / 16.0, 0, 1))
    f *= 1.0 - 0.22 * sh
    # 天光在金属面上的柔和斜向反光（整数频率，平铺无缝）
    f *= 1.0 + 0.040 * np.cos(2 * np.pi * (Y / W + X / W)) + 0.020 * np.cos(2 * np.pi * (2 * Y / W - X / W))
    # 顶部横缝（每 3 m 一道）
    f *= groove(Y, 5.0, 3.0, 0.40, 1.25)
    f *= 1.0 - 0.10 * cov1(Y, W - 4, W)
    mulf(img, f)
    # 压条上的固定螺钉（每 0.5 m）
    for i in range(6):
        for j in range(6):
            cx, cy = i * P + bw * 0.5, (j + 0.5) * P
            disc(img, cx, cy + 1.5, 5.5, 5.5, C(40, 42, 46), 0.6)
            disc(img, cx, cy, 5.0, 5.0, None, fn=lambda nx, ny, d: (C(150, 156, 164) * (1.15 - 0.35 * (ny + 1) * 0.5)[..., None]).astype(np.float32))
    return img, np.ones((W, W), np.float32)


# ---------------------------------------------------------------- 3 银色铝复合板 3 m
def L3():
    ppm = W / 3.0
    pw, ph = 1.5 * ppm, 1.0 * ppm
    img = new(C(198, 202, 208))
    ix = (X // pw).astype(np.int32) % 2
    iy = (Y // ph).astype(np.int32) % 3
    dx = X % pw
    dy = Y % ph
    rng = np.random.default_rng(41)
    tone = rng.uniform(-0.025, 0.025, (3, 2)).astype(np.float32)
    sh = rng.uniform(0.45, 0.75, (3, 2)).astype(np.float32)
    u = dx / pw
    v = dy / ph
    f = 1.0 + tone[iy, ix] + 0.05 - 0.10 * (0.35 * u + 0.65 * v)     # 斜向微反光渐变
    s = u * 0.55 + v * 0.8
    f += 0.045 * np.exp(-((s - sh[iy, ix]) / 0.09) ** 2)            # 一道柔和反光带
    f *= 1.0 + 0.012 * (fbm(8, 3, 42) - 0.5) * 2.0
    gap = 7.0
    f *= groove(dx, gap, 3.0, 0.30, 1.14) * groove(dy, gap, 3.0, 0.28, 1.16)
    f *= 1.0 - 0.10 * cov1(dx, pw - 3.0, pw) - 0.12 * cov1(dy, ph - 3.0, ph)   # 折边暗线
    mulf(img, f)
    img[..., 2] *= 1.0 + 0.012 * (1.0 - v)
    return img, np.ones((W, W), np.float32)


# ---------------------------------------------------------------- 4 白色装饰板（染色用，近白中性）3 m
def L4():
    ppm = W / 3.0
    pw, ph = 1.0 * ppm, 0.75 * ppm
    img = new(C(238, 238, 238))
    ix = (X // pw).astype(np.int32) % 3
    iy = (Y // ph).astype(np.int32) % 4
    dx = X % pw
    dy = Y % ph
    rng = np.random.default_rng(51)
    tone = rng.uniform(-0.015, 0.015, (4, 3)).astype(np.float32)
    f = 1.0 + tone[iy, ix] + 0.012 - 0.03 * (dy / ph)
    f *= 1.0 + 0.010 * (fbm(6, 3, 52) - 0.5) * 2.0
    f *= groove(dx, 5.0, 2.5, 0.62, 1.04) * groove(dy, 5.0, 2.5, 0.58, 1.05)
    f *= 1.0 - 0.06 * cov1(dy, ph - 3.0, ph)
    mulf(img, f)
    return img, np.ones((W, W), np.float32)


# ---------------------------------------------------------------- 5 暖米色石材 4 m
def L5():
    ppm = W / 4.0
    pw, ph = 0.8 * ppm, 0.4 * ppm   # 409.6 × 204.8
    row = (Y // ph).astype(np.int32)
    off = (row % 2) * (pw * 0.5)
    xx = (X + off) % W
    col = (xx // pw).astype(np.int32)
    dx = xx % pw
    dy = Y % ph
    rng = np.random.default_rng(61)
    tone = rng.uniform(-0.030, 0.030, (10, 5)).astype(np.float32)
    hue = rng.uniform(-0.018, 0.018, (10, 5)).astype(np.float32)
    img = new(C(214, 200, 178))
    r10 = row % 10
    c5 = col % 5
    f = 1.0 + tone[r10, c5]
    f *= 1.0 + 0.035 * (fbm(8, 4, 62) - 0.5) * 2.0
    f *= 1.0 + 0.022 * (fbm(128, 2, 63) - 0.5) * 2.0               # 细颗粒
    sp = tn(512, 512, 64)
    f *= 1.0 - 0.07 * sm(0.80, 0.92, sp) + 0.04 * sm(0.18, 0.06, sp)  # 稀疏深浅颗粒
    f *= 1.015 - 0.03 * (dy / ph)
    f *= groove(dx, 4.0, 2.0, 0.72, 1.05) * groove(dy, 4.0, 2.5, 0.68, 1.06)
    f *= 1.0 - 0.05 * cov1(dy, ph - 3.0, ph)
    mulf(img, f)
    img[..., 0] *= 1.0 + hue[r10, c5]
    img[..., 2] *= 1.0 - hue[r10, c5] * 1.5
    return img, np.ones((W, W), np.float32)


# ---------------------------------------------------------------- 玻璃室内（6~10 共用）
def _blurmix(col, far, mask, sigma):
    """把 far 层模糊后按 mask 合回 col（远处物体隔着玻璃，柔一点）。"""
    fb = cv2.GaussianBlur(far, (0, 0), sigma)
    return col * (1 - mask[..., None]) + fb * mask[..., None]


def sil(h, w, items):
    """items: [(kind, args)]，在 (h,w,3) 的黑底上画白色剪影，返回单通道。"""
    s = np.zeros((h, w, 3), np.float32)
    for kind, a in items:
        if kind == 'e':
            disc(s, a[0], a[1], a[2], a[3], C(255, 255, 255))
        else:
            rect(s, a[0], a[1], a[2], a[3], C(255, 255, 255))
    return s[..., 0]


def interior(img, gy0, gy1, gx0=0.0, gx1=W, kind='office', seed=0):
    """在 [gx0,gx1)×[gy0,gy1) 画玻璃 + 室内暗示（像素坐标）。返回玻璃覆盖度（用于 A）。
    室内分三层：远处（后墙、隔断、桌、人、绿植，模糊）→ 近处（天花灯带、百叶、窗帘，清楚）→ 玻璃反光（天光渐变 + 斜向柔光带）。"""
    y0, y1 = int(math.floor(gy0)), int(math.ceil(gy1))
    H = gy1 - gy0
    GW = gx1 - gx0
    hh = y1 - y0
    Xs = X[y0:y1]
    Gp = Y[y0:y1] - gy0
    g = np.clip(Gp / H, 0.0, 1.0)
    ul = np.clip((Xs - gx0) / GW, 0.0, 1.0)
    sub = img[y0:y1]
    rng = np.random.default_rng(seed + 5)

    def px(a):
        return gx0 + a * GW

    def py(b):
        return b * H

    def bx(a, b, c, d):
        return cov1(Xs, px(a), px(b)) * cov1(Gp, py(c), py(d))

    if kind == 'shop':
        col = new(C(224, 212, 192), hh)
        mulf(col, (1.02 - 0.08 * g).astype(np.float32))
        ce = 1.0 - sm(0.10, 0.13, g)
        blend(col, C(238, 230, 214), ce * 0.9)
        rmul(col, 0, py(0.12), W, py(0.135), 0.84)
        # 后墙洗墙光（筒灯下的扇形光斑）
        for i in range(8):
            cx = px((i + 0.5) / 8.0)
            dmul(col, cx, py(0.135), 105, py(0.20), lambda d: 1.0 + 0.10 * (1 - d), soft=60)
        for i in range(8):
            cx = px((i + 0.5) / 8.0)
            disc(col, cx, py(0.055), 24, 8, C(255, 251, 236))
            disc(col, cx, py(0.055) - 2, 30, 11, C(255, 248, 226), 0.35)
        goods = [C(206, 70, 64), C(56, 140, 150), C(236, 196, 70), C(245, 245, 240), C(52, 66, 110),
                 C(232, 140, 160), C(110, 170, 90), C(240, 150, 60), C(150, 110, 190)]
        sx0, sx1 = px(0.05), px(0.63)
        rect(col, sx0 - 12, py(0.16), sx1 + 12, py(0.70), lambda yy, xx: lerp(C(206, 194, 176), C(186, 174, 156), yy[..., None]).astype(np.float32))
        rmul(col, sx0 - 12, py(0.16), sx0 - 4, py(0.70), 0.85)
        rmul(col, sx1 + 4, py(0.16), sx1 + 12, py(0.70), 0.80)
        soft = [C(236, 226, 210), C(196, 206, 222), C(220, 196, 196), C(120, 132, 150), C(246, 246, 244), C(186, 200, 176)]
        for row, sy in enumerate((0.29, 0.41, 0.53, 0.65)):
            yb = py(sy)
            x = sx0 + 6
            cat = ('book', 'fold', 'box', 'bottle')[row]          # 每层一类货：书 / 叠好的衣服 / 盒子 / 瓶罐
            while x < sx1 - 30:
                if cat == 'book':
                    gw, gh = rng.uniform(24, 54), py(rng.uniform(0.05, 0.088))
                elif cat == 'fold':
                    gw, gh = rng.uniform(120, 170), 0.0
                elif cat == 'box':
                    gw, gh = rng.uniform(70, 120), py(rng.uniform(0.035, 0.06))
                else:
                    gw, gh = rng.uniform(30, 40), py(rng.uniform(0.055, 0.075))
                if rng.random() < 0.10:
                    x += gw * 0.6
                    continue
                if cat == 'fold':
                    n = int(rng.integers(3, 6))
                    for j in range(n):
                        c = soft[rng.integers(len(soft))] * rng.uniform(0.9, 1.02)
                        th = py(0.016)
                        yt = yb - (j + 1) * th
                        rect(col, x + rng.uniform(-3, 3), yt, x + gw - 10, yt + th - 2, c)
                        rect(col, x, yt + th - 4, x + gw - 10, yt + th - 1, c * 0.78)
                elif cat == 'bottle':
                    c = goods[rng.integers(len(goods))] * rng.uniform(0.85, 1.02)
                    rect(col, x, yb - gh, x + gw - 8, yb, c)
                    rect(col, x + 4, yb - gh * 0.75, x + gw - 12, yb - gh * 0.45, C(250, 250, 246), 0.9)   # 标签
                    rect(col, x + gw * 0.3, yb - gh - 12, x + gw * 0.6, yb - gh, C(60, 60, 64))           # 盖
                    rect(col, x, yb - gh, x + 5, yb, np.minimum(c * 1.3, 1.0))
                else:
                    c = goods[rng.integers(len(goods))] * rng.uniform(0.85, 1.02)
                    if cat == 'box':
                        c = lerp(c, C(240, 236, 228), 0.35)
                    rect(col, x, yb - gh, x + gw - 5, yb, c)
                    rect(col, x, yb - gh, x + gw - 5, yb - gh + 5, np.minimum(c * 1.25, 1.0))
                    rect(col, x + gw - 12, yb - gh, x + gw - 5, yb, c * 0.72)
                    if cat == 'box':
                        rect(col, x + gw * 0.2, yb - gh * 0.6, x + gw * 0.7, yb - gh * 0.45, c * 0.6)
                x += gw
            rect(col, sx0 - 12, yb, sx1 + 12, yb + 10, C(248, 244, 236))
            rect(col, sx0 - 12, yb + 10, sx1 + 12, yb + 22, C(150, 138, 122))
            rmul(col, sx0, yb + 22, sx1, yb + 60, lambda yy, xx: 0.90 + 0.10 * yy)
        # 海报
        p0x, p1x, p0y, p1y = px(0.69), px(0.90), py(0.17), py(0.47)
        rmul(col, p0x - 4, p0y + 6, p1x + 14, p1y + 16, 0.88)
        rect(col, p0x - 8, p0y - 8, p1x + 8, p1y + 8, C(250, 250, 248))
        rect(col, p0x, p0y, p1x, p1y, lambda yy, xx: lerp(C(250, 128, 150), C(96, 120, 230), yy[..., None]).astype(np.float32))
        pcx, pcy = (p0x + p1x) / 2 + 20, p0y + (p1y - p0y) * 0.38
        disc(col, pcx, pcy, 120, 120, C(255, 236, 160), 0.95)
        disc(col, pcx, pcy, 80, 80, C(255, 252, 236), 0.9)
        for k, b in enumerate((0.85, 0.60, 0.72)):
            yy0 = p0y + (p1y - p0y) * (0.72 + 0.07 * k)
            rect(col, p0x + (p1x - p0x) * 0.10, yy0, p0x + (p1x - p0x) * b, yy0 + (14 if k == 0 else 10), C(255, 255, 255), 0.9)
        # 地面（浅色、略反光）+ 中岛台
        fl = sm(0.70, 0.74, g)
        blend(col, C(214, 204, 190), fl * 0.92)
        mulf(col, (1.0 - 0.10 * fl * (g - 0.70) / 0.30).astype(np.float32))
        rect(col, px(0.30), py(0.66), px(0.70), py(0.70), C(242, 238, 230))
        rect(col, px(0.30), py(0.70), px(0.70), py(0.83), lambda yy, xx: lerp(C(160, 126, 94), C(132, 102, 76), yy[..., None]).astype(np.float32))
        rect(col, px(0.30), py(0.70), px(0.70), py(0.712), C(104, 82, 62))
        rmul(col, px(0.30), py(0.83), px(0.70), py(0.86), lambda yy, xx: 0.78 + 0.22 * yy)
        x = px(0.32)
        while x < px(0.67):
            gw = rng.uniform(40, 80)
            c = goods[rng.integers(len(goods))] * 0.95
            rect(col, x, py(0.625), x + gw - 10, py(0.66), c)
            rect(col, x, py(0.625), x + gw - 10, py(0.625) + 4, np.minimum(c * 1.25, 1))
            x += gw
        # 人影：剪影模糊后淡淡叠上
        items = []
        for (cx, top, sc) in ((0.17, 0.40, 1.0), (0.82, 0.45, 0.9)):
            c = px(cx)
            t = py(top)
            items += [('e', (c, t + 46 * sc, 36 * sc, 44 * sc)),
                      ('e', (c, t + 150 * sc, 92 * sc, 56 * sc)),
                      ('r', (c - 82 * sc, t + 150 * sc, c + 82 * sc, t + 430 * sc)),
                      ('r', (c - 64 * sc, t + 420 * sc, c - 8 * sc, py(0.98))),
                      ('r', (c + 8 * sc, t + 420 * sc, c + 64 * sc, py(0.98)))]
        m = cv2.GaussianBlur(sil(hh, W, items), (0, 0), 5.0)
        blend(col, C(104, 100, 108), m * 0.30)
        mulf(col, (1.0 - 0.08 * sm(0.85, 1.0, g)).astype(np.float32))
        sheen = np.exp(-((ul * 0.45 + g * 0.9 - 0.50) / 0.10) ** 2) + 0.6 * np.exp(-((ul * 0.45 + g * 0.9 - 0.78) / 0.05) ** 2)
        col = lerp(col, C(176, 200, 216), (0.12 + 0.10 * sheen)[..., None])
    elif kind == 'home':
        hz = 0.13
        col = lerp(C(196, 188, 176), C(176, 166, 152), np.clip(g / hz, 0, 1)[..., None]).astype(np.float32)
        lo = lerp(C(158, 148, 136), C(96, 88, 80), (np.clip((g - hz) / (1 - hz), 0, 1) ** 0.9)[..., None])
        t = sm(hz - 0.01, hz + 0.01, g)
        col = col * (1 - t[..., None]) + lo * t[..., None]
        far = col.copy()
        rect(far, px(0.52), py(0.26), px(0.70), py(0.42), C(238, 232, 220))                 # 墙上的画
        rect(far, px(0.535), py(0.28), px(0.685), py(0.40), lambda yy, xx: lerp(C(120, 160, 190), C(210, 170, 120), yy[..., None]).astype(np.float32))
        rect(far, px(0.74), py(0.30), px(0.90), py(0.78), C(132, 112, 92))                   # 书架
        for sy in (0.42, 0.54, 0.66):
            rect(far, px(0.75), py(sy) - 26, px(0.89), py(sy), C(170, 120, 96))
            rect(far, px(0.75), py(sy), px(0.89), py(sy) + 8, C(186, 168, 148))
        disc(far, px(0.36), py(0.18), 70, 50, C(255, 236, 196), 0.85)                       # 落地灯罩
        dmul(far, px(0.36), py(0.30), 220, py(0.25), lambda d: 1.0 + 0.16 * (1 - d), soft=120)
        rect(far, px(0.355), py(0.20), px(0.365), py(0.78), C(70, 64, 60))
        rect(far, px(0.20), py(0.62), px(0.66), py(0.82), C(122, 106, 96))                   # 沙发
        disc(far, px(0.22), py(0.66), 50, 60, C(122, 106, 96))
        disc(far, px(0.64), py(0.66), 50, 60, C(122, 106, 96))
        rect(far, px(0.20), py(0.62), px(0.66), py(0.635), C(150, 134, 122))
        disc(far, px(0.10), py(0.62), 70, 130, C(70, 98, 72), 0.9)                         # 绿植
        disc(far, px(0.08), py(0.52), 50, 70, C(92, 124, 86), 0.8)
        col = _blurmix(col, far, np.ones_like(g), 3.0)
        disc(col, px(0.46), py(0.04), 120, 18, C(250, 246, 232), 0.9)                     # 吸顶灯
        mulf(col, (1.0 - 0.20 * sm(0.70, 1.0, g)).astype(np.float32))
        # 厚窗帘（左，带褶）+ 纱帘（右，半透）
        cl = cov1(Xs, px(0.0), px(0.24))
        fold = 0.84 + 0.16 * np.sin(ul * np.pi * 2 * 13) ** 2
        cc = new(C(216, 198, 170), hh)
        mulf(cc, (fold * (1.03 - 0.10 * g)).astype(np.float32))
        rmul(cc, px(0.236), 0, px(0.24) + 1, hh, 0.80)
        col = col * (1 - cl[..., None]) + cc * cl[..., None]
        lc = cov1(Xs, px(0.62), px(1.0)) * 0.55
        fold2 = 0.93 + 0.07 * np.sin(ul * np.pi * 2 * 21) ** 2
        lcc = new(C(240, 240, 236), hh)
        mulf(lcc, fold2.astype(np.float32))
        col = col * (1 - lc[..., None]) + lcc * lc[..., None]
        sheen = np.exp(-((ul * 0.5 + g * 0.9 - 0.62) / 0.10) ** 2)
        col = lerp(col, C(172, 190, 206), (0.20 + 0.08 * sheen + 0.10 * (1 - g) ** 2)[..., None])
    else:  # office / ribbon / punch 窗
        hz = {'office': 0.30, 'ribbon': 0.16, 'punch': 0.24}[kind]
        top = lerp(C(172, 184, 196), C(134, 148, 162), np.clip(g / hz, 0, 1)[..., None])
        lo = lerp(C(118, 132, 146), C(62, 74, 88), (np.clip((g - hz) / (1 - hz), 0, 1) ** 0.85)[..., None])
        t = sm(hz - 0.012, hz + 0.012, g)
        col = (top * (1 - t[..., None]) + lo * t[..., None]).astype(np.float32)
        # 远处：对面窗（亮带）、隔断、桌、显示器、坐着的人、绿植 → 模糊
        far = col.copy()
        wy0, wy1 = hz + 0.02, hz + 0.20
        rect(far, px(0.0), py(wy0), px(1.0), py(wy1), C(150, 168, 184), 0.55)
        for a in np.arange(0.07, 1.0, 0.17):
            rect(far, px(a), py(wy0), px(a + 0.018), py(wy1), C(92, 104, 118), 0.6)
        for (a, w_, op) in ((0.24, 0.012, 0.35), (0.63, 0.03, 0.45)):
            rect(far, px(a), py(hz), px(a + w_), py(1.0), C(70, 80, 94), op)
        dy0 = 0.62 if kind != 'ribbon' else 0.55
        rect(far, px(0.04), py(dy0), px(0.60), py(dy0 + 0.035), C(150, 160, 170), 0.55)      # 桌面受光
        rect(far, px(0.04), py(dy0 + 0.035), px(0.60), py(1.0), C(52, 60, 72), 0.45)
        for a in (0.10, 0.27, 0.44):
            rect(far, px(a), py(dy0 - 0.075), px(a + 0.085), py(dy0 - 0.004), C(44, 50, 60), 0.50)
            disc(far, px(a + 0.12), py(dy0 - 0.05), 26, 30, C(52, 58, 68), 0.35)             # 人头
            disc(far, px(a + 0.12), py(dy0 + 0.02), 60, 44, C(52, 58, 68), 0.30)
        for (ox, oy, rx, ry, c_) in ((0.0, 0.05, 58, 70, (50, 80, 62)), (-0.035, 0.0, 40, 50, (60, 94, 70)), (0.035, -0.01, 38, 52, (56, 90, 66)),
                                     (0.0, -0.04, 34, 44, (66, 100, 74)), (-0.02, 0.08, 40, 40, (48, 76, 60)), (0.03, 0.07, 36, 40, (52, 82, 62))):
            disc(far, px(0.86 + ox), py(dy0 + oy), rx, ry, C(*c_), 0.55)
        rect(far, px(0.84), py(dy0 + 0.12), px(0.88), py(dy0 + 0.20), C(80, 80, 82), 0.5)
        col = _blurmix(col, far, sm(hz - 0.05, hz, g), 3.5)
        # 近处：天花灯带（透视：越往里越细越密、越往中间收）
        for i in range(6):
            gi = hz * (1.0 - 1.0 / (1.0 + 0.55 * (i + 0.35)))
            th = max(0.004, 0.020 * (1.0 - gi / hz) ** 1.4)
            op = 0.85 - 0.08 * i
            s = 1.0 - 0.45 * gi / hz
            for (a, b) in ((0.07, 0.42), (0.58, 0.93)):
                a2, b2 = 0.5 + (a - 0.5) * s, 0.5 + (b - 0.5) * s
                blend(col, C(236, 244, 248), bx(a2, b2, gi, gi + th) * op)
            if i == 0:
                for (a, b) in ((0.07, 0.42), (0.58, 0.93)):
                    dmul(col, px((a + b) / 2), py(gi + th) + 30, (b - a) * GW * 0.6, 70, 1.06, soft=40)
        mulf(col, (1.0 - 0.22 * sm(0.74, 1.0, g)).astype(np.float32))
        # 百叶（两段不同高度）
        bl = {'office': ((0.0, 0.5, 0.24), (0.5, 1.0, 0.17)),
              'ribbon': ((0.0, 0.5, 0.40), (0.5, 1.0, 0.28)),
              'punch': ()}[kind]
        for (a, b, yb) in bl:
            c = bx(a, b, 0.0, yb)
            ph_ = 12.0
            tt = (Gp % ph_) / ph_
            slat = np.where(tt < 0.16, 0.80, np.where(tt < 0.30, 1.10, 1.0 - 0.10 * (tt - 0.3)))
            bc = new(C(176, 186, 194), hh)
            mulf(bc, (slat * (1.02 - 0.06 * g / max(yb, 0.01))).astype(np.float32))
            col = col * (1 - 0.70 * c[..., None]) + bc * 0.70 * c[..., None]
            blend(col, C(120, 128, 138), bx(a, b, yb - 0.010, yb) * 0.9)
            blend(col, C(196, 204, 210), bx(a, b, yb - 0.010, yb - 0.007) * 0.8)
            rmul(col, px(a), py(yb), px(b), py(yb) + 18, lambda yy, xx: 0.90 + 0.10 * yy)
        if kind == 'punch':
            cl = cov1(Xs, px(0.0), px(0.26))
            fold = 0.84 + 0.16 * np.sin(ul * np.pi * 2 * 11) ** 2
            cc = new(C(212, 206, 194), hh)
            mulf(cc, (fold * (1.03 - 0.12 * g)).astype(np.float32))
            rmul(cc, px(0.255), 0, px(0.26) + 1, hh, 0.80)
            col = col * (1 - 0.92 * cl[..., None]) + cc * 0.92 * cl[..., None]
            lc = cov1(Xs, px(0.70), px(1.0)) * 0.40
            lcc = new(C(236, 238, 238), hh)
            mulf(lcc, (0.93 + 0.07 * np.sin(ul * np.pi * 2 * 19) ** 2).astype(np.float32))
            col = col * (1 - lc[..., None]) + lcc * lc[..., None]
        # 玻璃反光：上方天光、两道斜向柔光带
        s1 = np.exp(-((ul * 0.55 + g * 0.85 - 0.60) / 0.11) ** 2)
        s2 = np.exp(-((ul * 0.55 + g * 0.85 - 0.86) / 0.035) ** 2)
        col = lerp(col, C(182, 202, 216), (0.08 + 0.14 * (1 - sm(0.0, 0.45, g)) + 0.13 * s1 + 0.10 * s2)[..., None])
    m = cov1(Xs, gx0, gx1) * cov1(Gp + gy0, gy0, gy1)
    sub[:] = sub * (1 - m[..., None]) + col * m[..., None]
    a = np.zeros((W, W), np.float32)
    a[y0:y1] = m
    return a


def hbar(img, y0, y1, col, hi=1.35, lo=0.62, x0=0.0, x1=W):
    """横向型材：上沿亮、下沿暗。"""
    h = y1 - y0
    rect(img, x0, y0, x1, y1, lambda yy, xx: (np.asarray(col) * np.where(yy < 2.5 / h, hi, np.where(yy > 1 - 3.0 / h, lo, 1.06 - 0.12 * yy))[..., None]).astype(np.float32))


def vbar(img, x0, x1, y0, y1, col, hi=1.30, lo=0.62):
    """竖向型材：左亮右暗（光从左上来）。"""
    w = x1 - x0
    rect(img, x0, y0, x1, y1, lambda yy, xx: (np.asarray(col) * np.where(xx < 2.5 / w, hi, np.where(xx > 1 - 3.0 / w, lo, 1.08 - 0.12 * xx))[..., None]).astype(np.float32))


def shadow_below(img, y, x0, x1, depth, k=0.30):
    rmul(img, x0, y, x1, y + depth, lambda yy, xx: 1.0 - k * (1.0 - yy) ** 1.6)


def shadow_right(img, x, y0, y1, depth, k=0.30):
    rmul(img, x, y0, x + depth, y1, lambda yy, xx: 1.0 - k * (1.0 - xx) ** 1.6)


def shadow_left(img, x, y0, y1, depth, k=0.20):
    rmul(img, x - depth, y0, x, y1, lambda yy, xx: 1.0 - k * xx ** 1.6)


# ---------------------------------------------------------------- 6 幕墙单元
def L6():
    alu = C(188, 194, 202)
    img = new(alu)
    m = 0.024 * W                                    # 每边半根竖框
    gy0, gy1 = 0.012 * W, 0.805 * W
    a = interior(img, gy0, gy1, m, W - m, 'office', 60)
    # 上部亮子横档
    ty = 0.165 * W
    hbar(img, ty, ty + 0.011 * W, alu)
    shadow_below(img, ty + 0.011 * W, m, W - m, 16, 0.28)
    a[int(ty):int(math.ceil(ty + 0.011 * W)) + 1, :] *= 1.0 - cov1(Y[int(ty):int(math.ceil(ty + 0.011 * W)) + 1, :], ty, ty + 0.011 * W)
    # 层间实板（背漆玻璃 / 铝板）
    sy0, sy1 = 0.825 * W, 0.986 * W
    rect(img, 0, sy0, W, sy1, lambda yy, xx: lerp(C(84, 92, 102), C(62, 68, 78), yy[..., None]).astype(np.float32))
    rmul(img, 0, sy0, W, sy1, lambda yy, xx: 1.0 + 0.10 * np.exp(-((xx * 0.4 + yy - 0.45) / 0.10) ** 2))
    # 实板中间一道浅横缝
    rmul(img, 0, sy0 + (sy1 - sy0) * 0.5 - 2, W, sy0 + (sy1 - sy0) * 0.5 + 1, 0.70)
    rmul(img, 0, sy0 + (sy1 - sy0) * 0.5 + 1, W, sy0 + (sy1 - sy0) * 0.5 + 3, 1.15)
    # 横框：玻璃下沿（窗台横档）
    hbar(img, gy1, sy0, alu, 1.40, 0.60)
    shadow_below(img, sy0, 0, W, 20, 0.30)
    # 顶 / 底：层间横框各半根
    hbar(img, 0, gy0, alu, 1.0, 0.55)
    shadow_below(img, gy0, m, W - m, 26, 0.34)
    hbar(img, sy1, W, alu, 1.40, 1.0)
    # 竖框：左边 = 上一根的右半（面 + 暗边），右边 = 下一根的左半（亮边 + 面）
    rect(img, 0, 0, m, W, lambda yy, xx: (alu * np.where(xx > 1 - 6 / m, 0.58, 1.02 - 0.10 * xx)[..., None]).astype(np.float32))
    rect(img, W - m, 0, W, W, lambda yy, xx: (alu * np.where(xx < 5 / m, 1.42, 1.14 - 0.10 * xx)[..., None]).astype(np.float32))
    rmul(img, 0, 0, 2.5, W, 0.55)                     # 压盖中缝
    rmul(img, W - 2.5, 0, W, W, 0.55)
    shadow_right(img, m, gy0, sy0, 22, 0.32)          # 竖框在玻璃上的投影
    shadow_left(img, W - m, gy0, sy0, 8, 0.12)
    a *= cov1(X, m, W - m)
    return img, a


# ---------------------------------------------------------------- 7 带形窗
def L7():
    wall = C(208, 210, 210)
    img = new(wall)
    f = 1.0 + 0.018 * (fbm(4, 3, 71) - 0.5) * 2.0
    f *= 1.0 + 0.008 * (fbm(64, 2, 72) - 0.5) * 2.0
    mulf(img, f.astype(np.float32))
    # ALC 板横缝（600 mm 左右）
    for jy in (0.0, 0.155, 0.87):
        rmul(img, 0, jy * W - 1.5, W, jy * W + 1.5, 0.74)
        rmul(img, 0, jy * W + 1.5, W, jy * W + 4.0, 1.05)
    gy0, gy1 = 0.315 * W, 0.735 * W
    fw = 0.009 * W
    a = interior(img, gy0, gy1, 0, W, 'ribbon', 70)
    frame = C(150, 156, 164)
    # 窗头：上口阴影（退进的窗洞顶面）
    rect(img, 0, gy0 - 0.016 * W, W, gy0, lambda yy, xx: lerp(C(150, 152, 154), C(118, 120, 124), yy[..., None]).astype(np.float32))
    hbar(img, gy0, gy0 + 0.012 * W, frame, 1.1, 0.6)
    shadow_below(img, gy0 + 0.012 * W, 0, W, 34, 0.34)
    # 竖框（跨边各半根）
    rect(img, 0, gy0, fw, gy1, lambda yy, xx: (frame * np.where(xx > 1 - 4 / fw, 0.62, 1.0)[..., None]).astype(np.float32))
    rect(img, W - fw, gy0, W, gy1, lambda yy, xx: (frame * np.where(xx < 4 / fw, 1.40, 1.08)[..., None]).astype(np.float32))
    shadow_right(img, fw, gy0, gy1, 14, 0.22)
    # 窗台（挑出）+ 下方投影
    hbar(img, gy1 - 0.012 * W, gy1, frame, 1.3, 0.7)
    rect(img, 0, gy1, W, gy1 + 0.014 * W, lambda yy, xx: (C(226, 228, 228) * np.where(yy < 0.25, 1.10, 1.0 - 0.10 * yy)[..., None]).astype(np.float32))
    shadow_below(img, gy1 + 0.014 * W, 0, W, 46, 0.30)
    a *= cov1(X, fw, W - fw) * (1.0 - cov1(Y, gy0 - 0.016 * W, gy0 + 0.012 * W)) * (1.0 - cov1(Y, gy1 - 0.012 * W, gy1 + 1))
    # 很淡的楼层间渐变（上沿受光）
    rmul(img, 0, 0, W, gy0 - 0.016 * W, lambda yy, xx: 1.02 - 0.03 * yy)
    rmul(img, 0, gy1 + 0.014 * W, W, W, lambda yy, xx: 1.0 - 0.025 * yy)
    return img, a


# ---------------------------------------------------------------- 8 单窗
def L8():
    wall = C(230, 224, 210)
    img = new(wall)
    f = 1.0 + 0.020 * (fbm(4, 3, 81) - 0.5) * 2.0
    f *= 1.0 + 0.010 * (fbm(128, 2, 82) - 0.5) * 2.0
    f *= 1.015 - 0.03 * (Y / W)
    mulf(img, f.astype(np.float32))
    ox0, ox1 = 0.245 * W, 0.755 * W      # 洞口
    oy0, oy1 = 0.300 * W, 0.725 * W
    s = 0.038 * W                        # 窗套宽
    # 窗套外缘投影 + 窗套
    shadow_below(img, oy1 + s * 0.2, ox0 - s, ox1 + s, 20, 0.18)
    shadow_right(img, ox1 + s, oy0 - s, oy1, 16, 0.18)
    rect(img, ox0 - s, oy0 - s, ox1 + s, oy1, lambda yy, xx: (C(240, 236, 226) * (1.03 - 0.04 * yy)[..., None]).astype(np.float32))
    rmul(img, ox0 - s, oy0 - s, ox1 + s, oy0 - s + 4, 1.06)          # 窗套上沿亮
    rmul(img, ox0 - s, oy0 - s, ox0 - s + 3, oy1, 1.05)
    rmul(img, ox1 + s - 3, oy0 - s, ox1 + s, oy1, 0.88)
    # 窗台：挑出、上亮、下投影
    sy0, sy1 = oy1, oy1 + 0.024 * W
    rect(img, ox0 - s * 1.5, sy0, ox1 + s * 1.5, sy1, lambda yy, xx: (C(236, 232, 222) * np.where(yy < 0.22, 1.08, 0.96 - 0.08 * yy)[..., None]).astype(np.float32))
    shadow_below(img, sy1, ox0 - s * 1.5, ox1 + s * 1.5, 40, 0.32)
    shadow_right(img, ox1 + s * 1.5, sy0, sy1 + 30, 10, 0.20)
    # 窗台两端极淡的流痕
    for ex in (ox0 - s * 1.2, ox1 + s * 1.2):
        rmul(img, ex - 14, sy1 + 30, ex + 14, W * 0.99, lambda yy, xx: 1.0 - 0.03 * (1 - yy) * np.exp(-((xx - 0.5) / 0.3) ** 2))
    # 洞口侧壁（左暗右亮）+ 顶壁暗
    rv = 0.016 * W
    rect(img, ox0, oy0, ox0 + rv, oy1, C(168, 164, 154))
    rect(img, ox1 - rv, oy0, ox1, oy1, C(222, 216, 204))
    rect(img, ox0, oy0, ox1, oy0 + rv, C(150, 146, 138))
    # 玻璃
    fx0, fx1, fy0, fy1 = ox0 + rv, ox1 - rv, oy0 + rv, oy1
    a = interior(img, fy0, fy1, fx0, fx1, 'punch', 80)
    fr = C(196, 200, 206)
    t = 0.014 * W
    ty = fy0 + (fy1 - fy0) * 0.26                    # 上亮子横档
    mid = (fx0 + fx1) / 2
    # 外框
    hbar(img, fy0, fy0 + t, fr, x0=fx0, x1=fx1)
    hbar(img, fy1 - t, fy1, fr, 1.3, 0.7, fx0, fx1)
    vbar(img, fx0, fx0 + t, fy0, fy1, fr)
    vbar(img, fx1 - t, fx1, fy0, fy1, fr)
    hbar(img, ty, ty + t, fr, x0=fx0, x1=fx1)
    # 两扇推拉 / 内开扇：中梃两根错开
    vbar(img, mid - t * 1.1, mid - t * 0.1, ty + t, fy1 - t, fr)
    vbar(img, mid - t * 0.1, mid + t * 0.9, ty + t, fy1 - t, fr * 0.96)
    for (x0_, x1_) in ((fx0 + t, mid - t * 1.1), (mid + t * 0.9, fx1 - t)):
        shadow_below(img, ty + t, x0_, x1_, 14, 0.30)
        shadow_right(img, x0_, ty + t, fy1 - t, 12, 0.25)
        rect(img, x0_ + t * 0.0, ty + t, x1_, ty + t + 6, fr * 0.9, 0.6)     # 扇框内缘
    shadow_below(img, fy0 + t, fx0 + t, fx1 - t, 14, 0.30)
    shadow_right(img, fx0 + t, fy0 + t, ty, 12, 0.25)
    # 把手
    rect(img, mid + t * 0.25, ty + (fy1 - ty) * 0.48, mid + t * 0.65, ty + (fy1 - ty) * 0.48 + 46, C(90, 92, 96))
    a *= 1.0 - cov1(X, fx0 - 1, fx0 + t) * cov1(Y, fy0, fy1)
    a *= 1.0 - cov1(X, fx1 - t, fx1 + 1) * cov1(Y, fy0, fy1)
    a *= 1.0 - cov1(Y, fy0 - 1, fy0 + t)
    a *= 1.0 - cov1(Y, fy1 - t, fy1 + 1)
    a *= 1.0 - cov1(Y, ty, ty + t)
    a *= 1.0 - cov1(X, mid - t * 1.1, mid + t * 0.9) * cov1(Y, ty, fy1)
    return img, a


# ---------------------------------------------------------------- 9 公寓
def L9():
    wall = C(198, 200, 200)
    img = new(wall)
    f = 1.0 + 0.020 * (fbm(4, 3, 91) - 0.5) * 2.0
    f *= 1.0 + 0.008 * (fbm(128, 2, 92) - 0.5) * 2.0
    mulf(img, f.astype(np.float32))
    ox0, ox1 = 0.075 * W, 0.925 * W
    oy0, oy1 = 0.105 * W, 0.935 * W
    # 梁底 / 楼板边（顶部、底部）
    rmul(img, 0, 0, W, 0.008 * W, 1.06)
    rmul(img, 0, oy1, W, oy1 + 3, 1.10)
    # 墙垛竖向浅缝（跨边）
    rmul(img, 0, 0, 2.0, W, 0.80)
    rmul(img, W - 2.0, 0, W, W, 0.80)
    # 洞口侧壁
    rv = 0.014 * W
    rect(img, ox0, oy0, ox0 + rv, oy1, C(160, 162, 164))
    rect(img, ox1 - rv, oy0, ox1, oy1, C(206, 208, 208))
    rect(img, ox0, oy0, ox1, oy0 + rv * 1.4, C(132, 134, 136))
    fx0, fx1, fy0, fy1 = ox0 + rv, ox1 - rv, oy0 + rv * 1.4, oy1
    a = interior(img, fy0, fy1, fx0, fx1, 'home', 90)
    fr = C(92, 94, 98)
    t = 0.016 * W
    mid = (fx0 + fx1) / 2
    hbar(img, fy0, fy0 + t, fr, 1.6, 0.7, fx0, fx1)
    hbar(img, fy1 - t * 1.3, fy1, fr, 1.6, 0.8, fx0, fx1)
    vbar(img, fx0, fx0 + t, fy0, fy1, fr, 1.6)
    vbar(img, fx1 - t, fx1, fy0, fy1, fr, 1.6)
    vbar(img, mid - t * 1.1, mid - t * 0.1, fy0 + t, fy1 - t, fr, 1.7)
    vbar(img, mid - t * 0.1, mid + t * 0.9, fy0 + t, fy1 - t, fr * 1.05, 1.7)
    shadow_below(img, fy0 + t, fx0 + t, fx1 - t, 18, 0.30)
    shadow_right(img, fx0 + t, fy0 + t, fy1, 14, 0.25)
    shadow_right(img, mid + t * 0.9, fy0 + t, fy1, 12, 0.22)
    # 推拉门把手
    rect(img, mid - t * 0.85, fy0 + (fy1 - fy0) * 0.52, mid - t * 0.35, fy0 + (fy1 - fy0) * 0.52 + 60, C(170, 172, 176))
    a *= 1.0 - cov1(X, fx0 - 1, fx0 + t) * cov1(Y, fy0, fy1)
    a *= 1.0 - cov1(X, fx1 - t, fx1 + 1) * cov1(Y, fy0, fy1)
    a *= 1.0 - cov1(Y, fy0 - 1, fy0 + t)
    a *= 1.0 - cov1(Y, fy1 - t * 1.3, fy1 + 1)
    a *= 1.0 - cov1(X, mid - t * 1.1, mid + t * 0.9) * cov1(Y, fy0, fy1)
    # 上方阳台板在墙和窗上的柔和投影
    rmul(img, 0, 0, W, 0.30 * W, lambda yy, xx: 1.0 - 0.16 * (1.0 - yy) ** 1.5)
    return img, a


# ---------------------------------------------------------------- 10 店面
def L10():
    dark = C(48, 50, 56)
    img = new(dark)
    hy = 0.125 * W                       # 门头框
    by = 0.955 * W                       # 踢脚
    # 门头：深色框，上沿亮，下沿灯槽
    rect(img, 0, 0, W, hy, lambda yy, xx: (dark * (1.10 - 0.16 * yy)[..., None]).astype(np.float32))
    rmul(img, 0, 0, W, 5, 1.8)
    rmul(img, 0, hy * 0.5 - 2, W, hy * 0.5 + 2, 0.7)
    rmul(img, 0, hy * 0.5 + 2, W, hy * 0.5 + 4, 1.4)
    rect(img, 0, hy - 18, W, hy - 8, C(250, 232, 196), 0.9)          # 灯槽
    rect(img, 0, hy - 8, W, hy, C(36, 36, 40))
    fw = 0.012 * W
    a = interior(img, hy, by, fw, W - fw, 'shop', 100)
    fr = C(52, 54, 60)
    # 上亮子横档
    ty = 0.30 * W
    hbar(img, ty, ty + 0.012 * W, fr, 1.9, 0.6)
    shadow_below(img, ty + 0.012 * W, fw, W - fw, 14, 0.22)
    vbar(img, 0, fw, hy, by, fr, 1.0, 0.6)
    rect(img, W - fw, hy, W, by, lambda yy, xx: (fr * np.where(xx < 4 / fw, 2.2, 1.1)[..., None]).astype(np.float32))
    shadow_right(img, fw, hy, by, 16, 0.25)
    shadow_below(img, hy, fw, W - fw, 26, 0.30)
    # 门把（竖长）
    rect(img, W * 0.47, W * 0.52, W * 0.477, W * 0.78, C(200, 200, 204))
    rect(img, W * 0.523, W * 0.52, W * 0.530, W * 0.78, C(200, 200, 204))
    rmul(img, W * 0.4985, ty + 0.012 * W, W * 0.5015, by, 0.6)          # 两扇门之间细缝
    # 踢脚
    rect(img, 0, by, W, W, lambda yy, xx: (C(70, 72, 76) * np.where(yy < 0.08, 1.7, 1.0 - 0.15 * yy)[..., None]).astype(np.float32))
    a *= 1.0 - cov1(Y, ty, ty + 0.012 * W)
    a *= cov1(X, fw, W - fw)
    a *= 1.0 - cov1(X, W * 0.47, W * 0.477) * cov1(Y, W * 0.52, W * 0.78)
    a *= 1.0 - cov1(X, W * 0.523, W * 0.530) * cov1(Y, W * 0.52, W * 0.78)
    return img, a


# ---------------------------------------------------------------- 11 横百叶 3 m
def L11():
    ppm = W / 3.0
    P = W / 30.0                   # 100 mm 一片
    t = (Y % P) / P
    k = (Y // P).astype(np.int32) % 30
    rng = np.random.default_rng(111)
    tone = rng.uniform(-0.015, 0.015, 30).astype(np.float32)
    base = C(162, 166, 170)
    img = new(base)
    # 叶片剖面：缝（暗）→ 上沿亮 → 斜面渐暗 → 前沿亮线 → 下方投影
    f = np.where(t < 0.12, 0.36,
        np.where(t < 0.18, 1.32,
        np.where(t < 0.64, 1.10 - 0.36 * (t - 0.18) / 0.46,
        np.where(t < 0.70, 1.18, 0.50 - 0.12 * (t - 0.70) / 0.30))))
    f = f * (1.0 + tone[k])
    f *= 1.0 + 0.02 * (fbm(6, 3, 112) - 0.5) * 2.0
    mulf(img, f.astype(np.float32))
    # 后面的竖龙骨（只在缝里看得见）
    gap = (t < 0.12) | (t > 0.70)
    for mx in (0.0, 1.5):
        x0 = mx * ppm
        c = cov1(X, x0 - 14, x0 + 14) * gap
        blend(img, C(96, 100, 106) * 0.8, c.astype(np.float32))
    return img, np.ones((W, W), np.float32)


# ---------------------------------------------------------------- 12 屋面 8 m
def L12():
    ppm = W / 8.0
    img = new(C(172, 175, 173))
    f = 1.0 + 0.025 * (fbm(4, 3, 121) - 0.5) * 2.0
    f *= 1.0 + 0.012 * (fbm(64, 2, 122) - 0.5) * 2.0
    pond = fbm(8, 3, 123)
    f *= 1.0 - 0.025 * sm(0.45, 0.80, pond)                         # 很淡的积水痕
    sh = ppm                                                       # 1 m 宽卷材
    dy = Y % sh
    row = (Y // sh).astype(np.int32) % 8
    rng = np.random.default_rng(124)
    tone = rng.uniform(-0.02, 0.02, 8).astype(np.float32)
    f *= 1.0 + tone[row]
    # 搭接缝：暗线 + 搭接亮条 + 下沿影
    f *= 1.0 - 0.22 * cov1(dy, 0, 3) + 0.06 * cov1(dy, 3, 18) - 0.07 * cov1(dy, 18, 22)
    mulf(img, f.astype(np.float32))
    # 每条卷材的端部接缝（错开）
    ends = rng.uniform(0, W, 8)
    for r in range(8):
        x = ends[r]
        rmul(img, x - 2, r * sh, x + 1, (r + 1) * sh, 0.78)
        rmul(img, x + 1, r * sh, x + 14, (r + 1) * sh, 1.05)
    # 检修通道：600 mm 宽混凝土步道砖
    px0 = 5.5 * ppm
    pw = 0.6 * ppm
    rect(img, px0 - 4, 0, px0 + pw + 4, W, C(120, 122, 122), 0.5)
    pv = 0.3 * ppm
    rngp = np.random.default_rng(125)
    for j in range(int(round(W / pv))):
        for i in range(2):
            c = C(196, 192, 184) * rngp.uniform(0.95, 1.04)
            x0 = px0 + i * pv + 3
            y0 = j * pv + 3
            rect(img, x0, y0, x0 + pv - 6, y0 + pv - 6, lambda yy, xx, c=c: (c * (1.04 - 0.08 * yy)[..., None]).astype(np.float32))
            rmul(img, x0, y0, x0 + pv - 6, y0 + 3, 1.08)
    # 修补块
    rect(img, 1.2 * ppm, 2.3 * ppm, 2.3 * ppm, 3.0 * ppm, C(164, 168, 168), 0.9)
    rmul(img, 1.2 * ppm, 2.3 * ppm, 2.3 * ppm, 2.3 * ppm + 3, 0.8)
    rmul(img, 1.2 * ppm, 3.0 * ppm - 3, 2.3 * ppm, 3.0 * ppm, 0.85)
    # 排水口：周围水渍、方形集水槽、圆形格栅
    cx, cy = 2.6 * ppm, 6.2 * ppm
    dmul(img, cx, cy, 0.75 * ppm, 0.75 * ppm, lambda d: 0.86 + 0.14 * d, soft=60)
    rect(img, cx - 0.2 * ppm, cy - 0.2 * ppm, cx + 0.2 * ppm, cy + 0.2 * ppm, C(118, 120, 120))
    rmul(img, cx - 0.2 * ppm, cy - 0.2 * ppm, cx + 0.2 * ppm, cy - 0.2 * ppm + 4, 0.7)
    disc(img, cx, cy, 0.13 * ppm, 0.13 * ppm, C(66, 68, 70))
    disc(img, cx, cy, 0.10 * ppm, 0.10 * ppm, None,
         fn=lambda nx, ny, d: (C(150, 152, 150) * (0.55 + 0.45 * (np.abs(np.sin(np.arctan2(ny, nx) * 6)) > 0.35) * (1.0 - 0.3 * np.clip(ny, 0, 1)))[..., None]).astype(np.float32))
    disc(img, cx, cy, 0.035 * ppm, 0.035 * ppm, C(170, 172, 170))
    return img, np.ones((W, W), np.float32)


# ---------------------------------------------------------------- 13 设备小图集
def L13():
    img = new(C(200, 200, 196))
    Q = W // 2
    # --- 左上：空调外机正面（按 0.8 m × 0.6 m 的面画）
    q = new(C(226, 225, 218), Q, Q)
    sxm, sym = Q / 0.8, Q / 0.6                     # 每米像素
    f = (1.03 - 0.06 * (_g[:Q, None] / Q)).astype(np.float32)
    q *= np.repeat(f, Q, axis=1)[..., None]
    rmul(q, 0, 0, Q, 6, 1.06)
    rmul(q, 0, Q - 10, Q, Q, 0.70)
    rmul(q, 0, 0, 6, Q, 1.04)
    rmul(q, Q - 8, 0, Q, Q, 0.80)
    fx, fy, fr = 0.31 * sxm, 0.30 * sym, 0.225
    disc(q, fx, fy + 3, (fr + 0.018) * sxm, (fr + 0.018) * sym, C(160, 160, 154))              # 外圈阴影
    disc(q, fx, fy, (fr + 0.016) * sxm, (fr + 0.016) * sym, None,
         fn=lambda nx, ny, d: (C(232, 231, 226) * (1.05 - 0.12 * ny)[..., None]).astype(np.float32))
    disc(q, fx, fy, fr * sxm, fr * sym, C(36, 40, 44))
    # 风扇叶（三片，较亮的灰）

    def blades(nx, ny, d):
        ang = np.arctan2(ny, nx) + d * 1.4
        b = (np.cos(ang * 3) > 0.25) & (d > 0.16)
        out = np.where(b[..., None], C(84, 88, 94) * (1.0 - 0.25 * d)[..., None], C(30, 33, 37))
        return out.astype(np.float32)
    disc(q, fx, fy, fr * 0.96 * sxm, fr * 0.96 * sym, None, fn=blades)
    # 格栅：同心圆 + 辐条

    def grille(nx, ny, d):
        rings = (np.abs(((d * fr / 0.017) % 1.0) - 0.5) < 0.14)
        ang = np.arctan2(ny, nx)
        spokes = np.abs(((ang / (2 * np.pi) * 4) % 1.0) - 0.5) > 0.47
        m = (rings | spokes) & (d > 0.15)
        sh = 1.05 - 0.20 * np.clip(ny, -1, 1)
        out = np.where(m[..., None], C(196, 196, 192) * sh[..., None], np.nan)
        return out.astype(np.float32)
    # 用 nan 当「不画」：先算好再合
    tmp = q.copy()
    disc(tmp, fx, fy, fr * sxm, fr * sym, None, fn=grille)
    bad = np.isnan(tmp).any(axis=2)
    tmp[bad] = q[bad]
    q = tmp
    disc(q, fx, fy, 0.045 * sxm, 0.045 * sym, C(214, 214, 208))
    disc(q, fx - 2, fy - 2, 0.02 * sxm, 0.02 * sym, C(236, 236, 230))
    # 右侧：铭牌、检修盖、出风格条
    rect(q, 0.62 * sxm, 0.07 * sym, 0.73 * sxm, 0.10 * sym, C(178, 180, 182))
    rect(q, 0.625 * sxm, 0.077 * sym, 0.69 * sxm, 0.083 * sym, C(120, 124, 130))
    x0, x1, y0, y1 = 0.60 * sxm, 0.77 * sxm, 0.16 * sym, 0.50 * sym
    rmul(q, x0, y0, x1, y0 + 3, 0.72)
    rmul(q, x0, y1 - 3, x1, y1, 1.08)
    rmul(q, x0, y0, x0 + 3, y1, 0.75)
    rmul(q, x1 - 3, y0, x1, y1, 1.06)
    for i in range(7):
        yy = (0.36 + i * 0.018) * sym
        rect(q, 0.63 * sxm, yy, 0.74 * sxm, yy + 0.008 * sym, C(120, 122, 124))
    rect(q, 0.735 * sxm, 0.23 * sym, 0.745 * sxm, 0.30 * sym, C(150, 152, 150))
    img[:Q, :Q] = q
    # --- 右上：通风百叶
    q = new(C(150, 154, 158), Q, Q)
    b = 0.07 * Q
    rmul(q, 0, 0, Q, 5, 1.25)
    rmul(q, 0, 0, 5, Q, 1.15)
    rmul(q, Q - 6, 0, Q, Q, 0.70)
    rmul(q, 0, Q - 6, Q, Q, 0.65)
    rmul(q, b - 4, b - 4, Q - b + 4, b, 0.60)
    n = 13
    P = (Q - 2 * b) / n
    yy_ = (np.arange(Q, dtype=np.float32) + 0.5)
    t = ((yy_ - b) % P) / P
    prof = np.where(t < 0.15, 0.30, np.where(t < 0.22, 1.35, np.where(t < 0.72, 1.12 - 0.40 * (t - 0.22) / 0.5, np.where(t < 0.78, 1.20, 0.40))))
    blk = np.repeat(prof[:, None], Q, axis=1).astype(np.float32)
    inner = (cov1(_g[:Q], b, Q - b)[:, None] * cov1(_g[:Q], b, Q - b)[None, :])
    q *= (1.0 + (blk - 1.0) * inner)[..., None]
    shadow_right(q, b, b, Q - b, 12, 0.25)
    img[:Q, Q:] = q
    # --- 左下：配电箱 / 设备侧板
    q = new(C(184, 186, 180), Q, Q)
    q *= (1.03 - 0.07 * (_g[:Q, None] / Q)).astype(np.float32)[..., None]
    m = 0.05 * Q
    rmul(q, 0, 0, Q, 5, 1.10)
    rmul(q, 0, Q - 6, Q, Q, 0.70)
    rmul(q, Q - 6, 0, Q, Q, 0.80)
    for (x0, x1) in ((m, Q / 2 - 3), (Q / 2 + 3, Q - m)):
        rmul(q, x0, m, x1, m + 3, 0.70)
        rmul(q, x0, Q - m - 3, x1, Q - m, 1.10)
        rmul(q, x0, m, x0 + 3, Q - m, 0.74)
        rmul(q, x1 - 3, m, x1, Q - m, 1.08)
    rect(q, Q / 2 - 3, m, Q / 2 + 3, Q - m, C(90, 92, 90))
    for hy in (0.18, 0.78):                          # 铰链
        rect(q, m - 10, hy * Q, m + 6, hy * Q + 46, C(110, 112, 110))
        rect(q, Q - m - 6, hy * Q, Q - m + 10, hy * Q + 46, C(110, 112, 110))
    for hx in (Q / 2 - 34, Q / 2 + 22):              # 把手
        rect(q, hx, 0.44 * Q, hx + 12, 0.56 * Q, C(70, 72, 74))
        rect(q, hx, 0.44 * Q, hx + 4, 0.56 * Q, C(150, 152, 150))
    for i in range(6):                               # 通风缝
        yy = (0.80 + i * 0.022) * Q
        for (x0, x1) in ((0.16 * Q, 0.36 * Q), (0.64 * Q, 0.84 * Q)):
            rect(q, x0, yy, x1, yy + 9, C(70, 72, 72))
            rect(q, x0, yy + 9, x1, yy + 11, C(220, 222, 216))
    # 警示三角（无字）
    tri = np.zeros((Q, Q), np.uint8)
    cx, cy, s = 0.26 * Q, 0.20 * Q, 0.10 * Q
    pts = np.array([[cx, cy - s], [cx - s * 1.1, cy + s * 0.8], [cx + s * 1.1, cy + s * 0.8]], np.int32)
    cv2.fillPoly(tri, [pts], 255, lineType=cv2.LINE_AA)
    tri2 = np.zeros((Q, Q), np.uint8)
    s2 = s * 0.78
    pts2 = np.array([[cx, cy - s2 + 6], [cx - s2 * 1.1 + 4, cy + s2 * 0.8 - 2], [cx + s2 * 1.1 - 4, cy + s2 * 0.8 - 2]], np.int32)
    cv2.fillPoly(tri2, [pts2], 255, lineType=cv2.LINE_AA)
    blend(q, C(30, 30, 30), tri.astype(np.float32) / 255)
    blend(q, C(246, 200, 40), tri2.astype(np.float32) / 255)
    rect(q, cx - 6, cy - s2 * 0.35, cx + 6, cy + s2 * 0.25, C(30, 30, 30))
    disc(q, cx, cy + s2 * 0.45, 7, 7, C(30, 30, 30))
    # 铭牌
    rect(q, 0.60 * Q, 0.14 * Q, 0.84 * Q, 0.26 * Q, C(238, 238, 234))
    for i in range(3):
        rect(q, 0.62 * Q, (0.165 + i * 0.03) * Q, (0.80 - 0.06 * i) * Q, (0.165 + i * 0.03) * Q + 8, C(130, 134, 140))
    img[Q:, :Q] = q
    # --- 右下：FRP 板式水箱侧板（2×2 鼓面板 + 法兰 + 螺栓）
    q = new(C(208, 214, 214), Q, Q)
    yy, xx = np.meshgrid(_g[:Q], _g[:Q], indexing='ij')
    P = Q / 2
    lu = (xx % P) / P
    lv = (yy % P) / P
    pillow = 1.0 + 0.10 * (0.5 - lu) * np.sin(np.pi * lv) + 0.12 * (0.5 - lv) * np.sin(np.pi * lu)
    pillow *= 1.0 - 0.06 * ((lu - 0.5) ** 2 + (lv - 0.5) ** 2)
    q *= pillow[..., None].astype(np.float32)
    q *= (1.0 - 0.05 * (yy / Q))[..., None].astype(np.float32)
    fl = 14.0
    for k in range(3):
        p = k * P
        rect(q, p - fl, 0, p + fl, Q, lambda a_, b_: (C(214, 220, 220) * np.where(b_ < 0.2, 1.12, np.where(b_ > 0.75, 0.78, 1.0))[..., None]).astype(np.float32))
        rect(q, 0, p - fl, Q, p + fl, lambda a_, b_: (C(214, 220, 220) * np.where(a_ < 0.2, 1.12, np.where(a_ > 0.75, 0.78, 1.0))[..., None]).astype(np.float32))
        for j in range(17):
            o = j * Q / 16
            disc(q, p, o, 4.5, 4.5, C(120, 126, 128))
            disc(q, o, p, 4.5, 4.5, C(120, 126, 128))
    img[Q:, Q:] = q
    return img, np.ones((W, W), np.float32)


# ---------------------------------------------------------------- 14 收边条（16 条横带）
def L14():
    BH = W // 16          # 128
    img = np.zeros((W, W, 3), np.float32)
    al = np.ones((W, W), np.float32)
    v = (np.arange(BH, dtype=np.float32) + 0.5) / BH
    u = (np.arange(W, dtype=np.float32) + 0.5) / W
    V, U = np.meshgrid(v, u, indexing='ij')
    Up = U * W
    Vp = V * BH

    def prof(col, stops):
        """stops: [(v, 系数), ...] 分段线性剖面。"""
        vs = [s[0] for s in stops]
        ks = [s[1] for s in stops]
        k = np.interp(V, vs, ks).astype(np.float32)
        return (np.asarray(col, np.float32) * k[..., None]).astype(np.float32)

    def brushed(seed, amt):
        n = tn(8, 64, seed, W, BH) * 0.6 + tn(32, 64, seed + 1, W, BH) * 0.4      # 拉丝纹顺着 u（横向长条）
        return (1.0 + amt * (n - 0.5) * 2.0).astype(np.float32)

    bands = []
    # 0 压顶（白色金属盖板），每 1 m 一道接缝盖板
    b = prof(C(236, 238, 238), [(0, 1.06), (0.10, 1.06), (0.11, 1.10), (0.15, 1.02), (0.80, 0.94), (0.84, 0.70), (0.90, 0.62), (0.93, 0.50), (1.0, 0.48)])
    jc = cov1(Up, -60, 60)
    b *= (1.0 + 0.05 * jc * (V < 0.84) - 0.25 * (cov1(Up, 58, 62) + cov1(Up, W - 62, W - 58)))[..., None]
    bands.append(b)
    # 1 楼板边（浅灰混凝土 + 滴水线阴影）
    b = prof(C(190, 192, 192), [(0, 1.12), (0.07, 1.12), (0.09, 1.0), (0.74, 0.96), (0.76, 0.55), (0.82, 0.55), (0.84, 0.90), (0.88, 0.78), (1.0, 0.62)])
    b *= (1.0 + 0.03 * (tn(16, 2, 141, W, BH) - 0.5) * 2)[..., None]
    b *= (1.0 + 0.012 * (tn(256, 8, 142, W, BH) - 0.5) * 2)[..., None]
    bands.append(b)
    # 2 铝竖框截面（亮银）
    b = prof(C(196, 202, 210), [(0, 0.60), (0.05, 0.85), (0.12, 1.28), (0.20, 1.20), (0.50, 1.02), (0.80, 0.86), (0.90, 0.70), (0.96, 0.52), (1.0, 0.45)])
    b *= brushed(143, 0.018)[..., None]
    bands.append(b)
    # 3 深色竖框
    b = prof(C(62, 66, 72), [(0, 0.70), (0.06, 1.15), (0.14, 1.75), (0.22, 1.30), (0.55, 1.0), (0.85, 0.82), (0.95, 0.60), (1.0, 0.55)])
    b *= brushed(144, 0.02)[..., None]
    bands.append(b)
    # 4 不锈钢栏杆顶（圆管）
    b = prof(C(186, 192, 200), [(0, 0.45), (0.08, 0.80), (0.22, 1.15), (0.30, 1.32), (0.36, 1.05), (0.55, 0.88), (0.75, 0.70), (0.86, 0.85), (0.94, 0.60), (1.0, 0.40)])
    b *= brushed(145, 0.025)[..., None]
    bands.append(b)
    # 5 黑色橡胶 / 踢脚
    b = prof(C(40, 41, 44), [(0, 1.9), (0.05, 1.9), (0.08, 1.25), (0.5, 1.0), (1.0, 0.85)])
    b *= (1.0 + 0.04 * (tn(64, 4, 146, W, BH) - 0.5) * 2)[..., None]
    bands.append(b)
    # 6 石材台阶：踏面 + 防滑槽 + 前沿 + 踢面
    b = prof(C(204, 198, 188), [(0, 1.02), (0.34, 0.96), (0.35, 1.18), (0.41, 1.10), (0.43, 0.64), (0.55, 0.78), (1.0, 0.86)])
    b *= (1.0 - 0.30 * (cov1(Vp, 0.20 * BH, 0.20 * BH + 3) + cov1(Vp, 0.27 * BH, 0.27 * BH + 3)))[..., None]
    sp = tn(1024, 64, 147, W, BH)
    b *= (1.0 - 0.07 * sm(0.78, 0.92, sp) + 0.05 * sm(0.2, 0.08, sp))[..., None]
    j = (Up % (W / 2))
    b *= (1.0 - 0.35 * cov1(j, 0, 3) + 0.05 * cov1(j, 3, 6))[..., None]
    bands.append(b)
    # 7 门头黑框（亮面）
    b = prof(C(32, 33, 36), [(0, 1.0), (0.08, 2.8), (0.13, 4.0), (0.18, 2.2), (0.30, 1.30), (0.70, 1.0), (0.86, 0.95), (0.90, 1.8), (0.93, 0.6), (1.0, 0.5)])
    b *= (1.0 + 0.12 * np.exp(-(((U * 3) % 1.0 - 0.5) / 0.25) ** 2) * (V > 0.3) * (V < 0.85))[..., None] * 0 + 1.0
    bands.append(b)
    # 8 金色门头框
    gold = C(196, 158, 86)
    b = prof(gold, [(0, 0.62), (0.06, 1.0), (0.15, 1.30), (0.22, 1.18), (0.50, 0.98), (0.78, 0.80), (0.88, 0.66), (0.95, 0.52), (1.0, 0.48)])
    hi = np.interp(V, [0, 0.12, 0.16, 0.2, 1], [0, 0, 1, 0, 0]).astype(np.float32)
    b = lerp(b, C(255, 236, 176), (0.6 * hi)[..., None])
    b *= brushed(148, 0.03)[..., None]
    bands.append(b)
    # 9 红砖带：两皮砖，砖长 250 mm
    bl = W / 4.0
    ch = BH / 2.0
    course = (Vp // ch).astype(np.int32)
    xb = (Up + (course % 2) * bl * 0.5) % W
    bi = (xb // bl).astype(np.int32)
    rng = np.random.default_rng(149)
    tone = rng.uniform(-0.10, 0.10, (2, 4)).astype(np.float32)
    hue = rng.uniform(-0.04, 0.04, (2, 4)).astype(np.float32)
    b = new(C(150, 66, 50), BH, W)
    dyb = Vp % ch
    dxb = xb % bl
    kf = 1.0 + tone[course % 2, bi % 4] + 0.05 - 0.10 * dyb / ch
    kf *= 1.0 + 0.05 * (tn(256, 16, 150, W, BH) - 0.5) * 2
    b *= kf[..., None]
    b[..., 1] *= 1.0 + hue[course % 2, bi % 4]
    mort = np.maximum(cov1(dyb, -0.5, 7), cov1(dxb, -0.5, 7))
    blend(b, C(196, 190, 178), mort.astype(np.float32))
    b *= (1.0 + 0.10 * cov1(dyb, 7, 10))[..., None]
    bands.append(b)
    # 10 黄黑警示条（45°）
    s = ((Up + Vp) % 256.0) / 256.0
    st = cov1(s * 256.0, 0, 128) * 1.0
    b = new(C(30, 30, 32), BH, W)
    blend(b, C(240, 196, 40), st.astype(np.float32))
    b *= np.interp(V, [0, 0.05, 0.08, 0.92, 0.95, 1], [1.2, 1.2, 1.0, 1.0, 0.7, 0.7]).astype(np.float32)[..., None]
    bands.append(b)
    # 11 磨砂玻璃雨棚（玻璃边 + 不锈钢边框 + 驳接爪）
    b = prof(C(214, 226, 232), [(0, 1.15), (0.07, 1.15), (0.09, 1.0), (0.70, 0.92), (0.72, 0.80), (0.74, 1.12), (0.80, 0.98), (0.86, 0.70), (1.0, 0.62)])
    b *= (1.0 + 0.015 * (tn(128, 8, 151, W, BH) - 0.5) * 2)[..., None]
    for px in (0.25, 0.75):
        disc(b, px * W, 0.40 * BH, 16, 16, C(120, 126, 132))
        disc(b, px * W - 3, 0.40 * BH - 3, 6, 6, C(220, 224, 228))
    bands.append(b)
    # 12 木纹：两块板，纹理沿 u
    b = new(C(166, 114, 72), BH, W)
    plank = (Vp // (BH / 2)).astype(np.int32)
    n1 = tn(8, 2, 152, W, BH)
    n2 = tn(64, 8, 153, W, BH)
    grain = np.sin((Vp * 0.55 + n1 * 30.0 + n2 * 5.0) * 1.3)
    kf = 1.0 + 0.07 * grain + 0.05 * (n2 - 0.5)
    kf *= np.where(plank == 0, 1.03, 0.96)
    b *= kf[..., None].astype(np.float32)
    dyp = Vp % (BH / 2)
    b *= (1.0 - 0.45 * cov1(dyp, -0.5, 3) + 0.08 * cov1(dyp, 3, 6))[..., None]
    for p_, ox in ((0, 0.0), (1, 0.5)):
        jx = (Up - ox * W) % W
        m_ = (plank == p_)
        b *= (1.0 - 0.4 * cov1(jx, -0.5, 3) * m_ - 0.0)[..., None]
    bands.append(b)
    # 13 绿植 / 花坛
    b = new(C(34, 58, 40), BH, W)
    boxy = 0.64 * BH
    rngp = np.random.default_rng(154)
    greens = [C(62, 112, 70), C(78, 132, 76), C(52, 96, 64), C(96, 146, 84)]
    for i in range(1400):
        cx = rngp.uniform(0, W)
        cy = rngp.uniform(0.02, 0.66) * BH
        r = rngp.uniform(5, 12)
        depth = cy / (0.66 * BH)
        gcol = greens[rngp.integers(4)] * (1.08 - 0.40 * depth)          # 下部在叶丛阴影里
        disc(b, cx, cy, r * 1.25, r * 0.75, None,
             fn=lambda nx, ny, d, g=gcol: (g * (1.0 + 0.25 * np.clip(-(nx * 0.4 + ny), -1, 1))[..., None]).astype(np.float32))
    for i in range(220):
        cx = rngp.uniform(0, W)
        cy = rngp.uniform(0.02, 0.35) * BH
        disc(b, cx, cy, 4.5, 2.5, C(156, 200, 120), 0.75)
    pb = prof(C(180, 180, 174), [(0, 1.0), (0.64, 1.0), (0.645, 1.18), (0.70, 1.12), (0.72, 0.78), (0.80, 0.94), (1.0, 0.86)])
    shade = np.interp(V, [0.64, 0.70, 0.76], [1, 0.75, 1.0]).astype(np.float32)
    pm = cov1(Vp, boxy, BH + 1)
    b = b * (1 - pm[..., None]) + pb * pm[..., None]
    b *= np.where((V > 0.70) & (V < 0.76), shade, 1.0)[..., None]
    bands.append(b)
    # 14 霓虹灯管（白芯，A = 发光）
    b = new(C(42, 42, 46), BH, W)
    core = np.exp(-((V - 0.5) / 0.10) ** 2)
    glow = np.exp(-((V - 0.5) / 0.22) ** 2)
    tube = cov1(Vp, 0.36 * BH, 0.64 * BH)
    b = lerp(b, C(255, 255, 255), np.clip(tube * (0.75 + 0.25 * core), 0, 1)[..., None]).astype(np.float32)
    a14 = np.clip(0.15 * glow + 0.85 * core * tube, 0, 1)
    clip_ = np.zeros_like(V)
    for cx in (0.125, 0.375, 0.625, 0.875):
        clip_ = np.maximum(clip_, cov1(Up, cx * W - 10, cx * W + 10) * cov1(Vp, 0.30 * BH, 0.70 * BH))
    b = lerp(b, C(70, 72, 76), clip_[..., None]).astype(np.float32)
    a14 *= 1.0 - 0.85 * clip_
    bands.append((b, a14.astype(np.float32)))
    # 15 LED 跑马灯点阵（A = 发光）
    b = new(C(26, 27, 30), BH, W)
    pitch = 16.0
    dxl = (Up % pitch) - pitch / 2
    dyl = (Vp % pitch) - pitch / 2
    d = np.sqrt(dxl ** 2 + dyl ** 2)
    dot = np.clip(5.5 - d + 0.5, 0, 1)
    b = lerp(b, C(255, 255, 255), dot[..., None]).astype(np.float32)
    bands.append((b, dot.astype(np.float32)))
    for k, bb in enumerate(bands):
        if isinstance(bb, tuple):
            img[k * BH:(k + 1) * BH] = bb[0]
            al[k * BH:(k + 1) * BH] = bb[1]
        else:
            img[k * BH:(k + 1) * BH] = bb
    return img, al


# ---------------------------------------------------------------- 15 阳台栏杆
def L15():
    fr = C(196, 200, 206)
    img = new(fr)
    al = np.zeros((W, W), np.float32)
    hr0, hr1 = 0.0, 0.075 * W               # 扶手
    mr0, mr1 = 0.455 * W, 0.49 * W          # 中横档
    p0, p1 = 0.49 * W, 0.935 * W            # 磨砂板
    br0 = 0.935 * W                         # 下框
    pw = 0.022 * W                          # 立柱（跨边各半）
    # 竖杆
    n = 16
    bw = 0.011 * W
    for i in range(1, n):
        cx = i / n * W
        rect(img, cx - bw / 2, hr1, cx + bw / 2, mr0, lambda yy, xx: (fr * np.where(xx < 0.3, 1.25, np.where(xx > 0.7, 0.66, 1.0))[..., None]).astype(np.float32), al=al, av=1.0)
    # 磨砂板
    def frost(yy, xx):
        c = lerp(C(222, 230, 236), C(188, 198, 208), (yy ** 1.3)[..., None])             # 上亮下略灰（透出一点室内）
        s1 = np.exp(-((xx * 0.5 + yy * 0.9 - 0.55) / 0.10) ** 2)                          # 斜向柔光
        s2 = np.exp(-((xx * 0.5 + yy * 0.9 - 0.80) / 0.03) ** 2)
        return (c * (1.0 + 0.05 * s1 + 0.04 * s2)[..., None]).astype(np.float32)
    rect(img, 0, p0, W, p1, frost, al=al, av=1.0)
    rmul(img, 0, p0, W, p0 + 24, lambda yy, xx: 0.86 + 0.14 * yy)       # 中横档在板上的影
    rmul(img, 0, p1 - 30, W, p1, lambda yy, xx: 1.0 - 0.06 * yy)         # 下沿极淡的灰
    # 玻璃夹（每块板四角）
    for cx in (0.16 * W, 0.84 * W):
        for cy in (p0 + 40, p1 - 40):
            rect(img, cx - 22, cy - 26, cx + 22, cy + 26, lambda yy, xx: (C(176, 182, 190) * np.where(yy < 0.15, 1.25, np.where(yy > 0.85, 0.7, 1.0))[..., None]).astype(np.float32))
            disc(img, cx, cy, 6, 6, C(120, 126, 134))
    # 扶手（圆角铝管）
    rect(img, 0, hr0, W, hr1, lambda yy, xx: (fr * np.interp(yy, [0, 0.12, 0.28, 0.5, 0.82, 1.0], [0.75, 1.25, 1.35, 1.05, 0.78, 0.60])[..., None]).astype(np.float32), al=al, av=1.0)
    hbar(img, mr0, mr1, fr, 1.35, 0.62)
    al[int(mr0):int(math.ceil(mr1))] = np.maximum(al[int(mr0):int(math.ceil(mr1))], cov1(Y[int(mr0):int(math.ceil(mr1))], mr0, mr1))
    hbar(img, br0, W, fr, 1.30, 0.70)
    al[int(br0):] = np.maximum(al[int(br0):], cov1(Y[int(br0):], br0, W + 1))
    # 立柱
    rect(img, 0, hr1, pw, W, lambda yy, xx: (fr * np.where(xx > 0.75, 0.62, 1.02 - 0.1 * xx)[..., None]).astype(np.float32), al=al, av=1.0)
    rect(img, W - pw, hr1, W, W, lambda yy, xx: (fr * np.where(xx < 0.2, 1.35, 1.10)[..., None]).astype(np.float32), al=al, av=1.0)
    shadow_right(img, pw, p0, p1, 18, 0.20)
    # 扶手下沿投影（落在竖杆和板上）
    shadow_below(img, hr1, pw, W - pw, 16, 0.25)
    return img, al


LAYERS = [L0, L1, L2, L3, L4, L5, L6, L7, L8, L9, L10, L11, L12, L13, L14, L15]


# ---------------------------------------------------------------- 输出
def to_final(img, a):
    """2048 → 1024（2×2 盒式平均，天然无缝）→ RGBA float。"""
    rgba = np.dstack([np.clip(img, 0, 1), np.clip(a, 0, 1)]).astype(np.float32)
    return cv2.resize(rgba, (F, F), interpolation=cv2.INTER_AREA)


def down_small(layer, mode):
    """1024 → 512 Lanczos；按平铺方式补边，避免接缝和跨格渗色。"""
    def lz(t, padx, pady, mx, my):
        p = np.pad(t, ((pady, pady), (padx, padx), (0, 0)), mode=my if mx == my else 'edge')
        if mx != my:
            p = np.pad(t, ((0, 0), (padx, padx), (0, 0)), mode=mx)
            p = np.pad(p, ((pady, pady), (0, 0), (0, 0)), mode=my)
        h, w = p.shape[:2]
        out = np.zeros((h // 2, w // 2, 4), np.float32)
        for c in range(4):
            im = Image.fromarray(p[..., c].astype(np.float32), mode='F')
            out[..., c] = np.asarray(im.resize((w // 2, h // 2), Image.LANCZOS))
        return out[pady // 2:pady // 2 + t.shape[0] // 2, padx // 2:padx // 2 + t.shape[1] // 2]
    if mode == 'wrap':
        return np.clip(lz(layer, 16, 16, 'wrap', 'wrap'), 0, 1)
    if mode == 'atlas':
        h = F // 2
        out = np.zeros((FS, FS, 4), np.float32)
        for qy in range(2):
            for qx in range(2):
                out[qy * h // 2:(qy + 1) * h // 2, qx * h // 2:(qx + 1) * h // 2] = lz(layer[qy * h:(qy + 1) * h, qx * h:(qx + 1) * h], 16, 16, 'edge', 'edge')
        return np.clip(out, 0, 1)
    if mode == 'band':
        bh = F // 16
        out = np.zeros((FS, FS, 4), np.float32)
        for k in range(16):
            out[k * bh // 2:(k + 1) * bh // 2] = lz(layer[k * bh:(k + 1) * bh], 16, 8, 'wrap', 'edge')
        return np.clip(out, 0, 1)
    raise ValueError(mode)


def atlas(layers, n):
    A = np.zeros((n * 4, n * 4, 4), np.float32)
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
slices/vertical=4
"""


def save_png(path, arr):
    Image.fromarray(arr, 'RGBA').save(path, optimize=False, compress_level=9)


def seam_report(layers):
    """检查平铺接缝：环绕边界那一列（行）的平均像素差 ÷ 图内所有列（行）平均差的最大值。
    ≤ 1 说明接缝处不比图里本来就有的板缝 / 框边更突兀（板缝本来就对齐在边界上的层会接近 1）。"""
    out = []
    for k, l in enumerate(layers):
        rgb = l[..., :3]
        if WRAP[k] == 'atlas':
            out.append((k, None, None))
            continue
        cx = np.abs(np.diff(rgb, axis=1)).mean(axis=(0, 2))
        sx = np.abs(rgb[:, 0] - rgb[:, -1]).mean() / max(cx.max(), 1e-6)
        sy = None
        if WRAP[k] != 'band':
            cy = np.abs(np.diff(rgb, axis=0)).mean(axis=(1, 2))
            sy = np.abs(rgb[0] - rgb[-1]).mean() / max(cy.max(), 1e-6)
        else:
            bh = rgb.shape[0] // 16
            sx = max(np.abs(rgb[i * bh:(i + 1) * bh, 0] - rgb[i * bh:(i + 1) * bh, -1]).mean() /
                     max(np.abs(np.diff(rgb[i * bh:(i + 1) * bh], axis=1)).mean(axis=(0, 2)).max(), 1e-6) for i in range(16))
        out.append((k, sx, sy))
    return out


def preview(layers):
    """预览图：每层原图 + 2×2 平铺，带层号标签。"""
    T = 360
    cells = []
    for k, l in enumerate(layers):
        rgb = l[..., :3].copy()
        a = l[..., 3]
        if k in (6, 7, 8, 9, 10):
            vis = rgb
        elif k == 15:
            bg = np.zeros_like(rgb)
            bg[:] = C(120, 150, 180)
            vis = rgb * a[..., None] + bg * (1 - a[..., None])
        else:
            vis = rgb
        one = cv2.resize(vis, (T, T), interpolation=cv2.INTER_AREA)
        tile = np.tile(vis, (2, 2, 1)) if WRAP[k] != 'band' else np.tile(vis, (1, 2, 1))
        tl = cv2.resize(tile, (T, T), interpolation=cv2.INTER_AREA)
        if k in (6, 7, 8, 9, 10, 14):
            am = cv2.resize(np.tile(a, (2, 2)) if WRAP[k] != 'band' else np.tile(a, (1, 2)), (T, T), interpolation=cv2.INTER_AREA)
            amask = np.dstack([am] * 3)
            # 右上角小图：A 通道
            sm_ = cv2.resize(amask, (T // 3, T // 3), interpolation=cv2.INTER_AREA)
            tl[:T // 3, T - T // 3:] = sm_
        pair = np.hstack([one, np.ones((T, 6, 3), np.float32), tl])
        pair = (np.clip(pair, 0, 1) * 255).astype(np.uint8)[..., ::-1].copy()
        lab = np.full((30, pair.shape[1], 3), 30, np.uint8)
        cv2.putText(lab, '%d %s' % (k, NAMES[k]), (6, 22), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (240, 240, 240), 2, cv2.LINE_AA)
        cells.append(np.vstack([lab, pair]))
    rows = []
    for r in range(4):
        rows.append(np.hstack([np.pad(c, ((4, 4), (4, 4), (0, 0)), constant_values=60) for c in cells[r * 4:(r + 1) * 4]]))
    sheet = np.vstack(rows)
    os.makedirs(PREV, exist_ok=True)
    cv2.imencode('.jpg', sheet, [cv2.IMWRITE_JPEG_QUALITY, 90])[1].tofile(os.path.join(PREV, 'hr_tex_layers.jpg'))
    # 逐层大图（看细节）
    for k, l in enumerate(layers):
        vis = (np.clip(l[..., :3], 0, 1) * 255).astype(np.uint8)[..., ::-1]
        cv2.imencode('.jpg', vis, [cv2.IMWRITE_JPEG_QUALITY, 90])[1].tofile(os.path.join(PREV, 'hr_tex_l%02d.jpg' % k))


def _sample(img, u, v):
    """img (h,w,c) float；u、v 为纹理坐标（0~1 平铺，v 向下）。双线性 + 平铺。"""
    h, w = img.shape[:2]
    mx = ((u % 1.0) * w - 0.5).astype(np.float32)
    my = ((v % 1.0) * h - 0.5).astype(np.float32)
    return cv2.remap(img, mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)


def mock(layers, ppm=24.0, x_off=0.0, y_off=0.0, ww=30.0, hh=40.0, seed=5):
    """软件合成的立面：底层店面 + 石材裙楼 + 幕墙 + 女儿墙压顶。返回 BGR uint8。"""
    Wp, Hp = int(ww * ppm), int(hh * ppm)
    xs = (np.arange(Wp, dtype=np.float32) + 0.5) / ppm + x_off
    ys = (np.arange(Hp, dtype=np.float32) + 0.5) / ppm + y_off      # 从顶往下的米数
    XM, YM = np.meshgrid(xs, ys)
    H = 40.0
    Z = H - YM                                                   # 离地高度
    out = np.zeros((Hp, Wp, 3), np.float32)
    lay = [l.astype(np.float32) for l in layers]
    # 地面 ~ 4.5 m：店面（跨 3.75 m）
    shop_h = 4.5
    m = Z < shop_h
    s = _sample(lay[10], XM / 3.75, 1.0 - Z / shop_h)
    out[m] = s[m][:, :3]
    # 4.5 ~ 4.9 m：楼板边带
    band = lay[14][1 * 64 + 2:2 * 64 - 2]
    m = (Z >= shop_h) & (Z < shop_h + 0.4)
    s = _sample(band, XM, 1.0 - (Z - shop_h) / 0.4)
    out[m] = s[m][:, :3]
    # 4.9 ~ 9 m：石材
    m = (Z >= 4.9) & (Z < 9.0)
    s = _sample(lay[5], XM / 4.0, -Z / 4.0)
    out[m] = s[m][:, :3]
    # 9 ~ 39.4：幕墙（11 跨，层高 3.8）
    bay = 30.0 / 11.0
    fh = 3.8
    m = (Z >= 9.0) & (Z < 39.4)
    zf = (Z - 9.0) / fh
    s = _sample(lay[6], XM / bay, 1.0 - (zf % 1.0))
    ci = np.floor(XM / bay).astype(np.int32)
    fi = np.floor(zf).astype(np.int32)
    hsh = ((ci * 73856093) ^ (fi * 19349663) ^ seed) % 1000 / 1000.0
    tint = np.dstack([0.92 + 0.06 * hsh, 0.98 + 0.03 * hsh, 1.04 + 0.0 * hsh]).astype(np.float32)
    glass = s[..., :3] * tint * (0.94 + 0.10 * hsh)[..., None]
    g = s[..., 3:4]
    comp = s[..., :3] * (1 - g) + glass * g
    out[m] = comp[m]
    # 39.4 ~ 40：压顶
    band0 = lay[14][2:64 - 2]
    m = Z >= 39.4
    s = _sample(band0, XM, 1.0 - (Z - 39.4) / 0.6)
    out[m] = s[m][:, :3]
    # 很淡的整体上亮下暗
    out *= (0.96 + 0.06 * (Z / H))[..., None]
    return (np.clip(out, 0, 1) * 255).astype(np.uint8)[..., ::-1]


def mock_res(layers, ppm=24.0, ww=24.0, hh=40.0):
    """公寓 + 栏杆（左半）和米白单窗 / 带形窗（右半）的立面，看 7、8、9、15 层和压顶。"""
    Wp, Hp = int(ww * ppm), int(hh * ppm)
    xs = (np.arange(Wp, dtype=np.float32) + 0.5) / ppm
    ys = (np.arange(Hp, dtype=np.float32) + 0.5) / ppm
    XM, YM = np.meshgrid(xs, ys)
    Z = hh - YM
    lay = [l.astype(np.float32) for l in layers]
    out = np.zeros((Hp, Wp, 3), np.float32)
    half = ww / 2
    # 左：公寓（跨 3.0，层高 3.1），每层前面一段栏杆（高 1.1）
    m = (XM < half) & (Z < hh - 0.6)
    fl = 3.1
    s = _sample(lay[9], XM / 3.0, 1.0 - (Z / fl) % 1.0)
    r = _sample(lay[15], XM / 3.0, 1.0 - np.clip(((Z % fl) / 1.1), 0, 0.999))
    ra = ((r[..., 3] > 0.5) & ((Z % fl) < 1.1)).astype(np.float32)[..., None]
    c = s[..., :3] * (1 - ra) + r[..., :3] * ra
    out[m] = c[m]
    # 右上：单窗（跨 2.6，层高 3.4）；右下 3 层：带形窗（跨 2.6，层高 3.8）
    m = (XM >= half) & (Z >= 11.4) & (Z < hh - 0.6)
    s = _sample(lay[8], XM / 2.6, 1.0 - ((Z - 11.4) / 3.4) % 1.0)
    out[m] = s[m][..., :3]
    m = (XM >= half) & (Z < 11.4)
    s = _sample(lay[7], XM / 2.6, 1.0 - (Z / 3.8) % 1.0)
    out[m] = s[m][..., :3]
    band0 = lay[14][2:64 - 2]
    m = Z >= hh - 0.6
    s = _sample(band0, XM, 1.0 - (Z - (hh - 0.6)) / 0.6)
    out[m] = s[m][:, :3]
    out *= (0.96 + 0.06 * (Z / hh))[..., None]
    return (np.clip(out, 0, 1) * 255).astype(np.uint8)[..., ::-1]


def mock_sheet(layers):
    far = mock(layers, 24.0)                                   # 30 × 40 m 全立面
    res = mock_res(layers, 24.0)
    near = mock(layers, 110.0, 3.0, 26.5, 9.0, 13.5)           # 近景：店面 + 石材 + 两层幕墙
    near = cv2.resize(near, (int(near.shape[1] * far.shape[0] / near.shape[0]), far.shape[0]), interpolation=cv2.INTER_AREA)
    sky = np.full((far.shape[0], 12, 3), 40, np.uint8)
    sheet = np.hstack([far, sky, res, sky, near])
    cv2.imencode('.jpg', sheet, [cv2.IMWRITE_JPEG_QUALITY, 90])[1].tofile(os.path.join(PREV, 'hr_tex_mock.jpg'))


def main():
    args = sys.argv[1:]
    only = None
    prev_only = '--preview' in args
    if '--only' in args:
        only = [int(s) for s in args[args.index('--only') + 1].split(',')]
    os.makedirs(CACHE, exist_ok=True)
    layers = []
    for k, fn in enumerate(LAYERS):
        cp = os.path.join(CACHE, 'l%02d.npy' % k)
        if prev_only or (only is not None and k not in only and os.path.exists(cp)):
            layers.append(np.load(cp))
            continue
        img, a = fn()
        l = to_final(img, a)
        np.save(cp, l)
        layers.append(l)
        print('layer %2d %-6s rgb mean %.3f  a mean %.3f' % (k, NAMES[k], l[..., :3].mean(), l[..., 3].mean()))
    for k, sx, sy in seam_report(layers):
        if sx is not None:
            print('seam %2d %-6s x %.2f  y %s' % (k, NAMES[k], sx, '-' if sy is None else '%.2f' % sy))
    preview(layers)
    mock_sheet(layers)
    if prev_only:
        return
    big = atlas(layers, F)
    small = atlas([down_small(l, WRAP[k]) for k, l in enumerate(layers)], FS)
    for name, arr in (('hr_trim.png', big), ('hr_trim_s.png', small)):
        p = os.path.join(OUT, name)
        save_png(p, arr)
        ip = p + '.import'
        if not os.path.exists(ip):
            with open(ip, 'w', encoding='utf-8', newline='\n') as f:
                f.write(IMPORT.format(name=name))
        print('wrote', p, os.path.getsize(p))


if __name__ == '__main__':
    main()
