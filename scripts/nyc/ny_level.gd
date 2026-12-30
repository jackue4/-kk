extends Node3D
## NY-01 纽约 · 曼哈顿中城关卡（2026-12-10）：按 _tasks/worlds/newyork_midtown 的真实数据还原。
## - **世界按曼哈顿街网转正**：x 沿横街往东、z 沿大道往下城（-z = 上城，不是真北），楼几乎全是轴对齐盒子
## - 核心区 1 公里（帝国大厦、布莱恩特公园 + 纽约公共图书馆、中央车站、One Vanderbilt、美国银行大厦、先驱广场）：
##   1 米地形 / 2 米网格 / 1 米地类（人行道、斑马线）、行道树、出租车、楼顶水塔 / 檐口
## - 整张 3.5 公里的数据当外圈（时代广场、洛克菲勒、克莱斯勒、中央公园南、哈德逊园区、两条河）：楼照样立、能飞能站
## - 楼 = 市政多边形在转正后的 1 米格里画出来的屋顶矩形 + 高度不同处才立的墙（烘焙好的网格）；碰撞 = 同一批矩形当实心盒子
## - 画面走游戏的两段式三渲二（同涩谷 / 金门：shaders/cel/cel_light.gdshaderinc）
## 接法同金门：独立场景 scripts/nyc/nyc_test.tscn（= 主场景 + ny_boot.gd），不改 main.gd。往高空飞过 EXIT_Y 回主城。
## 故意不写 class_name：用 preload 引用。

signal exit_requested

const NyData := preload("res://scripts/nyc/ny_data.gd")
const CityCel := preload("res://scripts/city/city_cel.gd")
const SH_SKY := preload("res://shaders/city/city_sky.gdshader")
const SH_GROUND := preload("res://shaders/nyc/ny_ground.gdshader")
const SH_WATER := preload("res://shaders/nyc/ny_water.gdshader")
const SH_BLDG := preload("res://shaders/nyc/ny_bldg.gdshader")
const SH_BLDG_DK := preload("res://shaders/nyc/ny_bldg_dk.gdshader")
const SH_DK_QUAD := preload("res://shaders/nyc/ny_dk.gdshader")
const Destruct := preload("res://scripts/destruct.gd")
const Perf := preload("res://scripts/perf_kit/pk_level.gd")      # 通用稳帧套件（2026-12-11 PK-01）
const DkGrid := preload("res://scripts/destruct_kit/dk_grid.gd")
const DkLevel := preload("res://scripts/destruct_kit/dk_level.gd")
const DkSrcNy := preload("res://scripts/destruct_kit/dk_src_ny.gd")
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
const EXIT_Y := 600.0            # 最高的中央公园大厦 472 米 + 地面、帝国大厦天线 457 米：飞过这些还要有余量才回主城
const FLY_CAP := 660.0
const EDGE := 30.0               # 整张数据边上留的空

var player: Player
var cam: CameraRig
var font: Font
var mobile := false
var net: Node = null
var raid: Node = null
var cel_own := true               # 告诉 cel_mode.gd：这关的主光 / 环境光 / 雾自己管（SCN-12），别拿老大世界的配色盖
var data: NyData
var env: Environment
var sun: DirectionalLight3D
var quality_shadow_m := Vector2(200.0, 560.0)  # PF-115：声明本图近远距离，避免共用爆破接口的地图互套阴影档。
var debug_keys := false
var worst_frame_ms := 0.0
var wall_bumps := 0
var ceil_bumps := 0
var build_ms := 0.0
var tri_count := 0

# SCN-12：和涩谷白天同一套光（暗部天蓝、阳光干净微暖），金门用的也是这组
var cel := {"shadow": Color(0.69, 0.75, 0.875), "lit": Color(1.12, 1.09, 1.05), "haze": Color(0.68, 0.85, 0.985), "haze_k": 0.46,
		"glow": 0.35, "sat": 1.04, "con": 1.0, "bri": 1.0}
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
var _spawn_yaw := PI
## DK 通用场景破坏（scripts/destruct_kit/）：楼按 1 米体素打坏、打穿承重整段坍塌。没数据（老烘焙）就是 null，楼照旧不能拆
var dk: Node3D = null
var _bldg_mis: Array = []
var _mat_bldg_dk: ShaderMaterial


# ---------- 搭建 ----------

# 只有联机观光才延后建场。等待同房基线期间，取消候选不能改大厅的相机、环境与地板。
var room_candidate := false
var _room_active := false


func _ready() -> void:
	if room_candidate:
		process_mode = Node.PROCESS_MODE_DISABLED
		set_process_unhandled_input(false)
		return
	_build_level()


func activate_view(avatar: Player, camera: CameraRig) -> void:
	if not room_candidate or _room_active:
		return
	_room_active = true
	player = avatar
	cam = camera
	_build_level()
	process_mode = Node.PROCESS_MODE_INHERIT


func set_navigation(enabled: bool) -> void:
	# 补包或重连期间禁止旧位置触发离场。
	if room_candidate:
		set_process(enabled)
		set_physics_process(enabled)


func resume_exit() -> void:
	_exit_sent = false


func _build_level() -> void:
	process_priority = 10
	process_physics_priority = 50
	_started_us = Time.get_ticks_usec()
	# 入口已在大厅校验并传入数据，避免切场时重复解压高度层。独立预览仍可自行加载。
	if data == null:
		data = NyData.new()
	if data.meta.is_empty() and not data.load_all():
		_failed = true
		push_error("[nyc] 数据载入失败")
		return
	_build_env()
	# 同包对照仍走整文件、当帧建完的旧路径。普通路径先完成所有同步查询依赖。
	if data.baseline:
		_build_terrain()
		_build_water()
		_build_buildings()
	elif not room_candidate:
		_prepare_dk_material()
	# 纽约房间没有楼体破坏同步，碰撞始终使用与房间同源的完整楼盒。
	if not room_candidate:
		_build_dk()
	if data.baseline:
		_build_cars()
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
		cam.cam.far = 6000.0          # 整张数据对角 4.9 公里：远处靠雾收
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
	if not room_candidate:
		Destruct.attach(self)
	Perf.attach(self, {"sun": sun, "env": env, "dk": dk, "tier": (2 if OS.has_feature("web") else 1) if mobile else 0})
	_stage_us["sync"] = Time.get_ticks_usec() - _started_us
	if data.baseline:
		_finish_build()
	else:
		_builder = _Tick.new()
		_builder.cb = _build_frame
		add_child(_builder)


# PF-113a：导航在揭幕前会被关掉，建场由单独的子节点推进，不能依赖关卡的 _process。
# 不在全局帧信号上挂长协程，场景门退树即关闭流和丢弃尚未交付的数组。
const MeshStream := preload("res://scripts/nyc/ny_mesh_stream.gd")
const STAGES := ["core_cls", "core_mesh", "far_cls", "far_mesh", "skirt_mesh", "water", "bldg_mesh", "filler_mesh", "cars"]
const SLICE_US := 3500
var _builder: _Tick
var _stream: MeshStream
var _stage := 0
var _stage_us := {}
var _previous_stage := "sync"
var _started_us := 0
var _ready_for_view := false
var _failed := false
var _terrain: Node3D
var _tile_root: Node3D
var _tile_mat: ShaderMaterial
var _ground_noise: Texture2D


func view_ready() -> bool:
	return _ready_for_view


func view_failed() -> bool:
	return _failed


func _stop_build() -> void:
	if _builder != null:
		_builder.cb = Callable()
		if _builder.is_inside_tree():
			_builder.queue_free()
		_builder = null
	if _stream != null:
		_stream.close()
		_stream = null
	_terrain = null
	_tile_root = null
	_tile_mat = null
	_ground_noise = null


func _build_frame(dt: float) -> void:
	if is_queued_for_deletion():
		_stop_build()
		return
	var started := Time.get_ticks_usec()
	var stage: String = STAGES[_stage]
	var done := true
	match stage:
		"core_cls", "far_cls":
			_prepare_ground(stage == "core_cls")
		"water":
			_build_water()
		"cars":
			_build_cars()
		_:
			done = _advance_tiles(stage, started + SLICE_US)
	var elapsed := Time.get_ticks_usec() - started
	_stage_us[stage] = int(_stage_us.get(stage, 0)) + elapsed
	# 渲染提交耗时到下一帧才能看见，同时报上一段和本帧脚本耗时，便于主控对齐黑场日志。
	if elapsed >= 50000 or dt >= 0.05:
		print("[pf113a] frame=%d prev=%s dt_ms=%.1f stage=%s us=%d" % [Engine.get_process_frames(), _previous_stage, dt * 1000.0, stage, elapsed])
	_previous_stage = stage
	if _failed:
		push_error("[nyc] 建场失败：" + stage)
		_stop_build()
		return
	if done:
		_stage += 1
		if _stage == STAGES.size():
			_stop_build()
			_finish_build()


func _finish_build() -> void:
	build_ms = float(Time.get_ticks_usec() - _started_us) / 1000.0
	_ready_for_view = true
	print("[pf113a] baseline=", data.baseline, " stage_us=", _stage_us)
	print("[nyc] 载入 %.0f ms（读数据 %.0f）：楼 %d 栋、实心盒子 %d、三角形 %d" % [build_ms, data.load_ms, int(data.meta["buildings"]), data.box_count(), tri_count])


func _prepare_ground(core: bool) -> void:
	var info: Dictionary = data.meta["core" if core else "far"]
	var nx := int(info["size"] if core else info["cls_nx"])
	var nz := nx if core else int(info["cls_nz"])
	# 外圈两个字节：地类、到路沿的距离（SCN-12）
	var bytes := data.layer("core_cls.bin.gz" if core else "far_cls.bin.gz", nx * nz * (4 if core else 2))
	if bytes.is_empty():
		_failed = true
		return
	var tex := ImageTexture.create_from_image(Image.create_from_data(nx, nz, false, Image.FORMAT_RGBA8 if core else Image.FORMAT_RG8, bytes))
	if core:
		_ground_noise = _noise_tex(0.03, 3, 11)
		_terrain = Node3D.new()
		_terrain.name = "Terrain"
		add_child(_terrain)
	_tile_root = _terrain
	_tile_mat = _ground_mat(tex, Vector2(info["x0"], info["z0"]), Vector2(nx, nz) * float(info["res"]), core, _ground_noise)


func _advance_tiles(stage: String, deadline: int) -> bool:
	if _stream == null:
		var path := NyData.file_path(stage + ".bin.gz")
		if path.is_empty() and stage in ["skirt_mesh", "filler_mesh"]:
			return true
		_stream = MeshStream.new()
		if not _stream.open(path):
			_failed = true
			return false
		_stream.building = stage in ["bldg_mesh", "filler_mesh"]
		if _stream.building:
			if stage == "bldg_mesh":
				_tile_mat = ShaderMaterial.new()
				_tile_mat.shader = SH_BLDG
				_tile_mat.set_shader_parameter("srgb_in", _srgb_in())
			_tile_root = Node3D.new()
			_tile_root.name = "Buildings" if stage == "bldg_mesh" else "FarCity"
			add_child(_tile_root)
	for _i in 2:
		if Time.get_ticks_usec() >= deadline:
			return false
		var arrays := _stream.next_surface(deadline)
		if arrays.is_empty():
			_failed = _stream.failed
			return false
		_submit_tile(stage, arrays)
		_stream.submitted()
		if _stream.tile == _stream.total:
			_failed = _failed or _stream.failed
			_stream.close()
			_stream = null
			return true
		if _failed:
			return false
	return false


func _submit_tile(stage: String, arrays: Array) -> void:
	# 楼体 UV2.x 是种类、样式与 256 × DK 楼号（最大 543522），量化会串楼；
	# 衬底楼共用同一着色器，也保留原始通道。地形只有位置和法线，可用引擎压缩。
	var flags := 0 if _stream.building else Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
	if mesh.get_surface_count() != 1:
		_failed = true
		return
	var mi := MeshInstance3D.new()
	if _stream.building:
		mi.name = "B_%d_%d" % [_stream.key.x, _stream.key.y]
		if _stream.part > 0:
			mi.name = str(mi.name) + "_2"
	else:
		mi.name = "%s_%d" % [stage.trim_suffix("_mesh").capitalize(), _stream.tile]
	mi.mesh = mesh
	mi.material_override = _tile_mat
	if stage != "bldg_mesh":
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tile_root.add_child(mi)
	# 单机 DK 查询已同步就绪，楼块到达后逐一登记，保留原来的挨打换材质路径。
	if stage == "bldg_mesh" and dk != null:
		dk.call("add_intact", mi, _mat_bldg_dk)
	tri_count += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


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
	fn.seed = 91
	nt.noise = fn
	sm.set_shader_parameter("cloud_noise", nt)
	# SCN-12：和涩谷同一片晴天（天边浅青 → 湛蓝），云只留两三成。Boss 的天色也是改这几个参数、打完还原，别换成涩谷的 hb_clear 那套
	sm.set_shader_parameter("zenith", Vector3(0.02, 0.29, 0.865))
	sm.set_shader_parameter("horizon", Vector3(0.76, 0.93, 0.995))
	sm.set_shader_parameter("haze", Vector3(0.72, 0.89, 0.99))
	sm.set_shader_parameter("ground_c", Vector3(0.66, 0.84, 0.98))
	sm.set_shader_parameter("grad_pow", 0.42)
	sm.set_shader_parameter("cloud_lit", Vector3(1.0, 0.998, 0.99))
	sm.set_shader_parameter("cloud_mid", Vector3(0.88, 0.94, 0.995))
	sm.set_shader_parameter("cloud_dark", Vector3(0.70, 0.815, 0.965))
	sm.set_shader_parameter("cloud_cover", 0.60)
	var sky := Sky.new()
	sky.sky_material = sm
	# 环境光是纯色、反射关着，这张立方体图没人用：最小一档、分帧更新（同学院）
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 500.0
	env.fog_depth_end = 3600.0
	env.fog_depth_curve = 1.2
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = .001 if OS.has_feature("web") else 0.0      # 和大厅同一套着色器，见 ac_daynight.gd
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
	# 太阳在「上城偏西」、约 41° 高（街网转正后的方向，不是真实方位：画面优先）：
	# 出生点面朝下城看帝国大厦时太阳在背后左上，楼朝上城的那面和朝西的那面是亮面
	var sdir := Vector3(-0.50, 0.66, -0.56).normalized()      # 指向太阳
	sun.transform = Transform3D(Basis.looking_at(-sdir, Vector3.UP), Vector3.ZERO)
	sun.shadow_enabled = not OS.get_cmdline_user_args().has("--ny-noshadow")
	sun.shadow_blur = 0.0
	sun.shadow_opacity = 1.0
	sun.light_angular_distance = 0.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2
	# 手机两级级联（楼和树各少画两遍）；电脑四级
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if mobile else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_max_distance = 200.0 if mobile else 560.0
	sun.directional_shadow_split_1 = 0.25 if mobile else 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	_cel_env()


## 同 city_level._cel_env：环境光 = 暗部色、主光 = 受光色 − 暗部色（线性空间减）、线性色调映射；F9 调参面板的光照几项照样生效
func _cel_env() -> void:
	var tk := ["cool_k", "shadow_k", "warm_k", "lit_k", "haze_k", "glow_k", "env_sat", "env_contrast", "env_bright"]
	var sig := "%s%s" % [cel, sun.shadow_enabled]      # 画质档能中途开关影子，GL 的主光算法跟着换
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
	env.glow_hdr_threshold = 1.30
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_saturation = float(cel["sat"]) * Tune.val("env_sat") / Tune.default_of("env_sat")
	env.adjustment_contrast = float(cel["con"]) * Tune.val("env_contrast")
	env.adjustment_brightness = float(cel["bri"]) * Tune.val("env_bright")
	var ll := lit.srgb_to_linear()
	var ls := shadow.srgb_to_linear()
	var sc := Color(maxf(ll.r - ls.r, 0.0), maxf(ll.g - ls.g, 0.0), maxf(ll.b - ls.b, 0.0))
	if sun.shadow_enabled and not _srgb_in():
		# SCN-12（同涩谷）：GL 里带影子的主光是单独一遍、直接加在屏幕色上，差值也要在屏幕色里取；1.1 补回显示曲线暗端差的那一点
		sc = Color(maxf(lit.r - shadow.r, 0.0), maxf(lit.g - shadow.g, 0.0), maxf(lit.b - shadow.b, 0.0)).srgb_to_linear() * (PI * 1.1)
	var en := maxf(maxf(sc.r, sc.g), maxf(sc.b, 0.001))
	sun.light_color = Color(sc.r / en, sc.g / en, sc.b / en).linear_to_srgb()
	sun.light_energy = en


static func _tint(c: Color, k: float) -> Color:
	var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	return Color(maxf(l + (c.r - l) * k, 0.0), maxf(l + (c.g - l) * k, 0.0), maxf(l + (c.b - l) * k, 0.0))


## CelMode 只有电脑 Forward+ 才有：网页 / 手机上永远找不到，原来每帧把整棵场景树从头找一遍（2026-12-11 PK-01，同涩谷）
var _cel_wait := 0.0
var _env_t := 0.0

func _cel_lines(dt: float) -> void:
	if _cel_node == null or not is_instance_valid(_cel_node):
		_cel_wait -= dt
		if _cel_wait > 0.0 or RenderingServer.get_current_rendering_method() != "forward_plus":
			return
		_cel_wait = 2.0
		_cel_node = get_tree().root.find_child("CelMode", true, false)
		if _cel_node == null:
			return
	_cel_node.set("scene_lines", scene_lines)
	_cel_node.set("scene_far", scene_far)


static func _srgb_in() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(NyData.file_path(path)).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)


func _noise_tex(freq: float, octaves: int, sd: int) -> NoiseTexture2D:
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = freq
	fn.fractal_octaves = octaves
	fn.seed = sd
	nt.noise = fn
	return nt


func _build_terrain() -> void:
	var core: Dictionary = data.meta["core"]
	var far: Dictionary = data.meta["far"]
	var nt := _noise_tex(0.03, 3, 11)
	var cn := int(core["size"])
	var ct := ImageTexture.create_from_image(Image.create_from_data(cn, cn, false, Image.FORMAT_RGBA8, _bytes("core_cls.bin.gz")))
	var ft := ImageTexture.create_from_image(Image.create_from_data(int(far["cls_nx"]), int(far["cls_nz"]), false, Image.FORMAT_RG8, _bytes("far_cls.bin.gz")))
	var mc := _ground_mat(ct, Vector2(float(core["x0"]), float(core["z0"])), Vector2(cn, cn), true, nt)
	var mf := _ground_mat(ft, Vector2(float(far["x0"]), float(far["z0"])), Vector2(float(far["cls_nx"]) * float(far["res"]), float(far["cls_nz"]) * float(far["res"])), false, nt)
	var root := Node3D.new()
	root.name = "Terrain"
	add_child(root)
	# 曼哈顿地面几乎是平的，地形不投影（只接影子）：每级阴影级联少画 16 块
	_load_tiles(root, _bytes("core_mesh.bin.gz"), mc, "Core", false)
	_load_tiles(root, _bytes("far_mesh.bin.gz"), mf, "Far", false)
	# 数据外的衬底（16 米格、比 8 米那份低 0.3 米、压在它边下面一圈）
	if not NyData.file_path("skirt_mesh.bin.gz").is_empty():
		_load_tiles(root, _bytes("skirt_mesh.bin.gz"), mf, "Skirt", false)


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
	# 水面距离场也按已知尺寸一次解压，上传完不在后续建楼帧保留原始数据。
	var nx := int(far["cls_nx"])
	var nz := int(far["cls_nz"])
	var bytes := data.layer("water_dist.bin.gz", nx * nz * 2)
	if bytes.is_empty():
		_failed = true
		return
	var wt := ImageTexture.create_from_image(Image.create_from_data(nx, nz, false, Image.FORMAT_RG8, bytes))
	var m := ShaderMaterial.new()
	m.shader = SH_WATER
	m.set_shader_parameter("dist_tex", wt)
	m.set_shader_parameter("wave_noise", _noise_tex(0.02, 2, 5))
	m.set_shader_parameter("org", Vector2(float(far["x0"]), float(far["z0"])))
	m.set_shader_parameter("size_m", Vector2(float(far["cls_nx"]) * float(far["res"]), float(far["cls_nz"]) * float(far["res"])))
	m.set_shader_parameter("srgb_in", _srgb_in())
	var pm := PlaneMesh.new()
	pm.size = Vector2(16000.0, 16000.0)
	pm.subdivide_width = 31
	pm.subdivide_depth = 31
	var mi := MeshInstance3D.new()
	mi.name = "River"
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var c := (data.lo + data.hi) * 0.5
	mi.position = Vector3(c.x, data.sea, c.y)
	add_child(mi)


## 楼：烘焙好的网格（屋顶矩形 + 高度不同处才立的墙 + 檐口 / 设备间 / 水塔 / 尖顶 / 时代广场的广告屏），768 米一块。
## 顶点：pos / nrm / UV（墙 = 沿墙米数, 离楼脚高度；顶 = 世界 x, z）/ UV2（种类 × 32 + 样式, 楼高），颜色和窗格在 ny_bldg 着色器里按样式画
func _build_buildings() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SH_BLDG
	mat.set_shader_parameter("srgb_in", _srgb_in())
	_prepare_dk_material()
	_build_bldg_file("bldg_mesh.bin.gz", "Buildings", mat, true)
	# 数据外衬底上的「远处的城」：只给远看，不投影
	if not NyData.file_path("filler_mesh.bin.gz").is_empty():
		_build_bldg_file("filler_mesh.bin.gz", "FarCity", mat, false)


# 分帧路径在楼体到达前先接好单机破坏世界，材质由每张完整楼网格复用。
func _prepare_dk_material() -> void:
	_mat_bldg_dk = ShaderMaterial.new()
	_mat_bldg_dk.shader = SH_BLDG_DK
	_mat_bldg_dk.set_shader_parameter("srgb_in", _srgb_in())


func _build_bldg_file(file: String, nm: String, mat: ShaderMaterial, shadow: bool) -> void:
	var b := _bytes(file)
	var root := Node3D.new()
	root.name = nm
	add_child(root)
	var n := b.decode_u32(0)
	var o := 4
	for i in n:
		var kx := b.decode_s32(o)
		var kz := b.decode_s32(o + 4)
		var nv := b.decode_u32(o + 8)
		var ni := b.decode_u32(o + 12)
		o += 16
		var pos := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var nrm := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var uv := b.slice(o, o + nv * 8).to_vector2_array()
		o += nv * 8
		var uv2 := b.slice(o, o + nv * 8).to_vector2_array()
		o += nv * 8
		var ix := b.slice(o, o + ni * 4).to_int32_array()
		o += ni * 4
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "B_%d_%d" % [kx, kz]
		mi.mesh = m
		mi.material_override = mat
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		if shadow:
			_bldg_mis.append(mi)
		tri_count += ni / 3


## SurfaceTool 里加一个轴对齐盒子（中心 c、半尺寸 h），六个面
static func _add_box(st: SurfaceTool, c: Vector3, h: Vector3, col: Color) -> void:
	var faces := [
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.LEFT, Vector3.UP],
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD]]
	for fc: Array in faces:
		var n: Vector3 = fc[0]
		var u: Vector3 = fc[1]
		var v: Vector3 = fc[2]
		var o := c + n * h
		var uu := u * h
		var vv := v * h
		var p := [o - uu - vv, o + uu - vv, o + uu + vv, o - uu + vv]
		# 顺时针为正面：从法线方向看 p0 → p1 → p2 是逆时针（u × v = n），所以按 0 2 1 / 0 3 2 出
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(p[k])


## DK 通用场景破坏：读 dk.bin.gz（烘焙时选好的能拆的楼：中心 ±768 米），建 DK 世界节点、把楼网格登记进去（挨打的块才换 DK 材质）
func _build_dk() -> void:
	if NyData.file_path("dk.bin.gz").is_empty() or data.bpart.is_empty():
		push_warning("[nyc] 没有 DK 数据（老烘焙）：楼不能拆")
		return
	var g := DkGrid.new()
	var src := DkSrcNy.fill(g, NyData.file_path("dk.bin.gz"))
	if src.is_empty():
		return
	dk = DkLevel.attach(self, {"grid": g, "quad_shader": SH_DK_QUAD, "intact": _bldg_mis, "intact_mat": _mat_bldg_dk, "mobile": mobile,
		"quad_params": {"dk_part": src["part_tex"], "dk_ptab": src["ptab_tex"], "dk_r0": src["r0"], "dk_rsz": src["rsz"]},
		"floor": func(x: float, z: float, y: float) -> float: return floor_at(x, z, y), "solid": solid_at, "ground": ground, "color": _dk_color})


const _PAL := [Color(0.89, 0.84, 0.72), Color(0.89, 0.77, 0.58), Color(0.82, 0.45, 0.36), Color(0.66, 0.45, 0.38),
	Color(0.83, 0.84, 0.85), Color(0.89, 0.89, 0.87), Color(0.48, 0.68, 0.89), Color(0.50, 0.75, 0.87),
	Color(0.46, 0.60, 0.78), Color(0.89, 0.60, 0.44), Color(0.87, 0.84, 0.75), Color(0.86, 0.89, 0.93),
	Color(0.72, 0.88, 0.80), Color(0.89, 0.75, 0.65)]


## 碎块颜色：一半外墙色（玻璃幕墙的出玻璃片，a = 0）、一半混凝土 / 室内
func _dk_color(part: int) -> Color:
	var g: Object = dk.get("g")
	var ps: PackedInt32Array = g.get("p_style")
	var st := ps[part] if part > 0 and part < ps.size() else 4
	var r := randf()
	if r < 0.5:
		var c: Color = _PAL[clampi(st, 0, 13)]
		if st >= 6 and st <= 8:
			return Color(minf(c.r * 1.15 + 0.1, 1.0), minf(c.g * 1.1 + 0.1, 1.0), minf(c.b * 1.05 + 0.08, 1.0), 0.0)
		return c * randf_range(0.82, 1.0)
	if r < 0.85:
		return Color(0.64, 0.62, 0.59) * randf_range(0.8, 1.05)
	return Color(0.86, 0.83, 0.78)


## 车：核心区大道 / 横街上停着的车流（四成多是黄色出租车）。一个 MultiMesh；车身白、车窗深，实例色乘上去
func _build_cars() -> void:
	var raw := FileAccess.get_file_as_bytes(NyData.file_path("cars.bin"))
	var n := raw.decode_u32(0)
	if n == 0:
		return
	var f := raw.slice(4).to_float32_array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(1, 1, 1)
	var dark := Color(0.22, 0.24, 0.30)
	_add_box(st, Vector3(0, 0.62, 0), Vector3(0.95, 0.36, 2.25), white)          # 车身
	_add_box(st, Vector3(0, 1.22, 0.15), Vector3(0.82, 0.26, 1.15), dark)        # 车窗一圈
	_add_box(st, Vector3(0, 1.50, 0.15), Vector3(0.80, 0.04, 1.08), white)       # 车顶
	for sx: float in [-0.78, 0.78]:
		for sz: float in [-1.4, 1.4]:
			_add_box(st, Vector3(sx, 0.33, sz), Vector3(0.2, 0.33, 0.36), Color(0.12, 0.12, 0.14))
	var mesh := st.commit()
	var cols := [Color(1.0, 0.80, 0.12), Color(0.96, 0.96, 0.96), Color(0.18, 0.20, 0.26), Color(0.86, 0.22, 0.24), Color(0.26, 0.48, 0.86), Color(0.62, 0.66, 0.72)]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	for k in n:
		var j := k * 5
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, f[j + 3]), Vector3(f[j], f[j + 1], f[j + 2])))
		mm.set_instance_color(k, cols[int(f[j + 4]) % cols.size()])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Cars"
	mi.multimesh = mm
	mi.material_override = CityCel.flat(Color.WHITE, {"vcol": true, "spec": 0.35})
	add_child(mi)
	tri_count += n * mesh.get_faces().size() / 3


func _pick_spawn() -> void:
	# 第五大道、纽约公共图书馆门口（约 41 街），面朝下城：帝国大厦就在正前方 580 米
	var sp: Array = data.meta["spawn"]
	_spawn = Vector3(float(sp[0]), data.height(float(sp[0]), float(sp[2])) + 0.05, float(sp[2]))
	_spawn_yaw = PI


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui.layer = 4
	add_child(ui)
	var cr := Label.new()
	cr.text = "地图数据：USGS 3DEP · NYC Open Data · © OpenStreetMap contributors (ODbL)"
	cr.add_theme_font_size_override("font_size", 12)
	cr.add_theme_color_override("font_color", Color(1, 1, 1, 0.62))
	cr.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.12, 0.5))
	cr.add_theme_constant_override("outline_size", 3)
	if font != null:
		cr.add_theme_font_override("font", font)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if mobile:
		cr.set_anchors_preset(Control.PRESET_TOP_LEFT)
		cr.position = Vector2(336.0, 6.0)      # 小地图和它右边那列按钮的右边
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
	_stats.visible = OS.get_cmdline_user_args().has("--ny-stats")
	ui.add_child(_stats)


func _exit_tree() -> void:
	# 切图和断线都由场景门先退树，再归还内容包。
	_stop_build()
	_ready_for_view = false
	# 未激活的候选不曾接管相机，不能清掉当前关卡的回调。
	if room_candidate and not _room_active:
		return
	if not room_candidate:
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


# ---------- 契约（同 city_level / sf_level） ----------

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
	return 160.0


func scene_bounds() -> Array:
	return [Vector3((data.lo.x + data.hi.x) * 0.5, 0.0, (data.lo.y + data.hi.y) * 0.5), 3300.0, 900.0]


func period() -> float:
	return 0.0


func wrap(p: Vector3) -> Vector3:
	return p


func near(p: Vector3, _ref: Vector3) -> Vector3:
	return p


func prewarm(_timeout := 10.0) -> float:
	# 单机入口与房间揭幕共用完成条件，不能靠固定等待帧数猜测建场是否完成。
	while not view_ready():
		if _failed or not is_inside_tree() or is_queued_for_deletion():
			return 0.0
		await get_tree().process_frame
	for _i in 4:
		await get_tree().process_frame
	return 0.1 + float(await (load("res://scripts/perf_kit/pk_gl.gd") as GDScript).call("settle", get_tree()))


func stats_text() -> String:
	var p := player.global_position if player != null else Vector3.ZERO
	var dks := ("\n" + str(dk.call("stats_text"))) if dk != null else ""
	return "纽约 · 曼哈顿中城：楼 %d 栋 · 实心盒子 %d · 三角形 %d · 载入 %.0f ms · 最长帧 %.1f ms · FPS %d\n位置 (%.0f, %.0f, %.0f) %s" % [
		int(data.meta["buildings"]), data.box_count(), tri_count, build_ms, worst_frame_ms, Engine.get_frames_per_second(),
		p.x, p.y, p.z, ["核心区", "外圈", "数据外"][data.tier(p.x, p.z)]] + dks


func layer_of(_p: Vector3) -> String:
	return "surface"


func points(_kind: String) -> Array:
	return []


func remote_blast(_p: Vector3, _r: float) -> void:
	pass


## Destruct 模式 4（同涩谷 city_level）：Destruct.blast / 联机同步来的爆破都走这里
func dx_city_blast(pos: Vector3, r: float, power: float, dir: Vector3, opts: Dictionary) -> bool:
	if dk == null:
		return false
	return bool(dk.call("blast", pos, r, power, dir, bool(opts.get("quiet", false))))


func dx_city_trench(from: Vector3, to: Vector3, width: float, power: float) -> void:
	if dk != null:
		dk.call("trench", from, to, width, power)


# ---------- 碰撞（打过的列：楼体按 DK 体素答，别的盒子照旧） ----------

func _sh(x: float, z: float, below := 1.0e9) -> float:
	if dk == null or not bool(dk.call("touched", x, z)):
		return data.solid_h(x, z, below)
	var best := data.solid_h_dk(x, z, below, (dk.get("g") as Object).get("b_cut"))
	var t := float(dk.call("top_below", x, z, below))
	if not is_nan(t):
		best = maxf(best, t)
	return best


func _sc(x: float, z: float, y: float) -> float:
	if dk == null or not bool(dk.call("touched", x, z)):
		return data.solid_ceil(x, z, y)
	var best := data.solid_ceil_dk(x, z, y, (dk.get("g") as Object).get("b_cut"))
	var t := float(dk.call("bottom_above", x, z, y))
	if not is_nan(t):
		best = minf(best, t)
	return best


func _sa(p: Vector3) -> bool:
	if dk == null or not bool(dk.call("touched", p.x, p.z)):
		return data.solid_at(p)
	var v := int(dk.call("vox", p))
	if v == 1:
		return true
	return data.solid_at_dk(p, (dk.get("g") as Object).get("b_cut"))


func find_spawn_near(center: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator = null) -> Vector3:
	var r := rng if rng != null else RandomNumberGenerator.new()
	for _i in 24:
		var q := center + Vector3.FORWARD.rotated(Vector3.UP, r.randf() * TAU) * r.randf_range(r_min, r_max)
		if _sh(q.x, q.z) == -INF and data.in_data(q.x, q.z, EDGE):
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
	_env_t -= dt
	if _env_t <= 0.0:
		_env_t = 0.2
		_cel_env()
	_cel_lines(dt)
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
		_exit_hint.text = "再往上飞 %d 米 · 离开纽约回主城" % maxi(int(EXIT_Y - y), 0)
		_exit_hint.visible = true
	elif _tip_t > 0.0 and not debug_keys:
		_exit_hint.text = "纽约 · 曼哈顿中城　往高空飞就能回主城"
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


## 同 sf_level._constrain：头顶夹住、撞墙沿墙滑、地上走贴缓坡、夹进整张数据（转了 28° 的方块）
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
	var c := data.clamp_in(p.x, p.z, EDGE)
	if c.x != p.x or c.y != p.z:
		player.velocity.x = 0.0
		player.velocity.z = 0.0
	var q := Vector3(c.x, p.y, c.y)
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


# ---------- GM 面板「场景」页（2026-12-17 起原来 nyc_test 里的 J / K / L 键并到 F10 面板） ----------

func gm_places() -> Array:
	return [["出生点", func() -> void: player.global_position = spawn_point()],
		["时代广场", func() -> void:
			var t: Array = data.meta["landmarks"].get("Times Square", [-300.0, -680.0])
			player.global_position = Vector3(float(t[0]), ground(float(t[0]), float(t[1])) + 0.5, float(t[1]))]]

