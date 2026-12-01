"""卡片消融（scripts/inherit/dissolve_fx.gd）用的三张小粒子图，白色 + 透明度（引擎里按品阶染色）：
  assets/inherit/dslv_dot.png    32²  柔光圆点（火星的芯和光晕、火舌、卡心凝聚的光）
  assets/inherit/dslv_smoke.png  64²  一团边缘不规则的软烟（用 fx/cine/cine_noise.png 的 R 通道扰一下轮廓）
  assets/inherit/dslv_star.png   64²  四芒星 + 细的斜芒（碎片凝出来 / 到数量牌时的闪）
原来在 GDScript 里逐像素生成，第一次要 ~40 ms；做成图片、导入开 mipmap。python -I _tasks/inherit/make_dissolve_tex.py，然后 --import。
"""
from pathlib import Path
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent.parent
OUT = ROOT / "assets" / "inherit"


def save(al, name):
    a = (np.clip(al, 0, 1) * 255 + 0.5).astype(np.uint8)
    rgba = np.dstack([np.full_like(a, 255)] * 3 + [a])
    Image.fromarray(rgba, "RGBA").save(OUT / name)
    print("wrote", (OUT / name).relative_to(ROOT).as_posix(), a.shape)


def grid(n):
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    return (x + 0.5 - n * 0.5) / (n * 0.5), (y + 0.5 - n * 0.5) / (n * 0.5)


def dot():
    x, y = grid(32)
    d = np.sqrt(x * x + y * y)
    save(np.exp(-d * d * 4.2) * (1 - np.clip((d - 0.85) / 0.15, 0, 1)), "dslv_dot.png")


def smoke():
    x, y = grid(64)
    nz = np.asarray(Image.open(ROOT / "fx" / "cine" / "cine_noise.png").convert("RGBA")).astype(np.float32)[..., 0] / 255.0
    yy, xx = np.mgrid[0:64, 0:64]
    n = nz[(yy * 4 + 300) % 512, (xx * 4 + 100) % 512]
    r = np.sqrt(x * x + y * y)
    d = r * (0.8 + 0.5 * (n - 0.47) / 0.12 * 0.25)
    save(np.exp(-d * d * 2.6) * (1 - np.clip((r - 0.8) / 0.2, 0, 1)), "dslv_smoke.png")


def star():
    x, y = grid(64)
    ax, ay = np.abs(x), np.abs(y)
    arm = np.maximum(np.exp(-(ay / 0.05) ** 2) * np.clip(1 - ax, 0, 1) ** 2.2, np.exp(-(ax / 0.05) ** 2) * np.clip(1 - ay, 0, 1) ** 2.2)
    r = np.sqrt(x * x + y * y)
    dg = np.maximum(np.exp(-(np.abs(x - y) / 0.05) ** 2), np.exp(-(np.abs(x + y) / 0.05) ** 2)) * np.clip(1 - r / 0.5, 0, 1) ** 2 * 0.5
    core = np.exp(-(r * r) / 0.012)
    save(np.maximum(np.maximum(arm, dg), core), "dslv_star.png")


dot()
smoke()
star()
