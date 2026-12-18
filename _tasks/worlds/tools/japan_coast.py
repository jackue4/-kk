"""日本沿海两个窗口（3456 × 3456，1 像素 = 1 米）的地形 + 楼高 + 道路。
用法: python -I -X utf8 japan_coast.py fetch|build kamakura|atami
  kamakura：江之岛、腰越、镰仓高校前、七里浜（江之电贴着海走、国道 134、江之岛弁天桥）。
  atami   ：热海市区、热海港、海滨、热海箱根峠线（山上连续发卡弯的盘山公路，窗口里约 4.6 公里、10 个发卡弯）。
地形 国土地理院 5 米 DEM（dem5a → 没有的图块退到 dem5b → dem5c；海面没有数据，按 -3 米压平，和旧金山一致），
楼高 国交省 PLATEAU 实测（镰仓市 14204 + 藤泽市 14205 / 热海市 22205，没有的话退回 OSM 标注或估算）。
出图到 ../kamakura_enoshima/out/、../atami_coast/out/；meta.json 里多一个 winding_roads（盘山公路：名字、长度、发卡弯位置）。
"""
import glob
import gzip
import io
import json
import math
import os
import re
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile
import zlib

import cv2
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I 模式下不带脚本目录
import common as c

N = c.N  # 3456

WINDOWS = {
    "kamakura": {"key": "kamakura_enoshima", "title": "日本 神奈川 镰仓·江之岛 沿海", "center": (35.3075, 139.4945), "zone": 54,
                 "wards": ["14204", "14205"],
                 "names": ["江の島", "江島神社", "江の島シーキャンドル", "江の島弁天橋", "江ノ島駅", "湘南江の島駅", "新江ノ島水族館",
                           "腰越駅", "鎌倉高校前駅", "鎌倉高校前", "七里ヶ浜駅", "七里ヶ浜", "龍口寺", "満福寺", "鎌倉高等学校",
                           "江ノ島電鉄", "国道134号", "片瀬江ノ島駅", "江の島大橋"]},
    "atami": {"key": "atami_coast", "title": "日本 静冈 热海 海岸与盘山公路", "center": (35.0950, 139.0750), "zone": 54,
              "wards": ["22205"],
              "names": ["熱海駅", "熱海城", "熱海サンビーチ", "熱海港", "親水公園", "起雲閣", "来宮神社", "熱海海上花火大会",
                        "熱海ビーチライン", "熱海箱根峠線", "熱海トレインビュースポット", "ホテルニューアカオ", "後楽園ホテル",
                        "熱海市役所", "熱海銀座", "お宮の松", "貫一お宮の像"]},
}
WHICH = sys.argv[2] if len(sys.argv) > 2 else "kamakura"
CFG = WINDOWS[WHICH]
_fwd = c.utm(CFG["zone"])
_e, _n = _fwd(*CFG["center"])
AREA = c.Area(CFG["key"], CFG["title"], _fwd, int(_e) - N // 2, int(_n) + N // 2, CFG["center"], f"UTM {CFG['zone']}N")
SEA_LEVEL = -3.0


def pixel_lonlat(step=96):
    pts = []
    for y in range(0, N + 1, step):
        for x in range(0, N + 1, step):
            lat, lon = AREA.inv(AREA.e0 + x + 0.5, AREA.n_top - y - 0.5)
            pts.append((x, y, lat, lon))
    return pts


def affine(src, dst):
    a = np.c_[np.asarray(src, float), np.ones(len(src))]
    m, *_ = np.linalg.lstsq(a, np.asarray(dst, float), rcond=None)
    return m


def apply(m, xy):
    xy = np.asarray(xy, float)
    return xy @ m[:2] + m[2]


# ================================================================ 国土地理院 DEM（5a → 5b → 5c）

GSI = "https://cyberjapandata.gsi.go.jp/xyz/{kind}_png/15/{x}/{y}.png"
KINDS = ["dem5a", "dem5b", "dem5c"]
PLATEAU_API = "https://api.plateauview.mlit.go.jp/datacatalog/graphql"


def tile_xy(lat, lon, z):
    n = 2 ** z
    return ((lon + 180.0) / 360.0 * n, (1.0 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2.0 * n)


def get_tile(x, y, out):
    """按 5a、5b、5c 的顺序取；都没有（海面）就记一个空标记。返回用了哪种。"""
    for kind in KINDS:
        path = os.path.join(out, f"{kind}_{x}_{y}.png")
        if os.path.exists(path):
            return kind
    if os.path.exists(os.path.join(out, f"none_{x}_{y}")):
        return None
    for kind in KINDS:
        path = os.path.join(out, f"{kind}_{x}_{y}.png")
        r = subprocess.run(["curl", "-sS", "--fail", "-m", "120", "-A", c.UA, "-o", path + ".part", GSI.format(kind=kind, x=x, y=y)],
                           capture_output=True)
        if r.returncode == 0:
            os.replace(path + ".part", path)
            return kind
        if os.path.exists(path + ".part"):
            os.remove(path + ".part")
        if r.returncode != 22:
            raise SystemExit("取图块失败: " + r.stderr.decode(errors="replace"))
    open(os.path.join(out, f"none_{x}_{y}"), "w").close()
    return None


def fetch_gsi():
    s, w, n, e = AREA.bbox(60)
    x0, y0 = (int(v) for v in tile_xy(n, w, 15))
    x1, y1 = (int(v) for v in tile_xy(s, e, 15))
    out = os.path.join(AREA.raw, "gsi_dem")
    os.makedirs(out, exist_ok=True)
    count = {}
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            k = get_tile(x, y, out)
            count[k] = count.get(k, 0) + 1
    print(f"国土地理院 z15 图块 {(x1 - x0 + 1) * (y1 - y0 + 1)} 张: {count}（None = 没有数据，多半是海）", flush=True)


def load_gsi():
    folder = os.path.join(AREA.raw, "gsi_dem")
    s, w, n, e = AREA.bbox(60)
    x0, y0 = (int(v) for v in tile_xy(n, w, 15))
    x1, y1 = (int(v) for v in tile_xy(s, e, 15))
    mosaic = np.full(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256), np.nan, np.float32)
    kinds = {}
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            for kind in KINDS:
                f = os.path.join(folder, f"{kind}_{x}_{y}.png")
                if os.path.exists(f):
                    a = np.asarray(Image.open(f).convert("RGB"), dtype=np.int64)
                    v = a[..., 0] * 65536 + a[..., 1] * 256 + a[..., 2]
                    h = np.where(v < 2 ** 23, v, v - 2 ** 24) * 0.01
                    h[v == 2 ** 23] = np.nan
                    mosaic[(y - y0) * 256:(y - y0 + 1) * 256, (x - x0) * 256:(x - x0 + 1) * 256] = h
                    kinds[kind] = kinds.get(kind, 0) + 1
                    break
    pts = pixel_lonlat()
    src = [(x, y) for x, y, _, _ in pts]
    dst = [(tx * 256 - x0 * 256 - 0.5, ty * 256 - y0 * 256 - 0.5) for tx, ty in (tile_xy(la, lo, 15) for _, _, la, lo in pts)]
    return sample(mosaic, affine(src, dst)), kinds


def sample(grid, m):
    """双线性取值，空值不参与。空值连成大片 = 海（压平成 SEA_LEVEL），零星的小洞才插值补。"""
    yy, xx = np.mgrid[0:N, 0:N]
    g = apply(m, np.c_[xx.ravel() + 0.0, yy.ravel() + 0.0])
    mapx = g[:, 0].reshape(N, N).astype(np.float32)
    mapy = g[:, 1].reshape(N, N).astype(np.float32)
    valid = (~np.isnan(grid)).astype(np.float32)
    v = cv2.remap(np.nan_to_num(grid).astype(np.float32), mapx, mapy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
    w = cv2.remap(valid, mapx, mapy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
    out = np.where(w > 0.5, v / np.maximum(w, 1e-6), np.nan)
    hole = np.isnan(out)
    sea = np.zeros_like(hole)
    if hole.any():
        n, lab, st, _ = cv2.connectedComponentsWithStats(hole.astype(np.uint8), connectivity=4)
        for i in range(1, n):
            if st[i, cv2.CC_STAT_AREA] >= 3000:
                sea |= lab == i
    out[sea] = SEA_LEVEL
    small = float((hole & ~sea).mean())
    # 贴着海的陆地：DEM 在岸线上有 0 米以下的数值，一并压到不低于海面
    out = np.where(np.isnan(out), np.nan, np.maximum(out, SEA_LEVEL))
    return c.fill_holes(out).astype(np.float64), {"空洞占比": round(float(hole.mean()), 3), "海面占比": round(float(sea.mean()), 3),
                                                  "零星小洞占比": round(small, 4)}


# ================================================================ PLATEAU（抄 cities1k.py，城市代码换成本窗口的）

class Remote:
    def __init__(self, url, size):
        self.url, self.size, self.pos = url, size, 0
        self.start, self.buf = size, b""

    def seek(self, off, whence=0):
        self.pos = off + (0 if whence == 0 else self.pos if whence == 1 else self.size)
        return self.pos

    def tell(self):
        return self.pos

    def seekable(self):
        return True

    def read(self, n=-1):
        n = self.size - self.pos if n < 0 else min(n, self.size - self.pos)
        if self.pos < self.start:
            lo = max(0, min(self.pos, self.start - 262144))
            self.buf = c.curl("-r", f"{lo}-{self.start - 1}", self.url) + self.buf
            self.start = lo
        out = self.buf[self.pos - self.start:self.pos - self.start + n]
        self.pos += n
        return out


def plateau_meshes():
    s, w, n, e = AREA.bbox(20)
    codes = set()
    for i in range(int(s * 120), int(n * 120) + 1):
        for j in range(int((w - 100) * 80), int((e - 100) * 80) + 1):
            codes.add(f"{i // 80:02d}{j // 80:02d}{i // 10 % 8}{j // 10 % 8}{i % 10}{j % 10}")
    return codes


def local(tag):
    return tag.rsplit("}", 1)[-1]


def plateau_parse(data):
    south, west, north, east = AREA.bbox(20)

    def rings(node, kind):
        out = []
        for part in node.iter():
            if local(part.tag) == kind:
                for pos in part.iter():
                    if local(pos.tag) == "posList" and pos.text:
                        v = [float(x) for x in pos.text.split()]
                        out.append([[v[i], v[i + 1]] for i in range(0, len(v) - 2, 3)])
        return out

    found = []
    for _, el in ET.iterparse(io.BytesIO(data), events=("end",)):
        if local(el.tag) != "Building":
            if local(el.tag) == "cityObjectMember":
                el.clear()
            continue
        measured = foot = solid = None
        for child in el:
            name = local(child.tag)
            if name == "measuredHeight":
                measured = float(child.text)
            elif name in ("lod0FootPrint", "lod0RoofEdge"):
                foot = child
            elif name == "lod1Solid":
                solid = child
        lod1, outer, inner = None, [], []
        if solid is not None:
            zs, faces = [], []
            for pos in solid.iter():
                if local(pos.tag) == "posList" and pos.text:
                    v = [float(x) for x in pos.text.split()]
                    zs += v[2::3]
                    faces.append(v)
            if zs:
                lod1 = round(max(zs) - min(zs), 2)
                if foot is None:
                    low = min(zs)
                    outer = [[[f[i], f[i + 1]] for i in range(0, len(f) - 2, 3)] for f in faces if max(f[2::3]) - low < 0.01]
        if foot is not None:
            outer, inner = rings(foot, "exterior"), rings(foot, "interior")
        pts = [p for r in outer for p in r]
        if pts and not (max(p[0] for p in pts) < south or min(p[0] for p in pts) > north
                        or max(p[1] for p in pts) < west or min(p[1] for p in pts) > east):
            found.append({"h": measured if measured and measured > 0 else None,
                          "lod1": lod1 if lod1 and lod1 > 0 else None, "outer": outer, "inner": inner})
        el.clear()
    return found


def fetch_plateau():
    out = os.path.join(AREA.raw, "plateau")
    os.makedirs(out, exist_ok=True)
    q = "{ citygmlDatasets(input:{cityCodes:%s}) { cityCode year url fileSize } }" % json.dumps(CFG["wards"])
    body = c.curl("-H", "Content-Type: application/json", "--data-binary", json.dumps({"query": q}), PLATEAU_API)
    sets = json.loads(body)["data"]["citygmlDatasets"]
    latest = {}
    for d in sets:
        if d["cityCode"] not in latest or d["year"] > latest[d["cityCode"]]["year"]:
            latest[d["cityCode"]] = d
    print("PLATEAU 目录:", {k: v["year"] for k, v in latest.items()} or "没有这些城市的数据", flush=True)
    want = plateau_meshes()
    for code, d in sorted(latest.items()):
        head = c.curl("-I", "-L", d["url"]).decode(errors="replace")
        size = int(re.findall(r"(?im)^content-length:\s*(\d+)", head)[-1])
        files = [i for i in zipfile.ZipFile(Remote(d["url"], size)).infolist()
                 if (m := re.search(r"udx/bldg/(\d{8})_bldg_[^/]*\.gml$", i.filename)) and m.group(1) in want]
        print(f"PLATEAU {code} ({d['year']}): 取 {len(files)} 个文件, {sum(i.compress_size for i in files) / 1e6:.1f} MB", flush=True)
        for info in files:
            mesh = os.path.basename(info.filename)[:8]
            path = os.path.join(out, f"{code}_{mesh}.json.gz")
            if os.path.exists(path):
                continue
            end = info.header_offset + 30 + len(info.filename.encode()) + 1024 + info.compress_size
            blob = c.curl("-r", f"{info.header_offset}-{end}", d["url"])
            name_len, extra_len = struct.unpack("<HH", blob[26:30])
            data = blob[30 + name_len + extra_len:][:info.compress_size]
            if info.compress_type == zipfile.ZIP_DEFLATED:
                data = zlib.decompress(data, -15)
            if len(data) != info.file_size or zlib.crc32(data) != info.CRC:
                raise SystemExit("校验失败: " + info.filename)
            found = plateau_parse(data)
            with gzip.open(path + ".tmp", "wt", encoding="utf-8") as f:
                json.dump({"year": d["year"], "buildings": found}, f, separators=(",", ":"))
            os.replace(path + ".tmp", path)
            print(f"  {mesh}: 范围内 {len(found)} 栋，有实测高 {sum(1 for b in found if b['h'])}", flush=True)


def plateau_heights():
    city = np.zeros((N, N), np.float32)
    count = measured = composite = 0
    years = set()
    for path in sorted(glob.glob(os.path.join(AREA.raw, "plateau", "*.json.gz"))):
        with gzip.open(path, "rt", encoding="utf-8") as f:
            doc = json.load(f)
        years.add(doc["year"])
        for b in doc["buildings"]:
            h = b["h"] or b["lod1"]
            if not h:
                continue
            if b["h"] and b["lod1"] and b["h"] - b["lod1"] > 15 and b["h"] > 1.5 * b["lod1"]:
                h = b["lod1"]
                composite += 1
            measured += 1 if b["h"] else 0
            if not b["outer"]:
                continue
            outer = [[AREA.to_px(lat, lon) for lat, lon in r] for r in b["outer"]]
            inner = [[AREA.to_px(lat, lon) for lat, lon in r] for r in b["inner"]]
            m = c.Rasterizer.mask_of((outer, inner))
            if not m:
                continue
            where, mask = m
            city[where][mask] = np.maximum(city[where][mask], h)
            count += 1
    stats = {"来源": "国土交通省 Project PLATEAU CityGML 的 measuredHeight（航测实测最高点）；城市代码 " + "、".join(CFG["wards"]),
             "年份": sorted(years), "画上的楼": count, "有实测高": measured, "楼顶插塔改用楼体高": composite}
    return city, stats


# ================================================================ 盘山公路：OSM 路线里转弯密的

def winding_roads(elements):
    """每条 ≥200 米的路按 15 米重采样量转角：每公里累计转角 > 250° 的算盘山路；90 米内累计转角 > 110° 记一个发卡弯。"""
    rs = c.Rasterizer(AREA)
    roads = {}
    for el in elements:
        t = el.get("tags", {})
        if el["type"] != "way" or t.get("highway", "").replace("_link", "") not in (
                "primary", "secondary", "tertiary", "unclassified", "residential", "trunk", "service"):
            continue
        pts = rs.points(el.get("geometry", []))
        if len(pts) < 4:
            continue
        pts = [(float(a), float(b)) for a, b in pts]
        out = [pts[0]]
        acc = 0.0
        for a, b in zip(pts, pts[1:]):
            acc += math.hypot(b[0] - a[0], b[1] - a[1])
            if acc >= 15:
                out.append(b)
                acc = 0.0
        if len(out) < 8:
            continue
        length = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(out, out[1:]))
        th = [math.atan2(b[1] - a[1], b[0] - a[0]) for a, b in zip(out, out[1:])]
        win = [(b - a + math.pi) % (2 * math.pi) - math.pi for a, b in zip(th, th[1:])]
        total = math.degrees(sum(abs(d) for d in win))
        if length < 200 or total / length * 1000 <= 250:
            continue
        hairpins, i = [], 0
        while i + 6 <= len(win):
            if abs(sum(win[i:i + 6])) > math.radians(110):
                x, y = out[i + 3]
                hairpins.append({"x": int(x), "y": int(y)})
                i += 6
            else:
                i += 1
        name = t.get("name") or t.get("ref") or ""
        roads[el["id"]] = {"name": name, "highway": t["highway"], "length_m": round(length), "turn_deg_per_km": round(total / length * 1000),
                           "hairpins": hairpins, "points": [[int(x), int(y)] for x, y in out[::2]]}
    ranked = sorted(roads.values(), key=lambda r: (-len(r["hairpins"]), -r["length_m"]))
    return ranked[:25]


def fetch():
    fetch_gsi()
    fetch_plateau()
    # 山区道路密，OSM 一次取 highway + railway + waterway + bridge 会 502：拆开取（拆出来的文件 load_osm 一样会读）
    c.OSM_BATCHES["ways"] = ['way["highway"]']
    c.OSM_BATCHES["ways_other"] = ['way["railway"]', 'way["waterway"]', 'way["bridge"]']
    c.fetch_osm(AREA, water_relations=False)


def build():
    (terrain, tstats), kinds = load_gsi()
    city, cstats = plateau_heights()
    attribution = ["地形: 国土地理院 基盘地图情报 数值标高模型（出典：国土地理院）",
                   "楼高: 国土交通省 Project PLATEAU（CC BY 4.0）",
                   "道路/水系/地名/补缺的楼: © OpenStreetMap contributors (ODbL)"]
    elements = c.load_osm(AREA)
    land, osm_h, sources, named = c.rasterize(AREA, elements, terrain, building_default=9.0, ndsm=city)
    height = np.where(city > 0, city, osm_h).astype(np.float32)
    land[(height > 0) & (land != c.BRIDGE)] = c.BUILDING
    # 海面：DEM 压平成 SEA_LEVEL 的大片 → 记成水
    land[(terrain <= SEA_LEVEL + 0.01) & (land == c.GROUND)] = c.WATER
    landmarks = c.find_named(AREA, elements, CFG["names"])
    for v in landmarks.values():
        x, y = v["x"], v["y"]
        v["height_m"] = round(float(height[max(y - 15, 0):y + 16, max(x - 15, 0):x + 16].max()), 1)
        v["ground_m"] = round(float(terrain[min(max(y, 0), N - 1), min(max(x, 0), N - 1)]), 1)
    hy, hx = np.unravel_index(height.argmax(), height.shape)
    landmarks["最高的楼"] = {"x": int(hx), "y": int(hy), "height_m": round(float(height[hy, hx]), 1)}
    roads = winding_roads(elements)
    built = max(int((height > 0).sum()), 1)
    meta = c.write_outputs(
        AREA, terrain, height, land,
        {"terrain_source": f"国土地理院 5 米 DEM（图块 {kinds}），双线性重采样到 1 米；{tstats}；海面压平成 {SEA_LEVEL} 米",
         "city_buildings": cstats,
         "building_area_share": {"官方实测": round(float((city > 0).sum()) / built, 3),
                                 "只有 OSM（标注或估算）": round(float(((city == 0) & (height > 0)).sum()) / built, 3)},
         "winding_roads": {"说明": "OSM 路线里转弯密的（每公里累计转角 > 250°）；points 是每 30 米一个点的像素坐标，hairpins 是发卡弯位置",
                           "路": roads}},
        landmarks, named, sources, attribution, elements)
    print(json.dumps({k: v for k, v in meta.items() if k not in ("named_buildings_top", "winding_roads")}, ensure_ascii=False, indent=1))
    print("盘山路 前 8 条:", [(r["name"], r["length_m"], len(r["hairpins"])) for r in roads[:8]])


if __name__ == "__main__":
    {"fetch": fetch, "build": build}[sys.argv[1]]()
