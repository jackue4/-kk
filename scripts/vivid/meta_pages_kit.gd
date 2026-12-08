extends RefCounted
## 坊市（ex/meta_shop.gd）/ 备战（ex/meta_prep.gd）/ 按等级开放（unlock_ui.gd）三处共用的「晴空漫画」小部件（2026-12-08 全游戏界面换风格，规范 _tasks/vivid/STYLE.md）。
## scripts/vivid/ 下别人的组件不动（几个人同时在用），这三页额外要的部件都写在这里：
##   Hero     详情栏顶上那块：蓝色斜块（斜纹 + 网点 + 水印英文 + 右缘粉 / 黄绿两道）托着大图标（墨色硬投影、身后两圈慢转的环），换物品时弹一下 + 一圈环扩散
##   NameTag  黑底斜角题签写名字（左边一道品阶色竖条，尾巴上粉 / 黄绿两道斜块）
##   Attr     属性行：小图标 + 名目（次要字）+ 虚点引线 + 数值（得意黑，右对齐）
##   Price    价钱：英文小字 + 灵石图标 + 得意黑大号斜体数字（买不起变红、右边一枚「灵石不足」），数字能滚
##   RailTab  坊市左边的竖排分类页签（图标 + 中文 + 英文小字；选中 = 墨底白字 + 黄绿角 + 蓝色硬影、往右挪一点）
##   LineTab  备战中间「仓库 / 储物戒」的大字页签（选中 = 墨字 + 底下粉色粗线，后面跟着格数小字）
##   BagChip  坊市左下的仓库牌（图标 + 「仓库」+ 得意黑格数 + 一道细条），格数能滚，买到东西时弹一下
##   Head     区块小标题：黑底斜角题签 + 后面一行英文小字
## 动效都走 VKFx.tween（界面开着时树是暂停的）。故意不写 class_name：const PK := preload("res://scripts/vivid/meta_pages_kit.gd")。

const VK := preload("res://scripts/vivid/vk.gd")
const VKFx := preload("res://scripts/vivid/vk_fx.gd")
const VKIcons := preload("res://scripts/vivid/vk_icons.gd")
const NumFmt := preload("res://scripts/num_fmt.gd")


## 画面上的点（全局）→ host 自己的坐标（飞图标落点上冒放射线用）
static func to_local(host: Control, global: Vector2) -> Vector2:
	return host.get_global_transform().affine_inverse() * global


## 到账那一下：漫画放射线 + 两圈环（host 局部坐标 c）
static func burst_at(host: Control, c: Vector2, col := VK.YELLOW, big := 1.0) -> void:
	VKFx.burst(host, c, col, 16.0 * big, 120.0 * big, 16, 0.5)
	VKFx.rings(host, c, VK.BLUE, 10.0 * big, 70.0 * big, 2, 0.12, 0.5, 4.0)


## 按钮字太长时缩字号（VKButton 自己画字，不会自动缩）
static func fit_button(b: Button, max_fs: int, pad := 46.0) -> void:
	var w := b.custom_minimum_size.x - pad - b.custom_minimum_size.y * VK.SKEW
	if bool(b.get("arrow")):
		w -= float(max_fs) * 0.85 + 12.0
	b.set("fs", VK.fit_fs(VK.title(), b.text, max_fs, w, 16))


# ====================================================================
# 详情栏顶上的大图
# ====================================================================

class Hero:
	extends Control
	var tex: Texture2D
	var col := VK.BLUE                 # 斜块主色
	var accent := VK.LIME              # 图标身后那圈弧（品阶色）
	var mark := ""                     # 水印英文（ARTIFACT / TALISMAN …）
	var code := ""                     # 右上英文小字（No.03 // GEAR）
	var badge := ""                    # 左上实心小签（品阶）
	var badge_col := VK.PINK
	var round_icon := false            # 传承图标是圆的：身后不画方框
	var _t := 0.0
	var _pop := 1.0                    # 换物品那一下：0 → 1
	var _ring := 1.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_t = randf() * 4.0

	## 换一件东西：图标弹出来、身后一圈环扩散
	func bump() -> void:
		_pop = 0.0
		_ring = 0.0
		var t := VKFx.tween(self)
		t.set_parallel(true)
		t.tween_property(self, "_pop", 1.0, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(self, "_ring", 1.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _process(dt: float) -> void:
		_t += dt
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 8.0 or r.size.y < 8.0:
			return
		var h := r.size.y
		var d := h * 0.2
		var blk := VK.para_side(r, 0.2, false)
		# 硬投影（实色墨，像贴纸）
		VK.fill(self, VK.shift(blk, Vector2(6, 7)), Color(VK.INK, 0.9))
		VK.fill_vgrad(self, blk, col.lightened(0.2), col)
		# 斜纹
		var st := 22.0
		var x := -h
		while x < r.size.x:
			var ln := PackedVector2Array([Vector2(x, h), Vector2(x + h * 0.6, 0.0), Vector2(x + h * 0.6 + 2.5, 0.0), Vector2(x + 2.5, h)])
			VK.fill_clip(self, ln, blk, Color(1, 1, 1, 0.06))
			x += st
		# 右下网点（渐隐）
		var hr := Rect2(Vector2(r.size.x * 0.42, h * 0.5), Vector2(r.size.x * 0.58 - d - 8.0, h * 0.46))
		_halftone(hr, blk)
		# 水印
		if mark != "":
			var f := VK.title()
			var fs := VK.fit_fs(f, mark, int(h * 0.42), r.size.x - d - 20.0, 30)
			VK.text(self, f, mark, 10.0 + sin(_t * 0.3) * 6.0, h * 0.74, fs, Color(1, 1, 1, 0.13))
		# 右缘：粉 + 黄绿两道
		VK.fill(self, PackedVector2Array([Vector2(r.end.x - 12.0, 0.0), Vector2(r.end.x, 0.0), Vector2(r.end.x - d, h), Vector2(r.end.x - d - 12.0, h)]), VK.PINK)
		VK.fill(self, PackedVector2Array([Vector2(r.end.x - 22.0, 0.0), Vector2(r.end.x - 16.0, 0.0), Vector2(r.end.x - 16.0 - d * 0.35, h * 0.35), Vector2(r.end.x - 22.0 - d * 0.35, h * 0.35)]), VK.LIME)
		# 顶边一道深线 + 右上英文小字
		draw_line(Vector2(0, 1.5), Vector2(r.end.x, 1.5), col.darkened(0.3), 3.0)
		if code != "":
			VK.text(self, VK.title(), code, r.end.x - 34.0, 20.0, 14, Color(1, 1, 1, 0.66), 2)
		# 图标位置：块的视觉中心（斜边让出来一点）
		var c := Vector2((r.size.x - d) * 0.5 + 4.0, h * 0.53)
		var rr := minf(h * 0.4, (r.size.x - d) * 0.32)
		# 身后两圈：一圈慢转的虚线、一段品阶色粗弧
		var segs := 28
		for i in segs:
			if i % 2 == 0:
				var a0 := _t * 0.4 + TAU * float(i) / float(segs)
				draw_arc(c, rr * 1.08, a0, a0 + TAU / float(segs), 4, Color(1, 1, 1, 0.42), 2.0, true)
		draw_arc(c, rr * 0.9, -_t * 0.6, -_t * 0.6 + PI * 0.75, 24, Color(accent, 0.95), 6.0, true)
		draw_arc(c, rr * 0.9, -_t * 0.6 + PI, -_t * 0.6 + PI * 1.3, 12, Color(accent, 0.95), 6.0, true)
		if _ring < 1.0:
			draw_arc(c, lerpf(rr * 0.6, rr * 1.7, _ring), 0.0, TAU, 56, Color(VK.LIME, 1.0 - _ring), 6.0 * (1.0 - _ring) + 1.0, true)
		# 左上：品阶小签
		if badge != "":
			var fg := VK.INK if badge_col.get_luminance() > 0.62 else VK.WHITE
			VK.tag(self, Vector2(14.0, 12.0), badge, badge_col, fg, 17, 28.0)
		# 大图标：墨色硬投影 + 本体（换物品时从小弹到原样），慢慢上下浮
		if tex != null:
			var e := _pop
			var k := 0.55 + 0.45 * e
			var s := rr * 1.62 * k
			var bob := sin(_t * 1.7) * 4.0
			var ir := Rect2(c - Vector2(s, s) * 0.5 + Vector2(0.0, bob), Vector2(s, s))
			draw_texture_rect(tex, Rect2(ir.position + Vector2(9, 11), ir.size), false, Color(VK.INK, 0.3))
			draw_texture_rect(tex, ir, false)
		# 左下三枚小色块
		VK.tri_squares(self, Vector2(16.0, h - 24.0), 8.0, 4.0)

	func _halftone(hr: Rect2, clip: PackedVector2Array) -> void:
		var step := 14.0
		var y := hr.position.y
		var row := 0
		while y < hr.end.y:
			var x := hr.position.x + (step * 0.5 if row % 2 == 1 else 0.0)
			while x < hr.end.x:
				var u := ((x - hr.position.x) / maxf(hr.size.x, 1.0)) * 0.6 + ((y - hr.position.y) / maxf(hr.size.y, 1.0)) * 0.4
				var rad := step * 0.42 * u * u
				if rad > 0.6 and Geometry2D.is_point_in_polygon(Vector2(x, y), clip):
					draw_circle(Vector2(x, y), rad, Color(1, 1, 1, 0.12))
				x += step
			y += step
			row += 1


# ====================================================================
# 名字题签
# ====================================================================

class NameTag:
	extends Control
	var text := ""
	var accent := VK.BLUE
	var fs := 32

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 54)

	func _draw() -> void:
		var f := VK.title()
		var h := size.y
		var tail := h * 0.62
		var k := VK.fit_fs(f, text, fs, size.x - tail - 52.0 - h * VK.SKEW, 20)
		var w := minf(VK.text_w(f, text, k) + 44.0 + h * VK.SKEW, size.x - tail)
		var r := Rect2(Vector2.ZERO, Vector2(w, h))
		VK.fill(self, VK.para_side(r, VK.SKEW, false), VK.INK)
		draw_rect(Rect2(0, 0, 7, h), accent)
		VK.text(self, f, text, 22.0, h * 0.5, k, VK.WHITE)
		var sx := r.end.x + 6.0
		VK.fill(self, VK.para(Rect2(Vector2(sx, 0.0), Vector2(h * 0.22 + h * VK.SKEW, h))), VK.PINK)
		VK.fill(self, VK.para(Rect2(Vector2(sx + h * 0.3, 0.0), Vector2(h * 0.14 + h * VK.SKEW, h))), VK.LIME)


# ====================================================================
# 属性行
# ====================================================================

class Attr:
	extends Control
	var icon := ""
	var label := ""
	var value := ""
	var col := VK.INK
	var fs := 25

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 40)

	func _draw() -> void:
		var h := size.y
		var x := 0.0
		if icon != "":
			VKIcons.draw(self, icon, Rect2(Vector2(0.0, h * 0.5 - 12.0), Vector2(24, 24)), VK.BLUE, VK.PINK)
			x = 34.0
		var lw := VK.text(self, VK.body(), label, x, h * 0.5, 21, VK.SOFT)
		var vf := VK.title()
		var vfs := VK.fit_fs(vf, value, fs, size.x - x - lw - 28.0, 16)
		var vw := VK.text(self, vf, value, size.x - 2.0, h * 0.5, vfs, col, 2)
		# 虚点引线
		var x0 := x + lw + 12.0
		var x1 := size.x - vw - 14.0
		var px := x0
		while px < x1:
			draw_circle(Vector2(px, h * 0.5 + 6.0), 1.4, Color(VK.INK, 0.2))
			px += 8.0
		draw_line(Vector2(0, h - 1.0), Vector2(size.x, h - 1.0), VK.LINE, 1.0)


static func attr(icon: String, label: String, value: String, col := VK.INK) -> Control:
	var a := Attr.new()
	a.icon = icon
	a.label = label
	a.value = value
	a.col = col
	return a


# ====================================================================
# 价钱
# ====================================================================

class Price:
	extends Control
	var value := 0.0
	var ok := true
	var cap := "PRICE"
	var unit := "灵石"
	var note := ""                     # 右边一枚小签（灵石不足 / 已是最大）
	var icon := "lingshi"

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 70)

	## 数字滚到 v（价钱变了：比如一叠卖掉一个）
	func roll_to(v: float) -> void:
		if is_equal_approx(v, value):
			return
		VKFx.tween(self).tween_method(func(x: float) -> void:
			value = x
			queue_redraw(), value, v, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		var h := size.y
		var tf := VK.title()
		# 左上英文小字 + 「//」
		VK.text(self, tf, cap + " //", 0.0, 10.0, 14, VK.MUTE)
		var y := h * 0.5 + 9.0
		VKIcons.draw(self, icon, Rect2(Vector2(0.0, y - 19.0), Vector2(38, 38)), VK.YELLOW if icon == "lingshi" else VK.BLUE, VK.INK)
		var num := NumFmt.fmt(roundf(value))
		var nc := VK.INK if ok else VK.RED
		var nfs := VK.fit_fs(tf, num, 54, size.x * 0.62, 30)
		var nw := VK.text(self, tf, num, 48.0, y, nfs, nc)
		VK.text(self, VK.body(), unit, 48.0 + nw + 8.0, y + 10.0, 20, VK.SOFT)
		if note != "":
			var nfs2 := 18
			var tw := VK.text_w(tf, note, nfs2) + 26.0
			VK.tag(self, Vector2(size.x - tw - 2.0, y - 15.0), note, VK.RED if not ok else VK.INK, VK.WHITE, nfs2, 30.0)


# ====================================================================
# 页签
# ====================================================================

## 自己画的开关按钮的公共底子：去掉引擎画的底框和字（字照样写在 .text 里，自检按字找）
class DrawnToggle:
	extends Button
	var _k := 0.0                      # 选中程度（动画 0 → 1）

	func _init() -> void:
		toggle_mode = true
		focus_mode = Control.FOCUS_NONE
		for k: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			add_theme_stylebox_override(k, StyleBoxEmpty.new())
		for k: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
			add_theme_color_override(k, Color(0, 0, 0, 0))
		toggled.connect(_on_toggled)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		button_down.connect(queue_redraw)
		button_up.connect(queue_redraw)

	func _ready() -> void:
		_k = 1.0 if button_pressed else 0.0

	func _on_toggled(on: bool) -> void:
		if not is_inside_tree():
			_k = 1.0 if on else 0.0
			return
		var t := VKFx.tween(self)
		t.tween_method(func(v: float) -> void:
			_k = v
			queue_redraw(), _k, 1.0 if on else 0.0, 0.26 if on else 0.16).set_trans(Tween.TRANS_BACK if on else Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _hot() -> bool:
		var mode := get_draw_mode()
		return mode == BaseButton.DRAW_HOVER or mode == BaseButton.DRAW_HOVER_PRESSED


## 坊市左边的竖排分类页签
class RailTab:
	extends DrawnToggle
	var icon_name := ""
	var en := ""

	func _draw() -> void:
		var k := clampf(_k, 0.0, 1.2)
		var kc := clampf(_k, 0.0, 1.0)
		var down := get_draw_mode() == BaseButton.DRAW_PRESSED or get_draw_mode() == BaseButton.DRAW_HOVER_PRESSED
		var x0 := 14.0 * k
		var r := Rect2(Vector2(x0, 2.0 if down else 0.0), Vector2(size.x - 14.0, size.y - 6.0))
		var sk := VK.SKEW * 0.55
		var pts := VK.para(r, sk)
		# 硬投影：没选 = 淡墨，选中 = 蓝
		VK.fill(self, VK.shift(pts, Vector2(5, 5)), Color(VK.INK, 0.12).lerp(VK.BLUE, kc))
		VK.fill(self, pts, VK.WHITE.lerp(VK.INK, kc))
		if kc < 0.5:
			VK.outline(self, pts, VK.INK if _hot() else Color(VK.INK, 0.14), 2.0)
		if kc > 0.01:
			var br := r.end - Vector2(r.size.y * sk, 0.0)
			var tt := 18.0 * kc
			VK.fill(self, PackedVector2Array([br, br - Vector2(tt, 0.0), br + Vector2(sk * tt, -tt)]), VK.LIME)
			# 左边一道粉色竖条
			VK.fill(self, VK.para(Rect2(r.position + Vector2(r.size.y * sk * 0.0, 0.0), Vector2(7.0 + r.size.y * sk, r.size.y)), sk), Color(VK.PINK, kc))
		var cy := r.get_center().y
		var ic := 36.0
		var ix := r.position.x + r.size.y * sk * 0.5 + 16.0
		VKIcons.draw(self, icon_name, Rect2(Vector2(ix, cy - ic * 0.5), Vector2(ic, ic)), VK.BLUE.lerp(VK.WHITE, kc), VK.PINK.lerp(VK.LIME, kc))
		var tx := ix + ic + 14.0
		var tf := VK.title()
		VK.text(self, tf, text, tx, cy - (8.0 if en != "" else 0.0), 27, VK.INK.lerp(VK.WHITE, kc))
		if en != "":
			VK.text(self, tf, en, tx, cy + 17.0, 13, VK.MUTE.lerp(Color(1, 1, 1, 0.6), kc))


## 备战中间「仓库 12/60」「储物戒 0/3」：大字 + 格数小字；选中 = 墨字 + 底下粉色粗线 + 一粒黄绿方块
class LineTab:
	extends DrawnToggle
	var en := ""

	func _draw() -> void:
		var kc := clampf(_k, 0.0, 1.0)
		var s := text
		var nm := s.get_slice(" ", 0)
		var rest := s.substr(nm.length()).strip_edges()
		var tf := VK.title()
		var cy := size.y * 0.44
		var hot := _hot()
		var col := Color(VK.INK, 0.36).lerp(VK.INK, kc)
		if hot and kc < 0.5:
			col = Color(VK.INK, 0.7)
		var w := VK.text(self, tf, nm, 4.0, cy, 34, col)
		var w2 := 0.0
		if rest != "":
			w2 = VK.text(self, tf, rest, 4.0 + w + 10.0, cy + 5.0, 21, Color(VK.INK, 0.35).lerp(VK.BLUE, kc))
		var full := w + (w2 + 10.0 if rest != "" else 0.0)
		var lw := (full + 12.0) * minf(_k, 1.1)
		var ex := 4.0                      # 英文小字跟在粉线后面（选中时粉线长出来、英文被推到右边；不然会被粉线盖住）
		if lw > 1.0:
			VK.fill(self, VK.para(Rect2(Vector2(0.0, size.y - 14.0), Vector2(lw, 8.0)), 0.6), VK.PINK)
			ex = lw + 12.0
			if kc > 0.6:
				VK.fill(self, VK.para(Rect2(Vector2(lw + 6.0, size.y - 14.0), Vector2(10.0, 8.0)), 0.6), VK.LIME)
				ex = lw + 26.0
		if en != "":
			VK.text(self, tf, en, ex, size.y - 10.0, 12, Color(VK.MUTE, 1.0 - kc * 0.3))


# ====================================================================
# 坊市左下的仓库牌
# ====================================================================

class BagChip:
	extends Control
	var n := 0.0
	var cap := 60

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(180, 92)

	func set_count(v: int, c: int, animate: bool) -> void:
		cap = c
		if not animate or not is_inside_tree():
			n = float(v)
			queue_redraw()
			return
		VKFx.tween(self).tween_method(func(x: float) -> void:
			n = x
			queue_redraw(), n, float(v), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size - Vector2(6, 6))
		var pts := VK.cut(r, 0.0, 16.0, 0.0, 0.0)
		VK.fill(self, VK.shift(pts, Vector2(5, 6)), Color(VK.INK, 0.14))
		VK.fill(self, pts, VK.PAPER)
		VK.outline(self, pts, Color(VK.INK, 0.14), 2.0)
		draw_rect(Rect2(0, 0, 6, r.size.y), VK.BLUE)
		var tf := VK.title()
		VKIcons.draw(self, "bag", Rect2(Vector2(18, 14), Vector2(36, 36)), VK.BLUE, VK.PINK)
		VK.text(self, VK.body(), "仓库", 62.0, 24.0, 21, VK.SOFT)
		VK.text(self, tf, "STASH", 62.0, 46.0, 12, VK.MUTE)
		var used := int(roundf(n))
		var full := used >= cap
		VK.text(self, tf, "%d" % used, r.end.x - 52.0, 34.0, 34, VK.RED if full else VK.INK, 2)
		VK.text(self, tf, "/%d" % cap, r.end.x - 48.0, 40.0, 18, VK.SOFT)
		# 一道细条：占了多少
		var bar := Rect2(Vector2(18.0, r.end.y - 22.0), Vector2(r.size.x - 36.0, 10.0))
		VK.fill(self, VK.para(bar, 0.5), Color(VK.INK, 0.1))
		var kk := clampf(n / maxf(float(cap), 1.0), 0.0, 1.0)
		if kk > 0.01:
			VK.fill(self, VK.para(Rect2(bar.position, Vector2(bar.size.x * kk, bar.size.y)), 0.5), VK.PINK if kk > 0.85 else VK.BLUE)


# ====================================================================
# 区块小标题
# ====================================================================

class Head:
	extends Control
	var text := ""
	var en := ""
	var fs := 22
	var h := 38.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func fit() -> void:
		var f := VK.title()
		var w := VK.text_w(f, text, fs) + 46.0 + h * VK.SKEW + h * 0.62
		if en != "":
			w += VK.text_w(f, en, 14) + 18.0
		custom_minimum_size = Vector2(w, h)

	func _draw() -> void:
		var w := VK.head_tab(self, Vector2.ZERO, text, fs, h)
		if en != "":
			VK.text(self, VK.title(), en, w + 8.0, h * 0.5 + 2.0, 14, VK.MUTE)


static func head(text: String, en := "", fs := 22, h := 38.0) -> Control:
	var c := Head.new()
	c.text = text
	c.en = en
	c.fs = fs
	c.h = h
	c.fit()
	return c


# ====================================================================
# 引导气泡（unlock_ui.gd 关卡里「第一次用」的那一行）
# ====================================================================

## 白卡 + 墨色粗边 + 底下一枚指向小三角（像漫画对白框）；左边一枚粉色实心签「新神通」，右上一粒黄绿三角。
## 位置 / 上下浮由调用方每帧摆（它挂在局内 HUD 上，树不暂停）。
class TipBubble:
	extends Control
	var text := ""
	var tag := "新神通"
	var fs := 24
	const PAD := 20.0
	const H := 58.0
	const TRI := 14.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_text(s: String) -> void:
		if s == text:
			return
		text = s
		var tw := VK.text_w(VK.body(), text, fs)
		var gw := VK.text_w(VK.title(), tag, 18) + 28.0 * VK.SKEW * 2.0 + 14.0
		size = Vector2(ceilf(PAD + gw + 14.0 + tw + PAD + H * VK.SKEW * 0.5), H + TRI)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var d := H * VK.SKEW * 0.5
		var cx := w * 0.5
		# 一整圈外形：斜切白框，底边中间伸出一枚小三角
		var pts := PackedVector2Array([Vector2(d, 0.0), Vector2(w, 0.0), Vector2(w - d, H), Vector2(cx + 13.0, H), Vector2(cx - 2.0, H + TRI),
				Vector2(cx - 13.0, H), Vector2(0.0, H)])
		VK.fill(self, VK.shift(pts, Vector2(5, 6)), Color(VK.INK, 0.85))
		VK.fill(self, pts, VK.WHITE)
		VK.outline(self, pts, VK.INK, 3.0)
		# 右上一粒黄绿三角
		VK.fill(self, PackedVector2Array([Vector2(w - 34.0, 4.0), Vector2(w - 7.0, 4.0), Vector2(w - 7.0 - d * 0.36, 25.0)]), VK.LIME)
		var gs := VK.tag(self, Vector2(PAD, H * 0.5 - 14.0), tag, VK.PINK, VK.WHITE, 18, 28.0)
		VK.text(self, VK.body(), text, PAD + gs.x + 14.0, H * 0.5, fs, VK.INK)


## 白卡（PanelContainer 用）：纸白 + 淡墨描边 + 硬投影 + 右上切角
static func card_box(margin := 22.0, cut := 26.0, shadow := Color(VK.INK, 0.14)) -> StyleBox:
	return VK.sbox({"fill": VK.PAPER, "line": Color(VK.INK, 0.12), "line_w": 2.0, "cut": cut, "shadow": shadow, "shadow_off": Vector2(6, 7), "margin": margin})


## 滚动条换成亮底的细条（引擎默认是深灰粗条，压在浅网格底上很扎眼）：淡墨轨道 + 皇家蓝滑块
static func style_scroll(sc: ScrollContainer) -> void:
	var bar := sc.get_v_scroll_bar()
	var track := StyleBoxFlat.new()
	track.bg_color = Color(VK.INK, 0.06)
	track.set_corner_radius_all(4)
	track.content_margin_left = 4.0
	track.content_margin_right = 4.0
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(VK.BLUE, 0.55)
	grab.set_corner_radius_all(4)
	var hot := grab.duplicate() as StyleBoxFlat
	hot.bg_color = VK.BLUE
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("scroll_focus", track)
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", hot)
	bar.add_theme_stylebox_override("grabber_pressed", hot)


## vk_meta.tab 没给「点不了」的样子（引擎默认是一块灰框）：补一个淡灰底 + 浅字
static func tab_disabled_look(b: Button) -> void:
	b.add_theme_stylebox_override("disabled", VK.sbox({"fill": Color("eef1f6"), "line": Color(VK.INK, 0.07), "line_w": 2.0, "skew": VK.SKEW * 0.8}))
	b.add_theme_color_override("font_disabled_color", Color(VK.INK, 0.26))


# ====================================================================
# 详情栏：大图吃掉剩下的高度
# ====================================================================
# 详情栏是「大图 + 名字 + 属性行 + 说明 + 价钱 / 按钮」，东西少的时候中间空一大片。
# 这里先估出除了大图以外的东西有多高，大图就占剩下的（有上下限）——内容少大图就大，内容多大图就让。
# 不用等一帧量真实尺寸：换物品时大图会先小后大地闪一下。

## 一个子节点大概多高：自动换行的 Label 按字体折行算（排版前它自己的最小高度还不准），其余取最小尺寸
static func est_h(c: Control) -> float:
	if c is Label and (c as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
		var l := c as Label
		var f: Font = l.get_theme_font("font")
		var fs: int = l.get_theme_font_size("font_size")
		var fh := f.get_height(fs)
		var w := maxf(l.custom_minimum_size.x, 40.0)
		var lines := ceilf(f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y / fh - 0.05)
		if l.max_lines_visible > 0:
			lines = minf(lines, float(l.max_lines_visible))
		lines = maxf(lines, 1.0)
		var ls := float(l.get_theme_constant("line_spacing"))
		return lines * fh + (lines - 1.0) * ls
	return c.get_combined_minimum_size().y


## 一排按钮（HFlowContainer）在宽 w 里摆开有多高：自己按顺序模拟折行（FlowContainer 的最小高度要等它排过一次才准）
static func flow_h(flow: Container, w: float, hsep: float, vsep: float) -> float:
	var x := 0.0
	var row_h := 0.0
	var total := 0.0
	var any := false
	for c in flow.get_children():
		if c.is_queued_for_deletion() or not (c is Control):
			continue
		var s := (c as Control).get_combined_minimum_size()
		if any and x > 0.0 and x + s.x > w + 0.5:
			total += row_h + vsep
			x = 0.0
			row_h = 0.0
		x += s.x + hsep
		row_h = maxf(row_h, s.y)
		any = true
	return total + row_h


## 大图（box 里的 hero）定高：room = 详情栏里 box 能用的总高，sep = box 的间距。返回大图定完以后还剩多少（负数 = 塞不下）
static func fit_hero(box: Container, hero: Control, room: float, lo: float, hi: float, sep: float) -> float:
	var used := 0.0
	var n := 0
	for c in box.get_children():
		if c == hero or c.is_queued_for_deletion() or not (c is Control):
			continue
		used += est_h(c as Control)
		n += 1
	used += sep * float(n)
	var h := clampf(room - used, lo, hi)
	hero.custom_minimum_size.y = h
	return room - used - h
