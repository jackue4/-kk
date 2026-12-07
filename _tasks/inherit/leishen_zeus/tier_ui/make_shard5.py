# 帝阶碎片图标 assets/inherit/mats/shard_5.png（2026-12-07）
# 照 _tasks/inherit/make_assets.py 的 shard_icon()：中性晶片 shard.png 的亮度 × 品阶色、高光往白推。
# 帝阶 = 白金（冷白）底，各棱面按位置带一点很淡的棱彩（冰青 → 藤紫 → 绯 → 香槟，和卡面 shader 的 prism 同一组颜色）。
# 用法（工程根目录）：python -I _tasks/inherit/leishen_zeus/tier_ui/make_shard5.py   然后   godot --headless --path . --import
import pathlib
import sys

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[4]
MATS = ROOT / "assets" / "inherit" / "mats"
PRISM = np.array([[0.58, 0.87, 1.0], [0.75, 0.69, 1.0], [1.0, 0.68, 0.85], [1.0, 0.89, 0.66]], dtype=np.float32)
BASE = np.array([0.9, 0.925, 0.985], dtype=np.float32)      # 白金（偏冷的白）


def smooth(x):
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def prism(h):
    h = (h % 1.0) * 4.0
    o = PRISM[0] + (PRISM[1] - PRISM[0]) * smooth(h)[..., None]
    o = o + (PRISM[2] - o) * smooth(h - 1.0)[..., None]
    o = o + (PRISM[3] - o) * smooth(h - 2.0)[..., None]
    return o + (PRISM[0] - o) * smooth(h - 3.0)[..., None]


def main():
    a = np.asarray(Image.open(MATS / "shard.png").convert("RGBA")).astype(np.float32) / 255.0
    lum = a[..., 0]
    hgt, wid = lum.shape
    yy, xx = np.mgrid[0:hgt, 0:wid].astype(np.float32)
    # 色相跟着位置走一趟（斜着），再让亮度推一点：不同的棱面落在不同的颜色上
    hue = xx / wid * 0.5 + yy / hgt * 0.75 + lum * 0.3 + 0.02
    # 棱彩要压得住：顶栏上只有三十几像素高，淡了和凡阶的灰白晶片分不出来——色带取平方（深一档、饱和一点），只留两成白金底
    tint = BASE[None, None, :] * (0.2 + 0.8 * prism(hue) ** 2.0)
    tint = tint / tint.max(axis=2, keepdims=True) * 0.985      # 归一：只偏色，不压暗
    hl = np.clip((lum - 0.8) / 0.2, 0.0, 1.0) ** 1.5
    base = lum[..., None] * tint * 1.08
    out = base * (1.0 - hl[..., None]) + hl[..., None]
    rgba = np.dstack([np.clip(out, 0, 1) * 255.0, a[..., 3] * 255.0]).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(MATS / "shard_5.png")
    imp = MATS / "shard_5.png.import"
    if not imp.exists():
        # 照 shard_4.png.import 的参数（mipmap 开、无损、补透明边）；uid / path 留给 --import 填
        src = (MATS / "shard_4.png.import").read_text(encoding="utf-8")
        params = src[src.index("[params]"):]
        imp.write_text('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n' + params, encoding="utf-8", newline="\n")
    print("ok", MATS / "shard_5.png", rgba.shape)


if __name__ == "__main__":
    sys.exit(main())
