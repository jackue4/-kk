extends SceneTree
## 「晴空漫画」演出类界面样张（2026-12-08）：不进游戏，把境界突破横幅（realm_banner.gd）/ 全屏播报（realm_broadcast.gd）/ 通用载入页（load_veil.gd）
## 摆出来按时间点截图。用法（要真窗口，走 run_hidden）：
##   python _tasks/trailer/run_hidden.py . _shots/ovg --resolution 1600x900 -s res://_tasks/vivid/overlay_gallery.gd -- <输出目录> [--page=fx|veil] [--tag=xx] [--web-fonts]
## fx 页：假天空底 + 横幅 + 播报，出 ovg_fx_<tag>_0..3.jpg；veil 页：载入页，出 ovg_veil_<tag>_0..3.jpg。
## load 页：进图黑场上的载入字（level_select.gd 的 fade + set_loading），出 ovg_load_<tag>_0..4.jpg：
##   0 字刚出、槽拉开半路 / 1 「木兰草原 · 载入中」/ 2 换成「正在匹配道友 …」/ 3 Warm 逐步改字（长句）/ 4 黑场退到半透明、亮底上看字

const UiStyle := preload("res://scripts/ui_style.gd")
const Banner := preload("res://scripts/realm_banner.gd")
const Broadcast := preload("res://scripts/realm_broadcast.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const LevelSelect := preload("res://scripts/level_select.gd")

var _dir := ""
var _page := "fx"
var _tag := "d"
var _t0 := 0
var _shot := 0
var _shots: Array = []
var _banner: Control
var _bc: CanvasLayer
var _veil: Control
var _bc_played := false
var _finished := false
var _lv: CanvasLayer
var _ls_step := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	UiStyle.force_bundled = args.has("--web-fonts")
	_dir = args[0] if args.size() > 0 and not str(args[0]).begins_with("--") else ProjectSettings.globalize_path("res://_shots/preview")
	for a: String in args:
		if a.begins_with("--page="):
			_page = a.get_slice("=", 1)
		elif a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
	var sky := Control.new()
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.draw.connect(func() -> void:
		var s := sky.size
		sky.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0.0), Vector2(s.x, s.y * 0.62), Vector2(0.0, s.y * 0.62)]),
				PackedColorArray([Color("7fa6e8"), Color("7fa6e8"), Color("e9c6d8"), Color("e9c6d8")]))
		sky.draw_rect(Rect2(0.0, s.y * 0.62, s.x, s.y * 0.38), Color("6f9a5a"))
		for i in 9:
			sky.draw_rect(Rect2(80.0 + 190.0 * float(i), s.y * 0.62 - 40.0 - 30.0 * float(i % 3), 120.0, 40.0 + 30.0 * float(i % 3)), Color("9a8f86")))
	root.add_child(sky)
	if _page == "veil":
		_veil = LoadVeil.make(root, "启 灵", "引 星 入 界")
		_shots = [0.16, 0.9, 1.5, 1.82]
	elif _page == "load":
		_lv = LevelSelect.new()
		root.add_child(_lv)
		_shots = [0.32, 0.9, 1.6, 2.4, 3.3]
	else:
		var hud := CanvasLayer.new()
		root.add_child(hud)
		_banner = Banner.new()
		hud.add_child(_banner)
		_banner.call("show_realm", "筑基期", Realm.line_color(Realm.LIST[1]))
		_bc = Broadcast.make(root, "结婴功成", "某某道友 于木兰草原凝结元婴 · 天地同贺", "贺", 0.72)
		_shots = [0.32, 0.62, 1.4, 3.5]
	_t0 = Time.get_ticks_msec()


func _process(_dt: float) -> bool:
	var t := float(Time.get_ticks_msec() - _t0) / 1000.0
	if _page == "veil" and _veil != null and is_instance_valid(_veil):
		_veil.set("progress", clampf(t / 1.6, 0.0, 1.0) * 0.7)
		if t > 1.2 and not _finished:
			_finished = true
			_veil.call("finish")
	if _page == "load":
		var plan := [0.05, 0.2, 1.2, 1.9, 2.8]
		if _ls_step < plan.size() and t >= float(plan[_ls_step]):
			match _ls_step:
				0:
					_lv.call("fade", 1.0, 0.05)      # _initialize 里节点还没 _ready，第一帧之后再盖黑场
				1:
					_lv.call("set_loading", "木兰草原 · 载入中")
				2:
					_lv.call("set_loading", "正在匹配道友 …")
				3:
					_lv.call("set_loading", "木兰草原 · 同队真人 1 位 · AI 道友补位 2 位")
				4:
					var fr: ColorRect = _lv.get("_fade")
					fr.color.a = 0.25
			_ls_step += 1
	if _page == "fx" and not _bc_played and t > 0.25:
		_bc_played = true
		_bc.call("play")
	if _shot < _shots.size() and t >= float(_shots[_shot]):
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		if img.get_width() > 1200:
			img.resize(1200, int(round(float(img.get_height()) * 1200.0 / float(img.get_width()))), Image.INTERPOLATE_LANCZOS)
		var out := _dir.path_join("ovg_%s_%s_%d.jpg" % [_page, _tag, _shot])
		img.save_jpg(out, 0.88)
		print("saved ", out, " t=", t)
		_shot += 1
	return _shot >= _shots.size() or t > 8.0
