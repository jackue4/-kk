extends Node3D
## VA-01 飞行器 · 别人开的飞行器（vh_ghost.tick 看到状态包第 27 位就转到这里）：机身、桨、推进光、人在座上 / 吊在桨下。
## 只用状态包里已有的位置 / 速度 / 朝向和第 20~25 位（va_ctl._sync_player），不加新的网络消息。
## 姿态由收到的速度推：爬升 = 抬头、转弯快慢 = 侧倾，和本机的飞行模型同一套比例。故意不写 class_name。

const Air := preload("res://scripts/vehicle/vh_air.gd")
const T := preload("res://scripts/vehicle/va_tune.gd")
const Craft := preload("res://scripts/vehicle/va_craft.gd")

var craft: Node3D
var bits := 0
var _pitch := 0.0
var _bank := 0.0
var _yr := 0.0
var _yaw := 0.0
var _y := 0.0
var _v := 0.0
var _bk := 0.0
var _af := 0.0
var _vprev := 0.0


static func tick(r: Node3D, g: Node3D, dt: float) -> Node3D:
	var vis: Node3D = r.get("visual")
	var me := g
	if me == null or not is_instance_valid(me) or not me.has_meta("va"):
		if me != null and is_instance_valid(me):
			me.queue_free()
		me = (load("res://scripts/vehicle/va_ghost.gd") as GDScript).new()
		me.set_meta("va", true)
		r.add_child(me)
		me.set("_yaw", vis.rotation.y + PI)
		me.set("_y", r.global_position.y)
	me.call("_show", r, vis, r.get("hero"), int(r.get("flags")), dt)
	return me


func _show(r: Node3D, vis: Node3D, hero: Node3D, b: int, dt: float) -> void:
	var id: String = Air.ORDER[clampi((b >> 20) & 3, 0, Air.ORDER.size() - 1)]
	if craft == null or (bits >> 20) & 15 != (b >> 20) & 15:
		if craft != null:
			craft.queue_free()
		craft = Craft.new()
		add_child(craft)
		craft.call("build", id, (b >> 22) & 3, not Vfx.lite)
	bits = b
	var t: Dictionary = craft.get("t")
	var vel: Vector3 = r.get("_vel")
	var hv := Vector2(vel.x, vel.z).length()
	_v = lerpf(_v, vel.length(), 1.0 - exp(-8.0 * dt))
	_af = lerpf(_af, (_v - _vprev) / maxf(dt, 0.001), 1.0 - exp(-6.0 * dt))
	_vprev = _v
	var yaw := vis.rotation.y + PI
	var dy := wrapf(yaw - _yaw, -PI, PI) / maxf(dt, 0.001)
	_yaw = yaw
	_yr = lerpf(_yr, clampf(dy, -3.0, 3.0), 1.0 - exp(-6.0 * dt))
	var w := T.wing_at(t, hv)
	var pt := clampf(atan2(vel.y, maxf(hv, 6.0)), -0.7, 0.7) * w if hv > 3.0 else 0.0
	_pitch = lerpf(_pitch, pt, 1.0 - exp(-6.0 * dt))
	var bmax := float(t["bank"])
	var bt := clampf(_yr * maxf(hv, 4.0) / 9.8, -1.0, 1.0) * bmax * (0.35 + 0.65 * w)
	_bank = lerpf(_bank, bt, 1.0 - exp(-7.0 * dt))
	_y = r.global_position.y
	var bs := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -_pitch) * Basis(Vector3.BACK, -_bank)
	craft.global_transform = Transform3D(bs, r.global_position)
	_bk = lerpf(_bk, 1.0 if (b & (1 << 25)) != 0 else 0.0, 1.0 - exp(-10.0 * dt))
	craft.call("put", &"boost", _bk * 0.6)
	var gc: Color = t["glow"]
	craft.call("put", &"boost_col", Vector3(gc.r, gc.g, gc.b))
	craft.call("pose", dt, _v, _af, -_yr * hv, 0.55 + 0.45 * clampf(_v / float(t["top"]), 0.0, 1.0), 1.0 - w)
	var kind := str(t["pose"])
	if kind == "none":
		hero.visible = false
		return
	hero.visible = true
	var pxf: Transform3D = craft.call("pilot_xf")
	vis.position = pxf.origin - r.global_position
	vis.scale = Vector3.ONE * float(t["pk"])
	hero.rotation = Vector3(_pitch, 0.0, _bank) if kind != "hang" else Vector3.ZERO
	Craft.pose_hero(hero, dt, kind, _v / maxf(float(t["top"]), 1.0), clampf(_yr * 0.6, -1.0, 1.0), clampf(vel.y / 8.0, -1.0, 1.0), _af)
