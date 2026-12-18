extends RefCounted
## 苍鸿（剑）E「无限剑气」脚下的状态量表（一圈，剩多少亮多少；shaders/cg_qi.gdshader 的第 2 种画法）。
## 2026-12-14 晚：剑气本身换成了蓄力剑光那一套（cg_wave.gd + cg_fx.gd，见 kit_canghong3.qi_fx），
## 第二版这里自己画的月牙 / 刃面 / 命中（wave / scar / hit）负责人看完说「还是不好看」，已经删了。
## 故意不写 class_name。

const QI := preload("res://shaders/cg_qi.gdshader")
const M1Fx := preload("res://scripts/heroes/cg_m1_fx.gd")

static func _mat(p: Array, mode := -1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = QI
	m.set_shader_parameter("mode_u", mode)
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("fade", 1.0)      # 要补间的参数先写一遍（没写过的补间会报「没有这个属性」）
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("frac", 1.0)
	m.set_shader_parameter("c0", p[0])
	m.set_shader_parameter("c1", p[1])
	m.set_shader_parameter("c2", p[2])
	m.set_shader_parameter("c3", p[3])
	return m


## 脚下的状态量表：一张平铺的面片（直径 = 2 × radius）。谁建的谁每帧摆位置、写 frac、最后收掉
static func gauge(radius: float, p: Array) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * radius * 2.0
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	mi.material_override = _mat(p, 2.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	return mi


## 载入时预热
static func warm_nodes() -> Array:
	return [gauge(1.0, M1Fx.pal4(Color(0.4, 0.8, 1.0), false))]
