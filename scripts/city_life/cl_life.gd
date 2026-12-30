extends Node3D
## 涩谷城市生活（CL-01）· 总管：沿街店面 / 窗户贴图、街道和海边的小件、全城车流、行人和小动物。都是本机自己算的表现，
## 不参与碰撞、不联网、不产生任何收益。接在海岸（CO-01）后面建，`-- --city-life=off` 整个关掉。
## 数据 content/map_shibuya/data/life.bin（_tasks/city_life/bake_life.py 烘的，格式同 coast.bin），贴图 textures/cl_*。故意不写 class_name。

const PACK := "map_shibuya"
const Quality := preload("res://scripts/quality.gd")
const Props := preload("res://scripts/city_life/cl_props.gd")
const Cars := preload("res://scripts/city_life/cl_cars.gd")
const Folks := preload("res://scripts/city_life/cl_folk.gd")
const See := preload("res://scripts/city_life/cl_see.gd")
const Skies := preload("res://scripts/city_life/cl_sky.gd")
const SH_PROP := preload("res://shaders/city_life/cl_prop.gdshader")
const SH_SEE := preload("res://shaders/city_life/cl_prop_see.gdshader")

var level: Node3D
var coast_view: Node3D
var mobile := false
var compat := false
var front := {}                     # 灌给楼体材质的参数（city_mood._push_mats 合进去）
var head := {}                      # life.bin 的头
var wheel_metres := {}              # 一圈的米数，与车包同版
var mat_car: ShaderMaterial        # 车和飞出去的小件：不按距离缩
var mat_car_see: ShaderMaterial    # 同上，挡住主角时换的看穿版
var see: See                       # 网点半透明（CL-02）
var sky: Skies                       # 天上的飞机（CL-02）
var props: Props
var cars: Cars
var folk: Folks
var build_ms := 0.0
var night := 0.0                     # 入夜几成
var _mats: Array[ShaderMaterial] = []
var _see_mats: Array[ShaderMaterial] = []
var _meshes := {}
var _tex_c := {}
var _f: FileAccess
var _base := 0
var _blocks := {}
var _extra_roads: RefCounted
var _tree: SceneTree
var _t := 0


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--city-life=off")


func tex(rel: String) -> Texture2D:
	var c: Node = get_tree().root.get_node_or_null("Content")
	if c == null or not bool(c.call("is_ready", PACK)):
		return null
	return preload("res://scripts/city_harbor/palette.gd").fetch(c, rel, "Texture2D") as Texture2D


func step() -> void:
	if _tree != null and Time.get_ticks_usec() - _t > 14000:
		await _tree.process_frame
		_t = Time.get_ticks_usec()


func setup(lv: Node3D, sliced := false) -> void:
	level = lv
	name = "CityLife"
	_t = Time.get_ticks_usec()
	var t0 := _t
	coast_view = lv.get("coast_view")
	mobile = bool(lv.get("mobile"))
	compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_tree = get_tree() if sliced else null
	await _front()
	if coast_view != null and _open():
		mat_car = surf_mat(0.0)
		mat_car_see = surf_mat(0.0, true)
		see = See.new()
		add_child(see)
		see.setup(self)
		await step()
		props = Props.new()
		add_child(props)
		await props.setup(self)
		if not OS.get_cmdline_user_args().has("--city-life=props"):
			await _prepare_cars()
			cars = Cars.new()
			add_child(cars)
			await cars.setup(self)
			(level.get("world") as Object).get("props").call("setup_visible_cars")
			cars.lamp_mat = props.lamp_mat
			folk = Folks.new()
			add_child(folk)
			await folk.setup(self)
			# PF-156：只有完整建好行人的场景才有可收放的绘制，纯道具模式不挂空步骤。
			_bind_budget()
			var tr: Variant = coast_view.get("traffic")
			if tr is Node3D:
				(tr as Node3D).call("dress", self)
		sky = Skies.new()
		add_child(sky)
		await sky.setup(self)
		_extra_roads = null
		_f = null
		(level.get("world") as Object).get("props").set("extra", self)
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[city-life] 建好：%.0f ms" % build_ms)


# 被移出再挂回时 setup 不会重跑，重接当前视图的稳帧节点，不让旧档位跨图。
func _enter_tree() -> void:
	if is_instance_valid(folk):
		_bind_budget()


func _bind_budget() -> void:
	var pk := get_parent().get_node_or_null("PkLevel")
	if pk != null:
		pk.call("bind_city_life", self)


func _exit_tree() -> void:
	var pk := get_parent().get_node_or_null("PkLevel")
	if pk != null:
		pk.call("unbind_city_life", self)


func set_far_budget(on: bool) -> void:
	if is_instance_valid(folk):
		folk.set_far_budget(on)


## 店面、室内和 128 块灯箱共用离线分层的材质。整楼和破坏块走同一套数据。
func _front() -> void:
	var mat := (level.get("world") as Object).get("mat_bldg") as ShaderMaterial
	var arr := mat.get_shader_parameter("front_t") as TextureLayered if mat != null else null
	if arr == null and not preload("res://scripts/perf_flags.gd").baseline("PF-55m"):
		arr = _sheet("textures/cl_front_s.webp" if mobile else "textures/cl_front.webp")
	if arr != null:
		front = {"front_t": arr, "front_on": 1.0}
	await step()


# 生活分片仍挂到涩谷的逻辑路径，不因缺图而请求另一档。
func _sheet(rel: String) -> TextureLayered:
	var c: Node = get_tree().root.get_node_or_null("Content")
	var arr: TextureLayered
	if c != null and bool(c.call("is_ready", PACK)):
		arr = c.call("load_res", PACK, rel, "TextureLayered") as TextureLayered
	if arr == null:
		push_warning("[city-life] 贴图没取到：" + rel)
	return arr


# ---------- life.bin ----------

func _open() -> bool:
	var c: Node = get_tree().root.get_node_or_null("Content")
	# 演出数据按生活片版本单独下载，不能从核心包目录复用上一次的旧文件。
	var path := str(c.call("file_path", "map_shibuya_life", "data/life.bin")) if c != null else ""
	_f = FileAccess.open(path, FileAccess.READ) if path != "" else null
	if _f == null or _f.get_buffer(4).get_string_from_ascii() != "CST1":
		push_warning("[city-life] life.bin 没取到，只换贴图：" + path)
		return false
	var ln := _f.get_32()
	var h: Variant = JSON.parse_string(_f.get_buffer(ln).get_string_from_utf8())
	if not h is Dictionary:
		return false
	head = h
	_base = 8 + ln
	for b: Array in head["blocks"]:
		_blocks[str(b[0])] = b
	var coast: RefCounted = level.get("coast")
	if coast != null:
		var hb: RefCounted = coast.get("harbor")
		if hb != null and bool(hb.call("compatible", _blocks)):
			_extra_roads = hb
	return true


func has_block(nm: String) -> bool:
	return _blocks.has(nm)


func block(nm: String) -> PackedByteArray:
	var b: Array = _blocks[nm]
	_f.seek(_base + int(b[1]))
	var buf := _f.get_buffer(int(b[2])).decompress(int(b[3]), FileAccess.COMPRESSION_GZIP)
	if _extra_roads != null and (nm.begins_with("lane.") or nm.begins_with("nav.")):
		buf.append_array(_extra_roads.call("block", "extra." + nm))
	return buf


func proto(nm: String) -> ArrayMesh:
	var k := "p." + nm
	return coast_view.call("_mesh", block(k + ".pos").to_vector3_array(), block(k + ".nrm").to_vector3_array(), block(k + ".idx").to_int32_array(),
		block(k + ".uv").to_vector2_array(), block(k + ".lay").to_vector2_array(), block(k + ".col").to_color_array())


## 小件材质；r = 离镜头多远缩没（0 = 不缩）
func surf_mat(r: float, see_it := false) -> ShaderMaterial:
	var kit: Object = coast_view.get("kit")
	var m := ShaderMaterial.new()
	m.shader = SH_SEE if see_it else SH_PROP
	preload("res://scripts/city_harbor/finish.gd").dress(m)
	if see_it:
		_see_mats.append(m)
	m.set_shader_parameter("srgb_in", not compat)
	m.set_shader_parameter("alb", 0.90 if compat else 1.0)
	m.set_shader_parameter("surf", kit.get("_arr"))
	m.set_shader_parameter("signs", kit.get("_signs"))
	m.set_shader_parameter("tags", tex("textures/hb_labels.webp"))
	m.set_shader_parameter("hb_goods", tex("textures/hb_goods.webp"))
	m.set_shader_parameter("spoke",tex("textures/hb_spoke.png"))
	m.set_shader_parameter("motor", tex("textures/hb_motor.webp"))
	var city := level.get("world") as Node
	var shell := city.get("mat_bldg") as ShaderMaterial if city != null else null
	if shell != null and shell.get_shader_parameter("hb_center") != null:
		m.set_shader_parameter("hb_center",shell.get_shader_parameter("hb_center"))
		m.set_shader_parameter("bay_light",tex("textures/hb_bounce_map.png"))
		m.set_shader_parameter("hb_center_on",1.0)
	m.set_shader_parameter("signs2", tex("textures/hb_port.webp"))
	m.set_shader_parameter("cargo",tex("textures/hb_cargo.png"))
	m.set_shader_parameter("glow", lerpf(0.35, 1.0, night))
	m.set_shader_parameter("fade_r", r)
	_mats.append(m)
	return m


## SCN-06：沿用 CST1 的块读取，只在黑场按当前画质装一套车。车道、车长、染色表都来自 life.bin。
func _prepare_cars() -> void:
	var c: Node = get_tree().root.get_node_or_null("Content")
	var path := str(c.call("file_path", PACK, "data/urban_drive.bin")) if c != null else ""
	var file := FileAccess.open(path, FileAccess.READ) if path != "" else null
	if file == null or file.get_buffer(4).get_string_from_ascii() != "CST1":
		push_warning("[city-life] 未能读取车流模型：" + path)
		return
	var n := file.get_32()
	var header: Variant = JSON.parse_string(file.get_buffer(n).get_string_from_utf8())
	if not header is Dictionary or not header.get("blocks") is Array:
		push_warning("[city-life] 车流模型索引无效")
		return
	var table := {}
	for row: Array in header["blocks"]:
		table[str(row[0])] = row
	var lite := mobile or bool(Quality.value("mobile", mobile))
	var keys: Array = Cars.KINDS.duplicate()
	if not lite:
		keys.append("c_sedan@")
	for nm: String in keys:
		var prefix := "p." + nm + ("@." if lite else ".")
		for suffix: String in ["pos", "nrm", "idx", "uv", "lay", "col"]:
			if not table.has(prefix + suffix):
				push_warning("[city-life] 车流模型缺块：" + prefix + suffix)
				return
	wheel_metres = header.get("roll",{})
	var life_file := _f
	var life_base := _base
	var life_blocks := _blocks
	_f = file
	_base = 8 + n
	_blocks = table
	for i in keys.size():
		if _tree != null and i % 2 == 0:
			await _tree.process_frame
			_t = Time.get_ticks_usec()
		var nm: String = keys[i]
		_meshes[nm] = proto(nm + "@" if lite else nm)
	if lite:
		_meshes["c_sedan@"] = _meshes["c_sedan"]
	_f = life_file
	_base = life_base
	_blocks = life_blocks
	# 海岸盘山道尽头的三辆展示车独立于环线，沿用原批次、车位和实心盒。
	for i in 3:
		var mi := coast_view.get_node_or_null("car%d" % (i + 1)) as MultiMeshInstance3D
		if mi != null:
			mi.material_override = mat_car
			mi.multimesh.mesh = _meshes[["c_gt", "c_sedan@", "r_cat"][i]]
			mi.multimesh.set_instance_color(0, [Color("cb3542"), Color("68acbd"), Color("ffd275")][i])
	print("[city-life] urban_drive %d models, lite=%s" % [keys.size(), lite])
	await step()


## 车的网格：行驶、海岸环线、飙车和路边展示共用。
func car_mesh(nm: String) -> ArrayMesh:
	if not _meshes.has(nm):
		_meshes[nm] = proto(nm + "@" if mobile and has_block("p.%s@.pos" % nm) else nm)
	return _meshes[nm]


func parked_mesh() -> ArrayMesh:
	return car_mesh("c_sedan")


## 主角胸口在哪（看穿版的材质按它挖网点；w = 0 不挖）
func see_point(p: Vector4, wall := 0.0) -> void:
	for m in _see_mats:
		m.set_shader_parameter("see_p", p)
		m.set_shader_parameter("see_w", wall)


func mip(rel: String) -> Texture2D:
	if not _tex_c.has(rel):
		_tex_c[rel] = coast_view.call("_mip", rel)
	return _tex_c[rel]


## 入夜几成：灯箱、车灯亮起来（city_mood 调）
func set_night(n: float) -> void:
	night = n
	for m in _mats:
		m.set_shader_parameter("glow", lerpf(0.35, 1.0, n))


## 停着的车的材质：车漆颜色用原来每辆的实例颜色（COLOR 已经乘过了）
func parked_mat() -> ShaderMaterial:
	return mat_car


# ---------- 打坏 / 复原（city_props 转过来的）----------

func on_blast(c: Vector3, r: float, dir: Vector3, power: float) -> void:
	props.on_blast(c, r, dir, power)
	if cars != null:
		cars.on_blast(c, r, dir, power)
	if folk != null:
		folk.on_blast(c, r)


func on_cut(b: int, cut_y: float) -> void:
	props.on_cut(b, cut_y)


func restore() -> int:
	return props.restore() + (cars.restore() if cars != null else 0)


## 传送 / 换机位：小件、车、人马上按新位置铺好
func reseed(p: Vector3) -> void:
	if props != null:
		props.fill_all(p)
	if cars != null:
		cars.reseed()
	if folk != null:
		folk.reseed()
