extends Node3D
## 白枭俯冲的拖尾（2026-12-02）：跟着俯冲的人（本机 = 主角；远端 = 发 FX_DIVE 那个人的木偶）飞，只管画 ——
##   每 0.04 秒：身后两道白风痕（速度线，长度按速度）+ 偶尔掉一片羽毛
##   每 5 米（手机 9 米）：一圈立着的破空（法线 = 去向）+ 一片气浪弧
##   owl = 跟着一起扑的巨枭虚影（R / 终结）：每帧摆在人身后上方、朝去向
## stop() 收尾；跟的人没了 / 超时自己收。故意不写 class_name。

const ByFx := preload("res://scripts/inherit/baixiao_yufeng/by_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")

var aw := false
var max_t := 1.5
var owl_span := 0.0
var _who: WeakRef = null
var _t := 0.0
var _acc := 0.0
var _went := 0.0
var _ring_at := 2.0
var _last := Vector3.INF
var _dir := Vector3.DOWN
var _spd := 0.0
var _owl: Node3D = null
var _dead := false
var rings_n := 0


static func make(who: Node3D, aw_on: bool, secs: float, span := 0.0) -> Node3D:
	if not ByFx.ok() or who == null or not is_instance_valid(who):
		return null
	var me: Node3D = (load("res://scripts/inherit/baixiao_yufeng/by_trail.gd") as GDScript).new()
	me.set("aw", aw_on)
	me.set("max_t", secs)
	me.set("owl_span", span)
	me.set("_who", weakref(who))
	Vfx.root.add_child(me)
	return me


func _who_node() -> Node3D:
	var o: Variant = _who.get_ref() if _who != null else null
	if o != null and is_instance_valid(o) and o is Node3D:
		return o as Node3D
	return null


func _center(n: Node3D) -> Vector3:
	if n.has_method("center"):
		return n.call("center")
	return n.global_position + Vector3.UP * 1.0


func _ready() -> void:
	top_level = true
	var n := _who_node()
	if n != null:
		global_position = _center(n)
		_last = global_position
		if owl_span > 0.0:
			var f := ByFx._flat(-(n.get("visual") as Node3D).global_basis.z if n.get("visual") is Node3D else Vector3.FORWARD)
			_owl = ByFx.owl(global_position + Vector3.UP * owl_span * 0.25 - f * owl_span * 0.3, f, owl_span, aw)


func owl_node() -> Node3D:
	return _owl if _owl != null and is_instance_valid(_owl) else null


func stop() -> void:
	if _dead:
		return
	_dead = true
	if _owl != null and is_instance_valid(_owl):
		ByFx.owl_fade(_owl, 0.3)
	_owl = null
	queue_free()


func _exit_tree() -> void:
	if not _dead and _owl != null and is_instance_valid(_owl):
		_owl.queue_free()


func _process(dt: float) -> void:
	if _dead:
		return
	_t += dt
	var n := _who_node()
	if n == null or _t > max_t:
		stop()
		return
	var c := _center(n)
	global_position = c
	if _last != Vector3.INF and dt > 0.0:
		var step := c - _last
		var L := step.length()
		if L > 1e-3:
			_dir = step / L
		_spd = lerpf(_spd, L / dt, 1.0 - exp(-12.0 * dt))
		_went += L
	_last = c
	var p := ByFx.pal(aw)
	if _owl != null and is_instance_valid(_owl):
		var fd := _dir if _spd > 3.0 else ByFx._flat(_dir)
		var up := Vector3.UP if absf(fd.dot(Vector3.UP)) < 0.95 else Vector3.BACK
		var at := c - fd * owl_span * 0.22 + Vector3.UP * owl_span * 0.12
		_owl.global_transform = Transform3D(Basis.looking_at(fd, up).scaled(_owl.global_basis.get_scale()), _owl.global_position.lerp(at, 1.0 - exp(-14.0 * dt)))
	_acc += dt
	if _acc >= 0.04 and _spd > 5.0:
		_acc = 0.0
		var side := _dir.cross(Vector3.UP)
		side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
		var Lk := clampf(_spd * 0.14, 1.5, 6.0)
		for i in (2 if not Vfx.lite else 1):
			var o := side * randf_range(-1.1, 1.1) + Vector3.UP * randf_range(-0.6, 0.9)
			var s := Vfx._streak(c + o - _dir * Lk * 0.6, _dir, Color.WHITE if i == 0 else p["glow"], Lk, 0.06 if i == 0 else 0.04)
			Vfx._fade(s, Vector3(Lk * 1.3, 0.02, 1.0), 0.16)
		if randf() < 0.12:
			ByFx.feathers(c - _dir * 0.8, 1, 0.8, aw, 0.35, 0.5)
	if _went >= _ring_at:
		_ring_at = _went + (5.0 if not Vfx.lite else 9.0)
		rings_n += 1
		if ByFx.cam_d(c) > 5.0:
			CgFx.ring_warp(c + _dir * 1.2, _dir, 2.2, p["main"], 0.34, 0.055)
			if not Vfx.lite:
				CgFx.tear(c + _dir * 0.8, _dir, 1.2, 2.6, 0.38)
