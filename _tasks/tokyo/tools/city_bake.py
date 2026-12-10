"""涩谷关卡烘焙：把 shibuya/raw（地形 / PLATEAU 实测楼 / OSM）烘成游戏直接读的数据，写到 assets/city/shibuya/。
用法: python -I -X utf8 city_bake.py        （自己设 AREA=shibuya）

坐标：世界原点 = 区域中心（涩谷全向十字路口），x 向东、z 向南、1 米 = 1 单位；y = 海拔 - 路口海拔。
像素 (i, j) 覆盖世界 [i-1024, i-1023] × [j-1024, j-1023]（i 向东、j 向南）。
核心 ±CORE 米可破坏（楼按 8 米见方的块切开），外圈只当远景。

输出（全是小端）：
  grid.bin.gz   地形 u16（海拔厘米 + 5000）N×N · 楼号 u16 N×N · 地面 RGBA8 N×N（R 地类、G 路面覆盖率、B 离楼距离、A 离路距离）
  bldg.bin      楼表（见 write_buildings）
  mesh.bin.gz   楼体网格（见 write_mesh）
  meta.json     出生点 / 道具摆点 / 高架 / 地标 / 出处
"""
import gzip
import json
import math
import os
import struct
import sys

os.environ.setdefault("AREA", "shibuya")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np
from PIL import Image, ImageDraw

import build as B  # noqa: E402（地形 / 多边形的现成函数）
import city_layout as LY  # noqa: E402（12-09 晚：只留路口核心的实测数据，外圈换成按玩法排的路网 / 街区）
from fetch import RAW, SIZE  # noqa: E402

PROJ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(PROJ, "assets", "city", "shibuya")
N = int(SIZE)
H = N // 2
CORE = 512           # 可破坏范围半宽（米）
CH = 8               # 块（米）
TILE_CORE = 64
TILE_RING = 128
VOX = 0.5

rng = np.random.default_rng(20261209)

# 地类
PAVE, ROAD, WALK, GREEN, RAIL, WATER, UNDER = range(7)


def q_half(v, down=False):
    return (math.floor(v / VOX) if down else round(v / VOX)) * VOX


# ---------------------------------------------------------------- 地形

def terrain():
    fine = B.load_dem("dem5a_png", 15)
    coarse = B.load_dem("dem_png", 14)
    t = B.fill_holes(np.where(np.isnan(fine), coarse, fine))
    # 轻微抹平（5 米箱式两遍）：激光点的小坑别变成路面上的坑
    for _ in range(2):
        p = np.pad(t, 2, mode="edge")
        c = np.cumsum(np.cumsum(p, 0), 1)
        c = np.pad(c, ((1, 0), (1, 0)))
        t = (c[5:, 5:] - c[:-5, 5:] - c[5:, :-5] + c[:-5, :-5]) / 25.0
    return t


# ---------------------------------------------------------------- 楼

def load_buildings(elements):
    """PLATEAU 实测打底、OSM 补缺。返回 (楼号图 u16, 每栋 [离地高, 来源])。高的楼盖过矮的。"""
    import glob
    bid = np.zeros((N, N), dtype=np.int32)
    hmap = np.zeros((N, N), dtype=np.float32)
    info = [None]
    seen = set()
    for path in sorted(glob.glob(os.path.join(RAW, "plateau", "*.json.gz"))):
        with gzip.open(path, "rt", encoding="utf-8") as f:
            for b in json.load(f):
                if b["id"] in seen:
                    continue
                seen.add(b["id"])
                ring = lambda r: [B.to_px(lat, lon) for lat, lon in r]
                m = B.mask_of(([ring(r) for r in b["outer"] if len(r) > 2],
                               [ring(r) for r in b["inner"] if len(r) > 2])) if b["outer"] else None
                if not m or m[1].sum() < 4:
                    continue
                where, mask = m
                h = b["h"] or b["lod1"] or 9.0
                if b["h"] and b["lod1"] and b["h"] - b["lod1"] > 15 and b["h"] > 1.5 * b["lod1"]:
                    h = b["lod1"]
                idx = len(info)
                sel = mask & (hmap[where] < h)
                bid[where][sel] = idx
                hmap[where][sel] = h
                info.append([float(h), "plateau"])
    measured = bid > 0
    for el in elements:
        t = el.get("tags", {})
        if t.get("building") in (None, "no", "roof") or t.get("location") == "underground" or t.get("layer", "0").startswith("-"):
            continue
        poly = B.polygon_of(el)
        m = poly and B.mask_of(poly)
        if not m or m[1].sum() < 6:
            continue
        where, mask = m
        if float(measured[where][mask].mean()) >= 0.3:
            continue
        h, src = B.building_height(t)
        idx = len(info)
        sel = mask & ~measured[where] & (hmap[where] < h)
        bid[where][sel] = idx
        hmap[where][sel] = h
        info.append([float(h), src])
    return bid, info


def clean_ids(bid, info, land_block):
    """去掉太小的碎片、压缩编号；地面上被路占掉的像素不当楼（OSM 轮廓偶尔压到路上）。"""
    bid = np.where(land_block, 0, bid)
    # 单像素的毛刺：四邻里同楼的不到两个就去掉（反复两遍）
    for _ in range(2):
        p = np.pad(bid, 1)
        same = ((p[:-2, 1:-1] == bid).astype(np.int8) + (p[2:, 1:-1] == bid) + (p[1:-1, :-2] == bid) + (p[1:-1, 2:] == bid))
        bid = np.where((bid > 0) & (same < 2), 0, bid)
    counts = np.bincount(bid.ravel(), minlength=len(info))
    keep = np.nonzero(counts >= 12)[0]
    keep = keep[keep > 0]
    remap = np.zeros(len(info), dtype=np.int32)
    remap[keep] = np.arange(1, len(keep) + 1)
    new_info = [None] + [info[k] for k in keep]
    return remap[bid].astype(np.int32), new_info


PALETTES = {
    # 玻璃幕墙：偏蓝 / 偏青 / 偏灰的玻璃底色（受光后靠反射天空）
    # 12-09 对照 MIGHTREYA 录像：幕墙在太阳下是亮的灰蓝 / 青白（反射天光），不是深色
    0: [(0.66, 0.75, 0.84), (0.58, 0.70, 0.80), (0.72, 0.78, 0.84), (0.55, 0.66, 0.80), (0.70, 0.76, 0.78)],
    # 实墙开窗：米白 / 浅灰 / 暖灰 / 赭 / 砖
    1: [(0.86, 0.84, 0.80), (0.78, 0.78, 0.77), (0.74, 0.69, 0.62), (0.66, 0.58, 0.50), (0.60, 0.46, 0.40), (0.90, 0.89, 0.86), (0.55, 0.56, 0.58)],
    # 横向带窗
    2: [(0.88, 0.88, 0.86), (0.72, 0.74, 0.76), (0.80, 0.76, 0.70), (0.62, 0.64, 0.66)],
    # 小店铺：粉彩
    3: [(0.93, 0.88, 0.80), (0.86, 0.80, 0.72), (0.82, 0.86, 0.84), (0.90, 0.80, 0.78), (0.76, 0.74, 0.72), (0.95, 0.93, 0.90), (0.70, 0.62, 0.56)],
    # 竖向格栅 / 金属板
    4: [(0.80, 0.82, 0.84), (0.66, 0.68, 0.70), (0.90, 0.90, 0.90), (0.48, 0.50, 0.54)],
}


def assign_styles(n_b, heights, area, near_road, dist_center):
    styles = np.zeros(n_b, dtype=np.uint8)
    cols = np.zeros((n_b, 3), dtype=np.uint8)
    floor_h = np.zeros(n_b, dtype=np.float32)
    for i in range(1, n_b):
        h = heights[i]
        r = rng.random()
        if h >= 60:
            s = 0 if r < 0.8 else 4
        elif dist_center[i] < 280 and near_road[i] and h >= 11:
            # 路口一带是商业楼：幕墙 / 横向带窗 / 格栅为主（录像里一圈亮玻璃 + 白色横带）
            s = [0, 2, 4, 1][int(rng.choice(4, p=[0.36, 0.34, 0.16, 0.14]))]
        elif h >= 24:
            s = [0, 2, 1, 4][int(rng.choice(4, p=[0.30, 0.30, 0.25, 0.15] if near_road[i] else [0.12, 0.30, 0.43, 0.15]))]
        elif h >= 11:
            s = [1, 2, 3, 4][int(rng.choice(4, p=[0.45, 0.2, 0.25, 0.1]))]
        else:
            s = 3 if r < 0.6 else 1
        styles[i] = s
        pal = PALETTES[s]
        c = np.array(pal[int(rng.integers(len(pal)))]) * (0.94 + 0.1 * rng.random())
        cols[i] = np.clip(c * 255, 0, 255).astype(np.uint8)
        floor_h[i] = 4.0 if s in (0, 4) and h > 40 else float(rng.choice([3.4, 3.6, 3.8, 4.0]))
    return styles, cols, floor_h


# ---------------------------------------------------------------- 地面

ROAD_W = {"motorway": 14, "trunk": 24, "primary": 19, "secondary": 15, "tertiary": 11, "unclassified": 7,
          "residential": 6, "living_street": 5, "service": 4}
PED_W = {"pedestrian": 8, "footway": 3, "steps": 3, "path": 2, "cycleway": 3}


def is_elevated(t):
    return t.get("bridge") not in (None, "no") or (t.get("layer", "0").lstrip("-").isdigit() and int(t.get("layer", "0")) >= 1)


def ground_layers(elements, bid, post=None):
    SS = 4  # 路面覆盖率按 4 倍超采样画
    big = Image.new("L", (N * SS, N * SS), 0)
    dbig = ImageDraw.Draw(big)
    land = Image.new("L", (N, N), PAVE)
    dl = ImageDraw.Draw(land)

    def paint(el, value):
        poly = B.polygon_of(el)
        m = poly and B.mask_of(poly)
        if not m:
            return
        where, mask = m
        a = np.array(land.crop((where[1].start, where[0].start, where[1].stop, where[0].stop)))
        a[mask] = value
        land.paste(Image.fromarray(a), (where[1].start, where[0].start))

    for el in elements:
        t = el.get("tags", {})
        if t.get("leisure") in ("park", "garden", "playground") or t.get("landuse") in ("grass", "forest", "cemetery") or t.get("natural") in ("wood", "scrub"):
            paint(el, GREEN)
    roads = []
    for el in elements:
        t = el.get("tags", {})
        if el["type"] != "way" or "highway" not in t or t.get("tunnel") in ("yes", "building_passage") or t.get("area") == "yes":
            continue
        pts = B.points(el.get("geometry", []))
        if len(pts) < 2:
            continue
        k = t["highway"].replace("_link", "")
        if k in ROAD_W and not is_elevated(t):
            w = ROAD_W[k]
            if t.get("lanes", "").isdigit():
                w = max(w, int(t["lanes"]) * 3.2 + 3.0) if k not in ("service", "residential") else w
            roads.append((pts, w, k, t))
            dbig.line([(x * SS, y * SS) for x, y in pts], fill=255, width=int(w * SS), joint="curve")
            r = w * SS / 2
            for x, y in pts:  # 端点也补圆，路口不缺角
                dbig.ellipse((x * SS - r, y * SS - r, x * SS + r, y * SS + r), fill=255)
        elif k in PED_W and t.get("footway") != "crossing":
            dl.line(pts, fill=PAVE, width=PED_W[k])
    for el in elements:
        t = el.get("tags", {})
        if el["type"] == "way" and t.get("railway") in ("rail", "light_rail", "subway") and not is_elevated(t) and t.get("tunnel") != "yes":
            pts = B.points(el.get("geometry", []))
            if len(pts) > 1 and t.get("railway") != "subway":
                dl.line(pts, fill=RAIL, width=6)
    cov = np.asarray(big, dtype=np.float32).reshape(N, SS, N, SS).mean(axis=(1, 3)) / 255.0
    del big
    land_a = np.array(land)
    if post is not None:
        cov, land_a = post(cov, land_a)
    road = cov > 0.5
    land_a[road] = ROAD
    # 人行道：路边 5 米内、不是路也不是楼
    near = road.copy()
    for _ in range(5):
        p = np.pad(near, 1)
        near = near | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
    land_a[near & ~road & (land_a == PAVE)] = WALK
    return land_a, cov, roads


def chamfer(mask, cap):
    """到 mask 的近似距离（米，3-4 倒角），封顶 cap。"""
    d = np.where(mask, 0.0, cap).astype(np.float32)
    for _ in range(int(cap) + 1):
        p = np.pad(d, 1, constant_values=cap)
        d = np.minimum.reduce([d, p[:-2, 1:-1] + 1, p[2:, 1:-1] + 1, p[1:-1, :-2] + 1, p[1:-1, 2:] + 1,
                               p[:-2, :-2] + 1.414, p[2:, 2:] + 1.414, p[:-2, 2:] + 1.414, p[2:, :-2] + 1.414])
    return np.minimum(d, cap)


# ---------------------------------------------------------------- 楼体网格

def world(i):
    return float(i - H)


def runs(flags):
    """一维布尔数组 → [(起, 止)) 连续段。"""
    if not flags.any():
        return []
    d = np.diff(np.concatenate([[0], flags.astype(np.int8), [0]]))
    s = np.nonzero(d == 1)[0]
    e = np.nonzero(d == -1)[0]
    return list(zip(s, e))


class Geo:
    """按 (块号, 楼号) 归堆的四边形。每个四边形 6 个顶点（不用索引，切片拼接方便）。"""

    def __init__(self):
        self.q = {}  # (tile, key, b) -> [quad...]

    def quad(self, tile, key, b, kind, p0, p1, p2, p3, n):
        self.q.setdefault((tile, key, b), []).append((p0, p1, p2, p3, n, kind))


def ckey(cx, cy, cz):
    return ((cx + 128) << 16) | ((cy + 64) << 8) | (cz + 128)


def split(a, b, step):
    """[a, b) 按 step 的整数倍切开。"""
    out = []
    x = a
    while x < b - 1e-6:
        nx = min(b, (math.floor(x / step + 1e-9) + 1) * step)
        out.append((x, nx))
        x = nx
    return out


def building_geo(geo, b, mask, i0, j0, base, top, tkey, neigh_top):
    """一栋楼：外墙（按面朝向合成长条）+ 屋顶（贪心矩形）。mask 是带一圈空边的局部掩码，局部 (r, c) = 像素 (j0+r, i0+c)。
    不按块切：打坏的块由着色器按「块状态图」把完整网格那部分丢掉（city_bldg.gdshader），体素网格补上。
    neigh_top：外圈（不破坏）用来省掉挨着邻楼看不见的那段墙；核心楼给 None（邻楼塌了要露出来）。"""
    m = mask
    if top - base <= 0:
        return 0
    nq = 0
    for dx, dz in ((+1, 0), (-1, 0), (0, +1), (0, -1)):
        sh = np.zeros_like(m)
        if dx == 1:
            sh[:, :-1] = m[:, 1:]
        elif dx == -1:
            sh[:, 1:] = m[:, :-1]
        elif dz == 1:
            sh[:-1, :] = m[1:, :]
        else:
            sh[1:, :] = m[:-1, :]
        edge = m & ~sh
        if not edge.any():
            continue
        if dx != 0:
            for c in np.nonzero(edge.any(axis=0))[0]:
                for s, e in runs(edge[:, c]):
                    X = world(i0 + c) + (1.0 if dx > 0 else 0.0)
                    za, zb = world(j0 + s), world(j0 + e)
                    lo = base
                    if neigh_top is not None:
                        lo = max(base, neigh_top(i0 + c + dx, j0 + s, j0 + e))
                    if lo >= top:
                        continue
                    if dx > 0:
                        q = ((X, lo, zb), (X, lo, za), (X, top, za), (X, top, zb))
                    else:
                        q = ((X, lo, za), (X, lo, zb), (X, top, zb), (X, top, za))
                    geo.quad(tkey, 0, b, 0, *q, (dx, 0, dz))
                    nq += 1
        else:
            for r in np.nonzero(edge.any(axis=1))[0]:
                for s, e in runs(edge[r, :]):
                    Z = world(j0 + r) + (1.0 if dz > 0 else 0.0)
                    xa, xb = world(i0 + s), world(i0 + e)
                    lo = base
                    if neigh_top is not None:
                        lo = max(base, neigh_top((i0 + s, i0 + e), j0 + r + dz, None))
                    if lo >= top:
                        continue
                    if dz > 0:
                        q = ((xa, lo, Z), (xb, lo, Z), (xb, top, Z), (xa, top, Z))
                    else:
                        q = ((xb, lo, Z), (xa, lo, Z), (xa, top, Z), (xb, top, Z))
                    geo.quad(tkey, 0, b, 0, *q, (dx, 0, dz))
                    nq += 1
    sub = m.copy()
    while sub.any():
        r, c = np.argwhere(sub)[0]
        e = c
        while e < sub.shape[1] and sub[r, e]:
            e += 1
        r2 = r
        while r2 + 1 < sub.shape[0] and sub[r2 + 1, c:e].all():
            r2 += 1
        sub[r:r2 + 1, c:e] = False
        X0, X1 = world(i0 + c), world(i0 + e)
        Z0, Z1 = world(j0 + r), world(j0 + r2 + 1)
        geo.quad(tkey, 0, b, 1, (X0, top, Z0), (X1, top, Z0), (X1, top, Z1), (X0, top, Z1), (0, 1, 0))
        nq += 1
    return nq


def ring_geo(geo, bid, tops, bases, core_flag, cs=2, inner=None):
    """外圈（不破坏）合成一张 cs 米的高度场：格子高 = 格里最高楼顶、楼号 = 那栋。墙只在高低差处出（挨着的楼之间的隔墙没了），
    同一排、同高、同楼的墙和屋顶合并。按 TILE_RING 分格。"""
    n2 = N // cs
    t = np.where((bid > 0) & ~core_flag[bid], tops[bid], -1e9).astype(np.float32)
    if inner is not None:
        # inner = (半宽, 取里面还是外面)：近处 2 米格、远处 4 米格
        lim, want_in = inner
        ii = np.abs(np.arange(N) - H + 0.5)
        inside = (ii[None, :] < lim) & (ii[:, None] < lim)
        t = np.where(inside == want_in, t, -1e9)
    t4 = t.reshape(n2, cs, n2, cs)
    top2 = t4.max(axis=(1, 3))
    arg = t4.transpose(0, 2, 1, 3).reshape(n2, n2, cs * cs).argmax(axis=2)
    bsub = bid.reshape(n2, cs, n2, cs).transpose(0, 2, 1, 3).reshape(n2, n2, cs * cs)
    b2 = np.take_along_axis(bsub, arg[..., None], axis=2)[..., 0]
    b2 = np.where(top2 > -1e8, b2, 0)
    base2 = np.where(b2 > 0, bases[b2], 0.0)
    nq = 0
    tile = lambda i, j: ("r", math.floor((i * cs - H) / TILE_RING), math.floor((j * cs - H) / TILE_RING))
    W = lambda i: float(i * cs - H)
    for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        nt = np.full_like(top2, -1e9)
        if dx == 1:
            nt[:, :-1] = top2[:, 1:]
        elif dx == -1:
            nt[:, 1:] = top2[:, :-1]
        elif dz == 1:
            nt[:-1, :] = top2[1:, :]
        else:
            nt[1:, :] = top2[:-1, :]
        lo = np.maximum(nt, base2)
        has = (b2 > 0) & (top2 > lo + 0.01)
        if dx != 0:
            for c in np.nonzero(has.any(axis=0))[0]:
                col = has[:, c]
                r = 0
                while r < n2:
                    if not col[r]:
                        r += 1
                        continue
                    key = (b2[r, c], top2[r, c], lo[r, c])
                    e = r + 1
                    while e < n2 and col[e] and (b2[e, c], top2[e, c], lo[e, c]) == key:
                        e += 1
                    X = W(c + (1 if dx > 0 else 0))
                    za, zb = W(r), W(e)
                    y0, y1 = float(key[2]), float(key[1])
                    q = ((X, y0, zb), (X, y0, za), (X, y1, za), (X, y1, zb)) if dx > 0 else ((X, y0, za), (X, y0, zb), (X, y1, zb), (X, y1, za))
                    geo.quad(tile(c, r), 0, int(key[0]), 0, *q, (dx, 0, dz))
                    nq += 1
                    r = e
        else:
            for r in np.nonzero(has.any(axis=1))[0]:
                row = has[r, :]
                c = 0
                while c < n2:
                    if not row[c]:
                        c += 1
                        continue
                    key = (b2[r, c], top2[r, c], lo[r, c])
                    e = c + 1
                    while e < n2 and row[e] and (b2[r, e], top2[r, e], lo[r, e]) == key:
                        e += 1
                    Z = W(r + (1 if dz > 0 else 0))
                    xa, xb = W(c), W(e)
                    y0, y1 = float(key[2]), float(key[1])
                    q = ((xa, y0, Z), (xb, y0, Z), (xb, y1, Z), (xa, y1, Z)) if dz > 0 else ((xb, y0, Z), (xa, y0, Z), (xa, y1, Z), (xb, y1, Z))
                    geo.quad(tile(c, r), 0, int(key[0]), 0, *q, (dx, 0, dz))
                    nq += 1
                    c = e
    # 屋顶：同楼同高的格子贪心合矩形
    done = b2 == 0
    for r in range(n2):
        c = 0
        while c < n2:
            if done[r, c]:
                c += 1
                continue
            key = (b2[r, c], top2[r, c])
            e = c + 1
            while e < n2 and not done[r, e] and (b2[r, e], top2[r, e]) == key:
                e += 1
            r2 = r + 1
            while r2 < n2 and all(not done[r2, k] and (b2[r2, k], top2[r2, k]) == key for k in range(c, e)):
                r2 += 1
            done[r:r2, c:e] = True
            y = float(key[1])
            geo.quad(tile(c, r), 0, int(key[0]), 1, (W(c), y, W(r)), (W(e), y, W(r)), (W(e), y, W(r2)), (W(c), y, W(r2)), (0, 1, 0))
            nq += 1
            c = e
    return nq


def write_mesh(geo, path):
    tiles = {}
    for (tk, key, b), quads in geo.q.items():
        tiles.setdefault(tk, []).append((key, b, quads))
    out = bytearray()
    out += b"CTY1" + struct.pack("<I", len(tiles))
    nverts = 0
    for tk in sorted(tiles, key=lambda t: (t[0], t[1], t[2])):
        groups = sorted(tiles[tk], key=lambda g: (g[0], g[1]))
        pos, nrm, uv2, pieces = [], [], [], []
        v = 0
        for key, b, quads in groups:
            start = v
            for p0, p1, p2, p3, n, kind in quads:
                # Godot：顺时针为正面（从外面看）。12-09 晚修：屋顶四边形按 (X0,Z0)→(X1,Z0)→(X1,Z1)→(X0,Z1) 给的，
                # 原来和外墙一样走 (p0, p2, p1…) → 正面朝下、从天上看被剔掉（「房子没顶、天上看是镂空的」）；屋顶反过来绕
                order = (p0, p1, p2, p0, p2, p3) if kind == 1 else (p0, p2, p1, p0, p3, p2)
                for p in order:
                    pos.append(p)
                    nrm.append(n)
                    uv2.append((float(b), float(kind)))
                v += 6
            pieces.append((key & 0xFFFFFFFF, b, start, v - start))
        size = TILE_CORE if tk[0] == "c" else TILE_RING
        out += struct.pack("<iiII II", tk[1], tk[2], size, 1 if tk[0] == "c" else 0, len(pieces), v)
        for pc in pieces:
            out += struct.pack("<IIII", *pc)
        out += np.asarray(pos, dtype="<f4").tobytes()
        out += np.asarray(nrm, dtype="<f4").tobytes()
        out += np.asarray(uv2, dtype="<f4").tobytes()
        nverts += v
    with gzip.open(path, "wb", compresslevel=6) as f:
        f.write(bytes(out))
    return len(tiles), nverts


# ---------------------------------------------------------------- 道具摆点

def seg_points(pts, step, offset=0.0):
    """沿折线每 step 米取点，返回 (x, z, 切线角)。offset：往左手边平移。"""
    out = []
    acc = step * 0.5
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        L = math.hypot(x1 - x0, z1 - z0)
        if L < 1e-6:
            continue
        tx, tz = (x1 - x0) / L, (z1 - z0) / L
        while acc <= L:
            x, z = x0 + tx * acc, z0 + tz * acc
            out.append((x - tz * offset, z + tx * offset, math.atan2(tx, tz)))
            acc += step
        acc -= L
    return out


def props(elements, roads, land, bid, terr, top_of, cov, syn_cross=()):
    def free(x, z, r=1):
        i, j = int(x) + H, int(z) + H
        if not (r <= i < N - r and r <= j < N - r):
            return False
        return (bid[j - r:j + r + 1, i - r:i + r + 1] == 0).all() and (land[j - r:j + r + 1, i - r:i + r + 1] != ROAD).all()

    def gy(x, z):
        i, j = min(max(int(x) + H, 0), N - 1), min(max(int(z) + H, 0), N - 1)
        return float(terr[j, i])

    # 12-09 晚起循环世界、整格都能飞到：街景铺满一格（多出接缝 30 米，接缝那条大道两头各出一半，最后 in_box 再裁）
    BOXL = LY.HP + 30
    inside = lambda x, z, lim=BOXL: abs(x) < lim and abs(z) < lim
    lamps, trees, poles, hedges = [], [], [], []
    for pts, w, k, t in roads:
        wpts = [(x - H, z - H) for x, z in pts]
        if not any(inside(x, z) for x, z in wpts):
            continue
        syn = t.get("syn") == "1"      # 外圈合成的路：路灯 / 行道树稀一点、不立电线杆
        for side in (-1, 1):
            if k in ("trunk", "primary", "secondary", "tertiary"):
                for x, z, a in seg_points(wpts, 36.0 if syn else 28.0, side * (w / 2 + 1.0)):
                    if inside(x, z) and free(x, z):
                        lamps.append([round(x, 2), round(gy(x, z), 2), round(z, 2), round(a + (math.pi if side > 0 else 0), 3)])
                if k in ("trunk", "primary", "secondary"):
                    for x, z, a in seg_points(wpts, 20.0 if syn else 11.0, side * (w / 2 + 2.2)):
                        if inside(x, z) and free(x, z, 1) and rng.random() < 0.85:
                            trees.append([round(x, 2), round(gy(x, z), 2), round(z, 2), round(0.8 + 0.45 * rng.random(), 2)])
                # 绿篱（录像里路口四角、大路两边一段段齐腰高的绿篱 + 矮花坛）：路口 300 米内，贴着路沿
                if k in ("trunk", "primary", "secondary"):
                    for x, z, a in seg_points(wpts, 7.5, side * (w / 2 + 1.0)):
                        if not inside(x, z, 300) or rng.random() > 0.55:
                            continue
                        tx, tz = math.sin(a), math.cos(a)
                        if free(x, z, 0) and free(x + tx * 2.4, z + tz * 2.4, 0) and free(x - tx * 2.4, z - tz * 2.4, 0):
                            hedges.append([round(x, 2), round(gy(x, z), 2), round(z, 2), round(a, 3), round(rng.uniform(3.5, 5.2), 2)])
            if k == "tertiary":
                for x, z, a in seg_points(wpts, 28.0 if syn else 14.0, side * (w / 2 + 1.8)):
                    if inside(x, z) and free(x, z, 1) and rng.random() < (0.4 if syn else 0.5):
                        trees.append([round(x, 2), round(gy(x, z), 2), round(z, 2), round(0.7 + 0.4 * rng.random(), 2)])
            if k in ("residential", "unclassified", "tertiary") and side > 0 and not syn:
                for x, z, a in seg_points(wpts, 26.0, side * (w / 2 + 0.4)):
                    if inside(x, z) and free(x, z, 0):
                        poles.append([round(x, 2), round(gy(x, z), 2), round(z, 2), round(a, 3)])
    # 路口：两条以上的大路共用的点 → 四角各一组红绿灯
    node_count = {}
    for pts, w, k, t in roads:
        if k in ("trunk", "primary", "secondary", "tertiary"):
            for p in pts:
                key = (round(p[0], 1), round(p[1], 1))
                node_count.setdefault(key, set()).add(id(t))
    signals = []
    for el in elements:
        t = el.get("tags", {})
        if el["type"] == "way":
            continue
    for (x, z), s in node_count.items():
        if len(s) >= 2:
            wx, wz = x - H, z - H
            if not inside(wx, wz, BOXL):
                continue
            for a in range(4):
                ang = a * math.pi / 2 + math.pi / 4
                for d in (11.0, 13.5, 16.0, 19.0):
                    px, pz = wx + math.cos(ang) * d, wz + math.sin(ang) * d
                    if free(px, pz, 0):
                        signals.append([round(px, 2), round(gy(px, pz), 2), round(pz, 2), round(math.atan2(-math.cos(ang), -math.sin(ang)), 3)])
                        break
    # 斑马线：OSM 的人行横道线（footway=crossing），条纹垂直于走向
    stripes = []
    for el in elements:
        t = el.get("tags", {})
        if el["type"] != "way" or not (t.get("footway") == "crossing" or t.get("highway") == "crossing" or t.get("crossing") in ("marked", "zebra", "traffic_signals") and t.get("highway") == "footway"):
            continue
        pts = [(x - H, z - H) for x, z in B.points(el.get("geometry", []))]
        if not pts or not inside(*pts[0], BOXL) or math.hypot(*pts[0]) > LY.R_RING:
            continue
        width = 6.0
        # 涩谷全向十字路口那一圈加宽
        if math.hypot(pts[0][0], pts[0][1]) < 60:
            width = 9.0
        for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
            L = math.hypot(x1 - x0, z1 - z0)
            if L < 2:
                continue
            tx, tz = (x1 - x0) / L, (z1 - z0) / L
            s = 0.6
            while s < L - 0.4:
                x, z = x0 + tx * s, z0 + tz * s
                i, j = int(x) + H, int(z) + H
                if 0 <= i < N and 0 <= j < N and cov[j, i] > 0.3:
                    stripes.append([round(x, 2), round(gy(x, z) + 0.03, 3), round(z, 2), round(math.atan2(tx, tz), 4), 0.45, width])
                s += 0.9
    # 外圈合成路口的斑马线：四个口各一道，条纹顺着车道方向、沿过街方向 0.9 米一条
    for cx_, cz_, hx, hz in syn_cross:
        if not inside(cx_, cz_, BOXL):
            continue
        for sgn in (-1, 1):
            xa = cx_ + sgn * (hx + 4.0)       # 东西两个口：横穿横向的路（过街方向 = z）
            s = -hz + 0.6
            while s < hz - 0.4:
                stripes.append([round(xa, 2), round(gy(xa, cz_ + s) + 0.03, 3), round(cz_ + s, 2), 0.0, 0.45, 6.0])
                s += 0.9
            za = cz_ + sgn * (hz + 4.0)       # 南北两个口：横穿竖向的路（过街方向 = x）
            s = -hx + 0.6
            while s < hx - 0.4:
                stripes.append([round(cx_ + s, 2), round(gy(cx_ + s, za) + 0.03, 3), round(za, 2), round(math.pi / 2, 4), 0.45, 6.0])
                s += 0.9
    # 车道线：双向路中线（虚线）、单向的宽路中间一条分道虚线；主路两侧路缘实线
    dashes = []
    for pts, w, k, t in roads:
        if k not in ("trunk", "primary", "secondary", "tertiary"):
            continue
        wpts = [(x - H, z - H) for x, z in pts]
        if t.get("oneway") != "yes" or w >= 9:
            for x, z, a in seg_points(wpts, 8.0):
                if inside(x, z, BOXL) and cov[int(z) + H, int(x) + H] > 0.9:
                    dashes.append([round(x, 2), round(gy(x, z) + 0.03, 3), round(z, 2), round(a, 4), 4.5, 0.15])
        if k in ("trunk", "primary", "secondary"):
            for side in (-1, 1):
                for x, z, a in seg_points(wpts, 3.0, side * (w / 2 - 0.7)):
                    if inside(x, z, BOXL) and cov[int(z) + H, int(x) + H] > 0.9:
                        dashes.append([round(x, 2), round(gy(x, z) + 0.03, 3), round(z, 2), round(a, 4), 3.02, 0.15])
    # 广场 / 空地上的树：9 米一格，周围 3 米都空着（没楼、不是路）才种
    for gz in range(-CORE, CORE, 9):
        for gx in range(-CORE, CORE, 9):
            x, z = gx + rng.uniform(-3, 3), gz + rng.uniform(-3, 3)
            if math.hypot(x, z) < 45:
                continue
            i, j = int(x) + H, int(z) + H
            if land[j, i] == PAVE and free(x, z, 3) and rng.random() < 0.22:
                trees.append([round(x, 2), round(gy(x, z), 2), round(z, 2), round(0.75 + 0.4 * rng.random(), 2)])
            # 外圈公园绿带 / 广场的草地：稀一点的树（留出打架的空地）
            elif land[j, i] == GREEN and math.hypot(x, z) > LY.R_RING and free(x, z, 2) and rng.random() < 0.2:
                trees.append([round(x, 2), round(gy(x, z), 2), round(z, 2), round(0.85 + 0.45 * rng.random(), 2)])
    return {"lamps": lamps, "trees": trees, "poles": poles, "signals": signals, "stripes": stripes, "dashes": dashes, "hedges": hedges}


def billboards(bid, land, terr, tops, bases, styles):
    """招牌 / 广告 / 大屏。返回 [楼号, 中心 x,y,z, 法线 nx,nz, 宽, 高, 种类, 广告号]；种类 0 = 大屏（LED，会动）1 = 静态广告牌 2 = 竖招牌。
    楼是 1 米栅格化的，斜着的立面是一级级台阶：不按栅格边找，而是每栋楼取边界像素、按模糊后掩码的梯度算外法线，
    法线分 16 个方向一组、沿切线方向连成段，一段就是一面「拟合出来的」立面（斜的也行），招牌贴在这段最外沿。
    离路口越近越密：140 米内朝路的长立面挂 LED 大屏（一栋一块，优先朝路口那面），低层每 7~9 米一块竖招牌，上面几层横广告牌。"""
    out = []
    taken = []
    open_ = (land == ROAD) | (land == WALK) | (land == PAVE)
    lim = CORE + 30
    nb = len(tops)
    ad_i = 0
    for b in range(1, nb):
        x0, z0, x1, z1 = bbox_of[b]
        cxw = (x0 + x1 + 1) / 2 - H
        czw = (z0 + z1 + 1) / 2 - H
        dist = math.hypot(cxw, czw)
        hgt = float(tops[b] - bases[b])
        if dist > 340 or hgt < 7 or abs(cxw) > lim or abs(czw) > lim:
            continue
        pad = 9
        i0, j0 = max(x0 - pad, 0), max(z0 - pad, 0)
        i1, j1 = min(x1 + pad + 1, N), min(z1 + pad + 1, N)
        sub = bid[j0:j1, i0:i1]
        m = (sub == b).astype(np.float32)
        if m.sum() < 30:
            continue
        # 边界像素：自己是这栋楼、四邻有一个不是
        mp = np.pad(m, 1)
        inner = (mp[:-2, 1:-1] > 0) & (mp[2:, 1:-1] > 0) & (mp[1:-1, :-2] > 0) & (mp[1:-1, 2:] > 0)
        edge = (m > 0) & ~inner
        # 外法线：5×5 盒子模糊后的梯度取反
        k = 2
        bl = np.zeros_like(m)
        mpp = np.pad(m, k)
        for dj in range(-k, k + 1):
            for di in range(-k, k + 1):
                bl += mpp[k + dj:k + dj + m.shape[0], k + di:k + di + m.shape[1]]
        gz, gx = np.gradient(bl)
        js, is_ = np.nonzero(edge)
        groups = {}
        for j, i in zip(js, is_):
            nx, nz = -gx[j, i], -gz[j, i]
            ln = math.hypot(nx, nz)
            if ln < 1e-3:
                continue
            nx, nz = nx / ln, nz / ln
            # 往外 2~4 米不是楼、5~8 米是路 / 人行道 / 广场
            ok = True
            for d in (2, 3, 4):
                jj, ii = int(round(j + j0 + nz * d)), int(round(i + i0 + nx * d))
                if not (0 <= jj < N and 0 <= ii < N) or bid[jj, ii] != 0:
                    ok = False
                    break
            if not ok:
                continue
            seen = False
            for d in (5, 6, 7, 8):
                jj, ii = int(round(j + j0 + nz * d)), int(round(i + i0 + nx * d))
                if 0 <= jj < N and 0 <= ii < N and open_[jj, ii]:
                    seen = True
                    break
            if not seen:
                continue
            a = math.atan2(nz, nx)
            bin_ = int(round(a / (math.pi / 8))) % 16
            groups.setdefault(bin_, []).append((i + i0 + 0.5 - H, j + j0 + 0.5 - H))
        segs = []
        # 路口边的高楼：朝路口的那一片边界（弧面 / 折面也算一面）整体拟合成一面，挂大屏（QFRONT / MAGNET 那种）
        if dist < 120 and hgt >= 22:
            ox, oz = -cxw / max(dist, 1.0), -czw / max(dist, 1.0)
            fp = [(x, z) for pts in groups.values() for (x, z) in pts]
            if fp:
                arr = np.array(fp)
                # 只要法线大致朝路口的：用像素相对楼心的方向近似
                rel = arr - np.array([cxw, czw])
                rl = np.hypot(rel[:, 0], rel[:, 1]) + 1e-6
                keep = (rel[:, 0] * ox + rel[:, 1] * oz) / rl > 0.55
                if keep.sum() >= 6:
                    a2 = arr[keep]
                    tx2, tz2 = -oz, ox
                    t2 = a2[:, 0] * tx2 + a2[:, 1] * tz2
                    s2 = a2[:, 0] * ox + a2[:, 1] * oz
                    L2 = float(t2.max() - t2.min()) + 1.0
                    if L2 >= 10.0:
                        segs.append((L2 + 1000.0, (float(t2.min()) - 0.5, float(t2.max()) + 0.5), float(s2.max()) + 0.5, ox, oz, tx2, tz2))
        for bin_, pts in groups.items():
            a = bin_ * math.pi / 8
            nx, nz = math.cos(a), math.sin(a)
            tx, tz = -nz, nx
            arr = np.array(pts)
            t = arr[:, 0] * tx + arr[:, 1] * tz
            sv = arr[:, 0] * nx + arr[:, 1] * nz
            order = np.argsort(t)
            t, sv = t[order], sv[order]
            # 沿切线连成段（隔 2.5 米以上断开），同一段里法向偏移别差太多（是同一面墙）
            st = 0
            for q in range(1, len(t) + 1):
                if q == len(t) or t[q] - t[q - 1] > 2.5:
                    tt, ss = t[st:q], sv[st:q]
                    L = float(tt[-1] - tt[0]) + 1.0
                    if L >= 4.0 and float(ss.max() - ss.min()) < 2.5:
                        segs.append((L, (float(tt[0]) - 0.5, float(tt[-1]) + 0.5), float(ss.max()) + 0.5, nx, nz, tx, tz))
                    st = q
        if not segs:
            continue
        # 先朝路口的那面、长的
        def facing(g):
            return max(0.0, -(g[3] * cxw + g[4] * czw) / max(dist, 1.0))
        segs.sort(key=lambda g: -(g[0] * (1.0 + 3.0 * facing(g) ** 2)))
        density = 1.0 if dist < 150 else (0.7 if dist < 240 else 0.4)
        screen = False
        for L, (ta, tb), soff, nx, nz, tx, tz in segs:
            front = L > 999.0
            L = L - 1000.0 if front else L
            def at(t, up_off=0.15):
                return t * tx + (soff + up_off) * nx, t * tz + (soff + up_off) * nz
            mx, mz = at((ta + tb) / 2)
            gi = min(max(int(round(mx + nx * 3 + H)), 0), N - 1)
            gj = min(max(int(round(mz + nz * 3 + H)), 0), N - 1)
            ground = float(terr[gj, gi])
            items = []
            fc = max(0.0, -(nx * cxw + nz * czw) / max(dist, 1.0))
            if not screen and dist < 150 and L >= (10 if front else 12) and hgt >= 22:
                w = min(L * (0.9 if front else 0.82), 30.0)
                h = min(w * 0.5625, hgt * 0.55)
                w = h / 0.5625
                y = min(max(float(bases[b]) + 9.0, ground + 7.0) + h * 0.5, float(tops[b]) - h * 0.5 - 1.5)
                items.append(((ta + tb) / 2, y, w, h, 0))
                screen = True
            else:
                # 横广告牌（上面几层）
                if hgt >= 14 and L >= 6 and rng.random() < 0.6 * density:
                    w = min(L * (0.4 + rng.random() * 0.35), 16.0)
                    w = max(w, 4.0)
                    h = w * (0.45 + rng.random() * 0.15)
                    y = min(ground + 8.0 + rng.random() * max(hgt - h - 10.0, 0.0), float(tops[b]) - h * 0.5 - 1.0)
                    tc = ta + w * 0.5 + rng.random() * max(L - w, 0.0)
                    items.append((tc, y + h * 0.5, w, h, 0 if (dist < 160 and rng.random() < 0.35) else 1))
            # 低层的竖招牌
            if hgt <= 70:
                t = ta + 1.0 + rng.random() * 2.0
                while t < tb - 0.8:
                    if rng.random() < 0.75 * density:
                        h = min(max(hgt * (0.3 + rng.random() * 0.4), 3.0), 14.0)
                        w = min(max(h * 0.2, 0.9), 1.7)
                        y = ground + 3.8 + rng.random() * 1.2 + h * 0.5
                        if y + h * 0.5 < float(tops[b]) - 0.5:
                            items.append((t, y, w, h, 2))
                    t += 6.5 + rng.random() * 3.0
                # 一楼门头上的小横牌
                if L >= 5 and rng.random() < 0.7 * density:
                    w = min(L * 0.6, 8.0)
                    items.append(((ta + tb) / 2 + (rng.random() - 0.5) * max(L - w, 0) * 0.5, ground + 3.3, w, 0.9, 1))
            for tc, y, w, h, kind in items:
                bx, bz = at(tc)
                if any(math.hypot(bx - q[0], bz - q[1]) < (w + q[2]) * 0.5 and abs(y - q[3]) < (h + q[4]) * 0.5 for q in taken):
                    continue
                taken.append((bx, bz, w, y, h))
                ad = ad_i % 24 if kind != 2 else ad_i % 16
                ad_i += 7 if kind != 2 else 5
                out.append([b, round(bx, 2), round(y, 2), round(bz, 2), round(nx, 4), round(nz, 4), round(w, 2), round(h, 2), kind, ad])
    print("招牌 / 大屏：%d 块（大屏 %d、横牌 %d、竖牌 %d）" % (len(out), sum(1 for o in out if o[8] == 0), sum(1 for o in out if o[8] == 1),
                                               sum(1 for o in out if o[8] == 2)), flush=True)
    return out


def tower_screens(towers, tops, bases):
    """地标塔：朝路口那面、靠顶上挂一块大屏（远远就认得出来）。"""
    out = []
    for k, b in enumerate(towers):
        x0, z0, x1, z1 = bbox_of[b]
        cxw, czw = (x0 + x1 + 1) / 2 - H, (z0 + z1 + 1) / 2 - H
        if abs(cxw) >= abs(czw):
            nx, nz = (-1.0 if cxw > 0 else 1.0), 0.0
            fx = (x0 - H if cxw > 0 else x1 + 1 - H) + nx * 0.15
            L = z1 - z0 + 1
            bx, bz = fx, czw
        else:
            nx, nz = 0.0, (-1.0 if czw > 0 else 1.0)
            fz = (z0 - H if czw > 0 else z1 + 1 - H) + nz * 0.15
            L = x1 - x0 + 1
            bx, bz = cxw, fz
        w = min(L * 0.82, 36.0)
        h = w * 0.5625
        y = float(tops[b]) - 8.0 - h * 0.5
        out.append([b, round(bx, 2), round(y, 2), round(bz, 2), nx, nz, round(w, 2), round(h, 2), 0, (k * 7) % 24])
    return out


def roof_units(bid, tops, n_b, core_flag, area):
    out = []
    for b in range(1, n_b):
        if not core_flag[b] or area[b] < 60:
            continue
        n = int(min(1 + area[b] / 180, 7) * (0.4 + rng.random()))
        if n == 0:
            continue
        x0, z0, x1, z1 = bbox_of[b]
        tries = 0
        while n > 0 and tries < 20:
            tries += 1
            i = int(rng.integers(x0 + 1, max(x1, x0 + 2)))
            j = int(rng.integers(z0 + 1, max(z1, z0 + 2)))
            sx, sz = float(rng.choice([1.5, 2.0, 3.0, 4.0])), float(rng.choice([1.5, 2.0, 3.0]))
            if (bid[j:j + int(sz) + 2, i:i + int(sx) + 2] != b).any():
                continue
            kind = int(rng.choice(3, p=[0.6, 0.25, 0.15]))
            sy = {0: 1.2 + rng.random() * 0.6, 1: 2.6 + rng.random(), 2: 0.9}[kind]
            out.append([b, round(i - H + sx / 2 + 0.5, 2), round(tops[b], 2), round(j - H + sz / 2 + 0.5, 2), sx, round(sy, 2), sz, kind])
            n -= 1
    return out


bid_bbox = None
bbox_of = None

# 12-09 晚：用户认可的那版烘焙（外圈改版前）。核心里的随机结果（楼的样式 / 颜色 / 层高 / 种子、招牌、屋顶设备、树、绿篱）照它来，
# 外圈改版后核心看起来和认可的那版一模一样（随机数流因为外圈改了会整体错位）
PREV = os.path.join(os.path.dirname(RAW), "approved_1209")
PREV_DT = np.dtype([("base", "<f4"), ("top", "<f4"), ("fh", "<f4"), ("style", "u1"), ("r", "u1"), ("g", "u1"), ("b", "u1"),
                    ("core", "u1"), ("seed", "u1"), ("x0", "<u2"), ("z0", "<u2"), ("x1", "<u2"), ("z1", "<u2"), ("pad", "<u2"), ("area", "<u4")])


def load_prev():
    if not os.path.exists(os.path.join(PREV, "meta.json")):
        print("没有认可版的烘焙（%s），核心按这次的随机数来" % PREV, flush=True)
        return None
    with gzip.open(os.path.join(PREV, "grid.bin.gz"), "rb") as f:
        raw = f.read()
    old_bid = np.frombuffer(raw, dtype="<u2", count=N * N, offset=N * N * 2).reshape(N, N)
    with open(os.path.join(PREV, "bldg.bin"), "rb") as f:
        bl = f.read()
    recs = np.frombuffer(bl, dtype=PREV_DT, offset=4)
    with open(os.path.join(PREV, "meta.json"), encoding="utf-8") as f:
        meta = json.load(f)
    return old_bid, recs, meta


def elevated(elements, terr, y_ref):
    out = []
    for el in elements:
        t = el.get("tags", {})
        if el["type"] != "way" or not is_elevated(t) or t.get("tunnel") == "yes":
            continue
        if t.get("railway") in ("rail", "light_rail", "subway"):
            kind, w, clr = 0, 7.0, 8.5
        elif t.get("highway") in ("motorway", "motorway_link"):
            kind, w, clr = 1, 9.0 if t.get("highway") == "motorway" else 7.0, 13.0
        elif t.get("highway") in ("trunk", "primary", "secondary", "tertiary"):
            kind, w, clr = 2, 12.0, 6.5
        elif t.get("highway") in ("footway", "pedestrian", "steps") and t.get("bridge") not in (None, "no"):
            kind, w, clr = 3, 4.0, 6.0
        else:
            continue
        layer = int(t.get("layer", "1")) if t.get("layer", "1").lstrip("-").isdigit() else 1
        if kind == 1:
            clr = 8.0 + 5.0 * max(layer, 1)
        pts = [(x - H, z - H) for x, z in B.points(el.get("geometry", []))]
        RC = LY.R_RING - LY.RING_W / 2 - 3.0     # 高架只留核心：跨出去的那段截在环形大道里沿
        for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
            ra, rb = math.hypot(x0, z0), math.hypot(x1, z1)
            if ra > RC and rb > RC:
                continue
            if ra > RC or rb > RC:
                if ra > RC:
                    x0, z0, x1, z1 = x1, z1, x0, z0
                lo, hi = 0.0, 1.0
                for _ in range(30):
                    m = (lo + hi) / 2
                    if math.hypot(x0 + (x1 - x0) * m, z0 + (z1 - z0) * m) < RC:
                        lo = m
                    else:
                        hi = m
                x1, z1 = x0 + (x1 - x0) * lo, z0 + (z1 - z0) * lo
                if math.hypot(x1 - x0, z1 - z0) < 1.0:
                    continue
            gy = lambda x, z: float(terr[min(max(int(z) + H, 0), N - 1), min(max(int(x) + H, 0), N - 1)])
            out.append([round(x0, 2), round(z0, 2), round(x1, 2), round(z1, 2), w, round(max(gy(x0, z0), gy(x1, z1)) + clr, 2), kind])
    return out


# ---------------------------------------------------------------- 主流程

def main():
    global bid_bbox, bbox_of
    os.makedirs(OUT, exist_ok=True)
    unique = {}
    import glob
    for path in sorted(glob.glob(os.path.join(RAW, "osm", "*.json"))):
        with open(path, "rb") as f:
            for el in json.load(f)["elements"]:
                key = (el["type"], el["id"])
                if key not in unique or "members" in el:
                    unique[key] = el
    elements = list(unique.values())
    print("OSM 要素", len(elements), flush=True)

    t = terrain()
    RR = LY.radius_map(N, H)
    t = LY.smooth_outer(t, RR)
    t = LY.periodic_edge(t, N, H)
    y_ref = float(t[H, H])
    terr = (t - y_ref).astype(np.float32)
    print("路口海拔 %.2f 米, 相对高差 %.1f ~ %.1f" % (y_ref, terr.min(), terr.max()), flush=True)

    raw_bid, info = load_buildings(elements)
    # 12-09 晚：实测数据只留路口核心；外圈是合成的路网 / 街区（city_layout.py）
    raw_bid = LY.clip_core(raw_bid, len(info), RR, H, N)
    syn_cov = LY.road_cov(N, H, RR)
    syn_blds, syn_greens = LY.lots(H, rng)
    syn_green = LY.green_mask(N, H, RR, syn_greens)

    def post(cov_, land_):
        cov_ = np.where(RR > LY.R_RING, 0.0, cov_).astype(np.float32)
        land_[RR > LY.R_KEEP + 4] = PAVE            # 实测的公园 / 地面铁路也只留核心
        cov_ = np.maximum(cov_, syn_cov)
        land_[syn_green] = GREEN
        return cov_, land_

    land, cov, roads = ground_layers(elements, raw_bid, post)
    roads = LY.clip_roads(roads, H) + LY.polylines(H)
    for x0, z0, x1, z1, hh, tag in syn_blds:
        idx = len(info)
        info.append([float(hh), "syn:" + tag])
        sl = (slice(z0 + H, z1 + H), slice(x0 + H, x1 + H))
        raw_bid[sl] = np.where(raw_bid[sl] == 0, idx, raw_bid[sl])
    # 路面上（覆盖率 > 0.6）不留楼：OSM 楼轮廓 / PLATEAU 偶尔压到路边一米
    bid, info = clean_ids(raw_bid, info, cov > 0.6)
    towers = [b for b in range(1, len(info)) if info[b][1] == "syn:tower"]
    n_b = len(info)
    print("楼", n_b - 1, flush=True)
    land[(bid > 0)] = UNDER

    flat = bid.ravel()
    area = np.bincount(flat, minlength=n_b).astype(np.float64)
    tsum = np.bincount(flat, weights=terr.ravel(), minlength=n_b)
    tmin = np.full(n_b, 1e9)
    np.minimum.at(tmin, flat, terr.ravel())
    tmean = tsum / np.maximum(area, 1)
    heights = np.array([0.0] + [max(float(x[0]), 3.0) for x in info[1:]])
    tops = np.array([q_half(tmean[b] + heights[b]) if b else 0.0 for b in range(n_b)])
    bases = np.array([q_half(tmin[b], down=True) - 1.0 if b else 0.0 for b in range(n_b)])
    js, is_ = np.nonzero(bid)
    bb = np.zeros((n_b, 4), dtype=np.int64)
    bb[:, 0] = N
    bb[:, 1] = N
    np.minimum.at(bb[:, 0], bid[js, is_], is_)
    np.minimum.at(bb[:, 1], bid[js, is_], js)
    np.maximum.at(bb[:, 2], bid[js, is_], is_)
    np.maximum.at(bb[:, 3], bid[js, is_], js)
    cx = np.bincount(flat, weights=np.tile(np.arange(N), N), minlength=n_b) / np.maximum(area, 1) - H
    cz = np.bincount(flat, weights=np.repeat(np.arange(N), N), minlength=n_b) / np.maximum(area, 1) - H
    core_flag = (np.abs(cx) < CORE) & (np.abs(cz) < CORE)
    core_flag[0] = False
    bbox_of = {b: (int(bb[b, 0]), int(bb[b, 1]), int(bb[b, 2]), int(bb[b, 3])) for b in range(1, n_b)}
    bid_bbox = {}
    road = land == ROAD
    near_road = np.zeros(n_b, dtype=bool)
    rn = road.copy()
    for _ in range(4):
        p = np.pad(rn, 1)
        rn = rn | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
    near_road[np.unique(bid[rn & (bid > 0)])] = True
    styles, cols, floor_h = assign_styles(n_b, heights, area, near_road, np.hypot(cx, cz))
    seeds = rng.integers(0, 256, size=n_b).astype(np.int64)
    prev = load_prev()
    old_of = np.zeros(n_b, dtype=np.int64)       # 新楼号 → 认可版里的楼号（合成楼 = 0）
    if prev is not None:
        old_bid, recs, _pm = prev
        uniq, first = np.unique(bid.ravel(), return_index=True)
        ob = old_bid.ravel()[first].astype(np.int64)
        for b, o in zip(uniq, ob):
            if b > 0 and not str(info[b][1]).startswith("syn") and 0 < o < len(recs):
                old_of[b] = o
        real = np.nonzero(old_of)[0]
        styles[real] = recs["style"][old_of[real]]
        cols[real, 0] = recs["r"][old_of[real]]
        cols[real, 1] = recs["g"][old_of[real]]
        cols[real, 2] = recs["b"][old_of[real]]
        floor_h[real] = recs["fh"][old_of[real]]
        seeds[real] = recs["seed"][old_of[real]]
        print("核心 %d 栋楼的样式 / 颜色 / 种子照认可版" % len(real), flush=True)
    for b in towers:      # 地标塔：玻璃幕墙 / 金属格栅，颜色亮一点、好认
        styles[b] = 0 if b % 3 else 4
        cols[b] = np.clip(np.array([(0.70, 0.80, 0.92), (0.78, 0.86, 0.90), (0.86, 0.84, 0.92)][b % 3]) * 255, 0, 255).astype(np.uint8)
        floor_h[b] = 4.2
    # 路口的几栋地标按录像定样式 / 颜色（按位置找楼号）：QFRONT 一带亮玻璃、MAGNET 白色横带、109 银色格栅
    for (lx, lz), (st, col, fh) in {(-18, -44): (0, (0.72, 0.80, 0.88), 4.2), (-6, -60): (0, (0.70, 0.78, 0.86), 4.2),
                                     (36, -45): (2, (0.93, 0.93, 0.91), 3.8), (-152, -12): (4, (0.86, 0.87, 0.89), 3.6)}.items():
        lb = int(bid[H + lz, H + lx])
        if lb > 0:
            styles[lb] = st
            cols[lb] = np.clip(np.array(col) * 255, 0, 255).astype(np.uint8)
            floor_h[lb] = fh

    # 地面层：R 地类 / G 路面覆盖率 / B 离楼距离 / A 离路距离（米 × 32，封顶 8 米）
    d_b = chamfer(bid > 0, 8.0)
    d_r = chamfer(cov > 0.5, 8.0)
    ground = np.stack([land.astype(np.uint8), np.clip(cov * 255, 0, 255).astype(np.uint8),
                       np.clip(d_b * 31.8, 0, 255).astype(np.uint8), np.clip(d_r * 31.8, 0, 255).astype(np.uint8)], axis=-1)
    th = np.clip(np.round(terr * 100 + 5000), 0, 65535).astype("<u2")
    with gzip.open(os.path.join(OUT, "grid.bin.gz"), "wb", compresslevel=6) as f:
        f.write(th.tobytes())
        f.write(bid.astype("<u2").tobytes())
        f.write(ground.tobytes())
    print("grid 写好", flush=True)

    # 楼表：每栋 32 字节
    tb = bytearray(struct.pack("<I", n_b))
    for b in range(n_b):
        x0, z0, x1, z1 = (0, 0, 0, 0) if b == 0 else bbox_of[b]
        tb += struct.pack("<fffBBBBBBHHHHHI", float(bases[b]), float(tops[b]), float(floor_h[b]), int(styles[b]),
                          *[int(c) for c in cols[b]], 1 if core_flag[b] else 0, int(seeds[b]),
                          x0, z0, x1, z1, 0, int(area[b]))
    with open(os.path.join(OUT, "bldg.bin"), "wb") as f:
        f.write(tb)

    # 网格
    geo = Geo()
    nq = 0

    def neigh_top_fn(i, j0, j1):
        # 外圈墙外那一排像素上的邻楼最低顶高（没楼 = 地面以下）
        if isinstance(i, tuple):  # 横墙：(i0, i1), j
            seg = bid[j0, i[0]:i[1]] if 0 <= j0 < N else np.zeros(1, dtype=np.int32)
        else:
            seg = bid[j0:j1, i] if 0 <= i < N else np.zeros(1, dtype=np.int32)
        if (seg == 0).any():
            return -1e9
        return float(tops[seg].min())

    nq += ring_geo(geo, bid, tops, bases, core_flag, 2, (704, True))
    nq += ring_geo(geo, bid, tops, bases, core_flag, 4, (704, False))
    print("  外圈", nq, flush=True)
    for b in range(1, n_b):
        if not core_flag[b]:
            continue
        x0, z0, x1, z1 = bbox_of[b]
        i0, j0 = x0 - 1, z0 - 1
        m = np.zeros((z1 - z0 + 3, x1 - x0 + 3), dtype=bool)
        m[1:-1, 1:-1] = bid[z0:z1 + 1, x0:x1 + 1] == b
        if core_flag[b]:
            tkey = ("c", math.floor(cx[b] / TILE_CORE), math.floor(cz[b] / TILE_CORE))
        else:
            tkey = ("r", math.floor(cx[b] / TILE_RING), math.floor(cz[b] / TILE_RING))
        nq += building_geo(geo, b, m, i0, j0, float(bases[b]), float(tops[b]), tkey, None if core_flag[b] else neigh_top_fn)
        if b % 1000 == 0:
            print("  网格", b, nq, flush=True)
    n_tiles, n_verts = write_mesh(geo, os.path.join(OUT, "mesh.bin.gz"))
    print("网格：四边形 %d，格子 %d，顶点 %d" % (nq, n_tiles, n_verts), flush=True)

    pr = props(elements, roads, land, bid, terr, tops, cov, LY.crossings(H))
    pr["boards"] = billboards(bid, land, terr, tops, bases, styles) + tower_screens(towers, tops, bases)
    pr["roof"] = roof_units(bid, tops, n_b, core_flag, area)
    if prev is not None:
        # 核心（实测楼）的招牌 / 屋顶设备、环里面的树 / 绿篱：用认可版的（楼号换成新的）
        new_of = {int(o): int(b) for b, o in enumerate(old_of) if o > 0}
        pp = prev[2]["props"]
        keep_r = LY.R_KEEP - 1.0
        nb0 = len(pr["boards"])
        pr["boards"] = [e for e in pr["boards"] if old_of[e[0]] == 0] +             [[new_of[e[0]]] + e[1:] for e in pp["boards"] if e[0] in new_of and math.hypot(e[1], e[3]) < keep_r]
        pr["roof"] = [e for e in pr["roof"] if old_of[e[0]] == 0] +             [[new_of[e[0]]] + e[1:] for e in pp["roof"] if e[0] in new_of and math.hypot(e[1], e[3]) < keep_r]
        r_in = LY.R_RING - LY.RING_W / 2 - 2.0
        for k in ("trees", "hedges"):
            pr[k] = [e for e in pr[k] if math.hypot(e[0], e[2]) >= r_in] + [e for e in pp[k] if math.hypot(e[0], e[2]) < r_in]
        print("认可版带过来：招牌 %d（这次自己算的 %d）、屋顶 %d、树 %d、绿篱 %d" % (
            sum(1 for e in pr["boards"] if old_of[e[0]] > 0), nb0, sum(1 for e in pr["roof"] if old_of[e[0]] > 0),
            sum(1 for e in pr["trees"] if math.hypot(e[0], e[2]) < r_in), sum(1 for e in pr["hedges"] if math.hypot(e[0], e[2]) < r_in)), flush=True)
    pr["elevated"] = elevated(elements, terr, y_ref)
    # 循环世界：道具只留 [-HP, HP) 这一格里的（接缝上的那条大道两头各出一半，折回后正好一套）
    nb_all = sum(len(v) for k, v in pr.items() if k != "elevated")
    for k in ("lamps", "trees", "poles", "signals", "stripes", "dashes", "hedges"):
        pr[k] = [e for e in pr[k] if LY.in_box(float(e[0]), float(e[2]))]
    for k in ("boards", "roof"):
        pr[k] = [e for e in pr[k] if LY.in_box(float(e[1]), float(e[3]))]
    print("循环世界：道具 %d → %d（接缝外的去掉）" % (nb_all, sum(len(v) for k, v in pr.items() if k != "elevated")), flush=True)
    named = []
    for el in elements:
        tg = el.get("tags", {})
        if tg.get("name") and tg.get("building") not in (None, "no"):
            poly = B.polygon_of(el)
            if poly:
                xs = [p[0] for r in poly[0] for p in r]
                zs = [p[1] for r in poly[0] for p in r]
                x, z = sum(xs) / len(xs) - H, sum(zs) / len(zs) - H
                if math.hypot(x, z) < LY.R_KEEP:
                    i, j = int(x) + H, int(z) + H
                    named.append({"name": tg["name"], "x": round(x, 1), "z": round(z, 1), "bid": int(bid[j, i]),
                                  "top": round(float(tops[bid[j, i]]), 1) if bid[j, i] else None})
    meta = {
        "area": "东京 涩谷全向十字路口", "N": N, "period": LY.PERIOD, "core": CORE, "chunk": CH, "voxel": VOX, "tile_core": TILE_CORE, "tile_ring": TILE_RING,
        "y_ref_m": round(y_ref, 2), "buildings": n_b - 1, "core_buildings": int(core_flag.sum()),
        "layout": {"r_keep": LY.R_KEEP, "r_ring": LY.R_RING, "ring_w": LY.RING_W, "r_belt": LY.R_BELT, "pitch": LY.PITCH,
                   "towers": [[round(float(cx[b]), 1), round(float(cz[b]), 1), round(float(tops[b]), 1)] for b in towers]},
        "terrain_range": [round(float(terr.min()), 2), round(float(terr.max()), 2)],
        "quads": nq, "tiles": n_tiles, "verts": n_verts,
        "counts": {k: len(v) for k, v in pr.items()},
        "props": pr, "named": named,
        "attribution": ["地形: 国土地理院 標高タイル (加工して作成)",
                        "楼高: 国土交通省 Project PLATEAU 3D都市モデル (加工して作成)",
                        "楼房/道路: © OpenStreetMap contributors (ODbL)"],
    }
    with open(os.path.join(OUT, "meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, separators=(",", ":"))
    print(json.dumps({k: v for k, v in meta.items() if k not in ("props", "named")}, ensure_ascii=False, indent=1))
    hi = sorted([(tops[b] - bases[b], b) for b in range(1, n_b) if core_flag[b]], reverse=True)[:10]
    print("核心最高的 10 栋（高, 号, 重心）:", [(round(h, 1), b, round(cx[b]), round(cz[b])) for h, b in hi])
    # 俯视预览
    prev = np.zeros((N, N, 3), dtype=np.float32)
    lc = np.array([[200, 196, 188], [70, 72, 78], [176, 150, 140], [120, 170, 100], [110, 100, 100], [90, 140, 200], [0, 0, 0]], dtype=np.float32)
    prev[:] = lc[land]
    bmask = bid > 0
    hv = np.clip((tops[bid] - bases[bid]) / 120.0, 0, 1)[..., None]
    prev[bmask] = (cols[bid][bmask] * (0.6 + 0.4 * hv[bmask]))
    Image.fromarray(prev.astype(np.uint8)).crop((H - CORE - 64, H - CORE - 64, H + CORE + 64, H + CORE + 64)).save(
        os.path.join(os.path.dirname(RAW), "out", "bake_preview.png"))


if __name__ == "__main__":
    os.makedirs(os.path.join(os.path.dirname(RAW), "out"), exist_ok=True)
    main()
