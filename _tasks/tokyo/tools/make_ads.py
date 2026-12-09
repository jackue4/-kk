"""涩谷关卡的占位广告图（美术出图后同名替换）。
wide_00..23.png  512×256（大屏 / 横广告牌）
tall_00..15.png  128×512（竖招牌）
全是虚构品牌 / 文字，不用真实商标。每张右下角标「占位 W03」，好认、好换。
用法：python -I -X utf8 tools/make_ads.py
"""
import os, math, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "city", "shibuya", "ads"))
FONT_B = r"C:\Windows\Fonts\Noto Sans SC Bold (TrueType).otf"
FONT_M = r"C:\Windows\Fonts\Noto Sans SC Medium (TrueType).otf"

# 二游明亮配色：(底 1, 底 2, 字)
PAL = [
    ((255, 72, 140), (255, 180, 60), (255, 255, 255)),
    ((40, 120, 255), (120, 230, 255), (255, 255, 255)),
    ((255, 214, 40), (255, 120, 40), (30, 20, 40)),
    ((130, 60, 255), (255, 90, 200), (255, 255, 255)),
    ((20, 200, 160), (200, 255, 120), (20, 40, 50)),
    ((255, 255, 255), (200, 225, 255), (230, 40, 90)),
    ((25, 25, 45), (80, 40, 140), (120, 255, 240)),
    ((255, 90, 60), (255, 40, 120), (255, 250, 220)),
]
WIDE_TXT = [
    ("NEON IDOL", "ネオンアイドル 新曲配信中"), ("STAR SODA", "シュワっと夏 新発売"), ("MAGI★CAFE", "期間限定コラボ"),
    ("SKY RUNNER", "スマホゲーム 事前登録"), ("PIXEL BEAT", "ライブツアー 2026"), ("HANA MODE", "春の新作コレクション"),
    ("MOON BURGER", "ダブルチーズ 新登場"), ("KIRA KIRA", "アニメ 第2期 放送決定"), ("TOKIO WAVE", "ワイヤレスイヤホン"),
    ("CLOUD 9", "モバイル 新プラン"), ("SAKURA TEA", "さくらラテ 発売中"), ("GALAXY GIRLS", "劇場版 公開中"),
    ("RAINBOW FIT", "ジム 入会キャンペーン"), ("MIKAN SHOP", "セール 最大50%OFF"), ("NOVA PHONE", "新色 登場"),
    ("BLUE DRAGON", "RPG 好評配信中"), ("POP CANDY", "ポップキャンディ"), ("UMI TRAVEL", "沖縄 夏旅プラン"),
    ("ECHO MUSIC", "音楽アプリ 3ヶ月無料"), ("KOI RAMEN", "濃厚とんこつ"), ("ZETA RACING", "新作レースゲーム"),
    ("LUNA BEAUTY", "うるおいリップ"), ("HOSHI BANK", "スマホで口座開設"), ("ROBO PARK", "VRアトラクション"),
]
TALL_TXT = ["カラオケ", "ラーメン", "居酒屋", "カフェ", "書店", "古着", "ゲーム", "ドラッグ", "焼肉", "寿司",
            "ホテル", "美容室", "眼鏡", "靴", "薬局", "BAR"]


def grad(w, h, c1, c2, ang):
    img = Image.new("RGB", (w, h))
    px = img.load()
    ca, sa = math.cos(ang), math.sin(ang)
    for y in range(h):
        for x in range(w):
            t = ((x / w - 0.5) * ca + (y / h - 0.5) * sa) + 0.5
            t = min(max(t, 0.0), 1.0)
            px[x, y] = tuple(int(c1[k] + (c2[k] - c1[k]) * t) for k in range(3))
    return img


def star(dr, cx, cy, r, col):
    pts = []
    for i in range(10):
        a = math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.45
        pts.append((cx + rr * math.cos(a), cy - rr * math.sin(a)))
    dr.polygon(pts, fill=col)


def fit_font(path, text, max_w, size):
    while size > 10:
        f = ImageFont.truetype(path, size)
        if f.getlength(text) <= max_w:
            return f
        size -= 2
    return ImageFont.truetype(path, size)


def outlined(dr, xy, text, font, fill, stroke, sw):
    dr.text(xy, text, font=font, fill=fill, stroke_width=sw, stroke_fill=stroke)


def wide(i):
    rnd = random.Random(1000 + i)
    c1, c2, tc = PAL[i % len(PAL)]
    w, h = 512, 256
    img = grad(w, h, c1, c2, rnd.uniform(0, math.pi))
    dr = ImageDraw.Draw(img, "RGBA")
    # 背景：速度线 / 圆点 / 星
    for _ in range(14):
        y = rnd.randint(0, h)
        dr.polygon([(0, y), (w, y + rnd.randint(-60, 60)), (w, y + rnd.randint(-60, 60) + 6)], fill=(255, 255, 255, 40))
    for _ in range(10):
        r = rnd.randint(8, 40)
        x, y = rnd.randint(0, w), rnd.randint(0, h)
        dr.ellipse((x - r, y - r, x + r, y + r), fill=(255, 255, 255, rnd.randint(30, 80)))
    # 右边一个「角色剪影」位置（圆头 + 身体），提示这里放立绘
    cx = int(w * rnd.choice([0.78, 0.22]))
    dr.ellipse((cx - 46, 40, cx + 46, 132), fill=(255, 255, 255, 70), outline=(255, 255, 255, 200), width=4)
    dr.rounded_rectangle((cx - 70, 128, cx + 70, h + 20), radius=40, fill=(255, 255, 255, 60), outline=(255, 255, 255, 200), width=4)
    for _ in range(4):
        star(dr, rnd.randint(20, w - 20), rnd.randint(20, h - 20), rnd.randint(8, 20), (255, 255, 255, 200))
    t1, t2 = WIDE_TXT[i]
    left = cx > w / 2
    x0 = 22 if left else int(w * 0.42)
    maxw = int(w * 0.56)
    f1 = fit_font(FONT_B, t1, maxw, 72)
    f2 = fit_font(FONT_M, t2, maxw, 30)
    ink = (20, 20, 30) if sum(tc) > 600 else (255, 255, 255)
    outlined(dr, (x0, 62), t1, f1, tc, ink if tc != ink else (20, 20, 30), 4)
    outlined(dr, (x0 + 2, 62 + f1.size + 14), t2, f2, tc, ink if tc != ink else (20, 20, 30), 3)
    # 占位标
    fl = ImageFont.truetype(FONT_M, 16)
    tag = "占位 W%02d" % i
    tw = fl.getlength(tag)
    dr.rectangle((w - tw - 16, h - 26, w - 4, h - 4), fill=(0, 0, 0, 150))
    dr.text((w - tw - 10, h - 26), tag, font=fl, fill=(255, 255, 255))
    img.save(os.path.join(OUT, "wide_%02d.png" % i))


def tall(i):
    rnd = random.Random(2000 + i)
    c1, c2, tc = PAL[(i * 3) % len(PAL)]
    w, h = 128, 512
    img = grad(w, h, c1, c2, math.pi / 2)
    dr = ImageDraw.Draw(img, "RGBA")
    dr.rectangle((5, 5, w - 6, h - 6), outline=(255, 255, 255, 230), width=5)
    txt = TALL_TXT[i]
    n = len(txt)
    f = ImageFont.truetype(FONT_B, min(84, int((h - 80) / max(n, 1)) - 6))
    ink = (20, 20, 30) if sum(tc) > 600 else (255, 255, 255)
    y = 26
    for ch in txt:
        tw = f.getlength(ch)
        outlined(dr, ((w - tw) / 2, y), ch, f, tc, ink if tc != ink else (20, 20, 30), 3)
        y += f.size + 6
    fl = ImageFont.truetype(FONT_M, 14)
    tag = "占位 T%02d" % i
    tw = fl.getlength(tag)
    dr.rectangle(((w - tw) / 2 - 4, h - 30, (w + tw) / 2 + 4, h - 10), fill=(0, 0, 0, 150))
    dr.text(((w - tw) / 2, h - 30), tag, font=fl, fill=(255, 255, 255))
    img.save(os.path.join(OUT, "tall_%02d.png" % i))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for i in range(24):
        wide(i)
    for i in range(16):
        tall(i)
    with open(os.path.join(OUT, "README.txt"), "w", encoding="utf-8") as f:
        f.write("涩谷关卡广告图（现在是占位图，tools/make_ads.py 生成）。\n"
                "美术出图后同名替换即可，尺寸不对也行（进游戏时会缩放），比例尽量保持：\n"
                "  wide_00..23.png  2:1 横图（LED 大屏会每 7 秒轮播下一张；静态广告牌固定一张）\n"
                "  tall_00..15.png  1:4 竖招牌\n")
    print("ok", OUT)
