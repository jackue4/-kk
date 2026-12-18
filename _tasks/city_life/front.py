"""CL-01 · 沿街店面 + 窗户贴图（给 shaders/city/city_front.gdshaderinc 用）。
   16 层，每层 1024×512：0~11 = 12 种店面（一间店 7.8 米宽、踢脚到雨棚下沿），12~13 = 墙上的窗（每层 4×2 格，共 16 种），14 = 横向带窗 8 种，15 = 幕墙一格 8 种。
   A = 玻璃 / 店里那部分（跟着天色变、夜里会亮），0 = 窗框、墙、门这些实物。
   输出 cl_front.webp（4096×2048，桌面）和 cl_front_s.webp（2048×1024，手机）。里面摆的东西取自迷你资源图鉴的渲染图。
   用法：PYTHONUTF8=1 python _tasks/city_life/front.py"""
import random, sys
from lib import *
W, H = 1024, 512; Q = 2
C = lambda h: tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


class Pane:
    """一层：rgb 图 + 玻璃遮罩"""
    def __init__(s, bg, w=W, h=H): s.w, s.h = w, h; s.im = Image.new("RGB", (w * Q, h * Q), bg); s.m = Image.new("L", (w * Q, h * Q), 0); s.r()
    def r(s): s.d = ImageDraw.Draw(s.im, "RGBA"); s.g = ImageDraw.Draw(s.m)
    def box(s, x, y, w, h, c, glass=None, rad=0):
        k = [x * Q, y * Q, (x + w) * Q - 1, (y + h) * Q - 1]; s.d.rounded_rectangle(k, rad * Q, fill=c)
        if glass is not None: s.g.rounded_rectangle(k, rad * Q, fill=int(glass * 255))
    def vgrad(s, x, y, w, h, c1, c2, glass=1.0): s.im.paste(grad(int(w * Q), int(h * Q), c1, c2), (int(x * Q), int(y * Q))); s.g.rectangle([x * Q, y * Q, (x + w) * Q - 1, (y + h) * Q - 1], fill=int(glass * 255))
    def pic(s, n, x, y, h=None, w=None, k=None, glass=None, flip=False):
        """底边中点放在 (x, y)"""
        b = None
        for c in ([k] if k else ["07", "05", "01", "02", "03"]):
            if any(q[1] == n and q[3] == c for q in items()): b = pic(n, c); break
        assert b is not None, n
        b = scaled(b, h=h * Q) if h else scaled(b, w=w * Q); b = b.transpose(Image.FLIP_LEFT_RIGHT) if flip else b; p = (int(x * Q - b.width / 2), int(y * Q - b.height)); s.im.paste(b, p, b)
        if glass is not None: s.m.paste(Image.new("L", b.size, int(glass * 255)), p, b.getchannel("A"))
    def text(s, x, y, t, sz, c, f=FB, sw=0, sc=(255, 255, 255), an="mm"): s.d.text((x * Q, y * Q), t, font=font(f, sz * Q), fill=c, stroke_width=int(sw * Q), stroke_fill=sc, anchor=an)
    def line(s, p, w, c): s.d.line([(a * Q, b * Q) for a, b in p], fill=c, width=max(1, int(w * Q)), joint="curve")
    def poly(s, p, c, glass=None):
        p = [(a * Q, b * Q) for a, b in p]; s.d.polygon(p, fill=c)
        if glass is not None: s.g.polygon(p, fill=int(glass * 255))
    def oval(s, x, y, rx, ry, c): s.d.ellipse([(x - rx) * Q, (y - ry) * Q, (x + rx) * Q, (y + ry) * Q], fill=c)
    def shine(s, x, y, w, h, n=2, a=46):
        """画出来的玻璃斜光：几条平涂的浅带"""
        o = Image.new("RGBA", (int(w * Q), int(h * Q))); d = ImageDraw.Draw(o)
        for i in range(n): u = (.18 + .5 * i) * w * Q; b = (26 if i == 0 else 10) * Q; t = h * .42 * Q; d.polygon([(u + t, 0), (u + t + b, 0), (u + b - t * .2, h * Q), (u - t * .2, h * Q)], fill=(255, 255, 255, a)); d.polygon([(u + t + b * 1.4, 0), (u + t + b * 1.7, 0), (u + b * 1.7 - t * .2, h * Q), (u + b * 1.4 - t * .2, h * Q)], fill=(255, 255, 255, a))
        s.im.paste(o, (int(x * Q), int(y * Q)), o)
    def out(s): r, g, b = s.im.resize((s.w, s.h), Image.LANCZOS).split(); return Image.merge("RGBA", (r, g, b, s.m.resize((s.w, s.h), Image.LANCZOS).point(lambda v: 51 + v * 204 // 255)))      # A 最低留 0.2：导入时全透明的像素会丢颜色，着色器里再拉回来


def shelf(p, x, y, w, rows, dy, names, r, hh, board=C("e8dcc8"), lip=C("c9b48e")):
    for j in range(rows):
        yy = y + (j + 1) * dy; u = x + 8
        while u < x + w - 18:
            n = names[r.randrange(len(names))]
            if isinstance(n, str): ww = hh * 1.05; p.pic(n, u + ww / 2, yy, w=hh * r.uniform(.85, 1.1)); u += ww * 1.02
            else: ww = r.uniform(.22, .5) * hh; h2 = hh * r.uniform(.6, 1); p.box(u, yy - h2, ww, h2, n, rad=2); p.box(u + 1, yy - h2 * .62, ww - 2, h2 * .24, (255, 255, 255, 200)); u += ww + 3
        p.box(x, yy, w, 6, board); p.box(x, yy + 6, w, 3, lip)


def frame(p, col, posts, t=12, base=40, bc=None, top=10):
    for x in posts: p.box(x - t / 2, 0, t, H, col, 0); p.box(x - t / 2, 0, 3, H, tuple(min(255, v + 34) for v in col), 0)
    p.box(0, 0, W, top, col, 0)
    if base: p.box(0, H - base, W, base, bc or col, 0); p.box(0, H - base, W, 4, tuple(min(255, v + 40) for v in (bc or col)), 0)


def poster(p, x, y, w, h, bg, t, n=None, tc=(255, 255, 255), ts=18):
    p.box(x - 3, y - 3, w + 6, h + 6, (255, 255, 255), 0); p.vgrad(x, y, w, h, bg, tuple(min(255, int(v * .6 + 110)) for v in bg), 0)
    if n: p.pic(n, x + w / 2, y + h - 4, h=h * .62, glass=0)
    p.text(x + w / 2, y + ts * .9, t, ts, tc, sw=2, sc=tuple(int(v * .5) for v in bg))


def door(p, x, w, col, y0=40, sign=None, glass=C("bfe6f2")):
    """双开玻璃门"""
    p.box(x, y0, w, H - y0, col, 0)
    for k in range(2): a = x + 8 + k * (w - 8) / 2; b = w / 2 - 12; p.vgrad(a, y0 + 8, b, H - y0 - 60, tuple(min(255, v + 18) for v in glass), glass); p.box(a, H - 46, b, 36, tuple(int(v * .86) for v in col), 0)
    p.shine(x + 8, y0 + 8, w - 16, H - y0 - 60, 1); p.box(x + w / 2 - 12, 250, 5, 90, (245, 245, 245), 0); p.box(x + w / 2 + 7, 250, 5, 90, (245, 245, 245), 0)
    if sign: p.box(x + w / 2 - 34, 170, 68, 26, (255, 255, 255), 0, 6); p.text(x + w / 2, 183, sign, 16, (220, 60, 70))


def konbini():
    r = random.Random(1); p = Pane(C("f4fbff")); p.vgrad(0, 0, W, H, C("ffffff"), C("e2f2f4"))
    for x in range(20, W, 120): p.box(x, 14, 84, 10, (255, 255, 255)); p.box(x, 24, 84, 3, C("d6eef6"))
    goods = [C("ff6b6b"), C("ffd24d"), C("4dc3ff"), C("7ddc7a"), C("ff9fd0"), C("ffffff"), C("ff9a4d"), C("9d8cff"), "面包", "牛角包", "汉堡"]
    shelf(p, 20, 120, 330, 4, 84, goods, r, 56); shelf(p, 690, 120, 320, 4, 84, goods, r, 56); p.box(0, 92, 350, 18, C("19a35b")); p.box(690, 92, 334, 18, C("19a35b"))
    p.vgrad(350, 60, 60, 420, C("fffbe8"), C("ffe9bf")); p.vgrad(632, 60, 58, 420, C("fffbe8"), C("ffe9bf"))
    for x in (0, 690): p.shine(x, 10, 334, 420, 2, 52)
    door(p, 412, 216, C("e9eef2"), 34, "ひらく"); frame(p, C("dfe7ec"), [4, 206, 406, 634, 828, 1020], 10, 46, C("b9c6d0"))
    for x, c, t, n in ((44, C("ff5a5a"), "おにぎり", "饺子"), (248, C("ffb327"), "肉まん", "汤圆"), (706, C("2f9be8"), "アイス", "荧藻冻"), (880, C("ee5f9c"), "新発売", "草莓蛋糕")): poster(p, x, 300, 104, 130, c, t, n)
    for i, c in enumerate((C("ff7a2f"), C("ffffff"), C("19a35b"))): p.box(0, 8 + i * 8, W, 8, c, 0)
    return p


def cafe():
    r = random.Random(2); p = Pane(C("6b4530")); p.vgrad(0, 0, W, H, C("ffe9c2"), C("f2b877")); wd, wl = C("6b4530"), C("8a5c3e")
    p.box(30, 150, 620, 8, C("b27a4e")); shelf(p, 40, 88, 300, 1, 62, [C("fdf6e6"), C("d98f5a"), C("7fae8a"), "多肉盆栽", "葱翠盆栽"], r, 44)
    p.box(700, 110, 250, 150, C("3f5148"), None, 6); p.box(700, 110, 250, 6, C("b27a4e"))
    for i, t in enumerate(("本日のコーヒー", "カフェラテ 480", "いちごケーキ 620", "ホットサンド")): p.text(825, 136 + i * 32, t, 19, C("fdf6e6"), FM)
    for x in (120, 300, 480, 620): p.line([(x, 0), (x, 70)], 3, C("5b4636")); p.poly([(x - 30, 96), (x - 14, 66), (x + 14, 66), (x + 30, 96)], C("2f5d57")); p.oval(x, 100, 13, 10, (255, 250, 220))
    p.box(20, 330, 640, 14, C("b27a4e")); p.box(20, 344, 640, 120, C("9a6846"))
    for x, n, h in ((90, "草莓蛋糕", 84), (196, "彩虹草莓千层", 92), (300, "浆果松饼", 76), (404, "阳光青提舒芙蕾", 82), (506, "西瓜沙棘慕斯", 84), (606, "牛角包", 58)): p.box(x - 42, 324, 84, 8, (255, 255, 255)); p.pic(n, x, 326, h=h)
    p.pic("栗子", 180, 470, h=200, k="01"); p.pic("甜圈兔仙 月魄", 452, 470, h=200, k="01") if any(q[1] == "甜圈兔仙 月魄" for q in items()) else None
    p.shine(16, 10, 660, 450, 3, 40); frame(p, wd, [6, 232, 452, 676, 960, 1018], 14, 66, C("5a3826"), 14); door(p, 684, 272, wl, 270 - 250, "OPEN", C("ffdca0"))
    for x in range(30, 660, 70): p.box(x, 462, 50, 34, C("70482f"), 0, 3)
    p.pic("白色花盆", 985, 505, w=50, glass=0); return p


def ramen():
    r = random.Random(3); p = Pane(C("5b2a22")); p.vgrad(0, 0, W, H, C("ffdf9c"), C("f09a4a")); wd = C("7a3b2a")
    p.box(0, 330, W, 130, C("a65a36")); p.box(0, 322, W, 12, C("d89a5a"))
    for x in range(70, W, 120): p.pic("荧菇炖汤", x, 326, w=70); p.box(x - 5, 236, 10, 22, (255, 255, 255, 120))
    for x, n in ((150, "章鱼厨"), (430, "恶霸屠夫"), (880, "喵萌厨")): p.pic(n, x, 330, h=160)
    for i, t in enumerate(("醤油", "味噌", "塩", "豚骨", "餃子", "炒飯", "替玉")): x = 560 + i * 42; p.box(x, 110, 34, 96, C("fff6df"), None, 2); [p.text(x + 17, 136 + k * 38, ch, 24, C("a32b22")) for k, ch in enumerate(t)]
    frame(p, wd, [6, 256, 512, 768, 1018], 16, 70, C("5b2a22"), 12)
    for x0 in (14, 520):
        for x in range(x0, x0 + 244, 22): p.box(x, 360, 5, 90, wd, 0)
        p.box(x0, 400, 244, 5, wd, 0)
    for k in range(6): x = 30 + k * 163; p.poly([(x, 12), (x + 157, 12), (x + 153, 112 + 5 * (k % 2)), (x + 4, 114)], C("c8322c"), 0); p.text(x + 78, 66, "らーめん麺屋"[k], 58, C("fff3d6"), FB)
    p.box(0, 8, W, 8, C("e0b070"), 0); p.box(770, 120, 240, 330, C("8f4630"), 0)
    for k in range(2): p.vgrad(780 + k * 114, 130, 106, 230, C("ffe2a6"), C("ffc070")); [p.box(780 + k * 114 + i * 26, 130, 4, 230, C("8f4630"), 0) for i in range(5)]
    for x in (262, 764): p.pic("新春灯笼", x, 250, h=124, glass=.8)
    return p


def bakery():
    r = random.Random(4); p = Pane(C("fff4e0")); p.vgrad(0, 0, W, H, C("fff3d6"), C("ffd59a")); wh = C("fff7ea")
    for j, y in enumerate((214, 322, 424)):
        p.box(16, y, 640, 10, C("d8a468")); p.box(16, y + 10, 640, 5, C("b98246"))
        for i in range(6): x = 70 + i * 106; n = ["面包", "牛角包", "星光面包", "葡萄干吐司", "浆果松饼", "日光番茄佛卡夏"][(i + j * 2) % 6]; p.box(x - 46, y - 14, 92, 16, C("c98d4e"), None, 5); [p.pic(n, x + dx, y - 6 - dy, w=52) for dx, dy in ((-20, 0), (20, 0), (0, 22))]
    p.box(690, 100, 320, 60, C("a8643a"), None, 8); p.text(940, 130, "パン", 40, C("fff4e0")); p.pic("爱尔琳", 945, 440, h=250, k="01"); p.box(690, 330, 320, 130, C("f0c88e")); p.box(690, 322, 320, 10, C("b98246"))
    p.shine(16, 60, 640, 400, 3, 44); frame(p, wh, [6, 226, 446, 664, 1018], 16, 54, C("e6b98a"), 10); door(p, 676, 180, C("f2d4a8"), 70, "営業中", C("ffe7b8"))
    for i in range(16): p.poly([(i * 64, 0), (i * 64 + 64, 0), (i * 64 + 64, 52), (i * 64, 52)], C("ef7f5c") if i % 2 else C("fffaf0"), 0); p.oval(i * 64 + 32, 52, 32, 18, C("ef7f5c") if i % 2 else C("fffaf0")); p.g.ellipse([i * 64 * Q, 34 * Q, (i * 64 + 64) * Q, 70 * Q], fill=0)
    return p


def florist():
    r = random.Random(5); p = Pane(C("e9f6ea")); p.vgrad(0, 0, W, H, C("f4fff2"), C("cfeccb")); cs = [C("ff8fb4"), C("ffd05a"), C("ffffff"), C("c79bff"), C("ff7a6b"), C("8fd0ff"), C("ffb98a")]
    for j, (y, n) in enumerate(((190, 9), (308, 8), (440, 7))):
        p.box(10, y, 700 if j < 2 else W - 10, 10, C("c99f6a"))
        for i in range(n if j < 2 else 10):
            x = 56 + i * (700 / n if j < 2 else 102); c = cs[(i * 3 + j) % 7]; hh = 30 + 6 * j; p.poly([(x - 24, y - hh), (x + 24, y - hh), (x + 18, y), (x - 18, y)], [C("9fb8c4"), C("e7e2d8"), C("6f9fb0")][(i + j) % 3])
            for k in range(15): a, b = r.uniform(-34, 34), r.uniform(-50, -2); p.oval(x + a, y - hh + b + 2, 13, 10, C("5fae62") if k < 6 else C("7cc56f"))
            for k in range(13): a, b = r.uniform(-32, 32), r.uniform(-56, -8); p.oval(x + a, y - hh + b, 9, 9, c); p.oval(x + a, y - hh + b, 4, 4, tuple(int(v * .5 + 127) for v in c))
    for x in (120, 360, 600):
        p.line([(x, 0), (x, 40)], 2, C("7a6a52")); [p.oval(x + r.uniform(-44, 44), 52 + r.uniform(-14, 36), 16, 13, C("58a65c") if k % 2 else C("84c873")) for k in range(16)]
    p.shine(16, 10, 690, 440, 3, 40); frame(p, C("3f7a5a"), [6, 240, 476, 712, 1018], 14, 40, C("35664c"), 12); door(p, 726, 170, C("4b8c68"), 30, "花", C("d8f2dc")); p.pic("向日葵" if any(q[1] == "向日葵" for q in items()) else "油菜花", 960, 440, h=170, glass=0); return p


def arcade():
    r = random.Random(6); p = Pane(C("2a1c58")); p.vgrad(0, 0, W, H, C("5a36b8"), C("2c1c6a"))
    for i in range(40): star(p.d, r.uniform(0, W) * Q, r.uniform(0, 300) * Q, r.uniform(5, 14) * Q, [C("ff77c8"), C("6fe9ff"), C("ffe36b")][i % 3] + (210,), 4, .3)
    toys = ["兔叽", "小卷", "小麦", "圆泡团", "团子", "小黑猫", "迷你汪", "小球豹"]
    for k in range(5):
        x = 24 + k * 138 + (190 if k > 2 else 0); c = [C("ff5fa8"), C("33c6ee"), C("ffc93c"), C("7be07a"), C("ff8a4a")][k]; p.box(x, 100, 126, 370, c, None, 10); p.vgrad(x + 10, 150, 106, 170, C("fff6ff"), C("cfe4ff")); p.box(x + 8, 108, 110, 34, (255, 255, 255), None, 8); p.text(x + 63, 125, "UFO", 26, c, FI)
        for i in range(7): p.pic(toys[(i + k * 3) % 8], x + 26 + (i % 4) * 25, 320 - (i // 4) * 34, w=42)
        p.line([(x + 63, 150), (x + 63, 196)], 4, C("8a94b0")); p.poly([(x + 45, 214), (x + 63, 192), (x + 81, 214), (x + 70, 204), (x + 56, 204)], C("8a94b0")); p.box(x + 16, 336, 94, 26, (40, 30, 70), None, 5); p.oval(x + 40, 349, 8, 8, C("ff5f5f")); p.box(x + 34, 386, 60, 50, (40, 30, 70), None, 5)
    p.shine(10, 90, 420, 380, 2, 34); p.shine(630, 90, 380, 380, 2, 34); door(p, 442, 186, C("ff6fb5"), 84, None, C("a893ff")); frame(p, C("ff6fb5"), [5, 436, 634, 1019], 12, 36, C("35208a"), 8)
    p.box(0, 8, W, 66, C("1c1246"), 0); l = label("GAME CENTER", font(FI, 108), (255, 236, 110), 8, (255, 70, 160), None, .12); p.im.paste(l, (int(W * Q / 2 - l.width / 2), 14), l); [p.oval(x, y, 5, 5, C("fff7c0")) for x in range(16, W, 34) for y in (16, 66)]; return p


def books():
    r = random.Random(7); p = Pane(C("efe6d6")); p.vgrad(0, 0, W, H, C("fff6e0"), C("f0d4a4")); cs = [C("e2584d"), C("f0a53c"), C("4f94c9"), C("58a877"), C("f6efe0"), C("8a6bb8"), C("e88aa8"), C("3f5d86")]
    for j in range(4):
        y = 120 + j * 88; u = 22.0
        while u < 690: w = r.uniform(9, 22); h = r.uniform(50, 72); c = cs[r.randrange(8)]; p.box(u, y + 72 - h, w, h, c, None, 1); p.box(u + 2, y + 80 - h, w - 4, 6, (255, 255, 255, 170)); u += w + 1.5
        p.box(14, y + 72, 690, 9, C("a5764a"))
    for k, (n, c, t) in enumerate((("凌美琪", C("3c7be0"), "蒼空"), ("花小楼", C("e0486a"), "花詠"), ("龙小宝", C("f0a020"), "龍の子"), ("星璃", C("7a56c8"), "星屑"))): x = 40 + k * 168; p.box(x - 5, 285, 130, 180, (255, 255, 255)); p.vgrad(x, 290, 120, 170, c, tuple(int(v * .5 + 127) for v in c)); p.pic(n, x + 60, 458, h=130, k="01"); p.text(x + 60, 312, t, 28, (255, 255, 255), sw=3, sc=tuple(int(v * .5) for v in c))
    p.shine(16, 12, 690, 450, 3, 42); frame(p, C("2f5d57"), [6, 240, 476, 712, 1018], 14, 44, C("284f4a"), 14); door(p, 726, 284, C("3a6f67"), 30, "本", C("ffeecb")); p.box(0, 14, 712, 70, C("2f5d57"), 0); p.text(356, 50, "新刊・まんが・文具", 40, C("fff3d6")); return p


def cloth():
    r = random.Random(8); p = Pane(C("ffffff")); p.vgrad(0, 0, W, H, C("ffffff"), C("ffe6ec")); p.box(16, 420, 690, 50, C("f6c6d2"))
    for x in range(40, 700, 110): p.oval(x, 18, 16, 8, C("fff3c0")); p.poly([(x - 14, 22), (x + 14, 22), (x + 52, 300), (x - 52, 300)], (255, 246, 210, 70))
    for k, n in enumerate(("瓦莲娜", "机能风套", "艾菲莉", "冬季暖风套", "白天鹅 奥杰塔")): x = 80 + k * 140; p.box(x - 46, 410, 92, 18, (255, 255, 255)); p.pic(n, x, 414, h=270, k="01")
    for x in (730, 900): p.line([(x, 170), (x + 110, 170)], 5, C("b9a07a")); [p.poly([(x + 6 + i * 17, 176), (x + 22 + i * 17, 176), (x + 25 + i * 17, 290), (x + 2 + i * 17, 290)], [C("ff9fb4"), C("8fc5ee"), C("ffd980"), C("ffffff"), C("a8d8a8"), C("c7a8ee")][(i + x) % 6]) for i in range(6)]
    p.shine(16, 10, 690, 460, 3, 46); frame(p, C("f7f3ee"), [5, 360, 712, 1019], 10, 40, C("d9cfc4"), 8); door(p, 748, 200, C("efe7dc"), 30, "SALE", C("ffe9ee")); l = label("HANA MODE", font(FI, 80), (235, 80, 120), 0); p.im.paste(l, (40, 60), l); return p


def mural(t, n, c1, c2, seed):
    """拉下来的卷帘门，上面画着涂鸦"""
    r = random.Random(seed); p = Pane(C("c9cfd8")); im = grad(W * Q, H * Q, c1, c2, 30).convert("RGB"); d = ImageDraw.Draw(im, "RGBA")
    for i in range(14): x, y, a = r.uniform(0, W), r.uniform(0, H), r.uniform(20, 90); d.ellipse([(x - a) * Q, (y - a) * Q, (x + a) * Q, (y + a) * Q], fill=(255, 255, 255, r.randint(30, 90)))
    for i in range(10): star(d, r.uniform(0, W) * Q, r.uniform(0, H) * Q, r.uniform(14, 40) * Q, (255, 240, 120, 230), 5, .45, r.random())
    b = sticker(scaled(pic(n, "01"), h=640 * Q), 12); im.paste(b, (int(740 * Q - b.width / 2), 40 * Q), b); l = label(t, fit(FI, t, 600 * Q, 260 * Q), (255, 255, 255), 22, (40, 30, 80), (18, (255, 90, 150)), .16); im.paste(l, (40 * Q, int(H * Q * .5 - l.height / 2)), l)
    p.im.paste(im.crop((0, 0, W * Q, (H - 26) * Q)), (0, 0)); p.r()
    for y in range(0, H - 26, 16): p.box(0, y, W, 4, (255, 255, 255, 50)); p.box(0, y + 11, W, 5, (30, 30, 60, 66))
    p.box(0, H - 26, W, 26, C("8d96a6")); p.box(W / 2 - 40, H - 20, 80, 10, C("5f6878"), None, 4)
    for x in (0, W - 14): p.box(x, 0, 14, H, C("9aa3b2"))
    return p


def toys():
    r = random.Random(10); p = Pane(C("ffeef4")); p.vgrad(0, 0, W, H, C("fffaf0"), C("ffd9e6")); names = ["熊不醒", "兔叽", "小奶狗", "小猫", "企鹅", "小麦", "花生", "忍忍蛙", "仓鼠", "小咩团", "绵羊", "爱心宝宝", "熊猫", "小狐狸"]
    for j, y in enumerate((196, 314, 446)):
        p.box(14, y, 690, 10, C("ffb3c9")); p.box(14, y + 10, 690, 4, C("e88aa8"))
        for i in range(8): n = names[(i * 3 + j * 5) % 14]; p.pic(n, 60 + i * 86, y, h=78 if j < 2 else 92, k="05")
    for i in range(6): x = 760 + (i % 3) * 84; y = 110 + i // 3 * 70; p.line([(x, y + 30), (x + 10, 420)], 2, C("c9a0b4")); p.oval(x, y, 32, 38, [C("ff7a9a"), C("6cc8f4"), C("ffd257"), C("9fdc8a"), C("c59bf0"), C("ff9d5c")][i]); p.oval(x - 10, y - 14, 8, 11, (255, 255, 255, 150))
    p.shine(16, 10, 690, 450, 3, 44); frame(p, C("ff8fb0"), [6, 240, 476, 712, 1018], 14, 42, C("f07a9e"), 12); door(p, 738, 250, C("ffb0c8"), 190 - 150, "おもちゃ", C("fff0f6"))
    for i in range(26): x = i * 40 + 4; p.poly([(x, 10), (x + 34, 10), (x + 17, 48)], [C("ff6f91"), C("ffd257"), C("6cc8f4"), C("9fdc8a")][i % 4], 0)
    return p


def drug():
    r = random.Random(11); p = Pane(C("ffffff")); p.vgrad(0, 0, W, H, C("ffffff"), C("e6f5ff")); g = [C("ff6f91"), C("54c3f0"), C("ffd24a"), C("7ad08a"), C("ffffff"), C("ff9c4a"), C("b594f0"), C("3fa0e0")]
    shelf(p, 14, 108, 500, 4, 88, g, r, 64, C("ffffff"), C("c9d6de")); shelf(p, 734, 108, 276, 4, 88, g, r, 64, C("ffffff"), C("c9d6de"))
    for x, y, t, c in ((50, 150, "半額", C("e8352e")), (270, 240, "ポイント5倍", C("f08a00")), (770, 160, "特価", C("e8352e")), (860, 330, "SALE", C("e8352e"))): w = font(FB, 30).getlength(t) + 24; p.box(x, y, w, 44, C("ffe94a"), None, 4); p.text(x + w / 2, y + 22, t, 30, c)
    p.shine(16, 10, 490, 450, 2, 46); door(p, 524, 200, C("e8f2f8"), 40, "くすり"); frame(p, C("2f8fd8"), [5, 260, 518, 730, 1019], 12, 44, C("2778b8"), 10); p.box(0, 10, W, 70, C("ffe94a"), 0); p.text(W / 2, 46, "ドラッグ ほしぞら  毎日お買得!", 46, C("e8352e"), sw=3); return p


def fruit():
    r = random.Random(12); p = Pane(C("e8f4da")); p.vgrad(0, 0, W, H, C("fff8e2"), C("e2eec4")); fr = ["丰硕西瓜", "丰硕番茄", "丰硕玉米", "丰硕胡萝卜", "丰硕草莓", "丰硕葡萄", "丰硕南瓜", "菠萝", "甜菜", "花椰菜", "桃花木果实", "丰硕青瓜"]
    for j, y in enumerate((236, 352, 480)):
        for i in range(6):
            x = 12 + i * 168; n = fr[(i + j * 5) % 12]; p.box(x, y - 34, 160, 40, C("c8935a"), 0, 3); p.box(x, y - 34, 160, 6, C("e2b47c"), 0); p.box(x, y - 14, 160, 4, C("a87440"), 0)
            for k in range(9): p.pic(n, x + 22 + (k % 5) * 29 + (14 if k > 4 else 0), y - 26 - (26 if k > 4 else 0), w=46, glass=.4)
            p.box(x + 56, y - 30, 48, 24, (255, 255, 255), 0, 2); p.text(x + 80, y - 18, "¥%d" % (r.randint(9, 40) * 10), 17, C("d8332b"))
    p.pic("大山", 92, 200, h=130, k="05"); p.pic("农业商人", 932, 200, h=130, k="05") if any(q[1] == "农业商人" for q in items()) else None
    for i in range(13): p.poly([(i * 80, 0), (i * 80 + 80, 0), (i * 80 + 80, 62), (i * 80, 62)], C("3fa35c") if i % 2 else C("fdfdf2"), 0); p.oval(i * 80 + 40, 62, 40, 16, C("3fa35c") if i % 2 else C("fdfdf2")); p.g.ellipse([i * 80 * Q, 46 * Q, (i * 80 + 80) * Q, 78 * Q], fill=0)
    p.text(W / 2, 32, "やおや みどり", 46, C("2c6b3c"), sw=5); return p


# ---------- 窗 ----------
SKY1, SKY2 = C("bfe0ec"), C("8fc0da")
def glasspane(p, x, y, w, h, k=0): p.vgrad(x, y, w, h, [SKY1, C("cbe6ee"), C("b2d8e8"), C("d2eaf2")][k % 4], [SKY2, C("9cc8dc"), C("80b4d4"), C("a4d0e0")][k % 4])
def curtain(p, x, y, w, h, c, side, f=.42):
    """拉开一半的窗帘：平涂 + 褶"""
    ww = w * f; a = x if side < 0 else x + w - ww; p.box(a, y, ww, h, c, .55); d = tuple(int(v * .86) for v in c)
    for i in range(1, 5): p.box(a + ww * i / 5, y, 3, h, d, .55)


def homewin(i):
    """墙上的窗 256×256：外圈是窗套，里面一种一个样"""
    r = random.Random(100 + i); p = Pane([C("f4f1ea"), C("e6e9ee"), C("f7f7f5"), C("5b5f6c")][i % 4], 256, 256); fr = [C("ffffff"), C("ffffff"), C("7a5a44"), C("474c58")][i % 4]; x0, y0, w, h = 16, 16, 224, 206; glasspane(p, x0, y0, w, h, i)
    cc = [C("fff3dc"), C("ffd5dd"), C("cfe6c8"), C("d6ddf6"), C("ffe2a8"), C("ffffff"), C("f4b8a8"), C("bfe0ea")][i % 8]; m = i % 16
    inner = C("ffe6bd") if m in (2, 5, 9, 12) else C("86a6c4")
    if m in (2, 5, 9, 12): p.vgrad(x0, y0, w, h, C("fff0d2"), C("f6cf98"))
    if m == 0: curtain(p, x0, y0, w, h, cc, -1); curtain(p, x0, y0, w, h, cc, 1); p.pic("葱翠盆栽", 128, 222, h=64)
    elif m == 1: [p.box(x0, y0 + k * 13, w, 8, C("f8fafc"), .5) for k in range(9)]; p.pic("小猫", 180, 222, h=74, k="05")
    elif m == 2: p.box(40, 90, 176, 6, C("b98a5a")); [p.box(50 + k * 18, 90 - hh, 13, hh, c) for k, (hh, c) in enumerate(zip((34, 40, 30, 38, 44, 32, 36, 28), [C("e2584d"), C("4f94c9"), C("58a877"), C("f0a53c")] * 2))]; p.pic("台灯", 186, 222, h=80); p.pic("雏" if 0 else "多肉盆栽", 80, 222, h=56)
    elif m == 3: curtain(p, x0, y0, w, h, cc, 1, .5); p.pic("熊不醒", 74, 222, h=62, k="05")
    elif m == 4: p.box(x0, y0, w, 88, C("fff7e6"), .5); [p.box(x0, y0 + 84 - k * 22, w, 3, C("e6d6b8"), .5) for k in range(4)]; p.pic("蓝色花盆", 70, 222, h=44); p.pic("芦荟", 70, 190, h=50)
    elif m == 5: p.pic("悬" if 0 else "简约吊灯", 128, 76, h=60); p.pic("乔治", 128, 236, h=130, k="01"); curtain(p, x0, y0, w, h, cc, -1, .26)
    elif m == 6: curtain(p, x0, y0, w, h, cc, -1, .5); curtain(p, x0, y0, w, h, cc, 1, .5)
    elif m == 7: [p.oval(x0 + r.uniform(0, w), y0 + 10 + r.uniform(0, 26), 15, 13, C("5fb163") if k % 2 else C("86cc74")) for k in range(22)]; p.pic("雀莺", 190, 222, h=52, k="05")
    elif m == 8: p.box(40, 150, 90, 70, C("ffd257"), 0, 4); p.text(85, 184, "空室", 32, C("d8332b")); curtain(p, x0, y0, w, h, C("e8ecf2"), 1, .3)
    elif m == 9: p.pic("米豆", 92, 236, h=132, k="01"); p.pic("麦芽" if 0 else "仓鼠", 186, 222, h=56, k="05")
    elif m == 10: [p.box(x0 + k * 15, y0, 9, h, C("f4f6f8"), .5) for k in range(7)]
    elif m == 11: curtain(p, x0, y0, w, h, cc, -1, .34); curtain(p, x0, y0, w, h, cc, 1, .34); p.pic("小黑猫", 128, 222, h=50, k="05")
    elif m == 12: p.box(30, 120, 60, 80, C("ffffff"), 0); p.pic("凯莉", 60, 198, h=72, k="01"); p.pic("立" if 0 else "简约立体灯", 190, 222, h=96); curtain(p, x0, y0, w, h, cc, 1, .22)
    elif m == 13: p.box(x0, y0, w, 120, C("fafafa"), .5); [p.box(x0, y0 + 10 + k * 14, w, 2, C("d8dde6"), .5) for k in range(8)]
    elif m == 14: p.pic("红色花盆", 66, 222, h=40); p.pic("生菜", 66, 190, h=40); p.pic("蓝色花盆", 128, 222, h=40); p.pic("芦荟", 128, 190, h=46); p.pic("白色花盆", 190, 222, h=40); p.pic("葱翠盆栽", 190, 192, h=52)
    else: curtain(p, x0, y0, w, h, C("ffe08a"), -1, .38); p.oval(180, 70, 26, 26, (255, 255, 255, 190))
    p.shine(x0, y0, w, h, 1, 58); t = 9
    for a in ((x0 - 2, y0 - 2, w + 4, t), (x0 - 2, y0 + h - t, w + 4, t), (x0 - 2, y0, t, h), (x0 + w - t + 2, y0, t, h)): p.box(*a, fr, 0)
    if i % 4 in (0, 2): p.box(124, y0, 8, h, fr, 0)
    elif i % 4 == 1: p.box(x0, 100, w, 7, fr, 0)
    else: p.box(124, y0, 7, h, fr, 0)
    p.box(4, 226, 248, 16, tuple(min(255, v + 10) for v in fr), 0); p.box(4, 240, 248, 8, (90, 90, 110, 110), 0)
    if i in (3, 7, 12): [p.oval(22 + k * 13, 222 + r.uniform(-9, 5), 11, 10, C("5aa85e") if k % 2 else C("7cc56f")) for k in range(17)]; [p.oval(26 + k * 19, 216 + r.uniform(-8, 6), 6, 6, [C("ff8fb4"), C("ffffff"), C("ffd05a")][(k + i) % 3]) for k in range(12)]
    return p


def bandwin(i):
    """横向带窗的一格（四边不带框，能一格接一格）"""
    r = random.Random(200 + i); p = Pane(SKY2, 256, 256); glasspane(p, 0, 0, 256, 256, i); p.box(0, 0, 256, 20, C("e8f4fa"), .8); [p.box(20 + k * 90, 8, 56, 6, (255, 255, 250)) for k in range(3)]
    desk = lambda x, y: (p.box(x, y, 96, 7, C("e9d6b4")), p.box(x + 6, y + 7, 6, 60, C("8fa0b4")), p.box(x + 84, y + 7, 6, 60, C("8fa0b4")), p.box(x + 28, y - 34, 44, 30, C("4a5a78"), None, 3), p.box(x + 31, y - 31, 38, 24, C("a8e6f4")))
    if i == 0: desk(18, 196); desk(138, 196)
    elif i == 1: [p.box(0, 20 + k * 12, 256, 7, C("f4f7fa"), .5) for k in range(10)]
    elif i == 2: [p.box(k * 16, 0, 10, 256, C("f1f4f8"), .5) for k in range(8)]; p.pic("葱翠盆栽", 200, 254, h=96)
    elif i == 3: p.pic("葱翠盆栽", 50, 254, h=110); desk(120, 198)
    elif i == 4: [p.box(0, 20 + k * 12, 256, 7, C("f4f7fa"), .5) for k in range(5)]; p.pic("小猫", 150, 254, h=70, k="05")
    elif i == 5: p.box(0, 150, 256, 5, C("c8b08a")); [p.box(8 + k * 22, 150 - 40 - (k * 7) % 16, 16, 40 + (k * 7) % 16, [C("e2584d"), C("4f94c9"), C("f0d070"), C("58a877")][k % 4]) for k in range(11)]
    elif i == 6: p.pic("助教彼得", 96, 270, h=170, k="01"); desk(140, 200)
    else: curtain(p, 0, 0, 256, 256, C("e6f0f4"), -1, .5)
    p.shine(0, 0, 256, 256, 1, 54); return p


def towerwin(i):
    """幕墙一格：上沿一条灯、里面淡淡的陈设"""
    p = Pane(SKY2, 256, 256); a, b = [(C("c4e2ee"), C("93bfd8")), (C("d2eaf2"), C("a6cde0")), (C("b6d8e8"), C("86b4d2")), (C("c8e4ee"), C("98c4da"))][i % 4]; p.vgrad(0, 0, 256, 256, a, b); p.box(0, 0, 256, 16, C("dcEFf8"), .9)
    for k in range(2): p.box(26 + k * 122, 24, 82, 7, (255, 255, 248))
    if i % 4 == 1: [p.box(0, 34 + k * 13, 256, 8, C("eef5fa"), .5) for k in range(6 + i)]
    if i % 4 == 2: p.box(20, 190, 100, 66, C("a3c3d4"), None, 4); p.box(150, 210, 80, 46, C("accbd9"), None, 4)
    if i % 4 == 3: p.box(60, 168, 60, 88, C("8fb2c8"), None, 20); p.oval(90, 152, 22, 24, C("8fb2c8"))
    if i == 6: p.pic("葱翠盆栽", 190, 256, h=90)
    p.shine(0, 0, 256, 256, 1, 66); return p


def main():
    F = [konbini, cafe, ramen, bakery, florist, arcade, books, cloth, lambda: mural("YUME", "诺娃", C("ff6fa8"), C("6a5cf0"), 3), toys, drug, fruit]; sheet = Image.new("RGBA", (W * 4, H * 4))
    for i, f in enumerate(F): sheet.paste(f().out(), (i % 4 * W, i // 4 * H)); print(i, end=" ", flush=True)
    for i in range(16): sheet.paste(homewin(i).out(), ((i // 8) * W + i % 4 * 256, 3 * H + i // 4 % 2 * 256))
    for k, f in ((2, bandwin), (3, towerwin)):
        for i in range(8): sheet.paste(f(i).out(), (k * W + i % 4 * 256, 3 * H + i // 4 * 256))
    sheet.save(TEX + "cl_front.webp", quality=86, alpha_quality=80, exact=True, method=6); s = sheet.resize((2048, 1024), Image.LANCZOS); s.save(TEX + "cl_front_s.webp", quality=86, alpha_quality=80, exact=True, method=6)
    sheet.convert("RGB").resize((2048, 1024), Image.LANCZOS).save(ROOT + "/_shots/preview/_cl_front.jpg", quality=86); print({f: os.path.getsize(TEX + f) // 1024 for f in ("cl_front.webp", "cl_front_s.webp")}, "KB")


if __name__ == "__main__": main()
