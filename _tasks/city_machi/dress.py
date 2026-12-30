"""MC-01 樱丘街区 · 布置：树、电线杆和电线、护栏、路牌、自贩机、盆栽、车……按街道弧长和地块门口摆；再把所有模型和摆放打包。"""
import importlib, math
from layout import *
from kit import *
import kit, yards
pi = math.pi
# 分档看得见的距离（米）：电脑档；手机档在 mc_build.gd 里再乘系数
TREE_R = (22, 70, 200, 0)


class Dress:
    def __init__(s, sites, prof, cat, size):
        s.sites, s.prof, s.cat, s.size = sites, prof, cat, size; s.rng = np.random.default_rng(20261217); s.inst = {}; s.protos = {}; s.solids = []; s.lamps = []; s.marks = []; s.st = G(); s.miss = {}; s.P = s.load("plants"); s.T = s.load("street"); s.used = []
        s.trees = s.plan_trees()
    def load(s, m):
        try: return importlib.import_module(m).CATALOG
        except Exception as e: print("没有", m, repr(e)[:160]); return {}
    # ---- 取位置
    def main_at(s, a, off):
        """主路弧长 a、横向 off（右 = 西为正）→ 点、沿路方向、朝右的方向"""
        p = STREETS["main"]["p"]; return s.st_at(p, a, off)
    def st_at(s, p, a, off):
        L = arclen(p); f = lambda q: np.array([np.interp(q, L, p[:, 0]), np.interp(q, L, p[:, 1])]); c = f(a); t = f(a + .8) - f(a - .8); t /= np.hypot(*t); r = np.array([-t[1], t[0]]); return c + r * off, t, r
    def site(s, x, z): return s.sites[0] if z < 479 else s.sites[1]
    def h(s, x, z):
        t = s.site(x, z); b = t.z.box
        if b[0] + 1 < x < b[2] - 1 and b[1] + 1 < z < b[3] - 1 and float(bil(t.z.own, x, z, b[0], b[1], S)) < .3: return float(t.h(x, z))
        return float(bil(nat(), x, z))
    def free(s, x, z, r=.5, road=True):
        """这里能不能放东西：不压房子、不上路"""
        t = s.site(x, z); b = t.z.box
        if not (b[0] + 1 < x < b[2] - 1 and b[1] + 1 < z < b[3] - 1): return False
        if road and float(bil(t.z.true, x, z, b[0], b[1], S)) < r: return False
        for l in t.lots:
            c, sn = np.cos(l["yaw"]), np.sin(l["yaw"]); dx, dz = x - l["x"], z - l["z"]; u = dx * c - dz * sn; v = dx * sn + dz * c
            if abs(u) < l["w"] / 2 + r and -l["d"] - r < v < r: return False
        return not any(t.inside(q, x, z) for q in t.sq)
    # ---- 树
    def plan_trees(s):
        T = []; rng = np.random.default_rng(5); kinds = ["sakura_a", "sakura_b", "sakura_c"]; add = lambda k, x, z, sc=1.0: T.append([k, float(x), float(z), float(rng.random() * 6.28), float(sc * rng.uniform(.92, 1.1))]); n = 0
        for a in np.arange(27, 100, 9.6): p, _, _ = s.main_at(a, -(MHW + 1.2)); add(kinds[n % 3], *p, .94); n += 1                    # 坡道东侧人行道（离路缘 1.2 米一排）
        for a in np.arange(31, 108, 9.0):                                                                                         # 高台边上，枝条盖过坡道
            p, _, _ = s.main_at(a, MHW + MPK + 2.3); n += 1
            if s.park_in(*p, 1.0): add(kinds[n % 3], *p, 1.08)
        for a in np.arange(137, 222, 10.5):                                                                                       # 商店街对面：接着坡道那排，种在东人行道上
            if min(abs(a - q) for q in (153, 177, 201, 140, 164, 188, 212)) > 1.6: p, _, _ = s.main_at(a, -(MHW + 1.2)); add(kinds[n % 3], *p, 1.0)
            n += 1
        for x in np.arange(-10, 40, 10.5): add(kinds[n % 3], x, np.sqrt(R0 ** 2 - x * x) + 5.4 + 2.6, .98); n += 1                   # 公园北缘（车站那边看得见）
        for x, z in ((-11.5, 292), (-11.0, 306), (-10.5, 334), (-2, 338), (26, 292)): add(kinds[n % 3], x, z, .95); n += 1
        add("sakura_giant", 9.5, 309.5, 1.0); add("sakura_giant", PLAZA[0], PLAZA[1], .92)
        for x, z in ((-87, 391), (-87, 408), (-87, 447), (-70, 391), (-55, 391), (-70, 450), (-55, 450), (-62, 420)): add(("green_a", "sakura_b", "green_b")[n % 3], x, z); n += 1
        for x, z in ((42, 523), (49.5, 513.5), (33.5, 570), (46, 570), (76, 567.5), (99, 566.5), (63.5, 303.2), (63.5, 288), (88, 352.2), (71.5, 343), (33, 350), (41, 353)): add(("green_a", "sakura_c", "green_b")[n % 3], x, z, .9); n += 1
        return T
    def park_in(s, x, z, m=0.0): A = s.sites[0]; b = A.z.box; return float(bil(A.parkf, x, z, b[0], b[1], S)) < -m
    def tree_spots(s, site):
        q = [(t[1], t[2], (5.6 if t[0] != "sakura_giant" else 7.5) * t[4]) for t in s.trees if t[0].startswith("sakura") and s.site(t[1], t[2]) is site]; return np.array(q if q else np.zeros((0, 3)))
    # ---- 公园小路、铺地
    def park_walks(s):
        t = {q["id"]: q for q in s.sites[0].stairs}; c = np.array([9.5, 309.5]); circ = lambda r, n=40: np.array([c + r * np.array([np.cos(a), np.sin(a)]) for a in np.arange(n) * 2 * pi / n]); w = lambda p, hw: band(smooth(p, 1.5, 12), 0, arclen(smooth(p, 1.5, 12))[-1], -hw, hw, 1.5)
        e, n = np.asarray(t["park_e"]["b"]), np.asarray(t["park_n"]["b"]); return [w([e, e * .6 + c * .4 + [0, -2], c], 1.15), w([n, (6, 292), c], 1.3), w([c, (-2, 322), (-9, 330), (-12.8, 320), (-12.3, 300), (-4, 288), (3, 286)], .9), [ccw(circ(6.2))]]
    def plazas(s):
        c = np.array(PLAZA[:2]); r = PLAZA[2]; q = np.array([c + r * np.array([np.cos(a), np.sin(a)]) for a in np.arange(48) * 2 * pi / 48]); return [("plaza", np.array([(PLAZA_B[0], PLAZA_B[1]), (PLAZA_B[2], PLAZA_B[1]), (PLAZA_B[2], PLAZA_B[3]), (PLAZA_B[0], PLAZA_B[3])]))] + yards.regions(0), [("plaza", ccw(q))] + yards.regions(1)
    # ---- 摆一件
    def put(s, nm, x, z, yaw=0.0, sc=1.0, y=None, dy=0.0, sx=1.0, tint=None, kind=None):
        src = s.T.get(nm) or s.P.get(nm)
        if src is None: s.miss[nm] = s.miss.get(nm, 0) + 1; return
        if y is None and nm in s.SMALL:
            q = s.stoop(x, z, .45 if nm == "trash_net" else 0)
            if q is None: return
            x, z = q
        y = (s.h(x, z) if y is None else y) + dy; s.inst.setdefault(nm, []).append((x, y, z, yaw, sc, sx, tint)); g = src.get("g") or src["lods"][0]; c, d = np.cos(yaw), np.sin(yaw); R = lambda p: (c * p[0] * sc * sx + d * p[2] * sc + x, p[1] * sc + y, -d * p[0] * sc * sx + c * p[2] * sc + z)
        for a, b, e, w, h, dd, ya, h2 in getattr(g, "solids", []): q = R((a, b, e)); s.solids.append([*q, w * sc * sx, h * sc, dd * sc, ya + yaw, h2 * sc])
        for l in getattr(g, "lamps", []): s.lamps.append([nm, *R(l)])
        return R
    SMALL = {"pot_big", "planter_flower", "aboard", "bicycle_a", "bicycle_b", "pot_shelf", "stool_red", "pot_olive", "crates", "pot_terracotta", "umbrella_stand", "scooter_red", "pot_round", "parcels", "bench_wood", "planks", "trash_net", "cone", "motorcycle"}
    def stoop(s, x, z, e=0):
        """坡街店前的平台、门口的台阶（Site.doorsteps）占着的地方：压着平台的小件挪到平台外的步道上，压着台阶的、大件（e = 多留的边）不放（SCN-11）→ 新位置 / None"""
        for k in ("t", "s"):
            for a, b, yaw, hw, hd, kd in s.site(x, z).stoops:
                c, sn = np.cos(yaw), np.sin(yaw); dx, dz = x - a, z - b; u = c * dx - sn * dz; v = sn * dx + c * dz
                if kd != k or abs(u) > hw + .36 + e or abs(v) > hd + .35 + e: continue
                if k == "s" or e: return None
                v = hd + .45; x, z = a + c * u + sn * v, b - sn * u + c * v
        return x, z
    def house(s, l):
        M = s.cat.get(l["b"])
        if M is None: s.miss[l["b"]] = s.miss.get(l["b"], 0) + 1; return
        v = l["seed"] % 2; k = "b.%s.%d" % (l["b"], v)
        if k not in s.protos: s.protos[k] = M[0].build() if l["b"] == "konbini" else M[0].build(l["b"], 11 + v * 37)
        c, d = np.cos(l["yaw"]), np.sin(l["yaw"]); R = lambda p: (c * p[0] + d * p[2] + l["x"], p[1] + l["y"], -d * p[0] + c * p[2] + l["z"])
        for part, g in s.protos[k].items():
            s.inst.setdefault(k + "." + part, []).append((l["x"], l["y"], l["z"], l["yaw"], 1.0, 1.0, None))
            for a, b, e, w, h, dd, ya, h2 in getattr(g, "solids", []): s.solids.append([*R((a, b, e)), w, h, dd, ya + l["yaw"], h2])
            for q in getattr(g, "lamps", []): s.lamps.append([l["b"], *R(q)])
        if l["b"].startswith("shop_") or l["b"] == "konbini": s.lamps += [["shop", *R((e, 2.6, 2.4))] for e in ((-5, 0, 5) if l["b"] == "konbini" else (0,))]
        if l["b"] == "konbini": s.marks.append(["konbini", l["x"], l["y"], l["z"], l["yaw"]])
    # ---- 总摆放
    def run(s):
        for t in s.sites:
            for l in t.lots: s.house(l)
        for k, x, z, a, sc in s.trees:
            g = k == "sakura_giant"; s.put(k, x, z, a, sc, dy=.35 if g else -.05); y = s.h(x, z); s.solids.append([x, y - .3, z, .9 if not g else 1.5, 4.0, .9 if not g else 1.5, 0.0, 4.0])
            if g: s.ring_bench(x, y, z, 2.2)
            elif not s.park_in(x, z) if z < 479 else True: s.tree_pit(x, y, z)
        s.slope(); s.shops(); s.alleys(); s.park(); s.cross(); s.plaza(); yards.dress(s); s.via = []; s.clear = s.mouths(); import via_place; via_place.place(s)
    def mouths(s):
        """巷口：巷子伸到外圈老路上的那头，清掉老图在那儿的路灯、绿篱、行道树（点在老路缘外 1.5 米，半径 = 巷宽一半 + 1.2）"""
        out = []
        for k, st in STREETS.items():
            if k == "main": continue
            for p in (st["p"][0], st["p"][-1]):
                if not s.ours(*p): q = s.mouth_pt(k, p); out.append([round(float(q[0]), 2), round(float(q[1]), 2), st["hw"] + 1.2])
        return out
    @staticmethod
    def ours(x, z):
        if z < 479: return np.hypot(x, z) > R0 and abs(x) < XE and z < ZS and not (x > CORE[0] and z > CORE[1])
        return DX0 < x < DX1 and DZ0 < z < DZ1
    def mouth_pt(s, k, p):
        P = STREETS[k]["p"]; P = P if np.hypot(*(P[0] - p)) < 1 else P[::-1]; L = arclen(P); f = lambda a: np.array([np.interp(a, L, P[:, 0]), np.interp(a, L, P[:, 1])])
        for a in np.arange(0, L[-1], .1):
            if s.ours(*f(a)): v = f(a + .5) - f(a); return f(a) - v / np.hypot(*v) * 1.5
        return p
    def ring_bench(s, x, y, z, r):
        g = s.st; g.prism((x, y - .1, z), 20, r, r, .48, CURB, C(.78, .77, .75), C(.86, .85, .83), cap=False); g.prism((x, y - .1, z), 20, r - .3, r - .3, .42, SOIL, C(1, 1, 1), C(1, 1, 1)); n = 20
        for i in range(n):
            a, b = 2 * pi * i / n, 2 * pi * (i + 1) / n; q = lambda t, rr: V(x + math.cos(t) * rr, y + .40, z + math.sin(t) * rr); g.slab(q(a, r + .12), q(b, r + .12), q(b, r - .34), q(a, r - .34), WOOD, C(.80, .58, .40), n=UP); g.slab(q(a, r + .12) - V(0, .07, 0), q(b, r + .12) - V(0, .07, 0), q(b, r + .12), q(a, r + .12), WOOD, C(.62, .42, .29), n=V(math.cos(a), 0, math.sin(a)))
    def tree_pit(s, x, y, z):
        g = s.st; w = .75
        for a in range(4): c, d = math.cos(a * pi / 2), math.sin(a * pi / 2); g.box((x + c * w, y - .05, z + d * w), (.12, .17, w * 2 + .12), -a * pi / 2, CURB, C(.74, .73, .72), C(.84, .83, .81))
        g.flat((x - w, y + .07, z - w), (x + w, y + .07, z - w), (x + w, y + .07, z + w), (x - w, y + .07, z + w), UP, SOIL, C(1, 1, 1))
    @staticmethod
    def yaw_to(d): return float(np.arctan2(d[0], d[1]))                  # 让 +z 面朝 d
    @staticmethod
    def yaw_x(t): return float(np.arctan2(-t[1], t[0]))                  # 让 +x 沿 t
    def rail(s, nm, p, a0, a1, off, step):
        for a in np.arange(a0 + step / 2, a1 - step / 2 + .01, step):
            q, t, r = s.st_at(p, a, off); s.put(nm, *q, s.yaw_x(t) + (0 if off > 0 else pi))
    def slope(s):
        M = lambda a, o: s.main_at(a, o); E, W = -MHW, MHW; PW = MHW + MPK      # 两侧路缘、公园挡墙线（西）
        for a, o, nm in ((24, E - .5, "sign_pole_curve"), (44, E - .5, "sign_pole_50"), (73, W + .5, "sign_pole_50"), (96, E - .5, "sign_pole_cross"), (128, E - .5, "sign_pole_stop")): q, t, r = M(a, o); s.put(nm, *q, s.yaw_to(-t if o < 0 else t))
        for a in (21, 45, 69, 93, 117, 141, 165, 189, 213): q, t, r = M(a, W + .45); s.put("streetlamp", *q, s.yaw_x(-r) if 0 else s.yaw_to(-r))
        for a in (33, 57, 81, 153, 177, 201): q, t, r = M(a, E - .45); s.put("streetlamp", *q, s.yaw_to(r))
        q, t, r = M(52, W + .6); s.put("sign_slow", *q, s.yaw_to(-t))
        for a0, a1 in ((26, 37), (48, 60.5), (72, 84)): s.rail("guard_rw", STREETS["main"]["p"], a0, a1, W + .28, 2.0)
        q, t, r = M(27, PW - .45); s.put("locker", *q, s.yaw_to(-r))
        for a, nm in ((31.5, "vending_red"), (32.9, "vending_blue"), (34.3, "vending_white"), (88, "vending_red"), (89.4, "vending_white")): q, t, r = M(a, PW - .4); s.put(nm, *q, s.yaw_to(-r))
        for a, o, nm, f in ((36.6, PW - .5, "trash_bins", 1), (40, E - .6, "hydrant", 1), (66, PW - .5, "ubox_grey", 1), (70, PW - .55, "ubox_cab", 1), (77, E - .6, "hydrant", 1), (91.5, PW - .5, "trash_bins", 1), (99, W + .7, "postbox", 1), (86.5, PW - .7, "bench_wood", 1)): q, t, r = M(a, o); s.put(nm, *q, s.yaw_to(-r if o > 0 else r))
        for a, o, nm in ((58.5, E - ME + 1.6, "scooter_red"), (60, E - ME + 1.5, "bicycle_a"), (60.8, E - ME + 1.5, "bicycle_b"), (83, E - ME + 1.6, "motorcycle"), (103, E - ME + 1.6, "bicycle_a"), (104, E - ME + 1.6, "bicycle_a")): q, t, r = M(a, o); s.put(nm, *q, s.yaw_to(t) + .35)
        for a in (41.5, 42.3, 43.1): q, t, r = M(a, W + .35); s.put("cone", *q)
        q, t, r = M(64, 3.0); s.put("manhole", *q, s.yaw_x(t), dy=.02)
        for a, o in ((35, -1.5), (88, 1.6), (150, -1.7), (190, 1.6)): q, t, r = M(a, o); s.put("manhole", *q, s.yaw_x(t), dy=.02)
        q, t, r = M(112, E + 1.15); s.put("delivery_van", *q, s.yaw_to(-t))
        for a in np.arange(30, 100, 13.5): q, t, r = M(a, PW + .05); s.put("sakura_branch", *q, s.yaw_to(-r), y=float(PARK_Y(*q)) + 1.3) if s.park_in(*(q + r * 1.2)) and abs(a - 62) > 5 else None
        for a in np.arange(28, 104, 5.2):      # 墙头垂下来的藤
            q, t, r = M(a, PW - .04)
            if s.park_in(*(q + r * 1.2)) and abs(a - 62) > 3.5: s.put("ivy_hang", *q, s.yaw_to(-r), y=float(PARK_Y(*q)) + .22)
    def shops(s):
        M = lambda a, o: s.main_at(a, o); E, W = -MHW, MHW; SL, EO = MHW + MW, -(MHW + ME); rng = s.rng; pole = []      # 路缘、店面线（西）、东人行道外沿
        for i, a in enumerate(np.arange(131, 226, 23.4)): q, t, r = M(a, W + .75); R = s.put("epole" if i % 2 == 0 else "epole_b", *q, s.yaw_x(r)); pole.append((i % 2 == 0, R))
        s.wires(pole)
        for a in np.arange(133, 223, 2.0):
            if min(abs(a - p) for p in np.arange(131, 226, 23.4)) > 1.6 and int((a - 133) / 2) % 9 < 5: q, t, r = M(a + 1, W + .3); s.put("guard_wg", *q, s.yaw_x(t))
        items = ["pot_big", "planter_flower", "aboard", "bicycle_a", "pot_shelf", "stool_red", "pot_olive", "crates", "bicycle_b", "pot_terracotta", "umbrella_stand", "scooter_red", "pot_round", "parcels", "bench_wood", "planks"]
        k = 0
        for l in s.sites[0].lots:
            if l["tag"] != "shops": continue
            n = np.array([np.sin(l["yaw"]), np.cos(l["yaw"])]); u = np.array([np.cos(l["yaw"]), -np.sin(l["yaw"])]); o = np.array([l["x"], l["z"]])
            for e in (-.42, .42, .28 if k % 2 else -.26): p = o + u * l["w"] * e + n * (.55 if abs(e) > .4 else .7); nm = items[k % len(items)]; k += 1; s.put(nm, *p, l["yaw"] + (rng.uniform(-.2, .2) if "bicycle" not in nm and "scooter" not in nm else pi / 2 + .3))
        for a in (134, 158, 182, 206): q, t, r = M(a, SL - 1.25); s.put("lantern_string", *q, s.yaw_x(t))
        for a in (146, 170, 194): q, t, r = M(a, W + .55); s.put("flagpole_sakura", *q, s.yaw_to(t))
        # 对面：花带、长椅、自贩机
        for a in np.arange(130, 222, 2.02): q, t, r = M(a, EO - .4); s.put("hedge", *q, s.yaw_x(t), sx=2.0) if int((a - 130) / 2) % 6 != 5 else None
        for a, nm in ((133, "bench_wood"), (154, "vending_blue"), (155.4, "vending_red"), (157, "trash_bins"), (174, "bench_wood"), (195, "bench_wood"), (211, "ubox_cab"), (163, "bikerack")): q, t, r = M(a, EO + .4); s.put(nm, *q, s.yaw_to(r))
        for a in (162.6, 163.4, 164.2, 165): q, t, r = M(a, EO + .7); s.put("bicycle_a" if int(a * 10) % 2 else "bicycle_b", *q, s.yaw_to(r) + pi / 2 * 0)
        for a in (136, 160, 184, 208): q, t, r = M(a + 4, E - .5); s.put("hydrant" if a != 184 else "postbox", *q, s.yaw_to(r))
        for a in np.arange(131, 221, 3.0): q, t, r = M(a + 1.5, E - .3); s.put("guard_green", *q, s.yaw_x(t)) if int((a - 131) / 3) % 5 < 3 else None
        for a in np.arange(133, 222, 4.1): q, t, r = M(a, EO - 1.0 - rng.random()); s.put(("azalea", "bush_a", "flower_tuft", "bush_b")[int(a) % 4], *q, rng.random() * 6)
    def wires(s, poles, sag=.55):
        """相邻两根杆的挂线点一一连上（两根十字交叉的细条，WIRE 层不吃投影）"""
        mk = lambda full: [m[1] for m in getattr((s.T.get("epole" if full else "epole_b") or {"g": G()})["g"], "marks", []) if m[0] == "wire"]
        for (fa, Ra), (fb, Rb) in zip(poles[:-1], poles[1:]):
            if Ra is None or Rb is None: continue
            for p, q in zip(mk(fa), mk(fb)):
                A, B = np.array(Ra(p)), np.array(Rb(q)); n = 7; t = np.linspace(0, 1, n + 1); P = A + (B - A) * t[:, None]; P[:, 1] -= sag * 4 * t * (1 - t)
                for i in range(n): d = P[i + 1] - P[i]; r = np.cross(d, UP); r = r / np.linalg.norm(r) * .022; v = V(0, .022, 0); [s.st.quads(P[i] - e, P[i + 1] - e, P[i + 1] + e, P[i] + e, (UP if e is r else r / .022) * sg, WIRE, (0, 0), (1, 0), (1, 1), (0, 1), C(.17, .17, .22)) for e in (r, v) for sg in (1, -1)]
    def alleys(s):
        rng = s.rng; small = ["pot_terracotta", "pot_round", "pot_big", "planter_flower", "bicycle_a", "pot_shelf", "pot_olive", "hydrant", "trash_net", "cone", "stool_red", "bicycle_b", "crates", "scooter_red", "pot_terracotta", "umbrella_stand"]; k = 0
        for nm, st in STREETS.items():
            if nm == "main": continue
            p, hw = st["p"], st["hw"]; L = arclen(p)[-1]; pole = []; side = 1 if nm in ("w4", "w1", "d8", "b9") else -1
            for i, a in enumerate(np.arange(16, L - 10, 26.0)):
                q, t, r = s.st_at(p, a, side * (hw + .1))
                if not s.near_road(q, nm) and s.free(*q, .02, False) and s.offroad(q) > .03: R = s.put("epole" if i % 2 == 0 else "epole_b", *q, s.yaw_x(r)); pole.append((i % 2 == 0, R))
            s.wires(pole, .5)
            for a in np.arange(8, L - 6, 31.0):
                q, t, r = s.st_at(p, a, 0.0); s.put("manhole", *q, s.yaw_x(t), dy=.02)
        for t in s.sites:
            for l in t.lots:
                if l["tag"] in ("shops", "konbini"): continue
                n = np.array([np.sin(l["yaw"]), np.cos(l["yaw"])]); u = np.array([np.cos(l["yaw"]), -np.sin(l["yaw"])]); o = np.array([l["x"], l["z"]])
                for e in ((-.44, .44) if rng.random() < .75 else (-.44,)):
                    q = o + u * l["w"] * e + n * .34; nm = small[int(rng.integers(len(small)))]; b = t.z.box
                    if float(bil(t.z.true, *q, b[0], b[1], S)) > -.35: s.put(nm, *q, l["yaw"] + (pi / 2 + rng.uniform(-.12, .12) if "bic" in nm or "scoo" in nm else rng.uniform(-.2, .2)))
                # 房子之间的缝和背后：空着的地方长草、灌木
                for _ in range(5):
                    q = o - n * (l["d"] + rng.uniform(.5, 2.2)) + u * rng.uniform(-.5, .5) * l["w"]
                    if s.free(*q, .45): s.put(("bush_a", "bush_b", "grass_tuft", "flower_tuft", "grass_tuft")[int(rng.integers(5))], *q, rng.random() * 6)
        e = lambda k, p, o=.5: s.side_at(k, p, o); xz = lambda a, b: (float(a[0]), float(b[1]))      # 路口的角：x 取竖街那条边、z 取横街那条边
        for (x, z), a, nm in ((e("w1", (-104, 360)), pi, "mirror"), (xz(e("main", (-5, 361), MW - .5), e("w1", (-5, 360))), -.6, "mirror"), (xz(e("w3", (-40, 305), .6), e("w4", (-40, 305), .6)), .8, "mirror"), (e("e6", (65.4, 320.6), .6), 2.2, "mirror"),
                              (xz(e("d7", (50, 536)), e("d8", (50, 536))), .6, "mirror"), (xz(e("b9", (-25, 372), .6), e("w1", (-25, 372), .6)), 0, "sign_pole_stop"), ((float(e("d7", (64, 494.4))[0]), 494.4), pi, "sign_pole_stop"), ((float(e("d7", (52, 494.4), 1.5)[0]), 494.4), 0, "postbox"),
                              ((-109.5, float(e("w5", (-109.5, 340), 2.0)[1])), -pi / 2, "vending_red"), ((-109.5, float(e("w4", (-109.5, 307), 2.8)[1])), -pi / 2, "vending_blue"), (xz(e("w3", (-40, 360), 1.0), e("w1", (-40, 360), .35)), 0, "trash_net")): s.put(nm, x, z, a)
    def side_at(s, k, p, out=.5):
        """街 k 上离 p 最近的那点，往 p 那一侧离路缘 out 米（out > 0 = 路外）"""
        P = STREETS[k]["p"]; _, a, q = seg_dist(np.array([float(p[0])]), np.array([float(p[1])]), P); c, t, r = s.st_at(P, float(a[0]), 0.0); return c + r * (1.0 if q[0] > 0 else -1.0) * (STREETS[k]["hw"] + out)
    def offroad(s, q): t = s.site(*q); b = t.z.box; return float(bil(t.z.true, *q, b[0], b[1], S))
    def near_road(s, q, me): return any(j != me and seg_dist(q[:1], q[1:], t["p"])[0][0] < t["hw"] + 1.0 for j, t in STREETS.items())
    def park(s):
        rng = s.rng; A = s.sites[0]
        for _ in range(900):
            x, z = rng.uniform(-17, 44), rng.uniform(270, 344)
            if not s.park_in(x, z, .9): continue
            d = min(np.hypot(x - t[1], z - t[2]) for t in s.trees); c = np.hypot(x - 9.5, z - 309.5)
            if c < 7.4 or d < .9: continue
            e = float(bil(A.parkf, x, z, A.z.box[0], A.z.box[1], S)); nm = "grass_tuft" if rng.random() < .7 else "flower_tuft"
            if e > -2.0 and rng.random() < .55: nm = ("bush_a", "azalea", "bush_b")[int(rng.integers(3))]
            elif rng.random() < .55: continue
            s.put(nm, x, z, rng.random() * 6.3, rng.uniform(.8, 1.2), dy=-.03)
        for x, z, a in ((2.0, 303.5, 1.2), (17.2, 304.5, -1.2), (16.5, 315.5, -2.2), (-9, 324, pi / 2), (-7, 296, .8), (23, 284, pi)): s.put("bench_wood", x, z, a)
        for x, z in ((3.5, 288), (17.0, 300.5), (2.0, 316), (-11, 312), (13.5, 322)): s.put("streetlamp", x, z, rng.random() * 6)
        for x, z, a in ((9.5, 301, 0), (3, 293, .5)): s.put("lantern_string", x, z, a)
        for x, z, a, nm in ((-13.8, 322, pi / 2, "vending_white"), (-13.8, 324, pi / 2, "trash_bins"), (-13.2, 340.3, 0, "pine_niwaki"), (-3, 281, 0, "maple_red"), (22, 296, 0, "maple_red")): s.put(nm, x, z, a)
        s.swing(-10.5, 285.0, .1)
        # 高台边上的绿护栏（离墙顶 0.5 米）
        for r in A.park_rings:
            p = np.concatenate([r, r[:1]]); L = arclen(p)
            for a in np.arange(1.5, L[-1] - 1.5, 3.0):
                q = np.array([np.interp(a, L, p[:, 0]), np.interp(a, L, p[:, 1])]); u = np.array([np.interp(a + 1.4, L, p[:, 0]) - np.interp(a - 1.4, L, p[:, 0]), np.interp(a + 1.4, L, p[:, 1]) - np.interp(a - 1.4, L, p[:, 1])]); lu = np.hypot(*u)
                if lu < 2.6: continue
                u /= lu; n = np.array([-u[1], u[0]]); c = q + n * .55
                if any(np.hypot(*(c - (np.asarray(t["a"]) + np.asarray(t["b"])) / 2)) < t["w"] / 2 + 1.6 for t in A.stairs) or not s.park_in(*c, .2): continue
                s.put("guard_green", *c, s.yaw_x(u), y=float(PARK_Y(*c)))
    def swing(s, x, z, a):
        y = s.h(x, z); g = G(); c = C(.86, .34, .28)
        for e in (-1.9, 0, 1.9): g.beam((e, 0, -.8), (e, 2.3, 0), .08, .08, FLAT, c); g.beam((e, 0, .8), (e, 2.3, 0), .08, .08, FLAT, c)
        g.beam((-2, 2.3, 0), (2, 2.3, 0), .1, .1, FLAT, c)
        for e in (-.95, .95): [g.beam((e + d, 2.25, 0), (e + d, .5, 0), .025, .025, FLAT, C(.5, .52, .56)) for d in (-.22, .22)]; g.bevel((e, .45, 0), (.52, .06, .22), 0, FLAT, C(.28, .46, .70), .015)
        s.st.add(g, (x, y, z), a)
    def cross(s):
        """z=480 大路口：护栏、信号灯、门架路牌、公交站、高路灯（老路面上）"""
        B9X = float(STREETS["b9"]["p"][-1][0])
        for x, z, a in ((-14.2, 465.4, pi / 2), (14.2, 494.4, -pi / 2), (14.4, 465.2, pi), (-14.4, 494.6, 0)): s.put("signal_arm", x, z, a)
        for x, z, a in ((-9.5, 465.2, 0), (12.6, 465.2, 0), (-14.0, 493.8, pi), (13.9, 493.8, pi)): s.put("signal_ped", x, z, a)
        for x0, x1, z, f in ((-64, -18, 465.75, 0), (24, 104, 465.75, 0), (20, 50, 493.2, pi), (66, 106, 493.2, pi)):
            for x in np.arange(x0 + 1.5, x1 - 1, 3.0):
                if z > 470 or abs(x - B9X) > STREETS["b9"]["hw"] + 1.6: s.put("guard_green", x, z, f)      # b9 巷口留开
        s.put("gantry", -44, 480, pi / 2, sx=1.72); s.put("gantry", 66, 480, -pi / 2, sx=1.72)
        s.put("bus_shelter", -78, 463.6, 0); s.put("busstop_sign", -74.6, 465.0, 0)
        for x in (-96, -56, B9X + STREETS["b9"]["hw"] + 3.0, 30, 60, 90): s.put("roadlamp", x, 465.2, pi if 0 else 0)
        for x in (28, 78, 104): s.put("roadlamp", x, 493.9, pi)
        for x in (-104, -88): s.put("ubox_cab", x, 463.4, 0)
        for i, x in enumerate(np.arange(-100, -24, 9.5)): s.put("hedge", x, 462.3, 0, sx=6.0) if abs(x - B9X) > STREETS["b9"]["hw"] + 3.2 else None
    def plaza(s):
        x, z, r = PLAZA
        for a in (.4, 2.0, 3.6, 5.3): s.put("bench_wood", x + math.cos(a) * 5.2, z + math.sin(a) * 5.2, -a + pi / 2 + pi)
        for a in (1.2, 4.4): s.put("streetlamp", x + math.cos(a) * 7.6, z + math.sin(a) * 7.6, -a + pi / 2)
        for a, nm in ((2.75, "vending_red"), (2.95, "vending_white"), (.1, "pot_shelf"), (5.9, "planter_flower"), (3.3, "bicycle_a")): s.put(nm, x + math.cos(a) * 9.3, z + math.sin(a) * 9.3, -a + pi / 2 + pi)
    # ---- 打包
    def pack(s, pk):
        protos = {}; groups = []; rows_all = []; o = 0; pi_ = {}
        def emit(key, g, leaf_all=False, thin=0.0):
            if key in pi_: return
            A = g.weld(); P, N, U, L, Cc, I = A; t = I.reshape(-1, 3)
            if thin: a, b, c = (P[t[:, i]] for i in range(3)); ln = np.max([np.linalg.norm(q, axis=1) for q in (b - a, c - b, a - c)], 0); t = t[np.linalg.norm(np.cross(b - a, c - a), axis=1) / np.maximum(ln, 1e-6) > thin]      # 远档：去掉细条（窗套、线脚、瓦楞边）
            lf = np.ones(len(t), bool) if leaf_all else L[t[:, 0]] >= 200; pi_[key] = []
            for sub, m in (("", ~lf), ("~", lf)):
                if m.any(): tt = t[m]; u, inv = np.unique(tt, return_inverse=True); pk.mesh("p." + key + sub, (P[u], N[u], U[u], L[u], Cc[u], inv.ravel())); pi_[key].append([sub, int(len(u)), int(tt.size // 3)])
        def flush(key, rows, cell, v0, v1, shadow, cls):
            nonlocal o; mg = cell * .45; v0 = v0 + mg if v0 else 0; v1 = v1 + mg if v1 else 0; R = np.array([(r[0], r[1], r[2], r[3], r[4], r[5]) for r in rows]); k = np.floor(R[:, [0, 2]] / cell).astype(int) if cell else np.stack([np.arange(len(R))] * 2, 1)
            for q in np.unique(k, axis=0):
                m = (k == q).all(1); B = []
                for x, y, z, a, sc, sx in R[m]: c, d = np.cos(a) * sc, np.sin(a) * sc; B.append([c * sx, 0, d, x, 0, sc, 0, y, -d * sx, 0, c, z, 1, 1, 1, 1])
                rows_all.extend(B); groups.append([key, o, len(B), v0, v1, int(shadow), cls, "%d_%d_%d" % (int(cell), *q)]); o += len(B)
        for nm, rows in s.inst.items():
            if nm.startswith("b."):
                _, b, v, part = nm.split("."); g = s.protos["b.%s.%s" % (b, v)][part]; emit(nm, g); cell = 0 if b == "konbini" else 56.0
                if part == "main": emit(nm + "far", g, thin=.2); flush(nm, rows, cell, 0, 70, True, "main"); flush(nm + "far", rows, cell, 70, 0, True, "mainfar"); continue
                far = {"main": 0, "det": 85, "inner": 48, "roof": 0}[part]; flush(nm, rows, 0 if b == "konbini" else 56.0, 0, far, part != "inner", "roof" if part == "roof" else part)
            elif nm in s.P:
                L = s.P[nm]["lods"]; big = nm.startswith(("sakura_a", "sakura_b", "sakura_c", "sakura_g", "green", "maple", "cypress", "pine"))
                rg = [0, *TREE_R[:len(L) - 1], 0] if big else [0, *([22, 60][:len(L) - 1]), 95 if nm not in ("grass_tuft", "flower_tuft") else 45]
                for i, g in enumerate(L): emit("%s.%d" % (nm, i), g, True); flush("%s.%d" % (nm, i), rows, 48.0 if big else 36.0, rg[i], rg[i + 1], big and i < 3, "tree%d" % i if big else "plant")
            else:
                c = s.T[nm]; r = min((q for q in (30, 45, 60, 85, 120, 170) if q >= c.get("r", 60)), default=c.get("r", 60)); f = c.get("far"); emit(nm, c["g"]); flush(nm, rows, 48.0, 0, min(r, 70) if f is not None else r, r >= 45, "prop")
                if f is not None: emit(nm + ".far", f); flush(nm + ".far", rows, 48.0, min(r, 70), 0 if r > 150 else r * 2.2, True, "propfar")
        for nm, g, f, c in s.via:
            emit(nm, g); flush(nm, [(*c, 0.0, 1.0, 1.0)], 0, 0, 150 if f is not None else 0, True, "via"); groups[-1][7] = "v_%d" % (c[0] // 100)
            if f is not None: emit(nm + ".far", f); flush(nm + ".far", [(*c, 0.0, 1.0, 1.0)], 0, 150, 0, True, "viafar"); groups[-1][7] = "v_%d" % (c[0] // 100)
        pk.head["clear"] = s.clear; pk.head["protos"] = pi_; pk.head["groups"] = groups; pk.put("inst", np.round(np.array(rows_all), 4), "<f4"); s.stat = (len(pi_), len(groups), len(rows_all), sum(q[2] for v in pi_.values() for q in v))
    def report(s):
        print("模型 %d 种、组 %d、摆放 %d、模型三角 %d" % s.stat); print("缺：", s.miss)
