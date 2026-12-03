extends Node3D
## 上古传承「引魂铃」的常驻外形（2026-12-02；设计 _tasks/inherit/yinhun_ling/DESIGN.md 第二节）—— 身份证：吃下去那一刻身上就长东西。
## 挂在 VoxelHero 下（名 YlBody），本机主角（kit_yinhun_ling.on_fruit_begin）和联机木偶（look_yinhun_ling.attach_half）同一套：
##   · 引魂铃：右手一只方截面的青玉手铃（八棱铃身、古金铃口 / 铃钮、铃口探出一团发光魂舌），连柄约 0.64 米；柄上垂一条黄符（朱砂一道）。
##     挂在 hand_r 下（手的 -Y = 指尖方向，铃口顺着手往外）：举手 = 铃口朝前，垂手 = 铃口朝下。出招时 ring() 甩一下、鼓亮一下
##   · 绕身三魂：三团幽魂火（0.38 米、深根亮尖）在腰间斜着绕圈；gather() = 飞进铃里再飞回来（摇铃 / 甩索时）；觉醒六团（手机四团）、冥紫
##   · 身上一圈淡青玉描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
## 觉醒：set_aw(true) 换冥紫、魂火加到六团。只管画；释放时把描边还回去、把挂在手上的铃一起摘掉。故意不写 class_name。

const YlFx := preload("res://scripts/inherit/yinhun_ling/yl_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "YlBody"
const WISP_N := 3
const WISP_N_AW := 6
const WISP_N_AW_LITE := 4
const WISP_R := 1.0            # 魂火绕圈半径（米）
const WISP_K := 1.45           # 魂火放大（手机 6 米外读得出）
const BELL_K := 1.25           # 手铃放大（连柄约 0.8 米）
const WISP_H := 0.95           # 离脚底多高
const SPIN := 1.35             # 绕圈角速度（弧度 / 秒）
const OUTLINE_K := 0.5
const LINE_COL := Color(0.22, 0.78, 0.66)
const LINE_COL_AW := Color(0.62, 0.42, 0.95)

var hero: Node3D = null
var aw := false
var _mat: ShaderMaterial = null
var _mat_paper: ShaderMaterial = null
var _mat_wisp: ShaderMaterial = null
var _bell: MeshInstance3D = null
var _paper: MeshInstance3D = null
var _wisps: Array = []
var _t := 0.0
var _born := 0.0
var _dying := false
var _gather_t := -1.0
var _gather_dur := 0.3
var _swing := 0.0
var _line_set := -1.0
var _owner_wr: WeakRef = null


## 挂上（已经挂着就只换配色、返回原来那个）
static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/yinhun_ling/yl_body.gd") as GDScript).new()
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
	_mat = YlFx.mat(aw, "jade", 0.012)
	_mat_paper = YlFx.mat(aw, "paper", 0.008)
	_mat_wisp = YlFx.mat(aw, "jade", 0.01)
	_build_bell()
	_build_wisps()
	YlFx.pulse(self, _mat, 0.8, 0.45)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	if is_instance_valid(_bell):
		_bell.queue_free()


func _build_bell() -> void:
	var joint := hero.get("hand_r") as Node3D
	var hl := 0.09
	if joint == null:
		joint = hero
	else:
		var m: Dictionary = DragonBody._metrics(hero)
		hl = float(m["hand"])
	_bell = MeshInstance3D.new()
	_bell.name = "YlBell"
	_bell.mesh = YlFx.bell_mesh()
	_bell.material_override = _mat
	_bell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bell.position = Vector3(0.0, -hl * 0.45, 0.0) if joint != hero else Vector3(0.45, 0.9, 0.0)
	joint.add_child(_bell)
	_paper = MeshInstance3D.new()
	_paper.mesh = YlFx.paper_mesh()
	_paper.material_override = _mat_paper
	_paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bell.add_child(_paper)
	_bell.scale = Vector3.ONE * 0.05
	var tw := _bell.create_tween()
	tw.tween_property(_bell, "scale", Vector3.ONE * BELL_K, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _wisp_n() -> int:
	if not aw:
		return WISP_N
	return WISP_N_AW_LITE if Vfx.lite else WISP_N_AW


func _build_wisps() -> void:
	for w: Variant in _wisps:
		if is_instance_valid(w):
			(w as Node).queue_free()
	_wisps.clear()
	for i in _wisp_n():
		var mi := MeshInstance3D.new()
		mi.mesh = YlFx.wisp_mesh()
		mi.material_override = _mat_wisp
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		add_child(mi)
		mi.global_position = hero.global_position + Vector3.UP * WISP_H
		_wisps.append(mi)


# ---------- 给 kit / look 的接口 ----------

func set_aw(on: bool) -> void:
	if on == aw:
		return
	aw = on
	YlFx.apply_pal(_mat, aw)
	YlFx.apply_pal(_mat_wisp, aw)
	YlFx.pulse(self, _mat, 0.7, 0.35)
	_line_set = -1.0
	_build_wisps()


## 甩一下铃、鼓亮（出招时）
func ring(k := 1.0) -> void:
	_swing = maxf(_swing, clampf(k, 0.0, 1.5))
	YlFx.pulse(self, _mat, 0.45 * k, 0.25)


## 魂火飞进铃里再飞回来（dur 秒）
func gather(dur := 0.3) -> void:
	_gather_t = 0.0
	_gather_dur = maxf(dur, 0.1)


## 铃口在哪（世界坐标）：勾魂索 / 魂线 / 魂火都从这里出、回这里
func bell_pos() -> Vector3:
	if is_instance_valid(_bell) and _bell.is_inside_tree():
		return _bell.global_transform * Vector3(0.0, -0.62, 0.0)
	return hero.global_position + Vector3.UP * 1.0 if is_instance_valid(hero) else global_position


func detach(fade := 0.25) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		YlFx.set_fade(_mat, f)
		YlFx.set_fade(_mat_paper, f)
		YlFx.set_fade(_mat_wisp, f), 1.0, 0.0, maxf(fade, 0.01))
	tw.tween_callback(queue_free)


# ---------- 描边（照 fz_body：觉醒描边在的时候让给它）----------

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
	# 铃：平时轻轻晃，出招甩一下（绕手的 x 轴摆）
	_swing = maxf(_swing - dt * 3.2, 0.0)
	if is_instance_valid(_bell):
		_bell.rotation = Vector3(sin(_t * 2.1) * 0.08 + sin(_t * 26.0) * 0.5 * _swing, 0.0, sin(_t * 1.7) * 0.06)
	# 魂火：腰间斜着绕圈；gather 时沿弧飞进铃口再回来
	var c := hero.global_position + Vector3.UP * WISP_H
	var bp := bell_pos()
	var s := 0.0
	if _gather_t >= 0.0:
		_gather_t += dt
		var u := _gather_t / _gather_dur
		if u >= 1.0:
			_gather_t = -1.0
		else:
			s = sin(clampf(u, 0.0, 1.0) * PI)
	var n := _wisps.size()
	for i in n:
		var w := _wisps[i] as MeshInstance3D
		if not is_instance_valid(w):
			continue
		var a := _t * SPIN + TAU * float(i) / float(maxi(n, 1))
		var ring_p := c + Vector3(cos(a) * WISP_R, sin(a) * 0.28 + sin(_t * 3.0 + float(i)) * 0.05, sin(a) * WISP_R) * maxf(_born, 0.05)
		var p := ring_p.lerp(bp, s)
		var fl := 0.95 + 0.08 * sin(_t * 9.0 + float(i) * 1.7)
		w.global_transform = Transform3D(Basis(Vector3.UP, -a + PI * 0.5).scaled(Vector3(1.0, fl, 1.0) * WISP_K * (1.0 - 0.55 * s) * maxf(_born, 0.05)), p)
