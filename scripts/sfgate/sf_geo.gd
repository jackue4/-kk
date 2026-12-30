extends RefCounted
## SF-01 的小几何拼装器：往一组数组里加盒子 / 八角盒 / 管子，最后出一个 ArrayMesh（顶点色 + UV + UV2）。
## 正面朝向自动定（Godot 顺时针为正面：按给的法线把三角形绕序摆对）。
## UV：墙面 = (沿墙米数, 高度米)；UV2.x = 面的种类（楼的着色器用：0 墙 1 屋顶 2 素面），UV2.y 备用。
## 故意不写 class_name：用 preload 引用。

var pos := PackedVector3Array()
var nrm := PackedVector3Array()
var col := PackedColorArray()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var idx := PackedInt32Array()
var kind := 2.0                  # 之后加的面记成哪一种（UV2.x）
var ky := 0.0                    # UV2.y（楼：墙高，窗只开到这么高）
var bld := 0                     # DK 楼号（2026-12-14 DK-02）：UV2.x = 种类 + 4 × 楼号；不是楼的留 0
var y_org := 0.0                 # 墙面 UV 的 v = 世界 y − y_org（楼：从楼脚算）


func count() -> int:
	return pos.size()


## 四边形 p0 p1 p2 p3（绕一圈），n = 朝外法线；u / v：四个角的 UV（不给按米自动算）
func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, c: Color, uvs := PackedVector2Array()) -> void:
	var b := pos.size()
	pos.append_array([p0, p1, p2, p3])
	for i in 4:
		nrm.append(n)
		col.append(c)
		uv2.append(Vector2(kind + 4.0 * float(bld), ky))
	if uvs.size() == 4:
		uv.append_array(uvs)
	else:
		# 墙：u = 沿底边的米数，v = 高度（世界 y）；屋顶 / 地：u, v = 世界 x, z
		if absf(n.y) > 0.7:
			uv.append_array([Vector2(p0.x, p0.z), Vector2(p1.x, p1.z), Vector2(p2.x, p2.z), Vector2(p3.x, p3.z)])
		else:
			var e := (p1 - p0)
			e.y = 0.0
			var dir := e.normalized() if e.length() > 0.0001 else Vector3.RIGHT
			var o := p0
			uv.append_array([Vector2((p0 - o).dot(dir), p0.y - y_org), Vector2((p1 - o).dot(dir), p1.y - y_org), Vector2((p2 - o).dot(dir), p2.y - y_org), Vector2((p3 - o).dot(dir), p3.y - y_org)])
	var cr := (p1 - p0).cross(p2 - p0)
	if cr.dot(n) > 0.0:
		idx.append_array([b, b + 2, b + 1, b, b + 3, b + 2])
	else:
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])


func tri(p0: Vector3, p1: Vector3, p2: Vector3, n: Vector3, c: Color) -> void:
	var b := pos.size()
	pos.append_array([p0, p1, p2])
	for i in 3:
		nrm.append(n)
		col.append(c)
		uv2.append(Vector2(kind + 4.0 * float(bld), ky))
	uv.append_array([Vector2(p0.x, p0.z), Vector2(p1.x, p1.z), Vector2(p2.x, p2.z)])
	var cr := (p1 - p0).cross(p2 - p0)
	if cr.dot(n) > 0.0:
		idx.append_array([b, b + 2, b + 1])
	else:
		idx.append_array([b, b + 1, b + 2])


## 八个角的盒子：底面四角 b0..b3、顶面四角 t0..t3（同一顺序绕一圈）。skip_bottom：不画底面
func hexa(b: Array, t: Array, c: Color, skip_bottom := false, top_c := Color(-1, 0, 0)) -> void:
	var tc := c if top_c.r < 0.0 else top_c
	var cen := Vector3.ZERO
	for p: Vector3 in b + t:
		cen += p
	cen /= 8.0
	for i in 4:
		var j := (i + 1) % 4
		var p0: Vector3 = b[i]
		var p1: Vector3 = b[j]
		var p2: Vector3 = t[j]
		var p3: Vector3 = t[i]
		var n := (p1 - p0).cross(p3 - p0).normalized()
		if n.dot((p0 + p1 + p2 + p3) * 0.25 - cen) < 0.0:
			n = -n
		quad(p0, p1, p2, p3, n, c)
	var nt := ((t[1] as Vector3) - (t[0] as Vector3)).cross((t[3] as Vector3) - (t[0] as Vector3)).normalized()
	if nt.y < 0.0:
		nt = -nt
	var k0 := kind
	kind = 1.0 if kind == 0.0 else kind
	quad(t[0], t[1], t[2], t[3], nt, tc)
	kind = k0
	if not skip_bottom:
		quad(b[0], b[1], b[2], b[3], -nt, c)


## 朝向盒子：中心 c、三条半轴 ax（局部 x）ay（局部 y）az（局部 z），各自带长度
func obox(c: Vector3, ax: Vector3, ay: Vector3, az: Vector3, col_: Color, skip_bottom := false, top_c := Color(-1, 0, 0)) -> void:
	var b := [c - ax - ay - az, c + ax - ay - az, c + ax - ay + az, c - ax - ay + az]
	var t := [c - ax + ay - az, c + ax + ay - az, c + ax + ay + az, c - ax + ay + az]
	hexa(b, t, col_, skip_bottom, top_c)


## 轴对齐的竖直盒子（y0 → y1），水平朝向 dir（单位 xz），半宽 hx（沿 dir）、hz（横向）
func vbox(cx: float, cz: float, dir: Vector2, hx: float, hz: float, y0: float, y1: float, c: Color, skip_bottom := true) -> void:
	var ax := Vector3(dir.x, 0, dir.y) * hx
	var az := Vector3(-dir.y, 0, dir.x) * hz
	var cy := (y0 + y1) * 0.5
	obox(Vector3(cx, cy, cz), ax, Vector3(0, (y1 - y0) * 0.5, 0), az, c, skip_bottom)


## 两点之间的方条（截面 w × w），up 用来定截面朝向
func beam(a: Vector3, b: Vector3, w: float, c: Color, h := -1.0) -> void:
	var d := b - a
	var ln := d.length()
	if ln < 0.001:
		return
	var f := d / ln
	var up := Vector3.UP if absf(f.y) < 0.95 else Vector3.RIGHT
	var s := f.cross(up).normalized()
	var u := s.cross(f).normalized()
	var hh := (w if h < 0.0 else h) * 0.5
	obox((a + b) * 0.5, f * ln * 0.5, u * hh, s * w * 0.5, c, false)


## 管子：沿点列，sides 边，半径 r（缆索）
func tube(pts: PackedVector3Array, r: float, sides: int, c: Color) -> void:
	if pts.size() < 2:
		return
	var b0 := pos.size()
	for i in pts.size():
		var f: Vector3
		if i == 0:
			f = pts[1] - pts[0]
		elif i == pts.size() - 1:
			f = pts[i] - pts[i - 1]
		else:
			f = pts[i + 1] - pts[i - 1]
		f = f.normalized()
		var up := Vector3.UP if absf(f.y) < 0.95 else Vector3.RIGHT
		var s := f.cross(up).normalized()
		var u := s.cross(f).normalized()
		for k in sides:
			var a := TAU * float(k) / float(sides)
			var n := s * cos(a) + u * sin(a)
			pos.append(pts[i] + n * r)
			nrm.append(n)
			col.append(c)
			uv.append(Vector2(float(k), float(i)))
			uv2.append(Vector2(kind + 4.0 * float(bld), ky))
	for i in pts.size() - 1:
		for k in sides:
			var k1 := (k + 1) % sides
			var a := b0 + i * sides + k
			var b := b0 + i * sides + k1
			var cc := b0 + (i + 1) * sides + k
			var d := b0 + (i + 1) * sides + k1
			# 法线朝外、顺时针为正面
			var cr := (pos[b] - pos[a]).cross(pos[cc] - pos[a])
			if cr.dot(nrm[a]) > 0.0:
				idx.append_array([a, cc, b, b, cc, d])
			else:
				idx.append_array([a, b, cc, b, d, cc])


# 桥体平涂不采样第一套 UV。静态桥没有道具号，舍去恒零的 UV2.y，避免压缩时零跨度量化。
func mesh(flat_only := false, compress := false, static_bridge := false) -> ArrayMesh:
	var m := ArrayMesh.new()
	if pos.is_empty():
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = col
	if not flat_only:
		arr[Mesh.ARRAY_TEX_UV] = uv
	if not static_bridge:
		arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if compress else 0)
	return m
