"""涩谷关卡：一楼店面的招牌图集（占位，美术出图后同名替换）。
shop_signs.png 2048×2048 = 4 列 × 32 行，每块 512×64（8:1），楼着色器按店（约 7.8 米一间）随机取一块贴在店面上方的招牌带。
全是通用的店铺品类词 + 虚构店名，不用真实商标。
用法：python -I -X utf8 tools/make_shop_signs.py
"""
import os, random
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
# 招牌只随涩谷建场读取，重烘也必须写入地图包，避免旧目录重新混进主包。
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "..", "content", "map_shibuya", "textures", "shop_signs.png"))
FONT_B = r"C:\Windows\Fonts\Noto Sans SC Bold (TrueType).otf"
FONT_M = r"C:\Windows\Fonts\Noto Sans SC Medium (TrueType).otf"

KIND = ["ラーメン", "カフェ", "薬局", "ドラッグストア", "居酒屋", "カラオケ", "書店", "メガネ", "古着", "寿司", "焼肉", "美容室",
        "スポーツ", "シューズ", "雑貨", "ゲームセンター", "牛丼", "うどん", "天ぷら", "ベーカリー", "ケーキ", "花屋", "時計",
        "携帯ショップ", "不動産", "歯科", "クリニック", "中華料理", "定食", "喫茶", "BAR", "洋服", "アクセサリー", "化粧品",
        "楽器", "スニーカー", "まんが", "ネットカフェ", "写真", "カレー", "そば", "たこ焼き", "クレープ", "ホテル", "ダーツ", "整体"]
NAME = ["まるや", "さくら屋", "青空", "ひかり", "大黒", "ほし", "つばめ", "みどり", "はな", "こだま", "ゆき", "あおば",
        "なぎ", "かぜ", "いろは", "ふじ", "たまや", "しろ", "あかね", "そら"]
EN = ["RAMEN", "CAFE", "DRUG", "KARAOKE", "BOOKS", "OPTICAL", "VINTAGE", "SUSHI", "BBQ", "HAIR", "SPORTS", "SHOES",
      "GENERAL STORE", "GAMES", "BAKERY", "SWEETS", "FLOWER", "MOBILE", "DENTAL", "CLINIC", "BAR", "FASHION", "COSMETICS", "MUSIC"]
SUB = ["OPEN 10:00-22:00", "2F", "B1F", "24H", "OPEN", "SALE", "NEW", "1F・2F", "EST. 1987", "TAKE OUT"]

# (底, 字, 点缀)
STYLES = [
    ((250, 250, 248), (220, 30, 40), (220, 30, 40)),
    ((250, 250, 248), (20, 70, 170), (20, 70, 170)),
    ((250, 250, 248), (20, 20, 25), (240, 160, 20)),
    ((250, 250, 248), (20, 130, 70), (20, 130, 70)),
    ((215, 30, 40), (255, 255, 255), (255, 220, 40)),
    ((255, 210, 20), (25, 20, 20), (215, 30, 40)),
    ((20, 70, 170), (255, 255, 255), (255, 220, 40)),
    ((25, 25, 30), (255, 230, 90), (255, 70, 120)),
    ((25, 25, 30), (110, 240, 255), (255, 255, 255)),
    ((20, 130, 70), (255, 255, 255), (255, 240, 120)),
    ((245, 120, 20), (255, 255, 255), (30, 30, 30)),
    ((230, 225, 215), (90, 50, 30), (160, 30, 30)),
    ((255, 120, 170), (255, 255, 255), (120, 30, 90)),
    ((60, 40, 30), (245, 225, 180), (230, 140, 40)),
]


def fit(path, text, max_w, size, min_size=14):
    while size > min_size:
        f = ImageFont.truetype(path, size)
        if f.getbbox(text)[2] <= max_w:
            return f
        size -= 2
    return ImageFont.truetype(path, min_size)


def sign(rng):
    W, H = 512, 64
    bg, fg, acc = STYLES[rng.randrange(len(STYLES))]
    im = Image.new("RGB", (W, H), bg)
    d = ImageDraw.Draw(im)
    x = 14
    form = rng.random()
    # 左边一个色块 logo（圆 / 方 + 一个字）
    if form < 0.55:
        s = H - 14
        if rng.random() < 0.5:
            d.ellipse((x, 7, x + s, 7 + s), fill=acc)
        else:
            d.rectangle((x, 7, x + s, 7 + s), fill=acc)
        ch = rng.choice("丸桜空光星燕花風雪山海月福")
        f = ImageFont.truetype(FONT_B, int(s * 0.7))
        bb = f.getbbox(ch)
        tc = bg if sum(acc) < 380 or sum(bg) < 200 else (255, 255, 255)
        d.text((x + (s - bb[2] - bb[0]) / 2, 7 + (s - bb[3] - bb[1]) / 2), ch, font=f, fill=tc)
        x += s + 12
    kind = rng.choice(KIND)
    if rng.random() < 0.5:
        main = rng.choice(NAME) + " " + kind
    else:
        main = kind
    right = 0
    sub = None
    if rng.random() < 0.6:
        sub = rng.choice(SUB) if rng.random() < 0.5 else rng.choice(EN)
        fs = ImageFont.truetype(FONT_M, 15)
        sw = fs.getbbox(sub)[2]
        right = sw + 20
    f = fit(FONT_B, main, W - x - right - 14, 42)
    bb = f.getbbox(main)
    d.text((x, (H - (bb[3] + bb[1])) / 2), main, font=f, fill=fg)
    if sub:
        fs = ImageFont.truetype(FONT_M, 15)
        d.text((W - right + 6, H - 26), sub, font=fs, fill=acc if acc != bg else fg)
    # 边框 / 上下细线
    if rng.random() < 0.35:
        d.rectangle((2, 2, W - 3, H - 3), outline=acc, width=3)
    elif rng.random() < 0.4:
        d.rectangle((0, 0, W, 4), fill=acc)
        d.rectangle((0, H - 5, W, H), fill=acc)
    # 占位标记（很小，右上角）
    return im


def main():
    rng = random.Random(20261209)
    atlas = Image.new("RGB", (2048, 2048), (0, 0, 0))
    for i in range(128):
        c, r = i % 4, i // 4
        atlas.paste(sign(rng), (c * 512, r * 64))
    atlas.save(OUT)
    print("写好", OUT)


if __name__ == "__main__":
    main()
