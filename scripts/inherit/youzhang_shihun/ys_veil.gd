extends Node
## 上古传承「幽瘴噬魂」的屏幕层（2026-12-02；设计 _tasks/inherit/youzhang_shihun/DESIGN.md 第七节）—— 只在本机画，一个就够（挂 Vfx.root，名 YsVeil）。
##   · 遮眼（blind）：对手的本机、他在你的雾里（ys_cloud 远端那份每帧调 blind()）—— 「看不清」不是「看不见」：
##       1. 屏幕边缘一圈三道硬边色带从四边围上来（ys_veil.gdshader，中心 55% 不压；瘴海 40%）；
##       2. 10 / 16 / 26 米三层从里面看的球壳（只画背面、不写深度、照常深度测试）：离他 10 米以内的东西照样清楚，越远蒙得越灰紫 —— 一档一档的硬色阶（动漫风），
##          不读屏幕、不读深度（手机档两层）。描边照常画在上面。
##     0.4 秒渐入渐出（不闪、不全屏、慢变化：memory no-flashing-screen-filters）。不改他的位置、输入、镜头。
##   · 猎手（hunt）：你自己在自己的雾里（kit 每帧调）—— 整屏很淡的一层品红紫 + 四角细暗边，0.3 秒渐入渐出。
## 故意不写 class_name。

const SH := preload("res://assets/inherit/youzhang_shihun/ys_veil.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const PATH := "res://scripts/inherit/youzhang_shihun/ys_veil.gd"
const NODE_NAME := "YsVeil"
const SHELL_R := [10.0, 16.0, 26.0]
const SHELL_A := [0.17, 0.15, 0.15]
const SHELL_COL := Color(0.3, 0.17, 0.38)

var kb := 0.0            # 遮眼现在多浓（自检读）
var kh := 0.0
var hv := 0.0
var blind_time := 0.0    # 遮眼浓于一半的累计秒数（自检 / PvP 实测读）
var _b_t := 9.0
var _hv_t := 9.0
var _h_t := 9.0
var _layer: CanvasLayer = null
var _rect: ColorRect = null
var _m: ShaderMaterial = null
var _shells: Array = []
var _shell_m: Array = []
var _pl_wr: WeakRef = null


static func node(make := true) -> Node:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var n := Vfx.root.get_node_or_null(NODE_NAME)
	if n != null and is_instance_valid(n):
		return n
	if not make:
		return null
	n = (load(PATH) as GDScript).new()
	n.name = NODE_NAME
	Vfx.root.add_child(n)
	return n


## 远端的雾：本机主角在里面（每帧调；0.12 秒没人调就开始退）
static func blind(heavy := false) -> void:
	var n := node()
	if n == null:
		return
	n.set("_b_t", 0.0)
	if heavy:
		n.set("_hv_t", 0.0)


static func hunt() -> void:
	var n := node()
	if n != null:
		n.set("_h_t", 0.0)


static func level() -> float:
	var n := node(false)
	return float(n.get("kb")) if n != null else 0.0


static func hunt_level() -> float:
	var n := node(false)
	return float(n.get("kh")) if n != null else 0.0


func _build() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 3
	add_child(_layer)
	_m = ShaderMaterial.new()
	_m.shader = SH
	_m.set_shader_parameter("noise_tex", NOISE)
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _m
	_layer.add_child(_rect)
	var n := 2 if Vfx.lite else 3
	for i in n:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 24
		sm.rings = 12
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_FRONT
		m.disable_fog = true
		m.albedo_color = Color(SHELL_COL.r, SHELL_COL.g, SHELL_COL.b, 0.0)
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 40.0
		mi.top_level = true
		add_child(mi)
		var rr: float = SHELL_R[i] if not Vfx.lite else [10.0, 20.0][i]
		mi.scale = Vector3.ONE * rr
		_shells.append(mi)
		_shell_m.append(m)


func _local_player() -> Node3D:
	var p: Node3D = _pl_wr.get_ref() as Node3D if _pl_wr != null else null
	if p != null and is_instance_valid(p) and p.is_inside_tree():
		return p
	var n := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	if n is Node3D:
		_pl_wr = weakref(n)
		return n as Node3D
	return null


func _process(dt: float) -> void:
	_b_t += dt
	_hv_t += dt
	_h_t += dt
	kb = move_toward(kb, 1.0 if _b_t < 0.12 else 0.0, dt / 0.4)
	hv = move_toward(hv, 1.0 if _hv_t < 0.12 else 0.0, dt / 0.4)
	kh = move_toward(kh, 1.0 if _h_t < 0.12 else 0.0, dt / 0.3)
	if kb > 0.5:
		blind_time += dt
	var on := kb > 0.001 or kh > 0.001
	if not on:
		if _layer != null:
			_layer.visible = false
			for s: Variant in _shells:
				(s as Node3D).visible = false
		return
	if _layer == null:
		_build()
	_layer.visible = true
	var vs := get_viewport().get_visible_rect().size
	_m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	_m.set_shader_parameter("kb", kb)
	_m.set_shader_parameter("kh", kh)
	_m.set_shader_parameter("heavy", hv)
	var pl := _local_player()
	var c: Vector3 = Vector3.ZERO
	if pl != null:
		c = pl.call("center") if pl.has_method("center") else pl.global_position + Vector3.UP
	for i in _shells.size():
		var s := _shells[i] as MeshInstance3D
		s.visible = kb > 0.001 and pl != null
		s.global_position = c
		var m := _shell_m[i] as StandardMaterial3D
		m.albedo_color.a = float(SHELL_A[i]) * kb * (1.0 + 0.35 * hv)
