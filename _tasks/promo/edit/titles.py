"""宣传片的字：片段字幕（左下角题字 + 一行说明）、章节题字卡、片尾。用 PIL 画成 1920×1080 的透明 PNG，剪辑时叠上去。
字体：题字用游戏随包的毛笔字体（Ma Shan Zheng，OFL），它没有的字逐字落到思源黑体 / 华文行楷；说明文字用思源黑体。"""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from fontTools.ttLib import TTFont

W, H = 1920, 1080
GAME = r"D:/GodotProjects/修仙游戏/assets/fonts/"
BRUSH = [GAME + "MaShanZheng-Regular.subset.ttf", r"C:/Windows/Fonts/STXINGKA.TTF"]
SERIF = [GAME + "SourceHanSerifSC-Heavy.subset.ttf", GAME + "SourceHanSerifSC-Heavy.patch.ttf", r"C:/Windows/Fonts/STZHONGS.TTF"]
SANS = [r"C:/Windows/Fonts/SourceHanSansCN-Normal.ttf", r"C:/Windows/Fonts/msyh.ttc"]
PAPER = (244, 236, 216, 255)
GOLD = (226, 188, 112, 255)
CINNABAR = (190, 52, 40, 255)
_cmaps = {}
_fonts = {}
missing = set()          # 毛笔字体里没有、落到后备字体上的字（出片前看一眼，能换词就换词）


def _cmap(path):
    if path not in _cmaps:
        try:
            _cmaps[path] = set(TTFont(path, fontNumber=0, lazy=True).getBestCmap().keys())
        except Exception:
            _cmaps[path] = set()
    return _cmaps[path]


def _font(path, size):
    k = (path, size)
    if k not in _fonts:
        _fonts[k] = ImageFont.truetype(path, size)
    return _fonts[k]


def _runs(text, fonts):
    """按字选字体，返回 [(字, 字体路径)]"""
    out = []
    for ch in text:
        pick = fonts[-1]
        for i, p in enumerate(fonts):
            if ord(ch) in _cmap(p) or ch == " ":
                pick = p
                if i > 0 and fonts is BRUSH:
                    missing.add(ch)
                break
        out.append((ch, pick))
    return out


def text_size(text, fonts, size, spacing=0):
    w = 0
    for ch, p in _runs(text, fonts):
        w += _font(p, size).getlength(ch) + spacing
    return int(w - spacing if text else 0), size


def draw_text(img, xy, text, fonts, size, fill, spacing=0, shadow=10, shadow_alpha=170, stroke=0, stroke_fill=(0, 0, 0, 255)):
    """在 RGBA 图上写一行字（带柔和的暗影，压在亮画面上也看得清）。xy = 左上角"""
    x, y = xy
    if shadow > 0:
        sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(sh)
        cx = x
        for ch, p in _runs(text, fonts):
            f = _font(p, size)
            d.text((cx, y), ch, font=f, fill=(0, 0, 0, shadow_alpha), stroke_width=max(stroke, 2), stroke_fill=(0, 0, 0, shadow_alpha))
            cx += f.getlength(ch) + spacing
        sh = sh.filter(ImageFilter.GaussianBlur(shadow))
        img.alpha_composite(sh)
        img.alpha_composite(sh)
    d = ImageDraw.Draw(img)
    cx = x
    for ch, p in _runs(text, fonts):
        f = _font(p, size)
        d.text((cx, y), ch, font=f, fill=fill, stroke_width=stroke, stroke_fill=stroke_fill)
        cx += f.getlength(ch) + spacing
    return cx


def _seal(img, x, y, s, ch):
    """朱砂小印：圆角方块里一个白字"""
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([x, y, x + s, y + s], radius=int(s * 0.16), fill=CINNABAR)
    d.rounded_rectangle([x + 4, y + 4, x + s - 4, y + s - 4], radius=int(s * 0.12), outline=(255, 236, 220, 210), width=2)
    fs = int(s * 0.66)
    tw, _ = text_size(ch, BRUSH, fs)
    draw_text(img, (x + (s - tw) / 2, y + (s - fs) / 2 - fs * 0.08), ch, BRUSH, fs, (255, 244, 232, 255), shadow=0)


def caption(title, sub, out, seal="", pos="bl"):
    """片段字幕：朱砂小印 + 毛笔题字 + 细金线 + 一行说明。pos：bl 左下 / br 右下 / tl 左上"""
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ts, ss = 92, 36
    tw, _ = text_size(title, BRUSH, ts, 4)
    sw, _ = text_size(sub, SANS, ss, 3) if sub else (0, 0)
    seal_s = 76 if seal else 0
    block_w = seal_s + (22 if seal else 0) + max(tw, sw)
    if pos == "br":
        x0 = W - 110 - block_w
    else:
        x0 = 110
    y0 = 96 if pos == "tl" else H - 250
    # 垫一片很淡的暗晕，字在亮背景上不飘
    pad = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(pad).rounded_rectangle([x0 - 50, y0 - 24, x0 + block_w + 70, y0 + 176], radius=60, fill=(0, 0, 0, 96))
    img.alpha_composite(pad.filter(ImageFilter.GaussianBlur(46)))
    x = x0
    if seal:
        _seal(img, x, y0 + 12, seal_s, seal)
        x += seal_s + 22
    draw_text(img, (x, y0), title, BRUSH, ts, PAPER, spacing=4, shadow=9, shadow_alpha=200)
    if sub:
        ly = y0 + ts + 22
        d = ImageDraw.Draw(img)
        d.line([x, ly, x + max(tw, sw), ly], fill=GOLD, width=2)
        draw_text(img, (x, ly + 12), sub, SANS, ss, (240, 230, 206, 255), spacing=3, shadow=6, shadow_alpha=210)
    img.save(out)
    return out


def card(big, small, out, big_size=190, tag=""):
    """章节题字卡（透明底，叠在黑场或压暗的画面上）：居中大字 + 金线 + 小字；tag = 上方的小字（章序）"""
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    tw, _ = text_size(big, BRUSH, big_size, 14)
    x = (W - tw) / 2
    y = H / 2 - big_size * 0.72
    if tag:
        gw, _ = text_size(tag, SANS, 30, 14)
        draw_text(img, ((W - gw) / 2, y - 64), tag, SANS, 30, GOLD, spacing=14, shadow=6)
    draw_text(img, (x, y), big, BRUSH, big_size, PAPER, spacing=14, shadow=18, shadow_alpha=220)
    if small:
        ly = int(y + big_size + 44)
        d = ImageDraw.Draw(img)
        d.line([W / 2 - 250, ly, W / 2 + 250, ly], fill=GOLD, width=2)
        d.regular_polygon((W / 2, ly, 7), 4, rotation=45, fill=GOLD)
        sw, _ = text_size(small, SANS, 40, 10)
        draw_text(img, ((W - sw) / 2, ly + 26), small, SANS, 40, (236, 226, 204, 255), spacing=10, shadow=8)
    img.save(out)
    return out


def line(text, out, size=64, y=None, fonts=None, spacing=10, fill=PAPER):
    """一行居中的字（冷开场的旁白句、片尾的一行行动号召）"""
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    fonts = fonts or BRUSH
    tw, _ = text_size(text, fonts, size, spacing)
    draw_text(img, ((W - tw) / 2, (H - size) / 2 if y is None else y), text, fonts, size, fill, spacing=spacing, shadow=12, shadow_alpha=220)
    img.save(out)
    return out


def tag(text, out, pos="tr"):
    """角上的小标签（例如「实机画面」）"""
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    tw, _ = text_size(text, SANS, 28, 4)
    x = W - 70 - tw if pos == "tr" else 70
    draw_text(img, (x, 48), text, SANS, 28, (240, 232, 214, 230), spacing=4, shadow=5)
    img.save(out)
    return out


if __name__ == "__main__":
    os.makedirs("work", exist_ok=True)
    caption("上古传承", "化身神龙 · 一掌镇世", "work/_t_cap.png", seal="承")
    card("大世界", "三千里山河 · 无缝探索", "work/_t_card.png", tag="第 三 章")
    print("missing in brush font:", "".join(sorted(missing)))
