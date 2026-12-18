extends Node3D
## 神的骨架（法相 pg_idol.gd 和真身 pg_body.gd 的底子，2026-12-16 换成资源库模型）。
## 模型 pg_god.glb = 资源库「虚空幻影-迅」100068，拆成 core / claw_l / claw_r 三个网格共一副骨架（_tasks/puppet_god/mk_god.py）。
## 两只长爪平时不画：它们是 pg_hand.gd，能脱开身子飞出去提线、砸人，也能扣回胳膊上跟着动作走。模型朝 -Z，这里转成朝 +Z。故意不写 class_name。

const Doll := preload("res://scripts/puppet_god/pg_doll.gd")
const GLB := "res://assets/puppet_god/pg_god.glb"
const LOOPS := ["100100", "100101", "100505", "100511", "100512", "100513"]

var unit := 17.0
var skin := "idol"
var pivot := Vector3(0.0, 5.0, 0.0)      # 模型里哪一点放在节点原点（模型单位）
var level: Node = null
var doll: RefCounted
var open := true
var glow := 0.0
var glow_goal := 0.3
var crack := 0.0
var crack_goal := 0.0
var burn := 0.0
var free := 0.0                          # 眼里的光：0 被牵着（红）→ 1 自己的（青）
var shake := 0.0
var vel := Vector3.ZERO
var gpos := Vector3.ZERO
var step_fps := 0.0                      # > 0：像木偶一样一格一格动
var droop := 0.0                         # 低头、塌肩 0~1（后颈的线吊着 / 断臂）
var reach: Array = [Vector3.INF, Vector3.INF]      # 两条上臂指着哪（世界点；INF = 照动作）
var reach_k: Array[float] = [0.0, 0.0]
var _root: Node3D
var _sk: Skeleton3D
var _anim: AnimationPlayer
var _loop := ""
var _t := 0.0
var _acc := 0.0
var _arm: Array = []                     # [[上臂骨, 前臂骨, 手骨], …]
var _bend: Array = []                    # 低头用的骨头
var _base := {}
var _hold := -1.0


func _ready() -> void:
	top_level = true
	_root = (load(GLB) as PackedScene).instantiate()
	add_child(_root)
	var ms: Array = []
	for mi: MeshInstance3D in _root.find_children("*", "MeshInstance3D", true, false):
		if str(mi.name).begins_with("claw"):
			mi.visible = false
		else:
			ms.append(mi)
	_sk = _root.find_children("*", "Skeleton3D", true, false)[0]
	_anim = _root.find_children("*", "AnimationPlayer", true, false)[0]
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for s: String in ["L", "R"]:
		_arm.append([_sk.find_bone("Bip001 %s UpperArm" % s), _sk.find_bone("Bip001 %s Forearm" % s), _sk.find_bone("Bip001 %s Hand" % s)])
	_bend = [_sk.find_bone("Bip001 Spine1"), _sk.find_bone("Bip001 Neck"), _sk.find_bone("Bip001 Head")]
	doll = Doll.new()
	doll.call("setup", ms, unit, level, skin, 2.4)
	set_unit(unit)
	act("100100", 1.0, 0.0)
	_anim.advance(0.0)


func set_unit(u: float) -> void:
	unit = u
	_root.transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * u), Basis(Vector3.UP, PI) * -pivot * u)
	doll.call("unit", u)


## 放一段动作；hold_at >= 0 = 放到那一秒就停住
func act(id: String, spd := 1.0, blend := 0.25, from := 0.0, hold_at := -1.0) -> void:
	if not _anim.has_animation(id):
		return
	_loop = id if LOOPS.has(id) and hold_at < 0.0 else ""
	_hold = hold_at
	if _anim.current_animation == id and _loop != "" and _anim.is_playing():
		_anim.speed_scale = spd
		return
	_anim.speed_scale = spd
	_anim.play(id, blend)
	if from > 0.0:
		_anim.seek(from, true)


func length(id: String) -> float:
	return _anim.get_animation(id).length if _anim.has_animation(id) else 1.0


## 骨头的世界变换（转正、去掉缩放）
func bone_xf(i: int) -> Transform3D:
	var g := _sk.global_transform * _sk.get_bone_global_pose(i)
	return Transform3D(g.basis.orthonormalized(), g.origin)


func bone_at(nm: String) -> Vector3:
	return bone_xf(maxi(_sk.find_bone(nm), 0)).origin


func gem_pos() -> Vector3:
	return bone_at("105")


func head_pos() -> Vector3:
	return bone_at("106")


func elbow(h: int) -> Vector3:
	return bone_xf(_arm[h][1]).origin


func hand_bone(h: int) -> int:
	return _arm[h][2]


func skeleton() -> Skeleton3D:
	return _sk


func tick_rig(dt: float) -> void:
	_t += dt
	_acc += dt
	glow = move_toward(glow, glow_goal, dt * 2.0)
	crack = move_toward(crack, crack_goal, dt * 1.2)
	shake = maxf(shake - dt * 1.6, 0.0)
	if step_fps <= 0.0 or _acc >= 1.0 / step_fps:
		for b: int in _base:
			_sk.set_bone_pose_rotation(b, _base[b])
		_anim.advance(_acc)
		_acc = 0.0
		if _hold >= 0.0 and _anim.is_playing() and _anim.current_animation_position >= _hold:
			_anim.seek(_hold, true)
			_anim.pause()
			_hold = -1.0
		elif not _anim.is_playing():
			if _loop != "":
				_anim.play(_loop, 0.0)
			elif _hold < 0.0 and _anim.assigned_animation != "" and _anim.assigned_animation != "100106" and _anim.current_animation_position <= 0.0:
				act("100100", 1.0, 0.3)
		_pose_extra(dt)
	doll.call("put", "t", _t)
	doll.call("put", "open", 1.0 if open else 0.0)
	doll.call("put", "eye_glow", snappedf(glow, 0.01))
	doll.call("put", "crack", snappedf(crack, 0.004))
	doll.call("put", "burn", burn, true)
	doll.call("put", "free", snappedf(free, 0.01))


func _pose_extra(dt: float) -> void:
	_base.clear()
	if droop > 0.01:
		for i in _bend.size():
			_turn(_bend[i], Quaternion(_side(), [0.16, 0.30, 0.34][i] * droop))
	for h in 2:
		var on := (reach[h] as Vector3).is_finite()
		reach_k[h] = move_toward(reach_k[h], 1.0 if on else 0.0, dt * 4.0)
		if reach_k[h] <= 0.01 or not on:
			continue
		var a := _sk.get_bone_global_pose(_arm[h][0]).origin
		var b := _sk.get_bone_global_pose(_arm[h][1]).origin
		var to := (_sk.global_transform.affine_inverse() * (reach[h] as Vector3) - a).normalized()
		_turn(_arm[h][0], Quaternion.IDENTITY.slerp(Quaternion((b - a).normalized(), to), reach_k[h] * 0.85))


## 骨架坐标里的「左右轴」
func _side() -> Vector3:
	return (_sk.global_basis.inverse() * global_basis.x).normalized()


## 在骨架坐标里给一根骨头再转 q（先记下动作写的原值，下一帧还回去）
func _turn(b: int, q: Quaternion) -> void:
	if b < 0:
		return
	if not _base.has(b):
		_base[b] = _sk.get_bone_pose_rotation(b)
	var pa := _sk.get_bone_parent(b)
	var pq := _sk.get_bone_global_pose(pa).basis.get_rotation_quaternion() if pa >= 0 else Quaternion.IDENTITY
	_sk.set_bone_pose_rotation(b, pq.inverse() * q * pq * _sk.get_bone_pose_rotation(b))


func _spring(goal: Vector3, om: float, dt: float) -> void:
	var n := clampi(int(ceilf(dt / 0.02)), 1, 6)
	var h := dt / float(n)
	for _i in n:
		vel += ((goal - global_position) * om * om - vel * 2.0 * om) * h
		global_position += vel * h


func _shk() -> Vector3:
	return Vector3(sin(_t * 57.0), sin(_t * 49.0 + 1.0), sin(_t * 43.0 + 2.0)) * shake * 0.035
