extends Node3D
## SF-BOSS 塌桥：断桥前后一百五十米的桥面切成一块块（约 8.5 × 8 米、边是犬牙交错的），打的时候能一块块裂开、整块带着车掉进海里，
## 也能从海里浮上来停在半空当落脚点；打完一次性复原。不改 scripts/sfgate/ 的任何文件：
##   · 原来的桥面 / 桁架 / 车和杂物网格不动，只把 material_override 换成「认塌了哪些块」的同款材质（片元按世界坐标查块号，塌了的丢掉），
##     打完换回去；车、路障这些整件（dk_break 的道具号）跟着它脚下那块一起掉：同一张网格再画一份，只留那几件，挂在掉下去的板子上；
##   · 露出来的断口（混凝土断面 / 钢筋 / 断掉的桁架）每块一张，旁边那块塌了才显示；
##   · 碰撞：开打时把这一段的桥面大盒子作废，换成每块自己的一组小盒子；塌一块作废一块；复原 = 盒子数组照开打前的抄回去；
##   · 桥上的烟火（一个 MultiMesh）开打时吹灭，复原时点回来。
## 掉下去 / 裂开只看 cells[i].st：0 好的 · 1 在裂 · 2 在掉 · 3 没了 · 4 浮在半空。
## 故意不写 class_name：const Deck := preload("res://scripts/sf_boss/se_deck.gd")。

const SfGeo := preload("res://scripts/sfgate/sf_geo.gd")
const SfBridge := preload("res://scripts/sfgate/sf_bridge.gd")
const CityCel := preload("res://scripts/city/city_cel.gd")
const Combat := preload("res://scripts/combat.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Fx := preload("res://scripts/sf_boss/se_fx.gd")
const SH_CRACK := preload("res://shaders/sf_boss/sf_crack.gdshader")

enum { UP, CRACK, FALL, GONE, FLOAT }
const S_LO := 1306.0              # 可塌的范围（沿桥米数，取最近的桥面折点）
const S_HI := 1466.0
const CELL_S := 8.5
const NU := 5                     # 横着几块（每块 8 米）
const PX := 8.0                   # 块号贴图：每米几个像素
const SLAB := 0.9                 # 板厚
const ROAD := Color(0.459, 0.467, 0.49)
const WALK := Color(0.76, 0.75, 0.725)
const CONC := Color(0.66, 0.64, 0.62)
const CONC_D := Color(0.46, 0.45, 0.46)
const STEEL := Color(0.20, 0.17, 0.19)
const GRAV := 17.0

var level: Node = null
var mobile := false
var ready_ok := false             # 这一关有桥、能塌
var armed := false                # 正在打（材质 / 碰撞已经换成能塌的）
var cells: Array = []             # 每块一个 Dictionary
var s0 := 0.0
var s1 := 0.0
var ns := 0
var fallen := 0                   # 塌了几块
var total := 0                    # 一开始有几块
var build_ms := 0.0

var bridge: Node3D
# 桥轴线只在建桥时写入。保留原只读数组，开战登记斜条时不必每个高度都跨对象生成方向、标识和临时数组。
var _axis_s: PackedFloat32Array
var _axis_rows: Array
var wr: Node
var data: Object
var brk: Node
var org := Vector3.ZERO           # (s0, u 0) 的桥面点
var dir := Vector3.RIGHT          # 往南
var rgt := Vector3.BACK           # 往西（+u）
var ang := 0.0
var hw := 20.0
var rw := 16.0
var td := 7.6
var _built := -1
var _edges := {}
var _mat: ShaderMaterial          # 板子 / 断口（平涂，同桥）
var _map: ImageTexture
var _st_img: Image
var _st_tex: ImageTexture
var _swap: Array = []             # [MeshInstance3D, 原材质, 换上的材质, 是不是布景网格]
var _snap := {}
var _cut_mats: Array = []         # 认「镜头前剖开」的材质
var _smoke_xf: Array = []
var _fx_n: Node3D
var _end_rims: Array = []
var _only := {}
var _t := 0.0
var _splash_t := -9.0


func setup(lv: Node, mob: bool) -> void:
	level = lv
	mobile = mob
	bridge = lv.get("bridge")
	data = lv.get("data")
	brk = lv.get("brk")
	if bridge == null or data == null:
		return
	wr = bridge.get("wreck")
	hw = float(bridge.get("deck_w")) * 0.5
	rw = float(bridge.call("road_hw"))
	td = float((bridge.get("br") as Dictionary)["truss_d"])
	var ds: PackedFloat32Array = bridge.get("deck_s")
	_axis_s = ds
	_axis_rows = bridge.get("deck")
	s0 = _near(ds, S_LO)
	s1 = _near(ds, S_HI)
	org = _c(s0)
	var d := _c(s1) - org
	d.y = 0.0
	dir = d.normalized()
	rgt = Vector3(-dir.z, 0.0, dir.x)
	ang = atan2(dir.z, dir.x)
	if absf((_c((s0 + s1) * 0.5) - org).dot(rgt)) > 0.6:
		push_warning("[se-deck] 这一段桥不直，塌桥关掉")
		return
	ns = int(roundf((s1 - s0) / CELL_S))
	_mat = _cut_mat(CityCel.flat(Color.WHITE, {"vcol": true}))
	_built = 0
	ready_ok = true
	_fx_n = Node3D.new()
	_fx_n.name = "Cells"
	add_child(_fx_n)


static func _near(ds: PackedFloat32Array, v: float) -> float:
	var best := ds[0]
	for x: float in ds:
		if absf(x - v) < absf(best - v):
			best = x
	return best


# ====================================================================
# 坐标
# ====================================================================

func _c(s: float) -> Vector3:
	return (bridge.call("at_s", s) as Array)[0]


func deck_y(s: float) -> float:
	# 同 sf_bridge.at_s 的夹取、二分和向量插值，保留浮点舍入次序，避免承重盒边界与服务端不一致。
	s = clampf(s, 0.0, _axis_s[-1])
	var i := clampi(_axis_s.bsearch(s), 1, _axis_s.size() - 1)
	var a: Vector3 = _axis_rows[i - 1][0]
	var b: Vector3 = _axis_rows[i][0]
	return a.lerp(b, (s - _axis_s[i - 1]) / maxf(_axis_s[i] - _axis_s[i - 1], 0.001)).y


## (沿桥米数 s, 横向 u) → 桥面上的点
func at(s: float, u: float, dy := 0.0) -> Vector3:
	return Vector3(org.x, 0.0, org.z) + dir * (s - s0) + rgt * u + Vector3.UP * (deck_y(s) + (0.25 if absf(u) > rw else 0.0) + dy)


func su(p: Vector3) -> Vector2:
	var q := p - org
	return Vector2(s0 + q.x * dir.x + q.z * dir.z, q.x * rgt.x + q.z * rgt.z)


## 这一点脚下是哪块（−1 = 不在能塌的范围 / 本来就是洞）
func cell_at(p: Vector3) -> int:
	var q := su(p)
	return cell_su(q.x, q.y)


func cell_su(s: float, u: float) -> int:
	if not ready_ok or s < s0 or s >= s1 or absf(u) >= hw:
		return -1
	var i := clampi(int((s - s0) / (s1 - s0) * float(ns)), 0, ns - 1)
	var j := clampi(int((u + hw) / (hw * 2.0) * float(NU)), 0, NU - 1)
	var q := Vector2(s - s0, u)
	for di: int in [0, -1, 1]:
		for dj: int in [0, -1, 1]:
			var ii := i + di
			var jj := j + dj
			if ii < 0 or jj < 0 or ii >= ns or jj >= NU:
				continue
			var k := ii * NU + jj
			if k < cells.size() and not bool(cells[k]["void"]) and Geometry2D.is_point_in_polygon(q, cells[k]["poly"]):
				return k
	return -1


## (s, u) 为心、r 米以内还好着的块
func cells_in(s: float, u: float, r: float) -> Array[int]:
	var out: Array[int] = []
	for i in cells.size():
		var c: Dictionary = cells[i]
		if bool(c["void"]) or int(c["st"]) != UP:
			continue
		var m: Vector2 = c["mid"]
		if Vector2(m.x + s0 - s, m.y - u).length() < r:
			out.append(i)
	return out


func up_cells() -> Array[int]:
	return cells_in((s0 + s1) * 0.5, 0.0, 1000.0)


## 块心在哪（世界坐标，桥面上）
func cell_pos(id: int) -> Vector3:
	return _home(cells[id]).origin


# ====================================================================
# 搭几何（走近时一帧一块；提前开打只接入静态映射，断口按需显示）
# ====================================================================

# PF-157：开战必须同帧承接权威段伤。头只含格号图、边界、原洞结果和斜条，
# 网格为独立的 gzip 成员，首次需要裂纹、落板或邻接断口时才读对应块。
# 用 _tasks/perf/pf157_early.gd 重烘和逐格核原算法，换版需一起更新头长与摘要。
const SfData := preload("res://scripts/sfgate/sf_data.gd")
const HEADER_SIZE := 50130
const HEADER_SHA := "09a79c14d711e572ecfb2a4c13b85e0d6a534aa1c40229dbfeb079fa12d1cbf3"


static func _matches(bytes: PackedByteArray, digest: String) -> bool:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode() == digest


static func _decode(bytes: PackedByteArray, digest: String) -> Array:
	# 摘要通过后才能信任单个 gzip 成员尾部的原长。按确切大小解码，集中坠落不反复扩容。
	if bytes.size() < 18 or not _matches(bytes, digest):
		return []
	var size := bytes.decode_u32(bytes.size() - 4)
	if size < 1 or size > 1024 * 1024:
		return []
	var raw := bytes.decompress(size, FileAccess.COMPRESSION_GZIP)
	if raw.size() != size:
		return []
	var value: Variant = bytes_to_var(raw)
	return value if value is Array else []


func _read_cells(path: String) -> bool:
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < HEADER_SIZE:
		return false
	var header := file.get_buffer(HEADER_SIZE)
	# 必须在解码前核对版本，整组校验通过前不覆盖任何已预警的格和临时图。
	var table := _decode(header, HEADER_SHA)
	if table.size() != 3:
		return false
	var expected := [1, ns, NU, PX, s0, s1, hw, rw, td, bridge.get("deck"), bridge.get("deck_s"), bridge.get("holes")]
	var pixels: PackedByteArray = table[1]
	var rows: Array = table[2]
	var w := int((s1 - s0) * PX)
	var h := int(hw * 2.0 * PX)
	if table[0] != expected or pixels.size() != w * h or rows.size() != ns * NU:
		return false
	var end := HEADER_SIZE
	for row: Array in rows:
		end += int(row[4])
	if end != file.get_length():
		return false
	var offset := HEADER_SIZE
	for id in rows.size():
		var row: Array = rows[id]
		if id >= _built:
			var c := _register_cell(id / NU, id % NU, row[0], row[1], row[2])
			c["strips"] = row[3]
			if not c["void"]:
				c["block"] = [offset, row[4], row[5]]
		offset += int(row[4])
	# 保留分帧临时图的身份。0 步直接入战才需要新图。
	if _map_pixels == null:
		_map_pixels = Image.create_from_data(w, h, false, Image.FORMAT_R8, pixels)
	else:
		_map_pixels.set_data(w, h, false, Image.FORMAT_R8, pixels)
	return true


func _open_early(path: String) -> void:
	var start := Time.get_ticks_usec()
	if not _read_cells(path):
		# 开发时旧包或截断头不可用于编号和碰撞。仅恢复逻辑格和掩码，仍不集中造钢筋、桁架。
		push_warning("[se-deck] 桥面缓存缺失或版本不符，按原桥恢复格号和原洞")
		for id in range(_built, ns * NU):
			_build_cell(id / NU, id % NU, false)
			_paint_cell(id)
	_built = ns * NU
	build_ms += float(Time.get_ticks_usec() - start) / 1000.0


# 同一批段伤共用一次只读打开，避免几十次路径解析和文件存在性检查。
# 到本轮空闲即释放句柄，退图或中途复原不跨场持有地图文件。
var _blocks: FileAccess


func _release_blocks() -> void:
	_blocks = null


func _read_mesh(block: Array) -> Array:
	if _blocks == null:
		var path := SfData.file_path("deck_cells.bin.gz")
		if path.is_empty():
			return []
		_blocks = FileAccess.open(path, FileAccess.READ)
		if _blocks == null:
			return []
		_release_blocks.call_deferred()
	if _blocks.get_length() < int(block[0]) + int(block[1]):
		return []
	_blocks.seek(block[0])
	var bytes := _blocks.get_buffer(block[1])
	return _decode(bytes, block[2])


func _ensure_mesh(c: Dictionary) -> void:
	if c["top"] != null:
		return
	if c.has("block"):
		var surfaces := _read_mesh(c["block"])
		c.erase("block")
		if not surfaces.is_empty():
			var meshes: Array[ArrayMesh] = []
			for surface: Array in surfaces:
				var mesh := ArrayMesh.new()
				mesh.set("_surfaces", surface)
				meshes.append(mesh)
			_attach_mesh(c, meshes[0], meshes[1], meshes[2])
			return
		# 局部损坏只重做该格，不能影响已生效的段伤、碰撞和邻格。
		push_warning("[se-deck] 断口块损坏，按原桥重建此格")
	_build_mesh(c, _clip_parts(c["poly"]))


func prep_step() -> void:
	if ready_ok and _built >= 0:
		_build_next()


# 权威资料导出始终用原算法构造全桥，避免把客户端缓存当作新版本的依据。
func finish_build() -> void:
	while ready_ok and _built >= 0:
		_build_next()


func _build_next() -> void:
	var t0 := Time.get_ticks_usec()
	if _built < ns * NU:
		_build_cell(_built / NU, _built % NU)
		# 紧跟本块几何生成，保持原有的分帧次数和碰撞生效时机。
		_paint_cell(cells.size() - 1)
		_built += 1
	else:
		_build_maps()
		_built = -1
	build_ms += float(Time.get_ticks_usec() - t0) / 1000.0
	if _built < 0:
		print("[se-deck] 能塌的桥面 %d 块（s %.0f ~ %.0f），换材质的网格 %d 张，搭建 %.0f ms" % [total, s0, s1, _swap.size(), build_ms])


func _vtx(i: int, j: int) -> Vector2:
	var ls := (s1 - s0) / float(ns)
	var q := Vector2(float(i) * ls, -hw + float(j) * hw * 2.0 / float(NU))
	var r := RandomNumberGenerator.new()
	r.seed = 7919 * (i + 3) + 104729 * (j + 5)
	if i > 0 and i < ns:
		q.x += r.randf_range(-1.7, 1.7)
	if j > 0 and j < NU:
		q.y += r.randf_range(-1.5, 1.5)
	return q


## 两个格点之间的断口线（两边的块共用同一条）
func _edge(a: Vector2i, b: Vector2i) -> PackedVector2Array:
	var flip := a.x > b.x or (a.x == b.x and a.y > b.y)
	var p := b if flip else a
	var q := a if flip else b
	var key := Vector4i(p.x, p.y, q.x, q.y)
	var pts: PackedVector2Array
	if _edges.has(key):
		pts = _edges[key]
	else:
		var v0 := _vtx(p.x, p.y)
		var v1 := _vtx(q.x, q.y)
		pts = PackedVector2Array([v0])
		var border := (p.x == q.x and (p.x == 0 or p.x == ns)) or (p.y == q.y and (p.y == 0 or p.y == NU))
		if not border:
			var r := RandomNumberGenerator.new()
			r.seed = hash(key)
			var n := (v1 - v0).orthogonal().normalized()
			var m := 5
			for k in range(1, m):
				var f := (float(k) + r.randf_range(-0.25, 0.25)) / float(m)
				pts.append(v0.lerp(v1, f) + n * r.randf_range(-0.75, 0.75))
		pts.append(v1)
		_edges[key] = pts
	if flip:
		pts = pts.duplicate()
		pts.reverse()
	return pts


func _build_cell(i: int, j: int, visual := true) -> void:
	var poly := PackedVector2Array()
	for e: Array in [[Vector2i(i, j), Vector2i(i + 1, j)], [Vector2i(i + 1, j), Vector2i(i + 1, j + 1)], [Vector2i(i + 1, j + 1), Vector2i(i, j + 1)], [Vector2i(i, j + 1), Vector2i(i, j)]]:
		var pts := _edge(e[0], e[1])
		for k in pts.size() - 1:
			poly.append(pts[k])
	var parts := _clip_parts(poly)
	var area := 0.0
	var mid := Vector2.ZERO
	for q: PackedVector2Array in parts:
		for tr in range(1, q.size() - 1):
			var ar := (q[tr] - q[0]).cross(q[tr + 1] - q[0]) * 0.5
			area += ar
			mid += (q[0] + q[tr] + q[tr + 1]) / 3.0 * ar
	var empty := absf(area) < 5.0
	var c := _register_cell(i, j, poly, poly[0] if empty else mid / area, empty)
	if not empty:
		# 条带不依赖开战时的动态状态，随预警本格计算，仍只在开战登记。
		_strips(c)
		if visual:
			_build_mesh(c, parts)


func _clip_parts(poly: PackedVector2Array) -> Array:
	# 扣掉本来就有的破洞
	var parts: Array = [poly]
	for h: Array in (bridge.get("holes") as Array):
		if float(h[1]) < s0 or float(h[0]) > s1:
			continue
		var a0 := float(h[0]) - s0
		var a1 := float(h[1]) - s0
		var rect := PackedVector2Array([Vector2(a0, float(h[2])), Vector2(a1, float(h[2])), Vector2(a1, float(h[3])), Vector2(a0, float(h[3]))])
		var nx: Array = []
		for q: PackedVector2Array in parts:
			for r: PackedVector2Array in Geometry2D.clip_polygons(q, rect):
				if Geometry2D.is_polygon_clockwise(r) == Geometry2D.is_polygon_clockwise(q):
					nx.append(r)
		parts = nx
	return parts


# 网络整桥基线可直接进入已沉没或已浮起状态，因此格号和位姿节点必须先于断口网格。
func _register_cell(i: int, j: int, poly: PackedVector2Array, mid: Vector2, empty: bool) -> Dictionary:
	var c := {"poly": poly, "i": i, "j": j, "st": UP, "void": empty, "mid": mid, "boxes": PackedInt32Array(), "props": PackedInt32Array(),
			"node": null, "rim": null, "top": null, "v": Vector3.ZERO, "w": Vector3.ZERO, "t": 0.0, "len": 1.0, "push": 0.0, "crack": null, "ghosts": [], "fbox": [], "fyaw": 0.0}
	cells.append(c)
	if empty:
		return c
	total += 1
	var n := Node3D.new()
	_fx_n.add_child(n)
	n.global_transform = _home(c)
	n.visible = false
	c["node"] = n
	return c


# 预警与单块降级共享原网格生成器，保持每一格的随机种子和钢筋朝向。
func _build_mesh(c: Dictionary, parts: Array) -> void:
	var mid: Vector2 = c["mid"]
	var i := int(c["i"])
	var j := int(c["j"])
	var gr := SfGeo.new()
	var gt := SfGeo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 31 * i + 977 * j + 5
	# 裂纹面：「一圈边 → 块心」的扇面（块都接近凸的），UV2.x = 离边多远
	var ck := PackedVector3Array()
	var cku := PackedVector2Array()
	var cke := PackedVector2Array()
	for q: PackedVector2Array in parts:
		_slab(gr, gt, q, mid, rng)
		var cc := Vector2.ZERO
		for v: Vector2 in q:
			cc += v
		cc /= float(q.size())
		for k in q.size():
			for v: Vector2 in [q[k], q[(k + 1) % q.size()], cc]:
				ck.append(_lp(v, mid, 0.09 if absf(v.y) <= rw else 0.34))
				cku.append(v - mid)
				cke.append(Vector2(1.0 if v == cc else 0.0, 0.0))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = ck
	arr[Mesh.ARRAY_TEX_UV] = cku
	arr[Mesh.ARRAY_TEX_UV2] = cke
	var cm := ArrayMesh.new()
	cm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_attach_mesh(c, cm, gr.mesh(), gt.mesh())


func _attach_mesh(c: Dictionary, cm: ArrayMesh, rim: ArrayMesh, top: ArrayMesh) -> void:
	var n: Node3D = c["node"]
	c["cmesh"] = cm
	for e2: Array in [["rim", rim], ["top", top]]:
		var mi := MeshInstance3D.new()
		mi.mesh = e2[1]
		mi.material_override = _mat
		n.add_child(mi)
		c[e2[0]] = mi


## 块心那一点的坐标系（x = 沿桥往南、y = 上、z = 往西），板子的网格都按它的局部坐标搭
func _home(c: Dictionary) -> Transform3D:
	var m: Vector2 = c["mid"]
	var p := Vector3(org.x, deck_y(s0 + m.x), org.z) + dir * m.x + rgt * m.y
	return Transform3D(Basis(dir, Vector3.UP, rgt), p)


func _lp(v: Vector2, mid: Vector2, dy: float) -> Vector3:
	return Vector3(v.x - mid.x, deck_y(s0 + v.x) - deck_y(s0 + mid.x) + dy, v.y - mid.y)


## 一片板：顶 / 栏杆 / 洞沿进 gt（掉下去时才画），断口面 / 板底 / 钢筋 / 断桁架进 gr（旁边塌了就画）
func _slab(gr: SfGeo, gt: SfGeo, q: PackedVector2Array, mid: Vector2, rng: RandomNumberGenerator) -> void:
	gr.kind = 2.0
	gt.kind = 2.0
	# 顶：路面和人行道分开
	for e: Array in [[-rw, rw, 0.0, ROAD], [rw, hw + 1.0, 0.25, WALK], [-hw - 1.0, -rw, 0.25, WALK]]:
		var u0 := float(e[0])
		var u1 := float(e[1])
		_fill(gt, q, PackedVector2Array([Vector2(-99.0, u0), Vector2(999.0, u0), Vector2(999.0, u1), Vector2(-99.0, u1)]), mid, float(e[2]), e[3])
	# 车道线：虚线按全局弧长定相位，中间一对黄线
	for li in 7:
		var lu := -rw + rw * 2.0 * float(li + 1) / 8.0
		if li == 3 or absf(lu - mid.y) > 8.0:
			continue
		var ls := ceilf(s0 / 9.0) * 9.0 - s0
		while ls < s1 - s0:
			if absf(ls - mid.x) < 10.0:
				_fill(gt, q, PackedVector2Array([Vector2(ls, lu - 0.1), Vector2(ls + 3.0, lu - 0.1), Vector2(ls + 3.0, lu + 0.1), Vector2(ls, lu + 0.1)]), mid, 0.03, Color(0.88, 0.88, 0.87))
			ls += 9.0
	for yu: float in [-0.24, 0.24]:
		if absf(yu - mid.y) < 8.0:
			_fill(gt, q, PackedVector2Array([Vector2(-9.0, yu - 0.06), Vector2(999.0, yu - 0.06), Vector2(999.0, yu + 0.06), Vector2(-9.0, yu + 0.06)]), mid, 0.03, Color(0.96, 0.80, 0.26))
	# 底
	var tri2 := Geometry2D.triangulate_polygon(q)
	for k in range(0, tri2.size(), 3):
		gr.tri(_lp(q[tri2[k]], mid, -SLAB), _lp(q[tri2[k + 1]], mid, -SLAB), _lp(q[tri2[k + 2]], mid, -SLAB), Vector3.DOWN, CONC_D)
	var orange: Color = SfBridge.ORANGE
	var orange_d: Color = SfBridge.ORANGE_D
	for k in q.size():
		var a := q[k]
		var b := q[(k + 1) % q.size()]
		var ln := a.distance_to(b)
		if ln < 0.02:
			continue
		var o2 := (b - a).orthogonal().normalized()
		if Geometry2D.is_point_in_polygon((a + b) * 0.5 + o2 * 0.05, q):
			o2 = -o2
		var m2 := (a + b) * 0.5 + o2 * 0.12
		var nrm := Vector3(o2.x, 0.0, o2.y)
		var lip := 0.25 if absf((a + b).y * 0.5) > rw else 0.0
		var side := absf(m2.y) > hw
		var outer := side or bool(bridge.call("in_hole", m2.x + s0, m2.y, 0.0))
		var g: SfGeo = gt if outer else gr
		# 断面：上沿一条深色面层，下面混凝土，底边往里咬得参差
		var a1 := a if outer else a - o2 * rng.randf_range(0.05, 0.45)
		var b1 := b if outer else b - o2 * rng.randf_range(0.05, 0.45)
		g.quad(_lp(a, mid, lip), _lp(b, mid, lip), _lp(b, mid, -0.22), _lp(a, mid, -0.22), nrm, ROAD.darkened(0.25))
		g.quad(_lp(a, mid, -0.22), _lp(b, mid, -0.22), _lp(b1, mid, -SLAB), _lp(a1, mid, -SLAB), nrm, CONC if rng.randf() < 0.6 else CONC_D)
		if side:
			# 栏杆
			var ru := signf(m2.y) * (hw - 0.15)
			gt.beam(_lp(Vector2(a.x, ru), mid, 1.35), _lp(Vector2(b.x, ru), mid, 1.35), 0.16, orange)
			gt.beam(_lp(Vector2(a.x, ru), mid, 0.75), _lp(Vector2(b.x, ru), mid, 0.75), 0.08, orange)
			for r in maxi(int(ln / 4.5), 1):
				var px := lerpf(a.x, b.x, (float(r) + 0.5) / float(maxi(int(ln / 4.5), 1)))
				gt.beam(_lp(Vector2(px, ru), mid, 0.2), _lp(Vector2(px, ru), mid, 1.43), 0.18, orange)
		if outer:
			continue
		# 钢筋：从断面伸出来往下耷
		var nr := int(ln / 0.8)
		for r in nr:
			var pr := a.lerp(b, (float(r) + rng.randf()) / float(nr))
			var l1 := rng.randf_range(0.5, 1.5)
			var p1 := _lp(pr, mid, -rng.randf_range(0.3, 0.7))
			gr.beam(p1 - nrm * 0.3, p1 + nrm * l1 + Vector3(rng.randf_range(-0.3, 0.3), -l1 * rng.randf_range(0.2, 0.7), rng.randf_range(-0.3, 0.3)), 0.07, STEEL)
		# 断开的桁架：板底下吊着的竖杆 / 斜杆残段
		if rng.randf() < 0.4:
			var pm := a.lerp(b, rng.randf()) - o2 * 0.5
			var pt0 := _lp(pm, mid, -SLAB)
			var dn := rng.randf_range(2.0, td - 1.2)
			gr.beam(pt0, pt0 + Vector3(0.0, -dn, 0.0), 0.42, orange if rng.randf() < 0.7 else orange_d)
			if rng.randf() < 0.6:
				gr.beam(pt0 + Vector3(0.0, -dn * 0.9, 0.0), pt0 - nrm * 3.2, 0.3, orange_d)
	# 板底下两道纵梁、一道横梁
	var bb := _bounds(q)
	if bb.size.x > 4.0 and bb.size.y > 4.0:
		var cc := bb.get_center()
		for du: float in [-0.26, 0.26]:
			gr.beam(_lp(Vector2(bb.position.x + 1.6, cc.y + du * bb.size.y), mid, -SLAB - 0.35), _lp(Vector2(bb.end.x - 1.6, cc.y + du * bb.size.y), mid, -SLAB - 0.35), 0.35, orange_d, 0.7)
		gr.beam(_lp(Vector2(cc.x, bb.position.y + 1.6), mid, -SLAB - 0.7), _lp(Vector2(cc.x, bb.end.y - 1.6), mid, -SLAB - 0.7), 0.4, orange_d, 0.9)


static func _bounds(q: PackedVector2Array) -> Rect2:
	var bb := Rect2(q[0], Vector2.ZERO)
	for v: Vector2 in q:
		bb = bb.expand(v)
	return bb


## q ∩ seg 铺一层朝上的面
func _fill(g: SfGeo, q: PackedVector2Array, seg: PackedVector2Array, mid: Vector2, dy: float, col: Color) -> void:
	for p: PackedVector2Array in Geometry2D.intersect_polygons(q, seg):
		var tri := Geometry2D.triangulate_polygon(p)
		for k in range(0, tri.size(), 3):
			g.tri(_lp(p[tri[k]], mid, dy), _lp(p[tri[k + 1]], mid, dy), _lp(p[tri[k + 2]], mid, dy), Vector3.UP, col)


## 在横坐标 x 处，多边形占的 y 区间（升序成对）
static func _spans_y(q: PackedVector2Array, x: float) -> Array[float]:
	var out: Array[float] = []
	for k in q.size():
		var a := q[k]
		var b := q[(k + 1) % q.size()]
		if (a.x <= x) != (b.x <= x):
			out.append(a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x))
	out.sort()
	return out


## 块号贴图（每米 8 个像素，逐列扫多边形）+ 状态表 + 哪些网格要换材质 + 每块上面有哪些车
# 预警阶段本就逐块建桥，同一帧顺带画入这一块，避免最后一步集中扫描整座桥。
# 按原块号顺序覆盖像素；半途开战用同版完整块号图，仍只在完成后上传。
var _map_pixels: Image


func _paint_cell(id: int) -> void:
	var w := int((s1 - s0) * PX)
	if _map_pixels == null:
		_map_pixels = Image.create(w, int(hw * 2.0 * PX), false, Image.FORMAT_R8)
	var c: Dictionary = cells[id]
	if bool(c["void"]):
		return
	var q: PackedVector2Array = c["poly"]
	var bb := _bounds(q)
	var col := Color8(id + 1, 0, 0)
	for x in range(maxi(int(bb.position.x * PX), 0), mini(int(bb.end.x * PX) + 1, w)):
		var ys := _spans_y(q, (float(x) + 0.5) / PX)
		for k in range(0, ys.size() - 1, 2):
			var y0 := int(roundf((ys[k] + hw) * PX))
			var y1 := int(roundf((ys[k + 1] + hw) * PX))
			if y1 > y0:
				_map_pixels.fill_rect(Rect2i(x, y0, 1, y1 - y0), col)


func _build_maps() -> void:
	var im := _map_pixels
	_map_pixels = null
	_map = ImageTexture.create_from_image(im)
	_st_img = Image.create(256, 1, false, Image.FORMAT_R8)
	_st_tex = ImageTexture.create_from_image(_st_img)
	# 要换材质的网格：桥面 / 桁架 + 战损布景的大小件（只要落在这一段的；整条的主缆之类太长，不动）
	var box := AABB(at(s0, -hw - 2.0, -12.0), Vector3.ZERO)
	for p: Vector3 in [at(s0, hw + 2.0, 14.0), at(s1, -hw - 2.0, 0.0), at(s1, hw + 2.0, 0.0)]:
		box = box.expand(p)
	var cache := {}
	for pr: Array in [[bridge, false], [wr, true]]:
		if pr[0] == null:
			continue
		for ch: Node in (pr[0] as Node).get_children():
			var mi := ch as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var ab := mi.global_transform * mi.mesh.get_aabb()
			var m0 := mi.material_override as ShaderMaterial
			# 整条的主缆 / 吊索也换（挡镜头时要剖开）
			if m0 == null or not ab.intersects(box) or (ab.size.length() > 420.0 and ch.name != "Cables"):
				continue
			if not cache.has(m0):
				cache[m0] = _clip_mat(m0, true)
				_cut_mats.append(cache[m0])
			_swap.append([mi, m0, cache[m0], bool(pr[1])])
	if wr != null and brk != null:
		var list: Array = wr.get("brk")
		for i in list.size():
			var ab2: AABB = (list[i] as Array)[0]
			var k2 := cell_at(ab2.get_center())
			if k2 >= 0:
				var pa: PackedInt32Array = cells[k2]["props"]
				pa.append(i + 1)
				cells[k2]["props"] = pa


const CLIP_U := """
uniform sampler2D se_map : filter_nearest, repeat_disable;
uniform sampler2D se_st : filter_nearest, repeat_disable;
uniform vec4 se_o = vec4(0.0);
uniform vec4 se_r = vec4(0.0);
uniform vec4 se_cut = vec4(0.0);
varying vec3 se_wp;
varying flat float se_id;
"""
const CLIP_V := "\n\tse_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n\tse_id = UV2.y;\n"
const CUT_F := """
	// 镜头和主角之间的桥件（栏杆 / 主缆 / 吊索 / 灯杆）：打网点剖开，桥面不动。se_cut = 镜头水平朝向 xz、到主角的水平距离、桥面高
	if (se_cut.z > 0.5 && se_wp.y > se_cut.w + 0.32) {
		vec3 se_d = se_wp - CAMERA_POSITION_WORLD;
		float se_a = dot(se_d.xz, se_cut.xy);
		float se_k = smoothstep(se_cut.z - 0.8, se_cut.z - 2.4, se_a) * 0.92;
		if (se_k > fract(dot(floor(FRAGCOORD.xy), vec2(0.754877, 0.569840)))) {
			discard;
		}
	}
"""
## 悬着的桥块：除了镜头到主角之间，主角身后、正好挡在 Boss 前面的也剖开（se_boss = Boss 中心、露出来多大一圈）
const BOSS_U := "uniform vec4 se_boss = vec4(0.0);\n"
const BOSS_F := """
	if (se_boss.w > 0.5 && se_wp.y > se_cut.w + 2.5) {
		vec3 se_e = se_boss.xyz - CAMERA_POSITION_WORLD;
		float se_l = length(se_e);
		vec3 se_v = se_wp - CAMERA_POSITION_WORLD;
		float se_t = dot(se_v, se_e) / (se_l * se_l);
		if (se_t * se_l > 1.2 && se_t < 0.97) {
			float se_rr = length(se_v - se_e * se_t) / (se_boss.w * se_t);
			if (smoothstep(1.0, 0.72, se_rr) * (se_boss.w > 60.0 ? 1.01 : 0.9) > fract(dot(floor(FRAGCOORD.xy), vec2(0.754877, 0.569840)))) {
				discard;
			}
		}
	}
"""
const CLIP_F := """
	if (se_wp.y > se_r.z && se_wp.y < se_r.w SE_PROP) {
		vec2 se_q = se_wp.xz - se_o.xy;
		ivec2 se_p = ivec2(floor(vec2(dot(se_q, se_o.zw), dot(se_q, vec2(-se_o.w, se_o.z)) + se_r.y) * PX_K));
		ivec2 se_s = textureSize(se_map, 0);
		if (se_p.x >= 0 && se_p.y >= 0 && se_p.x < se_s.x && se_p.y < se_s.y) {
			int se_c = int(texelFetch(se_map, se_p, 0).r * 255.0 + 0.5);
			if (se_c > 0 && texelFetch(se_st, ivec2(se_c, 0), 0).r > 0.5) {
				discard;
			}
		}
	}
"""


## 只带剖开、不认块号的版本（自己搭的板子用）
func _cut_mat(m0: ShaderMaterial) -> ShaderMaterial:
	var m := m0.duplicate() as ShaderMaterial
	var code := m0.shader.code
	if code.contains("void vertex() {"):
		code = code.replace("void vertex() {", CLIP_U + BOSS_U + "void vertex() {" + CLIP_V)
	else:
		code = code.replace("void fragment() {", CLIP_U + BOSS_U + "void vertex() {" + CLIP_V + "}\nvoid fragment() {")
	var sh := Shader.new()
	sh.code = code.replace("void fragment() {", "void fragment() {" + CUT_F + BOSS_F)
	m.shader = sh
	return m


## 原材质的「认塌了哪些块」版：正文照抄，前面插一段按世界坐标查块号的丢弃。带道具号的整件不按坐标切（它跟着自己那块整件掉）
func _clip_mat(m0: ShaderMaterial, cut := false) -> ShaderMaterial:
	var m := m0.duplicate() as ShaderMaterial
	var code := m0.shader.code
	var prop := code.contains("DKB_VERTEX")
	var f := CLIP_F.replace("PX_K", "%.1f" % PX).replace("SE_PROP", "&& se_id < 0.5" if prop else "")
	if code.contains("void vertex() {"):
		code = code.replace("void vertex() {", CLIP_U + "void vertex() {" + CLIP_V)
	else:
		code = code.replace("void fragment() {", CLIP_U + "void vertex() {" + CLIP_V + "}\nvoid fragment() {")
	code = code.replace("void fragment() {", "void fragment() {" + (CUT_F if cut else "") + f)
	var sh := Shader.new()
	sh.code = code
	m.shader = sh
	m.set_shader_parameter("se_map", _map)
	m.set_shader_parameter("se_st", _st_tex)
	m.set_shader_parameter("se_o", Vector4(org.x, org.z, dir.x, dir.z))
	var y := deck_y((s0 + s1) * 0.5)
	m.set_shader_parameter("se_r", Vector4(0.0, hw, y - td - 4.0, y + 7.0))
	return m


# ====================================================================
# 开打 / 复原
# ====================================================================

func arm() -> void:
	if not ready_ok or armed:
		return
	# 不等待下一帧，确保同一修订中的段伤能立即命中；余下的表现网格只在使用时挂载。
	if _built >= 0:
		if _built < ns * NU:
			_open_early(SfData.file_path("deck_cells.bin.gz"))
		_build_next()
	armed = true
	fallen = 0
	# 存一份开打前的样子
	var bhx: PackedFloat32Array = data.get("bhx")
	var bhz: PackedFloat32Array = data.get("bhz")
	_snap = {"n": bhx.size(), "bhx": bhx.duplicate(), "bhz": bhz.duplicate()}
	if brk != null:
		_snap["dead"] = (brk.get("dead") as PackedByteArray).duplicate()
		_snap["hp"] = (brk.get("hp") as PackedFloat32Array).duplicate()
	for e: Array in _swap:
		if is_instance_valid(e[0]):
			(e[0] as MeshInstance3D).material_override = e[2]
	_st_img.fill(Color(0.0, 0.0, 0.0))
	_st_tex.update(_st_img)
	# 碰撞：这一段的桥面大盒子作废，换成每块自己的
	var bx: PackedFloat32Array = data.get("bx")
	var bz: PackedFloat32Array = data.get("bz")
	var by0: PackedFloat32Array = data.get("by0")
	var by1: PackedFloat32Array = data.get("by1a")
	# 只有这段直桥内的旧盒可能被替换。段长加半宽是任一旋转下的保守范围，边上仍按原投影精判。
	var reach := absf(s1 - s0) + hw + 1.0
	var gone := 0
	for i in bx.size():
		if absf(bx[i] - org.x) > reach or absf(bz[i] - org.z) > reach:
			continue
		if (_snap["bhx"] as PackedFloat32Array)[i] <= 0.0:
			continue
		var q := su(Vector3(bx[i], 0.0, bz[i]))
		if q.x < s0 - 0.2 or q.x > s1 + 0.2 or absf(q.y) > hw + 0.2:
			continue
		var y := deck_y(q.x)
		if by0[i] < y - td + 1.2 and absf(by1[i] - y) < 1.2 and by0[i] > y - td - 2.5:
			data.call("kill_box", i)
			gone += 1
	for c: Dictionary in cells:
		c["st"] = UP
		if bool(c["void"]):
			continue
		c["boxes"] = _add_boxes(c)
		var n: Node3D = c["node"]
		n.global_transform = _home(c)
		n.visible = false
	_smoke(true)
	print("[se-deck] 开打：作废桥面盒子 %d 个，换成 %d 块" % [gone, total])


## 一块的碰撞：沿桥每 1.1 米一条，横向按多边形求交，扣掉破洞（重打时再登记一遍：盒子号只增不减，一场约 600 个）
func _add_boxes(c: Dictionary) -> PackedInt32Array:
	var old: PackedInt32Array = c["boxes"]
	var out := PackedInt32Array()
	var list := _strips(c)
	if old.size() == list.size():
		# 上一场登记过的：尺寸写回去就活了，不再往格子里加
		var hx: PackedFloat32Array = data.get("bhx")
		var hz: PackedFloat32Array = data.get("bhz")
		for k in old.size():
			hx[old[k]] = (float(list[k][1]) - float(list[k][0])) * 0.5 + 0.05
			hz[old[k]] = (float(list[k][3]) - float(list[k][2])) * 0.5 + 0.05
		data.set("bhx", hx)
		data.set("bhz", hz)
		return old
	for r: Array in list:
		var sm := s0 + (float(r[0]) + float(r[1])) * 0.5
		# 盒脚印只取水平坐标，高度留给下方两端采样，省去中点重复求高。
		var p := org + dir * (sm - s0) + rgt * ((float(r[2]) + float(r[3])) * 0.5)
		out.append(int(data.call("add_box", Vector2(p.x, p.z), Vector2((float(r[1]) - float(r[0])) * 0.5 + 0.05, (float(r[3]) - float(r[2])) * 0.5 + 0.05), ang,
				deck_y(sm) - SLAB - 1.2, deck_y(s0 + float(r[0])), deck_y(s0 + float(r[1])))))
	return out


func _strips(c: Dictionary) -> Array:
	if c.has("strips"):
		return c["strips"]
	var q: PackedVector2Array = c["poly"]
	var bb := _bounds(q)
	var out: Array = []
	var n := maxi(int(ceilf(bb.size.x / 1.1)), 1)
	for k in n:
		var a := lerpf(bb.position.x, bb.end.x, float(k) / float(n))
		var b := lerpf(bb.position.x, bb.end.x, float(k + 1) / float(n))
		var m := (a + b) * 0.5
		# 条的两头和中间都量一遍、并起来：只量中间的话，犬牙交错的边上会留一条能漏人的缝
		var sp: Array = []
		for x: float in [a + 0.03, m, b - 0.03]:
			var us := _spans_y(q, x)
			for e in range(0, us.size() - 1, 2):
				var v0 := us[e] - 0.12
				var v1 := us[e + 1] + 0.12
				for w in range(sp.size() - 1, -1, -1):
					if float(sp[w][0]) <= v1 and float(sp[w][1]) >= v0:
						v0 = minf(v0, float(sp[w][0]))
						v1 = maxf(v1, float(sp[w][1]))
						sp.remove_at(w)
				sp.append([v0, v1])
		for e2: Array in sp:
			var iv: Array = [e2]
			for h: Array in (bridge.get("holes") as Array):
				if float(h[0]) < s0 + m and float(h[1]) > s0 + m:
					iv = SfBridge._cut(iv, float(h[2]), float(h[3]))
			for v: Array in iv:
				out.append([a, b, float(v[0]), float(v[1])])
	c["strips"] = out
	return out


## 一切照开打前的样子放回去（谁在看、怎么演由 se_restore.gd 管）
func restore() -> void:
	if not armed:
		return
	armed = false
	_release_blocks()
	for e: Array in _swap:
		if is_instance_valid(e[0]):
			(e[0] as MeshInstance3D).material_override = e[1]
	for c: Dictionary in cells:
		if bool(c["void"]):
			continue
		c["st"] = UP
		(c["node"] as Node3D).visible = false
		_drop_extras(c)
		for b: int in (c["boxes"] as PackedInt32Array):
			data.call("kill_box", b)
		for b: int in (c["fbox"] as Array):
			data.call("kill_box", b)
		c["fbox"] = []
	for n: Node in _end_rims:
		n.queue_free()
	_end_rims.clear()
	var sx: PackedFloat32Array = _snap["bhx"]
	var sz: PackedFloat32Array = _snap["bhz"]
	var bx: PackedFloat32Array = data.get("bx")
	var bz: PackedFloat32Array = data.get("bz")
	var hx: PackedFloat32Array = data.get("bhx")
	var hz: PackedFloat32Array = data.get("bhz")
	for i in int(_snap["n"]):
		if hx[i] == sx[i]:
			continue
		var q := su(Vector3(bx[i], 0.0, bz[i]))
		if q.x > s0 - 60.0 and q.x < s1 + 60.0 and absf(q.y) < hw + 8.0:
			hx[i] = sx[i]
			hz[i] = sz[i]
	data.set("bhx", hx)
	data.set("bhz", hz)
	if brk != null:
		_revive_props()
	_smoke(false)
	_snap.clear()
	print("[se-deck] 桥面复原")


func _revive_props() -> void:
	var lo: PackedVector3Array = brk.get("lo")
	var dead: PackedByteArray = brk.get("dead")
	var hp: PackedFloat32Array = brk.get("hp")
	var d0: PackedByteArray = _snap["dead"]
	var h0: PackedFloat32Array = _snap["hp"]
	var idx: Object = brk.get("_idx")
	var alive: PackedByteArray = idx.get("alive")
	var img: Image = brk.get("_img")
	var n := 0
	for i in range(1, dead.size()):
		var q := su(lo[i])
		if q.x < s0 - 60.0 or q.x > s1 + 60.0:
			continue
		hp[i] = h0[i]
		if dead[i] != 0 and d0[i] == 0:
			dead[i] = 0
			alive[i - 1] = 1
			img.set_pixel(i & 255, i >> 8, Color(0, 0, 0))
			n += 1
	brk.set("dead", dead)
	brk.set("hp", hp)
	idx.set("alive", alive)
	(brk.get("_pend") as Array).clear()
	brk.set("_dirty", true)
	brk.set_process(true)
	print("[se-deck] 桥上的车 / 杂物放回 %d 件" % n)


## 烟火：整段吹灭 / 点回来
func _smoke(off: bool) -> void:
	if wr == null:
		return
	var mi: MultiMeshInstance3D = wr.get("_smoke")
	if mi == null or mi.multimesh == null:
		return
	var mm := mi.multimesh
	if off:
		_smoke_xf.clear()
		for i in mm.instance_count:
			var xf := mm.get_instance_transform(i)
			var q := su(mi.global_transform * xf.origin)
			if q.x > s0 - 12.0 and q.x < s1 + 12.0 and absf(q.y) < hw + 10.0:
				_smoke_xf.append([i, xf])
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), xf.origin + Vector3.DOWN * 4000.0))
	else:
		for e: Array in _smoke_xf:
			mm.set_instance_transform(int(e[0]), e[1])
		_smoke_xf.clear()


# ====================================================================
# 裂 / 塌 / 浮
# ====================================================================

## 这几块开始裂，sec 秒后塌（0 = 立刻）。push = 往下扔的初速
func break_cells(ids: Array, sec: float, push := 0.0) -> void:
	for id: int in ids:
		if id < 0 or id >= cells.size() or not armed:
			continue
		var c: Dictionary = cells[id]
		if bool(c["void"]) or int(c["st"]) != UP:
			continue
		c["st"] = CRACK
		c["t"] = sec
		c["len"] = maxf(sec, 0.01)
		c["push"] = push
		if sec > 0.05 and Fx.ok():
			# 只有本格需要显示裂纹才取网格，避免批量预警复活整桥的构造开销。
			_ensure_mesh(c)
			var m := Fx.mat(SH_CRACK, {"seed": randf() * 10.0})
			m.render_priority = -1
			var mi := MeshInstance3D.new()
			mi.mesh = c["cmesh"]
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_fx_n.add_child(mi)
			mi.global_transform = _home(c)
			c["crack"] = mi


## 天裂开着时整座桥的烟火都先藏起来（灰烟柱正好挡在那只眼前面）
func smoke_hide(on: bool) -> void:
	if wr == null:
		return
	var mi: MultiMeshInstance3D = wr.get("_smoke")
	if mi != null:
		mi.visible = not on


## 镜头到主角之间剖开（c3 = 正在用的镜头；off = 演出机位，不剖）。sky_r > 0：bp 是天裂里那只眼、sky_r 是它多大 —— 挡在它前面的桥件全剖开，演出机位也剖
func cutaway(c3: Camera3D, p: Vector3, off: bool, bp := Vector3.INF, sky_r := 0.0) -> void:
	var v := Vector4.ZERO
	if not off and c3 != null:
		var d := Vector2(p.x - c3.global_position.x, p.z - c3.global_position.z)
		if d.length() > 2.0:
			var n := d.normalized()
			v = Vector4(n.x, n.y, d.length(), deck_y(clampf(su(p).x, s0, s1)))
	for m: ShaderMaterial in _cut_mats:
		m.set_shader_parameter("se_cut", v)
		m.set_shader_parameter("se_boss", Vector4(bp.x, bp.y, bp.z, sky_r))
	# 自己搭的板子：人可能就站在抬高的那块上，按脚下的高度算，别把脚下剖没了
	if v.z > 0.0:
		v.w = maxf(v.w, p.y)
	_mat.set_shader_parameter("se_cut", v)
	var br := sky_r if sky_r > 0.0 else (15.0 if v.z > 0.0 else 0.0)
	_mat.set_shader_parameter("se_boss", Vector4(bp.x, bp.y, bp.z, br) if br > 0.0 and bp.is_finite() else Vector4.ZERO)


func _process(delta: float) -> void:
	if not armed:
		return
	var dt := Combat.cdt(delta)
	_t += dt
	for id in cells.size():
		var c: Dictionary = cells[id]
		match int(c["st"]):
			CRACK:
				c["t"] = float(c["t"]) - dt
				var u := clampf(1.0 - float(c["t"]) / float(c["len"]), 0.0, 1.0)
				if c["crack"] != null:
					var m := (c["crack"] as MeshInstance3D).material_override as ShaderMaterial
					m.set_shader_parameter("k", u)
					m.set_shader_parameter("t", _t)
				if u > 0.5 and randf() < dt * 5.0:
					_chips(c, 2, 2.0)
				if float(c["t"]) <= 0.0:
					_fall(id)
			FALL:
				_tick_fall(c, dt)
			FLOAT:
				_tick_float(c, dt)


func _fall(id: int) -> void:
	var c: Dictionary = cells[id]
	c["st"] = FALL
	fallen += 1
	_st_img.set_pixel(id + 1, 0, Color(1, 0, 0))
	_st_tex.update(_st_img)
	for b: int in (c["boxes"] as PackedInt32Array):
		data.call("kill_box", b)
	if c["crack"] != null:
		(c["crack"] as Node).queue_free()
		c["crack"] = null
	var n: Node3D = c["node"]
	n.global_transform = _home(c)
	_show(c, true)
	c["v"] = Vector3(randf_range(-1.0, 1.0), -float(c["push"]), randf_range(-1.0, 1.0))
	c["w"] = Vector3(randf_range(-0.5, 0.5), randf_range(-0.12, 0.12), randf_range(-0.5, 0.5))
	c["t"] = 0.0
	_take_props(c)
	_chips(c, 5 if mobile else 12, 6.0)
	if Fx.ok():
		Fx.Nv.embers(_home(c).origin, 4.0, 6, 0.5, 5.0, 1.2, Fx.MAG)
	Sfx.play("rock_break", -5.0, randf_range(0.55, 0.75))
	# 一格坠落只会新增四邻的断口，不必为每个同帧段伤再扫描整座桥。
	_reveal_edges(c)


func _show(c: Dictionary, top: bool) -> void:
	# 迟到基线可能没有裂纹阶段，浮台和邻格断口也须当帧可见。
	_ensure_mesh(c)
	(c["node"] as Node3D).visible = true
	(c["top"] as MeshInstance3D).visible = top


## 断口：自己还在、旁边有塌了的，就把断面亮出来；范围两头的外侧补一张
func _rims() -> void:
	# 房间迟到的整桥基线可能直接标记已沉没，仍需补齐没有经历逐块坠落的断口。
	for c: Dictionary in cells:
		if not bool(c["void"]) and int(c["st"]) >= FALL:
			_reveal_edges(c)


func _reveal_edges(c: Dictionary) -> void:
	var i := int(c["i"])
	var j := int(c["j"])
	if (i == 0 or i == ns - 1) and not c.has("endrim"):
		c["endrim"] = true
		_end_rim(s0 if i == 0 else s1, j, -1.0 if i == 0 else 1.0)
	for delta: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var a := i + delta.x
		var b := j + delta.y
		if a < 0 or a >= ns or b < 0 or b >= NU:
			continue
		var neighbor: Dictionary = cells[a * NU + b]
		if not bool(neighbor["void"]) and int(neighbor["st"]) < FALL and not (neighbor["node"] as Node3D).visible:
			_show(neighbor, false)


func _end_rim(s: float, j: int, sgn: float) -> void:
	var g := SfGeo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(s) + j * 31
	var u0 := maxf(-hw + float(j) * hw * 2.0 / float(NU) - 1.5, -hw)
	var u1 := minf(u0 + hw * 2.0 / float(NU) + 3.0, hw)
	for k in 9:
		var a := lerpf(u0, u1, float(k) / 9.0)
		var b := lerpf(u0, u1, float(k + 1) / 9.0)
		var bite := rng.randf_range(0.0, 0.5) * sgn
		g.quad(at(s, a), at(s, b), at(s + bite, b, -SLAB), at(s + bite, a, -SLAB), dir * -sgn, CONC if k % 3 > 0 else CONC_D)
		for r in 2:
			var p := at(s, lerpf(a, b, rng.randf()), -rng.randf_range(0.3, 0.7))
			var l := rng.randf_range(0.6, 1.6)
			g.beam(p, p - dir * sgn * l + Vector3.DOWN * l * rng.randf_range(0.2, 0.7), 0.07, STEEL)
	var mi := MeshInstance3D.new()
	mi.mesh = g.mesh()
	mi.material_override = _mat
	_fx_n.add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	_end_rims.append(mi)


## 这块上面的车 / 路障：原地的收掉，桌面档在掉下去的板子上再画一份（同一张网格，只留这几件）
func _take_props(c: Dictionary) -> void:
	if brk == null:
		return
	var dead: PackedByteArray = brk.get("dead")
	var ids := PackedInt32Array()
	for i: int in (c["props"] as PackedInt32Array):
		if dead[i] == 0:
			ids.append(i)
	if ids.is_empty():
		return
	var img: Image = brk.get("_img")
	var boxes: Array = brk.get("boxes")
	var lo: PackedVector3Array = brk.get("lo")
	var hi: PackedVector3Array = brk.get("hi")
	var idx: Object = brk.get("_idx")
	var only := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_R8)
	only.fill(Color(1, 0, 0))
	var ab := AABB(lo[ids[0]], hi[ids[0]] - lo[ids[0]])
	for i: int in ids:
		dead[i] = 1
		img.set_pixel(i & 255, i >> 8, Color(1, 0, 0))
		only.set_pixel(i & 255, i >> 8, Color(0, 0, 0))
		for b: int in (boxes[i] as PackedInt32Array):
			data.call("kill_box", b)
		idx.call("kill", i - 1)
		ab = ab.merge(AABB(lo[i], hi[i] - lo[i]))
	brk.set("dead", dead)
	brk.set("_dirty", true)
	brk.set_process(true)
	if mobile:
		return
	var tex := ImageTexture.create_from_image(only)
	var home := _home(c).affine_inverse()
	for e: Array in _swap:
		var mi := e[0] as MeshInstance3D
		if not bool(e[3]) or not is_instance_valid(mi) or not (mi.global_transform * mi.mesh.get_aabb()).intersects(ab):
			continue
		var m0 := e[1] as ShaderMaterial
		if not m0.shader.code.contains("DKB_VERTEX"):
			continue
		var m := m0.duplicate() as ShaderMaterial
		m.shader = _only_shader(m0.shader)
		m.set_shader_parameter("dkb_dead", tex)
		var g := MeshInstance3D.new()
		g.mesh = mi.mesh
		g.material_override = m
		(c["node"] as Node3D).add_child(g)
		g.transform = home * mi.global_transform
		(c["ghosts"] as Array).append(g)


## 「只画名单上的道具」：0 号（不能打的地面杂物）也收掉
func _only_shader(sh: Shader) -> Shader:
	if not _only.has(sh):
		var s := Shader.new()
		s.code = sh.code.replace("DKB_VERTEX(UV2.y)", "if (UV2.y < 0.5) { VERTEX = vec3(0.0); }\n\tDKB_VERTEX(UV2.y)")
		_only[sh] = s
	return _only[sh]


func _drop_extras(c: Dictionary) -> void:
	for g: Node in (c["ghosts"] as Array):
		g.queue_free()
	c["ghosts"] = []
	if c["crack"] != null:
		(c["crack"] as Node).queue_free()
		c["crack"] = null
	c.erase("endrim")


func _chips(c: Dictionary, n: int, v: float) -> void:
	var dk: Node = level.get("dk")
	var db: Node = dk.get("debris") if dk != null else null
	if db == null:
		return
	var q: PackedVector2Array = c["poly"]
	for i in n:
		var e := q[randi() % q.size()]
		var p := at(s0 + e.x, e.y, 0.1)
		db.call("chip", p, Vector3(randf_range(-1.0, 1.0), randf_range(0.2, 1.0), randf_range(-1.0, 1.0)) * v, randf_range(0.3, 0.9), randf_range(1.4, 2.4), p.y - 60.0,
				ROAD if randf() < 0.4 else CONC, false)
	if n > 4:
		for i in 3:
			var e2 := q[randi() % q.size()]
			var p2 := at(s0 + e2.x, e2.y, 0.2)
			db.call("puff", p2, Vector3(randf_range(-2.0, 2.0), 2.0, randf_range(-2.0, 2.0)), randf_range(2.0, 3.6), 1.5, p2.y - 60.0, Color(0.66, 0.64, 0.64))


func _tick_fall(c: Dictionary, dt: float) -> void:
	var n: Node3D = c["node"]
	c["t"] = float(c["t"]) + dt
	var v: Vector3 = c["v"]
	# 头 0.25 秒先往下一顿（还有几根钢筋拽着），再掉
	v.y -= GRAV * dt * (0.35 if float(c["t"]) < 0.25 else 1.0)
	c["v"] = v
	n.global_position += v * dt
	n.global_basis = (Basis.from_euler((c["w"] as Vector3) * dt) * n.global_basis).orthonormalized()
	if n.global_position.y < 1.0:
		c["st"] = GONE
		n.visible = false
		_drop_extras(c)
		if _t - _splash_t > 0.16:          # 一口气掉几十块的时候别每块都溅一圈
			_splash_t = _t
			Fx.splash(Vector3(n.global_position.x, 0.2, n.global_position.z), 6.5)
			Sfx.play("slam", -11.0, 0.5)


## 从海里捞上来：第 id 块浮到 (s, u)、比桥面高 dy 的地方停住，dur 秒到；到了就能站。停住之后不动（能站的东西一晃人就滑）
func float_up(id: int, s: float, u: float, dy: float, dur: float, yaw := 0.0) -> void:
	var c: Dictionary = cells[id]
	if bool(c["void"]) or int(c["st"]) < FALL or int(c["st"]) == FLOAT:
		return
	var n: Node3D = c["node"]
	if int(c["st"]) == GONE:
		var p := at(s, u)
		n.global_position = Vector3(p.x, -8.0, p.z)
	c["st"] = FLOAT
	_drop_extras(c)
	_show(c, true)
	c["t"] = 0.0
	c["len"] = dur
	c["f0"] = n.global_transform
	var to := at(s, u)
	to.y = deck_y(s) + dy
	c["f1"] = Transform3D(Basis(Vector3.UP, yaw) * Basis(dir, Vector3.UP, rgt), to)
	c["fyaw"] = yaw


func _tick_float(c: Dictionary, dt: float) -> void:
	var ln := float(c["len"])
	if float(c["t"]) >= ln:
		return
	var n: Node3D = c["node"]
	var y0 := n.global_position.y
	c["t"] = float(c["t"]) + dt
	var u := clampf(float(c["t"]) / ln, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 3.0)
	var a: Transform3D = c["f0"]
	var b: Transform3D = c["f1"]
	n.global_transform = Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), e)), a.origin.lerp(b.origin, e))
	if y0 < 0.0 and n.global_position.y >= 0.0:
		Fx.splash(Vector3(n.global_position.x, 0.2, n.global_position.z), 8.0)
	if u < 1.0:
		return
	n.global_transform = b
	var m: Vector2 = c["mid"]
	for r: Array in _strips(c):
		var p := b * Vector3((float(r[0]) + float(r[1])) * 0.5 - m.x, 0.0, (float(r[2]) + float(r[3])) * 0.5 - m.y)
		# 盒子的角度约定：局部 x = (cos, sin)（x-z 平面），绕 Y 转 yaw 等于角度减 yaw
		(c["fbox"] as Array).append(int(data.call("add_box", Vector2(p.x, p.z), Vector2((float(r[1]) - float(r[0])) * 0.5 + 0.05, (float(r[3]) - float(r[2])) * 0.5 + 0.05),
				ang - float(c["fyaw"]), b.origin.y - SLAB - 1.0, b.origin.y)))


## 浮着的这块又被打掉
func sink(id: int) -> void:
	var c: Dictionary = cells[id]
	if int(c["st"]) != FLOAT:
		return
	for b: int in (c["fbox"] as Array):
		data.call("kill_box", b)
	c["fbox"] = []
	c["st"] = FALL
	c["t"] = 0.0
	c["v"] = Vector3.ZERO
	c["w"] = Vector3(randf_range(-0.5, 0.5), 0.0, randf_range(-0.5, 0.5))
	_chips(c, 4, 4.0)


func floats() -> Array[int]:
	var out: Array[int] = []
	for i in cells.size():
		if int(cells[i]["st"]) == FLOAT:
			out.append(i)
	return out


func node_pos(id: int) -> Vector3:
	return (cells[id]["node"] as Node3D).global_position
