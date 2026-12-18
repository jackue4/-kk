extends MultiMeshInstance3D
## 死亡碎裂 + 消融：把角色按当前姿势拆成一块块小方块（体素角色直接取体素格，2x2x2 合成一块；
## 木人桩这类基本体网格按体积采样），先从命中点向外扫一道"裂纹光"，扫到哪块哪块就崩开、受重力落地弹跳，
## 随后逐块消融——方块被噪声边缘一点点吃掉，边缘烧成亮色，残块褪成灰烬并微微上飘，最后整堆消失。
## CPU 逐块模拟，用真实时间推进（同 voxel_debris.gd），活跃块共用分档预算。
## 故意不写 class_name：用 preload 引用。

const SHADER := preload("res://shaders/voxel_dissolve.gdshader")
const Sfx := preload("res://scripts/sfx.gd")
const GRAV := 20.0
const MAX_DT := 1.0 / 30.0
const WAVE := 0.11          # 裂纹波每米的延迟（秒）

# 低档与地形碎块池取同级数量；桌面留出连续群杀余量，单个碎裂初始最多用四分之一。
const MAX_CUBES_DESKTOP := 384
const MAX_CUBES_LITE := 96
const MIN_CUBES_DESKTOP := 4
const MIN_CUBES_LITE := 2
const IDLE_PER_SIZE := 4
const MAX_EDGE_MATERIALS := 16

static var _mesh: BoxMesh
static var _active := 0     # 调用方仍按同时存在的碎裂节点数合块
static var _active_cubes := 0
static var _running: Array[Callable] = []
static var _idle_meshes: Dictionary[int, Array] = {}
static var _edge_materials: Dictionary[Color, ShaderMaterial] = {}

var floor_y := 0.0
var edge := Color(1.0, 0.45, 0.2)

var _rest: Array[Transform3D] = []
var _col := PackedColorArray()
var _p := PackedVector3Array()
var _v := PackedVector3Array()
var _w := PackedVector3Array()
var _q: Array[Basis] = []
var _s := PackedFloat32Array()
var _delay := PackedFloat32Array()
var _melt := PackedFloat32Array()
var _mdur := PackedFloat32Array()
var _seed := PackedFloat32Array()
var _landed := PackedByteArray()
var _t := 0.0
var _chips := 0
var _embers := 0
var _melt_at := 0.0
var _center := Vector3.ZERO


static func active() -> int:
	return _active


static func cube_mesh() -> BoxMesh:
	if _mesh == null:
		_mesh = BoxMesh.new()
		_mesh.size = Vector3.ONE
	return _mesh


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2000.0, -50.0, -2000.0), Vector3(4000.0, 200.0, 4000.0))


static func _take_mesh(count: int) -> MultiMesh:
	# 容量按二次幂分桶，复用时只改可见区，避免实例数小幅变化就重分配缓冲。
	var capacity := 1
	while capacity < count:
		capacity *= 2
	var idle: Array = _idle_meshes.get(capacity, [])
	if not idle.is_empty():
		return idle.pop_back() as MultiMesh
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = cube_mesh()
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	return mm


func _release_mesh() -> void:
	var mm := multimesh
	if mm == null:
		return
	_active_cubes -= mm.visible_instance_count
	_running.erase(_retire)
	# 先从旧实例摘下再回池，避免同帧重用时旧节点也绘制新一批方块。
	multimesh = null
	mm.visible_instance_count = 0
	var idle: Array = _idle_meshes.get(mm.instance_count, [])
	if idle.size() < IDLE_PER_SIZE:
		idle.append(mm)
		_idle_meshes[mm.instance_count] = idle


func _retire() -> void:
	_release_mesh()
	queue_free()


func _enter_tree() -> void:
	_active += 1


func _exit_tree() -> void:
	_active -= 1
	_release_mesh()


static func cube_budget() -> int:
	return MAX_CUBES_LITE if Vfx.lite else MAX_CUBES_DESKTOP


static func _allowance() -> int:
	# 随剩余额度按比例收粗，给之后的死亡预留空间；满额时给新碎裂保留少量反馈。
	var minimum := MIN_CUBES_LITE if Vfx.lite else MIN_CUBES_DESKTOP
	return maxi(minimum, floori(float(cube_budget() - _active_cubes) * 0.25))


func add_cube(xf: Transform3D, size: float, color: Color) -> void:
	_rest.append(Transform3D(xf.basis.orthonormalized(), xf.origin))
	_s.append(size)
	_col.append(color)


## 体素角色：src 下所有带 vox_cells 元数据（见 voxel_hero.gd 的 _part）的可见网格，按 group^3 合块
func collect_voxels(src: Node3D, group := 2) -> void:
	for n in src.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.has_meta("vox_cells") or not mi.is_visible_in_tree():
			continue
		var cells: Dictionary = mi.get_meta("vox_cells")
		var unit: float = mi.get_meta("vox_unit")
		var pivot: Vector3 = mi.get_meta("vox_pivot")
		var xf := mi.global_transform
		var sc := xf.basis.get_scale().x
		var chunks := {}
		for k: Vector3i in cells:
			var ck := Vector3i(floori(k.x / float(group)), floori(k.y / float(group)), floori(k.z / float(group)))
			if not chunks.has(ck):
				chunks[ck] = [Vector3.ZERO, 0, cells[k]]
			var e: Array = chunks[ck]
			e[0] += Vector3(k) + Vector3(0.5, 0.5, 0.5)
			e[1] += 1
		var full := float(group * group * group)
		for ck: Vector3i in chunks:
			var e: Array = chunks[ck]
			var cnt: int = e[1]
			var local: Vector3 = (e[0] as Vector3) / float(cnt) - pivot
			var size := unit * group * sc * clampf(pow(float(cnt) / full, 0.33), 0.55, 1.0) * 0.93
			add_cube(Transform3D(xf.basis, xf * (local * unit)), size, e[2])


## 基本体网格（胶囊 / 球 / 圆柱 / 圆环 / 其它按包围盒）：在体积内按 cell 网格采样
func collect_volume(mi: MeshInstance3D, color: Color, cell: float) -> void:
	var mesh := mi.mesh
	if mesh == null:
		return
	var box := mesh.get_aabb()
	var xf := mi.global_transform
	# 包围盒可能远比模型大，先限制三重循环的候选格。低档保留最多两倍候选，入场时再合半。
	var limit := _allowance() * (2 if Vfx.lite else 1)
	cell = maxf(cell, 0.01)
	var coarse_cell := _capped_cell(box.size, cell, limit)
	var grid := _grid_size(box.size, coarse_cell)
	var spacing := Vector3.ONE * cell if coarse_cell == cell else box.size / Vector3(grid)
	var before := _rest.size()
	for ix in grid.x:
		for iy in grid.y:
			for iz in grid.z:
				var p := box.position + Vector3(ix + 0.5, iy + 0.5, iz + 0.5) * spacing
				if _inside(mesh, p):
					add_cube(Transform3D(xf.basis, xf * p), coarse_cell * 0.92, color)
	if _rest.size() == before:
		# 粗格有时完全错过细圆环，至少留一块；圆环中心是空的，取环身中径。
		var p := box.get_center()
		if mesh is TorusMesh:
			var torus := mesh as TorusMesh
			p.x += (torus.inner_radius + torus.outer_radius) * 0.5
		add_cube(Transform3D(xf.basis, xf * p), coarse_cell * 0.92, color)


static func _grid_size(span: Vector3, cell: float) -> Vector3i:
	return Vector3i((span / cell).ceil().max(Vector3.ONE))


static func _capped_cell(span: Vector3, cell: float, limit: int) -> float:
	var dims := (span / cell).ceil().max(Vector3.ONE)
	var count := dims.x * dims.y * dims.z
	while count > float(limit):
		# 细长包围盒的取整误差比立方体大，至少增长一成以免在同样格数上反复试。
		cell *= maxf(1.1, pow(count / float(limit), 1.0 / 3.0))
		dims = (span / cell).ceil().max(Vector3.ONE)
		count = dims.x * dims.y * dims.z
	return cell


static func _inside(mesh: Mesh, p: Vector3) -> bool:
	if mesh is CapsuleMesh:
		var c := mesh as CapsuleMesh
		var hy := maxf(c.height * 0.5 - c.radius, 0.0)
		var q := Vector3(p.x, clampf(p.y, -hy, hy), p.z)
		return p.distance_to(q) <= c.radius
	if mesh is SphereMesh:
		var s := mesh as SphereMesh
		return Vector3(p.x / s.radius, p.y / (s.height * 0.5), p.z / s.radius).length() <= 1.0
	if mesh is CylinderMesh:
		var cy := mesh as CylinderMesh
		var u := clampf(p.y / cy.height + 0.5, 0.0, 1.0)
		return Vector2(p.x, p.z).length() <= lerpf(cy.bottom_radius, cy.top_radius, u)
	if mesh is TorusMesh:
		var t := mesh as TorusMesh
		var mid := (t.inner_radius + t.outer_radius) * 0.5
		var r := (t.outer_radius - t.inner_radius) * 0.5
		return Vector2(Vector2(p.x, p.z).length() - mid, p.y).length() <= r
	return true


func _merge_cubes(limit: int) -> void:
	if _rest.size() <= limit:
		return
	# 多个部件和额外方块也要合算。按空间邻近合块，保留原色与姿势，并按体积加权确定中心。
	var low := _rest[0].origin
	var high := low
	for xf: Transform3D in _rest:
		low = low.min(xf.origin)
		high = high.max(xf.origin)
	var span := high - low
	var cell := _capped_cell(span, maxf(span.length() / float(limit), 0.01), limit)
	var last := _grid_size(span, cell) - Vector3i.ONE
	var cells := {}
	for i in _rest.size():
		var xf := _rest[i]
		var key := Vector3i(((xf.origin - low) / cell).floor()).clamp(Vector3i.ZERO, last)
		if not cells.has(key):
			cells[key] = [xf.basis, _col[i], Vector3.ZERO, 0.0]
		var entry: Array = cells[key]
		var volume := maxf(_s[i] * _s[i] * _s[i], 1e-9)
		entry[2] += xf.origin * volume
		entry[3] += volume
	_rest.clear()
	_s.clear()
	_col.clear()
	for entry: Array in cells.values():
		add_cube(Transform3D(entry[0], entry[2] / entry[3]), pow(entry[3], 1.0 / 3.0), entry[1])


## 开始碎裂：hit 为命中点（裂纹波从这里扫开），dir 为冲击方向，power 冲击强度
func start(hit: Vector3, dir: Vector3, power := 1.0) -> void:
	if _rest.is_empty():
		queue_free()
		return
	var limit := _allowance()
	if Vfx.lite:
		limit = mini(limit, maxi(1, floori(float(_rest.size()) * 0.5)))
	_merge_cubes(limit)
	var n := _rest.size()
	# 满额时提前结束最早的一批，立即归还额度，让当前死亡仍然可见。
	while _active_cubes + n > cube_budget():
		_running[0].call()
	multimesh = _take_mesh(n)
	_active_cubes += n
	_running.append(_retire)
	_p.resize(n)
	_v.resize(n)
	_w.resize(n)
	_q.resize(n)
	_delay.resize(n)
	_melt.resize(n)
	_mdur.resize(n)
	_seed.resize(n)
	_landed.resize(n)
	_center = Vector3.ZERO
	for i in n:
		_center += _rest[i].origin
	_center /= maxf(float(n), 1.0)
	var d := Vector3(dir.x, 0.0, dir.z)
	d = d.normalized() if d.length_squared() > 1e-4 else Vector3.ZERO
	_melt_at = INF
	for i in n:
		var p := _rest[i].origin
		_p[i] = p
		_q[i] = _rest[i].basis
		var hd := p.distance_to(hit)
		_delay[i] = hd * WAVE + randf() * 0.03
		var out := Vector3(p.x - _center.x, 0.0, p.z - _center.z)
		out = out.normalized() if out.length_squared() > 1e-4 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		var near := 1.0 / (1.0 + hd * 1.5)
		_v[i] = (out * randf_range(0.6, 2.4) + d * randf_range(0.8, 3.2) * (0.6 + near)) * power \
				+ Vector3.UP * randf_range(0.3, 2.6) * power
		_w[i] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(3.0, 11.0)
		_melt[i] = _delay[i] + randf_range(0.6, 1.15) + clampf(p.y - floor_y, 0.0, 2.5) * 0.12
		_mdur[i] = randf_range(0.5, 0.85)
		_melt_at = minf(_melt_at, _melt[i])
		_seed[i] = randf()
		_landed[i] = 0
		multimesh.set_instance_color(i, MeshLib.vcol(_col[i]))
	mat_edge(edge)
	multimesh.visible_instance_count = n
	_step(0.0)


func mat_edge(c: Color) -> void:
	# 消融进度、裂纹和种子走实例数据；边色相同即可共享材质，避免互相染色。
	var m: ShaderMaterial = _edge_materials.get(c)
	if m == null:
		if _edge_materials.size() >= MAX_EDGE_MATERIALS:
			_edge_materials.erase(_edge_materials.keys()[0])
		m = ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("edge_color", c)
		_edge_materials[c] = m
	material_override = m


func _process(dt: float) -> void:
	# 已交还容量的碎裂可能还在等帧末删除，不能再写其他节点借出的缓冲。
	if multimesh != null:
		_step(minf(dt, MAX_DT))


func _step(dt: float) -> void:
	_t += dt
	var alive := false
	for i in _p.size():
		var m := clampf((_t - _melt[i]) / _mdur[i], 0.0, 1.0)
		if m >= 1.0:
			multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), _p[i]))
			continue
		alive = true
		var size := _s[i]
		var crack := 0.0
		var since := _t - _delay[i]
		if since < 0.0:
			# 还没崩开：原位不动，裂纹光快到时先亮起来
			crack = smoothstep(-0.12, 0.0, since)
			multimesh.set_instance_transform(i, Transform3D(_q[i].scaled(Vector3.ONE * size), _p[i]))
			multimesh.set_instance_custom_data(i, Color(0.0, _seed[i], crack, 0.0))
			continue
		crack = 1.0 - smoothstep(0.0, 0.25, since)
		var v := _v[i]
		var w := _w[i]
		v.y -= GRAV * dt * (1.0 - m)
		if m > 0.0:
			# 消融中：速度散掉，往上飘一点
			var f := exp(-6.0 * dt)
			v = Vector3(v.x * f, lerpf(v.y, 0.7, 1.0 - exp(-5.0 * dt)), v.z * f)
		var p := _p[i] + v * dt
		var half := size * 0.5
		if p.y < floor_y + half:
			p.y = floor_y + half
			if v.y < -1.5 and _landed[i] < 2:
				v = Vector3(v.x * 0.55, -v.y * 0.32, v.z * 0.55)
				w *= 0.5
				_landed[i] += 1
				if _chips < 3:
					_chips += 1
					Sfx.play("chip", -11.0 - 3.0 * _chips, randf_range(0.8, 1.15))
			else:
				var f2 := exp(-10.0 * dt)
				v = Vector3(v.x * f2, maxf(v.y, 0.0), v.z * f2)
				w *= exp(-12.0 * dt)
		_p[i] = p
		_v[i] = v
		_w[i] = w
		var q := _q[i]
		var wl := w.length()
		if wl > 0.01 and dt > 0.0:
			q = q.rotated(w / wl, wl * dt).orthonormalized()
			_q[i] = q
		var k := 1.0 - 0.45 * m * m
		multimesh.set_instance_transform(i, Transform3D(q.scaled(Vector3.ONE * size * k), p))
		multimesh.set_instance_custom_data(i, Color(m, _seed[i], crack, 0.0))
	# 消融开始后，碎块堆上方飘起两拨余烬细丝
	if _embers < 2 and _t >= _melt_at + 0.15 + 0.35 * _embers:
		_embers += 1
		var c := Vector3(_center.x, floor_y + 0.35, _center.z)
		Vfx.ribbon_burst(c, Vector3.UP, edge, 7, 3.5, 55.0, 0.9, Vector3(0, 1.5, 0))
	if not alive:
		queue_free()
