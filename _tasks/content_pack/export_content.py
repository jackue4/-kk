"""PF-61 一键导出：Web 首包 + 内容包（pck 和 data/）+ content_manifest.json，最后跑发布门禁。

用法（主控在 xiuxian-RPG 目录下跑；Godot 导入、导出只由主控跑）：
  python -I 游戏源码/_tasks/content_pack/export_content.py --out <导出目录>
         [--godot <控制台版 exe>] [--preset Web] [--debug]
         [--skip-main] [--import] [--packs id,id] [--packer godot|python] [--prune]
         [--no-audio-patch] [--no-check] [--require-content] [--project <工程目录>]
Godot 路径：--godot > 环境变量 GODOT > 默认 E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe

做什么（资源分包方案 3.1 节「打包时」、4.1 节）：
1. 先查源码（和 web_release_check.py --source-only 同一套规则）：content/ 下每个包的 pack.json、依赖方向、
   不放脚本、固定子目录、文件数 ≤ 200；主包不 preload / 不在场景里直接引用 content/。不合规就不导出。
2. 首包（--skip-main 跳过）：godot --headless --export-release <预设> <out>/index.html。预设的 exclude_filter
   已含 content/*，所以首包里没有内容包。导出会先导入，导入产物 .godot/imported/ 随之最新。
   导出后给 index.js 打音频补丁（patch_index_js.py，已打过不重复）。
3. 每个内容包（--packs 只导指定的包）：
   - 导入资源（scenes/ models/ textures/ materials/ audio/ shaders/）打成 <包>.pck，包内路径保持
     res://content/<包>/…，另把 pack.json 也放进去，挂载后 Content 照常读到声明：
       · 有 .import 的源文件：打 .import 本身和 [deps] dest_files / [remap] path* 列出的 .godot/imported/ 产物，
         不打源文件（和引擎导出一样）；importer="keep" 的打源文件；importer="skip" 的不打；
       · 没有 .import 的（.tres / .tscn / .gdshader 等）：原文件打进去。
     导入产物缺失或过期（.godot/imported/<文件>-<路径 md5>.md5 的 source_md5 和源文件对不上）就报错，
     提示先 --import。
   - data/ 原样复制（A 类，不导入、不打 pck）。
   - 打包器：默认 godot（pack_content.gd，引擎自带 PCKPacker）；--packer python 用 make_test_pck.py 的写法，
     只在没有 Godot 的环境（单测）里用。打完都用 pck_stats.py 回读核对文件表和每项字节数。
4. 版本：对包内每个产物算字节数和 SHA-256，按 web_release_check.content_version 求整包哈希（16 位），
   产物放 <out>/content/<包>/<版本>/…；同版本目录已存在就覆盖。--prune 删掉同包的其他旧版本目录。
5. 写 <out>/content_manifest.json（格式见 web_release_check.py 与任务卡 PF-61 报告）。--packs 只导部分包时，
   保留清单里其他包的条目。
6. 跑门禁 web_release_check.py <out> --require-content（--skip-main 时加 --content-only）；--no-check 跳过。
"""
import argparse
import fnmatch
import hashlib
import json
import os
import re
import runpy
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True  # 不在 _tasks 里留 __pycache__

HERE = Path(__file__).resolve().parent
TASKS = HERE.parent
DEFAULT_PROJECT = TASKS.parent
DEFAULT_GODOT = "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe"
GATE = TASKS / "web_mem" / "web_release_check.py"
AUDIO_PATCH = TASKS / "web_mem" / "patch_index_js.py"
PACK_SCRIPT = "res://_tasks/content_pack/pack_content.gd"
STAGING = ".staging"
REMAP_PATH_RE = re.compile(r'^path(?:\.[A-Za-z0-9_]+)?\s*=\s*"(res://[^"]+)"')
RES_STR_RE = re.compile(r'"(res://[^"]+)"')


def load_module(path):
    return runpy.run_path(str(path))


GATE_MOD = load_module(GATE)


class ExportError(Exception):
    pass


def run(cmd, what):
    print("$ " + " ".join(f'"{c}"' if " " in str(c) else str(c) for c in cmd), flush=True)
    proc = subprocess.run([str(c) for c in cmd])
    if proc.returncode != 0:
        raise ExportError(f"{what}失败（退出码 {proc.returncode}）")


def file_md5(path):
    digest = hashlib.md5()
    with open(path, "rb") as source:
        for block in iter(lambda: source.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def parse_import(path):
    """读 .import：importer、valid、[remap] path*、[deps] dest_files。"""
    info = {"importer": "", "valid": True, "paths": [], "dest": []}
    section = ""
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1]
            continue
        if section == "remap":
            if line.startswith("importer="):
                info["importer"] = line.split("=", 1)[1].strip().strip('"')
            elif line.startswith("valid="):
                info["valid"] = line.split("=", 1)[1].strip() != "false"
            else:
                match = REMAP_PATH_RE.match(line)
                if match:
                    info["paths"].append(match.group(1))
        elif section == "deps" and line.startswith("dest_files="):
            info["dest"].extend(RES_STR_RE.findall(line))
    return info


def res_to_fs(project, res):
    return Path(project) / res.removeprefix("res://")


def import_stale(project, res_path, source):
    """导入产物是否过期。返回 (过期?, 说明)；没有 .md5 时视为无法判断（不算过期）。
    Godot 的导入产物基名 = 文件名 + "-" + md5(res 路径)，旁边的 .md5 记着导入时源文件的 md5。"""
    base = res_path.rsplit("/", 1)[-1] + "-" + hashlib.md5(res_path.encode("utf-8")).hexdigest()
    md5_file = Path(project) / ".godot" / "imported" / (base + ".md5")
    if not md5_file.is_file():
        return False, f"没有 {md5_file.name}，无法核对导入是否过期"
    match = re.search(r'source_md5="([0-9a-f]+)"', md5_file.read_text(encoding="utf-8", errors="replace"))
    if not match:
        return False, f"{md5_file.name} 里没有 source_md5"
    return match.group(1) != file_md5(source), ""


def plan_pack(project, pack):
    """算出一个包的 pck 文件表 [(包内路径, 源文件)] 和 data 文件列表。返回 (pck_entries, data, errors, warnings)。"""
    pid, pack_dir = pack["id"], Path(pack["dir"])
    entries, data, errors, warnings = [], [], [], []
    for rel in pack["files"]:
        source = pack_dir / rel
        if rel.startswith("data/"):
            if (pack_dir / (rel + ".import")).is_file():
                warnings.append(f"{pid}/{rel}：data/ 下的文件被 Godot 导入了，只按原始文件外置，.import 不用")
            data.append(rel)
            continue
        res_path = f"res://content/{pid}/{rel}"
        imp = pack_dir / (rel + ".import")
        if not imp.is_file():
            entries.append((res_path, source))
            continue
        info = parse_import(imp)
        if info["importer"] == "skip":
            continue
        if info["importer"] == "keep":
            entries.append((res_path, source))
            continue
        if not info["valid"]:
            errors.append(f"{pid}/{rel}：导入失败（.import 里 valid=false）")
            continue
        products = sorted(set(info["dest"]) | set(info["paths"]))
        if not products:
            errors.append(f"{pid}/{rel}：.import 里没有导入产物，先让主控跑 --import")
            continue
        for res in products:
            path = res_to_fs(project, res)
            if not path.is_file():
                errors.append(f"{pid}/{rel}：缺导入产物 {res}，先让主控跑 --import")
                continue
            entries.append((res, path))
        stale, note = import_stale(project, res_path, source)
        if stale:
            errors.append(f"{pid}/{rel}：导入产物过期（源文件改过还没重新导入），先让主控跑 --import")
        elif note:
            warnings.append(f"{pid}/{rel}：{note}")
        entries.append((res_path + ".import", imp))
    return entries, data, errors, warnings


def pack_with_python(jobs):
    writer = load_module(HERE / "make_test_pck.py")["write_pck"]
    for job in jobs:
        files = [(target.removeprefix("res://"), Path(source).read_bytes()) for target, source in job["files"]]
        writer(job["out"], files)


def pack_with_godot(godot, project, jobs, workdir):
    jobs_file = Path(workdir) / "pf61_jobs.json"
    payload = {"jobs": [{"out": Path(j["out"]).as_posix(),
                         "files": [[t, Path(s).resolve().as_posix()] for t, s in j["files"]]} for j in jobs]}
    jobs_file.write_text(json.dumps(payload, ensure_ascii=False, indent=1), encoding="utf-8")
    run([godot, "--headless", "--path", project, "-s", PACK_SCRIPT, "--", "--jobs", jobs_file.as_posix()],
        "PCKPacker 打包")


def verify_pck(path, planned):
    """用 pck_stats.py 回读：文件表和计划一致、每项字节数和源文件一致。"""
    stats = load_module(HERE / "pck_stats.py")
    try:
        pack = stats["read_pck"](str(path))
    except SystemExit as exc:  # pck_stats 遇到坏包用 SystemExit 报错
        raise ExportError(f"{path.name} 回读失败：{exc}") from None
    try:
        got = {e["path"]: e["size"] for e in pack["ents"]}
    finally:
        pack["f"].close()
    want = {t.removeprefix("res://"): Path(s).stat().st_size for t, s in planned}
    if set(got) != set(want):
        missing = sorted(set(want) - set(got))[:5]
        extra = sorted(set(got) - set(want))[:5]
        raise ExportError(f"{path.name} 回读文件表不一致：缺 {missing}，多 {extra}")
    bad = [k for k in want if got[k] != want[k]]
    if bad:
        raise ExportError(f"{path.name} 回读字节数不一致：{bad[:5]}")


def describe(path, rel, required_patterns, always_required=False):
    size = path.stat().st_size
    load = "required" if always_required or any(fnmatch.fnmatchcase(rel, p) for p in required_patterns) else "stream"
    return {"path": rel, "bytes": size, "sha256": GATE_MOD["file_sha256"](path), "load": load}


def export_packs(args, project, packs, out):
    content_root = out / GATE_MOD["CONTENT_DIR"]
    plans, errors, warnings = {}, [], []
    for pid in sorted(packs):
        entries, data, errs, warns = plan_pack(project, packs[pid])
        errors += errs
        warnings += warns
        plans[pid] = (entries, data)
    for message in warnings:
        print("  提示 " + message)
    if errors:
        raise ExportError("内容包有问题，未打包：\n  " + "\n  ".join(errors))

    jobs = []
    for pid, (entries, data) in plans.items():
        stage = content_root / pid / STAGING
        if stage.exists():
            shutil.rmtree(stage)
        stage.mkdir(parents=True)
        if entries:
            pack = packs[pid]
            entries = sorted(entries + [(f"res://content/{pid}/pack.json", Path(pack["dir"]) / "pack.json")],
                             key=lambda e: e[0])
            # 同一产物被两个源文件列到时只打一份
            seen, unique = set(), []
            for target, source in entries:
                if target not in seen:
                    seen.add(target)
                    unique.append((target, source))
            plans[pid] = (unique, data)
            jobs.append({"pid": pid, "out": (stage / f"{pid}.pck").resolve(), "files": unique})
        for rel in data:
            dest = stage / rel
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(Path(packs[pid]["dir"]) / rel, dest)

    if jobs:
        if args.packer == "python":
            pack_with_python(jobs)
        else:
            with tempfile.TemporaryDirectory(prefix="pf61_") as workdir:
                pack_with_godot(args.godot, project, jobs, workdir)
        for job in jobs:
            verify_pck(Path(job["out"]), job["files"])

    result = {}
    for pid, (entries, data) in plans.items():
        pack = packs[pid]
        stage = content_root / pid / STAGING
        files = []
        if entries:
            files.append(describe(stage / f"{pid}.pck", f"{pid}.pck", [], always_required=True))
        files += [describe(stage / rel, rel, pack["required"]) for rel in data]
        if not files:
            shutil.rmtree(stage)
            raise ExportError(f"{pid}：包里没有可导出的文件")
        files.sort(key=lambda f: f["path"])
        for pattern in pack["required"]:
            if not any(fnmatch.fnmatchcase(rel, pattern) for rel in pack["files"]):
                print(f"  提示 {pid}：required「{pattern}」没有匹配到文件")
        kind = "mixed" if entries and data else ("pck" if entries else "data")
        if pack["kind"] and pack["kind"] != kind:
            print(f"  提示 {pid}：pack.json 写的 kind={pack['kind']}，按实际文件为 {kind}，清单用 {kind}")
        version = GATE_MOD["content_version"](files)
        final = content_root / pid / version
        if final.exists():
            shutil.rmtree(final)
        os.replace(stage, final)
        if args.prune:
            for old in (content_root / pid).iterdir():
                if old.is_dir() and old.name != version:
                    shutil.rmtree(old)
                    print(f"  删旧版本 {old.relative_to(out).as_posix()}")
        result[pid] = {
            "id": pid, "kind": kind, "version": version, "map_version": pack["map_version"],
            "deps": list(pack["deps"]), "files": files,
            # 数据包没有 PCK 内的 pack.json，随清单给出预热路径才能统一读取。
            "warmup": list(pack["warmup"]),
        }
        total = sum(f["bytes"] for f in files)
        print(f"内容包 {pid}：kind={kind} version={version}，{len(files)} 个文件 {total:,} 字节"
              f"（pck 内 {len(entries)} 项）→ {final.relative_to(out).as_posix()}/")
    return result


def write_manifest(out, exported, keep_others):
    path = out / GATE_MOD["MANIFEST_NAME"]
    packs = {}
    if keep_others and path.is_file():
        try:
            old = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(old.get("packs"), dict):
                packs.update(old["packs"])
        except (OSError, ValueError):
            print("  提示 旧清单读不懂，重写")
    packs.update(exported)
    manifest = {
        "format": GATE_MOD["MANIFEST_FORMAT"],
        "generator": "PF-61 _tasks/content_pack/export_content.py",
        # 根地址相对清单所在目录；正式版换 CDN 时由环境配置覆盖（方案 4.1、7 节），包条目里不写根地址
        "root": GATE_MOD["CONTENT_DIR"] + "/",
        "packs": dict(sorted(packs.items())),
    }
    path.write_text(json.dumps(manifest, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"写好 {path}（{len(manifest['packs'])} 个包）")


def main():
    parser = argparse.ArgumentParser(description="PF-61 一键导出首包、内容包和内容清单")
    parser.add_argument("--out", required=True, type=Path, help="导出目录（index.html、content/、content_manifest.json）")
    parser.add_argument("--godot", default=os.environ.get("GODOT") or DEFAULT_GODOT, help="Godot 控制台版路径")
    parser.add_argument("--project", type=Path, default=DEFAULT_PROJECT, help="工程目录（含 project.godot）")
    parser.add_argument("--preset", default="Web", help="导出预设名")
    parser.add_argument("--debug", action="store_true", help="首包用 --export-debug（缺省 --export-release）")
    parser.add_argument("--skip-main", action="store_true", help="不导首包，只导内容包和清单")
    parser.add_argument("--import", dest="do_import", action="store_true", help="--skip-main 时先跑一遍 --import")
    parser.add_argument("--packs", default="", help="只导这些包（逗号分隔），清单里其他包的条目保留")
    parser.add_argument("--packer", choices=("godot", "python"), default="godot", help="pck 打包器")
    parser.add_argument("--prune", action="store_true", help="删掉同包的其他旧版本目录")
    parser.add_argument("--no-audio-patch", action="store_true", help="首包导出后不给 index.js 打音频补丁")
    parser.add_argument("--no-check", action="store_true", help="最后不跑 web_release_check.py")
    parser.add_argument("--content-on-cdn", action="store_true", help="门禁按内容包放 CDN 计 ZIP 条目")
    args = parser.parse_args()

    project = args.project.resolve()
    out = args.out.resolve()
    if not (project / "project.godot").is_file():
        print(f"失败：{project} 下没有 project.godot")
        return 1
    if out == project or project in out.parents:
        print("失败：导出目录不能放在工程目录里（会被 Godot 扫描、导入）")
        return 1

    packs, errors, _ = GATE_MOD["scan_content"](project)
    hits = GATE_MOD["scan_main_refs"](project)
    for rel, number, kind, text in hits[:10]:
        errors.append(f"主包 {rel}:{number} [{kind}] 直接引用 content/：{text}")
    wanted = [p.strip() for p in args.packs.split(",") if p.strip()]
    for pid in wanted:
        if pid not in packs:
            errors.append(f"--packs 里的 {pid} 不在 content/ 下")
    if errors:
        print("失败：源码检查没通过，未导出\n  " + "\n  ".join(errors))
        return 1
    if wanted:
        packs = {pid: packs[pid] for pid in wanted}

    out.mkdir(parents=True, exist_ok=True)
    try:
        if not args.skip_main:
            flag = "--export-debug" if args.debug else "--export-release"
            run([args.godot, "--headless", "--path", project, flag, args.preset, (out / "index.html").as_posix()],
                "首包导出")
            if not (out / "index.pck").is_file():
                raise ExportError("首包导出后没有 index.pck")
            if not args.no_audio_patch:
                run([sys.executable, "-I", AUDIO_PATCH, out / "index.js"], "index.js 音频补丁")
        elif args.do_import:
            run([args.godot, "--headless", "--path", project, "--import"], "导入")
        exported = export_packs(args, project, packs, out)
        write_manifest(out, exported, keep_others=bool(wanted))
    except ExportError as exc:
        print(f"失败：{exc}")
        return 1

    if args.no_check:
        print("跳过门禁（--no-check）")
        return 0
    check = [sys.executable, "-I", "-X", "utf8", GATE, out, "--require-content", "--project", project]
    if args.skip_main:
        check.append("--content-only")
    if args.content_on_cdn:
        check.append("--content-on-cdn")
    print("$ " + " ".join(str(c) for c in check), flush=True)
    return subprocess.run([str(c) for c in check]).returncode


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main_code = main()
    raise SystemExit(main_code)
