extends RefCounted
## NovaFx —— 2026-12-14 起的新特效底层（负责人：「重构特效品质……不要以前的那种大色块……整体表现一定要有细节」，参考米哈游系 Boss 大招）。
## 和老的硬边色块库（boss_kit/bk_fx、dragon_breath）不是一路：
## · 形：多层噪声流动 + 侵蚀溶解（不是圆片 / 圆环 / 圆筒的几何外形，轮廓都是烧出来的火舌、碎丝、断点）；
## · 色：五色温度渐变（暗 → 深 → 本色 → 亮 → 白芯），档线可硬可软（pal 的 band）；溶解线上有一道亮边；
## · 光：光晕、星芒、地面光池都是自己画的（网页档没有泛光也成立）；桌面档关卡的泛光只是添彩；
## · 碎：一个不逐帧更新的粒子池（火团 / 火舌 / 火星 / 余烬 / 碎片 / 烟 / 星闪 / 光晕，一次绘制、状态全在着色器里按出生时刻解析算）；
## · 每个效果都是「大形 + 中层流动 + 细碎」三层叠出来的组合技（explosion / shockwave / beam / pillar …），不是单个面片。
## 所有节点挂在 Nv.root 下（Boss 建、Boss 删掉一起没），时间走战斗时钟（Combat.cdt：顿帧时一起停）。同一时间只有一套（静态）。
## 说明 / 手法 / 小样：_tasks/nova_fx/README.md、_tasks/nova_fx/lab.gd。故意不写 class_name：const Nv := preload("res://scripts/nova_fx/nv.gd")。

const Combat := preload("res://scripts/combat.gd")
const Batch := preload("res://scripts/nova_fx/fx_batch.gd")
const NZ_A := preload("res://assets/nova_fx/nv_noise_a.png")
const NZ_B := preload("res://assets/nova_fx/nv_noise_b.png")
const SH_PART := preload("res://shaders/nova_fx/nv_part.gdshader")
const SH_FLARE := preload("res://shaders/nova_fx/nv_flare.gdshader")
const SH_LIGHT := preload("res://shaders/nova_fx/nv_light.gdshader")
const SH_SHELL := preload("res://shaders/nova_fx/nv_shell.gdshader")
const SH_RING := preload("res://shaders/nova_fx/nv_ring.gdshader")
const SH_WALL := preload("res://shaders/nova_fx/nv_wall.gdshader")
const SH_BEAM := preload("res://shaders/nova_fx/nv_beam.gdshader")
const SH_SIGIL := preload("res://shaders/nova_fx/nv_sigil.gdshader")
const SH_WARN := preload("res://shaders/nova_fx/nv_warn.gdshader")
const SH_CRACK := preload("res://shaders/nova_fx/nv_crack.gdshader")
const SH_BURN := preload("res://shaders/nova_fx/nv_burn.gdshader")
const SH_SLASH := preload("res://shaders/nova_fx/nv_slash.gdshader")
const SH_LINE := preload("res://shaders/nova_fx/nv_line.gdshader")

## 粒子种类（nv_part.gdshader）
const GLOW := 0
const SPARK := 1
const FLAME := 2
const SMOKE := 3
const SHARD := 4
const STAR := 5
const EMBER := 6
const TONGUE := 7

## 调色板：五色温度渐变 + 色阶硬度。火（默认）/ 白金紫（三阶）/ 冰蓝（黑洞那一路）
const PAL_FIRE := {
	"c_core": Color(1.0, 0.98, 0.88), "c_hot": Color(1.0, 0.84, 0.34), "c_body": Color(1.0, 0.46, 0.07),
	"c_deep": Color(0.80, 0.09, 0.05), "c_dark": Color(0.16, 0.015, 0.07), "band": 0.6,
}
const PAL_DUSK := {
	"c_core": Color(1.0, 0.99, 0.95), "c_hot": Color(1.0, 0.88, 0.52), "c_body": Color(1.0, 0.50, 0.16),
	"c_deep": Color(0.62, 0.10, 0.42), "c_dark": Color(0.10, 0.02, 0.16), "band": 0.6,
}
## 金翎：白金 → 金 → 琥珀
const PAL_GOLD := {
	"c_core": Color(1.0, 1.0, 0.92), "c_hot": Color(1.0, 0.93, 0.55), "c_body": Color(1.0, 0.72, 0.16),
	"c_deep": Color(0.86, 0.32, 0.04), "c_dark": Color(0.2, 0.05, 0.03), "band": 0.6,
}
## 红招（格挡不住的）：白 → 粉红 → 绯红
const PAL_CRIMSON := {
	"c_core": Color(1.0, 0.96, 0.92), "c_hot": Color(1.0, 0.62, 0.5), "c_body": Color(1.0, 0.16, 0.2),
	"c_deep": Color(0.6, 0.02, 0.16), "c_dark": Color(0.14, 0.0, 0.07), "band": 0.6,
}
## 安全区（躲这）：白 → 薄荷 → 青
const PAL_SAFE := {
	"c_core": Color(0.95, 1.0, 0.98), "c_hot": Color(0.6, 1.0, 0.86), "c_body": Color(0.12, 0.9, 0.68),
	"c_deep": Color(0.03, 0.42, 0.5), "c_dark": Color(0.0, 0.08, 0.14), "band": 0.6,
}
const PAL_VOID := {
	"c_core": Color(1.0, 1.0, 1.0), "c_hot": Color(0.74, 0.90, 1.0), "c_body": Color(0.30, 0.52, 1.0),
	"c_deep": Color(0.30, 0.16, 0.78), "c_dark": Color(0.03, 0.02, 0.12), "band": 0.5,
}

static var root: Node3D = null
static var lite := false
static var now := 0.0
static var _org := Vector3.ZERO        # 特效根现在在哪（循环世界整体挪过之后不是原点）
static var pal: Dictionary = PAL_FIRE
static var _mm: Array[MultiMesh] = []
static var _pm: Array[ShaderMaterial] = []
static var _cap: Array[int] = []
static var _head: Array[int] = []
static var _mats: Array[WeakRef] = []     # 跟着调色板走的材质（换调色板时一起换）
static var _quad1: QuadMesh = null
static var _quad2: QuadMesh = null
static var _plane: PlaneMesh = null
static var _sphere: SphereMesh = null
static var _tube: ArrayMesh = null
static var _arcs: Dictionary = {}


## 按战斗时间跑的特效节点：每帧调 tick(node, t, dt)，到 life 秒自己删（life <= 0 = 不自己删）
class Fx extends Node3D:
	static var count := 0
	var t := 0.0
	var life := 1.0
	var tick: Callable

	func _enter_tree() -> void:
		count += 1

	func _exit_tree() -> void:
		count -= 1

	func _process(dt: float) -> void:
		var cdt: float = Combat.cdt(dt)
		t += cdt
		if tick.is_valid():
			tick.call(self, t, cdt)
		if life > 0.0 and t >= life:
			queue_free()


## 时钟：推进 Nv.now，把它喂给粒子材质
class Clock extends Node:
	func _process(dt: float) -> void:
		Nv_tick.call(Combat.cdt(dt))

	var Nv_tick: Callable


# ====================================================================
# 搭 / 拆
# ====================================================================

## Boss（或任何要用这套特效的东西）建好时调：特效根挂在 parent 下（世界坐标），is_lite = 手机档（粒子池减半、细碎少放）
static func setup(parent: Node, is_lite := false, palette: Dictionary = PAL_FIRE) -> void:
	lite = is_lite
	pal = palette
	if root != null and is_instance_valid(root):
		return
	root = Node3D.new()
	root.name = "NovaFx"
	root.top_level = true
	parent.add_child(root)
	root.global_transform = Transform3D.IDENTITY
	_org = Vector3.ZERO
	now = 0.0
	_mats.clear()
	var ck := Clock.new()
	ck.Nv_tick = _tick
	root.add_child(ck)
	# 两层粒子：0 = 后层（烟：先画，被火盖住），1 = 前层（火 / 光 / 碎）
	_mm.clear()
	_pm.clear()
	_cap = [320 if lite else 700, 1500 if lite else 3600]
	_head = [0, 0]
	for layer in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = quad1()
		# 不给的话，每放一颗引擎都要把整层上千颗重新量一遍包围盒；剔除反正按下面节点上的那个大盒子算
		mm.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
		mm.instance_count = _cap[layer]
		for i in _cap[layer]:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0.0, -9999.0, 0.0)))
			mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
		var m := mat(SH_PART)
		m.render_priority = 2 + layer
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
		root.add_child(mi)
		_mm.append(mm)
		_pm.append(m)


static func clear() -> void:
	if root != null and is_instance_valid(root):
		root.queue_free()
	_boom.clear()
	root = null
	_mm.clear()
	_pm.clear()
	_mats.clear()


static func ok() -> bool:
	return root != null and is_instance_valid(root) and root.is_inside_tree()


## 循环世界整体挪了 off：在场的特效 / 粒子跟着挪
static func shift(off: Vector3) -> void:
	if ok():
		root.global_position += off
		_org = root.global_position


static func live() -> int:
	return Fx.count


static func _tick(dt: float) -> void:
	now += dt
	for m: ShaderMaterial in _pm:
		m.set_shader_parameter("now", now)


## 换调色板（转阶段）：已经在场的材质和粒子一起换
static func set_palette(palette: Dictionary) -> void:
	pal = palette
	var keep: Array[WeakRef] = []
	for w: WeakRef in _mats:
		var m := w.get_ref() as ShaderMaterial
		if m != null:
			_apply_pal(m, palette)
			keep.append(w)
	_mats = keep


static func _apply_pal(m: ShaderMaterial, palette: Dictionary) -> void:
	for k: String in palette:
		m.set_shader_parameter(k, palette[k])


## 一个 NovaFx 材质：噪声图 + 当前调色板填好，再盖上 params。palette 不给 = 跟着全局调色板走（换阶段时一起换）
static func mat(sh: Shader, params := {}, palette := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("nz_a", NZ_A)
	m.set_shader_parameter("nz_b", NZ_B)
	if palette.is_empty():
		_apply_pal(m, pal)
		_mats.append(weakref(m))
		if _mats.size() > 400:
			var keep: Array[WeakRef] = []
			for w: WeakRef in _mats:
				if w.get_ref() != null:
					keep.append(w)
			_mats = keep
	else:
		_apply_pal(m, palette)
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


# ---------- 网格 ----------

static func quad1() -> QuadMesh:
	if _quad1 == null:
		_quad1 = QuadMesh.new()
		_quad1.size = Vector2(1.0, 1.0)
	return _quad1


## 2 × 2 的面片（闪光：着色器里自己转成正对镜头，节点缩放 = 半宽）
static func quad2() -> QuadMesh:
	if _quad2 == null:
		_quad2 = QuadMesh.new()
		_quad2.size = Vector2(2.0, 2.0)
	return _quad2


## 2 × 2 的贴地方片（节点缩放 = 半径）
static func plane() -> PlaneMesh:
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(2.0, 2.0)
	return _plane


static func sphere() -> SphereMesh:
	if _sphere == null:
		_sphere = SphereMesh.new()
		_sphere.radius = 1.0
		_sphere.height = 2.0
		_sphere.radial_segments = 32
		_sphere.rings = 16
	return _sphere


## 半径 1、高 0~1 的开口圆筒（UV.x 绕一圈、UV.y 下 → 上），法线朝外
static func tube() -> ArrayMesh:
	if _tube != null:
		return _tube
	var n := 64
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in n + 1:
		var a := TAU * float(i) / float(n)
		var d := Vector3(cos(a), 0.0, sin(a))
		vs.append(d)
		vs.append(d + Vector3.UP)
		ns.append(d)
		ns.append(d)
		uv.append(Vector2(float(i) / float(n), 0.0))
		uv.append(Vector2(float(i) / float(n), 1.0))
	for i in n:
		var k := i * 2
		idx.append_array(PackedInt32Array([k, k + 2, k + 3, k, k + 3, k + 1]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_tube = ArrayMesh.new()
	_tube.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _tube


## 以 d 为 Y 轴的基
static func ybasis(d: Vector3) -> Basis:
	var y := d.normalized() if d.length_squared() > 1e-8 else Vector3.UP
	var ref := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := ref.cross(y).normalized()
	return Basis(x, y, x.cross(y))


static func rand_dir() -> Vector3:
	var z := randf_range(-1.0, 1.0)
	var a := randf() * TAU
	var r := sqrt(maxf(1.0 - z * z, 0.0))
	return Vector3(r * cos(a), z, r * sin(a))


# ====================================================================
# 粒子
# ====================================================================

## 放一颗粒子。type 见上面的常量；p 位置、v 速度（米 / 秒）、life 秒、大小 s0 → s1（米，面片边长）；
## heat 温度 0~1（火团 / 火舌：白芯占多少；光晕：亮度）；drag 阻尼（每秒）；acc 竖直加速度（正 = 往上浮，负 = 往下掉）；
## stretch 沿速度拉长（0 = 不拉，正对镜头转 spin）；tint 染色
static func emit(type: int, p: Vector3, v: Vector3, life: float, s0: float, s1: float, heat := 0.7, drag := 0.0, acc := 0.0,
		stretch := 0.0, spin := 0.0, tint := Color.WHITE) -> void:
	if _mm.is_empty():
		return
	var layer := 0 if type == SMOKE else 1
	var mm := _mm[layer]
	var i := _head[layer]
	_head[layer] = (i + 1) % _cap[layer]
	mm.set_instance_transform(i, Transform3D(Basis(v, Vector3(s0, s1, drag), Vector3(acc, stretch, now)), p - _org))
	mm.set_instance_color(i, Color(tint.r, tint.g, tint.b, heat))
	mm.set_instance_custom_data(i, Color(life, float(type), randf(), spin))


## 手机档少放：n 颗 → 约一半（至少 1）
static func cnt(n: int) -> int:
	return maxi(n / 2, 1) if lite else n


## 一把火星：从 pos 往外迸（dir 给了就朝那个方向的锥里迸，spread 0 = 一条线 … 1 = 半球 … 2 = 整球）
static func sparks(pos: Vector3, n: int, speed: float, size := 0.5, dir := Vector3.ZERO, spread := 2.0, life := 0.7, grav := -22.0, tint := Color.WHITE) -> void:
	var has_dir := dir.length_squared() > 1e-6
	for i in cnt(n):
		var d := rand_dir()
		if has_dir:
			d = (dir.normalized() + d * spread).normalized()
		var sp := speed * randf_range(0.35, 1.25)
		emit(SPARK, pos + d * size * 0.5, d * sp, life * randf_range(0.5, 1.3), size * randf_range(0.5, 1.2), size * 0.15, randf_range(0.5, 1.0),
				randf_range(1.2, 2.6), grav, randf_range(0.8, 1.6), 0.0, tint)


## 一把余烬：慢慢往上飘的小亮点
static func embers(pos: Vector3, spread: float, n := 6, size := 0.4, rise := 4.0, life := 1.6, tint := Color.WHITE) -> void:
	for i in cnt(n):
		var o := Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 0.7), randf_range(-1.0, 1.0)) * spread
		emit(EMBER, pos + o, Vector3(o.x * 0.25, rise * randf_range(0.5, 1.5), o.z * 0.25), life * randf_range(0.6, 1.3), size * randf_range(0.6, 1.3),
				size * 0.5, randf_range(0.5, 1.0), 0.5, randf_range(0.0, 2.0), 0.0, 0.0, tint)


## 一把碎片：迸出去、翻着掉下来（熔融 → 冷却）
static func shards(pos: Vector3, n: int, speed: float, size := 0.6, up := 1.0, tint := Color.WHITE) -> void:
	for i in cnt(n):
		var d := Vector3(randf_range(-1.0, 1.0), randf_range(0.3, 1.3) * up, randf_range(-1.0, 1.0)).normalized()
		emit(SHARD, pos + d * size, d * speed * randf_range(0.5, 1.2), randf_range(0.7, 1.3), size * randf_range(0.5, 1.4), size * 0.6, 1.0, 0.6, -34.0, 0.0,
				randf_range(-9.0, 9.0), tint)


## 一把星闪：原地闪几下的十字星
static func glints(pos: Vector3, spread: float, n := 5, size := 1.2, life := 0.6, tint := Color.WHITE) -> void:
	for i in cnt(n):
		var o := rand_dir() * spread * randf()
		emit(STAR, pos + o, o * 0.4, life * randf_range(0.5, 1.4), size * randf_range(0.5, 1.3), size * 0.8, 1.0, 0.0, 0.0, 0.0, 0.0, tint)


## 一团火（老接口 TbFx.puff 的替身）：stretch > 1.3 的画成火舌，否则火团
static func puff(p: Vector3, v: Vector3, life: float, s0: float, s1: float, heat := 0.6, stretch := 1.0, drag := 0.0, buoy := 0.0, tint := Color.WHITE) -> void:
	heat *= 0.85
	if stretch > 1.3 and v.length_squared() > 4.0:
		emit(TONGUE, p, v, life, s0 * 1.7, s1 * 1.7, heat, drag, buoy * 2.0, (stretch - 1.0) * 1.6, 0.0, tint)
	else:
		emit(FLAME, p, v, life, s0 * 1.6, s1 * 1.6, heat, drag, buoy * 2.0, 0.0, randf_range(-0.9, 0.9), tint)


# ====================================================================
# 光
# ====================================================================

## 闪光（正对镜头的光团）：r = 面片半宽（米），life 秒。opts：rays / spikes / spike_n / streak / ring / core_r / power；
## hold = true → 常亮（蓄力的光，life < 0 时调用方自己删；meta "power" / "r" 可以每帧改）；pal = 另用一套调色板
static func flare(pos: Vector3, r: float, life := 0.35, opts := {}) -> Fx:
	var hold := bool(opts.get("hold", false))
	var m := mat(SH_FLARE, {"seed": randf() * 10.0, "hold": 1.0 if hold else 0.0, "rays": float(opts.get("rays", 1.0)), "spikes": float(opts.get("spikes", 1.0)),
			"spike_n": float(opts.get("spike_n", 6.0)), "streak": float(opts.get("streak", 0.6)), "ring": float(opts.get("ring", 1.0)),
			"core_r": float(opts.get("core_r", 0.16)), "power": float(opts.get("power", 1.0))}, opts.get("pal", {}))
	m.render_priority = 4
	var n := run(life, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		if hold:
			m.set_shader_parameter("power", float(nd.get_meta("power", 1.0)))
			var rr := float(nd.get_meta("r", r))
			nd.scale = Vector3.ONE * rr * minf(t / 0.2, 1.0)
		else:
			m.set_shader_parameter("k", clampf(t / maxf(life, 0.01), 0.0, 1.0)), pos)
	n.scale = Vector3.ONE * (0.01 if hold else r)
	if hold:
		n.set_meta("power", float(opts.get("power", 1.0)))
		n.set_meta("r", r)
	var mi := mesh_node(quad2(), m, n, r * 2.0)
	mi.sorting_offset = 20.0
	return n


## 地面光池：火 / 爆炸把地面映亮的一摊（贴地、加色）。r 米、life 秒（头 0.06 秒亮起、之后按平方衰减）；life < 0 = 常亮（meta "k" 控制、调用方删）
static func light(pos: Vector3, r: float, life := 0.6, col := Color(0, 0, 0, 0), power := 1.0) -> Fx:
	var c: Color = pal["c_body"] if col.a <= 0.0 else col
	var m := ShaderMaterial.new()
	m.shader = SH_LIGHT
	m.set_shader_parameter("nz_a", NZ_A)
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("seed", randf() * 10.0)
	m.render_priority = -1
	var n := run(life, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		if life > 0.0:
			var u := clampf(t / life, 0.0, 1.0)
			m.set_shader_parameter("k", power * minf(t / 0.06, 1.0) * (1.0 - u) * (1.0 - u))
		else:
			m.set_shader_parameter("k", power * float(nd.get_meta("k", 1.0))), pos + Vector3(0.0, 0.28, 0.0))
	var mi := mesh_node(plane(), m, n, r)
	mi.scale = Vector3(r, 1.0, r)
	return n


# ====================================================================
# 冲击环 / 火墙
# ====================================================================

## 地面冲击环：从 r0 推到 r1（米），life 秒（推的速度先快后慢）。w = 拖尾宽（米）
static func ring(pos: Vector3, r0: float, r1: float, life := 0.6, w := -1.0, heat := 1.0) -> Fx:
	var ww := w if w > 0.0 else maxf((r1 - r0) * 0.45, 1.5)
	var m := mat(SH_RING, {"seed": randf() * 10.0, "turns": float(clampi(int(TAU * (r0 + r1) * 0.5 / 14.0), 3, 14)), "heat": heat})
	var n := run(life, func(_nd: Fx, t: float, _dt: float) -> void:
		var u := clampf(t / life, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 2.4)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("r", lerpf(r0, r1, e) / (r1 * 1.08))
		m.set_shader_parameter("w", ww * (0.5 + 0.5 * e) / (r1 * 1.08))
		m.set_shader_parameter("k", smoothstep(0.35, 1.0, u)), pos + Vector3(0.0, 0.3, 0.0))
	var mi := mesh_node(plane(), m, n, r1)
	mi.scale = Vector3(r1 * 1.08, 1.0, r1 * 1.08)
	return n


## 火墙 / 火环：以 cen 为心、半径 r 的一圈火，画出来高 h 米（判定带占 solid）。返回节点：
## 调用方每帧可以改 meta "r"（半径）、"k"（0 → 1 烧没）；life > 0 自己按寿命烧没并删。opts：mirror（空中环）、flow、heat、solid、grow（蹿起来用几秒）
static func wall(cen: Vector3, r: float, h: float, life := -1.0, opts := {}) -> Fx:
	var mirror := bool(opts.get("mirror", false))
	var m := mat(SH_WALL, {"seed": randf() * 10.0, "solid": float(opts.get("solid", 0.4)), "heat": float(opts.get("heat", 1.0)),
			"flow": float(opts.get("flow", 1.0)), "mirror": 1.0 if mirror else 0.0, "cols": 8.0})
	var grow_t := float(opts.get("grow", 0.12))
	var n := run(life, func(nd: Fx, t: float, _dt: float) -> void:
		var rr := float(nd.get_meta("r", r))
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("cols", float(clampi(int(TAU * rr / maxf(h * 1.6, 5.0)), 4, 40)))
		m.set_shader_parameter("grow", clampf(t / maxf(grow_t, 0.01), 0.02, 1.0))
		var k := float(nd.get_meta("k", 0.0))
		if life > 0.0:
			k = maxf(k, smoothstep(life * 0.55, life, t))
		m.set_shader_parameter("k", k)
		nd.scale = Vector3(rr, h, rr), cen)
	n.set_meta("r", r)
	n.scale = Vector3(r, h, r)
	var mi := mesh_node(tube(), m, n, maxf(r, h))
	if mirror:
		mi.position.y = -0.5
	return n


# ====================================================================
# 爆炸（组合）
# ====================================================================

# PF-182 弱显卡手机：爆炸的四层大面片各合成一次绘制（fx_batch.gd）。原来一次爆炸是四个节点、四份材质、四个每帧跑的回调。
# 依次是闪光 / 火球壳 / 地环 / 光池。大小、明暗随时间怎么变写在那边的着色器里，要和 flare / explosion / ring / light 一起改。
static var _boom: Array[Batch] = []
static var _boom_pal: Dictionary = {}


static func _boom_build() -> bool:
	_boom.clear()
	var fs := Batch.flare_shader(SH_FLARE)
	var ss := Batch.shell_shader(SH_SHELL)
	var rs := Batch.ring_shader(SH_RING)
	var ls := Batch.light_shader(SH_LIGHT)
	if fs == null or ss == null or rs == null or ls == null:
		return false
	var fm := mat(fs, {"rays": 1.3, "spikes": 0.9, "spike_n": 7.0, "streak": 0.5, "ring": 0.8, "core_r": 0.07, "power": 0.6})
	fm.render_priority = 4
	var sm := mat(ss)
	sm.render_priority = 1
	var lm := ShaderMaterial.new()
	lm.shader = ls
	lm.set_shader_parameter("nz_a", NZ_A)
	lm.set_shader_parameter("col", pal["c_body"])
	lm.render_priority = -1
	_boom_pal = pal
	# 一次爆炸最长活 0.8 秒，同时炸四十八个以上才会挤掉最早的
	for e: Array in [[quad2(), fm], [sphere(), sm], [plane(), mat(rs)], [plane(), lm]]:
		_boom.append(Batch.make(root, e[0] as Mesh, e[1] as ShaderMaterial, 48, 0, Batch.FIGHT, Batch.LAST, false) as Batch)
	return true


## 放四层大面片，返回放没放成。lean 2 = 不出地环
static func _boom_put(pos: Vector3, c: Vector3, r: float, ground: bool, heat: float, opts: Dictionary, lean: int) -> bool:
	if not Batch.on():
		return false
	if (_boom.is_empty() or not is_instance_valid(_boom[0])) and not _boom_build():
		return false
	if not is_same(pal, _boom_pal):
		_boom_pal = pal
		for i in 3:
			_apply_pal(_boom[i].material_override as ShaderMaterial, pal)
		(_boom[3].material_override as ShaderMaterial).set_shader_parameter("col", pal["c_body"])
	var none := Color(0, 0, 0, 0)
	var b := _boom[0]
	b.put(c + Vector3.UP * r * 0.2 - _org, Basis(Vector3(r * 1.8 * float(opts.get("flash", 1.0)), 0.24, randf() * 10.0), Vector3.ZERO, Vector3(0.0, 0.0, b.now)), Color.WHITE, none, 0.24)
	b = _boom[1]
	b.put(c - _org, Basis(Vector3(r, 0.62, randf() * 10.0), Vector3(heat, 1.0 if ground else 0.0, randf() * TAU), Vector3(0.0, 0.0, b.now)), Color.WHITE, none, 0.62)
	if not ground:
		return true
	if lean < 2 and bool(opts.get("ring", true)):
		b = _boom[2]
		var r0 := r * 0.3
		var r1 := r * 2.3
		b.put(pos + Vector3(0.0, 0.3, 0.0) - _org, Basis(Vector3(r0, r1, r * 0.7), Vector3(0.55, float(clampi(int(TAU * (r0 + r1) * 0.5 / 14.0), 3, 14)), heat),
				Vector3(randf() * 10.0, 0.0, b.now)), Color.WHITE, none, 0.55)
	b = _boom[3]
	b.put(pos + Vector3(0.0, 0.28, 0.0) - _org, Basis(Vector3(r * 3.2, 0.8, 1.0), Vector3(randf() * 10.0, 0.0, 0.0), Vector3(0.0, 0.0, b.now)), Color.WHITE, none, 0.8)
	return true


## 一次爆炸，r = 火球半径（米）。组合：闪光 → 胀开的火球壳 → 一圈往外翻的火团 + 几条往上蹿的火舌 → 墨烟 → 火星 / 碎片 / 余烬；
## ground = 落在地上：半球壳 + 地面冲击环 + 光池。opts：heat、smoke（false 不出烟）、shards（false 不迸碎片）、flash（闪光倍率）、ring（false 不出地环）
static func explosion(pos: Vector3, r: float, ground := true, opts := {}) -> void:
	if not ok():
		return
	var heat := float(opts.get("heat", 1.0))
	var c := pos + Vector3.UP * (r * 0.25 if ground else 0.0)
	var lean := Batch.level(root, c) if Batch.on() else 0
	var boom := _boom_put(pos, c, r, ground, heat, opts, lean)
	# 闪光：一下
	if not boom:
		flare(c + Vector3.UP * r * 0.2, r * 1.8 * float(opts.get("flash", 1.0)), 0.24, {"rays": 1.3, "spikes": 0.9, "spike_n": 7.0, "streak": 0.5, "ring": 0.8, "core_r": 0.07, "power": 0.6})
	# 火球壳：0.12 秒冲到 1.15 倍再回落，0.55 秒烧穿
	if not boom:
		var sd := randf() * 10.0
		var sm := mat(SH_SHELL, {"seed": sd, "heat": heat, "dome": 1.0 if ground else 0.0})
		sm.render_priority = 1
		var sl := 0.62
		var sn := run(sl, func(nd: Fx, t: float, _dt: float) -> void:
			var u := clampf(t / sl, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - minf(u / 0.3, 1.0), 3.0)
			nd.scale = Vector3.ONE * r * (0.25 + 0.9 * e + 0.12 * u)
			sm.set_shader_parameter("t", t)
			sm.set_shader_parameter("k", smoothstep(0.12, 1.0, u)), c)
		sn.scale = Vector3.ONE * r * 0.25
		sn.rotation.y = randf() * TAU
		mesh_node(sphere(), sm, sn, r * 2.0)
	# 往外翻的火团（贴着壳的外沿滚出去）
	var flames := cnt(12) if lean == 0 else 3
	for i in flames:
		var a := TAU * float(i) / float(flames) + randf() * 0.5
		var d := Vector3(cos(a), randf_range(0.1, 0.8), sin(a)).normalized()
		emit(FLAME, c + d * r * 0.45, d * r * randf_range(2.4, 3.8), randf_range(0.6, 1.0), r * 0.5, r * randf_range(0.9, 1.35), randf_range(0.45, 0.9) * heat,
				3.0, 4.0, 0.0, randf_range(-1.2, 1.2))
	if lean == 2:
		Batch.spend(flames)
		return
	# 预算紧时细碎只放约四分之一
	var few := 1 if lean == 0 else 4
	# 往上蹿的火舌
	for i in cnt(6 / few):
		var o := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * r * 0.4
		emit(TONGUE, c + o, Vector3(o.x * 1.2, r * randf_range(3.0, 5.0), o.z * 1.2), randf_range(0.55, 0.95), r * 0.6, r * randf_range(0.8, 1.2), heat * randf_range(0.7, 1.0), 2.2, 2.0, 0.9)
	# 墨烟：晚一拍冒出来，慢慢往上卷
	if bool(opts.get("smoke", true)):
		for i in cnt(5 / few):
			var d2 := Vector3(randf_range(-1.0, 1.0), randf_range(0.3, 1.0), randf_range(-1.0, 1.0)).normalized()
			emit(SMOKE, c + d2 * r * 0.5, d2 * r * randf_range(1.0, 1.8) + Vector3.UP * r * 0.5, randf_range(0.8, 1.25), r * 0.8, r * randf_range(1.5, 2.1), 0.9, 1.6, 1.5, 0.0,
					randf_range(-0.6, 0.6))
	# 细碎：火星（快、带重力）/ 碎片 / 余烬（慢、往上飘）/ 星闪
	sparks(c, 30 / few, r * 7.0, clampf(r * 0.2, 0.4, 1.8), Vector3.UP if ground else Vector3.ZERO, 1.3 if ground else 2.0, 0.9, -24.0)
	if bool(opts.get("shards", true)):
		shards(c, 8 / few, r * 4.5, clampf(r * 0.13, 0.3, 1.2), 1.0)
	embers(c + Vector3.UP * r * 0.5, r * 1.1, 18 / few, clampf(r * 0.1, 0.3, 0.9), r * 0.9, 2.2)
	glints(c, r * 1.1, 4 / few, clampf(r * 0.3, 0.8, 2.4), 0.45)
	if boom:
		# 一颗粒子和一格面片差不多贵。手机档满放四十来颗，减过的十来颗
		Batch.spend(41 if lean == 0 else 12)
	elif ground:
		if bool(opts.get("ring", true)):
			ring(pos, r * 0.3, r * 2.3, 0.55, r * 0.7, heat)
		light(pos, r * 3.2, 0.8, Color(0, 0, 0, 0), 1.0)


# ====================================================================
# 预警
# ====================================================================

## 地面预警法阵：r 米、dur 秒涨满（涨满 = 打下来）。opts：sx / sz 椭圆、yaw、kind（0 整枚法阵 / 1 影子 / 2 只画外环）、hold（涨满后再留多久）、
## pal（另用一套调色板）。返回节点：可以提前删（招被打断）
static func sigil(pos: Vector3, r: float, dur: float, opts := {}) -> Fx:
	var hold := float(opts.get("hold", 0.1))
	var kind := float(opts.get("kind", 0))
	var m := mat(SH_SIGIL, {"seed": randf() * 10.0, "kind": kind, "lw": clampf(0.11 / maxf(r, 0.5), 0.004, 0.03)}, opts.get("pal", {}))
	m.render_priority = -2
	var n := run(dur + hold, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("fill", clampf(t / maxf(dur, 0.01), 0.0, 1.0))
		m.set_shader_parameter("appear", clampf(t / minf(0.35, dur * 0.4), 0.0, 1.0))
		if t > dur:
			var u := (t - dur) / maxf(hold, 0.01)
			m.set_shader_parameter("fade", u)
			nd.scale = Vector3.ONE * (1.0 + u * 0.05), pos + Vector3(0.0, 0.24, 0.0))
	var mi := mesh_node(plane(), m, n, r)
	mi.scale = Vector3(r * float(opts.get("sx", 1.0)), 1.0, r * float(opts.get("sz", 1.0)))
	mi.rotation.y = float(opts.get("yaw", 0.0))
	return n


## 立体预警筒：以 cen 为心、半径 r、世界高度 y0 ~ y1 的一圈，dur 秒光丝从底长到顶（长满 = 打下来）
static func warn_cyl(cen: Vector3, r: float, y0: float, y1: float, dur: float) -> Fx:
	var h := maxf(y1 - y0, 0.5)
	var m := mat(SH_WARN, {"seed": randf() * 10.0, "cols": float(clampi(int(TAU * r / 7.0), 8, 48)), "rim": clampf(0.35 / h, 0.01, 0.12)})
	var n := run(dur, func(nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("fill", clampf(t / maxf(dur, 0.01), 0.0, 1.0))
		var u := clampf(t / 0.2, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 3.0)
		nd.scale = Vector3(r * (0.75 + 0.25 * e), 1.0, r * (0.75 + 0.25 * e)), Vector3(cen.x, 0.0, cen.z))
	var mi := mesh_node(tube(), m, n, maxf(r, h))
	mi.position.y = y0
	mi.scale = Vector3(1.0, h, 1.0)
	return n


# ====================================================================
# 光炮 / 光柱
# ====================================================================

## 一根光炮的两层筒（芯 + 外鞘）挂在 parent 下：筒的 Y 轴 = 炮身，长 1、半径 1（由调用方缩放 parent）。返回 [芯材质, 鞘材质, 芯节点, 鞘节点]
static func _beam_pair(parent: Node3D, flow: float, palette := {}) -> Array:
	var sd := randf() * 10.0
	var cm := mat(SH_BEAM, {"seed": sd, "mode": 0.0, "flow": flow}, palette)
	var sm := mat(SH_BEAM, {"seed": sd + 3.0, "mode": 1.0, "flow": flow}, palette)
	cm.render_priority = 1
	var core := mesh_node(tube(), cm, parent, 8.0)
	var sheath := mesh_node(tube(), sm, parent, 8.0)
	return [cm, sm, core, sheath]


## 光炮：每帧问 from_fn() / to_fn()（世界坐标），r 粗（芯的半径，米）、life 秒（头 0.12 秒从一根线涨粗、尾 0.28 秒收回一根线）。
## 自带：炮口的光、沿炮身飞的火星、绕着炮身的余烬。落点的效果由出招那边放（它知道打在什么上）。返回节点（可以提前删）。opts：pal、mouth（false 不画炮口光）、taper（起点粗细 ÷ 终点粗细，< 1 = 喇叭口的喷流）、heat（< 1 = 偏橙的火，不是白热的光）
static func beam(from_fn: Callable, to_fn: Callable, r: float, life: float, opts := {}) -> Fx:
	var n := run(life, Callable())
	var pr: Array = _beam_pair(n, 1.0, opts.get("pal", {}))
	var cm: ShaderMaterial = pr[0]
	var sm: ShaderMaterial = pr[1]
	var core: MeshInstance3D = pr[2]
	var sheath: MeshInstance3D = pr[3]
	var mouth: Fx = null
	if bool(opts.get("mouth", true)):
		mouth = flare(from_fn.call(), minf(r * 2.6, 9.0), -1.0, {"hold": true, "rays": 1.2, "spikes": 0.7, "streak": 0.6, "ring": 0.0, "core_r": 0.14, "power": 0.3, "pal": opts.get("pal", {})})
		n.tree_exiting.connect(func() -> void:
			if is_instance_valid(mouth):
				mouth.queue_free())
	var st := {"acc": 0.0}
	for m0: ShaderMaterial in [cm, sm]:
		m0.set_shader_parameter("taper", float(opts.get("taper", 1.0)))
		m0.set_shader_parameter("heat", float(opts.get("heat", 1.0)))
	n.tick = func(nd: Fx, t: float, dt: float) -> void:
		var a: Vector3 = from_fn.call()
		var b: Vector3 = to_fn.call()
		var d := b - a
		var l := maxf(d.length(), 0.5)
		var dir := d / l
		nd.global_transform = Transform3D(ybasis(d), a)
		var k := clampf(t / 0.12, 0.0, 1.0) * clampf((life - t) / 0.28, 0.0, 1.0)
		var wob := 1.0 + 0.05 * sin(t * 43.0)
		for m: ShaderMaterial in [cm, sm]:
			m.set_shader_parameter("t", t)
			m.set_shader_parameter("k", k)
			m.set_shader_parameter("vrep", clampf(l / maxf(r * 3.0, 1.0), 1.0, 60.0))
			m.set_shader_parameter("cap0", clampf(r * 1.5 / l, 0.0, 0.3))
		core.scale = Vector3(r * wob, l, r * wob)
		sheath.scale = Vector3(r * 2.1, l, r * 2.1)
		core.extra_cull_margin = l
		sheath.extra_cull_margin = l
		if mouth != null and is_instance_valid(mouth):
			mouth.global_position = a + dir * r * 0.5
			mouth.set_meta("power", 0.3 + 0.45 * k)
		# 沿炮身飞的火星 + 甩出去的余烬
		st["acc"] = float(st["acc"]) + dt * (26.0 if lite else 60.0) * k
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var side := rand_dir().cross(dir).normalized()
			var at := a + dir * l * randf() + side * r * randf_range(0.9, 1.8)
			if randf() < 0.6:
				emit(SPARK, at, dir * randf_range(60.0, 140.0) + side * randf_range(2.0, 9.0), randf_range(0.2, 0.45), r * 0.35, r * 0.1, 1.0, 1.0, 0.0, 1.6)
			else:
				emit(EMBER, at, side * randf_range(3.0, 9.0) + dir * randf_range(6.0, 20.0), randf_range(0.5, 1.0), r * 0.22, r * 0.1, 1.0, 1.5, 3.0)
	return n


## 天上砸下来的光柱：pos = 落点（地面），r 粗，top 多高。先一根细线打下来（0.05 秒），涨成光柱，0.5 秒收掉；
## 落点：闪光 + 冲击环 + 一圈矮火墙 + 火星 / 碎片 + 光池。strike = 落地那一下的总寿命
static func pillar(pos: Vector3, r: float, top := 200.0, life := 0.6, flow := -1.0) -> void:
	if not ok():
		return
	var n := run(life, Callable(), pos)
	var pr: Array = _beam_pair(n, flow)
	var cm: ShaderMaterial = pr[0]
	var sm: ShaderMaterial = pr[1]
	var core: MeshInstance3D = pr[2]
	var sheath: MeshInstance3D = pr[3]
	n.tick = func(_nd: Fx, t: float, _dt: float) -> void:
		var k := clampf(t / 0.06, 0.0, 1.0) * (1.0 - smoothstep(life * 0.35, life, t))
		var punch := 1.0 + 0.35 * maxf(1.0 - t / 0.14, 0.0)
		for m: ShaderMaterial in [cm, sm]:
			m.set_shader_parameter("t", t)
			m.set_shader_parameter("k", k)
			m.set_shader_parameter("vrep", clampf(top / maxf(r * 3.0, 1.0), 2.0, 60.0))
		core.scale = Vector3(r * punch, top, r * punch)
		sheath.scale = Vector3(r * 2.2 * punch, top, r * 2.2 * punch)
	core.extra_cull_margin = top
	sheath.extra_cull_margin = top
	flare(pos + Vector3.UP * r * 0.6, minf(r * 2.6, 14.0), 0.28, {"rays": 1.3, "spikes": 0.8, "streak": 0.5, "core_r": 0.07, "power": 0.45})
	ring(pos, r * 0.5, r * 3.2, 0.5, r * 1.1)
	wall(pos, r * 1.5, r * 2.2, 0.5, {"solid": 0.3, "grow": 0.06})
	light(pos, minf(r * 4.0, 22.0), 0.7)
	sparks(pos + Vector3.UP, 18, r * 9.0, clampf(r * 0.16, 0.3, 1.0), Vector3.UP, 1.1, 0.7, -24.0)
	embers(pos + Vector3.UP * r, r * 1.4, 8, clampf(r * 0.1, 0.25, 0.6), r * 2.0, 1.4)
	for i in cnt(5):
		var o := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * r * 0.8
		emit(TONGUE, pos + o, Vector3(o.x, r * randf_range(4.0, 7.0), o.z), randf_range(0.4, 0.65), r * 1.0, r * 1.6, 1.0, 2.0, 2.0, 1.0)


# ====================================================================
# 地面
# ====================================================================

## 熔岩地裂：from 起往 dir 裂 len 米、宽 w 米；返回节点，meta "reach"（0~1 裂到哪）/ "heat"（1 熔融 → 0 冷）由调用方控制
static func crack(from: Vector3, dir: Vector3, len: float, w: float, life: float) -> Fx:
	var m := mat(SH_CRACK, {"seed": randf() * 10.0, "len": len, "wid": w})
	m.render_priority = -1
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var st := {"last": 0.0, "acc": 0.0}
	var n := run(life, func(nd: Fx, t: float, dt: float) -> void:
		var heat := float(nd.get_meta("heat", 1.0))
		var reach := float(nd.get_meta("reach", 1.0))
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("heat", heat)
		m.set_shader_parameter("reach", reach)
		# 缝尖往前窜的这一段：拔火舌 + 溅火星
		var last := float(st["last"])
		if reach > last + 0.001 and heat > 0.3:
			var step := maxf(w * 0.55, 1.6)
			var x := last * len
			while x < reach * len:
				var q := nd.global_position + d * x + Vector3((randf() - 0.5) * w * 0.25, 0.1, (randf() - 0.5) * w * 0.25)
				emit(TONGUE, q, Vector3(0.0, w * randf_range(1.3, 2.4), 0.0), randf_range(0.4, 0.75), w * 0.4, w * randf_range(0.5, 0.8), heat, 1.5, 2.0, 0.9)
				if randf() < 0.5:
					sparks(q, 2, w * 3.5, clampf(w * 0.09, 0.3, 0.8), Vector3.UP, 0.9, 0.6, -20.0)
				x += step * randf_range(0.7, 1.3)
			st["last"] = reach
		# 裂开以后：沿缝零零星星地窜小火、飘余烬
		st["acc"] = float(st["acc"]) + dt * reach * len * heat * (0.1 if lite else 0.22)
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var q2 := nd.global_position + d * randf() * reach * len + Vector3(0.0, 0.1, 0.0)
			if randf() < 0.6:
				emit(TONGUE, q2, Vector3(0.0, w * randf_range(0.6, 1.2), 0.0), randf_range(0.35, 0.6), w * 0.22, w * 0.4, heat * 0.9, 1.5, 1.5, 0.8)
			else:
				embers(q2, w * 0.3, 1, clampf(w * 0.08, 0.25, 0.6), w * 0.9, 1.2), from + Vector3(0.0, 0.2, 0.0))
	var mi := mesh_node(plane(), m, n, len)
	mi.rotation.y = atan2(-d.z, d.x)
	mi.scale = Vector3(len * 0.5, 1.0, w * 0.5)
	mi.position = d * len * 0.5
	n.set_meta("heat", 1.0)
	n.set_meta("reach", 0.0)
	return n


static func _burn_k(t: float, life: float) -> float:
	return clampf(t / 0.3, 0.0, 1.0) * clampf((life - t) / 1.2, 0.0, 1.0)


## 地上烧着的一块圆（r 米、烧 life 秒）：焦底 + 熔纹 + 边界火线，上面一直冒火苗 / 余烬，一摊光
static func burn_disc(pos: Vector3, r: float, life: float, flames := true) -> Fx:
	var m := mat(SH_BURN, {"seed": randf() * 10.0, "shape": 0.0, "size": r, "k": 0.0})
	m.render_priority = -1
	var lt := light(pos, r * 2.2, -1.0, Color(0, 0, 0, 0), 0.55)
	var st := {"acc": 0.0}
	var n := run(life, func(_nd: Fx, t: float, dt: float) -> void:
		var k := _burn_k(t, life)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("k", k)
		if is_instance_valid(lt):
			lt.set_meta("k", k)
		if not flames:
			return
		st["acc"] = float(st["acc"]) + dt * r * (0.5 if lite else 1.1) * k
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var a := randf() * TAU
			var rr := sqrt(randf()) * r * 0.9
			var at := pos + Vector3(cos(a) * rr, 0.4, sin(a) * rr)
			if randf() < 0.7:
				emit(TONGUE, at, Vector3(randf_range(-1.0, 1.0), randf_range(5.0, 9.0), randf_range(-1.0, 1.0)), randf_range(0.45, 0.8), randf_range(1.6, 2.6),
						randf_range(2.6, 4.2), randf_range(0.5, 0.95), 0.8, 2.0, 0.8)
			else:
				emit(EMBER, at, Vector3(randf_range(-1.0, 1.0), randf_range(3.0, 7.0), randf_range(-1.0, 1.0)), randf_range(0.8, 1.5), 0.35, 0.15, 1.0, 0.4, 1.0), pos + Vector3.UP * 0.26)
	n.tree_exiting.connect(func() -> void:
		if is_instance_valid(lt):
			lt.queue_free())
	var mi := mesh_node(plane(), m, n, r)
	mi.scale = Vector3(r * 1.25, 1.0, r * 1.25)
	return n


## 地上烧着的一长条（a → b、宽 w 米、烧 life 秒）
static func burn_strip(a: Vector3, b: Vector3, w: float, life: float) -> Fx:
	var d := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var l := maxf(d.length(), 0.5)
	d /= l
	var full := l + w
	var m := mat(SH_BURN, {"seed": randf() * 10.0, "shape": 1.0, "aspect": full / w, "size": w * 0.5, "k": 0.0})
	m.render_priority = -1
	var st := {"acc": 0.0}
	var n := run(life, func(_nd: Fx, t: float, dt: float) -> void:
		var k := _burn_k(t, life)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("k", k)
		st["acc"] = float(st["acc"]) + dt * l * (0.14 if lite else 0.34) * k
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var at := a.lerp(b, randf()) + d.cross(Vector3.UP) * randf_range(-0.42, 0.42) * w + Vector3.UP * 0.4
			var sc := clampf(w / 6.0, 0.7, 1.6)
			if randf() < 0.7:
				emit(TONGUE, at, Vector3(randf_range(-1.0, 1.0), randf_range(5.0, 9.0), randf_range(-1.0, 1.0)), randf_range(0.45, 0.8), randf_range(1.6, 2.6) * sc,
						randf_range(2.6, 4.2) * sc, randf_range(0.5, 0.95), 0.8, 2.0, 0.8)
			else:
				emit(EMBER, at, Vector3(randf_range(-1.0, 1.0), randf_range(3.0, 7.0), randf_range(-1.0, 1.0)), randf_range(0.8, 1.5), 0.35, 0.15, 1.0, 0.4, 1.0), (a + b) * 0.5 + Vector3.UP * 0.26)
	var mi := mesh_node(plane(), m, n, full)
	mi.rotation.y = atan2(-d.z, d.x)
	mi.scale = Vector3(full * 0.5 * 1.1, 1.0, w * 0.5 * 1.25)
	return n


# ====================================================================
# 弧光（爪 / 尾 / 翼）
# ====================================================================

## 扇环网格：在 XZ 平面上，圆心在原点，半径 inner ~ 1，从 +X 起逆着转 span 弧度；UV.x 沿弧、UV.y 径向（0 里 → 1 外）
static func arc_mesh(span: float, inner := 0.6) -> ArrayMesh:
	var key := "%0.2f_%0.2f" % [span, inner]
	if _arcs.has(key):
		return _arcs[key]
	var n := maxi(int(span / 0.09), 8)
	var vs := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in n + 1:
		var u := float(i) / float(n)
		var a := span * u
		var d := Vector3(cos(a), 0.0, -sin(a))
		vs.append(d * inner)
		vs.append(d)
		uv.append(Vector2(u, 0.0))
		uv.append(Vector2(u, 1.0))
	for i in n:
		var k := i * 2
		idx.append_array(PackedInt32Array([k, k + 2, k + 3, k, k + 3, k + 1]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_arcs[key] = am
	return am


## 一道弧光：以 cen 为圆心、半径 r、在 basis 的 XZ 平面上，从 basis.x 方向起扫 span 弧度（dirn -1 = 反着扫）。
## sweep 秒扫完，再 fade 秒烧没。width = 月牙最厚处占半径的多少。返回节点
static func slash(cen: Vector3, basis: Basis, r: float, span: float, sweep := 0.12, fade := 0.3, width := 0.4, dirn := 1.0) -> Fx:
	var m := mat(SH_SLASH, {"seed": randf() * 10.0, "urep": clampf(span * 0.9, 1.0, 6.0), "head": 0.0, "tail": 1.0})
	m.render_priority = 1
	var life := sweep + fade
	var n := run(life, func(_nd: Fx, t: float, _dt: float) -> void:
		var u := clampf(t / maxf(sweep, 0.01), 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 2.2)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("head", e * 1.04)
		m.set_shader_parameter("k", clampf((t - sweep * 0.7) / maxf(fade, 0.01), 0.0, 1.0)), cen)
	var b := basis.orthonormalized()
	if dirn < 0.0:
		b = Basis(b.x, b.y, -b.z)
	n.global_basis = b
	n.scale = Vector3.ONE * r
	mesh_node(arc_mesh(span, 1.0 - width), m, n, r)
	return n


# ====================================================================
# 火球 / 聚气
# ====================================================================

## 一颗火球 / 流星：火球壳（常驻）+ 一团光 + 自己掉的火舌拖尾 / 火星 / 余烬。返回节点，位置由出招那边每帧设；不自己删。
## meta "hot" 0~1 可以调亮（快炸了）
static func fireball(r: float, pos: Vector3) -> Fx:
	var m := mat(SH_SHELL, {"seed": randf() * 10.0, "heat": 0.88, "k": 0.1})
	m.render_priority = 1
	var st := {"last": pos, "acc": 0.0}
	var gl := flare(pos, r * 2.1, -1.0, {"hold": true, "rays": 0.7, "spikes": 0.0, "streak": 0.25, "ring": 0.0, "core_r": 0.04, "power": 0.3})
	var n := run(-1.0, func(nd: Fx, t: float, dt: float) -> void:
		m.set_shader_parameter("t", t * 1.6)
		var p := nd.global_position
		if is_instance_valid(gl):
			gl.global_position = p
		var mv := p - (st["last"] as Vector3)
		st["last"] = p
		var l := mv.length()
		if l < 0.05 or dt <= 0.0:
			return
		var d := mv / l
		var spd := l / dt
		nd.global_basis = ybasis(d)
		st["acc"] = float(st["acc"]) + l
		var step := r * (1.3 if lite else 0.7)
		while float(st["acc"]) >= step:
			st["acc"] = float(st["acc"]) - step
			var j := rand_dir() * r * 0.35
			emit(TONGUE, p - d * r * 0.3 + j, d * spd * 0.22 + j * 2.0, randf_range(0.32, 0.5), r * 2.2, r * 0.7, randf_range(0.6, 1.0), 1.0, 1.5, 1.4)
			if randf() < 0.55:
				emit(SPARK, p + j, -d * spd * randf_range(0.05, 0.3) + rand_dir() * r * 6.0, randf_range(0.3, 0.6), r * 0.3, r * 0.08, 1.0, 1.5, -12.0, 1.2)
			if randf() < 0.3:
				emit(EMBER, p + j, rand_dir() * r * 2.0, randf_range(0.6, 1.1), r * 0.22, r * 0.1, 1.0, 1.0, 2.0), pos)
	n.tree_exiting.connect(func() -> void:
		if is_instance_valid(gl):
			gl.queue_free())
	var mi := mesh_node(sphere(), m, n, r * 2.0)
	mi.scale = Vector3(r, r * 1.3, r)
	return n


## 聚气：dur 秒里一道道流光从四周收进 pos（r = 从多远收过来）。每帧调用方可以通过返回节点的 global_position 跟着嘴走
static func gather(pos: Vector3, r: float, dur: float, tint := Color.WHITE, core := true) -> Fx:
	var st := {"acc": 0.0}
	var fl: Fx = null
	if core:
		fl = flare(pos, r * 0.12, -1.0, {"hold": true, "ring": 0.0, "streak": 0.7, "spike_n": 8.0, "core_r": 0.07, "power": 0.25})
	var fw: WeakRef = weakref(fl)
	var n := run(dur, func(nd: Fx, t: float, dt: float) -> void:
		var k := clampf(t / dur, 0.0, 1.0)
		var f := fw.get_ref() as Fx
		if f != null:
			f.global_position = nd.global_position
			f.set_meta("r", r * (0.1 + 0.2 * k * k))
			f.set_meta("power", 0.25 + 0.55 * k)
		st["acc"] = float(st["acc"]) + dt * (30.0 if lite else 80.0) * (0.4 + k)
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var d := rand_dir()
			var lf := randf_range(0.3, 0.55)
			var from := nd.global_position + d * r * randf_range(0.65, 1.0)
			var v := -d * (r / lf) * 0.9
			var pick := randf()
			if pick < 0.5:
				emit(SPARK, from, v, lf, r * 0.075, r * 0.025, 1.0, 0.0, 0.0, 2.6, 0.0, tint)
			elif pick < 0.75:
				# 火絮：带一点切向速度，旋着卷进去
				var side := d.cross(Vector3.UP)
				if side.length() < 0.1:
					side = Vector3.RIGHT
				emit(FLAME, from, v * 0.8 + side.normalized() * r * 0.9, lf, r * 0.13, r * 0.03, 0.85, 0.0, 0.0, 1.4, randf_range(-2.0, 2.0), tint)
			else:
				emit(GLOW, from, v, lf, r * 0.06, r * 0.015, 1.0, 0.0, 0.0, 0.0, 0.0, tint), pos)
	if fl != null:
		n.tree_exiting.connect(func() -> void:
			var f2 := fw.get_ref() as Fx
			if f2 != null:
				f2.queue_free())
	return n


# ====================================================================
# 组合件：火浪 / 瞄准线 / 飞翎 / 爪
# ====================================================================

## 往外推的火浪（一圈火墙）：从 r0 开始每秒长 v 米、life 秒；h = 打得到人的那段高度（最实的那一截），画出来总高 h × vis。
## 地面波：cen.y = 墙脚；opts.air = true：空中环，cen.y = 环的中线，往上下两边烧。当前半径写在节点的 meta "r" 里（出招那边按它判中）。
## 自带：贴地的冲击环（地面波）、墙脚一路掀起来的火舌 / 火星 / 碎片（opts.kick = false 不掀碎片）
static func wave(cen: Vector3, r0: float, v: float, h: float, life: float, opts := {}) -> Fx:
	var air := bool(opts.get("air", false))
	var vis := float(opts.get("vis", 1.7 if air else 2.6))
	var hv := h * vis
	var r1 := r0 + v * life
	var r_ref := lerpf(r0, r1, 0.6)
	var m := mat(SH_WALL, {"seed": randf() * 10.0, "solid": clampf(1.0 / vis, 0.2, 0.8), "heat": float(opts.get("heat", 1.0)), "flow": 1.0,
			"mirror": 1.0 if air else 0.0, "cols": float(clampi(int(TAU * r_ref / maxf(hv * 1.5, 5.0)), 4, 48))}, opts.get("pal", {}))
	var ground := bool(opts.get("ground", not air))
	var kick := bool(opts.get("kick", not air))
	var gm: ShaderMaterial = null
	if ground:
		gm = mat(SH_RING, {"seed": randf() * 10.0, "turns": float(clampi(int(TAU * r_ref / 14.0), 3, 16)), "heat": float(opts.get("heat", 1.0)), "r": 0.0, "w": 0.01},
				opts.get("pal", {}))
	var gw := clampf(hv * 0.9, 2.5, r1 * 0.12)
	var st := {"acc": 0.0, "kick": r0}
	var n := run(life, Callable(), cen)
	var wall_mi := mesh_node(tube(), m, n, maxf(r1, hv))
	var per_m := (0.05 if lite else 0.11) * clampf(6.0 / maxf(hv, 1.0), 0.15, 1.0)
	n.tick = func(nd: Fx, t: float, dt: float) -> void:
		var r := r0 + v * t
		nd.set_meta("r", r)
		var u := clampf(t / life, 0.0, 1.0)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("grow", clampf(t / 0.1, 0.02, 1.0))
		m.set_shader_parameter("k", smoothstep(0.62, 1.0, u))
		var pop := 1.0 + 0.18 * sin(minf(t / 0.16, 1.0) * PI)
		wall_mi.scale = Vector3(r, hv * pop, r)
		if air:
			wall_mi.position.y = -0.5 * hv * pop
		if gm != null:
			gm.set_shader_parameter("t", t)
			gm.set_shader_parameter("r", r / (r1 * 1.08))
			gm.set_shader_parameter("w", gw * (0.5 + 0.5 * u) / (r1 * 1.08))
			gm.set_shader_parameter("k", smoothstep(0.55, 1.0, u))
		if u > 0.85:
			return
		# 墙脚 / 环上的火：按这一帧的周长放（越大的圈一颗越大，颗数封顶）
		st["acc"] = float(st["acc"]) + dt * minf(TAU * r * per_m * 6.0, 70.0 if lite else 150.0)
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			var a := randf() * TAU
			var out := Vector3(cos(a), 0.0, sin(a))
			var at := nd.global_position + out * r
			if air:
				at.y += randf_range(-0.3, 0.3) * hv
				emit(FLAME, at, out * v * 0.55 + Vector3.UP * randf_range(-1.0, 1.0) * hv, randf_range(0.3, 0.5), hv * 0.4, hv * 0.15, randf_range(0.6, 1.0), 1.0, 0.0, 0.0,
						randf_range(-2.0, 2.0))
			elif randf() < 0.6:
				emit(TONGUE, at + Vector3.UP * 0.2, out * v * 0.85 + Vector3.UP * hv * randf_range(1.6, 3.0), randf_range(0.3, 0.5), hv * 0.22, hv * randf_range(0.3, 0.45),
						randf_range(0.45, 0.85), 1.5, 0.0, 0.7)
			else:
				emit(SPARK, at + Vector3.UP * 0.3, out * v * randf_range(0.6, 1.1) + Vector3.UP * hv * randf_range(2.0, 5.0), randf_range(0.35, 0.7),
						clampf(hv * 0.07, 0.3, 1.6), 0.1, 1.0, 1.5, -22.0, 1.3)
		if kick and not lite and r >= float(st["kick"]):
			st["kick"] = r + 8.0
			for i in 2:
				var a2 := randf() * TAU
				shards(nd.global_position + Vector3(cos(a2) * r, 0.4, sin(a2) * r), 2, hv * 2.2, clampf(hv * 0.07, 0.3, 0.9), 1.2)
	n.set_meta("r", r0)
	wall_mi.scale = Vector3(r0, hv * 0.2, r0)
	if gm != null:
		var gi := mesh_node(plane(), gm, n, r1)
		gi.position.y = 0.3
		gi.scale = Vector3(r1 * 1.08, 1.0, r1 * 1.08)
	return n


## 瞄准线：a → b 一根跑着短划的细亮线，dur 秒里前 45% 从 a 长到 b、最后 0.12 秒整条亮起来（= 要打出来了），再留 hold 秒。
## w = 线的粗细（米）。返回节点（招被打断可以提前删）
static func line(a: Vector3, b: Vector3, dur: float, w := 0.35, hold := 0.08, palette := {}) -> Fx:
	var d := b - a
	var l := maxf(d.length(), 0.1)
	var m := mat(SH_LINE, {"seed": randf() * 10.0, "vrep": clampf(l / 5.0, 3.0, 60.0)}, palette)
	var n := run(dur + hold, func(_nd: Fx, t: float, _dt: float) -> void:
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("fill", clampf(t / maxf(dur * 0.45, 0.01), 0.0, 1.0))
		m.set_shader_parameter("solid", clampf((t - (dur - 0.12)) / 0.06, 0.0, 1.0))
		m.set_shader_parameter("fade", clampf((t - dur) / maxf(hold, 0.01), 0.0, 1.0)), a)
	n.global_basis = ybasis(d)
	var mi := mesh_node(tube(), m, n, l)
	var rr := maxf(w * 2.6, 0.5)
	mi.scale = Vector3(rr, l, rr)
	return n


## 一枚飞翎（金色的光矢）：尖朝 -Z，由出招方每帧摆位置 / 朝向；自己拖一路金屑，停住（插在地上）就只剩一根亮着的翎。不自己删
static func bolt(len := 6.0, r := 0.3) -> Fx:
	var cm := mat(SH_BEAM, {"seed": randf() * 10.0, "mode": 0.0, "flow": 1.0, "vrep": 2.0, "cap0": 0.12, "cap1": 0.7, "k": 1.0}, PAL_GOLD)
	var sm := mat(SH_BEAM, {"seed": randf() * 10.0, "mode": 1.0, "flow": 1.0, "vrep": 2.0, "cap0": 0.1, "cap1": 0.6, "k": 1.0}, PAL_GOLD)
	cm.render_priority = 1
	var st := {"last": Vector3.INF}
	var gl := flare(Vector3.ZERO, r * 5.0, -1.0, {"hold": true, "rays": 0.3, "spikes": 1.0, "spike_n": 4.0, "streak": 0.4, "ring": 0.0, "core_r": 0.09, "power": 0.5, "pal": PAL_GOLD})
	var n := run(-1.0, func(nd: Fx, t: float, dt: float) -> void:
		cm.set_shader_parameter("t", t)
		sm.set_shader_parameter("t", t)
		var p := nd.global_position
		var fwd := -nd.global_basis.z.normalized()
		if is_instance_valid(gl):
			gl.global_position = p + fwd * 0.6
		var last: Vector3 = st["last"]
		st["last"] = p
		if not last.is_finite() or dt <= 0.0:
			return
		var mv := p.distance_to(last)
		if mv < 0.05:
			if randf() < dt * 14.0:
				emit(EMBER, p - fwd * randf() * len, rand_dir() * 1.5 + Vector3.UP * 2.0, randf_range(0.5, 0.9), 0.3, 0.1, 1.0, 0.5, 1.0, 0.0, 0.0, Color(1.0, 0.9, 0.55))
			return
		for i in (1 if lite else 2):
			var q := last.lerp(p, randf())
			emit(SPARK, q + rand_dir() * r, -fwd * randf_range(4.0, 16.0) + rand_dir() * 4.0, randf_range(0.25, 0.5), 0.45, 0.1, 1.0, 1.5, -6.0, 1.2, 0.0, Color(1.0, 0.92, 0.6))
		if randf() < 0.5:
			emit(STAR, last.lerp(p, randf()) + rand_dir() * r * 2.0, Vector3.ZERO, randf_range(0.25, 0.45), 0.9, 0.5, 1.0, 0.0, 0.0, 0.0, 0.0, Color(1.0, 0.95, 0.7)))
	n.tree_exiting.connect(func() -> void:
		if is_instance_valid(gl):
			gl.queue_free())
	for pr: Array in [[cm, r], [sm, r * 2.2]]:
		var mi := mesh_node(tube(), pr[0], n, len)
		mi.rotation.x = PI * 0.5
		mi.scale = Vector3(float(pr[1]), len, float(pr[1]))
		mi.position.z = -0.8
	return n


## 一记爪：三道平行的月牙爪痕，沿 swing 撕过去，弧面正对着 fwd 的反方向（= 被抓的人 / 他身后的镜头看过去是正面）；
## pos = 爪痕正中，r = 中间那道的半径（米）。带一下闪光和一把顺着撕的火星
static func claw(pos: Vector3, fwd: Vector3, swing: Vector3, r: float, palette := {}) -> void:
	if not ok():
		return
	var nrm := fwd.normalized()
	var e2 := (swing - nrm * swing.dot(nrm)).normalized()
	if e2.length_squared() < 0.5:
		e2 = nrm.cross(Vector3.UP).normalized()
	# 弧往哪边鼓：垂直于撕的方向、尽量朝上
	var e1 := nrm.cross(e2).normalized()
	if e1.y < 0.0:
		e1 = -e1
	var span := 1.5
	var xw := e1 * cos(span * 0.5) - e2 * sin(span * 0.5)
	var zw := -(e1 * sin(span * 0.5) + e2 * cos(span * 0.5))
	var yw := zw.cross(xw).normalized()
	var b := Basis(xw, yw, zw)
	var cen := pos - e1 * r
	for i in 3:
		var rr := r * (1.0 + 0.26 * (float(i) - 1.0))
		var sl := slash(cen + nrm * (float(i) - 1.0) * r * 0.05, b, rr, span, 0.09 + 0.025 * float(i), 0.32, 0.2 / (1.0 + 0.26 * (float(i) - 1.0)))
		if not palette.is_empty():
			var mi := sl.get_child(0) as MeshInstance3D
			_apply_pal(mi.material_override as ShaderMaterial, palette)
	flare(pos, r * 0.9, 0.26, {"rays": 0.8, "spikes": 1.0, "spike_n": 5.0, "streak": 0.9, "ring": 0.0, "core_r": 0.08, "power": 0.8, "pal": palette})
	sparks(pos, 18, r * 6.0, clampf(r * 0.07, 0.3, 0.9), e2 + nrm * 0.3, 0.7, 0.5, -14.0)
	embers(pos, r * 0.5, 6, clampf(r * 0.05, 0.25, 0.6), r * 0.5, 1.0)
