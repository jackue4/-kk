# -*- coding: utf-8 -*-
"""六座传送门里的画：python _tasks/academy/portal.py → assets/academy/portal.webp（3×2，每张 512）
底片是 stills.sh 拍的各关实景（_shots/preview/acs_*.jpg 等），试炼模拟舱那张是画的。"""
import io
import math
import os
import sys

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import layout as L

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
PV = os.path.join(ROOT, '_shots', 'preview')
N = 512


def crop(fn, cx, cy, s, sat=1.1, con=1.0, bri=1.0):
    """cx, cy, s 都是占图的比例（s = 边长 / 图高）"""
    im = Image.open(os.path.join(PV, fn)).convert('RGB')
    w, h = im.size
    k = s * h
    b = (cx * w - k / 2, cy * h - k / 2, cx * w + k / 2, cy * h + k / 2)
    im = im.resize((N, N), Image.LANCZOS, box=(max(0, b[0]), max(0, b[1]), min(w, b[2]), min(h, b[3])))
    im = ImageEnhance.Color(im).enhance(sat)
    im = ImageEnhance.Contrast(im).enhance(con)
    return ImageEnhance.Brightness(im).enhance(bri)


def sim():
    S = 2
    n = N * S
    im = Image.new('RGB', (n, n))
    d = ImageDraw.Draw(im)
    for y in range(n):
        t = y / n
        c = (int(6 + 10 * t), int(34 + 70 * max(0, 1 - abs(t - 0.5) * 2.4)), int(70 + 60 * max(0, 1 - abs(t - 0.5) * 2)))
        d.line([(0, y), (n, y)], fill=c)
    hz = n * 0.5
    g = Image.new('RGB', (n, n))
    q = ImageDraw.Draw(g)
    col = (46, 230, 214)
    for sgn in (1, -1):
        for k in range(1, 16):
            y = hz + sgn * (n * 0.5) * (1.0 / (1 + 0.55 * (15 - k))) if k < 15 else hz + sgn * n * 0.5
            q.line([(0, y), (n, y)], fill=(20, 130, 150) if sgn < 0 else col, width=3)
        for k in range(-14, 15):
            q.line([(n / 2 + k * n * 0.012, hz + sgn * 8), (n / 2 + k * n * 0.16, hz + sgn * n * 0.5)], fill=(20, 130, 150) if sgn < 0 else col, width=3)
    for (cx, cy, r, c) in ((0.5, 0.5, 0.20, (255, 255, 255)), (0.5, 0.5, 0.27, (90, 138, 255)), (0.5, 0.5, 0.12, (46, 230, 214))):
        pts = [(n * cx + n * r * math.cos(math.pi / 3 * k), n * cy + n * r * math.sin(math.pi / 3 * k)) for k in range(7)]
        q.line(pts, fill=c, width=8, joint='curve')
    for (cx, cy, s) in ((0.2, 0.34, 0.09), (0.8, 0.30, 0.11), (0.78, 0.66, 0.07), (0.24, 0.68, 0.10)):
        x, y, a = n * cx, n * cy, n * s
        o = a * 0.35
        q.rectangle([x - a / 2, y - a / 2, x + a / 2, y + a / 2], outline=(160, 255, 246), width=5)
        q.rectangle([x - a / 2 + o, y - a / 2 - o, x + a / 2 + o, y + a / 2 - o], outline=(160, 255, 246), width=4)
        for ex in (-1, 1):
            for ey in (-1, 1):
                q.line([(x + ex * a / 2, y + ey * a / 2), (x + ex * a / 2 + o, y + ey * a / 2 - o)], fill=(160, 255, 246), width=4)
    b = g.filter(ImageFilter.GaussianBlur(10))
    from PIL import ImageChops
    im = ImageChops.add(im, b)
    im = ImageChops.lighter(im, g)
    return im.resize((N, N), Image.LANCZOS)


def arena():
    im = crop('acs_brawl_a.jpg', 0.54, 0.66, 0.52, 1.35, 1.25, 1.5)
    t = Image.new('RGB', (N, N), (120, 70, 220))
    return Image.blend(im, t, 0.16)


PIC = dict(
    arena=arena,
    ny=lambda: crop('ny_acs_6chrysler.jpg', 0.5, 0.5, 0.8, 1.25, 1.04, 1.0),
    shibuya=lambda: crop('acs_city_a.jpg', 0.5, 0.56, 0.86, 1.25, 1.05, 1.05),
    tokyo=lambda: crop('tt_acs_1zojoji.jpg', 0.5, 0.5, 0.86, 1.15, 1.02, 1.15),
    sf=lambda: crop('acs_sfgate_v1.jpg', 0.42, 0.40, 0.8, 1.15, 1.02, 1.03),
    sim=sim,
)


def main():
    A = Image.new('RGB', (N * 3, N * 2))
    for i, d in enumerate(L.GATES):
        A.paste(PIC[d['key']](), ((i % 3) * N, (i // 3) * N))
    b = io.BytesIO()
    A.save(b, 'WEBP', quality=86, method=6)
    # 正式图要交给导入器压缩，对照组同步保留相同字节，避免重烘后两组画面来自不同底图。
    path = os.path.join(ROOT, 'assets', 'academy', 'portal.webp')
    for target in (path, path + '.bin'):
        with open(target, 'wb') as out:
            out.write(b.getvalue())
    A.resize((960, 640), Image.LANCZOS).save(os.path.join(PV, 'ac_portal_pics.jpg'), quality=88)
    print('portal', A.size, len(b.getvalue()) // 1024, 'KB')


main()
