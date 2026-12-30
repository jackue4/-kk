"""检查 Web 导出，任一项失败退出 1。

用法：
  python -I _tasks/web_mem/web_release_check.py <导出目录> [--prev-pck <字节数或上次的 .pck 路径>] [--allow-growth]
         [--require-content] [--content-on-cdn] [--project <工程目录>] [--no-source-scan]
  python -I _tasks/web_mem/web_release_check.py <导出目录> --content-only [--require-content] [--project …]
  python -I _tasks/web_mem/web_release_check.py --source-only [--project <工程目录>]     ← 提交前也能跑
--prev-pck 可传发布记录中的字节数，或从当前目录解析的旧包路径。
增长达到 5 MB（5,000,000 字节）时须在发布记录说明原因，可加 --allow-growth 放行。
PCK 文件表不可读时跳过地图资源和内容隔离检查，仍会报告音频检查和包体结果。

内容包门禁（PF-61；资源分包方案 3.1、3.2、4.1、6.3 节，性能开发规范 §3.10）：
1. 主包隔离：index.pck 的文件表（用 _tasks/content_pack/pck_stats.py 解析，导入产物经包内 .import / .remap
   映射回源路径）里不能有 content/ 下的源文件。
2. 内容清单：content_manifest.json 列出的每个文件都要在、字节数和 SHA-256 都对得上；version 必须等于按文件
   重算的整包哈希；依赖方向合规、依赖存在、不成环。没有清单时跳过（加 --require-content 改为失败）。
3. 数量和大小：单包文件数 ≤ 200，单包 pck ≤ 16 MiB，导出目录折算的平台 ZIP 条目不到 2000 − 200 的余量线
   （内容包放 CDN 时加 --content-on-cdn，content/ 不计入 ZIP）。
4. 源码扫描（--project，缺省为本脚本所在的工程）：
   - 主包 .gd 不能 preload / extends content/ 下的资源，.tscn / .tres 不能用 ext_resource 引用 content/，
     着色器不能 #include content/（_tasks/、addons/、content/ 自身和带 .gdignore 的目录不扫）；
   - content/ 下每个包：pack.json 合法、id 等于目录名、依赖方向（map_/level_ → common_/mob_，mob_ → common_，
     common_ → common_）、依赖存在且不成环、没有脚本、文件都在固定子目录、源文件数 ≤ 200；
   - 三图旧数据目录（assets/ 下的 nyc、sfgate、tokyo_tower）不能重新出现文件，运行时脚本、着色器、场景、
     烘焙脚本（含 _tasks/）和导出预设也不能再写这些路径，注释与说明字符串不算（PF-108）。
样本自检：python -I _tasks/web_mem/test_release_check.py
"""
import argparse
import hashlib
import json
import os
import re
import runpy
import struct
import sys
import tokenize
from pathlib import Path

# 发布记录按十进制 MB 显示包体，用字节比较避免显示舍入影响门禁。
GROWTH_LIMIT = 5_000_000

# ---- 内容包约定（与 scripts/content/content_pack.gd、资源分包方案 3.1 / 3.2 / 4.1 节一致） ----
MANIFEST_NAME = "content_manifest.json"
MANIFEST_FORMAT = 1
CONTENT_DIR = "content"
PACK_FILE = "pack.json"
PACK_PREFIXES = ("map_", "level_", "mob_", "common_")
ALLOWED_DEPS = {
    "map_": ("common_", "mob_"),
    "level_": ("common_", "mob_"),
    "mob_": ("common_",),
    "common_": ("common_",),
}
SUBDIRS = ("scenes", "models", "textures", "materials", "audio", "shaders", "data")
KINDS = ("data", "pck", "mixed")
LOADS = ("required", "stream")
# 单包文件数上限（方案 3.1 节约定 5、规范 §3.10 第 6 条，初值）
PACK_FILE_LIMIT = 200
# 单个美术 pck 上限（方案 6.1 节、规范 §2.4，初值 16 MB；按 MiB 算，和 PF-60 的测试包同口径）
PCK_ART_LIMIT = 16 * 1024 * 1024
# 平台 ZIP 条目上限 2000（方案 6.3 节、RS-01），留 200 条余量：到 1800 就拦，给服务端和平台文件留位置
ZIP_ENTRY_LIMIT = 2000
ZIP_ENTRY_MARGIN = 200
# 平台 ZIP 里导出目录之外的固定条目：manifest.json、package-lock.json、src/、src/client/、src/server/、server.mjs
ZIP_FIXED_ENTRIES = 6
# 源文件计数时不算的旁车文件
SIDE_SUFFIXES = (".import", ".uid")
SCRIPT_SUFFIXES = (".gd", ".cs")
# 源码扫描跳过的顶层目录：不进主包的（导出预设 exclude_filter）、内容包自身
SCAN_SKIP_TOP = {"content", "_tasks", "addons", "_shots", "_ref", "_refs", "reports", "research_notes", "diagrams"}
SCAN_SUFFIXES = (".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc")
CONTENT_REF = "res://content/"
# 已迁进内容包的三图旧数据目录。合并地图作者的提交时，写旧路径的代码会无冲突地混进来，靠这里拦住。
MOVED_MAPS = {"nyc": "map_nyc", "sfgate": "map_sfgate", "tokyo_tower": "map_tokyo_tower"}
_MOVED = "|".join(MOVED_MAPS)
# 一种是整段路径，一种是 os.path.join / pathlib 逐段拼接，后者允许跨行。
MOVED_RE = re.compile(
    rf"""(?<!\w)assets[/\\]+(?:{_MOVED})(?!\w)|["']assets[/\\]?["']\s*[,/]\s*["'](?:{_MOVED})(?!\w)""", re.IGNORECASE)
MOVED_SUFFIXES = SCAN_SUFFIXES + (".py", ".cfg")
# 本门禁和它的用例要写出旧路径，不查自己。
MOVED_SKIP = {"_tasks/web_mem/web_release_check.py", "_tasks/web_mem/test_release_check.py"}
PRELOAD_RE = re.compile(r"""\bpreload\s*\(\s*["']res://content/""")
EXTENDS_RE = re.compile(r"""^\s*extends\s+["']res://content/""")
EXT_RESOURCE_RE = re.compile(r"""^\s*\[ext_resource\b[^\]]*\bpath\s*=\s*"res://content/""")
INCLUDE_RE = re.compile(r"""^\s*#\s*include\s+["']res://content/""")
NAME_RE = re.compile(r"[a-z0-9_]+")
VERSION_RE = re.compile(r"[0-9a-f]{16}")
SHA256_RE = re.compile(r"[0-9a-f]{64}")

DEFAULT_PROJECT = Path(__file__).resolve().parents[2]


def check_audio(directory):
    # -I 下脚本目录不会进入模块搜索路径，按文件载入也避免在仓库生成缓存。
    patch_script = Path(__file__).with_name("patch_index_js.py")
    check_audio_patch = runpy.run_path(str(patch_script))["check_audio_patch"]
    try:
        source = (directory / "index.js").read_text(encoding="utf-8")
    except (OSError, UnicodeError) as exc:
        print(f"失败 index.js 音频补丁：无法读取 index.js（{exc}）")
        return False
    status, message = check_audio_patch(source)
    print(f"{'通过' if status == 0 else '失败'} index.js 音频补丁：{message}")
    return status == 0


def find_pck(directory):
    # index.js 对应的主包优先，避免同一目录中的旧包被拿来比较。
    index_pck = directory / "index.pck"
    if index_pck.is_file():
        return index_pck
    candidates = [
        path for path in directory.iterdir()
        if path.suffix.lower() == ".pck" and path.is_file()
    ]
    if not candidates:
        raise ValueError("导出目录里没有 .pck")
    if len(candidates) != 1:
        raise ValueError("导出目录里有多个 .pck，无法确认主包")
    return candidates[0]


def previous_size(value):
    try:
        size = int(value)
    except ValueError:
        path = Path(value)
        if path.suffix.lower() != ".pck" or not path.is_file():
            raise ValueError(f"上次的 .pck 文件不可用（{value}）") from None
        return path.stat().st_size
    if size < 0:
        raise ValueError("上次 PCK 字节数不能为负数")
    return size


def check_size(pck, size, previous, allow_growth):
    current = f"{pck.name} 为 {size:,} 字节"
    if previous is None:
        print(f"跳过 PCK 增长检查：{current}，未提供 --prev-pck")
        return True
    try:
        baseline = previous_size(previous)
    except (OSError, ValueError) as exc:
        print(f"失败 PCK 大小：{current}，{exc}")
        return False

    growth = size - baseline
    comparison = f"{current}，上次 {baseline:,} 字节，变化 {growth:+,} 字节"
    if growth >= GROWTH_LIMIT:
        if allow_growth:
            print(f"通过 PCK 大小：{comparison}，已用 --allow-growth 放行，需在发布记录说明原因")
            return True
        print(f"失败 PCK 大小：{comparison}，增长达到 5 MB，需在发布记录说明原因")
        return False
    print(f"通过 PCK 大小：{comparison}")
    return True


def pck_paths(pck, size):
    # 沿用 pck_patch.py 的目录布局，通过目录偏移直接读文件表，跳过资源正文。
    with pck.open("rb") as pack:
        magic, version, _, _, _, flags, _, directory = struct.unpack("<4s5I2Q", pack.read(40))
        if magic != b"GDPC":
            raise ValueError("缺少 GDPC 文件头")
        if version not in (3, 4):
            raise ValueError(f"PCK 格式 {version} 未验证")
        if flags & 1:
            raise ValueError("PCK 文件表已加密")
        if not 104 <= directory <= size - 4:
            raise ValueError("PCK 文件表偏移无效")
        pack.seek(directory)
        count, = struct.unpack("<I", pack.read(4))
        for _ in range(count):
            length, = struct.unpack("<I", pack.read(4))
            # 长度异常时停止扫描，避免误把包内大块数据读成路径。
            if not 0 < length <= min(64 * 1024, size - pack.tell() - 36):
                raise ValueError("PCK 文件表中的路径长度无效")
            name = pack.read(length).rstrip(b"\0").decode("utf-8")
            if not name or "\0" in name:
                raise ValueError("PCK 文件表中存在无效路径")
            # 每项路径后是偏移、大小、校验值、标记，共 36 字节。
            pack.seek(36, 1)
            yield name


def is_external_map_asset(name):
    parts = name.replace("\\", "/").removeprefix("res://").lower().split("/")
    # 三图数据已外置到 content/，防止重新烘焙或合并时悄悄回流到首包。
    if len(parts) >= 3 and parts[0] == "assets" and parts[1] in MOVED_MAPS:
        return True
    if parts[0] != "maps" or len(parts) < 2:
        return False
    if "regions" in parts[1:-1]:
        return True
    # Godot 的 .import 条目保留源路径，可据此识别已导入的地图预览图。
    filename = parts[-1].removesuffix(".import")
    stem, _, suffix = filename.rpartition(".")
    return suffix in ("png", "jpg", "jpeg", "webp") and (
        "preview" in parts[1:-1] or stem == "preview" or stem.startswith(("preview_", "preview-"))
    )


def check_map_assets(pck, size):
    try:
        matches = [name for name in pck_paths(pck, size) if is_external_map_asset(name)]
    except (OSError, ValueError, struct.error) as exc:
        print(f"跳过 PCK 地图资源：无法读取文件表（{exc}）")
        return True
    if matches:
        print(f"失败 PCK 地图资源：发现 {len(matches)} 个应外置的地图数据、区域包或预览图")
        for name in matches[:5]:
            print(f"  {name}")
        return False
    print("通过 PCK 地图资源：已核对三图数据、区域包和预览图")
    return True


# ======================================================================
# 内容包门禁（PF-61）
# ======================================================================

def name_ok(pid):
    prefix = prefix_of(pid)
    return bool(prefix) and len(pid) > len(prefix) and NAME_RE.fullmatch(pid) is not None


def prefix_of(pid):
    for prefix in PACK_PREFIXES:
        if pid.startswith(prefix):
            return prefix
    return ""


def dep_allowed(owner, dep):
    po, pd = prefix_of(owner), prefix_of(dep)
    if not po or not pd or owner == dep:
        return False
    return pd in ALLOWED_DEPS.get(po, ())


def rel_ok(rel):
    # 包内相对路径：非空、正斜杠、不以 / 开头、不含 . / ..、不带协议头（与 content_pack.gd 的 rel_ok 一致）。
    if not isinstance(rel, str) or not rel or rel.startswith("/") or "\\" in rel or "://" in rel:
        return False
    return all(seg not in ("", ".", "..") for seg in rel.split("/"))


def in_subdir(rel):
    if rel == PACK_FILE:
        return True
    return "/" in rel and rel.split("/", 1)[0] in SUBDIRS


def file_sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as source:
        for block in iter(lambda: source.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def content_version(files):
    """整包内容哈希（方案 4.1 节 version）：按路径排序后对「路径、字节数、SHA-256」求 SHA-256，取前 16 位。
    导出脚本写清单和门禁复核共用这一个函数，避免两边算法分叉。"""
    digest = hashlib.sha256()
    for item in sorted(files, key=lambda f: f["path"]):
        digest.update(f"{item['path']}\t{item['bytes']}\t{item['sha256']}\n".encode("utf-8"))
    return digest.hexdigest()[:16]


def find_cycles(graph):
    """graph: {id: [dep…]}，返回成环的包名（排序后）。只看存在的节点。"""
    state, cyclic = {}, set()

    def visit(node, stack):
        state[node] = 1
        stack.append(node)
        for dep in graph.get(node, ()):
            if dep not in graph:
                continue
            if state.get(dep) == 1:
                cyclic.update(stack[stack.index(dep):])
            elif state.get(dep) is None:
                visit(dep, stack)
        stack.pop()
        state[node] = 2

    for node in sorted(graph):
        if state.get(node) is None:
            visit(node, [])
    return sorted(cyclic)


def _str_list(raw, key, tag, errors):
    value = raw.get(key, [])
    if not isinstance(value, list) or not all(isinstance(v, str) for v in value):
        errors.append(f"{tag}：{key} 必须是字符串数组")
        return []
    return list(value)


# 同一张地图的烘焙器、调试入口和 Godot 导入缓存都依赖原始路径。只改变导出归属，
# 不复制源资源、不改 UID。各片都是独立根包，依赖表不能把未启用的表现带回核心。
SHIBUYA = "map_shibuya"
SHIBUYA_PARTS = ("map_shibuya_ext", "map_shibuya_life", "map_shibuya_hero",
                 "map_shibuya_kit", "map_shibuya_bay", "map_shibuya_port")

# PF-182：hb_* 贴图和晴湾数据按读取方分片，联机核心房只取第一行。新增 hb_* 必须在这里登记，漏登记直接报错，
# 否则会默默进核心包，再次把核心包撑过单包上限。名字不带后缀，手机小图 <名字>_s 跟着原图走。
SHIBUYA_ART = {
    SHIBUYA: "center crosslight channel parlor swatches roadbed ruts passage grain market",
    "map_shibuya_hero": "metal neon walk_poster walk_shop walk_sign",
    "map_shibuya_life": "labels spoke motor cargo",
    "map_shibuya_kit": "kit botany bill inlay wards goods petals machi cliff south seal strand deciduous field air ridge port bounce_map",
    "map_shibuya_bay": "arcadia bays folio festival isle park platform gardens bloom coast way zones lanes tidelight terminal",
    "map_shibuya_port": "girder hama incline iris tide grove spring stock bv_canopy bv_signs",
}
SHIBUYA_ART_OWNER = {f"hb_{key}": pid for pid, keys in SHIBUYA_ART.items() for key in keys.split()}
# 联机核心房也读 hb_retail（门面边界）、hb_spans（远处停车外壳）、hb_grade（地面合批），这三份留在核心。
SHIBUYA_DATA = {
    "map_shibuya_life": ["life.bin", "urban_drive.bin"],
    "map_shibuya_hero": ["walk.bin"],
    "map_shibuya_bay": ["haru_dress.bin", "haru_finish.bin", "hb_boulevard.bin", "hb_caps.bin", "hb_center.bin", "hb_city.bin",
                        "hb_fair.bin", "hb_festival.bin", "hb_field.bin", "hb_girder.bin", "hb_hama.bin", "hb_hills.bin",
                        "hb_incline.bin", "hb_kerb.bin", "hb_lod.bin", "hb_platform.bin", "hb_plaza.bin", "hb_rim.bin",
                        "hb_summit.bin", "hb_tide.bin", "hb_trails.bin"],
}
SHIBUYA_DATA_OWNER = {f"data/{name}": pid for pid, names in SHIBUYA_DATA.items() for name in names}


def shibuya_owner(rel):
    if rel in SHIBUYA_DATA_OWNER:
        return SHIBUYA_DATA_OWNER[rel]
    if rel.startswith("textures/hb_"):
        return SHIBUYA_ART_OWNER.get(Path(rel).stem.removesuffix("_s"), "")
    if rel.startswith("textures/cl_"):
        return "map_shibuya_life"
    if rel.startswith(("textures/hr_trim", "textures/hr_sign", "textures/hr_shop")):
        return "map_shibuya_hero"
    if rel.startswith(("textures/ce_", "textures/mc_", "textures/co_", "textures/cu_")):
        return "map_shibuya_ext"
    return SHIBUYA


def split_shibuya(packs, errors):
    if SHIBUYA not in packs:
        return
    core = packs[SHIBUYA]
    for pid in SHIBUYA_PARTS:
        part = packs.get(pid)
        if not part or part["deps"] or part["files"] != [PACK_FILE]:
            errors.append(f"{pid}：缺少分片声明，或出现额外依赖、重复的烘焙源")
            return
        part["source_dir"] = core["dir"]
    original = core["files"]
    core["files"] = []
    for rel in original:
        owner = shibuya_owner(rel)
        if not owner:
            errors.append(f"map_shibuya/{rel}：没有登记归哪个分片，先补 web_release_check.py 的 SHIBUYA_ART")
            continue
        packs[owner]["files"].append(rel)
    for pid in SHIBUYA_PARTS:
        part = packs[pid]
        required = [f"data/{name}" for name in SHIBUYA_DATA.get(pid, [])]
        if (len(part["files"]) <= 1 or len(part["files"]) > PACK_FILE_LIMIT
                or sorted(part["required"]) != sorted(required) or not set(required).issubset(part["files"])):
            errors.append(f"{pid}：分片为空、超限或必取文件不符")
    stray = sorted(set(core["required"]) & set(SHIBUYA_DATA_OWNER))
    if stray:
        errors.append(f"map_shibuya：{', '.join(stray)} 只能由所属分片按需获取")


def scan_content(project):
    """扫工程里的 content/<包>/，返回 (packs, errors, warnings)。
    packs[id] = {id, dir, deps, required, warmup, kind, map_version, files}；files 是相对包目录的源文件
    （含 pack.json，不含 .import / .uid 旁车和 .md 说明）。导出脚本和门禁共用。"""
    root = Path(project) / CONTENT_DIR
    packs, errors, warnings = {}, [], []
    if not root.is_dir():
        return packs, errors, warnings
    for pack_dir in sorted(p for p in root.iterdir() if p.is_dir() and not p.name.startswith(".")):
        pid = pack_dir.name
        tag = f"content/{pid}"
        if not name_ok(pid):
            errors.append(f"{tag}：包名不合法（要带 map_ / level_ / mob_ / common_ 前缀，只用小写字母、数字、下划线）")
        pack_json = pack_dir / PACK_FILE
        if not pack_json.is_file():
            errors.append(f"{tag}：缺 pack.json")
            continue
        try:
            raw = json.loads(pack_json.read_text(encoding="utf-8-sig"))
        except (OSError, UnicodeError, ValueError) as exc:
            errors.append(f"{tag}：pack.json 解析失败（{exc}）")
            continue
        if not isinstance(raw, dict):
            errors.append(f"{tag}：pack.json 顶层必须是对象")
            continue
        if raw.get("id") != pid:
            errors.append(f"{tag}：pack.json 的 id「{raw.get('id')}」与目录名不一致")
        deps = _str_list(raw, "deps", tag, errors)
        required = _str_list(raw, "required", tag, errors)
        warmup = _str_list(raw, "warmup", tag, errors)
        for key, values in (("required", required), ("warmup", warmup)):
            for rel in values:
                if not rel_ok(rel) or not in_subdir(rel):
                    errors.append(f"{tag}：{key} 路径「{rel}」不合法或不在固定子目录")
        for dep in deps:
            if not dep_allowed(pid, dep):
                errors.append(f"{tag}：依赖 {dep} 违反依赖方向（map_/level_ → common_/mob_，mob_ → common_，common_ → common_）")
        kind = raw.get("kind", "")
        if kind not in ("",) + KINDS:
            errors.append(f"{tag}：kind「{kind}」不是 data / pck / mixed")
            kind = ""
        map_version = raw.get("map_version", "")
        if isinstance(map_version, (int, float)) and not isinstance(map_version, bool):
            map_version = str(map_version)
        if not isinstance(map_version, str):
            errors.append(f"{tag}：map_version 必须是字符串")
            map_version = ""
        files = []
        for path in sorted(pack_dir.rglob("*")):
            if not path.is_file():
                continue
            rel = path.relative_to(pack_dir).as_posix()
            if any(part.startswith(".") for part in rel.split("/")):
                continue
            low = rel.lower()
            if low.endswith(SIDE_SUFFIXES) or low.endswith(".md") or ".bak" in low:
                continue
            if low.endswith(SCRIPT_SUFFIXES):
                errors.append(f"{tag}：{rel} 是脚本，脚本不进内容包（规范 §3.10 第 8 条，放主包 scripts/）")
                continue
            if not in_subdir(rel):
                errors.append(f"{tag}：{rel} 不在固定子目录（{' / '.join(SUBDIRS)}）里")
                continue
            files.append(rel)
        packs[pid] = {
            "id": pid, "dir": pack_dir, "deps": deps, "required": required, "warmup": warmup,
            "kind": kind, "map_version": map_version, "files": files,
        }
    split_shibuya(packs, errors)
    # 涩谷的烘焙源集中在一个目录，上限按拆开后每个包实际带的文件算。
    for pid, pack in packs.items():
        if len(pack["files"]) > PACK_FILE_LIMIT:
            errors.append(f"content/{pid}：源文件 {len(pack['files'])} 个，超过单包上限 {PACK_FILE_LIMIT}（按片区拆包，或把区块小文件合并）")
        for dep in pack["deps"]:
            if dep not in packs:
                errors.append(f"content/{pid}：依赖的内容包 {dep} 不存在")
    cyclic = find_cycles({pid: pack["deps"] for pid, pack in packs.items()})
    if cyclic:
        errors.append(f"内容包依赖成环：{', '.join(cyclic)}")
    return packs, errors, warnings


def _strip_gd_comment(line):
    # 去掉行尾注释，引号里的 # 不算；足够应付「注释里提到 preload(content)」这类误报。
    quote = ""
    escaped = False
    for i, ch in enumerate(line):
        if escaped:
            escaped = False
        elif ch == "\\" and quote:
            escaped = True
        elif quote:
            if ch == quote:
                quote = ""
        elif ch in ("'", '"'):
            quote = ch
        elif ch == "#":
            return line[:i]
    return line


def classify_ref(suffix, line):
    if suffix == ".gd":
        code = _strip_gd_comment(line)
        if PRELOAD_RE.search(code):
            return "preload"
        if EXTENDS_RE.search(code):
            return "extends"
        return None
    if suffix in (".tscn", ".tres"):
        return "ext_resource" if EXT_RESOURCE_RE.search(line) else None
    if suffix in (".gdshader", ".gdshaderinc"):
        return "#include" if INCLUDE_RE.search(line) else None
    return None


def scan_main_refs(project):
    """静态扫主包源码里对 content/ 的直接引用，返回 [(相对路径, 行号, 类型, 行文本)]。
    Content.ensure 之后的 load(...) / Content.load_res(...) 是允许的写法，不算违规。"""
    project = Path(project)
    hits = []
    for root, dirs, files in os.walk(project):
        here = Path(root)
        if here != project and (here / ".gdignore").exists():
            dirs[:] = []
            continue
        top = here == project
        dirs[:] = sorted(d for d in dirs if not d.startswith(".") and not (top and d in SCAN_SKIP_TOP))
        for name in sorted(files):
            suffix = os.path.splitext(name)[1].lower()
            if suffix not in SCAN_SUFFIXES or ".bak" in name.lower():
                continue
            path = here / name
            try:
                text = path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            if CONTENT_REF not in text:
                continue
            for number, line in enumerate(text.splitlines(), 1):
                if CONTENT_REF not in line:
                    continue
                kind = classify_ref(suffix, line)
                if kind:
                    hits.append((path.relative_to(project).as_posix(), number, kind, line.strip()[:160]))
    return hits


def _blank(text):
    # 抹掉内容但留住换行，命中位置仍能换算成原文件行号。
    return re.sub(r"[^\n]", " ", text)


def _python_code(text):
    """去掉注释和独立成句的说明字符串；语法不完整时退回原文，宁可多报。"""
    lines = text.splitlines(keepends=True)
    starts = [0]
    for line in lines:
        starts.append(starts[-1] + len(line))
    try:
        tokens = [t for t in tokenize.generate_tokens(iter(lines + [""]).__next__) if t.type != tokenize.NL]
    except (tokenize.TokenError, SyntaxError):
        return text
    breaks = (tokenize.NEWLINE, tokenize.INDENT, tokenize.DEDENT)
    spans = [t for t in tokens if t.type == tokenize.COMMENT]
    code = [t for t in tokens if t.type != tokenize.COMMENT]
    for i, token in enumerate(code):
        if token.type == tokenize.STRING and (i == 0 or code[i - 1].type in breaks) \
                and code[i + 1].type in (tokenize.NEWLINE, tokenize.ENDMARKER):
            spans.append(token)
    for token in spans:
        begin = starts[token.start[0] - 1] + token.start[1]
        end = starts[token.end[0] - 1] + token.end[1]
        text = text[:begin] + _blank(text[begin:end]) + text[end:]
    return text


def _code_only(suffix, text):
    if suffix == ".py":
        return _python_code(text)
    if suffix == ".gd":
        return "\n".join(_strip_gd_comment(line) for line in text.split("\n"))
    if suffix in (".gdshader", ".gdshaderinc"):
        # 字符串里的 res:// 也带双斜杠，先匹配字符串再匹配注释。
        return re.sub(r'"[^"\n]*"|//[^\n]*|/\*.*?\*/',
                      lambda m: m[0] if m[0].startswith('"') else _blank(m[0]), text, flags=re.DOTALL)
    return text


def scan_moved_maps(project):
    """三图旧目录：返回（重新出现的文件, [(相对路径, 行号, 行文本)]）。"""
    project = Path(project)
    files = [p.relative_to(project).as_posix() for old in MOVED_MAPS
             for p in sorted((project / "assets" / old).rglob("*")) if p.is_file()]
    hits = []
    for root, dirs, names in os.walk(project):
        here = Path(root)
        # 备份副本和第三方插件不参与运行与烘焙。_tasks 要查，所以不看 .gdignore。
        dirs[:] = sorted(d for d in dirs if not d.startswith((".", "backup_"))
                         and d not in ("node_modules", "__pycache__")
                         and not (here == project and d in SCAN_SKIP_TOP - {"_tasks"}))
        for name in sorted(names):
            suffix = os.path.splitext(name)[1].lower()
            path = here / name
            rel = path.relative_to(project).as_posix()
            if suffix not in MOVED_SUFFIXES or ".bak" in name.lower() or rel in MOVED_SKIP:
                continue
            text = path.read_bytes().decode("utf-8", errors="replace").replace("\r\n", "\n")
            if not MOVED_RE.search(text):
                continue
            lines = text.split("\n")
            # 行尾注释可能被截短，行列都按去注释后的文本算，行数与原文一致。
            code = _code_only(suffix, text)
            for match in MOVED_RE.finditer(code):
                number = code.count("\n", 0, match.start()) + 1
                # 场景和预设的单行可能很长，从命中处附近截取。
                column = match.start() - (code.rfind("\n", 0, match.start()) + 1)
                hits.append((rel, number, lines[number - 1][max(0, column - 60):column + 80].strip()))
    return files, hits


def check_moved_maps(project):
    files, hits = scan_moved_maps(project)
    if not files and not hits:
        print("通过 三图旧目录：assets/ 下没有回流文件，代码没有旧路径")
        return True
    print(f"失败 三图旧目录：{len(files)} 个回流文件、{len(hits)} 处旧路径（数据在 content/map_*/data/，运行时经 Content 取路径）")
    for rel in files[:20]:
        print(f"  {rel} 应在 content/{MOVED_MAPS[rel.split('/')[1]]}/data/")
    for rel, number, text in hits[:20]:
        print(f"  {rel}:{number} {text}")
    return False


def check_source(project):
    if project is None:
        print("跳过 源码扫描：没找到工程目录（用 --project 指定含 project.godot 的目录）")
        return True
    hits = scan_main_refs(project)
    if hits:
        print(f"失败 主包引用 content/：{len(hits)} 处 preload / 场景直接引用（规范 §3.10 第 4 条：先 Content.ensure，再 load 或 Content.load_res）")
        for rel, number, kind, text in hits[:10]:
            print(f"  {rel}:{number} [{kind}] {text}")
        refs_ok = False
    else:
        print("通过 主包引用 content/：没有 preload / extends / ext_resource / #include 指向 content/")
        refs_ok = True
    refs_ok = check_moved_maps(project) and refs_ok
    packs, errors, _ = scan_content(project)
    if errors:
        print(f"失败 内容包源目录：{len(errors)} 个问题")
        for message in errors[:20]:
            print(f"  {message}")
        return False
    print(f"通过 内容包源目录：{len(packs)} 个包，pack.json、依赖方向、脚本、子目录、文件数均合规")
    return refs_ok


def load_pck_stats():
    # 用 PF-60 的 pck_stats.py 解析文件表，并靠包里的 .import / .remap 把导入产物映射回源路径。
    sys.dont_write_bytecode = True  # 不在 _tasks 里留 __pycache__
    return runpy.run_path(str(Path(__file__).resolve().parent.parent / "content_pack" / "pck_stats.py"))


def is_content_source(src):
    return src.replace("\\", "/").removeprefix("res://").lower().startswith(CONTENT_DIR + "/")


def check_main_content(pck):
    try:
        stats = load_pck_stats()
        pack = stats["read_pck"](str(pck))
    except SystemExit as exc:  # pck_stats 遇到坏包用 SystemExit 报错
        print(f"跳过 主包内容隔离：无法读取文件表（{exc}）")
        return True
    except (OSError, ValueError, struct.error, UnicodeError) as exc:
        print(f"跳过 主包内容隔离：无法读取文件表（{exc}）")
        return True
    try:
        owner = stats["map_owners"](pack)
        hits = []
        for entry in pack["ents"]:
            source = stats["source_of"](entry["path"], owner)
            if is_content_source(source) or is_content_source(entry["path"]):
                hits.append((entry["path"], source))
    except (OSError, ValueError, struct.error, UnicodeError) as exc:
        print(f"跳过 主包内容隔离：无法读取文件表（{exc}）")
        return True
    finally:
        pack["f"].close()
    if hits:
        print(f"失败 主包内容隔离：{pck.name} 里有 {len(hits)} 项来自 content/（导出预设 exclude_filter 要含 content/*）")
        for path, source in hits[:10]:
            print(f"  {path}" + (f"（源 {source}）" if source != path else ""))
        return False
    print(f"通过 主包内容隔离：{pck.name} 的 {len(pack['ents'])} 项里没有 content/ 下的资源")
    return True


def manifest_root(export_dir, manifest):
    root = manifest.get("root", CONTENT_DIR + "/")
    if not isinstance(root, str) or not rel_ok(root.strip("/")):
        raise ValueError(f"root「{root}」必须是导出目录内的相对路径")
    return export_dir / root.strip("/")


def validate_manifest(manifest, export_dir):
    """返回 (问题列表, 提示列表)。逐文件核对存在、字节数、SHA-256，并复算 version。"""
    problems, notes = [], []
    if not isinstance(manifest, dict):
        return ["顶层必须是对象"], notes
    if manifest.get("format") != MANIFEST_FORMAT:
        problems.append(f"format 应为 {MANIFEST_FORMAT}，实际 {manifest.get('format')!r}")
    packs = manifest.get("packs")
    if not isinstance(packs, dict):
        return problems + ["packs 必须是以包名为键的对象"], notes
    try:
        root = manifest_root(export_dir, manifest)
    except ValueError as exc:
        return problems + [str(exc)], notes
    graph = {}
    for pid, pack in sorted(packs.items()):
        if not isinstance(pack, dict):
            problems.append(f"{pid}：条目必须是对象")
            continue
        if pack.get("id") != pid or not name_ok(pid):
            problems.append(f"{pid}：id 与键不一致或包名不合法")
        kind = pack.get("kind")
        if kind not in KINDS:
            problems.append(f"{pid}：kind「{kind}」不是 data / pck / mixed")
        if not isinstance(pack.get("map_version", ""), str):
            problems.append(f"{pid}：map_version 必须是字符串")
        deps = pack.get("deps", [])
        if not isinstance(deps, list) or not all(isinstance(d, str) for d in deps):
            problems.append(f"{pid}：deps 必须是字符串数组")
            deps = []
        graph[pid] = deps
        for dep in deps:
            if dep not in packs:
                problems.append(f"{pid}：依赖的内容包 {dep} 不在清单里")
            if not dep_allowed(pid, dep):
                problems.append(f"{pid}：依赖 {dep} 违反依赖方向")
        version = pack.get("version")
        if not isinstance(version, str) or not VERSION_RE.fullmatch(version):
            problems.append(f"{pid}：version「{version}」不是 16 位小写十六进制")
            continue
        files = pack.get("files")
        if not isinstance(files, list) or not files:
            problems.append(f"{pid}：files 必须是非空数组")
            continue
        base = root / pid / version
        listed, good, has_pck, has_data = set(), [], False, False
        for item in files:
            if not isinstance(item, dict):
                problems.append(f"{pid}：files 里有非对象条目")
                continue
            rel, size, digest, load = item.get("path"), item.get("bytes"), item.get("sha256"), item.get("load")
            if not rel_ok(rel):
                problems.append(f"{pid}：文件路径「{rel}」不合法")
                continue
            if rel in listed:
                problems.append(f"{pid}：文件 {rel} 重复")
                continue
            listed.add(rel)
            if not isinstance(size, int) or isinstance(size, bool) or size < 0:
                problems.append(f"{pid}/{rel}：bytes 不是非负整数")
                continue
            if not isinstance(digest, str) or not SHA256_RE.fullmatch(digest):
                problems.append(f"{pid}/{rel}：sha256 不是 64 位小写十六进制")
                continue
            if load not in LOADS:
                problems.append(f"{pid}/{rel}：load「{load}」不是 required / stream")
            if rel == f"{pid}.pck":
                has_pck = True
                if load != "required":
                    problems.append(f"{pid}/{rel}：pck 只能整份挂载，load 必须是 required")
            elif rel.startswith("data/"):
                has_data = True
            else:
                problems.append(f"{pid}：{rel} 既不是 {pid}.pck 也不在 data/ 下")
            target = base / rel
            if not target.is_file():
                problems.append(f"{pid}：缺文件 {rel}（应在 {target.relative_to(export_dir).as_posix()}）")
                continue
            actual = target.stat().st_size
            if actual != size:
                problems.append(f"{pid}/{rel}：字节数不符（清单 {size:,}，实际 {actual:,}）")
                continue
            if file_sha256(target) != digest:
                problems.append(f"{pid}/{rel}：SHA-256 不符（文件被改过或传输损坏）")
                continue
            good.append(item)
        expect_kind = "mixed" if has_pck and has_data else ("pck" if has_pck else "data")
        if kind in KINDS and kind != expect_kind:
            problems.append(f"{pid}：kind 是 {kind}，按文件应为 {expect_kind}")
        if len(good) == len(files) and content_version(files) != version:
            problems.append(f"{pid}：version {version} 与按文件重算的整包哈希 {content_version(files)} 不符")
        if base.is_dir():
            extra = sorted(p.relative_to(base).as_posix() for p in base.rglob("*")
                           if p.is_file() and p.relative_to(base).as_posix() not in listed)
            if extra:
                notes.append(f"{pid}：版本目录里有 {len(extra)} 个清单外的文件（不会被下载）：{', '.join(extra[:3])}")
    # 单独校验模块目录，避免清单仅有可用核心就把残缺的全量包当成完整站点。
    # 任一分片或版本表仍在，都要校验核心，避免删掉核心本身后绕过校验。
    group = {SHIBUYA, *SHIBUYA_PARTS}
    if group.intersection(packs) or "shibuya_versions" in manifest:
        versions = manifest.get("shibuya_versions")
        if not isinstance(versions, dict) or set(versions) != group:
            problems.append("涩谷分片版本表不完整")
        else:
            for pid in sorted(group):
                part = packs.get(pid)
                if not isinstance(part, dict) or versions[pid] != part.get("version"):
                    problems.append(f"{pid}：涩谷分片缺失或版本不一致")
                elif pid != SHIBUYA and (part.get("deps") or part.get("kind") != ("mixed" if pid in SHIBUYA_DATA else "pck")):
                    problems.append(f"{pid}：分片不能依赖其他包，类型须匹配")
    cyclic = find_cycles(graph)
    if cyclic:
        problems.append(f"依赖成环：{', '.join(cyclic)}")
    return problems, notes


def read_manifest(export_dir, require):
    """返回 (ok, manifest 或 None)。"""
    path = export_dir / MANIFEST_NAME
    if not path.is_file():
        if require:
            print(f"失败 内容清单：导出目录没有 {MANIFEST_NAME}（--require-content）")
            return False, None
        print(f"跳过 内容清单：导出目录没有 {MANIFEST_NAME}")
        return True, None
    try:
        manifest = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, ValueError) as exc:
        print(f"失败 内容清单：{MANIFEST_NAME} 解析失败（{exc}）")
        return False, None
    return True, manifest


def check_manifest(export_dir, manifest):
    problems, notes = validate_manifest(manifest, export_dir)
    packs = manifest.get("packs") if isinstance(manifest, dict) else None
    count = len(packs) if isinstance(packs, dict) else 0
    if problems:
        print(f"失败 内容清单：{len(problems)} 个问题（缺文件、哈希不符或字段不合规）")
        for message in problems[:20]:
            print(f"  {message}")
    else:
        print(f"通过 内容清单：{count} 个包，文件都在，字节数和 SHA-256 一致，version 与整包哈希一致")
    for message in notes:
        print(f"  提示 {message}")
    return not problems


def count_zip_entries(export_dir, skip):
    # 平台 ZIP 由 make_zip.py 按 `zip -r` 的写法打：文件和目录各占一个条目。
    entries = ZIP_FIXED_ENTRIES
    for root, dirs, files in os.walk(export_dir):
        here = Path(root)
        if skip is not None:
            dirs[:] = [d for d in dirs if (here / d).resolve() != skip]
        entries += len(dirs) + len(files)
    return entries


def check_limits(export_dir, manifest, content_on_cdn):
    problems = []
    packs = manifest.get("packs") if isinstance(manifest, dict) else None
    skip = None
    if isinstance(packs, dict):
        for pid, pack in sorted(packs.items()):
            files = pack.get("files") if isinstance(pack, dict) else None
            if not isinstance(files, list):
                continue
            if len(files) > PACK_FILE_LIMIT:
                problems.append(f"{pid}：{len(files)} 个文件，超过单包上限 {PACK_FILE_LIMIT}（区块小文件要合并）")
            for item in files:
                if isinstance(item, dict) and item.get("path") == f"{pid}.pck" and isinstance(item.get("bytes"), int) \
                        and item["bytes"] > PCK_ART_LIMIT:
                    problems.append(f"{pid}：pck {item['bytes']:,} 字节，超过单包美术上限 16 MiB（按片区拆包）")
        if content_on_cdn:
            try:
                skip = manifest_root(export_dir, manifest).resolve()
            except ValueError:
                skip = None
    elif content_on_cdn:
        skip = (export_dir / CONTENT_DIR).resolve()
    entries = count_zip_entries(export_dir, skip)
    line = ZIP_ENTRY_LIMIT - ZIP_ENTRY_MARGIN
    where = "（content/ 放 CDN，不计入）" if content_on_cdn else "（含 content/）"
    if entries >= line:
        problems.append(f"平台 ZIP 约 {entries} 个条目{where}，接近 {ZIP_ENTRY_LIMIT} 上限（到 {line} 就拦）")
    if problems:
        print(f"失败 内容包上限：{len(problems)} 个问题")
        for message in problems[:20]:
            print(f"  {message}")
        return False
    print(f"通过 内容包上限：单包文件数 ≤ {PACK_FILE_LIMIT}、pck ≤ 16 MiB，平台 ZIP 约 {entries} 个条目{where}")
    return True


def resolve_project(value):
    if value is not None:
        project = Path(value)
        return project if (project / "project.godot").is_file() else None
    return DEFAULT_PROJECT if (DEFAULT_PROJECT / "project.godot").is_file() else None


def main():
    parser = argparse.ArgumentParser(description="Web 导出发布前检查")
    parser.add_argument("export_dir", type=Path, nargs="?", help="包含 index.js 的导出目录")
    parser.add_argument("--prev-pck", help="上次 PCK 的字节数或文件路径")
    parser.add_argument("--allow-growth", action="store_true", help="允许达到 5 MB 的 PCK 增长")
    parser.add_argument("--require-content", action="store_true", help="没有 content_manifest.json 时判失败")
    parser.add_argument("--content-on-cdn", action="store_true", help="内容包放 CDN：content/ 不计入平台 ZIP 条目")
    parser.add_argument("--project", help="工程目录（含 project.godot），缺省为本脚本所在工程")
    parser.add_argument("--no-source-scan", action="store_true", help="不扫工程源码")
    parser.add_argument("--content-only", action="store_true", help="只查内容清单、上限和源码（只导出内容包时用）")
    parser.add_argument("--source-only", action="store_true", help="只扫工程源码，不需要导出目录（提交前用）")
    args = parser.parse_args()

    project = None if args.no_source_scan else resolve_project(args.project)
    if args.project is not None and project is None and not args.no_source_scan:
        print(f"失败 源码扫描：{args.project} 下没有 project.godot")
        return 1
    if args.source_only:
        return 0 if check_source(project) else 1
    if args.export_dir is None:
        parser.error("缺导出目录（只扫源码请加 --source-only）")

    results = []
    if not args.content_only:
        results.append(check_audio(args.export_dir))
        try:
            pck = find_pck(args.export_dir)
            size = pck.stat().st_size
        except (OSError, ValueError) as exc:
            print(f"失败 PCK 大小：{exc}")
            print("跳过 PCK 地图资源：主包不可用")
            print("跳过 主包内容隔离：主包不可用")
            results.append(False)
        else:
            # 逐项执行，方便发布者一次看到全部结果。
            results.append(check_size(pck, size, args.prev_pck, args.allow_growth))
            results.append(check_map_assets(pck, size))
            results.append(check_main_content(pck))

    ok, manifest = read_manifest(args.export_dir, args.require_content)
    results.append(ok)
    if manifest is not None:
        results.append(check_manifest(args.export_dir, manifest))
    results.append(check_limits(args.export_dir, manifest, args.content_on_cdn))
    if args.no_source_scan:
        print("跳过 源码扫描：--no-source-scan")
    else:
        results.append(check_source(project))
    return 0 if all(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
