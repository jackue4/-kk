extends Button
## 「晴空漫画」的按钮：斜切的立体色块（下面一层深色底座，按下去卡面下沉），斜体粗字，可带图标 / 箭头 / 角标 / 红点，主按钮隔一会儿扫过一道斜光。
## kind：
##   "pink"  主操作（亮粉底白字，右下角一枚黄绿小三角）
##   "blue"  次主操作（蓝底白字）
##   "white" 普通（白底墨字 + 墨色描边）
##   "ink"   深色（墨底白字；黑签式的按钮 / 返回）
##   "lime"  强调（黄绿底墨字：GO / 领取）
##   "glass" 局内（半透明深色底白字，细白边）
## 字照样写在 Button.text 里（自检脚本按字找按钮），引擎自己画的那份字设成透明，这里自己画。
## 故意不写 class_name：const VKButton := preload("res://scripts/vivid/vk_button.gd")，VKButton.make("开始", 260, 72, "pink")。

const VK := preload("res://scripts/vivid/vk.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")

var kind := "pink"
var icon_name := ""          # 字左边的程序化图标
var arrow := false           # 字右边一个 →
var sub := ""                # 英文小字（字下面一行，或右边）
var fs := 28
var depth := 6.0             # 底座厚度
var skew := VK.SKEW
var shine := false           # 隔一会儿扫过一道斜光（主按钮）
var badge := ""              # 右上角一枚小签（GO! / 数字）
var badge_col := VK.LIME
var dot := false             # 右上角红点
var corner := true           # 右下角黄绿小三角（pink / blue 才画）
var align := 1               # 字：0 靠左 1 居中
var selected := false        # 选中（页签式按钮）：白底变墨底
var _t := 0.0
var _hover := 0.0
var _shine_t := 0.0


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
	if shine:
		_shine_t = randf() * 2.0
	set_process(shine or dot or badge != "")


func _process(dt: float) -> void:
	_t += dt
	var hot := is_hovered() and not disabled
	_hover = move_toward(_hover, 1.0 if hot else 0.0, dt * 8.0)
	if shine:
		_shine_t += dt
	queue_redraw()
	if not shine and not dot and badge == "" and _hover <= 0.0 and not hot:
		set_process(false)


func _colors() -> Array:
	# [卡面, 底座, 字, 描边]
	match kind:
		"blue":
			return [VK.BLUE, VK.BLUE_D, VK.WHITE, Color(0, 0, 0, 0)]
		"white":
			return [VK.WHITE, VK.INK, VK.INK, VK.INK]
		"ink":
			return [VK.INK, Color(0.0, 0.0, 0.0), VK.WHITE, Color(0, 0, 0, 0)]
		"lime":
			return [VK.LIME, VK.LIME_D.darkened(0.25), VK.INK, Color(0, 0, 0, 0)]
		"glass":
			return [Color(0.08, 0.09, 0.14, 0.82), Color(0, 0, 0, 0.45), VK.WHITE, Color(1, 1, 1, 0.35)]
		_:
			return [VK.PINK, VK.PINK_D.darkened(0.15), VK.WHITE, Color(0, 0, 0, 0)]


func _draw() -> void:
	var cs := _colors()
	var face: Color = cs[0]
	var base: Color = cs[1]
	var fg: Color = cs[2]
	var line: Color = cs[3]
	if selected and kind == "white":
		face = VK.INK
		fg = VK.WHITE
	var mode := get_draw_mode()
	var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED or (toggle_mode and button_pressed)
	if disabled:
		face = Color(0.78, 0.8, 0.85) if kind != "glass" else Color(0.1, 0.11, 0.14, 0.6)
		base = Color(0.6, 0.62, 0.68) if kind != "glass" else Color(0, 0, 0, 0.3)
		fg = Color(1, 1, 1, 0.85) if kind != "white" else Color(0.55, 0.58, 0.65)
		line = Color(0.6, 0.62, 0.68) if kind == "white" else line
	elif _hover > 0.0:
		face = face.lerp(VK.WHITE if kind != "white" else VK.BLUE_L, 0.12 * _hover)
	var dep := depth if not disabled else depth * 0.5
	var sink := dep * 0.75 if down else 0.0
	var fr := Rect2(Vector2(0.0, sink), Vector2(size.x, size.y - dep))
	var pts := VK.para(fr, skew)
	# 底座（下沉时露得少）
	VK.fill(self, VK.para(Rect2(Vector2(0.0, dep), Vector2(size.x, size.y - dep)), skew), base)
	VK.fill(self, pts, face)
	# 顶上一道高光
	if kind != "white" and kind != "glass" and not disabled:
		var hl := VK.para(Rect2(fr.position, Vector2(fr.size.x, fr.size.y * 0.42)), skew)
		VK.fill_clip(self, hl, pts, Color(1, 1, 1, 0.13))
	if line.a > 0.0:
		VK.outline(self, pts, line, 2.5 if kind == "white" else 1.5)
	# 右下角小三角
	if corner and (kind == "pink" or kind == "blue") and not disabled:
		var t := minf(fr.size.y * 0.36, 22.0)
		var br := fr.end - Vector2(fr.size.y * skew, 0.0)
		VK.fill(self, PackedVector2Array([br, br - Vector2(t, 0.0), br + Vector2(skew * t, -t)]), VK.LIME)
	# 斜光扫过
	if shine and not disabled:
		var period := 2.6
		var u := fmod(_shine_t, period) / 0.55
		if u < 1.0:
			var x := lerpf(-fr.size.y, fr.size.x + fr.size.y, u)
			var g := PackedVector2Array([Vector2(x, fr.end.y), Vector2(x + fr.size.y * 0.5, fr.position.y), Vector2(x + fr.size.y * 0.5 + 22.0, fr.position.y), Vector2(x + 22.0, fr.end.y)])
			VK.fill_clip(self, g, pts, Color(1, 1, 1, 0.32))
	# 内容：图标 + 字 + 箭头
	var f := VK.title()
	var cy := fr.get_center().y - (5.0 if sub != "" else 0.0)
	var ic_s := float(fs) * 1.05
	var tw := VK.text_w(f, text, fs)
	var aw := float(fs) * 0.85 if arrow else 0.0
	var total := tw + (ic_s + 10.0 if icon_name != "" else 0.0) + (aw + 12.0 if arrow else 0.0)
	var x0 := (fr.size.x - total) * 0.5 if align == 1 else fr.size.y * skew + 22.0
	if icon_name != "":
		VKIcons.draw(self, icon_name, Rect2(Vector2(x0, cy - ic_s * 0.5), Vector2(ic_s, ic_s)), fg, VK.LIME if kind != "lime" else VK.PINK)
		x0 += ic_s + 10.0
	VK.text(self, f, text, x0, cy, fs, fg)
	x0 += tw
	if arrow:
		VKIcons.draw(self, "arrow", Rect2(Vector2(x0 + 12.0, cy - aw * 0.5), Vector2(aw, aw)), fg, fg)
	if sub != "":
		var sf := maxi(int(fs * 0.42), 11)
		VK.text(self, f, sub, (fr.size.x * 0.5 if align == 1 else fr.size.y * skew + 22.0), cy + float(fs) * 0.62 + 4.0, sf, Color(fg, 0.7), align)
	# 角标 / 红点
	if badge != "":
		var bf := maxi(int(fs * 0.5), 13)
		var bw := VK.text_w(f, badge, bf) + 18.0
		var bh := float(bf) + 10.0
		var bp := Vector2(size.x - bw - 4.0, -bh * 0.55 + sin(_t * 4.0) * 2.0)
		VK.fill(self, VK.para(Rect2(bp + Vector2(2, 3), Vector2(bw, bh))), Color(VK.INK, 0.5))
		VK.fill(self, VK.para(Rect2(bp, Vector2(bw, bh))), badge_col)
		VK.text(self, f, badge, bp.x + bw * 0.5, bp.y + bh * 0.5, bf, VK.INK if badge_col == VK.LIME or badge_col == VK.YELLOW else VK.WHITE, 1)
	if dot:
		var dc := Vector2(size.x - 8.0, 4.0)
		var rr := 8.0 + 1.2 * sin(_t * 6.0)
		draw_circle(dc, rr + 2.5, VK.WHITE, true, -1.0, true)
		draw_circle(dc, rr, VK.RED, true, -1.0, true)
