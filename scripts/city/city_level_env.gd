extends Node3D
## 涩谷关卡（city_level.gd）的下层（PF-55e 从 city_level.gd 拆出，只搬代码）：天空 / 环境 / 赛璐璐参数、界面和镜头光晕、黑场逐帧归因。
## city_level.gd 第一次编译 119–135 ms，进涩谷黑场里切不开；拆成两层后各自单独编译，进图时在黑幕里按 main.gd 的 ENTRY_PRELOAD 分帧预读（本文件在前）。
## 规则：这一层不碰 player / cam / world / data 这些重类型成员（碰了编译时要连带解析 player.gd、city_world 整条链），也不调上层的方法；
## 对外只用 city_level.gd，这里的字段和方法都继承过去，名字不变。
## 故意不写 class_name。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const SH_SKY := preload("res://shaders/city/city_sky.gdshader")
const CityLite := preload("res://scripts/city/city_lite.gd")
const Tune := preload("res://scripts/cel/cel_tune.gd")
const MemTier := preload("res://scripts/mem_tier.gd")      # PF-86：低内存档辉光关
const Quality := preload("res://scripts/quality.gd")
var font: Font
var mobile := false
## PF-93（2026-12-11，用户确认做）：手机档少画东西——视距 2600 → PF93_FAR 米、雾跟着收到 PF93_FOG；--pf93-baseline 回到改前
# 总开关与单项对照需共用PF-93 的取值。
static var pf93_base := PerfFlags.baseline("PF-93")
# 总开关与单项对照需共用PF-98 的取值。
static var _pf98_base := PerfFlags.baseline("PF-98")
# 手机档相机仍从继承字段读取；桌面选档由切关入口在相机就位后补上。
var _quality_far: float = 0.0
var _fog_base := Vector2.ZERO      # 没有氛围预设时的雾起止（_cel_env 第一次跑时记下）
var _fog_mood := false
var PF93_FAR: float:
	get:
		return _quality_far if _quality_far > 0.0 else 700.0
const PF93_FOG := Vector2(240.0, 690.0)
var env: Environment
var sun: DirectionalLight3D
var quality_shadow_m := Vector2(80.0, 380.0)  # PF-115：声明本图近远距离，避免共用爆破接口的地图互套阴影档。
var _exit_hint: Label
## 三渲二的明暗（屏幕色，12-09 晚用户：「天空过曝了…三渲二的感觉有点弱，强化一下日漫赛璐璐风」）：
## shadow = 暗部（= 环境光：不受光的面 = 固有色 × 它，受光面的六成左右、偏蓝紫）、lit = 受光面（主光 = lit − shadow）；
## haze = 远景淡进的天色、haze_k 浓度；glow 辉光；sat / con / bri 整体调色。游戏里 F9 调参面板的「光照 / 整体画面」几项照样乘上去
var cel := {"shadow": Color(0.58, 0.62, 0.82), "lit": Color(1.05, 1.0, 0.91), "haze": Color(0.76, 0.86, 0.98), "haze_k": 0.36,
		"glow": 0.35, "sat": 1.04, "con": 1.0, "bri": 1.0,
		"expo": 1.0, "gl_trim": 1.1}      # SCN-12：expo = 电脑档曝光（线性映射），gl_trim = 网页档主光的补偿，见 _cel_env 末尾；每套预设都要有
# 缓存原值和调参精度，天色动画可继续原地写 cel，静止时无需序列化字典。
const CEL_TUNE_KEYS: Array[String] = ["cool_k", "shadow_k", "warm_k", "lit_k", "haze_k", "glow_k", "env_sat", "env_contrast", "env_bright"]
var _cel_sig := ""
var cel_own := true               # 告诉 cel_mode.gd：这关的主光 / 环境光 / 雾自己管（city_mood.gd 按时辰写），别拿老大世界的白天配色盖
var _cel_values := {}
var _cel_cast := false            # 上一次算主光时日影开没开（GL 两种情况的算法不一样）
var _cel_tune_values := PackedFloat64Array()
# 总开关与单项对照需共用PF-52a 的取值。
var _baseline_cel := PerfFlags.baseline("PF-52a") or OS.get_cmdline_user_args().has("--pf52a-no-cel")
var _cel_node: Node = null
## 场景描线（楼 / 地面 / 街景的轮廓）：画面里的线是 cel_mode 的描边那一趟（电脑 Forward+、三渲二 3 档才有），这里只告诉它场景也描、描到多远
var scene_lines := 0.22
var scene_far := 138.0
var _stats: Label
var _flare: Control
# 总开关与单项对照需共用PF-52a 的取值。
var _baseline_flare := PerfFlags.baseline("PF-52a") or OS.get_cmdline_user_args().has("--pf52a-no-flare")


# ---------- 搭建 ----------

var load_timings: CityData.LoadTimings
## PF-55c：黑场逐帧归因。网页上跑不了 SceneTree 探针，只能靠控制台日志，所以关卡自己在遮罩内每帧比对一次
## 各加载分段的累计值，超过 TRACE_LONG_MS 的帧记下「这一帧推进了哪些分段、其余多少」（其余 = 渲染提交 / 首绘编译 /
## 别的脚本，比如 Boss 导演的预热样本）。prewarm 结束随加载分段一起打印，然后断开，稳态零开销。
const TRACE_LONG_MS := 50.0
const TRACE_MAX_ROWS := 24
var _trace_prev := {}
var _trace_last := 0
var _trace_idx := 0
var _trace_rows := PackedStringArray()
var _trace_long := 0


func _load_sky() -> void:
	var t := Time.get_ticks_usec()
	_build_env()
	load_timings.mark("天空与日光初始化", t)


## PF-55c：每帧开头（process_frame）比对一次分段累计值。间隔 = 上一帧开头到这一帧开头，
## 含上一帧余下的脚本、渲染提交（兼容渲染器首绘着色器编译在这里）和本帧物理。
## 只在长帧时拼字符串；分段字典二十来项，复制一次的开销可忽略，且只在遮罩内连着。
func _trace_frame() -> void:
	var now := Time.get_ticks_usec()
	var ms := float(now - _trace_last) / 1000.0
	_trace_idx += 1
	if ms > TRACE_LONG_MS:
		_trace_long += 1
		var moved := PackedStringArray()
		var work := 0.0
		for key: String in load_timings.sections:
			var spent := float(int(load_timings.sections[key]) - int(_trace_prev.get(key, 0))) / 1000.0
			if spent < 0.05:
				continue
			# 「道具及图集」等少数分段在多帧工作结束后才一次记账，单帧增量会大于本帧间隔，标出来不计入本帧。
			if spent > ms + 1.0:
				moved.append("%s=%.1f(跨帧累计)" % [key, spent])
			else:
				moved.append("%s=%.1f" % [key, spent])
				work += spent
		moved.append("其余=%.1f" % maxf(ms - work, 0.0))
		if _trace_rows.size() < TRACE_MAX_ROWS:
			_trace_rows.append("#%d %.1f ms [%s]" % [_trace_idx, ms, " · ".join(moved)])
	_trace_prev = load_timings.sections.duplicate()
	_trace_last = now


func _stop_trace() -> void:
	var tree := get_tree()
	if tree != null and tree.process_frame.is_connected(_trace_frame):
		tree.process_frame.disconnect(_trace_frame)


func _show_load_stage(stage: String) -> void:
	# 两个入口共用现成的切场遮罩，不再为涩谷建一套加载界面。
	var ui := get_parent().get("level_ui") as Node
	if ui != null:
		ui.call("set_loading", "涩谷 · " + stage)


func _build_env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sm := ShaderMaterial.new()
	sm.shader = CityLite.pick(SH_SKY)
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
	# 12-16 时辰一直在走，天空参数一变引擎就重算辐射度。这一关用不到它（环境光是纯色、反射关着，见 _cel_env）：给最小一档、分摊到多帧
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	# 雾和相机共用进图快照，保留 PF-93 基线以及后面 _env_args 的覆盖。
	var fog: Vector2 = PF93_FOG if mobile and not pf93_base else Vector2(220.0, 1500.0)
	var view: Vector3 = Vector3.ZERO if pf93_base else Vector3(Quality.value("city_view", Vector3.ZERO))
	_quality_far = view.x
	if _quality_far > 0.0:
		fog = Vector2(view.y, view.z)
	env.fog_depth_begin = fog.x
	env.fog_depth_end = fog.y
	env.fog_depth_curve = 1.3
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	# WebGL 的 USE_SUN_SCATTER 在初次显示、跨时辰之间保持同一编译分支。
	# 否则预热的是零散射版，开幕切到白天时地面会等第二轮异步编译。
	env.fog_sun_scatter = .001 if OS.has_feature("web") else 0.0
	env.fog_height_density = 0.0
	env.adjustment_enabled = true
	# 晴湾以预烘焙遮蔽和街边反光作底。只有桌面 Forward+ 补脚下接触阴影和近处镜面。
	# 整关维持同一变体，樱丘自己的昼景参数退出时还原这些值。
	var desktop := not mobile and RenderingServer.get_current_rendering_method() == "forward_plus"
	env.ssao_enabled = desktop
	env.ssr_enabled = desktop
	Quality.fit_screen_fx(env)
	if desktop:
		env.ssao_radius = 1.16
		env.ssao_intensity = 1.0      # SCN-12：墙脚和烘焙遮蔽已经各有一层，原来 1.91 叠出来是一圈脏影
		env.ssao_power = 1.28
		env.ssao_detail = 0.46
		env.ssao_light_affect = 0.23
		env.ssr_max_steps = 32
		env.ssr_depth_tolerance = 0.23
		env.ssr_fade_in = 0.19
		env.ssr_fade_out = 1.88
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	# PF-52f：手机档只留 2–3 级（桌面档 2–5 级不变；--pf52f-baseline 还原 2–5 级）。Forward+ / Mobile 渲染器按「最高开启级」
	# 决定降采样 / 升采样趟数，去掉 4、5 两级省 2 趟降采样 + 2 趟升采样；2、3 级是太阳和大屏自发光周围的中等半径光晕，主观感留着。
	# 注意：兼容渲染器（网页）不支持分级，固定 4 级（滤 1 + 降 3 + 升 3 趟），这一项在网页上不改画面、也不省 GPU。
	# 主控 2026-12-10 审查：网页（兼容渲染器）上无效，而 PC「网页同档」启动器走 Forward+ 会看到减级、和真网页画面不一致，所以撤回，各档都开 2–5 级。
	# 网页要省辉光只能整体开关，已登记到「性能动态开关调节」。
	var glow_top := 5
	for i in 7:
		env.set_glow_level(i, 1.0 if i >= 2 and i <= glow_top else 0.0)
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	# 太阳在正西偏北一点、约 35°高：从出生点（路口东南角）朝西北看，太阳在画面左上（参考图左上角的太阳 + 光晕），朝镜头的楼面半逆光
	var sdir := Vector3(-0.90, 0.42, -0.10).normalized()      # 指向太阳
	sun.transform = Transform3D(Basis.looking_at(-sdir, Vector3.UP), Vector3.ZERO)
	sun.shadow_enabled = true
	# 平行光以实体投影作主轮廓；网页留一层硬投影，桌面适当软化深度锯齿。
	sun.shadow_blur = .84 if desktop else 0.
	sun.shadow_opacity = 1.0
	sun.light_angular_distance = 0.0
	sun.shadow_bias = 0.04 if mobile else 0.025
	sun.shadow_normal_bias = 1.0 if mobile else 0.65
	# Web 也走手机档，缩短日光阴影距离和级联数，减少楼体重复绘制进阴影图的开销。
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if mobile else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_max_distance = 80.0 if mobile else 380.0
	if mobile and not pf93_base:
		# PF-93：手机档阴影改单级联（正交），楼和人只往阴影图里画一遍（原来两级联各画一遍）；阴影距离仍 80 米。
		# 电脑模拟手机档涩谷近景：三角形 79.7 万 → 64.6 万、绘制 363 → 341。代价：脚下近处的影子边缘稍粗
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)
	# 街区之间保持同一软阴影变体。
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW if desktop else RenderingServer.SHADOW_QUALITY_HARD)
	_env_args()
	_cel_env()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		CityLite.towns += 1
	elif what == NOTIFICATION_EXIT_TREE:
		CityLite.towns -= 1


## 每帧（只在参数变了时真改）：环境光 = 暗部色、主光 = 受光色 − 暗部色、分档色调映射、淡雾、辉光、调色。
## 做法同 scripts/cel/cel_mode.gd 的 _process（那边认不出城市关卡、不管这里），F9 调参面板的光照几项在这里照样生效
var haru_day := 0.0


func _cel_env() -> void:
	if _baseline_cel:
		var sig := str(cel)
		for key: String in CEL_TUNE_KEYS:
			sig += ",%.3f" % Tune.val(key)
		if sig == _cel_sig:
			return
		_cel_sig = sig
	else:
		# PF-98（2026-12-11）：调色参数只有 F9 调参面板会改，每帧比字典 + 读 14 个调参值没必要：首次之后每 10 帧查一次。--pf98-baseline 每帧查
		if not _cel_tune_values.is_empty() and not _pf98_base and Engine.get_process_frames() % 10 != 0:
			return
		var changed := _cel_values != cel or _cel_cast != sun.shadow_enabled
		if _cel_tune_values.is_empty():
			_cel_tune_values.resize(CEL_TUNE_KEYS.size())
			changed = true
		for i in CEL_TUNE_KEYS.size():
			var value := snappedf(Tune.val(CEL_TUNE_KEYS[i]), 0.001)
			if value != _cel_tune_values[i]:
				changed = true
				_cel_tune_values[i] = value
		if not changed:
			return
		if _cel_values != cel:
			_cel_values = cel.duplicate()
		_cel_cast = sun.shadow_enabled
	var shadow: Color = _tint(cel["shadow"], Tune.val("cool_k")) * Tune.val("shadow_k")
	var lit: Color = _tint(cel["lit"], Tune.val("warm_k")) * Tune.val("lit_k")
	if haru_day > 0.0:
		shadow = shadow.lerp(Color(0.70, 0.755, 0.87), haru_day * 0.76)
		lit = lit.lerp(Color(1.13, 1.105, 1.07), haru_day * 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = shadow
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# SCN-12：两档都用线性映射，和学院、纽约、旧金山一致。原来电脑档的胶片曲线把白云、白墙压到 226 左右，整张图发灰。
	# 黄昏和夜里靠 expo 保住原来的亮度；网页档（GL）曝光固定 1。
	var hdr := not mobile and RenderingServer.get_current_rendering_method() == "forward_plus"
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = float(cel.get("expo", 1.0)) if hdr else 1.0
	env.tonemap_white = 1.0
	env.fog_light_color = cel["haze"]
	env.fog_light_energy = 1.0
	env.fog_density = float(cel["haze_k"]) * Tune.val("haze_k")
	# 海岸有实景远山，近景与山体共用深度雾，留出远处建筑的明暗。
	if mobile and not pf93_base and get("coast") != null:
		env.fog_density *= .69
	# 12-14 氛围预设（city_mood.gd）可以另给：雾从多远起 / 到多远、朝太阳那边的雾染成太阳色、辉光阈值；不给 = 原来的值。
	# 手机档 / 画质档收短了视距时（PF-93），雾的远近归它们管，不然远处会露出裁切边
	if _fog_base == Vector2.ZERO:
		_fog_base = Vector2(env.fog_depth_begin, env.fog_depth_end)
	# SCN-12：流畅 / 极高档的视距是 2600 米，不会露裁切边，雾也照氛围预设走，不然晴天远处比别的档灰
	if cel.has("fog_begin") and (_quality_far <= 0.0 or _quality_far >= 2600.0) and not (mobile and not pf93_base):
		env.fog_depth_begin = float(cel["fog_begin"])
		env.fog_depth_end = float(cel["fog_end"])
		_fog_mood = true
	elif _fog_mood:
		env.fog_depth_begin = _fog_base.x
		env.fog_depth_end = _fog_base.y
		_fog_mood = false
	env.fog_depth_curve = float(cel.get("fog_curve", 1.3))
	var scatter := float(cel.get("sun_scatter", 0.0))
	env.fog_sun_scatter = maxf(.001, scatter) if OS.has_feature("web") else scatter
	env.glow_enabled = float(cel["glow"]) > 0.001 and not MemTier.glow_off()      # PF-86：低内存档辉光关（MO-Q2）；--pf86-glow-on / --pf86-baseline 照旧开
	env.glow_intensity = float(cel["glow"]) * Tune.val("glow_k")
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = float(cel.get("glow_th", 1.08))
	env.glow_hdr_luminance_cap = 3.0      # SCN-13：默认 12 时，一个坏像素就能糊出一大块白斑；正常画面没有成片超过 3 的亮度，大厅 2.6、测试厅 3.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.adjustment_saturation = float(cel["sat"]) * Tune.val("env_sat") / Tune.default_of("env_sat")
	env.adjustment_contrast = float(cel["con"]) * Tune.val("env_contrast")
	env.adjustment_brightness = float(cel["bri"]) * Tune.val("env_bright")
	if haru_day > 0.0:
		# 樱丘是临时覆盖。每次插值前和离开时都恢复进图的雾距，
		# 否则有指定视距的画质档会把 405 米一直带到下一个城区。
		_fog_mood = true
		env.fog_depth_begin = lerpf(env.fog_depth_begin, 120.0, haru_day)
		env.fog_depth_end = lerpf(env.fog_depth_end, minf(900.0, _fog_base.y), haru_day)      # 手机档视距只有 500 / 700 米，雾止不能超过档位自己的，不然露出裁切边
		env.fog_depth_curve = lerpf(env.fog_depth_curve, 1.0, haru_day)
		env.fog_density = lerpf(env.fog_density, 0.30, haru_day)
		env.fog_light_color = env.fog_light_color.lerp(Color(0.68, 0.84, 0.97), haru_day)
		env.glow_intensity *= 1.0 - 0.68 * haru_day
		env.adjustment_saturation = lerpf(env.adjustment_saturation, 1.03, haru_day)
		env.adjustment_contrast = lerpf(env.adjustment_contrast, 1.02, haru_day)
	# 主光 = 受光色 − 暗部色，在线性空间里减（光是线性相加的；在屏幕色里直接减，受光面会偏粉灰、不是想要的暖白）
	var ll := lit.srgb_to_linear()
	var ls := shadow.srgb_to_linear()
	var sc := Color(maxf(ll.r - ls.r, 0.0), maxf(ll.g - ls.g, 0.0), maxf(ll.b - ls.b, 0.0))
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# SCN-12：GL 里带影子的主光是单独一遍、直接加在屏幕色上，差值也要在屏幕色里取；照线性减出来的阳光发青，手机和网页的白天一直偏冷就是这个原因。
		if sun.shadow_enabled:
			var k := PI * float(cel.get("gl_trim", 1.1))
			sc = Color(maxf(lit.r - shadow.r, 0.0), maxf(lit.g - shadow.g, 0.0), maxf(lit.b - shadow.b, 0.0)).srgb_to_linear() * k
	var en := maxf(maxf(sc.r, sc.g), maxf(sc.b, 0.001))
	sun.light_color = Color(sc.r / en, sc.g / en, sc.b / en).linear_to_srgb()
	sun.light_energy = en


## PF-52d：CelMode 只在「非手机档 + 电脑 Forward+」时由 main.gd 开机建好。网页 / 手机档、兼容渲染器下根本没有它，
## 原来每帧都 find_child 递归整棵树（涩谷两三千个节点）去找，找不到就白找一遍。现在：建不出来的档位直接不找；
## 其余情况找不到时 1 秒后再找。描线参数只有 CelMode 读，没有它时这一步本来就什么都不做，画面不变。
## --pf52d-baseline 走原来的每帧查找（探针对照）。
# 总开关与单项对照需共用PF-52d 的取值。
var _cel_lookup_base := PerfFlags.baseline("PF-52d")
var _cel_miss_ms := -1_000_000


func _cel_lines() -> void:
	if _cel_node == null or not is_instance_valid(_cel_node):
		if not _cel_lookup_base:
			if mobile or RenderingServer.get_current_rendering_method() != "forward_plus":
				return
			var now := Time.get_ticks_msec()
			if now - _cel_miss_ms < 1000:
				return
			_cel_miss_ms = now
		_cel_node = get_tree().root.find_child("CelMode", true, false)
		if _cel_node == null:
			return
	_cel_node.set("scene_lines", scene_lines * (1.0 - haru_day))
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
				# PF-93（手机帧率敏感度测试，默认不生效）：sun:0 关日光阴影；fogb / foge 改雾起止距离（配合 --pf93-far 缩短视距）
				"sun": sun.shadow_enabled = v > 0.5
				"fogb": env.fog_depth_begin = v
				"foge": env.fog_depth_end = v
				"split": sun.directional_shadow_mode = (DirectionalLight3D.SHADOW_ORTHOGONAL if v < 1.5 else (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if v < 3.0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS))
			cel["shadow"] = sh
			cel["lit"] = lt
		print("[city] 光照参数 ", a)


## 共享相机已由 city_level 接管后应用视距，离场时仍走原来的相机恢复流程。
func _apply_quality_far() -> void:
	if _quality_far <= 0.0:
		return
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf93-far="):
			return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		camera.far = _quality_far


func _build_ui() -> void:
	var street: Node = (load("res://scripts/city_walk/street_view.gd") as GDScript).new()
	street.name = "StreetView"
	add_child(street)
	var ui := CanvasLayer.new()
	ui.layer = 4
	add_child(ui)
	_flare = _Flare.new()
	_flare.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(_flare as _Flare).baseline = _baseline_flare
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
		cr.position = Vector2(336.0, 6.0)      # 左上角是小地图（16 ~ 216）和它右边那列按钮（到 322）：排在它们右边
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
	var baseline := false

	func _ready() -> void:
		# 混合模式不随光晕位置改变，复用 CanvasItem 材质可省掉逐帧分配。
		if not baseline:
			_set_blend_material()
		_ring = _make(func(r: float) -> float: return exp(-pow((r - 0.8) / 0.08, 2.0)) * 0.7 + exp(-r * r * 6.0) * 0.12)
		_glow = _make(func(r: float) -> float: return pow(maxf(1.0 - r, 0.0), 2.2))
		_hex = _make(func(r: float) -> float: return clampf((0.92 - r) * 12.0, 0.0, 1.0) * (0.35 + 0.65 * r))
		if not baseline:
			_build_parts()

	## PF-182：原来太阳在画面里就每帧整套重画（十四次绘制）。形状只随画面高度变，所以画一次，之后只挪位置、改浓淡。
	## 都是叠加混合，先后不影响结果，同一张贴图的排在一起能并成一次绘制。
	const SPOTS: Array[Array] = [[0.35, 0.05, Color(1.0, 0.7, 0.4, 0.16), 1], [0.85, 0.03, Color(1.0, 0.9, 0.6, 0.22), 1],
			[0.62, 0.09, Color(0.5, 1.0, 0.7, 0.10), 2], [1.55, 0.06, Color(1.0, 0.5, 0.8, 0.12), 2],
			[1.25, 0.14, Color(0.6, 0.7, 1.0, 0.09), 0], [1.9, 0.22, Color(0.7, 0.9, 1.0, 0.07), 0]]
	var _all: Control
	var _parts: Array[Control] = []
	var _tall := -1.0

	func _build_parts() -> void:
		# 浓淡乘在内层，外层的 modulate 归氛围脚本管
		_all = _part(self)
		var disc := _part(_all)
		disc.draw.connect(_draw_sun.bind(disc))
		_parts.append(disc)
		for row: Array in SPOTS:
			var spot := _part(_all)
			spot.draw.connect(_draw_spot.bind(spot, row))
			_parts.append(spot)

	func _part(host: Control) -> Control:
		var c := Control.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.use_parent_material = true
		host.add_child(c)
		return c

	func _draw_sun(c: Control) -> void:
		var s := _tall
		var g := Vector2.ONE * s * 0.55
		c.draw_texture_rect(_glow, Rect2(-g * 0.5, g), false, Color(1.0, 0.94, 0.82, 0.55))
		var g2 := Vector2.ONE * s * 0.16
		c.draw_texture_rect(_glow, Rect2(-g2 * 0.5, g2), false, Color(1.0, 1.0, 0.96, 0.9))
		# 六道星芒并成一批三角形
		var pts := PackedVector2Array()
		var idx := PackedInt32Array()
		for i in 6:
			var a := float(i) * PI / 6.0 + 0.2
			var dir := Vector2(cos(a), sin(a))
			var ln := s * (0.42 if i % 2 == 0 else 0.22)
			var w := dir.orthogonal() * s * 0.006
			pts.append_array([-dir * ln, w, dir * ln, -w])
			var o := i * 4
			idx.append_array([o, o + 1, o + 2, o, o + 2, o + 3])
		RenderingServer.canvas_item_add_triangle_array(c.get_canvas_item(), idx, pts, PackedColorArray([Color(1.0, 0.95, 0.86, 0.22)]))

	func _draw_spot(c: Control, row: Array) -> void:
		var r := Vector2.ONE * _tall * float(row[1])
		var tex: Texture2D = [_ring, _glow, _hex][int(row[3])]
		c.draw_texture_rect(tex, Rect2(-r, r * 2.0), false, row[2])

	func place() -> void:
		var sz := size
		if sz.y != _tall:
			_tall = sz.y
			for c in _parts:
				c.queue_redraw()
		_all.modulate.a = k
		_parts[0].position = sun_px
		var axis := sz * 0.5 - sun_px
		for i in SPOTS.size():
			_parts[i + 1].position = sun_px + axis * float(SPOTS[i][0])

	func _make(f: Callable) -> Texture2D:
		var n := 128
		var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var r := Vector2(float(x) + 0.5 - n * 0.5, float(y) + 0.5 - n * 0.5).length() / (n * 0.5)
				var a := clampf(float(f.call(r)), 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		return ImageTexture.create_from_image(img)

	func _set_blend_material() -> void:
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = add

	func _draw() -> void:
		if k <= 0.01 or not baseline:
			return
		var sz := size
		var c := sz * 0.5
		var s := sz.y
		_set_blend_material()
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


class _Tick extends Node:
	var cb: Callable
	func _process(dt: float) -> void:
		if cb.is_valid():
			cb.call(dt)
