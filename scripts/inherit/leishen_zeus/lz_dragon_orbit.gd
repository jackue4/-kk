extends Node3D
## 雷神宙斯 · 终结「神王裁决」瞄准期间绕身盘旋的雷龙（2026-12-07 用户：「觉醒的大招，旁边改成化龙的龙围绕在身边 + 一点雷电效果」）。
## 借化龙果实的整条神龙（heroes/dragon_body.make_serpent：ShenLong 网格 + 沿脊线弯），觉醒金赤实体；身上不停往外跳细雷弧。
## 本机 lz_final 和远端 remote_fx 共用：自己每帧走，不依赖传承模块（传承被清了它也能把自己收干净）。
##
## 用法（全世界坐标）：
##   var d = LzDragon.make(parent, center, aw)      在 center 周围盘起来（渐显 0.35 秒）
##   d.follow = weakref(node)                       盘旋中心跟着这个节点（缺省固定在 center）
##   d.dive(to, dur)                                 不再盘：龙头加速冲向 to（跟着巨矛下去），到了一闪、炸一道雷、淡掉、自删
##   d.dismiss(dur)                                  原地淡掉、自删（中止用）
##   d.life_cap                                      保险：活过这么多秒自己 dismiss（远端丢包时不留龙）
## 故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const GROUP := "lz48_fx"

const LEN := 14.0              # 龙身多长（米）
const RADIUS := 5.6            # 盘旋半径
const SPIN := 2.1              # 角速度（弧度 / 秒）
const BOB := 1.1               # 上下起伏
const UP_OFF := 0.6            # 盘旋平面比中心高多少
const ZAP_GAP := Vector2(0.05, 0.12)   # 身上跳雷弧的间隔（随机）

var center := Vector3.ZERO
var follow: WeakRef = null
var aw := true
var life_cap := 6.0

var _serp: Node3D = null
var _ang := 0.0
var _t := 0.0
var _mode := 0                 # 0 盘旋 1 俯冲 2 淡掉中
var _d_from := Vector3.ZERO
var _d_to := Vector3.ZERO
var _d_t := 0.0
var _d_dur := 0.3
var _zap_t := 0.0
var _lite := false


static func make(parent: Node, c: Vector3, aw_on := true) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	var n := Node3D.new()
	n.set_script(load("res://scripts/inherit/leishen_zeus/lz_dragon_orbit.gd"))
	n.name = "LzDragonOrbit"
	n.set("center", c)
	n.set("aw", aw_on)
	parent.add_child(n)
	return n


func _ready() -> void:
	add_to_group(GROUP)
	_lite = Vfx.lite
	_ang = randf() * TAU
	_serp = DragonBody.make_serpent(LEN)
	add_child(_serp)
	var h := _head_at(_ang)
	_serp.reset(h, _tangent(_ang))
	_serp.set_look(aw, 0.0)
	_serp.set("swim", 0.8)
	_serp.call("set_near_fade", 1.0, 2.5)
	_serp.call("set_alpha", 0.0)
	_serp.call("fade", 1.0, 0.35, false)
	_serp.call("flash", 1.0, 0.4)
	# 现身：一道从龙头劈到中心的雷 + 一圈光
	IDS.soft("vfx", "bolt", [Vfx.root, h, _center() + Vector3.UP * 0.3, aw, {"width": 0.07, "life": 0.3, "forks": 2, "ends": 1, "smoke": false, "glow": 1.6}])
	IDS.soft("vfx", "flare", [h, 0.9, aw, 0.12])


func _center() -> Vector3:
	if follow != null:
		var f: Variant = follow.get_ref()
		if f is Node3D and is_instance_valid(f) and (f as Node3D).is_inside_tree():
			center = (f as Node3D).global_position + Vector3.UP * 1.0
	return center


func _head_at(a: float) -> Vector3:
	return _center() + Vector3(cos(a) * RADIUS, UP_OFF + sin(a * 1.7 + 0.6) * BOB, sin(a) * RADIUS)


func _tangent(a: float) -> Vector3:
	return Vector3(-sin(a), cos(a * 1.7 + 0.6) * BOB * 1.7 / RADIUS, cos(a)).normalized()


func dive(to: Vector3, dur := 0.3) -> void:
	if _mode != 0 or not _ok():
		return
	_mode = 1
	_d_from = (_serp.call("head_xf") as Transform3D).origin
	_d_to = to
	_d_t = 0.0
	_d_dur = maxf(dur, 0.08)
	_serp.call("flash", 1.2, 0.25)
	_serp.set("swim", 0.25)


func dismiss(dur := 0.3) -> void:
	if _mode == 2:
		return
	_mode = 2
	if _ok():
		_serp.call("fade", 0.0, maxf(dur, 0.05), false)
	var tw := create_tween()
	tw.tween_interval(maxf(dur, 0.05) + 0.05)
	tw.tween_callback(queue_free)


func _ok() -> bool:
	return _serp != null and is_instance_valid(_serp)


func _process(dt: float) -> void:
	if not _ok():
		queue_free()
		return
	_t += dt
	if _t > life_cap and _mode == 0:
		dismiss(0.4)
	match _mode:
		0:
			_ang += SPIN * dt
			var c := _center()
			var h := _head_at(_ang)
			var inward := (Vector3(c.x, h.y, c.z) - h).normalized()
			_serp.call("drive_facing", h, _tangent(_ang), (Vector3.UP + inward * 0.45).normalized())
		1:
			_d_t += dt
			var u := clampf(_d_t / _d_dur, 0.0, 1.0)
			var e := u * u      # 越冲越快
			var h2 := _d_from.lerp(_d_to, e) + Vector3.UP * sin(u * PI) * 2.0
			var fwd := (_d_to - _d_from).normalized()
			_serp.call("drive_facing", h2, fwd, Vector3.UP)
			if u >= 1.0:
				IDS.soft("vfx", "bolt", [Vfx.root, _d_to + Vector3.UP * 18.0, _d_to, aw, {"width": 0.1, "life": 0.35, "forks": 3, "ends": 1, "glow": 1.8}])
				IDS.soft("vfx", "flare", [_d_to + Vector3.UP * 1.0, 1.3, aw, 0.14])
				if _serp.has_method("afterimage"):
					_serp.call("afterimage", Color(0, 0, 0, 0), 0.6, 0.35)
				dismiss(0.25)
				return
	_zap_t -= dt
	if _zap_t <= 0.0:
		_zap_t = randf_range(ZAP_GAP.x, ZAP_GAP.y) * (2.0 if _lite else 1.0)
		_zap()


## 身上跳一道细雷弧：多半是贴着龙身往外乱窜，有时劈回中心（人），偶尔往地上落
func _zap() -> void:
	var p: Vector3 = _serp.call("body_point", randf_range(0.04, 0.9))
	var r := randf()
	var q: Vector3
	var opts := {"width": 0.035, "life": 0.2, "forks": 1, "ends": 0, "smoke": false, "glow": 1.3, "rough": 0.12}
	if r < 0.6:
		var off := Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 1.0), randf_range(-1.0, 1.0))
		q = p + off.normalized() * randf_range(1.0, 2.4)
	elif r < 0.85 or _mode != 0:
		q = _center() + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.6), randf_range(-0.3, 0.3))
		opts["width"] = 0.045
	else:
		q = p + Vector3(randf_range(-2.0, 2.0), -8.0, randf_range(-2.0, 2.0))
		opts["width"] = 0.05
		opts["life"] = 0.26
	IDS.soft("vfx", "bolt", [Vfx.root, p, q, aw, opts])
	if randf() < 0.25:
		_serp.call("flash", 0.45, 0.12)
