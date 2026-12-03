extends Node3D
## 上古传承「镇岳山印」的常驻外形（2026-12-02；设计 DESIGN.md 第二节）—— 吃下去那一刻地面一拱、石块飞上来拼成护肩和印。
## 挂在 VoxelHero 下（名 SySeal），本机主角（kit 的 on_fruit_begin）和联机木偶（look_zhenyue_shanyin.attach_half）同一套：
##   · 山印：右手托一方约 0.65 米的方印（印身岩灰、印钮三座小峰 + 雪顶 + 一棵小松；印面朝下、朱红「镇」字），挂 hand_r；
##     盖下去的时候（press(k)）印跟着手、鼓亮一下
##   · 重身：双肩一对岩石护肩（0.5 米，岩灰 + 雪边 + 墨线）、腰后一圈 6 块浮石（慢转、重重地上下浮）、两脚踝各一道石环
##   · root(on)：不动如山 —— 脚下一圈石笋冒出来、浮石沉到地上（远端第 17 位）
##   · 身上一圈岩灰描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
## 全身不带一点金（走查 zs41_look 扫一遍材质色）。觉醒：set_aw(true) 换墨岳（墨黑山 + 雪 + 亮朱印）。故意不写 class_name。

const SyFx := preload("res://scripts/inherit/zhenyue_shanyin/sy_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "SySeal"
const GROUP := "zs41_seal"
const SEAL_K := 0.82          # 6 米外读得出：印身约 0.8 米见方
const OUTLINE_K := 0.5
const LINE_COL := Color(0.42, 0.47, 0.55)
const LINE_COL_AW := Color(0.85, 0.2, 0.14)
const STONES := 6

var hero: Node3D = null
var aw := false
var _ms: Array = []
var _seal: Node3D = null
var _pads: Array = []
var _stones: Array = []
var _rings: Array = []
var _spikes: Array = []
var _root_on := false
var _t := 0.0
var _born := 0.0
var _dying := false
var _line_set := -1.0
var _owner_wr: WeakRef = null


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/zhenyue_shanyin/sy_seal.gd") as GDScript).new()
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
	_ms = [SyFx.mat(aw, "rock", 0.014), SyFx.mat(aw, "seal", 0.014)]
	_build_seal()
	_build_pads()
	_build_stones()
	SyFx.pulse(self, _ms, 0.6, 0.4)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	for n: Variant in [_seal] + _pads + _rings + _spikes:
		if is_instance_valid(n):
			(n as Node).queue_free()


func _build_seal() -> void:
	var joint := hero.get("hand_r") as Node3D
	var piv := Node3D.new()
	piv.name = "SySealPivot"
	var hl := 0.09
	if joint == null:
		joint = hero
		piv.position = Vector3(0.45, 0.9, 0.0)
	else:
		hl = float(DragonBody._metrics(hero)["hand"])
		piv.position = Vector3(0.0, -hl * 0.6, 0.0)
	joint.add_child(piv)
	_seal = piv
	var s := SyFx.build(SyFx.seal_mesh(), _ms, piv)
	# 印钮在手心（原点 = 印钮顶），印面顺着手指往外（手的 -Y）
	s.position = Vector3(0.0, 0.08, 0.0)
	piv.scale = Vector3.ONE * 0.05
	var tw := piv.create_tween()
	tw.tween_property(piv, "scale", Vector3.ONE * SEAL_K, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_pads() -> void:
	var up := hero.get("upper") as Node3D
	if up == null:
		return
	var m: Dictionary = DragonBody._metrics(hero)
	var ub: AABB = m["upper"]
	var top := ub.position.y + ub.size.y
	var k := 0
	for sx: float in [-1.0, 1.0]:
		var pad := SyFx.build([SyFx.stone_mesh()], [_ms[0]], up)
		pad.position = Vector3((ub.end.x if sx > 0.0 else ub.position.x) + sx * 0.08, top - 0.04, 0.0)
		pad.rotation = Vector3(0.0, 0.3 * sx, -0.35 * sx)
		var s0 := Vector3(0.5, 0.34, 0.5)
		pad.scale = s0 * 0.05
		var tw := pad.create_tween()
		tw.tween_interval(0.06 * float(k))
		tw.tween_property(pad, "scale", s0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_pads.append(pad)
		k += 1
	# 脚踝石环（四块小方石围一圈）
	for jn: String in ["shin_l", "shin_r"]:
		var j := hero.get(jn) as Node3D
		if j == null:
			continue
		var ring := Node3D.new()
		j.add_child(ring)
		ring.position = Vector3(0.0, -0.32, 0.0)
		for i in 4:
			var a := TAU * float(i) / 4.0 + PI * 0.25
			var st := SyFx.build([SyFx.stone_mesh()], [_ms[0]], ring)
			st.position = Vector3(cos(a) * 0.13, 0.0, sin(a) * 0.13)
			st.scale = Vector3.ONE * 0.13
		_rings.append(ring)


func _build_stones() -> void:
	for i in STONES:
		var st := SyFx.build([SyFx.stone_mesh()], [_ms[0]], self)
		st.top_level = true
		st.scale = Vector3.ONE * (0.26 + 0.05 * float(i % 3))
		_stones.append(st)


# ---------- 给 kit / look 的接口 ----------

func set_aw(on: bool) -> void:
	if on == aw:
		return
	aw = on
	SyFx.apply_pal(_ms[0], aw, "rock")
	SyFx.apply_pal(_ms[1], aw, "seal")
	SyFx.pulse(self, _ms, 0.6, 0.3)
	_line_set = -1.0


## 盖印那一下：印鼓亮、放大一点
func press(k := 1.0) -> void:
	SyFx.pulse(self, _ms, 0.5 * k, 0.2)
	if is_instance_valid(_seal):
		var tw := _seal.create_tween()
		tw.tween_property(_seal, "scale", Vector3.ONE * SEAL_K * (1.0 + 0.25 * k), 0.06)
		tw.tween_property(_seal, "scale", Vector3.ONE * SEAL_K, 0.18)


## 印面在哪（世界）：盖印 / 立山的出处
func face_pos() -> Vector3:
	if is_instance_valid(_seal) and _seal.is_inside_tree():
		return _seal.global_transform * Vector3(0.0, -0.95, 0.0)
	return hero.global_position + Vector3.UP * 0.8 if is_instance_valid(hero) else global_position


## 不动如山：脚下一圈石笋（跟着人）、浮石沉下去
func root(on: bool) -> void:
	if on == _root_on:
		return
	_root_on = on
	for sp: Variant in _spikes:
		if is_instance_valid(sp):
			(sp as Node).queue_free()
	_spikes.clear()
	if not on:
		return
	for i in 8:
		var a := TAU * float(i) / 8.0
		var sp2 := SyFx.build([SyFx.stone_mesh()], [_ms[0]], self)
		sp2.position = Vector3(cos(a) * 0.85, 0.15, sin(a) * 0.85)
		sp2.rotation = Vector3(0.25 * sin(a), a, -0.25 * cos(a))
		var s0 := Vector3(0.32, 0.7, 0.32)
		sp2.scale = Vector3(s0.x, 0.05, s0.z)
		var tw := sp2.create_tween()
		tw.tween_interval(0.02 * float(i))
		tw.tween_property(sp2, "scale", s0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_spikes.append(sp2)


func detach(fade := 0.25) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	if SyFx.ok() and is_instance_valid(hero):
		Vfx.debris(hero.global_position + Vector3.UP * 1.0, Vector3.UP, [SyFx.rock(aw), SyFx.PAL["lo"], SyFx.PAL["hi"]], 10, 4.0, 1.0)
		Vfx.dust(hero.global_position, 6, 3.0, 0.9)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		for m: Variant in _ms:
			SyFx.set_fade(m as ShaderMaterial, f), 1.0, 0.0, maxf(fade, 0.01))
	tw.tween_callback(queue_free)


# ---------- 描边（觉醒描边在的时候让给它）----------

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
	_born = minf(_born + dt * 2.4, 1.0)
	if _awake_line_busy():
		_line_set = -1.0
	else:
		_set_line(0.0 if _dying else OUTLINE_K * _born)
	# 浮石：腰后一圈，慢转、重重地上下浮（不动如山时沉到脚边）
	var c := hero.global_position + Vector3.UP * (0.25 if _root_on else 0.95)
	var n := _stones.size()
	for i in n:
		var st := _stones[i] as Node3D
		if not is_instance_valid(st):
			continue
		var a := _t * 0.7 + TAU * float(i) / float(maxi(n, 1))
		var bob := 0.12 * sin(_t * 1.6 + float(i) * 1.3)
		var r := (1.25 if _root_on else 0.95) * maxf(_born, 0.05)
		st.global_position = c + Vector3(cos(a) * r, bob, sin(a) * r)
		st.rotation = Vector3(0.3 * sin(_t + float(i)), a, 0.2 * cos(_t * 0.8 + float(i)))
