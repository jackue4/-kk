"""HR 招牌图集第二页（DESIGN.md §3 同版式）→ content/map_shibuya/textures/hr_sign2.png（PC 4096² RGBA）+ hr_sign2_s.png（手机 2048²）+ _tasks/city_hero/sign_atlas2.json。
   用法：python _tasks/city_hero/tex_sign2.py [--only=wide,big,…] [--preview]
   第二页管「密」：多租户竖招牌（一根 6~8 家）、赤提灯、卡拉 OK / 游戏厅霓虹、药妆黄红价签、不动产窗贴、テナント募集、诊所、金券、手机修理、拉面牛丼可丽饼、伸出招牌的方块面。
   层号：烘焙侧用 102（发光）/ 103（不发光）指到这一页（shaders/city_hero/hr_bldg.gdshaderinc 的 sign2_tex），格子公式、json 结构同第一页。
   画布 / 字体 / 小图标 / 组装全借 tex_sign.py（import，不改它）；店名全部自编，启动时查：和第一页源码里出现过的名字不撞、本页不重名。"""
import os, sys, json, math, importlib.util
import numpy as np, cv2
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
_sp = importlib.util.spec_from_file_location("hr_tex_sign", HERE + "/tex_sign.py"); T = importlib.util.module_from_spec(_sp); _sp.loader.exec_module(T)
M, A, SS, N, BL, TAU = T.M, T.A, T.SS, T.N, T.BL, math.tau
hx, mx, seed, smooth = M.hx, M.mx, M.seed, M.smooth
ROOT, TEX, PREV = T.ROOT, T.TEX, T.PREV
OUT = TEX + "hr_sign2.png"; OUT_S = TEX + "hr_sign2_s.png"; JS = HERE + "/sign_atlas2.json"
CAT, NIGHT, cells = T.CAT, T.NIGHT, T.cells
lightbox, edge, pill, burst, scallop, stripes, poly_r = T.lightbox, T.edge, T.pill, T.burst, T.scallop, T.stripes, T.poly_r
REG = {c: [] for c in CAT}
BRANDS = []          # 本页所有店名 / 租户名（查重用）
def sign(cat, name, kind, bg="#ffffff", brands=()):
    def f(fn): REG[cat].append((name, kind, fn, bg)); BRANDS.extend(brands); return fn
    return f


# ================================================================ 小件
def neon(a, x, y, txt, size, f, col, an="mm", w=None, v=False, fit=False, tr=0.0, core=.55):
    """霓虹灯管字：白芯 + 同色管 + 两圈半透明光晕"""
    a.t(x, y, txt, size, f, mx(col, "#ffffff", core), an, tr=tr, w=w, v=v, fit=fit, st=[(max(1.5, size * .035), col), (size * .05, hx(col, .38)), (size * .07, hx(col, .14))])
def ptag(a, x, y, w, h, item, price, bg="#fff100", hd="#e60012", pc="#e60012", small="税込"):
    """药妆店价签：红头白字品名 + 黄底红色大价钱"""
    a.rect(x, y, w, h, bg); a.rect(x, y, w, h * .3, hd); a.t(x + w / 2, y + h * .15, item, h * .2, "B", "#ffffff", w=w - 10)
    a.t(x + w / 2 - w * .06, y + h * .64, price, h * .44, "BSB", pc, w=w * .74); a.t(x + w - 6, y + h - 6, small, h * .11, "B", pc, "rb")
    a.frame(x, y, w, h, 1.5, mx(bg, "#000000", .3))
def plan(a, x, y, w, h, col, bg):
    """户型图：外框 + 几道隔墙 + 门的弧"""
    a.rect(x, y, w, h, bg); a.frame(x, y, w, h, max(2, w * .03), col); lw = max(1.5, w * .018)
    a.rect(x + w * .55, y, lw, h * .55, col); a.rect(x, y + h * .55, w * .75, lw, col); a.rect(x + w * .3, y + h * .55, lw, h * .45, col)
    a.arc(x + w * .55, y + h * .55, w * .14, 180, 270, lw * .7, col); a.rect(x + w * .62, y + h * .18, w * .3, h * .22, hx(col, .18))
def lantern_poly(cx, y0, y1, r):
    """提灯轮廓：上下收口的桶形"""
    P = []
    for t in np.linspace(0, 1, 40):
        yy = y0 + (y1 - y0) * t; ww = r * (.80 + .20 * math.sin(math.pi * t) ** .6); P.append((cx + ww, yy))
    return P + [(2 * cx - u, v) for u, v in reversed(P)]
def tenants(a, rows, style, frame="#6a6c72"):
    """多租户竖招牌：一根上下叠 6~8 家（每家一块横排小灯箱：楼层块 + 业种 + 店名）"""
    VW, VH = 256, 1024; n = len(rows); h = VH / n
    for i, (fl, cat, nm, bg, fg) in enumerate(rows):
        y = i * h; f = "BSB" if nm.isascii() else "B"
        if style == 0:      # 左楼层块，右上业种，右下店名
            a.rect(4, y + 3, VW - 8, h - 6, bg); a.rect(4, y + 3, 50, h - 6, mx(bg, "#000000", .35) if bg != "#ffffff" else fg)
            a.t(29, y + h / 2, fl, 30, "BSC", "#ffffff", w=42); a.t(64, y + h * .27, cat, 21, "B", mx(fg, bg, .25), "lm", w=176)
            a.t(151, y + h * .64, nm, 44, f, fg, w=166, fit=len(nm) > 4)
        elif style == 1:    # 黑底霓虹：楼层圆标 + 店名
            a.rect(4, y + 3, VW - 8, h - 6, "#0c0c12"); a.rr(10, y + 9, VW - 20, h - 18, 8, None, 2, hx(bg, .7))
            a.ell(38, y + h * .3, 20, 20, bg); a.t(38, y + h * .3, fl, 20, "BSB", "#0c0c12"); a.t(66, y + h * .3, cat, 20, "B", mx(bg, "#ffffff", .5), "lm", w=170)
            neon(a, 128, y + h * .68, nm, 40, f, bg, w=212, fit=len(nm) > 4)
        else:               # 白底诊所楼：上色条 + 楼层 + 科目 + 名字
            a.rect(4, y + 3, VW - 8, h - 6, "#fbfcfd"); a.rect(4, y + 3, VW - 8, 14, bg); a.t(14, y + h * .44, fl, 28, "BSB", bg, "lm")
            a.t(66, y + h * .44, cat, 24, "B", "#3a3f48", "lm", w=176); a.t(128, y + h * .76, nm, 34, f, fg, w=226, fit=len(nm) > 5)
    lightbox(a, frame, 6)
def chochin_row(a, x0, x1, y, r, col, txt=None):
    k = int((x1 - x0) // (r * 2.6)); xs = np.linspace(x0 + r, x1 - r, max(1, k))
    for i, x in enumerate(xs):
        a.rect(x - r * .4, y - r * 1.25, r * .8, r * .22, "#1a1a1a"); a.ell(x, y, r, r * 1.1, col); a.rect(x - r * .4, y + r * 1.03, r * .8, r * .22, "#1a1a1a")
        for q in (-.55, 0, .55): a.arc(x, y + q * r, r * .98 * math.sqrt(1 - q * q * .7), 0, 180, 1.2, hx("#000000", .25), r * .12)
        if txt: a.t(x, y + r * .05, txt[i % len(txt)], r * 1.05, "B", "#1a1a1a")
def ic_eye(a, x, y, r, c, iris):
    a.poly(smooth([(x - r, y), (x, y - r * .62), (x + r, y), (x, y + r * .62)], 8), c); a.ell(x, y, r * .42, r * .42, iris); a.ell(x, y, r * .18, r * .18, "#101418"); a.ell(x - r * .12, y - r * .14, r * .08, r * .08, "#ffffff")
def ic_tooth(a, x, y, r, c): M.ic_tooth(a, x, y, r, c)
def ic_camera(a, x, y, r, c, lens):
    a.rr(x - r, y - r * .55, r * 2, r * 1.3, r * .18, c); a.rr(x - r * .45, y - r * .78, r * .7, r * .3, r * .08, c); a.ell(x, y + r * .1, r * .5, r * .5, lens); a.ring(x, y + r * .1, r * .5, r * .1, mx(c, "#ffffff", .4)); a.ell(x + r * .7, y - r * .3, r * .1, r * .1, "#ffd24a")
def ic_wrench(a, x, y, r, c, bg):
    a.line([(x - r * .7, y + r * .7), (x + r * .35, y - r * .35)], r * .26, c); a.ell(x + r * .5, y - r * .5, r * .38, r * .38, c); a.rect(x + r * .42, y - r * .95, r * .2, r * .45, bg)
def ic_paw(a, x, y, r, c):
    a.ell(x, y + r * .3, r * .5, r * .42, c)
    for u, v in ((-.62, -.18), (-.24, -.6), (.24, -.6), (.62, -.18)): a.ell(x + u * r, y + v * r, r * .2, r * .25, c)
def ic_donut(a, x, y, r, dough, icing, sp):
    a.ell(x, y, r, r * .9, dough); a.blob([(x + r * .92 * math.cos(t) * (1 + .06 * math.sin(5 * t)), y + r * .82 * math.sin(t) - r * .05) for t in np.linspace(0, TAU, 14, endpoint=False)], icing, 4)
    a.ell(x, y - r * .05, r * .26, r * .22, "#fff8f0"); g = seed("donut%d" % int(x))
    for i in range(14):
        t = g.uniform(0, TAU); d = g.uniform(.45, .8); xx, yy = x + r * d * math.cos(t), y + r * d * .85 * math.sin(t) - r * .05; a.line([(xx - r * .05, yy), (xx + r * .05, yy + r * .03)], r * .05, sp[i % len(sp)])
def ic_bear(a, x, y, r, c, face):
    a.ell(x - r * .62, y - r * .62, r * .32, r * .32, c); a.ell(x + r * .62, y - r * .62, r * .32, r * .32, c); a.ell(x, y, r * .85, r * .78, c)
    a.ell(x, y + r * .25, r * .38, r * .3, face); a.ell(x, y + r * .14, r * .12, r * .09, "#1a1a1a"); a.ell(x - r * .32, y - r * .12, r * .08, r * .08, "#1a1a1a"); a.ell(x + r * .32, y - r * .12, r * .08, r * .08, "#1a1a1a")
def ic_ticket(a, x, y, r, c, bg):
    a.rr(x - r, y - r * .55, r * 2, r * 1.1, r * .12, c); a.ell(x - r, y, r * .2, r * .2, bg); a.ell(x + r, y, r * .2, r * .2, bg)
    for i in range(5): a.rect(x + r * .38, y - r * .45 + i * r * .2, r * .05, r * .1, bg)
def ic_lipstick(a, x, y, r, case, bullet):
    a.rr(x - r * .32, y - r * .05, r * .64, r * 1.05, r * .06, case); a.rect(x - r * .26, y - r * .28, r * .52, r * .26, "#d8d8dc"); a.poly([(x - r * .22, y - r * .28), (x - r * .22, y - r * .82), (x + r * .22, y - r), (x + r * .22, y - r * .28)], bullet)
def ic_moon(a, x, y, r, c, bg): a.ell(x, y, r, r, c); a.ell(x + r * .42, y - r * .25, r * .85, r * .85, bg)
def ic_skewer(a, x, y, r, meat, stick):
    a.line([(x - r, y + r), (x + r, y - r)], r * .08, stick)
    for k in (-.45, 0, .45): a.ell(x + k * r, y - k * r, r * .3, r * .26, meat); a.ell(x + k * r - r * .08, y - k * r - r * .08, r * .1, r * .07, mx(meat, "#ffffff", .4))
def ic_gyoza(a, x, y, r, c, ln):
    """焼き餃子三个并排：月牙形皮 + 上沿褶子 + 底下焦黄"""
    for k, (dx, dy, s_) in enumerate(((-.42, -.32, .6), (.42, -.32, .6), (0, .28, .66))):
        cx, cy, rr = x + dx * r, y + dy * r, r * s_
        P = [(cx + rr * math.cos(t), cy - rr * .62 * math.sin(t)) for t in np.linspace(0, math.pi, 24)] + [(cx - rr * .9, cy + rr * .22), (cx + rr * .9, cy + rr * .22)][::-1]
        a.poly([(cx + (u - cx) * 1.08, cy + (v - cy) * 1.1) for u, v in P], "#7a4a1a"); a.poly(P, c); a.poly([(cx - rr * .95, cy + rr * .02), (cx + rr * .95, cy + rr * .02), (cx + rr * .88, cy + rr * .24), (cx - rr * .88, cy + rr * .24)], "#c87a2a")
        for q in range(5): t = math.pi * (.18 + q * .16); a.line([(cx + rr * .86 * math.cos(t), cy - rr * .55 * math.sin(t)), (cx + rr * .62 * math.cos(t), cy - rr * .30 * math.sin(t))], rr * .07, ln)
def ic_cup2(a, x, y, r, c, sl):
    a.poly([(x - r * .62, y - r * .6), (x + r * .62, y - r * .6), (x + r * .45, y + r * .85), (x - r * .45, y + r * .85)], c); a.rect(x - r * .58, y - r * .18, r * 1.12, r * .42, sl); a.rr(x - r * .72, y - r * .82, r * 1.44, r * .26, r * .08, c)
def ic_curry(a, x, y, r):
    a.ell(x, y + r * .18, r, r * .6, "#d8d4cc"); a.ell(x, y + r * .1, r, r * .6, "#ffffff"); a.ell(x, y + r * .1, r * .82, r * .46, "#efe9de")
    a.ell(x - r * .34, y - r * .02, r * .44, r * .32, "#fffdf6"); a.ell(x - r * .42, y - r * .1, r * .16, r * .08, "#ffffff")
    a.blob([(x - r * .02, y - r * .22), (x + r * .55, y - r * .28), (x + r * .8, y + r * .1), (x + r * .55, y + r * .48), (x - r * .1, y + r * .5), (x - r * .2, y + r * .18)], "#a8561a", 6)
    for u, v, c in ((.3, .02, "#e89a3a"), (.52, .2, "#f2c27a"), (.18, .3, "#e89a3a"), (.6, -.06, "#7a3a10")): a.rr(x + u * r - r * .08, y + v * r - r * .07, r * .16, r * .13, r * .04, c)
    a.ell(x - r * .62, y + r * .26, r * .1, r * .05, "#e8304a")
def ic_sneaker(a, x, y, r, up, sole, acc):
    a.poly(smooth([(x + u * r, y + v * r) for u, v in ((-1, .25), (-.95, -.4), (-.6, -.6), (-.25, -.55), (.1, -.25), (.6, -.12), (1, .05), (1.05, .28))], 8), up)
    a.rr(x - r * 1.04, y + r * .2, r * 2.12, r * .3, r * .14, sole); a.rect(x - r * 1.0, y + r * .3, r * 2.04, r * .05, acc)
    a.curve([(x - r * .7, y - r * .05), (x - r * .1, y - r * .1), (x + r * .5, y + r * .12)], r * .09, acc)
    for i in range(4): a.line([(x - r * (.5 - i * .14), y - r * (.48 - i * .07)), (x - r * (.34 - i * .14), y - r * (.3 - i * .06))], r * .05, "#ffffff")
def ic_can(a, x, y, w, h, body, top, label):
    a.rr(x, y + h * .06, w, h * .88, w * .1, body); a.ell(x + w / 2, y + h * .07, w / 2, h * .045, top); a.ell(x + w / 2, y + h * .93, w / 2, h * .045, mx(body, "#000000", .3))
    a.rect(x + w * .08, y + h * .1, w * .1, h * .8, hx("#ffffff", .35)); a.rect(x, y + h * .3, w, h * .4, label)


# ================================================================ wide 横招牌 1024×256（32 格）
W, H = 1024, 256

@sign("wide", "くすりのコハル", "drug", "#fff100", ["コハル"])
def _(a):
    a.rect(0, 0, W, H, "#fff100"); a.rect(0, 0, W, 46, "#e60012"); a.t(330, 23, "医薬品 ・ 化粧品 ・ 日用品 ・ 食品", 28, "B", "#ffffff", tr=.12, w=600)
    a.t(36, 92, "くすりの", 46, "B", "#e60012", "lm", tr=.05); a.t(30, 176, "コハル", 132, "B", "#e60012", "lm", w=410, fit=True, st=[(5, "#ffffff"), (3, "#a8000c")])
    for i, (it, pr) in enumerate((("ティッシュ5箱", "¥198"), ("目薬", "¥498"), ("洗たく洗剤", "¥258"))): ptag(a, 476 + i * 182, 58, 170, 180, it, pr)
    a.rect(0, 46, 8, H - 46, "#e60012"); lightbox(a, "#d8d8d8")

@sign("wide", "牛めし たけまる", "gyudon", "#f39800", ["たけまる"])
def _(a):
    a.rect(0, 0, W, H, ["#f7a21b", "#ec8a00"]); a.rect(0, 0, 250, H, "#1e1a16"); a.ell(125, 118, 82, 82, "#ec8a00"); a.t(125, 118, "牛", 110, "B", "#ffffff")
    a.t(125, 222, "since 1987", 22, "BSB", "#ec8a00", tr=.1)
    a.t(282, 74, "牛めし", 50, "B", "#1e1a16", "lm", tr=.12); a.t(278, 168, "たけまる", 130, "B", "#ffffff", "lm", w=430, fit=True, st=[(5, "#7a3a00")])
    a.rr(744, 28, 252, 200, 12, "#ffffff"); a.t(870, 66, "牛めし 並", 32, "B", "#1e1a16"); a.t(870, 124, "¥420", 66, "BSB", "#e8380d"); a.rect(764, 160, 212, 2, "#e0c8a0"); a.t(870, 196, "24時間営業", 30, "B", "#1e1a16"); lightbox(a)

@sign("wide", "中華そば 天つき", "ramen", "#fbf8f2", ["天つき"])
def _(a):
    a.rect(0, 0, W, H, ["#fdfbf6", "#efe8da"]); M.raimon(a, 0, 6, W, 26, "#c8161d"); M.raimon(a, 0, 224, W, 26, "#c8161d")
    a.ell(120, 128, 84, 84, "#c8161d"); a.t(120, 128, "中華そば", 40, "B", "#ffffff", v=True, w=150)
    a.t(236, 128, "天つき", 150, "SB", "#141414", "lm", tr=.08, w=420, fit=True, rough=.35)
    a.rect(704, 52, 3, 152, "#c8161d"); [a.t(850, 76 + i * 52, t, 38, "B", c, w=260) for i, (t, c) in enumerate((("醤油 ¥850", "#141414"), ("塩 ¥850", "#141414"), ("大盛無料", "#c8161d")))]
    M.wear(a, 21, .03); edge(a, 1.06, .7)

@sign("wide", "金券ショップ チケットミナト", "ticket", "#0b4ea2", ["チケットミナト"])
def _(a):
    a.rect(0, 0, W, H, ["#1060c0", "#0a3f8a"]); ic_ticket(a, 118, 128, 86, "#ffd200", "#0e52a8"); a.t(98, 128, "券", 64, "B", "#0a3f8a")
    a.t(236, 68, "金券ショップ", 44, "B", "#ffd200", "lm", tr=.14); a.t(232, 160, "チケットミナト", 104, "B", "#ffffff", "lm", w=520, fit=True)
    a.rr(782, 30, 214, 196, 10, "#e60012"); a.t(889, 70, "新幹線・航空券", 26, "B", "#ffffff", w=196); a.t(889, 124, "高価買取", 50, "B", "#fff35a", w=196); a.t(889, 182, "株主優待券", 30, "B", "#ffffff", w=196)
    a.t(236, 226, "TICKET MINATO ・ 年中無休 10:00–20:00", 24, "BSB", "#a8c8ff", "lm", tr=.06); lightbox(a)

@sign("wide", "コミック&ネット ほしぞら", "net_cafe", "#0c1638", ["ほしぞら"])
def _(a):
    a.rect(0, 0, W, H, ["#16204a", "#0a1030"]); g = seed("hoshizora")
    for i in range(46): M.spark(a, g.uniform(8, W - 8), g.uniform(8, H - 8), g.uniform(2, 7), hx("#ffffff", g.uniform(.3, .9)))
    ic_moon(a, 116, 120, 74, "#ffd84a", "#121a40"); M.star(a, 150, 150, 18, "#ffd84a")
    a.t(226, 66, "COMIC & NET CAFE", 34, "BSB", "#8ad8ff", "lm", tr=.18); a.t(222, 158, "ほしぞら", 120, "B", "#ffd84a", "lm", w=460, fit=True, st=[(4, "#121a40"), (3, "#ff7ab8")])
    a.rr(744, 30, 252, 196, 14, "#ff7ab8"); a.t(870, 68, "完全個室", 34, "B", "#ffffff"); a.t(870, 124, "3h ¥980", 50, "BSB", "#ffffff", w=228); a.t(870, 184, "シャワー完備", 30, "B", "#121a40"); lightbox(a, "#4a5070")

@sign("wide", "KARAOKE ネオンラビット", "karaoke", "#08060e", ["ネオンラビット"])
def _(a):
    a.rect(0, 0, W, H, "#09070f"); M.halftone(a, 0, 0, W, H, 14, .4, 1.6, hx("#3a1a5a", .6))
    a.ring(118, 142, 62, 5, "#ff3fb0"); a.arc(92, 72, 18, 0, 360, 5, "#ff3fb0", 46); a.arc(144, 72, 18, 0, 360, 5, "#ff3fb0", 46); a.ell(96, 136, 7, 7, "#5ff6ff"); a.ell(140, 136, 7, 7, "#5ff6ff"); a.arc(118, 156, 16, 20, 160, 4, "#5ff6ff")
    a.glow(118, 130, 120, hx("#ff3fb0", .25))
    neon(a, 226, 70, "KARAOKE", 46, "BSB", "#5ff6ff", "lm", tr=.3); neon(a, 222, 166, "ネオンラビット", 92, "B", "#ff3fb0", "lm", w=500, fit=True)
    neon(a, 880, 92, "30分", 44, "B", "#ffe95a"); neon(a, 880, 166, "¥99〜", 64, "BSB", "#7aff5a"); a.t(880, 226, "学生証提示で", 24, "B", "#ffffff"); edge(a, 1.1, .7)

@sign("wide", "ARCADE COMET", "game_center", "#2a0a5a", ["ARCADE COMET", "コメット"])
def _(a):
    a.rect(0, 0, W, H, ["#3a0e7a", "#160636"]); g = seed("comet")
    for i in range(9): y = 20 + i * 26; a.line([(20, y + 60), (220, y - 30)], 2, hx("#ffffff", .08 + .02 * i))
    a.poly([(40, 210), (150, 90), (175, 112)], hx("#ffe85a", .55)); a.poly([(60, 220), (160, 100), (180, 124)], hx("#ff5ac8", .45)); a.ell(170, 96, 42, 42, "#ffe85a"); a.ell(160, 86, 14, 14, "#ffffff")
    a.t(248, 104, "ARCADE COMET", 108, "AB", "#ffffff", "lm", w=740, fit=True, st=[(4, "#ff3fa8"), (4, "#160636")], sk=.12)
    a.rect(248, 168, 740, 4, "#ffe85a"); a.t(250, 210, "ゲームセンター ・ プライズ ・ メダル ・ リズムゲーム", 32, "B", "#ffe85a", "lm", w=740); lightbox(a, "#6a5a9a")

@sign("wide", "COSME PARADE", "cosme", "#ffe4ee", ["COSME PARADE", "コスメパレード"])
def _(a):
    a.rect(0, 0, W, H, ["#fff0f5", "#ffd8e6"]); M.diag(a, 0, 0, W, 28, ["#ff6a9a", "#ffffff"], 22, 1); M.diag(a, 0, 228, W, 28, ["#ff6a9a", "#ffffff"], 22, 1)
    ic_lipstick(a, 96, 140, 84, "#1a1a1a", "#e8205a"); M.sakura(a, 166, 74, 26, "#ff8ab0", "#e8205a")
    a.t(214, 104, "COSME PARADE", 92, "GTB", "#e8205a", "lm", w=560, fit=True, tr=.04); a.t(216, 182, "コスメパレード  ・  1F–2F", 38, "B", "#4a2a3a", "lm", tr=.06)
    a.rr(800, 46, 196, 164, 82, "#e8205a"); a.t(898, 98, "新色", 46, "B", "#ffffff"); a.t(898, 150, "続々入荷", 34, "B", "#fff0a0"); lightbox(a, "#f2c8d8")

@sign("wide", "RIBBON TERRACE", "fashion", "#f6efe4", ["RIBBON TERRACE", "リボンテラス"])
def _(a):
    a.rect(0, 0, W, H, ["#faf4ea", "#efe4d2"]); a.frame(18, 18, W - 36, H - 36, 2, "#b89a6a"); a.frame(26, 26, W - 52, H - 52, 1, "#b89a6a")
    for q in (-1, 1): a.poly([(130, 110), (130 + q * 70, 64), (130 + q * 76, 146)], "#c8405a")
    a.ell(130, 110, 18, 18, "#a02a40"); a.poly([(122, 120), (96, 190), (116, 182), (126, 196)], "#c8405a"); a.poly([(138, 120), (164, 190), (144, 182), (134, 196)], "#c8405a")
    a.t(590, 108, "RIBBON TERRACE", 92, "GT", "#3a2a22", w=740, tr=.14); a.rect(380, 158, 420, 1.5, "#b89a6a"); a.t(590, 196, "リボンテラス ・ レディースファッション 2F–4F", 28, "M", "#8a6a4a", tr=.1, w=700); edge(a, 1.08, .75)

@sign("wide", "SOLE CIRCUIT", "sneakers", "#101010", ["SOLE CIRCUIT", "ソールサーキット"])
def _(a):
    a.rect(0, 0, W, H, "#111214"); a.poly([(0, 0), (270, 0), (200, H), (0, H)], "#b4ff2a"); ic_sneaker(a, 116, 132, 88, "#111214", "#ffffff", "#ff3a2a")
    a.t(292, 98, "SOLE CIRCUIT", 104, "BSC", "#ffffff", "lm", w=520, fit=True, sk=.15); a.t(296, 178, "スニーカー専門店  ソールサーキット", 32, "B", "#b4ff2a", "lm", w=520)
    a.rr(838, 40, 158, 176, 8, "#ff3a2a"); a.t(917, 86, "限定", 46, "B", "#ffffff"); a.t(917, 140, "モデル", 34, "B", "#ffffff"); a.t(917, 188, "抽選中", 30, "B", "#111214"); lightbox(a, "#3a3c40")

@sign("wide", "スマホ修理 なおすけ", "phone_repair", "#18a058", ["なおすけ"])
def _(a):
    a.rect(0, 0, W, H, ["#20b464", "#138a4a"]); a.ell(124, 128, 92, 92, "#ffffff"); T.ic_phone(a, 108, 128, 66, "#138a4a", "#c8f0d8"); ic_wrench(a, 146, 140, 50, "#f2a81a", "#ffffff")
    a.t(244, 66, "スマホ・タブレット修理", 40, "B", "#ffffff", "lm", tr=.06, w=520); a.t(240, 162, "なおすけ", 124, "B", "#ffffff", "lm", w=420, fit=True, st=[(5, "#0a5a2e")])
    a.rr(714, 28, 282, 200, 12, "#fff35a"); a.t(855, 70, "画面割れ", 40, "B", "#0a5a2e"); a.t(855, 126, "最短30分", 50, "B", "#e8380d"); a.t(855, 186, "データそのまま", 30, "B", "#0a5a2e", w=250); lightbox(a)

@sign("wide", "ゆずりは不動産", "real_estate", "#ffffff", ["ゆずりは"])
def _(a):
    a.rect(0, 0, W, H, "#ffffff"); a.rect(0, 0, W, 64, ["#2a8a4a", "#1e7038"]); a.t(W / 2, 32, "賃貸 ・ 売買 ・ 管理  —  お部屋探しはお気軽に", 30, "B", "#ffffff", tr=.08, w=940)
    M.ic_house(a, 118, 162, 72, "#2a8a4a", "#ffffff"); M.leaf(a, 170, 106, 34, -.6, "#f2c230", "#2a8a4a")
    a.t(226, 160, "ゆずりは不動産", 100, "B", "#1e5a32", "lm", w=520, fit=True); a.t(228, 226, "YUZURIHA REAL ESTATE", 22, "BSB", "#2a8a4a", "lm", tr=.2)
    a.rr(782, 84, 214, 148, 10, "#f28a1a"); a.t(889, 124, "ペット可", 38, "B", "#ffffff"); a.t(889, 176, "物件多数", 38, "B", "#ffffff"); lightbox(a)

@sign("wide", "大衆酒場 のんべえ丸", "izakaya", "#1a0f0a", ["のんべえ丸"])
def _(a):
    a.rect(0, 0, W, H, ["#2a140c", "#140a06"]); a.rect(0, 0, W, 12, "#c8161d"); a.rect(0, 244, W, 12, "#c8161d")
    chochin_row(a, 20, 230, 132, 40, "#e8261d", "酒場")
    a.t(256, 64, "大衆酒場", 46, "B", "#f2c86a", "lm", tr=.3); a.t(250, 160, "のんべえ丸", 128, "SB", "#ffffff", "lm", w=470, fit=True, rough=.3, sh=(4, 4, "#5a0a06"))
    a.rr(752, 34, 244, 188, 8, "#f2c86a"); a.t(874, 72, "ハイボール", 34, "B", "#2a140c"); a.t(874, 132, "¥199", 70, "BSB", "#c8161d"); a.t(874, 192, "昼飲みOK 12時〜", 24, "B", "#2a140c", w=220); edge(a, 1.15, .6)

@sign("wide", "炭火やきとり 鳥ぼし", "yakitori", "#3a2414", ["鳥ぼし"])
def _(a):
    M.wood(a, 0, 0, W, H, "#6a4428", 4, False, .2, 31); a.rr(14, 14, W - 28, H - 28, 8, None, 3, "#2a160a")
    ic_skewer(a, 120, 128, 80, "#8a3a14", "#e8d0a0"); a.t(236, 128, "炭火やきとり", 40, "B", "#ffe8b8", v=True, w=220)
    a.t(290, 124, "鳥ぼし", 150, "SB", "#fff4dc", "lm", w=380, fit=True, sh=(4, 5, "#2a160a"), rough=.2)
    a.rr(712, 40, 280, 176, 6, "#1a0e06"); a.t(852, 82, "一本", 34, "B", "#ffe8b8"); a.t(852, 140, "¥130〜", 62, "BSB", "#ff8a3a"); a.t(852, 192, "名物 つくね", 30, "B", "#ffe8b8"); edge(a, 1.1, .65)

@sign("wide", "クレープ ルバン", "crepe", "#e6f7f2", ["ルバン", "Ruban"])
def _(a):
    a.rect(0, 0, W, H, "#ffffff"); stripes(a, 0, 0, W, 34, ["#7ad8c0", "#ffffff"] * 1); [a.rect(i * 64, 0, 32, 34, "#7ad8c0") for i in range(17)]; [a.rect(i * 64, 222, 32, 34, "#7ad8c0") for i in range(17)]
    T.ic_crepe(a, 124, 134, 80, "#e8b36a", "#fffaf2", "#8a4ad8")
    a.t(236, 112, "Crêpe Ruban", 104, "SGI", "#2a8a78", "lm", w=500, fit=True); a.t(240, 184, "クレープ ルバン ・ 生クリーム専門", 32, "B", "#4a5a58", "lm", w=520)
    a.rr(782, 50, 210, 156, 16, "#ff8aa8"); a.t(887, 92, "ブルーベリー", 30, "B", "#ffffff", w=190); a.t(887, 150, "¥650", 56, "BSB", "#ffffff"); lightbox(a, "#c8e8e0")

@sign("wide", "そよかぜ眼科", "clinic", "#ffffff", ["そよかぜ"])
def _(a):
    a.rect(0, 0, W, H, ["#ffffff", "#eef6fc"]); a.rect(0, 0, 18, H, "#2a8ad8"); a.ell(128, 120, 92, 92, "#dceefa"); ic_eye(a, 128, 120, 80, "#ffffff", "#2a8ad8")
    a.t(236, 96, "そよかぜ眼科", 96, "B", "#1a5a9a", "lm", w=560, fit=True); a.rect(238, 150, 560, 3, "#7ac0f0")
    a.t(238, 196, "一般眼科 ・ コンタクト ・ 日帰り手術", 34, "M", "#2a4a6a", "lm", w=560)
    a.rr(830, 44, 168, 168, 12, "#2a8ad8"); a.t(914, 92, "6F", 52, "BSB", "#ffffff"); a.t(914, 150, "予約不要", 30, "B", "#ffffff"); a.t(914, 190, "土曜も診療", 22, "B", "#d8f0ff"); lightbox(a)

@sign("wide", "こもれび歯科", "dentist", "#f4fbef", ["こもれび"])
def _(a):
    a.rect(0, 0, W, H, ["#f8fdf4", "#e6f4dc"]); a.ell(124, 128, 86, 86, "#6ab84a"); ic_tooth(a, 124, 134, 54, "#ffffff")
    M.leaf(a, 176, 66, 30, -.4, "#a8d86a", "#4a8a2a"); M.leaf(a, 70, 196, 24, 2.4, "#a8d86a", "#4a8a2a")
    a.t(244, 104, "こもれび歯科", 100, "B", "#2e6a1e", "lm", w=500, fit=True); a.t(246, 186, "KOMOREBI DENTAL ・ 小児歯科 ・ ホワイトニング", 26, "BSB", "#4a8a2a", "lm", w=700, tr=.04)
    a.rr(782, 36, 214, 120, 12, "#ffffff", 3, "#6ab84a"); a.t(889, 72, "平日20時まで", 28, "B", "#2e6a1e", w=196); a.t(889, 118, "3F", 46, "BSB", "#6ab84a"); lightbox(a)

@sign("wide", "純喫茶 ほたる", "kissaten", "#173a2a", ["ほたる"])
def _(a):
    a.rect(0, 0, W, H, ["#1e4632", "#10281c"]); a.rr(16, 16, W - 32, H - 32, 30, None, 3, "#d8b25a"); a.rr(26, 26, W - 52, H - 52, 24, None, 1, "#d8b25a")
    M.ic_cup(a, 122, 136, 60, "#fff4dc", "#1e4632"); a.ell(170, 80, 6, 6, "#e8ff8a"); a.glow(170, 80, 22, hx("#e8ff8a", .6))
    a.t(214, 80, "純喫茶", 44, "SB", "#d8b25a", "lm", tr=.4); a.t(210, 166, "ほたる", 128, "SB", "#fff4dc", "lm", tr=.12, w=380, fit=True)
    a.rect(640, 56, 2, 144, "#d8b25a"); a.t(816, 76, "ナポリタン", 38, "B", "#fff4dc", w=300); a.t(816, 128, "クリームソーダ", 38, "B", "#8affb8", w=300); a.t(816, 180, "since 1974", 30, "GTI", "#d8b25a"); edge(a, 1.15, .6)

@sign("wide", "回転寿司 まわるん", "sushi", "#ffffff", ["まわるん"])
def _(a):
    a.rect(0, 0, W, H, "#ffffff"); M.seigaiha(a, 0, 196, W, 60, 22, "#1a5ab8", "#7ab0f0", 2.2); a.rect(0, 192, W, 6, "#e8380d")
    for i, (c, x) in enumerate((("#f2f2f2", 66), ("#e8380d", 152), ("#ffd24a", 108))):
        y = 150 if i < 2 else 92; a.ell(x, y + 6, 44, 13, mx(c, "#000000", .25)); a.ell(x, y, 44, 13, c); a.ell(x, y, 30, 8, mx(c, "#ffffff", .3)); T.ic_sushi(a, x, y - 14, 30)
    a.t(270, 62, "回転寿司", 44, "B", "#1a5ab8", "lm", tr=.3); a.t(266, 134, "まわるん", 108, "B", "#e8380d", "lm", w=420, fit=True, st=[(4, "#ffffff"), (3, "#1a5ab8")])
    a.rr(742, 28, 254, 150, 75, "#1a5ab8"); a.t(869, 76, "1皿", 34, "B", "#ffffff"); a.t(869, 128, "¥120〜", 52, "BSB", "#ffe24a"); lightbox(a)

@sign("wide", "BURLY BEAR BURGER", "burger", "#d81e1e", ["BURLY BEAR", "バーリーベア"])
def _(a):
    a.rect(0, 0, W, H, ["#e02a1e", "#b81212"]); a.ell(124, 128, 98, 98, "#ffc21a"); ic_bear(a, 124, 134, 72, "#6a3a1a", "#e8c08a")
    a.t(250, 96, "BURLY BEAR", 104, "AB", "#ffc21a", "lm", w=380, fit=True, st=[(4, "#6a1a0a")]); a.t(252, 182, "BURGER", 62, "AB", "#ffffff", "lm", tr=.24, w=360)
    T.ic_burger(a, 735, 140, 62)
    a.rr(830, 44, 168, 168, 10, "#ffc21a"); a.t(914, 86, "バーリーベア", 24, "B", "#b81212", w=150); a.t(914, 136, "セット", 34, "B", "#b81212"); a.t(914, 184, "¥790", 40, "BSB", "#1a1a1a"); lightbox(a, "#e8e8e8")

@sign("wide", "ドーナツ ふわりん", "donut", "#ffe8d6", ["ふわりん"])
def _(a):
    a.rect(0, 0, W, H, ["#fff1e2", "#ffd9bc"]); scallop(a, 0, W, 20, "#ff9ab8"); scallop(a, H, W, 20, "#8a5a3a", False)
    ic_donut(a, 120, 132, 82, "#e0a060", "#ff8ab0", ["#ffffff", "#5ad8ff", "#ffe24a", "#7a4a2a"])
    a.t(240, 84, "DONUT FACTORY", 34, "BSB", "#8a5a3a", "lm", tr=.2); a.t(236, 160, "ふわりん", 116, "B", "#ff5a8a", "lm", w=440, fit=True, st=[(4, "#ffffff"), (3, "#8a5a3a")])
    a.rr(746, 46, 250, 164, 82, "#8a5a3a"); a.t(871, 98, "できたて", 38, "B", "#ffffff"); a.t(871, 152, "1個 ¥160", 42, "BSB", "#ffe0b0", w=220); lightbox(a, "#f2d0b8")

@sign("wide", "なんでも百貨 ポッケ", "variety", "#1ab8b0", ["ポッケ"])
def _(a):
    a.rect(0, 0, W, H, ["#20c4bc", "#10a49c"]); a.ell(128, 128, 100, 100, "#ff4a8a"); a.t(128, 112, "100", 78, "IM", "#ffffff"); a.t(128, 172, "均一", 32, "B", "#ffffff")
    a.t(262, 70, "なんでも百貨", 46, "B", "#ffffff", "lm", tr=.12); a.t(256, 164, "ポッケ", 132, "B", "#ffef3a", "lm", w=380, fit=True, st=[(5, "#0a5a56")])
    a.rr(680, 36, 316, 184, 14, "#ffffff"); a.t(838, 82, "ほぼ全品", 38, "B", "#10a49c"); a.t(838, 138, "¥110", 62, "BSB", "#ff4a8a"); a.t(838, 192, "（税込）・ 文具 ・ 食器", 26, "B", "#3a4a4a", w=290); lightbox(a)

@sign("wide", "カメラのアカツキ", "camera", "#141414", ["アカツキ"])
def _(a):
    a.rect(0, 0, W, H, "#16171a"); a.rect(0, 0, W, 20, "#ff6a00"); a.rect(0, 236, W, 20, "#ff6a00"); ic_camera(a, 122, 132, 82, "#ff6a00", "#16171a")
    a.t(244, 82, "カメラの", 48, "B", "#ff6a00", "lm", tr=.1); a.t(238, 166, "アカツキ", 124, "B", "#ffffff", "lm", w=440, fit=True)
    a.rect(712, 50, 2, 156, "#5a5a5a"); [a.t(856, 76 + i * 52, t, 36, "B", c, w=260) for i, (t, c) in enumerate((("カメラ・レンズ", "#ffffff"), ("中古 高価買取", "#ff8a3a"), ("写真プリント", "#ffffff")))]; lightbox(a, "#3a3a3a")

@sign("wide", "カプセルホテル ねむりの森", "capsule_hotel", "#0e2a22", ["ねむりの森"])
def _(a):
    a.rect(0, 0, W, H, ["#12362a", "#0a2018"]); ic_moon(a, 118, 116, 68, "#f2e08a", "#103024"); g = seed("nemuri")
    for i in range(10): M.spark(a, g.uniform(30, 220), g.uniform(20, 236), g.uniform(3, 7), "#f2e08a")
    a.t(232, 72, "カプセルホテル", 42, "B", "#9ad8b8", "lm", tr=.14); a.t(228, 162, "ねむりの森", 112, "B", "#fff8e0", "lm", w=480, fit=True)
    a.rr(744, 36, 252, 184, 10, None, 3, "#f2e08a"); a.t(870, 76, "1泊", 34, "B", "#fff8e0"); a.t(870, 130, "¥3,800〜", 52, "BSB", "#f2e08a", w=228); a.t(870, 188, "サウナ・大浴場", 28, "B", "#9ad8b8"); edge(a, 1.2, .6)

@sign("wide", "讃岐うどん こしまる", "udon", "#ffffff", ["こしまる"])
def _(a):
    a.rect(0, 0, W, H, ["#ffffff", "#f2efe6"]); a.rect(0, 0, W, 50, "#1e2e6a"); a.t(W / 2, 25, "打ちたて ・ 茹でたて ・ セルフうどん", 28, "B", "#ffffff", tr=.3, w=900)
    a.ell(124, 152, 78, 78, "#1e2e6a"); M.ic_bowl(a, 122, 162, 48, "#ffffff", "#1e2e6a", "#ffffff")
    a.t(236, 104, "讃岐うどん", 42, "B", "#1e2e6a", "lm", tr=.2); a.t(232, 184, "こしまる", 124, "SB", "#141a3a", "lm", w=420, fit=True)
    a.rr(712, 72, 284, 160, 8, "#f2b81a"); a.t(854, 112, "釜玉うどん", 36, "B", "#1e2e6a"); a.t(854, 174, "¥480", 64, "BSB", "#c8161d"); lightbox(a)

@sign("wide", "カレーの ぐるぐる亭", "curry", "#ffc21a", ["ぐるぐる亭"])
def _(a):
    a.rect(0, 0, W, H, ["#ffd23a", "#f2a80a"]); a.rect(0, 0, 256, H, "#6a3010"); ic_curry(a, 128, 132, 96)
    a.t(290, 70, "カレーの", 48, "B", "#6a3010", "lm", tr=.12); a.t(284, 164, "ぐるぐる亭", 118, "B", "#ffffff", "lm", w=470, fit=True, st=[(5, "#6a3010")])
    a.rr(782, 36, 214, 184, 12, "#c8161d"); a.t(889, 78, "カツカレー", 32, "B", "#ffffff"); a.t(889, 136, "¥890", 58, "BSB", "#ffe24a"); a.t(889, 192, "辛さ10段階", 26, "B", "#ffffff"); lightbox(a)

@sign("wide", "餃子 てんてん", "gyoza", "#ffffff", ["てんてん"])
def _(a):
    a.rect(0, 0, W, H, "#ffffff"); a.rect(0, 0, W, H, ["#ffffff", "#f6ece0"]); a.rect(0, 0, 230, H, "#d81e1e"); ic_gyoza(a, 115, 130, 76, "#f8e8c8", "#c8a070")
    a.t(266, 128, "餃子", 70, "SB", "#d81e1e", v=True, w=200); a.t(334, 124, "てんてん", 128, "B", "#1a1a1a", "lm", w=380, fit=True)
    a.rr(746, 40, 250, 176, 8, "#1a1a1a"); a.t(871, 80, "焼餃子 6個", 34, "B", "#ffffff"); a.t(871, 138, "¥300", 62, "BSB", "#ffe24a"); a.t(871, 192, "テイクアウト可", 26, "B", "#ffffff"); lightbox(a)

@sign("wide", "PRISM BLDG", "bldg_name", "#0e1014", ["PRISM", "プリズムビル"])
def _(a):
    a.rect(0, 0, W, H, ["#1a1e26", "#0c0e12"])
    for i, c in enumerate(("#ff4a5a", "#ffb02a", "#ffe84a", "#4ae07a", "#3ab0ff", "#8a5aff")): a.poly([(60 + i * 12, 200), (130, 50), (140 + i * 12, 200)], hx(c, .55))
    a.poly([(70, 200), (130, 50), (190, 200)], hx("#ffffff", .25))
    a.t(240, 106, "PRISM BLDG.", 104, "BSSC", "#f4f6fa", "lm", tr=.12, w=740, fit=True); a.t(242, 196, "プリズムビル   B2F–9F   OFFICE & SHOPS", 30, "M", "#9aa8c0", "lm", tr=.1, w=740); lightbox(a, "#2a2e36", 5)

@sign("wide", "ひばり信用金庫", "bank", "#ffffff", ["ひばり"])
def _(a):
    a.rect(0, 0, W, H, ["#ffffff", "#f0f6f2"]); a.rect(0, 0, W, 16, "#0a8a5a"); a.rect(0, 240, W, 16, "#0a8a5a")
    a.ell(124, 128, 80, 80, "#0a8a5a"); M.ic_bird(a, 126, 132, 52, "#ffffff")
    a.t(236, 110, "ひばり信用金庫", 96, "B", "#0a6a44", "lm", w=600, fit=True); a.t(238, 194, "HIBARI SHINKIN BANK   ATM 7:00–23:00", 28, "BSB", "#0a8a5a", "lm", tr=.06, w=600)
    a.rr(860, 60, 136, 136, 10, "#f2a81a"); a.t(928, 128, "ATM", 44, "BSB", "#ffffff"); lightbox(a)

@sign("wide", "パーソナルジム BODY ARC", "gym", "#101010", ["BODY ARC", "ボディアーク"])
def _(a):
    a.rect(0, 0, W, H, "#101112"); a.poly([(0, 0), (300, 0), (240, H), (0, H)], "#e8202a"); T.ic_dumbbell(a, 118, 128, 80, "#ffffff")
    a.t(320, 76, "パーソナルジム", 42, "B", "#e8202a", "lm", tr=.16); a.t(316, 166, "BODY ARC", 120, "BSC", "#ffffff", "lm", w=460, fit=True, sk=.1)
    a.rr(818, 40, 178, 176, 8, None, 3, "#e8202a"); a.t(907, 84, "2ヶ月で", 32, "B", "#ffffff"); a.t(907, 140, "-8kg", 56, "BSB", "#e8202a"); a.t(907, 192, "体験 ¥0", 30, "B", "#ffffff"); lightbox(a, "#3a3c40")

@sign("wide", "リユース ぐるり", "reuse", "#ffe23a", ["ぐるり"])
def _(a):
    a.rect(0, 0, W, H, ["#ffe84a", "#f6cc1a"]); a.ell(124, 128, 92, 92, "#1a7a3a")
    for k in range(3): t = k * TAU / 3; a.arc(124, 128, 56, math.degrees(t) + 10, math.degrees(t) + 100, 14, "#ffffff"); tt = t + math.radians(104); a.poly([(124 + 56 * math.cos(tt) + 20 * math.cos(tt - 1.2), 128 + 56 * math.sin(tt) + 20 * math.sin(tt - 1.2)), (124 + 76 * math.cos(tt - .25), 128 + 76 * math.sin(tt - .25)), (124 + 36 * math.cos(tt - .25), 128 + 36 * math.sin(tt - .25))], "#ffffff")
    a.t(250, 72, "リユース", 46, "B", "#1a7a3a", "lm", tr=.2); a.t(244, 164, "ぐるり", 132, "B", "#1a7a3a", "lm", w=340, fit=True, st=[(5, "#ffffff")])
    a.rect(620, 46, 3, 164, "#1a7a3a"); [a.t(812, 72 + i * 56, t, 38, "B", c, w=340) for i, (t, c) in enumerate((("買取 ・ 販売", "#1a1a1a"), ("古着 ・ ゲーム ・ 家電", "#1a7a3a"), ("出張買取OK", "#d81e1e")))]; lightbox(a)

@sign("wide", "ペットサロン わんだふる", "pet", "#fff6e0", ["わんだふる"])
def _(a):
    a.rect(0, 0, W, H, ["#fff8ea", "#ffe8c0"]); a.ell(124, 128, 90, 90, "#f2902a"); ic_paw(a, 124, 134, 64, "#ffffff")
    for u, v, r in ((260, 40, 14), (600, 220, 12), (700, 34, 10), (180, 226, 10)): ic_paw(a, u, v, r, hx("#f2902a", .4))
    a.t(250, 82, "トリミング ・ ペットホテル", 36, "B", "#a85a1a", "lm", w=480); a.t(244, 168, "わんだふる", 112, "B", "#f2902a", "lm", w=460, fit=True, st=[(4, "#ffffff"), (3, "#a85a1a")])
    a.rr(746, 44, 250, 168, 84, "#5ab8e8"); a.t(871, 96, "シャンプー", 34, "B", "#ffffff"); a.t(871, 150, "¥3,300〜", 40, "BSB", "#ffffff", w=210); lightbox(a, "#f2d8b0")


# ================================================================ big 大幅广告 1024×512（8 格）
BW, BH = 1024, 512

@sign("big", "LUMI GLOSS 新色", "cosme_ad", "#ffd0e0", ["LUMI GLOSS", "ルミグロス"])
def _(a):
    a.rect(0, 0, BW, BH, ["#ffe2ec", "#ff9ab8"]); M.rays(a, 760, 260, 700, 26, hx("#ffffff", .1))
    for i, (c, x) in enumerate((("#c8103a", 610), ("#ff5a7a", 730), ("#e8806a", 850))):
        y = 120 + i * 18; a.rr(x - 40, y + 140, 80, 230, 10, ["#2a2a2e", "#0a0a0c"]); a.rr(x - 40, y + 140, 80, 18, 4, "#d8b878"); a.rect(x - 32, y + 80, 64, 62, ["#e8e8ec", "#b8bcc6"])
        a.poly([(x - 28, y + 82), (x - 28, y - 10), (x + 28, y - 40), (x + 28, y + 82)], c); a.poly([(x - 20, y + 70), (x - 20, y - 2), (x - 8, y - 12), (x - 8, y + 70)], hx("#ffffff", .3))
    g = seed("gloss")
    for i in range(30): M.spark(a, g.uniform(540, 1000), g.uniform(20, 500), g.uniform(4, 14), hx("#ffffff", .85))
    a.t(60, 96, "LUMI GLOSS", 96, "GT", "#8a0a2a", "lm", tr=.08, w=470, fit=True); a.t(62, 186, "唇に、ひかりを。", 54, "B", "#ffffff", "lm", st=[(4, "#c8103a")])
    a.t(64, 262, "うるツヤ持続ルージュ  全12色", 30, "B", "#6a0a2a", "lm"); a.rr(60, 310, 300, 70, 35, "#c8103a"); a.t(210, 345, "新色 3色 登場", 38, "B", "#ffffff", w=270)
    a.t(64, 432, "COSME PARADE ほかで発売中", 26, "B", "#6a0a2a", "lm"); a.t(64, 472, "ルミグロス ・ ¥2,200（税込）", 24, "M", "#6a0a2a", "lm")

@sign("big", "ゆずりは不動産 物件情報", "realestate_poster", "#ffffff", [])
def _(a):
    a.rect(0, 0, BW, BH, "#ffffff"); a.rect(0, 0, BW, 70, "#1e7038"); a.t(30, 35, "おすすめ賃貸物件", 40, "B", "#ffffff", "lm"); a.t(BW - 30, 35, "ゆずりは不動産", 32, "B", "#f2e05a", "rm")
    L = [("1K", "8.5万", "徒歩3分", "#e8380d"), ("1LDK", "13.8万", "徒歩6分", "#1a5ab8"), ("ワンルーム", "6.9万", "徒歩9分", "#e8380d"), ("2LDK", "19.5万", "徒歩5分", "#1a5ab8"),
         ("1DK", "9.8万", "徒歩4分", "#1a5ab8"), ("店舗", "24万", "駅前1F", "#e8380d"), ("1K", "7.6万", "徒歩8分", "#e8380d"), ("3LDK", "26万", "徒歩7分", "#1a5ab8")]
    for i, (tp, pr, wk, c) in enumerate(L):
        x = 14 + (i % 4) * 252; y = 82 + (i // 4) * 214; a.rect(x, y, 240, 204, "#f6f6f2"); a.frame(x, y, 240, 204, 2, "#c8c8c0")
        a.rect(x, y, 240, 38, c); a.t(x + 12, y + 19, tp, 26, "B", "#ffffff", "lm", w=110); a.t(x + 228, y + 19, wk, 20, "B", "#ffffff", "rm")
        plan(a, x + 12, y + 48, 92, 92, "#3a3a3a", "#ffffff"); a.t(x + 172, y + 86, pr, 46, "BSB", c, w=124); a.t(x + 172, y + 124, "円/月", 20, "B", "#3a3a3a")
        a.t(x + 120, y + 172, ("礼金0 ・ ペット可", "敷金0 ・ 角部屋", "家具付き", "南向き ・ 新築")[i % 4], 22, "B", "#3a3a3a", w=220)

@sign("big", "テナント募集 3F", "tenant_wanted", "#ffffff", ["ひかり地所"])
def _(a):
    a.rect(0, 0, BW, BH, "#ffffff"); a.rect(0, 0, BW, 22, "#d81e1e"); a.rect(0, BH - 22, BW, 22, "#d81e1e")
    a.t(BW / 2, 140, "テナント募集", 168, "B", "#d81e1e", w=940)
    a.rect(60, 248, BW - 120, 4, "#1a3a8a"); a.t(BW / 2, 302, "3F ・ 約45坪 ・ 飲食可 ・ 駅徒歩2分", 46, "B", "#1a3a8a", w=900)
    a.rr(60, 344, BW - 120, 120, 10, "#1a3a8a"); a.t(BW / 2, 382, "お問い合わせ  ひかり地所", 36, "B", "#ffffff", w=860); a.t(BW / 2, 436, "TEL 03-0000-4126", 50, "BSB", "#ffe24a", w=860)
    M.wear(a, 41, .025)

@sign("big", "ドラッグ コハル 本日の特売", "drug_board", "#fff100", [])
def _(a):
    a.rect(0, 0, BW, BH, "#fff100"); a.rect(0, 0, BW, 90, "#e60012"); a.t(36, 45, "本日の特売", 56, "B", "#fff100", "lm", st=[(3, "#8a0008")]); a.t(BW - 30, 45, "くすりのコハル", 38, "B", "#ffffff", "rm")
    P = [("ボディソープ", "¥398"), ("シャンプー", "¥498"), ("トイレットペーパー", "¥298"), ("ハンドソープ", "¥158"), ("マスク 50枚", "¥398"), ("日焼け止め", "¥680"), ("栄養ドリンク", "¥98"), ("のど飴", "¥128")]
    for i, (it, pr) in enumerate(P): ptag(a, 16 + (i % 4) * 252, 104 + (i // 4) * 196, 240, 184, it, pr)
    a.rect(0, BH - 16, BW, 16, "#e60012")

@sign("big", "牛めし たけまる 並 ¥420", "gyudon_ad", "#f39800", [])
def _(a):
    a.rect(0, 0, BW, BH, ["#ffb03a", "#e86a00"]); M.rays(a, 740, 290, 800, 24, hx("#ffffff", .1))
    x, y, r = 740, 300, 236                  # 丼：黑碗身 + 朱红碗沿 + 一面牛肉洋葱 + 红姜
    a.ell(x, y + 150, r * .9, 26, hx("#000000", .22)); a.pie(x, y, r, 0, 180, ["#2a2420", "#0e0c0a"], r * .62); a.rect(x - r * .42, y + r * .58, r * .84, 14, "#1a1614")
    a.pie(x, y, r * .98, 10, 60, hx("#ffffff", .08), r * .6)
    a.ell(x, y, r, r * .3, "#c8301e"); a.ell(x, y, r * .93, r * .25, "#f4ead2")
    g = seed("gyu")
    for i in range(150):
        u = g.uniform(-.85, .85); v = g.uniform(-.75, .75) * math.sqrt(max(0.0, 1 - u * u)); px, py = x + u * r * .88, y + v * r * .22
        if (px - x - r * .5) ** 2 + (py - y + 10) ** 2 < 40 ** 2: continue
        ww = g.uniform(36, 64); hh = g.uniform(12, 20); c = mx("#9a5426", "#6a3210", g.uniform(0, 1)); a.blob([(px - ww / 2, py), (px - ww / 5, py - hh / 2), (px + ww / 2, py - hh / 3), (px + ww / 3, py + hh / 2)], c, 4)
    for i in range(16): u = g.uniform(-.7, .7); a.arc(x + u * r * .85, y + g.uniform(-.6, .6) * r * .18, g.uniform(10, 16), 200, 340, 3.5, "#f6e6b0")
    a.blob([(x + r * .4, y - 18), (x + r * .55, y - 30), (x + r * .66, y - 12), (x + r * .58, y + 8), (x + r * .44, y + 6)], "#e8304a", 5)
    for i in range(12): a.ell(x - r * .2 + g.uniform(-60, 60), y - 6 + g.uniform(-14, 14), 5, 3, "#5ab83a")
    a.t(54, 110, "牛めし", 96, "B", "#ffffff", "lm", st=[(6, "#7a2a00")]); a.t(54, 238, "並", 82, "B", "#ffffff", "lm", st=[(6, "#7a2a00")])
    a.t(150, 244, "¥420", 116, "BSB", "#fff35a", "lm", st=[(6, "#7a2a00")], w=300); a.t(58, 338, "つゆだく ・ ねぎ玉 ・ 大盛 +¥100", 28, "B", "#3a1a00", "lm", w=420)
    a.rr(50, 384, 320, 70, 35, "#1a1a1a"); a.t(210, 419, "たけまる", 42, "B", "#ffb03a"); a.t(60, 486, "※写真はイメージです", 18, "M", "#3a1a00", "lm")

@sign("big", "SOLE CIRCUIT RUN THE CITY", "sneaker_ad", "#101214", [])
def _(a):
    a.rect(0, 0, BW, BH, "#121316"); a.poly([(560, 0), (BW, 0), (BW, BH), (450, BH)], "#b4ff2a"); a.poly([(600, 0), (636, 0), (526, BH), (490, BH)], "#121316")
    speed_l = seed("run")
    for i in range(14): y = speed_l.uniform(120, 400); a.rect(speed_l.uniform(560, 640), y, speed_l.uniform(60, 140), 5, hx("#121316", .55))
    ic_sneaker(a, 790, 262, 196, "#121316", "#ffffff", "#ff3a2a"); a.ell(790, 410, 200, 16, hx("#000000", .25))
    a.t(50, 120, "RUN", 140, "BSC", "#ffffff", "lm", sk=.15); a.t(50, 250, "THE CITY", 112, "BSC", "#b4ff2a", "lm", sk=.15, w=400, fit=True)
    a.t(54, 330, "軽さ、反発、街仕様。", 34, "B", "#ffffff", "lm"); a.rr(50, 370, 300, 60, 6, "#ff3a2a"); a.t(200, 400, "12.14 発売", 38, "B", "#ffffff")
    a.t(54, 470, "SOLE CIRCUIT 各店", 26, "BSB", "#9a9ca0", "lm", tr=.1)

@sign("big", "NEON BEAT FES 2027", "festival", "#160a2a", ["NEON BEAT"])
def _(a):
    T.pic(a, T.scr(12), 0, 0, BW, BH, .5, .5, 1.1, sat=1.1)
    a.comp(cv2.resize(np.tile(np.linspace(220, 40, 64, dtype=np.float32)[:, None], (1, 8)), (BW * SS, BH * SS)).clip(0, 255).astype(np.uint8), "#140828")
    neon(a, 512, 110, "NEON BEAT", 120, "AB", "#ff3fb0", w=900); neon(a, 512, 232, "FES 2027", 96, "AB", "#5ff6ff", w=700)
    a.t(512, 318, "ネオンビート フェス  ・  2日間 30組出演", 34, "B", "#ffffff", st=[(3, "#140828")])
    a.rr(262, 360, 500, 66, 33, "#ffe95a"); a.t(512, 393, "3.21 SAT – 3.22 SUN", 40, "BSB", "#140828", w=470)
    a.t(512, 466, "シーサイドアリーナ特設ステージ ・ 一般発売 2.1〜", 26, "B", "#ffffff", st=[(3, "#140828")])

@sign("big", "レモンボルト 新発売", "energy_drink", "#101010", ["レモンボルト", "LEMON VOLT"])
def _(a):
    a.rect(0, 0, BW, BH, ["#1a1a1a", "#050505"]); M.rays(a, 760, 250, 800, 20, hx("#f2ff3a", .07))
    for x, s in ((600, .86), (800, 1.0)):
        w, h = 150 * s, 390 * s; y = 250 - h / 2 + (30 if s < 1 else 0); ic_can(a, x, y, w, h, "#f2ff3a", "#c8c8c8", "#121212")
        T.ic_bolt(a, x + w / 2, y + h / 2, 70 * s, "#f2ff3a"); a.t(x + w / 2, y + h * .82, "VOLT", 30 * s, "BSC", "#121212")
    g = seed("volt")
    for i in range(14): r = g.uniform(4, 10); a.ell(g.uniform(560, 1000), g.uniform(30, 490), r, r, hx("#f2ff3a", .55))
    a.t(50, 110, "LEMON", 120, "BSC", "#f2ff3a", "lm", sk=.12); a.t(50, 230, "VOLT", 136, "BSC", "#ffffff", "lm", sk=.12)
    a.t(54, 314, "レモンボルト", 46, "B", "#f2ff3a", "lm"); a.t(54, 364, "強炭酸 × レモン果汁 ・ 無糖", 30, "B", "#ffffff", "lm")
    a.rr(50, 404, 260, 64, 8, "#f2ff3a"); a.t(180, 436, "新発売", 42, "B", "#121212")


# ================================================================ blade 竖招牌 256×1024（8 格）
VW, VH = 256, 1024

@sign("blade", "雑居ビル 案内 2F-8F 白", "tenants", "#ffffff", ["酔いどれ船", "ルミナ", "Chou", "からだ堂", "ことばの森", "Lantern", "星詠み"])
def _(a):
    a.rect(0, 0, VW, VH, "#d8dade")
    tenants(a, [("2F", "居酒屋", "酔いどれ船", "#ffffff", "#c8161d"), ("3F", "カラオケ", "ルミナ", "#6a2ac8", "#ffffff"), ("4F", "ネイル", "Chou", "#ffffff", "#d8407a"), ("5F", "整体", "からだ堂", "#2a8a4a", "#ffffff"),
                ("6F", "英会話", "ことばの森", "#ffffff", "#1a4a9a"), ("7F", "バー", "Lantern", "#1a1a1a", "#ffd890"), ("8F", "占い", "星詠み", "#ffffff", "#6a2a98")], 0, "#8a8c92")

@sign("blade", "雑居ビル 案内 B1-6F 夜", "tenants", "#0c0c12", ["ECHO", "夢路", "TRIPLE", "炎丸", "うたげ", "月灯り", "ルシエル"])
def _(a):
    a.rect(0, 0, VW, VH, "#08080c")
    tenants(a, [("B1", "ライブバー", "ECHO", "#5ff6ff", ""), ("1F", "スナック", "夢路", "#ff5ab8", ""), ("2F", "ダーツ", "TRIPLE", "#7aff5a", ""), ("3F", "焼肉", "炎丸", "#ff8a2a", ""),
                ("4F", "カラオケ", "うたげ", "#ffe95a", ""), ("5F", "バー", "月灯り", "#a88aff", ""), ("6F", "ビストロ", "ルシエル", "#ff4a5a", "")], 1, "#3a3a44")

@sign("blade", "医療ビル 案内 1F-8F", "clinic_tenants", "#ffffff", ["あおば薬局", "たかはし内科", "みなみ皮膚科", "ほそや眼科", "ひまわり歯科", "森川整形外科", "こころの杜", "はやせ耳鼻科"])
def _(a):
    a.rect(0, 0, VW, VH, "#e8ecf0")
    tenants(a, [("1F", "調剤薬局", "あおば薬局", "#1f9a4a", "#14703a"), ("2F", "内科", "たかはし内科", "#2a6ad8", "#1a4a9a"), ("3F", "皮膚科", "みなみ皮膚科", "#e8608a", "#a83a5a"),
                ("4F", "眼科", "ほそや眼科", "#3ab0e8", "#1a6a9a"), ("5F", "歯科", "ひまわり歯科", "#f2a81a", "#a86a0a"), ("6F", "整形外科", "森川整形外科", "#4a5ac8", "#2a3a8a"),
                ("7F", "心療内科", "こころの杜", "#3aa89a", "#1e6a60"), ("8F", "耳鼻咽喉科", "はやせ耳鼻科", "#8a6ad8", "#5a3aa8")], 2, "#a8b0b8")

@sign("blade", "雑居ビル 案内 B1-6F 彩", "tenants", "#ffe23a", ["LOOP", "ぷちまる", "mimosa", "Lino", "Lash Lab", "ひらめき", "貸会議室"])
def _(a):
    a.rect(0, 0, VW, VH, "#2a2c30")
    tenants(a, [("B1", "古着", "LOOP", "#3a4a2a", "#e8e0b0"), ("1F", "クレープ", "ぷちまる", "#ffd0e0", "#d8407a"), ("2F", "雑貨", "mimosa", "#ffe23a", "#6a5a0a"), ("3F", "美容室", "Lino", "#ffffff", "#2a2a2a"),
                ("4F", "まつげ", "Lash Lab", "#1a1a2a", "#ffb0d0"), ("5F", "学習塾", "ひらめき", "#1a5ab8", "#ffffff"), ("6F", "レンタル", "貸会議室", "#e8e8e8", "#3a3a3a")], 0, "#5a5c62")

@sign("blade", "赤提灯 おでん 千両", "lantern", "#d81e1e", ["千両"])
def _(a):
    a.rect(0, 0, VW, VH, "#d81e1e"); P = lantern_poly(128, 70, 954, 120)
    a.poly(P, ["#ff3a2a", "#c8100a"]); a.glow(128, 420, 260, hx("#ffd0a0", .35))
    for k in range(1, 22): y = 70 + k * 884 / 22; t = (y - 70) / 884; ww = 120 * (.80 + .20 * math.sin(math.pi * t) ** .6); a.rect(128 - ww, y, 2 * ww, 2.2, hx("#5a0000", .35))
    a.rr(52, 22, 152, 56, 6, "#141414"); a.rr(52, 946, 152, 56, 6, "#141414"); a.rect(122, 0, 12, 24, "#141414")
    a.t(128, 300, "おでん", 120, "B", "#141414", v=True, w=380, fit=True); a.t(128, 640, "酒", 150, "SB", "#141414"); a.t(128, 840, "千両", 72, "SB", "#141414", v=True, w=160)
    return a.mask(lambda d: (d.polygon([(u * SS, v * SS) for u, v in P], fill=255), d.rounded_rectangle([52 * SS, 22 * SS, 204 * SS, 78 * SS], 6 * SS, fill=255), d.rounded_rectangle([52 * SS, 946 * SS, 204 * SS, 1002 * SS], 6 * SS, fill=255), d.rectangle([122 * SS, 0, 134 * SS, 24 * SS], fill=255)))

@sign("blade", "カラオケ こえまる 縦", "karaoke", "#08060e", ["こえまる"])
def _(a):
    a.rect(0, 0, VW, VH, "#0a0812"); a.rr(10, 10, VW - 20, VH - 20, 14, None, 4, hx("#5ff6ff", .8))
    M.ic_mic(a, 128, 110, 62, "#ffe95a", "#ffffff", -20); a.glow(128, 110, 90, hx("#ffe95a", .2))
    neon(a, 128, 410, "カラオケ", 104, "B", "#ff3fb0", v=True, w=430, fit=True)
    neon(a, 128, 762, "こえまる", 62, "B", "#5ff6ff", v=True, w=196, fit=True)
    a.rr(30, 898, 196, 90, 10, "#ff3fb0"); a.t(128, 928, "OPEN", 30, "BSB", "#ffffff", tr=.2); a.t(128, 966, "24H", 36, "BSB", "#ffe95a"); lightbox(a, "#3a3a44", 6)

@sign("blade", "ゲームセンター ピコランド 縦", "game_center", "#1a0a3a", ["ピコランド"])
def _(a):
    a.rect(0, 0, VW, VH, ["#2a0e5a", "#120428"]); cols = ["#ff3f7a", "#ffe23a", "#3af0ff", "#8cff5a"]
    for i, ch in enumerate("GAME"):
        y = 90 + i * 150; a.rr(28, y - 66, 200, 132, 14, cols[i]); a.t(128, y, ch, 112, "AB", "#120428")
    a.t(128, 800, "ピコランド", 64, "B", "#ffffff", v=True, w=300, fit=True, st=[(4, "#ff3f7a")])
    for k in range(10): a.ell(18 + (k % 2) * 220, 650 + k * 34, 5, 5, cols[k % 4])
    lightbox(a, "#5a4a8a", 6)

@sign("blade", "ドラッグ サクラギ 縦", "drug", "#fff100", ["サクラギ"])
def _(a):
    a.rect(0, 0, VW, VH, "#fff100"); a.rect(0, 0, VW, 250, "#e60012"); a.ell(128, 118, 90, 90, "#ffffff"); a.t(128, 118, "薬", 120, "B", "#e60012")
    a.t(128, 214, "DRUG", 34, "BSB", "#ffffff", tr=.4)
    a.t(128, 386, "ドラッグ", 52, "B", "#e60012", v=True, w=172); a.t(128, 680, "サクラギ", 100, "B", "#e60012", v=True, w=370, fit=True, st=[(5, "#ffffff"), (2, "#a8000c")])
    a.rect(0, 870, VW, 154, "#e60012"); a.t(128, 912, "化粧品", 40, "B", "#fff100"); a.t(128, 968, "ポイント5倍", 32, "B", "#ffffff", w=220); lightbox(a, "#d8d8d8", 6)


# ================================================================ strip 楼层灯箱条 512×64（32 格）
SW_, SH_ = 512, 64
STRIPS = [  # 楼层, 类别, 店名, 底色, 字色, 楼层块色, 款式（0~3 同第一页；4 LED 点阵；5 テナント募集；6 霓虹）
    ("B1", "ダイニングバー", "Amber Room", "#2a160a", "#ffd8a0", "#d8802a", 2), ("1F", "パティスリー", "花音", "#fff4f0", "#b8405a", "#e8809a", 1),
    ("2F", "メンズ脱毛", "SMOOTH MEN", "#0e2a4a", "#ffffff", "#3ab0e8", 3), ("3F", "まつげサロン", "Lash Bloom", "#ffffff", "#c8407a", "#c8407a", 0),
    ("4F", "整体", "ほねごこち", "#eef6e8", "#2a6a2a", "#5aa84a", 1), ("5F", "そろばん教室", "たまはじき", "#ffe8a0", "#6a3a0a", "#c8781a", 0),
    ("6F", "貸会議室", "スペースK6", "#e8eaee", "#2a3a5a", "#2a3a5a", 2), ("7F", "鍼灸院", "はりきゅう凛", "#ffffff", "#1a5a6a", "#2a9aa8", 0),
    ("8F", "ヨガ", "YOGA SORA", "#f4efe6", "#6a4a2a", "#c8a06a", 1), ("2F", "韓国料理", "ハヌル食堂", "#c8161d", "#ffffff", "#ffe24a", 3),
    ("3F", "タイ料理", "ガパオ亭", "#1a6a3a", "#ffe24a", "#ffe24a", 3), ("4F", "ボードゲーム", "ダイスの森", "#3a2a1a", "#ffe0a0", "#e8a03a", 2),
    ("5F", "VRアトラクション", "VR DIVE", "#0a0a1a", "#5ff6ff", "#ff3fb0", 6), ("6F", "社交ダンス", "ステップ・ワン", "#ffffff", "#8a1a4a", "#8a1a4a", 0),
    ("7F", "司法書士", "みなと法務事務所", "#ffffff", "#1a2a4a", "#1a2a4a", 0), ("1F", "焼き菓子", "ほろほろ舎", "#f8eedc", "#7a4a1a", "#b8803a", 1),
    ("2F", "ミニシアター", "シネマ小町", "#1a0a0a", "#ffd890", "#c8161d", 2), ("3F", "レンタルスペース", "PARTY BOX", "#ff4a8a", "#ffffff", "#1a1a1a", 3),
    ("4F", "ペットサロン", "ふわもこ", "#fff6e0", "#c8702a", "#f2a04a", 1), ("5F", "ゴルフスクール", "GREEN PIT", "#1e5a2a", "#ffffff", "#a8e05a", 3),
    ("6F", "法律事務所", "ひいらぎ法律事務所", "#ffffff", "#2a2a2a", "#6a1a1a", 0), ("B2", "クラブ", "NOCTURNE", "#06060c", "#a88aff", "#ff3fb0", 6),
    ("1F", "立ち食い寿司", "すし松葉", "#f6f2e6", "#1a3a6a", "#1a3a6a", 0), ("3F", "もんじゃ焼", "ぺったん", "#ffd23a", "#6a2a0a", "#c8161d", 3),
    ("4F", "鉄板焼", "てっぱん小僧", "#1a1a1a", "#ff8a2a", "#ff8a2a", 2), ("5F", "ネイル", "atelier Pomme", "#fff0f0", "#b83a4a", "#e8707a", 1),
    ("2F", "パソコン教室", "PCひろば", "#e8f4ff", "#1a4a8a", "#2a7ad8", 0), ("6F", "カウンセリング", "こころの窓", "#f2f0fa", "#4a3a8a", "#8a7ad8", 1),
    ("7F", "バー", "BAR 灯台", "#0e1a2a", "#ffe0a0", "#d8a04a", 2), ("3F", "テナント募集", "TEL 03-0000-5521", "#ffffff", "#d81e1e", "#1a3a8a", 5),
    ("LED", "ご案内", "WELCOME ・ 本日も元気に営業中", "#0a0a0a", "#ffb02a", "#ffb02a", 4), ("8F", "展望レストラン", "スカイダイニング 雲", "#101a30", "#ffffff", "#5ab0ff", 3),
]
def _strip(fl, cat, nm, bg, fg, fc, st):
    def f(a):
        if st <= 3: return T._strip(fl, cat, nm, bg, fg, fc, st)(a)
        a.rect(0, 0, SW_, SH_, bg)
        if st == 4:      # LED 点阵跑马字：先画字，再盖一层点阵格栅
            a.t(SW_ / 2, 32, nm, 34, "B", fg, w=470); g = np.ones((SH_ * SS, SW_ * SS), np.float32); p = 4 * SS
            yy, xx = np.mgrid[0:SH_ * SS, 0:SW_ * SS]; dots = (((xx % p) - p / 2) ** 2 + ((yy % p) - p / 2) ** 2) < (p * .38) ** 2; a.mul(np.where(dots, 1.15, .35)); a.frame(0, 0, SW_, SH_, 3, "#2a2a2a")
        elif st == 5:    # テナント募集 帯
            a.rect(0, 0, 150, SH_, fc); a.t(75, 32, fl + " 空室", 28, "B", "#ffffff", w=130); a.t(164, 32, cat, 32, "B", fg, "lm", w=172); a.t(SW_ - 12, 32, nm, 20, "BSB", fc, "rm", w=160); a.frame(0, 0, SW_, SH_, 2, fc)
        else:            # 霓虹
            a.t(26, 32, fl, 30, "BSC", fc, "lm"); a.rect(78, 12, 2, 40, hx(fc, .6)); a.t(92, 32, cat, 20, "B", mx(fg, "#ffffff", .3), "lm", w=150); neon(a, SW_ - 22, 32, nm, 34, "BSB", fg, "rm", w=230, tr=.1); lightbox(a, "#2a2a34", 3)
    return f
SKIND = {"ダイニングバー": "bar", "パティスリー": "bakery", "メンズ脱毛": "beauty", "まつげサロン": "beauty", "整体": "clinic", "そろばん教室": "cram_school", "貸会議室": "office", "鍼灸院": "clinic", "ヨガ": "gym",
         "韓国料理": "restaurant", "タイ料理": "restaurant", "ボードゲーム": "hobby", "VRアトラクション": "game_center", "社交ダンス": "dance", "司法書士": "office", "焼き菓子": "bakery", "ミニシアター": "cinema",
         "レンタルスペース": "office", "ペットサロン": "pet", "ゴルフスクール": "gym", "法律事務所": "office", "クラブ": "live_house", "立ち食い寿司": "sushi", "もんじゃ焼": "restaurant", "鉄板焼": "restaurant",
         "ネイル": "nail", "パソコン教室": "school", "カウンセリング": "clinic", "バー": "bar", "テナント募集": "tenant_wanted", "ご案内": "led", "展望レストラン": "restaurant"}
for _r in STRIPS: sign("strip", "%s %s %s" % _r[:3], SKIND[_r[1]], _r[3], [] if _r[6] in (4, 5) else [_r[2]])(_strip(*_r))


# ================================================================ sq 方形 256×256（16 格）：伸出招牌面、窗贴、立牌
QW = 256

@sign("sq", "歯科 しらかば 袖看板", "dentist_proj", "#2a8ad8", ["しらかば"])
def _(a):
    a.rect(0, 0, QW, QW, ["#3a9ae8", "#1a6ab8"]); a.ell(128, 96, 66, 66, "#ffffff"); ic_tooth(a, 128, 102, 44, "#3a9ae8")
    a.t(128, 192, "歯科", 52, "B", "#ffffff", tr=.3); a.t(128, 234, "しらかば", 24, "B", "#d8f0ff"); lightbox(a, "#c8ccd2", 3)

@sign("sq", "理容 さかもと", "barber", "#ffffff", ["さかもと"])
def _(a):
    a.rect(0, 0, QW, QW, "#ffffff"); a.rr(18, 14, 62, 228, 30, "#e8e8ec")
    for i in range(12): a.poly([(24, 14 + i * 22), (74, 34 + i * 22), (74, 46 + i * 22), (24, 26 + i * 22)], "#d81e1e" if i % 2 == 0 else "#1a3ab8")
    a.rr(18, 14, 62, 228, 30, None, 3, "#a8a8b0"); a.t(170, 82, "理容", 58, "B", "#1a1a1a"); a.t(170, 160, "さかもと", 34, "B", "#1a3ab8", w=150); a.t(170, 212, "BARBER", 26, "BSB", "#d81e1e", tr=.15); edge(a)

@sign("sq", "テナント募集 パネル", "tenant_panel", "#ffffff", [])
def _(a):
    a.rect(0, 0, QW, QW, "#ffffff"); a.rect(0, 0, QW, 12, "#1a3a8a"); a.t(128, 66, "テナント", 54, "B", "#d81e1e", w=226); a.t(128, 126, "募集", 62, "B", "#d81e1e")
    a.rect(20, 166, 216, 3, "#1a3a8a"); a.t(128, 196, "2F 約20坪", 28, "B", "#1a3a8a"); a.t(128, 232, "03-0000-7731", 26, "BSB", "#1a1a1a"); M.wear(a, 51, .03)

@sign("sq", "物件チラシ 1LDK", "flyer", "#ffffff", [])
def _(a):
    a.rect(0, 0, QW, QW, "#ffffff"); a.rect(0, 0, QW, 46, "#e8380d"); a.t(128, 23, "新着物件!", 30, "B", "#ffffff")
    plan(a, 14, 60, 118, 118, "#3a3a3a", "#fffbe8"); a.t(194, 82, "1LDK", 36, "BSB", "#1a5ab8"); a.t(194, 132, "12.8", 46, "BSB", "#e8380d"); a.t(194, 168, "万円", 22, "B", "#e8380d")
    a.t(128, 214, "駅徒歩4分 ・ 2019年築", 22, "B", "#1a1a1a", w=230); a.t(128, 242, "ゆずりは不動産", 18, "B", "#2a8a4a")

@sign("sq", "飲み放題 POP", "pop_drink", "#ffe23a", [])
def _(a):
    a.rect(0, 0, QW, QW, "#ffe23a"); burst(a, 128, 128, 124, "#d81e1e", 18, .86); a.ell(128, 128, 98, 98, "#ffe23a")
    a.t(128, 76, "2時間", 34, "B", "#d81e1e"); a.t(128, 130, "飲み放題", 52, "B", "#1a1a1a", w=180); a.t(128, 188, "¥1,500", 42, "BSB", "#d81e1e")
    return a.mask(lambda d: d.polygon([(128 * SS + 124 * SS * (1 if i % 2 == 0 else .86) * math.cos(i * math.pi / 18), 128 * SS + 124 * SS * (1 if i % 2 == 0 else .86) * math.sin(i * math.pi / 18)) for i in range(36)], fill=255))

@sign("sq", "営業中 木札", "open_wood", "#8a5a2a", [])
def _(a):
    M.wood(a, 0, 0, QW, QW, "#a06a34", 3, True, .2, 61); a.rr(14, 14, 228, 228, 10, None, 3, "#4a2a10")
    a.t(128, 112, "営業中", 72, "SB", "#2a1608", w=210, rough=.25); a.rect(40, 168, 176, 2, "#4a2a10"); a.t(128, 206, "OPEN 11:30", 30, "BSB", "#2a1608"); edge(a, 1.12, .7)

@sign("sq", "牛たん すずらん ロゴ", "decal_logo", "#1a1a1a", ["すずらん"])
def _(a):
    a.rect(0, 0, QW, QW, "#1a1a1a"); a.ell(128, 128, 120, 120, "#1a1a1a"); a.ring(128, 128, 110, 4, "#d8b25a"); ic_flame = T.ic_flame; ic_flame(a, 128, 82, 40, "#e8401c", "#ffc23a")
    a.t(128, 150, "牛たん", 52, "B", "#ffffff"); a.t(128, 204, "すずらん", 30, "B", "#d8b25a")
    return a.mask(lambda d: d.ellipse([8 * SS, 8 * SS, 248 * SS, 248 * SS], fill=255))

@sign("sq", "質 まるきん", "pawn", "#1a3a8a", ["まるきん"])
def _(a):
    a.rect(0, 0, QW, QW, ["#1e44a0", "#122a6a"]); a.ell(128, 106, 84, 84, "#ffffff"); a.t(128, 106, "質", 110, "SB", "#122a6a")
    a.t(128, 222, "まるきん", 40, "B", "#ffffff"); lightbox(a, "#c8ccd2", 3)

@sign("sq", "合鍵 カギの助", "key_shop", "#f2a81a", ["カギの助"])
def _(a):
    a.rect(0, 0, QW, QW, "#f2b21a"); a.rr(12, 12, 232, 232, 16, None, 4, "#1a1a1a"); T.ic_key(a, 128, 84, 72, "#1a1a1a", "#f2b21a")
    a.t(128, 160, "合鍵", 50, "B", "#1a1a1a"); a.t(128, 214, "カギの助 ・ 靴修理", 24, "B", "#1a1a1a", w=210); lightbox(a, "#6a6a6a", 3)

@sign("sq", "コインランドリー あわあわ", "laundry", "#3ab0e8", ["あわあわ"])
def _(a):
    a.rect(0, 0, QW, QW, ["#4ac0f0", "#2a8ad8"]); M.ic_washer(a, 128, 88, 60, "#ffffff", "#2a8ad8", "#8ae0ff"); g = seed("awa")
    for i in range(8): a.ring(g.uniform(20, 236), g.uniform(16, 130), g.uniform(5, 12), 2, hx("#ffffff", .8))
    a.t(128, 180, "コインランドリー", 30, "B", "#ffffff", w=220); a.t(128, 222, "あわあわ 24h", 30, "B", "#fff35a", w=220); lightbox(a, "#c8ccd2", 3)

@sign("sq", "喫煙所 案内", "smoking_area", "#ffffff", [])
def _(a):
    a.rect(0, 0, QW, QW, "#1a6a3a"); a.rr(14, 14, 228, 228, 12, None, 3, "#ffffff"); a.rr(60, 64, 120, 22, 4, "#ffffff"); a.rect(166, 64, 14, 22, "#f2902a")
    for i in range(3): a.curve([(190 + i * 12, 54), (184 + i * 12, 40), (194 + i * 12, 26)], 3, hx("#ffffff", .8))
    a.t(128, 150, "喫煙所", 56, "B", "#ffffff"); a.t(128, 208, "SMOKING AREA →", 22, "BSB", "#bff0c8", tr=.02, w=196); edge(a)

@sign("sq", "らーめん 豚丸 袖看板", "ramen_proj", "#d81e1e", ["豚丸"])
def _(a):
    a.rect(0, 0, QW, QW, "#f8f2e4"); a.ell(128, 128, 122, 122, "#d81e1e"); a.ell(128, 128, 108, 108, "#f8f2e4"); a.ell(128, 128, 100, 100, "#d81e1e")
    a.t(128, 96, "らーめん", 36, "B", "#ffffff"); a.t(128, 160, "豚丸", 76, "SB", "#ffffff", rough=.2)
    return a.mask(lambda d: d.ellipse([6 * SS, 6 * SS, 250 * SS, 250 * SS], fill=255))

@sign("sq", "キャッシュレス OK 窓貼り", "decal_pay", "#ffffff", [])
def _(a):
    a.rect(0, 0, QW, QW, "#ffffff"); a.rr(8, 8, 240, 240, 18, None, 4, "#2a6ad8"); a.t(128, 54, "キャッシュレス", 32, "B", "#2a6ad8", w=220); a.t(128, 98, "決済OK", 40, "B", "#1a1a1a")
    for i, (c, t) in enumerate((("#2a6ad8", "CARD"), ("#e8380d", "QR"), ("#1a9a5a", "IC"))):
        x = 50 + i * 78; a.rr(x - 34, 134, 68, 46, 8, c); a.t(x, 157, t, 22, "BSB", "#ffffff")
    a.t(128, 216, "各種お使いいただけます", 22, "B", "#3a3a3a", w=220)

@sign("sq", "もみほぐし ゆるり 立て看板", "massage", "#f6efe0", ["ゆるり"])
def _(a):
    a.rect(0, 0, QW, QW, ["#faf4e8", "#ecdcc0"]); a.rect(0, 0, QW, 58, "#6a4a2a"); a.t(128, 29, "もみほぐし ゆるり", 30, "B", "#fff4dc", w=226)
    for i, (m, p) in enumerate((("30分", "¥2,980"), ("60分", "¥4,980"), ("足つぼ", "¥3,300"))):
        y = 94 + i * 50; a.t(28, y, m, 30, "B", "#4a2a10", "lm"); a.t(228, y, p, 34, "BSB", "#c8401c", "rm"); a.rect(28, y + 22, 200, 1.5, hx("#6a4a2a", .4))
    a.t(128, 240, "すぐご案内できます", 18, "B", "#6a4a2a"); edge(a, 1.06, .75)

@sign("sq", "金券 高価買取 丸", "ticket_buy", "#e60012", [])
def _(a):
    a.rect(0, 0, QW, QW, "#e60012"); a.ell(128, 128, 124, 124, "#e60012"); a.ring(128, 128, 112, 5, "#fff100")
    a.t(128, 80, "金券", 52, "B", "#fff100"); a.t(128, 140, "高価買取", 46, "B", "#ffffff", w=184); a.t(128, 190, "商品券 ・ 切手", 22, "B", "#fff100", w=150)
    return a.mask(lambda d: d.ellipse([4 * SS, 4 * SS, 252 * SS, 252 * SS], fill=255))

@sign("sq", "Café Nido 袖看板", "cafe_proj", "#2a1a10", ["Nido", "ニド"])
def _(a):
    a.rect(0, 0, QW, QW, "#2a1a10"); a.rr(10, 10, 236, 236, 118, "#2a1a10"); ic_cup2(a, 128, 96, 62, "#fff4dc", "#c8904a")
    for i in range(3): a.curve([(108 + i * 20, 40), (102 + i * 20, 26), (112 + i * 20, 12)], 4, hx("#fff4dc", .7))
    a.t(128, 182, "Café Nido", 38, "SGI", "#fff4dc", w=176); a.t(128, 222, "カフェ ニド", 22, "B", "#c8904a")
    return a.mask(lambda d: d.rounded_rectangle([10 * SS, 10 * SS, 246 * SS, 246 * SS], 118 * SS, fill=255))


# ================================================================ 组装
def draw_cell(cat, k):
    x, y, w, h = cells(cat)[k]; name, kind, fn, bg = REG[cat][k]; a = A(w, h, bg); al = fn(a)
    rgb = T.tone(a.done())
    if al is None: alpha = np.full((h, w), 255, np.uint8)
    else:
        alpha = cv2.resize(np.asarray(al, np.float32), (w, h), interpolation=cv2.INTER_AREA).astype(np.uint8)
        rgb = T.bleed(rgb, alpha)
    im = np.dstack([rgb, alpha]); inner = im[BL:h - BL, BL:w - BL]
    return cv2.copyMakeBorder(inner, BL, BL, BL, BL, cv2.BORDER_REPLICATE)

def check():
    for c in CAT:
        n = CAT[c][4] * CAT[c][5]
        if len(REG[c]) != n: raise SystemExit("%s 要 %d 格，现有 %d" % (c, n, len(REG[c])))
    names = [n for c in CAT for n, *_ in REG[c]]; p1 = [n for c in CAT for n, *_ in T.REG[c]]
    dup = {n for n in names if names.count(n) > 1} | (set(names) & set(p1))
    if dup: raise SystemExit("格名重名：%s" % dup)
    bd = {b for b in BRANDS if BRANDS.count(b) > 1}
    if bd: raise SystemExit("本页店名重名：%s" % bd)
    src1 = open(HERE + "/tex_sign.py", encoding="utf-8").read()
    hit = [b for b in BRANDS if b in src1]
    if hit: raise SystemExit("和第一页撞名：%s" % hit)
    return len(BRANDS)

def main():
    nb = check(); print("店名", nb, "个，不重样", flush=True)
    only = next((q[7:].split(",") for q in sys.argv if q.startswith("--only=")), None)
    if only and os.path.exists(OUT): big = np.asarray(Image.open(OUT).convert("RGBA")).copy()
    else: big = np.zeros((N, N, 4), np.uint8); only = None
    for c in CAT:
        if only and c not in only: continue
        for k, (x, y, w, h) in enumerate(cells(c)): big[y:y + h, x:x + w] = draw_cell(c, k)
        print("画完", c, len(REG[c]), flush=True)
    for p, im in ((OUT, big), (OUT_S, T.small(big))):
        tmp = p + ".tmp%d.png" % os.getpid(); Image.fromarray(im, "RGBA").save(tmp, optimize=True); os.replace(tmp, p)
    js = {"size": N, "page": 2, "layers": {"lit": 102, "unlit": 103}, "cells": {c: cells(c) for c in CAT}, "names": {c: [r[0] for r in REG[c]] for c in CAT}, "kinds": {c: [r[1] for r in REG[c]] for c in CAT}, "night": NIGHT}
    open(JS, "w", encoding="utf-8", newline="\n").write(json.dumps(js, ensure_ascii=False, indent=1))
    for p in (OUT, OUT_S): T.write_import(p)
    print("ok", os.path.getsize(OUT) // 1024, "KB /", os.path.getsize(OUT_S) // 1024, "KB"); [print("换字体", k, *v) for k, v in M.SWAP.items()]
    if "--preview" in sys.argv: preview(big)

def preview(big):
    """整张缩图 + 每类放大（带标签）→ _shots/preview/hr_sign2_preview.jpg；分类放大另存 hr_sign2_z_<类>.jpg；
       「游戏距离」：整张缩到 1/8 再放回 2 倍（大约是街上 20~40 米看一块店招的像素量）→ hr_sign2_far.jpg"""
    def flat(im):
        a = im[..., 3:].astype(np.float32) / 255; chk = ((np.indices(im.shape[:2]).sum(0) // 16) % 2 * 40 + 180)[..., None].astype(np.float32)
        return (im[..., :3] * a + chk * (1 - a)).astype(np.uint8)
    def lab(img, txt):
        o = A(img.shape[1], 40, "#202020"); o.t(10, 20, txt, 24, "B", "#ffffff", "lm"); return np.vstack([o.done(), img])
    fb = flat(big); whole = lab(cv2.resize(fb, (2048, 2048), interpolation=cv2.INTER_AREA), "hr_sign2.png 全图（4096² → 2048）")
    os.makedirs(PREV, exist_ok=True); parts = [whole]
    for c, (x0, y0, w, h, nc, nr) in CAT.items():
        crop = fb[y0:y0 + h * nr, x0:x0 + w * nc]; s = 2048 / crop.shape[1]; z = cv2.resize(crop, (2048, int(crop.shape[0] * s)), interpolation=cv2.INTER_AREA)
        z = lab(z, "%s  %d 格  %d×%d" % (c, nc * nr, w, h)); parts.append(z)
        cv2.imencode(".jpg", z[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 88])[1].tofile(PREV + "hr_sign2_z_%s.jpg" % c)
    cv2.imencode(".jpg", np.vstack(parts)[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 85])[1].tofile(PREV + "hr_sign2_preview.jpg")
    far = cv2.resize(cv2.resize(fb, (512, 512), interpolation=cv2.INTER_AREA), (1024, 1024), interpolation=cv2.INTER_LINEAR)
    cv2.imencode(".jpg", far[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 88])[1].tofile(PREV + "hr_sign2_far.jpg")


if __name__ == "__main__": main()
