extends Node3D
## 熔岩崩拳的常驻外形（身份证；手册第一条：6 米外一眼看出开了传承）。挂在 VoxelHero 下（名 RbBody），本机主角（kit 的 on_fruit_begin）
## 和联机木偶（look_rongyan_bengquan.attach_half）同一套。
## 2026-12-02 用户：「不要用实体建模，都用虚影，地上掉下的贴图也不好看」→ 第二版：身上不挂任何实心件、地上不烙贴图，全是光和火：
##   · 熔环：每条前臂两圈熔岩色的细环（腕一圈、小臂一圈），斜着慢慢转、呼吸；出拳 / 砸地时鼓亮变大（佛掌第三版「几个光环」同一个思路，换成熔岩色）
##   · 炎拳：两只拳头一直裹着一团往上舔的火（dragon_breath 火团，暗边、手机减半），往下滴熔岩火星
##   · 绕身熔魂：5 团（手机 4 团）火球在胸口高度斜着绕圈，身后拖一小截火尾 —— 跟随镜头在人身后、手被身子挡住，绕身的一圈两边都露得出来，
##     从身后靠它认人；出拳时往外一胀
##   · 步步生火：走 / 跑 / 贴地飞时每一步脚下窜起两三条小火苗（不烙地面贴图）
##   · 身上一圈暗橙描边（VoxelHero.set_outline，觉醒描边在的时候让给它）
## 觉醒：set_aw(true) → 环 / 火 / 熔魂转金熔。只管画；释放时自己把描边还回去。故意不写 class_name。

const RbFx := preload("res://scripts/inherit/rongyan_bengquan/rb_fx.gd")

const NODE_NAME := "RbBody"
const STEP_LIFE := 1.4
const OUTLINE_K := 0.55
const ORB_N := 5
const ORB_N_LITE := 4
const ORB_R := 0.95            # 绕身半径（米）
const ORB_SIZE := 0.55          # 熔魂火球多大（米）：手机 6 米外读得出（≥ 0.2 米还要算上火团边缘是虚的）
const ORB_SPIN := 1.5

var hero: Node3D = null
var aw := false
var _rings: Array = []
var _ring_mat: StandardMaterial3D = null
var _drv: Node3D = null
var _t := 0.0
var _step_t := 0.0
var _side := 1.0
var _last := Vector3.INF
var _spd := 0.0
var _born := 0.0
var _dying := false
var _flare := 0.0
var _fade := 1.0
var _steps: Array = []         # 最近几步的时刻（自检数）
var _step_q: Array = []        # 等火团驱动去放的脚步火苗：位置
var _orb_n := ORB_N
var _line_set := -1.0
var _line_col := Color(0.85, 0.3, 0.05)
var _owner_wr: WeakRef = null


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/rongyan_bengquan/rb_body.gd") as GDScript).new()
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
	_orb_n = ORB_N_LITE if Vfx.lite else ORB_N
	_build_rings()
	_start_fire()
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	for r: Variant in _rings:
		if is_instance_valid(r):
			(r as Node).queue_free()


# ---------- 熔环 ----------

func _ring_col() -> Color:
	return Color(1.0, 0.78, 0.32) if aw else Color(1.0, 0.45, 0.08)


func _build_rings() -> void:
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_mat.disable_fog = true
	_ring_mat.albedo_color = _ring_col()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.76
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 6
	for i in 4:      # 右腕 / 右小臂 / 左腕 / 左小臂
		var r := MeshInstance3D.new()
		r.name = "RbRing%d" % i
		r.mesh = tm
		r.material_override = _ring_mat
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(r)
		r.top_level = true
		r.visible = false
		_rings.append(r)


func hand_pos(right := true) -> Vector3:
	if not is_instance_valid(hero):
		return global_position
	var j := hero.get("hand_r" if right else "hand_l") as Node3D
	if j == null:
		return hero.global_position + Vector3.UP * 1.0
	return j.global_transform * Vector3(0, -0.07, 0)


func _tick_rings() -> void:
	var hy := hero.global_basis.y.length()
	var breathe := 0.5 + 0.5 * sin(_t * 3.2)
	var vis := not _dying and hero.is_visible_in_tree()
	for i in _rings.size():
		var r: MeshInstance3D = _rings[i]
		if not is_instance_valid(r):
			continue
		r.visible = vis
		var right := i < 2
		var hp := hand_pos(right)
		var fj := hero.get("fore_r" if right else "fore_l") as Node3D
		var ep := fj.global_position if fj != null else hp + Vector3.UP * 0.3 * hy
		var ax := hp - ep
		ax = ax.normalized() if ax.length_squared() > 1e-5 else Vector3.UP
		var at := hp.lerp(ep, 0.1 if i % 2 == 0 else 0.6)
		var rad := (0.2 if i % 2 == 0 else 0.17) * hy * (1.0 + 0.5 * _flare) * minf(_born * 1.6, 1.0)
		var ref := Vector3.FORWARD if absf(ax.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		var x := ref.cross(ax).normalized()
		var bs := Basis(x, ax, x.cross(ax)).rotated(ax, _t * (2.4 if i % 2 == 0 else -1.8))
		bs = bs.rotated(x, 0.3)
		r.global_transform = Transform3D(bs.scaled(Vector3(rad, rad * 1.8, rad)), at)
	var c := _ring_col()
	_ring_mat.albedo_color = Color(c.r, c.g, c.b, clampf(0.75 + 0.2 * breathe + 0.3 * _flare, 0.0, 1.0) * _fade)


# ---------- 炎拳 / 熔魂 / 步步生火（一个火团驱动全包）----------

func _chest() -> Vector3:
	var up := hero.get("upper") as Node3D
	if up != null:
		return up.global_position + Vector3.UP * 0.12
	return hero.global_position + Vector3.UP * 1.0


func _fwd() -> Vector3:
	var v := hero.get_parent() as Node3D
	var f := -(v.global_basis.z if v != null else hero.global_basis.z)
	f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD


## 第 i 团熔魂现在在哪（世界）：斜着的一圈 —— 朝人前方压低、身后抬高（从身后看两边都露得出来）
func orb_pos(i: int) -> Vector3:
	var hy := hero.global_basis.y.length()
	var a := _t * ORB_SPIN + TAU * float(i) / float(maxi(_orb_n, 1))
	var r := ORB_R * hy * (1.0 + 0.4 * _flare) * minf(_born * 1.4, 1.0)
	var f := _fwd()
	var side := f.cross(Vector3.UP).normalized()
	var o := (side * cos(a) + f * sin(a)) * r
	o.y = -sin(a) * 0.24 * hy + sin(_t * 2.1 + float(i)) * 0.06
	return _chest() + o


func _start_fire() -> void:
	if _drv != null and is_instance_valid(_drv):
		_drv.set("tick_fn", Callable())
	var wr: WeakRef = weakref(self)
	var lite := Vfx.lite
	var st := {"fist": 0.0, "orb": 0.0, "drip": 0.0}
	var tick := func(nd: Variant, dt: float, _tt: float) -> bool:
		var me: Variant = wr.get_ref()
		if me == null or not is_instance_valid(me) or bool((me as Node).get("_dying")):
			return false
		var b := me as Node3D
		var h: Variant = b.get("hero")
		if h == null or not is_instance_valid(h) or not (h as Node3D).is_visible_in_tree():
			return true
		var fl := float(b.get("_flare"))
		var hy := (h as Node3D).global_basis.y.length()
		# 炎拳：两只拳头裹着往上舔的火
		st["fist"] = float(st["fist"]) + dt * (34.0 + 40.0 * fl) * (0.5 if lite else 1.0)
		while float(st["fist"]) >= 1.0:
			st["fist"] = float(st["fist"]) - 1.0
			var p: Vector3 = b.call("hand_pos", randf() < 0.5)
			nd.puff(p + Vector3(randf_range(-0.07, 0.07), 0.0, randf_range(-0.07, 0.07)) * hy, Vector3(randf_range(-0.3, 0.3), randf_range(1.6, 2.6) + 2.5 * fl, randf_range(-0.3, 0.3)) * hy,
					randf_range(0.26, 0.36), 0.2 * hy, (0.5 + 0.3 * fl) * hy, randf_range(0.65, 1.0), 1.8, 1.5, 2.0, 1.0)
		# 熔魂：每团每秒放几十个小火团在原地 —— 头亮、身后拖一截渐小的火尾
		var n := int(b.get("_orb_n"))
		st["orb"] = float(st["orb"]) + dt * float(n) * (46.0 if not lite else 24.0)
		var k := 0
		while float(st["orb"]) >= 1.0:
			st["orb"] = float(st["orb"]) - 1.0
			var op: Vector3 = b.call("orb_pos", k % n)
			k += 1
			nd.puff(op, Vector3(0.0, 0.5, 0.0), randf_range(0.26, 0.34), ORB_SIZE * hy, 0.14 * hy, randf_range(0.8, 1.0), 1.0, 0.0, 0.0, 1.0)
		# 拳上往下滴的熔岩火星
		st["drip"] = float(st["drip"]) + dt * (3.0 if not lite else 1.5)
		while float(st["drip"]) >= 1.0:
			st["drip"] = float(st["drip"]) - 1.0
			var p2: Vector3 = b.call("hand_pos", randf() < 0.5)
			nd.puff(p2 + Vector3.DOWN * 0.08, Vector3(0.0, -1.0, 0.0), 0.5, 0.08, 0.05, 1.0, 2.6, 0.0, -14.0, 1.0)
		# 步步生火：脚下窜两三条小火苗
		var q: Array = b.get("_step_q")
		while not q.is_empty():
			var at: Vector3 = q.pop_back()
			for j in (3 if not lite else 2):
				nd.puff(at + Vector3(randf_range(-0.15, 0.15), 0.1, randf_range(-0.15, 0.15)), Vector3(randf_range(-0.3, 0.3), randf_range(2.2, 3.2), randf_range(-0.3, 0.3)),
						randf_range(0.3, 0.42), 0.14, randf_range(0.32, 0.5), randf_range(0.55, 0.95), 1.8, 1.5, 1.5, 1.0)
		return true
	_drv = RbFx.driver(aw, tick, 180 if not lite else 80)


func _tick_steps(dt: float) -> void:
	var p := hero.global_position
	var g := RbFx.floor_at(p)
	var h := p.y - g
	if _last != Vector3.INF and dt > 0.0:
		var v := Vector3(p.x - _last.x, 0.0, p.z - _last.z).length() / dt
		_spd = lerpf(_spd, minf(v, 40.0), 1.0 - exp(-dt * 8.0))
	_last = p
	_step_t -= dt
	if not _dying and hero.is_visible_in_tree() and h < 2.0 and _spd > 1.6 and _spd < 30.0 and _step_t <= 0.0:
		_step_t = clampf(1.2 / _spd, 0.15, 0.4)
		_side = -_side
		var right := _fwd().cross(Vector3.UP).normalized()
		_step_q.append(Vector3(p.x, g, p.z) + right * 0.2 * _side)
		_steps.append(_t)
	while not _steps.is_empty() and _t - float(_steps[0]) > STEP_LIFE:
		_steps.pop_front()


# ---------- 描边（和觉醒描边共用那一遍，觉醒在的时候让给它）----------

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
	_set_line(0.0 if _dying else OUTLINE_K * minf(_born * 2.0, 1.0))


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt / 0.5, 1.0)
	_flare = maxf(_flare - dt * 2.5, 0.0)
	_tick_steps(dt)
	_tick_rings()
	_tick_line()


## 拳头鼓亮一下（出拳 / 砸地）：环胀大、火更旺、熔魂往外一胀
func flare(v := 1.0) -> void:
	_flare = maxf(_flare, v)


func set_aw(on: bool) -> void:
	var was := aw
	aw = on
	_line_col = Color(1.0, 0.62, 0.15) if on else Color(0.85, 0.3, 0.05)
	_line_set = -1.0
	if was != on:
		_start_fire()      # 火团配色是建驱动时定的：换一个
		_flare = 1.0


func detach(fade := 0.3) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	_set_line(0.0)
	if fade <= 0.0:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_method(func(x: float) -> void: _fade = x, 1.0, 0.0, fade)
	tw.tween_callback(queue_free)


## 自检：熔环几圈（4）
func parts_n() -> int:
	var n := 0
	for r: Variant in _rings:
		if is_instance_valid(r):
			n += 1
	return n


## 自检：最近 1.4 秒里走了几步（每步脚下窜火苗）
func feet_live() -> int:
	return _steps.size()


## 预热：熔环的材质（不受光、半透明、不剔背面的 StandardMaterial3D 组合）
static func warm_nodes() -> Array:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.albedo_color = Color(1.0, 0.45, 0.08, 0.8)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.84
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * 0.2
	return [mi]
