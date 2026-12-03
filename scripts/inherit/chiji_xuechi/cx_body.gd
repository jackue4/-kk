extends Node3D
## 上古传承「赤棘血池」的常驻外形（2026-12-02；设计 _tasks/inherit/chiji_xuechi/DESIGN.md 第二节）—— 挂在 VoxelHero 下（名 CxBody），本机主角和联机木偶同一套：
##   · 荆冠：头顶一圈荆棘冠（0.66 米宽，棘黑 + 骨白刺尖 + 墨线）
##   · 荆棘缠身：两条藤从手腕绕到小臂（螺旋的方截面藤 + 一排外翻的刺）；**血越少刺越长、越亮**（set_rage：刺长 ×(1 + 0.9 m)、发光加 0.6 m）—— 对手看得见它越狂刺越多
##   · 手上一直往下滴血珠（每秒 2 颗，落地一小点红淡掉）；描边血红（觉醒描边在的时候让给它）
##   · 狂化（set_frenzy，m ≥ 0.7 / 远端第 17 位）：刺全亮、滴血加倍、荆冠一圈红光脉动
## 觉醒：set_aw(true) 换血月（更暗的红 + 赤光 + 月白）。故意不写 class_name。

const CxFx := preload("res://scripts/inherit/chiji_xuechi/cx_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "CxBody"
const CROWN_R := 0.33
const VINE_THORNS := 6
const OUTLINE_K := 0.5
const LINE_COL := Color(0.75, 0.06, 0.12)
const LINE_COL_AW := Color(0.92, 0.08, 0.12)

var hero: Node3D = null
var aw := false
var rage := 0.0
var frenzy := false
var _crown: MeshInstance3D = null
var _mat_crown: ShaderMaterial = null
var _mat_vine: ShaderMaterial = null
var _vines: Array = []
var _thorns: Array = []         # [MeshInstance3D, 基础缩放]
var _t := 0.0
var _born := 0.0
var _dying := false
var _drip_t := 0.0
var _line_set := -1.0
var _owner_wr: WeakRef = null


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/chiji_xuechi/cx_body.gd") as GDScript).new()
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


## 一圈螺旋藤（绕 -Y 轴，半径 rr、长 len、转 turns 圈）
static func vine_mesh() -> ArrayMesh:
	return CxFx._cached("vine", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var n := 16
		var rr := 0.11
		var length := 0.42
		var turns := 1.6
		var prev := Vector3(rr, 0.0, 0.0)
		for i in n:
			var t := float(i + 1) / float(n)
			var a := t * TAU * turns
			var p := Vector3(cos(a) * rr, -t * length, sin(a) * rr)
			CxFx._p(st, prev, p, 0.05, 0.05, 0.05, 0.05, Vector3.UP, Vector2(0.15, 0.3), Vector2(0.0, 0.1))
			prev = p
		return st.commit())


func _ready() -> void:
	_mat_crown = CxFx.mat(aw, "thorn", 0.012)
	_mat_vine = CxFx.mat(aw, "thorn", 0.008)
	_build_crown()
	_build_vines()
	CxFx.pulse(self, _mat_crown, 0.6, 0.4)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	if is_instance_valid(_crown):
		_crown.queue_free()
	for v: Variant in _vines:
		if is_instance_valid(v):
			(v as Node).queue_free()


func _build_crown() -> void:
	var head := hero.get("head") as Node3D
	var top := 0.62
	if head == null:
		head = hero
		top = 1.9
	else:
		var m: Dictionary = DragonBody._metrics(hero)
		var hb: AABB = m["head"]
		top = hb.position.y + hb.size.y
	_crown = MeshInstance3D.new()
	_crown.mesh = CxFx.crown_mesh()
	_crown.material_override = _mat_crown
	_crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crown.position = Vector3(0.0, top - 0.04, 0.0)
	_crown.scale = Vector3.ONE * 0.05
	head.add_child(_crown)


## 两条藤：挂在小臂（fore_r / fore_l）上，绕一圈半；外翻六根刺（单独的节点：随血怒变长）
func _build_vines() -> void:
	for jn: String in ["fore_r", "fore_l"]:
		var joint := hero.get(jn) as Node3D
		if joint == null:
			continue
		var v := MeshInstance3D.new()
		v.mesh = vine_mesh()
		v.material_override = _mat_vine
		v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		joint.add_child(v)
		_vines.append(v)
		for k in VINE_THORNS:
			var t := (float(k) + 0.5) / float(VINE_THORNS)
			var a := t * TAU * 1.6
			var p := Vector3(cos(a) * 0.11, -t * 0.42, sin(a) * 0.11)
			var th := MeshInstance3D.new()
			th.mesh = CxFx.thorn_mesh()
			th.material_override = _mat_vine
			th.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var out := Vector3(cos(a), 0.15, sin(a)).normalized()
			var bs := 0.16 + 0.04 * float(k % 2)
			th.transform = Transform3D(CxFx._basis_y(out).rotated(out, 0.6 * float(k)), p)
			th.scale = Vector3.ONE * 0.01
			v.add_child(th)
			_thorns.append([th, bs, out])


# ---------- 给 kit / look 的接口 ----------

func set_aw(on: bool) -> void:
	if on == aw:
		return
	aw = on
	CxFx.apply_pal(_mat_crown, aw, "thorn")
	CxFx.apply_pal(_mat_vine, aw, "thorn")
	CxFx.pulse(self, _mat_crown, 0.6, 0.35)
	_line_set = -1.0


func set_rage(m: float) -> void:
	rage = clampf(m, 0.0, 1.0)


func set_frenzy(on: bool) -> void:
	frenzy = on


func crown_pos() -> Vector3:
	if is_instance_valid(_crown) and _crown.is_inside_tree():
		return _crown.global_position
	return hero.global_position + Vector3.UP * 2.0


func hand_pos(right := true) -> Vector3:
	var hn := hero.get("hand_r" if right else "hand_l") as Node3D
	if hn != null and hn.is_inside_tree():
		return hn.global_position
	return hero.global_position + Vector3.UP * 1.1


## 刺弹一下（反刺 / 出招）
func flare(k := 1.0) -> void:
	CxFx.pulse(self, _mat_vine, 0.5 * k, 0.25)
	for t: Variant in _thorns:
		var th: Node3D = (t as Array)[0]
		if is_instance_valid(th):
			th.set_meta("flare", 1.0)


func detach(fade := 0.25) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		CxFx.set_fade(_mat_crown, f)
		CxFx.set_fade(_mat_vine, f), 1.0, 0.0, maxf(fade, 0.01))
	tw.tween_callback(queue_free)


# ---------- 描边 ----------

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


# ---------- 每帧 ----------

## 一颗血珠从手上滴下去，落地一小点红（硬边，淡掉）
func _drip() -> void:
	if not CxFx.ok():
		return
	var from := hand_pos(randf() < 0.6) + Vector3(randf_range(-0.04, 0.04), -0.08, randf_range(-0.04, 0.04))
	var gy := from.y - 1.4
	var pl := get_tree().get_first_node_in_group("player")
	if pl != null:
		gy = CxFx.HeroFx.floor_y(pl, from)
	if from.y - gy > 6.0:
		gy = from.y - 6.0      # 高空打架：滴不到地上，半路就散
	var m := CxFx.mat(aw, "blood", 0.006)
	var mi := CxFx._mi(CxFx.drop_mesh(), m)
	mi.set_meta("cx43_body", true)
	var sc := randf_range(0.1, 0.15)
	var fall := maxf(from.y - gy, 0.2)
	var dur := sqrt(2.0 * fall / 9.8)
	var wr: WeakRef = weakref(mi)
	mi.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * sc), from)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			n.global_position = from + Vector3.DOWN * 4.9 * t * t, 0.0, dur, dur)
	# 落地：压扁成一小摊，0.5 秒淡掉
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			n.scale = Vector3(sc * (1.0 + 2.2 * t), sc * 0.15, sc * (1.0 + 2.2 * t))
		CxFx.set_fade(m, 1.0 - t * t), 0.0, 1.0, 0.55)
	tw.tween_callback(mi.queue_free)


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt * 2.6, 1.0)
	if _awake_line_busy():
		_line_set = -1.0
	else:
		_set_line(0.0 if _dying else OUTLINE_K * (1.4 if frenzy else 1.0) * _born)
	if is_instance_valid(_crown):
		var cs := CROWN_R * maxf(_born, 0.05) * (1.0 + (0.06 * sin(_t * 9.0) if frenzy else 0.0))
		_crown.scale = Vector3(cs, cs * 0.9, cs)
		_crown.rotation.y = _t * 0.4
	# 刺：长短 / 亮度跟着血怒走（对手看得见）；flare 的那一下弹长再回去
	var glow_k := 3.0 + 2.2 * rage + (1.2 if frenzy else 0.0)
	if _mat_vine != null:
		_mat_vine.set_shader_parameter("glow_k", glow_k)
	for t: Variant in _thorns:
		var arr: Array = t
		var th: Node3D = arr[0]
		if not is_instance_valid(th):
			continue
		var fl := float(th.get_meta("flare", 0.0))
		if fl > 0.0:
			th.set_meta("flare", maxf(fl - dt * 4.0, 0.0))
		var k := float(arr[1]) * (1.0 + 0.9 * rage) * (1.0 + 0.5 * fl) * maxf(_born, 0.05)
		th.scale = Vector3(k * 0.8, k, k * 0.8)
	_drip_t -= dt
	if _drip_t <= 0.0 and _born >= 1.0:
		_drip_t = (lerpf(0.9, 0.4, rage) if not frenzy else 0.25) * (1.6 if Vfx.lite else 1.0)      # 血越少滴得越密（对手看得出）
		_drip()
