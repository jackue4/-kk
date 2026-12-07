extends Control
## 十连的「老虎机」（2026-11-27）：十个竖着的小卷轴排成最后那 2 × 5 的格子，每格一扇窗、窗里一串按品阶染色的卡背往下飞。
## 用户原话：「十连抽的时候，我希望屏幕上多展示几个抽卡滚动的效果，现在十连抽的时候，也只有一个滚动抽卡的样式，不够爽」。
## 单抽的横卷轴（draw_reel.gd）不动；这里是十连专用。
##
## 画法：十列一起只有一个画布项、一次 canvas_item_add_triangle_array（同一个 shaders/inherit_reel.gdshader，mode = 1 竖排）：
##   每格一块四边形，CPU 先按那一列的窗裁好（UV 跟着裁）；每列的运动模糊长度编进 UV.x（4 ×（品阶 + 5 × 模糊档））——所以十列共用一个材质、
##   一次画完。窗的底 / 上下两头的暗渐变 + 金框 / 加色的光（落定闪一下、神阶那列的金光）是三个子控件（普通画法）。
## 坐标：每列 x = 走了多远（像素）；第 i 格的中心 y = 窗心 y + x − i × pitch（x 变大 = 卡往下走；x == R × pitch 时第 R 格正好停在窗心）。
## 用法（page_draw._reel_bank）：
##   b.setup(wins, cell, gap)；R = b.plan(c, delay, t_stop, kind) 先排好每列的时间线（kind = "plain" / "hi" / "top"），
##   按 R 生成卡带 → b.set_col(c, tiers, icons, boosted) → b.start()。每列落定（回弹完）发 landed(c)，全落定发 done。
##   rush(k) = 点一下跳过（还在转的列一列接一列很快停下，落点不变）。
## 声音：所有列共用一条咔哒队（两声至少隔 TICK_GAP 秒，和 dissolve_fx 的「叮」一个做法），慢下来那列换成更沉的一声；落定的「咚」由页里放。
## 故意不写 class_name。

signal landed(c: int)
signal done

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const SHADER_PATH := "res://shaders/inherit_reel.gdshader"
const BACK_MONO := "res://assets/inherit/card_back_mono.png"
const NOISE_PATH := "res://fx/cine/cine_noise.png"
const GLOW_PATH := "res://assets/inherit/glow.png"
const ATLAS_PATH := "res://assets/inherit/reel_icons.png"
const ATLAS_CELL := 128
const ATLAS_COLS := 4
const ATLAS_PAD := 12
const PAD := Vector2(0.16, 0.1)        # 每格四边形比卡多出去多少（辉光；窗会再裁）
const BLUR_K := 0.011                  # 速度（像素 / 秒）→ 模糊长度（像素）
const BLUR_MAX_F := 0.4                # 模糊最长 = 卡高的多少（编码上限）
const BLUR_Q := 31.0                   # 模糊分几档编进 UV
const TICK_GAP := 0.048                # 咔哒队：两声至少隔多久
const GOLD := Color(1.0, 0.8, 0.38)
const V_CELLS := 17.0                  # 全速时每秒滚过几格

static var _shader: Shader
static var _back: Texture2D
static var _noise: Texture2D
static var _glow: Texture2D
static var _atlas: Texture2D


class Col:
	var tiers: Array = []
	var icons := {}
	var boosted := {}
	var x := 0.0
	var vel := 0.0
	var blur := 0.0
	var segs: Array = []
	var seg_t := 0.0
	var seg_x0 := 0.0
	var running := false
	var started := false
	var cur := -99999
	var kick := PackedFloat32Array()
	var R := 0
	var kind := "plain"
	var landed := false
	var plucked := false
	var land_k := 0.0                  # 落定那一下窗框闪（1 → 0）
	var dim := 0.0                     # 落定以后窗里别的格压暗
	var heat := 0.0                    # 神阶那列：金光（滚动）
	var heat_t := 0.0
	var shade := 0.0                   # 别的列让位（神阶那列转着时压暗）
	var shade_t := 0.0
	var bounce := 0.0                  # 落定那一下窗往下顿一下（像素）


var shell
var lite := false
var cell := Vector2(180, 270)
var gap := 20.0
var wins: Array = []                   # 每列的窗（本地坐标 Rect2）
var cols: Array = []
var frame_a := 1.0                     # 窗框 / 窗底整体浓淡（收场时淡掉）

var _mat: ShaderMaterial
var _t := 0.0
var _under: Control
var _over: Control
var _fx: Control
var _snd: AudioStreamPlayer
var _snd_slow: AudioStreamPlayer
var _tick_cd := 0.0
var _rng := RandomNumberGenerator.new()
var _left := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
		_back = load(BACK_MONO) as Texture2D if ResourceLoader.exists(BACK_MONO) else null
		_noise = load(NOISE_PATH) as Texture2D
		_glow = load(GLOW_PATH) as Texture2D if ResourceLoader.exists(GLOW_PATH) else null
		_atlas = load(ATLAS_PATH) as Texture2D if ResourceLoader.exists(ATLAS_PATH) else null
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("back_tex", _back)
	_mat.set_shader_parameter("noise_tex", _noise)
	_mat.set_shader_parameter("icon_atlas", _atlas)
	var n_hi := 0
	for e: Dictionary in Defs.ROSTER:
		n_hi += 1 if (int(e["tier"]) >= 3 and int(e["tier"]) <= Defs.DRAW_TOP) else 0      # 同 draw_reel.hi_ids()：帝阶不进图集
	_mat.set_shader_parameter("atlas_grid", Vector2(ATLAS_COLS, maxi(int(ceil(float(n_hi) / float(ATLAS_COLS))), 1)))
	_mat.set_shader_parameter("atlas_pad", float(ATLAS_PAD) / float(ATLAS_CELL))
	_mat.set_shader_parameter("mode", 1)
	_mat.set_shader_parameter("blur", BLUR_MAX_F)
	material = _mat
	_rng.randomize()


func _ready() -> void:
	_under = Control.new()
	_under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under.show_behind_parent = true
	_under.draw.connect(_draw_under)
	add_child(_under)
	_over = Control.new()
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)
	_fx = Control.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_fx.material = add
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	_snd = AudioStreamPlayer.new()
	_snd.max_polyphony = 3
	add_child(_snd)
	_snd_slow = AudioStreamPlayer.new()
	_snd_slow.max_polyphony = 3
	add_child(_snd_slow)
	if ResourceLoader.exists("res://assets/audio/inherit/reel_tick.ogg"):
		_snd.stream = load("res://assets/audio/inherit/reel_tick.ogg")
	if ResourceLoader.exists("res://assets/audio/inherit/reel_slow.ogg"):
		_snd_slow.stream = load("res://assets/audio/inherit/reel_slow.ogg")
	resized.connect(_on_resized)
	_on_resized()


func _on_resized() -> void:
	if _under != null:
		for c: Control in [_under, _over, _fx]:
			c.size = size
	queue_redraw()


## wins = 每列的窗（本地坐标）；c = 一格多大；g = 格间距
func setup(p_wins: Array, c: Vector2, g: float) -> void:
	wins = p_wins.duplicate()
	cell = c
	gap = g
	cols.clear()
	for i in wins.size():
		var col := Col.new()
		col.x = 2.0 * pitch()
		col.cur = 2
		cols.append(col)
	_left = wins.size()


## 窗挪了（画面大小变了）：卡带不动、只换窗
func set_wins(p_wins: Array, c: Vector2, g: float) -> void:
	var k := c.y / maxf(cell.y, 1.0)
	wins = p_wins.duplicate()
	cell = c
	gap = g
	for col: Col in cols:
		col.x *= k
		for s: Dictionary in col.segs:
			for key: String in ["to", "v0", "v1"]:
				if s.has(key):
					s[key] = float(s[key]) * k
		col.seg_x0 *= k


func pitch() -> float:
	return cell.y + gap


func count() -> int:
	return cols.size()


func is_landed(c: int) -> bool:
	return c >= 0 and c < cols.size() and (cols[c] as Col).landed


## 排第 c 列的时间线（启动前调）：delay 秒后起转（先往上一顿、再加速到全速），t_stop 秒时减速到位（不算回弹）。
## kind："plain" 普通（减速 0.42 秒、冲过一点再弹回）/ "hi" 天阶（减速长一点）/ "top" 神阶（长长地减速、停在前一格的边上、憋一下、再慢慢蹭进来）。
## top_k = 第二张神阶起短一点（1 = 第一张）。返回结果放在第几格（卡带至少要 R + 3 格）
func plan(c: int, delay: float, t_stop: float, kind := "plain", top_k := 1.0) -> int:
	var col: Col = cols[c]
	var p := pitch()
	var V := V_CELLS * p
	var x0 := col.x
	var wind := 0.16
	var ta := 0.3
	var da := V * ta * 0.5
	var td := 0.42
	var P := 2.2
	var ovs := 0.13 * p
	match kind:
		"hi":
			td = 0.62
			P = 2.4
			ovs = 0.16 * p
		"top":
			td = 1.9 * top_k
			P = 2.5                       # 别太陡：最后一秒还在一格格地蹭（停着不动就没了紧张感）
			ovs = 0.0
	var dd := V * td / P
	var tc_want := maxf(t_stop - delay - wind - ta - td, 0.05)
	var land_off := -0.55 * p if kind == "top" else ovs
	var reach := x0 - 0.18 * p + da + V * tc_want + dd       # 减速段停在哪（大致）
	var R := maxi(int(round((reach - land_off) / p)), 6)
	var x_dec_end := float(R) * p + land_off
	var tc := maxf((x_dec_end - (x0 - 0.18 * p + da) - dd) / V, 0.0)
	var x_acc_end := x0 - 0.18 * p + da
	var segs: Array = []
	if delay > 0.0:
		segs.append({"hold": delay})
	segs.append({"to": x0 - 0.18 * p, "dur": wind, "ease": "inout"})
	segs.append({"to": x_acc_end, "dur": ta, "ease": "in", "p": 2.0})
	if tc > 0.0:
		segs.append({"v0": V, "v1": V, "to": x_acc_end + V * tc})
	segs.append({"to": x_dec_end, "dur": td, "ease": "out", "p": P, "dec": true})
	if kind == "top":
		segs.append({"hold": 0.34 * top_k})
		segs.append({"to": float(R) * p - 0.5 * p + _rng.randf_range(0.1, 0.18) * p, "dur": 0.6, "ease": "inout"})
		segs.append({"hold": 0.14})
		segs.append({"to": float(R) * p, "dur": 0.3, "ease": "inout"})
	else:
		segs.append({"to": float(R) * p, "dur": 0.16 if kind == "plain" else 0.2, "ease": "inout"})
	col.segs = segs
	col.R = R
	col.kind = kind
	return R


## 卡带：tiers[R] 就是结果的品阶；icons = 下标 → 图集格子；boosted = 下标 → true（紫火章）
func set_col(c: int, p_tiers: Array, p_icons: Dictionary, p_boosted: Dictionary) -> void:
	var col: Col = cols[c]
	col.tiers = p_tiers.duplicate()
	col.icons = p_icons.duplicate()
	col.boosted = p_boosted.duplicate()
	col.kick.resize(col.tiers.size())
	col.kick.fill(0.0)


func start() -> void:
	for col: Col in cols:
		col.running = not col.segs.is_empty()
		col.started = true
		col.seg_t = 0.0
		col.seg_x0 = col.x
	_left = 0
	for col: Col in cols:
		_left += 1 if col.running else 0
	if _left == 0:
		done.emit()


func running() -> bool:
	return _left > 0


## 点一下跳过：还在转的列一列接一列很快停下（k = 每列多快；ff 给很小的数），落点不变
func rush(k := 1.0) -> void:
	var p := pitch()
	var n := 0
	for col: Col in cols:
		if not col.running:
			continue
		var to := float(col.R) * p
		var lead_in := maxf(to - col.x, 0.0)
		var dur := (0.2 + 0.07 * float(n)) * k
		if lead_in < 0.6 * p and col.x <= to:
			col.segs = [{"to": to, "dur": maxf(0.12 * k, 0.04), "ease": "inout"}]
		else:
			col.segs = [{"to": to + 0.1 * p, "dur": maxf(dur, 0.05), "ease": "out", "p": 2.4}, {"to": to, "dur": maxf(0.1 * k, 0.04), "ease": "inout"}]
		col.seg_t = 0.0
		col.seg_x0 = col.x
		n += 1


## 神阶那列：金光 / 别的列让位（页里在它开始长减速时调）
func heat(c: int, v: float) -> void:
	(cols[c] as Col).heat_t = v
	for i in cols.size():
		if i != c:
			(cols[i] as Col).shade_t = 0.55 * v


## 结果那格交给真卡（页里摆一张卡片控件盖上）
func pluck(c: int) -> void:
	(cols[c] as Col).plucked = true
	queue_redraw()


## 第 c 列结果格的中心（本地坐标）
func cell_center(c: int) -> Vector2:
	var w: Rect2 = wins[c]
	var col: Col = cols[c]
	return w.get_center() + Vector2(0.0, col.x - float(col.R) * pitch() + col.bounce)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	_tick_cd -= dt
	var p := pitch()
	for c in cols.size():
		var col: Col = cols[c]
		var x_prev := col.x
		if col.running:
			_step(col, dt, c)
		col.vel = lerpf(col.vel, (col.x - x_prev) / maxf(dt, 0.001), 1.0 - exp(-18.0 * dt))
		col.blur = lerpf(col.blur, minf(absf(col.vel) * BLUR_K, cell.y * BLUR_MAX_F), 1.0 - exp(-14.0 * dt))
		var cur := int(round(col.x / p))
		if cur != col.cur and col.started:
			var dir := 1 if cur > col.cur else -1
			var i := col.cur + dir
			var guard := 0
			while guard < 40:
				_crossed(col, i)
				guard += 1
				if i == cur:
					break
				i += dir
			col.cur = cur
		for k in col.kick.size():
			if col.kick[k] > 0.0:
				col.kick[k] = maxf(col.kick[k] - dt * 5.0, 0.0)
		col.land_k = maxf(col.land_k - dt * 1.8, 0.0)
		col.heat = lerpf(col.heat, col.heat_t, 1.0 - exp(-4.0 * dt))
		col.shade = lerpf(col.shade, col.shade_t, 1.0 - exp(-5.0 * dt))
		col.bounce = lerpf(col.bounce, 0.0, 1.0 - exp(-16.0 * dt))
	_mat.set_shader_parameter("t", _t)
	_mat.set_shader_parameter("taps", 4 if lite else 6)
	_mat.set_shader_parameter("card_px", cell)
	queue_redraw()
	_over.queue_redraw()
	_fx.queue_redraw()
	_under.queue_redraw()


func _step(col: Col, dt: float, c: int) -> void:
	if col.segs.is_empty():
		_finish(col, c)
		return
	var s: Dictionary = col.segs[0]
	col.seg_t += dt
	if s.has("hold"):
		if col.seg_t >= float(s["hold"]):
			_next_seg(col, c)
		return
	var to := float(s.get("to", col.x))
	var d := to - col.seg_x0
	var dur := float(s.get("dur", 0.0))
	if s.has("v0"):
		var v0 := float(s["v0"])
		var v1 := float(s.get("v1", 0.0))
		dur = 2.0 * absf(d) / maxf(absf(v0) + absf(v1), 1.0)
		var tt := minf(col.seg_t, dur)
		col.x = col.seg_x0 + signf(d) * (absf(v0) * tt + 0.5 * (absf(v1) - absf(v0)) / maxf(dur, 0.001) * tt * tt)
	else:
		var u := clampf(col.seg_t / maxf(dur, 0.001), 0.0, 1.0)
		var e := u
		match str(s.get("ease", "out")):
			"out":
				e = 1.0 - pow(1.0 - u, float(s.get("p", 3.0)))
			"inout":
				e = u * u * (3.0 - 2.0 * u)
			"in":
				e = pow(u, float(s.get("p", 2.0)))
		col.x = col.seg_x0 + d * e
	if col.seg_t >= dur:
		col.x = to
		_next_seg(col, c)


func _next_seg(col: Col, c: int) -> void:
	col.segs.remove_at(0)
	col.seg_t = 0.0
	col.seg_x0 = col.x
	if col.segs.is_empty():
		_finish(col, c)


func _finish(col: Col, c: int) -> void:
	if not col.running:
		return
	col.running = false
	col.landed = true
	col.land_k = 1.0
	col.bounce = 0.11 * cell.y
	col.heat_t = 0.0
	if col.R < col.kick.size():
		col.kick[col.R] = 1.0
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_method(func(v: float) -> void: col.dim = v, 0.0, 1.0, 0.35)
	if col.kind == "top":
		for i in cols.size():
			(cols[i] as Col).shade_t = 0.0
	_left -= 1
	landed.emit(c)
	if _left <= 0:
		done.emit()


## 经过窗心：轻轻一跳 + 共用的咔哒队（十列一起转也不会糊成一片）
func _crossed(col: Col, i: int) -> void:
	if i < 0 or i >= col.tiers.size():
		return
	col.kick[i] = 1.0
	var sp := absf(col.vel) / maxf(pitch(), 1.0)
	if _tick_cd > 0.0:
		return
	if sp < 4.0 and _snd_slow.stream != null:
		# 慢下来的那列（天 / 神阶在蹭）：更沉的一声，每一格都给
		_snd_slow.volume_db = -10.0
		_snd_slow.pitch_scale = _rng.randf_range(0.95, 1.05)
		_snd_slow.play()
		_tick_cd = TICK_GAP
	elif _snd.stream != null:
		_snd.volume_db = -14.0
		_snd.pitch_scale = _rng.randf_range(0.94, 1.1)
		_snd.play()
		_tick_cd = TICK_GAP


# ====================================================================
# 画
# ====================================================================

func _draw() -> void:
	if cols.is_empty() or wins.size() != cols.size():
		return
	var p := pitch()
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var vcs := PackedColorArray()
	var idx := PackedInt32Array()
	for c in cols.size():
		var col: Col = cols[c]
		if col.tiers.is_empty():
			continue
		var w: Rect2 = wins[c]
		var wc := w.get_center()
		var half := w.size.y * 0.5 + cell.y
		var i0 := maxi(int(floor((col.x - half) / p)) - 1, 0)
		var i1 := mini(int(ceil((col.x + half) / p)) + 1, col.tiers.size() - 1)
		var bq := roundf(clampf(col.blur / maxf(cell.y, 1.0) / BLUR_MAX_F, 0.0, 1.0) * BLUR_Q)
		var bpx := bq / BLUR_Q * BLUR_MAX_F * cell.y
		for i in range(i0, i1 + 1):
			if col.plucked and i == col.R:
				continue
			var t := clampi(int(col.tiers[i]), 0, 4)
			var k := col.kick[i]
			var s := 1.0 + 0.05 * k
			var cc := Vector2(wc.x, wc.y + col.x - float(i) * p + col.bounce)
			var hs := cell * 0.5 * s
			var ext := cell * PAD * s + Vector2(0.0, bpx * 0.5)
			var a := (cc - hs - ext).max(w.position)
			var b := (cc + hs + ext).min(w.end)
			if b.x <= a.x or b.y <= a.y:
				continue
			var org := cc - hs
			var u0 := (a - org) / (hs * 2.0)
			var u1 := (b - org) / (hs * 2.0)
			var code := (int(col.icons[i]) + 1 if col.icons.has(i) else 0) + (16 if col.boosted.has(i) else 0)
			var off := Vector2(4.0 * (float(t) + 5.0 * bq), 4.0 * float(code))
			var tc: Color = Defs.tier_col(t)
			var dk := col.shade
			if col.landed and i != col.R:
				dk = maxf(dk, 0.7 * col.dim)
			if dk > 0.0:
				tc = tc.darkened(dk)
			if col.landed and i == col.R:
				tc = tc.lightened(0.25 * col.land_k)
			var base := pts.size()
			pts.append_array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
			uvs.append_array([u0 + off, Vector2(u1.x, u0.y) + off, u1 + off, Vector2(u0.x, u1.y) + off])
			for _j in 4:
				vcs.append(Color(tc.r, tc.g, tc.b, 1.0))
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	if not pts.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, vcs, uvs)


## 窗底：一块深色的凹槽（四周一圈影子）
func _draw_under() -> void:
	for c in wins.size():
		var w: Rect2 = wins[c]
		var col: Col = cols[c] if c < cols.size() else null
		var sh := col.shade if col != null else 0.0
		_under.draw_style_box(UI.box(Color(0, 0, 0, 0.5 * frame_a), 18.0), Rect2(w.position + Vector2(0, 8), w.size).grow(6.0))
		_under.draw_style_box(UI.box(Color(0.03, 0.028, 0.045, 0.94 * frame_a), 14.0, 0.0, Color(0, 0, 0, 0), Color(0, 0, 0, 0.6 * frame_a), 2), w.grow(4.0))
		if sh > 0.0:
			_under.draw_style_box(UI.box(Color(0, 0, 0, 0.3 * sh * frame_a), 14.0), w.grow(4.0))


## 窗上：上下两头的暗渐变（卡从暗处冒出来、钻进暗处去）+ 金框 + 两侧中线的小三角（停在这儿）
func _draw_over() -> void:
	for c in wins.size():
		var w: Rect2 = wins[c]
		var col: Col = cols[c] if c < cols.size() else null
		var fa := frame_a
		var gh := w.size.y * 0.24
		var dark := Color(0.015, 0.012, 0.025)
		var y0 := w.position.y
		var y1 := w.end.y
		var x0 := w.position.x
		var x1 := w.end.x
		_over.draw_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y0 + gh), Vector2(x0, y0 + gh)]),
				PackedColorArray([Color(dark, 0.92 * fa), Color(dark, 0.92 * fa), Color(dark, 0.0), Color(dark, 0.0)]))
		_over.draw_polygon(PackedVector2Array([Vector2(x0, y1 - gh), Vector2(x1, y1 - gh), Vector2(x1, y1), Vector2(x0, y1)]),
				PackedColorArray([Color(dark, 0.0), Color(dark, 0.0), Color(dark, 0.92 * fa), Color(dark, 0.92 * fa)]))
		var heat := col.heat if col != null else 0.0
		var lk := col.land_k if col != null else 0.0
		var tcol := Defs.tier_col(int(col.tiers[col.R])) if col != null and col.landed and col.R < col.tiers.size() else GOLD
		var fc := Color(GOLD, 0.55).lerp(Color(tcol.lerp(Color.WHITE, 0.3), 1.0), lk)
		fc = fc.lerp(Color(1.0, 0.86, 0.45, 1.0), heat * (0.7 + 0.3 * sin(_t * 9.0)))
		fc.a *= fa
		if col != null and col.shade > 0.0:
			fc = Color(fc.darkened(col.shade), fc.a)
		_over.draw_style_box(UI.box(Color(0, 0, 0, 0), 14.0, 0.0, Color(0, 0, 0, 0), fc, 3 if heat < 0.3 else 4), w.grow(4.0))
		# 两侧中线的小三角
		var cy := w.get_center().y
		for sd in 2:
			var sx := x0 - 4.0 if sd == 0 else x1 + 4.0
			var dir := 1.0 if sd == 0 else -1.0
			_over.draw_colored_polygon(PackedVector2Array([Vector2(sx - dir * 9.0, cy - 10.0), Vector2(sx + dir * 7.0, cy), Vector2(sx - dir * 9.0, cy + 10.0)]), fc)


## 加色：落定那一下窗框一圈品阶色光；神阶那列转着时整扇窗一圈金光 + 一道竖着的光柱 + 往上窜的金点
func _draw_fx() -> void:
	if _glow == null:
		return
	for c in wins.size():
		if c >= cols.size():
			break
		var w: Rect2 = wins[c]
		var col: Col = cols[c]
		if col.land_k > 0.01 and col.R < col.tiers.size():
			var t := int(col.tiers[col.R])
			var tc := Defs.tier_col(t)
			var gk := col.land_k * col.land_k * (0.55 + 0.15 * float(t))
			_halo(w, tc.lerp(Color.WHITE, 0.15), gk * frame_a, 26.0 + 22.0 * (1.0 - col.land_k) + 6.0 * float(t))
			_fx.draw_texture_rect(_glow, w.grow(20.0), false, Color(tc, 0.35 * gk * frame_a))
		if col.heat > 0.01:
			var hk := col.heat * (0.78 + 0.22 * sin(_t * 7.0))
			var gold := Color(1.0, 0.74, 0.3)
			_halo(w, gold, 0.85 * hk * frame_a, 44.0 + 8.0 * sin(_t * 5.0))
			# 竖着的光柱（上下穿出窗外）
			var bw := w.size.x * 0.75
			_fx.draw_texture_rect(_glow, Rect2(Vector2(w.get_center().x - bw * 0.5, w.position.y - w.size.y * 1.1), Vector2(bw, w.size.y * 3.2)), false, Color(1.0, 0.8, 0.42, 0.3 * hk * frame_a))
			# 往上窜的金点
			var n := 10 if lite else 18
			for i in n:
				var ph := fposmod(_t * (0.55 + 0.13 * float(i % 4)) + float(i) * 0.137, 1.0)
				var px := w.position.x - 18.0 + (w.size.x + 36.0) * fposmod(float(i) * 0.379 + sin(_t * 0.8 + float(i)) * 0.04, 1.0)
				var py := w.end.y + 30.0 - ph * (w.size.y + 140.0)
				var r := (14.0 + 9.0 * float(i % 3)) * (1.0 - ph * 0.55)
				_fx.draw_texture_rect(_glow, Rect2(Vector2(px, py) - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1.0, 0.86, 0.5, sin(ph * PI) * 0.95 * hk * frame_a))


## 窗框外一圈光：四条边各铺一条拉长的光（不是正中一团）
func _halo(w: Rect2, col: Color, a: float, spread: float) -> void:
	if a <= 0.003:
		return
	var c := Color(col, a)
	var s := spread
	_fx.draw_texture_rect(_glow, Rect2(Vector2(w.position.x - s, w.position.y - s * 0.6), Vector2(s * 2.0, w.size.y + s * 1.2)), false, c)
	_fx.draw_texture_rect(_glow, Rect2(Vector2(w.end.x - s, w.position.y - s * 0.6), Vector2(s * 2.0, w.size.y + s * 1.2)), false, c)
	_fx.draw_texture_rect(_glow, Rect2(Vector2(w.position.x - s * 0.6, w.position.y - s), Vector2(w.size.x + s * 1.2, s * 2.0)), false, c)
	_fx.draw_texture_rect(_glow, Rect2(Vector2(w.position.x - s * 0.6, w.end.y - s), Vector2(w.size.x + s * 1.2, s * 2.0)), false, c)
