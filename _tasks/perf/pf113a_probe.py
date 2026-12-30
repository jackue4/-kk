"""只读核对纽约烘焙流，按旧路径的变量作用域列出同时在场的数据，不估算引擎内存。"""
import gzip
import json
import re
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "content/map_nyc/data"


# 从真实加载器取切点和输入步长，避免自检与运行时各维护一套参数。
SCRIPTS = ROOT.parents[2] / "scripts/nyc"
LOADER = (SCRIPTS / "ny_mesh_stream.gd").read_text(encoding="utf-8")
STREAM = (SCRIPTS / "ny_stream.gd").read_text(encoding="utf-8")
STEP = int(re.search(r"INPUT_SIZE := (\d+)", STREAM)[1])
CRC = int(re.search(r"BLDG_CRC := (\d+)", LOADER)[1])
CUTS = {(int(x), int(z)): (int(n), int(i)) for x, z, n, i in re.findall(
    r"Vector2i\((-?\d+), (-?\d+)\): Vector2i\((\d+), (\d+)\)", LOADER)}


def check_stream(path, raw, reads, capacity):
    # 用相同输入段逐段解压，核对每次取出的通道与旧切片逐字节相同，并检查缓冲上界。
    decoder = zlib.decompressobj(31)
    buf = bytearray()
    off = high = 0
    with path.open("rb") as f:
        for size in reads:
            while len(buf) < size:
                block = f.read(STEP)
                assert block, (path, off)
                buf.extend(decoder.decompress(block))
                high = max(high, len(buf))
                assert high < capacity, (path, high)
            assert buf[:size] == raw[off:off + size]
            off += size
            del buf[:size]
    assert off == len(raw) and not buf
    return high


def check_boxes(path, raw):
    n, nx, nz = struct.unpack_from("<III", raw)
    sizes = [24, 24 * n, 4 * (nx * nz + 1)]
    end = sum(sizes)
    ids, = struct.unpack_from("<I", raw, end - 4)
    assert end + 4 * ids == len(raw)
    assert max(memoryview(raw)[end:].cast("I")) < n
    high = check_stream(path, raw, sizes + [4 * ids], 2 << 20)
    return f"boxes={n} ids={ids} high={high}"


def mesh_info(path, raw, building):
    reads = [4]
    surfaces = 0
    max_part = 0
    is_city = path.name == "bldg_mesh.bin.gz"
    if is_city:
        assert zlib.crc32(raw) == CRC, "重烘后需重新核对超限块切点"
    # 按烘焙顺序检查每块局部索引，避免按总顶点数误判索引宽度。
    count, = struct.unpack_from("<I", raw)
    off = 4
    small = largest = peak = tris = packed_id = 0
    for _ in range(count):
        x, z, nv, ni = struct.unpack_from("<iiII", raw, off)
        off += 16
        if building:
            ids = memoryview(raw)[off + nv * 32:off + nv * 40].cast("f")[::2]
            packed_id = max(packed_id, max(ids))
        size = nv * (40 if building else 24)
        indices = memoryview(raw)[off + size:off + size + ni * 4].cast("I")
        assert ni % 3 == 0 and max(indices) < nv, (x, z)
        # 每个面的索引都须落在自身分区，平移后再加回起点可无损还原。
        v, i = CUTS.get((x, z), (nv, ni)) if is_city else (nv, ni)
        parts = [(v, i)] if v == nv else [(v, i), (nv - v, ni - i)]
        base = start = 0
        for vertices, count_ix in parts:
            local = indices[start:start + count_ix]
            assert 0 < vertices <= 65535 and count_ix % 3 == 0
            assert base <= min(local) and max(local) < base + vertices
            base += vertices
            start += count_ix
            surfaces += 1
            max_part = max(max_part, vertices)
        assert base == nv and start == ni
        reads.append(16)
        for stride in ([12, 12, 8, 8] if building else [12, 12]):
            reads.extend(vertices * stride for vertices, _ in parts)
        reads.extend(count_ix * 4 for _, count_ix in parts)
        small += nv <= 65535
        largest = max(largest, nv)
        peak = max(peak, size + ni * 4)
        tris += ni // 3
        off += size + ni * 4
    assert off == len(raw)
    high = check_stream(path, raw, reads, 1 << 20)
    return (f"high={high} tiles={count} u16={small}->{surfaces} new_max_nv={max_part}"
            f" max_nv={largest} max_tile={peak} tris={tris} uv2_max={packed_id}")


def main():
    # 常驻项指查询数组。旧代码中盒子原始流活到 load_all 返回，网格文件之间本来就不重叠。
    meta = json.loads((ROOT / "meta.json").read_bytes())
    far = meta["far"]
    area = far["cls_nx"] * far["cls_nz"]
    sizes = {"core_h": (meta["core"]["size"] + 1) ** 2 * 2, "far_h": 2 * far["nx"] * far["nz"],
             "core_cls": meta["core"]["size"] ** 2 * 4, "far_cls": area * 2, "water_dist": area * 2}
    resident = "meta"
    for name in ("meta", "core_h", "far_h", "boxes", "box_part", "core_cls", "far_cls",
                 "core_mesh", "far_mesh", "skirt_mesh", "water_dist", "bldg_mesh",
                 "filler_mesh", "dk", "cars"):
        path, = ROOT.glob(name + ".*")
        raw = gzip.decompress(path.read_bytes()) if path.suffix == ".gz" else path.read_bytes()
        live = resident if name != "meta" else "-"
        if name == "box_part":
            live += "+boxes_raw"
        extra = ""
        if name.endswith("_mesh"):
            extra = mesh_info(path, raw, name in ("bldg_mesh", "filler_mesh"))
            live += "+tile_arrays+slice"
        if name == "boxes":
            extra = check_boxes(path, raw)
            sizes["box_part"] = 4 * struct.unpack_from("<I", raw)[0]
            live += "+box_arrays+slice"
        if name in sizes:
            assert len(raw) == sizes[name]
        print(path.name, path.stat().st_size, "->", len(raw), "old_live=" + live, extra)
        if name in ("core_h", "far_h", "boxes", "box_part"):
            resident += "+" + name
        if name == "dk":
            print("dk 仅单机，车流加载时单机还保留 DK 查询数据")
        del raw
    print("PASS: 查询列、通道、索引、分块和缓冲上界核对通过")


if __name__ == "__main__":
    main()
