extends CanvasLayer
## 金芒破邪（2026-12-02）扫星点锁的锁定框（DESIGN 第七节）：只本机、只按住 E 时显示（手机优先：尺寸按屏幕高算，不挡按钮）。
##   · 屏幕正中一个七芒星准星（墨线 + 符黄芯）；点满了（4 / 觉醒 8 枚）准星变白
##   · 每个被点的人：屏幕上一个朱砂方框跟着他（框角四个小三角、墨线衬底）+ 框上方一排小星（几枚）
##   · 四角压一圈很淡的星图纹（四个角各一小段带点的弧线），按住时才有 —— 「举着望远镜」
## kit 每帧 set_marks([[节点, 枚数], …], 满了没)。故意不写 class_name。

var _ctl: Control = null
var _on := false
var _a := 0.0
var _marks: Array = []
var _full := false
var _t := 0.0
var aw := false


static func make() -> CanvasLayer:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or DisplayServer.get_name() == "headless":
		return null
	var me: CanvasLayer = (load("res://scripts/inherit/jinmang_poxie/jp_lock.gd") as GDScript).new()
	me.name = "JpLock"
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	layer = 6
	_ctl = Control.new()
	_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ctl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_ctl)
	_ctl.draw.connect(_draw_lock)


func show_lock(on: bool) -> void:
	_on = on


func set_marks(list: Array, full: bool) -> void:
	_marks = list
	_full = full


func shown() -> bool:
	return _a > 0.5


func _process(dt: float) -> void:
	_t += dt
	_a = move_toward(_a, 1.0 if _on else 0.0, dt * 7.0)
	visible = _a > 0.01
	if visible and _ctl != null:
		_ctl.queue_redraw()


func _star(c: Vector2, r: float, col: Color, ink: Color, rot: float) -> void:
	for k in 7:
		var a := TAU * float(k) / 7.0 - PI * 0.5 + rot
		var d := Vector2(cos(a), sin(a))
		var s := d.orthogonal()
		var tip := c + d * r
		var base := c + d * r * 0.42
		var w := r * 0.2
		_ctl.draw_colored_polygon(PackedVector2Array([base + s * w * 1.5, tip + d * 2.0, base - s * w * 1.5]), ink)
		_ctl.draw_colored_polygon(PackedVector2Array([base + s * w, tip, base - s * w]), col)
	_ctl.draw_circle(c, r * 0.22, ink)
	_ctl.draw_circle(c, r * 0.13, col)


func _draw_lock() -> void:
	var vp := _ctl.get_viewport()
	var vs := _ctl.get_viewport_rect().size
	var u := vs.y / 720.0
	var a := _a
	var ink := Color(0.06, 0.03, 0.0, 0.85 * a)
	var paper := Color(1.0, 0.88, 0.48, a) if not aw else Color(0.8, 0.96, 1.0, a)
	var red := Color(0.86, 0.15, 0.08, a)
	var c := vs * 0.5
	# 四角的星图纹（很淡）
	var faint := Color(paper.r, paper.g, paper.b, 0.18 * a)
	for k in 4:
		var corner := Vector2(vs.x if k % 2 == 1 else 0.0, vs.y if k >= 2 else 0.0)
		var to_c := (c - corner).normalized()
		var p0 := corner + to_c * 70.0 * u
		_ctl.draw_arc(corner, 110.0 * u, to_c.angle() - 0.5, to_c.angle() + 0.5, 12, faint, 2.0 * u)
		_ctl.draw_circle(p0, 3.0 * u, faint)
		_ctl.draw_circle(p0 + to_c.orthogonal() * 22.0 * u, 2.0 * u, faint)
	# 准星：七芒星
	_star(c, 15.0 * u * lerpf(1.5, 1.0, a), Color(1, 1, 1, a) if _full else paper, ink, _t * 0.8)
	# 被点的人：朱砂方框 + 星数
	var cam := vp.get_camera_3d() if vp != null else null
	if cam == null:
		return
	for m: Variant in _marks:
		var arr := m as Array
		var n: Node3D = arr[0] as Node3D if arr.size() > 0 and arr[0] is Node3D and is_instance_valid(arr[0]) else null
		if n == null:
			continue
		var wp := n.global_position + Vector3.UP * 1.1
		if n.has_method("aim_point"):
			wp = n.call("aim_point")
		elif n.has_method("center"):
			wp = n.call("center")
		if cam.is_position_behind(wp):
			continue
		var sp := cam.unproject_position(wp)
		var dist := cam.global_position.distance_to(wp)
		var h := clampf(900.0 / maxf(dist, 1.0), 22.0, 70.0) * u
		var w := h * 0.8
		var r := Rect2(sp - Vector2(w, h), Vector2(w, h) * 2.0)
		var t := 9.0 * u
		for k in 4:
			var cx := r.position.x if k % 2 == 0 else r.end.x
			var cy := r.position.y if k < 2 else r.end.y
			var dx := 1.0 if k % 2 == 0 else -1.0
			var dy := 1.0 if k < 2 else -1.0
			var pts := PackedVector2Array([Vector2(cx, cy), Vector2(cx + dx * t * 1.6, cy), Vector2(cx, cy + dy * t * 1.6)])
			_ctl.draw_colored_polygon(_grow(pts, 2.0 * u), ink)
			_ctl.draw_colored_polygon(pts, red)
		_ctl.draw_rect(r, Color(red.r, red.g, red.b, 0.55 * a), false, 1.6 * u)
		var cnt := int(arr[1]) if arr.size() > 1 else 1
		for i in cnt:
			_star(Vector2(sp.x + (float(i) - float(cnt - 1) * 0.5) * 16.0 * u, r.position.y - 11.0 * u), 7.0 * u, Color(1, 1, 1, a), ink, 0.0)


static func _grow(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var mid := Vector2.ZERO
	for p in pts:
		mid += p
	mid /= float(maxi(pts.size(), 1))
	var out := PackedVector2Array()
	for p in pts:
		var v := p - mid
		out.append(p + (v.normalized() * d if v.length_squared() > 0.01 else Vector2.ZERO))
	return out
