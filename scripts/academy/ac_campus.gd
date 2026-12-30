extends Node3D
## 超能学院大厅的实景（2026-12-11）：把 _tasks/academy/build.py 烘好的模型（assets/academy/campus.bin.gz + campus.json）摆进场景，
## 加上树 / 云 / 远城 / 浮岛这些实例化的，和会动的（超能核心、天环、门里的转环、无人机、飞艇、钟塔的指针）。
## 还管一份高度表 / 实心格（grid.bin.gz）：ground() / solid() 给 ac_hall.gd 走路用。
## 不依赖主城脚本：自检看图可以单独挂（_tasks/academy/view.gd）。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const DIR := "res://assets/academy/"
const SH := preload("res://shaders/academy/ac_build.gdshader")
const VOID := -999.0

# 主脚本在大厅入树当帧就放玩家，不能等纯表现的分帧任务。
signal terrain_ready
signal visuals_ready
var visuals_built := false
# 总开关与单项对照需共用PF-109b 的取值。
var _baseline := PerfFlags.baseline("PF-109b")

# 烘焙器按构件连续写入。离线取各区的顶点、索引结束位置（不含），省去网页逐三角形分桶。
# 主楼按台基、西东侧、后沿、正楼、两翼塔、钟塔分；地面按底面、北南西东围沿、广场分。
# 只在整三角形之间切，且两侧不共用顶点。重烘后须用探针复核分界和精度。
const CAMPUS_CRC := 0xacd90a2b
const REGIONS := {
	"main": [Vector2i(282, 432), Vector2i(6909, 18564), Vector2i(13536, 36696),
			Vector2i(20048, 54792), Vector2i(32605, 74727), Vector2i(44913, 96219),
			Vector2i(57221, 117711), Vector2i(66497, 139113)],
	"ground": [Vector2i(338, 984), Vector2i(24422, 37110), Vector2i(48490, 73212),
			Vector2i(70658, 106464), Vector2i(92826, 139716), Vector2i(96228, 148092)],
}
# 着色器用取整后的窗格参数做亮灯哈希，量化会换色；台基、铺地和擂台长缝也要保留原精度。
const FULL_PRECISION := ["main", "main_4", "main_5", "main_6", "wings", "gate1", "gate2",
		"ground", "ground_5", "arena"]
const CHANNELS := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV,
		Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX]
const STRIDES := [12, 12, 8, 8, 16, 4]
const SLICE_US := 3500

# 单条压缩流不能跳读。只给解压器喂一小段，跨通道的剩余输出保留在环形缓冲内。
class MeshStream:
	var file: FileAccess
	var gzip := StreamPeerGZIP.new()
	var pending := PackedByteArray()
	var offset := 0
	var tree: SceneTree
	var submitted := 0
	var slice := SLICE_US
	var most := 2
	var deadline := Time.get_ticks_usec() + SLICE_US

	# 解压、索引平移和上传共用一份时间片，超时后从当前通道续做。
	func checkpoint() -> void:
		if tree != null and (submitted >= most or Time.get_ticks_usec() >= deadline):
			await tree.process_frame
			submitted = 0
			deadline = Time.get_ticks_usec() + slice

	func read_bytes(count: int) -> PackedByteArray:
		var out := PackedByteArray()
		while out.size() < count:
			await checkpoint()
			if gzip.get_available_bytes() == 0:
				if pending.is_empty():
					pending = file.get_buffer(32768)
				if pending.is_empty():
					break
				var sent := gzip.put_partial_data(pending)
				if sent[0] != OK or (sent[1] == 0 and gzip.get_available_bytes() == 0):
					break
				pending = pending.slice(int(sent[1]))
			var n := mini(count - out.size(), gzip.get_available_bytes())
			if n > 0:
				out.append_array(gzip.get_data(n)[1])
		offset += out.size()
		return out

	func read_channel(arr: Array, ch: int, start: Vector2i, end: Vector2i) -> bool:
		var slot: int = CHANNELS[ch]
		var size := end - start
		var count: int = (size.y if slot == Mesh.ARRAY_INDEX else size.x) * STRIDES[ch]
		var bytes := await read_bytes(count)
		if bytes.size() != count:
			return false
		match slot:
			Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL:
				arr[slot] = bytes.to_vector3_array()
			Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2:
				arr[slot] = bytes.to_vector2_array()
			Mesh.ARRAY_COLOR:
				arr[slot] = bytes.to_color_array()
			Mesh.ARRAY_INDEX:
				# 引擎入口收 32 位数组，提交时按局部顶点数自动选 16 位。
				var idx := bytes.to_int32_array()
				bytes = PackedByteArray()
				if start.x > 0:
					for base in range(0, idx.size(), 2048):
						await checkpoint()
						for j in range(base, mini(base + 2048, idx.size())):
							idx[j] -= start.x
				arr[slot] = idx
		return true


var mobile := false
var data: Dictionary = {}
var info: Dictionary = {}
var gates: Array = []
var gate_nodes: Array[Node3D] = []
var mat: ShaderMaterial
var mat_tree: ShaderMaterial
var night_mats: Array[ShaderMaterial] = []      # 还有哪些材质要跟着夜色变（招牌、门面、光斑：ac_deco.gd 登记）
var night := 0.0
var hour := 10.0

var _meshes: Dictionary = {}
var _stream: MeshStream
var _noise: NoiseTexture2D
var _hb := PackedByteArray()      # 高度（int16 厘米）
var _sb := PackedByteArray()      # 实心顶
var _gx0 := 0.0
var _gz0 := 0.0
var _gs := 0.5
var _gw := 0
var _gh := 0
var _t := 0.0
var _rotors: Array[Node3D] = []
var _core: Array[Node3D] = []
var _core_x: Node3D
var _halos: Array[Node3D] = []
var _drones: Array[Node3D] = []
var blimp: Node3D
var _clouds: Array[Node3D] = []
var _hand_h: Array[Node3D] = []
var _hand_m: Array[Node3D] = []


# 独立看图脚本按同步接口使用；大厅只等栅格，网格留给黑场逐帧提交。
func setup(is_mobile: bool, sliced := false) -> void:
	mobile = is_mobile
	var js: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "campus.json"))
	if typeof(js) != TYPE_DICTIONARY:
		push_error("[学院] 读不到 campus.json")
		return
	data = js
	info = data["info"]
	gates = data["gates"]
	var gd: Dictionary = data["grid"]
	_gx0 = float(gd["x0"])
	_gz0 = float(gd["z0"])
	_gs = float(gd["s"])
	_gw = int(gd["w"])
	_gh = int(gd["h"])
	# 高度和实心各占两个字节，按已知大小解压，切完就释放临时副本。
	var packed := FileAccess.get_file_as_bytes(DIR + "grid.bin.gz")
	var gb := packed.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP) if _baseline else packed.decompress(_gw * _gh * 4, FileAccess.COMPRESSION_GZIP)
	if gb.size() != _gw * _gh * 4:
		push_error("[学院] 高度与实心栅格长度错误")
		return
	_hb = gb.slice(0, _gw * _gh * 2)
	_sb = gb.slice(_gw * _gh * 2)
	if not _baseline:
		gb = PackedByteArray()
	terrain_ready.emit()
	_noise = NoiseTexture2D.new()
	_noise.width = 256
	_noise.height = 256
	_noise.seamless = true
	_noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.02
	fn.fractal_octaves = 3
	fn.seed = 11
	_noise.noise = fn
	mat = _mk_mat()
	mat_tree = _mk_mat()
	mat_tree.set_shader_parameter("sway", 1.0)
	var gs: Dictionary = data["groups"]
	var raw := PackedByteArray()
	var stream := MeshStream.new()
	_stream = stream
	var regions := {}
	if _baseline:
		raw = FileAccess.get_file_as_bytes(DIR + "campus.bin.gz").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		for nm: String in gs:
			_meshes[nm] = _mk_mesh(raw, gs[nm]["o"])
	else:
		stream.file = FileAccess.open(DIR + "campus.bin.gz", FileAccess.READ)
		if stream.file == null or stream.gzip.start_decompression(false, 131072) != OK:
			push_error("[学院] 无法读取校园网格")
			return
		# 用文件尾的校验码识别烘焙版本，避免重烘后套用旧切点导致索引越界。
		stream.file.seek_end(-8)
		if stream.file.get_32() == CAMPUS_CRC:
			regions = REGIONS
		else:
			push_warning("[学院] 网格已重烘，请更新分区表；本次按原组保真加载")
		stream.file.seek(0)
		# 门饰和飞艇当帧就要引用节点；保留同一网格资源，稍后填入表面。
		for nm: String in gs:
			_meshes[nm] = ArrayMesh.new()
	for nm: String in ["ground", "hull", "main", "wings", "south", "west", "east", "core", "props", "arena"]:
		var parts: Array = regions.get(nm, [])
		for i in maxi(1, parts.size()):
			var key := _part_name(nm, i)
			if i > 0:
				_meshes[key] = ArrayMesh.new()
			var mi := _put(key)
			if nm == "hull" or nm == "ground" or (mobile and nm == "props"):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_gates()
	_build_core()
	_build_halo()
	var clock_jobs := _build_clock()
	if _baseline:
		_build_trees()
	_build_islets()
	if _baseline:
		_build_clouds()
	_build_flyers()
	set_night(0.0)
	if _baseline:
		_finish_visuals()
	else:
		_fill_meshes(stream, regions, clock_jobs, sliced)


## PF-182：画面整个被开机页盖着时调，每帧多建一些。K20 上按平时的小份要拖十几秒
func hurry() -> void:
	if _stream != null and not visuals_built:
		_stream.slice = 40000
		_stream.most = 99


func _part_name(nm: String, i: int) -> String:
	return nm if i == 0 else "%s_%d" % [nm, i]


func _finish_visuals() -> void:
	visuals_built = true
	_stream = null
	visuals_ready.emit()


func _fill_meshes(stream: MeshStream, regions: Dictionary, clock_jobs: Array[Callable], sliced: bool) -> void:
	var gs: Dictionary = data["groups"]
	var names := gs.keys()
	# JSON 对象的键顺序不作保证，流式读取必须按文件偏移走。
	names.sort_custom(func(a: String, b: String) -> bool: return gs[a]["o"][0][0] < gs[b]["o"][0][0])
	if sliced:
		stream.tree = get_tree()
		# 避开同帧的装饰、主角和界面初始化。
		await get_tree().process_frame
		stream.deadline = Time.get_ticks_usec() + SLICE_US
	for nm: String in names:
		var g: Dictionary = gs[nm]
		var ends: Array = regions.get(nm, [Vector2i(int(g["n"]), int(g["t"]) * 3)])
		var arrays: Array[Array] = []
		for i in ends.size():
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arrays.append(arr)
		# 各通道依次到达，按分区直接转最终数组；读到末尾的索引即交网格，不留整组字节。
		for ch in CHANNELS.size():
			if stream.offset != int(g["o"][ch][0]):
				push_error("[学院] 网格偏移错误：" + nm)
				return
			var start := Vector2i.ZERO
			for i in ends.size():
				var end: Vector2i = ends[i]
				if not await stream.read_channel(arrays[i], ch, start, end):
					push_error("[学院] 网格通道不完整：" + nm)
					return
				if CHANNELS[ch] == Mesh.ARRAY_INDEX:
					await stream.checkpoint()
					var key := _part_name(nm, i)
					var flags := 0 if regions.is_empty() or key in FULL_PRECISION else Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
					mesh(key).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays[i], [], {}, flags)
					arrays[i].clear()
					stream.submitted += 1
				start = end
	stream.gzip.clear()
	stream.file.close()
	# 多实例的包围盒依赖网格，等树和云有表面再创建。
	await stream.checkpoint()
	_build_trees()
	await stream.checkpoint()
	_build_clouds()
	for job in clock_jobs:
		await stream.checkpoint()
		job.call()
		stream.submitted += 1
	_finish_visuals()


func noise_tex() -> Texture2D:
	return _noise


func _mk_mat() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH
	m.set_shader_parameter("noise_tex", _noise)
	return m


func _mk_mesh(raw: PackedByteArray, ofs: Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var b: Array[PackedByteArray] = []
	for o: Array in ofs:
		b.append(raw.slice(int(o[0]), int(o[0]) + int(o[1])))
	arr[Mesh.ARRAY_VERTEX] = b[0].to_vector3_array()
	arr[Mesh.ARRAY_NORMAL] = b[1].to_vector3_array()
	arr[Mesh.ARRAY_TEX_UV] = b[2].to_vector2_array()
	arr[Mesh.ARRAY_TEX_UV2] = b[3].to_vector2_array()
	arr[Mesh.ARRAY_COLOR] = b[4].to_color_array()
	arr[Mesh.ARRAY_INDEX] = b[5].to_int32_array()
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


func mesh(nm: String) -> ArrayMesh:
	return _meshes.get(nm)


func _put(nm: String, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "M_" + nm
	mi.mesh = _meshes[nm]
	mi.material_override = mat
	(parent if parent != null else self).add_child(mi)
	return mi


func _build_gates() -> void:
	var gi := 0
	for d: Dictionary in gates:
		var n := Node3D.new()
		n.name = "Gate_" + str(d["id"])
		n.position = Vector3(float(d["x"]), 0.0, float(d["z"]))
		n.rotation.y = float(d["yaw"])
		add_child(n)
		gate_nodes.append(n)
		_put("gate%d" % gi, n)
		var r := Node3D.new()
		r.position = Vector3(0.0, float(data["gate"]["c"]), 0.0)
		n.add_child(r)
		var rm := _put("rotor%d" % gi, r)
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rotors.append(r)
		gi += 1


func _build_core() -> void:
	var c: Array = info["core"]
	for nm: String in ["core_a", "core_b", "core_c"]:
		var p := Node3D.new()
		p.position = Vector3(float(c[0]), float(c[1]), float(c[2]))
		add_child(p)
		_put(nm, p)
		_core.append(p)
	_core_x = Node3D.new()
	_core_x.position = Vector3(float(c[0]), float(c[1]), float(c[2]))
	add_child(_core_x)
	_put("core_x", _core_x)


func _build_halo() -> void:
	var h: Array = info["halo"]
	for nm: String in ["halo_a", "halo_b"]:
		var p := Node3D.new()
		p.position = Vector3(float(h[0]), float(h[1]) + (0.0 if nm == "halo_a" else 3.2), float(h[2]))
		add_child(p)
		_put(nm, p).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halos.append(p)


# ---- 钟塔四面的钟：走的是大厅自己的时辰 ----
func _build_clock() -> Array[Callable]:
	# 四面钟只差节点变换，共用盘面和两根指针，避免同帧提交十二次。
	var jobs: Array[Callable] = []
	var parts: Array[ArrayMesh] = []
	var c: Dictionary = info["clock"]
	var r := float(c["r"])
	for k in 4:
		var f := Node3D.new()
		var a := TAU * float(k) / 4.0
		f.position = Vector3(float(c["x"]) + sin(a) * float(c["off"]), float(c["y"]), float(c["z"]) + cos(a) * float(c["off"]))
		f.rotation.y = a
		add_child(f)
		var dial := MeshInstance3D.new()
		dial.mesh = _clock_part(r, 0, parts, jobs)
		dial.material_override = mat
		dial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.add_child(dial)
		for hm in 2:
			var hd := MeshInstance3D.new()
			hd.mesh = _clock_part(r, hm + 1, parts, jobs)
			hd.material_override = mat
			hd.position.z = 0.20 + 0.08 * float(hm)
			hd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			f.add_child(hd)
			if hm == 0:
				_hand_h.append(hd)
			else:
				_hand_m.append(hd)
	return jobs


func _clock_part(r: float, i: int, parts: Array[ArrayMesh], jobs: Array[Callable]) -> ArrayMesh:
	if not _baseline and i < parts.size():
		return parts[i]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if i == 0:
		_clk_disc(st, r, 0.0, Color("2747a8"), 0.0)
		_clk_disc(st, r * 0.93, 0.06, Color("f4f8ff"), 4.0, 1.0)
		for tick in 12:
			var big := tick % 3 == 0
			_clk_bar(st, TAU * float(tick) / 12.0, r * (0.66 if big else 0.74), r * 0.86, r * (0.055 if big else 0.028), 0.13, Color("2747a8") if big else Color("7c97d8"))
	elif i == 1:
		_clk_bar(st, 0.0, -r * 0.12, r * 0.50, r * 0.06, 0.0, Color("1b2a63"))
	else:
		_clk_bar(st, 0.0, -r * 0.16, r * 0.76, r * 0.036, 0.0, Color("ff4fa3"))
		_clk_disc(st, r * 0.07, 0.04, Color("ff4fa3"), 0.0)
	if _baseline:
		return st.commit()
	var target := ArrayMesh.new()
	parts.append(target)
	jobs.append(func() -> void: st.commit(target))
	return target


func _clk_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, kind: float, prm := 0.0) -> void:
	for p: Vector3 in [a, b, c]:
		st.set_normal(Vector3(0, 0, 1))
		st.set_color(col)
		st.set_uv(Vector2.ZERO)
		st.set_uv2(Vector2(kind, prm))
		st.add_vertex(p)


## 朝 +z 的圆（Godot 正面 = 看过去顺时针）
func _clk_disc(st: SurfaceTool, r: float, z: float, c: Color, kind: float, prm := 0.0) -> void:
	var n := 40
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		_clk_tri(st, Vector3(0, 0, z), Vector3(sin(a0) * r, cos(a0) * r, z), Vector3(sin(a1) * r, cos(a1) * r, z), c, kind, prm)


func _clk_bar(st: SurfaceTool, ang: float, r0: float, r1: float, hw: float, z: float, c: Color) -> void:
	var d := Vector3(sin(ang), cos(ang), 0.0)
	var s := Vector3(cos(ang), -sin(ang), 0.0)
	var o := Vector3(0, 0, z)
	var lo_l := d * r0 - s * hw + o
	var lo_r := d * r0 + s * hw + o
	var hi_r := d * r1 + s * hw * 0.7 + o
	var hi_l := d * r1 - s * hw * 0.7 + o
	_clk_tri(st, lo_l, hi_l, hi_r, c, 0.0)
	_clk_tri(st, lo_l, hi_r, lo_r, c, 0.0)


# ---- 树 ----
func _build_trees() -> void:
	var ts: Array = data["trees"]
	var pal: Array = [[Color("ffb9d6"), Color("ffc9e0"), Color("ffa8cb"), Color("ffd3e6")], [Color("8fdc7a"), Color("7ccf86"), Color("a5e07c")]]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _meshes["tree"]
	mm.instance_count = ts.size()
	var i := 0
	for t: Array in ts:
		var b := Basis(Vector3.UP, float(t[4])).scaled(Vector3.ONE * float(t[3]))
		mm.set_instance_transform(i, Transform3D(b, Vector3(float(t[0]), float(t[1]), float(t[2]))))
		var cs: Array = pal[int(t[5])]
		mm.set_instance_color(i, cs[i % cs.size()])
		i += 1
	var mi := MultiMeshInstance3D.new()
	mi.name = "Trees"
	mi.multimesh = mm
	mi.material_override = mat_tree
	add_child(mi)


# ---- 远处：浮岛、云（2026-12-11 用户：「远处的房子干掉，太密密麻麻」——原来一圈一百多栋的天际线拆了，浮岛 8 → 4）----
func _build_islets() -> void:
	var isl: Array = [[-330.0, 4.0, -300.0, 1.5], [350.0, 26.0, -330.0, 1.9], [-380.0, -34.0, 120.0, 1.6], [370.0, -22.0, 180.0, 1.4]]
	for p: Array in isl:
		var mi := _put("islet")
		mi.position = Vector3(p[0], p[1], p[2])
		mi.rotation.y = float(p[0]) * 0.7
		mi.scale = Vector3.ONE * float(p[3])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# 云：岛底下一圈、远处一圈，各自慢慢转
	for ring in 2:
		for v in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _meshes["cloud%d" % v]
			var n := 11 if ring == 0 else 13
			mm.instance_count = n
			for i in n:
				var a := TAU * (float(i) + 0.5 * float(v) + rng.randf_range(-0.2, 0.2)) / float(n)
				var r := rng.randf_range(240.0, 360.0) if ring == 0 else rng.randf_range(520.0, 720.0)
				var y := rng.randf_range(-70.0, -34.0) if ring == 0 else rng.randf_range(-95.0, -62.0)
				var s := rng.randf_range(17.0, 34.0) if ring == 0 else rng.randf_range(60.0, 95.0)
				var b := Basis(Vector3.UP, -a + rng.randf_range(-0.3, 0.3)).scaled(Vector3(s * 1.25, s * 0.72, s))
				mm.set_instance_transform(i, Transform3D(b, Vector3(sin(a) * r, y, -cos(a) * r)))
			var mi := MultiMeshInstance3D.new()
			mi.name = "Clouds"
			mi.multimesh = mm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_clouds.append(mi)


func _build_flyers() -> void:
	for i in 5:
		var n := Node3D.new()
		add_child(n)
		var mi := _put("drone", n)
		mi.scale = Vector3.ONE * 1.15
		_drones.append(n)
	blimp = Node3D.new()
	add_child(blimp)
	_put("blimp", blimp)


func set_night(n: float) -> void:
	night = n
	for m: ShaderMaterial in [mat, mat_tree]:
		m.set_shader_parameter("night", n)
	for m: ShaderMaterial in night_mats:
		m.set_shader_parameter("night", n)


## 天色变了：玻璃里映的天、远城的雾色跟着换（ac_daynight.gd 叫）
func set_sky(hi: Color, lo: Color, far: Color, sea: Color) -> void:
	mat.set_shader_parameter("sky_hi", Vector3(hi.r, hi.g, hi.b))
	mat.set_shader_parameter("sky_lo", Vector3(lo.r, lo.g, lo.b))
	mat.set_shader_parameter("far_tint", Vector3(far.r, far.g, far.b))
	mat.set_shader_parameter("sea_tint", Vector3(sea.r, sea.g, sea.b))


func _process(dt: float) -> void:
	if data.is_empty() or not is_visible_in_tree():
		return
	_t += dt
	var i := 0
	for r: Node3D in _rotors:
		r.rotation.z = _t * (0.35 if i % 2 == 0 else -0.35)
		i += 1
	if _core.size() == 3:
		_core[0].rotation = Vector3(1.2 + 0.15 * sin(_t * 0.5), _t * 0.35, 0.0)
		_core[1].rotation = Vector3(0.4, -_t * 0.5, 0.7)
		_core[2].rotation = Vector3(_t * 0.7, 0.6, 0.3)
		_core_x.rotation.y = _t * 0.6
		_core_x.position.y = float(info["core"][1]) + 0.25 * sin(_t * 1.1)
	if _halos.size() == 2:
		_halos[0].rotation.y = _t * 0.06
		_halos[1].rotation.y = -_t * 0.045
		_halos[0].rotation.x = 0.05 * sin(_t * 0.3)
		_halos[1].rotation.z = 0.06 * sin(_t * 0.23 + 1.0)
	for k in _clouds.size():
		_clouds[k].rotation.y = _t * (0.0030 if k < 2 else 0.0012)
	for k in _drones.size():
		var a := _t * (0.16 + 0.03 * float(k)) * (1.0 if k % 2 == 0 else -1.0) + float(k) * 1.4
		var rr := 18.0 + 5.0 * float(k)
		var p := Vector3(sin(a) * rr, 8.5 + float(k) * 1.3 + 0.5 * sin(_t * 1.3 + float(k)), cos(a) * rr * 0.8 + 4.0)
		var v := p - _drones[k].position
		_drones[k].position = p
		if Vector2(v.x, v.z).length_squared() > 1e-6:
			_drones[k].rotation.y = atan2(v.x, v.z)
	if blimp != null:
		var a2 := _t * 0.018 + 2.2
		blimp.position = Vector3(sin(a2) * 150.0, 50.0 + 1.5 * sin(_t * 0.2), cos(a2) * 140.0 - 20.0)
		blimp.rotation.y = a2
	var hh := fposmod(hour, 12.0)
	for h: Node3D in _hand_h:
		h.rotation.z = -TAU * hh / 12.0
	for h: Node3D in _hand_m:
		h.rotation.z = -TAU * fposmod(hour, 1.0)


# ====================================================================
#  走路用的高度表
# ====================================================================
func in_grid(x: float, z: float) -> bool:
	return x > _gx0 and z > _gz0 and x < _gx0 + float(_gw) * _gs and z < _gz0 + float(_gh) * _gs


func ground_raw(x: float, z: float) -> float:
	var ix := floori((x - _gx0) / _gs)
	var iz := floori((z - _gz0) / _gs)
	if ix < 0 or iz < 0 or ix >= _gw or iz >= _gh:
		return VOID
	return float(_hb.decode_s16((iz * _gw + ix) * 2)) * 0.01


## 地面高：斜坡 / 浅台阶按四角插值（走上去是顺的），高低差大的（台地边、岛边）取最近那格
func ground(x: float, z: float) -> float:
	var fx := (x - _gx0) / _gs - 0.5
	var fz := (z - _gz0) / _gs - 0.5
	var ix := floori(fx)
	var iz := floori(fz)
	if ix < 0 or iz < 0 or ix >= _gw - 1 or iz >= _gh - 1:
		return ground_raw(x, z)
	var k := (iz * _gw + ix) * 2
	var a := float(_hb.decode_s16(k)) * 0.01
	var b := float(_hb.decode_s16(k + 2)) * 0.01
	var c := float(_hb.decode_s16(k + _gw * 2)) * 0.01
	var d := float(_hb.decode_s16(k + _gw * 2 + 2)) * 0.01
	if maxf(maxf(a, b), maxf(c, d)) - minf(minf(a, b), minf(c, d)) > 1.1:
		return ground_raw(x, z)
	var u := fx - float(ix)
	var v := fz - float(iz)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v)


## 实心东西的顶（0 = 空的）
func solid(x: float, z: float) -> float:
	var ix := floori((x - _gx0) / _gs)
	var iz := floori((z - _gz0) / _gs)
	if ix < 0 or iz < 0 or ix >= _gw or iz >= _gh:
		return 0.0
	return float(_sb.decode_s16((iz * _gw + ix) * 2)) * 0.01
