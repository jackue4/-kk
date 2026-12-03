extends RefCounted
## 熔岩崩拳（上古传承 · 玄阶，2026-12-02；设计 _tasks/inherit/rongyan_bengquan/DESIGN.md）的公共画面：配色、材质、网格、几样一次性的特效。
## 本机（kit_rongyan_bengquan.gd）和联机（remote_fx / look）共用，全是静态函数。做法照 _tasks/vfx/传承特效手册.md：
##   · 岩块（巨拳 / 陨石 / 拳甲 / 火山）= dragon_body._prism 拼的方截面锥台 + dragon_half.gdshader（UV.x 明暗、UV.y 发光）+ dragon_half_outline 墨线，
##     只换配色（化龙的预热里已经编过）。近黑玄武岩本体 + 发光的熔岩缝 / 指节 + 墨线：白格子 / 沙地都读得出，和化龙觉醒的纯火团拉开。
##   · 贴地熔岩（熔池 / 熔脉 / 脚印 / 预警圈）= rb_lava.gdshader（查烘好的噪声，不现算）。
##   · 火团 / 烟 / 焦痕借化龙的 dragon_breath.gd 当画面驱动（换成熔岩配色，暗部更脏）。
##   · 破空 / 震地照搬：CgFx.ring_warp（立着 / 平躺的波动片）+ air_tear 气浪弧（墨黑夹熔橙）+ QiFx.wave。
## 2026-12-02 用户：「不要用实体建模，都用虚影，地上掉下的贴图也不好看」→ 巨拳 / 地涌巨拳 / 火山一律走 rb_ghost（熔岩虚影：深度底 + 半透明、
##   暗边亮轮廓、身上流着熔岩脉）；不再拱实心石块（stone_ring 改成一圈窜起来的火舌）、不再甩实心碎块（rocks 改成尘 + 火星）、不再烧焦痕贴图；
##   熔池改成「地裂透光」（rb_lava），体积靠火苗。
## 网格缓存挂 Vfx.root 的 meta（不放 static var）；延时回调一律先 is_instance_valid。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const Breath := preload("res://scripts/heroes/dragon_breath.gd")
const DragonFx := preload("res://scripts/heroes/dragon_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const SH_LAVA := preload("res://assets/inherit/rongyan_bengquan/rb_lava.gdshader")
const SH_GHOST := preload("res://assets/inherit/rongyan_bengquan/rb_ghost.gdshader")
const SH_GHOST_DEPTH := preload("res://assets/inherit/rongyan_bengquan/rb_ghost_depth.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")

## 配色：贴地熔岩（hot 亮芯 / lava 熔岩 / deep 暗熔 / crust 玄武岩壳 / ink 墨边）+ 岩块（rock_hi / rock_lo / glow / accent / line）+ main（波动 / 冲击环的主色）
const PAL := {"hot": Color(1.0, 0.86, 0.5), "lava": Color(1.0, 0.42, 0.06), "deep": Color(0.55, 0.07, 0.02), "crust": Color(0.07, 0.05, 0.045), "ink": Color(0.03, 0.01, 0.0),
	"rock_hi": Color(0.34, 0.29, 0.26), "rock_lo": Color(0.045, 0.032, 0.028), "glow": Color(1.0, 0.42, 0.05), "accent": Color(1.0, 0.66, 0.2), "line": Color(0.03, 0.01, 0.0),
	"main": Color(1.0, 0.46, 0.1)}
const PAL_AW := {"hot": Color(1.0, 0.97, 0.82), "lava": Color(1.0, 0.74, 0.25), "deep": Color(0.85, 0.2, 0.04), "crust": Color(0.24, 0.05, 0.02), "ink": Color(0.08, 0.0, 0.0),
	"rock_hi": Color(0.36, 0.1, 0.04), "rock_lo": Color(0.1, 0.02, 0.01), "glow": Color(1.0, 0.52, 0.12), "accent": Color(1.0, 0.88, 0.55), "line": Color(0.1, 0.0, 0.0),
	"main": Color(1.0, 0.72, 0.26)}
## 火团（dragon_breath 的 core / edge / body / dark）：比化龙的火暗、脏 —— 岩浆的火带烟
const FIRE := {"core": Color(1.0, 0.88, 0.55), "edge": Color(1.0, 0.48, 0.08), "body": Color(0.62, 0.1, 0.02), "dark": Color(0.07, 0.03, 0.025)}
const FIRE_AW := {"core": Color(1.0, 0.98, 0.86), "edge": Color(1.0, 0.78, 0.3), "body": Color(0.92, 0.28, 0.05), "dark": Color(0.2, 0.03, 0.01)}
## 碎石：玄武岩为主，掺两块烧红的
const STONES := [Color(0.34, 0.29, 0.26), Color(0.24, 0.2, 0.18), Color(0.42, 0.36, 0.32), Color(0.17, 0.14, 0.13)]


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func fire(aw: bool) -> Dictionary:
	return FIRE_AW if aw else FIRE


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func stones(aw: bool) -> Array:
	var out: Array = STONES.duplicate()
	var p := pal(aw)
	out.append((STONES[0] as Color).lerp(p["lava"], 0.35))
	out.append((STONES[1] as Color).lerp(p["deep"], 0.4))
	return out


## 地面高度（借镜头的 floor_fn；同 fz_fx.floor_at）
static func floor_at(p: Vector3) -> float:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return 0.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			var y := float((f as Callable).call(p.x, p.z))
			if is_finite(y):
				return y
	return 0.0


static func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_at(p), p.z)


static func later(sec: float, fn: Callable) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return
	if sec <= 0.0:
		fn.call()
		return
	var tw := Vfx.root.create_tween()
	tw.tween_interval(sec)
	tw.tween_callback(fn)


static func cam_d(p: Vector3) -> float:
	return DragonFx._cam_d(p)


# ---------- 材质 ----------

## 贴地熔岩：shape 0 熔池 · 1 熔脉 · 2 脚印（MultiMesh，inst）· 3 预警圈；size = 面片多大（米）
static func lava_mat(shape: int, aw: bool, size: Vector2, inst := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_LAVA
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("shape", shape)
	m.set_shader_parameter("size_m", size)
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("boil", 0.0)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("seed", randf())
	m.set_shader_parameter("reveal", 1.0)
	m.set_shader_parameter("inst", inst)
	set_lava_pal(m, aw)
	m.render_priority = -2 if shape != 3 else -1
	return m


static func set_lava_pal(m: ShaderMaterial, aw: bool) -> void:
	if m == null:
		return
	var p := pal(aw)
	m.set_shader_parameter("col_hot", p["hot"])
	m.set_shader_parameter("col_lava", p["lava"])
	m.set_shader_parameter("col_deep", p["deep"])
	m.set_shader_parameter("col_crust", p["crust"])
	m.set_shader_parameter("col_ink", p["ink"])


## 岩块材质（dragon_half + 墨线）：line_w = 墨线粗细（米；远了着色器自己按距离放宽）
static func rock_mat(aw: bool, line_w := 0.03) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var line := ShaderMaterial.new()
	line.shader = SH_LINE
	line.set_shader_parameter("width", line_w)
	line.set_shader_parameter("fade", 1.0)
	m.next_pass = line
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_rock(m, aw)
	return m


static func apply_rock(m: ShaderMaterial, aw: bool) -> void:
	if m == null:
		return
	var p := pal(aw)
	# 网页 / 手机的兼容渲染器里 dragon_half 受光更亮：玄武岩被照成米白（12-02 两档对照截图）—— 那一档岩体再压暗一半
	var k := 0.5 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.0
	m.set_shader_parameter("col_hi", (p["rock_hi"] as Color) * k)
	m.set_shader_parameter("col_lo", (p["rock_lo"] as Color) * (0.6 if k < 1.0 else 1.0))
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", 4.2 if aw else 3.4)
	var line := m.next_pass as ShaderMaterial
	if line != null:
		line.set_shader_parameter("line_color", p["line"])


static func set_fade(m: ShaderMaterial, v: float) -> void:
	if m == null:
		return
	m.set_shader_parameter("fade", v)
	var line := m.next_pass as ShaderMaterial
	if line != null:
		line.set_shader_parameter("fade", v)


## 熔岩虚影材质：返回深度底那一层（当 material_override 用），颜色那一层是它的 next_pass（render_priority 高一级）。
## unit = 局部坐标 → 米（网格缩放多少给多少，熔脉疏密按米）；flow = 熔脉往哪流（局部 xy）
static func ghost_mat(aw: bool, unit := 1.0, flow := Vector2(0.0, 1.0), body_a := 0.2) -> ShaderMaterial:
	var dm := ShaderMaterial.new()
	dm.shader = SH_GHOST_DEPTH
	dm.set_shader_parameter("alpha", 1.0)
	dm.set_shader_parameter("near_fade", Vector2(2.0, 5.0))
	dm.render_priority = 1
	var m := ShaderMaterial.new()
	m.shader = SH_GHOST
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("flash", 0.0)
	m.set_shader_parameter("body_a", body_a)
	m.set_shader_parameter("unit", unit)
	m.set_shader_parameter("flow_dir", flow)
	m.set_shader_parameter("near_fade", Vector2(2.0, 5.0))
	m.render_priority = 2
	dm.next_pass = m
	set_ghost_pal(dm, aw)
	return dm


static func set_ghost_pal(dm: ShaderMaterial, aw: bool) -> void:
	var m := dm.next_pass as ShaderMaterial if dm != null else null
	if m == null:
		return
	var p := pal(aw)
	m.set_shader_parameter("col_hot", p["hot"])
	m.set_shader_parameter("col_lava", p["lava"])
	m.set_shader_parameter("col_deep", p["deep"])
	m.set_shader_parameter("col_ink", Color(0.08, 0.015, 0.0) if not aw else Color(0.18, 0.02, 0.0))


## 虚影的参数两层一起设（alpha 两层都要：深度底淡了也别写深度）
static func set_ghost(dm: ShaderMaterial, key: String, v: Variant) -> void:
	if dm == null:
		return
	if key == "alpha" or key == "near_fade":
		dm.set_shader_parameter(key, v)
	var m := dm.next_pass as ShaderMaterial
	if m != null:
		m.set_shader_parameter(key, v)


static func plane() -> PlaneMesh:
	if Vfx.root.has_meta("rb38_plane"):
		return Vfx.root.get_meta("rb38_plane")
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	Vfx.root.set_meta("rb38_plane", q)
	return q


# ---------- 网格 ----------

static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _box(st: SurfaceTool, a: Vector3, b: Vector3, w: float, h: float, hint: Vector3, shade: Vector2, glow: Vector2, taper := 1.0) -> void:
	DragonBody._prism(st, a, b, w, w * taper, h, h * taper, hint, shade, glow, 0.0)


## 玄武岩巨拳（拳面朝 -Z、拳背 +Y，缩放 1 时约 1 米长）：拳身 + 一排发烫的指节 + 拇指 + 腕 + 拳背翘起的岩片 + 两道发光的熔岩缝
static func fist_mesh() -> ArrayMesh:
	var key := "rb38_fist"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := _st()
	# 拳身（深）
	_box(st, Vector3(0, 0, 0.32), Vector3(0, 0, -0.22), 0.84, 0.72, Vector3.UP, Vector2(0.12, 0.34), Vector2(0.0, 0.06))
	# 拳身中间一道熔岩缝（比拳身大一圈的薄片，全亮）
	_box(st, Vector3(0, 0, 0.06), Vector3(0, 0, 0.0), 0.88, 0.76, Vector3.UP, Vector2(0.9, 0.9), Vector2(1.0, 1.0))
	# 四个指节：拳面一排，前端烧得发白
	for i in 4:
		var x := -0.31 + 0.207 * float(i)
		_box(st, Vector3(x, 0.06, -0.2), Vector3(x, 0.06, -0.44), 0.19, 0.26, Vector3.UP, Vector2(0.3, 0.55), Vector2(0.15, 0.95), 0.92)
	# 拇指：横压在拳面下半
	_box(st, Vector3(-0.46, -0.2, 0.02), Vector3(-0.08, -0.24, -0.34), 0.2, 0.2, Vector3.UP, Vector2(0.2, 0.45), Vector2(0.0, 0.5))
	# 腕（深）+ 腕上一道熔岩缝
	# 腕（深，断口那一头烧得通红：从身后看飞走的巨拳，看见的是一截冒着熔岩的断腕）
	_box(st, Vector3(0, -0.02, 0.32), Vector3(0, -0.04, 0.72), 0.6, 0.56, Vector3.UP, Vector2(0.1, 0.55), Vector2(0.05, 1.0), 0.86)
	_box(st, Vector3(0, -0.02, 0.4), Vector3(0, -0.02, 0.46), 0.64, 0.6, Vector3.UP, Vector2(0.9, 0.9), Vector2(1.0, 1.0))
	# 拳背上歪着翘起的三块岩片（剪影不规则；尖上一点光）
	_box(st, Vector3(-0.22, 0.34, 0.24), Vector3(-0.3, 0.56, 0.4), 0.3, 0.22, Vector3(0, 0, 1), Vector2(0.25, 0.5), Vector2(0.0, 0.55), 0.4)
	_box(st, Vector3(0.12, 0.34, 0.12), Vector3(0.18, 0.62, 0.3), 0.28, 0.2, Vector3(0, 0, 1), Vector2(0.25, 0.55), Vector2(0.0, 0.7), 0.35)
	_box(st, Vector3(0.36, 0.3, 0.3), Vector3(0.5, 0.48, 0.5), 0.22, 0.18, Vector3(1, 0, 0), Vector2(0.2, 0.45), Vector2(0.0, 0.4), 0.4)
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


## 一块不规则的玄武岩（单位大小约 1 米）：三块歪斜的岩体叠起来 + 夹在中间的熔岩缝
static func chunk_mesh() -> ArrayMesh:
	var key := "rb38_chunk"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := _st()
	_box(st, Vector3(-0.05, -0.45, 0.0), Vector3(0.05, 0.25, 0.05), 0.9, 0.8, Vector3(0.2, 0, 1), Vector2(0.08, 0.3), Vector2(0.0, 0.05), 0.75)
	_box(st, Vector3(0.12, -0.06, -0.02), Vector3(0.14, 0.02, -0.02), 0.96, 0.86, Vector3(0.2, 0, 1), Vector2(0.9, 0.9), Vector2(1.0, 1.0))
	_box(st, Vector3(0.18, 0.0, -0.08), Vector3(0.3, 0.5, -0.14), 0.62, 0.56, Vector3(-0.3, 0, 1), Vector2(0.25, 0.45), Vector2(0.05, 0.35), 0.6)
	_box(st, Vector3(-0.3, -0.2, 0.2), Vector3(-0.48, 0.18, 0.32), 0.44, 0.4, Vector3(1, 0, 0.3), Vector2(0.18, 0.4), Vector2(0.0, 0.5), 0.55)
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


# ---------- 画面驱动 / 小件 ----------

## 一个画面驱动节点（dragon_breath.gd，不喷）：tick(节点, dt, t) -> bool 每帧调，返回 false 就停；用 puff / scorch 放火团 / 焦痕
static func driver(aw: bool, tick: Callable, cap := 110) -> Node3D:
	var nd: Node3D = Breath.new()
	nd.set("pal", fire(aw))
	nd.set("aw", aw)
	nd.set("tick_fn", tick)
	nd.set("cap", cap)
	Vfx.root.add_child(nd)
	return nd


## 「碎石」→ 尘 + 火星（12-02 用户不要实体：不再甩实心碎块）。参数沿用原来的（n 多少 / 速度 / 大小）
static func rocks(pos: Vector3, dir: Vector3, n: int, speed: float, size: float, aw := false) -> void:
	if Vfx.mute >= 2 or not ok():
		return
	DragonFx._rocks(pos, dir, maxi(n / 2, 4), speed * 0.7, size, true)
	Vfx.line_sparks(pos + Vector3.UP * 0.3, (dir + Vector3.UP).normalized(), pal(aw)["hot"], maxi(n / (2 if Vfx.lite else 1), 4), speed * 1.2, 55.0, 0.45)


## 一圈窜起来的火舌（原来是拱起的实心石块，12-02 用户不要实体）：镜头那一侧的半圈不放 —— 跟随镜头在人身后 8 米，
## 人身周 5 米的一圈有一半会堆在镜头和人之间（手册第七条）；只留圈心前面（顺着镜头视线、比圈心更远）的那一段弧。参数沿用
static func stone_ring(pos: Vector3, r: float, aw: bool, n: int, size := 0.7, rise := 1.2, _hold := 0.4) -> void:
	if not ok():
		return
	var cam := Vfx.root.get_viewport().get_camera_3d()
	var cp := cam.global_position if cam != null else pos + Vector3.BACK * 100.0
	var vf := Vector3(pos.x - cp.x, 0.0, pos.z - cp.z)
	vf = vf.normalized() if vf.length_squared() > 1e-4 else Vector3.FORWARD
	if Vfx.lite:
		n = int(ceil(float(n) * 0.6))
	var pts: Array = []
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * float(i) / float(n) + randf_range(-0.12, 0.12)
		var o := Vector3(cos(a), 0.0, sin(a)) * r * randf_range(0.9, 1.08)
		if o.dot(vf) < r * 0.3 or (pos + o).distance_to(cp) < 7.0:
			continue
		pts.append([pos + o, o.normalized(), randf() * 0.12])
	if pts.is_empty():
		return
	var tick := func(nd: Variant, _dt: float, t: float) -> bool:
		for q: Array in pts:
			if q.size() > 3 or t < float(q[2]):
				continue
			q.append(true)
			var at: Vector3 = q[0]
			var out: Vector3 = q[1]
			for k in 3:
				nd.puff(at + Vector3.UP * 0.2, out * 1.2 + Vector3.UP * (rise * 7.0 * randf_range(0.8, 1.2)), randf_range(0.35, 0.5),
						size * 0.6, size * randf_range(1.4, 2.0), randf_range(0.6, 1.0), 2.2, 2.0, -6.0, 1.0)
		return t < 0.2
	driver(aw, tick, 60)


static func tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, aw: bool, a := 0.92) -> void:
	var p := pal(aw)
	DragonFx._tear(pos, dir, r0, r1, dur, p["ink"], p["lava"], a)


## 前锋推开空气：立着的波动圈（法线 = 去向）+ 一片墨黑夹熔橙的气浪弧；离镜头太近不放
static func air_ring(pos: Vector3, dir: Vector3, r: float, aw: bool) -> void:
	if not ok() or cam_d(pos) < 5.0:
		return
	var p := pal(aw)
	CgFx.ring_warp(pos, dir.normalized(), r, p["main"], 0.4, 0.06)
	tear(pos, dir, r * 0.6, r * 1.2, 0.4, aw, 0.85)


## 预警圈（贴地 rb_lava shape 3）：dur 秒里越来越亮、翻得越来越快，然后收掉。返回节点（可提前 queue_free）
static func warn(g: Vector3, r: float, dur: float, aw: bool) -> MeshInstance3D:
	if not ok():
		return null
	var m := lava_mat(3, aw, Vector2(r * 2.0, r * 2.0))
	var mi := MeshInstance3D.new()
	mi.mesh = plane()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(r * 2.0, 1.0, r * 2.0)), g + Vector3.UP * 0.08)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("boil", v), 0.0, 1.0, maxf(dur, 0.05))
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("alpha", v), 1.0, 0.0, 0.15)
	tw.tween_callback(mi.queue_free)
	return mi


# ---------- 一次性的特效 ----------

## 巨拳 / 陨石炸开：火团往外一炸 + 往上翻的烟 + 碎石 + 平躺的波动 + 冲击环 + 针芒 + 焦痕
static func boom(pos: Vector3, dir: Vector3, r: float, aw: bool, big := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	var fp := fire(aw)
	var g := ground(pos)
	var low := pos.y - g.y < 3.0
	Vfx.shockwave(pos, Vector3.UP if low else -dir, p["main"], 1.2 * r / 3.0)
	if cam_d(pos) > 4.5:
		Vfx.space_ring(pos, r * 0.7, p["main"], 0.4, 0.05)
	rocks(g if low else pos, Vector3.UP + dir * 0.3, 14 if big else 9, 7.0, 1.3 if big else 1.0, aw)
	if low:
		QiFx.wave(g + Vector3.UP * 0.2, r * 1.6, p["main"], 0.45, false, 0.06)
		stone_ring(g, r * 0.9, aw, 9 if big else 7, 0.6, 1.1, 0.35)
	Breath.needles_p(pos, Vector3.UP if low else -dir, 0, fp, r * 1.6, 0.4, 0.1, 18)
	var lite := Vfx.lite
	var st := {"done": false}
	var tick := func(nd: Variant, _dt: float, t: float) -> bool:
		if not bool(st["done"]):
			st["done"] = true
			var n := (18 if big else 12) / (2 if lite else 1)
			for i in n:
				var a := TAU * float(i) / float(n) + randf() * 0.4
				var d := Vector3(cos(a), randf_range(0.15, 0.9), sin(a)).normalized()
				nd.puff(pos + d * 0.4, d * randf_range(7.0, 13.0) * r / 3.0, randf_range(0.45, 0.7), 0.7 * r / 3.0, 2.0 * r / 3.0, 0.9, 1.4, 3.0, 2.5, 1.0)
			for i in (6 if not lite else 3):
				var o := Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * r * 0.4
				nd.puff(pos + o, Vector3(o.x, randf_range(3.0, 6.0), o.z), randf_range(0.8, 1.1), 0.9, 2.6, 0.15, 1.0, 1.2, 2.0, 0.9)
		return t < 0.2
	driver(aw, tick, 40)


## 熔岩喷泉（R 引爆熔池 / Q 冒出来）：一柱往上窜的火团（细高的几条）+ 落回来的熔岩 + 碎石 + 平躺 / 立着的波动 + 石环 + 焦痕
static func geyser(g: Vector3, r: float, h: float, aw: bool, big := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	var fp := fire(aw)
	var gg := g + Vector3.UP * 0.1
	Vfx.shockwave(gg + Vector3.UP * 0.4, Vector3.UP, p["main"], 1.0 + r * 0.35)
	QiFx.wave(gg + Vector3.UP * 0.2, r * 1.8, p["main"], 0.5, false, 0.07 if big else 0.05)
	if cam_d(gg + Vector3.UP * 2.0) > 5.0:
		CgFx.ring_warp(gg + Vector3.UP * 0.6, Vector3.UP, r * 1.2, p["main"], 0.45, 0.06)
	rocks(gg, Vector3.UP, 16 if big else 10, 9.0 if big else 7.0, 1.4 if big else 1.1, aw)
	stone_ring(gg, r * 0.95, aw, 10 if big else 7, 0.6 + 0.08 * r, 1.4, 0.35)
	Breath.needles_p(gg + Vector3.UP * 0.4, Vector3.UP, 3, fp, h * 0.8, 0.45, 0.12, 20)
	DragonFx._ground_ring(gg, p["hot"], 0.6, r * 1.8, 0.4)
	DragonFx._ground_ring(gg, p["ink"], 0.4, r * 1.3, 0.5, 0.05)
	var lite := Vfx.lite
	var st := {"acc": 0.0, "first": false}
	var cols := 5 if not lite else 3
	var tick := func(nd: Variant, dt: float, t: float) -> bool:
		if not bool(st["first"]):
			st["first"] = true
			# 根上往外溅一圈
			for i in (10 if not lite else 5):
				var a := TAU * float(i) / 10.0 + randf() * 0.4
				var d := Vector3(cos(a), 0.0, sin(a))
				nd.puff(gg + d * r * 0.5 + Vector3.UP * 0.3, d * randf_range(6.0, 10.0) + Vector3.UP * 4.0, randf_range(0.4, 0.6), 0.6, 1.6, 0.8, 1.6, 2.5, -6.0, 1.0)
		if t > 0.55:
			return t < 0.6
		# 往上窜的柱：几条细高的焰舌（不是一根粗柱子），0.4 秒里一直冒
		st["acc"] = float(st["acc"]) + dt * (70.0 if not lite else 34.0)
		while float(st["acc"]) >= 1.0:
			st["acc"] = float(st["acc"]) - 1.0
			if t > 0.4:
				continue
			var k := randi() % cols
			var a := TAU * float(k) / float(cols) + t * 2.0
			var o := Vector3(cos(a), 0.0, sin(a)) * r * randf_range(0.1, 0.55)
			var vy := h * randf_range(2.2, 2.8)
			nd.puff(gg + o + Vector3.UP * 0.4, Vector3(o.x * 0.6, vy, o.z * 0.6), randf_range(0.45, 0.6), 0.6 + r * 0.12, randf_range(1.3, 1.9) + r * 0.2,
					randf_range(0.6, 1.0), 2.2, 2.2, -4.0, 1.0)
		return true
	driver(aw, tick, 90 if big else 60)


## 熔岩溅一下（钻地入口 / 小落点）：一圈往外的火团 + 平躺的收气波 + 碎石
static func splash(g: Vector3, r: float, aw: bool, inward := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	QiFx.wave(g + Vector3.UP * 0.2, r * 1.6, p["main"], 0.35, inward, 0.05)
	rocks(g, Vector3.UP, 6, 5.0, 0.8, aw)
	var lite := Vfx.lite
	var st := {"d": false}
	var tick := func(nd: Variant, _dt: float, t: float) -> bool:
		if not bool(st["d"]):
			st["d"] = true
			for i in (10 if not lite else 5):
				var a := TAU * float(i) / 10.0 + randf() * 0.5
				var d := Vector3(cos(a), 0.0, sin(a))
				var v := (-d * 3.0 + Vector3.UP * 6.0) if inward else (d * 5.0 + Vector3.UP * 5.0)
				nd.puff(g + d * r * (0.8 if inward else 0.3) + Vector3.UP * 0.3, v, randf_range(0.35, 0.5), 0.35, 1.0, 0.85, 1.5, 2.0, -9.0, 1.0)
		return t < 0.1
	driver(aw, tick, 24)


## R 火山崩 / 觉醒开场的双拳砸地：dun_slam + 冲击环 + 两圈石环 + 平躺的大波 + 贴地针芒
static func slam(g: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var fp := fire(aw)
	Vfx.dun_slam(g + Vector3.UP * 0.05, p["main"], 1.2)
	QiFx.wave(g + Vector3.UP * 0.2, r * 1.5, p["main"], 0.55, false, 0.08)
	if cam_d(g + Vector3.UP) > 4.0:
		CgFx.ring_warp(g + Vector3.UP * 0.5, Vector3.UP, r, p["main"], 0.5, 0.07)
	DragonFx._ground_ring(g, p["hot"], 0.8, r * 1.4, 0.4)
	DragonFx._ground_ring(g, p["ink"], 0.6, r * 1.1, 0.5, 0.06)
	stone_ring(g, r * 0.6, aw, 9, 0.7, 1.4, 0.35)
	later(0.12, func() -> void: stone_ring(g, r * 1.0, aw, 12, 0.8, 1.7, 0.3))
	Breath.needles_p(g + Vector3.UP * 0.3, Vector3.UP, 2, fp, r * 1.4, 0.45, 0.12, 26)
	rocks(g, Vector3.UP, 18, 8.0, 1.3, aw)
	tear(g + Vector3.UP * 0.6, Vector3.UP, r * 0.3, r * 1.1, 0.5, aw)


## 地裂 / 熔河的前锋（Z）：从 a 沿地面跑到 b（speed 米/秒）。缝里一路往上喷火团、每 4 米一圈立着的破空圈 + 气浪弧；
## wave = 觉醒熔河：前锋是一堵 3 米高的岩浆浪（一排宽的火团往前卷）。只管画，犁沟 / 熔脉由 kit 做
static func crack_run(a: Vector3, b: Vector3, w: float, aw: bool, speed: float, wave := false) -> void:
	if not ok():
		return
	var d := b - a
	var L := d.length()
	if L < 0.5:
		return
	var f := d / L
	var side := f.cross(Vector3.UP).normalized()
	var lite := Vfx.lite
	var st := {"acc": 0.0, "ring": 0.0, "last": 0.0}
	var tick := func(nd: Variant, dt: float, t: float) -> bool:
		var s := minf(t * speed, L)
		var prev := float(st["last"])
		st["last"] = s
		var front := a + f * s
		front.y = floor_at(front)
		# 前锋：火团从缝里往上喷（浪 = 一排宽的、往前卷）
		st["acc"] = float(st["acc"]) + dt * ((80.0 if wave else 55.0) * (0.5 if lite else 1.0))
		while float(st["acc"]) >= 1.0 and s < L:
			st["acc"] = float(st["acc"]) - 1.0
			var o := side * randf_range(-w * 0.5, w * 0.5)
			if wave:
				nd.puff(front + o + Vector3.UP * 0.4, f * randf_range(10.0, 16.0) + Vector3.UP * randf_range(5.0, 9.0), randf_range(0.4, 0.55),
						1.0, randf_range(2.2, 3.0), randf_range(0.5, 0.95), 1.6, 3.0, -8.0, 1.0)
			else:
				nd.puff(front + o * 0.5 + Vector3.UP * 0.3, Vector3(o.x, randf_range(6.0, 11.0), o.z) + f * 2.0, randf_range(0.35, 0.5),
						0.45, randf_range(1.0, 1.5), randf_range(0.6, 1.0), 2.0, 2.0, -5.0, 1.0)
		# 每 4 米：立着的破空圈 + 气浪弧 + 一块焦痕
		if s - float(st["ring"]) >= (4.0 if not lite else 7.0) and s < L:
			st["ring"] = s
			air_ring(front + Vector3.UP * (1.6 if wave else 1.0), f, (w * 0.9 + 1.0) if wave else w * 0.9, aw)
			if wave:
				rocks(front, Vector3.UP + f, 6, 6.0, 1.0, aw)
		if s >= L and prev >= L:
			return false
		return true
	driver(aw, tick, 120 if wave else 80)


## 钻地入口：岩浆往里一收（平躺的收气波）+ 一圈往里落的火团
static func dive(g: Vector3, aw: bool) -> void:
	splash(g, 1.6, aw, true)
	if ok():
		Vfx.space_ring(g + Vector3.UP * 0.8, 1.4, pal(aw)["main"], 0.3, 0.04)


## 冒出来：熔岩上勾（喷泉）；giant = 觉醒的地涌巨拳（一只 5 米的玄武岩巨拳从地里往上一拳）
static func emerge(g: Vector3, r: float, aw: bool, giant: bool) -> void:
	geyser(g, r, 7.0 if not giant else 11.0, aw, giant)
	if not giant or not ok():
		return
	var S := 5.2
	var m := ghost_mat(aw, S, Vector2(0.0, -1.0), 0.34)
	var mi := MeshInstance3D.new()
	mi.mesh = fist_mesh()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	# 拳面朝上（-Z → +Y）
	var bs := Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, randf() * TAU)
	mi.global_transform = Transform3D(bs.scaled(Vector3.ONE * S), g - Vector3.UP * S * 0.7)
	var tw := mi.create_tween()
	set_ghost(m, "flash", 1.0)
	tw.tween_property(mi, "global_position", g + Vector3.UP * S * 0.55, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(v: float) -> void: set_ghost(m, "flash", v), 1.0, 0.0, 0.35)
	tw.tween_interval(0.45)
	tw.tween_method(func(v: float) -> void: set_ghost(m, "alpha", v), 1.0, 0.0, 0.35)
	tw.parallel().tween_property(mi, "global_position", g - Vector3.UP * S * 0.3, 0.35).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	stone_ring(g, 3.4, aw, 12, 0.9, 2.0, 0.4)


## 吃下去 / 觉醒开场：双拳一撞 —— 身上一圈熔岩往外炸 + 平躺的波 + 立着的空间波动 + 往上的针芒
static func burst(c: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	var fp := fire(aw)
	var g := ground(c)
	if c.y - g.y > 6.0:
		g = c - Vector3.UP * 1.0
	QiFx.wave(g + Vector3.UP * 0.2, 5.0 if not big else 7.5, p["main"], 0.4, false, 0.06)
	CgFx.ring_warp(g + Vector3.UP * 0.7, Vector3.UP, 4.0 if not big else 6.0, p["main"], 0.45, 0.06)
	Breath.needles_p(g + Vector3.UP * 0.3, Vector3.UP, 2, fp, 4.5 if not big else 7.0, 0.45, 0.1, 22)
	Vfx.shockwave(c, Vector3.UP, p["main"], 1.4 if not big else 2.0)
	if big:
		stone_ring(g, 3.8, aw, 10, 0.7, 1.5, 0.35)
		if not Vfx.lite:
			Vfx.space_crack(c + Vector3.UP * 0.4, p["main"], 1.8, 4, 0.4, 0.3)
	splash(g, 2.0, aw)


static func end_fx(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	Vfx.line_sparks(c, Vector3.UP, p["hot"], 8 if Vfx.lite else 16, 6.0, 70.0, 0.5)
	QiFx.wave(c - Vector3.UP * 0.6, 3.5, p["main"], 0.4, false, 0.03)
	rocks(ground(c), Vector3.UP, 8, 4.0, 0.8, aw)


# ---------- 火山的网格 ----------

## 火山（熔岩虚影用）：一座锯齿状的锥（14 瓣、6 圈，半径 / 高带抖动，顶上一个往里凹的火山口），平滑法线 —— 虚影的轮廓光靠法线，
## 平滑了才是一整座山的剪影，不是一堆方块。单位：底半径 1、高 1（脚本按 BASE_R / H 缩放）
static func cone_mesh() -> ArrayMesh:
	var key := "rb38_cone"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var seg := 14
	var rings := 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3807
	var pts: Array = []
	for k in rings + 1:
		var u := float(k) / float(rings)
		var row: Array = []
		for i in seg:
			var a := TAU * float(i) / float(seg)
			var rr := lerpf(1.0, 0.24, pow(u, 0.8)) * (1.0 + rng.randf_range(-0.12, 0.12) * (1.0 - u * 0.5))
			var y := u * (1.0 + rng.randf_range(-0.04, 0.04))
			row.append(Vector3(cos(a) * rr, y, sin(a) * rr))
		pts.append(row)
	# 火山口：顶圈往里收、往下凹
	var crater: Array = []
	for i in seg:
		var a := TAU * float(i) / float(seg)
		crater.append(Vector3(cos(a) * 0.13, 0.86, sin(a) * 0.13))
	pts.append(crater)
	for k in pts.size() - 1:
		var r0: Array = pts[k]
		var r1: Array = pts[k + 1]
		for i in seg:
			var j := (i + 1) % seg
			# Godot 正面 = 顺时针（从外面看）：角度从 x 往 z 转，外面看是逆时针 —— 反过来排
			for v: Vector3 in [r0[i], r1[j], r1[i], r0[i], r0[j], r1[j]]:
				st.add_vertex(v)
	st.index()
	st.generate_normals()
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


# ---------- 预热 ----------

## 新着色器 / 新网格各摆一份：熔岩贴花（熔池 / 熔脉 / 预警圈）、熔岩虚影（巨拳 / 火山：深度底 + 颜色两层）、换了配色的火团
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for sh: int in [0, 1, 3]:
		var mi := MeshInstance3D.new()
		mi.mesh = plane()
		mi.material_override = lava_mat(sh, sh == 1, Vector2(2.0, 2.0))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	for k in 2:
		var gm := MeshInstance3D.new()
		gm.mesh = fist_mesh() if k == 0 else cone_mesh()
		gm.material_override = ghost_mat(k == 1)
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gm.scale = Vector3.ONE * 0.3
		out.append(gm)
	for aw: bool in [false, true]:
		var pm := MultiMeshInstance3D.new()
		pm.multimesh = Breath._make_mm(Breath._quad(), 1)
		pm.multimesh.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.3), Vector3.ZERO))
		pm.multimesh.set_instance_custom_data(0, Color(0.3, 0.5, 0.7, 1.0))
		pm.multimesh.visible_instance_count = 1
		pm.material_override = Breath.fire_mat(fire(aw))
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pm.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
		out.append(pm)
	return out


static func _mm(mesh: Mesh, custom: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.3), Vector3.ZERO))
	if custom:
		mm.set_instance_custom_data(0, Color(0.3, 0.5, 1.0, 0.0))
	return mm
