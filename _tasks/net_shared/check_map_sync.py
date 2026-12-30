"""从原始数据复算四图，核对两端声明、点表、几何与实际内嵌模块。只读，不需要本机历史工件。"""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
import runpy
import subprocess
import zlib

HERE = Path(__file__).resolve().parent
PACK = runpy.run_path(str(HERE / "map_package.py"))
CITY = runpy.run_path(str(HERE / "shibuya_package.py"))
SRC = PACK["SRC"]
GAME = PACK["GAME"]
REBUILD = {
    "city": "map_version.py → map_points.py --godot <Godot> city → shibuya_package.py",
    "tokyo_tower": "map_points.py --godot <Godot> tokyo_tower → map_package.py",
    "nyc/sfgate": "map_points.py --godot <Godot> sfgate → 重采障碍、桥板 → map_package.py --sf-obstacles <文件>",
}


def same_text(path, expected):
    # 只接受完整 LF 或 CRLF 版本，不能用无条件换行归一化掩盖损坏。
    raw = path.read_bytes()
    text = expected.replace("\r\n", "\n").encode("utf8")
    if raw != text and raw != text.replace(b"\n", b"\r\n"):
        raise ValueError(f"{path} 正文与同源重建不符")


def embedded_sf(module, field):
    # CI 不保留手机录制工件。解出本次提交的 H-17 正文，再用生成器查实图来源和重新编码后的整包。
    prefix = f"export const {field} = "
    rows = [line[len(prefix):-1] for line in module.splitlines() if line.startswith(prefix) and line.endswith(";")]
    if len(rows) != 1:
        raise ValueError(f"H-17 应恰有一份 {field}")
    blob = json.loads(rows[0])
    data = base64.b64decode(blob["payload"], validate=True)
    if len(data) != blob["bytes"] or hashlib.sha256(data).hexdigest() != blob["sha256"]:
        raise ValueError(f"H-17 {field} 压缩数据摘要不符")
    decoder = zlib.decompressobj(31)
    raw = decoder.decompress(data, 32 * 1024 * 1024 + 1)
    if not decoder.eof or decoder.unused_data or len(raw) != blob["rawBytes"] or len(raw) > 32 * 1024 * 1024:
        raise ValueError(f"H-17 {field} 正文长度不符")
    return PACK["sf_body"](raw, deck=field == "deck")


def check_city():
    version = CITY["VERSION"]
    data = version["DATA"]
    # 旧检查只比较两端声明，二者都未重导时也会相等。先从几何输入计算，再校验点表正本和正式模块。
    expected, entry, _ = CITY["build"]()
    original = (HERE / "map_points/city" / (entry["mapVersion"] + ".json")).read_bytes()
    same_text(data / "points.json", original.decode("utf8"))
    same_text(CITY["OUTPUT"], expected.decode("utf8"))


def check_outputs(files, name):
    versions = json.loads((HERE / "map_points/geometry_versions.json").read_bytes())
    if set(versions) != {"sfgate", "tokyo_tower"}:
        raise ValueError("点表几何登记漏图或多图")
    for path, text in files.items():
        same_text(path, text)
    # 导出时登记的版本不是约定常量，需与刚复算的几何一起更新。
    spec = files[SRC / "shared" / f"map_{name}.ts"]
    match = re.search(r'geometryVersion: "([0-9a-f]{16})"', spec)
    if not match or match[1] != versions[name]:
        raise ValueError(f"{name} 点表 geometry_versions.json 过期")


def check_snapshot(project):
    # --no-sync 也可能指定旧快照。核对真正送入引擎的脚本、点表和碰撞输入，纹理与缓存版本不影响联机身份。
    effective = runpy.run_path(str(HERE / "city_effective.py"))
    files = {"city": set(effective["FILES"]) | {"points.json"},
             "nyc": {"meta.json", "core_h.bin.gz", "far_h.bin.gz", "boxes.bin.gz", "box_part.bin.gz", "dk.bin.gz"},
             "sfgate": PACK["SOURCES"]["sfgate"] | {"dk.bin.gz", "points.json"},
             "tokyo_tower": PACK["SOURCES"]["tokyo_tower"] | {"dk_city.bin.gz", "coll.bin.gz", "points.json"}}
    def pair(path):
        rel = path.relative_to(GAME)
        src = path.read_bytes()
        dst = (project / rel).read_bytes()
        if path.suffix in {".gd", ".json"}:
            src, dst = (x.replace(b"\r\n", b"\n") for x in (src, dst))
        if src != dst:
            raise ValueError(f"网页快照过期 {rel}，请重新同步工程")
    for key, data in PACK["geo"]["source_paths"]().items():
        rel = (data.parent / "pack.json").relative_to(GAME)
        a, b = (json.loads((p / rel).read_bytes()) for p in (GAME, project))
        if any(a.get(field) != b.get(field) for field in ("id", "kind", "map_version")):
            raise ValueError(f"网页快照 {key} 声明过期，请重新同步工程")
        for name in sorted(files[key]):
            pair(data / name)
        if key == "nyc" and (project / data.relative_to(GAME) / "points.json").exists():
            raise ValueError("纽约快照不允许新增未登记的玩法点表")
    for script in (*effective["SCRIPTS"], "city_coast/co_train", "net_v2/map_geometry_versions",
                   "sfgate/sf_level", "sfgate/sf_bridge", "sfgate/sf_data", "sfgate/sf_wreck",
                   "sfgate/sf_props", "destruct_kit/dk_break", "destruct_kit/dk_props", "sf_boss/se_deck"):
        pair(GAME / "scripts" / (script + ".gd"))


def check_all(sf_obstacles=None):
    def west():
        if sf_obstacles is not None:
            return PACK["build_nyc_sfgate"](sf_obstacles)
        module = (SRC / "shared/maps/sfgate/package.ts").read_text("utf8")
        return PACK["build_west"](embedded_sf(module, "obstacles"), embedded_sf(module, "deck"))

    checks = (("city", check_city), ("tokyo_tower", lambda: check_outputs(PACK["build"](), "tokyo_tower")),
              ("nyc/sfgate", lambda: check_outputs(west(), "sfgate")))
    failures = []
    for key, check in checks:
        try:
            check()
            print(f"SV16 OK {key}", flush=True)
        except (ValueError, OSError, KeyError, TypeError, subprocess.CalledProcessError, zlib.error) as exc:
            failures.append(f"SV16 {key} 过期或缺失，{exc}。重导 {REBUILD[key]}")
    if failures:
        raise ValueError("\n".join(failures))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sf-obstacles", type=Path, help="用当批手机档实图同时验证桥板与障碍")
    parser.add_argument("--project", type=Path, help="额外核对网页实际导出快照")
    args = parser.parse_args()
    try:
        if args.project:
            check_snapshot(args.project.resolve())
        check_all(args.sf_obstacles)
    except (OSError, ValueError) as exc:
        parser.exit(1, f"{exc}\n")
