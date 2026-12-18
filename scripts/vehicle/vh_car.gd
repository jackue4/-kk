extends Node3D
## VH-01 载具 · 一辆车的样子：车身（带悬挂的侧倾 / 点头）、四个轮子（转向、滚动、跟地面起伏）、刹车灯 / 大灯。只管画，怎么开在 vh_sim.gd。
## 别人开的车（vh_ghost.gd）也用它。故意不写 class_name。

const Tune := preload("res://scripts/vehicle/vh_tune.gd")
const SH := preload("res://shaders/vehicle/vh_body.gdshader")
const SH_LAMP := preload("res://shaders/vehicle/vh_lamp.gdshader")

var id := ""
var def: Dictionary = {}
var mat: ShaderMaterial
var lamp: ShaderMaterial
var chassis: Node3D            # 整辆车跟着地面倾斜
var body: Node3D               # 悬挂上面的车身：侧倾、点头、上下
var wheels: Array[Node3D] = [] # 左前、右前、左后、右后（转向节点，里面一层才滚）
var _roll: Array[Node3D] = []
var steer_vis := 0.0           # 前轮转角（弧度，左为正）
var spin_f := 0.0              # 轮子转过的角
var spin_r := 0.0
var lift := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])      # 每个轮子离静止位置多高（悬挂行程）
var lean := Vector3.ZERO       # 车身：x 点头、y 上下、z 侧倾


func build(car_id: String, skin := 0, shadow := true) -> void:
	id = car_id
	def = Tune.of(car_id)
	mat = ShaderMaterial.new()
	mat.shader = SH
	mat.set_shader_parameter("tex", load("res://assets/vehicle/%s.webp" % car_id))
	mat.set_shader_parameter("tall", (def["box"] as Vector3).z)
	set_skin(skin)
	chassis = Node3D.new()
	add_child(chassis)
	body = Node3D.new()
	chassis.add_child(body)
	var base := "res://assets/vehicle/%s_" % car_id
	_add(body, base + "body.res", shadow)
	for i in 4:
		var w := Node3D.new()
		var at: Vector3 = def["wf"] if i < 2 else def["wr"]
		var s := 1.0 if i % 2 == 0 else -1.0
		w.position = Vector3(at.x * s, at.y, at.z)
		chassis.add_child(w)
		var r := Node3D.new()
		w.add_child(r)
		var side := Node3D.new()
		side.rotation.y = 0.0 if s > 0.0 else PI
		r.add_child(side)
		if i != 1 or not def.has("trike"):      # 三轮车（先行者）前面只有正中一个轮子
			_add(side, base + ("wf.res" if i < 2 else "wr.res"), shadow)
		wheels.append(w)
		_roll.append(r)
	_lamps()


func _add(p: Node3D, path: String, shadow: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = load(path) as Mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)


## 两个尾灯、两个大灯的光点：一个网格一次画完
func _lamps() -> void:
	var P := PackedVector3Array()
	var U := PackedVector2Array()
	var C := PackedColorArray()
	var I := PackedInt32Array()
	for q: Array in [[def["tail"], 0.0, 0.17], [def["lamp"], 1.0, 0.16]]:
		var at: Vector3 = q[0]
		for s: float in [1.0, -1.0]:
			var o := P.size()
			var back := float(q[1]) < 0.5
			for k: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				P.append(Vector3(at.x * s + k.x * float(q[2]) * (1.0 if back else -1.0), at.y + k.y * float(q[2]), at.z + (-0.03 if back else 0.03)))
				U.append(Vector2(k.x * 0.5 + 0.5, 0.5 - k.y * 0.5))
				C.append(Color(float(q[1]), 0.0, 0.0))
			I.append_array(PackedInt32Array([o, o + 2, o + 1, o, o + 3, o + 2]))
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = P
	a[Mesh.ARRAY_TEX_UV] = U
	a[Mesh.ARRAY_COLOR] = C
	a[Mesh.ARRAY_INDEX] = I
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	lamp = ShaderMaterial.new()
	lamp.shader = SH_LAMP
	lamp.render_priority = 1
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = lamp
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)


func set_skin(k: int) -> void:
	var sk: Array = def["skins"]
	mat.set_shader_parameter("hue", float(sk[posmod(k, sk.size())]))


func put(nm: StringName, v: Variant) -> void:
	if nm == &"brake" or nm == &"head":
		lamp.set_shader_parameter(nm, v)
	else:
		mat.set_shader_parameter(nm, v)


## 按现在的量摆好（车身姿态、轮子）
func pose(_dt: float) -> void:
	body.rotation = Vector3(lean.x, 0.0, lean.z)
	body.position.y = lean.y
	for i in 4:
		var at: Vector3 = def["wf"] if i < 2 else def["wr"]
		wheels[i].position.y = at.y + lift[i]
		wheels[i].rotation.y = steer_vis if i < 2 else 0.0
		_roll[i].rotation.x = spin_f if i < 2 else spin_r
