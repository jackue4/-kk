extends RefCounted
## 玄铁奔雷拳的画面库（2026-12-02；本机 kit 和远端 remote_fx 都调这里的静态函数，只管画、不判伤害）。
## 统一动漫渲染风、先复用（_tasks/vfx/传承特效手册.md）：
##   · 雷：xb_bolt.gd（借法诀的 fj_bolt.gdshader：墨边 + 本色 + 白芯三层硬边带子）—— 雷一律锯齿、白芯、墨边，不做柔光团
##   · 铁拳虚影：借熔岩崩拳的 rb_ghost / rb_ghost_depth 着色器（用户 12-02「不要用实体建模，都用虚影」），换成玄铁枪灰 + 电青脉配色，
##     网格是这里搭的方块铁拳（没有熔岩那几块翘起的岩片）
##   · 预警圈：借朱砂霹雳弹的 zp_ring.gdshader（墨色外缘 + 本色环 + 亮芯线 + 引信进度），换电青 / 赤雷配色
##   · 空间波动 CgFx.ring_warp（立着 = 破空）/ QiFx.wave（平躺 = 震地 / 收气）/ Vfx.space_ring；刀光件 CgFx.needles / cut；
##     破坏 HeroFx.block_ring / Vfx.dust / debris / ground_break（kit 那边另调 blast / trench 真挖）
## 颜色都是常量（source_color 着色器参数），网页兼容渲染器和桌面一样。故意不写 class_name。

const HeroFx := preload("res://scripts/hero_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const XbBolt := preload("res://scripts/inherit/xuantie_benleiquan/xb_bolt.gd")
const SH_GHOST := preload("res://assets/inherit/rongyan_bengquan/rb_ghost.gdshader")
const SH_GHOST_DEPTH := preload("res://assets/inherit/rongyan_bengquan/rb_ghost_depth.gdshader")
const SH_RING := preload("res://scripts/inherit/zhusha_pilidan/zp_ring.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")

## 三档色：lo 玄铁暗部 · hi 枪灰本色 · glow 电青（主色）· accent 雷白芯 · ink 墨线 · stone 石块
const PAL := {"lo": Color(0.06, 0.07, 0.1), "hi": Color(0.3, 0.34, 0.42), "glow": Color(0.25, 0.92, 1.0), "accent": Color(0.85, 1.0, 1.0),
	"ink": Color(0.02, 0.02, 0.04), "deep": Color(0.05, 0.2, 0.32), "main": Color(0.3, 0.9, 1.0)}
const PAL_AW := {"lo": Color(0.18, 0.03, 0.02), "hi": Color(0.62, 0.18, 0.1), "glow": Color(1.0, 0.25, 0.12), "accent": Color(1.0, 0.86, 0.7),
	"ink": Color(0.06, 0.0, 0.0), "deep": Color(0.36, 0.04, 0.02), "main": Color(1.0, 0.32, 0.14)}
const STONES := [Color(0.3, 0.33, 0.38), Color(0.17, 0.19, 0.23), Color(0.42, 0.46, 0.52)]
const STONES_AW := [Color(0.36, 0.2, 0.16), Color(0.2, 0.09, 0.07), Color(0.55, 0.26, 0.16)]


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


## 地面在哪：镜头架的 floor_fn（同 zp_fx.floor_at）；没有就按 y = 0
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


static func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_at(p.x, p.z), p.z)


## 离镜头多远（贴着镜头的大件不放：手册第七条）
static func cam_d(p: Vector3) -> float:
	if not HeroFx.ok():
		return 99.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else 99.0


static func _flat(v: Vector3, fb := Vector3.FORWARD) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-5 else fb


# ---------- 铁拳虚影（借 rb_ghost，换玄铁配色）----------

## 虚影材质：返回深度底那一层（material_override），颜色那一层是它的 next_pass
static func ghost_mat(aw: bool, unit := 1.0, body_a := 0.26) -> ShaderMaterial:
	var dm := ShaderMaterial.new()
	dm.shader = SH_GHOST_DEPTH
	dm.set_shader_parameter("alpha", 1.0)
	dm.set_shader_parameter("near_fade", Vector2(1.5, 3.5))
	dm.render_priority = 1
	var m := ShaderMaterial.new()
	m.shader = SH_GHOST
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("flash", 0.0)
	m.set_shader_parameter("body_a", body_a)
	m.set_shader_parameter("unit", unit)
	m.set_shader_parameter("flow_dir", Vector2(0.0, -1.0))
	m.set_shader_parameter("near_fade", Vector2(1.5, 3.5))
	m.render_priority = 2
	dm.next_pass = m
	set_ghost_pal(dm, aw)
	return dm


static func set_ghost_pal(dm: ShaderMaterial, aw: bool) -> void:
	var m := dm.next_pass as ShaderMaterial if dm != null else null
	if m == null:
		return
	var p := pal(aw)
	m.set_shader_parameter("col_hot", p["accent"])
	m.set_shader_parameter("col_lava", p["glow"])
	m.set_shader_parameter("col_deep", (p["hi"] as Color).lerp(p["deep"] as Color, 0.55))
	m.set_shader_parameter("col_ink", p["ink"])


static func set_ghost(dm: ShaderMaterial, key: String, v: Variant) -> void:
	if dm == null:
		return
	if key == "alpha" or key == "near_fade":
		dm.set_shader_parameter(key, v)
	var m := dm.next_pass as ShaderMaterial
	if m != null:
		m.set_shader_parameter(key, v)


static func _box(st: SurfaceTool, c: Vector3, s: Vector3) -> void:
	var h := s * 0.5
	var faces := [
		[Vector3(0, 0, -1), [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z)]],
		[Vector3(0, 0, 1), [Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z)]],
		[Vector3(1, 0, 0), [Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)]],
		[Vector3(-1, 0, 0), [Vector3(-h.x, -h.y, h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3(0, 1, 0), [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]],
		[Vector3(0, -1, 0), [Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z)]],
	]
	for f: Array in faces:
		var n: Vector3 = f[0]
		var q: Array = f[1]
		for idx: int in [0, 2, 1, 0, 3, 2]:
			st.set_normal(n)
			st.add_vertex(c + (q[idx] as Vector3))


## 方块铁拳（拳面朝 −Z，单位大小约 1 米）：拳身 + 一排四个指节 + 横压的拇指 + 腕甲两道箍
static func gauntlet_mesh() -> ArrayMesh:
	var key := "xb3_gauntlet"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0, 0, 0.04), Vector3(0.86, 0.7, 0.62))
	for i in 4:
		_box(st, Vector3(-0.32 + 0.213 * float(i), 0.08, -0.33), Vector3(0.19, 0.26, 0.2))
	_box(st, Vector3(-0.47, -0.2, -0.12), Vector3(0.2, 0.2, 0.42))
	_box(st, Vector3(0, -0.03, 0.48), Vector3(0.66, 0.6, 0.34))
	_box(st, Vector3(0, -0.03, 0.42), Vector3(0.74, 0.68, 0.08))
	_box(st, Vector3(0, -0.03, 0.6), Vector3(0.74, 0.68, 0.08))
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


## 一只铁拳虚影：从 pos 沿 dir 推出去 travel 米、胀大、淡掉（出拳的「拳影」/ 撞停那一下）
static func ghost_fist(pos: Vector3, dir: Vector3, size: float, travel: float, dur: float, aw: bool) -> MeshInstance3D:
	if not ok():
		return null
	var d := dir.normalized() if dir.length_squared() > 1e-5 else Vector3.FORWARD
	var m := ghost_mat(aw, size, 0.34)
	set_ghost(m, "flash", 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = gauntlet_mesh()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	var up := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var b := Basis.looking_at(d, up)
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * size * 0.7), pos)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.scaled(Vector3.ONE * size * 1.12), pos + d * travel), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float) -> void: set_ghost(m, "flash", v), 1.0, 0.0, dur * 0.6)
	tw.tween_method(func(v: float) -> void: set_ghost(m, "alpha", v), 1.0, 0.0, dur * 0.45).set_delay(dur * 0.55)
	tw.chain().tween_callback(mi.queue_free)
	return mi


# ---------- 预警圈（借 zp_ring，换电青 / 赤雷配色）----------

static func ring_mat(aw: bool, billboard := false) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_RING
	m.set_shader_parameter("mode", 0)
	m.set_shader_parameter("billboard", billboard)
	m.set_shader_parameter("col_core", p["accent"])
	m.set_shader_parameter("col_body", p["glow"])
	m.set_shader_parameter("col_ink", p["ink"])
	m.set_shader_parameter("width", 0.18 if billboard else 0.06)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("fill", 0.035)      # 圈里底色压到很淡：脚下的圈离镜头近，填满了就是一大块青饼
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("blink", 0.0)
	m.render_priority = 2 if billboard else 1
	return m


static func _plane() -> PlaneMesh:
	if Vfx.root.has_meta("xb3_plane"):
		return Vfx.root.get_meta("xb3_plane")
	var q := PlaneMesh.new()
	q.size = Vector2(1.0, 1.0)
	Vfx.root.set_meta("xb3_plane", q)
	return q


## 贴地的预警圈（半径 = 判定半径）：dur 秒里引信那一圈从满烧到空，一路闪电青；圈上每 0.12 秒爬一道短电弧。到点自己淡掉
static func warn_ring(g: Vector3, r: float, dur: float, aw: bool) -> MeshInstance3D:
	if not ok():
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = _plane()
	mi.material_override = ring_mat(aw, false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = r + 1.0
	Vfx.root.add_child(mi)
	mi.global_position = g + Vector3.UP * 0.08
	var m := mi.material_override as ShaderMaterial
	mi.scale = Vector3(r * 1.5, 1.0, r * 1.5)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r * 2.0, 1.0, r * 2.0), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/progress", 1.0, dur)
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("blink", 0.5 + 0.5 * sin(x * 42.0)), 0.0, dur, dur)
	tw.chain().tween_property(m, "shader_parameter/alpha", 0.0, 0.16)
	tw.chain().tween_callback(mi.queue_free)
	# 圈上爬的电弧（同一个节点的 tween 定时放，节点没了就不放）
	var n := int(dur / 0.12)
	var tw2 := mi.create_tween()
	for i in n:
		tw2.tween_interval(0.12)
		tw2.tween_callback(func() -> void:
			var a0 := randf() * TAU
			var a1 := a0 + randf_range(0.35, 0.7)
			XbBolt.arc(g + Vector3(cos(a0), 0.15, sin(a0)) * r, g + Vector3(cos(a1), 0.15, sin(a1)) * r, 0.16, 0.12, aw))
	return mi


# ---------- 雷 ----------

static func zap(a: Vector3, b: Vector3, aw: bool, w := 0.14) -> void:
	if ok():
		XbBolt.arc(a, b, w, 0.14, aw)


## 一把往外窜的电弧（命中点 / 拳上 / 脚下）：从 c 往四周 n 道，长 r
static func spark_burst(c: Vector3, r: float, n: int, aw: bool, w := 0.16, up_bias := 0.3) -> void:
	if not ok():
		return
	var m := n if not Vfx.lite else maxi(2, n / 2)
	for i in m:
		var a := TAU * float(i) / float(m) + randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), randf_range(-0.2, 1.0) * up_bias, sin(a)).normalized()
		XbBolt.arc(c, c + d * r * randf_range(0.7, 1.15), w, randf_range(0.12, 0.2), aw)


# ---------- E 奔雷拳 ----------

## 收拳那一下：拳头一亮 + 身周往里收的平躺波 + 四道电弧从外往拳上收
static func punch_charge(hand: Vector3, body: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	Vfx.cast_charge(hand, Color.WHITE.lerp(p["glow"] as Color, 0.4), 0.22)
	QiFx.wave(body - Vector3.UP * 0.6, 3.2, p["main"], 0.24, true, 0.035)
	for i in (3 if Vfx.lite else 5):
		var a := TAU * float(i) / 5.0 + randf() * 0.6
		XbBolt.arc(hand + Vector3(cos(a), randf_range(-0.4, 0.6), sin(a)) * 1.6, hand, 0.12, 0.16, aw)


## 冲拳突进的路：身后两道白芯电青的速度线 + 起点一圈立着的破空
static func dash_trail(from: Vector3, to: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var d := to - from
	var L := d.length()
	if L < 0.5:
		return
	var dn := d / L
	var side := dn.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	for k: float in [-0.35, 0.35]:
		var s := Vfx._streak((from + to) * 0.5 + side * k + Vector3.UP * k * 0.4, dn, p["glow"], L * 1.1, 0.22)
		Vfx._fade(s, Vector3(L * 1.4, 0.04, 1.0), 0.24)
	var s2 := Vfx._streak((from + to) * 0.5, dn, p["accent"], L, 0.08)
	Vfx._fade(s2, Vector3(L * 1.3, 0.02, 1.0), 0.18)
	if cam_d(from) > 4.5:
		CgFx.ring_warp(from + dn * 0.6, dn, 1.5, p["main"], 0.32, 0.05)


## 拳打中（或打空到头）的那一下：拳影虚影往前一推 + 三笔斩线 + 立着的破空 + 冲击环 + 往前的一把针 + 电弧乱窜。
## full = 满雷的雷崩拳（拳影更大、多一圈空间波动）
static func punch(pos: Vector3, dir: Vector3, full: bool, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var d := dir.normalized() if dir.length_squared() > 1e-5 else Vector3.FORWARD
	var k := 1.35 if full else 1.0
	# 拳影：从拳头往前推出去、胀大（跟随镜头在身后，拳影要大过人身、往前推过目标才看得见）
	ghost_fist(pos - d * 0.6 + Vector3.UP * 0.25, d, 1.7 * k, 3.2 * k, 0.34, aw)
	var swing := d.cross(Vector3.UP)
	swing = swing.normalized() if swing.length_squared() > 1e-4 else Vector3.RIGHT
	var up := swing.cross(d).normalized()
	# 交叉两道斩线（墨底 + 电青 + 白芯）：一横一斜，命中点上炸开一个「×」
	for ax: Vector3 in [swing, (swing * 0.5 + up * 0.85).normalized()]:
		Vfx._stroke(pos - ax * 2.4 * k, pos + ax * 2.4 * k, p["ink"], 0.55 * k, 0.07, 0.18)
		Vfx._stroke(pos - ax * 2.2 * k, pos + ax * 2.2 * k, p["glow"], 0.28 * k, 0.06, 0.2)
		Vfx._stroke(pos - ax * 2.0 * k, pos + ax * 2.0 * k, p["accent"], 0.1 * k, 0.07, 0.16)
	CgFx.needles(pos, d, 3, p["glow"], false, 3.2 * k, 0.3, 0.09, 16)
	Vfx.shockwave(pos, d, Color.WHITE.lerp(p["glow"] as Color, 0.5), 1.3 * k)
	if cam_d(pos) > 4.0:
		CgFx.ring_warp(pos + d * 0.5, d, 2.0 * k, p["main"], 0.36, 0.06 if full else 0.05)
	Vfx.space_ring(pos, 1.8 * k, p["main"], 0.36, 0.05)
	spark_burst(pos, 2.0 * k, 6, aw, 0.18)
	var star := Vfx._sprite(pos, p["accent"], 0, 0.9 * k)
	Vfx._fade(star, Vector3.ONE * 3.6 * k, 0.16)
	Vfx.flash_light(pos, p["glow"], 1.6 * k, 8.0, 0.16)


## 满雷 E 的雷柱：拳前一道 14 米的横雷（粗、先导 0.05 秒长出去）+ 每 4 米一圈立着的破空 + 沿线一道接一道往下劈的天雷 + 尽头炸开一把电弧。
## 跟随镜头在人身后：顺着镜头往前伸的横雷只剩一小截断面（手册「顺着镜头的长条」那条）—— 所以「柱」靠沿线劈下来的竖雷读出来，
## 一道比一道远、错开 0.04 秒，从身后看是一排往远处砸下去的雷
static func bolt_line(from: Vector3, dir: Vector3, length: float, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var d := dir.normalized() if dir.length_squared() > 1e-5 else Vector3.FORWARD
	var to := from + d * length
	XbBolt.strike(from, to, 1.0, 0.36, aw, {"lead": 0.05, "rough": 0.09, "levels": 5, "branches": 3, "halo": true, "glow": 1.0, "flick": 2})
	XbBolt.strike(from + d * 0.5, to, 0.36, 0.3, aw, {"lead": 0.05, "rough": 0.14, "levels": 4, "flick": 1})
	var s := 3.0
	var i := 0
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	while s < length - 0.5:
		var at := from + d * s
		if cam_d(at) > 4.5:
			CgFx.ring_warp(at, d, 1.5 + 0.08 * s, p["main"], 0.36, 0.05)
		if i % 2 == 0:
			spark_burst(at, 1.2, 3, aw, 0.12)
		s += 4.0 if not Vfx.lite else 7.0
		i += 1
	# 沿线三道竖雷（左右错开一点，不排成一根桩）
	for k in (3 if not Vfx.lite else 2):
		var u := (float(k) + 1.0) / 3.4
		var hit := from + d * length * u + side * (0.9 if k % 2 == 0 else -0.9)
		var tw := Vfx.root.create_tween()
		tw.tween_interval(0.04 * float(k) + 0.03)
		tw.tween_callback(func() -> void:
			XbBolt.strike(hit + Vector3(randf_range(-0.8, 0.8), 9.0, randf_range(-0.8, 0.8)), hit, 0.55, 0.3, aw, {"lead": 0.04, "rough": 0.12, "levels": 4, "branches": 1, "flick": 1})
			spark_burst(hit, 1.4, 4, aw, 0.14, 0.2))
	spark_burst(to, 2.4, 7, aw, 0.2)
	Vfx.space_ring(to, 2.0, p["main"], 0.4, 0.06)
	Vfx.flash_light(from.lerp(to, 0.5), p["glow"], 2.0, 14.0, 0.2)


# ---------- Z 雷鸣踏 ----------

## 抬脚那一下：脚下地上一圈电火花（预警圈半径 = 判定半径）+ 往里收的平躺波
static func stomp_warn(g: Vector3, r: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	warn_ring(g, r, dur, aw)
	QiFx.wave(g + Vector3.UP * 0.15, r * 0.9, pal(aw)["main"], dur, true, 0.04)


## 跺地：平躺的空间波动往外荡 + 一圈拱起的玄铁石块 + 六道贴地往外爬的雷 + 扬尘 + 冲击环。r = 判定半径
static func stomp(g: Vector3, r: float, aw: bool, big := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	var k := 1.3 if big else 1.0
	QiFx.wave(g + Vector3.UP * 0.2, r * 1.25, p["main"], 0.42, false, 0.07)
	CgFx.ring_warp(g + Vector3.UP * 0.25, Vector3.UP, r * 0.9, p["main"], 0.38, 0.06)
	HeroFx.block_ring(g, r * 0.7, STONES_AW if aw else STONES, 10 if not Vfx.lite else 6, 0.55 * k, 1.0 * k, 0.35)
	var n := 6 if not Vfx.lite else 4
	for i in n:
		var a := TAU * float(i) / float(n) + randf_range(-0.2, 0.2)
		var o := Vector3(cos(a), 0.0, sin(a))
		XbBolt.strike(g + o * 0.6 + Vector3.UP * 0.2, g + o * r * randf_range(0.95, 1.15) + Vector3.UP * 0.15, 0.32, 0.3, aw,
				{"lead": 0.06, "rough": 0.16, "levels": 3, "flick": 1})
	CgFx.needles(g + Vector3.UP * 0.15, Vector3.UP, 2, p["glow"], false, r * 0.9, 0.3, 0.08, 18)
	Vfx.dust(g + Vector3.UP * 0.2, 10 if not Vfx.lite else 6, 6.0, 1.2 * k)
	Vfx.shockwave(g + Vector3.UP * 0.3, Vector3.UP, Color.WHITE.lerp(p["glow"] as Color, 0.5), 1.4 * k)
	Vfx.flash_light(g + Vector3.UP, p["glow"], 1.8, 10.0, 0.18)


## 满雷 Z 的雷域：r 米一圈，dur 秒里每 0.5 秒圈上 + 圈里闪一网电弧（tick 是给判伤害的节拍，画面跟着它）
static func field(g: Vector3, r: float, dur: float, aw: bool) -> MeshInstance3D:
	if not ok():
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = _plane()
	var m := ring_mat(aw, false)
	m.set_shader_parameter("width", 0.05)
	m.set_shader_parameter("fill", 0.06)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = r + 1.0
	Vfx.root.add_child(mi)
	mi.global_position = g + Vector3.UP * 0.1
	mi.scale = Vector3(r * 2.0, 1.0, r * 2.0)
	var tw := mi.create_tween()
	var pulses := int(dur / 0.5)
	for i in pulses:
		tw.tween_callback(func() -> void:
			m.set_shader_parameter("blink", 1.0)
			var n := 7 if not Vfx.lite else 4
			for j in n:
				var a0 := TAU * float(j) / float(n) + randf() * 0.5
				var a1 := a0 + randf_range(1.6, 2.8)
				var r0 := r * randf_range(0.2, 0.95)
				var r1 := r * randf_range(0.2, 0.95)
				XbBolt.arc(g + Vector3(cos(a0) * r0, 0.25, sin(a0) * r0), g + Vector3(cos(a1) * r1, 0.25, sin(a1) * r1), 0.2, 0.2, aw)
			QiFx.wave(g + Vector3.UP * 0.15, r, pal(aw)["main"], 0.3, false, 0.03))
		tw.tween_method(func(v: float) -> void: m.set_shader_parameter("blink", v), 1.0, 0.0, 0.5)
	tw.tween_property(m, "shader_parameter/alpha", 0.0, 0.2)
	tw.tween_callback(mi.queue_free)
	return mi


# ---------- Q 奔雷冲锋 ----------

## 蹲身蓄力：k 0 → 1。每一跳从身周往拳上收几道电弧 + 背后往前喷电；起蓄那一下一圈往里收的平躺波
static func brace(pos: Vector3, fwd: Vector3, k: float, aw: bool, first := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	if first:
		QiFx.wave(pos - Vector3.UP * 0.7, 4.0, p["main"], 0.4, true, 0.05)
		Vfx.cast_charge(pos, Color.WHITE.lerp(p["glow"] as Color, 0.4), 0.3)
	var n := 2 + int(k * 3.0)
	for i in n:
		var a := randf() * TAU
		XbBolt.arc(pos + Vector3(cos(a), randf_range(-0.5, 0.8), sin(a)) * (1.4 + k), pos + fwd * 0.5, 0.1 + 0.08 * k, 0.14, aw)
	var back := pos - fwd * 0.4 + Vector3.UP * 0.5
	XbBolt.arc(back, back + fwd * (1.2 + 1.6 * k) + Vector3.UP * randf_range(-0.3, 0.3), 0.14 + 0.1 * k, 0.12, aw)


## 冲出去的那一下：身后一圈立着的大破空 + 往外翻的尘浪 + 冲击环
static func rush_start(pos: Vector3, dir: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var d := dir.normalized() if dir.length_squared() > 1e-5 else Vector3.FORWARD
	CgFx.ring_warp(pos + d * 1.0, d, 2.6, p["main"], 0.42, 0.07)
	Vfx.shockwave(pos, -d, Color.WHITE.lerp(p["glow"] as Color, 0.5), 1.5)
	Vfx.dust(ground(pos) + Vector3.UP * 0.2, 12 if not Vfx.lite else 6, 7.0, 1.3)
	spark_burst(pos - d * 0.5, 2.0, 6, aw, 0.16)


## 冲锋路上的一小段（xb_rush.gd 每 0.04 秒左右调一次）：pos = 人，d = 去向，spd = 速度，lo = 贴地。
## 速度线（白芯电青、长度按速度）+ 脚下两侧往外甩的碎石 + 拳前一小道电弧
static func rush_step(pos: Vector3, d: Vector3, spd: float, lo: bool, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var side := d.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var L := clampf(spd * 0.16, 2.0, 6.0)
	for i in (2 if not Vfx.lite else 1):
		var o := side * randf_range(-1.3, 1.3) + Vector3.UP * randf_range(-0.5, 1.2)
		var s := Vfx._streak(pos + o - d * L * 0.6, d, p["glow"] if i == 0 else p["accent"], L, 0.07 if i == 0 else 0.04)
		Vfx._fade(s, Vector3(L * 1.3, 0.02, 1.0), 0.16)
	if lo:
		var g := ground(pos)
		for sgn: float in [-1.0, 1.0]:
			if randf() < 0.6:
				Vfx.debris(g + side * sgn * 0.8 + Vector3.UP * 0.15, (side * sgn * 0.8 + Vector3.UP * 0.9 - d * 0.3).normalized(),
						STONES_AW if aw else STONES, 2, 6.0, 0.9)
	if randf() < 0.5:
		var hp := pos + d * 1.0 + Vector3.UP * 0.4
		XbBolt.arc(hp, hp + d * randf_range(0.8, 1.6) + side * randf_range(-0.8, 0.8), 0.14, 0.1, aw)


## 冲锋每 5 米：一圈立着的破空（法线 = 去向）+ 贴地时两侧往外翻的尘浪
static func rush_ring(pos: Vector3, d: Vector3, lo: bool, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	if cam_d(pos) > 5.0:
		CgFx.ring_warp(pos + d * 1.2, d, 2.2, p["main"], 0.36, 0.055)
		if not Vfx.lite:
			CgFx.tear(pos + d * 0.8, d, 1.2, 2.6, 0.4)
	if lo:
		var g := ground(pos)
		var side := d.cross(Vector3.UP).normalized()
		Vfx.dust(g + side * 1.0 + Vector3.UP * 0.2, 4, 5.0, 1.0)
		Vfx.dust(g - side * 1.0 + Vector3.UP * 0.2, 4, 5.0, 1.0)


## 撞墙 / 急停 / 雷霆战车撞人的重砸：铁拳虚影砸下 + 平躺 + 立着的空间波动 + 石环 + 雷乱窜 + 冲击环。r = 判定半径，full = 雷爆
static func slam(pos: Vector3, d: Vector3, r: float, full: bool, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var dn := d.normalized() if d.length_squared() > 1e-5 else Vector3.FORWARD
	var g := ground(pos)
	var lo := pos.y - g.y < 3.0
	ghost_fist(pos - dn * 0.6 + Vector3.UP * 0.6, (dn + Vector3.DOWN * 0.4).normalized(), 1.6 if full else 1.3, 1.4, 0.34, aw)
	if cam_d(pos) > 4.0:
		CgFx.ring_warp(pos + dn * 0.6, dn, r * 1.1, p["main"], 0.42, 0.07)
	if lo:
		QiFx.wave(g + Vector3.UP * 0.2, r * 1.5, p["main"], 0.4, false, 0.06)
		HeroFx.block_ring(g + dn * 1.0, r * 0.6, STONES_AW if aw else STONES, 8 if not Vfx.lite else 5, 0.6, 1.1, 0.3)
		Vfx.ground_break(g + Vector3.UP * 0.05, 0.9 if full else 0.7, 2.0)
	Vfx.shockwave(pos, dn, Color.WHITE.lerp(p["glow"] as Color, 0.5), 1.6 if full else 1.3)
	Vfx.space_ring(pos, r, p["main"], 0.4, 0.06)
	spark_burst(pos, r * 1.2, 8 if full else 5, aw, 0.22 if full else 0.16)
	CgFx.needles(pos, (dn + Vector3.UP * 0.6).normalized(), 0, p["glow"], false, r * 1.2, 0.34, 0.1, 18)
	if full and cam_d(pos) > 9.0:
		# 雷爆：天上再劈一道（离镜头太近不劈：一根粗雷柱竖在镜头前就把画面劈成两半了）
		XbBolt.strike(pos + Vector3(randf_range(-1.0, 1.0), 12.0, randf_range(-1.0, 1.0)), pos, 0.7, 0.34, aw,
				{"lead": 0.05, "branches": 2, "halo": true, "glow": 1.0})
	elif full:
		spark_burst(pos + Vector3.UP * 0.5, r * 1.4, 6, aw, 0.2, 0.8)
	Vfx.flash_light(pos + Vector3.UP, p["glow"], 2.0, 10.0, 0.2)


## 雷霆冲锋（满雷 Q）路上留的雷痕：贴地一道折线电（1 秒）
static func rush_scar(a: Vector3, b: Vector3, aw: bool) -> void:
	if not ok():
		return
	XbBolt.strike(a + Vector3.UP * 0.2, b + Vector3.UP * 0.2, 0.42, 1.0, aw, {"rough": 0.08, "levels": 3, "flick": 3})


# ---------- R 天雷贯顶 ----------

## 天上劈一道雷到 at（满雷 R 的「九天雷殛」、终结的六道天雷）
static func sky_bolt(at: Vector3, aw: bool, w := 0.9) -> void:
	if not ok():
		return
	var p := pal(aw)
	var top := at + Vector3(randf_range(-1.5, 1.5), 16.0, randf_range(-1.5, 1.5))
	XbBolt.strike(top, at, w, 0.4, aw, {"lead": 0.08, "rough": 0.12, "levels": 5, "branches": 3, "halo": true, "glow": 1.0, "flick": 2})
	CgFx.needles(at + Vector3.UP * 0.15, Vector3.UP, 2, p["glow"], false, 3.0, 0.3, 0.08, 14)
	QiFx.wave(at + Vector3.UP * 0.12, 3.2, p["main"], 0.32, false, 0.05)
	spark_burst(at + Vector3.UP * 0.3, 2.4, 5, aw, 0.18, 0.1)
	Vfx.flash_light(at + Vector3.UP * 1.5, p["glow"], 2.4, 11.0, 0.2)


## 砸落：拳从天上砸进地里 —— 平躺两层空间波动 + 立着的破空（法线朝上）+ 两圈拱起的石块 + 放射电 + 冲击环 + 裂纹。r = 判定半径
static func r_land(g: Vector3, r: float, full: bool, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	ghost_fist(g + Vector3.UP * 3.2, Vector3.DOWN, 2.0 if full else 1.6, 2.4, 0.3, aw)
	QiFx.wave(g + Vector3.UP * 0.2, r * 1.6, p["main"], 0.45, false, 0.07)
	QiFx.wave(g + Vector3.UP * 0.25, r * 1.05, p["main"], 0.32, false, 0.05, 0.08)
	CgFx.ring_warp(g + Vector3.UP * 0.3, Vector3.UP, r, p["main"], 0.4, 0.07)
	HeroFx.block_ring(g, r * 0.75, STONES_AW if aw else STONES, 10 if not Vfx.lite else 6, 0.65, 1.3, 0.35)
	if not Vfx.lite:
		var tw := Vfx.root.create_tween()
		tw.tween_interval(0.1)
		tw.tween_callback(func() -> void: HeroFx.block_ring(g, r * 1.15, STONES_AW if aw else STONES, 12, 0.5, 0.9, 0.3))
	var n := 6 if not Vfx.lite else 4
	for i in n:
		var a := TAU * float(i) / float(n) + randf_range(-0.25, 0.25)
		var o := Vector3(cos(a), 0.0, sin(a))
		XbBolt.strike(g + o * 0.5 + Vector3.UP * 0.2, g + o * r * randf_range(1.0, 1.3) + Vector3.UP * 0.15, 0.36, 0.32, aw,
				{"lead": 0.05, "rough": 0.15, "levels": 3, "flick": 1})
	CgFx.needles(g + Vector3.UP * 0.2, Vector3.UP, 0, p["glow"], false, r * 1.3, 0.36, 0.1, 20)
	Vfx.shockwave(g + Vector3.UP * 0.4, Vector3.UP, Color.WHITE.lerp(p["glow"] as Color, 0.5), 1.8)
	Vfx.ground_break(g + Vector3.UP * 0.05, 1.1 if full else 0.9, 2.5)
	Vfx.dust(g + Vector3.UP * 0.2, 12 if not Vfx.lite else 6, 7.0, 1.4)
	Vfx.flash_light(g + Vector3.UP * 1.5, p["glow"], 2.6, 12.0, 0.22)


# ---------- 吃下 / 觉醒 / 结束 ----------

## 吃下去：双拳一撞 —— 一圈往外荡的平躺波 + 拳上炸一把电 + 脚下一圈电弧往外爬
static func eat_burst(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var g := ground(c)
	var lo := c.y - g.y < 4.0
	QiFx.wave((g if lo else c - Vector3.UP * 0.8) + Vector3.UP * 0.2, 4.5, p["main"], 0.42, false, 0.05)
	spark_burst(c + Vector3.UP * 0.1, 2.6, 8, aw, 0.18, 0.6)
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(p["glow"] as Color, 0.5), 1.2)
	if lo:
		for i in 5:
			var a := TAU * float(i) / 5.0 + randf() * 0.4
			var o := Vector3(cos(a), 0.0, sin(a))
			XbBolt.strike(g + o * 0.4 + Vector3.UP * 0.15, g + o * 3.6 + Vector3.UP * 0.12, 0.22, 0.28, aw, {"lead": 0.06, "rough": 0.18, "levels": 3, "flick": 1})
	Vfx.flash_light(c, p["glow"], 1.6, 8.0, 0.2)


## 觉醒开场：r 米一圈电环往外推（立着 + 平躺的空间波动 + 一圈天雷落在环上）
static func awk_ring(c: Vector3, r: float) -> void:
	if not ok():
		return
	var p := pal(true)
	var g := ground(c)
	var lo := c.y - g.y < 4.0
	QiFx.wave((g if lo else c - Vector3.UP * 0.8) + Vector3.UP * 0.2, r * 1.2, p["main"], 0.45, false, 0.07)
	CgFx.ring_warp(c, Vector3.UP, r, p["main"], 0.45, 0.07)
	for i in (6 if not Vfx.lite else 3):
		var a := TAU * float(i) / 6.0
		var at := (g if lo else c) + Vector3(cos(a), 0.0, sin(a)) * r
		XbBolt.strike(at + Vector3(0.0, 9.0, 0.0), at, 0.4, 0.3, true, {"lead": 0.05 + 0.03 * float(i), "rough": 0.14, "levels": 4, "flick": 1})
	spark_burst(c, 3.0, 10, true, 0.2, 0.5)
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(p["glow"] as Color, 0.4), 1.8)


## 传承散去：几道电弧一闪、一小圈平躺波
static func end_fx(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	spark_burst(c, 1.6, 5, aw, 0.12, 0.6)
	QiFx.wave(c - Vector3.UP * 0.8, 2.6, pal(aw)["main"], 0.35, false, 0.03)


# ---------- 终结 九霄雷殛 ----------

## 冲天：身后一道竖着的雷柱（从地面到人）+ 脚下一圈立着朝上的破空
static func fin_up(c: Vector3, h: float) -> void:
	if not ok():
		return
	var p := pal(true)
	var g := ground(c)
	XbBolt.strike(g, c + Vector3.UP * h, 1.2, 0.9, true, {"lead": 0.3, "rough": 0.05, "levels": 5, "halo": true, "glow": 0.8, "flick": 3})
	CgFx.ring_warp(c + Vector3.UP * 1.0, Vector3.UP, 3.0, p["main"], 0.4, 0.07)
	QiFx.wave(g + Vector3.UP * 0.2, 6.0, p["main"], 0.5, false, 0.06)
	Vfx.dust(g + Vector3.UP * 0.2, 14 if not Vfx.lite else 7, 8.0, 1.5)


## 天上那一圈雷云（终结预警时挂在落点上空 h 米）：平躺的墨赤圆盘 + 圈上一圈电弧，dur 秒后淡掉
static func storm_cloud(g: Vector3, h: float, r: float, dur: float) -> void:
	if not ok():
		return
	var top := g + Vector3.UP * h
	var mi := MeshInstance3D.new()
	mi.mesh = _plane()
	var m := ring_mat(true, false)
	m.set_shader_parameter("width", 0.12)
	m.set_shader_parameter("fill", 0.22)
	m.set_shader_parameter("col_body", Color(0.3, 0.04, 0.03))
	m.set_shader_parameter("col_core", PAL_AW["glow"])
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = r + 2.0
	Vfx.root.add_child(mi)
	mi.global_position = top
	mi.scale = Vector3(r * 0.6, 1.0, r * 0.6)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r * 2.0, 1.0, r * 2.0), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "rotation:y", 2.5, dur + 0.3)
	# 镜头跟着人俯冲会从雷云里穿过去：离镜头近了就淡掉（不然一个大红圈糊满屏）
	var wr: WeakRef = weakref(mi)
	tw.tween_method(func(k: float) -> void:
		var o: Variant = wr.get_ref()
		if o == null or not is_instance_valid(o):
			return
		var near := clampf((cam_d((o as Node3D).global_position) - r * 0.8) / 8.0, 0.0, 1.0)
		m.set_shader_parameter("alpha", near * (1.0 - smoothstep(0.85, 1.0, k))), 0.0, 1.0, dur + 0.3)
	tw.chain().tween_callback(mi.queue_free)
	var tw2 := mi.create_tween()
	for i in int(dur / 0.1):
		tw2.tween_interval(0.1)
		tw2.tween_callback(func() -> void:
			var a0 := randf() * TAU
			var a1 := a0 + randf_range(0.8, 2.0)
			XbBolt.arc(top + Vector3(cos(a0), 0.0, sin(a0)) * r * randf_range(0.3, 1.0), top + Vector3(cos(a1), -0.4, sin(a1)) * r * randf_range(0.3, 1.0), 0.3, 0.16, true))


## 铁雷流星砸落：最大的一下（同化龙神龙降世的堆法）—— 两层平躺波动 + 平躺 ring_warp + 两圈石环 + 六道天雷 + 放射电 + 针 + 冲击环 + 裂纹 + 空间裂缝
static func fin_land(g: Vector3, r: float) -> void:
	if not ok():
		return
	var p := pal(true)
	ghost_fist(g + Vector3.UP * 5.0, Vector3.DOWN, 3.4, 4.2, 0.4, true)
	QiFx.wave(g + Vector3.UP * 0.2, r * 2.6, p["main"], 0.55, false, 0.08)
	QiFx.wave(g + Vector3.UP * 0.25, r * 1.7, p["main"], 0.4, false, 0.06, 0.1)
	CgFx.ring_warp(g + Vector3.UP * 0.4, Vector3.UP, r * 1.6, p["main"], 0.5, 0.08)
	HeroFx.block_ring(g, r * 0.8, STONES_AW, 12 if not Vfx.lite else 7, 0.8, 1.6, 0.4)
	var tw := Vfx.root.create_tween()
	tw.tween_interval(0.1)
	tw.tween_callback(func() -> void: HeroFx.block_ring(g, r * 1.35, STONES_AW, 14 if not Vfx.lite else 8, 0.6, 1.1, 0.35))
	for i in 6:
		var a := TAU * float(i) / 6.0 + randf_range(-0.2, 0.2)
		var at := g + Vector3(cos(a), 0.0, sin(a)) * r * randf_range(0.9, 1.3)
		var tw2 := Vfx.root.create_tween()
		tw2.tween_interval(0.06 * float(i))
		tw2.tween_callback(func() -> void: sky_bolt(Vector3(at.x, floor_at(at.x, at.z), at.z), true, 0.7))
	for i in 8:
		var a2 := TAU * float(i) / 8.0
		var o := Vector3(cos(a2), 0.0, sin(a2))
		XbBolt.strike(g + o + Vector3.UP * 0.2, g + o * r * 1.7 + Vector3.UP * 0.15, 0.5, 0.4, true, {"lead": 0.08, "rough": 0.14, "levels": 4, "flick": 2})
	CgFx.needles(g + Vector3.UP * 0.2, Vector3.UP, 0, p["glow"], false, r * 1.6, 0.42, 0.12, 24)
	CgFx.needles(g + Vector3.UP * 0.2, Vector3.UP, 2, p["accent"], false, r * 1.4, 0.36, 0.1, 20)
	Vfx.shockwave(g + Vector3.UP * 0.5, Vector3.UP, Color.WHITE.lerp(p["glow"] as Color, 0.4), 2.6)
	Vfx.ground_break(g + Vector3.UP * 0.05, 1.6, 3.0)
	Vfx.dust(g + Vector3.UP * 0.2, 18 if not Vfx.lite else 9, 9.0, 1.8)
	if not Vfx.lite:
		Vfx.space_crack(g + Vector3.UP * 1.5, p["main"], 4.0, 5, 0.5, 0.4)
	Vfx.flash_light(g + Vector3.UP * 2.0, p["glow"], 3.2, 18.0, 0.3)


# ---------- 漫画冲击帧（只给本机的终结；manga_frame 在觉醒演出里已经编过）----------

static func manga(center_world: Vector3, dur := 0.2) -> void:
	var zp: GDScript = load("res://scripts/inherit/zhusha_pilidan/zp_fx.gd")
	if zp != null:
		zp.call("manga", center_world, dur)


# ---------- 预热 ----------

## 新材质组合各摆一份：铁拳虚影两套配色、预警圈、雷带子（法诀的 fj_bolt 着色器在法诀预热里编过，这里再摆一份兜底）
static func warm_nodes() -> Array:
	var out: Array = []
	if not HeroFx.ok():
		return out
	for aw: bool in [false, true]:
		var g := MeshInstance3D.new()
		g.mesh = gauntlet_mesh()
		g.material_override = ghost_mat(aw, 1.0)
		g.scale = Vector3.ONE * 0.3
		out.append(g)
	var r := MeshInstance3D.new()
	r.mesh = _plane()
	r.material_override = ring_mat(false, false)
	r.scale = Vector3(0.5, 1.0, 0.5)
	out.append(r)
	var bm := ShaderMaterial.new()
	bm.shader = XbBolt.SHADER
	var bq := MeshInstance3D.new()
	bq.mesh = _plane()
	bq.material_override = bm
	bq.scale = Vector3.ONE * 0.2
	out.append(bq)
	return out
