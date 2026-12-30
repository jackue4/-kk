"""HR 第二期 · 路口 220 米内其余核心楼的「自动精品楼」设计（bake_hero.py 调用）。
   名单：b_core == 1、占地离路口（原点）最近一格 < 220 米、不在第一期 blds.py 里、不碰樱丘地界 [-120, 244, 240, 356]。
   每栋：读 bldg.bin（高、层高、风格、颜色、种子）+ 占地（kit.Foot）+ 周边（各边外面街多宽、是不是转角、朝不朝路口），
   定类型（A 大型商业 / B 临街小商业 / C 写字楼幕墙 / D 转角楼 / E 高塔 / R 住商混合），再在这一类的材质、开间、层高、窗型、
   裙楼、竖框、楼层线、女儿墙、招牌、屋顶设备里按种子挑一套；相邻的楼挑的时候避开邻居用过的组合（材质 / 颜色 / 窗型 / 类型）。
   大屏（LED，boards kind 0）只给几栋朝路口的高楼（≤ 6 块）。招牌走 kit_auto.AutoPool（第 2 页优先，第 1 页隔 150 米才重用）。
   远景 / 手机档（l）走 kit_auto.lean_l 省面。"""
import math, json
import numpy as np
from kit import *
import kit_auto as KA
import blds as H

R_MAX = 220.0
MACHI = (-120.0, 244.0, 240.0, 356.0)          # 樱丘地界 x, z, w, h
MAX_SCREENS = 6
CAP_D = {"A": 14000, "E": 14000, "D": 9000, "C": 8000, "B": 6000, "R": 6000}
CAP_L = 420

# ---------------------------------------------------------------- 材质库
WALLS = {
    "tile_cream": (TILE, (.94, .91, .85)), "tile_white": (TILE, (.96, .96, .95)), "tile_brown": (TILE, (.76, .60, .50)), "tile_grey": (TILE, (.80, .80, .79)),
    "tile_salmon": (TILE, (.92, .76, .68)), "tile_green": (TILE, (.74, .82, .76)),
    "stone_warm": (STONE, (.98, .95, .90)), "stone_grey": (STONE, (.93, .93, .94)), "stone_dark": (STONE, (.58, .55, .52)), "stone_rose": (STONE, (.86, .74, .70)),
    "conc": (CONC, (.96, .96, .95)), "conc_dark": (CONC, (.64, .65, .66)), "conc_warm": (CONC, (.97, .94, .89)),
    "metal_dark": (METAL, (.42, .44, .48)), "metal_bronze": (METAL, (.56, .47, .39)), "metal_navy": (METAL, (.36, .40, .52)), "metal_green": (METAL, (.36, .46, .44)),
    "alu": (ALU, (.95, .96, .98)), "alu_champ": (ALU, (.91, .87, .79)), "alu_blue": (ALU, (.82, .88, .96)), "alu_white": (ALU, (.95, .95, .94)),
    "panel_white": (PANEL, (.93, .93, .91)), "panel_blue": (PANEL, (.72, .81, .90)), "panel_beige": (PANEL, (.91, .83, .73)), "panel_sage": (PANEL, (.68, .76, .68)),
    "panel_terra": (PANEL, (.84, .56, .46)), "panel_yellow": (PANEL, (.96, .86, .56)), "panel_mint": (PANEL, (.70, .87, .81)), "panel_lav": (PANEL, (.80, .76, .88)),
    "panel_char": (PANEL, (.33, .34, .37)), "panel_red": (PANEL, (.80, .30, .28)), "panel_teal": (PANEL, (.30, .56, .60)), "panel_orange": (PANEL, (.95, .62, .32)),
}
TYPE_WALLS = {
    # 第三轮「明亮干净」：主墙以浅混凝土 / 米白瓷砖 / 银铝板 / 白板 / 浅石材为主，彩色商业板留给临街小楼；深色金属只剩写字楼里一项（点缀），
    # 棕砖、深色金属主墙去掉（从天上看整片灰褐、和 220 米外的浅色老楼断层）
    "B": ["tile_cream", "tile_white", "tile_grey", "tile_salmon", "tile_green", "panel_blue", "panel_beige", "panel_sage", "panel_terra", "panel_yellow", "panel_mint",
          "panel_lav", "panel_red", "panel_teal", "panel_orange", "conc", "conc_warm", "alu_white", "stone_rose", "panel_white", "tile_white"],
    "R": ["tile_cream", "tile_white", "panel_blue", "tile_grey", "tile_salmon", "panel_beige", "panel_white", "panel_sage", "conc", "conc_warm", "stone_grey", "panel_lav"],
    "C": ["alu", "alu_blue", "alu_champ", "stone_grey", "stone_warm", "alu_white", "conc", "tile_white", "panel_white", "alu", "alu_blue", "metal_dark"],
    "A": ["stone_warm", "alu_champ", "panel_white", "alu", "stone_rose", "alu_white", "tile_white"],
    "D": ["alu_white", "alu", "panel_white", "tile_white", "stone_warm", "alu_blue", "panel_blue", "alu_champ"],
    "E": ["alu", "alu_blue", "alu_white", "alu_champ", "stone_grey"],
}
# 窗型：网页档没有楼层线 / 竖框的真几何，带形窗、幕墙多了远看就是一片蓝横条（老楼那种「大色块」），所以临街小楼、住宅以单窗为主
TYPE_SKINS = {"B": ["punch", "punch", "punch", "rib", "res"], "R": ["res", "res", "punch"], "C": ["cw", "cw", "rib", "punch", "punch"],
              "A": ["rib", "cw", "punch", "slit", "slit"], "D": ["rib", "cw", "punch", "punch"], "E": ["cw", "cw", "rib"]}
GLASS = [(.92, .96, 1.0), (.84, .92, 1.0), (.90, .98, .96), (.96, .96, 1.0), (.80, .88, .96), (1.0, .97, .92)]
SHOP_FASCIA = [(.93, .93, .91), (.80, .85, .92), (.22, .24, .28), (.90, .90, .88), (.86, .80, .70), (.95, .85, .2), (.62, .1, .12), (.1, .3, .45)]
NEON = [(1, .55, .25), (.35, .85, 1), (1, .35, .6), (.95, .9, .6), (.5, 1, .6), (.75, .5, 1)]
TNAME = {"A": "商业综合体", "B": "临街商铺楼", "C": "写字楼", "D": "转角楼", "E": "高塔", "R": "住商楼"}


# ---------------------------------------------------------------- 名单 / 周边
def candidates(city, exclude):
    ys, xs = np.nonzero(city.bid); bb = city.bid[ys, xs].astype(np.int64); d = np.hypot(xs - 1023.5, ys - 1023.5)
    dmin = np.full(city.count, 1e9); np.minimum.at(dmin, bb, d); R = city.R; out = []
    for b in range(1, city.count):
        if dmin[b] >= R_MAX or R["core"][b] != 1 or b in exclude: continue
        x0, z0, x1, z1 = int(R["x0"][b]) - 1024, int(R["z0"][b]) - 1024, int(R["x1"][b]) - 1024 + 1, int(R["z1"][b]) - 1024 + 1
        mx, mz, mw, mh = MACHI
        if x1 > mx and x0 < mx + mw and z1 > mz and z0 < mz + mh: continue
        out.append(b)
    out.sort(key=lambda b: dmin[b]); return out, dmin


def neighbours(city, bids, pad=7):
    s = set(bids); nb = {b: set() for b in bids}; R = city.R
    for b in bids:
        m, ox, oz = city.mask(b, pad)
        k = np.ones((2 * pad + 1, 2 * pad + 1), np.uint8); dm = cv2.dilate(m.astype(np.uint8), k) > 0
        z0, x0 = oz + 1024, ox + 1024; sub = city.bid[z0:z0 + m.shape[0], x0:x0 + m.shape[1]]
        for o in np.unique(sub[dm[:sub.shape[0], :sub.shape[1]]]):
            o = int(o)
            if o != b and o != 0: nb[b].add(o)
    return nb


def context(city, B, dist):
    r = city.R[B.b]; h = float(B.top - B.G0); area = int(B.F.m.sum())
    ws = {}
    for g in B.segs:
        if g.open and g.L > 2.0: ws[g.i] = KA.street_width(city, B, g)
    front = [g for g in B.segs if g.i in ws and ws[g.i] >= 7.0]
    main = max(front or [g for g in B.segs if g.open] or B.segs, key=lambda g: g.L * (1 + min(ws.get(g.i, 0), 30) / 15))
    # 转角：两条临街长边法线夹角 ≥ 60°
    corner = False; ff = [g for g in front if g.L >= 6 and ws[g.i] >= 10]
    for i in range(len(ff)):
        for j in range(i + 1, len(ff)):
            if ff[i].n2 @ ff[j].n2 < .5: corner = True
    c = B.poly.mean(0); to0 = -c / max(np.hypot(*c), 1e-6)
    face = {g.i: float(g.n2 @ to0) for g in B.segs}
    return dict(h=h, area=area, dist=float(dist), style=int(r["style"]), col=(r["r"] / 255., r["g"] / 255., r["b"] / 255.), seed=int(r["seed"]), fh=float(r["fh"]),
                ws=ws, front=front, main=main, corner=corner, face=face, c=c)


def typology(cx, rng):
    h, a, d, st = cx["h"], cx["area"], cx["dist"], cx["style"]
    if h >= 50: return "E"
    if a >= 1400 and h >= 16: return "A"
    if cx["corner"] and h >= 13 and a >= 180 and d < 200 and rng.rand() < .75: return "D"
    if h <= 10: return "B" if (cx["front"] and rng.rand() < .8) else "R"
    if h <= 24:
        if a < 260 and cx["front"]: return "B" if rng.rand() < .8 else "R"
        return "B" if (cx["front"] and rng.rand() < .55) else ("R" if rng.rand() < .6 else "C")
    if a < 220 and cx["front"] and rng.rand() < .6: return "B"           # 窄高的杂居楼：招牌挂满
    if st in (0, 4) or rng.rand() < .5: return "C"
    return "A" if a > 700 else ("R" if rng.rand() < .35 else "C")


def options(cx, typ, rng, n=7):
    """这一类里按种子出 n 套候选（材质 / 窗型 / 玻璃 / 开间 / 裙楼 …）"""
    out = []
    for _ in range(n):
        w = TYPE_WALLS[typ][rng.randint(len(TYPE_WALLS[typ]))]
        sk = TYPE_SKINS[typ][rng.randint(len(TYPE_SKINS[typ]))]
        out.append(dict(typ=typ, wall=w, skin=sk, glass=rng.randint(len(GLASS)), bay=float(rng.choice([1.8, 2.1, 2.4, 2.7, 3.0, 3.3, 3.6])),
                        fins=bool(rng.rand() < (.65 if typ in "CE" else .2)), corners=bool(rng.rand() < (.5 if typ in "ACDE" else .15)),
                        pod=int(rng.choice([0, 1, 1, 2, 3])) if typ in "ACDE" else int(rng.rand() < .35), r=rng.rand(8)))
    return out


def sim(a, b):
    s = 0.0
    if a["wall"] == b["wall"]: s += 4
    elif WALLS[a["wall"]][0] == WALLS[b["wall"]][0]: s += 1.5
    if a["skin"] == b["skin"]: s += 2
    if a["typ"] == b["typ"]: s += 1
    if a["glass"] == b["glass"]: s += .5
    if abs(a["bay"] - b["bay"]) < .2: s += .5
    return s


# ---------------------------------------------------------------- 一栋楼的 spec
def make_spec(B, cx, o, screen_seg):
    typ = o["typ"]; r = o["r"]; wall = WALLS[o["wall"]]; main = cx["main"]; front = {g.i for g in cx["front"]}
    gl = GLASS[o["glass"]]; fh = float(np.clip(cx["fh"] + (r[0] - .5) * .5, 3.2, 4.3))
    if typ == "R": fh = float(np.clip(fh - .4, 3.0, 3.4))
    gf = float(np.clip(4.2 + r[1] * 1.0, 4.0, 5.4)) if typ in "ABD" else 4.4
    main_skin = o["skin"]; pod = o["pod"]
    # 裙楼 / 顶层 / 背面
    pod_skin = {"A": ["wall", "louver", "shopup", "slit"], "D": ["shopup", "rib", "wall"], "C": ["shopup", "rib"], "E": ["rib", "shopup"], "B": ["shopup"], "R": ["shopup"]}[typ][int(r[2] * 10) % (4 if typ == "A" else 3 if typ == "D" else 2 if typ in "CE" else 1)]
    back_skin = {"cw": "cw" if typ in "CE" else "rib", "rib": "rib", "punch": "punch", "res": "punch", "slit": "slit"}.get(main_skin, "punch")
    if B.nf > 1 and (B.top - B.G0) / max(1, B.nf) < 2.6: main_skin = back_skin = "punch"
    if typ == "R": back_skin = "punch"
    crown = typ in "CE" and r[3] < .45 and B.nf > 6

    def skin(B_, g, k):
        if k == 0: return None
        main_skin = B_.S.get("skin", "punch")
        if g.i not in front and g is not main and typ in "BR" and cx["ws"].get(g.i, 0) < 5: return "wall" if B_.nf <= 3 else back_skin
        if 1 <= k <= pod and k < B_.nf - 1: return pod_skin
        if crown and k == B_.nf - 1: return "louver"
        if g.i not in front and g is not main: return back_skin
        if main_skin == "res" and g.i not in front: return "punch"
        return main_skin
    wl, wc = wall
    shop = dict(fascia=float(0.9 + r[4] * .4), bay=float(3.6 + r[5] * 1.4), frame=[T_ALU, T_GOLD, T_DOOR, T_WOOD, T_ALU][int(r[6] * 5)],
                canopy=float(.2 + r[7] * .5) if typ in "BR" else .25, decal=.2 if typ == "B" else .1, fascia_col=SHOP_FASCIA[int(r[3] * 8) % 8],
                names=[("wide", None), ("strip", None), ("wide", None)] * (6 if typ in "ABD" else 3))     # 第三轮：每个店面开间都有店招（不再退回无字霓虹条）
    if typ in "CE": shop["names"] = [("wide", None), ("strip", None)] * 3        # 第三轮：写字楼首层店面也挂店招（原来只有 2 块）
    pmat = wall if r[2] < .7 else WALLS[["alu_white", "conc", "panel_white", "alu"][int(r[5] * 4) % 4]]
    S = dict(name="AUTO %d" % B.b, type=typ, gf=gf, fh=fh, bay=o["bay"], skin=main_skin, skin_fn=skin, wall=wall, glass_col=gl,
             rib_wall=wall if wl != CW else (CONC, (.8, .8, .8)), punch_wall=wall, rib_f=(.28 + r[0] * .08, .82 + r[1] * .06),
             corners=o["corners"] and B.nf >= 4, corner_mat=WALLS[["alu", "stone_grey", "metal_dark", "tile_white"][int(r[7] * 4) % 4]],
             parapet=float(.9 + r[6] * .5), parapet_mat=pmat, shop=shop, band_out=float(.12 + r[4] * .2),
             band_strip=[T_SLAB, T_COPING, T_ALU, T_STEP][int(r[1] * 4) % 4], sills=typ != "C", ac=.5 if typ == "R" else .3, balc=float(.8 + r[2] * .4),
             focus=tuple((main.mid() + main.n2 * 15).tolist()), louver_col=(.84, .86, .88), party=(CONC, PARTY))
    if o["fins"]: S["fins"] = dict(strip=[T_ALU, T_ALU, T_ALU, T_DARK][int(r[3] * 4) % 4], w=.1 + r[4] * .1, d=.3 + r[5] * .15, every=1 if o["bay"] >= 2.4 else 2, on={"cw", "rib"})
    if typ == "B" and B.nf >= 3 and r[0] < .4: S["bands"] = {"punch", "rib", "wall"}
    S["_o"] = o; S["_cx"] = cx; S["_screen"] = screen_seg
    S["extra"] = [extras]; S["custom"] = custom
    return S


def custom(B, M, D):
    """d 照 kit 的整套（立面 + 线条 + 女儿墙 + 屋面）；l 走省面"""
    if D: B.facades(M, D); B.parapet(M, D); B.roof(M, D)
    else: KA.lean_l(B, M)


# ---------------------------------------------------------------- 招牌 / 设备
def extras(B, M, D):
    S = B.S; o = S["_o"]; cx = S["_cx"]; typ = o["typ"]; r = o["r"]; rng = B.rnd(5, 1)
    main = cx["main"]; front = sorted(cx["front"], key=lambda g: -g.L * min(cx["ws"][g.i], 30))[:3]
    if main not in front and main.open: front = [main] + front[:2]
    nf = B.nf; lv = B.lv; top = B.top
    neon = NEON[int(r[1] * 6) % 6]; avoid = []
    # 大屏（朝路口的几栋高楼）
    sg = S.get("_screen"); scr = None
    if sg is not None:
        g = next((h for h in B.segs if h.i == sg), None)
        if g is not None:
            w = float(min(g.L - 3.0, 16.0, (top - lv[min(2, nf - 1)]) * 1.5)); hh = w * 9 / 16
            if w >= 8: H.screen(B, M, D, g, g.L / 2, top - hh / 2 - 2.2, w, hh, int(B.b * 7) % 24); scr = (g.i, (g.L - w) / 2 - .7, (g.L + w) / 2 + .7, top - hh - 2.9, top - 1.5); B.__dict__.setdefault("_big", []).append(scr)
    for fi, g in enumerate(front):
        if not g.open or g.L < 4: continue
        ws = cx["ws"][g.i]
        # 第三轮招牌加密（商业楼 A / B / D 临街面的 2~6 层）：竖招牌每 1~2 跨一块、每个商业层一条楼层灯箱条、2~4 层窗贴、
        # 伸出方灯箱、首层墙垛海报（dense_signs）；住商楼 R 只给一块竖招牌 + 一块方灯箱
        big = typ in "ABD" and fi < 2 and g.L >= 8 and nf >= 4; strips = False
        if big:         # 大幅广告的位置先登记，灯箱条 / 窗贴让开它（SCN-11）
            kind = "big" if (typ == "A" or g.L >= 12) else "wide"
            w = float(min(g.L - 2.0, 12.0 if kind == "big" else 7.0)); xb = g.L * (.5 if fi == 0 else .42)
            ky = min(nf - 2, 2 + int(r[fi + 2] * max(1, nf - 4))); yb = lv[ky] + .3
            # SCN-13：带阳台的楼层不挂大广告（原来海报压在栏杆和阳台板后面），只占格不画
            hb = w / (2.0 if kind == "big" else 4.0) + .2; flat = not any(lv[k] < yb + hb and lv[k + 1] > yb and (B.skin(g, k) or "").split(":")[0] == "res" for k in range(1, nf))
            if flat: B.__dict__.setdefault("_big", []).append((g.i, xb - w / 2 - .1, xb + w / 2 + .1, yb - .1, yb + w / (2.0 if kind == "big" else 4.0) + .2))
        if typ in "BDA" or (typ == "R" and fi == 0):
            strips = dense_signs(B, M, D, g, typ, fi, r)
        # 大幅广告 / 横招牌挂在上层墙上
        if big:
            cov = scr is not None and scr[0] == g.i and xb - w / 2 < scr[2] and xb + w / 2 > scr[1] and yb < scr[4] and yb + w / (2.0 if kind == "big" else 4.0) > scr[3]      # 整块压在大屏后面的只占格不画（SCN-11）
            H.lightbox(B, M, D, g, xb, yb, kind, w=w, out=.3, neon_col=neon if r[4] < .5 else None, draw=flat and not cov)
        elif typ == "R" and fi == 0 and nf >= 2:
            H.lightbox(B, M, D, g, g.L * .5, lv[1] + .35, "strip", w=float(min(4.6, g.L - 1.4)), out=.15, draw=not strips)      # 二层已经有灯箱条的只占格（远景档还画这条，那边没有灯箱条）
        # 窗贴（二层玻璃上）
        if typ == "B" and nf >= 2 and g.L >= 5 and D:
            H.decal(B, M, D, g, g.L * .3, lv[1] + 1.2, .9, .03, ("ad", g.i, 1), want="#貼り紙|窓貼り|POP|ポスター")
        # 竖霓虹
        if typ in "BD" and r[5] < .5 and nf >= 3: H.vneon(M, D, g, .14, lv[1] + .3, top, neon)      # .25 正好是阳台板 / 栏杆侧面那条线（SCN-11）
    # 楼名 / 屋顶广告
    if typ in "CE" or (typ in "AD" and sg is None):
        if D: H.name_box(B, M, D, main, main.L / 2, h=float(1.3 + r[6] * .9), key=("nm",))
        else: KA.name_box_l(B, M, main, main.L / 2, h=float(1.3 + r[6] * .9), key=("nm",))
    if typ in "BR" and main.open and top - B.G0 < 28 and cx["ws"].get(main.i, 0) >= 8 and r[7] < (.8 if typ == "B" else .45) and main.L >= 7:     # 第三轮：B 类屋顶广告架 55% → 80%
        w = float(min(main.L - 2, 11.0)); kind = "big" if w >= 8 else "wide"
        if D: H.billboard(B, M, D, main, main.L / 2, w, kind, lift=.4, o=-1.8, key=("bb",))
        else: KA.billboard_l(B, M, main, main.L / 2, w, kind, lift=.4, o=-1.8, key=("bb",))
        avoid.append((*main.mid().tolist(), w / 2 + 2))
    # 墙上空调 / 落水管（背面、侧面）
    if D:
        for g in B.segs:
            if g in front or g.L < 4: continue
            if g.open or g.nb_top + 1 < top:
                ks = [k for k in range(1, nf) if lv[k] > (g.nb_top if not g.open else -1e9)]
                for k in ks[::2 if typ in "CE" else 1][:6]:
                    if rng.rand() < (.6 if typ in "BR" else .3): H.wall_ac(B, M, D, g, g.L * (.2 + .6 * rng.rand()), lv[k] + .25, .9)
                if g.open and rng.rand() < .5: H.downpipe(M, D, g, .5, lv[0], top + B.ph)
    # 屋顶设备
    items = {"E": [("stair", (6, 4, 3.6)), ("tower", (3.5, 3.5, 2.8)), ("tower", (3.5, 3.5, 2.8)), ("mech", (6, 3, 2.2)), ("ac", (5, 1.2, 1)), ("mast", (0, 0, 12)), ("dish", (1.6, 0, 0))],
             "A": [("stair", (5, 3.5, 3.4)), ("tower", (3.2, 3.2, 2.6)), ("mech", (5, 2.5, 2.0)), ("ac", (4.5, 1.2, 1)), ("ac", (3.5, 1.2, 1)), ("tank", (2.4, 2.4, 2.2)), ("skylight", (6, 3, 1))],
             "C": [("stair", (4.5, 3.2, 3.2)), ("tower", (3, 3, 2.5)), ("mech", (4.5, 2.4, 2)), ("ac", (4, 1.2, 1)), ("mast", (0, 0, 7)), ("dish", (1.4, 0, 0))],
             "D": [("stair", (4, 3, 3.2)), ("mech", (4, 2.2, 2)), ("ac", (3.5, 1.2, 1)), ("tank", (2.2, 2.2, 2))],
             "B": [("stair", (3, 2.6, 2.8)), ("ac", (2.5, 1.2, 1)), ("tank", (1.8, 1.8, 1.6)), ("ac", (2, 1.2, 1))],
             "R": [("tank", (2, 2, 1.8)), ("ac", (3, 1.2, 1)), ("stair", (3, 2.6, 2.8)), ("ac", (2, 1.2, 1))]}[typ]
    P = B.off(-1.6); span = float(min(np.ptp(P[:, 0]), np.ptp(P[:, 1])))
    if span > 5:
        k = max(1, min(len(items), int(abs(area2(P)) / 22)))
        sel = items[:k] if D else ([it for it in items[:k] if it[0] == "stair"][:1] if typ in "AE" else [])
        if sel: H.roof_items(B, M, D, sel, seed=B.b, margin=1.6 if span < 12 else 2.2, avoid=avoid)


# ---------------------------------------------------------------- 第三轮招牌加密（SIGN3）
# 招牌格是有数的（三页合计竖招牌 40、横招牌 80、灯箱条 128、方牌 96，重用要隔 ≥ 120 米），路口一带楼挤，
# 密度按「120 米内的需求 ≈ 格数」配：竖招牌每 2 跨一块、第三面起只一块；窗贴 / 海报 / 方灯箱只给前两面
DENSE = {"B": dict(kmax=5, every=2, gap=2.6, cap=4.0, strip_k=5, dec=.18, ps=1, pp=.35), "D": dict(kmax=3, every=2, gap=3.6, cap=6.0, strip_k=3, dec=.15, ps=1, pp=.2),
         "A": dict(kmax=3, every=2, gap=3.6, cap=6.5, strip_k=3, dec=.15, ps=1, pp=.2), "R": dict(kmax=2, every=99, gap=9, cap=99, strip_k=1, dec=.1, ps=1, pp=.15)}
BODY = [(.95, .95, .95), (.15, .15, .17), (.85, .2, .18), (.98, .82, .2), (.2, .35, .7)]


def dense_signs(B, M, D, g, typ, fi, r):
    """一面临街墙：竖招牌（开间分界每 1~2 跨、离端头 ≥ .8 米、互相 ≥ gap 米，左右交错高低；远景档照抄省面版）、
       楼层灯箱条（落在竖招牌之间最宽的空当，每个商业层一条；B 类前两面带楼层号且进远景档，其余只进精细档）、
       2~4 层窗贴、伸出方灯箱（端头、二三层）、首层墙垛海报。招牌格都走 AutoPool（三页发完按 ≥ 120 米重用）"""
    P = DENSE[typ]; nf = B.nf; lv = B.lv; strips = False
    if not g.open or g.L < 3.2 or nf < 2: return strips
    kmax = min(nf - 1, P["kmax"]); y0 = lv[1] + .35; y1 = lv[kmax + 1] - .3
    # ---- 竖招牌位置
    xs = []
    if y1 - y0 >= 2.4 and (typ != "R" or nf >= 3):
        cand = [x - g.rs for x in g.run.xs[1:-1] if g.rs + .8 < x < g.rs + g.L - .8][::P["every"]] if typ != "R" else []
        if not cand: cand = [.85] if g.L < 9 else [.85, g.L - .85]
        cap = max(1, int(g.L / P["cap"])) if fi < 2 else max(1, int(g.L / P["cap"] / 2))
        for x in cand:
            if all(abs(x - q) >= P["gap"] for q in xs) and len(xs) < cap: xs.append(float(x))
        if typ == "R": xs = xs[:1]
    # ---- 空当（竖招牌之间），从宽到窄
    pts = [0.3] + sorted(xs) + [g.L - .3]; gaps = sorted(((pts[j + 1] - pts[j], (pts[j] + pts[j + 1]) / 2) for j in range(len(pts) - 1)), reverse=True)
    # SCN-13：碰上大幅广告 / 大屏的竖招牌挪到它边上，躲开灯箱条和端头方灯箱；没地方就只占格不挂（原来从海报正中间伸出来，画面劈成两半）。
    # 灯箱条、方灯箱照旧按 xs 排，取图顺序不变：店种、街边物件、行人路网的编号都跟着不变
    busy = [(m - min(5.0, w - .7) / 2 - .5, m + min(5.0, w - .7) / 2 + .5) for w, m in gaps[:2] if w >= 2.6] + [(e - 1.4, e + 1.4) for e in (.55, g.L - .55)]
    put = list(xs)
    for i, x in enumerate(xs):
        # 高 ≤ 4.4 米（宽 1.1 米 + 支架 .38 ≤ DESIGN §0 的挑出 1.5 米）；三档高低错开，铺满 2~6 层
        hh = float(np.clip(min(y1 - y0, B.fh * (1.15 if (i + fi) % 2 else 1.0)), 2.4, 4.4)); yy = y0 + min(((i + fi) % 3) * B.fh * 1.1, max(0.0, y1 - y0 - hh))
        if H.hidden(B, g, x - .5, x + .5, yy, yy + hh):
            side = [e for q in B._big if q[0] == g.i for e in (q[1] - .7, q[2] + .7)]
            side = [e for e in side if .8 <= e <= g.L - .8 and not H.hidden(B, g, e - .5, e + .5, yy, yy + hh) and not any(a < e < b for a, b in busy)
                    and all(abs(e - q) >= 1.8 for k, q in enumerate(put) if k != i and q is not None)]
            put[i] = x = min(side, key=lambda e: abs(e - x)) if side else None
            if x is None: B.take(("db", g.i, i), "blade"); continue
        if D: H.blade(B, M, D, g, x, yy, hh, body=BODY[int(r[(i + fi) % 8] * 5) % 5], key=("db", g.i, i), lean=True)
        else: KA.blade_l(B, M, g, x, yy, hh, key=("db", g.i, i))
    # ---- 楼层灯箱条：最宽空当每层一条（带楼层号）；长立面第二宽空当再一条（不带楼层号，只进精细档）
    fl = [k for k in range(1, min(nf - 1, P["strip_k"]) + 1) if k + 1 < len(lv)]
    if typ == "R": fl = fl[:1]
    body = (.12, .12, .14) if r[2] < .35 else (.88, .88, .87)
    if fl and gaps and gaps[0][0] >= 2.6:
        w = float(min(5.0, gaps[0][0] - .7))
        if fi < 2 and (D or typ == "B"): H.tenants(B, M, D, g, gaps[0][1], fl, w=w, body=body); strips = True
    if fi >= 2: return strips
    if D and typ in "BA" and fi == 0 and len(gaps) > 1 and gaps[1][0] >= 3.2 and g.L >= 10:
        w = float(min(4.4, gaps[1][0] - .7))
        for k in fl[:4]: H.lightbox(B, M, D, g, gaps[1][1], lv[k] + .32, "strip", w=w, key=("fs2", g.i, k), out=.15, body=body, reuse=True)
    # ---- 窗贴（2~4 层；凹窗贴在玻璃前，平窗贴在墙面前）
    if D:
        for k in range(1, min(nf - 1, 3) + 1):
            sk = (B.skin(g, k) or "").split(":")[0]
            if sk in ("slit", "louver", "wall", "blank", "none", ""): continue
            rec = sk in ("punch", "rib") and not (len(g.run.segs) > 1 or g.run.bw < 1.5)
            H.win_decals(B, M, D, g, [k], prob=P["dec"], sz=.7 if g.run.bw < 2.4 else .85, o=-.2 if rec else .03, seed=k + 7 * fi)
    # ---- 伸出方灯箱：端头（离最近的竖招牌 ≥ 1.4 米），二、三层
    n = 0
    for x in (g.L - .55, .55):
        if n >= P["ps"] or g.L < 4: break
        if any(abs(x - q) < 1.4 for q in xs): continue
        k = 1 + n % max(1, min(2, nf - 1))
        if k + 1 >= len(lv): break
        H.proj_sign(B, M, D, g, x, lv[k] + .8, .95 if typ != "R" else .85, key=("dps", g.i, n)); n += 1
    # ---- 首层墙垛海报
    H.pier_posters(B, M, D, g, prob=P["pp"], seed=fi); return strips


# ---------------------------------------------------------------- 总入口
def designs(city, pool_main, exclude, say=print):
    """返回 [(楼号, spec, Bld 已建好)]（按离路口由近到远），招牌池 AutoPool 也一起返回"""
    bids, dmin = candidates(city, exclude); nb = neighbours(city, bids)
    cen = {b: (float((int(city.R["x0"][b]) + int(city.R["x1"][b])) / 2 - 1023.5), float((int(city.R["z0"][b]) + int(city.R["z1"][b])) / 2 - 1023.5)) for b in range(1, city.count)}
    ban = ["STELLA FRONT", "ORBIT GATE", "EKIMAE", "NOVA 248", "HACHI ARCADE", "GIGADEN", "ギガデン", "SAKURA DEPT", "KITE TOWER", "AZUR GATE", "NORTH LINE", "SKYLINE GATE", "案内"]
    pool = KA.AutoPool(pool_main, ban)
    say("自动楼候选 %d 栋（%.0f 米内），招牌图集 %d 页" % (len(bids), R_MAX, pool_main.pages))
    # 第一遍：占地 / 周边 / 类型 / 选型（避开邻居）
    pre = {}; chosen = {}
    for b in bids:
        B = None
        for fp in (dict(eps=0.8), dict(eps=0.5), dict(eps=1.2), dict(eps=0.4, snap=4.0)):     # 占地拟合：出界 > 0.6 米就换参数再拟
            S0 = dict(name="AUTO %d" % b, bay=3.0, gf=4.4, fh=float(city.R["fh"][b]), parapet=1.0, fp=fp)
            try: Bt = Bld(city, b, S0, pool)
            except Exception as e: continue
            mo = Bt.F.max_out(Bt.poly)
            if B is None or mo < B[1]: B = (Bt, mo, fp)
            if mo < .6: break
        if B is None: say("  自动楼 %d 占地拟合失败，跳过" % b); continue
        if B[1] > 1.0: say("  自动楼 %d 占地出界 %.2f 米（已是几种拟合里最好的）" % (b, B[1]))
        B, fp = B[0], B[2]
        if len(B.poly) < 3 or abs(area2(B.poly)) < 6: say("  自动楼 %d 占地太小，跳过" % b); continue
        cx = context(city, B, dmin[b]); rng = np.random.RandomState(cx["seed"] * 131 + b * 7 + 1)
        typ = typology(cx, rng); ops = options(cx, typ, rng)
        best = min(ops, key=lambda o: sum(sim(o, chosen[n]) for n in nb[b] if n in chosen) + .01 * ops.index(o))
        chosen[b] = best; pre[b] = (B, cx)
    # 大屏：朝路口的高楼里挑最显眼的几块
    cand = []
    for b, (B, cx) in pre.items():
        if cx["h"] < 24 or chosen[b]["typ"] not in "ACDE": continue
        for g in B.segs:
            f = cx["face"][g.i]
            if g.open and g.L >= 12 and f > .6 and cx["ws"].get(g.i, 0) >= 12: cand.append((g.L * f * min(cx["h"], 60) / max(cx["dist"], 40), b, g.i))
    cand.sort(reverse=True); scr = {}
    for sc, b, gi in cand:
        if len(scr) >= MAX_SCREENS: break
        if b not in scr: scr[b] = gi
    out = []
    for b in bids:
        if b not in pre: continue
        B, cx = pre[b]; o = chosen[b]
        S = make_spec(B, cx, o, scr.get(b)); S["fp"] = B.S.get("fp", {})
        B2 = Bld(city, b, S, pool)
        B2.__dict__["_auto"] = True
        out.append((b, S, B2))
    say("自动楼：%d 栋，类型 %s，大屏 %d 块" % (len(out), {t: sum(1 for b in chosen if chosen[b]["typ"] == t and b in pre) for t in "ABCDER"}, len(scr)))
    return out, pool


def simplify(S):
    """超预算时的降档：去竖框、窗台、阳台，转角柱"""
    S = dict(S); S.pop("fins", None); S["sills"] = False; S["corners"] = False
    if S.get("skin") == "res": S["skin"] = "punch"
    return S
