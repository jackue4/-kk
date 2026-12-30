extends RefCounted
## 按等级开放那张卡（unlock_ui.gd）的两样小件：区块小标题 head()、关卡里「第一次用」的引导气泡 TipBubble。
## 老商店页的那些部件 2026-12-30 起没人用了，已经删掉；新页面走 scripts/metro/。
## 故意不写 class_name：const PK := preload("res://scripts/vivid/meta_pages_kit.gd")。

const VK := preload("res://scripts/vivid/vk.gd")


## 区块小标题：黑底题签
class Head:
	extends Control
	var text := ""
	var fs := 22
	var h := 38.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func fit() -> void:
		var f := VK.title()
		var w := VK.text_w(f, text, fs) + h * 1.45
		custom_minimum_size = Vector2(w, h)

	func _draw() -> void:
		VK.head_tab(self, Vector2.ZERO, text, fs, h)


static func head(text: String, fs := 22, h := 38.0) -> Control:
	var c := Head.new()
	c.text = text
	c.fs = fs
	c.h = h
	c.fit()
	return c


## 白胶囊 + 底下一枚指向小三角；左边一枚主题蓝小签。
## 位置 / 上下浮由调用方每帧摆（它挂在局内 HUD 上，树不暂停）。
class TipBubble:
	extends Control
	var text := ""
	var tag := "新招数"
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
		var cx := w * 0.5
		var tri := PackedVector2Array([Vector2(cx - 12.0, H - 6.0), Vector2(cx + 12.0, H - 6.0), Vector2(cx, H + TRI - 2.0)])
		var body := VK.rr(Rect2(Vector2.ZERO, Vector2(w, H)), H * 0.5)
		VK.fill(self, VK.shift(body, Vector2.ZERO), Color(VK.INK, 0.4))
		VK.fill(self, VK.shift(tri, Vector2.ZERO), Color(VK.INK, 0.4))
		VK.fill(self, tri, VK.WHITE)
		VK.fill(self, body, VK.WHITE)
		var gs := VK.tag(self, Vector2(PAD, H * 0.5 - 14.0), tag, VK.ACCENT, VK.WHITE, 18, 28.0)
		VK.text(self, VK.body(), text, PAD + gs.x + 14.0, H * 0.5, fs, VK.INK)
