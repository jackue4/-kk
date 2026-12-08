extends SceneTree
## 择境 / 入境两页的「晴空漫画」样张（2026-12-08）：同 _tasks/ui_kit/select_test.gd，但按真实时间等动效放完再拍（那个按帧数拍，拍到的是进场半路）。
## 用法：python _tasks/trailer/run_hidden.py . _shots/selg --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/vivid/select_gallery.gd -- <输出目录> [--tag=xx] [--web-fonts]
## 出 sel_<tag>_cards_mid.jpg（卡片进场半路）/ sel_<tag>_cards.jpg / sel_<tag>_modes.jpg / sel_<tag>_modes_lab.jpg（天工秘所，元婴存档）/ sel_<tag>_locked.jpg（炼气存档硬开沙海古墟的入境页，看锁）

const LevelSelect := preload("res://scripts/level_select.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Profile := preload("res://scripts/raid_profile.gd")

var _dir := ""
var _tag := "d"
var _ui: CanvasLayer
var _t0 := 0
var _step := 0


class FakeNet:
	extends Node
	func start_discovery() -> void:
		pass
	func stop_discovery() -> void:
		pass


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	UiStyle.force_bundled = args.has("--web-fonts")
	_dir = args[0] if args.size() > 0 and not str(args[0]).begins_with("--") else ProjectSettings.globalize_path("res://_shots/preview")
	for a: String in args:
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
	var bg := ColorRect.new()
	bg.color = Color(0.42, 0.44, 0.47)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_ui = LevelSelect.new()
	root.add_child(_ui)
	_t0 = Time.get_ticks_msec()


func _save(name: String) -> void:
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if img.get_width() > 1200:
		img.resize(1200, int(round(float(img.get_height()) * 1200.0 / float(img.get_width()))), Image.INTERPOLATE_LANCZOS)
	img.save_jpg(_dir.path_join("sel_%s_%s.jpg" % [_tag, name]), 0.88)
	print("saved ", name)


func _process(_dt: float) -> bool:
	var t := float(Time.get_ticks_msec() - _t0) / 1000.0
	var plan := [0.2, 0.42, 1.3, 1.5, 2.6, 2.8, 3.9, 4.1, 5.2]
	if _step >= plan.size() or t < float(plan[_step]):
		return false
	match _step:
		0:
			_ui.open()
		1:
			_save("cards_mid")
		2:
			_save("cards")
			var net := FakeNet.new()
			root.add_child(net)
			_ui.net = net
			_ui.pick(0)
		3:
			pass
		4:
			_save("modes")
			_ui.close()
			Profile.data()["realm"] = 3
		5:
			_ui.open_level("lab")
		6:
			_save("modes_lab")
			_ui.close()
			Profile.data()["realm"] = 0
		7:
			# 境界不够：open_level 不开；这里直接开卡片页再硬翻到沙海古墟的入境页，看画框上的锁
			_ui.open()
			_ui.call("pick", 1)
		8:
			_save("locked")
			_step += 1
			return true
	_step += 1
	return false
