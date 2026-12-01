# -*- coding: utf-8 -*-
"""国风（朱砂 + 金线 + 祥云）素材加工（2026-11-30，启灵页第二轮）。
原图是 image-gen 出的（_tasks/draw3d/raw/，提示词记在本文件末尾）：
  back_b.jpg  卡背（seedream-5.0；右下角有「AI生成」水印——拿左下角镜像盖掉）
  banner.png  横幅按钮底板（gpt-image-2，白底）
  round.png   海棠形圆钮底板（gpt-image-2，白底）
出：
  assets/inherit/draw3d/back_art.png   卡背原色（朱砂 + 金线 + 米白祥云，圆角）
  assets/inherit/draw3d/back_mask.png  卡背分色（R = 朱砂底、G = 深绛、B = 金线）——着色器按品阶把底色 / 深色 / 线色换掉（见 shaders/draw_card3d.gdshader）
  assets/inherit/card_back.png / card_back_mono.png   2D 卡用的卡背换成同一张图（老图备份在 _tasks/backup_20261130_draw3d/）
  assets/ui/fest_btn_{red,cream,grey}.png   横幅按钮（三段拉伸：两头各 CAP 像素不拉）
  assets/ui/fest_round_{red,cream}.png      圆钮
  _tasks/draw3d/raw/preview_*.jpg           小样（五阶卡背、按钮）
用法：python -I _tasks/draw3d/make_fest.py [back] [ui] [preview]（不带参数 = 全做）
"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

RAW = "_tasks/draw3d/raw/"
OUT_BACK = "assets/inherit/draw3d/"
OUT_UI = "assets/ui/"

# 卡背原图里的四种颜色
B_FIELD = (209, 48, 24)
B_DARK = (160, 35, 17)
B_GOLD = (233, 146, 62)
B_CREAM = (249, 208, 136)
# 各品阶换成什么（底 / 深 / 线 / 米白往哪偏）——和 draw_stage.gd 的 BACK_PAL 对齐，这里只出小样用
TIER_PAL = [
    ((112, 120, 140), (78, 86, 106), (226, 214, 190), None),
    ((24, 138, 104), (14, 100, 80), (240, 196, 96), None),
    ((34, 96, 204), (22, 66, 156), (240, 196, 96), None),
    ((124, 56, 198), (88, 36, 150), (244, 190, 110), None),
    ((236, 160, 30), (196, 58, 24), (255, 232, 160), (255, 250, 232)),
]


def weights(rgb, refs, sigma=26.0):
    """每个像素离几种参考色多近（软的，和为 1）"""
    d = np.stack([((rgb - np.array(r, dtype=np.float32)) ** 2).sum(axis=2) for r in refs], axis=2)
    w = np.exp(-(d - d.min(axis=2, keepdims=True)) / (2.0 * sigma * sigma))
    return w / w.sum(axis=2, keepdims=True)


def recolor(rgb, refs, targets, sigma=26.0):
    """按参考色分块，把每块的颜色挪到 targets（None = 不动）：加差值，原来的明暗和抗锯齿边都留着"""
    w = weights(rgb, refs, sigma)
    out = rgb.copy()
    for i, t in enumerate(targets):
        if t is not None:
            out += w[:, :, i:i + 1] * (np.array(t, dtype=np.float32) - np.array(refs[i], dtype=np.float32))
    return np.clip(out, 0, 255)


def round_alpha(w, h, r, ss=4):
    m = Image.new("L", (w * ss, h * ss), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w * ss - 1, h * ss - 1], radius=r * ss, fill=255)
    return np.asarray(m.resize((w, h), Image.LANCZOS)).astype(np.float32) / 255.0


def load_back():
    im = Image.open(RAW + "back_b.jpg").convert("RGB")
    a = np.asarray(im).astype(np.float32)
    h, w, _ = a.shape
    # 右下角的水印：左下角镜像过来盖掉（边上羽化一点）
    x0, y0 = int(w * 0.76), int(h * 0.885)
    mir = a[:, ::-1, :]
    mask = np.zeros((h, w), dtype=np.float32)
    mask[y0:, x0:] = 1.0
    mk = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5))
    m = (np.asarray(mk).astype(np.float32) / 255.0)[:, :, None]
    a = a * (1.0 - m) + mir * m
    return a


def make_back():
    a = load_back()
    h, w, _ = a.shape
    W, H = 512, 768
    big = Image.fromarray(a.astype(np.uint8))
    art = np.asarray(big.resize((W, H), Image.LANCZOS)).astype(np.float32)
    wt = weights(art, [B_FIELD, B_DARK, B_GOLD, B_CREAM], 24.0)
    alpha = round_alpha(W, H, 34)
    rgba = np.dstack([art, alpha * 255.0]).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(OUT_BACK + "back_art.png")
    mk = np.dstack([wt[:, :, 0], wt[:, :, 1], wt[:, :, 2]]) * 255.0
    # 分色图稍微糊一点（原图是 JPEG，边上的权重有噪点；换色差得远时会出毛边）
    Image.fromarray(mk.astype(np.uint8), "RGB").filter(ImageFilter.GaussianBlur(0.7)).save(OUT_BACK + "back_mask.png")
    # 2D 卡用的两张：彩色的就是这张；灰度的 = 暗底亮线（乘品阶色用）
    Image.fromarray(rgba, "RGBA").save("assets/inherit/card_back.png")
    lum = wt[:, :, 0] * 0.2 + wt[:, :, 1] * 0.1 + wt[:, :, 2] * 0.82 + wt[:, :, 3] * 1.0
    mono = np.dstack([lum * 255.0] * 3 + [alpha * 255.0]).astype(np.uint8)
    Image.fromarray(mono, "RGBA").save("assets/inherit/card_back_mono.png")
    print("back ok", rgba.shape)


def tier_back(t, art=None, wt=None):
    if art is None:
        art = np.asarray(Image.open(OUT_BACK + "back_art.png").convert("RGB")).astype(np.float32)
    if wt is None:
        wt = np.asarray(Image.open(OUT_BACK + "back_mask.png").convert("RGB")).astype(np.float32) / 255.0
    f, d, l, c = TIER_PAL[t]
    out = art.copy()
    out += wt[:, :, 0:1] * (np.array(f, dtype=np.float32) - np.array(B_FIELD, dtype=np.float32))
    out += wt[:, :, 1:2] * (np.array(d, dtype=np.float32) - np.array(B_DARK, dtype=np.float32))
    out += wt[:, :, 2:3] * (np.array(l, dtype=np.float32) - np.array(B_GOLD, dtype=np.float32))
    if c is not None:
        cw = np.clip(1.0 - wt.sum(axis=2, keepdims=True), 0, 1)
        out += cw * (np.array(c, dtype=np.float32) - np.array(B_CREAM, dtype=np.float32))
    return np.clip(out, 0, 255)


def preview_backs():
    a = np.asarray(Image.open(OUT_BACK + "back_art.png").convert("RGBA")).astype(np.float32)
    al = a[:, :, 3:4] / 255.0
    tiles = [a[:, :, :3]] + [tier_back(t) for t in range(5)]
    bg = np.array([18, 20, 44], dtype=np.float32)
    row = [np.clip(t * al + bg * (1 - al), 0, 255) for t in tiles]
    sheet = np.concatenate([np.pad(r, ((16, 16), (12, 12), (0, 0)), constant_values=20) for r in row], axis=1)
    im = Image.fromarray(sheet.astype(np.uint8))
    im = im.resize((im.width // 2, im.height // 2), Image.LANCZOS)
    im.save(RAW + "preview_backs.jpg", quality=90)
    print("preview", im.size)


def cut_white(path, pad=10):
    """白底上的一块图 → RGBA（从四角漫水找出白底；边上那一圈按绿通道算半透明、把白色去掉）"""
    im = Image.open(path).convert("RGB")
    a = np.asarray(im).astype(np.float32)
    h, w, _ = a.shape
    near_white = (a.min(axis=2) > 205).astype(np.uint8) * 255
    fl = Image.fromarray(near_white, "L").copy()      # 不 copy 的话是只读的，漫水填不进去
    for xy in [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]:
        if fl.getpixel(xy) == 255:
            ImageDraw.floodfill(fl, xy, 128)
    bg = (np.asarray(fl) == 128)
    # 靠近白底的一圈（里外各 3 像素）：按「有多不白」算透明度
    bgi = Image.fromarray((bg * 255).astype(np.uint8), "L")
    grow_bg = np.asarray(bgi.filter(ImageFilter.MaxFilter(7))) > 0          # 白底往里长 3 像素
    grow_fg = np.asarray(bgi.filter(ImageFilter.MinFilter(7))) == 0         # 图往外长 3 像素
    band = (grow_bg & ~bg) | (grow_fg & bg)
    g = a[:, :, 1]
    ua = np.clip((250.0 - g) / 190.0, 0.0, 1.0)
    alpha = np.where(bg, 0.0, 1.0).astype(np.float32)
    alpha = np.where(band, ua, alpha)
    alpha = np.where(band & ~bg & (ua > 0.92), 1.0, alpha)
    # 去掉混进来的白
    al3 = np.maximum(alpha, 0.02)[:, :, None]
    rgb = np.where(band[:, :, None], np.clip((a - (1.0 - al3) * 255.0) / al3, 0, 255), a)
    ys, xs = np.where(alpha > 0.03)
    x0, x1, y0, y1 = max(xs.min() - pad, 0), min(xs.max() + pad, w - 1), max(ys.min() - pad, 0), min(ys.max() + pad, h - 1)
    return rgb[y0:y1 + 1, x0:x1 + 1], alpha[y0:y1 + 1, x0:x1 + 1]


def save_rgba(rgb, alpha, path, size):
    """预乘着缩小（边上不带白边 / 黑边）"""
    pm = np.dstack([rgb * alpha[:, :, None], alpha * 255.0]).astype(np.float32)
    im = Image.fromarray(np.clip(pm, 0, 255).astype(np.uint8), "RGBA").resize(size, Image.LANCZOS)
    p = np.asarray(im).astype(np.float32)
    al = np.maximum(p[:, :, 3:4] / 255.0, 1e-3)
    out = np.dstack([np.clip(p[:, :, :3] / al, 0, 255), p[:, :, 3]]).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(path)
    return out


U_RED = (206, 22, 24)
U_EDGE = (176, 16, 30)
U_GOLD = (248, 190, 92)
# 按钮的朱砂往卡背那个橙一点的红靠
V_RED = (203, 52, 32)
V_EDGE = (146, 30, 20)
V_GOLD = (244, 196, 104)


def make_ui():
    # ---- 横幅 ----
    rgb, al = cut_white(RAW + "banner.png")
    h, w = al.shape
    bw = 760
    bh = int(round(h * bw / float(w) / 2.0)) * 2
    refs = [U_RED, U_EDGE, U_GOLD]
    red = recolor(rgb, refs, [V_RED, V_EDGE, V_GOLD], 30.0)
    save_rgba(red, al, OUT_UI + "fest_btn_red.png", (bw, bh))
    cream = recolor(rgb, refs, [(250, 238, 212), (196, 150, 96), (222, 150, 58)], 30.0)
    save_rgba(cream, al, OUT_UI + "fest_btn_cream.png", (bw, bh))
    grey = recolor(rgb, refs, [(96, 92, 100), (62, 58, 66), (150, 142, 132)], 30.0)
    save_rgba(grey, al, OUT_UI + "fest_btn_grey.png", (bw, bh))
    print("banner", (bw, bh), "cap px ~", int(bw * 0.2))
    # ---- 圆钮 ----
    rgb, al = cut_white(RAW + "round.png")
    refs2 = [(212, 24, 28), (176, 16, 30), U_GOLD]
    red = recolor(rgb, refs2, [V_RED, V_EDGE, V_GOLD], 30.0)
    save_rgba(red, al, OUT_UI + "fest_round_red.png", (224, int(round(224.0 * al.shape[0] / al.shape[1]))))
    cream = recolor(rgb, refs2, [(250, 238, 212), (196, 150, 96), (222, 150, 58)], 30.0)
    save_rgba(cream, al, OUT_UI + "fest_round_cream.png", (224, int(round(224.0 * al.shape[0] / al.shape[1]))))
    print("round ok")


def preview_ui():
    names = ["fest_btn_red", "fest_btn_cream", "fest_btn_grey", "fest_round_red", "fest_round_cream"]
    ims = [Image.open(OUT_UI + n + ".png").convert("RGBA") for n in names]
    W = 800
    H = sum(i.height for i in ims) + 20 * (len(ims) + 1)
    for bgc, tag in [((20, 22, 46), "dark"), ((240, 232, 214), "light")]:
        sheet = Image.new("RGB", (W, H), bgc)
        y = 20
        for i in ims:
            sheet.paste(i, ((W - i.width) // 2, y), i)
            y += i.height + 20
        sheet.save(RAW + "preview_ui_%s.jpg" % tag, quality=90)
    print("preview ui")


def make_dock_icon():
    """主城右上那一排圆钮的「启灵」图标（白色线描、透明底，和 meta_icon_*.png 一个路数：游戏里乘金色）：一张斜着的卡 + 卡上一颗四角星 + 旁边两点星光"""
    import math
    S, ss = 256, 4
    im = Image.new("L", (S * ss, S * ss), 0)
    d = ImageDraw.Draw(im)
    lw = 11 * ss

    def rot(pts, ang, c):
        ca, sa = math.cos(ang), math.sin(ang)
        return [(c[0] + (x - c[0]) * ca - (y - c[1]) * sa, c[1] + (x - c[0]) * sa + (y - c[1]) * ca) for x, y in pts]

    def rrect(cx, cy, w, h, r, ang, n=10):
        pts = []
        for (ox, oy, a0) in [(w / 2 - r, -h / 2 + r, -90), (w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180)]:
            for i in range(n + 1):
                a = math.radians(a0 + 90.0 * i / n)
                pts.append((cx + ox + r * math.cos(a), cy + oy + r * math.sin(a)))
        return rot(pts, ang, (cx, cy))

    def star(cx, cy, r, k=0.36):
        pts = []
        for i in range(8):
            a = math.pi * 2 * i / 8 - math.pi / 2
            rr = r if i % 2 == 0 else r * k
            pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
        return pts

    c = (118 * ss, 138 * ss)
    card = rrect(c[0], c[1], 104 * ss, 150 * ss, 16 * ss, math.radians(-12))
    d.line(card + [card[0], card[1]], fill=255, width=lw, joint="curve")
    d.polygon(star(c[0], c[1], 34 * ss), fill=255)
    d.polygon(star(196 * ss, 62 * ss, 26 * ss, 0.3), fill=255)
    d.polygon(star(214 * ss, 122 * ss, 13 * ss, 0.3), fill=255)
    a = np.asarray(im.resize((S, S), Image.LANCZOS))
    out = np.dstack([np.full((S, S, 3), 255, dtype=np.uint8), a])
    Image.fromarray(out, "RGBA").save(OUT_UI + "meta_icon_draw.png")
    print("dock icon ok")


if __name__ == "__main__":
    what = sys.argv[1:] or ["back", "ui", "icon", "preview"]
    if "icon" in what:
        make_dock_icon()
    if "back" in what:
        make_back()
    if "ui" in what:
        make_ui()
    if "preview" in what:
        preview_backs()
        preview_ui()

# 提示词（2026-11-30）：
# back_b（seedream-5.0，1024×1536）/ back_a（gpt-image-2，没用）：
#   A vertical 2:3 trading card back design filling the entire canvas edge to edge ..., Chinese guofeng festive flat vector illustration ...
#   Vermilion red field. A thin elegant gold border line ... ruyi-cloud corner ornaments. Center: a large circular medallion ring in gold; inside it a
#   glowing golden elixir pearl floating above stylised swirling auspicious clouds, with a slim crescent moon ... Strictly limited flat palette ... no text ...
# banner（gpt-image-2，1536×1024）：A single wide horizontal game UI button plate, Chinese guofeng festive style ...: a long vermilion red banner with softly
#   notched scalloped ends, a slightly darker crimson outer edge, a thin gold inner outline ..., a tiny golden ruyi cloud ornament ... far right end and a tiny
#   golden crescent moon at the far left end; the whole middle part is plain flat vermilion red and completely empty ... on a pure white background
# round（gpt-image-2，1024×1024）：A single round game UI button plate ...: a vermilion red disc with a soft four-lobed quatrefoil silhouette (begonia-shaped),
#   slightly darker crimson rim, a thin gold ring outline just inside the edge, completely empty flat red center ... pure white background
# （gpt-image-2 开 quality=high 一张约 0.17～0.21 美元，seedream 约 0.04；下次别开 high）
