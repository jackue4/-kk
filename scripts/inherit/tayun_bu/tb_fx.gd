extends RefCounted
## 上古传承「踏云步」的画面件（2026-12-02；第二版动漫渲染：用户「踏云步的特效不好看，参考飞瀑的水特效，多利用动画风的渲染去做」）。
## 本机和联机共用的静态函数。着色器 tb_cloud.gdshader：硬色阶赛璐璐（白 / 淡紫白 / 长春花蓝）+ 迎光金边 + 藏青墨线，alpha 只有 0 / 1、一块块硬边剥落。
##   网格（缓存挂 Vfx.root 的 meta，别用 static var 攥网格）：
##     云团球 puff_mesh · 积云 cloud_mesh（一簇球，中间顶面 y ≈ 0 能站）· 卷云纹 seal_mesh（一串球绕成的旋）· 云势 seg_mesh（三颗小球一道弧）·
##     云带 streak_mesh（尾细头粗的带子，扇贝边 + 速度线）· 云环 ring_mesh（扇贝边的一圈带子）· 新月 moon_mesh（光滑的弯带子）
##   画面：踏一下（云团炸开 + 一圈小云环）· 云丝 · 一路云带 · 前锋 · 云环光圈 · 重砸（裂纹 + 石块 + 云环）· 余波云环 · 飞踢云带 · 踩头 · 下踩 ·
##        预警云环 · 云柱 · 新月 · 云海 · 漫画冲击帧
## 第一版（方块拼的云）备份不进仓库。故意不写 class_name。

const HeroFx := preload("res://scripts/hero_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const SH := preload("res://scripts/inherit/tayun_bu/tb_cloud.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")

## 动画里的积云：亮面白、云身淡紫白、背光长春花蓝、夕照金边、藏青墨线（白格子地上靠蓝影 + 金边 + 墨线读出来）
const PAL := {"hi": Color(1.0, 1.0, 1.0), "mid": Color(0.82, 0.86, 0.99), "lo": Color(0.46, 0.52, 0.88), "rim": Color(1.0, 0.72, 0.28), "ink": Color(0.15, 0.17, 0.42)}
## 觉醒紫霞：亮面淡粉、云身丁香紫、背光堇紫、珊瑚金边、深紫墨线
const PAL_AW := {"hi": Color(1.0, 0.93, 0.98), "mid": Color(0.8, 0.66, 0.98), "lo": Color(0.46, 0.3, 0.84), "rim": Color(1.0, 0.6, 0.36), "ink": Color(0.2, 0.07, 0.36)}


static func pal(aw: bool) -> Dictionary:
	return PAL_AW if aw else PAL


static func ok() -> bool:
	return Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree()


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


## 离镜头多远（手册第七条：贴着镜头的不放）
static func cam_d(p: Vector3) -> float:
	if not ok():
		return INF
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else INF


static func cam_pos() -> Vector3:
	var cam := Vfx.root.get_viewport().get_camera_3d() if ok() else null
	return cam.global_position if cam != null else Vector3.ZERO


# ---------- 材质 ----------

## 云团材质（mode 0）+ 外扩描边 next_pass。line_w = 世界里的线宽，scale = 节点大概缩放（描边 grow 在模型空间）
static func cloud_mat(aw: bool, line_w := 0.035, scale := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	apply_pal(m, aw)
	m.set_shader_parameter("mode", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	if line_w > 0.0:
		m.next_pass = HeroFx.outline_mat(pal(aw)["ink"], 0.95, line_w / maxf(scale, 0.05))
	return m


## 云带 / 云环材质（mode 1 / 2，墨边在着色器里）
static func band_mat(aw: bool, mode: int, len_m: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	apply_pal(m, aw)
	m.set_shader_parameter("mode", float(mode))
	m.set_shader_parameter("len_m", maxf(len_m, 0.5))
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("age", 0.0)
	return m


static func apply_pal(m: ShaderMaterial, aw: bool) -> void:
	if m == null:
		return
	var p := pal(aw)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_mid", p["mid"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_rim", p["rim"])
	m.set_shader_parameter("col_ink", p["ink"])
	if m.next_pass is StandardMaterial3D:
		var ink: Color = p["ink"]
		var sm := m.next_pass as StandardMaterial3D
		sm.albedo_color = Color(ink.r, ink.g, ink.b, sm.albedo_color.a)


static func set_fade(m: ShaderMaterial, x: float) -> void:
	if m == null:
		return
	m.set_shader_parameter("fade", clampf(x, 0.0, 1.0))
	if m.next_pass is StandardMaterial3D:
		var sm := m.next_pass as StandardMaterial3D
		sm.albedo_color.a = 0.95 * clampf(x * 1.4 - 0.4, 0.0, 1.0)


## 只缩小不剥落的小云团共用的材质（两套配色各一份，挂 Vfx.root 的 meta；一帧几十团，别每团新建材质）
static func shared_mat(aw: bool) -> ShaderMaterial:
	var key := "tb44_amat_aw" if aw else "tb44_amat"
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(key):
		var m0: Variant = Vfx.root.get_meta(key)
		if m0 is ShaderMaterial:
			return m0
	var m := cloud_mat(aw, 0.028, 0.45)
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(key, m)
	return m


# ---------- 网格 ----------

static func _cached(key: String) -> ArrayMesh:
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(key):
		var m: Variant = Vfx.root.get_meta(key)
		if m is ArrayMesh:
			return m
	return null


static func _keep(key: String, m: ArrayMesh) -> ArrayMesh:
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(key, m)
	return m


## 往 SurfaceTool 里加一个球（光滑法线：描边外扩是一圈连续的线），sy = 竖向压扁
static func _sphere(st: SurfaceTool, c: Vector3, r: float, seg := 12, rings := 7, sy := 1.0) -> void:
	for j in rings:
		var t0 := PI * float(j) / float(rings)
		var t1 := PI * float(j + 1) / float(rings)
		for i in seg:
			var a0 := TAU * float(i) / float(seg)
			var a1 := TAU * float(i + 1) / float(seg)
			var ps: Array = []
			for q: Array in [[t0, a0], [t1, a0], [t1, a1], [t0, a1]]:
				var th := float(q[0])
				var ph := float(q[1])
				ps.append(Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)))
			for k: int in [0, 1, 2, 0, 2, 3]:      # 从外面看是正面（反了的话双面渲染会把法线翻进去，整团只剩背光色 + 描边）
				var n: Vector3 = ps[k]
				st.set_normal(Vector3(n.x, n.y / maxf(sy, 0.2), n.z).normalized())
				st.set_uv(Vector2(0.5 + 0.5 * n.y, 0.0))
				st.add_vertex(c + Vector3(n.x * r, n.y * r * sy, n.z * r))


## 一团云（球，直径 1）
static func puff_mesh() -> ArrayMesh:
	var c := _cached("tb44_m_puff")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_sphere(st, Vector3.ZERO, 0.5, 12, 7)
	return _keep("tb44_m_puff", st.commit())


## 旧名字（炸开的小云团、踏数珠用）：现在就是一团云球
static func chunk_mesh() -> ArrayMesh:
	return puff_mesh()


## 积云（半径约 1，中间顶面 y ≈ 0 能站）：中间一颗大的、一圈五颗、边上三颗小云头冒出来、底下两颗鼓肚
static func cloud_mesh() -> ArrayMesh:
	var c := _cached("tb44_m_cloud3")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_sphere(st, Vector3(0.0, -0.56, 0.0), 0.62, 14, 8, 0.9)
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.3
		var r := 0.46 + 0.06 * float(i % 2)
		_sphere(st, Vector3(cos(a) * 0.62, -0.42 - 0.05 * float(i % 2), sin(a) * 0.62), r, 12, 7, 0.85)
	for a: float in [0.9, 3.0, 4.9]:
		_sphere(st, Vector3(cos(a) * 0.78, -0.12, sin(a) * 0.78), 0.3, 10, 6)
	_sphere(st, Vector3(0.25, -0.86, 0.1), 0.42, 10, 6, 0.8)
	_sphere(st, Vector3(-0.3, -0.82, -0.2), 0.36, 10, 6, 0.8)
	return _keep("tb44_m_cloud3", st.commit())


## 卷云纹（祥云，立在 XY 平面、直径约 1）：一串由大到小的云球绕一圈半往里卷 + 下面垂一条云尾
static func seal_mesh() -> ArrayMesh:
	var c := _cached("tb44_m_seal3")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 11
	for i in n:
		var u := float(i) / float(n - 1)
		var a := 0.4 + u * PI * 2.6
		var r := lerpf(0.36, 0.06, u)
		_sphere(st, Vector3(cos(a) * r, sin(a) * r, 0.0), lerpf(0.15, 0.07, u), 10, 6)
	for i in 3:
		var u2 := float(i) / 2.0
		_sphere(st, Vector3(-0.32 - 0.12 * u2, -0.34 - 0.18 * u2, 0.0), lerpf(0.13, 0.08, u2), 10, 6)
	return _keep("tb44_m_seal3", st.commit())


## 云势一道（祥云纹外的一段弧，三颗小云球；绕 Z 转 120° 摆三道）
static func seg_mesh() -> ArrayMesh:
	var c := _cached("tb44_m_seg3")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var a := PI * 0.5 + lerpf(-0.42, 0.42, float(i) / 2.0)
		_sphere(st, Vector3(cos(a) * 0.52, sin(a) * 0.52, 0.0), 0.075 if i == 1 else 0.06, 8, 5)
	return _keep("tb44_m_seg3", st.commit())


## 一条带子（沿 -Z 从 0 到 1、横跨 x ±0.5；UV.x 0 尾 → 1 头，UV.y 横跨）
static func streak_mesh() -> ArrayMesh:
	var c := _cached("tb44_m_streak")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 20
	for i in n:
		var u0 := float(i) / float(n)
		var u1 := float(i + 1) / float(n)
		var q := [[Vector3(-0.5, 0.0, -u0), u0, 0.0], [Vector3(-0.5, 0.0, -u1), u1, 0.0], [Vector3(0.5, 0.0, -u1), u1, 1.0],
				[Vector3(-0.5, 0.0, -u0), u0, 0.0], [Vector3(0.5, 0.0, -u1), u1, 1.0], [Vector3(0.5, 0.0, -u0), u0, 1.0]]
		for p: Array in q:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(float(p[1]), float(p[2])))
			st.add_vertex(p[0])
	return _keep("tb44_m_streak", st.commit())


## 一圈带子（平躺 XZ，半径 1、带宽 0.34）：UV.x 绕一圈 0 → 1、UV.y 里 0 → 外 1
static func ring_mesh() -> ArrayMesh:
	var c := _cached("tb44_m_ring3")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	var w := 0.34
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var u0 := float(i) / float(n)
		var u1 := float(i + 1) / float(n)
		var q := [[d0 * (1.0 - w * 0.5), u0, 0.0], [d1 * (1.0 - w * 0.5), u1, 0.0], [d1 * (1.0 + w * 0.5), u1, 1.0],
				[d0 * (1.0 - w * 0.5), u0, 0.0], [d1 * (1.0 + w * 0.5), u1, 1.0], [d0 * (1.0 + w * 0.5), u0, 1.0]]
		for p: Array in q:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(float(p[1]), float(p[2])))
			st.add_vertex(p[0])
	return _keep("tb44_m_ring3", st.commit())


## 新月（立在 XY 平面，开口朝右，半高 1）：一条沿弧的带子，中间宽两头尖（云带着色器、不要扇贝边）
static func moon_mesh() -> ArrayMesh:
	var c := _cached("tb44_m_moon3")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 36
	for i in n:
		var u0 := float(i) / float(n)
		var u1 := float(i + 1) / float(n)
		var pts: Array = []
		for u: float in [u0, u1]:
			var a := lerpf(PI * 0.5 + 0.35, PI * 1.5 - 0.35, u)
			var w := 0.04 + 0.4 * sin(PI * u)
			var dir := Vector3(cos(a), sin(a), 0.0)
			pts.append([dir * (0.95 - w), dir * 0.95, u])
		var q := [[pts[0][0], float(pts[0][2]), 0.0], [pts[1][0], float(pts[1][2]), 0.0], [pts[1][1], float(pts[1][2]), 1.0],
				[pts[0][0], float(pts[0][2]), 0.0], [pts[1][1], float(pts[1][2]), 1.0], [pts[0][1], float(pts[0][2]), 1.0]]
		for p: Array in q:
			st.set_normal(Vector3.BACK)
			st.set_uv(Vector2(float(p[1]), float(p[2])))
			st.add_vertex(p[0])
	return _keep("tb44_m_moon3", st.commit())


static func mesh_node(mesh: Mesh, m: Material, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else Vfx.root).add_child(mi)
	return mi


## 带子的姿态：from（尾）→ to（头），宽 w，带子面朝镜头（绕自己的走向转到正对镜头）
static func place_band(mi: Node3D, from: Vector3, to: Vector3, w: float) -> void:
	var d := to - from
	var l := d.length()
	if l < 0.01:
		mi.visible = false
		return
	var z := -d / l
	var to_cam := cam_pos() - from.lerp(to, 0.5)
	var x := z.cross(to_cam)
	if x.length_squared() < 1e-6:
		x = z.cross(Vector3.UP)
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x).normalized()
	mi.global_transform = Transform3D(Basis(x * w, y, z * l), from)


# ---------- 画面 ----------

## 一团云炸开：n 团云球往四周（偏上）蹦出去、鼓一下、缩没（一批共用一份材质）
static func burst(pos: Vector3, aw: bool, s := 1.0, n := 6, up := 0.4) -> void:
	if not ok() or Vfx.mute >= 2:
		return
	if Vfx.lite:
		n = maxi(3, n * 2 / 3)
	if cam_d(pos) < 3.5 + s:
		return
	var m := shared_mat(aw)
	var dur := 0.42 + 0.12 * s
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * float(i) / float(n) + randf_range(-0.3, 0.3)
		var d := Vector3(cos(a), up + randf_range(-0.2, 0.35), sin(a)).normalized()
		var mi := mesh_node(puff_mesh(), m)
		var sz := s * randf_range(0.42, 0.62)
		mi.global_position = pos + d * 0.2 * s
		mi.scale = Vector3.ONE * sz * 0.4
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "global_position", pos + d * s * randf_range(1.0, 1.6), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "scale", Vector3.ONE * sz, dur * 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.chain().tween_property(mi, "scale", Vector3.ONE * sz * 0.08, dur * 0.72).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(mi.queue_free)


## 踏一下：脚下云团炸开半圈 + 一圈扇贝边小云环往外推 + 平躺的金色气浪 + 往下飘的几缕云丝
static func step_fx(feet: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	burst(feet + Vector3.DOWN * 0.15, aw, 1.0, 7, -0.15)
	band_ring(feet + Vector3.DOWN * 0.15, Vector3.UP, 0.5, 1.9, aw, 0.34)
	QiFx.wave(feet, 2.2, p["rim"], 0.36, false, 0.04)
	wisps(feet + Vector3.DOWN * 0.3, aw, 3)


## 几缕云丝：小云团慢慢往下飘、拉长、缩没（踏完 / 弹起之后留在空中的「云脚印」）
static func wisps(pos: Vector3, aw: bool, n := 3) -> void:
	if not ok() or Vfx.mute >= 2 or cam_d(pos) < 3.5:
		return
	var m := shared_mat(aw)
	for i in n:
		var mi := mesh_node(puff_mesh(), m)
		var o := Vector3(randf_range(-0.6, 0.6), randf_range(-0.2, 0.1), randf_range(-0.6, 0.6))
		mi.global_position = pos + o
		var sz := randf_range(0.34, 0.5)
		mi.scale = Vector3(sz, sz * 0.8, sz)
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "global_position", pos + o + Vector3.DOWN * randf_range(1.2, 2.0), 0.8).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "scale", Vector3(sz * 0.3, sz * 1.1, sz * 0.3), 0.8).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(mi.queue_free)


## 一条云带：from（尾）→ to（头），宽 w；长出来 0.06 秒、停一下、从尾巴一截截剥掉（life 秒）
static func streak(from: Vector3, to: Vector3, aw: bool, w := 1.0, life := 0.5, flow := 1.5) -> MeshInstance3D:
	if not ok() or Vfx.mute >= 2:
		return null
	var l := from.distance_to(to)
	if l < 0.2:
		return null
	if cam_d(from.lerp(to, 0.5)) < 2.5 + w:
		return null
	var m := band_mat(aw, 1, l)
	m.set_shader_parameter("flow", flow)
	var mi := mesh_node(streak_mesh(), m)
	place_band(mi, from, from.lerp(to, 0.2), w)
	var tw := mi.create_tween()
	tw.tween_method(func(u: float) -> void: _grow_band(mi, from, to, w, u), 0.2, 1.0, 0.06)
	tw.tween_interval(life * 0.25)
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("age", x), 0.0, 1.0, life * 0.75).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	return mi


static func _grow_band(mi: Node3D, a: Vector3, b: Vector3, w: float, u: float) -> void:
	if is_instance_valid(mi):
		place_band(mi, a, a.lerp(b, u), w)


## 一路云带 + 沿路几团云（飞踢 / 下踩 / 流星的轨迹）。s = 粗细
static func cloud_trail(from: Vector3, to: Vector3, aw: bool, s := 0.6, gap := 1.2, life := 0.55) -> void:
	if not ok() or Vfx.mute >= 2:
		return
	var d := to - from
	var l := d.length()
	if l < 0.05:
		return
	streak(from - d.normalized() * 0.3, to, aw, s * 1.6, life)
	if Vfx.lite:
		gap *= 1.6
	var m := shared_mat(aw)
	var n := clampi(int(l / (gap * 1.5)) + 1, 1, 12)
	for i in n:
		var u := (float(i) + 0.5) / float(n)
		var p := from.lerp(to, u) + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.2), randf_range(-0.3, 0.3))
		if cam_d(p) < 4.0 + s * 2.0:
			continue
		var mi := mesh_node(puff_mesh(), m)
		mi.global_position = p
		var sz := s * randf_range(0.7, 1.1)
		mi.scale = Vector3.ONE * sz * 0.4
		var tw := mi.create_tween()
		tw.tween_property(mi, "scale", Vector3.ONE * sz, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "scale", Vector3.ONE * sz * 0.08, life * lerpf(0.6, 1.0, u)).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)


## 一团单独的云（踏云升起时脚下一路冒的）：鼓一下、往下沉一点、缩没
static func puff(pos: Vector3, aw: bool, s := 0.4, life := 0.45) -> void:
	if not ok() or Vfx.mute >= 2 or cam_d(pos) < 3.0:
		return
	var mi := mesh_node(puff_mesh(), shared_mat(aw))
	mi.global_position = pos
	mi.scale = Vector3.ONE * s * 0.5
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * s * 1.15, 0.07)
	tw.parallel().tween_property(mi, "global_position", pos + Vector3.DOWN * 0.5, life)
	tw.tween_property(mi, "scale", Vector3.ONE * s * 0.08, life - 0.07).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)


## 冲出去 / 砸下去的前锋：一圈扇贝边云环立在去向上（法线 = 去向）+ 立着的破空圈（CgFx.ring_warp，金色）
static func air_front(pos: Vector3, dir: Vector3, r: float, aw: bool, rich := false) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-4 else Vector3.DOWN
	band_ring(pos, d, r * 0.45, r * 1.15, aw, 0.3)
	CgFx.ring_warp(pos, d, r, pal(aw)["rim"], 0.32, 0.05)
	if rich and not Vfx.lite:
		CgFx.needles(pos, -d, 3, pal(aw)["rim"], false, 3.0, 0.28, 0.06, 10)


## 一圈扇贝边的云环：从 r0 张到 r1（normal = 云环朝向，UP = 平躺），dur 秒里一块块剥掉
static func band_ring(c: Vector3, normal: Vector3, r0: float, r1: float, aw: bool, dur := 0.45, delay := 0.0) -> MeshInstance3D:
	if not ok() or Vfx.mute >= 2:
		return null
	if cam_d(c) < r1 + 1.5 and absf(normal.dot(Vector3.UP)) < 0.9:
		return null      # 立着的大云环别从镜头前擦过
	var m := band_mat(aw, 2, TAU * r1)
	m.set_shader_parameter("lines", 0.6)
	var mi := mesh_node(ring_mesh(), m)
	var n := normal.normalized() if normal.length_squared() > 1e-4 else Vector3.UP
	var b := Basis.IDENTITY
	if absf(n.dot(Vector3.UP)) < 0.999:
		var x := Vector3.UP.cross(n).normalized()
		var z := x.cross(n).normalized()
		b = Basis(x, n, z)
	elif n.y < 0.0:
		b = Basis(Vector3.RIGHT, PI)
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * maxf(r0, 0.05)), c)
	mi.visible = delay <= 0.0
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void: mi.visible = true)
	tw.tween_property(mi, "global_transform", Transform3D(b.scaled(Vector3.ONE * r1), c), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(x: float) -> void: m.set_shader_parameter("age", x), 0.0, 1.0, dur).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	return mi


## 一圈立着朝镜头的云环（九天踏 / 九霄踏月最高点、觉醒开场）：扇贝边云环张开 + 一圈云球一颗接一颗鼓出来，停一下散掉
static func halo(pos: Vector3, facing: Vector3, r: float, aw: bool, dur := 0.6) -> void:
	if not ok() or cam_d(pos) < 3.0:
		return
	var f := facing.normalized() if facing.length_squared() > 1e-4 else Vector3.FORWARD
	var hr := band_ring(pos, f, r * 0.4, r, aw, dur)
	if hr != null:
		(hr.material_override as ShaderMaterial).set_shader_parameter("glow", 0.5)
	var x := f.cross(Vector3.UP)
	x = x.normalized() if x.length_squared() > 1e-4 else Vector3.RIGHT
	var y := x.cross(f).normalized()
	var m := shared_mat(aw)
	var n := 8 if Vfx.lite else 12
	var sz := clampf(r * 0.26, 0.45, 0.9)
	for i in n:
		var a := TAU * float(i) / float(n)
		var mi := mesh_node(puff_mesh(), m)
		mi.global_position = pos + (x * cos(a) + y * sin(a)) * r * 1.08
		mi.scale = Vector3.ONE * 0.01
		var tw := mi.create_tween()
		tw.tween_interval(0.02 * float(i))
		tw.tween_property(mi, "scale", Vector3.ONE * sz * randf_range(0.85, 1.15), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(maxf(dur - 0.32 - 0.02 * float(i), 0.05))
		tw.tween_property(mi, "scale", Vector3.ONE * 0.02, 0.18).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)


## 砸地的重拳：黑色放射裂纹 + 坑 + 拱起一圈石块 + 冲击环 + 贴地针芒 + 云浪（power 1 = 九天踏、1.6 = 九霄踏月、0.75 = 落云踏）
static func impact_big(c: Vector3, r: float, aw: bool, power := 1.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	stomp_fx(c, r, aw, power >= 1.0)
	Vfx.ground_break(c, 0.9 * power, 2.8)
	Vfx.crater(c, 0.6 * power)
	Vfx.shockwave(c + Vector3.UP * 0.1, Vector3.UP, p["rim"], 1.1 * power)
	CgFx.needles(c + Vector3.UP * 0.1, Vector3.UP, 2, p["rim"], false, r * 0.9, 0.3, 0.07, 18)      # 贴地一圈针芒（统一风格：不用遁光砸地那套发光粒子）
	HeroFx.block_ring(c, r * 0.75, [Color(0.5, 0.48, 0.5), Color(0.34, 0.32, 0.36), p["lo"]], 10 if Vfx.lite else 14, 0.55 * power, 1.1 * power, 0.6)
	if power >= 1.4:
		HeroFx.block_ring(c, r * 1.15, [Color(0.55, 0.53, 0.55), p["lo"]], 10 if Vfx.lite else 16, 0.7, 1.5, 0.7)
		if not Vfx.lite:
			Vfx.space_crack(c + Vector3.UP * 0.6, p["rim"], 2.4, 3, 0.5)


## 余波：落点一圈云浪慢慢往外推、散掉（砸完 1 秒多还看得到砸在哪）
static func linger_ring(c: Vector3, r: float, aw: bool, dur := 1.3) -> void:
	band_ring(c + Vector3.UP * 0.15, Vector3.UP, r * 0.55, r * 1.05, aw, dur, 0.06)
	cloud_wave(c, r, aw, dur, 0.08)


## 飞踢：一条云带顺着蹬出去的路 + 腿上一道金色月牙 + 一道白色小月牙
static func kick_fx(from: Vector3, to: Vector3, aw: bool) -> void:
	if not ok():
		return
	var d := to - from
	var fwd := d.normalized() if d.length_squared() > 0.01 else Vector3.FORWARD
	var p := pal(aw)
	CgFx.slash(to - fwd * 0.4, fwd, Vector3.UP, 2.3, 2, p["rim"], false, 0.28)
	CgFx.slash(to - fwd * 0.2, fwd, Vector3.UP.rotated(fwd, 0.5), 1.6, 1, p["hi"], false, 0.22)
	cloud_trail(from, to - fwd * 0.5, aw, 0.6, 1.1, 0.5)


## 踩着人头弹起：他头顶一朵云「啵」地炸开 + 一圈扇贝云环 + 一圈朝镜头的空间波动
static func head_pop(pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	burst(pos, aw, 1.3, 8, 0.0)
	band_ring(pos, Vector3.UP, 0.5, 2.2, aw, 0.4)
	Vfx.space_ring(pos, 2.0, pal(aw)["rim"], 0.4, 0.05)
	var tb: GDScript = load("res://scripts/inherit/tayun_bu/tb_cloud.gd")
	tb.call("spawn", pos, 0.95, 0.55, aw, false)


## 落地：平躺的扇贝云环往外推 + 云团滚出去 + 平躺气浪 + 立着的震地波动 + 扬尘 + 中心炸云
static func stomp_fx(c: Vector3, r: float, aw: bool, big := false) -> void:
	if not ok():
		return
	var p := pal(aw)
	band_ring(c + Vector3.UP * 0.2, Vector3.UP, r * 0.3, r * (1.3 if big else 1.15), aw, 0.5 if big else 0.4)
	cloud_wave(c, r * (1.25 if big else 1.1), aw, 0.55 if big else 0.42)
	QiFx.wave(c, r * 1.35, p["rim"], 0.45, false, 0.05 if big else 0.04)
	CgFx.ring_warp(c + Vector3.UP * 0.2, Vector3.UP, r * 1.1, p["rim"], 0.45, 0.06)
	Vfx.dust(c, 16 if big else 10, 6.0 if big else 4.5, 1.4 if big else 1.0)
	burst(c + Vector3.UP * 0.3, aw, 1.5 if big else 1.15, 9 if big else 7, 0.6)


## 云浪：一圈云团从中间往外滚出去、边滚边缩没（团大小不跟着半径放大）。离镜头 5 米以内的那几团不放
static func cloud_wave(c: Vector3, r: float, aw: bool, dur := 0.45, delay := 0.0) -> void:
	if not ok() or Vfx.mute >= 2:
		return
	var m := shared_mat(aw)
	var n := clampi(int(r * 3.0), 10, 20)
	if Vfx.lite:
		n = maxi(7, n * 3 / 5)
	var sz := clampf(0.5 + r * 0.12, 0.6, 1.2)
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * float(i) / float(n) + randf_range(-0.12, 0.12)
		var d := Vector3(cos(a), 0.0, sin(a))
		var p1 := c + d * r + Vector3.UP * (0.25 + 0.2 * sz)
		if cam_d(p1) < 5.0:
			continue
		var p0 := c + d * r * 0.25 + Vector3.UP * 0.2
		var mi := mesh_node(puff_mesh(), m)
		mi.global_position = p0
		var k := randf_range(0.8, 1.2)
		mi.scale = Vector3.ONE * sz * 0.3 * k
		mi.visible = delay <= 0.0
		var tw := mi.create_tween()
		if delay > 0.0:
			tw.tween_interval(delay)
			tw.tween_callback(func() -> void: mi.visible = true)
		tw.set_parallel(true)
		tw.tween_property(mi, "global_position", p1, dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "scale", Vector3.ONE * sz * k, dur * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.chain().tween_property(mi, "scale", Vector3.ONE * sz * 0.1, dur * 0.55).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(mi.queue_free)


## 落点预警圈（平躺一圈扇贝云环，半径 = 判定半径），dur 秒里一闪一闪，到点收掉
static func warn_ring(g: Vector3, r: float, dur: float, aw: bool) -> MeshInstance3D:
	if not ok():
		return null
	var m := band_mat(aw, 2, TAU * r)
	m.set_shader_parameter("lines", 0.0)
	var mi := mesh_node(ring_mesh(), m)
	mi.global_position = g + Vector3.UP * 0.05
	mi.scale = Vector3(r * 0.6, 1.0, r * 0.6)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(r, 1.0, r), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("glow", 0.5 + 0.5 * absf(sin(x * 18.0))), 0.0, dur, maxf(dur, 0.05))
	tw.chain().tween_method(func(x: float) -> void: m.set_shader_parameter("age", x), 0.0, 1.0, 0.15)
	tw.chain().tween_callback(mi.queue_free)
	return mi


## 往下冲的一路（老接口）：同 air_front
static func dive_ring(pos: Vector3, dir: Vector3, aw: bool, r := 1.5) -> void:
	air_front(pos, dir, r, aw)


## 云柱（觉醒 Z）：从地面往上冲起一摞云团（h 米）+ 两条竖着往上窜的云带，停一下散掉
static func pillar(g: Vector3, h: float, aw: bool) -> void:
	if not ok():
		return
	var m := shared_mat(aw)
	var n := 7
	for i in n:
		var u := float(i) / float(n - 1)
		var mi := mesh_node(puff_mesh(), m)
		var sz := lerpf(2.0, 1.1, u)
		mi.global_position = g + Vector3.UP * 0.2
		mi.scale = Vector3(sz, 0.2, sz)
		var tw := mi.create_tween()
		tw.tween_interval(0.022 * float(i))
		tw.tween_property(mi, "global_position", g + Vector3(randf_range(-0.2, 0.2), 0.4 + u * h, randf_range(-0.2, 0.2)), 0.16).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(mi, "scale", Vector3.ONE * sz, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.35)
		tw.tween_property(mi, "scale", Vector3.ONE * sz * 0.08, 0.3).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)
	for k in 2:
		var o := Vector3(cos(float(k) * PI), 0.0, sin(float(k) * PI)) * 0.9
		streak(g + o, g + o + Vector3.UP * (h + 1.5), aw, 0.9, 0.6, 3.0)
	band_ring(g + Vector3.UP * 0.2, Vector3.UP, 0.6, 2.6, aw, 0.4)
	CgFx.ring_warp(g + Vector3.UP * 0.3, Vector3.UP, 2.2, pal(aw)["rim"], 0.4, 0.06)


## 新月（觉醒 R 身后升起的那一轮）：立着、朝 facing；r = 半高。rise 秒从下面升上来，停 hold 秒，一截截剥掉。返回节点
static func moon(pos: Vector3, facing: Vector3, r: float, aw: bool, hold := 1.6, rise := 0.5) -> MeshInstance3D:
	if not ok():
		return null
	var m := band_mat(aw, 1, r * 3.0)
	m.set_shader_parameter("scallop", 0.0)
	m.set_shader_parameter("taper", 0.0)
	m.set_shader_parameter("lines", 0.5)
	m.set_shader_parameter("rim_k", 1.6)
	m.set_shader_parameter("near_fade", Vector2(0.0, 0.0))
	var mi := mesh_node(moon_mesh(), m)
	var f := Vector3(facing.x, 0.0, facing.z)
	f = f.normalized() if f.length_squared() > 1e-4 else Vector3.FORWARD
	var b := Basis.looking_at(-f, Vector3.UP)
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * r * 0.2), pos - Vector3.UP * r * 0.8)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.scaled(Vector3.ONE * r), pos), rise).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("glow", x), 1.0, 0.2, rise + 0.3)
	tw.chain().tween_interval(hold)
	tw.chain().tween_method(func(x: float) -> void: m.set_shader_parameter("age", x), 0.0, 1.0, 0.4)
	tw.chain().tween_callback(mi.queue_free)
	return mi


## 云海（觉醒 Q）：脚下铺开一片 r 米的积云（中间一朵大的 + 两圈小的，共用一份材质）+ 一圈扇贝云环，life 秒后散掉。返回根节点
static func sea(c: Vector3, r: float, life: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var m := cloud_mat(aw, 0.05, r * 0.4)
	var root := Node3D.new()
	root.name = "TbSea"
	Vfx.root.add_child(root)
	root.global_position = c + Vector3.UP * 0.35
	var spots: Array = [[Vector2.ZERO, 0.42]]
	var n1 := 5 if Vfx.lite else 6
	for i in n1:
		var a := TAU * float(i) / float(n1) + 0.3
		spots.append([Vector2(cos(a), sin(a)) * 0.55, 0.3])
	if not Vfx.lite:
		for i in 5:
			var a := TAU * float(i) / 5.0 + 0.9
			spots.append([Vector2(cos(a), sin(a)) * 0.86, 0.22])
	var k := 0
	for sp: Array in spots:
		var o: Vector2 = sp[0]
		var rr := float(sp[1]) * r
		var mi := mesh_node(cloud_mesh(), m, root)
		mi.position = Vector3(o.x * r, -0.1 * float(k % 2), o.y * r)
		mi.rotation.y = float(k) * 1.37
		mi.scale = Vector3(rr * 0.2, rr * 0.1, rr * 0.2)
		var tw := mi.create_tween()
		tw.tween_interval(0.03 * float(k))
		tw.tween_property(mi, "scale", Vector3(rr, rr * 0.55, rr), 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		k += 1
	var tw2 := root.create_tween()
	tw2.tween_method(func(x: float) -> void: m.set_shader_parameter("glow", x), 0.9, 0.0, 0.5)
	tw2.tween_property(root, "rotation:y", 0.5, maxf(life - 0.95, 0.1))
	tw2.tween_method(func(x: float) -> void: set_fade(m, x), 1.0, 0.0, 0.45)
	tw2.tween_callback(root.queue_free)
	band_ring(c + Vector3.UP * 0.3, Vector3.UP, r * 0.4, r * 1.15, aw, 0.6)
	QiFx.wave(c, r * 1.1, pal(aw)["rim"], 0.5, false, 0.04)
	return root


## 漫画冲击帧（只本机，觉醒 R 落地那一下；同 zp_fx.manga）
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

## 云团材质（带描边）两套配色、云带 / 云环材质各摆一份；网格先建好（缓存）
static func warm_nodes() -> Array:
	var out: Array = []
	if not ok():
		return out
	for aw: bool in [false, true]:
		var mi := MeshInstance3D.new()
		mi.mesh = cloud_mesh()
		mi.material_override = cloud_mat(aw, 0.035)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
		for mode: int in [1, 2]:
			var mb := MeshInstance3D.new()
			mb.mesh = streak_mesh() if mode == 1 else ring_mesh()
			mb.material_override = band_mat(aw, mode, 4.0)
			mb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.append(mb)
	for mesh: ArrayMesh in [puff_mesh(), seal_mesh(), seg_mesh(), moon_mesh()]:
		var mi2 := MeshInstance3D.new()
		mi2.mesh = mesh
		mi2.material_override = cloud_mat(false, 0.03)
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi2)
	return out
