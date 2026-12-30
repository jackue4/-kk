extends RefCounted
## 涩谷分区的网格拼装器（CE-01 第二版）：每个面带「贴图层 + 米制 UV + 上下两端的染色」，索引网格。着色器 shaders/city_ext/ce_surf.gdshader。
## 绕序按给定的朝外法线自己定，调用方不用管。颜色 a < 1 = 自发光份额（倍数在材质的 glow 上）。故意不写 class_name。

const PAVER := 0.0
const HERRING := 1.0
const ASPHALT := 2.0
const TILE_W := 3.0
const BRICK := 4.0
const CONCRETE := 5.0
const WOOD := 6.0
const KAWARA := 7.0
const GRAVEL := 8.0
const GRASS := 9.0
const STONE := 10.0
const STUCCO := 11.0
const WIN_HOME := 12.0
const WIN_OFFICE := 13.0
const SHOP := 14.0
const SHUTTER := 15.0
const METAL := 16.0
const CAFE := 17.0
const MOSAIC := 18.0
const SHOJI := 19.0
const FLAT := -1.0
const SIGN := 100.0
## 每层一张图铺几米（窗 / 门那几层按 0~1 贴，不看这里）
const SPAN: Array[float] = [4.0, 2.0, 4.0, 3.0, 2.0, 4.0, 2.0, 2.0, 4.0, 4.0, 3.0, 4.0, 1.0, 1.0, 1.0, 1.0, 2.0, 1.0, 2.0, 1.0]

var pos := PackedVector3Array()
var nrm := PackedVector3Array()
var col := PackedColorArray()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var idx := PackedInt32Array()
var lamps := PackedVector3Array()      # 路灯的灯头（夜里地上那团光照着它摆，city/city_lamps.gd）


static func dim(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k, c.a)


static func em(c: Color, e: float) -> Color:
	return Color(c.r, c.g, c.b, 1.0 - e)


## 四边形 a b（下边）c d（上边，绕一圈）；ta..td = UV
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, layer: float, ta: Vector2, tb: Vector2, tc: Vector2, td: Vector2, lo: Color, hi: Color, detail := 0.0) -> void:
	var k := pos.size()
	pos.append(a); pos.append(b); pos.append(c); pos.append(d)
	nrm.append(n); nrm.append(n); nrm.append(n); nrm.append(n)
	uv.append(ta); uv.append(tb); uv.append(tc); uv.append(td)
	var l := Vector2(layer, detail)
	uv2.append(l); uv2.append(l); uv2.append(l); uv2.append(l)
	col.append(lo); col.append(lo); col.append(hi); col.append(hi)
	if (c - a).cross(d - b).dot(n) > 0.0:
		idx.append(k); idx.append(k + 2); idx.append(k + 1); idx.append(k); idx.append(k + 3); idx.append(k + 2)
	else:
		idx.append(k); idx.append(k + 1); idx.append(k + 2); idx.append(k); idx.append(k + 2); idx.append(k + 3)


## 每个店面只在搭建时采样三次。墙基贴坡，门头横平，保留店铺顶上原有的墙。
## CE 地表在采样值上方 6 厘米。台阶底口压入铺面几厘米，避免细缝。
func fit_storefront(first: int, origin: Vector3, u: Vector3, n: Vector3, w: float, sample: Callable) -> void:
	var p := origin + .37 * n
	var q := p + w * u
	var mid := (p + q) * .5
	# 两头往里取 0.6 米再顺坡推回去：正好压在挡土墙那条线上取，会取到坡外低十几米的街面，店面被拉成斜的（SCN-11）
	var inn := .6 * u
	var center := float(sample.call(mid.x,mid.z)) + .023 - origin.y
	var left := float(sample.call(p.x+inn.x,p.z+inn.z)) + .023 - origin.y
	var right := float(sample.call(q.x-inn.x,q.z-inn.z)) + .023 - origin.y
	var ext := .6 / (w * .5 - .6)
	left += (left - center) * ext
	right += (right - center) * ext
	var head := clampf(maxf(center, maxf(left,right)) * .87, -1.82, .086)
	if maxf(absf(left),maxf(absf(right),absf(center))) < .042:
		return
	for index in range(first,pos.size()):
		var point := pos[index]
		var local := point - origin
		if local.y < .6:
			var t := clampf(local.dot(u) / w, .0, 1.)
			var ground := lerpf(left,right,t)
			ground += (center - (left+right)*.5) * (1. - absf(2.*t-1.))
			point.y += ground
		else:
			point.y += head
		pos[index] = point


## 立面矩形：o = 从外面看的左下角，u = 从外面看的右方向，宽 w 高 h，法线 n；米制 UV（按世界位置对齐，砖缝连得上）
func face(o: Vector3, u: Vector3, w: float, h: float, n: Vector3, layer: float, lo: Color, hi := Color(0, 0, 0, -1)) -> void:
	var s := 1.0 / SPAN[int(layer)] if layer >= 0.0 else 1.0
	var u0 := o.dot(u) * s
	var v0 := -o.y * s
	var up := Vector3(0, h, 0)
	quad(o, o + u * w, o + u * w + up, o + up, n, layer, Vector2(u0, v0), Vector2(u0 + w * s, v0), Vector2(u0 + w * s, v0 - h * s), Vector2(u0, v0 - h * s), lo, lo if hi.a < 0.0 else hi)


## 贴一整张图的矩形（窗 / 橱窗 / 卷帘）：rep = 横向重复几张
func pane(o: Vector3, u: Vector3, w: float, h: float, n: Vector3, layer: float, c: Color, rep := 1.0, detail := 0.0) -> void:
	if layer == WIN_HOME or layer == WIN_OFFICE:
		# 整扇窗共用房间号，在斜角也不会从中间突然换窗帘。
		detail = float(posmod(roundi(o.x * 7.493 + o.y * 4.612 + o.z * 3.699), 16))
	var up := Vector3(0, h, 0)
	quad(o, o + u * w, o + u * w + up, o + up, n, layer, Vector2(0, 1), Vector2(rep, 1), Vector2(rep, 0), Vector2(0, 0), c, c, detail)


## 招牌：kind 0 竖（0~31，1:4）/ 1 横（0~15，4:1）/ 2 方海报（0~15）
func sign_(o: Vector3, u: Vector3, w: float, h: float, n: Vector3, kind: int, i: int, c: Color) -> void:
	var r: Rect2
	match kind:
		0: r = Rect2(float(i % 16) / 16.0, float((i / 16) % 2) * 0.25, 1.0 / 16.0, 0.25)
		1: r = Rect2(float(i % 4) * 0.25, 0.5 + float((i / 4) % 4) / 16.0, 0.25, 1.0 / 16.0)
		_: r = Rect2(float(i % 8) / 8.0, 0.75 + float((i / 8) % 2) / 8.0, 0.125, 0.125)
	r = r.grow(-0.0012)
	var up := Vector3(0, h, 0)
	quad(o, o + u * w, o + u * w + up, o + up, n, SIGN, Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y), r.position, c, c)


## 箱子：p = 底面中心，size = 宽 x 高 y 深 z，yaw 绕 Y；layer 侧面，top_layer 顶面（默认同侧面）
func box(p: Vector3, size: Vector3, yaw: float, layer: float, lo: Color, hi := Color(0, 0, 0, -1), top_layer := -2.0, top_col := Color(0, 0, 0, -1), bottom := false) -> void:
	var b := Basis(Vector3.UP, yaw) if yaw != 0.0 else Basis.IDENTITY
	var ex := b.x * size.x * 0.5
	var ez := b.z * size.z * 0.5
	var h2: Color = lo if hi.a < 0.0 else hi
	face(p - ex + ez, b.x, size.x, size.y, b.z, layer, lo, h2)
	face(p + ex - ez, -b.x, size.x, size.y, -b.z, layer, lo, h2)
	face(p + ex + ez, -b.z, size.z, size.y, b.x, layer, lo, h2)
	face(p - ex - ez, b.z, size.z, size.y, -b.x, layer, lo, h2)
	var tl: float = layer if top_layer < -1.5 else top_layer
	var s := 1.0 / SPAN[int(tl)] if tl >= 0.0 else 1.0
	var tc: Color = h2 if top_col.a < 0.0 else top_col
	var up := Vector3(0, size.y, 0)
	_flat_quad(p - ex - ez + up, p + ex - ez + up, p + ex + ez + up, p - ex + ez + up, Vector3.UP, tl, s, tc)
	if bottom:
		_flat_quad(p - ex - ez, p + ex - ez, p + ex + ez, p - ex + ez, Vector3.DOWN, layer, 1.0 / SPAN[int(layer)] if layer >= 0.0 else 1.0, lo)


func _flat_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, layer: float, s: float, co: Color) -> void:
	quad(a, b, c, d, n, layer, Vector2(a.x, a.z) * s, Vector2(b.x, b.z) * s, Vector2(c.x, c.z) * s, Vector2(d.x, d.z) * s, co, co)


## 任意朝向的平面四边形（屋面 / 雨棚）：UV 沿 ab 和 ad 两条边按米铺
func slab(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, layer: float, lo: Color, hi := Color(0, 0, 0, -1)) -> void:
	var s := 1.0 / SPAN[int(layer)] if layer >= 0.0 else 1.0
	var u := (b - a).normalized()
	var v := (d - a) - u * (d - a).dot(u)
	v = v.normalized() if v.length() > 0.001 else (c - b).normalized()
	quad(a, b, c, d, n, layer, Vector2.ZERO, Vector2((b - a).dot(u), -(b - a).dot(v)) * s, Vector2((c - a).dot(u), -(c - a).dot(v)) * s, Vector2((d - a).dot(u), -(d - a).dot(v)) * s, lo, lo if hi.a < 0.0 else hi)


func beam(a: Vector3, b: Vector3, w: float, t: float, layer: float, c: Color, c2 := Color(0, 0, 0, -1)) -> void:
	var d := b - a
	if d.length() < 0.001:
		return
	var f := d.normalized()
	var s := f.cross(Vector3.UP)
	s = f.cross(Vector3.RIGHT).normalized() if s.length() < 0.01 else s.normalized()
	var u := s.cross(f).normalized()
	var cb: Color = c if c2.a < 0.0 else c2
	var hw := s * w * 0.5
	var ht := u * t * 0.5
	var ra: Array[Vector3] = [a - hw - ht, a + hw - ht, a + hw + ht, a - hw + ht]
	var ns: Array[Vector3] = [-u, s, u, -s]
	for i in 4:
		var j := (i + 1) % 4
		slab(ra[i], ra[j], ra[j] + d, ra[i] + d, ns[i], layer, c, cb)
	slab(ra[0], ra[1], ra[2], ra[3], -f, layer, c)
	slab(ra[0] + d, ra[1] + d, ra[2] + d, ra[3] + d, f, layer, cb)


## 棱柱 / 圆台。smooth = 法线按圆算（圆柱看着是圆的）
func prism(p: Vector3, sides: int, r0: float, r1: float, h: float, layer: float, lo: Color, hi := Color(0, 0, 0, -1), cap := true, smooth := false) -> void:
	var s := 1.0 / SPAN[int(layer)] if layer >= 0.0 else 1.0
	var h2: Color = lo if hi.a < 0.0 else hi
	var up := Vector3(0, h, 0)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var sl := Vector3(0, (r0 - r1) / maxf(h, 0.001), 0)
		var n := ((d0 + d1) * 0.5).normalized()
		var rr := maxf(r0, r1)
		var k := pos.size()
		quad(p + d0 * r0, p + d1 * r0, p + d1 * r1 + up, p + d0 * r1 + up, (n + sl).normalized(), layer, Vector2(a0 * rr, 0) * s, Vector2(a1 * rr, 0) * s, Vector2(a1 * rr, -h) * s, Vector2(a0 * rr, -h) * s, lo, h2)
		if smooth:
			nrm[k] = (d0 + sl).normalized(); nrm[k + 1] = (d1 + sl).normalized(); nrm[k + 2] = nrm[k + 1]; nrm[k + 3] = nrm[k]
		if cap and r1 > 0.001:
			_flat_quad(p + up, p + d0 * r1 + up, p + d1 * r1 + up, p + up, Vector3.UP, layer, s, h2)


## 椭球（经纬网），法线平滑；颜色按高度 lo → hi；bump = 表面起伏（树冠的团块感）
func blob(c: Vector3, r: Vector3, lo: Color, hi: Color, seg := 8, rings := 5, bump := 0.0, layer := FLAT) -> void:
	var k := pos.size()
	for j in rings + 1:
		var ph := PI * float(j) / float(rings)
		for i in seg + 1:
			var th := TAU * float(i % seg) / float(seg)
			var d := Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th))
			var q := 1.0 + bump * sin(float(i % seg) * 2.4 + c.x * 3.1 + float(j) * 1.9)
			pos.append(c + d * r * q)
			nrm.append((d / r).normalized())
			col.append(lo.lerp(hi, clampf(d.y * 0.6 + 0.5, 0.0, 1.0)))
			uv.append(Vector2(float(i) / float(seg), float(j) / float(rings)))
			uv2.append(Vector2(layer, 0.0))
	for j in rings:
		for i in seg:
			var a := k + j * (seg + 1) + i
			var b := a + seg + 1
			idx.append(a); idx.append(b); idx.append(a + 1)
			idx.append(a + 1); idx.append(b); idx.append(b + 1)


## 贴地铺面：矩形按 step 切格、跟地形；fn(x, z) -> [层, 颜色]（空数组 = 这格不铺）；inset = 边上的高度往里取这么多米（边外是另一个高度时用）
func ground(r: Rect2, step: float, lift: float, h_fn: Callable, fn: Callable, inset := 0.0) -> void:
	var nx := maxi(1, roundi(r.size.x / step))
	var nz := maxi(1, roundi(r.size.y / step))
	var sx := r.size.x / float(nx)
	var sz := r.size.y / float(nz)
	var hs := PackedFloat32Array()
	hs.resize((nx + 1) * (nz + 1))
	for j in nz + 1:
		for i in nx + 1:
			hs[i + j * (nx + 1)] = float(h_fn.call(clampf(r.position.x + float(i) * sx, r.position.x + inset, r.end.x - inset), clampf(r.position.y + float(j) * sz, r.position.y + inset, r.end.y - inset))) + lift
	# 四邻高差不到 3 厘米的点收到 2 厘米一档：下面并成长条时整条严丝合缝。原来差 2 厘米以内就并，长条和邻行之间漏出一排白缝（SCN-11）
	var raw := hs.duplicate()
	var row := nx + 1
	for q in raw.size():
		var i := q % row
		var y := raw[q]
		if (i == 0 or absf(raw[q - 1] - y) < 0.03) and (i == nx or absf(raw[q + 1] - y) < 0.03) and (q < row or absf(raw[q - row] - y) < 0.03) and (q + row >= raw.size() or absf(raw[q + row] - y) < 0.03):
			hs[q] = snappedf(y, 0.02)
	# 同一行里「铺的一样、都是平的」相邻几格并成一条（平地上省掉九成面）
	for j in nz:
		var i := 0
		var z := r.position.y + float(j) * sz
		while i < nx:
			var x := r.position.x + float(i) * sx
			var e: Array = fn.call(x + sx * 0.5, z + sz * 0.5)
			var q := i + j * (nx + 1)
			var i1 := i + 1
			if e.is_empty():
				i = i1
				continue
			var ya := hs[q]
			if absf(hs[q + 1] - ya) < 0.001 and absf(hs[q + nx + 1] - ya) < 0.001 and absf(hs[q + nx + 2] - ya) < 0.001:
				while i1 < nx and absf(hs[j * (nx + 1) + i1 + 1] - ya) < 0.001 and absf(hs[(j + 1) * (nx + 1) + i1 + 1] - ya) < 0.001:
					var e2: Array = fn.call(r.position.x + (float(i1) + 0.5) * sx, z + sz * 0.5)
					if e2 != e:
						break
					i1 += 1
			var w := sx * float(i1 - i)
			var a := Vector3(x, ya, z)
			var b := Vector3(x + w, hs[q + i1 - i], z)
			var c := Vector3(x + w, hs[q + nx + 1 + i1 - i], z + sz)
			var d := Vector3(x, hs[q + nx + 1], z + sz)
			var n := (c - a).cross(b - d).normalized()
			n = n if n.y > 0.0 else -n
			var sp: float = 1.0 / SPAN[int(e[0])] if float(e[0]) >= 0.0 else 1.0
			# 不平的格子挑贴地的那条对角线切（坡和坡的折线正好沿对角走时，切反了差半米，SCN-11）
			if i1 == i + 1 and absf(a.y + c.y - b.y - d.y) > 0.06:
				var ym := float(h_fn.call(x + w * 0.5, z + sz * 0.5)) + lift
				if absf((b.y + d.y) * 0.5 - ym) < absf((a.y + c.y) * 0.5 - ym):
					_flat_quad(b, c, d, a, n, e[0], sp, e[1])
					i = i1
					continue
			_flat_quad(a, b, c, d, n, e[0], sp, e[1])
			i = i1


## 贴地的一块矩形（地上的线 / 图案 / 补铺），按 4 米一段跟地形
func decal(r: Rect2, lift: float, h_fn: Callable, layer: float, c: Color, step := 4.0) -> void:
	ground(r, step, lift, h_fn, func(_x: float, _z: float) -> Array: return [layer, c])


## h_fn 有效 = 每个角各自贴地形，c.y 当离地高（坡上平放会一边埋、一边悬）
func ring(c: Vector3, r0: float, r1: float, layer: float, co: Color, seg := 40, a_from := 0.0, a_to := TAU, h_fn := Callable()) -> void:
	for i in seg:
		var a0 := lerpf(a_from, a_to, float(i) / float(seg))
		var a1 := lerpf(a_from, a_to, float(i + 1) / float(seg))
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var q: Array[Vector3] = [c + d0 * r0, c + d0 * r1, c + d1 * r1, c + d1 * r0]
		if h_fn.is_valid():
			for k in 4:
				q[k].y += float(h_fn.call(q[k].x, q[k].z))
		_flat_quad(q[0], q[1], q[2], q[3], Vector3.UP, layer, 1.0 / SPAN[int(layer)] if layer >= 0.0 else 1.0, co)


func append(o: RefCounted, t: Transform3D) -> void:
	var k := pos.size()
	var nb := t.basis.inverse().transposed()
	for v: Vector3 in o.get("pos") as PackedVector3Array:
		pos.append(t * v)
	for v: Vector3 in o.get("nrm") as PackedVector3Array:
		nrm.append((nb * v).normalized())
	col.append_array(o.get("col"))
	uv.append_array(o.get("uv"))
	uv2.append_array(o.get("uv2"))
	for i: int in o.get("idx") as PackedInt32Array:
		idx.append(k + i)


func to_mesh(mat: Material,lods: Dictionary = {}) -> ArrayMesh:
	var am := ArrayMesh.new()
	if pos.is_empty():
		return am
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr,[],lods)
	am.surface_set_material(0, mat)
	return am
