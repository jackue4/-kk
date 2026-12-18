extends RefCounted
## 上古传承「幽瘴噬魂」的画面件（2026-12-02，灵阶 · 魂；设计 _tasks/inherit/youzhang_shihun/DESIGN.md 第九节）。
## 都是静态函数：本机（kit_youzhang_shihun）和别人机器上（remote_fx）调同一个。动漫渲染风：硬色阶 + 墨线，不做灰半透明的软雾。
## 不新写 3D 着色器：
##   · 方块件（骷髅 / 鬼爪 / 瘴气带 / 雾环）走化龙的 dragon_half + dragon_half_outline（换配色 uniform，化龙预热里已编过）
##   · 瘴雾团 = 化龙龙焰的离散火团（dragon_breath.gd 的 MultiMesh + dragon_fire.gdshader 四段硬色阶 + 墨边）换瘴雾配色（芯毒绿、焰品红、身深紫、墨边）
##   · 空间波动 / 气浪弧借 CgFx.ring_warp / air_tear、QiFx.wave、Vfx.space_ring；透视描边借神识的 shenshi_xray / shenshi_line（影子网格）
##   · 冲击帧借 manga_frame.gdshader（只给终结）
##   网格（按名缓存在 Vfx.root 的 meta 上）：skull（头骨：颅顶 / 眉骨 / 眼窝 / 毒绿眼火 / 鼻 / 上牙）· jaw（下颌，铰点在原点）· claw（鬼爪，腕在原点往 -Z）·
##     ring（XZ 平面半径 1 的厚环）· band（瘴气带的一节，往 -Y）
##   成套画面：skull_node（会张嘴的骷髅）· ring / warn（预警圈）· lob（骷髅瘴弹）· burst（雾炸开）· claw（鬼爪）· rake（爪痕）· soul_rip / soul_fly（扯魂）·
##     head（魂潮鬼头，ys_head.gd）· awk_burst · fin_stream / fin_skull / fin_bite（终结）· manga（冲击帧）· xray（雾里敌人的透视描边）
## 所有临时节点进组 GROUP（走查数它们有没有收干净）。延时回调一律先 is_instance_valid、lambda 只攥数值 / WeakRef。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const DragonBreath := preload("res://scripts/heroes/dragon_breath.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const TEAR := preload("res://shaders/air_tear.gdshader")
const XRAY_SH := preload("res://shaders/shenshi_xray.gdshader")
const XLINE_SH := preload("res://shaders/shenshi_line.gdshader")
const MANGA := preload("res://shaders/manga_frame.gdshader")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")

const GROUP := "ys8_fx"
const LOB_GROUP := "ys8_lob"
const XR_META := "ys8_xr"

## 瘴紫（品红紫本体 + 深紫暗部 + 毒绿光 + 骨白点缀），觉醒噬魂（黑 + 血品红 + 骨白）；骨（骷髅 / 爪尖）单独一套
const PAL := {"hi": Color(0.75, 0.18, 0.82), "lo": Color(0.12, 0.02, 0.16), "glow": Color(0.62, 0.95, 0.2),
	"accent": Color(0.95, 0.9, 0.85), "line": Color(0.04, 0.0, 0.06)}
const PAL_AW := {"hi": Color(0.5, 0.05, 0.22), "lo": Color(0.03, 0.0, 0.03), "glow": Color(0.95, 0.1, 0.45),
	"accent": Color(1.0, 0.96, 0.9), "line": Color(0.0, 0.0, 0.0)}
const BONE := {"hi": Color(0.96, 0.93, 0.88), "lo": Color(0.4, 0.34, 0.44), "glow": Color(0.62, 0.95, 0.2),
	"accent": Color(0.78, 0.22, 0.86), "line": Color(0.07, 0.0, 0.1)}
const BONE_AW := {"hi": Color(1.0, 0.96, 0.92), "lo": Color(0.36, 0.26, 0.3), "glow": Color(1.0, 0.16, 0.42),
	"accent": Color(0.95, 0.1, 0.45), "line": Color(0.05, 0.0, 0.02)}
## 鬼爪：发光也是品红（大块平面在掠射角会被菲涅耳染成发光色 —— 用毒绿整只会发白发绿），爪尖骨白
const CLAW := {"hi": Color(0.62, 0.14, 0.72), "lo": Color(0.1, 0.01, 0.14), "glow": Color(0.85, 0.3, 0.95),
	"accent": Color(0.95, 0.9, 0.85), "line": Color(0.03, 0.0, 0.05)}
const CLAW_AW := {"hi": Color(0.5, 0.04, 0.2), "lo": Color(0.03, 0.0, 0.03), "glow": Color(0.95, 0.12, 0.46),
	"accent": Color(1.0, 0.96, 0.9), "line": Color(0.0, 0.0, 0.0)}
## 瘴雾团（dragon_fire.gdshader 四段：墨边 → 身 → 焰 → 芯）
const PUFF := {"core": Color(0.72, 1.0, 0.3), "edge": Color(0.7, 0.2, 0.8), "body": Color(0.27, 0.05, 0.36), "dark": Color(0.06, 0.0, 0.09)}
const PUFF_AW := {"core": Color(1.0, 0.86, 0.9), "edge": Color(0.82, 0.08, 0.36), "body": Color(0.28, 0.01, 0.1), "dark": Color(0.03, 0.0, 0.02)}


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func pal(aw: bool, kind := "miasma") -> Dictionary:
	if kind == "bone":
		return BONE_AW if aw else BONE
	if kind == "claw":
		return CLAW_AW if aw else CLAW
	return PAL_AW if aw else PAL


## 招式的主色（空间波动 / 气浪弧 / 针芒的染色）
static func glow(aw: bool) -> Color:
	return Color(0.95, 0.12, 0.46) if aw else Color(0.82, 0.26, 0.9)


static func green(aw: bool) -> Color:
	return (PAL_AW if aw else PAL)["glow"]


static func puff_pal(aw: bool) -> Dictionary:
	return PUFF_AW if aw else PUFF


# ---------------------------------------------------------------- 材质

static func mat(aw: bool, kind := "miasma", line_w := 0.014) -> ShaderMaterial:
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


static func apply_pal(m: ShaderMaterial, aw: bool, kind := "miasma") -> void:
	if m == null:
		return
	var p: Dictionary = pal(aw, kind)
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", 4.0 if aw else 3.4)
	m.set_meta("kind", kind)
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


## 鼓亮一下（≤ 0.9、自己退掉：手册第八节，pulse 久了整块刷成一片）
static func pulse(holder: Node, m: ShaderMaterial, v: float, dur: float) -> void:
	if m == null or holder == null or not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	m.set_shader_parameter("pulse", minf(v, 0.9))
	var tw := holder.create_tween()
	tw.tween_method(func(x: float) -> void: m.set_shader_parameter("pulse", x), minf(v, 0.9), 0.0, dur)


# ---------------------------------------------------------------- 网格

static func _cached(key: String, build: Callable) -> ArrayMesh:
	var k := "ys8_m_" + key
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: ArrayMesh = build.call()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


static func _p(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float, hint: Vector3,
		shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	DragonBody._prism(st, a, b, wa, wb, ha, hb, hint, shade, gl, acc)


## 头骨（面朝 -Z，宽约 1 米）：颅顶两层 + 眉骨 + 两个深色眼窝里一团毒绿眼火（往上窜一舌）+ 鼻 + 颧骨 + 一排上牙
static func skull_mesh() -> ArrayMesh:
	return _cached("skull", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var Z := Vector3(0, 0, 1)
		var Y := Vector3(0, 1, 0)
		# 颅顶：下宽上收，后脑往后鼓一点
		_p(st, Vector3(0, -0.02, 0.04), Vector3(0, 0.42, 0.06), 0.94, 0.9, 0.92, 0.9, Z, Vector2(0.55, 0.8), Vector2(0.0, 0.0))
		_p(st, Vector3(0, 0.42, 0.06), Vector3(0, 0.62, 0.1), 0.9, 0.62, 0.9, 0.6, Z, Vector2(0.8, 0.95), Vector2(0.0, 0.0))
		# 眉骨（一道横着的亮骨）
		_p(st, Vector3(-0.44, 0.3, -0.42), Vector3(0.44, 0.3, -0.42), 0.12, 0.12, 0.12, 0.12, Y, Vector2(0.95, 0.95), Vector2(0.0, 0.0))
		# 颧骨 / 上颌
		_p(st, Vector3(0, -0.22, 0.0), Vector3(0, -0.02, 0.0), 0.74, 0.86, 0.84, 0.9, Z, Vector2(0.35, 0.55), Vector2(0.0, 0.0))
		for sx: float in [-1.0, 1.0]:
			# 眼窝：深色方坑（凸出一点点盖住颅面）
			_p(st, Vector3(sx * 0.21, 0.15, -0.38), Vector3(sx * 0.21, 0.15, -0.49), 0.27, 0.27, 0.23, 0.23, Y, Vector2(0.0, 0.0), Vector2(0.0, 0.0))
			# 眼火：亮芯 + 往上窜的火舌
			_p(st, Vector3(sx * 0.21, 0.13, -0.46), Vector3(sx * 0.21, 0.13, -0.53), 0.14, 0.12, 0.12, 0.1, Y, Vector2(1.0, 1.0), Vector2(1.0, 1.0))
			_p(st, Vector3(sx * 0.21, 0.2, -0.51), Vector3(sx * 0.25, 0.42, -0.5), 0.1, 0.01, 0.06, 0.01, Z, Vector2(1.0, 1.0), Vector2(0.9, 1.0))
		# 鼻（倒三角深坑）
		_p(st, Vector3(0, -0.02, -0.45), Vector3(0, 0.09, -0.47), 0.14, 0.04, 0.06, 0.04, Z, Vector2(0.0, 0.0), Vector2(0.0, 0.0))
		# 上牙一排（亮骨）
		for i in 5:
			var x := -0.24 + 0.12 * float(i)
			_p(st, Vector3(x, -0.15, -0.41), Vector3(x, -0.29, -0.41), 0.09, 0.07, 0.07, 0.06, Z, Vector2(1.0, 0.9), Vector2(0.0, 0.05))
		return st.commit())


## 下颌（铰点在原点，往 -Z 伸、往下垂）：颌板 + 下巴 + 一排下牙
static func jaw_mesh() -> ArrayMesh:
	return _cached("jaw", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var Y := Vector3(0, 1, 0)
		_p(st, Vector3(0, -0.06, 0.02), Vector3(0, -0.1, -0.52), 0.7, 0.5, 0.14, 0.16, Y, Vector2(0.3, 0.6), Vector2(0.0, 0.0))
		_p(st, Vector3(0, -0.1, -0.5), Vector3(0, -0.12, -0.6), 0.5, 0.36, 0.18, 0.16, Y, Vector2(0.6, 0.85), Vector2(0.0, 0.0))
		for i in 4:
			var x := -0.18 + 0.12 * float(i)
			_p(st, Vector3(x, -0.02, -0.5), Vector3(x, 0.11, -0.5), 0.08, 0.06, 0.06, 0.05, Vector3(0, 0, 1), Vector2(1.0, 0.95), Vector2(0.0, 0.05))
		return st.commit())


## 鬼爪（腕在原点，往 -Z 伸约 1.6 米）：掌 + 四指三节往下勾（骨白爪尖）+ 拇指 + 腕后一缕瘴气尾
static func claw_mesh() -> ArrayMesh:
	return _cached("claw", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var Y := Vector3(0, 1, 0)
		_p(st, Vector3(0, 0, 0.9), Vector3(0, 0, 0.0), 0.12, 0.5, 0.08, 0.2, Y, Vector2(0.0, 0.3), Vector2(0.0, 0.0))
		_p(st, Vector3(0, 0, 0.0), Vector3(0, 0, -0.55), 0.6, 0.7, 0.22, 0.2, Y, Vector2(0.25, 0.6), Vector2(0.0, 0.0))
		# 手背一道毒绿骨脊（亮的只有这一道 + 爪尖）
		_p(st, Vector3(0, 0.1, -0.05), Vector3(0, 0.1, -0.5), 0.07, 0.05, 0.05, 0.04, Y, Vector2(1.0, 1.0), Vector2(0.9, 0.9))
		for i in 4:
			var x := -0.27 + 0.18 * float(i)
			var lk := 1.0 - absf(float(i) - 1.5) * 0.08
			var p0 := Vector3(x, 0.0, -0.52)
			var p1 := Vector3(x * 1.08, 0.02, -0.52 - 0.42 * lk)
			var p2 := Vector3(x * 1.15, -0.12, -0.52 - 0.78 * lk)
			var p3 := Vector3(x * 1.18, -0.42, -0.52 - 0.95 * lk)
			_p(st, p0, p1, 0.15, 0.13, 0.15, 0.13, Y, Vector2(0.45, 0.65), Vector2(0.0, 0.0))
			_p(st, p1, p2, 0.13, 0.1, 0.13, 0.1, Y, Vector2(0.65, 0.8), Vector2(0.0, 0.05))
			_p(st, p2, p3, 0.1, 0.01, 0.1, 0.01, Y, Vector2(0.95, 1.0), Vector2(0.1, 0.5), 1.0)
		_p(st, Vector3(-0.32, 0.0, -0.12), Vector3(-0.6, -0.04, -0.42), 0.15, 0.12, 0.15, 0.12, Y, Vector2(0.45, 0.65), Vector2(0.0, 0.0))
		_p(st, Vector3(-0.6, -0.04, -0.42), Vector3(-0.7, -0.26, -0.62), 0.12, 0.01, 0.12, 0.01, Y, Vector2(0.95, 1.0), Vector2(0.2, 0.6), 1.0)
		return st.commit())


## 半径 1 的厚环（XZ 平面）：外圈一道亮细环、内圈一道深色厚环
static func ring_mesh() -> ArrayMesh:
	return _cached("ring", func() -> ArrayMesh:
		var st := DragonBody._begin()
		# 一圈立着的品红矮墙（窄而高：从斜后方的镜头看到的是侧面的本色，不是反天光的顶面）+ 墨线
		_ring(st, 1.0, 0.07, 0.34, 0.12, Vector2(0.9, 0.9), Vector2(0.05, 0.05), 0.0, 32)
		# 毒绿刻点：一圈 8 个小方块（亮的只有这几点）
		for i in 8:
			var a := TAU * float(i) / 8.0 + 0.2
			var p := Vector3(cos(a), 0.0, sin(a)) * 0.95
			_p(st, p - Vector3(0, 0.05, 0), p + Vector3(0, 0.3, 0), 0.1, 0.02, 0.1, 0.02, Vector3(0, 0, 1), Vector2(1.0, 1.0), Vector2(0.7, 1.0))
		return st.commit())


static func _ring(st: SurfaceTool, r: float, w: float, h: float, y: float, shade: Vector2, gl: Vector2, acc: float, n: int) -> void:
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var e := (a1 - a0) * 0.08
		var p0 := Vector3(cos(a0 - e) * r, y, sin(a0 - e) * r)
		var p1 := Vector3(cos(a1 + e) * r, y, sin(a1 + e) * r)
		_p(st, p0, p1, w, w, h, h, Vector3.UP, shade, gl, acc)


## 瘴气带的一节（原点 → 往 -Y 1 米；宽 1、厚 0.3，挂件按节缩放）：品红紫的带身 + 一侧毒绿亮边
static func band_mesh() -> ArrayMesh:
	return _cached("band", func() -> ArrayMesh:
		var st := DragonBody._begin()
		var Z := Vector3(0, 0, 1)
		_p(st, Vector3(0, 0.04, 0), Vector3(0, -1.04, 0), 1.0, 0.86, 0.3, 0.28, Z, Vector2(0.35, 0.7), Vector2(0.0, 0.1))
		_p(st, Vector3(0.5, 0.04, 0), Vector3(0.43, -1.04, 0), 0.16, 0.14, 0.34, 0.32, Z, Vector2(1.0, 1.0), Vector2(0.85, 0.95))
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


static func _cam_d(p: Vector3) -> float:
	if Vfx.root == null or not Vfx.root.is_inside_tree():
		return INF
	var cam := Vfx.root.get_viewport().get_camera_3d()
	return cam.global_position.distance_to(p) if cam != null else INF


## 兜底释放：sec 秒后一定 queue_free（计时挂在节点自己的 tween 上，节点先没了 tween 跟着没）
static func _expire(n: Node, sec: float) -> void:
	if n == null or not is_instance_valid(n) or not n.is_inside_tree():
		return
	var st := n.create_tween()
	st.tween_interval(maxf(sec, 0.01))
	st.tween_callback(n.queue_free)


## 延时回调（挂在 Vfx.root 上的计时器）。fn 里只许攥数值 / WeakRef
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


# ---------------------------------------------------------------- 瘴雾团（借化龙的离散火团）

## 一个火团驱动节点：tick(节点, dt, t) -> bool 每帧调（返回 false 就不再调），里面用 puff() 放雾团；放完、烧完自己释放
static func puffer(aw: bool, tick: Callable, cap := 70) -> Node3D:
	if not ok():
		return null
	var n: Node3D = DragonBreath.new()
	n.set("pal", puff_pal(aw))
	n.set("aw", aw)
	n.set("stream", false)
	n.set("cap", cap)
	n.set("tick_fn", tick)
	n.add_to_group(GROUP)
	Vfx.root.add_child(n)
	return n


## 一次性喷一把雾团（炸开 / 化雾）：从 c 往外 n 团，速度 sp，大小 s0 → s1
static func puff_burst(c: Vector3, n: int, sp: float, s0: float, s1: float, aw: bool, up := 0.6, life := 0.9) -> void:
	if not ok():
		return
	if Vfx.lite:
		n = maxi(n * 2 / 3, 4)
	var done := [false]
	puffer(aw, func(node: Node3D, _dt: float, _t: float) -> bool:
		if done[0]:
			return false
		done[0] = true
		for i in n:
			var a := TAU * float(i) / float(n) + randf() * 0.4
			var dv := Vector3(cos(a), randf_range(-0.25, 0.55) * up, sin(a)).normalized()
			node.call("puff", c + dv * randf_range(0.2, 0.8), dv * sp * randf_range(0.7, 1.15), life * randf_range(0.8, 1.2),
					s0 * randf_range(0.8, 1.2), s1 * randf_range(0.85, 1.2), randf_range(0.25, 0.5), 1.25, 2.6, 0.6, 1.0)
		return false, maxi(n + 4, 12))


# ---------------------------------------------------------------- 骷髅

## 一只会张嘴的骷髅（面朝 -Z）：size = 宽（米）；子节点 "Jaw" 绕铰点张合（set_jaw）。材质在 meta "mat"
static func skull_node(size: float, aw: bool, line_w := 0.02, parent: Node = null) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var m := mat(aw, "bone", line_w)
	var h := Node3D.new()
	h.add_to_group(GROUP)
	(parent if parent != null else Vfx.root).add_child(h)
	var cr := MeshInstance3D.new()
	cr.mesh = skull_mesh()
	cr.material_override = m
	cr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(cr)
	var jw := MeshInstance3D.new()
	jw.name = "Jaw"
	jw.mesh = jaw_mesh()
	jw.material_override = m
	jw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jw.position = Vector3(0, -0.2, 0.12)
	h.add_child(jw)
	h.scale = Vector3.ONE * size
	h.set_meta("mat", m)
	return h


## 张嘴：0 合上 … 1 张到最大（下颌往下转 ~0.75 弧度）
static func set_jaw(h: Node3D, k: float) -> void:
	if h == null or not is_instance_valid(h):
		return
	var jw := h.get_node_or_null("Jaw") as Node3D
	if jw != null:
		jw.rotation.x = -clampf(k, -0.1, 1.2) * 0.75      # 绕 +X 负转 = 下颌往下张


## 骷髅「咯咯」笑：下颌快速开合 dur 秒
static func chatter(h: Node3D, dur: float, amp := 0.5) -> void:
	if h == null or not is_instance_valid(h) or not h.is_inside_tree():
		return
	var wr: WeakRef = weakref(h)
	var tw := h.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			set_jaw(n, amp * (0.5 + 0.5 * sin(t * 38.0))), 0.0, dur, dur)
	tw.tween_callback(func() -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			set_jaw(n, 0.0))


# ---------------------------------------------------------------- 圈 / 预警

## 一圈环：在 pos、法线 normal，半径 r0 → r1、dur 秒；thick = 沿法线厚度倍数；delay 秒后才出现
static func ring(pos: Vector3, normal: Vector3, r0: float, r1: float, dur: float, aw: bool, thick := 1.0, delay := 0.0, line_w := 0.03) -> void:
	if not ok():
		return
	var standing := absf(normal.normalized().dot(Vector3.UP)) < 0.7
	if standing and _cam_d(pos) < 4.5 + r0 * 0.5:
		return      # 手册第七条：贴着镜头的立环不画
	var m := mat(aw, "miasma", line_w)
	var mi := _mi(ring_mesh(), m)
	var b := _basis_y(normal)
	var th := clampf(thick, 0.3, 4.0)
	mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(r0, th, r0)), pos)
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
			n.global_transform = Transform3D(b * Basis.from_scale(Vector3(r, th, r)), pos), r0, r1, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var tf := mi.create_tween()
	tf.tween_interval(delay + dur * 0.5)
	tf.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, dur * 0.5)
	tf.tween_callback(mi.queue_free)


## 预警圈：落点一圈贴着的厚环（脉动）+ 一圈从外往里收的细环（收到中心 = 到了）
static func warn(p: Vector3, r: float, dur: float, aw: bool) -> void:
	if not ok():
		return
	var m := mat(aw, "miasma", 0.03)
	var mi := _mi(ring_mesh(), m)
	mi.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r, 0.5, r)), p)
	var wr: WeakRef = weakref(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			var k := 1.0 + 0.04 * sin(t * 26.0)
			n.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r * k, 0.5, r * k)), p)
			m.set_shader_parameter("pulse", 0.2 + 0.2 * sin(t * 26.0)), 0.0, dur, dur)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.12)
	tw.tween_callback(mi.queue_free)
	ring(p, Vector3.UP, r, 0.4, dur, aw, 0.35)


## 气浪弧（air_tear）：墨黑夹本色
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


## 命中：朝镜头的空间波动 + 一圈立着的小环 + 火星
static func hit_ring(pos: Vector3, dir: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var g := glow(aw)
	Vfx.space_ring(pos, 1.6 if big else 1.2, g, 0.36, 0.05 if big else 0.035)
	ring(pos, dir, 0.4, 1.5 if big else 1.1, 0.24, aw, 1.0)
	Vfx.hit(pos, dir, green(aw), 1.0 if big else 0.7)


# ---------------------------------------------------------------- E 瘴弹

## 抛物线上的一点（kit 判定用同一个式子）：from → to，u = 0..1，顶点比两端高 arc 米
static func arc_at(from: Vector3, to: Vector3, arc: float, u: float) -> Vector3:
	return from.lerp(to, u) + Vector3.UP * (4.0 * arc * u * (1.0 - u))


static func arc_h(dist: float) -> float:
	return 1.0 + 0.16 * dist


## 一颗骷髅瘴弹：沿抛物线飞 dur 秒（咯咯笑、滚着飞），身后拖一串雾团；落点先有一圈紫影（warn）。返回节点（kit 撞人提前炸：lob_pop）
static func lob(from: Vector3, to: Vector3, dur: float, aw: bool, shadow_r := 4.5) -> Node3D:
	if not ok():
		return null
	var arc := arc_h(from.distance_to(to))
	var sk := skull_node(0.62, aw, 0.022)
	if sk == null:
		return null
	sk.add_to_group(LOB_GROUP)
	sk.set_meta("from", from)
	sk.set_meta("to", to)
	sk.set_meta("dur", dur)
	sk.set_meta("arc", arc)
	sk.global_position = from
	var skw: WeakRef = weakref(sk)
	# 落点的紫影（地面附近才贴地，空中就在落点那个高度）：判定半径 = 雾的半径
	warn(to + Vector3.UP * 0.08, shadow_r, dur, aw)
	# 尾巴：一串雾团跟着飞（雾团驱动节点读骷髅的当前位置）
	var trail := puffer(aw, func(node: Node3D, dt: float, _t: float) -> bool:
		var s: Node3D = skw.get_ref() as Node3D
		if s == null or not s.is_inside_tree() or s.has_meta("popped"):
			return false
		var acc: float = float(node.get_meta("acc", 0.0)) + dt
		var gap := 0.045 if not Vfx.lite else 0.08
		while acc >= gap:
			acc -= gap
			var vv: Vector3 = s.get_meta("vel", Vector3.ZERO)
			node.call("puff", s.global_position - vv.normalized() * 0.3 + Vector3(randf_range(-0.15, 0.15), randf_range(-0.15, 0.15), randf_range(-0.15, 0.15)),
					-vv * 0.08 + Vector3.UP * 0.4, randf_range(0.42, 0.6), 0.55, 1.05, randf_range(0.3, 0.55), 1.3, 1.5, 0.5, 1.0)
		node.set_meta("acc", acc)
		return true, 40)
	if trail != null:
		trail.set_meta("acc", 0.0)
	chatter(sk, dur, 0.55)
	var tw := sk.create_tween()
	tw.tween_method(func(u: float) -> void:
		var s: Node3D = skw.get_ref() as Node3D
		if s == null or s.has_meta("popped"):
			return
		var p := arc_at(from, to, arc, u)
		var p2 := arc_at(from, to, arc, minf(u + 0.02, 1.0))
		var v := (p2 - p) / maxf(dur * 0.02, 0.001)
		s.set_meta("vel", v)
		var fw := v if v.length_squared() > 0.01 else (to - from)
		s.global_transform = Transform3D(_look(fw).rotated(_look(fw).x, sin(u * 18.0) * 0.25).scaled(Vector3.ONE * 0.62), p), 0.0, 1.0, maxf(dur, 0.05))
	_expire(sk, dur + 1.0)
	sfx("elem_ghost_cast", -8.0, 0.91)
	return sk


## 瘴弹到了 / 撞人：骷髅一胀碎成雾（kit 本机调；远端按位置找最近的那颗）
static func lob_pop(sk: Node3D) -> void:
	if sk == null or not is_instance_valid(sk) or sk.has_meta("popped"):
		return
	sk.set_meta("popped", true)
	var m := sk.get_meta("mat") as ShaderMaterial
	var b0 := sk.global_basis
	var p0 := sk.global_position
	var wr: WeakRef = weakref(sk)
	var tw := sk.create_tween()
	tw.tween_method(func(t: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			n.global_transform = Transform3D(b0.scaled(Vector3.ONE * (1.0 + 0.6 * t)), p0)
			set_fade(m, 1.0 - t), 0.0, 1.0, 0.16)
	tw.tween_callback(sk.queue_free)


## 离 p 最近、还在飞的瘴弹（远端：雾到了就把那颗收掉）
static func lob_near(p: Vector3, within: float) -> Node3D:
	if Vfx.root == null or not Vfx.root.is_inside_tree():
		return null
	var best: Node3D = null
	var bd := within
	for n: Node in Vfx.root.get_tree().get_nodes_in_group(LOB_GROUP):
		var s := n as Node3D
		if s == null or not is_instance_valid(s) or s.has_meta("popped"):
			continue
		var d := s.global_position.distance_to(p)
		var to: Vector3 = s.get_meta("to", s.global_position)
		d = minf(d, to.distance_to(p))
		if d < bd:
			bd = d
			best = s
	return best


## 雾炸开那一下：平躺空间波动 + 两圈环 + 一把往外翻的雾团 + 朝镜头的波
static func burst(c: Vector3, r: float, aw: bool, big := false) -> void:
	if not ok():
		return
	var g := glow(aw)
	QiFx.wave(c, r * 1.3, g, 0.38, false, 0.05)
	ring(c, Vector3.UP, r * 0.3, r * 1.05, 0.36, aw, 0.7)
	ring(c + Vector3.UP * 0.5, Vector3.UP, r * 0.2, r * 0.8, 0.3, aw, 0.45, 0.06)
	puff_burst(c, 14 if not big else 22, r * 1.6, r * 0.22, r * 0.42, aw, 0.5, 0.8)
	Vfx.space_ring(c, minf(r * 0.5, 3.0), g, 0.38, 0.045)
	if big:
		DragonBreath.needles_p(c, Vector3.UP, 1, puff_pal(aw), r * 0.9, 0.36, 0.09, 18)
	sfx("inh_youzhang_shihun_sig", -2.0, 1.0)


# ---------------------------------------------------------------- Z 鬼爪

## 一只鬼爪（手册第八节：顺着镜头往前伸的长条只剩断面 —— 所以爪举在人的右肩上方、侧着进画）：
##   前 wind 秒在右（左）肩上方凝出来（从小长大，爪尖朝天、手背朝镜头）；扑的时候举着跟人走；
##   rake_at 那一下从上往前下方一抓（0.12 秒转到爪尖朝前下、按到人前方），再 0.2 秒散掉。size = 网格倍数（网格约 1.6 米长）
static func claw(follow: Node3D, dir: Vector3, wind: float, rake_at: float, aw: bool, size := 1.4, left := false) -> Node3D:
	if not ok() or follow == null or not is_instance_valid(follow):
		return null
	var m := mat(aw, "claw", 0.035)
	var mi := _mi(claw_mesh(), m)
	var fw: WeakRef = weakref(follow)
	var mw: WeakRef = weakref(mi)
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var side := d.cross(Vector3.UP).normalized() if absf(d.y) < 0.95 else Vector3.RIGHT
	var sx := -1.0 if left else 1.0
	var swing := 0.12
	var tot := rake_at + swing + 0.12
	# 举着：爪尖朝上偏前、手背朝后（镜头）；抓下去：爪尖朝前下、手背朝上
	var b_up := Basis.looking_at((Vector3.UP * 0.85 + d * 0.35 + side * sx * 0.15).normalized(), -d)
	var b_dn := Basis.looking_at((d * 0.8 - Vector3.UP * 0.55).normalized(), (Vector3.UP + d * 0.3).normalized())
	var q_up := b_up.get_rotation_quaternion()
	var q_dn := b_dn.get_rotation_quaternion()
	var place := func(t: float) -> void:
		var n: Node3D = mw.get_ref() as Node3D
		var f: Node3D = fw.get_ref() as Node3D
		if n == null or f == null:
			return
		var c: Vector3 = f.call("center") if f.has_method("center") else f.global_position + Vector3.UP
		var grow := clampf(t / maxf(wind, 0.05), 0.0, 1.0)
		var held := c + side * sx * 1.9 + Vector3.UP * 1.7 - d * 0.5      # 右肩外上方：从身后看整只爪都在、不挡目标
		var hit_p := c + d * 1.7 + side * sx * 0.15 - Vector3.UP * 0.1
		var u := clampf((t - rake_at) / swing, 0.0, 1.0)
		var e := u * u * (3.0 - 2.0 * u)
		var q := q_up.slerp(q_dn, e)
		var p := held.lerp(hit_p, e) + Vector3.UP * sin(e * PI) * 0.4
		var sc := size * (0.2 + 0.8 * grow * grow) * (1.0 + 0.15 * sin(e * PI))
		n.global_transform = Transform3D(Basis(q) * Basis.from_scale(Vector3(sx, 1.0, 1.0) * sc), p)
	place.call(0.0)
	var tw := mi.create_tween()
	tw.tween_method(place, 0.0, tot, tot)
	tw.tween_method(func(f: float) -> void: set_fade(m, f), 1.0, 0.0, 0.16)
	tw.tween_callback(mi.queue_free)
	var pw := mi.create_tween()
	pw.tween_interval(maxf(rake_at - 0.02, 0.0))
	pw.tween_callback(func() -> void: pulse(mw.get_ref() as Node, m, 0.22, 0.18))      # 只鼓一点（pulse 大了整只刷成毒绿）
	_expire(mi, tot + 1.0)
	return mi


## 爪痕：三道平行的新月（品红 + 白芯）往下勾 + 朝镜头的波 + 两片气浪弧
static func rake(pos: Vector3, dir: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var side := d.cross(Vector3.UP).normalized() if absf(d.y) < 0.95 else Vector3.RIGHT
	var g := glow(aw)
	for k in 3:
		var off := side * (float(k) - 1.0) * 0.42
		# 爪痕新月：品红本色（CgFx.pal 按色相取，aw 那套是固定的赤红，所以这里一律按非觉醒取、颜色自己给）
		CgFx.slash(pos + off - d * 0.3, d, Vector3.DOWN.lerp(-side, 0.25).normalized(), (1.6 if big else 1.35) + 0.15 * float(k), 120, g, false, 0.22)
	Vfx.space_ring(pos, 1.5 if big else 1.15, g, 0.32, 0.045)
	tear(pos + d * 0.4, d, 0.9, 2.4 if big else 1.9, 0.32, aw)
	DragonBreath.needles_p(pos, d, 0, puff_pal(aw), 2.6, 0.26, 0.07, 12)


# ---------------------------------------------------------------- 扯魂 / 魂火

## 扯魂：被抓的人身上一个品红魂影被扯出半个身位（往 toward 方向），再缩成一颗小骷髅飞走
static func soul_rip(src: Node3D, toward: Vector3, aw: bool) -> void:
	if not ok() or src == null or not is_instance_valid(src) or not src.is_inside_tree():
		return
	var vis: Variant = src.get("visual")
	var body: Node3D = vis as Node3D if vis is Node3D and is_instance_valid(vis) else src
	var g: Color = pal(aw)["hi"]
	var gh := Vfx._ghost_node(body, Color(g.r, g.g, g.b), 0.7, body.global_position)
	if gh != null:
		gh.add_to_group(GROUP)
		var d := toward - body.global_position
		d.y = 0.0
		var off := d.normalized() * 1.3 if d.length_squared() > 1e-4 else Vector3.ZERO
		var tw := gh.create_tween()
		tw.set_parallel(true)
		tw.tween_property(gh, "global_position", body.global_position + off + Vector3.UP * 0.3, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(gh, "scale", Vector3(0.82, 1.08, 0.82), 0.3)
		tw.tween_property(gh.get_meta("mat"), "albedo_color:a", 0.0, 0.34).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(gh.queue_free)


## 一颗小骷髅魂从 from 沿一道弧飞到 to_fn()（dur 秒，终点跟着人走）
static func soul_fly(from: Vector3, to_node: Node3D, dur: float, aw: bool) -> void:
	if not ok():
		return
	var sk := skull_node(0.42, aw, 0.016)
	if sk == null:
		return
	var tw_r: WeakRef = weakref(to_node) if to_node != null else null
	var skw: WeakRef = weakref(sk)
	var side := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized() * randf_range(0.8, 1.6)
	var end0 := from + Vector3.UP
	sk.global_position = from
	chatter(sk, dur, 0.6)
	var tw := sk.create_tween()
	tw.tween_method(func(t: float) -> void:
		var s: Node3D = skw.get_ref() as Node3D
		if s == null:
			return
		var to := end0
		var tn: Node3D = tw_r.get_ref() as Node3D if tw_r != null else null
		if tn != null:
			to = tn.call("center") if tn.has_method("center") else tn.global_position + Vector3.UP
		var mid := from.lerp(to, 0.5) + Vector3.UP * 1.6 + side
		var a := from.lerp(mid, t)
		var b := mid.lerp(to, t)
		var p := a.lerp(b, t)
		var v := b - a
		s.global_transform = Transform3D(_look(v if v.length_squared() > 1e-4 else Vector3.FORWARD).scaled(Vector3.ONE * 0.42 * (1.0 - 0.3 * t)), p), 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(sk.queue_free)
	_expire(sk, dur + 1.0)


# ---------------------------------------------------------------- 觉醒开场

static func awk_burst(pos: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	QiFx.wave(pos, r * 0.6, g, 0.24, true, 0.05)
	_later(0.12, func() -> void:
		burst(pos, r, aw, true)
		ring(pos, Vector3.UP, 0.8, r * 1.1, 0.45, aw, 0.8, 0.05)
		Vfx.space_ring(pos + Vector3.UP * 1.0, r * 0.5, g, 0.45, 0.05))
	sfx("awaken", -8.0, 0.8)


# ---------------------------------------------------------------- 终结 百鬼夜噬

## 人化雾：身上一把雾团往外翻 + 一道瘴流沿弧线飞到 to 上空（dur 秒）
static func fin_stream(from: Vector3, to: Vector3, dur: float, aw: bool) -> void:
	if not ok():
		return
	puff_burst(from, 12, 4.0, 0.6, 1.3, aw, 0.8, 0.6)
	var top := to + Vector3.UP * 4.0
	var arc := 3.0 + from.distance_to(top) * 0.1
	puffer(aw, func(node: Node3D, dt: float, t: float) -> bool:
		if t > dur:
			return false
		var acc: float = float(node.get_meta("acc", 0.0)) + dt
		var gap := 0.03 if not Vfx.lite else 0.055
		while acc >= gap:
			acc -= gap
			var u := clampf(t / dur, 0.0, 1.0)
			var p := arc_at(from, top, arc, u)
			var p2 := arc_at(from, top, arc, minf(u + 0.05, 1.0))
			node.call("puff", p + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3)), (p2 - p) * 2.0,
					randf_range(0.4, 0.6), 0.6, 1.3, randf_range(0.2, 0.45), 1.8, 1.2, 0.2, 1.0)
		node.set_meta("acc", acc)
		return true, 90)
	QiFx.wave(top, 9.0, glow(aw), dur, true, 0.06)
	sfx("elem_ghost_cast", -6.0, 0.88)


## 终结大骷髅：在 to 上空现形长大（grow 秒），张嘴。返回节点
static func fin_skull(at: Vector3, size: float, grow: float, aw: bool) -> Node3D:
	if not ok():
		return null
	var sk := skull_node(size * 0.15, aw, 0.09)
	if sk == null:
		return null
	var wr: WeakRef = weakref(sk)
	var bf := _face_cam(at)
	var tilt := bf.rotated(bf.x.normalized(), -0.32)      # 低头看着底下的人（绕骷髅自己的横轴，不歪头）
	sk.global_transform = Transform3D(bf * Basis.from_scale(Vector3.ONE * size * 0.15), at)
	var tw := sk.create_tween()
	tw.tween_method(func(k: float) -> void:
		var n: Node3D = wr.get_ref() as Node3D
		if n != null:
			n.global_transform = Transform3D(Basis(bf.get_rotation_quaternion().slerp(tilt.get_rotation_quaternion(), k)) * Basis.from_scale(Vector3.ONE * size * lerpf(0.15, 1.0, k)),
					at + Vector3.UP * sin(k * PI) * 0.5)
			set_jaw(n, k * 1.1), 0.0, 1.0, grow).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pulse(sk, sk.get_meta("mat") as ShaderMaterial, 0.3, grow)
	# 瘴气凝成：骷髅身上一直往外冒深色雾团（骷髅没了就停）
	var skw: WeakRef = weakref(sk)
	puffer(aw, func(node: Node3D, dt: float, _t: float) -> bool:
		var s: Node3D = skw.get_ref() as Node3D
		if s == null or not s.is_inside_tree():
			return false
		var acc: float = float(node.get_meta("acc", 0.0)) + dt
		var gap := 0.025 if not Vfx.lite else 0.045
		var w := s.global_basis.get_scale().x
		while acc >= gap:
			acc -= gap
			var a := randf() * TAU
			var off := Vector3(cos(a), randf_range(-0.6, 0.7), sin(a)) * w * 0.55
			node.call("puff", s.global_position + off, off.normalized() * 1.2 + Vector3.UP * 0.6, randf_range(0.5, 0.75), w * 0.14, w * 0.3,
					randf_range(0.05, 0.25), 1.2, 1.4, 0.6, 1.0)
		node.set_meta("acc", acc)
		return true, 70)
	_expire(sk, grow + 3.0)
	sfx("boss_roar", -6.0, 1.25)
	return sk


## 骷髅面朝镜头（水平）：从身后的镜头看是一张正脸
static func _face_cam(at: Vector3) -> Basis:
	var cam := Vfx.root.get_viewport().get_camera_3d() if Vfx.root != null and Vfx.root.is_inside_tree() else null
	if cam == null:
		return Basis.IDENTITY
	var d := cam.global_position - at
	d.y = 0.0
	if d.length_squared() < 0.01:
		return Basis.IDENTITY
	return _look(d)


## 一口咬下：骷髅往下扑 drop 秒、下颌合上，落点 = 最大的一下（不闪全屏，冲击帧另调 manga）
static func fin_bite(sk: Node3D, ground: Vector3, bite_p: Vector3, r: float, drop: float, aw: bool) -> void:
	if sk != null and is_instance_valid(sk):
		var b0 := sk.global_basis
		var p0 := sk.global_position
		var m := sk.get_meta("mat") as ShaderMaterial
		var wr: WeakRef = weakref(sk)
		var tw := sk.create_tween()
		tw.tween_method(func(k: float) -> void:
			var n: Node3D = wr.get_ref() as Node3D
			if n != null:
				n.global_transform = Transform3D(b0.rotated(b0.x.normalized(), 0.5 * k), p0.lerp(bite_p, k * k))
				set_jaw(n, 1.1 * (1.0 - k * k)), 0.0, 1.0, drop)
		tw.tween_interval(0.22)
		tw.tween_method(func(t: float) -> void:
			var n: Node3D = wr.get_ref() as Node3D
			if n != null:
				n.global_transform = Transform3D(b0.rotated(b0.x.normalized(), 0.5).scaled(Vector3.ONE * (1.0 + 0.25 * t)), bite_p)
				set_fade(m, 1.0 - t), 0.0, 1.0, 0.3)
		tw.tween_callback(sk.queue_free)
	_later(drop, func() -> void: fin_land(ground, bite_p, r, aw))


static func fin_land(ground: Vector3, bite_p: Vector3, r: float, aw: bool) -> void:
	if not ok():
		return
	var g := glow(aw)
	var p: Dictionary = pal(aw)
	QiFx.wave(bite_p, r * 2.4, g, 0.55, false, 0.07)
	QiFx.wave(ground + Vector3.UP * 0.4, r * 1.6, g, 0.42, false, 0.06, 0.08)
	CgFx.ring_warp(bite_p, Vector3.UP, r * 1.5, g, 0.55, 0.08)
	for k in 3:
		ring(ground + Vector3.UP * 0.15, Vector3.UP, r * (0.6 + 0.2 * float(k)), r * (1.6 + 0.6 * float(k)), 0.5 + 0.1 * float(k), aw, 0.7, 0.1 * float(k))
	if not Vfx.lite:
		Vfx.space_crack(bite_p + Vector3.UP * 1.0, g, r * 0.55, 3, 0.5)
	Vfx.dun_slam(ground, g, 1.4)
	Vfx.dust(ground + Vector3.UP * 0.4, 22 if not Vfx.lite else 11, 8.0, 1.8)
	HeroFx.block_ring(ground, r * 0.95, [p["lo"], p["hi"], Color(0.3, 0.3, 0.32)], 14 if not Vfx.lite else 8, 0.9, 1.6, 0.5)
	_later(0.1, func() -> void:
		HeroFx.block_ring(ground, r * 1.4, [p["lo"], Color(0.35, 0.35, 0.37)], 12 if not Vfx.lite else 6, 0.7, 1.2, 0.45))
	tear(bite_p, Vector3.UP, r * 0.6, r * 1.5, 0.55, aw)
	puff_burst(bite_p, 24, r * 2.0, r * 0.25, r * 0.5, aw, 0.4, 0.9)
	DragonBreath.needles_p(bite_p, Vector3.UP, 1, puff_pal(aw), r * 1.1, 0.4, 0.1, 22)
	Vfx.shockwave(bite_p, Vector3.UP, g, 2.2)
	sfx("punch_heavy", -2.0, 0.6)
	sfx("quake", -3.0, 0.8)


## 冲击帧（只给终结）：manga_frame 黑白漫画帧 0.18 秒，中心在咬合点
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


# ---------------------------------------------------------------- 透视描边（只本机：雾里的敌人）

## 给 e 挂 / 调透视描边（k 0 … 1：淡入淡出；0 = 摘掉）。影子网格挂在它的每个网格下（跟着动画走），借神识的 xray（隔墙也画）+ line（描边）
static func xray(e: Node3D, k: float, aw: bool) -> void:
	if e == null or not is_instance_valid(e):
		return
	var rec: Variant = e.get_meta(XR_META) if e.has_meta(XR_META) else null
	if k <= 0.001:
		if rec is Dictionary:
			for gw: Variant in (rec as Dictionary)["ghosts"]:
				var g: Node = (gw as WeakRef).get_ref() as Node
				if g != null and is_instance_valid(g):
					g.queue_free()
			e.remove_meta(XR_META)
		return
	if not (rec is Dictionary):
		rec = _xray_attach(e)
		if rec == null:
			return
	var d: Dictionary = rec
	var col: Color = Color(1.0, 0.3, 0.42) if aw else Color(0.86, 0.3, 0.95)
	var xm := d["xm"] as ShaderMaterial
	var lm := d["lm"] as ShaderMaterial
	xm.set_shader_parameter("tint", col)
	xm.set_shader_parameter("power", 0.42 * k)
	lm.set_shader_parameter("tint", col)
	lm.set_shader_parameter("power", k)


static func _xray_attach(e: Node3D) -> Variant:
	var root: Node = e
	var hero: Variant = e.get("hero")
	if hero is Node3D and is_instance_valid(hero):
		root = hero
	else:
		var vis: Variant = e.get("visual")
		if vis is Node3D and is_instance_valid(vis):
			root = vis
	var srcs: Array = []
	if root is MeshInstance3D:
		srcs.append(root)
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.get_script() != null or mi.has_meta("shenshi_ghost") or mi.is_in_group(GROUP) or not mi.is_visible_in_tree():
			continue
		srcs.append(mi)
		if srcs.size() >= 26:
			break
	if srcs.is_empty():
		return null
	var xm := ShaderMaterial.new()
	xm.shader = XRAY_SH
	xm.render_priority = 20
	xm.set_shader_parameter("power", 0.0)
	var lm := ShaderMaterial.new()
	lm.shader = XLINE_SH
	lm.set_shader_parameter("power", 0.0)
	lm.set_shader_parameter("width", 0.045)
	var corner := true
	for s: MeshInstance3D in srcs:
		if s.skin != null:
			corner = false
	lm.set_shader_parameter("corner", 1.0 if corner else 0.0)
	var ghosts: Array = []
	for s: MeshInstance3D in srcs:
		ghosts.append(weakref(_ghost(s, xm)))
		ghosts.append(weakref(_ghost(s, lm)))
	var d := {"xm": xm, "lm": lm, "ghosts": ghosts}
	e.set_meta(XR_META, d)
	return d


static func _ghost(src: MeshInstance3D, m: Material) -> MeshInstance3D:
	var g := MeshInstance3D.new()
	g.mesh = src.mesh
	g.material_override = m
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.extra_cull_margin = maxf(src.extra_cull_margin, 2.0)
	g.set_meta("shenshi_ghost", true)
	src.add_child(g)
	if src.skin != null:
		g.skin = src.skin
		var sk := src.get_node_or_null(src.skeleton)
		if sk != null:
			g.skeleton = g.get_path_to(sk)
	else:
		g.skeleton = NodePath("")
	return g


static func xray_on(e: Node3D) -> bool:
	return e != null and is_instance_valid(e) and e.has_meta(XR_META)


# ---------------------------------------------------------------- 预热

## 新材质组合各摆一份：骷髅 / 下颌 / 鬼爪 / 环 / 瘴气带（dragon_half 两套配色）、透视两层、气浪弧；雾团借化龙的 dragon_fire（瘴雾配色各摆一份）
static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for pair: Array in [[skull_mesh(), "bone"], [jaw_mesh(), "bone"], [claw_mesh(), "miasma"], [ring_mesh(), "miasma"], [band_mesh(), "miasma"]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0]
		mi.material_override = mat(false, str(pair[1]))
		mi.scale = Vector3.ONE * 0.3
		out.append(mi)
	for sh: Shader in [XRAY_SH, XLINE_SH]:
		var xq := MeshInstance3D.new()
		xq.mesh = skull_mesh()
		var xm := ShaderMaterial.new()
		xm.shader = sh
		xm.set_shader_parameter("power", 0.01)
		xq.material_override = xm
		xq.scale = Vector3.ONE * 0.2
		out.append(xq)
	var tq := MeshInstance3D.new()
	tq.mesh = QuadMesh.new()
	var tm := ShaderMaterial.new()
	tm.shader = TEAR
	tm.set_shader_parameter("age", 0.3)
	tq.material_override = tm
	out.append(tq)
	# 瘴雾团（MultiMesh 变体）：两套配色各一个
	for aw: bool in [false, true]:
		var mm := MultiMeshInstance3D.new()
		var mmesh := MultiMesh.new()
		mmesh.transform_format = MultiMesh.TRANSFORM_3D
		mmesh.use_custom_data = true
		mmesh.mesh = QuadMesh.new()
		mmesh.instance_count = 1
		mmesh.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.3), Vector3.ZERO))
		mmesh.set_instance_custom_data(0, Color(0.3, 0.5, 0.4, 1.0))
		mm.multimesh = mmesh
		mm.material_override = DragonBreath.fire_mat(puff_pal(aw))
		out.append(mm)
	return out
