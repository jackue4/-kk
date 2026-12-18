extends "res://scripts/puppet_god/pg_rig.gd"
## 天上的法相：云海上头半截身子，背后一座莲座当背光；两条上臂一直够着那双提线的长爪。
## 被拽下来就碎（burn），剩莲座歪在云里（husk）。故意不写 class_name。

const LOTUS := "res://assets/puppet_god/pg_lotus.glb"
const LU := 74.0                  # 莲座放大多少

var look := Vector3.ZERO          # 朝着哪（世界点）
var look_k := 0.55
var tilt := 0.0
var om := 1.6
var husk := false                 # 真身已经下去了：只剩莲座
var lotus: Node3D
var ldoll: RefCounted
var l_burn := 0.0
var _lm: Node3D
var _la: AnimationPlayer
var _rot := Quaternion.IDENTITY
var _ltilt := 0.0


func _init() -> void:
	unit = 27.0
	skin = "idol"
	pivot = Vector3(0.0, 5.0, -0.5)


func _ready() -> void:
	super()
	lotus = Node3D.new()
	lotus.top_level = true
	add_child(lotus)
	_lm = (load(LOTUS) as PackedScene).instantiate()
	lotus.add_child(_lm)
	_lm.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * LU), Vector3.ZERO)
	ldoll = Doll.new()
	ldoll.call("setup", _lm.find_children("*", "MeshInstance3D", true, false), LU, level, "lotus", 2.0)
	for a: AnimationPlayer in _lm.find_children("*", "AnimationPlayer", true, false):
		_la = a
		_la.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_la.get_animation("100100").loop_mode = Animation.LOOP_LINEAR
		_la.play("100100")
	doll.call("put", "veil", 40.0)
	doll.call("put", "veil_y0", 2.0)
	ldoll.call("put", "veil", 40.0)
	ldoll.call("put", "veil_y0", 2.0)


func snap() -> void:
	global_position = gpos
	vel = Vector3.ZERO
	_place_lotus(1.0)


func flinch() -> void:
	act("100107", 1.0, 0.08)


func _place_lotus(k: float) -> void:
	if husk:
		lotus.global_position = lotus.global_position.lerp(Vector3(-118.0, -92.0, -236.0), k)
		_ltilt = lerpf(_ltilt, 0.42, k)
	else:
		lotus.global_position = global_position + Vector3(0.0, -146.0, -62.0)
		_ltilt = tilt * 0.4
	lotus.basis = Basis(Vector3(0, 0, 1), _ltilt)
	lotus.visible = visible and l_burn < 0.99


func tick(dt: float) -> void:
	_root.visible = not husk
	if not husk:
		_spring(gpos, om, dt)
		var d := look - global_position
		var f := Vector3(0, 0, 1).slerp(d.normalized(), look_k) if d.length_squared() > 1.0 else Vector3(0, 0, 1)
		f.y = maxf(f.y, -0.42)
		f = f.normalized()
		var x := Vector3.UP.cross(f).normalized()
		_rot = _rot.slerp((Basis(x, f.cross(x), f) * Basis(Vector3(0, 0, 1), tilt + 0.02 * sin(_t * 0.5))).get_rotation_quaternion(), 1.0 - exp(-2.6 * dt))
		basis = Basis.from_euler(_shk()) * Basis(_rot)
		tick_rig(dt)
	_place_lotus(1.0 - exp(-0.9 * dt))
	if _la != null and lotus.visible:
		_la.advance(dt)
	ldoll.call("put", "t", _t)
	ldoll.call("put", "burn", l_burn, true)
	ldoll.call("put", "crack", 0.5 if husk else 0.0)
