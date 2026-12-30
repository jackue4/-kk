"""PF-182：给涩谷 hb_* 贴图出手机小图 textures/<名字>_s.<后缀>，和 hr / ce / mc / cl 的 _s 同一套约定。

用法（游戏源码目录下）：python -X utf8 _tasks/harbor/web_small.py
  · 尺寸和数据通道保护沿用 web_art.py 的 WIDTH 和 variant()：高度、分区、遮罩这类数据图不缩。
  · 只重做源图或尺寸变过的，记录在 _tasks/harbor/web_small.json。
  · 导入参数照抄原图，uid 由 Godot 另发。做完要跑一次 --import。
运行时由 scripts/city_harbor/palette.gd 的 fetch() 在手机档改取小图；网页内容包不再带原图（export_content.py）。
"""
from concurrent.futures import ProcessPoolExecutor
import hashlib
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from web_art import SOURCE, WIDTH, variant  # noqa: E402

RECORD = Path(__file__).with_name("web_small.json")
# 只压低柔光通道的位深、尺寸不变，压缩后明显变小。
ROUND = ("hb_center", "hb_bounce_map")


def small(path):
    return path.with_name(path.stem + "_s" + path.suffix)


def one(job):
    path, width = Path(job[0]), job[1]
    variant(path, small(path), width)
    header, params = Path(str(path) + ".import").read_text(encoding="utf-8").split("[params]", 1)
    keep = "\n".join(x for x in header.splitlines() if x.startswith(("importer=", "type=")))
    side = Path(str(small(path)) + ".import")
    # 已有 uid 时保留，重做小图不换资源编号。
    uid = [x for x in side.read_text(encoding="utf-8").splitlines() if x.startswith("uid=")] if side.exists() else []
    side.write_text("[remap]\n\n" + "\n".join([keep, *uid]) + "\n\n[params]" + params, encoding="utf-8", newline="\n")
    return path.name


def main():
    old = json.loads(RECORD.read_text(encoding="utf-8")) if RECORD.exists() else {}
    record, jobs = {}, []
    for path in sorted((SOURCE / "textures").iterdir()):
        if path.suffix not in (".png", ".webp", ".jpg") or not path.stem.startswith("hb_") or path.stem.endswith("_s"):
            continue
        width = WIDTH.get(path.stem[3:])
        if width is None and path.stem not in ROUND:
            continue
        key = f"{hashlib.sha256(path.read_bytes()).hexdigest()} {width}"
        record[path.name] = key
        if old.get(path.name) != key or not small(path).exists():
            jobs.append((str(path), width))
    with ProcessPoolExecutor(6) as pool:
        for name in pool.map(one, jobs):
            print("小图", name, flush=True)
    RECORD.write_text(json.dumps(record, indent=1) + "\n", encoding="utf-8", newline="\n")
    print(f"共 {len(record)} 张，本次重做 {len(jobs)} 张")


if __name__ == "__main__":
    main()
