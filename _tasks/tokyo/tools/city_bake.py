"""涩谷关卡烘焙：把 shibuya/raw（地形 / PLATEAU 实测楼 / OSM）烘成游戏直接读的数据，写到 content/map_shibuya/data/，使运行时只在进涩谷时加载。
用法: python -I -X utf8 city_bake.py        （自己设 AREA=shibuya）

坐标：世界原点 = 区域中心（涩谷全向十字路口），x 向东、z 向南、1 米 = 1 单位；y = 海拔 - 路口海拔。
像素 (i, j) 覆盖世界 [i-1024, i-1023] × [j-1024, j-1023]（i 向东、j 向南）。
核心 ±CORE 米可破坏（楼按 8 米见方的块切开），外圈只当远景。

输出（全是小端）：
  grid_layers.bin   CSG2：分别压缩地形 u16、楼号 u16、地面 RGBA8 和地类 R8
  ground_mesh.bin   CTG1：两种精度的共享索引、逐块压缩的地面顶点与法线
  bldg.bin      楼表（见 write_buildings）
  mesh.bin.gz   楼体网格（见 write_mesh）
  meta.json     出生点 / 道具摆点 / 高架 / 地标 / 出处，保留全量供旧包回退和探针
  meta_props_compact.json  PF-89b：烘焙漆可用时先读的元数据，省掉标线数组
  road_paint.bin  CRP1：路面漆矢量贴图（PF-52b，见 write_road_paint）
  ground_dig.bin  CGD1：地面爆破底板、下限场 M、桥墩表（PF-72，见 write_ground_dig；meta.json 加 ground_dig 字段）
  ../artifacts/pf72/server_map/ground_t2.bin  CGT1：服务端地图包的 2 米地形格（PF-72 交 PF-56，不进客户端包）
只重烘地面爆破数据：python -I -X utf8 city_bake.py --bake-dig ../../../content/map_shibuya/data
"""
import gzip
import hashlib
import json
import math
import os
import struct
import sys
import zlib


from array import array
from pathlib import Path

PROJ = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
# 运行时文件归同一个内容包；只切默认输出，局部重烘仍可显式指定旧包作为输入。
OUT = os.path.join(PROJ, "content", "map_shibuya", "data")
GRID_HEADER = struct.Struct("<4s4I")
FLOAT32 = struct.Struct("<f")
GROUND_TILE = 128


def gzip_bytes(raw, level=6):
    # 固定时间戳及原文件名，主控可逐字节比较两轮产物。
    return gzip.compress(raw, compresslevel=level, mtime=0)


def little_endian(values):
    if sys.byteorder != "little":
        values.byteswap()
    return values.tobytes()


def ground_topology(side):
    """沿用原网格的绕序和裙边次序；每档索引全城共用。"""
    stride = side + 1
    indices = array("i")
    edges = []
    for j in range(side):
        for i in range(side):
            a = i + j * stride
            indices.extend((a, a + 1, a + stride, a + 1, a + stride + 1, a + stride))
    base = stride * stride
    for i in range(side):
        for a, b in ((i, i + 1), (side * stride + i + 1, side * stride + i),
                     ((i + 1) * stride, i * stride), (i * stride + side, (i + 1) * stride + side)):
            edges.extend((a, b))
            indices.extend((a, base, b, b, base, base + 1))
            base += 2
    return little_endian(indices), edges


def height_sampler(terrain, n, period):
    """从玩法实际读的厘米高程还原双线性插值，避免使用量化前的高程造成接缝。"""
    samples = array("H")
    samples.frombytes(terrain)
    if sys.byteorder != "little":
        samples.byteswap()
    half = n // 2

    def height(x, z):
        if period > 0:
            x = (x + period * 0.5) % period - period * 0.5
            z = (z + period * 0.5) % period - period * 0.5
        fx, fz = x + half - 0.5, z + half - 0.5
        i, j = min(max(math.floor(fx), 0), n - 2), min(max(math.floor(fz), 0), n - 2)
        ax, az = min(max(fx - i, 0.0), 1.0), min(max(fz - j, 0.0), 1.0)
        k = j * n + i
        lo = samples[k] + (samples[k + 1] - samples[k]) * ax
        hi = samples[k + n] + (samples[k + n + 1] - samples[k + n]) * ax
        return (lo + (hi - lo) * az - 5000.0) * 0.01

    return height


def f32(value):
    return FLOAT32.unpack(FLOAT32.pack(value))[0]


def ground_geometry(height, x0, z0, step, edges):
    # 保留单精度顶点后再减裙边的舍入顺序，与 Godot Vector3 一致。
    pos, nrm = array("f"), array("f")
    half = GROUND_TILE // 2
    for dz in range(0, GROUND_TILE + 1, step):
        for dx in range(0, GROUND_TILE + 1, step):
            x, z = x0 + dx, z0 + dz
            pos.extend((dx - half, height(x, z), dz - half))
            # Vector3::normalized() 以单精度乘、加、开方，按同一顺序舍入。
            hx = f32(height(x - 1, z) - height(x + 1, z))
            hz = f32(height(x, z - 1) - height(x, z + 1))
            length = f32(math.sqrt(f32(f32(f32(hx * hx) + 4.0) + f32(hz * hz))))
            nrm.extend((hx / length, 2.0 / length, hz / length))
    for vertex in edges:
        i = vertex * 3
        pos.extend((pos[i], pos[i + 1] - 1.5, pos[i + 2]))
        nrm.extend(nrm[i:i + 3])
    return gzip_bytes(little_endian(pos) + little_endian(nrm), level=9)


def write_loading_data(out, terrain, buildings, ground, n, period):
    out = Path(out)
    span = period * 0.5 if period > 0 else n // 2
    if not float(span).is_integer() or len(terrain) != n * n * 2 or len(buildings) != n * n * 2 or len(ground) != n * n * 4:
        raise ValueError("栅格长度或地面范围与元数据不符")
    # R8 是原 RGBA8→R8 取出的红通道，保持两张纹理原有的采样格式。
    layers = [gzip_bytes(layer) for layer in (terrain, buildings, ground, ground[::4])]
    height = height_sampler(terrain, n, period)
    indices, edges = zip(*(ground_topology(GROUND_TILE // step) for step in (2, 8)))
    tiles = []
    for x in range(-int(span), int(span), GROUND_TILE):
        for z in range(-int(span), int(span), GROUND_TILE):
            if abs(x + GROUND_TILE * 0.5) < 640.0 and abs(z + GROUND_TILE * 0.5) < 640.0:
                tiles.append(ground_geometry(height, x, z, 2, edges[0]))
            tiles.append(ground_geometry(height, x, z, 8, edges[1]))
    out.mkdir(parents=True, exist_ok=True)
    (out / "grid_layers.bin").write_bytes(GRID_HEADER.pack(b"CSG2", *(len(layer) for layer in layers)) + b"".join(layers))
    with (out / "ground_mesh.bin").open("wb") as stream:
        stream.write(struct.pack("<4sI", b"CTG1", len(tiles)))
        # 共享拓扑也独立压缩，减少包体而无需为每块再生成索引。
        for block in [*(gzip_bytes(idx, level=9) for idx in indices), *tiles]:
            stream.write(struct.pack("<I", len(block)))
            stream.write(block)
    print(f"分层栅格 {sum(map(len, layers)) + GRID_HEADER.size} 字节，地面 {len(tiles)} 块 / {(out / 'ground_mesh.bin').stat().st_size} 字节")


def rebake_loading(source, out):
    # 缺少原始地图采集数据时，从认可包重烘加载数据，楼号、道具和地表字节可以直接与旧包核对。
    meta = json.loads((source / "meta.json").read_text(encoding="utf-8"))
    n = int(meta["N"])
    v2 = source / "grid_layers.bin"
    if v2.is_file():
        packed = v2.read_bytes()
        magic, *sizes = GRID_HEADER.unpack_from(packed)
        if magic != b"CSG2" or GRID_HEADER.size + sum(sizes) != len(packed):
            raise ValueError("分层栅格头不符")
        offset = GRID_HEADER.size
        layers = []
        for size in sizes[:3]:
            layers.append(gzip.decompress(packed[offset:offset + size]))
            offset += size
    else:
        legacy = source / "grid.bin.gz"
        if not legacy.is_file():
            legacy = source / "grid.bin.gz.bak"
        old = gzip.decompress(legacy.read_bytes())
        nn = n * n
        layers = [old[:nn * 2], old[nn * 2:nn * 4], old[nn * 4:]]
    write_loading_data(out, *layers, n, float(meta.get("period", 0.0)))
    write_road_paint(out, meta["props"], n, float(meta.get("period", 0.0)))


# ---------- PF-52b 路面漆（斑马线 stripes + 车道线 dashes）烘进地面着色器 ----------
# 为什么不是光栅贴图：车道线只有 0.15 米宽，按 8 像素/米（0.125 米）光栅化、只存有漆的 2–8 米小块，
# 实测全城仍要 4400–8700 万像素（44–87 MB R8），Web 档放不下；4 像素/米又盖不住 0.15 米的线。
# 所以烘成「矢量贴图」：全城按 PAINT_CELL 米切格，每格在索引图里记「从第几项起、有几项」，
# 数据图每项一个 RGBAH 像素 = 一条漆（中心相对格心 x / z、长轴方向 × (尺寸类型 + 1)）；
# 地面着色器取本格的几条漆按矩形逐像素求覆盖率，近看边缘照样锐利、远看按像素足迹做盒式过滤不闪。
PAINT_HEADER = struct.Struct("<4sIIfIfIIIII")
PAINT_CELL = 4.0          # 格边长（米）：4 米时全城 2.3 MB 显存、单格最多 18 条；2 米 6.4 MB；8 米单格最多 29 条
PAINT_MARGIN = 0.5        # 格外 0.5 米内的漆也记进本格：着色器把像素足迹封顶 1 米，盒式过滤不会在格边断开
PAINT_DATA_W = 1024       # 数据图宽（像素）；高按项数取整
PAINT_TYPES = 8           # 着色器里放得下的尺寸类型数（4 个 vec4，每个装两类）
PAINT_KINDS = ("stripes", "dashes")


def paint_marks(props):
    """道具表 → [(中心 x, 中心 z, 长轴 ux, uz, 半长 hx, 半宽 hz)]，口径同 city_props._build_markings：
    PlaneMesh 1×1，Basis(UP, e[3]) 再 scaled_local(e[5], 1, e[4])，即局部 x 轴尺寸 e[5]、局部 z 轴尺寸 e[4]。"""
    marks = []
    for kind in PAINT_KINDS:
        for e in props.get(kind, []):
            a = float(e[3])
            # Godot 绕 +Y 转 a：局部 x → (cos a, 0, -sin a)，局部 z → (sin a, 0, cos a)
            marks.append((float(e[0]), float(e[2]), math.cos(a), -math.sin(a), float(e[5]) * 0.5, float(e[4]) * 0.5))
    return marks


def write_road_paint(out, props, n, period):
    out = Path(out)
    span = period * 0.5 if period > 0 else float(n // 2)
    grid = int(round(span * 2.0 / PAINT_CELL))
    if abs(grid * PAINT_CELL - span * 2.0) > 1e-6:
        raise ValueError("路面漆格子数不是整数")
    marks = paint_marks(props)
    types = []
    cells = [[] for _ in range(grid * grid)]

    def wrap(v):
        return (v + span) % (span * 2.0) - span if period > 0 else v

    reach = PAINT_CELL * 0.5 + PAINT_MARGIN
    for cx, cz, ux, uz, hx, hz in marks:
        key = (hx, hz)
        if key not in types:
            types.append(key)
        t = types.index(key)
        vx, vz = -uz, ux
        ex = abs(ux) * hx + abs(vx) * hz
        ez = abs(uz) * hx + abs(vz) * hz
        i0 = math.floor((cx - ex - PAINT_MARGIN + span) / PAINT_CELL)
        i1 = math.floor((cx + ex + PAINT_MARGIN + span) / PAINT_CELL)
        j0 = math.floor((cz - ez - PAINT_MARGIN + span) / PAINT_CELL)
        j1 = math.floor((cz + ez + PAINT_MARGIN + span) / PAINT_CELL)
        for j in range(j0, j1 + 1):
            if period <= 0 and not 0 <= j < grid:
                continue
            for i in range(i0, i1 + 1):
                if period <= 0 and not 0 <= i < grid:
                    continue
                # 分离轴：格子（四周各放宽 PAINT_MARGIN）和漆的矩形在世界 x / z 与漆的两条轴上都重叠才记
                dx = wrap(cx - (-span + (i + 0.5) * PAINT_CELL))
                dz = wrap(cz - (-span + (j + 0.5) * PAINT_CELL))
                if abs(dx) > reach + ex or abs(dz) > reach + ez:
                    continue
                if abs(dx * ux + dz * uz) > hx + reach * (abs(ux) + abs(uz)):
                    continue
                if abs(dx * vx + dz * vz) > hz + reach * (abs(vx) + abs(vz)):
                    continue
                cells[(j % grid) * grid + (i % grid)].append((dx, dz, ux * (t + 1), uz * (t + 1)))
    if len(types) > PAINT_TYPES:
        raise ValueError("路面漆尺寸类型 %d 种，着色器最多 %d 种" % (len(types), PAINT_TYPES))
    index = bytearray(grid * grid * 4)
    entries = []
    max_count = 0
    for k, row in enumerate(cells):
        if not row:
            continue
        if len(row) > 255 or len(entries) >= 1 << 24:
            raise ValueError("路面漆单格超过 255 条或总项数超过 2^24")
        start = len(entries)
        index[k * 4:k * 4 + 4] = bytes((start & 255, (start >> 8) & 255, start >> 16, len(row)))
        entries.extend(row)
        max_count = max(max_count, len(row))
    data_h = max(1, -(-len(entries) // PAINT_DATA_W))
    flat = [v for entry in entries for v in entry]
    flat.extend([0.0] * ((PAINT_DATA_W * data_h - len(entries)) * 4))
    # 半精度（RGBAH，小端）：格内坐标最大约 ±7 米，误差 ≤ 2 毫米；struct 的 'e' 按就近偶数舍入，结果逐字节可复现
    data = struct.pack("<%de" % len(flat), *flat)
    blobs = [gzip_bytes(bytes(index), level=9), gzip_bytes(data, level=9)]
    header = PAINT_HEADER.pack(b"CRP1", len(props.get("stripes", [])), len(props.get("dashes", [])), PAINT_CELL, grid,
                               span, PAINT_DATA_W, data_h, len(entries), max_count, len(types))
    sizes = b"".join(struct.pack("<ff", hx, hz) for hx, hz in types)
    out.mkdir(parents=True, exist_ok=True)
    (out / "road_paint.bin").write_bytes(header + sizes + struct.pack("<II", *map(len, blobs)) + b"".join(blobs))
    print("路面漆 %d 条 → %d 格 / %d 项（单格最多 %d，%d 种尺寸），索引 %d² RGBA8 + 数据 %d×%d RGBAH = %d 字节显存，文件 %d 字节" % (
        len(marks), sum(1 for row in cells if row), len(entries), max_count, len(types), grid, PAINT_DATA_W, data_h,
        len(index) + len(data), (out / "road_paint.bin").stat().st_size))


def bake_paint(source, out):
    # 只重烘路面漆：读包里现成的 meta.json，其余文件不动。
    meta = json.loads((source / "meta.json").read_text(encoding="utf-8"))
    write_road_paint(out, meta["props"], int(meta["N"]), float(meta.get("period", 0.0)))


# ---------- PF-72 地面爆破 G1：底板、桥墩表、下限场 M → ground_dig.bin（CGD1）；服务端 2 m 地形格 → ground_t2.bin（CGT1） ----------
# 口径见 docs/性能优化/涩谷地面爆破方案.md §3.2（T、M、底板、不可挖区、分页）与 §8（用户 2026-12-10 确认的取值）。
# 规则数据由服务端和客户端共用，坑形以服务端计算为准；这里全部用整数（厘米）算，任何语言照同一定义能逐位复现。
# 只用标准库：没有原始测绘数据时也能从现成包（meta.json + grid_layers.bin）重烘（--bake-dig）。
DIG_OUT = OUT  # 默认与元数据一起进内容包，--dig-out 仍可单独指定验证目录。
DIG_SERVER_OUT = os.path.join(os.path.dirname(PROJ), "artifacts", "pf72", "server_map")   # 服务端地图包交接（PF-56 前先放这里，不进客户端包）
DIG_FILE = "ground_dig.bin"
DIG_T2_FILE = "ground_t2.bin"
DIG_VERSION = 1
DIG_LAT_CM = 200            # 格点间距（dig.lat_cm）
DIG_SIDE = 512              # 核心 ±512 米 → 每边 512 个格点，x = -512 + 2i
DIG_ORIGIN_CM = -51200      # 格点 (0, 0) 的世界坐标
DIG_PAGE_PTS = 32           # 每页 32 × 32 格点 = 64 米（dig.page_pts）
DIG_AREA_HALF_CM = 50400    # 可挖范围 |x|, |z| < 504 米（dig.area_half_cm）
DIG_PLATE_DEPTH_CM = 1000   # 底板 = 周期内最低地面再往下 10 米
DIG_PLATE_STEP_CM = 50      # 按 0.5 米向下取整
DIG_SLOPE_PM = 2000         # 不可挖区边缘坡度 S = 2.0（千分比，§8 第 5 条）
DIG_BLDG_PAD_PX = 2         # 楼占地（bid ≠ 0）外扩 2 米：离楼像素切比雪夫距离 < 2 米的格点不可挖
DIG_PIER_R_CM = 300         # 桥墩中心 3 米内不可挖
DIG_EXTRA_SUBWAY = 1        # 预留不可挖圆的类别：地铁口（OSM railway=subway_entrance，4 米圆）
DIG_SUBWAY_R_CM = 400
DIG_HEADER = struct.Struct("<4sIiiiIIiiIIIIIIIII")
DIG_PIER = struct.Struct("<iiiihhHBb")
DIG_EXTRA = struct.Struct("<iiHH")
DIG_T2_HEADER = struct.Struct("<4sIiiiIII")


def _u16_samples(raw):
    samples = array("H")
    samples.frombytes(raw)
    if sys.byteorder != "little":
        samples.byteswap()
    return samples


def dig_lattice_t(terr, n, x_cm, z_cm):
    """§3.2 的 T：偶数整米格点四周 4 个 1 米像素的 terr 之和整除 4，再减 5000（厘米）。
    整米坐标上 height() 的双线性权重恰好各 0.5，所以 T = floor(height × 100)，误差 < 1 厘米（最大 0.75）。"""
    i = x_cm // 100 + n // 2 - 1
    k = (z_cm // 100 + n // 2 - 1) * n + i
    return (terr[k] + terr[k + 1] + terr[k + n] + terr[k + n + 1]) // 4 - 5000


def dig_plate_cm(terr, n, period):
    """底板：周期内（[-period/2, period/2)²，不循环时全图）最低地面 − 10 米，按 0.5 米向下取整。"""
    half = n // 2
    lo, hi = (half - int(period) // 2, half + int(period) // 2) if period > 0 else (0, n)
    low = min(min(terr[j * n + lo:j * n + hi]) for j in range(lo, hi)) - 5000
    return (low - DIG_PLATE_DEPTH_CM) // DIG_PLATE_STEP_CM * DIG_PLATE_STEP_CM


def dig_piers(elevated, height):
    """桥墩表：与运行时 city_world_scene._build_elevated 同一算法（每段从 6 米起每 22 米一处，桥面底离地 > 2 米才立，
    宽于 10 米的出一对）。Godot 的 Vector2 是单精度，这里按单精度逐步舍入（双精度算再舍入到单精度，对 + − × ÷ √ 与单精度直接算相同），
    标量 top / th / gy 与 GDScript 一样是双精度。结果烘进包，运行时和服务端读表，不要再照抄这段算法（多边形方案 §5.1）。
    每项：(中心 x, z, 墩底, 墩顶 厘米, 走向单位向量 × 10000, 段号, 类别, 左右)"""
    out = []
    for si, s in enumerate(elevated):
        ax, az, bx, bz = (f32(float(v)) for v in s[:4])
        hw = float(s[4]) * 0.5
        top = float(s[5])
        kind = int(s[6])
        th = 1.6 if kind != 3 else 0.8
        ex, ez = f32(bx - ax), f32(bz - az)
        ln = f32(math.sqrt(f32(f32(ex * ex) + f32(ez * ez))))
        if ln < 0.5:
            continue
        dx, dz = f32(ex / ln), f32(ez / ln)
        sx, sz = -dz, dx
        off = f32(hw - 1.4)
        t = 6.0
        while t < ln:
            px, pz = f32(ax + f32(dx * t)), f32(az + f32(dz * t))
            gy = height(px, pz)
            if top - th - gy > 2.0:
                for side in ((-1.0, 1.0) if hw > 5.0 else (0.0,)):
                    cx, cz = f32(px + f32(f32(sx * side) * off)), f32(pz + f32(f32(sz * side) * off))
                    out.append((round(cx * 100), round(cz * 100), round((gy - 0.5) * 100), round((top - th) * 100),
                                round(dx * 10000), round(dz * 10000), si, kind, int(side)))
            t += 22.0
    return out


def subway_entrances(elements):
    """④ 预留：OSM 的地铁口（railway=subway_entrance 节点）→ [[x, z], ...]（世界米）。当前包的数据里没有。"""
    out = []
    for el in elements:
        if el.get("type") == "node" and el.get("tags", {}).get("railway") == "subway_entrance" and "lat" in el:
            x, z = B.to_px(el["lat"], el["lon"])
            out.append([round(x - H, 2), round(z - H, 2)])
    return sorted(out)


def _isqrt_pen(d2_cells):
    # 坡度落差 floor(S × 距离)，整数开方：S·lat·√k = √(S_pm² · lat² · k) / 1000
    return math.isqrt(DIG_SLOPE_PM * DIG_SLOPE_PM * DIG_LAT_CM * DIG_LAT_CM * d2_cells) // 1000


def dig_fields(terrain, buildings, n, period, elevated, extra=()):
    """算 PLATE、桥墩表、不可挖掩码和下限场 M（核心 512 × 512 格点，整数厘米）。返回 dict。"""
    terr = _u16_samples(terrain)
    bid = _u16_samples(buildings)
    half = n // 2
    plate = dig_plate_cm(terr, n, period)
    piers = dig_piers(elevated, height_sampler(terrain, n, period))
    extras = [(round(float(x) * 100), round(float(z) * 100), DIG_SUBWAY_R_CM, DIG_EXTRA_SUBWAY) for x, z in extra]
    # 坡度影响半径（格）：落差 ≥ 最高地面 − 底板 就不可能高过底板
    tmax = max(terr) - 5000
    reach = 1
    while _isqrt_pen(reach * reach) < tmax - plate:
        reach += 1
    mg = reach                                    # 核心外再多算 mg 圈格点（都在可挖范围外 = 不可挖），坡度场不在核心边上断
    ext = DIG_SIDE + 2 * mg
    x0_cm = DIG_ORIGIN_CM - mg * DIG_LAT_CM
    xs = [x0_cm + k * DIG_LAT_CM for k in range(ext)]
    t_ext = [[dig_lattice_t(terr, n, x, z) for x in xs] for z in xs]
    # ① 楼占地外扩 pad 米：格点到楼像素的切比雪夫距离 < pad 米（开区间，正好 pad 米的格点可挖）
    #   ⇔ 以格点为中心 2pad × 2pad 米方框内有楼像素 ⇔ 像素 [X+half-pad, X+half+pad-1] × [Z+half-pad, Z+half+pad-1]（X、Z 为格点整米坐标）。
    #   也等于「格点四周 4 个像素里有任一个落在 bid ≠ 0 方形膨胀 pad-1 像素内」。方案 §3.2 实测的 70.9%（不计桥墩）就是这个口径。二维前缀和计数。
    pad = DIG_BLDG_PAD_PX
    p0 = x0_cm // 100 + half - pad
    pw = (ext - 1) * 2 + 2 * pad
    pre = [[0] * (pw + 1)]
    for j in range(pw):
        row_b = bid[(p0 + j) * n + p0:(p0 + j) * n + p0 + pw]
        acc, prev, cur = 0, pre[-1], [0]
        for i in range(pw):
            acc += 1 if row_b[i] else 0
            cur.append(prev[i + 1] + acc)
        pre.append(cur)
    span = 2 * pad
    unmin_b = [[(pre[2 * jj + span][2 * ii + span] - pre[2 * jj][2 * ii + span] - pre[2 * jj + span][2 * ii] + pre[2 * jj][2 * ii]) > 0
                for ii in range(ext)] for jj in range(ext)]
    # ③ 可挖范围外
    out_a = [abs(x) >= DIG_AREA_HALF_CM for x in xs]
    # ② 桥墩、④ 预留圆
    unmin_p = [[False] * ext for _ in range(ext)]
    for cx, cz, r in [(p[0], p[1], DIG_PIER_R_CM) for p in piers] + [(e[0], e[1], e[2]) for e in extras]:
        for jj in range(max(0, -(-(cz - r - x0_cm) // DIG_LAT_CM)), min(ext, (cz + r - x0_cm) // DIG_LAT_CM + 1)):
            dz = xs[jj] - cz
            for ii in range(max(0, -(-(cx - r - x0_cm) // DIG_LAT_CM)), min(ext, (cx + r - x0_cm) // DIG_LAT_CM + 1)):
                dx = xs[ii] - cx
                if dx * dx + dz * dz <= r * r:
                    unmin_p[jj][ii] = True
    unmin = [[unmin_b[jj][ii] or out_a[ii] or out_a[jj] or unmin_p[jj][ii] for ii in range(ext)] for jj in range(ext)]
    # 下限场：M(p) = max(PLATE, max_q(T(q) − floor(S·|p − q|)))，q 取不可挖格点；再钳到 ≤ T(p)（M = T 即不可挖）
    neg = -(1 << 40)
    src = [[t_ext[jj][ii] if unmin[jj][ii] else neg for ii in range(ext)] for jj in range(ext)]
    offsets = []
    for dj in range(-reach, reach + 1):
        for di in range(-reach, reach + 1):
            pen = _isqrt_pen(di * di + dj * dj)
            if pen < tmax - plate:
                offsets.append((dj, di, pen))
    m = []
    clamped = 0
    for j in range(DIG_SIDE):
        acc = [plate] * DIG_SIDE
        for dj, di, pen in offsets:
            row = src[j + mg + dj][mg + di:mg + di + DIG_SIDE]
            acc = list(map(max, acc, [v - pen for v in row]))
        trow = t_ext[j + mg][mg:mg + DIG_SIDE]
        urow = unmin[j + mg][mg:mg + DIG_SIDE]
        clamped += sum(1 for a, t, u in zip(acc, trow, urow) if a > t and not u)
        m.append([min(a, t) for a, t in zip(acc, trow)])
    core_unmin = [unmin[j + mg][mg:mg + DIG_SIDE] for j in range(DIG_SIDE)]
    core_unmin_nopier = [[unmin_b[j + mg][i + mg] or out_a[i + mg] or out_a[j + mg] for i in range(DIG_SIDE)] for j in range(DIG_SIDE)]
    return {"plate": plate, "piers": piers, "extras": extras, "m": m, "t": [r[mg:mg + DIG_SIDE] for r in t_ext[mg:mg + DIG_SIDE]],
            "unmin": core_unmin, "unmin_nopier": core_unmin_nopier, "clamped": clamped, "reach": reach,
            "terr_crc": zlib.crc32(terrain), "bid_crc": zlib.crc32(buildings)}


def dig_t2(terrain, n, period):
    """服务端地图包的 2 米地形格（多边形方案 §5.1，与 PF-56 交接）：整个周期 [-P/2, P/2)² 的偶数整米格点，
    值 = T + 5000（与 terr 同编码，u16 厘米 + 5000），T 的定义与下限场同一（§3.2）。"""
    terr = _u16_samples(terrain)
    if period <= 0 or int(period) % 4 or int(period) // 2 + 1 > n // 2:
        raise ValueError("2 米地形格只支持循环世界（周期是 4 米的整数倍、且在栅格内）")
    side = int(period) // 2
    x0 = -int(period) // 2 * 100
    xs = [x0 + k * DIG_LAT_CM for k in range(side)]
    vals = array("H", (dig_lattice_t(terr, n, x, z) + 5000 for z in xs for x in xs))
    raw = little_endian(vals)
    blob = gzip_bytes(raw, level=9)
    return DIG_T2_HEADER.pack(b"CGT1", DIG_VERSION, DIG_LAT_CM, x0, x0, side, zlib.crc32(terrain), len(blob)) + blob, side


def write_ground_dig(terrain, buildings, n, period, elevated, extra=(), dig_out=DIG_OUT, server_out=DIG_SERVER_OUT):
    """写 ground_dig.bin（CGD1）和服务端 ground_t2.bin（CGT1），返回写进 meta.json 的 ground_dig 字段。
    CGD1（小端）：头 DIG_HEADER + gzip(M：side² 个 u16，行优先 j（z）外 i（x）内，值 = M − plate 厘米) + 桥墩表 + 预留不可挖圆表。"""
    f = dig_fields(terrain, buildings, n, period, elevated, extra)
    plate = f["plate"]
    vals = array("H")
    for row in f["m"]:
        for v in row:
            if not 0 <= v - plate < 0xFFFF:
                raise ValueError("下限场超出 u16 编码范围（0xFFFF 留给 E 页的「未挖」）")
            vals.append(v - plate)
    raw = little_endian(vals)
    blob = gzip_bytes(raw, level=9)
    piers = b"".join(DIG_PIER.pack(*p) for p in f["piers"])
    extras = b"".join(DIG_EXTRA.pack(*e) for e in f["extras"])
    header = DIG_HEADER.pack(b"CGD1", DIG_VERSION, DIG_LAT_CM, DIG_ORIGIN_CM, DIG_ORIGIN_CM, DIG_SIDE, DIG_PAGE_PTS,
                             DIG_AREA_HALF_CM, plate, DIG_SLOPE_PM, DIG_BLDG_PAD_PX, DIG_PIER_R_CM,
                             len(f["piers"]), len(f["extras"]), len(blob), f["terr_crc"], f["bid_crc"], zlib.crc32(raw))
    data = header + blob + piers + extras
    Path(dig_out).mkdir(parents=True, exist_ok=True)
    (Path(dig_out) / DIG_FILE).write_bytes(data)
    t2, t2_side = dig_t2(terrain, n, period)
    Path(server_out).mkdir(parents=True, exist_ok=True)
    (Path(server_out) / DIG_T2_FILE).write_bytes(t2)
    total = DIG_SIDE * DIG_SIDE
    dig = sum(1 for row in f["unmin"] for u in row if not u)
    dig_np = sum(1 for row in f["unmin_nopier"] for u in row if not u)
    m_min = min(min(row) for row in f["m"])
    at_plate = sum(1 for row_m, row_u in zip(f["m"], f["unmin"]) for v, u in zip(row_m, row_u) if not u and v == plate)
    print("地面爆破 G1：底板 %d 厘米；桥墩 %d 个、预留圆 %d 个；可挖 %d / %d = %.4f（不计桥墩 %.4f）；M 最小 %d 厘米，"
          "可挖格点里 M = 底板 %d 个，钳到 T 的 %d 个；坡度半径 %d 格；ground_dig.bin %d 字节（M 压缩 %d），ground_t2.bin %d² / %d 字节" % (
              plate, len(f["piers"]), len(f["extras"]), dig, total, dig / total, dig_np / total, m_min, at_plate, f["clamped"],
              f["reach"], len(data), len(blob), t2_side, len(t2)), flush=True)
    return {"pack": "map_shibuya", "file": "data/" + DIG_FILE, "format": "CGD1", "version": DIG_VERSION,
            "bytes": len(data), "crc32": zlib.crc32(data), "plate_y": plate / 100.0, "plate_cm": plate,
            "lat_cm": DIG_LAT_CM, "side": DIG_SIDE, "origin_cm": DIG_ORIGIN_CM, "page_pts": DIG_PAGE_PTS,
            "area_half_cm": DIG_AREA_HALF_CM, "slope_pm": DIG_SLOPE_PM, "bldg_pad_px": DIG_BLDG_PAD_PX,
            "pier_r_cm": DIG_PIER_R_CM, "piers": len(f["piers"]), "extra": len(f["extras"]),
            "dig_points": dig, "dig_ratio": round(dig / total, 4), "m_min_cm": m_min}


def dump_meta(meta, path):
    # 与整图烘焙写 meta.json 同一格式（紧凑、不转义、CRLF 约定；紧凑 JSON 本身没有换行）
    with open(path, "w", encoding="utf-8", newline="\r\n") as f:
        json.dump(meta, f, ensure_ascii=False, separators=(",", ":"))


def bake_dig(source, out, dig_out, server_out):
    # 只重烘地面爆破数据：读包里现成的 meta.json + grid_layers.bin，meta.json 只追加 / 更新 ground_dig 一个字段。
    raw_meta = (source / "meta.json").read_bytes()
    meta = json.loads(raw_meta.decode("utf-8"))
    # 原文件必须能按同一格式逐字节复现，才改写（否则只出 bin，不碰 meta.json）
    same = json.dumps(meta, ensure_ascii=False, separators=(",", ":")).encode("utf-8") == raw_meta
    packed = (source / "grid_layers.bin").read_bytes()
    magic, *sizes = GRID_HEADER.unpack_from(packed)
    if magic != b"CSG2" or GRID_HEADER.size + sum(sizes) != len(packed):
        raise ValueError("分层栅格头不符")
    offset = GRID_HEADER.size
    layers = []
    for size in sizes[:2]:
        layers.append(gzip.decompress(packed[offset:offset + size]))
        offset += size
    n = int(meta["N"])
    meta["ground_dig"] = write_ground_dig(layers[0], layers[1], n, float(meta.get("period", 0.0)), meta["props"].get("elevated", []),
                                          meta.get("subway_entrances", []), dig_out, server_out)
    if not same:
        print("meta.json 不能按原格式逐字节复现，没有改写；ground_dig 字段请整图重烘时写入", flush=True)
        return
    out.mkdir(parents=True, exist_ok=True)
    dump_meta(meta, out / "meta.json")


def bake_compact_meta(source, out):
    # 原表保留给 Markings 回退和全表探针，精简副本绑定其哈希以防重烘后沿用旧坐标。
    raw = (source / "meta.json").read_bytes()
    meta = json.loads(raw)
    if json.dumps(meta, ensure_ascii=False, separators=(",", ":")).encode("utf-8") != raw.rstrip(b"\r\n"):
        raise ValueError("meta.json 不是涩谷烘焙格式，无法保证数值文本逐项一致")
    rows = meta["props"]
    stripes = rows.pop("stripes")
    dashes = rows.pop("dashes")
    # 车只会检查路口 360 米内的车道线；额外保留 1 米，覆盖 Godot Vector2 的单精度舍入。
    # 不在烘焙时决定停车位，保留原行顺序，由 _build_cars 继续做精确筛选和随机选择。
    candidates = [row for row in dashes if math.hypot(row[0], row[2]) <= 361.0]
    rows["car_dashes"] = candidates
    meta["counts"].update(stripes=len(stripes), dashes=len(dashes))
    meta["pf89b_source_sha256"] = hashlib.sha256(raw).hexdigest()
    out.mkdir(parents=True, exist_ok=True)
    target = out / "meta_props_compact.json"
    target.write_bytes(json.dumps(meta, ensure_ascii=False, separators=(",", ":")).encode("utf-8") + b"\r\n")
    print(f"精简元数据 {len(raw)} → {target.stat().st_size} 字节，保留 {len(candidates)} 行停车候选")


if __name__ == "__main__" and any(arg.split("=")[0] in ("--rebake-load", "--bake-paint", "--bake-dig", "--bake-props")
                                  for arg in sys.argv[1:]):
    # 局部重烘只用标准库，避免依赖原始测绘数据及整图烘焙环境。
    import argparse

    parser = argparse.ArgumentParser()
    parser.add_argument("--rebake-load", type=Path)
    parser.add_argument("--bake-paint", type=Path, help="只从包目录的 meta.json 重烘 road_paint.bin（PF-52b）")
    parser.add_argument("--bake-dig", type=Path, help="只从包目录重烘 ground_dig.bin / ground_t2.bin，并给 meta.json 加 ground_dig 字段（PF-72）")
    parser.add_argument("--bake-props", type=Path, help="只从完整 meta.json 重烘精简副本，保留原表（PF-89b）")
    parser.add_argument("--output", type=Path, default=Path(OUT))
    parser.add_argument("--dig-out", type=Path, default=Path(DIG_OUT))
    parser.add_argument("--server-out", type=Path, default=Path(DIG_SERVER_OUT))
    args = parser.parse_args()
    if args.rebake_load is not None:
        rebake_loading(args.rebake_load, args.output)
    if args.bake_paint is not None:
        bake_paint(args.bake_paint, args.output)
    if args.bake_dig is not None:
        bake_dig(args.bake_dig, args.output, args.dig_out, args.server_out)
    if args.bake_props is not None:
        bake_compact_meta(args.bake_props, args.output)
    raise SystemExit(0)

os.environ.setdefault("AREA", "shibuya")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np
from PIL import Image, ImageDraw

import build as B  # noqa: E402（地形 / 多边形的现成函数）
import city_layout as LY  # noqa: E402（12-09 晚：只留路口核心的实测数据，外圈换成按玩法排的路网 / 街区）
import elev_fix  # noqa: E402（SCN-11：高架的线位、桥墩、楼梯）
import blades  # noqa: E402（SCN-13：竖招牌贴回墙上）
from fetch import RAW, SIZE  # noqa: E402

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


def spans(has, keys):
    """二维布尔图每一行里「有、而且 keys 都一样」的连续段 → [(行, 起, 止), ...]，按行、按列排好。"""
    m = np.pad(has, ((0, 0), (1, 1)))
    cut = np.zeros((has.shape[0], has.shape[1] + 1), bool)
    for k in keys:
        cut[:, 1:-1] |= k[:, 1:] != k[:, :-1]
    s = m[:, 1:] & (~m[:, :-1] | cut)
    e = m[:, :-1] & (~m[:, 1:] | cut)
    r, c = np.nonzero(s)
    return list(zip(r.tolist(), c.tolist(), np.nonzero(e)[1].tolist()))


def ring_geo(geo, bid, tops, bases, core_flag):
    """外圈（不破坏）合成一张 1 米的高度场：墙只在高低差处出（挨着的楼之间的隔墙没了），同一排、同高、同楼的墙和屋顶合并，按 TILE_RING 分格。
    SCN-11：原来近处 2 米格、远处 4 米格、按整格出楼，画出来的墙比碰撞（1 米楼号图）往外多 1~3 米，人能走进墙里，1.8 万件街道小件埋在墙里。
    外圈的楼都是整数米的矩形，按 1 米出、合并后四边形不增加；和核心楼也正好接在楼号的界上，不用再往回收。"""
    b2 = np.where(core_flag[bid], 0, bid)
    top2 = np.where(b2 > 0, tops[b2], -1e9).astype(np.float32)
    base2 = np.where(b2 > 0, bases[b2], 0.0)
    nq = 0
    tile = lambda i, j: ("r", math.floor((i - H) / TILE_RING), math.floor((j - H) / TILE_RING))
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
            for c, r, e in spans(has.T, (b2.T, top2.T, lo.T)):
                X = world(c + (1 if dx > 0 else 0))
                za, zb, y0, y1 = world(r), world(e), float(lo[r, c]), float(top2[r, c])
                q = ((X, y0, zb), (X, y0, za), (X, y1, za), (X, y1, zb)) if dx > 0 else ((X, y0, za), (X, y0, zb), (X, y1, zb), (X, y1, za))
                geo.quad(tile(c, r), 0, int(b2[r, c]), 0, *q, (dx, 0, dz))
                nq += 1
        else:
            for r, c, e in spans(has, (b2, top2, lo)):
                Z = world(r + (1 if dz > 0 else 0))
                xa, xb, y0, y1 = world(c), world(e), float(lo[r, c]), float(top2[r, c])
                q = ((xa, y0, Z), (xb, y0, Z), (xb, y1, Z), (xa, y1, Z)) if dz > 0 else ((xb, y0, Z), (xa, y0, Z), (xa, y1, Z), (xb, y1, Z))
                geo.quad(tile(c, r), 0, int(b2[r, c]), 0, *q, (dx, 0, dz))
                nq += 1
    # 屋顶：同楼的格子（一栋一个高度）贪心合矩形
    left = b2 > 0
    for r in range(N):
        while left[r].any():
            c = int(left[r].argmax())
            b = b2[r, c]
            same = left[r, c:] & (b2[r, c:] == b)
            e = c + (len(same) if same.all() else int(same.argmin()))
            r2 = r + 1
            while r2 < N and (left[r2, c:e] & (b2[r2, c:e] == b)).all():
                r2 += 1
            left[r:r2, c:e] = False
            y = float(top2[r, c])
            geo.quad(tile(c, r), 0, int(b), 1, (world(c), y, world(r)), (world(e), y, world(r)), (world(e), y, world(r2)), (world(c), y, world(r2)), (0, 1, 0))
            nq += 1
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
    # 楼体压缩头也固定，整图烘焙重复运行时不引入时间戳差异。
    Path(path).write_bytes(gzip_bytes(out))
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
    node_count, arms = {}, {}
    for pts, w, k, t in roads:
        if k != "service":
            keys = [(round(p[0], 1), round(p[1], 1)) for p in pts]
            for q, key in enumerate(keys):
                if k in ("trunk", "primary", "secondary", "tertiary"):
                    node_count.setdefault(key, set()).add(id(t))
                arms.setdefault(key, set()).update(keys[max(q - 1, 0):q] + keys[q + 1:q + 2])      # 从这个点伸出去几条路臂（小路也算）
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
                spots = [(wx + math.cos(ang) * d, wz + math.sin(ang) * d) for d in (11.0, 13.5, 16.0, 19.0)]
                # SCN-11：free() 的 int() 对负坐标往零取整、查的是隔壁那格，西北那些路口的灯因此立在路里 0.2 米。哪个角有灯还按 free() 定
                # （全改成 floor 会多出 231 根；动 free() 本身树和绿篱要全部重排），位置按 floor 找，最后 tidy_props 再对一遍路沿
                first = next((k for k, q in enumerate(spots) if free(*q, 0)), None)
                if first is not None:
                    dry = [(x, z) for x, z in spots[first:] if bid[math.floor(z) + H, math.floor(x) + H] == 0 and land[math.floor(z) + H, math.floor(x) + H] != ROAD]
                    px, pz = (dry or spots[first:])[0]
                    signals.append([round(px, 2), round(gy(px, pz), 2), round(pz, 2), round(math.atan2(-math.cos(ang), -math.sin(ang)), 3), len(arms[(x, z)])])      # 第 5 项路臂数只给 tidy_props 用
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


def roof_unstack(rows):
    """SCN-11：三件以上叠成一堆的屋顶设备只留最大的、互不相碰的（同一套整数格，叠着就有共面的侧面）。两件相交的不动。不碰随机数。"""
    hit = lambda a, b: a[0] == b[0] and abs(a[1] - b[1]) < (a[4] + b[4]) / 2 and abs(a[3] - b[3]) < (a[6] + b[6]) / 2
    near = [[j for j in range(max(0, i - 8), min(len(rows), i + 9)) if j != i and hit(a, rows[j])] for i, a in enumerate(rows)]
    drop, seen = set(), set()
    for i in range(len(rows)):
        pile, todo = [], [i]
        while todo:
            j = todo.pop()
            if j not in seen:
                seen.add(j)
                pile.append(j)
                todo += near[j]
        if len(pile) > 2:
            keep = []
            for j in sorted(pile, key=lambda j: -rows[j][4] * rows[j][5] * rows[j][6]):
                if not any(hit(rows[j], rows[q]) for q in keep):
                    keep.append(j)
            drop |= set(pile) - set(keep)
    return [e for i, e in enumerate(rows) if i not in drop]


SIGNAL_GAP = 8.0     # 同一个朝向的红绿灯至少隔这么远（米）
KERB_BACK = 0.5      # 红绿灯、电线杆离画面上的路沿至少这么远（米）
TRACK = ((72.7, -286.0), (73.0, -232.0))      # 光轨北线进站前这一段离地不到 9 米（city_coast/sky.py 的 n2c），树冠和绿篱会伸进车厢
SITE_PAD = (133, -338, 221, -268, 9)          # 工地 (177, -303) 的平地：x0 z0 x1 z1，南北两边各用几米接回原来的坡


def site_pad(terr):
    """SCN-11：工地地面是平的（0.85 米），原来的坡在东南角高到 5 米，坑、卡车、一半地面埋在坡里。推平到工地中心的高度。
    南北两边围挡外是绿地，用 9 米缓坡接回去（大门在南面，门口也就平了）；东边围挡贴着人行道，没地方放坡，是一道直坎。"""
    x0, z0, x1, z1, m = SITE_PAD
    out = terr.copy()
    y = float(terr[-303 + H, 177 + H])
    for z in range(z0 - m, z1 + m):
        d = max(z0 - z - 0.5, z + 0.5 - z1, 0.0) / m
        w = 1.0 - d * d * (3.0 - 2.0 * d)
        r = out[z + H, x0 + H:x1 + H]
        r += (y - r) * w
    return out


def thin_signals(rows, ends):
    """SCN-11：OSM 的一条路常切成好几段、分上下行画，隔几米就有一个「两条路共用的点」，每个点四根灯，同一个街角、同一个岛上站到 8 根。
    一根灯杆 = 一盏车灯 + 一盏人行灯。同朝向 SIGNAL_GAP 米内只留一根，先留真路口（三条以上路臂）的、离斑马线近的；
    不是路口的点（一条路中间的接头，两条路臂）只在过街口这一头没有别的灯时才留：斑马线原来哪头有灯，去完哪头还有灯。
    rows = [x, y, z, 朝向, 路臂数]，ends = 每道斑马线的两头；返回留下的行（次序不变、去掉第 5 项）"""
    gap = lambda e, p: math.hypot(e[0] - p[0], e[2] - p[1])
    to_zebra = [min(gap(e, p) for pair in ends for p in pair) for e in rows]
    keep = set()
    for i in sorted(range(len(rows)), key=lambda i: (rows[i][4] < 3, round(to_zebra[i]), i)):
        e = rows[i]
        if e[4] >= 3 and not any(math.cos(e[3] - rows[j][3]) > 0.7 and gap(e, (rows[j][0], rows[j][2])) < SIGNAL_GAP for j in keep):
            keep.add(i)
    for p in (p for pair in ends for p in pair):      # 过街口两头各算各的：原来这头 10 米内有灯，去完还得有
        near = sorted((gap(e, p), i) for i, e in enumerate(rows) if gap(e, p) < SIGNAL_GAP + 2.0)
        if near and not any(i in keep for _, i in near):
            keep.add(near[0][1])
    return [rows[i][:4] for i in sorted(keep)]


def tidy_props(pr, bid, terr):
    """SCN-11：摆完以后按最后的路面收一遍，不碰随机数、不改先后次序。
    0. 红绿灯去掉成堆的（见 thin_signals）。
    1. 红绿灯、电线杆：画面上的路沿是 hb_kerb.bin 那条平滑过的线，和 1 米地类差半米到一米，斑马线也是后来按它重画的；
       站在路上、压着路沿或斑马线的，就近挪到路沿后 KERB_BACK 米（不进楼、不贴着路灯）。
    2. 光轨贴地那一段旁边的树、绿篱去掉。3. 绿篱从路灯、红绿灯两边各让开 0.6 米：截短，剩不到 1.6 米的去掉。"""
    tools = os.path.dirname(os.path.abspath(__file__))
    for d in ("city_coast", "city_life", "city_hero"):
        p = os.path.join(tools, "..", "..", d)
        if p not in sys.path:
            sys.path.append(p)
    import street_lines as SL
    import street_paint as SP
    zebras = [z for z in (SL.zebra(*a) for a in SL.LEGS) if z]
    st = np.array(SP.build()[0] + SL.zebra_rows(zebras, SP.stripe_rows) + [e for e in pr["stripes"] if math.hypot(e[0], e[2]) >= SL.CORE], float)
    ca, sa = np.cos(st[:, 3]), np.sin(st[:, 3])

    def paint_gap(x, z):
        dx, dz = x - st[:, 0], z - st[:, 2]
        return float(np.hypot(np.maximum(np.abs(dx * ca - dz * sa) - st[:, 5] / 2, 0), np.maximum(np.abs(dx * sa + dz * ca) - st[:, 4] / 2, 0)).min())

    legs = [[z["c"] - z["n"] * z["half"], z["c"] + z["n"] * z["half"]] for z in zebras]
    for L in SP.LEGS:
        n = np.array([-L["d"][1], L["d"][0]])
        legs.append([L["band"] + n * L["span"][0], L["band"] + n * L["span"][1]])
    for cx, cz, hx, hz in LY.crossings(H):
        legs += [[(cx + s * (hx + 4), cz - hz), (cx + s * (hx + 4), cz + hz)] for s in (-1, 1)] + [[(cx - hx, cz + s * (hz + 4)), (cx + hx, cz + s * (hz + 4))] for s in (-1, 1)]
    n_sig = len(pr["signals"])
    pr["signals"] = thin_signals(pr["signals"], legs)
    print("红绿灯去掉成堆的：%d → %d" % (n_sig, len(pr["signals"])), flush=True)
    near = lambda x, z, r, rows, skip=None: any(e is not skip and abs(e[0] - x) < r and abs(e[2] - z) < r for e in rows)
    in_bld = lambda x, z: any(bid[math.floor(z + b) + H, math.floor(x + a) + H] for a in (-0.3, 0.3) for b in (-0.3, 0.3))
    ring = [(0.1 * k * math.cos(a), 0.1 * k * math.sin(a)) for k in range(1, 41) for a in np.arange(0, 2 * math.pi, math.pi / 18)]      # 由近到远
    for kind in ("signals", "poles"):
        moved, lost = [], []
        for e in list(pr[kind]):
            x, z = e[0], e[2]
            if max(abs(x), abs(z)) > 957 or SL.MACHI[0] < x < SL.MACHI[2] and SL.MACHI[1] < z < SL.MACHI[3]:
                continue
            here = float(SL.kd(x, z)) if paint_gap(x, z) >= 0.4 else 9.0
            if here <= 0.1 - KERB_BACK:
                continue
            q = np.array(ring) + (x, z)
            k = SL.kd(q[:, 0], q[:, 1])
            for back in (KERB_BACK, KERB_BACK / 2):      # 人行道窄、贴着楼的地方退一半
                spot = next(((px, pz) for px, pz in np.round(q[k <= -back], 2).tolist() if paint_gap(px, pz) >= 0.4 and not in_bld(px, pz)
                             and not near(px, pz, 0.8, pr["lamps"]) and not near(px, pz, 0.8, pr["signals"] + pr["poles"], e)), None)
                if spot or here <= -KERB_BACK / 2:
                    break
            if spot:
                moved.append(math.hypot(spot[0] - x, spot[1] - z))
                e[0], e[1], e[2] = spot[0], round(float(terr[math.floor(spot[1]) + H, math.floor(spot[0]) + H]), 2), spot[1]
            elif here > -KERB_BACK / 2:      # 4 米内没有人行道（两条路并到一起的尖角）：去掉
                lost.append((x, z))
                pr[kind].remove(e)
        print("收路沿 %s：挪 %d 根（最多 %.2f 米），旁边没有人行道、去掉 %s" % (kind, len(moved), max(moved, default=0.0), lost), flush=True)
    (ax, az), (bx, bz) = TRACK

    def off_track(e, r):
        t = min(max(((e[0] - ax) * (bx - ax) + (e[2] - az) * (bz - az)) / ((bx - ax) ** 2 + (bz - az) ** 2), 0.0), 1.0)
        return math.hypot(e[0] - ax - (bx - ax) * t, e[2] - az - (bz - az) * t) > r

    n = {k: len(pr[k]) for k in ("trees", "hedges")}
    x0, z0, x1, z1, _ = SITE_PAD
    pr["trees"] = [e for e in pr["trees"] if off_track(e, 4.5) and not (x0 - 1 < e[0] < x1 + 1 and z0 < e[2] < z1)]      # 工地里不种树
    hedges, cut = [], 0
    for e in pr["hedges"]:
        if not off_track(e, 4.0):
            continue
        s, c, half = math.sin(e[3]), math.cos(e[3]), e[4] / 2
        gaps = []
        for q in pr["lamps"] + pr["signals"]:
            dx, dz = q[0] - e[0], q[2] - e[2]
            u, v = dx * s + dz * c, abs(dx * c - dz * s)
            if v < 0.625 + 0.6 and abs(u) < half + 0.6:
                gaps.append(u)
        if gaps:
            gaps = [-half - 0.6] + sorted(gaps) + [half + 0.6]
            a, b = max(zip(gaps, gaps[1:]), key=lambda g: g[1] - g[0])
            a, b = max(a + 0.6, -half), min(b - 0.6, half)
            cut += 1
            if b - a < 1.6:
                continue
            e = [round(e[0] + s * (a + b) / 2, 2), e[1], round(e[2] + c * (a + b) / 2, 2), e[3], round(b - a, 2)]
        hedges.append(e)
    pr["hedges"] = hedges
    print("光轨旁和灯杆旁：树 %d → %d，绿篱 %d → %d（截短 / 去掉 %d）" % (n["trees"], len(pr["trees"]), n["hedges"], len(hedges), cut), flush=True)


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
    return elev_fix.fix(out)      # SCN-11：原始段会穿楼、墩立在车行道上，这里换成核过的线位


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
    terr = site_pad((t - y_ref).astype(np.float32))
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
    shown = land.copy()      # SCN-11：工地围挡里不是草坪。只改写进数据的地类；props() 还用原来的 land，随机数的次序不变，别处的树不动
    sx0, sz0, sx1, sz1, _ = SITE_PAD
    box = shown[sz0 + H:sz1 + H, sx0 + H:sx1 + H]
    box[box == GREEN] = PAVE
    ground = np.stack([shown.astype(np.uint8), np.clip(cov * 255, 0, 255).astype(np.uint8),
                       np.clip(d_b * 31.8, 0, 255).astype(np.uint8), np.clip(d_r * 31.8, 0, 255).astype(np.uint8)], axis=-1)
    th = np.clip(np.round(terr * 100 + 5000), 0, 65535).astype("<u2")
    # 与从现成包重烘走同一条路径，保证两种入口的地面网格口径一致。
    write_loading_data(OUT, th.tobytes(), bid.astype("<u2").tobytes(), ground.tobytes(), N, LY.PERIOD)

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

    nq += ring_geo(geo, bid, tops, bases, core_flag)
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
    pr["roof"] = roof_unstack(pr["roof"])
    blades.seat(pr["boards"], lambda x, z: int(bid[int(z + H), int(x + H)]) if 0 <= x + H < N and 0 <= z + H < N else 0)
    pr["elevated"] = elevated(elements, terr, y_ref)
    # 循环世界：道具只留 [-HP, HP) 这一格里的（接缝上的那条大道两头各出一半，折回后正好一套）
    nb_all = sum(len(v) for k, v in pr.items() if k != "elevated")
    for k in ("lamps", "trees", "poles", "signals", "stripes", "dashes", "hedges"):
        pr[k] = [e for e in pr[k] if LY.in_box(float(e[0]), float(e[2]))]
    for k in ("boards", "roof"):
        pr[k] = [e for e in pr[k] if LY.in_box(float(e[1]), float(e[3]))]
    print("循环世界：道具 %d → %d（接缝外的去掉）" % (nb_all, sum(len(v) for k, v in pr.items() if k != "elevated")), flush=True)
    tidy_props(pr, bid, terr)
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
    # PF-72：地面爆破的底板、桥墩表、下限场（涩谷内容包 data/ground_dig.bin）与服务端 2 米地形格，和 --bake-dig 走同一函数
    subway = subway_entrances(elements)
    if subway:
        meta["subway_entrances"] = subway
    meta["ground_dig"] = write_ground_dig(th.tobytes(), bid.astype("<u2").tobytes(), N, LY.PERIOD, pr["elevated"], subway)
    # 保持 Windows 工程文本的 CRLF 约定。
    dump_meta(meta, os.path.join(OUT, "meta.json"))
    # PF-52b：路面漆和 meta.json 同一份摆点烘，运行时按条数核对，对不上就退回实例
    write_road_paint(OUT, pr, N, LY.PERIOD)
    # 同批产出精简副本，常规进图才能省掉不用建成数组的标线。
    bake_compact_meta(Path(OUT), Path(OUT))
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
    # PF-56a 只在正式整图成功后发布，避免局部重烘或临时输出把半套几何登记为可切换版本。
    import runpy
    runpy.run_path(str(Path(PROJ) / "_tasks/net_shared/map_version.py"))["after_bake"](OUT)
