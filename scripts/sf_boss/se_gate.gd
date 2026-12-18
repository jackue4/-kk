extends Node3D
## SF-BOSS 登场的天象（负责人 2026-12-16：「不要从水里出现了，boss 从天上出现……黑洞吸附强烈聚集，然后黑洞裂开，巨眼两只手破开空间，
## 空间裂缝要有打开但是又被阻挡的感觉，不要一下撕开……然后整个场景天空盒有图一这种转场」）。只管看的，不碰规则；Boss 本体和镜头在 se_boss / se_director。
## 一条时间线 tick(dt, st) 走到底（st = 演出第几秒，节点见 T_*）：
##   黑洞  天上一个点长成黑洞：整片天和云被拧成漩涡、海水抽成水龙卷、桥面碎块绕着卷进去 → 突然塌成一个点
##   裂口  从那个点竖着撕开一道缝，十根晶爪伸出来扒住两边往外掰：两次掰开、两次被空间的「网」弹回去，第三次绷到极限、筋一根根崩断，才整个撕开
##   转场  从裂口开始，天空按网格一格格翻过去换成另一片天（sf_tiles：一层画着旧天的壳盖在已经换好的真天空前面），一圈网格波同时扫过海和桥
##   收尾  两只手碎成晶块，飞去扣在 Boss 身上；裂口合拢
## 故意不写 class_name。

const Fx := preload("res://scripts/sf_boss/se_fx.gd")
const SH_MAW := preload("res://shaders/sf_boss/sf_maw.gdshader")
const SH_HOLE := preload("res://shaders/sf_boss/sf_hole.gdshader")
const SH_TILES := preload("res://shaders/sf_boss/sf_tiles.gdshader")
const SH_CLAW := preload("res://shaders/sf_boss/sf_claw.gdshader")
const SH_CLAW_LINE := preload("res://shaders/sf_boss/sf_claw_line.gdshader")
const SH_SUCK := preload("res://shaders/sf_boss/sf_suck.gdshader")
const SH_SPOUT := preload("res://shaders/sf_boss/sf_spout.gdshader")
const SH_SCAN := preload("res://shaders/sf_boss/sf_scan.gdshader")

# ---------- 时间线（秒） ----------
const T_HOLE := 0.25          # 黑洞冒出来
const T_CRUSH := 3.15         # 塌
const T_CRACK := 3.60         # 裂开一道缝
const T_POKE := 4.05          # 爪尖伸出来
const T_PULL1 := 4.75
const T_PULL2 := 5.85
const T_PULL3 := 7.05
const T_RIP := 8.35           # 筋全断，整个撕开
const T_TILES := 8.55         # 天空开始翻
const T_SHUT := 10.9          # 裂口合拢
const T_END := 14.0

## 撑开多大：[秒, 大小]，中间按缓入缓出连。掰开 → 绷住 → 猛地弹回，一次比一次大
const GAP: Array = [[0.0, 0.0], [T_CRACK, 0.0], [T_CRACK + 0.18, 0.05], [T_POKE, 0.04], [T_POKE + 0.5, 0.10], [T_PULL1, 0.10],
	[T_PULL1 + 0.38, 0.36], [T_PULL1 + 0.62, 0.38], [T_PULL1 + 0.74, 0.15], [T_PULL2, 0.17],
	[T_PULL2 + 0.42, 0.56], [T_PULL2 + 0.78, 0.60], [T_PULL2 + 0.90, 0.30], [T_PULL3, 0.33],
	[T_PULL3 + 0.50, 0.58], [T_RIP, 0.74], [T_RIP + 0.20, 1.45], [T_RIP + 0.55, 1.28], [T_SHUT, 1.2], [T_SHUT + 0.8, 0.0], [T_END, 0.0]]
## 绷得多紧
const STRAIN: Array = [[0.0, 0.0], [T_PULL1, 0.1], [T_PULL1 + 0.40, 0.75], [T_PULL1 + 0.62, 0.85], [T_PULL1 + 0.78, 0.1], [T_PULL2, 0.2],
	[T_PULL2 + 0.42, 0.85], [T_PULL2 + 0.78, 1.0], [T_PULL2 + 0.92, 0.2], [T_PULL3, 0.4], [T_PULL3 + 0.5, 0.95], [T_RIP, 1.25], [T_RIP + 0.12, 0.0], [T_END, 0.0]]
## 筋断了多少
const SNAP: Array = [[0.0, 0.0], [T_PULL1 + 0.3, 0.0], [T_PULL1 + 0.6, 0.12], [T_PULL2 + 0.4, 0.14], [T_PULL2 + 0.8, 0.36], [T_PULL3 + 0.3, 0.38], [T_RIP - 0.1, 0.78], [T_RIP + 0.08, 1.0], [T_END, 1.0]]
## 里面那只眼往哪看：左 → 右 → 盯住你
const LOOK: Array = [[0.0, 0.0], [T_PULL1 + 0.35, 0.0], [T_PULL1 + 0.45, -0.75], [T_PULL2 + 0.40, -0.75], [T_PULL2 + 0.50, 0.75], [T_PULL3 + 0.2, 0.7], [T_PULL3 + 0.32, 0.0], [T_END, 0.0]]

const HALF_H := 74.0
const QUAD := 120.0
const GRIP := Vector2(14.0, -2.0)
const BOX_R := 5000.0

var lite := false
var hub := Vector3.ZERO            # 黑洞 / 裂口正中（世界）
var nrm := Vector3.BACK            # 裂口朝哪（往桥上）
var rt := Vector3.RIGHT
var up := Vector3.UP
var along := Vector3.RIGHT         # 桥的方向
var sea := 0.0
var deck_y := 71.0
var shake := Callable()            # func(力度)
var snd := Callable()              # func(名字, 分贝, 音高)
var to_boss := Callable()          # func() -> Vector3：手碎了以后飞去哪
var on_flip := Callable()          # 壳盖严了：可以把真天空换成新的了
var boss_out := false              # Boss 已经从裂口里出来了（里面画的那只眼收掉）

var gap := 0.0
var strain := 0.0
var snap := 0.0
var _t := 0.0
var _st := 0.0
var _fired := {}
var _hole: ShaderMaterial
var _hole_mi: MeshInstance3D
var _maw: ShaderMaterial
var _maw_mi: MeshInstance3D
var _tiles: ShaderMaterial
var _tiles_mi: MeshInstance3D
var _claw: Array[ShaderMaterial] = []
var _hand: Array[MultiMeshInstance3D] = []
var _suck: ShaderMaterial
var _suck_mi: MultiMeshInstance3D
var _spout: Array[ShaderMaterial] = []
var _spout_mi: Array[MeshInstance3D] = []
var _scan: ShaderMaterial
var _scan_mi: MeshInstance3D
var _spin := 0.0
var _twist := 0.0
var _acc := 0.0
var _rest: Array = [[], []]        # 碎手那一刻每一节的位置
static var _crys: ArrayMesh = null


## sm = 关卡的天空材质（拷旧天的参数）；sun = 指向太阳
func setup(at: Vector3, face: Vector3, dir: Vector3, sea_y: float, deck: float, sm: ShaderMaterial, sun: Vector3, is_lite: bool) -> void:
	lite = is_lite
	hub = at
	along = dir
	sea = sea_y
	deck_y = deck
	nrm = (face.normalized() + Vector3.DOWN * 0.20).normalized()
	rt = Vector3.UP.cross(nrm).normalized()
	up = nrm.cross(rt).normalized()
	_mk_tiles(sm, sun)
	_mk_hole()
	_mk_maw()
	_mk_hands(sun)
	_mk_suck(sun)
	for i in 1 if lite else 2:
		_mk_spout(i)
	_apply()


func xf() -> Transform3D:
	return Transform3D(Basis(rt, up, nrm), hub)


func _mk_tiles(sm: ShaderMaterial, sun: Vector3) -> void:
	var s := SphereMesh.new()
	s.radius = BOX_R
	s.height = BOX_R * 2.0
	s.radial_segments = 32
	s.rings = 16
	var f := Vector3(-nrm.x, 0.0, -nrm.z).normalized()
	_tiles = Fx.mat(SH_TILES, {"lite": lite, "ax_x": f.cross(Vector3.UP), "ax_z": f, "sun_d": sun})
	if sm != null:
		for k: String in ["cloud_noise", "zenith", "horizon", "haze", "ground_c", "cloud_cover", "cloud_edge", "cloud_scale", "cloud_off", "cloud_lit", "cloud_mid",
				"cloud_dark", "halo_col", "halo_pow", "grad_pow"]:
			var v: Variant = sm.get_shader_parameter(k)
			if v == null:
				v = RenderingServer.shader_get_parameter_default(sm.shader.get_rid(), k)
			if v != null:
				_tiles.set_shader_parameter(k, v)
	_tiles.render_priority = -60
	_tiles_mi = Fx.Nv.mesh_node(s, _tiles, self, 16000.0)


func _mk_hole() -> void:
	_hole = Fx.mat(SH_HOLE, {"lite": lite})
	_hole.render_priority = -18
	_hole_mi = Fx.Nv.mesh_node(Fx.Nv.quad2(), _hole, self, 4000.0)
	_hole_mi.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 230.0), hub)


func _mk_maw() -> void:
	_maw = Fx.mat(SH_MAW, {"lite": lite, "half_s": QUAD, "half_h": HALF_H, "grip": GRIP})
	_maw.render_priority = -16
	_maw_mi = Fx.Nv.mesh_node(Fx.Nv.quad2(), _maw, self, 400.0)
	_maw_mi.global_transform = Transform3D(Basis(rt, up, nrm).scaled(Vector3.ONE * QUAD), hub)
	_maw_mi.visible = false


# ====================================================================
# 两只手
# ====================================================================

## 一节晶：六棱柱，两头收、中间鼓，长 1（沿 +y）、半径约 1
static func crystal() -> ArrayMesh:
	if _crys != null:
		return _crys
	var rings: Array = [[0.0, 0.50], [0.14, 1.0], [0.62, 0.84], [0.90, 0.66], [1.0, 0.38]]
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var ids := PackedInt32Array()
	var add := func(p: Vector3, u: float) -> void:
		ids.append(vs.size())
		vs.append(p)
		uv.append(Vector2(u, p.y))
	var at := func(i: int, j: int) -> Vector3:
		var a := TAU * float(i) / 6.0 + (0.12 if j % 2 == 1 else 0.0)
		var r := float((rings[j] as Array)[1]) * (1.0 + 0.10 * sin(float(i) * 2.3 + float(j)))
		return Vector3(cos(a) * r, float((rings[j] as Array)[0]), sin(a) * r)
	for j in rings.size() - 1:
		for i in 6:
			var u := (float(i) + 0.5) / 6.0
			for e: Array in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				add.call(at.call(int(e[0]), int(e[1])), u)
	for i in 6:
		for e: Array in [[0, 0.0], [rings.size() - 1, 1.0]]:
			add.call(Vector3(0.0, float(e[1]), 0.0), 0.5)
			add.call(at.call(i, int(e[0])), 0.5)
			add.call(at.call(i + 1, int(e[0])), 0.5)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ids
	_crys = ArrayMesh.new()
	_crys.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _crys


func _mk_hands(sun: Vector3) -> void:
	for s in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = crystal()
		mm.instance_count = 28
		var m := Fx.mat(SH_CLAW, {"sun_d": sun, "half_h": HALF_H, "grip": GRIP, "to_gate": Projection(xf().affine_inverse())})
		var o := Fx.mat(SH_CLAW_LINE, {"half_h": HALF_H, "grip": GRIP, "to_gate": Projection(xf().affine_inverse())})
		m.next_pass = o
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 400.0
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_hand.append(mi)
		_claw.append(m)


## 这一高度上断口离中线多远（不带锯齿；和 sf_gate.gdshaderinc 的 g_half 对应）
func edge_x(y: float, s: float) -> float:
	var e := maxf(1.0 - (y * y) / (HALF_H * HALF_H), 0.0)
	var gy := GRIP.x if s < 0.0 else GRIP.y
	return (gap * (19.0 * pow(e, 0.75) + 17.0 * exp(-pow((y - gy) / 27.0, 2.0))) + 0.3) * s      # 手抓着的那一段断口是齐的


## 从 a 到 b 一节晶（裂口坐标，米），粗 w
func _bone(mm: MultiMesh, i: int, a: Vector3, b: Vector3, w: float, tip := 0.0, bend := 0.0, lum := 1.0, flat := 1.0) -> void:
	var y := b - a
	if y.length() < 0.01:
		y = Vector3(0.0, 0.01, 0.0)
	var d := y.normalized()
	var x := d.cross(Vector3.BACK)
	if x.length() < 0.05:
		x = Vector3.RIGHT
	x = x.normalized()
	var z := x.cross(d)
	mm.set_instance_transform(i, xf() * Transform3D(Basis(x * w, y, z * w * flat), a))
	mm.set_instance_custom_data(i, Color(tip, fmod(float(i) * 0.377, 1.0), bend, lum))


## 摆一只手。s = −1 左 / 1 右；reach 0 = 还在深处、1 = 扒住了；curl = 指头弯了多少
func _pose(s: float, reach: float, curl: float, jit: float) -> void:
	var mm := _hand[0 if s < 0.0 else 1].multimesh
	var gy := GRIP.x if s < 0.0 else GRIP.y
	var i := 0
	var tr := Vector3(sin(_t * 53.0 + s), sin(_t * 47.0 + s * 2.0), 0.0) * 0.45 * jit
	var ex := edge_x(gy, s)
	# 使劲的时候整只手往外、往下坠着拽；手腕在裂口里面、靠中间
	var back := lerpf(-70.0, 0.0, reach)
	var palm := Vector3(ex - s * 10.0, gy - 1.0, -8.0 + back) + tr            # 掌心（指根那一排的中间）
	var wrist := Vector3(ex - s * (27.0 + 8.0 * gap), gy - 12.0, -34.0 + back) + tr * 0.5
	var elbow := Vector3(-s * 6.0 * gap, gy - 46.0, -110.0 + back)
	var dv := (palm - wrist).normalized()
	# 前臂、掌根 + 外面长着的碎晶
	_bone(mm, i, elbow, wrist.lerp(elbow, 0.06), 10.0, 0.0, 0.0, 0.5); i += 1
	_bone(mm, i, wrist - dv * 4.0, wrist + dv * 17.0, 11.0, 0.0, 0.0, 1.0, 0.62); i += 1
	_bone(mm, i, wrist + Vector3(0.0, 5.0, 3.0), wrist + Vector3(s * -16.0, 24.0, 4.0), 3.6, 1.0, 0.2, 0.6); i += 1
	_bone(mm, i, wrist + Vector3(0.0, -5.0, 3.0), wrist + Vector3(s * -20.0, -16.0, 3.0), 3.2, 1.0, 0.2, 0.6); i += 1
	for f in 4:
		# 四根指头上下排开、扇着张开，中间两根长
		var fy := (1.5 - float(f)) * 10.2
		var ln := [0.88, 1.08, 1.04, 0.78][f] as float
		var lag := clampf(reach * 1.5 - 0.12 * float((f * 2 + 1) % 4), 0.0, 1.0)
		var kb := Vector3(edge_x(gy + fy, s) - s * 4.2, gy + fy, -2.0 + lerpf(-60.0, 0.0, lag)) + tr
		var root := wrist + dv * 9.0 + Vector3(0.0, fy * 0.55, 0.0)
		_bone(mm, i, root, kb, 5.4, 0.0, 0.0, 1.0, 0.85); i += 1             # 掌骨
		# 指节：伸的时候朝外直着，扒住以后翻过断口、往外弯回来扎进平面
		var sp := (1.5 - float(f)) * 0.17
		var c := clampf(curl * 1.25 - 0.08 * float(f), 0.0, 1.0)
		var d1 := Vector3(s * lerpf(0.10, 0.55, c), sp * 0.6, lerpf(0.98, 0.80, c)).normalized()
		var d2 := Vector3(s * lerpf(0.16, 0.98, c), sp * 1.2, lerpf(0.97, 0.14, c)).normalized()
		var d3 := Vector3(s * lerpf(0.30, 0.86, c), sp * 1.5 - 0.10 * c, lerpf(0.93, -0.50, c)).normalized()
		var a := kb
		var l1 := 11.0 * ln
		var l2 := 16.0 * ln
		var l3 := 20.0 * ln
		_bone(mm, i, a, a + d1 * l1, 4.7); i += 1
		a += d1 * l1 * 0.95
		_bone(mm, i, a, a + d2 * l2, 4.1); i += 1
		a += d2 * l2 * 0.95
		_bone(mm, i, a, a + d3 * l3, 3.5, 1.0, 0.16); i += 1
		# 关节上翘起来的一小片棱
		_bone(mm, i, a - d2 * 3.0, a + d2 * 3.0 + Vector3(0.0, 0.0, 4.6), 2.2, 1.0, 0.0, 0.4); i += 1
	# 拇指：在下面，从掌根斜着扒出来
	var tb := Vector3(edge_x(gy - 25.0, s) - s * 3.0, gy - 24.0, -1.5 + lerpf(-60.0, 0.0, clampf(reach * 1.3 - 0.2, 0.0, 1.0))) + tr
	_bone(mm, i, wrist + dv * 5.0 + Vector3(0.0, -5.0, 0.0), tb, 5.4, 0.0, 0.0, 1.0, 0.9); i += 1
	var t1 := Vector3(s * lerpf(0.2, 0.66, curl), -0.30, lerpf(0.95, 0.62, curl)).normalized()
	var t2 := Vector3(s * lerpf(0.3, 0.90, curl), 0.22, lerpf(0.9, -0.42, curl)).normalized()
	_bone(mm, i, tb, tb + t1 * 13.0, 4.6); i += 1
	_bone(mm, i, tb + t1 * 12.4, tb + t1 * 12.4 + t2 * 18.0, 3.9, 1.0, 0.16); i += 1
	while i < mm.instance_count:
		_bone(mm, i, Vector3(0.0, 0.0, -900.0), Vector3(0.0, 0.01, -900.0), 0.01); i += 1


## 手碎了：每一节先炸开，再一块块飞去扣在 Boss 身上
func _scatter(u: float) -> void:
	var to: Vector3 = to_boss.call() if to_boss.is_valid() else hub
	for s in 2:
		var mm := _hand[s].multimesh
		var rs: Array = _rest[s]
		for i in mini(rs.size(), mm.instance_count):
			var x: Transform3D = rs[i]
			var h := fmod(float(i) * 0.618 + float(s) * 0.31, 1.0)
			var d := Vector3(sin(h * 40.0), cos(h * 71.0) * 0.8 + 0.2, sin(h * 93.0 + 1.0)).normalized()
			var a := clampf(u / 0.45, 0.0, 1.0)
			var b := clampf((u - 0.28 - 0.34 * h) / 0.38, 0.0, 1.0)
			b = b * b * b
			var out := x.origin + (d * 16.0 + nrm * 14.0) * (1.0 - pow(1.0 - a, 3.0))
			var p := out.lerp(to + d * 9.0, b) + (d.cross(nrm) * 16.0) * sin(b * PI)
			var sc := lerpf(1.0, 0.42, a) * (1.0 - smoothstep(0.86, 1.0, b))
			mm.set_instance_transform(i, Transform3D(Basis(d, u * (3.0 + 6.0 * h)) * x.basis * maxf(sc, 0.001), p))


# ====================================================================
# 被卷走的东西
# ====================================================================

func _mk_suck(sun: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var n := 60 if lite else 150
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = crystal()
	mm.instance_count = n
	var dk := hub + Vector3(nrm.x, 0.0, nrm.z).normalized() * 105.0
	for i in n:
		# 一半从桥面上拔起来，一半从四周海面上来
		var p := Vector3.ZERO
		if i % 2 == 0:
			p = dk + along * rng.randf_range(-130.0, 130.0) + Vector3(nrm.x, 0.0, nrm.z).normalized() * rng.randf_range(-12.0, 12.0)
			p.y = deck_y + rng.randf_range(-3.0, 1.0)
		else:
			var a := rng.randf_range(0.0, TAU)
			p = Vector3(hub.x + cos(a) * rng.randf_range(60.0, 190.0), sea + 1.0, hub.z + sin(a) * rng.randf_range(60.0, 190.0))
		var sz := rng.randf_range(0.5, 1.7) * (2.2 if i % 9 == 0 else 1.0)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sz), p))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), 1.0 if i % 4 == 1 else 0.0))
	_suck = ShaderMaterial.new()
	_suck.shader = SH_SUCK
	_suck.set_shader_parameter("hub", hub)
	_suck.set_shader_parameter("nrm", (nrm + Vector3.UP * 0.5).normalized())
	_suck.set_shader_parameter("sun_d", sun)
	_suck_mi = MultiMeshInstance3D.new()
	_suck_mi.multimesh = mm
	_suck_mi.material_override = _suck
	_suck_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_suck_mi.extra_cull_margin = 2000.0
	_suck_mi.top_level = true
	add_child(_suck_mi)


func _mk_spout(i: int) -> void:
	var side := 1.0 if i == 0 else -1.0
	var foot := Vector3(hub.x, sea + 0.5, hub.z) + along * (46.0 * side) - Vector3(nrm.x, 0.0, nrm.z) * (30.0 * float(i))
	var m := Fx.mat(SH_SPOUT, {"foot": foot, "hub": hub, "bow": along * 34.0 * side, "r0": 36.0 if i == 0 else 26.0, "sd": float(i) * 2.7})
	m.render_priority = -19
	_spout.append(m)
	var mi := Fx.Nv.mesh_node(Fx.tube(), m, self, 4000.0)
	mi.top_level = true
	_spout_mi.append(mi)


# ====================================================================
# 时间线
# ====================================================================

static func curve(c: Array, x: float) -> float:
	for i in range(1, c.size()):
		var b: Array = c[i]
		if x < float(b[0]):
			var a: Array = c[i - 1]
			return lerpf(float(a[1]), float(b[1]), smoothstep(float(a[0]), float(b[0]), x))
	return float((c[-1] as Array)[1])


func _once(k: String, at: float) -> bool:
	if _st < at or _fired.has(k):
		return false
	_fired[k] = true
	return true


func _sh(k: float) -> void:
	if shake.is_valid():
		shake.call(k)


func _sfx(n: String, db := 0.0, pitch := 1.0) -> void:
	if snd.is_valid():
		snd.call(n, db, pitch)


func tick(dt: float, st: float) -> void:
	_t += dt
	_st = st
	gap = curve(GAP, st)
	strain = curve(STRAIN, st)
	snap = curve(SNAP, st)
	_events()
	var eat := smoothstep(T_HOLE + 0.4, T_HOLE + 1.8, st) * (1.0 - smoothstep(T_CRUSH + 0.1, T_CRUSH + 0.4, st))
	_spin += dt * (1.0 + 5.0 * eat + 16.0 * smoothstep(T_CRUSH - 0.5, T_CRUSH + 0.2, st))
	# 天拧得越来越狠；裂口撕开之前慢慢松回来
	if st < T_CRUSH + 0.3:
		_twist += dt * (0.25 + 0.95 * eat)
	else:
		_twist = lerpf(_twist, 0.5, 1.0 - exp(-dt * 1.6))
	_apply()
	if st > T_END:
		queue_free()


func _events() -> void:
	if _once("hole", T_HOLE):
		_sfx("warp", 3.0, 0.4)
		_sfx("fist_charge", 1.0, 0.45)
	for i in 4:
		# 黑洞一口一口地吸：一圈波往里收（先画大圈再画小圈）
		if _once("gulp%d" % i, 0.95 + 0.55 * float(i)):
			_sh(0.16 + 0.07 * float(i))
			_sfx("quake", -4.0 + 1.5 * float(i), 0.45 + 0.06 * float(i))
	if _once("crush", T_CRUSH):
		_sfx("awaken", 2.0, 0.6)
		Fx.Nv.gather(hub, 90.0, 0.42, Fx.ICE, false)
	if _once("crack", T_CRACK):
		_sfx("thunder", 3.0, 0.7)
		_sfx("ice_shatter", 2.0, 0.5)
		_sh(0.75)
		Fx.Nv.shards(hub, 26, 60.0, 2.0, 0.6, Fx.ICE)
	if _once("poke", T_POKE + 0.12):
		_sfx("ice_spike", 3.0, 0.55)
		_sh(0.2)
	if _once("grab", T_POKE + 0.52):
		for s: float in [-1.0, 1.0]:
			_grab_fx(s, 14, 1.0)
		_sfx("clash", 3.0, 0.45)
		_sfx("rock_break", 0.0, 0.6)
		_sh(0.35)
	for e: Array in [["p1", T_PULL1, 0.62, 0.0], ["p2", T_PULL2, 0.78, 1.0]]:
		if _once(str(e[0]), float(e[1])):
			_sfx("guard_break", 2.0, 0.5 + 0.06 * float(e[3]))
			_sfx("quake", 2.0, 0.6)
		# 被弹回去：闷的一下，两边各喷一蓬碎晶，空间往里一收
		if _once(str(e[0]) + "b", float(e[1]) + float(e[2])):
			_sfx("fist_boom", 1.0, 0.6)
			_sfx("clash", 2.0, 0.6)
			_sh(0.5 + 0.15 * float(e[3]))
			for s: float in [-1.0, 1.0]:
				_grab_fx(s, 10, 1.3)
	if _once("p3", T_PULL3):
		_sfx("awaken", 3.0, 0.5)
		_sfx("horn", -2.0, 0.4)
		_sfx("quake", 3.0, 0.5)
	for i in 5:
		# 最后那一口气：筋一根接一根崩断，越断越快
		if _once("tw%d" % i, T_PULL3 + 0.45 + 0.78 * (1.0 - pow(1.0 - float(i) / 5.0, 1.6))):
			var y := [26.0, -30.0, 8.0, -12.0, 40.0][i] as float
			_sfx("ice_shatter", -1.0 + float(i), 0.8 + 0.08 * float(i))
			_sh(0.22 + 0.05 * float(i))
			var p := xf() * Vector3(0.0, y, 2.0)
			Fx.Nv.sparks(p, 16, 46.0, 1.4, rt * (1.0 if i % 2 == 0 else -1.0), 1.2, 0.6, -10.0, Fx.ICE)
			Fx.Nv.glints(p, 10.0, 4, 4.0, 0.4, Fx.ICE)
	if _once("rip", T_RIP):
		_sfx("thunder", 5.0, 0.55)
		_sfx("shatter", 5.0, 0.45)
		_sfx("ult", 3.0, 0.7)
		_sh(1.0)
		Fx.Nv.shards(hub, 34 if lite else 70, 110.0, 2.6, 0.5, Fx.ICE)
		Fx.Nv.sparks(hub, 60, 130.0, 2.2, nrm, 2.4, 1.2, -12.0, Fx.ICE)
	if _once("tiles", T_TILES):
		_sfx("portal", 4.0, 0.7)
		_sfx("sword_array", 0.0, 0.7)
		if on_flip.is_valid():
			on_flip.call()
	for i in 6:
		if _once("tk%d" % i, T_TILES + 0.22 + 0.26 * float(i)):
			_sfx("chip", 0.0 - float(i), 0.7 + 0.12 * float(i))
	if _once("break", T_RIP + 0.55):
		for s in 2:
			var mm := _hand[s].multimesh
			for i in mm.instance_count:
				(_rest[s] as Array).append(mm.get_instance_transform(i))
			_claw[s].set_shader_parameter("clip_on", false)
			(_claw[s].next_pass as ShaderMaterial).set_shader_parameter("clip_on", false)
			_grab_fx(-1.0 if s == 0 else 1.0, 22, 2.0)
		_sfx("ice_shatter", 3.0, 0.6)
	if _once("shut", T_SHUT):
		_sfx("warp", 1.0, 0.6)


func _grab_fx(s: float, n: int, k: float) -> void:
	var gy := GRIP.x if s < 0.0 else GRIP.y
	var p := xf() * Vector3(edge_x(gy, s) + s * 10.0, gy, 3.0)
	Fx.Nv.shards(p, n, 34.0 * k, 1.5, 0.8, Fx.ICE)
	Fx.Nv.sparks(p, n, 40.0 * k, 1.2, rt * s + nrm * 0.6, 1.4, 0.7, -16.0)


func _apply() -> void:
	var st := _st
	# 黑洞
	var k := smoothstep(T_HOLE, T_HOLE + 0.5, st) * 0.25 + smoothstep(T_HOLE + 0.5, T_CRUSH - 0.2, st) * 0.75
	var crush := smoothstep(T_CRUSH, T_CRUSH + 0.38, st)
	var eat := smoothstep(T_HOLE + 0.3, T_HOLE + 1.6, st) * (1.0 - smoothstep(T_CRUSH + 0.15, T_CRUSH + 0.40, st))
	_hole_mi.visible = k > 0.001 and st < T_CRACK + 0.1
	if _hole_mi.visible:
		_hole.set_shader_parameter("k", k * (1.0 + 0.05 * sin(_t * 9.0) * eat))
		_hole.set_shader_parameter("eat", eat)
		_hole.set_shader_parameter("crush", crush)
		_hole.set_shader_parameter("spin", _spin)
		_hole.set_shader_parameter("t", _t)
	# 被卷走的
	_suck_mi.visible = st > T_HOLE and st < T_CRUSH + 0.45
	if _suck_mi.visible:
		_suck.set_shader_parameter("t", _t)
		_suck.set_shader_parameter("eat", smoothstep(T_HOLE, T_HOLE + 1.6, st))
		_suck.set_shader_parameter("gone", smoothstep(T_CRUSH - 0.1, T_CRUSH + 0.36, st))
	for i in _spout.size():
		_spout_mi[i].visible = st > T_HOLE + 0.4 and st < T_CRUSH + 1.1
		if _spout_mi[i].visible:
			_spout[i].set_shader_parameter("t", _t)
			_spout[i].set_shader_parameter("k", smoothstep(T_HOLE + 0.4 + 0.3 * float(i), T_CRUSH - 1.0 + 0.2 * float(i), st) * 1.15)
			_spout[i].set_shader_parameter("off", smoothstep(T_CRUSH - 0.1, T_CRUSH + 1.0, st) * 1.1)
	# 天
	var suck := smoothstep(T_HOLE, T_HOLE + 1.8, st) * (1.0 - 0.45 * smoothstep(T_CRUSH + 0.1, T_CRACK + 0.8, st))
	_tiles.set_shader_parameter("t", _t)
	_tiles.set_shader_parameter("hub", (hub - _eye()).normalized())
	_tiles.set_shader_parameter("suck", suck)
	_tiles.set_shader_parameter("twist", _twist)
	_tiles.set_shader_parameter("dark", smoothstep(T_HOLE + 0.4, T_CRUSH, st) * 0.80 + 0.20 * crush)
	var ring := Vector2(-1.0, 0.0)
	for e: Array in [[T_CRACK, 1.5, 0.7], [T_PULL1 + 0.62, 1.3, 0.35], [T_PULL2 + 0.78, 1.4, 0.5], [T_RIP, 1.9, 1.0]]:
		var q := (st - float(e[0])) / 1.1
		if q > 0.0 and q < 1.0:
			ring = Vector2((1.0 - pow(1.0 - q, 2.0)) * float(e[1]), float(e[2]) * (1.0 - q))
	for i in 4:                       # 黑洞一口一口地吸：一圈圈波往里收
		var q := (st - 0.95 - 0.55 * float(i)) / 0.6
		if q > 0.0 and q < 1.0:
			ring = Vector2(lerpf(1.25, 0.05, q * q), (0.28 + 0.10 * float(i)) * sin(q * PI))
	_tiles.set_shader_parameter("ring", ring)
	var fr := -1.0
	if st >= T_TILES:
		fr = (st - T_TILES) * 1.28 - 0.20
	_tiles.set_shader_parameter("front", maxf(fr, 0.0) if st >= T_TILES else -1.0)
	_tiles_mi.visible = fr < 5.4
	# 扫过场景的网格波
	var sc := st - T_TILES
	if sc > 0.0 and sc < 3.2 and _scan_mi == null:
		_mk_scan()
	if _scan_mi != null and is_instance_valid(_scan_mi):
		if sc >= 3.2:
			_scan_mi.queue_free()
			_scan_mi = null
		else:
			_scan.set_shader_parameter("front", 60.0 + 120.0 * sc + 260.0 * sc * sc)
			_scan.set_shader_parameter("k", smoothstep(0.0, 0.2, sc) * (1.0 - smoothstep(1.9, 3.1, sc)))
	# 裂口
	_maw_mi.visible = st >= T_CRACK and st < T_SHUT + 0.85
	var tear := smoothstep(T_CRACK, T_CRACK + 0.30, st) * (1.0 - 0.85 * smoothstep(T_SHUT + 0.35, T_SHUT + 0.85, st))
	if _maw_mi.visible:
		_maw.set_shader_parameter("t", _t)
		_maw.set_shader_parameter("gap", gap)
		_maw.set_shader_parameter("tear", tear)
		_maw.set_shader_parameter("strain", strain)
		_maw.set_shader_parameter("snap", snap)
		_maw.set_shader_parameter("power", 1.0 - 0.9 * smoothstep(T_SHUT + 0.55, T_SHUT + 0.85, st))
		var ek := smoothstep(T_PULL1 + 0.05, T_PULL1 + 0.5, st) * (1.0 - smoothstep(T_RIP + 0.05, T_RIP + 0.45, st))
		_maw.set_shader_parameter("eye_k", ek)
		_maw.set_shader_parameter("lid", smoothstep(T_PULL1 + 0.1, T_PULL1 + 0.4, st) * (1.0 - smoothstep(T_RIP + 0.0, T_RIP + 0.22, st)) * (1.0 - 0.45 * strain * smoothstep(T_PULL3, T_PULL3 + 0.5, st)))
		_maw.set_shader_parameter("look", Vector2(curve(LOOK, st), 0.12 * sin(_t * 3.0)))
	# 手
	var on := st >= T_POKE - 0.05 and st < T_RIP + 2.2
	for s in 2:
		_hand[s].visible = on
		if not on:
			continue
		for m: ShaderMaterial in [_claw[s], _claw[s].next_pass]:
			m.set_shader_parameter("gap", gap)
			m.set_shader_parameter("tear", tear)
		_claw[s].set_shader_parameter("heat", clampf(strain, 0.0, 1.0) * (0.75 + 0.25 * sin(_t * 31.0)))
	if on:
		if st < T_RIP + 0.55:
			var rc := smoothstep(T_POKE - 0.05, T_POKE + 0.30, st)
			var cu := smoothstep(T_POKE + 0.28, T_POKE + 0.55, st) * (1.0 + 0.10 * strain)
			_pose(-1.0, rc, cu, strain)
			_pose(1.0, smoothstep(T_POKE + 0.07, T_POKE + 0.42, st), cu, strain)
		elif not (_rest[0] as Array).is_empty():
			_scatter((st - T_RIP - 0.55) / 1.5)


func _eye() -> Vector3:
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	return c.global_position if c != null else hub + nrm * 100.0


func _mk_scan() -> void:
	var c := get_viewport().get_camera_3d()
	if c == null:
		return
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	_scan = ShaderMaterial.new()
	_scan.shader = SH_SCAN
	_scan.render_priority = -90
	_scan.set_shader_parameter("hub", hub)
	_scan.set_shader_parameter("dir", Vector2(along.x, along.z).normalized())
	_scan_mi = MeshInstance3D.new()
	_scan_mi.mesh = qm
	_scan_mi.material_override = _scan
	_scan_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scan_mi.extra_cull_margin = 16384.0
	_scan_mi.position = Vector3(0.0, 0.0, -1.0)
	c.add_child(_scan_mi)


func _exit_tree() -> void:
	if _scan_mi != null and is_instance_valid(_scan_mi):
		_scan_mi.queue_free()
