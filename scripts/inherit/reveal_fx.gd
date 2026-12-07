extends Control
## 上古传承 · 出卡演出（2026-11-26）：启灵（单抽 / 十连）、碎片合成、五合一融合共用的「小丑牌式」翻牌 + 按品阶爆光。
## 用户原话：「整个交互体验做成小丑牌那种，让玩家看的很爽，刺激」；DESIGN §七.3：卡片弹起放大、抖动、翻面、按品阶爆光
## （天阶紫光条、神阶金色放射光 + 卡面多彩 + 屏幕微震 + 金粉）→ 结果标签（新得 / 觉醒 n/4 / +1 份）。
##
## 自己是页里一块铺满的 Control，从下到上四层：
##   dim（压暗底下的页）→ back（卡后面：光柱 + 放射光 shaders/inherit_rays.gdshader + 柔光绽开）→ stage（翻的卡挂这儿）→ front（卡前面：冲击波圈、汇聚 / 旋进来的火星、金粉；加色）
## 2026-11-27 用户：「分解的效果好丑，你不要用这个闪电裂开的效果」「合成的时候也有闪电的效果，记得都替换了」——裂纹（crack）整个删了；
##   汇聚的火星不再拖一根硬直线（像电弧），改成渐隐的彗尾；融合 / 合成的「憋 → 炸」用 swirl（火星旋进来）+ bloom（一团柔光推开）。
## 屏幕震动只震 shake_root（页自己的根），不震壳的顶栏 / 页签。大颗粒子走壳的 burst（它画在最上层）。
## 时间：wait() 等的是自己每帧发的 frame 信号——页被关掉 / 换页时这块跟着没了，挂着的协程就不会再醒（不会报「实例没了」）。
## 主要接口（坐标都是 stage 的本地坐标 = 页坐标）：
##   await present(card, res, to_center, to_scale)   单张：抬起 → 晃 → （天 / 神憋一下）→ 翻 → 爆光
##   await build(card, tier) / flip_reveal(card, res, dur) / tier_burst(pos, tier, k) / lift(card, center, scale, dur) / wobble(card, amp, dur)
##   stamp(center, outcome, n, tier, s) / title(center, text, col, fs) / pips(center, aw_from, aw_to, tier, s)   结果标签（都是自己画的 Control）
##   rays(pos, tier, power, reach, dur) / pillar(pos, col, a, dur) / ring(...) / bloom(...) / converge(...) / swirl(...) / dust(...) / shake(amp) / set_dim(a, dur)
## 故意不写 class_name。

signal frame(dt: float)
signal beat(card: Control)         # 神阶憋劲到头、定格的那一下（2026-11-27：启灵页的「中大奖」在这儿让跑马灯定住、心跳一声）

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const MetaKit := preload("res://scripts/ex/meta_kit.gd")
const RAYS_SHADER := "res://shaders/inherit_rays.gdshader"
const REEL_SHADER := "res://shaders/inherit_reel.gdshader"
const NOISE_PATH := "res://fx/cine/cine_noise.png"
const GLOW_PATH := "res://assets/inherit/glow.png"
const SPARK_PATH := "res://assets/inherit/sparkle.png"
const FLIP_DUR := [0.34, 0.38, 0.44, 0.52, 0.62, 0.68]      # 第 6 项 = 帝阶（2026-12-07）
const STAMP_RED := Color(0.86, 0.22, 0.16)
const STAMP_GOLD := Color(0.98, 0.74, 0.24)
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
var _orb_pos := Vector2.ZERO       # 光团（融合的光核 / 合成卡缩进去的那团光）：压暗层上面画，orb() 补间
var _orb_col := Color.WHITE
var _orb_r := 0.0
var _orb_a := 0.0
var _orb_tw: Tween
var _parts: Array = []             # [pos, vel, life, max, col, size, kind, target, spin]（kind "sw" 再多三项：r0, a0, 转多少）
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
		if str(p[6]) == "sw":
			# 旋进来：绕着中心转着收（越近转得越快：角度按 u^0.7 走，半径按 1 − u^1.4 收；同卡片消融凝碎片前的旋涡）
			var su := 1.0 - float(p[2]) / float(p[3])
			var sr := float(p[9]) * (1.0 - pow(su, 1.4))
			var sa := float(p[10]) + float(p[11]) * pow(su, 0.7)
			var np: Vector2 = (p[7] as Vector2) + Vector2.from_angle(sa) * sr
			p[1] = (np - pos) / maxf(fdt, 0.001)
			p[0] = np
			continue
		match str(p[6]):
			"in":
				var tg: Vector2 = p[7]
				var to := tg - pos
				var d := to.length()
				if d < 18.0 or (d < 80.0 and v.dot(to) < 0.0):      # 冲过头了（掉帧时一步跨过 18 像素会在目标附近来回抖成一个亮点）：也收掉
					_parts.remove_at(i)
					continue
				v = v.lerp(to / d * (520.0 + 2600.0 / maxf(d * 0.01, 0.4)), 1.0 - exp(-5.0 * fdt))
			"dust":
				v.x += sin(_t * 2.0 + float(p[8]) * 7.0) * 18.0 * fdt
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


## 卡的缩放补间：同一张卡上一个还没走完的缩放补间先掐掉（不然旧的补间最后一帧把卡写回去——十连神阶卡停在 1.4 倍就是这么来的）
static func scale_tw(card: Control) -> Tween:
	var old: Variant = card.get_meta("_stw") if card.has_meta("_stw") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	var tw := MetaKit.tween(card)
	card.set_meta("_stw", tw)
	return tw


## 掐掉卡上记着的缩放补间（直接看结果时把卡摆到最终状态之前）
static func kill_tw(card: Control) -> void:
	var old: Variant = card.get_meta("_stw") if card.has_meta("_stw") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()


func shake(amp := 0.5) -> void:
	_shake = maxf(_shake, amp)


func set_dim(a: float, dur := 0.3) -> void:
	MetaKit.tween(dim).tween_property(dim, "color:a", a, dur)


# ====================================================================
# 光：放射光 / 光柱 / 冲击波圈 / 裂纹 / 粒子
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


func rays_spin(s: float) -> void:
	_rays_spin = s


## 一道竖着的光柱（卡后面）
func pillar(pos: Vector2, col: Color, a: float, dur := 0.3) -> void:
	if a > 0.0:          # 收掉的时候别换色 / 换地方（不然收的那一下闪成白的）
		_pillar_pos = pos
		_pillar_col = col
	MetaKit.tween(self).tween_method(func(v: float) -> void: _pillar_a = v, _pillar_a, a, dur)


## 一圈往外扩的冲击波
func ring(pos: Vector2, col: Color, r0: float, r1: float, dur := 0.5, w := 14.0, delay := 0.0) -> void:
	_rings.append([pos, col, r0, r1, -delay, dur, w])


## 一团柔光从 pos 推开（r0 → r1，先快后慢、越推越淡；卡后面、加色）：融合光核绽开 / 合成光团迸出新卡那一下（替代以前的裂纹）
func bloom(pos: Vector2, col: Color, r0: float, r1: float, dur := 0.5, delay := 0.0) -> void:
	_blooms.append([pos, col, r0, r1, -delay, dur])


## 一团光（加色，压暗层上面、卡后面）：半径 / 亮度在 dur 秒里补到 r / a（a = 0 收掉）；一直轻轻跳
func orb(pos: Vector2, col: Color, r: float, a: float, dur := 0.3, p_trans := Tween.TRANS_QUAD, p_ease := Tween.EASE_IN_OUT) -> void:
	_orb_pos = pos
	if a > 0.0:
		_orb_col = col
	if _orb_a <= 0.004:
		_orb_r = r * 0.5
	if _orb_tw != null and _orb_tw.is_valid():
		_orb_tw.kill()
	_orb_tw = MetaKit.tween(self)
	_orb_tw.set_parallel(true)
	_orb_tw.tween_method(func(v: float) -> void: _orb_r = v, _orb_r, r, dur).set_trans(p_trans).set_ease(p_ease)
	_orb_tw.tween_method(func(v: float) -> void: _orb_a = v, _orb_a, a, dur).set_trans(p_trans).set_ease(p_ease)


## 一把火星从四周绕着 pos 旋进来（柔光点 + 渐隐的尾巴，不拉直线）：合成 / 融合「憋」的那一下（同卡片消融凝碎片前的旋涡）。
## spin = 转的方向（±1）；dur = 最慢的那颗多久到
func swirl(pos: Vector2, col: Color, n := 16, radius := 300.0, dur := 0.5, spin := 1.0) -> void:
	for i in int(ceil(float(n) * cap())):
		var a := randf() * TAU
		var r := radius * randf_range(0.55, 1.0)
		var life := dur * randf_range(0.6, 1.0)
		_parts.append([pos + Vector2.from_angle(a) * r, Vector2.ZERO, life, life, col.lerp(Color.WHITE, randf() * 0.4), randf_range(9.0, 15.0), "sw", pos, randf(),
				r, a, signf(spin) * randf_range(2.6, 4.2)])


## 一把火星从四周往 pos 汇聚（蓄力）
func converge(pos: Vector2, col: Color, n := 14, radius := 520.0) -> void:
	for i in int(ceil(float(n) * cap())):
		var a := randf() * TAU
		var st := pos + Vector2.from_angle(a) * radius * randf_range(0.6, 1.1)
		var v := Vector2.from_angle(a + PI * 0.5 * (1.0 if randf() < 0.5 else -1.0)) * randf_range(120.0, 320.0)
		_parts.append([st, v, 2.0, 2.0, col.lerp(Color.WHITE, randf() * 0.5), randf_range(12.0, 22.0), "in", pos, randf()])


## 收掉还没被吸进去的光点（合成的光团已经飞走：别在炉口剩一个绕圈的亮点）
func clear_converge() -> void:
	for i in range(_parts.size() - 1, -1, -1):
		if str((_parts[i] as Array)[6]) == "in":
			_parts.remove_at(i)


## 金粉：慢慢往上飘、闪（神阶）
func dust(pos: Vector2, col: Color, n := 40, spread := 300.0) -> void:
	for i in int(ceil(float(n) * cap())):
		var p := pos + Vector2(randf_range(-spread, spread), randf_range(-spread * 0.8, spread * 0.6))
		var v := Vector2(randf_range(-40.0, 40.0), -randf_range(30.0, 120.0))
		var life := randf_range(1.6, 3.4)
		_parts.append([p, v, life, life, col.lerp(Color.WHITE, randf() * 0.45), randf_range(6.0, 16.0), "dust", Vector2.ZERO, randf()])


## 一把往外迸的火星（自己画在页里，压在顶栏下面；大的用壳的 burst）
func sparks(pos: Vector2, col: Color, n := 20, speed := 600.0, sz := 16.0) -> void:
	for i in int(ceil(float(n) * cap())):
		var a := randf() * TAU
		var life := randf_range(0.4, 0.9)
		_parts.append([pos, Vector2.from_angle(a) * speed * randf_range(0.3, 1.0), life, life, col.lerp(Color.WHITE, randf() * 0.5), sz * randf_range(0.6, 1.3), "spark", Vector2.ZERO, randf()])


func _draw_back() -> void:
	if _pillar_a > 0.004 and _glow_tex != null:
		var h := size.y * 1.4
		var w := 300.0
		var c := Color(_pillar_col, _pillar_a * (0.8 + 0.2 * sin(_t * 5.0)))
		back.draw_texture_rect(_glow_tex, Rect2(Vector2(_pillar_pos.x - w * 0.5, _pillar_pos.y - h * 0.5), Vector2(w, h)), false, c)
		back.draw_texture_rect(_glow_tex, Rect2(Vector2(_pillar_pos.x - w * 0.12, _pillar_pos.y - h * 0.5), Vector2(w * 0.24, h)), false, Color(1, 1, 1, _pillar_a * 0.5))
	if _glow_tex != null and _orb_a > 0.004 and _orb_r > 1.0:
		var orr := _orb_r * (1.0 + 0.05 * sin(_t * 23.0) * sin(_t * 9.0 + 1.0))
		back.draw_texture_rect(_glow_tex, Rect2(_orb_pos - Vector2(orr, orr), Vector2(orr, orr) * 2.0), false, Color(_orb_col, minf(_orb_a, 1.0) * 0.75))
		back.draw_texture_rect(_glow_tex, Rect2(_orb_pos - Vector2(orr, orr) * 0.38, Vector2(orr, orr) * 0.76), false, Color(_orb_col.lerp(Color.WHITE, 0.7), minf(_orb_a, 1.0)))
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
				var tw := 0.5 + 0.5 * sin(_t * 9.0 + float(p[8]) * 30.0)
				var a := sin(life * PI) * (0.45 + 0.55 * tw)
				if _spark_tex != null:
					front.draw_texture_rect(_spark_tex, Rect2(pos - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(col, a))
			"in", "sw":
				# 柔光点 + 一条从头到尾渐隐、渐细的彗尾（以前是一根等宽的硬直线，飞快时像电弧）
				var a2 := clampf((1.0 - life) * 4.0, 0.0, 1.0)
				if str(p[6]) == "sw":
					a2 = smoothstep(0.0, 0.15, 1.0 - life) * (1.0 - smoothstep(0.85, 1.0, 1.0 - life))
					s *= 0.55 + 0.45 * life
				var v: Vector2 = p[1]
				var sw := str(p[6]) == "sw"
				var tail := v * (0.012 if sw else 0.035)
				var tl := tail.length()
				if tl > 2.0:
					tail = tail * minf(tl, 28.0 if sw else 90.0) / tl      # 旋进来的：短尾巴（长了是一根根直线）
					var nv := Vector2(-tail.y, tail.x).normalized() * s * (0.3 if sw else 0.22)
					front.draw_polygon(PackedVector2Array([pos + nv, pos - nv, pos - tail]),
							PackedColorArray([Color(col, 0.42 * a2), Color(col, 0.42 * a2), Color(col, 0.0)]))
				if _glow_tex != null:
					front.draw_texture_rect(_glow_tex, Rect2(pos - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(col, a2))
			_:
				var a3 := clampf(life * 1.8, 0.0, 1.0)
				var ss := s * (0.4 + 0.6 * life)
				if _spark_tex != null:
					front.draw_texture_rect(_spark_tex, Rect2(pos - Vector2(ss, ss), Vector2(ss, ss) * 2.0), false, Color(col, a3))


# ====================================================================
# 卡：抬起 / 晃 / 憋 / 翻 / 爆光
# ====================================================================

static func center_of(card: Control) -> Vector2:
	return card.position + card.size * 0.5


static func place(card: Control, c: Vector2) -> void:
	card.position = c - card.size * 0.5


## 卡往镜头这边抬：挪到 c、放大到 s（回弹一点），影子拉远
func lift(card: Control, c: Vector2, s: float, dur := 0.5) -> void:
	var tw := scale_tw(card)
	tw.set_parallel(true)
	tw.tween_method(func(p: Vector2) -> void: place(card, p), center_of(card), c, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "scale", Vector2(s, s), dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "lift", -26.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 小丑牌式的晃：转角 + 伪 3D 倾斜一起衰减
func wobble(card: Control, amp := 0.12, dur := 0.55) -> void:
	MetaKit.tween(card).tween_method(func(u: float) -> void:
		var k := pow(1.0 - u, 1.6)
		card.rotation = sin(u * TAU * 2.6) * amp * k
		card.set("ext_tilt", Vector2(sin(u * TAU * 2.1 + 1.0) * amp * 2.6 * k, cos(u * TAU * 1.7) * amp * 1.4 * k)), 0.0, 1.0, dur)


## 天 / 神翻之前「憋」一下：越抖越凶、光往里吸、背景压暗、放射光慢慢起来；最后定格一下
func build(card: Control, tier: int) -> void:
	if ff:
		return
	var tc := Defs.tier_col(tier)
	var dur := 1.1 if tier >= 4 else 0.8
	var c0 := center_of(card)
	if shell != null:
		shell.sfx("reveal_build", -2.0 if tier >= 4 else -4.0, 1.0 if tier >= 4 else 1.4)
	set_dim(0.86 if tier >= 4 else 0.74, dur * 0.8)
	rays(c0, tier, 0.9 if tier >= 4 else 0.65, 0.82, dur, 0.04)
	pillar(c0, tc, 0.4 if tier >= 4 else 0.28, dur)
	var s0 := card.scale.x
	var e := 0.0
	var acc := 0.0
	var g0 := float(card.get("glow"))
	while e < dur:
		if hurry or ff:
			break
		var d: float = await frame
		e += d
		var u := clampf(e / dur, 0.0, 1.0)
		var amp := u * u * (9.0 if tier >= 4 else 6.0)
		place(card, c0 + Vector2(randf_range(-amp, amp), randf_range(-amp, amp)))
		card.rotation = randf_range(-1.0, 1.0) * 0.045 * u
		card.set("glow", g0 + 1.8 * u)
		var sc := s0 * (1.0 + 0.07 * u * u)
		card.scale = Vector2(sc, sc)
		_rays_spin = 0.04 + 0.55 * u * u
		card.set("ext_tilt", Vector2(sin(e * 31.0) * 0.08 * u, cos(e * 27.0) * 0.05 * u))
		acc += d
		if acc > 0.06:
			acc = 0.0
			converge(c0, tc.lerp(Color.WHITE, 0.3), 4 if tier >= 4 else 3, 600.0)
		if tier >= 4:
			_shake = maxf(_shake, 0.2 * u)
	# 定格：抖动停住、一切屏住
	place(card, c0)
	card.rotation = 0.0
	card.set("ext_tilt", Vector2.ZERO)
	_rays_spin = 0.0
	card.set("glow", g0 + 1.8)
	if tier >= 4:
		beat.emit(card)
	await wait(0.32 if tier >= 4 else 0.12)
	_rays_spin = 0.045
	card.scale = Vector2(s0, s0)


## 翻面 + 翻到一半爆光（res = {id, tier, ...}；卡的 locked / aw / new 由调用方先设好）
func flip_reveal(card: Control, res: Dictionary, dur := -1.0, k := 1.0, s_rest := -1.0) -> void:
	var tier := int(res.get("tier", 0))
	if dur <= 0.0:
		dur = float(FLIP_DUR[clampi(tier, 0, FLIP_DUR.size() - 1)])
	var s0 := card.scale.x if s_rest <= 0.0 else s_rest
	card.set_meta("rest_s", s0)      # 翻到一半那一下回到多大（页里收卡 / 直接看结果时会改它）
	card.connect("flip_mid", func() -> void:
		var sr := float(card.get_meta("rest_s", s0))
		var c := center_of(card)
		tier_burst(c, tier, k)
		card.set("sheen", 1.0)
		card.set("glow", 0.0)
		MetaKit.tween(card).tween_property(card, "sheen", 0.0, 0.45)
		card.call("kick_glow", 1.4 + 0.3 * float(tier))
		# 卡往镜头冲一下再落回（神阶在顶上多停一会儿 = 慢动作）
		var punch := sr * (1.12 + 0.03 * float(tier)) if k >= 0.5 else sr * 1.08
		card.scale = Vector2(punch, punch)
		var tw := scale_tw(card)
		if tier >= 4 and k >= 0.5 and not ff:
			tw.tween_interval(0.3 if not hurry else 0.1)
			tw.tween_property(card, "scale", Vector2(sr, sr), 1.0 if not hurry else 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		else:
			tw.tween_property(card, "scale", Vector2(sr, sr), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		card.rotation = randf_range(-0.07, 0.07) * (1.0 + float(tier) * 0.2)
		MetaKit.tween(card).tween_property(card, "rotation", 0.0, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT), CONNECT_ONE_SHOT)
	card.call("flip_to", str(res.get("id", "")), dur, false)
	if shell != null:
		shell.sfx("card_flip", -4.0 if k >= 0.5 else -9.0, randf_range(0.95, 1.08))
	await wait(dur * 0.55)


## 按品阶爆光：凡 一团柔光 / 灵 玉色闪点 / 玄 蓝箔一闪 / 天 紫光条 + 震 / 神 金色放射光 + 金粉 + 慢动作 + 大震。k < 1 = 十连里的小号
## 帝（2026-12-07，只有融合 / 合成会翻出来）：照神阶的架子（放射光 + 光柱 + 两圈冲击波 + 慢动作 + 大震），颜色换成霜白 + 棱彩的两头（冰青 / 绯紫），不用金
func tier_burst(pos: Vector2, tier: int, k := 1.0) -> void:
	var tc := Defs.tier_col(tier)
	var c2: Color = Defs.TIERS[clampi(tier, 0, Defs.TIERS.size() - 1)]["col2"]
	var up: Vector2 = shell.to_ui(stage, pos) if shell != null else pos
	var big := k >= 0.5
	match tier:
		0:
			if shell != null:
				shell.burst(up, Color(0.92, 0.94, 1.0), int((10 * k) * cap()) + 2, 240.0, "glow", 64.0 * k)
				shell.sfx("reveal_0", -4.0 if big else -10.0)
			ring(pos, Color(0.9, 0.92, 1.0, 0.5), 60.0 * k, 260.0 * k, 0.45, 10.0)
		1:
			if shell != null:
				shell.burst(up, tc, int((28 * k) * cap()) + 4, 720.0 * k, "spark", 22.0)
				shell.burst(up, c2, int((8 * k) * cap()) + 2, 240.0, "glow", 50.0 * k)
				shell.sfx("reveal_1", -3.0 if big else -9.0)
			sparks(pos, tc.lerp(Color.WHITE, 0.4), int(14 * k), 420.0 * k, 18.0)
			ring(pos, tc, 70.0 * k, 360.0 * k, 0.5, 12.0)
			shake(0.15 * k)
		2:
			if shell != null:
				if big and not no_flash:
					shell.flash(tc, 0.2)
				shell.burst(up, tc.lerp(Color.WHITE, 0.35), int((40 * k) * cap()) + 4, 900.0 * k, "spark", 24.0)
				shell.burst(up, c2, int((10 * k) * cap()) + 2, 300.0, "glow", 56.0 * k)
				shell.sfx("reveal_2", -2.0 if big else -8.0)
			ring(pos, c2, 80.0 * k, 480.0 * k, 0.55, 16.0)
			if big:
				rays(pos, 2, 0.55, 0.7, 0.12, 0.05)
				_fade_rays_later(0.5, 0.6)
			shake(0.3 * k)
		3:
			if shell != null:
				if big and not no_flash:
					shell.flash(tc, 0.3)
				shell.burst(up, tc.lerp(Color.WHITE, 0.3), int((60 * k) * cap()) + 6, 1100.0 * k, "spark", 26.0)
				shell.burst(up, c2, int((16 * k) * cap()) + 2, 360.0, "glow", 64.0 * k)
				shell.sfx("reveal_3", -1.0 if big else -6.0)
			ring(pos, tc, 90.0 * k, 620.0 * k, 0.6, 20.0)
			ring(pos, c2, 60.0 * k, 420.0 * k, 0.5, 10.0, 0.1)
			rays(pos, 3, 1.0 if big else 0.7, 1.0 if big else 0.75, 0.18, 0.05)
			pillar(pos, tc, 0.5 if big else 0.3, 0.15)
			if not big:
				_fade_rays_later(0.9, 0.7)
			shake(0.75 * k)
		5:
			var frost := Color(0.88, 0.96, 1.0)
			var ice := Color(0.5, 0.84, 1.0)
			var rose := Color(0.9, 0.5, 0.92)
			if shell != null:
				if big and not no_flash:
					shell.flash(frost, 0.26)
				shell.burst(up, frost, int((80 * k) * cap()) + 8, 1350.0 * k, "spark", 30.0)
				shell.burst(up, ice, int((16 * k) * cap()) + 4, 460.0, "glow", 72.0 * k)
				shell.burst(up, rose, int((10 * k) * cap()) + 2, 320.0, "glow", 60.0 * k)
				shell.sfx("reveal_4", 0.0 if big else -4.0, 0.9)
				if big:
					shell.sfx("quake", -9.0, 0.7)
			ring(pos, frost, 100.0 * k, 800.0 * k, 0.72, 24.0)
			ring(pos, ice, 80.0 * k, 600.0 * k, 0.62, 12.0, 0.1)
			ring(pos, rose, 60.0 * k, 440.0 * k, 0.56, 10.0, 0.2)
			rays(pos, 5, 1.35 if big else 0.9, 1.0, 0.2, 0.04)
			pillar(pos, frost, 0.75 if big else 0.4, 0.15)
			if not big:
				_fade_rays_later(1.0, 0.9)
			dust(pos, Color(0.86, 0.9, 1.0), 70 if big else 30, 380.0 * k)
			shake(1.25 * k)
			if big and not ff:
				time_k = 0.2
				MetaKit.tween(self).tween_property(self, "time_k", 1.0, 1.2 if not hurry else 0.5).set_delay(0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_:
			var gold := Color(1.0, 0.8, 0.3)
			if shell != null:
				if big and not no_flash:
					shell.flash(Color(1.0, 0.85, 0.5), 0.3)
				shell.burst(up, gold.lerp(Color.WHITE, 0.3), int((80 * k) * cap()) + 8, 1300.0 * k, "spark", 30.0)
				shell.burst(up, Color(1.0, 0.5, 0.15), int((24 * k) * cap()) + 4, 420.0, "glow", 72.0 * k)
				shell.sfx("reveal_4", 0.0 if big else -4.0)
				if big:
					shell.sfx("quake", -10.0, 0.8)
			ring(pos, gold, 100.0 * k, 760.0 * k, 0.7, 24.0)
			ring(pos, Color(1.0, 0.45, 0.15), 70.0 * k, 520.0 * k, 0.6, 12.0, 0.12)
			rays(pos, 4, 1.35 if big else 0.9, 1.0, 0.2, 0.045)
			pillar(pos, gold, 0.75 if big else 0.4, 0.15)
			if not big:
				_fade_rays_later(1.0, 0.9)
			dust(pos, Color(1.0, 0.84, 0.45), 70 if big else 30, 360.0 * k)
			shake(1.15 * k)
			if big and not ff:
				# 慢动作：自己这些特效（金粉 / 冲击波 / 放射光）先慢下来，再慢慢回到正常
				time_k = 0.22
				MetaKit.tween(self).tween_property(self, "time_k", 1.0, 1.1 if not hurry else 0.5).set_delay(0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func _fade_rays_later(delay: float, dur: float) -> void:
	var tw := MetaKit.tween(self)
	tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		MetaKit.tween(self).tween_method(func(v: float) -> void: _rp = v, _rp, 0.0, dur))


## 一张卡的整套揭晓（单抽 / 合成 / 融合）：抬起 → 晃 → （天 / 神憋一下）→ 翻 → 爆光。res = {id, tier, outcome, aw, ...}
## quick = 碎片合成（结果是自己挑的、早就知道）：不憋劲、停顿减半
func present(card: Control, res: Dictionary, to_c: Vector2, to_s: float, quick := false) -> void:
	var tier := int(res.get("tier", 0))
	if quick:
		var h0 := hurry
		hurry = true
		card.set("hover_tilt", false)
		card.set("idle", false)
		lift(card, to_c, to_s * 0.94, 0.3)
		set_dim(0.4 + 0.08 * float(tier), 0.3)
		await wait(0.5)
		wobble(card, 0.06 + 0.02 * float(tier), 0.3)
		await wait(0.4)
		await flip_reveal(card, res, 0.36, 1.0, to_s)
		await wait(0.9)
		hurry = h0
		card.set("idle", true)
		card.set("hover_tilt", true)
		return
	card.set("hover_tilt", false)
	card.set("idle", false)
	if shell != null:
		shell.sfx("card_flip", -6.0, 0.75)
	lift(card, to_c, to_s * 0.94, 0.42)
	card.call("kick_glow", 0.6 + 0.25 * float(tier))
	set_dim(0.4 + 0.1 * float(tier), 0.45)
	await wait(0.26 + 0.02 * float(tier))
	wobble(card, 0.07 + 0.025 * float(tier), 0.34 + 0.05 * float(tier))
	await wait(0.2 + 0.04 * float(tier))
	if tier >= 3:
		await build(card, tier)
	elif tier == 2:
		card.call("kick_glow", 1.0)
		await wait(0.16)
	await flip_reveal(card, res, -1.0, 1.0, to_s)
	await wait(0.8 if tier >= 4 else (0.45 if tier >= 3 else 0.3))
	card.set("idle", true)
	card.set("hover_tilt", true)


# ====================================================================
# 结果标签（自己画的 Control，挂在 front 上面、跟着页一起震）
# ====================================================================

## 印章：新得（朱）/ 觉醒 n/4（金）/ +1 份（石青；2026-11-27 消耗品，原「余份」）。砸下来：大 → 回弹、带一点转角，落下那一下扬尘 + 闷响
## left = c 是印章左边的中点（侧栏里靠左排）；否则 c 是正中
func stamp(c: Vector2, outcome: String, n: int, tier: int, s := 1.0, sound := true, text := "", left := false) -> Control:
	var txt := "新得"
	var bg := STAMP_RED
	var fg := Color(1.0, 0.97, 0.9)
	match outcome:
		"awaken":
			txt = "觉醒 %d/4" % n
			bg = STAMP_GOLD
			fg = Color(0.22, 0.1, 0.02)
		"copy", "spare":
			txt = "+1 份"      # 2026-11-27 消耗品：觉醒满了，这一份只加份数（原「余份 ×n」；n = 手里的份数，印章上不写）
			bg = STAMP_SLATE
		"pity":
			txt = "保底"
			bg = Defs.tier_col(tier).darkened(0.35)
		"sealed":
			txt = "未启"          # 这枚传承还没开放（技能待参悟、不能装配）：结果上照实说
			bg = Color(0.16, 0.15, 0.19)
			fg = Color(0.8, 0.78, 0.84)
	if text != "":
		txt = text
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


## 觉醒四颗珠：aw_from 颗亮着，第 aw_to 颗过 delay 秒炸亮（珠子放大一下、外扩一圈光、出声）
func pips(c: Vector2, aw_from: int, aw_to: int, tier: int, s := 1.0, delay := 0.25) -> Control:
	var tc := Defs.tier_col(tier)
	var gap := 46.0 * s
	var pc := Control.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size = Vector2(gap * 4.0, 50.0 * s)
	pc.position = c - pc.size * 0.5
	pc.set_meta("lit", aw_from)
	pc.set_meta("kick", 0.0)
	pc.draw.connect(func() -> void:
		var lit := int(pc.get_meta("lit"))
		var kk := float(pc.get_meta("kick"))
		for i in 4:
			var p := Vector2(gap * (float(i) + 0.5), pc.size.y * 0.5)
			var on := i < lit
			var r := 13.0 * s * (1.0 + (0.8 * kk if i == lit - 1 and lit > aw_from else 0.0))
			var dia := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
			var sh := PackedVector2Array()
			for q in dia:
				sh.append(q + Vector2(0, 3.0 * s))
			pc.draw_colored_polygon(sh, Color(0, 0, 0, 0.5))
			pc.draw_colored_polygon(dia, tc.lerp(Color.WHITE, 0.25) if on else Color(0.08, 0.075, 0.1))
			var loop := dia.duplicate()
			loop.append(dia[0])
			pc.draw_polyline(loop, Color(1, 0.95, 0.8, 0.9) if on else Color(1, 1, 1, 0.3), 2.0 * s, true)
			if on:
				pc.draw_circle(p, r * 1.9, Color(tc, 0.16), true, -1.0, true))
	add_child(pc)
	if aw_to > aw_from:
		var tw := MetaKit.tween(pc)
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void:
			pc.set_meta("lit", aw_to)
			var p := pc.position + Vector2(gap * (float(aw_to - 1) + 0.5), pc.size.y * 0.5)
			ring(p, tc, 10.0 * s, 110.0 * s, 0.5, 8.0 * s)
			sparks(p, tc.lerp(Color.WHITE, 0.4), int(16 * s) + 4, 380.0 * s, 14.0 * s)
			if shell != null:
				shell.burst(shell.to_ui(stage, p), tc.lerp(Color.WHITE, 0.4), int(18 * s) + 4, 520.0 * s, "spark", 18.0 * s)
				shell.sfx("awaken", -3.0 if s >= 0.8 else -10.0))
		tw.tween_method(func(v: float) -> void:
			pc.set_meta("kick", v)
			pc.queue_redraw(), 1.0, 0.0, 0.45)
	return pc


# ====================================================================
# 预热：新着色器在网页兼容渲染器里第一次画会卡一下，开页时偷偷画两块 8 像素的
# ====================================================================

## 放射光走 ColorRect（和真用的时候一样）；卷轴真用的时候走 canvas_item_add_triangle_array（另一种批次 = 网页上另一个着色器变体），
## 预热也照它画一小块三角形数组
static func prime(host: Node) -> void:
	if host == null or not host.is_inside_tree():
		return
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.position = Vector2(2, 2)
	box.modulate = Color(1, 1, 1, 0.02)
	var r := ColorRect.new()
	r.size = Vector2(8, 8)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load(RAYS_SHADER) as Shader
	r.material = m
	box.add_child(r)
	var tri := Control.new()
	tri.size = Vector2(8, 8)
	tri.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m2 := ShaderMaterial.new()
	m2.shader = load(REEL_SHADER) as Shader
	if ResourceLoader.exists("res://assets/inherit/card_back_mono.png"):
		m2.set_shader_parameter("back_tex", load("res://assets/inherit/card_back_mono.png"))
	m2.set_shader_parameter("noise_tex", load(NOISE_PATH))
	tri.material = m2
	tri.draw.connect(func() -> void:
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(8, 0), Vector2(8, 8), Vector2(0, 8)])
		var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		var cols := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
		RenderingServer.canvas_item_add_triangle_array(tri.get_canvas_item(), PackedInt32Array([0, 1, 2, 0, 2, 3]), pts, cols, uvs))
	box.add_child(tri)
	host.add_child(box)
	host.get_tree().create_timer(1.2, true, false, true).timeout.connect(box.queue_free)
