extends RefCounted
## 白枭驭风的画面库（2026-12-02；本机 kit 和远端 remote_fx 都调这里的静态函数，只管画、不判伤害）。
## 统一动漫渲染风、先复用（_tasks/vfx/传承特效手册.md）：
##   · 羽 / 风刃：苍鸿刀光的 blade_wave.gdshader（刃线白 → 雪白羽身 → 棕褐暗部 + 墨边，三层硬色阶；羽身上的碎丝顺着羽毛飞 = 风从羽间穿过），
##     羽毛网格是这里搭的（一片收尖的长羽）；风刃用 CgFx.crescent 新月网格配本传承的三色
##   · 风柱：旋风破罡的 xp_wind 龙卷节点（风带 + 很淡的外壳，硬切 alpha、墨线），换成雪白 / 冷白风 + 棕褐暗部（夜枭：月银 + 夜蓝）
##   · 巨枭虚影：熔岩崩拳的 rb_ghost 虚影着色器（用户 12-02「不要用实体建模，都用虚影」），换成雪白轮廓 + 棕褐身 + 冷白脉，网格是这里拼的枭形
##   · 预警：朱砂的 zp_ring 圈（墨边 + 琥珀环 + 白芯线）+ 地上一只越来越大的墨色枭影（剪影网格，只画落点）
##   · 空间波动 CgFx.ring_warp / QiFx.wave / Vfx.space_ring、气浪弧 CgFx.tear、针 CgFx.needles、破坏 HeroFx.block_ring / Vfx.ground_break
## 颜色都是常量（source_color 着色器参数），网页兼容渲染器和桌面一样。故意不写 class_name。

const HeroFx := preload("res://scripts/hero_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const WAVE := preload("res://shaders/blade_wave.gdshader")
const SH_GHOST := preload("res://assets/inherit/rongyan_bengquan/rb_ghost.gdshader")
const SH_GHOST_DEPTH := preload("res://assets/inherit/rongyan_bengquan/rb_ghost_depth.gdshader")
const SH_RING := preload("res://scripts/inherit/zhusha_pilidan/zp_ring.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")

## lo 棕褐斑（暗部）· hi 雪白（本色）· glow 风的冷白 · accent 琥珀眼 · ink 墨线 · main 波动 / 冲击环主色
const PAL := {"lo": Color(0.3, 0.2, 0.12), "hi": Color(0.96, 0.95, 0.92), "glow": Color(0.85, 0.92, 1.0), "accent": Color(1.0, 0.66, 0.15),
	"ink": Color(0.08, 0.05, 0.03), "main": Color(0.78, 0.88, 1.0), "wind_lo": Color(0.62, 0.52, 0.42)}
const PAL_AW := {"lo": Color(0.12, 0.14, 0.24), "hi": Color(0.72, 0.78, 0.9), "glow": Color(0.82, 0.9, 1.0), "accent": Color(1.0, 0.78, 0.25),
	"ink": Color(0.03, 0.04, 0.08), "main": Color(0.6, 0.72, 1.0), "wind_lo": Color(0.32, 0.38, 0.6)}
const STONES := [Color(0.42, 0.4, 0.37), Color(0.26, 0.24, 0.22), Color(0.55, 0.52, 0.47)]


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


static func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, floor_at(p.x, p.z), p.z)


static func cam_d(p: Vector3) -> float:
	if not HeroFx.ok():
		return 99.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else 99.0


static func _flat(v: Vector3, fb := Vector3.FORWARD) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-5 else fb


# ---------- 羽毛（blade_wave 着色器，本传承三色）----------

## 一片长羽：沿 +X 从羽根 0 到羽尖 1（UV.x），横向 Z 从内缘（UV.y 0，棕褐）到外缘（UV.y 1，白刃线 + 墨边）；中段最宽、两头收尖
static func feather_mesh() -> ArrayMesh:
	var key := "by2_feather"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	var rows: Array = []
	for i in n + 1:
		var u := float(i) / float(n)
		var w := 0.34 * pow(sin(PI * clampf(u * 0.92 + 0.04, 0.0, 1.0)), 0.7) * (0.55 + 0.45 * u)
		var bend := 0.06 * sin(u * PI)       # 羽毛往外缘那边微微弯
		rows.append([Vector3(u, 0.0, -w * 0.35 + bend), Vector3(u, 0.0, w * 0.65 + bend), u])
	for i in n:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		var quad := [[a[0], Vector2(a[2], 0.0)], [b[0], Vector2(b[2], 0.0)], [b[1], Vector2(b[2], 1.0)],
			[a[0], Vector2(a[2], 0.0)], [b[1], Vector2(b[2], 1.0)], [a[1], Vector2(a[2], 1.0)]]
		for q: Array in quad:
			st.set_normal(Vector3.UP)
			st.set_uv(q[1])
			st.add_vertex(q[0])
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


## 羽 / 风刃的材质：dark_k 越大暗部越棕（翅膀根部的斑），ink = 勾边
static func feather_mat(aw: bool, flow := 2.0, ink := 0.8) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = WAVE
	m.set_shader_parameter("col_edge", Color.WHITE if not aw else p["glow"])
	m.set_shader_parameter("col_body", p["hi"])
	m.set_shader_parameter("col_dark", p["lo"])
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("ink", ink)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("alpha", 1.0)
	return m


static func set_feather_pal(m: ShaderMaterial, aw: bool) -> void:
	var p := pal(aw)
	m.set_shader_parameter("col_edge", Color.WHITE if not aw else p["glow"])
	m.set_shader_parameter("col_body", p["hi"])
	m.set_shader_parameter("col_dark", p["lo"])


## 一片羽毛的朝向：x = 羽轴（羽根 → 羽尖），n = 羽面的法线
static func feather_basis(x: Vector3, n: Vector3, length: float) -> Basis:
	var xx := x.normalized() if x.length_squared() > 1e-6 else Vector3.RIGHT
	var zz := xx.cross(n)
	if zz.length_squared() < 1e-6:
		zz = xx.cross(Vector3.UP if absf(xx.y) < 0.9 else Vector3.RIGHT)
	zz = zz.normalized()
	var yy := zz.cross(xx).normalized()
	return Basis(xx * length, yy * length, zz * length)


## 一把散开飘落的羽毛（命中 / 吃下 / 风柱）：n 片，从 c 往四周 spread 米甩开、边转边落、淡掉
static func feathers(c: Vector3, n: int, spread: float, aw: bool, size := 0.45, up := 2.0) -> void:
	if not ok():
		return
	var m := n if not Vfx.lite else maxi(2, n / 2)
	for i in m:
		var mi := MeshInstance3D.new()
		mi.mesh = feather_mesh()
		var mat := feather_mat(aw, 3.0, 0.7)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Vfx.root.add_child(mi)
		var a := randf() * TAU
		var dir := Vector3(cos(a), randf_range(0.2, 1.0), sin(a)).normalized()
		var s := size * randf_range(0.7, 1.2)
		var b0 := feather_basis(dir, Vector3(randf_range(-1, 1), 1.0, randf_range(-1, 1)), s)
		mi.global_transform = Transform3D(b0, c)
		var to := c + dir * spread * randf_range(0.6, 1.1) + Vector3.UP * up * randf_range(0.3, 1.0)
		var dur := randf_range(0.7, 1.1)
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "global_position", to, dur * 0.4).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "global_position:y", to.y - 1.6, dur * 0.6).set_delay(dur * 0.4).set_ease(Tween.EASE_IN)
		tw.tween_property(mi, "rotation", mi.rotation + Vector3(randf_range(-4, 4), randf_range(-6, 6), randf_range(-4, 4)), dur)
		tw.tween_property(mat, "shader_parameter/age", 1.0, dur * 0.5).set_delay(dur * 0.5)
		tw.chain().tween_callback(mi.queue_free)


# ---------- 风刃（E）----------

## 一道往前飞的新月风刃（CgFx.crescent 网格 + 本传承三色）：从 center 朝 fwd 飞 dist 米，边飞边胀、内缘先碎
static func wind_blade(center: Vector3, fwd: Vector3, swing: Vector3, radius: float, dist: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var b := CgFx.arc_basis(fwd, swing)
	var m := CgFx.wave_mat([Color.WHITE, p["glow"], p["lo"]], 0.85, 6.0)
	var mi := MeshInstance3D.new()
	mi.mesh = CgFx.crescent(150, 1)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.root.add_child(mi)
	var f := fwd.normalized()
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * radius * 0.6), center)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.scaled(Vector3.ONE * radius * 1.2), center + f * dist), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## E 风翼：双翼往前一扇 —— 三道新月风刃（扇形 ±22°、飞 10 米）+ 身前一圈立着的破空 + 两片气浪弧 + 一把往前的针 + 往下压的一圈平躺波（自己往上蹿的反推）
static func gust(pos: Vector3, fwd: Vector3, aw: bool, reach := 10.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	var f := fwd.normalized() if fwd.length_squared() > 1e-5 else Vector3.FORWARD
	var side := f.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var up := side.cross(f).normalized()
	for k: int in [-1, 0, 1]:
		var d := f.rotated(up, deg_to_rad(22.0 * float(k)))
		var sw := (side * (1.0 if k >= 0 else -1.0) + up * 0.35 * float(k)).normalized() if k != 0 else side
		wind_blade(pos + d * 1.2, d, sw, 2.2 if k == 0 else 1.7, reach - 1.0, 0.3, aw)
	if cam_d(pos) > 4.0:
		CgFx.ring_warp(pos + f * 1.6, f, 2.4, p["main"], 0.36, 0.06)
	CgFx.tear(pos + f * 1.2, f, 1.4, 3.4, 0.4)
	CgFx.needles(pos + f * 0.8, f, 3, p["glow"], false, reach * 0.7, 0.32, 0.08, 14)
	QiFx.wave(pos - Vector3.UP * 1.2, 3.6, p["main"], 0.32, false, 0.05)
	feathers(pos - f * 0.3 + Vector3.UP * 0.3, 5, 2.2, aw, 0.4, 1.0)


# ---------- 枭影 / 枭眼（预警）----------

static func ring_mat(aw: bool) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_RING
	m.set_shader_parameter("mode", 0)
	m.set_shader_parameter("billboard", false)
	m.set_shader_parameter("col_core", Color.WHITE)
	m.set_shader_parameter("col_body", p["accent"])
	m.set_shader_parameter("col_ink", p["ink"])
	m.set_shader_parameter("width", 0.06)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("fill", 0.03)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("blink", 0.0)
	m.render_priority = 1
	return m


static func _plane() -> PlaneMesh:
	if Vfx.root.has_meta("by2_plane"):
		return Vfx.root.get_meta("by2_plane")
	var q := PlaneMesh.new()
	q.size = Vector2(1.0, 1.0)
	Vfx.root.set_meta("by2_plane", q)
	return q


## 枭形剪影（平躺在 XZ 上、头朝 −Z，翼展 1 米）：身子 + 两翼（三层羽尖的锯齿后缘）+ 尾
static func shadow_mesh() -> ArrayMesh:
	var key := "by2_shadow"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris: Array = [
		# 身子（菱形）
		[Vector2(0.0, -0.3), Vector2(0.09, -0.05), Vector2(-0.09, -0.05)], [Vector2(0.09, -0.05), Vector2(0.0, 0.22), Vector2(-0.09, -0.05)],
		# 尾
		[Vector2(-0.07, 0.15), Vector2(0.07, 0.15), Vector2(0.0, 0.34)],
		# 耳羽
		[Vector2(-0.07, -0.24), Vector2(-0.03, -0.27), Vector2(-0.08, -0.34)], [Vector2(0.07, -0.24), Vector2(0.08, -0.34), Vector2(0.03, -0.27)],
	]
	for sgn: float in [-1.0, 1.0]:
		# 翼：前缘一条直线，后缘三根锯齿羽尖
		var root_f := Vector2(0.07 * sgn, -0.14)
		var root_b := Vector2(0.07 * sgn, 0.06)
		var tip := Vector2(0.5 * sgn, -0.08)
		tris.append([root_f, tip, root_b])
		var p1 := Vector2(0.38 * sgn, 0.08)
		var p2 := Vector2(0.26 * sgn, 0.12)
		tris.append([tip, Vector2(0.44 * sgn, 0.06), Vector2(0.34 * sgn, -0.02)])
		tris.append([Vector2(0.34 * sgn, -0.02), p1, Vector2(0.24 * sgn, -0.0)])
		tris.append([Vector2(0.24 * sgn, -0.0), p2, root_b])
	for t: Array in tris:
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		var c: Vector2 = t[2]
		# 按绕序统一成朝上
		var cross := (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
		var order := [a, b, c] if cross < 0.0 else [a, c, b]
		for v: Vector2 in order:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(v.x, 0.0, v.y))
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


## 地上的枭影（落点预警，半径 r = 判定半径）：墨色枭形剪影 dur 秒里从小长大（扑得越近越大），外面一圈琥珀预警圈（引信烧完 = 扑到）
static func shadow(g: Vector3, r: float, dur: float, face: Vector3, aw: bool) -> Node3D:
	if not ok():
		return null
	var p := pal(aw)
	var holder := Node3D.new()
	holder.name = "ByShadow"
	Vfx.root.add_child(holder)
	holder.global_position = g + Vector3.UP * 0.09
	var sh := MeshInstance3D.new()
	sh.mesh = shadow_mesh()
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.disable_fog = true
	sm.albedo_color = Color((p["ink"] as Color).r, (p["ink"] as Color).g, (p["ink"] as Color).b, 0.62)
	sh.material_override = sm
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(sh)
	var f := _flat(face, Vector3.FORWARD)
	sh.basis = Basis.looking_at(f, Vector3.UP)
	var span := r * 2.3
	sh.scale = Vector3.ONE * span * 0.35
	var rg := MeshInstance3D.new()
	rg.mesh = _plane()
	var rm := ring_mat(aw)
	rg.material_override = rm
	rg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rg.extra_cull_margin = r + 1.0
	holder.add_child(rg)
	rg.position = Vector3.UP * 0.01
	rg.scale = Vector3(r * 2.0, 1.0, r * 2.0)
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(sh, "scale", Vector3.ONE * span, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(sm, "albedo_color:a", 0.85, dur)
	tw.tween_property(rm, "shader_parameter/progress", 1.0, dur)
	tw.tween_method(func(x: float) -> void: rm.set_shader_parameter("blink", 0.5 + 0.5 * sin(x * 36.0)), 0.0, dur, dur)
	tw.chain().tween_property(sm, "albedo_color:a", 0.0, 0.15)
	tw.parallel().tween_property(rm, "shader_parameter/alpha", 0.0, 0.15)
	tw.chain().tween_callback(holder.queue_free)
	return holder


## 枭眼印（R 盯住的那一下，挂在被盯的人头顶，他自己看得见）：两颗琥珀菱形眼 + 墨边，眯着 → 睁圆，dur 秒后一闪没了。
## follow = 跟着这个节点走（本机跟目标；远端跟被盯的自己）
static func eye_mark(pos: Vector3, dur: float, aw: bool, follow: Node3D = null) -> Node3D:
	if not ok():
		return null
	var p := pal(aw)
	var holder := Node3D.new()
	holder.name = "ByEye"
	Vfx.root.add_child(holder)
	holder.global_position = pos
	for sgn: float in [-1.0, 1.0]:
		for layer in 2:
			var mi := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.62, 0.62) if layer == 0 else Vector2(0.44, 0.44)
			mi.mesh = q
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m.disable_fog = true
			m.no_depth_test = true
			m.render_priority = 3 + layer
			m.albedo_color = p["ink"] if layer == 0 else p["accent"]
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mi)
			mi.position = Vector3(0.42 * sgn, 0.0, 0.0)
			mi.rotation.z = PI * 0.25
			mi.scale = Vector3(1.0, 0.3, 1.0)
			var tw := mi.create_tween()
			tw.tween_property(mi, "scale", Vector3(1.0, 1.0, 1.0), dur * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var wr: WeakRef = weakref(follow) if follow != null else null
	var tw2 := holder.create_tween()
	tw2.tween_method(func(_x: float) -> void:
		if wr != null:
			var o: Variant = wr.get_ref()
			if o != null and is_instance_valid(o):
				var on := o as Node3D
				var c: Vector3 = on.call("center") if on.has_method("center") else on.global_position + Vector3.UP
				holder.global_position = c + Vector3.UP * 2.1, 0.0, 1.0, dur)
	tw2.tween_property(holder, "scale", Vector3.ONE * 1.6, 0.1)
	tw2.tween_callback(holder.queue_free)
	Vfx.glint(pos, p["accent"], 0.8)
	return holder


# ---------- 俯冲 / 扑击落地 ----------

## 扑到落点：smash = 势 ≥ 0.6 的砸地（往下打飞、小坑、石环、裂纹）。三道爪痕（墨底 + 白 + 琥珀芯）+ 平躺 / 立着的空间波动 + 针 + 一把羽毛
static func pounce(g: Vector3, d: Vector3, r: float, smash: bool, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var f := _flat(d, Vector3.FORWARD)
	var side := f.cross(Vector3.UP).normalized()
	for k: int in [-1, 0, 1]:
		var c := g + Vector3.UP * 0.12 + side * 0.55 * float(k)
		Vfx._stroke(c - f * 1.6, c + f * 1.6, p["ink"], 0.42, 0.18, 0.3)
		Vfx._stroke(c - f * 1.5, c + f * 1.5, Color.WHITE, 0.2, 0.14, 0.3)
		Vfx._stroke(c - f * 1.3, c + f * 1.3, p["accent"], 0.07, 0.1, 0.24)
	QiFx.wave(g + Vector3.UP * 0.2, r * 1.4, p["main"], 0.4, false, 0.06)
	if cam_d(g) > 4.0:
		CgFx.ring_warp(g + Vector3.UP * 0.3, Vector3.UP, r, p["main"], 0.36, 0.06)
	CgFx.needles(g + Vector3.UP * 0.2, Vector3.UP, 0, p["glow"], false, r * 1.2, 0.32, 0.09, 16)
	Vfx.space_ring(g + Vector3.UP * 1.0, r * 0.8, p["main"], 0.36, 0.05)
	feathers(g + Vector3.UP * 0.8, 7, 2.6, aw, 0.45, 2.2)
	Vfx.dust(g + Vector3.UP * 0.2, 8 if not Vfx.lite else 4, 5.0, 1.1)
	if smash:
		HeroFx.block_ring(g, r * 0.7, STONES, 10 if not Vfx.lite else 6, 0.6, 1.2, 0.35)
		Vfx.ground_break(g + Vector3.UP * 0.05, 0.9, 2.0)
		Vfx.shockwave(g + Vector3.UP * 0.3, Vector3.UP, Color.WHITE.lerp(p["main"] as Color, 0.4), 1.6)
	else:
		Vfx.shockwave(g + Vector3.UP * 0.3, Vector3.UP, Color.WHITE.lerp(p["main"] as Color, 0.4), 1.0)


# ---------- 巨枭虚影（R / 终结；借 rb_ghost，换雪白 + 棕褐）----------

static func ghost_mat(aw: bool, unit := 1.0, body_a := 0.3) -> ShaderMaterial:
	var dm := ShaderMaterial.new()
	dm.shader = SH_GHOST_DEPTH
	dm.set_shader_parameter("alpha", 1.0)
	dm.set_shader_parameter("near_fade", Vector2(2.5, 6.0))
	dm.render_priority = 1
	var m := ShaderMaterial.new()
	m.shader = SH_GHOST
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("flash", 0.0)
	m.set_shader_parameter("body_a", body_a)
	m.set_shader_parameter("unit", unit)
	m.set_shader_parameter("flow_dir", Vector2(0.0, 1.0))
	m.set_shader_parameter("near_fade", Vector2(2.5, 6.0))
	m.render_priority = 2
	dm.next_pass = m
	var p := pal(aw)
	m.set_shader_parameter("col_hot", Color.WHITE)
	m.set_shader_parameter("col_lava", p["glow"])
	m.set_shader_parameter("col_deep", (p["lo"] as Color).lerp(p["hi"] as Color, 0.25))
	m.set_shader_parameter("col_ink", p["ink"])
	return dm


static func set_ghost(dm: ShaderMaterial, key: String, v: Variant) -> void:
	if dm == null:
		return
	if key == "alpha" or key == "near_fade":
		dm.set_shader_parameter(key, v)
	var m := dm.next_pass as ShaderMaterial
	if m != null:
		m.set_shader_parameter(key, v)


static func _box(st: SurfaceTool, c: Vector3, s: Vector3, b := Basis.IDENTITY) -> void:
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
		var n: Vector3 = b * (f[0] as Vector3)
		var q: Array = f[1]
		for idx: int in [0, 2, 1, 0, 3, 2]:
			st.set_normal(n)
			st.add_vertex(c + b * (q[idx] as Vector3))


## 枭形（单位：翼展约 1 米，头朝 −Z、翼平展）：圆胖的身子、大圆头 + 两撮耳羽、展开的两翼（三节往外收窄、翼尖往下垂）、扇形尾
static func owl_mesh() -> ArrayMesh:
	var key := "by2_owl"
	if Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0.0, 0.0, 0.02), Vector3(0.2, 0.16, 0.3))
	_box(st, Vector3(0.0, 0.03, -0.18), Vector3(0.19, 0.17, 0.15))
	_box(st, Vector3(-0.065, 0.13, -0.2), Vector3(0.04, 0.08, 0.04), Basis(Vector3.BACK, 0.35))
	_box(st, Vector3(0.065, 0.13, -0.2), Vector3(0.04, 0.08, 0.04), Basis(Vector3.BACK, -0.35))
	_box(st, Vector3(0.0, -0.01, 0.24), Vector3(0.16, 0.03, 0.16), Basis(Vector3.RIGHT, 0.12))
	for sgn: float in [-1.0, 1.0]:
		_box(st, Vector3(0.17 * sgn, 0.03, -0.02), Vector3(0.18, 0.035, 0.2), Basis(Vector3.BACK, -0.08 * sgn))
		_box(st, Vector3(0.32 * sgn, 0.02, 0.0), Vector3(0.16, 0.03, 0.17), Basis(Vector3.BACK, 0.04 * sgn) * Basis(Vector3.UP, 0.12 * sgn))
		_box(st, Vector3(0.45 * sgn, -0.01, 0.03), Vector3(0.13, 0.025, 0.13), Basis(Vector3.BACK, 0.16 * sgn) * Basis(Vector3.UP, 0.25 * sgn))
	var m := st.commit()
	Vfx.root.set_meta(key, m)
	return m


## 一只巨枭虚影（翼展 span 米）：返回节点（调用方摆位置 / 朝向；fade_out 淡掉删）
static func owl(at: Vector3, face: Vector3, span: float, aw: bool) -> MeshInstance3D:
	if not ok():
		return null
	var m := ghost_mat(aw, span, 0.4)
	set_ghost(m, "flash", 0.6)
	var mi := MeshInstance3D.new()
	mi.name = "ByOwl"
	mi.mesh = owl_mesh()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = span
	Vfx.root.add_child(mi)
	var f := face.normalized() if face.length_squared() > 1e-5 else Vector3.FORWARD
	var up := Vector3.UP if absf(f.dot(Vector3.UP)) < 0.95 else Vector3.BACK
	mi.global_transform = Transform3D(Basis.looking_at(f, up).scaled(Vector3.ONE * span * 0.2), at)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * span, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return mi


static func owl_fade(mi: Node3D, dur := 0.35) -> void:
	if mi == null or not is_instance_valid(mi):
		return
	var m := (mi as MeshInstance3D).material_override as ShaderMaterial
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", mi.scale * 1.25, dur)
	tw.tween_method(func(v: float) -> void: set_ghost(m, "alpha", v), 1.0, 0.0, dur)
	tw.chain().tween_callback(mi.queue_free)


# ---------- 风柱（借旋风破罡的 xp_wind 龙卷节点，换本传承配色）----------

static func column(g: Vector3, r: float, h: float, dur: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var xw: GDScript = load("res://scripts/inherit/xuanfeng_pogang/xp_wind.gd")
	if xw == null:
		return null
	var w: Node3D = xw.call("make", h, r * 0.85, r * 1.05, aw, 2)
	w.name = "ByColumn"
	Vfx.root.add_child(w)
	w.global_position = g
	var p := pal(aw)
	for m: Variant in (w.get("_mats") as Array):
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("col_hi", Color.WHITE)
		sm.set_shader_parameter("col_mid", p["glow"])
		sm.set_shader_parameter("col_lo", p["wind_lo"])
		sm.set_shader_parameter("col_ink", p["ink"])
		# 自己在柱里螺旋上升时镜头也在柱里：离镜头近的那半圈风带淡掉（按柱的粗细给），看到的是一条风的隧道、不是满屏风带
		sm.set_shader_parameter("near_fade", Vector2(maxf(r * 0.9, 2.5), maxf(r * 2.0, 6.0)))
	w.call("grow", 0.35)
	var tw := w.create_tween()
	tw.tween_interval(maxf(dur - 0.45, 0.05))
	tw.tween_callback(func() -> void: w.call("fade", 0.45))
	# 成形那一下：地上往里卷的平躺波 + 风线往里收 + 一圈羽毛被卷起来
	QiFx.wave(g + Vector3.UP * 0.15, r * 1.3, p["main"], 0.35, true, 0.05)
	CgFx.ring_warp(g + Vector3.UP * 0.3, Vector3.UP, r * 1.1, p["main"], 0.4, 0.06)
	CgFx.needles(g + Vector3.UP * 0.1, Vector3.UP, 2, p["glow"], false, r, 0.35, 0.07, 14)
	feathers(g + Vector3.UP * 1.0, 6, r * 0.8, aw, 0.5, h * 0.4)
	return w


## 被风柱托起来的那一下（敌人）：一圈往上的针 + 羽毛
static func lift(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	CgFx.needles(pos, Vector3.UP, 3, p["glow"], false, 3.0, 0.32, 0.08, 10)
	Vfx.space_ring(pos, 1.4, p["main"], 0.3, 0.04)
	feathers(pos, 3, 1.2, aw, 0.35, 2.5)


## 自己在风柱里往上螺旋：一圈往上卷的风刃弧 + 羽毛（kit 每 0.12 秒调一次）
static func spiral_puff(pos: Vector3, ang: float, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var o := Vector3(cos(ang), 0.0, sin(ang))
	var tan := Vector3(-o.z, 0.35, o.x).normalized()
	var s := Vfx._streak(pos + o * 1.2, tan, p["glow"], 2.2, 0.08)
	Vfx._fade(s, Vector3(3.0, 0.02, 1.0), 0.22)
	if randf() < 0.35:
		feathers(pos + o * 0.8, 1, 1.0, aw, 0.35, 1.5)


# ---------- 吃下 / 觉醒 / 结束 ----------

static func eat_burst(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var g := ground(c)
	var lo := c.y - g.y < 4.0
	QiFx.wave((g if lo else c - Vector3.UP * 0.8) + Vector3.UP * 0.2, 4.5, p["main"], 0.42, false, 0.05)
	CgFx.ring_warp(c, Vector3.UP, 2.6, p["main"], 0.36, 0.05)
	feathers(c + Vector3.UP * 0.3, 10, 3.0, aw, 0.5, 2.0)
	Vfx.glint(c + Vector3.UP * 0.6, p["accent"], 1.1)


## 觉醒开场：一声长啸 —— r 米风环往外荡（平躺 + 立着的空间波动 + 一圈往外飞的风刃 + 羽毛）
static func awk_ring(c: Vector3, r: float) -> void:
	if not ok():
		return
	var p := pal(true)
	var g := ground(c)
	var lo := c.y - g.y < 4.0
	QiFx.wave((g if lo else c - Vector3.UP * 0.8) + Vector3.UP * 0.2, r * 1.2, p["main"], 0.45, false, 0.07)
	CgFx.ring_warp(c, Vector3.UP, r, p["main"], 0.45, 0.07)
	for i in (6 if not Vfx.lite else 4):
		var a := TAU * float(i) / 6.0
		var d := Vector3(cos(a), 0.0, sin(a))
		wind_blade(c + d * 0.8, d, Vector3.UP.cross(d), 2.0, r - 1.0, 0.36, true)
	feathers(c, 12, r * 0.6, true, 0.55, 2.0)
	Vfx.shockwave(c, Vector3.UP, Color.WHITE.lerp(p["main"] as Color, 0.4), 1.8)


static func end_fx(c: Vector3, aw: bool) -> void:
	if not ok():
		return
	feathers(c + Vector3.UP * 0.3, 8, 2.0, aw, 0.45, 1.0)
	QiFx.wave(c - Vector3.UP * 0.8, 2.6, pal(aw)["main"], 0.35, false, 0.03)


## 终结砸落：最大的一下（同化龙神龙降世的堆法）—— 两层平躺波动 + 平躺 ring_warp + 两圈石环 + 一圈往外卷的风墙（xp_wind 横着一圈风刃）+ 针 + 冲击环 + 裂纹 + 羽毛雨
static func fin_slam(g: Vector3, r: float) -> void:
	if not ok():
		return
	var p := pal(true)
	QiFx.wave(g + Vector3.UP * 0.2, r * 2.6, p["main"], 0.55, false, 0.08)
	QiFx.wave(g + Vector3.UP * 0.25, r * 1.7, p["main"], 0.4, false, 0.06, 0.1)
	CgFx.ring_warp(g + Vector3.UP * 0.4, Vector3.UP, r * 1.6, p["main"], 0.5, 0.08)
	HeroFx.block_ring(g, r * 0.8, STONES, 12 if not Vfx.lite else 7, 0.8, 1.6, 0.4)
	var tw := Vfx.root.create_tween()
	tw.tween_interval(0.1)
	tw.tween_callback(func() -> void: HeroFx.block_ring(g, r * 1.35, STONES, 14 if not Vfx.lite else 8, 0.6, 1.1, 0.35))
	# 风墙：一圈往外推的新月风刃（12 道）
	for i in (12 if not Vfx.lite else 7):
		var a := TAU * float(i) / 12.0
		var d := Vector3(cos(a), 0.12, sin(a)).normalized()
		wind_blade(g + Vector3.UP * 1.0 + d * 1.0, d, Vector3.UP.cross(d).normalized(), 2.6, r * 1.6, 0.5, true)
	for k: int in [-1, 0, 1]:
		var side := Vector3(1, 0, 0).rotated(Vector3.UP, 0.5 * float(k))
		Vfx._stroke(g + Vector3.UP * 0.12 - side * 4.0, g + Vector3.UP * 0.12 + side * 4.0, p["ink"], 0.7, 0.3, 0.4)
		Vfx._stroke(g + Vector3.UP * 0.12 - side * 3.8, g + Vector3.UP * 0.12 + side * 3.8, Color.WHITE, 0.32, 0.26, 0.4)
	CgFx.needles(g + Vector3.UP * 0.2, Vector3.UP, 0, p["glow"], false, r * 1.6, 0.42, 0.12, 24)
	CgFx.needles(g + Vector3.UP * 0.2, Vector3.UP, 2, Color.WHITE, false, r * 1.4, 0.36, 0.1, 20)
	Vfx.shockwave(g + Vector3.UP * 0.5, Vector3.UP, Color.WHITE.lerp(p["main"] as Color, 0.4), 2.6)
	Vfx.ground_break(g + Vector3.UP * 0.05, 1.6, 3.0)
	Vfx.dust(g + Vector3.UP * 0.2, 18 if not Vfx.lite else 9, 9.0, 1.8)
	feathers(g + Vector3.UP * 2.0, 16, r * 1.2, true, 0.6, 4.0)
	if not Vfx.lite:
		Vfx.space_crack(g + Vector3.UP * 1.5, p["main"], 4.0, 5, 0.5, 0.4)
	Vfx.flash_light(g + Vector3.UP * 2.0, p["glow"], 3.0, 18.0, 0.3)


static func manga(center_world: Vector3, dur := 0.2) -> void:
	var zp: GDScript = load("res://scripts/inherit/zhusha_pilidan/zp_fx.gd")
	if zp != null:
		zp.call("manga", center_world, dur)


# ---------- 预热 ----------

static func warm_nodes() -> Array:
	var out: Array = []
	if not HeroFx.ok():
		return out
	for aw: bool in [false, true]:
		var f := MeshInstance3D.new()
		f.mesh = feather_mesh()
		f.material_override = feather_mat(aw)
		f.scale = Vector3.ONE * 0.3
		out.append(f)
		var o := MeshInstance3D.new()
		o.mesh = owl_mesh()
		o.material_override = ghost_mat(aw, 1.0)
		o.scale = Vector3.ONE * 0.3
		out.append(o)
	var r := MeshInstance3D.new()
	r.mesh = _plane()
	r.material_override = ring_mat(false)
	r.scale = Vector3(0.5, 1.0, 0.5)
	out.append(r)
	var xw: GDScript = load("res://scripts/inherit/xuanfeng_pogang/xp_wind.gd")
	if xw != null and xw.has_method("warm_nodes"):
		out.append_array(xw.call("warm_nodes"))
	return out
