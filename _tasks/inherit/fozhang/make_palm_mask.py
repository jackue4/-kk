"""如来神掌：地上掌影 / 预警圈的遮罩图（assets/inherit/fozhang/palm_mask.png，256×256）。
R = 掌形（软边），G = 9 米预警圈的细线，B = 圈外侧一道更宽的暗晕（沙地 / 金色地面上金线也看得清）。掌形的尺寸和 scripts/inherit/fozhang/rulai_palm.gd 的 PALM / FINGERS / THUMB 一致（改一处要改两处）。
坐标：掌的局部平面（米），x 向右、z 指向指尖；图片列 = x、行 = z，覆盖 [-EXT, EXT]。
用法：python -I -X utf8 _tasks/inherit/fozhang/make_palm_mask.py
"""
import math
from PIL import Image, ImageDraw, ImageFilter

EXT = 9.6
N = 256
SS = 4
S = N * SS / (2 * EXT)

PALM = (0.0, -3.0, 8.0, 6.6)                      # 中心 x, z, 宽, 长
FINGERS = [(-2.95, 5.4, 1.66), (-0.98, 6.2, 1.76), (0.98, 5.7, 1.72), (2.9, 4.5, 1.56)]   # x, 长, 宽（从 z=F0 往指尖）
F0 = 0.4
THUMB = (-3.6, -3.4, -0.62, 0.78, 5.2, 2.1)       # 根 x, z, 方向 x, z, 长, 宽
RING = 9.0


def px(x, z):
    return ((x + EXT) * S, (z + EXT) * S)


def rrect(d, cx, cz, w, l, r):
    x0, z0 = px(cx - w / 2, cz - l / 2)
    x1, z1 = px(cx + w / 2, cz + l / 2)
    d.rounded_rectangle((x0, z0, x1, z1), radius=r * S, fill=255)


def main():
    big = Image.new("L", (N * SS, N * SS), 0)
    d = ImageDraw.Draw(big)
    rrect(d, PALM[0], PALM[1], PALM[2], PALM[3], 1.3)
    for fx, fl, fw in FINGERS:
        rrect(d, fx, F0 + fl / 2, fw, fl, fw * 0.48)
    tx, tz, dx, dz, tl, tw = THUMB
    nx, nz = -dz, dx
    pts = []
    for a, b in ((0, -1), (tl, -1), (tl, 1), (0, 1)):
        pts.append(px(tx + dx * a + nx * b * tw / 2, tz + dz * a + nz * b * tw / 2))
    d.polygon(pts, fill=255)
    cx, cz = px(tx + dx * tl, tz + dz * tl)
    d.ellipse((cx - tw / 2 * S, cz - tw / 2 * S, cx + tw / 2 * S, cz + tw / 2 * S), fill=255)
    palm = big.resize((N, N), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.2))
    ring = Image.new("L", (N * SS, N * SS), 0)
    dr = ImageDraw.Draw(ring)
    c = N * SS / 2
    r = RING * S
    dr.ellipse((c - r, c - r, c + r, c + r), outline=255, width=int(0.32 * S))
    ring = ring.resize((N, N), Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.8))
    halo = Image.new("L", (N * SS, N * SS), 0)
    dh = ImageDraw.Draw(halo)
    dh.ellipse((c - r - 0.5 * S, c - r - 0.5 * S, c + r + 0.5 * S, c + r + 0.5 * S), outline=255, width=int(1.2 * S))
    halo = halo.resize((N, N), Image.LANCZOS).filter(ImageFilter.GaussianBlur(2.5))
    Image.merge("RGB", (palm, ring, halo)).save("assets/inherit/fozhang/palm_mask.png", optimize=True)
    print("ok")


main()
