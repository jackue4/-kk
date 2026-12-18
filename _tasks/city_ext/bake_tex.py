"""CE-01 涩谷外圈分区 · 贴图烘焙（离线，确定性）。
   输出 content/map_shibuya/textures/ce_surf.webp（20 层 512²，5 列 × 4 行，运行时切成 Texture2DArray）
        content/map_shibuya/textures/ce_signs.webp（招牌图集 2048²）
   画法：赛璐璐 —— 每块砖一个平色 + 一点点色差，细而干净的勾缝，受光上沿一道浅边，不要照片噪点。全部原创店名，字体用开源的 Noto Sans SC / 得意黑。
   用法：python _tasks/city_ext/bake_tex.py      （在 游戏源码 目录）；预览 _shots/preview/ce_tex_*.jpg
"""
import random, math, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
OUT = "content/map_shibuya/textures/"
PV = "_shots/preview/"
N = 1024          # 2 倍超采样
NOTO = "C:/Windows/Fonts/Noto Sans SC Bold (TrueType).otf"
SMILEY = "_tasks/ui_fonts/donor_smileysans/SmileySans-Oblique.ttf"


def c8(c): return tuple(max(0, min(255, int(v))) for v in c)
def mul(c, k): return c8([v * k for v in c])
def mix(a, b, t): return c8([a[i] * (1 - t) + b[i] * t for i in range(3)])


class Tile:
    """可平铺画布：画到边外的部分从对边绕回来"""
    def __init__(s, bg):
        s.im = Image.new("RGB", (N, N), bg); s.d = ImageDraw.Draw(s.im)
    def rect(s, x, y, w, h, c):
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                if x + ox < N and x + ox + w > 0 and y + oy < N and y + oy + h > 0:
                    s.d.rectangle([x + ox, y + oy, x + ox + w - 1, y + oy + h - 1], fill=c)
    def poly(s, pts, c):
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                s.d.polygon([(px + ox, py + oy) for px, py in pts], fill=c)
    def ell(s, x, y, rx, ry, c):
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                s.d.ellipse([x + ox - rx, y + oy - ry, x + ox + rx, y + oy + ry], fill=c)
    def brick(s, x, y, w, h, c, hi=1.07, lo=0.90, e=4):
        s.rect(x, y, w, h, c)
        s.rect(x, y, w, e, mul(c, hi)); s.rect(x, y + h - e, w, e, mul(c, lo))


def jit(r, c, k): 
    f = 1 + r.uniform(-k, k); w = r.uniform(-k, k) * 0.35
    return c8((c[0] * (f + w), c[1] * f, c[2] * (f - w)))


def stains(t, r, n, base, k, rmax=150):
    """低频大块的淡色斑（平涂，不是噪点）"""
    ov = Tile((0, 0, 0))
    for _ in range(n):
        x, y = r.uniform(0, N), r.uniform(0, N)
        for _k in range(3):
            ov.ell(x + r.uniform(-60, 60), y + r.uniform(-40, 40), r.uniform(30, rmax), r.uniform(20, rmax * 0.6), (255, 255, 255))
    m = ov.im.convert("L").point(lambda v: int(v * k))
    t.im.paste(Image.new("RGB", (N, N), base), (0, 0), m); t.d = ImageDraw.Draw(t.im)


def paver():        # 0 石板铺地：大小石板错缝（4 米）
    r = random.Random(1); t = Tile((184, 184, 188)); rows = [128, 170, 128, 86, 170, 128, 128, 86]; y = 0
    for i, h in enumerate(rows):
        x = r.choice([0, 60, 110]); x0 = x; ws = []; rest = N
        while rest > 0:
            w = r.choice([150, 190, 230, 270]);
            if rest - w < 150: w = rest
            ws.append(w); rest -= w
        for w in ws:
            c = jit(r, r.choice([(233, 231, 227), (226, 225, 223), (239, 237, 232), (220, 219, 218)]), 0.025)
            t.brick(x + 3, y + 3, w - 6, h - 6, c, 1.04, 0.94, 5); x += w
        y += h
    return t.im
def herring():      # 1 人字砖人行道（2 米）：浅色中性，由顶点色定红 / 粉 / 灰
    r = random.Random(2); t = Tile((184, 176, 172)); u = 128
    for j in range(N // u):
        for i in range(N // u):
            for k in range(2):
                c = jit(r, r.choice([(238, 226, 220), (226, 212, 206), (246, 236, 230), (218, 204, 200)]), 0.03)
                if (i + j) % 2 == 0: t.brick(i * u + 3, j * u + k * 64 + 3, u - 6, 58, c, 1.06, 0.92)
                else: t.brick(i * u + k * 64 + 3, j * u + 3, 58, u - 6, c, 1.06, 0.92)
    return t.im
def asphalt():      # 2 沥青（4 米）：平色 + 少量石子 + 补丁线
    r = random.Random(3); t = Tile((112, 113, 124)); stains(t, r, 7, (104, 105, 117), 0.8, 190); stains(t, r, 5, (120, 121, 131), 0.7, 150)
    for _ in range(900):
        s = r.uniform(1.5, 3.4); c = r.choice([(134, 135, 145), (94, 95, 108), (126, 127, 138)]); t.ell(r.uniform(0, N), r.uniform(0, N), s, s, c)
    x, y = 200, 0; 
    while y < N:
        nx = 200 + 40 * math.sin(y / N * math.tau); t.poly([(x, y), (x + 4, y), (nx + 4, y + 33), (nx, y + 33)], (92, 93, 106)); x = nx; y += 32
    return t.im
def whitetile():    # 3 白瓷砖外墙（3 米）
    r = random.Random(4); t = Tile((198, 198, 204)); w, h = 128, 64
    for j in range(N // h):
        for i in range(N // w):
            t.brick(i * w + (w // 2) * (j % 2) + 2, j * h + 2, w - 4, h - 4, jit(r, r.choice([(238, 236, 232), (244, 242, 238), (232, 231, 230)]), 0.012), 1.02, 0.97, 3)
    return t.im
def brickwall():    # 4 砖墙（2 米），灰度偏暖，由顶点色定红 / 黄 / 褐
    r = random.Random(5); t = Tile((196, 186, 178)); w, h = 128, 43
    for j in range(24):
        y = j * N / 24
        for i in range(8):
            t.brick(i * w + (64 if j % 2 else 0) + 3, int(y) + 3, w - 6, h - 6, jit(r, r.choice([(236, 226, 220), (222, 210, 204), (246, 238, 232), (214, 200, 196)]), 0.03), 1.04, 0.88, 4)
    return t.im
def concrete():     # 5 清水混凝土板（4 米）：分缝 + 螺栓孔 + 竖向水痕
    r = random.Random(6); t = Tile((222, 222, 222)); stains(t, r, 6, (214, 214, 216), 0.9, 220)
    for _ in range(14):
        x = r.uniform(0, N); w = r.uniform(8, 26); y = r.choice([0, 512]); h = r.uniform(120, 420); t.poly([(x, y), (x + w, y), (x + w * .7, y + h), (x + w * .3, y + h)], (208, 208, 212))
    for k in (0, 512):
        t.rect(k - 3, 0, 6, N, (176, 177, 184)); t.rect(k + 3, 0, 3, N, (238, 238, 238)); t.rect(0, k - 3, N, 6, (176, 177, 184)); t.rect(0, k + 3, N, 3, (238, 238, 238))
    for i in (128, 384, 640, 896):
        for j in (128, 384, 640, 896): t.ell(i, j, 11, 11, (170, 171, 178)); t.ell(i + 2, j + 3, 8, 8, (192, 193, 198))
    return t.im
def wood():         # 6 木板（2 米）
    r = random.Random(7); t = Tile((150, 130, 112)); w = 128
    for i in range(8):
        c = jit(r, (226, 208, 188), 0.06); t.rect(i * w + 3, 0, w - 6, N, c); t.rect(i * w + 3, 0, 5, N, mul(c, 1.06))
        for _ in range(5):
            gx = i * w + r.uniform(16, w - 20); a = r.uniform(2, 6); p = r.uniform(0, 6)
            for y in range(0, N, 16): 
                x1 = gx + a * math.sin(y / N * math.tau + p); x2 = gx + a * math.sin((y + 16) / N * math.tau + p); t.poly([(x1, y), (x1 + 3, y), (x2 + 3, y + 17), (x2, y + 17)], mul(c, 0.90))
        e = r.randrange(0, N, 128); t.rect(i * w, e, w, 5, (140, 120, 104))
    return t.im
def kawara():       # 7 瓦（2 米）：一垄一垄的筒瓦
    r = random.Random(8); t = Tile((120, 124, 130)); w, h = 128, 128
    for i in range(8):
        for j in range(8):
            c = jit(r, (208, 212, 214), 0.035); x, y = i * w, j * h
            t.rect(x + 46, y, w - 46, h, mul(c, 0.82)); t.rect(x + 46, y + h - 10, w - 46, 10, mul(c, 0.58))
            t.rect(x + 2, y, 44, h, c); t.rect(x + 8, y, 12, h, mul(c, 1.14)); t.rect(x + 36, y, 10, h, mul(c, 0.74)); t.rect(x + 2, y + h - 12, 44, 12, mul(c, 0.62))
    return t.im
def gravel():       # 8 白砂（4 米）：耙纹
    r = random.Random(9); t = Tile((232, 226, 212))
    for j in range(16):
        y0 = j * 64
        for x in range(0, N, 16):
            f = lambda q: y0 + 7 * math.sin(q / N * math.tau * 2)
            t.poly([(x, f(x)), (x + 17, f(x + 17)), (x + 17, f(x + 17) + 12), (x, f(x) + 12)], (214, 206, 190)); t.poly([(x, f(x) + 12), (x + 17, f(x + 17) + 12), (x + 17, f(x + 17) + 19), (x, f(x) + 19)], (243, 239, 228))
    for _ in range(500): s = r.uniform(2, 4); t.ell(r.uniform(0, N), r.uniform(0, N), s, s, r.choice([(220, 213, 198), (242, 238, 228)]))
    return t.im
def grass():        # 9 草地（4 米）：块面 + 草簇
    r = random.Random(10); t = Tile((142, 190, 92)); stains(t, r, 10, (130, 180, 86), 0.9, 170); stains(t, r, 8, (156, 202, 102), 0.9, 140)
    for _ in range(420):
        x, y = r.uniform(0, N), r.uniform(0, N); c = r.choice([(120, 170, 80), (170, 212, 112), (112, 162, 78)])
        for k in (-1, 0, 1): t.poly([(x + k * 7 - 3, y), (x + k * 7 + 3, y), (x + k * 12, y - r.uniform(14, 26))], c)
    for _ in range(26): x, y = r.uniform(0, N), r.uniform(0, N); t.ell(x, y, 6, 6, (250, 248, 236)); t.ell(x, y, 2.5, 2.5, (250, 214, 90))
    return t.im
def stonewall():    # 10 石垣（3 米）：大块错落
    r = random.Random(11); t = Tile((128, 126, 130)); G = 5; s = N / G; P = {}
    for i in range(G):
        for j in range(G): P[i, j] = (r.uniform(-.28, .28) * s, r.uniform(-.28, .28) * s)
    def q(i, j): o = P[i % G, j % G]; return (i * s + o[0] + (s * .5 if j % 2 else 0), j * s + o[1])
    for j in range(G - 1 + 1):
        for i in range(G):
            jj = j
            a, b = q(i, jj), q(i + 1, jj); e, d = q(i, jj + 1), q(i + 1, jj + 1)
            if jj == G - 1: # 末行接回首行：奇偶不同，用首行点
                e = (P[i % G, 0][0] + i * s, N + P[i % G, 0][1]); d = (P[(i + 1) % G, 0][0] + (i + 1) * s, N + P[(i + 1) % G, 0][1])
            cx, cy = (a[0] + b[0] + d[0] + e[0]) / 4, (a[1] + b[1] + d[1] + e[1]) / 4; c = jit(r, r.choice([(206, 202, 198), (190, 188, 190), (216, 212, 204)]), .04)
            S = lambda p, k: (cx + (p[0] - cx) * k, cy + (p[1] - cy) * k)
            t.poly([S(p, .94) for p in (a, b, d, e)], mul(c, .86)); t.poly([(S(p, .90)[0] - 2, S(p, .88)[1] - 5) for p in (a, b, d, e)], c)
    return t.im
def stucco():       # 11 灰泥（4 米）
    r = random.Random(12); t = Tile((240, 239, 236)); stains(t, r, 8, (233, 232, 231), .9, 200); stains(t, r, 5, (247, 246, 243), .9, 150)
    for _ in range(10): x = r.uniform(0, N); t.poly([(x, 0), (x + 16, 0), (x + 9, r.uniform(120, 300))], (227, 226, 228))
    return t.im


def glass(d, x0, y0, x1, y1, top, bot, steps=14):
    for k in range(steps): d.rectangle([x0, y0 + (y1 - y0) * k / steps, x1, y0 + (y1 - y0) * (k + 1) / steps], fill=mix(top, bot, k / (steps - 1)))


def win_home(seed):      # 12 住宅推拉窗：窗帘 + 窗框
    im = Image.new("RGB", (N, N), (232, 232, 234)); d = ImageDraw.Draw(im); glass(d, 50, 50, 974, 974, (98, 140, 182), (150, 186, 212))
    d.polygon([(50, 50), (330, 50), (250, 974), (50, 974)], fill=(238, 230, 214)); d.polygon([(974, 50), (740, 50), (812, 974), (974, 974)], fill=(238, 230, 214))
    for x in (90, 140, 190, 240): d.line([(x + 30, 50), (x - 10, 974)], fill=(214, 202, 184), width=9)
    for x in (800, 850, 900): d.line([(x - 10, 50), (x + 24, 974)], fill=(214, 202, 184), width=9)
    d.rectangle([50, 50, 974, 120], fill=(70, 100, 140))
    for r in ([0, 0, 1023, 50], [0, 974, 1023, 1023], [0, 0, 50, 1023], [974, 0, 1023, 1023], [486, 0, 538, 1023]): d.rectangle(r, fill=(236, 236, 238))
    for r in ([50, 50, 486, 62], [538, 50, 974, 62], [50, 50, 60, 974], [538, 50, 548, 974]): d.rectangle(r, fill=(120, 126, 142))
    d.rectangle([0, 1006, 1023, 1023], fill=(186, 188, 196)); return im
def win_office(seed):    # 13 办公窗：竖梃 + 百叶，玻璃偏青
    im = Image.new("RGB", (N, N), (74, 82, 100)); d = ImageDraw.Draw(im)
    for i in range(3):
        x0 = 28 + i * 332; x1 = x0 + 304; glass(d, x0, 30, x1, 994, (96, 150, 196), (166, 204, 226)); b = [420, 250, 560][i]
        for y in range(40, b, 34): d.rectangle([x0, y, x1, y + 22], fill=(224, 230, 236)); d.rectangle([x0, y + 22, x1, y + 27], fill=(150, 168, 188))
        d.rectangle([x0, 760, x1, 780], fill=(74, 82, 100))
    return im
def shop(seed):          # 14 橱窗：货架 + 商品 + 模特剪影（暖光）
    r = random.Random(seed); im = Image.new("RGB", (N, N), (58, 60, 76)); d = ImageDraw.Draw(im); glass(d, 24, 24, 1000, 1000, (255, 236, 196), (250, 214, 168))
    for y in (300, 520, 740):
        d.rectangle([24, y, 1000, y + 16], fill=(176, 128, 98)); x = 50
        while x < 960:
            w = r.randint(36, 86); h = r.randint(70, 150); c = r.choice([(236, 92, 120), (250, 190, 70), (90, 184, 190), (120, 130, 220), (250, 248, 240), (238, 130, 90), (140, 200, 120)])
            d.rectangle([x, y - h, x + w, y], fill=c); d.rectangle([x, y - h, x + w, y - h + 12], fill=mul(c, 1.15)); d.rectangle([x + 6, y - h * .6, x + w - 6, y - h * .4], fill=mix(c, (255, 255, 255), .6)); x += w + r.randint(10, 40)
    d.rectangle([24, 860, 1000, 1000], fill=(206, 150, 112)); 
    for x in (330, 676): d.rectangle([x, 0, x + 18, 1023], fill=(58, 60, 76))
    d.polygon([(90, 24), (250, 24), (60, 620), (24, 620), (24, 240)], fill=(255, 246, 222)); return im
def shutter():           # 15 卷帘门
    im = Image.new("RGB", (N, N), (206, 208, 214)); d = ImageDraw.Draw(im)
    for y in range(0, N, 64): d.rectangle([0, y, N, y + 10], fill=(156, 160, 172)); d.rectangle([0, y + 10, N, y + 20], fill=(228, 230, 234))
    for x in (0, 1000): d.rectangle([x, 0, x + 24, N], fill=(140, 144, 158))
    return im
def metal():             # 16 波纹铁皮（2 米）
    t = Tile((214, 216, 220))
    for x in range(0, N, 64): t.rect(x, 0, 18, N, (176, 180, 190)); t.rect(x + 18, 0, 12, N, (238, 240, 242))
    t.rect(0, 0, N, 8, (150, 154, 166)); return t.im
def cafe():              # 17 咖啡馆门面：木框玻璃门 + 吊灯 + 吧台
    im = Image.new("RGB", (N, N), (104, 66, 48)); d = ImageDraw.Draw(im)
    for x0, x1 in ((40, 330), (370, 654), (694, 984)):
        glass(d, x0, 150, x1, 960, (255, 220, 160), (222, 150, 96)); d.rectangle([x0, 40, x1, 116], fill=(255, 238, 196))
        d.rectangle([x0, 690, x1, 712], fill=(124, 76, 52)); d.rectangle([x0, 712, x1, 960], fill=(168, 104, 68)); m = (x0 + x1) // 2
        d.line([(m, 150), (m, 290)], fill=(80, 52, 40), width=7); d.polygon([(m - 60, 350), (m + 60, 350), (m + 28, 285), (m - 28, 285)], fill=(60, 92, 96)); d.ellipse([m - 26, 336, m + 26, 384], fill=(255, 250, 220))
        for k in range(4): d.rectangle([x0 + 24 + k * 64, 620 - (k * 37 % 50), x0 + 58 + k * 64, 690], fill=[(240, 240, 232), (206, 84, 70), (92, 150, 130), (240, 190, 90)][k])
    d.rectangle([610, 500, 632, 720], fill=(240, 210, 130)); return im
def mosaic():            # 18 小方砖（2 米）
    r = random.Random(19); t = Tile((200, 200, 206)); u = 64
    for i in range(16):
        for j in range(16): t.brick(i * u + 3, j * u + 3, u - 6, u - 6, jit(r, r.choice([(240, 240, 240), (228, 229, 232), (248, 247, 244)]), .03), 1.03, .93, 4)
    return t.im
def shoji():             # 19 神社格子门：木格 + 和纸暖光
    im = Image.new("RGB", (N, N), (112, 52, 40)); d = ImageDraw.Draw(im)
    for x0 in (30, 530):
        x1 = x0 + 464; glass(d, x0, 40, x1, 640, (255, 244, 214), (252, 228, 184)); d.rectangle([x0, 680, x1, 984], fill=(150, 72, 52)); d.rectangle([x0 + 40, 720, x1 - 40, 944], fill=(128, 60, 46))
        for k in range(1, 6): d.rectangle([x0 + k * 77 - 6, 40, x0 + k * 77 + 6, 640], fill=(112, 52, 40))
        for k in range(1, 8): d.rectangle([x0, 40 + k * 75 - 5, x1, 40 + k * 75 + 5], fill=(112, 52, 40))
    return im

# ---------- 招牌图集 2048² ----------
# 第 0 行起：竖招牌 16 × 2 条（128 × 512），y 0..1024；横招牌 4 × 4（512 × 128），y 1024..1536；方海报 8 × 2（256²），y 1536..2048
V = [("カラオケ", 0), ("古着屋", 1), ("喫茶", 2), ("ラーメン", 3), ("雑貨", 4), ("占い館", 5), ("写真館", 6), ("猫カフェ", 7), ("靴", 8), ("音楽教室", 9), ("居酒屋", 3), ("星屑堂", 5), ("本", 2), ("たこ焼", 3), ("帽子", 4), ("美容室", 0),
     ("ライブ", 10), ("酒場", 11), ("麻雀", 12), ("BAR", 10), ("ホルモン", 11), ("レコード", 12), ("深夜食堂", 11), ("寿司", 13), ("DISCO", 10), ("地下劇場", 12), ("鍋", 11), ("ダーツ", 13), ("歌声", 10), ("珈琲", 2), ("祭り", 13), ("奉納", 3)]
PAL = [((250, 250, 248), (232, 60, 92)), ((38, 70, 160), (255, 255, 255)), ((92, 62, 48), (252, 232, 190)), ((214, 44, 44), (255, 246, 220)), ((250, 206, 62), (40, 44, 70)), ((98, 64, 170), (255, 232, 130)),
       ((245, 245, 242), (34, 40, 62)), ((255, 164, 186), (255, 255, 255)), ((40, 150, 140), (255, 255, 255)), ((60, 140, 220), (255, 255, 255)), ((34, 22, 66), (255, 92, 168)), ((46, 18, 30), (255, 176, 84)), ((20, 28, 66), (104, 232, 255)), ((250, 248, 240), (196, 36, 44))]
H = [("竹下通", 1, "TAKESHITA ST."), ("STAR CREPE", 7, "クレープ"), ("ほしぞら書店", 1, "BOOKS"), ("SUNNY MART", 8, "24H"), ("古着 POPCORN", 4, "USED"), ("薬局ハナマル", 0, "DRUG"), ("喫茶 みかづき", 2, "COFFEE"), ("道玄坂", 10, "DOGENZAKA"),
     ("LIVE 坂下", 10, "LIVE HOUSE"), ("酒処 やまびこ", 11, "SAKE"), ("MOON DINER", 12, "OPEN LATE"), ("大衆 ホシノ屋", 3, "YAKITORI"), ("GACHA LAND", 9, "ガチャの森"), ("たいやき本舗", 3, "TAIYAKI"), ("りんご飴", 3, "CANDY"), ("おみくじ", 13, "LUCKY")]
def font(p, s): return ImageFont.truetype(p, s)
def fit(d, text, path, w, h):
    s = 10
    while True:
        b = d.textbbox((0, 0), text, font=font(path, s + 4))
        if b[2] - b[0] > w or b[3] - b[1] > h or s > 400: return font(path, s)
        s += 4
def center(d, box, text, f, fill):
    b = d.textbbox((0, 0), text, font=f); d.text(((box[0] + box[2] - b[0] - b[2]) / 2, (box[1] + box[3] - b[1] - b[3]) / 2), text, font=f, fill=fill)
def signs():
    im = Image.new("RGB", (2048, 2048), (240, 240, 240)); d = ImageDraw.Draw(im)
    for i, (tx, p) in enumerate(V):
        x, y = (i % 16) * 128, (i // 16) * 512; bg, fg = PAL[p]; d.rectangle([x, y, x + 127, y + 511], fill=bg); style = i % 4
        if style == 0: d.rectangle([x + 8, y + 8, x + 119, y + 503], outline=fg, width=5)
        if style == 1: d.rectangle([x, y, x + 127, y + 60], fill=fg); d.ellipse([x + 44, y + 10, x + 84, y + 50], fill=bg)
        if style == 2: d.rectangle([x, y + 452, x + 127, y + 511], fill=mix(bg, fg, .85)); d.polygon([(x + 64, y + 464), (x + 84, y + 498), (x + 44, y + 498)], fill=bg)
        if style == 3: d.rectangle([x, y, x + 12, y + 511], fill=fg); d.rectangle([x + 116, y, x + 127, y + 511], fill=fg)
        a0, a1 = y + (72 if style == 1 else 26), y + (440 if style == 2 else 490); n = len(tx); cell = (a1 - a0) / n; s = int(min(88, cell * .92)); f = font(NOTO, s)
        for k, ch in enumerate(tx):
            cy = a0 + cell * (k + .5)
            if ch == "ー": 
                d.rounded_rectangle([x + 59, cy - s * .38, x + 69, cy + s * .38], 5, fill=fg)
            else: center(d, (x, cy - cell / 2, x + 127, cy + cell / 2), ch, f, fg)
    for i, (tx, p, sub) in enumerate(H):
        x, y = (i % 4) * 512, 1024 + (i // 4) * 128; bg, fg = PAL[p]; d.rectangle([x, y, x + 511, y + 127], fill=bg); d.rectangle([x, y + 116, x + 511, y + 127], fill=mix(bg, fg, .75))
        if i % 2: d.ellipse([x + 16, y + 16, x + 104, y + 104], fill=fg); d.regular_polygon((x + 60, y + 60, 26), 5 if i % 4 == 1 else 4, fill=bg); x0 = x + 112
        else: x0 = x + 14
        path = SMILEY if all(ord(c) < 128 for c in tx) else NOTO
        center(d, (x0, y + 6, x + 500, y + 84), tx, fit(d, tx, path, x + 490 - x0, 66), fg); center(d, (x0, y + 84, x + 500, y + 114), sub, font(NOTO, 22), mix(fg, bg, .15))
    r = random.Random(77)
    for i in range(16):      # 方海报：几何构成的原创图案
        x, y = (i % 8) * 256, 1536 + (i // 8) * 256; bg, fg = PAL[[0, 4, 7, 9, 5, 8, 3, 1, 10, 12, 11, 13, 2, 6, 10, 12][i]]; sub = Image.new("RGB", (256, 256), bg); q = ImageDraw.Draw(sub); k = i % 8; ac = PAL[(i * 5 + 3) % 10][0]
        if k == 0: q.ellipse([40, 30, 216, 206], fill=fg); q.ellipse([76, 66, 180, 170], fill=ac); center(q, (0, 206, 256, 252), "SUMMER", font(SMILEY, 42), fg)
        if k == 1: [q.polygon([(128 + 120 * math.cos(a * math.pi / 8), 118 + 120 * math.sin(a * math.pi / 8)), (128, 118), (128 + 120 * math.cos((a + 1) * math.pi / 8), 118 + 120 * math.sin((a + 1) * math.pi / 8))], fill=fg) for a in range(0, 16, 2)]; q.ellipse([78, 68, 178, 168], fill=ac); center(q, (0, 66, 256, 168), "SALE", font(SMILEY, 44), (255, 255, 255))
        if k == 2: [q.rectangle([i2 * 32, 0, i2 * 32 + 15, 256], fill=mix(bg, fg, .5)) for i2 in range(8)]; q.polygon([(80, 90), (176, 90), (128, 226)], fill=(224, 164, 96)); q.ellipse([70, 34, 186, 124], fill=(255, 250, 244)); q.ellipse([112, 16, 146, 50], fill=(226, 44, 66))
        if k == 3: q.rectangle([24, 24, 232, 160], fill=fg); q.regular_polygon((128, 92, 52), 5, fill=ac); center(q, (0, 168, 256, 246), "LIVE", font(SMILEY, 64), fg)
        if k == 4: q.ellipse([30, 20, 226, 216], fill=fg); q.ellipse([80, 10, 260, 190], fill=bg); [q.regular_polygon((150 + a * 30, 70 + a * a * 22, 14), 4, fill=fg) for a in range(3)]; center(q, (0, 206, 256, 252), "NIGHT", font(SMILEY, 40), fg)
        if k == 5: [q.ellipse([r.randint(0, 220), r.randint(0, 180)] * 1 + [0, 0], fill=fg) if 0 else None for _ in range(1)]; [q.ellipse([40 + a * 60, 60 + (a % 2) * 50, 100 + a * 60, 120 + (a % 2) * 50], fill=[fg, ac, fg][a]) for a in range(3)]; center(q, (0, 190, 256, 250), "BUBBLE", font(SMILEY, 48), fg)
        if k == 6: q.rectangle([0, 0, 256, 128], fill=fg); q.ellipse([68, 48, 188, 168], fill=ac); center(q, (0, 160, 256, 250), "営業中", font(NOTO, 64), fg)
        if k == 7: [q.polygon([(0, a * 64), (256, a * 64 - 90), (256, a * 64 - 58), (0, a * 64 + 32)], fill=mix(bg, fg, .8)) for a in range(6)]; q.rectangle([30, 90, 226, 170], fill=bg); center(q, (30, 90, 226, 170), "SHIBUYA", font(SMILEY, 46), fg)
        im.paste(sub, (x, y))
    return im


if __name__ == "__main__":
    fs = [paver, herring, asphalt, whitetile, brickwall, concrete, wood, kawara, gravel, grass, stonewall, stucco, lambda: win_home(0), lambda: win_office(0), lambda: shop(21), shutter, metal, cafe, mosaic, shoji]
    sheet = Image.new("RGB", (512 * 5, 512 * 4))
    for i, f in enumerate(fs): sheet.paste(f().resize((512, 512), Image.LANCZOS), ((i % 5) * 512, (i // 5) * 512))
    s2 = signs()
    sheet.save(OUT + "ce_surf.webp", quality=92, method=6); s2.save(OUT + "ce_signs.webp", quality=92, method=6)
    sheet.resize((1280, 1024)).save(PV + "ce_tex_surf.jpg", quality=88); s2.resize((1024, 1024), Image.LANCZOS).save(PV + "ce_tex_signs.jpg", quality=88)
    print(os.path.getsize(OUT + "ce_surf.webp"), os.path.getsize(OUT + "ce_signs.webp"))
