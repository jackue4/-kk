"""1 公里见方（1024 × 1024，1 像素 = 1 米）的城市高度图。
用法: python -I -X utf8 cities1k.py fetch|build tokyo|rome
  tokyo：东京铁塔一带（增上寺、芝公园、麻布台之丘）。地形 国土地理院 5 米 DEM，楼高 PLATEAU 实测（港区）。
  rome ：罗马斗兽场一带（古罗马广场、帕拉蒂尼山、君士坦丁凯旋门）。地形 拉齐奥大区 DTM 5 米（2002/03），
         楼高 拉齐奥大区 CTRN 1:5000 的「体积单元」高度（每栋楼按体块分开量的高，2002/03）。
出图到 ../tokyo_tower/out/、../rome_colosseum/out/
"""
import glob
import gzip
import io
import json
import math
import os
import re
import struct
import sys
import xml.etree.ElementTree as ET
import zipfile
import zlib

import cv2
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I 模式下不带脚本目录
import common as c
import gauss_boaga as gb

c.N = 1024  # common 里的函数都在调用时读 N
N = c.N

WINDOWS = {
    # 中心比铁塔偏西 80 米，让麻布台之丘森 JP 塔（325 米）整栋落在图里
    "tokyo": {"key": "tokyo_tower", "title": "日本 东京 东京铁塔一带", "center": (35.65858, 139.74455), "zone": 54,
              "names": ["東京タワー", "増上寺", "芝公園", "東京プリンスホテル", "ザ・プリンス パークタワー東京",
                        "麻布台ヒルズ森JPタワー", "麻布台ヒルズ", "神谷町", "赤羽橋", "御成門", "芝公園駅",
                        "世界貿易センタービルディング", "東京慈恵会医科大学"]},
    # 中心比斗兽场偏西南约 150 米，让古罗马广场、帕拉蒂尼山进图
    "rome": {"key": "rome_colosseum", "title": "意大利 罗马 斗兽场一带", "center": (41.8895, 12.4905), "zone": 33,
             "names": ["Colosseo", "Arco di Costantino", "Foro Romano", "Colle Palatino", "Circo Massimo",
                       "Tempio di Venere e Roma", "Basilica di Massenzio", "Arco di Tito", "Ludus Magnus",
                       "Parco del Colle Oppio", "Meta Sudans", "San Clemente", "Santi Giovanni e Paolo", "Mercati di Traiano"]},
}
WHICH = sys.argv[2] if len(sys.argv) > 2 else "tokyo"
CFG = WINDOWS[WHICH]
_fwd = c.utm(CFG["zone"])
_e, _n = _fwd(*CFG["center"])
AREA = c.Area(CFG["key"], CFG["title"], _fwd, int(_e) - N // 2, int(_n) + N // 2, CFG["center"], f"UTM {CFG['zone']}N")


def pixel_lonlat(step=32):
    """每 step 像素一个点的经纬度（像素中心），后面拿它拟合到别的坐标系的仿射变换。"""
    pts = []
    for y in range(0, N + 1, step):
        for x in range(0, N + 1, step):
            lat, lon = AREA.inv(AREA.e0 + x + 0.5, AREA.n_top - y - 0.5)
            pts.append((x, y, lat, lon))
    return pts


def affine(src, dst):
    """最小二乘仿射 src(x,y) → dst(x,y)，1 公里内 TM 投影之间的误差在厘米级。"""
    a = np.c_[np.asarray(src, float), np.ones(len(src))]
    m, *_ = np.linalg.lstsq(a, np.asarray(dst, float), rcond=None)
    return m  # 3×2


def apply(m, xy):
    xy = np.asarray(xy, float)
    return xy @ m[:2] + m[2]


# ================================================================ 东京：国土地理院 DEM + PLATEAU

GSI = "https://cyberjapandata.gsi.go.jp/xyz/dem5a_png/15/{x}/{y}.png"
PLATEAU_API = "https://api.plateauview.mlit.go.jp/datacatalog/graphql"
WARDS = ["13103"]  # 港区


def tile_xy(lat, lon, z):
    n = 2 ** z
    return ((lon + 180.0) / 360.0 * n, (1.0 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2.0 * n)


def fetch_gsi():
    s, w, n, e = AREA.bbox(60)
    x0, y0 = (int(v) for v in tile_xy(n, w, 15))
    x1, y1 = (int(v) for v in tile_xy(s, e, 15))
    out = os.path.join(AREA.raw, "gsi_dem5a")
    os.makedirs(out, exist_ok=True)
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            path = os.path.join(out, f"15_{x}_{y}.png")
            if not os.path.exists(path):
                c.curl_file(GSI.format(x=x, y=y), path)
    print(f"国土地理院 dem5a z15: {(x1 - x0 + 1) * (y1 - y0 + 1)} 张", flush=True)


def load_gsi():
    files = glob.glob(os.path.join(AREA.raw, "gsi_dem5a", "15_*.png"))
    keys = [tuple(map(int, os.path.basename(f)[:-4].split("_")[1:])) for f in files]
    x0, y0 = min(k[0] for k in keys), min(k[1] for k in keys)
    x1, y1 = max(k[0] for k in keys), max(k[1] for k in keys)
    mosaic = np.full(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256), np.nan, np.float32)
    for f, (x, y) in zip(files, keys):
        a = np.asarray(Image.open(f).convert("RGB"), dtype=np.int64)
        v = a[..., 0] * 65536 + a[..., 1] * 256 + a[..., 2]
        h = np.where(v < 2 ** 23, v, v - 2 ** 24) * 0.01
        h[v == 2 ** 23] = np.nan
        mosaic[(y - y0) * 256:(y - y0 + 1) * 256, (x - x0) * 256:(x - x0 + 1) * 256] = h
    pts = pixel_lonlat()
    src = [(x, y) for x, y, _, _ in pts]
    dst = [(tx * 256 - x0 * 256 - 0.5, ty * 256 - y0 * 256 - 0.5) for tx, ty in (tile_xy(la, lo, 15) for _, _, la, lo in pts)]
    return sample(mosaic, affine(src, dst))


def sample(grid, m):
    """grid 上双线性取值，m: 输出像素 → grid 像素的仿射。空值（nan）不参与，最后补洞。"""
    yy, xx = np.mgrid[0:N, 0:N]
    g = apply(m, np.c_[xx.ravel() + 0.0, yy.ravel() + 0.0])
    mapx = g[:, 0].reshape(N, N).astype(np.float32)
    mapy = g[:, 1].reshape(N, N).astype(np.float32)
    valid = (~np.isnan(grid)).astype(np.float32)
    v = cv2.remap(np.nan_to_num(grid).astype(np.float32), mapx, mapy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
    w = cv2.remap(valid, mapx, mapy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
    out = np.where(w > 0.5, v / np.maximum(w, 1e-6), np.nan)
    holes = float(np.isnan(out).mean())
    return c.fill_holes(out).astype(np.float64), holes


class Remote:
    """给 zipfile 用的只读远程文件：只缓存读到的尾部（中央目录在那里）。抄自 _tasks/tokyo/tools/plateau.py。"""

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
    """CityGML → [{h: 实测最高点, lod1: 方块模型高, outer, inner}]（经纬度，纬度在前），只留和范围相交的。"""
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
    q = "{ citygmlDatasets(input:{cityCodes:%s}) { cityCode year url fileSize } }" % json.dumps(WARDS)
    body = c.curl("-H", "Content-Type: application/json", "--data-binary", json.dumps({"query": q}), PLATEAU_API)
    latest = {}
    for d in json.loads(body)["data"]["citygmlDatasets"]:
        if d["cityCode"] not in latest or d["year"] > latest[d["cityCode"]]["year"]:
            latest[d["cityCode"]] = d
    want = plateau_meshes()
    for code, d in sorted(latest.items()):
        head = c.curl("-I", "-L", d["url"]).decode(errors="replace")
        size = int(re.findall(r"(?im)^content-length:\s*(\d+)", head)[-1])  # 目录接口的大小不一定准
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
            # 实测是最高点，比楼体方块高很多 = 楼顶插着塔 / 天线：整栋按楼体，塔另外从 OSM 立
            if b["h"] and b["lod1"] and b["h"] - b["lod1"] > 15 and b["h"] > 1.5 * b["lod1"]:
                h = b["lod1"]
                composite += 1
            measured += 1 if b["h"] else 0
            rings = [[(lon, lat) for lat, lon in r] for r in b["outer"]] + [[(lon, lat) for lat, lon in r] for r in b["inner"]]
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
    stats = {"来源": "国土交通省 Project PLATEAU 港区 CityGML 的 measuredHeight（航测实测最高点）",
             "年份": sorted(years), "画上的楼": count, "有实测高": measured,
             "楼顶插塔改用楼体高": composite}
    return city, stats


# ================================================================ 罗马：拉齐奥大区 DTM 5 米 + CTRN 体积单元

LAZIO = "https://geoportale.regione.lazio.it/cartografia"
DTM_SHEETS = ["374101", "374114"]  # 1:5000 图幅（用 qu5kgaussboaga 图幅索引查的）
CTRN_MUNICIPI = ["municipio 1"]    # 2002 年的区划：古罗马中心、斗兽场都在第 1 区


def lazio_token():
    return c.curl("-X", "POST", f"{LAZIO}/api/login", "--data-binary", "{}").decode().strip()


def lazio_get(path, dest, token):
    if os.path.exists(dest):
        return
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    c.curl("-H", f"X-Auth: {token}", "-o", dest + ".part", f"{LAZIO}/api/raw/" + path.replace(" ", "%20"))
    os.replace(dest + ".part", dest)


def fetch_lazio():
    tok = lazio_token()
    for s in DTM_SHEETS:
        lazio_get(f"2002_2003_DTM_5MT_DXF/Roma/{s}_dtm.zip", os.path.join(AREA.raw, "dtm", f"{s}_dtm.zip"), tok)
    for m in CTRN_MUNICIPI:
        lazio_get(f"2002_2003_CTRN_5K_SHP/Roma/Municipi/{m}/06V_ UNITA'_VOLUMETRICHE.zip",
                  os.path.join(AREA.raw, "ctrn", m.replace(" ", "_") + "_06V_unita_volumetriche.zip"), tok)
    print("拉齐奥 DTM + CTRN 已下", flush=True)


def gb_affine():
    pts = pixel_lonlat()
    return affine([(x, y) for x, y, _, _ in pts], [gb.zone2(la, lo) for _, _, la, lo in pts])


def load_lazio_dtm():
    m_px2gb = gb_affine()
    xs, ys, zs = [], [], []
    for z in sorted(glob.glob(os.path.join(AREA.raw, "dtm", "*.zip"))):
        zz = zipfile.ZipFile(z)
        lines = zz.read(zz.infolist()[0]).decode("latin1").split("\n")
        i = 0
        while i < len(lines) - 1:
            if lines[i].strip() == "10" and i + 5 < len(lines) and lines[i + 2].strip() == "20" and lines[i + 4].strip() == "30":
                xs.append(float(lines[i + 1])); ys.append(float(lines[i + 3])); zs.append(float(lines[i + 5]))
                i += 6
            else:
                i += 1
    xs, ys, zs = np.array(xs), np.array(ys), np.array(zs, np.float32)
    ok = np.isfinite(xs) & np.isfinite(ys) & (xs > 2e6) & (xs < 3e6) & (ys > 4e6) & (ys < 5e6)  # 文件头里的范围变量也是 10/20/30 组码
    xs, ys, zs = xs[ok], ys[ok], zs[ok]
    ex0, ny1 = xs.min(), ys.max()
    gx = np.round((xs - ex0) / 5).astype(int)
    gy = np.round((ny1 - ys) / 5).astype(int)
    grid = np.full((gy.max() + 1, gx.max() + 1), np.nan, np.float32)
    grid[gy, gx] = zs
    # 输出像素 → 高斯-博阿加 → DTM 格点
    m = m_px2gb.copy()
    m[:, 0] = m[:, 0] / 5
    m[2, 0] -= ex0 / 5
    m[:, 1] = -m[:, 1] / 5
    m[2, 1] += ny1 / 5
    return sample(grid, m), len(zs)


def read_shp_polygons(shp):
    """shapefile 多边形（类型 5 / 15）→ [[环点列表], ...] 每条记录一项"""
    out, pos = [], 100
    while pos < len(shp):
        _, ln = struct.unpack(">II", shp[pos:pos + 8])
        rec = shp[pos + 8:pos + 8 + ln * 2]
        pos += 8 + ln * 2
        st = struct.unpack("<i", rec[:4])[0]
        if st not in (5, 15):
            out.append([])
            continue
        np_, npt = struct.unpack("<2i", rec[36:44])
        parts = list(struct.unpack(f"<{np_}i", rec[44:44 + 4 * np_])) + [npt]
        xy = np.frombuffer(rec, "<f8", npt * 2, 44 + 4 * np_).reshape(-1, 2)
        out.append([xy[parts[k]:parts[k + 1]] for k in range(np_)])
    return out


def read_dbf(dbf):
    nrec, hlen, rlen = struct.unpack("<IHH", dbf[4:12])
    fields = [(dbf[k:k + 11].split(b"\0")[0].decode(), dbf[k + 16]) for k in range(32, hlen - 1, 32)]
    rows = []
    for r in range(nrec):
        row = dbf[hlen + r * rlen + 1: hlen + (r + 1) * rlen]
        o, d = 0, {}
        for nm, ln in fields:
            d[nm] = row[o:o + ln].decode("latin1").strip()
            o += ln
        rows.append(d)
    return rows


def ring_area(r):
    x, y = r[:, 0], r[:, 1]
    return 0.5 * float(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1)))


def lazio_heights():
    m_gb2px = affine([gb.zone2(la, lo) for _, _, la, lo in pixel_lonlat()], [(x, y) for x, y, _, _ in pixel_lonlat()])
    city = np.zeros((N, N), np.float32)
    units = drawn = 0
    codes = {}
    for z in sorted(glob.glob(os.path.join(AREA.raw, "ctrn", "*06V*.zip"))):
        zz = zipfile.ZipFile(z)
        names = {os.path.splitext(i.filename)[1].lower(): i.filename for i in zz.infolist()}
        polys = read_shp_polygons(zz.read(names[".shp"]))
        rows = read_dbf(zz.read(names[".dbf"]))
        for rings, row in zip(polys, rows):
            units += 1
            try:
                h = float(row.get("ALTEZZA") or 0)
            except ValueError:
                continue
            if h <= 0.5 or not rings:
                continue
            px = [apply(m_gb2px, r) for r in rings]
            allp = np.vstack(px)
            if allp[:, 0].max() < 0 or allp[:, 1].max() < 0 or allp[:, 0].min() > N or allp[:, 1].min() > N:
                continue
            # shapefile：顺时针 = 外环，逆时针 = 洞（在原坐标里判断）
            outer = [p.tolist() for p, r in zip(px, rings) if ring_area(r) <= 0]
            inner = [p.tolist() for p, r in zip(px, rings) if ring_area(r) > 0]
            m = outer and c.Rasterizer.mask_of((outer, inner))
            if not m:
                continue
            where, mask = m
            city[where][mask] = np.maximum(city[where][mask], h)
            drawn += 1
            codes[row.get("CODE", "")] = codes.get(row.get("CODE", ""), 0) + 1
    stats = {"来源": "拉齐奥大区 CTRN 1:5000（2002/03）第 06V 层「体积单元」的 ALTEZZA：每栋楼按不同高度的体块分开记高",
             "体积单元": units, "画上的": drawn, "图层代码_前8": dict(sorted(codes.items(), key=lambda kv: -kv[1])[:8])}
    return city, stats


# ================================================================ 共用

def fetch():
    if WHICH == "tokyo":
        fetch_gsi()
        fetch_plateau()
    else:
        fetch_lazio()
    c.fetch_osm(AREA, water_relations=False)


def find_exact(elements, names):
    rs = c.Rasterizer(AREA)
    best = {}
    for el in elements:
        t = el.get("tags", {})
        name = next((t[k] for k in ("name", "name:ja", "name:it") if t.get(k) in names), None)
        if not name:
            continue
        geom = el.get("geometry") or [p for m in el.get("members", []) for p in (m.get("geometry") or [])]
        if not geom and "lat" in el:
            geom = [{"lat": el["lat"], "lon": el["lon"]}]
        pts = rs.points(geom)
        if not pts:
            continue
        pts = np.array(pts)
        size = float(np.ptp(pts[:, 0]) + np.ptp(pts[:, 1]))
        cx, cy = pts.mean(axis=0)
        if 0 <= cx < N and 0 <= cy < N and size >= best.get(name, (-1,))[0]:
            best[name] = (size, {"osm_name": name, "x": int(cx), "y": int(cy)})
    return {k: v[1] for k, v in best.items()}


# 格构塔：DSM 里是一座「越往上越细」的锥。OSM 的塔基轮廓定位置和朝向，剖面按公开尺寸近似（高度, 半宽 / 塔基半宽）
TAPERED = {
    "東京タワー": {"height": 332.9, "note": "总高 332.9 米（PLATEAU 实测 332.1）；主展望台约 150 米、顶层展望台约 250 米；塔腿收分是近似",
                  "profile": [(0, 1.0), (40, 0.65), (80, 0.48), (140, 0.36), (160, 0.3), (225, 0.16), (255, 0.1), (290, 0.05), (332.9, 0.012)]},
}


def paint_tapered(el, rs, height):
    t = el["tags"]
    cfg = TAPERED[t["name"]]
    poly = rs.polygon_of(el)
    pts = np.array([p for r in poly[0] for p in r], np.float32)
    (cx, cy), (w, h), ang = cv2.minAreaRect(pts)
    half = min(w, h) / 2
    prof = np.array(cfg["profile"])
    layer = np.zeros_like(height)
    for z in np.arange(1.0, cfg["height"] + 0.5, 1.0):
        r = max(float(np.interp(z, prof[:, 0], prof[:, 1])) * half, 0.6)
        box = cv2.boxPoints(((cx, cy), (2 * r, 2 * r), ang))
        cv2.fillPoly(layer, [np.round(box * 4).astype(np.int32)], float(min(z, cfg["height"])), shift=2)
    np.maximum(height, layer, out=height)
    return {"name": t["name"], "height_m": cfg["height"], "塔基_米": round(2 * half, 1), "朝向_度": round(float(ang), 1),
            "画法": "锥形塔（" + cfg["note"] + "）"}


RUIN_HEIGHT = 6.0


def mark_ruins(elements):
    """遗迹碎块（OSM 标了 ruins / historic、没标高度）官方数据里没有：统一按 RUIN_HEIGHT 米的残墙，别吃 10 米的楼默认值。"""
    n = 0
    for el in elements:
        t = el.get("tags", {})
        if "building" in t and (t.get("ruins") or t.get("historic") or t.get("building") == "ruins") \
                and not t.get("height") and not t.get("building:levels") and t.get("name") != "Colosseo":
            t["height"] = str(RUIN_HEIGHT)
            n += 1
    return {"个数": n, "当作高_米": RUIN_HEIGHT, "说明": "没有官方 / 标注高度的遗迹，统一当残墙"}


def paint_colosseum(el, rs, height):
    """斗兽场：官方测绘里只有轮廓、没高度。按公开尺寸建椭圆环：外椭圆约 189×156 米、表演场 87×55 米，
    北侧外墙 48 米完整，南侧外环塌了（剩内环约 33 米）；看台从场边 5 米斜到 40 米。"""
    poly = rs.polygon_of(el)
    pts = np.array([p for p in poly[0][0]], np.float32)
    (cx, cy), (w, h), ang = cv2.fitEllipse(pts)
    a_o, b_o = max(w, h) / 2, min(w, h) / 2
    th = math.radians(ang + (90 if w < h else 0))  # 长轴方向
    a_a, b_a = a_o * 87 / 189, b_o * 55 / 156
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    dx, dy = xx + 0.5 - cx, yy + 0.5 - cy
    u = dx * math.cos(th) + dy * math.sin(th)   # 沿长轴
    v = -dx * math.sin(th) + dy * math.cos(th)  # 沿短轴
    ro = np.sqrt((u / a_o) ** 2 + (v / b_o) ** 2) + 1e-6
    ra = np.sqrt((u / a_a) ** 2 + (v / b_a) ** 2) + 1e-6
    t = (1 - 1 / ra) / (1 / ro - 1 / ra)  # 0 = 表演场边，1 = 外墙
    prof = np.interp(t, [0.0, 0.12, 0.13, 0.86, 0.87, 1.0], [5, 5, 6, 40, 48, 48]).astype(np.float32)
    south = np.interp(t, [0.0, 0.12, 0.13, 0.72, 0.73, 0.86, 0.87, 1.0], [5, 5, 6, 30, 33, 33, 8, 8]).astype(np.float32)
    # v 正方向在图像里是 (-sin, cos)：cos>0 时朝南。北半边用完整剖面，南半边用塌了外环的剖面，中间平滑过渡
    blend = np.clip(0.5 + v * (-1 if math.cos(th) > 0 else 1) / (b_o * 0.5), 0, 1)
    hmap = blend * prof + (1 - blend) * south
    hmap[t < 0] = 0.0  # 表演场（地下室上面铺了一部分台面，按地面算）
    inside = ro <= 1.0
    height[inside] = hmap[inside]  # 整个椭圆以模型为准（OSM 轮廓按 10 米猜的盖掉）
    return {"name": "Colosseo", "height_m": 48.0, "外椭圆_米": [round(2 * a_o), round(2 * b_o)], "长轴朝向_度": round(ang, 1),
            "画法": "按公开尺寸建的椭圆环（北侧外墙 48 米、南侧外环已塌剩内环约 33 米、看台 5→40 米、表演场 0 米）"}


def build():
    if WHICH == "tokyo":
        terrain, holes = load_gsi()
        city, cstats = plateau_heights()
        tsrc = "国土地理院 基盘地图 5 米 DEM（dem5a，航空激光测量），双线性重采样到 1 米"
        attribution = ["地形: 国土地理院 基盘地图情报 数值标高模型（出典：国土地理院）",
                       "楼高: 国土交通省 Project PLATEAU（CC BY 4.0）"]
    else:
        (terrain, holes), npts = load_lazio_dtm()
        city, cstats = lazio_heights()
        tsrc = f"拉齐奥大区 DTM 5 米（2002/03 航测，{npts} 个格点），高斯-博阿加东带 → UTM 33N，双线性重采样到 1 米"
        attribution = ["地形 / 楼高: Regione Lazio, Carta Tecnica Regionale Numerica 2002/03 与 DTM 5 m（CC BY）"]
    attribution.append("道路/水系/地名/补缺的楼: © OpenStreetMap contributors (ODbL)")
    elements = c.load_osm(AREA)
    ruins = mark_ruins(elements)
    land, osm_h, sources, named = c.rasterize(AREA, elements, terrain, building_default=10.0, ndsm=city)
    height = np.where(city > 0, city, osm_h).astype(np.float32)
    rs = c.Rasterizer(AREA)
    towers = []
    for el in elements:
        t = el.get("tags", {})
        h = c.number(t.get("height", ""))
        if WHICH == "rome" and t.get("name") == "Colosseo" and "building" in t and not any(x.get("name") == "Colosseo" for x in towers):
            towers.append(paint_colosseum(el, rs, height))
        elif t.get("name") in TAPERED:
            towers.append(paint_tapered(el, rs, height))
        elif h and (t.get("man_made") in ("tower", "obelisk", "monument") or t.get("historic") == "monument"):
            poly = rs.polygon_of(el)
            m = poly and rs.mask_of(poly)
            if m:
                where, mask = m
                height[where][mask] = np.maximum(height[where][mask], h)
                towers.append({"name": t.get("name"), "height_m": h})
    land[(height > 0) & (land != c.BRIDGE)] = c.BUILDING

    landmarks = c.find_named(AREA, elements, CFG["names"])
    landmarks.update(find_exact(elements, CFG["names"]))
    for v in landmarks.values():
        x, y = v["x"], v["y"]
        v["height_m"] = round(float(height[max(y - 15, 0):y + 16, max(x - 15, 0):x + 16].max()), 1)
    hy, hx = np.unravel_index(height.argmax(), height.shape)
    landmarks["最高的楼"] = {"x": int(hx), "y": int(hy), "height_m": round(float(height[hy, hx]), 1)}
    built = max(int((height > 0).sum()), 1)
    meta = c.write_outputs(
        AREA, terrain, height, land,
        {"terrain_source": f"{tsrc}；空洞占比 {holes:.3f}",
         "city_buildings": cstats,
         "building_area_share": {"官方实测": round(float((city > 0).sum()) / built, 3),
                                 "只有 OSM（标注或估算）": round(float(((city == 0) & (height > 0)).sum()) / built, 3)},
         "osm_towers": towers, "ruins_without_height": ruins},
        landmarks, named, sources, attribution, elements)
    print(json.dumps({k: v for k, v in meta.items() if k != "named_buildings_top"}, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    {"fetch": fetch, "build": build}[sys.argv[1]]()
