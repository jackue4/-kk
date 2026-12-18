extends RefCounted
## 上古传承「赤棘血池」的画面件（2026-12-02，灵阶 · 魂；设计 _tasks/inherit/chiji_xuechi/DESIGN.md 第九节）。
## 都是静态函数：本机（kit_chiji_xuechi）和别人机器上（remote_fx）调同一个。动漫渲染风：暗部压到近黑的血红 + 骨白刺尖 + 墨线，不做写实血浆。
## 不新写 3D 着色器：荆棘 / 刺丛 / 血鞭 / 荆冠 / 血池 / 血珠全走化龙的 dragon_half + dragon_half_outline（换配色 uniform）；
##   空间波动 CgFx.ring_warp / QiFx.wave / Vfx.space_ring，刀光 CgFx.slash，地裂 Vfx.ground_break，破坏 kit.trench / blast，冲击帧 manga_frame（只给终结）。
##   刺丛一排用 MultiMesh（一排一次绘制，手机档也省）。
##   网格（缓存在 Vfx.root 的 meta）：thorn（弯刺，往 +Y 长 1）· spikes（一丛三根）· crown（荆冠：一圈箍 + 十根刺，半径 1）· pool（血池面：深红面 + 一圈参差立着的血浪边，半径 1）·
##     drop（血珠）· ring（XZ 厚环）
## 所有临时节点进组 GROUP。延时回调只攥数值 / WeakRef。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")

const GROUP := "cx43_fx"

## 血（血红本体 + 近黑暗部 + 血光 + 骨白），觉醒血月（更暗的红 + 赤光 + 月白）；棘（棘黑 + 骨白刺尖）
const BLOOD := {"hi": Color(0.72, 0.04, 0.12), "lo": Color(0.14, 0.01, 0.04), "glow": Color(1.0, 0.3, 0.3),
	"accent": Color(0.95, 0.9, 0.85), "line": Color(0.05, 0.0, 0.01)}
const BLOOD_AW := {"hi": Color(0.5, 0.02, 0.07), "lo": Color(0.04, 0.0, 0.01), "glow": Color(1.0, 0.12, 0.15),
	"accent": Color(0.96, 0.94, 0.9), "line": Color(0.0, 0.0, 0.0)}
const THORN := {"hi": Color(0.36, 0.05, 0.08), "lo": Color(0.08, 0.01, 0.02), "glow": Color(1.0, 0.28, 0.26),
	"accent": Color(0.95, 0.9, 0.85), "line": Color(0.03, 0.0, 0.01)}
const THORN_AW := {"hi": Color(0.18, 0.01, 0.03), "lo": Color(0.02, 0.0, 0.0), "glow": Color(1.0, 0.1, 0.12),
	"accent": Color(0.96, 0.94, 0.9), "line": Color(0.0, 0.0, 0.0)}


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func pal(aw: bool, kind := "blood") -> Dictionary:
	if kind == "thorn":
		return THORN_AW if aw else THORN
	return BLOOD_AW if aw else BLOOD


static func glow(aw: bool) -> Color:
	return Color(1.0, 0.14, 0.18) if aw else Color(0.95, 0.16, 0.2)


# ---------------------------------------------------------------- 材质

static func mat(aw: bool, kind := "blood", line_w := 0.014) -> ShaderMaterial:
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


static func apply_pal(m: ShaderMaterial, aw: bool, kind := "blood") -> void:
	if m == null:
		return
	var p: Dictionary = pal(aw, kind)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", 3.6 if aw else 3.0)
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


static func pulse(holder: Node, m: ShaderMaterial, v: float, dur: float) -> void:
	if m == null or holder == null or not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	m.set_shader_parameter("pulse", minf(v, 0.9))
	var tw := holder.create_tween()
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("pulse", x), minf(v, 0.9), 0.0, dur)


# ---------------------------------------------------------------- 网格

static func _cached(key: String, build: Callable) -> ArrayMesh:
	var k := "cx43_m_" + key
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: ArrayMesh = build.call()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


static func _p(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float, hint: Vector3,
		shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	DragonBody._prism(st, a, b, wa, wb, ha, hb, hint, shade, gl, acc)


## 一根弯刺（根在原点往 +Y 长 1、尖往 +X 勾）：棘黑的身、红光的棱、骨白的尖
static func _thorn(st: SurfaceTool, base: Vector3, up: Vector3, bend: Vector3, h: float, w: float) -> void:
	var a := base
	var b := base + up * h * 0.45 + bend * h * 0.06
	var c := base + up * h * 0.8 + bend * h * 0.2
	var d := base + up * h + bend * h * 0.36
	var hint := bend.cross(up) if bend.cross(up).length_squared() > 1e-4 else Vector3(0, 0, 1)
	# 棘黑的身（几乎不发光，只靠墨线和一点暗红读形）→ 骨白的尖（只有尖端那一截亮）
	_p(st, a, b, w, w * 0.62, w, w * 0.62, hint, Vector2(0.0, 0.3), Vector2(0.0, 0.0))
	_p(st, b, c, w * 0.62, w * 0.3, w * 0.62, w * 0.3, hint, Vector2(0.3, 0.6), Vector2(0.0, 0.08))
	_p(st, c, d, w * 0.3, 0.008, w * 0.3, 0.008, hint, Vector2(0.9, 1.0), Vector2(0.1, 0.55), 1.0)


static func thorn_mesh() -> ArrayMesh:
	return _cached("thorn", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_thorn(st, Vector3.ZERO, Vector3.UP, Vector3.RIGHT, 1.0, 0.34)
		return st.commit())


## 一丛三根（中间高的 + 两根矮的往外撇）：E 的刺 / 池刺 / 墙
static func spikes_mesh() -> ArrayMesh:
	return _cached("spikes", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_thorn(st, Vector3.ZERO, Vector3.UP, Vector3(0.3, 0, 0.2).normalized(), 1.0, 0.3)
		_thorn(st, Vector3(0.18, 0, 0.1), Vector3(0.45, 1, 0.1).normalized(), Vector3(1, 0, 0), 0.62, 0.22)
		_thorn(st, Vector3(-0.16, 0, -0.08), Vector3(-0.4, 1, -0.2).normalized(), Vector3(-1, 0, -0.3).normalized(), 0.55, 0.2)
		_thorn(st, Vector3(0.02, 0, -0.18), Vector3(0.1, 1, -0.5).normalized(), Vector3(0, 0, -1), 0.42, 0.16)
		return st.commit())


## 荆冠（XZ 平面的一圈箍 + 十根往外上撇的刺，半径 1）
static func crown_mesh() -> ArrayMesh:
	return _cached("crown", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var n := 18
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			var p0 := Vector3(cos(a0), sin(a0 * 3.0) * 0.04, sin(a0))
			var p1 := Vector3(cos(a1), sin(a1 * 3.0) * 0.04, sin(a1))
			var e := (p1 - p0) * 0.08
			_p(st, p0 - e, p1 + e, 0.16, 0.16, 0.14, 0.14, Vector3.UP, Vector2(0.2, 0.3), Vector2(0.0, 0.1))
		for k in 10:
			var a := TAU * float(k) / 10.0
			var rd := Vector3(cos(a), 0.0, sin(a))
			var tang := Vector3(-sin(a), 0.0, cos(a))
			_thorn(st, rd * 1.0, (Vector3.UP + rd * 0.35).normalized(), tang, 0.55 + 0.15 * float(k % 2), 0.16)
		return st.commit())


## 血池面（半径 1）：深红的面（一圈楔形）+ 一圈参差立着的血浪边（亮红、发一点光）
static func pool_mesh() -> ArrayMesh:
	return _cached("pool", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var n := 24
		var c := Vector3(0, 0.03, 0)
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			var j0 := 0.92 + 0.06 * sin(a0 * 5.0)
			var j1 := 0.92 + 0.06 * sin(a1 * 5.0)
			var p0 := Vector3(cos(a0) * j0, 0.03, sin(a0) * j0)
			var p1 := Vector3(cos(a1) * j1, 0.03, sin(a1) * j1)
			# 面：楔形（中心 → 外沿），法线朝上
			DragonBody._quad(st, [c, p1, p0, p0], [c - Vector3.UP, c - Vector3.UP, c - Vector3.UP, c - Vector3.UP],
					[0.05, 0.14, 0.14, 0.14], [0.0, 0.0, 0.0, 0.0], 0.0)
			# 血浪边：一节一节立着的，矮而参差（高了离镜头近的那段会挡住半个屏幕）
			var h := 0.06 + 0.1 * absf(sin(a0 * 7.0 + 1.3))
			var e := (p1 - p0) * 0.1
			_p(st, p0 - e + Vector3.UP * h * 0.5, p1 + e + Vector3.UP * h * 0.5, 0.08, 0.08, h, h, Vector3.UP, Vector2(0.6, 0.85), Vector2(0.1, 0.25))
		return st.commit())


## 血珠（一颗小方珠，往下拖一点尖）
static func drop_mesh() -> ArrayMesh:
	return _cached("drop", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_p(st, Vector3(0, -0.6, 0), Vector3(0, 0.0, 0), 0.02, 0.5, 0.02, 0.5, Vector3(0, 0, 1), Vector2(0.4, 0.8), Vector2(0.1, 0.4))
		_p(st, Vector3(0, 0.0, 0), Vector3(0, 0.4, 0), 0.5, 0.2, 0.5, 0.2, Vector3(0, 0, 1), Vector2(0.8, 1.0), Vector2(0.4, 0.9))
		return st.commit())


static func ring_mesh() -> ArrayMesh:
	return _cached("ring", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var n := 32
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			var e := (a1 - a0) * 0.08
			var p0 := Vector3(cos(a0 - e), 0.06, sin(a0 - e))
			var p1 := Vector3(cos(a1 + e), 0.06, sin(a1 + e))
			_p(st, p0, p1, 0.08, 0.08, 0.3, 0.3, Vector3.UP, Vector2(0.9, 0.9), Vector2(0.2, 0.2))
		return st.commit())


# ---------------------------------------------------------------- 小工具

static func _mi(mesh: Mesh, m: Material, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group(GROUP)
	(parent if parent != null else Vfx.root).add_child(mi)
	return mi


static func _basis_y(normal: Vector3) -> Basis:
	var y := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	return Basis(x, y, x.cross(y))


static func _look(dir: Vector3) -> Basis:
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	return Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)


static func _cam_d(p: Vector3) -> float:
	if Vfx.root == null or not Vfx.root.is_inside_tree():
		return INF
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else INF


static func _expire(n: Node, sec: float) -> void:
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return
	var st := n.create_tween()
	st.tween_interval(maxf(sec, 0.01))
	st.tween_callback(n.queue_free)


static func _later(sec: float, fn: Callable) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	if sec <= 0.0:
		fn.call()
		return
	var t := Vfx.root.get_tree().create_timer(sec, false)
	t.timeout.connect(func() -> void:
		if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree():
			fn.call())


static func sfx(name: String, db := 0.0, pitch := 1.0) -> void:
	var s: GDScript = load("res://scripts/sfx.gd")
	if s != null:
		s.call("play", name, db, pitch)


static func ring(pos: Vector3, normal: Vector3, r0: float, r1: float, dur: float, aw: bool, delay := 0.0) -> void:
	if not ok():
		return
	if absf(normal.normalized().dot(Vector3.UP)) < 0.7 and _cam_d(pos) < 4.5 + r0 * 0.5:
		return
	var m := mat(aw, "blood", 0.03)
	var mi := _mi(ring_mesh(), m)
	var b := _basis_y(normal)
	mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(r0, 1.0, r0)), pos)
	mi.visible = delay <= 0.0
	var wr: WeakRef = weakref(mi)
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void:
			var n: Node3D = wr.get_ref() as Node3D
			if n != null:
				n.visible = true)
	tw.tween_method(func(r: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			n.global_transform = Transform3D(b * Basis.from_scale(Vector3(r, 1.0, r)), pos), r0, r1, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var tf := mi.create_tween()
	tf.tween_interval(delay + dur * 0.5)
	tf.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, dur * 0.5)
	tf.tween_callback(mi.queue_free)


## 地上的红纹预警圈（脉动）+ 一圈往里收的
static func warn(p: Vector3, r: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var m := mat(aw, "blood", 0.03)
	var mi := _mi(ring_mesh(), m)
	var wr: WeakRef = weakref(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			var k := 1.0 + 0.03 * sin(t * 26.0)
			n.global_transform = Transform3D(Basis.from_scale(Vector3(r * k, 0.6, r * k)), p)
			m.set_shader_parameter("pulse", 0.2 + 0.2 * sin(t * 26.0)), 0.0, dur, dur)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.12)
	tw.tween_callback(mi.queue_free)
	ring(p, Vector3.UP, r, 0.4, dur, aw)
	Vfx.ground_break(p, 0.5, minf(dur + 0.3, 1.4))


static func tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var m := ShaderMaterial.new()
	m.shader = TEAR
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 0.9)
	m.set_shader_parameter("col_a", (pal(aw)["line"] as Color))
	m.set_shader_parameter("col_b", (pal(aw)["hi"] as Color))
	var mi := _mi(CgFx._fx_quad(), m)
	var z := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var ref := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var xx := ref.cross(z).normalized()
	var b := Basis(xx, z.cross(xx), z).rotated(z, randf() * TAU)
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * r0 * 2.0), pos)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.scaled(Vector3.ONE * r1 * 2.0), pos), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur)
	tw.chain().tween_callback(mi.queue_free)


static func hit_ring(pos: Vector3, dir: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var g := glow(aw)
	Vfx.space_ring(pos, 1.6 if big else 1.2, g, 0.36, 0.05 if big else 0.035)
	ring(pos, dir, 0.4, 1.4 if big else 1.0, 0.24, aw)
	Vfx.hit(pos, dir, g, 1.0 if big else 0.7)


# ---------------------------------------------------------------- E 棘刺突

## 一线红裂缝：从 a 往 b 走 dur 秒（地上一道深红的缝 + 亮红的芯，走完停 hold 秒再淡）
static func crack_line(a: Vector3, b: Vector3, dur: float, hold: float, aw: bool) -> void:
	if not ok():
		return
	var d := b - a
	var L := d.length()
	if L < 0.3:
		return
	var st := DragonBody._begin()
	var n := maxi(int(L / 0.8), 2)
	var side := Vector3(d.z, 0.0, -d.x).normalized()
	var prev := Vector3.ZERO
	for i in n:
		var t := float(i + 1) / float(n)
		var p := Vector3(0, 0.04, -t) + side * (0.08 * sin(float(i) * 2.3)) / maxf(L, 0.01)
		_p(st, prev, p, 0.11 / L, 0.09 / L, 0.05, 0.05, Vector3.UP, Vector2(0.15, 0.2), Vector2(0.0, 0.0))
		_p(st, prev + Vector3.UP * 0.02, p + Vector3.UP * 0.02, 0.04 / L, 0.03 / L, 0.03, 0.03, Vector3.UP, Vector2(1.0, 1.0), Vector2(1.0, 1.0))
		prev = p
	var m := mat(aw, "blood", 0.01)
	var mi := _mi(st.commit(), m)
	var bz := Basis.looking_at(Vector3(d.x, 0.0, d.z).normalized() if Vector2(d.x, d.z).length() > 0.01 else Vector3.FORWARD, Vector3.UP)
	var wr: WeakRef = weakref(mi)
	mi.global_transform = Transform3D(bz * Basis.from_scale(Vector3(L, 1.0, 0.01 * L)), a)
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		var nn: Node3D = wr.get_ref() as Node3D
		if nn != null:
			nn.global_transform = Transform3D(bz * Basis.from_scale(Vector3(L, 1.0, maxf(k, 0.01) * L)), a), 0.0, 1.0, dur)
	tw.tween_interval(hold)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.25)
	tw.tween_callback(mi.queue_free)


## 一排刺丛：pts[i] 地面点，at[i] 秒时冒出来（0.12 秒弹到 1.15 再回 1）、停 hold 秒、往下缩回去。h = 刺高（米）。MultiMesh 一次画完
static func spike_row(pts: Array, at: Array, h: float, hold: float, aw: bool, near_k := 1.0) -> void:
	if not ok() or pts.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = spikes_mesh()
	mm.instance_count = pts.size()
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat(aw, "thorn", 0.04)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.add_to_group(GROUP)
	Vfx.root.add_child(mmi)
	var aabb := AABB(pts[0], Vector3.ZERO)
	for p: Vector3 in pts:
		aabb = aabb.expand(p).expand(p + Vector3.UP * h)
	mmi.custom_aabb = aabb.grow(2.0)
	var rots: Array = []
	var hk: Array = []      # 每丛的高矮：near_k < 1 = 一排里近处的矮、远处的高（透视里远处要大一号，近处别挡住后面那一路）
	for i in pts.size():
		rots.append(randf() * TAU)
		var u := float(i) / float(maxi(pts.size() - 1, 1))
		hk.append(lerpf(near_k, 1.0, u) * randf_range(0.88, 1.1))
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), pts[i]))
	var last: float = 0.0
	for v: Variant in at:
		last = maxf(last, float(v))
	var total := last + 0.12 + hold + 0.25
	var wr: WeakRef = weakref(mmi)
	var tw := mmi.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: MultiMeshInstance3D = wr.get_ref() as MultiMeshInstance3D
		if n == null:
			return
		for i in pts.size():
			var e := t - float(at[i])
			var k := 0.0
			if e > 0.0:
				if e < 0.08:
					k = e / 0.08 * 1.15
				elif e < 0.14:
					k = lerpf(1.15, 1.0, (e - 0.08) / 0.06)
				elif e < 0.14 + hold:
					k = 1.0
				else:
					k = maxf(1.0 - (e - 0.14 - hold) / 0.25, 0.0)
			var s := maxf(k, 0.001) * float(hk[i])
			n.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(rots[i])).scaled(Vector3(h * 0.55 * s, h * s, h * 0.55 * s)), pts[i])), 0.0, total, total)
	tw.tween_callback(mmi.queue_free)
	# 每丛冒出来那一下：地裂 + 碎石
	var p0: Dictionary = pal(aw)
	for i in pts.size():
		var pp: Vector3 = pts[i]
		_later(float(at[i]), func() -> void:
			if ok():
				Vfx.debris(pp + Vector3.UP * 0.2, Vector3.UP, [p0["lo"], p0["hi"], Color(0.3, 0.28, 0.3)], 3 if not Vfx.lite else 2, 5.0, 0.6))
	_expire(mmi, total + 1.0)


# ---------------------------------------------------------------- Z 血鞭

## 鞭网格（沿 -Z 0 → -length，一节一节的藤 + 每节两根小刺）：按长度现搭
static func whip_mesh(length: float) -> ArrayMesh:
	var st := DragonBody._begin()
	var link := 0.5
	var n := maxi(int(ceil(length / link)), 1)
	for i in n:
		var z0 := -float(i) * link
		var z1 := -minf(float(i + 1) * link, length + 0.05)
		var w := lerpf(0.16, 0.08, float(i) / float(n))
		_p(st, Vector3(0, 0, z0 + 0.02), Vector3(0, 0, z1 - 0.02), w, w * 0.9, w, w * 0.9, Vector3(0, 1, 0) if i % 2 == 0 else Vector3(1, 1, 0).normalized(),
				Vector2(0.15, 0.35), Vector2(0.0, 0.2))
		var zm := (z0 + z1) * 0.5
		var sd := 1.0 if i % 2 == 0 else -1.0
		_thorn(st, Vector3(0, 0, zm), Vector3(sd, 0.6, 0).normalized(), Vector3(0, 0, 1), 0.22, 0.06)
		_thorn(st, Vector3(0, 0, zm - 0.2), Vector3(-sd, -0.4, 0).normalized(), Vector3(0, 0, 1), 0.18, 0.05)
	# 鞭梢：一根大骨刺
	_thorn(st, Vector3(0, 0, -length), Vector3(0, 0, -1), Vector3(0, 1, 0), 0.45, 0.12)
	return st.commit()


## 一条血鞭从 from 沿 dir 甩到 length（travel 秒），返回节点（whip_retract 收回）
static func whip(from: Vector3, dir: Vector3, length: float, travel: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var m := mat(aw, "thorn", 0.025)
	var mi := _mi(whip_mesh(length), m)
	var b := _look(d)
	mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(1, 1, 0.02)), from)
	mi.set_meta("b", b)
	var wr: WeakRef = weakref(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			# 甩出去时鞭身往上拱一下再拉直
			var arch := sin(k * PI) * 0.12
			n.global_transform = Transform3D(b.rotated(b.x, arch) * Basis.from_scale(Vector3(1, 1, k)), from), 0.02, 1.0, maxf(travel, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	CgFx.slash(from + d * 0.8, d, Vector3.UP.cross(d).normalized(), 2.2, 140, glow(aw), false, 0.2)
	_expire(mi, travel + 2.0)
	return mi


static func whip_retract(w: Node3D, dur: float) -> void:
	if w == null or not is_instance_valid(w):
		return
	var b: Basis = w.get_meta("b", w.global_basis)
	var m := w.material_override as ShaderMaterial
	var p := w.global_position
	var wr: WeakRef = weakref(w)
	var tw := w.create_tween()
	tw.tween_method(func(k: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			n.global_transform = Transform3D(b * Basis.from_scale(Vector3(1, 1, maxf(k, 0.02))), p), 1.0, 0.02, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.1)
	tw.tween_callback(w.queue_free)


# ---------------------------------------------------------------- 吸血 / 反刺 / 血价

## 血珠从 from 沿弧线飞回 to_node（n 颗、dur 秒）
static func leech(from: Vector3, to_node: Node3D, n: int, dur: float, aw: bool) -> void:
	if not ok():
		return
	var tw_r: WeakRef = weakref(to_node) if to_node != null else null
	if Vfx.lite:
		n = maxi(n * 2 / 3, 2)
	for k in n:
		var m := mat(aw, "blood", 0.008)
		var mi := _mi(drop_mesh(), m)
		var side := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * randf_range(0.5, 1.4)
		var sc := randf_range(0.16, 0.24)
		var wr: WeakRef = weakref(mi)
		mi.global_position = from
		var tw := mi.create_tween()
		tw.tween_interval(0.03 * float(k))
		tw.tween_method(func(t: float) -> void:
			var nn: Node3D = wr.get_ref() as Node3D
			if nn == null:
				return
			var to := from + Vector3.UP
			var tn: Node3D = tw_r.get_ref() as Node3D if tw_r != null else null
			if tn != null:
				to = tn.call("center") if tn.has_method("center") else tn.global_position + Vector3.UP
			var mid := from.lerp(to, 0.5) + Vector3.UP * 1.3 + side
			var a := from.lerp(mid, t)
			var b := mid.lerp(to, t)
			var v := b - a
			nn.global_transform = Transform3D(_basis_y(-v if v.length_squared() > 1e-4 else Vector3.DOWN) * Basis.from_scale(Vector3.ONE * sc * (1.0 - 0.4 * t)), a.lerp(b, t)), 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)
		_expire(mi, dur + 1.0)


## 反刺：受击的人身上一圈刺弹出来一下（挂在 body 上的刺丛）+ 攻击方身上一个红色朝镜头的波
static func thorns(at: Vector3, attacker_pos: Vector3, aw: bool) -> void:
	if not ok():
		return
	var pts: Array = []
	var times: Array = []
	for k in 6:
		var a := TAU * float(k) / 6.0
		pts.append(at + Vector3(cos(a), -0.6, sin(a)) * 0.55)
		times.append(0.0)
	spike_row(pts, times, 1.1, 0.12, aw)
	Vfx.space_ring(attacker_pos, 1.0, glow(aw), 0.3, 0.04)
	Vfx.hit(attacker_pos, (attacker_pos - at).normalized(), glow(aw), 0.6)
	sfx("block", -8.0, 0.6)


## 割血：手腕一道血喷（几颗血珠往外甩、落地一小摊）
static func cost(at: Vector3, dir: Vector3, aw: bool) -> void:
	if not ok():
		return
	for k in 5:
		var m := mat(aw, "blood", 0.008)
		var mi := _mi(drop_mesh(), m)
		var v := (dir + Vector3(randf_range(-0.5, 0.5), randf_range(0.2, 0.8), randf_range(-0.5, 0.5))).normalized() * randf_range(2.5, 4.0)
		var sc := randf_range(0.14, 0.2)
		var wr: WeakRef = weakref(mi)
		mi.global_position = at
		var tw := mi.create_tween()
		tw.tween_method(func(t: float) -> void:
			var nn: Node3D = wr.get_ref() as Node3D
			if nn != null:
				var p := at + v * t + Vector3.DOWN * 4.9 * t * t
				var vv := v + Vector3.DOWN * 9.8 * t
				nn.global_transform = Transform3D(_basis_y(-vv) * Basis.from_scale(Vector3.ONE * sc), p), 0.0, 0.4, 0.4)
		tw.tween_callback(mi.queue_free)
	sfx("hit", -12.0, 0.6)


# ---------------------------------------------------------------- R 血祭：六面荆棘墙

## 六面墙（每面一排 3 丛刺），从半径 r0 合拢到 r1（close 秒），夹完碎掉。返回节点
static func cage(center: Vector3, r0: float, r1: float, close: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var h := Node3D.new()
	h.add_to_group(GROUP)
	Vfx.root.add_child(h)
	h.global_position = center
	var m := mat(aw, "thorn", 0.05)
	var walls: Array = []
	for k in 6:
		var a := TAU * float(k) / 6.0
		var w := Node3D.new()
		h.add_child(w)
		for j in 3:
			var sp := MeshInstance3D.new()
			sp.mesh = spikes_mesh()
			sp.material_override = m
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sp.position = Vector3((float(j) - 1.0) * 0.55, 0.0, 0.0)
			sp.scale = Vector3(1.3, 3.2 - 0.6 * absf(float(j) - 1.0), 1.3)
			sp.rotation.y = randf() * TAU
			w.add_child(sp)
		walls.append([w, a])
	var hw: WeakRef = weakref(h)
	var tw := h.create_tween()
	tw.tween_method(func(t: float) -> void:
		var hh: Node3D = hw.get_ref() as Node3D
		if hh == null:
			return
		var rise := clampf(t / 0.12, 0.0, 1.0)
		var u := clampf((t - 0.1) / maxf(close - 0.1, 0.05), 0.0, 1.0)
		var r := lerpf(r0, r1, u * u)
		for wa: Array in walls:
			var w: Node3D = wa[0]
			if is_instance_valid(w):
				var a: float = wa[1]
				var rd := Vector3(cos(a), 0.0, sin(a))
				w.transform = Transform3D(Basis.looking_at(-rd, Vector3.UP).scaled(Vector3(1.0, maxf(rise, 0.02), 1.0)), rd * r), 0.0, close, close)
	tw.tween_interval(0.12)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.25)
	tw.tween_callback(h.queue_free)
	_expire(h, close + 1.5)
	return h


static func cage_crush(center: Vector3, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	var p: Dictionary = pal(aw, "thorn")
	QiFx.wave(center, 5.0, g, 0.35, false, 0.06)
	CgFx.ring_warp(center + Vector3.UP * 1.0, Vector3.UP, 3.5, g, 0.35, 0.06)
	Vfx.debris(center + Vector3.UP * 1.0, Vector3.UP, [p["lo"], p["hi"], p["accent"]], 12 if not Vfx.lite else 6, 7.0, 0.8)
	CgFx.needles(center + Vector3.UP * 1.0, Vector3.UP, 1, g, false, 3.5, 0.3, 0.08, 18)
	Vfx.shockwave(center + Vector3.UP * 0.6, Vector3.UP, g, 1.4)
	sfx("punch_heavy", -4.0, 0.7)
	sfx("elem_wood_grow", -6.0, 0.97)


# ---------------------------------------------------------------- 觉醒 / 终结

static func awk_burst(pos: Vector3, ground: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	QiFx.wave(pos, r * 0.6, g, 0.24, true, 0.05)
	_later(0.12, func() -> void:
		QiFx.wave(pos, r * 1.2, g, 0.4, false, 0.06)
		var pts: Array = []
		var times: Array = []
		for k in 14:
			var a := TAU * float(k) / 14.0
			pts.append(ground + Vector3(cos(a), 0.0, sin(a)) * r * 0.85)
			times.append(0.02 * float(k % 4))
		spike_row(pts, times, 2.4, 0.3, aw)
		ring(ground + Vector3.UP * 0.1, Vector3.UP, 1.0, r, 0.4, aw))
	sfx("awaken", -8.0, 0.9)


## 血月：天上（目标后上方）升起一轮红月（朝镜头的圆盘 + 墨边 + 一圈血光），dur 秒后淡掉
static func moon(center: Vector3, dur: float, aw: bool) -> void:
	if not ok():
		return
	var cam := Vfx.root.get_viewport().get_camera_3d()
	var away := Vector3.FORWARD
	if cam != null:
		away = center - cam.global_position
		away.y = 0.0
		away = away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD
	var p := center + away * 22.0 + Vector3.UP * 9.5      # 默认机位里整轮月亮都在画面上半部（16 米高时被画面上边切掉一大半）
	var h := Node3D.new()
	h.add_to_group(GROUP)
	Vfx.root.add_child(h)
	var disc := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 12
	disc.mesh = sm
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(0.86, 0.06, 0.1) if not aw else Color(0.95, 0.08, 0.1)
	dm.disable_fog = true
	disc.material_override = dm
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(disc)
	# 月面：朝镜头那面几块压扁的暗红陨坑（硬边纯色，不是一张平的红圆片）
	var to_cam := (cam.global_position - p).normalized() if cam != null else Vector3.BACK
	var bx := Vector3.UP.cross(to_cam)
	bx = bx.normalized() if bx.length_squared() > 1e-4 else Vector3.RIGHT
	var by := to_cam.cross(bx).normalized()
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(0.42, 0.01, 0.04) if not aw else Color(0.5, 0.02, 0.05)
	cm.disable_fog = true
	for cr: Vector3 in [Vector3(-0.38, 0.3, 0.2), Vector3(0.3, 0.12, 0.15), Vector3(-0.05, -0.42, 0.22), Vector3(0.45, -0.32, 0.11), Vector3(-0.52, -0.12, 0.09)]:
		var cmi := MeshInstance3D.new()
		cmi.mesh = sm
		cmi.material_override = cm
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var lp := bx * cr.x + by * cr.y
		lp += to_cam * sqrt(maxf(1.0 - lp.length_squared(), 0.0)) * 1.01      # 贴在球面上（稍微凸出一点，不打架）
		cmi.transform = Transform3D(Basis(bx, by, to_cam) * Basis.from_scale(Vector3(cr.z, cr.z, cr.z * 0.25)), lp)
		disc.add_child(cmi)
	var rim := MeshInstance3D.new()
	rim.mesh = ring_mesh()
	rim.material_override = mat(aw, "blood", 0.08)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(rim)
	h.global_position = p - Vector3.UP * 6.0
	var hw: WeakRef = weakref(h)
	var dw: WeakRef = weakref(disc)
	var rw: WeakRef = weakref(rim)
	var tw := h.create_tween()
	tw.tween_method(func(t: float) -> void:
		var hh: Node3D = hw.get_ref() as Node3D
		if hh == null:
			return
		var u := clampf(t / 0.5, 0.0, 1.0)
		hh.global_position = (p - Vector3.UP * 6.0).lerp(p, 1.0 - (1.0 - u) * (1.0 - u))
		var s := 5.0 * (0.4 + 0.6 * u)
		var dn: Node3D = dw.get_ref() as Node3D
		if dn != null:
			dn.scale = Vector3.ONE * s
		var rn: Node3D = rw.get_ref() as Node3D
		if rn != null:
			var c2 := hh.get_viewport().get_camera_3d()
			var fb := _basis_y((c2.global_position - hh.global_position) if c2 != null else Vector3.BACK)
			rn.global_transform = Transform3D(fb * Basis.from_scale(Vector3(s * 1.08, 2.0, s * 1.08)), hh.global_position), 0.0, dur, dur)
	tw.tween_callback(h.queue_free)
	_expire(h, dur + 1.0)


## 终结荆冠：从 from（头顶）飞到 top（目标上方）长到半径 r（grow 秒），再罩下到 bite（drop 秒），夹碎。返回节点
static func crown_drop(from: Vector3, top: Vector3, bite: Vector3, r: float, grow: float, drop: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var m := mat(aw, "thorn", 0.08)
	var mi := _mi(crown_mesh(), m)
	var wr: WeakRef = weakref(mi)
	mi.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.3), from)
	var tw := mi.create_tween()
	tw.tween_method(func(k: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			var s := lerpf(0.3, r, k * k)
			n.global_transform = Transform3D(Basis(Vector3.UP, k * 2.0).scaled(Vector3(s, s * 0.8, s)), from.lerp(top, k) + Vector3.UP * sin(k * PI) * 2.0), 0.0, 1.0, grow).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(k: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			var s := r * (1.0 - 0.45 * k * k)
			n.global_transform = Transform3D(Basis(Vector3.UP, 2.0 + k * 0.6).scaled(Vector3(s, r * 0.8 * (1.0 + 0.3 * k), s)), top.lerp(bite, k * k)), 0.0, 1.0, drop)
	tw.tween_interval(0.15)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.3)
	tw.tween_callback(mi.queue_free)
	_expire(mi, grow + drop + 1.5)
	pulse(mi, m, 0.4, grow)
	sfx("sword_array", -8.0, 0.6)
	return mi


static func fin_land(ground: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	var p: Dictionary = pal(aw, "thorn")
	QiFx.wave(ground + Vector3.UP * 0.5, r * 2.2, g, 0.55, false, 0.07)
	QiFx.wave(ground + Vector3.UP * 0.5, r * 1.4, g, 0.4, false, 0.06, 0.08)
	CgFx.ring_warp(ground + Vector3.UP * 0.4, Vector3.UP, r * 1.5, g, 0.55, 0.08)
	for k in 3:
		ring(ground + Vector3.UP * 0.15, Vector3.UP, r * (0.5 + 0.2 * float(k)), r * (1.5 + 0.5 * float(k)), 0.5 + 0.1 * float(k), aw, 0.08 * float(k))
	if not Vfx.lite:
		Vfx.space_crack(ground + Vector3.UP * 2.0, g, r * 0.5, 3, 0.5)
	Vfx.dun_slam(ground, g, 1.4)
	Vfx.dust(ground + Vector3.UP * 0.4, 20 if not Vfx.lite else 10, 8.0, 1.8)
	var pts: Array = []
	var times: Array = []
	for k in 16:
		var a := TAU * float(k) / 16.0
		pts.append(ground + Vector3(cos(a), 0.0, sin(a)) * r * randf_range(0.7, 1.05))
		times.append(0.015 * float(k % 5))
	spike_row(pts, times, 3.4, 0.35, aw)
	HeroFx.block_ring(ground, r * 0.9, [p["lo"], p["hi"], Color(0.3, 0.3, 0.32)], 12 if not Vfx.lite else 7, 0.8, 1.4, 0.45)
	tear(ground + Vector3.UP * 1.5, Vector3.UP, r * 0.6, r * 1.5, 0.55, aw)
	Vfx.shockwave(ground + Vector3.UP * 0.6, Vector3.UP, g, 2.2)
	sfx("punch_heavy", -2.0, 0.6)
	sfx("quake", -3.0, 0.8)


static func manga(center_world: Vector3, dur := 0.18) -> void:
	if not ok() or DisplayServer.get_name() == "headless":
		return
	var vp := Vfx.root.get_viewport()
	var cam := vp.get_camera_3d()
	var vs := vp.get_visible_rect().size
	var layer := CanvasLayer.new()
	layer.layer = 30
	layer.add_to_group(GROUP)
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
	for pair: Array in [[thorn_mesh(), "thorn"], [spikes_mesh(), "thorn"], [crown_mesh(), "thorn"], [pool_mesh(), "blood"], [drop_mesh(), "blood"], [ring_mesh(), "blood"]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0]
		mi.material_override = mat(false, str(pair[1]))
		mi.scale = Vector3.ONE * 0.3
		out.append(mi)
	# 刺丛的 MultiMesh 变体
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = spikes_mesh()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.3), Vector3.ZERO))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat(false, "thorn")
	out.append(mmi)
	var tq := MeshInstance3D.new()
	tq.mesh = QuadMesh.new()
	var tm := ShaderMaterial.new()
	tm.shader = TEAR
	tm.set_shader_parameter("age", 0.3)
	tq.material_override = tm
	out.append(tq)
	return out
