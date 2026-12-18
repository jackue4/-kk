extends RefCounted
## 上古传承「虚空摄石」的画面件（2026-12-02，灵阶 · 宝；设计 _tasks/inherit/xukong_sheshi/DESIGN.md 第九节）。
## 都是静态函数：本机（kit_xukong_sheshi）和别人机器上（remote_fx）调同一个。动漫渲染风：虚空 = 纯黑填充 + 一圈白边 + 两侧错开的青 / 品红细线（色散），不是紫色雾。
## 不新写着色器：
##   · 方块件（紫晶 / 裂隙白边和色散边 / 裂纹）走化龙的 dragon_half + dragon_half_outline（换配色 uniform）；裂隙里面的黑 = 不受光的纯黑标准材质
##   · 空间波动是招牌：门边一圈 CgFx.ring_warp（法线 = 门的朝向）、开门 / 合门 / 穿门的 QiFx.wave、命中 Vfx.space_ring、大招落点 Vfx.space_crack
##   · 破坏：摄石 / 归墟在地上真炸坑（kit.blast，destruct 自己同步），这里只画飞起来的石头 + Vfx.ground_break / debris
##   网格（缓存在 Vfx.root 的 meta）：crystal（切面紫晶，往 +Y 长约 1.2）· rift_rim（XY 平面的撕裂椭圆边 + 往外的几道裂纹，面朝 +Z）· rift_fill（椭圆黑面）
## 所有临时节点进组 GROUP（走查数它们有没有收干净）。延时回调只攥数值 / WeakRef。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")

const GROUP := "xs21_fx"
const RX := 1.0              # 裂隙网格的半宽 / 半高（rift_rim / rift_fill 都按这个画，节点再缩放）
const RY := 1.3

## 紫晶（紫本体 + 深紫暗部 + 白棱光 + 青点缀），觉醒星渊（蓝紫 + 白 + 淡金星点）
const PAL := {"hi": Color(0.6, 0.32, 1.0), "lo": Color(0.1, 0.03, 0.22), "glow": Color(0.95, 0.92, 1.0),
	"accent": Color(0.4, 0.95, 1.0), "line": Color(0.0, 0.0, 0.03)}
const PAL_AW := {"hi": Color(0.34, 0.4, 1.0), "lo": Color(0.02, 0.02, 0.14), "glow": Color(1.0, 1.0, 1.0),
	"accent": Color(1.0, 0.9, 0.6), "line": Color(0.0, 0.0, 0.0)}
## 裂隙的三层边：白（主）、青、品红（色散两侧）
const RIM_WHITE := {"hi": Color(1.0, 1.0, 1.0), "lo": Color(0.7, 0.68, 0.8), "glow": Color(1.0, 1.0, 1.0), "accent": Color(1.0, 1.0, 1.0), "line": Color(0.0, 0.0, 0.02)}
const RIM_CYAN := {"hi": Color(0.4, 0.95, 1.0), "lo": Color(0.1, 0.4, 0.5), "glow": Color(0.4, 0.95, 1.0), "accent": Color(0.4, 0.95, 1.0), "line": Color(0.0, 0.0, 0.02)}
const RIM_MAG := {"hi": Color(1.0, 0.4, 0.85), "lo": Color(0.5, 0.1, 0.4), "glow": Color(1.0, 0.4, 0.85), "accent": Color(1.0, 0.4, 0.85), "line": Color(0.0, 0.0, 0.02)}


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func pal(aw: bool, kind := "crystal") -> Dictionary:
	match kind:
		"white":
			return RIM_WHITE
		"cyan":
			return RIM_CYAN
		"mag":
			return RIM_MAG
	return PAL_AW if aw else PAL


## 招式的主色（空间波动 / 针芒的染色）
static func glow(aw: bool) -> Color:
	return Color(0.42, 0.48, 1.0) if aw else Color(0.66, 0.42, 1.0)


# ---------------------------------------------------------------- 材质

static func mat(aw: bool, kind := "crystal", line_w := 0.014) -> ShaderMaterial:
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


static func apply_pal(m: ShaderMaterial, aw: bool, kind := "crystal") -> void:
	if m == null:
		return
	var p: Dictionary = pal(aw, kind)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", 2.4 if kind != "crystal" else (3.6 if aw else 3.0))
	var ln := m.next_pass as ShaderMaterial
	if ln != null:
		ln.set_shader_parameter("line_color", p["line"])


static func set_fade(m: Material, v: float) -> void:
	if m == null:
		return
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("fade", v)
		var ln := m.next_pass as ShaderMaterial
		if ln != null:
			ln.set_shader_parameter("fade", v)
	elif m is StandardMaterial3D:
		(m as StandardMaterial3D).albedo_color.a = v


static func pulse(holder: Node, m: ShaderMaterial, v: float, dur: float) -> void:
	if m == null or holder == null or not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	m.set_shader_parameter("pulse", minf(v, 0.9))
	var tw := holder.create_tween()
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("pulse", x), minf(v, 0.9), 0.0, dur)


## 虚空的黑：不受光的纯黑（两面都画），抖动淡出靠 alpha
static func void_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.0, 0.0, 0.012, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	m.disable_fog = true
	return m


# ---------------------------------------------------------------- 网格

static func _cached(key: String, build: Callable) -> ArrayMesh:
	var k := "xs21_m_" + key
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: ArrayMesh = build.call()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


static func _p(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float, hint: Vector3,
		shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	DragonBody._prism(st, a, b, wa, wb, ha, hb, hint, shade, gl, acc)


## 切面紫晶（往 +Y，底尖在 -0.45、腰 0、顶尖 0.75）：两层方锥台错开 45° = 八个切面，顶尖白棱光
static func crystal_mesh() -> ArrayMesh:
	return _cached("crystal", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var b := Vector3(0, -0.45, 0)
		var m := Vector3(0, 0.0, 0)
		var t := Vector3(0, 0.75, 0)
		for hint: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 1).normalized()]:
			_p(st, b, m, 0.03, 0.44, 0.03, 0.44, hint, Vector2(0.1, 0.55), Vector2(0.2, 0.05))
			_p(st, m, t, 0.44, 0.02, 0.44, 0.02, hint, Vector2(0.6, 1.0), Vector2(0.05, 0.85))
		return st.commit())


## 撕裂的椭圆边（XY 平面、面朝 +Z）：一圈参差的白边 + 往外撕出去的 6 道裂纹
static func rift_rim_mesh() -> ArrayMesh:
	return _cached("rift_rim", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var n := 28
		var pts: Array = []
		for i in n:
			var a := TAU * float(i) / float(n)
			var j := 1.0 + 0.07 * sin(a * 5.0 + 0.7) + 0.04 * sin(a * 11.0)
			pts.append(Vector3(cos(a) * RX * j, sin(a) * RY * j, 0.0))
		for i in n:
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[(i + 1) % n]
			var e := (p1 - p0) * 0.06
			_p(st, p0 - e, p1 + e, 0.09, 0.09, 0.08, 0.08, Vector3(0, 0, 1), Vector2(1.0, 1.0), Vector2(1.0, 1.0))
		for k in 6:
			var a := TAU * float(k) / 6.0 + 0.4
			var p0: Vector3 = Vector3(cos(a) * RX, sin(a) * RY, 0.0) * 1.02
			var dir := Vector3(cos(a + 0.25), sin(a + 0.25), 0.0)
			var p1 := p0 + dir * (0.32 + 0.12 * float(k % 3))
			var p2 := p1 + Vector3(cos(a - 0.3), sin(a - 0.3), 0.0) * 0.22
			_p(st, p0, p1, 0.06, 0.035, 0.05, 0.04, Vector3(0, 0, 1), Vector2(1.0, 1.0), Vector2(1.0, 0.9))
			_p(st, p1, p2, 0.035, 0.01, 0.04, 0.02, Vector3(0, 0, 1), Vector2(1.0, 1.0), Vector2(0.9, 0.7))
		return st.commit())


## 细的一圈（XY 平面、半径 1、白边宽 0.035，带几处小豁口）：大半径的预警圈 / 波环用它（rift_rim 放大了白边跟着变粗）
static func circle_mesh() -> ArrayMesh:
	return _cached("circle", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var n := 48
		for i in n:
			if i % 12 == 5:
				continue      # 豁口：像撕开的口子
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			var e := (a1 - a0) * 0.06
			var p0 := Vector3(cos(a0 - e), sin(a0 - e), 0.0)
			var p1 := Vector3(cos(a1 + e), sin(a1 + e), 0.0)
			_p(st, p0, p1, 0.035, 0.035, 0.03, 0.03, Vector3(0, 0, 1), Vector2(1.0, 1.0), Vector2(1.0, 1.0))
		return st.commit())


## 椭圆黑面（XY、两面）
static func rift_fill_mesh() -> ArrayMesh:
	return _cached("rift_fill", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 28
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			var j0 := 1.0 + 0.07 * sin(a0 * 5.0 + 0.7) + 0.04 * sin(a0 * 11.0)
			var j1 := 1.0 + 0.07 * sin(a1 * 5.0 + 0.7) + 0.04 * sin(a1 * 11.0)
			st.set_normal(Vector3(0, 0, 1))
			st.add_vertex(Vector3.ZERO)
			st.add_vertex(Vector3(cos(a0) * RX * j0, sin(a0) * RY * j0, 0.0))
			st.add_vertex(Vector3(cos(a1) * RX * j1, sin(a1) * RY * j1, 0.0))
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


## 面朝 dir 的基（-Z = dir）
static func _look(dir: Vector3) -> Basis:
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	return Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)


## 门的基：+Z = 门的朝向（法线），Y 尽量朝上
static func door_basis(normal: Vector3) -> Basis:
	var z := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.BACK
	var up := Vector3.UP if absf(z.y) < 0.95 else Vector3.FORWARD
	var x := up.cross(z).normalized()
	return Basis(x, z.cross(x).normalized(), z)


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


## 一颗紫晶节点（不进组：调用方管）
static func crystal(size: float, aw: bool, parent: Node = null, line_w := 0.02) -> MeshInstance3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = crystal_mesh()
	mi.material_override = mat(aw, "crystal", line_w)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else Vfx.root).add_child(mi)
	mi.scale = Vector3.ONE * size
	return mi


# ---------------------------------------------------------------- 圈 / 弧

## 一圈环（立着 = 破空，平躺 = 震地）：借 CgFx 的新月网格太细，这里用一圈紫晶切面的厚环 —— 用 rift_rim 的白边缩放到圆
static func ring(pos: Vector3, normal: Vector3, r0: float, r1: float, dur: float, aw: bool, kind := "white", delay := 0.0) -> void:
	if not ok():
		return
	var standing := absf(normal.normalized().dot(Vector3.UP)) < 0.7
	if standing and _cam_d(pos) < 4.5 + r0 * 0.5:
		return
	var m := mat(aw, kind, 0.025)
	var big := maxf(r0, r1) > 2.6
	var mi := _mi(circle_mesh() if big else rift_rim_mesh(), m)
	var b := door_basis(normal)
	var sc := func(r: float) -> Basis: return b * Basis.from_scale(Vector3(r, r, 1.0) if big else Vector3(r / RX, r / RY, 1.0))
	mi.global_transform = Transform3D(sc.call(r0), pos)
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
			n.global_transform = Transform3D(sc.call(r), pos), r0, r1, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var tf := mi.create_tween()
	tf.tween_interval(delay + dur * 0.5)
	tf.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, dur * 0.5)
	tf.tween_callback(mi.queue_free)


## 气浪弧（air_tear）：墨黑夹紫
static func tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var m := ShaderMaterial.new()
	m.shader = TEAR
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 0.9)
	m.set_shader_parameter("col_a", Color(0.0, 0.0, 0.02))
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


## 石头命中：朝镜头的空间波动 + 一圈白边环 + 碎晶
static func hit_ring(pos: Vector3, dir: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var g := glow(aw)
	Vfx.space_ring(pos, 1.5 if big else 1.1, g, 0.34, 0.05 if big else 0.035)
	ring(pos, dir, 0.3, 1.3 if big else 0.95, 0.22, aw, "white")
	var p: Dictionary = pal(aw)
	Vfx.debris(pos, -dir, [p["hi"], p["lo"], p["glow"]], 6 if not Vfx.lite else 3, 5.0, 0.5)
	Vfx.hit(pos, dir, Color(0.85, 0.8, 1.0), 0.8 if big else 0.6)


## 预警圈：贴地一圈白边（脉动）+ 一圈往里收的
static func warn(p: Vector3, r: float, dur: float, aw: bool, kind := "white") -> void:
	if not ok():
		return
	var m := mat(aw, kind, 0.03)
	var mi := _mi(circle_mesh(), m)
	var b := door_basis(Vector3.UP)
	var wr: WeakRef = weakref(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			var k := 1.0 + 0.035 * sin(t * 26.0)
			n.global_transform = Transform3D(b * Basis.from_scale(Vector3(r * k, r * k, 2.0)), p)
			m.set_shader_parameter("pulse", 0.15 + 0.15 * sin(t * 26.0)), 0.0, dur, dur)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.12)
	tw.tween_callback(mi.queue_free)
	ring(p, Vector3.UP, r, 0.4, dur, aw, "white")


# ---------------------------------------------------------------- Q 摄石

## 摄石预警：身周一圈裂纹（ground_break 短停留）+ 往里收的平躺波
static func rip_warn(c: Vector3, ground: Vector3, r: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	QiFx.wave(c, r, glow(aw), dur, true, 0.05)
	Vfx.ground_break(ground, 0.7, 1.2)
	ring(ground + Vector3.UP * 0.08, Vector3.UP, r, r * 0.6, dur, aw, "white")
	sfx("elem_earth_rise", -10.0, 0.91)


## 一个坑里飞出一颗紫晶，沿弧线飞到 to_fn() 那儿（dur 秒）
static func rip_fly(crater: Vector3, to_node: Node3D, dur: float, aw: bool, size := 0.42) -> void:
	if not ok():
		return
	var cr := crystal(size, aw)
	if cr == null:
		return
	cr.add_to_group(GROUP)
	var cw: WeakRef = weakref(cr)
	var tw_r: WeakRef = weakref(to_node) if to_node != null else null
	var spin := randf_range(6.0, 10.0)
	cr.global_position = crater
	var tw := cr.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = cw.get_ref() as Node3D
		if n == null:
			return
		var to := crater + Vector3.UP * 4.0
		var tn: Node3D = tw_r.get_ref() as Node3D if tw_r != null else null
		if tn != null:
			to = tn.call("center") if tn.has_method("center") else tn.global_position + Vector3.UP
		var mid := crater.lerp(to, 0.5) + Vector3.UP * 2.6
		var a := crater.lerp(mid, t)
		var b := mid.lerp(to, t)
		n.global_transform = Transform3D(Basis(Vector3.UP, t * spin).rotated(Vector3.RIGHT, t * 3.0).scaled(Vector3.ONE * size * (0.5 + 0.5 * minf(t * 3.0, 1.0))), a.lerp(b, t)), 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(cr.queue_free)
	_expire(cr, dur + 1.0)


## 一颗紫晶从 from 沿弧线飞到 to（dur 秒，到了一圈白边小环）—— 坍缩时绕身的石头飞向奇点
static func fly_to(from: Vector3, to: Vector3, dur: float, aw: bool, size := 0.45, arc := 1.5) -> void:
	if not ok():
		return
	var cr := crystal(size, aw)
	if cr == null:
		return
	cr.add_to_group(GROUP)
	var cw: WeakRef = weakref(cr)
	var mid := from.lerp(to, 0.5) + Vector3.UP * arc + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	var spin := randf_range(8.0, 12.0)
	cr.global_position = from
	var tw := cr.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = cw.get_ref() as Node3D
		if n != null:
			var a := from.lerp(mid, t)
			var b := mid.lerp(to, t)
			n.global_transform = Transform3D(Basis(Vector3.UP, t * spin).scaled(Vector3.ONE * size), a.lerp(b, t)), 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(cr.queue_free)
	_expire(cr, dur + 1.0)


## 坑口：碎石往上翻 + 一圈白边 + 尘
static func crater_fx(ground: Vector3, aw: bool) -> void:
	if not ok():
		return
	var p: Dictionary = pal(aw)
	Vfx.debris(ground + Vector3.UP * 0.3, Vector3.UP, [p["hi"], p["lo"], Color(0.32, 0.3, 0.34)], 8 if not Vfx.lite else 4, 6.0, 0.8)
	Vfx.dust(ground + Vector3.UP * 0.2, 8 if not Vfx.lite else 4, 3.0, 0.9)
	ring(ground + Vector3.UP * 0.1, Vector3.UP, 0.4, 1.6, 0.3, aw, "white")


# ---------------------------------------------------------------- R 奇点 / 坍缩

## 奇点：一个黑球（白边，三拍往里一缩）+ n 颗紫晶绕着转（拖尾）；dur 秒后 collapse 收掉。返回节点
static func singularity(c: Vector3, n: int, dur: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var h := Node3D.new()
	h.add_to_group(GROUP)
	Vfx.root.add_child(h)
	h.global_position = c
	# 黑核：一个裂隙面朝镜头（转着），外面一圈白边
	var core := MeshInstance3D.new()
	core.mesh = rift_fill_mesh()
	core.material_override = void_mat()
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(core)
	var rim := MeshInstance3D.new()
	rim.mesh = rift_rim_mesh()
	rim.material_override = mat(aw, "white", 0.03)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(rim)
	var stones: Array = []
	for i in maxi(n, 2):
		var cr := crystal(0.66, aw, h, 0.025)
		stones.append(cr)
	var hw: WeakRef = weakref(h)
	var cw: WeakRef = weakref(core)
	var rw: WeakRef = weakref(rim)
	var tw := h.create_tween()
	tw.tween_method(func(t: float) -> void:
		var hh: Node3D = hw.get_ref() as Node3D
		if hh == null:
			return
		var cam := hh.get_viewport().get_camera_3d()
		var face := Basis.IDENTITY
		if cam != null:
			face = door_basis(cam.global_position - c)
		# 三拍：每 0.27 秒往里一缩
		var beat := fmod(t, 0.27) / 0.27
		var k := (0.7 + 0.3 * minf(t / 0.2, 1.0)) * (1.0 - 0.22 * (1.0 - beat) * (1.0 - beat))
		var cn: Node3D = cw.get_ref() as Node3D
		var rn: Node3D = rw.get_ref() as Node3D
		if cn != null:
			cn.global_transform = Transform3D(face.rotated(face.z, t * 2.0) * Basis.from_scale(Vector3.ONE * 1.6 * k), c)
		if rn != null:
			rn.global_transform = Transform3D(face.rotated(face.z, -t * 3.0) * Basis.from_scale(Vector3(1.68 * k, 1.68 * k, 1.0)), c)
		var m := stones.size()
		for i in m:
			var s: Variant = stones[i]
			if not is_instance_valid(s):
				continue
			var a := t * (7.0 + 0.6 * float(i)) + TAU * float(i) / float(m)
			var rr := 3.0 * (1.0 - 0.5 * t / maxf(dur, 0.01))
			var tilt := 0.5 + 0.3 * float(i % 3)
			var p := c + Vector3(cos(a) * rr, sin(a) * rr * tilt * 0.6, sin(a) * rr)
			(s as Node3D).global_transform = Transform3D(Basis(Vector3.UP, a * 2.0).scaled(Vector3.ONE * 0.66), p), 0.0, dur, dur)
	tw.tween_callback(h.queue_free)
	_expire(h, dur + 1.0)
	# 三拍往里收的平躺 / 立着的波
	for k in 3:
		_later(0.27 * float(k) + 0.02, func() -> void:
			QiFx.wave(c, 5.5, glow(aw), 0.25, true, 0.05)
			CgFx.ring_warp(c, Vector3.UP, 4.0, glow(aw), 0.25, 0.04))
	sfx("elem_void_cast", -5.0, 0.88)
	return h


## 坍缩一炸：冲击环 + 两层波 + 碎晶四溅 + 针芒（大的加空间裂缝）
static func collapse(c: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	var p: Dictionary = pal(aw)
	QiFx.wave(c, r * 1.6, g, 0.45, false, 0.07)
	CgFx.ring_warp(c, Vector3.UP, r * 1.3, g, 0.45, 0.07)
	ring(c, Vector3.UP, 0.5, r * 1.4, 0.4, aw, "white")
	ring(c, Vector3.UP, 0.4, r * 1.1, 0.34, aw, "cyan", 0.04)
	Vfx.shockwave(c, Vector3.UP, g, 1.6)
	Vfx.debris(c, Vector3.UP, [p["hi"], p["lo"], p["glow"]], 14 if not Vfx.lite else 7, 9.0, 0.9)
	CgFx.needles(c, Vector3.UP, 1, g, false, r * 1.1, 0.34, 0.08, 18)
	if not Vfx.lite:
		Vfx.space_crack(c, g, r * 0.5, 2, 0.4)
	sfx("fist_boom", -4.0, 0.7)
	sfx("shatter", -8.0, 0.8)


# ---------------------------------------------------------------- 觉醒开场

static func awk_burst(pos: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	QiFx.wave(pos, r * 0.6, g, 0.24, true, 0.05)
	_later(0.12, func() -> void:
		QiFx.wave(pos, r * 1.3, g, 0.4, false, 0.06)
		ring(pos, Vector3.UP, 0.8, r, 0.4, aw, "white")
		ring(pos, Vector3.UP, 0.6, r * 0.85, 0.35, aw, "cyan", 0.04)
		ring(pos, Vector3.UP, 0.6, r * 0.9, 0.35, aw, "mag", 0.07)
		CgFx.ring_warp(pos, Vector3.UP, r, g, 0.4, 0.06)
		if not Vfx.lite:
			Vfx.space_crack(pos + Vector3.UP * 1.0, g, 1.6, 3, 0.4))
	sfx("awaken", -8.0, 0.9)


# ---------------------------------------------------------------- 终结 归墟

## 大裂隙（朝下撕开）：返回节点（rift 那一套放大，面朝下）
static func big_rift(c: Vector3, r: float, grow: float, aw: bool, normal := Vector3.DOWN) -> Node3D:
	if not ok():
		return null
	var h := Node3D.new()
	h.add_to_group(GROUP)
	Vfx.root.add_child(h)
	var b := door_basis(normal)
	h.global_transform = Transform3D(b, c)
	var fill := MeshInstance3D.new()
	fill.mesh = rift_fill_mesh()
	fill.material_override = void_mat()
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(fill)
	for pair: Array in [["cyan", Vector3(0.06, 0.0, 0.02)], ["mag", Vector3(-0.06, 0.0, 0.02)], ["white", Vector3.ZERO]]:
		var rim := MeshInstance3D.new()
		rim.mesh = rift_rim_mesh()
		rim.material_override = mat(aw, str(pair[0]), 0.06)
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rim.position = pair[1]
		h.add_child(rim)
	var hw: WeakRef = weakref(h)
	h.scale = Vector3(0.02, r, 1.0)
	var tw := h.create_tween()
	tw.tween_method(func(k: float) -> void:
		var n: Node3D = hw.get_ref() as Node3D
		if n != null:
			n.scale = Vector3(maxf(r * k * k, 0.02), r * (0.7 + 0.3 * k), 1.0), 0.0, 1.0, grow).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_expire(h, grow + 3.0)
	CgFx.ring_warp(c, normal, r * 1.4, glow(aw), grow, 0.06)
	sfx("elem_void_cast", -2.0, 0.83)
	return h


## 大裂隙朝哪：斜着朝下、一半朝镜头（从身后的默认机位看得见黑洞正脸，石头往里飞、从里面砸下来都在画面里）
## 大裂隙别罩在本机镜头上：镜头离裂隙心不到 半径 × 1.9 + 2 米（被砸的人自己的屏幕：裂隙就在他头顶）时，把裂隙心沿水平方向推到镜头前方那么远（高度不变）。
## 返回新的裂隙心
static func big_rift_fit(c: Vector3, r: float) -> Vector3:
	var cam := Vfx.root.get_viewport().get_camera_3d() if ok() else null
	if cam == null:
		return c
	var v := c - cam.global_position
	var need := r * 1.9 + 2.0
	if v.length() >= need:
		return c
	var hz := Vector3(v.x, 0.0, v.z)
	if hz.length_squared() < 0.25:
		hz = -cam.global_basis.z
		hz.y = 0.0
	hz = hz.normalized() if hz.length_squared() > 1e-4 else Vector3.FORWARD
	var horiz := sqrt(maxf(need * need - v.y * v.y, 0.0))
	return Vector3(cam.global_position.x + hz.x * horiz, c.y, cam.global_position.z + hz.z * horiz)


static func big_rift_normal(c: Vector3) -> Vector3:
	var cam := Vfx.root.get_viewport().get_camera_3d() if ok() else null
	var to_cam := Vector3.BACK
	if cam != null:
		to_cam = cam.global_position - c
		to_cam.y = 0.0
		to_cam = to_cam.normalized() if to_cam.length_squared() > 0.01 else Vector3.BACK
	return (Vector3.DOWN * 0.75 + to_cam * 0.66).normalized()


## 大裂隙合上：往中间一合 + 一圈往里收的波 + 空间裂缝
static func big_rift_close(h: Node3D, c: Vector3, r: float, aw: bool) -> void:
	if h != null and is_instance_valid(h):
		var s0 := h.scale
		var hw: WeakRef = weakref(h)
		var tw := h.create_tween()
		tw.tween_method(func(k: float) -> void:
			var n: Node3D = hw.get_ref() as Node3D
			if n != null:
				n.scale = Vector3(maxf(s0.x * (1.0 - k), 0.02), s0.y, 1.0), 0.0, 1.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(h.queue_free)
	if ok():
		QiFx.wave(c, r * 1.5, glow(aw), 0.3, true, 0.06)
		if not Vfx.lite:
			Vfx.space_crack(c, glow(aw), r * 0.45, 3, 0.45)


## 石头被从地里扯上天、飞进大裂隙（每块从 ground_pts 的一个坑飞到 rift_c 附近，dur 秒）
static func stones_rise(ground_pts: Array, rift_c: Vector3, dur: float, aw: bool) -> void:
	if not ok():
		return
	for i in ground_pts.size():
		var g: Vector3 = ground_pts[i]
		var cr := crystal(randf_range(1.0, 1.5), aw, null, 0.04)
		if cr == null:
			continue
		cr.add_to_group(GROUP)
		var cw: WeakRef = weakref(cr)
		var to := rift_c + Vector3(randf_range(-2.0, 2.0), randf_range(-0.5, 0.5), randf_range(-2.0, 2.0))
		var sc := cr.scale.x
		var delay := 0.04 * float(i)
		cr.global_position = g
		cr.visible = false
		var tw := cr.create_tween()
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void:
			var n: Node3D = cw.get_ref() as Node3D
			if n != null:
				n.visible = true)
		tw.tween_method(func(t: float) -> void:
			var n: Node3D = cw.get_ref() as Node3D
			if n != null:
				n.global_transform = Transform3D(Basis(Vector3.UP, t * 5.0).rotated(Vector3.RIGHT, t * 2.0).scaled(Vector3.ONE * sc * (1.0 - 0.6 * t)), g.lerp(to, t * t)), 0.0, 1.0, maxf(dur - delay, 0.1))
		tw.tween_callback(cr.queue_free)
		_expire(cr, dur + 1.0)


## 石头雨：从大裂隙砸向落点圈里（drop 秒落完），每块落地一下碎晶 + 尘（只画；地上的大坑 kit 另炸）
static func stone_rain(rift_c: Vector3, ground: Vector3, r: float, n: int, drop: float, aw: bool) -> void:
	if not ok():
		return
	if Vfx.lite:
		n = maxi(n * 2 / 3, 6)
	var p: Dictionary = pal(aw)
	for i in n:
		var a := randf() * TAU
		var rr := r * sqrt(randf()) * 0.9
		var hit := ground + Vector3(cos(a) * rr, 0.2, sin(a) * rr)
		var from := rift_c + Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5))
		var cr := crystal(randf_range(1.0, 1.4), aw, null, 0.04)
		if cr == null:
			continue
		cr.add_to_group(GROUP)
		var cw: WeakRef = weakref(cr)
		var sc := cr.scale.x
		var delay := drop * 0.55 * float(i) / float(maxi(n, 1))
		var fall := drop * 0.45
		var b := _look(hit - from).rotated(_look(hit - from).x, PI * 0.5)
		cr.global_transform = Transform3D(b.scaled(Vector3.ONE * sc), from)
		cr.visible = false
		var tw := cr.create_tween()
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void:
			var nn: Node3D = cw.get_ref() as Node3D
			if nn != null:
				nn.visible = true)
		tw.tween_method(func(t: float) -> void:
			var nn: Node3D = cw.get_ref() as Node3D
			if nn != null:
				nn.global_transform = Transform3D(b.scaled(Vector3(sc, sc * (1.0 + 0.6 * t), sc)), from.lerp(hit, t * t)), 0.0, 1.0, fall)
		tw.tween_callback(func() -> void:
			var nn: Node3D = cw.get_ref() as Node3D
			if nn != null:
				if ok():
					Vfx.debris(hit, Vector3.UP, [p["hi"], p["lo"], p["glow"]], 4 if not Vfx.lite else 2, 6.0, 0.7)
				nn.queue_free())
		_expire(cr, drop + 1.0)


static func fin_land(ground: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	var p: Dictionary = pal(aw)
	QiFx.wave(ground + Vector3.UP * 0.5, r * 2.2, g, 0.55, false, 0.07)
	QiFx.wave(ground + Vector3.UP * 0.5, r * 1.4, g, 0.4, false, 0.06, 0.08)
	CgFx.ring_warp(ground + Vector3.UP * 0.4, Vector3.UP, r * 1.5, g, 0.55, 0.08)
	for k in 3:
		ring(ground + Vector3.UP * 0.15, Vector3.UP, r * (0.5 + 0.2 * float(k)), r * (1.5 + 0.5 * float(k)), 0.5 + 0.1 * float(k), aw,
				["white", "cyan", "mag"][k], 0.08 * float(k))
	if not Vfx.lite:
		Vfx.space_crack(ground + Vector3.UP * 2.0, g, r * 0.5, 3, 0.5)
	Vfx.dun_slam(ground, g, 1.5)
	Vfx.dust(ground + Vector3.UP * 0.4, 24 if not Vfx.lite else 12, 9.0, 2.0)
	HeroFx.block_ring(ground, r * 0.9, [p["lo"], p["hi"], Color(0.3, 0.3, 0.32)], 14 if not Vfx.lite else 8, 0.9, 1.6, 0.5)
	_later(0.1, func() -> void:
		HeroFx.block_ring(ground, r * 1.35, [p["lo"], Color(0.35, 0.35, 0.37)], 12 if not Vfx.lite else 6, 0.7, 1.2, 0.45))
	tear(ground + Vector3.UP * 1.5, Vector3.UP, r * 0.6, r * 1.5, 0.55, aw)
	Vfx.shockwave(ground + Vector3.UP * 0.6, Vector3.UP, g, 2.2)
	sfx("elem_earth_rise", -2.0, 0.91)
	sfx("quake", -3.0, 0.8)


## 冲击帧（只给终结）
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
	for pair: Array in [[crystal_mesh(), "crystal", false], [crystal_mesh(), "crystal", true], [rift_rim_mesh(), "white", false], [rift_rim_mesh(), "cyan", false], [rift_rim_mesh(), "mag", false]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0]
		mi.material_override = mat(bool(pair[2]), str(pair[1]))
		mi.scale = Vector3.ONE * 0.3
		out.append(mi)
	var vf := MeshInstance3D.new()
	vf.mesh = rift_fill_mesh()
	vf.material_override = void_mat()
	vf.scale = Vector3.ONE * 0.2
	out.append(vf)
	var tq := MeshInstance3D.new()
	tq.mesh = QuadMesh.new()
	var tm := ShaderMaterial.new()
	tm.shader = TEAR
	tm.set_shader_parameter("age", 0.3)
	tq.material_override = tm
	out.append(tq)
	return out
