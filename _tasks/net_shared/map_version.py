"""PF-56a 从涩谷已烘焙的共享几何生成双端版本。--check 仅读取，不改文件。"""

import argparse
import gzip
import hashlib
import json
from pathlib import Path
import re
import runpy
import struct
import zlib

GAME = Path(__file__).resolve().parents[2]
PACKAGE = "map_shibuya"
DATA = GAME / "content" / PACKAGE / "data"
SERVER = GAME.parent / "服务端/xiuxian-server/src/shared/map_shibuya.ts"
GRID = struct.Struct("<4s4I")
DIG = struct.Struct("<4sIiiiIIiiIIIIIIIII")


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def check_tower(data, digest=None):
    # 四图快照必须来自当前东京内容包，不能把别处的全城占地和已发布的架空层混用。
    pack = json.loads((data.parent / "pack.json").read_bytes())
    needed = {"data/" + name for name in ("meta.json", "core_h.bin.gz", "far_h.bin.gz", "coll.bin.gz", "dk_city.bin.gz", "points.json")}
    require(pack.get("id") == "map_tokyo_tower" and pack.get("kind") in ("data", "mixed")
            and needed <= set(pack["required"]), "东京铁塔内容包身份或几何清单不符")
    shared = SERVER.with_name("map_tokyo_tower.ts").read_text("utf-8")
    # 点表重导要先计算新几何，不能要求这时已有新点表。正式四图快照则须同时校验整包和几何摘要。
    version = pack.get("map_version")
    require(isinstance(version, str) and re.fullmatch("[0-9a-f]{16}", version) and f'mapVersion: "{version}"' in shared and
            'mapId: "tokyo_tower"' in shared and 'packageId: "map_tokyo_tower"' in shared,
            "东京铁塔现役双端版本不符")
    if digest is not None:
        points = hashlib.sha256((data / "points.json").read_bytes()).hexdigest()
        body = "\n".join(("PF56", "tokyo_tower", digest, points)).encode()
        require(f'geometryVersion: "{digest[:16]}"' in shared and hashlib.sha256(body).hexdigest()[:16] == version,
                "东京铁塔完整几何或点表与现役版本不符")


def metadata(meta):
    # 只比较两条加载路径都用于几何查询的字段，避免灯、树、车和标线引起切图版本变化。
    info = {k: meta[k] for k in ("N", "period", "core", "chunk", "buildings")}
    info["elevated"] = meta["props"]["elevated"]
    require(info["N"] == 2048 and info["period"] == 1920, "涩谷栅格尺寸或周期不符")
    require(all(len(row) == 7 for row in info["elevated"]), "高架记录不完整")
    return json.dumps(info, sort_keys=True, separators=(",", ":"), allow_nan=False).encode("utf-8")


def read_grid(data, n):
    grid = (data / "grid_layers.bin").read_bytes()
    magic, *sizes = GRID.unpack_from(grid)
    require(magic == b"CSG2" and GRID.size + sum(sizes) == len(grid), "CSG2 分层长度不符")
    # 当前 city_geo.open_at 还使用蓝通道距离选点。PF-114 落地后须把实际静态点表纳入版本。
    layers = []
    offset = GRID.size
    for size, stride in zip(sizes, (2, 2, 4)):
        raw = gzip.decompress(grid[offset:offset + size])
        require(len(raw) == n * n * stride, "CSG2 解压后长度不符")
        layers.append(raw if stride == 2 else raw[2::4])
        offset += size
    return layers


def read_buildings(data, count):
    table = (data / "bldg.bin").read_bytes()
    require(len(table) == 4 + 32 * count and struct.unpack_from("<I", table)[0] == count, "楼表数量不符")
    # 与 city_data.gd 解码偏移一致。保留底、顶、层高、核心标志、包围盒和面积，移除风格、颜色、种子及保留位。
    result = bytearray(table[:4])
    for i in range(4, len(table), 32):
        row = table[i:i + 32]
        result.extend(row[:12] + row[16:17] + row[18:26] + row[28:32])
    return result


def read_dig(data, desc, terrain, bid):
    dig = (data / "ground_dig.bin").read_bytes()
    require(desc["pack"] == PACKAGE and desc["file"] == "data/ground_dig.bin" and
            desc["bytes"] == len(dig) and desc["crc32"] == zlib.crc32(dig), "地面爆破文件与元数据不符")
    h = DIG.unpack_from(dig)
    require(h[:2] == (b"CGD1", 1) and desc["format"] == "CGD1" and desc["version"] == 1, "CGD1 格式不符")
    piers, extras, size, terrain_crc, bid_crc, raw_crc = h[12:]
    end = DIG.size + size
    require(end + piers * 24 + extras * 12 == len(dig), "CGD1 桥墩或预留圆长度不符")
    # 部分重烘可能混用两次产物，必须先证明下限场对应这份地形和楼号。
    require((terrain_crc, bid_crc) == (zlib.crc32(terrain), zlib.crc32(bid)), "CGD1 与 CSG2 来源不一致")
    raw = gzip.decompress(dig[DIG.size:end])
    require(len(raw) == h[5] ** 2 * 2 and zlib.crc32(raw) == raw_crc, "CGD1 下限场不符")
    # 去掉压缩长度和校验字段，让重压缩相同的几何不会导致玩家切图失败。
    return dig[:DIG.size - 16] + raw + dig[end:]


def geometry_inputs(data):
    # 几何备包复用同一套检查与去表现字段处理，现役涩谷版本的哈希域保持一致。
    meta = json.loads((data / "meta.json").read_bytes())
    compact = json.loads((data / "meta_props_compact.json").read_bytes())
    info = metadata(meta)
    require(info == metadata(compact) and meta["ground_dig"] == compact["ground_dig"], "精简元数据与完整表不符")
    terrain, bid, clearance = read_grid(data, meta["N"])
    inputs = {
        "bldg.bin": read_buildings(data, meta["buildings"] + 1),
        "grid_layers.bin/bid": bid,
        "grid_layers.bin/clearance": clearance,
        "grid_layers.bin/terrain": terrain,
        "ground_dig.bin": read_dig(data, meta["ground_dig"], terrain, bid),
        "meta.json": info,
    }
    return meta, inputs


def version_from_inputs(inputs):
    # 沿用 PF-44 的路径顺序和 LF 分隔。二进制记录用定长摘要，避免变长数据拼接有歧义。
    digest = hashlib.sha256()
    for name, content in sorted(inputs.items()):
        digest.update(f"{name}\n{hashlib.sha256(content).hexdigest()}\n".encode("utf-8"))
    return digest.hexdigest()[:16]


def effective_inputs(data):
    # 常规构建不运行 Godot。只消费随源码交付的差量，补丁输入一旦变化必须回到导出工具重算。
    loader = runpy.run_path(str(Path(__file__).with_name("city_effective.py")))
    meta, inputs = loader["effective_inputs"](data)
    # 原城周期仍用于构造城内低精度层，联网身份另纳入有限海岸、桥板、隧道和轨道的有效数据。
    coast = runpy.run_path(str(Path(__file__).with_name("city_coast.py")))
    inputs.update(coast["inputs"](data, loader["blocks"]))
    # 静态旋转盒和原网格独立换版。保留原来的 8 米桶和排列，避免只看楼号漏掉新桥。
    for key, name in (("mc", "machi.bin"), ("cu", "cu_sites.bin")):
        head, parts = loader["blocks"](data, name, ("solids", "cell_start", "cell_idx"))
        inputs[key + "/grid"] = json.dumps(head["grid"], allow_nan=False, separators=(",", ":")).encode()
        for field, raw in parts.items():
            inputs[key + "/" + field] = raw
    return meta, inputs


def map_info(data):
    meta, inputs = effective_inputs(data)
    # 破坏帧需独立验证 GEO1 正文。取有效图本身的编码，禁止在客户端或破坏协议中手抄摘要。
    geo = runpy.run_path(str(Path(__file__).with_name("geometry.py")))
    raw = geo["_city"](meta, inputs, effective=True).encode()
    return version_from_inputs(inputs), 0, hashlib.sha256(raw).hexdigest()[:16]


def export(data, server, *, check=False):
    version, wrap, geometry = map_info(data)
    pack = data.parent / "pack.json"
    text = pack.read_bytes().decode("utf-8")
    desc = json.loads(text)
    # 纹理等资源会让同一份几何导出为 mixed，兼容性只依赖包身份与实际数据。
    require(desc["id"] == PACKAGE and desc["kind"] in ("data", "mixed"), "内容包身份不符")
    # 只替换版本值，保留包作者维护的排版、说明、资源次序及原有内容版本。
    if "map_version" in desc:
        updated, count = re.subn(r'("map_version"\s*:\s*)"[^"]*"', rf'\1"{version}"', text)
    else:
        updated, count = re.subn(r'("version"\s*:\s*"[^"]*",)', rf'\1\r\n\t"map_version": "{version}",', text)
    require(count == 1 and json.loads(updated) == {**desc, "map_version": version}, "无法唯一更新 map_version")
    shared = f"""// 由 _tasks/net_shared/map_version.py 从同批地形、楼表、高架与爆破几何生成。
// 房内切图须核对共享几何，纯美术更新只影响内容缓存版本。不要手改。
export const MAP_SHIBUYA = {{
  mapId: "city",
  packageId: "{PACKAGE}",
  mapVersion: "{version}",
  geometryVersion: "{geometry}",
  wrap: {wrap},
}} as const;
""".replace("\n", "\r\n")
    # Windows 的生成件保留 CRLF。仓库可检出完整 LF，混合或单独回车仍应阻断。
    pending = []
    for path, body in ((pack, updated), (server, shared)):
        lf = body.replace("\r\n", "\n").encode("utf8")
        require(b"\r" not in lf, "地图声明换行损坏")
        crlf = lf.replace(b"\n", b"\r\n")
        if not path.exists() or path.read_bytes() not in ((lf, crlf) if check else (crlf,)):
            pending.append((path, crlf))
    if check:
        require(not pending, "地图版本缺失或已过期，请重导 " + ", ".join(p.name for p, _ in pending))
    else:
        for p, raw in pending:
            p.write_bytes(raw)
    return f"PF-56a city {PACKAGE} mapVersion={version} wrap={wrap} " + ("check=OK" if check else f"updated={len(pending)}")


def after_bake(output):
    # 临时烘焙和探针对比目录不能把自己的版本发布到正式包和服务端。
    if Path(output).resolve() == DATA:
        print(export(DATA, SERVER))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="版本缺失、产物损坏或双端不一致时返回非零")
    try:
        print(export(DATA, SERVER, check=parser.parse_args().check))
    except (ValueError, OSError, KeyError, TypeError, struct.error, EOFError, zlib.error) as exc:
        parser.exit(1, f"PF-56a 失败 {exc}\n")
