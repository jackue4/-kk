extends StaticBody3D
## 飞瀑凝霜（2026-12-02）R「冰瀑天垂」的冰墙：w × h × 0.8 米，实心（collision_layer 1：挡人、挡飞行物 —— spell_projectile 按层 1 打射线），life 秒后碎掉。
## 本机和远端都放一堵（远端的挡他自己的移动；不同步破坏）。不进地形实心登记（level-solid-collision：临时的 StaticBody）。
## 样子：fn_ice 立体冰（白霜面 + 冰裂纹 + 冰川蓝暗边 + 墨线），从帘子里冻出来那一下裂纹整片发白，要碎之前再亮一下。名字 "FnWall"。故意不写 class_name。

const FnFx := preload("res://scripts/inherit/feipu_ningshuang/fn_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const FjFx := preload("res://scripts/fajue/fj_fx.gd")      # 12-02 用户：冰块复用法诀里现成的 —— 墙 = 一排法诀的冰壳晶块
const FjMesh := preload("res://scripts/fajue/fj_mesh.gd")
const D := 0.8

var w := 12.0
var h := 4.0
var life := 4.0
var aw := false
var _m: ShaderMaterial = null
var _vis: Node3D = null
var _t := 0.0
var _broke := false


## c = 墙底中心（地面），f = 墙面法线（朝放招的人那边的反向，= 招的方向）
static func make(c: Vector3, f: Vector3, width: float, height: float, secs: float, on: bool) -> StaticBody3D:
	if not FnFx.ok():
		return null
	var me: StaticBody3D = (load("res://scripts/inherit/feipu_ningshuang/fn_wall.gd") as GDScript).new()
	me.name = "FnWall"
	me.set("w", width)
	me.set("h", height)
	me.set("life", secs)
	me.set("aw", on)
	me.add_to_group("fn29_wall")      # 远端收到「墙碎了」时按位置找（kit.remote_fx 的 FX_WALL roll = -1）
	Vfx.root.add_child(me)
	var fn := Vector3(f.x, 0.0, f.z)
	fn = fn.normalized() if fn.length_squared() > 1e-4 else Vector3.FORWARD
	var x := Vector3.UP.cross(fn).normalized()
	me.global_transform = Transform3D(Basis(x, Vector3.UP, fn), c)
	return me


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, h, D)
	cs.shape = bs
	cs.position = Vector3(0.0, h * 0.5, 0.0)
	add_child(cs)
	# 一排法诀的冰晶块（ice_block：切面晶体 + 墨线，单位约 1 × 1.25 × 1），错开高矮、挤成一堵墙；脚下两簇冰刺
	_m = FjFx.ice_mat(0.5, 0.36)
	var cnt := maxi(int(w / 2.2), 3)
	var holder := Node3D.new()
	holder.name = "Blocks"
	add_child(holder)
	for i in cnt:
		var mi := MeshInstance3D.new()
		mi.mesh = FjMesh.ice_block()
		mi.material_override = _m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		var x := lerpf(-w * 0.5 + 1.1, w * 0.5 - 1.1, float(i) / float(cnt - 1))
		var hk := randf_range(0.85, 1.1)
		mi.position = Vector3(x, 0.0, randf_range(-0.12, 0.12))
		mi.rotation.y = randf() * TAU
		mi.scale = Vector3(2.6, h / 1.25 * hk, 1.6)
	for sx: float in [-1.0, 1.0]:
		var sp := FjFx.spikes(global_position + global_basis.x * sx * w * 0.42, 1.4, 8)
		if sp != null:
			var tws := sp.create_tween()
			tws.tween_interval(maxf(life - 0.1, 0.1))
			tws.tween_callback(func() -> void: FjFx.spikes_break(sp))
	holder.scale = Vector3(1.0, 0.1, 1.0)
	var tw := create_tween()
	tw.tween_property(holder, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tw2 := create_tween()
	tw2.tween_property(_m, "shader_parameter/glow", 0.0, 0.5).from(1.0)
	FjFx.frost(global_position, w * 0.4, life)


func _process(dt: float) -> void:
	_t += dt
	if _broke:
		return
	if life - _t < 0.35:
		_m.set_shader_parameter("glow", 0.6)
	if _t >= life:
		brk()


## 碎掉：一排冰块崩开，碰撞立刻没
func brk() -> void:
	if _broke:
		return
	_broke = true
	collision_layer = 0
	var x := global_basis.x
	var n := 4 if Vfx.lite else 7
	for i in n:
		var p := global_position + x * lerpf(-w * 0.45, w * 0.45, float(i) / float(n - 1)) + Vector3.UP * h * randf_range(0.3, 0.8)
		FnFx.shatter(p, 1.6, aw, 1.0)
	Sfx.play("ice_shatter", -4.0, 0.9)
	var tw := create_tween()
	tw.tween_property(_m, "shader_parameter/fade", 0.0, 0.3)
	tw.tween_callback(queue_free)
