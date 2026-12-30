extends SceneTree
## 涩谷房间建场计时：遮幕盖严、内容票就绪，只跑 city_view.prepare_view，按帧记工作时长，列出最长的几步。
## python -I -X utf8 _tasks/trailer/run_hidden.py . <前缀> --rendering-method gl_compatibility --disable-vsync --resolution 1276x589
##   -s res://_tasks/perf/bs4s_entry_time.gd -- --web-tier --touch --pf182-mid [--over=8] [--slow=7]
## 时间都是本机毫秒。手机网页上脚本约慢 6~8 倍，拿它比前后，不当手机读数。

const Packs := preload("res://scripts/content/content.gd")


class Cover extends Node:
	var _fade := ColorRect.new()
	func set_loading(_s: String) -> void:
		pass


class Stage extends Node3D:
	var level_ui := Cover.new()


var _last := 0
var _rows: Array = []
var _view: Node
var _prev := {}


func _initialize() -> void:
	_run.call_deferred()


func _arg(k: String, or_else: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.get_slice("=", 1)
	return or_else


# 一帧里脚本干的活 = 从这帧 process_frame 开始到所有等待者跑完。用两头的信号夹出来，不含画面提交。
func _frame() -> void:
	_last = Time.get_ticks_usec()


func _end() -> void:
	var ms := float(Time.get_ticks_usec() - _last) / 1000.0
	var moved := PackedStringArray()
	var t: RefCounted = _view.get("load_timings") if is_instance_valid(_view) else null
	if t != null:
		var s: Dictionary = t.get("sections")
		for k: String in s:
			if int(s[k]) != int(_prev.get(k, 0)):
				moved.append(k)
		_prev = s.duplicate()
	var kids := PackedStringArray()
	if is_instance_valid(_view):
		for key: String in ["hero_view", "ext", "coast_view", "machi_view", "up"]:
			if is_instance_valid(_view.get(key)):
				kids.append(key)
	_rows.append([ms, _rows.size(), "·".join(moved), "" if kids.is_empty() else kids[-1]])


func _run() -> void:
	var stage := Stage.new()
	root.add_child(stage)
	current_scene = stage
	stage.add_child(stage.level_ui)
	stage.level_ui.add_child(stage.level_ui._fade)
	stage.level_ui._fade.color = Color(0, 0, 0, 1)
	stage.level_ui._fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var content := root.get_node("Content")
	if not bool(content.call("ensure", Packs.CITY_ROOM)):
		await content.call("wait_ready", Packs.CITY_ROOM)
	# 和正式入口一样先逐个预读脚本，建场那段才不混进编译
	var main := load("res://scripts/main.gd") as GDScript
	var keep := [main]
	var t0 := Time.get_ticks_usec()
	var slowest := []
	for p: String in main.call("room_entry_preload"):
		if ResourceLoader.has_cached(p) or not ResourceLoader.exists(p):
			continue
		var t1 := Time.get_ticks_usec()
		keep.append(load(p))
		slowest.append([float(Time.get_ticks_usec() - t1) / 1000.0, p.get_file()])
	print("ENTRY 预读 %d 项 %.0f ms" % [slowest.size(), float(Time.get_ticks_usec() - t0) / 1000.0])
	slowest.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in slowest.slice(0, 40):
		print("ENTRY 预读 %6.1f ms %s" % r)
	t0 = Time.get_ticks_usec()
	var script := load("res://scripts/net_v2/city_view.gd") as GDScript
	print("ENTRY 脚本 %.1f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await process_frame
	_view = script.new()
	_view.set("mobile", true)
	stage.add_child(_view)
	process_frame.connect(_frame)
	# 等待者挂在 process_frame 上，节点的 _process 在它后面，隔一层延迟调用正好落在两者之后
	process_frame.connect(func() -> void: _end.call_deferred())
	_last = Time.get_ticks_usec()
	t0 = _last
	var ok: bool = await _view.call("prepare_view")
	var wall := float(Time.get_ticks_usec() - t0) / 1000.0
	var sum := 0.0
	for r: Array in _rows:
		sum += float(r[0])
	print("ENTRY ok=%s 墙钟 %.0f ms，脚本 %.0f ms，%d 帧" % [ok, wall, sum, _rows.size()])
	var s: Dictionary = (_view.get("load_timings") as RefCounted).get("sections")
	var line := PackedStringArray()
	for k: String in s:
		line.append("%s=%.1f" % [k, float(s[k]) / 1000.0])
	print("ENTRY 分段 ", " ".join(line))
	var over := float(_arg("over", "8"))
	_rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for r: Array in _rows:
		if float(r[0]) < over:
			break
		print("ENTRY 帧 %4d %6.1f ms  %s | %s" % [r[1], r[0], r[2], r[3]])
	quit()
