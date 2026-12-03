extends Node3D
## 天罗银丝（2026-12-02）缠在人身上的银丝圈：一层「缠」一圈、定身三圈（转着、发亮），跟着目标走。挂在 Vfx.root 下（名 TyWrap）。
## 本机：kit 每次缠层变了调 on(目标, 层数, 定身)；远端：FX_TANGLE 找最近的身体调同一个函数。没人续就 life 秒后自己散。
## 故意不写 class_name。

const TyFx := preload("res://scripts/inherit/tianluo_yinsi/ty_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

const NODE_NAME := "TyWrap"
const META := "ty33_wraps"

var tgt: WeakRef = null
var n := 1
var rooted := false
var aw := false
var life := 4.0
var age := 0.0
var _rings: Array = []
var _mat: ShaderMaterial = null
var _t := 0.0
var _dying := false
var _glow := 0.5


## 给目标挂 / 更新缠圈（k = 0 收掉）
static func on(target: Node3D, k: int, is_root: bool, aw_on: bool, secs := 4.0) -> Node3D:
	if not TyFx.ok() or target == null or not is_instance_valid(target):
		return null
	var reg: Dictionary = Vfx.root.get_meta(META) if Vfx.root.has_meta(META) else {}
	var id := target.get_instance_id()
	var old: Variant = (reg.get(id) as WeakRef).get_ref() if reg.get(id) is WeakRef else null
	if old != null and is_instance_valid(old) and not bool((old as Node).get("_dying")):
		(old as Node).call("set_n", k, is_root, secs)
		return old as Node3D
	if k <= 0:
		return null
	var me: Node3D = (load("res://scripts/inherit/tianluo_yinsi/ty_wrap.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("tgt", weakref(target))
	me.set("aw", aw_on)
	Vfx.root.add_child(me)
	me.call("set_n", k, is_root, secs)
	reg[id] = weakref(me)
	Vfx.root.set_meta(META, reg)
	return me


func _ready() -> void:
	_mat = TyFx.silk_mat(aw)
	for i in 3:
		var mi := TyFx.mesh_node(TyFx.wrap_mesh(), _mat, self)
		mi.top_level = true
		mi.visible = false
		_rings.append(mi)


func set_n(k: int, is_root: bool, secs := 4.0) -> void:
	n = clampi(k, 0, 3)
	rooted = is_root
	life = age + secs
	if n <= 0:
		_die()
	else:
		_glow = 1.0 if is_root else 0.5
		if _mat != null:
			_mat.set_shader_parameter("glow", _glow)


func shown() -> int:
	var c := 0
	for mi: MeshInstance3D in _rings:
		if mi.visible:
			c += 1
	return c


func _die() -> void:
	if _dying:
		return
	_dying = true
	var t: Variant = tgt.get_ref() if tgt != null else null
	if t != null and is_instance_valid(t):
		TyFx.shards(_center(t as Node3D), aw, 0.7)
	queue_free()


func _center(t: Node3D) -> Vector3:
	if Proj.alive(t):
		return Proj.aim_of(t)
	return t.global_position + Vector3.UP * 1.0


func _process(dt: float) -> void:
	age += dt
	_t += dt
	var t: Variant = tgt.get_ref() if tgt != null else null
	if t == null or not is_instance_valid(t) or age >= life:
		_die()
		return
	var tn := t as Node3D
	var c := _center(tn)
	var br := maxf(Proj.body_r(tn), 0.45) * 1.25
	var show := 3 if rooted else n
	if not rooted:
		_glow = maxf(_glow - dt * 2.0, 0.15)
		_mat.set_shader_parameter("glow", _glow)
	for i in 3:
		var mi := _rings[i] as MeshInstance3D
		mi.visible = i < show and tn.is_visible_in_tree()
		var yy := (float(i) - 1.0) * 0.38 if show >= 3 else (float(i) - 0.5 * float(show - 1)) * 0.38
		var tilt := 0.35 * sin(_t * 2.0 + float(i) * 2.1)
		var b := Basis(Vector3.UP, _t * (2.5 + float(i)) * (1.0 if i % 2 == 0 else -1.0)) * Basis(Vector3.RIGHT, tilt)
		var rr := br * (1.0 - 0.12 * absf(yy))
		mi.global_transform = Transform3D(b.scaled(Vector3(rr, 1.0, rr)), c + Vector3.UP * yy)
