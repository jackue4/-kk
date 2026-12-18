"""CL-01 · 街头广告：24 张横（512×256）+ 16 张竖（128×512），角色用迷你资源图鉴里的原创角色渲染图，品牌和文案全是虚构的。
   用法（游戏源码 目录）：PYTHONUTF8=1 python _tasks/city_life/ads.py；再到 xiuxian-RPG/ 跑 python -I 游戏源码/_tasks/perf/pf55m_bake_atlas.py，最后 godot --import"""
import random, sys
from lib import *
OUT = ROOT + "/assets/city/shibuya/ads/"; W, H, S = 512, 256, 2
# (英文大字, 日文小字, 角色, 版式, 底色 1, 底色 2, 字色, 点缀色)
WIDE = [("NEON IDOL", "新曲「ハートビート」配信中", "电玩少女铃音", 0, (255, 86, 160), (124, 70, 255), (255, 255, 255), (255, 232, 70)), ("STAR SODA", "シュワっと、夏。新発売", "清夏", 1, (70, 200, 255), (190, 244, 255), (18, 84, 190), (255, 224, 60)),
        ("MAGI CAFE", "期間限定コラボカフェ", "琉璃酱", 2, (255, 214, 226), (255, 170, 196), (190, 40, 96), (255, 255, 255)), ("SKY RUNNER", "事前登録 受付中", "星速", 3, (34, 60, 160), (70, 190, 255), (255, 255, 255), (255, 210, 50)),
        ("PIXEL BEAT", "ライブツアー 全国開催", "诺娃", 0, (34, 26, 84), (214, 52, 160), (110, 255, 236), (255, 80, 170)), ("HANA MODE", "春の新作コレクション", "璎落", 2, (255, 240, 236), (255, 200, 206), (226, 70, 110), (120, 190, 130)),
        ("MOON BURGER", "ダブルチーズ 新登場", "汉堡", 1, (255, 196, 40), (255, 120, 40), (150, 30, 20), (255, 255, 255)), ("KIRA KIRA", "アニメ第2期 放送決定", "凯莉", 3, (120, 70, 220), (255, 130, 200), (255, 255, 255), (255, 238, 90)),
        ("TOKIO WAVE", "ワイヤレスイヤホン", "多尔", 0, (255, 130, 50), (255, 60, 110), (255, 255, 255), (40, 20, 70)), ("CLOUD 9", "モバイル新プラン", "蓝慕慕", 1, (120, 206, 255), (236, 250, 255), (30, 100, 210), (255, 130, 170)),
        ("SAKURA TEA", "さくらラテ 発売中", "甜恬", 2, (255, 226, 232), (255, 178, 200), (200, 50, 100), (110, 170, 90)), ("GALAXY GIRLS", "劇場版 大ヒット公開中", "灵枢", 3, (40, 30, 110), (150, 110, 255), (255, 255, 255), (120, 240, 255)),
        ("RAINBOW FIT", "入会キャンペーン", "足球宝贝套", 1, (255, 90, 110), (255, 190, 90), (255, 255, 255), (60, 40, 90)), ("MIKAN SHOP", "セール 最大50%OFF", "桔宝", 0, (255, 160, 30), (255, 214, 70), (255, 255, 255), (220, 50, 40)),
        ("NOVA PHONE", "新色、とうじょう。", "露米尔", 2, (226, 238, 255), (168, 196, 255), (50, 70, 190), (255, 140, 190)), ("BLUE DRAGON", "RPG 好評配信中", "龙小宝", 3, (20, 70, 150), (60, 200, 220), (255, 255, 255), (255, 200, 60)),
        ("POP CANDY", "ポップキャンディ", "绘彩芽", 1, (255, 140, 200), (255, 222, 120), (255, 255, 255), (90, 60, 200)), ("UMI TRAVEL", "海まで、電車で30分。", "海滨假日套", 2, (110, 214, 240), (232, 250, 250), (10, 100, 170), (255, 180, 60)),
        ("ECHO MUSIC", "3ヶ月無料", "施巧灵", 0, (30, 190, 150), (170, 250, 150), (255, 255, 255), (20, 60, 70)), ("KOI RAMEN", "濃厚とんこつ", "荧菇炖汤", 1, (214, 40, 40), (255, 130, 50), (255, 244, 214), (40, 20, 20)),
        ("ZETA RACING", "新作レースゲーム", "机能风套", 3, (30, 30, 46), (230, 50, 60), (255, 255, 255), (255, 220, 40)), ("LUNA BEAUTY", "うるおいリップ", "莓果甜心", 2, (255, 222, 236), (246, 160, 200), (180, 30, 100), (255, 255, 255)),
        ("HOSHI BANK", "スマホで口座開設", "米豆", 1, (60, 120, 240), (150, 200, 255), (255, 255, 255), (255, 220, 70)), ("ROBO PARK", "VRアトラクション", "超电子智脑", 3, (20, 120, 160), (110, 240, 220), (255, 255, 255), (255, 120, 80))]
TALL = [("カラオケ", "电玩少女铃音", (120, 50, 210), (255, 90, 180)), ("ラーメン", "荧菇炖汤", (206, 36, 36), (255, 110, 40)), ("居酒屋", "招财猫", (60, 24, 20), (180, 50, 34)), ("カフェ", "甜圈兔仙 月魄", (240, 222, 190), (206, 160, 110)), ("書店", "梅嘉", (30, 120, 90), (110, 200, 130)), ("古着", "机能风套", (250, 190, 50), (250, 120, 60)), ("ゲーム", "乔治", (24, 40, 110), (50, 150, 240)), ("ドラッグ", "小猫", (255, 255, 255), (170, 230, 190)),
        ("焼肉", "星斑炸猪排", (40, 20, 24), (200, 40, 30)), ("寿司", "章鱼厨", (20, 60, 120), (70, 160, 210)), ("ホテル", "瞌睡熊宝", (46, 40, 90), (130, 110, 200)), ("美容室", "璎落", (255, 214, 226), (240, 140, 180)), ("眼鏡", "助教彼得", (240, 240, 244), (160, 200, 230)), ("靴", "邦妮", (255, 120, 90), (255, 200, 110)), ("花屋", "爱尔琳", (220, 246, 214), (130, 206, 140)), ("BAR", "黑炭猫", (30, 22, 60), (110, 50, 150))]


def who(n):
    for c in ("01", "05", "02", "07", "03"):
        if any(x[1] == n and x[3] == c for x in items()): return pic(n, c)
    raise SystemExit("没有 " + n)


def wide(i):
    t1, t2, nm, kind, c1, c2, tc, ac = WIDE[i]; r = random.Random(i + 7); w, h = W * S, H * S; im = grad(w, h, c1, c2, [20, 90, 60, 135][kind]); d = ImageDraw.Draw(im, "RGBA"); ch = who(nm); tool = ch.width > ch.height * .82; left = i % 2 == 0; cx = w * (.76 if left else .24); dark = sum(tc) > 600
    if kind == 0: im.alpha_composite(burst(w, h, cx, h * .55, 22, (255, 255, 255, 46), r, .02, .9)); im.alpha_composite(dots(w, h, 26, 0, 11, ac + (150,), 60 if left else 120))
    elif kind == 1:
        for q in range(9): x, y, a = r.uniform(0, w), r.uniform(0, h), r.uniform(20, 90); d.ellipse((x - a, y - a, x + a, y + a), fill=(255, 255, 255, r.randint(40, 90)))
        d.ellipse((cx - h * .52, h * .06, cx + h * .52, h * 1.10), fill=ac + (235,)); d.ellipse((cx - h * .47, h * .11, cx + h * .47, h * 1.05), outline=(255, 255, 255, 230), width=5)
    elif kind == 2:
        x0, x1 = (w * .55, w) if left else (0, w * .45); d.rectangle((x0, 0, x1, h), fill=c2 + (255,)); im.alpha_composite(dots(w, h, 22, 5, 5, (255, 255, 255, 60)))
        for q in range(12): star(d, r.uniform(x0, x1), r.uniform(0, h), r.uniform(10, 26), ac + (200,), 4 if i % 4 else 5, .35, r.random())
    else:
        for q in range(7): y = r.uniform(-.2, 1.1) * h; a = r.uniform(8, 60); d.polygon([(0, y), (w, y - w * .35), (w, y - w * .35 + a), (0, y + a)], fill=(255, 255, 255, r.randint(26, 70)) if q % 3 else ac + (220,))
        d.polygon([(0, h * .98), (w, h * .80), (w, h), (0, h)], fill=(20, 18, 44, 200))
    b = scaled(ch, h=h * (.98 if tool else 1.5)); b = scaled(b, w=h * 1.2) if b.width > h * 1.5 else b; b = sticker(b, 7); paste(im, b, cx - b.width / 2, h * .5 - b.height / 2 if tool else h * .04)
    x0 = 34 if left else w * .47; mw = w * .50; a = t1.split(" "); two = len(a) > 1 and len(t1) > 8; f = min((fit(FI, q, mw * .94, 190 if two else 220) for q in (a if two else [t1])), key=lambda q: q.size); y = h * (.11 if two else .22)
    out = (30, 20, 60) if dark else (255, 255, 255)
    for q in (a if two else [t1]): l = label(q, f, tc, 8, out, (8, ac), .12); paste(im, l, x0, y); y += f.size * .98
    y += 16; f2 = fit(FB, t2, mw * .88, 46); tw = f2.getlength(t2); d = ImageDraw.Draw(im, "RGBA"); d.rounded_rectangle((x0 + 6, y, x0 + tw + 46, y + f2.size * 1.55), f2.size * .78, fill=out + (240,) if not dark else (255, 255, 255, 240)); d.text((x0 + 26, y + f2.size * .72), t2, font=f2, fill=tc if not dark else c1, anchor="lm")
    d.rectangle((0, 0, w - 1, h - 1), outline=(255, 255, 255, 235), width=8); im.convert("RGB").resize((W, H), Image.LANCZOS).save(OUT + "wide_%02d.png" % i, optimize=True)


def tall(i):
    t, nm, c1, c2 = TALL[i]; w, h = 128 * S, 512 * S; im = grad(w, h, c1, c2, 90); dk = sum(c1) < 480; im.alpha_composite(dots(w, h, 22, 0, 8, (255, 255, 255, 70), 90)); d = ImageDraw.Draw(im, "RGBA"); ink = (255, 255, 255) if dk else (60, 34, 40); out = (30, 16, 30) if dk else (255, 255, 255)
    y0, y1 = 30, h - 250; n = len(t); sz = min(190, (y1 - y0) / n * .98); f = font(FB, sz); st = (y1 - y0) / n
    for k, ch in enumerate(t):
        if ch == "ー": q = Image.new("RGBA", (w, int(st))); ImageDraw.Draw(q).text((w / 2, st / 2), ch, font=f, fill=ink, stroke_width=9, stroke_fill=out, anchor="mm"); g = Image.new("RGBA", (w, w)); g.alpha_composite(q, (0, int((w - st) / 2))) if st <= w else g.alpha_composite(q.crop((0, int((st - w) / 2), w, int((st + w) / 2)))); g = g.rotate(90); im.alpha_composite(g.crop((0, 0, w, w)), (0, max(0, int(y0 + st * (k + .5) - w / 2))))
        else: d.text((w / 2, y0 + st * (k + .5)), ch, font=f, fill=ink, stroke_width=9, stroke_fill=out, anchor="mm")
    d.ellipse((14, h - 250, w - 14, h - 22), fill=(255, 255, 255, 236)); b = who(nm); tool = b.width > b.height * .82; b = scaled(b, w=196) if tool else scaled(b, h=300); m = Image.new("RGBA", (w, h)); m.paste(b, (int(w / 2 - b.width / 2), int(h - 136 - b.height / 2) if tool else h - 244), b); k = Image.new("L", (w, h), 0); dd = ImageDraw.Draw(k); dd.ellipse((14, h - 250, w - 14, h - 22), fill=255); dd.rectangle((0, h - 270, w, h - 136), fill=255); m.putalpha(Image.composite(m.getchannel("A"), Image.new("L", (w, h), 0), k)); im.alpha_composite(m)
    d = ImageDraw.Draw(im, "RGBA"); d.rectangle((6, 6, w - 7, h - 7), outline=(255, 255, 255, 240), width=8); im.convert("RGB").resize((128, 512), Image.LANCZOS).save(OUT + "tall_%02d.png" % i, optimize=True)


for i in range(24): wide(i)
for i in range(16): tall(i)
s = Image.new("RGB", (4 * 512, 6 * 256 + 512))
for i in range(24): s.paste(Image.open(OUT + "wide_%02d.png" % i), (i % 4 * 512, i // 4 * 256))
for i in range(16): s.paste(Image.open(OUT + "tall_%02d.png" % i), (i * 128, 1536))
s.resize((1600, 1600)).save(ROOT + "/_shots/preview/_cl_ads.jpg", quality=85)
