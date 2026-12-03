extends Node3D
## 飞瀑凝霜（2026-12-02）挂在被打的人身上的状态（本机 kit 记账、远端 FX_WET 同一个节点，挂 Vfx.root、跟着宿主走）：
##   湿   腰间一圈流动的水环 + 不停往下滴的方块水珠（「湿」看得见 —— PvP：先出水再进霜）
##   结霜 冻前 0.3 秒：身上先结一层白霜（冰壳从 0 长出来、裂纹发白）—— 预警
##   冻住 冰壳整个罩住（不透明的白霜 + 发光裂缝），到时间炸成冰块
## 宿主 meta "fn29_mark" 存它的 weakref。都没有了就自己删。故意不写 class_name。

const FnFx := preload("res://scripts/inherit/feipu_ningshuang/fn_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const FnSpray := preload("res://scripts/inherit/feipu_ningshuang/fn_spray.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")      # 冰壳 / 霜 / 冰片复用法诀的（12-02 用户点名）
const META := "fn29_mark"

var host_wr: WeakRef = null
var aw := false
var wet_t := 0.0
var warn_t := 0.0
var frz_t := 0.0
var _ring: MeshInstance3D = null
var _shell: MeshInstance3D = null       # 法诀的冰壳（FjFx.ice_block，挂 Vfx.root，每帧跟着宿主）
var _warned := false
var _drip := 0.0
var _t := 0.0


static func of(host: Node3D) -> Node3D:
	if host == null or not is_instance_valid(host) or not host.has_meta(META):
		return null
	var wr: Variant = host.get_meta(META)
	var m: Variant = (wr as WeakRef).get_ref() if wr is WeakRef else null
	if m != null and is_instance_valid(m) and not (m as Node).is_queued_for_deletion():
		return m as Node3D
	return null


static func on(host: Node3D, on_aw: bool) -> Node3D:
	if host == null or not is_instance_valid(host) or not FnFx.ok():
		return null
	var m := of(host)
	if m == null:
		m = (load("res://scripts/inherit/feipu_ningshuang/fn_mark.gd") as GDScript).new()
		m.name = "FnMark"
		m.set("host_wr", weakref(host))
		m.set("aw", on_aw)
		Vfx.root.add_child(m)
		host.set_meta(META, weakref(m))
	return m


static func wet(host: Node3D, secs: float, on_aw: bool) -> void:
	var m := on(host, on_aw)
	if m != null:
		m.call("set_wet", secs)


static func frost_warn(host: Node3D, secs: float, on_aw: bool) -> void:
	var m := on(host, on_aw)
	if m != null:
		m.call("set_warn", secs)


static func freeze(host: Node3D, secs: float, on_aw: bool) -> void:
	var m := on(host, on_aw)
	if m != null:
		m.call("set_freeze", secs)


func _ready() -> void:
	top_level = true
	_ring = FnFx._mi(FnFx.ring(0.62, 0.2), FnFx.water_mat(aw, 0.0, 0.85, 5.0))
	add_child(_ring)
	_ring.visible = false


func set_wet(secs: float) -> void:
	wet_t = maxf(wet_t, secs)


## 结霜预警：脚下一片法诀的霜 + 身上冒冰针（冰壳还没合上）
func set_warn(secs: float) -> void:
	warn_t = maxf(warn_t, secs)
	_warned = true
	var h: Variant = host_wr.get_ref() if host_wr != null else null
	if h != null and is_instance_valid(h):
		var gp := (h as Node3D).global_position
		FjFx.frost(Vector3(gp.x, FnFx.floor_at(gp.x, gp.z), gp.z), 1.2, maxf(secs, 0.1) + 0.3)
		Vfx.glint(global_position, FnFx.pal(aw)["frost"], 1.1)


## 冻住：裹上法诀的冰壳（ice_block）+ 冻住那一下（freeze_fx）
func set_freeze(secs: float) -> void:
	frz_t = maxf(frz_t, secs)
	wet_t = 0.0
	warn_t = 0.0
	var h: Variant = host_wr.get_ref() if host_wr != null else null
	if h == null or not is_instance_valid(h):
		return
	var c := _center(h as Node3D)
	if _shell == null or not is_instance_valid(_shell):
		_shell = FjFx.ice_block(c - Vector3(0.0, 1.15, 0.0), 1.7, 2.3)
	FjFx.freeze_fx(c, false)


func wet_left() -> float:
	return wet_t


func frozen_left() -> float:
	return frz_t


func _process(dt: float) -> void:
	_t += dt
	var h: Variant = host_wr.get_ref() if host_wr != null else null
	var alive := h != null and is_instance_valid(h) and (h as Node3D).is_inside_tree()
	if not alive:
		if _shell != null and is_instance_valid(_shell):
			_break_shell(_shell.global_position + Vector3.UP * 1.1)
		queue_free()
		return
	var hn := h as Node3D
	var c := _center(hn)
	global_position = c
	var was_frz := frz_t > 0.0
	wet_t = maxf(wet_t - dt, 0.0)
	warn_t = maxf(warn_t - dt, 0.0)
	frz_t = maxf(frz_t - dt, 0.0)
	# 湿：腰上一圈水环（慢转）+ 往下滴的水珠
	_ring.visible = wet_t > 0.0 and frz_t <= 0.0
	if _ring.visible:
		_ring.rotation.y += dt * 2.0
		_ring.position = Vector3(0.0, -0.15 + sin(_t * 3.0) * 0.05, 0.0)
		_drip -= dt
		if _drip <= 0.0:
			_drip = 0.35 if Vfx.lite else 0.2
			FnSpray.burst(c + Vector3(randf_range(-0.4, 0.4), -0.3, randf_range(-0.4, 0.4)), Vector3.DOWN, 3, 1.2, 0.3, 0.14, aw)
	# 冻住：冰壳跟着人（冻住的人一般不动；被打飞的照样跟上）
	if _shell != null and is_instance_valid(_shell):
		_shell.global_position = c - Vector3(0.0, 1.15, 0.0)
	if was_frz and frz_t <= 0.0:
		_break_shell(c)
	if wet_t <= 0.0 and warn_t <= 0.0 and frz_t <= 0.0:
		if _shell != null and is_instance_valid(_shell):
			_break_shell(c)
		if hn.has_meta(META):
			hn.remove_meta(META)
		queue_free()


func _center(hn: Node3D) -> Vector3:
	if hn.has_method("aim_point"):
		return hn.call("aim_point")
	if hn.has_method("center"):
		return hn.call("center")
	return hn.global_position + Vector3.UP * 1.1


## 冰壳碎掉（法诀的冰片 + 冰针 + 空间波动）
func _break_shell(c: Vector3) -> void:
	if _shell != null and is_instance_valid(_shell):
		_shell.queue_free()
	_shell = null
	FjFx.fragments(c, "ice", 7 if Vfx.lite else 12, 10.0, 0.45, Vector3.UP * 0.3, 0.55)
	Vfx.space_ring(c, 2.0, FnFx.pal(aw)["ice"], 0.4, 0.05)
	Sfx.play("ice_shatter", -8.0, 1.1)


func _exit_tree() -> void:
	if _shell != null and is_instance_valid(_shell):
		_shell.queue_free()
