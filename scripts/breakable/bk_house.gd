extends Node3D
## 可破坏建筑 · 现成组件：方块搭的房子 / 墙（2026-12-14 FL-01）。接口约定见 scripts/breakable/bk.gd。
## 一格一格的方块搭出空心房子（四面墙 + 平屋顶 + 门洞 + 窗），或者一整块实心墙；自带碰撞（一格一个盒子），
## 挨打的那一片方块没掉、掉出碎块；底下撑不住了 / 剩得太少整栋塌掉；可以设多久以后自己长回来。
## 用法（关卡脚本里）：
##     const BkHouse := preload("res://scripts/breakable/bk_house.gd")
##     var h := BkHouse.new()
##     h.setup({"dims": Vector3i(8, 5, 6), "cell": 1.0, "tough": 0.8, "respawn": 8.0})   # 都可以不给
##     h.position = Vector3(12.0, 0.0, -20.0)      # 原点 = 底面正中
##     add_child(h)                                 # 进树自动登记到 Bk，出树自动撤
## setup 的表：
##   dims    几格 × 几格 × 几格（宽 高 深）       cell   一格多大（米）
##   solid   true = 实心（整块墙 / 柱子）；默认空心房子（四面墙 + 屋顶，正面留门洞）
##   tough   要多大的力度才打得坏（飞行撞击的力度见 fl_tune.gd 的 TIERS.ram：0.85 ~ 2.3；技能爆破一般 1 左右）
##   respawn 挨打后多少秒自己复原（0 = 不复原）
##   wall / roof / trim / glass   四种方块的颜色
##   collide false = 不建碰撞（只当布景，照样能被打坏）
## 故意不写 class_name：用 preload 引用。

const Bk := preload("res://scripts/breakable/bk.gd")
const Destruct := preload("res://scripts/destruct.gd")
const Sfx := preload("res://scripts/sfx.gd")

signal smashed(cells: int)      # 被打掉了几格
signal collapsed()              # 整栋塌了
signal restored()               # 复原了

var dims := Vector3i(8, 5, 6)
var cell := 1.0
var solid := false
var tough := 0.8
var respawn := 0.0
var collide := true
var wall := Color(0.93, 0.9, 0.84)
var roof := Color(0.86, 0.36, 0.3)
var trim := Color(0.55, 0.6, 0.68)
var glass := Color(0.45, 0.78, 0.95)

var total := 0                  # 一共几格
var left := 0                   # 还剩几格
var hits := 0                   # 挨了几下（自检看）

var _idx := {}                  # Vector3i → 第几个实例
var _pos := PackedVector3Array()
var _col := PackedColorArray()
var _key: Array[Vector3i] = []
var _gone := PackedByteArray()
var _shapes: Array[CollisionShape3D] = []
var _mm: MultiMesh
var _base_n := 0                # 底下两层原来有几格
var _dead := false
var _heal := -1.0               # 复原倒计时（< 0 = 没在等）


func setup(o: Dictionary) -> Node3D:
	for k: String in ["dims", "cell", "solid", "tough", "respawn", "collide", "wall", "roof", "trim", "glass"]:
		if o.has(k):
			set(k, o[k])
	return self


func _ready() -> void:
	_build()
	Bk.add(self)


func _exit_tree() -> void:
	Bk.remove(self)


func bk_alive() -> bool:
	return not _dead and left > 0


## 这一格的中心（本地坐标；原点 = 底面正中）
func _center(c: Vector3i) -> Vector3:
	return Vector3((float(c.x) - float(dims.x - 1) * 0.5) * cell, (float(c.y) + 0.5) * cell, (float(c.z) - float(dims.z - 1) * 0.5) * cell)


func _cell_at(p: Vector3) -> Vector3i:
	return Vector3i(int(floor(p.x / cell + float(dims.x) * 0.5)), int(floor(p.y / cell)), int(floor(p.z / cell + float(dims.z) * 0.5)))


func _filled(c: Vector3i) -> bool:
	if solid:
		return true
	if c.y == dims.y - 1:
		return true      # 屋顶
	var edge_x := c.x == 0 or c.x == dims.x - 1
	var edge_z := c.z == 0 or c.z == dims.z - 1
	if not (edge_x or edge_z):
		return false
	# 正面（+Z）正中留一个两格宽、两格高的门洞
	if c.z == dims.z - 1 and c.y < 2 and dims.x >= 4 and absi(c.x * 2 - (dims.x - 1)) <= 1:
		return false
	return true


func _color(c: Vector3i) -> Color:
	if solid:
		return trim if (c.x + c.y + c.z) % 5 == 0 else wall
	if c.y == dims.y - 1:
		return roof
	if c.y == dims.y - 2 or c.y == 0:
		return trim
	var along := c.x if (c.z == 0 or c.z == dims.z - 1) else c.z
	if c.y % 3 == 2 and along % 3 == 1:
		return glass
	return wall


func _build() -> void:
	for y in dims.y:
		for z in dims.z:
			for x in dims.x:
				var c := Vector3i(x, y, z)
				if not _filled(c):
					continue
				_idx[c] = _key.size()
				_key.append(c)
				_pos.append(_center(c))
				_col.append(_color(c))
				if y < 2:
					_base_n += 1
	total = _key.size()
	left = total
	_gone.resize(total)
	_gone.fill(0)
	var box := BoxMesh.new()
	box.size = Vector3.ONE * cell
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = box
	_mm.instance_count = total
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Blocks"
	mmi.multimesh = _mm
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	# 贴到镜头跟前的那几格用抖动点阵淡掉：镜头擦着 / 钻过房子时不会被一整面墙色糊住
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	mat.distance_fade_min_distance = 1.0
	mat.distance_fade_max_distance = 3.0
	mat.roughness = 0.9
	mmi.material_override = mat
	add_child(mmi)
	var body: StaticBody3D = null
	var shape: BoxShape3D = null
	if collide:
		body = StaticBody3D.new()
		body.name = "Body"
		add_child(body)
		shape = BoxShape3D.new()
		shape.size = Vector3.ONE * cell
	for i in total:
		_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _pos[i]))
		_mm.set_instance_color(i, MeshLib.vcol(_col[i]))
		if body != null:
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.position = _pos[i]
			body.add_child(cs)
			_shapes.append(cs)


func _size() -> Vector3:
	return Vector3(float(dims.x), float(dims.y), float(dims.z)) * cell


func _solid_local(p: Vector3) -> bool:
	var c := _cell_at(p)
	if not _idx.has(c):
		return false
	return _gone[int(_idx[c])] == 0


# ---------- Bk 约定的三个方法 ----------

func bk_hit(a: Vector3, b: Vector3, body_r: float) -> Vector3:
	if _dead:
		return Vector3.INF
	var inv := global_transform.affine_inverse()
	var la := inv * a
	var lb := inv * b
	var half := _size() * 0.5
	var lo := Vector3(-half.x - body_r, -body_r, -half.z - body_r)
	var hi := Vector3(half.x + body_r, half.y * 2.0 + body_r, half.z + body_r)
	if maxf(la.x, lb.x) < lo.x or minf(la.x, lb.x) > hi.x or maxf(la.y, lb.y) < lo.y or minf(la.y, lb.y) > hi.y \
			or maxf(la.z, lb.z) < lo.z or minf(la.z, lb.z) > hi.z:
		return Vector3.INF
	var d := lb - la
	var ln := d.length()
	if ln < 1e-4:
		return a if _solid_local(la) else Vector3.INF
	var dn := d / ln
	var side := dn.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	var up := side.cross(dn)
	var rr := body_r * 0.75
	var step := cell * 0.45
	var s := 0.0
	while s <= ln + 0.001:
		var p := la + dn * s
		if _solid_local(p) or _solid_local(p + up * rr) or _solid_local(p - up * rr) or _solid_local(p + side * rr) or _solid_local(p - side * rr):
			return global_transform * p
		s += step
	return Vector3.INF


func bk_smash(pos: Vector3, r: float, power: float, dir: Vector3, opts: Dictionary) -> bool:
	if _dead or left <= 0:
		return false
	var lp := global_transform.affine_inverse() * pos
	var half := _size() * 0.5
	if lp.x < -half.x - r or lp.x > half.x + r or lp.y < -r or lp.y > half.y * 2.0 + r or lp.z < -half.z - r or lp.z > half.z + r:
		return false
	var quiet := bool(opts.get("quiet", false))
	var c0 := _cell_at(lp - Vector3.ONE * r)
	var c1 := _cell_at(lp + Vector3.ONE * r)
	var hit_any := false
	var list: Array[int] = []
	for y in range(maxi(c0.y, 0), mini(c1.y, dims.y - 1) + 1):
		for z in range(maxi(c0.z, 0), mini(c1.z, dims.z - 1) + 1):
			for x in range(maxi(c0.x, 0), mini(c1.x, dims.x - 1) + 1):
				var c := Vector3i(x, y, z)
				if not _idx.has(c):
					continue
				var i := int(_idx[c])
				if _gone[i] != 0:
					continue
				# 洞的边缘按格子错开一点：不是一个光溜溜的圆
				var rr := r * (0.86 + 0.28 * float((x * 73 + y * 151 + z * 197) % 17) / 16.0)
				if _pos[i].distance_to(lp) <= rr:
					hit_any = true
					list.append(i)
	if not hit_any:
		return false
	hits += 1
	if power < tough:
		# 力度不够：只掉点灰
		if not quiet:
			Vfx.dust(pos, 5, 3.0, 0.7)
		return false
	_remove(list, pos, dir, quiet, 14)
	smashed.emit(list.size())
	if respawn > 0.0:
		_heal = respawn
	_check_collapse(dir, quiet)
	return true


# ---------- 内部 ----------

func _remove(list: Array[int], pos: Vector3, dir: Vector3, quiet: bool, budget: int) -> void:
	var cols: Array = []
	for i in list:
		_gone[i] = 1
		left -= 1
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), _pos[i]))
		if i < _shapes.size():
			_shapes[i].set_deferred("disabled", true)
		if cols.size() < 6:
			cols.append(_col[i])
	if quiet or cols.is_empty():
		return
	var f := Destruct.fx()
	if f != null:
		var n := clampi(list.size(), 4, budget)
		if Vfx.lite:
			n = maxi(n / 2, 3)
		f.burst(pos - Vector3(0.0, 0.3, 0.0), dir, cols, n, 9.0 + 5.0 * minf(float(list.size()) / 12.0, 1.0), cell * 0.75, cell * 1.2)
	Vfx.dust(pos, 6 if Vfx.lite else 10, 5.0, 1.0)
	Sfx.play_at("brk_concrete_s", pos, -5.0, 0.9 + randf() * 0.2, 18.0, 120.0)


## 底下两层剩不到四成半、或者整栋剩不到四成：撑不住，整栋塌
func _check_collapse(dir: Vector3, quiet: bool) -> void:
	if _dead or left <= 0 or solid:
		if left <= 0:
			_dead = true
		return
	var base_left := 0
	for i in total:
		if _gone[i] == 0 and _key[i].y < 2:
			base_left += 1
	if float(left) >= float(total) * 0.4 and float(base_left) >= float(_base_n) * 0.45:
		return
	var rest: Array[int] = []
	for i in total:
		if _gone[i] == 0:
			rest.append(i)
	var mid := global_transform * Vector3(0.0, float(dims.y) * cell * 0.5, 0.0)
	_remove(rest, mid, dir * 0.4, quiet, 26)
	_dead = true
	if not quiet:
		var foot := global_transform * Vector3.ZERO
		Vfx.dust(foot + Vector3(0.0, 0.2, 0.0), 10 if Vfx.lite else 20, 7.0, 1.6)
		Sfx.play_at("brk_collapse", mid, -2.0, 1.0, 30.0, 200.0)
	collapsed.emit()


func _process(dt: float) -> void:
	if _heal < 0.0:
		return
	_heal -= dt
	if _heal <= 0.0:
		_heal = -1.0
		restore()


## 立刻复原（教学 / 自检重来一遍时也调）
func restore() -> void:
	for i in total:
		if _gone[i] != 0:
			_gone[i] = 0
			_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _pos[i]))
			if i < _shapes.size():
				_shapes[i].set_deferred("disabled", false)
	left = total
	_dead = false
	_heal = -1.0
	restored.emit()
