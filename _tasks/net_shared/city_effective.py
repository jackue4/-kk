"""核对 city_effective.gd 的隔离快照。本工具只读，不替换现役版本、点表或服务端内嵌包。"""
import argparse
import gzip
import io
import json
import math
from pathlib import Path
import runpy
import struct
import zlib

GEO = runpy.run_path(str(Path(__file__).with_name("geometry.py")))
VERSION = GEO["VERSION"]
DATA = VERSION["DATA"]
sha, require = GEO["sha"], GEO["require"]
ORDER = ["base", "CE", "CO", "MC", "HR", "world", "CU"]
FILES = ("bldg.bin", "grid_layers.bin", "ground_dig.bin", "mesh.bin.gz", "meta.json",
         "meta_props_compact.json", "coast.bin", "machi.bin", "hero.bin", "cu_sites.bin")
SCRIPTS = ("city/city_effective", "city/city_data", "city/city_level", "city/city_world", "city/city_world_scene",
           "city_ext/ce_zones", "city_ext/ce_patch", "city_coast/co_data", "city_machi/mc_data",
           "city_machi/mc_patch", "city_hero/hr_patch", "city_raid/city_geo", "city_raid/city_wild", "city_up/cu_skin", "city_up/cu_sites")
N = 2048
BUILDING = GEO["CITY_BUILDING"]


def sources(data):
    # 固定白名单，不能信导出文件自己列出的路径，也不能漏验另一份元数据或改过的补丁。
    def text(path):
        return sha(path.read_bytes().replace(b"\r\n", b"\n"))

    result = {k: text(data / k) if k.endswith(".json") else sha((data / k).read_bytes()) for k in FILES}
    for script in SCRIPTS:
        key = "scripts/" + script + ".gd"
        result[key] = text(VERSION["GAME"] / key)
    result["_tasks/net_shared/city_effective.gd"] = text(Path(__file__).with_suffix(".gd"))
    return result


def section(stream, limit):
    size, = struct.unpack("<I", stream.read(4))
    require(0 < size <= limit, "涩谷离线分段长度越界")
    raw = stream.read(size)
    require(len(raw) == size, "涩谷离线分段截断")
    return raw


def blocks(data, name, keys):
    # 原包大部分是美术网格，只取碰撞需要的块。分表名称、长度和字节必须与 Godot 实际读入的值相符。
    with (data / name).open("rb") as stream:
        require(stream.read(4) == (b"CST1" if name == "coast.bin" else b"MCH1"), name + " 格式不符")
        header = json.loads(section(stream, 1024 * 1024))
        offset = stream.tell()
        result = {}
        for key, start, size, length, *_ in header["blocks"]:
            if key not in keys:
                continue
            require(key not in result and 0 <= start and 0 < size <= 16 << 20 and 0 < length <= 16 << 20,
                    name + " 重复分段或长度越界")
            stream.seek(offset + start)
            with gzip.GzipFile(fileobj=io.BytesIO(stream.read(size))) as packed:
                raw = packed.read(length + 1)
            require(len(raw) == length, name + " 原始长度不符")
            result[key] = raw
        require(result.keys() == set(keys), name + " 缺少碰撞数据")
        return header, result


def baked_layers(data, meta, base):
    grid = (data / "grid_layers.bin").read_bytes()
    fmt = VERSION["GRID"]
    _, terrain, bid, rgba, _ = fmt.unpack_from(grid)
    start = fmt.size + terrain + bid
    ground = gzip.decompress(grid[start:start + rgba])
    return [base["grid_layers.bin/terrain"], base["grid_layers.bin/bid"], ground, base["bldg.bin"],
            b"".join(struct.pack("<7f", *row) for row in meta["props"]["elevated"])]


def validate(data, audit, layers, baked=None):
    require(audit["schema"] == 1 and audit["order"] == ORDER and audit["boundary"] == [0, 960, 2048, 2010],
            "涩谷补丁顺序或海岸边界错误")
    if baked is None:
        meta, base = VERSION["geometry_inputs"](data)
        original = baked_layers(data, meta, base)
    else:
        meta, base, original = baked
    actual = sources(data)
    # 导出时要求所有原件一致。构建回放时按下方解压后的栅格、楼号及完整碰撞字段复验，
    # 避免只换楼体颜色或 gzip 参数就使原始几何过期。
    require(actual.keys() == audit["sources"].keys(), "涩谷来源清单缺件")
    semantic = {"bldg.bin", "grid_layers.bin"} if baked is not None else set()
    stale = sorted(k for k in actual.keys() - semantic if actual[k] != audit["sources"][k])
    require(not stale, "涩谷离线补丁来源过期 " + ", ".join(stale))
    for name, digest, layer in zip(("地形", "楼号", "地表", "楼表", "高架"), audit["base"], original, strict=True):
        require(digest == sha(layer), "涩谷基底过期 " + name + "，需重导 city_effective 差量")
    require(audit["hr"] == list(map(sha, layers[:5])), "有效碰撞与最终分段摘要不符")
    require(all(len(audit[k]) == len(original) for k in ("ce", "mc")), "涩谷缺少中间层")
    # 城外占用表由真实刷点脚本从道路和装饰实例取整生成，必须和这次碰撞表来自同一地图。
    terrain, bid, ground, table, elevated, occupied = layers
    require(len(occupied) == 1024**2 and audit["occupied"] == sha(occupied), "城外占用表失配")
    require(len(terrain) == len(bid) == N * N * 2 and len(ground) == N * N * 4, "涩谷栅格大小不符")
    # MC 整条替换首都高，类型 1 留在旧表会与街区新桥重叠。按原行序独立复核这一层。
    expected = b"".join(struct.pack("<7f", *row) for row in meta["props"]["elevated"] if int(row[6]) != 1)
    require(elevated == expected and audit["ce"][4] == audit["base"][4] and audit["mc"][4] == audit["hr"][4],
            "街区新桥与旧高架没有正确交接")
    # 原楼号永远不重排。CE 新楼顺次追加，原楼被删只改变足迹。HR 只动占地与离楼距离。
    count, = struct.unpack_from("<I", table)
    old_count = meta["buildings"] + 1
    require(len(table) == count * BUILDING.size + 4 and table[4:len(original[3])] == original[3][4:] and
            audit["added"] == list(range(old_count, count)), "涩谷楼号已重排或新楼不连续")
    for row in BUILDING.iter_unpack(table[len(original[3]):]):
        require(all(map(math.isfinite, row[:3])) and row[1] >= row[0] and row[2] > 0 and row[3] == 0 and
                0 <= row[4] <= row[6] < N and 0 <= row[5] <= row[7] < N, "CE 追加楼体无效")
    require(audit["ce"][3] == audit["mc"][3] == audit["hr"][3] and audit["mc"][0] == audit["hr"][0],
            "街区或墙线改变了楼表，或墙线修改了地形")
    before = set(GEO["native"]("H", original[1]))
    after = set(GEO["native"]("H", bid))
    require(max(after) < count and not after.intersection(audit["mcKill"]), "占地楼号越界或街区清楼未生效")
    require(audit["trim"][0] > 0 and audit["trim"][2] > 0, "精品楼修墙或距离补丁缺失")
    for name in ("coast.bin", "machi.bin", "cu_sites.bin"):
        head, raw = blocks(data, name, ("solids", "cell_start", "cell_idx"))
        require(audit["indexes"][name] == {k: sha(v) for k, v in raw.items()}, name + " 盒表与运行时不符")
        if name == "machi.bin":
            require(head["kill"] == audit["mcKill"], "街区清楼列表过期")
    # 变换结果单独返回。CGD1 仍校验烘焙前输入，禁止拿补丁结果重新伪造原始 CRC。
    return {"meta": meta, "base": base, "layers": layers, "audit": audit, "cleared": sorted(before - after)}


def read(path, data=DATA):
    with path.open("rb") as stream:
        require(stream.read(4) == b"CEF2", "涩谷离线文件魔数不符")
        audit = json.loads(section(stream, 128 * 1024))
        layers = [section(stream, limit) for limit in LIMITS]
        require(not stream.read(1), "涩谷离线文件存在尾部数据")
    return validate(data, audit, layers)


PATCH = Path(__file__).with_name("city_effective.patch.gz")
CHUNK = 256
LIMITS = (N*N*2, N*N*2, N*N*4, 4 + BUILDING.size*65536, 1 << 20, 1024**2)


def make_patch(result):
    # 只存相对已核验基底变化的连续块。gzip 可重建，固定头字段以免操作系统和导出时间影响提交。
    original = baked_layers(DATA, result["meta"], result["base"])
    header = GEO["canonical"](result["audit"])
    body = bytearray(struct.pack("<4sI", b"CEP2", len(header)) + header)
    # 空地遮挡没有对应的烘焙栅格，只编码非零块；其余五层仍与原基底比较。
    for before, after in zip(original + [bytes(1024**2)], result["layers"], strict=True):
        changed = [i for i in range(0, len(after), CHUNK) if after[i:i+CHUNK] != before[i:i+CHUNK]]
        body.extend(struct.pack("<II", len(after), len(changed)))
        for offset in changed:
            body.extend(struct.pack("<I", offset))
            body.extend(after[offset:offset+CHUNK])
    packed = bytearray(gzip.compress(body, compresslevel=9, mtime=0))
    packed[9] = 255
    return bytes(packed)


def restore(data, packed):
    # 缺段、重复、偏移越界、错误来源和解压超限都在构建期拦截。回放后再按 Godot 导出摘要逐层复验。
    with gzip.GzipFile(fileobj=io.BytesIO(packed)) as stream:
        raw = stream.read((40 << 20) + 1)
    require(len(raw) <= 40 << 20, "涩谷差量解压超限")
    source = io.BytesIO(raw)
    require(source.read(4) == b"CEP2", "涩谷差量版本不符")
    audit = json.loads(section(source, 128 * 1024))
    meta, base = VERSION["geometry_inputs"](data)
    original = baked_layers(data, meta, base)
    layers = []
    for old, limit in zip(original + [bytes(1024**2)], LIMITS, strict=True):
        size, count = struct.unpack("<II", source.read(8))
        require(0 < size <= limit and count <= (size + CHUNK - 1) // CHUNK, "涩谷差量层长度越界")
        layer = bytearray(old[:size])
        if size > len(old):
            layer.extend(bytes(size - len(old)))
        previous = -1
        for _ in range(count):
            start, = struct.unpack("<I", source.read(4))
            require(previous < start < size and start % CHUNK == 0, "涩谷差量偏移越界或重复")
            width = min(CHUNK, size - start)
            block = source.read(width)
            require(len(block) == width, "涩谷差量截断")
            layer[start:start+width] = block
            previous = start
        layers.append(bytes(layer))
    require(not source.read(1), "涩谷差量含额外段")
    return validate(data, audit, layers, (meta, base, original))


def effective_inputs(data):
    result = restore(data, PATCH.read_bytes())
    meta, inputs = result["meta"], result["base"]
    terrain, bid, ground, table, elevated, occupied = result["layers"]
    # 玩法身份由还原后的查询数据决定。脚本文本仅用于过期拦截，注释和压缩级别不进入地图版本。
    meta["buildings"] = struct.unpack_from("<I", table)[0] - 1
    meta["props"]["elevated"] = list(struct.iter_unpack("<7f", elevated))
    inputs["meta.json"] = VERSION["metadata"](meta)
    inputs["bldg.bin"] = table
    inputs["grid_layers.bin/terrain"] = terrain
    inputs["grid_layers.bin/bid"] = bid
    inputs["grid_layers.bin/clearance"] = ground[2::4]
    inputs["grid_layers.bin/land"] = ground[::4]
    inputs["coast/occupied"] = occupied
    return meta, inputs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path)
    parser.add_argument("--compare", type=Path, help="同一工程的第二次 Godot 独立导出，要求逐字节相同")
    parser.add_argument("--publish", action="store_true", help="两次导出一致后只更新构建用差量")
    args = parser.parse_args()
    try:
        result = read(args.snapshot)
        stamp = sha(args.snapshot.read_bytes())
        if args.compare:
            require(stamp == sha(args.compare.read_bytes()), "两次导出不一致")
        audit = result["audit"]
        base = GEO["baked_city"](DATA)
        if args.publish:
            require(args.compare and not args.snapshot.samefile(args.compare), "发布差量需要两份独立导出")
            packed = make_patch(result)
            require(restore(DATA, packed)["layers"] == result["layers"], "涩谷差量往返不一致")
            if not PATCH.is_file() or PATCH.read_bytes() != packed:
                PATCH.write_bytes(packed)
            print("SV35 patch", len(packed), sha(packed))
        # 这里只给源对照和分区施工用；完整版本还必须包含 CO、MC、CU、动态轨道和最终点表。
        print("SV10 base", base.header["sourceMapVersion"], "GEO1", sha(base.encode()), "CEF2", stamp)
        print("order", audit["order"], "boundary", audit["boundary"], "compact", audit["compact"])
        print("CE removed", audit["ceRemoved"], "added", len(audit["added"]), "MC", audit["mcKill"],
              "HR", audit["trim"], "cleared", result["cleared"])
        for stage in ("base", "ce", "mc", "hr"):
            print(stage, " ".join(audit[stage]))
    except (OSError, ValueError, OverflowError, KeyError, IndexError, TypeError, EOFError, struct.error, zlib.error) as exc:
        parser.exit(1, "SV10 失败 " + str(exc) + "\n")


if __name__ == "__main__":
    main()
