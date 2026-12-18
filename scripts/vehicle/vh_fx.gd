extends Node3D
## VH-01 载具 · 一辆车的特效：轮胎烟、胎痕、氮气火焰、尾灯光带、火星、回火、风丝、碎片、落地的尘、水花。
## 粒子一个池、胎痕一个池、光带和火焰各几件固定的节点；粒子出生时写一次实例数据，之后全在着色器里算。手机 / 网页档池子减半、少放细碎。
## 挂在关卡下（世界坐标），tick() 每帧由 vh_ctl 叫。故意不写 class_name。
## 2026-12-17 VS-01 负责人「氮气推头、车后音爆 + 空气波动按氮气档分层、氮气 / 夜里尾灯拖尾更细腻、高品质车特效要有差异」：
##   · 火焰每个喷口两层（外焰细丝 + 焰芯马赫菱，vh_flame.gdshader），黄氮档越高菱越多、越长
##   · boom()：音爆分四层 —— L0 蓝氮起火 / L1~L3 黄氮一二三档：激波云（vh_boom.gdshader 锥壳）、一到三圈错开的气浪环、
##     屏幕空间扭曲（Vfx.warp_*，主场景后期那一层；手机档只在这零点几秒开）、二档起贴地扬尘、火星；档越高越大越浓
##   · 尾灯光带 32 节、亮芯 + 柔光晕，夜里更亮更开（vh_ribbon.gdshader）
##   · style(q)：按品质（vh_own：0 史诗 1 传说 2 神话 3 至臻）加料 —— 传说起火焰外圈一层签名色、喷口多一股火星；
##     神话起尾灯拖尾沿路落细碎星点；至臻签名色流转、光带和激波云带虹彩、音爆多一圈、氮气时车尾撒金粉

const NZ := preload("res://assets/nova_fx/nv_noise_a.png")
const SH_PART := preload("res://shaders/vehicle/vh_part.gdshader")
const SH_FLAME := preload("res://shaders/vehicle/vh_flame.gdshader")
const SH_RIBBON := preload("res://shaders/vehicle/vh_ribbon.gdshader")
const SH_MARK := preload("res://shaders/vehicle/vh_mark.gdshader")
const SH_RING := preload("res://shaders/vehicle/vh_ring.gdshader")
const SH_BEAM := preload("res://shaders/vehicle/vh_beam.gdshader")
const SH_BOOM := preload("res://shaders/vehicle/vh_boom.gdshader")
const SMOKE := 0
const SPARK := 1
const GLOW := 2
const WIND := 3
const CHIP := 4
const POP := 5
const DROP := 6
const FAR := Transform3D(Basis.IDENTITY, Vector3(0.0, -9999.0, 0.0))
const RN := 32                 # 光带几节（和 vh_ribbon.gdshader 的 N 一样）
const BLUE := Color(0.25, 0.75, 1.0)
const GOLD := Color(1.0, 0.74, 0.20)

var lite := false
var amb := 1.0                 # 白天 1、夜里暗
var night := 0.0
var petals := false            # 这张图地上有落花：车后卷起来
var now := 0.0
var _rng := RandomNumberGenerator.new()
var _pm: ShaderMaterial
var _mm: MultiMesh
var _cap := 420
var _head := 0
var _last_born := -99.0
var _pmi: MultiMeshInstance3D
var _mk: MultiMesh
var _mk_mat: ShaderMaterial
var _mk_cap := 420
var _mk_head := 0
var _mk_last: Array = [null, null, null, null]      # 每个轮子上一节的末端
var _mk_born := -99.0
var _mki: MultiMeshInstance3D
var _flames: Array = []        # [节点, 材质]：0 1 外焰，2 3 焰芯
var _fk := 0.0
var _gold := 0.0
var _ribs: Array = []          # [节点, 材质, PackedVector4Array, 往后攒的距离]
var _rings: Array = []         # 气浪环池：[节点, 材质, 已过时间, 晚几秒出来, 寿命, 起始大小, 结束大小]
var _boom: MeshInstance3D      # 激波云
var _boom_m: ShaderMaterial
var _boom_t := 9.0
var _boom_l := 0.5
var _boom_xf := Transform3D.IDENTITY      # 相对车身
var _warp_t := 0.0             # 空气扭曲还撑多久
var _warp_l := 0.2
var _warp_k := 0.0
var q := 0                     # 品质（style()）
var _sig := Color(1, 1, 1)
var _sig_k := 0.0
var _glint_acc := 0.0
var _dust_acc := 0.0
var _beam: Array = []
var _beam_m: ShaderMaterial
var _acc_s := 0.0
var _acc_w := 0.0
var _acc_p := 0.0
var _glow_t := 0.0
var _rise := 0.0


func build(is_lite: bool) -> void:
	lite = is_lite
	top_level = true
	name = "VhFx"
	_cap = 200 if lite else 520
	_mk_cap = 200 if lite else 560
	_pm = _mat(SH_PART)
	_pm.render_priority = 3
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	_mm = _pool(q, _cap)
	_pmi = _inst(_mm, _pm)
	_mk_mat = _mat(SH_MARK)
	var pl := PlaneMesh.new()
	pl.size = Vector2(1.0, 1.0)
	_mk = _pool(pl, _mk_cap)
	_mki = _inst(_mk, _mk_mat)
	var cone := _cone(10 if lite else 16, 6 if lite else 9)
	for i in 4:      # 0 1 外焰、2 3 焰芯
		var m := _mat(SH_FLAME)
		m.set_shader_parameter("seed", 0.37 * float(i % 2))
		m.set_shader_parameter("layer", 0.0 if i < 2 else 1.0)
		m.render_priority = 4
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4.0
		mi.visible = false
		add_child(mi)
		_flames.append([mi, m])
	var strip := _strip()
	for i in 2:
		var m := _mat(SH_RIBBON)
		m.render_priority = 2
		var mi := MeshInstance3D.new()
		mi.mesh = strip
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
		mi.visible = false
		add_child(mi)
		var pts := PackedVector4Array()
		pts.resize(RN)
		_ribs.append([mi, m, pts, 0.0])
	for i in 3:
		var rm := _mat(SH_RING)
		rm.render_priority = 4
		var ri := MeshInstance3D.new()
		ri.mesh = q
		ri.material_override = rm
		ri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ri.visible = false
		add_child(ri)
		_rings.append([ri, rm, 9.0, 0.0, 0.42, 1.0, 1.0])
	_boom_m = _mat(SH_BOOM)
	_boom_m.render_priority = 3
	_boom = MeshInstance3D.new()
	_boom.mesh = _cone(14 if lite else 22, 6)
	_boom.material_override = _boom_m
	_boom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boom.extra_cull_margin = 6.0
	_boom.visible = false
	add_child(_boom)
	# 夜里车头前面的光（和街上的车同一张片）
	_beam_m = ShaderMaterial.new()
	_beam_m.shader = SH_BEAM
	var bq := PlaneMesh.new()
	bq.size = Vector2(22.0, 48.0)
	bq.center_offset = Vector3(0, 0.14, 24.0)
	bq.subdivide_depth = 7
	var bm := MeshInstance3D.new()
	bm.mesh = bq
	bm.material_override = _beam_m
	bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bm.visible = false
	add_child(bm)
	_beam = [bm]


func _mat(sh: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	if sh != SH_RIBBON:
		m.set_shader_parameter("nz", NZ)
	return m


func _pool(mesh: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, FAR)
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
	return mm


func _inst(mm: MultiMesh, m: Material) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	mi.visible = false
	add_child(mi)
	return mi


## 锥筒：沿 −z、长 1、半径 1；UV.x 绕一圈、UV.y 从口到尖
func _cone(seg: int, rows: int) -> ArrayMesh:
	var P := PackedVector3Array()
	var N := PackedVector3Array()
	var U := PackedVector2Array()
	var I := PackedInt32Array()
	for j in rows + 1:
		for i in seg + 1:
			var a := float(i) / float(seg) * TAU
			P.append(Vector3(cos(a), sin(a), -float(j) / float(rows)))
			N.append(Vector3(cos(a), sin(a), 0.0))
			U.append(Vector2(float(i) / float(seg), float(j) / float(rows)))
	for j in rows:
		for i in seg:
			var o := j * (seg + 1) + i
			I.append_array(PackedInt32Array([o, o + 1, o + seg + 1, o + 1, o + seg + 2, o + seg + 1]))
	var a2: Array = []
	a2.resize(Mesh.ARRAY_MAX)
	a2[Mesh.ARRAY_VERTEX] = P
	a2[Mesh.ARRAY_NORMAL] = N
	a2[Mesh.ARRAY_TEX_UV] = U
	a2[Mesh.ARRAY_INDEX] = I
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
	return m


func _strip() -> ArrayMesh:
	var P := PackedVector3Array()
	var U := PackedVector2Array()
	var I := PackedInt32Array()
	for i in RN:
		for s in 2:
			P.append(Vector3(float(s), 0.0, float(i)))
			U.append(Vector2(float(i), float(s)))
	for i in RN - 1:
		I.append_array(PackedInt32Array([i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2]))
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = P
	a[Mesh.ARRAY_TEX_UV] = U
	a[Mesh.ARRAY_INDEX] = I
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


# ====================================================================
# 生粒子
# ====================================================================

func emit(type: int, p: Vector3, v: Vector3, life: float, s0: float, s1: float, tint: Color, drag := 0.0, acc := 0.0, stretch := 0.0, ground := 0.0) -> void:
	_mm.set_instance_transform(_head, Transform3D(Basis(v, Vector3(s0, s1, drag), Vector3(acc, stretch, now)), p))
	_mm.set_instance_color(_head, tint)
	_mm.set_instance_custom_data(_head, Color(life, float(type), _rng.randf(), ground - p.y))
	_head = (_head + 1) % _cap
	_last_born = maxf(_last_born, now + life)


func _r(a := 1.0) -> Vector3:
	return Vector3(_rng.randf_range(-a, a), _rng.randf_range(-a, a), _rng.randf_range(-a, a))


func smoke(p: Vector3, v: Vector3, s0: float, s1: float, life: float, tint := Color(1, 1, 1, 0.75), ground := 0.0) -> void:
	emit(SMOKE, p, v, life, s0, s1, tint, 1.6, 0.8, 0.0, ground)


func sparks(p: Vector3, dir: Vector3, n: int, speed: float, tint := Color(1.0, 0.62, 0.18), ground := 0.0) -> void:
	for i in (n + 1) / 2 if lite else n:
		var v := (dir + _r(0.55)).normalized() * speed * _rng.randf_range(0.4, 1.2) + Vector3(0, _rng.randf_range(0.5, 3.5), 0)
		emit(SPARK, p + _r(0.12), v, _rng.randf_range(0.25, 0.6), 0.055, 0.02, tint, 0.6, -18.0, 1.0, ground)


func chips(p: Vector3, dir: Vector3, n: int, speed: float, cols: Array, size := 0.16, ground := 0.0) -> void:
	for i in (n + 1) / 2 if lite else n:
		var v := (dir + _r(0.8)).normalized() * speed * _rng.randf_range(0.3, 1.1) + Vector3(0, _rng.randf_range(2.0, 6.0), 0)
		var c: Color = cols[_rng.randi() % cols.size()]
		emit(CHIP, p + _r(0.3), v, _rng.randf_range(0.7, 1.3), size * _rng.randf_range(0.6, 1.4), size * 0.8, c, 0.5, -15.0, 0.0, ground)


func glow(p: Vector3, r: float, life: float, col: Color) -> void:
	emit(GLOW, p, Vector3.ZERO, life, r * 0.7, r, col)


## 回火：喷口噗的一下
func pop(p: Vector3, back: Vector3, big := false) -> void:
	for i in 3 if big else 2:
		emit(POP, p + back * 0.15 * float(i), back * (2.5 + 2.0 * i), 0.13 + 0.04 * float(i), 0.22, 0.5 if big else 0.36, Color(1.0, 0.45, 0.08), 3.0)
	glow(p + back * 0.2, 1.5 if big else 1.0, 0.12, Color(1.0, 0.5, 0.15, 0.6))


## 落地一圈尘
func land(p: Vector3, hit: float) -> void:
	var n := clampi(int(hit * 1.6), 5, 18)
	for i in n:
		var a := TAU * (float(i) + _rng.randf() * 0.6) / float(n)
		var d := Vector3(cos(a), 0.0, sin(a))
		smoke(p + d * 1.2 + Vector3(0, 0.2, 0), d * _rng.randf_range(3.0, 7.0), 0.6, 2.2, _rng.randf_range(0.5, 0.9), Color(0.93, 0.91, 0.88, 0.55), p.y)
	if hit > 7.0:
		sparks(p + Vector3(0, 0.15, 0), Vector3.UP * 0.2, 10, 7.0, Color(1.0, 0.65, 0.2), p.y)


## 黄氮点火（tier 1~3）
func burst(tail: Transform3D, tier: int, body: Transform3D = Transform3D.IDENTITY, box := Vector3(0.9, 0.6, 2.0)) -> void:
	boom(tail, clampi(tier, 1, 3), true, body, box)


## 品质加料（vh_ctl._build 换车时叫）：0 史诗 1 传说 2 神话 3 至臻
func style(quality: int) -> void:
	q = clampi(quality, 0, 3)
	_sig_k = [0.0, 0.35, 0.55, 0.70][q]
	_sig = [Color(1, 1, 1), Color(0.72, 0.45, 1.0), Color(1.0, 0.32, 0.72), Color(0.85, 0.95, 1.0)][q]
	for e: Array in _ribs:
		(e[1] as ShaderMaterial).set_shader_parameter("prism", 1.0 if q >= 3 else 0.0)
	_boom_m.set_shader_parameter("prism", 1.0 if q >= 3 else 0.0)


## 音爆 + 空气波动（2026-12-17 VS-01），按档分层：L0 = 蓝氮起火，L1~L3 = 黄氮一二三档。
## tail = 喷口那一点（朝向 = 车身）；body = 车身；box = 车半宽 / 高 / 半长（vh_tune 的 box）
func boom(tail: Transform3D, lv: int, gold: bool, body: Transform3D = Transform3D.IDENTITY, box := Vector3(0.9, 0.6, 2.0)) -> void:
	var L := clampi(lv, 0, 3)
	var back := -tail.basis.z
	var gc := GOLD if gold else BLUE
	# 激波云：罩在车尾，往后张开
	_boom_t = 0.0
	_boom_l = 0.42 + 0.08 * float(L)
	var rr := box.x * (1.35 + 0.22 * float(L))
	var ln := box.z * 1.4 + 1.2 + 0.9 * float(L)
	var bt := body if body != Transform3D.IDENTITY else tail
	_boom_xf = bt.affine_inverse() * Transform3D(tail.basis * Basis.from_scale(Vector3(rr, rr * 0.82, ln)), tail.origin + tail.basis.z * (box.z * 0.9) + tail.basis.y * 0.15)
	_boom_m.set_shader_parameter("k", [0.45, 0.70, 0.92, 1.15][L])
	_boom_m.set_shader_parameter("col", Vector3(1.0, 0.92, 0.80) if gold else Vector3(0.78, 0.90, 1.0))
	_boom.set_meta("body", bt)
	# 气浪环：一到三圈，错开一点出来，一圈比一圈大
	var n := mini([1, 1, 2, 3][L] + (1 if q >= 3 else 0), 3)
	for i in n:
		var e: Array = _rings[i]
		e[2] = 0.0
		e[3] = 0.065 * float(i)
		e[4] = 0.40 + 0.05 * float(L) + 0.04 * float(i)
		e[5] = 1.2 + 0.3 * float(L)
		e[6] = (3.0 + 1.1 * float(L)) * (1.0 + 0.28 * float(i))
		var ri: MeshInstance3D = e[0]
		ri.global_transform = Transform3D(tail.basis, tail.origin + back * (0.4 * float(i)))
		(e[1] as ShaderMaterial).set_shader_parameter("col", Vector3(gc.r, gc.g, gc.b).lerp(Vector3(1, 1, 1), 0.25 * float(i)))
	# 空气扭曲：屏幕上以车尾为心荡一下（档越高越重、撑得越久）
	_warp_l = 0.14 + 0.06 * float(L)
	_warp_t = _warp_l
	_warp_k = [0.006, 0.010, 0.015, 0.022][L]
	Vfx.warp_pos = tail.origin
	# 光、火星、烟
	glow(tail.origin, 2.2 + 0.8 * float(L), 0.18 + 0.03 * float(L), Color(gc.r, gc.g, gc.b, 0.55 + 0.08 * float(L)))
	sparks(tail.origin, back, 4 + 5 * L + (4 if q >= 1 else 0), 11.0 + 2.0 * float(L), gc, tail.origin.y - 0.5)
	if L >= 1:
		for i in (2 + 2 * L) if lite else (4 + 3 * L):
			smoke(tail.origin + _r(0.3) - Vector3(0, 0.15, 0), back * _rng.randf_range(2.0, 7.0) + _r(1.2), 0.5, 1.6 + 0.3 * float(L), 0.55, Color(1, 1, 1, 0.42), tail.origin.y - 0.45)
	# 二档起：车尾贴地一圈扬尘往外推
	if L >= 2:
		var g := tail.origin - tail.basis.y * 0.45
		var m := (6 + 4 * (L - 2)) if lite else (10 + 6 * (L - 2))
		for i in m:
			var a := TAU * (float(i) + _rng.randf() * 0.5) / float(m)
			var d := Vector3(cos(a), 0.0, sin(a))
			smoke(g + d * 0.6, d * _rng.randf_range(5.0, 9.0) + back * 2.0 + Vector3(0, 0.4, 0), 0.45, 1.8 + 0.4 * float(L - 2), _rng.randf_range(0.45, 0.7), Color(0.95, 0.93, 0.90, 0.45), g.y)


func splash(p: Vector3, v: Vector3, k: float) -> void:
	for i in 3 if lite else 6:
		emit(DROP, p + _r(0.5), v * 0.25 + Vector3(_rng.randf_range(-3, 3), _rng.randf_range(2.0, 6.0) * k, _rng.randf_range(-3, 3)), 0.6, 0.10, 0.22, Color.WHITE, 0.3, -14.0)
	smoke(p + Vector3(0, 0.2, 0), v * 0.2 + Vector3(0, 1.5 * k, 0), 0.5, 1.8, 0.5, Color(0.92, 0.97, 1.0, 0.5), p.y)


# ====================================================================
# 每帧
# ====================================================================

## car = vh_car、s = vh_sim、on = 有人开着
func tick(dt: float, car: Node3D, s: RefCounted, on: bool) -> void:
	now += dt
	var def: Dictionary = car.get("def")
	var body: Node3D = car.get("body")
	var xf := body.global_transform
	var gx: Transform3D = (car.get("chassis") as Node3D).global_transform
	var v: float = s.call("speed")
	var vel: Vector3 = s.get("vel")
	var slip: float = s.get("slip")
	var grounded: bool = s.get("grounded")
	var drift: bool = s.get("drift")
	var boost_t: float = s.get("boost_t")
	var boosting: bool = s.get("boosting")
	var fwd := gx.basis.z
	# ---- 轮胎烟
	if grounded and slip > 0.18 and v > 2.0:
		_rise = minf(_rise + dt * 1.6, 1.0)
		_acc_s += dt * (16.0 if lite else 44.0) * clampf(slip, 0.3, 1.0)
		var wh: PackedFloat32Array = s.get("wheel_h")
		while _acc_s > 1.0:
			_acc_s -= 1.0
			var i := 2 + _rng.randi() % 2
			if not drift and float(s.get("wheelspin")) < 0.2 and _rng.randf() < 0.4:
				i -= 2      # 急刹四个轮子都冒
			var at: Vector3 = def["wr"] if i > 1 else def["wf"]
			var p := gx * Vector3(at.x * (1.0 if i % 2 == 0 else -1.0), 0.18, at.z - 0.35)
			p -= vel * dt * _rng.randf()      # 一帧里走了一大截：沿路撒开，不是一坨一坨
			var k := clampf(v / 30.0, 0.25, 1.0) * _rise
			smoke(p + _r(0.12), vel * 0.16 + _r(0.7) + Vector3(0, _rng.randf_range(0.5, 1.3), 0), 0.50 + 0.35 * k, 1.7 + 2.3 * k * slip, _rng.randf_range(0.65, 1.15) + 0.35 * k,
				Color(1, 1, 1, clampf(0.42 + 0.42 * slip, 0.0, 0.85)), wh[i])
	else:
		_rise = maxf(_rise - dt * 2.0, 0.0)
	_marks(car, s, gx, v, slip, grounded)
	# ---- 氮气火焰
	var burn := 0.0
	if boost_t > 0.0:
		burn = 1.0 + 0.18 * float(s.get("boost_tier"))
	elif boosting:
		burn = 0.82
	_fk = lerpf(_fk, burn, 1.0 - exp(-(18.0 if burn > _fk else 9.0) * dt))
	_gold = 1.0 if boost_t > 0.0 else lerpf(_gold, 0.0, 1.0 - exp(-9.0 * dt))      # 黄的一点火当帧就是金的，退回蓝色才过渡
	var ex: Vector3 = def["exh"]
	var fr: float = def.get("exr", 0.13)
	var tier := float(s.get("boost_tier")) if boost_t > 0.0 else 0.0
	var sig := _sig
	if q >= 3:      # 至臻：签名色在冷白 / 淡紫 / 淡金之间慢慢流转
		sig = Color.from_hsv(fmod(now * 0.12, 1.0), 0.35, 1.0)
	for i in 4:
		var f: MeshInstance3D = _flames[i][0]
		f.visible = _fk > 0.03
		if f.visible:
			var sd := 1.0 if i % 2 == 0 else -1.0
			var core := i >= 2
			var ln := (2.8 + 0.8 * _gold + 0.35 * tier) * (1.12 if core else 1.0)
			var wr := fr * (0.42 if core else 1.15)
			f.global_transform = xf * Transform3D(Basis(Vector3.RIGHT, float(def.get("exd", 0.0))) * Basis.from_scale(Vector3(wr, wr, ln)), Vector3(ex.x * sd, ex.y, ex.z))
			var m: ShaderMaterial = _flames[i][1]
			m.set_shader_parameter("t", now)
			m.set_shader_parameter("power", _fk)
			m.set_shader_parameter("gold", _gold)
			m.set_shader_parameter("tier", tier)
			if not core:
				m.set_shader_parameter("sig", Vector3(sig.r, sig.g, sig.b))
				m.set_shader_parameter("sig_k", _sig_k * _fk)
	if _fk > 0.3:
		_glow_t -= dt
		if _glow_t <= 0.0:
			_glow_t = 0.05
			var gc := BLUE.lerp(GOLD, _gold)
			glow(xf * Vector3(0.0, ex.y, ex.z - 0.35) + vel * 0.03, 1.5 * _fk, 0.10, Color(gc.r, gc.g, gc.b, 0.50))
			if _rng.randf() < (0.5 if q < 1 else 0.85):
				emit(SPARK, xf * Vector3(_rng.randf_range(-0.3, 0.3), ex.y, ex.z - 0.8), vel * 0.55 - fwd * 4.0 + _r(1.5), 0.35, 0.045, 0.01, gc, 0.5, -3.0, 1.0, gx.origin.y)
			if q >= 3 and not lite:      # 至臻：车尾撒一点慢慢落的金粉
				emit(GLOW, xf * Vector3(_rng.randf_range(-0.6, 0.6), ex.y + _rng.randf_range(0.0, 0.4), ex.z - 0.6), vel * 0.35 + _r(0.8) + Vector3(0, 0.6, 0), _rng.randf_range(0.5, 0.9), 0.05, 0.10,
					Color(1.0, 0.86, 0.5, 0.7).lerp(Color(sig.r, sig.g, sig.b, 0.7), 0.5), 1.2, -1.0)
	# ---- 音爆：气浪环、激波云、空气扭曲
	for e: Array in _rings:
		e[2] = float(e[2]) + dt
		var ri: MeshInstance3D = e[0]
		var age := float(e[2]) - float(e[3])
		ri.visible = age >= 0.0 and age < float(e[4])
		if ri.visible:
			var u := clampf(age / float(e[4]), 0.0, 1.0)
			(e[1] as ShaderMaterial).set_shader_parameter("u", u)
			ri.scale = Vector3.ONE * lerpf(float(e[5]), float(e[6]), 1.0 - (1.0 - u) * (1.0 - u))
			ri.global_position += vel * dt * 0.55
	_boom_t += dt
	_boom.visible = _boom_t < _boom_l
	if _boom.visible:
		_boom.global_transform = xf * _boom_xf      # 跟着车走（罩在车尾）
		_boom_m.set_shader_parameter("u", clampf(_boom_t / _boom_l, 0.0, 1.0))
	if _warp_t > 0.0:
		_warp_t = maxf(_warp_t - dt, 0.0)
		Vfx.warp_pos = xf * Vector3(0.0, ex.y, ex.z - 0.6)
		Vfx.warp_k = maxf(Vfx.warp_k, _warp_k * (_warp_t / _warp_l))
	# ---- 尾灯光带
	var tl: Vector3 = def["tail"]
	var braking := float(s.get("in_brake")) > 0.3 and on
	var pw := clampf((v - 16.0) / 26.0, 0.0, 1.0) * (0.55 if not drift else 0.9) + (0.5 if braking and v > 8.0 else 0.0)
	var rc := Vector3(1.0, 0.13, 0.17)
	if _fk > 0.1:
		pw = maxf(pw, _fk)
		rc = rc.lerp(Vector3(BLUE.r, BLUE.g, BLUE.b).lerp(Vector3(GOLD.r, GOLD.g, GOLD.b), _gold), clampf(_fk * 0.8, 0.0, 0.8))
	for i in 2:
		_ribbon(i, xf * Vector3(tl.x * (1.0 if i == 0 else -1.0), tl.y, tl.z), v, pw if on else 0.0, rc, dt)
	# 神话起：尾灯拖尾沿路落一点细碎的星点（夜里更明显）
	if q >= 2 and on and v > 14.0 and pw > 0.2:
		_glint_acc += dt * (6.0 if lite else 16.0) * clampf(v / 40.0, 0.4, 1.2) * (0.6 + 0.6 * night)
		while _glint_acc > 1.0:
			_glint_acc -= 1.0
			var sd := 1.0 if _rng.randf() < 0.5 else -1.0
			var gp := xf * Vector3(tl.x * sd, tl.y, tl.z - 0.3) - vel * dt * _rng.randf()
			var gcol := Color(rc.x, rc.y, rc.z).lerp(Color(1, 1, 1), 0.45)
			if q >= 3:
				gcol = Color.from_hsv(fmod(now * 0.3 + _rng.randf() * 0.25, 1.0), 0.45, 1.0)
			emit(GLOW, gp + _r(0.08), vel * 0.08 + _r(0.25), _rng.randf_range(0.35, 0.7), 0.035, 0.07, Color(gcol.r, gcol.g, gcol.b, 0.75), 2.0, 0.0)
	else:
		_glint_acc = 0.0
	# ---- 风丝：镜头前面的空气
	if on and v > 30.0 and (not lite or _fk > 0.3):
		_acc_w += dt * (8.0 + 22.0 * _fk) * clampf((v - 30.0) / 30.0, 0.2, 1.3)
		while _acc_w > 1.0:
			_acc_w -= 1.0
			var a := _rng.randf_range(-0.35, PI + 0.35)
			var rr := _rng.randf_range(3.2, 7.5)
			var dir := vel / maxf(v, 1.0)
			var rt := Vector3(dir.z, 0.0, -dir.x)
			var p := gx.origin + dir * _rng.randf_range(4.0, 26.0) + rt * cos(a) * rr + Vector3(0, maxf(sin(a) * rr, 0.5), 0)
			emit(WIND, p, -dir, 0.32, 0.022, 0.016, Color(1, 1, 1, 0.30 + 0.25 * _fk), 1000.0, 0.0, 2.5 + v * 0.045)
	else:
		_acc_w = 0.0
	# ---- 卷起来的花瓣
	if petals and grounded and v > 14.0:
		_acc_p += dt * (3.0 if lite else 9.0) * clampf(v / 40.0, 0.3, 1.2)
		while _acc_p > 1.0:
			_acc_p -= 1.0
			var sd := -1.0 if _rng.randf() < 0.5 else 1.0
			var p := gx * Vector3(sd * _rng.randf_range(0.6, 1.5), 0.15, -2.2 - _rng.randf() * 1.5)
			emit(CHIP, p, vel * _rng.randf_range(0.15, 0.45) + gx.basis.x * sd * _rng.randf_range(0.8, 2.6) + Vector3(0, _rng.randf_range(1.6, 4.2), 0),
				_rng.randf_range(1.1, 2.0), 0.11, 0.10, Color(1.0, 0.74, 0.83, 1.0), 1.1, -2.6, 0.0, gx.origin.y)
	# ---- 车灯
	var bm: MeshInstance3D = _beam[0]
	bm.visible = night > 0.05 and on and grounded
	if bm.visible:
		bm.global_transform = Transform3D(gx.basis, gx.origin + fwd * (def["box"] as Vector3).y)
		_beam_m.set_shader_parameter("lum", clampf(night * 1.5, 0.0, 1.15))
	_pmi.visible = now < _last_born
	if _pmi.visible:
		_pm.set_shader_parameter("now", now)
		_pm.set_shader_parameter("amb", amb)
	_mki.visible = now < _mk_born
	if _mki.visible:
		_mk_mat.set_shader_parameter("now", fmod(now, 128.0))


## 胎痕：蹭地的轮子走一小段落一节
func _marks(car: Node3D, s: RefCounted, gx: Transform3D, v: float, slip: float, grounded: bool) -> void:
	var def: Dictionary = car.get("def")
	var wh: PackedFloat32Array = s.get("wheel_h")
	var drift: bool = s.get("drift")
	var step := clampf(v * 0.040, 0.35, 1.5)
	for i in 4:
		var on := grounded and slip > 0.25 and v > 1.5 and (i > 1 or (not drift and float(s.get("wheelspin")) < 0.2))
		if not on:
			_mk_last[i] = null
			continue
		var at: Vector3 = def["wr"] if i > 1 else def["wf"]
		var p := gx * Vector3(at.x * (1.0 if i % 2 == 0 else -1.0), 0.0, at.z)
		p.y = wh[i] + 0.015
		if _mk_last[i] == null:
			_mk_last[i] = p
			continue
		var a: Vector3 = _mk_last[i]
		var d := p - a
		var ln := d.length()
		if ln < step:
			continue
		_mk_last[i] = p
		if ln > 6.0:
			continue      # 瞬移过来的
		var f := d / ln
		var x := Vector3.UP.cross(f).normalized()
		var life := 9.0 if lite else 14.0
		_mk.set_instance_transform(_mk_head, Transform3D(Basis(x * (0.27 if i > 1 else 0.22), f.cross(x), f * (ln * 1.06)), (a + p) * 0.5))
		_mk.set_instance_custom_data(_mk_head, Color(fmod(now, 128.0), clampf(slip * 0.95, 0.2, 0.72), _rng.randf(), life))
		_mk_head = (_mk_head + 1) % _mk_cap
		_mk_born = now + life


func _ribbon(i: int, p: Vector3, v: float, pw: float, col: Vector3, dt: float) -> void:
	var r: Array = _ribs[i]
	var mi: MeshInstance3D = r[0]
	var pts: PackedVector4Array = r[2]
	var seg := clampf(v * 0.0105, 0.18, 0.80)      # 32 节：比原来 20 节密，弯道更圆、总长差不多
	var head := Vector3(pts[0].x, pts[0].y, pts[0].z)
	if pw <= 0.02 and not mi.visible:
		pts[0] = Vector4(p.x, p.y, p.z, 0.0)
		for q in range(1, RN):
			pts[q] = pts[0]
		r[2] = pts
		return
	if head.distance_to(p) > 12.0:
		for q in RN:
			pts[q] = Vector4(p.x, p.y, p.z, 0.0)
	var base := Vector3(pts[1].x, pts[1].y, pts[1].z)
	var d := base.distance_to(p)
	var n := 0
	while d > seg and n < RN:      # 头离第二节够远就往后推一节
		for q in range(RN - 1, 1, -1):
			pts[q] = pts[q - 1]
		base += (p - base) * (seg / d)
		pts[1] = Vector4(base.x, base.y, base.z, pw)
		d = base.distance_to(p)
		n += 1
	pts[0] = Vector4(p.x, p.y, p.z, pw)
	var live := pw > 0.02
	for q in range(1, RN):      # 没电了整条慢慢熄
		pts[q].w = move_toward(pts[q].w, minf(pts[q].w, pw), dt * 2.5) if not live else pts[q].w
		live = live or pts[q].w > 0.02
	r[2] = pts
	mi.visible = live
	var m: ShaderMaterial = r[1]
	m.set_shader_parameter("pts", pts)
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("width", (0.16 + 0.10 * night) + 0.10 * _fk)      # 半宽含光晕：芯本身很细，夜里晕开得更大
	m.set_shader_parameter("night", night)
	m.set_shader_parameter("t", now)


## 预热：每样都在镜头前画一下（小到看不见）
func warm(p: Vector3) -> void:
	for t in 7:
		emit(t, p, Vector3(0.01, 0.0, 0.0), 0.2, 0.004, 0.004, Color(1, 1, 1, 0.02), 0.0, 0.0, 0.01 if t == WIND or t == SPARK else 0.0, p.y - 1.0)
	_mk.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.004), p))
	_mk.set_instance_custom_data(0, Color(0.0, 0.1, 0.0, 9.0))
	for n: Node in get_children():
		if n is Node3D:
			(n as Node3D).visible = true
	for e: Array in _flames:
		(e[0] as Node3D).global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.004), p)
	for e: Array in _rings:
		(e[0] as Node3D).global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.004), p)
	for n: Node3D in [_boom, _beam[0]]:
		n.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.004), p)


func warm_end() -> void:
	_mk.set_instance_transform(0, FAR)
	for n: Node in get_children():
		if n is Node3D:
			(n as Node3D).visible = false


## 换地方了（上车 / 复位）：断开胎痕和光带
func cut() -> void:
	_mk_last = [null, null, null, null]
	for r: Array in _ribs:
		(r[0] as MeshInstance3D).visible = false


## 循环世界整个挪了一截
func shift(off: Vector3) -> void:
	cut()
	for i in _cap:
		var t := _mm.get_instance_transform(i)
		t.origin += off
		_mm.set_instance_transform(i, t)
