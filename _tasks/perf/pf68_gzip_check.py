"""PF-68 只读单站核对。传入新站点目录，另加 --quick 只查东京塔体；旧站点应因无双层收益失败。"""
import argparse
import gzip
import json
import runpy
import struct
from pathlib import Path

TASKS = Path(__file__).resolve().parents[1]
EXP = runpy.run_path(str(TASKS / "content_pack/export_content.py"))
GATE = EXP["GATE_MOD"]
NY = runpy.run_path(str(TASKS / "perf/pf113a_probe.py"))


def check(condition, message):
    if not condition:
        raise ValueError(message)


def channels(path, raw, pid):
    # 纽约楼体有按原 CRC 启用的拆分点。东京同名楼体没有，不能沿用纽约的拆分表。
    if pid == "map_nyc":
        return NY["mesh_info"](path, raw, True)
    reads, pos = [4], 4
    for _ in range(struct.unpack_from("<I", raw)[0]):
        nv, ni = struct.unpack_from("<II", raw, pos + 8)
        check(0 < nv < 65536 and ni and ni % 3 == 0, "东京网格头")
        sizes = [16, nv * 12, nv * 12, nv * 8, nv * 8, ni * 4]
        reads.extend(sizes)
        pos += sum(sizes)
    check(pos == len(raw), "东京通道长度")
    return "high=" + str(NY["check_stream"](path, raw, reads, 1 << 20))


def verify(site, name, pack):
    pid, rel = name.split("/", 1)
    directory = TASKS.parent / "content" / pid
    source = directory / rel
    check(GATE["file_sha256"](source) == EXP["MESH_GZIP"][name], "源已重烘，请重新验证")
    version = GATE["content_version"](pack["files"])
    check(pack["version"] == version and pack["id"] == pid, "包摘要")
    check(pack["map_version"] == json.loads((directory / "pack.json").read_bytes())["map_version"], "地图身份")
    target = site / "content" / pid / version / rel
    row, = [r for r in pack["files"] if r["path"] == rel]
    check(row == EXP["describe"](target, rel, [rel]), "下载模式、字节或摘要")
    before, old_zip = EXP["mesh_stats"](source)
    after, new_zip = EXP["mesh_stats"](target)
    check(before == after, "解压正文变化")
    saved = source.stat().st_size - target.stat().st_size
    check(saved > 0 and new_zip < old_zip, "无双层收益")
    # 离线单文件读取原文复用既有通道探针。逐通道核对新压缩流，避免只看总长度漏过环形缓冲溢出。
    with gzip.open(source, "rb") as f:
        stream = channels(target, f.read(), pid)
    # 相同正文可压出不同的输入边界，认证的是逐通道核过峰值的那一份产物。
    check(row["sha256"] == EXP["MESH_VERIFIED"][name], "导出流非已核实版本")
    print(name, "下载减少", saved, "ZIP 载荷减少", old_zip - new_zip, stream)
    return saved, old_zip - new_zip


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("site", type=Path)
    cli.add_argument("--quick", action="store_true")
    args = cli.parse_args()
    check(__debug__, "既有通道探针依赖断言，不可使用 -O")
    manifest = json.loads((args.site / "content_manifest.json").read_bytes())
    check(manifest["root"] in ("content/", "./content/"), "清单根目录")
    names = ["map_tokyo_tower/data/tower_mesh.bin.gz"] if args.quick else EXP["MESH_GZIP"]
    results = [verify(args.site, n, manifest["packs"][n.split("/")[0]]) for n in names]
    print("PF68 PASS", len(results), "项，下载与 ZIP 载荷分别减少", *map(sum, zip(*results)))


if __name__ == "__main__":
    main()
