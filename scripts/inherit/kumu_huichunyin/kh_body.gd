extends Node3D
## 枯木回春印（2026-12-02）的常驻外形（身份证；手册第一条：看不出开了传承 = 打回）。挂在 VoxelHero 下（名 KhBody），本机和联机木偶同一套：
##   · 背后一丛枯枝冠（0.9 米，方块枝干深褐 + 墨线，像一对鹿角），枝头三片 0.25 米的新叶（发光新绿）—— 6 米外看得到背后一丛「鹿角」
##   · 两前臂裹树皮（深褐方块，缝里透新绿光）
##   · 身边慢慢飘落叶（每秒两三片方块叶）
##   · 头顶一圈五片叶 = 春意层数（亮几片 = 几层；远端 FX_SPRING 同步）
##   · 扎根（set_form on）：脚下一圈树根扎进地里（2.5 米散开）、枯枝冠长高到 1.6 米、叶子变多
##   · 觉醒：枝头开桃花、落叶变落花（set_aw）
##   · 身上一圈淡新绿描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
## 故意不写 class_name。

const KhFx := preload("res://scripts/inherit/kumu_huichunyin/kh_fx.gd")

const NODE_NAME := "KhBody"
const OUTLINE_K := 0.5
const SPRING_N := 5
const CROWN_K := 1.4          # 2026-12-02 打磨：枯枝冠放大一圈（0.9 → 1.26 米），6 米外一眼看得到背后一对鹿角

var hero: Node3D = null
var aw := false
var rooted := false
var spring := 0
var _bark: ShaderMaterial = null
var _leafm: ShaderMaterial = null
var _leafd: ShaderMaterial = null
var _flm: ShaderMaterial = null
var _crown: MeshInstance3D = null
var _cleaves: Array = []
var _arms: Array = []
var _sp: Array = []
var _roots: MeshInstance3D = null
var _root_k := 0.0
var _grow := 1.0
var _t := 0.0
var _born := 0.0
var _drop := 0.0
var _dying := false
var _line_set := -1.0
var _line_col := Color(0.42, 0.82, 0.3)
var _owner_wr: WeakRef = null


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/kumu_huichunyin/kh_body.gd") as GDScript).new()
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


func _ready() -> void:
	_bark = KhFx.half_mat(aw, 0)
	_leafm = KhFx.half_mat(aw, 1)
	_leafd = KhFx.half_mat(aw, 1)
	_leafd.set_shader_parameter("glow_k", 0.2)
	_leafd.set_shader_parameter("col_hi", (KhFx.pal(aw)["leaf_lo"] as Color))
	_flm = KhFx.half_mat(true, 2)
	var cm: Array = KhFx.crown_mesh()
	_crown = KhFx.node(cm[0], _bark)
	_crown.name = "KhCrown"
	add_child(_crown)
	_crown.top_level = true
	for i in (cm[1] as Array).size():
		var lf := KhFx.node(KhFx.leaf_mesh(), _leafm)
		_crown.add_child(lf)
		lf.position = (cm[1] as Array)[i]
		lf.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.6, 0.6))
		lf.scale = Vector3.ONE * 0.42
		_cleaves.append(lf)
	for side in 2:
		var b := KhFx.node(KhFx.bark_mesh(), _bark)
		b.name = "KhBark%d" % side
		add_child(b)
		b.top_level = true
		_arms.append(b)
	for i in SPRING_N:
		var s := KhFx.node(KhFx.leaf_mesh(), _leafd)
		s.name = "KhSpring%d" % i
		add_child(s)
		s.top_level = true
		_sp.append(s)
	_roots = KhFx.node(KhFx.roots_mesh(), _bark)
	_roots.name = "KhRoots"
	add_child(_roots)
	_roots.top_level = true
	_roots.visible = false
	_line_col = (KhFx.pal(aw)["main"] as Color)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)


func _hy() -> float:
	return hero.global_basis.y.length() if is_instance_valid(hero) else 1.0


func set_aw(on: bool) -> void:
	var was := aw
	aw = on
	KhFx.apply_pal(_bark, on, 0)
	KhFx.apply_pal(_leafm, on, 1)
	KhFx.apply_pal(_leafd, on, 1)
	_leafd.set_shader_parameter("glow_k", 0.2)
	_leafd.set_shader_parameter("col_hi", (KhFx.pal(on)["leaf_lo"] as Color))
	# 觉醒：枝头开桃花（叶换成方块花）
	for lf: Variant in _cleaves:
		if is_instance_valid(lf):
			(lf as MeshInstance3D).mesh = KhFx.flower_mesh() if on else KhFx.leaf_mesh()
			(lf as MeshInstance3D).material_override = _flm if on else _leafm
	_line_col = (KhFx.pal(on)["main"] as Color)
	_line_set = -1.0
	if was != on:
		KhFx.leaves(_head(), on, 10, 4.0)


func set_rooted(on: bool) -> void:
	rooted = on


func set_spring(n: int) -> void:
	var was := spring
	spring = clampi(n, 0, SPRING_N)
	for i in SPRING_N:
		(_sp[i] as MeshInstance3D).material_override = _leafm if i < spring else _leafd
	if spring > was and is_instance_valid(hero):
		KhFx.rising_leaves(_head(), aw, 2)


func _head() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var hd := hero.get("head") as Node3D
	if hd != null:
		return hd.global_position
	return hero.global_position + Vector3.UP * 1.6 * _hy()


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.45, 1.0)
	_root_k = move_toward(_root_k, 1.0 if rooted else 0.0, dt / 0.25)
	_grow = lerpf(_grow, 1.0 + 0.75 * _root_k, minf(1.0, dt * 6.0))
	var vis := hero.is_visible_in_tree()
	var hy := _hy()
	var fwd := KhFx.facing_of(hero)
	var side := fwd.cross(Vector3.UP).normalized() if fwd.length_squared() > 0.01 else Vector3.RIGHT
	# 枯枝冠：后背上方（往后倒一点，从身后的镜头看是一对鹿角）
	var up := hero.get("upper") as Node3D
	var base := (up.global_position if up != null else hero.global_position + Vector3.UP * 1.0 * hy) + Vector3.UP * 0.3 * hy - fwd * 0.22 * hy
	var axis := (Vector3.UP - fwd * 0.25).normalized()
	var bb := Basis(side, axis, side.cross(axis).normalized()).rotated(fwd, sin(_t * 1.6) * 0.04)
	_crown.global_transform = Transform3D(bb * Basis.from_scale(Vector3.ONE * hy * _born * _grow * CROWN_K), base)
	_crown.visible = vis
	for i in _cleaves.size():
		var lf := _cleaves[i] as MeshInstance3D
		lf.scale = Vector3.ONE * (0.42 + 0.1 * _root_k) * (1.0 + 0.06 * sin(_t * 3.0 + float(i)))
	# 树皮臂铠：挂前臂
	for k in 2:
		var arm := _arms[k] as MeshInstance3D
		var fa := hero.get("fore_r" if k == 0 else "fore_l") as Node3D
		if fa == null:
			fa = hero.get("hand_r" if k == 0 else "hand_l") as Node3D
		arm.visible = vis and fa != null
		if fa != null:
			var ab := fa.global_basis.orthonormalized()
			arm.global_transform = Transform3D(ab * Basis.from_scale(Vector3(0.42, 0.5, 0.42) * hy * _born), fa.global_position - ab.y * 0.22 * hy)
	# 春意：头顶一圈五片叶（亮几片 = 几层）
	var hc := _head() + Vector3.UP * 0.55 * hy
	for i in SPRING_N:
		var a := _t * 1.3 + TAU * float(i) / float(SPRING_N)
		var s := _sp[i] as MeshInstance3D
		s.visible = vis and _born > 0.3
		var o := Vector3(cos(a), 0.0, sin(a)) * 0.42 * hy
		s.global_transform = Transform3D(Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, -1.0) * Basis.from_scale(Vector3.ONE * (0.32 if i < spring else 0.22) * hy), hc + o)
	# 扎根：脚下一圈树根
	_roots.visible = vis and _root_k > 0.02
	if _roots.visible:
		var g := hero.global_position
		var fy := KhFx.floor_at(g.x, g.z)
		var gp := Vector3(g.x, fy + 0.02, g.z) if g.y - fy < 1.2 else g + Vector3.DOWN * 0.1
		# 树根「抓地」：半径一收一放（像在往地里扎紧），高度跟着鼓一下
		var grip := 1.0 + 0.05 * sin(_t * 4.2)
		var rk := 2.5 * _root_k * grip
		_roots.global_transform = Transform3D(Basis(Vector3.UP, _t * 0.05) * Basis.from_scale(Vector3(rk, (1.2 + 0.4 * _root_k) * (2.0 - grip), rk) * hy), gp)
	# 落叶（每秒两三片；扎根中多一点）
	_drop -= dt
	if _drop <= 0.0 and vis:
		_drop = randf_range(0.3, 0.5) * (0.6 if rooted else 1.0) * (1.6 if Vfx.lite else 1.0)
		KhFx.leaves(base + Vector3.UP * 0.6 * hy * _grow, aw, 1, 1.0)
	_tick_line()


# ---------- 描边（照 zp_body / fz_body：觉醒描边在的时候让给它）----------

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
	hero.call("set_outline", k, _line_col)


func _tick_line() -> void:
	if _awake_line_busy():
		_line_set = -1.0
		return
	_set_line(0.0 if _dying else OUTLINE_K * _born)


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	_set_line(0.0)
	KhFx.leaves(_head(), aw, 8, 3.0)
	if fade <= 0.0:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void:
		KhFx.set_fade(_bark, x)
		KhFx.set_fade(_leafm, x)
		KhFx.set_fade(_leafd, x), 1.0, 0.0, fade)
	tw.tween_callback(queue_free)


func parts_ok() -> bool:
	return is_instance_valid(_crown) and _cleaves.size() >= 3 and _arms.size() == 2 and _sp.size() == SPRING_N


func crown_h() -> float:
	return 0.9 * _grow * _hy() * CROWN_K


func roots_on() -> bool:
	return is_instance_valid(_roots) and _roots.visible
