extends Node3D
## 红线同心（2026-12-02）的常驻外形（身份证；手册第一条）。挂在 VoxelHero 下（名 HtBody），本机和联机木偶同一套：
##   · 右手腕绕三圈红线（0.1 米粗），线头往身后拖出 2.5 米、绕成一个慢慢飘的大圈（风筝线那样），线头挂一只 0.3 米的金铃（会晃）
##   · 腰间一个同心结（盘长结面片，0.4 米，胭脂红 + 金穗，朝镜头）
##   · 形态（set_form = 连着人）：身后那圈线收起（真正连到对方的那根由 kit / FX_LINK 画）
## 觉醒：set_aw(true) → 线转酒红、圈上多挂两只铃。线带是 ImmediateMesh（每帧按手腕 / 身后的圈重算）。故意不写 class_name。

const HtFx := preload("res://scripts/inherit/hongxian_tongxin/ht_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")

const NODE_NAME := "HtBody"
const LINE_K := 0.55
const LINE_COL := Color(0.95, 0.18, 0.32)        # 胭脂红描边
const LINE_COL_AW := Color(0.75, 0.15, 0.5)

var hero: Node3D = null
var aw := false
var form := false
var _im: ImmediateMesh = null
var _line: MeshInstance3D = null
var _lm: ShaderMaterial = null
var _bells: Array = []
var _bm: ShaderMaterial = null
var _knot: MeshInstance3D = null
var _km: ShaderMaterial = null
var _t := 0.0
var _born := 0.0
var _loop_k := 1.0
var _dying := false
var _last := Vector3.INF
var _ding_acc := 0.0
var dings := 0


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/hongxian_tongxin/ht_body.gd") as GDScript).new()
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


func _quad(m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = HtFx.quad()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.top_level = true
	return mi


func _ready() -> void:
	_im = ImmediateMesh.new()
	_lm = HtFx.mat(aw, 0)
	_lm.set_shader_parameter("flow", 0.4)
	_line = MeshInstance3D.new()
	_line.mesh = _im
	_line.material_override = _lm
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	_line.top_level = true
	_line.global_transform = Transform3D.IDENTITY
	_line.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 2000, 8000))
	_bm = HtFx.mat(aw, 2)
	for k in 3:
		_bells.append(_quad(_bm))
	_km = HtFx.mat(aw, 3)
	_knot = _quad(_km)


func set_aw(on: bool) -> void:
	aw = on
	for m: ShaderMaterial in [_lm, _bm, _km]:
		HtFx.apply_pal(m, on)
	HtFx.sprite(_waist(), 1.0, 1, on, 0.5)


## 形态（连着人）：身后那圈线收起来（连到对方的那根另外画）
func set_form(on: bool) -> void:
	form = on


func _waist() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	return hero.global_position + Vector3.UP * 0.95 * hero.global_basis.y.length()


func _wrist() -> Vector3:
	var hr: Variant = hero.get("hand_r")
	if hr is Node3D and is_instance_valid(hr):
		return (hr as Node3D).global_position
	return _waist() + Vector3.UP * 0.1


func _facing() -> Vector3:
	var p: Node = hero
	for i in 4:
		if p == null:
			break
		var v: Variant = p.get("visual")
		if v is Node3D:
			var f := -(v as Node3D).global_basis.z
			f.y = 0.0
			if f.length_squared() > 1e-5:
				return f.normalized()
		p = p.get_parent()
	var f2 := -hero.global_basis.z
	f2.y = 0.0
	return f2.normalized() if f2.length_squared() > 1e-5 else Vector3.FORWARD


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.4, 1.0)
	var vis := hero.is_visible_in_tree()
	_line.visible = vis
	var hy := hero.global_basis.y.length()
	var fwd := _facing()
	var side := fwd.cross(Vector3.UP).normalized()
	var w := _wrist()
	_loop_k = move_toward(_loop_k, 0.0 if (form or _dying) else 1.0, dt * 3.0)
	# ---- 线：手腕三圈 → 往身后拖 → 身后一个慢慢飘的大圈 → 线头挂铃 ----
	var pts := PackedVector3Array()
	var ax := (w - _waist()).normalized() if w.distance_to(_waist()) > 0.05 else Vector3.DOWN
	var u1 := ax.cross(fwd).normalized() if absf(ax.dot(fwd)) < 0.95 else side
	var u2 := ax.cross(u1).normalized()
	for i in 25:
		var a := TAU * 3.0 * float(i) / 24.0
		pts.append(w + (u1 * cos(a) + u2 * sin(a)) * 0.1 * hy - ax * 0.12 * hy * float(i) / 24.0)
	var c := _waist() - fwd * (1.0 + 0.6 * _loop_k) * hy + Vector3.UP * (0.35 + 0.12 * sin(_t * 1.1)) * hy
	var r := (0.85 * _loop_k + 0.05) * hy
	var start := pts[pts.size() - 1]
	var e0 := c + (side * cos(0.0) - fwd * sin(0.0) * 0.4 + Vector3.UP * sin(0.0) * 0.6) * r
	for i in range(1, 12):
		var u := float(i) / 12.0
		var mid := start.lerp(e0, u) + Vector3.DOWN * 0.25 * hy * sin(u * PI) * _loop_k
		pts.append(mid)
	var spin := _t * 0.6
	var n := 30
	for i in n + 1:
		var a2 := spin + TAU * 0.92 * float(i) / float(n)
		pts.append(c + (side * cos(a2) - fwd * sin(a2) * 0.4 + Vector3.UP * sin(a2) * 0.6) * r + Vector3.UP * 0.08 * sin(_t * 2.3 + float(i) * 0.4))
	HtFx.ribbon(_im, pts, 0.13 * hy * maxf(_born, 0.01))
	# ---- 铃：线头一只（觉醒圈上再挂两只）----
	var tip := pts[pts.size() - 1]
	var bell_s := 0.42 * hy * _born
	(_bells[0] as MeshInstance3D).global_transform = Transform3D(Basis.from_scale(Vector3.ONE * maxf(bell_s, 0.001)), tip + Vector3.DOWN * 0.18 * hy + Vector3(sin(_t * 3.1), 0.0, cos(_t * 2.6)) * 0.05)
	(_bells[0] as MeshInstance3D).visible = vis
	for k in range(1, 3):
		var bi := _bells[k] as MeshInstance3D
		bi.visible = vis and aw
		if bi.visible:
			var p := pts[25 + 11 + int(float(n) * (0.3 + 0.3 * float(k - 1)))]
			bi.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * maxf(bell_s * 0.8, 0.001)), p + Vector3.DOWN * 0.15 * hy)
	# ---- 腰间同心结（朝镜头，挂在左后腰）----
	_knot.visible = vis
	_knot.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.52 * hy * maxf(_born, 0.001)), _waist() - side * 0.32 * hy - fwd * 0.18 * hy + Vector3.UP * 0.05 * sin(_t * 2.0))
	# ---- 走动时铃铛轻轻叮一声 ----
	var feet := hero.global_position
	if _last == Vector3.INF:
		_last = feet
	_ding_acc += feet.distance_to(_last)
	_last = feet
	if _ding_acc > 6.0 and vis and not _dying:
		_ding_acc = 0.0
		dings += 1
		Sfx.play("chip", -22.0, 2.4)
	_tick_line(dt)


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	if fade <= 0.0:
		queue_free()
		return
	var tw := create_tween()
	tw.set_parallel(true)
	for m: ShaderMaterial in [_lm, _bm, _km]:
		tw.tween_property(m, "shader_parameter/alpha", 0.0, fade)
	tw.chain().tween_callback(queue_free)


func parts_n() -> int:
	return 1 + _bells.size() + 1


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
