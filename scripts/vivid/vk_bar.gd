extends Control
## 「晴空漫画」的条（气血 / 灵力 / 修为 / Boss 血 / 读条）：斜切的平行四边形，粗墨边（格斗游戏血条那种），填充带上亮下暗两段色、
## 一道高光、前沿一条黄绿；掉血时后面留一截白色慢慢收（lag），整条闪一下；可分格（segs）。
## 用法：var b := VKBar.new(); b.col = VK.PINK; b.size = Vector2(300, 22); add_child(b); b.set_value(0.7)
## mirror = 从右往左填（对面的血条）。text_l / text_r 写在条里（左 / 右）。
## 故意不写 class_name：const VKBar := preload("res://scripts/vivid/vk_bar.gd")。

const VK := preload("res://scripts/vivid/vk.gd")

var k := 1.0
var lag := 1.0
var col := VK.BLUE
var col_hi := Color(0, 0, 0, 0)        # 上半段的亮色（不给 = col 提亮）
var track := Color(0.07, 0.08, 0.13, 0.82)
var edge := VK.INK
var edge_w := 3.0
var segs := 0
var skew := VK.SKEW
var tip := VK.LIME
var lag_col := Color(1.0, 1.0, 1.0, 0.92)
var mirror := false
var text_l := ""
var text_r := ""
var text_fs := 0
var text_col := VK.WHITE
var font: Font
var sheen := true                      # 填充里慢慢扫过的一道斜光
var pulse := 0.0                       # >0：整条呼吸（满了 / 危险）
var _flash := 0.0
var _hold := 0.0
var _t := 0.0
var _fresh := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font == null:
		font = VK.title()


func set_value(v: float, flash_on_drop := true) -> void:
	v = clampf(v, 0.0, 1.0)
	if _fresh:
		_fresh = false
		snap(v)
		return
	if v < k - 0.002:
		if flash_on_drop:
			_flash = 1.0
		_hold = 0.35
		lag = maxf(lag, k)
	elif v > k:
		if lag < v:
			lag = v
	k = v
	queue_redraw()


## 直接定到 v（不留白、不闪：刚建好 / 换场）
func snap(v: float) -> void:
	k = clampf(v, 0.0, 1.0)
	lag = k
	_hold = 0.0
	queue_redraw()


func flash(a := 1.0) -> void:
	_flash = maxf(_flash, a)


func _process(dt: float) -> void:
	_t += dt
	if _hold > 0.0:
		_hold -= dt
	elif lag > k:
		lag = maxf(k, lag - dt * maxf(0.6, (lag - k) * 3.0))
	_flash = maxf(_flash - dt * 3.2, 0.0)
	queue_redraw()


func _span(r: Rect2, a: float, b: float) -> PackedVector2Array:
	# 条里 [a, b] 这一段（0..1），跟着斜边走
	var d := r.size.y * skew
	var w := r.size.x - d
	if mirror:
		var na := 1.0 - b
		b = 1.0 - a
		a = na
	var xa := r.position.x + w * a
	var xb := r.position.x + w * b
	return PackedVector2Array([Vector2(xa + d, r.position.y), Vector2(xb + d, r.position.y), Vector2(xb, r.end.y), Vector2(xa, r.end.y)])


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	var outer := VK.para(full, skew)
	# 粗墨边 = 外面一圈墨色底，里面再收
	VK.fill(self, outer, edge)
	var r := full.grow(-edge_w)
	r.position.x += edge_w * skew * 0.5
	var inner := VK.para(r, skew)
	VK.fill(self, inner, track, false)
	var kk := clampf(k, 0.0, 1.0)
	if lag > kk + 0.001:
		VK.fill(self, _span(r, kk, clampf(lag, 0.0, 1.0)), lag_col, false)
	if kk > 0.001:
		var fp := _span(r, 0.0, kk)
		var hi := col_hi if col_hi.a > 0.0 else col.lightened(0.28)
		var lo := col
		if pulse > 0.0:
			var p := 0.5 + 0.5 * sin(_t * 7.0)
			hi = hi.lerp(VK.WHITE, 0.25 * p * pulse)
			lo = lo.lerp(VK.WHITE, 0.15 * p * pulse)
		VK.fill(self, fp, lo, false)
		# 上半段（按整条的斜率截出来，和填充求交）
		VK.fill_clip(self, VK.para(Rect2(r.position - Vector2(r.size.y * skew * 0.5, 0.0), Vector2(r.size.x + r.size.y, r.size.y * 0.48)), skew), fp, hi)
		# 一道高光
		if r.size.y >= 10.0:
			VK.fill_clip(self, VK.para(Rect2(r.position + Vector2(0.0, r.size.y * 0.14), Vector2(r.size.x + r.size.y, maxf(r.size.y * 0.14, 1.5))), skew), fp, Color(1, 1, 1, 0.42))
		# 慢慢扫过的斜光
		if sheen:
			var sx := fmod(_t * 0.42, 1.7) * (r.size.x + 80.0) - 40.0
			var g := PackedVector2Array([Vector2(sx, r.end.y), Vector2(sx + r.size.y * 0.8, r.position.y), Vector2(sx + r.size.y * 0.8 + 14.0, r.position.y), Vector2(sx + 14.0, r.end.y)])
			VK.fill_clip(self, g, fp, Color(1, 1, 1, 0.22))
		# 前沿一条黄绿
		if tip.a > 0.0 and kk < 0.999:
			var tw := clampf(r.size.y * 0.32, 2.0, 5.0) / maxf(r.size.x, 1.0)
			VK.fill(self, _span(r, maxf(kk - tw, 0.0), kk), tip, false)
	# 分格
	if segs > 1:
		for i in range(1, segs):
			var u := float(i) / float(segs)
			var sp := _span(r, u, u)
			draw_line(sp[0], sp[3], Color(edge, 0.85), maxf(edge_w * 0.7, 1.5), true)
	if _flash > 0.0:
		VK.fill(self, inner, Color(1, 1, 1, 0.55 * _flash), false)
	# 字
	var fs := text_fs if text_fs > 0 else int(clampf(size.y * 0.62, 11.0, 26.0))
	if text_l != "":
		VK.text(self, font, text_l, r.position.x + r.size.y * skew + 8.0, full.get_center().y, fs, text_col, 0, 4, VK.INK)
	if text_r != "":
		VK.text(self, font, text_r, r.end.x - 8.0, full.get_center().y, fs, text_col, 2, 4, VK.INK)
