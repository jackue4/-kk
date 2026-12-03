extends Node3D
## 上古传承「紫电双斩」的常驻外形（2026-12-02；设计 _tasks/inherit/zidian_shuangzhan/DESIGN.md 第二节）—— 身份证：吃下去那一刻两手各多一把刀。
## 挂在 VoxelHero 下（名 ZsBlades），本机主角（kit 的 on_fruit_begin）和联机木偶（look_zidian_shuangzhan.attach_half）同一套：
##   · 双刀：左右手各一把约 1.1 米的直刀（银白刀身 + 一道电紫刃光 + 深紫缠柄 + 方镡 + 樱粉刀穗，墨线勾边），挂在 hand_r / hand_l 下、沿手的 -Z 伸出
##     （arm_quat 让手的 -Z = 姿势里 bl / alt 垂直于手臂的那一截，所以招式姿势里的 bl / alt 就是刀向）。
##     平时反握（刀绕手的 X 轴转半圈、顺着小臂往后）；出招（grip(true)）时在手里一转换正握，停手 0.7 秒后转回反握
##   · 刀身上一直爬着细电弧（每 0.35 秒左右一道，手机档稀一半）；跑动快时刀尖拖两道细紫电
##   · 雷印：腰后一排 0~5 枚菱形（0.24 米，白芯电紫），对手看得见你攒了几枚（set_marks）
##   · 身上一圈电紫描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
##   · aura(on)：紫电缠身 —— 刀上的电弧密三倍、刀身鼓亮
## 觉醒：set_aw(true) 换墨黑刀 + 白蓝电。只管画；释放时把描边还回去、把挂在手上的刀一起摘掉。故意不写 class_name。

const ZsFx := preload("res://scripts/inherit/zidian_shuangzhan/zs_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "ZsBlades"
const GROUP := "zs22_blades"     # 远端按位置找木偶身上的这一套（FX_MARKS / FX_EAT）
const BLADE_K := 1.28          # 刀放大（6 米外读得出：刀身约 0.19 米宽、1.4 米长）
const MARK_K := 1.3
const OUTLINE_K := 0.55
const LINE_COL := Color(0.55, 0.28, 0.95)
const LINE_COL_AW := Color(0.6, 0.8, 1.0)
const GRIP_HOLD := 0.7         # 停手多久转回反握

var hero: Node3D = null
var aw := false
var marks := 0
var _mat: ShaderMaterial = null
var _mat_mark: ShaderMaterial = null
var _blades: Array = []        # [右, 左]
var _marks_n: Array = []
var _t := 0.0
var _born := 0.0
var _dying := false
var _grip := 0.0               # 0 反握 · 1 正握
var _grip_want := 0.0
var _grip_t := 0.0
var _arc_t := 0.0
var _trail_t := 0.0
var _aura := false
var _last_p := Vector3.ZERO
var _line_set := -1.0
var _owner_wr: WeakRef = null


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/zidian_shuangzhan/zs_blades.gd") as GDScript).new()
	me.name = NODE_NAME
	me.set("hero", h)
	me.set("aw", aw_on)
	h.add_child(me)
	return me


## 离 pos 最近的一套（脚底 + 1 米算），within 米内；远端用
static func near(pos: Vector3, within: float) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return null
	var best: Node3D = null
	var bd := within
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(GROUP):
		if not (n is Node3D) or not is_instance_valid(n) or bool(n.get("_dying")):
			continue
		var d := ((n as Node3D).global_position + Vector3.UP * 1.0).distance_to(pos)
		if d < bd:
			bd = d
			best = n as Node3D
	return best


static func of(h: Node3D) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var n := h.get_node_or_null(NODE_NAME)
	if n is Node3D and is_instance_valid(n) and not bool(n.get("_dying")):
		return n as Node3D
	return null


func _ready() -> void:
	add_to_group(GROUP)
	_mat = ZsFx.mat(aw, 0.016)
	_mat_mark = ZsFx.mat(aw, 0.012, 4.5)
	_build_blades()
	_build_marks()
	ZsFx.pulse(self, _mat, 0.8, 0.45)
	_last_p = hero.global_position
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	for b: Variant in _blades:
		if is_instance_valid(b):
			(b as Node).queue_free()


func _build_blades() -> void:
	var hl := 0.09
	if hero.get("hand_r") != null:
		var m: Dictionary = DragonBody._metrics(hero)
		hl = float(m["hand"])
	for side: String in ["hand_r", "hand_l"]:
		var joint := hero.get(side) as Node3D
		var pivot := Node3D.new()
		pivot.name = "ZsBlade_" + side
		if joint == null:
			joint = hero
			pivot.position = Vector3(0.45 if side == "hand_r" else -0.45, 0.85, 0.0)
		else:
			pivot.position = Vector3(0.0, -hl * 0.5, 0.0)
		joint.add_child(pivot)
		var mi := MeshInstance3D.new()
		mi.mesh = ZsFx.blade_mesh()
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)
		pivot.scale = Vector3.ONE * 0.05
		var tw := pivot.create_tween()
		tw.tween_property(pivot, "scale", Vector3.ONE * BLADE_K, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_blades.append(pivot)


func _build_marks() -> void:
	for i in 5:
		var mi := MeshInstance3D.new()
		mi.mesh = ZsFx.mark_mesh()
		mi.material_override = _mat_mark
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_marks_n.append(mi)


# ---------- 给 kit / look 的接口 ----------

func set_aw(on: bool) -> void:
	if on == aw:
		return
	aw = on
	ZsFx.apply_pal(_mat, aw)
	ZsFx.apply_pal(_mat_mark, aw, 4.5)
	ZsFx.pulse(self, _mat, 0.7, 0.35)
	_line_set = -1.0


## 雷印数（0~5）：新多出来的那一枚弹一下
func set_marks(n: int) -> void:
	n = clampi(n, 0, 5)
	if n == marks:
		return
	var grew := n > marks
	marks = n
	for i in _marks_n.size():
		var mi := _marks_n[i] as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var on := i < n
		if on and not mi.visible and grew:
			mi.scale = Vector3.ONE * 0.1
			var tw := mi.create_tween()
			tw.tween_property(mi, "scale", Vector3.ONE * MARK_K, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		mi.visible = on
	if grew:
		ZsFx.pulse(self, _mat_mark, 0.7, 0.25)


## 出招：换正握（刀在手里一转），停手 GRIP_HOLD 秒转回反握
func grip(on: bool) -> void:
	_grip_want = 1.0 if on else 0.0
	if on:
		_grip_t = GRIP_HOLD


## 刀身鼓亮一下（节拍点 / 完美斩）
func flash(k := 1.0) -> void:
	ZsFx.pulse(self, _mat, 0.75 * k, 0.12)


## 紫电缠身：刀上的电弧密三倍、刀身常亮（glow_k 拉高 + 一层很淡的 pulse，不刷成一片）
func aura(on: bool) -> void:
	if _aura == on:
		return
	_aura = on
	if _mat != null:
		_mat.set_shader_parameter("glow_k", (6.5 if aw else 6.0) if on else (4.2 if aw else 3.6))
		_mat.set_shader_parameter("pulse", 0.22 if on else 0.0)


## 刀尖在哪（世界坐标；i = 0 右、1 左）
func tip_pos(i: int) -> Vector3:
	if i < _blades.size() and is_instance_valid(_blades[i]) and (_blades[i] as Node3D).is_inside_tree():
		return (_blades[i] as Node3D).global_transform * Vector3(0.0, 0.0, -1.0)
	return hero.global_position + Vector3.UP * 1.0 if is_instance_valid(hero) else global_position


func base_pos(i: int) -> Vector3:
	if i < _blades.size() and is_instance_valid(_blades[i]) and (_blades[i] as Node3D).is_inside_tree():
		return (_blades[i] as Node3D).global_transform * Vector3(0.0, 0.0, -0.12)
	return hero.global_position + Vector3.UP * 1.0 if is_instance_valid(hero) else global_position


func detach(fade := 0.25) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	# 刀散成电火花
	if ZsFx.ok():
		for i in 2:
			var a := base_pos(i)
			var b := tip_pos(i)
			Vfx.line_sparks((a + b) * 0.5, Vector3.UP, ZsFx.main(aw), 5, 5.0, 160.0, 0.3)
			ZsFx.bolt(a, b, aw, 0.06, 0.18, 3)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		ZsFx.set_fade(_mat, f)
		ZsFx.set_fade(_mat_mark, f), 1.0, 0.0, maxf(fade, 0.01))
	tw.tween_callback(queue_free)


# ---------- 描边（照 yl_body / fz_body：觉醒描边在的时候让给它）----------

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
	# 握法：出招时正握，停手转回反握（刀绕手的 X 轴转半圈，转的时候带一点过冲）
	_grip_t -= dt
	if _grip_t <= 0.0:
		_grip_want = 0.0
	_grip = move_toward(_grip, _grip_want, dt * 9.0)
	var gs := _grip * _grip * (3.0 - 2.0 * _grip)
	for i in _blades.size():
		var pv := _blades[i] as Node3D
		if not is_instance_valid(pv):
			continue
		var sgn := 1.0 if i == 0 else -1.0
		# 反握：刀顺着小臂往后（绕 X 转 PI，再往外撇一点免得插进手臂）；正握：沿手的 -Z
		var rx := lerpf(PI * 0.92, 0.0, gs)
		var rz := lerpf(0.28 * sgn, 0.0, gs)
		pv.rotation = Vector3(rx, 0.0, rz)
	# 雷印：腰后一排弧（身后 0.5 米、腰高），慢慢上下浮
	var n := _marks_n.size()
	for i in n:
		var mi := _marks_n[i] as MeshInstance3D
		if not is_instance_valid(mi) or not mi.visible:
			continue
		var u := (float(i) - 2.0) / 2.0
		var p := Vector3(u * 0.62, 1.12 + 0.12 * (1.0 - u * u) + 0.05 * sin(_t * 3.0 + float(i)), 0.5 - 0.12 * absf(u))
		mi.position = p
		mi.rotation = Vector3(0.0, _t * 2.2 + float(i), 0.0)
	if _aura and _mat != null and float(_mat.get_shader_parameter("pulse")) < 0.22:
		_mat.set_shader_parameter("pulse", 0.22)      # 完美斩的鼓亮退掉后回到缠身的常亮
	if _dying or not ZsFx.ok():
		return
	# 刀身上爬的细电弧
	_arc_t -= dt
	if _arc_t <= 0.0:
		var base := 0.35 * (2.0 if Vfx.lite else 1.0)
		_arc_t = base * (0.35 if _aura else 1.0) * randf_range(0.7, 1.3)
		var i2 := randi() % 2
		var a := base_pos(i2)
		var b := tip_pos(i2)
		var s := randf_range(0.0, 0.5)
		ZsFx.bolt(a.lerp(b, s), a.lerp(b, minf(s + randf_range(0.35, 0.6), 1.0)), aw, 0.04 if not _aura else 0.06, 0.14, 3, 0.25)
		if _aura:
			ZsFx.bolt(b, b + Vector3(randf_range(-0.5, 0.5), randf_range(0.0, 0.6), randf_range(-0.5, 0.5)), aw, 0.05, 0.14, 3)
			if randf() < 0.5:
				ZsFx.bolt(tip_pos(0), tip_pos(1), aw, 0.06, 0.12, 4, 0.22)
	# 跑动快：刀尖拖两道细紫电
	var hp := hero.global_position
	var v := (hp - _last_p) / maxf(dt, 1e-3)
	_last_p = hp
	_trail_t -= dt
	if v.length() > 7.0 and _trail_t <= 0.0:
		_trail_t = 0.08 if not Vfx.lite else 0.14
		for i3 in 2:
			var tp := tip_pos(i3)
			Vfx._slash(tp - v.normalized() * 0.4, v, ZsFx.main(aw), 1.4, 0.12, 0.18)
