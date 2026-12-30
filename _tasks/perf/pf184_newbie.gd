extends SceneTree
## PF-184 全新账号开机直接进涩谷：从启动一路记帧，盖着的不算，揭开后站 --secs= 秒（缺省 40），中间按几下普攻和技能。用法（两份工程都能跑）：
##   godot --path . --disable-vsync -s res://_tasks/perf/pf184_newbie.gd -- --new-player --profile-tag=<没用过的名字> --out=<目录> [--secs=40]
## 打印：亮着的帧的均值 / p95 / 最长、每个超过 40 毫秒的帧 [揭开后第几毫秒, 帧长, 新管线网格/面/画/特化]，和进城用了多久

var _out := ""
var _secs := 40.0
var _rows: Array[float] = []
var _long: Array = []
var _prev := 0
var _city := 0
var _was: Array = []
var _hall := 0
var _shot := {}


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--secs="):
			_secs = float(a.trim_prefix("--secs="))
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	_was = _pipes()


static func _pipes() -> Array:
	return [Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE),
			Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)]


func _process(_dt: float) -> bool:
	var now := Time.get_ticks_usec()
	var ms := float(now - _prev) * 0.001
	_prev = now
	var p := _pipes()
	var d := [p[0] - _was[0], p[1] - _was[1], p[2] - _was[2], p[3] - _was[3]]
	_was = p
	var m := root.get_node_or_null(^"Main")
	if m == null or not is_instance_valid(m.get("level_ui")):
		return Time.get_ticks_msec() > 240000
	var lit := float(((m.get("level_ui") as Object).get("_fade") as ColorRect).color.a) < 0.98
	if lit and m.get("level") == null:
		_hall += 1
	if not lit or m.get("level") == null or bool(m.get("_switching")) and _city == 0:
		return Time.get_ticks_msec() > 240000
	if _city == 0:
		_city = now
		print("PF184NEW 揭开涩谷：启动后 %.1f 秒，之前露出大厅 %d 帧" % [float(Time.get_ticks_msec()) * 0.001, _hall])
		return false
	_rows.append(ms)
	var t := float(now - _city) * 0.000001
	if ms > 40.0:
		_long.append([roundi(t * 1000.0), roundi(ms), d])
	var sec := int(t)
	if not _shot.has(sec):
		_shot[sec] = true
		var pl: Object = m.get("player")
		var act: Object = pl.get("melee") if is_instance_valid(pl) else null
		if act != null and sec >= 10 and act.has_method("press_attack"):
			act.call("press_attack")
		if sec in [3, 25]:
			root.get_texture().get_image().save_png("%s/new_%d.png" % [_out, sec])
			_prev = Time.get_ticks_usec()
	if t < _secs:
		return false
	_rows.sort()
	var sum := 0.0
	for r: float in _rows:
		sum += r
	print("PF184NEW 亮着 %d 帧 均 %.1f p95 %.1f 最长 %.1f 长帧 %s" % [_rows.size(), sum / _rows.size(), _rows[int(_rows.size() * 0.95)], _rows[-1], str(_long)])
	var k := m.get_node_or_null(^"PcKeep")
	if k != null:
		print("PF184NEW 备料 读完=%s 编完=%s 着色器 %d" % [k.get("_read"), k.get("_done"), int(k.get("_shader_n"))])
	return true
