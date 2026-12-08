extends Control
## 演出题字（2026-12-08「晴空漫画」换风格，规范 _tasks/vivid/STYLE.md）：觉醒 / 一线天 / 神龙降世 / 如来神掌 / 雷神冲击帧 / 传承登场
## 原来各自一个竖排的大 Label（毛笔字白边黑字），现在统一成漫画字牌：
##   · 底：一条往右倾的黑色竖签（平行四边形，从上往下「擦」出来）+ 实色硬投影（像漫画贴纸）+ 左边一道传承 / 英雄色的竖条；
##   · 大字：竖排、跟着签的斜度往下错，一个字一个字从大砸下来（得意黑，白字粗墨边），落下那一下一份描边残影往外扩；
##   · 小签（「觉醒」「传承」……）：最后一个字落定后盖上去的粉色斜签；签边上竖着一行英文小字（装饰，不承载信息）；
##   · 全部落定时签后面炸一圈漫画放射线（实心尖刺，不发光）。
## 两种配色：manga = 漫画冲击帧里（觉醒演出那一下整屏黑白）只用黑白两色 —— 白纸帧上是黑签白字，反白帧（inverted）上是白签黑字；
##   颜色回来以后黑签白字 + 粉 / 黄绿 / 本色点缀。用户点名要的黑白漫画冲击帧本身（manga_frame 着色器）不在这里，照旧。
## 时间按真实时间走（演出里有顿帧 / 慢动作）；只在显示期间每帧重画，收起后不画。
## 用法：var t := CineTitle.new(); layer.add_child(t); t.play("神龙降世", {...}); 每帧 t.set_mode(manga, inverted); t.alpha = a; 收：t.out() / t.hide_now()
##   opt：sub（小签字）· en（英文小字）· col（本色）· cx / top / fs（像素；缺省：右侧、竖直居中、字号按字数）· speed（>1 落得更快：冲击帧短的时候用）
## 故意不写 class_name：const CineTitle := preload("res://scripts/vivid/cine_title.gd")。

const VK := preload("res://scripts/vivid/vk.gd")

signal landed(i: int)          # 第 i 个大字落定（小签落定 = -1）：调用方接音效

var text := ""
var sub := ""
var en := ""
var col := Color(1.0, 0.8, 0.4)
var manga := false
var inverted := false
var alpha := 1.0
var _fs := 160.0
var _cx := 0.0
var _top := 0.0
var _speed := 1.0
var _t0 := 0
var _out_t0 := -1
var _out_dur := 0.22
var _landed := -1               # 已经落定了几个（发信号用）
var _sub_landed := false
var _on := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)


## 开始（再调一次 = 从头再来）
func play(s: String, opt := {}) -> void:
	text = s
	sub = str(opt.get("sub", ""))
	en = str(opt.get("en", ""))
	var cv: Variant = opt.get("col")
	if cv is Color:
		col = cv
	manga = bool(opt.get("manga", false))
	inverted = bool(opt.get("inverted", false))
	_speed = maxf(float(opt.get("speed", 1.0)), 0.2)
	var vs := get_viewport_rect().size
	var n := maxi(text.length(), 1)
	_fs = float(opt.get("fs", clampf(vs.y * minf(0.19, 0.7 / float(n)), 48.0, 230.0)))
	var step := _fs * 0.98
	_cx = float(opt.get("cx", vs.x * 0.78))
	_top = float(opt.get("top", (vs.y - step * float(n)) * 0.5))
	alpha = 1.0
	_t0 = Time.get_ticks_msec()
	_out_t0 = -1
	_landed = -1
	_sub_landed = false
	_on = true
	visible = true
	set_process(true)
	queue_redraw()


func set_mode(m: bool, inv: bool) -> void:
	manga = m
	inverted = inv


func shown() -> bool:
	return _on


## 收：整块往上滑一点、淡掉
func out(dur := 0.22) -> void:
	if not _on or _out_t0 >= 0:
		return
	_out_dur = maxf(dur, 0.05)
	_out_t0 = Time.get_ticks_msec()


func hide_now() -> void:
	_on = false
	visible = false
	set_process(false)


func _now() -> float:
	return float(Time.get_ticks_msec() - _t0) * 0.001 * _speed


func _process(_dt: float) -> void:
	if not _on:
		return
	if _out_t0 >= 0 and float(Time.get_ticks_msec() - _out_t0) * 0.001 >= _out_dur:
		hide_now()
		return
	var t := _now()
	var n := text.length()
	for i in n:
		if i > _landed and t >= _char_t0(i) + 0.15:
			_landed = i
			landed.emit(i)
	if sub != "" and not _sub_landed and t >= _sub_t0() + 0.12:
		_sub_landed = true
		landed.emit(-1)
	queue_redraw()


# ---------- 时间轴（按 _speed 缩放后的秒）----------
func _step() -> float:
	return clampf(0.3 / float(maxi(text.length(), 1)), 0.045, 0.075)


func _char_t0(i: int) -> float:
	return 0.07 + _step() * float(i)


func _sub_t0() -> float:
	return _char_t0(maxi(text.length() - 1, 0)) + 0.14


static func _back(u: float) -> float:
	# 带过冲的缓出（砸下来略压过头再回来）
	u = clampf(u, 0.0, 1.0)
	var c1 := 1.9
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(u - 1.0, 3.0) + c1 * pow(u - 1.0, 2.0)


static func _expo(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 1.0 - pow(2.0, -10.0 * u) if u < 1.0 else 1.0


# ---------- 画 ----------
## 字的中心（第 i 个）：跟着签的斜度往下错（越往下越靠左）
func _char_c(i: int) -> Vector2:
	var step := _fs * 0.98
	var y := _top + step * (float(i) + 0.5)
	var mid := _top + step * float(text.length()) * 0.5
	return Vector2(_cx + (mid - y) * 0.12, y)


func _draw() -> void:
	if not _on or text == "":
		return
	var t := _now()
	var a := alpha
	var lift := 0.0
	if _out_t0 >= 0:
		var u := clampf(float(Time.get_ticks_msec() - _out_t0) * 0.001 / _out_dur, 0.0, 1.0)
		a *= 1.0 - u * u
		lift = -_fs * 0.18 * u
	if a <= 0.01:
		return
	draw_set_transform(Vector2(0.0, lift), 0.0, Vector2.ONE)
	var n := text.length()
	var step := _fs * 0.98
	# 配色
	var ink := Color(0.03, 0.03, 0.045)
	var paper := Color(1, 1, 1)
	var sign_c := ink
	var fg := paper
	var oc := ink
	var stripe := col
	var shadow := Color(col.darkened(0.25), 0.95)
	var ghost := VK.LIME
	var tag_bg := VK.PINK
	var tag_fg := paper
	var deco := Color(1, 1, 1, 0.72)
	if manga:
		if inverted:
			sign_c = paper
			fg = ink
			oc = paper
			stripe = ink
			shadow = Color(0.5, 0.5, 0.5, 0.0)
			ghost = paper
			tag_bg = ink
			tag_fg = paper
			deco = Color(paper, 0.8)
		else:
			sign_c = ink
			fg = paper
			oc = ink
			stripe = paper
			shadow = Color(ink, 0.0)
			ghost = ink
			tag_bg = paper
			tag_fg = ink
			deco = Color(ink, 0.8)
	# 签：从上往下擦出来（0.16 秒）
	var top := _top - _fs * 0.34
	var full_h := step * float(n) + _fs * 0.68
	var e := _expo(t / 0.16)
	var h := full_h * e
	var w := _fs * 1.36
	var k := 0.12
	var mid := _top + step * float(n) * 0.5
	var xc_top := _cx + (mid - top) * k
	var xc_bot := _cx + (mid - (top + h)) * k
	var sign_pts := PackedVector2Array([Vector2(xc_top - w * 0.5, top), Vector2(xc_top + w * 0.5, top),
			Vector2(xc_bot + w * 0.5, top + h), Vector2(xc_bot - w * 0.5, top + h)])
	# 全部落定：签后面一圈漫画放射线
	var t_all := _char_t0(n - 1) + 0.12
	if t > t_all and t < t_all + 0.55:
		_burst(Vector2(_cx, mid), (t - t_all) / 0.55, Color(col if not manga else (ink if not inverted else paper), a))
	if h > 2.0:
		if shadow.a > 0.0:
			VK.fill(self, VK.shift(sign_pts, Vector2(_fs * 0.07, _fs * 0.08)), Color(shadow, shadow.a * a))
		VK.fill(self, sign_pts, Color(sign_c, 0.94 * a))
		# 左边一道本色竖条 + 签顶两道粉 / 黄绿斜块
		var sw := _fs * 0.07
		VK.fill(self, PackedVector2Array([sign_pts[0], sign_pts[0] + Vector2(sw, 0.0), sign_pts[3] + Vector2(sw, 0.0), sign_pts[3]]), Color(stripe, a))
		if not manga:
			var bx := sign_pts[1].x + _fs * 0.06
			var bh := _fs * 0.42
			VK.fill(self, VK.para(Rect2(Vector2(bx, top), Vector2(_fs * 0.1 + bh * 0.45, bh)), 0.45), Color(VK.PINK, a))
			VK.fill(self, VK.para(Rect2(Vector2(bx + _fs * 0.13, top), Vector2(_fs * 0.06 + bh * 0.45, bh)), 0.45), Color(VK.LIME, a))
			# 签底一片渐大的网点（漫画半调）
			var hr := Rect2(Vector2(minf(sign_pts[3].x, sign_pts[2].x) + sw, top + h - _fs * 0.9), Vector2(w - sw, _fs * 0.85))
			if h > full_h * 0.9:
				VK.halftone(self, hr, maxf(_fs * 0.09, 6.0), Color(1, 1, 1, 0.1 * a), false)
	# 英文小字：竖着贴在签的右边
	if en != "" and e > 0.6:
		var ef := maxi(int(_fs * 0.12), 13)
		var ep := sign_pts[1] + Vector2(_fs * 0.08, _fs * 0.62)
		draw_set_transform(ep + Vector2(0.0, lift), PI * 0.5, Vector2.ONE)
		VK.text(self, VK.title(), en, 0.0, 0.0, ef, Color(deco, deco.a * a), 0, 3 if not manga else 0, ink)
		draw_set_transform(Vector2(0.0, lift), 0.0, Vector2.ONE)
	# 大字：逐个砸下来（2.1 倍 → 原样，过冲），落下那一下描边残影往外扩
	var f := VK.title()
	var fsz := int(_fs)
	var ow := maxi(int(_fs * 0.1), 5)
	for i in n:
		var u := (t - _char_t0(i)) / 0.17
		if u <= 0.0:
			continue
		var c := _char_c(i)
		var sc := lerpf(2.1, 1.0, _back(u))
		var ca := clampf(u * 3.2, 0.0, 1.0) * a
		var ch := text.substr(i, 1)
		# 残影先画（压在字下面，只从字外面露出来）
		var g := (t - _char_t0(i) - 0.12) / 0.34
		if g > 0.0 and g < 1.0:
			var gs := 1.0 + 0.5 * (1.0 - pow(1.0 - g, 3.0))
			draw_set_transform(c + Vector2(0.0, lift), 0.0, Vector2(gs, gs))
			draw_string_outline(f, Vector2(-VK.text_w(f, ch, fsz) * 0.5, (f.get_ascent(fsz) - f.get_descent(fsz)) * 0.5), ch,
					HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, 5, Color(ghost, 0.9 * (1.0 - g) * a))
		draw_set_transform(c + Vector2(0.0, lift), 0.0, Vector2(sc, sc))
		VK.text(self, f, ch, 0.0, 0.0, fsz, Color(fg, ca), 1, ow, Color(oc, ca))
	draw_set_transform(Vector2(0.0, lift), 0.0, Vector2.ONE)
	# 小签：最后一个字落定后盖上去（左上角，压住签边）
	if sub != "":
		var su := (t - _sub_t0()) / 0.16
		if su > 0.0:
			var sfs := int(clampf(_fs * 0.28, 22.0, 60.0))
			var hh := float(sfs) + 16.0
			var sw2 := VK.text_w(f, sub, sfs) + hh * VK.SKEW * 2.0 + 22.0
			var sc2 := lerpf(1.8, 1.0, _back(su))
			var sp := sign_pts[0] + Vector2(-sw2 * 0.55, _fs * 0.05)
			var r := Rect2(-Vector2(sw2, hh) * 0.5, Vector2(sw2, hh))
			draw_set_transform(sp + Vector2(sw2, hh) * 0.5 + Vector2(0.0, lift), -0.05, Vector2(sc2, sc2))
			var sa := clampf(su * 3.0, 0.0, 1.0) * a
			VK.fill(self, VK.shift(VK.para(r), Vector2(4.0, 5.0)), Color(ink if not (manga and inverted) else paper, 0.8 * sa))
			VK.fill(self, VK.para(r), Color(tag_bg, sa))
			if not manga:
				var br := r.end - Vector2(hh * VK.SKEW, 0.0)
				VK.fill(self, PackedVector2Array([br, br - Vector2(14.0, 0.0), br + Vector2(VK.SKEW * 14.0, -14.0)]), Color(VK.LIME, sa))
			VK.text(self, f, sub, 0.0, 0.0, sfs, Color(tag_fg, sa), 1)
			draw_set_transform(Vector2(0.0, lift), 0.0, Vector2.ONE)


## 漫画放射线：一圈实心尖刺从签后面往外冲、淡掉（u 0 → 1）
func _burst(c: Vector2, u: float, bc: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(text)
	var e := 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 2.4)
	var n := 16
	for i in n:
		var ang := TAU * float(i) / float(n) + rng.randf_range(-0.1, 0.1)
		var r0 := lerpf(_fs * 0.6, _fs * 1.4, e)
		var r1 := lerpf(_fs * 0.9, _fs * rng.randf_range(2.2, 3.0), e)
		var wd := rng.randf_range(0.03, 0.06) * (1.0 - u * 0.5)
		var p0 := c + Vector2.from_angle(ang - wd) * r0
		var p1 := c + Vector2.from_angle(ang + wd) * r0
		var p2 := c + Vector2.from_angle(ang) * r1
		draw_colored_polygon(PackedVector2Array([p0, p2, p1]), Color(bc, bc.a * 0.85 * (1.0 - u)))
