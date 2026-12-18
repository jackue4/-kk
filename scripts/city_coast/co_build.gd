extends Node3D
## 涩谷海岸（CO-01）· 视觉：地形网、路面、静态几何、成批的房子 / 树 / 小件、海、远景，列车和街车也挂在这里。
## 进图黑幕里分帧建。贴图层直接用 city_ext 那张表面图（ce_kit 载好的），新贴图在 content/map_shibuya/textures/co_*。
## 画面分档：手机档少画碎件、细节近一点才出现；高度和碰撞全在 co_data，不受影响。故意不写 class_name。

const CoData := preload("res://scripts/city_coast/co_data.gd")
const Kit := preload("res://scripts/city_ext/ce_kit.gd")
const Train := preload("res://scripts/city_coast/co_train.gd")
const Traffic := preload("res://scripts/city_coast/co_traffic.gd")
const SH_SURF := preload("res://shaders/city_coast/co_surf.gdshader")
const SH_LAND := preload("res://shaders/city_coast/co_land.gdshader")
const SH_ROAD := preload("res://shaders/city_coast/co_road.gdshader")
const SH_LEAF := preload("res://shaders/city_coast/co_leaf.gdshader")
const SH_SEA := preload("res://shaders/city_coast/co_sea.gdshader")

## 每种小件看得见多远（米）；没写的用 DEF_FAR。树团另有远景替身
const FAR := {"gpost": 130.0, "hazpost": 140.0, "bench": 140.0, "vending": 160.0, "vending2": 160.0, "planter": 130.0, "flowers": 150.0, "lantern": 320.0, "epole": 360.0,
	"parasol": 420.0, "signal": 320.0, "barrier_box": 200.0, "warnsign": 220.0, "sign40": 200.0, "signcurve": 220.0, "phonebox": 260.0, "lamp": 360.0, "rocks": 700.0, "car0": 500.0}
const DEF_FAR := 2400.0

var level: Node3D
var data: CoData
var mobile := false
var compat := false
var kit: RefCounted
var train: Node3D
var traffic: Node3D
var sea_mi: MeshInstance3D
var mat_surf: ShaderMaterial
var mat_tree: ShaderMaterial
var mat_city_tree: ShaderMaterial
var mat_tuft: ShaderMaterial
var mat_far: ShaderMaterial          # 只有手机档有
var mat_land: ShaderMaterial
var mat_road: ShaderMaterial
var mat_sea: ShaderMaterial
var protos := {}
var stats := {"tris": 0, "verts": 0, "nodes": 0}
var build_ms := 0.0
var _tree: SceneTree
var _t := 0
var _bars: Array = []            # 道口拦杆：[节点, 位置, 当前角]
var _wheel: Node3D
var _turb: Array[Node3D] = []


func _tex(rel: String) -> Texture2D:
	var c: Node = get_tree().root.get_node_or_null("Content")
	if c == null or not bool(c.call("is_ready", CoData.PACK)):
		return null
	return c.call("load_res", CoData.PACK, rel, "Texture2D") as Texture2D


func _step() -> void:
	if _tree != null and Time.get_ticks_usec() - _t > 14000:
		await _tree.process_frame
		_t = Time.get_ticks_usec()


func setup(lv: Node3D, sliced := false) -> void:
	level = lv
	name = "CityCoast"
	var t0 := Time.get_ticks_usec()
	_t = t0
	data = lv.get("coast")
	mobile = bool(lv.get("mobile"))
	compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_tree = get_tree() if sliced else null
	var ext: Node = lv.get("ext")
	kit = ext.get("kit") if ext != null else null
	if kit == null:
		kit = Kit.new(mobile, func(x: float, z: float) -> float: return float(lv.call("ground", x, z)))
		kit.set("st", _tree)
		await kit.call("load_tex")
	_materials()
	await _land()
	if mobile:
		_vista()
	await _statics()
	await _instances()
	_sea()
	_moving()
	await _city_trees()
	await _roofs()
	_tufts()
	train = Train.new()
	add_child(train)
	train.call("setup", self)
	traffic = Traffic.new()
	add_child(traffic)
	traffic.call("setup", self)
	data.close()
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[city-coast] 建好：%.0f ms，节点 %d，网格顶点 %d，三角形 %d，楼顶小件 %d（数据 %.0f ms）" % [build_ms, int(stats["nodes"]), int(stats["verts"]), int(stats["tris"]), int(stats.get("roof", 0)), data.load_ms])


func _materials() -> void:
	var noise: Texture2D = _noise()
	var base := func(sh: Shader) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("srgb_in", not compat)
		m.set_shader_parameter("surf", kit.get("_arr"))
		m.set_shader_parameter("alb", 0.90 if compat else 1.0)
		m.set_shader_parameter("noise", noise)
		return m
	mat_surf = base.call(SH_SURF)
	mat_surf.set_shader_parameter("signs", kit.get("_signs"))
	mat_surf.set_shader_parameter("signs2", _tex("textures/co_signs.webp"))
	mat_surf.set_shader_parameter("glow", 0.35)
	mat_tree = base.call(SH_LEAF)
	mat_tree.set_shader_parameter("leaf", _mip("textures/co_leaf.webp"))
	mat_tree.set_shader_parameter("sway", 0.0 if mobile else 0.06)
	mat_city_tree = mat_tree.duplicate()
	mat_city_tree.set_shader_parameter("sakura", 0.42)
	mat_tuft = mat_tree.duplicate()
	mat_tuft.set_shader_parameter("fade_at", TUFT_R * TUFT_CELL)
	mat_land = base.call(SH_LAND)
	mat_land.set_shader_parameter("zone", _tex("textures/co_land.png"))
	mat_land.set_shader_parameter("rock_t", _mip("textures/co_rock.webp"))
	mat_road = base.call(SH_ROAD)
	mat_sea = base.call(SH_SEA)
	mat_sea.set_shader_parameter("shore", _tex("textures/co_shore.png"))
	mat_sea.set_shader_parameter("sea", data.sea)


## 带多级缩略的版本（导入设置里没开缩略图，载入时补一遍）
func _mip(rel: String) -> Texture2D:
	var t := _tex(rel)
	var im: Image = t.get_image() if t != null else null
	if im == null:
		return t
	if im.is_compressed():
		im.decompress()
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


## 一张无缝的云状噪声（256²，建的时候算一次）：海、草、沙、路共用
func _noise() -> Texture2D:
	var fn := FastNoiseLite.new()
	fn.seed = 7
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.022
	fn.fractal_octaves = 3
	fn.fractal_gain = 0.45
	var im := fn.get_seamless_image(256, 256, false, false, 0.25)
	im.convert(Image.FORMAT_L8)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func _mesh(pos: PackedVector3Array, nrm: PackedVector3Array, idx: PackedInt32Array, uv := PackedVector2Array(), lay := PackedVector2Array(), col := PackedColorArray()) -> ArrayMesh:
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_NORMAL] = nrm
	a[Mesh.ARRAY_INDEX] = idx
	if not uv.is_empty():
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = lay
		a[Mesh.ARRAY_COLOR] = col      # 别用 CUSTOM0：网页档（gl_compatibility）的 8 位自定义通道只读得出红色
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _add(m: Mesh, mat: Material, nm: String, shadow: bool, v0 := 0.0, v1 := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow and not mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = v0
	mi.visibility_range_end = v1
	add_child(mi)
	stats["nodes"] += 1
	return mi


func _land() -> void:
	var near_r := 150.0 if mobile else 560.0
	for lod in 2:
		var nm := "land%d" % lod
		if lod == 0 and mobile and OS.get_cmdline_user_args().has("--co-land1"):
			continue
		var pos := data.block(nm + ".pos").to_vector3_array()
		var nrm := data.block(nm + ".nrm").to_vector3_array()
		var idx := data.block(nm + ".idx").to_int32_array()
		for t: Array in (data.head["tiles"] as Dictionary)[nm]:
			var m := _mesh(pos.slice(int(t[2]), int(t[2]) + int(t[3])), nrm.slice(int(t[2]), int(t[2]) + int(t[3])), idx.slice(int(t[4]), int(t[4]) + int(t[5])))
			var mi := _add(m, mat_land, "Land%d_%d_%d" % [lod, int(t[0]), int(t[1])], lod == 0, near_r if lod == 1 else 0.0, near_r if lod == 0 else 0.0)
			# 两档的距离按同一个中心算：包围盒统一成整格
			mi.custom_aabb = AABB(Vector3(float(t[0]) * 256.0, -10.0, float(t[1]) * 256.0), Vector3(256.0, 220.0, 256.0))
			if lod == 0:
				stats["verts"] += int(t[3])
				stats["tris"] += int(t[5]) / 3
			await _step()


## 手机档视距外的山、海岸和城市轮廓：一张网格、一次绘制（电脑视距够远，不用）
func _vista() -> void:
	var b := _block_mesh("vista")
	mat_far = ShaderMaterial.new()
	mat_far.shader = load("res://shaders/city_coast/co_far.gdshader")
	mat_far.set_shader_parameter("srgb_in", not compat)
	var mi := _add(_mesh(b[0], b[1], b[5], b[2], b[3], b[4]), mat_far, "Vista", false)
	mi.custom_aabb = AABB(Vector3(-2100, -20, -2100), Vector3(4200, 300, 4200))
	mi.extra_cull_margin = 16384.0


func _block_mesh(nm: String) -> Array:
	return [data.block(nm + ".pos").to_vector3_array(), data.block(nm + ".nrm").to_vector3_array(), data.block(nm + ".uv").to_vector2_array(),
		data.block(nm + ".lay").to_vector2_array(), data.block(nm + ".col").to_color_array(), data.block(nm + ".idx").to_int32_array()]


func _statics() -> void:
	for spec: Array in [["road", mat_road, false, 0.0], ["st", mat_surf, true, 0.0], ["det", mat_surf, false, 130.0 if mobile else 300.0], ["far", mat_surf, false, 0.0]]:
		var nm: String = spec[0]
		var b := _block_mesh(nm)
		for t: Array in (data.head["tiles"] as Dictionary)[nm]:
			var v0 := int(t[2])
			var v1 := v0 + int(t[3])
			var m := _mesh((b[0] as PackedVector3Array).slice(v0, v1), (b[1] as PackedVector3Array).slice(v0, v1), (b[5] as PackedInt32Array).slice(int(t[4]), int(t[4]) + int(t[5])),
				(b[2] as PackedVector2Array).slice(v0, v1), (b[3] as PackedVector2Array).slice(v0, v1), (b[4] as PackedColorArray).slice(v0, v1))
			_add(m, spec[1], "%s_%d_%d" % [nm, int(t[0]), int(t[1])], bool(spec[2]), 0.0, float(spec[3]) + (180.0 if float(spec[3]) > 0.0 else 0.0))
			stats["verts"] += int(t[3])
			stats["tris"] += int(t[5]) / 3
			await _step()


func proto(nm: String) -> ArrayMesh:
	if not protos.has(nm):
		var b := _block_mesh("p." + nm)
		protos[nm] = _mesh(b[0], b[1], b[5], b[2], b[3], b[4])
	return protos[nm]


func _instances() -> void:
	var inst: Dictionary = data.head["inst"]
	for nm: String in inst:
		var buf := data.block("i." + nm).to_float32_array()
		var tris := int(((data.head["protos"] as Dictionary)[nm] as Array)[1]) / 3
		var clump := nm.begins_with("clump")
		var big := clump or nm.begins_with("fclump")
		var veg := big or nm.begins_with("sakura") or nm.begins_with("tree") or nm == "pine" or nm == "palm" or nm == "flowers"
		var far := float(FAR.get(nm, DEF_FAR)) * (0.6 if mobile and FAR.has(nm) else 1.0)
		for c: Array in inst[nm]:
			var part := buf.slice(int(c[0]) * 16, (int(c[0]) + int(c[1])) * 16)
			var mid := (70.0 if mobile else 330.0) + 160.0
			if clump:
				_mm(proto("m" + nm if mobile else nm), part, mat_tree, nm, not mobile, 0.0, mid)      # 手机档用轻一半的灌木
				_mm(proto("f" + nm), part, mat_tree, nm + "_far", false, mid, 0.0)
			elif big:
				_mm(proto(nm), part, mat_tree, nm, false, 0.0, 0.0)
			else:
				_mm(proto(nm), part, mat_tree if veg else mat_surf, nm, not FAR.has(nm) or nm == "lamp", 0.0, 0.0 if far >= DEF_FAR else far + 160.0)
			stats["tris"] += tris * int(c[1])
			await _step()


func _mm(m: Mesh, buf: PackedFloat32Array, mat: Material, nm: String, shadow: bool, v0: float, v1: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = m
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow and not mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_begin = v0
	mi.visibility_range_end = v1
	if mat == mat_tree:
		mi.extra_cull_margin = 4.0
	add_child(mi)
	stats["nodes"] += 1


# ---------- 城里原有的行道树：整棵换成叶簇树（位置、大小、能不能被打掉都不变，只换网格和材质） ----------

func _city_trees() -> void:
	var props: Node = (level.get("world") as Node).get("props")
	if props == null:
		return
	var near: Variant = props.get("_tree_near")
	var list: Array = props.get_children()
	if near is MultiMeshInstance3D and not list.has(near):
		list.append(near)
	for ch: Node in list:
		if not (ch is MultiMeshInstance3D) or not (ch == near or String(ch.name) == "tree" or String(ch.name).begins_with("tree_")):
			continue
		var mi := ch as MultiMeshInstance3D
		if mi.multimesh == null or mi.multimesh.mesh == null:
			continue
		var big := mi.multimesh.mesh.get_faces().size() / 3 > 250
		mi.multimesh.mesh = proto("ctree" if big else "ctreel")
		mi.material_override = mat_city_tree
		mi.extra_cull_margin = 3.0
		await _step()


# ---------- 楼顶小件：只放在拆不掉的楼上（能拆的楼塌了小件会悬空），列车从楼顶上空过时有东西看 ----------

func _roofs() -> void:
	var d: Object = level.get("data")
	var top: PackedFloat32Array = d.get("b_top")
	var kinds: Array[String] = ["rf_ac", "rf_ac", "rf_tank", "rf_solar", "rf_garden", "rf_stair"]
	var out := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var step := 15.0
	var n := int(1900.0 / step)
	for j in n:
		for i in n:
			var x := -950.0 + (float(i) + rng.randf()) * step
			var z := -950.0 + (float(j) + rng.randf()) * step
			var kd: String = kinds[rng.randi() % kinds.size()]
			var turn := float(rng.randi() % 2) * PI * 0.5
			if mobile and rng.randf() < 0.4:
				continue
			var b: int = d.call("bid_at", x, z)
			if b == 0 or b >= top.size() or bool(d.call("is_core", b)):
				continue
			var ok := true
			for o: Vector2 in [Vector2(3.6, 3.0), Vector2(-3.6, 3.0), Vector2(3.6, -3.0), Vector2(-3.6, -3.0)]:
				if int(d.call("bid_at", x + o.x, z + o.y)) != b:
					ok = false
					break
			if not ok:
				continue
			var y: float = top[b]
			if absf(float((level.get("world") as Object).call("solid_h", x, z, y + 1.0)) - y) > 0.6:
				continue
			var key := Vector3i(int(floorf(x / 480.0)), int(floorf(z / 480.0)), kinds.find(kd))
			var arr: PackedFloat32Array = out.get(key, PackedFloat32Array())
			var c := cos(turn)
			var s := sin(turn)
			arr.append_array(PackedFloat32Array([c, 0, s, x, 0, 1, 0, y, -s, 0, c, z, 1, 1, 1, 1]))
			out[key] = arr
		await _step()
	var cnt := 0
	for k: Vector3i in out:
		cnt += (out[k] as PackedFloat32Array).size() / 16
		_mm(proto(kinds[k.z]), out[k], mat_surf, "roof", not mobile, 0.0, 420.0 if mobile else 1000.0)
	stats["roof"] = cnt


# ---------- 脚边的草：一圈草丛跟着镜头走，哪一格长什么由格子号定，来回走看到的是同一片 ----------

const TUFT_CELL := 10.0
const TUFT_R := 4
const TUFT_N := 46
var _tuft: Array[MultiMesh] = []
var _tuft_at := {}
var _tuft_queue: Array[Vector2i] = []
var _zone := PackedByteArray()
var _zone_n := 0


func _tufts() -> void:
	var t := _tex("textures/co_land.png")
	var im: Image = t.get_image() if t != null else null
	if im == null:
		return
	if im.is_compressed():
		im.decompress()
	im.clear_mipmaps()
	im.convert(Image.FORMAT_RGB8)
	_zone = im.get_data()
	_zone_n = im.get_width()
	# 路面、铁轨压过的格子也记成铺装，上面不长草
	var lines: Array = [["rail", 2.6]]
	for nm: String in data.roads():
		lines.append([nm, float((data.roads()[nm] as Dictionary)["w"]) * 0.5 + 1.0])
	for l: Array in lines:
		var p := data.path("road." + str(l[0]))
		for i in range(0, p.size() - 1):
			var t2 := (p[i + 1] - p[i]).normalized()
			for o: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var q := p[i] + Vector3(-t2.z, 0, t2.x) * float(l[1]) * o
				var zi := clampi(int((q.z + 2048.0) * float(_zone_n) / 4096.0), 0, _zone_n - 1) * _zone_n + clampi(int((q.x + 2048.0) * float(_zone_n) / 4096.0), 0, _zone_n - 1)
				_zone[zi * 3 + 2] = 255
	var side := 2 * TUFT_R + 1
	var per := TUFT_N / 2 if mobile else TUFT_N
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = proto("tuft" if k == 0 else "tuftf")
		mm.instance_count = side * side * (per if k == 0 else maxi(per / 8, 2))
		for i in mm.instance_count:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0)))
			mm.set_instance_color(i, Color.WHITE)
		var mi := MultiMeshInstance3D.new()
		mi.name = "Tuft%d" % k
		mi.multimesh = mm
		mi.material_override = mat_tuft
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-2100, -10, -2100), Vector3(4200, 300, 4200))
		add_child(mi)
		_tuft.append(mm)


func _tuft_tick(cp: Vector3) -> void:
	if _tuft.is_empty() or (absf(cp.x) < 900.0 and absf(cp.z) < 900.0):
		return
	var side := 2 * TUFT_R + 1
	var cc := Vector2i(int(floorf(cp.x / TUFT_CELL)), int(floorf(cp.z / TUFT_CELL)))
	var todo := 3
	for r in TUFT_R + 1:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var c := cc + Vector2i(dx, dz)
				var slot := posmod(c.y, side) * side + posmod(c.x, side)
				if _tuft_at.get(slot) == c:
					continue
				_tuft_at[slot] = c
				_tuft_fill(slot, c)
				todo -= 1
				if todo <= 0:
					return


func _tuft_fill(slot: int, c: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(c)
	for k in 2:
		var mm := _tuft[k]
		var per := mm.instance_count / ((2 * TUFT_R + 1) * (2 * TUFT_R + 1))
		for i in per:
			var x := (float(c.x) + rng.randf()) * TUFT_CELL
			var z := (float(c.y) + rng.randf()) * TUFT_CELL
			var s := rng.randf_range(0.7, 1.35)
			var g := rng.randf_range(0.92, 1.06)
			var xf := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(x, -50.0, z))
			if absf(x) > 981.0 or absf(z) > 981.0:
				var zi := clampi(int((z + 2048.0) * float(_zone_n) / 4096.0), 0, _zone_n - 1) * _zone_n + clampi(int((x + 2048.0) * float(_zone_n) / 4096.0), 0, _zone_n - 1)
				if _zone[zi * 3] < 70 and _zone[zi * 3 + 1] < 90 and _zone[zi * 3 + 2] < 60 and float(data.solid_h(x, z, 900.0)) < -50.0:
					var y := data.height(x, z)
					if y > data.sea + 1.2 and absf(data.height(x + 0.8, z) - y) < 0.9:
						xf = Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(x, y - 0.04, z))
			mm.set_instance_transform(slot * per + i, xf)
			mm.set_instance_color(slot * per + i, Color(g, g, g * 0.98))


## 海面网格：中心密、往外越来越疏，一张跟着镜头走
func _sea() -> void:
	var k := 38 if mobile else 84
	var side := 2 * k + 1
	var ax := PackedFloat32Array()
	for i in side:
		var u := float(i - k) / float(k)
		ax.append(signf(u) * (absf(u) * 150.0 + pow(absf(u), 5.0) * 11000.0))
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in side:
		for i in side:
			pos.append(Vector3(ax[i], 0.0, ax[j]))
			nrm.append(Vector3.UP)
	for j in side - 1:
		for i in side - 1:
			var o := j * side + i
			idx.append_array(PackedInt32Array([o, o + 1, o + side, o + 1, o + side + 1, o + side]))
	sea_mi = _add(_mesh(pos, nrm, idx), mat_sea, "Sea", false)
	sea_mi.custom_aabb = AABB(Vector3(-12000, -5, -12000), Vector3(24000, 10, 24000))
	sea_mi.extra_cull_margin = 16384.0
	sea_mi.position.y = data.sea


## 会动的小东西：道口拦杆、摩天轮、风车
func _moving() -> void:
	var rod := M_rod()
	for c: Array in data.head["cross"]:
		var nd := Node3D.new()
		nd.position = Vector3(float(c[0]), float(c[1]) + 0.92, float(c[2]))
		nd.basis = Basis(Vector3.UP, atan2(-float(c[4]), float(c[3])))
		add_child(nd)
		var mi := MeshInstance3D.new()
		mi.mesh = rod
		mi.material_override = mat_surf
		mi.visibility_range_end = 380.0
		mi.scale = Vector3(float(c[5]), 1, 1)
		var arm := Node3D.new()
		arm.add_child(mi)
		nd.add_child(arm)
		arm.rotation.z = deg_to_rad(82.0)
		_bars.append([arm, nd.position, 82.0])
	for m: Array in data.head["marks"]:
		if str(m[0]) == "wheel":
			_wheel = _make_wheel()
			_wheel.position = Vector3(float(m[1]), float(m[2]), float(m[3]))
		elif str(m[0]) == "turbine":
			var t := _make_turbine()
			t.position = Vector3(float(m[1]), float(m[2]), float(m[3]) + 2.4)
			_turb.append(t)


const M := preload("res://scripts/city_ext/ce_mesh.gd")

func _geo_mesh(g: RefCounted) -> ArrayMesh:
	return g.call("to_mesh", mat_surf)


func M_rod() -> ArrayMesh:
	var g := M.new()
	for i in 8:
		g.box(Vector3((float(i) + 0.5) / 8.0, -0.05, 0.0), Vector3(1.0 / 8.0, 0.11, 0.09), 0.0, M.FLAT, Color(0.99, 0.80, 0.14) if i % 2 == 0 else Color(0.14, 0.14, 0.17))
	return _geo_mesh(g)


func _make_wheel() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var g := M.new()
	var pal: Array[Color] = [Color(0.98, 0.52, 0.60), Color(1.0, 0.80, 0.42), Color(0.52, 0.82, 0.86), Color(0.70, 0.62, 0.95), Color(0.62, 0.86, 0.58), Color(1.0, 0.66, 0.46)]
	var R := 27.0
	for s: float in [-1.6, 1.6]:
		for i in 24:
			var a := TAU * float(i) / 24.0
			var b := TAU * float(i + 1) / 24.0
			var pa := Vector3(cos(a), sin(a), 0)
			var pb := Vector3(cos(b), sin(b), 0)
			g.beam(pa * R + Vector3(0, 0, s), pb * R + Vector3(0, 0, s), 0.42, 0.42, M.FLAT, Color(0.97, 0.97, 0.99))
			g.beam(pa * (R - 3.0) + Vector3(0, 0, s), pb * (R - 3.0) + Vector3(0, 0, s), 0.22, 0.22, M.FLAT, Color(0.97, 0.97, 0.99))
			if i % 2 == 0:
				g.beam(Vector3(0, 0, s), pa * R + Vector3(0, 0, s), 0.18, 0.18, M.FLAT, Color(0.93, 0.94, 0.98))
	for i in 12:
		var a := TAU * float(i) / 12.0
		g.beam(Vector3(cos(a), sin(a), 0) * R + Vector3(0, 0, -1.7), Vector3(cos(a), sin(a), 0) * R + Vector3(0, 0, 1.7), 0.3, 0.3, M.FLAT, Color(0.97, 0.97, 0.99))
	var rim := _add(_geo_mesh(g), mat_surf, "WheelRim", true)
	rim.reparent(root, false)
	for i in 12:
		var c := M.new()
		var col := pal[i % pal.size()]
		c.prism(Vector3(0, -2.9, 0), 10, 1.15, 1.35, 0.9, M.FLAT, M.dim(col, 0.9), col)
		c.prism(Vector3(0, -2.0, 0), 10, 1.35, 1.3, 1.0, M.FLAT, Color(0.60, 0.80, 0.90), Color(0.86, 0.96, 1.0))
		c.prism(Vector3(0, -1.0, 0), 10, 1.4, 0.35, 0.6, M.FLAT, col, M.dim(col, 1.05))
		var cab := _add(_geo_mesh(c), mat_surf, "Cab%d" % i, true)
		cab.reparent(root, false)
		cab.set_meta("a", TAU * float(i) / 12.0)
	return root


func _make_turbine() -> Node3D:
	var g := M.new()
	for i in 3:
		var a := TAU * float(i) / 3.0
		var d := Vector3(sin(a), cos(a), 0)
		g.beam(d * 0.5, d * 9.0, 1.5, 0.3, M.FLAT, Color(0.97, 0.98, 1.0))
		g.beam(d * 9.0, d * 23.0, 0.8, 0.2, M.FLAT, Color(0.97, 0.98, 1.0))
	g.blob(Vector3.ZERO, Vector3(1.1, 1.1, 1.6), Color(0.9, 0.92, 0.95), Color.WHITE, 10, 6, 0.0)
	var hub := _add(_geo_mesh(g), mat_surf, "Turbine", false)
	return hub


func _process(dt: float) -> void:
	var c3 := get_viewport().get_camera_3d()
	if c3 == null or sea_mi == null:
		return
	var p := c3.global_position
	sea_mi.position = Vector3(snappedf(p.x, 4.0), data.sea, snappedf(p.z, 4.0))
	mat_sea.set_shader_parameter("far_z", c3.far * (0.93 if mat_far == null else 0.998))      # 手机档：海垫在远景陆地后面
	if mat_far != null:
		mat_far.set_shader_parameter("cam_far", c3.far)
	_tuft_tick(p)
	if _wheel != null:
		_wheel.get_child(0).rotation.z += dt * 0.07
		var a0: float = (_wheel.get_child(0) as Node3D).rotation.z
		for i in range(1, _wheel.get_child_count()):
			var cab := _wheel.get_child(i) as Node3D
			var a := a0 + float(cab.get_meta("a"))
			cab.position = Vector3(cos(a), sin(a), 0) * 27.0
	for t: Node3D in _turb:
		t.rotation.z -= dt * 0.8
	for b: Array in _bars if train != null else []:
		var want := 0.0 if bool(train.call("near_crossing", b[1])) else 82.0
		b[2] = move_toward(float(b[2]), want, dt * 40.0)
		(b[0] as Node3D).rotation.z = deg_to_rad(float(b[2]))


## 换氛围时把海和天的颜色对上（city_mood 调）
func apply_mood(m: Dictionary, sun_dir: Vector3) -> void:
	mat_sea.set_shader_parameter("sun_dir", sun_dir)
	if mat_far != null:
		mat_far.set_shader_parameter("sun_dir", sun_dir)
		if m.has("haze"):
			mat_far.set_shader_parameter("haze", m["haze"])
	for k: String in m:
		mat_sea.set_shader_parameter(k, m[k])


## 入夜几成：海边招牌、路灯亮起来；手机档那张远景网格不吃光照，受光 / 背光两档颜色在这里跟着时辰走（city_mood 调，12-16）
func set_night(n: float, lit: Color, shadow: Color) -> void:
	mat_surf.set_shader_parameter("glow", lerpf(0.35, 1.0, n))
	if mat_far != null:
		mat_far.set_shader_parameter("c_lit", Vector3(lit.r / 1.07, lit.g / 1.02, lit.b / 0.94))
		mat_far.set_shader_parameter("c_shade", Vector3(0.62 * shadow.r / 0.60, 0.70 * shadow.g / 0.67, 0.90 * shadow.b / 0.88))
