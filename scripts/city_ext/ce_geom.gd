extends RefCounted
## 涩谷分区的小网格拼装器（CE-01）：箱子 / 棱柱 / 圆球 / 贴地条带，顶点色带自发光（alpha < 1 = 亮，同 CityCel.flat 的 vcol 约定）。
## 全部非索引三角形、平涂；所有分区的东西共用 CityCel 那一份合并着色器，不新增着色器程序。
## Godot 的正面是顺时针：每个面按「给定法线」自己定绕序，调用方不用管。故意不写 class_name。

var pos := PackedVector3Array()
var nrm := PackedVector3Array()
var col := PackedColorArray()


func is_empty() -> bool:
	return pos.is_empty()


func tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	# 几何法线（右手、逆时针）和 n 同向 = 逆时针朝外，要换成顺时针：交换 b / c
	var g := (b - a).cross(c - a)
	if g.dot(n) > 0.0:
		var t := b
		b = c
		c = t
		var tc := cb
		cb = cc
		cc = tc
	pos.append(a)
	pos.append(b)
	pos.append(c)
	nrm.append(n)
	nrm.append(n)
	nrm.append(n)
	col.append(ca)
	col.append(cb)
	col.append(cc)


## 四边形（abcd 绕一圈），n = 朝外法线；ca..cd 四个顶点色
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	tri(a, b, c, n, ca, cb, cc)
	tri(a, c, d, n, ca, cc, cd)


func quad1(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, color: Color) -> void:
	quad(a, b, c, d, n, color, color, color, color)


## 立着的箱子：p = 底面中心，size = (宽 x, 高 y, 深 z)，yaw 绕 Y 转；底→顶的渐变色；top_col = 顶面色（默认同 hi）；alpha < 1 = 自发光
func box(p: Vector3, size: Vector3, yaw: float, lo: Color, hi: Color, top_col := Color(0, 0, 0, -1), bottom := false) -> void:
	var b := Basis(Vector3.UP, yaw)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var y0 := 0.0
	var y1 := size.y
	var c := [Vector3(-hx, y0, -hz), Vector3(hx, y0, -hz), Vector3(hx, y0, hz), Vector3(-hx, y0, hz)]
	var t := [Vector3(-hx, y1, -hz), Vector3(hx, y1, -hz), Vector3(hx, y1, hz), Vector3(-hx, y1, hz)]
	for i in 4:
		var j := (i + 1) % 4
		var a0: Vector3 = p + b * (c[i] as Vector3)
		var a1: Vector3 = p + b * (c[j] as Vector3)
		var b0: Vector3 = p + b * (t[i] as Vector3)
		var b1: Vector3 = p + b * (t[j] as Vector3)
		var n := ((a1 - a0).cross(Vector3.UP)).normalized()
		quad(a0, a1, b1, b0, n, lo, lo, hi, hi)
	var tc: Color = hi if top_col.a < 0.0 else top_col
	quad1(p + b * (t[0] as Vector3), p + b * (t[1] as Vector3), p + b * (t[2] as Vector3), p + b * (t[3] as Vector3), Vector3.UP, tc)
	if bottom:
		quad1(p + b * (c[0] as Vector3), p + b * (c[1] as Vector3), p + b * (c[2] as Vector3), p + b * (c[3] as Vector3), Vector3.DOWN, lo)


## 任意方向的细长条（梁 / 柱 / 斜撑）：从 a 到 b，截面 w × t（宽 w 沿 side 方向，厚 t），side 给个参考方向
func beam(a: Vector3, b: Vector3, w: float, t: float, color: Color, side := Vector3.UP, color_b := Color(0, 0, 0, -1)) -> void:
	var d := b - a
	if d.length() < 0.001:
		return
	var f := d.normalized()
	var s := f.cross(side)
	if s.length() < 0.01:
		s = f.cross(Vector3.RIGHT)
	s = s.normalized()
	var u := s.cross(f).normalized()
	var cb: Color = color if color_b.a < 0.0 else color_b
	var hw := w * 0.5
	var ht := t * 0.5
	var ra: Array[Vector3] = [a - s * hw - u * ht, a + s * hw - u * ht, a + s * hw + u * ht, a - s * hw + u * ht]
	var rb: Array[Vector3] = [b - s * hw - u * ht, b + s * hw - u * ht, b + s * hw + u * ht, b - s * hw + u * ht]
	var ns: Array[Vector3] = [-u, s, u, -s]
	for i in 4:
		var j := (i + 1) % 4
		quad(ra[i], ra[j], rb[j], rb[i], ns[i], color, color, cb, cb)
	quad1(ra[0], ra[1], ra[2], ra[3], -f, color)
	quad1(rb[0], rb[1], rb[2], rb[3], f, cb)


## 棱柱 / 圆台：底面中心 p，n 边，下半径 r0、上半径 r1，高 h
func prism(p: Vector3, sides: int, r0: float, r1: float, h: float, lo: Color, hi: Color, cap := true, yaw := 0.0) -> void:
	for i in sides:
		var a0 := yaw + TAU * float(i) / float(sides)
		var a1 := yaw + TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var am := (a0 + a1) * 0.5
		var n := Vector3(cos(am), (r0 - r1) / maxf(h, 0.001), sin(am)).normalized()
		quad(p + d0 * r0, p + d1 * r0, p + Vector3(0, h, 0) + d1 * r1, p + Vector3(0, h, 0) + d0 * r1, n, lo, lo, hi, hi)
		if cap and r1 > 0.001:
			tri(p + Vector3(0, h, 0) + d0 * r1, p + Vector3(0, h, 0) + d1 * r1, p + Vector3(0, h, 0), Vector3.UP, hi, hi, hi)


## 圆球（二十面体细分 1 次 = 80 面），椭球用 scale；颜色按高度从 lo 渐变到 hi；平滑法线（暗部在下面）
func blob(c: Vector3, radius: Vector3, lo: Color, hi: Color, flat := false, sub := true) -> void:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v: Array[Vector3] = []
	for q: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
			Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		v.append(q.normalized())
	var f := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
			[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for tri_i: Array in f:
		var a: Vector3 = v[tri_i[0]]
		var b: Vector3 = v[tri_i[1]]
		var cc: Vector3 = v[tri_i[2]]
		if not sub:
			_blob_tri(c, radius, a, b, cc, lo, hi, flat)
			continue
		var ab := ((a + b) * 0.5).normalized()
		var bc := ((b + cc) * 0.5).normalized()
		var ca := ((cc + a) * 0.5).normalized()
		for s: Array in [[a, ab, ca], [b, bc, ab], [cc, ca, bc], [ab, bc, ca]]:
			_blob_tri(c, radius, s[0], s[1], s[2], lo, hi, flat)


func _blob_tri(c: Vector3, r: Vector3, a: Vector3, b: Vector3, d: Vector3, lo: Color, hi: Color, flat: bool) -> void:
	var pa := c + a * r
	var pb := c + b * r
	var pd := c + d * r
	var fn := ((a + b + d) / 3.0).normalized()
	var g := (pb - pa).cross(pd - pa)
	var na := fn if flat else a
	var nb := fn if flat else b
	var nd := fn if flat else d
	var ca := lo.lerp(hi, clampf(a.y * 0.5 + 0.5, 0.0, 1.0))
	var cb := lo.lerp(hi, clampf(b.y * 0.5 + 0.5, 0.0, 1.0))
	var cd := lo.lerp(hi, clampf(d.y * 0.5 + 0.5, 0.0, 1.0))
	if g.dot(fn) > 0.0:
		pos.append_array([pa, pd, pb])
		nrm.append_array([na, nd, nb])
		col.append_array([ca, cd, cb])
	else:
		pos.append_array([pa, pb, pd])
		nrm.append_array([na, nb, nd])
		col.append_array([ca, cb, cd])


## 贴地条带：沿折线 pts（x, z 世界坐标）铺宽 w 的带，高度 = h_fn(x, z) + lift；sub = 每段再切几份（坡上跟地形）
func ribbon(pts: Array, w: float, lift: float, h_fn: Callable, color: Color, sub := 1, color2 := Color(0, 0, 0, -1)) -> void:
	var c2: Color = color if color2.a < 0.0 else color2
	var prev_l := Vector3.INF
	var prev_r := Vector3.INF
	var total := 0.0
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var d := (b - a)
		var len := d.length()
		if len < 0.01:
			continue
		var dn := d / len
		var sd := Vector2(-dn.y, dn.x) * w * 0.5
		for k in range(0, sub):
			var t0 := float(k) / float(sub)
			var t1 := float(k + 1) / float(sub)
			var p0 := a + d * t0
			var p1 := a + d * t1
			var l0 := Vector3(p0.x - sd.x, float(h_fn.call(p0.x - sd.x, p0.y - sd.y)) + lift, p0.y - sd.y)
			var r0 := Vector3(p0.x + sd.x, float(h_fn.call(p0.x + sd.x, p0.y + sd.y)) + lift, p0.y + sd.y)
			var l1 := Vector3(p1.x - sd.x, float(h_fn.call(p1.x - sd.x, p1.y - sd.y)) + lift, p1.y - sd.y)
			var r1 := Vector3(p1.x + sd.x, float(h_fn.call(p1.x + sd.x, p1.y + sd.y)) + lift, p1.y + sd.y)
			var ca := color.lerp(c2, total / 400.0)
			quad(l0, r0, r1, l1, Vector3.UP, ca, ca, ca, ca)
			total += len / float(sub)
	prev_l = prev_r


## 一块贴地的矩形（按格切，跟地形）：x0 z0 x1 z1，步长 step，颜色随位置变化 col_fn(x, z) -> Color
func patch(x0: float, z0: float, x1: float, z1: float, step: float, lift: float, h_fn: Callable, col_fn: Callable) -> void:
	var nx := maxi(1, ceili((x1 - x0) / step))
	var nz := maxi(1, ceili((z1 - z0) / step))
	var sx := (x1 - x0) / float(nx)
	var sz := (z1 - z0) / float(nz)
	for j in nz:
		for i in nx:
			var xa := x0 + float(i) * sx
			var za := z0 + float(j) * sz
			var xb := xa + sx
			var zb := za + sz
			var pa := Vector3(xa, float(h_fn.call(xa, za)) + lift, za)
			var pb := Vector3(xb, float(h_fn.call(xb, za)) + lift, za)
			var pc := Vector3(xb, float(h_fn.call(xb, zb)) + lift, zb)
			var pd := Vector3(xa, float(h_fn.call(xa, zb)) + lift, zb)
			var cc: Color = col_fn.call((xa + xb) * 0.5, (za + zb) * 0.5)
			var un := ((pd - pa).cross(pb - pa) + (pa - pb).cross(pc - pb) * 0.0).normalized()
			if un.y < 0.2:
				un = Vector3.UP
			quad(pa, pb, pc, pd, un, cc, cc, cc, cc)


## 把另一个拼装器里的东西按变换 t 并进来（做斜着的车厢 / 倒下的柱子）
func append(o: RefCounted, t: Transform3D) -> void:
	var op: PackedVector3Array = o.get("pos")
	var on: PackedVector3Array = o.get("nrm")
	var oc: PackedColorArray = o.get("col")
	for i in op.size():
		pos.append(t * op[i])
		nrm.append((t.basis * on[i]).normalized())
		col.append(oc[i])


func to_mesh(mat: Material) -> ArrayMesh:
	var am := ArrayMesh.new()
	if pos.is_empty():
		return am
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = col
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.surface_set_material(0, mat)
	return am
