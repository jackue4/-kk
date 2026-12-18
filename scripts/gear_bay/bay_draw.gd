extends RefCounted
## 备战页改版（bay_page.gd）的画法小工具：暗色玻璃片、星、菱形点、装备光球。bay_parts.gd 的内部类经 const 引用这里
## （GDScript 的内部类调不到外层脚本的静态函数，所以单拆一个文件）。故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const VKSoft := preload("res://scripts/vivid/vk_soft.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")

const GLASS_TOP := Color(0.07, 0.085, 0.2, 0.62)
const GLASS_BOT := Color(0.045, 0.05, 0.13, 0.74)
const GLASS_EDGE := Color(1, 1, 1, 0.16)


# ====================================================================
# 小工具
# ====================================================================

## 自己画的按钮：把主题的底 / 字清空（text 留着给自检找）
static func bare(b: Button) -> void:
	var e := StyleBoxEmpty.new()
	for s: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(s, e)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(c, Color(0, 0, 0, 0))
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


## 星空上的暗色玻璃片：软影 + 半透深蓝渐变 + 一圈淡白边 + 顶上一道细高光
static func glass(ci: CanvasItem, r: Rect2, rad := 22.0) -> void:
	VKSoft.shadow(ci, r, rad, 0.0, 26.0, Color(0.0, 0.0, 0.06, 0.32), Vector2(0, 12))
	var pts := VKSoft.rr(r, rad)
	VKSoft.fill_v(ci, pts, GLASS_TOP, GLASS_BOT)
	VK.outline(ci, pts, GLASS_EDGE, 1.5)
	ci.draw_line(r.position + Vector2(rad, 1.5), Vector2(r.end.x - rad, r.position.y + 1.5), Color(1, 1, 1, 0.22), 1.5, true)


## 一排星（品质 t → t+1 颗），返回宽度
static func stars(ci: CanvasItem, pos: Vector2, t: int, s: float, col := VK.YELLOW, gap := 2.0) -> float:
	var n := t + 1
	for i in n:
		VKIcons.draw(ci, "star", Rect2(pos + Vector2(float(i) * (s + gap), 0.0), Vector2(s, s)), col, col)
	return float(n) * (s + gap) - gap


## 菱形点（左侧页签前面那颗）
static func diamond(ci: CanvasItem, c: Vector2, r: float, col: Color, filled := true) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
	if filled:
		ci.draw_colored_polygon(pts, col)
	var lp := pts.duplicate()
	lp.append(pts[0])
	ci.draw_polyline(lp, col, 1.5, true)


## 一颗装备光球（参考图一那种发光的泡）：外圈柔光 → 半透的泡 → 亮边 → 左上一道高光 → 绕着转的两段细弧 → 装备图（微微摆）。
## tex 为空时画空槽：虚线圈 + 部位剪影（ghost；没有剪影图的部位（传承）画程序图标 ghost_icon）。a = 整体不透明度，t = 时间（弧转、图摆），hi = 悬停 / 选中的提亮 0..1
static func draw_orb(ci: CanvasItem, c: Vector2, r: float, tex: Texture2D, col: Color, a: float, t: float, ghost: Texture2D = null, hi := 0.0, spin := 0.0, ghost_icon := "") -> void:
	if a <= 0.01 or r <= 1.0:
		return
	if tex == null:
		# 空槽
		VKSoft.soft(ci, c, Vector2(r, r) * 1.5, Color(0.55, 0.65, 1.0, 0.16 * a * (1.0 + hi)))
		ci.draw_circle(c, r, Color(0.1, 0.12, 0.3, 0.35 * a), true, -1.0, true)
		var seg := 22
		for i in seg:
			var a0 := TAU * float(i) / float(seg) + t * 0.15
			ci.draw_arc(c, r - 1.5, a0, a0 + TAU / float(seg) * 0.55, 4, Color(1, 1, 1, (0.5 + 0.3 * hi) * a), 2.5, true)
		if ghost != null:
			var gs := r * 1.15
			ci.draw_texture_rect(ghost, Rect2(c - Vector2(gs, gs) * 0.5, Vector2(gs, gs)), false, Color(0.8, 0.86, 1.0, 0.42 * a))
		elif ghost_icon != "":
			var gi := r * 0.8
			var gc := Color(0.8, 0.86, 1.0, 0.45 * a)
			VKIcons.draw(ci, ghost_icon, Rect2(c - Vector2(gi, gi) * 0.5, Vector2(gi, gi)), gc, gc)
		return
	var lc := col.lightened(0.35)
	VKSoft.soft(ci, c, Vector2(r, r) * (1.72 + 0.12 * hi), Color(lc, (0.34 + 0.18 * hi) * a))
	ci.draw_circle(c, r, Color(col.lerp(Color.WHITE, 0.3), 0.2 * a), true, -1.0, true)
	VKSoft.soft(ci, c + Vector2(0.0, r * 0.18), Vector2(r, r) * 0.92, Color(col.lerp(Color.WHITE, 0.55), 0.3 * a))
	ci.draw_arc(c, r - 1.5, 0.0, TAU, 72, Color(col.lerp(Color.WHITE, 0.72), (0.88 + 0.12 * hi) * a), 3.0, true)
	ci.draw_arc(c, r - 7.0, 0.0, TAU, 72, Color(1, 1, 1, 0.16 * a), 1.5, true)
	ci.draw_arc(c, r * 0.8, PI * 1.08, PI * 1.42, 18, Color(1, 1, 1, 0.55 * a), maxf(r * 0.065, 2.0), true)
	var ar := r + 8.0 + 3.0 * hi
	var a1 := t * 0.7
	ci.draw_arc(c, ar, a1, a1 + 1.5, 28, Color(1, 1, 1, 0.5 * a), 2.0, true)
	ci.draw_arc(c, ar, a1 + PI, a1 + PI + 0.8, 18, Color(lc, 0.55 * a), 2.0, true)
	var s := r * 1.55
	ci.draw_set_transform(c, spin, Vector2.ONE)
	ci.draw_texture_rect(tex, Rect2(-Vector2(s, s) * 0.5, Vector2(s, s)), false, Color(1, 1, 1, a))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
