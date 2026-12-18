extends SceneTree
## 实战里看一眼统一后的细条（2026-12-17）：起主场景（游戏参数照传），等某种条亮出来，隔一会截一张。走 run_hidden：
##   python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1600x900 -s res://_tasks/vivid/bars_live.gd -- --bl-wait=vs --bl-tag=duel --hub-shot --arena-duel
## --bl-wait：vs = 擂台对决顶条亮了；tag = 敌人身边目标牌亮了；strip = 底部状态条在（开机就截）；raid = 进了大世界 3 秒。
## --bl-prog：截图时把大世界读条硬设成「穿过空间裂隙」六成（只为看读条样子；截图期间暂停 raid_manager 的 _process）。
## --bl-n=张数（默认 6）--bl-gap=秒（默认 0.8）--bl-max=最多等几秒（默认 240）。出 _shots/preview/bl_<tag>_NN.jpg，日志 [bl-live]。

const TargetTag := preload("res://scripts/vivid/target_tag.gd")
const Arena := preload("res://scripts/arena_duel.gd")
const Strip := preload("res://scripts/vivid/status_strip.gd")

var _tag := "x"
var _wait := "strip"
var _n := 6
var _gap := 0.8
var _max := 240.0
var _seen: Array[Node] = []
var _prog := false
var _mgr: Node = null


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--bl-tag="):
			_tag = a.trim_prefix("--bl-tag=")
		elif a.begins_with("--bl-wait="):
			_wait = a.trim_prefix("--bl-wait=")
		elif a.begins_with("--bl-n="):
			_n = int(a.trim_prefix("--bl-n="))
		elif a.begins_with("--bl-gap="):
			_gap = float(a.trim_prefix("--bl-gap="))
		elif a == "--bl-prog":
			_prog = true
		elif a.begins_with("--bl-max="):
			_max = float(a.trim_prefix("--bl-max="))
	node_added.connect(func(n: Node) -> void:
		var s: Script = n.get_script()
		if s == TargetTag or s == Arena or s == Strip:
			_seen.append(n)
		elif s != null and s.resource_path == "res://scripts/raid_manager.gd":
			_mgr = n)
	change_scene_to_file("res://scenes/main.tscn")
	_run.call_deferred()


func _ready_now() -> bool:
	if _wait == "raid":      # 大世界开局了（raid_manager 在树里、running）且进场 3 秒后
		return _mgr != null and is_instance_valid(_mgr) and _mgr.is_inside_tree() and bool(_mgr.get("running")) and _mgr_age() > 3.0
	for n: Node in _seen:
		if not is_instance_valid(n) or not n.is_inside_tree():
			continue
		var s: Script = n.get_script()
		if _wait == "vs" and s == Arena:
			var vs: Variant = n.get("_vs")
			if vs is Control and (vs as Control).visible:
				return true
		elif _wait == "tag" and s == TargetTag:
			if (n as Control).visible and float(n.get("_a")) > 0.9:
				return true
		elif _wait == "strip" and s == Strip:
			if (n as Control).is_visible_in_tree():
				return true
	return false


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	while not _ready_now():
		await process_frame
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if Time.get_ticks_msec() - t0 > int(_max * 1000.0):
			print("[bl-live] FAIL %.0f 秒没等到 %s" % [_max, _wait])
			quit(1)
			return
	print("[bl-live] %s 亮了（%.1f 秒）" % [_wait, (Time.get_ticks_msec() - t0) * 0.001])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	if _prog and _mgr != null and is_instance_valid(_mgr):
		_mgr.set_process(false)      # 管理器每帧先把读条清零、HUD 后读：截图这会儿让它停一下
		_mgr.set_physics_process(false)
		_mgr.set("extract_kind", "rift")
		_mgr.set("extract_k", 0.6)
	for i in _n:
		await create_timer(_gap if i > 0 else 0.4).timeout
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var out := "res://_shots/preview/bl_%s_%02d.jpg" % [_tag, i]
		img.save_jpg(ProjectSettings.globalize_path(out), 0.88)
		print("[bl-live] 截图 ", out, "  目标牌亮=", _any_tag())
	quit(0)


var _mgr_t0 := -1


func _mgr_age() -> float:
	if _mgr_t0 < 0:
		_mgr_t0 = Time.get_ticks_msec()
	return (Time.get_ticks_msec() - _mgr_t0) * 0.001


func _any_tag() -> bool:
	for n: Node in _seen:
		if is_instance_valid(n) and n.get_script() == TargetTag and (n as Control).visible:
			return true
	return false
