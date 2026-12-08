extends RefCounted
## 「晴空漫画」的界面动效。参考远光 84 的界面动效分享（用户发的视频）：
##   · 色块擦入：一块荧光色平行四边形从左扫过去盖住，盖满那一下内容出现，色块再往右缩走（卡片 / 页签进场）
##   · 菱形大转场：一圈圈黄绿 / 墨色菱形从中心炸开盖满屏幕，换好画面再从中心掏空露出来（开全屏页、进关、结算）
##   · 大字砸进来：一个字一个字从大缩到原样、带描边残影（「撤离成功」「境界突破」）
##   · 同心圆扩散：人物 / 徽记身后一圈圈环往外扩
## 界面开着时树常是暂停的：这里的补间一律 TWEEN_PAUSE_PROCESS，临时节点 PROCESS_MODE_ALWAYS。
## 故意不写 class_name：const VKFx := preload("res://scripts/vivid/vk_fx.gd")。

const VK := preload("res://scripts/vivid/vk.gd")


static func tween(n: Node) -> Tween:
	return n.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)


## 弹一下（选中 / 到账）
static func pop(c: Control, k := 1.12, dur := 0.24) -> void:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(k, k)
	tween(c).tween_property(c, "scale", Vector2.ONE, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 从 off 处滑到原位（带一点过冲）并淡入。位置由调用方先摆好；容器里的孩子别用
static func slide_in(c: Control, off: Vector2, delay := 0.0, dur := 0.34) -> void:
	var to := c.position
	c.position = to + off
	c.modulate.a = 0.0
	var t := tween(c)
	t.set_parallel(true)
	t.tween_property(c, "position", to, dur).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, dur * 0.6).set_delay(delay)


static func fade_in(c: CanvasItem, delay := 0.0, dur := 0.22) -> void:
	c.modulate.a = 0.0
	tween(c).tween_property(c, "modulate:a", 1.0, dur).set_delay(delay)


## 一格格冒出来：从 0.55 倍弹到原样（格子 / 列表项）
static func cascade(items: Array, step := 0.022, delay := 0.0, from_k := 0.55) -> void:
	var i := 0
	for it: Variant in items:
		var c := it as Control
		if c == null:
			continue
		c.pivot_offset = (c.size if c.size.x > 1.0 else c.custom_minimum_size) * 0.5
		c.scale = Vector2(from_k, from_k)
		c.modulate.a = 0.0
		var d := delay + minf(float(i) * step, 0.45)
		var t := tween(c)
		t.set_parallel(true)
		t.tween_property(c, "scale", Vector2.ONE, 0.26).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(c, "modulate:a", 1.0, 0.12).set_delay(d)
		i += 1


## 横着拉出来（scale.x 0 → 1，从左边长出来）：条 / 题签
static func stretch_in(c: Control, delay := 0.0, dur := 0.3) -> void:
	c.pivot_offset = Vector2(0.0, c.size.y * 0.5)
	c.scale = Vector2(0.0, 1.0)
	tween(c).tween_property(c, "scale", Vector2.ONE, dur).set_delay(delay).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)


## 数字滚到新值
static func roll(l: Label, from: float, to: float, fmt: Callable, dur := 0.5) -> void:
	if is_equal_approx(from, to):
		l.text = str(fmt.call(to))
		return
	tween(l).tween_method(func(v: float) -> void: l.text = str(fmt.call(v)), from, to, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	pop(l, 1.2)


## 盖章：从 k 倍大砸到原样（过冲），同时一份描边残影往外扩散淡掉（只对 Label 加残影）
static func stamp(c: Control, delay := 0.0, k := 1.9, ghost_col := VK.PINK) -> void:
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(k, k)
	c.modulate.a = 0.0
	var t := tween(c)
	t.set_parallel(true)
	t.tween_property(c, "scale", Vector2.ONE, 0.26).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, 0.08).set_delay(delay)
	if c is Label and c.get_parent() != null:
		var l := c as Label
		var g := l.duplicate() as Label
		g.add_theme_color_override("font_color", Color(0, 0, 0, 0))
		g.add_theme_color_override("font_outline_color", ghost_col)
		g.add_theme_constant_override("outline_size", 4)
		g.modulate.a = 0.0
		l.get_parent().add_child(g)
		g.position = l.position
		g.size = l.size
		g.pivot_offset = l.size * 0.5
		var tg := tween(g)
		tg.set_parallel(true)
		tg.tween_property(g, "modulate:a", 0.9, 0.04).set_delay(delay + 0.18)
		tg.tween_property(g, "scale", Vector2(1.45, 1.45), 0.42).set_delay(delay + 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tg.tween_property(g, "modulate:a", 0.0, 0.36).set_delay(delay + 0.24)
		tg.chain().tween_callback(g.queue_free)


## 色块擦入：一块 col 色的平行四边形从左扫过 c 的范围，盖满时 c 出现，色块再往右缩走。
## 盖板挂在 c 的父节点上（top_level，不进容器排版），不用改 c 的结构
static func wipe(c: Control, col := VK.LIME, delay := 0.0, dur := 0.36) -> void:
	var host := c.get_parent() as CanvasItem
	if host == null:
		fade_in(c, delay, dur * 0.5)
		return
	c.modulate.a = 0.0
	var cover := _Wipe.new()
	cover.col = col
	cover.target = c
	cover.top_level = true
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(cover)
	var t := tween(cover)
	t.tween_interval(delay)
	t.tween_method(cover.set_p, 0.0, 1.0, dur * 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void:
		if is_instance_valid(c):
			c.modulate.a = 1.0)
	t.tween_method(cover.set_p, 1.0, 2.0, dur * 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_callback(cover.queue_free)


class _Wipe:
	extends Control
	var col := Color.WHITE
	var target: Control
	var p := 0.0

	func set_p(v: float) -> void:
		p = v
		if is_instance_valid(target):
			var gr := target.get_global_rect()
			global_position = gr.position
			size = gr.size
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var k := 0.21
		var d := r.size.y * k
		var a := 0.0
		var b := 0.0
		if p <= 1.0:
			b = p
		else:
			a = p - 1.0
			b = 1.0
		var x0 := lerpf(-d, r.size.x, a)
		var x1 := lerpf(0.0, r.size.x + d, b)
		if x1 - x0 < 1.0:
			return
		var pts := PackedVector2Array([Vector2(x0 + d, 0.0), Vector2(x1, 0.0), Vector2(x1 - d, r.size.y), Vector2(x0, r.size.y)])
		draw_colored_polygon(pts, col)
		var stripe := PackedVector2Array([Vector2(x1 - d * 0.0 - 10.0, 0.0), Vector2(x1, 0.0), Vector2(x1 - d, r.size.y), Vector2(x1 - d - 10.0, r.size.y)])
		draw_colored_polygon(stripe, col.darkened(0.25))


## 同心圆扩散：在 host 的局部坐标 c 处，一圈圈环往外扩（n 圈，错开 gap 秒）
static func rings(host: Control, c: Vector2, col := VK.BLUE, r0 := 30.0, r1 := 220.0, n := 3, gap := 0.18, dur := 0.9, w := 6.0) -> void:
	var fx := _Rings.new()
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.process_mode = Node.PROCESS_MODE_ALWAYS
	fx.c = c
	fx.col = col
	fx.r0 = r0
	fx.r1 = r1
	fx.n = n
	fx.gap = gap
	fx.dur = dur
	fx.w = w
	host.add_child(fx)


class _Rings:
	extends Control
	var c := Vector2.ZERO
	var col := Color.WHITE
	var r0 := 30.0
	var r1 := 200.0
	var n := 3
	var gap := 0.18
	var dur := 0.9
	var w := 6.0
	var t := 0.0

	func _process(dt: float) -> void:
		t += dt
		if t > dur + gap * float(n):
			queue_free()
		queue_redraw()

	func _draw() -> void:
		for i in n:
			var u := (t - gap * float(i)) / dur
			if u <= 0.0 or u >= 1.0:
				continue
			var e := 1.0 - pow(1.0 - u, 3.0)
			draw_arc(c, lerpf(r0, r1, e), 0.0, TAU, 72, Color(col, col.a * (1.0 - u)), w * (1.0 - u * 0.6), true)


## 漫画放射线（庆祝 / 冲击）：从 c 往外一圈尖刺，转一点、淡掉
static func burst(host: Control, c: Vector2, col := VK.YELLOW, r0 := 60.0, r1 := 420.0, n := 22, dur := 0.7) -> void:
	var fx := _Burst.new()
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.process_mode = Node.PROCESS_MODE_ALWAYS
	fx.c = c
	fx.col = col
	fx.r0 = r0
	fx.r1 = r1
	fx.n = n
	fx.dur = dur
	host.add_child(fx)


class _Burst:
	extends Control
	var c := Vector2.ZERO
	var col := Color.WHITE
	var r0 := 60.0
	var r1 := 400.0
	var n := 22
	var dur := 0.7
	var t := 0.0
	var seed_ := randi()

	func _process(dt: float) -> void:
		t += dt
		if t > dur:
			queue_free()
		queue_redraw()

	func _draw() -> void:
		var u := t / dur
		var e := 1.0 - pow(1.0 - u, 2.5)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_
		for i in n:
			var a := TAU * float(i) / float(n) + rng.randf_range(-0.08, 0.08) + u * 0.15
			var len_k := rng.randf_range(0.6, 1.0)
			var ri := lerpf(r0, r1 * 0.55, e)
			var ro := lerpf(r0 * 1.4, r1 * len_k, e)
			var wd := rng.randf_range(0.025, 0.05) * (1.0 - u * 0.5)
			var p0 := c + Vector2.from_angle(a - wd) * ri
			var p1 := c + Vector2.from_angle(a + wd) * ri
			var p2 := c + Vector2.from_angle(a) * ro
			draw_colored_polygon(PackedVector2Array([p0, p2, p1]), Color(col, col.a * (1.0 - u)))


## 一行大字逐个砸进来（带描边残影）。host 局部坐标里以 center 为中心排开；返回这些字的父节点（调用方可以之后淡掉 / 删掉）
static func kinetic(host: Control, s: String, center: Vector2, fs := 96, col := VK.WHITE, oc := VK.INK, ow := 14, step := 0.07, delay := 0.0, ghost := VK.LIME) -> Control:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(box)
	var f := VK.title()
	var total := VK.text_w(f, s, fs)
	var x := center.x - total * 0.5
	var i := 0
	for ch in s:
		var w := VK.text_w(f, ch, fs)
		var l := VK.label(ch, fs, col, true)
		VK.outlined(l, ow, oc)
		box.add_child(l)
		l.size = l.get_minimum_size()
		l.position = Vector2(x + (w - l.size.x) * 0.5, center.y - l.size.y * 0.5)
		stamp(l, delay + step * float(i), 2.2, ghost)
		x += w
		i += 1
	return box


## 全屏菱形转场（远光 84 那种）：一圈圈黄绿 / 墨色菱形从中心炸开盖满屏幕 → on_covered（这时换画面）→ 从中心掏空露出新画面。
## parent：挂在哪（一般是当前场景根或 CanvasLayer 里的界面）。返回转场节点
static func transition(parent: Node, on_covered: Callable, cols: Array = [], dur_in := 0.42, hold := 0.06, dur_out := 0.5) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 120
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(layer)
	var d := _Diamond.new()
	d.cols = cols if not cols.is_empty() else [VK.LIME, VK.INK, VK.BLUE]
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(d)
	var t := layer.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t.tween_method(d.set_p, 0.0, 1.0, dur_in).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void:
		if on_covered.is_valid():
			on_covered.call())
	t.tween_interval(hold)
	t.tween_method(d.set_p, 1.0, 2.0, dur_out).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(layer.queue_free)
	return layer


class _Diamond:
	extends Control
	var cols: Array = []
	var p := 0.0

	func set_p(v: float) -> void:
		p = v
		mouse_filter = Control.MOUSE_FILTER_STOP if v < 1.6 else Control.MOUSE_FILTER_IGNORE
		queue_redraw()

	func _diamond(c: Vector2, r: float, sx: float) -> PackedVector2Array:
		return PackedVector2Array([c + Vector2(0.0, -r), c + Vector2(r * sx, 0.0), c + Vector2(0.0, r), c - Vector2(r * sx, 0.0)])

	## 外菱形和内菱形之间的一圈（四块梯形）
	func _band(c: Vector2, ro: float, ri: float, sx: float, col: Color) -> void:
		if ro <= 0.5 or col.a <= 0.0:
			return
		var o := _diamond(c, ro, sx)
		if ri <= 0.5:
			draw_colored_polygon(o, col)
			return
		var i := _diamond(c, ri, sx)
		for k in 4:
			draw_colored_polygon(PackedVector2Array([o[k], o[(k + 1) % 4], i[(k + 1) % 4], i[k]]), col)

	func _draw() -> void:
		var s := size
		var c := s * 0.5
		var sx := 1.35
		var full := (s.x * 0.5) / sx + s.y * 0.5 + 40.0       # 菱形半径到多大能盖满屏幕
		var n := cols.size()
		if p <= 1.0:
			# 盖：一圈圈从中心长出来，外圈先到、内圈追着填满
			for k in n:
				var lag := float(k) * 0.16
				var u := clampf((p - lag) / maxf(1.0 - lag, 0.01), 0.0, 1.0)
				var e := 1.0 - pow(1.0 - u, 2.0)
				var col: Color = cols[k]
				var ro := e * full * (1.0 - float(k) * 0.0)
				var ri := e * full * 0.55 if k < n - 1 else 0.0
				if p >= 0.999:
					ri = 0.0
				_band(c, ro, ri, sx, col)
			# 一圈黄绿描边跟着最外沿
			var e0 := 1.0 - pow(1.0 - clampf(p, 0.0, 1.0), 2.0)
			if p < 0.999:
				var o := _diamond(c, e0 * full + 18.0, sx)
				o.append(o[0])
				draw_polyline(o, cols[0] as Color, 10.0, true)
		else:
			# 掏：中心挖出一个菱形洞越来越大，几层颜色错开退走
			var q := p - 1.0
			for k in n:
				var lag := float(n - 1 - k) * 0.12
				var u := clampf((q - lag) / maxf(1.0 - lag, 0.01), 0.0, 1.0)
				var e := u * u * (3.0 - 2.0 * u)
				var col: Color = cols[k]
				var ri := e * full * 1.05
				_band(c, full * 1.1, ri, sx, col)
