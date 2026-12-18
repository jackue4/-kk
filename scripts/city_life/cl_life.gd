extends Node3D
## 涩谷城市生活（CL-01）· 总管：沿街店面 / 窗户贴图、街道和海边的小件、全城车流、行人和小动物。都是本机自己算的表现，
## 不参与碰撞、不联网、不产生任何收益。接在海岸（CO-01）后面建，`-- --city-life=off` 整个关掉。
## 数据 content/map_shibuya/data/life.bin（_tasks/city_life/bake_life.py 烘的，格式同 coast.bin），贴图 textures/cl_*。故意不写 class_name。

const PACK := "map_shibuya"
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
var _tree: SceneTree
var _t := 0


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--city-life=off")


func tex(rel: String) -> Texture2D:
	var c: Node = get_tree().root.get_node_or_null("Content")
	if c == null or not bool(c.call("is_ready", PACK)):
		return null
	return c.call("load_res", PACK, rel, "Texture2D") as Texture2D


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
	await _ground()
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
			cars = Cars.new()
			add_child(cars)
			await cars.setup(self)
			cars.lamp_mat = props.lamp_mat
			folk = Folks.new()
			add_child(folk)
			await folk.setup(self)
			var tr: Variant = coast_view.get("traffic")
			if tr is Node3D:
				(tr as Node3D).call("dress", self)
		sky = Skies.new()
		add_child(sky)
		await sky.setup(self)
		_f = null
		(level.get("world") as Object).get("props").set("extra", self)
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[city-life] 建好：%.0f ms" % build_ms)


## 店面 / 窗户：一张大图切成 16 层（4 × 4，每层 2:1）。手机档用小一号的那张
func _front() -> void:
	var arr := _sheet("textures/cl_front_s.webp" if mobile else "textures/cl_front.webp", 4, 4, 4096)
	if arr == null:
		return
	await step()
	front = {"front_t": arr, "front_on": 1.0}


## 地面：3 × 2 格切成 6 层，灌给城里的地面、海岸的地表和公路。手机档缩一半
func _ground() -> void:
	var arr := _sheet("textures/cl_ground.webp", 3, 2, 384 if mobile else 768)
	if arr == null:
		return
	await step()
	for m: Variant in [(level.get("world") as Object).get("mat_ground"), coast_view.get("mat_land") if coast_view != null else null, coast_view.get("mat_road") if coast_view != null else null]:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("gnd", arr)
			(m as ShaderMaterial).set_shader_parameter("gnd_on", 1.0)


## 一张 nx × ny 格的大图 → 带多级缩略的贴图数组
func _sheet(rel: String, nx: int, ny: int, size: int) -> Texture2DArray:
	var t := tex(rel)
	var im: Image = t.get_image() if t != null else null
	if im == null:
		push_warning("[city-life] 贴图没取到：" + rel)
		return null
	if im.is_compressed():
		im.decompress()
	im.clear_mipmaps()
	im.convert(Image.FORMAT_RGBA8)
	var w := im.get_width() / nx
	var h := im.get_height() / ny
	var ims: Array[Image] = []
	for i in nx * ny:
		var a := im.get_region(Rect2i((i % nx) * w, (i / nx) * h, w, h))
		if w > size:
			a.resize(size, size * h / w, Image.INTERPOLATE_LANCZOS)
		a.generate_mipmaps()
		ims.append(a)
	var arr := Texture2DArray.new()
	arr.create_from_images(ims)
	return arr


# ---------- life.bin ----------

func _open() -> bool:
	var c: Node = get_tree().root.get_node_or_null("Content")
	var path := str(c.call("file_path", PACK, "data/life.bin")) if c != null else ""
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
	return true


func has_block(nm: String) -> bool:
	return _blocks.has(nm)


func block(nm: String) -> PackedByteArray:
	var b: Array = _blocks[nm]
	_f.seek(_base + int(b[1]))
	return _f.get_buffer(int(b[2])).decompress(int(b[3]), FileAccess.COMPRESSION_GZIP)


func proto(nm: String) -> ArrayMesh:
	var k := "p." + nm
	return coast_view.call("_mesh", block(k + ".pos").to_vector3_array(), block(k + ".nrm").to_vector3_array(), block(k + ".idx").to_int32_array(),
		block(k + ".uv").to_vector2_array(), block(k + ".lay").to_vector2_array(), block(k + ".col").to_color_array())


## 小件材质；r = 离镜头多远缩没（0 = 不缩）
func surf_mat(r: float, see_it := false) -> ShaderMaterial:
	var kit: Object = coast_view.get("kit")
	var m := ShaderMaterial.new()
	m.shader = SH_SEE if see_it else SH_PROP
	if see_it:
		_see_mats.append(m)
	m.set_shader_parameter("srgb_in", not compat)
	m.set_shader_parameter("alb", 0.90 if compat else 1.0)
	m.set_shader_parameter("surf", kit.get("_arr"))
	m.set_shader_parameter("signs", kit.get("_signs"))
	m.set_shader_parameter("tags", mip("textures/cl_tags.webp"))
	m.set_shader_parameter("signs2", mip("textures/co_signs.webp"))
	m.set_shader_parameter("minis", mip("textures/cl_minis.webp"))
	m.set_shader_parameter("rides", mip("textures/cl_rides.webp"))
	m.set_shader_parameter("glow", lerpf(0.35, 1.0, night))
	m.set_shader_parameter("fade_r", r)
	_mats.append(m)
	return m


## 车的网格：各处共用一份；手机档资源库那几辆用减过面的
func car_mesh(nm: String) -> ArrayMesh:
	if not _meshes.has(nm):
		_meshes[nm] = proto(nm + "@" if mobile and has_block("p.%s@.pos" % nm) else nm)
	return _meshes[nm]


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
