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
3. 每个内容包（--packs 导指定的包及其依赖）：
   - 导入资源（scenes/ models/ textures/ materials/ audio/ shaders/）打成 <包>.pck，包内路径保持
     res://content/<包>/…，另把 pack.json 也放进去，挂载后 Content 照常读到声明：
       · 有 .import 的源文件：打 .import 本身和 [deps] dest_files / [remap] path* 列出的 .godot/imported/ 产物，
         不打源文件（和引擎导出一样）；importer="keep" 的打源文件；importer="skip" 的不打；
       · 没有 .import 的（.tres / .tscn / .gdshader 等）：原文件打进去。
     导入产物缺失或过期（.godot/imported/<文件>-<路径 md5>.md5 的 source_md5 和源文件对不上）就报错，
     提示先 --import。
   - data/ 外置（A 类，不导入、不打 pck）。仅正式和模拟导出中已核验的网格 gzip 同格式无损紧缩，调试保留原字节。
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
import gzip
import hashlib
import json
import os
import re
import runpy
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import zlib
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


def _sim_file(path):
    # 文件名相同不代表文件独立。阻止目录重定向，以及把正式工程文件硬链接进快照的情况。
    if path.resolve(strict=True) != path or not path.is_file() or path.stat().st_nlink != 1:
        raise ValueError(f"模拟导入路径不独立：{path}")
    return path


def _sim_tree(directory):
    # Godot --import 会扫描整个工程。只有确需重导时才查整棵树，不能只保护两份要恢复的配置。
    with os.scandir(directory) as entries:
        for entry in entries:
            # Windows 的目录项缓存把硬链接数填成零，必须重新读取文件自身的链接数。
            info = os.stat(entry.path, follow_symlinks=False)
            if entry.is_symlink() or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT:
                raise ValueError(f"模拟快照含重定向：{entry.path}")
            if stat.S_ISDIR(info.st_mode):
                _sim_tree(entry.path)
            elif not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
                raise ValueError(f"模拟快照含特殊文件或硬链接：{entry.path}")


def _sim_texture_drift(source, actual):
    # 只认已复现的组合：UID 被换、生成器摘要被删、缩小纹理被关闭。其他参数一字不动。
    uid = r'^uid="uid://[a-z0-9]+"$'
    before, after = (re.findall(uid, text, re.M) for text in (source, actual))
    if len(before) != 1 or len(after) != 1 or before == after:
        return False
    text, n = re.subn(r'^generator_parameters=\{\n"md5": "[0-9a-f]{32}"\n\}\n', '', source, flags=re.M)
    text, m = re.subn(r'^mipmaps/generate=true$', 'mipmaps/generate=false', text, flags=re.M)
    return n == m == 1 and text.replace(before[0], after[0], 1) == actual


# 导入配置恢复后，模拟快照仍可能复用只有首层的贴图。第 22 和 25 轮分别核实过下列源图与错误缓存。
# 两份摘要必须成对命中，不能把重导范围扩大到同目录的其他资源或未知版本。
_SIM_SINGLE_LEVEL = {
    "content/mob_city_tokyo/models/bat_void_body0.png": (
        "068a9c4cdb7a3f6f1c3958b199cd50cea92ae3936329a7a7c2b040f63167e016",
        "c0ce10d478616de79f2fbc8a501983621414924ba9ac13b7d12fc2507d3f94a7",
    ),
    "content/mob_sf_tokyo/models/butcher_wuqi1.png": (
        "e9d5b0a5f809d9cd1644bd80010015fc6ae91d44091b0ae10a232972e55c8763",
        "27a70b8e5acfbdd08f05b020298f811671e693fbc8c11f2adaf226b76df1c3c6",
    ),
}


def _sim_single_cache(project, gate, rel):
    png_sha, ctex_sha = _SIM_SINGLE_LEVEL[rel]
    src = _sim_file(DEFAULT_PROJECT / rel)
    png = src.read_bytes()
    copy = _sim_file(project / rel)
    meta = rel + ".import"
    current = _sim_file(project / meta).read_text("utf-8")
    if (hashlib.sha256(png).hexdigest() != png_sha or png != copy.read_bytes()
            or current != _sim_file(DEFAULT_PROJECT / meta).read_text("utf-8")):
        raise ValueError("模拟贴图或参数已变化：" + rel)
    params = gate["check_texture_import"](meta, current.encode())
    resource = "res://" + rel
    cache = f"{src.name}-{gate['cache'](resource)}.ctex"
    dest = "res://.godot/imported/" + cache
    if (params["mipmaps/generate"] != "true" or params["mipmaps/limit"] != "-1"
            or not {f'path="{dest}"', f'source_file="{resource}"', f'dest_files=["{dest}"]'} <= set(current.splitlines())):
        raise ValueError("模拟贴图导入指向异常：" + meta)
    target = _sim_file(project / ".godot/imported" / cache)
    blob = target.read_bytes()
    if hashlib.sha256(blob).hexdigest() != ctex_sha:
        raise ValueError("模拟缓存并非已验证的单级 WebP：" + cache)
    # 限定导入器记录的源与产物也必须是这一对，避免清理另一轮导入正在写入的缓存。
    stamp = _sim_file(target.with_suffix(".md5")).read_text("utf-8").strip()
    if stamp != f'source_md5="{hashlib.md5(png).hexdigest()}"\ndest_md5="{hashlib.md5(blob).hexdigest()}"':
        raise ValueError("模拟重导依据的源或缓存摘要不符：" + cache)
    return target


def _sim_same_bytes(src, copy):
    # 模型可能有数 MiB。逐段对照两个独立文件，避免同时持有两份完整模型，且不能把相同前缀当作同源。
    with src.open("rb") as original, copy.open("rb") as snapshot:
        while block := original.read(128 << 10):
            if snapshot.read(len(block)) != block:
                return False
        return not snapshot.read(1)


def _sim_repairs(project, gate, stale=None):
    # 复用 PF-68 的源摘要和实际七组名单，校验通过才允许写。重导后仍按同样口径验全部组。
    _, groups = gate["sources"]()
    repairs = {}
    for assets in groups.values():
        for rel in sorted(assets):
            src = _sim_file(DEFAULT_PROJECT / rel)
            copy = _sim_file(project / rel)
            if not _sim_same_bytes(src, copy):
                raise ValueError("模拟怪物资源与源工程不同：" + rel)
            meta = rel + ".import"
            original = _sim_file(DEFAULT_PROJECT / meta).read_text("utf-8")
            current = _sim_file(project / meta).read_text("utf-8")
            if current != original:
                models = [p for p in assets if p.endswith(".glb") and rel.startswith(p[:-4] + "_")]
                if not rel.endswith(".png") or len(models) != 1 or not _sim_texture_drift(original, current):
                    raise ValueError("未识别的怪物导入差异：" + meta)
                # 模型的导入结果也引用贴图 UID，即使配置仍一致也要让模型重新导入。
                for name in (meta, models[0] + ".import"):
                    repairs[project / name] = _sim_file(DEFAULT_PROJECT / name).read_bytes()
            elif rel.endswith(".png"):
                params = gate["check_texture_import"](meta, current.encode())
                cache = f"{src.name}-{gate['cache']('res://' + rel)}.ctex"
                blob = _sim_file(project / ".godot/imported" / cache).read_bytes()
                # 仅首次检查可标记已确认的单级缓存。重导后没有例外，仍按正式包的完整级数验收。
                if stale is not None and rel in _SIM_SINGLE_LEVEL and len(blob) >= 56 and blob[44:48] == bytes(4):
                    stale[rel] = _sim_single_cache(project, gate, rel)
                else:
                    gate["check_texture_levels"](rel, blob, params)
    return repairs


def prepare_sim_imports(command, stage, godot):
    """只供 build_sim 在复用签名前调用。独立导出和普通 --skip-main 均不触发写入。"""
    base = DEFAULT_PROJECT.parent / "artifacts/web-pf58"
    project = base / "project_sim"
    lock = base / "project_sim.build.lock"
    expected = [sys.executable, "-I", "-X", "utf8", HERE / "export_content.py", "--skip-main", "--no-check",
                "--project", project, "--godot", godot, "--out", stage]
    if (DEFAULT_PROJECT.name != "游戏源码" or command != expected or not godot.is_file()
            or stage.parent != base / "site_sim" or not re.fullmatch(r"\.building-[a-z0-9_]+", stage.name)
            or project.resolve(strict=True) != project or stage.resolve(strict=True) != stage
            or (stage / "content_manifest.json").exists() or (stage / "content").exists()):
        raise ValueError("仅支持未复用内容包的模拟构建临时目录和原始命令")
    _sim_file(stage / "index.pck")
    _sim_file(project / "project.godot")
    preset = _sim_file(project / "export_presets.cfg").read_text("utf-8").splitlines()
    if 'name="Web Sim Test"' not in preset or 'custom_features="pf69_sim"' not in preset:
        raise ValueError("不是 PF-69 模拟预设")
    held = _sim_file(lock).stat()

    def check_lock():
        if not os.path.samestat(held, _sim_file(lock).stat()):
            raise ValueError("模拟构建锁已变化")

    gate = load_module(TASKS / "perf/pf68_packs.py")
    try:
        stale = {}
        repairs = _sim_repairs(project, gate, stale)
        check_lock()
        if not repairs and not stale:
            return
        _sim_tree(project)
        if stale:
            # 全树检查期间文件可能被替换。先复核全部已识别的目标，临写时再核对构建锁和各自的指纹。
            check_lock()
            if any(_sim_single_cache(project, gate, rel) != path for rel, path in stale.items()):
                raise ValueError("模拟缓存目标变化，停止重导")
            for rel, target in stale.items():
                check_lock()
                if target != _sim_single_cache(project, gate, rel):
                    raise ValueError("模拟缓存目标变化，停止重导")
                check_lock()
                _sim_file(target).unlink()
                print("PF68 失效模拟单级贴图", target.relative_to(project), flush=True)
        for target, original in repairs.items():
            check_lock()
            _sim_file(target).write_bytes(original)
            print("PF68 恢复模拟快照配置", target.relative_to(project), flush=True)
        check_lock()
        run([godot, "--headless", "--path", project, "--import"], "模拟怪物重新导入")
        check_lock()
        if _sim_repairs(project, gate):
            raise ValueError("模拟怪物重新导入后仍有漂移，停止构建")
    except (ExportError, SystemExit) as exc:
        # 与 build_sim 的失败路径对齐，清除复用索引并阻止发布本次候选。
        raise ValueError(f"模拟怪物导入核对失败：{exc}") from exc


# 网页即使在桌面也走手机档。扩城、樱丘和生活地面已按层离线缩图，不能再把 PC 数组塞进同一分片。
# 在解析 .import 之前选择，避免仅去掉映射却仍打进导入产物；模拟构建的复用签名也走此表。
SHIBUYA_PC_TEXTURES = {
    "textures/hr_trim.png", "textures/hr_sign.png", "textures/hr_sign2.png",
    "textures/hr_sign3.png", "textures/hr_shop.png", "textures/cl_front.webp",
    "textures/ce_surf.webp", "textures/mc_surf.webp", "textures/cl_ground.webp",
}


# PF-182：下面这些图已被 hb_* 取代，脚本里没有任何读取处（boards_atlas、shop_signs 只在 hb_channel、hb_parlor 缺失时兜底）。
# 源图留在工程里，只是不再打进网页包。重新用上某张图时从表里去掉。
SHIBUYA_UNUSED = set("""boards_atlas shop_signs hr_ground hr_wear hr_trim hr_trim_s hr_sign hr_sign_s hr_sign2 hr_sign2_s hr_sign3 hr_sign3_s
    hr_shop hr_shop_s walk_asphalt walk_lane walk_poster walk_shop walk_sign ce_signs cl_minis cl_rides cl_tags
    co_clouds co_leaf co_rock co_signs mc_goods mc_leaf mc_petal mc_sign
    cl_ground cl_ground_s hb_ruts""".split())


def web_excluded(source_dir):
    """网页包不带的涩谷贴图：有手机小图的原图，加上已经没人读的旧图。"""
    textures = source_dir / "textures"
    small = {f"textures/{p.name}" for p in textures.iterdir()
             if p.suffix in (".png", ".webp") and p.with_name(p.stem + "_s" + p.suffix).is_file()}
    small.discard("textures/hb_stock.png")      # 搜点道具的 GLB 直接引用原图，少了它整个道具读不出来（2026-12-30）
    unused = {f"textures/{p.name}" for p in textures.iterdir() if p.suffix in (".png", ".webp") and p.stem in SHIBUYA_UNUSED}
    return SHIBUYA_PC_TEXTURES | small | unused


def plan_pack(project, pack, *, web=True):
    """算出一个包的 pck 文件表 [(包内路径, 源文件)] 和 data 文件列表。返回 (pck_entries, data, errors, warnings)。"""
    pid, pack_dir = pack["id"], Path(pack["dir"])
    entries, data, errors, warnings = [], [], [], []
    # 分片声明独立，实际资源仍从烘焙源读取。映射与缓存都需要原始 res 路径。
    source_dir = Path(pack.get("source_dir", pack_dir))
    excluded = web_excluded(source_dir) if web and source_dir.name == "map_shibuya" else set()
    for rel in pack["files"]:
        if rel in excluded:
            continue
        directory = pack_dir if rel == "pack.json" else source_dir
        source = directory / rel
        if rel.startswith("data/"):
            if (directory / (rel + ".import")).is_file():
                warnings.append(f"{pid}/{rel}：data/ 下的文件被 Godot 导入了，只按原始文件外置，.import 不用")
            data.append(rel)
            continue
        res_path = f"res://content/{directory.name}/{rel}"
        imp = directory / (rel + ".import")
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
    if excluded:
        # 手机分支只按小图路径取资源，源图在但导入被跳过同样不能放行。
        targets = {target for target, _ in entries}
        for rel in sorted(excluded.intersection(pack["files"])):
            large = Path(rel)
            if large.stem in SHIBUYA_UNUSED:
                continue
            small = large.with_stem(large.stem + "_s").as_posix()
            if f"res://content/{source_dir.name}/{small}.import" not in targets:
                errors.append(f"{pid}/{rel}：缺少网页使用的小图映射 {small}.import")
    return entries, data, errors, warnings


def pack_with_python(jobs):
    # 只传路径，避免下一包的资源读完前还持有上一包的全部字节。
    writer = load_module(HERE / "make_test_pck.py")["write_pck_paths"]
    for job in jobs:
        files = [(target.removeprefix("res://"), source) for target, source in job["files"]]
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


# 只收已核过流读边界的纯网格。高度、碰撞等文件可能按压缩字节绑定点表来源，不能按后缀通改。
# 重烘后先复验切片和压缩收益，再更新源摘要。模拟构建的缓存指纹已包含此脚本及各包的输入文件。
MESH_GZIP = {
    "map_nyc/data/bldg_mesh.bin.gz": "390c2d2a00c22d6909045fd36176b36e478e2f36db18c4f453ee07fa8f112863",
    "map_nyc/data/filler_mesh.bin.gz": "555e96951b9842437c0bc4a2ea3087c366f780c5281f01be4399582219ed1277",
    "map_tokyo_tower/data/bldg_mesh.bin.gz": "79904d036de94b0c9d270bdc223448238943183ababdc36cddbc3a4f4b97915b",
    "map_tokyo_tower/data/detail_mesh.bin.gz": "d33b612e2cc1071b06e7bdee4475f01f0a79cc1331fef4a498dd30aa47124fae",
    "map_tokyo_tower/data/filler_mesh.bin.gz": "276f1bec98916615be3fb84e8fb00db6fe6088348ac7918fc5887f0dad492d04",
    "map_tokyo_tower/data/tower_mesh.bin.gz": "dedfb9f54a6938f50aeb3bf87a94bb9584304faec2b67eab235752a46b4dc905",
}


# 压缩后的输入边界会影响环形缓冲占用。只采用逐通道实测过的字节流，换库后输出改变就沿用原文件。
# 重烘时先用 pf68_gzip_check.py 核实分块读回与容量，再更新来源和产物的两组摘要。
MESH_VERIFIED = {
    "map_nyc/data/bldg_mesh.bin.gz": "12487cee1248d963df0aa4a486696d5b9073a6091045bd1279b97169dc9ebe42",
    "map_nyc/data/filler_mesh.bin.gz": "e0b74b4b196c86895b036ae59e35d3ca1f7db9a8461affb660dcada7433940c0",
    "map_tokyo_tower/data/bldg_mesh.bin.gz": "d138692a7db0dc0524b57f1b7d820c7ac508df9f3614f7f0f41c78af7760d6f4",
    "map_tokyo_tower/data/detail_mesh.bin.gz": "ae50afcfecdf07ef71834885cffa1e388ea112df5fffcfedacb0015fc00a231d",
    "map_tokyo_tower/data/filler_mesh.bin.gz": "cafc50d16ae7ab45a6e79b11a05ec02b07160ddf30e3c93f7329e96a2b1c3379",
    "map_tokyo_tower/data/tower_mesh.bin.gz": "8ad221926e20a4f210aaa5fd030a35d3f8bccb0a7acd6135eaaffd8098df8ed2"
}


def mesh_stats(path, writer=None):
    # 单流解码同时核对尾部校验码和长度。限制每批解压量，避免纽约楼体整份展开后又复制一份。
    decoder = zlib.decompressobj(31)
    payload = hashlib.sha256()
    outer = zlib.compressobj(9, wbits=-15)  # 与候选 ZIP 的原始 DEFLATE 载荷口径一致
    size = 0
    with path.open("rb") as source:
        for block in iter(lambda: source.read(64 << 10), b""):
            size += len(outer.compress(block))
            while block:
                plain = decoder.decompress(block, 128 << 10)
                if decoder.unused_data:
                    raise ValueError("含拼接流或尾随字节")
                payload.update(plain)
                if writer is not None:
                    writer.write(plain)
                block = decoder.unconsumed_tail
    if not decoder.eof:
        raise ValueError("缺少完整 gzip 尾部")
    return payload.digest(), size + len(outer.flush())


def compact_mesh(name, source, dest):
    expected = MESH_GZIP.get(name)
    if not expected or GATE_MOD["file_sha256"](source) != expected:
        return False
    # 只写新建的暂存副本。文件名和时间戳不参与 gzip 头，避免临时路径或构建时刻改变包版本。
    # 纽约完整楼的第 9 级流在 4 KiB 输入时曾积压 1119460 字节，第 8 级实测峰值 895095，低于原有 1 MiB。
    level = 8 if name == "map_nyc/data/bldg_mesh.bin.gz" else 9
    start = time.perf_counter()
    try:
        with dest.open("xb") as output, gzip.GzipFile(filename="", mode="wb", fileobj=output,
                                                       compresslevel=level, mtime=0) as writer:
            original, old_zip = mesh_stats(source, writer)
        if GATE_MOD["file_sha256"](dest) != MESH_VERIFIED.get(name):
            print(f"  保留原文件 {name}：压缩流与已核实的分段边界不一致")
            return False
        candidate, new_zip = mesh_stats(dest)
    except (ValueError, zlib.error) as exc:
        print(f"  保留原文件 {name}：{exc}")
        return False
    saved = source.stat().st_size - dest.stat().st_size
    # 原清单按导出的文件生成。两层均变小且解压正文完全一致，才允许改变下载摘要和版本。
    if original != candidate or saved <= 0 or new_zip >= old_zip:
        print(f"  保留原文件 {name}：正文校验或双层收益未通过")
        return False
    print(f"  网格 {name}：下载减少 {saved:,} B，ZIP 载荷减少 {old_zip - new_zip:,} B，"
          f"{time.perf_counter() - start:.2f} 秒")
    return True


def export_packs(args, project, packs, out):
    content_root = out / GATE_MOD["CONTENT_DIR"]
    if "map_shibuya" in packs:
        # PF-182：进房要用的地形、楼号是离线算好的，导出包里没有脚本源码可比，过期了只能在打包前拦
        bake = Path(__file__).resolve().parents[1] / "perf/bs4s_room_bake.py"
        if subprocess.run([sys.executable, "-I", "-X", "utf8", str(bake), "--check"]).returncode:
            raise ExportError("涩谷进房现成结果过期，先跑 _tasks/perf/bs4s_room_bake.py")
    plans, errors, warnings = {}, [], []
    for pid in sorted(packs):
        # --skip-main 的模拟包用默认 Web 预设，显式选用原生预设时仍保留全部贴图。
        entries, data, errs, warns = plan_pack(project, packs[pid], web=args.preset in ("Web", "Web Sim Test"))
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
            # 生活数据沿用烘焙位置，下载键和缓存仍使用分片自己的包名与版本。
            source = Path(packs[pid].get("source_dir", packs[pid]["dir"])) / rel
            # 调试、未验证的源或压缩不划算时，沿用逐字节复制，覆盖未通过核验的暂存候选。
            if args.debug or not compact_mesh(f"{pid}/{rel}", source, dest):
                shutil.copy2(source, dest)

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
    old = {}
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
    # 独立分片按内容版本绑定同一次导出的清单。不能用地图几何版本代替纹理版本。
    group = (GATE_MOD["SHIBUYA"], *GATE_MOD["SHIBUYA_PARTS"])
    if any(pid in packs for pid in group):
        # 向旧站点增量导出别的地图时，不能把缺片或版本不符的旧清单重新签成合法组合。
        if not all(pid in exported for pid in group):
            versions = old.get("shibuya_versions")
            if (not isinstance(versions, dict) or set(versions) != set(group)
                    or any(not isinstance(packs.get(pid), dict) or not packs[pid].get("version")
                           or packs[pid]["version"] != versions[pid] for pid in group)):
                raise ExportError("旧清单涩谷分片缺失或版本不符，请将 map_shibuya 加入 --packs 重新导出")
        manifest["shibuya_versions"] = {pid: packs[pid]["version"] for pid in group}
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
    parser.add_argument("--packs", default="", help="导出这些包（逗号分隔）及其依赖，清单里无关包的条目保留")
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
        # 单图增量导出也要带上该图共用的怪物组。只更新依赖闭包，不能误删旧清单的无关玩法。
        pending = list(wanted)
        # 增量出包也要同时核对整组来源，避免新核心误配上次的表现包。这不是下载依赖。
        city = {GATE_MOD["SHIBUYA"], *GATE_MOD["SHIBUYA_PARTS"]}
        if city.intersection(wanted):
            pending.extend(sorted(city))
        selected = set()
        while pending:
            pid = pending.pop()
            if pid not in selected:
                selected.add(pid)
                pending.extend(packs[pid]["deps"])
        packs = {pid: pack for pid, pack in packs.items() if pid in selected}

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
