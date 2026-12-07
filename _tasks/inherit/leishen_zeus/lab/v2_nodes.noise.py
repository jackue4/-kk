"""雷神宙斯 · 画面节点用的噪声贴图（烘好查表，着色器里不现算）。可无缝平铺，256×256。
  R = 四层分形噪声（柔，烟 / 明暗起伏）   G = 脊状细丝噪声（闪电纹 / 裂口锯齿）   B = 高频分形噪声（消散的细碎边）   A = 255
跑：python -I _tasks/inherit/leishen_zeus/lab/v2_nodes.noise.py  →  assets/inherit/leishen_zeus/lzn_noise.png（之后 --headless --import 一次）
"""
import os, sys
import numpy as np
from PIL import Image

N = 256
rng = np.random.default_rng(4807)


def fbm(beta, lo=1.0, hi=64.0):
    w = rng.standard_normal((N, N))
    f = np.fft.fft2(w)
    fx = np.fft.fftfreq(N) * N
    k = np.sqrt(fx[None, :] ** 2 + fx[:, None] ** 2)
    k[0, 0] = 1.0
    amp = 1.0 / k ** beta
    amp[(k < lo) | (k > hi)] = 0.0
    amp[0, 0] = 0.0
    out = np.real(np.fft.ifft2(f * amp))
    out -= out.min()
    out /= out.max()
    return out


def eq(x):
    # 直方图拉平到 0..1（阈值类的用法分布均匀）
    flat = x.ravel()
    order = flat.argsort()
    r = np.empty_like(order, dtype=np.float64)
    r[order] = np.linspace(0.0, 1.0, flat.size)
    return r.reshape(x.shape)


r = eq(fbm(1.7, 2.0, 48.0))
g0 = eq(fbm(1.5, 3.0, 40.0))
g = np.clip(1.0 - np.abs(g0 * 2.0 - 1.0) * 1.0, 0.0, 1.0) ** 6.0      # 脊：细亮丝
g = g / g.max()
b = eq(fbm(1.0, 8.0, 100.0))
img = np.stack([r, g, b, np.ones_like(r)], axis=-1)
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "..", "assets", "inherit", "leishen_zeus", "lzn_noise.png")
Image.fromarray((img * 255.0 + 0.5).astype(np.uint8), "RGBA").save(os.path.abspath(out))
print("wrote", os.path.abspath(out))
