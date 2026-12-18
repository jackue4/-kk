"""CL-01 城市生活 · 总烘焙 → content/map_shibuya/data/life.bin（格式同 coast.bin 的 CST1）：
   小件模型 + 摆放（按 64 米格）、车和车道图、行人路网和座位、行人 / 小动物的蒙皮网格和骨骼矩阵表。
   先跑：ground.py、tags.py、folk.py、folk_lod.gd。用法（游戏源码 目录）：python _tasks/city_life/bake_life.py"""
import sys, os, json, gzip, struct, pickle, time
H_ = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [H_, H_ + "/../city_coast"]
import numpy as np, cv2
import grid, roads, things, wheels, rides, spots, props as coprops
from geo import *
ROOT = H_ + "/../.."; DATA = ROOT + "/content/map_shibuya/data/"; blocks = []; pi = np.pi; CELL = 64
HERO = set(json.load(open(H_ + "/../city_hero/hero_bids.json", encoding="utf-8"))["bids"])      # HR 精品楼：立面自己带空调 / 雨篷 / 招牌 / 店面，walls() 不往这些楼的墙上挂、墙脚也不摆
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
tb = open(DATA + "bldg.bin", "rb").read(); nb = struct.unpack("<I", tb[:4])[0]; top = np.array([struct.unpack("<f", tb[8 + 32 * i:12 + 32 * i])[0] for i in range(nb)]); core = np.array([tb[4 + 32 * i + 16] for i in range(nb)])
def ch(x, z):
    """城里的地面高（同 city_data.height）"""
    fx, fz = np.asarray(x, float) + 1023.5, np.asarray(z, float) + 1023.5; i, j = np.floor(fx).astype(int), np.floor(fz).astype(int); a, b = fx - i, fz - j; return (terr[j, i] * (1 - a) + terr[j, i + 1] * a) * (1 - b) + (terr[j + 1, i] * (1 - a) + terr[j + 1, i + 1] * a) * b
px = lambda v: int(np.floor(v)) + 1024
inst = {}; taken = {}
def free(x, z, r):
    for i in range(int((x - r - 2) // 4), int((x + r + 2) // 4) + 1):
        for j in range(int((z - r - 2) // 4), int((z + r + 2) // 4) + 1):
            for a, b, c in taken.get((i, j), ()):
                if (a - x) ** 2 + (b - z) ** 2 < (r + c) ** 2: return False
    return True
def take(x, z, r): taken.setdefault((int(x // 4), int(z // 4)), []).append((x, z, r))
def add(k, x, y, z, yaw=0.0, sc=1.0, tint=1.0, own=0, sx=1.0): inst.setdefault(k, []).append((x, y, z, yaw, sc, tint, own, sx))
def spot(k, x, z, yaw, r, sc=1.0, tint=1.0, pad=.02):
    """落地的：四周没占才放，放了就占住"""
    if not free(x, z, r): return False
    take(x, z, r); add(k, x, float(ch(x, z)) + pad, z, yaw, sc, tint); return True
yaw_to = lambda n: float(np.arctan2(n[0], n[1]))      # 让 +z 朝 n
EX = roads.EXC[:3]; out = lambda x, z, m=2.0: MC[min(max(px(z), 0), 2047), min(max(px(x), 0), 2047)] or any(a - m < x < c + m and b - m < z < d + m for a, b, c, d in EX) or any(np.hypot(x - a, z - b) < 72 for a, b in roads.POCK)
for k, r in (("lamps", .5), ("trees", .9), ("poles", .5), ("signals", .5), ("hedges", 1.6)): [take(p[0], p[2], r) for p in meta[k]]
try:      # HR 路口街具（_tasks/city_hero/street_kit.py：方向牌立柱、公交站）占的地，小件不往那儿摆
    sys.path.insert(0, H_ + "/../city_hero"); import street_kit; SK = street_kit.reserve(); [take(x, z, r) for x, z, r in SK]; print("HR 街具占地", len(SK), "处")
except Exception as e: print("!! HR 街具占地没读到（照旧摆）：", e)
road = (g == 1).astype(np.uint8); st = np.zeros_like(road); [cv2.circle(st, (px(s[0]), px(s[2])), 2, 1, -1) for s in meta["stripes"]]; dst = cv2.distanceTransform(1 - st, cv2.DIST_L2, 5); drd = cv2.distanceTransform(1 - road, cv2.DIST_L2, 5); dbd = cv2.distanceTransform((bid == 0).astype(np.uint8), cv2.DIST_L2, 5)


def kerbs():
    """沿每条路沿走：2.4 米一步，一段一段挑花样（护栏 / 花箱 / 停着的单车 / 牌子 / 邮筒……）"""
    cs, _ = cv2.findContours(road, cv2.RETR_LIST, cv2.CHAIN_APPROX_NONE); m = 0
    for c in cs:
        p = c[:, 0].astype(float) - 1023.5
        if len(p) < 40: continue
        for _ in range(4): p = (np.roll(p, 1, 0) + 2 * p + np.roll(p, -1, 0)) / 4
        s = np.r_[0, np.cumsum(np.hypot(*np.diff(np.vstack([p, p[:1]]), axis=0).T))]; n = int(s[-1] / 2.4); u = np.arange(n) * 2.4; q = np.stack([np.interp(u, s, np.append(p[:, i], p[0, i])) for i in (0, 1)], 1); t = np.roll(q, -1, 0) - np.roll(q, 1, 0); t /= np.hypot(t[:, 0], t[:, 1])[:, None] + 1e-9; nn = np.stack([t[:, 1], -t[:, 0]], 1); run = 0; kind = "rail"
        for i in range(n):
            x, z = q[i]; v = nn[i]
            if max(abs(x), abs(z)) > 944 or out(x, z): run = 0; continue
            if road[px(z + v[1] * 2), px(x + v[0] * 2)]: v = -v
            a, b = x + v[0] * 1.6, z + v[1] * 1.6; w = g[px(b), px(a)]; d = dst[px(z), px(x)]
            if w not in (0, 2) or bid[px(b), px(a)] or np.hypot(*(q[(i + 1) % n] - q[i - 1])) < 4.3: run = 0; continue
            yn, yr = yaw_to(v), yaw_to(-v); bx, bz = x + v[0] * .95, z + v[1] * .95; m += 1
            if d < 4.2:
                run = 0
                if 1.2 < d: spot("boll", bx, bz, 0, .3)
                continue
            if run <= 0: kind = rng.choice(["rail", "fbox", "bikes", "moto", "sign", "ubox", "gap", "works", "bins", "post"], p=[.46, .12, .08, .04, .09, .04, .10, .015, .035, .02]); run = int(rng.integers(4, 10)) if kind == "rail" else (int(rng.integers(3, 6)) if kind in ("fbox", "gap", "works") else 2); st_ = run
            if np.hypot(x - HERO_C[0], z - HERO_C[1]) < HERO_R: kind = "rail"      # HR：随机数照抽（后面的摆放不跟着变），路口这圈改成护栏
            run -= 1; near = np.hypot(x, z) < 60
            if kind == "rail": (spot if free(bx, bz, .3) else (lambda *a_, **k_: 0))("rail", bx, bz, yn, .25)
            elif kind == "fbox" and (st_ - run) % 2 and not near: spot("fbox", bx + v[0] * .3, bz + v[1] * .3, yn, 1.2, tint=rng.uniform(.94, 1.04))
            elif kind == "bikes" and run == 1: spot("bikes", bx + v[0] * .7, bz + v[1] * .7, yr, 1.2)
            elif kind == "moto" and run == 1: [spot("moto", bx + v[0] * .5 + t[i, 0] * o, bz + v[1] * .5 + t[i, 1] * o, yr + .25, .5) for o in (-.8, .2)]
            elif kind == "sign" and run == 1: spot(rng.choice(["hyd", "snop", "sped", "sone", "spark"]), bx, bz, yaw_to(t[i] * rng.choice([-1, 1])), .4)
            elif kind == "ubox" and run == 1: spot("ubox", bx + v[0] * .2, bz + v[1] * .2, yn, .7)
            elif kind == "bins" and run == 1: spot("bins", bx + v[0] * .2, bz + v[1] * .2, yn, 1.0)
            elif kind == "post" and run == 1: spot("post", bx, bz, yn, .4)
            elif kind == "works" and not near: [spot("barr" if (st_ - run) % 2 else "cone", x - v[0] * 1.0 + t[i, 0] * o, z - v[1] * 1.0 + t[i, 1] * o, yr, .5) for o in (0,)]
    print("路沿步数", m)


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


def walls():
    """临街的墙：挂牌、空调、雨篷、门口的立牌 / 竖旗 / 咖啡座 / 花店水果摊 / 扭蛋机 / 盆栽……（外城的楼是一米一格的方盒子，墙面位置是准的）"""
    n = 0
    for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        nb_ = np.roll(bid, (-dz, -dx), (0, 1)); e = (bid > 0) & (nb_ == 0); jj, ii = np.where(e); key = ii if dx else jj; along = jj if dx else ii; o = np.lexsort((along, key)); ii, jj = ii[o], jj[o]; key, along = key[o], along[o]; b = bid[jj, ii]; cut = np.flatnonzero((np.diff(key) != 0) | (np.diff(along) != 1) | (np.diff(b.astype(int)) != 0)) + 1
        for a0, a1 in zip(np.r_[0, cut], np.r_[cut, len(ii)]):
            L_ = a1 - a0
            if L_ < 5: continue
            i, j = ii[a0:a1], jj[a0:a1]; own = int(b[a0]); wx = i - 1024 + .5 + dx * .5; wz = j - 1024 + .5 + dz * .5; mx, mz = wx.mean(), wz.mean(); v = np.array([dx, dz], float)
            if max(abs(mx), abs(mz)) > 940 or out(mx, mz) or own in HERO: continue
            face = min(drd[min(px(mz + dz * 2), 2047), min(px(mx + dx * 2), 2047)], 99); street_ = face < 13; tk = np.array([abs(dz), abs(dx)], float); yw = yaw_to(v); hasb = own < nb; ty = top[own] if hasb else 0; iscore = not hasb or (L_ < 8 and np.hypot(mx, mz) < 262); u = 2.0 + rng.uniform(0, 2)
            base = float(ch(mx + dx * .6, mz + dz * .6)); n += 1
            if not iscore:
                if street_ and ty > base + 10:
                    for s in np.arange(1.0 + rng.uniform(0, 5), L_ - 1, rng.uniform(9, 15)): q = np.array([wx[0], wz[0]]) + tk * s; by = float(ch(*(q + v * .6))); add("bl%d" % rng.integers(8), q[0] + dx * .02, by + 5.9 + (rng.integers(2) * 3.4 if ty > by + 14 else 0), q[1] + dz * .02, yw, .86, 1, own)
                if rng.random() < (.30 if street_ else .6):      # 一面墙的空调外机
                    for s in np.arange(1.5 + rng.uniform(0, 2), L_ - 1, rng.uniform(4.5, 9)):
                        q = np.array([wx[0], wz[0]]) + tk * s; by = float(ch(*(q + v * .6)))
                        for f in range(2, int(min((ty - by) / 3.2, 5))):
                            if rng.random() < .45: add("acw", q[0] + dx * .02, by + f * 3.2 + .8, q[1] + dz * .02, yw, 1, 1, own)
                if street_ and rng.random() < .42:
                    kd = "awn"
                    for s in np.arange(2.4, L_ - 2.2, 4.0 * rng.integers(1, 3)): q = np.array([wx[0], wz[0]]) + tk * s; add(kd, q[0] + dx * .02, float(ch(*(q + v * .6))) + 2.95, q[1] + dz * .02, yw, 1, 1, own)
            while u < L_ - 1.2:
                q = np.array([wx[0], wz[0]]) + tk * u; step = rng.uniform(1.8, 4.2); w = g[px(q[1] + dz * 1.6), px(q[0] + dx * 1.6)]; deep = dbd[px(q[1] + dz * 3), px(q[0] + dx * 3)]; u += step
                if w not in (0, 2) or deep < 2.2 or drd[px(q[1] + dz * 1.2), px(q[0] + dx * 1.2)] < 2.5: continue
                r = rng.random(); at = lambda o: q + v * o
                if street_ or np.hypot(*q) < 240:
                    if r < .17: spot("ab%d" % rng.integers(8), *at(1.0), yw + rng.uniform(-.5, .5), .5)
                    elif r < .31: spot("nb%d" % rng.integers(8), *at(.9), yw + rng.uniform(-.2, .2), .4)
                    elif r < .46: spot(POT[rng.integers(len(POT))], *at(.5), yw + rng.uniform(-.4, .4), .35, rng.uniform(.9, 1.25))
                    elif r < .53: face > 6.5 and spot("cafe", *at(1.7), yw, 1.3) and spot("ab%d" % rng.choice([0, 4]), *(at(1.2) + tk * 2), yw, .4)
                    elif r < .555: spot("fruit", *at(.9), yw, 1.0)
                    elif r < .61: spot("florist", *at(.75), yw, .9)
                    elif r < .66: spot("gacha", *at(.45), yw, 1.0)
                    elif r < .73: spot(rng.choice(["vending", "vending2"]), *at(.48), yw, .7)
                    elif r < .76: spot("rack", *at(.9), yw, 1.0)
                    elif r < .80: spot("bike", *at(.8), yw + pi / 2, .9)
                    elif r < .84: spot("crate", *at(.5), yw + rng.uniform(-.3, .3), .5)
                else:
                    if r < .20: spot("acf", *at(.35), yw, .7)
                    elif r < .40: spot(POT[rng.integers(len(POT))], *at(.5), yw, .35, rng.uniform(.9, 1.2))
                    elif r < .50: spot("bike", *at(.7), yw + pi / 2, .9)
                    elif r < .56: spot("crate", *at(.5), yw + rng.uniform(-.3, .3), .5)
                    elif r < .60: spot("moto", *at(.8), yw + pi / 2, .8)
    print("墙面", n)


def strings():
    """横跨窄街的彩旗 / 灯笼串：两边都有楼、够高才挂"""
    m = 0
    for k in range(-7, 8, 2):
        for ax in (0, 1):
            for a in np.arange(-930, 930, 17.0):
                c = k * 120.0; x, z = (a, c) if ax == 0 else (c, a)
                if np.hypot(x, z) < 290 or out(x, z) or abs(((a + 60) % 120) - 60) < 26 or ((int((a + 960) // 120) * 7 + k * 3 + ax) % 5 > 2): continue
                e = []
                for s in (1, -1):
                    for o in np.arange(9, 22, .5):
                        qx, qz = (x, z + s * o) if ax == 0 else (x + s * o, z); b = bid[px(qz), px(qx)]
                        if b: e.append((o, float(top[b]) if b < nb else 0)); break
                y = float(ch(x, z))
                if len(e) == 2 and min(e[0][1], e[1][1]) > y + 9: w = e[0][0] + e[1][0]; o = (e[0][0] - e[1][0]) / 2; add(["bunt", "lstr"][int((a + 960) // 120 + k) % 2], x + (o if ax else 0), y + 7.6, z + (0 if ax else o), 0 if ax else pi / 2, 1, 1, 0, w / 13.0); m += 1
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


def nav(sea):
    """行人路网：能走的地方（离墙 / 路沿有点距离）撒点、连线；斑马线另连一批过街的线"""
    sol, rd, sl, z4, o_, hh = sea; W = (((g == 0) | (g == 2)) & (bid == 0)).astype(np.uint8); big = np.zeros((4096, 4096), np.uint8); big[1024:3072, 1024:3072] = W; big[o_] = 0; pave = o_ & (z4[..., 2] > .6) & (rd == 0) & (sol == 0) & (sl < .30) & (hh > 3); sand = o_ & (z4[..., 0] > .7) & (sol == 0) & (sl < .2) & (hh > 2.7); big[pave] = 1; big[sand & (big == 0)] = 1
    for a, b, c, d in EX: big[b + 2048 - 2:d + 2050, a + 2048 - 2:c + 2050] = 0
    zw, rw = isle(big)
    Y_, X_ = np.ogrid[:4096, :4096]
    for a, b in roads.POCK: big[np.hypot(X_ - a - 2048, Y_ - b - 2048) < 66] = 0
    for k in inst:
        if k[:2] in ("pe", "le", "ho", "ar", "bl", "ac", "aw", "bu", "ls") and k not in ("acf", "bus"): continue
        for q in inst[k]: big[int(q[2] + 2048), int(q[0] + 2048)] = 0
    rg = np.random.default_rng(4); big0 = big.copy(); SP = spots.early(big, inst, rg); D = cv2.distanceTransform(big, cv2.DIST_L2, 5); cand = np.argwhere(D > 1.35); score = np.minimum(D[cand[:, 0], cand[:, 1]], 2.6) + rg.uniform(0, .5, len(cand)); cand = cand[np.argsort(-score)]; cell = {}; N_ = []; zn = []
    cov = np.zeros((4096, 4096), bool); r0, r1 = 7, 13; off = {r: np.array([(a, b) for a in range(-r, r + 1) for b in range(-r, r + 1) if a * a + b * b <= r * r]) for r in (r0, 10, r1)}
    for j, i in cand:
        if cov[j, i]: continue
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
                    u = np.linspace(0, 1, int(d / .5) + 2)[:, None]; p = N_[q] + (N_[w] - N_[q]) * u + 2048; i, j = p[:, 0].astype(int), p[:, 1].astype(int); ok = (D[j, i] > .7)
                    if ok.all():
                        if d <= lim: E[q][w] = E[w][q] = 0
                        continue
                    bad = ~ok
                    if not cr or d < 9 or (bad & (S[j, i] == 0) & (near[j, i] > 1.5)).any() or not rdc[j[bad], i[bad]].mean() > .6: continue
                    v = N_[w] - N_[q]; kd = 3 if np.hypot(*N_[q]) < 62 else (1 if abs(v[0]) > abs(v[1]) else 2); E[q][w] = E[w][q] = kd; nc += 1
    deg = np.array([len(e) for e in E]); print("连线", deg.sum() // 2, "过街", nc, "孤点", int((deg == 0).sum())); start = [0]; to = []; kd = []
    for q in range(len(N_)): it = sorted(E[q].items(), key=lambda t: np.hypot(*(N_[t[0]] - N_[q])))[:8]; it += [t for t in E[q].items() if t[1] and t not in it]; to += [t[0] for t in it]; kd += [t[1] for t in it]; start.append(len(to))
    put("nav.p", N_, "<f4"); put("nav.zone", zn, "u1"); put("nav.start", start, "<i4"); put("nav.to", to, "<i4"); put("nav.kind", kd, "u1"); im = np.full((1200, 1200, 3), 245, np.uint8); T = lambda p, c, s: tuple(int(v) for v in ((np.asarray(p) - c) * s + 600))
    for q in range(len(N_)):
        for w, k in E[q].items(): cv2.line(im, T(N_[q], 0, 2.4), T(N_[w], 0, 2.4), (200, 90, 40) if not k else (40, 40, 230), 1)
    fb = np.full((4096, 4096), 99, np.float32); fb[1024:3072, 1024:3072] = dbd; sh = np.zeros((4096, 4096), bool); sh[1024:3072, 1024:3072] = g == 2; V_ = [(q[0], q[2], q[3]) for k in ("vending", "vending2") for q in inst.get(k, [])]
    R = spots.late(SP, big0, big, N_, zn, E, inst, V_, fb, sh, hh, pave, sand, seats(), rg); put("spots", np.round(R, 3), "<f4"); col = [(0, 160, 0), (0, 200, 255), (200, 0, 200), (255, 160, 0), (255, 0, 0), (0, 0, 0), (0, 90, 160), (0, 120, 255), (90, 0, 90)]
    for q in R: cv2.circle(im, T((q[0], q[2]), 0, 2.4), 2, col[int(q[4])], -1)
    cv2.imencode(".jpg", im)[1].tofile(ROOT + "/_shots/preview/_cl_nav.jpg")


def seats():
    o = []      # 坐着的人：长椅、公交站、咖啡座；[x, y 坐面, z, 朝向, 0 城 1 海]
    for q in inst.get("cafe", []): [o.append((q[0] + np.cos(q[3]) * s * .72, q[1] + .42, q[2] - np.sin(q[3]) * s * .72, q[3] - s * pi / 2, float(abs(q[0]) > 960 or abs(q[2]) > 960))) for s in (1, -1)]
    for q in inst.get("bus", []): o.append((q[0] + np.cos(q[3]) * -.6 + np.sin(q[3]) * -.2, q[1] + .48, q[2] - np.sin(q[3]) * -.6 + np.cos(q[3]) * -.2, q[3], 0))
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


def lane_near(pt, ln, R=2.3):
    """lane.near：全城 2048² 的 1 米格位图（小端位序，第 j*2048+i 位，i = floor(x)+1024、j = floor(z)+1024），1 = 格心离地面车道中线（逐段，不是逐点）不到 R 米。
    cl_cars._parked 用它把吸到路沿后仍压着车道的停车拿掉（窄街 / 转弯道贴着路沿；--cl-test「小件压车道」c_gt / c_tune，2026-12-17）。
    R 2.3：自检按 1 米格十字邻格判，最远能判到约 2.2 米；高架 / 桥上的车道（比地面高 2.5 米以上）不算"""
    S = 2; img = np.ones((2048 * S, 2048 * S), np.uint8)      # 0 = 车道线（半米一像素），距离变换后在格心附近 2×2 像素里取最小
    for a0, n in ln[:, :2]:
        q = pt[a0:a0 + n]; gy = ch(np.clip(q[:, 0], -1020, 1020), np.clip(q[:, 2], -1020, 1020)); low = (q[:, 1] - gy) < 2.5
        xy = np.round(((q[:, [0, 2]] + 1024) * S - 0.5) * 4).astype(np.int32)        # shift=2：再细 4 倍
        for k in range(n - 1):
            if low[k] and low[k + 1]: cv2.line(img, (int(xy[k, 0]), int(xy[k, 1])), (int(xy[k + 1, 0]), int(xy[k + 1, 1])), 0, 1, cv2.LINE_8, 2)
    d = cv2.distanceTransform(img, cv2.DIST_L2, 5).reshape(2048, S, 2048, S).min(axis=(1, 3)) / S
    near = d < R; put("lane.near", np.packbits(near.reshape(-1), bitorder="little"), "u1"); print("车道近旁位图：%d 格" % int(near.sum()))


def main():
    global inst
    global POT, POT2
    import minis; mi = minis.load(); POT = [k for k, v in mi.items() if v["use"] == "pot"]; POT2 = [k for k, v in mi.items() if v["use"] == "beach"]; P = things.protos(); small = coprops.small(); P["vending"], P["vending2"] = small["vending"], small["vending2"]
    # 压车道格的施工锥 / 路障 / 短桩（HR 加了 boll：路口角尖的短桩离转弯车道太近）在车道建好后拿掉
    grid_signs(); kerbs(); strings(); walls(); petals(); sea = seaside(); nav(sea); P["siglamp"] = siglamps(); inst = merge_kinds(); N = roads.build(); pt, ln, ly = roads.pack(N, True); on = {(int(u) + i, int(v) + j) for u, v in np.floor(pt) for i, j in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1))}; inst.update({k: [r for r in inst[k] if (int(np.floor(r[0])), int(np.floor(r[2]))) not in on] for k in ('cone', 'barr', 'boll') if k in inst}); pt = np.c_[pt[:, 0], np.where(np.isnan(ly), ch(np.clip(pt[:, 0], -1020, 1020), np.clip(pt[:, 1], -1020, 1020)), ly), pt[:, 1]]; put("lane.p", np.round(pt, 3), "<f4"); put("lane.t", ln, "<i4"); print("车道", len(ln)); lane_near(pt, ln); pi_, use = {}, {}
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
    print("小件", tot, {k: len(v) for k, v in sorted(inst.items(), key=lambda q: -len(q[1]))}); head = {"cell": CELL, "protos": pi_, "inst": use, "cars": cars, "rides": rides_, "paint": [pack_tint(c) for c in CARP], "folk": folk()}; off = 0; idx = []
    for n, b, raw, t in blocks: idx.append([n, off, len(b), raw, t]); off += len(b)
    head["blocks"] = idx; j = json.dumps(head, ensure_ascii=False, default=lambda o: o.item()).encode()
    with open(DATA + "life.bin", "wb") as f: f.write(b"CST1" + struct.pack("<I", len(j)) + j); [f.write(b) for _, b, _, _ in blocks]
    bg = {}
    for n, b, _, _ in blocks: k = n.split(".")[0]; bg[k] = bg.get(k, 0) + len(b)
    print("life.bin %.2f MB" % (os.path.getsize(DATA + "life.bin") / 1e6), {k: round(v / 1e3) for k, v in sorted(bg.items(), key=lambda q: -q[1])}, "用时", round(time.time() - t0), "秒")


if __name__ == "__main__": main()
