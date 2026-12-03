extends Node3D
## 旋风破罡（2026-12-02）的常驻外形（身份证；手册第一条：看不出开了传承 = 打回）。挂在 VoxelHero 下（名 XpBody），本机和联机木偶同一套：
##   · 绕身三股小旋风：三根 0.55 米高的小龙卷（xp_wind K_MINI）绕腰转，120° 拉开、略斜的圈（从身后的镜头看是一圈，不是一条线）
##   · 风缠臂：两前臂各缠一条白色螺旋风带（0.15 米宽，沿臂流）—— 挂在 fore_r / fore_l 关节下，跟着胳膊动
##   · 身上一圈淡薄荷青描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
##   · 旋风身（形态，第 17 位）：set_form(true) = 英雄模型藏起来、换成一根 3 米的龙卷 + 里面转着的墨色人影芯（挂在 hero 的父节点 visual 下，跟着人走）
## 觉醒：set_aw(true) → 暴岚色（青灰蓝 + 电白）。故意不写 class_name。

const XpWind := preload("res://scripts/inherit/xuanfeng_pogang/xp_wind.gd")
const QiFx := preload("res://scripts/qi_fx.gd")

const NODE_NAME := "XpBody"
const FORM_NAME := "XpWhirl"
const N := 3
const ORBIT_R := 1.05
const SPIN := 2.4
const OUTLINE_K := 0.45

var hero: Node3D = null
var aw := false
var _minis: Array = []
var _arms: Array = []
var _arm_m: ShaderMaterial = null
var _ring: MeshInstance3D = null       # 脚下一圈转着的风（6 米外读得出「他身上缠着风」）
var _ring_m: ShaderMaterial = null
var _wake_last := Vector3.INF          # 旋风身走过的地方：每 2.2 米一道地上的风痕、每 4.4 米一圈平躺的空间波动
var _wake_wave := 0.0
var _wake_dust := 0.0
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
	var me: Node3D = (load("res://scripts/inherit/xuanfeng_pogang/xp_body.gd") as GDScript).new()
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
	for i in N:
		var w := XpWind.make(1.1, 0.09, 0.44, aw, XpWind.K_MINI)
		add_child(w)
		w.top_level = true
		w.global_position = _waist()
		_minis.append(w)
	_ring_m = XpWind.mat(aw, 0.0, 0.85, 7.0)
	_ring = MeshInstance3D.new()
	_ring.name = "XpFeetWind"
	_ring.mesh = XpWind.ring(1.0, 0.26)
	_ring.material_override = _ring_m
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_ring.top_level = true
	_arm_m = XpWind.mat(aw, 0.0, 0.85, 3.5)
	for jn: String in ["fore_r", "fore_l"]:
		var j := hero.get(jn) as Node3D
		var hand := hero.get("hand_r" if jn == "fore_r" else "hand_l") as Node3D
		if j == null:
			continue
		var axis := hand.position if hand != null and hand.position.length_squared() > 1e-4 else Vector3(0.0, -0.3, 0.0)
		var mi := MeshInstance3D.new()
		mi.name = "XpArmWind"
		var len := clampf(axis.length() * 1.15, 0.25, 0.6)
		mi.mesh = XpWind.helix(2.2, 0.16, 0.18, len, 0.2, 0.0)
		mi.material_override = _arm_m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# helix 沿本地 +Y 长：转到沿前臂（肘 → 腕）
		var up := axis.normalized()
		var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		var x := ref.cross(up).normalized()
		var z := x.cross(up).normalized()
		mi.transform = Transform3D(Basis(x, up, z), -up * len * 0.05)
		j.add_child(mi)
		_arms.append(mi)
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	for a: Variant in _arms:
		if is_instance_valid(a):
			(a as Node).queue_free()
	_arms.clear()


func _waist() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var hy := hero.global_basis.y.length()
	var up := hero.get("upper") as Node3D
	if up != null:
		return up.global_position - Vector3.UP * 0.25 * hy
	return hero.global_position + Vector3.UP * 0.8 * hy


func set_aw(on: bool) -> void:
	var was := aw
	aw = on
	for w: Variant in _minis:
		if is_instance_valid(w):
			w.call("set_aw", on)
			if was != on:
				w.call("flash", 0.9, 0.35)
	XpWind.apply_pal(_arm_m, on)
	XpWind.apply_pal(_ring_m, on)
	_line_set = -1.0
	var f := form_node(hero)
	if f != null:
		f.call("set_aw", on)


func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.4, 1.0)
	var vis := hero.is_visible_in_tree()
	var c := _waist()
	var hy := hero.global_basis.y.length()
	for i in _minis.size():
		var w := _minis[i] as Node3D
		if not is_instance_valid(w):
			continue
		var a := _t * SPIN + TAU * float(i) / float(N)
		var o := Vector3(cos(a), 0.0, sin(a)) * ORBIT_R * hy
		o.y = sin(a + 0.8) * 0.12 * hy + sin(_t * 2.1 + float(i)) * 0.04
		w.visible = vis
		w.global_position = c + o - Vector3.UP * 0.1 * hy
		var k := maxf(_born * hy * (0.92 + 0.08 * sin(_t * 5.0 + float(i) * 1.7)), 0.01)
		w.scale = Vector3.ONE * k
	for a2: Variant in _arms:
		if is_instance_valid(a2):
			(a2 as MeshInstance3D).rotate_object_local(Vector3.UP, -dt * 7.0)
	if _ring != null and is_instance_valid(_ring):
		_ring.visible = vis
		var feet := hero.global_position + Vector3.UP * 0.12 * hy
		var tilt := Basis(Vector3.RIGHT, 0.08 * sin(_t * 1.7)).rotated(Vector3.FORWARD, 0.08 * sin(_t * 1.3))
		_ring.global_transform = Transform3D((tilt * Basis(Vector3.UP, -_t * 5.0)).scaled(Vector3(hy, hy, hy) * (0.9 + 0.1 * sin(_t * 4.0)) * maxf(_born, 0.01)), feet)
	_tick_wake(dt)
	_tick_line()


## 旋风身的地上痕迹（本机和远端木偶一样：按身体实际走过的距离放）：风痕 + 碎屑往上卷 + 平躺的空间波动
func _tick_wake(dt: float) -> void:
	if form_node(hero) == null:
		_wake_last = Vector3.INF
		return
	var XpFx: GDScript = load("res://scripts/inherit/xuanfeng_pogang/xp_fx.gd")
	var gp := hero.global_position
	var fy := float(XpFx.call("floor_at", gp.x, gp.z))
	var low := gp.y - fy < 4.0
	var g := Vector3(gp.x, fy, gp.z)
	if _wake_last == Vector3.INF:
		_wake_last = g
	var d := Vector2(g.x - _wake_last.x, g.z - _wake_last.z).length()
	if d >= 2.2:
		if low:
			XpFx.call("trace", _wake_last, g, aw)
		_wake_wave += d
		_wake_last = g
		if _wake_wave >= (8.0 if Vfx.lite else 4.4):
			_wake_wave = 0.0
			QiFx.wave((g if low else gp) + Vector3.UP * 0.1, 2.8, XpWind.pal(aw)["mid"], 0.35, false, 0.04)
	_wake_dust -= dt
	if _wake_dust <= 0.0 and low:
		_wake_dust = 0.3 if Vfx.lite else 0.16
		var p := XpWind.pal(aw)
		var a := randf() * TAU
		Vfx.debris(g + Vector3(cos(a), 0.3, sin(a)) * 1.2, (Vector3(-sin(a), 1.6, cos(a))).normalized(), [Color(0.4, 0.38, 0.34), p["lo"], p["mid"]], 2, 7.0, 0.7)


# ---------- 旋风身（第 17 位）----------

static func form_node(h: Node3D) -> Node3D:
	if h == null or not is_instance_valid(h) or h.get_parent() == null:
		return null
	var n := h.get_parent().get_node_or_null(FORM_NAME)
	if n is Node3D and is_instance_valid(n) and not bool(n.call("dying")):
		return n as Node3D
	return null


## 人藏进旋风里（on）/ 出来（off）。本机 kit 和远端 look.set_form 都调这个
static func set_whirl(h: Node3D, on: bool, aw_on: bool) -> void:
	if h == null or not is_instance_valid(h):
		return
	var cur := form_node(h)
	if on:
		h.visible = false
		if cur != null:
			cur.call("set_aw", aw_on)
			return
		var par := h.get_parent() as Node3D
		if par == null:
			return
		var w := XpWind.make(3.2, 0.45, 1.5, aw_on, XpWind.K_BODY)
		w.name = FORM_NAME
		par.add_child(w)
		w.position = Vector3(0.0, -0.2, 0.0)
		w.call("grow", 0.22)
	else:
		h.visible = true
		if cur != null:
			cur.name = FORM_NAME + "_out"
			cur.call("flash", 0.8, 0.2)
			cur.call("fade", 0.3)


# ---------- 描边（照 zp_body：觉醒描边在的时候让给它）----------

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
	hero.call("set_outline", k, XpWind.pal(aw)["mid"])


func _tick_line() -> void:
	if _awake_line_busy():
		_line_set = -1.0
		return
	_set_line(0.0 if _dying else OUTLINE_K * _born)


# ---------- 摘掉 ----------

func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	_set_line(0.0)
	set_whirl(hero, false, aw)
	for w: Variant in _minis:
		if is_instance_valid(w):
			w.call("fade", maxf(fade, 0.05))
	_minis.clear()
	for a: Variant in _arms:
		if is_instance_valid(a):
			(a as Node).queue_free()
	_arms.clear()
	if fade <= 0.0:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_interval(fade + 0.1)
	tw.tween_callback(queue_free)


func minis_n() -> int:
	var n := 0
	for w: Variant in _minis:
		if is_instance_valid(w):
			n += 1
	return n


func arms_n() -> int:
	var n := 0
	for a: Variant in _arms:
		if is_instance_valid(a):
			n += 1
	return n
