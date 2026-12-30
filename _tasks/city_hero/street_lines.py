"""HR · 涩谷中心区和环形大道的路面漆重画（SCN-11，2026-12-27）。street_paint.py 在画全向路口之前先调这里的 apply(meta)。

为什么：city_bake 的车道线、斑马线直接照 OSM 折线摆，而画面上的路沿来自 hb_kerb.bin（SCN-12 起 = kerb_design.py 的设计线）。
两边对不上，结果是：中线忽左忽右；同一条路几条 OSM 线叠成一团；白边线横穿路口、压上人行道；
小路口的斑马线互相压成网格，或斜着伸到人行道上。

现在：半径 271 米以内的漆全部从路沿距离场量出来：
  1. 斑马线：LEGS 列出要哪些过街口（大概位置 + 条子朝向），两头路沿、朝向、条数都现量；条子平行于路沿，两边对称，不出路面，任何两组不相压。
     SCN-12：小街口的斑马线往街里退，摆在路沿已经直了的地方；环形大道接外城方格路的八个大路口补上过街口（NODES）。
  2. 中线：OSM 折线只当「哪里有路」用，逐米往两边量路沿、挪到正中、抹平，再摆虚线；进路口、碰斑马线断开；两条路重叠的只留一条。
  3. 明治通（北、南）和国道 246 那条宽路按横断面画：双实线中线 + 两侧分道虚线。
  4. 环形大道：半径 258 的同心圆（双实线中线），路口自动断开。
  中线、分道线一律在路口断开（到斑马线外边为止，和 city_ground.gdshader 的 break_lane 同一条线）——
  简化档着色器没有 break_lane，以前手机上每个路口都有线穿过去。
  贴着路沿的白边线不在这里画：SCN-12 起由地面着色器照路沿距离画（kerb_paint，离路沿 0.55 米），这里再摆一条就成了两条，全城都去掉。
尺寸仍用着色器里那 8 种（city_bake.PAINT_TYPES）。可重复跑：线的来源是 _tasks/city_life/_base/meta.json（city_bake 的原始输出）。
用法（单独看预览）：python _tasks/city_hero/street_lines.py"""
import functools, gzip, json, math, os, struct, sys

import numpy as np
import cv2

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.normpath(HERE + "/../.."); DATA = ROOT + "/content/map_shibuya/data/"
sys.path[:0] = [p for p in (HERE + "/../city_life", HERE + "/../city_coast") if p not in sys.path]
import grid  # noqa: E402
sys.path.append(HERE + "/../tokyo/tools"); import city_layout as LY  # noqa: E402
import roads as R  # noqa: E402

RING, RING_W = 258.0, 24.0      # 环形大道（tokyo/tools/city_layout.py R_RING / RING_W）
CORE = 271.0                    # 这个半径以内的漆归这里
SCRAMBLE = (-5.0, -2.0, 20.2)   # 全向路口：停止线（离中心 19.3 米）以里归 street_paint
PITCH, W_BAR = .9, .45
MACHI = (-120.0, 244.0, 120.0, 600.0)      # 樱丘街区换掉了地面，这块里的漆不显示

# 要画的过街口：(x, z, 条子长轴的大概朝向（度，x 轴为 0，朝 z 正转）, 名字[, 路口中心])。写了路口中心的，从路口到这道斑马线外边不画车道线。原来 26 处里去掉的：
#   道玄坂下和公园通的小路口各有两条互相压着的对角线（四面 / 三面已经有斑马线）；(25, -180) 一对斜的，和南北两道重复；
#   环形大道上两处半截的（(-46, 246)、(-204, -160)，只有几条、两头都不到路沿）。公园通路口东面原来缺一道，补上
W109, KOEN, MEIJI = (-106.0, -1.0), (25.0, -105.0), (167.0, -7.0)
LEGS = [(-118.5, 6.8, -19, "109西", W109), (-109.5, -11.0, 42, "109北", W109), (-93.1, -3.5, -6, "109东", W109), (-44.3, 57.2, 11, "中央街南"),
        (144.9, -1.4, -3, "明治西", MEIJI), (188.5, -9.3, -11, "明治东", MEIJI), (166.3, -19.0, 80, "明治北", MEIJI), (172.7, 7.0, 75, "明治南", MEIJI),
        (-219.3, 40.2, -22, "南平台"), (10.1, -181.0, -1, "北西", (25.0, -181.0)), (25.0, -199.0, 90, "北北", (25.0, -181.0)), (25.0, -163.9, 90, "北南", (25.0, -181.0)), (-21.6, -229.0, 88, "北口"),
        (23.5, -91.0, 101, "公园通南", KOEN), (25.0, -121.5, 90, "公园通北", KOEN), (8.6, -105.5, 6, "公园通西", KOEN), (41.0, -100.5, 8, "公园通东", KOEN),
        (-210.3, -60.0, 26, "文化村西", (-202.0, -57.0)), (-193.7, -53.3, 27, "文化村东", (-202.0, -57.0)), (-196.9, -66.2, 115, "文化村口"), (-12.8, 82.0, 82, "南口东"), (-28.9, 84.2, 82, "南口西"),
        (-208.8, 50.4, 70, "南平台口"), (-11.5, 166.0, 75, "樱丘北西"), (3.0, 166.4, 86, "樱丘北东"), (-72.8, -124.0, 16, "神南"),
        (-103.9, -120.5, 113, "神南二口"), (-52.6, -107.6, 108, "神南三口"), (-164.0, -132.6, 113, "神南四口"), (-168.6, -143.5, 21, "神南西"), (227.6, -29.5, 87, "宫下口"),
        (225.4, -78.5, 88, "环东岛口"), (203.4, 89.0, 69, "明治南口", (222.0, 125.0)), (183.0, 95.0, 63, "明治南支"),
        (-274.5, 0.0, 0, "环西大街"), (274.5, 0.0, 0, "环东大街"), (0.0, -274.5, 90, "环北大街")]
# 环形大道和外城方格路相接的八个大路口：(节点, 环形大道上朝轴线那道、朝斜角那道离近轴几度)。每个再加横穿小街和大街的两道；樱丘街区盖住的不画。
# 没写的那一头对着楼脚或者明治通的口子，人行道站不住人，不画
NODES = [((240, -120), 18.3, 34.7), ((-240, -120), 21.5, 34.7), ((240, 120), 21.5, 35.3), ((-240, 120), 19.4, None), ((-120, -240), 21.5, 35.0), ((120, -240), 21.5, None), ((-120, 240), None, 38.0), ((120, 240), None, None)]
for (nx, nz), *ends in NODES:
    flat = abs(nx) > abs(nz); at = lambda far, side: (math.copysign(far, nx), math.copysign(side, nz)) if flat else (math.copysign(side, nx), math.copysign(far, nz))
    LEGS += [(*at(257.0, 120.0), 0 if flat else 90, "环口小街", (nx, nz)), (*at(240.0, 154.5), 90 if flat else 0, "环口大街", (nx, nz))]
    for e in ends:
        if e: p = at(RING * math.cos(math.radians(e)), RING * math.sin(math.radians(e))); LEGS.append((*p, math.degrees(math.atan2(p[1], p[0])) + 90, "环口大道", (nx, nz)))
LEGS = [e for e in LEGS if not (MACHI[0] <= e[0] <= MACHI[2] and e[1] > MACHI[1])]
# 宽路：(名字, 轴线途经点, 半宽上限)。轴线只要大概在路中间，逐米量路沿后会自己归中
WIDE = [("明治北", [(166, -26), (163, -60), (158, -130), (156, -200)], 18.0), ("明治南", [(175, 16), (184, 40), (196, 72), (208, 104)], 20.0)]
R246 = [("246西", 44.0, 102.0), ("246东", 146.0, 176.0)]      # 国道 246：夹在西北侧路沿和环形大道之间，只给 x 范围
AXES = [[(-26.5, 34), (-28.2, 41), (-30.0, 50), (-30.9, 60), (-30.7, 70), (-29.8, 76), (-28.1, 88), (-26.4, 100), (-24.4, 112), (-22.2, 123), (-19.8, 133), (-17.8, 142), (-15.9, 149)],      # 南口西
        [(-1.5, 34), (-3.6, 40), (-6.3, 47), (-9.2, 54), (-11.6, 60), (-13.0, 66), (-13.6, 72), (-13.3, 78), (-12.1, 88), (-9.3, 100), (-4.7, 112), (-1.3, 118), (2.3, 124), (5.4, 130), (7.4, 137), (7.8, 146)],      # 南口东
        [(-1.7, 174), (14.5, 209)]]      # 樱丘北。车站南口这三段路宽一直在变，车道线照这几个点画，不现量
LANES = (5.0, 8.7)              # 宽路每侧的分道线离中线（外城主路车流的车道中心在 3.2 / 6.8）


@functools.lru_cache(None)
def field():
    b = open(DATA + "hb_kerb.bin", "rb").read(); n = struct.unpack("<I", b[4:8])[0]; head = json.loads(b[8:8 + n].decode("utf-8")); t = {q[0]: q for q in head["blocks"]}; out = np.zeros((1924, 1924), np.float32)
    for j in range(4):
        q = t[str(j)]; a = np.frombuffer(gzip.decompress(b[8 + n + int(q[1]):8 + n + int(q[1]) + int(q[2])]), np.uint8).reshape(964, 964, 2); x, z = (j & 1) * 960, (j >> 1) * 960; out[z:z + 964, x:x + 964] = a[..., 0]
    return out


def kd(x, z):
    """离画面上那条路沿多远（米）：路面上为正，人行道上为负，±5 封顶。同 city_ground.gdshader 的 curb_m"""
    F = field(); x, z = np.broadcast_arrays(np.asarray(x, float), np.asarray(z, float)); px, pz = np.clip(x + 960, 0, 1920) + 1.5, np.clip(z + 960, 0, 1920) + 1.5; i, j = np.floor(px).astype(int), np.floor(pz).astype(int); a, b = px - i, pz - j
    return ((F[j, i] * (1 - a) + F[j, i + 1] * a) * (1 - b) + (F[j + 1, i] * (1 - a) + F[j + 1, i + 1] * a) * b - 128) * .04


TERR = functools.lru_cache(None)(grid.terr)


def ch(x, z):
    T = TERR(); fx, fz = float(x) + 1023.5, float(z) + 1023.5; i, j = int(math.floor(fx)), int(math.floor(fz)); a, b = fx - i, fz - j
    return float((T[j, i] * (1 - a) + T[j, i + 1] * a) * (1 - b) + (T[j + 1, i] * (1 - a) + T[j + 1, i + 1] * a) * b)


def reach(P, n, far):
    """从点 P（k×2）沿 n 往外走，第一次碰到路沿（kd < 0）的距离；far 以内没碰到 = nan"""
    s = np.arange(0, far + .01, .25); q = P[:, None] + n[:, None] * s[None, :, None]; m = kd(q[..., 0], q[..., 1]) < 0; i = m.argmax(1); d = s[i]
    v = kd(*(P + n * np.maximum(d - .25, 0)[:, None]).T); d = d - .25 + np.clip(v / .25, 0, 1) * .25 * (v > 0); return np.where(m.any(1), np.maximum(d, 0), np.nan)


def gauss(v, s):
    r = int(s * 3) + 1; k = np.exp(-.5 * (np.arange(-r, r + 1) / s) ** 2); k /= k.sum(); return np.convolve(np.pad(v, r, mode="edge"), k, "valid")


def straight(x, v):
    """量出来的路沿 → 一条直线：两头圆角上的点偏得多，去掉再拟合"""
    ok = np.isfinite(v)
    for _ in range(4): f = np.polyval(np.polyfit(x[ok], v[ok], 1), x); ok = np.isfinite(v) & (np.abs(v - f) < .4)
    return f


def normals(q): t = np.gradient(q, axis=0); t /= np.hypot(*t.T)[:, None]; return t, np.stack([-t[:, 1], t[:, 0]], 1)


def fill(v):
    ok = np.isfinite(v); return np.interp(np.arange(len(v)), np.nonzero(ok)[0], v[ok]) if ok.any() else np.zeros(len(v))


def centre(p, far=16.0, rounds=3):
    """折线 p → 逐米一点、挪到两边路沿正中的平滑中线 (点, 左距, 右距, 本段正常路宽)"""
    q = R.rs(p, 1.0)
    for _ in range(rounds):
        t, n = normals(q); l, r = reach(q, -n, far), reach(q, n, far); w = l + r; ok = np.isfinite(w)
        if ok.sum() < 3: return None
        med = np.array([np.nanmedian(w[max(0, i - 18):i + 19]) if ok[max(0, i - 18):i + 19].any() else np.nan for i in range(len(q))]); good = ok & (np.abs(w - med) < 1.6); e = np.where(good, (r - l) / 2, np.nan)
        if not good.any(): return None
        q = q + n * np.clip(gauss(fill(e), 5.0), -4, 4)[:, None]; q = np.stack([gauss(q[:, 0], 3.0), gauss(q[:, 1], 3.0)], 1)
    t, n = normals(q); l, r = reach(q, -n, far), reach(q, n, far); return q, l, r, fill(med)


def chains():
    """原始烘焙的中线虚线（4.5 米一条、8 米一档）按先后连成一条条折线 = 哪里有路"""
    D = [e for e in json.load(open(ROOT + "/_tasks/city_life/_base/meta.json", encoding="utf-8"))["props"]["dashes"] if e[4] == 4.5]; out = []; cur = []
    for e in D:
        p = np.array([e[0], e[2]])
        if cur and np.hypot(*(p - cur[-1])) > 10.5: out.append(np.array(cur)); cur = []
        cur.append(p)
    out.append(np.array(cur)); keep = []
    for c in out:
        r = np.hypot(*c.T); c = c[(r < RING - RING_W / 2 - 1)]
        if len(c) >= 2: keep.append(c)
    return keep


def zebra(x, z, deg, name, node=None):
    """一道斑马线：返回 dict(行, 中心, 条子方向 d, 过街方向 n, 半宽, 条长, 朝路口那边多远不画车道线) 或 None"""
    c = np.array([x, z], float); a = math.radians(deg); d = np.array([math.cos(a), math.sin(a)])
    for _ in range(4):
        n = np.array([-d[1], d[0]]); s = np.linspace(-2, 2, 9); P = c + d * s[:, None]; l, r = reach(P, np.tile(-n, (9, 1)), 24.0), reach(P, np.tile(n, (9, 1)), 24.0)
        if np.isfinite(l).sum() < 5 or np.isfinite(r).sum() < 5: print("  斑马线", name, "量不到两边路沿，跳过"); return None
        fit = [np.polyfit(s[np.isfinite(v)], v[np.isfinite(v)], 1)[0] * sg for v, sg in ((l, -1), (r, 1))]; g = [k for k in fit if abs(k) < .35]; m, mo = np.nanmedian(l), np.nanmedian(r)
        if g: k = math.atan(float(np.mean(g))) * .7; d = np.array([d[0] * math.cos(k) - d[1] * math.sin(k), d[0] * math.sin(k) + d[1] * math.cos(k)])
        c = c + n * (mo - m) / 2
    n = np.array([-d[1], d[0]]); W = m + mo; L = 4.0 if W > 9.5 else 3.0; k = int((W - .7 - W_BAR) // PITCH) + 1; rows = []; T = (np.arange(k) - (k - 1) / 2) * PITCH
    for t in T:
        p = c + n * t; s = np.arange(-L / 2, L / 2 + .01, .1); q = p + d * s[:, None]; ok = np.minimum(kd(*(q + n * .225).T), kd(*(q - n * .225).T)) > .3; i = len(s) // 2
        if not ok[i]: continue
        a = i
        while a > 0 and ok[a - 1]: a -= 1
        b = i
        while b < len(s) - 1 and ok[b + 1]: b += 1
        if s[b] - s[a] < L * .6: continue
        rows.append((p, d, float(s[a]), float(s[b])))
    if node and (c - node) @ d < 0: d, n, rows = -d, -n, [(p, -e, -b, -a) for p, e, a, b in rows]
    return dict(name=name, rows=rows, c=c, d=d, n=n, half=W / 2, L=L, back=max((c - node) @ d, 0) if node else 0)


def near_zebra(Z, P, gap=.9):
    """这些点（k×2）里哪些碰到斑马线（顺路方向留 gap）、在斑马线和它的路口之间，或者在环形大道的大路口里"""
    m = np.zeros(len(P), bool)
    for c, *_ in NODES: m |= np.hypot(*(P - c).T) < 27.0
    for z in Z: q = P - z["c"]; u = q @ z["d"]; m |= (u < z["L"] / 2 + gap) & (u > -max(z["L"] / 2 + gap, z["back"])) & (np.abs(q @ z["n"]) < z["half"])
    return m


def build():
    """返回 (斑马线列表, 虚实线 [(x, z, 方向, 长)])"""
    Z = [z for z in (zebra(*a) for a in LEGS) if z]; lines = []; wide = []
    def clear(P):
        """这些点能不能画线：不进全向路口、樱丘街区、斑马线和路口，离路沿 0.35 米以上"""
        return (np.hypot(P[:, 0] - SCRAMBLE[0], P[:, 1] - SCRAMBLE[1]) > SCRAMBLE[2]) & ~((P[:, 0] > MACHI[0]) & (P[:, 0] < MACHI[2]) & (P[:, 1] > MACHI[1])) & ~near_zebra(Z, P) & (kd(P[:, 0], P[:, 1]) > .35)
    def solid(q, ok, twin=0.0):
        """沿逐米点列 q 画实线：先量出每一段从哪到哪能画（0.25 米一问，双线同起同止），再用 3.02 米的漆首尾相接铺满；twin = 双线各偏多少"""
        t, n = normals(q); s = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]; at = lambda v, o: np.stack([np.interp(v, s, q[:, 0] + n[:, 0] * o), np.interp(v, s, q[:, 1] + n[:, 1] * o)], -1)
        v = np.arange(0, s[-1] + .01, .25); O = (-twin, twin) if twin else (0.0,); m = np.interp(v, s, ok.astype(float)) > .99
        for o in O: m &= clear(at(v, o))
        e = np.flatnonzero(np.diff(np.r_[0, m, 0]))
        for a, b in zip(v[e[::2]], v[e[1::2] - 1]):
            if b - a < 12: continue      # 路口之间剩的一小截不画
            k = math.ceil((b - a - .02) / 3.0)
            for c in np.linspace(a + 1.5, b - 1.5, k):
                for o in O: g, h = at(np.array([c - 1.5, c + 1.5]), o); lines.append(((g + h) / 2, (h - g) / np.hypot(*(h - g)), 3.02))
    def dashed(q, ok, o=0.0, clash=None):
        t, n = normals(q); s = np.r_[0, np.cumsum(np.hypot(*np.diff(q, axis=0).T))]; w = q + n * o
        for v in np.arange(3.0, s[-1] - 2.2, 8.0):
            i = min(int(np.searchsorted(s, v)), len(q) - 1); a, b = max(0, i - 2), min(len(q), i + 3)
            if not ok[a:b].all(): continue
            c = np.array([np.interp(v, s, w[:, 0]), np.interp(v, s, w[:, 1])])
            if clash is not None and any(np.hypot(*(c - p)) < 7.0 and abs(d @ t[i]) > .5 for p, d, ln in clash): continue
            if clear(c + t[i] * np.linspace(-2.25, 2.25, 7)[:, None]).all(): lines.append((c, t[i], 4.5))
    # ---- 宽路
    for name, p, far in WIDE + [(n, None, (a, b)) for n, a, b in R246]:
        if p is None:      # 国道 246：左边 = 西北侧路沿，右边 = 环形大道内沿
            x = np.arange(far[0], far[1] + .1, 1.0); lo = []
            for v in x:
                zt = math.sqrt((RING - RING_W / 2) ** 2 - v * v); z = np.arange(zt - 1, zt - 60, -.25); k = kd(0 * z + v, z) < 0; lo.append(z[k.argmax()] if k.any() else np.nan)
            zt = np.sqrt((RING - RING_W / 2) ** 2 - x * x); a = straight(x, np.array(lo)); q = np.stack([x, (a + zt) / 2], 1); t, n = normals(q); half = (zt - a) / 2 * np.abs(t[:, 0]); ok = np.isfinite(lo)
        else:
            r = centre(p, far)
            if r is None: print("  宽路", name, "量不到路沿"); continue
            q, l, rr, med = r; ok = np.isfinite(l) & np.isfinite(rr) & (np.abs(l + rr - med) < 5); half = med / 2
            s = np.linspace(-1, 1, len(q)); q = np.stack([np.polyval(np.polyfit(s[ok], v[ok], 4), s) for v in q.T], 1)      # 中线用一条平缓的曲线拟合，不跟着路口的喇叭口摆
        wide.append(q); solid(q, ok, .16); print("  宽路 %s：长 %d 米，半宽 %.1f~%.1f" % (name, len(q), half.min(), half.max()))
        for sg in (-1, 1):
            for o in LANES: dashed(q, ok & (half > o + 2.4), sg * o)
    # ---- 环形大道
    a = np.arange(0, 2 * math.pi, 1 / RING); circ = lambda r: np.stack([np.cos(a) * r, np.sin(a) * r], 1); C = circ(RING); mouth = np.ones(len(a), bool)
    ends = [np.array(v, float) for _, e, v, _ in ((x[0], x[1], x[2][-1], x[3]) for x in R.CR) if e == "R"] + [np.array(v, float) for v in ((0, -258), (258, 0), (-258, 0))]; hws = [w for _, e, _, w in R.CR if e == "R"] + [13.0] * 3
    for p, w in zip(ends, hws): th = math.atan2(p[1], p[0]); mouth &= np.abs((a - th + math.pi) % (2 * math.pi) - math.pi) * RING > w + 4
    solid(C, mouth, .16)
    b = circ(RING - RING_W / 2 + .55); k = kd(*b.T); solid(b, (k > 4.5) & (b[:, 1] > 0) & np.any([(b[:, 0] > x0) & (b[:, 0] < x1) for _, x0, x1 in R246], 0))      # 246 和环形大道之间没有路沿，用一条实线分开，和着色器画的路边白线（离路沿 0.55 米）接上
    # ---- 其余有中线的路
    done = []; k = len(lines)
    for p in AXES: q = R.rs(np.stack([gauss(v, 4.0) for v in R.rs(p, 1.0).T], 1) if len(p) > 2 else p, 1.0); dashed(q, np.ones(len(q), bool))
    done += lines[k:]
    for c in sorted(chains(), key=lambda c: -len(c)):
        if any(np.median(np.min(np.hypot(c[:, None, 0] - w[None, :, 0], c[:, None, 1] - w[None, :, 1]), 1)) < 14 for w in wide): continue
        e0, e1 = c[0] - c[1], c[-1] - c[-2]; c = np.vstack([c[:1] + e0 / np.hypot(*e0) * 5, c, c[-1:] + e1 / np.hypot(*e1) * 5]); r = centre(c)
        if r is None: continue
        q, l, rr, med = r; ok = np.isfinite(l) & np.isfinite(rr) & (np.abs(l + rr - med) < 3.5) & (np.abs(l - rr) < 1.6) & (med > 5.2) & (np.hypot(*q.T) < RING - RING_W / 2 - 3)
        for w in wide: ok &= np.min(np.hypot(q[:, None, 0] - w[None, :, 0], q[:, None, 1] - w[None, :, 1]), 1) > 17
        k = len(lines); dashed(q, ok, 0.0, done); done += lines[k:]
    return Z, lines


def zebra_rows(Z, rows_of):
    out = []
    for z in Z:
        for p, d, a, b in z["rows"]: out += rows_of(p, d, a, b)
    return out


def dash_row(p, d, ln): return [round(float(p[0]), 2), round(ch(*p) + .03, 3), round(float(p[1]), 2), round(math.atan2(d[0], d[1]), 4), ln, .15]


def in_junction(e):
    """外城路口里（斑马线外边以内）的线。离市中心近、没有斑马线的几个路口只清路口本身"""
    kx, kz = round(e[0] / 120), round(e[2] / 120); cx, cz = kx * 120.0, kz * 120.0; r = math.hypot(cx, cz)
    if max(abs(kx), abs(kz)) > 8 or r < RING: return False
    m = 7.3 if r > LY.R_RING + LY.RING_W / 2 + 30 else 1.0; hx, hz = LY.hw(kx) + m, LY.hw(kz) + m; ln = e[4] / 2; a = e[3]
    return any(abs(e[0] + s * math.sin(a) - cx) < hx and abs(e[2] + s * math.cos(a) - cz) < hz for s in (-ln, 0, ln))


def apply(meta, rows_of):
    """rows_of(c, v, t0, t1) = street_paint.stripe_rows（把任意长的一条拆成定长的几段）"""
    pr = meta["props"]; Z, lines = build(); rad = lambda e: math.hypot(e[0], e[2])
    grid_bar = lambda e: e[5] == 6.0 and abs(math.sin(2 * e[3])) < 1e-3 and max(abs(e[0]), abs(e[2])) > 205 and kd(e[0], e[2]) > .2 and rad(e) > RING + RING_W / 2 + 1      # 外城方格路口的斑马线（正南北 / 正东西），环外的留着
    shut = lambda e: kd(e[0], e[2]) < 0 and not (MACHI[0] < e[0] < MACHI[2] and e[2] > MACHI[1])      # 外圈三个分区（CE-01）封掉的街口：那儿已经是人行道，斑马线不留（SCN-12）
    n0 = len(pr["stripes"]), len(pr["dashes"]); pr["stripes"] = [e for e in pr["stripes"] if e[5] == 6.0 and (rad(e) >= CORE and not shut(e) or grid_bar(e))] + zebra_rows(Z, rows_of)
    E = [e for e in pr["dashes"] if rad(e) >= CORE and e[4] != 3.02]; keep = [e for e in E if not in_junction(e)]; n1 = len(keep); P = np.array([(e[0], e[2]) for e in keep]); h = np.array([(math.sin(e[3]), math.cos(e[3])) for e in keep]) * np.array([e[4] / 2 for e in keep])[:, None]
    m = near_zebra(Z, P) | near_zebra(Z, P + h) | near_zebra(Z, P - h); keep = [e for e, v in zip(keep, m) if not v]; pr["dashes"] = keep + [dash_row(*q) for q in lines]
    print("中心区漆：斑马线 %d 道，虚实线 %d 段；外城路口里的线去掉 %d 段、斑马线边上的 %d 段；条数 %s → %s" % (len(Z), len(lines), len(E) - n1, n1 - len(keep), n0, (len(pr["stripes"]), len(pr["dashes"])))); return Z, lines


def picture(meta, box, ppm, path):
    x0, z0, x1, z1 = box; X, Y = np.meshgrid(np.arange(x0, x1, 1 / ppm) + .5 / ppm, np.arange(z0, z1, 1 / ppm) + .5 / ppm); k = kd(X, Y); b = grid.bid()[np.clip(Y.astype(int) + 1024 - (Y < 0), 0, 2047), np.clip(X.astype(int) + 1024 - (X < 0), 0, 2047)]
    im = np.full(X.shape + (3,), (176, 182, 188), np.uint8); im[k > 0] = (84, 80, 78); im[np.abs(k + .094) < .15] = (225, 225, 225); im[np.abs(k - .55) < .06] = (245, 245, 245); im[b > 0] = (120, 80, 60)
    def rect(e, u, lx, lz): v = (-u[1], u[0]); q = [((e[0] + sx * u[0] * lx / 2 + sy * v[0] * lz / 2 - x0) * ppm, (e[2] + sx * u[1] * lx / 2 + sy * v[1] * lz / 2 - z0) * ppm) for sx, sy in ((1, 1), (1, -1), (-1, -1), (-1, 1))]; cv2.fillPoly(im, [np.round(np.array(q) * 16).astype(np.int32)], (250, 250, 250), cv2.LINE_AA, 4)
    for key in ("stripes", "dashes"):
        for e in meta["props"][key]:
            if x0 - 5 < e[0] < x1 + 5 and z0 - 5 < e[2] < z1 + 5: a = e[3]; rect(e, (math.cos(a), -math.sin(a)), e[5], e[4])
    for v in range(int(math.ceil(x0 / 20)) * 20, int(x1) + 1, 20): cv2.putText(im, str(v), (int((v - x0) * ppm), 11), 0, .4, (0, 0, 255), 1)
    for v in range(int(math.ceil(z0 / 20)) * 20, int(z1) + 1, 20): cv2.putText(im, str(v), (2, int((v - z0) * ppm)), 0, .4, (0, 0, 255), 1)
    cv2.imencode(".png", im)[1].tofile(path)


if __name__ == "__main__":
    import street_paint as SP
    m = json.load(open(DATA + "meta.json", encoding="utf-8")); apply(m, SP.stripe_rows); SP.apply(m); out = sys.argv[1] if len(sys.argv) > 1 else ROOT + "/_shots/preview"
    for n, b in dict(w=(-275, -275, 2, 2), e=(-2, -275, 275, 2), sw=(-275, -2, 2, 275), se=(-2, -2, 275, 275)).items(): picture(m, b, 5, out + "/hr_lines_%s.png" % n)
