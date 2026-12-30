extends Node3D
## TT-01 东京铁塔周围漂着的碎片（参考图：夜空里散着的红色碎晶、碎地块）。纯装饰，没有碰撞。
## 两种 MultiMesh：红色碎晶（4 种形状，各一个 MultiMesh）+ 碎地块（2 种形状）；动在着色器里（tt_shard：自转 + 上下浮，不闪）。
## INSTANCE_CUSTOM = (相位 0~1, 浮动幅度米, 自转速度 弧度/秒, 类型 0 碎晶 / 1 地块)
## 故意不写 class_name：用 preload 引用。

const SH := preload("res://shaders/tokyo_tower/tt_shard.gdshader")

var tri_count := 0
var n_shard := 0
var n_rock := 0


## c = 塔脚中心（地面）；ground_fn(x, z) -> 地面高；half_fn(y) -> 塔身离塔心的半宽（躲开塔身）
func build(c: Vector3, ground_fn: Callable, half_fn: Callable, mobile: bool, noise: Texture2D, srgb_in: bool) -> void:
	prepare(c, ground_fn, half_fn, mobile, noise, srgb_in)
	while not step_build():
		pass


# 分批生成六个源网格后才摆点，沿用原来的随机数调用顺序，避免不同帧率下碎晶位置变化。
var _rng := RandomNumberGenerator.new()
var _mat: ShaderMaterial
var _meshes: Array[ArrayMesh] = []
var _groups := [[], [], [], [], [], []]
var _next := 0
var _place: Callable


func prepare(c: Vector3, ground_fn: Callable, half_fn: Callable, mobile: bool, noise: Texture2D, srgb_in: bool) -> void:
	_rng.seed = 20261211
	_mat = ShaderMaterial.new()
	_mat.shader = SH
	_mat.set_shader_parameter("srgb_in", srgb_in)
	_mat.set_shader_parameter("noise_tex", noise)
	_place = _positions.bind(c, ground_fn, half_fn, mobile, _rng)


func step_build() -> bool:
	if _meshes.size() < 6:
		for _i in 2:
			var k := _meshes.size()
			_meshes.append(_shard_mesh(_rng, k) if k < 4 else _rock_mesh(_rng, k - 4))
		return false
	if _place.is_valid():
		_place.call()
		_place = Callable()
	for _i in 2:
		_add_mm(_meshes[_next], _groups[_next], _mat, "Shards%d" % _next if _next < 4 else "Rocks%d" % (_next - 4))
		_next += 1
	if _next < 6:
		return false
	_meshes.clear()
	_groups.clear()
	_mat = null
	return true


func _positions(c: Vector3, ground_fn: Callable, half_fn: Callable, mobile: bool, rng: RandomNumberGenerator) -> void:
	var ns := 120 if mobile else 230
	var nr := 16 if mobile else 30
	var lists: Array = _groups
	var rlists: Array = [_groups[4], _groups[5]]
	var tries := 0
	while n_shard < ns and tries < ns * 20:
		tries += 1
		# 多数围着铁塔（塔身中段最密），越往外越稀
		var y := 30.0 + pow(rng.randf(), 1.15) * 300.0
		var r := 36.0 + pow(rng.randf(), 1.7) * 430.0
		var a := rng.randf() * TAU
		var p := c + Vector3(cos(a) * r, y, sin(a) * r)
		if r < float(half_fn.call(y)) * 1.5 + 14.0:
			continue
		# 塔底是 Boss 场：场子上空 62 米以下不放碎片（巨像站起来别穿过去、也别挡镜头）
		if r < 96.0 and y < 62.0:
			continue
		var g := float(ground_fn.call(p.x, p.z))
		if p.y < g + 14.0:
			continue
		# 大小：多数 2~8 米，少数 12~26 米的大碎晶
		# 大碎晶离塔 90 米以外（别贴着展望台挡视线）
		var big := rng.randf() < 0.08 and r > 90.0
		var s := rng.randf_range(12.0, 26.0) if big else rng.randf_range(1.6, 8.0)
		var bas := Basis.from_euler(Vector3(rng.randf_range(-0.9, 0.9), rng.randf() * TAU, rng.randf_range(-0.9, 0.9)))
		bas = bas.scaled_local(Vector3(s, s * rng.randf_range(1.0, 1.9), s))
		var cu := Color(rng.randf(), rng.randf_range(0.6, 3.2), rng.randf_range(0.06, 0.32) * (1.0 if rng.randf() < 0.5 else -1.0), 0.0)
		(lists[rng.randi() % 4] as Array).append([Transform3D(bas, p), cu])
		n_shard += 1
	tries = 0
	while n_rock < nr and tries < nr * 30:
		tries += 1
		# 碎地块：低空（楼顶上方几十米）、离塔近一点，大块
		var y := rng.randf_range(30.0, 150.0)
		var r := 70.0 + pow(rng.randf(), 1.3) * 280.0
		var a := rng.randf() * TAU
		var p := c + Vector3(cos(a) * r, y, sin(a) * r)
		if r < float(half_fn.call(y)) * 1.5 + 20.0:
			continue
		if r < 108.0 and y < 70.0:
			continue
		var g := float(ground_fn.call(p.x, p.z))
		if p.y < g + 20.0:
			continue
		var s := rng.randf_range(7.0, 20.0)
		var bas := Basis.from_euler(Vector3(rng.randf_range(-0.25, 0.25), rng.randf() * TAU, rng.randf_range(-0.25, 0.25)))
		bas = bas.scaled_local(Vector3(s, s * rng.randf_range(0.7, 1.1), s * rng.randf_range(0.8, 1.2)))
		var cu := Color(rng.randf(), rng.randf_range(0.8, 2.6), rng.randf_range(0.03, 0.12) * (1.0 if rng.randf() < 0.5 else -1.0), 1.0)
		(rlists[rng.randi() % 2] as Array).append([Transform3D(bas, p), cu])
		n_rock += 1


# tt_shard 依赖 INSTANCE_CUSTOM，普通 QuadMesh 不能预热相同变体。镜头前借用一份实际网格和材质。
func warm(camera: Camera3D) -> void:
	if camera == null or get_child_count() == 0 or has_node("WarmShard"):
		return
	var src := get_child(0) as MultiMeshInstance3D
	if src == null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = src.multimesh.mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	mm.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 0.0))
	var sample := MultiMeshInstance3D.new()
	sample.name = "WarmShard"
	sample.multimesh = mm
	sample.material_override = src.material_override
	sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sample)
	sample.global_position = camera.global_position - camera.global_basis.z * 5.0
	# 第一次回调可能仍在本帧，第三次才移除，至少覆盖两轮绘制。退图时样本随本节点释放。
	for _i in 3:
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(sample):
			return
	sample.queue_free()


func _add_mm(mesh: ArrayMesh, items: Array, mat: Material, nm: String) -> void:
	if items.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		var it: Array = items[i]
		mm.set_instance_transform(i, it[0])
		mm.set_instance_custom_data(i, it[1])
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 40.0
	add_child(mi)
	tri_count += items.size() * mesh.get_faces().size() / 3


## 碎晶：上下两个尖、中间一圈 5~6 个点的不规则双锥（平面着色：每个三角形自己的法线）
func _shard_mesh(rng: RandomNumberGenerator, k: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 5 + (k % 2)
	var top := Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(0.9, 1.3), rng.randf_range(-0.15, 0.15))
	var bot := Vector3(rng.randf_range(-0.2, 0.2), -rng.randf_range(0.5, 0.9), rng.randf_range(-0.2, 0.2))
	var ring: Array[Vector3] = []
	for i in n:
		var a := TAU * float(i) / float(n) + rng.randf_range(-0.3, 0.3)
		var rr := rng.randf_range(0.18, 0.36) * (1.4 if i == 0 else 1.0)
		ring.append(Vector3(cos(a) * rr, rng.randf_range(-0.12, 0.18), sin(a) * rr * rng.randf_range(0.5, 1.0)))
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		_tri(st, top, b, a)
		_tri(st, bot, a, b)
	return st.commit()


## 碎地块：顶面是平的（一块碎路面）、下面收成尖（像从地里撕出来的）
func _rock_mesh(rng: RandomNumberGenerator, k: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 6 + k
	var top: Array[Vector3] = []
	var mid: Array[Vector3] = []
	for i in n:
		var a := TAU * float(i) / float(n) + rng.randf_range(-0.25, 0.25)
		var rr := rng.randf_range(0.42, 0.55)
		top.append(Vector3(cos(a) * rr, rng.randf_range(0.0, 0.05), sin(a) * rr))
		mid.append(Vector3(cos(a) * rr * 0.82, -rng.randf_range(0.22, 0.34), sin(a) * rr * 0.82))
	var c_top := Vector3(0, 0.03, 0)
	var tip := Vector3(rng.randf_range(-0.1, 0.1), -rng.randf_range(0.9, 1.2), rng.randf_range(-0.1, 0.1))
	for i in n:
		var j := (i + 1) % n
		_tri(st, c_top, top[i], top[j])
		_tri(st, top[i], mid[i], mid[j])
		_tri(st, top[i], mid[j], top[j])
		_tri(st, mid[i], tip, mid[j])
	return st.commit()


## 一个三角形，法线朝外（按三角形中心离原点的方向判断），Godot 正面 = 顺时针
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	var ctr := (a + b + c) / 3.0
	if n.dot(ctr) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	# 法线朝外时 (b-a)×(c-a) 和法线同向 = 逆时针；Godot 要顺时针，反过来出
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(c)
	st.set_normal(n)
	st.add_vertex(b)
