extends Node3D
## SF-BOSS 三阶段「另一个空间」的天空盒（负责人 2026-12-15：第三阶段不要那么多裂缝，天空盒过渡到另一个空间，只要眼本体、近大远小；同日又定：不要写实眼珠，改火焰之眼）。只管看的。
## swallow() 从二阶段那道裂缝往外吃掉整片天，连海面一起换成虚空；spit() 倒着收回去，收完自己删。会开火的八只眼在 se_rift.gd 的 flame()，
## 这里另外撒一群小的、远的（MultiMesh 两层：远的画在大眼后面、近的画在前面），加上天空盒里画的一颗颗远得只剩一条缝的眼，凑出纵深。
## 故意不写 class_name。

const Fx := preload("res://scripts/sf_boss/se_fx.gd")
const Rift := preload("res://scripts/sf_boss/se_rift.gd")
const SH_VOID := preload("res://shaders/sf_boss/sf_void.gdshader")

const SKY_R := 700.0              # 比城里的山近：真实世界的远景一起罩掉，只剩场子附近这一截桥
const GROW := 2.3                 # 吃满整片天要几秒
const SHRINK := 1.7
const FULL := 190.0

var lite := false
var rage := 0.0                   # 有眼在蓄力：整片跟着发红
var stare := 0.0
var _sky: ShaderMaterial = null
var _sea: ShaderMaterial = null
var _orbs: Array[ShaderMaterial] = []
var _t := 0.0
var _u := 0.0                     # 0 → 1 吃了多少
var _come := 0.0
var _out := false
var _rage := 0.0
var _stare := 0.0


func setup(c: Vector3, d: Vector3, r: Vector3, sea_y: float, is_lite: bool) -> void:
	lite = is_lite
	global_position = Vector3(c.x, sea_y, c.z)
	var f := Rift.frame(d, r)
	var sm := SphereMesh.new()
	sm.radius = SKY_R
	sm.height = SKY_R * 2.0
	sm.radial_segments = 32
	sm.rings = 16
	_sky = _layer(sm, f, Rift.eye_dir(d, r, 0), false)
	_sea = _layer(_disc(), f, Rift.eye_dir(d, r, 0), true)
	_crowd(c, d, r)
	_push(c)


func _layer(mesh: Mesh, f: Array, hub: Vector3, fl: bool) -> ShaderMaterial:
	var m := Fx.mat(SH_VOID, {"lite": lite, "floor_m": fl, "ax_m": f[0], "ax_s": f[1], "hub": hub, "front": 0.0})
	m.render_priority = -24
	Fx.Nv.mesh_node(mesh, m, self, 16000.0)
	return m


## 海面那张：一圈圈往外铺，近密远疏
static func _disc() -> ArrayMesh:
	var rs := [0.0, 60.0, 130.0, 240.0, 350.0, 460.0, 580.0, SKY_R]
	var n := 36
	var vs := PackedVector3Array()
	var ids := PackedInt32Array()
	for a: float in rs:
		for i in n + 1:
			var an := TAU * float(i) / float(n)
			vs.append(Vector3(cos(an) * a, 0.0, sin(an) * a))
	for j in rs.size() - 1:
		for i in n:
			var q := j * (n + 1) + i
			ids.append_array(PackedInt32Array([q, q + 1, q + n + 2, q, q + n + 2, q + n + 1]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_INDEX] = ids
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## 小的那一群：远的（大眼后面）、近的（大眼前面）各一层，同一层里从远到近排好，前面的盖住后面的
func _crowd(c: Vector3, d: Vector3, r: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var f := Rift.frame(d, r)
	var lays: Array = [[], []]
	for e: Array in [[-34.0, 56.0, 1000.0, 88.0], [84.0, 60.0, 1200.0, 110.0], [184.0, 50.0, 1100.0, 80.0]]:
		(lays[0] as Array).append([_dir(f, float(e[0]), float(e[1])) * float(e[2]), e[3]])
	var want := [14 if lite else 26, 3 if lite else 5]
	for k in 2:
		var tries := 0
		while (lays[k] as Array).size() < int(want[k]) and tries < 900:
			tries += 1
			var dist := rng.randf_range(1000.0, 2300.0) if k == 0 else rng.randf_range(150.0, 250.0)
			var ang := lerpf(0.35, 2.4, pow(rng.randf(), 2.2)) if k == 0 else rng.randf_range(0.8, 1.6)
			var dr := _dir(f, rng.randf_range(-180.0, 180.0), rng.randf_range(1.0, 48.0) if k == 0 else rng.randf_range(-5.0, 20.0))
			if _clash(dr, ang, k, d, r, (lays[0] as Array) + (lays[1] as Array)):
				continue
			(lays[k] as Array).append([dr * dist, dist * tan(deg_to_rad(ang))])
	for k in 2:
		var a: Array = lays[k]
		a.sort_custom(func(x: Array, y: Array) -> bool: return (x[0] as Vector3).length() > (y[0] as Vector3).length())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = Fx.Nv.quad2()
		mm.instance_count = a.size()
		for i in a.size():
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float((a[i] as Array)[1])), Vector3(0.0, c.y - global_position.y, 0.0) + ((a[i] as Array)[0] as Vector3)))
			mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
		var m := Fx.mat(Rift.SH_FLAME, {"lite": true, "hub": c, "come": 0.0, "pupil": 0.2})
		m.render_priority = -22 if k == 0 else -20
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16000.0
		add_child(mi)
		_orbs.append(m)


static func _dir(f: Array, az: float, el: float) -> Vector3:
	var a := deg_to_rad(az)
	var e := deg_to_rad(el)
	return ((f[0] as Vector3) * cos(a) + (f[1] as Vector3) * sin(a)) * cos(e) + Vector3.UP * sin(e)


## 近的别挡住大眼的瞳孔；远的别整个藏在大眼后面；小的之间别叠在一起
static func _clash(dr: Vector3, ang: float, k: int, d: Vector3, r: Vector3, mine: Array) -> bool:
	for i in Rift.EYES.size():
		var big := rad_to_deg(asin(Rift.eye_r(i) / float((Rift.EYES[i] as Array)[2])))
		var sep := rad_to_deg(dr.angle_to(Rift.eye_dir(d, r, i)))
		if sep < big * (1.9 if k == 0 else 1.6) + ang * 1.6:
			return true
	for e: Array in mine:
		var p: Vector3 = e[0]
		if rad_to_deg(dr.angle_to(p)) < rad_to_deg(atan(float(e[1]) / p.length())) + ang * 3.0 + 2.0:
			return true
	return false


func swallow(now := false) -> void:
	_out = false
	if now:
		_u = 1.0
		_come = 1.0


func spit() -> void:
	_out = true


## 吃到离裂缝多少度了
func front() -> float:
	return FULL * pow(_u, 2.2)


func tick(dt: float, pp: Vector3) -> void:
	_t += dt
	if _out:
		_come = move_toward(_come, 0.0, dt * 1.1)
		_u = move_toward(_u, 0.0, dt / SHRINK)
		if _u <= 0.0:
			queue_free()
			return
	else:
		_u = move_toward(_u, 1.0, dt / GROW)
		if _u > 0.5:
			_come = move_toward(_come, 1.0, dt / 2.4)
	_rage = lerpf(_rage, rage, 1.0 - exp(-dt * 4.0))
	_stare = lerpf(_stare, stare, 1.0 - exp(-dt * 6.0))
	_push(pp)


func _push(pp: Vector3) -> void:
	for m: ShaderMaterial in [_sky, _sea]:
		m.set_shader_parameter("t", _t)
		m.set_shader_parameter("front", front())
		m.set_shader_parameter("rage", _rage)
	for m: ShaderMaterial in _orbs:
		m.set_shader_parameter("t", _t)
		m.set_shader_parameter("come", _come)
		m.set_shader_parameter("rage", _rage)
		m.set_shader_parameter("stare", _stare)
		m.set_shader_parameter("look_w", pp)
