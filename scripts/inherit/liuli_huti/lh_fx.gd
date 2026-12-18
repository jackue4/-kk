extends RefCounted
## 上古传承「琉璃护体」的画面件（2026-12-02，灵阶 · 护；设计 _tasks/inherit/liuli_huti/DESIGN.md 第九节）。
## 都是静态函数：本机（kit_liuli_huti）和别人机器上（remote_fx）调同一个。
## 不新写着色器：
##   · 晶体件（晶盾 / 晶甲 / 琉璃镜 / 金身晶壳 / 晶刺）走化龙的 dragon_half + dragon_half_outline。琉璃不是半透明玻璃：
##     实心的浅蓝白 + 切面明暗（六边形 = 三块错开 60° 的方块叠起来，三块明暗不同 = 切面）+ 墨线；
##     边缘一圈「棱彩」= 四种彩色各一份材质（红 / 金 / 青 / 紫，col_hi 换色），按段轮流 —— 动漫里画水晶的办法，白格子地上靠切面暗部和彩边读形
##   · 棱光弹 / 光束 = 三笔（深蓝衬底 + 浅青 + 白芯，Vfx._stroke）+ 四色彩点；分光 = 镜面一圈朝镜头的 Vfx.space_ring + 分出去的几道
##   · 碎裂 = 晶块往外炸（Vfx.debris 彩色硬边）+ 平躺 QiFx.wave + Vfx.shockwave（不是闪电裂开：memory card-dissolve）
##   · 布镜预览线 = 一个 ImmediateMesh 每帧重画朝镜头的彩色虚线带（StandardMaterial3D 不打光 + 顶点色，进 warm_nodes）
## 网格按名缓存在 Vfx.root 的 meta 上；临时节点进组 GROUP。延时回调先 is_instance_valid。故意不写 class_name。

const DragonBody := preload("res://scripts/heroes/dragon_body.gd")
const SH_HALF := preload("res://shaders/dragon_half.gdshader")
const SH_LINE := preload("res://shaders/dragon_half_outline.gdshader")
const CgFx := preload("res://scripts/heroes/cg_fx.gd")
const QiFx := preload("res://scripts/qi_fx.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const Sfx := preload("res://scripts/sfx.gd")
const MANGA := preload("res://shaders/manga_frame.gdshader")

const GROUP := "lh17_fx"

## 晶体本体：平时清透琉璃（浅蓝白 + 深一档的切面暗部 + 白高光 + 银框），觉醒墨琉璃（烟晶黑）
const PAL := {"hi": Color(0.82, 0.94, 1.0), "lo": Color(0.18, 0.32, 0.55), "glow": Color(1.0, 1.0, 1.0),
	"accent": Color(0.8, 0.84, 0.9), "line": Color(0.04, 0.06, 0.12)}
const PAL_AW := {"hi": Color(0.2, 0.18, 0.3), "lo": Color(0.04, 0.03, 0.08), "glow": Color(0.95, 0.95, 1.0),
	"accent": Color(0.78, 0.8, 0.9), "line": Color(0.0, 0.0, 0.02)}
## 棱彩四色（边缘一圈按段轮流）：红 / 金 / 青 / 紫；觉醒更饱和
const PRISM := [Color(1.0, 0.35, 0.35), Color(1.0, 0.85, 0.3), Color(0.3, 0.95, 0.95), Color(0.65, 0.4, 1.0)]
const PRISM_AW := [Color(1.0, 0.2, 0.3), Color(1.0, 0.78, 0.12), Color(0.12, 0.95, 1.0), Color(0.62, 0.25, 1.0)]
## 光（棱光弹 / 光束）：[衬底, 本色, 白芯]
const BEAM := [Color(0.08, 0.16, 0.34), Color(0.62, 0.9, 1.0), Color(1.0, 1.0, 1.0)]
const BEAM_AW := [Color(0.02, 0.02, 0.06), Color(0.82, 0.78, 1.0), Color(1.0, 1.0, 1.0)]
const MAIN := Color(0.62, 0.9, 1.0)
const MAIN_AW := Color(0.8, 0.72, 1.0)


static func ok() -> bool:
	return HeroFx.ok() and Vfx.mute < 1


static func main(aw: bool) -> Color:
	return MAIN_AW if aw else MAIN


static func beam_cols(aw: bool) -> Array:
	return BEAM_AW if aw else BEAM


static func prism(aw: bool, i: int) -> Color:
	return (PRISM_AW if aw else PRISM)[posmod(i, 4)]


static func _track(n: Node) -> void:
	if n != null:
		n.add_to_group(GROUP)


# ---------------------------------------------------------------- 材质

static func mat(aw: bool, line_w := 0.014) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var ln := ShaderMaterial.new()
	ln.shader = SH_LINE
	ln.set_shader_parameter("width", line_w)
	ln.set_shader_parameter("fade", 1.0)
	m.next_pass = ln
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_pal(m, aw)
	return m


static func apply_pal(m: ShaderMaterial, aw: bool) -> void:
	if m == null:
		return
	var p: Dictionary = PAL_AW if aw else PAL
	m.set_shader_parameter("col_hi", p["hi"])
	m.set_shader_parameter("col_lo", p["lo"])
	m.set_shader_parameter("col_glow", p["glow"])
	m.set_shader_parameter("col_accent", p["accent"])
	m.set_shader_parameter("glow_k", 1.6 if aw else 1.2)
	var ln := m.next_pass as ShaderMaterial
	if ln != null:
		ln.set_shader_parameter("line_color", p["line"])


## 棱彩第 i 色的材质（边缘段用）：hi = 彩色、lo = 同色压暗、glow = 彩色提亮
static func rim_mat(aw: bool, i: int, line_w := 0.01) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_HALF
	var ln := ShaderMaterial.new()
	ln.shader = SH_LINE
	ln.set_shader_parameter("width", line_w)
	ln.set_shader_parameter("fade", 1.0)
	m.next_pass = ln
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("pulse", 0.0)
	apply_rim(m, aw, i)
	return m


static func apply_rim(m: ShaderMaterial, aw: bool, i: int) -> void:
	if m == null:
		return
	var c := prism(aw, i)
	m.set_shader_parameter("col_hi", c)
	m.set_shader_parameter("col_lo", Color(c.r * 0.45, c.g * 0.45, c.b * 0.45))
	m.set_shader_parameter("col_glow", Color.WHITE.lerp(c, 0.55))
	m.set_shader_parameter("col_accent", c)
	m.set_shader_parameter("glow_k", 2.4 if aw else 1.9)
	var ln := m.next_pass as ShaderMaterial
	if ln != null:
		ln.set_shader_parameter("line_color", (PAL_AW if aw else PAL)["line"])


## 一整套材质：[本体, 棱彩 0, 1, 2, 3]
static func mats(aw: bool, line_w := 0.014) -> Array:
	var out: Array = [mat(aw, line_w)]
	for i in 4:
		out.append(rim_mat(aw, i, line_w * 0.7))
	return out


static func apply_mats(ms: Array, aw: bool) -> void:
	if ms.is_empty():
		return
	apply_pal(ms[0], aw)
	for i in range(1, ms.size()):
		apply_rim(ms[i], aw, i - 1)


static func set_fade(m: ShaderMaterial, v: float) -> void:
	if m == null:
		return
	m.set_shader_parameter("fade", v)
	var ln := m.next_pass as ShaderMaterial
	if ln != null:
		ln.set_shader_parameter("fade", v)


static func fade_all(ms: Array, v: float) -> void:
	for m: Variant in ms:
		set_fade(m as ShaderMaterial, v)


## 鼓亮一下（≤ 0.9、自己退掉）
static func pulse(holder: Node, ms: Array, v: float, dur: float) -> void:
	if holder == null or not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	var tw := holder.create_tween()
	tw.tween_method(func(x: float) -> void:
		for m: Variant in ms:
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("pulse", x), minf(v, 0.9), 0.0, dur)


# ---------------------------------------------------------------- 网格（都是「本体 + 四段棱彩」两部分：body 一个网格、rim 四个网格）

static func _cached(key: String, build: Callable) -> Variant:
	var k := "lh17_m_" + key
	if Vfx.root != null and is_instance_valid(Vfx.root) and Vfx.root.has_meta(k):
		return Vfx.root.get_meta(k)
	var m: Variant = build.call()
	if Vfx.root != null and is_instance_valid(Vfx.root):
		Vfx.root.set_meta(k, m)
	return m


static func _p(st: SurfaceTool, a: Vector3, b: Vector3, wa: float, wb: float, ha: float, hb: float, hint: Vector3,
		shade: Vector2, gl: Vector2, acc := 0.0) -> void:
	DragonBody._prism(st, a, b, wa, wb, ha, hb, hint, shade, gl, acc)


## 六边形的六个角（XY 平面，宽 w、高 h：尖朝上下）
static func _hex(w: float, h: float) -> Array:
	var out: Array = []
	for i in 6:
		var a := PI * 0.5 + TAU * float(i) / 6.0
		out.append(Vector3(cos(a) * w * 0.5, sin(a) * h * 0.5, 0.0))
	return out


## 一块六边形切面晶板（XY 平面、法线 ±Z、厚 t）：三块错开 60° 的方块叠成六边形（三块明暗不同 = 切面）+ 银框（金饰位）+ 中心一颗菱形晶核
## 返回 [本体网格, [棱彩 0..3 网格]]：棱彩 = 六条边各一段（按 0 1 2 3 0 1 轮流）
static func plate(w: float, h: float, t: float, core := true) -> Array:
	var st := DragonBody._begin()
	var shades := [Vector2(0.72, 0.9), Vector2(0.55, 0.78), Vector2(0.86, 1.0)]
	for k in 3:
		var a := TAU * float(k) / 6.0
		var d := Vector3(-sin(a), cos(a), 0.0)
		_p(st, -d * h * 0.5 * (0.98 if k == 0 else 0.86), d * h * 0.5 * (0.98 if k == 0 else 0.86), w * 0.58, w * 0.58, t, t,
				Vector3(0, 0, 1), shades[k] as Vector2, Vector2(0.0, 0.06))
	var hx := _hex(w * 1.02, h * 1.02)
	# 银框：贴着六条边一圈（金饰位 = 银）
	for i in 6:
		var a0: Vector3 = hx[i]
		var a1: Vector3 = hx[(i + 1) % 6]
		_p(st, a0, a1, t * 1.6, t * 1.6, t * 1.3, t * 1.3, Vector3(0, 0, 1), Vector2(0.8, 0.95), Vector2(0.1, 0.2), 1.0)
	if core:
		var cr := minf(w, h) * 0.13
		_p(st, Vector3(0, -cr, 0), Vector3(0, 0, 0), 0.01, cr * 1.3, t * 1.6, t * 2.2, Vector3(0, 0, 1), Vector2(0.8, 1.0), Vector2(0.7, 0.95))
		_p(st, Vector3(0, 0, 0), Vector3(0, cr, 0), cr * 1.3, 0.01, t * 2.2, t * 1.6, Vector3(0, 0, 1), Vector2(0.9, 1.0), Vector2(0.85, 1.0))
	var body := st.commit()
	var rims: Array = []
	var hx2 := _hex(w * 1.1, h * 1.08)
	for c in 4:
		var sr := DragonBody._begin()
		for i in 6:
			if i % 4 != c:
				continue
			var b0: Vector3 = hx2[i]
			var b1: Vector3 = hx2[(i + 1) % 6]
			_p(sr, b0.lerp(b1, 0.06), b1.lerp(b0, 0.06), t * 0.9, t * 0.9, t * 1.7, t * 1.7, Vector3(0, 0, 1), Vector2(0.85, 1.0), Vector2(0.55, 0.75))
		rims.append(sr.commit())
	return [body, rims]


static func shield_mesh() -> Array:
	return _cached("shield", func() -> Array: return plate(0.8, 1.1, 0.07))


static func pane_mesh() -> Array:
	return _cached("pane", func() -> Array: return plate(3.0, 3.5, 0.15))


static func cage_pane_mesh() -> Array:
	return _cached("cpane", func() -> Array: return plate(4.2, 3.6, 0.16))


static func mini_mesh() -> Array:
	return _cached("mini", func() -> Array: return plate(0.3, 0.38, 0.04, false))


## 晶片（晶甲 / 金身晶壳 / 晶刺）：一根方截面的尖晶（底宽 w、长 l，朝 +Y），三面明暗不同；棱彩画在尖上
static func shard_mesh() -> Array:
	return _cached("shard", func() -> Array:
		var st := DragonBody._begin()
		_p(st, Vector3(0, 0, 0), Vector3(0, 0.62, 0), 0.34, 0.2, 0.26, 0.15, Vector3(1, 0, 1).normalized(), Vector2(0.55, 0.9), Vector2(0.0, 0.1))
		_p(st, Vector3(0, 0.62, 0), Vector3(0, 1.0, 0), 0.2, 0.01, 0.15, 0.01, Vector3(1, 0, 1).normalized(), Vector2(0.9, 1.0), Vector2(0.3, 0.9))
		var body := st.commit()
		var rims: Array = []
		for c in 4:
			var sr := DragonBody._begin()
			if c == 2:
				_p(sr, Vector3(0.0, 0.58, 0.0), Vector3(0.0, 0.66, 0.0), 0.24, 0.22, 0.19, 0.17, Vector3(1, 0, 1).normalized(), Vector2(0.9, 1.0), Vector2(0.6, 0.8))
			rims.append(sr.commit())
		return [body, rims])


## 「本体 + 四段棱彩」挂成一个节点（ms = mats()）；scale 放大
static func build(parts: Array, ms: Array, parent: Node, scale := Vector3.ONE) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var mi := MeshInstance3D.new()
	mi.mesh = parts[0]
	mi.material_override = ms[0]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var rims: Array = parts[1]
	for i in rims.size():
		var rm := rims[i] as ArrayMesh
		if rm == null or rm.get_surface_count() == 0:
			continue
		var r := MeshInstance3D.new()
		r.mesh = rm
		r.material_override = ms[1 + i]
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(r)
	root.scale = scale
	return root


# ---------------------------------------------------------------- 每帧回调的小节点（远端的飞行光 / 晶刺圈这类自己动的画面）

class Drv extends Node3D:
	var fn: Callable
	var t := 0.0

	func _process(dt: float) -> void:
		t += dt
		if not fn.is_valid() or not bool(fn.call(dt, t)):
			queue_free()


static func driver(fn: Callable) -> Node3D:
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return null
	var d := Drv.new()
	d.fn = fn
	Vfx.root.add_child(d)
	_track(d)
	return d


## 一颗飞的光（只画）：from 沿 dir 飞 length 米，speed 米 / 秒；尾巴三笔，到头一闪
static func bolt_fx(from: Vector3, dir: Vector3, length: float, speed: float, aw: bool, w := 0.3) -> void:
	if not ok():
		return
	var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var st := {"p": from, "left": length}
	driver(func(dt: float, _t: float) -> bool:
		var step := minf(speed * dt, float(st["left"]))
		var p0: Vector3 = st["p"]
		var np := p0 + d * step
		ray(p0 - d * minf(1.2, length), np, aw, w, 0.03, 0.1, false)
		st["p"] = np
		st["left"] = float(st["left"]) - step
		if float(st["left"]) <= 0.01:
			Vfx.glint(np, main(aw), 0.6)
			return false
		return true)


## 一圈晶刺（觉醒开场 / 不坏碎开后留在地上的）：n 根尖晶从地里冒出来、停 hold 秒、碎掉
static func spike_ring(g: Vector3, r: float, n: int, hold: float, aw: bool) -> void:
	if not ok():
		return
	var ms := mats(aw, 0.012)
	var root := Node3D.new()
	Vfx.root.add_child(root)
	_track(root)
	root.global_position = g
	for i in n:
		var a := TAU * float(i) / float(n) + randf_range(-0.1, 0.1)
		var sp := build(shard_mesh(), ms, root)
		var out := Vector3(cos(a), 0.0, sin(a))
		sp.position = out * r * randf_range(0.85, 1.05)
		var tilt_d := (Vector3.UP + out * 0.45).normalized()
		var s0 := Vector3(1.3, randf_range(1.6, 2.4), 1.3)
		sp.basis = Basis(Quaternion(Vector3.UP, tilt_d)).scaled(s0)
		sp.scale = Vector3(s0.x, 0.05, s0.z)
		var tw := sp.create_tween()
		tw.tween_interval(0.012 * float(i))
		tw.tween_property(sp, "scale", s0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tw2 := root.create_tween()
	tw2.tween_interval(hold)
	tw2.tween_callback(func() -> void:
		if is_instance_valid(root):
			shatter(root.global_position + Vector3.UP * 0.6, r * 0.6, aw, root.global_position))
	tw2.tween_method(func(f: float) -> void: fade_all(ms, f), 1.0, 0.0, 0.2)
	tw2.tween_callback(root.queue_free)


# ---------------------------------------------------------------- 光（棱光弹 / 光束 / 分光）

## 一段光（a → b）：深蓝衬底 + 浅青 + 白芯三笔，hold 秒后淡掉；两侧隔几米一粒彩点
static func ray(a: Vector3, b: Vector3, aw: bool, w := 0.34, hold := 0.06, fade := 0.16, sparkle := true) -> void:
	if not ok():
		return
	var c := beam_cols(aw)
	Vfx._stroke(a, b, c[0], w * 1.8, hold, fade)
	Vfx._stroke(a, b, c[1], w, hold + 0.02, fade)
	Vfx._stroke(a, b, c[2], w * 0.38, hold + 0.03, fade * 0.8)
	if sparkle and not Vfx.lite:
		var l := a.distance_to(b)
		var n := clampi(int(l / 2.5), 0, 6)
		for i in n:
			Vfx.glint(a.lerp(b, (float(i) + 0.5) / float(n)), prism(aw, i), 0.35)


## 穿镜分光那一下：镜面上一圈朝镜头的空间波动 + 彩色针一把 + 叮
static func split_fx(p: Vector3, dir: Vector3, n: int, aw: bool) -> void:
	if not ok():
		return
	Vfx.space_ring(p, 1.4, main(aw), 0.32, 0.05)
	for i in 4:
		Vfx.glint(p + Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4), randf_range(-0.4, 0.4)), prism(aw, i), 0.6)
	CgFx.needles(p, dir, 0, main(aw), false, 1.8, 0.26, 0.06, 10 + n)
	Sfx.play("elem_light_cast", -9.0, 1.20)


## 光打中 / 盾挡下 / 镜子挡下：一圈彩光波纹 + 几片晶屑
static func ripple(p: Vector3, normal: Vector3, aw: bool, big := false) -> void:
	if not ok():
		return
	var k := 1.4 if big else 1.0
	Vfx.space_ring(p, 1.1 * k, main(aw), 0.3, 0.05)
	Vfx.shockwave(p, normal, Color.WHITE.lerp(main(aw), 0.5), 0.6 * k)
	Vfx.debris(p, normal + Vector3.UP * 0.3, [prism(aw, 0), prism(aw, 1), prism(aw, 2), prism(aw, 3), PAL["hi"]], 6 if Vfx.lite else 10, 4.5 * k, 0.7)
	Vfx.glint(p, Color.WHITE, 0.8 * k)


## 碎裂：彩色晶块往外炸 + 平躺波动 + 冲击环 + 四面针（金身碎 / 镜子碎 / 镜穹塌）
static func shatter(p: Vector3, r: float, aw: bool, ground := Vector3.INF) -> void:
	if not ok():
		return
	var cols := [prism(aw, 0), prism(aw, 1), prism(aw, 2), prism(aw, 3), (PAL_AW if aw else PAL)["hi"], (PAL_AW if aw else PAL)["lo"]]
	Vfx.debris(p, Vector3.UP, cols, 14 if Vfx.lite else 24, 6.0 + r, 1.3)
	Vfx.shockwave(p, Vector3.UP, Color.WHITE.lerp(main(aw), 0.4), 0.5 + r * 0.25)
	CgFx.needles(p, Vector3.UP, 1, main(aw), false, r * 0.8, 0.32, 0.08, 18)
	QiFx.wave(ground if ground != Vector3.INF else p, r * 1.1, main(aw), 0.34, false, 0.05)
	Sfx.play("ice_shatter", -3.0, 1.15)
	Sfx.play("shatter", -8.0, 1.3)


# ---------------------------------------------------------------- 布镜预览（虚影镜 + 折射预览线）

## 预览线的材质（不打光、顶点色、透明）：新材质组合，进 warm_nodes
static func line_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.disable_receive_shadows = true
	return m


## 把一条虚线带画进 ImmediateMesh（朝镜头的带子，dash 米一段、四色轮流，每段之间留空）
static func dash_strip(im: ImmediateMesh, a: Vector3, b: Vector3, w: float, aw: bool, dash := 0.7, alpha := 0.9, phase := 0.0) -> void:
	var cam := Vfx.root.get_viewport().get_camera_3d() if Vfx.root != null else null
	var d := b - a
	var l := d.length()
	if l < 0.05:
		return
	var dn := d / l
	var view := (cam.global_position - a) if cam != null else Vector3.UP
	var side := dn.cross(view)
	side = side.normalized() * w * 0.5 if side.length_squared() > 1e-6 else Vector3.UP * w * 0.5
	var t := fmod(phase, dash * 2.0) - dash * 2.0
	var k := 0
	while t < l:
		var t0 := maxf(t, 0.0)
		var t1 := minf(t + dash, l)
		if t1 > t0:
			var col := prism(aw, k)
			col.a = alpha
			var p0 := a + dn * t0
			var p1 := a + dn * t1
			for v: Vector3 in [p0 - side, p0 + side, p1 + side, p0 - side, p1 + side, p1 - side]:
				im.surface_set_color(col)
				im.surface_add_vertex(v)
		t += dash * 2.0
		k += 1


# ---------------------------------------------------------------- 漫画冲击帧（只给本机的终结）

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


# ---------------------------------------------------------------- 预热

static func warm_nodes() -> Array:
	var out: Array = []
	if Vfx.root == null or not is_instance_valid(Vfx.root):
		return out
	for aw: bool in [false, true]:
		var ms := mats(aw)
		var parts: Array = shield_mesh()
		var mi := MeshInstance3D.new()
		mi.mesh = parts[0]
		mi.material_override = ms[0]
		mi.scale = Vector3.ONE * 0.2
		out.append(mi)
		for i in 4:
			var r := MeshInstance3D.new()
			r.mesh = (shard_mesh()[0]) as ArrayMesh
			r.material_override = ms[1 + i]
			r.scale = Vector3.ONE * 0.1
			out.append(r)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	im.surface_set_color(Color(1, 1, 1, 0.5))
	im.surface_add_vertex(Vector3.ZERO)
	im.surface_add_vertex(Vector3(0.01, 0, 0))
	im.surface_add_vertex(Vector3(0, 0.01, 0))
	im.surface_end()
	var lm := MeshInstance3D.new()
	lm.mesh = im
	lm.material_override = line_mat()
	out.append(lm)
	return out
