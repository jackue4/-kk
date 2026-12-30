extends RefCounted
## 飞花遁影（2026-12-02，凡阶 · 护）的画面库：本机（kit）和联机（kit.remote_fx）调同一套 static 函数。
## 全是虚影（用户 12-02：不要实体建模）：花瓣 = 面片上画出来的形状（fd_petal.gdshader，MultiMesh 一批画，fd_petals.gd）；
## 花影 = 英雄网格拷一份、整体墨黑剪影 + 梨白轮廓（fd_shade.gdshader mode 0）；花茧 = 梨白半透明的一团（mode 1）。
## 颜色：墨影 + 梨白 + 一点胭脂（觉醒血樱：血红瓣 + 墨）。白格子地上靠墨边 / 墨根读形状。
## 缓存挂在 Vfx.root 的 meta 上（不用 static var 攥资源）。故意不写 class_name。

const SH_PETAL := preload("res://assets/inherit/feihua_dunying/fd_petal.gdshader")
const SH_SHADE := preload("res://assets/inherit/feihua_dunying/fd_shade.gdshader")
const NOISE := preload("res://fx/cine/cine_noise.png")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const InkStyle := preload("res://scripts/ink_style.gd")
const Petals := preload("res://scripts/inherit/feihua_dunying/fd_petals.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

## 墨影 lo / 梨白 mid / 亮 hi / 胭脂 acc / 墨线 ink（DESIGN 第二节）
const PAL := {"lo": Color(0.06, 0.05, 0.08), "mid": Color(0.95, 0.93, 0.9), "hi": Color(1.0, 1.0, 1.0), "acc": Color(0.95, 0.35, 0.5), "ink": Color(0.02, 0.02, 0.03)}
const PAL_AW := {"lo": Color(0.04, 0.0, 0.02), "mid": Color(0.9, 0.12, 0.25), "hi": Color(1.0, 0.7, 0.75), "acc": Color(1.0, 0.85, 0.85), "ink": Color(0.0, 0.0, 0.0)}


static func ok() -> bool:
	return HeroFx.ok()


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


# ---------- 材质 / 网格 / 发射器 ----------

static func quad() -> Mesh:
	if Vfx.root.has_meta("fd_quad"):
		return Vfx.root.get_meta("fd_quad") as Mesh
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	Vfx.root.set_meta("fd_quad", q)
	return q


static func petal_mat(aw: bool, mode := 0) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_PETAL
	m.set_shader_parameter("col_ink", p["ink"] if not aw else Color(0.05, 0.0, 0.02))
	m.set_shader_parameter("col_body", p["mid"])
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_acc", p["acc"])
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("alpha", 1.0)
	return m


## mode 0 花影 · 1 花茧 · 2 墨残影（第二版：都是实心硬边色阶；alpha = 还剩多少没崩，1 → 0 按噪声一块块崩掉）
static func shade_mat(aw: bool, mode := 0, alpha := 1.0) -> ShaderMaterial:
	var p := pal(aw)
	var m := ShaderMaterial.new()
	m.shader = SH_SHADE
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("col_ink", p["lo"])
	m.set_shader_parameter("col_body", p["mid"])
	m.set_shader_parameter("col_acc", p["acc"])
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("alpha", alpha)
	m.set_shader_parameter("flash", 0.0)
	m.set_shader_parameter("seed", Vector2(randf() * 8.0, randf() * 8.0))
	return m


## 共用的花瓣发射器（按配色 + 形状：flower = 五瓣梨花）
static func emitter(aw: bool, flower := false) -> Node3D:
	if not ok():
		return null
	var key := "fd_pet_%d_%d" % [1 if aw else 0, 1 if flower else 0]
	if Vfx.root.has_meta(key):
		var e: Variant = Vfx.root.get_meta(key)
		if e != null and is_instance_valid(e):
			return e as Node3D
	var em: Node3D = Petals.new()
	em.name = "FdPetals_%d_%d" % [1 if aw else 0, 1 if flower else 0]
	Vfx.root.add_child(em)
	em.call("setup", petal_mat(aw, 1 if flower else 0), quad(), 96 if Vfx.lite else 224)
	Vfx.root.set_meta(key, em)
	return em


static func _cam_d(p: Vector3) -> float:
	var cam := Vfx.root.get_viewport().get_camera_3d() if ok() else null
	return cam.global_position.distance_to(p) if cam != null else 99.0


static func floor_at(x: float, z: float) -> float:
	if not ok():
		return 0.0
	var cam := Vfx.root.get_viewport().get_camera_3d()
	for c: Node in ([cam, cam.get_parent()] if cam != null else []):
		if c == null:
			continue
		var f: Variant = c.get("floor_fn")
		if f is Callable and (f as Callable).is_valid():
			return float((f as Callable).call(x, z))
	return 0.0


static func _ground(p: Vector3) -> Vector3:
	var fy := floor_at(p.x, p.z)
	return Vector3(p.x, fy if p.y - fy < 4.0 else p.y - 1.0, p.z)


## 人面朝哪（VoxelHero 外面那层 visual 才只管偏航）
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


# ---------- 花瓣 ----------

static func _k() -> float:
	return 0.55 if Vfx.lite else 1.0


## 一团花往外炸：n 片，速度 spd，往上的偏 up
static func burst(pos: Vector3, n: int, aw: bool, spd := 6.0, up := 0.4, size := 0.32, life := 1.1) -> void:
	var em := emitter(aw)
	if em == null:
		return
	for i in int(float(n) * _k()):
		var d := Vector3(randf_range(-1.0, 1.0), randf_range(-0.4, 1.0) + up, randf_range(-1.0, 1.0)).normalized()
		em.call("emit", pos + d * 0.2, d * spd * randf_range(0.5, 1.1), size * randf_range(0.75, 1.3), life * randf_range(0.7, 1.2), 2.0, 7.0)


## 花瓣往里收（换位起手）：从 r 米外的一圈飞向 pos，dur 秒到
static func inward(pos: Vector3, r: float, n: int, aw: bool, dur := 0.12) -> void:
	var em := emitter(aw)
	if em == null:
		return
	for i in int(float(n) * _k()):
		var d := Vector3(randf_range(-1.0, 1.0), randf_range(-0.6, 0.8), randf_range(-1.0, 1.0)).normalized()
		var p0 := pos + d * r
		em.call("emit", p0, (pos - p0) / dur * 0.6, 0.3, dur * 1.6, 0.0, 9.0)


## 一条花瓣流（a → b）：换位两点之间、两处花雨之间的花瀑
static func stream(a: Vector3, b: Vector3, aw: bool, per_m := 2.2, speed := 4.0, size := 0.3, life := 0.9) -> void:
	var em := emitter(aw)
	if em == null:
		return
	var d := b - a
	var n := int(clampf(d.length() * per_m * _k(), 3.0, 60.0))
	var dn := d.normalized() if d.length_squared() > 1e-4 else Vector3.FORWARD
	for i in n:
		var p := a.lerp(b, float(i) / float(maxi(n - 1, 1))) + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
		em.call("emit", p, dn * speed * randf_range(0.6, 1.2) + Vector3.UP * randf_range(0.0, 1.0), size * randf_range(0.8, 1.2), life * randf_range(0.7, 1.2), 1.4, 6.0)


## 袖口飘出来的几片（常驻外形调）
static func drift(pos: Vector3, aw: bool, n := 1) -> void:
	var em := emitter(aw)
	if em == null:
		return
	for i in n:
		em.call("emit", pos, Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 0.6), randf_range(-0.6, 0.6)), randf_range(0.24, 0.32), randf_range(1.0, 1.5), 0.9, 4.0)


# ---------- 招式画面 ----------

## 飞花刃：from 朝 dir 一扇（range 米、半角 half 弧度）：一弯胭脂刀光（三层色 + 暗边）+ 沿扇面飞出去的一阵花瓣刃 + 立着的破空圈
static func blade(from: Vector3, dir: Vector3, rng: float, half: float, aw: bool, dark := false) -> void:
	if not ok():
		return
	var f := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
	var side := f.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var p := pal(aw)
	var col: Color = (p["acc"] as Color).darkened(0.35) if dark else (p["acc"] as Color)
	CgFx.slash(from + f * 0.6, f, side, rng * 0.42, int(rad_to_deg(half * 2.0) + 10.0), col, false, 0.3)
	var em := emitter(aw)
	if em != null:
		var n := int(34.0 * _k())
		for i in n:
			var a := randf_range(-half, half)
			var d := f.rotated(Vector3.UP, a) + Vector3.UP * randf_range(-0.12, 0.2)
			em.call("emit", from + d * 0.8, d.normalized() * rng / 0.32 * randf_range(0.6, 1.0), randf_range(0.3, 0.5), randf_range(0.35, 0.5), 0.5, 14.0)
	CgFx.ring_warp(from + f * rng * 0.45, f, rng * 0.3, p["mid"], 0.35, 0.05)
	Sfx.play("elem_petal_cast", -6.0, lerpf(1.0, 1.35 if not dark else 1.15, 0.3))


## 换位：两头各一团花往里收再往外炸 + 一圈波动，两点之间一道墨色的花瓣流
static func swap(a: Vector3, b: Vector3, aw: bool) -> void:
	if not ok():
		return
	inward(a, 1.8, 14, aw)
	inward(b, 1.8, 14, aw)
	burst(a, 18, aw, 6.0, 0.4)
	burst(b, 18, aw, 6.0, 0.4)
	Vfx.space_ring(a, 1.5, pal(aw)["acc"], 0.4, 0.04)
	Vfx.space_ring(b, 1.5, pal(aw)["acc"], 0.4, 0.04)
	stream(a, b, aw, 1.6, 2.0, 0.34, 0.7)
	Sfx.play("inh_feihua_dunying_sig", -1.0)


## 冲出去（遁影没花影的那一下）：起点一团花 + 一路花瓣
static func dash(a: Vector3, b: Vector3, aw: bool) -> void:
	if not ok():
		return
	burst(a, 14, aw, 5.0, 0.3)
	stream(a, b, aw, 1.4, 3.0, 0.3, 0.6)
	var d := b - a
	CgFx.ring_warp(a + d * 0.3, d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD, 1.6, pal(aw)["mid"], 0.35, 0.05)


## 花雨预警：贴地一圈平躺的梨花（虚线圈）+ 往里收的波动；warn 秒后落（落的那一下另调 rain_fall）
static func rain_warn(c: Vector3, r: float, warn: float, aw: bool) -> void:
	if not ok():
		return
	var g := _ground(c) + Vector3.UP * 0.06
	var fl := emitter(aw, true)
	if fl != null:
		var n := int(clampf(r * 5.0 * _k(), 10.0, 30.0))
		for i in n:
			var a := TAU * float(i) / float(n)
			fl.call("emit", g + Vector3(cos(a) * r, 0.0, sin(a) * r), Vector3.ZERO, 0.55, warn + 0.15, 0.0, 1.5, true)
		for i in int(6.0 * _k()):
			fl.call("emit", g + Vector3(randf_range(-r, r) * 0.6, 0.0, randf_range(-r, r) * 0.6), Vector3.ZERO, 0.45, warn + 0.1, 0.0, 1.0, true)
	QiFx.wave(g, r, pal(aw)["acc"], warn, true, 0.04)


## 花雨落下：天上一幕花瓣往下冲 + 落地平躺气浪 + 立着的波动 + 朝镜头一圈
static func rain_fall(c: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := _ground(c)
	var em := emitter(aw)
	if em != null:
		var n := int(48.0 * _k())
		for i in n:
			var a := randf() * TAU
			var d := sqrt(randf()) * r
			var p := g + Vector3(cos(a) * d, randf_range(3.5, 6.0), sin(a) * d)
			em.call("emit", p, Vector3(randf_range(-1.0, 1.0), -randf_range(16.0, 24.0), randf_range(-1.0, 1.0)), randf_range(0.32, 0.5), randf_range(0.28, 0.4), 6.0, 10.0)
	var fl := emitter(aw, true)
	if fl != null:
		for i in int(14.0 * _k()):
			var a2 := randf() * TAU
			var d2 := sqrt(randf()) * r
			fl.call("emit", g + Vector3(cos(a2) * d2, 0.08, sin(a2) * d2), Vector3.ZERO, randf_range(0.4, 0.6), randf_range(1.2, 1.8), 0.0, 1.0, true)
	QiFx.wave(g + Vector3.UP * 0.1, r * 1.2, pal(aw)["mid"], 0.45, false, 0.05)
	CgFx.ring_warp(g + Vector3.UP * 0.8, Vector3.UP, r * 0.9, pal(aw)["acc"], 0.4, 0.05)
	Vfx.space_ring(g + Vector3.UP * 1.0, r * 0.45, pal(aw)["hi"], 0.4, 0.04)
	Sfx.play("elem_petal_cast", -8.0, 1.12)


## 花冢（觉醒 R 的最后一下）：花瓣从四周合拢成一座丘，再炸开
static func tomb(c: Vector3, aw: bool, gather := 0.35) -> void:
	if not ok():
		return
	var g := _ground(c)
	inward(g + Vector3.UP * 1.0, 3.4, 40, aw, gather)
	var fl := emitter(aw, true)
	if fl != null:
		for i in int(18.0 * _k()):
			var a := TAU * float(i) / 18.0
			fl.call("emit", g + Vector3(cos(a) * 1.4, randf_range(0.3, 1.6), sin(a) * 1.4), Vector3.ZERO, 0.7, gather + 0.1, 0.0, 3.0)
	var tw := Vfx.root.create_tween()
	tw.tween_interval(gather)
	tw.tween_callback(func() -> void:
		if not ok():
			return
		burst(g + Vector3.UP * 1.0, 60, aw, 11.0, 0.6, 0.42, 1.3)
		QiFx.wave(g + Vector3.UP * 0.1, 6.0, pal(aw)["mid"], 0.55, false, 0.07)
		CgFx.ring_warp(g + Vector3.UP * 1.0, Vector3.UP, 4.5, pal(aw)["acc"], 0.5, 0.08)
		Vfx.space_ring(g + Vector3.UP * 1.0, 3.0, pal(aw)["hi"], 0.5, 0.06))


## 墨色刀光（觉醒 R 四面斩进去）：深底 + 血红 + 白芯
static func ink_cut(pos: Vector3, dir: Vector3, aw: bool) -> void:
	if not ok():
		return
	var f := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
	CgFx.cut(pos, f.rotated(Vector3.UP, 0.25) + Vector3.UP * 0.25, 3.4, pal(aw)["mid"], false, 0.07, 1.2)
	CgFx.ring_warp(pos, f, 1.8, pal(aw)["acc"], 0.35, 0.06)
	burst(pos, 10, aw, 7.0, 0.2)


## 漫画冲击帧（只本机，觉醒 R）
static func manga(center_world: Vector3, dur := 0.18, title := "") -> void:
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
	if title != "":
		# 竖排题字（照化龙 dragon_cine._title_show：右侧、毛笔字、反白帧上白字墨边）
		var n := title.length()
		var fs := int(vs.y * minf(0.2, 0.74 / float(n)))
		var lab := Label.new()
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lab.add_theme_font_override("font", InkStyle.brush())
		lab.text = "
".join(title.split(""))
		lab.add_theme_font_size_override("font_size", fs)
		lab.add_theme_constant_override("line_spacing", -int(float(fs) * 0.16))
		lab.add_theme_constant_override("outline_size", maxi(int(float(fs) * 0.16), 6))
		lab.add_theme_color_override("font_color", Color.WHITE)
		lab.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.05))
		lab.size = Vector2(float(fs) * 1.6, vs.y)
		lab.position = Vector2(vs.x * 0.78 - float(fs) * 0.8, 0.0)
		layer.add_child(lab)
	var tw := layer.create_tween()
	tw.tween_interval(dur)
	tw.tween_property(m, "shader_parameter/k", 0.0, 0.08)
	tw.tween_callback(layer.queue_free)


# ---------- 拷英雄网格（花影 / 墨残影）----------

## src 下所有自己可见的网格拷成一个静止节点（带骨骼的配一份照抄当前姿势的骨架），整体换成 mat。返回节点（原点 = src 脚底）
static func mesh_copy(src: Node3D, mat: Material, parent: Node3D = null) -> Node3D:
	if not ok() or src == null or not is_instance_valid(src):
		return null
	var g := Node3D.new()
	(parent if parent != null else Vfx.root).add_child(g)
	g.global_transform = Transform3D(Basis.IDENTITY, src.global_position)
	var skels := {}
	for n in src.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible or mi.has_meta("shenshi_ghost") or mi.has_meta("fd_part"):
			continue
		var anc: Node = mi.get_parent()
		var hid := false
		while anc != null and anc != src:
			if anc is Node3D and not (anc as Node3D).visible:
				hid = true
				break
			anc = anc.get_parent()
		if hid:
			continue
		var c := MeshInstance3D.new()
		c.mesh = mi.mesh
		var sk: Skeleton3D = _ghost_skel(mi, g, skels)
		if sk != null:
			c.skin = mi.skin
			c.skeleton = NodePath("..")
		elif mi.skin != null and DisplayServer.get_name() != "headless":
			var baked := mi.bake_mesh_from_current_skeleton_pose()
			if baked != null and baked.get_surface_count() > 0:
				c.mesh = baked
		c.material_override = mat
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(sk if sk != null else g).add_child(c)
		c.global_transform = mi.global_transform
	return g


## 这块网格在拷贝里用的骨架（同一副只抄一次）；没骨架 / 关了 Vfx.ghost_skin 返回 null，照旧现烘。
## 不烘是因为烘一次要等显卡把顶点读回来，百人战里一道 7 ~ 17 毫秒（PF-184，和 vfx._ghost_node 同一个办法）
static func _ghost_skel(mi: MeshInstance3D, g: Node3D, skels: Dictionary) -> Skeleton3D:
	if mi.skin == null or not Vfx.ghost_skin:
		return null
	var src := mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if src == null:
		return null
	var sk: Skeleton3D = skels.get(src)
	if sk == null:
		sk = Vfx._ghost_skel(src, g)
		sk.global_transform = src.global_transform
		skels[src] = sk
	return sk


## 墨残影：身后拖的一个「影」（实心墨剪影 + 胭脂边，dur 秒按噪声崩掉）
static func ink_ghost(src: Node3D, aw: bool, a := 0.95, dur := 0.4) -> void:
	var m := shade_mat(aw, 2, a)
	var g := mesh_copy(src, m)
	if g == null:
		return
	var tw := g.create_tween()
	tw.tween_property(m, "shader_parameter/alpha", 0.0, dur).set_ease(Tween.EASE_IN)
	tw.tween_callback(g.queue_free)


# ---------- 预热 ----------

static func warm_nodes() -> Array:
	var out: Array = []
	if not ok():
		return out
	for aw: bool in [false, true]:
		for mode in 2:
			var mi := MeshInstance3D.new()
			mi.mesh = quad()
			mi.material_override = petal_mat(aw, mode)
			out.append(mi)
		for mode2 in 3:
			var mi2 := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = 0.3
			sp.height = 0.6
			mi2.mesh = sp
			mi2.material_override = shade_mat(aw, mode2)
			out.append(mi2)
	# MultiMesh 变体（花瓣发射器是 MultiMesh + 实例色）
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad()
	mm.instance_count = 1
	mmi.multimesh = mm
	mmi.material_override = petal_mat(false, 0)
	out.append(mmi)
	return out
