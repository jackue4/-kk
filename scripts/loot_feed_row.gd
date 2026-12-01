extends Control
## 顶部「获得」提示的一条（2026-11-30，用户给了参考图：国风节庆界面——暖朱橙的绶带、米白圆章里放图案、细金线、往一头淡出）。
## 画法（全是 _draw，不用贴图，桌面 / 网页一样）：
##   · 绶带：朱橙底，左深右浅、尾段淡出成透明；上下各一道细金线跟着淡出；尾端两朵小祥云卷（米白细弧线）
##   · 圆章：左端压在绶带上，米白底 + 金色外圈 + 一道品阶色内圈，图标放中间
##   · 字：「获得」小号米金、物品名米白、「×N」亮金，统一一层暗朱描边（_mk 建好传进来）
## 尺寸由 setup 按字宽算好写进 custom_minimum_size。故意不写 class_name：用 preload 引用（raid_hud.gd）。

const H := 58.0
const R := 27.0               # 圆章半径
const BAND_H := 38.0
const RED := Color(0.80, 0.27, 0.16)
const RED_DEEP := Color(0.62, 0.15, 0.10)
const CREAM := Color(0.99, 0.94, 0.84)
const GOLD := Color(0.93, 0.74, 0.38)

var accent := Color.WHITE     # 品阶色（圆章内圈）
var _w := 300.0
var _icon: TextureRect
var _labels: Array = []       # [Label, ...] 从左到右
var _gap := 8.0


func setup(tex: Texture2D, labels: Array, tier_col: Color) -> void:
	accent = tier_col
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		_icon = TextureRect.new()
		_icon.texture = tex
		_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_icon.size = Vector2(R * 1.5, R * 1.5)
		_icon.position = Vector2(R + 2.0, H * 0.5) - _icon.size * 0.5
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_icon)
	_labels = labels
	for l: Label in labels:
		l.add_theme_color_override("font_outline_color", Color(0.38, 0.07, 0.04, 0.85))
		l.add_theme_constant_override("outline_size", 4)
		add_child(l)
	relayout()


## 字宽变了（×N 跳数）重新排
func relayout() -> void:
	var x := R * 2.0 + 14.0
	for l: Label in _labels:
		var ms := l.get_minimum_size()
		l.size = ms
		l.position = Vector2(x, H * 0.5 - ms.y * 0.5 - 1.0)
		x += ms.x + _gap
	_w = x + 64.0       # 尾段留给淡出和祥云
	custom_minimum_size = Vector2(_w, H)
	size = custom_minimum_size
	queue_redraw()


func _quad(x0: float, x1: float, y0: float, y1: float, c0: Color, c1: Color) -> void:
	draw_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]),
			PackedColorArray([c0, c1, c1, c0]))


func _draw() -> void:
	var cy := H * 0.5
	var t0 := cy - BAND_H * 0.5
	var t1 := cy + BAND_H * 0.5
	var xa := R * 0.9
	var xm := _w * 0.68
	var xe := _w
	# 绶带：前段深 → 浅，尾段淡出
	var c_mid := RED.lerp(Color(0.88, 0.42, 0.22), 0.4)
	_quad(xa, xm, t0, t1, Color(RED_DEEP, 0.96), Color(c_mid, 0.92))
	_quad(xm, xe, t0, t1, Color(c_mid, 0.92), Color(c_mid, 0.0))
	# 绶带里一道浅色的高光（上三分之一），有点织物的厚度
	_quad(xa, xm, t0 + 3.0, t0 + 9.0, Color(1.0, 0.75, 0.55, 0.16), Color(1.0, 0.75, 0.55, 0.12))
	_quad(xm, xe, t0 + 3.0, t0 + 9.0, Color(1.0, 0.75, 0.55, 0.12), Color(1.0, 0.75, 0.55, 0.0))
	# 上下细金线（离边 3 像素）
	for yy: float in [t0 + 2.0, t1 - 3.0]:
		_quad(xa, xm, yy, yy + 1.4, Color(GOLD, 0.95), Color(GOLD, 0.8))
		_quad(xm, xe - 6.0, yy, yy + 1.4, Color(GOLD, 0.8), Color(GOLD, 0.0))
	# 尾端两朵小祥云卷
	var cc := Color(CREAM, 0.38)
	for k in 2:
		var cx := xe - 46.0 + 20.0 * float(k)
		var yy2 := cy + (4.0 if k == 0 else -6.0)
		var rr := 6.0 - 1.5 * float(k)
		draw_arc(Vector2(cx, yy2), rr, PI * 0.15, PI * 1.85, 14, cc, 1.4, true)
		draw_arc(Vector2(cx + rr * 0.55, yy2 + rr * 0.1), rr * 0.45, PI * 0.9, PI * 2.6, 10, cc, 1.2, true)
	# 圆章：米白底、金外圈、品阶色内圈、四个小金点
	var mc := Vector2(R + 2.0, cy)
	draw_circle(mc, R + 2.5, Color(0.35, 0.10, 0.06, 0.55))     # 一圈淡淡的暗影把圆章从绶带上托起来
	draw_circle(mc, R, CREAM)
	draw_arc(mc, R - 1.2, 0.0, TAU, 40, GOLD, 2.4, true)
	draw_arc(mc, R - 5.0, 0.0, TAU, 40, Color(accent.lerp(GOLD, 0.25), 0.9), 1.6, true)
	for k2 in 4:
		var a := PI * 0.25 + PI * 0.5 * float(k2)
		draw_circle(mc + Vector2(cos(a), sin(a)) * (R - 1.2), 2.0, Color(0.98, 0.84, 0.5))
