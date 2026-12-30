extends Control
## 上古传承 · 启灵页的 2D 特效层：放射光 / 光柱 / 柔光 / 冲击波圈 / 火星 / 金粉 + 结果标签（印章、大名字、觉醒四颗珠）。
## 翻牌和爆光由 page_draw3d.gd 按 3D 台子的节拍调这里。
##
## 自己是页里一块铺满的 Control，从下到上四层：
##   dim（压暗底下的页）→ back（卡后面：光柱 + 放射光 shaders/inherit_rays.gdshader + 柔光绽开）→ stage（翻的卡挂这儿）→ front（卡前面：冲击波圈、火星、金粉；加色）
## 屏幕震动只震 shake_root（页自己的根），不震壳的顶栏 / 页签。大颗粒子走壳的 burst（它画在最上层）。
## 时间：wait() 等的是自己每帧发的 frame 信号——页被关掉 / 换页时这块跟着没了，挂着的协程就不会再醒（不会报「实例没了」）。
## 主要接口（坐标都是 stage 的本地坐标 = 页坐标）：
##   stamp(center, outcome, tier, s, sound, text, left) / title(center, text, col, fs) / pips(center, aw_from, aw_to, tier, s)   结果标签（都是自己画的 Control）
##   rays(pos, tier, power, reach, dur) / pillar(pos, col, a, dur) / ring(...) / bloom(...) / sparks(...) / dust(...) / shake(amp) / set_dim(a, dur)
## 故意不写 class_name。

signal frame(dt: float)

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const RAYS_SHADER := "res://shaders/inherit_rays.gdshader"
const NOISE_PATH := "res://fx/cine/cine_noise.png"
const GLOW_PATH := "res://assets/inherit/glow.png"
const SPARK_PATH := "res://assets/inherit/sparkle.png"
const STAMP_RED := Color(0.86, 0.22, 0.16)
const STAMP_SLATE := Color(0.26, 0.28, 0.34)

var shell
var shake_root: Control
var lite := false
var skip := false                  # 十连点一下跳过：可跳的 wait 立刻返回
var hurry := false                 # 点了一下「快进这一段」：憋劲（build）马上收、单张揭晓里的停顿缩短（每段开始时页里清掉）
var ff := false                    # 点了两下「直接看结果」：所有 wait 立刻返回、憋劲 / 慢动作都不要（演出跑完前页里不清）
var no_flash := false              # 这一下爆光别闪全屏（十连里只有最好的那一张闪；记忆：平时别用全屏闪）
var time_k := 1.0                  # 自己这些特效的时间倍率（神阶的慢动作）

var dim: ColorRect
var back: Control
var stage: Control
var front: Control

var _t := 0.0
var _shake := 0.0
var _rays: ColorRect
var _rays_mat: ShaderMaterial
var _rays_pos := Vector2.ZERO
var _rp := 0.0                     # 放射光浓淡
var _rr := 0.6                     # 伸多远
var _rays_t := 0.0
var _rays_spin := 0.035
var _rays_rot := 0.0
var _pillar_a := 0.0
var _pillar_col := Color.WHITE
var _pillar_pos := Vector2.ZERO
var _rings: Array = []             # [pos, col, r0, r1, age, dur, w]
var _blooms: Array = []            # [pos, col, r0, r1, age, dur]：一团柔光推开（卡后面）
var _parts: Array = []             # [pos, vel, life, max, col, size, kind, seed]
var _glow_tex: Texture2D
var _live: Array = []              # 每帧要重画的标签（大名字一个字一个字弹）
var _spark_tex: Texture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim = ColorRect.new()
	dim.color = Color(0.015, 0.012, 0.022, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	back = Control.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.material = add
	back.draw.connect(_draw_back)
	add_child(back)
	_rays = ColorRect.new()
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rays_mat = ShaderMaterial.new()
	_rays_mat.shader = load(RAYS_SHADER) as Shader
	_rays_mat.set_shader_parameter("noise_tex", load(NOISE_PATH))
	_rays.material = _rays_mat
	_rays.visible = false
	back.add_child(_rays)
	stage = Control.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	front = Control.new()
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.material = add
	front.draw.connect(_draw_front)
	add_child(front)
	_glow_tex = load(GLOW_PATH) as Texture2D if ResourceLoader.exists(GLOW_PATH) else null
	_spark_tex = load(SPARK_PATH) as Texture2D if ResourceLoader.exists(SPARK_PATH) else null
	resized.connect(_fit)


func _fit() -> void:
	for c: Control in [dim, back, stage, front]:
		c.position = Vector2.ZERO
		c.size = size


## 手机 / 网页档少放粒子
func cap() -> float:
	return 0.5 if lite else 1.0


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	frame.emit(dt)
	dim.visible = dim.color.a > 0.003          # 全透明时别画（整屏一块混合层）
	var fdt := dt * time_k
	_t += fdt
	# 震：只震页自己的根
	if _shake > 0.0 and is_instance_valid(shake_root):
		_shake = maxf(_shake - dt * 2.8, 0.0)
		var a := _shake * _shake * 26.0
		shake_root.position = Vector2(randf_range(-a, a), randf_range(-a, a))
		if _shake <= 0.0:
			shake_root.position = Vector2.ZERO
	# 放射光
	if _rp > 0.002:
		_rays.visible = true
		_rays_t += fdt
		_rays_rot += fdt * _rays_spin
		var s := minf(size.x, size.y) * 1.5
		_rays.size = Vector2(s, s)
		_rays.position = _rays_pos - _rays.size * 0.5
		_rays_mat.set_shader_parameter("t", _rays_t)
		_rays_mat.set_shader_parameter("power", _rp)
		_rays_mat.set_shader_parameter("reach", _rr)
		_rays_mat.set_shader_parameter("rot", _rays_rot)
	else:
		_rays.visible = false
	# 冲击波圈 / 柔光 / 粒子
	for i in range(_rings.size() - 1, -1, -1):
		var r: Array = _rings[i]
		r[4] = float(r[4]) + fdt
		if float(r[4]) >= float(r[5]):
			_rings.remove_at(i)
	for i in range(_blooms.size() - 1, -1, -1):
		var bl: Array = _blooms[i]
		bl[4] = float(bl[4]) + fdt
		if float(bl[4]) >= float(bl[5]):
			_blooms.remove_at(i)
	for i in range(_parts.size() - 1, -1, -1):
		var p: Array = _parts[i]
		p[2] = float(p[2]) - fdt
		if float(p[2]) <= 0.0:
			_parts.remove_at(i)
			continue
		var pos: Vector2 = p[0]
		var v: Vector2 = p[1]
		match str(p[6]):
			"dust":
				v.x += sin(_t * 2.0 + float(p[7]) * 7.0) * 18.0 * fdt
				v *= exp(-0.6 * fdt)
			_:
				v *= exp(-2.4 * fdt)
				v.y += 300.0 * fdt
		p[1] = v
		p[0] = pos + v * fdt
	back.queue_redraw()
	front.queue_redraw()
	for i in range(_live.size() - 1, -1, -1):
		var lc: Variant = _live[i]
		if is_instance_valid(lc) and not (lc as Control).is_queued_for_deletion():
			(lc as Control).queue_redraw()
		else:
			_live.remove_at(i)


# ====================================================================
# 等 / 震 / 压暗
# ====================================================================

## 等 sec 秒（按自己的帧信号；skippable = 十连点了跳过就立刻返回；ff = 直接看结果：都立刻返回；hurry = 这一段快进：只等三分之一）
func wait(sec: float, skippable := false) -> void:
	var e := 0.0
	while e < sec * (0.33 if hurry else 1.0):
		if ff or (skippable and skip):
			return
		var d: float = await frame
		e += d


func shake(amp := 0.5) -> void:
	_shake = maxf(_shake, amp)


func set_dim(a: float, dur := 0.3) -> void:
	MetaKit.tween(dim).tween_property(dim, "color:a", a, dur)


# ====================================================================
# 光：放射光 / 光柱 / 冲击波圈 / 粒子
# ====================================================================

## 卡后面一圈放射光（power 0 = 收掉）；col 按品阶
func rays(pos: Vector2, tier: int, power: float, reach: float, dur := 0.35, spin := 0.035) -> void:
	_rays_pos = pos
	var tt: Dictionary = Defs.TIERS[clampi(tier, 0, Defs.TIERS.size() - 1)]
	var ca: Color = tt["col"]
	var cb: Color = tt["col2"]
	if tier >= 4:
		ca = Color(1.0, 0.86, 0.42)
		cb = Color(1.0, 0.42, 0.12)
	if tier >= 5:      # 帝：霜白的光、藤紫的次色（不是金）
		ca = Color(0.9, 0.97, 1.0)
		cb = Color(0.74, 0.62, 1.0)
	_rays_mat.set_shader_parameter("col_a", ca.lerp(Color.WHITE, 0.15))
	_rays_mat.set_shader_parameter("col_b", cb)
	_rays_mat.set_shader_parameter("seed", float(tier) * 0.13)
	_rays_spin = spin
	var tw := MetaKit.tween(self)
	tw.set_parallel(true)
	tw.tween_method(func(v: float) -> void: _rp = v, _rp, power, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: _rr = v, _rr, reach, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 一道竖着的光柱（卡后面）
func pillar(pos: Vector2, col: Color, a: float, dur := 0.3) -> void:
	if a > 0.0:          # 收掉的时候别换色 / 换地方（不然收的那一下闪成白的）
		_pillar_pos = pos
		_pillar_col = col
	MetaKit.tween(self).tween_method(func(v: float) -> void: _pillar_a = v, _pillar_a, a, dur)


## 一圈往外扩的冲击波
func ring(pos: Vector2, col: Color, r0: float, r1: float, dur := 0.5, w := 14.0, delay := 0.0) -> void:
	_rings.append([pos, col, r0, r1, -delay, dur, w])


## 一团柔光从 pos 推开（r0 → r1，先快后慢、越推越淡；卡后面、加色）
func bloom(pos: Vector2, col: Color, r0: float, r1: float, dur := 0.5, delay := 0.0) -> void:
	_blooms.append([pos, col, r0, r1, -delay, dur])


## 金粉：慢慢往上飘、闪（神阶）
func dust(pos: Vector2, col: Color, n := 40, spread := 300.0) -> void:
	for i in int(ceil(float(n) * cap())):
		var p := pos + Vector2(randf_range(-spread, spread), randf_range(-spread * 0.8, spread * 0.6))
		var v := Vector2(randf_range(-40.0, 40.0), -randf_range(30.0, 120.0))
		var life := randf_range(1.6, 3.4)
		_parts.append([p, v, life, life, col.lerp(Color.WHITE, randf() * 0.45), randf_range(6.0, 16.0), "dust", randf()])


## 一把往外迸的火星（自己画在页里，压在顶栏下面；大的用壳的 burst）
func sparks(pos: Vector2, col: Color, n := 20, speed := 600.0, sz := 16.0) -> void:
	for i in int(ceil(float(n) * cap())):
		var a := randf() * TAU
		var life := randf_range(0.4, 0.9)
		_parts.append([pos, Vector2.from_angle(a) * speed * randf_range(0.3, 1.0), life, life, col.lerp(Color.WHITE, randf() * 0.5), sz * randf_range(0.6, 1.3), "spark", randf()])


func _draw_back() -> void:
	if _pillar_a > 0.004 and _glow_tex != null:
		var h := size.y * 1.4
		var w := 300.0
		var c := Color(_pillar_col, _pillar_a * (0.8 + 0.2 * sin(_t * 5.0)))
		back.draw_texture_rect(_glow_tex, Rect2(Vector2(_pillar_pos.x - w * 0.5, _pillar_pos.y - h * 0.5), Vector2(w, h)), false, c)
		back.draw_texture_rect(_glow_tex, Rect2(Vector2(_pillar_pos.x - w * 0.12, _pillar_pos.y - h * 0.5), Vector2(w * 0.24, h)), false, Color(1, 1, 1, _pillar_a * 0.5))
	if _glow_tex != null:
		for bl: Array in _blooms:
			var age := float(bl[4])
			if age < 0.0:
				continue
			var u := clampf(age / float(bl[5]), 0.0, 1.0)
			var r := lerpf(float(bl[2]), float(bl[3]), 1.0 - pow(1.0 - u, 3.0))
			var col: Color = bl[1]
			var a := col.a * smoothstep(0.0, 0.06, u) * pow(1.0 - u, 1.6)
			var bp: Vector2 = bl[0]
			back.draw_texture_rect(_glow_tex, Rect2(bp - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col, a))
			back.draw_texture_rect(_glow_tex, Rect2(bp - Vector2(r, r) * 0.42, Vector2(r, r) * 0.84), false, Color(col.lerp(Color.WHITE, 0.5), a * 0.5))


func _draw_front() -> void:
	for r: Array in _rings:
		var age := float(r[4])
		if age < 0.0:
			continue
		var u := clampf(age / float(r[5]), 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 3.0)
		var rad := lerpf(float(r[2]), float(r[3]), e)
		var col: Color = r[1]
		var w := float(r[6]) * (1.0 - u * 0.7)
		var a := (1.0 - u) * col.a
		front.draw_arc(r[0], rad, 0.0, TAU, 72, Color(col, a * 0.2), w * 3.4, true)
		front.draw_arc(r[0], rad, 0.0, TAU, 72, Color(col, a * 0.32), w * 1.5, true)
		front.draw_arc(r[0], rad, 0.0, TAU, 72, Color(col.lerp(Color.WHITE, 0.3), a * 0.6), maxf(w * 0.4, 2.0), true)
	for p: Array in _parts:
		var life := float(p[2]) / float(p[3])
		var col: Color = p[4]
		var s := float(p[5])
		var pos: Vector2 = p[0]
		match str(p[6]):
			"dust":
				var tw := 0.5 + 0.5 * sin(_t * 9.0 + float(p[7]) * 30.0)
				var a := sin(life * PI) * (0.45 + 0.55 * tw)
				if _spark_tex != null:
					front.draw_texture_rect(_spark_tex, Rect2(pos - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(col, a))
			_:
				var a3 := clampf(life * 1.8, 0.0, 1.0)
				var ss := s * (0.4 + 0.6 * life)
				if _spark_tex != null:
					front.draw_texture_rect(_spark_tex, Rect2(pos - Vector2(ss, ss), Vector2(ss, ss) * 2.0), false, Color(col, a3))


# ====================================================================
# 结果标签（自己画的 Control，挂在 front 上面、跟着页一起震）
# ====================================================================

## 印章：new（朱）/ copy（石青）/ pity（本阶色），字由调用方给。砸下来：大 → 回弹、带一点转角，落下那一下扬尘 + 闷响
## left = c 是印章左边的中点（侧栏里靠左排）；否则 c 是正中
func stamp(c: Vector2, outcome: String, tier: int, s: float, sound: bool, txt: String, left := false) -> Control:
	var bg := STAMP_RED
	var fg := Color(1.0, 0.97, 0.9)
	match outcome:
		"copy":
			bg = STAMP_SLATE
		"pity":
			bg = Defs.tier_col(tier).darkened(0.35)
	# 字库只用两种字号（40 / 28，描边 5 / 4）：印章按这个字号搭好，要多大靠整个印章缩放（每种字号都要另开一页字库贴图）
	var s_req := s
	var fs := 40 if s_req >= 0.8 else 28
	s = float(fs) / 40.0
	var zk := s_req / s
	var bf := UiStyle.brush()
	var ts := bf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var sz := Vector2(ts.x + 46.0 * s, float(fs) + 30.0 * s)
	if left:
		c.x += sz.x * zk * 0.5
	var st := Control.new()
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st.size = sz
	st.pivot_offset = sz * 0.5
	st.position = c - sz * 0.5
	st.set_meta("vis_w", sz.x * zk)
	st.set_meta("txt", txt)          # 自检认印章用
	st.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, sz)
		st.draw_style_box(UI.box(Color(0, 0, 0, 0.5), 12.0 * s), Rect2(r.position + Vector2(0, 6.0 * s), r.size))
		st.draw_style_box(UI.box(bg, 12.0 * s, 0.0, Color(0, 0, 0, 0), bg.lightened(0.35), maxi(int(3.0 * s), 2)), r)
		st.draw_style_box(UI.box(Color(0, 0, 0, 0), 8.0 * s, 0.0, Color(0, 0, 0, 0), Color(fg, 0.5), maxi(int(1.5 * s), 1)), r.grow(-6.0 * s))
		var p := Vector2((sz.x - ts.x) * 0.5, sz.y * 0.5 + bf.get_ascent(fs) - bf.get_height(fs) * 0.5)
		st.draw_string_outline(bf, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5 if fs >= 40 else 4, Color(0, 0, 0, 0.35))
		st.draw_string(bf, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, fg))
	add_child(st)
	st.scale = Vector2(2.6, 2.6) * zk
	st.rotation = -0.55
	st.modulate.a = 0.0
	var tw := MetaKit.tween(st)
	tw.set_parallel(true)
	tw.tween_property(st, "modulate:a", 1.0, 0.08)
	tw.tween_property(st, "scale", Vector2(0.9, 0.9) * zk, 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(st, "rotation", -0.1, 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_property(st, "scale", Vector2.ONE * zk, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var land := MetaKit.tween(st)
	land.tween_interval(0.17)
	land.tween_callback(func() -> void:
		if shell != null:
			shell.burst(shell.to_ui(stage, c), bg.lerp(Color.WHITE, 0.5), int(8 * s_req) + 2, 260.0 * s_req, "glow", 34.0 * s_req)
			if sound:
				shell.sfx("slam", -12.0 if s_req >= 0.8 else -18.0, 1.25)
		shake(0.22 * s_req))
	return st


## 大名字：一个字一个字弹出来（小丑牌的计分字那种）
## （字库只用 52 号 + 8 描边这一种：要的大小靠缩放，别每个大小开一页字库贴图）
func title(c: Vector2, text: String, col: Color, want_fs := 58) -> Control:
	var bf := UiStyle.brush()
	var fs := 52
	var zk := float(want_fs) / float(fs)
	var chars: Array = []
	var w := 0.0
	for ch in text:
		var cw := bf.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * zk
		chars.append([ch, w, cw])
		w += cw + 4.0
	w -= 4.0
	var lab := Control.new()
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lab.size = Vector2(w, float(fs) * zk * 1.3)
	lab.position = c - lab.size * 0.5
	lab.set_meta("t0", Time.get_ticks_msec())
	lab.draw.connect(func() -> void:
		var age := float(Time.get_ticks_msec() - int(lab.get_meta("t0"))) * 0.001
		for i in chars.size():
			var it: Array = chars[i]
			var la := age - float(i) * 0.06
			if la <= 0.0:
				continue
			var u := clampf(la / 0.32, 0.0, 1.0)
			var sc := 1.0 + 0.6 * sin(u * PI) * (1.0 - u * 0.4) if u < 1.0 else 1.0
			sc *= minf(la / 0.08, 1.0)
			var bob := sin(age * 2.6 + float(i) * 0.7) * 2.5
			var p := Vector2(float(it[1]) + float(it[2]) * 0.5, lab.size.y * 0.5 + bob)
			lab.draw_set_transform(p, sin(age * 2.0 + float(i)) * 0.03, Vector2(sc, sc) * zk)
			var o := Vector2(-float(it[2]) / zk * 0.5, bf.get_ascent(fs) - bf.get_height(fs) * 0.5)
			lab.draw_string_outline(bf, o + Vector2(1, 6), str(it[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.45))
			lab.draw_string_outline(bf, o, str(it[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0.04, 0.03, 0.05, 0.95))
			lab.draw_string(bf, o, str(it[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		lab.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE))
	add_child(lab)
	_live.append(lab)
	return lab
