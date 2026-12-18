extends Node3D
## VA-01 飞行器 · 一架飞行器的样子：机身（vh_body 材质，换涂装 = 转色相）、竹蜻蜓的桨（整件转 + 一张转盘虚影）、驾驶员姿势。
## 只管画；怎么飞在 va_sim.gd。自己开的（va_ctl.gd）和别人开的（va_ghost.gd）都用它。
## 坐标：本节点 = 机身原点（机头 +z、左 +x、机身底 y = 0；竹蜻蜓的原点在桨上，人吊在下面）。姿态由外面直接写 global_transform。
## 驾驶员：主角模型不挂在这里（它属于 Player），每帧由外面按 pilot_xf() 摆过来，再调 pose_hero() 摆四肢。故意不写 class_name。

const Air := preload("res://scripts/vehicle/vh_air.gd")
const T := preload("res://scripts/vehicle/va_tune.gd")
const SH := preload("res://shaders/vehicle/vh_body.gdshader")

var id := ""
var def: Dictionary = {}       # vh_air 的表
var t: Dictionary = {}         # va_tune 的档案
var mat: ShaderMaterial
var body: Node3D               # 机身（姿态之外的小晃动：悬停起伏、受击抖一下）
var mesh: MeshInstance3D
var disc: MeshInstance3D       # 竹蜻蜓：桨转快了的虚影
var _disc_m: ShaderMaterial
var spin := 0.0                # 桨转过的角
var rpm := 0.0                 # 0~1 桨 / 引擎转得多快
var bob := Vector3.ZERO        # 机身相对姿态的额外偏移（悬停起伏）
var swing := Vector2.ZERO      # 吊着的人：钟摆角（x 前后、y 左右）
var _swing_v := Vector2.ZERO
var _t := 0.0
var _lab_hero: Node3D = null   # 小样：直接把人挂上来看


func build(air_id: String, skin := 0, shadow := true) -> void:
	id = air_id
	def = Air.of(air_id)
	t = T.of(air_id)
	mat = ShaderMaterial.new()
	mat.shader = SH
	mat.set_shader_parameter("tex", load("res://assets/vehicle/%s.webp" % air_id))
	mat.set_shader_parameter("tall", (def.get("box", Vector3.ONE) as Vector3).z)
	set_skin(skin)
	body = Node3D.new()
	add_child(body)
	mesh = MeshInstance3D.new()
	mesh.mesh = load("res://assets/vehicle/%s_body.res" % air_id) as Mesh
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh)
	if str(t["cls"]) == "rotor":
		_make_disc()


func set_skin(k: int) -> void:
	var sk: Array = def.get("skins", [0.0])
	mat.set_shader_parameter("hue", float(sk[posmod(k, sk.size())]))


func put(nm: StringName, v: Variant) -> void:
	mat.set_shader_parameter(nm, v)


## 桨转快了：一张半透明的转盘（几道淡淡的弧，跟着转速变实）
func _make_disc() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float k = 0.0;
uniform float ang = 0.0;
uniform vec3 col = vec3(0.55, 0.95, 1.0);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + ang;
	float blade = pow(0.5 + 0.5 * cos(a * 2.0), 6.0);
	float ring = smoothstep(1.0, 0.92, r) * smoothstep(0.08, 0.2, r);
	float al = ring * (0.10 + 0.32 * blade) * k;
	ALBEDO = mix(vec3(1.0), col, 0.6 + 0.4 * r);
	ALPHA = clamp(al, 0.0, 1.0);
}
"""
	_disc_m = ShaderMaterial.new()
	_disc_m.shader = sh
	var q := PlaneMesh.new()
	var b: Vector3 = def["box"]
	q.size = Vector2(b.x * 2.1, b.x * 2.1)
	disc = MeshInstance3D.new()
	disc.mesh = q
	disc.material_override = _disc_m
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.position = Vector3(0.0, b.z * 0.62, 0.0)
	body.add_child(disc)


## 每帧：桨转、机身小晃动、吊着的人荡。acc_f / acc_l = 机身坐标的前后 / 左右加速度（m/s²），hover = 0~1 悬停程度
func pose(dt: float, speed: float, acc_f: float, acc_l: float, k_rpm: float, hover: float) -> void:
	_t += dt
	rpm = lerpf(rpm, k_rpm, 1.0 - exp(-4.0 * dt))
	var cls := str(t["cls"])
	if cls == "rotor":
		# 桨：看得见的转速不超过每帧 70 度（再快就成了倒着转的频闪），快了交给虚影
		spin = wrapf(spin + minf(rpm * 30.0, 18.0) * dt, -PI, PI)
		mesh.rotation.y = spin
		if disc != null:
			_disc_m.set_shader_parameter("k", smoothstep(0.25, 0.9, rpm))
			_disc_m.set_shader_parameter("ang", -spin * 3.0)
		# 人吊在桨下：加速时往后荡、刹车往前荡、转弯往外荡（欠阻尼的弹簧，荡两下才稳）
		var want := Vector2(clampf(acc_f * 0.030, -0.45, 0.45), clampf(-acc_l * 0.030, -0.45, 0.45))
		var h := minf(dt, 0.033)
		_swing_v += ((want - swing) * 26.0 - _swing_v * 3.4) * h
		swing += _swing_v * h
	# 悬停时机身轻轻起伏（越慢越明显），旋翼机多一点
	var amp := (0.06 if cls == "rotor" else 0.035) * hover * (1.0 - clampf(speed / 12.0, 0.0, 1.0))
	bob = Vector3(0.0, sin(_t * 2.1) * amp, 0.0)
	body.position = bob
	body.rotation = Vector3(sin(_t * 1.7) * amp * 0.35, 0.0, sin(_t * 1.3 + 0.7) * amp * 0.5)
	if _lab_hero != null:
		_lab_hero.transform = pilot_local()
		pose_hero(_lab_hero, dt, str(t["pose"]), speed / maxf(float(t["top"]), 1.0), 0.0, 0.0, acc_f)


## 驾驶员相对本节点的变换（朝向和机身一致：主角模型本身面朝 -z，这里转半圈）
func pilot_local() -> Transform3D:
	var s := float(t["pk"])
	var seat: Vector3 = t["seat"]
	var xf := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * s), seat)
	if str(t["cls"]) == "rotor":
		# 吊点在桨轴上：整个人绕吊点荡
		var piv := Basis(Vector3.RIGHT, -swing.x) * Basis(Vector3.BACK, swing.y)
		xf = Transform3D(piv, Vector3.ZERO) * xf
	return body.transform * xf


func pilot_xf() -> Transform3D:
	return global_transform * pilot_local()


## 小样用：把人直接挂上来
func seat_pilot(h: Node3D) -> void:
	add_child(h)
	_lab_hero = h


## 摆四肢。k = 速度 / 极速（0~1+），turn = 转向输入（左正），climb = 爬升输入，af = 前后加速度
## 主角模型的约定（看 vh_ctl.sit）：腿 rotation.x 正 = 往前抬；上身 rotation.x 正 = 往后仰；z 正 = 往左歪
static func pose_hero(h: Node3D, dt: float, kind: String, k: float, turn: float, climb: float, af := 0.0) -> void:
	h.call("animate", dt, 0.0, 0.0, false, false)
	var kk := clampf(k, 0.0, 1.3)
	var tt := float(Time.get_ticks_msec()) * 0.001
	match kind:
		"hang":
			# 吊在竹蜻蜓下：腿自然垂着、跟着速度往后飘、慢慢晃；两手侧平举保持平衡（快了往后收）
			for s: String in ["l", "r"]:
				var sg := 1.0 if s == "l" else -1.0
				var sway := sin(tt * 2.3 + (0.0 if s == "l" else 1.9)) * 0.10 * (1.0 - kk * 0.6)
				(h.get("leg_" + s) as Node3D).rotation = Vector3(-0.10 - 0.45 * kk + sway, 0.0, -0.06 * sg)
				(h.get("shin_" + s) as Node3D).rotation.x = -0.35 - 0.25 * kk
				(h.get("arm_" + s) as Node3D).rotation = Vector3(-0.15 - 0.55 * kk, 0.0, (1.15 - 0.45 * kk) * sg + turn * 0.25)
				(h.get("fore_" + s) as Node3D).rotation.x = 0.25
			(h.get("upper") as Node3D).rotation = Vector3(-0.08 * kk, -turn * 0.12, turn * 0.10)
			(h.get("head") as Node3D).rotation = Vector3(0.05 - climb * 0.12, turn * 0.35, 0.0)
		"stand":
			# 御剑：前后弓步站在剑上、膝盖压低；右手剑指向前，左手背在身后。越快身子越往前压，转弯往弯里压
			(h.get("leg_l") as Node3D).rotation = Vector3(0.42 + 0.08 * kk, 0.0, -0.05)
			(h.get("shin_l") as Node3D).rotation.x = -0.55 - 0.15 * kk
			(h.get("leg_r") as Node3D).rotation = Vector3(-0.30 - 0.06 * kk, 0.0, 0.05)
			(h.get("shin_r") as Node3D).rotation.x = -0.35 - 0.15 * kk
			(h.get("arm_r") as Node3D).rotation = Vector3(1.25 + 0.25 * kk - climb * 0.25, 0.0, -0.12 + turn * 0.25)
			(h.get("fore_r") as Node3D).rotation.x = 0.15
			(h.get("arm_l") as Node3D).rotation = Vector3(-0.55, 0.0, 0.25)
			(h.get("fore_l") as Node3D).rotation.x = 1.55
			(h.get("upper") as Node3D).rotation = Vector3(-0.10 - 0.28 * kk + clampf(af * 0.004, -0.08, 0.08), -turn * 0.18, turn * 0.16)
			(h.get("head") as Node3D).rotation = Vector3(0.15 * kk - climb * 0.15, turn * 0.40, -turn * 0.08)
		_:
			# 坐着：腿往前伸，两手握着操纵杆跟着方向和爬升动；加减速身子被甩一下
			for s: String in ["l", "r"]:
				var sg := 1.0 if s == "l" else -1.0
				(h.get("leg_" + s) as Node3D).rotation = Vector3(1.42, 0.0, -0.10 * sg)
				(h.get("shin_" + s) as Node3D).rotation.x = -0.55
				(h.get("arm_" + s) as Node3D).rotation = Vector3(0.95 + climb * 0.18 + turn * 0.16 * sg, 0.0, 0.18 * sg)
				(h.get("fore_" + s) as Node3D).rotation.x = 0.55
			(h.get("upper") as Node3D).rotation = Vector3(clampf(af * 0.006, -0.12, 0.14), 0.0, clampf(turn * 0.10, -0.14, 0.14))
			(h.get("head") as Node3D).rotation = Vector3(-climb * 0.10, turn * 0.38, turn * 0.06)
