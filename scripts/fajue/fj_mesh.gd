extends RefCounted
## 法诀 · 网格：飞剑、玄冰锥、冰刺、方片。全是代码搭的平面着色小网格（各自配 fj_blade / fj_ice 着色器）。
## 朝向约定：飞行物的尖朝 −Z（look_at 直接对准去向），原点在重心附近（回旋时绕它转）。
## TANGENT 里写的是「从中轴往外」的方向，给墨线（dragon_half_outline）往外撑用。
## 缓存挂在场景树根的 meta 上（别用 static var 攥资源：退出时会报没释放）。

const KEY := "fj_mesh_cache"


static func _cache() -> Dictionary:
	var root := (Engine.get_main_loop() as SceneTree).root
	if not root.has_meta(KEY):
		root.set_meta(KEY, {})
	return root.get_meta(KEY)


static func quad() -> QuadMesh:
	var c := _cache()
	if not c.has("quad"):
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		c["quad"] = q
	return c["quad"]


# ------------------------------------------------------------------ 小工具

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2,
		col: Color, axis_pt: Vector3, axis_dir: Vector3, u2a := Vector2.ZERO, u2b := Vector2.ZERO, u2c := Vector2.ZERO) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	# 法线朝外：背着中轴
	var mid := (a + b + c) / 3.0
	var out := _outward(mid, axis_pt, axis_dir)
	var pts := [a, b, c]
	var uvs := [ua, ub, uc]
	var u2s := [u2a, u2b, u2c]
	if n.dot(out) < 0.0:
		n = -n
		pts = [a, c, b]
		uvs = [ua, uc, ub]
		u2s = [u2a, u2c, u2b]
	# Godot 正面是顺时针：按法线反一下绕序
	for i in [0, 2, 1]:
		var p: Vector3 = pts[i]
		var t := _outward(p, axis_pt, axis_dir)
		st.set_normal(n)
		st.set_tangent(Plane(t.x, t.y, t.z, 1.0))
		st.set_color(col)
		st.set_uv(uvs[i])
		st.set_uv2(u2s[i])
		st.add_vertex(p)


static func _outward(p: Vector3, axis_pt: Vector3, axis_dir: Vector3) -> Vector3:
	var d := p - axis_pt
	d -= axis_dir * d.dot(axis_dir)
	if d.length_squared() < 1e-10:
		return axis_dir
	return d.normalized()


# ------------------------------------------------------------------ 飞剑

## 一柄修长的剑：菱形截面剑身（剑脊一道棱）+ 云头剑格 + 剑柄 + 剑首灵珠。全长约 2.55（尖 −1.4 … 剑首 +1.15）。
static func sword() -> ArrayMesh:
	var c := _cache()
	if c.has("sword"):
		return c["sword"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ax := Vector3.ZERO
	var az := Vector3(0, 0, 1)
	var blade := Color(1, 0, 0)
	var metal := Color(0, 0, 0)
	var wrap := Color(0, 0, 1)
	var gem := Color(0, 1, 0)

	# 剑身：沿 z 分几环。z0 = 剑格处，z1 = 剑尖。修长：剑身占全长八成，剑格只比剑身宽一点（太宽从远处看像个十字）
	var z0 := 0.62
	var z1 := -1.4
	var rings := [
		[0.00, 0.07, 0.026], [0.08, 0.086, 0.03], [0.4, 0.08, 0.027],
		[0.76, 0.068, 0.022], [0.92, 0.04, 0.013], [1.00, 0.0, 0.0],
	]
	for i in rings.size() - 1:
		var ra: Array = rings[i]
		var rb: Array = rings[i + 1]
		var za := lerpf(z0, z1, ra[0])
		var zb := lerpf(z0, z1, rb[0])
		for side in [-1.0, 1.0]:
			for top in [-1.0, 1.0]:
				var sa := Vector3(0, top * ra[2], za)
				var sb := Vector3(0, top * rb[2], zb)
				var ea := Vector3(side * ra[1], 0, za)
				var eb := Vector3(side * rb[1], 0, zb)
				var ta: float = ra[0]
				var tb: float = rb[0]
				_tri(st, sa, ea, eb, Vector2(0, ta), Vector2(1, ta), Vector2(1, tb), blade, ax, az)
				_tri(st, sa, eb, sb, Vector2(0, ta), Vector2(1, tb), Vector2(0, tb), blade, ax, az)

	# 剑格：窄窄的云头（XZ 面上一个两头尖的六边形，上下各一层），两翼往剑尖那头翘
	var g := [
		Vector2(-0.14, 0.585), Vector2(-0.07, 0.62), Vector2(0.07, 0.62),
		Vector2(0.14, 0.585), Vector2(0.06, 0.69), Vector2(-0.06, 0.69),
	]
	var gy := 0.032
	var gc := Vector3(0, 0, 0.66)
	for i in g.size():
		var p: Vector2 = g[i]
		var q: Vector2 = g[(i + 1) % g.size()]
		var a := Vector3(p.x, gy, p.y)
		var b := Vector3(q.x, gy, q.y)
		var a2 := Vector3(p.x, -gy, p.y)
		var b2 := Vector3(q.x, -gy, q.y)
		_tri(st, Vector3(0, gy * 1.5, gc.z), a, b, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, metal, gc, Vector3.RIGHT)
		_tri(st, Vector3(0, -gy * 1.5, gc.z), a2, b2, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, metal, gc, Vector3.RIGHT)
		_tri(st, a, a2, b2, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, metal, gc, Vector3.UP)
		_tri(st, a, b2, b, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, metal, gc, Vector3.UP)

	# 剑柄：一段四棱柱
	_prism4(st, Vector3(0, 0, 0.7), Vector3(0, 0, 0.98), 0.03, 0.028, wrap)
	# 剑首：一颗八面体灵珠
	var pc := Vector3(0, 0, 1.02)
	var pr := 0.042
	var oct := [Vector3(pr, 0, 0), Vector3(0, pr, 0), Vector3(-pr, 0, 0), Vector3(0, -pr, 0)]
	for i in 4:
		var a: Vector3 = pc + oct[i]
		var b: Vector3 = pc + oct[(i + 1) % 4]
		_tri(st, pc + Vector3(0, 0, pr * 1.3), a, b, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, gem, pc, Vector3.ZERO)
		_tri(st, pc - Vector3(0, 0, pr * 1.1), a, b, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, gem, pc, Vector3.ZERO)
	var m := st.commit()
	c["sword"] = m
	return m


static func _prism4(st: SurfaceTool, a: Vector3, b: Vector3, hw: float, hh: float, col: Color) -> void:
	var ax := (b - a).normalized()
	var offs := [Vector3(hw, 0, 0), Vector3(0, hh, 0), Vector3(-hw, 0, 0), Vector3(0, -hh, 0)]
	for i in 4:
		var o0: Vector3 = offs[i]
		var o1: Vector3 = offs[(i + 1) % 4]
		_tri(st, a + o0, a + o1, b + o1, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, col, a, ax)
		_tri(st, a + o0, b + o1, b + o0, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, col, a, ax)


# ------------------------------------------------------------------ 玄冰

## 一个面：UV = 重心坐标前两项，UV2.x = 第三项，UV2.y = 0 根 … 1 尖。quad_diag：把某一项恒置 1（那条对角线不当棱画）。
static func _facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ta: float, tb: float, tc: float,
		rnd: float, axis_pt: Vector3, axis_dir: Vector3, hide := -1) -> void:
	var bc := [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]
	if hide >= 0:
		for i in 3:
			var v: Vector3 = bc[i]
			v[hide] = 1.0
			bc[i] = v
	var col := Color(rnd, 0, 0)
	_tri(st, a, b, c, Vector2(bc[0].x, bc[0].y), Vector2(bc[1].x, bc[1].y), Vector2(bc[2].x, bc[2].y), col, axis_pt, axis_dir,
		Vector2(bc[0].z, ta), Vector2(bc[1].z, tb), Vector2(bc[2].z, tc))


static func _quad_facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ta: float, tb: float, tc: float, td: float,
		rnd: float, axis_pt: Vector3, axis_dir: Vector3) -> void:
	# (a b c) + (a c d)：对角线 a–c 在第一个三角里对着 b（第 1 项为零），在第二个里对着 d（第 2 项为零）
	_facet(st, a, b, c, ta, tb, tc, rnd, axis_pt, axis_dir, 1)
	_facet(st, a, c, d, ta, tc, td, rnd, axis_pt, axis_dir, 2)


## 玄冰锥：六棱的长晶体，前尖长后尖短，棱不完全对称（像天然结的）。尖 −1.0 … 尾 +0.55。
static func shard() -> ArrayMesh:
	var c := _cache()
	if c.has("shard"):
		return c["shard"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ax := Vector3.ZERO
	var az := Vector3(0, 0, 1)
	var ra := [0.2, 0.165, 0.205, 0.17, 0.195, 0.16]
	var rb := [0.14, 0.12, 0.15, 0.115, 0.145, 0.125]
	var tip := Vector3(0.012, -0.008, -1.0)
	var tail := Vector3(-0.01, 0.01, 0.55)
	var za := -0.2
	var zb := 0.26
	for i in 6:
		var j := (i + 1) % 6
		var a0 := TAU * float(i) / 6.0 + 0.2
		var a1 := TAU * float(j) / 6.0 + 0.2
		var pa0 := Vector3(cos(a0) * ra[i], sin(a0) * ra[i], za)
		var pa1 := Vector3(cos(a1) * ra[j], sin(a1) * ra[j], za)
		var pb0 := Vector3(cos(a0) * rb[i], sin(a0) * rb[i], zb)
		var pb1 := Vector3(cos(a1) * rb[j], sin(a1) * rb[j], zb)
		var rnd := fmod(float(i) * 0.37 + 0.13, 1.0)
		_facet(st, tip, pa0, pa1, 1.0, 0.45, 0.45, rnd, ax, az)
		_quad_facet(st, pa0, pb0, pb1, pa1, 0.45, 0.15, 0.15, 0.45, fmod(rnd + 0.41, 1.0), ax, az)
		_facet(st, tail, pb0, pb1, 0.0, 0.15, 0.15, fmod(rnd + 0.7, 1.0), ax, az)
	var m := st.commit()
	c["shard"] = m
	return m


## 冰刺：立着的五棱晶柱，底在 y = 0、尖在 y = 1、底半径 1（按实例缩放定粗细高矮）。
static func spike() -> ArrayMesh:
	var c := _cache()
	if c.has("spike"):
		return c["spike"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ax := Vector3.ZERO
	var ay := Vector3.UP
	var r0 := [1.0, 0.86, 1.0, 0.9, 0.95]
	var r1 := [0.74, 0.6, 0.78, 0.66, 0.7]
	var tip := Vector3(0.1, 1.0, -0.06)
	for i in 5:
		var j := (i + 1) % 5
		var a0 := TAU * float(i) / 5.0
		var a1 := TAU * float(j) / 5.0
		var p0 := Vector3(cos(a0) * r0[i], 0.0, sin(a0) * r0[i])
		var p1 := Vector3(cos(a1) * r0[j], 0.0, sin(a1) * r0[j])
		var q0 := Vector3(cos(a0) * r1[i], 0.42, sin(a0) * r1[i])
		var q1 := Vector3(cos(a1) * r1[j], 0.42, sin(a1) * r1[j])
		var rnd := fmod(float(i) * 0.29 + 0.07, 1.0)
		_quad_facet(st, p0, q0, q1, p1, 0.0, 0.4, 0.4, 0.0, rnd, ax, ay)
		_facet(st, tip, q0, q1, 1.0, 0.4, 0.4, fmod(rnd + 0.5, 1.0), ax, ay)
	var m := st.commit()
	c["spike"] = m
	return m


## 一圈冰刺拼成一个网格（驻留的冰刺阵 / 冻住时脚下那一簇）：n 根，半径 0 ~ 1 里随机摆，往外歪。
static func spike_cluster(n: int, seed_v: int) -> ArrayMesh:
	var key := "cluster_%d_%d" % [n, seed_v]
	var c := _cache()
	if c.has(key):
		return c[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in n:
		var ang := TAU * (float(k) + rng.randf() * 0.6) / float(n)
		var rad := 0.18 + 0.78 * sqrt(rng.randf()) if k > 0 else 0.0
		var base := Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		var h := lerpf(0.95, 0.4, rad) * rng.randf_range(0.75, 1.15)
		var w := rng.randf_range(0.085, 0.14) * (1.25 if k == 0 else 1.0)
		var lean := Vector3(cos(ang), 0.0, sin(ang)) * rad * rng.randf_range(0.25, 0.5)
		var tip := base + Vector3(0, h, 0) + lean
		var up := (tip - base).normalized()
		var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		var fwd := up.cross(side)
		var m5 := 5
		for i in m5:
			var j := (i + 1) % m5
			var a0 := TAU * float(i) / float(m5) + float(k)
			var a1 := TAU * float(j) / float(m5) + float(k)
			var p0 := base + (side * cos(a0) + fwd * sin(a0)) * w
			var p1 := base + (side * cos(a1) + fwd * sin(a1)) * w
			var mid := base.lerp(tip, 0.45)
			var q0 := mid + (side * cos(a0) + fwd * sin(a0)) * w * 0.72
			var q1 := mid + (side * cos(a1) + fwd * sin(a1)) * w * 0.72
			var rnd := rng.randf()
			_quad_facet(st, p0, q0, q1, p1, 0.0, 0.42, 0.42, 0.0, rnd, base, up)
			_facet(st, tip, q0, q1, 1.0, 0.42, 0.42, fmod(rnd + 0.5, 1.0), base, up)
	var m := st.commit()
	c[key] = m
	return m


## 冻住的人身上那层冰壳：一个棱角分明的大晶块（底宽、往上收、顶上几个尖），单位大小约 1 × 1.25 × 1。
static func ice_block() -> ArrayMesh:
	var c := _cache()
	if c.has("block"):
		return c["block"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ax := Vector3(0, 0.5, 0)
	var ay := Vector3.UP
	var n := 7
	var r0 := [0.6, 0.5, 0.62, 0.52, 0.58, 0.5, 0.61]
	var r1 := [0.56, 0.62, 0.5, 0.64, 0.52, 0.6, 0.5]
	var h1 := [0.7, 0.82, 0.66, 0.86, 0.72, 0.8, 0.74]
	var tips := [Vector3(0.16, 1.12, 0.08), Vector3(-0.22, 1.0, -0.14), Vector3(0.02, 1.06, 0.26), Vector3(-0.05, 1.18, -0.02)]
	for i in n:
		var j := (i + 1) % n
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(j) / float(n)
		var p0 := Vector3(cos(a0) * r0[i], 0.0, sin(a0) * r0[i])
		var p1 := Vector3(cos(a1) * r0[j], 0.0, sin(a1) * r0[j])
		var q0 := Vector3(cos(a0) * r1[i], h1[i], sin(a0) * r1[i])
		var q1 := Vector3(cos(a1) * r1[j], h1[j], sin(a1) * r1[j])
		var rnd := fmod(float(i) * 0.23 + 0.11, 1.0)
		_quad_facet(st, p0, q0, q1, p1, 0.0, 0.5, 0.5, 0.0, rnd, ax, ay)
		var tp: Vector3 = tips[i % tips.size()]
		_facet(st, tp, q0, q1, 1.0, 0.5, 0.5, fmod(rnd + 0.45, 1.0), ax, ay)
	var m := st.commit()
	c["block"] = m
	return m
