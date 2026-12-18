extends SceneTree
## Boss 登场题名（scripts/vivid/boss_title.gd）样张 + 小自检（2026-12-17）：不进关卡，垫一张图按时间点截图。走 run_hidden：
##   python _tasks/trailer/run_hidden.py . _shots/bt --resolution 1600x900 -s res://_tasks/vivid/boss_title_test.gd -- <输出目录> [--bg=图片绝对路径] [--tag=xx]
## 出 bt_<tag>_00..NN.png；日志里 [boss-title] 一行一条检查结果。镜头会在第二段里左右甩，看视差。
const BossTitle := preload("res://scripts/vivid/boss_title.gd")

var _dir := ""
var _tag := "d"
var _n: Control
var _cam: Camera3D
var _turn := 0.0
var _clk := 0.0
var _last := 0
var _step := 0
var _shot := 0
var _ok := 0
var _bad := 0
var _plan: Array = []


func _initialize() -> void:
	var bg := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--bg="):
			bg = a.trim_prefix("--bg=")
		elif a.begins_with("--tag="):
			_tag = a.trim_prefix("--tag=")
		elif not a.begins_with("--"):
			_dir = a
	_cam = Camera3D.new()
	root.add_child(_cam)
	var tr := TextureRect.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if bg != "":
		tr.texture = ImageTexture.create_from_image(Image.load_from_file(bg))
	root.add_child(tr)
	var hud := CanvasLayer.new()
	root.add_child(hud)
	_n = BossTitle.new()
	hud.add_child(_n)
	var play := func(a: String, c: Color, b: String) -> Callable: return func() -> void:
		var t0 := Time.get_ticks_usec()
		_n.call("show_realm", a, c, b)
		print("[boss-title] 起「%s」用了 %.2f ms" % [a, float(Time.get_ticks_usec() - t0) / 1000.0])
	var snap := func() -> void: _snap()
	_plan = [
		[0.1, func() -> void:
			var t0 := Time.get_ticks_usec()
			_n.call("prepare", "晶渊巨像")
			print("[boss-title] prepare 用了 %.2f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
			for i in 4:
				t0 = Time.get_ticks_usec()
				BossTitle._block("晶渊巨像"[i], i)
				print("[boss-title]   备「%s」%.2f ms，%d 个顶点" % ["晶渊巨像"[i], float(Time.get_ticks_usec() - t0) / 1000.0, (BossTitle._blocks["晶渊巨像"[i] + str(i)][0][0] as PackedVector2Array).size() + (BossTitle._blocks["晶渊巨像"[i] + str(i)][1][0] as PackedVector2Array).size()])],
		[0.2, func() -> void: _check("预热不算在放", not _n.call("busy"), "")],
		[0.5, func() -> void: _check("预热完自己关掉", not _n.visible and not _n.is_processing(), "")],
		[0.6, play.call("晶渊巨像", Color(1.0, 0.24, 0.66), "异次元侵蚀体 · 共鸣者")],
		[0.72, snap], [0.84, snap], [0.98, snap], [1.2, snap], [1.7, snap], [2.6, snap],
		[3.3, snap], [3.42, snap], [3.5, snap],
		[4.2, func() -> void: _check("放完自己关掉", not _n.visible and not _n.is_processing(), "")],
		[4.3, play.call("烛阴", Color(1.0, 0.45, 0.15), "衔火照夜 · 焚塔龙皇")],
		[5.3, func() -> void: _turn = 0.9], [5.7, snap],
		[5.72, func() -> void:
			_check("镜头一转字跟着让", absf((_n.get("_sway") as Vector2).x) > 0.1, str(_n.get("_sway")))
			_turn = -0.9],
		[6.4, snap], [6.45, func() -> void: _turn = 0.0],
		[6.5, play.call("THE LONG NAME", Color(0.4, 0.7, 1.0), "放不下整块缩")],
		[7.8, func() -> void:
			_check("放不下整块缩小", float(_n.get("_fs")) * float(_n.get("_em_w")) <= _n.size.x * 0.701, "")
			_snap()],
		[7.9, play.call("葬神剑主", Color(0.55, 0.75, 1.0), "万剑为冢 · 诸神长眠")], [9.2, snap]]


func _process(_dt: float) -> bool:
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
	_last = us
	_clk += dt
	_cam.rotate_y(_turn * dt)
	while _step < _plan.size() and _clk >= float(_plan[_step][0]):
		(_plan[_step][1] as Callable).call()
		_step += 1
	if _step >= _plan.size():
		print("[boss-title] 通过 %d 失败 %d" % [_ok, _bad])
		return true
	return false


func _check(what: String, ok: bool, more: String) -> void:
	_ok += int(ok)
	_bad += int(not ok)
	print("[boss-title] ", "ok " if ok else "FAIL ", what, " ", more)


func _snap() -> void:
	var img := root.get_texture().get_image()
	img.save_png(_dir.path_join("bt_%s_%02d.png" % [_tag, _shot]))
	print("[boss-title] shot ", _shot, " t=", _n.get("_t"))
	_shot += 1
