extends RefCounted
## 「晴空漫画」的程序化图标：扁平双色（主色 a + 点色 b），全是多边形 / 圆 / 线现画，任意大小都清楚，不占贴图。
## 用法：VKIcons.draw(ci, "bag", Rect2(...), VK.BLUE, VK.PINK)。名字见 draw() 里的 match；不认识的画一颗菱形。
## 故意不写 class_name。

const TAU_ := TAU


static func _p(r: Rect2, x: float, y: float) -> Vector2:
	return r.position + Vector2(x, y) * r.size


static func _pts(r: Rect2, arr: Array) -> PackedVector2Array:
	var o := PackedVector2Array()
	var i := 0
	while i + 1 < arr.size():
		o.append(_p(r, float(arr[i]), float(arr[i + 1])))
		i += 2
	return o


static func _poly(ci: CanvasItem, r: Rect2, arr: Array, col: Color) -> void:
	var pts := _pts(r, arr)
	ci.draw_colored_polygon(pts, col)
	var lp := pts.duplicate()
	lp.append(pts[0])
	ci.draw_polyline(lp, col, 1.0, true)


static func _circ(ci: CanvasItem, r: Rect2, x: float, y: float, rad: float, col: Color) -> void:
	ci.draw_circle(_p(r, x, y), rad * r.size.x, col, true, -1.0, true)


static func _ring(ci: CanvasItem, r: Rect2, x: float, y: float, rad: float, w: float, col: Color, a0 := 0.0, a1 := TAU) -> void:
	ci.draw_arc(_p(r, x, y), rad * r.size.x, a0, a1, 40, col, w * r.size.x, true)


static func _line(ci: CanvasItem, r: Rect2, x0: float, y0: float, x1: float, y1: float, w: float, col: Color) -> void:
	ci.draw_line(_p(r, x0, y0), _p(r, x1, y1), col, w * r.size.x, true)


static func _star(ci: CanvasItem, r: Rect2, cx: float, cy: float, ro: float, ri: float, n: int, col: Color, rot := -PI * 0.5) -> void:
	var pts := PackedVector2Array()
	for i in n * 2:
		var rad := ro if i % 2 == 0 else ri
		pts.append(_p(r, cx, cy) + Vector2.from_angle(rot + PI * float(i) / float(n)) * rad * r.size.x)
	ci.draw_colored_polygon(pts, col)
	var lp := pts.duplicate()
	lp.append(pts[0])
	ci.draw_polyline(lp, col, 1.0, true)


## 在 r（正方形最好）里画一个图标
## 2026-12-09 美术交的彩色图标：名字 → [图, 没图时退回哪个程序画的图标]。有图就画图（不染色），没图照旧程序画
const ART := {
	"lingshi": ["res://assets/ui/currency/lingshi.png", ""],
	"power": ["res://assets/ui/currency/power.png", ""],
	"cat_tool": ["res://assets/ui/shop/tool.png", "fajue"],
	"cat_gear": ["res://assets/ui/shop/gear.png", "sword"],
	"cat_key": ["res://assets/ui/shop/key.png", "pill"],
	"cat_alchemy": ["res://assets/ui/shop/alchemy.png", "flame"],
	"cat_ring": ["res://assets/ui/shop/ring.png", "wave"],
	"cat_sell": ["res://assets/ui/shop/sell.png", "lingshi"],
}
static var _art := {}


## 这个名字的美术图（没有 = null）
static func art(name: String) -> Texture2D:
	if not ART.has(name):
		return null
	if not _art.has(name):
		var path := str((ART[name] as Array)[0])
		_art[name] = load(path) if ResourceLoader.exists(path) else null
	return _art[name]


static func draw(ci: CanvasItem, name: String, r: Rect2, a: Color, b: Color) -> void:
	if ART.has(name):
		var t := art(name)
		if t != null:
			var s := minf(r.size.x, r.size.y) * 1.12      # 图里主体约占 85%：放大一点和程序画的一样满
			ci.draw_texture_rect(t, Rect2(r.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), false)
			return
		var fb := str((ART[name] as Array)[1])
		if fb != "":
			name = fb
	match name:
		"bag", "prep":
			_poly(ci, r, [0.2, 0.36, 0.8, 0.36, 0.86, 0.88, 0.14, 0.88], a)
			_ring(ci, r, 0.5, 0.36, 0.16, 0.07, a, PI, TAU)
			_poly(ci, r, [0.14, 0.52, 0.86, 0.52, 0.865, 0.6, 0.135, 0.6], b)
			_poly(ci, r, [0.42, 0.48, 0.58, 0.48, 0.58, 0.66, 0.42, 0.66], b)
		"shop":
			_poly(ci, r, [0.12, 0.3, 0.88, 0.3, 0.94, 0.48, 0.06, 0.48], a)
			for i in 4:
				var x0 := 0.06 + 0.22 * float(i)
				if i % 2 == 0:
					_poly(ci, r, [x0 + 0.06, 0.3, x0 + 0.22, 0.3, x0 + 0.22, 0.48, x0, 0.48], b)
			_poly(ci, r, [0.14, 0.52, 0.86, 0.52, 0.86, 0.88, 0.14, 0.88], a)
			_poly(ci, r, [0.4, 0.62, 0.6, 0.62, 0.6, 0.88, 0.4, 0.88], b)
			_poly(ci, r, [0.08, 0.14, 0.92, 0.14, 0.88, 0.26, 0.12, 0.26], a)
		"realm", "rank":
			_circ(ci, r, 0.66, 0.3, 0.13, b)
			_poly(ci, r, [0.06, 0.88, 0.38, 0.32, 0.56, 0.62, 0.66, 0.48, 0.94, 0.88], a)
			_poly(ci, r, [0.3, 0.46, 0.38, 0.32, 0.46, 0.46, 0.38, 0.42], Color(1, 1, 1, 0.9))
		"inherit":
			_poly(ci, r, [0.5, 0.06, 0.74, 0.42, 0.78, 0.62, 0.68, 0.82, 0.5, 0.92, 0.32, 0.82, 0.22, 0.62, 0.26, 0.42], a)
			_poly(ci, r, [0.5, 0.4, 0.62, 0.6, 0.58, 0.76, 0.5, 0.82, 0.42, 0.76, 0.38, 0.6], b)
		"draw", "spark":
			_star(ci, r, 0.44, 0.52, 0.4, 0.1, 4, a)
			_star(ci, r, 0.78, 0.22, 0.17, 0.05, 4, b)
		"codex", "book":
			_poly(ci, r, [0.08, 0.2, 0.47, 0.26, 0.47, 0.88, 0.08, 0.8], a)
			_poly(ci, r, [0.53, 0.26, 0.92, 0.2, 0.92, 0.8, 0.53, 0.88], a)
			_poly(ci, r, [0.16, 0.36, 0.4, 0.4, 0.4, 0.46, 0.16, 0.42], b)
			_poly(ci, r, [0.6, 0.4, 0.84, 0.36, 0.84, 0.42, 0.6, 0.46], b)
		"fajue", "magic":
			_ring(ci, r, 0.5, 0.5, 0.38, 0.08, a)
			_poly(ci, r, [0.5, 0.2, 0.76, 0.66, 0.24, 0.66], b)
			_poly(ci, r, [0.5, 0.8, 0.24, 0.34, 0.76, 0.34], Color(b, 0.55))
		"back":
			_poly(ci, r, [0.62, 0.12, 0.74, 0.24, 0.46, 0.5, 0.74, 0.76, 0.62, 0.88, 0.24, 0.5], a)
		"arrow":
			_poly(ci, r, [0.1, 0.42, 0.56, 0.42, 0.56, 0.22, 0.92, 0.5, 0.56, 0.78, 0.56, 0.58, 0.1, 0.58], a)
		"close":
			_line(ci, r, 0.22, 0.22, 0.78, 0.78, 0.13, a)
			_line(ci, r, 0.78, 0.22, 0.22, 0.78, 0.13, a)
		"plus":
			_poly(ci, r, [0.42, 0.14, 0.58, 0.14, 0.58, 0.42, 0.86, 0.42, 0.86, 0.58, 0.58, 0.58, 0.58, 0.86, 0.42, 0.86, 0.42, 0.58, 0.14, 0.58, 0.14, 0.42, 0.42, 0.42], a)
		"check":
			_poly(ci, r, [0.1, 0.52, 0.24, 0.38, 0.42, 0.56, 0.78, 0.18, 0.92, 0.32, 0.42, 0.84], a)
		"settings", "gear":
			for i in 8:
				var ang := TAU * float(i) / 8.0
				var c := _p(r, 0.5, 0.5)
				var d := Vector2.from_angle(ang)
				var s := Vector2.from_angle(ang + PI * 0.5)
				var w := 0.09 * r.size.x
				var pts := PackedVector2Array([c + d * 0.28 * r.size.x - s * w, c + d * 0.44 * r.size.x - s * w * 0.8, c + d * 0.44 * r.size.x + s * w * 0.8, c + d * 0.28 * r.size.x + s * w])
				ci.draw_colored_polygon(pts, a)
			_circ(ci, r, 0.5, 0.5, 0.32, a)
			_circ(ci, r, 0.5, 0.5, 0.13, b)
		"mail":
			_poly(ci, r, [0.1, 0.24, 0.9, 0.24, 0.9, 0.78, 0.1, 0.78], a)
			_poly(ci, r, [0.1, 0.24, 0.9, 0.24, 0.5, 0.56], b)
		"lingshi", "gem":
			_poly(ci, r, [0.5, 0.06, 0.84, 0.3, 0.84, 0.7, 0.5, 0.94, 0.16, 0.7, 0.16, 0.3], a)
			_poly(ci, r, [0.5, 0.06, 0.84, 0.3, 0.5, 0.42, 0.16, 0.3], Color(1, 1, 1, 0.55))
			_poly(ci, r, [0.5, 0.42, 0.84, 0.3, 0.84, 0.7, 0.5, 0.94], Color(b, 0.55))
		"power", "bolt":
			_poly(ci, r, [0.58, 0.04, 0.22, 0.56, 0.46, 0.56, 0.38, 0.96, 0.8, 0.4, 0.54, 0.4, 0.66, 0.04], a)
		"heart", "hp":
			_circ(ci, r, 0.33, 0.38, 0.2, a)
			_circ(ci, r, 0.67, 0.38, 0.2, a)
			_poly(ci, r, [0.14, 0.46, 0.86, 0.46, 0.5, 0.9], a)
			_circ(ci, r, 0.3, 0.33, 0.06, Color(1, 1, 1, 0.6))
		"drop", "mp":
			_poly(ci, r, [0.5, 0.06, 0.74, 0.46, 0.26, 0.46], a)
			_circ(ci, r, 0.5, 0.6, 0.27, a)
			_circ(ci, r, 0.4, 0.58, 0.07, Color(1, 1, 1, 0.6))
		"sword":
			_poly(ci, r, [0.84, 0.08, 0.92, 0.16, 0.42, 0.66, 0.34, 0.58], a)
			_poly(ci, r, [0.2, 0.52, 0.28, 0.44, 0.56, 0.72, 0.48, 0.8], b)
			_line(ci, r, 0.38, 0.62, 0.14, 0.86, 0.08, b)
		"shield", "guard":
			_poly(ci, r, [0.5, 0.06, 0.86, 0.2, 0.82, 0.56, 0.5, 0.94, 0.18, 0.56, 0.14, 0.2], a)
			_poly(ci, r, [0.5, 0.06, 0.86, 0.2, 0.82, 0.56, 0.5, 0.94], Color(b, 0.6))
		"lock":
			_ring(ci, r, 0.5, 0.42, 0.2, 0.09, a, PI, TAU)
			_line(ci, r, 0.3, 0.42, 0.3, 0.5, 0.09, a)
			_line(ci, r, 0.7, 0.42, 0.7, 0.5, 0.09, a)
			_poly(ci, r, [0.18, 0.48, 0.82, 0.48, 0.82, 0.9, 0.18, 0.9], a)
			_circ(ci, r, 0.5, 0.66, 0.07, b)
		"star":
			_star(ci, r, 0.5, 0.54, 0.46, 0.2, 5, a)
		"map":
			_poly(ci, r, [0.08, 0.2, 0.36, 0.12, 0.36, 0.8, 0.08, 0.88], a)
			_poly(ci, r, [0.36, 0.12, 0.64, 0.2, 0.64, 0.88, 0.36, 0.8], Color(a, 0.7))
			_poly(ci, r, [0.64, 0.2, 0.92, 0.12, 0.92, 0.8, 0.64, 0.88], a)
			_circ(ci, r, 0.5, 0.46, 0.08, b)
		"exit", "door":
			_poly(ci, r, [0.1, 0.1, 0.56, 0.1, 0.56, 0.9, 0.1, 0.9], a)
			_circ(ci, r, 0.46, 0.52, 0.04, b)
			_poly(ci, r, [0.5, 0.42, 0.72, 0.42, 0.72, 0.28, 0.94, 0.5, 0.72, 0.72, 0.72, 0.58, 0.5, 0.58], b)
		"skull", "kill":
			_circ(ci, r, 0.5, 0.44, 0.34, a)
			_poly(ci, r, [0.3, 0.6, 0.7, 0.6, 0.66, 0.9, 0.34, 0.9], a)
			_circ(ci, r, 0.36, 0.46, 0.1, b)
			_circ(ci, r, 0.64, 0.46, 0.1, b)
			_poly(ci, r, [0.5, 0.58, 0.55, 0.68, 0.45, 0.68], b)
		"clock", "time":
			_circ(ci, r, 0.5, 0.5, 0.42, a)
			_line(ci, r, 0.5, 0.5, 0.5, 0.24, 0.08, b)
			_line(ci, r, 0.5, 0.5, 0.7, 0.6, 0.08, b)
		"chest":
			_poly(ci, r, [0.08, 0.42, 0.92, 0.42, 0.92, 0.88, 0.08, 0.88], a)
			_poly(ci, r, [0.08, 0.42, 0.14, 0.2, 0.86, 0.2, 0.92, 0.42], Color(a.lightened(0.2), a.a))
			_poly(ci, r, [0.08, 0.42, 0.92, 0.42, 0.92, 0.5, 0.08, 0.5], b)
			_poly(ci, r, [0.42, 0.4, 0.58, 0.4, 0.58, 0.62, 0.42, 0.62], b)
		"user", "hero":
			_circ(ci, r, 0.5, 0.32, 0.2, a)
			_poly(ci, r, [0.12, 0.92, 0.2, 0.62, 0.36, 0.54, 0.64, 0.54, 0.8, 0.62, 0.88, 0.92], a)
			_poly(ci, r, [0.42, 0.54, 0.58, 0.54, 0.5, 0.7], b)
		"flag":
			_line(ci, r, 0.2, 0.08, 0.2, 0.94, 0.08, a)
			_poly(ci, r, [0.22, 0.1, 0.86, 0.2, 0.7, 0.36, 0.86, 0.52, 0.22, 0.52], b)
		"eye":
			_poly(ci, r, [0.04, 0.5, 0.28, 0.26, 0.72, 0.26, 0.96, 0.5, 0.72, 0.74, 0.28, 0.74], a)
			_circ(ci, r, 0.5, 0.5, 0.19, Color(1, 1, 1, 0.95))
			_circ(ci, r, 0.5, 0.5, 0.11, b)
		"trophy":
			_poly(ci, r, [0.22, 0.1, 0.78, 0.1, 0.72, 0.5, 0.5, 0.62, 0.28, 0.5], a)
			_ring(ci, r, 0.2, 0.28, 0.1, 0.06, a, PI * 0.5, PI * 1.5)
			_ring(ci, r, 0.8, 0.28, 0.1, 0.06, a, -PI * 0.5, PI * 0.5)
			_poly(ci, r, [0.44, 0.6, 0.56, 0.6, 0.6, 0.78, 0.4, 0.78], a)
			_poly(ci, r, [0.26, 0.8, 0.74, 0.8, 0.74, 0.92, 0.26, 0.92], b)
		"gift":
			_poly(ci, r, [0.1, 0.36, 0.9, 0.36, 0.9, 0.52, 0.1, 0.52], a)
			_poly(ci, r, [0.16, 0.52, 0.84, 0.52, 0.84, 0.92, 0.16, 0.92], a)
			_poly(ci, r, [0.43, 0.36, 0.57, 0.36, 0.57, 0.92, 0.43, 0.92], b)
			_ring(ci, r, 0.38, 0.28, 0.1, 0.06, b)
			_ring(ci, r, 0.62, 0.28, 0.1, 0.06, b)
		"fist", "punch":
			_poly(ci, r, [0.18, 0.3, 0.78, 0.3, 0.86, 0.42, 0.86, 0.74, 0.7, 0.9, 0.3, 0.9, 0.18, 0.74], a)
			for i in 3:
				_line(ci, r, 0.36 + 0.16 * float(i), 0.32, 0.36 + 0.16 * float(i), 0.52, 0.035, b)
			_poly(ci, r, [0.18, 0.52, 0.5, 0.56, 0.5, 0.64, 0.18, 0.62], b)
		"flame", "fire":
			_poly(ci, r, [0.5, 0.04, 0.72, 0.36, 0.82, 0.62, 0.72, 0.86, 0.5, 0.94, 0.28, 0.86, 0.18, 0.62, 0.32, 0.42, 0.4, 0.5], a)
			_poly(ci, r, [0.5, 0.46, 0.64, 0.68, 0.58, 0.86, 0.5, 0.9, 0.42, 0.86, 0.36, 0.68], b)
		"wave", "space":
			_ring(ci, r, 0.5, 0.5, 0.4, 0.07, a)
			_ring(ci, r, 0.5, 0.5, 0.24, 0.07, b)
			_circ(ci, r, 0.5, 0.5, 0.08, a)
		"list", "menu":
			for i in 3:
				_poly(ci, r, [0.12, 0.2 + 0.25 * float(i), 0.88, 0.2 + 0.25 * float(i), 0.88, 0.32 + 0.25 * float(i), 0.12, 0.32 + 0.25 * float(i)], a if i != 1 else b)
		"up":
			_poly(ci, r, [0.5, 0.08, 0.9, 0.52, 0.64, 0.52, 0.64, 0.92, 0.36, 0.92, 0.36, 0.52, 0.1, 0.52], a)
		"pill", "dan":
			_circ(ci, r, 0.5, 0.5, 0.36, a)
			_circ(ci, r, 0.38, 0.38, 0.1, Color(1, 1, 1, 0.65))
			_ring(ci, r, 0.5, 0.5, 0.36, 0.05, b, -0.4, 1.4)
		"seed":
			_poly(ci, r, [0.5, 0.1, 0.78, 0.5, 0.5, 0.9, 0.22, 0.5], a)
			_poly(ci, r, [0.5, 0.1, 0.6, 0.5, 0.5, 0.9], b)
		_:
			_poly(ci, r, [0.5, 0.1, 0.9, 0.5, 0.5, 0.9, 0.1, 0.5], a)
			_circ(ci, r, 0.5, 0.5, 0.12, b)
