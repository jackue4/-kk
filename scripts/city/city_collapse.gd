extends Node3D
## 涩谷关卡：一栋楼断口以上整体坍塌（city_world.gd 的 _start_collapse 建）。
## 物理是「可控」的：不走刚体，按时间曲线走 —— 先抖一下（0.3 秒）→ 往下沉（加速、有上限）+ 朝弱的那边慢慢倒（角度封顶），
## 沉到断口以下的部分由着色器丢掉（clip_y），看起来是一层层压进断口；断口一圈一直往外喷碎块、扬尘；
## 同时瓦砾堆从地里长出来（可踩的高度表 rubble_raise + 一堆方块）；12-09 晚起塌完 1 秒后瓦砾堆沉没删掉、断口封顶（city_world.collapse_done）。顶上的楼体扫到邻楼会把邻楼砸出坑（有冷却、有上限）。
## 故意不写 class_name：用 preload 引用。

const SH_BLDG := preload("res://shaders/city/city_bldg.gdshader")
const Cel := preload("res://scripts/city/city_cel.gd")

const SHAKE_T := 0.35
const G_EFF := 7.5
const V_MAX := 26.0

var world: Node3D
var bid := 0
var cut_y := 0.0
var top_y := 0.0
var weak := Vector2.ZERO

var _t := 0.0
var _drop := 0.0
var _vy := 0.0
var _tilt := 0.0
var _tilt_max := 0.0
var _axis := Vector3.RIGHT
var _pivot := Vector3.ZERO
var _h := 1.0
var _ext := Vector2.ONE          # 半宽 x / z
var _ctr := Vector2.ZERO
var _mi: Node3D
var _mats: Array[ShaderMaterial] = []
var _boards: MultiMeshInstance3D
var _heap: MultiMeshInstance3D
var _heap_h := 0.0
var _rub_t := 0.0
var _hit_t := 0.0
var _hits := 0
var _debris_acc := 0.0
var _dust_acc := 0.0
var _done := false
var _rng := RandomNumberGenerator.new()


## pos / nrm / uv2：完整网格里这栋楼的那几片；vmeshes：这栋楼断口以上已体素化的块现成的网格（整块的，着色器只留这栋楼的面），
## state：开塌这一刻的块状态图快照（完整那几片照它挖掉体素化了的块，之后别处再体素化也不影响正在倒的楼）
func build(pos: PackedVector3Array, nrm: PackedVector3Array, uv2: PackedVector2Array, vmeshes: Array, state: Texture2D) -> void:
	_rng.seed = bid * 7919 + 17
	var d: Object = world.get("d")
	var box: PackedInt32Array = d.get("b_box")
	var half: int = d.get("half")
	var x0 := float(box[bid * 4] - half)
	var z0 := float(box[bid * 4 + 1] - half)
	var x1 := float(box[bid * 4 + 2] - half + 1)
	var z1 := float(box[bid * 4 + 3] - half + 1)
	_ctr = Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5)
	_ext = Vector2((x1 - x0) * 0.5, (z1 - z0) * 0.5)
	_h = maxf(top_y - cut_y, 1.0)
	# 往弱的一边倒：支点在断口那一层、弱边的边上；越偏、越细高倒得越多
	var wd := Vector3(weak.x, 0.0, weak.y)
	var asym := clampf(weak.length() / maxf(minf(_ext.x, _ext.y), 2.0), 0.0, 1.0)
	if wd.length() < 0.01:
		wd = Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))
		asym = 0.05
	wd = wd.normalized()
	var slender := clampf(_h / maxf(_ext.x + _ext.y, 4.0), 0.3, 3.0)
	_tilt_max = deg_to_rad(lerpf(3.0, 30.0, asym) * clampf(slender * 0.6, 0.4, 1.3))
	_axis = Vector3.UP.cross(wd).normalized()
	var edge := Vector2(wd.x * _ext.x, wd.z * _ext.y)
	_pivot = Vector3(_ctr.x + edge.x * 0.8, cut_y, _ctr.y + edge.y * 0.8)
	position = _pivot
	_mi = Node3D.new()
	_mi.position = -_pivot
	add_child(_mi)
	var bmat: ShaderMaterial = (world.get("mat_bldg") as ShaderMaterial).duplicate() as ShaderMaterial
	bmat.set_shader_parameter("body_cut", cut_y)
	if state != null:
		bmat.set_shader_parameter("cstate", state)
	_mats.append(bmat)
	if not pos.is_empty():
		var am := ArrayMesh.new()
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = bmat
		_mi.add_child(mi)
	if not vmeshes.is_empty():
		var vmat: ShaderMaterial = (world.get("mat_vox") as ShaderMaterial).duplicate() as ShaderMaterial
		vmat.set_shader_parameter("body_cut", cut_y)
		vmat.set_shader_parameter("body_bid", bid)
		_mats.append(vmat)
		for vm: Mesh in vmeshes:
			var mi2 := MeshInstance3D.new()
			mi2.mesh = vm
			mi2.material_override = vmat
			_mi.add_child(mi2)
	# 挂在这栋楼断口以上的广告牌跟着一起倒
	var props: Node = world.get("props")
	if props != null:
		var mm: MultiMesh = props.call("take_boards", bid, cut_y, _pivot)
		if mm != null and mm.instance_count > 0:
			_boards = MultiMeshInstance3D.new()
			_boards.multimesh = mm
			_boards.material_override = (props.get("board_mat") as ShaderMaterial).duplicate()
			_boards.position = -_pivot
			add_child(_boards)
	_heap_h = clampf(_h * 0.2, 2.0, 22.0)
	_build_heap()
	_shake_cam(0.35)
	print("[city] 坍塌 楼 %d：断口 %.1f 米、塌下 %.1f 米、倾倒上限 %.0f°" % [bid, cut_y, _h, rad_to_deg(_tilt_max)])


func _process(dt: float) -> void:
	if _done:
		return
	dt = minf(dt, 1.0 / 20.0)
	_t += dt
	var d: Object = world.get("d")
	if _t < SHAKE_T:
		# 先抖：断口处的碎块先崩出来
		var j := 0.12 * (1.0 - _t / SHAKE_T)
		_mi.position = -_pivot + Vector3(_rng.randf_range(-j, j), _rng.randf_range(-j, j) * 0.5, _rng.randf_range(-j, j))
		_spew(dt, 2.0)
		return
	_mi.position = -_pivot
	var tt := _t - SHAKE_T
	_vy = minf(_vy + G_EFF * dt, V_MAX)
	_drop += _vy * dt
	# 倒：前面慢、后面快（像真的失稳），封顶
	var k := clampf(_drop / _h, 0.0, 1.0)
	_tilt = _tilt_max * pow(clampf(tt / maxf(sqrt(_h) * 0.9, 1.5), 0.0, 1.0), 1.6)
	var tr := Transform3D(Basis(_axis, _tilt), _pivot + Vector3(0.0, -_drop, 0.0))
	transform = tr
	for m: ShaderMaterial in _mats:
		m.set_shader_parameter("clip_y", cut_y - 0.3)
		m.set_shader_parameter("dust", clampf(k * 0.7, 0.0, 0.55))
	if _boards != null:
		(_boards.material_override as ShaderMaterial).set_shader_parameter("clip_y", cut_y - 0.3)
	_spew(dt, 1.0 + _vy / 6.0)
	# 瓦砾：按塌下去多少往上长
	_rub_t -= dt
	if _rub_t <= 0.0:
		_rub_t = 0.2
		world.call("rubble_raise", bid, cut_y, k, _heap_h)
	if _heap != null:
		_heap.position.y = lerpf(-_heap_h * 1.05, 0.0, clampf(k * 1.15, 0.0, 1.0))
	# 顶上扫到邻楼：砸坑（连锁），最多 6 下
	_hit_t -= dt
	if _hit_t <= 0.0 and _hits < 6 and _tilt > deg_to_rad(6.0):
		_hit_t = 0.25
		var tip := tr * (Vector3(_ctr.x, top_y, _ctr.y) - _pivot)
		for off: Vector3 in [Vector3.ZERO, Vector3(_ext.x, 0, 0), Vector3(-_ext.x, 0, 0), Vector3(0, 0, _ext.y), Vector3(0, 0, -_ext.y)]:
			var p := tr * (Vector3(_ctr.x, top_y - 4.0, _ctr.y) + off - _pivot)
			var b2: int = d.call("bid_at", p.x, p.z)
			if b2 != 0 and b2 != bid and bool(world.call("solid_box_at", p)):
				world.call("blast", p, 6.5, 1.2, (p - tip).normalized(), {"chain": true})
				_hits += 1
				break
	if _drop > _h + 1.5 or _t > 14.0:
		_finish()


## 断口一圈往外喷碎块 + 扬尘。rate 越大喷得越多
func _spew(dt: float, rate: float) -> void:
	var deb: Node = world.get("debris")
	if deb == null:
		return
	var per := (_ext.x + _ext.y) * 4.0
	_debris_acc += dt * rate * clampf(per * 0.35, 8.0, 60.0)
	_dust_acc += dt * rate * clampf(per * 0.08, 2.0, 14.0)
	var d: Object = world.get("d")
	var col: Color = (d.get("b_col") as PackedColorArray)[bid]
	var style := int((d.get("b_style") as PackedByteArray)[bid])
	while _debris_acc >= 1.0:
		_debris_acc -= 1.0
		var p := _edge_point()
		var out := Vector3(p.x - _ctr.x, 0.0, p.z - _ctr.y).normalized()
		var v := out * _rng.randf_range(3.0, 11.0) + Vector3(0, _rng.randf_range(1.0, 7.0), 0)
		var glass := (style == 0 or style == 2 or style == 4) and _rng.randf() < 0.45
		var sz := _rng.randf_range(0.4, 1.6)
		var c := col if _rng.randf() < 0.5 else Color(0.62, 0.6, 0.57).lerp(col, 0.2)
		if glass:
			deb.call("piece", p, v, Vector3(sz * 1.2, 0.06, sz * 0.8), Color(0.55, 0.7, 0.8), true)
		else:
			deb.call("piece", p, v, Vector3(sz, sz * _rng.randf_range(0.5, 1.0), sz * _rng.randf_range(0.6, 1.1)), c, false)
	while _dust_acc >= 1.0:
		_dust_acc -= 1.0
		var p2 := _edge_point()
		var out2 := Vector3(p2.x - _ctr.x, 0.0, p2.z - _ctr.y).normalized()
		deb.call("dust", p2 + Vector3(0, 1.0, 0), out2 * _rng.randf_range(2.0, 6.0) + Vector3(0, _rng.randf_range(0.5, 2.5), 0),
				_rng.randf_range(4.0, 9.0) * clampf(per / 120.0, 0.7, 2.0), _rng.randf_range(3.5, 6.5))


func _edge_point() -> Vector3:
	var side := _rng.randi() % 4
	var u := _rng.randf_range(-1.0, 1.0)
	var p := _ctr
	match side:
		0: p += Vector2(_ext.x, u * _ext.y)
		1: p += Vector2(-_ext.x, u * _ext.y)
		2: p += Vector2(u * _ext.x, _ext.y)
		_: p += Vector2(u * _ext.x, -_ext.y)
	return Vector3(p.x, cut_y + _rng.randf_range(0.0, 1.5), p.y)


## 瓦砾堆的方块：按最终的堆形摆好，整堆从地下往上升（k 越大越高）
func _build_heap() -> void:
	var d: Object = world.get("d")
	var half: int = d.get("half")
	var box: PackedInt32Array = d.get("b_box")
	var col: Color = (d.get("b_col") as PackedColorArray)[bid]
	var x0 := box[bid * 4] - half - 4
	var z0 := box[bid * 4 + 1] - half - 4
	var x1 := box[bid * 4 + 2] - half + 5
	var z1 := box[bid * 4 + 3] - half + 5
	var cxm := float(x0 + x1) * 0.5
	var czm := float(z0 + z1) * 0.5
	var rx := maxf(float(x1 - x0) * 0.5, 2.0)
	var rz := maxf(float(z1 - z0) * 0.5, 2.0)
	var xs: Array[Transform3D] = []
	var cs: Array[Color] = []
	var step := 1.3 if (x1 - x0) * (z1 - z0) < 2500 else 1.8
	var z := float(z0)
	while z < float(z1):
		var x := float(x0)
		while x < float(x1):
			var px := x + _rng.randf_range(0.0, step)
			var pz := z + _rng.randf_range(0.0, step)
			var inside := int(d.call("bid_px", int(floor(px)) + half, int(floor(pz)) + half)) == bid
			var other := int(d.call("bid_px", int(floor(px)) + half, int(floor(pz)) + half))
			if not inside and other != 0:
				x += step
				continue
			var dd := Vector2((px - cxm) / rx, (pz - czm) / rz).length()
			var f := clampf(1.0 - dd * 0.85, 0.0, 1.0)
			if not inside:
				f *= 0.45
			if f <= 0.02:
				x += step
				continue
			var ground: float = d.call("height", px, pz)
			var base := maxf(ground, cut_y) if inside else ground
			var hh := _heap_h * pow(f, 0.7) * _rng.randf_range(0.75, 1.25)
			var layers := clampi(int(hh / 1.6) + 1, 1, 4)
			for l in layers:
				var s := _rng.randf_range(0.8, 2.6) * (1.0 if inside else 0.75)
				var y := base + hh * (1.0 - float(l) / float(layers)) - s * 0.3
				var b := Basis.from_euler(Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0, TAU), _rng.randf_range(-0.6, 0.6)))
				b = b.scaled_local(Vector3(s, s * _rng.randf_range(0.35, 0.8), s * _rng.randf_range(0.6, 1.2)))
				xs.append(Transform3D(b, Vector3(px, y, pz)))
				var r := _rng.randf()
				var c := col.darkened(_rng.randf_range(0.0, 0.3)) if r < 0.4 else Color(0.6, 0.58, 0.55).darkened(_rng.randf_range(0.0, 0.35))
				if r > 0.93:
					c = Color(0.35, 0.33, 0.3)
				cs.append(c)
			x += step
		z += step
	if xs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	mm.mesh = bm
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
		mm.set_instance_color(i, cs[i])
	_heap = MultiMeshInstance3D.new()
	_heap.multimesh = mm
	_heap.material_override = Cel.flat(Color(1.0, 1.0, 1.0), {"vcol": true})
	_heap.position.y = -_heap_h * 1.05
	_heap.name = "Rubble%d" % bid
	# 瓦砾堆不跟着坍塌体动：挂到城市下面
	world.add_child.call_deferred(_heap)


func _finish() -> void:
	_done = true
	world.call("rubble_raise", bid, cut_y, 1.0, _heap_h)
	if _heap != null:
		_heap.position.y = 0.0
	# 断口封顶 + 瓦砾堆 1 秒后沉没删掉（city_world.collapse_done）
	world.call("collapse_done", bid, cut_y, _heap, _heap_h)
	# 收尾：落地那一下的地面尘浪
	var deb: Node = world.get("debris")
	if deb != null:
		var n := int(clampf((_ext.x + _ext.y) * 0.5, 8.0, 40.0))
		for i in n:
			var a := TAU * float(i) / float(n)
			var dir := Vector3(cos(a), 0.0, sin(a))
			var p := Vector3(_ctr.x, cut_y + 1.0, _ctr.y) + dir * Vector3(_ext.x, 0, _ext.y).length() * 0.6
			deb.call("dust", p, dir * _rng.randf_range(8.0, 16.0) + Vector3(0, 0.6, 0), _rng.randf_range(7.0, 12.0), _rng.randf_range(5.0, 8.0))
	_shake_cam(0.25)
	queue_free()


func _shake_cam(k: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var rig := cam.get_parent()
	var dist := cam.global_position.distance_to(Vector3(_ctr.x, cut_y, _ctr.y))
	var f := clampf(1.0 - dist / 400.0, 0.0, 1.0) * clampf(_h / 60.0, 0.4, 1.5)
	if rig != null and rig.has_method("add_trauma") and f > 0.02:
		rig.call("add_trauma", k * f)
