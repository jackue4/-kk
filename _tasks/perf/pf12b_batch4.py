"""PF-136 按对照图分组应用或还原，默认 plan 只核对，须使用同轮冻结快照和清单。"""
import argparse
import json
from pathlib import Path
from zipfile import ZipFile

PROJECT = Path(__file__).resolve().parents[2]
RUN = PROJECT.parent / "artifacts" / "PF-roll-1216"
# 细线、徽章和用途不确定的材质只出图，避免普通批操作误伤。
DEFAULT = ("mobs", "props", "skins", "gear")
PREFIX = ("assets/creatures/", "assets/hero/", "assets/ui/", "assets/models/")
# 与前批像素图一致，保留 RDO 0、原尺寸和 mip；避免首次检测到三维用途时被改为模式 2。
CHANGES = {"compress/mode": ("0", "4"), "compress/uastc_level": ("0", "2"),
           "detect_3d/compress_to": ("1", "0")}


def inventory(path):
    items = json.loads(path.read_text("utf-8"))["items"]
    return {item["src"]: item for item in items if item["in_pck"]}


def convert(original, src, entry):
    # 不凭文件名替换别的资源，冻结快照、主包记录和导入源都需要匹配。
    manifest, params = original.split("[params]\n")
    if (f'source_file="res://{src}"' not in manifest or f'uid="{entry["uid"]}"' not in manifest
            or "compress/rdo_quality_loss=0.0\n" not in params):
        raise SystemExit(f"冻结版本不符 {src}")
    lines = params.splitlines(keepends=True)
    for key, (old, new) in CHANGES.items():
        line = f"{key}={old}\n"
        if lines.count(line) != 1 or entry["params"][key] != old:
            raise SystemExit(f"导入参数不符 {src} {key}")
        lines[lines.index(line)] = f"{key}={new}\n"
    return manifest + "[params]\n" + "".join(lines)


def main():
    # 从只读自检脚本取同一份名单，截图顺序与实际改动一一对应。
    probe = Path(__file__).with_name("pf12b_batch4_compare.gd").read_text("utf-8")
    groups, _ = json.JSONDecoder().raw_decode(probe.split("const GROUPS := ", 1)[1])
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", nargs="?", default="plan", choices=["plan", "apply", "restore"])
    parser.add_argument("groups", nargs="*", help="可选组名 " + ", ".join(groups))
    parser.add_argument("--backup", type=Path, default=RUN / "before.zip")
    parser.add_argument("--inventory", type=Path, default=RUN / "pf136-pre" / "tex_inventory.json")
    parser.add_argument("--post-inventory", type=Path, help="仅 plan 使用，核对重打包后实际大小")
    args = parser.parse_args()
    if args.post_inventory and args.action != "plan":
        parser.error("包体核对只用于 plan")
    base = inventory(args.inventory)
    post = inventory(args.post_inventory) if args.post_inventory else None
    pending = {}
    with ZipFile(args.backup) as snapshot:
        for group in dict.fromkeys(args.groups or DEFAULT):
            if group not in groups:
                parser.error(f"未知组名 {group}")
            paths = groups[group]
            changed = old_size = new_size = 0
            for src in paths:
                name = src + ".import"
                dest = PROJECT / name
                if (src not in base or not src.endswith(".png") or ".." in Path(src).parts
                        or not dest.resolve().is_relative_to(PROJECT)
                        or not (src.startswith(PREFIX) or src == "assets/inherit/card_back_mono.png")):
                    raise SystemExit(f"清单外路径 {src}")
                before = snapshot.read(name).decode("utf-8").replace("\r\n", "\n")
                after = convert(before, src, base[src])
                current = dest.read_text("utf-8")
                if current not in (before, after):
                    raise SystemExit(f"有其他改动，未写入任何文件 {name}")
                changed += current == after
                target = before if args.action == "restore" else after
                if current != target and args.action != "plan":
                    pending[dest] = target
                old_size += base[src]["pck_bytes"]
                if post is not None:
                    if src not in post or post[src]["uid"] != base[src]["uid"]:
                        raise SystemExit(f"新主包缺项或 UID 变化 {src}")
                    new_size += post[src]["pck_bytes"]
            delta = f" post={new_size} delta={new_size-old_size:+}" if post is not None else ""
            print(f"{group} basis={changed}/{len(paths)} pre={old_size}{delta}")
    # 所有组均通过才写，避免还原时覆盖协作改动；Windows 文本始终使用 CRLF。
    for dest, target in pending.items():
        dest.write_text(target, encoding="utf-8", newline="\r\n")
    print(f"{args.action} 写入 {len(pending)}")


if __name__ == "__main__":
    main()
