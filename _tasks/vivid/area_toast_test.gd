extends SceneTree
## 地名提示（scripts/vivid/area_toast.gd）样张 + 小自检（2026-12-16）：不进关卡，垫一张图按时间点截图。走 run_hidden：
##   python _tasks/trailer/run_hidden.py . _shots/at --resolution 1600x900 -s res://_tasks/vivid/area_toast_test.gd -- <输出目录> [--bg=图片绝对路径] [--tag=xx]
## 出 at_<tag>_00..NN.png；日志里 [area-toast] 一行一条检查结果。
const AreaToast := preload("res://scripts/vivid/area_toast.gd")

## [第几秒, 做什么]：起一条 / 截图 / 检查
const SUB1 := "全向十字路口 · 推荐战力 [color=#ffe3a6]3.75万[/color]"
const SUB2 := "涩谷 · 推荐战力 [color=#ff8a7a]16.8万[/color]"
var _dir := ""
var _tag := "d"
var _n: Control
var _clk := 0.0      # 和组件同一种钟（一帧最多走 0.1 秒），截图卡一下不会跑偏
var _last := 0
var _step := 0
var _shot := 0
var _ok := 0
var _bad := 0
var _draws := 0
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
	var tr := TextureRect.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if bg != "":
		tr.texture = ImageTexture.create_from_image(Image.load_from_file(bg))
	root.add_child(tr)
	var hud := CanvasLayer.new()
	root.add_child(hud)
	_n = AreaToast.new()
	_n.draw.connect(func() -> void: _draws += 1)
	hud.add_child(_n)
	var play := func(a: String, b: String) -> Callable: return func() -> void: _n.call("show_place", a, b, Color("ffd98a"))
	var snap := func() -> void: _snap()
	_plan = [[0.3, play.call("涩谷", SUB1)], [0.4, snap], [0.5, snap], [0.62, snap], [0.8, snap], [1.4, snap],
		[1.5, func() -> void: _draws = 0],
		[2.6, func() -> void: _check("停着的时候不重画", _draws == 0, str(_draws))],
		[3.75, snap], [3.88, snap], [4.0, snap],
		[4.6, func() -> void: _check("放完自己关掉", not _n.visible and not _n.is_processing(), "")],
		[4.7, play.call("北山峠道", SUB2)], [5.0, snap], [5.8, snap],
		[6.0, play.call("滨水步道", "涩谷 · 推荐战力 [color=#ffe3a6]5.49万[/color]")],
		[7.2, func() -> void:
			_check("亮着时来新的：旧的让位、新的起来", str(_n.get("_text")) == "滨水步道", str(_n.get("_text")))
			_snap()],
		[7.3, play.call("滨水步道", "涩谷 · 推荐战力 [color=#ffe3a6]5.49万[/color]")],
		[7.5, func() -> void: _check("同一条再来不重起", float(_n.get("_t")) > 0.5 and float(_n.get("_out")) < 0.0, "")],
		[7.6, func() -> void:
			_n.call("replay")
			_check("重放从头开始", float(_n.get("_t")) == 0.0, "")],
		[7.7, func() -> void: _n.set("max_w", 180.0)],
		[8.6, func() -> void:
			_check("放不下整块缩小", float(_n.get("_rows")[0]["half"]) * 2.0 <= 181.0, "")
			_snap()]]


func _process(_dt: float) -> bool:
	var us := Time.get_ticks_usec()
	_clk += clampf(float(us - _last) * 1e-6, 0.0, 0.1) if _last > 0 else 0.0
	_last = us
	var t := _clk
	while _step < _plan.size() and t >= float(_plan[_step][0]):
		(_plan[_step][1] as Callable).call()
		_step += 1
	if _step >= _plan.size():
		print("[area-toast] 通过 %d 失败 %d" % [_ok, _bad])
		return true
	return false


func _check(what: String, ok: bool, more: String) -> void:
	_ok += int(ok)
	_bad += int(not ok)
	print("[area-toast] ", "ok " if ok else "FAIL ", what, " ", more)


func _snap() -> void:
	var img := root.get_texture().get_image()
	img.save_png(_dir.path_join("at_%s_%02d.png" % [_tag, _shot]))
	print("[area-toast] shot ", _shot, " t=", _n.get("_t"), " out=", _n.get("_out"))
	_shot += 1
