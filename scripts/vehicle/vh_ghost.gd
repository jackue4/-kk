extends Node3D
## VH-01 载具 · 别人开的车（remote_player.gd 看到状态包第 19 位就叫 tick）：车身、轮子、喷口火焰，主角坐在里面。
## 只用状态包里已有的位置 / 速度 / 朝向和空着的那几位（vh_ctl.gd 的 BIT），不加新的网络消息。故意不写 class_name。

const Tune := preload("res://scripts/vehicle/vh_tune.gd")
const Car := preload("res://scripts/vehicle/vh_car.gd")
const Ctl := preload("res://scripts/vehicle/vh_ctl.gd")
const SH_FLAME := preload("res://shaders/vehicle/vh_flame.gdshader")
const NZ := preload("res://assets/nova_fx/nv_noise_a.png")
const BIT := 1 << 19
static var _cone: CylinderMesh

var car: Node3D
var bits := 0
var _pitch := 0.0
var _yr := 0.0
var _yaw := 0.0
var _y := 0.0
var _v := 0.0
var _fk := 0.0
var _t := 0.0
var _fl: Array = []


## r = 木偶、g = 现在那辆（没有 = null）；返回现在那辆
static func tick(r: Node3D, g: Node3D, dt: float) -> Node3D:
	var b := int(r.get("flags"))
	var vis: Node3D = r.get("visual")
	var hero: Node3D = r.get("hero")
	if (b & BIT) == 0:
		if g != null and is_instance_valid(g):
			g.queue_free()
		vis.position = Vector3.ZERO
		vis.scale = Vector3.ONE
		hero.rotation = Vector3.ZERO      # VA-01 飞行器的木偶会把人跟着机身倾
		hero.visible = true
		return null
	if (b & (1 << 27)) != 0:      # VA-01：第 27 位 = 飞行器（scripts/vehicle/va_ghost.gd）
		return (load("res://scripts/vehicle/va_ghost.gd") as GDScript).call("tick", r, g, dt)
	var me := g as Node3D
	if me != null and is_instance_valid(me) and me.has_meta("va"):
		me.queue_free()
		me = null
	if me == null or not is_instance_valid(me):
		me = (load("res://scripts/vehicle/vh_ghost.gd") as GDScript).new()
		r.add_child(me)
		me.set("_yaw", vis.rotation.y + PI)
		me.set("_y", r.global_position.y)
	me.call("_show", r, vis, hero, b, dt)
	return me


func _show(r: Node3D, vis: Node3D, hero: Node3D, b: int, dt: float) -> void:
	var id: String = Tune.ORDER[clampi(((b >> 20) & 3) | (((b >> 24) & 1) << 2), 0, Tune.ORDER.size() - 1)]      # 车型 3 位见 vh_ctl._sync_player
	if car == null or (bits >> 20) & 31 != (b >> 20) & 31:
		if car != null:
			car.queue_free()
		car = Car.new()
		add_child(car)
		car.call("build", id, (b >> 22) & 3, not Vfx.lite)
		_fl.clear()
	bits = b
	_t += dt
	var vel: Vector3 = r.get("_vel")
	_v = lerpf(_v, Vector2(vel.x, vel.z).length(), 1.0 - exp(-8.0 * dt))
	var yaw := vis.rotation.y + PI
	var dy := wrapf(yaw - _yaw, -PI, PI) / maxf(dt, 0.001)
	_yaw = yaw
	_yr = lerpf(_yr, clampf(dy, -3.0, 3.0), 1.0 - exp(-6.0 * dt))
	var rise := (r.global_position.y - _y) / maxf(dt, 0.001)
	_y = r.global_position.y
	_pitch = lerpf(_pitch, clampf(atan2(rise, maxf(_v, 4.0)), -0.4, 0.4) if _v > 2.0 else 0.0, 1.0 - exp(-6.0 * dt))
	var d: Dictionary = car.get("def")
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -_pitch), r.global_position)
	var rad: Vector2 = d["rad"]
	car.set("spin_f", wrapf(float(car.get("spin_f")) + _v / rad.x * dt, -PI, PI))
	car.set("spin_r", wrapf(float(car.get("spin_r")) + _v / rad.y * dt, -PI, PI))
	var drift := (b & (1 << 26)) != 0
	car.set("steer_vis", clampf(_yr * (-0.35 if drift else 0.35), -0.6, 0.6))
	car.set("lean", Vector3(0.0, 0.0, clampf(_yr * _v * 0.004, -0.12, 0.12)))
	_fk = lerpf(_fk, 1.0 if (b & (1 << 25)) != 0 else 0.0, 1.0 - exp(-10.0 * dt))
	car.call("put", &"boost", _fk * 0.55)
	car.call("pose", dt)
	_flames(d)
	if not d.has("seat"):
		hero.visible = false
		return
	hero.visible = true
	var s: float = Ctl.SIT_K
	vis.position = Basis(Vector3.UP, vis.rotation.y) * ((d["seat"] as Vector3) * Vector3(-1.0, 1.0, -1.0))
	vis.scale = Vector3.ONE * s
	hero.rotation = Vector3.ZERO
	Ctl.sit(hero, dt, clampf(_yr * 0.6, -1.0, 1.0), 0.0, 0.0)


func _flames(d: Dictionary) -> void:
	if _fk < 0.03:
		for e: Array in _fl:
			(e[0] as Node3D).visible = false
		return
	if _fl.is_empty():
		if _cone == null:
			_cone = CylinderMesh.new()
			_cone.cap_top = false
			_cone.cap_bottom = false
			_cone.top_radius = 1.0
			_cone.bottom_radius = 1.0
			_cone.height = 1.0
			_cone.radial_segments = 10
			_cone.rings = 6
		for i in 2:
			var m := ShaderMaterial.new()
			m.shader = preload("res://shaders/vehicle/vh_flame_far.gdshader")
			m.set_shader_parameter("nz", NZ)
			var mi := MeshInstance3D.new()
			mi.mesh = _cone
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(car.get("body") as Node3D).add_child(mi)
			_fl.append([mi, m])
	var ex: Vector3 = d["exh"]
	var fr: float = float(d["exr"]) * 1.15
	for i in 2:
		var mi: MeshInstance3D = _fl[i][0]
		mi.visible = true
		# 圆筒的轴是 +y：转成朝车尾
		mi.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled_local(Vector3(fr, 3.2 * _fk, fr)), Vector3(ex.x * (1.0 if i == 0 else -1.0), ex.y, ex.z - 1.6 * _fk))
		(_fl[i][1] as ShaderMaterial).set_shader_parameter("t", _t)
		(_fl[i][1] as ShaderMaterial).set_shader_parameter("power", _fk)
