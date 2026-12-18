extends "res://scripts/puppet_god/pg_rig.gd"
## 真身：法相碎了之后落到台上的那一个。动作全用资源库模型自带的，长爪平时扣在胳膊上（pg_hand.gd 的 attach），出招时脱手飞出去。
## 尾尖在 y = 0，朝 +Z；face(dir) 让它转过去。故意不写 class_name。

## 姿势名 → [动作, 倍速, 从第几秒起, 停在第几秒（-1 = 放完 / 循环）]
const POSES := {
	"idle": ["100100", 1.0, 0.0, -1.0],
	"lift_l": ["100513", 1.0, 0.0, -1.0],
	"lift_r": ["100513", 1.0, 0.0, -1.0],
	"wide": ["100504", 1.6, 0.75, 1.5],
	"close": ["100512", 1.0, 0.0, -1.0],
	"raise": ["100505", 1.0, 0.0, -1.0],
	"down": ["100507", 1.3, 0.0, 0.5],
	"strum": ["100511", 0.65, 0.0, -1.0],
	"swipe": ["100510", 1.2, 0.0, -1.0],
	"spin": ["100508", 1.3, 0.0, -1.0],
	"hurt": ["100107", 1.0, 0.0, -1.0],
	"limp": ["100107", 0.6, 0.0, 0.3],
	"kneel": ["100106", 1.9, 0.9, 2.75],
	"wake": ["100100", 0.8, 0.0, -1.0],
	"free": ["100504", 0.8, 0.6, 1.9],
	"hang": ["100100", 0.6, 0.0, -1.0],
}

var om := 2.6
var yaw := 0.0
var yaw_goal := 0.0
var bob := 1.0
var cur := "idle"
var _dg := 0.0
var _lean := Vector3.ZERO


func _init() -> void:
	unit = 5.0
	skin = "true"
	pivot = Vector3(0.0, 1.1, 0.0)


func pose(nm: String, sec := 0.45) -> void:
	var p: Array = POSES[nm]
	cur = nm
	_dg = {"limp": 0.8, "hang": 1.0, "kneel": 0.3}.get(nm, 0.0)
	act(str(p[0]), float(p[1]), clampf(sec * 0.6, 0.03, 0.4), float(p[2]), float(p[3]))


func snap() -> void:
	global_position = gpos
	vel = Vector3.ZERO
	yaw = yaw_goal


func face(dir: Vector3) -> void:
	yaw_goal = atan2(dir.x, dir.z)


func bone_pos(nm: String) -> Vector3:
	return head_pos() if nm == "head" else bone_at(nm)


func nape() -> Vector3:
	return bone_at("Bone033")


func chest_pos() -> Vector3:
	return gem_pos()


func tick(dt: float) -> void:
	_spring(gpos + Vector3.UP * sin(_t * 1.3) * 0.5 * bob, om, dt)
	yaw = lerp_angle(yaw, yaw_goal, 1.0 - exp(-3.2 * dt))
	droop = move_toward(droop, _dg, dt * 1.6)
	var lv := Basis(Vector3.UP, -yaw) * vel
	_lean = _lean.lerp(Vector3(clampf(lv.z * 0.009, -0.4, 0.4), 0.0, clampf(-lv.x * 0.009, -0.4, 0.4)), 1.0 - exp(-6.0 * dt))
	basis = Basis(Vector3.UP, yaw) * Basis.from_euler(_lean + _shk())
	tick_rig(dt)
