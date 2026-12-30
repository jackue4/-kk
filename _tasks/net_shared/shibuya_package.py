"""仅生成涩谷独立服内嵌数据。--check 重算后只读比对，不更新地图版本或客户端内容包。"""
import argparse
from base64 import b64encode
import gzip
import json
from pathlib import Path
import runpy
import struct
import subprocess
import zlib

HERE = Path(__file__).resolve().parent
GEO = runpy.run_path(str(HERE / "geometry.py"))
VERSION = GEO["VERSION"]
SERVER = VERSION["SERVER"].parents[2]
OUTPUT = SERVER / "src/shared/maps/city/package.ts"
LIMIT = 20 * 1024 * 1024

# 直接复用服务端纯解析器复核规范行和点表身份。Python 的小数舍入与 JS 的 toFixed 不总是相同。
VERIFY = """
import { parseShibuyaPoints } from "./src/server/maps/shibuya_point_data.ts";
import { readFileSync } from "node:fs";
const data = parseShibuyaPoints(new TextDecoder("utf-8", {fatal: true}).decode(readFileSync(0)));
process.stdout.write(data.pointsHash);
"""


def point_data(entry):
    path = HERE / "map_points" / entry["mapId"] / (entry["mapVersion"] + ".json")
    # 点表正文用统一 LF 压缩，避免 Windows 重新导出和仓库洁净检出产生两个内嵌模块。
    original = path.read_bytes()
    raw = original.replace(b"\r\n", b"\n")
    GEO["require"](b"\r" not in raw and original in (raw, raw.replace(b"\n", b"\r\n")), "点表换行损坏")
    result = subprocess.run(["node", "--import", "tsx", "--input-type=module", "-e", VERIFY],
                            input=raw, cwd=SERVER, stdout=subprocess.PIPE, check=True)
    digest = result.stdout.decode("ascii")
    body = json.loads(raw)
    GEO["require"](body["pointsHash"] == digest and body["mapVersion"] == entry["mapVersion"] and
                   body["mapId"] == entry["mapId"] and body["packageId"] == VERSION["PACKAGE"] and
                   body["wrap"] == entry["wrap"], "点表与烘焙几何不属于同一版涩谷")
    # pointsHash 仍是原点表规范行的独立摘要。额外保留压缩前后全文摘要，覆盖头、顺序与编码。
    packed = bytearray(gzip.compress(raw, compresslevel=6, mtime=0))
    packed[9] = 255
    meta = {"mapId": body["mapId"], "packageId": body["packageId"], "mapVersion": body["mapVersion"],
            "wrap": body["wrap"], "pointsHash": digest, "bytes": len(packed), "sha256": GEO["sha"](packed),
            "rawBytes": len(raw), "rawSha256": GEO["sha"](raw)}
    return meta, bytes(packed)


def pack_geometry(entry, packed):
    # 扩城高度和碰撞会用尽原 gzip 的余量。沿用其他三图的 Brotli，仍由同一 GEO1 正文决定身份。
    raw = gzip.decompress(packed)
    GEO["require"](GEO["sha"](raw) == entry["rawSha256"] and len(raw) == entry["rawBytes"],
                   "涩谷压缩前的几何与清单不符")
    encode = """const z = require("node:zlib");
const raw = require("node:fs").readFileSync(0);
const body = z.brotliCompressSync(raw, {params:{[z.constants.BROTLI_PARAM_QUALITY]:10}});
if (!z.brotliDecompressSync(body, {maxOutputLength:raw.length}).equals(raw)) throw Error("GEO1");
process.stdout.write(body);"""
    body = subprocess.run(["node", "-e", encode], input=raw, stdout=subprocess.PIPE, check=True).stdout
    return {**entry, "file": entry["mapId"] + ".geo.br", "bytes": len(body), "sha256": GEO["sha"](body)}, body


def build():
    # 只读核对现役版本。GEO1 正文摘要与客户端 mapVersion 口径不同，不能用前者覆写后者。
    source = VERSION["DATA"]
    VERSION["export"](source, VERSION["SERVER"], check=True)
    files, entries = GEO["encode_maps"]([GEO["city"](source)])
    entry = entries[0]
    points, data = point_data(entry)
    entry, geometry = pack_geometry(entry, files[entry["file"]])
    lines = [
        "// 由 shibuya_package.py 从同版涩谷烘焙源和离线点表生成。仅供服务端入口引用，避免运行时依赖工程目录。",
        "export const entry = " + json.dumps(entry, sort_keys=True) + " as const;",
        "export const points = " + json.dumps(points, sort_keys=True) + " as const;",
        'export const payload: string = "' + b64encode(geometry).decode("ascii") + '";',
        'export const pointPayload: string = "' + b64encode(data).decode("ascii") + '";',
    ]
    source_bytes = ("\r\n".join(lines) + "\r\n").encode("utf-8")
    # 这个检查只约束单图模块，完整服务端入口还要由平台构建检查总量。
    GEO["require"](len(source_bytes) < LIMIT, "涩谷单图模块已用尽服务端入口 20 MiB 预算")
    return source_bytes, entry, points


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="只读比对当前包与重建结果")
    args = parser.parse_args()
    try:
        expected, entry, points = build()
        # Git 文本规范化不能导致刚检出的同一包被判为过期。
        matches = OUTPUT.is_file() and OUTPUT.read_bytes() in (
            (expected, expected.replace(b"\r\n", b"\n")) if args.check else (expected,))
        if args.check and not matches:
            parser.exit(1, f"涩谷服务端数据缺失或过期 {OUTPUT}\n")
        if not args.check and not matches:
            OUTPUT.parent.mkdir(parents=True, exist_ok=True)
            OUTPUT.write_bytes(expected)
        print(f"PF-56f mapVersion={entry['mapVersion']} geometryVersion={entry['geometryVersion']} "
              f"pointsHash={points['pointsHash']} packed={entry['bytes']}+{points['bytes']} "
              f"raw={entry['rawBytes']}+{points['rawBytes']} module={len(expected)} "
              + ("check=OK" if args.check else "unchanged" if matches else "updated"))
    except (ValueError, OSError, KeyError, TypeError, struct.error, EOFError, zlib.error,
            subprocess.CalledProcessError) as exc:
        parser.exit(1, f"PF-56f 失败 {exc}\n")


if __name__ == "__main__":
    main()
