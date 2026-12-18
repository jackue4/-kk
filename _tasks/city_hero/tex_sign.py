"""HR 招牌图集（DESIGN.md §3 契约）→ content/map_shibuya/textures/hr_sign.png（PC 4096² RGBA）+ hr_sign_s.png（手机 2048²）+ _tasks/city_hero/sign_atlas.json。
   用法：python _tasks/city_hero/tex_sign.py [--only=wide,big,…] [--preview]
   版式（像素以 4096 计）：wide 4×8 格 1024×256 / big 4×2 格 1024×512 / blade 8×1 格 256×1024 / strip 4×8 格 512×64 / sq 8×2 格 256×256。
   每格按 SS=2 倍画再缩小，四周 2 像素复制出血。店名、品牌、线路名全部自编；字体只用 Noto Sans SC / 思源（OFL）和 Windows 自带的 Impact、Bahnschrift、Segoe UI、Century Gothic、Arial Black。
   画布 / 写字 / 小图标借用 _tasks/city_machi/tex_sign.py 的 A 类（按路径载入，不改它）。"""
import os, sys, json, math, importlib.util
import numpy as np, cv2
from PIL import Image, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.abspath(HERE + "/../.."); TEX = ROOT + "/content/map_shibuya/textures/"
OUT = TEX + "hr_sign.png"; OUT_S = TEX + "hr_sign_s.png"; JS = HERE + "/sign_atlas.json"; PREV = ROOT + "/_shots/preview/"
_sp = importlib.util.spec_from_file_location("mc_tex_sign", ROOT + "/_tasks/city_machi/tex_sign.py"); M = importlib.util.module_from_spec(_sp); _sp.loader.exec_module(M)
M.SS = SS = 2
A, hx, mx, seed, smooth, TAU = M.A, M.hx, M.mx, M.seed, M.smooth, math.tau
N = 4096; BL = 2
sys.stdout.reconfigure(encoding="utf-8")

# ---------------------------------------------------------------- 字体：N/M/B 思源黑体三档、SB 思源宋体特粗、H 思源黑体 CN；拉丁：IM Impact、AB Arial Black、BS* Bahnschrift 各字重、SG* Segoe UI、GT* Century Gothic
M.FF.update({"IM": "impact.ttf", "AB": "ariblk.ttf", "SG": "segoeuib.ttf", "SGI": "segoeuiz.ttf", "SGL": "segoeuil.ttf", "SGS": "segoeuisl.ttf", "SGR": "segoeui.ttf",
             "GT": "GOTHIC.TTF", "GTB": "GOTHICB.TTF", "GTI": "GOTHICBI.TTF"})
BSV = {"BS": "Regular", "BSL": "Light", "BSB": "Bold", "BSC": "Bold Condensed", "BSSC": "Bold SemiCondensed", "BSS": "SemiBold", "BSLC": "Light Condensed"}
for _k in BSV: M.FF[_k] = "bahnschrift.ttf"
def _font(k, px):
    q = (k, int(px))
    if q not in M._fc:
        f = ImageFont.truetype(M.FD + M.FF[k], max(4, int(px)))
        if k in BSV: f.set_variation_by_name(BSV[k])
        M._fc[q] = f
    return M._fc[q]
M.font = _font

# ---------------------------------------------------------------- 版式
CAT = {"wide": (0, 0, 1024, 256, 4, 8), "big": (0, 2048, 1024, 512, 4, 2), "blade": (0, 3072, 256, 1024, 8, 1), "strip": (2048, 3072, 512, 64, 4, 8), "sq": (2048, 3584, 256, 256, 8, 2)}
NIGHT = {"wide": 1.0, "strip": 1.0, "blade": 1.0, "big": 0.6, "sq": 0.3}
def cells(cat):
    x0, y0, w, h, nc, nr = CAT[cat]; return [[x0 + (k % nc) * w, y0 + (k // nc) * h, w, h] for k in range(nc * nr)]
REG = {c: [] for c in CAT}
def sign(cat, name, kind, bg="#ffffff"):
    def f(fn): REG[cat].append((name, kind, fn, bg)); return fn
    return f


# ================================================================ 小图标（坐标都是成品像素，r = 半径）
def poly_r(a, x, y, r, P, col, rot=0.0):
    c, s = math.cos(rot), math.sin(rot); a.poly([(x + r * (u * c - v * s), y + r * (u * s + v * c)) for u, v in P], col)
def ic_pill(a, x, y, r, c1, c2):
    a.line([(x - r * .5, y + r * .5), (x, y)], r * .62, c1); a.line([(x, y), (x + r * .5, y - r * .5)], r * .62, c2); a.line([(x - r * .02, y + r * .02), (x + r * .02, y - r * .02)], r * .62, c2, False)
def ic_shirt(a, x, y, r, c):
    poly_r(a, x, y, r, [(-.35, -.8), (-.12, -.68), (.12, -.68), (.35, -.8), (1, -.42), (.78, -.05), (.52, -.2), (.52, .85), (-.52, .85), (-.52, -.2), (-.78, -.05), (-1, -.42)], c)
def ic_shoe(a, x, y, r, c, sole, lace):
    a.poly(smooth([(x + u * r, y + v * r) for u, v in ((-1, .35), (-1, -.35), (-.75, -.55), (-.35, -.5), (-.05, -.18), (.55, -.05), (1, .12), (1.05, .35))], 6), c)
    a.rr(x - r * 1.05, y + r * .3, r * 2.12, r * .26, r * .12, sole); [a.line([(x - r * (.5 - i * .18), y - r * (.38 - i * .06)), (x - r * (.3 - i * .18), y - r * (.12 - i * .05))], r * .07, lace) for i in range(4)]
def ic_bank(a, x, y, r, c):
    a.poly([(x - r, y - r * .42), (x, y - r * .95), (x + r, y - r * .42)], c); a.rect(x - r, y - r * .38, r * 2, r * .14, c); a.rect(x - r * 1.05, y + r * .72, r * 2.1, r * .2, c)
    for i in range(4): a.rect(x - r * .8 + i * r * .48, y - r * .18, r * .2, r * .84, c)
def ic_phone(a, x, y, r, c, scr):
    a.rr(x - r * .55, y - r, r * 1.1, r * 2, r * .18, c); a.rr(x - r * .45, y - r * .82, r * .9, r * 1.56, r * .06, scr); a.rr(x - r * .16, y - r * .94, r * .32, r * .06, r * .03, scr)
def ic_pad(a, x, y, r, c, bg):
    a.ell(x - r * .6, y + r * .1, r * .5, r * .55, c); a.ell(x + r * .6, y + r * .1, r * .5, r * .55, c); a.rr(x - r * .7, y - r * .45, r * 1.4, r * .85, r * .3, c)
    a.rect(x - r * .78, y - r * .1, r * .4, r * .12, bg); a.rect(x - r * .64, y - r * .24, r * .12, r * .4, bg)
    for u, v in ((.55, -.18), (.75, .02), (.35, .02), (.55, .22)): a.ell(x + u * r, y + v * r, r * .09, r * .09, bg)
def ic_bolt(a, x, y, r, c): poly_r(a, x, y, r, [(.15, -1), (-.55, .1), (-.05, .1), (-.2, 1), (.55, -.2), (.05, -.2), (.35, -1)], c)
def ic_film(a, x, y, r, c, bg):
    a.ell(x, y, r, r, c); [a.ell(x + r * .55 * math.cos(t), y + r * .55 * math.sin(t), r * .2, r * .2, bg) for t in np.linspace(0, TAU, 6)[:5] - math.pi / 2]; a.ell(x, y, r * .1, r * .1, bg)
def ic_key(a, x, y, r, c, bg):
    a.ell(x - r * .55, y, r * .42, r * .42, c); a.ell(x - r * .55, y, r * .18, r * .18, bg); a.rect(x - r * .2, y - r * .09, r * 1.2, r * .18, c); a.rect(x + r * .6, y, r * .14, r * .36, c); a.rect(x + r * .85, y, r * .14, r * .26, c)
def ic_dumbbell(a, x, y, r, c):
    a.rect(x - r * .7, y - r * .07, r * 1.4, r * .14, c)
    for q in (-1, 1): a.rr(x + q * r * .62 - r * .1, y - r * .5, r * .2, r, r * .05, c); a.rr(x + q * r * .86 - r * .09, y - r * .36, r * .18, r * .72, r * .05, c)
def ic_note(a, x, y, r, c):
    a.ell(x - r * .45, y + r * .55, r * .3, r * .22, c); a.ell(x + r * .45, y + r * .4, r * .3, r * .22, c); a.rect(x - r * .2, y - r * .7, r * .12, r * 1.25, c); a.rect(x + r * .7, y - r * .85, r * .12, r * 1.25, c)
    a.poly([(x - r * .2, y - r * .7), (x + r * .82, y - r * .85), (x + r * .82, y - r * .6), (x - r * .2, y - r * .45)], c)
def ic_crepe(a, x, y, r, cone, cream, fruit):
    a.ell(x, y - r * .35, r * .62, r * .5, cream); a.ell(x - r * .35, y - r * .52, r * .2, r * .2, fruit); a.ell(x + r * .25, y - r * .62, r * .17, r * .17, fruit); a.ell(x + r * .05, y - r * .25, r * .15, r * .15, "#f4c242")
    a.poly([(x - r * .66, y - r * .2), (x + r * .66, y - r * .2), (x, y + r)], cone); [a.line([(x - r * (.5 - i * .25), y - r * .15), (x + r * (.1 - i * .02), y + r * .72)], r * .04, mx(cone, "#000000", .25)) for i in range(4)]
def ic_boba(a, x, y, r, cup, tea, pearl):
    a.line([(x + r * .1, y - r * .55), (x + r * .32, y - r * 1.05)], r * .14, "#f05a7a"); a.poly([(x - r * .55, y - r * .55), (x + r * .55, y - r * .55), (x + r * .42, y + r), (x - r * .42, y + r)], cup)
    a.poly([(x - r * .5, y - r * .3), (x + r * .5, y - r * .3), (x + r * .4, y + r * .92), (x - r * .4, y + r * .92)], tea); a.rr(x - r * .66, y - r * .66, r * 1.32, r * .16, r * .06, cup)
    for u, v in ((-.25, .7), (0, .75), (.25, .7), (-.12, .52), (.13, .52)): a.ell(x + u * r, y + v * r, r * .1, r * .1, pearl)
def ic_flame(a, x, y, r, c1, c2):
    F = [(0, -1), (.3, -.55), (.55, -.6), (.62, .15), (.4, .62), (0, .8), (-.4, .62), (-.62, .15), (-.45, -.35), (-.25, -.1)]
    a.blob([(x + u * r, y + v * r) for u, v in F], c1, 6); a.blob([(x + u * r * .55, y + r * .25 + v * r * .55) for u, v in F], c2, 6)
def ic_glasses(a, x, y, r, c):
    a.ring(x - r * .52, y, r * .4, r * .1, c); a.ring(x + r * .52, y, r * .4, r * .1, c); a.arc(x, y + r * .02, r * .15, 200, 340, r * .08, c); a.line([(x - r * .92, y - r * .1), (x - r * 1.1, y - r * .2)], r * .08, c); a.line([(x + r * .92, y - r * .1), (x + r * 1.1, y - r * .2)], r * .08, c)
def ic_burger(a, x, y, r):
    a.pie(x, y - r * .1, r * .85, 180, 360, "#e3a23e", r * .65); a.rr(x - r * .9, y, r * 1.8, r * .16, r * .08, "#6cbf3c"); a.rr(x - r * .88, y + r * .14, r * 1.76, r * .26, r * .12, "#6a3a1c"); a.rr(x - r * .85, y + r * .42, r * 1.7, r * .28, r * .12, "#e3a23e")
    for u, v in ((-.4, -.45), (0, -.6), (.35, -.4), (-.1, -.3)): a.ell(x + u * r, y + v * r, r * .05, r * .03, "#fff5d8")
def ic_bubble(a, x, y, r, c):
    a.rr(x - r, y - r * .7, r * 2, r * 1.2, r * .35, c); a.poly([(x - r * .45, y + r * .4), (x - r * .1, y + r * .4), (x - r * .55, y + r * .9)], c)
def ic_bean(a, x, y, r, c, ln, rot=-.6):
    P = [(math.cos(t) * .62, math.sin(t)) for t in np.linspace(0, TAU, 24, endpoint=False)]; poly_r(a, x, y, r, P, c, rot)
    cs, sn = math.cos(rot), math.sin(rot); a.curve([(x + r * (u * cs - v * sn), y + r * (u * sn + v * cs)) for u, v in ((.05, -.8), (-.15, -.3), (.15, .3), (-.05, .8))], r * .11, ln)
def ic_pinwheel(a, x, y, r, cols):
    for i in range(4):
        t = i * math.pi / 2; c, s = math.cos(t), math.sin(t); P = [(0, 0), (0, -1), (.7, -.3)]; a.poly([(x + r * (u * c - v * s), y + r * (u * s + v * c)) for u, v in P], cols[i % len(cols)])
    a.ell(x, y, r * .1, r * .1, "#ffffff")
def ic_scissors(a, x, y, r, c, bg):
    a.line([(x - r * .55, y - r * .85), (x + r * .3, y + r * .25)], r * .13, c); a.line([(x + r * .55, y - r * .85), (x - r * .3, y + r * .25)], r * .13, c)
    for q in (-1, 1): a.ring(x + q * r * .42, y + r * .55, r * .25, r * .1, c)
def ic_sushi(a, x, y, r):
    a.rr(x - r * .8, y - r * .05, r * 1.6, r * .6, r * .28, "#fbf8f0"); a.poly(smooth([(x - r * .95, y + r * .05), (x - r * .7, y - r * .4), (x + r * .6, y - r * .45), (x + r * 1.05, y - r * .05), (x + r * .3, y + r * .02)], 6), "#f06a3c")
    [a.line([(x - r * (.5 - i * .32), y - r * .38), (x - r * (.62 - i * .32), y - r * .02)], r * .07, "#fbd0b8") for i in range(4)]
def ic_ring(a, x, y, r, c, gem):
    a.ring(x, y + r * .35, r * .55, r * .12, c); poly_r(a, x, y - r * .45, r * .45, [(-.8, -.3), (-.4, -.75), (.4, -.75), (.8, -.3), (0, .7)], gem)
def ic_orbit(a, x, y, r, c, ring_c):
    a.ell(x, y, r * .5, r * .5, c); a.arc(x, y, r, -30, 210, r * .1, ring_c, r * .36); a.ell(x + r * .9, y - r * .2, r * .12, r * .12, ring_c)
def ic_globe(a, x, y, r, c, bg):
    a.ell(x, y, r, r, c); a.ell(x, y, r * .86, r * .86, bg); a.ring(x, y, r * .86, r * .06, c); a.arc(x, y, r * .86, -90, 90, r * .07, c, r * .86); a.rect(x - r * .03, y - r * .86, r * .07, r * 1.72, c)
    a.arc(x, y, r * .4, -90, 270, r * .07, c, r * .86); a.rect(x - r * .86, y - r * .035, r * 1.72, r * .07, c)
def ic_bed(a, x, y, r, c):
    a.rect(x - r, y - r * .6, r * .14, r * 1.3, c); a.rect(x - r, y + r * .2, r * 2, r * .2, c); a.rect(x + r * .86, y, r * .14, r * .7, c); a.rr(x - r * .76, y - r * .2, r * .45, r * .32, r * .1, c); a.rr(x - r * .22, y - r * .35, r * 1.08, r * .5, r * .12, c)
def ic_bag(a, x, y, r, c, bg):
    a.rr(x - r * .7, y - r * .45, r * 1.4, r * 1.35, r * .1, c); a.arc(x, y - r * .45, r * .35, 180, 360, r * .1, c); a.ell(x - r * .35, y - r * .2, r * .06, r * .06, bg); a.ell(x + r * .35, y - r * .2, r * .06, r * .06, bg)
def ic_star(a, x, y, r, c): M.star(a, x, y, r, c)


def lightbox(a, c="#c9ccd2", b=6.0): M.lightbox(a, c, b)
def edge(a, hi=1.10, lo=.72): M.edge(a, hi, lo, 2.0)
def pill(a, x, y, w, h, col, txt, tc, f="B", size=None, tr=0.0, r=None):
    a.rr(x, y, w, h, h / 2 if r is None else r, col); a.t(x + w / 2, y + h / 2, txt, size or h * .6, f, tc, tr=tr, w=w - h * .6)
def burst(a, x, y, r, col, n=16, k=.8, rot=0.0):
    a.poly([(x + r * (1 if i % 2 == 0 else k) * math.cos(rot + i * math.pi / n), y + r * (1 if i % 2 == 0 else k) * math.sin(rot + i * math.pi / n)) for i in range(2 * n)], col)
def scallop(a, y, w, r, col, down=True):
    for i in range(int(w / (2 * r)) + 2): a.pie(i * 2 * r + r, y, r, 0 if down else 180, 180 if down else 360, col)
def stripes(a, x, y, w, h, cols):
    hh = h / len(cols)
    for i, c in enumerate(cols): a.rect(x, y + i * hh, w, hh + .5, c)


# ================================================================ wide 横招牌 1024×256（32 格）
W, H = 1024, 256

@sign("wide", "STELLA FRONT", "bldg_name", "#101216")
def _(a):
    a.rect(0, 0, W, H, ["#1c2028", "#0b0d12"]); a.rect(0, 20, W, 2, "#3a404c"); a.rect(0, 234, W, 2, "#3a404c")
    ic_star(a, 112, 118, 58, "#f4f1e8"); a.ring(112, 122, 82, 4, "#c8a964")
    a.t(220, 112, "STELLA FRONT", 112, "BSSC", "#f7f5ef", "lm", tr=.16, w=760, fit=True); a.t(222, 196, "ステラフロント   SHOPS & CAFÉ   B1F–7F", 30, "M", "#c8a964", "lm", tr=.12, w=740)
    lightbox(a, "#2a2e36", 5)

@sign("wide", "ORBIT GATE", "bldg_name", "#f5f4f0")
def _(a):
    a.rect(0, 0, W, H, ["#fbfaf7", "#e9e8e2"]); a.rect(0, 0, W, 14, "#d8262e"); a.rect(0, 242, W, 14, "#d8262e")
    a.arc(132, 128, 92, 180, 360, 7, "#1c2230", 30); a.ell(132, 128, 52, 52, "#d8262e"); a.arc(132, 128, 92, 0, 180, 7, "#1c2230", 30); a.ell(214, 114, 10, 10, "#1c2230")
    a.t(260, 106, "ORBIT GATE", 118, "GTB", "#1c2230", "lm", tr=.06, w=720, fit=True); a.t(262, 196, "オービットゲート  ・  屋上展望テラス 7F", 34, "B", "#d8262e", "lm", tr=.04, w=720)
    lightbox(a)

@sign("wide", "そらまめ珈琲", "cafe", "#f4ead6")
def _(a):
    a.rect(0, 0, W, H, ["#f7eedd", "#ecdcc0"]); a.rr(14, 14, W - 28, H - 28, 18, None, 4, "#6b4226"); a.rr(26, 26, W - 52, H - 52, 12, None, 1.5, "#6b4226")
    a.ell(132, 128, 82, 82, "#6b4226"); ic_bean(a, 112, 128, 44, "#f7eedd", "#6b4226", -.5); ic_bean(a, 156, 124, 34, "#e3b277", "#6b4226", .4)
    a.t(246, 104, "そらまめ珈琲", 92, "B", "#4a2c18", "lm", tr=.06, w=470, fit=True); a.t(248, 186, "SORAMAME COFFEE", 40, "GTB", "#9a6a3e", "lm", tr=.2, w=470, fit=True)
    a.rect(752, 58, 2, 140, "#9a6a3e"); a.t(870, 86, "自家焙煎", 38, "B", "#4a2c18", w=210); a.t(870, 138, "7:00–23:00", 32, "BSB", "#6b4226", w=210); a.t(870, 182, "1F ・ 駅前店", 28, "M", "#9a6a3e", w=210); edge(a, 1.08, .7)

@sign("wide", "ドラッグ ハルカゼ", "drug", "#ffffff")
def _(a):
    a.rect(0, 0, W, H, "#ffffff"); a.rect(0, 0, 236, H, ["#e8302a", "#c81e1c"]); a.t(118, 120, "薬", 168, "B", "#ffffff")
    a.rect(236, 206, W - 236, 50, "#1f8a4c"); a.t(630, 231, "化粧品 ・ 日用品 ・ 処方せん受付", 32, "B", "#ffffff", tr=.08, w=740)
    a.t(270, 70, "ドラッグ", 44, "B", "#1f8a4c", "lm", tr=.1); a.t(268, 142, "ハルカゼ", 104, "B", "#16683a", "lm", tr=.02, w=500, fit=True)
    a.rr(800, 40, 196, 140, 14, "#ffe03a"); a.t(898, 84, "毎日", 40, "B", "#c81e1c"); a.t(898, 142, "安い!", 62, "B", "#c81e1c"); lightbox(a)

@sign("wide", "NOIR ÉTAGE", "fashion", "#0c0c0e")
def _(a):
    a.rect(0, 0, W, H, "#0d0d10"); a.frame(22, 22, W - 44, H - 44, 2, "#bfbfc4")
    a.t(W / 2, 110, "NOIR ÉTAGE", 104, "GT", "#f4f4f6", tr=.28, w=860)
    a.rect(330, 166, 364, 1.5, "#8c8c94"); a.t(W / 2, 200, "WOMEN  /  MEN  /  ACCESSORIES     1F – 3F", 26, "SGL", "#c8c8ce", tr=.18, w=800); edge(a, 1.2, .6)

@sign("wide", "STRIDE GARAGE", "sneakers", "#f26a1b")
def _(a):
    a.rect(0, 0, W, H, ["#f7832a", "#e85512"])
    for i in range(5): a.poly([(30 + i * 40, 40), (62 + i * 40, 40), (112 + i * 40, 128), (62 + i * 40, 216), (30 + i * 40, 216), (80 + i * 40, 128)], hx("#16120f", .25 + i * .15))
    a.t(300, 98, "STRIDE GARAGE", 104, "BSC", "#16120f", "lm", sk=.22, w=690, fit=True); a.rect(300, 162, 690, 6, "#16120f")
    a.t(300, 206, "SNEAKERS & STREET", 34, "BSB", "#fff4e8", "lm", tr=.12, sk=.18); a.rr(722, 182, 270, 50, 6, "#16120f"); a.t(857, 207, "最大40%OFF", 34, "B", "#ffe04a", w=246); edge(a)

@sign("wide", "カラオケ うたまつり", "karaoke", "#250a3c")
def _(a):
    a.rect(0, 0, W, H, ["#2e0c4a", "#1a0630"]); g = seed("utamatsuri")
    for i in range(40): M.spark(a, g.uniform(10, W - 10), g.uniform(10, H - 10), g.uniform(3, 8), hx("#fff3a0", .55))
    M.ic_mic(a, 110, 130, 74, "#ffd23a", "#ffffff", -30)
    a.t(210, 70, "カラオケ", 54, "B", "#5ef0ff", "lm", tr=.14, st=[(3, "#0a5a8a")])
    a.t(206, 162, "うたまつり", 112, "B", "#ffffff", "lm", w=520, fit=True, st=[(5, "#ff3fa8"), (4, "#4a0a5a")])
    a.rr(760, 40, 236, 176, 16, "#ff3fa8"); a.t(878, 88, "1時間", 36, "B", "#ffffff"); a.t(878, 142, "¥380〜", 58, "BSB", "#fff35a"); a.t(878, 190, "24h 営業", 30, "B", "#ffffff"); lightbox(a, "#6a5a8a")

@sign("wide", "麺屋 かざぐるま", "ramen", "#141414")
def _(a):
    a.rect(0, 0, W, H, ["#1c1b1b", "#0e0d0d"]); a.rect(0, 0, W, 10, "#c8231f"); a.rect(0, 246, W, 10, "#c8231f")
    a.ell(128, 128, 94, 94, "#c8231f"); ic_pinwheel(a, 128, 128, 72, ["#ffffff", "#f2c230", "#ffffff", "#f2c230"])
    a.t(262, 128, "麺屋", 50, "B", "#f2c230", v=True, w=150); a.t(312, 124, "かざぐるま", 118, "B", "#ffffff", "lm", w=460, fit=True, rough=.35, bold=1)
    a.rect(808, 46, 2, 164, "#6a6a6a"); a.t(910, 80, "豚骨醤油", 40, "B", "#f2c230", w=180); a.t(910, 132, "つけ麺", 40, "B", "#ffffff", w=180); a.t(910, 184, "替玉無料", 34, "B", "#ff6a5a", w=180); edge(a, 1.2, .6)

@sign("wide", "炉端 ひなた屋", "izakaya", "#1b2a4a")
def _(a):
    a.rect(0, 0, W, H, ["#22355c", "#16243f"]); M.seigaiha(a, 0, 196, W, 60, 26, "#16243f", "#3d5a8c", 2.4); a.rect(0, 192, W, 4, "#f08a24")
    for i, c in enumerate("炉端焼"): a.ell(64 + i * 92, 96, 40, 40, "#f08a24"); a.t(64 + i * 92, 96, c, 54, "SB", "#1b2a4a")
    a.t(340, 96, "ひなた屋", 112, "SB", "#fff5e6", "lm", tr=.06, w=420, fit=True)
    a.rr(800, 34, 196, 124, 10, "#fff5e6"); a.t(898, 72, "生ビール", 34, "B", "#16243f"); a.t(898, 124, "¥290", 54, "BSB", "#d8401c"); edge(a, 1.15, .65)

@sign("wide", "あさひな銀行", "bank", "#ffffff")
def _(a):
    a.rect(0, 0, W, H, ["#ffffff", "#eef1f6"]); a.rect(0, 0, 250, H, ["#173a7a", "#0e2a5c"])
    a.ell(125, 128, 70, 70, "#ffffff"); M.rays(a, 125, 128, 66, 12, "#f2b730", 0, 26); a.ell(125, 128, 24, 24, "#173a7a")
    a.t(290, 104, "あさひな銀行", 92, "B", "#0e2a5c", "lm", tr=.06, w=700, fit=True); a.rect(290, 160, 700, 3, "#f2b730")
    a.t(290, 204, "ASAHINA BANK     ATM 8:00–21:00", 32, "BSB", "#173a7a", "lm", tr=.08, w=700); lightbox(a)

@sign("wide", "モフモバイル", "mobile", "#13b8c8")
def _(a):
    yy = np.linspace(0, 1, 32)[:, None]; xx = np.linspace(0, 1, 128)[None]
    a.rect(0, 0, W, H, "#16c0c8"); a.comp(np.full((H * SS, W * SS), 255, np.uint8), cv2.resize(np.dstack([(22 + 90 * xx + 0 * yy), (192 - 120 * xx + 0 * yy), (200 + 30 * xx + 0 * yy)]).astype(np.float32), (W * SS, H * SS)).clip(0, 255))
    ic_phone(a, 110, 128, 84, "#ffffff", "#6a4ad8"); a.ell(110, 120, 20, 20, "#ffffff")
    a.t(208, 104, "mofu mobile", 120, "SG", "#ffffff", "lm", w=520, fit=True); a.t(212, 200, "モフモバイル 駅前ショップ", 38, "B", "#fffbd8", "lm", w=520)
    a.rr(764, 44, 236, 168, 84, "#ffffff"); a.t(882, 98, "のりかえ", 38, "B", "#6a4ad8"); a.t(882, 150, "相談受付中", 38, "B", "#6a4ad8"); lightbox(a)

@sign("wide", "PLAY PALACE", "game_center", "#0a0a14")
def _(a):
    a.rect(0, 0, W, H, "#0b0b16"); M.halftone(a, 0, 0, W, H, 18, 0.6, 2.6, hx("#3a2a8a", .7), True)
    ic_pad(a, 108, 120, 80, "#ff3f7a", "#0b0b16"); cols = ["#ffe23a", "#3af0ff", "#ff5ac8", "#8cff5a", "#ff8a2a"]; x = 222; sz = 84
    adv = [(30 if ch == " " else M.font("AB", sz * SS).getlength(ch) / SS + 6) for ch in "PLAY PALACE"]; k = min(1.0, 770 / sum(adv))
    for i, ch in enumerate("PLAY PALACE"):
        if ch != " ": a.t(x, 104, ch, sz * k, "AB", cols[i % 5], "lm", st=[(4, "#0b0b16"), (3, mx(cols[i % 5], "#ffffff", .5))])
        x += adv[i] * k
    a.t(222, 200, "GAME CENTER ・ クレーンゲーム ・ プリ機 ・ 音ゲー", 32, "B", "#ffffff", "lm", w=770); lightbox(a, "#5a5a7a")

@sign("wide", "ことのは書房", "bookstore", "#1d3b2e")
def _(a):
    a.rect(0, 0, W, H, ["#20442f", "#173525"]); a.rr(18, 18, W - 36, H - 36, 6, None, 2.5, "#d9c690")
    a.ell(124, 128, 78, 78, "#efe6c8"); M.ic_book(a, 124, 132, 56, "#20442f", "#efe6c8")
    a.t(236, 112, "ことのは書房", 104, "SB", "#f4ecd2", "lm", tr=.06, w=520, fit=True); a.t(238, 196, "KOTONOHA BOOKS", 34, "GT", "#d9c690", "lm", tr=.3)
    a.rect(790, 50, 2, 156, "#d9c690"); a.t(896, 84, "書籍・雑誌", 36, "B", "#f4ecd2", w=190); a.t(896, 134, "文具・絵本", 36, "B", "#f4ecd2", w=190); a.t(896, 184, "B1F–4F", 34, "BSB", "#d9c690", w=190); edge(a, 1.15, .65)

@sign("wide", "ギガデン", "electronics", "#d8141c")
def _(a):
    a.rect(0, 0, W, H, ["#e8221e", "#c00e16"]); a.rect(0, 0, W, 18, "#ffd800"); a.rect(0, 238, W, 18, "#ffd800")
    ic_bolt(a, 96, 128, 92, "#ffd800")
    a.t(190, 124, "ギガデン", 168, "B", "#ffffff", "lm", tr=-.02, w=420, fit=True, st=[(5, "#7a0008")], bold=2)
    a.t(640, 84, "GIGADEN", 64, "IM", "#ffd800", "lm", tr=.04); a.t(642, 140, "家電・カメラ・パソコン・ゲーム", 28, "B", "#ffffff", "lm", w=350, fit=True)
    a.rr(640, 166, 350, 56, 6, "#ffd800"); a.t(815, 194, "ポイント10%還元!", 36, "B", "#c00e16", w=330); lightbox(a, "#f2f2f2")

@sign("wide", "シネマ アルコ", "cinema", "#0f1838")
def _(a):
    a.rect(0, 0, W, H, ["#16224a", "#0a1230"])
    for y in (10, 222):
        a.rect(0, y, W, 24, "#05070f")
        for i in range(48): a.rr(6 + i * 21.4, y + 6, 12, 12, 2, "#c8a45a")
    ic_film(a, 120, 128, 70, "#c8a45a", "#0f1838")
    a.t(230, 104, "CINEMA ARCO", 92, "GTB", "#f2d790", "lm", tr=.14, w=560, fit=True); a.t(232, 172, "シネマ アルコ   全8スクリーン", 34, "B", "#ffffff", "lm", tr=.06)
    a.rr(828, 62, 168, 132, 10, "#c8282e"); a.t(912, 104, "上映中", 40, "B", "#ffffff"); a.t(912, 156, "NOW", 34, "BSB", "#ffe9b0", tr=.2); lightbox(a, "#3a3f52")

@sign("wide", "HOTEL AZUR GATE", "hotel", "#24201c")
def _(a):
    a.rect(0, 0, W, H, ["#2c2722", "#1a1714"]); a.rect(46, 0, 6, H, "#b8955a"); a.rect(W - 52, 0, 6, H, "#b8955a")
    a.t(W / 2, 64, "HOTEL", 40, "GT", "#d8bc84", tr=.8); a.t(W / 2, 134, "AZUR GATE", 104, "GT", "#f4e6c4", tr=.2, w=820)
    a.rect(300, 186, 424, 1.5, "#b8955a"); a.t(W / 2, 218, "ホテル アジュールゲート  ・  FRONT 2F", 28, "M", "#d8bc84", tr=.1); edge(a, 1.25, .55)

@sign("wide", "ひだまり不動産", "real_estate", "#f28a1a")
def _(a):
    a.rect(0, 0, W, H, ["#f79a28", "#ee7c12"]); a.ell(128, 128, 90, 90, "#ffffff"); M.ic_house(a, 128, 128, 64, "#ee7c12", "#ffffff")
    a.t(250, 70, "賃貸・売買", 44, "B", "#fff5d8", "lm", tr=.1); a.t(248, 156, "ひだまり不動産", 96, "B", "#ffffff", "lm", w=500, fit=True, st=[(3, "#b8520a")])
    a.rr(782, 36, 214, 184, 12, "#1b4a8c"); a.t(889, 80, "お部屋探し", 34, "B", "#ffffff"); a.t(889, 132, "駅徒歩", 34, "B", "#ffe24a"); a.t(889, 186, "3分", 56, "BSB", "#ffe24a"); lightbox(a)

@sign("wide", "IRONWAVE 24", "gym", "#0c0c0c")
def _(a):
    a.rect(0, 0, W, H, "#0e0f10"); M.diag(a, 0, 0, 200, H, ["#0e0f10", "#1c1e20"], 24, .5); ic_dumbbell(a, 108, 128, 86, "#c8ff2a")
    a.t(232, 112, "IRONWAVE", 140, "IM", "#c8ff2a", "lm", tr=.02, w=520, fit=True, sk=.12); a.t(234, 204, "24時間フィットネス", 40, "B", "#ffffff", "lm", tr=.08)
    a.rr(788, 46, 208, 164, 8, "#c8ff2a"); a.t(892, 92, "入会金", 38, "B", "#0e0f10"); a.t(892, 156, "0円", 72, "B", "#0e0f10"); lightbox(a, "#3a3c40")

@sign("wide", "ミライ歯科クリニック", "dentist", "#ffffff")
def _(a):
    a.rect(0, 0, W, H, ["#ffffff", "#eefaf7"]); a.ell(124, 128, 86, 86, "#36c3b0"); M.ic_tooth(a, 124, 132, 54, "#ffffff"); a.arc(124, 122, 22, 30, 150, 5, "#36c3b0")
    a.t(244, 100, "ミライ歯科クリニック", 84, "B", "#167c70", "lm", w=740, fit=True)
    a.rect(244, 154, 740, 3, "#36c3b0"); a.t(244, 200, "一般歯科・小児歯科・矯正", 36, "M", "#2a5a54", "lm", w=430); a.rr(700, 178, 284, 46, 23, "#36c3b0"); a.t(842, 201, "4F ・ 土日も診療", 30, "B", "#ffffff", w=260); lightbox(a)

@sign("wide", "サウンドポケット", "music", "#ffd21a")
def _(a):
    a.rect(0, 0, W, H, "#ffd420"); a.rect(0, 0, 290, H, "#141414"); M.ic_vinyl(a, 145, 128, 96, "#ff4a3a", "#000000", "#2c2c30")
    a.t(320, 82, "サウンドポケット", 84, "B", "#141414", "lm", w=660, fit=True); a.t(322, 160, "SOUND POCKET", 40, "AB", "#ff4a3a", "lm", tr=.06)
    a.t(322, 210, "楽器 ・ レコード ・ 中古CD 買取強化中", 32, "B", "#141414", "lm", w=660); edge(a)

@sign("wide", "マンガコスモ", "anime_goods", "#ff5ab0")
def _(a):
    a.rect(0, 0, W, H, ["#ff6ab8", "#a04af0"]); g = seed("cosmo")
    for i in range(16): ic_star(a, g.uniform(20, W - 20), g.uniform(16, H - 16), g.uniform(6, 16), hx("#ffffff", .5))
    a.ell(120, 128, 86, 86, "#3ff0ff"); ic_star(a, 120, 132, 66, "#ffffff"); a.ell(104, 128, 7, 10, "#3a2a8a"); a.ell(136, 128, 7, 10, "#3a2a8a")
    a.t(238, 108, "マンガコスモ", 112, "B", "#ffffff", "lm", w=560, fit=True, st=[(5, "#3a2a8a"), (5, "#3ff0ff")])
    a.t(240, 206, "アニメ・コミック・フィギュア", 36, "B", "#ffffff", "lm", w=520); a.rr(820, 54, 176, 148, 74, "#ffe23a"); a.t(908, 106, "5F〜", 44, "BSB", "#a0287a"); a.t(908, 154, "7F", 50, "BSB", "#a0287a"); lightbox(a)

@sign("wide", "クレープ ミミ", "crepe", "#ffd6e2")
def _(a):
    a.rect(0, 0, W, H, ["#ffe4ec", "#ffcadb"]); scallop(a, 0, W, 22, "#ffffff"); scallop(a, H, W, 22, "#ffffff", False)
    ic_crepe(a, 122, 136, 84, "#e8b36a", "#fffaf2", "#e8304a")
    a.t(240, 112, "Crêpe Mimi", 108, "SGI", "#d23a6e", "lm", w=480, fit=True); a.t(244, 190, "クレープ専門店 ・ テイクアウト", 34, "B", "#8a3a52", "lm", w=520)
    a.rr(800, 58, 190, 140, 70, "#d23a6e"); a.t(895, 104, "いちご", 36, "B", "#ffffff"); a.t(895, 154, "新登場", 44, "B", "#fff5a0"); lightbox(a, "#f2d0da")

@sign("wide", "ティーポム", "bubble_tea", "#9fe6cf")
def _(a):
    a.rect(0, 0, W, H, ["#b5f0dc", "#8ad9c0"]); ic_boba(a, 120, 128, 88, "#ffffff", "#c88a52", "#3a2418")
    a.t(238, 104, "TEA POM", 120, "AB", "#4a2c1a", "lm", w=470, fit=True); a.t(240, 194, "ティーポム", 52, "B", "#ffffff", "lm", st=[(4, "#4a2c1a")])
    a.rr(730, 40, 266, 176, 22, "#ffffff"); a.t(863, 86, "タピオカ", 38, "B", "#4a2c1a"); a.t(863, 132, "フルーツティー", 30, "B", "#2a8a6c", w=240); a.t(863, 180, "M ¥520", 40, "BSB", "#e8506a"); lightbox(a)

@sign("wide", "デイリーポート", "konbini", "#ffffff")
def _(a):
    a.rect(0, 0, W, H, "#ffffff"); stripes(a, 0, 186, W, 70, ["#11a3a8", "#ffffff", "#ffc21a", "#ffffff", "#11a3a8"])
    a.rr(36, 30, 140, 140, 28, "#11a3a8"); a.t(106, 100, "D", 120, "AB", "#ffc21a")
    a.t(214, 72, "DAILY PORT", 74, "AB", "#11a3a8", "lm", tr=.04, w=520, fit=True); a.t(214, 148, "デイリーポート", 64, "B", "#1a3a4a", "lm", w=520)
    a.t(900, 104, "24", 120, "IM", "#ffc21a", st=[(3, "#11a3a8")]); a.t(900, 166, "HOURS", 28, "BSB", "#11a3a8", tr=.2); lightbox(a)

@sign("wide", "ことり内科・皮膚科", "clinic", "#ffffff")
def _(a):
    a.rect(0, 0, W, H, "#fbfdff"); a.rect(0, 0, W, 54, ["#5ab0e8", "#3a92d8"]); a.t(W / 2, 28, "内科 ・ 小児科 ・ 皮膚科 ・ アレルギー科      発熱外来あり", 30, "B", "#ffffff", tr=.06, w=960)
    a.ell(110, 154, 62, 62, "#3a92d8"); M.ic_bird(a, 112, 158, 38, "#ffffff")
    a.t(200, 152, "ことり内科・皮膚科クリニック", 70, "B", "#1e4f86", "lm", w=800, fit=True); a.t(202, 222, "KOTORI CLINIC   ・   5F   ・   予約優先", 28, "BS", "#3a92d8", "lm", tr=.1); lightbox(a)

@sign("wide", "英会話ワードブリッジ", "english_school", "#5a2ca8")
def _(a):
    a.rect(0, 0, W, H, ["#6a34c0", "#4a2296"]); ic_bubble(a, 124, 118, 92, "#ffffff"); a.t(124, 106, "Hi!", 66, "AB", "#6a34c0")
    a.t(256, 70, "英会話", 46, "B", "#ffe04a", "lm", tr=.2); a.t(254, 150, "WORDBRIDGE", 100, "BSB", "#ffffff", "lm", w=520, fit=True); a.t(256, 214, "ワードブリッジ ・ 6F", 32, "B", "#d8c8ff", "lm")
    a.rr(808, 46, 188, 164, 12, "#ffe04a"); a.t(902, 90, "無料", 46, "B", "#4a2296"); a.t(902, 140, "体験", 46, "B", "#4a2296"); a.t(902, 186, "レッスン", 30, "B", "#4a2296"); lightbox(a)

@sign("wide", "すし処 波千鳥", "sushi", "#f6f2e8")
def _(a):
    a.rect(0, 0, W, H, ["#f8f5ec", "#ece5d2"]); M.seigaiha(a, 0, 0, 220, H, 30, "#16305e", "#4a6aa0", 2.6); a.rect(220, 0, 6, H, "#16305e")
    a.t(276, 128, "すし処", 46, "SB", "#16305e", v=True, w=200)
    a.t(326, 120, "波千鳥", 136, "SB", "#16305e", "lm", tr=.08, w=400, fit=True, rough=.12); M.seal(a, 768, 60, 60, "千鳥")
    ic_sushi(a, 892, 104, 78); a.rr(744, 160, 254, 64, 6, "#16305e"); a.t(871, 179, "江戸前握り", 26, "B", "#f8f5ec", w=230); a.t(871, 208, "ランチ ¥1,200", 26, "B", "#ffd24a", w=230); M.wear(a, 11, .03); edge(a, 1.04, .72)

@sign("wide", "焼肉ホムラ", "yakiniku", "#0f0a08")
def _(a):
    a.rect(0, 0, W, H, ["#1a110c", "#0a0605"]); ic_flame(a, 112, 130, 100, "#e8401c", "#ffc23a")
    a.t(220, 128, "焼肉", 62, "SB", "#e8c27a", v=True, w=210); a.t(290, 116, "ホムラ", 150, "SB", "#f2d38c", "lm", w=380, fit=True, sh=(3, 4, "#3a1004"))
    a.rect(706, 40, 2, 176, "#6a4a2c"); a.t(860, 78, "黒毛和牛", 40, "B", "#ffffff", w=270); a.t(860, 130, "食べ放題90分", 34, "B", "#ffc23a", w=270); a.t(860, 188, "¥3,980", 58, "BSB", "#e8401c", w=270); edge(a, 1.2, .55)

@sign("wide", "買取ラボ", "gold_buy", "#f2c21a")
def _(a):
    a.rect(0, 0, W, H, ["#ffd84a", "#e8b312"]); a.rect(0, 0, 330, H, "#161616"); a.t(165, 96, "高価", 86, "B", "#ffd84a"); a.t(165, 186, "買取", 86, "B", "#ffffff")
    a.t(370, 72, "金・プラチナ・ブランド品・時計", 40, "B", "#161616", "lm", w=620, fit=True); a.t(366, 160, "買取ラボ", 112, "B", "#c81e1c", "lm", st=[(4, "#ffffff")], sh=(4, 4, "#161616"))
    ic_ring(a, 900, 150, 74, "#8a6a0a", "#5ad8ff"); a.t(680, 226, "査定無料 ・ 3F", 30, "B", "#161616", "lm"); lightbox(a)

@sign("wide", "Hair&Make FLEUR", "hair_salon", "#ffffff")
def _(a):
    a.rect(0, 0, W, H, "#fdfbfa"); a.rect(0, 0, 16, H, "#e88aa2"); a.rect(W - 16, 0, 16, H, "#e88aa2")
    ic_scissors(a, 120, 126, 70, "#262626", "#fdfbfa"); M.sakura(a, 186, 62, 24, "#f2a8bc", "#d8557f")
    a.t(250, 70, "Hair & Make", 40, "SGL", "#262626", "lm", tr=.2); a.t(246, 146, "FLEUR", 120, "GT", "#262626", "lm", tr=.3); a.t(250, 218, "ヘアサロン フルール ・ 3F ・ ご予約優先", 30, "M", "#b84a6a", "lm", tr=.06)
    a.rr(818, 70, 168, 116, 10, None, 3, "#262626"); a.t(902, 106, "CUT", 38, "GTB", "#262626", tr=.2); a.t(902, 154, "¥4,400", 36, "BSB", "#b84a6a"); edge(a, 1.05, .75)

@sign("wide", "メガネのクリアス", "eyewear", "#ffffff")
def _(a):
    a.rect(0, 0, W, H, ["#ffffff", "#eef2f6"]); a.rect(0, 200, W, 56, "#1d3f8a")
    ic_glasses(a, 128, 104, 90, "#1d3f8a")
    a.t(254, 70, "メガネの", 44, "B", "#1d3f8a", "lm"); a.t(252, 140, "クリアス", 104, "B", "#1d3f8a", "lm", w=420, fit=True); a.t(700, 96, "CLEARS", 74, "GTB", "#3ab0e8", "lm", tr=.12, w=300, fit=True)
    a.t(700, 150, "EYEWEAR", 30, "GT", "#1d3f8a", "lm", tr=.4); a.t(W / 2, 228, "度付きレンズ込み ¥5,500〜  ・  最短30分お渡し", 32, "B", "#ffffff", tr=.06, w=960); lightbox(a)

@sign("wide", "立ち食いそば いなほ", "soba", "#efe6d2")
def _(a):
    a.rect(0, 0, W, H, ["#f4ecd8", "#e6d9bc"]); a.rect(0, 0, W, 40, "#2a4a2a"); a.t(W / 2, 20, "立ち食い ・ そば ・ うどん", 28, "B", "#f4ecd8", tr=.5)
    a.ell(124, 146, 86, 86, "#2a4a2a"); a.ell(124, 146, 78, 78, None or "#f4ecd8"); a.ell(124, 146, 72, 72, "#2a4a2a"); M.ic_bowl(a, 120, 156, 46, "#f4ecd8", "#2a4a2a", "#f4ecd8")
    a.t(240, 144, "いなほ", 150, "SB", "#2a4a2a", "lm", tr=.12, w=420, fit=True, rough=.2)
    a.rr(700, 64, 296, 156, 6, "#2a4a2a"); a.t(848, 102, "かけそば", 36, "B", "#f4ecd8"); a.t(848, 160, "¥360", 64, "BSB", "#ffd24a"); a.t(848, 204, "朝6時から", 24, "B", "#f4ecd8"); M.wear(a, 7, .03); edge(a, 1.05, .72)

# ================================================================ big 大幅广告 1024×512（8 格），插画用本游戏实机画面 cu_screens（4×5 格，每格 512×288）
BW, BH = 1024, 512
_SCR = None
def scr(i):
    global _SCR
    if _SCR is None: _SCR = np.asarray(Image.open(TEX + "cu_screens.png").convert("RGB"))
    r, c = divmod(i, 4); return _SCR[r * 288:(r + 1) * 288, c * 512:(c + 1) * 512]
def pic(a, img, x, y, w, h, fx=.5, fy=.5, zoom=1.0, poly=None, sat=1.0):
    """把 img 铺满 (x,y,w,h)（cover，按 fx/fy 取焦点，zoom>1 再放大）；poly = 相对该框的裁形（成品像素）"""
    tw, th = int(round(w * SS)), int(round(h * SS)); ih, iw = img.shape[:2]; k = max(tw / iw, th / ih) * zoom
    im = cv2.resize(img, (max(tw, int(iw * k + .5)), max(th, int(ih * k + .5))), interpolation=cv2.INTER_CUBIC if k > 1 else cv2.INTER_AREA)
    ox = int((im.shape[1] - tw) * fx); oy = int((im.shape[0] - th) * fy); im = im[oy:oy + th, ox:ox + tw].astype(np.float32)
    if sat != 1.0: g = im.mean(2, keepdims=True); im = g + (im - g) * sat
    im = np.clip(im, 0, 255)
    if poly: m = Image.new("L", (tw, th), 0); from PIL import ImageDraw; ImageDraw.Draw(m).polygon([(u * SS, v * SS) for u, v in poly], fill=255); m = np.asarray(m)
    else: m = np.full((th, tw), 255, np.uint8)
    a.comp(m, im, (x * SS, y * SS))
def speed(a, x, y, n, r0, r1, col, sd):
    g = seed(sd)
    for i in range(n):
        t = g.uniform(0, TAU); w = g.uniform(.004, .012); a.poly([(x + r0 * math.cos(t - w), y + r0 * math.sin(t - w)), (x + r1 * math.cos(t), y + r1 * math.sin(t)), (x + r0 * math.cos(t + w), y + r0 * math.sin(t + w))], col)

@sign("big", "ドラゴンホライズン 配信開始", "game_launch", "#0a0a1a")
def _(a):
    pic(a, scr(4), 0, 0, BW, BH, .45, .5, 1.05)
    a.comp(cv2.resize(np.tile(np.linspace(0, 235, 64, dtype=np.float32)[None, ::-1], (8, 1)), (BW * SS, BH * SS)).clip(0, 255).astype(np.uint8)[:, :], "#0a0820")
    a.t(60, 60, "新作アクションRPG", 34, "B", "#ffd84a", "lm", tr=.1, st=[(3, "#0a0820")])
    a.t(56, 168, "DRAGON", 120, "IM", "#ffffff", "lm", sk=.15, st=[(5, "#e8401c")]); a.t(56, 280, "HORIZON", 132, "IM", "#ffffff", "lm", sk=.15, w=520, st=[(5, "#e8401c")])
    a.t(62, 352, "ドラゴンホライズン", 44, "B", "#ffffff", "lm", tr=.16, st=[(3, "#0a0820")])
    a.rr(56, 392, 380, 74, 8, "#e8401c"); a.t(246, 429, "本日配信開始!", 46, "B", "#ffffff", w=350)
    a.t(470, 430, "基本プレイ無料  ・  事前登録 100万人突破", 26, "B", "#ffffff", "lm", st=[(3, "#0a0820")]); a.t(BW - 24, 494, "©DRAGON HORIZON PROJECT", 16, "BS", "#c8c8d8", "rb")

@sign("big", "STARLIGHT LIVE 2027", "concert", "#1a0c3a")
def _(a):
    a.rect(0, 0, BW, BH, ["#2a1060", "#ff5aa8"]); speed(a, 700, 230, 70, 120, 900, hx("#ffffff", .18), "live")
    pic(a, scr(19), 470, 0, 554, BH, .62, .5, 1.3, poly=[(120, 0), (554, 0), (554, 512), (0, 512)])
    a.line([(590, 0), (470, 512)], 10, "#ffe24a")
    a.t(50, 70, "STARLIGHT", 96, "AB", "#ffffff", "lm", w=470, fit=True, st=[(4, "#ff3a8a")]); a.t(50, 170, "LIVE 2027", 96, "AB", "#ffe24a", "lm", w=440, st=[(4, "#2a1060")])
    a.t(54, 252, "スターライト ライブ 〜 冬の星座 〜", 32, "B", "#ffffff", "lm", w=440, fit=True)
    a.rr(50, 290, 410, 2, 0, "#ffffff"); a.t(54, 340, "1.18 SAT ・ 1.19 SUN", 44, "BSB", "#ffffff", "lm", w=420, fit=True); a.t(54, 392, "スカイドーム公演", 40, "B", "#ffe24a", "lm")
    a.rr(50, 424, 320, 56, 28, "#ffffff"); a.t(210, 452, "チケット先行受付中", 30, "B", "#c8287a", w=290)

@sign("big", "映画 蒼穹のゲート", "movie", "#05060e")
def _(a):
    pic(a, scr(8), 0, 0, BW, BH, .45, .5, 1.15)
    vg = np.linspace(0, 1, 64, dtype=np.float32); m = cv2.resize(np.tile((np.clip(vg - .45, 0, 1) / .55 * 255)[:, None], (1, 8)), (BW * SS, BH * SS)).astype(np.uint8); a.comp(m, "#04050c")
    a.t(BW / 2, 330, "蒼穹のゲート", 104, "SB", ["#ffffff", "#a8c8ff"], tr=.12, st=[(3, "#1a2a6a")])
    a.t(BW / 2, 252, "その扉の先に、まだ見ぬ空がある。", 30, "B", "#ffffff", tr=.12, st=[(4, hx("#04050c", .85))])
    a.t(BW / 2, 404, "12.20 FRI  ROADSHOW", 40, "GT", "#ffffff", tr=.3); a.t(BW / 2, 452, "全国ロードショー ・ シネマ アルコ ほか", 24, "M", "#a8b8e0", tr=.1)
    a.t(36, 40, "映画", 34, "B", "#ffffff", "lm", tr=.3); a.t(BW - 24, 494, "©2026 映画「蒼穹のゲート」製作委員会", 14, "M", "#8890b0", "rb")

@sign("big", "NOIR ÉTAGE 冬コレクション", "fashion_ad", "#f2f0ec")
def _(a):
    a.rect(0, 0, BW, BH, "#f1eee8"); pic(a, scr(6), 470, 24, 530, 464, .62, .35, 1.35, sat=.85); a.frame(470, 24, 530, 464, 3, "#111111")
    a.t(50, 96, "WINTER", 104, "GT", "#111111", "lm", tr=.12); a.t(50, 206, "COLLECTION", 72, "GT", "#111111", "lm", tr=.06, w=400, fit=True)
    a.rect(52, 258, 80, 4, "#b8292e"); a.t(52, 300, "冬の街を、軽やかに。", 34, "M", "#333333", "lm", tr=.08)
    a.t(52, 380, "NOIR  ÉTAGE", 36, "GT", "#111111", "lm", tr=.3); a.t(52, 424, "1F–3F ・ 新作入荷", 26, "M", "#666666", "lm", tr=.1); a.t(52, 470, "2026 AUTUMN / WINTER", 22, "GT", "#b8292e", "lm", tr=.3)

@sign("big", "白桃ソーダ 新発売", "drink", "#ffd6e0")
def _(a):
    a.rect(0, 0, BW, BH, ["#bfe9ff", "#ffe0ea"]); g = seed("soda")
    for i in range(46): r = g.uniform(4, 22); x, y = g.uniform(500, 1010), g.uniform(10, 500); a.ring(x, y, r, max(1.5, r * .14), hx("#ffffff", .8)); a.ell(x - r * .3, y - r * .3, r * .18, r * .18, "#ffffff")
    a.rr(668, 66, 196, 390, 28, ["#ffb3c6", "#ff8aa8"]); a.rr(668, 56, 196, 36, 14, ["#e8e8ec", "#b8bcc6"]); a.rr(668, 436, 196, 34, 14, ["#c8ccd4", "#9aa0aa"])
    a.rect(668, 196, 196, 120, "#ffffff"); a.t(766, 232, "白桃", 58, "B", "#e8406a"); a.t(766, 290, "SODA", 40, "AB", "#4ab8e8", tr=.1)
    a.ell(766, 380, 44, 40, "#ffc2a8"); a.ell(752, 372, 16, 14, "#fff0e4"); M.leaf(a, 790, 340, 30, -1.1, "#5ab05a"); a.rect(700, 90, 14, 330, hx("#ffffff", .45))
    burst(a, 930, 112, 82, "#e8304a", 18, .84, .2); a.t(930, 94, "新", 50, "B", "#ffffff"); a.t(930, 138, "発売", 34, "B", "#ffffff")
    a.t(50, 120, "しゅわっと、", 64, "B", "#e8406a", "lm", st=[(5, "#ffffff")]); a.t(50, 214, "白桃ソーダ", 96, "B", "#ffffff", "lm", st=[(6, "#e8406a")], w=560, fit=True)
    a.t(54, 300, "国産白桃果汁 10% ・ 500ml", 30, "B", "#3a6a9a", "lm"); a.rr(50, 352, 300, 64, 32, "#4ab8e8"); a.t(200, 384, "期間限定", 40, "B", "#ffffff")
    a.t(54, 462, "みずいろ飲料", 30, "B", "#e8406a", "lm", tr=.2)

@sign("big", "mofu 9 新登場", "smartphone", "#0d1830")
def _(a):
    a.rect(0, 0, BW, BH, ["#0c1630", "#1a3a7a"]); M.rays(a, 760, 256, 700, 30, hx("#ffffff", .04))
    for k, (x, y) in enumerate(((560, 40), (790, 70))):
        a.rr(x, y, 210, 420, 34, ["#4a505e", "#16181e"]); a.rr(x + 9, y + 9, 192, 402, 26, "#05060a"); pic(a, scr(7 if k == 0 else 1), x + 15, y + 15, 180, 390, .45 + k * .15, .5, 1.0); a.rr(x + 75, y + 22, 60, 14, 7, "#05060a")
    a.t(50, 90, "mofu 9", 120, "SG", "#ffffff", "lm"); a.t(54, 176, "新登場。", 64, "B", "#5ae8ff", "lm")
    a.t(54, 260, "夜景も、くっきり。", 40, "M", "#ffffff", "lm", tr=.08); a.t(54, 312, "5000万画素ナイトカメラ ・ 2日もつバッテリー", 22, "M", "#b8c8e8", "lm", w=480)
    a.rr(50, 360, 340, 62, 31, "#5ae8ff"); a.t(220, 391, "実質 ¥2,980/月〜", 34, "B", "#0c1630", w=310); a.t(54, 470, "モフモバイル", 30, "B", "#ffffff", "lm", tr=.2)

@sign("big", "TVアニメ ネオンブレイカー", "anime_tv", "#120a24")
def _(a):
    a.rect(0, 0, BW, BH, "#160c2a"); pic(a, scr(15), 380, 0, 644, BH, .7, .3, 1.15, poly=[(80, 0), (644, 0), (644, 512), (0, 512)])
    a.poly([(0, 0), (470, 0), (380, 512), (0, 512)], hx("#ff2a6a", .92)); M.halftone(a, 0, 0, 440, BH, 16, .5, 3.4, hx("#ffffff", .18))
    a.t(46, 64, "TVアニメ", 40, "B", "#ffffff", "lm", tr=.1)
    a.t(40, 160, "ネオン", 110, "B", "#ffffff", "lm", st=[(5, "#160c2a")], sk=.1); a.t(40, 280, "ブレイカー", 104, "B", "#ffe23a", "lm", w=390, fit=True, st=[(5, "#160c2a")], sk=.1)
    a.t(46, 352, "NEON BREAKER", 34, "BSB", "#ffffff", "lm", tr=.3); a.rr(40, 390, 330, 62, 8, "#160c2a"); a.t(205, 421, "1月10日 放送開始", 36, "B", "#ffe23a", w=300)
    a.t(46, 480, "毎週土曜 深夜0時30分〜", 22, "B", "#ffffff", "lm"); a.t(BW - 20, 496, "©ネオンブレイカー製作委員会", 14, "M", "#c0b0d8", "rb")

@sign("big", "なぎさライン 冬の海へ", "travel", "#bfe4ff")
def _(a):
    pic(a, scr(3), 0, 0, BW, BH, .55, .55, 1.1)
    m = cv2.resize(np.tile(np.clip(1.1 - np.linspace(0, 1, 64, dtype=np.float32) * 1.6, 0, 1)[None, :] * 210, (8, 1)), (BW * SS, BH * SS)).astype(np.uint8); a.comp(m, "#ffffff")
    a.t(56, 120, "冬の海へ、", 92, "B", "#0f4a8a", "lm"); a.t(56, 232, "行こう。", 92, "B", "#0f4a8a", "lm")
    a.t(60, 312, "なぎさライン 1日乗り放題きっぷ", 32, "B", "#1a2a3a", "lm", w=520); a.rr(56, 346, 290, 70, 8, "#0f4a8a"); a.t(201, 381, "大人 ¥1,200", 40, "BSB", "#ffffff", w=260)
    a.t(60, 466, "NAGISA LINE", 30, "GTB", "#0f4a8a", "lm", tr=.4); a.ell(410, 460, 22, 22, "#2ab0e8"); a.arc(410, 466, 14, 200, 340, 4, "#ffffff")


# ================================================================ blade 竖招牌 256×1024（8 格），竖排日文灯箱
VW, VH = 256, 1024

@sign("blade", "漫画喫茶 ひみつ基地", "manga_cafe", "#111111")
def _(a):
    a.rect(0, 0, VW, VH, "#151515"); a.rect(0, 0, VW, 200, "#ffd21a"); a.t(128, 66, "漫画", 74, "B", "#151515"); a.t(128, 150, "喫茶", 74, "B", "#151515")
    a.t(128, 560, "ひみつ基地", 150, "B", "#ffd21a", v=True, w=640, fit=True, st=[(4, "#151515")])
    a.rect(0, 900, VW, 124, "#ffd21a"); a.t(128, 934, "ネットカフェ", 34, "B", "#151515", w=220); a.t(128, 988, "4F 24h", 46, "BSB", "#151515", w=220); lightbox(a, "#5a5a5a", 6)

@sign("blade", "やきとり 鳥つばさ", "yakitori", "#c8231f")
def _(a):
    a.rect(0, 0, VW, VH, ["#d8302a", "#b81a1a"]); a.ell(128, 110, 84, 84, "#ffffff"); a.t(128, 110, "串", 104, "SB", "#b81a1a")
    a.t(128, 322, "やきとり", 56, "B", "#ffe7b0", v=True, w=210, fit=True)
    a.t(128, 712, "鳥つばさ", 160, "SB", "#ffffff", v=True, w=520, fit=True, rough=.25, sh=(4, 5, "#6a0a0a"))
    lightbox(a, "#d8d8d8", 6)

@sign("blade", "ほぐし処 やすらぎ", "massage", "#ffffff")
def _(a):
    a.rect(0, 0, VW, VH, ["#f6fbf2", "#e2f0d8"]); a.rect(0, 0, VW, 230, "#3a8a4a"); M.leaf(a, 100, 120, 70, -2.2, "#bfe8a0", "#3a8a4a"); M.leaf(a, 150, 130, 62, -1.0, "#e8f8d8", "#3a8a4a")
    a.t(196, 470, "ほぐし処", 70, "B", "#3a8a4a", v=True, w=330); a.t(96, 560, "やすらぎ", 130, "B", "#1e5a2a", v=True, w=500, fit=True)
    a.rect(0, 860, VW, 164, "#3a8a4a"); a.t(128, 900, "整体・足つぼ", 32, "B", "#ffffff", w=220); a.t(128, 950, "60分", 34, "B", "#ffffff"); a.t(128, 996, "¥3,980", 40, "BSB", "#ffe86a"); lightbox(a)

@sign("blade", "雑居ビル 案内 3F-6F", "tenants", "#222222")
def _(a):
    rows = [("3F", "鍼灸院", "あかり", "#1a5aa8", "#ffffff"), ("4F", "占いの館", "ソレイユ", "#5a2a8a", "#ffe8a0"), ("5F", "ネイルサロン", "まいの", "#e8608a", "#ffffff"), ("6F", "将棋教室", "いろは会", "#2a6a3a", "#ffffff")]
    a.rect(0, 0, VW, VH, "#26282c"); h = VH / 4
    for i, (fl, cat, nm, bg, fg) in enumerate(rows):
        y = i * h; a.rect(6, y + 6, VW - 12, h - 12, bg); a.rr(16, y + 16, 70, 56, 6, "#ffffff"); a.t(51, y + 44, fl, 38, "BSB", bg)
        a.t(196, y + 128, cat, 36, "B", fg, v=True, w=200); a.t(110, y + 152, nm, 54, "B", fg, v=True, w=170, fit=True)
    lightbox(a, "#6a6c72", 6)

@sign("blade", "ビジネスホテル 朝凪", "hotel", "#0e1a3a")
def _(a):
    a.rect(0, 0, VW, VH, ["#16244a", "#0a1430"]); a.rr(14, 14, VW - 28, VH - 28, 8, None, 3, "#d8b86a")
    ic_bed(a, 128, 110, 70, "#d8b86a"); a.t(128, 200, "HOTEL", 40, "GT", "#d8b86a", tr=.3)
    a.t(128, 300, "ビジネスホテル", 34, "M", "#d8c8a0", v=False, w=210)
    a.t(128, 600, "朝凪", 190, "SB", "#f8f0dc", v=True, w=420)
    a.rr(40, 860, 176, 64, 6, "#0a3a2a"); a.rr(40, 860, 176, 64, 6, None, 3, "#4fe0a0"); a.t(128, 892, "空室あり", 34, "B", "#6ff0b4"); a.t(128, 968, "FRONT 2F", 30, "BSB", "#d8b86a"); edge(a, 1.3, .6)

@sign("blade", "居酒屋 ほろよい横丁", "izakaya", "#f08a1a")
def _(a):
    a.rect(0, 0, VW, VH, ["#ff9a2a", "#e86a10"]); a.rect(0, 0, VW, 170, "#2a160a"); M.ic_beer(a, 120, 86, 56, "#f7b52a", "#fff8e8", "#fff8e8")
    a.t(128, 300, "居酒屋", 64, "B", "#2a160a", v=True, w=220)
    a.t(128, 690, "ほろよい横丁", 120, "B", "#ffffff", v=True, w=560, fit=True, st=[(4, "#7a2a0a")])
    a.rect(0, 990, VW, 34, "#2a160a"); lightbox(a, "#e8e8e8", 6)

@sign("blade", "らーめん 鬼灯", "ramen", "#141414")
def _(a):
    a.rect(0, 0, VW, VH, "#f6f1e6"); a.rect(0, 0, VW, VH, ["#faf6ec", "#efe6d0"]); a.rect(0, 0, 26, VH, "#c8231f"); a.rect(VW - 26, 0, 26, VH, "#c8231f")
    a.ell(128, 120, 84, 84, "#c8231f"); M.ic_bowl(a, 124, 132, 50, "#ffffff", "#c8231f", "#ffffff")
    a.t(128, 330, "らーめん", 62, "B", "#c8231f", v=True, w=260)
    a.t(128, 720, "鬼灯", 200, "SB", "#141414", v=True, w=460, rough=.3)
    a.t(128, 975, "深夜3時まで", 28, "B", "#c8231f", w=190); lightbox(a)

@sign("blade", "雑居ビル 案内 B1-4F", "tenants", "#f2f2f2")
def _(a):
    rows = [("B1", "BAR", "Moonlit", "#141a2a", "#d8c8ff"), ("1F", "牛たん", "杜の家", "#8a2a1a", "#ffe8c8"), ("2F", "カフェ", "ルポ", "#f2e6cc", "#4a2a14"), ("3F", "脱毛サロン", "ルピナ", "#ffffff", "#d8407a"), ("4F", "司法書士", "あおい事務所", "#1a3a6a", "#ffffff")]
    a.rect(0, 0, VW, VH, "#c8ccd2"); h = VH / 5
    for i, (fl, cat, nm, bg, fg) in enumerate(rows):
        y = i * h; a.rect(4, y + 4, VW - 8, h - 8, bg); a.t(128, y + 34, fl + "  " + cat, 30, "B", fg, w=220); a.rect(30, y + 58, VW - 60, 2, mx(bg, fg, .5))
        a.t(128, y + 128, nm, 64, "B", fg, w=196, fit=len(nm) > 3)
    lightbox(a, "#9aa0a8", 6)


# ================================================================ strip 楼层灯箱条 512×64（32 格）
SW_, SH_ = 512, 64
STRIPS = [  # 楼层, 类别, 店名, 底色, 字色, 楼层块色, 款式
    ("B1", "立ち飲み", "バル・ポルト", "#2a1a12", "#ffe0b0", "#c8502a", 0), ("1F", "ベーカリー", "こむぎ堂", "#fff6e4", "#6a3a14", "#e8a030", 1),
    ("2F", "メンズ", "NORTH ROW", "#1a1a1a", "#ffffff", "#8a8a8a", 2), ("3F", "雑貨・コスメ", "PIXIE LAB", "#ffffff", "#d8407a", "#d8407a", 0),
    ("4F", "ネイルサロン", "Lilas", "#f6e8f2", "#7a3a8a", "#b87ad0", 1), ("5F", "歯科", "ほほえみデンタル", "#ffffff", "#1a8a7a", "#36c3b0", 0),
    ("6F", "鍼灸・整骨院", "まつかぜ", "#e8f4e8", "#1e5a2a", "#3a8a4a", 1), ("7F", "英会話", "Lingo Nest", "#1e3a8a", "#ffffff", "#ffd24a", 3),
    ("8F", "占い", "ルナの間", "#2a144a", "#ffe8a0", "#a07ad8", 2), ("2F", "カフェ", "こはく", "#4a2c18", "#f4e0c0", "#c8904a", 3),
    ("3F", "美容室", "MIEL", "#ffffff", "#222222", "#c8688a", 0), ("4F", "個別指導", "ステップ塾", "#ffd21a", "#1a3a8a", "#1a3a8a", 1),
    ("5F", "ボルダリング", "ROCK BOX", "#ff6a1a", "#ffffff", "#2a2a2a", 3), ("6F", "ダンススタジオ", "GROOVE", "#101010", "#5af0ff", "#ff3fa8", 2),
    ("7F", "脱毛サロン", "ミュウ", "#fff0f4", "#d8407a", "#ff8aa8", 1), ("B2", "ライブハウス", "CAVE 9", "#0a0a0a", "#ff4a3a", "#ff4a3a", 2),
    ("1F", "どんぶり", "たつ屋", "#f8f2e4", "#c8231f", "#c8231f", 0), ("3F", "中華料理", "龍門", "#c8231f", "#ffe24a", "#ffe24a", 3),
    ("4F", "カラオケ", "ネオンボックス", "#3a0a5a", "#ffffff", "#ff3fa8", 2), ("5F", "ネットカフェ", "ポケット", "#ffffff", "#2a6ad8", "#2a6ad8", 0),
    ("2F", "眼科・コンタクト", "さくら眼科", "#ffffff", "#2a5aa8", "#f2a8bc", 1), ("3F", "耳鼻咽喉科", "みみはな", "#eaf6ff", "#1a4a7a", "#5ab0e8", 0),
    ("6F", "ピラティス", "STUDIO RIN", "#f2eee6", "#4a4038", "#a89880", 1), ("7F", "写真館", "フォトスタジオ ペコ", "#ffe8d0", "#8a3a1a", "#e8803a", 0),
    ("8F", "旅行", "旅のまど", "#2ab0e8", "#ffffff", "#0f4a8a", 3), ("2F", "古着", "VINTAGE MOSS", "#3a4a2a", "#e8e0c0", "#a8b878", 2),
    ("3F", "帽子専門店", "HAT TRICK", "#ffffff", "#1a1a1a", "#c8231f", 0), ("4F", "古本", "ほんの虫", "#e8dcc0", "#3a2a14", "#7a5a2a", 1),
    ("5F", "トレカ専門店", "カードベース", "#1a2a6a", "#ffe24a", "#ff4a3a", 3), ("1F", "花屋", "Petal & Co.", "#f4fbf2", "#2a7a4a", "#f28aa8", 1),
    ("6F", "税理士", "たちばな会計", "#ffffff", "#1a2a3a", "#1a2a3a", 0), ("RF", "ビアテラス", "SKY BEER", "#ffc21a", "#1a1a1a", "#1a1a1a", 3),
]
def _strip(fl, cat, nm, bg, fg, fc, st):
    def f(a):
        a.rect(0, 0, SW_, SH_, bg)
        nf = "BSB" if nm.isascii() else "B"
        if st == 0: a.rect(0, 0, 76, SH_, fc); a.t(38, 32, fl, 36, "BSB", "#ffffff" if fc != "#ffffff" else fg); a.t(92, 32, cat, 22, "B", mx(fg, bg, .25), "lm", w=128); a.t(SW_ - 18, 32, nm, 36, nf, fg, "rm", tr=.04 if nm.isascii() else 0, w=262)
        elif st == 1: a.ell(34, 32, 25, 25, fc); a.t(34, 32, fl, 26, "BSB", "#ffffff"); a.t(70, 32, nm, 36, nf, fg, "lm", w=264); a.rr(SW_ - 164, 14, 150, 36, 18, fc); a.t(SW_ - 89, 32, cat, 20, "B", "#ffffff", w=134)
        elif st == 2: a.t(20, 32, fl, 42, "BSC", fc, "lm"); a.rect(80, 10, 3, 44, fc); a.t(98, 32, nm, 38, nf, fg, "lm", tr=.08 if nm.isascii() else 0, w=240); a.rr(SW_ - 156, 15, 142, 34, 4, None, 2, mx(fg, bg, .35)); a.t(SW_ - 85, 32, cat, 19, "B", mx(fg, bg, .2), w=126)
        else: a.poly([(0, 0), (96, 0), (80, SH_), (0, SH_)], fc); a.t(42, 32, fl, 36, "BSB", bg); a.t(112, 32, cat, 22, "B", fg, "lm", w=130); a.t(SW_ - 18, 32, nm, 36, nf, fg, "rm", w=226)
        lightbox(a, "#b8bcc4", 3)
    return f
SKIND = {"立ち飲み": "bar", "ベーカリー": "bakery", "メンズ": "fashion", "雑貨・コスメ": "cosme", "ネイルサロン": "nail", "歯科": "dentist", "鍼灸・整骨院": "clinic", "英会話": "english_school",
         "占い": "fortune", "カフェ": "cafe", "美容室": "hair_salon", "個別指導": "cram_school", "ボルダリング": "gym", "ダンススタジオ": "dance", "脱毛サロン": "beauty", "ライブハウス": "live_house",
         "どんぶり": "restaurant", "中華料理": "restaurant", "カラオケ": "karaoke", "ネットカフェ": "net_cafe", "眼科・コンタクト": "clinic", "耳鼻咽喉科": "clinic", "ピラティス": "gym", "写真館": "photo",
         "旅行": "travel", "古着": "fashion", "帽子専門店": "fashion", "古本": "bookstore", "トレカ専門店": "hobby", "花屋": "florist", "税理士": "office", "ビアテラス": "bar"}
for _r in STRIPS: sign("strip", "%s %s %s" % _r[:3], SKIND[_r[1]], _r[3])(_strip(*_r))


# ================================================================ sq 方形 256×256（16 格）：窗贴、标志、入口牌
QW = 256

@sign("sq", "地下鉄 みやこメトロ 入口", "subway")
def _(a):
    a.rect(0, 0, QW, QW, "#14306a"); a.t(128, 44, "地下鉄", 44, "B", "#ffffff", tr=.3); a.t(128, 84, "MIYAKO METRO", 20, "BSB", "#a8c0f0", tr=.2)
    for i, (c, l, n) in enumerate((("#e8401c", "S", "宙線"), ("#2ab07a", "U", "汐見線"))):
        y = 132 + i * 52; a.ell(52, y, 22, 22, "#ffffff"); a.ring(52, y, 22, 6, c); a.t(52, y, l, 24, "BSB", "#14306a"); a.t(90, y, n, 30, "B", "#ffffff", "lm")
    a.rr(176, 118, 64, 64, 6, "#ffd21a"); a.t(208, 150, "A3", 30, "BSB", "#14306a"); a.t(128, 232, "B1 改札  ↓", 24, "B", "#ffd21a"); lightbox(a, "#9aa0aa", 3)

@sign("sq", "P 駐車場", "parking")
def _(a):
    a.rect(0, 0, QW, QW, "#1a52b8"); a.rr(20, 20, 216, 216, 18, None, 5, "#ffffff"); a.t(128, 104, "P", 150, "BSB", "#ffffff")
    a.rect(30, 178, 196, 48, "#ffffff"); a.t(128, 202, "30分 ¥300 ・ 24h", 24, "B", "#1a52b8", w=180); lightbox(a, "#c8ccd2", 3)

@sign("sq", "そらまめ珈琲 ロゴ", "decal_logo")
def _(a):
    a.rect(0, 0, QW, QW, "#6b4226"); a.ell(128, 128, 120, 120, "#6b4226"); a.ring(128, 128, 108, 3, "#f7eedd"); ic_bean(a, 112, 104, 42, "#f7eedd", "#6b4226", -.5); ic_bean(a, 152, 100, 31, "#e3b277", "#6b4226", .4)
    a.t(128, 184, "SORAMAME", 24, "GTB", "#f7eedd", tr=.1, w=150); a.t(128, 210, "COFFEE", 15, "GTB", "#e3b277", tr=.3, w=90)
    return a.mask(lambda d: d.ellipse([8 * SS, 8 * SS, 248 * SS, 248 * SS], fill=255))

@sign("sq", "OPEN 窓貼り", "decal_open")
def _(a):
    a.rect(0, 0, QW, QW, "#ffffff")
    o = A(QW, QW, "#000000"); o.t(128, 104, "Open", 96, "SGI", "#ffffff", w=210); o.t(128, 176, "10:00 – 21:00", 26, "BSB", "#ffffff", tr=.06); o.rect(48, 206, 160, 3, "#ffffff")
    return np.asarray(o.im.convert("L"))

@sign("sq", "SALE 30%OFF", "decal_sale")
def _(a):
    a.rect(0, 0, QW, QW, "#e8202a"); burst(a, 128, 128, 120, "#e8202a", 20, .88); a.ell(128, 128, 96, 96, "#ffffff"); a.ell(128, 128, 90, 90, "#e8202a")
    a.t(128, 88, "SALE", 44, "AB", "#ffffff"); a.t(128, 146, "30%", 64, "IM", "#ffe83a"); a.t(128, 192, "OFF", 32, "AB", "#ffffff", tr=.2)
    return a.mask(lambda d: d.polygon([(128 * SS + 120 * SS * (1 if i % 2 == 0 else .88) * math.cos(i * math.pi / 20), 128 * SS + 120 * SS * (1 if i % 2 == 0 else .88) * math.sin(i * math.pi / 20)) for i in range(40)], fill=255))

@sign("sq", "新発売 POP", "decal_new")
def _(a):
    a.rect(0, 0, QW, QW, "#ffe23a"); a.t(128, 96, "新発売", 72, "B", "#e8202a", st=[(5, "#ffffff")]); a.t(128, 172, "NEW!", 60, "AB", "#1a1a1a", sk=.15); a.t(128, 220, "ほうじ茶ラテ", 24, "B", "#1a1a1a")
    return a.mask(lambda d: d.rounded_rectangle([10 * SS, 10 * SS, 246 * SS, 246 * SS], 40 * SS, fill=255))

@sign("sq", "TAX FREE / Wi-Fi", "decal_info")
def _(a):
    a.rect(0, 0, QW, QW, "#ffffff"); a.rr(10, 10, 236, 112, 14, "#1a8a4a"); a.t(128, 50, "TAX FREE", 42, "BSB", "#ffffff", tr=.06); a.t(128, 94, "免税手続きできます", 20, "B", "#ffffff")
    a.rr(10, 134, 236, 112, 14, "#2a6ad8")
    for r in (16, 32, 48): a.arc(66, 214, r, 225, 315, 7, "#ffffff")
    a.ell(66, 212, 6, 6, "#ffffff"); a.t(176, 176, "FREE", 34, "BSB", "#ffffff"); a.t(176, 214, "Wi-Fi", 34, "BSB", "#ffe23a")

@sign("sq", "ATM あさひな銀行", "atm")
def _(a):
    a.rect(0, 0, QW, QW, ["#173a7a", "#0e2a5c"]); a.ell(128, 70, 40, 40, "#ffffff"); M.rays(a, 128, 70, 37, 12, "#f2b730", 0, 15); a.ell(128, 70, 13, 13, "#173a7a")
    a.t(128, 150, "ATM", 70, "BSB", "#ffffff", tr=.1); a.t(128, 200, "あさひな銀行", 26, "B", "#f2b730"); a.t(128, 232, "8:00–21:00", 20, "BSB", "#ffffff"); lightbox(a, "#c8ccd2", 3)

@sign("sq", "交番 KOBAN", "koban")
def _(a):
    a.rect(0, 0, QW, QW, ["#f4f4f0", "#dcdcd4"]); a.ell(128, 66, 36, 36, "#c8a02a"); M.star(a, 128, 66, 28, "#ffffff", 5, .4); a.t(128, 146, "交番", 82, "B", "#1a1a1a", tr=.1); a.t(128, 212, "KOBAN", 36, "BSB", "#1a3a8a", tr=.4); edge(a, 1.1, .7)

@sign("sq", "薬 クロス灯", "pharmacy")
def _(a):
    a.rect(0, 0, QW, QW, "#ffffff"); M.ic_cross(a, 128, 104, 72, "#1f9a4a"); a.t(128, 104, "薬", 64, "B", "#ffffff"); a.t(128, 210, "処方せん受付", 30, "B", "#1f9a4a"); lightbox(a, "#c8ccd2", 3)

@sign("sq", "フロアガイド", "floor_guide")
def _(a):
    a.rect(0, 0, QW, QW, "#22252c"); a.rect(0, 0, QW, 44, "#e8b42a"); a.t(128, 22, "FLOOR GUIDE", 24, "BSB", "#22252c", tr=.2)
    for i, (f, n) in enumerate((("5F", "英会話・スクール"), ("4F", "クリニック"), ("3F", "カフェ・雑貨"), ("2F", "ファッション"), ("1F", "コンビニ"), ("B1", "レストラン"))):
        y = 62 + i * 32; a.t(30, y, f, 22, "BSB", "#e8b42a", "lm"); a.t(80, y, n, 21, "M", "#ffffff", "lm", w=160)
    lightbox(a, "#5a5e66", 3)

@sign("sq", "本日のランチ 黒板", "menu_board")
def _(a):
    a.rect(0, 0, QW, QW, "#7a4a24"); a.rect(12, 12, 232, 232, "#26302a"); g = seed("chalk")
    a.t(128, 48, "本日のランチ", 30, "B", "#f4f0e0", rough=.4); a.rect(40, 70, 176, 2, hx("#f4f0e0", .6))
    a.t(128, 106, "ハンバーグ定食", 26, "B", "#ffe08a", rough=.3); a.t(128, 146, "サラダ・スープ付", 20, "M", "#f4f0e0", rough=.3); a.t(128, 196, "¥980", 46, "BSB", "#ff9aa8", rough=.3)
    M.daisy(a, 36, 214, 14, "#ffe08a", "#ff9aa8"); M.daisy(a, 222, 40, 10, "#9ae8ff", "#ffffff")

@sign("sq", "コインロッカー", "locker")
def _(a):
    a.rect(0, 0, QW, QW, "#ffffff"); a.rr(10, 10, 236, 236, 18, "#2a2f3a")
    for i in range(3):
        for j in range(2): a.rr(60 + i * 46, 38 + j * 52, 40, 46, 4, "#ffffff"); a.ell(92 + i * 46, 60 + j * 52, 4, 4, "#2a2f3a")
    a.t(128, 178, "コインロッカー", 32, "B", "#ffffff", w=210); a.t(128, 216, "COIN LOCKER  →", 22, "BSB", "#ffd24a", tr=.06); edge(a)

@sign("sq", "タクシーのりば", "taxi")
def _(a):
    a.rect(0, 0, QW, QW, "#1a1a1a"); a.rect(0, 0, QW, 120, "#ffd21a"); a.t(128, 60, "TAXI", 76, "AB", "#1a1a1a", tr=.06)
    a.t(128, 166, "タクシー", 42, "B", "#ffffff"); a.t(128, 218, "のりば", 42, "B", "#ffd21a"); lightbox(a, "#8a8a8a", 3)

@sign("sq", "路上喫煙禁止", "no_smoking")
def _(a):
    a.rect(0, 0, QW, QW, "#ffffff"); a.ell(128, 92, 70, 70, "#d8202a"); a.ell(128, 92, 56, 56, "#ffffff"); a.rr(78, 84, 100, 18, 3, "#2a2a2a"); a.rect(162, 84, 16, 18, "#e8802a")
    a.line([(88, 52), (168, 132)], 14, "#d8202a"); a.t(128, 190, "路上喫煙禁止", 36, "B", "#1a1a1a", w=220); a.t(128, 228, "NO SMOKING ON STREET", 16, "BSB", "#d8202a", tr=.08, w=220); edge(a)

@sign("sq", "モフモバイル アプリ", "decal_logo2")
def _(a):
    a.rect(0, 0, QW, QW, "#16c0c8"); a.rr(18, 18, 220, 220, 52, ["#22c8d0", "#6a4ad8"]); ic_phone(a, 128, 110, 62, "#ffffff", "#6a4ad8"); a.ell(128, 104, 14, 14, "#ffffff")
    a.t(128, 206, "mofu", 40, "SG", "#ffffff")
    return a.mask(lambda d: d.rounded_rectangle([18 * SS, 18 * SS, 238 * SS, 238 * SS], 52 * SS, fill=255))


# ================================================================ 组装
def tone(im):
    """同 MC 招牌的压艳；灯箱夜里由着色器再提亮，白天别发荧光"""
    return M.tone(im)

def draw_cell(cat, k):
    x, y, w, h = cells(cat)[k]; name, kind, fn, bg = REG[cat][k]; a = A(w, h, bg); al = fn(a)
    rgb = tone(a.done())
    if al is None: alpha = np.full((h, w), 255, np.uint8)
    else:
        alpha = cv2.resize(np.asarray(al, np.float32), (w, h), interpolation=cv2.INTER_AREA).astype(np.uint8)
        rgb = bleed(rgb, alpha)
    im = np.dstack([rgb, alpha]); inner = im[BL:h - BL, BL:w - BL]
    return cv2.copyMakeBorder(inner, BL, BL, BL, BL, cv2.BORDER_REPLICATE)

def bleed(rgb, alpha):
    """透明处的颜色用最近的不透明色填（mipmap 不渗黑边）"""
    m = alpha >= 128
    if m.all() or not m.any(): return rgb
    src = rgb.copy(); src[~m] = 0; cur = m.astype(np.uint8); acc = src.astype(np.float32)
    for _ in range(64):
        if cur.all(): break
        s = cv2.blur(acc * cur[..., None], (3, 3)); c = cv2.blur(cur.astype(np.float32), (3, 3)); nw = (c > 0) & (cur == 0)
        acc[nw] = s[nw] / c[nw][..., None]; cur = (cur | nw).astype(np.uint8)
    return np.clip(acc, 0, 255).astype(np.uint8)

def main():
    for c in CAT:
        n = CAT[c][4] * CAT[c][5]
        if len(REG[c]) != n: raise SystemExit("%s 要 %d 格，现有 %d" % (c, n, len(REG[c])))
    names = [n for c in CAT for n, *_ in REG[c]]
    dup = {n for n in names if names.count(n) > 1}
    if dup: raise SystemExit("重名：%s" % dup)
    only = next((q[7:].split(",") for q in sys.argv if q.startswith("--only=")), None)
    if only and os.path.exists(OUT): big = np.asarray(Image.open(OUT).convert("RGBA")).copy()
    else: big = np.zeros((N, N, 4), np.uint8); only = None
    for c in CAT:
        if only and c not in only: continue
        for k, (x, y, w, h) in enumerate(cells(c)): big[y:y + h, x:x + w] = draw_cell(c, k)
        print("画完", c, len(REG[c]), flush=True)
    for p, im in ((OUT, big), (OUT_S, small(big))):
        tmp = p + ".tmp%d.png" % os.getpid(); Image.fromarray(im, "RGBA").save(tmp, optimize=True); os.replace(tmp, p)
    js = {"size": N, "cells": {c: cells(c) for c in CAT}, "names": {c: [r[0] for r in REG[c]] for c in CAT}, "kinds": {c: [r[1] for r in REG[c]] for c in CAT}, "night": NIGHT}
    open(JS, "w", encoding="utf-8", newline="\n").write(json.dumps(js, ensure_ascii=False, indent=1))
    for p in (OUT, OUT_S): write_import(p)
    print("ok", os.path.getsize(OUT) // 1024, "KB /", os.path.getsize(OUT_S) // 1024, "KB"); [print("换字体", k, *v) for k, v in M.SWAP.items()]
    if "--preview" in sys.argv: preview(big)

def small(big):
    """手机 2048²：颜色按不透明度加权缩小（镂空边不发黑），格子边界正好落在偶数像素上"""
    f = big.astype(np.float32); a = f[..., 3:] / 255; rgb = cv2.resize(f[..., :3] * a, (N // 2, N // 2), interpolation=cv2.INTER_AREA); aa = cv2.resize(a, (N // 2, N // 2), interpolation=cv2.INTER_AREA)[..., None]
    rgb2 = cv2.resize(f[..., :3], (N // 2, N // 2), interpolation=cv2.INTER_AREA); out = np.where(aa > 1e-3, rgb / np.maximum(aa, 1e-3), rgb2)
    return np.dstack([np.clip(out, 0, 255), np.clip(aa[..., 0] * 255, 0, 255)]).round().astype(np.uint8)

IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=4
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=2
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""
def write_import(p):
    """已有 .import（带 uid）就不动；没有就写一份最小的，让 Godot --import 补全"""
    q = p + ".import"
    if not os.path.exists(q): open(q, "w", encoding="utf-8", newline="\n").write(IMPORT)

def preview(big):
    """整张缩图 + 每类放大裁一块（带标签）→ _shots/preview/hr_sign_preview.jpg；分类放大另存 hr_sign_z_<类>.jpg"""
    def flat(im):
        a = im[..., 3:].astype(np.float32) / 255; chk = ((np.indices(im.shape[:2]).sum(0) // 16) % 2 * 40 + 180)[..., None].astype(np.float32)
        return (im[..., :3] * a + chk * (1 - a)).astype(np.uint8)
    def lab(img, txt):
        o = A(img.shape[1], 40, "#202020"); o.t(10, 20, txt, 24, "B", "#ffffff", "lm"); return np.vstack([o.done(), img])
    whole = lab(cv2.resize(flat(big), (2048, 2048), interpolation=cv2.INTER_AREA), "hr_sign.png 全图（4096² → 2048）")
    os.makedirs(PREV, exist_ok=True); parts = [whole]
    for c, (x0, y0, w, h, nc, nr) in CAT.items():
        crop = flat(big[y0:y0 + h * nr, x0:x0 + w * nc]); s = 2048 / crop.shape[1]; z = cv2.resize(crop, (2048, int(crop.shape[0] * s)), interpolation=cv2.INTER_AREA)
        z = lab(z, "%s  %d 格  %d×%d" % (c, nc * nr, w, h)); parts.append(z)
        cv2.imencode(".jpg", z[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 88])[1].tofile(PREV + "hr_sign_z_%s.jpg" % c)
    cv2.imencode(".jpg", np.vstack(parts)[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 85])[1].tofile(PREV + "hr_sign_preview.jpg")


if __name__ == "__main__": main()
