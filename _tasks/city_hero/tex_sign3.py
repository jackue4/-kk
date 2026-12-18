"""HR 招牌图集第三页（管「密」：小件多）→ content/map_shibuya/textures/hr_sign3.png（PC 4096² RGBA）+ hr_sign3_s.png（手机 2048²）+ _tasks/city_hero/sign_atlas3.json。
   用法：python _tasks/city_hero/tex_sign3.py [--only=blade,wide,strip,sq] [--preview]
   版式和第一、二页不同（每类的格子都在 json 的 cells 里，烘焙侧照 json 取；格子第 5 个数 = 3 → 层 104 发光 / 105 不发光）：
     blade 竖招牌 256×1024 ×24：y 0~1023 一排 16 格 + y 1024~2047、x 0~2047 一排 8 格
     wide  横招牌 1024×256 ×16：x 2048~4095、y 1024~2047（2 × 4）+ x 0~2047、y 2048~3071（2 × 4）
     strip 楼层灯箱条 512×64 ×64：x 2048~4095、y 2048~3071（4 × 16）
     sq    方牌 256×256 ×64：y 3072~4095（16 × 4）；上两排（y < 3584）= 伸出的方灯箱面（袖看板，夜里亮），下两排 = 贴纸 / 海报 / 价目板（不亮）
   夜里亮度按区：v < 0.75（竖招牌 / 横招牌 / 灯箱条）1.0，sq 上两排 0.9，下两排 0.4（hr_bldg.gdshaderinc 层 104 同此）。
   画布 / 字体 / 小图标借 tex_sign.py、tex_sign2.py（import，不改它们）；店名全部自编，启动时查：本页不重名、不和第一 / 二页源码撞名。"""
import os, sys, json, math, importlib.util
import numpy as np, cv2
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
def _load(n, p):
    sp = importlib.util.spec_from_file_location(n, p); m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m); return m
T = _load("hr_tex_sign", HERE + "/tex_sign.py"); T2 = _load("hr_tex_sign2", HERE + "/tex_sign2.py")
M, A, SS, N, BL, TAU = T.M, T.A, T.SS, T.N, T.BL, math.tau
hx, mx, seed, smooth = M.hx, M.mx, M.seed, M.smooth
TEX, PREV = T.TEX, T.PREV
OUT = TEX + "hr_sign3.png"; OUT_S = TEX + "hr_sign3_s.png"; JS = HERE + "/sign_atlas3.json"
lightbox, edge, pill, burst, stripes = T.lightbox, T.edge, T.pill, T.burst, T.stripes
neon, tenants, plan = T2.neon, T2.tenants, T2.plan

# ---------------------------------------------------------------- 版式（区域：x0, y0, 格宽, 格高, 列, 行）
CAT = {"blade": [(0, 0, 256, 1024, 16, 1), (0, 1024, 256, 1024, 8, 1)],
       "wide": [(2048, 1024, 1024, 256, 2, 4), (0, 2048, 1024, 256, 2, 4)],
       "strip": [(2048, 2048, 512, 64, 4, 16)],
       "sq": [(0, 3072, 256, 256, 16, 4)]}
NIGHT = {"blade": 1.0, "wide": 1.0, "strip": 1.0, "sq": 0.9, "sq_low": 0.4}
def cells(cat):
    out = []
    for x0, y0, w, h, nc, nr in CAT[cat]: out += [[x0 + (k % nc) * w, y0 + (k // nc) * h, w, h] for k in range(nc * nr)]
    return out
REG = {c: [] for c in CAT}
BRANDS = []
def reg(cat, name, kind, bg, fn, brands=()): REG[cat].append((name, kind, fn, bg)); BRANDS.extend(brands)
def fnt(s): return "BSB" if all(ord(c) < 0x2000 for c in s) else "B"
def dk(c, k=.35): return mx(c, "#000000", k)
def lt(c, k=.35): return mx(c, "#ffffff", k)


# ---------------------------------------------------------------- 小图标（统一接口 ico(a, 名, x, y, r, 前景, 背景)）
def ico(a, n, x, y, r, c, bg):
    I = {"bowl": lambda: M.ic_bowl(a, x, y + r * .15, r * .9, c, bg, c), "cup": lambda: M.ic_cup(a, x - r * .1, y, r * .85, c, bg),
         "beer": lambda: M.ic_beer(a, x - r * .15, y, r * .85, c, lt(c, .6), c), "tooth": lambda: M.ic_tooth(a, x, y, r * .85, c),
         "scissors": lambda: T.ic_scissors(a, x, y, r * .9, c, bg), "note": lambda: T.ic_note(a, x, y, r * .85, c), "pad": lambda: T.ic_pad(a, x, y, r * .9, c, bg),
         "book": lambda: M.ic_book(a, x, y, r, c, bg), "skewer": lambda: T2.ic_skewer(a, x, y, r * .85, c, dk(c, .4)), "house": lambda: M.ic_house(a, x, y, r * .85, c, bg),
         "cross": lambda: M.ic_cross(a, x, y, r * .75, c), "pill": lambda: T.ic_pill(a, x, y, r * .9, c, lt(c, .5)), "glasses": lambda: T.ic_glasses(a, x, y, r * .85, c),
         "dumbbell": lambda: T.ic_dumbbell(a, x, y, r, c), "key": lambda: T.ic_key(a, x, y, r * .9, c, bg), "phone": lambda: T.ic_phone(a, x, y, r * .85, c, bg),
         "shirt": lambda: T.ic_shirt(a, x, y, r * .85, c), "ring": lambda: T.ic_ring(a, x, y, r * .9, c, lt(c, .55)), "paw": lambda: T2.ic_paw(a, x, y, r * .9, c),
         "sushi": lambda: T.ic_sushi(a, x, y, r * .9), "flame": lambda: T.ic_flame(a, x, y, r * .9, c, lt(c, .5)), "camera": lambda: T2.ic_camera(a, x, y, r * .85, c, bg),
         "bed": lambda: T.ic_bed(a, x, y, r * .9, c), "star": lambda: T.ic_star(a, x, y, r, c), "gyoza": lambda: T2.ic_gyoza(a, x, y, r * .8, "#f6e6c4", "#c89a5a"),
         "curry": lambda: T2.ic_curry(a, x, y, r * .9), "eye": lambda: T2.ic_eye(a, x, y, r * .9, c, bg), "boba": lambda: T.ic_boba(a, x, y, r * .85, c, "#c08a5a", "#3a2416"),
         "washer": lambda: M.ic_washer(a, x, y, r * .85, c, bg, lt(c, .5)), "bolt": lambda: T.ic_bolt(a, x, y, r * .9, c), "film": lambda: T.ic_film(a, x, y, r * .85, c, bg),
         "lipstick": lambda: T2.ic_lipstick(a, x, y, r * .9, c, "#e8304a"), "sakura": lambda: M.sakura(a, x, y, r * .9, c), "globe": lambda: T.ic_globe(a, x, y, r * .85, c, bg),
         "bubble": lambda: T.ic_bubble(a, x, y, r * .85, c), "moon": lambda: T2.ic_moon(a, x, y, r * .8, c, bg), "onigiri": lambda: M.ic_onigiri(a, x, y, r * .85),
         "burger": lambda: T.ic_burger(a, x, y, r * .9), "tako": lambda: tako(a, x, y, r, c), "bag": lambda: T.ic_bag(a, x, y, r * .85, c, bg), "ticket": lambda: T2.ic_ticket(a, x, y, r * .85, c, bg)}
    I[n]()


def tako(a, x, y, r, c):
    """たこ焼き：舟皿 + 四颗球 + 酱汁 + 青海苔"""
    a.poly([(x - r * .95, y + r * .25), (x + r * .95, y + r * .25), (x + r * .75, y + r * .7), (x - r * .75, y + r * .7)], "#d8b07a")
    for u, v in ((-.45, .05), (.45, .05), (-.02, .1), (0, -.38)):
        a.ell(x + u * r, y + v * r, r * .38, r * .36, "#c8823a"); a.ell(x + u * r, y + v * r - r * .08, r * .3, r * .2, "#5a2a12"); a.ell(x + u * r - r * .1, y + v * r - r * .14, r * .06, r * .04, "#4a8a2a")
    a.curve([(x - r * .6, y - r * .1), (x - r * .2, y - r * .3), (x + r * .3, y - r * .05), (x + r * .65, y - r * .2)], r * .05, "#fff8e8")


# ================================================================ strip 楼层灯箱条 512×64（64 格）：名字 = 「楼层 业种 店名」（kit 按「3F 」开头找楼层牌）
SW, SH = 512, 64
STRIPS = [  # (楼层, 业种, 店名, 底色, 字色, 款式)
    ("B1", "バー", "BAR 月の舟", "#1a1830", "#f5c96a", 1), ("B1", "居酒屋", "地下酒場 とりこ", "#7a1a14", "#fff2d8", 0), ("B1", "ライブバー", "LIVE BAR ハミング", "#101018", "#ff5ab8", 1),
    ("1F", "ラーメン", "麺処 しおさい", "#f6f0e2", "#b81c1c", 2), ("1F", "コンビニ", "まちかどマート", "#2a8a4a", "#ffffff", 3), ("1F", "たい焼き", "たい焼き ぱりっと", "#f3b23a", "#5a2a0a", 0),
    ("1F", "スマホ", "モバイル館 ソラ", "#1e6ad0", "#ffffff", 0),
    ("2F", "マンガ喫茶", "コミックス ねこじゃらし", "#ffd83a", "#1a1a1a", 0), ("2F", "ヘアサロン", "HAIR LUCE", "#f7f4ef", "#a8806a", 2), ("2F", "歯科", "すずかけ歯科", "#ffffff", "#2a8ac8", 2),
    ("2F", "居酒屋", "炙り処 えんがわ", "#2a1c14", "#ffd48a", 1), ("2F", "古着", "USED CLOSET 22", "#3a5a3a", "#f2e6c8", 3), ("2F", "カフェ", "喫茶 ひだまり窓", "#f1e6d2", "#6a3e1c", 2),
    ("2F", "英会話", "ENGLISH PORT", "#e8402a", "#ffffff", 0), ("2F", "焼肉", "焼肉 ぎゅうまる", "#1a1a1a", "#ff4a2a", 1), ("2F", "ネイル", "nail salon Ciel", "#f7d6e2", "#b03a6a", 2),
    ("3F", "カラオケ", "カラオケ ミュージカ", "#5a1ab0", "#ffe14a", 0), ("3F", "整骨院", "みどり整骨院", "#ffffff", "#2a9a5a", 2), ("3F", "美容皮膚科", "はだいろクリニック", "#fbeef0", "#c0507a", 2),
    ("3F", "ダーツ", "DARTS BULLSEYE 3", "#0c0c14", "#3ae0ff", 1), ("3F", "中華", "四川料理 麻辣房", "#c8161d", "#ffe08a", 0), ("3F", "個別指導", "学習塾 のびのび", "#ff8a1a", "#ffffff", 3),
    ("3F", "メンズヘア", "BARBER KNOT", "#22252c", "#e8e2d4", 3), ("3F", "スタジオ", "貸しスタジオ ROOM 3", "#3a7ad8", "#ffffff", 0), ("3F", "占い", "占いの館 ほしよみ", "#2a1440", "#e8b8ff", 1),
    ("4F", "ゲーム", "ゲームスポット ドット8", "#101020", "#7cff6a", 1), ("4F", "眼科", "あおば眼科", "#ffffff", "#1a8ab0", 2), ("4F", "リラク", "もみ処 ほっとひと息", "#8a5a2a", "#fff2d8", 3),
    ("4F", "まつげ", "Lash Room MIMOSA", "#fff6d8", "#c8901a", 2), ("4F", "ジム", "FIT LAB 24", "#ff3a2a", "#ffffff", 0), ("4F", "居酒屋", "海鮮酒場 うおっと", "#0e3a6a", "#ffffff", 0),
    ("4F", "カラオケ", "カラオケ ルームス", "#ff2a8a", "#ffffff", 0), ("4F", "心療内科", "ここち心療内科", "#f2f7f4", "#3a8a6a", 2), ("4F", "ボクシング", "ボクシングジム 拳心", "#141414", "#ff3a3a", 3),
    ("5F", "漫画喫茶", "まんが喫茶 よみふけ", "#1a5ab8", "#ffe84a", 0), ("5F", "エステ", "エステ BLANCA", "#f7f2ea", "#8a6a4a", 2), ("5F", "会計", "すぎな会計事務所", "#ffffff", "#2a3a5a", 2),
    ("5F", "バー", "SHOT BAR 琥珀糖", "#120e0a", "#ffb04a", 1), ("5F", "ヨガ", "ホットヨガ ゆらり", "#ff7a4a", "#ffffff", 3), ("5F", "美容室", "hair atelier NOEL", "#2a2a2a", "#f0e0c0", 3),
    ("5F", "オフィス", "株式会社 ミナモ企画", "#e8eef4", "#2a4a7a", 2), ("5F", "トレカ", "カードの杜 リンク", "#2a3ab8", "#ffd84a", 0), ("5F", "鍼灸", "はり灸 ことほぎ", "#f6f1e4", "#7a3a1a", 2),
    ("6F", "皮膚科", "さざなみ皮膚科", "#ffffff", "#3a7ac8", 2), ("6F", "ダンス", "ダンススクール BEAT 6", "#0e0e18", "#ff4ad8", 1), ("6F", "語学", "中国語教室 天天", "#d8201a", "#ffffff", 3),
    ("6F", "焼鳥", "焼鳥 とりきち", "#f2e2c2", "#8a1a10", 2), ("6F", "パーティー", "パーティールーム うたげ", "#ff9a1a", "#2a1a0a", 0), ("6F", "司法書士", "まるやま司法事務所", "#ffffff", "#3a3a3a", 2),
    ("6F", "ボドゲ", "ボードゲームカフェ コマ", "#2a8a7a", "#ffffff", 3), ("6F", "ネイル", "NAIL SOLA", "#fff0f4", "#d0406a", 2),
    ("7F", "バー", "Bar Moonrise", "#0a0e20", "#8ab8ff", 1), ("7F", "脱毛", "脱毛サロン ツルリ", "#ffe6ee", "#c83a6a", 2), ("7F", "撮影", "撮影スタジオ LUMEN", "#1a1a1a", "#ffffff", 3),
    ("7F", "内科", "はやせ内科", "#ffffff", "#2a9a7a", 2), ("7F", "ラウンジ", "LOUNGE 七彩", "#14081e", "#d8a8ff", 1), ("7F", "書道", "書道教室 すみれ", "#f6f2ea", "#4a2a6a", 2),
    ("7F", "税理士", "ひかり税理士法人", "#1a4a8a", "#ffffff", 0),
    ("8F", "レストラン", "展望ダイニング 星屑", "#101a30", "#ffd88a", 1), ("8F", "バー", "BAR 8th FLOOR", "#1a1a1a", "#ffcc33", 1), ("8F", "ジム", "パーソナル KORE", "#ffffff", "#e8402a", 2),
    ("8F", "アロマ", "アロマサロン 香房", "#e8f0e2", "#4a6a3a", 2), ("8F", "管理", "みなと不動産管理", "#2a6a4a", "#ffffff", 3),
    ("9F", "ビアテラス", "屋上ビア 9F テラス", "#f7b31a", "#2a1a0a", 0)]

def draw_strip(a, fl, cat, nm, bg, fg, st):
    f = fnt(nm); W_, H_ = SW, SH
    if st == 0:      # 色底：左楼层块、中店名、右业种小牌
        a.rect(0, 0, W_, H_, [lt(bg, .12), bg]); a.rect(0, 0, 66, H_, dk(bg, .38)); a.t(33, 32, fl, 32, "BSB", "#ffffff", w=54)
        pill(a, W_ - 120, 15, 108, 34, dk(bg, .22), cat, fg, size=20)
        a.t(78, 33, nm, 36, f, fg, "lm", w=W_ - 78 - 132)
    elif st == 1:    # 黑底霓虹：楼层圆标 + 霓虹店名
        a.rect(0, 0, W_, H_, bg); a.ell(34, 32, 23, 23, fg); a.t(34, 32, fl, 22, "BSB", bg, w=36)
        a.t(W_ - 12, 32, cat, 18, "B", mx(fg, bg, .35), "rm", w=96)
        neon(a, 70 + (W_ - 70 - 108) / 2, 32, nm, 34, f, fg, w=W_ - 70 - 120)
    elif st == 2:    # 白底：左色条、色字楼层、深色店名、底线
        a.rect(0, 0, W_, H_, bg); a.rect(0, 0, 12, H_, fg); a.rect(12, H_ - 7, W_ - 12, 7, fg)
        a.t(44, 30, fl, 30, "BSB", fg, w=56); a.rect(76, 12, 2, 36, hx(fg, .5))
        a.t(W_ - 12, 30, cat, 18, "B", fg, "rm", w=100); a.t(90, 31, nm, 34, f, "#222428", "lm", w=W_ - 90 - 116)
    else:            # 两截：左色块（楼层 + 业种）、右白底色字
        a.rect(0, 0, W_, H_, "#fbfaf6"); a.rect(0, 0, 176, H_, bg); a.t(14, 32, fl, 30, "BSB", fg, "lm", w=52); a.t(116, 32, cat, 20, "B", fg, w=100)
        a.poly([(176, 0), (196, 0), (176, H_)], bg); a.t(206, 32, nm, 34, f, dk(bg, .1) if bg not in ("#1a1a1a", "#141414", "#22252c", "#2a2a2a") else "#1a1a1a", "lm", w=W_ - 220)
    lightbox(a, "#8a8d94" if st != 1 else "#3a3a44", 3)

for fl, cat, nm, bg, fg, st in STRIPS:
    reg("strip", "%s %s %s" % (fl, cat, nm), "tenant", bg, lambda a, q=(fl, cat, nm, bg, fg, st): draw_strip(a, *q), [nm])


# ================================================================ blade 竖招牌 256×1024（24 格）：单店 17 + 多租户 7
BW_, BH_ = 256, 1024
BLADES = [  # (格名, 顶上小字 / 图标, 竖排大字, 底下小字, 底色, 字色, 款式, 店名)
    ("カラオケ まいく 縦", ("note", "カラオケ"), "まいく", "KARAOKE 24h", "#e8167a", "#ffffff", 0, "まいく"),
    ("コミック空間 しおり 縦", ("book", "漫画・ネット"), "しおり", "COMIC & NET", "#ffd400", "#1a1a1a", 1, "コミック空間 しおり"),
    ("GAME ビット 縦", ("pad", "GAME"), "ビット", "PLAY ZONE 3F", "#101024", "#5affd8", 2, "GAME ビット"),
    ("らーめん 宵の星 縦", ("bowl", "らーめん"), "宵の星", "とんこつ醤油", "#c8161d", "#ffffff", 0, "宵の星"),
    ("やきとり 炭小屋 縦", ("skewer", "やきとり"), "炭小屋", "炭火焼 2F", "#f4ead2", "#8a1a10", 1, "炭小屋"),
    ("呑み処 いっぷく 縦", ("beer", "呑み処"), "いっぷく", "生ビール ¥390", "#1a120c", "#ffb84a", 2, "いっぷく"),
    ("HOTEL 月見坂 縦", ("bed", "HOTEL"), "月見坂", "1泊 ¥6,800〜", "#1a2a5a", "#ffe9b0", 0, "月見坂"),
    ("整体 ととのい舎 縦", ("cross", "整体・カイロ"), "ととのい舎", "肩こり腰痛", "#ffffff", "#1a8a5a", 1, "ととのい舎"),
    ("美容室 ヘアミント 縦", ("scissors", "美容室"), "ヘアミント", "HAIR MINT 4F", "#3ac0a8", "#ffffff", 0, "ヘアミント"),
    ("くすのき歯科 縦", ("tooth", "歯科"), "くすのき歯科", "土日も診療", "#ffffff", "#1a7ac8", 1, "くすのき歯科"),
    ("ブランド買取 かいとる 縦", ("ring", "ブランド買取"), "かいとる", "金・時計・バッグ", "#1a1a1a", "#ffd24a", 0, "かいとる"),
    ("鮨 うみかぜ 縦", ("sushi", "鮨"), "うみかぜ", "おまかせ 5F", "#f6f0e2", "#1a3a6a", 1, "うみかぜ"),
    ("ホルモン ひの丸 縦", ("flame", "ホルモン"), "ひの丸", "七輪焼肉", "#d82a14", "#ffffff", 0, "ひの丸"),
    ("占い 天眼 縦", ("star", "占い・手相"), "天眼", "TAROT 6F", "#1e0e36", "#e8b8ff", 2, "天眼"),
    ("英会話 SPEAK UP 縦", ("globe", "英会話"), "スピークアップ", "SPEAK UP!", "#ff6a14", "#ffffff", 0, "SPEAK UP"),
    ("NIGHT BAR ゆらめき 縦", ("moon", "NIGHT BAR"), "ゆらめき", "OPEN 19:00", "#0a0a18", "#ff7ad0", 2, "ゆらめき"),
    ("もみ処 ほぐれ屋 縦", ("paw", "もみ処"), "ほぐれ屋", "60分 ¥3,980", "#2a7a3a", "#ffffff", 0, "ほぐれ屋"),
]

def draw_blade(a, top, name, sub, bg, fg, st):
    icn, cap = top; n = len(name); size = 150 if n <= 3 else (132 if n <= 4 else 112)
    if st == 0:      # 色底灯箱：顶上白圆（图标 + 小字）、竖排白字描边、底下深色带
        a.rect(0, 0, BW_, BH_, [lt(bg, .1), dk(bg, .12)]); a.ell(128, 118, 96, 96, "#ffffff"); ico(a, icn, 128, 98, 52, bg, "#ffffff"); a.t(128, 172, cap, 24, fnt(cap), bg, w=150)
        a.t(128, 238 + (930 - 238) / 2, name, size, "B", fg, v=True, w=650, st=[(5, dk(bg, .45))]); a.rect(0, 930, BW_, 94, dk(bg, .42)); a.t(128, 977, sub, 28, fnt(sub), "#ffffff", w=226)
        lightbox(a, "#c9ccd2", 6)
    elif st == 1:    # 白底：顶上色块（图标 + 小字）、竖排色字、底下色字
        a.rect(0, 0, BW_, BH_, bg); a.rect(0, 0, BW_, 216, fg); ico(a, icn, 128, 88, 56, "#ffffff", fg); a.t(128, 180, cap, 28, fnt(cap), "#ffffff", w=220)
        a.t(128, 216 + (900 - 216) / 2, name, size, "B", fg, v=True, w=640); a.rect(14, 900, 228, 3, hx(fg, .6)); a.t(128, 958, sub, 30, fnt(sub), fg, w=224)
        lightbox(a, "#9a9da4", 6)
    else:            # 黑底霓虹：顶上霓虹圈 + 图标、竖排霓虹字、底下小字
        a.rect(0, 0, BW_, BH_, bg); a.ring(128, 112, 86, 5, fg); a.ring(128, 112, 92, 3, hx(fg, .3)); ico(a, icn, 128, 104, 46, fg, bg); a.t(128, 230, cap, 26, fnt(cap), lt(fg, .4), w=220)
        neon(a, 128, 270 + (920 - 270) / 2, name, size, "B", fg, v=True, w=620); a.t(128, 968, sub, 28, fnt(sub), lt(fg, .5), w=224)
        lightbox(a, "#3a3a46", 6)

for nm, top, name, sub, bg, fg, st, br in BLADES:
    reg("blade", nm, "shop_v", bg, lambda a, q=(top, name, sub, bg, fg, st): draw_blade(a, *q), [br])

DIRS = [  # 多租户竖招牌（雑居ビル）：(格名, 款式, 框色, [(楼层, 业种, 店名, 底, 字)…])
    ("雑居ビル 案内 B1-6F 緑", 0, "#6a6c72", [("6F", "整体", "ほねつぎ庵", "#2a8a5a", "#1a4a2a"), ("5F", "麻雀教室", "健康マージャン", "#ffffff", "#1a1a1a"), ("4F", "カラオケ", "こえだま", "#ff3a8a", "#8a0a3a"),
                                          ("3F", "ネイル", "Nail Hana", "#ffe8f0", "#c03a6a"), ("2F", "居酒屋", "酒処 ふくろう", "#1a2a4a", "#1a2a4a"), ("1F", "立ち食い", "そば処 一閃", "#fff4d8", "#7a2a0a"), ("B1", "バー", "BAR SEPIA", "#2a1a0a", "#2a1a0a")]),
    ("雑居ビル 案内 2F-8F 夜", 1, "#2a2a34", [("8F", "ラウンジ", "Club Iris", "#ff5ad0", ""), ("7F", "バー", "BAR Ondine", "#5ad8ff", ""), ("6F", "スナック", "スナック 茜", "#ff8a3a", ""),
                                            ("5F", "ダーツ", "DARTS 180", "#7aff5a", ""), ("4F", "カラオケ", "うたごえ", "#ffe14a", ""), ("3F", "居酒屋", "とり蔵", "#ff4a4a", ""), ("2F", "ガールズバー", "Sugar Drop", "#c88aff", "")]),
    ("医療モール 案内 1F-7F", 2, "#8a9098", [("7F", "心療内科", "そよ風メンタル", "#3a8a6a", "#2a3a4a"), ("6F", "皮膚科", "うるおい皮膚科", "#d0507a", "#2a3a4a"), ("5F", "耳鼻科", "きこえ耳鼻科", "#2a7ac8", "#2a3a4a"),
                                           ("4F", "眼科", "みはらし眼科", "#1a9ab0", "#2a3a4a"), ("3F", "小児科", "こぐま小児科", "#ff8a1a", "#2a3a4a"), ("2F", "歯科", "しろくま歯科", "#3a6ad8", "#2a3a4a"), ("1F", "薬局", "あいあい薬局", "#2a9a4a", "#2a3a4a")]),
    ("雑居ビル 案内 B1-7F 彩", 0, "#7a7c82", [("7F", "英会話", "Talk Talk", "#3a6ad8", "#1a2a6a"), ("6F", "美容室", "Lirio", "#ffffff", "#5a3a2a"), ("5F", "エステ", "ルミエ", "#f8d8e0", "#a03a5a"),
                                            ("4F", "整骨", "あさひ整骨", "#ffd84a", "#5a4a0a"), ("3F", "まんが", "よみ放題", "#ff6a2a", "#7a2a0a"), ("2F", "中華", "餃子房 福々", "#d81e1e", "#6a0a0a"), ("1F", "スマホ", "修理 ナオス", "#1a9a8a", "#0a4a4a"), ("B1", "ライブ", "Hall ZERO", "#1a1a1a", "#1a1a1a")]),
    ("雑居ビル 案内 2F-7F 白", 2, "#9a9ca2", [("7F", "司法書士", "やなぎ事務所", "#3a3a5a", "#2a2a2a"), ("6F", "学習塾", "ぐんぐん塾", "#ff7a1a", "#2a2a2a"), ("5F", "ヨガ", "YOGA Lotus", "#8a5ac8", "#2a2a2a"),
                                            ("4F", "整体", "背骨ラボ", "#2a8a5a", "#2a2a2a"), ("3F", "まつげ", "Lash Feel", "#d0407a", "#2a2a2a"), ("2F", "カフェ", "珈琲 ぽっと", "#8a5a2a", "#2a2a2a")]),
    ("飲食ビル 案内 B1-6F 夜", 1, "#2a2a30", [("6F", "焼肉", "牛楽", "#ff5a3a", ""), ("5F", "もつ鍋", "もつ鍋 鍋太郎", "#ffb43a", ""), ("4F", "串カツ", "串の字", "#ffe14a", ""),
                                            ("3F", "鉄板", "てっぱんや", "#5affb8", ""), ("2F", "海鮮", "浜焼き 潮", "#5ac8ff", ""), ("1F", "立ち飲み", "せんべろ", "#ff7ad8", ""), ("B1", "バル", "Bal Tapa", "#c8ff5a", "")]),
    ("雑居ビル 案内 2F-6F 黄", 0, "#8a8040", [("6F", "テナント", "募集中", "#ffffff", "#c81a1a"), ("5F", "ゲーム", "レトロゲーム館", "#2a2a8a", "#0a0a4a"), ("4F", "トレカ", "カード市場", "#ffd400", "#5a4a00"),
                                            ("3F", "フィギュア", "ホビーの森", "#2aa84a", "#0a4a1a"), ("2F", "古着", "古着 ぼろ市", "#c87a3a", "#4a2a0a")]),
]
for nm, st, fr, rows in DIRS:
    rows2 = [(fl, cat, n, bg, (fg or bg)) for fl, cat, n, bg, fg in rows]
    reg("blade", nm, "tenants", "#ffffff", lambda a, q=(rows2, st, fr): tenants(a, *q), [r[2] for r in rows if r[2] != "募集中"])


# ================================================================ wide 横招牌 1024×256（16 格）
WW, WH = 1024, 256
WIDES = [  # (店名, 副行, 底, 字, 款式, 图标, 查重用店名)
    ("カラオケ ラララ", "KARAOKE BOX LALALA ・ 1時間 ¥380〜", "#0a0a16", "#ff5ac8", 3, "note", "ラララ"),
    ("まんが喫茶 ゆめのたな", "コミック 5万冊 ・ ネット ・ シャワー完備", "#ffd400", "#1a1a1a", 0, "book", "ゆめのたな"),
    ("GAME FIELD ネオンキャット", "クレーン ・ 音ゲー ・ プリ機 ・ 24時まで", "#0c0c1c", "#5affe0", 3, "pad", "ネオンキャット"),
    ("麺屋 ほのか", "鶏白湯らーめん ・ つけ麺", "#f6f0e2", "#b81c1c", 1, "bowl", "ほのか"),
    ("焼鳥 けむり屋", "炭火串焼 ・ 生ビール ・ 地酒", "#1a120c", "#ffcf7a", 2, "skewer", "けむり屋"),
    ("やまぶき歯科クリニック", "一般歯科 ・ 小児歯科 ・ 矯正 ・ 予約優先", "#ffffff", "#e8a012", 1, "tooth", "やまぶき歯科"),
    ("Hair Salon NOA", "CUT ・ COLOR ・ PERM ・ HEAD SPA", "#2a2a2c", "#f2e4cc", 0, "scissors", "NOA"),
    ("Coffee Stand ASAGI", "SPECIALTY COFFEE ・ TAKE OUT", "#e8efe6", "#2a5a4a", 1, "cup", "ASAGI"),
    ("あおぞら薬局", "処方せん受付 ・ 化粧品 ・ 日用品", "#1a8ad0", "#ffffff", 0, "cross", "あおぞら薬局"),
    ("居酒屋 ちどり足", "飲み放題 2時間 ¥1,980 ・ 宴会 40名様まで", "#7a1610", "#fff0d0", 2, "beer", "ちどり足"),
    ("定食 こめつぶ食堂", "日替わり定食 ¥780 ・ ごはんおかわり自由", "#f7e8c8", "#5a2a0a", 1, "onigiri", "こめつぶ食堂"),
    ("メガネ工房 まるわ", "メガネ ・ サングラス ・ 補聴器", "#ffffff", "#1a3a8a", 1, "glasses", "まるわ"),
    ("すまいる舎 不動産", "賃貸 ・ 売買 ・ テナント ・ 駐車場", "#2aa05a", "#ffffff", 0, "house", "すまいる舎"),
    ("古着屋 SECOND ORBIT", "USED ・ VINTAGE ・ BUY & SELL", "#3a2a1a", "#ffd48a", 2, "shirt", "SECOND ORBIT"),
    ("たこ焼き くるりん", "6個 ¥500 ・ ねぎだこ ・ テイクアウト", "#ff8a1a", "#ffffff", 0, "tako", "くるりん"),
    ("FITNESS 24 マッスルポート", "24時間 ・ 月額 ¥6,980 ・ 見学OK", "#e8202a", "#ffffff", 0, "dumbbell", "マッスルポート"),
]

def draw_wide(a, nm, sub, bg, fg, st, icn):
    f = fnt(nm)
    if st == 0:      # 色底：左白圆图标、店名描边、副行
        a.rect(0, 0, WW, WH, [lt(bg, .12), dk(bg, .1)]); a.ell(130, 128, 96, 96, "#ffffff"); ico(a, icn, 130, 128, 62, bg, "#ffffff")
        a.t(256, 108, nm, 100, f, fg, "lm", w=WW - 290, st=[(4, dk(bg, .45))]); a.rect(256, 168, WW - 290, 3, hx(fg, .55)); a.t(256, 206, sub, 30, fnt(sub), fg, "lm", w=WW - 290)
        lightbox(a, "#c9ccd2", 6)
    elif st == 1:    # 白底：底下色带副行、色字店名、左图标
        a.rect(0, 0, WW, WH, bg); a.rect(0, 190, WW, 66, fg); ico(a, icn, 120, 96, 70, fg, bg)
        a.t(236, 98, nm, 104, f, fg, "lm", w=WW - 270); a.t(WW / 2, 223, sub, 30, fnt(sub), bg, w=WW - 60)
        lightbox(a, "#a8abb2", 6)
    elif st == 2:    # 暗木底：红印、白 / 金字
        a.rect(0, 0, WW, WH, [lt(bg, .08), bg]); M.seal(a, 126, 128, 176, nm[0] if not nm.isascii() else nm[:1], "#c8281f", "#fbeee0", "SB")
        a.t(250, 104, nm, 104, "SB" if (f == "B" and " " not in nm) else f, fg, "lm", w=WW - 284); a.rect(250, 164, WW - 284, 2, hx(fg, .5)); a.t(250, 204, sub, 30, fnt(sub), mx(fg, bg, .15), "lm", w=WW - 284)
        lightbox(a, "#5a4a3a", 6)
    else:            # 黑底霓虹：霓虹框、霓虹店名、霓虹图标
        a.rect(0, 0, WW, WH, bg); a.rr(14, 14, WW - 28, WH - 28, 22, None, 4, hx(fg, .8)); a.rr(20, 20, WW - 40, WH - 40, 18, None, 2, hx(fg, .3)); ico(a, icn, 128, 118, 60, fg, bg)
        neon(a, 230 + (WW - 260) / 2, 104, nm, 92, f, fg, w=WW - 290); a.t(230 + (WW - 260) / 2, 196, sub, 28, fnt(sub), lt(fg, .4), w=WW - 290)
        lightbox(a, "#34343e", 6)

for nm, sub, bg, fg, st, icn, br in WIDES:
    reg("wide", nm, "shop", bg, lambda a, q=(nm, sub, bg, fg, st, icn): draw_wide(a, *q), [br])


# ================================================================ sq 上两排 32 格：伸出方灯箱（袖看板，夜里亮）
QW = 256
PROJ = [  # (大字, 图标, 小字, 底, 字, 形状 circle / rsq / sq, 店名)
    ("歯科", "tooth", "おおぞら歯科", "#ffffff", "#1a8ad0", "circle", "おおぞら歯科"), ("眼科", "eye", "みずき眼科", "#1a9ab0", "#ffffff", "rsq", "みずき眼科"),
    ("内科", "cross", "たかの内科", "#ffffff", "#2a9a5a", "sq", "たかの内科"), ("薬", "pill", "ひまわり薬局", "#ffd400", "#1a5ab0", "circle", "ひまわり薬局"),
    ("美容室", "scissors", "Hair MOMO", "#f7d6e2", "#a03a6a", "rsq", "Hair MOMO"), ("カラオケ", "note", "うたひめ", "#ff2a8a", "#ffffff", "circle", "うたひめ"),
    ("らーめん", "bowl", "麺 ひぐらし", "#c8161d", "#ffffff", "sq", "ひぐらし"), ("BAR", "moon", "BAR 鴉", "#101018", "#ffcc55", "circle", "BAR 鴉"),
    ("CAFE", "cup", "CAFE Pippo", "#3a2416", "#f6e2c0", "rsq", "Pippo"), ("酒", None, "立呑 さかずき", "#1a1a1a", "#ffffff", "sq", "さかずき"),
    ("やきとり", "skewer", "鳥げん", "#f2e2c2", "#8a1a10", "circle", "鳥げん"), ("寿司", "sushi", "すし まる福", "#1a3a6a", "#ffffff", "rsq", "まる福"),
    ("GAME", "pad", "ゲーム ピクセル", "#101024", "#7cff6a", "sq", "ゲーム ピクセル"), ("漫画", "book", "まんが ひらり", "#ff7a1a", "#ffffff", "circle", "ひらり"),
    ("整体", None, "ほぐし ゆびさき", "#2a8a5a", "#ffffff", "rsq", "ゆびさき"), ("ネイル", "ring", "nail Coco", "#ffe8f0", "#c03a6a", "circle", "nail Coco"),
    ("鍵", "key", "鍵 あんしん堂", "#ffd84a", "#1a1a1a", "sq", "あんしん堂"), ("修理", "phone", "リペア ポチ", "#1a6ad0", "#ffffff", "rsq", "リペア ポチ"),
    ("買取", "ring", "金・プラチナ きらり", "#1a1a1a", "#ffd24a", "circle", "きらり"), ("不動産", "house", "まどか不動産", "#2aa05a", "#ffffff", "sq", "まどか不動産"),
    ("メガネ", "glasses", "メガネ ミル", "#ffffff", "#1a3a8a", "circle", "メガネ ミル"), ("古着", "shirt", "USED ポケット", "#3a5a3a", "#f2e6c8", "rsq", "USED ポケット"),
    ("GYM", "dumbbell", "GYM 筋", "#e8202a", "#ffffff", "sq", "GYM 筋"), ("居酒屋", "beer", "居酒屋 のれん", "#7a1610", "#fff0d0", "rsq", "居酒屋 のれん"),
    ("焼肉", "flame", "焼肉 ひばな", "#1a1a1a", "#ff5a2a", "circle", "ひばな"), ("餃子", "gyoza", "餃子 ちゃお", "#d81e1e", "#ffffff", "sq", "ちゃお"),
    ("TEA", "boba", "TEA ポルカ", "#f6efe0", "#6a3a1a", "circle", "ポルカ"), ("カレー", "curry", "カレー ナンデ", "#f2a81a", "#5a2a0a", "rsq", "ナンデ"),
    ("クリーニング", "washer", "しろたえ", "#ffffff", "#2a6ad8", "sq", "しろたえ"), ("証明写真", "camera", "フォト パチリ", "#ffd400", "#1a1a1a", "rsq", "パチリ"),
    ("ペット", "paw", "にくきゅう", "#ff9ab8", "#ffffff", "circle", "にくきゅう"), ("HOTEL", "bed", "HOTEL ひつじ雲", "#1a2a5a", "#ffe9b0", "sq", "ひつじ雲"),
]

def draw_proj(a, big, icn, sub, bg, fg, shp):
    a.rect(0, 0, QW, QW, bg if shp == "sq" else lt(bg, .0))
    if shp == "circle": a.ell(128, 128, 124, 124, dk(bg, .3) if bg != "#ffffff" else fg); a.ell(128, 128, 114, 114, bg)
    elif shp == "rsq": a.rr(4, 4, 248, 248, 40, dk(bg, .3) if bg != "#ffffff" else fg); a.rr(12, 12, 232, 232, 34, bg)
    else: a.frame(6, 6, 244, 244, 6, fg); a.frame(16, 16, 224, 224, 2, hx(fg, .5))
    wmax = 170 if shp == "circle" else 200
    if icn:
        ico(a, icn, 128, 84, 46, fg, bg); a.t(128, 160, big, 50 if len(big) <= 3 else 40, fnt(big), fg, w=wmax)
        a.t(128, 208, sub, 22, fnt(sub), mx(fg, bg, .2), w=wmax - 20)
    else:
        a.t(128, 112, big, 112, "B", fg, w=wmax); a.t(128, 200, sub, 24, fnt(sub), mx(fg, bg, .15), w=wmax - 10)
    if shp == "circle": return a.mask(lambda d: d.ellipse([4 * SS, 4 * SS, 252 * SS, 252 * SS], fill=255))
    if shp == "rsq": return a.mask(lambda d: d.rounded_rectangle([4 * SS, 4 * SS, 252 * SS, 252 * SS], 40 * SS, fill=255))
    edge(a)

for big, icn, sub, bg, fg, shp, br in PROJ:
    reg("sq", "%s %s 袖看板" % (big, br) if big not in br else "%s 袖看板" % br, "proj", bg, lambda a, q=(big, icn, sub, bg, fg, shp): draw_proj(a, *q), [br])


# ================================================================ sq 下两排 32 格：贴纸 / 海报 / 价目板 / 楼层导览（不亮）
def head(a, txt, col, fg="#ffffff", h=56, size=34):
    a.rect(0, 0, QW, h, col); a.t(128, h / 2, txt, size, fnt(txt), fg, w=232)

def p_tenant(a, fl, size, tel, col, en=False):
    a.rect(0, 0, QW, QW, "#ffffff"); head(a, "TENANT WANTED" if en else "テナント募集", col, size=30 if en else 36)
    a.t(128, 108, fl, 76, "BSB", col); a.t(128, 162, size, 28, "B", "#222222", w=220); a.rect(20, 184, 216, 2, hx(col, .5))
    a.t(128, 210, "店舗・事務所 ・ 即入居可", 20, "B", "#444444", w=220); a.t(128, 238, tel, 20, "BSB", col, w=220); a.frame(0, 0, QW, QW, 3, col)

def p_realty(a, kind, rent, note, col):
    a.rect(0, 0, QW, QW, "#fffdf6"); head(a, "物件情報 " + kind, col, size=28); plan(a, 18, 70, 104, 96, "#2a2a2a", "#ffffff")
    a.t(190, 92, kind, 40, "BSB", col, w=120); a.t(190, 140, "家賃", 22, "B", "#444444"); a.t(128, 196, rent, 44, "BSB", "#d81e1e", w=226); a.t(128, 236, note, 20, "B", "#333333", w=226)

def p_menu(a, title, rows, bg, fg, acc):
    a.rect(0, 0, QW, QW, bg); a.t(128, 34, title, 34, fnt(title), acc, w=226); a.rect(20, 62, 216, 2, hx(fg, .6))
    for i, (m, p) in enumerate(rows):
        y = 92 + i * 40; a.t(22, y, m, 26, fnt(m), fg, "lm", w=130); a.t(236, y, p, 28, "BSB", acc, "rm", w=96)
    edge(a, 1.05, .8)

def p_hours(a, name, col, closed="日・祝"):
    a.rect(0, 0, QW, QW, "#ffffff"); head(a, name, col, size=26, h=50); a.t(128, 72, "診療時間", 22, "B", "#333333")
    days = ["月", "火", "水", "木", "金", "土"]; x0 = 98
    for i, d in enumerate(days): a.t(x0 + i * 28, 104, d, 20, "B", "#333333")
    for r, (lab, ok) in enumerate((("9:00-13:00", "111111"), ("15:00-19:00", "110110"))):
        y = 140 + r * 38; a.t(8, y, lab, 17, "BSB", "#333333", "lm", w=70)
        for i, o in enumerate(ok):
            if o == "1": a.ring(x0 + i * 28, y, 9, 3, col)
            else: a.t(x0 + i * 28, y, "×", 22, "B", "#c81a1a")
    a.rect(14, 210, 228, 2, hx(col, .4)); a.t(128, 234, "休診日 " + closed, 20, "B", col, w=220); a.frame(0, 0, QW, QW, 3, col)

def p_event(a, title, sub, date, c1, c2, fg, motif):
    a.rect(0, 0, QW, QW, [c1, c2]); g = seed(title)
    if motif == "burst": burst(a, 128, 110, 130, hx(fg, .14), 20, .7)
    elif motif == "dots":
        for i in range(40): a.ell(g.uniform(0, 256), g.uniform(0, 256), g.uniform(4, 16), None, hx(fg, .16))
    elif motif == "stripe":
        for i in range(-4, 10): a.poly([(i * 40, 0), (i * 40 + 18, 0), (i * 40 + 18 - 256, 256), (i * 40 - 256, 256)], hx(fg, .1))
    else: a.ring(128, 104, 80, 14, hx(fg, .25)); a.ring(128, 104, 50, 8, hx(fg, .2))
    a.t(128, 96, title, 54, fnt(title), fg, w=226, st=[(3, dk(c2, .4))]); a.t(128, 156, sub, 24, fnt(sub), fg, w=220)
    a.rect(0, 196, QW, 60, hx("#000000", .35)); a.t(128, 226, date, 26, fnt(date), "#ffffff", w=226)

def p_floor(a, title, rows, col):
    a.rect(0, 0, QW, QW, "#f6f6f4"); head(a, title, col, size=24, h=44)
    h = (QW - 52) / len(rows)
    for i, (fl, nm) in enumerate(rows):
        y = 50 + i * h; a.rect(8, y + 2, 46, h - 4, col); a.t(31, y + h / 2, fl, 18, "BSB", "#ffffff"); a.t(64, y + h / 2, nm, 18, fnt(nm), "#222222", "lm", w=180)
        a.rect(60, y + h - 1, 188, 1, "#c8c8c8")

def p_recruit(a, shop, wage, col):
    a.rect(0, 0, QW, QW, "#ffffff"); burst(a, 128, 74, 70, col, 18, .82); a.t(128, 66, "アルバイト", 22, "B", "#ffffff", w=100); a.t(128, 94, "募集", 30, "B", "#ffffff")
    a.t(128, 160, "時給 " + wage, 32, "BSB", col, w=226); a.t(128, 200, shop, 22, "B", "#222222", w=220); a.t(128, 232, "未経験OK ・ 週2日〜", 18, "B", "#555555", w=220)
    a.frame(0, 0, QW, QW, 4, col)

def p_sticker(a, main, sub, bg, fg, shp="rsq"):
    a.rect(0, 0, QW, QW, bg)
    if shp == "circle": a.ring(128, 128, 112, 8, fg)
    else: a.rr(12, 12, 232, 232, 22, None, 6, fg)
    wm = 160 if shp == "circle" else 196; a.t(128, 110, main, 62 if len(main) <= 4 else 44, fnt(main), fg, w=wm); a.t(128, 184, sub, 24, fnt(sub), fg, w=wm - 20)
    if shp == "circle": return a.mask(lambda d: d.ellipse([4 * SS, 4 * SS, 252 * SS, 252 * SS], fill=255))

DECAL = [
    ("テナント募集 3F 25坪 貼り紙", lambda a: p_tenant(a, "3F", "25.4坪 ・ 駅徒歩3分", "TEL 03-0000-7713", "#d81e1e")),
    ("空室あり 2F 貼り紙", lambda a: p_tenant(a, "2F", "18.2坪 ・ 飲食可", "TEL 03-0000-2208", "#1a6ad0")),
    ("TENANT WANTED 4F 貼り紙", lambda a: p_tenant(a, "4F", "30坪 ・ 事務所向き", "03-0000-4410", "#2a9a5a", True)),
    ("物件 1K 貼り紙", lambda a: p_realty(a, "1K", "¥89,000", "駅徒歩5分 ・ 築8年", "#2aa05a")),
    ("物件 2LDK 貼り紙", lambda a: p_realty(a, "2LDK", "¥238,000", "南向き ・ ペット相談", "#1a6ad0")),
    ("物件 店舗 1F 貼り紙", lambda a: p_realty(a, "店舗", "¥420,000", "1階路面 ・ 18坪", "#e86a1a")),
    ("物件 ワンルーム 貼り紙", lambda a: p_realty(a, "1R", "¥72,000", "敷金・礼金 0円", "#c81a5a")),
    ("ランチメニュー 黒板 貼り紙", lambda a: p_menu(a, "本日のランチ", [("日替わり定食", "¥850"), ("唐揚げ定食", "¥900"), ("さば味噌", "¥880"), ("大盛り", "無料")], "#1e2a22", "#f2f2ea", "#ffd84a")),
    ("HAPPY HOUR 価格 貼り紙", lambda a: p_menu(a, "HAPPY HOUR", [("生ビール", "¥390"), ("ハイボール", "¥290"), ("レモンサワー", "¥290"), ("17-19時", "限定")], "#ffd400", "#1a1a1a", "#d81e1e")),
    ("カット料金表 貼り紙", lambda a: p_menu(a, "PRICE", [("カット", "¥3,300"), ("カラー", "¥5,500"), ("パーマ", "¥6,600"), ("学生", "¥2,500")], "#f7f2ea", "#3a2a1a", "#a8806a")),
    ("カラオケ料金 貼り紙", lambda a: p_menu(a, "ルーム料金", [("30分", "¥180"), ("フリータイム", "¥980"), ("学割", "20%OFF"), ("ドリンク", "飲み放題")], "#1a0a2a", "#ffffff", "#ff5ac8")),
    ("診療時間 内科 貼り紙", lambda a: p_hours(a, "たかの内科 1F", "#2a9a5a")),
    ("診療時間 歯科 貼り紙", lambda a: p_hours(a, "おおぞら歯科 2F", "#1a8ad0", "木・日")),
    ("受付時間 皮膚科 貼り紙", lambda a: p_hours(a, "うるおい皮膚科 6F", "#d0507a", "水・日")),
    ("LIVE ポスター 貼り紙", lambda a: p_event(a, "LIVE!", "ハミング 地下ステージ", "12.24 SAT 18:30", "#ff3a8a", "#5a1ab0", "#ffffff", "burst")),
    ("冬のセール ポスター 貼り紙", lambda a: p_event(a, "WINTER SALE", "全品 最大50%OFF", "12/20 → 1/5", "#1a6ad0", "#0a2a6a", "#ffffff", "dots")),
    ("古本市 ポスター 貼り紙", lambda a: p_event(a, "古本市", "100円均一 ・ 3F 催事場", "日曜 10:00-17:00", "#f2d8a8", "#c8904a", "#4a2a0a", "stripe")),
    ("ダンス発表会 ポスター 貼り紙", lambda a: p_event(a, "DANCE SHOW", "BEAT 6 発表会", "1.12 SUN 入場無料", "#2af0c0", "#1a6a8a", "#ffffff", "ring")),
    ("写真展 ポスター 貼り紙", lambda a: p_event(a, "写真展", "街の灯り 2027", "LUMEN 7F ・ 入場無料", "#2a2a2a", "#0a0a0a", "#ffd84a", "ring")),
    ("フロアガイド 雑居 貼り紙", lambda a: p_floor(a, "FLOOR GUIDE", [("6F", "ほねつぎ庵"), ("5F", "健康マージャン"), ("4F", "こえだま"), ("3F", "Nail Hana"), ("2F", "酒処 ふくろう"), ("1F", "そば処 一閃")], "#3a3a44")),
    ("フロアガイド 医療 貼り紙", lambda a: p_floor(a, "医療モール 案内", [("5F", "きこえ耳鼻科"), ("4F", "みはらし眼科"), ("3F", "こぐま小児科"), ("2F", "しろくま歯科"), ("1F", "あいあい薬局")], "#2a7ac8")),
    ("フロアガイド 飲食 貼り紙", lambda a: p_floor(a, "RESTAURANT", [("6F", "牛楽"), ("5F", "鍋太郎"), ("4F", "串の字"), ("3F", "てっぱんや"), ("2F", "浜焼き 潮"), ("1F", "せんべろ")], "#c8281f")),
    ("アルバイト募集 カフェ 貼り紙", lambda a: p_recruit(a, "Coffee Stand ASAGI", "¥1,300〜", "#2a8a6a")),
    ("アルバイト募集 居酒屋 貼り紙", lambda a: p_recruit(a, "居酒屋 ちどり足", "¥1,400〜", "#d81e1e")),
    ("スタッフ募集 カラオケ 貼り紙", lambda a: p_recruit(a, "カラオケ ラララ", "¥1,350〜", "#8a2ad0")),
    ("防犯カメラ作動中 貼り紙", lambda a: p_sticker(a, "防犯カメラ", "作動中 CCTV", "#ffd400", "#1a1a1a")),
    ("NO SMOKING 禁煙 貼り紙", lambda a: p_sticker(a, "禁煙", "NO SMOKING", "#ffffff", "#d81e1e", "circle")),
    ("年中無休 24H 貼り紙", lambda a: p_sticker(a, "24H", "年中無休", "#1a6ad0", "#ffffff")),
    ("入口 ENTRANCE 貼り紙", lambda a: p_sticker(a, "入口 →", "ENTRANCE", "#2a2a2a", "#ffffff")),
    ("QRメニュー 貼り紙", lambda a: p_sticker(a, "QR", "スマホで注文", "#ffffff", "#2a9a5a")),
    ("ポイント2倍 貼り紙", lambda a: p_sticker(a, "P×2", "ポイント2倍デー", "#ff4a2a", "#ffffff", "circle")),
    ("ご予約受付中 貼り紙", lambda a: p_sticker(a, "予約", "ご予約受付中", "#f7f0e2", "#8a5a2a")),
]
for nm, fn in DECAL: reg("sq", nm, "decal", "#ffffff", fn)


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
    cov = np.zeros((N, N), np.uint8)
    for c in CAT:
        n = len(cells(c))
        if len(REG[c]) != n: raise SystemExit("%s 要 %d 格，现有 %d" % (c, n, len(REG[c])))
        for x, y, w, h in cells(c): cov[y:y + h, x:x + w] += 1
    if cov.min() != 1 or cov.max() != 1: raise SystemExit("版式没有正好铺满 4096²（min %d max %d）" % (cov.min(), cov.max()))
    names = [n for c in CAT for n, *_ in REG[c]]; old = [n for c in T.CAT for n, *_ in T.REG[c]] + [n for c in T2.CAT for n, *_ in T2.REG[c]]
    dup = {n for n in names if names.count(n) > 1} | (set(names) & set(old))
    if dup: raise SystemExit("格名重名：%s" % dup)
    bd = {b for b in BRANDS if BRANDS.count(b) > 1}
    if bd: raise SystemExit("本页店名重名：%s" % bd)
    src = open(HERE + "/tex_sign.py", encoding="utf-8").read() + open(HERE + "/tex_sign2.py", encoding="utf-8").read()
    hit = [b for b in BRANDS if b in src]
    if hit: raise SystemExit("和第一 / 二页撞名：%s" % hit)
    return len(BRANDS)

def main():
    nb = check(); print("店名", nb, "个，不重样；格数", {c: len(REG[c]) for c in CAT}, flush=True)
    only = next((q[7:].split(",") for q in sys.argv if q.startswith("--only=")), None)
    if only and os.path.exists(OUT): big = np.asarray(Image.open(OUT).convert("RGBA")).copy()
    else: big = np.zeros((N, N, 4), np.uint8); only = None
    for c in CAT:
        if only and c not in only: continue
        for k, (x, y, w, h) in enumerate(cells(c)): big[y:y + h, x:x + w] = draw_cell(c, k)
        print("画完", c, len(REG[c]), flush=True)
    for p, im in ((OUT, big), (OUT_S, T.small(big))):
        tmp = p + ".tmp%d.png" % os.getpid(); Image.fromarray(im, "RGBA").save(tmp, optimize=True); os.replace(tmp, p)
    js = {"size": N, "page": 3, "layers": {"lit": 104, "unlit": 105}, "regions": CAT, "cells": {c: [r + [3] for r in cells(c)] for c in CAT},
          "names": {c: [r[0] for r in REG[c]] for c in CAT}, "kinds": {c: [r[1] for r in REG[c]] for c in CAT}, "night": NIGHT}
    open(JS, "w", encoding="utf-8", newline="\n").write(json.dumps(js, ensure_ascii=False, indent=1))
    for p in (OUT, OUT_S): T.write_import(p)
    print("ok", os.path.getsize(OUT) // 1024, "KB /", os.path.getsize(OUT_S) // 1024, "KB"); [print("换字体", k, *v) for k, v in M.SWAP.items()]
    if "--preview" in sys.argv: preview(big)

def preview(big):
    """整张缩图 + 每类放大（带标签）→ _shots/preview/hr_sign3_preview.jpg；分类放大另存 hr_sign3_z_<类>.jpg；远看 → hr_sign3_far.jpg"""
    def flat(im):
        a = im[..., 3:].astype(np.float32) / 255; chk = ((np.indices(im.shape[:2]).sum(0) // 16) % 2 * 40 + 180)[..., None].astype(np.float32)
        return (im[..., :3] * a + chk * (1 - a)).astype(np.uint8)
    def lab(img, txt):
        o = A(img.shape[1], 40, "#202020"); o.t(10, 20, txt, 24, "B", "#ffffff", "lm"); return np.vstack([o.done(), img])
    fb = flat(big); whole = lab(cv2.resize(fb, (2048, 2048), interpolation=cv2.INTER_AREA), "hr_sign3.png 全图（4096² → 2048）")
    os.makedirs(PREV, exist_ok=True); parts = [whole]
    for c, regs in CAT.items():
        for ri, (x0, y0, w, h, nc, nr) in enumerate(regs):
            crop = fb[y0:y0 + h * nr, x0:x0 + w * nc]; s = 2048 / crop.shape[1]; z = cv2.resize(crop, (2048, int(crop.shape[0] * s)), interpolation=cv2.INTER_AREA if s < 1 else cv2.INTER_CUBIC)
            z = lab(z, "%s 区 %d  %d 格  %d×%d" % (c, ri, nc * nr, w, h)); parts.append(z)
            cv2.imencode(".jpg", z[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 88])[1].tofile(PREV + "hr_sign3_z_%s%d.jpg" % (c, ri))
    cv2.imencode(".jpg", np.vstack(parts)[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 85])[1].tofile(PREV + "hr_sign3_preview.jpg")
    far = cv2.resize(cv2.resize(fb, (512, 512), interpolation=cv2.INTER_AREA), (1024, 1024), interpolation=cv2.INTER_LINEAR)
    cv2.imencode(".jpg", far[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 88])[1].tofile(PREV + "hr_sign3_far.jpg")


if __name__ == "__main__": main()
