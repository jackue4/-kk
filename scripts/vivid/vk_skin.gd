extends RefCounted
## 「晴空漫画」换皮的共用实现：ink_style.gd（局内暗色版）和 vk_style.gd（亮色版）都转到这里，dark 参数分两身皮。
## 接口照 ui_style.gd：plaque / scroll / bar_frame / slot / outline / style_button / style_primary / round_icon_button / corner_pos / deco / rule / seal。
## 返回的样式盒是 skew_box.gd（斜切色块），不是纸片；调用方只当 StyleBox 用就行。
## 故意不写 class_name。

const VK := preload("res://scripts/vivid/vk.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const Base := preload("res://scripts/ui_style.gd")

const CORNER_BTN := 100.0

static var _line_tex: GradientTexture2D


static func _box(opt: Dictionary) -> StyleBox:
	# 每次给新的：调用方常常再改边距
	return (VK.sbox(opt) as Resource).duplicate() as StyleBox


## 压在场景上的小牌（信息栏、提示、技能格）
static func plaque(dark: bool, alpha := 0.96, margin := 10.0) -> StyleBox:
	if dark:
		return _box({"fill": Color(VK.GLASS, 0.86 * clampf(alpha, 0.0, 1.0)), "skew": 0.12, "line": Color(1, 1, 1, 0.18), "line_w": 1.5,
				"stripe": VK.BLUE, "stripe_w": 4.0, "margin": margin})
	return _box({"fill": Color(VK.PAPER, 0.97 * clampf(alpha, 0.0, 1.0)), "skew": 0.12, "shadow": Color(VK.INK, 0.16), "shadow_off": Vector2(4, 5),
			"stripe": VK.BLUE, "stripe_w": 4.0, "margin": margin})


## 大面板（储物袋 / 入境 / 结算）：白卡片（暗色版是深色片）+ 左侧蓝粉双色条 + 右上切角 + 硬投影
static func scroll(dark: bool, margin := 26.0) -> StyleBox:
	if dark:
		return _box({"fill": Color(0.07, 0.08, 0.12, 0.95), "cut": 26.0, "line": Color(1, 1, 1, 0.14), "line_w": 1.5,
				"stripe": VK.BLUE, "stripe_w": 7.0, "stripe2": VK.PINK, "shadow": Color(0, 0, 0, 0.3), "shadow_off": Vector2(6, 8), "margin": margin + 8.0})
	return _box({"fill": VK.PAPER, "cut": 26.0, "stripe": VK.BLUE, "stripe_w": 7.0, "stripe2": VK.PINK,
			"shadow": Color(VK.INK, 0.2), "shadow_off": Vector2(7, 9), "margin": margin + 8.0})


## 条的外框：粗墨边（填充条放在里面）
static func bar_frame(dark: bool) -> StyleBox:
	var s := _box({"fill": Color(0.06, 0.07, 0.11, 0.85) if dark else Color(VK.INK, 0.9), "line": VK.INK, "line_w": 2.0, "skew": 0.0})
	s.set("grow", 3.0)
	return s


## 背包格
static func slot(dark: bool, empty := false, hot := false) -> StyleBox:
	if dark:
		var bg := Color(1, 1, 1, 0.05) if empty else Color(0.12, 0.13, 0.19, 0.95)
		return _box({"fill": bg, "line": VK.LIME if hot else Color(1, 1, 1, 0.1 if empty else 0.22), "line_w": 3.0 if hot else 1.5, "cut": 12.0, "margin": 8.0})
	var bg2 := Color(VK.BG_DEEP, 0.7) if empty else VK.WHITE
	return _box({"fill": bg2, "line": VK.PINK if hot else Color(VK.INK, 0.1 if empty else 0.2), "line_w": 3.0 if hot else 1.5, "cut": 12.0,
			"shadow": Color(VK.INK, 0.0 if empty else 0.1), "shadow_off": Vector2(3, 4), "margin": 8.0})


static func outline(dark: bool, col: Color) -> StyleBox:
	var c := col if col.a > 0.0 else (VK.LIME if dark else VK.PINK)
	return _box({"fill": Color(0, 0, 0, 0), "line": c, "line_w": 3.0, "cut": 12.0})


## 普通按钮：斜切；亮版白底墨边墨字，暗版深色片白字；悬停变蓝 / 提亮，按下变墨底（亮）/ 粉底（暗）
static func style_button(dark: bool, b: Button) -> void:
	b.add_theme_font_override("font", VK.title())
	var k := 0.18
	var m := {"margin_h": 16.0, "margin_v": 8.0, "skew": k}
	if dark:
		b.add_theme_stylebox_override("normal", _box(m.merged({"fill": Color(0.08, 0.09, 0.14, 0.88), "line": Color(1, 1, 1, 0.3), "line_w": 1.5, "shadow": Color(0, 0, 0, 0.35), "shadow_off": Vector2(0, 4)})))
		b.add_theme_stylebox_override("hover", _box(m.merged({"fill": Color(0.14, 0.17, 0.27, 0.95), "line": VK.LIME, "line_w": 2.0, "shadow": Color(0, 0, 0, 0.35), "shadow_off": Vector2(0, 4)})))
		b.add_theme_stylebox_override("pressed", _box(m.merged({"fill": VK.PINK, "line": Color(1, 1, 1, 0.5), "line_w": 1.5})))
		b.add_theme_stylebox_override("hover_pressed", _box(m.merged({"fill": VK.PINK, "line": Color(1, 1, 1, 0.5), "line_w": 1.5})))
		b.add_theme_stylebox_override("disabled", _box(m.merged({"fill": Color(0.08, 0.09, 0.12, 0.45), "line": Color(1, 1, 1, 0.08), "line_w": 1.5})))
		for c: String in ["font_color", "font_focus_color"]:
			b.add_theme_color_override(c, VK.WHITE)
		for c: String in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, VK.WHITE)
		b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	else:
		b.add_theme_stylebox_override("normal", _box(m.merged({"fill": VK.WHITE, "line": VK.INK, "line_w": 2.5, "shadow": VK.INK, "shadow_off": Vector2(0, 5)})))
		b.add_theme_stylebox_override("hover", _box(m.merged({"fill": VK.BLUE_L, "line": VK.BLUE, "line_w": 2.5, "shadow": VK.BLUE_D, "shadow_off": Vector2(0, 5)})))
		b.add_theme_stylebox_override("pressed", _box(m.merged({"fill": VK.INK, "line": VK.INK, "line_w": 2.5})))
		b.add_theme_stylebox_override("hover_pressed", _box(m.merged({"fill": VK.INK, "line": VK.INK, "line_w": 2.5})))
		b.add_theme_stylebox_override("disabled", _box(m.merged({"fill": Color(0.86, 0.88, 0.92), "line": Color(VK.INK, 0.2), "line_w": 2.0})))
		for c: String in ["font_color", "font_focus_color"]:
			b.add_theme_color_override(c, VK.INK)
		b.add_theme_color_override("font_hover_color", VK.BLUE_D)
		for c: String in ["font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, VK.WHITE)
		b.add_theme_color_override("font_disabled_color", Color(VK.INK, 0.35))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


## 主按钮：亮粉斜切块（底下一层深粉当厚度），白字
static func style_primary(b: Button) -> void:
	b.add_theme_font_override("font", VK.title())
	var m := {"margin_h": 18.0, "margin_v": 8.0, "skew": 0.18}
	b.add_theme_stylebox_override("normal", _box(m.merged({"fill": VK.PINK, "shadow": VK.PINK_D.darkened(0.15), "shadow_off": Vector2(0, 6), "top": Color(1, 1, 1, 0.25), "top_w": 4.0})))
	b.add_theme_stylebox_override("hover", _box(m.merged({"fill": VK.PINK.lightened(0.1), "shadow": VK.PINK_D.darkened(0.15), "shadow_off": Vector2(0, 6), "top": Color(1, 1, 1, 0.3), "top_w": 4.0})))
	b.add_theme_stylebox_override("pressed", _box(m.merged({"fill": VK.PINK_D, "shadow": VK.PINK_D.darkened(0.3), "shadow_off": Vector2(0, 2)})))
	b.add_theme_stylebox_override("hover_pressed", _box(m.merged({"fill": VK.PINK_D, "shadow": VK.PINK_D.darkened(0.3), "shadow_off": Vector2(0, 2)})))
	b.add_theme_stylebox_override("disabled", _box(m.merged({"fill": Color(0.7, 0.72, 0.78), "shadow": Color(0.5, 0.52, 0.58), "shadow_off": Vector2(0, 3)})))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, VK.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.7))


## 圆钮（右上角背包 / 洞府）：圆片 + 粗白圈 + 图标；按下变粉。底边可以压一枚小签：b.set_meta("badge", "3/12")
static func round_icon_button(dark: bool, icon_kind: String, d := CORNER_BTN) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(d, d)
	b.size = Vector2(d, d)
	b.focus_mode = Control.FOCUS_NONE
	for k: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	b.draw.connect(func() -> void: _draw_round(b, icon_kind, dark))
	return b


static func corner_pos(vs: Vector2) -> Vector2:
	return Vector2(vs.x - CORNER_BTN - 14.0, 8.0)


static func _draw_round(b: Button, icon_kind: String, dark: bool) -> void:
	var mode := b.get_draw_mode()
	var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
	var hot := mode == BaseButton.DRAW_HOVER
	var c := b.size * 0.5
	var r := minf(b.size.x, b.size.y) * 0.5 - 5.0
	b.draw_circle(c + Vector2(0, 4), r, Color(0, 0, 0, 0.35), true, -1.0, true)
	var face := VK.PINK if down else (Color(0.08, 0.09, 0.14, 0.88) if dark else VK.WHITE)
	if hot and not down:
		face = face.lerp(VK.BLUE, 0.25)
	b.draw_circle(c, r, face, true, -1.0, true)
	b.draw_arc(c, r, 0.0, TAU, 56, VK.WHITE if dark else VK.INK, 3.0, true)
	var ic := Base.icon(icon_kind)
	var lift := r * 0.16 if b.has_meta("badge") else 0.0
	if ic != null:
		var s := r * 1.2
		b.draw_texture_rect(ic, Rect2(c - Vector2(s, s) * 0.5 - Vector2(0.0, lift), Vector2(s, s)), false)
	else:
		var s2 := r * 0.95
		VKIcons.draw(b, icon_kind, Rect2(c - Vector2(s2, s2) * 0.5 - Vector2(0.0, lift), Vector2(s2, s2)), VK.WHITE if (dark or down) else VK.BLUE, VK.PINK if not down else VK.LIME)
	var badge := str(b.get_meta("badge", ""))
	if badge != "":
		var f := VK.title()
		var fs := 17
		var tw := VK.text_w(f, badge, fs)
		var box := Rect2(c.x - tw * 0.5 - 12.0, c.y + r * 0.58, tw + 24.0, 24.0)
		var hot_b := bool(b.get_meta("badge_hot", false))
		VK.fill(b, VK.para(box, 0.3), VK.PINK if hot_b else VK.INK)
		VK.text(b, f, badge, box.get_center().x, box.get_center().y, fs, VK.WHITE, 1)


## 老界面里的水墨装饰图（云 / 远山 / 枯笔 / 圆）：新风格里不要了 —— 给一张空的（照样占位，布局不变）
static func deco(size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.custom_minimum_size = size
	t.size = size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## 标题下面那一道：细线（左边一小段粗）
static func rule(width: float, height: float, col: Color) -> TextureRect:
	if _line_tex == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.08, 0.081, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)])
		_line_tex = GradientTexture2D.new()
		_line_tex.gradient = g
		_line_tex.width = 256
		_line_tex.height = 4
	var t := TextureRect.new()
	t.texture = _line_tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	var h := clampf(height * 0.4, 2.0, 4.0)
	t.custom_minimum_size = Vector2(width, h)
	t.size = Vector2(width, h)
	t.modulate = col
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## 原来的「朱砂印」：一块斜切的粉色小签 + 白字（第一个孩子是 Label，老代码会改它的字）
static func seal(text: String, size: float, col: Color) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(size * 1.25, size)
	s.size = s.custom_minimum_size
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", VK.title())
	l.add_theme_font_size_override("font_size", int(size * 0.62))
	l.add_theme_color_override("font_color", VK.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(l)
	var fill_col := col
	s.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, s.size)
		VK.fill(s, VK.shift(VK.para(r), Vector2(3, 4)), Color(VK.INK, 0.35))
		VK.fill(s, VK.para(r), fill_col)
		var br := r.end - Vector2(r.size.y * VK.SKEW, 0.0)
		VK.fill(s, PackedVector2Array([br, br - Vector2(12, 0), br + Vector2(VK.SKEW * 12.0, -12.0)]), VK.LIME))
	return s
