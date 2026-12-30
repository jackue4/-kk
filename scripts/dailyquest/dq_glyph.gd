extends RefCounted
## QUEST-01 任务图标：圆头粗线的白色剪影，和大厅入口那排同一个路子（docs/10）。程序画，画进 hud_pen 的 Pen。
## 坐标：中心为原点、半径 1 = 边长的一半、y 朝下。cut = 底色，用来挖缝，所以两个颜色都要不透明。
## 没有的名字退回 vk_icons。故意不写 class_name。

const HK := preload("res://scripts/vivid/hud_pen.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")


static func paint(pen: HK.Pen, nm: String, c: Vector2, s: float, col: Color, cut: Color) -> void:
	var u := s * 0.5
	match nm:
		"search":
			pen.band(c + Vector2(-0.16, -0.16) * u, 0.4 * u, 0.64 * u, 0.0, TAU, col)
			_line(pen, c, u, [0.36, 0.36, 0.76, 0.76], 0.28, col)
		"skull":
			pen.circle(c + Vector2(0.0, -0.18) * u, 0.7 * u, col)
			_box(pen, c, u, -0.38, 0.2, 0.76, 0.62, 0.18, col)
			for x: float in [-0.28, 0.28]:
				pen.circle(c + Vector2(x, -0.12) * u, 0.2 * u, cut)
			pen.circle(c + Vector2(0.0, 0.18) * u, 0.08 * u, cut)
			for x: float in [-0.13, 0.13]:
				_line(pen, c, u, [x, 0.56, x, 0.8], 0.08, cut)
		"flame":
			_drop(pen, c + Vector2(0.0, 0.02) * u, 0.92 * u, 0.86 * u, col)
			_drop(pen, c + Vector2(0.0, 0.42) * u, 0.38 * u, 0.4 * u, cut)
		"bolt":
			_blob(pen, c, u, [0.14, -0.86, -0.46, 0.1, -0.04, 0.1, -0.16, 0.86, 0.46, -0.14, 0.04, -0.14], 0.1, col)
		"star":
			var p: Array = []
			for i in 10:
				var v := Vector2.from_angle(-PI * 0.5 + PI * float(i) / 5.0) * (0.76 if i % 2 == 0 else 0.38)
				p.append_array([v.x, v.y + 0.06])
			_blob(pen, c, u, p, 0.1, col)
		"up":
			_line(pen, c, u, [-0.58, 0.02, 0.0, -0.56, 0.58, 0.02], 0.27, col)
			_line(pen, c, u, [-0.58, 0.6, 0.0, 0.02, 0.58, 0.6], 0.27, col)
		"fist":
			_box(pen, c, u, -0.72, -0.2, 1.44, 0.96, 0.3, col)
			for i in 4:
				_line(pen, c, u, [-0.54 + 0.36 * float(i), -0.4, -0.54 + 0.36 * float(i), 0.0], 0.33, col)
			for i in 3:
				_line(pen, c, u, [-0.36 + 0.36 * float(i), -0.42, -0.36 + 0.36 * float(i), 0.02], 0.07, cut)
			_line(pen, c, u, [-0.72, 0.22, 0.18, 0.22], 0.08, cut)
		"chest":
			pen.poly(VK.rr4(_r(c, u, -0.84, -0.66, 1.68, 0.56), 0.4 * u, 0.4 * u, 0.06 * u, 0.06 * u), col)
			pen.poly(VK.rr4(_r(c, u, -0.84, 0.0, 1.68, 0.72), 0.06 * u, 0.06 * u, 0.24 * u, 0.24 * u), col)
			pen.circle(c + Vector2(0.0, -0.02) * u, 0.3 * u, cut)
			pen.circle(c + Vector2(0.0, -0.02) * u, 0.19 * u, col)
		"sword":
			_line(pen, c, u, [-0.2, 0.2, 0.74, -0.74], 0.27, col)
			_line(pen, c, u, [-0.08, 0.08, 0.6, -0.6], 0.06, cut)
			_line(pen, c, u, [-0.62, -0.06, 0.06, 0.62], 0.2, col)
			_line(pen, c, u, [-0.34, 0.34, -0.74, 0.74], 0.22, col)
		"trophy":
			for x: float in [-0.52, 0.52]:
				pen.band(c + Vector2(x, -0.4) * u, 0.18 * u, 0.33 * u, 0.0, TAU, col)
			pen.poly(VK.rr4(_r(c, u, -0.52, -0.82, 1.04, 0.98), 0.12 * u, 0.12 * u, 0.5 * u, 0.5 * u), col)
			_line(pen, c, u, [0.0, 0.1, 0.0, 0.6], 0.2, col)
			_line(pen, c, u, [-0.36, 0.72, 0.36, 0.72], 0.22, col)
		"crown":
			_blob(pen, c, u, [-0.74, -0.34, -0.36, 0.02, 0.0, -0.56, 0.36, 0.02, 0.74, -0.34, 0.58, 0.36, -0.58, 0.36], 0.1, col)
			for q: Vector2 in [Vector2(-0.76, -0.42), Vector2(0.0, -0.68), Vector2(0.76, -0.42)]:
				pen.circle(c + q * u, 0.15 * u, col)
			_line(pen, c, u, [-0.54, 0.7, 0.54, 0.7], 0.2, col)
		"exit":
			_line(pen, c, u, [0.08, -0.74, -0.52, -0.74, -0.7, -0.56, -0.7, 0.56, -0.52, 0.74, 0.08, 0.74], 0.21, col)
			_line(pen, c, u, [-0.2, 0.0, 0.7, 0.0], 0.21, col)
			_line(pen, c, u, [0.4, -0.36, 0.76, 0.0, 0.4, 0.36], 0.21, col)
		"bag":
			pen.band(c + Vector2(0.0, -0.3) * u, 0.24 * u, 0.42 * u, PI, TAU, col)
			_box(pen, c, u, -0.74, -0.34, 1.48, 1.14, 0.32, col)
			_line(pen, c, u, [-0.74, 0.16, 0.74, 0.16], 0.08, cut)
			pen.circle(c + Vector2(0.0, 0.16) * u, 0.22 * u, cut)
			pen.circle(c + Vector2(0.0, 0.16) * u, 0.12 * u, col)
		"pin":
			pen.circle(c + Vector2(0.0, -0.24) * u, 0.6 * u, col)
			_blob(pen, c, u, [-0.44, 0.08, 0.44, 0.08, 0.0, 0.8], 0.08, col)
			pen.circle(c + Vector2(0.0, -0.24) * u, 0.24 * u, cut)
		"clock":
			pen.circle(c, 0.82 * u, col)
			_line(pen, c, u, [0.0, -0.44, 0.0, 0.04, 0.32, 0.24], 0.15, cut)
		"route":
			_line(pen, c, u, [-0.56, 0.52, 0.2, 0.52, 0.38, 0.4, 0.38, 0.14, 0.2, 0.0, -0.2, 0.0, -0.38, -0.14, -0.38, -0.4, -0.2, -0.52, 0.5, -0.52], 0.15, col)
			pen.circle(c + Vector2(-0.58, 0.52) * u, 0.26 * u, col)
			pen.circle(c + Vector2(0.58, -0.52) * u, 0.26 * u, col)
			pen.circle(c + Vector2(0.58, -0.52) * u, 0.11 * u, cut)
		"list":
			_box(pen, c, u, -0.62, -0.62, 1.24, 1.44, 0.24, col)
			_box(pen, c, u, -0.34, -0.88, 0.68, 0.44, 0.2, cut)
			_box(pen, c, u, -0.26, -0.84, 0.52, 0.32, 0.15, col)
			for y: float in [-0.08, 0.38]:
				_line(pen, c, u, [-0.4, y, -0.27, y + 0.12, -0.08, y - 0.12], 0.11, cut)
				_line(pen, c, u, [0.12, y, 0.4, y], 0.11, cut)
		"coin":
			pen.band(c, 0.6 * u, 0.84 * u, 0.0, TAU, col)
			_blob(pen, c, u, [0.0, -0.3, 0.3, 0.0, 0.0, 0.3, -0.3, 0.0], 0.07, col)
		"hammer":
			_line(pen, c, u, [-0.6, 0.7, 0.1, -0.06], 0.24, col)
			_blob(pen, c, u, [-0.26, -0.5, 0.02, -0.78, 0.76, -0.04, 0.48, 0.24], 0.1, col)
			_line(pen, c, u, [0.02, -0.12, 0.16, 0.02], 0.08, cut)
		"cart":
			_line(pen, c, u, [-0.84, -0.6, -0.58, -0.6, -0.4, 0.26, 0.52, 0.26], 0.18, col)
			_blob(pen, c, u, [-0.44, -0.36, 0.72, -0.36, 0.54, 0.06, -0.36, 0.06], 0.08, col)
			for x: float in [-0.26, 0.42]:
				pen.circle(c + Vector2(x, 0.62) * u, 0.17 * u, col)
		_:
			VKIcons.draw(pen, nm, Rect2(c - Vector2(u, u), Vector2(s, s)), col, cut)


static func _r(c: Vector2, u: float, x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(c + Vector2(x, y) * u, Vector2(w, h) * u)


static func _box(pen: HK.Pen, c: Vector2, u: float, x: float, y: float, w: float, h: float, rad: float, col: Color) -> void:
	pen.poly(VK.rr(_r(c, u, x, y, w, h), rad * u), col)


## 圆头圆角粗线，w = 线宽
static func _line(pen: HK.Pen, c: Vector2, u: float, p: Array, w: float, col: Color) -> void:
	var a := c + Vector2(float(p[0]), float(p[1])) * u
	pen.circle(a, w * 0.5 * u, col)
	for i in range(2, p.size(), 2):
		var b := c + Vector2(float(p[i]), float(p[i + 1])) * u
		pen.draw_line(a, b, col, w * u)
		pen.circle(b, w * 0.5 * u, col)
		a = b


## 圆角多边形：面 + 一圈圆头粗边
static func _blob(pen: HK.Pen, c: Vector2, u: float, p: Array, rad: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(0, p.size(), 2):
		pts.append(c + Vector2(float(p[i]), float(p[i + 1])) * u)
	pen.poly(pts, col)
	_line(pen, c, u, p + [p[0], p[1]], rad * 2.0, col)


## 水滴：尖朝上
static func _drop(pen: HK.Pen, c: Vector2, w: float, h: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 32:
		var t := TAU * (float(i) + 0.5) / 32.0
		pts.append(c + Vector2(w * 0.78 * sin(t) * pow(sin(t * 0.5), 1.5), -h * cos(t)))
	pen.poly(pts, col)
