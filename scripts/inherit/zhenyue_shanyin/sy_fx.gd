extends RefCounted
## 上古传承「镇岳山印」的画面件（2026-12-02，灵阶 · 宝；设计 _tasks/inherit/zhenyue_shanyin/DESIGN.md 第九节）。
## 都是静态函数：本机（kit_zhenyue_shanyin）和别人机器上（remote_fx）调同一个。
## 全身不带一点金（和英雄镇岳的亮金拉开）：岩青灰 + 雪白 + 松绿 + 朱印红；觉醒「墨岳」= 墨黑山 + 雪 + 亮朱印。
## 不新写着色器：
##   · 方块件（山印 / 护肩 / 浮石 / 山峰 / 巨印 / 大山 / 「镇」字印痕）走化龙的 dragon_half + dragon_half_outline：
##     明暗通道 = 岩（暗）→ 雪（亮），点缀通道 = 松绿（岩体那份材质）或朱印（印面那份材质）—— 两份材质，各管一种点缀色
##   · 震地 = 平躺 QiFx.wave / CgFx.ring_warp（法线 UP）+ HeroFx.block_ring 碎石 + Vfx.dust / debris / ground_break；地裂 = kit.trench + 墨缝 + 翻起的石块
## 网格按名缓存在 Vfx.root 的 meta 上；临时节点进组 GROUP。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const MANGA := preload("res://shaders/manga_frame.gdshader")

const GROUP := "zs41_fx"

## 岩：lo 岩青灰暗部 → hi 雪白（明暗通道越亮越接近雪）；glow 雪光；accent = 松绿（岩体）/ 朱印（印面）
const PAL := {"hi": Color(0.95, 0.97, 1.0), "lo": Color(0.12, 0.15, 0.2), "glow": Color(0.95, 0.97, 1.0),
	"pine": Color(0.1, 0.42, 0.24), "seal": Color(0.86, 0.12, 0.1), "line": Color(0.03, 0.04, 0.06)}
const PAL_AW := {"hi": Color(0.92, 0.94, 0.98), "lo": Color(0.03, 0.03, 0.04), "glow": Color(0.95, 0.97, 1.0),
	"pine": Color(0.05, 0.22, 0.14), "seal": Color(1.0, 0.25, 0.15), "line": Color(0.0, 0.0, 0.0)}
const ROCK := Color(0.36, 0.41, 0.49)     # 岩青灰（震地波动 / 碎石的主色）
const ROCK_AW := Color(0.14, 0.14, 0.18)
const CINNABAR := Color(0.86, 0.12, 0.1)
const CINNABAR_AW := Color(1.0, 0.25, 0.15)

## 「镇」字（10 × 10 方块阵：左钅、右真；印章的朱文）
const GLYPH := [
	".X....X...",
	"XXXX.XXXXX",
	".X....XXX.",
	"XXX...X.X.",
	".X....XXX.",
	".X....X.X.",
	".XX...XXX.",
	"XX...XXXXX",
	".X....X.X.",
	".X...X...X",
]


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func rock(aw: bool) -> Color:
	return ROCK_AW if aw else ROCK


static func seal_col(aw: bool) -> Color:
	return CINNABAR_AW if aw else CINNABAR


static func _track(n: Node) -> void:
	if n != null:
		n.add_to_group(GROUP)


# ---------------------------------------------------------------- 材质

## kind "rock"（点缀 = 松绿）/ "seal"（点缀 = 朱印）
static func mat(aw: bool, kind := "rock", line_w := 0.016) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var ln := ShaderMaterial.new()
	ln.shader = SH_LINE
	ln.set_shader_parameter("width", line_w)
	ln.set_shader_parameter("fade", 1.0)
	m.next_pass = ln
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_pal(m, aw, kind)
	return m


static func apply_pal(m: ShaderMaterial, aw: bool, kind := "rock") -> void:
	if m == null:
		return
	var p: Dictionary = PAL_AW if aw else PAL
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["seal"] if kind == "seal" else p["pine"])
	m.set_shader_parameter("glow_k", 0.5)
	var ln := m.next_pass as ShaderMaterial
	if ln != null:
		ln.set_shader_parameter("line_color", p["line"])


static func set_fade(m: ShaderMaterial, v: float) -> void:
	if m == null:
		return
	m.set_shader_parameter("fade", v)
	var ln := m.next_pass as ShaderMaterial
	if ln != null:
		ln.set_shader_parameter("fade", v)


static func pulse(holder: Node, ms: Array, v: float, dur: float) -> void:
	if holder == null or not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	var tw := holder.create_tween()
	tw.tween_method(func(x: float) -> void:
		for m: Variant in ms:
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("pulse", x), minf(v, 0.9), 0.0, dur)


# ---------------------------------------------------------------- 网格

static func _cached(key: String, build: Callable) -> Variant:
	var k := "zs41_m_" + key
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: Variant = build.call()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


static func _p(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float, hint: Vector3,
		shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	DragonBody._prism(st, a, b, wa, wb, ha, hb, hint, shade, gl, acc)


## 一棵方块小松（三层锥台，点缀通道 = 松绿；树干深）
static func _pine(st: SurfaceTool, base: Vector3, h: float) -> void:
	_p(st, base, base + Vector3(0, h * 0.25, 0), h * 0.1, h * 0.08, h * 0.1, h * 0.08, Vector3(0, 0, 1), Vector2(0.05, 0.1), Vector2.ZERO)
	for i in 3:
		var y0 := h * (0.2 + 0.24 * float(i))
		var w := h * (0.55 - 0.13 * float(i))
		_p(st, base + Vector3(0, y0, 0), base + Vector3(0, y0 + h * 0.32, 0), w, w * 0.25, w, w * 0.25, Vector3(1, 0, 1).normalized(),
				Vector2(0.3, 0.55), Vector2(0.0, 0.05), 1.0)


## 一座山峰（底中心在原点、往 +Y，高 1、底宽约 1.2 的单位）：岩体三层错开 45° 的方锥台（暗）→ 雪顶（亮）+ 几棵小松
## 返回 [岩体网格（点缀 = 松绿）, 封条网格（点缀 = 朱印：山腰一道朱红封条）]
static func peak_mesh() -> Array:
	return _cached("peak", func() -> Array:
		var st := DragonBody._begin()
		# 底面一块浅一点的岩（倒下时露出来的是岩面，不是一块黑板）
		_p(st, Vector3(0, -0.02, 0), Vector3(0, 0.02, 0), 1.18, 1.18, 1.18, 1.18, Vector3(1, 0, 1).normalized(), Vector2(0.5, 0.5), Vector2(0.05, 0.05))
		var layers := [[0.0, 0.34, 1.2, 0.95, Vector2(0.04, 0.16)], [0.3, 0.62, 0.95, 0.6, Vector2(0.1, 0.26)], [0.58, 0.82, 0.6, 0.3, Vector2(0.18, 0.42)]]
		for k in layers.size():
			var L: Array = layers[k]
			var hint := Vector3(1, 0, 1).normalized() if k % 2 == 0 else Vector3(0, 0, 1)
			_p(st, Vector3(0, float(L[0]), 0), Vector3(0, float(L[1]), 0), float(L[2]), float(L[3]), float(L[2]), float(L[3]), hint, L[4] as Vector2, Vector2(0.0, 0.02))
		# 几块凸出来的岩棱（让轮廓不那么规整）
		for i in 4:
			var a := TAU * float(i) / 4.0 + 0.4
			var o := Vector3(cos(a), 0.0, sin(a))
			_p(st, o * 0.42 + Vector3(0, 0.05, 0), o * 0.32 + Vector3(0, 0.42, 0), 0.32, 0.12, 0.3, 0.1, o, Vector2(0.06, 0.22), Vector2.ZERO)
		# 雪顶
		_p(st, Vector3(0, 0.74, 0), Vector3(0, 0.9, 0), 0.36, 0.2, 0.36, 0.2, Vector3(0, 0, 1), Vector2(0.85, 0.95), Vector2(0.05, 0.12))
		_p(st, Vector3(0, 0.9, 0), Vector3(0, 1.0, 0), 0.2, 0.02, 0.2, 0.02, Vector3(1, 0, 1).normalized(), Vector2(0.95, 1.0), Vector2(0.1, 0.2))
		# 雪线（第二层的上沿一圈薄雪）
		_p(st, Vector3(0, 0.58, 0), Vector3(0, 0.63, 0), 0.62, 0.58, 0.62, 0.58, Vector3(0, 0, 1), Vector2(0.9, 0.95), Vector2(0.03, 0.06))
		# 松：山脚两棵、山腰一棵
		_pine(st, Vector3(0.38, 0.28, 0.12), 0.22)
		_pine(st, Vector3(-0.3, 0.3, -0.28), 0.2)
		_pine(st, Vector3(-0.12, 0.56, 0.24), 0.16)
		var body := st.commit()
		var ss := DragonBody._begin()
		# 朱红封条：山腰斜着贴一道（朝四面各一截）
		for i in 4:
			var a2 := TAU * float(i) / 4.0
			var o2 := Vector3(cos(a2), 0.0, sin(a2))
			_p(ss, o2 * 0.5 + Vector3(0, 0.36, 0), o2 * 0.42 + Vector3(0, 0.5, 0), 0.16, 0.14, 0.03, 0.03, o2, Vector2(0.7, 0.8), Vector2.ZERO, 1.0)
		return [body, ss.commit()])


## 「镇」字：10 × 10 方块阵平铺（XZ 平面，边长 1、中心在原点，厚 0.06），点缀通道 = 朱印
static func glyph_mesh() -> ArrayMesh:
	return _cached("glyph", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var n := 10
		var cell := 1.0 / float(n)
		for r in n:
			var row: String = GLYPH[r]
			for c in n:
				if row[c] != "X":
					continue
				var x := -0.5 + (float(c) + 0.5) * cell
				var z := -0.5 + (float(r) + 0.5) * cell
				_p(st, Vector3(x, -0.03, z), Vector3(x, 0.03, z), cell * 0.92, cell * 0.92, cell * 0.92, cell * 0.92, Vector3(0, 0, 1), Vector2(0.6, 0.7), Vector2.ZERO, 1.0)
		# 印框（朱文印的边）
		for i in 4:
			var a := TAU * float(i) / 4.0
			var d := Vector3(cos(a), 0.0, sin(a))
			var side := Vector3(-d.z, 0.0, d.x)
			_p(st, d * 0.56 - side * 0.58, d * 0.56 + side * 0.58, 0.06, 0.06, 0.06, 0.06, Vector3.UP, Vector2(0.6, 0.7), Vector2.ZERO, 1.0)
		return st.commit())


## 山印（方印：印身岩灰、印钮三座小峰 + 雪顶 + 一棵松；印面朝 -Y、朱红「镇」字）：边长约 1 的单位，原点 = 印钮顶（手握的地方）
static func seal_mesh() -> Array:
	return _cached("seal", func() -> Array:
		var st := DragonBody._begin()
		# 印身
		_p(st, Vector3(0, -0.45, 0), Vector3(0, -1.0, 0), 1.0, 1.0, 1.0, 1.0, Vector3(0, 0, 1), Vector2(0.18, 0.32), Vector2.ZERO)
		# 印身上沿一圈雪
		_p(st, Vector3(0, -0.42, 0), Vector3(0, -0.5, 0), 1.04, 1.04, 1.04, 1.04, Vector3(0, 0, 1), Vector2(0.88, 0.95), Vector2(0.03, 0.05))
		# 印钮：三座小峰（中间高）
		for k in 3:
			var x := (float(k) - 1.0) * 0.3
			var h := 0.42 if k == 1 else 0.3
			_p(st, Vector3(x, -0.45, 0), Vector3(x, -0.45 + h * 0.65, 0), 0.34, 0.16, 0.34, 0.16, Vector3(1, 0, 1).normalized(), Vector2(0.2, 0.45), Vector2.ZERO)
			_p(st, Vector3(x, -0.45 + h * 0.62, 0), Vector3(x, -0.45 + h, 0), 0.16, 0.02, 0.16, 0.02, Vector3(1, 0, 1).normalized(), Vector2(0.9, 1.0), Vector2(0.05, 0.12))
		_pine(st, Vector3(0.38, -0.45, 0.25), 0.28)
		var body := st.commit()
		var ss := DragonBody._begin()
		# 印面：朱红「镇」字（贴在印身底面下面一点）
		var n := 10
		var cell := 0.9 / float(n)
		for r in n:
			var row: String = GLYPH[r]
			for c in n:
				if row[c] != "X":
					continue
				var x2 := -0.45 + (float(c) + 0.5) * cell
				var z2 := -0.45 + (float(r) + 0.5) * cell
				_p(ss, Vector3(x2, -1.0, z2), Vector3(x2, -1.04, z2), cell * 0.9, cell * 0.9, cell * 0.9, cell * 0.9, Vector3(0, 0, 1), Vector2(0.6, 0.7), Vector2.ZERO, 1.0)
		# 印面四边一圈朱框
		for i in 4:
			var a := TAU * float(i) / 4.0
			var d := Vector3(cos(a), 0.0, sin(a))
			var side := Vector3(-d.z, 0.0, d.x)
			_p(ss, d * 0.47 - side * 0.48 + Vector3(0, -1.01, 0), d * 0.47 + side * 0.48 + Vector3(0, -1.01, 0), 0.05, 0.05, 0.05, 0.05, Vector3.UP, Vector2(0.6, 0.7), Vector2.ZERO, 1.0)
		return [body, ss.commit()])


## 一块方石（护肩 / 浮石 / 碎石）：单位大小，三面明暗不同、上沿一圈雪
static func stone_mesh() -> ArrayMesh:
	return _cached("stone", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_p(st, Vector3(0, -0.5, 0), Vector3(0, 0.38, 0), 1.0, 0.86, 0.9, 0.8, Vector3(1, 0, 1).normalized(), Vector2(0.12, 0.34), Vector2.ZERO)
		_p(st, Vector3(0, 0.36, 0), Vector3(0, 0.5, 0), 0.88, 0.6, 0.82, 0.56, Vector3(1, 0, 1).normalized(), Vector2(0.88, 0.95), Vector2(0.03, 0.05))
		return st.commit())


## 「岩体 + 朱印」两部分挂成一个节点
static func build(parts: Array, ms: Array, parent: Node, scale := Vector3.ONE) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	for i in parts.size():
		var mesh := parts[i] as ArrayMesh
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = ms[mini(i, ms.size() - 1)]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	root.scale = scale
	return root


# ---------------------------------------------------------------- 成套画面

## 地上盖一枚朱红「镇」字（size 米，朝 yaw），hold 秒后抖动淡掉；落下那一下压扁再弹开
static func stamp(g: Vector3, yaw: float, size: float, hold: float, aw: bool) -> void:
	if not ok():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = glyph_mesh()
	var m := mat(aw, "seal", 0.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	_track(mi)
	mi.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(size * 1.25, 1.0, size * 1.25)), g + Vector3.UP * 0.05)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(size, 1.0, size), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.35)
	tw.tween_callback(mi.queue_free)


## 震地一下（盖印 / 着地震 / 步震 / 山震）：平躺空间波动 + 尘 + 碎石；big 加一圈拱起的石块和地裂纹
static func quake(g: Vector3, r: float, aw: bool, big := false) -> void:
	if not ok():
		return
	QiFx.wave(g + Vector3.UP * 0.15, r, rock(aw), 0.3 if big else 0.22, false, 0.05 if big else 0.035)
	Vfx.dust(g, (12 if big else 6) if not Vfx.lite else (7 if big else 3), 4.0 + r, 0.9 + 0.15 * r)
	Vfx.debris(g, Vector3.UP, [rock(aw), PAL["lo"], PAL["hi"]], (12 if big else 5) if not Vfx.lite else (6 if big else 3), 4.5 + r, 0.8)
	if big:
		CgFx.ring_warp(g + Vector3.UP * 0.1, Vector3.UP, r * 0.8, rock(aw), 0.32, 0.05)
		HeroFx.block_ring(g, r * 0.7, [rock(aw), PAL["lo"], PAL["hi"]], 8 if not Vfx.lite else 5, 0.4, 0.6, 0.3)


## 地上一圈裂开的预警（山峰拱起前）：一圈墨缝 + 往里收的平躺波 + 几块往上抖的碎石
static func crack_ring(g: Vector3, r: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var n := 10 if not Vfx.lite else 7
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n) - 0.05
		var p0 := g + Vector3(cos(a0), 0.0, sin(a0)) * r + Vector3.UP * 0.08
		var p1 := g + Vector3(cos(a1), 0.0, sin(a1)) * r * randf_range(0.9, 1.05) + Vector3.UP * 0.08
		Vfx._stroke(p0, p1, Color(0.04, 0.04, 0.05), 0.22, dur, 0.15)
		Vfx._stroke(p0, p1, seal_col(aw), 0.07, dur * 0.9, 0.15, true)
	QiFx.wave(g + Vector3.UP * 0.15, r * 1.2, rock(aw), dur, true, 0.04)
	Vfx.dust(g, 5 if not Vfx.lite else 3, 2.5, 0.8)
	Sfx.play("quake", -12.0, 1.4)


## 地裂前锋走过的一截（a → b 贴地）：墨缝 + 翻起的石块 + 尘
static func fissure_step(a: Vector3, b: Vector3, aw: bool, w := 1.5) -> void:
	if not ok():
		return
	Vfx._stroke(a + Vector3.UP * 0.06, b + Vector3.UP * 0.06, Color(0.04, 0.04, 0.05), w * 0.5, 0.6, 0.4)
	Vfx._stroke(a + Vector3.UP * 0.08, b + Vector3.UP * 0.08, rock(aw), w * 0.18, 0.4, 0.3)
	var side := (b - a).cross(Vector3.UP).normalized()
	HeroFx.block_ring(b, w * 0.6, [rock(aw), PAL["lo"], PAL["hi"]], 3 if Vfx.lite else 5, 0.35, 0.5, 0.25)
	Vfx.debris(b + side * randf_range(-0.5, 0.5), Vector3.UP, [rock(aw), PAL["lo"]], 3 if Vfx.lite else 5, 5.0, 0.8)
	Vfx.dust(b, 3 if Vfx.lite else 5, 3.0, 0.8)


## 天上的方形影子（巨印 / 大山落下前）：一块越压越大的墨色方影 + 四角朱红 + 往里收的波，dur 秒后自己没
static func shadow_sq(g: Vector3, size: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var mi := MeshInstance3D.new()
	mi.mesh = stone_mesh()
	var m := mat(aw, "seal", 0.0)
	m.set_shader_parameter("col_hi", Color(0.02, 0.02, 0.03))
	m.set_shader_parameter("col_lo", Color(0.02, 0.02, 0.03))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	_track(mi)
	mi.global_transform = Transform3D(Basis().scaled(Vector3(size * 0.4, 0.04, size * 0.4)), g + Vector3.UP * 0.04)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(size, 0.04, size), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var cp := g + Vector3(cos(a), 0.0, sin(a)) * size * 0.68 + Vector3.UP * 0.08
		Vfx._stroke(cp - Vector3(cos(a), 0, sin(a)) * size * 0.2, cp, seal_col(aw), 0.18, dur, 0.1)
	QiFx.wave(g + Vector3.UP * 0.15, size * 0.9, rock(aw), dur, true, 0.05)


## 巨印 / 大山砸地：最大的一下 —— 碎石三组、两层平躺波动、平躺 ring_warp、冲击环、尘、空间裂纹
static func slam(g: Vector3, r: float, aw: bool, huge := false) -> void:
	if not ok():
		return
	QiFx.wave(g + Vector3.UP * 0.2, r * 2.0, rock(aw), 0.45, false, 0.06)
	QiFx.wave(g + Vector3.UP * 0.2, r * 1.3, rock(aw), 0.32, false, 0.05, 0.08)
	CgFx.ring_warp(g + Vector3.UP * 0.15, Vector3.UP, r * 1.4, rock(aw), 0.45, 0.07)
	Vfx.shockwave(g + Vector3.UP * 0.3, Vector3.UP, Color.WHITE.lerp(rock(aw), 0.4), 1.8 + (1.4 if huge else 0.0))
	HeroFx.block_ring(g, r * 0.9, [rock(aw), PAL["lo"], PAL["hi"]], 12 if not Vfx.lite else 7, 0.6, 0.9, 0.4)
	HeroFx.block_ring(g, r * 1.3, [rock(aw), PAL["lo"], PAL["hi"]], 10 if not Vfx.lite else 6, 0.5, 0.7, 0.5)
	Vfx.debris(g, Vector3.UP, [rock(aw), PAL["lo"], PAL["hi"], seal_col(aw)], 18 if not Vfx.lite else 10, 8.0 + r, 1.4)
	Vfx.dust(g, 18 if not Vfx.lite else 10, 6.0 + r * 0.5, 1.6)
	Vfx.ground_break(g, 1.2 if huge else 0.8, 4.0)
	if huge and not Vfx.lite:
		Vfx.space_crack(g + Vector3.UP * 1.5, rock(aw), 3.0, 5, 0.5, 0.4)
	Sfx.play("fist_boom", 0.0, 0.6 if huge else 0.75)
	Sfx.play("quake", -2.0, 0.7)
	Sfx.play("elem_earth_rise", -4.0, 0.94)


# ---------------------------------------------------------------- 漫画冲击帧（只给本机的终结）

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


# ---------------------------------------------------------------- 预热

static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for aw: bool in [false, true]:
		for kind: String in ["rock", "seal"]:
			var mi := MeshInstance3D.new()
			mi.mesh = stone_mesh()
			mi.material_override = mat(aw, kind)
			mi.scale = Vector3.ONE * 0.2
			out.append(mi)
	var pk := MeshInstance3D.new()
	pk.mesh = (peak_mesh()[0]) as ArrayMesh
	pk.material_override = mat(false, "rock")
	pk.scale = Vector3.ONE * 0.1
	out.append(pk)
	return out
