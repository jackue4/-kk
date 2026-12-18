extends SceneTree
## MC-01 地面分片（bake_machi.py 调）：把一块地按 4 米格子切开，每格里按优先级分给各个区域（外轮廓 + 洞），剩下的给 rest，逐片三角化。
## 输入 / 输出都是 JSON：{size, x0, z0, nx, nz, clip:[环…], regions:[[名, 编号, [环…]]…]} → [[名, 编号, [x,z,…], [索引…]]…]

var _regs: Array = []
var _out: Array = []


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	for r: Array in d["regions"]:
		_regs.append([r[0], r[1], _rings(r[2])])
	var clip := _rings(d["clip"])
	var s := float(d["size"])
	for j in int(d["nz"]):
		for i in int(d["nx"]):
			var x := float(d["x0"]) + float(i) * s
			var z := float(d["z0"]) + float(j) * s
			_cell(PackedVector2Array([Vector2(x, z), Vector2(x + s, z), Vector2(x + s, z + s), Vector2(x, z + s)]), clip, 0)
	FileAccess.open(a[1], FileAccess.WRITE).store_string(JSON.stringify(_out))
	print("[poly] 片 ", _out.size())
	quit()


func _rings(src: Array) -> Array:
	var outer: Array = []
	var holes: Array = []
	for q: Array in src:
		var p := PackedVector2Array()
		for k in range(0, q.size(), 2):
			p.append(Vector2(float(q[k]), float(q[k + 1])))
		if p.size() < 3:
			continue
		var b := Rect2(p[0], Vector2.ZERO)
		for v in p:
			b = b.expand(v)
		if Geometry2D.is_polygon_clockwise(p):
			p.reverse()
			holes.append([p, b])
		else:
			outer.append([p, b])
	return [outer, holes]


func _box(p: PackedVector2Array) -> Rect2:
	var b := Rect2(p[0], Vector2.ZERO)
	for v in p:
		b = b.expand(v)
	return b


func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		s += p[i].x * q.y - q.x * p[i].y
	return absf(s) * 0.5


## 返回 [里面的片, 外面的片]；出现洞 = null（上层把格子劈开重来）
func _cut(pieces: Array, rings: Array) -> Variant:
	var inside: Array = []
	var rest: Array = pieces
	for o: Array in rings[0]:
		var nr: Array = []
		for p: PackedVector2Array in rest:
			if not _box(p).intersects(o[1]):
				nr.append(p)
				continue
			var ins := Geometry2D.intersect_polygons(p, o[0])
			var out := Geometry2D.clip_polygons(p, o[0])
			for q in ins + out:
				if Geometry2D.is_polygon_clockwise(q):
					return null
			nr.append_array(out)
			var part: Array = ins
			for h: Array in rings[1]:
				var np: Array = []
				for q: PackedVector2Array in part:
					if not _box(q).intersects(h[1]):
						np.append(q)
						continue
					var k := Geometry2D.clip_polygons(q, h[0])
					var back := Geometry2D.intersect_polygons(q, h[0])
					for w in k + back:
						if Geometry2D.is_polygon_clockwise(w):
							return null
					np.append_array(k)
					nr.append_array(back)
				part = np
			inside.append_array(part)
		rest = nr
	return [inside, rest]


func _cell(c: PackedVector2Array, clip: Array, depth: int) -> void:
	var got: Array = []
	var r: Variant = _cut([c], clip)
	if r != null:
		var rest: Array = r[0]
		var bad := false
		for g: Array in _regs:
			if rest.is_empty():
				break
			var k: Variant = _cut(rest, g[2])
			if k == null:
				bad = true
				break
			for p: PackedVector2Array in k[0]:
				got.append([g[0], g[1], p])
			rest = k[1]
		if not bad:
			for p: PackedVector2Array in rest:
				got.append(["rest", -1, p])
			for g: Array in got:
				var p: PackedVector2Array = g[2]
				if p.size() < 3 or _area(p) < 0.0004:
					continue
				var t := Geometry2D.triangulate_polygon(p)
				if t.is_empty():
					if _area(p) > 0.02:
						print("[poly] 三角化失败 ", g[0], " 面积 ", _area(p))
					continue
				var f: Array = []
				for v in p:
					f.append(v.x)
					f.append(v.y)
				_out.append([g[0], g[1], f, Array(t)])
			return
	if depth > 7:
		print("[poly] 劈不开 ", c[0])
		return
	var m := (c[0] + c[2]) * 0.5
	if depth % 2 == 0:
		m.x += 0.0137
		_cell(PackedVector2Array([c[0], Vector2(m.x, c[0].y), Vector2(m.x, c[2].y), c[3]]), clip, depth + 1)
		_cell(PackedVector2Array([Vector2(m.x, c[0].y), c[1], c[2], Vector2(m.x, c[2].y)]), clip, depth + 1)
	else:
		m.y += 0.0137
		_cell(PackedVector2Array([c[0], c[1], Vector2(c[1].x, m.y), Vector2(c[0].x, m.y)]), clip, depth + 1)
		_cell(PackedVector2Array([Vector2(c[0].x, m.y), Vector2(c[1].x, m.y), c[2], c[3]]), clip, depth + 1)
