"""CL-01 · 街上小件用的图集 cl_tags.webp（1024²）：竖旗 / 挂牌 8 张、立牌 8 张、海报 8 张、路牌、圆牌、横幅、旗面。店名、广告词都是自己编的。"""
from lib import *
K = 2; im = Image.new("RGBA", (1024 * K, 1024 * K), (240, 240, 240, 255)); R = {}
V8 = [("居酒屋", (186, 40, 44), (255, 246, 226), "黑炭猫"), ("珈琲", (112, 74, 54), (255, 240, 214), "卡皮·巴拉"), ("カラオケ", (238, 84, 150), (255, 255, 255), "小鸡"), ("古着屋", (40, 92, 140), (255, 238, 190), "蓝慕慕"), ("ラーメン", (226, 60, 40), (255, 232, 150), "胖哒"), ("花と緑", (54, 136, 96), (255, 255, 240), "兔美美"), ("ゲーム", (94, 70, 200), (190, 250, 255), "焱焱蟹"), ("ソフト", (120, 200, 226), (255, 255, 255), "企鹅")]
def P(n, h):
    r = [x for x in items() if n == x[1] and x[3][:2] in ("01", "05", "02", "03", "07")]; return scaled(pic(n, r[0][3]), h=h)


def cell(nm, x, y, w, h): R[nm] = (x / 1024, y / 1024, w / 1024, h / 1024); return Image.new("RGBA", (w * K, h * K), (255, 255, 255, 255))
def put(nm, q): x, y = R[nm][0] * 1024 * K, R[nm][1] * 1024 * K; im.paste(q, (round(x), round(y)))


def main():
    for i, (t, bg, fg, ch) in enumerate(V8):      # 竖牌 128 × 384
        q = cell("v%d" % i, i * 128, 0, 128, 384); d = ImageDraw.Draw(q); q.paste(grad(128 * K, 384 * K, bg, tuple(int(v * .82) for v in bg))); d.rectangle([6 * K, 6 * K, 122 * K, 378 * K], outline=fg, width=2 * K); n = len(t); s = min(88, 250 // n); f = font(FB, s * K)
        for j, c in enumerate(t): d.text((64 * K, (22 + s * .5 + j * (s + 3)) * K), "｜" if c == "ー" else c, font=f, fill=fg, anchor="mm")
        d.ellipse([14 * K, 270 * K, 114 * K, 370 * K], fill=fg); p = P(ch, 92 * K); p = scaled(p, w=94 * K) if p.width > 94 * K else p; paste(q, p, 64 * K - p.width / 2, 320 * K - p.height / 2); put("v%d" % i, q)
    A = [("本日の\nおすすめ", "ランチ 880", (62, 70, 78), "葱翠盆栽"), ("OPEN", "いらっしゃいませ", (60, 120, 96), "卡皮·巴拉"), ("SALE\n50%", "今週だけ", (232, 68, 78), "小鸡"), ("かき氷", "いちご・抹茶", (88, 184, 226), "企鹅"), ("珈琲と\nケーキ", "SET 650", (120, 84, 62), "蓝慕慕"), ("花束\n500円〜", "FLOWER", (226, 120, 160), "兔美美"), ("新曲\nカラオケ", "30分 100円", (104, 80, 206), "焱焱蟹"), ("占い", "あなたの運勢", (74, 60, 128), "胖哒")]
    for i, (t, s, bg, ch) in enumerate(A):      # 立牌 128 × 208
        q = cell("a%d" % i, i * 128, 384, 128, 208); d = ImageDraw.Draw(q); d.rectangle([0, 0, 256, 416], fill=(150, 108, 76)); d.rectangle([7 * K, 7 * K, 121 * K, 201 * K], fill=bg); f = font(FB, min(34, int(104 / max(len(v) for v in t.split("\n")))) * K); d.multiline_text((64 * K, 18 * K), t, font=f, fill=(255, 252, 240), anchor="ma", align="center", spacing=2 * K); p = P(ch, 74 * K); p = scaled(p, w=80 * K) if p.width > 80 * K else p; paste(q, p, 64 * K - p.width / 2, 138 * K - p.height / 2); d.rounded_rectangle([12 * K, 178 * K, 116 * K, 196 * K], 5 * K, fill=(255, 226, 120)); d.text((64 * K, 187 * K), s, font=fit(FB, s, 98 * K, 13 * K), fill=(60, 44, 40), anchor="mm"); put("a%d" % i, q)
    B = [("夏祭り", "7.20 SAT", (250, 176, 70), (226, 70, 60)), ("SKY\nLINE", "空の鉄道", (110, 196, 240), (54, 110, 214)), ("迷い猫", "さがしています", (255, 250, 240), (255, 238, 206)), ("NEW\nALBUM", "OUT NOW", (190, 110, 240), (250, 110, 170)), ("海へ\n行こう", "渋谷 → 浜町", (120, 224, 222), (44, 150, 206)), ("アニメ\nフェス", "入場無料", (255, 130, 170), (255, 206, 110)), ("盲盒\nMINI", "第3弾", (126, 224, 160), (56, 170, 150)), ("ライブ", "今夜 19:00", (46, 46, 80), (150, 60, 160))]; C_ = ["小鸡", "蓝慕慕", "黑炭猫", "清夏", "海滨假日套", "琉璃酱", "胖哒", "焱焱蟹"]
    for i, (t, s, c1, c2) in enumerate(B):      # 海报 128 × 176
        q = cell("p%d" % i, i * 128, 592, 128, 176); q.paste(grad(256, 352, c1, c2)); d = ImageDraw.Draw(q); p = P(C_[i], 108 * K); p = scaled(p, w=120 * K) if p.width > 120 * K else p; paste(q, sticker(p, 4), 66 * K - p.width / 2 - 8, 106 * K - p.height / 2 - 8); dk = (70, 50, 60) if i == 2 else (255, 255, 255); d.multiline_text((8 * K, 6 * K), t, font=font(FB, 30 * K), fill=dk, stroke_width=3, stroke_fill=(60, 40, 80) if i != 2 else (255, 255, 255), spacing=0); d.rectangle([0, 154 * K, 256, 352], fill=(255, 255, 255)); d.text((64 * K, 165 * K), s, font=fit(FB, s, 116 * K, 15 * K), fill=(50, 50, 80), anchor="mm"); put("p%d" % i, q)
    for i, rows in enumerate([[("渋谷駅", "Shibuya Sta.", 0), ("表参道", "Omotesando", 2)], [("海岸通り", "Coast Road", 0), ("潮見島", "Shiomi Is.", 1)], [("星見峠", "Hoshimi Pass", 1), ("神宮前", "Jingumae", 0)], [("浜町", "Hamacho", 2), ("竹下通り", "Takeshita St.", 1)]]):      # 蓝路牌 256 × 112
        q = cell("d%d" % i, i * 256, 768, 256, 112); d = ImageDraw.Draw(q); d.rectangle([0, 0, 512, 224], fill=(28, 88, 176)); d.rounded_rectangle([4 * K, 4 * K, 252 * K, 108 * K], 8 * K, outline=(255, 255, 255), width=2 * K)
        for j, (a, b, k) in enumerate(rows):
            y = 32 + j * 48; c = (30 * K, y * K); w = (255, 255, 255); L = 13 * K; v = [(0, -1), (1, 0), (-1, 0)][k]; d.line([(c[0] - v[0] * L, c[1] - v[1] * L), (c[0] + v[0] * L * .4, c[1] + v[1] * L * .4)], fill=w, width=6 * K); e = (c[0] + v[0] * L, c[1] + v[1] * L); d.polygon([e, (e[0] - v[0] * 11 * K - v[1] * 9 * K, e[1] - v[1] * 11 * K - v[0] * 9 * K), (e[0] - v[0] * 11 * K + v[1] * 9 * K, e[1] - v[1] * 11 * K + v[0] * 9 * K)], fill=w); d.text((58 * K, (y - 5) * K), a, font=font(FB, 25 * K), fill=w, anchor="lm"); d.text((58 * K, (y + 15) * K), b, font=font(FM, 11 * K), fill=w, anchor="lm")
        put("d%d" % i, q)
    q0 = ["bus", "hyd", "nop", "park", "ped", "one", "stop", "menu"]
    for i, nm in enumerate(q0):      # 小牌 128 × 144（圆牌按 128²）
        q = cell(nm, i * 128, 880, 128, 144); d = ImageDraw.Draw(q); c = lambda r, f: d.ellipse([(64 - r) * K, (64 - r) * K, (64 + r) * K, (64 + r) * K], fill=f); T = lambda t, s, y, f, p=FB: d.text((64 * K, y * K), t, font=font(p, s * K), fill=f, anchor="mm"); W = (255, 255, 255); Bl = (34, 92, 186); Rd = (218, 44, 48)
        if nm == "bus": d.rectangle([0, 0, 256, 288], fill=(250, 250, 248)); d.rectangle([0, 0, 256, 60 * K], fill=(44, 140, 110)); T("のりば", 28, 20, W); T("渋谷駅前", 22, 46, W); [d.line([(10 * K, (72 + j * 10) * K), (118 * K, (72 + j * 10) * K)], fill=(150, 160, 170), width=K) for j in range(7)]; [d.text(((14 + (j * 37) % 92) * K, (67 + j * 5 // 2 * 4 % 62) * K), str(6 + j), font=font(FM, 8 * K), fill=(60, 70, 90)) for j in range(16)]
        if nm == "hyd": c(62, Rd); T("消火栓", 34, 62, W)
        if nm == "nop": c(62, Rd); c(50, Bl); d.line([(28 * K, 28 * K), (100 * K, 100 * K)], fill=Rd, width=12 * K); d.line([(100 * K, 28 * K), (28 * K, 100 * K)], fill=Rd, width=12 * K)
        if nm == "park": d.rectangle([0, 0, 256, 288], fill=Bl); T("P", 92, 54, W, FI); T("空 24h", 24, 122, (150, 255, 190))
        if nm == "ped": d.rectangle([0, 0, 256, 288], fill=Bl); d.polygon([(64 * K, 12 * K), (120 * K, 116 * K), (8 * K, 116 * K)], fill=W); d.ellipse([58 * K, 36 * K, 72 * K, 50 * K], fill=Bl); d.line([(65 * K, 52 * K), (62 * K, 78 * K), (48 * K, 102 * K)], fill=Bl, width=8 * K); d.line([(62 * K, 78 * K), (78 * K, 102 * K)], fill=Bl, width=8 * K); d.line([(46 * K, 70 * K), (64 * K, 56 * K), (82 * K, 70 * K)], fill=Bl, width=6 * K)
        if nm == "one": d.rectangle([0, 0, 256, 288], fill=Bl); d.line([(16 * K, 64 * K), (84 * K, 64 * K)], fill=W, width=20 * K); d.polygon([(114 * K, 64 * K), (78 * K, 36 * K), (78 * K, 92 * K)], fill=W)
        if nm == "stop": d.rectangle([0, 0, 256, 288], fill=Rd); T("止まれ", 38, 60, W)
        if nm == "menu": d.rectangle([0, 0, 256, 288], fill=(54, 62, 70)); T("MENU", 24, 18, (255, 226, 140)); [(d.ellipse([12 * K, (36 + j * 26) * K, 34 * K, (58 + j * 26) * K], fill=f), d.line([(44 * K, (44 + j * 26) * K), (110 * K, (44 + j * 26) * K)], fill=(230, 230, 224), width=2 * K), d.line([(44 * K, (53 + j * 26) * K), (92 * K, (53 + j * 26) * K)], fill=(150, 160, 164), width=2 * K)) for j, f in enumerate([(238, 150, 70), (180, 96, 60), (120, 190, 90), (240, 200, 110)])]
        put(nm, q)
    o = im.convert("RGB").resize((1024, 1024), Image.LANCZOS); o.save(TEX + "cl_tags.webp", quality=91, method=6); o.save(ROOT + "/_shots/preview/_cl_tags.jpg"); print(os.path.getsize(TEX + "cl_tags.webp") // 1024, "KB"); json.dump(R, open(os.path.dirname(os.path.abspath(__file__)) + "/tags.json", "w"))
if __name__ == "__main__": main()
