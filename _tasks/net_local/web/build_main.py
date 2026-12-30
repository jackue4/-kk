"""导出独立的真实主工程快照，加入验证探针与限定回环的套接字入口。"""
import argparse
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import uuid

root = Path(__file__).resolve().parents[4]
game = root / "游戏源码"
out = root / "artifacts/PF-42a4-web"
out.mkdir(exist_ok=True, parents=True)
parser = argparse.ArgumentParser()
parser.add_argument("--reuse", type=Path, help="只复用 PF-42a4-web 内显式指定的隔离工程快照")
parser.add_argument("--isolated", action="store_true", help="为本轮复测另建网页目录，保留正在使用的手测页面")
parser.add_argument("--trace-polygons", action="store_true", help="只在隔离测试包检查进退图期间无效的绘制顶点")
args = parser.parse_args()
if args.trace_polygons and not args.isolated:
    parser.error("多边形诊断只能用于独立快照")
snapshot = args.reuse.resolve() if args.reuse else Path(tempfile.mkdtemp(prefix="project-", dir=out))
if snapshot.parent != out.resolve() or not snapshot.name.startswith("project-"):
    raise SystemExit("只能使用 artifacts/PF-42a4-web 下本次隔离工程")
if args.reuse and (not (snapshot / "pf42a4_main_probe.gd").is_file() or not (snapshot / ".godot").is_dir()):
    raise SystemExit("复用路径没有本测试的探针与导入缓存")
# 旧网页连接的进程仍使用旧消息格式。新桥与新主包必须同时换到独立目录，避免刷新后串版。
# Windows 的 mkdtemp 只允许创建账号读取。网页属于跨进程共享产物，需像默认 web 一样继承项目目录权限。
web = out / ("web-" + uuid.uuid4().hex[:12] if args.isolated else "web")
if args.isolated:
    web.mkdir()
print(f"PF42A4 OUTPUT {web}", flush=True)
server = root / "服务端/xiuxian-server"
godot = os.environ.get("GODOT", "E:/Godot_v4.7.2/Godot_v4.7.2-stable_win64_console.exe")


def save(path, data):
    path.write_bytes(data.replace("\r\n", "\n").replace("\n", "\r\n").encode("utf-8"))


def sync_scripts(section):
    source = game / section
    target = snapshot / section
    if not target.resolve().is_relative_to(snapshot):
        raise SystemExit(f"发现指向快照外的脚本目录：{target}")

    def scripts(folder):
        return {item.relative_to(folder) for item in folder.rglob("*")
                if item.is_file() and item.name.endswith((".gd", ".gd.uid"))}

    current = scripts(source)
    for rel in current:
        old = target / rel
        if not old.resolve().is_relative_to(target.resolve()):
            raise SystemExit(f"发现指向快照外的脚本：{old}")
        new = source / rel
        if not old.is_file() or new.read_bytes() != old.read_bytes():
            old.parent.mkdir(exist_ok=True, parents=True)
            shutil.copy2(new, old)
    for rel in scripts(target) - current:
        old = target / rel
        if not old.resolve().is_relative_to(target.resolve()):
            raise SystemExit(f"拒绝清理快照外的脚本：{old}")
        old.unlink()


# 只复用明确授权的测试快照，刷新新增、变化和删除的脚本，保留已有导入缓存。
if args.reuse:
    for section in ("scripts", "scenes"):
        sync_scripts(section)
else:
    copy = subprocess.run(["robocopy", game, snapshot, "/E", "/XJ", "/XD", ".godot", ".git", "_shots",
                           "/NJH", "/NDL", "/NFL", "/NP", "/MT:16", "/R:1", "/W:1"], check=False)
    if copy.returncode >= 8:
        raise SystemExit(f"主工程快照复制失败，退出码 {copy.returncode}")
if args.trace_polygons:
    # 发布模板只给出渲染器的行号。在副本中对传入的顶点做同源三角化并记调用处，原绘制仍执行。
    # 下一次同步 scripts 会去掉探针。额外三角化有开销，本轮只定位问题，不能作为性能验收。
    scripts = snapshot / "scripts"
    checker = scripts / "pf42a4_polygon_probe.gd"
    save(checker, """extends RefCounted

static func inspect(points: PackedVector2Array, source: String, owner: CanvasItem = null) -> PackedVector2Array:
	if Geometry2D.triangulate_polygon(points).is_empty():
		# 通用绘制函数被多个界面复用，节点路径用于定位实际调用者。
		var name := str(owner.get_path()) if is_instance_valid(owner) and owner.is_inside_tree() else ""
		print("PF42 POLYGON ", source, " ", points.size(), " ", name, " ", str(points).left(120))
		print("PF42 SHAPE ", str(points.slice(maxi(0, points.size() - 6))))
	return points
""")
    for path in scripts.rglob("*.gd"):
        if not path.resolve().is_relative_to(scripts.resolve()):
            raise SystemExit(f"诊断目标越出快照：{path}")
        text = path.read_text("utf-8")
        changes = []
        for hit in re.finditer(r"\bdraw_(?:colored_)?polygon\(", text):
            line = text[text.rfind("\n", 0, hit.start()) + 1:hit.start()]
            if "#" in line or line.rstrip().endswith("func"):
                continue
            # 第一参数可能是跨行的数组或向量表达式，不能在内部坐标逗号处截断。
            depth = 0
            for i in range(hit.end(), len(text)):
                c = text[i]
                if c == "," and not depth:
                    loc = path.relative_to(scripts).as_posix() + ":" + str(text.count("\n", 0, hit.start()) + 1)
                    changes.append((hit.end(), i, loc))
                    break
                depth += int(c in "([{") - int(c in ")]}")
                if depth < 0:
                    raise SystemExit(f"无法定位多边形顶点：{path}")
        for start, end, loc in reversed(changes):
            call = 'preload("res://scripts/pf42a4_polygon_probe.gd").inspect('
            extra = ", ci" if loc.startswith("vivid/vk.gd:") else ""
            text = text[:start] + call + text[start:end] + ', "' + loc + '"' + extra + ')' + text[end:]
        if changes:
            save(path, text)
project = snapshot / "project.godot"
save(project, (game / "project.godot").read_text("utf-8").replace(
    "[autoload]\n", '[autoload]\n\nRoomMainProbe="*res://pf42a4_main_probe.gd"\n', 1))
probe = game / "_tasks/net_local/sidecar/main_probe.gd"
save(snapshot / "pf42a4_main_probe.gd", probe.read_text("utf-8"))
# 隔离副本分别记录同步插值与模型创建、骨骼动画成本，保留合计尖峰。
actors = snapshot / "scripts/net_v2/room_actors.gd"
source = actors.read_text("utf-8")
if source.count("func advance(") != 1 or "func _measured_advance(" in source:
    raise SystemExit("远端插值入口已变化")
save(actors, source.replace("func advance(", "func _measured_advance(") + """
func advance(dt: float, tags: Dictionary, targets: Dictionary, sync: RefCounted, origin: Vector3, period: float) -> void:
	var start := Time.get_ticks_usec()
	_measured_advance(dt, tags, targets, sync, origin, period)
	var elapsed := Time.get_ticks_usec() - start
	var probe := JavaScriptBridge.get_interface("XiuxianMainProbe")
	if probe != null:
		probe.call("interpolation", elapsed, tags.size(), _nodes.size())
""")
# 模型和骨骼可能同帧执行多次，聚合到同一个浏览器帧中，空闲帧不额外往返。
for name, signature, call in [
    # SV-23 的复用池需要实际帧间隔。隔离包的计时外壳也必须逐帧透传，不能跳过池回收。
    (actors, "_process(delta: float)", "_process(delta)"),
    (snapshot / "scripts/remote_player.gd", "_room_pose(delta: float, distance: float)", "_room_pose(delta, distance)"),
]:
    source = name.read_text("utf-8")
    if source.count("func " + signature) != 1:
        raise SystemExit("木偶表现入口已变化")
    save(name, source.replace("func " + signature, "func _measured" + signature) + f"""
func {signature} -> void:
	var start := Time.get_ticks_usec()
	_measured{call}
	var elapsed := Time.get_ticks_usec() - start
	if elapsed > 0:
		var probe := JavaScriptBridge.get_interface("XiuxianMainProbe")
		if probe != null:
			probe.call("presentation", elapsed)
""")
presets = snapshot / "export_presets.cfg"
web_preset = (game / "export_presets.cfg").read_text("utf-8").split("[preset.1]", 1)[0]
if 'platform="Web"' not in web_preset or 'content/*' not in web_preset:
    raise SystemExit("现有 Web 导出预设未排除外置内容")
save(presets, web_preset)

profile = snapshot / ".profile"
profile.mkdir(exist_ok=True)
env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile))
# Godot 在自动加载脚本解析失败后也可能返回零。只核对本轮日志，避免误报成功或读到另一轮输出。
import_log = profile / "import.log"
subprocess.run([godot, "--headless", "--path", snapshot, "--import", "--log-file",
                str(import_log)], env=env, check=True)
for line in import_log.read_text("utf-8").splitlines():
    if "SCRIPT ERROR:" in line or "Failed to create an autoload" in line or "Failed to load script" in line:
        raise SystemExit(f"隔离主工程导入失败，详见 {import_log}，{line}")
subprocess.run([sys.executable, "-I", "-B", "-X", "utf8", root / "网页出包/export_web.py",
                "--engine", "patched", "--release", "--no-sync", "--project", snapshot,
                "--godot", godot, "--out", web], env=env, check=True)
for flags in ([], ["--check"]):
    subprocess.run([sys.executable, "-I", "-B", "-X", "utf8", root / "网页出包/patch_e06_blit.py",
                    web / "index.js", *flags], check=True)
subprocess.run(["node", "node_modules/esbuild/bin/esbuild", Path(__file__).with_name("main_boot.ts"),
                "--bundle", "--platform=browser", "--format=iife", "--target=es2022",
                f"--outfile={web / 'room-main.js'}"], cwd=server, check=True)
html = web / "index.html"
page = html.read_text("utf-8")
if "</head>" not in page:
    raise SystemExit("导出页面缺 head，无法接入测试桥")
save(html, page.replace("</head>", '<script src="room-main.js"></script>\n</head>', 1))
print(f"PF42A4 Web 已导出 {web}")
