extends RefCounted
## 枯木回春印（2026-12-02，凡阶 · 护；设计 _tasks/inherit/kumu_huichunyin/DESIGN.md §七）的公共画面：配色、方块件（枯藤 / 树根 / 枯枝冠 / 树皮臂铠 /
## 方块花 / 灵木 / 叶片）、准星圈、预警裂纹、藤蔓钻出、回春气浪、开花、灵木长出 / 抽人。本机（kit）和联机（remote_fx / look）共用，全是静态函数。
## 做法照 _tasks/vfx/传承特效手册.md：主体一律「枯褐树皮（深）+ 新绿只在叶子 / 缝 / 尖上发光 + 墨线」（草地上新绿会撞色）；
## 方块件 = dragon_body._prism 拼的 + dragon_half 着色器 / 墨线（化龙预热里编过）换树皮配色；新着色器只有 kh_mark.gdshader（准星 / 预警 / 光幕）。
## 落叶 / 落花用 Vfx.debris 的小方块（方块世界的叶子）。网格 / 材质缓存挂在 Vfx.root 的 meta 上（不放 static var）。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const SH_MARK := preload("res://scripts/inherit/kumu_huichunyin/kh_mark.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")

## 方块件：树皮 lo / hi + 发光（叶 / 缝）+ 金饰位；叶 / 花另配；觉醒 = 春华（桃花粉 + 金绿）
const PAL := {"lo": Color(0.08, 0.05, 0.03), "hi": Color(0.36, 0.24, 0.14), "glow": Color(0.42, 0.82, 0.3), "accent": Color(0.85, 1.0, 0.6),
	"ink": Color(0.05, 0.03, 0.01), "leaf": Color(0.42, 0.82, 0.3), "leaf_lo": Color(0.08, 0.2, 0.05), "hot": Color(0.85, 1.0, 0.6),
	"flower": Color(1.0, 0.92, 0.94), "flower_lo": Color(0.55, 0.3, 0.38), "gold": Color(1.0, 0.86, 0.4), "main": Color(0.42, 0.82, 0.3),
	"canopy_hi": Color(0.5, 0.86, 0.34), "canopy_lo": Color(0.14, 0.32, 0.1)}
const PAL_AW := {"lo": Color(0.1, 0.04, 0.04), "hi": Color(0.42, 0.24, 0.2), "glow": Color(1.0, 0.66, 0.78), "accent": Color(0.85, 0.95, 0.4),
	"ink": Color(0.06, 0.02, 0.02), "leaf": Color(1.0, 0.66, 0.78), "leaf_lo": Color(0.25, 0.1, 0.12), "hot": Color(1.0, 0.95, 0.7),
	"flower": Color(1.0, 0.72, 0.82), "flower_lo": Color(0.5, 0.14, 0.24), "gold": Color(1.0, 0.95, 0.7), "main": Color(1.0, 0.66, 0.78),
	"canopy_hi": Color(1.0, 0.6, 0.75), "canopy_lo": Color(0.55, 0.18, 0.34)}


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func floor_at(x: float, z: float) -> float:
	if not HeroFx.ok():
		return 0.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(x, z))
	return 0.0


static func facing_of(n: Node3D) -> Vector3:
	var p: Node = n
	for i in 7:
		if p == null:
			break
		var v: Variant = p.get("visual")
		if v is Node3D and is_instance_valid(v):
			var f := -(v as Node3D).global_basis.z
			f.y = 0.0
			if f.length_squared() > 1e-5:
				return f.normalized()
		p = p.get_parent()
	if n == null or not is_instance_valid(n):
		return Vector3.FORWARD
	var f2 := -n.global_basis.z
	f2.y = 0.0
	return f2.normalized() if f2.length_squared() > 1e-5 else Vector3.FORWARD


static func _meta(key: String) -> Variant:
	return Vfx.root.get_meta(key) if Vfx.root != null and Vfx.root.has_meta(key) else null


static func _keep(key: String, v: Variant) -> Variant:
	if Vfx.root != null:
		Vfx.root.set_meta(key, v)
	return v


static func _g(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_at(p.x, p.z), p.z)


# ---------- 材质 ----------

## 树皮方块件（dragon_half + 墨线）：kind 0 树皮 · 1 叶 / 芽 · 2 方块花
## line_w <= 0 = 不挂墨线（灵木树冠：1.7 米的大方块，墨线外壳的平顶和真顶面叠在一起会把顶面盖黑）
static func half_mat(aw: bool, kind := 0, line_w := 0.018) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	if line_w > 0.0:
		var line := ShaderMaterial.new()
		line.shader = SH_LINE
		line.set_shader_parameter("width", line_w)
		line.set_shader_parameter("fade", 1.0)
		m.next_pass = line
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_pal(m, aw, kind)
	return m


static func mat_cached(aw: bool, kind := 0) -> ShaderMaterial:
	var key := "kh30_mat_%d_%d" % [1 if aw else 0, kind]
	var m: Variant = _meta(key)
	if m != null:
		return m
	return _keep(key, half_mat(aw, kind, 0.022 if kind == 3 else 0.018))


static func apply_pal(m: ShaderMaterial, aw: bool, kind := 0) -> void:
	if m == null:
		return
	var p := pal(aw)
	match kind:
		1:
			m.set_shader_parameter("col_hi", p["leaf"])
			m.set_shader_parameter("col_lo", p["leaf_lo"])
			m.set_shader_parameter("col_glow", p["hot"])
			m.set_shader_parameter("col_accent", p["gold"])
			m.set_shader_parameter("glow_k", 2.2)
		3:
			# 灵木树冠：大块面，暗面不能压到发黑（扎根镜头往下看，整团树冠是画面里最大的东西）
			m.set_shader_parameter("col_hi", p["canopy_hi"])
			m.set_shader_parameter("col_lo", p["canopy_lo"])
			m.set_shader_parameter("col_glow", p["hot"])
			m.set_shader_parameter("col_accent", p["gold"])
			m.set_shader_parameter("glow_k", 1.6)
		2:
			m.set_shader_parameter("col_hi", p["flower"])
			m.set_shader_parameter("col_lo", p["flower_lo"])
			m.set_shader_parameter("col_glow", p["glow"])
			m.set_shader_parameter("col_accent", p["gold"])
			m.set_shader_parameter("glow_k", 2.4)
		_:
			m.set_shader_parameter("col_hi", p["hi"])
			m.set_shader_parameter("col_lo", p["lo"])
			m.set_shader_parameter("col_glow", p["glow"])
			m.set_shader_parameter("col_accent", p["accent"])
			m.set_shader_parameter("glow_k", 2.6)
	var line := m.next_pass as ShaderMaterial
	if line != null:
		line.set_shader_parameter("line_color", p["ink"])


static func set_fade(m: ShaderMaterial, v: float) -> void:
	if m == null:
		return
	m.set_shader_parameter("fade", v)
	var line := m.next_pass as ShaderMaterial
	if line != null:
		line.set_shader_parameter("fade", v)


static func node(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ---------- 方块件网格 ----------

## 枯藤一丛（单位：2.5 米高）：三股方块藤绕着往上卷，尖端新绿发光
static func vine_mesh() -> ArrayMesh:
	var m: Variant = _meta("kh30_vine")
	if m != null:
		return m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a0 := TAU * float(k) / 3.0
		var prev := Vector3(cos(a0) * 0.25, 0.0, sin(a0) * 0.25)
		var n := 6
		for i in range(1, n + 1):
			var u := float(i) / float(n)
			var a := a0 + u * 2.4
			var r := 0.25 + 0.35 * sin(u * PI) * (1.0 - u * 0.4)
			var p := Vector3(cos(a) * r, u * 2.5, sin(a) * r)
			var w0 := 0.2 * (1.0 - float(i - 1) / float(n)) + 0.04
			var w1 := 0.2 * (1.0 - u) + 0.03
			DragonBody._prism(st, prev, p, w0, w1, w0, w1, Vector3.UP if absf((p - prev).normalized().y) < 0.9 else Vector3.RIGHT,
					Vector2(0.15 + 0.3 * u, 0.3 + 0.4 * u), Vector2(0.0, 1.0 if i == n else 0.15 * u), 0.0)
			prev = p
	return _keep("kh30_vine", st.commit())


## 树根一圈（单位：半径 1，贴地）：八条根须往外扎、起伏、尖端细
static func roots_mesh() -> ArrayMesh:
	var m: Variant = _meta("kh30_roots")
	if m != null:
		return m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 8:
		var a := TAU * float(k) / 8.0 + 0.2 * sin(float(k) * 2.3)
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-d.z, 0.0, d.x)
		var p0 := d * 0.15 + Vector3.UP * 0.12
		var p1 := d * 0.5 + side * 0.08 * sin(float(k)) + Vector3.UP * 0.16
		var p2 := d * 0.8 - side * 0.06 + Vector3.UP * 0.05
		var p3 := d * 1.0 + Vector3.DOWN * 0.04
		DragonBody._prism(st, p0, p1, 0.16, 0.11, 0.14, 0.1, Vector3.UP, Vector2(0.2, 0.45), Vector2(0.0, 0.1), 0.0)
		DragonBody._prism(st, p1, p2, 0.11, 0.07, 0.1, 0.06, Vector3.UP, Vector2(0.45, 0.35), Vector2(0.1, 0.25), 0.0)
		DragonBody._prism(st, p2, p3, 0.07, 0.02, 0.06, 0.02, Vector3.UP, Vector2(0.35, 0.3), Vector2(0.25, 0.9), 0.0)
	return _keep("kh30_roots", st.commit())


## 枯枝冠（单位：0.9 米高，根在原点往 +Y）：两根主枝分叉成鹿角，枝头留三个叶位（返回 [网格, 叶位]）
static func crown_mesh() -> Array:
	var m: Variant = _meta("kh30_crown")
	if m != null:
		return m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := Vector3(0, 0, 1)
	var segs: Array = [
		[Vector3(-0.05, 0, 0), Vector3(-0.22, 0.45, 0.02), 0.09, 0.06],
		[Vector3(-0.22, 0.45, 0.02), Vector3(-0.36, 0.88, 0.0), 0.06, 0.03],
		[Vector3(-0.22, 0.45, 0.02), Vector3(-0.05, 0.75, 0.04), 0.05, 0.025],
		[Vector3(0.05, 0, 0), Vector3(0.24, 0.42, 0.0), 0.09, 0.06],
		[Vector3(0.24, 0.42, 0.0), Vector3(0.38, 0.9, -0.02), 0.06, 0.03],
		[Vector3(0.24, 0.42, 0.0), Vector3(0.48, 0.6, 0.03), 0.045, 0.02],
	]
	for sg: Array in segs:
		DragonBody._prism(st, sg[0], sg[1], sg[2], sg[3], sg[2], sg[3], h, Vector2(0.1, 0.5), Vector2(0.0, 0.05), 0.0)
	var out := [st.commit(), [Vector3(-0.36, 0.9, 0.0), Vector3(0.38, 0.92, -0.02), Vector3(0.48, 0.62, 0.03), Vector3(-0.05, 0.77, 0.04)]]
	return _keep("kh30_crown", out)


## 一片叶（单位：0.25 米长，根在原点往 +Y，平躺在 XY）：方截面的菱形叶，叶缘发光
static func leaf_mesh() -> ArrayMesh:
	var m: Variant = _meta("kh30_leaf")
	if m != null:
		return m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	DragonBody._prism(st, Vector3(0, 0, 0), Vector3(0, 0.45, 0), 0.06, 0.5, 0.05, 0.08, Vector3(0, 0, 1), Vector2(0.3, 0.8), Vector2(0.2, 0.7), 0.0)
	DragonBody._prism(st, Vector3(0, 0.45, 0), Vector3(0, 1.0, 0), 0.5, 0.0, 0.08, 0.02, Vector3(0, 0, 1), Vector2(0.8, 0.9), Vector2(0.7, 1.0), 0.0)
	return _keep("kh30_leaf", st.commit())


## 树皮臂铠（单位：前臂长 1，沿 +Y）：一截方块树皮，缝里透光
static func bark_mesh() -> ArrayMesh:
	var m: Variant = _meta("kh30_bark")
	if m != null:
		return m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	DragonBody._prism(st, Vector3(0, 0.0, 0), Vector3(0, 0.46, 0), 1.0, 0.92, 1.0, 0.92, Vector3(0, 0, 1), Vector2(0.2, 0.45), Vector2(0.0, 0.0), 0.0)
	DragonBody._prism(st, Vector3(0, 0.46, 0), Vector3(0, 0.54, 0), 0.86, 0.86, 0.86, 0.86, Vector3(0.7, 0, 0.7), Vector2(0.4, 0.4), Vector2(0.9, 0.9), 0.0)
	DragonBody._prism(st, Vector3(0, 0.54, 0), Vector3(0, 1.0, 0), 0.92, 0.8, 0.92, 0.8, Vector3(0, 0, 1), Vector2(0.3, 0.5), Vector2(0.0, 0.0), 0.0)
	return _keep("kh30_bark", st.commit())


## 方块花（单位：直径 1，平躺在 XZ、花心朝 +Y）：五片方瓣（粉白、瓣尖发光）+ 金芯
static func flower_mesh() -> ArrayMesh:
	var m: Variant = _meta("kh30_flower")
	if m != null:
		return m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := TAU * float(k) / 5.0
		var d := Vector3(cos(a), 0.18, sin(a)).normalized()
		DragonBody._prism(st, d * 0.08, d * 0.5, 0.18, 0.3, 0.06, 0.05, Vector3.UP, Vector2(0.4, 0.95), Vector2(0.0, 0.5), 0.0)
	DragonBody._prism(st, Vector3(0, -0.05, 0), Vector3(0, 0.12, 0), 0.22, 0.18, 0.22, 0.18, Vector3(0, 0, 1), Vector2(0.8, 0.9), Vector2(0.4, 0.6), 1.0)
	return _keep("kh30_flower", st.commit())


## 灵木（单位：8 米高）：粗树干 + 三根大枝 + 五团方块树冠（返回 [树干网格, 树冠网格, 花位]）
static func tree_mesh() -> Array:
	var m: Variant = _meta("kh30_tree")
	if m != null:
		return m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := Vector3(0, 0, 1)
	DragonBody._prism(st, Vector3(0, -0.3, 0), Vector3(0.1, 3.6, 0), 1.3, 0.85, 1.3, 0.85, h, Vector2(0.1, 0.45), Vector2(0.0, 0.05), 0.0)
	DragonBody._prism(st, Vector3(0.1, 3.6, 0), Vector3(-0.2, 5.6, 0.1), 0.85, 0.55, 0.85, 0.55, h, Vector2(0.4, 0.55), Vector2(0.05, 0.1), 0.0)
	var arms: Array = [[Vector3(0.1, 3.2, 0), Vector3(2.4, 5.0, 0.4)], [Vector3(0.0, 3.8, 0), Vector3(-2.3, 5.4, -0.3)], [Vector3(-0.1, 4.6, 0), Vector3(0.6, 6.4, -1.8)]]
	for ar: Array in arms:
		DragonBody._prism(st, ar[0], ar[1], 0.45, 0.22, 0.45, 0.22, h, Vector2(0.3, 0.5), Vector2(0.05, 0.2), 0.0)
	var trunk := st.commit()
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blobs: Array = [Vector3(2.5, 5.6, 0.4), Vector3(-2.4, 6.0, -0.3), Vector3(0.7, 7.0, -1.9), Vector3(-0.2, 7.2, 0.3), Vector3(0.9, 6.4, 1.2)]
	var flowers: Array = []
	for b: Vector3 in blobs:
		for k in 3:
			var o := Vector3(sin(float(k) * 2.1 + b.x), 0.3 * float(k) - 0.3, cos(float(k) * 1.7 + b.z)) * 0.55
			var c := b + o
			var hint := Vector3(0.6, 0, 0.8).normalized() if k % 2 == 0 else Vector3(0, 0, 1)
			DragonBody._prism(st2, c - Vector3(0, 0.75, 0), c + Vector3(0, 0.75, 0), 1.7, 1.5, 1.7, 1.5, hint, Vector2(0.25, 0.75), Vector2(0.05, 0.45), 0.0)
			# _prism 只有侧面：上下各补一个很扁的「尖顶」当盖子（不然从上往下看是一个个空盒子）
			DragonBody._prism(st2, c + Vector3(0, 0.75, 0), c + Vector3(0, 0.8, 0), 1.5, 0.0, 1.5, 0.0, hint, Vector2(0.8, 0.95), Vector2(0.45, 0.6), 0.0)
			DragonBody._prism(st2, c - Vector3(0, 0.75, 0), c - Vector3(0, 0.8, 0), 1.7, 0.0, 1.7, 0.0, hint, Vector2(0.25, 0.2), Vector2(0.05, 0.0), 0.0)
			flowers.append(c + Vector3(0, 0.8, 0) + o * 0.6)
	var out := [trunk, st2.commit(), flowers]
	return _keep("kh30_tree", out)


# ---------- 准星 / 预警（kh_mark.gdshader）----------

static func _plane() -> PlaneMesh:
	var q: Variant = _meta("kh30_plane")
	if q != null:
		return q
	var p := PlaneMesh.new()
	p.size = Vector2.ONE
	return _keep("kh30_plane", p)


static func _tube() -> CylinderMesh:
	var q: Variant = _meta("kh30_tube")
	if q != null:
		return q
	var c := CylinderMesh.new()
	c.top_radius = 1.0
	c.bottom_radius = 1.0
	c.height = 1.0
	c.cap_top = false
	c.cap_bottom = false
	c.radial_segments = 32
	c.rings = 1
	return _keep("kh30_tube", c)


static func mark_mat(mode: int, aw: bool) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_MARK
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("col_ink", p["ink"])
	m.set_shader_parameter("col_bark", p["hi"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_hot", p["hot"])
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("spin", 0.0)
	m.set_shader_parameter("blink", 0.0)
	m.render_priority = 1
	return m


static func mark_node(mode: int, aw: bool, r: float, h := 0.6) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _tube() if mode == 2 else _plane()
	mi.material_override = mark_mat(mode, aw)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = r + 1.0
	mi.scale = Vector3(r, h, r) if mode == 2 else Vector3(r * 2.0, 1.0, r * 2.0)
	return mi


## 贴地预警圈：dur 秒里从圆心涨满 + 黑色放射裂纹（地面先裂开），到点淡掉
static func warn(g: Vector3, r: float, dur: float, aw: bool, crack := true) -> MeshInstance3D:
	if not ok():
		return null
	var mi := mark_node(1, aw, r)
	Vfx.root.add_child(mi)
	mi.global_position = g + Vector3.UP * 0.08
	var m := mi.material_override as ShaderMaterial
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(m, "shader_parameter/progress", 1.0, dur)
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("blink", 0.5 + 0.5 * sin(x * 30.0)), 0.0, dur, dur)
	tw.chain().tween_property(m, "shader_parameter/alpha", 0.0, 0.15)
	tw.chain().tween_callback(mi.queue_free)
	if crack:
		Vfx.ground_break(g, 0.35 * r / 2.4, dur + 0.6)
	return mi


# ---------- 招式画面 ----------

## 一丛枯藤从 g 钻出来：卷着长到 2.5 米（0.18 秒）再缩回去；碎土方块 + 尘 + 小波动
## hy：竖直再拉长几倍（对面浮在空中时藤蔓长到够得着他，2026-12-02 PvP 实测）
static func vine(g: Vector3, aw: bool, k := 1.0, hy := 1.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	var mi := node(vine_mesh(), mat_cached(aw, 0))
	Vfx.root.add_child(mi)
	mi.global_position = g
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(k * 1.2, 0.05, k * 1.2)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(k * 1.2, k * 1.25 * maxf(hy, 1.0), k * 1.2), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mi, "rotation:y", mi.rotation.y + 1.2, 0.3)
	tw.tween_interval(0.35)
	tw.tween_property(mi, "scale", Vector3(k * 0.7, 0.02, k * 0.7), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	Vfx.debris(g + Vector3.UP * 0.3, Vector3.UP, [p["hi"], p["lo"], Color(0.35, 0.27, 0.2)], 8 if not Vfx.lite else 5, 5.0, 0.9)
	Vfx.dust(g + Vector3.UP * 0.1, 5, 3.0, 0.8)
	Vfx.space_ring(g + Vector3.UP * 1.0, 1.2 * k, p["glow"], 0.3, 0.04)
	Sfx.play("elem_wood_grow", -9.0, 1.12)


## 树根扎下去：一圈根须贴地往外长（0.2 秒），停 hold 秒（0 = 马上缩回）；返回节点（扎根中挂着）
static func roots(g: Vector3, r: float, aw: bool, hold := 0.0) -> MeshInstance3D:
	if not ok():
		return null
	var mi := node(roots_mesh(), mat_cached(aw, 0))
	Vfx.root.add_child(mi)
	mi.global_position = g + Vector3.UP * 0.02
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(0.1, 1.0, 0.1)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(r, 1.3, r), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if hold > 0.0:
		tw.tween_interval(hold)
		tw.tween_property(mi, "scale", Vector3(0.05, 0.5, 0.05), 0.3).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)
	return mi


## 扎根的那一下：树根炸开 + 浅坑的画面 + 碎土 + 平躺气浪
static func plant(g: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	roots(g, 2.0, aw, 0.4)
	Vfx.debris(g + Vector3.UP * 0.2, Vector3.UP, [p["hi"], p["lo"], Color(0.35, 0.27, 0.2)], 10 if not Vfx.lite else 6, 6.0, 1.0)
	Vfx.dust(g + Vector3.UP * 0.1, 8, 4.0, 1.0)
	QiFx.wave(g, 3.5, p["glow"], 0.4, false, 0.04)
	Sfx.play("inh_kumu_huichunyin_sig", -1.0)
	Sfx.play("thud", -6.0, 0.8)


## 回春：一圈新绿的平躺气浪往外推 + 身上冒一圈上升的光叶（≥ 0.2 米的方块叶，不是光点）
static func heal_ring(c: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var g := _g(c)
	var gg := g if c.y - g.y < 3.0 else c - Vector3.UP
	QiFx.wave(gg, r * 1.2, p["glow"], 0.5, false, 0.05)
	Vfx.shockwave(gg + Vector3.UP * 0.3, Vector3.UP, p["glow"], r * 0.45)
	rising_leaves(c, aw, 8 if not Vfx.lite else 5)
	Sfx.play("elem_petal_cast", -8.0, 1.09)


## 一圈往上飘的方块叶（回血的样子）
static func rising_leaves(c: Vector3, aw: bool, n := 6) -> void:
	if not ok():
		return
	var mat := mat_cached(aw, 1)
	for i in n:
		var a := TAU * float(i) / float(n) + randf_range(-0.2, 0.2)
		var at := c + Vector3(cos(a) * 0.8, randf_range(-0.6, 0.2), sin(a) * 0.8)
		var mi := node(leaf_mesh(), mat)
		Vfx.root.add_child(mi)
		mi.global_position = at
		mi.rotation = Vector3(randf_range(-0.5, 0.5), a, randf_range(-0.4, 0.4))
		mi.scale = Vector3.ONE * 0.26
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "global_position", at + Vector3(cos(a) * 0.4, randf_range(1.4, 2.2), sin(a) * 0.4), 0.9).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "rotation:y", a + 3.0, 0.9)
		tw.chain().tween_property(mi, "scale", Vector3.ONE * 0.01, 0.2)
		tw.chain().tween_callback(mi.queue_free)


## 开花：一圈花苞 0.4 秒（读招）→ 一起炸开成花（方块花 0.5 米）+ 平躺气浪 + 立着的波动 + 花瓣碎块
static func buds(g: Vector3, r: float, aw: bool, dur := 0.4) -> void:
	if not ok():
		return
	var n := 8 if Vfx.lite else 12
	var mat := mat_cached(aw, 2)
	for i in n:
		var a := TAU * float(i) / float(n)
		var at := g + Vector3(cos(a) * r * 0.75, 0.15, sin(a) * r * 0.75)
		var mi := node(flower_mesh(), mat)
		Vfx.root.add_child(mi)
		mi.global_position = at
		mi.scale = Vector3.ONE * 0.05
		var tw := mi.create_tween()
		tw.tween_property(mi, "scale", Vector3(0.4, 0.7, 0.4), dur * 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(dur * 0.2)
		tw.tween_property(mi, "scale", Vector3.ONE * 0.92, 0.08)
		tw.tween_interval(0.45)
		tw.tween_property(mi, "scale", Vector3.ONE * 0.01, 0.25).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)
	warn(g, r, dur, aw, false)


static func bloom(g: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	QiFx.wave(g, r * 1.2, p["flower"], 0.5, false, 0.05)
	CgFx.ring_warp(g + Vector3.UP * 0.8, Vector3.UP, r * 0.9, p["glow"], 0.4, 0.05)
	Vfx.debris(g + Vector3.UP * 0.6, Vector3.UP, [p["flower"], p["glow"], p["gold"]], 14 if not Vfx.lite else 8, 7.0, 0.9)
	rising_leaves(g + Vector3.UP * 0.8, aw, 6)
	Sfx.play("fist_boom", -8.0, 1.3)
	Sfx.play("elem_petal_cast", -9.0, 1.18)


## 灵木：身后长出一棵 8 米的方块大树（0.5 秒），dur 秒后缩回去。返回根节点（kit 抽人时从它甩枝）
static func tree(g: Vector3, fwd: Vector3, aw: bool, dur: float, bloom_on := false) -> Node3D:
	if not ok():
		return null
	var tm: Array = tree_mesh()
	var root := Node3D.new()
	root.name = "KhTree"
	Vfx.root.add_child(root)
	# 侧前方（手册第八条：跟随镜头在人身后上方，身后 / 正侧的大树冠会糊满屏挡住人 —— 放在人侧前方 4.5 米、略小一号）
	var side := fwd.cross(Vector3.UP).normalized()
	root.global_position = g + fwd * 2.0 + side * 4.5
	root.rotation.y = atan2(-fwd.x, -fwd.z)
	var trunk := node(tm[0], mat_cached(aw, 0))
	root.add_child(trunk)
	var crown := node(tm[1], mat_cached(aw, 3))
	root.add_child(crown)
	if bloom_on:
		var fm := mat_cached(true, 2)
		for fp: Vector3 in tm[2]:
			var fl := node(flower_mesh(), fm)
			crown.add_child(fl)
			fl.position = fp
			fl.scale = Vector3.ONE * 0.9
	root.scale = Vector3(0.5, 0.05, 0.5)
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE * 0.85, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(dur - 0.8, 0.1))
	tw.tween_property(root, "scale", Vector3(0.7, 0.02, 0.7), 0.3).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)
	plant(_g(root.global_position), aw)
	Sfx.play("quake", -8.0, 1.2)
	return root


## 灵木抽人：一根方块枝从树上甩到 to（0.15 秒）+ 斩线 + 碎叶
static func whip(from: Vector3, to: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var d := to - from
	var l := d.length()
	if l < 0.3:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	DragonBody._prism(st, Vector3.ZERO, Vector3(0, 0, -l), 0.35, 0.12, 0.35, 0.12, Vector3.UP, Vector2(0.2, 0.5), Vector2(0.0, 0.8), 0.0)
	var mi := node(st.commit(), mat_cached(aw, 0))
	Vfx.root.add_child(mi)
	mi.global_position = from
	mi.look_at(to, Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.RIGHT)
	mi.scale = Vector3(1, 1, 0.1)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.12)
	tw.tween_property(mi, "scale", Vector3(0.6, 0.6, 0.05), 0.2).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	Vfx._stroke(to - d.normalized().cross(Vector3.UP) * 1.2, to + d.normalized().cross(Vector3.UP) * 1.2, p["ink"], 0.4, 0.05, 0.15)
	Vfx._stroke(to - d.normalized().cross(Vector3.UP) * 1.2, to + d.normalized().cross(Vector3.UP) * 1.2, p["glow"], 0.18, 0.05, 0.15)
	Vfx.debris(to, d.normalized(), [p["leaf"], p["hi"]], 6, 5.0, 0.7)
	Sfx.play("elem_wood_grow", -6.0, 0.97)


## 落叶 / 落花（常驻外形、扎根、花雨）：几片小方块往下飘
static func leaves(pos: Vector3, aw: bool, n := 2, spd := 1.5) -> void:
	if not ok():
		return
	var p := pal(aw)
	Vfx.debris(pos, Vector3.UP * 0.3, [p["leaf"], p["flower"] if aw else p["leaf_lo"], p["glow"]], n, spd, 0.55)


## 吃下 / 觉醒开场：脚下一圈新绿（觉醒：花瓣）气浪 + 枯枝冠抽芽的光叶
static func eat_burst(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	heal_ring(c, 3.5, aw)
	if aw:
		var g := _g(c)
		Vfx.debris(c + Vector3.UP * 0.6, Vector3.UP, [pal(true)["flower"], pal(true)["gold"], pal(true)["glow"]], 16, 7.0, 0.8)
		QiFx.wave(g if c.y - g.y < 3.0 else c, 5.0, pal(true)["flower"], 0.5, false, 0.045)


# ---------- 漫画冲击帧（觉醒 R 终结，只本机）----------

static func manga(center_world: Vector3, dur := 0.18) -> void:
	if not ok() or DisplayServer.get_name() == "headless":
		return
	var vp := Vfx.root.get_viewport()
	var cam := vp.get_camera_3d()
	var vs := vp.get_visible_rect().size
	var layer := CanvasLayer.new()
	layer.layer = 30
	Vfx.root.add_child(layer)
	var m := ShaderMaterial.new()
	m.shader = MANGA
	m.set_shader_parameter("k", 1.0)
	m.set_shader_parameter("invert", 1.0)
	m.set_shader_parameter("lines", 1.0)
	m.set_shader_parameter("seed", randf() * 50.0)
	m.set_shader_parameter("aspect", vs.x / maxf(vs.y, 1.0))
	m.set_shader_parameter("bars", 0.0)
	m.set_shader_parameter("dim", 0.0)
	m.set_shader_parameter("sil", 0.0)
	var cp := Vector2(0.5, 0.55)
	if cam != null and not cam.is_position_behind(center_world):
		cp = (cam.unproject_position(center_world) / vs).clamp(Vector2(0.15, 0.15), Vector2(0.85, 0.85))
	m.set_shader_parameter("center", cp)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = m
	layer.add_child(rect)
	var tw := layer.create_tween()
	tw.tween_interval(dur)
	tw.tween_property(m, "shader_parameter/k", 0.0, 0.08)
	tw.tween_callback(layer.queue_free)


# ---------- 预热 ----------

static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for aw: bool in [false, true]:
		for kind in 4:
			out.append(node(leaf_mesh() if kind == 1 else (flower_mesh() if kind == 2 else vine_mesh()), mat_cached(aw, kind)))
	for mode in 3:
		out.append(mark_node(mode, false, 1.0))
	return out
