"""TT-01 战斗改造（2026-12-11 负责人：「把草地都清空，然后街道宽一点，居民房的布局你发挥调整一下，适配玩家在场景中战斗」）
bake.py 在读完楼、打完寺社标之后调 relayout()，改三样：楼的清单、地类图、（顺带）地形。

- 草地：绿地 / 树林全变成石板广场（地类 0 + 广场覆盖图），树一棵不种；广场上的陡坎磨缓
- 街道：路中线两边按等级退让（楼到楼：主干 ≥ 40 米、支路 28、小街 22）；挡着的小楼拆掉、大楼把伸出来的角切掉
- 居民房：小房子拆掉重摆（东麻布整片；别处 < 16 米高、< 150 平米的）
  · 东麻布（x -506~34、z 45~392）整片按战斗街区重排：中心圆形广场 + 正对铁塔的 32 米大街 + 26 / 24 / 18 / 16 米的街网，
    每个街区一种打法（两排夹后街、回字院、叠屋顶跑酷、板楼、街心广场、散屋），楼间巷子 ≥ 5 米，一部分房子带能一路跑上楼顶的外楼梯
  · 别处原来挤成一团的小房子：同一块地上换成少而大的房子，间距 8 米以上
"""
import math
import random

import cv2
import numpy as np

N, HALF = 1024, 512

# ---- 东麻布战斗街区
ARENA = (-215.0, 235.0)          # 中心广场
ARENA_R = 44.0
GRID_DEG = 17.5                  # 街网朝向（照真实的街：东西向的街往南偏 17.5 度）
BOULEVARD_W = 32.0               # 正对铁塔的大街
ZONE = [(-508, 64), (-448, 64), (-440, 58), (-400, 45), (-372, 48), (-352, 62), (-300, 92), (-214, 122), (-203, 133), (-182, 104),
        (-172, 98), (-128, 98), (-88, 84), (-77, 99), (-58, 138), (-16, 247), (25, 338), (34, 363), (30, 392), (0, 386), (-62, 380),
        (-120, 376), (-225, 361), (-279, 342), (-354, 317), (-508, 297)]
EAST_EDGE = [(-77, 99), (-58, 138), (-16, 247), (25, 338), (34, 363)]
SOUTH_EDGE = [(30, 392), (-62, 380), (-120, 376), (-225, 361), (-279, 342), (-354, 317), (-508, 297)]
STREETS_V = [(-126.0, 16.0), (-62.0, 16.0), (0.0, 26.0), (62.0, 16.0), (124.0, 16.0)]                # 东西向：(v, 宽)
STREETS_U = [(-252.0, 18.0), (-168.0, 24.0), (-84.0, 18.0), (0.0, 24.0), (84.0, 18.0), (168.0, 24.0), (252.0, 18.0)]   # 南北向：(u, 宽)
SIDEWALK = 3.0

# 真实街道的退让：(半宽, 单行半宽)
ROAD_HALF = {"trunk": (20.0, 14.0), "primary": (20.0, 14.0), "secondary": (18.0, 13.0), "tertiary": (14.0, 11.0),
             "unclassified": (11.0, 9.0), "residential": (11.0, 9.0)}
HEIGHTS = [6.8, 6.8, 10.0, 10.0, 13.2, 16.4]

# ---- 铁塔 Boss 场（12-11 负责人：「东京塔下面的房子干掉，周围一部分距离的房子调一下距离，稍微离东京塔一点距离即可……这里要做 boss 站，同时兼顾场景破坏」）
# 塔底一圈整平、清空；外面摆两圈能砸的楼。为了以后接破坏（DK 是 1 米一格、顺着世界轴的体素）：
# 新楼都是正南正北、四角在整米上、地坪和屋顶在整米高，楼和楼隔 8 米以上——完整的墙换成体素墙时严丝合缝，塌一栋不蹭隔壁
BOSS_R = 88.0                    # 空场半径（塔心起；塔脚外沿最远 71 米）
BOSS_CLEAR = 92.0                # 楼离塔心最近这么多
BOSS_FLAT, BOSS_BLEND = 150.0, 205.0     # 整平到这儿；再到这儿接回原来的地形
BOSS_Y = 18.0                    # 场地海拔（原来塔脚 18.5）
BOSS_BAND = 152.0                # 这以内 16 米以下的小楼也清掉，给两圈新楼腾地方
BOSS_GAP = 8
# 每圈：离心、间隔（弧长）、宽、深、层高挑的楼高、起始错半格、样式
BOSS_ROWS = [(104.0, 26.0, 18, 14, (10, 13, 13, 16, 19, 22), 0.0, (6, 7, 8, 3, 4)),
             (135.0, 33.0, 22, 16, (24, 27, 30, 33, 36), 0.5, (3, 4, 5, 0, 2))]


def poly_area(r):
    a = np.asarray(r, np.float64)
    x, z = a[:, 0], a[:, 1]
    return 0.5 * float(np.sum(x * np.roll(z, -1) - np.roll(x, -1) * z))


def fill(polys, n=N):
    m = np.zeros((n, n), np.uint8)
    for p in polys:
        cv2.fillPoly(m, [np.round((np.asarray(p, np.float64) + HALF) * 16).astype(np.int32)], 1, shift=4)
    return m > 0


def dil(m, r):
    k = 2 * int(r) + 1
    return cv2.dilate(m.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))) > 0


def seg_rect(p, q, hw, ext=0.0):
    d = np.asarray(q, float) - np.asarray(p, float)
    L = float(np.hypot(*d)) or 1.0
    d /= L
    n = np.array([-d[1], d[0]])
    a, b = np.asarray(p, float) - d * ext, np.asarray(q, float) + d * ext
    return [a + n * hw, b + n * hw, b - n * hw, a - n * hw]


def dist_line(pt, line):
    best = 1e9
    for (x0, z0), (x1, z1) in zip(line[:-1], line[1:]):
        dx, dz = x1 - x0, z1 - z0
        t = max(0.0, min(1.0, ((pt[0] - x0) * dx + (pt[1] - z0) * dz) / (dx * dx + dz * dz)))
        best = min(best, math.hypot(pt[0] - x0 - dx * t, pt[1] - z0 - dz * t))
    return best


def clip_half(poly, o, n, d):
    """留下 (p - o)·n ≥ d 的那半"""
    out = []
    k = len(poly)
    f = [(p[0] - o[0]) * n[0] + (p[1] - o[1]) * n[1] - d for p in poly]
    for i in range(k):
        p, q, a, b = poly[i], poly[(i + 1) % k], f[i], f[(i + 1) % k]
        if a >= 0:
            out.append(p)
        if (a >= 0) != (b >= 0):
            t = a / (a - b)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


def exempt(b):
    return bool(b.get("temple") or b.get("mori"))


# ================================================================ 铁塔 Boss 场

def boss_ground(T, tower):
    """塔底整平：BOSS_FLAT 以内一个高度，往外缓缓接回原来的坡"""
    k = np.arange(N + 1, dtype=np.float32) - HALF
    X, Z = np.meshgrid(k, k)
    w = np.clip((BOSS_BLEND - np.hypot(X - tower[0], Z - tower[1])) / (BOSS_BLEND - BOSS_FLAT), 0.0, 1.0)
    w = w * w * (3 - 2 * w)
    T.core[:] = T.core * (1 - w) + BOSS_Y * w


def poly_dist(poly, pt):
    """点到多边形的距离（在里面 = 0）"""
    d = cv2.pointPolygonTest(np.asarray(poly, np.float32).reshape(-1, 1, 2), (float(pt[0]), float(pt[1])), True)
    return max(0.0, -d)


def ang_diff(a, b):
    return abs((a - b + math.pi) % math.tau - math.pi)


def boss_ring(bd, allowed, tower, gates, stats):
    """塔外两圈楼：里圈 10~22 米（Boss 一下能砸塌的），外圈 24~36 米（围出天际线）。朝场子的街口留空"""
    rnd = bd.rnd
    out = []
    tower = np.asarray(tower, float)
    for row, (rc, pitch, w, d, hs, off, styles) in enumerate(BOSS_ROWS):
        n = int(math.tau * rc / pitch)
        last = None
        for k in range(n):
            a0 = math.tau * (k + off) / n
            if any(ang_diff(a0, g) * rc < half + w / 2 for g, half in gates):
                continue
            hit = None
            for dr in (0.0, 3.0, 6.0, 9.0, 12.0):
                for da in (0.0, 4.0, -4.0, 8.0, -8.0):
                    a = a0 + da / rc
                    c = tower + (rc + dr) * np.array([math.cos(a), math.sin(a)])
                    # 长边顺着圈（取离得近的那个世界轴），四角落在整米上
                    hw, hd = (w, d) if abs(math.sin(a)) > abs(math.cos(a)) else (d, w)
                    x0, z0 = round(float(c[0]) - hw / 2), round(float(c[1]) - hd / 2)
                    poly = [(x0, z0), (x0 + hw, z0), (x0 + hw, z0 + hd), (x0, z0 + hd)]
                    if poly_dist(poly, tower) < BOSS_CLEAR or not bd.ok(poly, allowed, 0.999):
                        continue
                    hit = poly
                    break
                if hit:
                    break
            if not hit:
                continue
            h = rnd.choice([x for x in hs if x != last])
            last = h
            bd.house(hit, h, rnd.choice(styles))
            b = bd.blds[-1]
            b["boss_row"] = row
            allowed[dil(fill([hit]), BOSS_GAP)] = False
            stats["塔边新楼"] += 1
            out.append({"row": row, "x0": hit[0][0], "z0": hit[0][1], "x1": hit[2][0], "z1": hit[2][1], "base": BOSS_Y, "top": BOSS_Y + h, "b": b})
    return out


# ================================================================ 真实街道拓宽

def real_roads(C, A, zone):
    """OSM 的车行路 → [(折线, 半宽)]（关卡坐标；不要隧道 / 高架 / 整条在重排区里的）"""
    rs = C.Rasterizer(A)
    out = []
    for el in C.load_osm(A):
        t = el.get("tags", {})
        kind = t.get("highway", "").replace("_link", "")
        if el["type"] != "way" or kind not in ROAD_HALF:
            continue
        if t.get("tunnel") not in (None, "no") or t.get("bridge") not in (None, "no"):
            continue
        pts = [(x - HALF, y - HALF) for x, y in rs.points(el.get("geometry", []))]
        hw = ROAD_HALF[kind][1 if t.get("oneway") == "yes" else 0]
        if kind in ("residential", "unclassified", "tertiary"):
            ins = [0 <= int(x + HALF) < N and 0 <= int(z + HALF) < N and zone[int(z + HALF), int(x + HALF)] for x, z in pts]
            if sum(ins) > 0.6 * len(ins):
                continue
        out.append((pts, hw))
    return out


def carve(blds, roads, corridor, stats):
    segs = [(p, q, hw) for pts, hw in roads for p, q in zip(pts[:-1], pts[1:]) if math.dist(p, q) > 0.5]
    keep = []
    for b in blds:
        if exempt(b) or b["holes"]:
            keep.append(b)
            continue
        m = fill([b["outer"]])
        area = int(m.sum())
        if area == 0:
            keep.append(b)
            continue
        f = float((m & corridor).sum()) / area
        if f < 0.02:
            keep.append(b)
            continue
        small = area < 500 and b["h"] < 28
        if small and f > 0.25:
            stats["街道拓宽拆楼"] += 1
            continue
        o = np.asarray(b["outer"], float)
        c = o.mean(0)
        lo, hi = o.min(0) - 24, o.max(0) + 24
        poly = [tuple(p) for p in b["outer"]]
        dead = False
        for p, q, hw in segs:
            if max(p[0], q[0]) < lo[0] or min(p[0], q[0]) > hi[0] or max(p[1], q[1]) < lo[1] or min(p[1], q[1]) > hi[1]:
                continue
            if (m & fill([seg_rect(p, q, hw)])).sum() < 0.015 * area:
                continue
            d = np.asarray(q, float) - np.asarray(p, float)
            d /= np.hypot(*d)
            n = np.array([-d[1], d[0]])
            s = float((c - np.asarray(p)) @ n)
            if abs(s) < 3.0:
                dead = True
                break
            if s < 0:
                n = -n
            poly = clip_half(poly, p, n, hw)
            if len(poly) < 3:
                dead = True
                break
        r = 0.0 if dead else abs(poly_area(poly)) / max(abs(poly_area(b["outer"])), 1e-6)
        if r >= (0.7 if b["h"] >= 60 else 0.45):
            b["outer"] = poly
            stats["街道拓宽切楼"] += 1
            keep.append(b)
        elif b["h"] >= 60:
            keep.append(b)
        else:
            stats["街道拓宽拆楼"] += 1
    return keep


# ================================================================ 重排

class Builder:
    def __init__(self, T, rnd):
        self.T, self.rnd = T, rnd
        self.blds, self.props, self.stairs = [], [], []

    def ok(self, poly, allowed, need=0.97):
        p = np.asarray(poly)
        if p.min() < -HALF + 3 or p.max() > HALF - 3:
            return False
        m = fill([poly])
        return m.any() and float(allowed[m].mean()) >= need

    def house(self, poly, h, style):
        m = fill([poly])
        g = float(np.median(self.T.core[:N, :N][m]))
        self.blds.append({"outer": [(float(x), float(z)) for x, z in poly], "holes": [], "h": float(h), "src": "new", "name": "", "style": style})
        return g

    def box(self, c, ux, hu, hv, y0, top, mat="stair"):
        """props：朝向 ux 的方块，底 y0、顶 top（海拔）"""
        self.props.append({"c": (float(c[0]), float(c[1])), "u": (float(ux[0]), float(ux[1])), "hu": hu, "hv": hv, "y0": float(y0), "y1": float(top), "mat": mat})


def rect(c, u, hu, hv):
    c, u = np.asarray(c, float), np.asarray(u, float)
    v = np.array([-u[1], u[0]])
    return [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]


def zone_layout(bd, allowed, kept_d, styles, stats):
    """东麻布：一个个街区摆房子。allowed = 能盖房的格子（街区里、离街 1.5 米、不压广场 / 大街 / 留下的楼）"""
    th = math.radians(GRID_DEG)
    U, V = np.array([math.cos(th), math.sin(th)]), np.array([-math.sin(th), math.cos(th)])
    O = np.array(ARENA)
    rnd = bd.rnd

    def pos(u, v):
        return O + U * u + V * v

    def put(u, v, w, d, h, stair=0):
        """中心 (u, v)、宽 w（顺 u）、深 d（顺 v）的房子；摆不下就劈成两半、再不行缩小试。stair ±1 = 在 v 正 / 负那面贴外楼梯"""
        tries = [(u, v, w, d)]
        if w >= 20:
            tries += [(u - w / 4 - 1.5, v, w / 2 - 3, d), (u + w / 4 + 1.5, v, w / 2 - 3, d)]
        tries += [(u, v, w * 0.75, d * 0.8), (u - w * 0.18, v, w * 0.6, d * 0.8), (u + w * 0.18, v, w * 0.6, d * 0.8)]
        for k, (uu, vv, ww, dd) in enumerate(tries):
            if ww < 8 or dd < 7:
                continue
            c = pos(uu, vv)
            poly = rect(c, U, ww / 2, dd / 2)
            if not bd.ok(poly, allowed):
                continue
            g = bd.house(poly, h, rnd.choice(styles))
            allowed[dil(fill([poly]), 4)] = False
            stats["新房子"] += 1
            if stair:
                stairs(uu, vv, ww, dd, g, h, stair)
            if not (w >= 20 and k == 1):
                return True
        return False

    def fillers(cu, cv, a, b):
        """被大街 / 圆形广场斜切掉一块的街区：标准花样摆完以后，剩下的空当再试着补小房子（楼距照样 ≥ 5 米）"""
        nu, nv = max(int(2 * a // 9), 1), max(int(2 * b // 9), 1)
        got = 0
        for qj in range(nv):
            for qi in range(nu):
                if got >= 5:
                    return
                uu, vv = cu - a + (qi + 0.5) * 2 * a / nu, cv - b + (qj + 0.5) * 2 * b / nv
                poly = rect(pos(uu, vv), U, 6.0, 5.0)
                if bd.ok(poly, inner) and bd.ok(poly, allowed):
                    put(uu, vv, 12, 10, H())
                    got += 1

    def stairs(u, v, w, d, g, h, side):
        # 从梯脚那儿的地面（不是楼的地坪：街面可能低一截）匀着分到屋顶，一级 ≤ 1.05 米
        run = 1.25
        s0 = u - w / 2 + 0.5
        foot = pos(s0 - 0.6, v + side * (d / 2 + 1.3))
        g0 = bd.T.at(float(foot[0]), float(foot[1]))
        n = int(math.ceil((g + h - g0) / 1.05)) - 1
        rise = (g + h - g0) / (n + 1)
        if n * run > w - 1.0:
            return
        # 梯脚前 4 米、梯子占的地方都得空着（别的房子 / 街外的坎）
        if not bd.ok(rect(pos(s0 + n * run / 2 - 1.0, v + side * (d / 2 + 1.9)), U, n * run / 2 + 1.0, 0.9), ~fill([b["outer"] for b in bd.blds]), 0.8):
            return
        top = pos(s0 + (n - 0.5) * run, v + side * (d / 2 + 1.3))
        bd.stairs.append({"x": float(foot[0] - U[0] * 1.5), "z": float(foot[1] - U[1] * 1.5), "ux": float(U[0]), "uz": float(U[1]), "len": n * run + 1.5,
                          "rx": float(-V[0] * side), "rz": float(-V[1] * side), "roof": float(g + h), "tx": float(top[0]), "tz": float(top[1])})
        for k in range(n):
            # 每一级是从地面起的一整块（底下不空），越靠里越高
            c = pos(s0 + (k + 0.5) * run, v + side * (d / 2 + 1.3))
            bd.box(c, U, run / 2, 1.3, min(g, g0) - 0.8, g0 + (k + 1) * rise)
        stats["外楼梯"] += 1

    def H():
        return rnd.choice(HEIGHTS)

    edges_u = [(-340.0, 0.0)] + STREETS_U + [(340.0, 0.0)]
    edges_v = [(-190.0, 0.0)] + STREETS_V + [(190.0, 0.0)]
    cyc = ["rows", "yard", "steps", "slab", "rows", "scatter", "yard", "plaza", "steps", "rows", "slab"]
    k = 0
    for j in range(len(edges_v) - 1):
        v0, v1 = edges_v[j][0] + edges_v[j][1] / 2, edges_v[j + 1][0] - edges_v[j + 1][1] / 2
        for i in range(len(edges_u) - 1):
            u0, u1 = edges_u[i][0] + edges_u[i][1] / 2, edges_u[i + 1][0] - edges_u[i + 1][1] / 2
            cu, cv, W, D = (u0 + u1) / 2, (v0 + v1) / 2, u1 - u0, v1 - v0
            if W < 24 or D < 20:
                continue
            if not bd_any(allowed, [pos(u0, v0), pos(u1, v0), pos(u1, v1), pos(u0, v1)]):
                continue
            kind = cyc[k % len(cyc)]
            k += 1
            n0 = stats["新房子"]
            # 院子 / 后街的空地不让补房子占掉：离街 14 米以内才补
            inner = dil(fill([rect(pos(cu, cv), U, W / 2, D / 2)]), 0) & ~fill([rect(pos(cu, cv), U, max(W / 2 - 16, 1), max(D / 2 - 15, 1))])
            a, b = W / 2 - 3.2, D / 2 - 3.2
            if kind == "rows":
                # 两排房夹一条后街（≥ 14 米）
                w = (2 * a - 2 * 5.0) / 3
                for q in range(3):
                    uu = cu - a + w / 2 + q * (w + 5.0)
                    put(uu, cv - b + 6.0, w, 12, H(), stair=1 if q != 1 else 0)
                    put(uu, cv + b - 6.0, w, 12, H(), stair=-1 if q == 1 else 0)
            elif kind == "yard":
                # 回字院：南北两条各开一个 9 米口，东头封住、西头敞开
                w = (2 * a - 9) / 2
                for s in (-1, 1):
                    put(cu - a + w / 2, cv + s * (b - 5.0), w, 10, rnd.choice([6.8, 10.0]), stair=-s)
                    put(cu + a - w / 2, cv + s * (b - 5.0), w, 10, rnd.choice([10.0, 13.2]))
                put(cu + a - 5.0, cv, 10, max(2 * b - 20 - 8, 7.5), 6.8)
            elif kind == "steps":
                # 叠屋顶：2.2 米一阶的屋顶绕一圈往上跑（起跳 + 攀得上），中间留院子
                hs = [3.4, 5.6, 7.8, 10.0, 12.2, 14.4]
                w = (2 * a - 2 * 2.2) / 3
                slots = [(-1, -1), (0, -1), (1, -1), (1, 1), (0, 1), (-1, 1)]
                for (su, sv), h in zip(slots, hs):
                    put_raw(bd, allowed, pos(cu + su * (w + 2.2), cv + sv * (b - 5.5)), U, w, 11, h, rnd.choice(styles), stats)
                allowed[dil(fill([rect(pos(cu, cv), U, a, b)]), 1)] = False
            elif kind == "slab":
                put(cu, cv - b + 6.5, 2 * a - 8, 13, rnd.choice([20.0, 24.0, 28.0]))
                put(cu - a + 8, cv + b - 5.0, 16, 10, 6.8, stair=-1)
                put(cu + a - 8, cv + b - 5.0, 16, 10, 10.0)
            elif kind == "scatter":
                nu = max(int((2 * a + 8) // 22), 1)
                for q in range(nu):
                    uu = cu - a + (q + 0.5) * (2 * a / nu)
                    for s in (-1, 1):
                        put(uu, cv + s * (b - 6.5), 13.5, 12, H(), stair=-s if (q + s) % 2 else 0)
            else:
                # 街心广场：四角几堵 1.9 米的掩体墙 + 两个小亭
                for su, sv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    cover(bd, allowed, pos(cu + su * a * 0.55, cv + sv * b * 0.55), U if su * sv > 0 else V, 3.2, 0.7, 1.9, stats)
                put(cu - a + 5, cv, 8, 7.5, 3.4)
                put(cu + a - 5, cv, 8, 7.5, 3.4)
            if kind != "plaza" and stats["新房子"] - n0 < 7:
                fillers(cu, cv, a, b)
    # 中心广场：一圈六块掩体石（离心 31 米，留出进出的口）
    free = np.ones((N, N), bool)
    for q in range(6):
        a_ = math.tau * (q + 0.5) / 6 + math.radians(8)
        r = np.array([math.cos(a_), math.sin(a_)])
        cover(bd, free, O + r * 31.0, np.array([-r[1], r[0]]), 3.0, 0.8, 1.9, stats)


def bd_any(allowed, poly):
    m = fill([poly])
    return m.any() and allowed[m].sum() > 250


def put_raw(bd, allowed, c, U, w, d, h, style, stats):
    poly = rect(c, U, w / 2, d / 2)
    if bd.ok(poly, allowed):
        bd.house(poly, h, style)
        bd.blds[-1]["clean"] = True          # 屋顶跑酷用：屋顶不放东西
        stats["新房子"] += 1


def cover(bd, allowed, c, u, hu, hv, h, stats):
    poly = rect(c, u, hu, hv)
    if not bd.ok(poly, allowed, 0.9):
        return
    g = bd.T.at(float(c[0]), float(c[1]))
    bd.box(c, u, hu, hv, g - 0.8, g + h, "cover")
    stats["掩体"] += 1


def infill(bd, region, houses, styles, stats):
    """别处：原来挤着小房子的地块（region）里，按那块的朝向摆 14×12 的房子、间距 8~9 米"""
    n, lab, st, _ = cv2.connectedComponentsWithStats(region.astype(np.uint8), connectivity=4)
    for k in range(1, n):
        if st[k][4] < 170:
            continue
        comp = lab == k
        hist = np.zeros(90)
        for b in houses:
            o = np.asarray(b["outer"])
            c = np.clip((o.mean(0) + HALF).astype(int), 0, N - 1)
            if not comp[c[1], c[0]]:
                continue
            for p, q in zip(o, np.roll(o, -1, 0)):
                L = math.dist(p, q)
                if L > 3:
                    hist[int(math.degrees(math.atan2(q[1] - p[1], q[0] - p[0])) % 90)] += L
        sm = np.convolve(np.r_[hist, hist, hist], np.ones(7) / 7, "same")[90:180]
        th = math.radians(float(np.argmax(sm)))
        U = np.array([math.cos(th), math.sin(th)])
        V = np.array([-U[1], U[0]])
        x, y, w, h, _a = st[k]
        c0 = np.array([x + w / 2 - HALF, y + h / 2 - HALF])
        R = int(math.hypot(w, h) / 2 / 17) + 1
        best = []
        dt = cv2.distanceTransform(comp.astype(np.uint8), cv2.DIST_L2, 5)
        for ou in (0.0, 4.5, 9.5, 14.0):
            for ov in (0.0, 4.5, 9.0, 13.5):
                got = []
                for i in range(-R, R + 1):
                    for j in range(-R, R + 1):
                        c = c0 + U * (i * 19.0 + ou) + V * (j * 18.0 + ov)
                        ci = (c + HALF).astype(int)
                        if ci.min() < 8 or ci.max() > N - 9 or dt[ci[1], ci[0]] < 4.0:
                            continue
                        poly = rect(c, U, 6.2, 5.2)
                        if bd.ok(poly, comp, 0.94):
                            got.append(poly)
                if len(got) > len(best):
                    best = got
        for poly in best:
            bd.house(poly, bd.rnd.choice(HEIGHTS), bd.rnd.choice(styles))
            stats["新房子"] += 1


# ================================================================ 入口

def relayout(C, A, T, blds, lu, tower_xz, styles, rnd):
    """→ dict(blds, lu, plaza, zone, paint, props, stats, streets, arena, boss)；T.core 会就地磨平广场上的陡坎、整平塔底"""
    stats = {"拆掉的小房子": 0, "街道拓宽拆楼": 0, "街道拓宽切楼": 0, "新房子": 0, "外楼梯": 0, "掩体": 0, "塔边拆楼": 0, "塔边新楼": 0}
    tx, tz, t_ang = tower_xz[0], tower_xz[1], tower_xz[2]
    tower_xz = (tx, tz)
    boss_ground(T, tower_xz)
    gk = np.arange(N, dtype=np.float32) + 0.5 - HALF
    tr = np.hypot(*(m - c for m, c in zip(np.meshgrid(gk, gk), tower_xz)))     # 每格离塔心几米
    boss_m = tr < BOSS_R
    zone = fill([ZONE])
    lu = lu.copy()

    # ---- 草地清空：绿地 / 树林 → 石板广场
    plaza = (lu == 2) | (lu == 7)
    lu[plaza] = 0

    # ---- 拆小房子
    houses, keep = [], []
    for b in blds:
        o = np.asarray(b["outer"])
        c = o.mean(0)
        ci = np.clip((c + HALF).astype(int), 0, N - 1)
        area = abs(poly_area(b["outer"]))
        in_zone = bool(zone[ci[1], ci[0]])
        dt_ = poly_dist(b["outer"], tower_xz)
        if not exempt(b) and (dt_ < BOSS_CLEAR or (dt_ < BOSS_BAND and b["h"] < 16 and not in_zone)):
            stats["塔边拆楼"] += 1
        elif exempt(b):
            keep.append(b)
        elif in_zone:
            # 重排区里只留街面上的高楼（沿樱田通 / 南边大路的天际线）
            front = dist_line(c, EAST_EDGE) < 50 or dist_line(c, SOUTH_EDGE) < 42
            (keep if b["h"] >= 80 or (b["h"] >= 28 and front) else houses).append(b)
        elif b["h"] < 16 and area < 150:
            houses.append(b)
        else:
            keep.append(b)

    # ---- 战斗街区的街
    th = math.radians(GRID_DEG)
    U, V, O = np.array([math.cos(th), math.sin(th)]), np.array([-math.sin(th), math.cos(th)]), np.array(ARENA)
    to_t = np.asarray(tower_xz, float) - O
    to_t /= np.hypot(*to_t)
    lines = [(O + U * -340 + V * v, O + U * 340 + V * v, w) for v, w in STREETS_V]
    lines += [(O + U * u + V * -200, O + U * u + V * 200, w) for u, w in STREETS_U]
    lines.append((O - to_t * 260, O + to_t * 215, BOULEVARD_W))
    zone_x = dil(zone, 13)
    streets = np.zeros((N, N), bool)
    asph = np.zeros((N, N), bool)
    for p, q, w in lines:
        streets |= fill([seg_rect(p, q, w / 2)])
        asph |= fill([seg_rect(p, q, w / 2 - SIDEWALK)])
    disk = np.zeros((N, N), np.uint8)
    cv2.circle(disk, (int((O[0] + HALF) * 16), int((O[1] + HALF) * 16)), int(ARENA_R * 16), 1, -1, shift=4)
    disk = disk > 0
    streets = (streets & zone_x) | disk
    asph = asph & zone_x & ~disk

    # ---- 真实街道拓宽
    roads = real_roads(C, A, zone)
    corridor, road_new = np.zeros((N, N), bool), np.zeros((N, N), bool)
    for pts, hw in roads:
        for p, q in zip(pts[:-1], pts[1:]):
            corridor |= fill([seg_rect(p, q, hw, hw * 0.35)])
            road_new |= fill([seg_rect(p, q, hw - 4.0, (hw - 4.0) * 0.35)])
    stats["拆掉的小房子"] = len(houses)
    keep = carve(keep, roads, corridor, stats)
    # 留下的楼压着战斗街区的街 / 广场 → 拆
    k2 = []
    for b in keep:
        m = fill([b["outer"]])
        if not exempt(b) and m.any() and float((m & streets).sum()) / m.sum() > 0.08:
            stats["街道拓宽拆楼"] += 1
        else:
            k2.append(b)
    keep = k2
    kept_m = fill([b["outer"] for b in keep])

    # ---- 摆新房子
    bd = Builder(T, rnd)
    allowed = zone & ~dil(streets, 1) & ~dil(kept_m, 6) & ~corridor
    zone_layout(bd, allowed, None, styles, stats)
    hm = fill([b["outer"] for b in houses])
    k9 = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))
    region = cv2.morphologyEx((hm & ~zone_x).astype(np.uint8), cv2.MORPH_CLOSE, k9) > 0
    old_road = (lu == 3) | (lu == 5) | (lu == 1)
    region &= ~dil(kept_m, 5) & ~corridor & ~plaza & ~zone_x & ~dil(old_road, 1)
    region = cv2.morphologyEx(region.astype(np.uint8), cv2.MORPH_OPEN, np.ones((6, 6), np.uint8)) > 0
    infill(bd, region, houses, styles, stats)
    # ---- 铁塔 Boss 场：两圈楼（东麻布擂台、增上寺两头各留一个 26 米宽的口；别的口是本来就有的大路）+ 塔脚的墩子 + 掩体
    a_arena = math.atan2(O[1] - tz, O[0] - tx)
    a_zojoji = math.atan2(128.0 - tz, 405.0 - tx)
    gates = [(a_arena, 13.0), (a_zojoji, 13.0)]
    ring_ok = (tr < BOSS_BAND + 8) & (tr >= BOSS_CLEAR) & ~dil(fill([b["outer"] for b in keep + bd.blds]), BOSS_GAP) & ~dil(old_road, 3) & ~road_new & ~zone
    ring = boss_ring(bd, ring_ok, tower_xz, gates, stats)
    tu, tv = np.array([math.cos(t_ang), math.sin(t_ang)]), np.array([-math.sin(t_ang), math.cos(t_ang)])
    tc = np.array(tower_xz)
    for su, sv in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        for hw_, y1_ in ((9.0, 0.5), (7.6, 1.1)):
            bd.box(tc + tu * su * 44.0 + tv * sv * 44.0, tu, hw_, hw_, BOSS_Y - 1.0, BOSS_Y + y1_, "stair")
    free = np.ones((N, N), bool)
    for q in range(8):
        a_ = t_ang + math.tau * (q + 0.5) / 8
        if any(ang_diff(a_, g) < 0.22 for g, _ in gates):
            a_ += 0.30                  # 别堵着街口
        r_ = np.array([math.cos(a_), math.sin(a_)])
        cover(bd, free, tc + r_ * 76.0, np.array([-r_[1], r_[0]]), 3.4, 0.9, 1.9, stats)
    all_b = keep + bd.blds
    bmask = fill([b["outer"] for b in all_b])

    # ---- 地类：重排区先清成空地，再画新街；真实街道加宽；楼的格子按新楼重画
    water = lu == 1
    bridge = lu == 5
    lu[(lu == 6)] = 0
    lu[zone] = 0
    lu[(road_new & ~zone & ~water & ~bridge)] = 3
    lu[asph & ~water & ~bridge] = 3
    lu[bmask & ~bridge] = 6
    plaza |= disk
    # Boss 场：路到场边为止，里头全铺成石板
    lu[boss_m & ~water & ~bridge & (lu != 6)] = 0
    plaza |= boss_m
    # 增上寺大殿前的院子（出生点）：里头的车道铺成石板，跟院子连成一整片
    yard = np.zeros((N, N), np.uint8)
    cv2.circle(yard, (398 + HALF, 126 + HALF), 44, 1, -1)
    yard = (yard > 0) & (lu == 3)
    lu[yard] = 0
    plaza |= yard
    plaza &= ~((lu == 3) | (lu == 5) | (lu == 1)) & ~(zone & ~disk)

    # ---- 广场上的陡坎磨缓（离楼、路远的地方）
    w = cv2.GaussianBlur((cv2.erode((plaza & ~dil(bmask, 3) & ~disk).astype(np.uint8), np.ones((5, 5), np.uint8))).astype(np.float32), (0, 0), 4.0)
    w = np.pad(np.clip(w * 1.2, 0, 1), ((0, 1), (0, 1)), mode="edge")
    T.core[:] = T.core * (1 - w) + cv2.GaussianBlur(T.core, (0, 0), 7.0) * w

    # ---- 路面的漆：0.5 米一格的距离场（先按 0.25 米画线，128 = 线边、±1 米）——近看也是锐利的线
    S = 4
    real, newp = np.zeros((N * S, N * S), np.uint8), np.zeros((N * S, N * S), np.uint8)

    def px(p):
        return int(round((p[0] + HALF) * S * 16)), int(round((p[1] + HALF) * S * 16))

    def dashes(img, p, q, on=5.0, off=6.0, s0=0.0):
        """一段虚线，返回下一段该从哪儿接（折线的虚线不断）"""
        p, q = np.asarray(p, float), np.asarray(q, float)
        L = float(np.hypot(*(q - p)))
        d = (q - p) / max(L, 1e-6)
        s = s0
        while s < L:
            a, b = max(s, 0.0), min(s + on, L)
            if b > a:
                cv2.line(img, px(p + d * a), px(p + d * b), 1, 1, cv2.LINE_8, 4)
            s += on + off
        return s - L if s - L <= off else s - L
    for pts, hw in roads:
        s0 = 0.0
        for p, q in zip(pts[:-1], pts[1:]):
            s0 = dashes(real, p, q, s0=s0)
            if s0 > 6.0:
                s0 -= 11.0
    for p, q, wd in lines:
        dashes(newp, p, q)
    nb = np.array([-to_t[1], to_t[0]])
    for s in (-1, 1):
        o = nb * s * (BOULEVARD_W / 2 - SIDEWALK - 5.5)
        dashes(newp, O - to_t * 260 + o, O + to_t * 215 + o, 2.5, 3.5)
    up = lambda m: cv2.resize(m.astype(np.uint8), (N * S, N * S), interpolation=cv2.INTER_NEAREST) > 0
    # 路口中间不画中线：任意两条新街相交的地方挖掉
    cross = np.zeros((N, N), np.uint8)
    for p, q, w in lines:
        cross += fill([seg_rect(p, q, w / 2 + 1.0)]).astype(np.uint8)
    big = np.where(up(zone_x), np.where(up((cross >= 2) | disk), 0, newp), real).astype(np.uint8)
    big[~up((lu == 3) | (lu == 5))] = 0
    sd = np.where(big > 0, 0.07, 0.0) + np.where(big > 0, cv2.distanceTransform(big, cv2.DIST_L2, 5), -cv2.distanceTransform(1 - big, cv2.DIST_L2, 5)) / S
    sd = np.clip(sd, -1.0, 1.0).reshape(N * 2, 2, N * 2, 2).mean(axis=(1, 3))
    paint = np.clip(np.round(128 + sd * 127), 0, 255).astype(np.uint8)

    tl = math.dist(ARENA, tower_xz)
    return {"blds": all_b, "lu": lu, "disk": disk, "asph": asph, "U": U, "V": V, "O": O, "to_t": to_t, "lines": lines, "plaza": plaza, "zone": zone_x, "paint": paint, "props": bd.props, "stairs": bd.stairs, "stats": stats,
            "streets": [[float(p[0]), float(p[1]), float(q[0]), float(q[1]), w] for p, q, w in lines],
            "arena": {"x": O[0], "z": O[1], "r": ARENA_R, "tower_dist": tl}, "street_mask": streets,
            "boss": {"x": tx, "z": tz, "y": BOSS_Y, "r": BOSS_R, "clear": BOSS_CLEAR, "flat": BOSS_FLAT, "ang": t_ang, "gates": [g for g, _ in gates], "ring": ring}, "boss_mask": boss_m}


def build_props(props, T, tiles, solid, mesh_cls, tile_m, u2):
    """外楼梯 / 掩体：方块进楼的网格；碰撞按格子中心落在哪一块里算（楼梯一级一级不会漏格）"""
    for p in props:
        (cx, cz), (ux, uz), hu, hv, y0, y1 = p["c"], p["u"], p["hu"], p["hv"], p["y0"], p["y1"]
        key = (int(math.floor((cx + HALF) / tile_m)), int(math.floor((cz + HALF) / tile_m)))
        m = tiles.setdefault(key, mesh_cls())
        axes = ((ux, 0.0, uz), (0.0, 1.0, 0.0), (-uz, 0.0, ux))
        m.box((cx, (y0 + y1) / 2, cz), (hu, (y1 - y0) / 2, hv), u2[p["mat"]], axes)
        R = int(hu + hv) + 2
        for j in range(int(cz + HALF) - R, int(cz + HALF) + R + 1):
            for i in range(int(cx + HALF) - R, int(cx + HALF) + R + 1):
                if not (0 <= i < N and 0 <= j < N):
                    continue
                dx, dz = i + 0.5 - HALF - cx, j + 0.5 - HALF - cz
                if abs(dx * ux + dz * uz) <= hu + 0.01 and abs(-dx * uz + dz * ux) <= hv + 0.01:
                    solid[j, i] = np.fmax(solid[j, i], y1)


def reachable(T, solid, start):
    """从 start 用走的能到的格子（相邻格落差 ≤ 1.2 米；往下随便跳）→ bool 图"""
    from collections import deque
    g = T.core[:N, :N]
    h = np.where(np.isnan(solid), g, np.fmax(solid, g))
    seen = np.zeros((N, N), bool)
    s = (int(start[1] + HALF), int(start[0] + HALF))
    seen[s] = True
    dq = deque([s])
    hl = h.tolist()
    while dq:
        j, i = dq.popleft()
        a = hl[j][i]
        for dj, di in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            y, x = j + dj, i + di
            if 20 <= y < N - 20 and 20 <= x < N - 20 and not seen[y, x] and hl[y][x] - a <= 1.2:
                seen[y, x] = True
                dq.append((y, x))
    return seen
