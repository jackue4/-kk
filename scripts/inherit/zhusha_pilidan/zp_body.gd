extends Node3D
## 朱砂霹雳弹（2026-12-02）的常驻外形（身份证；手册第一条：看不出开了传承 = 打回）。挂在 VoxelHero 下（名 ZpBody），本机和联机木偶同一套：
##   · 腰间三颗朱砂雷珠绕身慢转（半径 0.8 米、腰高、略斜，每颗 0.34 米，120° 拉开 —— 不是一串念珠）：深褐红本体 + 金箍 + 墨线，
##     引信头冒火星（朝镜头的软光点一跳一跳）。手机 6 米外读得出
##   · 雷珠 = E 的弹药：set_ammo(n) —— 扔一颗少一颗（缩掉），回一颗从腰间弹出来（鼓一下 + 火星）。对手看他腰上剩几颗就知道还能扔几颗
##   · 身上一圈淡朱砂描边（VoxelHero.set_outline；觉醒描边在的时候让给它）
##   · gather(to) 三颗飞到一点收起（觉醒 R 合成巨雷）· burst() 往外一炸再回来（吃下 / 觉醒开场）
## 觉醒：set_aw(true) → 雷珠转深紫 + 品红紫光。故意不写 class_name。

const ZpFx := preload("res://scripts/inherit/zhusha_pilidan/zp_fx.gd")

const NODE_NAME := "ZpBody"
const N := 3
const ORBIT_R := 0.8
const SIZE := 0.4
const SPIN := 1.7            # 绕圈角速度（弧度 / 秒）
const OUTLINE_K := 0.5

var hero: Node3D = null
var aw := false
var _mat: ShaderMaterial = null
var _pel: Array = []         # MeshInstance3D × 3（top_level）
var _dots: Array = []        # 引信火星
var _k: Array = [0.0, 0.0, 0.0]        # 每颗现在多大（0 收起 … 1）
var _want: Array = [1.0, 1.0, 1.0]
var _pos: Array = []                   # 每颗现在在哪（世界）
var _off: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]      # 往外炸的偏移（慢慢收回来）
var _ammo := N
var _gather_to := Vector3.INF
var _t := 0.0
var _born := 0.0
var _dying := false
var _line_set := -1.0
var _line_col := Color(0.95, 0.3, 0.12)
var _owner_wr: WeakRef = null


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/zhusha_pilidan/zp_body.gd") as GDScript).new()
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
	_mat = ZpFx.half_mat(aw, 0.018)
	var c := _waist()
	for i in N:
		var mi := ZpFx.pellet_node(0, aw, SIZE, _mat)
		mi.name = "ZpPellet%d" % i
		add_child(mi)
		mi.top_level = true
		mi.global_position = c
		_pel.append(mi)
		var d := ZpFx.ring_node(aw, true, 1, SIZE * 0.45, self)
		d.top_level = true
		_dots.append(d)
		_pos.append(c)
	_line_col = (ZpFx.pal(aw)["main"] as Color)
	_find_owner()
	set_ammo(N, false)


func _exit_tree() -> void:
	_set_line(0.0)


## 腰（雷珠圈的圆心）
func _waist() -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var hy := hero.global_basis.y.length()
	var up := hero.get("upper") as Node3D
	if up != null:
		return up.global_position + Vector3.UP * 0.05 * hy
	return hero.global_position + Vector3.UP * 0.95 * hy


## 弹药：前 n 颗亮着，后面的收起。pop = 回来的那颗弹一下
func set_ammo(n: int, pop := true) -> void:
	var was := _ammo
	_ammo = clampi(n, 0, N)
	for i in N:
		_want[i] = 1.0 if i < _ammo else 0.0
	if pop and _ammo > was:
		for i in range(was, _ammo):
			_k[i] = 0.2
			_off[i] = Vector3.UP * 0.25
			if i < _pos.size():
				ZpFx.pop(_pos[i], aw, 0.9)


func ammo() -> int:
	return _ammo


## 第 i 颗现在在哪（扔出去的那颗从这儿接过去）
func pellet_pos(i: int) -> Vector3:
	return _pos[clampi(i, 0, N - 1)] if not _pos.is_empty() else global_position


## 三颗飞到 to（世界）收起；to = INF 回来
func gather(to: Vector3) -> void:
	_gather_to = to


func burst() -> void:
	for i in N:
		var a := TAU * float(i) / float(N) + _t * SPIN
		_off[i] = Vector3(cos(a), 0.35, sin(a)) * 1.1
		_k[i] = minf(float(_k[i]) + 0.4, 1.4)


func set_aw(on: bool) -> void:
	var was := aw
	aw = on
	ZpFx.apply_pal(_mat, on)
	for d: Variant in _dots:
		if is_instance_valid(d):
			var m := (d as MeshInstance3D).material_override as ShaderMaterial
			var p := ZpFx.pal(on)
			m.set_shader_parameter("col_core", p["core"])
			m.set_shader_parameter("col_body", p["edge"])
			m.set_shader_parameter("col_ink", p["ink"])
	_line_col = (ZpFx.pal(on)["main"] as Color)
	_line_set = -1.0
	if was != on:
		burst()
		_pulse(0.8, 0.3)


func _pulse(v: float, dur: float) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("pulse", v)
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void: _mat.set_shader_parameter("pulse", x), v, 0.0, dur)


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.45, 1.0)
	var vis := hero.is_visible_in_tree()
	var c := _waist()
	var hy := hero.global_basis.y.length()
	var fwd := ZpFx.facing_of(hero)
	var side := fwd.cross(Vector3.UP).normalized() if fwd.length_squared() > 0.01 else Vector3.RIGHT
	for i in N:
		var a := _t * SPIN + TAU * float(i) / float(N)
		# 略斜的圈：前面低、后面高一点（从身后的镜头看是一圈，不是一条线）
		var o := (side * cos(a) + fwd * sin(a)) * ORBIT_R * hy
		o.y = -sin(a) * 0.14 * hy + sin(_t * 2.3 + float(i) * 2.1) * 0.04
		_off[i] = (_off[i] as Vector3).lerp(Vector3.ZERO, minf(1.0, dt * 3.5))
		var want := c + o + (_off[i] as Vector3)
		if _gather_to != Vector3.INF:
			want = _gather_to
		var cur: Vector3 = _pos[i]
		_pos[i] = cur.lerp(want, minf(1.0, dt * (9.0 if _gather_to != Vector3.INF else 14.0)))
		var target_k: float = 0.0 if _gather_to != Vector3.INF and (_pos[i] as Vector3).distance_to(_gather_to) < 0.4 else float(_want[i])
		_k[i] = move_toward(float(_k[i]), target_k * _born, dt * 4.5)
		var s: float = SIZE * float(_k[i])
		var mi := _pel[i] as MeshInstance3D
		mi.visible = vis and s > 0.01
		var b := Basis(Vector3.UP, a * 1.6 + float(i)).rotated(side, 0.3 * sin(_t * 1.3 + float(i)))
		mi.global_transform = Transform3D(b * Basis.from_scale(Vector3.ONE * maxf(s, 0.001)), _pos[i])
		var d := _dots[i] as MeshInstance3D
		d.visible = mi.visible
		var fl := 0.7 + 0.3 * sin(_t * 29.0 + float(i) * 2.3) * sin(_t * 13.0 + float(i))
		d.global_position = (_pos[i] as Vector3) + b * Vector3(0.06, 0.82, 0.0) * maxf(s, 0.001)
		d.scale = Vector3.ONE * maxf(s, 0.001) * 1.25 * fl
	_tick_line()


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
	hero.call("set_outline", k, _line_col)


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
	if fade <= 0.0:
		queue_free()
		return
	burst()
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void: ZpFx.set_fade(_mat, x), 1.0, 0.0, fade)
	tw.tween_callback(queue_free)


func pellets_n() -> int:
	var n := 0
	for i in N:
		if float(_k[i]) > 0.05:
			n += 1
	return n


static func warm_nodes() -> Array:
	return []
