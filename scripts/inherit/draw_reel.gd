extends Control
## 启灵卷轴（2026-11-26，CS:GO 开箱式）：一长条按品阶染色的卡背高速滚过中线、越来越慢、咔哒声随卡经过，最后停在中线上。
## 用户原话：「表现类似 CS:GO 开箱，但整个交互体验做成小丑牌那种，让玩家看的很爽，刺激」。
## 结果是启灵之前就定好的（InheritStore.draw），这里只负责把它演出来：tiers[R] 就是结果的品阶，脚本让卷轴最后停在 R 上。
##
## 画法：整条卷轴一个画布项（shaders/inherit_reel.gdshader）——每帧只把看得见的那十来张卡拼成一个三角形数组画进去；
## 卡背 = assets/inherit/card_back_mono.png × 品阶色，运动模糊和两头渐隐在着色器里做。底下的暗带、中线指针是两个子控件（普通画法）。
## 坐标：x = 卷轴走了多远（像素）。第 i 张卡的中心在 needle + i × pitch − x；x == i × pitch 时第 i 张正好压在中线上。
## 用法：
##   var r := Reel.new(); r.shell = shell; add_child(r); r.size = ...; r.setup(tiers, Vector2(180, 270), 20.0)
##   r.x = L * pitch; r.run([{"to": ..., "dur": 4.6, "ease": "out", "p": 3.2}, {"hold": 0.3}, ...])   # 一段段走，走完发 done
##   crossed(i, tier, speed)：第 i 张卡经过中线（咔哒声 / 背景光换色 / 十连「拔卡」都挂这儿）
## fix2：天 / 神阶的格子在卡背正中印这枚灵丹（icons[i] = 图集格子下标，图集 assets/inherit/reel_icons.png 由 _tasks/inherit/make_reel_atlas.gd 生成），
##   看得清「哪件宝贝擦过中线」；boosted[i] = 这格是天灵加持的那一抽（右上角紫火章）。两样都编进 UV.y（见 _draw）。
## 故意不写 class_name。

signal crossed(i: int, tier: int, speed: float)
signal done

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const SHADER_PATH := "res://shaders/inherit_reel.gdshader"
const BACK_MONO := "res://assets/inherit/card_back_mono.png"
const NOISE_PATH := "res://fx/cine/cine_noise.png"
const GLOW_PATH := "res://assets/inherit/glow.png"
const PAD := Vector2(0.22, 0.16)       # 每张卡的四边形比卡多出去多少（卡大小的比例）：辉光
const BLUR_K := 0.011                  # 速度（像素 / 秒）→ 模糊长度（像素）
const BLUR_MAX := 64.0
const GOLD := Color(1.0, 0.8, 0.38)
const ATLAS_PATH := "res://assets/inherit/reel_icons.png"
const ATLAS_CELL := 128                # 图集一格多大
const ATLAS_COLS := 4
const ATLAS_PAD := 12                  # 一格四周留多少（mip 别串色）

static var _shader: Shader
static var _back: Texture2D
static var _noise: Texture2D
static var _glow: Texture2D
static var _atlas: Texture2D

var shell                              # 放咔哒声（inherit_ui.gd 的 sfx）；没有就不出声
var tiers: Array = []
var card := Vector2(180, 270)
var gap := 20.0
var x := 0.0
var vel := 0.0
var focus_i := -1                      # 落定的那张（亮一点、扫一道光）
var focus_amt := 0.0
var dim := 0.0                         # 落定以后别的卡压暗（0..1）
var plucked := {}                       # 拔走 / 交给翻牌的那几张（下标 → true）
var sound := true
var lite := false
var band_a := 1.0                      # 底下暗带的浓淡（收场时淡掉）
var icons := {}                        # 下标 → 图集格子（天 / 神阶的格子印这枚灵丹）
var boosted := {}                      # 下标 → true：天灵加持的那一抽（紫火章）

var _mat: ShaderMaterial
var _kick := PackedFloat32Array()
var _t := 0.0
var _segs: Array = []
var _seg_t := 0.0
var _seg_x0 := 0.0
var _running := false
var _cur := -99999
var _tick_cd := 0.0
var _blur := 0.0
var _nk := 0.0                         # 中线指针被卡拨的角度（弹簧）
var _nkv := 0.0
var _nflash := 0.0
var _ncol := Color(1.0, 0.8, 0.45)        # 中线那团光的颜色：跟着压在中线上的那张卡的品阶走
var _ncol_t := Color(1.0, 0.8, 0.45)
var _track: Control
var _needle: Control
var _snd: AudioStreamPlayer
var _snd_slow: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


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
	var rows := int(ceil(float(hi_ids().size()) / float(ATLAS_COLS)))
	_mat.set_shader_parameter("atlas_grid", Vector2(ATLAS_COLS, maxi(rows, 1)))
	_mat.set_shader_parameter("atlas_pad", float(ATLAS_PAD) / float(ATLAS_CELL))
	material = _mat
	_rng.randomize()


func _ready() -> void:
	_track = Control.new()
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.show_behind_parent = true
	_track.draw.connect(_draw_track)
	add_child(_track)
	_needle = Control.new()
	_needle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_needle.draw.connect(_draw_needle)
	add_child(_needle)
	_snd = AudioStreamPlayer.new()
	_snd.max_polyphony = 4
	add_child(_snd)
	_snd_slow = AudioStreamPlayer.new()
	_snd_slow.max_polyphony = 2
	add_child(_snd_slow)
	if ResourceLoader.exists("res://assets/audio/inherit/reel_tick.ogg"):
		_snd.stream = load("res://assets/audio/inherit/reel_tick.ogg")
	if ResourceLoader.exists("res://assets/audio/inherit/reel_slow.ogg"):
		_snd_slow.stream = load("res://assets/audio/inherit/reel_slow.ogg")
	resized.connect(_on_resized)
	_on_resized()


func _on_resized() -> void:
	if _track != null:
		_track.size = size
		_needle.size = size
	queue_redraw()


## tiers = 每张卡的品阶（结果放在调用方定的下标上）；c = 卡多大；g = 卡间距
func setup(p_tiers: Array, c: Vector2, g: float) -> void:
	tiers = p_tiers.duplicate()
	card = c
	gap = g
	_kick.resize(tiers.size())
	_kick.fill(0.0)
	plucked.clear()
	icons.clear()
	boosted.clear()
	_cur = int(round(x / pitch()))
	queue_redraw()


## 图集里的灵丹：名录顺序里天阶以上的那几枚（make_reel_atlas.gd 照这个顺序拼图）
static func hi_ids() -> Array:
	var out: Array = []
	for e: Dictionary in Defs.ROSTER:
		if int(e["tier"]) >= 3 and int(e["tier"]) <= Defs.DRAW_TOP:      # 帝阶不进启灵池，也不进卷轴图集（图集正好 12 格）
			out.append(str(e["id"]))
	return out


## 这一枚在图集里是第几格（不在图集里 / 图集还没生成 = -1）
static func icon_slot(id: String) -> int:
	return hi_ids().find(id) if ResourceLoader.exists(ATLAS_PATH) else -1


## 直接摆到某处（不算经过中线、不出声）
func jump_to(nx: float) -> void:
	x = nx
	_cur = int(round(x / pitch()))
	queue_redraw()


func pitch() -> float:
	return card.x + gap


func needle_x() -> float:
	return size.x * 0.5


## 第 i 张卡的中心（本地坐标；跟卷轴一起动）
func card_center(i: int) -> Vector2:
	return Vector2(needle_x() + float(i) * pitch() - x, size.y * 0.5 - 10.0 * (_kick[i] if i >= 0 and i < _kick.size() else 0.0))


## 一段段走：每段 {"to": x, "dur": 秒, "ease": "out" | "inout" | "lin" | "back", "p": 幂} 或 {"hold": 秒}；
## {"v0": 起速, "v1": 末速, "to": x}（线性减速：时长按距离和两头速度算）。走完发 done
func run(segs: Array) -> void:
	_segs = segs.duplicate(true)
	_seg_t = 0.0
	_seg_x0 = x
	_running = not _segs.is_empty()
	if not _running:
		done.emit()


func running() -> bool:
	return _running


## 点一下跳过：剩下的路一口气走完（dur 秒、带减速），落点不变
func rush(dur := 0.4) -> void:
	if not _running or _segs.is_empty():
		return
	var last := x
	for s: Dictionary in _segs:
		if s.has("to"):
			last = float(s["to"])
	_segs = [{"to": last, "dur": dur, "ease": "out", "p": 2.4}]
	_seg_t = 0.0
	_seg_x0 = x


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	var x_prev := x
	if _running:
		_step(dt)
	vel = lerpf(vel, (x - x_prev) / maxf(dt, 0.001), 1.0 - exp(-18.0 * dt))
	# 经过中线：哪张卡压在中线上（最近的卡心）
	var cur := int(round(x / pitch()))
	if absi(cur - _cur) > 80:
		_cur = cur
	if cur != _cur:
		var dir := 1 if cur > _cur else -1
		var i := _cur + dir
		var n := 0
		while true:
			_crossed(i, n == 0)
			n += 1
			if i == cur:
				break
			i += dir
		_cur = cur
	for k in _kick.size():
		if _kick[k] > 0.0:
			_kick[k] = maxf(_kick[k] - dt * 5.0, 0.0)
	# 中线指针：被卡拨一下、弹回来
	var acc := -_nk * 320.0 - _nkv * 16.0
	_nkv += acc * dt
	_nk += _nkv * dt
	_nflash = maxf(_nflash - dt * 1.6, 0.0)
	_ncol = _ncol.lerp(_ncol_t, 1.0 - exp(-10.0 * dt))
	_tick_cd -= dt
	_blur = lerpf(_blur, minf(absf(vel) * BLUR_K, BLUR_MAX), 1.0 - exp(-14.0 * dt))
	_mat.set_shader_parameter("t", _t)
	_mat.set_shader_parameter("blur", _blur / maxf(card.x, 1.0))
	_mat.set_shader_parameter("taps", 4 if lite else 7)
	_mat.set_shader_parameter("card_px", card)
	_mat.set_shader_parameter("view_w", size.x)
	_mat.set_shader_parameter("fade_px", size.x * 0.24)
	_mat.set_shader_parameter("needle_x", needle_x())
	_mat.set_shader_parameter("focus_x", card_center(focus_i).x if focus_i >= 0 else -99999.0)
	_mat.set_shader_parameter("focus_amt", focus_amt)
	queue_redraw()
	_needle.queue_redraw()
	_track.queue_redraw()


func _step(dt: float) -> void:
	if _segs.is_empty():
		_running = false
		done.emit()
		return
	var s: Dictionary = _segs[0]
	_seg_t += dt
	if s.has("hold"):
		if _seg_t >= float(s["hold"]):
			_next_seg()
		return
	var to := float(s.get("to", x))
	var d := to - _seg_x0
	var dur := float(s.get("dur", 0.0))
	if s.has("v0"):
		var v0 := float(s["v0"])
		var v1 := float(s.get("v1", 0.0))
		dur = 2.0 * absf(d) / maxf(absf(v0) + absf(v1), 1.0)
		var tt := minf(_seg_t, dur)
		var sg := signf(d)
		x = _seg_x0 + sg * (absf(v0) * tt + 0.5 * (absf(v1) - absf(v0)) / maxf(dur, 0.001) * tt * tt)
	else:
		var u := clampf(_seg_t / maxf(dur, 0.001), 0.0, 1.0)
		var e := u
		match str(s.get("ease", "out")):
			"out":
				e = 1.0 - pow(1.0 - u, float(s.get("p", 3.0)))
			"inout":
				e = u * u * (3.0 - 2.0 * u)
			"in":
				e = pow(u, float(s.get("p", 2.0)))
			"back":
				var c1 := 1.4
				e = 1.0 + (c1 + 1.0) * pow(u - 1.0, 3.0) + c1 * pow(u - 1.0, 2.0)
		x = _seg_x0 + d * e
	if _seg_t >= dur:
		x = to
		_next_seg()


func _next_seg() -> void:
	_segs.remove_at(0)
	_seg_t = 0.0
	_seg_x0 = x
	if _segs.is_empty():
		_running = false
		done.emit()


func _crossed(i: int, first: bool) -> void:
	if i < 0 or i >= tiers.size():
		return
	_kick[i] = 1.0
	var sp := absf(vel) / maxf(pitch(), 1.0)       # 每秒几张
	_ncol_t = Defs.tier_col(int(tiers[i]))
	_nkv += (-1.0 if vel > 0.0 else 1.0) * clampf(2.0 + sp * 0.35, 2.0, 9.0)
	if int(tiers[i]) >= 3:
		_nflash = maxf(_nflash, 0.5)
	crossed.emit(i, int(tiers[i]), sp)
	if not first or not sound:
		return
	# 咔哒：快的时候限流（一秒最多二十来下），慢下来换成更沉的一声
	if sp < 2.6 and _snd_slow.stream != null:
		_snd_slow.volume_db = -9.0
		_snd_slow.pitch_scale = _rng.randf_range(0.95, 1.05)
		_snd_slow.play()
		_tick_cd = 0.04
	elif _tick_cd <= 0.0 and _snd.stream != null:
		_snd.volume_db = -11.0
		_snd.pitch_scale = _rng.randf_range(0.94, 1.08)
		_snd.play()
		_tick_cd = 0.042


## 落定：那张卡亮起来、别的压暗、中线闪一下
func land(i: int) -> void:
	focus_i = i
	_nflash = 1.0
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(self, "focus_amt", 1.0, 0.25)
	tw.tween_property(self, "dim", 1.0, 0.45)


# ====================================================================
# 画
# ====================================================================

func _draw() -> void:
	if tiers.is_empty() or size.x < 4.0:
		return
	var p := pitch()
	var nx := needle_x()
	var half := size.x * 0.5
	var i0 := maxi(int(floor((x - half) / p)) - 1, 0)
	var i1 := mini(int(ceil((x + half) / p)) + 1, tiers.size() - 1)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var bpad := Vector2(_blur * 0.5, 0.0)
	var cy := size.y * 0.5
	for i in range(i0, i1 + 1):
		if plucked.has(i):
			continue
		var t := clampi(int(tiers[i]), 0, 4)
		var k := _kick[i]
		var s := 1.0 + 0.07 * k
		var c := Vector2(nx + float(i) * p - x, cy - 10.0 * k)
		var hs := card * 0.5 * s
		var ext := card * PAD * s + bpad
		var a := c - hs - ext
		var b := c + hs + ext
		var u0 := -(ext / (card * s))
		var u1 := Vector2.ONE - u0
		# UV.x 另加 4 × 品阶；UV.y 另加 4 × 记号（记号 = 图集格子 + 1，天灵加持再 + 16）：片元里拆回来
		var code := (int(icons[i]) + 1 if icons.has(i) else 0) + (16 if boosted.has(i) else 0)
		var off := Vector2(4.0 * float(t), 4.0 * float(code))
		var col: Color = Defs.tier_col(t)
		if i != focus_i:
			col = col.darkened(0.68 * dim)
		var base := pts.size()
		pts.append_array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
		uvs.append_array([u0 + off, Vector2(u1.x, u0.y) + off, u1 + off, Vector2(u0.x, u1.y) + off])
		for _j in 4:
			cols.append(Color(col.r, col.g, col.b, 1.0))
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	if not pts.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols, uvs)


## 卡后面一条暗带 + 上下两道金线（两头淡掉）
func _draw_track() -> void:
	var w := _track.size.x
	var cy := _track.size.y * 0.5
	var bh := card.y + 64.0
	# 暗带 + 上下两道金线：一条条竖着的四边形，顶点色从两头的 0 过渡到中间（不会一格格地出竖纹）
	var steps := 16
	var y0 := cy - bh * 0.5
	var y1 := cy + bh * 0.5
	for i in steps:
		var u0 := float(i) / float(steps)
		var u1 := float(i + 1) / float(steps)
		var a0 := pow(sin(u0 * PI), 0.7) * band_a
		var a1 := pow(sin(u1 * PI), 0.7) * band_a
		var x0 := w * u0
		var x1 := w * u1
		_track.draw_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]),
				PackedColorArray([Color(0.02, 0.018, 0.03, 0.62 * a0), Color(0.02, 0.018, 0.03, 0.62 * a1), Color(0.02, 0.018, 0.03, 0.62 * a1), Color(0.02, 0.018, 0.03, 0.62 * a0)]))
		for ly: float in [y0 - 3.0, y1 + 1.0]:
			_track.draw_polygon(PackedVector2Array([Vector2(x0, ly), Vector2(x1, ly), Vector2(x1, ly + 2.0), Vector2(x0, ly + 2.0)]),
					PackedColorArray([Color(GOLD, 0.6 * a0), Color(GOLD, 0.6 * a1), Color(GOLD, 0.6 * a1), Color(GOLD, 0.6 * a0)]))
	# 中线那团光（品阶色，跟着压在中线上的卡换）
	if _glow != null:
		var gw := pitch() * 3.2
		var gh := card.y * 2.3
		_track.draw_texture_rect(_glow, Rect2(Vector2(w * 0.5 - gw * 0.5, cy - gh * 0.5), Vector2(gw, gh)), false, Color(_ncol, (0.62 + 0.38 * _nflash) * band_a))


## 中线指针：一道金线 + 上下两个三角（被卡拨得晃）+ 光晕；落定 / 经过天神阶时闪一下
func _draw_needle() -> void:
	var nx := needle_x()
	var cy := _needle.size.y * 0.5
	var bh := card.y + 64.0
	var top := cy - bh * 0.5 - 18.0
	var bot := cy + bh * 0.5 + 18.0
	var gl := _glow
	var fa := 0.35 + 0.65 * _nflash
	if gl != null:
		_needle.draw_texture_rect(gl, Rect2(Vector2(nx - 40.0, top), Vector2(80.0, bot - top)), false, Color(1.0, 0.82, 0.4, 0.35 * band_a * fa))
	_needle.draw_line(Vector2(nx, top + 14.0), Vector2(nx, bot - 14.0), Color(0, 0, 0, 0.45 * band_a), 7.0, true)
	_needle.draw_line(Vector2(nx, top + 14.0), Vector2(nx, bot - 14.0), Color(GOLD.lerp(Color.WHITE, 0.3 + 0.5 * _nflash), 0.95 * band_a), 3.0, true)
	for side in 2:
		var sg := -1.0 if side == 0 else 1.0
		var tip := Vector2(nx, top + 34.0) if side == 0 else Vector2(nx, bot - 34.0)
		var root := Vector2(nx, top) if side == 0 else Vector2(nx, bot)
		var ang := _nk * (1.0 if side == 0 else -1.0)
		var pts := PackedVector2Array()
		for q: Vector2 in [Vector2(-17.0, 0.0), Vector2(17.0, 0.0), tip - root]:
			pts.append(root + q.rotated(ang))
		_needle.draw_colored_polygon(pts, Color(0, 0, 0, 0.5 * band_a))
		var inner := PackedVector2Array()
		for q: Vector2 in [Vector2(-12.0, 3.0 * -sg), Vector2(12.0, 3.0 * -sg), tip - root - Vector2(0.0, 6.0 * -sg)]:
			inner.append(root + q.rotated(ang))
		_needle.draw_colored_polygon(inner, Color(GOLD.lerp(Color.WHITE, 0.25 + 0.6 * _nflash), band_a))
