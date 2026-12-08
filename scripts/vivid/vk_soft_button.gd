extends "res://scripts/vivid/vk_button.gd"
## 圆润版按钮（2026-12-08 晚）：接口、属性、颜色同 vk_button.gd，只换画法——圆角（带一点点斜）、上亮下暗的釉面 + 上半高光、
## 底下一层同色压深的底座（按下去卡面下沉）+ 羽化软影；不再有墨色粗描边、错位硬投影、右下尖三角。
## 用户原话：「质感不够，不要用这种直角，做点倒角，圆润一点……将整体质感提升一下」。规矩见 vk_soft.gd 头注释。
## 故意不写 class_name：const VKSoftButton := preload("res://scripts/vivid/vk_soft_button.gd")，VKSoftButton.make("合成", 300, 80, "pink")。

const VKSoft := preload("res://scripts/vivid/vk_soft.gd")

var radius := 16.0


static func make(txt: String, w: float, h: float, k := "pink", font_size := 0) -> Button:
	var b: Button = (load("res://scripts/vivid/vk_soft_button.gd") as GDScript).new()
	b.text = txt
	b.set("kind", k)
	b.set("skew", VKSoft.K)
	b.set("depth", 5.0)
	b.custom_minimum_size = Vector2(w, h)
	b.size = Vector2(w, h)
	b.set("fs", font_size if font_size > 0 else int(clampf(h * 0.4, 18.0, 34.0)))
	return b


func _draw() -> void:
	var cs := _colors()
	var face: Color = cs[0]
	var base: Color = cs[1]
	var fg: Color = cs[2]
	if kind == "white":
		base = Color("c9d1df")
	if selected and kind == "white":
		face = VK.INK
		base = Color(0, 0, 0)
		fg = VK.WHITE
	var mode := get_draw_mode()
	var down := mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED or (toggle_mode and button_pressed)
	if disabled:
		face = Color(0.8, 0.82, 0.87) if kind != "glass" else Color(0.1, 0.11, 0.14, 0.6)
		base = Color(0.66, 0.68, 0.74) if kind != "glass" else Color(0, 0, 0, 0.3)
		fg = Color(1, 1, 1, 0.9) if kind != "white" else Color(0.55, 0.58, 0.65)
	elif _hover > 0.0:
		face = face.lerp(VK.WHITE if kind != "white" else VK.BLUE_L, 0.1 * _hover)
	var dep := depth if not disabled else depth * 0.5
	var sink := dep * 0.8 if down else 0.0
	var rad := minf(radius, (size.y - dep) * 0.4)
	var k: float = skew
	var full := Rect2(Vector2.ZERO, size)
	var fr := Rect2(Vector2(0.0, sink), Vector2(size.x, size.y - dep))
	# 软影（按下去收一点）+ 底座 + 釉面
	if kind != "glass":
		var sc := VKSoft.SHADOW if kind == "white" else Color(base.darkened(0.3), 0.32)
		VKSoft.shadow(self, full, rad, k, 12.0 if not down else 7.0, sc, Vector2(0, 7.0 if not down else 3.0))
	VKSoft.fill_v(self, VKSoft.rr(Rect2(Vector2(0.0, dep), Vector2(size.x, size.y - dep)), rad, k), base, base.darkened(0.12))
	var top := face.lightened(0.12) if kind != "white" else VK.WHITE
	var bot := face.darkened(0.05) if kind != "white" else Color("eef1f7")
	var pts := VKSoft.face(self, fr, rad, k, top, bot, 0.16 if kind != "white" and kind != "glass" else 0.0,
			VKSoft.EDGE if kind == "white" else (Color(1, 1, 1, 0.3) if kind == "glass" else Color(0, 0, 0, 0)))
	# 斜光扫过
	if shine and not disabled:
		var period := 2.6
		var u := fmod(_shine_t, period) / 0.55
		if u < 1.0:
			var x := lerpf(-fr.size.y, fr.size.x + fr.size.y, u)
			var g := PackedVector2Array([Vector2(x, fr.end.y), Vector2(x + fr.size.y * 0.5, fr.position.y), Vector2(x + fr.size.y * 0.5 + 22.0, fr.position.y), Vector2(x + 22.0, fr.end.y)])
			VK.fill_clip(self, g, pts, Color(1, 1, 1, 0.28))
	# 内容：图标 + 字 + 箭头（同 vk_button）
	var f := VK.title()
	var cy := fr.get_center().y - (5.0 if sub != "" else 0.0)
	var ic_s := float(fs) * 1.05
	var tw := VK.text_w(f, text, fs)
	var aw := float(fs) * 0.85 if arrow else 0.0
	var total := tw + (ic_s + 10.0 if icon_name != "" else 0.0) + (aw + 12.0 if arrow else 0.0)
	var x0 := (fr.size.x - total) * 0.5 if align == 1 else fr.size.y * k + 22.0
	if icon_name != "":
		VKIcons.draw(self, icon_name, Rect2(Vector2(x0, cy - ic_s * 0.5), Vector2(ic_s, ic_s)), fg, VK.LIME if kind != "lime" else VK.PINK)
		x0 += ic_s + 10.0
	VK.text(self, f, text, x0, cy, fs, fg)
	x0 += tw
	if arrow:
		VKIcons.draw(self, "arrow", Rect2(Vector2(x0 + 12.0, cy - aw * 0.5), Vector2(aw, aw)), fg, fg)
	if sub != "":
		var sf := maxi(int(fs * 0.42), 11)
		VK.text(self, f, sub, (fr.size.x * 0.5 if align == 1 else fr.size.y * k + 22.0), cy + float(fs) * 0.62 + 4.0, sf, Color(fg, 0.7), align)
	# 角标 / 红点
	if badge != "":
		var bf := maxi(int(fs * 0.5), 13)
		var bw := VK.text_w(f, badge, bf) + 20.0
		var bh := float(bf) + 10.0
		var bp := Vector2(size.x - bw - 4.0, -bh * 0.55 + sin(_t * 4.0) * 2.0)
		var br := Rect2(bp, Vector2(bw, bh))
		VKSoft.shadow(self, br, bh * 0.5, 0.0, 6.0, VKSoft.SHADOW, Vector2(0, 3))
		VKSoft.fill_v(self, VKSoft.rr(br, bh * 0.5), badge_col.lightened(0.1), badge_col)
		VK.text(self, f, badge, bp.x + bw * 0.5, bp.y + bh * 0.5, bf, VK.INK if badge_col == VK.LIME or badge_col == VK.YELLOW else VK.WHITE, 1)
	if dot:
		var dc := Vector2(size.x - 8.0, 4.0)
		var rr := 8.0 + 1.2 * sin(_t * 6.0)
		draw_circle(dc, rr + 2.5, VK.WHITE, true, -1.0, true)
		draw_circle(dc, rr, VK.RED, true, -1.0, true)
