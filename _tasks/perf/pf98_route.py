"""PF-98 独立路线测量包。运行时另给 route_probe.py --args="--pf98-prof" 才启用。"""
import argparse
import importlib.util
from pathlib import Path
import sys

TASKS = Path(__file__).resolve().parents[1]
PROF = "pf98_script_prof.gd"


def patch_route(text):
    # 只改快照中的三个稳定位置。入口有变就中止，防止无排行的普通包被当成专包。
    edits = [
        ("var _rec := false", "var _rec := false\nvar _pf98: Node"),
        ("\tif _rec:\n\t\t_ft.append(ms)", """	# 与机位自己的采样时钟共用同一帧距，避免日志异步到达时对错帧。
	if _pf98 != null:
		_pf98.call("route_frame", ms, now - _t0, _rec)
	if _rec:
		_ft.append(ms)"""),
        ("\t_rec = true\n\tawait _wait(secs)\n\t_rec = false\n\tvar d := _mem()", f"""	# 房间路径跳过旧自检表。只在显式计时的稳态机位挂接，先空转一帧隔开取样名单的构造。
	if _room and OS.has_feature("web") and OS.get_cmdline_user_args().has("--pf98-prof"):
		_pf98 = (load("res://_tasks/sim_test/{PROF}") as GDScript).new()
		_pf98.set("route_mode", true)
		add_child(_pf98)
		await get_tree().process_frame
	_rec = true
	await _wait(secs)
	_rec = false
	var report: Dictionary = {{}}
	if _pf98 != null:
		report = _pf98.call("route_report")
		_pf98.free()
		_pf98 = null
	var d := _mem()
	if not report.is_empty():
		report["ok"] = int(report["n"]) == _ft.size() and not _ft.is_empty() and not report["top"].is_empty()
		d["pf98"] = report"""),
    ]
    for old, new in edits:
        if text.count(old) != 1:
            raise ValueError("统一路线接点已变，拒绝生成错误的计时包")
        text = text.replace(old, new)
    return text


def install(project):
    # 同步后只允许写独立副本，既不覆盖源入口，也不向正式预设放行整个 perf 目录。
    stage = project / "_tasks/sim_test"
    entry, target = stage / "map_route.gd", stage / PROF
    src = TASKS / "sim_test/map_route.gd"
    probe = (TASKS / "perf" / PROF).read_text(encoding="utf-8")
    if (entry.resolve() != entry or entry.stat().st_nlink != 1 or entry.samefile(src)
            or entry.read_bytes() != src.read_bytes() or target.is_symlink()
            or (project / "_tasks/perf" / PROF).read_text(encoding="utf-8") != probe):
        raise ValueError("快照路线或探针不同步")
    patched = patch_route(entry.read_text(encoding="utf-8"))
    with target.open("x", encoding="utf-8", newline="\r\n") as f:
        f.write(probe)
    entry.write_text(patched, encoding="utf-8", newline="\r\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--godot", type=Path)
    args = parser.parse_args()
    spec = importlib.util.spec_from_file_location("pf98_sim", TASKS / "sim_test/build_sim.py")
    sim = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(sim)
    original, installed = sim.run, False

    # 沿用统一构建的快照锁、模板、补丁和门禁。在同步完成且仍持锁时注入，不能再次同步。
    def run(command, *extra):
        nonlocal installed
        if installed and command[0] != "robocopy":
            return original(command, *extra)
        if installed or command[:3] != ["robocopy", sim.GAME, sim.PROJECT]:
            raise ValueError("统一构建的快照同步流程已变")
        original(command, *extra)
        install(sim.PROJECT)
        installed = True

    saved = sys.argv
    sim.run = run
    try:
        sys.argv = [str(sim.HERE / "build_sim.py"), "--with-probe", "--out", str(args.out)]
        if args.godot:
            sys.argv.extend(["--godot", str(args.godot)])
        code = sim.main()
    finally:
        sys.argv, sim.run = saved, original
    if not code:
        if not installed:
            raise ValueError("缺少 PF-98 路线探针")
        print('PF-98 只测不发。路线参数 --args="--pf98-prof"。机位结果须检查 pf98.ok。')
    return code


if __name__ == "__main__":
    raise SystemExit(main())
