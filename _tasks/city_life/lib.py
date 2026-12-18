"""CL-01 城市生活 · 公用：从迷你资源图鉴取渲染图（离线合成贴图用，只取用到的）、画图小工具。图鉴位置可用环境变量 MINIW_ATLAS 改。"""
import os, json, math, functools
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
ATLAS = os.environ.get("MINIW_ATLAS", "H:/迷你资源图鉴")
ROOT = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/") + "/../.."
TEX = ROOT + "/content/map_shibuya/textures/"
FB = "C:/Windows/Fonts/Noto Sans SC Bold (TrueType).otf"; FM = "C:/Windows/Fonts/Noto Sans SC Medium (TrueType).otf"; FI = "C:/Windows/Fonts/impact.ttf"; FH = "C:/Windows/Fonts/STHUPO.TTF"; FR = "C:/Windows/Fonts/FZ Cu Yuan M03S.ttf"


@functools.lru_cache(None)
def items():
    s = open(ATLAS + "/data/index.js", encoding="utf-8").read(); return json.JSONDecoder().raw_decode(s[s.index("=") + 1:].lstrip())[0]


def find(name, cat=None, k=0):
    r = [x for x in items() if x[1] == name and (cat is None or x[3] == cat)]
    assert len(r) > k, ("图鉴里没有", name, cat); return r[k]


@functools.lru_cache(None)
def pic(name, cat=None, k=0):
    """去掉四周空白的渲染图（RGBA）"""
    im = Image.open(ATLAS + "/img/t/" + find(name, cat, k)[5][1:] + ".webp").convert("RGBA"); q = np.array(im).astype(np.float32); c = (q[..., :3] / 255) ** .76; m = c.mean(2, keepdims=True); q[..., :3] = np.clip(m + (c - m) * 1.18, 0, 1) * 255; im = Image.fromarray(q.astype(np.uint8)); a = np.array(im)[..., 3] > 24; y, x = np.where(a); return im.crop((x.min(), y.min(), x.max() + 1, y.max() + 1))


@functools.lru_cache(None)
def font(p, s): return ImageFont.truetype(p, int(s))


def fit(p, t, w, s):
    while s > 8 and font(p, s).getlength(t) > w: s -= 1
    return font(p, s)


def scaled(im, h=None, w=None):
    k = h / im.height if h else w / im.width; return im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)


def sticker(im, r, col=(255, 255, 255)):
    """贴纸边：外扩 r 像素的纯色描边"""
    b = Image.new("RGBA", (im.width + r * 4, im.height + r * 4)); b.alpha_composite(im, (r * 2, r * 2)); a = b.getchannel("A").filter(ImageFilter.GaussianBlur(r * .55)).point(lambda v: 255 if v > 26 else int(v * 9)); o = Image.new("RGBA", b.size, col + (0,)); o.putalpha(a); o.alpha_composite(b); return o


def paste(dst, im, x, y): dst.alpha_composite(im, (0, 0)) if 0 else dst.paste(im, (int(round(x)), int(round(y))), im)


def grad(w, h, c1, c2, ang=90):
    a = math.radians(ang); X, Y = np.meshgrid((np.arange(w) + .5) / w - .5, (np.arange(h) + .5) / h - .5); t = np.clip((X * math.cos(a) + Y * math.sin(a)) / (abs(math.cos(a)) + abs(math.sin(a))) + .5, 0, 1)[..., None]
    return Image.fromarray((np.array(c1) + (np.array(c2) - np.array(c1)) * t).astype(np.uint8)).convert("RGBA")


def text(d, xy, t, f, fill, sw=0, sf=(0, 0, 0), anchor="la"): d.text(xy, t, font=f, fill=fill, stroke_width=sw, stroke_fill=sf, anchor=anchor)


def slant(im, k=.18): return im.transform((im.width + int(im.height * k), im.height), Image.AFFINE, (1, k, -im.height * k, 0, 1, 0), Image.BICUBIC)


def label(t, f, fill, sw=0, sf=(0, 0, 0), sh=None, k=0.0):
    """一段带描边（和错位投影）的字，单独一张图"""
    b = f.getbbox(t, stroke_width=sw); p = 6 + (abs(sh[0]) if sh else 0); im = Image.new("RGBA", (b[2] - b[0] + p * 2, b[3] - b[1] + p * 2)); d = ImageDraw.Draw(im); o = (p - b[0], p - b[1])
    if sh: d.text((o[0] + sh[0], o[1] + sh[0]), t, font=f, fill=sh[1], stroke_width=sw, stroke_fill=sh[1])
    d.text(o, t, font=f, fill=fill, stroke_width=sw, stroke_fill=sf); return slant(im, k) if k else im


def dots(w, h, step, r0, r1, col, ang=90):
    """网点渐变"""
    im = Image.new("RGBA", (w, h)); d = ImageDraw.Draw(im); a = math.radians(ang)
    for j in range(-1, int(h / step) + 2):
        for i in range(-1, int(w / step) + 2):
            x = (i + .5 * (j & 1)) * step; y = j * step * .87; t = min(1, max(0, ((x / w - .5) * math.cos(a) + (y / h - .5) * math.sin(a)) + .5)); r = r0 + (r1 - r0) * t
            if r > .3: d.ellipse((x - r, y - r, x + r, y + r), fill=col)
    return im


def burst(w, h, cx, cy, n, col, rng, r0=.2, wide=.5):
    im = Image.new("RGBA", (w, h)); d = ImageDraw.Draw(im); R = math.hypot(w, h)
    for i in range(n): a = (i + rng.uniform(-.2, .2)) / n * 2 * math.pi; b = math.pi / n * wide * rng.uniform(.6, 1.2); d.polygon([(cx + math.cos(a) * R * r0, cy + math.sin(a) * R * r0), (cx + math.cos(a - b) * R, cy + math.sin(a - b) * R), (cx + math.cos(a + b) * R, cy + math.sin(a + b) * R)], fill=col)
    return im
def star(d, x, y, r, col, n=5, k=.45, rot=0.0): d.polygon([(x + math.sin(rot + i * math.pi / n) * (r if i % 2 == 0 else r * k), y - math.cos(rot + i * math.pi / n) * (r if i % 2 == 0 else r * k)) for i in range(2 * n)], fill=col)
