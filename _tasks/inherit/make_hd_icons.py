# 上古传承：天 / 神阶 12 枚灵丹的「大卡用」图标（fix2）。
# 原图只有 192²（修仙秘技图标/Q弹灵丹立体版，没有更大的源）；大卡（图鉴正中 / 单抽结果 / 养成环 / 炼化揭晓）上要放大 1.5~2.3 倍，
# GPU 双线性放大偏软。这里在本地做一次 2× 的 Lanczos 放大 + 只对颜色做一点 USM 锐化（透明度只放大不锐化，边上不起白边），
# 存 assets/inherit/icons_hd/<id>.png（384²）。Defs.tex_hd(id) 优先读它；卡 inherit_card.gd 的 hd = true 时才用（小格子 / 列表照旧 192）。
# 不是生成式超分：不会凭空多出细节，但边缘和高光明显利落。想要真正的高清版，用生图服务按原图重画后覆盖这些文件即可（文件名 / 尺寸不限）。
# 用法：python -I _tasks/inherit/make_hd_icons.py   然后   godot --headless --path . --import（再把 .import 的 mipmaps/generate 打开，见下）
import json
from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent.parent
SRC = ROOT / "assets" / "inherit" / "icons"
OUT = ROOT / "assets" / "inherit" / "icons_hd"
SIZE = 384

roster = json.load(open(ROOT / "_tasks" / "inherit" / "roster.json", encoding="utf-8"))
OUT.mkdir(parents=True, exist_ok=True)
n = 0
for e in roster:
    tier = int(e.get("tier", 0))
    if tier < 3:
        continue
    src = SRC / (e["id"] + ".png")
    if not src.exists():
        print("missing", src)
        continue
    im = Image.open(src).convert("RGBA")
    big = im.resize((SIZE, SIZE), Image.LANCZOS)          # Pillow 对 RGBA 按预乘缩放，边上不串黑
    r, g, b, a = big.split()
    rgb = Image.merge("RGB", (r, g, b)).filter(ImageFilter.UnsharpMask(radius=2, percent=70, threshold=2))
    out = Image.merge("RGBA", (*rgb.split(), a))
    out.save(OUT / (e["id"] + ".png"), optimize=True)
    n += 1
    print("hd", e["id"], tier)
print("done", n)
