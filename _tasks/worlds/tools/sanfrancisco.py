"""美国·旧金山金门大桥一带（普雷西迪奥 + 金门海峡 + 马林岬）3456 米见方。
用法: python -I -X utf8 sanfrancisco.py fetch|build [goldengate|presidio]
      goldengate（默认）：金门大桥居中，77% 是海，做大桥上空 boss 战
      presidio：普雷西迪奥公园 + 克里西湾 + 马里纳 + 太平洋高地，陆地为主，做搜打撤
下载 USGS 3DEP 1 米地形 + OSM，出图到 ../sanfrancisco_<窗口>/out/
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I 模式下不带脚本目录
import common as c

_fwd = c.utm(10)
WINDOWS = {
    "goldengate": ("美国 旧金山 金门大桥一带", (37.8200, -122.4780)),   # 北到马林岬、南到普雷西迪奥尖角
    "presidio": ("美国 旧金山 普雷西迪奥一带", (37.7989, -122.4662)),   # 公园森林 + 海湾边 + 老城区街区
}
WINDOW = sys.argv[2] if len(sys.argv) > 2 else "goldengate"
_title, _center = WINDOWS[WINDOW]
_e, _n = _fwd(*_center)
AREA = c.Area("sanfrancisco_" + WINDOW, _title, _fwd, int(_e) - 1728, int(_n) + 1728, _center, "UTM 10N")
EXPORT = "https://elevation.nationalmap.gov/arcgis/rest/services/3DEPElevation/ImageServer/exportImage"
SEA_LEVEL_FLAT = -3.0  # 海面以下一律压成这个高度：深海没用、还带着数据拼接的接缝


def fetch():
    e0, _ = AREA.e_range()
    n0, n1 = AREA.n_range()
    half = c.N // 2
    # 让服务器直接按 UTM 10N、1 米一格出图。整块一次请求会超时（502），所以分四块各 1728×1728
    for row in range(2):
        for col in range(2):
            be, bn = e0 + col * half, n1 - (row + 1) * half
            url = (f"{EXPORT}?bbox={be},{bn},{be + half},{bn + half}&bboxSR=32610&imageSR=32610&size={half},{half}"
                   "&format=tiff&pixelType=F32&interpolation=RSP_BilinearInterpolation&compression=LZ77&f=image")
            c.curl_file(url, os.path.join(AREA.raw, "3dep", f"dem_1m_r{row}c{col}.tif"))
    folder = os.path.join(AREA.raw, "3dep")
    size = sum(os.path.getsize(os.path.join(folder, f)) for f in os.listdir(folder))
    print(f"3DEP 1 米 DEM: {size / 1e6:.1f} MB", flush=True)
    c.fetch_osm(AREA, water_relations=False)  # 海湾的水体关系又大又没用，海面靠 DEM


def load_terrain():
    folder = os.path.join(AREA.raw, "3dep")
    whole = os.path.join(folder, "dem_1m.tif")  # 早先一次下整块的老文件（金门窗口）
    if os.path.exists(whole):
        a, _, _ = c.read_float_tiff(whole)
    else:
        half = c.N // 2
        a = np.zeros((c.N, c.N), dtype=np.float32)
        for row in range(2):
            for col in range(2):
                q, _, _ = c.read_float_tiff(os.path.join(folder, f"dem_1m_r{row}c{col}.tif"))
                assert q.shape == (half, half), f"尺寸不对: {q.shape}"
                a[row * half:(row + 1) * half, col * half:(col + 1) * half] = q
    assert a.shape == (c.N, c.N), f"尺寸不对: {a.shape}"
    bad = (a < -500) | ~np.isfinite(a)
    holes = float(bad.mean())
    a = np.where(bad, np.nan, a)
    a = c.fill_holes(a)
    return a.astype(np.float64), holes


def build():
    terrain, holes = load_terrain()
    elements = c.load_osm(AREA)
    land, height, sources, named = c.rasterize(AREA, elements, terrain, building_default=7.0)
    # 海面：地形在海平面附近且没被楼 / 路 / 桥盖住的，一律算水（OSM 没给海湾面）
    sea = (terrain <= 0.3) & ~np.isin(land, [c.BUILDING, c.ROAD, c.BRIDGE, c.RAIL])
    land[sea] = c.WATER
    terrain[sea] = SEA_LEVEL_FLAT
    hy, hx = np.unravel_index(terrain.argmax(), terrain.shape)
    landmarks = c.find_named(AREA, elements, ["Golden Gate Bridge", "Fort Point", "Crissy Field", "Battery Spencer",
                                              "Fort Baker", "Presidio", "Vista Point", "Horseshoe Bay", "Warming Hut",
                                              "Palace of Fine Arts", "Baker Beach", "Inspiration Point", "Letterman",
                                              "Main Post", "Marina Green", "Lyon Street"])
    landmarks["区域最高点"] = {"x": int(hx), "y": int(hy), "height_m": round(float(terrain[hy, hx]), 1)}
    meta = c.write_outputs(
        AREA, terrain, height, land,
        {"terrain_source": f"USGS 3DEP 1 米裸地 DEM（不含楼、树、桥面），服务器按 UTM 10N 直接出 1 米网格；空洞占比 {holes:.3f}；"
                           f"海面（高程<=0.3 米且没被楼 / 路 / 桥盖住）压平成 {SEA_LEVEL_FLAT} 米",
         "note": "金门大桥桥面和塔不在地形里，要按地图的桥线和公开资料自己立（公开资料：主跨约 1280 米、塔高约 227 米、桥面离水约 67 米，不是本数据算出的）",
         "sea_share": round(float(sea.mean()), 3)},
        landmarks, named, sources,
        ["地形: USGS 3D Elevation Program (3DEP)，美国政府公有领域数据", "楼房/道路/水系: © OpenStreetMap contributors (ODbL)"],
        elements)
    print(c.json.dumps({k: v for k, v in meta.items() if k not in ("named_buildings_top",)}, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    {"fetch": fetch, "build": build}[sys.argv[1]]()
