extends Button
## 通用按钮：扁平胶囊 + 外面一圈半透深边 + 圆润粗体（docs/10）。可带图标 / 箭头 / 角标 / 红点。
## kind（名字是老的，别按字面理解颜色）：
##   "pink"  主操作：主题蓝底白字（一屏最多一颗）
##   "blue"  次主操作：淡蓝底深蓝字
##   "white" 普通：白底墨字；selected = 墨底白字
##   "ink"   深色：墨底白字（返回）
##   "lime"  领取 / 奖励：黄底墨字
##   "glass" 局内：半透黑底白字
## 字照样写在 Button.text 里（自检脚本按字找按钮），引擎自己画的那份字设成透明，这里自己画。
## 故意不写 class_name：const VKButton := preload("res://scripts/vivid/vk_button.gd")，VKButton.make("开始", 260, 72, "pink")。

const VK := preload("res://scripts/vivid/vk.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")

var kind := "pink"
var icon_name := ""          # 字左边的程序化图标
var arrow := false           # 字右边一个 →
var sub := ""                # 英文小字（字下面一行，或右边）
var fs := 28
var shine := false           # 老接口：以前会扫过一道斜光，扁平以后不画了
var badge := ""              # 右上角一枚小签（GO! / 数字）
var badge_col := VK.RED
var dot := false             # 右上角红点
var align := 1               # 字：0 靠左 1 居中
var selected := false        # 选中（页签式按钮）：白底变墨底
var _t := 0.0
var _hover := 0.0


static func make(txt: String, w: float, h: float, k := "pink", font_size := 0) -> Button:
	var b: Button = (load("res://scripts/vivid/vk_button.gd") as GDScript).new()
	b.text = txt
	b.set("kind", k)
	b.custom_minimum_size = Vector2(w, h)
	b.size = Vector2(w, h)
	b.set("fs", font_size if font_size > 0 else int(clampf(h * 0.4, 18.0, 34.0)))
	return b


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	clip_text = true
	for k: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(k, StyleBoxEmpty.new())
	for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		add_theme_color_override(k, Color(0, 0, 0, 0))
	mouse_entered.connect(func() -> void: set_process(true))
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)


func _ready() -> void:
	set_process(dot or badge != "")


func _process(dt: float) -> void:
	_t += dt
	var hot := is_hovered() and not disabled
	var was := _hover
	_hover = move_toward(_hover, 1.0 if hot else 0.0, dt * 8.0)
	# 悬停动画放完就不再每帧重画。触屏抬手后悬停状态不会消掉，原来点过一次的按钮会一直重画下去
	if dot or badge != "" or _hover != was:
		queue_redraw()
	if not dot and badge == "" and _hover <= 0.0 and not hot:
		set_process(false)


func _colors() -> Array:
	# [面, 字]
	match kind:
		"blue":
			return [VK.ACCENT_L, VK.ACCENT_D]
		"white":
			return [VK.INK, VK.WHITE] if selected else [VK.WHITE, VK.INK]
		"ink":
			return [VK.INK, VK.WHITE]
		"lime":
			return [VK.YELLOW, VK.INK]
		"glass":
			return [VK.GLASS, VK.WHITE]
		_:
			return [VK.ACCENT, VK.WHITE]


func _draw() -> void:
	var cs := _colors()
	var face: Color = cs[0]
	var fg: Color = cs[1]
	var mode := get_draw_mode()
	var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED or (toggle_mode and button_pressed)
	if disabled:
		face = Color(VK.INK, 0.45) if kind == "glass" else Color("b4b7be")
		fg = Color(1, 1, 1, 0.45) if kind == "glass" else Color("6c6f77")
	elif down:
		face = face.darkened(0.16)
	elif _hover > 0.0:
		face = face.lerp(VK.WHITE if face.get_luminance() < 0.6 else VK.ACCENT_L, 0.16 * _hover)
	var fr := Rect2(Vector2.ZERO, size).grow(-3.0)
	if down:
		fr = fr.grow(-1.5)
	if fr.size.x < 4.0 or fr.size.y < 4.0:
		return
	var rad := VK.auto_rad(fr.size.y)
	VK.fill(self, VK.rr(fr.grow(3.0), rad + 3.0), Color(VK.INK, 0.26 if kind != "glass" else 0.34))
	VK.fill(self, VK.rr(fr, rad), face)
	# 内容：图标 + 字 + 箭头。字太长就缩到放得下
	var f := VK.title()
	var cy := size.y * 0.5 - (5.0 if sub != "" else 0.0)
	var pad := minf(fr.size.y * 0.36, 24.0)
	var use := fs
	var extra := (1.05 if icon_name != "" else 0.0) + (0.85 if arrow else 0.0)
	var room := size.x - pad * 2.0
	while use > 14 and VK.text_w(f, text, use) + float(use) * extra + (10.0 if icon_name != "" else 0.0) + (12.0 if arrow else 0.0) > room:
		use -= 1
	var ic_s := float(use) * 1.05
	var tw := VK.text_w(f, text, use)
	var aw := float(use) * 0.85 if arrow else 0.0
	var total := tw + (ic_s + 10.0 if icon_name != "" else 0.0) + (aw + 12.0 if arrow else 0.0)
	var x0 := (size.x - total) * 0.5 if align == 1 else pad + 6.0
	if icon_name != "":
		VKIcons.draw(self, icon_name, Rect2(Vector2(x0, cy - ic_s * 0.5), Vector2(ic_s, ic_s)), fg, VK.ACCENT if fg == VK.INK else Color(fg, 0.7))
		x0 += ic_s + 10.0
	VK.text(self, f, text, x0, cy, use, fg)
	x0 += tw
	if arrow:
		VKIcons.draw(self, "arrow", Rect2(Vector2(x0 + 12.0, cy - aw * 0.5), Vector2(aw, aw)), fg, fg)
	if sub != "":
		var sf := maxi(int(use * 0.42), 11)
		VK.text(self, f, sub, (size.x * 0.5 if align == 1 else pad + 6.0), cy + float(use) * 0.62 + 4.0, sf, Color(fg, 0.7), align)
	# 角标 / 红点
	if badge != "":
		var bf := maxi(int(fs * 0.5), 13)
		var bh := float(bf) + 9.0
		var bw := maxf(VK.text_w(f, badge, bf) + 16.0, bh)
		var br := Rect2(Vector2(size.x - bw - 2.0, -bh * 0.42), Vector2(bw, bh))
		VK.fill(self, VK.rr(br.grow(2.0), bh), Color(VK.INK, 0.5))
		VK.fill(self, VK.rr(br, bh), badge_col)
		VK.text(self, f, badge, br.get_center().x, br.get_center().y, bf, VK.INK if badge_col.get_luminance() > 0.6 else VK.WHITE, 1)
	if dot:
		var dc := Vector2(size.x - 9.0, 7.0)
		draw_circle(dc, 9.5, Color(VK.INK, 0.5), true, -1.0, true)
		draw_circle(dc, 7.0 + 0.8 * sin(_t * 6.0), VK.RED, true, -1.0, true)
