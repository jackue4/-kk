"""PF-69：从独立快照构建按需下载的 Web 模拟测试站点。"""

import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
TASKS = HERE.parent
GAME = TASKS.parent
ROOT = GAME.parent
ARTIFACTS = ROOT / "artifacts"
BASE = ARTIFACTS / "web-pf58"
PROJECT = BASE / "project_sim"
SITES = BASE / "site_sim"
PRESET = "Web Sim Test"
FEATURE = "pf69_sim"
MARKER = f'<meta name="xiuxian-export-feature" content="{FEATURE}">'
PUBLISH = ROOT / "网页出包"      # 修仙自用的出包目录：锁定版本的改后引擎模板 + E-06 工具（见 ENGINE_VERSION）
PINNED = (PUBLISH / "ENGINE_VERSION").read_text(encoding="utf-8").strip()
TEMPLATE = PUBLISH / f"模板/godot-{PINNED}_web_nothreads_release.zip"
EXPORT_WEB = PUBLISH / "export_web.py"
E06 = PUBLISH / "patch_e06_blit.py"
WASM_MEM = PUBLISH / "patch_wasm_memory.py"
ASTC_ARRAY = PUBLISH / "patch_astc_array.py"
AUDIO_BATCH = PUBLISH / "patch_audio_batch.py"
GL_KEEP = PUBLISH / "patch_gl_keep.py"
EXPORT_CONTENT = TASKS / "content_pack/export_content.py"
ROOM_BAKE = TASKS / "perf/bs4s_room_bake.py"
PACKER = TASKS / "content_pack/pack_content.gd"
WEB_MEM = TASKS / "web_mem"
GATE = WEB_MEM / "web_release_check.py"
MEM_PAGE = WEB_MEM / "make_mem_page.py"
HUD = HERE / "sim_content_hud.js"
MANIFEST = "content_manifest.json"
PAGES = "hub_e01on.html,play_e01on.html"
DEFAULT_GODOT = "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe"


def python(script, *args):
    return [sys.executable, "-I", "-X", "utf8", script, *args]


def run(command, ok_codes=(0,)):
    argv = [str(part) for part in command]
    print("$ " + subprocess.list2cmdline(argv), flush=True)
    code = subprocess.run(argv).returncode
    if code not in ok_codes:
        raise ValueError(f"{argv[0]} 退出码 {code}")


def preset_text(text, probe=False):
    # 只提取正式 Web 段，保留当前正式版选项，避免把 Windows 段交给只认一对模板键的导出器。
    sections = dict(re.findall(r"(?ms)^\[(preset\.\d+(?:\.options)?)\]\s*?\n(.*?)(?=^\[|\Z)", text))
    web = [key for key, value in sections.items()
           if not key.endswith(".options") and re.search(r'^platform="Web"$', value, re.M)]
    if len(web) != 1 or web[0] + ".options" not in sections:
        raise ValueError("源码预设必须有且仅有一组 Web 预设和选项")
    body = sections[web[0]]
    options = sections[web[0] + ".options"]

    def edit(section, key, value):
        pattern = rf'^{re.escape(key)}="(.*)"$'
        result, count = re.subn(pattern, lambda m: f'{key}="{value(m[1])}"', section, flags=re.M)
        if count != 1:
            raise ValueError(f"Web 预设应有一行 {key}")
        return result

    def exclude(value):
        entries = [item.strip() for item in value.split(",") if item.strip()]
        if probe:
            # 测量脚本在 _tasks/sim_test/。导出过滤没有「排除后再放行」，只能把其余子目录逐个排除。
            entries = [item for item in entries if item.lstrip("/") != "_tasks/*"]
            tasks = [f"_tasks/{path.name}" + ("/*" if path.is_dir() else "")
                     for path in sorted(TASKS.iterdir()) if path != HERE]
            return ",".join(dict.fromkeys([*entries, "content/*", *tasks]))
        return ",".join(dict.fromkeys([*entries, "content/*", "_tasks/*"]))

    body = edit(body, "name", lambda _: PRESET)
    body = edit(body, "custom_features", lambda _: FEATURE)
    # 显式去掉任何内容包 include 项，避免演示包规则反向把专属资源装回首包。
    body = edit(body, "include_filter",
                lambda value: ",".join(item.strip() for item in value.split(",")
                                       if not item.strip().lstrip("/").startswith("content/")))
    body = edit(body, "exclude_filter", exclude)
    options = edit(options, "html/head_include", lambda value: value + MARKER.replace('"', r'\"'))
    if not re.search(r"^variant/thread_support=false$", options, re.M):
        raise ValueError("模拟测试要求正式 Web 预设为单线程")
    return f"[preset.0]\n{body.rstrip()}\n\n[preset.0.options]\n{options.rstrip()}\n"


def steps(out, godot):
    # /MIR 去掉已迁走的旧资源；导入缓存只保留在本快照，避免复制源码的正在使用的 .godot。
    return {
        # PF-182：涩谷进房要用的地形、楼号是离线算好的。导出包里没有脚本源码可比，过期了只能在这里拦
        "涩谷进房成品核对": python(ROOM_BAKE, "--check"),
        "同步快照": ["robocopy", GAME, PROJECT, "/MIR", "/XJ", "/XD", ".godot", "_shots", ".git", ".claude",
                 "/XF", "export_presets.cfg", "/NDL", "/NFL", "/NP", "/MT:16", "/R:1", "/W:1"],
        "源码门禁": python(GATE, "--source-only", "--project", PROJECT),
        "Web 首包及音频补丁": python(EXPORT_WEB, "--engine=patched", "--release", "--template", TEMPLATE,
                               "--no-sync", "--project", PROJECT, "--preset", PRESET, "--godot", godot, "--out", out),
        "E-06": python(E06, out / "index.js"),
        "E-06 核对": python(E06, out / "index.js", "--check"),
        # PF-182：32 位手机浏览器开页就把引擎内存占好，主包下载不再多拷两份
        "引擎内存": python(WASM_MEM, out),
        "引擎内存核对": python(WASM_MEM, out, "--check"),
        # PF-182：旧手机浏览器收不下引擎传 ASTC 贴图数组的写法，涩谷地面和墙面会全黑
        "贴图数组": python(ASTC_ARRAY, out),
        "贴图数组核对": python(ASTC_ARRAY, out, "--check"),
        # PF-182：声音消息合批，手机每帧少搬几趟
        "声音合批": python(AUDIO_BATCH, out),
        "声音合批核对": python(AUDIO_BATCH, out, "--check"),
        # PF-182：值没变的显卡状态不重复设置
        "状态去重": python(GL_KEEP, out),
        "状态去重核对": python(GL_KEEP, out, "--check"),
        "内容包和清单": python(EXPORT_CONTENT, "--skip-main", "--no-check", "--project", PROJECT,
                           "--godot", godot, "--out", out),
        "内存页": python(MEM_PAGE, out, "--pages", PAGES, "--sim"),
        "内存页核对": python(MEM_PAGE, out, "--pages", PAGES, "--sim", "--check"),
        "整包门禁": python(GATE, out, "--require-content", "--project", PROJECT),
    }


def reuse_packs(project, sites, out, godot, cache_path):
    # 指纹来自 PF-61 的真实输入清单（含导入后的产物），避免只看源文件时间误复用旧 PCK。
    sites = sites.resolve()
    exp = runpy.run_path(str(EXPORT_CONTENT))
    gate = exp["GATE_MOD"]
    packs, errors, _ = gate["scan_content"](project)
    if errors:
        raise ValueError("\n".join(errors))
    sha = gate["file_sha256"]
    recipe = [str(godot), godot.stat().st_size, godot.stat().st_mtime_ns,
              *(sha(path) for path in (EXPORT_CONTENT, PACKER, GATE))]
    signatures = {}
    for pid, pack in sorted(packs.items()):
        entries, data, errors, _ = exp["plan_pack"](project, pack)
        if errors:
            raise ValueError("\n".join(errors))
        directory = Path(pack["dir"])
        # 分片自己的声明和原烘焙目录的数据都参与签名，否则生活数据变化会误复用旧包。
        source_dir = Path(pack.get("source_dir", directory))
        inputs = entries + [("pack.json", directory / "pack.json")] + [(rel, source_dir / rel) for rel in data]
        payload = [recipe, sorted((target, sha(path)) for target, path in inputs)]
        signatures[pid] = hashlib.sha256(json.dumps(payload).encode("utf-8")).hexdigest()

    changed = list(signatures)
    try:
        cache = json.loads(cache_path.read_text(encoding="utf-8"))
        previous = (sites / cache["site"]).resolve()
        if previous.parent != sites:
            raise ValueError("上次产物不在模拟测试输出目录下")
        # 同名站点可能已被替换。校验和解析共用一次读取，旧索引没有清单摘要时按未命中重建。
        manifest_bytes = (previous / MANIFEST).read_bytes()
        if cache["manifest_sha256"] != hashlib.sha256(manifest_bytes).hexdigest():
            return changed, signatures
        manifest = json.loads(manifest_bytes.decode("utf-8"))
        old_packs = manifest["packs"]
        old_signatures = cache["signatures"]
        if not isinstance(old_packs, dict) or not isinstance(old_signatures, dict):
            return changed, signatures
    except (OSError, ValueError, KeyError, TypeError):
        return changed, signatures

    reused = {}
    for pid in signatures:
        desc = old_packs.get(pid, {})
        if not isinstance(desc, dict):
            continue
        version = desc.get("version", "")
        if (old_signatures.get(pid) != signatures[pid] or not isinstance(version, str)
                or not re.fullmatch(r"[0-9a-f]{16}", version)):
            continue
        rel = Path("content") / pid / version
        if not (previous / rel).is_dir():
            continue
        shutil.copytree(previous / rel, out / rel)
        changed.remove(pid)
        reused[pid] = desc
        print(f"复用内容包 {pid}/{version}", flush=True)
    if reused:
        # --packs 会保留清单内其余项；这里只放仍存在且输入一致的包，避免旧包泄漏进新站点。
        manifest["packs"] = reused
        (out / MANIFEST).write_text(json.dumps(manifest, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return changed, signatures


def measure_gate(cmd, stage):
    """优化前的包本身就超上限，不打出来就没有对比基准。只放过这一项，其余门禁照旧拦，并留下不可发布的标记。"""
    done = subprocess.run(list(map(str, cmd)), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding="utf-8", errors="replace")
    print(done.stdout, flush=True)
    failed = [line for line in done.stdout.splitlines() if line.startswith("失败")]
    if done.returncode == 0:
        return
    if len(failed) != 1 or not failed[0].startswith("失败 内容包上限"):
        raise ValueError("整包门禁未通过：" + "；".join(failed))
    (stage / "NOT_FOR_RELEASE.txt").write_text("仅供测量，内容包超过上限，不能发布。\n" + done.stdout, encoding="utf-8")
    print("警告：内容包超过上限，本站点只用于测量，不能发布", flush=True)


def build(out, godot, config, over_limit=False):
    BASE.mkdir(parents=True, exist_ok=True)
    SITES.mkdir(exist_ok=True)
    lock = BASE / "project_sim.build.lock"
    # 两次真实构建不能并行同步同一个快照，否则预设和导入缓存可能在导出中途改变。
    try:
        lock.touch(exist_ok=False)
    except FileExistsError:
        raise ValueError(f"模拟测试快照正被构建占用：{lock}") from None
    cache_path = PROJECT / ".godot/pf69_content_cache.json"
    try:
        with tempfile.TemporaryDirectory(prefix=".building-", dir=SITES) as work:
            stage = Path(work)
            cmds = steps(stage, godot)
            run(cmds["涩谷进房成品核对"])
            # 预编清单过期不影响画面，只让进图变慢，所以提醒、不拦
            late = runpy.run_path(str(GAME / "_tasks/perf_kit/web/pk_list.py"))["stale"]()
            if late:
                print(f"提醒：着色器预编清单做好之后又改了 {len(late)} 个着色器，进图会变慢。定稿后按手机网页调试与发布手册 §3.2 重抓。{'、'.join(late[:6])}", flush=True)
            run(cmds["同步快照"], tuple(range(8)))
            (PROJECT / "export_presets.cfg").write_text(config, encoding="utf-8")
            for name in ("源码门禁", "Web 首包及音频补丁", "E-06", "E-06 核对", "引擎内存", "引擎内存核对", "贴图数组", "贴图数组核对", "声音合批", "声音合批核对",
                         "状态去重", "状态去重核对"):
                run(cmds[name])
            # 主包导入可能重建怪物贴图。签名前先修复独立快照，避免拿修复前的指纹复用错误内容。
            runpy.run_path(str(EXPORT_CONTENT))["prepare_sim_imports"](cmds["内容包和清单"], stage, godot)
            changed, signatures = reuse_packs(PROJECT, SITES, stage, godot, cache_path)
            if changed or not (stage / MANIFEST).is_file():
                cmd = cmds["内容包和清单"]
                if len(changed) < len(signatures):
                    cmd += ["--packs", ",".join(changed)]
                run(cmd)
            for name in ("内存页", "内存页核对"):
                run(cmds[name])
            if over_limit:
                measure_gate(cmds["整包门禁"], stage)
            else:
                run(cmds["整包门禁"])
            # 先过完整首包与内容门禁，再把临时产物交给发布脚本使用。
            # 记录已通过门禁的临时清单，避免发布目录被替换后把另一批版本绑定到本轮输入。
            manifest_sha = hashlib.sha256((stage / MANIFEST).read_bytes()).hexdigest()
            stage.rename(out)
        try:
            index = {"site": out.name, "signatures": signatures, "manifest_sha256": manifest_sha}
            cache_path.write_text(json.dumps(index), encoding="utf-8")
        except OSError as exc:
            print(f"提示：未记录下次内容复用索引：{exc}", file=sys.stderr)
    except (OSError, ValueError):
        # 如果复用产物的门禁失败，下次构建重新打包，避免反复沿用同一份损坏产物。
        cache_path.unlink(missing_ok=True)
        raise
    finally:
        lock.unlink()
    print(f"站点：{out}")
    print(f"发布：{subprocess.list2cmdline([str(p) for p in python(WEB_MEM / 'publish_latest.py', out, '--sim')])}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT") or DEFAULT_GODOT, type=Path)
    parser.add_argument("--out", type=Path, help="site_sim/ 下的新一级目录；默认使用当前时间")
    parser.add_argument("--with-probe", action="store_true",
                        help="带上 _tasks/sim_test/map_route.gd 供 --map-route 测量；这种包只测不发")
    parser.add_argument("--over-limit", action="store_true",
                        help="只能和 --with-probe 同用：内容包超过单包上限时记录而不中止，用来测优化前的基准")
    parser.add_argument("--dry-run", action="store_true", help="只检查输入和打印命令")
    args = parser.parse_args()
    if args.over_limit and not args.with_probe:
        parser.error("--over-limit 只能用于 --with-probe 的测量包")
    out = (args.out or SITES / dt.datetime.now().strftime("build-%Y%m%d-%H%M%S-%f")).resolve()
    godot = args.godot.resolve()
    try:
        if (SITES.resolve() != SITES or PROJECT.resolve() != PROJECT
                or out.parent != SITES or out.exists()):
            raise ValueError(f"快照及站点目录须为原路径，--out 须是 {SITES} 下尚未创建的一级目录：{out}")
        if not shutil.which("robocopy"):
            raise ValueError("找不到 robocopy")
        for path in (GAME / "project.godot", GAME / "export_presets.cfg", TEMPLATE, godot, EXPORT_WEB, E06, WASM_MEM, ASTC_ARRAY, AUDIO_BATCH, GL_KEEP,
                     EXPORT_CONTENT, PACKER, WEB_MEM / "patch_index_js.py", GATE, MEM_PAGE,
                     WEB_MEM / "mem_hud.js", WEB_MEM / "mem_report.html", HUD, WEB_MEM / "publish_latest.py"):
            if not path.is_file():
                raise ValueError(f"找不到输入：{path}")
        config = preset_text((GAME / "export_presets.cfg").read_text(encoding="utf-8-sig"), args.with_probe)
        if args.dry_run:
            cmds = steps(out, godot)
            for name, cmd in cmds.items():
                if name == "源码门禁":
                    print(f"[dry-run] 写入 {PROJECT / 'export_presets.cfg'}：{PRESET}，{FEATURE}，排除 content/*")
                print(f"[dry-run] {name}：{subprocess.list2cmdline(list(map(str, cmd)))}")
            print("[dry-run] 内容包按 PF-61 输入哈希复用，其余重新打包；实际构建先在临时目录通过门禁再交付。")
            print(f"[dry-run] 产物：{out}（index.*、{MANIFEST}、content/<包>/<版本>/、内存页）")
            print(f"[dry-run] 发布：{subprocess.list2cmdline(list(map(str, python(WEB_MEM / 'publish_latest.py', out, '--sim'))))}")
            return 0
        build(out, godot, config, args.over_limit)
    except (OSError, ValueError) as exc:
        print(f"失败：{exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    raise SystemExit(main())
