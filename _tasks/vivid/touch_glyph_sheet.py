"""触屏新图标的样张和手机布局预览（给负责人确认用，不进游戏）：照游戏里打算的画法把圆片 / 外圈 / 冷却 / 发光拼上去。
用法：python _tasks/vivid/touch_glyph_sheet.py <输出目录> [<手机底图.jpg>]
图标来自 touch_glyph_gen.py 的输出；配色照 docs/10（主题蓝 #2f6bff、亮蓝 #8cc4ff）。
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.dirname(os.path.dirname(HERE))
ICONS = os.path.join(os.path.dirname(SRC), "美术资源", "05_界面与图标", "触屏按键_圆润剪影")
FONT = os.path.join(SRC, "assets", "fonts", "RoundUI-Bold.subset.otf")
BLUE, SKY, NIGHT = (47, 107, 255), (140, 196, 255), (24, 28, 42)
K = 2      # 画的时候放大几倍再缩


def font(px): return ImageFont.truetype(FONT, int(px * K))


def layer(im): return Image.new("RGBA", im.size, (0, 0, 0, 0))


def text(im, xy, s, px, fill=(255, 255, 255, 255), anchor="mm", ow=0, slant=0):
    lay = layer(im)
    ImageDraw.Draw(lay).text((xy[0] * K, xy[1] * K), s, fill, font(px), anchor, stroke_width=int(ow * K), stroke_fill=(16, 20, 34, 235))
    if slant:
        k = np.tan(np.radians(slant))
        lay = lay.transform(lay.size, Image.AFFINE, (1, k, -k * xy[1] * K, 0, 1, 0), Image.BICUBIC)
    im.alpha_composite(lay)


def btn(im, c, r, name, st="on", num="", ring=None, key=None, dim_icon=None):
    """st：on 平时 / down 按下 / ready 大招可放 / cd 冷却 / off 不可用"""
    # 只在按钮周围一块上画，省时间
    pad = int(r * 1.75 * K) + 8
    x0, y0 = int(c[0] * K) - pad, int(c[1] * K) - pad
    box = (x0, y0, x0 + pad * 2, y0 + pad * 2)
    tile = im.crop(box)
    o = np.array([c[0] * K - x0, c[1] * K - y0])
    R = r * K
    yy, xx = np.mgrid[0:pad * 2, 0:pad * 2].astype(np.float32)
    d = np.hypot(xx + 0.5 - o[0], yy + 0.5 - o[1])
    ang = np.degrees(np.arctan2(xx + 0.5 - o[0], -(yy + 0.5 - o[1]))) % 360.0

    def put(alpha, col):
        a = np.clip(alpha, 0, 1)
        if not isinstance(col, np.ndarray):
            col = np.broadcast_to(np.array(col[:3], np.float32), a.shape + (3,))
        arr = np.dstack([col, a * 255]).round().astype(np.uint8)
        tile.alpha_composite(Image.fromarray(arr, "RGBA"))

    def circ(rad): return np.clip(rad - d + 0.5, 0, 1)
    def rim(rad, w): return np.clip(w / 2 - np.abs(d - rad) + 0.5, 0, 1)

    ready, down, off, cd = st == "ready", st == "down", st == "off", st == "cd"
    if ready:
        put(np.exp(-((d - R) / (R * 0.17)) ** 2) * 0.75, BLUE)
        put(np.where(d > R, np.exp(-(d - R) / (R * 0.22)), 0) * 0.35, BLUE)
        put(rim(R * 1.24, 1.6 * K) * 0.55, SKY)
        t = np.clip(d / R, 0, 1)[..., None]
        put(circ(R * 0.98) * 0.86, np.array((22, 46, 128), np.float32) * (1 - t ** 2) + np.array(BLUE, np.float32) * t ** 2)
    elif down:
        put(circ(R) * 0.94, BLUE)
        put(np.where(d > R, np.exp(-(d - R) / (R * 0.12)), 0) * 0.5, BLUE)
    else:
        put(circ(R) * (0.34 if off else 0.5), (44, 50, 68))
        put(np.clip(d / R, 0, 1) ** 5 * circ(R) * (0.05 if off else 0.14), (255, 255, 255))      # 圆片边缘微微亮，像参考图那层薄玻璃
    put(rim(R * 1.075, R * 0.15) * (0.05 if off else 0.1), (255, 255, 255))      # 外面一圈很淡的宽边
    if ready:
        put(rim(R, 5.0 * K), SKY)
        put(rim(R, 2.4 * K), (255, 255, 255))
        for a in (-62, 118):
            g = np.array([o[0] + R * np.cos(np.radians(a)), o[1] + R * np.sin(np.radians(a))])
            gx, gy = np.abs(xx + 0.5 - g[0]), np.abs(yy + 0.5 - g[1])
            put(np.clip((5.5 * K - np.sqrt(gx + 0.01) * np.sqrt(gy + 0.01) * 2.2 - (gx + gy) * 0.62) / K, 0, 1), (255, 255, 255))
    else:
        put(rim(R, 2.0 * K) * (0.28 if off else (0.95 if down else 0.62)), (255, 255, 255))
    if cd:
        put(circ(R * 0.98) * np.where(ang < 236, 1, 0) * 0.5, (10, 12, 22))
        put(rim(R, 3.0 * K) * np.where(ang >= 236, 1, 0), SKY)
    if ring is not None:      # 剩余时间圈
        put(rim(R * 1.13, 6.5 * K) * 0.55, (10, 12, 22))
        put(rim(R * 1.13, 4.5 * K) * np.where(ang < 360 * ring, 1, 0), SKY)
    # 图标：垫一层很轻的暗影，亮地面上也看得清
    ic = Image.open(os.path.join(ICONS, name + ".png")).getchannel("A")
    s = int(R * 1.6)
    ic = ic.resize((s, s), Image.LANCZOS)
    full = Image.new("L", tile.size, 0)
    full.paste(ic, (int(o[0] - s / 2), int(o[1] - s / 2)))
    skill = name.startswith("skill")
    k = (0.0 if skill else 0.3) if (cd or num) else (0.4 if off else 1.0)      # 技能图标本身是数字：冷却时让开，免得和秒数叠在一起
    if dim_icon is not None:
        k = dim_icon
    sh = np.asarray(full.filter(ImageFilter.GaussianBlur(R * 0.045)), np.float32) / 255
    put(sh * 0.42 * k, (10, 14, 30))
    put(np.asarray(full, np.float32) / 255 * k, (255, 255, 255))
    im.paste(tile, box)
    if num:
        text(im, (c[0], c[1] + r * 0.02), num, r * 0.86, fill=SKY + (255,) if skill else (255, 255, 255, 255), ow=max(r * 0.07, 2.5))
        if skill:      # 第几个技能缩到下沿一枚小胶囊里
            lay = layer(im)
            kw, kh, ky = r * 0.34, r * 0.23, c[1] + r * 0.98
            ImageDraw.Draw(lay).rounded_rectangle([(c[0] - kw) * K, (ky - kh) * K, (c[0] + kw) * K, (ky + kh) * K], kh * K, fill=(20, 24, 38, 245), outline=(255, 255, 255, 150), width=int(1.3 * K))
            im.alpha_composite(lay)
            text(im, (c[0], ky), name[-1], r * 0.34, slant=9)
    if key:
        ky = c[1] + r * 1.3
        lay = layer(im)
        kw, kh = 21, 13.5
        ImageDraw.Draw(lay).rounded_rectangle([(c[0] - kw) * K, (ky - kh) * K, (c[0] + kw) * K, (ky + kh) * K], kh * K, fill=(38, 42, 54, 225))
        im.alpha_composite(lay)
        text(im, (c[0], ky), key, 19, slant=11)


def cap(im, x, y, s, px=22):
    w = ImageDraw.Draw(im).textlength(s, font(px)) / K
    lay = layer(im)
    ImageDraw.Draw(lay).rounded_rectangle([x * K, (y - px * 0.85) * K, (x + w + px * 1.5) * K, (y + px * 0.85) * K], px * 0.85 * K, fill=(12, 15, 26, 235))
    im.alpha_composite(lay)
    text(im, (x + px * 0.75, y), s, px, anchor="lm")


def finish(im, p):
    im.convert("RGB").resize((im.width // K, im.height // K), Image.LANCZOS).save(p, quality=95)
    print(p)


MAIN = [("attack", "攻击"), ("dash", "闪避"), ("skill1", "技能 1"), ("skill2", "技能 2"), ("skill3", "技能 3"), ("skill4", "技能 4"), ("swap", "武器切换")]
WHEEL = [("w_fist", "拳"), ("w_sword", "剑"), ("w_magic", "魔法"), ("w_fruit", "果实技能")]


def sheet(out):
    w, h = 1700, 1130
    # 底：上深下浅的夜色，给半透圆片一点可透的东西
    g = np.linspace(0, 1, h * K)[:, None, None]
    im = Image.fromarray((np.array((54, 66, 104)) * (1 - g) + np.array((30, 36, 60)) * g).repeat(w * K, 1).astype(np.uint8)).convert("RGBA")
    cap(im, 50, 50, "七颗通用图标")
    for i, (n, t) in enumerate(MAIN):
        x = 155 + i * 232
        btn(im, (x, 190), 86, n)
        text(im, (x, 312), t, 26)
    cap(im, 50, 388, "长按武器切换展开的四颗")
    for i, (n, t) in enumerate(WHEEL):
        x = 125 + i * 170
        btn(im, (x, 500), 60, n, "down" if n == "w_sword" else "on")
        text(im, (x, 592), t, 23)
    cap(im, 800, 388, "觉醒和载具")
    for i, (n, t, st) in enumerate((("awaken", "觉醒", "ready"), ("car", "载具", "on"))):
        x = 885 + i * 180
        btn(im, (x, 500), 60, n, st)
        text(im, (x, 592), t, 23)
    cap(im, 50, 668, "各种状态")
    states = [("skill1", "on", "平时", {}), ("skill1", "down", "按下", {}), ("skill2", "cd", "冷却中", {"num": "6"}), ("skill3", "off", "不可用", {}), ("skill4", "ready", "技能 4 可释放", {}),
              ("w_fruit", "on", "果实变身剩余时间", {"num": "12", "ring": 0.8})]
    for i, (n, st, t, kw) in enumerate(states):
        x = 150 + i * 280
        btn(im, (x, 786), 70, n, st, **kw)
        text(im, (x, 896), t, 23)
    # 实际大小：亮底 / 暗底
    y0 = 950
    d = ImageDraw.Draw(im)
    d.rectangle([0, y0 * K, w * K // 2, h * K], fill=(206, 200, 208, 255))
    d.rectangle([w * K // 2, y0 * K, w * K, h * K], fill=(26, 32, 50, 255))
    cap(im, 50, y0 + 34, "实际大小", 18)
    for side in (0, 1):
        for i, (n, _) in enumerate(MAIN):
            btn(im, (side * w / 2 + 100 + i * 112, y0 + 112), 46 if n != "attack" else 52, n, "ready" if n == "skill4" else "on")
    finish(im, os.path.join(out, "触屏图标样张.png"))


# 手机布局（1701×900 设计分辨率，偏移照 touch_controls.gd 的写法：相对右下角）
LAYOUT = [("attack", (-160, -158), 86, "on"), ("dash", (-336, -100), 58, "on"), ("skill1", (-338, -238), 56, "on"), ("skill2", (-236, -334), 56, "on"),
          ("skill3", (-100, -350), 56, "cd"), ("skill4", (-394, -372), 60, "ready"), ("swap", (-92, -482), 46, "on")]


def phone(out, bg):
    b = Image.open(bg).convert("RGBA")
    w, h = b.size
    for tag in ("平时", "长按切换", "果实变身"):
        im = b.resize((w * K, h * K), Image.LANCZOS)
        for n, off, r, st in LAYOUT:
            c = (w + off[0], h + off[1])
            if tag == "长按切换" and n == "swap":
                st = "down"
            kw = {"num": "6"} if st == "cd" else {}
            if tag == "果实变身":
                if n == "swap":
                    n, kw = "w_fruit", {"num": "12", "ring": 0.8}
            btn(im, c, r, n, st, **kw)
            if tag == "长按切换" and n == "swap":
                for (wn, _), a in zip(WHEEL, (170, 204, 238, 272)):
                    p = (c[0] + 156 * np.cos(np.radians(a)), c[1] + 156 * np.sin(np.radians(a)))
                    btn(im, p, 38, wn, "down" if wn == "w_fruit" else "on")
        finish(im, os.path.join(out, "手机布局预览_%s.png" % tag))


if __name__ == "__main__":
    os.makedirs(sys.argv[1], exist_ok=True)
    if len(sys.argv) > 2:
        phone(sys.argv[1], sys.argv[2])
    else:
        sheet(sys.argv[1])
