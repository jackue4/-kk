"""各城市大场景地形的共用工具：坐标换算、OSM 下载、栅格化、出图、空地分析。

约定（和 _tasks/tokyo 的浅草版一致）：3456×3456 像素，1 像素 = 1 米，北在上（投影网格北），
x 向东、y 向南。输出到 <区>/out/，原始数据在 <区>/raw/。
用 python -I -X utf8 运行；这台机器 Python 的根证书过期，联网一律走 curl。
"""
import glob
import json
import math
import os
import subprocess
import sys
import time

import cv2
import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
WORLDS = os.path.dirname(HERE)
UA = "heightmap-fetcher/1.0"
N = 3456

# 地类编号（landuse.png 的像素值）
GROUND, WATER, GREEN, ROAD, RAIL, BRIDGE, BUILDING, FOREST, SAND = range(9)
LAND_NAMES = ["空地", "水", "绿地", "道路", "铁路", "桥", "建筑", "树林", "沙滩"]
# 路画多宽（米）；画面用的路边线 road_edge.py 也按这张表
ROAD_WIDTH = {"motorway": 16, "trunk": 20, "primary": 16, "secondary": 14, "tertiary": 11,
              "unclassified": 8, "residential": 7, "living_street": 5, "service": 4, "track": 4,
              "pedestrian": 8, "footway": 2, "path": 2, "steps": 2, "cycleway": 3}


# ---------------------------------------------------------------- 坐标

def lv95(lat, lon):
    """WGS84 → 瑞士 LV95（swisstopo 近似公式，约 1 米精度）"""
    p = (lat * 3600 - 169028.66) / 10000
    l = (lon * 3600 - 26782.5) / 10000
    e = 2600072.37 + 211455.93 * l - 10938.51 * l * p - 0.36 * l * p * p - 44.54 * l ** 3
    n = (1200147.07 + 308807.95 * p + 3745.25 * l * l + 76.63 * p * p
         - 194.56 * l * l * p + 119.79 * p ** 3)
    return e, n


def utm(zone):
    """返回 WGS84 → UTM 北半球某带的函数（Krüger 级数，毫米级）"""
    a, f, k0 = 6378137.0, 1 / 298.257223563, 0.9996
    n = f / (2 - f)
    big_a = a / (1 + n) * (1 + n * n / 4 + n ** 4 / 64)
    al = [n / 2 - 2 * n ** 2 / 3 + 5 * n ** 3 / 16, 13 * n ** 2 / 48 - 3 * n ** 3 / 5, 61 * n ** 3 / 240]
    cm = math.radians(zone * 6 - 183)

    def fwd(lat, lon):
        phi, lam = math.radians(lat), math.radians(lon) - cm
        c = 2 * math.sqrt(n) / (1 + n)
        t = math.sinh(math.atanh(math.sin(phi)) - c * math.atanh(c * math.sin(phi)))
        xi = math.atan2(t, math.cos(lam))
        eta = math.atanh(math.sin(lam) / math.sqrt(1 + t * t))
        e = 500000 + k0 * big_a * (eta + sum(al[j] * math.cos(2 * (j + 1) * xi) * math.sinh(2 * (j + 1) * eta) for j in range(3)))
        nn = k0 * big_a * (xi + sum(al[j] * math.sin(2 * (j + 1) * xi) * math.cosh(2 * (j + 1) * eta) for j in range(3)))
        return e, nn
    return fwd


class Area:
    def __init__(self, key, title, fwd, e0, n_top, center, crs):
        self.key, self.title, self.fwd, self.e0, self.n_top, self.center, self.crs = key, title, fwd, e0, n_top, center, crs
        self.dir = os.path.join(WORLDS, key)
        self.raw = os.path.join(self.dir, "raw")
        self.out = os.path.join(self.dir, "out")

    def to_px(self, lat, lon):
        e, n = self.fwd(lat, lon)
        return e - self.e0, self.n_top - n

    def inv(self, e, n):
        lat, lon = self.center
        for _ in range(8):
            ce, cn = self.fwd(lat, lon)
            lat += (n - cn) / 110950.0
            lon += (e - ce) / (111320.0 * math.cos(math.radians(lat)))
        return lat, lon

    def bbox(self, pad=0.0):
        """(南, 西, 北, 东)，外扩 pad 米"""
        pts = [self.inv(self.e0 + dx, self.n_top - dy) for dx in (-pad, N + pad) for dy in (-pad, N + pad)]
        return (min(p[0] for p in pts), min(p[1] for p in pts), max(p[0] for p in pts), max(p[1] for p in pts))

    def e_range(self):
        return self.e0, self.e0 + N

    def n_range(self):
        return self.n_top - N, self.n_top


# ---------------------------------------------------------------- 联网

def curl(*args, data=None, tries=5, wait=10):
    for i in range(tries):
        r = subprocess.run(["curl", "-sS", "--fail", "-m", "900", "-A", UA, *args], input=data, capture_output=True)
        if r.returncode == 0:
            return r.stdout
        print("重试:", r.stderr.decode(errors="replace").strip(), flush=True)
        time.sleep(wait * 2 ** i)
    raise SystemExit("联网失败: " + " ".join(args[-1:]))


def curl_file(url, path):
    """下载到文件（断了会重来），已存在就跳过。"""
    if os.path.exists(path):
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    curl("-o", path + ".part", url)
    os.replace(path + ".part", path)


OSM_BATCHES = {
    "buildings": ['way["building"]'],
    "parts": ['way["building:part"]', 'way["man_made"]'],
    "ways": ['way["highway"]', 'way["railway"]', 'way["waterway"]', 'way["bridge"]'],
    "areas": ['way["natural"~"^(water|wood|scrub|beach|sand|grassland|bare_rock|scree|cliff)$"]',
              'way["waterway"="riverbank"]', 'way["leisure"]', 'way["landuse"]'],
    # 关系要用 out body 才带得回成员形状
    "relations": ['relation["building"]', 'relation["leisure"="park"]', 'relation["landuse"~"^(forest|grass)$"]',
                  'relation["natural"="wood"]'],
}
OSM_WATER_RELATIONS = ['relation["natural"="water"]', 'relation["waterway"="riverbank"]']


OVERPASS = ["https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter",
            "https://overpass.private.coffee/api/interpreter"]


def overpass(query):
    """主站忙就轮换镜像，一轮不行歇一会儿再来。"""
    for rnd in range(4):
        for url in OVERPASS:
            r = subprocess.run(["curl", "-sS", "--fail", "-m", "600", "-A", UA, "--data-urlencode", "data@-", url],
                               input=query.encode(), capture_output=True)
            if r.returncode == 0 and r.stdout.lstrip()[:1] == b"{":
                return r.stdout
            print("重试:", url.split("/")[2], r.stderr.decode(errors="replace").strip()[:80], flush=True)
        time.sleep(20 * (rnd + 1))
    raise SystemExit("Overpass 各镜像都不可用")


def fetch_osm(area, water_relations=True):
    s, w, n, e = area.bbox(20)
    box = f"({s:.6f},{w:.6f},{n:.6f},{e:.6f})"
    os.makedirs(os.path.join(area.raw, "osm"), exist_ok=True)
    batches = {k: list(v) for k, v in OSM_BATCHES.items()}
    if water_relations:
        batches["relations"] += OSM_WATER_RELATIONS
    for name, keys in batches.items():
        path = os.path.join(area.raw, "osm", name + ".json")
        if not os.path.exists(path):
            verbosity = "body" if name == "relations" else "tags"
            query = "[out:json][timeout:170];(" + "".join(k + box + ";" for k in keys) + f");out {verbosity} geom;"
            body = overpass(query)
            doc = json.loads(body)
            if doc.get("remark"):
                raise SystemExit("Overpass 返回不完整: " + doc["remark"])
            with open(path, "wb") as f:
                f.write(body)
        with open(path, "rb") as f:
            doc = json.load(f)
        print(f"osm {name}: {len(doc['elements'])} 个要素, {os.path.getsize(path) / 1e6:.2f} MB", flush=True)
        time.sleep(5)


def load_osm(area):
    unique = {}
    for path in sorted(glob.glob(os.path.join(area.raw, "osm", "*.json"))):
        with open(path, "rb") as f:
            for el in json.load(f)["elements"]:
                key = (el["type"], el["id"])
                if key not in unique or "members" in el:
                    unique[key] = el
    return list(unique.values())


# ---------------------------------------------------------------- 矢量 → 栅格

def stitch(ways):
    segs = [list(w) for w in ways if len(w) > 1]
    rings = []
    key = lambda p: (round(p[0], 1), round(p[1], 1))
    while segs:
        ring = segs.pop()
        while key(ring[0]) != key(ring[-1]):
            for i, s in enumerate(segs):
                if key(s[0]) == key(ring[-1]):
                    ring += s[1:]
                elif key(s[-1]) == key(ring[-1]):
                    ring += s[::-1][1:]
                else:
                    continue
                segs.pop(i)
                break
            else:
                break
        if len(ring) > 2:
            rings.append(ring)
    return rings


class Rasterizer:
    def __init__(self, area):
        self.area = area

    def points(self, geom):
        return [self.area.to_px(p["lat"], p["lon"]) for p in geom if p]

    def polygon_of(self, el):
        if el["type"] == "way":
            pts = self.points(el.get("geometry", []))
            if len(pts) > 3 and math.dist(pts[0], pts[-1]) < 0.2:
                return [pts], []
            return None
        outer, inner = [], []
        for m in el.get("members", []):
            if m.get("type") == "way" and m.get("geometry"):
                (inner if m.get("role") == "inner" else outer).append(self.points(m["geometry"]))
        outer = stitch(outer)
        return (outer, stitch(inner)) if outer else None

    @staticmethod
    def mask_of(poly):
        outer, inner = poly
        xs = [p[0] for r in outer for p in r]
        ys = [p[1] for r in outer for p in r]
        x0, y0 = max(int(min(xs)), 0), max(int(min(ys)), 0)
        x1, y1 = min(int(max(xs)) + 2, N), min(int(max(ys)) + 2, N)
        if x1 <= x0 or y1 <= y0:
            return None
        img = Image.new("L", (x1 - x0, y1 - y0), 0)
        draw = ImageDraw.Draw(img)
        for rings, value in ((outer, 255), (inner, 0)):
            for r in rings:
                draw.polygon([(x - x0, y - y0) for x, y in r], fill=value)
        return (slice(y0, y1), slice(x0, x1)), np.asarray(img) > 0


def number(text):
    try:
        return float(str(text).split(";")[0].replace("m", "").strip())
    except ValueError:
        return None


def building_height(tags, default=9.0):
    h = number(tags.get("height", ""))
    if h and h > 0:
        return h, "height"
    lv = number(tags.get("building:levels", ""))
    if lv and lv > 0:
        return lv * 3.2 + 1.0, "levels"
    kind = tags.get("building", tags.get("building:part", "yes"))
    return {"house": 7.0, "detached": 7.0, "roof": 4.0, "shed": 3.0, "garage": 3.0, "hut": 3.0,
            "cabin": 5.0, "chapel": 10.0, "church": 18.0, "apartments": 15.0}.get(kind, default), "guess"


def rasterize(area, elements, terrain, building_default=9.0, ndsm=None, stats=None):
    """返回 (地类图, 楼高图, 楼来源统计, 有名字的楼)。
    给了 ndsm（地表减裸地的离地高度）就用它量每栋楼：轮廓内缩 1 米后取 90 分位，量不出来的才退回地图标注 / 估算。
    stats 传个字典进来，会填上「地图标注高 vs 实测」的对照。"""
    rs = Rasterizer(area)
    land = Image.new("L", (N, N), GROUND)
    draw = ImageDraw.Draw(land)

    def paint(el, value):
        poly = rs.polygon_of(el)
        m = poly and rs.mask_of(poly)
        if not m:
            return
        where, mask = m
        a = np.array(land.crop((where[1].start, where[0].start, where[1].stop, where[0].stop)))
        a[mask] = value
        land.paste(Image.fromarray(a), (where[1].start, where[0].start))

    for el in elements:
        t = el.get("tags", {})
        if t.get("natural") in ("beach", "sand"):
            paint(el, SAND)
    for el in elements:
        t = el.get("tags", {})
        if t.get("leisure") in ("park", "garden", "pitch", "playground", "golf_course", "recreation_ground") \
                or t.get("landuse") in ("grass", "meadow", "cemetery", "farmland", "recreation_ground", "village_green") \
                or t.get("natural") == "grassland":
            paint(el, GREEN)
    for el in elements:
        t = el.get("tags", {})
        if t.get("natural") in ("wood", "scrub") or t.get("landuse") == "forest":
            paint(el, FOREST)
    for el in elements:
        t = el.get("tags", {})
        if (t.get("natural") == "water" or t.get("waterway") == "riverbank") and t.get("tunnel") != "yes":
            paint(el, WATER)
    for el in elements:  # 河流中心线（面状河道没标的时候兜底）
        t = el.get("tags", {})
        w = {"river": 18, "canal": 10, "stream": 3, "ditch": 2, "drain": 2}.get(t.get("waterway"))
        if el["type"] == "way" and w and t.get("tunnel") != "yes" and t.get("culvert") != "yes":
            pts = rs.points(el.get("geometry", []))
            if len(pts) > 1:
                draw.line(pts, fill=WATER, width=w, joint="curve")

    for bridge_pass in (False, True):
        for el in elements:
            t = el.get("tags", {})
            if el["type"] != "way" or t.get("tunnel") in ("yes", "building_passage"):
                continue
            if (t.get("bridge") not in (None, "no")) != bridge_pass:
                continue
            if "highway" in t:
                width = ROAD_WIDTH.get(t["highway"].replace("_link", ""), 4)
                value = BRIDGE if bridge_pass else ROAD
            elif t.get("railway") in ("rail", "light_rail", "narrow_gauge", "tram"):
                width, value = 5, BRIDGE if bridge_pass else RAIL
            else:
                continue
            pts = rs.points(el.get("geometry", []))
            if len(pts) > 1:
                draw.line(pts, fill=value, width=width, joint="curve")

    # 建筑：外轮廓里另有分部件时，轮廓标的总高只属于最高那个部件
    items = []
    for el in elements:
        t = el.get("tags", {})
        is_part = t.get("building:part") not in (None, "no")
        is_building = t.get("building") not in (None, "no")
        tower = t.get("man_made") in ("tower", "mast", "chimney") and number(t.get("height", ""))
        if not (is_part or is_building or tower) or t.get("location") == "underground":
            continue
        poly = rs.polygon_of(el)
        if poly:
            items.append({"tags": t, "poly": poly, "part": is_part and not is_building})
    part_centres = np.array([np.mean(i["poly"][0][0][:-1], axis=0) for i in items if i["part"]]).reshape(-1, 2)

    height = np.zeros((N, N), dtype=np.float32)
    sources = {"dsm": 0, "height": 0, "levels": 0, "guess": 0}
    named = []
    pairs = []
    for item in items:
        t = item["tags"]
        m = rs.mask_of(item["poly"])
        if not m:
            continue
        h, src = building_height(t, building_default)
        where, mask = m
        if ndsm is not None:
            inner = mask
            if mask.sum() > 30:
                inner = cv2.erode(mask.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
                if not inner.any():
                    inner = mask
            vals = ndsm[where][inner]
            if vals.size >= 4 and float(np.percentile(vals, 90)) >= 2.0:
                measured = min(float(np.percentile(vals, 90)), 250.0)
                if src != "guess":
                    pairs.append((src, h, measured))
                h, src = measured, "dsm"
        if src != "dsm" and not item["part"] and len(part_centres) and h > 60:
            local = part_centres - (where[1].start, where[0].start)
            inside = ((local[:, 0] >= 0) & (local[:, 1] >= 0)
                      & (local[:, 0] < mask.shape[1] - 1) & (local[:, 1] < mask.shape[0] - 1))
            if any(mask[int(y), int(x)] for x, y in local[inside]):
                h = 30.0
        sources[src] += 1
        height[where][mask] = np.maximum(height[where][mask], h)
        if t.get("name"):
            ys, xs = np.nonzero(mask)
            if len(xs):
                named.append({"name": t["name"], "x": int(where[1].start + xs.mean()), "y": int(where[0].start + ys.mean()),
                              "source": src, "_at": (where, mask)})
    for n in named:
        where, mask = n.pop("_at")
        n["height_m"] = round(float(height[where][mask].max()), 1)
    named.sort(key=lambda n: -n["height_m"])
    if stats is not None and pairs:
        for kind in ("height", "levels"):
            d = np.array([abs(h - m) for k, h, m in pairs if k == kind])
            if d.size:
                stats[f"地图标注({kind})对实测"] = {"栋数": int(d.size), "平均差米": round(float(d.mean()), 1),
                                                    "中位差米": round(float(np.median(d)), 1),
                                                    "差超3米占比": round(float((d > 3).mean()), 2)}

    land_a = np.array(land)
    land_a[(height > 0) & (land_a != BRIDGE)] = BUILDING
    return land_a, height, sources, named


def find_named(area, elements, names):
    """按名字在 OSM 里找地标（面取中心，线取中点）。"""
    rs = Rasterizer(area)
    found = {}
    for el in elements:
        name = el.get("tags", {}).get("name", "")
        for key in names:
            if key.lower() in name.lower() and key not in found:
                geom = el.get("geometry") or [p for m in el.get("members", []) for p in (m.get("geometry") or [])]
                pts = rs.points(geom)
                if pts:
                    c = np.mean(pts, axis=0)
                    if 0 <= c[0] < N and 0 <= c[1] < N:
                        found[key] = {"osm_name": name, "x": int(c[0]), "y": int(c[1])}
    return found


# ---------------------------------------------------------------- 地形

def fill_holes(h):
    h = h.copy()
    while np.isnan(h).any():
        pad = np.pad(h, 1, constant_values=np.nan)
        stack = np.stack([pad[:-2, 1:-1], pad[2:, 1:-1], pad[1:-1, :-2], pad[1:-1, 2:]])
        count = (~np.isnan(stack)).sum(axis=0)
        mean = np.nansum(stack, axis=0) / np.maximum(count, 1)
        grow = np.isnan(h) & (count > 0)
        if not grow.any():
            break
        h[grow] = mean[grow]
    return np.nan_to_num(h)


def read_float_tiff(path):
    img = Image.open(path)
    a = np.asarray(img, dtype=np.float32)
    tie = img.tag_v2.get(33922)
    scale = img.tag_v2.get(33550)
    return a, (tie[3], tie[4]) if tie else None, scale[0] if scale else None


def slope_deg(terrain):
    t = cv2.GaussianBlur(terrain.astype(np.float32), (0, 0), 2.0)
    gy, gx = np.gradient(t)
    return np.degrees(np.arctan(np.hypot(gx, gy)))


def canopy(ndsm, land, height):
    """树冠离地高度：离地 2.5 米以上，去掉楼（外扩 1 米）、桥（外扩 3 米）、水，再去掉细杆（电杆、吊机臂等）。"""
    ok = np.ones((N, N), np.uint8)
    ok[cv2.dilate((height > 0).astype(np.uint8), np.ones((3, 3), np.uint8)) > 0] = 0
    ok[cv2.dilate((land == BRIDGE).astype(np.uint8), np.ones((7, 7), np.uint8)) > 0] = 0
    ok[land == WATER] = 0
    tall = ((ndsm >= 2.5) & (ok > 0)).astype(np.uint8)
    tall = cv2.morphologyEx(tall, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    return np.where(tall > 0, np.minimum(ndsm, 60.0), 0.0).astype(np.float32)


# ---------------------------------------------------------------- 分析与输出

def open_spaces(land, slope, max_slope, count=4, labels=("可打架的空地",)):
    """坡度小、没楼没水没树的空地里，找最大的几个能放下的圆。"""
    ok = (slope < max_slope) & ~np.isin(land, [WATER, BUILDING, FOREST, BRIDGE, RAIL])
    ok = ok.astype(np.uint8)
    out = []
    for _ in range(count):
        dist = cv2.distanceTransform(ok, cv2.DIST_L2, 5)
        r = float(dist.max())
        if r < 20:
            break
        y, x = np.unravel_index(dist.argmax(), dist.shape)
        out.append({"x": int(x), "y": int(y), "diameter_m": int(2 * r)})
        cv2.circle(ok, (int(x), int(y)), int(r * 1.6), 0, -1)
    return out


def hillshade(terrain, exaggeration=1.0, az=315.0, alt=42.0):
    t = cv2.GaussianBlur(terrain.astype(np.float32), (0, 0), 1.0)
    gy, gx = np.gradient(t * exaggeration)
    slope = np.arctan(np.hypot(gx, gy))
    aspect = np.arctan2(gy, -gx)
    zen = math.radians(90 - alt)
    azr = math.radians(360 - az + 90)
    return np.clip(math.cos(zen) * np.cos(slope) + math.sin(zen) * np.sin(slope) * np.cos(azr - aspect), 0, 1)


def preview(area, terrain, height, land, trees=None):
    colors = np.array([[205, 196, 170], [92, 150, 205], [150, 190, 105], [250, 250, 248], [120, 110, 120],
                       [236, 168, 70], [178, 162, 150], [70, 120, 70], [232, 214, 160]], dtype=np.float32)
    lo, hi = float(np.percentile(terrain, 1)), float(np.percentile(terrain, 99))
    rgb = colors[land]
    # 空地和绿地按海拔往岩灰色渐变，高山一眼看得出来
    t = np.clip((terrain - lo) / max(hi - lo, 1.0), 0, 1)[..., None]
    base = np.isin(land, [GROUND, GREEN])[..., None]
    rgb = np.where(base, rgb * (1 - 0.55 * t) + np.array([168, 160, 150]) * 0.55 * t, rgb)
    b = height > 0
    k = np.clip(np.log(np.maximum(height[b], 6) / 6) / math.log(300 / 6), 0, 1)[:, None]
    rgb[b] = np.array([186, 170, 156]) * (1 - k) + np.array([140, 20, 50]) * k
    if trees is not None:
        tr = trees > 0
        k = np.clip(trees[tr] / 30.0, 0, 1)[:, None]
        rgb[tr] = np.array([88, 150, 82]) * (1 - k) + np.array([28, 82, 44]) * k
    shade = (0.55 + 0.75 * hillshade(terrain + height + (trees if trees is not None else 0), 1.5 if hi - lo > 100 else 4.0))[..., None]
    Image.fromarray(np.clip(rgb * shade, 0, 255).astype(np.uint8)).resize((min(N, 1728),) * 2, Image.LANCZOS).save(
        os.path.join(area.out, "preview_map.jpg"), quality=90)

    # 纯地形：海拔色带 + 山体阴影
    ramp_v = np.array([0, 0.2, 0.45, 0.7, 1.0])
    ramp_c = np.array([[96, 140, 90], [170, 190, 120], [214, 200, 150], [170, 140, 110], [245, 245, 245]], float)
    tt = np.clip((terrain - lo) / max(hi - lo, 1.0), 0, 1)
    col = np.stack([np.interp(tt, ramp_v, ramp_c[:, i]) for i in range(3)], -1)
    col = col * (0.5 + 0.8 * hillshade(terrain, 2.0 if hi - lo > 100 else 6.0))[..., None]
    Image.fromarray(np.clip(col, 0, 255).astype(np.uint8)).resize((min(N, 1152),) * 2, Image.LANCZOS).save(
        os.path.join(area.out, "preview_terrain.jpg"), quality=90)


def write_outputs(area, terrain, height, land, extra_meta, landmarks, named, sources, attribution, osm_elements,
                  trees=None):
    os.makedirs(area.out, exist_ok=True)
    h_min, h_max = math.floor(float(terrain.min())), math.ceil(float(terrain.max()))
    enc = lambda a: np.clip(np.round((a - h_min) / (h_max - h_min) * 65535.0), 0, 65535).astype(np.uint16)
    Image.fromarray(enc(terrain)).save(os.path.join(area.out, "terrain_height_16bit.png"))
    Image.fromarray(np.clip(np.round(height * 10.0), 0, 65535).astype(np.uint16)).save(
        os.path.join(area.out, "building_height_16bit.png"))
    Image.fromarray(land).save(os.path.join(area.out, "landuse.png"))
    # Godot 读 16 位 PNG 会降成 8 位，另存小端 uint16 裸数据，编码同 PNG
    enc(terrain).astype("<u2").tofile(os.path.join(area.out, "terrain_height.r16"))
    np.clip(np.round(height * 10.0), 0, 65535).astype("<u2").tofile(os.path.join(area.out, "building_height.r16"))
    if trees is not None:
        enc_t = np.clip(np.round(trees * 10.0), 0, 65535).astype(np.uint16)
        Image.fromarray(enc_t).save(os.path.join(area.out, "tree_height_16bit.png"))
        enc_t.astype("<u2").tofile(os.path.join(area.out, "tree_height.r16"))
    preview(area, terrain, height, land, trees)

    slope = slope_deg(terrain)
    flat = lambda lo, hi: round(float(((slope >= lo) & (slope < hi)).mean()), 3)
    open_flat = open_spaces(land, slope, 6.0, 4)
    open_any = open_spaces(land, np.zeros_like(slope), 6.0, 3)
    s, w, n, e = area.bbox()
    total = max(sum(sources.values()), 1)
    built = max(int((height > 0).sum()), 1)
    meta = {
        "area": area.title, "size_px": N, "meters_per_pixel": 1,
        "orientation": f"北在上（{area.crs} 网格北），x 向东，y 向南",
        "center_latlon": list(area.center), "bbox_south_west_north_east": [s, w, n, e],
        "terrain_height_16bit.png": f"海拔米 = {h_min} + 像素值 / 65535 × {h_max - h_min}（该区海拔范围 {h_min}～{h_max} 米）",
        "terrain_height.r16": "同上，小端 uint16 裸数据 3456×3456，给游戏读",
        "building_height_16bit.png": "离地楼高米 = 像素值 / 10，0 = 没有楼；building_height.r16 是同样编码的裸数据",
        "landuse.png": " ".join(f"{i} {n}" for i, n in enumerate(LAND_NAMES)),
        "terrain_range_m": [round(float(terrain.min()), 1), round(float(terrain.max()), 1)],
        "terrain_percentile_1_50_99_m": [round(float(v), 1) for v in np.percentile(terrain, [1, 50, 99])],
        "slope_share": {"<3°": flat(0, 3), "3~8°": flat(3, 8), "8~20°": flat(8, 20), ">20°": flat(20, 90)},
        "landuse_share": {LAND_NAMES[i]: round(float((land == i).mean()), 3) for i in range(9)},
        "open_flat_circles": {"说明": "坡度<6°且没有楼 / 水 / 树 / 铁路的空地里，能放下的最大圆（互不重叠）", "圆": open_flat},
        "open_ignoring_slope_circles": {"说明": "不看坡度，只避开楼 / 水 / 树 / 铁路", "圆": open_any},
        "buildings": total,
        "building_count_by_source": sources,
        "tree_cover_share": None if trees is None else round(float((trees > 0).mean()), 3),
        "tree_height_median_p90_m": None if trees is None or not (trees > 0).any() else
        [round(float(np.median(trees[trees > 0])), 1), round(float(np.percentile(trees[trees > 0], 90)), 1)],
        "landmarks": landmarks,
        "named_buildings_top": named[:15],
        "attribution": attribution,
    }
    meta.update(extra_meta)
    with open(os.path.join(area.out, "meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    return meta


# ---------------------------------------------------------------- 美国 3DEP（各城市共用）

EXPORT_3DEP = "https://elevation.nationalmap.gov/arcgis/rest/services/3DEPElevation/ImageServer/exportImage"


def fetch_3dep(area, epsg):
    """USGS 3DEP 1 米裸地 DEM，服务器按 UTM 直接出 1 米网格。整块一次请求会 502，分四块各 1728×1728。"""
    e0, _ = area.e_range()
    _, n1 = area.n_range()
    half = N // 2
    for row in range(2):
        for col in range(2):
            be, bn = e0 + col * half, n1 - (row + 1) * half
            url = (f"{EXPORT_3DEP}?bbox={be},{bn},{be + half},{bn + half}&bboxSR={epsg}&imageSR={epsg}&size={half},{half}"
                   "&format=tiff&pixelType=F32&interpolation=RSP_BilinearInterpolation&compression=LZ77&f=image")
            curl_file(url, os.path.join(area.raw, "3dep", f"dem_1m_r{row}c{col}.tif"))
    folder = os.path.join(area.raw, "3dep")
    size = sum(os.path.getsize(os.path.join(folder, f)) for f in os.listdir(folder))
    print(f"3DEP 1 米 DEM: {size / 1e6:.1f} MB", flush=True)


def load_3dep(area):
    half = N // 2
    a = np.zeros((N, N), dtype=np.float32)
    for row in range(2):
        for col in range(2):
            q, _, _ = read_float_tiff(os.path.join(area.raw, "3dep", f"dem_1m_r{row}c{col}.tif"))
            assert q.shape == (half, half), f"尺寸不对: {q.shape}"
            a[row * half:(row + 1) * half, col * half:(col + 1) * half] = q
    bad = (a < -500) | ~np.isfinite(a)
    holes = float(bad.mean())
    return fill_holes(np.where(bad, np.nan, a)).astype(np.float64), holes


def stamp_polygons(area, polys, height):
    """polys: [(GeoJSON 坐标的 Polygon 环列表 [[lon,lat],...], 高度米)]，按最大值画进 height。返回画上的个数。"""
    count = 0
    for rings, h in polys:
        pts = [[area.to_px(lat, lon) for lon, lat in r[:]] for r in rings if len(r) > 2]
        if not pts:
            continue
        m = Rasterizer.mask_of(([pts[0]], pts[1:]))
        if not m:
            continue
        where, mask = m
        height[where][mask] = np.maximum(height[where][mask], h)
        count += 1
    return count
