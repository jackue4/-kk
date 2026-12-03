extends Node3D
## 飞花遁影（2026-12-02）的常驻外形（身份证；手册第一条）。挂在 VoxelHero 下（名 FdBody），本机和联机木偶同一套，全是虚影：
##   · 墨影随身：走起来每 0.25 秒（手机 0.5）在身后留一道墨黑残影（fd_shade mode 2，0.4 秒淡掉）—— 身后总拖着一两个「影」
##   · 袖口飞花：两手不停飘出梨白花瓣（每秒约 5 片，0.22 米，墨边、墨根）
##   · 背后斜插一枝梨花：一笔墨色的枝（1.1 米，右腰后斜到左肩上方）+ 四朵五瓣梨花面片（头上那枝藏在大头发里看不见，改到背上）
##   · 形态（set_form = 出窍中）：身子裹进一团 2 米的梨白花茧（mode 1，墨边，慢慢转），身边花瓣打转
## 觉醒：set_aw(true) → 花瓣 / 花转血红、残影暗红。部件带 meta fd_part（花影拷贝时跳过）。故意不写 class_name。

const FdFx := preload("res://scripts/inherit/feihua_dunying/fd_fx.gd")

const NODE_NAME := "FdBody"
const GHOST_GAP := 0.2
const DRIFT_GAP := 0.14
const LINE_K := 0.55
const LINE_COL := Color(1.0, 0.55, 0.7)          # 胭脂粉描边（和红线同心的深绯红分开）
const LINE_COL_AW := Color(0.95, 0.15, 0.3)

var hero: Node3D = null
var aw := false
var form := false
var _twig: MeshInstance3D = null
var _flowers: Array = []
var _ring: Array = []                 # 腰间一圈慢转的梨花（站着不动也一眼看得出开了传承）
var _ring_mat: ShaderMaterial = null
var _twig_mat: ShaderMaterial = null
var _fl_mat: ShaderMaterial = null
var _cocoon: MeshInstance3D = null
var _co_mat: ShaderMaterial = null
var _co_k := 0.0
var _t := 0.0
var _born := 0.0
var _gh_t := 0.0
var _dr_t := 0.0
var _last := Vector3.INF
var _dying := false
var ghosts := 0                       # 留过几道残影（自检）
var drifts := 0                       # 飘过几片袖口花（自检）


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/feihua_dunying/fd_body.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("hero", h)
	me.set("aw", aw_on)
	h.add_child(me)
	return me


static func of(h: Node3D) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var n := h.get_node_or_null(NODE_NAME)
	if n is Node3D and is_instance_valid(n) and not bool(n.get("_dying")):
		return n as Node3D
	return null


func _mk(mesh_: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("fd_part", true)
	add_child(mi)
	mi.top_level = true
	return mi


func _ready() -> void:
	_twig_mat = FdFx.shade_mat(aw, 0)
	_fl_mat = FdFx.petal_mat(aw, 1)
	var bx := BoxMesh.new()
	bx.size = Vector3(0.1, 1.0, 0.1)
	_twig = _mk(bx, _twig_mat)
	for k in 4:
		_flowers.append(_mk(FdFx.quad(), _fl_mat))
	# 腰间那圈用深一档的胭脂粉（梨白在白格子地上会看不见）
	_ring_mat = FdFx.petal_mat(aw, 1)
	_ring_tint(aw)
	for k in (5 if Vfx.lite else 7):
		_ring.append(_mk(FdFx.quad(), _ring_mat))
	var sp := SphereMesh.new()
	sp.radius = 0.5
	sp.height = 1.0
	sp.radial_segments = 16
	sp.rings = 10
	_co_mat = FdFx.shade_mat(aw, 1)
	_cocoon = _mk(sp, _co_mat)
	_cocoon.visible = false


func set_aw(on: bool) -> void:
	aw = on
	var p := FdFx.pal(on)
	for m: ShaderMaterial in [_twig_mat, _co_mat]:
		m.set_shader_parameter("col_ink", p["lo"])
		m.set_shader_parameter("col_body", p["mid"])
		m.set_shader_parameter("col_acc", p["acc"])
	_fl_mat.set_shader_parameter("col_body", p["mid"])
	_fl_mat.set_shader_parameter("col_hi", p["hi"])
	_fl_mat.set_shader_parameter("col_acc", p["acc"])
	_ring_tint(on)
	FdFx.burst(_center(), 16, on, 5.0, 0.5)


func _ring_tint(on: bool) -> void:
	if _ring_mat == null:
		return
	_ring_mat.set_shader_parameter("col_body", Color(0.98, 0.58, 0.7) if not on else Color(0.85, 0.1, 0.22))
	_ring_mat.set_shader_parameter("col_hi", Color(1.0, 0.88, 0.92) if not on else Color(1.0, 0.6, 0.66))
	_ring_mat.set_shader_parameter("col_acc", Color(0.75, 0.08, 0.25) if not on else Color(1.0, 0.85, 0.85))


## 形态（出窍中）：花茧裹住身子
func set_form(on: bool) -> void:
	if form == on:
		return
	form = on
	FdFx.burst(_center(), 22, aw, 5.0, 0.6)


func cocoon_k() -> float:
	return _co_k if _cocoon != null and _cocoon.visible else 0.0


func _center() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	return hero.global_position + Vector3.UP * 1.0 * hero.global_basis.y.length()


func _hand(nm: String, alt: String) -> Vector3:
	var h: Variant = hero.get(nm)
	if not (h is Node3D):
		h = hero.get(alt)
	if h is Node3D and is_instance_valid(h):
		return (h as Node3D).global_position
	return _center()


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.35, 1.0)
	var hy := hero.global_basis.y.length()
	var fwd := FdFx.facing_of(hero)
	var side := fwd.cross(Vector3.UP).normalized() if fwd.length_squared() > 0.01 else Vector3.RIGHT
	var vis := hero.is_visible_in_tree()
	# ---- 背后斜插一枝梨花：从右腰后斜到左肩上方（默认镜头在身后，看得见整枝；头上那枝藏在皮肤模型的大头发里看不见，改到背上）----
	var base := hero.global_position + Vector3.UP * 0.7 * hy + side * 0.3 * hy - fwd * 0.32 * hy
	var axis := (Vector3.UP * 0.85 - side * 0.55 - fwd * 0.12).normalized()
	var tl := 1.1 * hy * _born
	var tx := axis.cross(fwd)
	tx = tx.normalized() if tx.length_squared() > 1e-4 else Vector3.RIGHT
	var tb := Basis(tx, axis, tx.cross(axis).normalized())
	_twig.global_transform = Transform3D(tb * Basis.from_scale(Vector3(1.0, maxf(tl, 0.001), 1.0)), base + axis * tl * 0.5)
	_twig.visible = vis
	for k in _flowers.size():
		var fp := base + axis * tl * (0.55 + 0.17 * float(k)) + tx * (0.12 if k % 2 == 0 else -0.12) * hy - fwd * 0.06
		var mi := _flowers[k] as MeshInstance3D
		var s := (0.46 - 0.05 * float(k)) * hy * _born
		mi.global_transform = Transform3D(Basis(Vector3.UP, atan2(fwd.x, fwd.z) + float(k) * 0.7 + sin(_t * 1.3 + float(k)) * 0.15).rotated(side, 0.25).scaled(Vector3.ONE * maxf(s, 0.001)), fp)
		mi.visible = vis
	# ---- 腰间一圈梨花：慢慢转、上下错开，每朵都朝着镜头 ----
	var cam := get_viewport().get_camera_3d()
	var waist := hero.global_position + Vector3.UP * 0.95 * hy
	for k in _ring.size():
		var a := _t * 1.1 + TAU * float(k) / float(_ring.size())
		var p := waist + (side * cos(a) + fwd * sin(a)) * 0.85 * hy + Vector3.UP * (0.12 * sin(a * 2.0 + _t * 1.7)) * hy
		var mi := _ring[k] as MeshInstance3D
		var to_cam := (cam.global_position - p) if cam != null else -fwd
		var bb := Basis.looking_at(-to_cam.normalized() if to_cam.length_squared() > 1e-4 else fwd, Vector3.UP)
		var s2 := 0.44 * hy * _born * (0.9 + 0.1 * sin(_t * 3.0 + float(k)))
		mi.global_transform = Transform3D(bb.rotated(to_cam.normalized(), _t * 0.8 + float(k)).scaled(Vector3.ONE * maxf(s2, 0.001)), p)
		mi.visible = vis
	# ---- 袖口飞花 ----
	_dr_t -= dt
	if _dr_t <= 0.0 and not _dying:
		_dr_t = DRIFT_GAP * (1.8 if Vfx.lite else 1.0)
		FdFx.drift(_hand("hand_r", "fore_r") - Vector3.UP * 0.05, aw, 1)
		FdFx.drift(_hand("hand_l", "fore_l") - Vector3.UP * 0.05, aw, 1)
		drifts += 2
	# ---- 墨影随身：走起来身后留残影 ----
	var feet := hero.global_position
	if _last == Vector3.INF:
		_last = feet
	_gh_t -= dt
	if _gh_t <= 0.0 and not _dying and vis:
		var moved := feet.distance_to(_last)
		_gh_t = GHOST_GAP * (2.0 if Vfx.lite else 1.0)
		if moved > 0.3:
			FdFx.ink_ghost(hero, aw, 0.95, 0.45)
			ghosts += 1
		_last = feet
	# ---- 花茧 ----
	_co_k = move_toward(_co_k, 1.0 if form and not _dying else 0.0, dt / 0.25)
	_cocoon.visible = _co_k > 0.01
	if _cocoon.visible:
		var c := _center()
		var k := _co_k * _co_k * (3.0 - 2.0 * _co_k)
		_cocoon.global_transform = Transform3D(Basis(Vector3.UP, _t * 0.6).scaled(Vector3(1.5 * hy, 2.1 * hy * k, 1.5 * hy)), hero.global_position + Vector3.UP * 1.05 * hy * k)
		_co_mat.set_shader_parameter("alpha", k)
		if randf() < dt * 10.0:
			var a3 := randf() * TAU
			FdFx.drift(c + Vector3(cos(a3) * 1.0, randf_range(-0.8, 0.9), sin(a3) * 1.0) * hy, aw, 1)
	_tick_line(dt)


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	if fade <= 0.0:
		queue_free()
		return
	FdFx.burst(_center(), 16, aw, 4.0, 0.5)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_twig_mat, "shader_parameter/alpha", 0.0, fade)
	tw.tween_property(_fl_mat, "shader_parameter/alpha", 0.0, fade)
	tw.chain().tween_callback(queue_free)


func parts_n() -> int:
	return 1 + _flowers.size() + 1 + _ring.size()


# ---------- 全身描边（照朱砂 zp_body / 佛掌 fz_body：觉醒描边在的时候让给它）----------

var _owner_wr: WeakRef = null
var _line_set := -1.0
var _line_pulse := 0.0


func _find_owner() -> void:
	var n: Node = hero
	for i in 6:
		if n == null:
			break
		if n.get("_awake_fx") != null or n.has_method("awaken_fx"):
			_owner_wr = weakref(n)
			return
		var air: Variant = n.get("air")
		if air is Node and ((air as Node).get("_awake_fx") != null or n is Player):
			_owner_wr = weakref(air)
			return
		n = n.get_parent()


func _awake_line_busy() -> bool:
	var o: Variant = _owner_wr.get_ref() if _owner_wr != null else null
	if o == null or not is_instance_valid(o):
		return false
	var af: Variant = (o as Object).get("_awake_fx")
	if af is Node and is_instance_valid(af) and (af as Node).has_method("strength"):
		return float((af as Node).call("strength")) > 0.001
	return false


func _set_line(k: float) -> void:
	if not is_instance_valid(hero) or not hero.has_method("set_outline"):
		return
	if absf(k - _line_set) < 0.01:
		return
	_line_set = k
	hero.call("set_outline", k, LINE_COL_AW if aw else LINE_COL)


## 描边亮一下（出手 / 现形那一下）
func pulse_line(v := 1.0) -> void:
	_line_pulse = maxf(_line_pulse, v)


func _tick_line(dt: float) -> void:
	if _owner_wr == null:
		_find_owner()
	_line_pulse = maxf(_line_pulse - dt * 2.5, 0.0)
	if _awake_line_busy():
		_line_set = -1.0
		return
	_set_line(0.0 if _dying else (LINE_K + _line_pulse * 0.8) * minf(_born, 1.0))


func _exit_tree() -> void:
	_line_set = -1.0
	_set_line(0.0)
