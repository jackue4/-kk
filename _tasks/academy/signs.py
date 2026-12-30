# -*- coding: utf-8 -*-
"""大厅里所有固定招牌的图集：python _tasks/academy/signs.py → assets/academy/signs.webp + signs.json（名字 → [x, y, w, h] 像素）
门牌、楼顶霓虹、竖招牌、校徽、竖幅、飞艇字幕、擂台大屏。字用完整的得意黑（不受网页字体子集限制）。
scripts/academy/ac_deco.gd 读；改字后重跑脚本，再由主控导入贴图。"""
import io
import json
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import layout as L

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
FONT = os.path.join(ROOT, '_tasks', 'ui_fonts', 'donor_smileysans', 'SmileySans-Oblique.ttf')
OUT = os.path.join(ROOT, 'assets', 'academy')
SS = 2

INK = (20, 27, 64, 255)
NAVY = (35, 52, 120, 255)
WHITE = (255, 255, 255, 255)


def hx(s, a=255):
    s = s.lstrip('#')
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def mixc(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


def font(px):
    return ImageFont.truetype(FONT, int(px * SS))


class Pic:
    def __init__(s, w, h, bg=(0, 0, 0, 0)):
        s.w, s.h = w, h
        s.im = Image.new('RGBA', (w * SS, h * SS), bg)
        s.d = ImageDraw.Draw(s.im)

    def poly(s, pts, c):
        s.d.polygon([(x * SS, y * SS) for x, y in pts], fill=c)

    def line(s, pts, c, w):
        s.d.line([(x * SS, y * SS) for x, y in pts], fill=c, width=int(w * SS), joint='curve')

    def rect(s, x0, y0, x1, y1, c):
        s.d.rectangle([x0 * SS, y0 * SS, x1 * SS - 1, y1 * SS - 1], fill=c)

    def circ(s, x, y, r, c=None, o=None, w=0):
        s.d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=c, outline=o, width=int(w * SS))

    def text(s, x, y, t, px, c, anchor='lm', stroke=0, sc=None, track=0):
        f = font(px)
        if track == 0:
            s.d.text((x * SS, y * SS), t, font=f, fill=c, anchor=anchor, stroke_width=int(stroke * SS), stroke_fill=sc)
            return s.d.textlength(t, font=f) / SS
        # 拉开字距：只支持左 / 中
        ws = [s.d.textlength(ch, font=f) / SS for ch in t]
        tot = sum(ws) + track * (len(t) - 1)
        x0 = x - (tot / 2 if anchor[0] == 'm' else (tot if anchor[0] == 'r' else 0))
        for ch, cw in zip(t, ws):
            s.d.text((x0 * SS, y * SS), ch, font=f, fill=c, anchor='l' + anchor[1], stroke_width=int(stroke * SS), stroke_fill=sc)
            x0 += cw + track
        return tot

    def width(s, t, px):
        return s.d.textlength(t, font=font(px)) / SS

    def glow(s, r, k=1.0):
        """把现在画好的东西糊一层同色的光垫在底下"""
        b = s.im.filter(ImageFilter.GaussianBlur(r * SS))
        if k != 1.0:
            a = b.split()[3].point(lambda v: min(255, int(v * k)))
            b.putalpha(a)
        b.alpha_composite(s.im)
        s.im = b
        s.d = ImageDraw.Draw(s.im)

    def done(s):
        return s.im.resize((s.w, s.h), Image.LANCZOS)


def emblem(p, cx, cy, r, c1, c2, c3):
    """校徽：六边形盾 + 四芒星 + 两道环"""
    hexa = [(cx + r * math.sin(math.pi / 3 * k), cy - r * math.cos(math.pi / 3 * k)) for k in range(6)]
    p.poly(hexa, c1)
    h2 = [(cx + r * 0.86 * math.sin(math.pi / 3 * k), cy - r * 0.86 * math.cos(math.pi / 3 * k)) for k in range(6)]
    p.poly(h2, c2)
    p.circ(cx, cy, r * 0.62, None, c1, r * 0.07)
    star = []
    for k in range(8):
        rr = r * (0.78 if k % 2 == 0 else 0.17)
        a = math.pi / 4 * k
        star.append((cx + rr * math.sin(a), cy - rr * math.cos(a)))
    p.poly(star, c1)
    s2 = []
    for k in range(8):
        rr = r * (0.46 if k % 2 == 0 else 0.12)
        a = math.pi / 4 * k + math.pi / 4
        s2.append((cx + rr * math.sin(a), cy - rr * math.cos(a)))
    p.poly(s2, c3)
    p.circ(cx, cy, r * 0.13, c2)


def icon(p, key, cx, cy, r, c):
    W = WHITE
    if key == 'shibuya':          # 斑马线：斜着的一排 + 一条路
        ca, sa = math.cos(-0.5), math.sin(-0.5)
        for k in range(-2, 3):
            x = k * r * 0.40
            q = [(x - r * 0.12, -r * 0.55), (x + r * 0.12, -r * 0.55), (x + r * 0.12, r * 0.55), (x - r * 0.12, r * 0.55)]
            p.poly([(cx + u * ca - v * sa, cy + u * sa + v * ca) for u, v in q], W)
    elif key == 'tokyo':
        p.line([(cx - r * 0.62, cy + r * 0.8), (cx - r * 0.16, cy - r * 0.1), (cx, cy - r * 0.95), (cx + r * 0.16, cy - r * 0.1), (cx + r * 0.62, cy + r * 0.8)], W, r * 0.15)
        p.rect(cx - r * 0.40, cy + r * 0.12, cx + r * 0.40, cy + r * 0.30, W)
        p.rect(cx - r * 0.22, cy - r * 0.34, cx + r * 0.22, cy - r * 0.2, W)
    elif key == 'ny':
        for x, w, h in ((-0.62, 0.34, 0.8), (-0.2, 0.40, 1.35), (0.28, 0.34, 1.0), (0.66, 0.26, 0.62)):
            p.rect(cx + (x - w / 2) * r, cy + r * 0.8 - h * r, cx + (x + w / 2) * r, cy + r * 0.8, W)
        p.rect(cx - 0.24 * r, cy - 0.95 * r, cx - 0.16 * r, cy - 0.5 * r, W)
    elif key == 'sf':
        for s in (-1, 1):
            p.rect(cx + s * 0.42 * r - 0.09 * r, cy - 0.85 * r, cx + s * 0.42 * r + 0.09 * r, cy + 0.7 * r, W)
        p.rect(cx - r, cy + 0.36 * r, cx + r, cy + 0.52 * r, W)
        pts = [(cx + t * 0.42 * r, cy - 0.8 * r + 0.95 * r * (1 - t * t)) for t in [k / 8 for k in range(-8, 9)]]
        p.line(pts, W, r * 0.1)
        p.line([(cx - r, cy + 0.3 * r), (cx - 0.42 * r, cy - 0.8 * r)], W, r * 0.1)
        p.line([(cx + r, cy + 0.3 * r), (cx + 0.42 * r, cy - 0.8 * r)], W, r * 0.1)
    elif key == 'arena':
        for s in (-1, 1):
            p.line([(cx - s * 0.7 * r, cy + 0.7 * r), (cx + s * 0.72 * r, cy - 0.82 * r)], W, r * 0.17)
            p.line([(cx - s * 0.62 * r, cy + 0.18 * r), (cx - s * 0.16 * r, cy + 0.64 * r)], W, r * 0.15)
    elif key == 'sim':
        for k, rr in ((0, 0.9), (1, 0.45)):
            h = [(cx + rr * r * math.sin(math.pi / 3 * i), cy - rr * r * math.cos(math.pi / 3 * i)) for i in range(7)]
            p.line(h, W, r * 0.13)
        p.circ(cx, cy, r * 0.14, W)


PICS = {}


def gate_plate(d):
    """门牌 1024×288：斜切的深蓝板 + 主色边 + 图标 + 大字 + 英文 + 小标签"""
    W, H = 1024, 288
    p = Pic(W, H)
    c, c2 = hx(d['col']), hx(d['col2'])
    out = [(70, 14), (W - 24, 14), (W - 24, 150), (W - 70, H - 14), (24, H - 14), (24, 138)]
    p.poly(out, c)
    inn = [(78, 28), (W - 38, 28), (W - 38, 144), (W - 78, H - 28), (38, H - 28), (38, 144)]
    p.poly(inn, INK)
    # 底上的斜条
    for k in range(5):
        x = W - 330 + k * 56
        p.poly([(x, 28), (x + 24, 28), (x - 96, H - 28), (x - 120, H - 28)], mixc(INK, c, 0.16 + 0.04 * k))
    p.poly(inn[:1] + [(W - 38, 28), (W - 38, 40), (74, 40)], mixc(INK, c, 0.5))
    # 图标：六边形
    cx, cy, r = 150, 148, 92
    p.poly([(cx + r * math.sin(math.pi / 3 * k), cy - r * math.cos(math.pi / 3 * k)) for k in range(6)], c)
    p.poly([(cx + (r - 9) * math.sin(math.pi / 3 * k), cy - (r - 9) * math.cos(math.pi / 3 * k)) for k in range(6)], mixc(c, INK, 0.25))
    icon(p, d['key'], cx, cy, 52, c)
    px = 124 if len(d['name']) <= 4 else 104
    x = 268
    p.text(x + 5, 112 + 6, d['name'], px, mixc(c, INK, 0.2), 'lm')
    p.text(x, 112, d['name'], px, WHITE, 'lm')
    p.text(x + 2, 198, d['en'], 42, c, 'lm', track=5)
    tw = p.width(d['tag'], 32) + 44
    tx = W - 108 - tw
    p.poly([(tx + 14, 206), (tx + tw + 14, 206), (tx + tw, 252), (tx, 252)], c2)
    p.text(tx + tw / 2 + 7, 229, d['tag'], 32, INK, 'mm')
    p.poly([(W - 24, 14), (W - 24, 60), (W - 70, 14)], c2)
    p.poly([(24, H - 14), (24, H - 60), (70, H - 14)], c2)
    PICS['gate_' + d['id']] = p.done()


def logo():
    """主楼顶的霓虹：超能学院 / ESPER ACADEMY（透明底，发光）"""
    W, H = 1536, 360
    p = Pic(W, H)
    p.text(W / 2 + 6, 150 + 8, '超能学院', 250, hx('#ff4fa3'), 'mm', stroke=10, sc=hx('#ff4fa3'), track=56)
    p.text(W / 2, 150, '超能学院', 250, hx('#1b3fc0'), 'mm', stroke=12, sc=hx('#1b3fc0'), track=56)
    p.text(W / 2, 150, '超能学院', 250, WHITE, 'mm', track=56)
    p.poly([(220, 284), (W - 200, 284), (W - 220, 350), (200, 350)], hx('#1b3fc0'))
    p.text(W / 2, 317, 'ESPER  ACADEMY', 56, hx('#7ff4ff'), 'mm', track=16)
    for s in (-1, 1):
        x = W / 2 + s * 630
        p.poly([(x - 40, 284), (x + 60, 284), (x + 40, 350), (x - 60, 350)], hx('#ff4fa3') if s < 0 else hx('#36e4ff'))
    p.glow(10, 0.8)
    PICS['logo'] = p.done()


def crest():
    p = Pic(384, 384)
    emblem(p, 192, 192, 186, hx('#f5c24c'), hx('#22408f'), hx('#7ff4ff'))
    PICS['crest'] = p.done()


def banner(name, c1, c2, txt):
    """竖幅 256×1024"""
    W, H = 256, 1024
    p = Pic(W, H, c1)
    for k in range(6):
        y = H - 60 - k * 90
        p.poly([(0, y), (W / 2, y + 70), (W, y), (W, y + 34), (W / 2, y + 104), (0, y + 34)], mixc(c1, c2, 0.10 + 0.10 * (5 - k)))
    p.rect(0, 0, W, 14, c2)
    p.rect(0, 0, 10, H, c2)
    p.rect(W - 10, 0, W, H, c2)
    emblem(p, W / 2, 140, 96, WHITE, c1, c2)
    y = 350
    for ch in txt:
        p.text(W / 2 + 4, y + 5, ch, 148, mixc(c1, INK, 0.45), 'mm')
        p.text(W / 2, y, ch, 148, WHITE, 'mm')
        y += 150
    PICS[name] = p.done()


def blade(name, txt, en, c1, c2):
    """竖招牌 288×1024（深底霓虹）"""
    W, H = 288, 1024
    p = Pic(W, H, INK)
    p.rect(0, 0, W, 128, c1)
    p.text(W / 2, 66, en, 60, INK, 'mm')
    y = 240
    st = (H - 240 - 140) / max(1, len(txt) - 1) if len(txt) > 1 else 0
    for ch in txt:
        p.text(W / 2, y, ch, 190, c1, 'mm', stroke=7, sc=c1)
        p.text(W / 2, y, ch, 190, WHITE, 'mm')
        y += st
    p.rect(0, H - 22, W, H, c2)
    PICS[name] = p.done()


def roof(name, txt, en, c1, c2):
    """楼顶霓虹 1120×320（透明底）"""
    W, H = 1030, 320
    p = Pic(W, H)
    px = 190
    p.text(W / 2 + 6, 120 + 7, txt, px, c2, 'mm', stroke=8, sc=c2, track=22)
    p.text(W / 2, 120, txt, px, c1, 'mm', stroke=9, sc=c1, track=22)
    p.text(W / 2, 120, txt, px, WHITE, 'mm', track=22)
    p.poly([(210, 236), (W - 190, 236), (W - 210, 300), (190, 300)], c1)
    p.text(W / 2, 268, en, 52, WHITE, 'mm', track=12)
    p.glow(7, 0.8)
    PICS[name] = p.done()


def door(name, txt, en, c1):
    """门楣 640×160"""
    W, H = 640, 160
    p = Pic(W, H, NAVY)
    p.rect(0, 0, W, 12, c1)
    p.rect(0, H - 12, W, H, c1)
    tw = p.text(W / 2, 66, txt, 84, WHITE, 'mm', track=8)
    p.text(W / 2, 125, en, 30, c1, 'mm', track=8)
    for s in (-1, 1):
        p.poly([(W / 2 + s * (tw / 2 + 30), 66), (W / 2 + s * (tw / 2 + 62), 46), (W / 2 + s * (tw / 2 + 62), 86)], c1)
    PICS[name] = p.done()


def screen_arena(name, txt, en, c1, c2):
    """擂台大屏 1180×400"""
    W, H = 1030, 350
    p = Pic(W, H, hx('#10163a'))
    p.poly([(0, 0), (W * 0.56, 0), (W * 0.40, H), (0, H)], mixc(hx('#10163a'), c1, 0.55))
    p.poly([(W * 0.60, 0), (W, 0), (W, H), (W * 0.44, H)], mixc(hx('#10163a'), c2, 0.35))
    for k in range(7):
        x = -60 + k * 70
        p.poly([(x, 0), (x + 22, 0), (x - 90, H), (x - 112, H)], mixc(hx('#10163a'), c1, 0.7))
        x = W * 0.62 + 40 + k * 70
        p.poly([(x, 0), (x + 22, 0), (x - 90, H), (x - 112, H)], mixc(hx('#10163a'), c2, 0.5))
    p.poly([(W * 0.56, 0), (W * 0.60, 0), (W * 0.44, H), (W * 0.40, H)], WHITE)
    p.text(W / 2 + 6, H / 2 - 30 + 8, txt, 160, INK, 'mm', stroke=12, sc=INK)
    p.text(W / 2, H / 2 - 30, txt, 160, WHITE, 'mm', stroke=3, sc=c1)
    p.poly([(W / 2 - 250, 264), (W / 2 + 270, 264), (W / 2 + 250, 324), (W / 2 - 270, 324)], INK)
    p.text(W / 2, 294, en, 46, c2, 'mm', track=10)
    PICS[name] = p.done()


def blimp():
    W, H = 640, 256
    p = Pic(W, H, hx('#0d1338'))
    p.rect(0, 0, W, 10, hx('#36e4ff'))
    p.rect(0, H - 10, W, H, hx('#ff4fa3'))
    p.text(W / 2, 100, '超能学院', 120, WHITE, 'mm', track=10)
    p.text(W / 2, 200, 'WELCOME ESPERS', 48, hx('#7ff4ff'), 'mm', track=6)
    PICS['blimp'] = p.done()


def plate(name, txt, en, c1):
    """校门匾 1024×224"""
    W, H = 1024, 224
    p = Pic(W, H)
    p.poly([(60, 6), (W - 60, 6), (W - 8, H / 2), (W - 60, H - 6), (60, H - 6), (8, H / 2)], hx('#f5c24c'))
    p.poly([(66, 18), (W - 66, 18), (W - 24, H / 2), (W - 66, H - 18), (66, H - 18), (24, H / 2)], NAVY)
    p.text(W / 2, 88, txt, 118, WHITE, 'mm', track=26)
    p.text(W / 2, 174, en, 40, c1, 'mm', track=12)
    PICS[name] = p.done()


def label(name, txt, c1):
    """悬空的小牌 512×160（透明底的斜切条）"""
    W, H = 512, 160
    p = Pic(W, H)
    p.poly([(50, 16), (W - 16, 16), (W - 50, 120), (16, 120)], INK)
    p.poly([(50, 16), (W - 16, 16), (W - 20, 30), (45, 30)], c1)
    p.poly([(W / 2 - 22, 120), (W / 2 + 22, 120), (W / 2, 148)], INK)
    p.text(W / 2, 74, txt, 74, WHITE, 'mm', track=6)
    PICS[name] = p.done()


def main():
    for d in L.GATES:
        gate_plate(d)
    logo()
    crest()
    banner('banner_blue', hx('#2f6bff'), hx('#7ff4ff'), '超能觉醒')
    banner('banner_pink', hx('#ff4fa3'), hx('#ffe27a'), '欢迎入学')
    banner('banner_navy', hx('#22408f'), hx('#f5c24c'), '超能学院')
    blade('blade_w', '超能商店', 'SHOP', hx('#ff5aa8'), hx('#ffd84a'))
    blade('blade_e', '荣耀榜', 'RANK', hx('#4f9bff'), hx('#36e4ff'))
    roof('roof_w', '超能商店', 'ESPER MART', hx('#ff3f98'), hx('#ffd84a'))
    roof('roof_e', '荣耀榜', 'HALL OF FAME', hx('#2f6bff'), hx('#36e4ff'))
    door('door_w', '超能商店', 'ESPER MART', hx('#ff5aa8'))
    door('door_e', '储物站', 'LOCKER STATION', hx('#36e4ff'))
    screen_arena('arena_w', '一决高下', 'DUEL ARENA', hx('#2f6bff'), hx('#36e4ff'))
    screen_arena('arena_e', '超能对决', 'DUEL ARENA', hx('#8b5cff'), hx('#ff6bb8'))
    blimp()
    plate('gate_plate', '超能学院', 'ESPER ACADEMY', hx('#7ff4ff'))
    label('lb_notice', '公告', hx('#ff5aa8'))
    label('lb_rank', '排行榜', hx('#36e4ff'))
    label('lb_shop', '商店', hx('#ffd84a'))
    label('lb_store', '仓库', hx('#4f9bff'))
    # 装箱：按高排的货架
    W = 2080
    names = sorted(PICS, key=lambda n: (-PICS[n].size[1], -PICS[n].size[0]))
    pos = {}
    pad = 8
    shelves = []          # [y, 高, 用掉的宽]
    y = 0
    for n in names:
        w, h = PICS[n].size
        hit = None
        for sf in shelves:
            if sf[2] + w <= W and h <= sf[1]:
                hit = sf
                break
        if hit is None:
            hit = [y, h, 0]
            shelves.append(hit)
            y += h + pad
        pos[n] = [hit[2], hit[0], w, h]
        hit[2] += w + pad
    H = (y + 63) // 64 * 64
    A = Image.new('RGBA', (W, H), (20, 27, 64, 0))
    for n in names:
        A.paste(PICS[n], (pos[n][0], pos[n][1]))
    b = io.BytesIO()
    A.save(b, 'WEBP', quality=92, method=6)
    os.makedirs(OUT, exist_ok=True)
    # 正式图要交给导入器压缩，对照组同步保留相同字节，避免重烘后两组画面来自不同底图。
    path = os.path.join(OUT, 'signs.webp')
    for target in (path, path + '.bin'):
        with open(target, 'wb') as out:
            out.write(b.getvalue())
    json.dump(dict(w=W, h=H, r=pos), open(os.path.join(OUT, 'signs.json'), 'w', encoding='utf-8', newline='\n'), separators=(',', ':'))
    prev = Image.new('RGB', (W, H), (110, 150, 210))
    prev.paste(A, (0, 0), A)
    prev.resize((W // 2, H // 2), Image.LANCZOS).save(os.path.join(ROOT, '_shots', 'preview', 'ac_signs.jpg'), quality=85)
    print('signs', W, H, len(b.getvalue()) // 1024, 'KB')


main()
