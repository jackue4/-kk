"""装备地面掉落的品质染色贴图（2026-12-10，EQ-02）。
assets/creatures/gear_<部位>.glb（miniw_assets 的占位模型）导入后自带一张 gear_<部位>_texture.png；
这里按品质（普通 / 精良 / 稀有 / 史诗 / 传说，颜色 = raid_data.gd 的 TIER_COLORS，和地上那圈光、拾取卡一致）
各染一张 gear_<部位>_q<品质>.png，raid_pickup.gd 落地时把模型贴图换成对应那张。

染法：原图亮度（每张按 4% ~ 96% 分位拉满）→ 三段色阶（品质色压暗 / 品质色 / 品质色提亮），再留一点原图的颜色，细节和明暗都在、整件读得出品质色。
用法（在 游戏源码 目录）：python -I _tasks/gear/make_gear_drop_tex.py ；改完要 godot --import 一次。
"""
import os
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
DIR = os.path.join(ROOT, "assets", "creatures")
SLOTS = ["badge", "glove", "watch", "core", "goggle"]
# raid_data.gd TIER_COLORS（sRGB）
Q_COL = [(0.78, 0.8, 0.84), (0.4, 0.9, 0.5), (0.35, 0.65, 1.0), (0.75, 0.45, 1.0), (1.0, 0.8, 0.3)]
KEEP = 0.14          # 原图颜色留多少
DARK = 0.34          # 暗端 = 品质色 × 它
LIGHT = 0.55         # 亮端 = 品质色往白走这么多
GAMMA = 1.15


def lum(p):
    return (0.299 * p[0] + 0.587 * p[1] + 0.114 * p[2]) / 255.0


def ramp(c, t):
    dark = tuple(v * DARK for v in c)
    light = tuple(v + (1.0 - v) * LIGHT for v in c)
    if t < 0.5:
        k = t / 0.5
        return tuple(dark[i] + (c[i] - dark[i]) * k for i in range(3))
    k = (t - 0.5) / 0.5
    return tuple(c[i] + (light[i] - c[i]) * k for i in range(3))


def dye(src, c):
    im = src.convert("RGB")
    px = list(im.getdata())
    ls = sorted(lum(p) for p in px)
    lo = ls[int(len(ls) * 0.04)]
    hi = ls[min(int(len(ls) * 0.96), len(ls) - 1)]
    span = max(hi - lo, 0.05)
    out = []
    for p in px:
        t = min(max((lum(p) - lo) / span, 0.0), 1.0) ** GAMMA
        d = ramp(c, t)
        o = tuple(int(round(255.0 * (d[i] * (1.0 - KEEP) + (p[i] / 255.0) * KEEP))) for i in range(3))
        out.append(o)
    res = Image.new("RGB", im.size)
    res.putdata(out)
    return res


def main():
    n = 0
    for s in SLOTS:
        f = os.path.join(DIR, "gear_%s_texture.png" % s)
        if not os.path.exists(f):
            print("缺原贴图（先 godot --import）：", f)
            sys.exit(1)
        src = Image.open(f)
        for q, c in enumerate(Q_COL):
            dye(src, c).save(os.path.join(DIR, "gear_%s_q%d.png" % (s, q)))
            n += 1
    print("出了 %d 张：assets/creatures/gear_<部位>_q<品质>.png" % n)


if __name__ == "__main__":
    main()
