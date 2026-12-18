extends Node3D
## 学院大厅的两块 LED 大屏（2026-12-11）：西边「学院公告」（一张一张轮着放）、东边「学院排行榜」（前五名）。
## 各一个 SubViewport，只在内容变的那一帧重画一次（UPDATE_ONCE），平时不费。走到跟前按键看完整的：ac_notice_ui.gd / ac_rank_ui.gd。
## 故意不写 class_name：用 preload 引用。

const SH := preload("res://shaders/academy/ac_screen.gdshader")
const VK := preload("res://scripts/vivid/vk.gd")
const Data := preload("res://scripts/academy/ac_data.gd")
const W := 1120
const H := 480
const FLIP := 9.0                # 公告几秒换一张
const RANK_T := 4.0              # 排行榜几秒看一次有没有变

var hub: Node
var _vp: Array[SubViewport] = []
var _cv: Array[Control] = []
var _mats: Array[ShaderMaterial] = []
var _notes: Array = []
var _ni := 0
var _t := 0.0
var _rt := 0.0
var _rows: Array = []
var _sig := ""
var _boot := 4                   # 开头几帧字体 / 贴图才齐，多画几次


func _ready() -> void:
	_notes = Data.notices()
	var camp: Node = hub.get("campus")
	var scr: Dictionary = (camp.get("info") as Dictionary)["screens"]
	for k: String in ["notice", "rank"]:
		var d: Dictionary = scr[k]
		var vp := SubViewport.new()
		var kk := 0.75 if bool(hub.get("mobile")) else 1.0
		vp.size = Vector2i(int(W * kk), int(H * kk))
		vp.size_2d_override = Vector2i(W, H)
		vp.size_2d_override_stretch = true
		vp.disable_3d = true
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(vp)
		var cv := Control.new()
		cv.size = Vector2(W, H)
		cv.draw.connect(_draw_notice.bind(cv) if k == "notice" else _draw_rank.bind(cv))
		vp.add_child(cv)
		var q := MeshInstance3D.new()
		q.name = "Screen_" + k
		var qm := QuadMesh.new()
		qm.size = Vector2(float(d["w"]), float(d["h"]))
		q.mesh = qm
		var m := ShaderMaterial.new()
		m.shader = SH
		m.set_shader_parameter("pic", vp.get_texture())
		q.material_override = m
		var b := Basis(Vector3.UP, float(d["yaw"]))
		var p: Array = d["pos"]
		q.transform = Transform3D(b, Vector3(float(p[0]), float(p[1]), float(p[2])) + b.z * 0.1)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		(camp.get("night_mats") as Array).append(m)
		_vp.append(vp)
		_cv.append(cv)
		_mats.append(m)
	_rows = Data.ranking(hub)


func _redraw(i: int) -> void:
	_cv[i].queue_redraw()
	_vp[i].render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(dt: float) -> void:
	if hub == null or not bool(hub.get("active")):
		return
	if _boot > 0:
		_boot -= 1
		_redraw(0)
		_redraw(1)
	_t += dt
	if _t > FLIP:
		_t = 0.0
		_ni = (_ni + 1) % maxi(_notes.size(), 1)
		_redraw(0)
	_rt -= dt
	if _rt <= 0.0:
		_rt = RANK_T
		_rows = Data.ranking(hub)
		var sig := ""
		for r: Dictionary in _rows.slice(0, 5):
			sig += "%s/%d/%d;" % [str(r["name"]), int(r["lv"]), int(r["power"])]
		if sig != _sig:
			_sig = sig
			_redraw(1)


# ---------- 画 ----------

func _base(cv: Control, a: Color, b: Color, title: String, en: String, tint: Color) -> void:
	VK.fill_vgrad(cv, PackedVector2Array([Vector2.ZERO, Vector2(W, 0), Vector2(W, H), Vector2(0, H)]), a, b)
	# 斜着的大色带
	VK.fill(cv, PackedVector2Array([Vector2(W * 0.60, 0), Vector2(W * 0.86, 0), Vector2(W * 0.62, H), Vector2(W * 0.36, H)]), Color(1, 1, 1, 0.035))
	VK.fill(cv, PackedVector2Array([Vector2(W * 0.90, 0), Vector2(W * 0.94, 0), Vector2(W * 0.70, H), Vector2(W * 0.66, H)]), Color(1, 1, 1, 0.05))
	for x in range(0, W, 56):
		cv.draw_line(Vector2(x, 0), Vector2(x, H), Color(1, 1, 1, 0.03), 1.0)
	for y in range(0, H, 56):
		cv.draw_line(Vector2(0, y), Vector2(W, y), Color(1, 1, 1, 0.03), 1.0)
	# 顶条
	cv.draw_rect(Rect2(0, 0, W, 92), Color(0.03, 0.05, 0.14, 0.55))
	cv.draw_rect(Rect2(0, 92, W, 4), tint)
	VK.fill(cv, VK.para(Rect2(34, 24, 18, 46)), tint)
	VK.fill(cv, VK.para(Rect2(58, 24, 9, 46)), Color.WHITE)
	var w := VK.text(cv, VK.title(), title, 84, 48, 54, Color.WHITE)
	VK.text(cv, VK.title(), en, 84 + w + 20, 58, 24, Color(tint.lerp(Color.WHITE, 0.35), 0.95))
	for i in 3:
		VK.fill(cv, VK.para(Rect2(W - 130 + i * 32, 34, 24, 26)), tint if i == 0 else Color(1, 1, 1, 0.25))


func _draw_notice(cv: Control) -> void:
	_base(cv, Color("3a5bff"), Color("18237a"), "学院公告", "NOTICE", Color("36e4ff"))
	if _notes.is_empty():
		return
	var n: Dictionary = _notes[_ni % _notes.size()]
	var col := Color(str(n.get("col", "#ff4fa3")))
	var f := VK.title()
	var tag := str(n.get("tag", ""))
	var x := 60.0
	if tag != "":
		var tw := VK.text_w(f, tag, 32) + 44.0
		VK.fill(cv, VK.para(Rect2(x, 130, tw, 50), 0.16), col)
		VK.text(cv, f, tag, x + tw * 0.5, 155, 32, Color.WHITE, 1)
		x += tw + 24.0
	VK.text(cv, f, str(n.get("title", "")), x, 156, VK.fit_fs(f, str(n.get("title", "")), 60, W - x - 50.0), Color.WHITE)
	var y := 246.0
	for s: Variant in (n.get("lines", []) as Array).slice(0, 3):
		var t := str(s)
		cv.draw_circle(Vector2(76, y), 8.0, col.lightened(0.25), true, -1.0, true)
		VK.text(cv, VK.body(), t, 104, y, VK.fit_fs(VK.body(), t, 38, W - 150.0, 20), Color(0.93, 0.96, 1.0))
		y += 66.0
	# 第几张
	var cx := W * 0.5 - float(_notes.size() - 1) * 17.0
	for i in _notes.size():
		var on := i == _ni % _notes.size()
		VK.fill(cv, VK.para(Rect2(cx + i * 34.0 - (16.0 if on else 10.0), H - 34, 32.0 if on else 20.0, 12)), Color("36e4ff") if on else Color(1, 1, 1, 0.35))


func _draw_rank(cv: Control) -> void:
	_base(cv, Color("5a35d8"), Color("1c1666"), "学院排行榜", "RANKING", Color("ffd84a"))
	var f := VK.title()
	var y := 136.0
	var me := {}
	for r: Dictionary in _rows:
		if bool(r.get("me", false)):
			me = r
	var top := _rows.slice(0, 5)
	if not me.is_empty() and int(me["no"]) > 5:
		top = _rows.slice(0, 4) + [me]
	for r2: Dictionary in top:
		var no := int(r2["no"])
		var mine := bool(r2.get("me", false))
		var bc: Color = [Color("ffd84a"), Color("cfe0ff"), Color("ffae6b")][no - 1] if no <= 3 else Color(1, 1, 1, 0.55)
		VK.fill(cv, VK.para(Rect2(40, y - 27, W - 80, 56), 0.16), Color(1.0, 0.31, 0.64, 0.75) if mine else Color(1, 1, 1, 0.09 if no % 2 == 1 else 0.05))
		VK.fill(cv, VK.para(Rect2(40, y - 27, 84, 56), 0.16), bc if no <= 3 else Color(1, 1, 1, 0.14))
		VK.text(cv, f, str(no), 82, y, 40, Color("1b1440") if no <= 3 else Color.WHITE, 1)
		var w := VK.text(cv, f, str(r2["name"]), 152, y, 38, Color.WHITE)
		if bool(r2.get("npc", false)):
			VK.text(cv, VK.body(), "学院 NPC", 152 + w + 16, y + 4, 20, Color(1, 1, 1, 0.5))
		VK.text(cv, VK.body(), str(r2["rank"]), 640, y, 28, Color(0.86, 0.90, 1.0))
		VK.text(cv, f, str(r2["pw"]), W - 64, y, 40, Color("ffe68a"), 2)
		y += 66.0
