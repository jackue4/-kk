extends RefCounted
## 上古传承「离火葫芦」的画面件（2026-12-02，灵阶 · 元素；设计 _tasks/inherit/lihuo_hulu/DESIGN.md 第九节）。
## 都是静态函数：本机（kit_lihuo_hulu）和别人机器上（remote_fx）调同一个。
## 不新写着色器：
##   · 火 = 化龙的 dragon_breath.gd（离散火团 MultiMesh、dragon_fire / dragon_scorch 着色器，化龙预热里已编过）换离火配色：
##     平时 金黄芯 / 金 / 赤焰 / 暗红墨边；觉醒「三昧真火」白芯 / 冰蓝 / 天蓝 / 靛（比化龙平时的深海蓝更白、更冷，靠葫芦认人）
##     喷火 = stream 模式（更细更长：宽 1、9 米）；火球 / 火墙 / 火海 / 火柱 = 画面驱动（puff / scorch）
##   · 葫芦 / 火舌 / 火珠 / 巨葫芦 = dragon_half + dragon_half_outline（方截面拼的，换配色 uniform）
##   · 空间波动 CgFx.ring_warp / QiFx.wave / Vfx.space_ring，针芒 needle_burst（本传承三色），气浪弧 air_tear
##   成套画面：spray（喷火流）· pellet / ball（火珠 / 火球的飞行节点在 lh_ball.gd）· boom（炸）· wall / sea / road（lh_field.gd）·
##     dash_trail（火遁）· pillar（三昧真火柱）· smoke（过热黑烟）· awk_burst · fin_gourd / fin_suck / fin_fire（终结）· manga
## 所有临时节点进组 GROUP。延时回调一律先 is_instance_valid；lambda 只攥数值 / WeakRef。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const Breath := preload("res://scripts/heroes/dragon_breath.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")
const NEEDLE := preload("res://shaders/needle_burst.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const InkStyle := preload("res://scripts/ink_style.gd")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")

const GROUP := "lh13_fx"

## 葫芦（琥珀 + 深褐暗部 + 藤绿）：平时 / 觉醒只换发光（金黄 → 冰蓝白）
const GOURD := {"hi": Color(0.95, 0.6, 0.16), "lo": Color(0.3, 0.11, 0.03), "glow": Color(1.0, 0.86, 0.42),
	"accent": Color(0.18, 0.5, 0.16), "line": Color(0.08, 0.02, 0.0)}
const GOURD_AW := {"hi": Color(0.95, 0.66, 0.24), "lo": Color(0.2, 0.08, 0.05), "glow": Color(0.78, 0.92, 1.0),
	"accent": Color(0.2, 0.55, 0.2), "line": Color(0.0, 0.02, 0.1)}
## 火（dragon_breath 的四色）
const FIRE := {"core": Color(1.0, 0.97, 0.78), "edge": Color(1.0, 0.78, 0.26), "body": Color(0.98, 0.3, 0.06), "dark": Color(0.32, 0.05, 0.02)}
const FIRE_TRUE := {"core": Color(1.0, 1.0, 0.9), "edge": Color(1.0, 0.86, 0.34), "body": Color(1.0, 0.22, 0.04), "dark": Color(0.36, 0.02, 0.02)}
const FIRE_AW := {"core": Color(0.96, 0.99, 1.0), "edge": Color(0.62, 0.86, 1.0), "body": Color(0.28, 0.52, 1.0), "dark": Color(0.04, 0.08, 0.3)}
const SMOKE := {"core": Color(0.28, 0.24, 0.22), "edge": Color(0.16, 0.13, 0.12), "body": Color(0.1, 0.08, 0.08), "dark": Color(0.03, 0.02, 0.02)}


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1 and Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree()


## 火的四色：aw 三昧真火、hot 真火态（更白更亮的芯）
static func fire(aw: bool, hot := false) -> Dictionary:
	if aw:
		return FIRE_AW
	return FIRE_TRUE if hot else FIRE


## 招式主色（空间波动 / 气浪弧的染色）
static func glow(aw: bool) -> Color:
	return Color(0.55, 0.82, 1.0) if aw else Color(1.0, 0.55, 0.15)


## 针芒 / 新月三色：[白芯, 本色, 暗部]
static func tri(aw: bool) -> Array:
	var f := fire(aw)
	return [f["core"], f["edge"], f["dark"]]


static func gourd_pal(aw: bool) -> Dictionary:
	return GOURD_AW if aw else GOURD


# ---------------------------------------------------------------- 材质

static func mat(p: Dictionary, line_w := 0.014, glow_k := 3.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var ln := ShaderMaterial.new()
	ln.shader = SH_LINE
	ln.set_shader_parameter("width", line_w)
	ln.set_shader_parameter("fade", 1.0)
	m.next_pass = ln
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply(m, p, glow_k)
	return m


static func apply(m: ShaderMaterial, p: Dictionary, glow_k := 3.0) -> void:
	if m == null:
		return
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", glow_k)
	var ln := m.next_pass as ShaderMaterial
	if ln != null:
		ln.set_shader_parameter("line_color", p["line"])


## 火舌 / 火珠的方块件材质：火色当 hi / glow，墨红当 lo
static func flame_mat(aw: bool, line_w := 0.012) -> ShaderMaterial:
	var f := fire(aw)
	var line := Color(0.0, 0.02, 0.08) if aw else Color(0.06, 0.01, 0.0)
	var p := {"hi": f["body"], "lo": f["dark"], "glow": f["core"], "accent": f["edge"], "line": line}
	return mat(p, line_w, 3.6)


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


static func shared_flame(aw: bool) -> ShaderMaterial:
	var k := "lh13_flame_%d" % (1 if aw else 0)
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m := flame_mat(aw)
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


# ---------------------------------------------------------------- 网格

static func _cached(key: String, build: Callable) -> ArrayMesh:
	var k := "lh13_m_" + key
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: ArrayMesh = build.call()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


static func _p(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float, hint: Vector3,
		shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	DragonBody._prism(st, a, b, wa, wb, ha, hb, hint, shade, gl, acc)


## 八棱的一段（两条方锥台错开 45°）
static func _p8(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	_p(st, a, b, wa, wb, wa, wb, Vector3(0, 0, 1), shade, gl, acc)
	_p(st, a, b, wa, wb, wa, wb, Vector3(1, 0, 1).normalized(), shade, gl, acc)


## 葫芦：握把（葫芦底）在原点、往 -Y 长（葫芦嘴朝 -Y = 手指方向），约 0.75 米：
## 底部大肚（琥珀、下深上亮）→ 束腰（藤绿绳绕两圈 + 两片叶）→ 小肚 → 颈 → 嘴（一圈金唇，嘴里一点火光）
static func gourd_mesh() -> ArrayMesh:
	return _cached("gourd", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var y := func(v: float) -> Vector3: return Vector3(0.0, -v, 0.0)
		# 大肚：底 → 最宽 → 收腰
		_p8(st, y.call(-0.02), y.call(0.06), 0.16, 0.3, Vector2(0.05, 0.3), Vector2(0.0, 0.0))
		_p8(st, y.call(0.06), y.call(0.2), 0.3, 0.38, Vector2(0.3, 0.7), Vector2(0.0, 0.05))
		_p8(st, y.call(0.2), y.call(0.32), 0.38, 0.26, Vector2(0.7, 0.85), Vector2(0.05, 0.1))
		_p8(st, y.call(0.32), y.call(0.37), 0.26, 0.15, Vector2(0.75, 0.6), Vector2(0.1, 0.1))
		# 束腰的藤绳（两圈，藤绿 = accent）
		_p8(st, y.call(0.36), y.call(0.385), 0.17, 0.17, Vector2(0.5, 0.6), Vector2(0.0, 0.0), 1.0)
		_p8(st, y.call(0.395), y.call(0.42), 0.155, 0.155, Vector2(0.5, 0.6), Vector2(0.0, 0.0), 1.0)
		# 两片叶子（藤绿，往外下垂）
		for sx: float in [-1.0, 1.0]:
			var a := Vector3(sx * 0.08, -0.39, 0.03)
			_p(st, a, a + Vector3(sx * 0.17, 0.05, 0.08), 0.1, 0.01, 0.015, 0.008, Vector3(0, 0, 1), Vector2(0.45, 0.7), Vector2(0.0, 0.0), 1.0)
		# 小肚 → 颈 → 嘴
		_p8(st, y.call(0.4), y.call(0.47), 0.15, 0.22, Vector2(0.55, 0.85), Vector2(0.0, 0.05))
		_p8(st, y.call(0.47), y.call(0.56), 0.22, 0.13, Vector2(0.85, 0.7), Vector2(0.05, 0.1))
		_p8(st, y.call(0.56), y.call(0.66), 0.1, 0.085, Vector2(0.55, 0.6), Vector2(0.05, 0.1))
		# 金唇 + 嘴里一点火光
		_p8(st, y.call(0.66), y.call(0.7), 0.12, 0.12, Vector2(0.9, 1.0), Vector2(0.4, 0.6))
		_p8(st, y.call(0.69), y.call(0.71), 0.06, 0.05, Vector2(1.0, 1.0), Vector2(1.0, 1.0))
		return st.commit())


## 葫芦身上的火纹（真火态才露）：几道发光的裂纹贴着大肚、小肚的外皮
static func crack_mesh() -> ArrayMesh:
	return _cached("crack", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var rng := RandomNumberGenerator.new()
		rng.seed = 1390
		for i in 7:
			var a := TAU * float(i) / 7.0 + rng.randf_range(-0.2, 0.2)
			var r := 0.195 if i % 2 == 0 else 0.11
			var yc := -0.19 if i % 2 == 0 else -0.5
			var p0 := Vector3(cos(a) * r, yc + 0.09, sin(a) * r)
			var p1 := Vector3(cos(a + 0.25) * r * 1.02, yc, sin(a + 0.25) * r * 1.02)
			var p2 := Vector3(cos(a + 0.05) * r, yc - 0.09, sin(a + 0.05) * r)
			var o := Vector3(cos(a), 0, sin(a))
			_p(st, p0, p1, 0.018, 0.016, 0.03, 0.03, o, Vector2(1.0, 1.0), Vector2(1.0, 1.0))
			_p(st, p1, p2, 0.016, 0.006, 0.03, 0.02, o, Vector2(1.0, 1.0), Vector2(1.0, 0.8))
		return st.commit())


## 一根火舌（往 +Y 长 1 米）：墨红根、赤身、金黄芯尖，锯齿两小叉 —— 动画里画的火（三层硬色阶 + 墨线）
static func tongue_mesh() -> ArrayMesh:
	return _cached("tongue", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_p(st, Vector3(0, -0.02, 0), Vector3(0, 0.35, 0), 0.34, 0.26, 0.2, 0.15, Vector3(0, 0, 1), Vector2(0.05, 0.5), Vector2(0.0, 0.25))
		_p(st, Vector3(0, 0.35, 0), Vector3(0.03, 0.72, 0), 0.26, 0.12, 0.15, 0.08, Vector3(0, 0, 1), Vector2(0.5, 0.9), Vector2(0.25, 0.7))
		_p(st, Vector3(0.03, 0.72, 0), Vector3(-0.02, 1.0, 0), 0.12, 0.006, 0.08, 0.004, Vector3(0, 0, 1), Vector2(0.9, 1.0), Vector2(0.7, 1.0))
		_p(st, Vector3(0.08, 0.3, 0), Vector3(0.2, 0.62, 0.0), 0.1, 0.004, 0.07, 0.004, Vector3(0, 0, 1), Vector2(0.6, 1.0), Vector2(0.4, 1.0))
		_p(st, Vector3(-0.08, 0.22, 0.02), Vector3(-0.19, 0.5, 0.02), 0.09, 0.004, 0.06, 0.004, Vector3(0, 0, 1), Vector2(0.6, 1.0), Vector2(0.4, 1.0))
		return st.commit())


## 一颗火珠（半径约 1）：八棱的球（芯亮、外皮赤、墨线），火球 / 背后的小火珠都用它
static func bead_mesh() -> ArrayMesh:
	return _cached("bead", func() -> ArrayMesh:
		var st := DragonBody._begin()
		_p8(st, Vector3(0, -1.0, 0), Vector3(0, -0.55, 0), 0.1, 1.5, Vector2(0.3, 0.6), Vector2(0.2, 0.5))
		_p8(st, Vector3(0, -0.55, 0), Vector3(0, 0.55, 0), 1.5, 1.5, Vector2(0.6, 0.85), Vector2(0.5, 0.8))
		_p8(st, Vector3(0, 0.55, 0), Vector3(0, 1.0, 0), 1.5, 0.1, Vector2(0.85, 1.0), Vector2(0.8, 1.0))
		return st.commit())


## 半径 1 的贴地厚环（预警 / 火海的边）
static func ring_mesh() -> ArrayMesh:
	return _cached("ring", func() -> ArrayMesh:
		var st := DragonBody._begin()
		for i in 24:
			var a0 := TAU * float(i) / 24.0
			var a1 := TAU * float(i + 1) / 24.0
			var e := (a1 - a0) * 0.08
			_p(st, Vector3(cos(a0 - e), 0, sin(a0 - e)), Vector3(cos(a1 + e), 0, sin(a1 + e)), 0.08, 0.08, 0.14, 0.14, Vector3.UP, Vector2(1.0, 1.0), Vector2(0.9, 0.9))
			_p(st, Vector3(cos(a0 - e), 0, sin(a0 - e)) * 0.9, Vector3(cos(a1 + e), 0, sin(a1 + e)) * 0.9, 0.12, 0.12, 0.2, 0.2, Vector3.UP, Vector2(0.15, 0.2), Vector2(0.0, 0.1))
		return st.commit())


# ---------------------------------------------------------------- 小工具

static func _mi(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group(GROUP)
	Vfx.root.add_child(mi)
	return mi


static func _cam_d(p: Vector3) -> float:
	if Vfx.root == null or not Vfx.root.is_inside_tree():
		return INF
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else INF


static func floor_at(p: Vector3) -> float:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return 0.0
	var pl := Vfx.root.get_tree().get_first_node_in_group("player")
	return HeroFx.floor_y(pl, p) if pl != null else 0.0


static func expire(n: Node, sec: float) -> void:
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return
	var st := n.create_tween()
	st.tween_interval(maxf(sec, 0.01))
	st.tween_callback(n.queue_free)


static func later(sec: float, fn: Callable) -> void:
	if Vfx.root == null or not is_instance_valid(Vfx.root) or not Vfx.root.is_inside_tree():
		return
	if sec <= 0.0:
		fn.call()
		return
	var t := Vfx.root.get_tree().create_timer(sec, false)
	t.timeout.connect(func() -> void:
		if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree():
			fn.call())


static func sfx(name: String, db: float, pitch: float) -> void:
	var s: GDScript = load("res://scripts/sfx.gd")
	if s != null:
		s.call("play", name, db, pitch)


## 一个画面驱动的火节点（dragon_breath，不喷）：tick(节点, dt, t) -> bool 每帧调，返回 false 就不再调；火团 / 焦痕烧完自己释放
static func driver(aw: bool, tick: Callable, hot := false, cap := 0) -> Node3D:
	if not ok():
		return null
	var nd: Node3D = Breath.new()
	nd.set("pal", fire(aw, hot))
	nd.set("aw", aw)
	nd.set("tick_fn", tick)
	if cap > 0:
		nd.set("cap", cap)       # 进树之前设（_ready 按它建 MultiMesh；手机档自己减半）
	nd.add_to_group(GROUP)
	Vfx.root.add_child(nd)
	return nd


## 喷火流（dragon_breath 的 stream 模式）：mouth_fn / dir_fn 每帧问；dur 秒或 stop() 收
static func spray(mouth_fn: Callable, dir_fn: Callable, aw: bool, hot: bool, reach: float, width: float, dur: float) -> Node3D:
	if not ok():
		return null
	var nd: Node3D = Breath.new()
	nd.set("pal", fire(aw, hot))
	nd.set("aw", aw)
	nd.set("stream", true)
	nd.set("mouth_fn", mouth_fn)
	nd.set("dir_fn", dir_fn)
	nd.set("dur", dur)
	nd.set("reach", reach)
	nd.set("width", width)
	nd.set("fireballs", false)
	nd.add_to_group(GROUP)
	Vfx.root.add_child(nd)
	return nd


## 针芒（needle_burst + 本传承三色）
static func needles(pos: Vector3, axis: Vector3, kind: int, aw: bool, reach := 3.0, dur := 0.32, width := 0.07, n := 14) -> void:
	if not ok():
		return
	if Vfx.lite:
		n = maxi(n * 2 / 3, 6)
	var p := tri(aw)
	var m := ShaderMaterial.new()
	m.shader = NEEDLE
	m.set_shader_parameter("col_hot", p[0])
	m.set_shader_parameter("col_body", p[1])
	m.set_shader_parameter("col_dark", p[2])
	m.set_shader_parameter("reach", reach)
	m.set_shader_parameter("width", width)
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("alpha", 1.0)
	var mi := _mi(CgFx.needle_mesh(kind, n), m)
	mi.extra_cull_margin = reach + 1.0
	var y := axis.normalized() if axis.length_squared() > 1e-6 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	mi.global_transform = Transform3D(Basis(x, y, x.cross(y)).rotated(y, randf() * TAU), pos)
	var tw := mi.create_tween()
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)


## 气浪弧（air_tear）：墨红夹火色
static func tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var f := fire(aw)
	var m := ShaderMaterial.new()
	m.shader = TEAR
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 0.9)
	m.set_shader_parameter("col_a", f["dark"])
	m.set_shader_parameter("col_b", f["body"])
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


## 一圈环（ring_mesh，火色）：pos、法线 normal，半径 r0 → r1、dur 秒淡掉
static func ring(pos: Vector3, normal: Vector3, r0: float, r1: float, dur: float, aw: bool, thick := 1.0, delay := 0.0) -> void:
	if not ok():
		return
	if absf(normal.normalized().dot(Vector3.UP)) < 0.7 and _cam_d(pos) < 4.0 + r0 * 0.5:
		return
	var m := flame_mat(aw, 0.025)
	var mi := _mi(ring_mesh(), m)
	var y := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(y).normalized()
	var b := Basis(x, y, x.cross(y))
	mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(r0, thick, r0)), pos)
	mi.visible = delay <= 0.0
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(func() -> void: mi.visible = true)
	tw.tween_method(func(r: float) -> void:
		if is_instance_valid(mi):
			mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(r, thick, r)), pos), r0, r1, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var tf := mi.create_tween()
	tf.tween_interval(delay + dur * 0.55)
	tf.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, dur * 0.45)
	tf.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- 炸 / 火团

## 一团往外窜的火：n 团火从 c 往外（半径 r）喷开、往上翻卷，地上烧一圈焦痕；smoke = 再翻起一股墨烟
static func burst(c: Vector3, r: float, aw: bool, hot := false, n := 18, smoke := true) -> void:
	if not ok():
		return
	var gy := floor_at(c)
	var near_ground := c.y - gy < 2.5
	var nn := n if not Vfx.lite else maxi(n / 2, 6)
	var fired := [false]
	driver(aw, func(nd: Node3D, _dt: float, _t: float) -> bool:
		if fired[0]:
			return false
		fired[0] = true
		for i in nn:
			var d := Vector3(randf_range(-1.0, 1.0), randf_range(-0.2, 1.0), randf_range(-1.0, 1.0)).normalized()
			var sp := r * randf_range(1.6, 2.6)
			nd.call("puff", c + d * 0.3, d * sp, randf_range(0.45, 0.7), r * 0.25, r * randf_range(0.42, 0.62), randf_range(0.55, 1.0), 1.2, 3.5, 2.5)
		for i in 5:
			nd.call("puff", c, Vector3(randf_range(-1.0, 1.0), 2.0, randf_range(-1.0, 1.0)), 0.35, r * 0.2, r * 0.5, 1.0, 1.0, 2.0, 1.0)
		if near_ground:
			for i in 5:
				var a := TAU * float(i) / 5.0 + randf() * 0.5
				nd.call("scorch", Vector3(c.x, gy, c.z) + Vector3(cos(a), 0.0, sin(a)) * r * randf_range(0.0, 0.6), r * randf_range(0.6, 0.9), 1.0)
		return false, hot)
	if smoke:
		smoke_at(c + Vector3.UP * r * 0.3, r * 0.7, 5 if not Vfx.lite else 3, 0.25)


## 一股墨烟（火团的冷色版：dark 调色、往上浮、慢）
static func smoke_at(c: Vector3, size: float, n := 4, delay := 0.0) -> void:
	if not ok():
		return
	var t0 := [delay]
	var nd: Node3D = Breath.new()
	nd.set("pal", SMOKE)
	nd.set("aw", false)
	nd.set("tick_fn", func(n2: Node3D, dt: float, _t: float) -> bool:
		t0[0] = float(t0[0]) - dt
		if float(t0[0]) > 0.0:
			return true
		for i in n:
			var d := Vector3(randf_range(-0.6, 0.6), 1.0, randf_range(-0.6, 0.6))
			n2.call("puff", c + d * 0.2, d * randf_range(1.2, 2.2), randf_range(0.8, 1.2), size * 0.4, size * randf_range(0.9, 1.3), 0.0, 1.0, 1.2, 1.4, 0.92)
		return false)
	nd.add_to_group(GROUP)
	Vfx.root.add_child(nd)


## 炸（火球 / 火珠 / 起冲那一下）：白芯一闪 → 火团往外炸开 → 墨烟往上翻 → 平躺空间波动 + 贴地环 + 针芒
static func boom(c: Vector3, r: float, aw: bool, hot := false) -> void:
	if not ok():
		return
	var g := glow(aw)
	var f := fire(aw, hot)
	var star := Vfx._sprite(c, f["core"], 0, r * 0.8)
	Vfx._fade(star, Vector3.ONE * r * 2.6, 0.16)
	burst(c, r, aw, hot, 16 + int(r * 3.0))
	QiFx.wave(c, r * 1.5, g, 0.34, false, 0.05)
	Vfx.space_ring(c, r * 0.9, g, 0.34, 0.05)
	needles(c, Vector3.UP, 1, aw, r * 1.1, 0.3, 0.08, 16)
	var gy := floor_at(c)
	if c.y - gy < 3.0:
		ring(Vector3(c.x, gy + 0.08, c.z), Vector3.UP, r * 0.4, r * 1.25, 0.32, aw, 0.4)
		Vfx.dust(Vector3(c.x, gy + 0.2, c.z), 6 if not Vfx.lite else 3, 4.0, 1.0)
	sfx("elem_fire_hit", -5.0, lerpf(1.0, 1.15 if r < 2.0 else 0.85, 0.3))


# ---------------------------------------------------------------- 喷火的附属

## 葫芦嘴前一圈小火舌溅开（开喷 / 点按出火珠那一下）
static func mouth_flare(pos: Vector3, dir: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	needles(pos + d * 0.3, d, 3, aw, 2.4 if big else 1.6, 0.22, 0.07, 12 if big else 8)
	if big:
		CgFx.ring_warp(pos + d * 2.0, d, 1.4, glow(aw), 0.3, 0.05)


## 过热：葫芦嘴冒一股墨烟（一秒几次）+ 一声闷响
static func overheat_puff(pos: Vector3) -> void:
	smoke_at(pos, 0.55, 2)


# ---------------------------------------------------------------- 火遁

## 火遁的尾迹：从 a 到 b 一路贴着走的火团 + 焦痕 + 每 4 米一圈立着的波动 + 一道拉长的火芒
static func dash_trail(a: Vector3, b: Vector3, aw: bool, dur := 0.4) -> void:
	if not ok():
		return
	var d := b - a
	var L := d.length()
	if L < 0.5:
		return
	var dn := d / L
	var g := glow(aw)
	var gap := 4.0 * (1.8 if Vfx.lite else 1.0)
	var x := 2.0
	while x < L:
		var at := a + dn * x
		later(dur * x / L, func() -> void:
			if _cam_d(at) > 4.5:
				CgFx.ring_warp(at, dn, 1.5, g, 0.32, 0.05))
		x += gap
	var gy0 := floor_at(a)
	var low := a.y - gy0 < 3.0
	var t_on := [0.0]
	driver(aw, func(nd: Node3D, dt: float, _t: float) -> bool:
		t_on[0] = float(t_on[0]) + dt
		var u := clampf(float(t_on[0]) / maxf(dur, 0.05), 0.0, 1.0)
		var p := a.lerp(b, u)
		for i in (2 if not Vfx.lite else 1):
			nd.call("puff", p + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.3), randf_range(-0.3, 0.3)), -dn * randf_range(1.0, 3.0) + Vector3.UP * 1.5,
					randf_range(0.5, 0.8), 0.3, randf_range(0.8, 1.2), randf_range(0.4, 0.9), 1.6, 2.5, 2.0)
		if low and randf() < 0.5:
			nd.call("scorch", Vector3(p.x, floor_at(p), p.z), randf_range(0.9, 1.4), 1.0)
		return u < 1.0)
	var f := fire(aw)
	Vfx._stroke(a, b, f["dark"], 0.6, 0.1, 0.25)
	Vfx._stroke(a, b, f["body"], 0.32, 0.12, 0.25)
	Vfx._stroke(a, b, f["core"], 0.1, 0.1, 0.2)


# ---------------------------------------------------------------- R 三昧真火柱 / 终结

## 火柱沿路每 4 米一圈立着的波动（喷的过程中 kit 每 0.25 秒调一次）
static func pillar_rings(mouth: Vector3, dir: Vector3, reach: float, aw: bool) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var x := 4.0
	while x < reach:
		var at := mouth + d * x
		if _cam_d(at) > 5.0:
			CgFx.ring_warp(at, d, 2.0 + x * 0.04, glow(aw), 0.3, 0.05)
		x += 4.0 * (1.8 if Vfx.lite else 1.0)


## 觉醒开场：葫芦喷一圈蓝火（身周 r 米）
static func awk_burst(pos: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	QiFx.wave(pos, r * 0.5, g, 0.22, true, 0.05)
	var nn := 22 if not Vfx.lite else 11
	driver(aw, func(nd: Node3D, _dt: float, _t: float) -> bool:
		for i in nn:
			var a := TAU * float(i) / float(nn)
			var d := Vector3(cos(a), randf_range(0.0, 0.2), sin(a))
			nd.call("puff", pos + d * 0.6, d * r * 1.6, randf_range(0.5, 0.7), 0.4, randf_range(1.2, 1.7), randf_range(0.5, 0.95), 1.8, 2.5, 1.5)
		return false)
	later(0.12, func() -> void:
		QiFx.wave(pos, r * 1.2, g, 0.4, false, 0.05)
		ring(pos - Vector3.UP * 0.6, Vector3.UP, 1.0, r, 0.4, aw, 0.6))
	needles(pos, Vector3.UP, 2, aw, r * 0.6, 0.35, 0.08, 24)
	sfx("awaken", -8.0, 1.1)


## 漫画冲击帧（只本机，终结那一下）
static func manga(center_world: Vector3, dur := 0.22, title := "") -> void:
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
	if title != "":
		var n := title.length()
		var fs := int(vs.y * minf(0.2, 0.74 / float(n)))
		var lab := Label.new()
		lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lab.add_theme_font_override("font", InkStyle.brush())
		lab.text = "\n".join(title.split(""))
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


# ---------------------------------------------------------------- 预热

static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for pair: Array in [[gourd_mesh(), mat(GOURD)], [crack_mesh(), mat(GOURD)], [tongue_mesh(), flame_mat(false)], [bead_mesh(), flame_mat(true)], [ring_mesh(), flame_mat(false)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0]
		mi.material_override = pair[1]
		mi.scale = Vector3.ONE * 0.2
		out.append(mi)
	# 火团 / 焦痕（dragon_breath 的两种着色器，换了配色就是新材质组合）
	for p: Dictionary in [FIRE, FIRE_AW, SMOKE]:
		var mm := MultiMeshInstance3D.new()
		mm.multimesh = Breath._make_mm(Breath._quad(), 2)
		mm.multimesh.visible_instance_count = 1
		mm.material_override = Breath.fire_mat(p)
		out.append(mm)
		var sm := MultiMeshInstance3D.new()
		sm.multimesh = Breath._make_mm(Breath._plane(), 2)
		sm.multimesh.visible_instance_count = 1
		sm.material_override = Breath.scorch_mat(p)
		out.append(sm)
	var nd := MeshInstance3D.new()
	nd.mesh = CgFx.needle_mesh(3, 8)
	var nm := ShaderMaterial.new()
	nm.shader = NEEDLE
	nm.set_shader_parameter("age", 0.5)
	nm.set_shader_parameter("reach", 0.3)
	nd.material_override = nm
	out.append(nd)
	var tq := MeshInstance3D.new()
	tq.mesh = QuadMesh.new()
	var tm := ShaderMaterial.new()
	tm.shader = TEAR
	tm.set_shader_parameter("age", 0.3)
	tq.material_override = tm
	out.append(tq)
	return out
