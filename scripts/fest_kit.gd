extends RefCounted
## 国风按钮样式（2026-11-30，启灵页第二轮）。用户给了三张参考图（暖色宣纸底、朱砂横幅按钮、细金线、祥云、海棠形的圆钮）：
## 「我希望游戏的ui按钮，你参考图123的风格，现在的卡片背面也不好看，我想你风格统一，都改成这样的」。
## 先用在启灵页上（scripts/inherit/page_draw3d.gd）；别处要换成这一套，直接用这里的几个小函数：
##   banner(字, 宽, 高, kind)   横幅按钮（red = 朱砂底米白字，主操作；cream = 米白底朱砂字，次要）。set_off(b, true) = 发灰（还能点，由调用方说为什么不行）
##   round_btn(glyph, 直径, kind)   海棠形圆钮（glyph = close 叉 / back 返回 / 别的 = 一两个字）
##   tag(字, 字号)              左上角那种小标题牌（一颗小圆章 + 朱砂小牌）
##   paper(圆角)                米白纸面板（弹窗）、ink_label(字, 字号, 颜色)
## 底板是出的图加工的（_tasks/draw3d/make_fest.py → assets/ui/fest_btn_*.png / fest_round_*.png），字和小图标在这儿画。
## 故意不写 class_name：const Fest := preload("res://scripts/fest_kit.gd")

const UiStyle := preload("res://scripts/ui_style.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")

const RED := Color(0.796, 0.204, 0.125)        # 朱砂
const RED_DK := Color(0.573, 0.118, 0.078)
const GOLD := Color(0.957, 0.769, 0.408)
const CREAM := Color(0.98, 0.933, 0.83)        # 米白（纸）
const INK := Color(0.33, 0.2, 0.12)            # 写在米白上的字：赭墨
const INK_DIM := Color(0.5, 0.38, 0.27)
const CAP := 168.0                             # 横幅两头不拉伸的那一截（贴图像素；贴图 760 × 162）

static var _tex := {}


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		var p := "res://assets/ui/%s.png" % name
		_tex[name] = load(p) as Texture2D if ResourceLoader.exists(p) else null
	return _tex[name]


## 关页时放掉贴图（网页上内存只涨不缩）
static func release() -> void:
	_tex.clear()


static func _bare(b: Button, w: float, h: float) -> void:
	b.custom_minimum_size = Vector2(w, h)
	b.size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for k: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	MetaKit.press_fx(b)


## 横幅按钮
static func banner(text: String, w: float, h: float, kind := "red", fs := 34) -> Button:
	var b := Button.new()
	b.set_meta("text", text)
	b.set_meta("kind", kind)
	_bare(b, w, h)
	b.draw.connect(func() -> void: _draw_banner(b, fs))
	return b


static func set_text(b: Button, text: String) -> void:
	if str(b.get_meta("text", "")) != text:
		b.set_meta("text", text)
		b.queue_redraw()


## 发灰（做不了的时候）；还能点
static func set_off(b: Button, off: bool) -> void:
	if bool(b.get_meta("off", false)) != off:
		b.set_meta("off", off)
		b.queue_redraw()


static func _draw_banner(b: Button, fs: int) -> void:
	var kind := str(b.get_meta("kind", "red"))
	var off := bool(b.get_meta("off", false))
	var t := tex("fest_btn_grey" if off else "fest_btn_" + kind)
	var sz := b.size
	var mode := b.get_draw_mode()
	var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
	var hot := mode == BaseButton.DRAW_HOVER
	var mod := Color(0.84, 0.82, 0.82) if down else Color(1, 1, 1)
	if t != null:
		var tw := float(t.get_width())
		var th := float(t.get_height())
		var cw := minf(CAP * sz.y / th, sz.x * 0.5)
		# 底下一道淡淡的影子（整块往下错开一点、压黑）
		for pass_i in 2:
			var dy := 5.0 if pass_i == 0 else 0.0
			var m2 := Color(0, 0, 0, 0.3) if pass_i == 0 else mod
			if pass_i == 0 and down:
				continue
			b.draw_texture_rect_region(t, Rect2(0.0, dy, cw, sz.y), Rect2(0.0, 0.0, CAP, th), m2)
			b.draw_texture_rect_region(t, Rect2(cw - 0.5, dy, sz.x - cw * 2.0 + 1.0, sz.y), Rect2(CAP, 0.0, tw - CAP * 2.0, th), m2)
			b.draw_texture_rect_region(t, Rect2(sz.x - cw, dy, cw, sz.y), Rect2(tw - CAP, 0.0, CAP, th), m2)
	var f := UiStyle.kai()
	var txt := str(b.get_meta("text", ""))
	var col := Color(1.0, 0.96, 0.86) if kind == "red" else RED_DK
	var sh := Color(0.36, 0.06, 0.03, 0.75) if kind == "red" else Color(1, 1, 1, 0.5)
	if off:
		col = Color(0.84, 0.82, 0.8)
		sh = Color(0.1, 0.1, 0.12, 0.7)
	elif hot:
		col = col.lerp(Color.WHITE, 0.35) if kind == "red" else RED
	var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	# 2026-12-08：字太长（如图鉴「合成 1234/500」，传承碎片 §二十五 起是三四位数）就缩字号塞进横幅里，别压到两头的云纹外面
	while ts.x > sz.x * 0.84 and fs > 12:
		fs -= 1
		ts = f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var p := Vector2((sz.x - ts.x) * 0.5, (sz.y - f.get_height(fs)) * 0.5 + f.get_ascent(fs) - 1.0)
	b.draw_string(f, p + Vector2(0, 2.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, sh)
	b.draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## 海棠形圆钮
static func round_btn(glyph: String, d: float, kind := "red") -> Button:
	var b := Button.new()
	b.set_meta("glyph", glyph)
	b.set_meta("kind", kind)
	_bare(b, d, d)
	b.draw.connect(func() -> void: _draw_round(b))
	return b


static func set_glyph(b: Button, glyph: String) -> void:
	if str(b.get_meta("glyph", "")) != glyph:
		b.set_meta("glyph", glyph)
		b.queue_redraw()


static func _draw_round(b: Button) -> void:
	var kind := str(b.get_meta("kind", "red"))
	var glyph := str(b.get_meta("glyph", ""))
	var d := b.size.x
	var mode := b.get_draw_mode()
	var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED
	var hot := mode == BaseButton.DRAW_HOVER
	var t := tex("fest_round_" + kind)
	if t != null:
		if not down:
			b.draw_texture_rect(t, Rect2(0, 4, d, d), false, Color(0, 0, 0, 0.3))
		b.draw_texture_rect(t, Rect2(0, 0, d, d), false, Color(0.84, 0.82, 0.82) if down else Color(1, 1, 1))
	var col := Color(1.0, 0.95, 0.84) if kind == "red" else RED_DK
	if hot:
		col = col.lerp(Color.WHITE, 0.4) if kind == "red" else RED
	var c := Vector2(d, d) * 0.5
	var w := maxf(d * 0.07, 3.0)
	match glyph:
		"close":
			var r := d * 0.15
			for s: float in [1.0, -1.0]:
				b.draw_line(c + Vector2(-r, -r * s), c + Vector2(r, r * s), col, w, true)
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1)]:
				b.draw_circle(c + q * r, w * 0.5, col, true, -1.0, true)
		"back":
			var r2 := d * 0.16
			var pts := PackedVector2Array([c + Vector2(r2 * 0.45, -r2), c + Vector2(-r2 * 0.6, 0.0), c + Vector2(r2 * 0.45, r2)])
			b.draw_polyline(pts, col, w, true)
			for q2: Vector2 in pts:
				b.draw_circle(q2, w * 0.5, col, true, -1.0, true)
		_:
			var f := UiStyle.kai()
			var fs := int(d * (0.3 if glyph.length() >= 2 else 0.42))
			var ts := f.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			b.draw_string(f, Vector2((d - ts.x) * 0.5, (d - f.get_height(fs)) * 0.5 + f.get_ascent(fs) - 1.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## 左上角的小标题牌：一颗小圆章（里面一颗四角星）+ 一块朱砂小牌（左边一道深色、里面一圈细金线）+ 米白字
static func tag(text: String, fs := 30) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var f := UiStyle.kai()
	var ts := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var h := float(fs) + 18.0
	var seal := h + 14.0
	c.size = Vector2(seal + 8.0 + ts.x + 44.0, seal)
	c.custom_minimum_size = c.size
	c.draw.connect(func() -> void:
		var t := tex("fest_round_red")
		if t != null:
			c.draw_texture_rect(t, Rect2(0, 3, seal, seal), false, Color(0, 0, 0, 0.3))
			c.draw_texture_rect(t, Rect2(0, 0, seal, seal), false)
		# 四角星
		var sc := Vector2(seal, seal) * 0.5
		var r := seal * 0.24
		var star := PackedVector2Array()
		for i in 8:
			var a := TAU * float(i) / 8.0 - PI * 0.5
			star.append(sc + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.34))
		c.draw_colored_polygon(star, GOLD.lerp(Color.WHITE, 0.25))
		# 小牌
		var r0 := Rect2(seal + 8.0, (seal - h) * 0.5, ts.x + 44.0, h)
		var sb := StyleBoxFlat.new()
		sb.bg_color = RED
		sb.border_color = RED_DK
		sb.set_border_width_all(2)
		sb.border_width_left = 9
		sb.set_corner_radius_all(4)
		sb.shadow_color = Color(0, 0, 0, 0.3)
		sb.shadow_size = 1
		sb.shadow_offset = Vector2(0, 3)
		c.draw_style_box(sb, r0)
		c.draw_rect(Rect2(r0.position + Vector2(13, 5), r0.size - Vector2(18, 10)), Color(GOLD, 0.75), false, 1.0)
		var p := Vector2(r0.position.x + 9.0 + (r0.size.x - 9.0 - ts.x) * 0.5, r0.position.y + (h - f.get_height(fs)) * 0.5 + f.get_ascent(fs) - 1.0)
		c.draw_string(f, p + Vector2(0, 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.36, 0.06, 0.03, 0.7))
		c.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.96, 0.86)))
	return c


## 米白纸面板（弹窗）：细金边、底下一道暖色的影子
static func paper(r := 18.0, margin := 30.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.985, 0.955, 0.885)
	s.border_color = Color(0.82, 0.62, 0.32)
	s.set_border_width_all(2)
	s.set_corner_radius_all(int(r))
	s.corner_detail = 8
	s.anti_aliasing = true
	s.shadow_color = Color(0.2, 0.08, 0.02, 0.45)
	s.shadow_size = 10
	s.shadow_offset = Vector2(0, 6)
	s.set_content_margin_all(margin)
	return s


static func ink_label(text: String, fs: int, col := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UiStyle.kai())
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
