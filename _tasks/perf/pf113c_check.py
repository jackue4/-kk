"""PF-113c 只读核对烘焙输入。用同包原坐标与索引检查每一块，不启动 Godot，不修改工作区。"""
import argparse
import gzip
import runpy
import hashlib
import json
from pathlib import Path
import struct

PACK = Path(__file__).resolve().parents[2] / "content/map_tokyo_tower"
DATA = PACK / "data"
# 与迁移前逐字节一致，防止为压显存误改了字体、灯管遮罩或横幅连续性。
NEON = {
    "slides": (2048, 1152, "aa73c153c33dd7ed68afac3cfa57a1e5f92bba1ff5fedb9bc9a10599739d5a99"),
    "text": (2048, 2048, "1d6efdc37f705bf5ce9b3961906e698a557ac3f5d69e499875206b7095256585"),
    "ticker": (4096, 256, "556263abe5ed614161d8f23223df6e5977c3bf53c7ca5093b0b3c288a02505c9"),
}
BLOCKS = {"core": 64, "far": 64, "bldg": 29, "detail": 75, "tower": 1, "neon": 64, "filler": 116}


def check(ok, reason):
    if not ok:
        raise ValueError(reason)


def mesh(key, expected):
    raw = gzip.decompress((DATA / (key + "_mesh.bin.gz")).read_bytes())
    tiles = struct.unpack_from("<I", raw)[0]
    check(tiles == expected, key)
    # 按流式解码器实际顺序检查每个通道字节数和每个局部索引，并对照旧整包解析的结束位置。
    cursor, triangles, peak = 4, 0, 0
    uv = key not in ("core", "far")
    for _ in range(tiles):
        x, z, nv, ni = struct.unpack_from("<iiII", raw, cursor)
        cursor += 16
        check(0 < nv < 65536 and ni > 0 and not ni % 3, (key, x, z))
        offset = cursor + nv * (40 if uv else 24)
        cursor = offset + ni * 4
        peak = max(peak, nv * 12, ni * 4)
        check(peak <= 1048576 and cursor <= len(raw), key)
        check(all(i < nv for i, in struct.iter_unpack("<I", memoryview(raw)[offset:cursor])), key)
        triangles += ni // 3
    check(cursor == len(raw), key)
    print(key, "块", tiles, "三角", triangles, "原始字节", cursor, "最大单通道", peak)
    return triangles


def dk_styles():
    # 体素上色只编译墙、屋顶和素面，若样式越过五位就会串到下一种面，重烘后要先拦住。
    blob = gzip.decompress((DATA / "dk_city.bin.gz").read_bytes())
    magic, _, _, width, height, count, ring, _ = struct.unpack_from("<8i", blob)
    start = 32 + width * height * 4
    check(magic == 0x334B4454 and count > 0 and len(blob) == start + count * 36, "东京破坏表布局变化")
    check(ring == len(json.loads((DATA / "meta.json").read_bytes())["boss"]["ring"]), "环形楼数量不符")
    styles = {struct.unpack_from("<i", blob, start + i * 36 + 8)[0] for i in range(count)}
    check(min(styles) >= 0 and max(styles) < 32, "体素墙样式越过种类位")
    print("体素楼部件", count, "样式", sorted(styles), "环形楼", ring)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="按原字体双次复烘霓虹，只在内存编码和核对")
    args = parser.parse_args()
    desc = json.loads((PACK / "pack.json").read_bytes())
    check(desc["map_version"] == "bc693b2b4c19f63c" and desc["kind"] == "mixed", "东京地图身份不符")
    for name in desc["required"]:
        check(name.startswith("data/") and (PACK / name).is_file(), name)
    for name, (width, height, digest) in NEON.items():
        path = PACK / ("textures/neon_" + name + ".png")
        raw = path.read_bytes()
        check(not (DATA / (path.name + ".bin")).exists(), name)
        check(struct.unpack_from(">II", raw, 16) == (width, height), name)
        check(hashlib.sha256(raw).hexdigest() == digest, name)
        cfg = path.with_suffix(".png.import").read_text(encoding="utf-8")
        check("compress/mode=4" in cfg and "mipmaps/generate=true" in cfg, name)
        check("res://content/map_tokyo_tower/textures/" + path.name in cfg, name)
    dk_styles()
    total = sum(mesh(name, count) for name, count in BLOCKS.items())
    check(total == 878091, "三角形总数不同")
    if args.check:
        # 烘焙环境才需要 OpenCV、NumPy 和原版字体，常规轻检不用安装这些依赖。
        generate = runpy.run_path(str(Path(__file__).resolve().parents[1] / "tokyo_tower/detail.py"))["atlases"]
        first = generate(DATA, check=True)
        second = generate(DATA, check=True)
        for name in NEON:
            key = "neon_" + name
            check(first[key] == second[key] == (PACK / "textures" / (key + ".png")).read_bytes(), key)
        print("双次复烘与迁入源图逐字节相同")
    print("PF113C INPUT PASS", len(NEON), "张霓虹图", sum(BLOCKS.values()), "块", total, "三角形")


if __name__ == "__main__":
    main()
