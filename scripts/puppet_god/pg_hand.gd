extends Node3D
## 神的一只长爪（2026-12-16，资源库模型 100068 的前臂 + 手，两指一拇）。能脱开身子飞出去：提线、拍、压、弹；也能扣回胳膊上跟着动作走（attach）。故意不写 class_name。
## 节点原点 = 手腕，指尖朝 +Y、掌心朝 +Z。
##   go(位置, 朝向, 快慢)  弹簧跟过去；snap() 立刻到位；pose(姿势名, 秒)；tip(i) 指尖；elbow_pt() 前臂断口（接线用）

const Doll := preload("res://scripts/puppet_god/pg_doll.gd")

## 姿势：[食, 中, 无名, 小, 拇] 弯多少（0 伸直 1 握紧，负 = 后仰）, 张开多少。模型只有两指一拇：食→一指，中 / 无名→二指
const POSES := {
	"rest": [0.16, 0.22, 0.28, 0.34, 0.20, 0.06],
	"hold": [0.30, 0.40, 0.44, 0.46, 0.34, 0.12],        # 提着线
	"lift": [0.06, 0.40, 0.52, 0.60, 0.12, 0.18],        # 提
	"pluck": [0.66, 0.14, 0.20, 0.22, 0.55, 0.14],       # 拨
	"press": [-0.06, -0.08, -0.06, -0.02, -0.1, 0.30],   # 压：爪子撑开
	"grab": [0.78, 0.82, 0.84, 0.86, 0.62, 0.04],        # 抓
	"fist": [0.96, 0.98, 0.98, 1.0, 0.8, 0.0],
	"flick0": [0.90, 0.20, 0.26, 0.30, 0.60, 0.10],      # 弹：扣住
	"flick1": [-0.14, 0.10, 0.18, 0.26, -0.1, 0.18],
	"claw": [0.40, 0.42, 0.42, 0.44, 0.34, 0.30],
	"clap": [-0.02, -0.02, -0.02, 0.0, -0.06, 0.04],
	"limp": [0.34, 0.46, 0.52, 0.56, 0.36, 0.0],
	"harp": [0.20, 0.50, 0.60, 0.30, 0.10, 0.22],
}
## 五个线头 → 模型上哪根指头
const FMAP: Array[int] = [1, 2, 2, 1, 0]

var side := 0                 # 0 = 画面左 / 1 = 画面右（神面朝 +Z，模型的 L 臂正好在画面左）
var unit := 12.5
var skin := "idol"
var doll: RefCounted
var power := 0.0              # 使劲（金焰亮）
var power_goal := 0.0
var wave := 1.0               # 指头自己轻轻动
var shake := 0.0
var vel := Vector3.ZERO
var gpos := Vector3.ZERO
var grot := Quaternion.IDENTITY
var burn := 0.0
var level: Node = null
var host: Node3D = null       # 扣在谁胳膊上（pg_body.gd）
var att := 0.0                # 0 脱手 → 1 扣回胳膊
var att_goal := 0.0

var _sk: Skeleton3D
var _root: Node3D
var _hb := 0                  # 手骨
var _fb := 0                  # 前臂骨
var _fing: Array = []         # 三根指头各三节：[[骨号, 休止旋转, 弯的轴（骨头自己的坐标）, 张开的轴], …]
var _nub: Array[int] = []
var _cbi := Basis.IDENTITY    # 手骨坐标 → 爪子坐标
var _cur: Array[float] = [0.2, 0.2, 0.2, 0.2, 0.2, 0.06]
var _want: Array[float] = [0.2, 0.2, 0.2, 0.2, 0.2, 0.06]
var _rate := 6.0
var _om := 4.0
var _t := 0.0
var _rot := Quaternion.IDENTITY
var _hrest := Quaternion.IDENTITY
var _sp := 1.0                # 两指往哪边转是张开


func _ready() -> void:
	top_level = true
	_root = (load("res://assets/puppet_god/pg_god.glb") as PackedScene).instantiate()
	add_child(_root)
	var s := "L" if side == 0 else "R"
	var ms: Array = []
	for mi: MeshInstance3D in _root.find_children("*", "MeshInstance3D", true, false):
		if str(mi.name) == "claw_" + s.to_lower():
			ms.append(mi)
		else:
			mi.queue_free()
	_sk = _root.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = _root.find_children("*", "AnimationPlayer", true, false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("100100")
	ap.advance(0.0)
	ap.active = false
	_hb = _sk.find_bone("Bip001 %s Hand" % s)
	_fb = _sk.find_bone("Bip001 %s Forearm" % s)
	_hrest = _sk.get_bone_pose_rotation(_hb)
	var ids: Array = []
	for f in 3:
		var a: Array[int] = []
		for k: String in ["", "1", "2"]:
			a.append(_sk.find_bone("Bip001 %s Finger%d%s" % [s, f, k]))
		ids.append(a)
		_nub.append(_sk.find_bone("Bip001 %s Finger%dNub" % [s, f]))
	var o := _sk.get_bone_global_pose(_hb).origin
	var r1 := _sk.get_bone_global_pose(ids[1][0]).origin
	var r2 := _sk.get_bone_global_pose(ids[2][0]).origin
	var y := ((r1 + r2) * 0.5 - o).normalized()
	var cl := (_sk.get_bone_global_pose(_nub[1]).origin + _sk.get_bone_global_pose(_nub[2]).origin) * 0.5 - (r1 + r2) * 0.5
	var z := (cl - y * cl.dot(y)).normalized()      # 指头往哪边蜷，掌心就朝哪边
	var fr := Basis(y.cross(z), y, z)
	_cbi = fr.inverse() * _sk.get_bone_global_pose(_hb).basis.orthonormalized()
	_sp = signf(z.cross(y).dot(r1 - r2))
	for f in 3:
		var row: Array = []
		for k in 3:
			var b: int = ids[f][k]
			var g := _sk.get_bone_global_pose(b)
			var nx := _sk.get_bone_global_pose(ids[f][k + 1] if k < 2 else _nub[f]).origin
			var d := (nx - g.origin).normalized()
			var to := z if f > 0 else ((r1 + r2) * 0.5 + z * 0.4 - g.origin).normalized()
			var ax := d.cross(to).normalized()
			var gi := g.basis.orthonormalized().inverse()
			row.append([b, _sk.get_bone_pose_rotation(b), (gi * ax).normalized(), (gi * z).normalized()])
		_fing.append(row)
	doll = Doll.new()
	doll.call("setup", ms, unit, level, skin, 2.4)
	_apply()


func set_unit(u: float) -> void:
	unit = u
	doll.call("unit", u)


## 换成真身那一身颜色
func reskin(sk2: String) -> void:
	skin = sk2
	var d: Dictionary = Doll.colors(sk2)
	for k: String in d:
		doll.call("put", k, d[k])


func pose(nm: String, sec := 0.35) -> void:
	var p: Array = POSES[nm]
	for i in 6:
		_want[i] = float(p[i])
	_rate = 3.0 / maxf(sec, 0.05)


func go(p: Vector3, b: Basis, om := 4.0) -> void:
	att_goal = 0.0
	gpos = p
	grot = b.orthonormalized().get_rotation_quaternion()
	_om = om


## 扣回 b（pg_body.gd）的胳膊上
func attach(b: Node3D) -> void:
	host = b
	att_goal = 1.0


func snap() -> void:
	if att_goal > 0.5 and host != null:
		att = 1.0
	else:
		att = 0.0
		global_position = gpos
		_rot = grot
	vel = Vector3.ZERO
	for i in 6:
		_cur[i] = _want[i]


## 朝向：指尖往 dir、掌心往 palm
static func facing(dir: Vector3, palm: Vector3) -> Basis:
	var y := dir.normalized()
	var z := (palm - y * palm.dot(y)).normalized()
	return Basis(y.cross(z), y, z)


func tip(i: int) -> Vector3:
	return _sk.global_transform * _sk.get_bone_global_pose(_nub[FMAP[clampi(i, 0, 4)]]).origin


func palm_pos() -> Vector3:
	return global_position + global_basis.y * unit * 0.9 + global_basis.z * unit * 0.2


func wrist_pos() -> Vector3:
	return global_position


func elbow_pt() -> Vector3:
	return _sk.global_transform * _sk.get_bone_global_pose(_fb).origin


func tick(dt: float) -> void:
	_t += dt
	var was := att
	att = move_toward(att, att_goal, dt * (3.2 if att_goal > att else 9.0))
	if host == null or not is_instance_valid(host):
		att = 0.0
	if att <= 0.0 or att_goal < 0.5:
		var n := clampi(int(ceilf(dt / 0.02)), 1, 6)
		var h := dt / float(n)
		for _i in n:
			var acc := (gpos - global_position) * _om * _om - vel * 2.0 * _om
			vel += acc * h
			global_position += vel * h
		_rot = _rot.slerp(grot, 1.0 - exp(-_om * 1.4 * dt))
	power = move_toward(power, power_goal, dt * 4.0)
	shake = maxf(shake - dt * 1.6, 0.0)
	var k := 1.0 - exp(-_rate * dt)
	for i in 6:
		_cur[i] = lerpf(_cur[i], _want[i], k)
	_apply()
	if att_goal > 0.5 and host != null and is_instance_valid(host):
		# 飞回去：越近越贴，扣上之后一丝不差
		var x: Transform3D = host.call("bone_xf", int(host.call("hand_bone", side_bone())))
		var hb := Basis(x.basis) * _cbi.inverse()
		var e := 1.0 if att >= 1.0 else clampf(pow(att, 2.0), 0.0, 1.0)
		global_position = x.origin if e >= 1.0 else global_position.lerp(x.origin, 1.0 - pow(1.0 - e, dt * 60.0))
		_rot = _rot.slerp(hb.get_rotation_quaternion(), e).normalized()
		basis = Basis(_rot)
		vel = Vector3.ZERO
		gpos = global_position
		grot = _rot
		if was < 1.0 and att >= 1.0:
			shake = 0.3


## 在 host 骨架里是第几条胳膊（0 = L 1 = R）
func side_bone() -> int:
	return side


func _apply() -> void:
	var lag := Vector3(clampf(vel.z * 0.0022, -0.3, 0.3), 0.0, clampf(-vel.x * 0.0022, -0.3, 0.3)) * (1.0 - att)
	var sk := Vector3(sin(_t * 61.0), sin(_t * 47.0 + 1.0), sin(_t * 53.0 + 2.0)) * shake * 0.04 * (1.0 - att)
	basis = Basis.from_euler(lag + sk) * Basis(_rot)
	var hs: Skeleton3D = host.call("skeleton") if att > 0.0 and host != null and is_instance_valid(host) else null
	_sk.set_bone_pose_rotation(_hb, _hrest if hs == null else _hrest.slerp(hs.get_bone_pose_rotation(_hb), att))
	for f in 3:
		var c := _cur[4] if f == 0 else (_cur[0] if f == 1 else (_cur[1] + _cur[2]) * 0.5)
		c += wave * 0.035 * sin(_t * (1.1 + 0.13 * float(f)) + float(f) * 1.9)
		for j in 3:
			var e: Array = _fing[f][j]
			var q := (e[1] as Quaternion) * Quaternion(e[2] as Vector3, (clampf(c, -0.3, 1.05) - 0.30) * [1.0, 1.2, 0.8][j])
			if j == 0 and f > 0:
				q = q * Quaternion(e[3] as Vector3, _cur[5] * (1.2 if f == 1 else -1.2) * _sp)
			if hs != null:
				q = q.slerp(hs.get_bone_pose_rotation(int(e[0])), att)
			_sk.set_bone_pose_rotation(int(e[0]), q)
	# 让手骨正好落在节点原点、朝向对上
	_root.transform = Transform3D.IDENTITY
	var rel := _root.global_transform.affine_inverse() * _sk.global_transform * _sk.get_bone_global_pose(_hb)
	var rb := _cbi * rel.basis.orthonormalized().inverse()
	_root.transform = Transform3D(rb.scaled(Vector3.ONE * unit), -(rb * rel.origin) * unit)
	doll.call("put", "t", _t)
	doll.call("put", "power", snappedf(power, 0.01))
	doll.call("put", "burn", burn, true)
