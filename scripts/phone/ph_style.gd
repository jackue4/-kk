extends RefCounted
## PH-01 手机系统 · 共用的颜色 / 画法 / 图标（负责人 2026-12-17 给的参考图：深色半透明手机 + 黄绿等级条；车库是深色片 + 粉色页签 + 白色胶囊钮）。
## 这一套是照参考图还原的「深色手机」风，局内压在 3D 上，所以走暗底（vivid-ui 第 2 节：局内 = 暗）。图标全部程序画，不用图片。
## 故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")

const LIME := Color("d4ec34")            # 等级条（参考图那条荧光黄绿）
const LIME_D := Color("b9d21f")
const PINK := Color("2f6bff")            # 车库：选中描边、页签竖条
const BADGE := Color("e3263f")           # 红点
const INK := Color("101216")
const BODY := Color("17191d")            # 手机外壳
const SCREEN_T := Color(0.16, 0.17, 0.19, 0.90)
const SCREEN_B := Color(0.22, 0.205, 0.185, 0.88)
const ICON_T := Color("464a51")
const ICON_B := Color("2d3035")
const PANEL := Color(0.075, 0.08, 0.095, 0.84)   # 车库深色片
const ROW := Color(1, 1, 1, 0.055)
const TXT := Color(1, 1, 1, 0.94)
const TXT2 := Color(1, 1, 1, 0.58)


## 动画里会变形的多边形（擦出来的条、扫过的斜光）：压扁 / 自相交的那几帧直接不画（不然引擎报 triangulation failed）
static func poly(ci: Object, pts: PackedVector2Array, col: Color) -> void:
	if col.a <= 0.0 or Geometry2D.triangulate_polygon(pts).is_empty():
		return
	VK.fill(ci, pts, col)


## 圆角矩形（四角同半径）
static func rr(r: Rect2, rad: float) -> PackedVector2Array:
	# 半径比半高略小一点：正好等于时直边长度为 0、出重复点，有的尺寸引擎三角化失败（胶囊钮整块不见）
	return VKSoft.rr(r, maxf(minf(rad, minf(r.size.x, r.size.y) * 0.5 - 0.1), 0.0))


static func fill(ci: Object, r: Rect2, rad: float, top: Color, bot := Color(0, 0, 0, -1.0)) -> PackedVector2Array:
	if r.size.x < 1.0 or r.size.y < 1.0:
		return PackedVector2Array()
	var pts := rr(r, rad)
	if Geometry2D.triangulate_polygon(pts).is_empty():
		return PackedVector2Array()     # 压扁的圆角条（动画里某几帧）：不画，免得引擎报 triangulation failed
	if bot.a < 0.0:
		VK.fill(ci, pts, top)
	else:
		VKSoft.fill_v(ci, pts, top, bot)
	return pts


static func edge(ci: Object, r: Rect2, rad: float, col: Color, w := 1.5) -> void:
	VK.outline(ci, rr(r, rad), col, w)


## 圆（抗锯齿）
static func dot(ci: Object, c: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c, r, col, true, -1.0, true)


static func ring(ci: Object, c: Vector2, r: float, w: float, col: Color, a0 := 0.0, a1 := TAU) -> void:
	ci.draw_arc(c, r, a0, a1, maxi(int(r * (a1 - a0) / 6.0), 16), col, w, true)


## 红点（带白色感叹号）
static func badge(ci: Object, c: Vector2, r: float, a := 1.0) -> void:
	dot(ci, c, r + 1.5, Color(0.08, 0.08, 0.1, 0.6 * a))
	dot(ci, c, r, Color(BADGE, a))
	ci.draw_line(c + Vector2(0, -r * 0.5), c + Vector2(0, r * 0.12), Color(1, 1, 1, a), maxf(r * 0.28, 1.5), true)
	dot(ci, c + Vector2(0, r * 0.45), r * 0.15, Color(1, 1, 1, a))


## 程序画的白色线框 / 剪影图标：c = 中心，s = 图标边长
static func icon(ci: Object, nm: String, c: Vector2, s: float, col: Color) -> void:
	var u := s / 24.0      # 按 24×24 的格子画
	var o := c - Vector2(12.0, 12.0) * u
	var w := maxf(2.0 * u, 1.4)
	match nm:
		"car":
			# 侧面小跑车：车身一块 + 车顶一块 + 两个轮子（挖空）
			var body := PackedVector2Array([o + Vector2(2.0, 15.5) * u, o + Vector2(3.0, 11.5) * u, o + Vector2(7.0, 10.5) * u, o + Vector2(9.5, 6.5) * u,
				o + Vector2(16.0, 6.5) * u, o + Vector2(19.5, 10.5) * u, o + Vector2(22.0, 11.5) * u, o + Vector2(22.5, 15.5) * u])
			VK.fill(ci, body, col)
			VK.fill(ci, PackedVector2Array([o + Vector2(10.5, 8.0) * u, o + Vector2(15.4, 8.0) * u, o + Vector2(17.6, 10.6) * u, o + Vector2(9.0, 10.6) * u]), Color(ICON_B, col.a))
			for x: float in [7.0, 17.5]:
				dot(ci, o + Vector2(x, 16.0) * u, 3.4 * u, Color(ICON_B, col.a))
				dot(ci, o + Vector2(x, 16.0) * u, 2.4 * u, col)
				dot(ci, o + Vector2(x, 16.0) * u, 0.9 * u, Color(ICON_B, col.a))
		"quality":
			# 显示器 + 角上一颗星（画质）
			var scr := Rect2(o + Vector2(2.5, 4.0) * u, Vector2(19.0, 12.5) * u)
			edge(ci, scr, 2.2 * u, col, w)
			VK.fill(ci, PackedVector2Array([o + Vector2(10.0, 16.5) * u, o + Vector2(14.0, 16.5) * u, o + Vector2(15.0, 20.0) * u, o + Vector2(9.0, 20.0) * u]), col)
			ci.draw_line(o + Vector2(7.0, 20.5) * u, o + Vector2(17.0, 20.5) * u, col, w, true)
			_star(ci, o + Vector2(12.0, 10.2) * u, 4.6 * u, 1.7 * u, col)
		"gear":
			var n := 8
			var pts := PackedVector2Array()
			for i in n * 4:
				var a := TAU * float(i) / float(n * 4)
				var k := i % 4
				var rad := 10.0 if k == 1 or k == 2 else 7.6
				pts.append(c + Vector2(cos(a), sin(a)) * rad * u)
			VK.fill(ci, pts, col)
			dot(ci, c, 4.2 * u, Color(ICON_B, col.a))
			dot(ci, c, 2.4 * u, col)
		"quest":
			# 任务单：圆角纸 + 夹子，两行打勾
			fill(ci, Rect2(o + Vector2(4.0, 3.5) * u, Vector2(16.0, 18.5) * u), 3.0 * u, col)
			fill(ci, Rect2(o + Vector2(8.2, 1.6) * u, Vector2(7.6, 4.6) * u), 1.8 * u, Color(ICON_B, col.a))
			fill(ci, Rect2(o + Vector2(9.2, 1.0) * u, Vector2(5.6, 4.0) * u), 1.5 * u, col)
			for i in 2:
				var qy := 11.0 + 5.4 * float(i)
				ci.draw_polyline(PackedVector2Array([o + Vector2(6.6, qy) * u, o + Vector2(8.2, qy + 1.6) * u, o + Vector2(10.8, qy - 1.6) * u]), Color(ICON_B, col.a), w * 0.75, true)
				ci.draw_line(o + Vector2(13.0, qy) * u, o + Vector2(17.4, qy) * u, Color(ICON_B, col.a), w * 0.75, true)
		"season":
			# 都市计划：三栋高低楼，镂几道窗，脚下一道街面，右上一颗星
			for e: Array in [[2.6, 11.0, 4.6, 8.6], [8.6, 3.0, 6.2, 16.6], [16.6, 12.6, 4.8, 7.0]]:
				fill(ci, Rect2(o + Vector2(e[0], e[1]) * u, Vector2(e[2], e[3]) * u), 1.4 * u, col)
			for y: float in [7.0, 10.6, 14.2]:
				ci.draw_line(o + Vector2(10.3, y) * u, o + Vector2(13.1, y) * u, Color(ICON_B, col.a), w * 0.7, true)
			for x: float in [4.9, 19.0]:
				ci.draw_line(o + Vector2(x, 14.6) * u, o + Vector2(x, 16.8) * u, Color(ICON_B, col.a), w * 0.7, true)
			ci.draw_line(o + Vector2(2.0, 21.8) * u, o + Vector2(22.0, 21.8) * u, col, w, true)
			_star(ci, o + Vector2(19.0, 6.2) * u, 4.4 * u, 1.6 * u, col)
		"power":
			ring(ci, c, 8.0 * u, w * 1.1, col, -PI * 0.5 + 0.75, PI * 1.5 - 0.75)
			ci.draw_line(c + Vector2(0, -10.5) * u, c + Vector2(0, -2.0) * u, col, w * 1.1, true)
		"camera":
			fill(ci, Rect2(o + Vector2(2.0, 7.0) * u, Vector2(20.0, 13.0) * u), 2.5 * u, col)
			VK.fill(ci, PackedVector2Array([o + Vector2(8.0, 7.5) * u, o + Vector2(9.5, 4.5) * u, o + Vector2(14.5, 4.5) * u, o + Vector2(16.0, 7.5) * u]), col)
			dot(ci, o + Vector2(12.0, 13.5) * u, 4.3 * u, Color(ICON_B, col.a))
			dot(ci, o + Vector2(12.0, 13.5) * u, 2.6 * u, col)
		"mail":
			var r := Rect2(o + Vector2(2.5, 5.5) * u, Vector2(19.0, 13.0) * u)
			fill(ci, r, 1.8 * u, col)
			ci.draw_polyline(PackedVector2Array([r.position + Vector2(1.5, 1.5) * u, Vector2(c.x, r.position.y + 8.0 * u), Vector2(r.end.x - 1.5 * u, r.position.y + 1.5 * u)]), Color(ICON_B, col.a), w, true)
		"more":
			for i in 3:
				dot(ci, c + Vector2(float(i - 1) * 6.0, 0.0) * u, 1.9 * u, col)
		"back":
			ci.draw_polyline(PackedVector2Array([c + Vector2(4.0, -8.0) * u, c + Vector2(-4.0, 0.0) * u, c + Vector2(4.0, 8.0) * u]), col, w * 1.2, true)
		"close":
			ci.draw_line(c + Vector2(-7, -7) * u, c + Vector2(7, 7) * u, col, w * 1.2, true)
			ci.draw_line(c + Vector2(7, -7) * u, c + Vector2(-7, 7) * u, col, w * 1.2, true)
		"check":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-7.5, 0.5) * u, c + Vector2(-2.5, 5.5) * u, c + Vector2(8.0, -6.0) * u]), col, w * 1.3, true)
		"lock":
			ring(ci, c + Vector2(0, -3.0) * u, 5.0 * u, w * 1.2, col, PI, TAU)
			ci.draw_line(c + Vector2(-5.0, -3.0) * u, c + Vector2(-5.0, 1.0) * u, col, w * 1.2, true)
			ci.draw_line(c + Vector2(5.0, -3.0) * u, c + Vector2(5.0, 1.0) * u, col, w * 1.2, true)
			fill(ci, Rect2(c + Vector2(-8.0, 0.0) * u, Vector2(16.0, 11.0) * u), 2.0 * u, col)
		"phone":
			var pr := Rect2(o + Vector2(6.0, 1.5) * u, Vector2(12.0, 21.0) * u)
			edge(ci, pr, 2.6 * u, col, w)
			fill(ci, Rect2(o + Vector2(9.5, 3.6) * u, Vector2(5.0, 1.6) * u), 0.8 * u, col)
			fill(ci, Rect2(o + Vector2(9.0, 19.0) * u, Vector2(6.0, 1.4) * u), 0.7 * u, Color(col, col.a * 0.8))
		"rotate":
			ring(ci, c, 8.0 * u, w, col, 0.5, TAU - 0.9)
			var tip := c + Vector2(cos(-0.9), sin(-0.9)) * 8.0 * u
			VK.fill(ci, PackedVector2Array([tip + Vector2(-3.5, -3.0) * u, tip + Vector2(3.8, -1.0) * u, tip + Vector2(-0.5, 4.0) * u]), col)


static func _star(ci: Object, c: Vector2, ro: float, ri: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := -PI * 0.5 + TAU * float(i) / 8.0
		pts.append(c + Vector2(cos(a), sin(a)) * (ro if i % 2 == 0 else ri))
	VK.fill(ci, pts, col)


## 缓动
static func out_cubic(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


static func out_back(x: float, k := 1.55) -> float:
	x = clampf(x, 0.0, 1.0)
	var y := x - 1.0
	return 1.0 + (k + 1.0) * y * y * y + k * y * y


static func in_cubic(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * x


static func io(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## 某一段时间里的进度：t 在 [a, a + d] 之间 → 0~1
static func seg(t: float, a: float, d: float) -> float:
	return clampf((t - a) / maxf(d, 0.0001), 0.0, 1.0)
