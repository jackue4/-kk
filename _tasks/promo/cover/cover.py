"""视频封面：用宣传片里的实机画面（驭龙侧拍那一帧）做主视觉，加调色、片名和卖点。
用法：python cover.py      → ../out/修仙_封面.png / .jpg（1920×1080），外加一张不带卖点条的干净版
片名 / 副题 / 卖点改下面几行重跑即可。"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "edit"))
import titles as T

TITLE = "修仙"
SUB_V = "开放世界修真"        # 片名旁竖排的副题
FEATS = ["大世界探索", "杀人夺宝", "上古传承", "法诀构筑", "启灵抽卡"]
SRC = os.path.join(HERE, "cand", "f_dr__f_dr_side_sun_040.png")
W, H = 1920, 1080


def radial(cx, cy, rx, ry, power=2.0):
    """0~1 的椭圆径向渐变（中心 1）"""
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    d = np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2)
    return np.clip(1.0 - d, 0.0, 1.0) ** power


def grade(img):
    img = ImageEnhance.Color(img).enhance(1.22)
    img = ImageEnhance.Contrast(img).enhance(1.10)
    a = np.asarray(img).astype(np.float32) / 255.0
    yy = np.linspace(0, 1, H, dtype=np.float32)[:, None]
    xx = np.linspace(0, 1, W, dtype=np.float32)[None, :]
    # 天空压成深紫蓝：越靠上、越靠左越深（给片名让出一块暗底），龙所在的中右部基本不动
    sky = np.clip(1.0 - yy / 0.60, 0, 1) ** 1.05
    left = np.clip(1.0 - xx / 0.40, 0, 1) ** 0.9
    k = np.clip(0.92 * sky + 0.95 * left * (0.55 + 0.45 * (1 - yy)), 0, 1)[..., None]
    deep = np.array([0.15, 0.09, 0.34], dtype=np.float32)
    a = a * (1 - 0.80 * k) + (a * deep * 1.9) * (0.80 * k)
    # 底部压一条暗带放卖点
    bot = np.clip((yy - 0.80) / 0.20, 0, 1)[..., None]
    a = a * (1 - 0.62 * bot)
    # 龙头后面一团暖光 + 龙身一带提亮一点
    glow = radial(900, 500, 700, 420, 2.0)[..., None]
    a = 1 - (1 - a) * (1 - glow * np.array([0.62, 0.42, 0.12], dtype=np.float32))
    # 暗角
    vig = 1.0 - 0.42 * (1 - radial(W / 2, H / 2, W * 0.78, H * 0.92, 0.9))[..., None]
    a = a * vig
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).convert("RGBA")


def text_mask(text, fonts, size, spacing=0, stroke=0):
    tw, _ = T.text_size(text, fonts, size, spacing)
    pad = 60 + stroke * 2
    m = Image.new("L", (tw + pad * 2, int(size * 1.5) + pad * 2), 0)
    d = ImageDraw.Draw(m)
    x = pad
    for ch, p in T._runs(text, fonts):
        f = T._font(p, size)
        d.text((x, pad), ch, font=f, fill=255, stroke_width=stroke, stroke_fill=255)
        x += f.getlength(ch) + spacing
    return m, pad


def gold_title(img, xy, text, size):
    """鎏金毛笔大字：深褐描边 + 外圈暗晕 + 上浅下深的金色渐变 + 顶上一道高光"""
    x0, y0 = xy
    body, pad = text_mask(text, T.BRUSH, size, spacing=int(size * 0.06), stroke=3)
    edge, _ = text_mask(text, T.BRUSH, size, spacing=int(size * 0.06), stroke=15)
    ox, oy = int(x0 - pad), int(y0 - pad)
    # 暗晕
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sh.paste(Image.new("RGBA", edge.size, (10, 4, 24, 235)), (ox + 6, oy + 12), edge.filter(ImageFilter.GaussianBlur(22)))
    img.alpha_composite(sh)
    img.alpha_composite(sh)
    # 深褐描边
    st = Image.new("RGBA", img.size, (0, 0, 0, 0))
    st.paste(Image.new("RGBA", edge.size, (58, 22, 10, 255)), (ox, oy), edge)
    img.alpha_composite(st)
    # 金色渐变
    h = body.size[1]
    yy = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    stops = [(0.00, (255, 250, 214)), (0.38, (255, 222, 120)), (0.62, (240, 176, 62)), (1.00, (176, 98, 26))]
    lo = (pad + size * 0.08) / h
    hi = (pad + size * 1.12) / h
    u = np.clip((yy[:, 0] - lo) / (hi - lo), 0, 1)
    xs = [st_[0] for st_ in stops]
    g = np.stack([np.interp(u, xs, [st_[1][c] for st_ in stops]) for c in range(3)], axis=1).reshape(h, 1, 3)
    grad = Image.fromarray(np.repeat(g, body.size[0], axis=1).astype(np.uint8)).convert("RGBA")
    fill = Image.new("RGBA", img.size, (0, 0, 0, 0))
    fill.paste(grad, (ox, oy), body)
    img.alpha_composite(fill)
    # 细亮边：字的内缘压一圈浅金
    inner = body.filter(ImageFilter.GaussianBlur(2.2)).point(lambda v: 255 if 60 < v < 200 else 0).filter(ImageFilter.GaussianBlur(1.0))
    rim = Image.new("RGBA", img.size, (0, 0, 0, 0))
    rim.paste(Image.new("RGBA", body.size, (255, 246, 200, 120)), (ox, oy - 2), inner)
    img.alpha_composite(rim)
    tw, _ = T.text_size(text, T.BRUSH, size, int(size * 0.06))
    return tw


def seal(img, x, y, w, h, text):
    """竖排朱砂印"""
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([x, y, x + w, y + h], radius=10, fill=(192, 46, 34, 255))
    d.rounded_rectangle([x + 5, y + 5, x + w - 5, y + h - 5], radius=7, outline=(255, 232, 214, 220), width=2)
    fs = int(w * 0.62)
    step = (h - 20) / len(text)
    for i, ch in enumerate(text):
        tw, _ = T.text_size(ch, T.BRUSH, fs)
        T.draw_text(img, (x + (w - tw) / 2, y + 10 + i * step + (step - fs) / 2 - fs * 0.1), ch, T.BRUSH, fs, (255, 244, 232, 255), shadow=0)


def chips(img, x, y, items):
    d = ImageDraw.Draw(img)
    fs = 40
    cx = x
    for it in items:
        tw, _ = T.text_size(it, T.SANS, fs, 4)
        w = tw + 52
        box = Image.new("RGBA", img.size, (0, 0, 0, 0))
        bd = ImageDraw.Draw(box)
        bd.rounded_rectangle([cx, y, cx + w, y + 70], radius=35, fill=(18, 10, 34, 190), outline=(232, 190, 108, 255), width=3)
        img.alpha_composite(box)
        T.draw_text(img, (cx + 26, y + 11), it, T.SANS, fs, (255, 240, 206, 255), spacing=4, shadow=0)
        cx += w + 22
    return cx


def vtext(img, x, y, text, fonts, size, fill, step=1.22):
    """竖排一列字"""
    for i, ch in enumerate(text):
        tw, _ = T.text_size(ch, fonts, size)
        T.draw_text(img, (x + (size - tw) / 2, y + i * size * step), ch, fonts, size, fill, shadow=9, shadow_alpha=230, stroke=1, stroke_fill=(40, 20, 10, 255))


def build(with_feats, out):
    img = grade(Image.open(SRC).convert("RGB"))
    # 竖排片名（龙头在画面三分之一处朝左，横排大字会压住龙头）：左侧一列两个大字，旁边一方印 + 一列副题
    size = 350
    x0, y0 = 96, 34
    for i, ch in enumerate(TITLE):
        gold_title(img, (x0, y0 + i * int(size * 1.04)), ch, size)
    sx = x0 + size + 52
    seal(img, sx, y0 + 62, 80, 244, "实机预告")
    d = ImageDraw.Draw(img)
    d.line([sx + 40, y0 + 330, sx + 40, y0 + 372], fill=(232, 190, 108, 255), width=3)
    vtext(img, sx + 12, y0 + 392, SUB_V, T.SANS, 56, (255, 244, 220, 255))
    if with_feats:
        chips(img, 104, H - 118, FEATS)
    rgb = img.convert("RGB")
    rgb.save(out + ".png")
    rgb.save(out + ".jpg", quality=93)
    print(out)


if __name__ == "__main__":
    o = os.path.join(HERE, "..", "out")
    build(True, os.path.join(o, "修仙_封面"))
    build(False, os.path.join(o, "修仙_封面_无卖点条"))
    if T.missing:
        print("missing", "".join(T.missing))
