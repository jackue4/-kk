extends Node3D
## 上古传承「雷神宙斯」的雷桩（2026-12-07 第二版外观；方向 _tasks/inherit/leishen_zeus/ART_DIRECTION.md）：一根斜插在地上的雷矛 = 场上的锚点。
## 只管样子，联动 / 判定在 kit。
## 画法：雷矛（lz_spear.stick_ground：入地的火花 / 尘环 / 光斑、矛身爬电、地面烧白的一块 —— 雷桩把那一块放大）
##   + 脚下再铺一层呼吸着的贴地白光 + 一圈粗细不匀的细光环（慢慢转，标出「这是个锚点」）+ 缓缓升起的灰烟 + 隔一会儿从地面往矛身上窜的细电。
##   两根桩之间的雷网 = 离地 1 米的一根细白电丝：一条绷直的细光线（带辉光、沿线有明暗流动）+ 缠着它轻轻抖的一道细电，隔一两秒连闪两下。看得清但不刺眼。
## 用法（接口和第一版一样）：
##   var r := LzRod.make(Vfx.root, pos, 2.4, aw, 6.0, {"dir": 入射方向, "spear": 已经飞到的那根矛})
##       opts：dir（y > 0 当地面法线，否则当入射方向；缺省随机斜一点）· spear（接管一根现成的雷矛，不再新建）· quiet（不放入地余波：联机补建）
##   r.pulse(radius := 0.0)        # 桩「响」一下：贴地胀开的光液环 + 空间波动 + 地面和矛一亮 + 几道贴地窜出去的电 + 横向光斑（radius 缺省 3 米 × 大小）
##   r.link_to(other, on := true)  # 和另一根桩之间拉 / 撤雷网（一对桩只画一道，谁调都行；对面没了自动撤）
##   r.pop()                       # 散掉（矛碎成光、地上的光熄掉、留一缕烟）；life 到了自己 pop
##   读：left() · spear() · link_point() · linked(other) · alive()   信号：ended(why)（pop / expire / taken = 矛被拔走）
## 时间走战斗时钟。着色器只用 lzn_light。故意不写 class_name。

const Sp := preload("res://scripts/inherit/leishen_zeus/lz_spear.gd")
const P := preload("res://scripts/inherit/leishen_zeus/lz_pal.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const Combat := preload("res://scripts/combat.gd")
const PATH := "res://scripts/inherit/leishen_zeus/lz_rod.gd"
const LINK_THICK := 0.02
const LINK_H := 1.0
const SCORCH_K := 1.45

signal ended(why: String)

var aw := false
var size := 2.4

var _life := 6.0
var _age := 0.0
var _spear: WeakRef = null
var _ring: MeshInstance3D = null
var _gnd: MeshInstance3D = null
var _smoke: CPUParticles3D = null
var _ring_r := 0.9
var _kw := 1.0
var _links := {}
var _link_t := 0.0
var _up_t := 0.35
var _flash := 0.0
var _dead := false
var _dying := -1.0
var _seed := 0.0


static func make(parent: Node, pos: Vector3, sz := 2.4, aw_on := false, life := 6.0, opts := {}) -> Node3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var me: Node3D = (load(PATH) as GDScript).new()
	me.set("aw", aw_on)
	me.set("size", sz)
	me.set("_life", life)
	me.add_to_group(Sp.GROUP)
	parent.add_child(me)
	me.call("_setup", pos, opts)
	return me


static func ring_mat(aw_on: bool) -> ShaderMaterial:
	return Sp.shared_mat("rodring", aw_on, {"width": 0.05, "core_w": 0.2, "glow_k": 0.6, "shade": 0.45, "fringe": 0.25, "flow": 0.35, "noise_k": 0.6, "noise_scale": 2.0, "px_min": 1.2})


static func link_mat(aw_on: bool) -> ShaderMaterial:
	return Sp.shared_mat("link", aw_on, {"width": 0.07, "core_w": 0.12, "glow_k": 0.6, "shade": 0.58, "fringe": 0.12, "flow": 1.6, "noise_k": 0.55, "noise_scale": 5.0, "px_min": 1.3})


func _setup(pos: Vector3, opts: Dictionary) -> void:
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, pos)
	_seed = randf() * 9.0
	_kw = pow(size / 2.4, 0.86)
	_ring_r = 0.95 * _kw
	var quiet := bool(opts.get("quiet", false))
	var dir: Vector3 = opts.get("dir", Vector3.UP)
	var sp: Node3D = null
	var given: Variant = opts.get("spear", null)
	if given is Node3D and is_instance_valid(given) and int((given as Node3D).get("state")) != Sp.S.DEAD:
		sp = given
		sp.call("set_aw", aw)
	else:
		sp = Sp.make(self, size, aw)
	if sp != null:
		_spear = weakref(sp)
		sp.set("scorch_k", SCORCH_K)
		if not bool(sp.call("is_anchor")) or opts.has("dir"):
			sp.call("stick_ground", pos, dir, _life + 1.0, quiet)
		else:
			sp.set("_life", _life + 1.0)
	# 贴地的一层白光（呼吸）+ 一圈细光环
	_gnd = Sp._mi(Sp.quad(), Sp.shared_mat("gglow", aw, {"shape": 2, "kind": 1, "core_w": 0.0, "glow_k": 0.6, "shade": 0.32}), self)
	_gnd.position = Vector3(0.0, 0.05, 0.0)
	_gnd.rotation.x = -PI * 0.5
	_gnd.scale = Vector3.ONE * _ring_r * 4.2
	_gnd.set_instance_shader_parameter("fade", 0.0)
	_ring = Sp._mi(Sp.ring_mesh(1), ring_mat(aw), self)
	_ring.position = Vector3(0.0, 0.06, 0.0)
	_ring.rotation = Vector3(-PI * 0.5, randf() * TAU, 0.0)
	_ring.scale = Vector3.ONE * _ring_r * 0.3
	_ring.extra_cull_margin = _ring_r
	_ring.set_instance_shader_parameter("seed", _seed)
	_ring.set_instance_shader_parameter("wk", _kw)
	# 缓缓升起的烟
	_smoke = Sp.smoke_emitter(aw, 3 if Vfx.lite else 6, 0.75 * _kw, 1.7)
	add_child(_smoke)
	_smoke.position = Vector3(0.0, 0.15 * _kw, 0.0)
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_smoke.emission_sphere_radius = 0.35 * _kw
	_smoke.emitting = true
	_flash = 0.0 if quiet else 1.0


func spear() -> Node3D:
	if _spear == null:
		return null
	var s: Variant = _spear.get_ref()
	if s == null or not is_instance_valid(s) or int((s as Node3D).get("state")) == Sp.S.DEAD:
		return null
	return s as Node3D


func left() -> float:
	return maxf(_life, 0.0)


func alive() -> bool:
	return not _dead and _dying < 0.0


## 雷网接在桩的哪：矛身上离地 1 米左右的那一点
func link_point() -> Vector3:
	var want := global_position.y + LINK_H * clampf(_kw, 1.0, 1.8)
	var s := spear()
	if s == null:
		return Vector3(global_position.x, want, global_position.z)
	var best := global_position + Vector3.UP * LINK_H
	var bd := 1e9
	for i in 9:
		var p: Vector3 = s.call("shaft_pos", 0.15 + 0.1 * float(i))
		if absf(p.y - want) < bd:
			bd = absf(p.y - want)
			best = p
	return best


func linked(other: Node3D) -> bool:
	return other != null and is_instance_valid(other) and _links.has(other.get_instance_id())


func pulse(radius := 0.0) -> void:
	if not alive():
		return
	var r := radius if radius > 0.0 else 3.0 * _kw
	var g := global_position + Vector3.UP * 0.08
	QiFx.wave(g, r, P.glow(aw), 0.36, false, 0.05)
	Sp.light_ring(self, g, Vector3.UP, _ring_r * 0.5, r, aw, 0.34, 0.9)
	Sp.flare(self, global_position + Vector3.UP * 0.3 * _kw, 4.0 * pow(_kw, 0.7), aw, 0.8, 0.14)
	Sp.ground_bloom(self, g, 0.95 * _kw, aw, 0.8, 0.4)
	_flash = 1.0
	var s := spear()
	if s != null:
		s.call("surge", 0.1)
		s.call("flash", 1.0)
		s.set("_heat", 1.0)
	var n := 2 if Vfx.lite else 4
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * float(i) / float(n) + randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		Sp.arc(self, g + out * _ring_r * 0.8, global_position + Vector3.UP * 0.06 + out * minf(r * 0.8, _ring_r + 1.6 * _kw),
				0.02 * _kw, aw, 0.18, 0.2 * _kw, 2)


func _link_amp(a: Vector3, b: Vector3) -> float:
	return clampf(a.distance_to(b) * 0.012, 0.06, 0.2)


static func _line_place(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var ln := d.length()
	if ln < 1e-3:
		return
	d /= ln
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(-d, up) * Basis.from_scale(Vector3(1.0, 1.0, ln)), a)


func link_to(other: Node3D, on := true) -> void:
	if other == null or not is_instance_valid(other) or other == self:
		return
	var id := other.get_instance_id()
	if not on:
		_unlink(id)
		if other.has_method("_unlink"):
			other.call("_unlink", get_instance_id())
		return
	if not alive() or _links.has(id):
		return
	var ol: Variant = other.get("_links")
	if ol is Dictionary and (ol as Dictionary).has(get_instance_id()):
		return
	var a := link_point()
	var b: Vector3 = other.call("link_point") if other.has_method("link_point") else other.global_position + Vector3.UP * LINK_H
	var line := Sp._mi(Sp.line_mesh(2), link_mat(aw), self)
	line.top_level = true
	line.extra_cull_margin = 1.0
	line.set_instance_shader_parameter("seed", randf() * 9.0)
	_line_place(line, a, b)
	var arc := Sp.arc(self, a, b, LINK_THICK, aw, -1.0, _link_amp(a, b), 1, true)
	# hit = 连闪还剩多久（接上的那一下先闪一次）；next = 下一次连闪
	_links[id] = {"wr": weakref(other), "arc": arc, "line": line, "hit": 0.22, "next": randf_range(1.2, 2.4)}
	# 接上的那一下：粗一点的一道打过去，两头的矛鼓亮一下
	Sp.bolt(self, a, b, 0.045, aw, 0.22)
	var s := spear()
	if s != null:
		s.call("surge", 0.08)
	if other.has_method("spear"):
		var os: Variant = other.call("spear")
		if os is Node3D:
			(os as Node3D).call("surge", 0.08)


func _unlink(id: int) -> void:
	if not _links.has(id):
		return
	var e: Dictionary = _links[id]
	_links.erase(id)
	for key: String in ["arc", "line"]:
		var n: Variant = e.get(key)
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()


func set_aw(aw_on: bool) -> void:
	if aw == aw_on:
		return
	aw = aw_on
	if _ring != null:
		_ring.material_override = ring_mat(aw)
	if _gnd != null:
		_gnd.material_override = Sp.shared_mat("gglow", aw)
	if _smoke != null:
		_smoke.material_override = Sp.shared_mat("smoke", aw)
	_flash = 1.0
	var s := spear()
	if s != null:
		s.call("set_aw", aw)
	for id: int in _links:
		var e: Dictionary = _links[id]
		var arc: Variant = e.get("arc")
		if arc != null and is_instance_valid(arc):
			(arc as MeshInstance3D).material_override = Sp.arc_mat(aw)
		var line: Variant = e.get("line")
		if line != null and is_instance_valid(line):
			(line as MeshInstance3D).material_override = link_mat(aw)


func pop() -> void:
	_end("pop")


func _end(why: String) -> void:
	if _dead or _dying >= 0.0:
		return
	_dying = 0.3
	ended.emit(why)
	var s := spear()
	if s != null and bool(s.call("is_anchor")):
		s.call("pop")
	for id: int in _links.keys():
		_unlink(id)
	if _smoke != null:
		_smoke.emitting = false
	if is_inside_tree() and Sp._root_ok() and why != "taken":
		Sp.smoke(Vfx.root, global_position + Vector3.UP * 0.3 * _kw, 2 if Vfx.lite else 4, aw, 0.9 * _kw, 0.6, 1.0, 0.4 * _kw)


func _cam_d() -> float:
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	return c.global_position.distance_to(global_position) if c != null else 99.0


func _process(dt: float) -> void:
	if _dead:
		return
	var cdt := Combat.cdt(dt)
	dt = minf(dt, 0.05)
	_age += dt
	if _dying >= 0.0:
		_dying -= dt
		var k := clampf(_dying / 0.3, 0.0, 1.0)
		_ring.set_instance_shader_parameter("fade", k * k)
		_gnd.set_instance_shader_parameter("fade", k * 0.6)
		if _dying <= 0.0:
			_dead = true
			queue_free()
		return
	_life -= cdt
	if _life <= 0.0:
		_end("expire")
		return
	# 矛被人拔走 / 召回了（不再插着）：桩跟着没，矛不动它
	var sp := spear()
	if sp == null or not bool(sp.call("is_anchor")):
		_end("taken")
		return
	if _flash > 0.0:
		_flash = maxf(_flash - dt * 3.2, 0.0)
	# 细光环：0.3 秒里胀出来（过冲一点），之后慢慢转、呼吸；最后一秒暗下去提醒要没了
	var grow := 1.0 - pow(1.0 - clampf(_age / 0.3, 0.0, 1.0), 3.0)
	var last := smoothstep(0.0, 1.0, _life)
	var breathe := 0.8 + 0.2 * sin(_age * 2.6 + _seed)
	_ring.scale = Vector3.ONE * _ring_r * (0.3 + 0.7 * grow) * (1.0 + 0.12 * sin(clampf(_age / 0.3, 0.0, 1.0) * PI))
	_ring.rotation.y += dt * 0.55
	_ring.set_instance_shader_parameter("fade", (0.75 * breathe + _flash * 0.9) * grow * (0.35 + 0.65 * last))
	_gnd.set_instance_shader_parameter("fade", (0.5 * breathe + _flash * 0.8) * grow * (0.4 + 0.6 * last))
	# 雷网
	if not _links.is_empty():
		_link_t -= dt
		var reshape := _link_t <= 0.0
		if reshape:
			_link_t = 1.0 / 7.0
		var a := link_point()
		for id: int in _links.keys():
			var e: Dictionary = _links[id]
			var o: Variant = (e["wr"] as WeakRef).get_ref()
			if o == null or not is_instance_valid(o) or not (o as Node3D).is_inside_tree() or (o.has_method("alive") and not bool(o.call("alive"))):
				_unlink(id)
				continue
			var b: Vector3 = o.call("link_point") if o.has_method("link_point") else (o as Node3D).global_position + Vector3.UP * LINK_H
			# 连闪：0.22 秒里亮两下（平滑起落，不是开关）
			var hit := float(e["hit"])
			var nx := float(e["next"]) - dt
			if nx <= 0.0:
				nx = randf_range(1.3, 2.6)
				hit = 0.22
			e["next"] = nx
			var boost := 0.0
			if hit > 0.0:
				hit -= dt
				e["hit"] = hit
				var u := 1.0 - clampf(hit / 0.22, 0.0, 1.0)
				boost = pow(absf(sin(u * TAU)), 1.5) * (1.0 - 0.4 * u)
			var line: Variant = e.get("line")
			if line != null and is_instance_valid(line):
				_line_place(line as MeshInstance3D, a, b)
				(line as MeshInstance3D).set_instance_shader_parameter("fade", 0.8 + 0.12 * sin(_age * 9.0 + float(id % 7)) + boost * 0.7)
				(line as MeshInstance3D).set_instance_shader_parameter("wk", 1.0 + boost * 0.8)
			var arc: Variant = e.get("arc")
			if arc != null and is_instance_valid(arc):
				if reshape:
					Sp.arc_place(arc as MeshInstance3D, a, b, _link_amp(a, b) * (1.0 + boost))
				(arc as MeshInstance3D).set_instance_shader_parameter("fade", 0.42 + boost * 0.9)
	# 从地面往矛身上窜的细电
	_up_t -= dt
	if _up_t <= 0.0:
		_up_t = randf_range(1.1, 1.9) if Vfx.lite else randf_range(0.5, 1.0)
		if _cam_d() > 3.0:
			var ang := randf() * TAU
			var p := global_position + Vector3(cos(ang), 0.0, sin(ang)) * _ring_r * randf_range(0.6, 1.0) + Vector3.UP * 0.05
			var q: Vector3 = sp.call("shaft_pos", randf_range(0.25, 0.7))
			Sp.arc(self, p, q, 0.015 * clampf(_kw, 1.0, 2.5), aw, 0.13, 0.12 * _kw, 2)


## 预热：雷桩用的全是 lz_spear.warm_nodes() 里那个着色器，这里只把细环 / 电丝的材质和网格先建好
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	var ri := Sp._mi(Sp.ring_mesh(1), ring_mat(false), null)
	ri.scale = Vector3.ONE * 0.1
	out.append(ri)
	var li := Sp._mi(Sp.line_mesh(2), link_mat(false), null)
	li.scale = Vector3(1.0, 1.0, 0.3)
	out.append(li)
	return out
