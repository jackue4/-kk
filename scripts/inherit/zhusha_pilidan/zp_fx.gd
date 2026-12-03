extends RefCounted
## 朱砂霹雳弹（2026-12-02，凡阶 · 宝；设计 _tasks/inherit/zhusha_pilidan/DESIGN.md §六）的公共画面：配色、雷珠 / 地雷的方块件、爆炸、电弧、预警圈。
## 本机（kit_zhusha_pilidan.gd）和联机（remote_fx / look）共用，全是静态函数。做法照 _tasks/vfx/传承特效手册.md：
##   · 雷珠 / 地雷 = dragon_body._prism 拼的八面珠 + dragon_half 着色器 + dragon_half_outline 墨线（化龙预热里编过），只换配色：
##     深褐红本体 + 一道金箍 + 发光的引信头（觉醒：深紫 + 品红紫光）。
##   · 爆炸 = 化龙的离散火团（dragon_breath.gd 画面驱动模式，dragon_fire / dragon_scorch 着色器）换朱砂配色：白芯一团火往外炸 + 外圈墨烟团往上翻 +
##     几道电弧往外劈（霹雳）+ 气浪 + 焦痕；大档再加立着的空间波动、石环；劫档（觉醒 R）再加天雷、裂缝、漫画冲击帧。
##   · 倒计时圈 / 预警圈 / 引信火星 = zp_ring.gdshader（本文件夹唯一新着色器，不读屏幕、不采噪声）。
## 网格 / 材质缓存挂在 Vfx.root 的 meta 上（不放 static var）。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const Breath := preload("res://scripts/heroes/dragon_breath.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const SH_RING := preload("res://scripts/inherit/zhusha_pilidan/zp_ring.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")

## 方块件四色（dragon_half 的 hi / lo / glow / accent + 墨线）+ 火团四色（dragon_fire 的 core / edge / body / dark）+ 电弧 / 圈
## 平时 = 朱砂：深褐红本体、朱红光、金箍；觉醒 = 紫霄雷：深紫本体、品红紫光、白紫电弧
const PAL := {"hi": Color(0.95, 0.3, 0.12), "lo": Color(0.2, 0.02, 0.015), "glow": Color(1.0, 0.5, 0.14), "accent": Color(1.0, 0.78, 0.34),
	"line": Color(0.07, 0.0, 0.0),
	"core": Color(1.0, 0.95, 0.8), "edge": Color(1.0, 0.6, 0.18), "body": Color(0.9, 0.15, 0.06), "dark": Color(0.17, 0.025, 0.02),
	"zap": Color(1.0, 0.86, 0.58), "ring": Color(0.95, 0.22, 0.08), "hot": Color(1.0, 0.88, 0.55), "ink": Color(0.09, 0.0, 0.0),
	"main": Color(0.92, 0.22, 0.08)}
const PAL_AW := {"hi": Color(0.72, 0.38, 0.95), "lo": Color(0.12, 0.02, 0.2), "glow": Color(0.92, 0.46, 1.0), "accent": Color(1.0, 0.86, 0.97),
	"line": Color(0.06, 0.0, 0.1),
	"core": Color(1.0, 0.96, 1.0), "edge": Color(1.0, 0.52, 0.92), "body": Color(0.72, 0.1, 0.52), "dark": Color(0.13, 0.02, 0.18),
	"zap": Color(0.84, 0.68, 1.0), "ring": Color(0.82, 0.3, 1.0), "hot": Color(1.0, 0.86, 1.0), "ink": Color(0.07, 0.0, 0.1),
	"main": Color(0.82, 0.36, 1.0)}
const ROCK: Array = [Color(0.42, 0.34, 0.3), Color(0.3, 0.25, 0.24), Color(0.55, 0.45, 0.38), Color(0.24, 0.2, 0.2)]
## 墨烟团（火团外圈慢慢往上翻的那一层）：同一个龙焰着色器，换成墨色系 —— 白格子地上靠它读出一团（火团自己的冷焰是粉色，压不住）
const SMOKE := {"core": Color(0.5, 0.36, 0.3), "edge": Color(0.34, 0.2, 0.16), "body": Color(0.16, 0.08, 0.06), "dark": Color(0.04, 0.015, 0.01)}
const SMOKE_AW := {"core": Color(0.46, 0.34, 0.52), "edge": Color(0.3, 0.18, 0.36), "body": Color(0.14, 0.07, 0.18), "dark": Color(0.04, 0.01, 0.06)}

## 爆炸三档：0 小（朱砂弹 / 地雷）· 1 大（霹雳掌 / 霹雳冲天落地 / 擒拿）· 2 劫（觉醒 R 自爆）
const T_SMALL := 0
const T_BIG := 1
const T_JIE := 2


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


## 地面在哪：镜头架的 floor_fn（同 dragon_breath._floor）；没有就按 y = 0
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


## 人面朝哪（VoxelHero 外面那层 visual 才只管偏航；同 fz_fx.facing_of）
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


# ---------- 方块件（雷珠 / 地雷）----------

## kind：0 雷珠（八面珠 + 金箍 + 引信）· 1 地雷（再长八根发光的短刺）。单位大小（直径 1）
static func pellet_mesh(kind := 0) -> ArrayMesh:
	var key := "zp36_mesh_%d" % kind
	if Vfx.root != null and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var hint := Vector3(0, 0, 1) if k == 0 else Vector3(0.7071, 0, 0.7071)
		# 下半深、上半亮一点（顶上受光），中腰一点点光
		DragonBody._prism(st, Vector3(0, -0.5, 0), Vector3(0, 0, 0), 0.4, 0.95, 0.4, 0.95, hint, Vector2(0.05, 0.5), Vector2(0.0, 0.1), 0.0)
		DragonBody._prism(st, Vector3(0, 0, 0), Vector3(0, 0.5, 0), 0.95, 0.4, 0.95, 0.4, hint, Vector2(0.5, 0.92), Vector2(0.1, 0.0), 0.0)
		# 金箍（两片错开 45 度 = 一圈八角箍）
		DragonBody._prism(st, Vector3(0, -0.075, 0), Vector3(0, 0.075, 0), 1.02, 1.02, 1.02, 1.02, hint, Vector2(0.85, 0.85), Vector2(0.3, 0.3), 1.0)
	# 引信：顶上斜出一截，头发光
	DragonBody._prism(st, Vector3(0, 0.4, 0), Vector3(0.06, 0.78, 0.0), 0.13, 0.08, 0.13, 0.08, Vector3(0, 0, 1), Vector2(0.25, 0.5), Vector2(0.15, 1.0), 0.0)
	if kind == 1:
		# 地雷的刺：四根平着（斜 45 度）+ 上下各两根，尖端发光
		var dirs: Array[Vector3] = [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1),
			Vector3(1, 1.1, 0), Vector3(-1, 1.1, 0), Vector3(0, -1.1, 1), Vector3(0, -1.1, -1)]
		for d0: Vector3 in dirs:
			var d := d0.normalized()
			var h := Vector3.UP if absf(d.y) < 0.6 else Vector3.FORWARD
			DragonBody._prism(st, d * 0.36, d * 0.86, 0.2, 0.0, 0.2, 0.0, h, Vector2(0.3, 0.75), Vector2(0.0, 0.95), 0.0)
	var m := st.commit()
	if Vfx.root != null:
		Vfx.root.set_meta(key, m)
	return m


## 雷珠材质（dragon_half + 墨线）：不共用（各自要换配色 / 渐隐 / 鼓亮）
static func half_mat(aw: bool, line_w := 0.016) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var line := ShaderMaterial.new()
	line.shader = SH_LINE
	line.set_shader_parameter("width", line_w)
	line.set_shader_parameter("fade", 1.0)
	m.next_pass = line
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_pal(m, aw)
	return m


## 同一种配色的雷珠材质共用一份（飞出去的弹 / 地雷用；外形自己建一份）
static func half_mat_cached(aw: bool) -> ShaderMaterial:
	var key := "zp36_hmat_%d" % (1 if aw else 0)
	if Vfx.root != null and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var m := half_mat(aw)
	if Vfx.root != null:
		Vfx.root.set_meta(key, m)
	return m


static func apply_pal(m: ShaderMaterial, aw: bool) -> void:
	if m == null:
		return
	var p := pal(aw)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", 4.2 if aw else 3.6)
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


## 一颗雷珠 / 地雷（挂 Vfx.root；调用方摆位置 / 大小）
static func pellet_node(kind: int, aw: bool, size: float, mat: ShaderMaterial = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = pellet_mesh(kind)
	mi.material_override = mat if mat != null else half_mat_cached(aw)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * size
	return mi


# ---------- 圈 / 火星（zp_ring.gdshader）----------

static func _quad() -> QuadMesh:
	var key := "zp36_quad"
	if Vfx.root != null and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	if Vfx.root != null:
		Vfx.root.set_meta(key, q)
	return q


static func _plane() -> PlaneMesh:
	var key := "zp36_plane"
	if Vfx.root != null and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	if Vfx.root != null:
		Vfx.root.set_meta(key, q)
	return q


## mode 0 圈 · 1 火星点；billboard = 朝镜头（否则平躺）
static func ring_mat(aw: bool, billboard: bool, mode := 0) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_RING
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("billboard", billboard)
	m.set_shader_parameter("col_core", p["hot"] if mode == 0 else p["core"])
	m.set_shader_parameter("col_body", p["ring"] if mode == 0 else p["edge"])
	m.set_shader_parameter("col_ink", p["ink"])
	m.set_shader_parameter("width", 0.18 if billboard else 0.07)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("fill", 0.1 if billboard else 0.14)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("blink", 0.0)
	m.render_priority = 2 if billboard else 1
	return m


## 一个圈 / 火星节点（半径 r 米；平躺的用 PlaneMesh）。parent 缺省挂 Vfx.root
static func ring_node(aw: bool, billboard: bool, mode: int, r: float, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad() if billboard else _plane()
	mi.material_override = ring_mat(aw, billboard, mode)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = r + 1.0
	var host: Node = parent if parent != null else Vfx.root
	host.add_child(mi)
	if billboard:
		mi.scale = Vector3.ONE * r * 2.0
	else:
		mi.scale = Vector3(r * 2.0, 1.0, r * 2.0)
	return mi


## 贴地的预警圈（落点 / 自爆范围，半径 = 判定半径）：dur 秒里引信那一圈从满烧到空，到点自己淡掉。返回节点（调用方可以提前删）
static func warn_ring(g: Vector3, r: float, dur: float, aw: bool) -> MeshInstance3D:
	if not ok():
		return null
	var mi := ring_node(aw, false, 0, r)
	mi.global_position = g + Vector3.UP * 0.07
	var m := mi.material_override as ShaderMaterial
	mi.scale = Vector3(r * 1.6, 1.0, r * 1.6)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r * 2.0, 1.0, r * 2.0), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/progress", 1.0, dur)
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("blink", 0.5 + 0.5 * sin(x * 40.0)), 0.0, dur, dur)
	tw.chain().tween_property(m, "shader_parameter/alpha", 0.0, 0.18)
	tw.chain().tween_callback(mi.queue_free)
	return mi


# ---------- 火团（化龙的龙焰节点，画面驱动模式）----------

## 火团四色（dragon_breath 认 core / edge / body / dark）
static func fire_pal(aw: bool) -> Dictionary:
	var p := pal(aw)
	return {"core": p["core"], "edge": p["edge"], "body": p["body"], "dark": p["dark"]}


## 起一个龙焰节点：tick(节点, dt, t) -> bool 每帧调（返回 false 就不再调），烧完自己释放
static func driver(aw: bool, tick: Callable, smoke := false) -> Node3D:
	var nd: Node3D = Breath.new()
	nd.set("pal", (SMOKE_AW if aw else SMOKE) if smoke else fire_pal(aw))
	nd.set("aw", aw)
	nd.set("tick_fn", tick)
	nd.set("cap", 64)
	nd.set("scorch_cap", 8)
	Vfx.root.add_child(nd)
	return nd


## 飞着的弹身后的一串小火团 + 火星（wr = 弹的 weakref；它不飞了就收手）
static func trail(wr: WeakRef, aw: bool, big := false) -> void:
	if not ok():
		return
	var acc := [0.0]
	driver(aw, func(nd: Node3D, dt: float, _t: float) -> bool:
		var b: Variant = wr.get_ref()
		if b == null or not is_instance_valid(b) or not bool((b as Node).call("flying")):
			return false
		acc[0] += dt
		var gap := 0.045 if Vfx.lite else 0.028
		while acc[0] >= gap:
			acc[0] -= gap
			var p := (b as Node3D).global_position
			var v := Vector3(randf_range(-0.6, 0.6), randf_range(0.4, 1.2), randf_range(-0.6, 0.6))
			var s := 1.6 if big else 1.0
			nd.call("puff", p, v, randf_range(0.26, 0.36), 0.16 * s, 0.5 * s, randf_range(0.55, 0.85), 1.2, 2.0, 1.2)
		return true)


# ---------- 爆炸 ----------

## pos 爆心、r 判定半径（画面按它铺）、tier 档、aw 觉醒配色。只管画（判定 / 场景破坏在 kit），本机和远端同一个
static func boom(pos: Vector3, r: float, tier: int, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var k := r / 2.4
	var kk := clampf(k, 0.85, 2.8)
	var fy := floor_at(pos.x, pos.z)
	var near_floor := pos.y - fy < r * 0.9 + 0.6
	var g := Vector3(pos.x, fy, pos.z)
	var nfire := [10, 18, 34][tier] as int
	var nsmoke := [6, 10, 18][tier] as int
	if Vfx.lite:
		nfire = nfire * 2 / 3
		nsmoke = nsmoke * 2 / 3
	var spd := r * 2.5
	var t_scale := 1.0 + 0.22 * float(tier)
	var fk := kk * (1.0 + 0.3 * float(mini(tier, 1)))      # 大档的火团再大一号（掌 / 落地那一团要压得住拱起的石块）
	# 外圈墨烟团（先建：画在火团后面）：慢、大、往上翻，墨色 —— 白地上靠它读出一团
	driver(aw, func(nd: Node3D, _dt: float, _t: float) -> bool:
		for i in nsmoke:
			var d2 := Vector3(randf_range(-1.0, 1.0), randf_range(-0.1, 0.9), randf_range(-1.0, 1.0))
			if near_floor and d2.y < 0.0:
				d2.y = 0.05
			d2 = d2.normalized() if d2.length_squared() > 1e-4 else Vector3.UP
			nd.call("puff", pos + d2 * 0.5 * k, d2 * randf_range(0.4, 0.65) * spd, randf_range(0.8, 1.1) * t_scale,
					0.7 * fk, 1.8 * fk, randf_range(0.25, 0.5), 1.0, 3.0, 2.2, 0.9)
		if near_floor:
			nd.call("scorch", g, r * 0.95, 1.0)
		return false, true)
	driver(aw, func(nd: Node3D, _dt: float, _t: float) -> bool:
		# 白芯一团
		nd.call("puff", pos, Vector3.ZERO, 0.2 * t_scale, 1.0 * fk, 1.9 * fk, 1.0, 1.0, 0.0, 0.0)
		# 火团往外炸（贴地时不往地下钻）
		for i in nfire:
			var d := Vector3(randf_range(-1.0, 1.0), randf_range(-0.35, 1.0), randf_range(-1.0, 1.0))
			if near_floor and d.y < 0.0:
				d.y = absf(d.y) * 0.3
			d = d.normalized() if d.length_squared() > 1e-4 else Vector3.UP
			nd.call("puff", pos + d * 0.2 * k, d * randf_range(0.5, 0.95) * spd, randf_range(0.34, 0.52) * t_scale,
					0.5 * fk, 1.55 * fk, randf_range(0.78, 1.0), 1.25, 4.0, 1.4)
		return false)
	# 白芯一闪 + 火星
	Vfx.glint(pos, p["core"], 0.9 * kk)
	Vfx.line_sparks(pos, Vector3.UP, p["edge"], (6 if Vfx.lite else 10) + 4 * tier, 9.0 * k, 85.0, 0.42)
	# 霹雳：几道电弧往外劈
	var nz := [3, 5, 6][tier] as int
	if Vfx.lite:
		nz = maxi(nz - 1, 2)
	for i in nz:
		var a := TAU * (float(i) + randf_range(-0.3, 0.3)) / float(nz)
		var d3 := Vector3(cos(a), randf_range(-0.15, 0.6), sin(a)).normalized()
		Vfx.lightning(pos, pos + d3 * r * randf_range(0.75, 1.1), p["zap"], 0.07 + 0.035 * float(tier) * kk, 0.24, 5)
	# 圈：小档用不读屏幕的冲击环；大档起平躺气浪 + 立着的空间波动
	if tier == T_SMALL:
		Vfx.shockwave(pos, Vector3.UP, p["body"], 0.6 * k)
	else:
		QiFx.wave(g if near_floor else pos, r * 1.45, p["edge"], 0.5, false, 0.045)
		CgFx.ring_warp(pos, Vector3.UP, r * 1.05, p["edge"], 0.4, 0.06)
		Vfx.space_ring(pos, r * 0.6, p["edge"], 0.4, 0.045)
		Vfx.debris(pos, Vector3.UP, [p["body"], p["dark"], p["edge"]], 8 + 6 * tier, 6.0 + 3.0 * float(tier), 0.9)
	if near_floor:
		Vfx.dust(g + Vector3.UP * 0.1, 6 + 5 * tier, 3.5 + float(tier), 0.8 + 0.35 * float(tier))
		if tier >= T_BIG:
			HeroFx.block_ring(g, r * 0.9, ROCK, 6 + 4 * tier, 0.42 + 0.22 * float(tier), 0.9 + 0.6 * float(tier), 0.4)
	if tier == T_JIE:
		QiFx.wave(g if near_floor else pos, r * 1.75, p["body"], 0.75, false, 0.05, 0.12)
		if near_floor:
			HeroFx.block_ring(g, r * 0.55, ROCK, 10, 0.9, 2.4, 0.6)
		# 八道天雷劈在圈上（一道接一道）
		var nt := 5 if Vfx.lite else 8
		for i in nt:
			var a2 := TAU * float(i) / float(nt) + randf_range(-0.15, 0.15)
			var at := (g if near_floor else pos) + Vector3(cos(a2), 0.0, sin(a2)) * r * randf_range(0.55, 0.9)
			var tw := Vfx.root.create_tween()
			tw.tween_interval(0.035 * float(i))
			tw.tween_callback(Vfx.thunder.bind(at, p["zap"], 1.3))
		if not Vfx.lite:
			Vfx.space_crack(pos + Vector3.UP * 1.5, p["main"], 4.0, 6, 0.6, 0.45)
	# 声音：越大越低
	match tier:
		T_SMALL:
			Sfx.play("fist_boom", -9.0, randf_range(1.15, 1.35))
		T_BIG:
			Sfx.play("fist_boom", -4.0, randf_range(0.9, 1.0))
			Sfx.play("thunder", -13.0, 1.15)
			Sfx.play("rock_break", -11.0, 1.0)
		_:
			Sfx.play("fist_boom", 0.0, 0.7)
			Sfx.play("quake", -2.0, 0.8)
			Sfx.play("thunder", -4.0, 0.9)
			Sfx.play("rock_break", -6.0, 0.85)


## 一道电弧（连爆 / 雷链）：a → b
static func zap(a: Vector3, b: Vector3, aw: bool, width := 0.1) -> void:
	if not ok():
		return
	var p := pal(aw)
	Vfx.lightning(a, b, p["zap"], width, 0.26, maxi(4, int(a.distance_to(b) / 1.2)))
	Vfx.lightning(a, b, Color.WHITE.lerp(p["zap"], 0.4), width * 0.45, 0.2, maxi(3, int(a.distance_to(b) / 1.6)))
	Vfx.glint(b, p["hot"], 0.6)


## 雷珠冒出来 / 收回去的那一下（小光点 + 火星）
static func pop(pos: Vector3, aw: bool, s := 1.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	Vfx.glint(pos, p["hot"], 0.5 * s)
	Vfx.line_sparks(pos, Vector3.UP, p["edge"], 4 if Vfx.lite else 6, 4.0 * s, 70.0, 0.3)


## 吃下 / 觉醒开场：人身边一圈朱砂火团 + 电弧 + 平躺气浪
static func eat_burst(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var fy := floor_at(pos.x, pos.z)
	var g := Vector3(pos.x, maxf(fy, pos.y - 3.0), pos.z)
	driver(aw, func(nd: Node3D, _dt: float, _t: float) -> bool:
		var n := 10 if Vfx.lite else 16
		for i in n:
			var a := TAU * float(i) / float(n)
			var d := Vector3(cos(a), 0.15, sin(a))
			nd.call("puff", pos + d * 0.8, d * 7.0, 0.45, 0.35, 1.1, 0.85, 1.4, 4.0, 1.2)
		return false)
	for i in 4:
		var a2 := TAU * float(i) / 4.0 + randf_range(-0.3, 0.3)
		Vfx.lightning(pos + Vector3.UP * 0.3, pos + Vector3(cos(a2), randf_range(0.2, 0.9), sin(a2)) * 2.6, p["zap"], 0.08, 0.26, 5)
	QiFx.wave(g, 4.5, p["edge"], 0.5, false, 0.04)
	Sfx.play("fist_boom", -10.0, 1.4)


# ---------- 漫画冲击帧（只给本机的觉醒 R；manga_frame 在觉醒演出里已经编过）----------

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

## 新材质各摆一份：雷珠 / 地雷（两套配色）、圈（平躺 / 朝镜头）、火星点
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for aw: bool in [false, true]:
		for kind in 2:
			var mi := pellet_node(kind, aw, 0.4)
			out.append(mi)
	for spec: Array in [[false, 0], [true, 0], [true, 1]]:
		var mi2 := MeshInstance3D.new()
		mi2.mesh = _quad() if bool(spec[0]) else _plane()
		mi2.material_override = ring_mat(false, bool(spec[0]), int(spec[1]))
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi2)
	return out
