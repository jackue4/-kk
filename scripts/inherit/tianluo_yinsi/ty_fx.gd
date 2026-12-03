extends RefCounted
## 上古传承「天罗银丝」的画面件（2026-12-02，设计 _tasks/inherit/tianluo_yinsi/DESIGN.md 第七节）：本机和联机共用的静态函数。
## 丝一律「钢蓝深芯 + 银白外沿 + 墨边」（ty_silk.gdshader），单根丝远了按距离加宽；网 / 茧 / 网盘是很多段丝烘在一个网格里。
##   网格：单根丝（单位方棱，沿 -Z）· 地上的网（八辐 + 四圈）· 半球网（八经 + 三纬）· 缠身一圈 · 背后网盘（六辐 + 三圈）· 腕上丝轮 · 茧 · 钉头
##   画面：一闪而过的丝 · 钉进地里 · 网落地 · 收网 · 银屑 · 预警圈 · 漫画冲击帧
## 缓存挂 Vfx.root 的 meta（别用 static var 攥网格）。故意不写 class_name。

const HeroFx := preload("res://scripts/hero_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const SH := preload("res://scripts/inherit/tianluo_yinsi/ty_silk.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")

## 平时（月银）/ 觉醒（霜银冷紫）：芯 core · 外沿 edge · 亮 hi · 墨 ink · 暗部 lo
const PAL := {"core": Color(0.45, 0.62, 0.90), "edge": Color(0.82, 0.86, 0.92), "hi": Color(1.0, 1.0, 1.0), "ink": Color(0.03, 0.04, 0.07), "lo": Color(0.12, 0.14, 0.2)}
const PAL_AW := {"core": Color(0.65, 0.45, 1.0), "edge": Color(0.78, 0.72, 0.98), "hi": Color(1.0, 0.97, 1.0), "ink": Color(0.04, 0.0, 0.08), "lo": Color(0.12, 0.06, 0.22)}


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


## 人面朝哪（同 fz_fx.facing_of）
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


# ---------- 材质 ----------

## 一份丝材质（每个节点自己一份：渐隐 / 发亮各管各的）。strand = 单根丝（远了加宽）
static func silk_mat(aw: bool, strand := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	apply_pal(m, aw)
	m.set_shader_parameter("strand", 1.0 if strand else 0.0)
	return m


static func apply_pal(m: ShaderMaterial, aw: bool) -> void:
	if m == null:
		return
	var p := pal(aw)
	m.set_shader_parameter("col_core", p["core"])
	m.set_shader_parameter("col_edge", p["edge"])
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_ink", p["ink"])


static func set_fade(m: ShaderMaterial, x: float) -> void:
	if m != null:
		m.set_shader_parameter("fade", clampf(x, 0.0, 1.0))


# ---------- 网格（缓存挂 Vfx.root 的 meta）----------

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


## 一段方棱（a → b，半宽 hw）：四个面，UV.x = 沿长度 u0 … u1、UV.y = 横过这一面 0 … 1
static func _prism(st: SurfaceTool, a: Vector3, b: Vector3, hw: float, u0 := 0.0, u1 := 1.0, up_hint := Vector3.UP) -> void:
	var ax := b - a
	if ax.length_squared() < 1e-8:
		return
	var z := ax.normalized()
	var hint := up_hint if absf(z.dot(up_hint.normalized())) < 0.95 else Vector3.RIGHT
	var x := z.cross(hint).normalized() * hw
	var y := x.cross(z).normalized() * hw
	var sides := [[x, y], [y, -x], [-x, -y], [-y, x]]
	for sd: Array in sides:
		var n: Vector3 = (sd[0] as Vector3).normalized()
		var t: Vector3 = sd[1]
		var o: Vector3 = sd[0]
		var p0 := a + o - t
		var p1 := a + o + t
		var p2 := b + o + t
		var p3 := b + o - t
		var uv := [Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0), Vector2(u1, 0.0)]
		var ps := [p0, p1, p2, p3]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_uv(uv[k])
			st.add_vertex(ps[k])


## 单根丝：单位方棱，从原点沿 -Z 到 1，横截面 1 × 1（节点缩放 = 宽 × 宽 × 长）
static func strand_mesh() -> ArrayMesh:
	var c := _cached("ty33_m_strand")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prism(st, Vector3.ZERO, Vector3(0.0, 0.0, -1.0), 0.5)
	return _keep("ty33_m_strand", st.commit())


## 地上的网（半径 1，XZ 平面）：八根辐条 + 四圈螺旋（八边形）
static func web_mesh() -> ArrayMesh:
	var c := _cached("ty33_m_web")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	var hw := 0.02
	for i in n:
		var a := TAU * float(i) / float(n)
		_prism(st, Vector3.ZERO, Vector3(cos(a), 0.0, sin(a)), hw, 0.0, 1.0)
	for ring: float in [0.28, 0.5, 0.72, 0.94]:
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			var sag := ring * 0.92
			var mid := (a0 + a1) * 0.5
			var p0 := Vector3(cos(a0), 0.0, sin(a0)) * ring
			var pm := Vector3(cos(mid), 0.0, sin(mid)) * sag
			var p1 := Vector3(cos(a1), 0.0, sin(a1)) * ring
			_prism(st, p0, pm, hw * 0.85, 0.0, 0.5)
			_prism(st, pm, p1, hw * 0.85, 0.5, 1.0)
	return _keep("ty33_m_web", st.commit())


## 半球网（半径 1）：八根经线 + 三圈纬线（天罗地网的「墙」）
static func dome_mesh() -> ArrayMesh:
	var c := _cached("ty33_m_dome")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := 0.0065
	var seg := 6
	for i in 8:
		var a := TAU * float(i) / 8.0
		for k in seg:
			var t0 := PI * 0.5 * float(k) / float(seg)
			var t1 := PI * 0.5 * float(k + 1) / float(seg)
			var p0 := Vector3(cos(a) * cos(t0), sin(t0), sin(a) * cos(t0))
			var p1 := Vector3(cos(a) * cos(t1), sin(t1), sin(a) * cos(t1))
			_prism(st, p0, p1, hw, float(k) / float(seg), float(k + 1) / float(seg), p0)
	for t: float in [0.12, 0.45, 0.85]:
		var rr := cos(t)
		var yy := sin(t)
		for i in 16:
			var a0 := TAU * float(i) / 16.0
			var a1 := TAU * float(i + 1) / 16.0
			_prism(st, Vector3(cos(a0) * rr, yy, sin(a0) * rr), Vector3(cos(a1) * rr, yy, sin(a1) * rr), hw, float(i) / 16.0, float(i + 1) / 16.0)
	return _keep("ty33_m_dome", st.commit())


## 缠身一圈（半径 1，XZ 平面，十二段）
static func wrap_mesh() -> ArrayMesh:
	var c := _cached("ty33_m_wrap")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var a0 := TAU * float(i) / 12.0
		var a1 := TAU * float(i + 1) / 12.0
		_prism(st, Vector3(cos(a0), 0.0, sin(a0)), Vector3(cos(a1), 0.0, sin(a1)), 0.06, float(i) / 12.0, float(i + 1) / 12.0)
	return _keep("ty33_m_wrap", st.commit())


## 背后网盘（半径 1，XY 平面，+Z 朝后）：六根辐条 + 三圈（六边形，往里略凹）
static func wheel_mesh(rings := 3) -> ArrayMesh:
	var key := "ty33_m_wheel%d" % rings
	var c := _cached(key)
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := 0.09
	for i in 6:
		var a := TAU * float(i) / 6.0 + PI / 6.0
		_prism(st, Vector3.ZERO, Vector3(cos(a), sin(a), 0.0), hw, 0.0, 1.0, Vector3.BACK)
	for k in rings:
		var ring := lerpf(0.36, 0.96, float(k) / float(maxi(rings - 1, 1)))
		for i in 6:
			var a0 := TAU * float(i) / 6.0 + PI / 6.0
			var a1 := TAU * float(i + 1) / 6.0 + PI / 6.0
			var mid := (a0 + a1) * 0.5
			var p0 := Vector3(cos(a0), sin(a0), 0.0) * ring
			var pm := Vector3(cos(mid), sin(mid), 0.0) * ring * 0.86
			var p1 := Vector3(cos(a1), sin(a1), 0.0) * ring
			_prism(st, p0, pm, hw * 0.8, 0.0, 0.5, Vector3.BACK)
			_prism(st, pm, p1, hw * 0.8, 0.5, 1.0, Vector3.BACK)
	# 中心一颗网心
	_prism(st, Vector3(0.0, 0.0, -0.06), Vector3(0.0, 0.0, 0.06), 0.12, 0.0, 1.0)
	return _keep(key, st.commit())


## 腕上丝轮（纺锤，沿 Y 高 1）：中间粗、两头细，再缠两道
static func spindle_mesh() -> ArrayMesh:
	var c := _cached("ty33_m_spindle")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prism(st, Vector3(0.0, -0.5, 0.0), Vector3(0.0, -0.22, 0.0), 0.16, 0.0, 0.3, Vector3.FORWARD)
	_prism(st, Vector3(0.0, -0.22, 0.0), Vector3(0.0, 0.22, 0.0), 0.3, 0.3, 0.7, Vector3.FORWARD)
	_prism(st, Vector3(0.0, 0.22, 0.0), Vector3(0.0, 0.5, 0.0), 0.16, 0.7, 1.0, Vector3.FORWARD)
	for yy: float in [-0.1, 0.1]:
		for i in 8:
			var a0 := TAU * float(i) / 8.0
			var a1 := TAU * float(i + 1) / 8.0
			_prism(st, Vector3(cos(a0) * 0.34, yy, sin(a0) * 0.34), Vector3(cos(a1) * 0.34, yy + 0.02, sin(a1) * 0.34), 0.04)
	return _keep("ty33_m_spindle", st.commit())


## 茧（高 1、半宽约 0.42 的橄榄形）：九圈横丝叠成壳 + 六根斜丝缠过 + 里面一根实心芯（远看是一整块）
static func cocoon_mesh() -> ArrayMesh:
	var c := _cached("ty33_m_cocoon")
	if c != null:
		return c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_prism(st, Vector3(0.0, -0.46, 0.0), Vector3(0.0, 0.46, 0.0), 0.3, 0.0, 1.0, Vector3.FORWARD)
	for k in 9:
		var yy := lerpf(-0.42, 0.42, float(k) / 8.0)
		var rr := 0.42 * sqrt(maxf(1.0 - pow(yy / 0.5, 2.0), 0.05))
		for i in 10:
			var a0 := TAU * float(i) / 10.0 + float(k) * 0.3
			var a1 := TAU * float(i + 1) / 10.0 + float(k) * 0.3
			_prism(st, Vector3(cos(a0) * rr, yy, sin(a0) * rr), Vector3(cos(a1) * rr, yy + 0.03, sin(a1) * rr), 0.07, float(i) / 10.0, float(i + 1) / 10.0)
	for i in 6:
		var a := TAU * float(i) / 6.0
		var prev := Vector3(0.0, -0.48, 0.0)
		for k in 8:
			var u := float(k + 1) / 8.0
			var yy := lerpf(-0.48, 0.48, u)
			var rr := 0.45 * sqrt(maxf(1.0 - pow(yy / 0.5, 2.0), 0.0))
			var aa := a + u * PI * 0.9
			var p := Vector3(cos(aa) * rr, yy, sin(aa) * rr)
			_prism(st, prev, p, 0.035, u - 0.125, u)
			prev = p
	return _keep("ty33_m_cocoon", st.commit())


static func mesh_node(mesh: Mesh, m: Material, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else Vfx.root).add_child(mi)
	return mi


## 单根丝节点的姿态：a → b，宽 w
static func place(mi: Node3D, a: Vector3, b: Vector3, w: float) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.01:
		mi.visible = false
		return
	mi.visible = true
	var z := -d / l
	var up := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.97 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	var y := z.cross(x).normalized()
	mi.global_transform = Transform3D(Basis(x * w, y * w, z * l), a)


# ---------- 画面 ----------

## 一闪而过的丝：a → b 0.06 秒长出来，停 hold 秒，再沿长度断成一节节没掉（射出去 / 钉住 / 拽人那一下）
static func silk_flash(a: Vector3, b: Vector3, aw: bool, hold := 0.12, w := 0.12, glow := 0.6) -> void:
	if not ok() or Vfx.mute >= 2:
		return
	var m := silk_mat(aw, true)
	m.set_shader_parameter("glow", glow)
	var mi := mesh_node(strand_mesh(), m)
	place(mi, a, a.lerp(b, 0.05), w)
	var tw := mi.create_tween()
	tw.tween_method(func(u: float) -> void: _grow(mi, a, b, w, u), 0.05, 1.0, 0.06)
	tw.tween_interval(hold)
	tw.tween_method(func(x: float) -> void: set_fade(m, x), 1.0, 0.0, 0.22)
	tw.tween_callback(mi.queue_free)


static func _grow(mi: Node3D, a: Vector3, b: Vector3, w: float, u: float) -> void:
	if is_instance_valid(mi):
		place(mi, a, a.lerp(b, u), w)


## 荡丝的弧线拖尾（2026-12-02 美术打磨）：一段 a → b 的粗丝，出来时最亮、life 秒里沿长度断成一节节没掉。
## 荡的时候每 0.035 秒一段首尾相接 = 身后一道银蓝的弧（「仙侠水墨版的蜘蛛侠」）
static func arc_seg(a: Vector3, b: Vector3, aw: bool, w := 0.22, life := 0.38) -> void:
	if not ok() or Vfx.mute >= 2 or a.distance_to(b) < 0.05:
		return
	var cam := Vfx.root.get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_to(b) < 2.5:
		return
	var m := silk_mat(aw, true)
	m.set_shader_parameter("glow", 0.9)
	m.set_shader_parameter("seg_n", 4.0)
	var mi := mesh_node(strand_mesh(), m)
	place(mi, a, b, w)
	var tw := mi.create_tween()
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("glow", x), 0.9, 0.2, life * 0.4)
	tw.tween_method(func(x: float) -> void: set_fade(m, x), 1.0, 0.0, life * 0.6)
	tw.tween_callback(mi.queue_free)


## 松手甩出去：去向上一圈立着的破空圈 + 往后甩的一簇速度线 + 两片断续气浪弧 + 一圈朝镜头的波
static func release_fx(pos: Vector3, vdir: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	var d := vdir.normalized() if vdir.length_squared() > 1e-4 else Vector3.FORWARD
	CgFx.ring_warp(pos + d * 0.6, d, 1.8, p["core"], 0.32, 0.06)
	CgFx.needles(pos, -d, 3, p["core"], false, 4.5, 0.3, 0.07, 14)
	CgFx.tear(pos + d * 0.4, d, 1.0, 2.4, 0.3)
	Vfx.space_ring(pos, 1.5, p["edge"], 0.3, 0.04)


## 挂点：射到的地方 / 凌空结网的那一点，一圈朝镜头的波 + 银屑 + 一圈往外的小针（「啪」地钉住）
static func anchor_fx(pos: Vector3, aw: bool, air_web: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	Vfx.space_ring(pos, 1.6 if air_web else 1.1, p["core"], 0.35, 0.05)
	CgFx.needles(pos, Vector3.UP, 1, p["edge"], false, 1.4 if air_web else 1.0, 0.25, 0.05, 10)
	shards(pos, aw, 0.8)


## 钉头扎进去：一小撮银屑 + 一圈朝镜头的小波动（钉进远处地形的不放波动：远处一团白光球比丝还显眼）
static func pin_fx(pos: Vector3, aw: bool, s := 1.0, ring := true) -> void:
	if not ok():
		return
	var p := pal(aw)
	CgFx.needles(pos, Vector3.UP, 1, p["edge"], false, 0.9 * s, 0.22, 0.05, 8)      # 银屑 = 一簇针芒（统一风格：不用写实火星粒子）
	if ring:
		Vfx.space_ring(pos, 0.9 * s, p["core"], 0.3, 0.03)


## 丝断 / 收掉：一地银屑（亮的、带墨的两色）
static func shards(pos: Vector3, aw: bool, s := 1.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	CgFx.needles(pos, Vector3.UP, 1, p["hi"], false, 1.3 * s, 0.3, 0.05, 12)
	CgFx.needles(pos, Vector3.UP, 2, p["core"], false, 1.0 * s, 0.28, 0.05, 8)


## 网落地：平躺的一圈气浪 + 立着的震地波动 + 钉角扬尘
static func net_land(c: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var p := pal(aw)
	QiFx.wave(c, r * 1.15, p["core"], 0.4, false, 0.04)
	CgFx.ring_warp(c + Vector3.UP * 0.2, Vector3.UP, r, p["edge"], 0.4, 0.05)
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		Vfx.dust(c + Vector3(cos(a), 0.0, sin(a)) * r * 0.94, 4, 2.5, 0.6)


## 收网那一下：中心一圈立着的空间波动 + 平躺往里收的气浪 + 朝镜头的波
static func reel_fx(c: Vector3, aw: bool, r := 3.0) -> void:
	if not ok():
		return
	var p := pal(aw)
	CgFx.ring_warp(c, Vector3.UP, r, p["core"], 0.45, 0.06)
	QiFx.wave(c, r * 1.3, p["edge"], 0.35, true, 0.04)
	Vfx.space_ring(c + Vector3.UP * 0.8, r * 0.7, p["hi"], 0.4, 0.05)
	shards(c + Vector3.UP * 0.6, aw, 1.4)
	# 收紧那一下：四周往里收的一圈针 + 两片墨色气浪弧（不只是一圈光）
	CgFx.needles(c + Vector3.UP * 0.8, Vector3.UP, 1, p["core"], false, r * 0.9, 0.3, 0.06, 16)
	CgFx.tear(c + Vector3.UP * 0.8, Vector3.RIGHT, r * 0.4, r * 0.9, 0.3)
	CgFx.tear(c + Vector3.UP * 0.8, Vector3.FORWARD, r * 0.4, r * 0.9, 0.3)


## 平躺的预警圈（一圈丝，半径 = 判定半径），dur 秒里一闪一闪
static func warn_ring(g: Vector3, r: float, dur: float, aw: bool) -> MeshInstance3D:
	if not ok():
		return null
	var m := silk_mat(aw)
	var mi := mesh_node(wrap_mesh(), m)
	mi.global_position = g + Vector3.UP * 0.06
	mi.scale = Vector3(r, maxf(r * 0.35, 1.0), r)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("glow", 0.3 + 0.7 * absf(sin(x * 16.0))), 0.0, dur, maxf(dur, 0.05))
	tw.chain().tween_method(func(x: float) -> void: set_fade(m, x), 1.0, 0.0, 0.15)
	tw.chain().tween_callback(mi.queue_free)
	return mi


## 漫画冲击帧（只本机，觉醒 R 踏碎茧那一下；同 zp_fx.manga）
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
	if not ok():
		return out
	for aw: bool in [false, true]:
		for strand: bool in [false, true]:
			var mi := MeshInstance3D.new()
			mi.mesh = strand_mesh() if strand else web_mesh()
			mi.material_override = silk_mat(aw, strand)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.append(mi)
	for mesh: ArrayMesh in [dome_mesh(), wrap_mesh(), wheel_mesh(3), wheel_mesh(4), spindle_mesh(), cocoon_mesh()]:
		var mi2 := MeshInstance3D.new()
		mi2.mesh = mesh
		mi2.material_override = silk_mat(false)
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi2)
	return out
