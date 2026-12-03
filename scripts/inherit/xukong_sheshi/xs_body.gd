extends Node3D
## 上古传承「虚空摄石」的常驻外形（2026-12-02；设计 _tasks/inherit/xukong_sheshi/DESIGN.md 第二节）—— 挂在 VoxelHero 下（名 XsBody），本机主角和联机木偶同一套：
##   · 绕身紫晶 = 弹药：0~6 颗切面紫晶（0.36~0.5 米、大小不一）在胸口高度斜着绕圈 —— 对手数得清你还有几颗（set_stones；用掉一颗飞出去、摄回来一颗补位）
##   · 掌心虚空：左手掌心一个小黑洞（0.3 米黑面 + 白边 + 青 / 品红色散，面朝镜头慢转）
##   · 背上两道白边裂纹（像空间裂了几道），一圈紫色描边（觉醒描边在的时候让给它）
## 觉醒：set_aw(true) 换星渊（蓝紫 + 白 + 淡金）。故意不写 class_name。

const XsFx := preload("res://scripts/inherit/xukong_sheshi/xs_fx.gd")
const DragonBody := preload("res://scripts/heroes/dragon_body.gd")

const NODE_NAME := "XsBody"
const STONE_MAX := 6
const ORBIT_R := 1.35
const ORBIT_H := 1.25
const SPIN := 1.4
const SIZES := [0.66, 0.5, 0.6, 0.48, 0.58, 0.54]      # 手机 6 米外数得清几颗（手册：绕身的小物件 ≥ 0.2 米且成圈排开）
const OUTLINE_K := 0.5
const LINE_COL := Color(0.55, 0.32, 1.0)
const LINE_COL_AW := Color(0.36, 0.44, 1.0)

var hero: Node3D = null
var aw := false
var stones := 0
var _crys: Array = []
var _void: Node3D = null
var _void_rims: Array = []
var _cracks: Array = []
var _crack_m: ShaderMaterial = null
var _t := 0.0
var _born := 0.0
var _dying := false
var _gather_t := -1.0
var _gather_dur := 0.3
var _line_set := -1.0
var _owner_wr: WeakRef = null


static func attach(h: Node3D, aw_on: bool) -> Node3D:
	if h == null or not is_instance_valid(h):
		return null
	var old := of(h)
	if old != null:
		old.call("set_aw", aw_on)
		return old
	var me: Node3D = (load("res://scripts/inherit/xukong_sheshi/xs_body.gd") as GDScript).new()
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
	_build_void()
	_build_cracks()
	_find_owner()


func _exit_tree() -> void:
	_set_line(0.0)
	if is_instance_valid(_void):
		_void.queue_free()
	for c: Variant in _cracks:
		if is_instance_valid(c):
			(c as Node).queue_free()


## 掌心虚空：挂在左手下（跟着手走），每帧面朝镜头
func _build_void() -> void:
	var joint := hero.get("hand_l") as Node3D
	if joint == null:
		joint = hero
	_void = Node3D.new()
	_void.name = "XsVoid"
	joint.add_child(_void)
	_void.position = Vector3(0.0, -0.12, 0.0) if joint != hero else Vector3(-0.45, 0.95, 0.0)
	var fill := MeshInstance3D.new()
	fill.mesh = XsFx.rift_fill_mesh()
	fill.material_override = XsFx.void_mat()
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_void.add_child(fill)
	for pair: Array in [["cyan", Vector3(0.05, 0.0, -0.02)], ["mag", Vector3(-0.05, 0.0, -0.02)], ["white", Vector3.ZERO]]:
		var rim := MeshInstance3D.new()
		rim.mesh = XsFx.rift_rim_mesh()
		rim.material_override = XsFx.mat(aw, str(pair[0]), 0.008)
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rim.position = pair[1]
		_void.add_child(rim)
		_void_rims.append(rim)


## 背上两道裂纹（白边，挂在 upper 后背）
func _build_cracks() -> void:
	var joint := hero.get("upper") as Node3D
	if joint == null:
		return
	var m: Dictionary = DragonBody._metrics(hero)
	var ub: AABB = m["upper"]
	var back_z := ub.position.z + ub.size.z + 0.02
	_crack_m = XsFx.mat(aw, "white", 0.008)
	var st := DragonBody._begin()
	var pts := [[Vector3(-0.12, ub.size.y * 0.9, 0), Vector3(-0.02, ub.size.y * 0.6, 0), Vector3(-0.1, ub.size.y * 0.35, 0), Vector3(0.02, ub.size.y * 0.1, 0)],
			[Vector3(0.14, ub.size.y * 0.8, 0), Vector3(0.08, ub.size.y * 0.55, 0), Vector3(0.16, ub.size.y * 0.3, 0)]]
	for line: Array in pts:
		for i in line.size() - 1:
			var a: Vector3 = line[i]
			var b: Vector3 = line[i + 1]
			DragonBody._prism(st, a, b, 0.035, 0.025, 0.02, 0.02, Vector3(0, 0, 1), Vector2(1.0, 1.0), Vector2(1.0, 1.0), 0.0)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _crack_m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0.0, ub.position.y, back_z)
	joint.add_child(mi)
	_cracks.append(mi)


# ---------- 给 kit / look 的接口 ----------

func set_aw(on: bool) -> void:
	if on == aw:
		return
	aw = on
	for c: Variant in _crys:
		if is_instance_valid(c):
			XsFx.apply_pal((c as MeshInstance3D).material_override as ShaderMaterial, aw, "crystal")
	_line_set = -1.0


func set_stones(n: int) -> void:
	n = clampi(n, 0, STONE_MAX)
	stones = n
	while _crys.size() > n:
		var c: MeshInstance3D = _crys.pop_back()
		if is_instance_valid(c):
			var m := c.material_override as ShaderMaterial
			var cw: WeakRef = weakref(c)
			var s0 := c.scale.x
			var tw := c.create_tween()
			tw.tween_method(func(t: float) -> void:
				var cc: Node3D = cw.get_ref() as Node3D
				if cc != null:
					cc.scale = Vector3.ONE * s0 * (1.0 + 0.5 * t)
				XsFx.set_fade(m, 1.0 - t), 0.0, 1.0, 0.14)
			tw.tween_callback(c.queue_free)
	while _crys.size() < n:
		var sz: float = SIZES[_crys.size() % SIZES.size()]
		var c := XsFx.crystal(sz, aw, self, 0.016)
		if c == null:
			break
		c.top_level = true
		c.set_meta("born", _t)
		c.set_meta("sz", sz)
		c.global_position = hero.global_position + Vector3.UP * ORBIT_H
		XsFx.pulse(c, c.material_override as ShaderMaterial, 0.6, 0.3)
		_crys.append(c)


## 紫晶收进掌心（坍缩 / 投石出手时）
func gather(dur := 0.3) -> void:
	_gather_t = 0.0
	_gather_dur = maxf(dur, 0.1)


## 掌心黑洞在哪（世界坐标）
func void_pos() -> Vector3:
	if is_instance_valid(_void) and _void.is_inside_tree():
		return _void.global_position
	return hero.global_position + Vector3.UP * 1.0


## 第 i 颗绕身紫晶在哪（投石从这里飞出去）
func stone_pos(i: int) -> Vector3:
	if i >= 0 and i < _crys.size() and is_instance_valid(_crys[i]):
		return (_crys[i] as Node3D).global_position
	return hero.global_position + Vector3.UP * ORBIT_H


func detach(fade := 0.25) -> void:
	if _dying:
		return
	_dying = true
	name = NODE_NAME + "_out"
	var mats: Array = []
	for c: Variant in _crys:
		if is_instance_valid(c):
			mats.append((c as MeshInstance3D).material_override)
	for r: Variant in _void_rims:
		if is_instance_valid(r):
			mats.append((r as MeshInstance3D).material_override)
	mats.append(_crack_m)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		for m: Variant in mats:
			XsFx.set_fade(m as Material, f)
		if is_instance_valid(_void):
			_void.scale = Vector3.ONE * maxf(f, 0.02), 1.0, 0.0, maxf(fade, 0.01))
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

func _process(dt: float) -> void:
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		queue_free()
		return
	_t += dt
	_born = minf(_born + dt * 2.6, 1.0)
	if _awake_line_busy():
		_line_set = -1.0
	else:
		_set_line(0.0 if _dying else OUTLINE_K * _born)
	# 掌心虚空：面朝镜头、慢转
	if is_instance_valid(_void) and _void.is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		var face := XsFx.door_basis(cam.global_position - _void.global_position) if cam != null else Basis.IDENTITY
		var k := 0.28 * maxf(_born, 0.05) * (1.0 + 0.08 * sin(_t * 5.0))
		_void.global_basis = face.rotated(face.z, _t * 1.5) * Basis.from_scale(Vector3(k, k, 1.0))
		for i in 2:
			var rim := _void_rims[i] as Node3D
			if is_instance_valid(rim):
				rim.position = Vector3((0.05 if i == 0 else -0.05) * randf_range(0.5, 1.5), randf_range(-0.02, 0.02), -0.02)
	# 绕身紫晶：胸口高度斜着绕圈；gather 时飞进掌心再回来
	var c := hero.global_position + Vector3.UP * ORBIT_H
	var vp := void_pos()
	var s := 0.0
	if _gather_t >= 0.0:
		_gather_t += dt
		var u := _gather_t / _gather_dur
		if u >= 1.0:
			_gather_t = -1.0
		else:
			s = sin(clampf(u, 0.0, 1.0) * PI)
	var n := _crys.size()
	for i in n:
		var cr := _crys[i] as Node3D
		if not is_instance_valid(cr):
			continue
		var a := _t * SPIN + TAU * float(i) / float(maxi(n, 1))
		var ring_p := c + Vector3(cos(a) * ORBIT_R, sin(a) * 0.35 + sin(_t * 2.6 + float(i)) * 0.06, sin(a) * ORBIT_R)
		var p := ring_p.lerp(vp, s)
		var grow := clampf((_t - float(cr.get_meta("born", 0.0))) / 0.25, 0.1, 1.0)
		var sz := float(cr.get_meta("sz", 0.42))
		cr.global_transform = Transform3D(Basis(Vector3.UP, _t * 2.2 + float(i)).rotated(Vector3(0.3, 0.0, 1.0).normalized(), 0.35) * Basis.from_scale(Vector3.ONE * sz * grow * (1.0 - 0.5 * s)), p)
