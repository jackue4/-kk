extends CanvasLayer
## 上古传承「紫电双斩」的节拍环（2026-12-02；设计 DESIGN.md 第七节 3C：电闪节拍）。kit 建、挂在 kit 下，每帧问 kit.beat_info()：
##   {on: 这会儿在 M1 连段里、节拍点还没过完, left: 离节拍点还有几秒（负 = 已过）, lead: 这一刀从判定到节拍点多久, win: 窗口半宽（±秒）, aw}
## 画法：
##   · 触屏：「攻」键外一圈电紫细环（墨紫衬底 + 电紫 + 进窗口时白芯），从键半径 ×1.8 收到键边，收到键边那一刻 = 节拍点；
##   · 桌面（没有触屏层）：屏幕中心偏下 70 像素一个同款小环（半径 26）。
##   · 完美斩（burst(true)）：环炸成一圈樱粉花瓣（八片菱形往外飞）+ 一圈白环往外胀；按早 / 按晚（burst(false)）：环灰一下抖两抖。
## 只画线、不挡按钮（mouse_filter 忽略）。手机上看不清环也能听：节拍点那一下 kit 放「叮」。故意不写 class_name。

const INK := Color(0.12, 0.02, 0.22, 0.85)
const ELEC := Color(0.66, 0.38, 1.0, 0.95)
const ELEC_AW := Color(0.62, 0.86, 1.0, 0.95)
const SAKURA := Color(1.0, 0.62, 0.8, 1.0)

var kit: Node = null
var _cv: Control = null
var _touch_wr: WeakRef = null
var _touch_look_t := 0.0
var _burst_t := -1.0
var _burst_ok := false
var _burst_c := Vector2.ZERO
var _burst_r := 30.0
var _fade := 0.0
var last_on := false            # 自检：这一帧环画没画
var shown_frames := 0


func _ready() -> void:
	layer = 9
	_cv = Control.new()
	_cv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cv.draw.connect(_draw_cv)
	add_child(_cv)


func burst(perfect: bool) -> void:
	_burst_t = 0.0
	_burst_ok = perfect
	var cr := _center_r()
	_burst_c = cr[0]
	_burst_r = cr[1]


func _touch() -> Node:
	var t: Node = _touch_wr.get_ref() as Node if _touch_wr != null else null
	if t != null and is_instance_valid(t):
		return t
	_touch_look_t -= get_process_delta_time()
	if _touch_look_t > 0.0:
		return null
	_touch_look_t = 2.0
	for n: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n.has_method("_btn_pos") and n.has_method("_btn_r") and n.get("BUTTONS") != null:
			_touch_wr = weakref(n)
			return n
	return null


## [圆心, 键半径]（画布坐标）
func _center_r() -> Array:
	var vs := get_viewport().get_visible_rect().size
	var t := _touch()
	if t != null and (not (t is CanvasLayer) or (t as CanvasLayer).visible):
		var bs: Variant = t.get("BUTTONS")
		if bs is Array:
			for b: Variant in bs:
				if b is Dictionary and str((b as Dictionary).get("id", "")) == "attack":
					var c: Vector2 = t.call("_btn_pos", b)
					var r := float(t.call("_btn_r", b))
					if t is CanvasLayer:
						var xf := (t as CanvasLayer).transform
						c = xf * c
						r *= xf.get_scale().x
					return [c, r]
	return [Vector2(vs.x * 0.5, vs.y * 0.5 + 70.0), 26.0]


func _process(dt: float) -> void:
	if _burst_t >= 0.0:
		_burst_t += dt
		if _burst_t > 0.4:
			_burst_t = -1.0
	var info: Dictionary = kit.call("beat_info") if kit != null and is_instance_valid(kit) and kit.has_method("beat_info") else {}
	var on := bool(info.get("on", false))
	_fade = move_toward(_fade, 1.0 if on else 0.0, dt * (12.0 if on else 6.0))
	last_on = on
	if on:
		shown_frames += 1
	_cv.queue_redraw()


func _ring(c: Vector2, r: float, col: Color, w: float) -> void:
	_cv.draw_arc(c, r, 0.0, TAU, 48, col, w, true)


func _draw_cv() -> void:
	var info: Dictionary = kit.call("beat_info") if kit != null and is_instance_valid(kit) and kit.has_method("beat_info") else {}
	var cr := _center_r()
	var c: Vector2 = cr[0]
	var r0 := float(cr[1])
	var aw := bool(info.get("aw", false))
	var el := ELEC_AW if aw else ELEC
	if _fade > 0.01:
		var left := float(info.get("left", 0.0))
		var lead := maxf(float(info.get("lead", 0.13)), 0.05)
		var win := float(info.get("win", 0.06))
		var u := clampf(left / lead, 0.0, 1.0)
		var r := r0 * (1.0 + 0.8 * u) + 4.0
		var inwin := absf(left) <= win
		var a := _fade
		# 墨紫衬底 + 电紫 + 进窗口白芯
		_ring(c, r, Color(INK.r, INK.g, INK.b, INK.a * a), 8.0 if inwin else 6.0)
		_ring(c, r, Color(el.r, el.g, el.b, el.a * a), 4.0 if inwin else 3.0)
		if inwin:
			_ring(c, r, Color(1, 1, 1, 0.95 * a), 1.6)
		# 键边一道很淡的目标环（收到这里 = 节拍点）
		_ring(c, r0 + 4.0, Color(el.r, el.g, el.b, 0.28 * a), 1.5)
		# 环上四个小刻点（电闪的锯齿）
		for k in 4:
			var ang := TAU * float(k) / 4.0 + 0.4
			var p := c + Vector2(cos(ang), sin(ang)) * r
			_cv.draw_line(p - Vector2(cos(ang), sin(ang)) * 5.0, p + Vector2(cos(ang), sin(ang)) * 5.0, Color(1, 1, 1, 0.7 * a), 2.0)
	if _burst_t >= 0.0:
		var k2 := _burst_t / 0.4
		var cb := _burst_c
		if _burst_ok:
			_ring(cb, _burst_r * (1.0 + 1.1 * k2) + 4.0, Color(1, 1, 1, 1.0 - k2), 4.0 * (1.0 - k2) + 1.0)
			_ring(cb, _burst_r * (1.0 + 0.7 * k2) + 4.0, Color(el.r, el.g, el.b, 1.0 - k2), 3.0)
			for i in 8:
				var ang2 := TAU * float(i) / 8.0 + 0.2
				var d := Vector2(cos(ang2), sin(ang2))
				var p2 := cb + d * (_burst_r + 8.0 + 46.0 * k2)
				var s := 7.0 * (1.0 - k2 * 0.6)
				var side := Vector2(-d.y, d.x)
				var pts := PackedVector2Array([p2 + d * s * 1.6, p2 + side * s * 0.7, p2 - d * s * 0.8, p2 - side * s * 0.7])
				_cv.draw_colored_polygon(pts, Color(SAKURA.r, SAKURA.g, SAKURA.b, 1.0 - k2))
		else:
			var sh := sin(_burst_t * 70.0) * 4.0 * (1.0 - k2)
			_ring(cb + Vector2(sh, 0.0), _burst_r + 4.0, Color(0.55, 0.55, 0.6, 0.7 * (1.0 - k2)), 2.5)
