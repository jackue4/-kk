extends Node3D
## 珠中游的大水珠（2026-12-02）：罩着人的一颗 2.4 米水泡（cm_pearl 的水泡壁：中间透、看得见里面的人，三档海蓝水壁 + 墨线 + 白高光弧 + 流动的白速度线），
## 跟着人（本机 = 主角；远端 = 木偶，look.set_form 挂）。漂的时候底下拖一串往上冒的小水泡；被打一下晃一晃 + 一圈水花（wobble）；
## 撞墙压扁回弹（squash：0.85 → 1.08 → 1）；破泡 pop()：炸成水花 + 白水珠。故意不写 class_name。

const CmFx := preload("res://scripts/inherit/canghai_mingzhu/cm_fx.gd")
const FnSpray := preload("res://scripts/inherit/feipu_ningshuang/fn_spray.gd")

const SIZE := 2.4

var aw := false
var _who: WeakRef = null
var _m: ShaderMaterial = null
var _mi: MeshInstance3D = null
var _t := 0.0
var _trail_t := 0.0
var _last := Vector3.INF
var _wob := 0.0
var _squash := 1.0
var _dead := false


static func make(who: Node3D, aw_on: bool) -> Node3D:
	if not CmFx.ok() or who == null or not is_instance_valid(who):
		return null
	var me: Node3D = (load("res://scripts/inherit/canghai_mingzhu/cm_bubble.gd") as GDScript).new()
	me.name = "CmBubble"
	me.set("aw", aw_on)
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
	_m = CmFx.pearl_mat(aw, 1, 0.0)
	_mi = CmFx._mi(CmFx.sphere(), _m)
	add_child(_mi)
	_mi.scale = Vector3.ONE * 0.4
	var n := _who_node()
	if n != null:
		global_position = _center(n)
	var tw := _mi.create_tween()
	tw.tween_property(_mi, "scale", Vector3.ONE * SIZE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	CmFx.splash(CmFx.ground(global_position) if global_position.y - CmFx.ground(global_position).y < 3.0 else global_position, 2.0, aw, 0.8)


func set_aw(on: bool) -> void:
	aw = on
	CmFx.set_pearl_pal(_m, on)


## 被打一下：晃一晃 + 一圈水花
func wobble(v := 1.0) -> void:
	_wob = maxf(_wob, v)
	if CmFx.ok():
		CmFx.burst_air(global_position, 1.6, aw)


## 撞墙：压扁再弹回
func squash() -> void:
	var tw := create_tween()
	tw.tween_property(self, "_squash", 0.85, 0.06)
	tw.tween_property(self, "_squash", 1.08, 0.1)
	tw.tween_property(self, "_squash", 1.0, 0.12)
	if CmFx.ok():
		CmFx.burst_air(global_position, 1.4, aw)


func pop() -> void:
	if _dead:
		return
	_dead = true
	if CmFx.ok():
		var g := CmFx.ground(global_position)
		CmFx.burst_air(global_position, 2.4, aw)
		FnSpray.burst(global_position, Vector3.UP, 34, 9.0, 1.0, 0.4, aw, g.y)
		CmFx.foam_crown(global_position - Vector3.UP * 1.0, 1.4, 1.2, aw, 0.0, 12)
	queue_free()


## 平平地收掉（时间到 / 自己出来）：缩一下、一圈水花
func fade() -> void:
	if _dead:
		return
	_dead = true
	if CmFx.ok():
		CmFx.burst_air(global_position, 1.6, aw)
	var tw := create_tween()
	tw.tween_property(_mi, "scale", Vector3.ONE * SIZE * 1.15, 0.12)
	tw.parallel().tween_method(func(v: float) -> void: _m.set_shader_parameter("alpha", v), 1.0, 0.0, 0.18)
	tw.tween_callback(queue_free)


func _process(dt: float) -> void:
	if _dead:
		return
	_t += dt
	var n := _who_node()
	if n == null:
		fade()
		return
	var c := _center(n)
	global_position = c
	_wob = maxf(_wob - dt * 2.5, 0.0)
	_m.set_shader_parameter("wobble", _wob)
	var breathe := 1.0 + 0.025 * sin(_t * 3.0)
	_mi.scale = Vector3(SIZE * breathe / _squash, SIZE * breathe * _squash, SIZE * breathe / _squash) if _mi.scale.x > SIZE * 0.9 else _mi.scale
	# 漂动时底下拖一串往上冒的小水泡
	var spd := c.distance_to(_last) / maxf(dt, 1e-3) if _last != Vector3.INF else 0.0
	_last = c
	_trail_t -= dt
	if _trail_t <= 0.0 and CmFx.ok():
		_trail_t = (0.12 if spd > 2.0 else 0.35) * (1.6 if Vfx.lite else 1.0)
		var s := randf_range(0.18, 0.34)
		var b := CmFx._mi(CmFx.sphere(), _m)
		Vfx.root.add_child(b)
		b.global_position = c - Vector3.UP * SIZE * 0.45 + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6))
		b.scale = Vector3.ONE * s * 0.4
		var tw := b.create_tween()
		tw.set_parallel(true)
		tw.tween_property(b, "scale", Vector3.ONE * s, 0.15)
		tw.tween_property(b, "global_position", b.global_position + Vector3(randf_range(-0.3, 0.3), 1.8, randf_range(-0.3, 0.3)), 0.9).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(b.queue_free)
