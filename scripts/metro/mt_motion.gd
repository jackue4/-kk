extends RefCounted
## UI-01 公用套件的动效零件（样子是都市计划定的，用户 2026-12-29：切页要有冲劲，照参考视频）：盖在格子上的色片、鸽子的围巾、点一下的火花。
## 每一页有自己的进法，都不靠淡入淡出，都在 0.6 秒里停稳。
## 省的办法：只挪位置、改变换和颜色，不重画。色片是 ColorRect；围巾画好一次停在框外头，用的时候挪进来。故意不写 class_name。

const HK := preload("res://scripts/vivid/hud_pen.gd")

const WIPE := 0.32               # 围巾扫过去要多久
const AWAY := -4000.0            # 不用的时候停在哪儿：藏起来再露会整条重画
const LEAN := 0.24               # 每高一像素往前探多少
const BODY := 300.0              # 色带实心那段多宽，要比整屏的斜度宽，才盖得住底下直的裁切边
const PITCH := 26.0              # 后沿的网点有多密
const TAIL := 6                  # 网点几排


## 所有的动作都从这里开，由页面每帧推着走（step）。一帧最多算 40 毫秒：
## 手机上读图卡了一下，动作接着走，不会一下跳到底
static var _live: Array[Tween] = []
static var _frame := -1


static func tw(n: Node) -> Tween:
	var t := n.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t.pause()
	_live.append(t)
	return t


## 页面和盖在上面的弹窗都可以叫，一帧只走一次
static func step(dt: float) -> void:
	var f := Engine.get_process_frames()
	if f == _frame:
		return
	_frame = f
	var now := _live
	_live = []
	for t in now:
		if t.is_valid() and t.custom_step(minf(dt, 0.04)):
			_live.append(t)


## 过一会儿做一件事，跟着 n 走
static func after(n: Node, secs: float, f: Callable) -> Tween:
	var t := tw(n)
	t.tween_callback(f).set_delay(maxf(secs, 0.0))
	return t


static func oc(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


## 冲过头一点再回来
static func ob(x: float, k := 1.7) -> float:
	x = clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + (k + 1.0) * x * x * x + k * x * x


## 盖在一块上面的色片
static func veil(on: Control, r: Rect2, col: Color) -> ColorRect:
	var v := ColorRect.new()
	v.color = Color.WHITE        # 颜色放在 modulate 里，中途换色也不用重画
	v.modulate = col
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.position = r.position
	v.size = r.size
	on.add_child(v)
	return v


## 色片亮一下就没：格子刚变样子时用。圆角的东西给 rad，色片跟着圆
static func flash(on: Control, r: Rect2, col: Color, secs := 0.32, wait := 0.0, rad := 0.0) -> Control:
	var v: Control
	if rad > 0.0:
		var box := StyleBoxFlat.new()
		box.bg_color = col
		box.set_corner_radius_all(roundi(rad))
		v = Panel.new()
		v.add_theme_stylebox_override("panel", box)
		v.position = r.position
		v.size = r.size
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		on.add_child(v)
	else:
		v = veil(on, r, col)
	var t := tw(v)
	t.tween_property(v, "modulate:a", 0.0, secs).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(v.queue_free)
	return v


## 从一边滑到原位。c.position 是终点；格子（K.Cell）只挪画面，位置不变
static func from(c: Control, off: Vector2, secs: float, wait := 0.0, back := false) -> Tween:
	var cell := c.has_method("pose")
	var to := Vector2.ZERO if cell else c.position
	c.set("slip" if cell else "position", to + off)
	var t := tw(c)
	t.tween_property(c, "slip" if cell else "position", to, secs).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK if back else Tween.TRANS_QUINT)
	return t


## 从 k 倍大小弹到原样，绕 pivot_offset。只给格子用
static func pop(c: Control, k: Vector2, secs: float, wait := 0.0, back := true) -> Tween:
	c.set("zoom", k)
	var t := tw(c)
	t.tween_property(c, "zoom", Vector2.ONE, secs).set_delay(wait).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK if back else Tween.TRANS_QUART)
	return t


## 慢慢显出来
static func show(c: Control, secs: float, wait := 0.0) -> Tween:
	c.modulate.a = 0.0
	var t := tw(c)
	t.tween_property(c, "modulate:a", 1.0, secs).set_delay(wait)
	return t


## 按下去缩一点，松开弹回来
static func press(c: Control, down: bool) -> void:
	c.pivot_offset = c.size * 0.5
	var t := tw(c)
	if down:
		t.tween_property(c, "zoom", Vector2(0.94, 0.94), 0.06)
	else:
		t.tween_property(c, "zoom", Vector2.ONE, 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


## 围巾：一条斜的色带，前头两道细边，后沿碎成网点。画的是往右扫的样子，往左扫就镜像
class Ribbon:
	extends Control
	var _body := Control.new()
	var _edge := Control.new()
	var _h := 900.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		position.x = AWAY
		for c: Control in [_body, _edge]:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(c)
		_body.draw.connect(_draw_body)
		_edge.draw.connect(_draw_edge)

	## 改了高度才重画
	func fit(h: float) -> void:
		if h != _h:
			_h = h
			_body.queue_redraw()
			_edge.queue_redraw()

	func tint(main: Color, edge: Color) -> void:
		_body.self_modulate = main
		_edge.self_modulate = edge

	## 实心那段的中线走到 x
	func at(x: float, right: bool) -> void:
		position.x = x
		scale.x = 1.0 if right else -1.0

	## 整条连斜度占多宽的一半，扫出去要多走这么多
	func reach() -> float:
		return BODY * 0.5 + PITCH * float(TAIL) + _h * LEAN * 0.5

	func _bar(ci: Control, x0: float, x1: float, a := 1.0) -> void:
		var s := _h * LEAN * 0.5
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x0 + s, 0.0), Vector2(x1 + s, 0.0), Vector2(x1 - s, _h), Vector2(x0 - s, _h)]), Color(1, 1, 1, a))

	func _draw_body() -> void:
		_bar(_body, -BODY * 0.5, BODY * 0.5)
		var pts := PackedVector2Array()
		var ring: Array[Vector2] = []
		for i in 10:
			ring.append(Vector2.from_angle(TAU * float(i) / 10.0))
		for j in TAIL:
			var r := lerpf(PITCH * 0.66, 2.0, float(j) / float(TAIL - 1))
			for i in ceili(_h / PITCH) + 1:
				var y := PITCH * (float(i) + (0.5 if j % 2 == 1 else 0.0))
				var c := Vector2(-BODY * 0.5 - PITCH * (float(j) + 0.25) + (_h * 0.5 - y) * LEAN, y)
				for n in 8:
					pts.append(c + ring[0] * r)
					pts.append(c + ring[n + 1] * r)
					pts.append(c + ring[(n + 2) % 10] * r)
		var cols := PackedColorArray()
		cols.resize(pts.size())
		cols.fill(Color.WHITE)
		var idx := PackedInt32Array(range(pts.size()))
		RenderingServer.canvas_item_add_triangle_array(_body.get_canvas_item(), idx, pts, cols)

	func _draw_edge() -> void:
		_bar(_edge, BODY * 0.5 + 18.0, BODY * 0.5 + 62.0)
		_bar(_edge, BODY * 0.5 + 84.0, BODY * 0.5 + 96.0)


## 点到的地方溅开一圈小斜杠；领到时换成一圈越飞越小的网点。a = 已经过了几秒，返回还要不要接着画
static func spark(pen: HK.Pen, c: Vector2, a: float, big: bool, cols: Array) -> bool:
	var life := 0.46 if big else 0.26
	if a >= life:
		return false
	if a < 0.0:
		return true
	var k := a / life
	var go := oc(k)
	if not big:
		for i in 6:
			var d := Vector2.from_angle(TAU * (float(i) + 0.35) / 6.0)
			pen.draw_line(c + d * lerpf(20.0, 44.0, go), c + d * lerpf(30.0, 46.0, go), Color(cols[i % cols.size()], 1.0 - k * k), 5.0 * (1.0 - k))
		return true
	for ring in 3:
		var n := 12
		for i in n:
			var d := Vector2.from_angle(TAU * (float(i) + 0.5 * float(ring % 2)) / float(n))
			var r := lerpf(9.0 - 2.0 * float(ring), 0.8, k)
			pen.circle(c + d * (34.0 + (52.0 + 34.0 * float(ring)) * go), r, cols[(i + ring) % cols.size()])
	return true
