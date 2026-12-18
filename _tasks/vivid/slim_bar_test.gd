extends SceneTree
## 圆润描边细条样张（2026-12-17 负责人参考图：底部状态条 + Boss 条）：不进关卡，垫一张图摆出来拍。走 run_hidden：
##   python _tasks/trailer/run_hidden.py . _shots/sb --resolution 1600x900 -s res://_tasks/vivid/slim_bar_test.gd -- <输出目录> [--bg=图片绝对路径] [--tag=xx] [--touch]
## 出 <输出目录>/sb_<tag>_0.png（满血 + 大招倒计时）、_1.png（掉血残影 + 低血 + 换武器）；日志里 [slim-bar] 一行一条检查。
const BkHud := preload("res://scripts/boss_kit/bk_hud.gd")
const StatusStrip := preload("res://scripts/vivid/status_strip.gd")
const Plate := preload("res://scripts/player_plate.gd")
const WX := preload("res://scripts/weapon_xp/wx.gd")

var _dir := ""
var _tag := "d"
var _hud: CanvasLayer
var _boss: Node3D
var _strip: Control
var _t := 0.0
var _step := 0
var _bad := 0


class FakeBoss extends Node3D:
	var boss_name := "晶渊巨像"
	var phase_at: Array[float] = [0.66, 0.33]
	var col_main := Color(1.0, 0.24, 0.66)
	var lv := 90
	var hp := 0.8
	var cd := 7.4
	var pips := 3
	var left := 2

	func hp_ratio() -> float:
		return hp

	func hud_info() -> Dictionary:
		return {"phase": 0 if hp > 0.66 else 1, "phase_name": "一阶", "pips": pips, "pips_left": left, "countdown": cd, "counter": "躲进掩体"}

	func hud_text(_ev: String, _arg: Variant = null) -> Array:
		return []


func _initialize() -> void:
	var bg := ""
	var touch := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--bg="):
			bg = a.trim_prefix("--bg=")
		elif a.begins_with("--tag="):
			_tag = a.trim_prefix("--tag=")
		elif a == "--touch":
			touch = true
		elif not a.begins_with("--"):
			_dir = a
	var tr := TextureRect.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if bg != "":
		tr.texture = ImageTexture.create_from_image(Image.load_from_file(bg))
	root.add_child(tr)
	_boss = FakeBoss.new()
	root.add_child(_boss)
	_hud = BkHud.new()
	_hud.set("mobile", touch)
	root.add_child(_hud)
	var cl := CanvasLayer.new()
	root.add_child(cl)
	_strip = StatusStrip.new()
	_strip.size = Plate.BOT_SIZE
	cl.add_child(_strip)


func _process(dt: float) -> bool:
	_t += dt
	var vs := root.get_visible_rect().size
	_strip.position = Vector2(roundf(vs.x * 0.5 - Plate.BOT_SIZE.x * 0.5), roundf(vs.y - Plate.BOT_SIZE.y - 6.0))
	if _boss.get_meta("on", false) == false:      # 节点的 _ready 要等进了树的下一帧：attach 放到第一帧
		_boss.set_meta("on", true)
		_hud.call("attach", _boss)
		_hud.set("_intro_done", true)
		_hud.call("ult", true)
	if _step == 0:
		_strip.call("feed", 1.0, "30.91万 / 30.91万", 1.0, "360/360", false, 90, 0.62, "fist")
		if _t < 0.1:
			WX.award("fist", 18.0, false, false)
		if _t > 2.2:
			_shot(0)
			_check(_boss.hp_ratio() > 0.0 and float(_hud.call("bar_bottom")) > 0.0, "Boss 条显示（下沿 %.0f）" % float(_hud.call("bar_bottom")))
			_step = 1
			_t = 0.0
			_boss.set("hp", 0.18)
			_boss.set("cd", 3.2)
			_boss.set("left", 0)
	elif _step == 1:
		_strip.call("feed", 0.22, "6.80万 / 30.91万", 0.35, "126/360", false, 90, 0.64, "sword")
		if _t > 0.25:
			_shot(1)
			var x: Control = _strip.get("xp")
			_check(str(x.get("text")).begins_with("剑"), "换武器后经验条跟着切：%s" % str(x.get("text")))
			var hpb: Control = _strip.get("hp")
			_check(float(hpb.get("lag")) > float(hpb.get("k")) + 0.1, "掉血残影还在（k=%.2f lag=%.2f）" % [float(hpb.get("k")), float(hpb.get("lag"))])
			print("[slim-bar] 失败 %d" % _bad)
			quit(1 if _bad > 0 else 0)
	return false


func _check(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
	print("[slim-bar] %s %s" % ["OK  " if ok else "失败", what])


func _shot(i: int) -> void:
	var img := root.get_texture().get_image()
	var p := "%s/sb_%s_%d.png" % [_dir if _dir != "" else "res://_shots", _tag, i]
	img.save_png(ProjectSettings.globalize_path(p) if p.begins_with("res://") else p)
	var j := "res://_shots/preview/sb_%s_%d.jpg" % [_tag, i]
	img.save_jpg(ProjectSettings.globalize_path(j), 0.88)
	print("[slim-bar] 图 %d → %s" % [i, j])
