extends Control
## 启灵阁（2026-11-27，替换丹炉；用户：「聚宝盆太丑了兄弟，你把抽卡的界面做成一个3D的场景，有点立体感，然后ui掉落在3D场景中，
## 你可以调用mcp生成一个好看的3D室内场景立绘……资源都掉落在桌面上」）。
## 背景 = 生图服务出的一张 3D 渲染室内立绘（assets/inherit/draw_scene.jpg，1920×1080，gpt-image-2；原图 _tasks/inherit/raw/）：
##   正中一台翠玉黄铜的启灵机（大玻璃窗 = 单抽卷轴在里面转、右边一根拉杆），两边书卷架 / 金蟾 / 灵芝 / 盆景 / 灯笼，前景一张空着的红木大案。
## 本控件铺满页，画：背景（铺满、略放大、极轻的视差和呼吸）→ 灯笼 / 台灯的呼吸光（加色）→ 案上的材料（假 3D：按案面透视摆、近大远小、案面接触影、
##   从上面掉下来、转着、弹两下落定、按前后排序；每种一堆、堆旁一枚小牌写数）→ 合成的光（加色着色器：材料卷成案面上方的漩涡、化成一池液光 + 一柱火，古魂 = 紫火）
##   → 机器玻璃窗里的待机字（「启灵 ×N」）→ 四边暗角。
## 坐标：图上的像素（1920×1080）经 ip() 换到页坐标（按画面「铺满」缩放、居中裁）。案面：u ∈ [−1, 1] 左右、z ∈ [0, 1] 远→近（desk_pt）。
## 页（page_draw.gd）用：set_counts / set_badges / count_items / falling / reset / shake / fuse_k / orb_k / boost / badge_a / orb_pos / win_rect / lever_rect / busy。
## 故意不写 class_name。

const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const UI := preload("res://scripts/inherit/inherit_ui.gd")
const UiStyle := preload("res://scripts/ui_style.gd")
const BG_PATH := "res://assets/inherit/draw_scene.jpg"
const FUSE_SHADER := "res://shaders/inherit_fuse.gdshader"
const NOISE_PATH := "res://fx/cine/cine_noise.png"
const GLOW_PATH := "res://assets/inherit/glow.png"
const SPARK_PATH := "res://assets/inherit/sparkle.png"
const IMG := Vector2(1920, 1080)
const WIN := Rect2(622, 214, 676, 224)            # 机器玻璃窗（图上像素）
const LEVER := Rect2(1330, 240, 100, 210)         # 拉杆（含红球）
const DESK_BACK := 705.0                          # 案面后沿 / 前沿（图上 y）
const DESK_FRONT := 895.0
const DESK_CX := 900.0
const DESK_HW := Vector2(600.0, 700.0)            # 后沿 / 前沿的半宽（空着能落东西的那一段）
const POOL := Vector2(900.0, 790.0)               # 合成：案面上那一池液光的中心
const POOL_R := Vector2(330.0, 84.0)
const LIGHTS := [[Vector2(255, 95), 210.0, Color(1.0, 0.45, 0.25)], [Vector2(1660, 95), 210.0, Color(1.0, 0.45, 0.25)],
		[Vector2(1585, 655), 150.0, Color(1.0, 0.62, 0.3)], [Vector2(340, 305), 120.0, Color(1.0, 0.7, 0.35)], [Vector2(960, 330), 380.0, Color(0.35, 0.8, 0.75)]]
const KEYS := ["shougu", "lingjing", "guhun"]
const KEY_COL := {"shougu": Color(1.0, 0.86, 0.6), "lingjing": Color(0.42, 0.95, 1.0), "guhun": Color(0.8, 0.52, 1.0)}
const PILE := {"shougu": Vector2(-0.42, 0.5), "lingjing": Vector2(0.0, 0.58), "guhun": Vector2(0.42, 0.5)}    # 每种一堆：(u, z)
const PER_RING := 6

var shell
var lite := false
var cr := Rect2(0, 96, 1600, 700)      # 壳的内容区（页坐标）：案面最前不压到底下的页签
var fuse_k := 0.0
var orb_k := 0.0
var boost := 0.0
var badge_a := 1.0
var busy := false                      # 演出中：视差回正、窗里的待机字淡掉
var placed_n := 0                      # 窗里待机字写「启灵 ×N」
var badge_vals := {"shougu": 0, "lingjing": 0, "guhun": 0}

var _bg: Texture2D
var _glow: Texture2D
var _spark: Texture2D
var _s := 1.0                          # 图 → 页 缩放
var _o := Vector2.ZERO                 # 图 → 页 偏移
var _par := Vector2.ZERO               # 视差
var _zmax := 1.0                       # 案面最前能到哪（手机上别压到页签）
var _items: Array = []                 # {key, tex, k(堆里第几颗), rest(图上 x, 案面 y, 高), z, s, rot, rest_rot, spin, y(当前图上 y), vy, x, state, b, a, t, seed, vx}
var _t := 0.0
var _shk := 0.0
var _win_a := 1.0
var _kick := {"shougu": 0.0, "lingjing": 0.0, "guhun": 0.0}
var _puffs: Array = []                 # [图上位置, age, dur, r, col]
var _snd_last := -100000
var _rng := RandomNumberGenerator.new()
var _fuse: ColorRect
var _fuse_mat: ShaderMaterial
var _add: Control
var _top: Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.seed = 20261127
	_bg = load(BG_PATH) as Texture2D if ResourceLoader.exists(BG_PATH) else null
	_glow = load(GLOW_PATH) as Texture2D if ResourceLoader.exists(GLOW_PATH) else null
	_spark = load(SPARK_PATH) as Texture2D if ResourceLoader.exists(SPARK_PATH) else null
	_add = Control.new()
	_add.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_add.material = m
	_add.draw.connect(_draw_add)
	add_child(_add)
	_fuse = ColorRect.new()
	_fuse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fuse_mat = ShaderMaterial.new()
	_fuse_mat.shader = load(FUSE_SHADER) as Shader
	_fuse_mat.set_shader_parameter("noise_tex", load(NOISE_PATH))
	_fuse.material = _fuse_mat
	add_child(_fuse)
	_top = Control.new()
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.draw.connect(_draw_top)
	add_child(_top)


func _ready() -> void:
	# 预热合成着色器（手机上第一次合成别卡一下）：先开一小会儿、几乎透明
	_fuse.visible = true
	_fuse.modulate.a = 0.01
	get_tree().create_timer(0.6, true, false, true).timeout.connect(func() -> void:
		if is_instance_valid(_fuse) and fuse_k <= 0.0:
			_fuse.visible = false
			_fuse.modulate.a = 1.0)


## 画面大小变了：按「铺满」算缩放、居中裁；案面最前别压到壳的页签
func layout_scene(us: Vector2, content: Rect2) -> void:
	size = us
	cr = content
	_s = maxf(us.x / IMG.x, us.y / IMG.y) * 1.02
	_o = (us - IMG * _s) * 0.5
	for ch: Control in [_add, _top]:
		ch.size = us
	var front_y := (cr.end.y - 18.0 - _o.y) / _s       # 屏幕上能用的最下沿换回图上 y
	_zmax = clampf((front_y - DESK_BACK) / (DESK_FRONT - DESK_BACK), 0.45, 1.0)
	_place_fuse()


## 图上像素 → 页坐标
func ip(p: Vector2) -> Vector2:
	return _o + p * _s + _par


func scale_px() -> float:
	return _s


## 案面上一点（u 左右 −1..1，z 远→近 0..1）→ 图上像素
func desk_pt(u: float, z: float) -> Vector2:
	z = minf(z, _zmax)
	return Vector2(DESK_CX + u * lerpf(DESK_HW.x, DESK_HW.y, z), lerpf(DESK_BACK, DESK_FRONT, z))


func win_rect() -> Rect2:
	var a := ip(WIN.position)
	return Rect2(a, WIN.size * _s)


func lever_rect() -> Rect2:
	return Rect2(ip(LEVER.position), LEVER.size * _s)


func pool_pos() -> Vector2:
	return ip(POOL)


# ====================================================================
# 案上的材料
# ====================================================================

func count_items(key := "") -> int:
	var n := 0
	for it: Dictionary in _items:
		if str(it["state"]) != "out" and (key == "" or str(it["key"]) == key):
			n += 1
	return n


## 已经落在案上的几颗
func _rested(key: String) -> int:
	var n := 0
	for it: Dictionary in _items:
		if str(it["state"]) == "rest" and str(it["key"]) == key:
			n += 1
	return n


func falling() -> int:
	var n := 0
	for it: Dictionary in _items:
		if str(it["state"]) == "fall" or str(it["state"]) == "wait":
			n += 1
	return n


## 案上该有几颗：多了一颗颗从上面掉下来（animate），少了的弹起来飞走淡掉
func set_counts(want: Dictionary, animate := true) -> void:
	var cap := 9 if lite else 12
	var delay := 0.0
	for key: String in KEYS:
		var w := mini(int(want.get(key, 0)), cap if key != "guhun" else 6)
		var have := count_items(key)
		if w < have:
			var drop := have - w
			for i in range(_items.size() - 1, -1, -1):
				if drop <= 0:
					break
				var it: Dictionary = _items[i]
				if str(it["key"]) == key and str(it["state"]) != "out":
					it["state"] = "out"
					it["t"] = 0.0
					it["vy"] = -_rng.randf_range(900.0, 1300.0)
					it["vx"] = _rng.randf_range(-300.0, 300.0)
					drop -= 1
		elif w > have:
			for i in w - have:
				_add_item(key, have + i, delay if animate else 0.0, animate)
				if animate:
					delay += 0.07


func reset() -> void:
	_items.clear()
	_puffs.clear()
	fuse_k = 0.0
	orb_k = 0.0
	boost = 0.0
	badge_a = 1.0
	busy = false
	placed_n = 0
	_fuse.visible = false


## 合成完、光团飞进窗里那一闪：案上的东西都没了（材料化光了），液光池、光团都收掉
func consume() -> void:
	_items.clear()
	_puffs.clear()
	fuse_k = 0.0
	orb_k = 0.0
	_fuse.visible = false


func shake() -> void:
	_shk = 1.0


func set_badges(vals: Dictionary) -> void:
	for key: String in KEYS:
		var v := int(vals.get(key, 0))
		if v != int(badge_vals.get(key, 0)):
			_kick[key] = 1.0
		badge_vals[key] = v


## 堆里第 k 颗落在哪：一圈 PER_RING 颗、越往上一圈越小越高（小土堆）→ [图上 x, 案面 y, 离案面多高, z]
func _pile_spot(key: String, k: int, sd: float) -> Array:
	var pc: Vector2 = PILE[key]
	var ring := k / PER_RING
	var slot := k % PER_RING
	var r := 0.135 * (1.0 - 0.3 * float(ring)) * (0.85 + 0.3 * sd)
	var a := float(slot) * TAU / float(PER_RING) + float(ring) * 0.55 + sd * 0.4
	var u := pc.x + cos(a) * r
	var z := pc.y + sin(a) * r * 1.15
	if k == 0:
		u = pc.x
		z = pc.y
	var dp := desk_pt(u, z)
	return [dp.x, dp.y, float(ring) * 32.0 + (14.0 if k > 0 and ring == 0 else 0.0), z]


func _add_item(key: String, k: int, delay: float, animate: bool) -> void:
	var sd := _rng.randf()
	var spot := _pile_spot(key, k, sd)
	var it := {"key": key, "tex": Defs.mat_tex(key), "k": k, "state": "wait" if animate else "rest", "t": -delay, "b": 0, "a": 1.0,
			"rx": float(spot[0]), "ry": float(spot[1]), "rh": float(spot[2]), "z": float(spot[3]),
			"x": float(spot[0]) + _rng.randf_range(-60.0, 60.0), "y": -160.0 - _rng.randf_range(0.0, 120.0), "vy": 0.0, "vx": 0.0,
			"rot": _rng.randf_range(-1.0, 1.0), "rest_rot": _rng.randf_range(-0.45, 0.45), "spin": _rng.randf_range(-8.0, 8.0), "seed": sd}
	if not animate:
		it["x"] = it["rx"]
		it["y"] = float(it["ry"]) - float(it["rh"])
		it["rot"] = it["rest_rot"]
	_items.append(it)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	_shk = maxf(_shk - dt * 2.4, 0.0)
	for key: String in KEYS:
		_kick[key] = maxf(float(_kick[key]) - dt * 3.0, 0.0)
	# 视差：极轻地飘 + 跟一点指针（演出中回正，别让窗里的卷轴和窗框错开）
	var want := Vector2.ZERO
	if not busy:
		var mp := get_local_mouse_position() / maxf(size.x, 1.0) - Vector2(0.5, 0.5 * size.y / maxf(size.x, 1.0))
		want = Vector2(sin(_t * 0.31) * 3.0, cos(_t * 0.23) * 2.0) - mp.clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5)) * 8.0
	_par = _par.lerp(want, 1.0 - exp(-2.5 * dt))
	_win_a = lerpf(_win_a, 0.0 if busy else 1.0, 1.0 - exp(-6.0 * dt))
	var grav := 3000.0
	for i in range(_items.size() - 1, -1, -1):
		var it: Dictionary = _items[i]
		it["t"] = float(it["t"]) + dt
		match str(it["state"]):
			"wait":
				if float(it["t"]) >= 0.0:
					it["state"] = "fall"
					it["t"] = 0.0
			"fall":
				var rest_y := float(it["ry"]) - float(it["rh"])
				it["vy"] = float(it["vy"]) + grav * dt
				it["y"] = float(it["y"]) + float(it["vy"]) * dt
				it["x"] = lerpf(float(it["x"]), float(it["rx"]), 1.0 - exp(-5.0 * dt))
				it["rot"] = float(it["rot"]) + float(it["spin"]) * dt
				if float(it["y"]) >= rest_y and float(it["vy"]) > 0.0:
					it["y"] = rest_y
					if int(it["b"]) == 0:
						_land(it)
					if int(it["b"]) < 2:
						it["vy"] = -float(it["vy"]) * (0.32 if int(it["b"]) == 0 else 0.16)
						it["spin"] = float(it["spin"]) * 0.3
						it["b"] = int(it["b"]) + 1
					else:
						it["state"] = "rest"
			"rest":
				it["x"] = lerpf(float(it["x"]), float(it["rx"]), 1.0 - exp(-10.0 * dt))
				it["y"] = lerpf(float(it["y"]), float(it["ry"]) - float(it["rh"]), 1.0 - exp(-10.0 * dt))
				it["rot"] = lerpf(float(it["rot"]), float(it["rest_rot"]), 1.0 - exp(-8.0 * dt))
			"out":
				it["vy"] = float(it["vy"]) + grav * 0.7 * dt
				it["y"] = float(it["y"]) + float(it["vy"]) * dt
				it["x"] = float(it["x"]) + float(it["vx"]) * dt
				it["rot"] = float(it["rot"]) + float(it["spin"]) * 2.0 * dt
				it["a"] = maxf(1.0 - float(it["t"]) / 0.45, 0.0)
				if float(it["t"]) >= 0.45:
					_items.remove_at(i)
	for i in range(_puffs.size() - 1, -1, -1):
		var pf: Array = _puffs[i]
		pf[1] = float(pf[1]) + dt
		if float(pf[1]) >= float(pf[2]):
			_puffs.remove_at(i)
	if fuse_k > 0.0 or orb_k > 0.0:
		_fuse.visible = true
		_place_fuse()
		_fuse_mat.set_shader_parameter("t", _t)
		_fuse_mat.set_shader_parameter("prog", fuse_k)
		_fuse_mat.set_shader_parameter("boost", boost)
		_fuse.modulate.a = clampf(1.0 - orb_k * 1.2, 0.0, 1.0)
	elif _fuse.modulate.a >= 0.99:
		_fuse.visible = false
	queue_redraw()
	_add.queue_redraw()
	_top.queue_redraw()


func _land(it: Dictionary) -> void:
	var key := str(it["key"])
	var p := Vector2(float(it["rx"]), float(it["ry"]))
	for i in (2 if lite else 4):
		_puffs.append([p + Vector2(_rng.randf_range(-26.0, 26.0), _rng.randf_range(-4.0, 6.0)), 0.0, _rng.randf_range(0.35, 0.55), _rng.randf_range(14.0, 26.0), KEY_COL[key]])
	var now := Time.get_ticks_msec()
	if now - _snd_last >= 45 and shell != null:
		_snd_last = now
		var pitch: float = {"shougu": 0.78, "lingjing": 1.3, "guhun": 1.02}[key]
		shell.sfx("pickup", -12.0, pitch * _rng.randf_range(0.95, 1.07))
		if key == "shougu":
			shell.sfx("card_flip", -16.0, 0.55)


func _place_fuse() -> void:
	var c := ip(POOL)
	var rr := POOL_R * _s
	var top := c.y - 520.0 * _s
	var bot := c.y + rr.y * 1.4
	_fuse.position = Vector2(c.x - rr.x * 1.3, top)
	_fuse.size = Vector2(rr.x * 2.6, bot - top)
	_fuse_mat.set_shader_parameter("rect_px", _fuse.size)
	_fuse_mat.set_shader_parameter("mouth_px", c - _fuse.position)
	_fuse_mat.set_shader_parameter("mouth_r", rr)
	_fuse_mat.set_shader_parameter("plume_h", 480.0 * _s)


## 一颗材料现在画在哪 / 多大 / 多亮 / 转角（合成时绕池心转着被吸进去、越转越小越亮）
func _now(it: Dictionary) -> Array:
	var z := float(it["z"])
	var base := lerpf(0.78, 1.12, clampf(z, 0.0, 1.0))
	var p := Vector2(float(it["x"]), float(it["y"]))
	var s := base
	if str(it["state"]) == "fall":
		var u := clampf(1.0 - ((float(it["ry"]) - float(it["rh"])) - p.y) / 700.0, 0.0, 1.0)
		s *= lerpf(1.3, 1.0, u)
	var k := fuse_k
	if k <= 0.0:
		return [ip(p), s, 0.0, float(it["rot"])]
	var rel := (p - POOL) / POOL_R
	var r0 := minf(rel.length(), 1.6)
	var a0 := atan2(rel.y, rel.x)
	var ang := a0 + pow(k, 1.25) * (7.0 + 3.0 * float(it["seed"]))
	var rr := r0 * (1.0 - pow(k, 1.15))
	var lift := sin(k * PI) * 120.0 * (0.4 + float(it["seed"]))
	var np := POOL + Vector2(cos(ang) * rr * POOL_R.x, sin(ang) * rr * POOL_R.y) - Vector2(0.0, lift)
	return [ip(np), s * (1.0 - pow(k, 1.7)), k, float(it["rot"]) + k * 10.0]


# ====================================================================
# 画
# ====================================================================

func _draw() -> void:
	var sx := sin(_shk * 26.0) * 10.0 * _shk
	# 背景：铺满、略放大（视差不露边）
	if _bg != null:
		draw_texture_rect(_bg, Rect2(_o + _par + Vector2(sx, 0.0) - IMG * _s * 0.01, IMG * _s * 1.02), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.05, 0.05))
	# 案面上的接触影（落定的颗、还在掉的颗越近越浓）
	for it: Dictionary in _items:
		if str(it["state"]) == "wait" or fuse_k > 0.4:
			continue
		var f := _now(it)
		var dp := ip(Vector2(float(it["x"]), float(it["ry"])))
		var near := 1.0
		if str(it["state"]) == "fall":
			near = clampf(1.0 - ((float(it["ry"]) - float(it["rh"])) - float(it["y"])) / 600.0, 0.0, 1.0)
		var sw := 70.0 * _s * float(f[1]) * (0.6 + 0.4 * near)
		draw_set_transform(dp + Vector2(sx, 0.0), 0.0, Vector2(1.0, 0.32))
		if _glow != null:
			draw_texture_rect(_glow, Rect2(-Vector2(sw, sw), Vector2(sw, sw) * 2.0), false, Color(0.05, 0.01, 0.01, 0.75 * near * float(it["a"]) * (1.0 - fuse_k)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 材料：按（离镜头远近 → 离案面高低）排序，近的、高的压在上面；还在掉的最后画
	var order: Array = _items.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa := str(a["state"]) == "fall"
		var fb := str(b["state"]) == "fall"
		if fa != fb:
			return fb
		if absf(float(a["ry"]) - float(b["ry"])) > 3.0:
			return float(a["ry"]) < float(b["ry"])
		return float(a["rh"]) < float(b["rh"]))
	for it: Dictionary in order:
		if str(it["state"]) == "wait":
			continue
		var f := _now(it)
		var p: Vector2 = f[0] + Vector2(sx, 0.0)
		var s := float(f[1])
		if s <= 0.02:
			continue
		var tex: Texture2D = it["tex"]
		var sz := 112.0 * _s * s
		draw_set_transform(p - Vector2(0.0, sz * 0.38), float(f[3]), Vector2.ONE)
		if tex != null:
			var lit := 1.0 + float(f[2]) * 1.3
			draw_texture_rect(tex, Rect2(-Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(lit, lit, lit, float(it["a"])))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 扬灰
	for pf: Array in _puffs:
		var u := float(pf[1]) / float(pf[2])
		var r := float(pf[3]) * _s * (0.6 + 1.0 * u)
		if _glow != null:
			draw_texture_rect(_glow, Rect2(ip(pf[0] as Vector2) + Vector2(sx, -u * 16.0 * _s) - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(0.85, 0.72, 0.6, 0.4 * (1.0 - u)))


## 加色：灯笼 / 台灯 / 窗的呼吸光、落地的小光、合成时每颗一团光、光团
func _draw_add() -> void:
	if _glow == null:
		return
	for i in LIGHTS.size():
		var L: Array = LIGHTS[i]
		var br := 0.5 + 0.5 * sin(_t * (0.9 + 0.17 * float(i)) + float(i) * 1.7)
		var r := float(L[1]) * _s * (1.0 + 0.06 * br)
		var a := (0.16 + 0.1 * br) * (0.55 if i == LIGHTS.size() - 1 else 1.0)
		_add.draw_texture_rect(_glow, Rect2(ip(L[0] as Vector2) - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(L[2] as Color, a))
	for pf: Array in _puffs:
		var u := float(pf[1]) / float(pf[2])
		var r := float(pf[3]) * _s * 0.9
		_add.draw_texture_rect(_glow, Rect2(ip(pf[0] as Vector2) + Vector2(0.0, -30.0 * _s) - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(pf[4] as Color, 0.5 * (1.0 - u)))
	# 古魂那堆：一团淡淡的紫火光（加持）
	var ng := count_items("guhun")
	if ng > 0 and fuse_k <= 0.0:
		var gp := ip(desk_pt(PILE["guhun"].x, PILE["guhun"].y)) - Vector2(0.0, 40.0 * _s)
		var gr := (90.0 + 14.0 * float(ng) + 10.0 * sin(_t * 3.0)) * _s
		_add.draw_texture_rect(_glow, Rect2(gp - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(KEY_COL["guhun"] as Color, 0.32))
	# 光团升起来以后这些小光跟着池子一起退（以前缩到池心成一个白点，一直挂到光团钻进窗里）
	var fa := 0.6 * fuse_k * clampf(1.0 - orb_k * 1.5, 0.0, 1.0)
	if fuse_k > 0.0 and fa > 0.005:
		for it: Dictionary in _items:
			var f := _now(it)
			var gr := (34.0 + 44.0 * fuse_k) * _s * maxf(float(f[1]), 0.25)
			_add.draw_texture_rect(_glow, Rect2((f[0] as Vector2) - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(KEY_COL[str(it["key"])] as Color, fa))
	if orb_k > 0.0:
		var oc := orb_pos()
		var base := Color(1.0, 0.78, 0.4).lerp(Color(0.8, 0.5, 1.0), boost * 0.8)
		var r := (60.0 + 50.0 * sin(orb_k * PI)) * _s * 1.4
		# 拖尾
		for j in 6:
			var q := _orb_at(maxf(orb_k - 0.05 * float(j + 1), 0.0))
			var tr := r * (0.8 - 0.11 * float(j))
			_add.draw_texture_rect(_glow, Rect2(q - Vector2(tr, tr), Vector2(tr, tr) * 2.0), false, Color(base, 0.35 * (1.0 - float(j) / 6.0)))
		_add.draw_texture_rect(_glow, Rect2(oc - Vector2(r, r) * 2.0, Vector2(r, r) * 4.0), false, Color(base, 0.5))
		_add.draw_texture_rect(_glow, Rect2(oc - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 0.97, 0.9, 0.95))
		if _spark != null:
			var sr := r * (1.5 + 0.2 * sin(_t * 20.0))
			_add.draw_set_transform(oc, _t * 2.0, Vector2.ONE)
			_add.draw_texture_rect(_spark, Rect2(-Vector2(sr, sr), Vector2(sr, sr) * 2.0), false, Color(1, 1, 0.95, 0.9))
			_add.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 光团：从液光池升起来，划一道弧飞进机器的玻璃窗
func _orb_at(k: float) -> Vector2:
	var a := ip(POOL) - Vector2(0.0, 60.0 * _s)
	var b := win_rect().get_center()
	var m := a.lerp(b, 0.5) + Vector2(-260.0 * _s, -120.0 * _s)
	var e := k * k * (3.0 - 2.0 * k)
	return a.lerp(m, e).lerp(m.lerp(b, e), e)


func orb_pos() -> Vector2:
	return _orb_at(orb_k)


## 上层：玻璃窗里的待机字 + 拉杆上一圈光（放了材料：该拉了）+ 堆旁的小牌 + 四边暗角
func _draw_top() -> void:
	var t := _top
	var wr := win_rect()
	var bf := UiStyle.brush()
	var kf := UiStyle.kai()
	# 窗里：放了材料写「启灵 ×N」（金、一呼一吸），没放写淡淡的「投入材料」
	if _win_a > 0.01:
		var txt := ("启灵 ×%d" % placed_n) if placed_n > 0 else "投入材料"
		var fs := 52
		var ts := bf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var sc := clampf(wr.size.y * 0.36 / float(fs), 0.6, 1.6)
		var br := 0.5 + 0.5 * sin(_t * 2.6)
		var col := Color(1.0, 0.82, 0.42, (0.75 + 0.25 * br) * _win_a) if placed_n > 0 else Color(0.55, 0.95, 0.85, (0.32 + 0.12 * br) * _win_a)
		t.draw_set_transform(wr.get_center(), 0.0, Vector2(sc, sc))
		var p0 := Vector2(-ts.x * 0.5, bf.get_ascent(fs) - ts.y * 0.5)
		t.draw_string_outline(bf, p0, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0, 0, 0, 0.45 * _win_a))
		t.draw_string(bf, p0, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		t.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 玻璃上一道慢慢扫过的反光
		var ph := fposmod(_t * 0.18, 1.0)
		var bx := wr.position.x + wr.size.x * (ph * 1.6 - 0.3)
		var poly := PackedVector2Array([Vector2(bx, wr.position.y), Vector2(bx + 60.0 * _s, wr.position.y), Vector2(bx - 40.0 * _s, wr.end.y), Vector2(bx - 100.0 * _s, wr.end.y)])
		var cut := Geometry2D.intersect_polygons(poly, PackedVector2Array([wr.position, Vector2(wr.end.x, wr.position.y), wr.end, Vector2(wr.position.x, wr.end.y)]))
		for pl: PackedVector2Array in cut:
			# 反光刚扫进 / 扫出窗边时裁出来的是一条退化的细缝（三角化失败会每帧刷一条 ERROR）：跳过
			if pl.size() >= 3 and not Geometry2D.triangulate_polygon(pl).is_empty():
				t.draw_colored_polygon(pl, Color(1, 1, 1, 0.05 * _win_a))
		# 放了材料：拉杆的红球一圈光（点它也能启灵）
		if placed_n > 0 and _glow != null:
			var lr := lever_rect()
			var kc := lr.position + Vector2(lr.size.x * 0.48, lr.size.y * 0.16)
			var gr := (44.0 + 10.0 * br) * _s
			t.draw_texture_rect(_glow, Rect2(kc - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(1.0, 0.5, 0.35, 0.55 * _win_a))
	# 堆旁的小牌：这次投了多少（图标在案上，牌上只写数）
	if badge_a > 0.01:
		for key: String in KEYS:
			var v := int(badge_vals.get(key, 0))
			if v <= 0 or _rested(key) <= 0:
				continue      # 第一颗落到案上才出小牌（以前材料还在天上飞，空案上就先挂了牌）
			var pc: Vector2 = PILE[key]
			var dp := ip(desk_pt(pc.x, pc.y + 0.32))
			var kk := float(_kick[key])
			var col: Color = KEY_COL[key]
			var txt := "%s ×%d" % [Defs.mat_name(key), v]
			var fs := 24
			var ts := kf.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var w := ts.x + 30.0
			var sc := 1.0 + 0.18 * kk
			t.draw_set_transform(dp, 0.0, Vector2(sc, sc))
			var r := Rect2(Vector2(-w * 0.5, -21.0), Vector2(w, 42.0))
			t.draw_style_box(UI.box(Color(0.06, 0.03, 0.03, 0.78 * badge_a), 21.0, 0.0, Color(0, 0, 0, 0), Color(col, 0.8 * badge_a), 2), r)
			var tp := Vector2(-ts.x * 0.5, kf.get_ascent(fs) - ts.y * 0.5)
			t.draw_string_outline(kf, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.6 * badge_a))
			t.draw_string(kf, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col.lerp(Color.WHITE, 0.55), badge_a))
			t.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 四边暗角（景深感：边上暗、正中亮）
	var w := size.x
	var h := size.y
	var e := minf(w, h) * 0.22
	var dk := Color(0.02, 0.01, 0.01, 0.55)
	var cl := Color(0.02, 0.01, 0.01, 0.0)
	t.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, e * 0.6), Vector2(0, e * 0.6)]), PackedColorArray([dk, dk, cl, cl]))
	t.draw_polygon(PackedVector2Array([Vector2(0, h - e * 0.7), Vector2(w, h - e * 0.7), Vector2(w, h), Vector2(0, h)]), PackedColorArray([cl, cl, dk, dk]))
	t.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(e, 0), Vector2(e, h), Vector2(0, h)]), PackedColorArray([dk, cl, cl, dk]))
	t.draw_polygon(PackedVector2Array([Vector2(w - e, 0), Vector2(w, 0), Vector2(w, h), Vector2(w - e, h)]), PackedColorArray([cl, dk, dk, cl]))
