"""PF-56b 将四图现有烘焙数据转换成可核验的共享几何，不修改地图源或现役版本。"""

import argparse
import ast
import re
from array import array
from bisect import bisect_left
from collections import Counter
import gzip
import hashlib
import json
import math
from pathlib import Path
import runpy
import struct
import sys
from tempfile import TemporaryDirectory
import zlib

VERSION = runpy.run_path(str(Path(__file__).with_name("map_version.py")))
GAME = VERSION["GAME"]
require = VERSION["require"]
OBB = struct.Struct("<II9f")
AABB = struct.Struct("<6f")
CITY_BUILDING = struct.Struct("<fffB4HI")
FLOAT = struct.Struct("<f")
SCHEMA = 1


def canonical(value):
    # 固定结构的键序与数字写法，防止 JSON 排版变化影响几何摘要。
    return json.dumps(value, sort_keys=True, ensure_ascii=False, allow_nan=False, separators=(",", ":")).encode("utf-8")


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def f32(value):
    return FLOAT.unpack(FLOAT.pack(value))[0]


def native(code, raw):
    values = array(code)
    values.frombytes(raw)
    if sys.byteorder != "little":
        values.byteswap()
    return values


def little(values):
    if sys.byteorder != "little":
        values = array(values.typecode, values)
        values.byteswap()
    return values.tobytes()


def read_gz(path, limit, *, exact=True):
    # 所有形状表均已知字节上限，损坏源文件不得被接受为另一张合法地图。
    with gzip.open(path, "rb") as source:
        raw = source.read(limit + 1)
    require(len(raw) == limit if exact else len(raw) <= limit, f"{path.name} 解压长度异常")
    return raw


def raster(x, z, nx, nz, step):
    require(nx > 1 and nz > 1 and step > 0 and nx * nz <= 16_777_216, "栅格尺寸异常")
    return {"origin": [x, z], "dimensions": [nx, nz], "step": step, "layout": "z,x"}


class Geometry:
    def __init__(self, map_id, wrap, coverage, **geometry):
        self.header = {
            "schema": SCHEMA, "mapId": map_id, "unit": "m", "order": "little-endian",
            "wrap": wrap, "coverage": coverage, **geometry,
        }
        self.sections = {}

    def add(self, name, data, encoding, **fields):
        require(name not in self.sections, f"重复的几何段 {name}")
        self.sections[name] = (data, {"encoding": encoding, **fields})

    def encode(self):
        # 目录偏移从正文开始计，读取器可以直接抽取一层而不需要理解别图的字段。
        payload = bytearray()
        sections = {}
        for name, (raw, details) in sorted(self.sections.items()):
            sections[name] = {**details, "offset": len(payload), "bytes": len(raw)}
            payload.extend(raw)
        header = canonical({**self.header, "sections": sections})
        return struct.pack("<4sI", b"GEO1", len(header)) + header + payload


def support(geo, footprint, grid, parts, bounds):
    # 与 dk_grid.gd 共用奇数米列和每 8 米块的四个中心采样点，保留楼号以便重新核验。
    ox, oz = grid["origin"]
    nx, nz = grid["dimensions"]
    require(grid["step"] == 1 and len(footprint) == nx * nz * 2, "承重占地尺寸不符")
    labels = native("H", footprint)
    require(max(labels) < len(parts), "占地部件越界")
    width, height = nx // 2, nz // 2
    require(ox % 2 == oz % 2 == nx % 2 == nz % 2 == 0, "承重格原点或尺寸不对齐")
    columns = array("H")
    totals = Counter()
    for j in range(1, nz, 2):
        row = labels[j * nx + 1:(j + 1) * nx:2]
        columns.extend(row)
        for i, part in enumerate(row):
            if part:
                building = parts[part][3]
                require(0 < building < len(bounds), "承重列楼号越界")
                x, z = ox + i * 2 + 1, oz + j
                xmin, zmin, xmax, zmax = bounds[building]
                if xmin <= x <= xmax and zmin <= z <= zmax:
                    totals[part] += 1

    geo.add("dk_columns_2m", little(columns), "u16-part", **raster(ox + 1, oz + 1, width, height, 2))
    add_support(geo, parts, bounds, totals)
    return totals


def add_support(geo, parts, bounds, totals):
    # 稀疏瓦片和连续栅格共享整数高度层规则，避免负层截断或部件重复归属。
    layers = Counter()
    for part, (base, top, floor, building) in enumerate(parts[1:], 1):
        require(math.isfinite(base) and math.isfinite(top) and math.isfinite(floor) and
                -10_000 <= base <= top <= 10_000 and 0 < building < len(bounds), "楼部件高度或归属异常")
        if part in totals:
            for sample in range(math.ceil((base - 1) / 2), math.floor((top - 1) / 2) + 1):
                layers[building, sample // 4] += totals[part]

    geo.add("dk_support_2m", b"".join(struct.pack("<IiI", b, cy, n) for (b, cy), n in sorted(layers.items())),
            "u32-building,i32-layer,u32-voxels", cell=2, layerHeight=8, initialCut="unbounded",
            count=len(layers))


def city_terrain_2m(terrain, n, wrap):
    # 与 city_bake.dig_t2 同取偶数整米、四像素均值下取整，保留厘米偏移的无损表示。
    offset = (n - wrap) // 2
    values = native("H", terrain)
    result = array("H", (
        (values[k] + values[k - 1] + values[k - n] + values[k - n - 1]) // 4
        for j in range(offset, offset + wrap, 2)
        for k in range(j * n + offset, j * n + offset + wrap, 2)
    ))
    return little(result)


def baked_city(data):
    # 原图只给离线差异对照，构建和房间不能以这份缺少 CE、MC 和 HR 的底图声明同版。
    return _city(*VERSION["geometry_inputs"](data), effective=False)


def city_sites(geo, source):
    # 实心盒的中心、朝向和端高保留原始 float32。两个索引均可无损缩为 u16，
    # 地类和占用掩码只用 3 位，按相邻格打成一字节，减少解压后的常驻开销。
    geo.header["coverage"]["sites"] = "MCH1"
    for key in ("mc", "cu"):
        x, z, nx, nz = json.loads(source[key + "/grid"])
        boxes = source[key + "/solids"]
        starts = native("i", source[key + "/cell_start"])
        ids = native("i", source[key + "/cell_idx"])
        count = len(boxes) // 36
        require(len(boxes) == count * 36 and 0 < count <= 65536 and len(starts) == nx * nz + 1 and
                starts[0] == 0 and starts[-1] == len(ids) <= 65535 and min(ids) >= 0 and max(ids) < count and
                all(a <= b for a, b in zip(starts, starts[1:])), key + " 实心盒索引越界")
        geo.add(key + "_boxes", boxes, "f32-coast-box", count=count)
        geo.add(key + "_start", little(array("H", starts)), "u16-offset", **raster(x, z, nx, nz, 8))
        geo.add(key + "_index", little(array("H", ids)), "u16-box-index")
    for name, key, n in (("city_land", "grid_layers.bin/land", 2048), ("coast_occupied", "coast/occupied", 1024)):
        raw = source[key]
        require(len(raw) == n*n and max(raw) < 8, name + " 地类或掩码超限")
        body = bytes(a | b << 4 for a, b in zip(raw[::2], raw[1::2]))
        geo.add(name, body, "u8-cell-pair", count=len(body), side=n)


def city(data):
    return _city(*VERSION["effective_inputs"](data), effective=True)


def _city(meta, source, *, effective):
    n, period = meta["N"], meta["period"]
    half = n // 2
    bid = source["grid_layers.bin/bid"]
    terrain = source["grid_layers.bin/terrain"]
    geo = Geometry("city", period, {"destruction": "dk", "buildingId": "shibuya-bid",
                                  "staticPoints": "pending-PF-114"},
                   sourceMapVersion=VERSION["version_from_inputs"](source),
                   terrainMode="wrapped-bilinear", core=meta["core"], chunk=meta["chunk"])
    if effective:
        # 1 米像素中心用于坡面和撞楼，粗地形仍为挖地等已有独立查询保留。
        geo.header["coverage"]["cityGrid"] = "ce-mc-hr"
        # 海岸是有限地图，不能沿用烘焙中心的周期作为房间边界。
        coast = runpy.run_path(str(Path(__file__).with_name("city_coast.py")))
        coast["append"](geo, source, raster)
        city_sites(geo, source)
    geo.add("terrain_1m", terrain, "u16", **raster(-half + 0.5, -half + 0.5, n, n, 1),
            scale=0.01, bias=-50)
    geo.add("terrain_2m", city_terrain_2m(terrain, n, period), "u16",
            **raster(-period // 2, -period // 2, period // 2, period // 2, 2), scale=0.01, bias=-50)
    geo.add("footprint_1m", bid, "u16-building", **raster(-half, -half, n, n, 1))
    geo.add("static_clearance_1m", source["grid_layers.bin/clearance"], "u8-source-blue",
            **raster(-half, -half, n, n, 1))
    table = source["bldg.bin"]
    rows = list(CITY_BUILDING.iter_unpack(table[4:]))
    require(len(rows) == meta["buildings"] + 1, "涩谷楼表缺行")
    geo.add("buildings", table[4:], "f32-base,top,floor,u8-core,u16-x0,z0,x1,z1,u32-area",
            index="source-building-id", count=len(rows), bboxOrigin=[-half, -half])
    elevations = meta["props"]["elevated"]
    geo.add("elevated", b"".join(struct.pack("<7f", *row) for row in elevations),
            "f32-x0,z0,x1,z1,width,top,kind", count=len(elevations))

    dig = source["ground_dig.bin"]
    dig_header = struct.Struct("<4sIiiiIIiiIIIII")
    (_, _, step, x0, z0, side, page_points, area_half, plate, slope, building_pad, pier_radius,
     piers, extras) = dig_header.unpack_from(dig)
    offset = dig_header.size
    end = offset + side * side * 2
    geo.add("dig_lower_2m", dig[offset:end], "u16", **raster(x0 / 100, z0 / 100, side, side, step / 100),
            scale=0.01, bias=plate / 100, plateCm=plate, pagePoints=page_points, areaHalfCm=area_half,
            slopePerMille=slope, buildingPadPx=building_pad, pierRadiusCm=pier_radius)
    end_piers = end + piers * 24
    geo.add("dig_piers", dig[end:end_piers], "CGD1-pier", count=piers, stride=24)
    geo.add("dig_extra", dig[end_piers:], "CGD1-extra", count=extras, stride=12)

    # 涩谷只有标记为核心的楼接入 DK，保留完整静态楼图供碰撞和寻点查询。
    labels = native("H", bid)
    require(max(labels) < len(rows), "涩谷占地楼号越界")
    start, stop = half - 576, half + 576
    core_flags = [row[3] == 1 for row in rows]
    core_ids = little(array("H", (
        b if core_flags[b] else 0
        for j in range(start, stop) for b in labels[j * n + start:j * n + stop]
    )))
    dk_grid = raster(-576, -576, 1152, 1152, 1)
    geo.add("dk_footprint_1m", core_ids, "u16-building-and-part", **dk_grid)
    parts = [(r[0], r[1], r[2], i) for i, r in enumerate(rows)]
    bounds = [tuple(int(coord) - half for coord in r[4:8]) for r in rows]
    support(geo, core_ids, dk_grid, parts, bounds)
    return geo


def metadata(data):
    return json.loads((data / "meta.json").read_bytes())


def terrain_layers(geo, data, meta, names, float_core=False):
    layers = []
    for name in names:
        tile = meta[name]
        width = tile.get("nx", tile.get("n", tile["size"] + 1 if "size" in tile else None))
        height = tile.get("nz", width)
        floating = name == "core" and float_core
        code = "f" if floating else "H"
        scale, bias = (1, 0) if floating else (0.01, -meta["h_off"])
        layout = raster(tile["x0"], tile["z0"], width, height, tile.get("res", 1))
        raw = read_gz(data / f"{name}_h.bin.gz", width * height * (4 if floating else 2))
        if floating:
            require(all(map(math.isfinite, native(code, raw))), "浮点地形含非有限值")
        geo.add(f"terrain_{name}", raw, "f32" if floating else "u16", **layout, scale=scale, bias=bias)
        layers.append((layout, native(code, raw), scale, bias))
    return layers


def sample_terrain(layers, x, z):
    # 当前非循环图依次选核心/中场，远场以边缘夹取；旧金山桥墩在对应地形层落脚。
    for index, (layout, heights, scale, bias) in enumerate(layers):
        x0, z0 = layout["origin"]
        nx, nz = layout["dimensions"]
        u, v = (x - x0) / layout["step"], (z - z0) / layout["step"]
        if index + 1 == len(layers):
            u = min(max(u, 0), nx - 1.001)
            v = min(max(v, 0), nz - 1.001)
        elif not (0 <= u < nx - 1 and 0 <= v < nz - 1):
            continue
        i, j = int(u), int(v)
        k = j * nx + i
        a = heights[k] + (heights[k + 1] - heights[k]) * (u - i)
        b = heights[k + nx] + (heights[k + nx + 1] - heights[k + nx]) * (u - i)
        return (a + (b - a) * (v - j)) * scale + bias
    raise ValueError("没有匹配的地形层")


def new_york(data):
    meta = metadata(data)
    geo = Geometry("nyc", 0, {"destruction": "dk", "buildingId": "nyc-dk",
                             "otherSolids": "static-box-index"},
                   terrainMode="core-far-sea", sea=meta["sea"],
                   frame={key: meta["frame"][key] for key in ("S", "D", "O", "N")})
    layers = terrain_layers(geo, data, meta, ("core", "far"))
    x, _, z = meta["spawn"]
    geo.header.update(spawn=[x, max(sample_terrain(layers, x, z), meta["sea"]) + 0.05, z], spawnYaw=math.pi)
    desc = meta["dk"]
    x0, z0, w, h, p, b = (desc[key] for key in ("x0", "z0", "w", "h", "parts", "blds"))
    grid = raster(x0, z0, w, h, 1)
    require(0 < b <= p <= 65535, "纽约 DK 楼部件数量异常")
    np, nb = p + 1, b + 1
    raw = read_gz(data / "dk.bin.gz", 24 + w * h * 2 + np * 20 + nb * 20)
    require(struct.unpack_from("<6i", raw) == (x0, z0, w, h, p, b), "纽约 DK 头与元数据不符")
    end = 24 + w * h * 2
    footprint = raw[24:end]
    # 样式是客户端渲染数据，楼部件区间和所属楼号才用于权威承重。
    bases, tops, floors = (native("f", raw[end + i * np * 4:end + (i + 1) * np * 4]) for i in range(3))
    owners = native("i", raw[end + 16 * np:end + 20 * np])
    parts = list(zip(bases, tops, floors, owners))
    end += 20 * np
    bounds = list(struct.iter_unpack("<4i", raw[end:end + 16 * nb]))
    building_tops = native("f", raw[end + 16 * nb:])
    require(all(map(math.isfinite, building_tops)), "纽约楼顶含非有限值")
    geo.add("footprint_1m", footprint, "u16-part", **grid)
    geo.add("parts", b"".join(struct.pack("<3fi", *part) for part in parts),
            "f32-base,top,floor,i32-building", count=np, index="source-part-id")
    geo.add("buildings", b"".join(struct.pack("<4if", *box, top) for box, top in zip(bounds, building_tops)),
            "i32-x0,z0,x1,z1,f32-top", count=nb, index="source-building-id")
    support(geo, footprint, grid, parts, bounds)
    static = read_gz(data / "boxes.bin.gz", 24 * 1024 * 1024, exact=False)
    count, nx, nz, sx, sz, step = struct.unpack_from("<IIIfff", static)
    require(count == meta["boxes"] and count > 0 and nx > 0 and nz > 0 and nx * nz <= 1_048_576 and
            math.isfinite(sx) and math.isfinite(sz) and math.isfinite(step) and step > 0, "纽约静态盒头异常")
    end_boxes = 24 + count * AABB.size
    start_ids = end_boxes + (nx * nz + 1) * 4
    require(start_ids <= len(static) and (len(static) - start_ids) % 4 == 0, "纽约静态索引长度不符")
    boxes = static[24:end_boxes]
    static_footprint = bytearray()
    for box_id, (lo_x, lo_z, hi_x, hi_z, lo_y, hi_y) in enumerate(AABB.iter_unpack(boxes)):
        require(all(map(math.isfinite, (lo_x, lo_z, hi_x, hi_z, lo_y, hi_y))) and
                lo_x <= hi_x and lo_z <= hi_z and lo_y <= hi_y, "纽约静态盒边界异常")
        # 非 DK 区域没有源楼号，保留每个朝轴碰撞盒的 1 米投影格和原静态盒索引。
        x0, z0 = math.ceil(lo_x - 0.5), math.ceil(lo_z - 0.5)
        x1, z1 = math.floor(hi_x - 0.5), math.floor(hi_z - 0.5)
        if x0 <= x1 and z0 <= z1:
            static_footprint.extend(struct.pack("<I4i", box_id, x0, z0, x1, z1))
    indexes = native("i", static[end_boxes:start_ids])
    ids = native("i", static[start_ids:])
    require(indexes[0] == 0 and indexes[-1] == len(ids) and
            all(a <= c for a, c in zip(indexes, indexes[1:])) and
            all(0 <= i < count for i in ids), "纽约静态索引越界")
    links = read_gz(data / "box_part.bin.gz", count * 4)
    require(all(-b <= link <= p for link in native("i", links)), "纽约静态盒的 DK 引用越界")
    geo.add("static_boxes", boxes, "f32-x0,z0,x1,z1,y0,y1", count=count, index="source-box-index")
    geo.add("static_footprint_1m", bytes(static_footprint), "u32-box-index,i32-x0,z0,x1,z1",
            count=len(static_footprint) // 20, maxInclusive=True, step=1, sampleOffset=0.5)
    geo.add("static_box_dk", links, "i32", positive="part-id", negative="negative-building-id", zero="static")
    geo.add("static_cell_offsets", static[end_boxes:start_ids], "i32-offset", origin=[sx, sz],
            dimensions=[nx, nz], step=step, layout="z,x")
    geo.add("static_cell_box_ids", static[start_ids:], "i32-box-index")
    return geo


def obb(kind, index, center, half, axis, y0, y1a, y1b=None):
    # SfData 按单精度存储中心、半径、朝向与标高；桥柱选点也读取这些值。
    angle = math.atan2(axis[1], axis[0])
    values = (*center, *half, math.cos(angle), math.sin(angle), y0, y1a, y1a if y1b is None else y1b)
    require(all(map(math.isfinite, values)) and min(half) > 0 and min(values[-2:]) >= y0,
            "旧金山实心盒的坐标、尺寸或高度异常")
    return (kind, index, *(f32(v) for v in values))


def sf_buildings(rows):
    for index, row in enumerate(rows, 1):
        base, top = row["base"] - 2, row["base"] + row["h"]
        if "parts" in row:
            for x0, z0, x1, z1 in row["parts"]:
                yield obb(1, index, ((x0 + x1) / 2, (z0 + z1) / 2),
                          ((x1 - x0) / 2, (z1 - z0) / 2), (1, 0), base, top)
        else:
            yield obb(1, index, (row["x"], row["z"]), (row["w"] / 2, row["d"] / 2),
                      (math.cos(row["a"]), math.sin(row["a"])), base, top)


def row_spans(box):
    # 逐行求两条局部轴约束的交集，让市区的旋转/多部件楼都拥有 1 米占地查询索引。
    _, building, x, z, hx, hz, co, si, *_ = box
    norm = co * co + si * si
    reach_x = (abs(co) * hx + abs(si) * hz) / norm
    reach_z = (abs(si) * hx + abs(co) * hz) / norm
    require(max(reach_x, reach_z) < 10_000, "旧金山占地范围异常")
    for zi in range(math.ceil(z - reach_z - 0.5), math.floor(z + reach_z - 0.5) + 1):
        low, high = -reach_x, reach_x
        dz = zi + 0.5 - z
        for a, b, half in ((co, dz * si, hx), (-si, dz * co, hz)):
            if abs(a) < 1.0e-9:
                if abs(b) > half:
                    low, high = 1, 0
                    break
            else:
                x0, x1 = (-half - b) / a, (half - b) / a
                low, high = max(low, min(x0, x1)), min(high, max(x0, x1))
        first, last = math.ceil(x + low - 0.5), math.floor(x + high - 0.5)
        if low <= high and first <= last:
            yield building, zi, first, last - first + 1


def box_top(box, x, z, below):
    _, _, cx, cz, hx, hz, co, si, floor, a, b = box
    if floor < below:
        dx, dz = x - cx, z - cz
        along = dx * co + dz * si
        if abs(along) <= hx and abs(-dx * si + dz * co) <= hz:
            return a + (b - a) * (along / hx * 0.5 + 0.5)
    return -math.inf


def offset(center, axis, distance):
    return tuple(f32(c + f32(a * distance)) for c, a in zip(center, axis))


class BridgeLine:
    def __init__(self, rows):
        require(2 <= len(rows) <= 10_000, "旧金山桥中心线点数异常")
        self.points = [(f32(x), f32(z), f32(y)) for x, z, y, _kind in rows]
        require(all(math.isfinite(v) for p in self.points for v in p), "桥中心线含非有限值")
        self.distances = [0.]
        distance = 0.
        for a, b in zip(self.points, self.points[1:]):
            squares = [f32(f32(x - y) ** 2) for x, y in zip(a, b)]
            distance += f32(math.sqrt(f32(f32(squares[0] + squares[2]) + squares[1])))
            self.distances.append(f32(distance))
        require(distance > 0, "旧金山桥中心线无有效长度")

    def nearest(self, center):
        def distance(i):
            x, z, _ = self.points[i]
            dx, dz = f32(x - center[0]), f32(z - center[1])
            return f32(f32(dx * dx) + f32(dz * dz))

        index = min(range(len(self.points)), key=distance)
        return self.distances[index]

    def at(self, distance):
        distance = min(max(distance, 0), self.distances[-1])
        i = min(max(bisect_left(self.distances, distance), 1), len(self.points) - 1)
        a, b = self.points[i - 1:i + 1]
        fraction = f32((distance - self.distances[i - 1]) / max(self.distances[i] - self.distances[i - 1], 0.001))
        center = tuple(f32(u + f32(f32(v - u) * fraction)) for u, v in zip(a, b))
        dx, dz = f32(b[0] - a[0]), f32(b[1] - a[1])
        planar = f32(math.sqrt(f32(f32(dx * dx) + f32(dz * dz))))
        require(planar > 0, "桥中心线重复点覆盖了桥墩或出生点")
        return center, (f32(dx / planar), f32(dz / planar))


def bridge_profile():
    # 桥面加宽与战损边界在客户端脚本里，直接取原常量，避免手抄一份旧断面。
    # 只读数字字面量。改成计算式时必须同步更新转换器，不能按无洞原桥悄悄导出。
    source = GAME / "scripts/sfgate"

    def literal(file, key):
        text = (source / file).read_text("utf-8")
        values = re.findall(r"^const " + key + r" := (.*)$", text, re.M)
        require(len(values) == 1, f"旧金山桥缺少唯一常量 {key}")
        value = values[0]
        if value.strip() == "[":
            start = text.index("const " + key + " := [")
            value = text[text.index("[", start):text.index("\n]", start) + 2]
        try:
            return ast.literal_eval(value)
        except (ValueError, SyntaxError) as exc:
            raise ValueError(f"桥体常量格式已改变 {key}") from exc

    widen = literal("sf_bridge.gd", "WIDEN")
    holes = literal("sf_wreck.gd", "HOLES")
    gap = literal("sf_wreck.gd", "STRUT_GAP")
    require(math.isfinite(widen) and 0 <= widen < 100 and len(gap) == 2 and gap[0] < gap[1]
            and all(map(math.isfinite, gap)) and 0 < len(holes) <= 1024, "旧金山桥体断面异常")
    for row in holes:
        require(len(row) == 4 and all(map(math.isfinite, row)) and 0 <= row[0] < row[1] and row[2] < row[3],
                "旧金山桥面缺口异常")
    return widen, holes, gap


def deck_strips(line, width, depth, holes):
    # 和 SfBridge._deck_seg 一样先按弧长分段再横切，带缺口的短段只有 6 厘米接缝。
    index = 0
    for i, (a, b) in enumerate(zip(line.points, line.points[1:])):
        dx, dz = f32(b[0] - a[0]), f32(b[1] - a[1])
        length = f32(math.sqrt(f32(f32(dx * dx) + f32(dz * dz))))
        if length < 0.01:
            continue
        axis = (f32(dx / length), f32(dz / length))
        cross = (-axis[1], axis[0])
        lo, hi = line.distances[i:i+2]
        active = [h for h in holes if h[0] < hi and h[1] > lo]
        cuts = sorted([lo, hi] + [s for h in active for s in h[:2] if lo + .01 < s < hi - .01])

        def point(s):
            t = f32((s - lo) / (hi - lo))
            return tuple(f32(u + f32(f32(v - u) * t)) for u, v in zip(a, b))

        for s0, s1 in zip(cuts, cuts[1:]):
            if s1 - s0 < .01:
                continue
            spans = [(-width, width)]
            for start, end, left, right in active:
                if start < (s0 + s1) / 2 < end:
                    spans = [(u, v) for x, y in spans for u, v in ((x, min(y, left)), (max(x, right), y))
                             if v - u > .05]
            p, q = point(s0), point(s1)
            x, z = f32(q[0] - p[0]), f32(q[1] - p[1])
            half = f32(math.sqrt(f32(f32(x*x) + f32(z*z)))) / 2 + (.3 if len(cuts) == 2 else .06)
            center = f32((p[0] + q[0]) / 2), f32((p[1] + q[1]) / 2)
            for u, v in spans:
                index += 1
                yield obb(2, index, offset(center, cross, (u + v) / 2), (half, (v - u) / 2), axis,
                          min(p[2], q[2]) - depth, p[2], q[2])


def bridge_towers(desc, ground, axis, right):
    # 按 sf_bridge.gd 的碰撞盒顺序转换塔墩、塔腿、压顶、横梁与锚碇，滤去只画的装饰。
    gap, top, deck, depth = (desc[key] for key in ("cable_gap", "tower_h", "deck_tower", "truss_d"))
    gap /= 2
    for name in ("tower_n", "tower_s"):
        center = tuple(map(f32, desc[name]))
        y = ground(*center)
        pier_top = max(y, 0) + 8
        yield center, (26, gap + 12), axis, min(y, -3) - 2, pier_top
        for side in (-1, 1):
            leg = offset(center, right, side * gap)
            for a, b, hx, hz in ((pier_top, deck + 8, 8.4, 5.4), (deck + 8, 136, 7.6, 4.9),
                                 (136, 178, 6.8, 4.4), (178, top - 6, 6, 3.9),
                                 (top - 6, top + 1.2, 6, 3.9)):
                yield leg, (hx, hz), axis, a, b
        beam = deck - depth - 2
        for a, b, hx in ((top - 20, top - 6, 4.2), (168, 176, 3.4), (128, 135, 3.4),
                         (deck + 34, deck + 41, 3.4), (beam - 4, beam, 2.6)):
            # 南塔最低横梁已断，洞内不可留下隐形墙。
            inner = gap - 4
            if name == "tower_s" and a == deck + 34:
                left, right_edge = desc["strut_gap"]
                require(-inner < left < right_edge < inner, "南塔断口超出横梁")
                for u, v in ((-inner, left), (right_edge, inner)):
                    yield offset(center, right, (u + v) / 2), ((v - u) / 2, hx), right, a, b
            else:
                yield center, (inner, hx), right, a, b


def bridge_anchors(desc, ground, axis, right):
    gap, top, depth = desc["cable_gap"] / 2, desc["deck_anchor"] + 8, desc["truss_d"]
    for name in ("anchor_n", "anchor_s"):
        center = tuple(map(f32, desc[name]))
        for side in (-1, 1):
            # 南锚碇西侧只剩下半截，底座同时随桥面加宽。
            high = 7.6 if name == "anchor_s" and side == 1 else 18
            yield offset(center, right, side * (gap + 1.5)), (7, 4), axis, top - 9, top + high
        yield center, (22, 24 + desc["widen"] / 2), axis, min(ground(*center), 0) - 6, top - 9 - depth - 0.5


def sf_bridge(desc, ground, buildings):
    line = BridgeLine(desc["deck"])
    axis = tuple(map(f32, desc["axis"]))
    right = (-axis[1], axis[0])
    widen, holes, gap = bridge_profile()
    desc = {**desc, "cable_gap": desc["cable_gap"] + widen, "strut_gap": gap, "widen": widen}
    half_width, depth = (desc["deck_w"] + widen) / 2, desc["truss_d"]
    boxes = list(deck_strips(line, half_width, depth, holes))
    for kind, source in ((3, bridge_towers), (4, bridge_anchors)):
        boxes.extend(obb(kind, i, *shape) for i, shape in enumerate(source(desc, ground, axis, right), 1))
    # 引桥两脚都避让已经存在的实心盒（包括 Fort Point）；钢拱只有美术且不产生碰撞盒。
    north, south = (line.nearest(tuple(map(f32, desc[key]))) for key in ("anchor_n", "anchor_s"))
    emitted = 0
    for anchor, step in ((north, -40), (south, 40)):
        distance = anchor + step
        end = 20 if step < 0 else line.distances[-1] - 20
        while (distance - end) * step < 0:
            (x, z, y), direction = line.at(distance)
            cross = (-direction[1], direction[0])
            feet = [offset((x, z), cross, side * (half_width - 2)) for side in (-1, 1)]
            heights = [max(ground(*pt), -1) for pt in feet]
            low = y - depth
            if low - max(heights) > 4 and all(
                not any(box_top(box, *pt, low - 1) > height + 1 for box in pool)
                for pt, height in zip(feet, heights) for pool in (buildings, boxes)
            ):
                for pt, height in zip(feet, heights):
                    emitted += 1
                    boxes.append(obb(5, emitted, pt, (1.6, 1.6), direction, height - 1, low))
            distance += step
    (x, z, y), direction = line.at(south + 40)
    return boxes, [x, f32(y + 0.05), z], math.atan2(*direction)


def dk_tables(geo, parts, bounds, tops):
    # 沿用纽约的记录宽度与编号语义，额外区分静态碰撞盒和可拆部件。
    require(len(bounds) == len(tops) and all(map(math.isfinite, tops)), "楼顶数据异常")
    geo.add("dk_parts", b"".join(struct.pack("<3fi", *p) for p in parts),
            "f32-base,top,floor,i32-building", count=len(parts), index="source-part-id")
    geo.add("dk_buildings", b"".join(struct.pack("<4if", *box, top) for box, top in zip(bounds, tops)),
            "i32-x0,z0,x1,z1,f32-top", count=len(bounds), index="source-building-id")


def sf_dk(geo, data, rows):
    # 旧金山的 4226 × 5792 外框含大片海面。沿用 64 米非空块池，不能展开为一整张超限栅格。
    raw = read_gz(data / "dk.bin.gz", 36 * 1024 * 1024, exact=False)
    ox, oz, w, h, p, b, count, reserved = struct.unpack_from("<8i", raw)
    require(0 < b == len(rows) and b <= p <= 65535 and 0 < count <= 4096 and not reserved
            and 0 < w <= 65536 and 0 < h <= 65536, "旧金山 DK 头与楼表不符")
    p += 1
    b += 1
    end = 32 + 4 * count
    start = end + count * 8192
    require(len(raw) == start + p * 28 + b * 20, "旧金山 DK 长度异常")
    keys = native("i", raw[32:end])
    require(all(0 <= k and (k >> 16) * 64 < h and (k & 65535) * 64 < w for k in keys)
            and all(a < z for a, z in zip(keys, keys[1:])), "旧金山瓦片索引无效")
    pool = raw[end:start]
    # 檐口颜色与材质种类不参与版本。部件高度、归属、楼号和承重列必须逐一核对。
    base, top, floor, owner = [native(code, raw[start+i*p*4:start+(i+1)*p*4]) for i, code in enumerate("fffi")]
    parts = list(zip(base, top, floor, owner))
    lat = native("i", raw[start + p*24:start + p*28])
    bounds = list(struct.iter_unpack("<4i", raw[start + p*28:-b*4]))
    tops = native("f", raw[-b*4:])
    require(owner[0] == 0 and all(0 < owner[i] <= owner[i-1] + 1 and owner[i] >= owner[i-1]
                                   for i in range(1, p)) and owner[-1] == b - 1, "旧金山楼号顺序异常")
    for i, row in enumerate(rows, 1):
        x0, z0, x1, z1 = bounds[i]
        require(ox <= x0 <= x1 < ox+w and oz <= z0 <= z1 < oz+h and
                tops[i] == f32(row["base"] + row["h"]), "旧金山 DK 与原建筑边界或高度不符")
        # 同数量的旧楼表也可能发生位移，按原脚本的轴对齐包围矩形检查朝向和坐标。
        if "parts" in row:
            rects = row["parts"]
            left, right = min(r[0] for r in rects), max(r[2] for r in rects)
            north, south = min(r[1] for r in rects), max(r[3] for r in rects)
        else:
            c, s = abs(math.cos(row["a"])), abs(math.sin(row["a"]))
            ex, ez = (row["w"]*c + row["d"]*s)/2, (row["w"]*s + row["d"]*c)/2
            left, right = row["x"] - ex, row["x"] + ex
            north, south = row["z"] - ez, row["z"] + ez
        require(math.floor(left) <= x0 <= x1 < math.ceil(right) and math.floor(north) <= z0 <= z1 < math.ceil(south),
                "旧金山建筑坐标与 DK 占地不符")
    for i in range(1, p):
        require(base[i] == f32(rows[owner[i]-1]["base"] - 2) and top[i] <= tops[owner[i]] and floor[i] > 0,
                "旧金山部件与原楼高度不符")
    labels = native("H", pool)
    require(max(labels) < p, "旧金山部件号越界")
    # 奇数世界米列随原点奇偶改变，不能假设每个瓦片都从局部 (1,1) 开始。
    dx, dz = (1 - ox) & 1, (1 - oz) & 1
    columns = array("H")
    for tile, key in enumerate(keys):
        x0, z0 = ox + (key & 65535) * 64, oz + (key >> 16) * 64
        for j in range(dz, 64, 2):
            pos = tile * 4096 + j * 64
            row = labels[pos+dx:pos+64:2]
            columns.extend(row)
            for i, part in enumerate(row):
                if part:
                    a, c, d, e = bounds[owner[part]]
                    require(a <= x0 + 2*i + dx <= d and c <= z0 + j <= e, "旧金山承重列超出楼界")
    totals = Counter(columns)
    require(lat[0] == 0 and all(totals[i] == lat[i] for i in range(1, p)), "旧金山承重列与源表不符")
    geo.add("dk_tile_keys", raw[32:end], "i32", count=count, tileMeters=64,
            worldOrigin=[ox, oz], worldDimensions=[w, h], key="z<<16|x")
    for name, width, step, buf, shift in (("dk_footprint_1m", 64, 1, pool, [0, 0]),
                                          ("dk_columns_2m", 32, 2, little(columns), [dx, dz])):
        geo.add(name, buf, "u16-part", **raster(0, 0, width, count * width, step),
                tileKeys="dk_tile_keys", tileRows=width, worldOffset=shift)
    dk_tables(geo, parts, bounds, tops)
    add_support(geo, parts, bounds, totals)


# 原始盒记录与共享几何的两个区段完全同构，避免客户端读入后再做一次三角函数换算。
SF_HEADER = struct.Struct("<4sII3fd")
SF_COLLISION = "collision.bin.gz"


def sf_collision_bytes(data):
    # 仅烘焙时切桥面和避让引桥柱。服务端打包和游戏加载均读取成品，不能偷偷补建。
    meta = metadata(data)
    layers = terrain_layers(Geometry("sfgate", 0, {}), data, meta, ("core", "mid", "far"), float_core=True)
    buildings = list(sf_buildings(meta["buildings"]))
    bridge, spawn, yaw = sf_bridge(meta["bridge"], lambda x, z: sample_terrain(layers, x, z), buildings)
    raw = SF_HEADER.pack(b"SFC1", len(buildings), len(bridge), *spawn, yaw)
    raw += b"".join(OBB.pack(*box) for box in buildings + bridge)
    # 时间戳和系统标识不参与内容版本，同一份源图在独立输出目录应产生相同的字节。
    packed = bytearray(gzip.compress(raw + hashlib.sha256(raw).digest(), compresslevel=9, mtime=0))
    packed[9] = 255
    return bytes(packed)


def read_sf_collision(data, building_count):
    raw = read_gz(data / SF_COLLISION, 4 * 1024 * 1024, exact=False)
    require(len(raw) >= SF_HEADER.size + 32 and hashlib.sha256(raw[:-32]).digest() == raw[-32:],
            "旧金山碰撞表摘要不符")
    magic, nb, ns, x, y, z, yaw = SF_HEADER.unpack_from(raw)
    require(magic == b"SFC1" and nb >= building_count > 0 and ns > 0
            and len(raw) == SF_HEADER.size + (nb + ns) * OBB.size + 32
            and all(map(math.isfinite, (x, y, z, yaw))), "旧金山碰撞表头异常")
    rows = list(OBB.iter_unpack(raw[SF_HEADER.size:-32]))
    last_kind = 1
    last_id = 0
    for i, (kind, index, cx, cz, hx, hz, c, s, bottom, a, b) in enumerate(rows):
        # 楼体拆段可共用一个楼号；桥面、塔、锚碇、引桥柱各自从 1 编号。
        if i < nb:
            valid = kind == 1 and 0 < index <= building_count and last_id <= index <= last_id + 1
        else:
            valid = 2 <= kind <= 5 and kind >= last_kind and index == (last_id + 1 if kind == last_kind else 1)
        require(valid and all(map(math.isfinite, rows[i][2:])) and 0 < hx <= 4096 and 0 < hz <= 4096
                and abs(c*c + s*s - 1) < 1e-5 and bottom <= min(a, b), "旧金山碰撞盒数据异常")
        last_kind, last_id = kind, index
    require(rows[nb-1][1] == building_count, "旧金山碰撞楼号不完整")
    return rows[:nb], rows[nb:], [x, y, z], yaw


def san_francisco(data):
    meta = metadata(data)
    geo = Geometry("sfgate", 0, {"destruction": "dk", "buildingId": "baked-building-order",
                                "bridge": "derived-from-current-client-geometry"},
                   terrainMode="core-mid-far-sea", sea=meta["sea"])
    terrain_layers(geo, data, meta, ("core", "mid", "far"), float_core=True)
    # 城市 DK 已随地图提供，缺失时必须失败，不能静默退回静态楼。
    sf_dk(geo, data, meta["buildings"])
    # 复用进图时的固定碰撞，避免两套公式随地图修改分叉。
    buildings, bridge, spawn, yaw = read_sf_collision(data, len(meta["buildings"]))
    lines = [row for box in buildings for row in row_spans(box)]
    geo.header.update(spawn=spawn, spawnYaw=yaw)
    geo.add("footprint_1m", b"".join(struct.pack("<IiiI", *row) for row in lines),
            "u32-building,i32-z,i32-x0,u32-length", count=len(lines), step=1, sampleOffset=0.5)
    encoding = "u32-kind,index,f32-cx,cz,hx,hz,cos,sin,bottom,top-a,top-b"
    geo.add("buildings", b"".join(OBB.pack(*box) for box in buildings), encoding,
            buildings=len(meta["buildings"]), count=len(buildings))
    geo.add("bridge", b"".join(OBB.pack(*box) for box in bridge), encoding, count=len(bridge),
            kinds={"2": "deck", "3": "tower", "4": "anchor", "5": "approach-pier"},
            parts=dict(Counter(str(box[0]) for box in bridge)))
    return geo


def tokyo_dk(geo, data, meta):
    # 东京塔脚本先读全城部件，再覆盖首领场的整米矩形。第二张膨胀图只供着色器，不能拿来判承重。
    raw = read_gz(data / "dk_city.bin.gz", 16 * 1024 * 1024, exact=False)
    magic, ox, oz, w, h, n, r, version = struct.unpack_from("<4s7i", raw)
    ring = meta["boss"]["ring"]
    core = meta["core"]
    require(magic == b"TDK3" and version == 2 and 0 < r == len(ring) <= 60 and 0 < n <= 65535-r and
            (ox, oz, w, h) == (core["x0"], core["z0"], core["size"], core["size"])
            and len(raw) == 32 + w*h*4 + n*36, "东京 DK 头、环形楼数量或长度不符")
    grid = raster(ox, oz, w, h, 1)
    labels = native("H", raw[32:32+w*h*2])
    require(all(part == 0 or r < part <= r+n for part in labels), "东京城区占地部件号越界")
    parts = [(0, 0, 0, 0)]
    bounds = [(0, 0, 0, 0)] * (n+r+1)
    tops = [0.] * len(bounds)
    bids = array("i", [0])
    seen = set()
    for i, row in enumerate(ring, 1):
        # 源脚本对环楼高度与边界采用 Godot roundf，恰好半米时远离零。
        def meter(key):
            v = f32(row[key])
            return math.floor(v + .5) if v >= 0 else math.ceil(v - .5)
        x0, z0, x1, z1 = map(meter, ("x0", "z0", "x1", "z1"))
        bid = row["bid"]
        require(0 < bid <= 65535 and bid not in seen and ox <= x0 < x1 <= ox+w and oz <= z0 < z1 <= oz+h,
                "东京环形楼编号或范围异常")
        seen.add(bid)
        bids.append(bid)
        tops[i] = meter("top")
        parts.append((meter("base") - 1, tops[i], 4, i))
        bounds[i] = (x0, z0, x1-1, z1-1)
        for z in range(z0, z1):
            at = (z - oz) * w + x0 - ox
            require(not any(labels[at:at+x1-x0]), "东京环形楼覆盖城区部件或互相重叠")
            labels[at:at+x1-x0] = array("H", [i]) * (x1-x0)
    # 同一烘焙楼号的连续档共用首个部件号作为 DK 楼号，不可按网格原编号直接索引。
    previous, owner = 0, 0
    expected = {}
    rows = struct.iter_unpack("<ff7i", raw[32+w*h*4:])
    for part, (base, top, style, bid, lat, x0, z0, x1, z1) in enumerate(rows, r+1):
        rect = x0, z0, x1, z1
        require(math.isfinite(base) and math.isfinite(top) and 0 < bid <= 65535 and
                ox <= x0 <= x1 < ox+w and oz <= z0 <= z1 < oz+h, "东京城区部件范围异常")
        if bid != previous:
            require(bid not in seen, "东京烘焙楼号重复或部件不连续")
            seen.add(bid)
            owner, previous = part, bid
            bounds[owner] = rect
        require(bounds[owner] == rect, "东京同楼部件范围不一致")
        bids.append(bid)
        tops[owner] = max(tops[owner], top)
        parts.append((math.floor(base), top, 6 if 6 <= style <= 8 else 4, owner))
        expected[part] = lat
    geo.header["coverage"].update(destruction="dk", buildingId="tokyo-dk-first-part")
    geo.add("dk_source_ids", little(bids), "i32", count=len(bids), index="source-part-id", ringCount=r)
    footprint = little(labels)
    geo.add("dk_footprint_1m", footprint, "u16-part", **grid)
    totals = support(geo, footprint, grid, parts, bounds)
    require(all(totals[i] == lat for i, lat in expected.items()), "东京承重列与源表不符")
    dk_tables(geo, parts, bounds, tops)


def tokyo(data, *, include_dk=False):
    meta = metadata(data)
    tower = meta["tower"]
    keys = ("x", "z", "y0", "ang", "height", "main_deck", "top_deck", "arch_top",
            "base_half", "main_deck_half", "top_deck_half")
    geo = Geometry("tokyo_tower", 0, {"destruction": "none", "buildingId": "unavailable",
                                     "footprint": "stable-collision-cell-index"},
                   terrainMode="core-far", spawnYaw=meta["spawn_yaw"],
                   tower={key: tower[key] for key in keys})
    layers = terrain_layers(geo, data, meta, ("core", "far"))
    x, _, z = meta["spawn"]
    geo.header["spawn"] = [x, sample_terrain(layers, x, z) + 0.05, z]
    core = meta["core"]
    n = core["size"]
    one = n * n * 2
    raw = read_gz(data / "coll.bin.gz", 3 * one)
    grid = raster(core["x0"], core["z0"], n, n, 1)
    solid, bottom, top = raw[:one], raw[one:2 * one], raw[2 * one:]
    # 烘焙表的实心柱与架空板可重叠，一个格号不足以推导楼归属或承重。
    require(all((a == b == 0) or (0 < a <= b) for a, b in zip(native("H", bottom), native("H", top))),
            "东京铁塔架空板的上下界不符")
    for name, layer in (("footprint_1m", solid), ("slab_bottom_1m", bottom), ("slab_top_1m", top)):
        geo.add(name, layer, "u16-height", **grid, scale=0.01, bias=-meta["h_off"], missing=0)
    # 包身份先验，点表生成也需要这里的完整几何；正式导出再验两者共同决定的版本。
    if include_dk:
        VERSION["check_tower"](data)
        tokyo_dk(geo, data, meta)
    return geo


def export_files(sources, *, verify_city=True):
    city_geo = city(sources["city"])
    if verify_city:
        VERSION["export"](sources["city"], VERSION["SERVER"], check=True)
    geos = (city_geo, new_york(sources["nyc"]), san_francisco(sources["sfgate"]),
            tokyo(sources["tokyo_tower"], include_dk=True))
    # 复用编码时算好的摘要，避免为整包复核再次编码整张东京地形。
    files, entries = encode_maps(geos)
    VERSION["check_tower"](sources["tokyo_tower"], next(e["rawSha256"] for e in entries if e["mapId"] == "tokyo_tower"))
    return files, entries


def encode_maps(geos):
    # 单图发布和多图对照必须共用逐字节相同的编码与版本算法。
    files = {}
    entries = []
    for geo in geos:
        name = geo.header["mapId"]
        raw = geo.encode()
        digest = sha(raw)
        compressed = bytearray(gzip.compress(raw, compresslevel=6, mtime=0))
        # gzip 的 OS 字节随 Python/zlib 构建变化，移除这项与几何无关的机器信息。
        compressed[9] = 255
        packed = bytes(compressed)
        filename = f"{name}.geo.gz"
        files[filename] = packed
        entry = {"mapId": name, "wrap": geo.header["wrap"], "geometryVersion": digest[:16],
                 "rawSha256": digest, "rawBytes": len(raw), "sha256": sha(packed),
                 "bytes": len(packed), "file": filename, "coverage": geo.header["coverage"]}
        if "sourceMapVersion" in geo.header:
            entry["mapVersion"] = geo.header["sourceMapVersion"]
        entries.append(entry)
    files["geometry_manifest.json"] = (json.dumps({"schema": SCHEMA, "maps": entries}, ensure_ascii=False,
                                                  allow_nan=False, indent=2, sort_keys=True)
                                       .replace("\n", "\r\n") + "\r\n").encode("utf-8")
    return files, entries


def output_files(out, files, *, check=False):
    if check or out.exists():
        require(out.is_dir() and {p.name for p in out.iterdir()} == set(files),
                f"{out} 缺文件或含无关文件，使用独立的新目录")
        for name, expected in files.items():
            path = out / name
            require(path.is_file() and not path.is_symlink() and path.read_bytes() == expected,
                    f"{name} 与共享几何重新转换结果不一致")
        return
    # 四图都验证完，再在同一盘一次性移入目录；失败或已有其他输出时不覆写。
    require(out.parent.is_dir(), f"输出父目录不存在 {out.parent}")
    with TemporaryDirectory(prefix="pf56b-", dir=out.parent) as work:
        staged = Path(work) / "shared"
        staged.mkdir()
        for name, raw in files.items():
            (staged / name).write_bytes(raw)
        require(not out.exists(), f"输出目录已出现 {out}")
        staged.rename(out)


def source_paths():
    return {"city": VERSION["DATA"], "tokyo_tower": GAME / "content/map_tokyo_tower/data",
            "nyc": GAME / "content/map_nyc/data", "sfgate": GAME / "content/map_sfgate/data"}


def export_sf_collision(data, *, check=False):
    # 地图作者合入新楼表后可单独更新碰撞，不能为此清空同目录的点表、道具和破坏数据。
    packed = sf_collision_bytes(data)
    target = data / SF_COLLISION
    if check:
        require(read_gz(target, 4 * 1024 * 1024, exact=False) == gzip.decompress(packed),
                "旧金山碰撞表与源数据不符，请重新导出")
    else:
        # 校验完才原子替换单个产物，保留之前可用的版本直到写入成功。
        with TemporaryDirectory(dir=data.parent) as tmp:
            output = Path(tmp) / SF_COLLISION
            output.write_bytes(packed)
            read_sf_collision(output.parent, len(metadata(data)["buildings"]))
            output.replace(target)
    print(f"PF-56g {target.name} digest={gzip.decompress(packed)[-32:].hex()}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, help="本次独立的输出目录。已存在时只读比对")
    parser.add_argument("--check", action="store_true", help="只读。如传 --out，逐文件比对现有结果")
    parser.add_argument("--sf-collision", action="store_true", help="仅从现有旧金山数据重导碰撞表，配合 --check 时只核对")
    args = parser.parse_args()
    if args.sf_collision and args.out is not None:
        parser.error("--sf-collision 是单表操作，不接受四图输出目录 --out")
    # 测试与命令行统一选取各图真实入口的同一份数据，缺包即失败。
    sources = source_paths()
    try:
        if args.sf_collision:
            export_sf_collision(sources["sfgate"], check=args.check)
            return
        files, entries = export_files(sources)
        if args.out is not None:
            output_files(args.out.resolve(), files, check=args.check)
        for entry in entries:
            print(f"PF-56b {entry['mapId']} wrap={entry['wrap']} geometryVersion={entry['geometryVersion']} "
                  f"bytes={entry['bytes']} sha256={entry['sha256']}")
    except (ValueError, OSError, KeyError, TypeError, OverflowError, struct.error, EOFError, zlib.error) as exc:
        parser.exit(1, f"PF-56b 失败 {exc}\n")


if __name__ == "__main__":
    main()
