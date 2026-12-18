extends RefCounted
## 逐影飞星（2026-12-02，凡阶 · 武；设计 _tasks/inherit/zhuying_feixing/DESIGN.md §七）的公共画面：配色、飞星方块件、影位标记、影闪、X 斩、星落 / 流星雨、北斗开场。
## 本机（kit_zhuying_feixing.gd）和联机（remote_fx / look）共用，全是静态函数。做法照 _tasks/vfx/传承特效手册.md + inherit-forge「特效统一风格：动漫渲染风，先复用」：
##   · 飞星 = dragon_body._prism 拼的四角星（四片银刃 + 四片短暗刃 + 靛芯）+ dragon_half 着色器 + dragon_half_outline 墨线（化龙预热里编过），只换配色：
##     深靛刃根 → 星银刃身 → 刃尖发光（觉醒：深紫 → 白金星芒）。0.9 米，手机 6 米外读得出。
##   · 影子（影闪的出发 / 到达、千影步每一跳）= 动漫风的复用件：DragonFx._tear 墨靛气浪弧 + CgFx.needles 针芒 / 速度线 + QiFx.wave 收气 + 方块星屑（2026-12-02 统一画风，原来的火团烟去掉了）。
##   · 影位标记 / 预警圈 / 星芒点 = zf_mark.gdshader（本文件夹唯一新着色器：不读屏幕、不采噪声）。
## 网格 / 材质缓存挂在 Vfx.root 的 meta 上（不放 static var）。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const DragonFx := preload("res://scripts/heroes/dragon_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const SH_MARK := preload("res://scripts/inherit/zhuying_feixing/zf_mark.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")

## 方块件四色（dragon_half 的 hi / lo / glow / accent + 墨线）+ 影子烟四色（dragon_fire 的 core / edge / body / dark）+ 线 / 圈
## 平时 = 夜靛星银；觉醒 = 星紫 + 白金星芒（白金只做星芒尖，很小）
const PAL := {"hi": Color(0.86, 0.9, 1.0), "lo": Color(0.04, 0.04, 0.14), "glow": Color(0.7, 0.85, 1.0), "accent": Color(0.36, 0.38, 0.86),
	"line": Color(0.02, 0.02, 0.06),
	"mid": Color(0.25, 0.25, 0.62), "silver": Color(0.92, 0.95, 1.0), "star": Color(0.7, 0.85, 1.0), "ink": Color(0.02, 0.02, 0.06),
	"core": Color(0.42, 0.44, 0.8), "edge": Color(0.2, 0.2, 0.5), "body": Color(0.08, 0.08, 0.22), "dark": Color(0.015, 0.015, 0.05),
	"main": Color(0.3, 0.32, 0.78)}
const PAL_AW := {"hi": Color(1.0, 0.95, 0.85), "lo": Color(0.1, 0.03, 0.2), "glow": Color(1.0, 0.85, 0.6), "accent": Color(0.62, 0.34, 0.92),
	"line": Color(0.03, 0.0, 0.06),
	"mid": Color(0.55, 0.3, 0.85), "silver": Color(1.0, 0.95, 0.85), "star": Color(1.0, 0.85, 0.6), "ink": Color(0.03, 0.0, 0.06),
	"core": Color(0.7, 0.42, 0.95), "edge": Color(0.38, 0.16, 0.6), "body": Color(0.14, 0.04, 0.26), "dark": Color(0.03, 0.0, 0.07),
	"main": Color(0.6, 0.34, 0.92)}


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


## 人面朝哪（VoxelHero 外面那层 visual 才只管偏航；同 fz_fx.facing_of）。找不到 visual（木桩 / 野怪）返回 ZERO
static func facing_of(n: Node3D, fallback := true) -> Vector3:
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
	if not fallback or n == null or not is_instance_valid(n):
		return Vector3.ZERO
	var f2 := -n.global_basis.z
	f2.y = 0.0
	return f2.normalized() if f2.length_squared() > 1e-5 else Vector3.FORWARD


static func _cam() -> Camera3D:
	return Vfx.root.get_viewport().get_camera_3d() if HeroFx.ok() else null


## 离镜头太近的不画（手册第七条：贴着镜头的不放）
static func _near_cam(p: Vector3, d := 3.0) -> bool:
	var c := _cam()
	return c != null and c.global_position.distance_to(p) < d


# ---------- 飞星方块件 ----------

## 四角星（单位大小：尖到尖 1 米），躺在本地 XY 平面（法线 +Z）：四片长银刃（±X ±Y）+ 四片短暗刃（45°）+ 靛芯（金饰位 = 本色）
static func star_mesh() -> ArrayMesh:
	var key := "zf47_star_mesh"
	if Vfx.root != null and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := Vector3(0, 0, 1)
	for k in 4:
		var a := TAU * float(k) / 4.0
		var d := Vector3(cos(a), sin(a), 0.0)
		# 长刃：根部深、刃身亮、刃尖发光
		DragonBody._prism(st, d * 0.08, d * 0.5, 0.3, 0.0, 0.11, 0.02, z, Vector2(0.15, 0.95), Vector2(0.0, 1.0), 0.0)
		# 短暗刃（45°）：只做剪影，不发光
		var a2 := a + TAU / 8.0
		var d2 := Vector3(cos(a2), sin(a2), 0.0)
		DragonBody._prism(st, d2 * 0.06, d2 * 0.27, 0.16, 0.0, 0.08, 0.02, z, Vector2(0.05, 0.35), Vector2(0.0, 0.0), 0.0)
	# 靛芯：一片八角厚饼（两片错开 45°）
	for k in 2:
		var h := Vector3(0, 1, 0) if k == 0 else Vector3(0.7071, 0.7071, 0)
		DragonBody._prism(st, Vector3(0, 0, -0.07), Vector3(0, 0, 0.07), 0.2, 0.2, 0.2, 0.2, h, Vector2(0.6, 0.6), Vector2(0.25, 0.25), 1.0)
	var m := st.commit()
	if Vfx.root != null:
		Vfx.root.set_meta(key, m)
	return m


static func half_mat(aw: bool, line_w := 0.02, dim := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var line := ShaderMaterial.new()
	line.shader = SH_LINE
	line.set_shader_parameter("width", line_w)
	line.set_shader_parameter("fade", 1.0)
	m.next_pass = line
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_pal(m, aw, dim)
	return m


## 同一种配色的飞星材质共用一份（扔出去的星用；外形 / 远端各自建）
static func half_mat_cached(aw: bool) -> ShaderMaterial:
	var key := "zf47_hmat_%d" % (1 if aw else 0)
	if Vfx.root != null and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var m := half_mat(aw)
	if Vfx.root != null:
		Vfx.root.set_meta(key, m)
	return m


## dim = 腰间那几枚「这一发还没回来」的暗星：刃身压深、刃尖不亮
static func apply_pal(m: ShaderMaterial, aw: bool, dim := false) -> void:
	if m == null:
		return
	var p := pal(aw)
	m.set_shader_parameter("col_hi", (p["hi"] as Color).darkened(0.55) if dim else p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", 0.35 if dim else (3.6 if aw else 3.0))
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


static func star_node(aw: bool, size: float, mat: ShaderMaterial = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = star_mesh()
	mi.material_override = mat if mat != null else half_mat_cached(aw)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * size
	return mi


# ---------- 标记 / 预警圈 / 星芒点（zf_mark.gdshader）----------

static func _quad() -> QuadMesh:
	var key := "zf47_quad"
	if Vfx.root != null and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	if Vfx.root != null:
		Vfx.root.set_meta(key, q)
	return q


static func _plane() -> PlaneMesh:
	var key := "zf47_plane"
	if Vfx.root != null and Vfx.root.has_meta(key):
		return Vfx.root.get_meta(key)
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	if Vfx.root != null:
		Vfx.root.set_meta(key, q)
	return q


static func mark_mat(mode: int, aw: bool) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_MARK
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("billboard", mode == 2)
	m.set_shader_parameter("col_ink", p["ink"])
	m.set_shader_parameter("col_body", p["mid"])
	m.set_shader_parameter("col_hot", p["silver"])
	m.set_shader_parameter("alpha", 1.0)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("blink", 0.0)
	m.set_shader_parameter("spin", 0.0)
	m.render_priority = 2 if mode == 2 else 1
	return m


## mode 0 影位标记 / 1 预警圈（平躺，半径 r）· 2 星芒点（朝镜头，直径 2r）。parent 缺省挂 Vfx.root
static func mark_node(mode: int, aw: bool, r: float, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _quad() if mode == 2 else _plane()
	mi.material_override = mark_mat(mode, aw)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = r + 1.0
	(parent if parent != null else Vfx.root).add_child(mi)
	mi.scale = Vector3.ONE * r * 2.0 if mode == 2 else Vector3(r * 2.0, 1.0, r * 2.0)
	return mi


## 贴地预警圈（半径 = 判定半径）：dur 秒里从圆心涨满，到点淡掉。返回节点（调用方可以提前删）
static func warn_ring(g: Vector3, r: float, dur: float, aw: bool) -> MeshInstance3D:
	if not ok():
		return null
	var mi := mark_node(1, aw, r)
	mi.global_position = g + Vector3.UP * 0.08
	var m := mi.material_override as ShaderMaterial
	mi.scale = Vector3(r * 1.5, 1.0, r * 1.5)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r * 2.0, 1.0, r * 2.0), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/progress", 1.0, dur)
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("blink", 0.5 + 0.5 * sin(x * 36.0)), 0.0, dur, dur)
	tw.chain().tween_property(mi, "scale", Vector3(0.05, 1.0, 0.05), 0.14).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)
	return mi


## 一颗星芒点亮一下（影位提示 / 影闪前的那一闪）：s = 直径米
static func twinkle(pos: Vector3, aw: bool, s := 1.0, dur := 0.22) -> void:
	if not ok():
		return
	var mi := mark_node(2, aw, s * 0.5)
	mi.global_position = pos
	var m := mi.material_override as ShaderMaterial
	mi.scale = Vector3.ONE * s * 0.3
	m.set_shader_parameter("alpha", 1.0)
	var tw := mi.create_tween()
	# 动漫风：弹出来、再收成一点没掉（不做半透明淡出）
	tw.tween_property(mi, "scale", Vector3.ONE * s, dur * 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3.ONE * 0.01, dur * 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)


# ---------- 影子（动漫风：断续气浪弧 + 针芒速度线 + 收 / 荡的空间波动 + 方块星屑，全是复用的现成效果）----------

## 影子往里收（出发处，0.1 秒）：以人为中心往里收的平躺波（QiFx.wave inward）+ 两片往里缩的墨靛气浪弧（DragonFx._tear 大 → 小）
static func shadow_in(pos: Vector3, aw: bool, k := 1.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	var fy := floor_at(pos.x, pos.z)
	QiFx.wave(Vector3(pos.x, fy, pos.z) if pos.y - fy < 3.0 else pos, 2.0 * k, p["mid"], 0.16, true, 0.045)
	var c := _cam()
	var v := (pos - c.global_position).normalized() if c != null else Vector3.FORWARD
	DragonFx._tear(pos, v, 1.5 * k, 0.4 * k, 0.16, p["ink"], p["mid"], 0.95)


## 影子往外炸（到达处）：两片甩出去的墨靛气浪弧 + 一圈四面的针芒 + 朝镜头的命中圈 + 方块星屑
static func shadow_out(pos: Vector3, aw: bool, k := 1.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	var c := _cam()
	var v := (pos - c.global_position).normalized() if c != null else Vector3.FORWARD
	DragonFx._tear(pos, v, 0.6 * k, 2.2 * k, 0.32, p["ink"], p["mid"], 0.95)
	if not Vfx.lite:
		DragonFx._tear(pos + Vector3.UP * 0.2, (v + Vector3.UP * 0.4).normalized(), 0.5 * k, 1.6 * k, 0.26, p["mid"], p["silver"], 0.9)
	CgFx.needles(pos, Vector3.UP, 1, p["mid"], false, 2.2 * k, 0.3, 0.07, 16)
	Vfx.space_ring(pos, 1.5 * k, p["star"], 0.35, 0.045)
	stardust(pos, aw, 8)


## 两点之间的影带：从起点顺着去向射出去的一束针芒（速度线，窄锥）+ 中段一片墨靛气浪弧。
## 不用 Vfx._stroke（针形面片的芯一律泛白，读成激光）；残影一串（afterimages）才是看得出路线的主体
static func band(a: Vector3, b: Vector3, aw: bool, w := 1.0) -> void:
	if not ok() or a.distance_to(b) < 0.3:
		return
	# 贴着镜头的那一截不画（手册第七条：从身后闪出去时起点就在镜头脚下，一整条会斜着糊过半屏）
	var c := _cam()
	if c != null:
		var e := c.global_position
		var d0 := b - a
		var l0 := d0.length()
		var k := 0.0
		while k < 1.0 and (a + d0 * k).distance_to(e) < 4.5:
			k += 0.5 / l0
		if k >= 0.95:
			return
		a = a + d0 * k
	var p := pal(aw)
	var d := b - a
	CgFx.needles(a, d.normalized(), 3, p["mid"], false, d.length() * 0.95, 0.24, 0.05 * w, 12)
	DragonFx._tear(a.lerp(b, 0.55), d.normalized(), 0.5 * w, 1.4 * w, 0.24, p["ink"], p["mid"], 0.85)


## 星屑：几根细针火星 + 一把夜靛 / 星银的方块碎块（硬边、会落地）+ 几颗星芒点
static func stardust(pos: Vector3, aw: bool, n := 6) -> void:
	if not ok():
		return
	var p := pal(aw)
	Vfx.line_sparks(pos, Vector3.UP, p["star"], n if not Vfx.lite else maxi(n / 2, 3), 5.0, 120.0, 0.35)
	Vfx.debris(pos, Vector3.UP, [p["mid"], p["silver"], p["ink"]], n if not Vfx.lite else maxi(n / 2, 3), 4.5, 0.55)
	var m := 2 if Vfx.lite else 3
	for i in m:
		twinkle(pos + Vector3(randf_range(-0.7, 0.7), randf_range(-0.3, 0.8), randf_range(-0.7, 0.7)), aw, randf_range(0.35, 0.6), 0.3)


## 影闪前的那一下（星先亮 + 一束往上的针芒，0.12 秒的读招）：对手看得到
static func pre_flash(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	twinkle(pos, aw, 1.6, 0.18)
	CgFx.needles(pos, Vector3.UP, 3, pal(aw)["mid"], false, 1.6, 0.18, 0.05, 8)


## 影闪全套：出发处收、影带、到达处炸
static func flick(from: Vector3, to: Vector3, aw: bool) -> void:
	shadow_in(from, aw, 0.9)
	band(from, to, aw, 1.4)
	shadow_out(to, aw)
	var d := to - from
	if d.length_squared() > 1.0 and not _near_cam(to, 3.5):
		CgFx.ring_warp(to, d.normalized(), 1.8, pal(aw)["star"], 0.32, 0.055)


## 残影一串（影闪 / 千影步 / 影分身）：src = 人的 visual，在 from → to 之间按顺序冒 n 个夜靛剪影，一个接一个淡掉 —— 看得出「从哪闪到哪」。
## 要在瞬移之前调（剪影照的是人现在的姿势）；手机档减半
static func afterimages(src: Node3D, from: Vector3, to: Vector3, aw: bool, n := 4) -> void:
	if not ok() or src == null or not is_instance_valid(src):
		return
	var m := n if not Vfx.lite else maxi(n / 2, 1)
	var col: Color = (pal(aw)["mid"] as Color).darkened(0.35)
	for k in m:
		var u := float(k) / float(maxi(m - 1, 1)) * 0.82
		var at := from.lerp(to, u)
		if _near_cam(at + Vector3.UP, 3.0):
			continue
		var g: Node3D = Vfx._ghost_node(src, col, 0.62 - 0.08 * float(k), src.global_position)
		g.global_position = at
		var mat: StandardMaterial3D = g.get_meta("mat")
		var tw := g.create_tween()
		tw.tween_interval(0.03 * float(k))
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.3).set_ease(Tween.EASE_IN)
		tw.tween_callback(g.queue_free)


# ---------- X 斩 ----------

## pos 斩心、fwd 斩过去的方向：两道交叉的斩线（墨底 + 夜靛 + 星银芯）+ 一把针 + 立着的破空圈
static func xcut(pos: Vector3, fwd: Vector3, aw: bool, k := 1.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	var f := fwd.normalized() if fwd.length_squared() > 1e-4 else Vector3.FORWARD
	var side := f.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var l := 4.2 * k
	for s in [-1.0, 1.0]:
		var d: Vector3 = (side * s + Vector3.UP).normalized()
		var a: Vector3 = pos - d * l * 0.5
		var b: Vector3 = pos + d * l * 0.5
		Vfx._stroke(a, b, p["ink"], 0.6 * k, 0.07, 0.2)
		Vfx._stroke(a, b, p["mid"], 0.32 * k, 0.06, 0.22)
		Vfx._stroke(a, b, p["silver"], 0.1 * k, 0.07, 0.16)
	CgFx.needles(pos, f, 3, p["star"], false, 2.4 * k, 0.3)
	CgFx.ring_warp(pos, f, 1.8 * k, p["star"], 0.32, 0.05)
	Vfx.space_ring(pos, 1.2 * k, p["silver"], 0.3, 0.04)
	Sfx.play("swing_heavy", -5.0, 1.15)


# ---------- 星落 / 星陨落地、流星雨 ----------

## 一颗星扎进地里：浅浅一圈尘 + 小波动 + 星芒
static func land(g: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	Vfx.dust(g + Vector3.UP * 0.1, 4 if not big else 7, 2.5, 0.6 if not big else 0.9)
	Vfx.space_ring(g + Vector3.UP * 0.4, 1.0 if not big else 1.6, p["star"], 0.3, 0.04)
	twinkle(g + Vector3.UP * 0.5, aw, 0.9 if not big else 1.3, 0.25)
	if big:
		QiFx.wave(g, 2.6, p["mid"], 0.35, false, 0.035)


## 千影步一跳：影带 + 落点立着的破空圈（法线 = 去向）+ 星屑
static func hop(a: Vector3, b: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	band(a, b, aw, 1.2)
	shadow_out(b, aw, 0.8)
	var d := b - a
	if d.length_squared() > 0.01 and not _near_cam(b, 3.5):
		CgFx.ring_warp(b, d.normalized(), 1.7, p["star"], 0.3, 0.05)


## 千影步 / 流星雨收尾：平躺气浪 + 星屑一圈
static func finale(g: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	QiFx.wave(g, r * 1.3, p["mid"], 0.45, false, 0.045)
	Vfx.shockwave(g + Vector3.UP * 0.3, Vector3.UP, p["mid"], r * 0.45)
	for i in (5 if Vfx.lite else 8):
		var a := TAU * float(i) / (5.0 if Vfx.lite else 8.0)
		twinkle(g + Vector3(cos(a) * r * 0.7, 0.5, sin(a) * r * 0.7), aw, 0.8, 0.35)
	Vfx.dust(g + Vector3.UP * 0.1, 8, 4.0, 1.0)


## 高处立着的一圈星芒（流星雨的源头）：几颗星芒点排成一圈 + 一道细环
static func sky_ring(c: Vector3, r: float, aw: bool, dur := 1.2) -> void:
	if not ok():
		return
	var n := 8 if Vfx.lite else 12
	for i in n:
		var a := TAU * float(i) / float(n)
		var tw := Vfx.root.create_tween()
		tw.tween_interval(0.03 * float(i))
		var at := c + Vector3(cos(a), 0.0, sin(a)) * r
		tw.tween_callback(func() -> void: twinkle(at, aw, 1.4, dur * 0.7))


## 一颗流星：从 a 落到 b（dur 秒），拖长尾巴，落地一个小坑的画面（判定在 kit）
static func meteor(a: Vector3, b: Vector3, aw: bool, dur: float) -> void:
	if not ok():
		return
	var p := pal(aw)
	var mi := star_node(aw, 0.95)
	Vfx.root.add_child(mi)
	mi.global_position = a
	var tail := Vfx.persistent_sprite(p["star"], 2)
	var tail2 := Vfx.persistent_sprite(p["ink"], 2)
	var d := (b - a).normalized()
	var wr: WeakRef = weakref(mi)
	var tr: WeakRef = weakref(tail)
	var tr2: WeakRef = weakref(tail2)
	var tw := mi.create_tween()
	tw.tween_method(func(u: float) -> void:
		var m: Variant = wr.get_ref()
		if m == null or not is_instance_valid(m):
			return
		var pos := a.lerp(b, u)
		(m as Node3D).global_position = pos
		(m as Node3D).global_basis = Basis(d.cross(Vector3.UP).normalized() if absf(d.y) < 0.99 else Vector3.RIGHT, u * 30.0) * Basis.from_scale(Vector3.ONE * 0.95)
		var t1: Variant = tr.get_ref()
		if t1 != null and is_instance_valid(t1):
			Vfx.place_streak(t1 as Node3D, pos - d * 3.4, d, 6.8, 0.5)
		var t2: Variant = tr2.get_ref()
		if t2 != null and is_instance_valid(t2):
			Vfx.place_streak(t2 as Node3D, pos - d * 3.0, d, 6.0, 0.95), 0.0, 1.0, dur)
	tw.tween_callback(func() -> void:
		for r: WeakRef in [wr, tr, tr2]:
			var n: Variant = r.get_ref()
			if n != null and is_instance_valid(n):
				(n as Node).queue_free()
		land(b, aw, randf() < 0.3))


## 吃下 / 觉醒开场：腰间的星往外甩成一圈，在身前上方排成北斗七星（勺口朝人），停一下再收回来
const DIPPER := [Vector2(-2.4, 0.2), Vector2(-1.5, 0.55), Vector2(-0.6, 0.45), Vector2(0.2, 0.1), Vector2(0.45, -0.75), Vector2(1.55, -0.95), Vector2(1.8, -0.05)]


static func dipper(c: Vector3, fwd: Vector3, aw: bool, hold := 0.45) -> void:
	if not ok():
		return
	var p := pal(aw)
	var f := Vector3(fwd.x, 0.0, fwd.z)
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var side := f.cross(Vector3.UP).normalized()
	var ctr := c + f * 3.2 + Vector3.UP * 2.0
	var pts: Array = []
	for v: Vector2 in DIPPER:
		pts.append(ctr + side * v.x * 1.15 + Vector3.UP * v.y * 1.15)
	for i in pts.size():
		var mi := star_node(aw, 0.55)
		Vfx.root.add_child(mi)
		mi.global_position = c
		var to: Vector3 = pts[i]
		var tw := mi.create_tween()
		tw.tween_interval(0.03 * float(i))
		tw.tween_property(mi, "global_position", to, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(mi, "rotation:z", TAU, 0.22)
		tw.tween_callback(func() -> void: twinkle(to, aw, 1.0, 0.3))
		tw.tween_interval(hold)
		tw.tween_property(mi, "global_position", c, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)
	# 星与星之间连一道淡线（勺柄 + 勺口）
	var tl := Vfx.root.create_tween()
	tl.tween_interval(0.3)
	tl.tween_callback(func() -> void:
		for i in range(1, pts.size()):
			Vfx._stroke(pts[i - 1], pts[i], p["star"], 0.07, hold * 0.8, 0.15)
		Vfx._stroke(pts[3], pts[6], p["star"], 0.07, hold * 0.8, 0.15))
	QiFx.wave(Vector3(c.x, floor_at(c.x, c.z), c.z) if c.y - floor_at(c.x, c.z) < 4.0 else c, 4.0, p["mid"], 0.45, false, 0.04)
	Sfx.play("elem_light_cast", -6.0, 1.12)


## 吃下：身边一圈影子炸开 + 星屑（北斗由 dipper 管）
static func eat_burst(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	shadow_out(pos, aw, 1.1)
	Sfx.play("dodge", -6.0, 0.8)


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

## 新材质各摆一份：飞星（两套配色 + 暗星）、标记三种
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for aw: bool in [false, true]:
		out.append(star_node(aw, 0.5))
	out.append(star_node(false, 0.5, half_mat(false, 0.02, true)))
	for mode in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = _quad() if mode == 2 else _plane()
		mi.material_override = mark_mat(mode, false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	return out
