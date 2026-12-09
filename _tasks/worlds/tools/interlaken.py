"""瑞士·因特拉肯（两湖之间的平坦河谷 + 北侧哈德尔山坡）3456 米见方。
用法: python -I -X utf8 interlaken.py fetch     下载 swissALTI3D 2 米地形 + OSM
      python -I -X utf8 interlaken.py fetch-dsm 下载 swissSURFACE3D 0.5 米地表（约 233 MB），算屋顶实测高和树高
      python -I -X utf8 interlaken.py build     出图到 ../interlaken/out/（有地表数据就用，没有就按地图标注估楼高）
"""
import os
import sys

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I 模式下不带脚本目录
import common as c

# LV95 里西北角 (2631000, 1172756)：向东 3456、向南 3456，正好盖住两湖之间的河谷、因特拉肯老城和北坡
AREA = c.Area("interlaken", "瑞士 因特拉肯（两湖之间的河谷）", c.lv95, 2631000, 1172756, (46.689, 7.865), "LV95")
STAC = "https://data.geo.admin.ch/api/stac/v0.9/collections/ch.swisstopo.swissalti3d/items"
STAC_DSM = "https://data.geo.admin.ch/api/stac/v0.9/collections/ch.swisstopo.swisssurface3d-raster/items"


def tiles(stac=STAC, gsd=2.0):
    """区域用到的 1 公里瓦片，取最新年份。返回 {瓦片号: 下载地址}"""
    import json
    e0, e1 = AREA.e_range()
    n0, n1 = AREA.n_range()
    need = {f"{e}-{n}" for e in range(e0 // 1000, (e1 - 1) // 1000 + 1) for n in range(n0 // 1000, (n1 - 1) // 1000 + 1)}
    s, w, n, e = AREA.bbox(200)
    url = f"{stac}?bbox={w:.4f},{s:.4f},{e:.4f},{n:.4f}&limit=100"
    best = {}
    while url:
        doc = json.loads(c.curl(url))
        for it in doc["features"]:
            tile = it["id"].rsplit("_", 1)[-1]
            year = int(it["id"].split("_")[-2])
            if tile in need and (tile not in best or year > best[tile][0]):
                href = next(a["href"] for k, a in it["assets"].items() if k.endswith(".tif") and a.get("eo:gsd") == gsd)
                best[tile] = (year, href)
        nxt = [l["href"] for l in doc.get("links", []) if l["rel"] == "next"]
        url = nxt[0] if nxt else None
    missing = need - set(best)
    if missing:
        raise SystemExit(f"缺瓦片: {sorted(missing)}")
    return {t: h for t, (_, h) in best.items()}


def fetch():
    found = tiles()
    for tile, href in sorted(found.items()):
        c.curl_file(href, os.path.join(AREA.raw, "swissalti3d", os.path.basename(href)))
    folder = os.path.join(AREA.raw, "swissalti3d")
    size = sum(os.path.getsize(os.path.join(folder, f)) for f in os.listdir(folder))
    print(f"swissALTI3D 2 米: {len(found)} 个瓦片, {size / 1e6:.1f} MB", flush=True)
    c.fetch_osm(AREA, water_relations=True)


def fetch_dsm():
    found = tiles(STAC_DSM, 0.5)
    for tile, href in sorted(found.items()):
        c.curl_file(href, os.path.join(AREA.raw, "swisssurface3d", os.path.basename(href)))
    folder = os.path.join(AREA.raw, "swisssurface3d")
    size = sum(os.path.getsize(os.path.join(folder, f)) for f in os.listdir(folder))
    print(f"swissSURFACE3D 0.5 米: {len(found)} 个瓦片, {size / 1e6:.1f} MB", flush=True)


def load_ndsm(terrain):
    """地表（含楼、树）减裸地 = 离地高度。0.5 米地表取 2×2 最大值落到 1 米格，保住屋脊和树冠顶。"""
    folder = os.path.join(AREA.raw, "swisssurface3d")
    if not os.path.isdir(folder):
        return None, []
    n2 = c.N * 2
    mosaic = np.full((n2, n2), np.nan, dtype=np.float32)
    years = set()
    for name in sorted(os.listdir(folder)):
        years.add(name.split("_")[1])
        a, tie, scale = c.read_float_tiff(os.path.join(folder, name))
        assert scale == 0.5 and tie, "瓦片分辨率 / 地理标签不对: " + name
        a = np.where(a < -100, np.nan, a)
        col, row = int(round((tie[0] - AREA.e0) / 0.5)), int(round((AREA.n_top - tie[1]) / 0.5))
        r0, c0 = max(row, 0), max(col, 0)
        r1, c1 = min(row + a.shape[0], n2), min(col + a.shape[1], n2)
        if r1 > r0 and c1 > c0:
            mosaic[r0:r1, c0:c1] = a[r0 - row:r1 - row, c0 - col:c1 - col]
    dsm = np.fmax.reduce([mosaic[0::2, 0::2], mosaic[0::2, 1::2], mosaic[1::2, 0::2], mosaic[1::2, 1::2]])
    ndsm = np.where(np.isnan(dsm), 0.0, np.clip(dsm - terrain, 0.0, None))
    return ndsm.astype(np.float32), sorted(years)


def load_terrain():
    half = c.N // 2
    mosaic = np.full((half, half), np.nan, dtype=np.float32)
    years = set()
    for path in sorted(os.listdir(os.path.join(AREA.raw, "swissalti3d"))):
        years.add(path.split("_")[1])
        a, tie, scale = c.read_float_tiff(os.path.join(AREA.raw, "swissalti3d", path))
        assert scale == 2.0 and tie, "瓦片分辨率 / 地理标签不对: " + path
        a = np.where(a < -100, np.nan, a)
        col, row = int(round((tie[0] - AREA.e0) / 2)), int(round((AREA.n_top - tie[1]) / 2))
        r0, c0 = max(row, 0), max(col, 0)
        r1, c1 = min(row + a.shape[0], half), min(col + a.shape[1], half)
        if r1 > r0 and c1 > c0:
            mosaic[r0:r1, c0:c1] = a[r0 - row:r1 - row, c0 - col:c1 - col]
    holes = float(np.isnan(mosaic).mean())
    mosaic = c.fill_holes(mosaic)
    return cv2.resize(mosaic, (c.N, c.N), interpolation=cv2.INTER_CUBIC).astype(np.float64), holes, sorted(years)


def build():
    terrain, holes, years = load_terrain()
    elements = c.load_osm(AREA)
    ndsm, dsm_years = load_ndsm(terrain)
    stats = {}
    land, height, sources, named = c.rasterize(AREA, elements, terrain, building_default=9.0, ndsm=ndsm, stats=stats)
    trees = c.canopy(ndsm, land, height) if ndsm is not None else None
    hy, hx = np.unravel_index(terrain.argmax(), terrain.shape)
    ly, lx = np.unravel_index(terrain.argmin(), terrain.shape)
    landmarks = c.find_named(AREA, elements, ["Kursaal", "Höhematte", "Schloss", "Interlaken Ost", "Interlaken West",
                                              "Harder", "Heimwehfluh", "Victoria", "Casino", "Bahnhof"])
    landmarks["区域最高点"] = {"x": int(hx), "y": int(hy), "height_m": round(float(terrain[hy, hx]), 1)}
    landmarks["区域最低点"] = {"x": int(lx), "y": int(ly), "height_m": round(float(terrain[ly, lx]), 1)}
    meta = c.write_outputs(
        AREA, terrain, height, land,
        {"terrain_source": f"swissALTI3D 2 米 DTM（裸地，不含楼和树），测绘年份 {years}，上采样到 1 米；孔洞占比 {holes:.3f}",
         "surface_source": (f"swissSURFACE3D 0.5 米地表（含楼、树），测绘年份 {dsm_years}，2×2 取最大值落到 1 米；楼高 = 楼轮廓内缩 1 米后离地高度的 90 分位"
                            if ndsm is not None else "没下地表数据：楼高按地图标注，没标的估 9 米，没有树高"),
         "tree_height_16bit.png": "树冠离地高米 = 像素值 / 10，0 = 没树（离地 2.5 米以上、已去掉楼和桥、去掉细杆）；tree_height.r16 是同样编码的裸数据" if ndsm is not None else None,
         "building_height_check": stats or None,
         "note": "平坦的河谷底（约 560 米）夹在北坡和南面山脚之间"},
        landmarks, named, sources,
        ["地形: © swisstopo swissALTI3D（开放数据，OGD）", "地表: © swisstopo swissSURFACE3D（开放数据，OGD）",
         "楼房/道路/水系: © OpenStreetMap contributors (ODbL)"],
        elements, trees=trees)
    built = max(int((height > 0).sum()), 1)
    print(c.json.dumps({k: v for k, v in meta.items() if k not in ("named_buildings_top",)}, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    {"fetch": fetch, "fetch-dsm": fetch_dsm, "build": build}[sys.argv[1]]()
