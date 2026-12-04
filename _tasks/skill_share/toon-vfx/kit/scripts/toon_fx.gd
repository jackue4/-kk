class_name ToonFx
extends RefCounted
## 赛璐璐 / 漫画风特效工具箱（Godot 4.x）。全部是静态函数：一行调用放一个特效，播完自己删。
##
## 用法：
##   ToonFx.root = $FxRoot              # 可选：特效挂在哪（不设 = 当前场景根）
##   ToonFx.lite = OS.has_feature("mobile") or OS.has_feature("web")   # 手机 / 网页档：数量减半
##   ToonFx.warm(camera)                # 进关卡时预热一次（Compatibility 渲染器第一次画到才编着色器，会卡一拍）
##   ToonFx.slash(pos, fwd, swing, 2.5, 150, Color(0.4, 0.8, 1.0))
##
## 颜色：大部分函数只要一个「主色」，三档 / 五档色阶由 pal3 / pal_flow 从它推出来；要精确控制就直接改材质参数。
## 尺寸单位都是米。默认按「镜头在人身后约 8 米、手机横屏」调的：要读得出 ≥ 0.2 米，要有压迫感 ≥ 5 米。

const SH_FLOW := preload("../shaders/toon_flow.gdshader")
const SH_DROP := preload("../shaders/toon_drop.gdshader")
const SH_PUFF := preload("../shaders/toon_puff.gdshader")
const SH_SLASH := preload("../shaders/toon_slash.gdshader")
const SH_TEAR := preload("../shaders/air_tear.gdshader")
const SH_WAVE := preload("../shaders/space_wave.gdshader")
const SH_SOLID := preload("../shaders/toon_solid.gdshader")
const SH_OUTLINE := preload("../shaders/toon_outline.gdshader")
const SH_MANGA := preload("../shaders/manga_frame.gdshader")

## 特效挂在哪个节点下。不设 = 当前场景根。
static var root: Node = null
## 手机 / 网页档：粒子数量减半、可选的点缀件不放。
static var lite := false


# ======================================================================
# 基础
# ======================================================================

static func host() -> Node:
	if root != null and is_instance_valid(root):
		return root
	var tree := Engine.get_main_loop() as SceneTree
	return tree.current_scene if tree != null else null


## 网格 / 材质缓存挂在 host 的 meta 上（不用 static var 攥资源：网页发布版里换场景后访问已释放对象会直接崩）
static func _cached(key: String, make: Callable) -> Variant:
	var h := host()
	var k := StringName("toonfx_" + key.replace(".", "_").replace("-", "m"))
	if h.has_meta(k):
		return h.get_meta(k)
	var v: Variant = make.call()
	h.set_meta(k, v)
	return v


static func _mi(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host().add_child(mi)
	return mi


## 以 z 为法线搭一个正交基（x、y 随便取但稳定）
static func basis_z(z: Vector3) -> Basis:
	z = z.normalized() if z.length_squared() > 1e-6 else Vector3.FORWARD
	var ref := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := ref.cross(z).normalized()
	return Basis(x, z.cross(x), z)


## 离当前镜头多远（贴着镜头的大件要跳过 / 切掉，不然糊满屏）
static func cam_dist(p: Vector3) -> float:
	var vp := host().get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	return cam.global_position.distance_to(p) if cam != null else 999.0


# ======================================================================
# 配色：一个主色 → 几档硬色阶
# ======================================================================

## 刀光三色 [刃线, 刀身, 暗部]：白刃 + 提饱和的本色 + 偏一点色相的深色
static func pal3(col: Color) -> Array:
	var body := Color.from_hsv(col.h, clampf(col.s * 1.5 + 0.2, 0.0, 0.85), 1.0)
	return [Color.WHITE, body, Color.from_hsv(fmod(col.h + 0.04, 1.0), 0.85, 0.34)]


## 流体五色 {hi, light, mid, lo, ink}：白高光 / 迎光 / 本体 / 背光 / 墨
static func pal_flow(col: Color) -> Dictionary:
	var h := col.h
	var s := maxf(col.s, 0.6)
	return {
		"hi": Color.from_hsv(h, 0.05, 1.0),
		"light": Color.from_hsv(h, s * 0.55, 1.0),
		"mid": Color.from_hsv(h, minf(s + 0.1, 0.95), 0.95),
		"lo": Color.from_hsv(fmod(h + 0.02, 1.0), 0.9, 0.45),
		"ink": Color.from_hsv(fmod(h + 0.03, 1.0), 0.95, 0.28),
	}


## 团块四色 {hi, mid, lo, acc, ink}：低饱和亮面 + 中间调 + 深暗面 + 一道撞色边光
static func pal_puff(col: Color, acc := Color(0.35, 1.0, 0.85)) -> Dictionary:
	var h := col.h
	return {
		"hi": Color.from_hsv(h, minf(col.s * 0.15, 0.1), 1.0),
		"mid": Color.from_hsv(h, minf(col.s * 0.45 + 0.1, 0.5), 0.88),
		"lo": Color.from_hsv(fmod(h + 0.03, 1.0), minf(col.s * 0.6 + 0.25, 0.7), 0.55),
		"acc": acc,
		"ink": Color.from_hsv(fmod(h + 0.03, 1.0), 0.6, 0.14),
	}


# ======================================================================
# 网格
# ======================================================================

## 新月：躺在 XZ 平面、朝 -Z 鼓出去、从 -X 扫到 +X，半径 1。UV.x 沿弧，UV.y 0 内缘 → 1 外缘。
## kind 0 = 挥砍的弧（刀尖那头厚）· 1 = 飞出去的刀光（两头对称、更厚）。
## 外缘另立着一道上下各一截的「光幕」：平躺的薄片从人身后 / 侧面看只剩一条线，有了它哪个角度都有厚度。
static func crescent(span: int, kind: int) -> ArrayMesh:
	return _cached("cr_%d_%d" % [span, kind], func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var seg := 32 if span > 200 else 20
		var half := deg_to_rad(float(span)) * 0.5
		var rows: Array = []
		for i in seg + 1:
			var u := float(i) / float(seg)
			var a := lerpf(-half, half, u)
			var w := 0.46 * pow(sin(PI * u), 0.6) * (0.45 + 0.55 * u) if kind == 0 else 0.6 * pow(sin(PI * u), 0.75)
			var h := w * (0.42 if kind == 0 else 0.5)
			var d := Vector3(sin(a), 0.0, -cos(a))
			rows.append([d, d * (1.0 - maxf(w, 0.01)), u, d * (1.0 - w * 0.12) + Vector3.UP * h, d * (1.0 - w * 0.12) - Vector3.UP * h])
		for i in seg:
			var r0: Array = rows[i]
			var r1: Array = rows[i + 1]
			var u0 := float(r0[2])
			var u1 := float(r1[2])
			var tris: Array = [[r0[0], Vector2(u0, 1.0)], [r1[0], Vector2(u1, 1.0)], [r1[1], Vector2(u1, 0.0)],
					[r0[0], Vector2(u0, 1.0)], [r1[1], Vector2(u1, 0.0)], [r0[1], Vector2(u0, 0.0)],
					[r0[0], Vector2(u0, 0.88)], [r1[0], Vector2(u1, 0.88)], [r1[3], Vector2(u1, 0.1)],
					[r0[0], Vector2(u0, 0.88)], [r1[3], Vector2(u1, 0.1)], [r0[3], Vector2(u0, 0.1)],
					[r0[0], Vector2(u0, 0.88)], [r1[4], Vector2(u1, 0.1)], [r1[0], Vector2(u1, 0.88)],
					[r0[0], Vector2(u0, 0.88)], [r0[4], Vector2(u0, 0.1)], [r1[4], Vector2(u1, 0.1)]]
			for q: Array in tris:
				st.set_normal(Vector3.UP)
				st.set_uv(q[1])
				st.add_vertex(q[0])
		return st.commit())


## 平躺的带子：从原点沿 -Z 长 length、宽 w。UV.x = 米，UV.y 横跨 0→1，UV2.x 沿长 0→1（toon_flow 的约定）
static func strip(length: float, w: float) -> ArrayMesh:
	return _cached("st_%.2f_%.2f" % [length, w], func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := clampi(int(length / 0.75), 2, 40)
		for i in n:
			var t0 := float(i) / float(n)
			var t1 := float(i + 1) / float(n)
			var quad := [[Vector3(-w * 0.5, 0.0, -length * t0), t0, 0.0], [Vector3(-w * 0.5, 0.0, -length * t1), t1, 0.0], [Vector3(w * 0.5, 0.0, -length * t1), t1, 1.0],
					[Vector3(-w * 0.5, 0.0, -length * t0), t0, 0.0], [Vector3(w * 0.5, 0.0, -length * t1), t1, 1.0], [Vector3(w * 0.5, 0.0, -length * t0), t0, 1.0]]
			for q: Array in quad:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(float(q[1]) * length, float(q[2])))
				st.set_uv2(Vector2(float(q[1]), 0.0))
				st.add_vertex(q[0])
		return st.commit())


## 平躺的一圈带子（半径 r、宽 w），UV.x = 沿周长的米
static func ring(r: float, w: float) -> ArrayMesh:
	return _cached("rg_%.2f_%.2f" % [r, w], func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := clampi(int(r * 10.0), 16, 64)
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			var d0 := Vector3(cos(a0), 0.0, sin(a0))
			var d1 := Vector3(cos(a1), 0.0, sin(a1))
			var quad := [[d0 * (r - w * 0.5), a0 * r, 0.0], [d1 * (r - w * 0.5), a1 * r, 0.0], [d1 * (r + w * 0.5), a1 * r, 1.0],
					[d0 * (r - w * 0.5), a0 * r, 0.0], [d1 * (r + w * 0.5), a1 * r, 1.0], [d0 * (r + w * 0.5), a0 * r, 1.0]]
			for q: Array in quad:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(float(q[1]), float(q[2])))
				st.set_uv2(Vector2(0.5, 0.0))
				st.add_vertex(q[0])
		return st.commit())


## 浪花冠 / 火焰冠 / 尖刺冠：一圈往外斜着窜起来的锯齿尖（半径 r、高 h、n 个尖），底在 y = 0
static func crown(r: float, h: float, n: int, sd: int) -> ArrayMesh:
	return _cached("cw_%.2f_%.2f_%d_%d" % [r, h, n, sd], func() -> ArrayMesh:
		var rng := RandomNumberGenerator.new()
		rng.seed = sd
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in n:
			var a0 := TAU * (float(i) + rng.randf_range(-0.2, 0.2)) / float(n)
			var a1 := a0 + TAU / float(n) * rng.randf_range(0.9, 1.4)
			var am := (a0 + a1) * 0.5 + rng.randf_range(-0.15, 0.15)
			var hh := h * rng.randf_range(0.45, 1.15)
			var lean := rng.randf_range(1.15, 1.5)
			var b0 := Vector3(cos(a0), 0.0, sin(a0)) * r
			var b1 := Vector3(cos(a1), 0.0, sin(a1)) * r
			var mid := Vector3(cos(am), 0.0, sin(am))
			var tip := mid * r * lean + Vector3.UP * hh
			var knee := mid * r * (1.0 + (lean - 1.0) * 0.45) + Vector3.UP * hh * 0.5 + Vector3(-sin(am), 0.0, cos(am)) * r * 0.08
			var nrm := (mid + Vector3.UP * 0.4).normalized()
			var tris := [[b0, 0.0, -0.5], [b1, 0.0, 0.5], [knee, 0.5, 0.15], [b0, 0.0, -0.5], [knee, 0.5, 0.15], [tip, 1.0, 0.0]]
			for q: Array in tris:
				st.set_normal(nrm)
				st.set_uv(Vector2(am * r + float(q[2]), 0.5))
				st.set_uv2(Vector2(0.06 + 0.9 * float(q[1]), 0.0))
				st.add_vertex(q[0])
		return st.commit())


static func quad() -> QuadMesh:
	return _cached("quad", func() -> QuadMesh: return QuadMesh.new())


static func sphere() -> SphereMesh:
	return _cached("sph", func() -> SphereMesh:
		var s := SphereMesh.new()
		s.radial_segments = 20
		s.rings = 10
		return s)


static func noise_tex() -> NoiseTexture2D:
	return _cached("noise", func() -> NoiseTexture2D:
		var n := FastNoiseLite.new()
		n.frequency = 0.02
		n.fractal_octaves = 3
		var t := NoiseTexture2D.new()
		t.width = 256
		t.height = 256
		t.seamless = true
		t.generate_mipmaps = true
		t.noise = n
		return t)


# ======================================================================
# 材质
# ======================================================================

static func slash_mat(col: Color, ink := 0.6, flow := 3.0) -> ShaderMaterial:
	var p := pal3(col)
	var m := ShaderMaterial.new()
	m.shader = SH_SLASH
	m.set_shader_parameter("col_edge", p[0])
	m.set_shader_parameter("col_body", p[1])
	m.set_shader_parameter("col_dark", p[2])
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("ink", ink)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("age", 0.0)       # 要 tween 的参数必须先显式设一次，否则 tween 报「属性不存在」
	m.set_shader_parameter("alpha", 1.0)
	return m


static func flow_mat(col: Color, flow := 6.0, foam := false) -> ShaderMaterial:
	var p := pal_flow(col)
	var m := ShaderMaterial.new()
	m.shader = SH_FLOW
	m.set_shader_parameter("col_hi", p.hi)
	m.set_shader_parameter("col_light", p.light)
	m.set_shader_parameter("col_mid", p.mid)
	m.set_shader_parameter("col_lo", p.lo)
	m.set_shader_parameter("col_ink", p.ink)
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("age", 0.0)
	if foam:
		m.set_shader_parameter("foam", 1.0)
		m.set_shader_parameter("jag", 0.0)
	return m


static func puff_mat(col: Color, acc := Color(0.35, 1.0, 0.85)) -> ShaderMaterial:
	var p := pal_puff(col, acc)
	var m := ShaderMaterial.new()
	m.shader = SH_PUFF
	m.set_shader_parameter("noise_tex", noise_tex())
	for k: String in ["hi", "mid", "lo", "acc", "ink"]:
		m.set_shader_parameter("col_" + k, p[k])
	m.set_shader_parameter("seed", Vector2(randf() * 10.0, randf() * 10.0))
	m.set_shader_parameter("dissolve", 0.0)
	return m


## 实体件材质（常驻外形 / 召唤物 / 冰块岩块）。outline_w > 0 时挂一层背面外扩墨线
static func solid_mat(col: Color, glow := Color(0.4, 0.95, 1.0), outline_w := 0.02) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_SOLID
	m.set_shader_parameter("col_hi", Color.from_hsv(col.h, col.s * 0.25, 1.0))
	m.set_shader_parameter("col_mid", col)
	m.set_shader_parameter("col_lo", Color.from_hsv(fmod(col.h + 0.03, 1.0), minf(col.s + 0.2, 1.0), col.v * 0.42))
	m.set_shader_parameter("col_glow", glow)
	m.set_shader_parameter("col_ink", Color.from_hsv(col.h, 0.7, 0.1))
	if outline_w > 0.0:
		var o := ShaderMaterial.new()
		o.shader = SH_OUTLINE
		o.set_shader_parameter("line_color", Color.from_hsv(col.h, 0.7, 0.1))
		o.set_shader_parameter("width", outline_w)
		m.next_pass = o
	return m


# ======================================================================
# 特效
# ======================================================================

## 朝 fwd 鼓出去、沿 swing 扫过的朝向（新月网格 +X = 挥砍方向、-Z = 鼓出去）
static func arc_basis(fwd: Vector3, swing: Vector3) -> Basis:
	var z := -(fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD)
	var x := swing - z * swing.dot(z)
	if x.length_squared() < 1e-5:
		x = Vector3.UP.cross(z)
		if x.length_squared() < 1e-5:
			x = Vector3.RIGHT
	x = x.normalized()
	return Basis(x, z.cross(x).normalized(), z)


## 挥砍刀光：圆心 center，朝 fwd 鼓出去，沿 swing 扫过，半径 radius，弧度 span（度）。顺着挥的方向转一小截、略放大、内缘先碎后散
static func slash(center: Vector3, fwd: Vector3, swing: Vector3, radius: float, span: int, col: Color, dur := 0.26) -> MeshInstance3D:
	var b := arc_basis(fwd, swing)
	var m := slash_mat(col)
	var mi := _mi(crescent(span, 0), m)
	mi.global_transform = Transform3D(b.rotated(b.y, 0.5).scaled(Vector3.ONE * radius * 0.84), center)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.rotated(b.y, -0.16).scaled(Vector3.ONE * radius * 1.1), center), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)
	return mi


## 飞出去的剑气：从 center 朝 fwd 飞 dist 米，越飞越大（grow_far），每 ring_gap 米劈开一次空气（air_split），飞完散掉。
## 「往远处飞的东西会缩成一个点」：所以要越飞越大 + 沿路留东西（破空圈）。
static func fly_slash(center: Vector3, fwd: Vector3, swing: Vector3, radius: float, col: Color, dist := 30.0, speed := 55.0, ring_gap := 5.0, grow_far := 1.5, rich := true) -> void:
	var b := arc_basis(fwd, swing)
	var m := slash_mat(col, 0.6, 5.0)
	var mi := _mi(crescent(150, 1), m)
	var f := fwd.normalized()
	var dur := dist / speed
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * radius), center)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.scaled(Vector3.ONE * radius * grow_far), center + f * dist), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur * 0.35).set_delay(dur * 0.65)
	tw.chain().tween_callback(mi.queue_free)
	# 沿路按「距离」放破空圈（不是按时间）；手机档间距翻倍
	var gap := ring_gap * (2.0 if lite else 1.0)
	var n := int(dist / gap)
	for i in range(1, n + 1):
		var d := gap * float(i)
		var t := d / speed
		var r := radius * lerpf(1.0, grow_far, d / dist) * 0.85
		var p := center + f * d
		mi.get_tree().create_timer(t).timeout.connect(func() -> void:
			if cam_dist(p) > 5.0:
				air_split(p, f, r, col, rich))


## 一圈立在世界里的空间波动。normal = 片的法线（去向 = 破空；UP = 震地）。inward = 往里收（蓄力）
static func space_wave(pos: Vector3, normal: Vector3, radius: float, col: Color, dur := 0.45, strength := 0.06, inward := false) -> MeshInstance3D:
	var m := ShaderMaterial.new()
	m.shader = SH_WAVE
	m.render_priority = -90
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("power", 1.0)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("calm", 0.5)
	m.set_shader_parameter("flow_dir", -1.0 if inward else 1.0)
	m.set_shader_parameter("pulse", 1.0 if inward else 0.15)
	m.set_shader_parameter("hole", 0.02)
	var mi := _mi(quad(), m)
	mi.global_transform = Transform3D(basis_z(normal).scaled(Vector3.ONE * radius * 2.0), pos)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(m, "shader_parameter/pulse", 0.1 if inward else 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN if inward else Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/power", 0.0, dur * 0.45).set_delay(dur * 0.55)
	tw.chain().tween_callback(mi.queue_free)
	return mi


## 一片破空气浪圈：垂直于 dir，从半径 r0 甩到 r1、淡掉。col_a 墨色为主，col_b 夹几道本色
static func tear(pos: Vector3, dir: Vector3, r0: float, r1: float, dur := 0.5, col_a := Color(0.02, 0.0, 0.03), col_b := Color(0.55, 0.02, 0.04)) -> void:
	var m := ShaderMaterial.new()
	m.shader = SH_TEAR
	m.set_shader_parameter("seed", randf() * 20.0)
	m.set_shader_parameter("alpha", 0.92)
	m.set_shader_parameter("age", 0.0)
	m.set_shader_parameter("col_a", col_a)
	m.set_shader_parameter("col_b", col_b)
	var mi := _mi(quad(), m)
	var z := (dir.normalized() + Vector3(randf_range(-0.16, 0.16), randf_range(-0.16, 0.16), randf_range(-0.16, 0.16))).normalized()
	var b := basis_z(z).rotated(z, randf() * TAU)       # 歪一点：不是整整齐齐的靶子
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * r0 * 2.0), pos)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "global_transform", Transform3D(b.rotated(z, randf_range(-0.5, 0.5)).scaled(Vector3.ONE * r1 * 2.0), pos), dur).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur)
	tw.chain().tween_callback(mi.queue_free)


## 这一处空气被劈开：立着的空间波动 +（rich）两片墨色夹本色的气浪圈
static func air_split(pos: Vector3, dir: Vector3, radius: float, col: Color, rich := true) -> void:
	space_wave(pos, dir, radius * (2.2 if rich else 1.6), col, 0.5 if rich else 0.4, 0.09 if rich else 0.06)
	if not rich:
		return
	var dark := Color.from_hsv(fmod(col.h + 0.03, 1.0), 0.9, 0.45)
	tear(pos, dir, radius * 1.2, radius * 3.0, 0.55, Color(0.02, 0.01, 0.03), dark)
	if not lite:
		tear(pos - dir.normalized() * 0.8, dir, radius * 0.9, radius * 2.1, 0.42, Color(0.02, 0.01, 0.03), dark)


## 一道冲出去的流体带（水龙 / 绸带 / 气流）：从 from 沿 dir 长出 length 米，再从根往头一块块剥落。
## face = 带子平面的法线：默认 UP（平躺贴地）；给「指向镜头」的方向就立起来正对镜头（横穿画面时最好读）。
## 别让带子顺着镜头视线往前伸 —— 那样只剩一个断面。
static func flow_band(from: Vector3, dir: Vector3, length: float, width: float, col: Color, dur := 0.7, face := Vector3.UP) -> MeshInstance3D:
	var m := flow_mat(col)
	var mi := _mi(strip(length, width), m)
	var z := -dir.normalized()
	var y := face - z * face.dot(z)
	if y.length_squared() < 1e-4:
		y = Vector3.UP - z * z.y
	y = y.normalized()
	var b := Basis(y.cross(z).normalized(), y, z)
	# 注意：Basis.scaled() 是沿「世界轴」缩放；非等比缩放要乘在右边（本地轴），不然带子会被拧歪
	mi.global_transform = Transform3D(b * Basis.from_scale(Vector3(1.0, 1.0, 0.05)), from)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, dur * 0.25).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur * 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	return mi


## 地上一圈流体往外推（r0 → r1）
static func flow_ring(g: Vector3, r0: float, r1: float, col: Color, dur := 0.4) -> void:
	var m := flow_mat(col, 5.0)
	var mi := _mi(ring(1.0, 0.35), m)
	mi.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * r0), g + Vector3.UP * 0.05)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * r1, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, dur).set_delay(dur * 0.3)
	tw.chain().tween_callback(mi.queue_free)


## 一圈锯齿浪花冠：0.07 秒从地里窜起（回弹过冲）→ 往外胀、一块块剥落
static func foam_crown(g: Vector3, r: float, h: float, col: Color, delay := 0.0, n := 14) -> void:
	var m := flow_mat(col, 4.0, true)
	var mi := _mi(crown(maxf(r, 0.3), maxf(h, 0.3), n, randi() % 6), m)
	mi.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU), g + Vector3.UP * 0.02)
	mi.scale = Vector3(0.8, 0.02, 0.8)
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.07).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.35, 1.15, 1.35), 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "shader_parameter/age", 1.0, 0.42).set_delay(0.06)
	tw.chain().tween_callback(mi.queue_free)


## 一把溅出去的硬边点（水珠 / 火星 / 碎屑），一个 MultiMesh 画完
static func spray(pos: Vector3, dir: Vector3, n: int, speed: float, spread: float, size: float, col: Color, floor_y := -INF) -> Node3D:
	return ToonSpray.burst(pos, dir, n, speed, spread, size, col, floor_y)


## 「落地砸水」整套：两圈浪花冠（错开一拍）+ 三把水珠 + 一圈往外推的地面浪 + 平躺空间波动
static func splash_impact(g: Vector3, r: float, col: Color) -> void:
	foam_crown(g, r, r * 1.15, col, 0.0, 17)
	foam_crown(g, r * 0.6, r * 1.7, col, 0.06, 11)
	spray(g + Vector3.UP * 0.6, Vector3.UP, 56, 14.0, 0.7, 0.5, Color.WHITE.lerp(col, 0.3), g.y)
	spray(g + Vector3.UP * 0.4, Vector3.UP, 30, 9.0, 1.7, 0.38, Color.WHITE.lerp(col, 0.3), g.y)
	flow_ring(g, r * 0.5, r * 1.55, col, 0.38)
	space_wave(g + Vector3.UP * 0.1, Vector3.UP, r * 1.6, col, 0.45, 0.05)


## 漫画烟雾弹：一团 lobes 个实心球，0.12 秒过冲弹出，hold 秒后按噪声一块块崩掉
static func puff(pos: Vector3, radius: float, col: Color, hold := 0.35, lobes := 7, acc := Color(0.35, 1.0, 0.85)) -> Node3D:
	var holder := Node3D.new()
	host().add_child(holder)
	holder.global_position = pos
	var m := puff_mat(col, acc)
	m.set_shader_parameter("unit", 1.0 / maxf(radius * 0.6, 0.2))
	if lite:
		lobes = maxi(lobes * 2 / 3, 3)
	for i in lobes:
		var mi := MeshInstance3D.new()
		mi.mesh = sphere()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		var a := TAU * float(i) / float(lobes) + randf() * 0.5
		var off := Vector3(cos(a), randf_range(-0.1, 0.6), sin(a)) * radius * (0.55 if i > 0 else 0.0)
		var s := radius * randf_range(0.5, 0.75) * (1.25 if i == 0 else 1.0)
		mi.position = off
		mi.scale = Vector3.ONE * 0.05
		var tw := mi.create_tween()
		tw.tween_interval(0.02 * float(i))
		tw.tween_property(mi, "scale", Vector3.ONE * s * 1.18, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "scale", Vector3.ONE * s, 0.1)
		tw.tween_property(mi, "position", off * 1.25 + Vector3.UP * radius * 0.3, hold + 0.5)
	var tw2 := holder.create_tween()
	tw2.tween_interval(0.12 + hold)
	tw2.tween_property(m, "shader_parameter/dissolve", 1.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw2.tween_callback(holder.queue_free)
	return holder


## 黑白漫画冲击帧（过场级才用！）：dur 秒，中间翻一次白纸黑线 ↔ 黑底白线，带集中线。focus = 屏幕焦点 0~1
static func manga_flash(dur := 0.25, focus := Vector2(0.5, 0.5), flips := 1) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	host().get_tree().root.add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = SH_MANGA
	m.set_shader_parameter("center", focus)
	m.set_shader_parameter("lines", 0.8)
	m.set_shader_parameter("seed", randf() * 10.0)
	m.set_shader_parameter("k", 1.0)
	m.set_shader_parameter("invert", 0.0)
	rect.material = m
	layer.add_child(rect)
	m.set_shader_parameter("aspect", rect.get_viewport_rect().size.x / maxf(rect.get_viewport_rect().size.y, 1.0))
	var tw := rect.create_tween()
	var step := dur / float(flips + 1)
	for i in flips:
		tw.tween_interval(step)
		tw.tween_callback(func() -> void:
			m.set_shader_parameter("invert", 1.0 - float(m.get_shader_parameter("invert")))
			m.set_shader_parameter("seed", randf() * 10.0))
	tw.tween_interval(step)
	tw.tween_callback(layer.queue_free)


## 顿帧：整体时间放慢 sec 秒（按真实时间）。命中 0.04~0.13
static func hitstop(sec := 0.06, scale := 0.05) -> void:
	var tree := host().get_tree()
	Engine.time_scale = scale
	await tree.create_timer(sec, true, false, true).timeout
	Engine.time_scale = 1.0


## 镜头震：h_offset / v_offset 抖 dur 秒（不动镜头本身的变换，不和跟随脚本打架）
static func shake(cam: Camera3D, amp := 0.25, dur := 0.25) -> void:
	if cam == null:
		return
	var tw := cam.create_tween()
	var n := int(dur / 0.03)
	for i in n:
		var k := amp * (1.0 - float(i) / float(n))
		tw.tween_property(cam, "h_offset", randf_range(-k, k), 0.03)
		tw.parallel().tween_property(cam, "v_offset", randf_range(-k, k) * 0.7, 0.03)
	tw.tween_property(cam, "h_offset", 0.0, 0.05)
	tw.parallel().tween_property(cam, "v_offset", 0.0, 0.05)


# ======================================================================
# 预热
# ======================================================================

## 进关卡时调一次：每种材质在镜头前摆一个看不见的小件画两帧再删。
## Compatibility（手机 / 网页）渲染器是「第一次画到才编着色器」，不预热 = 第一次放招卡一拍。
## 自己新写的着色器 / 新的材质组合（MultiMesh 和普通网格是不同变体）也要加进来。
static func warm(cam: Camera3D) -> void:
	if cam == null:
		return
	var at := cam.global_position - cam.global_basis.z * 2.0
	var nodes: Array[Node3D] = []
	var items := [
		[crescent(150, 0), slash_mat(Color(0.4, 0.8, 1.0))],
		[strip(2.0, 1.0), flow_mat(Color(0.2, 0.5, 1.0))],
		[crown(1.0, 1.0, 6, 1), flow_mat(Color(0.2, 0.5, 1.0), 4.0, true)],
		[sphere(), puff_mat(Color(0.7, 0.7, 0.9))],
		[sphere(), solid_mat(Color(0.3, 0.5, 0.9))],
	]
	for it: Array in items:
		var mi := _mi(it[0], it[1])
		mi.global_position = at
		mi.scale = Vector3.ONE * 0.01
		nodes.append(mi)
	for sh: Shader in [SH_TEAR, SH_WAVE]:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("power", 0.01)
		var mi := _mi(quad(), m)
		mi.global_position = at
		mi.scale = Vector3.ONE * 0.01
		nodes.append(mi)
	var sp := ToonSpray.burst(at, Vector3.UP, 2, 0.1, 0.1, 0.01, Color.WHITE)
	if sp != null:
		nodes.append(sp)
	var tree := cam.get_tree()
	await tree.process_frame
	await tree.process_frame
	for n in nodes:
		if is_instance_valid(n):
			n.queue_free()
