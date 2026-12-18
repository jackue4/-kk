extends RefCounted
## NovaComic —— NovaFx 的漫画风一路（2026-12-14 负责人：「漫画的感觉不够，有点太写实了」，标杆 = 一段逐帧鉴赏录屏里的蓄力飞矛）。
## 和 nv.gd（噪声火、色温渐变）不是一个画法：平涂色块 + 硬档线 + 墨（墨线 / 墨星 / 墨方块）+ 笔触 + 锯齿爆花 + 四角星 + 菱形 + 一拍二 + 方格消融。
## 着色器 shaders/nova_fx/nvc_*.gdshader，公共头 nvc_inc.gdshaderinc；说明 / 逐帧拆解 _tasks/nova_fx/README.md「漫画风」；小样 _tasks/nova_fx/lab.gd 的 c_* 。
## 自己一个根（Nvc.ensure(父节点) 懒建，父节点没了跟着没、下次再建），不依赖 Nv.root —— 传承、招式、Boss 都能直接用。
## 时间走战斗时钟（Combat.cdt）。故意不写 class_name：const Nvc := preload("res://scripts/nova_fx/nvc.gd")。

const Combat := preload("res://scripts/combat.gd")
const NZ_A := preload("res://assets/nova_fx/nv_noise_a.png")
const NZ_B := preload("res://assets/nova_fx/nv_noise_b.png")
const SH_PART := preload("res://shaders/nova_fx/nvc_part.gdshader")
const SH_LANCE := preload("res://shaders/nova_fx/nvc_lance.gdshader")
const SH_BURST := preload("res://shaders/nova_fx/nvc_burst.gdshader")
const SH_STAR := preload("res://shaders/nova_fx/nvc_star.gdshader")
const SH_WISP := preload("res://shaders/nova_fx/nvc_wisp.gdshader")
const SH_POOL := preload("res://shaders/nova_fx/nvc_pool.gdshader")
const SH_GATE := preload("res://shaders/nova_fx/nvc_gate.gdshader")

## 粒子种类（nvc_part.gdshader）
const CUBE := 0
const DASH := 1
const STAR := 2
const DOT := 3
const PIXEL := 4

## 七色一套：墨 / 深 / 本色 / 亮 / 白 / 白的阴影 / 点缀
const PAL_BOLT := {      # 雷蓝（默认）
	"c_ink": Color(0.030, 0.022, 0.110), "c_deep": Color(0.085, 0.070, 0.520), "c_body": Color(0.200, 0.300, 1.000),
	"c_light": Color(0.450, 0.850, 1.000), "c_white": Color(1.0, 1.0, 1.0), "c_shade": Color(0.700, 0.720, 1.000), "c_acc": Color(1.000, 0.220, 0.640),
}
const PAL_GOLD := {      # 金赤（觉醒）
	"c_ink": Color(0.110, 0.020, 0.030), "c_deep": Color(0.560, 0.080, 0.050), "c_body": Color(1.000, 0.480, 0.100),
	"c_light": Color(1.000, 0.860, 0.420), "c_white": Color(1.0, 1.0, 0.96), "c_shade": Color(1.000, 0.860, 0.700), "c_acc": Color(1.000, 0.160, 0.300),
}
const PAL_WIND := {      # 白气浪（出膛那一扇、蓄力的气焰）
	"c_ink": Color(0.560, 0.600, 1.000), "c_deep": Color(0.640, 0.680, 1.000), "c_body": Color(0.800, 0.840, 1.000),
	"c_light": Color(0.920, 0.950, 1.000), "c_white": Color(1.0, 1.0, 1.0), "c_shade": Color(0.740, 0.760, 1.000), "c_acc": Color(0.860, 0.800, 1.000),
}

static var root: Node3D = null
static var lite := false
static var now := 0.0
static var _mm: MultiMesh = null
static var _pm: ShaderMaterial = null
static var _cap := 0
static var _head := 0
static var _quad: QuadMesh = null
static var _plane: PlaneMesh = null


## 按战斗时间跑的特效节点：每帧 tick(node, t, dt)，到 life 秒自己删（life <= 0 = 不自己删）
class Fx extends Node3D:
	var t := 0.0
	var life := 1.0
	var tick: Callable

	func _process(dt: float) -> void:
		var cdt: float = Combat.cdt(dt)
		t += cdt
		if tick.is_valid():
			tick.call(self, t, cdt)
		if life > 0.0 and t >= life:
			queue_free()


class Clock extends Node:
	var fn: Callable

	func _process(dt: float) -> void:
		fn.call(Combat.cdt(dt))


# ====================================================================
# 搭 / 拆
# ====================================================================

## 用之前调（可以每次都调）：根不在就挂到 parent 下面建一个。返回能不能用
static func ensure(parent: Node, is_lite := false) -> bool:
	if ok():
		return true
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return false
	lite = is_lite
	root = Node3D.new()
	root.name = "NovaComic"
	root.top_level = true
	parent.add_child(root)
	root.global_transform = Transform3D.IDENTITY
	now = 0.0
	var ck := Clock.new()
	ck.fn = _tick
	root.add_child(ck)
	_cap = 500 if lite else 1400
	_head = 0
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = quad()
	_mm.instance_count = _cap
	for i in _cap:
		_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0.0, -9999.0, 0.0)))
		_mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
	_pm = mat(SH_PART)
	_pm.render_priority = 3
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = _pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	root.add_child(mi)
	return true


static func clear() -> void:
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	_mm = null
	_pm = null


## 开机预热用：每个着色器一个小节点（调用方挂到场景里画几帧再删），免得第一次出手那一帧现编译卡一下
static func warm_nodes() -> Array:
	var out: Array = []
	for sh: Shader in [SH_LANCE, SH_BURST, SH_STAR, SH_WISP, SH_POOL, SH_GATE]:
		var mi := MeshInstance3D.new()
		mi.mesh = quad()
		mi.material_override = mat(sh, {"k": 0.3, "grow": 1.0, "len": 1.0, "rad": 0.2})
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis(Vector3.ZERO, Vector3(0.2, 0.2, 0.0), Vector3.ZERO), Vector3.ZERO))
	mm.set_instance_color(0, Color.WHITE)
	mm.set_instance_custom_data(0, Color(1.0e6, 0.0, 0.5, 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat(SH_PART)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.append(mmi)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bi := MeshInstance3D.new()
	bi.mesh = _ribbon(PackedVector3Array([Vector3(-0.2, 0.0, 0.0), Vector3(0.0, 0.1, 0.0), Vector3(0.2, 0.0, 0.0)]), Vector3(0.0, 0.0, 5.0), 0.05)
	bi.material_override = bm
	out.append(bi)
	return out


static func ok() -> bool:
	return root != null and is_instance_valid(root) and root.is_inside_tree()


static func _tick(dt: float) -> void:
	now += dt
	if _pm != null:
		_pm.set_shader_parameter("now", now)


static func mat(sh: Shader, params := {}, palette := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("nz_a", NZ_A)
	m.set_shader_parameter("nz_b", NZ_B)
	var pl: Dictionary = PAL_BOLT if palette.is_empty() else palette
	for k: String in pl:
		m.set_shader_parameter(k, pl[k])
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


static func run(life: float, tick: Callable, pos := Vector3.ZERO) -> Fx:
	var n := Fx.new()
	n.life = life
	n.tick = tick
	if ok():
		root.add_child(n)
		n.global_position = pos
	return n


static func mesh_node(mesh: Mesh, m: Material, parent: Node3D, margin := 4.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = margin
	parent.add_child(mi)
	return mi


static func quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(1.0, 1.0)
	return _quad


static func plane() -> PlaneMesh:
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(1.0, 1.0)
	return _plane


static func cnt(n: int) -> int:
	return maxi(n / 2, 1) if lite else n


static func rand_dir() -> Vector3:
	var v := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	return v.normalized() if v.length_squared() > 0.0001 else Vector3.UP


## 垂直于 d 的两个方向
static func _perp(d: Vector3) -> Array[Vector3]:
	var up := Vector3.UP if absf(d.y) < 0.92 else Vector3.RIGHT
	var r := d.cross(up).normalized()
	return [r, r.cross(d).normalized()]


## 节点摆到 pos、−Z 朝 dir
static func aim(n: Node3D, pos: Vector3, dir: Vector3) -> void:
	var d := dir.normalized() if dir.length_squared() > 0.000001 else Vector3.FORWARD
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	n.global_transform = Transform3D(Basis.looking_at(d, up), pos)


# ====================================================================
# 粒子
# ====================================================================

static func emit(type: int, p: Vector3, v: Vector3, life: float, s0: float, s1: float, drag := 0.0, acc := 0.0, spin := 1.0, tint := Color.WHITE) -> void:
	if _mm == null or not ok():
		return
	var i := _head
	_head = (i + 1) % _cap
	_mm.set_instance_transform(i, Transform3D(Basis(v, Vector3(s0, s1, drag), Vector3(acc, spin, now)), p))
	_mm.set_instance_color(i, tint)
	_mm.set_instance_custom_data(i, Color(life, float(type), randf(), 0.0))


## 一把墨方块：从 pos 迸出去（dir 给了就偏那边），翻着滚、往下掉
static func cubes(pos: Vector3, n: int, speed: float, size := 0.22, dir := Vector3.ZERO, grav := -14.0) -> void:
	for _i in cnt(n):
		var v := (rand_dir() + dir * 1.2).normalized() * speed * randf_range(0.35, 1.0)
		var s := size * randf_range(0.5, 1.3)
		emit(CUBE, pos + rand_dir() * size, v, randf_range(0.45, 0.95), s, s * 0.6, 1.6, grav, randf_range(-1.5, 1.5))


## 往上飘的墨方块（蓄力时身边慢慢升起来的那些）
static func motes(pos: Vector3, spread: float, n: int, size := 0.16, rise := 2.2) -> void:
	for _i in cnt(n):
		var s := size * randf_range(0.5, 1.4)
		emit(CUBE, pos + rand_dir() * spread, Vector3(randf_range(-0.6, 0.6), rise * randf_range(0.5, 1.3), randf_range(-0.6, 0.6)), randf_range(0.5, 1.0), s, s * 0.3, 0.8, 0.6, randf_range(-1.0, 1.0))


## 速度线：沿 dir 的锥里射出去的白细线（spread 0 = 一条线 … 1 = 半球 … 2 = 整球）
static func dashes(pos: Vector3, n: int, speed: float, dir := Vector3.ZERO, spread := 2.0, size := 0.16, life := 0.3) -> void:
	for _i in cnt(n):
		var d := rand_dir()
		if dir != Vector3.ZERO:
			d = (dir.normalized() + d * spread * 0.6).normalized()
		emit(DASH, pos + d * size, d * speed * randf_range(0.5, 1.0), life * randf_range(0.6, 1.2), size * randf_range(0.7, 1.4), size * 0.4, 3.0, 0.0, 0.0)


static func stars(pos: Vector3, spread: float, n: int, size := 0.5, life := 0.45) -> void:
	for _i in cnt(n):
		emit(STAR, pos + rand_dir() * spread * randf_range(0.3, 1.0), rand_dir() * 0.6, life * randf_range(0.6, 1.3), size * randf_range(0.5, 1.3), size * 0.8, 0.0, 0.0, 0.0)


static func dots(pos: Vector3, n: int, speed: float, size := 0.14) -> void:
	for _i in cnt(n):
		var s := size * randf_range(0.5, 1.5)
		emit(DOT, pos, rand_dir() * speed * randf_range(0.4, 1.0), randf_range(0.25, 0.55), s, s * 0.5, 2.5, -6.0, 0.0)


## 消融掉下来的像素块（tint = 什么颜色的格子）
static func pixels(pos: Vector3, spread: Vector3, n: int, size: float, tint: Color, vel := Vector3.ZERO) -> void:
	for _i in cnt(n):
		var p := pos + Vector3(randf_range(-1.0, 1.0) * spread.x, randf_range(-1.0, 1.0) * spread.y, randf_range(-1.0, 1.0) * spread.z)
		emit(PIXEL, p, vel + rand_dir() * 0.8 + Vector3(0.0, randf_range(0.2, 1.4), 0.0), randf_range(0.5, 1.1), size * randf_range(0.6, 1.2), size * 0.5, 1.2, 0.8, 0.0, tint)


# ====================================================================
# 单件
# ====================================================================

## 锯齿爆花。size = 直径（米）。opts：spikes、ink（中心墨星 0~1.5）、roll、squash(Vector2)、fan(Vector3 世界方向 × 偏多少)、pull、pal
static func burst(pos: Vector3, size: float, life := 0.3, opts := {}) -> Fx:
	var m := mat(SH_BURST, {"seed": randf() * 10.0, "spikes": float(opts.get("spikes", 11.0)), "ink": float(opts.get("ink", 1.0)),
			"roll": float(opts.get("roll", randf() * TAU)), "squash": opts.get("squash", Vector2.ONE), "fan_w": opts.get("fan", Vector3.ZERO),
			"pull": float(opts.get("pull", 1.2)), "hold": 1.0 if life <= 0.0 else 0.0}, opts.get("pal", {}))
	m.render_priority = 4
	var n := run(life, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		if life > 0.0:
			m.set_shader_parameter("k", clampf(t / life, 0.0, 1.0))
		else:
			m.set_shader_parameter("fan_w", nd.get_meta("fan", Vector3.ZERO)), pos)
	n.scale = Vector3.ONE * size
	n.set_meta("fan", opts.get("fan", Vector3.ZERO))
	mesh_node(quad(), m, n, size)
	return n


static func _star(mode: float, pos: Vector3, size: float, life: float, opts: Dictionary) -> Fx:
	var m := mat(SH_STAR, {"mode": mode, "seed": randf() * 10.0, "roll": float(opts.get("roll", 0.0)), "pull": float(opts.get("pull", 1.4)),
			"power": float(opts.get("power", 1.0))}, opts.get("pal", {}))
	m.render_priority = 0 if mode > 2.5 else 5
	var hold := life <= 0.0
	var n := run(life, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		if hold:
			m.set_shader_parameter("k", 0.4)
			m.set_shader_parameter("power", float(nd.get_meta("power", 1.0)))
			nd.scale = Vector3.ONE * float(nd.get_meta("size", size))
		else:
			m.set_shader_parameter("k", clampf(t / life, 0.0, 1.0)), pos)
	n.scale = Vector3.ONE * size
	n.set_meta("size", size)
	n.set_meta("power", float(opts.get("power", 1.0)))
	mesh_node(quad(), m, n, size)
	return n


## 白四角星（色散边）。life <= 0 = 一直亮着（调用方自己删，meta "size" 改大小）
static func glint(pos: Vector3, size: float, life := 0.35, opts := {}) -> Fx:
	return _star(0.0, pos, size, life, opts)


## 墨星：黑的四角星 + 品红光晕
static func ink_star(pos: Vector3, size: float, life := 0.4, opts := {}) -> Fx:
	return _star(1.0, pos, size, life, opts)


## 十字闪：细长的品红十字 + 白星
static func cross(pos: Vector3, size: float, life := 0.4, opts := {}) -> Fx:
	return _star(2.0, pos, size, life, opts)


## 镜头光晕（全加色）：软团 + 横向拉丝 + 彩虹环 + 放射光束
static func halo(pos: Vector3, size: float, life := 0.45, power := 1.0, opts := {}) -> Fx:
	var o := opts.duplicate()
	o["power"] = power
	if not o.has("pull"):
		o["pull"] = 0.6
	return _star(3.0, pos, size, life, o)


## 立着烧的赛璐璐火（朝镜头）：pos = 根，w × h 米
static func flame(pos: Vector3, w: float, h: float, life := 0.9, opts := {}) -> Fx:
	var m := mat(SH_WISP, {"seed": randf() * 10.0, "bill": 1.0, "cols": float(opts.get("cols", 1.0)), "flow": float(opts.get("flow", 1.0)),
			"hot": float(opts.get("hot", 0.0))}, opts.get("pal", {}))
	m.render_priority = 2
	var n := run(life, func(_nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("k", clampf(t / life, 0.0, 1.0)), pos)
	n.scale = Vector3(w, h, 1.0)
	mesh_node(quad(), m, n, maxf(w, h))
	return n


## 贴地的火丝：从 a（根）流向 b（梢），宽 w
static func wisp(a: Vector3, b: Vector3, w: float, life := 0.6, opts := {}) -> Fx:
	var m := mat(SH_WISP, {"seed": randf() * 10.0, "bill": 0.0, "spindle": 1.0, "cols": float(opts.get("cols", 1.5)), "flow": float(opts.get("flow", 1.4)),
			"hot": float(opts.get("hot", 0.0))}, opts.get("pal", {}))
	m.render_priority = 1
	var d := b - a
	var n := run(life, func(_nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("k", clampf(t / life, 0.0, 1.0)), (a + b) * 0.5)
	if ok():
		var f := Vector3(d.x, 0.0, d.z)
		f = f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD
		n.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP) * Basis.from_scale(Vector3(w, 1.0, maxf(d.length(), 0.1))), (a + b) * 0.5 + Vector3.UP * 0.07)
	mesh_node(plane(), m, n, d.length())
	return n


## 地上的墨池：r 米；dir 给了 = 沿 dir 拉长成 len 米的一道（飞过的痕迹）
static func pool(pos: Vector3, r: float, life := 1.2, dir := Vector3.ZERO, len := 0.0, opts := {}) -> Fx:
	var sx := maxf(len, r * 2.0)
	var m := mat(SH_POOL, {"seed": randf() * 10.0, "stretch": sx / (r * 2.0), "grow": 0.0}, opts.get("pal", {}))
	m.render_priority = 0
	var n := run(life, func(_nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("grow", 1.0 - pow(1.0 - clampf(t / 0.16, 0.0, 1.0), 2.0))
		m.set_shader_parameter("dis", clampf((t - life * 0.55) / (life * 0.45), 0.0, 1.0)), pos)
	if ok():
		var f := Vector3(dir.x, 0.0, dir.z)
		f = f.normalized() if f.length_squared() > 0.0001 else Vector3.RIGHT
		# 平面的 U（本地 X）= 拉长的方向
		var bs := Basis(f, Vector3.UP, f.cross(Vector3.UP).normalized())
		n.global_transform = Transform3D(bs * Basis.from_scale(Vector3(sx, 1.0, r * 2.0)), pos + Vector3.UP * 0.05)
	mesh_node(plane(), m, n, sx)
	return n


## 菱形雷印：立在 pos（中心），正对 dir；size = 对角线长（米）。hold 秒后开始消融（消融 fade 秒，边掉边飞像素）
static func gate(pos: Vector3, dir: Vector3, size: float, hold := 0.9, fade := 0.9, opts := {}) -> Fx:
	var pl: Dictionary = opts.get("pal", {})
	var m := mat(SH_GATE, {"seed": randf() * 10.0, "grow": 0.02}, pl)
	m.render_priority = 1
	var ink: Color = (PAL_BOLT if pl.is_empty() else pl)["c_ink"]
	var st := {"acc": 0.0}
	var life := hold + fade
	var n := run(life, func(nd: Fx, t: float, dt: float) -> void:
		m.set_shader_parameter("t", t)
		# 弹开：两格冲过头、再收回来
		var g := clampf(t / 0.1, 0.0, 1.0)
		g = g * (1.18 - 0.18 * clampf((t - 0.1) / 0.1, 0.0, 1.0))
		m.set_shader_parameter("grow", maxf(g, 0.02))
		var dk := clampf((t - hold) / fade, 0.0, 1.0)
		m.set_shader_parameter("dis", dk)
		if dk > 0.12 and dk < 0.9:
			st["acc"] = float(st["acc"]) + dt * (12.0 if lite else 30.0)
			while float(st["acc"]) >= 1.0:
				st["acc"] = float(st["acc"]) - 1.0
				# 沿菱形的边上随机一点掉一格
				var u := randf_range(-1.0, 1.0)
				var sgn := 1.0 if randf() < 0.5 else -1.0
				var lp := Vector3(u, (1.0 - absf(u)) * sgn, 0.0) * 0.45 * randf_range(0.6, 1.0)
				emit(PIXEL, nd.to_global(lp), Vector3(randf_range(-0.8, 0.8), randf_range(0.6, 2.2), randf_range(-0.8, 0.8)), randf_range(0.5, 1.0), size * 0.035, size * 0.015, 1.0, 1.0, 0.0, ink), pos)
	if ok():
		var d := Vector3(dir.x, dir.y * 0.25, dir.z)
		d = d.normalized() if d.length_squared() > 0.0001 else Vector3.FORWARD
		n.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP) * Basis.from_scale(Vector3(size * 0.92, size, 1.0)), pos)
	mesh_node(quad(), m, n, size)
	return n


## 漫画闪电：a → b 的一道折线（白芯 + 品红 / 墨的边），一拍二地重折两三次就没。w = 芯宽（米）
static func bolt(a: Vector3, b: Vector3, w := 0.08, life := 0.2, opts := {}) -> Fx:
	var pl: Dictionary = opts.get("pal", {})
	if pl.is_empty():
		pl = PAL_BOLT
	var dark := bool(opts.get("ink", false))
	var mo := StandardMaterial3D.new()
	mo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mo.cull_mode = BaseMaterial3D.CULL_DISABLED
	mo.albedo_color = pl["c_ink"] if dark else pl["c_acc"]
	var mc := StandardMaterial3D.new()
	mc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mc.cull_mode = BaseMaterial3D.CULL_DISABLED
	mc.albedo_color = (pl["c_acc"] as Color).lerp(Color.WHITE, 0.25) if dark else Color.WHITE
	var st := {"frame": -1}
	var mi_o := MeshInstance3D.new()
	var mi_c := MeshInstance3D.new()
	var jag := float(opts.get("jag", 0.16))
	var n := run(life, func(nd: Fx, t: float, _dt: float) -> void:
		var fr := int(t * 12.0)
		if fr == int(st["frame"]):
			return
		st["frame"] = fr
		var cam: Camera3D = nd.get_viewport().get_camera_3d() if nd.is_inside_tree() else null
		var eye := cam.global_position if cam != null else a + Vector3(0.0, 0.0, 10.0)
		var keep := 1.0 - clampf(t / life, 0.0, 1.0) * 0.6
		var pts := _zigzag(a, b, jag)
		mi_o.mesh = _ribbon(pts, eye, w * 2.6 * keep)
		mi_c.mesh = _ribbon(pts, eye, w * keep), Vector3.ZERO)
	for mi: MeshInstance3D in [mi_o, mi_c]:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = a.distance_to(b)
		n.add_child(mi)
	mi_o.material_override = mo
	mi_c.material_override = mc
	mi_c.sorting_offset = 1.0
	return n


static func _zigzag(a: Vector3, b: Vector3, jag: float) -> PackedVector3Array:
	var d := b - a
	var ln := d.length()
	var pts := PackedVector3Array()
	pts.append(a)
	if ln < 0.01:
		pts.append(b)
		return pts
	var pp := _perp(d / ln)
	var segs := clampi(int(ln / 0.9) + 2, 3, 14)
	for i in range(1, segs):
		var f := (float(i) + randf_range(-0.3, 0.3)) / float(segs)
		var off := ln * jag * randf_range(0.35, 1.0) * (1.0 if i % 2 == 0 else -1.0) * (1.0 - absf(f - 0.5) * 0.8)
		pts.append(a + d * f + pp[0] * off * randf_range(0.4, 1.0) + pp[1] * off * randf_range(-0.6, 0.6))
	pts.append(b)
	return pts


## 朝 eye 的折线带子（两头收尖）
static func _ribbon(pts: PackedVector3Array, eye: Vector3, w: float) -> ArrayMesh:
	var vs := PackedVector3Array()
	var n := pts.size()
	for i in n:
		var p := pts[i]
		var tan := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := tan.cross(eye - p)
		side = side.normalized() if side.length_squared() > 0.000001 else Vector3.UP
		var ww := w * 0.5 * (0.15 if i == 0 or i == n - 1 else randf_range(0.7, 1.2))
		vs.append(p + side * ww)
		vs.append(p - side * ww)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr)
	return am


# ====================================================================
# 飞矛
# ====================================================================

## 飞矛的锥形气浪：返回的节点由调用方每帧摆（Nvc.aim(n, 矛尖, 飞行方向)），自己会沿路掉方块 / 速度线 / 小星；
## 结束调 lance_end(n)（方格消融 0.3 秒后自己删）。len / rad 米。opts：pal、white（0~1 白的多少）、wind（false 不带那一扇白气浪）、
## ground（Callable(Vector3) -> float：这一点下面的地面高度，给了就在地上留墨池和火丝）
static func lance(len: float, rad: float, opts := {}) -> Fx:
	var pl: Dictionary = opts.get("pal", {})
	var m := mat(SH_LANCE, {"seed": randf() * 10.0, "len": len, "rad": rad, "white": float(opts.get("white", 0.5)), "grow": 0.0}, pl)
	m.render_priority = 2
	var wm: ShaderMaterial = null
	if bool(opts.get("wind", true)):
		wm = mat(SH_LANCE, {"seed": randf() * 10.0, "len": len * 0.8, "rad": rad * 1.9, "white": 0.2, "inks": 0.0, "opac": 0.9, "hollow": 1.0, "grow": 0.0}, PAL_WIND)
		wm.render_priority = 1
	var ground: Callable = opts.get("ground", Callable())
	var st := {"last": Vector3.INF, "acc": 0.0, "pool": 0.0, "end": -1.0}
	var tipg: Fx = glint(Vector3.ZERO, rad * 2.2, -1.0, {"pal": pl, "pull": 0.4})
	# 锥是沿轴的公告板：从正背后 / 正前方看会被透视压成一小团 —— 这时候在矛尖张开一朵迎面的气浪星芒补上（侧面看它缩没）
	var fan: Fx = burst(Vector3.ZERO, 0.01, -1.0, {"pal": PAL_WIND, "spikes": 10.0, "ink": 0.0, "pull": -0.6})
	var fan2: Fx = burst(Vector3.ZERO, 0.01, -1.0, {"pal": pl, "spikes": 8.0, "ink": 0.8, "pull": 0.2})
	var n := run(-1.0, func(nd: Fx, t: float, dt: float) -> void:
		var end_t := float(st["end"])
		var dk := 0.0
		if nd.has_meta("end") and end_t < 0.0:
			st["end"] = t
			end_t = t
		if end_t >= 0.0:
			dk = clampf((t - end_t) / 0.3, 0.0, 1.0)
			if dk >= 1.0:
				nd.queue_free()
				return
		var g := 1.0 - pow(1.0 - clampf(t / 0.14, 0.0, 1.0), 2.0)
		for mm: ShaderMaterial in [m, wm]:
			if mm != null:
				mm.set_shader_parameter("t", t)
				mm.set_shader_parameter("grow", g)
				mm.set_shader_parameter("dis", dk)
		var p := nd.global_position
		var d := -nd.global_basis.z.normalized()
		var cam: Camera3D = nd.get_viewport().get_camera_3d()
		var fore := 0.0
		if cam != null:
			fore = smoothstep(0.5, 0.93, absf((p - cam.global_position).normalized().dot(d))) * g * (1.0 - dk)
		if is_instance_valid(tipg):
			tipg.global_position = p + d * rad * 0.2
			tipg.set_meta("size", rad * (2.0 + 0.5 * sin(t * 40.0) + 2.0 * fore) * (1.0 - dk))
		if is_instance_valid(fan):
			fan.visible = fore > 0.02
			fan.global_position = p - d * rad * 1.5
			fan.scale = Vector3.ONE * maxf(rad * 7.5 * fore, 0.01)
			fan.set_meta("fan", -d * 0.3)
		if is_instance_valid(fan2):
			fan2.visible = fore > 0.02
			fan2.global_position = p
			fan2.scale = Vector3.ONE * maxf(rad * 3.4 * fore, 0.01)
		var last: Vector3 = st["last"]
		st["last"] = p
		if last == Vector3.INF or dt <= 0.0 or end_t >= 0.0:
			return
		var mv := p.distance_to(last)
		st["acc"] = float(st["acc"]) + mv
		var step := rad * (2.4 if lite else 1.2)
		var pp := _perp(d)
		while float(st["acc"]) >= step:
			st["acc"] = float(st["acc"]) - step
			var back := p - d * len * randf_range(0.05, 0.7)
			var off := (pp[0] * randf_range(-1.0, 1.0) + pp[1] * randf_range(-1.0, 1.0)) * rad
			emit(CUBE, back + off, -d * randf_range(2.0, 9.0) + off * 1.5, randf_range(0.4, 0.8), rad * randf_range(0.08, 0.2), rad * 0.06, 1.5, -6.0, randf_range(-1.5, 1.5))
			emit(DASH, back + off * 1.6, -d * randf_range(14.0, 30.0), randf_range(0.14, 0.26), rad * randf_range(0.1, 0.2), rad * 0.05, 2.0, 0.0, 0.0)
			if randf() < 0.4:
				emit(STAR, back + off * 1.3, Vector3.ZERO, randf_range(0.25, 0.5), rad * randf_range(0.25, 0.6), rad * 0.3, 0.0, 0.0, 0.0)
		# 地上的痕迹：离地不高才留
		if ground.is_valid():
			st["pool"] = float(st["pool"]) + mv
			var gap := rad * 3.2
			if float(st["pool"]) >= gap:
				st["pool"] = 0.0
				var mid := p - d * len * 0.35
				var gy: float = ground.call(mid)
				if mid.y - gy < rad * 5.0 + 3.0:
					var gp := Vector3(mid.x, gy, mid.z)
					pool(gp, rad * 2.1, 1.0, d, gap * 1.9, {"pal": pl})
					var sd := Vector3(d.x, 0.0, d.z).normalized().cross(Vector3.UP)
					for sgn: float in [-1.0, 1.0]:
						var a0: Vector3 = gp + sd * sgn * rad * 0.5
						wisp(a0, a0 + sd * sgn * rad * randf_range(1.6, 2.8) - d * rad * randf_range(1.0, 2.5), rad * randf_range(0.8, 1.3), randf_range(0.4, 0.6), {"pal": pl}))
	n.tree_exiting.connect(func() -> void:
		for w: Variant in [tipg, fan, fan2]:
			if is_instance_valid(w):
				(w as Node).queue_free())
	for mm: ShaderMaterial in [wm, m]:
		if mm != null:
			var mi := mesh_node(quad(), mm, n, len)
			mi.custom_aabb = AABB(Vector3(-rad * 5.0, -rad * 5.0, -rad * 2.0), Vector3(rad * 10.0, rad * 10.0, len + rad * 4.0))
	return n


static func lance_end(n: Variant) -> void:
	if n != null and is_instance_valid(n):
		(n as Node).set_meta("end", true)


# ====================================================================
# 组合：蓄力 / 升档 / 出膛 / 命中 / 落地
# ====================================================================

## 蓄力的气焰。返回的节点调用方每帧写 meta：tip（矛尖）、dir（出手方向）、tier（0~3）、feet（脚下那一点，Vector3.INF = 不在地上）；
## 结束 queue_free()。画的是：矛尖后面一扇白的锯齿气焰（淡紫阴影）、矛尖一颗星（三档加十字）、身边慢慢升起来的墨方块、
## 往后流的速度线、脚下往后淌的蓝火丝、不时打到矛上的折线细电
static func charge(palette := {}) -> Fx:
	var wing: Fx = burst(Vector3.ZERO, 1.0, -1.0, {"pal": PAL_WIND, "spikes": 9.0, "ink": 0.0, "pull": -0.8, "roll": 0.0})
	var wing2: Fx = burst(Vector3.ZERO, 1.0, -1.0, {"pal": palette, "spikes": 7.0, "ink": 0.0, "pull": -1.4, "roll": 0.6})
	var tipg: Fx = glint(Vector3.ZERO, 0.6, -1.0, {"pal": palette, "pull": 0.5})
	var st := {"mote": 0.0, "dash": 0.0, "wisp": 0.0, "bolt": 0.0, "size": 0.0, "cross": 0.0}
	var n := run(-1.0, func(nd: Fx, t: float, dt: float) -> void:
		var tip: Vector3 = nd.get_meta("tip", nd.global_position)
		var d: Vector3 = nd.get_meta("dir", Vector3.FORWARD)
		var tier := int(nd.get_meta("tier", 0))
		var feet: Vector3 = nd.get_meta("feet", Vector3.INF)
		nd.global_position = tip
		var want := 3.2 + 1.7 * float(tier)
		st["size"] = lerpf(float(st["size"]), want, clampf(dt * 9.0, 0.0, 1.0))
		var sz := float(st["size"])
		for w: Fx in [wing, wing2]:
			if is_instance_valid(w):
				w.global_position = tip - d * sz * 0.16
				w.set_meta("fan", -d * 0.75)
		if is_instance_valid(wing):
			wing.scale = Vector3.ONE * sz
		if is_instance_valid(wing2):
			wing2.scale = Vector3.ONE * sz * 1.25
		if is_instance_valid(tipg):
			tipg.global_position = tip
			tipg.set_meta("size", 0.5 + 0.35 * float(tier) + 0.12 * sin(t * 30.0))
		var pp := _perp(d)
		st["mote"] = float(st["mote"]) + dt * (5.0 + 6.0 * float(tier))
		while float(st["mote"]) >= 1.0:
			st["mote"] = float(st["mote"]) - 1.0
			motes(tip - d * randf_range(0.0, 2.2), 0.9, 1, 0.13)
		st["dash"] = float(st["dash"]) + dt * (8.0 + 8.0 * float(tier))
		while float(st["dash"]) >= 1.0:
			st["dash"] = float(st["dash"]) - 1.0
			var off := (pp[0] * randf_range(-1.0, 1.0) + pp[1] * randf_range(-1.0, 1.0)).normalized() * randf_range(0.5, 1.6)
			emit(DASH, tip + off, -d * randf_range(8.0, 16.0) + off * 2.0, randf_range(0.16, 0.3), 0.12, 0.05, 2.0, 0.0, 0.0)
		if feet != Vector3.INF:
			st["wisp"] = float(st["wisp"]) + dt * (5.0 + 2.0 * float(tier)) * (0.5 if lite else 1.0)
			while float(st["wisp"]) >= 1.0:
				st["wisp"] = float(st["wisp"]) - 1.0
				var back := Vector3(-d.x, 0.0, -d.z)
				back = back.normalized() if back.length_squared() > 0.0001 else Vector3.BACK
				var sd := back.cross(Vector3.UP)
				var wa := randf_range(-1.9, 1.9)
				var wd := back * cos(wa) + sd * sin(wa)
				var a0 := feet + wd * randf_range(0.3, 0.8)
				wisp(a0, a0 + wd * randf_range(1.4, 2.4 + 0.4 * float(tier)), randf_range(0.6, 1.0), randf_range(0.35, 0.55), {"pal": palette})
		st["bolt"] = float(st["bolt"]) - dt
		if float(st["bolt"]) <= 0.0:
			st["bolt"] = randf_range(0.12, 0.3) * (2.0 if lite else 1.0)
			var from := tip + rand_dir() * randf_range(1.2, 2.2 + 0.4 * float(tier))
			bolt(from, tip - d * randf_range(0.2, 2.5), 0.035, 0.14, {"pal": palette, "ink": randf() < 0.3})
		if tier >= 3:
			st["cross"] = float(st["cross"]) - dt
			if float(st["cross"]) <= 0.0:
				st["cross"] = 0.34
				cross(tip, 2.6, 0.3, {"pal": palette, "roll": randf_range(-0.2, 0.2)}))
	n.tree_exiting.connect(func() -> void:
		for w: Variant in [wing, wing2, tipg]:
			if is_instance_valid(w):
				(w as Node).queue_free())
	return n


## 升一档：矛尖「啪」一朵小爆花 + 星 + 一把方块 / 速度线
static func tier_up(tip: Vector3, dir: Vector3, tier: int, palette := {}) -> void:
	if not ok():
		return
	var s := 1.6 + 0.7 * float(tier)
	burst(tip, s, 0.22, {"pal": palette, "spikes": 9.0, "ink": 0.6})
	glint(tip, s * 0.9, 0.3, {"pal": palette, "pull": 1.6})
	cubes(tip, 4 + 2 * tier, 5.0, 0.14, -dir)
	dashes(tip, 6 + 3 * tier, 16.0, Vector3.ZERO, 2.0, 0.12, 0.2)
	stars(tip, s * 0.6, 2 + tier, 0.4)


## 出膛：出手点一扇白气浪（朝后张开的锯齿）+ 光晕 + 十字闪 + 朝前的速度线 + 往后崩的方块；ground_y 给了 = 脚下一滩墨和两边的火丝
static func launch(from: Vector3, dir: Vector3, tier: int, palette := {}, ground_y := NAN) -> void:
	if not ok():
		return
	var d := dir.normalized()
	var s := 4.5 + 1.8 * float(tier)
	burst(from - d * s * 0.12, s, 0.3, {"pal": PAL_WIND, "spikes": 10.0, "ink": 0.0, "fan": -d * 0.8, "pull": -0.5})
	burst(from, s * 0.42, 0.24, {"pal": palette, "spikes": 9.0, "ink": 0.9, "pull": 1.0})
	halo(from, s * 1.8, 0.36, 0.26 + 0.05 * float(tier), {"pal": palette, "pull": -1.5})
	cross(from, s * 0.9, 0.32, {"pal": palette, "pull": 1.6})
	dashes(from, 14 + 6 * tier, 46.0, d, 0.35, 0.2, 0.26)
	cubes(from, 8 + 4 * tier, 9.0, 0.2, -d)
	stars(from, s * 0.4, 3 + tier, 0.6)
	for _i in 2 + tier:
		bolt(from, from + (rand_dir() - d * 0.7).normalized() * randf_range(2.0, 4.0), 0.05, 0.18, {"pal": palette})
	if not is_nan(ground_y) and from.y - ground_y < 6.0:
		var gp := Vector3(from.x, ground_y, from.z)
		pool(gp, 1.6 + 0.4 * float(tier), 1.1, d, 0.0, {"pal": palette})
		var back := Vector3(-d.x, 0.0, -d.z).normalized()
		var sd := back.cross(Vector3.UP)
		for i in 3 + tier:
			var ang := (float(i) / float(2 + tier) - 0.5) * 1.6
			var wd := (back * cos(ang) + sd * sin(ang)).normalized()
			wisp(gp + wd * 0.7, gp + wd * randf_range(2.6, 4.2 + 0.5 * float(tier)), randf_range(0.9, 1.4), randf_range(0.45, 0.7), {"pal": palette})


## 命中：锯齿爆花（中心墨星）+ 小一号的歪一朵 + 星 + 墨点墨方块 + 放射速度线 + 两道折线电 + 烧一会儿的蓝火。size ≈ 目标多大（米）
static func hit(pos: Vector3, dir: Vector3, size := 2.4, palette := {}) -> void:
	if not ok():
		return
	var d := dir.normalized()
	burst(pos, size * 1.7, 0.3, {"pal": palette, "spikes": 11.0, "ink": 1.0, "pull": 1.4})
	var pp := _perp(d)
	burst(pos + (pp[0] * randf_range(-0.5, 0.5) + pp[1] * randf_range(-0.3, 0.5)) * size, size * 1.0, 0.26, {"pal": palette, "spikes": 9.0, "ink": 0.0, "pull": 1.8})
	ink_star(pos + pp[1] * size * 0.5 + pp[0] * size * randf_range(-0.6, 0.6), size * 0.7, 0.36, {"pal": palette, "pull": 2.0})
	halo(pos, size * 2.4, 0.3, 0.28, {"pal": palette, "pull": -1.5})
	stars(pos, size * 0.9, 4, size * 0.3)
	dots(pos, 7, 9.0, size * 0.07)
	cubes(pos, 9, 8.0, size * 0.09, d * 0.6)
	dashes(pos, 12, 26.0, Vector3.ZERO, 2.0, size * 0.07, 0.22)
	for _i in 2:
		bolt(pos, pos + rand_dir() * size * randf_range(0.8, 1.5), 0.05, 0.18, {"pal": palette, "ink": randf() < 0.4})
	for _i in cnt(3):
		flame(pos + Vector3(randf_range(-0.4, 0.4) * size, -size * 0.45, randf_range(-0.4, 0.4) * size), size * randf_range(0.45, 0.7), size * randf_range(0.7, 1.1), randf_range(0.7, 1.1), {"pal": palette})


## 落地：大爆花叠三朵 + 十字闪 + 带光束的光晕 + 立起来的菱形雷印（撑一会儿再方格消融）+ 地上一大滩墨 + 放射的火丝和折线电 +
## 方块喷泉 + 烧着的蓝火。pos = 地面上的落点，dir = 矛飞来的方向，size = 整体多大（米，不给按档位）
static func land(pos: Vector3, dir: Vector3, tier: int, palette := {}, size := -1.0) -> void:
	if not ok():
		return
	var d := dir.normalized()
	var s := size if size > 0.0 else 5.0 + 2.2 * float(tier)
	var up := pos + Vector3.UP * s * 0.22
	burst(up, s * 1.5, 0.36, {"pal": palette, "spikes": 13.0, "ink": 1.2, "pull": 1.5})
	burst(up + Vector3.UP * s * 0.2, s * 2.0, 0.3, {"pal": PAL_WIND, "spikes": 12.0, "ink": 0.0, "pull": -0.6, "fan": Vector3.UP * 0.5})
	burst(up + Vector3(randf_range(-0.3, 0.3), 0.15, randf_range(-0.3, 0.3)) * s, s * 0.8, 0.3, {"pal": palette, "spikes": 9.0, "ink": 0.0, "pull": 2.0})
	cross(up, s * 2.4, 0.42, {"pal": palette, "pull": 2.2})
	halo(up, s * 3.4, 0.45, 0.3 + 0.05 * float(tier), {"pal": palette, "pull": -2.0})
	var hf := Vector3(d.x, 0.0, d.z)
	hf = hf.normalized() if hf.length_squared() > 0.0001 else Vector3.FORWARD
	var gs := s * 0.95
	gate(pos + hf * s * 0.45 + Vector3.UP * gs * 0.52, -hf, gs, 0.75 + 0.2 * float(tier), 0.9, {"pal": palette})
	pool(pos, s * 0.7, 1.9, hf, 0.0, {"pal": palette})
	var nw := 6 + 2 * tier
	for i in cnt(nw):
		var ang := TAU * (float(i) + randf_range(-0.3, 0.3)) / float(nw)
		var wd := Vector3(cos(ang), 0.0, sin(ang))
		wisp(pos + wd * s * 0.15, pos + wd * s * randf_range(0.5, 0.9), s * randf_range(0.14, 0.22), randf_range(0.55, 0.9), {"pal": palette})
		if i % 2 == 0:
			bolt(pos + Vector3.UP * 0.15, pos + wd * s * randf_range(0.7, 1.2) + Vector3.UP * randf_range(0.1, 1.2), 0.07, 0.24, {"pal": palette, "ink": i % 4 == 0, "jag": 0.2})
	cubes(up, 16 + 6 * tier, 13.0, s * 0.045, Vector3.UP * 0.8)
	dots(up, 10, 12.0, s * 0.03)
	stars(up, s * 0.8, 6 + tier, s * 0.16, 0.6)
	dashes(up, 18 + 6 * tier, 40.0, Vector3.UP, 1.6, s * 0.035, 0.26)
	for i in cnt(4 + tier):
		var ang2 := TAU * randf()
		var fp := pos + Vector3(cos(ang2), 0.0, sin(ang2)) * s * randf_range(0.1, 0.55)
		flame(fp, s * randf_range(0.18, 0.3), s * randf_range(0.3, 0.55), randf_range(0.9, 1.6), {"pal": palette, "hot": 0.3})
