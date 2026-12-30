"""地图标记图集：一张 512×320、每格 64 像素，白色剪影 + 透明底，颜色在画的时候给。
小地图和世界地图的所有标记、按钮图标都从这一张取，一次绘制画完。
用法：python -X utf8 _tasks/worldmap/bake_icons.py [--check] [--look <目录>]
格子的顺序和 scripts/worldmap/map_types.gd 的 ICONS 一致，--check 会核对。"""
import math, os, re, sys
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "ui", "map", "map_icons.png")
CELL, COLS, K = 64, 8, 8
S = CELL * K
NAMES = ["circle", "ring", "diamond", "square", "tri", "pin", "arrow", "glow",
         "quest", "flag", "skull", "claw", "bag", "talk", "portal", "leaf",
         "exit", "bolt", "user", "chest", "vault", "sword", "cross", "chevron",
         "plus", "minus", "focus", "close", "eye", "trash", "check", "sense",
         "map", "gem", "home", "crown", "jar", "star", "lock", "target"]


class Pad:
    """0~1 的坐标，四边各留 5 像素：缩小取样时不会沾到隔壁格"""
    def __init__(self):
        self.im = Image.new("L", (S, S), 0)
        self.d = ImageDraw.Draw(self.im)

    @staticmethod
    def p(x, y):
        m = 5.0 / CELL
        return ((m + x * (1 - 2 * m)) * S, (m + y * (1 - 2 * m)) * S)

    @staticmethod
    def l(v):
        return v * (1 - 10.0 / CELL) * S

    def poly(self, pts, on=255, r=0.0):
        """r > 0：角磨圆（先画小一圈，再描同宽的圆边）"""
        q = [self.p(*a) for a in pts]
        self.d.polygon(q, fill=on)
        if r > 0:
            w = self.l(r)
            self.d.line(q + [q[0], q[1]], fill=on, width=int(w * 2), joint="curve")
            for a in q:
                self.d.ellipse([a[0] - w, a[1] - w, a[0] + w, a[1] + w], fill=on)

    def disc(self, x, y, r, on=255):
        c, w = self.p(x, y), self.l(r)
        self.d.ellipse([c[0] - w, c[1] - w, c[0] + w, c[1] + w], fill=on)

    def oval(self, x, y, rx, ry, on=255):
        c = self.p(x, y)
        self.d.ellipse([c[0] - self.l(rx), c[1] - self.l(ry), c[0] + self.l(rx), c[1] + self.l(ry)], fill=on)

    def ring(self, x, y, r, w):
        self.disc(x, y, r)
        self.disc(x, y, r - w, 0)

    def line(self, pts, w, on=255):
        q = [self.p(*a) for a in pts]
        t = self.l(w)
        self.d.line(q, fill=on, width=int(t), joint="curve")
        for a in q:
            self.d.ellipse([a[0] - t / 2, a[1] - t / 2, a[0] + t / 2, a[1] + t / 2], fill=on)

    def arc(self, x, y, r, a0, a1, w, on=255):
        n = 48
        self.line([(x + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), y + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)], w, on)

    def box(self, x0, y0, x1, y1, r, on=255):
        a, b = self.p(x0, y0), self.p(x1, y1)
        self.d.rounded_rectangle([a[0], a[1], b[0], b[1]], self.l(r), fill=on)


def star(n, ro, ri, cy=0.5):
    return [(0.5 + (ro if i % 2 == 0 else ri) * math.sin(math.pi * i / n), cy - (ro if i % 2 == 0 else ri) * math.cos(math.pi * i / n)) for i in range(n * 2)]


def paint(n, g):
    if n == "circle": g.disc(.5, .5, .5)
    elif n == "ring": g.ring(.5, .5, .5, .1)
    elif n == "diamond": g.poly([(.5, .07), (.93, .5), (.5, .93), (.07, .5)], r=.06)
    elif n == "square": g.box(.04, .04, .96, .96, .24)
    elif n == "tri": g.poly([(.5, .12), (.9, .82), (.1, .82)], r=.07)
    elif n == "pin":
        g.disc(.5, .37, .37)
        g.poly([(.209, .598), (.791, .598), (.5, .97)])      # 圆的切点，肩膀上不留折角
    elif n == "arrow": g.poly([(.5, .05), (.88, .9), (.5, .7), (.12, .9)], r=.05)
    elif n == "glow":
        g.disc(.5, .5, .3)
        g.im = g.im.filter(ImageFilter.GaussianBlur(S * .085))
    elif n == "quest":
        g.poly([(.41, .1), (.59, .1), (.55, .6), (.45, .6)], r=.05)
        g.disc(.5, .84, .1)
    elif n == "flag":
        g.line([(.24, .08), (.24, .94)], .1)
        g.poly([(.3, .14), (.86, .14), (.7, .36), (.86, .58), (.3, .58)], r=.03)
    elif n == "skull":
        g.oval(.5, .42, .4, .36)
        g.box(.28, .6, .72, .92, .08)
        g.disc(.34, .45, .1, 0); g.disc(.66, .45, .1, 0)
        g.poly([(.5, .57), (.56, .68), (.44, .68)], 0)
        for x in (.41, .59): g.line([(x, .8), (x, .93)], .045, 0)
    elif n == "claw":
        for i, x in enumerate((.24, .5, .76)):
            t = .04 if i == 1 else .13
            g.poly([(x + .11, t), (x + .07, .55), (x - .13, .94 - t * .6), (x - .06, .5)], r=.025)
    elif n == "bag":
        g.arc(.5, .33, .19, 180, 360, .08)
        g.box(.12, .33, .88, .93, .14)
        g.arc(.5, .48, .17, 10, 170, .07, 0)
    elif n == "talk":
        g.box(.05, .1, .95, .72, .2)
        g.poly([(.26, .66), (.5, .66), (.27, .93)], r=.02)
        for x in (.29, .5, .71): g.disc(x, .41, .065, 0)
    elif n == "portal":
        g.oval(.5, .5, .36, .48); g.oval(.5, .5, .25, .37, 0)
        g.oval(.5, .5, .15, .25)
    elif n == "leaf":
        g.poly([(.9, .08), (.93, .5), (.72, .82), (.4, .86), (.2, .64), (.24, .34), (.5, .13)], r=.03)
        g.line([(.74, .27), (.34, .7)], .06, 0)
        g.line([(.32, .72), (.1, .93)], .09)
    elif n == "exit":
        g.box(.08, .06, .6, .94, .1); g.box(.2, .18, .6, .82, .03, 0)
        g.poly([(.66, .27), (.95, .5), (.66, .73)], r=.02)
        g.line([(.36, .5), (.72, .5)], .13)
    elif n == "bolt": g.poly([(.6, .04), (.17, .56), (.46, .56), (.38, .96), (.83, .4), (.54, .4)], r=.02)
    elif n == "user":
        g.disc(.5, .28, .21)
        g.d.pieslice([*g.p(.1, .54), *g.p(.9, 1.34)], 180, 360, fill=255)
    elif n == "chest":
        g.box(.06, .16, .94, .88, .14)
        g.box(.0, .45, 1., .53, 0, 0)
        g.box(.4, .38, .6, .64, .05, 0); g.box(.45, .43, .55, .59, .03)
    elif n == "vault":
        g.box(.06, .06, .94, .86, .12); g.box(.16, .82, .32, .96, .03); g.box(.68, .82, .84, .96, .03)
        g.disc(.5, .46, .27, 0); g.disc(.5, .46, .18)
        for a in range(0, 180, 60): g.line([(.5 - .25 * math.cos(math.radians(a)), .46 - .25 * math.sin(math.radians(a))), (.5 + .25 * math.cos(math.radians(a)), .46 + .25 * math.sin(math.radians(a)))], .05)
    elif n == "sword":
        g.poly([(.94, .06), (.9, .28), (.44, .7), (.3, .56), (.72, .1)], r=.01)
        g.line([(.2, .5), (.5, .8)], .1); g.line([(.32, .68), (.12, .88)], .11)
    elif n == "cross":
        g.box(.4, .06, .6, .94, .05); g.box(.16, .26, .84, .45, .05)
    elif n == "chevron": g.line([(.32, .16), (.66, .5), (.32, .84)], .15)
    elif n == "plus": g.line([(.5, .14), (.5, .86)], .15); g.line([(.14, .5), (.86, .5)], .15)
    elif n == "minus": g.line([(.14, .5), (.86, .5)], .15)
    elif n == "focus":
        g.ring(.5, .5, .34, .09); g.disc(.5, .5, .12)
        for dx, dy in ((0, -1), (0, 1), (1, 0), (-1, 0)): g.line([(.5 + dx * .32, .5 + dy * .32), (.5 + dx * .46, .5 + dy * .46)], .09)
    elif n == "close": g.line([(.18, .18), (.82, .82)], .15); g.line([(.82, .18), (.18, .82)], .15)
    elif n == "eye":
        g.poly([(.02, .5), (.18, .3), (.36, .2), (.64, .2), (.82, .3), (.98, .5), (.82, .7), (.64, .8), (.36, .8), (.18, .7)], r=.01)
        g.disc(.5, .5, .2, 0); g.disc(.5, .5, .11)
    elif n == "trash":
        g.box(.1, .16, .9, .28, .05); g.box(.36, .05, .64, .2, .05)
        g.poly([(.2, .36), (.8, .36), (.75, .92), (.25, .92)], r=.03)
        for x in (.4, .6): g.line([(x, .46), (x, .82)], .06, 0)
    elif n == "check": g.line([(.12, .54), (.4, .8), (.88, .22)], .17)
    elif n == "sense":
        g.disc(.5, .5, .13)
        for r in (.27, .44):
            for a in (-52, 128): g.arc(.5, .5, r, a, a + 104, .075)
    elif n == "map":
        g.poly([(.04, .2), (.34, .08), (.34, .82), (.04, .94)], r=.01)
        g.poly([(.4, .08), (.6, .18), (.6, .92), (.4, .82)], r=.01)
        g.poly([(.66, .18), (.96, .06), (.96, .8), (.66, .92)], r=.01)
    elif n == "gem":
        g.poly([(.26, .12), (.74, .12), (.96, .38), (.5, .92), (.04, .38)], r=.02)
        g.line([(.06, .38), (.94, .38)], .05, 0); g.line([(.34, .39), (.5, .86), (.66, .39)], .045, 0)
    elif n == "home":
        g.poly([(.5, .08), (.94, .48), (.06, .48)], r=.04); g.box(.18, .44, .82, .92, .06); g.box(.41, .6, .59, .93, .03, 0)
    elif n == "crown":
        g.poly([(.1, .74), (.05, .26), (.3, .48), (.5, .14), (.7, .48), (.95, .26), (.9, .74)], r=.03); g.box(.09, .8, .91, .92, .04)
    elif n == "jar":
        g.box(.3, .06, .7, .2, .05); g.poly([(.35, .2), (.65, .2), (.86, .46), (.8, .76), (.64, .93), (.36, .93), (.2, .76), (.14, .46)], r=.02)
        g.line([(.18, .5), (.82, .5)], .055, 0)
    elif n == "star": g.poly(star(5, .47, .21, .53), r=.03)
    elif n == "lock":
        g.arc(.5, .4, .22, 180, 360, .1); g.line([(.28, .4), (.28, .5)], .1); g.line([(.72, .4), (.72, .5)], .1)
        g.box(.14, .46, .86, .94, .1); g.disc(.5, .7, .09, 0)
    elif n == "target": g.ring(.5, .5, .46, .1); g.ring(.5, .5, .24, .24)
    else: raise SystemExit("没有画法：" + n)


def sheet():
    out = Image.new("LA", (COLS * CELL, math.ceil(len(NAMES) / COLS) * CELL), (255, 0))
    for i, n in enumerate(NAMES):
        g = Pad()
        paint(n, g)
        a = g.im.resize((CELL, CELL), Image.BOX)
        out.paste(Image.merge("LA", (Image.new("L", a.size, 255), a)), (i % COLS * CELL, i // COLS * CELL))
    return out


def main():
    im = sheet()
    if "--look" in sys.argv:
        d = sys.argv[sys.argv.index("--look") + 1]
        big = Image.new("RGB", (im.width * 2, im.height * 2 + 60), (28, 36, 49))
        up = im.resize((im.width * 2, im.height * 2), Image.LANCZOS)
        big.paste(up.getchannel("L"), (0, 0), up.getchannel("A"))
        for i in range(len(NAMES)):                      # 底下一排：实际用到的 18 像素
            c = im.crop((i % COLS * CELL, i // COLS * CELL, i % COLS * CELL + CELL, i // COLS * CELL + CELL)).resize((18, 18), Image.LANCZOS)
            big.paste(c.getchannel("L"), (8 + i * 25, im.height * 2 + 20), c.getchannel("A"))
        big.save(os.path.join(d, "map_icons.jpg"), quality=92)
    if "--check" in sys.argv:
        src = open(os.path.join(ROOT, "scripts", "worldmap", "map_types.gd"), encoding="utf-8").read()
        names = re.findall(r'"(\w+)"', re.search(r"const ICONS[^=]*= \[([^\]]*)\]", src).group(1))
        ok = names == NAMES and os.path.exists(OUT) and Image.open(OUT).convert("LA").tobytes() == im.tobytes()
        print("图集", "一致" if ok else "对不上（图或 map_types.gd 的 ICONS 顺序变了）")
        sys.exit(0 if ok else 1)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    im.save(OUT, optimize=True)
    print("写好", OUT, im.size, os.path.getsize(OUT))


main()
