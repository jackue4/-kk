"""只读核对地图原包，区分脚本缓冲与显存，避免把压缩体积当作载入峰值。"""
import gzip
import hashlib
import struct
import json
import runpy
from pathlib import Path

DATA = Path(__file__).resolve().parents[2] / "content/map_sfgate/data"


def inspect_tiles(raw):
    count, = struct.unpack_from("<I", raw)
    offset = 4
    max_v = max_size = vertices = indices = 0
    for _ in range(count):
        nv, ni = struct.unpack_from("<II", raw, offset + 8)
        size = 24 * nv + 4 * ni
        assert 0 < nv and ni > 0 and ni % 3 == 0
        offset += 16 + size
        ix = struct.unpack_from(f"<{ni}I", raw, offset - ni * 4)
        assert max(ix) < nv
        if nv > 65535:
            # 四块满格城区沿中行一分为二，共用一行顶点，三角形和绕序不动。
            assert (nv, ni) == (257**2, 256**2 * 6)
            assert max(ix[:ni//2]) == 129 * 257 - 1
            assert min(ix[ni//2:]) == 128 * 257
            assert max(ix[ni//2:]) - 128 * 257 < 65535
        del ix
        vertices += nv
        indices += ni
        max_size = max(max_size, size)
        max_v = max(max_v, nv)
    assert offset == len(raw)
    return f"tiles={count} v={vertices} i={indices} maxV={max_v} maxTile={max_size}"


def check_map():
    # map_version.py 只覆盖涩谷，旧金山按正式包的几何和点表口径只读复算，不生成模块。
    game = DATA.parents[2]
    pkg = runpy.run_path(str(game / "_tasks/net_shared/map_package.py"))
    geometry = pkg["geo"]["san_francisco"](DATA)
    digest = hashlib.sha256(geometry.encode()).hexdigest()
    points, _ = pkg["map_points"]("sfgate", DATA, {"geometryVersion": digest[:16]})
    version = hashlib.sha256("\n".join(("PF56", "sfgate", digest, points)).encode()).hexdigest()[:16]
    assert version == json.loads((DATA.parent / "pack.json").read_text("utf8"))["map_version"]
    client = (game / "scripts/net_v2/map_geometry_versions.gd").read_text("utf8")
    server = (pkg["SRC"] / "shared/map_sfgate.ts").read_text("utf8")
    for key in (version, digest[:16]):
        assert key in client and key in server
    print("sfgate", version, digest[:16], "check=OK")


def main():
    check_map()
    resident = 0
    for path in sorted(DATA.iterdir()):
        if not path.is_file():
            continue
        name = path.name
        with (gzip.open(path) if name.endswith(".gz") else path.open("rb")) as src:
            raw = src.read()
        detail = ""
        if "_mesh." in name:
            detail = inspect_tiles(raw)
        elif "_h." in name:
            resident += len(raw)
        elif name == "collision.bin.gz":
            detail = hashlib.sha256(raw).hexdigest()
        print(name, path.stat().st_size, len(raw), detail)
        del raw
    # 这里只列出源码可证的同时存活关系，运行时分配和回收由主控实测。
    print("resident heights", resident, "+ collision columns/grid + meta")
    print("baseline: resident + class textures + one gzip input/output + tile channels")
    print("staged: resident + active textures + one mesh stream + tile channels")


if __name__ == "__main__":
    main()
