"""把 ../raw/ 的数据做成 1 像素 = 1 米、3456×3456、北在上的几张图，写到 ../out/。
用法: python -I -X utf8 build.py
"""
import glob
import gzip
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I 模式下不带脚本目录
from fetch import AREA, BASE, LAT0, LON0, M_LAT, M_LON, RAW, ROOT, SIZE, _A, bbox

OUT = os.path.join(BASE, "out")
N = int(SIZE)
SOUTH, WEST, NORTH, EAST = bbox()

# 地类编号（landuse.png 的像素值）
GROUND, WATER, GREEN, ROAD, RAIL, BRIDGE, BUILDING = range(7)


def to_px(lat, lon):
    return ((lon - WEST) * M_LON, (NORTH - lat) * M_LAT)


LANDMARKS = {"晴空塔": 288269147, "雷门": 173154849, "宝藏门": 573271561, "浅草寺本堂": 91008673,
             "五重塔": 173154770, "吾妻桥": 554057521, "言问桥": 1013424064}

# ---------------------------------------------------------------- 地形

def load_dem(layer, z):
    files = glob.glob(os.path.join(RAW, layer, f"{z}_*.png"))
    keys = [tuple(map(int, os.path.basename(f)[:-4].split("_")[1:])) for f in files]
    x0, y0 = min(k[0] for k in keys), min(k[1] for k in keys)
    x1, y1 = max(k[0] for k in keys), max(k[1] for k in keys)
    mosaic = np.full(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256), np.nan)
    for f, (x, y) in zip(files, keys):
        a = np.asarray(Image.open(f).convert("RGB"), dtype=np.int64)
        v = a[..., 0] * 65536 + a[..., 1] * 256 + a[..., 2]
        h = np.where(v < 2 ** 23, v, v - 2 ** 24) * 0.01
        h[v == 2 ** 23] = np.nan
        mosaic[(y - y0) * 256:(y - y0 + 1) * 256, (x - x0) * 256:(x - x0 + 1) * 256] = h

    n = 2 ** z * 256
    lon = WEST + (np.arange(N) + 0.5) / M_LON
    lat = NORTH - (np.arange(N) + 0.5) / M_LAT
    px = (lon + 180.0) / 360.0 * n - x0 * 256 - 0.5
    py = (1.0 - np.arcsinh(np.tan(np.radians(lat))) / math.pi) / 2.0 * n - y0 * 256 - 0.5
    ix = np.clip(np.floor(px).astype(int), 0, mosaic.shape[1] - 2)
    iy = np.clip(np.floor(py).astype(int), 0, mosaic.shape[0] - 2)
    fx = np.clip(px - ix, 0, 1)[None, :]
    fy = np.clip(py - iy, 0, 1)[:, None]
    # 双线性插值，空值不参与
    total = np.zeros((N, N))
    weight = np.zeros((N, N))
    for dy, wy in ((0, 1 - fy), (1, fy)):
        for dx, wx in ((0, 1 - fx), (1, fx)):
            s = mosaic[np.ix_(iy + dy, ix + dx)]
            w = wy * wx * ~np.isnan(s)
            total += np.nan_to_num(s) * w
            weight += w
    with np.errstate(invalid="ignore", divide="ignore"):
        return np.where(weight > 1e-6, total / weight, np.nan)


def fill_holes(h):
    """剩下的空洞（多是河面）从四周一圈圈往里补。"""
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


# ---------------------------------------------------------------- 矢量

def points(geom):
    return [to_px(p["lat"], p["lon"]) for p in geom if p]


def stitch(ways):
    """把关系里的若干段线首尾接成闭合环。"""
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


def polygon_of(el):
    """返回 (外环列表, 内环列表)；不是面就返回 None。"""
    if el["type"] == "way":
        pts = points(el.get("geometry", []))
        if len(pts) > 3 and math.dist(pts[0], pts[-1]) < 0.2:
            return [pts], []
        return None
    outer, inner = [], []
    for m in el.get("members", []):
        if m.get("type") == "way" and m.get("geometry"):
            (inner if m.get("role") == "inner" else outer).append(points(m["geometry"]))
    outer = stitch(outer)
    return (outer, stitch(inner)) if outer else None


def mask_of(poly):
    """画到局部包围盒里，返回 (切片, 布尔掩码)。"""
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


def building_height(tags):
    """(高度米, 来源)"""
    h = number(tags.get("height", ""))
    if h and h > 0:
        return h, "height"
    lv = number(tags.get("building:levels", ""))
    if lv and lv > 0:
        return lv * 3.2 + 1.0, "levels"
    kind = tags.get("building", tags.get("building:part", "yes"))
    return {"house": 7.0, "detached": 7.0, "roof": 4.0, "shed": 3.0, "garage": 3.0,
            "temple": 12.0, "shrine": 8.0, "apartments": 18.0}.get(kind, 9.0), "guess"


def load_plateau():
    """画 PLATEAU 实测楼。返回 (高度米, 来源 0无/1实测/3估, 栋数, 复合楼最高点, 复合楼清单)。

    PLATEAU 给两个高度：最高点（measuredHeight）和方块模型高（lod1，代表楼体屋面）。平时两者只差一米左右，用最高点。
    差得很远的是裙楼上插塔（整个晴空街道最高点 355 米、楼体 28 米），或小房子蹭到邻楼的点，这时用楼体高。
    """
    peak = np.zeros((N, N), dtype=np.float32)
    composites = []
    height = np.zeros((N, N), dtype=np.float32)
    source = np.zeros((N, N), dtype=np.uint8)
    seen = set()
    count = 0
    for path in sorted(glob.glob(os.path.join(RAW, "plateau", "*.json.gz"))):
        with gzip.open(path, "rt", encoding="utf-8") as f:
            for b in json.load(f):
                if b["id"] in seen:
                    continue
                seen.add(b["id"])
                ring = lambda r: [to_px(lat, lon) for lat, lon in r]
                m = mask_of(([ring(r) for r in b["outer"] if len(r) > 2],
                             [ring(r) for r in b["inner"] if len(r) > 2])) if b["outer"] else None
                if not m:
                    continue
                where, mask = m
                h = b["h"] or b["lod1"]
                if b["h"] and b["lod1"] and b["h"] - b["lod1"] > 15 and b["h"] > 1.5 * b["lod1"]:
                    h = b["lod1"]
                    peak[where][mask] = b["h"]
                    composites.append((where, mask, b["h"], b["lod1"]))
                taller = mask & (height[where] < (h or 9.0))
                height[where][taller] = h or 9.0
                source[where][taller] = 1 if h else 3
                count += 1
    return height, source, count, peak, composites


# ---------------------------------------------------------------- 主流程

def build():
    os.makedirs(OUT, exist_ok=True)
    unique = {}
    for path in sorted(glob.glob(os.path.join(RAW, "osm", "*.json"))):
        with open(path, "rb") as f:
            for el in json.load(f)["elements"]:
                key = (el["type"], el["id"])
                if key not in unique or "members" in el:
                    unique[key] = el
    elements = list(unique.values())

    # 地形
    fine = load_dem("dem5a_png", 15)
    coarse = load_dem("dem_png", 14)
    hole_fine = float(np.isnan(fine).mean())
    terrain = np.where(np.isnan(fine), coarse, fine)
    hole_all = float(np.isnan(terrain).mean())
    terrain = fill_holes(terrain)

    # 地类
    land = Image.new("L", (N, N), GROUND)
    draw = ImageDraw.Draw(land)

    def paint(el, value):
        poly = polygon_of(el)
        m = poly and mask_of(poly)
        if not m:
            return
        where, mask = m
        a = np.array(land.crop((where[1].start, where[0].start, where[1].stop, where[0].stop)))
        a[mask] = value
        land.paste(Image.fromarray(a), (where[1].start, where[0].start))

    for el in elements:
        t = el.get("tags", {})
        if t.get("leisure") in ("park", "garden", "pitch", "playground") or t.get("landuse") in ("grass", "forest", "cemetery"):
            paint(el, GREEN)
    for el in elements:
        t = el.get("tags", {})
        if (t.get("natural") == "water" or t.get("waterway") == "riverbank") and t.get("tunnel") != "yes":
            paint(el, WATER)

    widths = {"motorway": 16, "trunk": 22, "primary": 20, "secondary": 16, "tertiary": 12,
              "unclassified": 8, "residential": 6, "living_street": 5, "service": 4,
              "pedestrian": 8, "footway": 3, "path": 2, "steps": 3, "cycleway": 3}
    for bridge_pass in (False, True):
        for el in elements:
            t = el.get("tags", {})
            if el["type"] != "way" or t.get("tunnel") in ("yes", "building_passage"):
                continue
            if (t.get("bridge") not in (None, "no")) != bridge_pass:
                continue
            if "highway" in t:
                width = widths.get(t["highway"].replace("_link", ""), 4)
                value = BRIDGE if bridge_pass else ROAD
            elif t.get("railway") in ("rail", "light_rail"):
                width, value = 5, BRIDGE if bridge_pass else RAIL
            else:
                continue
            pts = points(el.get("geometry", []))
            if len(pts) > 1:
                draw.line(pts, fill=value, width=width, joint="curve")

    # 建筑
    items = []
    for el in elements:
        t = el.get("tags", {})
        is_part = t.get("building:part") not in (None, "no")
        is_building = t.get("building") not in (None, "no")
        tower = t.get("man_made") in ("tower", "mast") and number(t.get("height", ""))
        if not (is_part or is_building or tower) or t.get("location") == "underground":
            continue
        poly = polygon_of(el)
        if poly:
            items.append({"el": el, "tags": t, "poly": poly, "part": is_part and not is_building})

    part_centres = np.array([np.mean(i["poly"][0][0][:-1], axis=0) for i in items if i["part"]]).reshape(-1, 2)
    # 实测数据打底；地图数据只补它没有的楼，外加超高塔身（晴空塔）
    measured, source_map, n_plateau, peak, composites = load_plateau()
    height = measured.copy()
    sources = {"plateau": n_plateau, "height": 0, "levels": 0, "guess": 0, "tower": 0, "on_podium": 0}
    named = []
    for item in items:
        t = item["tags"]
        m = mask_of(item["poly"])
        if not m:
            continue
        h, src = building_height(t)
        where, mask = m
        # 外轮廓里另有分部件时，轮廓标的总高只属于最高那个部件（晴空塔的底座就是这样）
        if not item["part"] and len(part_centres) and h > 60:
            local = part_centres - (where[1].start, where[0].start)
            inside = ((local[:, 0] >= 0) & (local[:, 1] >= 0)
                      & (local[:, 0] < mask.shape[1] - 1) & (local[:, 1] < mask.shape[0] - 1))
            if any(mask[int(y), int(x)] for x, y in local[inside]):
                h = 30.0
        covered = float((measured[where][mask] > 0).mean()) if mask.any() else 0.0
        tall_part = n_plateau and src == "height" and h >= 100 and (item["part"] or "man_made" in t)
        if tall_part:
            draw_at = mask & (height[where] < h)
            sources["tower"] += 1
        elif (covered >= 0.3 and src != "guess" and float((peak[where][mask] > 0).mean()) > 0.5
              and h >= float(np.median(measured[where][mask])) + 10):
            top = float(peak[where][mask].max())
            if src == "levels" and h >= 0.75 * top:
                h = top  # 层数只是推算，实测最高点更准
            draw_at = mask & (height[where] < h)
            sources["on_podium"] += 1
        elif covered >= 0.3:
            draw_at = None
            src = "plateau"
        else:
            draw_at = mask & (measured[where] == 0) & (height[where] < h)
            sources[src] += 1
        if draw_at is not None:
            height[where][draw_at] = h
            source_map[where][draw_at] = 3 if src == "guess" else 2
        if t.get("name"):
            ys, xs = np.nonzero(mask)
            if len(xs):
                named.append({"name": t["name"], "x": int(where[1].start + xs.mean()),
                              "y": int(where[0].start + ys.mean()), "height_m": round(h, 1), "source": src, "_at": (where, mask)})

    for n in named:
        where, mask = n.pop("_at")
        n["height_m"] = round(float(height[where][mask].max()), 1)

    land_a = np.array(land)
    land_a[(height > 0) & (land_a != BRIDGE)] = BUILDING

    # 输出
    Image.fromarray(np.clip(np.round((terrain + 100.0) * 100.0), 0, 65535).astype(np.uint16)).save(
        os.path.join(OUT, "terrain_height_16bit.png"))
    Image.fromarray(np.clip(np.round(height * 10.0), 0, 65535).astype(np.uint16)).save(
        os.path.join(OUT, "building_height_16bit.png"))
    Image.fromarray(land_a).save(os.path.join(OUT, "landuse.png"))

    preview(terrain, height, land_a)

    # Godot 读 16 位 PNG 会降成 8 位，另存一份小端 uint16 裸数据给游戏用，编码同 PNG
    for name in ("terrain_height", "building_height"):
        a = np.asarray(Image.open(os.path.join(OUT, name + "_16bit.png")))
        a.astype("<u2").tofile(os.path.join(OUT, name + ".r16"))

    landmarks = {}
    for label, oid in LANDMARKS.items():
        el = next((e for e in elements if e["type"] == "way" and e["id"] == oid), None)
        if el:
            x, y = np.mean(points(el["geometry"]), axis=0)
            poly = None if "桥" in label else polygon_of(el)
            m = poly and mask_of(poly)
            top = float(height[m[0]][m[1]].max()) if m else 0.0
            landmarks[label] = {"x": int(x), "y": int(y), "height_m": round(top, 1) or None,
                                "tagged_m": number(el["tags"].get("height", ""))}

    unresolved = []
    for where, mask, top, body in composites:
        if mask.sum() > 1000 and height[where][mask].max() < 0.7 * top:
            ys, xs = np.nonzero(mask)
            unresolved.append({"x": int(where[1].start + xs.mean()), "y": int(where[0].start + ys.mean()),
                               "peak_m": top, "body_m": body, "footprint_m2": int(mask.sum())})
    unresolved.sort(key=lambda n: -n["peak_m"])

    named.sort(key=lambda n: -n["height_m"])
    total = sum(v for k, v in sources.items() if k not in ("tower", "on_podium"))
    built = max(int((height > 0).sum()), 1)
    area = {name: round(float(((source_map == code) & (height > 0)).sum()) / built, 3)
            for code, name in ((1, "PLATEAU实测"), (2, "地图标注"), (3, "估算"))}
    meta = {
        "area": _A["name"],
        "size_px": N, "meters_per_pixel": 1, "orientation": "北在上，x 向东，y 向南",
        "center_latlon": [LAT0, LON0], "bbox_south_west_north_east": [SOUTH, WEST, NORTH, EAST],
        "terrain_height_16bit.png": "海拔米 = 像素值 / 100 - 100",
        "building_height_16bit.png": "离地楼高米 = 像素值 / 10，0 = 没有楼",
        "landuse.png": "0 空地 1 水 2 绿地 3 道路 4 铁路 5 桥 6 建筑",
        "terrain_range_m": [round(float(terrain.min()), 2), round(float(terrain.max()), 2)],
        "terrain_percentile_1_50_99_m": [round(float(v), 2) for v in np.percentile(terrain, [1, 50, 99])],
        "terrain_hole_ratio_5m_then_10m": [round(hole_fine, 3), round(hole_all, 3)],
        "buildings": total,
        "building_count_by_source": sources,
        "building_area_share_by_source": area,
        "landmarks": landmarks,
        "towers_missing_shape": unresolved,
        "named_buildings": named,
        "attribution": ["地形: 国土地理院 標高タイル (加工して作成)",
                        "楼高: 国土交通省 Project PLATEAU 3D都市モデル (加工して作成)",
                        "楼房/道路/水系: © OpenStreetMap contributors (ODbL)"],
    }
    with open(os.path.join(OUT, "meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    print(json.dumps({k: v for k, v in meta.items() if k != "named_buildings"}, ensure_ascii=False, indent=1))
    print("有名字的最高 12 个:")
    for n in named[:12]:
        print(" ", n)


def preview(terrain, height, land):
    colors = np.array([[214, 208, 196], [92, 150, 205], [134, 176, 108], [250, 250, 248],
                       [120, 110, 120], [236, 168, 70], [178, 162, 150]], dtype=np.float32)
    rgb = colors[land]
    # 楼按高度上色：矮灰褐 → 高深红
    b = height > 0
    t = np.clip(np.log(np.maximum(height[b], 6) / 6) / math.log(300 / 6), 0, 1)[:, None]
    rgb[b] = np.array([186, 170, 156]) * (1 - t) + np.array([140, 20, 50]) * t
    # 地形 + 楼的光影
    surface = terrain + height
    gy, gx = np.gradient(surface)
    shade = np.clip(1.0 + (gx + gy) * 0.04, 0.72, 1.18)[..., None]
    img = Image.fromarray(np.clip(rgb * shade, 0, 255).astype(np.uint8))
    img.resize((1728, 1728), Image.LANCZOS).save(os.path.join(OUT, "preview_map.jpg"), quality=90)

    lo, hi = np.percentile(terrain, [0.5, 99.5])
    g = np.clip((terrain - lo) / max(hi - lo, 0.1), 0, 1)
    Image.fromarray((g * 255).astype(np.uint8)).resize((864, 864)).save(
        os.path.join(OUT, "preview_terrain.jpg"), quality=90)


if __name__ == "__main__":
    build()
