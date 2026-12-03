extends Node3D
## 上古传承「赤棘血池」的血池（2026-12-02；设计 _tasks/inherit/chiji_xuechi/DESIGN.md 第三节）—— 场地：本机 kit 建一份（local：池里吸血 / 池刺按它算），
## 对面机器上 remote_fx 的 FX_POOL 建一份同样的（只画；池刺的画面由 FX_POOL_SPIKE 带过去）。
## 画面（熔岩崩拳被打回过「地上贴图不好看」：这里不用平贴图）：方块拼的有厚度的血面（深红面 + 一圈参差立着的血浪边、墨线）+
##   池面上一圈圈往外荡的涟漪 + 一直往上冒的硬边血泡（冒到顶一破）；出现：从中心往外漫开；结束：往里收、淡掉。
## 范围：水平 ≤ r，竖直从池面往下 0.5 米到往上 5 米（浮空打架的人也算在池里）。故意不写 class_name。

const CxFx := preload("res://scripts/inherit/chiji_xuechi/cx_fx.gd")
const Combat := preload("res://scripts/combat.gd")
const PATH := "res://scripts/inherit/chiji_xuechi/cx_pool.gd"
const GROUP := "cx43_pool"
const UP_H := 5.0

var r := 5.0
var life := 5.0
var aw := false
var local := true
var sea := false             # 血海（觉醒 / 终结）：吸血更多
var age := 0.0
var ending := false
var _mi: MeshInstance3D = null
var _m: ShaderMaterial = null
var _bub_t := 0.0
var _rip_t := 0.0
var _end_t := 0.0


static func spawn(ground: Vector3, rad: float, sec: float, aw_on: bool, is_sea: bool, is_local: bool) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var n: Node3D = (load(PATH) as GDScript).new()
	n.set("r", rad)
	n.set("life", sec)
	n.set("aw", aw_on)
	n.set("sea", is_sea)
	n.set("local", is_local)
	n.add_to_group(GROUP)
	n.add_to_group(CxFx.GROUP)
	Vfx.root.add_child(n)
	n.global_position = ground
	return n


static func all(tree: SceneTree, local_only := false) -> Array:
	var out: Array = []
	if tree == null:
		return out
	for n: Node in tree.get_nodes_in_group(GROUP):
		if not is_instance_valid(n) or bool(n.get("ending")):
			continue
		if local_only and not bool(n.get("local")):
			continue
		out.append(n)
	return out


func contains(p: Vector3, br := 0.3) -> bool:
	if ending:
		return false
	var g := global_position
	if Vector2(p.x - g.x, p.z - g.z).length() > r + br:
		return false
	return p.y >= g.y - 0.5 and p.y <= g.y + UP_H + br


func _ready() -> void:
	if not CxFx.ok():
		return
	_m = CxFx.mat(aw, "blood", 0.04)
	_mi = MeshInstance3D.new()
	_mi.mesh = CxFx.pool_mesh()
	_mi.material_override = _m
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	_mi.scale = Vector3(0.1, 1.0, 0.1)
	CxFx.ring(global_position + Vector3.UP * 0.1, Vector3.UP, 0.5, r * 1.2, 0.35, aw)
	Vfx.dust(global_position + Vector3.UP * 0.2, 8 if not Vfx.lite else 4, 3.0, 0.8)
	CxFx.sfx("chip", -6.0, 0.6)


func end_now() -> void:
	if ending:
		return
	ending = true
	_end_t = 0.0


func _bubble() -> void:
	if not CxFx.ok():
		return
	var a := randf() * TAU
	var rr := r * sqrt(randf()) * 0.85
	var p := global_position + Vector3(cos(a) * rr, 0.08, sin(a) * rr)
	var m := CxFx.mat(aw, "blood", 0.01)
	var mi := CxFx._mi(CxFx.drop_mesh(), m)
	var sc := randf_range(0.18, 0.32)
	var wr: WeakRef = weakref(mi)
	mi.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.02), p)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			n.global_transform = Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * sc * minf(t * 3.0, 1.0)), p + Vector3.UP * t * 0.5), 0.0, 1.0, 0.45)
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			n.scale = Vector3.ONE * sc * (1.0 + 0.8 * t)
		CxFx.set_fade(m, 1.0 - t), 0.0, 1.0, 0.1)
	tw.tween_callback(mi.queue_free)


func _process(dt: float) -> void:
	age += Combat.cdt(dt)      # 寿命走战斗时钟（和瘴蚀 / 池刺同一个钟：低帧率、顿帧时不会少算几下）
	if not ending and age >= life:
		end_now()
	if ending:
		_end_t += dt
		var k := clampf(1.0 - _end_t / 0.4, 0.0, 1.0)
		if is_instance_valid(_mi):
			_mi.scale = Vector3(r * (0.6 + 0.4 * k), 1.0, r * (0.6 + 0.4 * k))
		CxFx.set_fade(_m, k)
		if _end_t >= 0.42:
			queue_free()
		return
	# 从中心往外漫开（0.3 秒）+ 血浪边轻轻起伏
	var u := clampf(age / 0.3, 0.0, 1.0)
	var spread := 1.0 - (1.0 - u) * (1.0 - u)
	if is_instance_valid(_mi):
		_mi.scale = Vector3(r * maxf(spread, 0.05), 1.0 + 0.12 * sin(age * 3.0), r * maxf(spread, 0.05))
		_mi.rotation.y = age * 0.15
	if _m != null:
		_m.set_shader_parameter("pulse", 0.06 + 0.06 * sin(age * 2.6))
	# 涟漪 + 血泡
	_rip_t -= dt
	if _rip_t <= 0.0 and u >= 1.0:
		_rip_t = 1.0 if Vfx.lite else 0.6
		CxFx.ring(global_position + Vector3.UP * 0.06, Vector3.UP, r * 0.2, r * 0.95, 0.9, aw)
	_bub_t -= dt
	if _bub_t <= 0.0 and u >= 1.0:
		_bub_t = (0.18 if not Vfx.lite else 0.35) * (6.0 / maxf(r, 3.0))
		_bubble()
