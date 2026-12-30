"""MC-01 樱丘街区 · 布局：街道中心线、地界、各排房子的地块。世界坐标（原点 = 涩谷全向路口，x 东 z 南，米）。
   A 坡道 + 公园 + 西住宅 + 坡东店铺（环路以南、z=366 以北）；B 商店街（187 米塔东侧）；D 路口南边的小巷街块。"""
import sys, os
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, HERE + "/../city_coast"]
import numpy as np, grid
from fields import *

S = .25                                  # 距离场格距
NAT = None
def nat():
    """原地形（轻微抹平）"""
    global NAT
    if NAT is None: import cv2; NAT = cv2.GaussianBlur(grid.terr(), (0, 0), 1.2)
    return NAT
def bil(A, x, z, x0=-1023.5, z0=-1023.5, s=1.0):
    fx, fz = (np.asarray(x) - x0) / s, (np.asarray(z) - z0) / s; i = np.clip(np.floor(fx).astype(int), 0, A.shape[1] - 2); j = np.clip(np.floor(fz).astype(int), 0, A.shape[0] - 2); a = np.clip(fx - i, 0, 1); b = np.clip(fz - j, 0, 1)
    return (A[j, i] * (1 - a) + A[j, i + 1] * a) * (1 - b) + (A[j + 1, i] * (1 - a) + A[j + 1, i + 1] * a) * b

# ---------------------------------------------------------------- 街道：名 → 中心线、半宽、路缘高、左右人行道宽（行进方向的左 / 右）
# 全城街道规范（楼到楼）：A 主干道 36–42 m；B 次干道 26–30 m；C 支路 16–20 m；D 步行巷 ≥ 8 m。
#   坡道 main（B 级下沿）：车行道 13 m（车道 3.75 + 白线 + 红色自行车道 1.7 + 路肩 / 侧沟）+ 东人行道 5.5 + 西人行道 7.4（商店街）/ 5.5（公园挡墙前），楼到楼：商店街 26 m、公园挡墙段 24 m。
#   巷子（D 级）：路面 8 m（半宽 4.0），两侧各留 STRIP 宽的檐下 / 花池带，房子临街线 = 中心线 ± (hw + STRIP)，楼到楼 9.6 m。
# 下面所有的临街线、摆件偏移都从这里读，别再写死数字。
STRIP = .8
MAIN = smooth([(57, 250), (53.5, 272), (46, 294), (34, 315), (20, 335), (9.5, 356), (4.5, 378), (3, 400), (3, 440), (3, 480)], 2.0, 60)
STREETS = {
    "main": dict(p=MAIN, hw=6.5, curb=.15, side=(5.5, 7.4), park=5.5, lane=3.75, bike=1.7),        # 往南走：左 = 东、右 = 西；park = 公园挡墙前那段西人行道宽
    "w1": dict(p=[(9, 361), (-12, 365.2), (-124, 366.2)], hw=4.0, curb=.03, side=(0, 0)),
    "e1": dict(p=[(8, 359), (26, 363), (44, 367), (124, 367)], hw=4.0, curb=.03, side=(0, 0)),
    "w3": dict(p=[(-31, 365.4), (-32.5, 335), (-34.5, 300), (-38, 250)], hw=4.0, curb=.03, side=(0, 0)),
    "w4": dict(p=[(-34.5, 300), (-124, 300)], hw=4.0, curb=.03, side=(0, 0)),
    "w5": dict(p=[(-32.6, 333), (-124, 333)], hw=4.0, curb=.03, side=(0, 0)),
    "e6": dict(p=[(124, 318), (80, 318), (69, 323), (64, 336), (62, 367)], hw=4.0, curb=.03, side=(0, 0)),
    "b9": dict(p=[(-31, 365.4), (-31, 480)], hw=4.0, curb=.03, side=(0, 0)),
    "d7": dict(p=[(58, 480), (58, 600)], hw=4.0, curb=.03, side=(0, 0)),
    "d8": dict(p=[(0, 541), (124, 541)], hw=4.0, curb=.03, side=(0, 0)),
}
for _k, _v in STREETS.items(): _v["p"] = np.asarray(_v["p"], float) if _k == "main" else smooth(_v["p"], 2.0, 25 if _k not in ("e6", "e1") else 60)
MHW = STREETS["main"]["hw"]; ME, MW = STREETS["main"]["side"]; MPK = STREETS["main"]["park"]      # 半宽、东 / 西人行道、公园段西人行道
MLANE, MBIKE = STREETS["main"]["lane"], STREETS["main"]["bike"]

# ---------------------------------------------------------------- 我们接管的两块地（外缘 = 老马路的路缘石线）
R0 = 268.7; XW, XE, ZS = -112.2, 112.2, 466.3; CORE = (19.0, 373.6)      # CORE：保留的核心楼街块的左上角
AREA = (-120, 244, 120, 474); AREA_D = (4, 484, 120, 600); DX0, DX1, DZ0, DZ1 = 12.8, 112.2, 492.6, 591.2


class Zone:
    """一块地：地界场 own（<0 = 我们的）、老马路场 old（<0 = 老路面）、街道并集场"""
    def __init__(s, box, streets, old, cut=None):
        s.box = box; s.xs = np.arange(box[0], box[2] + 1e-6, S); s.zs = np.arange(box[1], box[3] + 1e-6, S); s.X, s.Z = np.meshgrid(s.xs, s.zs); s.streets = streets; s.old = old(s.X, s.Z); s.cut = None if cut is None else cut(s.X, s.Z)
        s.info = {k: seg_dist(s.X, s.Z, STREETS[k]["p"]) for k in streets}
        s.rings, s.true = s.outline(s.past)
        s.walked = s.outline(lambda k: 0.0)[1]                                   # 碰撞和地类仍按去掉鼓包以前的轮廓：服务端地图版本不用变，三处路口对面最多差一道 3 厘米的巷子路沿（SCN-12）
        own = -s.old; s.own = own if s.cut is None else np.maximum(own, s.cut)      # own<0 = 我们的地（老路以内、且不在保留块）
    def outline(s, past):
        """街道并集的轮廓线，和到轮廓的带符号距离（负 = 路面）"""
        F = None
        for k in s.streets: d = s.info[k][0] - STREETS[k]["hw"] + past(k); F = d if F is None else smin(F, d, 5.0 if k != "main" else 7.0)
        F = smin(F, s.old, 9.0); R = [simplify(r) for r in contour(F, s.box[0], s.box[1], S)]
        D = ring_dist(s.X, s.Z, R) * np.sign(F); return R, np.where(np.abs(D) < 1.6, D, F)      # 路缘附近用真距离
    def past(s, k):
        """接在别的街上的那头：过了自己的端点就很快让开。端点在人家中线上，不让的话圆角融合会把对面的直路沿也往外顶 1 米多，顶进地块就漏出一个洞（SCN-12）"""
        p = STREETS[k]["p"]; out = 0.0
        for e, q in ((p[0], p[1]), (p[-1], p[-2])):
            if any(j != k and seg_dist(e[:1], e[1:], STREETS[j]["p"])[0][0] < STREETS[j]["hw"] for j in s.streets): u = (e - q) / np.hypot(*(e - q)); out = out + 2.0 * np.maximum((s.X - e[0]) * u[0] + (s.Z - e[1]) * u[1], 0)
        return out
    def at(s, A, x, z): return bil(A, x, z, s.box[0], s.box[1], S)


def zone_a():
    old = lambda X, Z: np.minimum.reduce([R0 - np.hypot(X, Z), XW * -1 - np.abs(X), ZS - Z]) * 1.0      # 正在地界里 → 取负后 <0
    f = lambda X, Z: np.minimum.reduce([np.hypot(X, Z) - R0, X - XW, XE - X, ZS - Z])
    cut = lambda X, Z: np.minimum(X - CORE[0], Z - CORE[1])      # >0 = 保留块里
    return Zone(AREA, ["main", "w1", "e1", "w3", "w4", "w5", "e6", "b9"], f, cut)
def zone_d():
    f = lambda X, Z: np.minimum.reduce([X - DX0, DX1 - X, Z - DZ0, DZ1 - Z]); return Zone(AREA_D, ["d7", "d8"], f)

# ---------------------------------------------------------------- 公园高台 / 台阶 / 小广场
PARK_Y = lambda x, z: 7.7 + (np.asarray(z) - 274) * .034
PARK_W, PARK_S = -15.5, 344.0
def park_field(Z_):
    """<0 = 公园高台里面：主路西侧人行道以西、环路人行道以南"""
    X, Z = Z_.X, Z_.Z; d, s, q = Z_.info["main"]; return np.maximum.reduce([np.where(q > 0, MHW + MPK - d, 5.0 + d), R0 + 5.4 - np.hypot(X, Z), PARK_W - X, Z - PARK_S, X - 44.0])
STAIRS = [      # 名, 下端中心, 上端中心, 宽（下端 → 上端是坡，画面画台阶；高度 = 两端所在地面）
    ("park_e", None, None, 3.0), ("park_n", None, None, 3.4), ("d_s", (58, 587.5), (58, 560), 4.8)]
PLAZA = (58.0, 541.0, 10.5)              # 孤植大樱的小广场：圆心、半径
PLAZA_B = (-91.0, 387.0, -50.5, 455.0)   # 商店街背后（B 西）的铺地小广场
# 房子背后的空地（yards.py 用）：停车场 [x0, z0, x1, z1, 出入口朝向（+1 东 / −1 西）]、菜园、儿童角、小神社、住宅中庭
PARKS = [(72.0, 285.0, 105.5, 300.5, 1), (66.5, 511.7, 105.5, 525.0, 1)]
GARDEN = (74, 334.5, 104, 350.5); PLAY = (17.5, 511.5, 51, 525.0); SHRINE = (17.5, 557.5, 51.5, 571.5); COURT = (65, 557.5, 105, 571.5)


# ---------------------------------------------------------------- 地块：一排排房子。front = 起点 + 方向（从正面看，从左到右），n = 朝外
BACK_GAP = 1.0           # 背靠背 / 侧对侧的两排房子之间至少留多少
OLD_M = 5.0              # 离外圈老路路缘线至少多远（老路自己的人行道）
def hit(a, b, pad=-.15):
    """两个旋转矩形有没有压到一起（分离轴）；pad > 0 = 两边各外扩 pad（要求留缝）"""
    A, B = rect(a, pad), rect(b, pad)
    for P in (A, B):
        for i in range(2):
            e = P[i + 1] - P[i]; n = np.array([-e[1], e[0]]) / np.hypot(*e); p, q = A @ n, B @ n
            if p.max() < q.min() or q.max() < p.min(): return False
    return True
def face_yaw(n): return float(np.arctan2(n[0], n[1]))
def _samples(l, step=1.0):
    q = rect(l); out = []
    for a, b in zip(q, np.roll(q, -1, 0)): n = max(1, int(np.ceil(np.hypot(*(b - a)) / step))); out += [a + (b - a) * k / n for k in range(n)]
    return np.array(out)
def _park_sdf(x, z):
    """>0 = 在公园高台外面（和 park_field 同口径，解析算）"""
    d, _, q = seg_dist(x, z, STREETS["main"]["p"]); return np.maximum.reduce([np.where(q > 0, MHW + MPK - d, 5.0 + d), R0 + 5.4 - np.hypot(x, z), PARK_W - x, z - PARK_S, x - 44.0])
def _yards():
    r = [p[:4] for p in PARKS] + [GARDEN, PLAY, SHRINE, COURT, PLAZA_B]; return np.array(r, float)
def why(l):
    """一块地放这儿哪里不行（空串 = 行）：压街道 / 人行道 / 檐下带、压老路人行道、进核心块、进公园高台、压空地、压小广场"""
    P = _samples(l); x, z = P[:, 0], P[:, 1]
    for k, st in STREETS.items():
        d, _, q = seg_dist(x, z, st["p"]); m = st["hw"] + (np.where(q < 0, ME, MW) if k == "main" else STRIP) - .05
        if (d < m).any(): return "街 " + k
    if l["z"] < 480:
        if (np.minimum.reduce([np.hypot(x, z) - R0, x - XW, XE - x, ZS - z]) < OLD_M).any(): return "老路"
        if ((x > CORE[0] - 1) & (z > CORE[1] - 1)).any(): return "核心块"
        if (_park_sdf(x, z) < .5).any(): return "公园"
    elif (np.minimum.reduce([x - DX0, DX1 - x, z - DZ0, DZ1 - z]) < OLD_M).any(): return "老路"
    Y = _yards(); c = rect(l); lo, hi = c.min(0), c.max(0)
    for y in Y:
        if lo[0] < y[2] + .3 and hi[0] > y[0] - .3 and lo[1] < y[3] + .3 and hi[1] > y[1] - .3:
            if (((x > y[0] - .3) & (x < y[2] + .3) & (z > y[1] - .3) & (z < y[3] + .3)).any()) or hit(l, dict(x=(y[0] + y[2]) / 2, z=y[3], yaw=0.0, w=y[2] - y[0], d=y[3] - y[1]), .15): return "空地"
    if np.hypot(x - PLAZA[0], z - PLAZA[1]).min() < PLAZA[2] + .3: return "小广场"
    return ""
def clash(l, L, rid):
    """和已摆的房子压不压：同一排只要不叠，别的排要留 BACK_GAP"""
    return any(hit(l, o, -.15 if o.get("row") == rid else BACK_GAP / 2) for o in L)
def row(L, names, a, b, n, size, seed=0, gap=(.25, 1.4), tag="", end_gap=.4, deep=99.0):
    """从 a 到 b（世界，临街边线；方向必须是「站在街上看房子，从左往右」）按名单轮着摆，塞不下（太宽 / 比 deep 深 / 压街压别排）就换下一个；缝隙匀开"""
    a, b, n = np.asarray(a, float), np.asarray(b, float), np.asarray(n, float); L0 = np.hypot(*(b - a)); t = (b - a) / L0; n = n / np.hypot(*n); rng = np.random.default_rng(seed); cur = end_gap; out = []; i = 0; rid = "r%d" % seed
    while True:
        q = None
        for k in range(len(names)):
            nm = names[(i + k) % len(names)]; w, d = size(nm)
            if cur + w > L0 - end_gap + .05 or d > deep: continue
            c = [dict(x=float(v[0]), z=float(v[1]), yaw=face_yaw(n), w=w, d=d) for v in (a + t * (cur + w / 2), a + t * min(cur + w / 2 + 2.5, L0 - w / 2))]
            if any(clash(u, L, rid) or why(u) for u in c): continue
            q = nm; i = i + k + 1; break
        if q is None:
            if cur < L0 - 5: cur += 1.0; continue
            break
        out.append([q, cur + w / 2, w]); cur += w + gap[0]
    if not out: return
    # 缝匀开：每段末尾 / 两栋之间最多再放宽 3.2 米；放宽后要再查一遍，压了就退回不放宽
    free = L0 - end_gap - (cur - gap[0]); sp = free / max(len(out) - 1, 1); sp = min(sp, 3.2); sh = (free - sp * (len(out) - 1)) / 2 if sp >= 3.2 or len(out) == 1 else 0
    for sp_, sh_ in ((sp, sh), (0.0, 0.0)):
        put = [dict(b=nm, x=float(p[0]), z=float(p[1]), yaw=face_yaw(n), w=w, d=size(nm)[1], tag=tag, row=rid) for j, (nm, c, w) in enumerate(out) for p in [a + t * (c + sp_ * j + sh_)]]
        if not any(why(u) or clash(u, L, rid) for u in put): break
    for u in put: u["seed"] = int(rng.integers(1 << 20)); L.append(u)
def along(L, names, st, side, off, s0, s1, size, seed=0, gap=.6, tag=""):
    """沿曲线街道摆：side = −1 左 / +1 右（行进方向），off = 临街边线离中心线多远；房子正面朝路。压街 / 压别排的位置往后挪 1 米再试"""
    p = STREETS[st]["p"]; s = arclen(p); rng = np.random.default_rng(seed); at = lambda q: np.array([np.interp(q, s, p[:, 0]), np.interp(q, s, p[:, 1])]); cur = s0; i = 0; rid = "a%d" % seed; tries = 0
    while i < 60 and tries < 400:
        nm = names[i % len(names)]; w, d = size(nm); tries += 1
        c = cur + w / 2
        if cur + w > s1: break
        t = at(c + w / 2) - at(c - w / 2); t /= np.hypot(*t); r = np.array([-t[1], t[0]]) * side; o = at(c) + r * off; sag = max(np.dot(at(c + e * w / 2) - at(c), r) for e in (-1, 0, 1))
        o = o + r * max(sag, 0); l = dict(b=nm, x=float(o[0]), z=float(o[1]), yaw=face_yaw(-r), w=w, d=d, tag=tag, row=rid)
        if why(l) or clash(l, L, rid) or any(hit(l, o, .1) for o in L if o.get("row") == rid): cur += 1.0; continue      # 弯街内侧：同排相邻两栋的后角也不许交
        l["seed"] = int(rng.integers(1 << 20)); L.append(l); cur += w + gap; i += 1
def line(k, p0, p1, toward, extra=None):
    """街 k 一侧的临街线：p0 / p1 是大概位置（投到中心线上），toward = 从街指向房子那边的大致方向；
       返回 (a, b, n)：已按「站在街上看房子，从左往右」排好，n = 房子朝外（朝街）"""
    st = STREETS[k]; P = st["p"]; s = arclen(P); off = st["hw"] + (STRIP if extra is None else extra); toward = np.asarray(toward, float)
    def proj(p):
        _, a, _ = seg_dist(np.array([p[0]], float), np.array([p[1]], float), P); a = float(a[0]); f = lambda q: np.array([np.interp(q, s, P[:, 0]), np.interp(q, s, P[:, 1])]); t = f(a + .8) - f(a - .8); t /= np.hypot(*t); r = np.array([-t[1], t[0]]); r *= np.sign(r @ toward); return f(a) + r * off, r
    (a, ra), (b, rb) = proj(p0), proj(p1); u = ra + rb; u /= np.hypot(*u); e = (b - a) / np.hypot(*(b - a))
    if e @ np.array([-u[1], u[0]]) < 0: a, b, e = b, a, -e
    n = np.array([e[1], -e[0]]); n = n if n @ u < 0 else -n
    q = a + (b - a) * np.linspace(0, 1, 40)[:, None]; d = seg_dist(q[:, 0], q[:, 1], P)[0].min()      # 街是弯的：整条线往外推到处处离中心线 ≥ off
    if d < off: a, b = a - n * (off - d + .01), b - n * (off - d + .01)
    return a, b, n


def lots(size):
    L = []; R = lambda *a, **k: row(L, *a, size=size, **k); RS = lambda names, k, p0, p1, toward, seed, tag="home", deep=99.0: row(L, names, *line(k, p0, p1, toward), size=size, seed=seed, tag=tag, deep=deep)
    H1 = ["home_white", "home_timber", "apart_brick", "home_yellow", "home_tile", "home_modern", "apart_stair", "home_old", "home_blue", "apart_white", "home_longhouse"]; rot = lambda k: H1[k:] + H1[:k]
    # B：商店街，主路西侧一排木店朝东（正面朝 +x，从左到右 = 往北 z 变小）
    along(L, ["shop_cafe", "shop_ramen", "shop_books", "shop_florist", "shop_sweets", "shop_record", "shop_izakaya", "shop_bakery", "shop_barber"], "main", 1, MHW + MW + .05, 129.8, 228, size, 11, .35, "shops")
    # 坡道东侧：便利店（朝西，正面贴东人行道外沿）往上一排
    k = dict(b="konbini", x=59.6, z=275.5, yaw=-np.pi / 2, w=14.0, d=12.0, seed=1, tag="konbini", row="konbini")
    for _ in range(200):
        if not why(k): break
        k["x"] += .1
    k["x"] = round(k["x"] + .1, 2); L.append(k)
    along(L, ["apart_brick", "shop_bakery", "home_tile", "shop_laundry", "home_white", "shop_barber", "home_timber", "home_modern"], "main", -1, MHW + ME + .05, 37.5, 107.5, size, 12, .6, "slope")
    # 环路南缘：一排小商业楼，正面朝北（西段进深 ≤ 12.6，给 w4 北侧留地）
    for x0, x1, k in ((-105.5, -42, 0), (77, 106, 1)):
        zf = float(np.sqrt(R0 ** 2 - min(abs(x0), abs(x1)) ** 2)) + 5.2; nm = ["biz_mixed", "biz_glass", "shop_laundry", "biz_mixed", "apart_brick", "shop_izakaya", "biz_glass"]; R(nm[k:] + nm[:k], (x1, zf), (x0, zf), (0, -1), seed=20 + k, tag="ring", deep=12.6 if k == 0 else 99.0)
    # A 西住宅：w4 / w5 / w1 三条东西巷两侧 + w3 东侧。南北向的进深按「两排背靠背中间留 BACK_GAP」平分给每排（deep）
    zr = float(np.sqrt(R0 ** 2 - 42.0 ** 2)) + 5.2; F = lambda k, sd: float(np.interp(-70.0, STREETS[k]["p"][::-1, 0], STREETS[k]["p"][::-1, 1])) + sd * (STREETS[k]["hw"] + STRIP)      # 环路那排、各条巷子两侧的临街线 z（取 x = −70 处）
    d4 = (F("w4", -1) - zr - BACK_GAP) - 12.6; d45 = (F("w5", -1) - F("w4", 1) - BACK_GAP) / 2; d51 = (F("w1", -1) - F("w5", 1) - BACK_GAP) / 2
    RS(rot(0), "w4", (-105, 300), (-38, 300), (0, -1), 31, deep=d4)          # w4 北侧，朝南
    RS(rot(4), "w4", (-105, 300), (-38, 300), (0, 1), 32, deep=d45)          # w4 南侧，朝北
    RS(rot(7), "w5", (-105, 333), (-36, 333), (0, -1), 33, deep=d45)         # w5 北侧
    RS(rot(2), "w5", (-105, 333), (-36, 333), (0, 1), 34, deep=d51)          # w5 南侧
    RS(rot(5), "w1", (-105, 366), (-35, 365.5), (0, -1), 35, deep=d51)       # w1 北侧
    RS(rot(8), "w3", (-35.6, 284), (-32.1, 343), (1, 0), 36)                 # w3 东侧，朝西（背后是公园挡墙，why() 管）
    RS(rot(3), "w1", (-26, 365), (-1.5, 362), (0, -1), 37)                   # w1 北侧东段
    # B 西
    RS(rot(1), "w1", (-106, 366), (-35, 366), (0, 1), 41)       # w1 南侧，朝北
    RS(rot(6), "b9", (-31, 384), (-31, 461), (-1, 0), 42)           # b9 西侧，朝东
    R(rot(9), (-106.8, 386.0), (-106.8, 461.0), (-1, 0), seed=43, tag="home")  # x=-120 街东侧，朝西
    # A 东：e6 两侧、e1 北侧
    RS(rot(2), "e6", (79, 318), (106, 318), (0, -1), 51); RS(rot(6), "e6", (83, 318), (106, 318), (0, 1), 52); RS(rot(9), "e1", (67.5, 367), (106, 367), (0, -1), 53); RS(rot(5), "e6", (63.3, 346), (62.2, 363.5), (-1, 0), 54)
    # D：大路口南边
    D7W, D7E = 58 - STREETS["d7"]["hw"] - STRIP, 58 + STREETS["d7"]["hw"] + STRIP
    R(["shop_izakaya", "biz_mixed", "shop_cafe", "shop_record", "biz_glass"], (D7W, 498.0), (19, 498.0), (0, -1), seed=61, tag="d"); R(["shop_books", "biz_glass", "shop_ramen", "biz_mixed", "shop_sweets"], (106, 498.0), (D7E, 498.0), (0, -1), seed=62, tag="d")
    RS(rot(1), "d8", (19, 541), (46, 541), (0, -1), 63, "d"); RS(rot(5), "d8", (70, 541), (106, 541), (0, -1), 64, "d")
    RS(rot(3), "d8", (19, 541), (46, 541), (0, 1), 65, "d"); RS(rot(8), "d8", (70, 541), (106, 541), (0, 1), 66, "d")
    R(rot(2), (19, 585.0), (D7W, 585.0), (0, 1), seed=67, tag="d"); R(rot(7), (D7E, 585.0), (106, 585.0), (0, 1), seed=68, tag="d")
    return L


def rect(l, grow=0.0):
    """地块四角（世界 x, z）：前沿两角、后沿两角"""
    c, s = np.cos(l["yaw"]), np.sin(l["yaw"]); w, d, g = l["w"] / 2 + grow, l["d"], grow; return np.array([[l["x"] + c * a + s * b, l["z"] - s * a + c * b] for a, b in ((-w, g), (w, g), (w, -d - g), (-w, -d - g))])
