extends CanvasLayer
## 天羽剑诀（2026-12-02）凌空瞄准的准星（DESIGN 第七节）：屏幕正中一个四翎形准星（四根小翎朝里指 + 中心一点，墨线 + 紫藤芯）。
## 只本机、只悬停时显示；准星下有敌人（kit 每帧 set_lock）时四翎变朱红、往里收一下。手机优先：尺寸按屏幕高算（约 36 像素 @ 720 高），不挡按钮（屏幕正中没有按钮）。
## 故意不写 class_name。

var _ctl: Control = null
var _on := false
var _a := 0.0
var _lock := false
var _lock_k := 0.0
var _kick := 0.0
var aw := false


static func make() -> CanvasLayer:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or DisplayServer.get_name() == "headless":
		return null
	var me: CanvasLayer = (load("res://scripts/inherit/tianyu_jianjue/tj_aim.gd") as GDScript).new()
	me.name = "TjAim"
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	layer = 6
	_ctl = Control.new()
	_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_ctl)
	_ctl.draw.connect(_draw_aim)


func show_aim(on: bool) -> void:
	_on = on


func set_lock(on: bool) -> void:
	if on and not _lock:
		_kick = 1.0
	_lock = on


## 射一发：准星往外弹一下
func shot() -> void:
	_kick = maxf(_kick, 0.7)


func shown() -> bool:
	return _a > 0.5


func _process(dt: float) -> void:
	_a = move_toward(_a, 1.0 if _on else 0.0, dt * 6.0)
	_lock_k = move_toward(_lock_k, 1.0 if _lock else 0.0, dt * 8.0)
	_kick = maxf(_kick - dt * 5.0, 0.0)
	visible = _a > 0.01
	if visible and _ctl != null:
		_ctl.queue_redraw()


func _draw_aim() -> void:
	var vs := _ctl.get_viewport_rect().size
	var c := vs * 0.5
	var u := vs.y / 720.0
	var a := _a
	var ink := Color(0.05, 0.03, 0.12, 0.9 * a)
	var core := Color(0.78, 0.58, 1.0, a) if not aw else Color(1.0, 0.45, 0.3, a)
	var red := Color(1.0, 0.25, 0.15, a)
	var col := core.lerp(red, _lock_k)
	var gap := (16.0 - 5.0 * _lock_k + 7.0 * _kick) * u * lerpf(1.6, 1.0, a)
	var L := 13.0 * u
	var w := 4.2 * u
	for k in 4:
		var dir := Vector2.RIGHT.rotated(PI * 0.5 * float(k) + PI * 0.25)
		var p0 := c + dir * (gap + L)
		var p1 := c + dir * gap
		var side := dir.orthogonal()
		# 一根小翎：外头宽、往里收成尖（墨线衬底 + 芯）
		var pts := PackedVector2Array([p0 + side * w, p1, p0 - side * w, p0 + dir * 3.0 * u])
		var pts_in := PackedVector2Array([p0 + side * w * 0.5 - dir * 1.5 * u, p1 + dir * 2.5 * u, p0 - side * w * 0.5 - dir * 1.5 * u, p0 + dir * 1.2 * u])
		_ctl.draw_colored_polygon(_grow(pts, c, 2.2 * u), ink)
		_ctl.draw_colored_polygon(pts_in, col)
	# 中心一点
	_ctl.draw_circle(c, 3.4 * u, ink)
	_ctl.draw_circle(c, 1.8 * u, Color(1, 1, 1, a) if _lock_k < 0.5 else col)


## 多边形往外撑 d 像素（简单按离中心的方向推，墨线衬底用）
static func _grow(pts: PackedVector2Array, _c: Vector2, d: float) -> PackedVector2Array:
	var mid := Vector2.ZERO
	for p in pts:
		mid += p
	mid /= float(maxi(pts.size(), 1))
	var out := PackedVector2Array()
	for p in pts:
		var v := p - mid
		out.append(p + (v.normalized() * d if v.length_squared() > 0.01 else Vector2.ZERO))
	return out
