extends Node3D
## 涩谷全向十字路口（2026-12-09 新关卡）：按 GSI 高程 + PLATEAU 实测楼高 + OSM 路网还原路口周围 1 公里（核心 ±512 米能拆，外圈到 ±1024 米是远景）。
## 楼是网格不是方块：完整的楼 = 烘好的立面网格；打到的地方换成 0.5 米体素，打穿承重就整段坍塌（city_world.gd）。
## 关卡契约同 ex_level（solid_at / blocked / y_cap / floor_at …），主角移动的约束照抄 ex_level（地形是平滑的，没有方块台阶）。
## 启动：`Godot --path . res://scripts/city/city_test.tscn`（不改 main.gd，见 city_boot.gd）。
## 调试键：G 在准星处炸一下（小）/ H 大炸（容易塌）/ J 显示统计 / K 回路口。
## 故意不写 class_name：用 preload 引用。

signal exit_requested
## 12-09 晚循环世界：人飞过接缝被折回到另一头的那一帧发（offset = 这一下挪了多少，±period）。
## 关卡里别的跟着人走的东西（怪、boss、它们的特效）接这个信号一起挪；固定的点比距离前先用 near(p, 人)
signal wrapped(offset: Vector3)

const CityData := preload("res://scripts/city/city_data.gd")
const CityWorld := preload("res://scripts/city/city_world.gd")
const Destruct := preload("res://scripts/destruct.gd")
const SH_SKY := preload("res://shaders/city/city_sky.gdshader")
const Tune := preload("res://scripts/cel/cel_tune.gd")
const CelMode := preload("res://scripts/cel/cel_mode.gd")

const STEP_UP := 1.2            # 平滑地形 + 路沿：1.2 米以内走上去（瓦砾堆也是），再高是墙
const BODY_HEAD := 1.6
const BODY_H := 2.1
const BODY_R := 0.42
const AIR_LIFT := 1.0
const TERR_LIFT := 2.25
const RAMP_MIN := 0.55
const RAMP_K := 0.4
const RAMP_MAX := 1.5
const MANTLE_SPD := 12.0
const RAMP_DIRS: Array[Vector2] = [Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(0.0, -1.0),
		Vector2(0.7071, 0.7071), Vector2(-0.7071, 0.7071), Vector2(0.7071, -0.7071), Vector2(-0.7071, -0.7071)]
const WARP_MIN := 6.0
## 老数据（meta 里没有 period）才用的边界；12-09 晚起循环世界、没有边界（用户：「从一头飞到另一头，不要空气墙阻挡的感觉」）
const BOUND := 560.0
## 折回时一起挪的特效：离人这么近的（Vfx.root 下的）
const WRAP_FX_R := 400.0
const FLY_CAP := 420.0
## 2026-12-09 用户：「将这个地图作为一个单独的关卡上传到游戏内，元婴可进」→ 主城头顶第 5 颗星球（hub_planets.gd），main._enter_level("city") 建。
## 没有搜打撤管理器（raid = null）：回主城 = 往高空飞（星球的口径：主城往上飞进星球，这里往上飞出去），飞过 EXIT_Y 发 exit_requested；死了 main 照常送回主城
const EXIT_Y := 360.0
## 出生：路口东南角（八公口那边）朝西北看 QFRONT / 109 方向（参考图的机位）
const SPAWN := Vector3(22.0, 0.0, 26.0)
const SPAWN_YAW := 0.85

var player: Player
var cam: CameraRig
var font: Font
var mobile := false
var net: Node = null
var raid: Node = null
var data: CityData
var world: CityWorld
var env: Environment
var sun: DirectionalLight3D
var debug_keys := false          # 调试键（G / H 在准星处炸、J 统计、K 回出生点）：只在 city_test.tscn 里开（city_boot 设），正式关卡里不响应
var _exit_sent := false
var _exit_hint: Label
var _tip_t := 6.0                # 进图后顶上那句「往高空飞就回主城」显示的秒数
## 三渲二的明暗（屏幕色，12-09 晚用户：「天空过曝了…三渲二的感觉有点弱，强化一下日漫赛璐璐风」）：
## shadow = 暗部（= 环境光：不受光的面 = 固有色 × 它，受光面的六成左右、偏蓝紫）、lit = 受光面（主光 = lit − shadow）；
## haze = 远景淡进的天色、haze_k 浓度；glow 辉光；sat / con / bri 整体调色。游戏里 F9 调参面板的「光照 / 整体画面」几项照样乘上去
var cel := {"shadow": Color(0.58, 0.62, 0.82), "lit": Color(1.05, 1.0, 0.91), "haze": Color(0.76, 0.86, 0.98), "haze_k": 0.36,
		"glow": 0.35, "sat": 1.04, "con": 1.0, "bri": 1.0}
var _cel_sig := ""
var _cel_node: Node = null
## 场景描线（楼 / 地面 / 街景的轮廓）：画面里的线是 cel_mode 的描边那一趟（电脑 Forward+、三渲二 3 档才有），这里只告诉它场景也描、描到多远
var scene_lines := 0.7
var scene_far := 300.0
var worst_frame_ms := 0.0
var wall_bumps := 0
var ceil_bumps := 0
var wraps := 0                   # 自检：折回了几次

var _floor: StaticBody3D
var _last := Vector3(INF, 0, 0)
var _last_phys := Vector2(INF, 0)
var _bump_t := 0.0
var _v_pre := Vector3.ZERO
var _early: Node
var _old_far := 4000.0
var _old_hook: Callable
var _stats: Label
var _flare: Control
var _flare_k := 0.0


# ---------- 搭建 ----------

func _ready() -> void:
	process_priority = 10
	process_physics_priority = 50
	data = CityData.new()
	if not data.load_all():
		push_error("[city] 数据载入失败")
		return
	_build_env()
	world = CityWorld.new()
	world.name = "City"
	world.mobile = mobile
	world.target = player
	add_child(world)
	world.setup(data)
	_old_hook = Vfx.terrain_hook
	Destruct.attach(self)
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
		cam.cam.far = 2600.0      # 循环世界：四周 8 个邻格的复制体至少还有一整格（1920 米）远，雾 + 远处小到看不清
		cam.floor_fn = _cam_floor
		cam.occl_fn = _cam_occl
	if player != null:
		player.bound = 1.0e9
		var sp := spawn_point()
		player.ground_ref = sp.y
		_floor.global_position = sp - Vector3(0, 1.0, 0)
	_early = _Tick.new()
	(_early as _Tick).cb = func(_dt: float) -> void:
		if player != null:
			_v_pre = player.velocity
	_early.process_priority = -100
	add_child(_early)
	print("[city] 载入 %.0f ms：楼 %d 栋（能拆 %d）、楼体网格 %d 格" % [data.load_ms, data.count - 1, int(data.meta.get("core_buildings", 0)), data.tiles.size()])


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
	fn.seed = 31
	nt.noise = fn
	sm.set_shader_parameter("cloud_noise", nt)
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128 if mobile else Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 220.0
	env.fog_depth_end = 1500.0
	env.fog_depth_curve = 1.3
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.0
	env.fog_height_density = 0.0
	env.adjustment_enabled = true
	# 三渲二不要会出渐变 / 噪点的东西（屏幕空间 AO、反射、全局光照）：暗部是一整块干净的蓝紫
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	for i in 7:
		env.set_glow_level(i, 1.0 if i >= 2 and i <= 5 else 0.0)
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	# 太阳在正西偏北一点、约 35°高：从出生点（路口东南角）朝西北看，太阳在画面左上（参考图左上角的太阳 + 光晕），朝镜头的楼面半逆光
	var sdir := Vector3(-0.90, 0.42, -0.10).normalized()      # 指向太阳
	sun.transform = Transform3D(Basis.looking_at(-sdir, Vector3.UP), Vector3.ZERO)
	sun.shadow_enabled = true
	# 硬阴影（三渲二的投影一刀切：阴影值过 0.5 的阈值，软阴影的抖动会变成满地小黑点）
	sun.shadow_blur = 0.0
	sun.shadow_opacity = 1.0
	sun.light_angular_distance = 0.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_max_distance = 140.0 if mobile else 380.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	_env_args()
	_cel_env()


## 每帧（只在参数变了时真改）：环境光 = 暗部色、主光 = 受光色 − 暗部色、线性色调映射、淡雾、辉光、调色。
## 做法同 scripts/cel/cel_mode.gd 的 _process（那边认不出城市关卡、不管这里），F9 调参面板的光照几项在这里照样生效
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
	# 主光 = 受光色 − 暗部色，在线性空间里减（光是线性相加的；在屏幕色里直接减，受光面会偏粉灰、不是想要的暖白）
	var ll := lit.srgb_to_linear()
	var ls := shadow.srgb_to_linear()
	var sc := Color(maxf(ll.r - ls.r, 0.0), maxf(ll.g - ls.g, 0.0), maxf(ll.b - ls.b, 0.0))
	var en := maxf(maxf(sc.r, sc.g), maxf(sc.b, 0.001))
	sun.light_color = Color(sc.r / en, sc.g / en, sc.b / en).linear_to_srgb()
	sun.light_energy = en


func _cel_lines() -> void:
	if _cel_node == null or not is_instance_valid(_cel_node):
		_cel_node = get_tree().root.find_child("CelMode", true, false)
		if _cel_node == null:
			return
	_cel_node.set("scene_lines", scene_lines)
	_cel_node.set("scene_far", scene_far)


## k = 1 原色；0 = 同亮度的灰；> 1 色相不变、离灰更远（同 cel_mode）
static func _tint(c: Color, k: float) -> Color:
	var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	return Color(maxf(l + (c.r - l) * k, 0.0), maxf(l + (c.g - l) * k, 0.0), maxf(l + (c.b - l) * k, 0.0))


## 调光照用：`-- --cenv=shr:0.5,shg:0.58,shb:0.89,ltr:1.05,ltg:1,ltb:0.9,glow:0.35,haze:0.4,sat:1.06,con:1,bri:1,shd:380,split:4,lines:0.7`
func _env_args() -> void:
	for a: String in OS.get_cmdline_user_args():
		if not a.begins_with("--cenv="):
			continue
		for kv: String in a.get_slice("=", 1).split(","):
			var k := kv.get_slice(":", 0)
			var v := float(kv.get_slice(":", 1))
			var sh: Color = cel["shadow"]
			var lt: Color = cel["lit"]
			match k:
				"shr": sh.r = v
				"shg": sh.g = v
				"shb": sh.b = v
				"ltr": lt.r = v
				"ltg": lt.g = v
				"ltb": lt.b = v
				"glow": cel["glow"] = v
				"haze": cel["haze_k"] = v
				"sat": cel["sat"] = v
				"con": cel["con"] = v
				"bri": cel["bri"] = v
				"lines": scene_lines = v
				"shd": sun.directional_shadow_max_distance = v
				"split": sun.directional_shadow_mode = (DirectionalLight3D.SHADOW_ORTHOGONAL if v < 1.5 else (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if v < 3.0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS))
			cel["shadow"] = sh
			cel["lit"] = lt
		print("[city] 光照参数 ", a)


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui.layer = 4
	add_child(ui)
	_flare = _Flare.new()
	_flare.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_flare)
	# 地图数据出处（OSM 的 ODbL 要求公开发布时看得见）：电脑放左下角，手机左下是摇杆，放左上角
	var cr := Label.new()
	cr.text = "地图数据：国土地理院 · 国土交通省 Project PLATEAU · © OpenStreetMap contributors (ODbL)"
	cr.add_theme_font_size_override("font_size", 12)
	cr.add_theme_color_override("font_color", Color(1, 1, 1, 0.62))
	cr.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.12, 0.5))
	cr.add_theme_constant_override("outline_size", 3)
	if font != null:
		cr.add_theme_font_override("font", font)
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if mobile:
		cr.set_anchors_preset(Control.PRESET_TOP_LEFT)
		cr.position = Vector2(206.0, 8.0)      # 2026-12-10 左上角是小地图了（hud.gd / level_minimap.gd，圆盘 16 ~ 194）：挪到它右边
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
	_stats.visible = OS.get_cmdline_user_args().has("--city-stats")
	ui.add_child(_stats)


## 太阳光晕（参考图左上角那团）：太阳在画面里、没被楼挡住才有；沿「太阳 → 画面中心」那条线摆几个光圈 + 一圈星芒
class _Flare extends Control:
	var sun_px := Vector2.ZERO
	var k := 0.0
	var _ring: Texture2D
	var _glow: Texture2D
	var _hex: Texture2D

	func _ready() -> void:
		_ring = _make(func(r: float) -> float: return exp(-pow((r - 0.8) / 0.08, 2.0)) * 0.7 + exp(-r * r * 6.0) * 0.12)
		_glow = _make(func(r: float) -> float: return pow(maxf(1.0 - r, 0.0), 2.2))
		_hex = _make(func(r: float) -> float: return clampf((0.92 - r) * 12.0, 0.0, 1.0) * (0.35 + 0.65 * r))

	func _make(f: Callable) -> Texture2D:
		var n := 128
		var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
				var a := clampf(float(f.call(r)), 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		return ImageTexture.create_from_image(img)

	func _draw() -> void:
		if k <= 0.01:
			return
		var sz := size
		var c := sz * 0.5
		var s := sz.y
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = add
		# 太阳本体的大光晕
		var g := s * 0.55
		draw_texture_rect(_glow, Rect2(sun_px - Vector2(g, g) * 0.5, Vector2(g, g)), false, Color(1.0, 0.94, 0.82, 0.55 * k))
		var g2 := s * 0.16
		draw_texture_rect(_glow, Rect2(sun_px - Vector2(g2, g2) * 0.5, Vector2(g2, g2)), false, Color(1.0, 1.0, 0.96, 0.9 * k))
		# 星芒：几道细长条
		for i in 6:
			var a := float(i) * PI / 6.0 + 0.2
			var dir := Vector2(cos(a), sin(a))
			var ln := s * (0.42 if i % 2 == 0 else 0.22)
			var w := s * 0.006
			var pts := PackedVector2Array([sun_px - dir * ln, sun_px + dir.orthogonal() * w, sun_px + dir * ln, sun_px - dir.orthogonal() * w])
			draw_colored_polygon(pts, Color(1.0, 0.95, 0.86, 0.22 * k))
		# 光圈：沿太阳 → 中心
		var axis := c - sun_px
		var ghosts := [[0.35, 0.05, Color(1.0, 0.7, 0.4, 0.16), 1], [0.62, 0.09, Color(0.5, 1.0, 0.7, 0.10), 2], [0.85, 0.03, Color(1.0, 0.9, 0.6, 0.22), 1],
				[1.25, 0.14, Color(0.6, 0.7, 1.0, 0.09), 0], [1.55, 0.06, Color(1.0, 0.5, 0.8, 0.12), 2], [1.9, 0.22, Color(0.7, 0.9, 1.0, 0.07), 0]]
		for gh: Array in ghosts:
			var p := sun_px + axis * float(gh[0])
			var r := s * float(gh[1])
			var tex: Texture2D = [_ring, _glow, _hex][int(gh[3])]
			var col: Color = gh[2]
			col.a *= k
			draw_texture_rect(tex, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


func _exit_tree() -> void:
	if _cel_node != null and is_instance_valid(_cel_node):
		_cel_node.set("scene_lines", 0.0)
	# 硬阴影是全局设置：三渲二开着（cel_mode ≥ 1 档）就是它要的，关着的时候还原项目设置
	if CelMode.level == 0:
		RenderingServer.directional_soft_shadow_filter_set_quality(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)) as RenderingServer.ShadowQuality)
	Destruct.detach(self)
	Vfx.terrain_hook = _old_hook if _old_hook.is_valid() else Callable()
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


# ---------- 契约 ----------

func ground(x: float, z: float) -> float:
	return data.height(x, z)


func floor_at(x: float, z: float, y := INF) -> float:
	var h := data.height(x, z)
	var below := (maxf(y, h) + BODY_HEAD) if y < 1.0e8 else 1.0e9
	return maxf(h, world.solid_h(x, z, below))


func spawn_point() -> Vector3:
	return Vector3(SPAWN.x, floor_at(SPAWN.x, SPAWN.z) + 0.05, SPAWN.z)


func spawn_yaw() -> float:
	return SPAWN_YAW


## 从主城星球跳过来：一睁眼在路口上空这么高（main._enter_level 用）
func sky_arrive_h() -> float:
	return 70.0


## 背景虚化（back_blur.gd）的范围：人周围 640 米以内清楚，再往外慢慢虚（12-09 晚循环世界起跟着人走：在接缝那儿也一样）
func scene_bounds() -> Array:
	if data != null and data.period > 0.0 and player != null:
		return [Vector3(player.global_position.x, 0.0, player.global_position.z), 640.0, 420.0]
	return [Vector3.ZERO, 640.0, 420.0]


# ---------- 循环世界 ----------

## 世界周期（米），0 = 不循环
func period() -> float:
	return data.period if data != null else 0.0


## 坐标折回循环的那一格 [-period/2, period/2)
func wrap(p: Vector3) -> Vector3:
	return data.wrap(p) if data != null else p


## 固定点 p 离 ref 最近的那个「像」（比距离 / 算朝向前先用它）
func near(p: Vector3, ref: Vector3) -> Vector3:
	return data.near(p, ref) if data != null else p


## 人出了那一格（|x| 或 |z| > period/2）：整个挪到另一头。地形 / 楼 / 街景两头一模一样（邻格复制体），
## 镜头的平滑缓存、身上的拖尾 / 披风 / 悬浮的刀、身边的特效一起挪，看上去什么都没发生
func _wrap_player() -> void:
	var P := period()
	if P <= 0.0:
		return
	var p := player.global_position
	var h := P * 0.5
	var off := Vector3.ZERO
	if p.x >= h:
		off.x = -P
	elif p.x < -h:
		off.x = P
	if p.z >= h:
		off.z = -P
	elif p.z < -h:
		off.z = P
	if off == Vector3.ZERO:
		return
	wraps += 1
	player.global_position = p + off
	_last += off
	if _last_phys.x != INF:
		_last_phys += Vector2(off.x, off.z)
	_floor.global_position += off
	for k: String in ["_lsword_tail", "_dodge_from"]:
		var v: Variant = player.get(k)
		if v is Vector3:
			player.set(k, (v as Vector3) + off)
	_shift_tree(player, off)
	if Vfx.root != null and is_instance_valid(Vfx.root):
		for ch: Node in Vfx.root.get_children():
			if ch is Node3D and (ch as Node3D).global_position.distance_to(p) < WRAP_FX_R:
				_shift_node(ch as Node3D, off)
			elif ch.get("_pts") is PackedVector3Array:
				_shift_node(ch as Node3D, off)       # 世界坐标的拖尾（节点在原点、点是世界坐标）：看它的点离人近不近
	if cam != null:
		for k: String in ["_rq_piv", "_fly_piv", "_piv_prev", "_tp_prev", "_eye", "_rq_focus_p", "_rq_follow_p", "_req_piv"]:
			var v: Variant = cam.get(k)
			if v is Vector3 and (v as Vector3).is_finite():
				cam.set(k, (v as Vector3) + off)
		cam.global_position += off
	wrapped.emit(off)


## 一个节点挪 off：世界坐标的点列（拖尾 _pts、披风 _pos / _prev / _last）挪点；自己放在世界里的（top_level）挪位置
func _shift_node(n: Node3D, off: Vector3) -> void:
	var pts: Variant = n.get("_pts")
	if pts is PackedVector3Array:
		var a := pts as PackedVector3Array
		if a.is_empty() or a[a.size() - 1].distance_to(player.global_position - off) > WRAP_FX_R:
			return
		for i in a.size():
			a[i] += off
		n.set("_pts", a)
		return
	if n.get("_prev") is PackedVector3Array and n.get("_pos") is PackedVector3Array:
		for k: String in ["_pos", "_prev"]:
			var b := n.get(k) as PackedVector3Array
			for i in b.size():
				b[i] += off
			n.set(k, b)
		if n.get("_last") is Vector3:
			n.set("_last", (n.get("_last") as Vector3) + off)
		return
	n.global_position += off


func _shift_tree(root: Node, off: Vector3) -> void:
	for ch: Node in root.get_children():
		if ch is Node3D:
			var n := ch as Node3D
			if n.get("_pts") is PackedVector3Array or (n.get("_prev") is PackedVector3Array and n.get("_pos") is PackedVector3Array):
				_shift_node(n, off)
			elif n.top_level:
				n.global_position += off
		_shift_tree(ch, off)


## 回主城：飞到 EXIT_Y 以上就走；快到了在顶上提示还差多少米。进图头几秒也提示一句怎么回去
func _tick_exit(dt: float) -> void:
	if player == null or _exit_hint == null or _exit_sent:
		return
	if get_parent() != null and bool(get_parent().get("_switching")):
		return          # 还在载入 / 跳跃到达的演出里：提示等画面出来了再开始计时
	var y := player.global_position.y
	_tip_t = maxf(_tip_t - dt, 0.0)
	if y > EXIT_Y - 110.0:
		_exit_hint.text = "再往上飞 %d 米 · 离开涩谷回主城" % maxi(int(EXIT_Y - y), 0)
		_exit_hint.visible = true
	elif _tip_t > 0.0 and not debug_keys:
		_exit_hint.text = "涩谷 · 往高空飞就能回主城"
		_exit_hint.visible = true
	else:
		_exit_hint.visible = false
	if y > EXIT_Y:
		_exit_sent = true
		_exit_hint.visible = false
		exit_requested.emit()


func prewarm(_timeout := 10.0) -> float:
	# 楼的着色器 / 碎块材质先编一遍：在画面外放一块碎块、一团尘
	world.debris.piece(spawn_point() + Vector3(0, -30, 0), Vector3.ZERO, Vector3.ONE * 0.2, Color.GRAY)
	world.debris.dust(spawn_point() + Vector3(0, -30, 0), Vector3.ZERO, 0.2, 0.2)
	for _i in 4:
		await get_tree().process_frame
	return 0.1


func stats_text() -> String:
	return "涩谷全向十字路口：楼 %d 栋（能拆 %d）· 载入 %.0f ms · 最长帧 %.1f ms · FPS %d\n%s" % [
		data.count - 1, int(data.meta.get("core_buildings", 0)), data.load_ms, worst_frame_ms, Engine.get_frames_per_second(), world.stats_text()]


func layer_of(_p: Vector3) -> String:
	return "surface"


func points(_kind: String) -> Array:
	return []


func remote_blast(p: Vector3, r: float) -> void:
	Destruct.blast(p, r, 1.0, Vector3.ZERO, {"remote": true})


func find_spawn_near(center: Vector3, r_min: float, r_max: float, rng: RandomNumberGenerator = null) -> Vector3:
	var r := rng if rng != null else RandomNumberGenerator.new()
	for _i in 24:
		var q := center + Vector3.FORWARD.rotated(Vector3.UP, r.randf() * TAU) * r.randf_range(r_min, r_max)
		if data.bid_at(q.x, q.z) == 0:
			return Vector3(q.x, floor_at(q.x, q.z) + 0.05, q.z)
	return spawn_point()


func solid_at(p: Vector3) -> bool:
	return world.solid_at(p)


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
	var sc := world.solid_ceil(p.x, p.z, p.y + 0.5)
	if sc < 1.0e8:
		cap = minf(cap, sc - BODY_H)
	return cap


## Destruct 第 4 种（城市）：楼按体素打坏 + 街上的灯杆 / 树 / 车 / 广告
func dx_city_blast(pos: Vector3, r: float, power: float, dir: Vector3, opts: Dictionary) -> bool:
	world.props.on_blast(pos, r, dir, power)
	var did := world.blast(pos, r, power, dir, {"quiet": bool(opts.get("quiet", false))})
	return did


func dx_city_trench(from: Vector3, to: Vector3, width: float, power: float) -> void:
	var n := clampi(int(ceil(from.distance_to(to) / maxf(width, 1.5))), 1, 24)
	for i in n + 1:
		var p := from.lerp(to, float(i) / float(n))
		world.props.on_blast(p, width * 0.6, (to - from).normalized(), power)
	world.trench(from, to, width, power)


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	worst_frame_ms = maxf(worst_frame_ms, dt * 1000.0)
	if _stats.visible:
		_stats.text = stats_text()
		_stats.position = Vector2(18.0, get_viewport().get_visible_rect().size.y - 110.0)
	_tick_flare(dt)
	_cel_env()
	_cel_lines()
	_tick_exit(dt)
	if player != null:
		_constrain(dt)


func _tick_flare(dt: float) -> void:
	var c3 := get_viewport().get_camera_3d()
	if c3 == null or _flare == null:
		return
	var sdir := sun.global_transform.basis.z.normalized()      # 指向太阳
	var vis := 0.0
	var fwd := -c3.global_transform.basis.z
	if fwd.dot(sdir) > 0.2 and not c3.is_position_behind(c3.global_position + sdir * 100.0):
		var sp := c3.unproject_position(c3.global_position + sdir * 1000.0)
		var vr := get_viewport().get_visible_rect().size
		(_flare as _Flare).sun_px = sp
		var inside := clampf(1.0 - maxf(absf(sp.x / vr.x - 0.5), absf(sp.y / vr.y - 0.5)) * 2.0 + 0.15, 0.0, 1.0)
		# 被楼挡了：从镜头往太阳方向探 600 米（16 米一步，挡住就没）
		var occ := false
		var q := c3.global_position
		for i in 40:
			q += sdir * 15.0
			if q.y > 260.0:
				break
			if world.solid_at(q):
				occ = true
				break
		vis = 0.0 if occ else inside
	_flare_k = move_toward(_flare_k, vis, dt * 3.0)
	(_flare as _Flare).k = _flare_k
	_flare.queue_redraw()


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


## 同 ex_level._constrain：头顶夹住、撞墙沿墙滑、地上走贴缓坡、夹进边界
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
			if h - p.y <= STEP_UP:
				var he := _walk_h(p.x, p.z, h)
				var rise := he - p.y
				if (rise > 0.02 and rise <= STEP_UP and (player.is_on_floor() or rise < 0.6)) \
						or (rise < -0.02 and rise >= -STEP_UP and player.velocity.y <= 0.01 and (player.is_on_floor() or rise > -0.6)):
					p.y = he
					_floor.global_position = Vector3(p.x, he - 1.0, p.z)
	if period() > 0.0:
		# 循环世界：没有边界，出了这一格就折回另一头
		player.global_position = p
		_last = p
		_wrap_player()
		return
	var q := Vector3(clampf(p.x, -BOUND, BOUND), p.y, clampf(p.z, -BOUND, BOUND))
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
		return world.solid_h(q.x, q.y, y + BODY_H - 0.05) - y > AIR_LIFT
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
	return maxf(h, world.solid_h(x, z, maxf(y, h) + BODY_HEAD))


func _fl_own(p: Vector3) -> float:
	var h := data.height(p.x, p.z)
	var y := maxf(p.y, h)
	if player.st != Player.St.GROUND and player.st != Player.St.DIVE:
		return maxf(h, world.solid_h(p.x, p.z, y + AIR_LIFT))
	return maxf(h, world.solid_h(p.x, p.z, y + BODY_HEAD))


## 瓦砾堆 / 断口边上：附近一圈有矮的实心顶面就按距离抹成缓坡（地形本身是平滑的，不用抹）
func _walk_h(x: float, z: float, h0: float) -> float:
	if not world.solid_any(x, z, RAMP_MAX):
		return h0
	var best := h0
	var lim := h0 + BODY_HEAD
	for dir: Vector2 in RAMP_DIRS:
		var r := 0.3
		while r <= RAMP_MAX + 0.01:
			var up: float = world.solid_h(x + dir.x * r, z + dir.y * r, lim) - h0
			if up > STEP_UP:
				break
			if up >= 0.05:
				var w := clampf(RAMP_MIN + RAMP_K * up, RAMP_MIN, RAMP_MAX)
				if r < w:
					var t := 1.0 - r / w
					best = maxf(best, h0 + up * t * t * (3.0 - 2.0 * t))
				break
			r += 0.3
	return best


func _jump_reach(y: float) -> float:
	var vy := maxf(player.velocity.y, 0.0)
	return y + vy * vy / (2.0 * Player.GRAVITY)


func _physics_process(dt: float) -> void:
	if player == null or world == null:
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
		var he := _walk_h(p.x, p.z, h)
		var rise := he - p.y
		if rise > 0.02 and rise <= STEP_UP:
			if player.is_on_floor() or rise < 0.6:
				player.global_position.y = he
			else:
				player.global_position.y = minf(he, p.y + MANTLE_SPD * dt)
			if player.velocity.y < 0.0:
				player.velocity.y = 0.0
		elif rise < -0.02 and rise >= -STEP_UP and player.velocity.y <= 0.01 and (player.is_on_floor() or rise > -0.6):
			player.global_position.y = he
		if rise <= STEP_UP:
			h = he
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
	return maxf(h, world.solid_h(x, z, player.global_position.y + 2.2))


# ---------- 调试键 ----------

## 准星（屏幕中心）往前打出去碰到的第一处实心（地面 / 楼）；400 米内没有返回 INF
func aim_point() -> Vector3:
	var c3 := get_viewport().get_camera_3d()
	if c3 == null:
		return Vector3.INF
	var vr := get_viewport().get_visible_rect().size
	var o := c3.project_ray_origin(vr * 0.5)
	var d := c3.project_ray_normal(vr * 0.5)
	var t := 1.0
	while t < 400.0:
		var q := o + d * t
		if world.solid_at(q):
			# 往回二分贴近表面
			var lo := t - 0.5
			var hi := t
			for _k in 5:
				var mid := (lo + hi) * 0.5
				if world.solid_at(o + d * mid):
					hi = mid
				else:
					lo = mid
			return o + d * hi
		t += 0.5
	return Vector3.INF


func _unhandled_input(e: InputEvent) -> void:
	if not debug_keys:
		return
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_G, KEY_H:
			var p := aim_point()
			if p.x != INF:
				var big := k.keycode == KEY_H
				var c3 := get_viewport().get_camera_3d()
				var dir := -c3.global_transform.basis.z if c3 != null else Vector3.ZERO
				Destruct.blast(p, 9.0 if big else 4.0, 1.6 if big else 1.0, dir)
				if big:
					cam.add_trauma(0.4)
		KEY_J:
			_stats.visible = not _stats.visible
		KEY_K:
			player.global_position = spawn_point()
			player.velocity = Vector3.ZERO
