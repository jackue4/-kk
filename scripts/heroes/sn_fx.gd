extends "res://scripts/heroes/sn_art.gd"
## 拳（日曜）各招的画面（2026-12-15，_tasks/fist_skills/DESIGN.md）。每次放一招建一个节点，本机和别人机器上调同一个静态函数。
##   punch   一拳打出去的锥形激波（M1 第四下 / 觉醒每一拳 / 蓄力 / 冲撞 / 各招收尾的那一拳，按 size 缩放）
##   heat    热视线 / 日冕射线：两道从眼睛里出来的光束，一直开着，技能脚本每帧给 aim()，stop() 才收；
##           日冕射线照负责人 2026-12-15 给的三张图：身后蓝弧、裂开的熔金 + 墨带、甩出来的光须、收完剩一串亮点；跟着 pw（0 ~ 1）越来越粗越来越密
##   breath  极寒吐息：同样一直开着，每帧 blow()；吹到哪，哪的地上拱冰棱
##   别人机器上：remote_hold() 每 0.1 秒收一次方向，自己补间
##   strike  超速连打的一下     flurry  光速乱拳那一大片     clap  雷霆拍掌     boom  音爆冲撞     sun_up  觉醒起手
## 这里只画：判定、破坏、镜头在 kit_zhenyue.gd。故意不写 class_name。

const ICE_SH := preload("res://shaders/sn_ice.gdshader")
const RAY_SH := preload("res://shaders/sn_ray.gdshader")        # 激光身子：裂开的熔金 + 墨带 + 蓝紫流线
const WHIP_SH := preload("res://shaders/sn_whip.gdshader")      # 从激光上甩出来的光须 / 墨带
const NZ_A := preload("res://assets/nova_fx/nv_noise_a.png")
const NZ_B := preload("res://assets/nova_fx/nv_noise_b.png")
## 日冕射线配的冷色（负责人 2026-12-15 给的参考图：人身上是蓝的、激光是金的，一冷一热）
const BOLT := {"hot": Color(0.78, 0.95, 1.0), "body": Color(0.16, 0.6, 1.0), "edge": Color(0.06, 0.16, 0.7), "rim": Color(0.5, 0.86, 1.0), "deep": Color(0.04, 0.12, 0.5),
		"ink": Color(0.01, 0.02, 0.08), "out": Color(0.16, 0.6, 1.0)}
const RAY_GOLD := {"c_core": Color(1.0, 0.99, 0.93), "c_hot": Color(1.0, 0.86, 0.42), "c_body": Color(1.0, 0.45, 0.07), "c_deep": Color(0.86, 0.2, 0.03), "c_dark": Color(0.2, 0.03, 0.03)}
const RAY_RED := {"c_core": Color(1.0, 0.95, 0.82), "c_hot": Color(1.0, 0.56, 0.2), "c_body": Color(1.0, 0.14, 0.03), "c_deep": Color(0.74, 0.02, 0.02), "c_dark": Color(0.1, 0.0, 0.02)}

# ---- 按住持续的光束 / 寒气（热视线、日冕射线、极寒吐息）：一直开着，技能脚本每帧给位置，stop() 才收 ----
const HOLD := 1.0e9
var _on := false             # 还开着
var _heat := false
var _aw := false
var _auto := false           # 别人放的：照收到的方向自己补间，断了半秒没消息就自己收
var _thin := false           # 细的一道：同屏光束太多或隔得远时，别人的只留光身和打中处一点亮
var _eye := Vector3.ZERO
var _dir := Vector3.FORWARD
var _hit_at := Vector3.ZERO
var _len := 22.0
var _pw := 0.0               # 日冕射线攒到几成力（0 ~ 1）：越粗、越亮、火墙越高
var _stage := 0
var _feed_t := 0.0
var _feed := [Vector3.ZERO, Vector3.ZERO, 0.0]      # 别人那边最后发来的 [眼睛, 到打中处的向量, 几成力]
var _beams: Array = []       # [丝, 左右哪只眼（0 = 正中）, 起初多宽, 第几层]
var _halo: Array = []
var _spark: CPUParticles3D
var _flare: Dictionary = {}
var _lick_t := 0.0           # 打中处下一簇往回溅的火舌
var _last_burn := Vector3.INF
var _wall_t := 0.0           # 下一簇火墙什么时候冒
var _pulse_t := 0.0          # 下一圈脉冲
var _jet_t := 0.0
var _sheets: Array = []      # 激光身子：[丝, 哪只眼（0 = 正中）, 起初多宽, 攒满多宽]
var _rings: Array = []       # 身后那几道蓝弧：[环, 往后几米, 多大, 转多快, 起始角]
var _pools: Array = []       # 地上的光：[光, 0 = 脚下 / 1 = 激光底下]
var _whips: Array = []       # 甩出来的光须 / 墨带（一池子轮着用）：[网格, 材质, 出生, 活多久]
var _whip_t := 0.0
var _ink_t := 0.0
var _dim: MeshInstance3D     # 四下压暗（只有放招的人自己看得到），激光才亮得出来
var _dmat: ShaderMaterial
var _dusk := 0.0
static var _strip: ArrayMesh = null
static var _strip_lo: ArrayMesh = null
var _fan: Array = []         # 寒气的丝：[丝, 横偏, 竖偏]
var _snow: Array = []        # 寒气的粒子
var floor_fn := Callable()
# ---- 冰 ----
const ICE_T := 1.5           # 一根冰棱立多久
var _ice: MultiMeshInstance3D
var _ice_x: Array = []       # [位置, 倒向, 高, 出来的时刻, 碎过没有]
var _ice_i := 0
var _ice_t := 0.0
var _frost_t := -10.0
var _frost_at := Vector3.INF
static var _cone: CylinderMesh = null


static func _new(pos: Vector3, dir: Vector3, floor_y := -1.0e9) -> Node3D:
	if not HeroFx.ok():
		return null
	var n: Node3D = (load("res://scripts/heroes/sn_fx.gd") as GDScript).new()
	n.call("_set_fwd", dir)
	n.set("ground", floor_y if floor_y > -1.0e8 else pos.y)
	Vfx.root.add_child(n)
	return n


# ---------- 一拳的锥形激波 ----------

static func punch(pos: Vector3, dir: Vector3, size: float, pal := SUN) -> void:
	var n := _new(pos, dir)
	if n != null:
		n.call("_punch", pos, dir.normalized(), size, pal)


func _punch(pos: Vector3, d: Vector3, size: float, pal: Dictionary) -> void:
	var lite := Vfx.lite
	var ax := _perp(d)
	var x: Vector3 = ax[0]
	var y: Vector3 = ax[1]
	# 一圈圈立着的气环顺着拳头推出去，越远越大
	var rings := 2 if size < 1.0 else 3
	for i in rings:
		var f := float(i)
		_puff({"sh": "arc", "pos": pos + d * f * 0.8 * size, "vel": d * (9.0 + 5.0 * f) * size, "s0": 0.7 * size, "s1": (2.6 + 1.5 * f) * size, "t0": t + 0.03 * f,
				"grow": 0.16, "hold": 0.0, "fade": 0.16, "basis": Basis(x, y, d), "pal": pal, "a": 0.85 - 0.15 * f, "prio": 2, "p": {"arc": 1.0, "radius": 0.86, "thick": 0.08}})
	# 锥形的一束尖芒
	var ns := (3 if lite else 5) if size < 1.0 else (5 if lite else 8)
	for i in ns:
		var a := TAU * (float(i) + randf() * 0.7) / float(ns)
		var out := x * cos(a) + y * sin(a)
		var ln := randf_range(2.6, 4.6) * size
		_gust({"base": pos - d * 0.2 * size, "dir": d + out * randf_range(0.18, 0.62), "len": ln, "wid": ln * 0.3, "open": 0.03, "over": 0.5, "rise": 0.05, "hold": 0.02,
				"fade": 0.16, "prio": 1, "pal": pal, "p": {"w0": 0.75, "w1": 0.0, "curve": 0.75, "flow": 9.0, "jag": 0.5}})
	_puff({"pos": pos, "s0": 1.2 * size, "s1": 4.4 * size, "grow": 0.06, "hold": 0.02, "fade": 0.14, "star": 1.0, "soft": 6.0, "pal": pal, "prio": 3})
	_embers(pos, {"n": 14.0 + 16.0 * size, "life": 0.5, "shot": true, "dir": d, "spread": 38.0, "v0": 7.0 * size, "v1": 20.0 * size, "g": -6.0, "size": 0.45 + 0.35 * size, "pal": pal})
	if size >= 1.0:
		Vfx.space_ring(pos + d * size, 2.0 * size, pal["out"], 0.35, 0.05)


# ---------- 超速连打的一下 ----------

static func strike(pos: Vector3, dir: Vector3, size: float) -> void:
	var n := _new(pos, dir)
	if n != null:
		n.call("_strike", pos, dir.normalized(), size)


func _strike(pos: Vector3, d: Vector3, size: float) -> void:
	var ax := _perp(d)
	# 一道穿过去的光：人从这一头闪到那一头
	_gust({"base": pos - d * 3.2 * size, "dir": d, "len": 5.4 * size, "wid": 0.9 * size, "open": 0.02, "rise": 0.04, "hold": 0.02, "fade": 0.14, "prio": 1,
			"p": {"w0": 0.05, "w1": 0.6, "curve": 1.2, "flow": 12.0, "jag": 0.25, "white": 0.2, "sway": 0.0}})
	_puff({"sh": "arc", "pos": pos, "vel": d * 8.0, "s0": 0.5 * size, "s1": 2.3 * size, "grow": 0.11, "fade": 0.1, "basis": Basis(ax[0], ax[1], d), "a": 0.8, "prio": 2,
			"p": {"arc": 1.0, "radius": 0.86, "thick": 0.09}})
	_puff({"pos": pos, "s0": 0.8 * size, "s1": 2.4 * size, "grow": 0.04, "hold": 0.01, "fade": 0.1, "star": 1.0, "soft": 6.0, "prio": 3})
	_embers(pos, {"n": 10, "life": 0.35, "shot": true, "dir": d, "spread": 50.0, "v0": 5.0, "v1": 15.0, "g": -6.0, "size": 0.55})


# ---------- 光速乱拳 ----------

## pos = 人的中心，dur = 打多久；最后那一大拳另外由 punch 画
static func flurry(pos: Vector3, dir: Vector3, dur: float) -> Node3D:
	var n := _new(pos, dir)
	if n != null:
		n.call("_flurry", pos, dir.normalized(), dur)
	return n


func _flurry(c: Vector3, d: Vector3, dur: float) -> void:
	var ax := _perp(d)
	var x: Vector3 = ax[0]
	var y: Vector3 = ax[1]
	var gap := 0.05 if Vfx.lite else 0.028
	var n := int(dur / gap)
	for i in n:
		_cue(t + gap * float(i), func() -> void:
			var off := x * randf_range(-4.8, 4.8) + y * randf_range(-1.6, 3.8)
			var from := c + d * 0.4 + off * 0.28
			var to := c + d * randf_range(6.0, 11.0) + off
			var dd := (to - from).normalized()
			var ln := from.distance_to(to)
			_gust({"base": from, "dir": dd, "len": ln, "wid": randf_range(1.3, 2.6), "open": 0.02, "rise": 0.05, "hold": 0.02, "fade": 0.16, "prio": 1,
					"p": {"w0": 0.05, "w1": 0.7, "curve": 1.3, "flow": 13.0, "jag": 0.3, "white": 0.15, "sway": 0.0}})
			if randf() < 0.6:
				_puff({"sh": "arc", "pos": to, "vel": dd * 7.0, "s0": 0.6, "s1": randf_range(2.4, 4.4), "t0": t + 0.03, "grow": 0.12, "fade": 0.1, "basis": Basis(x, y, d), "a": 0.75,
						"prio": 2, "p": {"arc": 1.0, "radius": 0.86, "thick": 0.08}}))
	for i in int(dur / 0.22):
		_cue(t + 0.22 * float(i), func() -> void:
			_puff({"sh": "arc", "pos": c + d * 2.0, "vel": d * 16.0, "s0": 1.5, "s1": 12.0, "grow": 0.26, "fade": 0.14, "basis": Basis(x, y, d), "a": 0.7, "prio": 2,
					"p": {"arc": 1.0, "radius": 0.9, "thick": 0.05}})
			_embers(c + d * 5.0, {"n": 26, "life": 0.45, "shot": true, "dir": d, "spread": 60.0, "v0": 8.0, "v1": 24.0, "g": -5.0, "r": 2.6, "size": 0.9}))


# ---------- 热视线 / 日冕射线 ----------

static func heat(eye: Vector3, dir: Vector3, aw: bool, reach: float, auto := false, thin := false) -> Node3D:
	var n := _new(eye, dir)
	if n != null:
		n.set("_thin", thin)
		n.call("_heat_begin", eye, dir.normalized(), aw, reach, auto)
	return n


func _heat_begin(eye: Vector3, d: Vector3, aw: bool, reach: float, auto: bool) -> void:
	_on = true
	_heat = true
	_aw = aw
	_auto = auto
	_eye = eye
	_dir = d
	_len = reach
	life = HOLD
	var k := 1.7 if aw else 1.3
	if _thin:
		var tw := 0.9 if aw else 1.3
		if aw:
			_sheets.append([_ray_sheet(0.0, RAY_GOLD, 1, {"ink": 1.0, "neck": 3.5, "flow": 1.15}), 0.0, 2.3, 5.6])
		_beams.append([_glow({"beam_a": eye, "beam_b": eye + d * reach, "wid": tw, "grow": 0.05, "hold": HOLD, "fade": 0.16, "c_in": Color(1.0, 0.99, 0.94), "c_out": Color(1.0, 0.72, 0.3) if aw else Color(1.0, 0.16, 0.06), "a": 1.0, "prio": 2}),
				0.0, tw, 3 if aw else 1])
		_flare = _glow({"pos": eye + d * reach, "s0": 1.6 * k, "s1": 4.8 * k, "grow": 0.06, "hold": HOLD, "fade": 0.16, "rays": 0.8, "star": 0.8, "soft": 3.0, "pal": SUN if aw else HEAT, "prio": 3})
		_feed = [eye, d * reach, 0.0]
		aim(eye, d, eye + d * reach, 0.0)
		return
	if aw:
		# 一股熔金：外面一层墨带 + 蓝紫流线，里面是裂开的芯（两张面片，越攒越粗）
		_sheets.append([_ray_sheet(1.0, RAY_GOLD, -1, {"ink": 1.0, "cool": 1.0, "neck": 6.0, "flow": 1.0}), 0.0, 4.6, 11.0])
		_sheets.append([_ray_sheet(0.0, RAY_GOLD, 1, {"ink": 1.0, "neck": 3.5, "flow": 1.15}), 0.0, 2.3, 5.6])
		# 正中一根白热的细芯：身子再怎么裂，光也是连着的
		_beams.append([_glow({"beam_a": eye, "beam_b": eye + d * reach, "wid": 0.9, "grow": 0.06, "hold": HOLD, "fade": 0.2, "c_in": Color(1.0, 0.99, 0.93), "c_out": Color(1.0, 0.72, 0.3), "a": 0.95, "prio": 2}), 0.0, 0.9, 3])
		# 身后几道细细的蓝弧，一圈套一圈慢慢转
		for i in (3 if Vfx.lite else 4):
			var f := float(i)
			_rings.append([_glow({"sh": "arc", "pos": eye, "s0": 1.0, "s1": 4.0, "t0": t + 0.04 * f, "grow": 0.16, "hold": HOLD, "fade": 0.25, "basis": Basis.IDENTITY, "pal": BOLT, "a": 0.95 - 0.13 * f, "prio": 0,
					"p": {"arc": 0.62 - 0.07 * f, "radius": 0.9, "thick": 0.017}}), 0.1 + 0.16 * f, 2.9 + 0.75 * f, 0.0, -0.31 + 0.035 * f])
		_rings.append([_glow({"sh": "arc", "pos": eye, "s0": 1.0, "s1": 4.0, "grow": 0.2, "hold": HOLD, "fade": 0.25, "basis": Basis.IDENTITY, "pal": BOLT, "a": 0.5, "prio": 0,
				"p": {"arc": 0.3, "radius": 0.9, "thick": 0.03}}), 0.0, 3.3, 0.0, 0.35])
		_pools.append([_glow({"pos": eye, "s0": 2.0, "s1": 9.0, "grow": 0.2, "hold": HOLD, "fade": 0.4, "soft": 1.7, "basis": Basis.IDENTITY, "c_in": Color(0.3, 0.8, 1.0), "pal": BOLT, "a": 0.42, "prio": -3}), 0])
		_pools.append([_glow({"pos": eye, "s0": 1.0, "s1": 1.0, "grow": 0.2, "hold": HOLD, "fade": 0.4, "soft": 1.5, "basis": Basis.IDENTITY, "c_in": Color(0.5, 0.36, 1.0), "c_out": Color(0.28, 0.14, 1.0), "a": 0.4, "prio": -3}), 1])
	for s: float in [-1.0, 1.0]:
		if not aw:
			_sheets.append([_ray_sheet(0.0, RAY_RED, 1, {"ink": 0.7, "neck": 2.6, "flow": 1.3}), s, 1.7, 1.7])
		var wi := 0.75 if aw else 0.62
		_beams.append([_glow({"beam_a": eye, "beam_b": eye + d * reach, "wid": wi, "grow": 0.05, "hold": HOLD, "fade": 0.14, "c_in": Color(1.0, 0.99, 0.95), "c_out": Color(1.0, 0.62, 0.22) if aw else Color(1.0, 0.16, 0.06), "a": 1.0, "prio": 2}), s, wi, 1])
		# 眼里那一点星
		_halo.append([_glow({"pos": eye, "s0": 0.5 * k, "s1": 1.7 * k, "grow": 0.05, "hold": HOLD, "fade": 0.12, "star": 1.0, "soft": 6.0, "pal": BOLT if aw else HEAT, "prio": 4}), s, 1.7 * k])
	if not aw:
		# 裹着两道光的那层热：一线柔光
		_pools.append([_glow({"pos": eye, "s0": 1.0, "s1": 1.0, "grow": 0.1, "hold": HOLD, "fade": 0.25, "soft": 1.6, "basis": Basis.IDENTITY, "c_in": Color(1.0, 0.45, 0.2), "c_out": Color(1.0, 0.1, 0.03), "a": 0.4, "prio": -3}), 1])
		_halo.append([_glow({"beam_a": eye, "beam_b": eye + d * reach, "wid": 2.4 * k, "grow": 0.06, "hold": HOLD, "fade": 0.2, "c_in": Color(1.0, 0.42, 0.2), "pal": HEAT, "a": 0.42, "prio": 0}), 0.0, 2.4 * k])
	_whip_pool((10 if aw else 3) if Vfx.lite else (22 if aw else 6))
	_flare = _glow({"pos": eye + d * reach, "s0": 1.6 * k, "s1": 4.8 * k, "grow": 0.06, "hold": HOLD, "fade": 0.16, "rays": 0.8, "star": 0.8, "soft": 3.0, "pal": SUN if aw else HEAT, "prio": 3})
	_spark = _embers(eye + d * reach, {"n": 70.0 * k, "life": 0.5, "dir": -d + Vector3.UP * 0.8, "spread": 62.0, "v0": 5.0, "v1": 18.0 * sqrt(k), "g": -12.0, "r": 0.3 * k, "size": 0.8 * sqrt(k),
			"pal": SUN if aw else HEAT, "until": HOLD})
	_feed = [eye, d * reach, 0.0]
	aim(eye, d, eye + d * reach, 0.0)


## 激光身子的一张面片。挂进 _silks 里走同一套出来 / 收掉（_silks_tick 每帧让它朝着镜头）
func _ray_sheet(mode: float, pal: Dictionary, prio: int, p: Dictionary) -> Dictionary:
	var m := _nv_mat(RAY_SH, pal)
	m.render_priority = prio
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("open", 0.0)
	m.set_shader_parameter("rise", 0.0)
	m.set_shader_parameter("c_cool", BOLT["body"])
	for key: String in p:
		m.set_shader_parameter(key, p[key])
	var mi := _mi(_quad(), m, _len)
	var s := {"mi": mi, "m": m, "b": _eye, "d": _dir, "l": _len, "w": 1.0, "t0": t, "o": 0.1, "r": 0.1, "h": HOLD, "f": 0.3, "n": 1.0, "sp": 1.0, "ov": 0.0}
	_silks.append(s)
	return s


static func _nv_mat(sh: Shader, pal: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("nz_a", NZ_A)
	m.set_shader_parameter("nz_b", NZ_B)
	m.set_shader_parameter("band", 0.25)
	m.set_shader_parameter("seed", randf())
	for key: String in pal:
		m.set_shader_parameter(key, pal[key])
	return m


## 一条分段的窄带（弯曲在 sn_whip 的顶点里算）
static func _strip_mesh() -> ArrayMesh:
	var lo := Vfx.lite
	if (_strip_lo if lo else _strip) != null:
		return _strip_lo if lo else _strip
	var n := 22 if lo else 40
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for i in n + 1:
		var u := float(i) / float(n)
		for x: float in [0.0, 1.0]:
			vs.append(Vector3(x, 0.0, u))
			uv.append(Vector2(x, u))
		if i < n:
			var a := i * 2
			ix.append_array(PackedInt32Array([a, a + 1, a + 3, a, a + 3, a + 2]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	var me := ArrayMesh.new()
	me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if lo:
		_strip_lo = me
	else:
		_strip = me
	return me


func _whip_pool(n: int) -> void:
	for i in n:
		var m := _nv_mat(WHIP_SH, RAY_GOLD if _aw else RAY_RED)
		_whips.append([_mi(_strip_mesh(), m, 40.0), m, -10.0, 0.0])


## 甩一条出来：s = 离眼睛几米；ink = 墨带
func _whip(s: float, ink: bool) -> void:
	for w: Array in _whips:
		if float(w[3]) > 0.0:
			continue
		var m: ShaderMaterial = w[1]
		var g := lerpf(0.75, 1.75, _pw) if _aw else 0.45
		var ax := _perp(_dir)
		(w[0] as MeshInstance3D).global_transform = Transform3D(Basis(ax[0], ax[1], _dir), _eye + _dir * s)
		m.render_priority = 0 if ink else 2
		var near := clampf(s / 9.0, 0.35, 1.0)      # 挨着人的那几条小一点：越肩看过去别糊住准星
		for q: Array in [["k", 0.0], ["seed", randf()], ["phase", randf() * TAU], ["ink", 1.0 if ink else 0.0], ["bl", randf_range(5.0, 11.0) * g], ["wid", (randf_range(0.28, 0.6) if ink else randf_range(0.14, 0.34)) * g * near],
				["r0", 0.25 * g], ["r1", randf_range(0.3, 1.0) * g], ["amp", (randf_range(0.3, 1.0) if ink else randf_range(0.5, 2.0)) * g * near], ["turns", randf_range(-0.7, 0.7)],
				["curl", (0.35 if ink else randf_range(0.4, 1.1)) * g * near], ["drift", randf_range(5.0, 16.0)]]:
			m.set_shader_parameter(str(q[0]), q[1])
		w[2] = t
		w[3] = randf_range(0.34, 0.6)
		return


func _whips_tick() -> void:
	for w: Array in _whips:
		if float(w[3]) <= 0.0:
			continue
		var k := (t - float(w[2])) / float(w[3])
		if _ab_t >= 0.0:
			k = maxf(k, 0.35 + (t - _ab_t) * 3.0)
		var mi: MeshInstance3D = w[0]
		if k >= 1.0:
			w[3] = 0.0
			mi.visible = false
			continue
		(w[1] as ShaderMaterial).set_shader_parameter("k", k)
		mi.visible = true


func _whips_live() -> bool:
	return _whips.any(func(w: Array) -> bool: return float(w[3]) > 0.0)


## 放招的人自己这边：把四下压暗（越攒越暗），像参考图那样只剩人身上的蓝和激光的金（普通热视线只轻轻压一点）。画在所有特效前面，特效的亮度不受影响
func dusk() -> void:
	_dmat = ShaderMaterial.new()
	_dmat.shader = DIM_SH
	_dmat.render_priority = -30
	for q: Array in [["k", 0.0], ["lit_k", 0.0], ["glow_dir", fwd], ["col_top", Color(0.012, 0.014, 0.05)], ["col_low", Color(0.07, 0.04, 0.2)], ["a_top", 0.95], ["a_low", 0.94]]:
		_dmat.set_shader_parameter(str(q[0]), q[1])
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 10
	_dim = _mi(sm, _dmat, 4000.0)


func _dusk_tick(dt: float) -> void:
	if _dim == null:
		return
	var want := 0.0
	if _on:
		want = lerpf(0.66, 0.95, _pw) if _aw else 0.4      # 普通的热视线只轻轻压一点
		if RenderingServer.get_current_rendering_method() == "gl_compatibility":
			want *= 0.82      # 网页档同样的数压得更黑，收一点，别看不清敌人
	_dusk = move_toward(_dusk, want, dt * (3.0 if _on else (0.7 if _aw else 1.6)))
	var cam := get_viewport().get_camera_3d()
	_dim.visible = _dusk > 0.003 and cam != null
	if not _on and _dusk <= 0.003:
		_dim.queue_free()
		_dim = null
		return
	if cam == null:
		return
	_dmat.set_shader_parameter("k", _dusk)
	_dmat.set_shader_parameter("glow_dir", fwd)
	# 人身上少压一点：看得清动作
	var vs := get_viewport().get_visible_rect().size
	var at := _eye - Vector3.UP * 0.6
	if not cam.is_position_behind(at):
		var sp := cam.unproject_position(at)
		_dmat.set_shader_parameter("lit_uv", Vector2(sp.x / maxf(vs.x, 1.0), sp.y / maxf(vs.y, 1.0)))
		_dmat.set_shader_parameter("lit_r", clampf(1.6 / maxf(cam.global_position.distance_to(at) * tan(deg_to_rad(cam.fov) * 0.5), 0.1), 0.05, 0.5))
		_dmat.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
		_dmat.set_shader_parameter("lit_k", 0.6)
	_dim.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 60.0), cam.global_position)


## 技能脚本每帧给：眼睛在哪、光束朝哪、这会儿烧在哪、攒到几成力
func aim(eye: Vector3, d: Vector3, hit_at: Vector3, pw := 0.0) -> void:
	if not _on:
		return
	_eye = eye
	_dir = d
	_hit_at = hit_at
	_pw = clampf(pw, 0.0, 1.0)
	var far := eye.distance_to(hit_at)
	var gap := 0.24 if _aw else 0.17      # 两只眼睛隔多开：两道光一路分着、到头并成一点
	var sd := d.cross(Vector3.UP)
	sd = sd.normalized() if sd.length_squared() > 1e-5 else _side
	var flick := 1.0 + (0.05 + 0.07 * _pw) * sin(t * 47.0)
	_set_fwd(d)
	for b: Array in _beams:
		var g: Dictionary = b[0]
		var side := float(b[1])
		var e := eye + sd * gap * side
		g["beam_a"] = e
		if int(b[3]) == 3:
			g["beam_b"] = eye + d * (far + 2.0)
			g["wid"] = float(b[2]) * lerpf(1.0, 2.8, _pw) * flick
		elif _aw:
			# 眼里出来的两道，走几米就并进那一股里
			g["beam_b"] = eye + d * minf(7.0, maxf(far, 1.0))
			g["wid"] = float(b[2]) * lerpf(1.0, 1.7, _pw) * flick
		else:
			g["beam_b"] = hit_at + sd * gap * 0.35 * side + d * 1.5
			g["wid"] = float(b[2]) * flick
	for q: Array in _sheets:
		var s: Dictionary = q[0]
		var e := eye + sd * gap * float(q[1]) + d * (0.5 if _aw else 0.0)
		var to := hit_at + sd * gap * 0.35 * float(q[1]) + d * (1.2 if _aw else 0.4) - e
		s["b"] = e
		s["d"] = to.normalized()
		s["l"] = maxf(to.length(), 1.0)
		s["w"] = lerpf(float(q[2]), float(q[3]), _pw) * (1.0 + 0.5 * (flick - 1.0))
		var m: ShaderMaterial = s["m"]
		m.set_shader_parameter("blen", float(s["l"]))
		m.set_shader_parameter("pw", _pw)
	if _aw:
		_aura(eye, d, sd)
	_pools_tick(eye, d, far)
	# 甩光须、墨带：越攒越密
	if t >= _whip_t:
		_whip_t = t + (lerpf(0.085, 0.03, _pw) if _aw else 0.13) * (2.2 if Vfx.lite else 1.0)
		_whip(2.5 + (minf(far, 46.0) - 2.5) * pow(randf(), 1.5), false)
	if _aw and t >= _ink_t:
		_ink_t = t + lerpf(0.2, 0.075, _pw) * (2.2 if Vfx.lite else 1.0)
		_whip(3.5 + (minf(far, 40.0) - 3.5) * pow(randf(), 1.4), true)
	for h: Array in _halo:
		var g: Dictionary = h[0]
		if g.has("beam_a"):
			g["beam_a"] = eye
			g["beam_b"] = hit_at
			g["wid"] = float(h[2]) * lerpf(1.0, 2.2, _pw)
		else:
			g["pos"] = eye + sd * gap * float(h[1]) + d * 0.05
			g["s1"] = float(h[2]) * lerpf(1.0, 1.9, _pw) * flick
	if not _flare.is_empty():
		_flare["pos"] = hit_at - d * 0.3
		_flare["s1"] = (8.2 if _aw else 4.8) * lerpf(1.0, 2.1, _pw) * flick
	if is_instance_valid(_spark):
		_spark.global_position = hit_at - d * 0.2
		_spark.direction = (-d + Vector3.UP * 0.8).normalized()
		if _aw:
			_spark.initial_velocity_max = lerpf(20.0, 42.0, _pw)
			_spark.scale_amount_max = lerpf(1.1, 2.2, _pw)
	# 打中处往回溅的火舌
	if not _thin and t >= _lick_t and far < _len - 0.5:
		_lick_t = t + (lerpf(0.09, 0.04, _pw) if _aw else 0.09) * (2.0 if Vfx.lite else 1.0)
		var lx := _perp(d)
		var la := randf() * TAU
		var lo := ((lx[0] as Vector3) * cos(la) + (lx[1] as Vector3) * absf(sin(la)))
		var ll := randf_range(1.6, 3.0) * (lerpf(1.1, 3.4, _pw) if _aw else 0.8)
		_gust({"base": hit_at - d * 0.3, "dir": lo + Vector3.UP * 0.35 - d * randf_range(0.1, 0.7), "len": ll, "wid": ll * 0.34, "open": 0.03, "over": 0.4, "rise": 0.06, "hold": 0.03, "fade": 0.2, "prio": 2,
				"pal": SUN if _aw else HEAT, "p": {"w0": 0.75, "w1": 0.0, "curve": 0.75, "flow": 9.0, "jag": 0.5}})
	# 一圈圈脉冲顺着光束推出去：越攒越密、越大
	if not _thin and t >= _pulse_t:
		_pulse_t = t + (lerpf(0.26, 0.1, _pw) if _aw else 0.22) * (1.7 if Vfx.lite else 1.0)
		var ax := _perp(d)
		var sz := lerpf(2.4, 6.5, _pw) if _aw else 1.5
		_puff({"sh": "arc", "pos": eye + d * 1.2, "vel": d * 62.0, "s0": 0.5, "s1": sz, "grow": 0.2, "hold": 0.02, "fade": 0.14, "basis": Basis(ax[0], ax[1], d), "pal": BOLT if _aw else HEAT, "a": 0.55 if _aw else 0.7,
				"prio": 2, "p": {"arc": 1.0, "radius": 0.9, "thick": 0.035 if _aw else 0.07}})
	if _aw and not _thin:
		var st := int(_pw * 2.999)
		if st > _stage:
			_stage = st
			_stage_up(eye, d)
		if t >= _wall_t and eye.y - ground < 9.0:
			_wall_t = t + lerpf(0.14, 0.045, _pw) * (2.0 if Vfx.lite else 1.0)
			_fire_wall(d, far)


## 人这一头的蓝：身后几道弧（越攒越大、转得越快）
func _aura(eye: Vector3, d: Vector3, sd: Vector3) -> void:
	var up := sd.cross(d).normalized()
	var c := eye - Vector3.UP * 0.45
	var puff := 1.0 + 0.05 * sin(t * 9.0)
	# 一半朝着光、一半朝着镜头：从侧面看也是一道道弧，不会立成一条线。开口那一边朝着光去的方向
	var cam := get_viewport().get_camera_3d()
	var nz := -d
	if cam != null:
		var tc := (cam.global_position - c).normalized()
		nz = (-d * 0.55 + tc * (1.0 if tc.dot(-d) > -0.5 else 0.0)).normalized()
	var ox := d - nz * d.dot(nz) - up * 0.3
	ox = (ox - nz * ox.dot(nz)).normalized()
	var bs := Basis(ox, nz.cross(ox), nz)
	for r: Array in _rings:
		var g: Dictionary = r[0]
		g["pos"] = c - d * float(r[1]) * lerpf(1.0, 1.5, _pw)
		g["basis"] = bs
		g["s1"] = float(r[2]) * lerpf(0.82, 1.3, _pw) * puff
		# 缺口正对着光出去的那一边；弧身一左一右轻轻摆，越攒摆得越急
		(g["m"] as ShaderMaterial).set_shader_parameter("spin", float(r[4]) + 0.06 * sin(t * (2.0 + 5.0 * _pw) + float(r[1]) * 5.0))


## 地上的光：脚下一摊蓝、激光底下一道紫（普通热视线是一道红）
func _pools_tick(eye: Vector3, d: Vector3, far: float) -> void:
	for q: Array in _pools:
		var g: Dictionary = q[0]
		if int(q[1]) == 0:
			var y := float(floor_fn.call(eye)) if floor_fn.is_valid() else ground
			g["pos"] = Vector3(eye.x, y + 0.14, eye.z)
			g["basis"] = Basis(fwd, _side, Vector3.UP)
			g["s1"] = lerpf(7.0, 12.0, _pw)
			g["a"] = 0.5 * clampf(1.0 - (eye.y - y - 2.0) / 8.0, 0.0, 1.0)
		else:
			var ln := minf(far, 44.0)
			var mid := eye + d * ln * 0.5
			var y := float(floor_fn.call(mid)) if floor_fn.is_valid() else ground
			g["pos"] = Vector3(mid.x, y + 0.12, mid.z)
			g["basis"] = Basis(fwd * maxf(ln, 4.0), _side * (lerpf(7.0, 14.0, _pw) if _aw else 4.5), Vector3.UP)
			g["a"] = lerpf(0.28, 0.5, _pw) * clampf(1.0 - (mid.y - y - 3.0) / 9.0, 0.0, 1.0)


## 收了以后（参考图三）：激光那一线上剩一串亮点慢慢飘、几截蓝的金的细光淡掉
func _afterglow() -> void:
	var far := minf(_eye.distance_to(_hit_at), 60.0)
	if far < 4.0:
		return
	var f := lerpf(0.5, 1.0, _pw)
	var n := int((14.0 if Vfx.lite else 32.0) * f)
	for i in n:
		var s := lerpf(2.0, far, (float(i) + randf()) / float(n))
		var p := _eye + _dir * s + Vector3(randf_range(-0.6, 0.6), randf_range(-0.5, 0.5), randf_range(-0.6, 0.6))
		if i % 3 == 0:
			_embers(p, {"n": 34, "life": randf_range(0.8, 1.5), "shot": true, "dir": _dir, "spread": 80.0, "v0": 0.4, "v1": 3.5, "g": -0.5, "box": Vector3(1.6, 0.9, 1.6), "size": 0.62})
		else:
			var ln := randf_range(1.2, 4.5) * f
			var blue := i % 2 == 0
			_puff({"beam_a": p, "beam_b": p + _dir * ln, "wid": randf_range(0.25, 0.5), "t0": t + randf() * 0.12, "grow": 0.04, "hold": randf_range(0.05, 0.25), "fade": randf_range(0.25, 0.5), "pal": BOLT if blue else SUN,
					"c_in": Color(0.75, 0.92, 1.0) if blue else Color(1.0, 0.95, 0.7), "a": 0.9, "prio": 1})


## 又上了一级：眼前荡开两圈、一把光须一起甩出来、多喷一把火星
func _stage_up(eye: Vector3, d: Vector3) -> void:
	var ax := _perp(d)
	var f := float(_stage)
	for i in 2:
		_puff({"sh": "arc", "pos": eye + d * (0.8 + 1.4 * float(i)), "vel": d * 12.0, "s0": 0.8, "s1": 6.0 + 2.5 * f - 1.5 * float(i), "t0": t + 0.05 * float(i), "grow": 0.2, "hold": 0.0, "fade": 0.2,
				"basis": Basis(ax[0], ax[1], d), "pal": BOLT, "a": 0.9, "prio": 3, "p": {"arc": 1.0, "radius": 0.88, "thick": 0.07}})
	for i in (2 if Vfx.lite else 5):
		_whip(randf_range(3.0, 16.0), i % 3 == 2)
	_embers(eye + d * 1.5, {"n": 30.0 + 20.0 * f, "life": 0.5, "shot": true, "dir": d, "spread": 50.0, "v0": 10.0, "v1": 30.0, "g": -4.0, "size": 0.9})
	Vfx.space_ring(eye + d * 1.5, 3.0 + 1.5 * f, BOLT["out"], 0.4, 0.06 + 0.02 * f)


## 日冕射线底下的火墙：光照到哪，哪一线的地上就窜起一排火舌（从人身前一直排到打中的地方，越远越高、越攒越高）
func _fire_wall(d: Vector3, far: float) -> void:
	var f := Vector3(d.x, 0.0, d.z)
	if f.length() < 0.2 or far < 7.0:
		return
	f = f.normalized()
	for i in (1 if _pw < 0.35 else 2):
		var s := randf_range(6.0, minf(far, 42.0))
		var y := _eye.y + d.y * s
		var p := Vector3(_eye.x, 0.0, _eye.z) + f * s
		p.y = float(floor_fn.call(p)) if floor_fn.is_valid() else ground
		if y - p.y > 9.0:
			continue
		var h := lerpf(2.6, 7.0, clampf((s - 6.0) / 26.0, 0.0, 1.0)) * randf_range(0.75, 1.25) * lerpf(0.6, 1.5, _pw)
		_gust({"base": p - Vector3.UP * 0.3, "dir": Vector3.UP + f * 0.35 + Vector3(randf_range(-0.2, 0.2), 0.0, randf_range(-0.2, 0.2)), "len": h, "wid": h * 0.46, "open": 0.05, "over": 0.35, "rise": 0.1,
				"hold": 0.1, "fade": 0.42, "prio": 0, "p": {"w0": 0.72, "w1": 0.0, "curve": 0.7, "flow": 6.0, "jag": 0.6}})


## 光束扫过的地方留下一道烧红的印子（pos = 地上 / 墙上的点，n = 那个面的朝向）
func burn(pos: Vector3, n: Vector3) -> void:
	if not _on or _thin or (_last_burn != Vector3.INF and _last_burn.distance_to(pos) < (1.1 if not _aw else 1.8)):
		return
	_last_burn = pos
	var ax := _perp(n)
	var k := lerpf(1.6, 2.8, _pw) if _aw else 1.0
	_puff({"pos": pos + n * 0.1, "s0": 1.0 * k, "s1": 2.4 * k, "grow": 0.06, "hold": 0.35, "fade": 0.7, "soft": 1.5, "wave": 0.5, "basis": Basis(ax[0], ax[1], n), "c_in": Color(1.0, 0.7, 0.35), "pal": HEAT,
			"a": 0.85, "prio": -2})


## 松手 / 到时长 / 被打断：光束、寒气当场收掉（零碎的接着放完）
func stop() -> void:
	if not _on:
		return
	_on = false
	life = t + 4.0
	for b: Array in _beams:
		_let_go_g(b[0])
	for f: Array in _fan:
		_let_go(f[0])
	for q: Array in _sheets:
		_let_go(q[0])
	for h: Array in _halo + _rings + _pools:
		_let_go_g(h[0])
	if _heat and _aw and not _thin and _ab_t < 0.0 and _ok():
		_afterglow()
	if not _flare.is_empty():
		_let_go_g(_flare)
	for pr: Array in _parts:
		pr[1] = minf(float(pr[1]), t)


func _let_go(s: Dictionary) -> void:
	s["h"] = maxf(t - float(s["t0"]) - maxf(float(s["o"]), float(s["r"])), 0.0)


func _let_go_g(g: Dictionary) -> void:
	g["hold"] = maxf(t - float(g["t0"]) - maxf(float(g.get("grow", 0.1)), 0.01), 0.0)


# ---- 别人放的 ----

static var _rem: Array = []      # [节点, "heat" / "ray" / "breath", 最后的位置, 收了没有, 到几时（毫秒）忘掉, 谁放的（-1 = 不知道）, 是不是细的]

## 别人那边每 0.1 秒来一次：at = 眼睛 / 嘴，v = 到打中处的向量（寒气：朝向 × 距离），k = 几成力 / 离地多高；over = 收了。
## 消息会丢：丢了开头照样能从中间接上，丢了结尾半秒后自己收；收了之后迟到的不再开一道新的。
## who：谁放的。给了就按人认，挤在一起的几道光不会互相抢；不给照旧按同类、12 米内认。
## room：0 = 画全套；大于 0 = 全套的最多同时这么多道，满了新来的画细的；-1 = 画细的
static func remote_hold(what: String, at: Vector3, v: Vector3, k: float, over: bool, who := -1, room := 0) -> void:
	var now := Time.get_ticks_msec()
	var cur: Array = []
	var full := 0
	for i in range(_rem.size() - 1, -1, -1):
		var r: Array = _rem[i]
		# 按人认的那几道：断了消息自己收掉的也当没有，同一个人再放要重新开一道
		if now > int(r[4]) or (not bool(r[3]) and (not is_instance_valid(r[0]) or (int(r[5]) >= 0 and not bool((r[0] as Node).get("_on"))))):
			_rem.remove_at(i)
			continue
		if not bool(r[3]) and not bool(r[6]):
			full += 1
		if str(r[1]) == what and int(r[5]) == who and (who >= 0 or (r[2] as Vector3).distance_to(at) < 12.0):
			cur = r
	if over:
		if not cur.is_empty():
			if is_instance_valid(cur[0]):
				(cur[0] as Node).call("stop")
			cur[3] = true
			cur[4] = now + 160      # 迟到的包挡一下就行：对面松手马上又按（持续时间里断断续续地放）得接得上
		return
	if room == 0 and not cur.is_empty() and bool(cur[6]) and not bool(cur[3]):
		# 细的那道现在冲着本人来了：换成全套
		if is_instance_valid(cur[0]):
			(cur[0] as Node).call("stop")
		_rem.erase(cur)
		cur = []
	if cur.is_empty():
		var d := v.normalized()
		var thin := room < 0 or (room > 0 and full >= room)
		var n: Node3D = breath(at, d, v.length(), at.y - 1.45 - maxf(k, 0.0), true, thin) if what == "breath" else heat(at, d, what == "ray", v.length(), true, thin)
		if n == null:
			return
		if what != "breath":
			n.set("ground", at.y - 1.6)
		cur = [n, what, at, false, 0, who, thin]
		_rem.append(cur)
	elif bool(cur[3]):
		return
	cur[2] = at
	cur[4] = now + 1500
	if is_instance_valid(cur[0]):
		(cur[0] as Node).call("feed", at, v, k)


func feed(at: Vector3, v: Vector3, k: float) -> void:
	_feed = [at, v, k]
	_feed_t = t


func _auto_step(dt: float) -> void:
	if t - _feed_t > 0.5:
		stop()
		return
	var w := 1.0 - exp(-16.0 * dt)
	var e := _eye.lerp(_feed[0], w)
	var v: Vector3 = _feed[1]
	var d := _dir.slerp(v.normalized(), w).normalized() if _dir.dot(v.normalized()) > -0.99 else v.normalized()
	if _heat:
		var at := e + d * lerpf(_eye.distance_to(_hit_at), v.length(), w)
		aim(e, d, at, lerpf(_pw, float(_feed[2]), w))
		if v.length() < _len - 2.0:
			burn(at, Vector3.UP if d.y < -0.05 else -d)
	else:
		blow(e, d)


## 日冕射线扫过去之后，那一道上接连炸开的一处
static func eruption(pos: Vector3, size: float) -> void:
	var n := _new(pos, Vector3.FORWARD)
	if n != null:
		n.call("_erupt", pos, size)


func _erupt(p: Vector3, size: float) -> void:
	for i in (2 if Vfx.lite else 4):
		var a := randf() * TAU
		var out := fwd * cos(a) + _side * sin(a)
		var h := randf_range(6.0, 12.0) * size
		_gust({"base": p - Vector3.UP * 0.4, "dir": Vector3.UP + out * randf_range(0.05, 0.6), "len": h, "wid": h * 0.34, "open": 0.03, "over": 0.6, "rise": 0.07, "hold": 0.06, "fade": 0.28, "prio": 1,
				"p": {"w0": 0.7, "w1": 0.0, "curve": 0.7, "flow": 8.0, "jag": 0.5}})
	_puff({"pos": p + Vector3.UP * 0.6, "s0": 1.6 * size, "s1": 7.5 * size, "grow": 0.08, "hold": 0.03, "fade": 0.22, "soft": 1.8, "rays": 1.0, "star": 0.7, "a": 0.9, "prio": 2})
	_embers(p + Vector3.UP * 0.3, {"n": 26, "life": 0.8, "shot": true, "dir": Vector3.UP, "spread": 52.0, "v0": 7.0, "v1": 22.0, "g": -9.0, "size": 1.0})
	_embers(p, {"rock": true, "n": 8, "life": 0.9, "shot": true, "dir": Vector3.UP, "spread": 48.0, "v0": 7.0, "v1": 17.0, "g": -20.0, "size": 0.4})


# ---------- 极寒吐息 ----------

static func breath(mouth: Vector3, dir: Vector3, reach: float, floor_y: float, auto := false, thin := false) -> Node3D:
	var n := _new(mouth, dir, floor_y)
	if n != null:
		n.set("_thin", thin)
		n.call("_breath_begin", mouth, dir.normalized(), reach, auto)
	return n


func _breath_begin(m: Vector3, d: Vector3, reach: float, auto: bool) -> void:
	_on = true
	_auto = auto
	_eye = m
	_dir = d
	_len = reach
	life = HOLD
	var lite := Vfx.lite
	# 一束往外散开的寒气：外面几条丝一直淌着，里面的急流 blow() 里一道接一道地喷
	for i in (1 if _thin else 3 if lite else 6):
		var a := TAU * float(i) / (3.0 if lite else 6.0) + randf() * 0.5
		_fan.append([_silk({"base": m, "dir": d, "len": reach * randf_range(0.9, 1.1), "wid": 11.0, "t0": t + 0.02 * float(i), "open": 0.16, "rise": 0.22, "hold": HOLD, "fade": 0.4, "prio": 0, "pal": FROST,
				"p": {"base_w": 0.012, "spread": 0.8, "curve": 0.95, "flow": 5.5, "tip": 0.45, "alpha": 0.6, "white": 0.25}}), 0.0 if _thin else cos(a) * 0.17, 0.0 if _thin else sin(a) * 0.1])
	_halo.append([_glow({"pos": m + d * 0.3, "s0": 0.6, "s1": 2.0, "grow": 0.06, "hold": HOLD, "fade": 0.16, "soft": 2.4, "rays": 0.6, "pal": FROST, "a": 0.8, "prio": 3}), 0.0, 2.0])
	if _thin:
		_feed = [m, d * reach, 0.0]
		blow(m, d)
		return
	_snow.append(_embers(m + d * 0.6, {"n": 190, "life": 0.7, "dir": d, "spread": 15.0, "v0": 26.0, "v1": 50.0, "g": -1.0, "damp": 9.0, "r": 0.25, "size": 0.8, "pal": FROST, "until": HOLD}))
	_snow.append(_embers(m + d * 0.6, {"rock": true, "n": 40, "life": 0.75, "dir": d, "spread": 13.0, "v0": 24.0, "v1": 44.0, "g": -6.0, "r": 0.2, "size": 0.14, "c_rock": Color(0.82, 0.95, 1.0), "until": HOLD}))
	_ice = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _ice_mesh()
	mm.instance_count = 30 if lite else 64
	mm.visible_instance_count = 0
	_ice.multimesh = mm
	_ice.extra_cull_margin = reach * 2.0
	add_child(_ice)
	_feed = [m, d * reach, 0.0]
	blow(m, d)


## 技能脚本每帧给：嘴在哪、朝哪吹
func blow(m: Vector3, d: Vector3) -> void:
	if not _on:
		return
	_eye = m
	_dir = d
	_set_fwd(d)
	var lite := Vfx.lite
	var ax := _perp(d)
	var x: Vector3 = ax[0]
	var y: Vector3 = ax[1]
	for f: Array in _fan:
		var s: Dictionary = f[0]
		s["b"] = m
		s["d"] = (d + x * (float(f[1]) + 0.03 * sin(t * 5.0 + float(f[2]) * 40.0)) + y * float(f[2])).normalized()
	for h: Array in _halo:
		(h[0] as Dictionary)["pos"] = m + d * 0.3
	for ps: Variant in _snow:
		if is_instance_valid(ps):
			(ps as CPUParticles3D).global_position = m + d * 0.6
			(ps as CPUParticles3D).direction = d
	if _thin:
		return
	if t >= _jet_t:
		_jet_t = t + (0.1 if lite else 0.045)
		var a := randf() * TAU
		var out := (x * cos(a) + y * sin(a) * 0.6) * randf_range(0.0, 0.3)
		_gust({"base": m, "dir": d + out, "len": _len * randf_range(0.7, 1.05), "wid": 3.0, "open": 0.05, "rise": 0.14, "hold": 0.1, "fade": 0.22, "prio": 1, "pal": FROST,
				"p": {"w0": 0.03, "w1": 0.85, "curve": 1.0, "flow": 13.0, "jag": 0.6, "tip": 0.6, "alpha": 0.75}})
	if t >= _pulse_t:
		_pulse_t = t + (0.3 if lite else 0.17)
		_puff({"sh": "arc", "pos": m + d * 0.8, "vel": d * 46.0, "s0": 0.6, "s1": 13.0, "grow": 0.42, "hold": 0.0, "fade": 0.1, "basis": Basis(x, y, d), "pal": FROST, "a": 0.55,
				"prio": 2, "p": {"arc": 1.0, "radius": 0.9, "thick": 0.05}})
	# 地上结霜，冰棱顺着吹到的地方一路拱出来
	while t >= _ice_t:
		_ice_t = maxf(_ice_t, t - 0.1) + (0.07 if lite else 0.028)
		var s2 := _len * sqrt(randf_range(0.02, 1.0))
		var yaw := randf_range(-0.36, 0.36)
		var o := d.rotated(Vector3.UP, yaw)
		var p := m + o * s2
		var g := float(floor_fn.call(p)) if floor_fn.is_valid() else ground
		if p.y - g > 1.0 + s2 * 0.4 or p.y - g < -2.5:
			continue
		var of := fwd.rotated(Vector3.UP, yaw)
		_ice_add(Vector3(p.x, g, p.z), (Vector3.UP + of * randf_range(0.25, 0.7) + _side * randf_range(-0.25, 0.25)).normalized(), randf_range(0.7, 1.5) + 1.5 * s2 / _len)
	var mid := m + d * _len * 0.5
	var mg := float(floor_fn.call(mid)) if floor_fn.is_valid() else ground
	if mid.y - mg < 1.0 + _len * 0.2 and (t - _frost_t > 1.1 or _frost_at.distance_to(mid) > 6.0) and t - _frost_t > 0.15:
		_frost_t = t
		_frost_at = mid
		_scar(Vector3(mid.x, mg + 0.1, mid.z), _len * 0.5, {"pal": FROST, "glow": 0.45, "grow": 0.4, "hold": 0.9, "fade": 0.7, "a": 0.65})


func _ice_add(p: Vector3, up: Vector3, h: float) -> void:
	var n := _ice.multimesh.instance_count
	var e: Array = [p, up, h, t, false]
	if _ice_x.size() < n:
		_ice_x.append(e)
	else:
		_ice_x[_ice_i] = e
		_ice_i = (_ice_i + 1) % n


## 一根冰棱：五棱的尖锥，通透的淡蓝
static func _ice_mesh() -> CylinderMesh:
	if _cone == null:
		var m := ShaderMaterial.new()
		m.shader = ICE_SH
		_cone = CylinderMesh.new()
		_cone.top_radius = 0.0
		_cone.bottom_radius = 0.2
		_cone.height = 1.0
		_cone.radial_segments = 5
		_cone.rings = 1
		_cone.material = m
	return _cone


func _ice_step() -> void:
	var live := false
	var ab := 1.0 - clampf((t - _ab_t) / 0.2, 0.0, 1.0) if _ab_t >= 0.0 else 1.0
	_ice.multimesh.visible_instance_count = _ice_x.size()
	for i in _ice_x.size():
		var e: Array = _ice_x[i]
		var u := t - float(e[3])
		var k := (1.0 - pow(1.0 - clampf(u / 0.12, 0.0, 1.0), 3.0)) * (1.0 - clampf((u - ICE_T) / 0.14, 0.0, 1.0)) * ab
		if u < ICE_T + 0.14:
			live = true
		if u >= ICE_T and not bool(e[4]):
			e[4] = true
			if i % 5 == 0 and _ok():
				_embers((e[0] as Vector3) + Vector3.UP * 0.6, {"rock": true, "n": 7, "life": 0.6, "shot": true, "dir": Vector3.UP, "spread": 60.0, "v0": 2.0, "v1": 7.0, "g": -16.0,
						"size": 0.16, "c_rock": Color(0.8, 0.94, 1.0)})
				if i % 10 == 0:
					Sfx.play("ice_shatter", -12.0, 1.1)
		var h := float(e[2]) * maxf(k, 0.001)
		var up: Vector3 = e[1]
		var ax := _perp(up)
		var w := maxf(k, 0.001) * (0.8 + 0.3 * float(e[2]))
		_ice.multimesh.set_instance_transform(i, Transform3D(Basis((ax[0] as Vector3) * w, up * h, (ax[1] as Vector3) * w), (e[0] as Vector3) + up * (h * 0.5 - 0.1)))
	if not _on and (not live or ab <= 0.0):
		_ice.queue_free()
		_ice = null


# ---------- 雷霆拍掌 ----------

## p = 两掌合上的地方，g = 脚下的地面，low = 离地近（地会裂）
static func clap(p: Vector3, dir: Vector3, g: Vector3, low: bool) -> void:
	var n := _new(p, dir, g.y)
	if n != null:
		n.call("_clap", p, g, low)


func _clap(p: Vector3, g: Vector3, low: bool) -> void:
	var lite := Vfx.lite
	var flat := Basis(fwd, _side, Vector3.UP)
	# 掌心一点星，一层层空气被拍出去：立着的、斜着的、平着的环
	_puff({"pos": p, "s0": 2.0, "s1": 11.0, "grow": 0.07, "hold": 0.04, "fade": 0.2, "star": 1.0, "soft": 6.0, "prio": 4})
	_puff({"pos": p, "s0": 1.5, "s1": 8.0, "grow": 0.1, "hold": 0.0, "fade": 0.18, "soft": 1.7, "rays": 1.0, "a": 0.75, "prio": 2})
	for i in 3:
		var tilt := [0.0, 0.5, -0.5][i] as float
		var b := Basis(fwd.rotated(_side, tilt), _side, Vector3.UP.rotated(_side, tilt))
		_puff({"sh": "arc", "pos": p - Vector3.UP * 0.3, "s0": 1.5, "s1": 21.0 - 3.0 * float(i), "t0": t + 0.04 * float(i), "grow": 0.3, "hold": 0.0, "fade": 0.2, "basis": b, "pal": AIR if i > 0 else SUN, "a": 0.95,
				"prio": 2, "p": {"arc": 1.0, "radius": 0.9, "thick": 0.06}})
	_puff({"sh": "arc", "pos": p, "s0": 1.0, "s1": 15.0, "grow": 0.26, "hold": 0.0, "fade": 0.18, "a": 0.8, "prio": 2, "pal": AIR, "p": {"arc": 1.0, "radius": 0.88, "thick": 0.05}})
	var ns := 9 if lite else 18
	var cam := Vfx.root.get_viewport().get_camera_3d()
	var to_cam := (cam.global_position - p) if cam != null else Vector3.ZERO
	to_cam.y = 0.0
	for i in ns:
		var a := TAU * (float(i) + randf() * 0.6) / float(ns)
		var out := fwd * cos(a) + _side * sin(a)
		if to_cam.length() < 14.0 and out.dot(to_cam.normalized()) > 0.3:
			continue      # 朝着镜头来的那几根会糊住整个画面
		var ln := randf_range(3.6, 6.6)
		_gust({"base": (g if low else p - Vector3.UP) + out * randf_range(0.8, 2.2), "dir": out + Vector3.UP * randf_range(0.15, 0.8), "len": ln, "wid": ln * 0.2, "t0": t + randf() * 0.05, "open": 0.03, "over": 0.6, "rise": 0.07,
				"hold": 0.05, "fade": 0.24, "prio": 1, "p": {"w0": 0.75, "w1": 0.0, "curve": 0.75, "flow": 9.0, "jag": 0.5}})
	_embers(p, {"n": 110, "life": 0.7, "shot": true, "dir": Vector3.UP, "spread": 88.0, "v0": 10.0, "v1": 30.0, "g": -7.0, "size": 1.0})
	Vfx.space_ring(p, 9.0, SUN["out"], 0.5, 0.1)
	if low:
		_scar(g + Vector3.UP * 0.1, 9.0, {"grow": 0.35, "hold": 0.45, "fade": 0.8, "glow": 0.8})
		_puff({"sh": "arc", "pos": g + Vector3.UP * 0.35, "s0": 3.0, "s1": 30.0, "grow": 0.36, "hold": 0.0, "fade": 0.2, "basis": flat, "a": 0.9, "prio": 2, "p": {"arc": 1.0, "radius": 0.92, "thick": 0.05}})
		_embers(g, {"rock": true, "n": 26, "life": 1.1, "shot": true, "dir": Vector3.UP, "spread": 42.0, "v0": 9.0, "v1": 24.0, "g": -22.0, "r": 3.6, "size": 0.45})
		Vfx.dust(g, 10 if lite else 18, 10.0, 1.8)


# ---------- 音爆冲撞 ----------

## from 起点，dir 方向，dist 冲多远，sec 冲多久
static func boom(from: Vector3, dir: Vector3, dist: float, sec: float) -> void:
	var n := _new(from, dir)
	if n != null:
		n.call("_boom", from, dir.normalized(), dist, sec)


func _boom(c: Vector3, d: Vector3, dist: float, sec: float) -> void:
	var ax := _perp(d)
	var bs := Basis(ax[0], ax[1], d)
	# 破空：起步一圈大的，沿途每隔几米一圈，离起点越远越大
	var n := maxi(int(dist / 4.5), 2)
	for i in n:
		var f := float(i) / float(n)
		_puff({"sh": "arc", "pos": c + d * dist * f, "s0": 0.8, "s1": 5.5 + 4.0 * f, "t0": t + sec * f, "grow": 0.22, "hold": 0.0, "fade": 0.22, "basis": bs, "pal": AIR, "a": 0.9, "prio": 2,
				"p": {"arc": 1.0, "radius": 0.88, "thick": 0.07}})
	# 身后拖着的一道金红的光
	_gust({"base": c - d * 1.0, "dir": d, "len": dist + 1.5, "wid": 5.5, "open": 0.04, "rise": sec, "hold": 0.1, "fade": 0.34, "prio": 0, "p": {"w0": 0.04, "w1": 0.7, "curve": 1.2, "flow": 14.0, "jag": 0.5, "sway": 0.0, "tip": 0.95}})
	_gust({"base": c - d * 1.0, "dir": d, "len": dist + 1.0, "wid": 1.8, "open": 0.04, "rise": sec, "hold": 0.04, "fade": 0.24, "prio": 1, "p": {"w0": 0.05, "w1": 0.7, "curve": 1.2, "flow": 18.0, "jag": 0.2, "white": 0.7, "sway": 0.0, "tip": 0.96}})
	for i in (2 if Vfx.lite else 4):
		var a := TAU * float(i) / 4.0 + randf()
		var out := (ax[0] as Vector3) * cos(a) + (ax[1] as Vector3) * sin(a)
		_thread({"base": c + d * dist, "dir": -d + out * 0.16, "len": dist * 0.9, "wid": 5.0, "t0": t + sec, "open": 0.08, "rise": 0.1, "hold": 0.08, "fade": 0.4, "prio": -1,
				"p": {"base_w": 0.04, "spread": 0.7, "curve": 0.8, "flow": 4.0, "tip": 0.4, "alpha": 0.8}})
	_puff({"pos": c, "s0": 1.5, "s1": 8.0, "grow": 0.07, "hold": 0.02, "fade": 0.18, "star": 1.0, "soft": 6.0, "prio": 3})
	Vfx.space_ring(c, 5.0, SUN["out"], 0.4, 0.1)
	_cue(t + sec, func() -> void: _punch(c + d * dist, d, 2.5, SUN))


# ---------- 觉醒起手 ----------

## 阳光落到身上：只有几线细光和空间波动（负责人定的：觉醒不要聚气的大团）
static func sun_up(c: Vector3, dir: Vector3) -> void:
	var n := _new(c, dir)
	if n != null:
		n.call("_sun_up", c)


func _sun_up(c: Vector3) -> void:
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.4
		var out := (fwd * cos(a) + _side * sin(a)) * 9.0
		_puff({"beam_a": c, "beam_b": c + Vector3.UP * 46.0 + out, "wid": 0.9, "t0": t + 0.05 * float(i), "grow": 0.16, "hold": 0.2, "fade": 0.35, "c_in": Color(1.0, 0.95, 0.8), "a": 0.6, "prio": 0})
	_puff({"pos": c + Vector3.UP * 0.2, "s0": 1.0, "s1": 8.0, "t0": t + 0.26, "grow": 0.07, "hold": 0.05, "fade": 0.25, "star": 1.0, "soft": 7.0, "prio": 3})
	_cue(t + 0.28, func() -> void:
		Vfx.space_ring(c, 4.0, SUN["out"], 0.45, 0.12)
		Vfx.space_ring(c, 8.0, SUN["out"], 0.7, 0.08))


# ---------- 走钟 ----------

func _step(dt: float) -> void:
	if _on and _auto:
		_auto_step(dt)
	if _ice != null:
		_ice_step()
	if not _whips.is_empty():
		_whips_tick()
	_dusk_tick(dt)


func abort() -> void:
	stop()
	super.abort()


func _idle() -> bool:
	return _ice == null and not _on and _dim == null and not _whips_live()


static func warm_nodes() -> Array:
	var mi := MeshInstance3D.new()
	mi.mesh = _ice_mesh()
	var out: Array = [mi]
	for q: Array in [[RAY_SH, _quad()], [WHIP_SH, _strip_mesh()]]:
		var r := MeshInstance3D.new()
		r.mesh = q[1]
		r.material_override = _nv_mat(q[0], RAY_GOLD)
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(r)
	return out
