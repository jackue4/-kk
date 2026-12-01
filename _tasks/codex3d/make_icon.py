# -*- coding: utf-8 -*-
"""主城右上「图鉴」入口的图标（2026-11-30）：一本摊开的书 + 一条书签 + 一颗小星，白色剪影（界面里染成金色），和「启灵」那张卡片图标一个画法。
生图服务当时连不上，先用代码画的；以后要换成水墨笔触的（和 传承 / 英雄 那几张一个味道）直接覆盖这张图再 --import。
跑法：python -I _tasks/codex3d/make_icon.py  → assets/ui/meta_icon_codex.png（256 × 256，RGBA）"""
import os

from PIL import Image, ImageDraw, ImageFilter

S = 4                      # 超采样
N = 256 * S
im = Image.new("L", (N, N), 0)
d = ImageDraw.Draw(im)


def P(x, y):
    return (x * S, y * S)


def poly(pts, fill=255):
    d.polygon([P(x, y) for x, y in pts], fill=fill)


def star(cx, cy, r, k=0.26):
    pts = []
    for i in range(8):
        import math
        a = math.pi / 2 * (i / 2.0)
        rr = r if i % 2 == 0 else r * k
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    poly(pts, fill=0)


# 两页（外沿略翘、书脊在中间下沉）：先画白的页，再用黑线勾出中缝和页边的层次
left = [(128, 92), (104, 78), (70, 72), (30, 80), (30, 190), (70, 182), (104, 188), (128, 202)]
right = [(128, 92), (152, 78), (186, 72), (226, 80), (226, 190), (186, 182), (152, 188), (128, 202)]
poly(left)
poly(right)
# 中缝
d.line([P(128, 96), P(128, 200)], fill=0, width=5 * S)
# 页上的几行字（镂空的细线）
for i, y in enumerate((106, 126, 146)):
    d.line([P(50, y + 2 - i * 0), P(108, y + 8)], fill=0, width=4 * S)
for i, y in enumerate((106, 126)):
    d.line([P(148, y + 8), P(180, y + 3)], fill=0, width=4 * S)
# 封皮：页底下露出来的一道边
cover = [(22, 92), (22, 204), (70, 196), (104, 202), (128, 216), (152, 202), (186, 196), (234, 204), (234, 92), (226, 90), (226, 190), (186, 182), (152, 188), (128, 202), (104, 188), (70, 182), (30, 190), (30, 90)]
# 先擦出页和封皮之间的缝，再画封皮
d.line([P(x, y) for x, y in [(30, 190), (70, 182), (104, 188), (128, 202), (152, 188), (186, 182), (226, 190)]], fill=0, width=5 * S, joint="curve")
poly([(18, 96), (18, 210), (70, 202), (102, 208), (128, 224), (154, 208), (186, 202), (238, 210), (238, 96), (232, 94), (232, 198), (186, 190), (152, 196), (128, 210), (104, 196), (70, 190), (24, 198), (24, 94)])
# 书签：从右页上沿垂下来的一条，燕尾
poly([(186, 50), (218, 50), (218, 148), (202, 132), (186, 148)], fill=0)
poly([(192, 50), (212, 50), (212, 136), (202, 124), (192, 136)])
# 一颗四角星（右页空白处，镂空）
star(160, 152, 20, 0.3)
im = im.filter(ImageFilter.GaussianBlur(S * 0.6)).resize((256, 256), Image.LANCZOS)
out = Image.new("RGBA", (256, 256), (255, 255, 255, 0))
out.putalpha(im)
dst = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "ui", "meta_icon_codex.png")
out.save(os.path.normpath(dst))
print("ok", os.path.normpath(dst))
