extends Node3D
## 天罗银丝（2026-12-02）的一根会动的丝：荡丝的绳（手 → 挂点）、射出去还在飞的丝、牵丝拽人的那根、收网时往回收的丝。挂在 Vfx.root 下（名 TySilk）。
## set_ends(a, b) 每帧改两头；src = 起点跟着一个节点走（远端木偶的手）；life > 0 到点自己断成银屑没掉。
## 故意不写 class_name。

const TyFx := preload("res://scripts/inherit/tianluo_yinsi/ty_fx.gd")

const NODE_NAME := "TySilk"

var aw := false
var w := 0.12
var a := Vector3.ZERO
var b := Vector3.ZERO
var src: WeakRef = null      # 起点跟着它（远端木偶）
var life := -1.0
var age := 0.0
var dying := false
var _mi: MeshInstance3D = null
var _mat: ShaderMaterial = null


static func make(aw_on: bool, width := 0.12) -> Node3D:
	if not TyFx.ok():
		return null
	var me: Node3D = (load("res://scripts/inherit/tianluo_yinsi/ty_silk.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("aw", aw_on)
	me.set("w", width)
	Vfx.root.add_child(me)
	return me


func _ready() -> void:
	_mat = TyFx.silk_mat(aw, true)
	_mi = TyFx.mesh_node(TyFx.strand_mesh(), _mat, self)
	_mi.top_level = true
	_mi.visible = false


func set_ends(pa: Vector3, pb: Vector3) -> void:
	a = pa
	b = pb
	if _mi != null:
		TyFx.place(_mi, a, b, w)


func set_glow(x: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter("glow", x)


func set_aw(on: bool) -> void:
	aw = on
	TyFx.apply_pal(_mat, on)


## 断成一节节没掉
func fade_out(dur := 0.2) -> void:
	if dying:
		return
	dying = true
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void: TyFx.set_fade(_mat, x), 1.0, 0.0, maxf(dur, 0.02))
	tw.tween_callback(queue_free)


## 起点（跟着的节点的手 / 胸口）
static func hand_of(n: Node3D) -> Vector3:
	var h: Variant = n.get("hero")
	if h is Node3D and is_instance_valid(h):
		var hr: Variant = (h as Node3D).get("hand_r")
		if hr is Node3D and is_instance_valid(hr):
			return (hr as Node3D).global_position
	var hr2: Variant = n.get("hand_r")
	if hr2 is Node3D and is_instance_valid(hr2):
		return (hr2 as Node3D).global_position
	if n.has_method("center"):
		return (n.call("center") as Vector3) + Vector3.UP * 0.5
	return n.global_position + Vector3.UP * 1.6


func _process(dt: float) -> void:
	age += dt
	if src != null:
		var n: Variant = src.get_ref()
		if n == null or not is_instance_valid(n):
			fade_out(0.15)
		else:
			set_ends(hand_of(n as Node3D), b)
	if life > 0.0 and age >= life:
		fade_out(0.2)
