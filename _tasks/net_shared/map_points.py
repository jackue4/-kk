"""PF-56h 静态点表一条命令重导：登记 geometryVersion，再调 Godot 导出，可选跑自检。

地图数据、*_geo.gd 或选点规则一变就跑：
  python _tasks/net_shared/map_points.py --godot <Godot 可执行文件> [sfgate tokyo_tower city] [--check] [--selftest]
不写地图就是三图都做。--check 只读比对，不写任何文件。不给 --godot 只处理 geometryVersion。
任何一张图失败都继续做完其余图，最后列出失败的图并非零退出。
"""
import argparse
import json
from pathlib import Path
import runpy
import subprocess

HERE = Path(__file__).resolve().parent
GAME = HERE.parents[1]
OUT = HERE / "map_points" / "geometry_versions.json"
MAPS = ("sfgate", "tokyo_tower", "city")


def geometry_version(geo, name):
    # 版本由 geometry.py 对编码后的正文算出，这里不另立算法。东京按四图口径带上可拆楼，与 PF-56 将要启用的版本一致。
    data = geo["source_paths"]()[name]
    built = geo["san_francisco"](data) if name == "sfgate" else geo["tokyo"](data, include_dk=True)
    return geo["encode_maps"]([built])[1][0]["geometryVersion"]


def stamp(name, check):
    # 涩谷点表按 mapVersion 认版本，由 map_version.py 管，不在这里登记。
    version = geometry_version(runpy.run_path(str(HERE / "geometry.py")), name)
    known = json.loads(OUT.read_text("utf8")) if OUT.exists() else {}
    print(f"PF-56h {name} geometryVersion={version} 已登记={known.get(name)}")
    if known.get(name) == version:
        return
    if check:
        raise ValueError(f"地图数据换过，已登记 {known.get(name)}，现在是 {version}，点表要重导")
    OUT.write_bytes((json.dumps({**known, name: version}, indent=2, sort_keys=True) + "\n").replace("\n", "\r\n").encode("utf8"))


def godot(exe, script, *args):
    cmd = [exe, "--headless", "--path", str(GAME), "--script", f"res://_tasks/net_shared/{script}", "--", *args]
    if subprocess.run(cmd, stdin=subprocess.DEVNULL).returncode:
        raise ValueError(f"{script} {' '.join(args)} 失败，见上面的 PF56H 输出")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("maps", nargs="*", metavar="|".join(MAPS))
    parser.add_argument("--godot", help="Godot 4.7.2 控制台版可执行文件")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--selftest", action="store_true", help="导出或比对后，桌面档和手机档各跑一遍真实进图自检")
    args = parser.parse_args()
    if set(args.maps) - set(MAPS):
        parser.error("地图只支持 " + "、".join(MAPS))
    failed = []
    for name in args.maps or MAPS:
        try:
            if name != "city":
                stamp(name, args.check)
            elif args.godot:
                # 涩谷的正本由 PF-56e 导出，先让它跟上当前扫描，下面再原样放进内容包。
                godot(args.godot, "shibuya_points_export.gd", *(["--check"] if args.check else []))
            if args.godot:
                godot(args.godot, "map_points_export.gd", f"--map={name}", *(["--check"] if args.check else []))
                for tier in ([], ["--web-tier"]) if args.selftest else ():
                    godot(args.godot, "map_points_selftest.gd", f"--map={name}", "--max-lv", "--profile-tag=pf56h", *tier)
        except Exception as exc:  # 一张图的数据坏了不影响其余图，但必须报清楚是哪张。
            print(f"PF-56h 地图 {name} 失败：{type(exc).__name__} {exc}", flush=True)
            failed.append(name)
    if failed:
        parser.exit(1, "PF-56h 失败的地图：" + "、".join(failed) + "\n")
    print("PF-56h 全部通过")


if __name__ == "__main__":
    main()
