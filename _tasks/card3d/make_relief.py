# -*- coding: utf-8 -*-
"""立体卡（scripts/inherit/card3d.gd）用的两样贴图。跑法：python -I _tasks/card3d/make_relief.py [id ...]

1. 每枚灵丹图标一张「浮雕图」 assets/inherit/relief/<id>.png（RGBA）：
     R G = 法线的 x / y（贴图坐标：x 向右、y 向下；0.5 = 0），B = 高度（0..1），A = 抹开的轮廓（投在卡面上的影子用）。
   高度怎么来：把图标的轮廓当成一只气球吹起来（在轮廓里解 ∇²h = −1、轮廓外 h = 0，多重网格），
     细的地方（犄角、尾巴）自然矮、圆的地方（脑袋）自然鼓；再叠一点点亮度的高频当表面细节。
   法线按「鼓起的高度 = BULGE × 图宽」算好（着色器里用同一个比例；压扁时按比例收）。
   有高清图（icons_hd，384）的出 192，其余（icons，192）出 128。
2. 一张可平铺的云噪声 assets/inherit/card3d/cloud.png（RGB 三个互不相干的分形噪声：R 大团、G 中等、B 细）：
     画窗里的云海 / 山脊线 / 星云、卡框珐琅的纹理都查它（手机档不现算噪声）。
"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BULGE = 0.26          # 鼓起的高度 / 图宽（和 shaders/card3d_subject.gdshader 的 BULGE 对齐）


def inflate(mask: np.ndarray) -> np.ndarray:
    """mask: 0..1 的轮廓（float32，方图，边长是 8 的倍数）。返回吹起来的高度（没归一）。"""
    n = mask.shape[0]
    sizes = []
    s = n
    while s >= 16:
        sizes.append(s)
        s //= 2
    sizes.reverse()
    h = None
    for s in sizes:
        m = np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).resize((s, s), Image.BILINEAR), dtype=np.float32) / 255.0
        inside = m > 0.5
        if h is None:
            h = np.zeros((s, s), dtype=np.float32)
        else:
            h = np.asarray(Image.fromarray(h).resize((s, s), Image.BILINEAR), dtype=np.float32) * 4.0      # 格子细一倍，同样的形状高度 ×4（h 的量纲是格子数的平方）
        it = 400 if s == sizes[0] else 160
        for _ in range(it):
            p = np.pad(h, 1)
            h = (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:] + 1.0) * 0.25
            h[~inside] = 0.0
    return h / float(n * n)


def blur_f(x: np.ndarray, sigma: float) -> np.ndarray:
    """浮点图的高斯模糊（PIL 的滤镜不收浮点图）。"""
    r = max(int(sigma * 3.0 + 0.5), 1)
    k = np.exp(-0.5 * (np.arange(-r, r + 1, dtype=np.float32) / sigma) ** 2)
    k /= k.sum()
    p = np.pad(x, ((0, 0), (r, r)), mode="edge")
    x = sum(p[:, i:i + x.shape[1]] * k[i] for i in range(2 * r + 1))
    p = np.pad(x, ((r, r), (0, 0)), mode="edge")
    return sum(p[i:i + x.shape[0], :] * k[i] for i in range(2 * r + 1)).astype(np.float32)


def bake(src: str, dst: str, out: int) -> None:
    im = Image.open(src).convert("RGBA")
    big = 192
    im_b = im.resize((big, big), Image.LANCZOS)
    a = np.asarray(im_b, dtype=np.float32)[..., 3] / 255.0
    rgb = np.asarray(im_b, dtype=np.float32)[..., :3] / 255.0
    h = inflate(a)
    h = h / max(float(h.max()), 1e-6)
    h = np.power(h, 0.62)                       # 把边上收得陡一点、顶上摊平一点：更像一颗饱满的丹，不像一座小山
    # 表面细节：亮度的高频（很轻，图标本身已经带了高光阴影，别把高光当成凸起夸大）
    lum = rgb @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    lum_i = Image.fromarray((lum * 255).astype(np.uint8))
    lo = np.asarray(lum_i.filter(ImageFilter.GaussianBlur(5.0)), dtype=np.float32) / 255.0
    mid = np.asarray(lum_i.filter(ImageFilter.GaussianBlur(1.2)), dtype=np.float32) / 255.0
    h = h + (mid - lo) * 0.10 * (a > 0.6)
    h = np.clip(h, 0.0, 1.0) * (a > 0.02)
    hi = Image.fromarray((h * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.1))
    h = np.asarray(hi, dtype=np.float32) / 255.0
    # 高度先按精度留着算法线（8 位的高度再去求导会出台阶）
    hf = np.asarray(Image.fromarray(h).resize((out, out), Image.BILINEAR), dtype=np.float32)
    hf = blur_f(hf, 0.8)
    p = np.pad(hf, 1, mode="edge")
    dx = (p[1:-1, 2:] - p[1:-1, :-2]) * 0.5 * out      # dh/du（u 0..1）
    dy = (p[2:, 1:-1] - p[:-2, 1:-1]) * 0.5 * out
    nx = -dx * BULGE
    ny = -dy * BULGE
    ln = np.sqrt(nx * nx + ny * ny + 1.0)
    nx /= ln
    ny /= ln
    a_o = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).resize((out, out), Image.LANCZOS), dtype=np.float32) / 255.0
    sh = np.asarray(Image.fromarray((a_o * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(out * 0.045)), dtype=np.float32) / 255.0
    res = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, np.clip(hf, 0, 1), sh], axis=-1)
    Image.fromarray((np.clip(res, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(dst, optimize=True)


def fbm_tile(n: int, base: int, octaves: int, seed: int, gain: float = 0.5) -> np.ndarray:
    rng = np.random.default_rng(seed)
    out = np.zeros((n, n), dtype=np.float32)
    amp = 1.0
    tot = 0.0
    f = base
    for _ in range(octaves):
        g = rng.random((f, f), dtype=np.float32)
        # 周期的双三次：先把格点图平铺成 3×3 再放大取中间那块
        t = np.tile(g, (3, 3))
        big = np.asarray(Image.fromarray(t).resize((n * 3, n * 3), Image.BICUBIC), dtype=np.float32)
        out += big[n:2 * n, n:2 * n] * amp
        tot += amp
        amp *= gain
        f *= 2
    out /= tot
    lo, hi = np.percentile(out, [0.5, 99.5])
    return np.clip((out - lo) / (hi - lo), 0.0, 1.0)


def make_cloud() -> None:
    d = os.path.join(ROOT, "assets", "inherit", "card3d")
    os.makedirs(d, exist_ok=True)
    n = 256
    r = fbm_tile(n, 4, 5, 11)
    g = fbm_tile(n, 8, 5, 23)
    b = fbm_tile(n, 16, 4, 37, 0.6)
    Image.fromarray((np.stack([r, g, b], axis=-1) * 255 + 0.5).astype(np.uint8), "RGB").save(os.path.join(d, "cloud.png"), optimize=True)
    print("cloud.png")


def main() -> None:
    want = set(sys.argv[1:])
    dst_dir = os.path.join(ROOT, "assets", "inherit", "relief")
    os.makedirs(dst_dir, exist_ok=True)
    hd = {os.path.splitext(os.path.basename(p))[0]: p for p in glob.glob(os.path.join(ROOT, "assets", "inherit", "icons_hd", "*.png"))}
    n = 0
    for p in sorted(glob.glob(os.path.join(ROOT, "assets", "inherit", "icons", "*.png"))):
        cid = os.path.splitext(os.path.basename(p))[0]
        if want and cid not in want and "cloud" not in want:
            continue
        if want == {"cloud"}:
            break
        src = hd.get(cid, p)
        bake(src, os.path.join(dst_dir, cid + ".png"), 192 if cid in hd else 128)
        n += 1
    print("relief:", n)
    if not want or "cloud" in want:
        make_cloud()


if __name__ == "__main__":
    main()
