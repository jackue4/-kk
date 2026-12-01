# -*- coding: utf-8 -*-
"""启灵 3D 星界（scripts/inherit/draw_stage.gd）的星空贴图：可无缝平铺的 512² 星点图。
R = 小星的亮度（稀、细）  G = 这颗星的闪烁相位（0..1，整颗星一个值）  B = 少数几颗大星（带一点十字芒）
跑法：python -I _tasks/draw3d/make_stars.py  → assets/inherit/draw3d/stars.png（再 --import）
"""
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(20261130)
r = np.zeros((N, N), np.float32)
g = np.zeros((N, N), np.float32)
b = np.zeros((N, N), np.float32)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)


def wrap_d(a, c):
    d = np.abs(a - c)
    return np.minimum(d, N - d)


def splat(ch, cx, cy, rad, amp, phase=None):
    half = int(rad * 4) + 2
    xs = (np.arange(int(cx) - half, int(cx) + half + 1)) % N
    ys = (np.arange(int(cy) - half, int(cy) + half + 1)) % N
    gx, gy = np.meshgrid(xs, ys)
    dx = wrap_d(gx.astype(np.float32), cx)
    dy = wrap_d(gy.astype(np.float32), cy)
    v = amp * np.exp(-(dx * dx + dy * dy) / (rad * rad))
    cur = ch[gy, gx]
    ch[gy, gx] = np.maximum(cur, v)
    if phase is not None:
        m = v > 0.02
        gg = g[gy, gx]
        gg[m] = phase
        g[gy, gx] = gg


# 小星：约 150 颗，亮度长尾（多数很暗、少数亮）
for _ in range(150):
    cx, cy = rng.uniform(0, N, 2)
    amp = float(np.clip(rng.pareto(2.2) * 0.22 + 0.16, 0.16, 1.0))
    rad = 0.62 + 0.5 * amp + rng.uniform(0, 0.2)
    splat(r, cx, cy, rad, amp, float(rng.uniform()))

# 大星：7 颗，核 + 柔晕 + 细十字芒
for _ in range(7):
    cx, cy = rng.uniform(0, N, 2)
    amp = float(rng.uniform(0.75, 1.0))
    ph = float(rng.uniform())
    splat(b, cx, cy, 1.5, amp, ph)
    splat(b, cx, cy, 4.2, amp * 0.25, ph)
    dx = wrap_d(xx, cx)
    dy = wrap_d(yy, cy)
    L = 11.0 * amp
    fx = np.exp(-(dy * dy) / 0.5) * np.clip(1.0 - dx / L, 0, 1) ** 2
    fy = np.exp(-(dx * dx) / 0.5) * np.clip(1.0 - dy / L, 0, 1) ** 2
    b[:] = np.maximum(b, (fx + fy) * amp * 0.55)

img = np.stack([np.clip(r, 0, 1), np.clip(g, 0, 1), np.clip(b, 0, 1)], -1)
Image.fromarray((img * 255.0 + 0.5).astype(np.uint8), "RGB").save("assets/inherit/draw3d/stars.png")
print("ok", float(r.mean()), float(b.mean()))
