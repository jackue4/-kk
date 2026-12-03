extends Node3D
## 离火葫芦（2026-12-02；设计 _tasks/inherit/lihuo_hulu/DESIGN.md 第二节）的常驻外形 —— 身份证：右手握一只琥珀葫芦，葫芦嘴一直冒一缕火。
## 挂在 VoxelHero 下（名 LhGourd），本机主角（kit_lihuo_hulu.on_fruit_begin）和联机木偶（look_lihuo_hulu.attach_half）同一套：
##   · 葫芦（lh_fx.gourd_mesh，0.75 米 × 1.15）挂在 hand_r 下：手的 -Y = 指尖 = 葫芦嘴方向（喷火的姿势右臂前伸 = 嘴朝前）
##   · 葫芦嘴上一缕火舌（世界里朝上、跟着火候变大 / 过热灭掉）
##   · 火候 = 葫芦颜色：set_heat(档, k) —— 0 平时琥珀；1 真火态（≥ 70）葫芦烧红、身上裂出发光的火纹、嘴里的火变大；2 过热（葫芦发黑、火灭、冒墨烟）
##   · 背后一圈三颗小火珠慢转（0.25 米）；身上一圈赤红描边（觉醒描边在的时候让给它）
##   · set_spray(true) = 喷火中（嘴前的火更大、葫芦往前一顶）；swell(k) = 三昧真火的前摇（葫芦鼓起来）
## 觉醒：set_aw(true) 火换三昧真火（蓝白）。故意不写 class_name。

const LhFx := preload("res://scripts/inherit/lihuo_hulu/lh_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "LhGourd"
const GROUP := "lh13_gourd"
const GOURD_K := 1.4          # 葫芦网格 0.75 米 × 1.4 ≈ 1.05 米：6 米外一眼认得出（1.15 时截图里只是手边一小团橙）
const BEAD_N := 3
const BEAD_R := 0.7          # 火珠绕圈半径
const BEAD_K := 0.13         # 火珠网格缩放（≈ 0.25 米）
const OUTLINE_K := 0.5
const LINE_COL := Color(1.0, 0.36, 0.1)
const LINE_COL_AW := Color(0.45, 0.72, 1.0)
const RED := Color(1.0, 0.3, 0.08)
const CHAR := Color(0.2, 0.17, 0.16)

var hero: Node3D = null
var aw := false
var _mat: ShaderMaterial = null
var _cmat: ShaderMaterial = null
var _fmat: ShaderMaterial = null
var _gourd: MeshInstance3D = null
var _crack: MeshInstance3D = null
var _flame: MeshInstance3D = null
var _beads: Array = []
var _heat_tier := 0
var _heat_k := 0.0
var _heat_show := 0.0
var _spray := false
var _swell := 0.0
var _swell_want := 0.0
var _t := 0.0
var _born := 0.0
var _dying := false
var _smoke_t := 0.0
var _line_set := -1.0
var _owner_wr: WeakRef = null
var _hand_len := 0.09


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/lihuo_hulu/lh_gourd.gd") as GDScript).new()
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
	add_to_group(GROUP)
	_mat = LhFx.mat(LhFx.gourd_pal(aw), 0.014, 2.6)
	_cmat = LhFx.flame_mat(aw, 0.004)
	_fmat = LhFx.flame_mat(aw, 0.012)
	var joint := hero.get("hand_r") as Node3D
	if joint != null:
		var m: Dictionary = DragonBody._metrics(hero)
		_hand_len = float(m["hand"])
	_gourd = MeshInstance3D.new()
	_gourd.name = "LhGourdMesh"
	_gourd.mesh = LhFx.gourd_mesh()
	_gourd.material_override = _mat
	_gourd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if joint != null:
		joint.add_child(_gourd)
		_gourd.position = Vector3(0.0, -_hand_len * 0.25, 0.0)
	else:
		hero.add_child(_gourd)
		_gourd.position = Vector3(0.45, 0.95, -0.2)
	_crack = MeshInstance3D.new()
	_crack.mesh = LhFx.crack_mesh()
	_crack.material_override = _cmat
	_crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gourd.add_child(_crack)
	_crack.visible = false
	_flame = MeshInstance3D.new()
	_flame.mesh = LhFx.tongue_mesh()
	_flame.material_override = _fmat
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.top_level = true
	add_child(_flame)
	for i in BEAD_N:
		var b := MeshInstance3D.new()
		b.mesh = LhFx.bead_mesh()
		b.material_override = _fmat
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.top_level = true
		add_child(b)
		_beads.append(b)
	# 从掌心「啵」地长出来
	_gourd.scale = Vector3.ONE * 0.05
	var tw := _gourd.create_tween()
	tw.tween_property(_gourd, "scale", Vector3.ONE * GOURD_K, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	LhFx.pulse(self, _mat, 0.7, 0.4)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	if is_instance_valid(_gourd):
		_gourd.queue_free()


# ---------- 给 kit / look 的接口 ----------

func set_aw(on: bool) -> void:
	if on == aw:
		return
	aw = on
	LhFx.apply(_mat, LhFx.gourd_pal(aw), 2.6)
	var nf := LhFx.flame_mat(aw, 0.012)
	_fmat.set_shader_parameter("col_hi", nf.get_shader_parameter("col_hi"))
	_fmat.set_shader_parameter("col_lo", nf.get_shader_parameter("col_lo"))
	_fmat.set_shader_parameter("col_glow", nf.get_shader_parameter("col_glow"))
	_fmat.set_shader_parameter("col_accent", nf.get_shader_parameter("col_accent"))
	var nc := LhFx.flame_mat(aw, 0.004)
	_cmat.set_shader_parameter("col_hi", nc.get_shader_parameter("col_hi"))
	_cmat.set_shader_parameter("col_glow", nc.get_shader_parameter("col_glow"))
	LhFx.pulse(self, _mat, 0.6, 0.3)
	_line_set = -1.0


## 火候：tier 0 平时 · 1 真火态 · 2 过热；k = 0~1 火候（葫芦颜色按它连续变）
func set_heat(tier: int, k := -1.0) -> void:
	if tier != _heat_tier:
		if tier == 1:
			LhFx.pulse(self, _mat, 0.6, 0.25)
		elif tier == 2:
			LhFx.overheat_puff(mouth_pos())
		_heat_tier = tier
	if k >= 0.0:
		_heat_k = clampf(k, 0.0, 1.0)
	elif tier == 1:
		_heat_k = maxf(_heat_k, 0.75)
	elif tier == 0:
		_heat_k = minf(_heat_k, 0.5)


func heat_tier() -> int:
	return _heat_tier


func set_spray(on: bool) -> void:
	_spray = on


## 三昧真火的前摇：葫芦鼓起来（0 = 回原样）
func swell(k: float) -> void:
	_swell_want = clampf(k, 0.0, 1.0)


## 葫芦嘴（世界坐标）
func mouth_pos() -> Vector3:
	if is_instance_valid(_gourd) and _gourd.is_inside_tree():
		return _gourd.global_transform * Vector3(0.0, -0.72, 0.0)
	return hero.global_position + Vector3.UP * 1.0 if is_instance_valid(hero) else global_position


## 葫芦嘴朝哪（世界）
func mouth_dir() -> Vector3:
	if is_instance_valid(_gourd) and _gourd.is_inside_tree():
		return (-_gourd.global_basis.y).normalized()
	return Vector3.FORWARD


func detach(fade := 0.25) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	# 葫芦冷成灰、缩回去
	LhFx.apply(_mat, {"hi": Color(0.35, 0.33, 0.32), "lo": Color(0.1, 0.09, 0.09), "glow": Color(0.3, 0.3, 0.3), "accent": Color(0.2, 0.25, 0.2), "line": Color(0.05, 0.05, 0.05)}, 0.5)
	var tw := create_tween()
	tw.set_parallel(true)
	if is_instance_valid(_gourd):
		tw.tween_property(_gourd, "scale", Vector3.ONE * 0.05, maxf(fade, 0.05)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_method(func(f: float) -> void:
		LhFx.set_fade(_mat, f)
		LhFx.set_fade(_fmat, f), 1.0, 0.0, maxf(fade, 0.01))
	tw.chain().tween_callback(queue_free)


# ---------- 描边（照 yl_body：觉醒描边在的时候让给它）----------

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

func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt * 2.2, 1.0)
	if _awake_line_busy():
		_line_set = -1.0
	else:
		_set_line(0.0 if _dying else OUTLINE_K * _born)
	if _dying:
		return
	# 火候 → 葫芦颜色：琥珀 → 烧红（真火）→ 焦黑（过热）
	_heat_show = lerpf(_heat_show, _heat_k, 1.0 - exp(-6.0 * dt))
	var gp := LhFx.gourd_pal(aw)
	var hi: Color = (gp["hi"] as Color).lerp(RED, clampf((_heat_show - 0.35) / 0.55, 0.0, 1.0))
	if _heat_tier == 2:
		hi = CHAR
	_mat.set_shader_parameter("col_hi", hi)
	_mat.set_shader_parameter("glow_k", 2.6 + 3.0 * _heat_show * (0.0 if _heat_tier == 2 else 1.0))
	# 火纹：真火态露出来（一闪一闪）
	if is_instance_valid(_crack):
		_crack.visible = _heat_tier == 1
		if _crack.visible:
			_crack.scale = Vector3.ONE * (1.0 + 0.04 * sin(_t * 18.0))
	# 鼓起来（R 前摇）
	_swell = lerpf(_swell, _swell_want, 1.0 - exp(-10.0 * dt))
	if is_instance_valid(_gourd) and _gourd.scale.x > GOURD_K * 0.9:
		var sw := 1.0 + 0.6 * _swell + 0.02 * sin(_t * 40.0) * _swell
		_gourd.scale = Vector3.ONE * GOURD_K * sw
	# 嘴上的火：朝上（真火 / 喷火时更大、往嘴的方向斜），过热灭
	if is_instance_valid(_flame):
		var mp := mouth_pos()
		var fk := (0.0 if _heat_tier == 2 else (0.55 + 0.35 * _heat_show + (0.5 if _spray else 0.0) + 0.5 * _swell)) * maxf(_born, 0.0)
		_flame.visible = fk > 0.05
		if _flame.visible:
			var md := mouth_dir()
			var up := (Vector3.UP + md * (0.9 if _spray else 0.25)).normalized()
			var fl := 1.0 + 0.16 * sin(_t * 23.0) + 0.1 * sin(_t * 37.0)
			var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
			_flame.global_transform = Transform3D(Basis(x, up, x.cross(up)).scaled(Vector3(0.75, fl, 0.75) * fk * 0.42), mp)
	# 过热：嘴里冒墨烟
	if _heat_tier == 2:
		_smoke_t -= dt
		if _smoke_t <= 0.0:
			_smoke_t = 0.22
			LhFx.overheat_puff(mouth_pos())
	# 背后三颗小火珠慢转
	var c := hero.global_position + Vector3.UP * 1.05
	var back := Vector3.ZERO
	var vis: Variant = hero.get_parent()
	if vis is Node3D:
		var f := -(vis as Node3D).global_basis.z
		f.y = 0.0
		back = -f.normalized() if f.length_squared() > 1e-4 else Vector3.ZERO
	for i in _beads.size():
		var b := _beads[i] as MeshInstance3D
		if not is_instance_valid(b):
			continue
		var a := _t * 1.2 + TAU * float(i) / float(BEAD_N)
		var p := c + back * 0.35 + Vector3(cos(a) * BEAD_R, sin(a * 2.0) * 0.12 + 0.25 * sin(a), sin(a) * BEAD_R * 0.55)
		b.global_transform = Transform3D(Basis(Vector3.UP, _t * 2.0).scaled(Vector3.ONE * BEAD_K * maxf(_born, 0.05) * (1.0 + 0.08 * sin(_t * 9.0 + float(i)))), p)
