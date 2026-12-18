"""CL-01 · 一楼店面的招牌图集 assets/city/shibuya/shop_signs.png（2048²，4 列 × 32 行，每块 512×64）：
   第 k 块是第 k % 12 种店的招牌，和 cl_front 的 12 种店面对得上（front.py 的顺序）。店名全是虚构的。用法：PYTHONUTF8=1 python _tasks/city_life/shop_signs.py"""
import random
from lib import *
K = [("コンビニ ほしマート|HOSHI MART|まいにちマート|スマイル 24|あおぞらストア", "饺子", [(25, 163, 91), (255, 122, 47), (47, 111, 214)]), ("喫茶 つばめ|CAFE MOMO|珈琲 こだま|木漏れ日カフェ|LATTE LAB", "草莓蛋糕", [(107, 69, 48), (47, 93, 87), (250, 238, 214)]),
     ("らーめん 大黒|麺屋 ほむら|とんこつ 一番星|中華そば まるや|つけ麺 風", "荧菇炖汤", [(200, 50, 44), (30, 26, 30), (255, 206, 60)]), ("ベーカリー こむぎ|パン工房 はな|BOULANGERIE|焼きたて さくら|メロンパン堂", "牛角包", [(239, 127, 92), (255, 244, 224), (196, 130, 70)]),
     ("花屋 はなことば|FLOWER YUKI|みどり園芸|ブーケ ふじ|お花の アトリエ", "油菜花", [(63, 122, 90), (255, 226, 234), (240, 250, 236)]), ("GAME CENTER|ゲーセン PICO|アミューズ 星|UFO CATCH|PLAY ZONE", "小黑猫", [(90, 54, 184), (255, 79, 160), (28, 18, 70)]),
     ("青空書房|まんが王国|BOOKS いろは|本の森|古書 ゆき", "书柜", [(47, 93, 87), (60, 98, 176), (250, 240, 222)]), ("HANA MODE|古着 レトロ|SELECT SHOP|洋服の なぎ|VINTAGE 88", "米豆", [(255, 255, 255), (240, 110, 140), (34, 36, 46)]),
     ("CLUB YUME|居酒屋 月|BAR LUNA|LIVE HOUSE|スナック 星", "黑炭猫", [(34, 26, 60), (120, 60, 190), (200, 50, 90)]), ("おもちゃ箱|TOY BOX|ぬいぐるみ屋|キャラストア|こどもの国", "熊不醒", [(255, 143, 176), (255, 210, 87), (108, 200, 244)]),
     ("ドラッグ ほしぞら|くすりの あおば|薬局 ひかり|コスメ YUKI|ドラッグ まる", "小雏鹦", [(255, 233, 74), (47, 143, 216), (255, 255, 255)]), ("やおや みどり|フルーツ 太陽|青果 大黒|くだもの屋|朝どれ市場", "丰硕西瓜", [(63, 163, 92), (255, 250, 236), (255, 160, 50)])]
SUB = ["OPEN 10:00", "2F", "24H", "SALE", "NEW", "EST.1987", "TAKE OUT", "営業中"]


def one(k):
    r = random.Random(k * 7 + 3); t, icon, cs = K[k % 12]; v = k // 12; W, H, S = 512, 64, 2; names = t.split("|"); nm = names[v % len(names)]; bg = cs[(v + v // 3) % len(cs)]; lum = sum(a * b for a, b in zip(bg, (.3, .59, .11))); fg = (255, 255, 255) if lum < 160 else max([c for c in cs if c != bg] + [(60, 44, 60)], key=lambda c: 255 * 3 - sum(c)); ac = cs[(v + v // 3 + 1) % len(cs)]
    if sum(fg) > 520 and lum >= 160: fg = (70, 44, 60)
    im = Image.new("RGB", (W * S, H * S), bg); d = ImageDraw.Draw(im, "RGBA"); st = v % 4
    if st == 1: [d.polygon([(x, 0), (x + 26, 0), (x - 6, H * S), (x - 32, H * S)], fill=(255, 255, 255, 30)) for x in range(0, W * S + 60, 60)]
    elif st == 2: d.rectangle((0, 0, W * S, 9), fill=ac); d.rectangle((0, H * S - 10, W * S, H * S), fill=ac)
    elif st == 3: d.rounded_rectangle((8, 8, W * S - 9, H * S - 9), 16, outline=ac if ac != bg else fg, width=6)
    left = v % 3 != 1; r0 = H * S * .40; cx = 76 if left else W * S - 76; d.ellipse((cx - r0, 64 - r0, cx + r0, 64 + r0), fill=(255, 255, 255, 245)); ic = None
    for c in ("07", "05", "01", "03"):
        if any(q[1] == icon and q[3] == c for q in items()): ic = pic(icon, c); break
    assert ic is not None, icon
    ic = scaled(ic, h=88) if ic.height > ic.width else scaled(ic, w=88); im.paste(ic, (int(cx - ic.width / 2), int(64 - ic.height / 2)), ic)
    f = fit(FI if nm.isascii() else [FB, FR, FB][v % 3] if 0 else (FI if nm.isascii() else FB), nm, W * S - 400, 88); w = f.getlength(nm); x0 = (150 if left else 60) + max(0, (W * S - 400 - w)) * (.35 if v % 2 else 0); d.text((x0, 64), nm, font=f, fill=fg, anchor="lm")
    if v % 5 != 4: sb = SUB[r.randrange(8)]; f2 = font(FM, 30); x1 = (W * S - 40 if left else W * S - 150); d.text((x1, 84), sb, font=f2, fill=fg, anchor="rm")
    return im.resize((W, H), Image.LANCZOS)


a = Image.new("RGB", (2048, 2048))
for k in range(128): a.paste(one(k), (k % 4 * 512, k // 4 * 64))
a.save(ROOT + "/assets/city/shibuya/shop_signs.png", optimize=True); a.crop((0, 0, 2048, 1152)).resize((1600, 900), Image.LANCZOS).save(ROOT + "/_shots/preview/_cl_signs.jpg", quality=86)
