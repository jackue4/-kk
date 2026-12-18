"""海岸用的小牌子图集 co_signs.webp（1024×512）：上半横牌 4×4（256×64），下半方牌 8×1… 站名都是自己起的，不用真实店名 / 站名。"""
from PIL import Image, ImageDraw, ImageFont
NOTO = "C:/Windows/Fonts/Noto Sans SC Bold (TrueType).otf"; K = 2
def main(out):
    im = Image.new("RGB", (1024 * K, 512 * K), (240, 240, 240)); d = ImageDraw.Draw(im); F = lambda s: ImageFont.truetype(NOTO, s * K)
    def txt(cx, cy, t, s, c): d.text((cx * K, cy * K), t, font=F(s), fill=c, anchor="mm")
    W = [("海上駅", "KAIJO", "st"), ("浜町駅", "HAMACHO", "st"), ("崖下駅", "GAKESHITA", "st"), ("星見峠駅", "HOSHIMI PASS", "st"), ("潮見島 →", "SHIOMI ISLAND", "bl"), ("星見峠 →", "PASS ROAD", "bl"), ("渋谷 →", "SHIBUYA", "bl"), ("展望台", "VIEW POINT", "gr"),
         ("潮見隧道", "SHIOMI TUNNEL", "dk"), ("北岬隧道", "KITAMISAKI TUNNEL", "dk"), ("星見隧道", "HOSHIMI TUNNEL", "dk"), ("海の家", "BEACH HOUSE", "yl"), ("かき氷", "SHAVED ICE", "pk"), ("貸自転車", "RENTAL CYCLE", "gr"), ("浜町商店街", "SHOPPING ST.", "rd"), ("渋谷駅", "SHIBUYA", "st")]
    for i, (a, b, k) in enumerate(W):
        x, y = i % 4 * 256, i // 4 * 64; bg, fg = {"st": ((252, 252, 250), (40, 52, 70)), "bl": ((36, 92, 178), (255, 255, 255)), "gr": ((32, 140, 104), (255, 255, 255)), "dk": ((58, 66, 84), (238, 240, 246)), "yl": ((252, 206, 70), (70, 48, 40)), "pk": ((250, 150, 176), (255, 255, 255)), "rd": ((214, 62, 58), (255, 250, 236))}[k]
        d.rectangle([x * K, y * K, (x + 256) * K, (y + 64) * K], fill=bg)
        if k == "st": d.rectangle([x * K, (y + 44) * K, (x + 256) * K, (y + 52) * K], fill=(38, 148, 104)); txt(x + 128, y + 22, a, 30, fg); txt(x + 128, y + 58, b, 10, (90, 100, 118))
        else: d.rectangle([(x + 3) * K, (y + 3) * K, (x + 253) * K, (y + 61) * K], outline=fg, width=2 * K); txt(x + 128, y + 25, a, 30, fg); txt(x + 128, y + 50, b, 11, fg)
    def sq(i): return i % 8 * 128, 256 + i // 8 * 128
    # 0 电车警告（黄菱形） 1 禁止通行 2 限速 40 3 止 4 急弯 5 站牌图案 6 海浪海报 7 樱花海报
    for i in range(16): x, y = sq(i); d.rectangle([x * K, y * K, (x + 128) * K, (y + 128) * K], fill=(250, 205, 40) if i in (0, 4) else (250, 250, 250))
    x, y = sq(0); c = (34, 34, 38); R = lambda a, b, e, f, r=8, col=c: d.rounded_rectangle([(x + a) * K, (y + b) * K, (x + e) * K, (y + f) * K], r * K, fill=col); R(40, 28, 88, 86, 10); Y = (250, 205, 40); R(46, 38, 62, 56, 3, Y); R(66, 38, 82, 56, 3, Y); d.ellipse([(x + 46) * K, (y + 66) * K, (x + 56) * K, (y + 76) * K], fill=Y); d.ellipse([(x + 72) * K, (y + 66) * K, (x + 82) * K, (y + 76) * K], fill=Y); d.line([((x + 46) * K, (y + 88) * K), ((x + 34) * K, (y + 104) * K)], fill=c, width=6 * K); d.line([((x + 82) * K, (y + 88) * K), ((x + 94) * K, (y + 104) * K)], fill=c, width=6 * K)
    x, y = sq(1); d.ellipse([(x + 4) * K, (y + 4) * K, (x + 124) * K, (y + 124) * K], fill=(216, 40, 44)); R(24, 52, 104, 76, 2, (255, 255, 255))
    x, y = sq(2); d.ellipse([(x + 4) * K, (y + 4) * K, (x + 124) * K, (y + 124) * K], fill=(216, 40, 44)); d.ellipse([(x + 18) * K, (y + 18) * K, (x + 110) * K, (y + 110) * K], fill=(255, 255, 255)); txt(x + 64, y + 62, "40", 54, (36, 70, 160))
    x, y = sq(3); d.rectangle([x * K, y * K, (x + 128) * K, (y + 128) * K], fill=(208, 36, 44)); txt(x + 64, y + 60, "止まれ", 34, (255, 255, 255))
    x, y = sq(4); d.line([((x + 36) * K, (y + 106) * K), ((x + 36) * K, (y + 50) * K), ((x + 64) * K, (y + 26) * K), ((x + 92) * K, (y + 50) * K), ((x + 92) * K, (y + 84) * K)], fill=c, width=13 * K, joint="curve"); d.polygon([((x + 72) * K, (y + 80) * K), ((x + 112) * K, (y + 80) * K), ((x + 92) * K, (y + 108) * K)], fill=c)
    x, y = sq(6); d.rectangle([x * K, y * K, (x + 128) * K, (y + 128) * K], fill=(96, 200, 236)); [d.ellipse([(x - 30 + j * 44) * K, (y + 70 + j % 2 * 8) * K, (x + 40 + j * 44) * K, (y + 150) * K], fill=(34, 140, 200)) for j in range(4)]; d.ellipse([(x + 82) * K, (y + 14) * K, (x + 112) * K, (y + 44) * K], fill=(255, 240, 170)); txt(x + 50, y + 34, "夏", 42, (255, 255, 255))
    x, y = sq(7); d.rectangle([x * K, y * K, (x + 128) * K, (y + 128) * K], fill=(252, 190, 208)); txt(x + 64, y + 60, "春", 70, (255, 255, 255)); [d.ellipse([(x + a) * K, (y + b) * K, (x + a + 14) * K, (y + b + 10) * K], fill=(240, 120, 160)) for a, b in ((12, 16), (96, 26), (20, 98), (90, 100), (56, 8))]
    im.resize((1024, 512), Image.LANCZOS).save(out, quality=92)
if __name__ == "__main__":
    p = __file__.replace("\\", "/").rsplit("/", 1)[0] + "/../../"; main(p + "content/map_shibuya/textures/co_signs.webp"); Image.open(p + "content/map_shibuya/textures/co_signs.webp").save(p + "_shots/preview/_co_signs.jpg")
