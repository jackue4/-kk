"""CL-01 城市生活 · 总烘焙 → content/map_shibuya/data/life.bin（格式同 coast.bin 的 CST1）：
   小件模型 + 摆放（按 64 米格）、车和车道图、行人路网和座位、行人 / 小动物的蒙皮网格和骨骼矩阵表。
   先跑：ground.py、tags.py、folk.py、folk_lod.gd。用法（游戏源码 目录）：python _tasks/city_life/bake_life.py [--plan 只排位置 | --out 写到别处]
   摆什么、摆多密、哪儿不摆都在 compose.py 的表里；还要读 points.json（怪点 / 传送阵）、hero_d.bin（精品楼店面）、hb_girder.bin（天桥柱子 / 楼梯）、hb_retail.bin（换上去的模型多大）。"""
import sys, os, json, gzip, struct, pickle, time
H_ = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [H_, H_ + "/../city_coast"]
import numpy as np, cv2
import grid, roads, things, wheels, rides, spots, props as coprops, compose as CP
from geo import *
ROOT = H_ + "/../.."; DATA = ROOT + "/content/map_shibuya/data/"; blocks = []; pi = np.pi; CELL = 64; OUT = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else DATA + "life.bin"
HERO = set(json.load(open(H_ + "/../city_hero/hero_bids.json", encoding="utf-8"))["bids"])      # HR 精品楼：立面自己带空调 / 雨篷 / 招牌 / 店面，walls() 不往这些楼的墙上挂、墙脚也不摆
sys.path.append(H_ + "/../city_hero"); import kerb_design as KD; from street_props import seats as setback      # 画面上的路沿（SCN-12）
HERO_C, HERO_R = (-5.0, -2.0), 42.0      # HR 全向路口：这一圈路沿统一用金属护栏（斑马线口照旧是短桩）


def put(name, a, t): raw = np.ascontiguousarray(np.asarray(a).astype(t)).tobytes(); blocks.append((name, gzip.compress(raw, 9, mtime=0), len(raw), t))
def put_mesh(name, A):
    P, Nn, U, La, Cc, I = A; put(name + ".pos", np.round(P * 1000) / 1000, "<f4"); put(name + ".nrm", np.round(Nn * 64) / 64, "<f4"); put(name + ".uv", np.round(U * 4096) / 4096, "<f4"); put(name + ".lay", np.stack([La, 0 * La], 1), "<f4"); put(name + ".col", np.clip(np.round(Cc * 255), 0, 255) / 255, "<f4"); put(name + ".idx", I, "<i4")


class Coast:
    def __init__(s):
        f = open(DATA + "coast.bin", "rb").read(); n = struct.unpack("<I", f[4:8])[0]; s.head = json.loads(f[8:8 + n]); s.f, s.o = f, 8 + n; s.ix = {b[0]: b for b in s.head["blocks"]}; s.H = s.block("height", "<u2").reshape(2049, 2049).astype(np.float32) / 100 - 20; s.S = s.block("solids", "<f4").reshape(-1, 9); m = cv2.imread(DATA + "../textures/co_land.png", -1) if 0 else cv2.imdecode(np.fromfile(DATA + "../textures/co_land.png", np.uint8), -1); s.zone = m[..., [2, 1, 0]].astype(np.float32) / 255
    def block(s, k, t): _, o, n, _, _ = s.ix[k]; return np.frombuffer(gzip.decompress(s.f[s.o + o:s.o + o + n]), t)
    def h(s, x, z):
        x, z = np.asarray(x, float), np.asarray(z, float); fx, fz = np.clip((x + 2048) / 2, 0, 2047.99), np.clip((z + 2048) / 2, 0, 2047.99); i, j = fx.astype(int), fz.astype(int); a, b = fx - i, fz - j; H = s.H; return (H[j, i] * (1 - a) + H[j, i + 1] * a) * (1 - b) + (H[j + 1, i] * (1 - a) + H[j + 1, i + 1] * a) * b
    def z(s, x, z, k): return s.zone[np.clip(((np.asarray(z) + 2048) / 4).astype(int), 0, 1023), np.clip(((np.asarray(x) + 2048) / 4).astype(int), 0, 1023), k]


t0 = time.time(); CO = Coast(); g = grid.ground()[..., 0]; bid = grid.bid(); terr = grid.terr(); meta = json.load(open(DATA + "meta.json", encoding="utf-8"))["props"]; rng = np.random.default_rng(2026)
sys.path.insert(0, H_ + "/../city_machi"); import life_mask; g, bid, terr, meta, MC = life_mask.apply(g, bid, terr, meta)      # MC-01 樱丘街区：旧小件不往里摆，行人能走进去
terr = CP.grade(terr); g, bid = g.copy(), bid.copy(); meta = CP.live(meta, roads.POCK)      # 三个分区进图时重铺过地、旧楼旧路旧摆点都拆了
for a, b, c, d in CP.SITE.values(): g[b + 1024:d + 1024, a + 1024:c + 1024] = 0; bid[b + 1024:d + 1024, a + 1024:c + 1024] = 0
for a, b, c, d in [*CP.WALL, *CP.CLOSED]: bid[b + 1024:d + 1024, a + 1024:c + 1024] = CP.WALL_ID      # 工地整块当墙
tb = open(DATA + "bldg.bin", "rb").read(); nb = struct.unpack("<I", tb[:4])[0]; top = np.array([struct.unpack("<f", tb[8 + 32 * i:12 + 32 * i])[0] for i in range(nb)]); core = np.array([tb[4 + 32 * i + 16] for i in range(nb)])
def ch(x, z):
    """城里的地面高（同 city_data.height）"""
    fx, fz = np.asarray(x, float) + 1023.5, np.asarray(z, float) + 1023.5; i, j = np.floor(fx).astype(int), np.floor(fz).astype(int); a, b = fx - i, fz - j; return (terr[j, i] * (1 - a) + terr[j, i + 1] * a) * (1 - b) + (terr[j + 1, i] * (1 - a) + terr[j + 1, i + 1] * a) * b
px = lambda v: int(np.floor(v)) + 1024
inst = {}; taken = {}; SIZE = {}; LOG = {}      # SIZE：每种小件占地的盒子（局部 x0, z0, x1, z1），main() 里按模型量
OB = cv2.resize(((bid > 0) | (g == 1)).astype(np.uint8), None, fx=4, fy=4, interpolation=cv2.INTER_NEAREST)      # 0.25 米一格：1 = 墙 / 车行道，2 = 摆了东西（按真实占地画），3 = 桥墩 / 楼梯 / 精品楼底层，4 = 护栏，5 = 店门口（东西不能放，走路算空着）
def free(x, z, r):
    for i in range(int((x - r - 2) // 4), int((x + r + 2) // 4) + 1):
        for j in range(int((z - r - 2) // 4), int((z + r + 2) // 4) + 1):
            for a, b, c in taken.get((i, j), ()):
                if (a - x) ** 2 + (b - z) ** 2 < (r + c) ** 2: return False
    return True
def take(x, z, r): taken.setdefault((int(x // 4), int(z // 4)), []).append((x, z, r))
_bb = np.array([struct.unpack("<4H", tb[4 + 32 * i + 18:4 + 32 * i + 26]) for i in range(nb)], float); _cx, _cz = (_bb[:, 0] + _bb[:, 2]) / 2 - 1023.5, (_bb[:, 1] + _bb[:, 3]) / 2 - 1023.5
DEAD = {int(i) for i in np.nonzero((core != 1) & np.any([np.hypot(_cx - a, _cz - b) <= 70 for a, b in roads.POCK], 0))[0] if i}      # 进图时被异象口袋整栋拆掉的楼（ce_patch.gd _cut_buildings：楼心在半径 + 6 米里）：墙上不能再挂东西（SCN-13）
def add(k, x, y, z, yaw=0.0, sc=1.0, tint=1.0, own=0, sx=1.0):
    if own in DEAD and (k[:2] == "bl" or k in ("acw", "awn")): return
    inst.setdefault(k, []).append((x, y, z, yaw, sc, tint, own, sx))
def spot(k, x, z, yaw, r, sc=1.0, tint=1.0, pad=.02):
    """落地的：四周没占才放，放了就占住"""
    if not free(x, z, r): return False
    if k in SIZE and max(abs(x), abs(z)) < 1015:      # 再按真实占地查一遍（绿篱、门口、桥墩、别的小件）；护栏一段接一段，两头挨着不算
        w = under(corners(k, x, z, yaw, sc)); e = under(corners(k, x, z, yaw, sc * .62)) if k == "rail" else w
        if ((w >= 2) & (w != 4)).any() or (e == 4).any(): return False
    take(x, z, r); add(k, x, float(ch(x, z)) + pad, z, yaw, sc, tint); mark(k, x, z, yaw, sc); return True


def corners(k, x, z, yaw, sc=1.0, grow=0.0):
    x0, z0, x1, z1 = box_(k); c, s = np.cos(yaw), np.sin(yaw); p = np.array([[x0, z0], [x1, z0], [x1, z1], [x0, z1]]) * sc + np.array([[-1, -1], [1, -1], [1, 1], [-1, 1]]) * grow
    return np.stack([x + p[:, 0] * c + p[:, 1] * s, z - p[:, 0] * s + p[:, 1] * c], 1)
def base(k): k = k.split(":")[-1]; return k.rstrip("0123456789") if k[:2] in ("ab", "nb") else k      # "gacha:counter" = life.bin 里先放 gacha，retail.py 换成 counter，占地按后一个算
def box_(k): return SIZE.get(base(k), (-.4, -.4, .4, .4))
def poly(img, p, v): cv2.fillPoly(img, [np.round(((p + 1024) * 4 - .5) * 16).astype(np.int32)], v, 8, 4)
def mark(k, x, z, yaw, sc=1.0):
    if max(abs(x), abs(z)) < 1015: poly(OB, corners(k, x, z, yaw, sc), 4 if k == "rail" else 2)
def under(p):
    """这个多边形盖住的 OB 格子"""
    a = np.floor((p.min(0) + 1024) * 4).astype(int) - 1; b = np.ceil((p.max(0) + 1024) * 4).astype(int) + 2
    if a.min() < 0 or b.max() > 8191: return np.ones(1, np.uint8)
    w = OB[a[1]:b[1], a[0]:b[0]]; m = np.zeros(w.shape, np.uint8); cv2.fillPoly(m, [np.round(((p + 1024) * 4 - .5 - a) * 16).astype(np.int32)], 1, 8, 4); return w[m > 0]
def blank(p, walk=False):
    """这个多边形里全空（walk：只问走不走得过去，店门口算空）"""
    w = under(p); return not (w[w != 5] if walk else w).any()
def fits(k, x, z, yaw, n=None, need=0.0, grow=.08):
    """按真实占地查空、查不许摆的地方；给了 n 再查净宽：从它的外沿沿 n 往外 need 米、和它一样宽，中间没有墙、车行道和别的东西"""
    q = corners(k, x, z, yaw, 1, grow)
    if shut(x, z, k) or not blank(q) or (max(abs(x), abs(z)) < 1015 and np.abs(ch(q[:, 0], q[:, 1]) - ch(x, z)).max() > .2): return False      # 地面高低差 0.2 米以上也不摆
    if n is None: return True
    p = corners(k, x, z, yaw); n = np.asarray(n, float); t = np.array([-n[1], n[0]]); o = np.array([x, z]); u, d = (p - o) @ t, ((p - o) @ n).max() + .3; return blank(np.array([o + t * u.min() + n * d, o + t * u.max() + n * d, o + t * u.max() + n * (d + need - .3), o + t * u.min() + n * (d + need - .3)]), True)
def lay(k, x, z, yaw, tag, yn=None):
    """摆下去、占住、记一笔"""
    take(x, z, max(.3, min(box_(k)[2], box_(k)[3]))); add(k.split(":")[0], x, float(ch(x, z)) + .02, z, yaw); mark(k, x, z, yaw); q = LOG.setdefault(tag, {}); q[base(k)] = q.get(base(k), 0) + 1; NEW.append((tag, base(k), x, z, yaw, yaw if yn is None else yn)); return True
def row(o, t, n, kinds, tag, need=None, d0=.05, d1=1.3, gap=.16, wob=0.0, r=None, face=None, least=1):
    """一组东西沿 t 一件挨一件排在 o 两边、背朝 −n：每件从 d0 往外挪到第一个放得下的地方（挪过 d1 就算了）。先全部找好再摆，不到 least 件就都不摆；返回摆了几件"""
    o, t, n = (np.asarray(v, float) for v in (o, t, n)); dim = []
    for k in kinds: x0, z0, x1, z1 = box_(k); dim.append((z1 - z0, -(z0 + z1) / 2, x1) if base(k) == "bike" else (x1 - x0, -(x0 + x1) / 2, -z0))      # 沿墙多宽、中心偏多少、背到原点多远（单车顺着墙放）
    s_ = -(sum(d[0] for d in dim) + gap * (len(dim) - 1)) / 2; got = []; yn = yaw_to(face if face is not None else n); sg = 1 if np.cos(yn) * t[0] - np.sin(yn) * t[1] > 0 else -1
    for k, (w, off, back) in zip(kinds, dim):
        c = o + t * (s_ + w / 2 + off * sg); s_ += w + gap
        for d in np.arange(d0, d1, .1):
            q = c + n * (d + back); yw = yn + (pi / 2 if base(k) == "bike" else 0) + (r.uniform(-wob, wob) if r is not None and wob and base(k) == "ab" else 0)
            if g[px(q[1]), px(q[0])] in (0, 2) and fits(k, *q, yw, n if need else None, need or 0): got.append((k, *q, yw)); break
    return sum(lay(*v, tag, yaw_to(n)) for v in got) if len(got) >= min(least, len(kinds)) else 0
seed_ = lambda *a: np.random.default_rng([2026, *(int(round(v)) & 0xffffff for v in a)])      # 随机数按位置取：改一张表，别处不跟着变
road_of = lambda x, z, v: "avenue" if int(round((z if abs(v[1]) > abs(v[0]) else x) / 120)) % 2 == 0 else "lane"      # 外城方格路：朝 v 的墙 / 路沿挨着哪种路（13 米半宽 = 大街，8 米 = 小街）
NEW = []; RACKS = []
def apart(x, z, d):
    """离上一处单车架 / 摩托够不够远（够就记下）"""
    if any((a - x) ** 2 + (b - z) ** 2 < d * d for a, b in RACKS): return False
    RACKS.append((x, z)); return True


SHUT, LAIR = CP.keepout(); SH_ = {}; LAIR = [*LAIR, *[(a, b, c - a, d - b) for a, b, c, d in [*CP.STEP, *CP.CLOSED]]]
for a, b, c, d in CP.STEP: w_ = OB[(b + 1024) * 4:(d + 1024) * 4, (a + 1024) * 4:(c + 1024) * 4]; w_[w_ == 0] = 5
for q_ in SHUT: [SH_.setdefault((a, b), []).append(q_) for a in range(int((q_[0] - q_[2]) // 32), int((q_[0] + q_[2]) // 32) + 1) for b in range(int((q_[1] - q_[2]) // 32), int((q_[1] + q_[2]) // 32) + 1)]
LOW = ("rail", "fbox", "boll", "bench", "gap", "bikes", "moto", "bins", "cone", "barr", "works")      # 1.3 米以下的，怪点边上也能摆在路沿
def shut(x, z, k="", kerb=False):
    """怪点 9 米、传送阵 / 出生点 12 米、首领场地、站前广场去路口的路。kerb：矮的路沿件在怪点边上照摆，护栏不理站前路"""
    for a, b, r in SH_.get((int(x // 32), int(z // 32)), ()):
        if (a - x) ** 2 + (b - z) ** 2 < r * r and not (kerb and r != CP.GATE and base(k) in LOW): return True
    if any(a - 1 < x < a + w + 1 and b - 1 < z < b + d + 1 for a, b, w, d in LAIR): return True
    if kerb and k in ("rail", "boll", "gap"): return False
    p, q, r = CP.FORECOURT; p, q = np.array(p), np.array(q); u = np.clip((np.array([x, z]) - p) @ (q - p) / ((q - p) @ (q - p)), 0, 1); return bool(np.hypot(*(np.array([x, z]) - p - (q - p) * u)) < r)
yaw_to = lambda n: float(np.arctan2(n[0], n[1]))      # 让 +z 朝 n
EX = roads.EXC[:3]; out = lambda x, z, m=2.0: MC[min(max(px(z), 0), 2047), min(max(px(x), 0), 2047)] or any(a - m < x < c + m and b - m < z < d + m for a, b, c, d in EX) or any(np.hypot(x - a, z - b) < 72 for a, b in roads.POCK)
for k, r in (("lamps", .5), ("trees", .9), ("poles", .5), ("signals", .5), ("hedges", 1.6)): [take(p[0], p[2], r) for p in meta[k]]
for k, r in (("lamps", .18), ("trees", .35), ("poles", .2), ("signals", .2)): [cv2.circle(OB, (int((p[0] + 1024) * 4), int((p[2] + 1024) * 4)), max(1, int(round(r * 4))), 2, -1) for p in meta[k] if max(abs(p[0]), abs(p[2])) < 1015]
for x, y, z, a, w in (q[:5] for q in meta["hedges"]): poly(OB, np.array([[x + np.cos(a) * u + np.sin(a) * v, z - np.sin(a) * u + np.cos(a) * v] for u, v in ((-w / 2, -.55), (w / 2, -.55), (w / 2, .55), (-w / 2, .55))]), 2)
[take(a, b, CP.SITE_R - .5) for a, b, r in SHUT if r == CP.SITE_R]
for x, z, ux, uz, r in CP.piers(meta["elevated"], ch): poly(OB, np.array([[x + ux * a * 1.6 - uz * b * r, z + uz * a * 1.6 + ux * b * r] for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]), 1)      # 高架桥墩
def low_tris(P, I):
    """离地 .12～2 米之间有东西的三角形（天桥的柱子、楼梯），投到地面"""
    q = P[I]; h = q[..., 1] - ch(np.clip(q[..., 0], -1015, 1015), np.clip(q[..., 2], -1015, 1015)); return q[(h.min(1) < 2) & (h.max(1) > .12)][:, :, [0, 2]]
def solid(T):
    for t in T:
        if np.abs(t).max() < 1015: q = np.round(((t + 1024) * 4 - .5) * 16).astype(np.int32); cv2.fillPoly(OB, [q], 3, 8, 4); cv2.polylines(OB, [q], True, 3, 1, 8, 4)
try: gh, gd_ = CP.pack(DATA + "hb_girder.bin"); G3 = np.concatenate([low_tris(gd_(n[0] + ".pos").reshape(-1, 3), gd_(n[0] + ".idx", "<u4").reshape(-1, 3)) for n in gh["parts"]]); solid(G3); print("天桥柱子 / 楼梯三角形", len(G3))
except (OSError, KeyError) as e: print("!! 没有 hb_girder.bin，天桥的柱子和楼梯没避让：", e)
BAY, LOW_T = CP.hero(ch); solid(LOW_T)
try:      # HR 路口街具（_tasks/city_hero/street_kit.py：方向牌立柱、公交站）占的地，小件不往那儿摆
    sys.path.insert(0, H_ + "/../city_hero"); import street_kit; SK = street_kit.reserve(); [take(x, z, r) for x, z, r in SK]; print("HR 街具占地", len(SK), "处")
except Exception as e: print("!! HR 街具占地没读到（照旧摆）：", e)
def zebras():
    """斑马线的 1 米栅格：照 meta.json 里的每一道白条（[x, y, z, 朝向, 窄边, 长边]）"""
    S = np.zeros((2048, 2048), np.uint8)
    for x, _, z, a, _, l in meta["stripes"]:
        if not any(p <= x < r and q <= z < s for p, q, r, s in CP.SITE.values()): poly_(S, x, z, a, l / 2, .5)
    return S
def poly_(img, x, z, a, u, v, val=1): c, s = np.cos(a), np.sin(a); cv2.fillPoly(img, [np.round((np.array([[x + c * i * u + s * j * v, z - s * i * u + c * j * v] for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]) + 1023.5) * 16).astype(np.int32)], val, 8, 4)


road = (g == 1).astype(np.uint8); st = zebras(); dst = cv2.distanceTransform(1 - st, cv2.DIST_L2, 5); drd = cv2.distanceTransform(1 - road, cv2.DIST_L2, 5); dbd = cv2.distanceTransform(((bid == 0) | (bid == CP.WALL_ID)).astype(np.uint8), cv2.DIST_L2, 5)


REACH = {"fbox": 1.15, "bikes": 2.05, "moto": 1.95, "bins": 1.1, "vending": 1.1, "ubox": 1.1}      # 路沿件的外沿离路沿多远
def wall_at(x, z, v):
    """从路沿朝人行道量到墙（楼、精品楼底层、桥墩）多远，6 米以上算 9"""
    for d in np.arange(1.0, 6.1, .25):
        a, b = x + v[0] * d, z + v[1] * d
        if bid[px(b), px(a)] or OB[min(int((b + 1024) * 4), 8191), min(int((a + 1024) * 4), 8191)] == 3: return d
    return 9.0


def bump(p, room=.0):
    """这个多边形碰没碰到墙、桥墩和已经摆下的东西（护栏、店门口不算）；1 米格的路面不算墙：路沿以设计线为准。room = 占地里允许碰到的比例"""
    w = under(p); return ((w == 2) | (w == 3)).mean() > room or any(bid[px(b), px(a)] for a, b in [*p, p.mean(0)])


def follow(put_):
    """SCN-12：上面是沿 1 米格的路面边走的，画面上的路沿是设计线（city_hero/kerb_design.py），两条线差几十厘米、还一节一节的。挑什么、放不放都不动，
    只把中心区的每一件挪到「离画面上的路沿一样远」、朝向跟着转；挪过去压着树、杆子、绿篱、墙或者探出路沿的不要"""
    ks = [e for e in put_ if KD.owns(np.array([inst[e[0]][e[1]][0]]), np.array([inst[e[0]][e[1]][2]]))[0]]; P = np.array([(inst[k][i][0], inst[k][i][2]) for k, i, *_ in ks]); to = np.array([e[3] for e in ks]) - .53; dead = {}
    for k, i, *_ in ks: q = inst[k][i]; poly(OB, corners(k, q[0], q[2], q[3], q[4]), 0)
    P0 = P.copy()
    for _ in range(4): b, n, _ = setback(P); P = P + n * np.clip(to - b, -2, 2)[:, None]
    b, n, _ = setback(P); far = np.hypot(*(P - P0).T); yaws = [inst[k][i][3] + yaw_to(m) - yaw_to(v) for (k, i, v, _), m in zip(ks, n)]
    tip = setback(np.concatenate([corners(k, *p, y, inst[k][i][4]) for (k, i, *_), p, y in zip(ks, P, yaws)]))[0].reshape(-1, 4).min(1)      # 圆角上直的一截护栏两头会探出路沿
    for (k, i, *_), p, yaw, e, d, w in zip(ks, P, yaws, np.abs(b - to), far, tip):
        q = inst[k][i]
        if e > .15 or d > 2 or k == "rail" and w < .06 or bump(corners(k, *p, yaw, q[4]), .06): dead.setdefault(str(k), set()).add(i); continue
        inst[k][i] = (p[0], float(ch(*p)) + q[1] - float(ch(q[0], q[2])), p[1], yaw, *q[4:]); mark(k, *p, yaw, q[4])
    far = np.array([d for (k, i, *_), d in zip(ks, far) if i not in dead.get(k, ())])
    for k, j in dead.items(): inst[k] = [q for i, q in enumerate(inst[k]) if i not in j]
    print("路沿件跟着设计线：%d 件，挪了中位 %.2f 米、最多 %.2f 米，放不下去掉 %s" % (len(far), np.median(far), far.max(), {k: len(v) for k, v in dead.items()}))


def off_guide():
    """SCN-12：压着盲道的往近的一侧让开，刚好不压为止，正对着让不开就再顺着路沿挪一点（3 米以内）；墙脚、路沿和别的东西挡着、怎么都让不开的留着（报出来）"""
    lie = ("hole", "arr", "petal", "leaf", "bl", "ac", "awn", "lstr", "rail", "boll", "sdir"); K = [(k, i) for k in inst for i in range(len(inst[k])) if base(k) in SIZE and not k.startswith(lie) and k != "bus" and max(abs(inst[k][i][0]), abs(inst[k][i][2])) < 950]
    C = np.array([np.vstack([corners(k, q[0], q[2], q[3], q[4]), [[q[0], q[2]]]]) for k, q in ((k, inst[k][i]) for k, i in K)]); b, n, on = setback(C.reshape(-1, 2)); b = b.reshape(-1, 5); n, on = n.reshape(-1, 5, 2)[:, 4], on.reshape(-1, 5)[:, 4]; g_ = .17 + .05; lo, hi = KD.STRIP - g_, KD.STRIP + g_; moved, stay = [], []
    for j in np.flatnonzero(on & (b.min(1) < hi - .01) & (b.max(1) > lo + .01)):
        k, i = K[j]; q = inst[k][i]; poly(OB, corners(k, q[0], q[2], q[3], q[4]), 0)
        for u, d in sorted(((u, d) for u in np.arange(-3, 3.1, .5) for d in (lo - b[j].max(), hi - b[j].min())), key=lambda e: np.hypot(*e)):
            p = np.array([q[0], q[2]]) + n[j] * d + np.array([-n[j][1], n[j][0]]) * u; c = corners(k, *p, q[3], q[4]); w = setback(c)[0]
            if w.min() > .3 and (w.max() < lo + .02 or w.min() > hi - .02) and not bump(c) and not shut(*p, k): inst[k][i] = (p[0], float(ch(*p)) + q[1] - float(ch(q[0], q[2])), p[1], *q[3:]); moved.append((k, round(float(np.hypot(u, d)), 2))); mark(k, *p, q[3], q[4]); break
        else: mark(k, q[0], q[2], q[3], q[4]); stay.append((k, round(float(q[0]), 1), round(float(q[2]), 1)))
    print("让开盲道", len(moved), "件，最多", max((d for _, d in moved), default=0), "米；让不开", stay)


def kerbs():
    """沿每条路沿走：2.4 米一步，一段一段照 compose.py 的表挑花样（护栏 / 花箱 / 停着的单车 / 牌子 / 邮筒……），四个街区四张表，大街和小街再分开"""
    cs, _ = cv2.findContours(road, cv2.RETR_LIST, cv2.CHAIN_APPROX_NONE); m = 0; tight = [0, 0]; put_ = []
    def spot(k, x_, z_, *a, **w):
        if globals()["spot"](k, x_, z_, *a, **w): put_.append((k, len(inst[k]) - 1, v, (np.array([x_, z_]) - q[i]) @ v))
    for c in cs:
        p = c[:, 0].astype(float) - 1023.5
        if len(p) < 40: continue
        for _ in range(4): p = (np.roll(p, 1, 0) + 2 * p + np.roll(p, -1, 0)) / 4
        s = np.r_[0, np.cumsum(np.hypot(*np.diff(np.vstack([p, p[:1]]), axis=0).T))]; n = int(s[-1] / 2.4); u = np.arange(n) * 2.4; q = np.stack([np.interp(u, s, np.append(p[:, i], p[0, i])) for i in (0, 1)], 1); t = np.roll(q, -1, 0) - np.roll(q, 1, 0); t /= np.hypot(t[:, 0], t[:, 1])[:, None] + 1e-9; nn = np.stack([t[:, 1], -t[:, 0]], 1); run = 0; kind = ""
        for i in range(n):
            x, z = q[i]; v = nn[i]
            if max(abs(x), abs(z)) > 944 or np.hypot(*(q[(i + 1) % n] - q[i - 1])) < 4.3: run = 0; continue
            if road[px(z + v[1] * 2), px(x + v[0] * 2)]: v = -v
            e = CP.edge(x, z, v)      # 三个分区朝马路的那一侧有自己的表
            if e is None or (e is False and out(x, z)): run = 0; continue
            a, b = x + v[0] * 1.6, z + v[1] * 1.6; w = g[px(b), px(a)]; d = dst[px(z), px(x)]
            if w not in (0, 2) or bid[px(b), px(a)]: run = 0; continue
            yn, yr = yaw_to(v), yaw_to(-v); bx, bz = x + v[0] * .95, z + v[1] * .95; m += 1; side = wall_at(x, z, v) - .5      # 路沿到墙多宽
            if side < CP.SIDE[0]: run = 0; tight[0] += 1; continue
            if d < 3.2 or e == "boll":
                run = 0
                if .4 < d and not shut(bx, bz, "boll", True): spot("boll", bx, bz, 0, .3)
                continue
            if run <= 0:
                nm, pr = CP.share(CP.EDGE[e]) if e else CP.kerb(x, z, road_of(x, z, v)); r = seed_(11, x * 4, z * 4); last = kind
                for _ in range(4):
                    kind = nm[r.choice(len(nm), p=pr)]
                    if kind != last or kind == "rail": break      # 同一样不连着来两段，护栏除外
                run = st_ = int(r.integers(*CP.RUN.get(kind, (2, 3))))
            if np.hypot(x - HERO_C[0], z - HERO_C[1]) < HERO_R: kind = "rail"      # HR：路口这圈一律护栏
            run -= 1; near = np.hypot(x, z) < 60
            if shut(bx, bz, kind, True) or (kind != "rail" and d < CP.MOUTH + 1): continue
            if kind not in ("rail", "gap", "works") and (side < CP.SIDE[1] or side - REACH.get(kind, .8) < CP.WALK[road_of(x, z, v) if np.hypot(x, z) > 325 else "lane"]): tight[1] += 1; continue
            o = {"rail": 0, "fbox": .3, "bikes": .7, "moto": .5, "ubox": .2, "bins": .2, "vending": .2}.get(kind, 0); qs = [np.array([bx + v[0] * o + t[i, 0] * a, bz + v[1] * o + t[i, 1] * a]) for a in np.array([-1, -.5, 0, .5, 1]) * {"rail": 1.15, "fbox": 1.2, "bikes": 1.1, "moto": 1.2, "bins": .9, "vending": .55, "ubox": .55}.get(kind, 0)]
            if kind not in ("gap", "works") and any(OB[int((b + 1024) * 4), int((a + 1024) * 4)] not in ((0, 4) if kind == "rail" else (0,)) for a, b in qs): continue      # 长椅、公交亭先占了的地方
            if kind == "rail": (spot if free(bx, bz, .3) else (lambda *a_, **k_: 0))("rail", bx, bz, yn, .25)
            elif kind == "fbox" and (st_ - run) % 2 and not near: spot("fbox", bx + v[0] * .3, bz + v[1] * .3, yn, 1.2, tint=r.uniform(.94, 1.04))
            elif kind == "bikes" and run == 1 and apart(x, z, CP.RACK): spot("bikes", bx + v[0] * .7, bz + v[1] * .7, yr, 1.2)
            elif kind == "moto" and run == 1 and apart(x, z, CP.RACK): [spot("moto", bx + v[0] * .5 + t[i, 0] * o, bz + v[1] * .5 + t[i, 1] * o, yr + .25, .5) for o in (-.8, .2)]
            elif kind == "sign" and run == 1: spot(r.choice(["hyd", "snop", "sped", "sone", "spark"]), bx, bz, yaw_to(t[i] * r.choice([-1, 1])), .4)
            elif kind == "ubox" and run == 1: spot("ubox", bx + v[0] * .2, bz + v[1] * .2, yn, .7)
            elif kind == "bins" and run == 1: spot("bins", bx + v[0] * .2, bz + v[1] * .2, yn, 1.0)
            elif kind == "vending" and run == 1: spot("vending", bx + v[0] * .2, bz + v[1] * .2, yn, .8)
            elif kind == "post" and run == 1: spot("post", bx, bz, yn, .4)
            elif kind == "works" and not near: spot("barr" if (st_ - run) % 2 else "cone", x - v[0] * 1.0, z - v[1] * 1.0, yr, .5)
    follow(put_); print("路沿步数", m, "；太窄什么都不摆", tight[0], "步，太窄只留护栏", tight[1], "步")


def grid_signs():
    """外城方格路：公交站、悬臂路牌、车道箭头、井盖"""
    for k in range(-7, 8):
        for j in range(-7, 7):
            for ax in (0, 1):
                c = k * 120.0; mid = j * 120.0 + 60; hw = roads.HW(k); P = lambda a, o: (a, c + o) if ax == 0 else (c + o, a)      # a 沿路，o 横向
                if max(np.hypot(*P(mid - 60, 0)), np.hypot(*P(mid + 60, 0))) < 340 or np.hypot(*P(mid, 0)) < 330 or out(*P(mid, 0)): continue
                for d in (1, -1):      # 行进方向（沿 a 的正 / 负）；左边 = (dz, −dx)
                    f = np.array([d, 0.0]) if ax == 0 else np.array([0.0, d]); L_ = np.array([f[1], -f[0]]); e = mid + d * 60; lane = 3.2
                    q = np.array(P(e - d * 36, 0)) + L_ * (hw + .9)
                    if hw > 10 and (k + j + d) % 3 == 0 and free(*q, .8): take(*q, .8); add("sdir%d" % rng.integers(4), q[0], float(ch(*q)), q[1], yaw_to(-L_))
                    if hw > 10 and (k * 3 + j * 5 + d) % 7 == 0: q = np.array(P(mid - d * 12, 0)) + L_ * (hw + 1.5); spot("bus", *q, yaw_to(-L_), 2.6)
                    for o in ([3.2, 6.8] if hw > 10 else [3.2]):
                        q = np.array(P(e - d * (roads.HW(j + (1 if d > 0 else 0)) + 15), 0)) + L_ * o; add("arr0" if hw < 10 else ("arrl" if o > 5 else "arrr"), q[0], float(ch(*q)) + .02, q[1], yaw_to(f))
                    for u in np.arange(-40, 41, 27.0):
                        if rng.random() < .6: q = np.array(P(mid + u + rng.uniform(-8, 8), 0)) + L_ * (hw * rng.uniform(.15, .8)); add("hole", q[0], float(ch(*q)) + .02, q[1], rng.uniform(0, 6))


def shelters():
    """外城大街的公交亭站哪儿由这里定（写进 life.bin 的 shelters / guides，boulevard/bake.py 照着放）：先占住地方、上车那一边不摆护栏，两头 3 米外配垃圾桶和贩卖机（或街区图）"""
    o, gd = [], []; M = np.array([(p[0], p[2], r) for k, r in (("lamps", .65), ("signals", .61), ("trees", .83), ("hedges", 1.31), ("poles", .7)) for p in meta[k]])      # 同 boulevard/bake.py seed() 的半径
    for ax in (0, 1):
        for k in range(-6, 7, 2):
            for j in range(-7, 8):
                x, z = (k * 120, j * 120) if ax == 0 else (j * 120, k * 120)
                if np.hypot(x, z) < 347 or any(a - 48 < x < c + 48 and b - 48 < z < d + 48 for a, b, c, d in roads.EXC) or min(np.hypot(x - a, z - b) for a, b in roads.POCK) < 108: continue
                for dr in (1, -1):
                    if (k // 2 * 7 + j * 5 + ax * 3 + (dr < 0) * 8) % 20 >= 8: continue
                    yaw = (0 if ax == 0 else pi / 2) + (pi if dr < 0 else 0); c, s = np.cos(yaw), np.sin(yaw); at = lambda side, ln: np.array([x - side * c + ln * s, z + side * s + ln * c]); along = np.array([s, c]); v = np.array([-c, s])
                    for ln in (42, 54, 61, 69, 48, 75, 82, 36):
                        q = at(15.45, ln); P = np.array([q + along * a + v * b for a, b in ((-2.6, -1.1), (2.6, -1.1), (2.6, 1.1), (-2.6, 1.1))])
                        if max(abs(q)) > 940 or shut(*q) or not blank(P) or not all(g[px(b), px(a)] in (0, 2) for a, b in P) or dst[px(q[1]), px(q[0])] < 10: continue
                        if any((np.hypot(M[:, 0] - e[0], M[:, 1] - e[1]) < M[:, 2] + 1).any() for e in (q - along * 2.41, q, q + along * 2.41)) or np.abs(ch(P[:, 0], P[:, 1]) - ch(*q)).max() > .13: continue
                        poly(OB, P, 2); [take(*(q + along * a), 1.9) for a in (-2, 0, 2)]; o.append([round(float(q[0]), 2), round(float(q[1]), 2), round(yaw + pi / 2, 4), len(o) % 2]); r = seed_(12, *q); sg = r.choice([-1, 1]); B = lambda a, d: at(13, ln) + along * a + v * d
                        row(B(sg * 6.2, .75), along * sg, v, ("bins",), "公交亭", 3.0)
                        if len(o) % 2: row(B(-sg * 6.0, .75), along * sg, v, ("vending", "vending") if len(o) % 6 == 1 else ("vending",), "公交亭", 3.0)
                        elif not shut(*B(-sg * 6.0, 2.3)) and blank(corners("bins", *B(-sg * 6.0, 2.3), yaw_to(v))): e = B(-sg * 6.0, 2.3); mark("bins", *e, yaw_to(v)); take(*e, .8); gd.append([round(float(e[0]), 2), round(float(e[1]), 2), round(yaw + .32, 4), len(gd) % 2])
                        break
    print("公交亭", len(o), "街区图", len(gd)); return o, gd


def rests():
    """外城大街路沿带里的长椅：背朝马路、挨着花箱，有的再带垃圾桶；大约每 155 米一处"""
    n = 0
    for ax in (0, 1):
        for k in range(-6, 7, 2):
            for j in range(-8, 8):
                for sg in (1, -1):
                    h = (k // 2 * 3 + j * 5 + ax * 7 + (sg > 0) * 4) % 8; P = lambda a, o: np.array((a, k * 120 + o) if ax == 0 else (k * 120 + o, a), float)
                    if h >= CP.SEAT_OF: continue
                    v = P(0, 1) - P(0, 0); v = v * sg; t = np.array([v[1], -v[0]])
                    for o in seed_(13, *P(j * 120, sg)).permutation(np.arange(-34, 35, 8.5)):
                        q = P(j * 120 + 60 + o, sg * 13.85)
                        if max(abs(q)) > 935 or np.hypot(*q) < 345 or out(*q, 6) or dst[px(q[1]), px(q[0])] < 9 or shut(*q): continue
                        c = [("bench", "fbox"), ("fbox", "bench", "bins"), ("bench", "fbox", "bench"), ("fbox", "bench"), ("bins", "bench", "fbox")][(h + j) % 5]
                        if not all(fits(e, *(q + t * a + v * .4), yaw_to(v), v, 3.0) for e, a in (("bench", -1.6), ("bench", 1.6))): continue
                        n += 1; row(q, t, v, c, "大街长椅", 3.0, 0, .4, gap=.35); break
    print("大街长椅", n, "处")


PAN = {}      # 楼号 → 店面从哪儿分到哪儿 [x0, z0, x1, z1]
def spans():
    """取 mesh.bin.gz 里真正画出来的外墙（着色器和 harbor/retail.py 都按它分间；外圈的墙要是按 2 / 4 米一格画，会比楼号栅格大一点）"""
    f = gzip.decompress(open(DATA + "mesh.bin.gz", "rb").read()); o = 8; lo, hi = np.full((65536, 2), 9e9), np.full((65536, 2), -9e9)
    for _ in range(struct.unpack("<I", f[4:8])[0]):
        m, v = struct.unpack("<II", f[o + 16:o + 24]); o += 24 + 16 * m; p, q, u = np.frombuffer(f, "<f4", v * 3, o).reshape(-1, 3), np.frombuffer(f, "<f4", v * 3, o + v * 12).reshape(-1, 3), np.frombuffer(f, "<f4", v * 2, o + v * 24).reshape(-1, 2); o += v * 32
        w = (np.abs(q[:, 1]) < .5) & (u[:, 1] < .5); b = np.round(u[w, 0]).astype(int); np.minimum.at(lo, b, p[w][:, [0, 2]]); np.maximum.at(hi, b, p[w][:, [0, 2]])
    PAN.update({int(k): (*lo[k], *hi[k]) for k in np.flatnonzero(lo[:, 0] < 8e9) if k})


def runs():
    """临街 / 背街的每一段直墙：(哪一面 0~3, dx, dz, 楼号, 格子 ii, jj)"""
    for side, (dx, dz) in enumerate(((1, 0), (-1, 0), (0, 1), (0, -1))):
        nb_ = np.roll(bid, (-dz, -dx), (0, 1)); e = (bid > 0) & (nb_ == 0); jj, ii = np.where(e); key = ii if dx else jj; along = jj if dx else ii; o = np.lexsort((along, key)); ii, jj = ii[o], jj[o]; key, along = key[o], along[o]; b = bid[jj, ii]; cut = np.flatnonzero((np.diff(key) != 0) | (np.diff(along) != 1) | (np.diff(b.astype(int)) != 0)) + 1
        for a0, a1 in zip(np.r_[0, cut], np.r_[cut, len(ii)]): yield side, dx, dz, int(b[a0]), ii[a0:a1], jj[a0:a1]
def bays(own, v):
    """这面墙分几间：(起点, 止点, 间数, 一间多宽)，同 hb_trade()"""
    x0, z0, x1, z1 = PAN[own]; lo, hi = (z0, z1) if v[0] else (x0, x1); m = max(1, int((hi - lo) / 7.8 + .5)); return lo, hi, m, (hi - lo) / m
def doors():
    """每扇店门前 1.4 米在 OB 里记成 5：外城四面墙每间正中，精品楼每块玻璃靠右边柱子那半扇"""
    D = np.zeros_like(OB); n = 0
    for side, dx, dz, own, ii, jj in runs():
        if own not in PAN or own in HERO or len(ii) < 2: continue
        lo, hi, m, pw = bays(own, (dx, dz)); w = (ii[0] - 1024 + .5 + dx * .5) if dx else (jj[0] - 1024 + .5 + dz * .5); s0 = float((jj if dx else ii)[0] - 1024); s1 = s0 + len(ii)
        for c in range(m):
            a, b = max(lo + (c + .5 - CP.DOOR) * pw, s0), min(lo + (c + .5 + CP.DOOR) * pw, s1)
            if b - a > .3: n += 1; o = w + 1.4 * (dx + dz); poly(D, np.array([(w, a), (o, a), (o, b), (w, b)] if dx else [(a, w), (a, o), (b, o), (b, w)]), 1)
    for x, z, nx, nz, half, _, u0, u1 in BAY: t, v = np.array([nz, -nx]), np.array([nx, nz]); a = (max(CP.HERO_DOOR, u0) - u0) / (u1 - u0) * 2 - 1; o = np.array([x, z]); n += 1; poly(D, np.array([o + t * a * half, o + t * (half + .15), o + t * (half + .15) + v * 1.4, o + t * a * half + v * 1.4]), 1)
    OB[(D > 0) & (OB == 0)] = 5; print("店门", n)
def slide(own, v, s, half):
    """沿墙坐标 s、半宽 half 的东西挡着门：挪到门的那一边去"""
    if own not in PAN: return s
    lo, hi, m, pw = bays(own, v); c = min(max(int((s - lo) / pw), 0), m - 1); o = lo + (c + .5) * pw; r = CP.DOOR * pw + half + .45; return s if abs(s - o) >= r else o + (r if s >= o else -r)


def shops(c0, L_, own, side, v, at):
    """一面临街墙：按店面一间一间来，挑一部分店在门的一边摆一簇（2～4 件，照店种和街区配），簇和簇之间空 6 米以上。c0 = 墙在沿墙方向的起点，at(u) = 沿墙坐标 u 的墙面点"""
    lo, hi, m, pw = bays(own, v); fl = (v[0] != 0) == (v[0] + v[1] < 0); end = -99.0; k_ = 0; t = np.array([abs(v[1]), abs(v[0])], float)
    for j in range(m):
        c = m - 1 - j if fl else j; kind = CP.trade(own, side, c); o0 = lo + j * pw; mid = o0 + pw / 2; dr = CP.DOOR * pw + .45      # j 沿坐标走，c = 店铺的编号（对面墙倒着数）
        seg = [q for q in ((max(o0 + .2, c0 + .4), min(mid - dr, c0 + L_ - .4), 1), (max(mid + dr, c0 + .4), min(o0 + pw - .2, c0 + L_ - .4), 0)) if q[1] - q[0] >= 1.5]
        if not seg: continue
        p = at(mid); r = seed_(14, p[0] * 2, p[1] * 2, side); a, b, left = seg[r.integers(len(seg))]; rk = road_of(*p, v) if np.hypot(*p) > 325 else None
        if r.random() > CP.OPEN[rk] or dst[px(p[1] + v[1]), px(p[0] + v[0])] < CP.MOUTH or any(MC[px(p[1] + v[1] * d), px(p[0] + v[0] * d)] for d in (1, 3, 5)): continue      # 樱丘街区重铺过门前的路，这里的网格不准
        q = CP.front(*p, kind); nm = list(q); pr = np.array([q[k] for k in nm]); want = 2 + int(r.choice(3, p=CP.COUNT[rk])); got = []; w = 0.0
        for _ in range(12):
            k = nm[r.choice(len(nm), p=pr / pr.sum())]
            if len(got) >= want or (k in [e[0] for e in got] and k != "pot") or (got and got[-1][0] == k == "pot" and len(got) > 1): continue
            e = {"ab": "ab0", "nb": "nb0", "goods": CP.RAW[CP.SHELF[kind]] + ":" + CP.SHELF[kind], "pot": POT_[r.integers(len(POT_))], "vending": ["vending", "vending2"][int(r.random() < .3)]}.get(k, k); u = box_(e); u = (u[3] - u[1] if e == "bike" else u[2] - u[0]) + .16
            if w + u > min(b - a + .16, 3.4): continue
            got.append((k, e)); w += u
        if not got: continue
        o = b - w / 2 if (r.random() < .6) == bool(left) else a + w / 2      # 六成挨着门，四成靠边上的柱子
        if end > -99 and o - w / 2 - end < 6: o = b - w / 2
        if end > -99 and o - w / 2 - end < 6 - .01: continue
        need = CP.WALK[rk or "lane"]
        if drd[px(p[1] + v[1] * 1.2), px(p[0] + v[0] * 1.2)] < need + (2.4 if rk == "avenue" else .8): got = [e for e in got if e[0] in ("ab", "nb", "pot")][:2]
        if got and row(at(o), t, v, [e[1] for e in got], "店门口", need, d1=.5, r=r, wob=.35, least=2): end = o + w / 2; k_ += 1
    return k_


def walls():
    """临街的墙：竖招牌、空调、雨篷 + 店门口（shops）；背街的墙脚另有一张表。（外城的楼是一米一格的方盒子，墙面位置是准的）"""
    n = nc = 0
    for side, dx, dz, own, i, j in runs():
        L_ = len(i)
        if L_ < 5: continue
        wx = i - 1024 + .5 + dx * .5; wz = j - 1024 + .5 + dz * .5; mx, mz = wx.mean(), wz.mean(); v = np.array([dx, dz], float)
        if max(abs(mx), abs(mz)) > 940 or out(mx, mz) or own in HERO: continue
        face = min(drd[min(px(mz + dz * 2), 2047), min(px(mx + dx * 2), 2047)], 99); street_ = face < 13; tk = np.array([abs(dz), abs(dx)], float); yw = yaw_to(v); hasb = own < nb; ty = top[own] if hasb else 0; iscore = not hasb or (L_ < 8 and np.hypot(mx, mz) < 262)
        r = seed_(15, mx * 2, mz * 2, side); W0 = np.array([wx[0], wz[0]]); base_ = float(ch(mx + dx * .6, mz + dz * .6)); n += 1
        if not iscore:
            if street_ and ty > base_ + 10:
                for s in np.arange(1.0 + r.uniform(0, 5), L_ - 1, r.uniform(*CP.pick(CP.BLADE, mx, mz, r))): q = W0 + tk * s; by = float(ch(*(q + v * .6))); add("bl%d" % r.integers(8), q[0] + dx * .02, by + 5.9 + (r.integers(2) * 3.4 if ty > by + 14 else 0), q[1] + dz * .02, yw, .86, 1, own)
            if r.random() < (.30 if street_ else .6):      # 一面墙的空调外机
                for s in np.arange(1.5 + r.uniform(0, 2), L_ - 1, r.uniform(4.5, 9)):
                    q = W0 + tk * s; by = float(ch(*(q + v * .6)))
                    for f in range(2, int(min((ty - by) / 3.2, 5))):
                        if r.random() < .45: add("acw", q[0] + dx * .02, by + f * 3.2 + .8, q[1] + dz * .02, yw, 1, 1, own)
            if street_ and r.random() < CP.pick(CP.AWN, mx, mz, r):
                for s in np.arange(2.4, L_ - 2.2, 4.0 * r.integers(1, 3)): q = W0 + tk * s; add("awn", q[0] + dx * .02, float(ch(*(q + v * .6))) + 2.95, q[1] + dz * .02, yw, 1, 1, own)
        c0 = (wz[0] if dx else wx[0]) - .5
        if (street_ or np.hypot(mx, mz) < 240) and own in PAN: nc += shops(c0, L_, own, side, v, lambda u: W0 + tk * (u - c0 - .5)); continue
        u = 2.0 + r.uniform(0, 5); al = CP.pick(CP.ALLEY, mx, mz, r); nm = list(al); cp = np.cumsum([al[k] for k in nm]); cp = cp / cp[-1] * .92; left = int(r.integers(2, 5))      # 背街也是一堆一堆的：两三件挨着，再空一段
        while u < L_ - 1.2:
            q = W0 + tk * u; left -= 1; u += r.uniform(1.3, 2.3) if left > 0 else r.uniform(6, 12); left = left if left > 0 else int(r.integers(2, 5)); w = g[px(q[1] + dz * 1.6), px(q[0] + dx * 1.6)]; h = int(np.searchsorted(cp, r.random()))
            if h >= len(nm) or w not in (0, 2) or dbd[px(q[1] + dz * 3), px(q[0] + dx * 3)] < 2.2 or drd[px(q[1] + dz * 1.2), px(q[0] + dx * 1.2)] < 2.5: continue
            k = nm[h]; q = W0 + tk * (slide(own, v, c0 + .5 + (q - W0) @ tk, {"acf": .45, "pot": .3, "crate": .4}.get(k, .95)) - c0 - .5); at = lambda o: q + v * o      # 背街也有店门：挡着就挪到门边
            if shut(*at(.6), k) or not .3 < (q - W0) @ tk < L_ - 1.3: continue
            if k == "acf": spot("acf", *at(.35), yw, .7)
            elif k == "pot": spot(POT[r.integers(len(POT))], *at(.5), yw, .35, r.uniform(.9, 1.2))
            elif k == "bike": spot("bike", *at(.7), yw + pi / 2, .9)
            elif k == "crate": spot("crate", *at(.5), yw + r.uniform(-.3, .3), .5)
            elif k == "moto" and apart(*q, CP.RACK): spot("moto", *at(.8), yw + pi / 2, .8)
    print("墙面", n, "店门口", nc, "簇")


def core():
    """中心区精品楼的店门口：每 11 米左右一簇，摆在橱窗跟前（不挡靠右边柱子的门），让开全向路口 42 米、斑马线口 6 米、星灯街"""
    P = []; n = 0; ok = np.zeros((0, 4)); a, b, c, d = CP.MARKET
    for x, z, nx, nz, half, kind, u0, u1 in BAY:
        if u0 < .05 and u1 > .95: e = (CP.HERO_DOOR + .02) / 2 * 2 - 1; P.append((x + nz * e * half, z - nx * e * half, nx, nz, kind, half * CP.HERO_DOOR - .22))      # 橱窗那一段的正中、半宽
    for x, z, nx, nz, kind, half in sorted(P, key=lambda q: (round(q[2], 1), round(q[3], 1), round(q[0] * q[2] + q[1] * q[3]), q[0] * q[3] - q[1] * q[2])):
        o, v = np.array([x, z]), np.array([nx, nz]); f = o + v * 1.6
        if np.hypot(*o) > 330 or np.hypot(x - CP.SCRAMBLE[0], z - CP.SCRAMBLE[1]) < CP.SCRAMBLE[2] or a < x < c and b < z < d or (len(ok) and (np.hypot(ok[:, 0] - x, ok[:, 1] - z) + 99 * (ok[:, 2:] @ v < .3)).min() < CP.HERO_STEP) or dst[px(f[1]), px(f[0])] < CP.MOUTH + .5: continue
        r = seed_(16, x * 2, z * 2); s_ = CP.HERO_SET[kind]; nm = list(s_); pr = np.array([s_[k] for k in nm], float); want = 2 + int(r.choice(3, p=CP.HERO_COUNT)); got = []; w = 0.0
        for _ in range(12):
            k = nm[r.choice(len(nm), p=pr / pr.sum())]
            if len(got) >= want or k in [e[0] for e in got] and k != "pot" or sum(e[0] == "pot" for e in got) > 1: continue
            e = {"ab": "ab%d" % CP.HERO_AB[kind][int(r.random() < .3)], "nb": "nb%d" % CP.HERO_NB[kind], "pot": "mp_white" if got and got[-1][1] == "mp_red" or r.random() < .5 and not (got and got[-1][1] == "mp_white") else "mp_red"}.get(k, k); u = box_(e); u = u[2] - u[0] + .12
            if w + u > min(2.6, 2 * half + .12): continue
            got.append((k, e)); w += u
        m = row(o, np.array([nz, -nx]), v, [e[1] for e in got], "中心区店门口", 4.0, .05, 1.7, .12, .2, r, least=2)
        if m: ok = np.vstack([ok, (x, z, nx, nz)]); n += 1
    print("中心区店面", len(BAY), "间，摆了", n, "簇")


def places():
    """中心区小广场、环路长椅、外城空地：一处一处照 compose.py 的几组摆"""
    n = 0
    for i, (x, z, R) in enumerate(CP.PLAZA):      # 朝街的那一边：圆周上离车行道最近的方向（离斑马线远一点）
        c = np.array([x, z]); A = np.arange(0, 2 * pi, pi / 24); U = np.stack([np.cos(A), np.sin(A)], 1); s = [drd[px(z + u[1] * R), px(x + u[0] * R)] + 4 * (dst[px(z + u[1] * R), px(x + u[0] * R)] < 10) for u in U]
        for a in np.argsort(s, kind="stable")[:16]:      # 摆不下就换个方向
            u = -U[a]; o = c + U[a] * (R - .6); t = np.array([u[1], -u[0]]); g0 = [(q, o + t * e + u * d) for q, e, d in CP.PLAZA_SET[i % 3]]
            if sum(all(fits(k, *p, yaw_to(u)) for k in q[:1]) for q, p in g0) >= len(g0) - 1: n += sum(row(p, t, u, q, "中心小广场", d0=0, d1=1.2, gap=.4) for q, p in g0 if dst[px(p[1]), px(p[0])] > CP.MOUTH); break
        else: print("  小广场摆不下", x, z)
    print("中心小广场", n, "件"); m = 0; H = np.array([p[:5] for p in meta["hedges"]], float)
    for i in range(CP.RING_SEATS):
        best = None
        for a in (i + .5) * 2 * pi / CP.RING_SEATS + np.arange(-.20, .201, .02):
            u = np.array([np.cos(a), np.sin(a)]); t = np.array([-u[1], u[0]])
            for R in np.arange(*CP.RING_R, .5):
                q = u * R; e = np.hypot(H[:, 0] - q[0], H[:, 2] - q[1]).min()
                if g[px(q[1]), px(q[0])] not in (0, 2) or dst[px(q[1]), px(q[0])] < 9 or not all(fits("bench", *(q + t * o), yaw_to(-u), -u, 2.0) for o in (-1.6, 1.6)): continue
                w = abs(e - 1.6) + (0 if drd[px(q[1]), px(q[0])] > 2.2 else 3) + abs(a - (i + .5) * 2 * pi / CP.RING_SEATS) * 4
                if best is None or w < best[0]: best = (w, q, u, t)
        if best is None: print("  环路长椅没地方", i); continue
        _, q, u, t = best; m += 1; row(q, t, -u, ("bench", "fbox", "bench") if i % 3 == 0 else (("bench", "bins", "bench") if i % 3 == 1 else ("bench", "bench")), "环路长椅", 1.6, 0, .5, gap=.5)
    poly(OB, np.array([[600., -520.], [840., -520.], [840., -497.75], [600., -497.75]]), 1); print("环路长椅", m, "处；竹下通南口", sum(row((x, -497.5), (1, 0), (0, 1), q, "分区外沿", 2.75, 0, .3) for x, q in CP.TAKE_S), "件"); lots()


def lots():
    """空地（一整块 50 米见方没盖楼的）：只在朝街两条边上摆，当中是打架的地方；没有怪点的四块做成街边小园"""
    A = ((g == 0) & (bid == 0)).astype(np.uint8); M = cv2.morphologyEx(A, cv2.MORPH_OPEN, np.ones((24, 24), np.uint8)); Y, X = np.ogrid[-1023.5:1024, -1023.5:1024]; M[np.hypot(X, Y) < 345] = 0; M[:84] = M[-84:] = 0; M[:, :84] = M[:, -84:] = 0
    for a, b, c, d in [*CP.RECT.values(), (-120, 244, 120, 600)]: M[b + 1024:d + 1024, a + 1024:c + 1024] = 0
    for a, b in roads.POCK: cv2.circle(M, (int(a + 1024), int(b + 1024)), 72, 0, -1)
    k, _, s, _ = cv2.connectedComponentsWithStats(M); C_ = np.array([q for q in SHUT if q[2] == CP.CAMP]); n = [0, 0, 0]
    for x, z, w, h, _ in s[1:]:
        x0, z0 = x - 1024, z - 1024
        if min(w, h) < 36: continue
        side = [(np.array([x0 + w / 2, z0]), np.array([1., 0]), np.array([0., 1]), w), (np.array([x0 + w / 2, z0 + h]), np.array([-1., 0]), np.array([0., -1]), w), (np.array([x0, z0 + h / 2]), np.array([0., -1]), np.array([1., 0]), h), (np.array([x0 + w, z0 + h / 2]), np.array([0., 1]), np.array([-1., 0]), h)]; dr = [np.median([drd[px(p[1] - i_[1] * 1.5 + t[1] * e), px(p[0] - i_[0] * 1.5 + t[0] * e)] for e in np.arange(-l * .4, l * .4, 2)]) for p, t, i_, l in side]; o = np.argsort(dr, kind="stable")[:2]; r = seed_(17, x0, z0); camp = ((C_[:, 0] > x0) & (C_[:, 0] < x0 + w) & (C_[:, 1] > z0) & (C_[:, 1] < z0 + h)).any(); n[0] += 1
        if not camp:
            p, t, i_, l = side[o[0]]; sg = r.choice([-1, 1]); n[1] += 1; n[2] += sum(row(p + t * e * sg + i_ * d, t, i_, q, "街边小园", d0=0, d1=1.2, gap=.35, face=-i_ if d < 3 else None) for q, e, d in CP.GARDEN); continue
        S_ = CP.LOT_SET if r.random() < .5 else CP.LOT_ALT; f = r.random() < .5
        for i, (q, u, d) in enumerate(S_):
            p, t, i_, l = side[o[i // 2]]
            if dr[o[i // 2]] > 16: continue
            for e in (0, .06, -.06, .12, -.12, .18):      # 离怪点近就沿边挪一挪
                c = p + t * l * ((u if not f else 1 - u) - .5 + e) + i_ * d
                if all(not shut(*(c + t * a), "vending") for a in (-2, 0, 2)): n[2] += row(c, t, i_, q, "空地边", d0=0, d1=CP.LOT_BAND - d - .4, gap=.35, face=-i_); break
    print("空地", n[0], "块（街边小园", n[1], "）摆了", n[2], "件")


def strings():
    """横跨窄街的彩旗 / 灯笼串：两边都有楼、够高才挂"""
    m = 0
    for k in range(-7, 8, 2):
        for ax in (0, 1):
            for a in np.arange(-930, 930, 17.0):
                c = k * 120.0; x, z = (a, c) if ax == 0 else (c, a)
                if np.hypot(x, z) < 290 or out(x, z) or abs(((a + 60) % 120) - 60) < 26 or (int((a + 960) // 120) * 7 + k * 3 + ax) % 5 >= CP.STRING: continue
                step_ = int((a + 930) // 17) % 3
                e = []
                for s in (1, -1):
                    for o in np.arange(9, 22, .5):
                        qx, qz = (x, z + s * o) if ax == 0 else (x + s * o, z); b = bid[px(qz), px(qx)]
                        if b: e.append((o, float(top[b]) if b < nb else 0)); break
                y = float(ch(x, z)); kd = "lstr" if np.hypot(x - CP.LANTERN[0], z - CP.LANTERN[1]) < CP.LANTERN[2] else CP.pick(CP.SKY, x, z, seed_(18, x, z))
                if kd and not (kd == "lstr" and step_ == 0) and len(e) == 2 and min(e[0][1], e[1][1]) > y + 9: w = e[0][0] + e[1][0]; o = (e[0][0] - e[1][0]) / 2; add(kd, x + (o if ax else 0), y + 7.6, z + (0 if ax else o), 0 if ax else pi / 2, 1, 1, 0, w / 13.0); m += 1
    print("跨街彩旗 / 灯笼", m)


def petals():
    for t in meta["trees"]:
        if rng.random() < .45 and max(abs(t[0]), abs(t[2])) < 950 and not out(t[0], t[2]): x, z = t[0] + rng.uniform(-1.4, 1.4), t[2] + rng.uniform(-1.4, 1.4); add("petal" if rng.random() < .6 else "leaf", x, float(ch(x, z)) + .03, z, rng.uniform(0, 6), rng.uniform(.8, 1.3))


def seaside():
    """海边、镇子、步道、码头"""
    sol = np.zeros((4096, 4096), np.uint8)      # 1 米栅格：实心盒占地（胀 0.4 米）
    for x, z, ux, uz, hl, hw, a, b, c in CO.S:
        if b < CO.h(x, z) + .25 or c > CO.h(x, z) + 2.2: continue
        u = np.array([ux, uz]); w = np.array([-uz, ux]); q = np.array([[x, z] + u * (hl + .4) * i + w * (hw + .4) * j for i, j in ((1, 1), (1, -1), (-1, -1), (-1, 1))]); cv2.fillPoly(sol, [np.round((q + 2048) * 16).astype(np.int32)], 1, 8, 4)
    rd = np.zeros_like(sol); R_ = CO.head["roads"]
    for k in R_: p = CO.block("road." + k, "<f4").reshape(-1, 3); cv2.polylines(rd, [np.round((p[:, [0, 2]] + 2048) * 16).astype(np.int32)], False, 1, int(round(R_[k]["w"] + 1)), 8, 4)
    p = CO.block("road.rail", "<f4").reshape(-1, 3); cv2.polylines(rd, [np.round((p[:, [0, 2]] + 2048) * 16).astype(np.int32)], False, 2, 7, 8, 4); X_, Z_ = np.meshgrid(np.arange(4096) - 2047.5, np.arange(4096) - 2047.5); h = cv2.resize(CO.H[:2048, :2048], (4096, 4096), interpolation=cv2.INTER_LINEAR); gy, gx = np.gradient(h); sl = np.hypot(gx, gy); z4 = cv2.resize(CO.zone, (4096, 4096), interpolation=cv2.INTER_LINEAR); o_ = (np.abs(X_) > 961) | (np.abs(Z_) > 961)
    for k, v in CO.head["inst"].items():
        if k[:4] in ("palm", "bena", "lamp", "lant", "pars", "para", "vend", "boat", "plan", "epol", "saku", "tree", "rock", "phon", "benc"):
            B = CO.block("i." + k, "<f4").reshape(-1, 16); r = {"para": 1.5, "rock": 2.2, "boat": 2.6, "plan": 1.1, "benc": 1.1}.get(k[:4], .6); [take(a, b, r) for a, b in B[:, [3, 11]]]
    def ok(x, z, r=0): i, j = int(x + 2048), int(z + 2048); k = int(np.ceil(r)); w = np.s_[max(j - k, 0):j + k + 1, max(i - k, 0):i + k + 1]; return not sol[w].any() and not rd[w].any() and sl[j, i] < .25
    def sp(k, x, z, yaw, r, sc=1.0, dy=.0, rr=None):
        if not (ok(x, z, r if rr is None else rr) and free(x, z, r)): return False
        take(x, z, r); add(k, x, float(CO.h(x, z)) + dy, z, yaw, sc); return True
    beach = lambda x, z: float(CO.z(x, z, 0)) > .75 and CO.h(x, z) > 2.75 and o_[int(z + 2048), int(x + 2048)]
    for x, z in ((-330, 1152), (40, 1150), (520, 1150)): (beach(x, z) and sp("vnet", x, z, pi / 2, 7.5))
    for x in np.arange(-860, 900, 170.0): z = 1163.0; (beach(x, z) and sp("guard", x, z, 0, 1.4))
    n = 0
    for _ in range(2600):
        x, z = rng.uniform(-930, 930), rng.uniform(1128, 1172)
        if not beach(x, z): continue
        r = rng.random(); k, rad = (("towel", 1.5) if r < .5 else (("ball", .5) if r < .6 else (("surf%d" % rng.integers(2), .8) if r < .72 else (("castle", .9) if r < .80 else (POT2[rng.integers(len(POT2))], .5)))))
        n += sp(k, x, z, rng.uniform(-.6, .6) if k[0] == "t" else rng.uniform(0, 6), rad)
        if n > 330: break
    print("沙滩小件", n); m = 0
    for x, z, ux, uz, hl, hw, a, b, c in CO.S:      # 房子四周：晾衣竿、盆栽、单车、空调外机
        if not (3 < hl < 8 and 3 < hw < 8) or b - CO.h(x, z) < 3 or not (-1100 < x < 1400) or not (970 < z < 1150 or x > 975): continue
        u = np.array([ux, uz]); w = np.array([-uz, ux])
        for e, f, A, B in ((w, u, hw, hl), (-w, u, hw, hl), (u, w, hl, hw), (-u, w, hl, hw)):
            for s in np.arange(-B + 1, B - .5, 2.4):
                q = np.array([x, z]) + e * (A + .75) + f * (s + rng.uniform(-.4, .4)); r = rng.random()
                if r < .22: m += sp(POT[rng.integers(len(POT))], *q, yaw_to(e), .35, rng.uniform(.9, 1.3), rr=0)
                elif r < .28: m += sp("acf", *q, yaw_to(e), .6, rr=0)
                elif r < .34: m += sp("bike", *(q + e * .3), yaw_to(f), .9, rr=0)
                elif r < .38: m += sp("wash", *(q + e * .6), yaw_to(e), 1.6, rr=1)
                elif r < .41: m += sp("moto", *(q + e * .4), yaw_to(f), .8, rr=0)
                elif r < .43: m += sp("ab3", *(q + e * .5), yaw_to(e), .5, rr=0)
                elif r < .45: m += sp("nb7", *(q + e * .4), yaw_to(e), .5, rr=0)
    for x, z in ((-266, 1037.3), (-26, 1037.3), (214, 1037.3), (454, 1037.3)): m += sp("post", x, z, 0, .4)      # CU-01：海边小镇第二条横巷放宽到 8 米（中心 z 1032.4），邮筒在巷北沿
    print("房前屋后", m)
    for x, z, yw in ((1050, 372, -pi / 2), (1049, 560, -pi / 2), (1050, 120, -pi / 2), (1050, -150, -pi / 2), (1049, 760, -pi / 2)): sp("truck", x, z, yw - pi / 2, 3.0); [sp("cafe", x - 5 + rng.uniform(-.5, .5), z + o, 0, 1.4) for o in (-3.5, 0, 3.5)]; sp("nb7", x - 2.5, z - 3.6, pi / 2, .5); sp("ab3", x - 2.6, z + 3.4, -pi / 2, .6)
    for z in np.arange(-560, 880, 11.0):
        x = 1056.6 + rng.uniform(-.4, .4); r = rng.random()
        if r < .16: sp("bikes", x - .6, z, pi / 2, 1.4)
        elif r < .30: sp("fbox", x, z, pi / 2, 1.3)
        elif r < .36: sp("bins", x, z, -pi / 2, 1.0)
        elif r < .44: sp("nb%d" % rng.integers(8), x, z, pi / 2, .5)
    for _ in range(260):      # 码头、渔港
        x, z = rng.uniform(1062, 1240), rng.uniform(-520, 840)
        if float(CO.z(x, z, 2)) > .6 and CO.h(x, z) > 3.5: sp(rng.choice(["fish", "crate", "fish", "bins"]), x, z, rng.uniform(0, 6), 1.2)
    def band(c, t, v, kinds, tag, face=None):      # 海岸上的一排（占地查 ok + free）
        o, got = -sum(box_(k)[2] - box_(k)[0] + .3 for k in kinds) / 2, []
        for k in kinds:
            w = box_(k)[2] - box_(k)[0]; q = np.array(c) + np.array(t) * (o + w / 2); o += w + .3; rr = max(.5, w / 2 - .2)
            if shut(*q, k) or not ok(*q, rr) or not free(*q, rr): return 0
            got.append((k, q, rr))
        for k, q, rr in got: take(*q, rr); add(k, q[0], float(CO.h(*q)), q[1], yaw_to(face if face is not None else v)); NEW.append((tag, base(k), *q, yaw_to(face if face is not None else v), yaw_to(v))); LOG.setdefault(tag, {}); LOG[tag][base(k)] = LOG[tag].get(base(k), 0) + 1
        return len(got)
    for i, (x, z) in enumerate(CP.CORNER):      # 浜町歇脚角：巷子边沟外头，8 米巷子不占
        for e in sorted(np.arange(-46, 47, 2.0), key=abs):
            if any(band((x + e, z + s * d), (1, 0), (0, -s), CP.CORNER_SET[:: 1 if i % 2 else -1], "浜町歇脚角") for s in (1, -1) for d in (4.9, 5.4, 6.0, 6.8)): break
        else: print("  歇脚角没地方", x, z)
    for i, (x, z) in enumerate(CP.DECK):      # 湾岸高架底下的荫凉步道：桥墩之间一处一处，中间过得去人
        m = 0
        for q, e, f in zip(CP.DECK_SET, (-9, 9, -3.5, 3.5, 17, 0), (0, 0, 2.2, 2.2, 0, -2.6)):
            for o in sorted(np.arange(-24, 25, 1.5), key=abs):
                for a in (0, 1.5, -1.5, 3, -3, 5, -5):
                    c = (x + f + a, z + e * (1 if i % 2 else -1) + o)
                    if abs(c[1] + 240) < 20 or np.hypot(c[0] - 1032, c[1] - 120) < 14: continue
                    if band(c, (0, 1), (-1, 0) if i % 2 else (1, 0), q, "高架底下"): m += 1; break
                else: continue
                break
        print("  高架底下", x, z, m, "组")
    for x in np.arange(-860, 900, 46.0): add("buoy", x + rng.uniform(-6, 6), 2.0, 1262 + rng.uniform(-5, 5), 0, 1.3)
    return sol, rd, sl, z4, o_, h


def isle(big):
    """CU-01 海湾新城：人行道 / 广场 / 公园草地 / 海堤步道能走（岛面 y = 6.15 是实心盒，海岸地形查不到）；楼、树池、设施（实心盒）挖掉；斑马线连过街"""
    f = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../city_up/out/island.npz")
    if not os.path.exists(f): print("没有海湾新城布置（island.npz），岛上不放人"); return None, None
    D = np.load(f); M = D["M"]; X0, Z0, X1, Z1, CELL, Y, YC = [float(v) for v in D["rect"]]; WALK, ROAD, GRASSZ, PLAZA, PROM, MEDIAN = [int(v) for v in D["cls"]]
    m = np.isin(M, (WALK, PLAZA, PROM, GRASSZ)).astype(np.uint8); k = int(CELL); m = np.kron(m, np.ones((k, k), np.uint8)); i0, j0 = int(round(X0)) + 2048, int(round(Z0)) + 2048; w = np.zeros((4096, 4096), np.uint8); w[j0:j0 + m.shape[0], i0:i0 + m.shape[1]] = m
    zw = np.zeros((4096, 4096), np.uint8); rw = np.zeros((4096, 4096), np.uint8); r = np.kron((M == ROAD).astype(np.uint8), np.ones((k, k), np.uint8)); rw[j0:j0 + r.shape[0], i0:i0 + r.shape[1]] = r
    for x0, z0, x1, z1 in D["zebra"]: cv2.line(zw, (int(x0 + 2048), int(z0 + 2048)), (int(x1 + 2048), int(z1 + 2048)), 1, 4)
    sol = np.zeros((4096, 4096), np.uint8); n = 0
    for x, z, ux, uz, hl, hw, ya, yb, yc in D["S9"]:
        if max(ya, yb) < Y + .4 or yc > Y + 2.2: continue
        u = np.array([ux, uz]); v = np.array([-uz, ux]); q = np.array([[x, z] + u * (hl + .4) * a + v * (hw + .4) * b for a, b in ((1, 1), (1, -1), (-1, -1), (-1, 1))]); cv2.fillPoly(sol, [np.round((q + 2048 - .5) * 16).astype(np.int32)], 1, 8, 4); n += 1      # 1 米格 i 管 [i, i+1)：像素中心在 i + 0.5
    w[sol > 0] = 0; big[j0:j0 + m.shape[0], i0:i0 + m.shape[1]] = w[j0:j0 + m.shape[0], i0:i0 + m.shape[1]]
    print("海湾新城能走 %d 平方米（挖掉实心盒 %d 个），斑马线 %d 条" % (int(w.sum()), n, len(D["zebra"]))); return zw, rw


def mouths(D):
    """每条斑马线两头的人行道上各定一个路网点 [行, 列, 第几条]，正对着短桩之间的空当：26 米宽的大街光靠撒点，有三分之一连不上过街的线"""
    im = np.zeros((2048, 2048), np.uint8); q = np.array(meta["stripes"], float); [cv2.circle(im, (px(a), px(b)), 2, 1, -1) for a, b in q[:, [0, 2]]]; _, lab = cv2.connectedComponents(im); of = lab[[px(b) for b in q[:, 2]], [px(a) for a in q[:, 0]]]; o = []
    def end(c, d):
        """从斑马线头上往外走，第一个宽敞的格子；路上（出了车行道以后）有东西挡着就不算"""
        for t in np.arange(0, 7.1, .5):
            i, j = int(c[0] + d[0] * t + 2048), int(c[1] + d[1] * t + 2048)
            if D[j, i] > 1.35: return j, i
            if D[j, i] <= .7 and not road[j - 1024, i - 1024]: return None
    for k in np.unique(of):
        s = q[of == k]; d = np.array([np.sin(s[0, 3]), np.cos(s[0, 3])]); p = s[:, [0, 2]]; c = p.mean(0); e = np.abs((p - c) @ d).max(); got = []
        if np.abs(c).max() > 1000: continue
        for w in (0, .6, -.6, 1.2, -1.2, 1.8, -1.8, 2.4, -2.4):
            u = c + np.array([d[1], -d[0]]) * w; g_ = [end(u + d * sg * e, d * sg) for sg in (1, -1)]
            if len([v for v in g_ if v]) > len(got): got = [v for v in g_ if v]
            if len(got) == 2: break
        o += [(*v, int(k)) for v in got]
    return np.array(o, int).reshape(-1, 3)


def join(N, E, H, D, far=24.0):
    """撒点隔得远，窄路上常断开：两片互不相通、直线过去没东西挡的，24 米以内从近到远补一条线"""
    up = list(range(len(N))); c = []; n = 0
    def top_(a):
        while up[a] != a: up[a] = up[up[a]]; a = up[a]
        return a
    for q, e in enumerate(E):
        for w in e: up[top_(q)] = top_(w)
    for q, (x, z) in enumerate(N):
        for a in range(int((x - far) // 16), int((x + far) // 16) + 1):
            for b in range(int((z - far) // 16), int((z + far) // 16) + 1): c += [(float(np.hypot(*(N[w] - N[q]))), q, w) for w in H.get((a, b), ()) if w > q and top_(q) != top_(w)]
    for d, q, w in sorted(c):
        if d > far: break
        if top_(q) == top_(w): continue
        p = (N[q] + (N[w] - N[q]) * np.linspace(0, 1, int(d / .2) + 2)[:, None] + 2048).astype(int)
        if (D[p[:, 1], p[:, 0]] > .7).all(): E[q][w] = E[w][q] = 0; up[top_(q)] = top_(w); n += 1
    s = np.bincount([top_(q) for q in range(len(N))]); print("断开的路网补了", n, "条线；还有", int((s > 0).sum()), "片，最大的", np.sort(s)[::-1][:5].tolist())


def nav(sea):
    """行人路网：能走的地方（离墙 / 路沿有点距离）撒点、连线；斑马线另连一批过街的线"""
    sol, rd, sl, z4, o_, hh = sea; W = (((g == 0) | (g == 2)) & (bid == 0)).astype(np.uint8); big = np.zeros((4096, 4096), np.uint8); big[1024:3072, 1024:3072] = W; big[o_] = 0; pave = o_ & (z4[..., 2] > .6) & (rd == 0) & (sol == 0) & (sl < .30) & (hh > 3); sand = o_ & (z4[..., 0] > .7) & (sol == 0) & (sl < .2) & (hh > 2.7); big[pave] = 1; big[sand & (big == 0)] = 1
    CP.walkable(big)      # 三个分区：参道、主街、广场、坡道能走（compose.py 的 PATH / HOLE）
    zw, rw = isle(big)
    Y_, X_ = np.ogrid[:4096, :4096]
    for a, b in roads.POCK: big[np.hypot(X_ - a - 2048, Y_ - b - 2048) < 66] = 0
    for a, b, c, d in CP.LOW: big[b + 2048:d + 2048, a + 2048:c + 2048] = 0      # 头顶太低
    for x, z, ux, uz, r in CP.piers(meta["elevated"], ch): cv2.fillPoly(big, [np.round((np.array([[x + ux * a * 1.6 - uz * b * r, z + uz * a * 1.6 + ux * b * r] for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]) + 2047.5) * 16).astype(np.int32)], 0, 8, 4)      # 高架桥墩
    for k in inst:
        if k[:2] in ("pe", "le", "ho", "ar", "bl", "ac", "aw", "bu", "ls") and k not in ("acf", "bus"): continue
        for q in inst[k]: big[int(q[2] + 2048), int(q[0] + 2048)] = 0
    rg = np.random.default_rng(4); big0 = big.copy(); SP = spots.early(big, inst, rg, [q for v in CP.SPOT.values() for q in v], CP.CALM); D = cv2.distanceTransform(big, cv2.DIST_L2, 5); cand = np.argwhere(D > 1.35); score = np.minimum(D[cand[:, 0], cand[:, 1]], 2.6) + rg.uniform(0, .5, len(cand)); mo = mouths(D); q = np.floor(CP.line() + 2048).astype(int)[:, ::-1]; q = q[D[q[:, 0], q[:, 1]] > .7]; mo = np.concatenate([mo, np.c_[q, np.full(len(q), -1)]]); old = spots.KEEP["p"]; cand = np.concatenate([mo[:, :2], old[D[old[:, 0], old[:, 1]] > 1.35], cand[np.argsort(-score)]]); N_ = []; zn = []; of = []      # of：过街的点（排在最前面）各管哪几条斑马线
    cov = np.zeros((4096, 4096), bool); r0, r1 = 7, 13; off = {r: np.array([(a, b) for a in range(-r, r + 1) for b in range(-r, r + 1) if a * a + b * b <= r * r]) for r in (r0, 10, r1)}
    for n_, (j, i) in enumerate(cand):
        if n_ < len(mo):      # 过街的点都留着（路口角上两条斑马线的头挨得近，2 米以内才并成一个），别的点隔 7 米以上
            d = [(a - i + 2047.5) ** 2 + (b - j + 2047.5) ** 2 for a, b in N_]
            if mo[n_, 2] < 0:      # 窄人行道上手点的：3 米以内有点了就不加
                if d and min(d) < 9: continue
                of.append(set())
            elif d and min(d) < 4: of[int(np.argmin(d))].add(mo[n_, 2]); continue
            else: of.append({mo[n_, 2]})
        elif cov[j, i]: continue
        x, z = i - 2047.5, j - 2047.5; s = bool(sand[j, i]); r = r1 if s else (10 if D[j, i] > 5 else r0); N_.append((x, z)); zn.append(2 if s else (1 if o_[j, i] else 0)); o = off[r] + (j, i); o = o[(o >= 0).all(1) & (o < 4096).all(1)]; cov[o[:, 0], o[:, 1]] = True
    N_ = np.array(N_); zn = np.array(zn); print("路网点", len(N_), "城 / 海边 / 沙滩", np.bincount(zn)); H2 = {}
    for q, (x, z) in enumerate(N_): H2.setdefault((int(x // 16), int(z // 16)), []).append(q)
    S = np.zeros_like(big); S[1024:3072, 1024:3072] = cv2.dilate(st, np.ones((3, 3), np.uint8)); rdc = np.zeros_like(big); rdc[1024:3072, 1024:3072] = road
    if zw is not None: S |= cv2.dilate(zw, np.ones((3, 3), np.uint8)); rdc |= rw      # 岛上的斑马线 / 车行道，同样连过街
    E = [{} for _ in N_]; nc = 0; near = cv2.distanceTransform(1 - S, cv2.DIST_L2, 5)
    for q, (x, z) in enumerate(N_):
        cr = near[int(z + 2048), int(x + 2048)] < 9; R_ = 34 if cr else 17.5; cx, cz = int(x // 16), int(z // 16); k = int(np.ceil(R_ / 16))
        for a in range(cx - k, cx + k + 1):
            for b in range(cz - k, cz + k + 1):
                for w in H2.get((a, b), ()):
                    if w <= q: continue
                    d = np.hypot(*(N_[w] - N_[q])); lim = 17.5 if max(zn[q], zn[w]) == 2 else 13.5
                    if d > R_ or d < 1: continue
                    u = np.linspace(0, 1, int(d / .2) + 2)[:, None]; p = N_[q] + (N_[w] - N_[q]) * u + 2048; i, j = p[:, 0].astype(int), p[:, 1].astype(int); ok = (D[j, i] > .7)
                    if ok.all():
                        if d <= lim: E[q][w] = E[w][q] = 0
                        continue
                    bad = ~ok
                    if (w >= len(of) or not of[q] & of[w]) and np.hypot(*N_[q]) > 330 and max(np.abs(N_[q]).max(), np.abs(N_[w]).max()) < 960: continue      # 外城一条斑马线只连正对着的那一对，不然满街都是过马路的
                    if not cr or d < 9 or (bad & (S[j, i] == 0) & (near[j, i] > 1.5)).any() or not rdc[j[bad], i[bad]].mean() > .6: continue
                    v = N_[w] - N_[q]; kd = 3 if np.hypot(*N_[q]) < 62 else (1 if abs(v[0]) > abs(v[1]) else 2); E[q][w] = E[w][q] = kd; nc += 1
    join(N_, E, H2, D)
    deg = np.array([len(e) for e in E]); print("连线", deg.sum() // 2, "过街", nc, "孤点", int((deg == 0).sum())); start = [0]; to = []; kd = []
    for q in range(len(N_)): it = sorted(E[q].items(), key=lambda t: np.hypot(*(N_[t[0]] - N_[q])))[:8]; it += [t for t in E[q].items() if t[1] and t not in it]; to += [t[0] for t in it]; kd += [t[1] for t in it]; start.append(len(to))
    put("nav.p", N_, "<f4"); put("nav.zone", zn, "u1"); put("nav.start", start, "<i4"); put("nav.to", to, "<i4"); put("nav.kind", kd, "u1"); im = np.full((1200, 1200, 3), 245, np.uint8); T = lambda p, c, s: tuple(int(v) for v in ((np.asarray(p) - c) * s + 600))
    for q in range(len(N_)):
        for w, k in E[q].items(): cv2.line(im, T(N_[q], 0, 2.4), T(N_[w], 0, 2.4), (200, 90, 40) if not k else (40, 40, 230), 1)
    fb = np.full((4096, 4096), 99, np.float32); fb[1024:3072, 1024:3072] = dbd; sh = np.zeros((4096, 4096), bool); sh[1024:3072, 1024:3072] = g == 2; [sh.__setitem__((slice(b + 2048, d + 2048), slice(a + 2048, c + 2048)), False) for a, b, c, d in CP.STEP]; V_ = [(q[0], q[2], q[3]) for k in ("vending", "vending2") for q in inst.get(k, [])]
    R = spots.late(SP, big0, big, N_, zn, E, inst, V_, fb, sh, hh, pave, sand, seats(), rg, CP.CALM); put("spots", np.round(R, 3), "<f4"); col = [(0, 160, 0), (0, 200, 255), (200, 0, 200), (255, 160, 0), (255, 0, 0), (0, 0, 0), (0, 90, 160), (0, 120, 255), (90, 0, 90)]
    for q in R: cv2.circle(im, T((q[0], q[2]), 0, 2.4), 2, col[int(q[4])], -1)
    cv2.imencode(".jpg", im)[1].tofile(ROOT + "/_shots/preview/_cl_nav.jpg")


def seats():
    o = []      # 坐着的人：长椅、公交站、咖啡座；[x, y 坐面, z, 朝向, 0 城 1 海]
    for q in inst.get("cafe", []): [o.append((q[0] + np.cos(q[3]) * s * .72, q[1] + .42, q[2] - np.sin(q[3]) * s * .72, q[3] - s * pi / 2, float(abs(q[0]) > 960 or abs(q[2]) > 960))) for s in (1, -1)]
    for q in inst.get("bus", []): o.append((q[0] + np.cos(q[3]) * -.6 + np.sin(q[3]) * -.2, q[1] + .48, q[2] - np.sin(q[3]) * -.6 + np.cos(q[3]) * -.2, q[3], 0))
    for x, z, a in [(q[0], q[2], q[3]) for q in inst.get("bench", [])] + CP.BENCH: y = [q[1] for q in inst.get("bench", []) if q[0] == x and q[2] == z]; [o.append((x + np.cos(a) * s + np.sin(a) * .05, (y[0] if y else float(ch(x, z)) + .06) + .47, z - np.sin(a) * s + np.cos(a) * .05, a, float(abs(x) > 960 or abs(z) > 960))) for s in (-.5, .45)]
    B = CO.block("i.bench", "<f4").reshape(-1, 16)
    for m in B: yw = float(np.arctan2(m[2], m[0])); [o.append((m[3] + np.cos(yw) * s + np.sin(yw) * .05, m[7] + .47, m[11] - np.sin(yw) * s + np.cos(yw) * .05, yw, 1)) for s in (-.5, .45)]
    print("座位", len(o)); return o


def siglamps():
    """红绿灯的灯芯：盖在原来画死的灯上。一盏路灯杆一份，COLOR.r = 第几颗灯"""
    g_ = G(); c = lambda k: np.array([k / 8.0, 0, 0, 1.0])
    for k, (x, y, z, r) in enumerate(((-.4, 5.9, 3.50, .15), (0, 5.9, 3.50, .15), (.4, 5.9, 3.50, .15), (0, 3.3, .47, .14), (0, 2.9, .47, .14))): g_.box((x, y - r - .03, z - .02), (r * 2 + .07, r * 2 + .07, .012), 0, FLAT, c(7), sides=1); things.disc(g_, (x, y, z), r, V(0, 0, 1), c(k), 12)
    [add("siglamp", *p[:4]) for p in meta["signals"]]; return g_


def folk():
    F = pickle.load(open(ROOT + "/_tasks/city_life/_base/folk.pkl", "rb")); lod = json.load(open(ROOT + "/_tasks/city_life/_base/folk_lod.json")); out_ = {}; row = 0; tot = 0
    for nm, o in F.items():
        nbn = o["fr"].shape[1]; fr = o["fr"]; tex = fr.transpose(0, 1, 2, 3).reshape(len(fr), nbn * 3, 4); rs = np.abs(tex[..., :3]).max() / 512; tex = tex.copy(); tex[..., :3] = np.round(tex[..., :3] / rs) * rs; tex[..., 3] = np.round(tex[..., 3] * 1000) / 1000; put("f.%s.bones" % nm, tex.astype(np.float16), "<f2")      # 每帧一行，每根骨头 3 个像素
        P = np.c_[o["p"], np.ones(len(o["p"]))]; used = []; tri = []
        for q in (0, 1): i = np.array(lod[nm][q]).reshape(-1, 3)[:, ::-1].ravel(); u, inv = np.unique(i, return_inverse=True); j = o["j"][u]; w = o["w"][u]; put("f.%s.pos%d" % (nm, q), o["p"][u], "<f4"); n = o["n"][u]; put("f.%s.nrm%d" % (nm, q), np.round(n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-9) * 64) / 64, "<f4"); put("f.%s.uv%d" % (nm, q), np.round(o["u"][u] * 8192) / 8192, "<f4"); put("f.%s.b%d" % (nm, q), np.stack([j[:, 0] + j[:, 1] * 64.0, np.round(w * 100) / 100], 1), "<f4"); put("f.%s.idx%d" % (nm, q), inv, "<i4"); tri.append(len(i) // 3)
        out_[nm] = {"clips": o["cl"], "bones": nbn, "frames": len(fr), "h": o["hgt"], "where": o["where"], "tri": tri}; tot += tri[0]
    print("角色", len(out_), "近档三角合计", tot); return out_


def lite():
    """手机档用的简模：圆团、圆柱、圆片的分段减半，别的不变；只收省得多的"""
    b0, p0, d0 = G.blob, G.prism, things.disc
    G.blob = lambda s, c, r, lo, hi, seg=8, rings=5, *a, **k: b0(s, c, r, lo, hi, max(4, seg // 2 + 1), max(2, (rings + 1) // 2), *a, **k); G.prism = lambda s, c, n, *a, **k: p0(s, c, 5 if n >= 8 else n, *a, **k); things.disc = lambda g, c, r, n, col, k=14: d0(g, c, r, n, col, max(8, k // 2))
    try: return things.protos()
    finally: G.blob, G.prism, things.disc = b0, p0, d0


CARP = [(.96, .96, .97), (.97, .97, .95), (.93, .94, .96), (.30, .33, .40), (.62, .66, .72), (.92, .36, .34), (.28, .52, .80), (.98, .78, .36), (.46, .76, .72), (.96, .70, .74), (.72, .84, .56), (.98, .93, .84)]
PAL = {"moto": [(.62, .84, .78), (.96, .60, .56), (.98, .84, .52), (.70, .78, .92), (.95, .95, .93)], "awn": [(.94, .34, .34), (.26, .60, .56), (.98, .70, .30), (.34, .52, .84), (.44, .68, .42), (.94, .56, .66)], "towel": [(.98, .50, .50), (.36, .74, .80), (1, .82, .40), (.62, .56, .92), (.50, .80, .58)]}
SET = {"ab": ["a%d" % i for i in range(8)], "nb": ["v%d" % i for i in range(8)], "bl": ["v%d" % i for i in range(8)], "sdir": ["d%d" % i for i in range(4)]}
def pack_tint(c): return (0.0, 0.0) if c is None else (float(round(c[0] * 31) * 32 + round(c[1] * 31)), float(round(c[2] * 31) + 1))
def merge_kinds():
    """同形不同图 / 不同色的并成一种（少画几次）：每份带 [贴图偏移 u, v, 染色 r·g, 染色 b + 1]"""
    R = things.R; res = {}; rg = np.random.default_rng(9)
    for k, rows in inst.items():
        k = str(k); b = k.rstrip("0123456789"); du = dv = 0.0
        if b in SET: q, a = SET[b][int(k[len(b):])], SET[b][0]; du, dv = R[q][0] - R[a][0], R[q][1] - R[a][1]; k = b
        elif k in ("sone", "spark"): q = k[1:]; du, dv = R[q][0] - R["ped"][0], R[q][1] - R["ped"][1]; k = "sped"
        for r in rows: c = PAL[k][rg.integers(len(PAL[k]))] if k in PAL else None; res.setdefault(k, []).append(tuple(r) + (du, dv) + pack_tint(c))
    return res


def low_lanes(pt, ln):
    """贴地的车道段 (起点, 终点)，n×2；高架 / 桥上的（比地面高 2.5 米以上）不算"""
    low = pt[:, 1] - ch(np.clip(pt[:, 0], -1020, 1020), np.clip(pt[:, 2], -1020, 1020)) < 2.5; i = np.concatenate([np.arange(a, a + n - 1) for a, n in ln[:, :2]]); i = i[low[i] & low[i + 1]]; return pt[i][:, [0, 2]], pt[i + 1][:, [0, 2]]


def lane_clear(pt, ln, gap=.5):
    """短桩离车身（车道中线两边各 1.3 米）至少 gap 米：按中线段量到桩的外沿，不够的拿掉"""
    a, b = low_lanes(pt, ln); e = b - a; l2 = (e * e).sum(1) + 1e-9; R = 1.3 + gap + max(box_("boll")[2:]); keep = []
    for q in inst.get("boll", []): p = np.array([q[0], q[2]]); t = np.clip(((p - a) * e).sum(1) / l2, 0, 1); keep.append(np.hypot(*(a + e * t[:, None] - p).T).min() >= R)
    print("短桩离车道太近拿掉", keep.count(False), "根，剩", sum(keep)); inst["boll"] = [q for q, k in zip(inst.get("boll", []), keep) if k]


def lane_near(pt, ln, R=2.3, Z=2.6):
    """lane.near：全城 2048² 的 1 米格位图（小端位序，第 j*2048+i 位，i = floor(x)+1024、j = floor(z)+1024），1 = 格心离地面车道中线（逐段，不是逐点）不到 R 米。
    cl_cars._parked 用它把吸到路沿后仍压着车道的停车拿掉（窄街 / 转弯道贴着路沿；--cl-test「小件压车道」c_gt / c_tune，2026-12-17）。
    R 2.3：自检按 1 米格十字邻格判，最远能判到约 2.2 米；高架 / 桥上的车道（比地面高 2.5 米以上）不算。
    离斑马线白条不到 Z 米的格子也是 1：停着的车不压斑马线"""
    S = 2; img = np.ones((2048 * S, 2048 * S), np.uint8)      # 0 = 车道线（半米一像素），距离变换后在格心附近 2×2 像素里取最小
    for a0, n in ln[:, :2]:
        q = pt[a0:a0 + n]; gy = ch(np.clip(q[:, 0], -1020, 1020), np.clip(q[:, 2], -1020, 1020)); low = (q[:, 1] - gy) < 2.5
        xy = np.round(((q[:, [0, 2]] + 1024) * S - 0.5) * 4).astype(np.int32)        # shift=2：再细 4 倍
        for k in range(n - 1):
            if low[k] and low[k + 1]: cv2.line(img, (int(xy[k, 0]), int(xy[k, 1])), (int(xy[k + 1, 0]), int(xy[k + 1, 1])), 0, 1, cv2.LINE_8, 2)
    d = cv2.distanceTransform(img, cv2.DIST_L2, 5).reshape(2048, S, 2048, S).min(axis=(1, 3)) / S
    zb = np.ones_like(img); [cv2.fillPoly(zb, [np.round(((np.array([[q[0] + np.cos(q[3]) * i * q[5] / 2 + np.sin(q[3]) * j * q[4] / 2, q[2] - np.sin(q[3]) * i * q[5] / 2 + np.cos(q[3]) * j * q[4] / 2] for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]) + 1024) * S - .5) * 16).astype(np.int32)], 0, 8, 4) for q in meta["stripes"]]
    near = (d < R) | (cv2.distanceTransform(zb, cv2.DIST_L2, 5).reshape(2048, S, 2048, S).min(axis=(1, 3)) / S < Z); z_ = np.zeros((2048, 2048), np.uint8); [cv2.circle(z_, (px(r[0]), px(r[2])), 2, 1, -1) for k in ("barr", "cone") for r in inst.get(k, ()) if max(abs(r[0]), abs(r[2])) < 1015]
    for a, b, c, d in CP.STEP: z_[b + 1021:d + 1027, a + 1022:c + 1026] = 1      # 石阶口的路边
    near |= z_ > 0      # 施工锥的格子也算：那儿不停车
    put("lane.near", np.packbits(near.reshape(-1), bitorder="little"), "u1"); print("车道近旁位图：%d 格" % int(near.sum()))


def sizes(P, mi):
    """量每种小件 1.9 米以下占多大地方；hb_retail.bin 有换上去的模型就取两边大的"""
    V = {k: v.weld()[0] for k, v in P.items()} | {k: v["p"] for k, v in mi.items()}; M = {}
    try: _, rd = CP.pack(DATA + "hb_retail.bin"); M = {k: rd("p.%s.pos" % k).reshape(-1, 3) for k in ("fbox", "florist", "vending", "vending2", "gacha", "books", "vinyl", "loaves", "fruit", "counter", "moto", "bikes", "bike", "rail", "mp_red", "mp_white", "mp_blue", "mp_big", "mp_green", "mp_aloe")}
    except (OSError, KeyError): SIZE.update(counter=(-.37, -.22, .37, .22), books=(-.75, -.27, .75, .34), vinyl=(-.75, -.27, .75, .34), loaves=(-.74, -.38, .74, .33))
    for k in {**V, **M}:
        p = M.get(k, V.get(k)); p = p[(p[:, 1] < 1.9) & (p[:, 1] > .02)] if k != "bus" else p
        if len(p): SIZE[k] = (*p[:, [0, 2]].min(0), *p[:, [0, 2]].max(0))


def main():
    global inst
    global POT, POT2, POT_
    import minis; mi = minis.load(); POT = [k for k, v in mi.items() if v["use"] == "pot"]; POT2 = [k for k, v in mi.items() if v["use"] == "beach"]; POT_ = POT + ["mp_red", "mp_white"] * 2; P = things.protos(); small = coprops.small(); P["vending"], P["vending2"], P["bench"] = small["vending"], small["vending2"], small["bench"]
    sizes(P, mi)
    # 压车道格的施工锥 / 路障 / 短桩（HR 加了 boll：路口角尖的短桩离转弯车道太近）在车道建好后拿掉
    spans(); doors(); grid_signs(); SHEL = shelters(); rests(); kerbs(); strings(); core(); walls(); places(); off_guide(); petals(); sea = seaside(); print("编排", LOG); print("合计", {k: len(v) for k, v in sorted(inst.items(), key=lambda q: -len(q[1]))})
    if "--plan" in sys.argv: pickle.dump((inst, NEW, OB, SHEL, SIZE), open(ROOT + "/_tasks/city_life/_base/plan.pkl", "wb")); print("只排位置", round(time.time() - t0), "秒"); return
    nav(sea); P["siglamp"] = siglamps(); inst = merge_kinds(); N = roads.build(); pt, ln, ly = roads.pack(N, True); on = {(int(u) + i, int(v) + j) for u, v in np.floor(pt) for i, j in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1))}; inst.update({k: [r for r in inst[k] if (int(np.floor(r[0])), int(np.floor(r[2]))) not in on] for k in ('cone', 'barr', 'boll') if k in inst}); pt = np.c_[pt[:, 0], np.where(np.isnan(ly), ch(np.clip(pt[:, 0], -1020, 1020), np.clip(pt[:, 1], -1020, 1020)), ly), pt[:, 1]]; put("lane.p", np.round(pt, 3), "<f4"); put("lane.t", ln, "<i4"); print("车道", len(ln)); lane_clear(pt, ln); lane_near(pt, ln); pi_, use = {}, {}
    for k, g_ in P.items():
        A = list(g_.weld())
        if k[:4] == "vend": A[3] = np.where(np.abs(A[3] - 101) < .5, 102, A[3])      # 售货机用海岸那张招牌图
        put_mesh("p." + k, A); pi_[k] = [len(A[5]) // 3, float(np.abs(A[0]).max()), 0]
    LT = {}
    for k, g_ in lite().items():
        n0, A = pi_[k][0] if k in pi_ else 0, list(g_.weld())
        if n0 > 200 and len(A[5]) // 3 < n0 * .7: put_mesh("p." + k + "@", A); LT[k] = (n0, len(A[5]) // 3)
    print("手机简模", LT)
    # glTF 的正面是逆时针、引擎是顺时针：下标倒过来（行人也一样，见 folk()）
    for k, v in mi.items(): put("p.%s.pos" % k, v["p"], "<f4"); put("p.%s.nrm" % k, v["n"], "<f4"); put("p.%s.uv" % k, v["u"], "<f4"); put("p.%s.lay" % k, np.stack([0 * v["u"][:, 0] + 103, 0 * v["u"][:, 0]], 1), "<f4"); put("p.%s.col" % k, np.ones((len(v["p"]), 4)), "<f4"); put("p.%s.idx" % k, v["i"].reshape(-1, 3)[:, ::-1], "<i4"); pi_[k] = [v["i"].size // 3, float(np.abs(v["p"]).max()), 1]
    cars = {}; rides_ = {}; RC = rides.cars(); RP = rides.planes()
    for k, g_ in list(wheels.cars().items()) + list(RC.items()): A = g_.weld(); put_mesh("p." + k, A); cars[k] = [len(A[5]) // 3, round(float(A[0][:, 2].max()), 2)]
    for k, g_ in RP.items(): put_mesh("p." + k, g_.weld())
    RL = json.load(open(ROOT + "/_tasks/city_life/_base/rides_lod.json"))
    for k, v in pickle.load(open(ROOT + "/_tasks/city_life/_base/rides.pkl", "rb")).items():      # 资源库的车 / 战机 / 气球：近、远两档；各换色在图集里的偏移
        for q, e in enumerate(("", "@")):
            i = np.array(RL[k][q], int).reshape(-1, 3)[:, ::-1].ravel(); u, inv = np.unique(i, return_inverse=True); z1 = np.ones(len(u)); put_mesh("p." + k + e, (v["p"][u], v["n"][u], v["u"][u], z1 * 104, np.ones((len(u), 4)), inv))
        if k[0] == "r": cars[k] = [len(RL[k][0]) // 3, round(float(v["p"][:, 2].max()), 2)]
        rides_[k] = v["off"]
    print("车", cars)
    tot = 0
    for k, v in inst.items():
        a = np.array(v, float); key = np.floor(a[:, 0] / CELL).astype(int) + 64 + (np.floor(a[:, 2] / CELL).astype(int) + 64) * 128; o = np.argsort(key, kind="stable"); a, key = a[o], key[o]; c, s = np.cos(a[:, 3]), np.sin(a[:, 3]); z = 0 * c; X1 = a[:, 4] * a[:, 7]; B = np.stack([c * X1, z, s * a[:, 4], a[:, 0], z, a[:, 4], z, a[:, 1], -s * X1, z, c * a[:, 4], a[:, 2], z + 1, z + 1, z + 1, z + 1, a[:, 8], a[:, 9], a[:, 10], a[:, 11]], 1); u, i0 = np.unique(key, return_index=True); put("i." + k, np.round(B, 5), "<f4"); use[k] = [[int(q), int(i), int(n)] for q, i, n in zip(u, i0, np.diff(np.append(i0, len(a))))]; tot += len(a)
        if a[:, 6].any(): put("o." + k, a[:, 6], "<i4")
    print("小件", tot, {k: len(v) for k, v in sorted(inst.items(), key=lambda q: -len(q[1]))}); head = {"cell": CELL, "protos": pi_, "inst": use, "cars": cars, "rides": rides_, "paint": [pack_tint(c) for c in CARP], "shelters": SHEL[0], "guides": SHEL[1], "folk": folk()}; off = 0; idx = []
    for n, b, raw, t in blocks: idx.append([n, off, len(b), raw, t]); off += len(b)
    head["blocks"] = idx; j = json.dumps(head, ensure_ascii=False, default=lambda o: o.item()).encode()
    with open(OUT, "wb") as f: f.write(b"CST1" + struct.pack("<I", len(j)) + j); [f.write(b) for _, b, _, _ in blocks]
    bg = {}
    for n, b, _, _ in blocks: k = n.split(".")[0]; bg[k] = bg.get(k, 0) + len(b)
    print("life.bin %.2f MB" % (os.path.getsize(OUT) / 1e6), {k: round(v / 1e3) for k, v in sorted(bg.items(), key=lambda q: -q[1])}, "用时", round(time.time() - t0), "秒")


if __name__ == "__main__": main()
