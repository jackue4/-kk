extends "res://scripts/combat/combatant.gd"
## 飞花遁影（2026-12-02）的「花影」：英雄网格按当前姿势拷一份，整体墨黑剪影 + 梨白轮廓 + 一丝胭脂（fd_shade mode 0，虚影，不是实体模型）、
## 两点胭脂眼，身上一直往下掉花瓣。一碰就散（野怪 mob_hit / 被打 _take / 敌人贴到 TOUCH_R 米内 —— kit 判），散的时候炸成一团花瓣。
##   · 本机：kit 管它的位置（闲着站 / 被操控跑 / 换位）、寿命、照招；给野怪当诱饵（raid_mob.decoy：is_alive / center / mob_hit）。不进 combat_foes（自己打不到）
##   · 远端（对面屏幕上）：fd37 的 FX_CLONE 包建 / 挪 / 散（remote = true，朝 _to 插值）。不进对面的索敌（打散它的办法是贴上去：本机那边按距离判「一碰就散」）
## 姿势：凡阶先用拷贝那一刻的定格姿势 + 程序的前倾 / 上下浮 / 出招那一下往前一冲（DESIGN 第十节）。故意不写 class_name。

const FdFx := preload("res://scripts/inherit/feihua_dunying/fd_fx.gd")

var aw := false
var cid := 0
var remote := false
var life := 6.0
var age := 0.0
var ctrl := false                 # 正被操控（出窍）
var vel := Vector3.ZERO
var c_off := Vector3(0.0, 1.0, 0.0)
var hits := 0
var _to := Vector3.INF            # 远端：要追到的位置
var _yaw := 0.0
var _yaw_to := 0.0
var _yaw0 := 0.0                  # 拷贝那一刻源的朝向
var _mat: ShaderMaterial = null
var _body: Node3D = null
var _eyes: Array = []
var _pet_t := 0.0
var _lunge := 0.0
var _gone := false


static func make(src: Node3D, aw_on: bool, sec: float, at_feet: Vector3, face: Vector3, center_off: Vector3, is_remote := false, id := 0) -> Node3D:
	if not FdFx.ok() or src == null or not is_instance_valid(src):
		return null
	var d: Node3D = (load("res://scripts/inherit/feihua_dunying/fd_clone.gd") as GDScript).new()
	d.set("aw", aw_on)
	d.set("life", sec)
	d.set("remote", is_remote)
	d.set("cid", id)
	d.set("c_off", center_off)
	d.set("kind", "clone")
	d.set("hp", 1.0)
	d.set("max_hp", 1.0)
	d.set("body_r", 0.3)
	d.name = "FdClone"
	Vfx.root.add_child(d)
	d.global_position = src.global_position
	d.call("set_foe", false)
	d.call("_build", src)
	d.global_position = at_feet
	d.call("set_face", face, true)
	return d


func _build(src: Node3D) -> void:
	_mat = FdFx.shade_mat(aw, 0)
	var f0 := FdFx.facing_of(src)
	_yaw0 = atan2(-f0.x, -f0.z)
	_yaw = _yaw0
	_yaw_to = _yaw0
	_body = FdFx.mesh_copy(src, _mat, self)
	# 两点胭脂眼（五瓣梨花面片，朝前）
	var em := FdFx.petal_mat(aw, 1)
	for s in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = FdFx.quad()
		mi.material_override = em
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.position = Basis(Vector3.UP, _yaw0) * Vector3(0.11 * s, c_off.y + 0.62, -0.3)
		mi.rotation.y = _yaw0
		mi.scale = Vector3.ONE * 0.16
		_eyes.append(mi)
	FdFx.burst(global_position + c_off, 20, aw, 5.0, 0.5)


func center() -> Vector3:
	return global_position + c_off


func is_alive() -> bool:
	return not _gone and is_inside_tree() and not is_queued_for_deletion()


## 朝向（instant = 当帧转过去）
func set_face(f: Vector3, instant := false) -> void:
	var ff := Vector3(f.x, 0.0, f.z)
	if ff.length_squared() < 1e-4:
		return
	_yaw_to = atan2(-ff.x, -ff.z)
	if instant:
		_yaw = _yaw_to
		rotation.y = _yaw - _yaw0


func face_dir() -> Vector3:
	return Vector3(-sin(_yaw), 0.0, -cos(_yaw))


## 远端：追到这个位置（每 0.15 秒一包，中间插值）
func net_move(p: Vector3, f: Vector3) -> void:
	_to = p
	set_face(f)
	age = 0.0


## 出招那一下：往前一冲 + 亮一下
func cast_flash() -> void:
	_lunge = 1.0
	if _mat != null:
		_mat.set_shader_parameter("flash", 0.9)


func mob_hit(_dmg: float, _dir: Vector3, _mob: Node, _heavy: bool) -> void:
	hits += 1
	scatter()


func _take(_info: Dictionary, _from: Node) -> int:
	if _gone:
		return -1
	hits += 1
	scatter()
	return 0


func _process(dt: float) -> void:
	if _gone:
		return
	age += dt
	if remote:
		if _to != Vector3.INF:
			global_position = global_position.lerp(_to, 1.0 - exp(-12.0 * dt)) if global_position.distance_to(_to) < 30.0 else _to
		if age > life:
			scatter()
			return
	elif not ctrl and age > life:
		scatter()
		return
	_yaw = lerp_angle(_yaw, _yaw_to, 1.0 - exp(-12.0 * dt))
	rotation.y = _yaw - _yaw0
	if _body != null:
		var sp := Vector2(vel.x, vel.z).length()
		_lunge = move_toward(_lunge, 0.0, dt * 5.0)
		_body.position = Vector3(0.0, 0.06 * sin(age * 3.2), 0.0) + Basis(Vector3.UP, _yaw0) * Vector3(0.0, 0.0, -0.5 * _lunge)
		_body.rotation.x = -clampf(sp / 15.0, 0.0, 1.0) * 0.35
	if _mat != null:
		var fl := float(_mat.get_shader_parameter("flash"))
		if fl > 0.0:
			_mat.set_shader_parameter("flash", maxf(fl - dt * 3.0, 0.0))
	# 身上一直往下掉花瓣（跑起来掉得多）
	_pet_t -= dt
	if _pet_t <= 0.0:
		var moving := vel.length() > 2.0 or (remote and _to != Vector3.INF and global_position.distance_to(_to) > 0.3)
		_pet_t = (0.06 if moving else 0.16) * (1.8 if Vfx.lite else 1.0)
		FdFx.drift(center() + Vector3(randf_range(-0.3, 0.3), randf_range(-0.6, 0.5), randf_range(-0.3, 0.3)), aw, 1)


## 散：炸成一团花瓣
func scatter() -> void:
	if _gone:
		return
	_gone = true
	FdFx.burst(center(), 26, aw, 6.5, 0.5, 0.34, 1.0)
	Vfx.space_ring(center(), 1.1, FdFx.pal(aw)["acc"], 0.3, 0.03)
	queue_free()


## 立刻收掉（自检清场）
func clear() -> void:
	_gone = true
	queue_free()
