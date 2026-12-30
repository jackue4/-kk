extends CanvasLayer
## 杀怪修为飘字（2026-12-04，用户：「我希望击杀怪物获得的经验，通过富文本的形式漂浮在玩家旁边，富文本风格卡通明亮一点，
## 不同经验数值的颜色不一样（做2D的即可），然后飞到玩家身体里面，注意整体的动效表现」）。
##
## 一条飘字的一生（insight_fx.gd 的灵光飞到主角身上那一刻 spawn）：
##   ① 弹出（0.3 秒）：从主角胸口往身侧一个槽位「蹦」出来——弹性放大（过冲 1.25 再回 1）、带一点歪头，
##      字一个个往上跳一下（RichTextEffect「xphop」），身后炸一小圈星星和一个软光晕；
##   ② 悬停（到 HOLD_END）：慢慢往上漂一点、轻轻上下浮，一道高光从左扫到右；这期间又到了修为就并进这一条（数字滚上去、再弹一下），
##      不刷一排；
##   ③ 吸入（ABSORB 秒）：沿一条往上拱的弧线加速飞回胸口、越飞越小、顺着飞的方向拉长，身后拖一串小亮点；
##   ④ 到了：胸口一圈亮环往外扩 + 几颗星星迸开，回调 on_absorb(数, 档)——修为条从这时候才涨（player_plate.gd 的经验条跟着闪一下）。
## 颜色分四档（按「这个境界打一只普通怪」的几倍定，tier_for）：0 薄荷青 / 1 金黄 / 2 桃粉 / 3 彩虹（字一个个换色、流动）。
## 字体：随包的正文黑体加粗（FontVariation embolden），粗描边 + 下沉投影，卡通贴纸的感觉；字号只有四档固定值（换字号会现画字形），动画全靠缩放。
## 一个 _process 推所有飘字和小粒子（一个 Node2D 统一画），不起 Tween；同时最多 MAX_LIVE 条，再多就让最老的提前吸入。
## 故意不写 class_name：用 preload 引用（insight_fx.gd）。

const SfxLib := preload("res://scripts/sfx.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const Prog := preload("res://scripts/progression.gd")

const POP_T := 0.30
const HOLD_END := 0.85           # 弹出 + 悬停一共这么久，然后开始吸入
const ABSORB := 0.42
const MERGE_UNTIL := 0.62        # 这条还没过这个时刻，新到的修为就并进来
const MERGE_MAX_AGE := 1.8       # 并来并去最长也就活这么久（连着杀也会按时飞进去）
const MAX_LIVE := 5
## [字号, 填色 A（左）, 填色 B（右）, 描边, 投影, 光晕]
const TIERS := [
	[40, Color(0.80, 1.0, 0.90), Color(0.24, 0.90, 0.72), Color(0.04, 0.24, 0.24), Color(0.02, 0.12, 0.14, 0.55), Color(0.45, 1.0, 0.85)],
	[48, Color(1.0, 0.98, 0.62), Color(1.0, 0.70, 0.16), Color(0.32, 0.14, 0.0), Color(0.22, 0.09, 0.0, 0.55), Color(1.0, 0.86, 0.35)],
	[56, Color(1.0, 0.84, 0.97), Color(1.0, 0.33, 0.70), Color(0.30, 0.03, 0.22), Color(0.20, 0.0, 0.14, 0.55), Color(1.0, 0.55, 0.85)],
	[64, Color(1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0), Color(0.16, 0.06, 0.30), Color(0.10, 0.02, 0.20, 0.6), Color(0.85, 0.7, 1.0)],
]
const OUTLINE := [12, 13, 14, 15]
const TAG_K := 0.56              # 「修为」两个字的字号比例

var on_absorb := Callable()      # func(amount: float, tier: int)
var player: Node3D
var lite := false                # 手机档：粒子少一半
## 自检用
var spawned := 0
var merged := 0
var absorbed := 0
var tier_n := [0, 0, 0, 0]

var _font: Font
var _live: Array = []
var _pool: Array = []
var _fx: FxDraw
var _side := 1.0
var _last_us := 0
var _warm := 0


static func tier_for(amount: float, realm: int, rich: bool) -> int:
	var r := clampi(realm, 0, Prog.REALMS - 1)
	var base := maxf(Prog.insight(Prog.REALM_MOB_LV[r], 1.0, Prog.REALM_REGION[r]), 0.001)
	var k := amount / base
	var t := 0 if k < 1.8 else (1 if k < 4.5 else (2 if k < 11.0 else 3))
	return maxi(t, 1) if rich else t


## 胸口在屏幕上的位置
func _chest() -> Vector2:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_instance_valid(player):
		return get_viewport().get_visible_rect().size * 0.5
	var c: Vector3 = player.global_position + Vector3(0.0, 1.15, 0.0)
	if cam.is_position_behind(c):
		return get_viewport().get_visible_rect().size * 0.5
	return cam.unproject_position(c)


## 屏幕越大字越大：按 900 高定的像素，手机竖向小屏也不至于糊成一团
func _ui_k() -> float:
	return clampf(get_viewport().get_visible_rect().size.y / 900.0, 0.75, 1.6)


func _ready() -> void:
	layer = 3
	var base := UiStyle.bundled(UiStyle.BODY_FILE)
	if base == null:
		base = ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_embolden = 0.85
	_font = fv
	_fx = FxDraw.new()
	add_child(_fx)
	_warm = 3


func _exit_tree() -> void:
	clear()


## 换场景 / 局结束：还没飞进去的直接算到
func clear() -> void:
	for n: Dictionary in _live:
		_credit(n)
		(n["holder"] as Node2D).visible = false
		_pool.append(n)
	_live.clear()
	if _fx != null:
		_fx.parts.clear()
		_fx.queue_redraw()


func live_count() -> int:
	return _live.size()


func spawn(amount: float, tier: int) -> void:
	if amount <= 0.0:
		return
	tier = clampi(tier, 0, 3)
	# 并进最新那一条（还在弹出 / 悬停的前半段）
	if not _live.is_empty():
		var last: Dictionary = _live[_live.size() - 1]
		if float(last["t"]) < MERGE_UNTIL and float(last["age"]) < MERGE_MAX_AGE:
			last["amt"] = float(last["amt"]) + amount
			var nt := maxi(int(last["tier"]), tier)
			if nt != int(last["tier"]):
				last["tier"] = nt
				_style(last)
			last["t"] = minf(float(last["t"]), POP_T)
			last["bump"] = 0.0
			_set_text(last)
			_burst(last["slot_pos"] as Vector2, int(last["tier"]), 4)
			merged += 1
			return
	while _live.size() >= MAX_LIVE:
		# 太多了：最老那条（还没吸入的）提前飞进去
		var hurried := false
		for n: Dictionary in _live:
			if float(n["t"]) < HOLD_END:
				n["t"] = HOLD_END
				hurried = true
				break
		if not hurried:
			_finish(0)
	var n: Dictionary = _pool.pop_back() if not _pool.is_empty() else _new_node()
	n["amt"] = amount
	n["shown"] = amount * 0.35        # 数字从三成滚上去
	n["tier"] = tier
	n["t"] = 0.0
	n["age"] = 0.0
	n["bump"] = 9.0
	_side = -_side
	n["side"] = _side
	n["up"] = 0.0
	n["trail_t"] = 0.0
	_style(n)
	_set_text(n)
	# 新的出在原位，还在悬停的老字往上让一格（最多让两格）
	for o: Dictionary in _live:
		if float(o["t"]) < HOLD_END:
			o["up"] = minf(float(o["up"]) + 1.0, 2.0)
	var c := _chest()
	n["slot_pos"] = c
	_place(n, c, 0.0)
	(n["holder"] as Node2D).visible = true
	_live.append(n)
	spawned += 1
	tier_n[tier] += 1


func _new_node() -> Dictionary:
	var holder := Node2D.new()
	var glow := Glow.new()
	holder.add_child(glow)
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.scroll_active = false
	r.fit_content = false
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.clip_contents = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_override("normal_font", _font)
	var fx := HopFx.new()
	r.install_effect(fx)
	holder.add_child(r)
	add_child(holder)
	move_child(_fx, get_child_count() - 1)      # 粒子压在字上面（吸入的拖尾、到达的星星）
	return {"holder": holder, "rtl": r, "fx": fx, "glow": glow}


func _style(n: Dictionary) -> void:
	var tier: int = n["tier"]
	var P: Array = TIERS[tier]
	var r: RichTextLabel = n["rtl"]
	var fx: HopFx = n["fx"]
	r.add_theme_font_size_override("normal_font_size", int(P[0]))
	r.add_theme_constant_override("outline_size", OUTLINE[tier])
	r.add_theme_color_override("font_outline_color", P[3])
	r.add_theme_color_override("default_color", P[1])
	r.add_theme_color_override("font_shadow_color", P[4])
	r.add_theme_constant_override("shadow_offset_x", 0)
	r.add_theme_constant_override("shadow_offset_y", 4)
	r.add_theme_constant_override("shadow_outline_size", OUTLINE[tier])
	fx.ca = P[1]
	fx.cb = P[2]
	fx.rainbow = tier == 3
	fx.t0 = 0.0
	var g: Glow = n["glow"]
	g.col = P[5]
	g.r = float(P[0]) * (1.05 + 0.12 * float(tier))


func _num(v: float) -> String:
	return Prog.short_num(maxf(roundf(v), 1.0))


func _set_text(n: Dictionary) -> void:
	var tier: int = n["tier"]
	var fs: int = TIERS[tier][0]
	var r: RichTextLabel = n["rtl"]
	var fx: HopFx = n["fx"]
	var num := "+" + _num(float(n["shown"]))
	var tag := "经验"
	fx.n = tag.length() + 1 + num.length()
	fx.tag_n = tag.length()
	r.text = "[center][xphop][font_size=%d]%s[/font_size] %s[/xphop][/center]" % [int(round(float(fs) * TAG_K)), tag, num]
	var tw := _font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x \
			+ _font.get_string_size(tag + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(float(fs) * TAG_K))).x
	var bw := tw + float(OUTLINE[tier]) * 2.0 + 48.0
	var bh := float(fs) * 1.7
	r.size = Vector2(bw, bh)
	r.position = Vector2(-bw * 0.5, -bh * 0.5)
	n["w"] = tw
	n["txt"] = num
	(n["glow"] as Glow).w = tw


func _credit(n: Dictionary) -> void:
	if on_absorb.is_valid():
		on_absorb.call(float(n["amt"]), int(n["tier"]))


func _finish(i: int) -> void:
	var n: Dictionary = _live[i]
	_live.remove_at(i)
	_credit(n)
	absorbed += 1
	SfxLib.play("xp_absorb", -17.0, randf_range(0.95, 1.15))
	(n["holder"] as Node2D).visible = false
	_pool.append(n)


## 星星 / 圆点 / 圈：放进 FxDraw 的粒子表
func _burst(at: Vector2, tier: int, count: int) -> void:
	var col: Color = TIERS[tier][5]
	var k := _ui_k()
	var m := maxi(2, count / 2) if lite else count
	for j in m:
		var a := TAU * (float(j) + randf() * 0.6) / float(m)
		var sp := randf_range(150.0, 290.0) * k * (1.0 + 0.15 * float(tier))
		var c := col if tier < 3 else Color.from_hsv(randf(), 0.55, 1.0)
		_fx.parts.append({"kind": 0, "pos": at, "vel": Vector2.from_angle(a) * sp, "t": 0.0, "life": randf_range(0.38, 0.55),
				"size": randf_range(7.0, 12.0) * k * (1.0 + 0.12 * float(tier)), "col": c, "rot": randf() * TAU, "spin": randf_range(-8.0, 8.0)})


func _ring_at(at: Vector2, tier: int) -> void:
	var k := _ui_k()
	_fx.parts.append({"kind": 2, "pos": at, "vel": Vector2.ZERO, "t": 0.0, "life": 0.34, "size": (46.0 + 10.0 * float(tier)) * k,
			"col": TIERS[tier][5], "rot": 0.0, "spin": 0.0})
	_fx.parts.append({"kind": 3, "pos": at, "vel": Vector2.ZERO, "t": 0.0, "life": 0.22, "size": (34.0 + 8.0 * float(tier)) * k,
			"col": Color(1, 1, 1), "rot": 0.0, "spin": 0.0})


static func _out_back(x: float, s := 2.2) -> float:
	var y := x - 1.0
	return 1.0 + (s + 1.0) * y * y * y + s * y * y


## 摆一条：c = 胸口屏幕位置
func _place(n: Dictionary, c: Vector2, dt: float) -> void:
	var t: float = n["t"]
	var tier: int = n["tier"]
	var k := _ui_k()
	var holder: Node2D = n["holder"]
	var side: float = n["side"]
	# 槽位：身侧偏上，左右交替；老字被新字顶上去（up 格，滑过去不跳）
	var up_s: float = n.get("up_s", 0.0)
	up_s = lerpf(up_s, float(n["up"]), 1.0 - exp(-14.0 * dt)) if dt > 0.0 else float(n["up"])
	n["up_s"] = up_s
	var slot := c + Vector2(side * (92.0 + 10.0 * float(tier)), -72.0 - up_s * float(TIERS[tier][0]) * 1.05) * k
	var s := 1.0
	var rot := 0.0
	var pos := slot
	var a := 1.0
	if t < POP_T:
		var e := t / POP_T
		pos = c.lerp(slot, _out_back(e, 1.6))
		s = lerpf(0.25, 1.0, _out_back(e, 2.6))
		rot = deg_to_rad(-14.0 * side) * (1.0 - e) + deg_to_rad(-4.0 * side) * e
		a = clampf(e * 4.0, 0.0, 1.0)
	elif t < HOLD_END:
		var h := (t - POP_T) / (HOLD_END - POP_T)
		pos = slot + Vector2(0.0, -16.0 * k * h + sin(t * 9.0) * 2.5 * k)
		rot = deg_to_rad(-4.0 * side) * (1.0 - h) + deg_to_rad(sin(t * 7.0) * 1.5)
	else:
		# 吸入：二次贝塞尔（控制点在槽位上方、往外一点），加速飞回胸口
		var e := clampf((t - HOLD_END) / ABSORB, 0.0, 1.0)
		# 先往外一缩（蓄一下），再越来越快地被吸进去（back-in）
		var cb := 1.5
		var ee := (cb + 1.0) * e * e * e - cb * e * e
		var p0 := slot + Vector2(0.0, -16.0 * k)
		var p1 := p0 + Vector2(side * 46.0, -64.0) * k
		var q := clampf(ee, 0.0, 1.0)
		pos = p0.lerp(p1, q).lerp(p1.lerp(c, q), q)
		if ee < 0.0:
			pos = p0 + (p0 - c).normalized() * (-ee) * 60.0 * k      # 往反方向蓄的那一下
		s = lerpf(1.0, 0.22, q) * (1.0 + maxf(-ee, 0.0) * 1.2)
		rot = deg_to_rad(8.0 * side) * ee      # 拐进去时歪一点头
		a = 1.0 - clampf((e - 0.8) / 0.2, 0.0, 1.0) * 0.6
		n["slot_pos"] = pos
	if t < HOLD_END:
		n["slot_pos"] = pos
	# 并进来的那一下：再弹一次
	var bump: float = n["bump"]
	if bump < 0.22:
		s *= 1.0 + 0.28 * sin(bump / 0.22 * PI) * (1.0 - bump / 0.22)
	holder.position = pos
	holder.rotation = rot
	if t >= HOLD_END:
		# 顺着飞的方向拉长一点
		var e := clampf((t - HOLD_END) / ABSORB, 0.0, 1.0)
		holder.scale = Vector2(s * (1.0 - 0.25 * e), s * (1.0 + 0.35 * e)) * k
	else:
		holder.scale = Vector2.ONE * s * k
	holder.modulate.a = a
	var g: Glow = n["glow"]
	g.a = (0.55 if t < HOLD_END else 0.35) * clampf(t / 0.12, 0.0, 1.0)
	g.pulse = t
	g.queue_redraw()


func _process(_dt: float) -> void:
	var us := Time.get_ticks_usec()
	var dt := clampf(float(us - _last_us) * 1e-6, 0.0, 0.1) if _last_us > 0 else 0.0
	_last_us = us
	if _live.is_empty() and _warm <= 0 and _fx.parts.is_empty():
		return
	if _warm > 0:
		_do_warm()
	var c := _chest()
	var i := 0
	while i < _live.size():
		var n: Dictionary = _live[i]
		var t0: float = n["t"]
		var t: float = t0 + dt
		n["t"] = t
		n["age"] = float(n["age"]) + dt
		n["bump"] = float(n["bump"]) + dt
		(n["fx"] as HopFx).t0 = t
		# 数字往真数滚
		var amt: float = n["amt"]
		var sh: float = n["shown"]
		if sh < amt:
			sh = minf(amt, sh + maxf((amt - sh) * (1.0 - exp(-16.0 * dt)), amt * dt * 1.5))
			n["shown"] = sh
			var txt := "+" + _num(sh)
			if txt != str(n["txt"]):
				_set_text(n)
		if t0 < 0.02 and t >= 0.02:
			_burst(c, int(n["tier"]), 6 + 2 * int(n["tier"]))
		if t >= HOLD_END + ABSORB:
			_ring_at(c, int(n["tier"]))
			_burst(c, int(n["tier"]), 5 + int(n["tier"]))
			_finish(i)
			continue
		_place(n, c, dt)
		# 吸入时身后拖一串小亮点
		if t >= HOLD_END:
			n["trail_t"] = float(n["trail_t"]) + dt
			var gap := 0.03 if lite else 0.016
			while float(n["trail_t"]) >= gap:
				n["trail_t"] = float(n["trail_t"]) - gap
				var tier: int = n["tier"]
				var col: Color = TIERS[tier][5] if tier < 3 else Color.from_hsv(fmod(t * 1.6, 1.0), 0.5, 1.0)
				_fx.parts.append({"kind": 1, "pos": (n["holder"] as Node2D).position, "vel": Vector2.ZERO, "t": 0.0, "life": 0.26,
						"size": (9.0 + 2.0 * float(tier)) * _ui_k(), "col": col, "rot": 0.0, "spin": 0.0})
		i += 1
	_fx.step(dt)


## 头几帧：四档字号把会用到的字排一遍（几乎透明），字形第一次用要现画，别留到第一只怪倒下
func _do_warm() -> void:
	_warm -= 1
	if _pool.size() < 1:
		_pool.append(_new_node())
	var n: Dictionary = _pool[0]
	var r: RichTextLabel = n["rtl"]
	var h: Node2D = n["holder"]
	if _warm <= 0:
		h.visible = false
		r.text = ""
		return
	var bb := ""
	for tier in 4:
		var fs: int = TIERS[tier][0]
		bb += "[font_size=%d]经验[/font_size][font_size=%d] +0123456789.万亿[/font_size]\n" % [int(round(float(fs) * TAG_K)), fs]
	r.text = bb
	r.size = Vector2(900, 400)
	h.position = Vector2(-2000, -2000)
	h.modulate.a = 0.01
	h.visible = true


# ---------- 逐字效果：出场一个个往上蹦、渐变色、一道高光扫过；彩虹档每个字换色流动 ----------
class HopFx extends RichTextEffect:
	var bbcode := "xphop"
	var t0 := 0.0            # 这条飘字活了多久（_process 写）
	var ca := Color.WHITE
	var cb := Color.WHITE
	var n := 1
	var tag_n := 2
	var rainbow := false

	func _process_custom_fx(fx: CharFXTransform) -> bool:
		var i := float(fx.relative_index)
		var t := t0
		# 一个个往上蹦：第 i 个字晚 0.03 秒，蹦起来再落下（带一点挤压）
		var lt := t - 0.06 - i * 0.03
		var hop := 0.0
		if lt > 0.0 and lt < 0.22:
			hop = sin(lt / 0.22 * PI) * 9.0
		# 悬停时整行轻轻起伏一个小波浪
		var wave := sin(t * 8.0 - i * 0.7) * 1.6
		fx.offset = Vector2(0.0, -hop + wave)
		var u := clampf(i / maxf(float(n - 1), 1.0), 0.0, 1.0)
		var col := ca.lerp(cb, u)
		if rainbow:
			col = Color.from_hsv(fmod(t * 0.9 + i * 0.09, 1.0), 0.62, 1.0)
		elif int(i) < tag_n:
			col = Color.WHITE.lerp(cb, 0.35)      # 「修为」两个字淡一点，数字是主角
		# 高光：弹出后从左往右扫一道
		var sw := (t - 0.32) * 18.0 - i
		col = col.lerp(Color.WHITE, exp(-sw * sw * 0.35) * 0.8)
		fx.color = Color(col, fx.color.a)
		return true


# ---------- 字后面的软光晕（几圈半透明圆叠出来，不用着色器） ----------
class Glow extends Node2D:
	## 2026-12-04 用户：「好像底部有个小光影的表现，优化一下」——原来是四圈硬边半透明椭圆叠的，看得出一圈圈的灰椭圆。
	## 改成一张平滑的径向渐变（中心最亮、边缘淡到 0，没有硬边），按字的宽度铺，整体更淡
	var col := Color.WHITE
	var r := 40.0               # 字号量级（高度按它）
	var w := 0.0                # 字的宽度（0 = 按 r 估）
	var a := 0.5
	var pulse := 0.0
	static var _tex: GradientTexture2D

	static func soft_tex() -> GradientTexture2D:
		if _tex == null:
			var g := Gradient.new()
			g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
			g.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
			g.colors = PackedColorArray([Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.62), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.0)])
			var t := GradientTexture2D.new()
			t.gradient = g
			t.fill = GradientTexture2D.FILL_RADIAL
			t.fill_from = Vector2(0.5, 0.5)
			t.fill_to = Vector2(1.0, 0.5)
			t.width = 128
			t.height = 128
			_tex = t
		return _tex

	func _draw() -> void:
		if a <= 0.01:
			return
		var k := 1.0 + 0.04 * sin(pulse * 10.0)
		var ww := (w if w > 0.0 else r * 3.4) * 1.3 * k
		var hh := r * 1.75 * k
		draw_texture_rect(soft_tex(), Rect2(Vector2(-ww * 0.5, -hh * 0.5), Vector2(ww, hh)), false, Color(col.lerp(Color.WHITE, 0.25), a * 0.42))


# ---------- 所有小粒子：0 四角星 / 1 拖尾圆点 / 2 扩散亮环 / 3 白闪圆 ----------
class FxDraw extends Node2D:
	var parts: Array = []

	func step(dt: float) -> void:
		if parts.is_empty():
			return
		var i := parts.size() - 1
		while i >= 0:
			var p: Dictionary = parts[i]
			var t: float = float(p["t"]) + dt
			if t >= float(p["life"]):
				parts.remove_at(i)
				i -= 1
				continue
			p["t"] = t
			var v: Vector2 = p["vel"]
			p["pos"] = (p["pos"] as Vector2) + v * dt
			p["vel"] = v * exp(-5.0 * dt)
			p["rot"] = float(p["rot"]) + float(p["spin"]) * dt
			i -= 1
		queue_redraw()

	func _star(c: Vector2, r: float, rot: float, col: Color) -> void:
		if r < 1.0:
			return      # 太小了三角化会失败
		var pts := PackedVector2Array()
		for j in 8:
			var rr := r if j % 2 == 0 else r * 0.32
			pts.append(c + Vector2.from_angle(rot + TAU * float(j) / 8.0) * rr)
		draw_colored_polygon(pts, col)

	func _draw() -> void:
		for p: Dictionary in parts:
			var e := float(p["t"]) / float(p["life"])
			var col: Color = p["col"]
			var pos: Vector2 = p["pos"]
			var sz: float = p["size"]
			match int(p["kind"]):
				0:
					var s := sz * (1.0 - e * e) * (0.6 + 0.4 * minf(e * 6.0, 1.0))
					_star(pos, s * 1.35, float(p["rot"]), Color(col, 0.95 * (1.0 - e)))
					_star(pos, s * 0.6, float(p["rot"]), Color(1, 1, 1, 0.9 * (1.0 - e)))
				1:
					draw_circle(pos, sz * (1.0 - e), Color(col, 0.85 * (1.0 - e)))
					draw_circle(pos, sz * 0.45 * (1.0 - e), Color(1, 1, 1, 0.9 * (1.0 - e)))
				2:
					var rr := sz * (0.3 + 0.9 * (1.0 - pow(1.0 - e, 3.0)))
					draw_arc(pos, rr, 0.0, TAU, 40, Color(col, 0.95 * (1.0 - e)), maxf(7.0 * (1.0 - e), 1.5), true)
				3:
					draw_circle(pos, sz * (0.5 + 0.5 * e), Color(col, 0.75 * (1.0 - e)))
