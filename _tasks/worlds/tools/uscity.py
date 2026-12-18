"""美国城市 3456 米见方：地形用 USGS 3DEP 1 米，楼高用市政府官方数据，OSM 只补市政没有的楼。
用法: python -I -X utf8 uscity.py fetch|build nyc|dc
      nyc：纽约曼哈顿中城（帝国大厦、时代广场、洛克菲勒、中央车站、克莱斯勒、哈德逊园区、联合国、熨斗大厦，北到中央公园南缘）
      dc ：华盛顿白宫与国家广场（白宫、华盛顿纪念碑、林肯纪念堂、潮汐湖、杰斐逊纪念堂；国会大厦在东边界外一点）
出图到 ../newyork_midtown/out/ 和 ../washington_mall/out/
"""
import base64
import json
import os
import struct
import sys
import urllib.parse
import zlib

import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I 模式下不带脚本目录
import common as c

WINDOWS = {
    "nyc": {"key": "newyork_midtown", "title": "美国 纽约 曼哈顿中城", "center": (40.7540, -73.9840),
            "names": ["Empire State Building", "Chrysler Building", "30 Rockefeller Plaza", "Times Square", "Grand Central Terminal",
                      "Bryant Park", "One Vanderbilt", "United Nations Headquarters", "Hudson Yards", "Flatiron Building",
                      "Madison Square Garden", "Central Park Tower", "Bank of America Tower", "Vessel",
                      "Jacob K. Javits Convention Center", "432 Park Avenue", "Queensboro Bridge"]},
    "dc": {"key": "washington_mall", "title": "美国 华盛顿 白宫与国家广场", "center": (38.8930, -77.0310),
           "names": ["White House", "Washington Monument", "Lincoln Memorial", "United States Department of the Treasury",
                     "Eisenhower Executive Office Building", "Thomas Jefferson Memorial", "Lincoln Memorial Reflecting Pool",
                     "Tidal Basin", "World War II Memorial", "The Ellipse", "Lafayette Square", "Vietnam Veterans Memorial",
                     "National Museum of American History", "National Museum of Natural History", "Smithsonian Institution Building",
                     "Federal Triangle", "Arlington Memorial Bridge", "Kennedy Center"]},
}
WHICH = sys.argv[2] if len(sys.argv) > 2 else "nyc"
CFG = WINDOWS[WHICH]
_fwd = c.utm(18)  # 纽约、华盛顿都在 UTM 18 带
_e, _n = _fwd(*CFG["center"])
AREA = c.Area(CFG["key"], CFG["title"], _fwd, int(_e) - 1728, int(_n) + 1728, CFG["center"], "UTM 18N")
EPSG = 32618
SEA_LEVEL_FLAT = -3.0
# 白宫一带激光点被特勤局抹掉，市政三维没有；主楼按公开资料（南立面约 70 英尺）
PUBLIC_HEIGHTS = {"White House": 21.3}
FT = 0.3048

NYC_API = "https://data.cityofnewyork.us/resource/5zhs-2jue.geojson"
DC_BASE = "https://maps2.dcgis.dc.gov/DCGIS/rest/services/DCGIS_DATA/Facility_and_Structure/MapServer"


def city_dir():
    return os.path.join(AREA.raw, "city")


def fetch_nyc():
    path = os.path.join(city_dir(), "nyc_buildings.geojson")
    if os.path.exists(path):
        return
    s, w, n, e = AREA.bbox(20)
    q = {"$select": "the_geom,name,bin,height_roof,ground_elevation,construction_year,last_status_type",
         "$where": f"within_box(the_geom,{n:.6f},{w:.6f},{s:.6f},{e:.6f})", "$limit": "50000"}
    os.makedirs(city_dir(), exist_ok=True)
    c.curl_file(NYC_API + "?" + urllib.parse.urlencode(q), path)


def arcgis_pages(layer, params, path):
    """ArcGIS 查询每页最多 1000 条，翻页取完存一个 JSON 列表。"""
    if os.path.exists(path):
        return
    s, w, n, e = AREA.bbox(20)
    out, offset = [], 0
    while True:
        q = {"geometry": f"{w},{s},{e},{n}", "geometryType": "esriGeometryEnvelope", "inSR": "4326",
             "spatialRel": "esriSpatialRelIntersects", "where": "1=1", "outSR": "4326",
             "resultOffset": str(offset), "resultRecordCount": "1000", "orderByFields": "OBJECTID", **params}
        doc = json.loads(c.curl(f"{DC_BASE}/{layer}/query?" + urllib.parse.urlencode(q)))
        if "error" in doc:
            raise SystemExit(f"DC 图层 {layer} 出错: {doc['error']}")
        feats = doc.get("features", [])
        out += feats
        offset += len(feats)
        if not feats or not (doc.get("exceededTransferLimit") or doc.get("properties", {}).get("exceededTransferLimit")):
            break
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f)
    print(f"DC 图层 {layer}: {len(out)} 条", flush=True)


def fetch_dc():
    # 图层 2「Buildings - 3D」：激光点建的三维楼（多面体，二进制），带地面 / 屋顶海拔。
    # 直接按 UTM 18N 出坐标，拆三角面画进 1 米网格，屋顶起伏也保留下来。
    arcgis_pages(2, {"outFields": "GIS_ID,MIN_Z,MAX_Z,MEDIAN_Z", "returnGeometry": "true", "outSR": str(EPSG), "f": "json"},
                 os.path.join(city_dir(), "dc_3d.json"))


def paint_multipatch(blob, out):
    """esri 二进制多面体（外面一层是 12 字节头 + zlib，里面是 shapefile 的 MultiPatch 记录）→ 每个三角面按顶点最高海拔 − 楼最低点海拔，取最大画进 out。返回画的三角面数。
    楼的高度不用属性里的 MIN_Z：实测它比 3DEP 地面平均低 15 米（基准不一样），几何里的最低点和 3DEP 地面只差 0.3 米。"""
    raw = zlib.decompress(blob[blob.index(b"\x78\xda"):])
    nparts, npts = struct.unpack_from("<2i", raw, 36)
    parts = list(struct.unpack_from(f"<{nparts}i", raw, 44))
    types = struct.unpack_from(f"<{nparts}i", raw, 44 + 4 * nparts)
    off = 44 + 8 * nparts
    xy = np.frombuffer(raw, dtype="<f8", count=npts * 2, offset=off).reshape(npts, 2)
    z = np.frombuffer(raw, dtype="<f8", count=npts, offset=off + 16 * npts + 16)
    px = np.stack([xy[:, 0] - AREA.e0, AREA.n_top - xy[:, 1]], 1)
    hz = z - z.min()
    tris = []
    for k in range(nparts):
        a, b = parts[k], parts[k + 1] if k + 1 < nparts else npts
        idx = list(range(a, b))
        t = types[k]
        if t == 6:  # 三角面列表
            tris += [idx[i:i + 3] for i in range(0, len(idx) - 2, 3)]
        elif t == 0:  # 三角带
            tris += [idx[i:i + 3] for i in range(len(idx) - 2)]
        elif t == 1:  # 扇
            tris += [[idx[0], idx[i], idx[i + 1]] for i in range(1, len(idx) - 1)]
        elif len(idx) > 2:  # 环：整片当一个面
            tris.append(idx)
    if not tris:
        return 0
    x0 = max(int(px[:, 0].min()), 0); x1 = min(int(px[:, 0].max()) + 2, c.N)
    y0 = max(int(px[:, 1].min()), 0); y1 = min(int(px[:, 1].max()) + 2, c.N)
    if x1 <= x0 or y1 <= y0:
        return 0
    local = np.zeros((y1 - y0, x1 - x0), dtype=np.float32)
    shift = np.array([x0, y0])
    for t in sorted(tris, key=lambda t: hz[t].max()):  # 低的先画、高的后盖 = 取最大
        h = float(hz[t].max())
        if h <= 1.0:
            continue
        pts = np.round((px[t] - shift) * 4).astype(np.int32)  # 1/4 像素精度
        cv2.fillPoly(local, [pts], h, lineType=cv2.LINE_8, shift=2)
    view = out[y0:y1, x0:x1]
    np.maximum(view, local, out=view)
    return len(tris)


def fetch():
    c.fetch_3dep(AREA, EPSG)
    (fetch_nyc if WHICH == "nyc" else fetch_dc)()
    size = sum(os.path.getsize(os.path.join(city_dir(), f)) for f in os.listdir(city_dir()))
    print(f"市政楼数据: {size / 1e6:.1f} MB", flush=True)
    c.fetch_osm(AREA, water_relations=False)  # 大河的水体关系又大又没用，水面靠 DEM + OSM 小水面


def rings_of(geom):
    if not geom:
        return []
    if geom["type"] == "Polygon":
        return [geom["coordinates"]]
    if geom["type"] == "MultiPolygon":
        return list(geom["coordinates"])
    return []


def city_heights():
    """返回 (市政楼高图, 统计)"""
    city = np.zeros((c.N, c.N), dtype=np.float32)
    polys, stats = [], {}
    if WHICH == "nyc":
        with open(os.path.join(city_dir(), "nyc_buildings.geojson"), encoding="utf-8") as f:
            feats = json.load(f)["features"]
        skipped = 0
        for ft in feats:
            p = ft["properties"]
            h = float(p.get("height_roof") or 0) * FT
            if h <= 1.0 or (p.get("last_status_type") or "").lower().startswith("demol"):
                skipped += 1
                continue
            polys += [(r, h) for r in rings_of(ft["geometry"])]
        stats = {"来源": "NYC Open Data「BUILDING」5zhs-2jue 的 height_roof（屋顶高，英尺换米；不含尖顶天线）",
                 "条目": len(feats), "没高度或已拆": skipped}
    else:
        with open(os.path.join(city_dir(), "dc_3d.json"), encoding="utf-8") as f:
            feats = json.load(f)
        drawn = tris = 0
        for ft in feats:
            a, g = ft["attributes"], ft.get("geometry") or {}
            if a.get("MIN_Z") is None or "binaryPatches" not in g:
                continue
            n = paint_multipatch(base64.b64decode(g["binaryPatches"]), city)
            if n:
                drawn += 1
                tris += n
        stats = {"来源": "DC GIS「Buildings - 3D」(图层 2)：激光点建的三维楼，三角面按顶点海拔减楼最低点海拔画进网格（保留坡顶 / 塔楼起伏）",
                 "三维楼条目": len(feats), "画上的楼": drawn, "三角面": tris,
                 "注意": "白宫一带的激光点按特勤局要求抹掉了，那里的楼没有市政三维，用 OSM 标注 / 估算补"}
        stats["楼高分位_50_90_99_最大"] = None
        hs = city[city > 0]
        if hs.size:
            stats["楼高分位_50_90_99_最大"] = [round(float(np.percentile(hs, q)), 1) for q in (50, 90, 99)] + [round(float(hs.max()), 1)]
        return city, stats
    stats["画上的面"] = c.stamp_polygons(AREA, polys, city)
    hs = city[city > 0]
    if hs.size:
        stats["楼高分位_50_90_99_最大"] = [round(float(np.percentile(hs, q)), 1) for q in (50, 90, 99)] + [round(float(hs.max()), 1)]
    return city, stats


def find_exact(elements, names):
    rs = c.Rasterizer(AREA)
    best = {}
    for el in elements:
        name = el.get("tags", {}).get("name", "")
        if name not in names:
            continue
        geom = el.get("geometry") or [p for m in el.get("members", []) for p in (m.get("geometry") or [])]
        pts = rs.points(geom)
        if not pts:
            continue
        pts = np.array(pts)
        size = float(np.ptp(pts[:, 0]) + np.ptp(pts[:, 1]))  # 同名多个（节点 / 轮廓 / 关系）取范围最大的
        cx, cy = pts.mean(axis=0)
        if 0 <= cx < c.N and 0 <= cy < c.N and size >= best.get(name, (-1,))[0]:
            best[name] = (size, {"osm_name": name, "x": int(cx), "y": int(cy)})
    return {k: v[1] for k, v in best.items()}


def build():
    terrain, holes = c.load_3dep(AREA)
    elements = c.load_osm(AREA)
    city, cstats = city_heights()
    # OSM 楼先拿市政高度量一遍（ndsm 参数就是「每栋取轮廓内 90 分位」），市政没覆盖的才用标注 / 估算
    land, osm_h, sources, named = c.rasterize(AREA, elements, terrain, building_default=12.0, ndsm=city)
    height = np.where(city > 0, city, osm_h).astype(np.float32)
    # 方尖碑 / 塔这类 OSM 只当 man_made 记的（华盛顿纪念碑）：按标注高度立起来
    rs = c.Rasterizer(AREA)
    towers = []
    for el in elements:
        t = el.get("tags", {})
        h = c.number(t.get("height", ""))
        if t.get("man_made") in ("obelisk", "tower", "monument") or t.get("historic") == "monument":
            poly = h and rs.polygon_of(el)
            m = poly and rs.mask_of(poly)
            if m:
                where, mask = m
                height[where][mask] = np.maximum(height[where][mask], h)
                towers.append({"name": t.get("name"), "height_m": h})
    for el in elements:
        t = el.get("tags", {})
        h = PUBLIC_HEIGHTS.get(t.get("name")) if "building" in t else None
        poly = h and rs.polygon_of(el)
        m = poly and rs.mask_of(poly)
        if m:
            where, mask = m
            height[where][mask] = np.maximum(height[where][mask], h)
            towers.append({"name": t.get("name"), "height_m": h, "来源": "公开资料"})
    land[(height > 0) & (land != c.BRIDGE)] = c.BUILDING
    sea = (terrain <= 0.3) & ~np.isin(land, [c.BUILDING, c.ROAD, c.BRIDGE, c.RAIL])
    land[sea] = c.WATER
    terrain[sea] = SEA_LEVEL_FLAT

    landmarks = c.find_named(AREA, elements, CFG["names"])
    landmarks.update(find_exact(elements, CFG["names"]))  # 名字一模一样的优先（不然 White House 会认成 White House Tennis Court）
    for v in landmarks.values():
        x, y = v["x"], v["y"]
        v["height_m"] = round(float(height[max(y - 15, 0):y + 16, max(x - 15, 0):x + 16].max()), 1)
    hy, hx = np.unravel_index(height.argmax(), height.shape)
    landmarks["最高的楼"] = {"x": int(hx), "y": int(hy), "height_m": round(float(height[hy, hx]), 1)}
    built = max(int((height > 0).sum()), 1)
    attribution = ["地形: USGS 3D Elevation Program (3DEP)，美国政府公有领域数据",
                   "楼房/道路/水系: © OpenStreetMap contributors (ODbL)"]
    attribution.insert(1, "楼高: NYC Open Data（City of New York）" if WHICH == "nyc"
                       else "楼高: Open Data DC / DC GIS（CC BY 4.0）")
    meta = c.write_outputs(
        AREA, terrain, height, land,
        {"terrain_source": f"USGS 3DEP 1 米裸地 DEM，服务器按 UTM 18N 直接出 1 米网格；空洞占比 {holes:.3f}；"
                           f"水面（高程<=0.3 米且没被楼 / 路 / 桥盖住）压平成 {SEA_LEVEL_FLAT} 米",
         "city_buildings": cstats,
         "building_area_share": {"市政实测": round(float((city > 0).sum()) / built, 3),
                                 "只有 OSM（标注或估算）": round(float(((city == 0) & (height > 0)).sum()) / built, 3)},
         "osm_towers": towers,
         "sea_share": round(float(sea.mean()), 3)},
        landmarks, named, sources, attribution, elements)
    print(json.dumps({k: v for k, v in meta.items() if k not in ("named_buildings_top",)}, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    {"fetch": fetch, "build": build}[sys.argv[1]]()
