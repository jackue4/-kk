"""SCN-11 · 街景编排表（bake_life.py 用）：每个街区摆什么、多密、留多宽、哪儿不许摆；三个分区里行人走哪儿、在哪儿停。
   这里只放数据和小函数；量尺寸、占地、落位在 bake_life.py。改完表重跑 bake_life.py，接着按 PIPELINE 2f 往后跑。
   自检（读烘好的 life.bin）：python _tasks/city_life/compose.py --check [另一份 life.bin]
   平面图：                python _tasks/city_life/compose.py --map x0 z0 x1 z1 每米像素 出图路径"""
import gzip, json, os, struct, sys
import numpy as np
H_ = os.path.dirname(os.path.abspath(__file__)); DATA = H_ + "/../../content/map_shibuya/data/"; pi = np.pi

# ---------------------------------------------------------------- 留多宽 / 哪儿空着
WALK = {"avenue": 3.0, "lane": 2.5}      # 净宽（米）：13 米半宽的大路 3.0，其余 2.5
SIDE = (2.5, 3.5)                        # 墙到路沿不到 2.5 米：路沿什么都不摆；不到 3.5 米：只有护栏
MOUTH = 6.0                              # 斑马线口四周空着
CAMP = 9.0; GATE = 12.0; SITE_R = 1.7    # 怪点 / 传送阵和出生点 / 搜索点
CORE = 244.0; SCRAMBLE = (-5.0, -2.0, 42.0)
FORECOURT = ((22.0, 26.0), (6.0, 8.0), 9.5)      # 站前广场到全向路口这条路（boulevard/bake.py 也给它让着）：两头、半宽
CLOSED = [(132, -338, 222, -268)]        # 工地：整圈围挡（含南边的大门）里头不走人、不站人、不摆东西，人走外面的人行道
MARKET = (79, -70, 121, 1)               # 星灯街（city_walk）自己有摊位和门架


def keepout():
    """不许放东西的圆 [x, z, r]：怪点、首领场地、传送阵、出生点、搜索点。points.json 是点位导出的，和 life.bin 没有先后关系"""
    try: P = json.load(open(DATA + "points.json", encoding="utf-8"))
    except OSError: print("!! 没有 points.json，怪点 / 传送阵不避让"); return np.zeros((0, 3)), []
    o = [[c["pos"][0], c["pos"][2], CAMP] for c in P["camps"] if not c["roof"]] + [[g["pos"][0], g["pos"][2], GATE] for g in P["gates"]] + [[s[0], s[2], GATE] for s in P["spawns"]]; o += [[s["pos"][0], s["pos"][2], SITE_R] for s in P["sites"]]
    return np.array(o, float), [l["arena"] for l in P["lairs"]]


def piers(rows, ch):
    """高架的桥墩 [x, z, 沿桥方向 ux, uz, 半宽]：同 city_world_scene.gd _build_elevated 的摆法"""
    o = []
    for ax, az, bx, bz, w, top, kind in (r[:7] for r in rows):
        a, b, hw = np.array([ax, az], float), np.array([bx, bz], float), w * .5; ln = np.hypot(*(b - a))
        if ln < .5: continue
        d = (b - a) / ln
        for t in np.arange(6.0, ln, 22.0):
            p = a + d * t
            if np.abs(p).max() < 1000 and top - (1.6 if kind != 3 else .8) - float(ch(*p)) > 2: o += [(*(p + np.array([-d[1], d[0]]) * s * (hw - 1.4)), *d, .8) for s in ((-1., 1.) if hw > 5 else (0.,))]
    return o


# ---------------------------------------------------------------- 四个街区（轴线两侧 30 米里渐变），路分大街 / 小街
smooth = lambda t: np.clip(t, 0, 1) ** 2 * (3 - 2 * np.clip(t, 0, 1))
def zone(x, z): a, b = float(smooth(x / 60 + .5)), float(smooth(z / 60 + .5)); return {"NW": (1 - a) * (1 - b), "NE": a * (1 - b), "SW": (1 - a) * b, "SE": a * b}
def mix(table, x, z):
    """按位置把四张表掺成一张 {名字: 份量}"""
    o = {}
    for k, w in zone(x, z).items():
        for n, v in table[k].items(): o[n] = o.get(n, 0.0) + v * w
    return o


# 路沿带：抽到哪种就连着摆一段（段长 = 几个 2.4 米）
RACK = 30.0      # 单车架 / 摩托两处之间至少隔这么远
RUN = {"rail": (4, 10), "fbox": (3, 6), "gap": (3, 6), "works": (3, 6)}      # 别的都是两格一件
KERB = {"NW": dict(rail=.36, fbox=.26, bikes=.05, moto=.015, bins=.05, sign=.06, ubox=.03, gap=.15, works=.005, post=.02),      # 花园大道：花箱多
        "NE": dict(rail=.38, fbox=.09, bikes=.11, moto=.03, bins=.05, sign=.09, ubox=.03, gap=.18, works=.01, post=.02),        # 年轻人的街：单车多
        "SW": dict(rail=.38, fbox=.05, bikes=.04, moto=.075, bins=.05, sign=.09, ubox=.06, gap=.20, works=.035, post=.02),      # 夜坡：摩托、配电箱、施工
        "SE": dict(rail=.42, fbox=.12, bikes=.08, moto=.015, bins=.05, sign=.07, ubox=.04, gap=.18, works=.005, post=.03),      # 工坊和住家：单车、邮筒
        "CORE": dict(rail=.50, fbox=.14, bikes=.06, moto=.02, bins=.05, sign=.09, ubox=.03, gap=.10, post=.02),
        "RING": dict(rail=.52, fbox=.20, bikes=.02, bins=.03, sign=.06, ubox=.02, gap=.14, post=.01)}      # 环路：安静，只有护栏和花
KERB_RANK = {"avenue": dict(rail=1.35, fbox=1.2, bikes=.8, moto=.5, gap=.8), "lane": dict(rail=.52, fbox=.8, bikes=1.15, moto=1.3, gap=2.3)}      # 大街护栏连着，小街断断续续


def share(q): n = sum(q.values()); return list(q), np.array(list(q.values())) / n
def kerb(x, z, road):
    """这一点路沿该用的表：(名字, 份量)；road = 大街 / 小街（环路以内不分）"""
    r = float(np.hypot(x, z))
    if r < 325: return share(KERB["CORE" if r < 235 else "RING"])
    q = mix(KERB, x, z)
    for k, v in KERB_RANK[road].items():
        if k in q: q[k] *= v
    return share(q)


# 墙上和背街
BLADE = {"NW": (13, 20), "NE": (8, 13), "SW": (7, 10), "SE": (13, 20)}      # 竖招牌每隔几米一块
AWN = {"NW": .46, "NE": .42, "SW": .30, "SE": .50}                          # 几成的临街墙有雨篷
STRING = 3                                                                  # 每 5 个街区有几个挂跨街的彩旗 / 灯笼（灯笼一串 1500 个三角形，别全挂）
SKY = {"NW": "", "NE": "bunt", "SW": "lstr", "SE": ""}                      # 跨街：年轻人的街彩旗、夜坡灯笼；花园大道只有神宫边上挂灯笼
LANTERN = (-720, -720, 300)                                                 # 离神宫中心这么近的，西北区也挂灯笼
ALLEY = {"NW": dict(acf=.20, pot=.22, bike=.05, crate=.04, moto=.01), "NE": dict(acf=.20, pot=.10, bike=.16, crate=.06, moto=.03), "SW": dict(acf=.24, pot=.09, bike=.05, crate=.14, moto=.06), "SE": dict(acf=.17, pot=.25, bike=.13, crate=.05, moto=.01)}      # 背街墙脚
def pick(table, x, z, r): w = zone(x, z); return table[list(w)[int(r.choice(4, p=np.array(list(w.values())) / sum(w.values())))]]      # 渐变带里按份量抽一张


# ---------------------------------------------------------------- 店门口
# 店种 = 店面贴图 hb_parlor 的 12 层（shader hb_trade() / harbor/retail.py trade() 同一个算式）：便利店 咖啡 拉面 面包 花店 游戏厅 书店 旧衣 唱片 玩具 药妆 蔬果
DOOR = .11                               # 12 张图的门都在一间正中，占 22%（从中线往两边各 .11 间）；外城的楼四面都画店面，背街也有门
HERO_DOOR = .78                          # 中心区精品楼一间只画了图的左半张，门是靠右边柱子的半扇：玻璃上 u 从 .78 到 1
SHELF = ["counter", "counter", "counter", "loaves", "florist", "gacha", "books", "rack", "vinyl", "gacha", "counter", "fruit"]      # retail.py 给这种店换上的货架
RAW = {"counter": "gacha", "books": "gacha", "vinyl": "gacha", "gacha": "gacha", "loaves": "fruit", "fruit": "fruit", "florist": "florist", "rack": "rack"}      # life.bin 里先占位的种类
FRONT = {"NW": dict(pot=.27, cafe=.13, goods=.32, ab=.10, nb=.03, vending=.02, crate=.02),      # 花园大道：盆栽、咖啡座、花
         "NE": dict(ab=.18, nb=.15, goods=.60, vending=.07, pot=.03, cafe=.02),                 # 年轻人的街：立牌、竖旗、扭蛋、书和唱片
         "SW": dict(nb=.19, ab=.14, vending=.11, crate=.09, pot=.05, cafe=.04, goods=.17),      # 夜坡：竖旗、贩卖机、货箱
         "SE": dict(pot=.18, goods=.52, ab=.08, cafe=.06, crate=.04, bike=.03, nb=.02)}         # 工坊和住家：蔬果、衣架、盆栽
GOODS = {"NW": {1, 3, 4, 7, 11}, "NE": {0, 5, 6, 7, 8, 9, 10}, "SW": {0, 2, 8, 9, 10}, "SE": {0, 3, 4, 6, 7, 11}}      # 哪些店种把货架摆出来
FIT = [dict(vending=3, crate=1, pot=.3, cafe=0), dict(cafe=4, ab=1.5, pot=1.5, vending=0, crate=.3), dict(nb=2, ab=1.5, crate=1.5, cafe=.3, pot=.4), dict(cafe=1.5, ab=1.5, vending=0), dict(pot=4, goods=3, cafe=0, vending=0),
       dict(goods=3, nb=2, vending=2, pot=0, cafe=0, crate=0), dict(goods=2, ab=2, pot=.5, cafe=.3, vending=.5), dict(goods=2, ab=2, cafe=0, vending=0, crate=0), dict(goods=2.5, ab=1.5, nb=1.5, vending=.6, crate=.6, pot=.4, cafe=0),
       dict(goods=3, ab=1.5, pot=.6, cafe=0), dict(goods=2, nb=2, vending=2, pot=.2, cafe=0), dict(goods=3, crate=3, pot=.5, cafe=0, vending=0)]      # 这种店配什么
OPEN = {"avenue": .46, "lane": .82, None: .60}      # 多大比例的店在门口摆东西：大街清爽、小街热闹（约 7 : 13）
COUNT = {"avenue": (.60, .34, .06), "lane": (.40, .42, .18), None: (.5, .38, .12)}      # 一簇 2 / 3 / 4 件


def trade(owner, side, cell): return (owner * 29 + side * 17 + cell * 7 + side * owner * 3) % 120 % 12


def front(x, z, kind):
    """这家店门口各种东西的份量"""
    q = mix(FRONT, x, z); w = zone(x, z); q["goods"] = sum(w[k] * FRONT[k].get("goods", 0) * (kind in GOODS[k]) for k in w)
    for k, v in FIT[kind].items():
        if k in q: q[k] *= v
    return {k: v for k, v in q.items() if v > 1e-4}


# 中心区精品楼：店种 = hr_shop 的 8 层（咖啡 服装 便利店 药妆 居酒屋 手机 书店 面包）→ 立牌 a*、竖旗 v* 用哪张、门口配什么
HERO_AB = [(4, 1), (2, 1), (1, 3), (2, 1), (0, 1), (6, 1), (7, 1), (4, 1)]; HERO_NB = [1, 3, 7, 5, 0, 2, 6, 7]
HERO_SET = [dict(ab=3, pot=4, nb=1), dict(ab=3, pot=3, rack=1.5), dict(vending=4, ab=2, nb=2), dict(ab=3, nb=3, vending=2, gacha=1), dict(ab=3, nb=4, crate=1), dict(ab=3, gacha=3, nb=2), dict(ab=4, pot=2, gacha=1), dict(ab=3, pot=3, nb=2)]
HERO_STEP = 9.5      # 每隔多少米一簇，摆在橱窗前（u .02～.76），不挡靠柱子的门
HERO_COUNT = (.42, .44, .14)      # 一簇 2 / 3 / 4 件


def hero(ch):
    """精品楼（hero_d.bin）：(店面 [[x, z, 朝外 nx, nz, 半宽, 店种 0~7, u 起, u 止]…], 离地 1.9 米以下的三角形 n×3×2)。店面一间一张玻璃，层 16~23；u 往看的人右手边走"""
    try: b = open(DATA + "hero_d.bin", "rb").read()
    except OSError: print("!! 没有 hero_d.bin，中心区店门口不摆"); return [], np.zeros((0, 3, 2))
    n = struct.unpack("<I", b[4:8])[0]; ix = {q[0]: q for q in json.loads(b[8:8 + n])["blocks"]}; rd = lambda k, t: np.frombuffer(gzip.decompress(b[8 + n + ix[k][1]:8 + n + ix[k][1] + ix[k][2]]), t); bay = {}; low = []
    for nm in sorted({k.rsplit(".", 1)[0] for k in ix}):
        p = rd(nm + ".pos", "<f4").reshape(-1, 3).astype(float); w = rd(nm + ".uv2", "<f4").reshape(-1, 2); uv = rd(nm + ".uv", "<f4").reshape(-1, 2); nr = rd(nm + ".nrm", "<f4").reshape(-1, 3); i = rd(nm + ".idx", "<i4").reshape(-1, 3); h = (p[:, 1] - ch(p[:, 0], p[:, 2]))[i]; q = p[i][:, :, [0, 2]]; low.append(q[(h.min(1) < 1.9) & (h.max(1) > .25)]); lay = np.round(w[i[:, 0], 1]).astype(int)
        for k in np.flatnonzero((lay >= 16) & (lay <= 23) & (h.min(1) < 1.5) & (h.min(1) > -1) & (h.max(1) > 1.9)):
            a, c = q[k].min(0), q[k].max(0); v = nr[i[k, 0], [0, 2]]; m = np.hypot(*v)
            if m > .9 and np.hypot(*(c - a)) > 1.6: bay[(int(a[0] * 5 + c[0] * 5), int(a[1] * 5 + c[1] * 5))] = [*(a + c) / 2, *(v / m), float(np.hypot(*(c - a))) / 2, int(lay[k]) - 16, float(uv[i[k], 0].min() % 1), float(uv[i[k], 0].min() % 1 + np.ptp(uv[i[k], 0]))]
    return [bay[k] for k in sorted(bay)], np.concatenate(low)


# ---------------------------------------------------------------- 三个分区（神宫参道 / 竹下通 / 道玄坂）：进图时在内存里重铺过地（ce_patch.gd），这里照它的常数
SITE = {"shrine": (-832, -832, -608, -608), "take": (608, -704, 832, -496), "dogen": (-832, 496, -608, 704)}      # ce_zones.gd site()
RECT = {"shrine": (-840, -840, -600, -600), "take": (600, -720, 840, -480), "dogen": (-840, 480, -600, 720)}
ENTRY = [(-720, -600), (720, -480), (-600, 600)]
# 分区外圈的墙（ce_patch.gd 的玉垣、石台后墙、挡土墙、石阶两旁的种植槽）[x0, z0, x1, z1]，整格：墙到路沿 3 米是人行道
WALL = [(-829, -612, -760, -611), (-680, -612, -611, -611), (-829, -828, -828, -770), (-829, -744, -828, -664), (-829, -640, -828, -612), (-612, -828, -611, -770), (-612, -744, -611, -664), (-612, -640, -611, -612), (-802, -829, -638, -828),
        (-829, 496, -828, 704), *[r for z in (496, 703) for r in ((-829, z, -670, z + 1), (-666, z, -624, z + 1))], *[(x, z, x + 2, z + 9) for x in (-672, -666) for z in (497, 694)]]
WALL_ID = 60001                          # 上面这些墙在楼号栅格里的号（没有店面，不算楼）
STEP = [(-671, 492, -665, 507), (-671, 693, -665, 708)]      # 道玄坂南北两条石阶和阶前的人行道：什么都不摆、没人站着、路边不停车


def live(props, pock):
    """进图时 ce_patch.gd _filter_props() 会拿掉分区和异象口袋里的旧摆点和石阶口的两棵行道树：这里照做"""
    gone = lambda x, z: any(a <= x < c and b <= z < d for a, b, c, d in [*SITE.values(), *CLOSED]) or any(np.hypot(x - a, z - b) <= 56 for a, b in pock)
    mouth = lambda k, x, z: k == "trees" and abs(x + 668) < 3 and abs(abs(z - 600) - 104.8) < 1
    return {k: [r for r in v if not gone(r[0], r[2]) and not mouth(k, r[0], r[2])] if k in ("lamps", "trees", "poles", "signals", "hedges", "stripes", "dashes") else v for k, v in props.items()}


def grade(terr):
    """返回重铺后的地形（同 ce_patch.gd _grade；只补走人和摆东西用得到的部分，神宫的池子、拱桥不管）"""
    T = np.array(terr, float)
    def h(x, z): fx, fz = np.asarray(x, float) + 1023.5, np.asarray(z, float) + 1023.5; i, j = np.floor(fx).astype(int), np.floor(fz).astype(int); a, b = fx - i, fz - j; return (T[j, i] * (1 - a) + T[j, i + 1] * a) * (1 - b) + (T[j + 1, i] * (1 - a) + T[j + 1, i + 1] * a) * b
    L = lambda a, b, t: a + (b - a) * t; out = {}
    for k, (x0, z0, x1, z1) in SITE.items():
        X, Z = np.meshgrid(np.arange(x0, x1) + .5, np.arange(z0, z1) + .5); u, v = (X - x0) / (x1 - x0), (Z - z0) / (z1 - z0); i, j = (X - x0).astype(int), (Z - z0).astype(int); tx, tz = np.arange(x0, x1 + 1), np.arange(z0, z1 + 1)
        if k == "shrine":
            t = np.arange(33) / 32; base = np.mean([h(L(x0, x1, t), 0 * t + z0), h(L(x0, x1, t), 0 * t + z1), h(0 * t + x0, L(z0, z1, t)), h(0 * t + x1, L(z0, z1, t))]); e = np.minimum(np.minimum(X - x0, x1 - X), np.minimum(Z - z0, z1 - Z)); old = T[z0 + 1024:z1 + 1024, x0 + 1024:x1 + 1024]; dx, dz = abs(X + 720), abs(Z + 722)
            pad = np.where((Z > -700) & (dx < 24), np.clip((-608.5 - Z) / 5, 0, 1) * (1 - smooth((dx - 14) / 10)), np.where((X < -812) & (dz < 44), np.clip((X + 828.5) / 3.5, 0, 1) * (1 - smooth((dz - 30) / 14)), 0))      # shrine_pad()
            y = L(old, base, np.maximum(smooth((e - 4) / 14), pad)); y = np.where((Z > -768) & (Z < -760) & (dx < 23), base + 2.4 * np.minimum((-760 - Z) / 7.5, 1), np.where((X > -801) & (X < -639) & (Z > -828) & (Z < -767), base + 2.4 + np.maximum(old - base - 2.4, 0) * (1 - smooth((e - 4) / 10)), y))
            y = np.where((e < 4) & (pad <= 0), old, y)      # 外圈 3 米人行道和墙那一格留在街面高度
        else:
            n, s, w, o = h(tx, 0 * tx + z0 + .5), h(tx, 0 * tx + z1 - .5), h(0 * tz + x0 + .5, tz), h(0 * tz + x1 - .5, tz); y = L(n[i], s[i], v) + L(w[j], o[j], u) - L(L(n[0], n[-1], u), L(s[0], s[-1], u), v)
            if k == "dogen":
                y = np.round((y + np.where((X < -828) | (Z < 497) | (Z > 703), 0, 11.0 * smooth((-614.0 - X) / 130))) * 100) / 100
                for a, s_ in ((0, 1), (207, -1)):      # 南北石阶 _stair()：9 米从街面升到横街，再用 4 米接平
                    lo, up = y[a, 163:165].mean(), y[a + s_ * 10, 163:165].mean()
                    for q in range(13): r = a + s_ * (q + 1); c = slice(161, 167) if q < 9 else slice(160, 168); y[r, c] = lo + (up - lo) * (q + .5) / 8.5 if q < 9 else L(up, y[r, c], (q - 8.5) / 4)
        out[k] = np.round(y * 100) / 100
    for k, (x0, z0, x1, z1) in SITE.items(): T[z0 + 1024:z1 + 1024, x0 + 1024:x1 + 1024] = out[k]
    return T


# 能走的矩形 [x0, z0, x1, z1]（已经让开墙脚的盆栽、路灯、贩卖机）；挖掉的 [x, z, 半宽, 半深] / [x, z, 半径]
PATH = {"shrine": [(-738.2, -695, -701.8, -608), (-831.9, -831.9, -829.1, -608.1), (-610.9, -831.9, -608.1, -608.1), (-831.9, -831.9, -608.1, -829.1), (-831.9, -610.9, -608.1, -608.1)],      # 参道和两边摊位跟前、墙外一圈 3 米人行道；广场、草坪、石台照旧空着
        "take": [(713.2, -583, 726.8, -496), (652.5, -631, 787.5, -581.2), (645.6, -690, 651.4, -496), (788.6, -690, 794.4, -496), (651, -614, 653, -598), (787, -614, 789, -598),
                 (695.6, -692, 706.2, -631), (733.8, -692, 744.4, -631), (609.5, -704, 830.5, -692.6), (609, -497.1, 831, -496)],
        "dogen": [(-744, 592.9, -608, 607.1), (-826.5, 571, -743, 629), (-706.6, 550, -673, 593), (-671.2, 506.6, -664.8, 693.4), (-669.6, 495.6, -666.4, 507), (-669.6, 693, -666.4, 704.4), (-831.9, 495.6, -829.1, 704.4), (-743.2, 498, -736.8, 702), (-744, 541, -608, 547), (-744, 653, -608, 659), (-611.2, 496, -608, 704)]}
HOLE = {"shrine": [(-730, -616, 1.6, 1.6), (-710, -616, 1.6, 1.6)],
        "take": [(678, -606, 5.4, 4.8), (762, -606, 5.4, 4.8), (720, -644, 7.4, 7.4), *[(720 + a, -606 + b, 1.3) for a, b in ((14 * np.cos(t), 14 * np.sin(t)) for t in (np.arange(8) + .5) * pi / 4)],
                 *[(x, z, 2.1) for x, z in ((700, -624), (740, -624), (660, -590), (780, -590), (628, -699), (672, -699), (768, -699), (812, -699))], *[(720 + s * 34, z, .9) for s in (-1, 1) for z in (-626, -586)],
                 *[(720 + a, z, 2.9, .9) for a, z in ((-60, -628), (-48, -628), (48, -628), (60, -628), (-60, -584), (-28, -584), (28, -584), (60, -584))]],
        "dogen": [(-806, 600, 12.6), (-764, 620, 2.4, 2.2), (-764, 580, 2.4, 2.2), (-676.5, 560, 2.2, 2.4), (-675.5, 591.5, .4, .4), (-684, 591.5, 1.9, .4), (-704, 591.5, 1.9, .4), (-784, 614, .8, 1.4), (-784, 586, .8, 1.4), *[(x, z, 2.1) for x, z in ((-752, 574), (-752, 626), (-780, 574), (-780, 626))], *[(x, z, .5) for x, z in ((-748, 610), (-748, 590), (-790, 626), (-790, 574))]]}
# 头顶不到 2 米的地方（站厅楼梯底下、运河桥头、湾岸桥墩边、坡道底下…）[x0, z0, x1, z1]：人不从这儿走。照离线碰撞模型量的，桥和楼梯改了要重量
LOW = [(-1234, -1421, -1233, -1420), (106, -157, 114, -156), (71, -53, 76, -46), (57, -21, 62, -17), (79, 23, 83, 27), (-5, 67, -1, 70), (305, 168, 314, 169),
       (34, 193, 39, 196), (103, 263, 105, 264), (68, 268, 73, 270), (73, 268, 79, 271), (77, 271, 79, 275), (68, 281, 73, 283), (77, 275, 79, 279), (73, 279, 79, 283),
       (-97, 270, -96, 272), (-51, 270, -49, 272), (21, 275, 22, 277), (-82, 280, -81, 281), (-30, 289, -29, 290), (-195, 298, -193, 300), (-193, 298, -192, 300),
       (-192, 297, -190, 299), (-190, 296, -188, 299), (-188, 296, -187, 298), (-187, 295, -185, 297), (-185, 294, -183, 296), (-183, 293, -180, 295), (-180, 292, -178, 294),
       (-178, 291, -175, 293), (-26, 293, -25, 294), (60, 292, 61, 294), (62, 293, 63, 294), (-20, 297, -19, 298), (196, 297, 198, 298), (205, 297, 207, 298),
       (-61, 306, -59, 308), (-27, 306, -26, 307), (-23, 307, -22, 308), (53, 306, 54, 307), (-29, 309, -27, 311), (52, 308, 53, 309), (-29, 322, -28, 323),
       (-28, 327, -27, 328), (33, 338, 34, 339), (29, 344, 32, 346), (-95, 347, -94, 348), (-51, 347, -48, 348), (-20, 349, -18, 351), (-100, 351, -97, 353),
       (-48, 350, -47, 351), (48, 352, 49, 353), (103, 352, 106, 354), (-81, 358, -80, 360), (56, 358, 57, 359), (-11, 372, -9, 375), (-37, 396, -36, 398),
       (-107, 401, -105, 404), (-13, 401, -12, 402), (1062, 407, 1063, 413), (-107, 415, -105, 419), (20, 526, 26, 528), (26, 526, 33, 527), (37, 527, 38, 528),
       (75, 572, 76, 573), (98, 575, 99, 576), (947, 1114, 948, 1125), (947, 1125, 960, 1136), (971, 1114, 973, 1118), (968, 1118, 973, 1122), (960, 1122, 971, 1131),
       (11, 1173, 14, 1176), (31, 1174, 33, 1176), (65, 1180, 76, 1192), (9, 1183, 12, 1186), (31, 1187, 33, 1188), (21, 1190, 43, 1196), (18, 1198, 19, 1200),
       (19, 1200, 22, 1203), (45, 1198, 46, 1200), (72, 1198, 74, 1201), (10, 1200, 13, 1203), (66, 1202, 67, 1203), (1, 273, 3, 275),
       (31, 274, 33, 276), (-11, 276, -9, 277), (0, 276, 1, 278), (10, 276, 12, 277), (33, 283, 36, 284)]      # 最后一行：樱丘入口的墩子
# 只有 3～4 米宽的人行道和石阶：沿中线每 7.5 米手点一个路网点，光靠撒点（隔 7～14 米）会断开
LINE = [[(-830.5, -830.5), (-609.5, -830.5), (-609.5, -609.5), (-830.5, -609.5), (-830.5, -830.5)], [(-830.5, 494.5), (-609.5, 494.5), (-609.5, 705.5), (-830.5, 705.5), (-830.5, 494.5)], [(-668.5, 494.5), (-668.5, 705.5)],
        [(130.5, -349.5), (224.5, -349.5), (224.5, -255.5), (130.5, -255.5), (130.5, -349.5)]]      # 最后一圈：工地外面的人行道


def line():
    """上面几条线上的点 [[x, z]…]"""
    return np.concatenate([np.linspace(a, b, int(np.ceil(np.hypot(b[0] - a[0], b[1] - a[1]) / 7.5)) + 1) for L in LINE for a, b in zip(L, L[1:])])


CHAT, BIG, STAGE, SHOP, VIEW, BUY, SEAT = range(7)      # 同 spots.py
E, W, N, S = pi / 2, -pi / 2, pi, 0.0                   # 朝东 / 西 / 北 / 南（+x = 东，+z = 南）
SPOT = {"shrine": [*[(-737.6, z, W, BUY) for z in (-630, -650, -660, -680)], *[(-702.4, z, E, BUY) for z in (-640, -650, -670, -680)], (-733.5, -622, 1.0, CHAT), (-706.0, -622.5, 5.0, CHAT), (-734, -690, 2.0, CHAT), (-706.5, -662, 4.2, CHAT), (-720, -692, N, VIEW), (-716, -692, N, VIEW)],      # 摊位前买东西，参道尽头望着石台
        "take": [*[(714.2, z, W, SHOP) for z in (-520, -548, -566)], *[(725.8, z, E, SHOP) for z in (-508, -534, -556)], (677, -600.4, N, BUY), (680, -611.6, S, BUY), (761, -600.4, N, BUY), (764, -611.6, S, BUY),
                 (720, -606, S, STAGE), (697, -592, 1.0, BIG), (746, -618, 4.0, BIG), (722.5, -588, 2.0, CHAT), (704, -616, .5, CHAT), (736, -590, 5.2, CHAT)],      # 广场圆靶上跳舞，两间亭子前排队
        "dogen": [(-764, 616.9, S, BUY), (-764, 583.1, N, BUY), (-679.6, 560, E, BUY), (-790, 600, W, VIEW), (-778, 602, E, STAGE), (-690, 572, 2.0, BIG), *[(x, 593.7, N, SHOP) for x in (-650, -692)], *[(x, 606.3, S, SHOP) for x in (-657, -699, -724)], (-756, 606, 3.0, CHAT), (-629, 604, 1.2, CHAT), (-700, 584, 4.4, CHAT)]}
CALM = [(-840, -840, -600, -600), *STEP]      # 神宫参道：不跳舞、不围大圈（负责人要安静开阔）；石阶口不站人
# 分区自己的长椅（ce_take / ce_dogen 里 kit.bench 摆的）：[x, z, 朝向]
BENCH = [*[(720 + 14 * np.cos(a), -606 + 14 * np.sin(a), pi / 2 - a) for a in (np.arange(8) + .5) * pi / 4], (-784, 614, pi / 2), (-784, 586, pi / 2)]


def walkable(big, x0=2048, z0=2048):
    """在 4096² 的行人栅格上开出三个分区：先把重铺区清掉，再填能走的、挖掉挡路的"""
    import cv2
    for k, (a, b, c, d) in SITE.items():
        big[b + z0:d + z0, a + x0:c + x0] = 0; box = lambda q: (np.round((np.array([[q[0], q[1]], [q[2], q[1]], [q[2], q[3]], [q[0], q[3]]]) + (x0 - .5, z0 - .5)) * 16).astype(np.int32))
        for q in PATH[k]: cv2.fillPoly(big, [box(q)], 1, 8, 4)
        for q in HOLE[k]: cv2.fillPoly(big, [box((q[0] - q[2], q[1] - q[3], q[0] + q[2], q[1] + q[3]))], 0, 8, 4) if len(q) == 4 else cv2.circle(big, (int(q[0] + x0), int(q[1] + z0)), int(np.ceil(q[2])), 0, -1)


# 分区外沿的路沿（kerbs() 用）：没写的边不摆（墙就在路沿上，或只剩 2 米）
EDGE = {"take_n": dict(rail=.56, fbox=.16, bins=.05, post=.05, vending=.05, gap=.16), "take_s": dict(rail=.62, fbox=.14, bins=.05, gap=.19), "dogen": dict(rail=.80, gap=.16, bins=.04), "dogen_e": dict(rail=.55, post=.07, gap=.38),
        "dogen_w": dict(rail=.52, gap=.48), "shrine": dict(rail=.45, gap=.55)}      # 墙外 3 米的人行道：只有断断续续的护栏，护栏里侧还剩 2.5 米


def edge(x, z, v):
    """分区矩形里这个路沿点（v = 指向人行道）：表名 / "boll" / None 不摆 / False 不在分区边上"""
    for k, (a, b, c, d) in RECT.items():
        if not (a - 2 < x < c + 2 and b - 2 < z < d + 2): continue
        if min(np.hypot(x - q[0], z - q[1]) for q in ENTRY) < 18.5: return None      # 正门两边 16 米敞着
        if k != "shrine" and abs(abs(x) - 720) < 16.5 and abs(v[1]) + abs(v[0]) > 0 and min(abs(z - b), abs(z - d)) < 30: return None      # 旧大街剩下的 3 米路头
        if k == "shrine":
            if z > -614 and v[1] < -.7 and -760 < x < -680 or abs(v[0]) > .7 and (-770 < z < -744 or -664 < z < -640): return "boll"      # 玉垣的口子
            return "shrine" if max(abs(v[0]), abs(v[1])) > .7 else None
        if k == "take":
            if z < -700 and v[1] > .7: return "take_n" if abs(abs(x - 720) - 20) > 5 else None      # 塔两边的街口留着
            if z > -500 and v[1] < -.7: return "take_s" if abs(abs(x - 720) - 72) > 12 else None
            return None
        if abs(v[1]) > .7 and (z < 500 or z > 700): return "dogen"
        if v[0] > .7 and x < -826: return "dogen_w"
        if v[0] < -.7 and x > -614: return "dogen_e" if min(abs(z - 544), abs(z - 656)) > 12 else None
        return None
    return False


TAKE_S = [(621, ("ab2", "nb3")), (633, ("ab4",)), (662, ("nb6", "ab6")), (673, ("ab2",)), (682, ("nb3", "ab3")), (695, ("ab4", "nb7")), (750, ("ab6", "nb6")), (760, ("ab2",)), (770, ("ab3", "nb3")), (779, ("ab4",)), (810, ("nb6", "ab6")), (820, ("ab2",))]      # 竹下通南口临大街的一排店：立牌 / 竖旗贴着两栋楼之间的壁柱（不挡门）；墙到路沿只有 5 米，花盆放下就不够 3 米净宽了


# ---------------------------------------------------------------- 一处一处摆的。一组 = 一件挨一件排成一排；[组, 沿边偏多少米, 离边多少米]
# 中心区的小广场 [x, z, 空地半径]：只用朝街的那一边，当中至少留 14 米空着
PLAZA = [(47.5, 173.5, 14.8), (-145.5, -70.5, 14.2), (-88.5, -66.5, 14.2), (150.5, 36.5, 13.2), (44.5, 193.5, 12.4), (-94.5, -212.5, 12.0), (184.5, -141.5, 11.6), (12.5, 76.5, 11.4)]
PLAZA_SET = [[(("cafe",), -5.2, 2.0), (("cafe",), -2.4, 3.6), (("fbox", "bench"), 3.4, 1.2), (("bench",), 7.6, 2.6), (("bins",), -8.2, 1.4)],
             [(("bench", "fbox", "bench"), 0.0, 1.2), (("cafe",), 6.4, 2.6), (("cafe",), -6.4, 2.6), (("bins",), 9.0, 2.2)],
             [(("bins", "bench"), -4.6, 1.2), (("fbox", "bench"), 1.6, 1.2), (("cafe",), 6.2, 2.2), (("cafe",), 4.6, 4.6)]]
# 环路外侧：每处两张长椅，背靠绿篱、朝着市中心
RING_SEATS = 12; RING_R = (262, 304)
SEAT_OF = 3              # 外城大街一段（一个街区的一侧）算一份，每 8 段有几段放长椅：3 = 大约 155 米一处
# 空地：大多是怪点，只在朝街两条边的 3.5 米里摆，当中留给打架；四块没有怪点的做成街边小园
LOT_BAND = 3.5
LOT_SET = [(("fbox", "bench", "fbox"), .30, 1.0), (("vending", "vending", "bins"), .74, .9), (("mp_red", "bench", "mp_white"), .34, 1.0), (("bikes",), .72, 1.3)]      # 前两组在第一条边、后两组在第二条边；第二个数 = 边长的几成
LOT_ALT = [(("bench", "fbox"), .26, 1.0), (("bins", "vending"), .70, .9), (("fbox", "fbox"), .32, 1.0), (("mp_white", "bench"), .70, 1.0)]
GARDEN = [(("fbox", "bench", "fbox"), -9.0, 1.6), (("fbox", "bench", "fbox"), 6.0, 1.6), (("cafe",), -5.6, 6.0), (("cafe",), -1.2, 8.4), (("cafe",), 3.8, 6.2), (("bench",), -7.0, 11.5), (("fbox", "bench", "fbox"), 1.5, 12.5), (("vending", "vending", "bins"), 16.0, 1.4), (("florist",), -17.0, 1.4)]
# 浜町三条直巷上的歇脚角 [x, 巷子中线 z]；湾岸高架底下几处 [x, z, 半长]
CORNER = [(-480, 1004.4), (-240, 1060.4), (0, 1032.4), (240, 1004.4), (480, 1060.4)]; CORNER_SET = ("vending", "mp_white", "bench", "mp_white", "ab4")
DECK = [(1044.0, -300.0), (1049.0, -170.0), (1028.0, 700.0), (1028.0, -700.0)]; DECK_SET = [("bench", "fbox", "bench"), ("vending", "vending"), ("cafe",), ("cafe",), ("bikes",), ("bench",)]


# ---------------------------------------------------------------- 看图 / 自检（读烘好的 life.bin）
def pack(p):
    b = open(p, "rb").read(); n = struct.unpack("<I", b[4:8])[0]; h = json.loads(b[8:8 + n]); ix = {q[0]: q for q in h["blocks"]}; return h, lambda k, t="<f4": np.frombuffer(gzip.decompress(b[8 + n + ix[k][1]:8 + n + ix[k][1] + ix[k][2]]), t)


COL = {"rail": (150, 150, 150), "boll": (110, 110, 110), "fbox": (60, 160, 60), "bench": (30, 90, 190), "bins": (90, 90, 60), "vending": (40, 40, 220), "vending2": (40, 40, 220), "cafe": (0, 140, 255), "ab": (200, 0, 200), "nb": (255, 60, 120), "bikes": (200, 160, 0), "bike": (200, 160, 0), "moto": (160, 110, 0), "gacha": (0, 190, 230), "florist": (120, 200, 90), "fruit": (0, 200, 230), "rack": (190, 120, 90), "crate": (60, 110, 160), "ubox": (90, 90, 90), "post": (0, 0, 160)}
def draw(x0, z0, x1, z1, s, out, life=None):
    """平面图：灰 = 楼、浅灰 = 车行道、黄 = 斑马线；小件按颜色画成方块，朝哪边有一道短线"""
    import cv2; sys.path[:0] = [H_, H_ + "/../city_coast"]; import grid
    h, g = pack(life or DATA + "life.bin"); G, B = grid.ground()[..., 0], grid.bid(); W, H = int((x1 - x0) * s), int((z1 - z0) * s); X, Z = np.meshgrid((np.arange(W) + .5) / s + x0, (np.arange(H) + .5) / s + z0); i, j = np.clip(X + 1024, 0, 2047).astype(int), np.clip(Z + 1024, 0, 2047).astype(int); im = np.full((H, W, 3), 250, np.uint8); im[G[j, i] == 2] = (236, 240, 244); im[G[j, i] == 3] = (215, 238, 215); im[G[j, i] == 1] = (205, 205, 205); im[B[j, i] > 0] = (150, 140, 135); T = lambda x, z: (int((x - x0) * s), int((z - z0) * s))
    for q in json.load(open(DATA + "meta.json", encoding="utf-8"))["props"]["stripes"]:
        if x0 < q[0] < x1 and z0 < q[2] < z1: cv2.circle(im, T(q[0], q[2]), max(1, int(.8 * s)), (150, 230, 250), -1)
    for a, b, r in keepout()[0]:
        if r == CAMP and x0 < a < x1 and z0 < b < z1: cv2.circle(im, T(a, b), int(r * s), (120, 120, 240), 1)
    for k in h["inst"]:
        if k in ("bl", "acw", "awn", "bunt", "lstr", "hole", "petal", "leaf", "siglamp", "arr0", "arrl", "arrr"): continue
        A = g("i." + k).reshape(-1, 20); A = A[(A[:, 3] > x0) & (A[:, 3] < x1) & (A[:, 11] > z0) & (A[:, 11] < z1)]; V = g("p.%s.pos" % k).reshape(-1, 3); V = V[V[:, 1] < 1.9]; lo, hi = V.min(0), V.max(0); c = COL.get(k, (120, 60, 160) if k[:2] == "mp" else (130, 130, 0))
        for q in A: P = [T(q[3] + q[0] * a + q[2] * b, q[11] + q[8] * a + q[10] * b) for a, b in ((lo[0], lo[2]), (hi[0], lo[2]), (hi[0], hi[2]), (lo[0], hi[2]))]; cv2.fillPoly(im, [np.array(P)], c); cv2.line(im, T(q[3], q[11]), T(q[3] + q[2] * .9, q[11] + q[10] * .9), c, 1)
    cv2.imencode(os.path.splitext(out)[1], im)[1].tofile(out); print("平面图", out, im.shape)


def check(life=None):
    """怪点 / 传送阵 / 首领场地 / 斑马线口 / 站前那条路上有没有不该有的"""
    h, g = pack(life or DATA + "life.bin"); K, L = keepout(); st = np.array([q[:3] for q in json.load(open(DATA + "meta.json", encoding="utf-8"))["props"]["stripes"]])[:, [0, 2]]; bad = {}; n = 0; p, q, r = np.array(FORECOURT[0]), np.array(FORECOURT[1]), FORECOURT[2]
    for k in ("ab", "nb", "vending", "vending2", "cafe", "gacha", "florist", "fruit", "rack", "crate", "bench", "bins", "fbox", "mp_red", "mp_white"):
        if k not in h["inst"]: continue
        A = g("i." + k).reshape(-1, 20)[:, [3, 11]]; A = A[np.abs(A).max(1) < 944]; n += len(A)
        for a in A:
            d = np.hypot(*(K[:, :2] - a).T); u = np.clip((a - p) @ (q - p) / ((q - p) @ (q - p)), 0, 1)
            for t, v in (("怪点 9 米", (d[K[:, 2] == CAMP] < CAMP).any() and k not in ("bench", "bins", "fbox")), ("传送阵 / 出生点 12 米", (d[K[:, 2] == GATE] < GATE).any()), ("首领场地", any(x < a[0] < x + w and z < a[1] < z + e for x, z, w, e in L)), ("斑马线口", np.hypot(*(st - a).T).min() < MOUTH - 1.6), ("站前路", np.hypot(*(a - p - (q - p) * u)) < r)):
                if v: bad.setdefault(t, []).append((k, round(float(a[0]), 1), round(float(a[1]), 1)))
    for k in h["inst"]:      # 石阶口：连护栏、短桩、单车都不许有（贴地的、挂在头顶的不算）
        if k.rstrip("0123456789") in ("hole", "petal", "leaf", "arr", "arrl", "arrr", "bunt", "lstr", "bl", "awn", "acw", "siglamp"): continue
        for x, z in g("i." + k).reshape(-1, 20)[:, [3, 11]]:
            if any(a < x < c and b < z < d for a, b, c, d in STEP): bad.setdefault("石阶口", []).append((k, round(float(x), 1), round(float(z), 1)))
    inn = lambda P: sum(((P[:, 0] > a) & (P[:, 0] < c) & (P[:, 1] > b) & (P[:, 1] < d)).sum() for a, b, c, d in CLOSED); q_ = {k: int(inn(g("i." + k).reshape(-1, 20)[:, [3, 11]])) for k in h["inst"]} | {"路网点": int(inn(g("nav.p").reshape(-1, 2))), "活动点": int(inn(g("spots").reshape(-1, 7)[:, [0, 2]]))}
    if any(q_.values()): bad["工地里头"] = [(k, v) for k, v in q_.items() if v]
    for x, z, k in g("spots").reshape(-1, 7)[:, [0, 2, 4]]:
        if any(a < x < c and b < z < d for a, b, c, d in STEP): bad.setdefault("石阶口站人", []).append((int(k), round(float(x), 1), round(float(z), 1)))
    print("查了 %d 件" % n, {k: (len(v), v[:4]) for k, v in bad.items()} or "都不碍事"); return bad


if __name__ == "__main__":
    if "--map" in sys.argv: q = sys.argv[sys.argv.index("--map") + 1:]; draw(*[float(v) for v in q[:5]], q[5], q[6] if len(q) > 6 else None)
    if "--check" in sys.argv: q = sys.argv[sys.argv.index("--check") + 1:]; sys.exit(bool(check(q[0] if q and q[0].endswith(".bin") else None)))
