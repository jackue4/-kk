extends Node3D
## SF-01 旧金山 · 金门大桥关卡（2026-12-10）：按 _tasks/worlds/sanfrancisco_goldengate 的真实数据还原。
## - 核心区 1 公里（南塔、Fort Point、南岸拱桥 / 引桥、Presidio 北岸、游客中心）：1 米高度 / 2 米网格 / 1 米地类、OSM 楼、树林
## - 整张 3.5 公里的粗地形（北岸马林岬、北塔）当远景，也能飞过去站
## - 金门大桥整座程序化搭（sf_bridge.gd），能在桥面上走、在桥下飞、在塔里穿
## - 画面走游戏的两段式三渲二（同涩谷：shaders/cel/cel_light.gdshaderinc，环境光 = 暗部色、主光 = 受光色 − 暗部色）
## 接法同涩谷：独立场景 scripts/sfgate/sfgate_test.tscn（= 主场景 + sf_boot.gd），不改 main.gd。往高空飞过 EXIT_Y 回主城。
## 故意不写 class_name：用 preload 引用。

signal exit_requested

const SfData := preload("res://scripts/sfgate/sf_data.gd")
const SfGeo := preload("res://scripts/sfgate/sf_geo.gd")
const SfBridge := preload("res://scripts/sfgate/sf_bridge.gd")
const CityCel := preload("res://scripts/city/city_cel.gd")
const SH_SKY := preload("res://shaders/city/city_sky.gdshader")
const SH_GROUND := preload("res://shaders/sfgate/sf_ground.gdshader")
const SH_WATER := preload("res://shaders/sfgate/sf_water.gdshader")
const SH_BLDG := preload("res://shaders/sfgate/sf_bldg.gdshader")
const SH_BLDG_DK := preload("res://shaders/sfgate/sf_bldg_dk.gdshader")
const SH_DK_QUAD := preload("res://shaders/sfgate/sf_dk.gdshader")
const DkGrid := preload("res://scripts/destruct_kit/dk_grid.gd")
const DkLevel := preload("res://scripts/destruct_kit/dk_level.gd")
const DkSrcSf := preload("res://scripts/destruct_kit/dk_src_sf.gd")
const Destruct := preload("res://scripts/destruct.gd")
const DkBreak := preload("res://scripts/destruct_kit/dk_break.gd")
const Tune := preload("res://scripts/cel/cel_tune.gd")
const CelMode := preload("res://scripts/cel/cel_mode.gd")

const STEP_UP := 1.2
const BODY_HEAD := 1.6
const BODY_H := 2.1
const BODY_R := 0.42
const AIR_LIFT := 1.0
const TERR_LIFT := 2.25
const MANTLE_SPD := 12.0
const WARP_MIN := 6.0
const EXIT_Y := 420.0            # 塔顶 228 米：飞过塔顶还要有余量，再往上才回主城
const FLY_CAP := 470.0
const EDGE := 30.0               # 整张数据边上留的空

var player: Player
var cam: CameraRig
var font: Font
var mobile := false
var net: Node = null
var raid: Node = null
var data: SfData
var bridge: Node3D
var env: Environment
var sun: DirectionalLight3D
var debug_keys := false
var worst_frame_ms := 0.0
var wall_bumps := 0
var ceil_bumps := 0
var build_ms := 0.0
var tri_count := 0
var dk: Node3D = null                # DK-02 场景破坏（scripts/destruct_kit/）；没有 dk.bin.gz 就是 null，楼照旧不能拆
var brk: Node3D = null               # DK-04 桥上的车 / 路障 / 集装箱…打得碎（scripts/destruct_kit/dk_break.gd）；null = 没接上
var _bldg_mis: Array[MeshInstance3D] = []
var _mat_bldg_dk: ShaderMaterial
var _bld_wc := PackedColorArray([Color(0.92, 0.90, 0.84)])   # 楼号 → 外墙色（DK 体素照着画 / 碎块颜色）

var cel := {"shadow": Color(0.58, 0.62, 0.82), "lit": Color(1.05, 1.0, 0.91), "haze": Color(0.78, 0.87, 0.98), "haze_k": 0.42,
		"glow": 0.35, "sat": 1.06, "con": 1.0, "bri": 1.0}
var _cel_sig := ""
var _cel_node: Node = null
var scene_lines := 0.7
var scene_far := 300.0

var _floor: StaticBody3D
var _last := Vector3(INF, 0, 0)
var _last_phys := Vector2(INF, 0)
var _bump_t := 0.0
var _v_pre := Vector3.ZERO
var _early: Node
var _old_far := 4000.0
var _exit_sent := false
var _exit_hint: Label
var _tip_t := 6.0
var _stats: Label
var _spawn := Vector3.ZERO
var _spawn_yaw := 0.0


# ---------- 搭建 ----------

func _ready() -> void:
	process_priority = 10
	process_physics_priority = 50
	var t0 := Time.get_ticks_usec()
	# 入口已在大厅校验并传入数据，避免切场时重复解压高度层。独立预览仍可自行加载。
	if data == null:
		data = SfData.new()
	if data.meta.is_empty() and not data.load_all():
		push_error("[sfgate] 数据载入失败")
		return
	_build_env()
	_build_terrain()
	_build_water()
	_build_buildings()
	_build_trees()
	bridge = SfBridge.new()
	bridge.name = "GoldenGate"
	add_child(bridge)
	bridge.set("mobile", mobile)
	bridge.call("build", data)
	tri_count += int(bridge.get("tris"))
	_build_dk()
	_build_break()
	Destruct.attach(self)
	_pick_spawn()
	_floor = StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var fsh := BoxShape3D.new()
	fsh.size = Vector3(6.0, 2.0, 6.0)
	fcs.shape = fsh
	_floor.add_child(fcs)
	add_child(_floor)
	_build_ui()
	if cam != null:
		_old_far = cam.cam.far
		cam.cam.far = 6000.0          # 北塔离南岸 1.3 公里、马林岬的山 2~3 公里：远处靠雾收
		cam.floor_fn = _cam_floor
		cam.occl_fn = _cam_occl
	if player != null:
		player.bound = 1.0e9
		player.ground_ref = _spawn.y
		_floor.global_position = _spawn - Vector3(0, 1.0, 0)
	_early = _Tick.new()
	(_early as _Tick).cb = func(_dt: float) -> void:
		if player != null:
			_v_pre = player.velocity
	_early.process_priority = -100
	add_child(_early)
	build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[sfgate] 载入 %.0f ms（读数据 %.0f）：楼 %d 栋、实心盒子 %d、三角形 %d" % [build_ms, data.load_ms, (data.meta["buildings"] as Array).size(), data.box_count(), tri_count])


func _build_env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sm := ShaderMaterial.new()
	sm.shader = SH_SKY
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.0065
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 5
	fn.fractal_gain = 0.5
	fn.seed = 77
	nt.noise = fn
	sm.set_shader_parameter("cloud_noise", nt)
	# 海边的天：比涩谷云少一点、地平线更通透
	sm.set_shader_parameter("cloud_cover", 0.40)
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128 if mobile else Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 320.0
	env.fog_depth_end = 3200.0
	env.fog_depth_curve = 1.2
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.0
	env.fog_height_density = 0.0
	env.adjustment_enabled = true
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	for i in 7:
		env.set_glow_level(i, 1.0 if i >= 2 and i <= 5 else 0.0)
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	# 下午的太阳在西南偏西、约 38° 高：从南岸往北看大桥，塔的东侧（朝镜头偏右）是亮面，投影往东北落在海上
	var sdir := Vector3(-0.72, 0.62, 0.32).normalized()      # 指向太阳
	sun.transform = Transform3D(Basis.looking_at(-sdir, Vector3.UP), Vector3.ZERO)
	sun.shadow_enabled = true
	sun.shadow_blur = 0.0
	sun.shadow_opacity = 1.0
	sun.light_angular_distance = 0.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_max_distance = 160.0 if mobile else 480.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	_cel_env()


## 同 city_level._cel_env：环境光 = 暗部色、主光 = 受光色 − 暗部色（线性空间减）、线性色调映射；F9 调参面板的光照几项照样生效
func _cel_env() -> void:
	var tk := ["cool_k", "shadow_k", "warm_k", "lit_k", "haze_k", "glow_k", "env_sat", "env_contrast", "env_bright"]
	var sig := str(cel)
	for k: String in tk:
		sig += ",%.3f" % Tune.val(k)
	if sig == _cel_sig:
		return
	_cel_sig = sig
	var shadow: Color = _tint(cel["shadow"], Tune.val("cool_k")) * Tune.val("shadow_k")
	var lit: Color = _tint(cel["lit"], Tune.val("warm_k")) * Tune.val("lit_k")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = shadow
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.tonemap_white = 1.0
	env.fog_light_color = cel["haze"]
	env.fog_light_energy = 1.0
	env.fog_density = float(cel["haze_k"]) * Tune.val("haze_k")
	env.glow_enabled = float(cel["glow"]) > 0.001
	env.glow_intensity = float(cel["glow"]) * Tune.val("glow_k")
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.08
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_saturation = float(cel["sat"]) * Tune.val("env_sat") / Tune.default_of("env_sat")
	env.adjustment_contrast = float(cel["con"]) * Tune.val("env_contrast")
	env.adjustment_brightness = float(cel["bri"]) * Tune.val("env_bright")
	var ll := lit.srgb_to_linear()
	var ls := shadow.srgb_to_linear()
	var sc := Color(maxf(ll.r - ls.r, 0.0), maxf(ll.g - ls.g, 0.0), maxf(ll.b - ls.b, 0.0))
	var en := maxf(maxf(sc.r, sc.g), maxf(sc.b, 0.001))
	sun.light_color = Color(sc.r / en, sc.g / en, sc.b / en).linear_to_srgb()
	sun.light_energy = en


static func _tint(c: Color, k: float) -> Color:
	var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	return Color(maxf(l + (c.r - l) * k, 0.0), maxf(l + (c.g - l) * k, 0.0), maxf(l + (c.b - l) * k, 0.0))


func _cel_lines() -> void:
	if _cel_node == null or not is_instance_valid(_cel_node):
		_cel_node = get_tree().root.find_child("CelMode", true, false)
		if _cel_node == null:
			return
	_cel_node.set("scene_lines", scene_lines)
	_cel_node.set("scene_far", scene_far)


static func _srgb_in() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(SfData.file_path(path)).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)


func _build_terrain() -> void:
	var core: Dictionary = data.meta["core"]
	var mid: Dictionary = data.meta["mid"]
	var far: Dictionary = data.meta["far"]
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.03
	fn.fractal_octaves = 3
	fn.seed = 11
	nt.noise = fn
	var cn := int(core["size"])
	var mn := int(mid["cls_n"])
	var ct := ImageTexture.create_from_image(Image.create_from_data(cn, cn, false, Image.FORMAT_RGBA8, _bytes("core_cls.bin.gz")))
	var mt := ImageTexture.create_from_image(Image.create_from_data(mn, mn, false, Image.FORMAT_RGBA8, _bytes("mid_cls.bin.gz")))
	var ft := ImageTexture.create_from_image(Image.create_from_data(int(far["nx"]), int(far["nz"]), false, Image.FORMAT_L8, _bytes("far_cls.bin.gz")))
	var mc := _ground_mat(ct, Vector2(float(core["x0"]), float(core["z0"])), Vector2(cn, cn), true, nt)
	var mm := _ground_mat(mt, Vector2(float(mid["x0"]), float(mid["z0"])), Vector2(float(mid["size"]), float(mid["size"])), true, nt)
	var mf := _ground_mat(ft, Vector2(float(far["x0"]), float(far["z0"])), Vector2(float(far["w"]), float(far["h"])), false, nt)
	var root := Node3D.new()
	root.name = "Terrain"
	add_child(root)
	_load_tiles(root, _bytes("core_mesh.bin.gz"), mc, "Core", true)
	_load_tiles(root, _bytes("mid_mesh.bin.gz"), mm, "Mid", true)
	_load_tiles(root, _bytes("far_mesh.bin.gz"), mf, "Far", false)


func _ground_mat(tex: Texture2D, org: Vector2, size: Vector2, cov: bool, noise: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SH_GROUND
	m.set_shader_parameter("cls_l", tex)
	m.set_shader_parameter("org", org)
	m.set_shader_parameter("size_m", size)
	m.set_shader_parameter("core", cov)
	m.set_shader_parameter("noise_tex", noise)
	m.set_shader_parameter("srgb_in", _srgb_in())
	return m


func _load_tiles(root: Node3D, b: PackedByteArray, mat: Material, nm: String, shadows: bool) -> void:
	var n := b.decode_u32(0)
	var o := 4
	for i in n:
		var nv := b.decode_u32(o + 8)
		var ni := b.decode_u32(o + 12)
		o += 16
		# 字节直接转顶点数组（不逐个拼 Vector3：城区那层 50 万顶点）
		var pos := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var nrm := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var ix := b.slice(o, o + ni * 4).to_int32_array()
		o += ni * 4
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [nm, i]
		mi.mesh = m
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		tri_count += ni / 3


func _build_water() -> void:
	var far: Dictionary = data.meta["far"]
	var wt := ImageTexture.create_from_image(Image.create_from_data(int(far["nx"]), int(far["nz"]), false, Image.FORMAT_RG8, _bytes("water_dist.bin.gz")))
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.02
	fn.fractal_octaves = 2
	fn.seed = 5
	nt.noise = fn
	var m := ShaderMaterial.new()
	m.shader = SH_WATER
	m.set_shader_parameter("dist_tex", wt)
	m.set_shader_parameter("wave_noise", nt)
	m.set_shader_parameter("org", Vector2(float(far["x0"]), float(far["z0"])))
	m.set_shader_parameter("size_m", Vector2(float(far["w"]), float(far["h"])))
	m.set_shader_parameter("srgb_in", _srgb_in())
	# 海面：中间 4 公里见方一块细一点（投影 / 浪线），外面一大圈粗的铺到雾里
	var pm := PlaneMesh.new()
	pm.size = Vector2(16000.0, 16000.0)
	pm.subdivide_width = 31
	pm.subdivide_depth = 31
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var c := (data.lo + data.hi) * 0.5
	mi.position = Vector3(c.x, data.sea, c.y)
	add_child(mi)


## OSM 的楼：长方的按最小外接矩形立盒子，不规则的（Fort Point 的炮台堡、连成一片的联排）按烘焙时拆的行条。
## 两种样子（烘焙按周围 84 米内楼的占地定 u）：
## - 公园里的营房（u = 0）：白墙；矮楼（≤ 16 米、进深 < 30 米）四坡红瓦顶（Presidio 的西班牙殖民复兴式），其余平顶 + 女儿墙
## - 街区里的联排（u = 1，Richmond / Presidio Heights）：旧金山「彩绘淑女」式的粉彩墙 + 平顶 + 一圈白檐口
## 按 768 米切块（远处整块剔掉、超过 2.6 公里不画）
func _build_buildings() -> void:
	var tiles := {}
	var walls := [Color(0.95, 0.93, 0.87), Color(0.94, 0.88, 0.74), Color(0.92, 0.90, 0.84), Color(0.90, 0.84, 0.70)]
	var pastel := [Color(0.96, 0.91, 0.80), Color(0.97, 0.89, 0.62), Color(0.76, 0.88, 0.78), Color(0.73, 0.84, 0.94),
			Color(0.96, 0.78, 0.76), Color(0.85, 0.80, 0.92), Color(0.95, 0.95, 0.93), Color(0.82, 0.87, 0.90), Color(0.98, 0.84, 0.68)]
	var roof_c := Color(0.80, 0.38, 0.25)
	var brick := Color(0.66, 0.37, 0.29)
	var trim := Color(0.97, 0.97, 0.95)
	var flat_roof := Color(0.58, 0.58, 0.60)
	var i := 0
	# 固定碰撞已在进图准备时随楼号读入，再随网格建盒会使破坏后仍有重复的墙。
	for b: Dictionary in data.meta["buildings"]:
		i += 1
		var base := float(b["base"])
		var h := float(b["h"])
		var nm := str(b.get("name", ""))
		var urban := int(b.get("u", 0)) == 1
		var c2 := Vector2(float(b["x"]), float(b["z"]))
		var key := Vector2i(floori(c2.x / 768.0), floori(c2.y / 768.0))
		if not tiles.has(key):
			tiles[key] = SfGeo.new()
		var g: Object = tiles[key]
		var hsh := (i * 2654435761) & 0x7fffffff
		var wc: Color = brick if nm == "Fort Point" else (pastel[hsh % pastel.size()] if urban else walls[i % walls.size()])
		g.y_org = base
		g.bld = i                    # DK 楼号 = meta 序号 + 1（_tasks/destruct_kit/sf_dk_bake.py 同一套）
		_bld_wc.append(wc)
		if b.has("parts"):
			for pt: Array in b["parts"]:
				var x0 := float(pt[0])
				var z0 := float(pt[1])
				var x1 := float(pt[2])
				var z1 := float(pt[3])
				var c := Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5)
				var hx := (x1 - x0) * 0.5
				var hz := (z1 - z0) * 0.5
				_wall_box(g, c, Vector2(1, 0), hx, hz, base - 2.0, base + h, wc, flat_roof)
			continue
		var a := float(b["a"])
		var dir := Vector2(cos(a), sin(a))
		var hx2 := float(b["w"]) * 0.5
		var hz2 := float(b["d"]) * 0.5
		var hip := not urban and h <= 16.0 and minf(hx2, hz2) * 2.0 < 30.0
		if hip:
			var rh := minf(minf(hx2, hz2) * 0.55, h * 0.45)
			_wall_box(g, c2, dir, hx2, hz2, base - 2.0, base + h - rh, wc, wc, true)
			_hip_roof(g, c2, dir, hx2 + 0.6, hz2 + 0.6, base + h - rh, rh, roof_c)
		elif urban:
			# 联排：平顶 + 檐口（顶上一圈外挑 0.35 米的白条）
			_wall_box(g, c2, dir, hx2, hz2, base - 2.0, base + h, wc, flat_roof)
			g.kind = 2.0
			g.vbox(c2.x, c2.y, dir, hx2 + 0.35, hz2 + 0.35, base + h - 0.7, base + h + 0.15, trim)
		else:
			_wall_box(g, c2, dir, hx2, hz2, base - 2.0, base + h, wc, Color(0.62, 0.61, 0.58))
			# 女儿墙
			var t := base + h
			for sd: float in [-1.0, 1.0]:
				var p1 := c2 + dir * sd * (hx2 - 0.2)
				g.kind = 2.0
				g.vbox(p1.x, p1.y, dir, 0.2, hz2, t, t + 0.8, wc)
				var p2 := c2 + Vector2(-dir.y, dir.x) * sd * (hz2 - 0.2)
				g.vbox(p2.x, p2.y, dir, hx2, 0.2, t, t + 0.8, wc)
	var mat := ShaderMaterial.new()
	mat.shader = SH_BLDG
	mat.set_shader_parameter("srgb_in", _srgb_in())
	_mat_bldg_dk = ShaderMaterial.new()
	_mat_bldg_dk.shader = SH_BLDG_DK
	_mat_bldg_dk.set_shader_parameter("srgb_in", _srgb_in())
	var root := Node3D.new()
	root.name = "Buildings"
	add_child(root)
	for key: Vector2i in tiles:
		var g2: Object = tiles[key]
		var mi := MeshInstance3D.new()
		mi.name = "B_%d_%d" % [key.x, key.y]
		mi.mesh = g2.mesh()
		mi.material_override = mat
		mi.visibility_range_end = 2600.0
		root.add_child(mi)
		_bldg_mis.append(mi)
		tri_count += g2.idx.size() / 3


## 开窗的墙盒子（四面墙 kind 0、顶 kind 1）；no_top：上面另加屋顶
func _wall_box(g: Object, c: Vector2, dir: Vector2, hx: float, hz: float, y0: float, y1: float, wc: Color, top_c: Color, no_top := false) -> void:
	var ax := Vector3(dir.x, 0, dir.y) * hx
	var az := Vector3(-dir.y, 0, dir.x) * hz
	var b := [Vector3(c.x, y0, c.y) - ax - az, Vector3(c.x, y0, c.y) + ax - az, Vector3(c.x, y0, c.y) + ax + az, Vector3(c.x, y0, c.y) - ax + az]
	var t := [Vector3(c.x, y1, c.y) - ax - az, Vector3(c.x, y1, c.y) + ax - az, Vector3(c.x, y1, c.y) + ax + az, Vector3(c.x, y1, c.y) - ax + az]
	g.kind = 0.0
	g.ky = y1 - g.y_org
	if no_top:
		# 只要四面墙
		var cen := Vector3(c.x, (y0 + y1) * 0.5, c.y)
		for k in 4:
			var j := (k + 1) % 4
			var p0: Vector3 = b[k]
			var p1: Vector3 = b[j]
			var n := (p1 - p0).cross(Vector3.UP).normalized()
			if n.dot((p0 + p1) * 0.5 - Vector3(cen.x, p0.y, cen.z)) < 0.0:
				n = -n
			g.quad(p0, p1, t[j], t[k], n, wc)
	else:
		g.hexa(b, t, wc, true, top_c)
	g.kind = 2.0


## 四坡顶：屋脊沿长边，坡面 kind 1（瓦）
func _hip_roof(g: Object, c: Vector2, dir: Vector2, hx: float, hz: float, y0: float, rh: float, col: Color) -> void:
	var u := dir
	var v := Vector2(-dir.y, dir.x)
	if hz > hx:
		# 屋脊沿长的那条轴：两轴对调（四坡顶对称，方向正负无所谓）
		var tmp := hx
		hx = hz
		hz = tmp
		var tu := u
		u = v
		v = tu
	var ridge := maxf(hx - hz, 0.0)
	var e := [c - u * hx - v * hz, c + u * hx - v * hz, c + u * hx + v * hz, c - u * hx + v * hz]
	var r0 := c - u * ridge
	var r1 := c + u * ridge
	var E := []
	for p: Vector2 in e:
		E.append(Vector3(p.x, y0, p.y))
	var R0 := Vector3(r0.x, y0 + rh, r0.y)
	var R1 := Vector3(r1.x, y0 + rh, r1.y)
	g.kind = 1.0
	# 长边两块梯形
	for side in [[0, 1], [2, 3]]:
		var a: Vector3 = E[side[0]]
		var b: Vector3 = E[side[1]]
		var ra := R0 if side[0] == 0 or side[0] == 3 else R1
		var rb := R1 if side[1] == 1 or side[1] == 2 else R0
		var n := (b - a).cross(rb - a).normalized()
		if n.y < 0.0:
			n = -n
		g.quad(a, b, rb, ra, n, col)
	# 短边两块三角
	for side2 in [[1, 2, R1], [3, 0, R0]]:
		var a2: Vector3 = E[side2[0]]
		var b2: Vector3 = E[side2[1]]
		var rp: Vector3 = side2[2]
		var n2 := (b2 - a2).cross(rp - a2).normalized()
		if n2.y < 0.0:
			n2 = -n2
		g.tri(a2, b2, rp, n2, col)
	# 屋檐底
	g.kind = 2.0
	g.quad(E[0], E[1], E[2], E[3], Vector3.DOWN, col * 0.8)


## 树：柏树 / 桉树的圆团树冠（低多边形球叠起来）+ 树干；MultiMesh。三层：
## 核心区（三团、投影）、城区（一团的简模、按 1024 米切块、1.1 公里外不画、手机不投影）、远景（一团的简模、不投影）
func _build_trees() -> void:
	var raw := FileAccess.get_file_as_bytes(SfData.file_path("trees.bin"))
	var cnt3 := [raw.decode_u32(0), raw.decode_u32(4), raw.decode_u32(8)]
	var f := raw.slice(12).to_float32_array()
	var meshes := [_tree_mesh(true), _tree_mesh(false)]
	var mat := CityCel.flat(Color.WHITE, {"vcol": true, "soft": 0.18})
	var greens := [Color(0.30, 0.50, 0.26), Color(0.36, 0.56, 0.30), Color(0.46, 0.60, 0.36), Color(0.26, 0.44, 0.27)]
	var root := Node3D.new()
	root.name = "Trees"
	add_child(root)
	var off := 0
	for part in 3:
		var groups := {}
		for k in int(cnt3[part]):
			var j := (off + k) * 5
			var key := Vector2i(floori(f[j] / 1024.0), floori(f[j + 2] / 1024.0)) if part == 1 else Vector2i.ZERO
			if not groups.has(key):
				groups[key] = []          # 普通 Array（引用）：PackedInt32Array 从字典里取出来是副本，append 会丢
			(groups[key] as Array).append(j)
		for key: Vector2i in groups:
			var ids: Array = groups[key]
			var mesh: ArrayMesh = meshes[0 if part == 0 else 1]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = mesh
			mm.instance_count = ids.size()
			for k2 in ids.size():
				var j2: int = ids[k2]
				var sc := f[j2 + 3]
				var hs := 0.9 + 0.3 * fposmod(f[j2 + 4] * 3.7, 1.0)
				var bas := Basis(Vector3.UP, f[j2 + 4]).scaled(Vector3(sc, sc * hs, sc))
				mm.set_instance_transform(k2, Transform3D(bas, Vector3(f[j2], f[j2 + 1] - 0.3, f[j2 + 2])))
				mm.set_instance_color(k2, greens[(j2 / 5 * 7 + part) % greens.size()])
			var mi := MultiMeshInstance3D.new()
			mi.name = "T%d_%d_%d" % [part, key.x, key.y]
			mi.multimesh = mm
			mi.material_override = mat
			var shadow := part == 0 or (part == 1 and not mobile)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if part == 1:
				mi.visibility_range_end = 1100.0
			root.add_child(mi)
			tri_count += ids.size() * mesh.get_faces().size() / 3
		off += int(cnt3[part])


func _tree_mesh(detail: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sp := SphereMesh.new()
	sp.radial_segments = 7 if detail else 6
	sp.rings = 4 if detail else 3
	var blobs := [[Vector3(0, 6.2, 0), 3.4], [Vector3(1.3, 7.6, 0.6), 2.6], [Vector3(-1.0, 8.4, -0.5), 2.2]] if detail else [[Vector3(0, 6.8, 0), 3.8]]
	for bl: Array in blobs:
		sp.radius = float(bl[1])
		sp.height = float(bl[1]) * 1.7
		var arr := sp.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var ids: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for id in ids:
			st.set_color(Color(1, 1, 1))
			st.set_normal(ns[id])
			st.add_vertex(vs[id] + (bl[0] as Vector3))
	# 树干
	var g := SfGeo.new()
	g.vbox(0.0, 0.0, Vector2(1, 0), 0.35, 0.35, 0.0, 4.5, Color(0.55, 0.42, 0.34))
	for k in g.idx:
		st.set_color(g.col[k])
		st.set_normal(g.nrm[k])
		st.add_vertex(g.pos[k])
	return st.commit()


func _pick_spawn() -> void:
	# 南岸引桥上、南锚碇往南 40 米，面朝北：南塔就在正前方 400 米，整座桥往北伸进海峡
	var an: Array = data.meta["bridge"]["anchor_s"]
	var s := float(bridge.call("s_of", Vector2(float(an[0]), float(an[1])))) + 40.0
	var q: Array = bridge.call("at_s", s)
	var c: Vector3 = q[0]
	var d: Vector2 = q[1]
	_spawn = Vector3(c.x, c.y + 0.05, c.z)
	# 面朝北（d 是北 → 南，反过来）；yaw = 0 朝 -z
	_spawn_yaw = atan2(d.x, d.y)


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui.layer = 4
	add_child(ui)
	var cr := Label.new()
	cr.text = "地图数据：USGS 3DEP · © OpenStreetMap contributors (ODbL)"
	cr.add_theme_font_size_override("font_size", 12)
	cr.add_theme_color_override("font_color", Color(1, 1, 1, 0.62))
	cr.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.12, 0.5))
	cr.add_theme_constant_override("outline_size", 3)
	if font != null:
		cr.add_theme_font_override("font", font)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if mobile:
		cr.set_anchors_preset(Control.PRESET_TOP_LEFT)
		cr.position = Vector2(206.0, 8.0)
	else:
		cr.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		cr.offset_left = 12.0
		cr.offset_top = -24.0
		cr.offset_bottom = -6.0
		cr.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ui.add_child(cr)
	_exit_hint = Label.new()
	_exit_hint.add_theme_font_size_override("font_size", 24)
	_exit_hint.add_theme_color_override("font_color", Color(1, 1, 1))
	_exit_hint.add_theme_color_override("font_outline_color", Color(0.08, 0.07, 0.18))
	_exit_hint.add_theme_constant_override("outline_size", 7)
	if font != null:
		_exit_hint.add_theme_font_override("font", font)
	_exit_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_exit_hint.offset_top = 96.0
	_exit_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_exit_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_exit_hint.visible = false
	ui.add_child(_exit_hint)
	_stats = Label.new()
	_stats.add_theme_font_size_override("font_size", 15)
	_stats.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
	_stats.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_stats.add_theme_constant_override("outline_size", 4)
	if font != null:
		_stats.add_theme_font_override("font", font)
	_stats.visible = OS.get_cmdline_user_args().has("--sf-stats")
	ui.add_child(_stats)


func _exit_tree() -> void:
	Destruct.detach(self)
	if _cel_node != null and is_instance_valid(_cel_node):
		_cel_node.set("scene_lines", 0.0)
		_cel_node.set("scene_far", 0.0)
	if CelMode.level == 0:
		RenderingServer.directional_soft_shadow_filter_set_quality(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)) as RenderingServer.ShadowQuality)
	if cam != null:
		cam.floor_fn = Callable()
		cam.occl_fn = Callable()
		cam.cam.far = _old_far
	if player != null:
		player.ground_ref = 0.0
		player.bound = Player.BOUND


class _Tick extends Node:
	var cb: Callable
	func _process(dt: float) -> void:
		if cb.is_valid():
			cb.call(dt)


# ---------- 契约（同 city_level） ----------

func ground(x: float, z: float) -> float:
	return data.height(x, z)


func floor_at(x: float, z: float, y := INF) -> float:
	var h := data.height(x, z)
	var below := (maxf(y, h) + BODY_HEAD) if y < 1.0e8 else 1.0e9
	return maxf(h, _sh(x, z, below))


func spawn_point() -> Vector3:
	return _spawn


func spawn_yaw() -> float:
	return _spawn_yaw


func sky_arrive_h() -> float:
	return 120.0


func scene_bounds() -> Array:
	return [Vector3((data.lo.x + data.hi.x) * 0.5, 0.0, (data.lo.y + data.hi.y) * 0.5), 3000.0, 900.0]


func period() -> float:
	return 0.0


func wrap(p: Vector3) -> Vector3:
	return p


func near(p: Vector3, _ref: Vector3) -> Vector3:
	return p


func prewarm(_timeout := 10.0) -> float:
	for _i in 4:
		await get_tree().process_frame
	return 0.1


func stats_text() -> String:
	var p := player.global_position if player != null else Vector3.ZERO
	return "旧金山 · 金门大桥：楼 %d 栋 · 实心盒子 %d · 三角形 %d · 载入 %.0f ms · 最长帧 %.1f ms · FPS %d\n位置 (%.0f, %.0f, %.0f) %s" % [
		(data.meta["buildings"] as Array).size(), data.box_count(), tri_count, build_ms, worst_frame_ms, Engine.get_frames_per_second(),
		p.x, p.y, p.z, ["核心区", "城区", "远景区"][data.tier(p.x, p.z)]] + (("\n" + str(dk.call("stats_text"))) if dk != null else "") \
		+ (("\n" + str(brk.call("stats_text"))) if brk != null else "")


func layer_of(_p: Vector3) -> String:
	return "surface"


func points(_kind: String) -> Array:
	return []


func remote_blast(_p: Vector3, _r: float) -> void:
	pass


func find_spawn_near(center: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator = null) -> Vector3:
	var r := rng if rng != null else RandomNumberGenerator.new()
	for _i in 24:
		var q := center + Vector3.FORWARD.rotated(Vector3.UP, r.randf() * TAU) * r.randf_range(r_min, r_max)
		if _sh(q.x, q.z) == -INF:
			return Vector3(q.x, floor_at(q.x, q.z) + 0.05, q.z)
	return spawn_point()


func solid_at(p: Vector3) -> bool:
	return _sa(p)


func blocked(from: Vector3, to: Vector3) -> bool:
	var d := Vector2(to.x - from.x, to.z - from.z)
	var ln := d.length()
	if ln < 0.01:
		return false
	var y := from.y
	var n := int(ceilf(ln / 0.5))
	for i in range(1, n + 1):
		var q := Vector2(from.x, from.z) + d * (float(i) / float(n))
		var h := _fl(q.x, q.y, y)
		if h - y > STEP_UP:
			return true
		y = maxf(y, h) if h - y > 0.0 else y
	return false


func y_cap(p: Vector3) -> float:
	var cap := FLY_CAP
	var sc := _sc(p.x, p.z, p.y + 0.5)
	if sc < 1.0e8:
		cap = minf(cap, sc - BODY_H)
	return cap


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	worst_frame_ms = maxf(worst_frame_ms, dt * 1000.0)
	if _stats != null and _stats.visible:
		_stats.text = stats_text()
		_stats.position = Vector2(18.0, get_viewport().get_visible_rect().size.y - 110.0)
	_cel_env()
	_cel_lines()
	_tick_exit(dt)
	if player != null:
		_constrain(dt)


func _tick_exit(dt: float) -> void:
	if player == null or _exit_hint == null or _exit_sent:
		return
	if get_parent() != null and bool(get_parent().get("_switching")):
		return
	var y := player.global_position.y
	_tip_t = maxf(_tip_t - dt, 0.0)
	if y > EXIT_Y - 110.0:
		_exit_hint.text = "再往上飞 %d 米 · 离开金门大桥回主城" % maxi(int(EXIT_Y - y), 0)
		_exit_hint.visible = true
	elif _tip_t > 0.0 and not debug_keys:
		_exit_hint.text = "旧金山 · 金门大桥　往高空飞就能回主城"
		_exit_hint.visible = true
	else:
		_exit_hint.visible = false
	if y > EXIT_Y:
		_exit_sent = true
		_exit_hint.visible = false
		exit_requested.emit()


func _is_warp(mv: Vector2, dt: float) -> bool:
	var ln := mv.length()
	if ln <= WARP_MIN:
		return false
	for v: Vector3 in [_v_pre, player.velocity]:
		var e := Vector2(v.x, v.z) * dt
		var el := e.length()
		if el > 0.5 and ln <= el * 1.35 + 1.5 and mv.dot(e) >= 0.8 * ln * el:
			return false
	return true


## 同 city_level._constrain：头顶夹住、撞墙沿墙滑、地上走贴缓坡、夹进整张数据的范围
func _constrain(dt: float) -> void:
	var p := player.global_position
	if _last.x == INF:
		_last = p
	var air := player.st != Player.St.GROUND and player.st != Player.St.DIVE
	var mv := Vector2(p.x - _last.x, p.z - _last.z)
	if not _is_warp(mv, dt):
		var cap := minf(y_cap(Vector3(p.x, minf(p.y, _last.y), p.z)), y_cap(_last) + 6.0)
		if p.y > cap:
			p.y = cap
			if player.velocity.y > 0.0:
				player.velocity.y = 0.0
			ceil_bumps += 1 if _last.y < cap - 0.01 else 0
		if mv.length() > 0.0005:
			var np := _clip(Vector2(_last.x, _last.z), Vector2(p.x, p.z), minf(p.y, maxf(_last.y, p.y - 0.5)), air)
			if np.distance_to(Vector2(p.x, p.z)) > 0.0005:
				if absf(np.x - p.x) > 0.0005:
					player.velocity.x = 0.0
				if absf(np.y - p.z) > 0.0005:
					player.velocity.z = 0.0
				p.x = np.x
				p.z = np.y
				if _bump_t <= 0.0:
					wall_bumps += 1
				_bump_t = 0.5
		if player.st == Player.St.GROUND:
			var h := _fl(p.x, p.z, p.y)
			var rise := h - p.y
			if (rise > 0.02 and rise <= STEP_UP and (player.is_on_floor() or rise < 0.6)) \
					or (rise < -0.02 and rise >= -STEP_UP and player.velocity.y <= 0.01 and (player.is_on_floor() or rise > -0.6)):
				p.y = h
				_floor.global_position = Vector3(p.x, h - 1.0, p.z)
	var q := Vector3(clampf(p.x, data.lo.x + EDGE, data.hi.x - EDGE), p.y, clampf(p.z, data.lo.y + EDGE, data.hi.y - EDGE))
	if q.x != p.x:
		player.velocity.x = 0.0
	if q.z != p.z:
		player.velocity.z = 0.0
	player.global_position = q
	_last = q


func _wall_at(q: Vector2, y: float, air: bool) -> bool:
	var h := data.height(q.x, q.y)
	if air:
		if h - y > TERR_LIFT:
			return true
		return _sh(q.x, q.y, y + BODY_H - 0.05) - y > AIR_LIFT
	return _fl(q.x, q.y, y) - y > STEP_UP


func _clip(from: Vector2, to: Vector2, y: float, air: bool) -> Vector2:
	var d := to - from
	if d.length() < 0.0005:
		return to
	if _wall_at(from, y, air):
		return to
	var at := _sweep(from, to, y, air)
	if at == to:
		return to
	var rest := to - at
	var sx := _sweep(at, Vector2(at.x + rest.x, at.y), y, air) if absf(rest.x) > 0.0005 else at
	var sz := _sweep(at, Vector2(at.x, at.y + rest.y), y, air) if absf(rest.y) > 0.0005 else at
	return sx if sx.distance_squared_to(at) >= sz.distance_squared_to(at) else sz


func _sweep(from: Vector2, to: Vector2, y: float, air: bool) -> Vector2:
	var d := to - from
	var ln := d.length()
	if ln < 0.0005:
		return to
	var dn := d / ln
	var n := maxi(int(ceilf(ln / 0.3)), 1)
	var lo := 0.0
	var hit := -1.0
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		if _wall_at(from + d * t + dn * BODY_R, y, air):
			hit = t
			break
		lo = t
	if hit < 0.0:
		return to
	var hi := hit
	for k in 4:
		var mid := (lo + hi) * 0.5
		if _wall_at(from + d * mid + dn * BODY_R, y, air):
			hi = mid
		else:
			lo = mid
	return from + d * lo


func _fl(x: float, z: float, y: float) -> float:
	var h := data.height(x, z)
	return maxf(h, _sh(x, z, maxf(y, h) + BODY_HEAD))


func _fl_own(p: Vector3) -> float:
	var h := data.height(p.x, p.z)
	var y := maxf(p.y, h)
	if player.st != Player.St.GROUND and player.st != Player.St.DIVE:
		return maxf(h, _sh(p.x, p.z, y + AIR_LIFT))
	return maxf(h, _sh(p.x, p.z, y + BODY_HEAD))


func _jump_reach(y: float) -> float:
	var vy := maxf(player.velocity.y, 0.0)
	return y + vy * vy / (2.0 * Player.GRAVITY)


func _physics_process(dt: float) -> void:
	if player == null or data == null:
		return
	var p := player.global_position
	var h := _fl_own(p)
	_bump_t -= dt
	var air := player.st != Player.St.GROUND and player.st != Player.St.DIVE
	var warped := _last_phys.x == INF or Vector2(p.x, p.z).distance_to(_last_phys) > 4.0
	if air:
		if h > p.y + 0.02:
			player.global_position.y = h
			if player.velocity.y < 0.0:
				player.velocity.y = 0.0
	elif player.st == Player.St.GROUND and not warped:
		if h - p.y > STEP_UP:
			var hb2 := _fl(_last_phys.x, _last_phys.y, p.y)
			if not player.is_on_floor() and hb2 - p.y <= STEP_UP and h - p.y <= STEP_UP * 2.0 and player.velocity.y > -6.0 \
					and _jump_reach(p.y) >= h - STEP_UP and p.y + BODY_H + 0.5 < y_cap(p) + BODY_H:
				player.global_position.x = _last_phys.x
				player.global_position.z = _last_phys.y
				var my := p.y + MANTLE_SPD * dt
				player.global_position.y = my
				player.velocity.y = maxf(player.velocity.y, 0.0)
				_floor.global_position = Vector3(_last_phys.x, minf(hb2, my) - 1.0, _last_phys.y)
				_last_phys = Vector2(player.global_position.x, player.global_position.z)
				_last = player.global_position
				return
			var np := _clip(_last_phys, Vector2(p.x, p.z), p.y, false)
			player.global_position.x = np.x
			player.global_position.z = np.y
			p = player.global_position
			h = _fl_own(p)
		var rise := h - p.y
		if rise > 0.02 and rise <= STEP_UP:
			if player.is_on_floor() or rise < 0.6:
				player.global_position.y = h
			else:
				player.global_position.y = minf(h, p.y + MANTLE_SPD * dt)
			if player.velocity.y < 0.0:
				player.velocity.y = 0.0
		elif rise < -0.02 and rise >= -STEP_UP and player.velocity.y <= 0.01 and (player.is_on_floor() or rise > -0.6):
			player.global_position.y = h
	p = player.global_position
	player.ground_ref = lerpf(player.ground_ref, h, 1.0 - exp(-3.0 * dt))
	if p.y < h - 0.05:
		player.global_position.y = h
		if player.velocity.y < 0.0:
			player.velocity.y = 0.0
	_last_phys = Vector2(player.global_position.x, player.global_position.z)
	_floor.global_position = Vector3(_last_phys.x, h - 1.0, _last_phys.y)


# ---------- 镜头 ----------

func _cam_floor(x: float, z: float) -> float:
	return data.height(x, z)


func _cam_occl(x: float, z: float) -> float:
	var h := data.height(x, z)
	return maxf(h, _sh(x, z, player.global_position.y + 2.2))


# ---------- GM 面板「场景」页（2026-12-17 起原来 sfgate_test 里的 J / K / L 键并到 F10 面板） ----------

func gm_places() -> Array:
	return [["出生点", func() -> void: player.global_position = spawn_point()],
		["城区街道", func() -> void:      # 第二版的城区：Richmond 一条南北向的街（和 sf_boot 的街景机位同一处）
			player.global_position = Vector3(892.0, ground(892.0, 2928.0) + 0.5, 2928.0)]]


# ---------- DK-02 场景破坏（scripts/destruct_kit/，同纽约 ny_level） ----------

## 读 dk.bin.gz（_tasks/destruct_kit/sf_dk_bake.py 从 meta.json 烘的：全部 3676 栋楼的占地栅格 + 部件表），建 DK 世界节点、
## 把 768 米一块的楼网格登记进去（挨打的块才换 DK 材质）
func _build_dk() -> void:
	var dk_path := SfData.file_path("dk.bin.gz")
	if dk_path.is_empty():
		push_warning("[sfgate] 没有 dk.bin.gz（跑 _tasks/destruct_kit/sf_dk_bake.py）：楼不能拆")
		return
	# 下载缓存的修改时间只反映到达先后，新旧比对仅对工程内的烘焙结果有意义。
	if dk_path.begins_with("res://") and FileAccess.get_modified_time(SfData.file_path("meta.json")) > FileAccess.get_modified_time(dk_path) + 5:
		push_warning("[sfgate] meta.json 比 dk.bin.gz 新：楼改过要重跑 _tasks/destruct_kit/sf_dk_bake.py（不然拆的和看的对不上）")
	var g := DkGrid.new()
	var src := DkSrcSf.fill(g, dk_path, _bld_wc)
	if src.is_empty():
		return
	dk = DkLevel.attach(self, {"grid": g, "quad_shader": SH_DK_QUAD, "intact": _bldg_mis, "intact_mat": _mat_bldg_dk, "mobile": mobile,
		"quad_params": {"dk_tidx": src["tidx_tex"], "dk_atlas": src["atlas_tex"], "dk_ptab": src["ptab_tex"], "dk_r0": src["r0"], "dk_tn": src["tn"], "srgb_in": _srgb_in()},
		"floor": func(x: float, z: float, y: float) -> float: return floor_at(x, z, y), "solid": solid_at, "ground": ground, "color": _dk_color,
		"dust": Color(0.86, 0.82, 0.74)})


## DK 自检（--dk-shot / --dk-bench，scripts/destruct_kit/dk_bench.gd）的起点：出生点在桥上、附近没楼，改用 Presidio Landmark 西边的草地
## （往南 30 米再往东 71 米是这栋 25 米高的楼的西墙，墙前 35 米空地，镜头退得开；sf_dk_bake 的栅格里挑的）
## `--dk-at=x,z` 换个起点（例：`--dk-at=200,2456` = 西边一排四坡红瓦营房，看坡顶台阶 / 斜楼的体素样子）
func dk_test_point() -> Vector3:
	var at := Vector2(60.0, 2337.7)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dk-at="):
			var xs := a.substr(8).split(",")
			if xs.size() == 2:
				at = Vector2(float(xs[0]), float(xs[1]))
	return Vector3(at.x, data.height(at.x, at.y), at.y)


## 碎块颜色：一半外墙色、一半混凝土 / 室内；四坡顶的楼掺一点红瓦
func _dk_color(part: int) -> Color:
	var g: Object = dk.get("g")
	var pb: PackedInt32Array = g.get("p_bld")
	var ps: PackedInt32Array = g.get("p_style")
	var b := pb[part] if part > 0 and part < pb.size() else 0
	var r := randf()
	if r < 0.5:
		return _bld_wc[b] * randf_range(0.84, 1.0) if b < _bld_wc.size() else Color(0.9, 0.88, 0.82)
	if r < 0.62 and part < ps.size() and ps[part] == 2:
		return Color(0.80, 0.38, 0.25) * randf_range(0.85, 1.0)
	if r < 0.88:
		return Color(0.66, 0.64, 0.60) * randf_range(0.8, 1.05)
	return Color(0.88, 0.85, 0.80)


## Destruct 模式 4（同涩谷 / 纽约）：Destruct.blast / 联机同步来的爆破都走这里
func dx_city_blast(pos: Vector3, r: float, power: float, dir: Vector3, opts: Dictionary) -> bool:
	var hit := brk != null and bool(brk.call("blast", pos, r, power, dir))
	if dk == null:
		return hit
	return bool(dk.call("blast", pos, r, power, dir, bool(opts.get("quiet", false)))) or hit


func dx_city_trench(from: Vector3, to: Vector3, width: float, power: float) -> void:
	if brk != null:
		# 道具：沿线每 3 米按球打一下
		var d := to - from
		var n := maxi(int(ceil(minf(d.length(), 80.0) / 3.0)), 1)
		for i in n + 1:
			brk.call("blast", from + d * (float(i) / float(n)), width * 0.5 + 1.0, power, d.normalized())
	if dk != null:
		dk.call("trench", from, to, width, power)


## DK-04 桥上的整件道具（sf_props.gd 摆的时候登记在 wreck.brk）打得碎：着色器按道具号收掉、碰撞盒作废、碎块走 DK 的对象池，车 / 油桶会连锁炸。
## `--sf-no-break` = 不接（对照）
func _build_break() -> void:
	if OS.get_cmdline_user_args().has("--sf-no-break") or bridge == null:
		return
	var wr: Node = bridge.get("wreck")
	if wr == null:
		return
	var list: Array = wr.get("brk")
	if list.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var b: Node3D = DkBreak.new()
	b.set("mobile", mobile)
	for e: Array in list:
		b.call("add", e[0], e[1], int(e[2]), e[3])
	b.call("finish")
	for m: ShaderMaterial in (wr.get("brk_mats") as Array):
		b.call("bind", m)
	b.set("kill_box", data.kill_box)
	b.set("floor_fn", func(x: float, z: float, y: float) -> float: return floor_at(x, z, y))
	b.set("chain_fn", func(c: Vector3, r: float, pw: float, dir: Vector3) -> void: dx_city_blast(c, r, pw, dir, {}))
	if dk != null:
		b.set("debris", dk.get("debris"))
	add_child(b)
	brk = b
	print("[sfgate] 桥上能打碎的道具 %d 件（%.0f ms）" % [int(b.call("count")), float(Time.get_ticks_usec() - t0) / 1000.0])


## 碰撞：打过的列里楼体按 DK 体素答（实心盒子只答桥 / 道具这些不归 DK 管的），没打过的列照旧查盒子
func _sh(x: float, z: float, below := 1.0e9) -> float:
	if dk == null or not bool(dk.call("touched", x, z)):
		return data.solid_h(x, z, below)
	var best := data.solid_h_dk(x, z, below)
	var t := float(dk.call("top_below", x, z, below))
	if not is_nan(t):
		best = maxf(best, t)
	return best


func _sc(x: float, z: float, y: float) -> float:
	if dk == null or not bool(dk.call("touched", x, z)):
		return data.solid_ceil(x, z, y)
	var best := data.solid_ceil_dk(x, z, y)
	var t := float(dk.call("bottom_above", x, z, y))
	if not is_nan(t):
		best = minf(best, t)
	return best


func _sa(p: Vector3) -> bool:
	if dk == null or not bool(dk.call("touched", p.x, p.z)):
		return data.solid_at(p)
	if int(dk.call("vox", p)) == 1:
		return true
	return data.solid_at_dk(p)
