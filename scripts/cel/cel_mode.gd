extends Node
## 三渲二渲染测试（2026-12-08）。用户给了一张参考截图（明亮的半写实城市 + 三渲二的角色和怪 + 动漫硬边特效），
## 说「将现在的游戏风格改为三渲二的漫画风……pc 端性能全开，重点还原美术效果」。只在电脑 Forward+ 上建（main.gd）。
## 2026-12-08 晚用户：「我非常喜欢这个三渲二完整体的风格，以后起游戏都默认用这个风格」→ 电脑上正常开游戏默认 3 档（全套）；
##   自检 / 录像（带 `--` 参数、走测试存档的那些）照旧默认 0 档，免得别的自检截图变样，要开加 `--cel`；试玩用的 `--max-lv` 算正常开游戏（默认开）。
##   `--cel=0` / `--no-cel` 强制关。
## 档位（运行中 F8 轮换；启动参数 `--cel` = 3 档，`--cel=0~3` 指定）：
##   0 关（原画面）
##   1 光照 + 调色 + 地形（大世界和主城，地表都是 block_world.gdshader）：环境光换成一块纯色的浅蓝紫（= 暗部颜色）、主光 = 受光色 − 暗部色、硬阴影、线性色调映射、
##     去掉 SSAO / 调色表 / 高度雾，远景改成按距离的淡雾；方块地表换三渲二着色器（两段明暗、平涂、提亮加饱和）
##   2 + 角色和怪：主角 / 道友皮肤、方块人、怪的模型换三渲二材质（两段明暗 + 交界网点 + 受光侧硬边缘光）
##   3 + 描边：全屏一遍，只给角色和怪描线（场景不描，参考图的场景没有线）；F7 切「场景也描」做对照
## 做法：
##   · 地形 / 皮肤 / 方块人是代码搭的 ShaderMaterial，共用几个着色器资源 → 直接把资源的代码换成 shaders/cel/ 下的版本（所有材质一起变，关掉换回）
##   · 怪的模型是 StandardMaterial3D → 按原材质转一份 shaders/cel/creature_cel.gdshader，用表面覆盖材质挂上；之后新出生的怪（node_added）也挂
##   · 环境 / 主光每帧在 raid_manager 的区域渐变之后覆盖（process_priority 高），关掉时按快照还原
## 调参（12-08 晚用户：「做一个工具，把一些能调的参数给我，我自己来调」）：游戏里 F9 开关面板（cel_tuner.gd），参数表和存档在 cel_tune.gd。
## 怎么拍对照：`-- --raid-shot --cel-shot [区域序号…]`（scripts/cel/cel_shot.gd）。
## 故意不写 class_name：用 load / preload 引用。

const SWAPS := [
	["res://shaders/block_world.gdshader", "res://shaders/cel/block_world_cel.gdshader", 1],
	["res://shaders/block_sky.gdshader", "res://shaders/cel/block_sky_cel.gdshader", 1],
	["res://shaders/hero_skin.gdshader", "res://shaders/cel/hero_skin_cel.gdshader", 2],
	["res://shaders/block.gdshader", "res://shaders/cel/block_cel.gdshader", 2],
]
## 2026-12-09 用户看了涩谷关卡（scripts/city/）：「将游戏全局的渲染，都改成你现在调的这套配置」。照涩谷那套：
##   · 暗部往灰拉（SHADOW_SAT，各区配色表里的 ssat）：原来的暗部是很饱和的蓝紫，涩谷定下的是灰蓝
##   · 主光 = 受光色 − 暗部色，在线性空间里减（原来在屏幕色里直接减，受光面偏粉灰；减对了受光面才是配色表里那个暖白）
##   · 场景也描轮廓线（LINES：各场景的浓度 / 淡没距离），F7 关 / 开
##   · 天空 block_sky 换三渲二版：云边硬切 + 三档平涂、太阳亮晕收小（涩谷那边用户嫌「天空过曝」）
##   · 斗法场 / 试剑台 / 教学场也接管：地面着色器运行时插进 cel_light（INJECT），环境 / 主光按各自配色（BRAWL / TEST）
const SHADOW_SAT := 0.72
## 各场景的场景描线：[浓度, 淡没距离（米）, 深度阈值倍数（方块地形大一点：小台阶不描，只描树 / 房子 / 山崖这种明显的前后关系）]
const LINES := {"raid": [0.7, 260.0, 2.0], "hub": [0.7, 220.0, 2.0], "ex": [0.7, 240.0, 2.0], "brawl": [0.6, 170.0, 1.0], "test": [0.6, 170.0, 1.0]}
## 试剑台 / 教学场：灰色白场，暗部是中性偏冷的浅灰、受光是白
const TEST := {"shadow": Color(0.64, 0.66, 0.74), "lit": Color(1.02, 1.0, 0.96)}
## 试剑台（老大厅）原来的环境曝光高，同一套 TEST 配色在这里整体暗两成（对照截图量的）：单独一份、亮 1.25 倍
const HALL := {"shadow": Color(0.77, 0.79, 0.89), "lit": Color(1.28, 1.25, 1.2)}
## 斗法场：星空下的夜场，暗部 = 深蓝夜色、受光 = 冷白月光
const BRAWL := {"shadow": Color(0.42, 0.47, 0.82), "lit": Color(0.80, 0.92, 1.30)}
## 运行时插 cel_light 的场景着色器（不另写一份三渲二版：原着色器以后改了也跟着走）
const INJECT := [["res://shaders/brawl_ground.gdshader", 1], ["res://shaders/grid.gdshader", 1]]
const CREATURE_SH := preload("res://shaders/cel/creature_cel.gdshader")
const INK_SH := preload("res://shaders/cel/cel_ink.gdshader")
const Data := preload("res://scripts/raid_data.gd")
const Tune := preload("res://scripts/cel/cel_tune.gd")
const TUNER := "res://scripts/cel/cel_tuner.gd"

## 各区域的三渲二配色（屏幕色）：shadow 暗部（= 环境光，大约是受光面的六成、偏蓝紫）、lit 受光面、天顶 / 地平线、远景淡雾色和浓度
## 12-08 晚（用户：「饱和度感觉不太够，我想要那种二次元学院风……要把控力度」）：暗部换成更饱和的蓝紫（亮度基本不变）、受光面略暖，
## 冷暖一拉开，草地就是「亮处黄绿 / 暗处蓝绿」；天顶更蓝、远景雾薄一点（雾把远处洗白也在掉饱和）
const PAL := [
	{"shadow": Color(0.53, 0.61, 0.92), "lit": Color(1.01, 0.97, 0.90), "top": Color(0.17, 0.50, 0.98), "hor": Color(0.74, 0.90, 1.0), "haze": Color(0.78, 0.89, 1.0), "haze_k": 0.45, "ssat": 0.72},
	{"shadow": Color(0.58, 0.53, 0.82), "lit": Color(1.01, 0.93, 0.83), "top": Color(0.22, 0.50, 0.95), "hor": Color(1.0, 0.86, 0.72), "haze": Color(0.98, 0.87, 0.76), "haze_k": 0.42, "ssat": 0.72},
	{"shadow": Color(0.50, 0.40, 0.68), "lit": Color(1.01, 0.85, 0.74), "top": Color(0.32, 0.22, 0.56), "hor": Color(1.0, 0.62, 0.48), "haze": Color(0.92, 0.56, 0.52), "haze_k": 0.42, "ssat": 0.9},
	{"shadow": Color(0.53, 0.61, 0.93), "lit": Color(1.01, 0.97, 0.91), "top": Color(0.15, 0.48, 0.98), "hor": Color(0.78, 0.91, 1.0), "haze": Color(0.82, 0.91, 1.0), "haze_k": 0.45, "ssat": 0.72},
	{"shadow": Color(0.44, 0.40, 0.72), "lit": Color(0.93, 0.87, 0.97), "top": Color(0.22, 0.18, 0.48), "hor": Color(0.66, 0.54, 0.90), "haze": Color(0.60, 0.52, 0.86), "haze_k": 0.48, "ssat": 0.9},
]
## 主城的三渲二配色：粉紫晚霞的全景天空不动，雾是晚霞的粉。亮度 12-08 调了三回：不改光照时整片发白（用户「太亮」）→ 收到比原画面暗 4%（用户「又太暗」）
## → 现在比原画面亮 5% 上下（_tasks/cel 量的画面平均亮度）
## 12-08 晚饱和度那一轮：暗部亮度不动、只把颜色调蓝一点（.2126R + .7152G + .0722B 和原来一样是 0.594）
const HUB := {"shadow": Color(0.58, 0.57, 0.88), "lit": Color(0.93, 0.86, 0.86), "ssat": 0.85, "haze": Color(0.95, 0.83, 0.90), "haze_k": 0.4, "sky_expo": 0.94}
## 沙海古墟 / 天工秘所（ex_level.gd，新两关）：自己有昼夜循环（白天 600 秒 / 黑夜 600 秒）、沙暴、地下洞窟三套天色，雾和天空它自己每帧在调。
## 三渲二在这两张图只接管明暗（暗部 = 环境光、受光 = 主光）：按它的 night_k / 洞窟 / 沙暴在这几档之间渐变；雾照它的，天空白天加一点蓝
## （12-08 晚：一开始当成大世界按坐标取配色，沙子被染成橘粉、天工石地偏粉紫；天工的灰石地暗部太蓝也会显得粉紫，所以它的暗部偏中性）
const EX_PAL := {
	"desert": {
		"day": {"shadow": Color(0.62, 0.55, 0.82), "lit": Color(1.07, 0.99, 0.84), "top": Color(0.20, 0.48, 0.96), "hor": Color(1.0, 0.86, 0.66)},
		"night": {"shadow": Color(0.15, 0.21, 0.47), "lit": Color(0.30, 0.41, 0.86)},
		"cave": {"shadow": Color(0.40, 0.35, 0.40), "lit": Color(0.40, 0.35, 0.40)},
	},
	"lab": {
		"day": {"shadow": Color(0.58, 0.63, 0.80), "lit": Color(1.07, 1.02, 0.90), "top": Color(0.20, 0.50, 0.97), "hor": Color(0.82, 0.90, 1.0)},
		"night": {"shadow": Color(0.13, 0.20, 0.34), "lit": Color(0.28, 0.42, 0.64)},
		"cave": {"shadow": Color(0.34, 0.44, 0.38), "lit": Color(0.34, 0.44, 0.38)},
	},
}
const STORM_SHADOW := Color(0.70, 0.58, 0.50)
const ENV_KEYS := ["ambient_light_source", "ambient_light_color", "ambient_light_energy", "ambient_light_sky_contribution", "reflected_light_source",
		"tonemap_mode", "tonemap_exposure", "tonemap_white", "ssao_enabled", "ssil_enabled", "sdfgi_enabled", "volumetric_fog_enabled",
		"fog_enabled", "fog_mode", "fog_light_color", "fog_light_energy", "fog_density", "fog_aerial_perspective", "fog_height_density",
		"fog_sky_affect", "fog_sun_scatter", "fog_depth_begin", "fog_depth_end", "fog_depth_curve",
		"adjustment_enabled", "adjustment_saturation", "adjustment_contrast", "adjustment_brightness", "adjustment_color_correction",
		"glow_enabled", "glow_intensity", "glow_bloom", "glow_hdr_threshold", "glow_blend_mode"]
const SUN_KEYS := ["light_color", "light_energy", "shadow_blur", "shadow_opacity", "light_angular_distance"]
const SKY_KEYS := ["top_col", "hor_col", "low_col"]

static var level := 0

var main: Node
var world_lines := 0.0            # 场景也描线的浓度（cel_shot 对照用；和调参面板的「场景也描线」、场景默认 LINES 取大的）
var lines_user := -1.0            # F7 切出来的场景描线浓度（-1 = 跟场景默认）
var scene_lines := 0.0            # 关卡要场景也描线（12-09 涩谷 city_level 每帧设、离场归 0）：同样取大的；scene_far = 场景线淡没的距离
var scene_far := 120.0
var _tuner: CanvasLayer

var _code := {}                   # 着色器路径 → 原代码
var _env: Environment
var _sun: DirectionalLight3D
var _snap_env := {}
var _snap_sun := {}
var _snap_sky := {}
var _cmat := {}                   # 原材质 → 三渲二材质
var _dressed: Array[WeakRef] = []
var _ink: MeshInstance3D
var _ink_mat: ShaderMaterial
var _hint: Label
var _hint_t := 0.0
var _aa0 := Viewport.SCREEN_SPACE_AA_DISABLED
var _dim: Array = []              # [平行光, 原亮度]：三渲二期间关掉的其余平行光


func _ready() -> void:
	process_priority = 1000      # 在 raid_manager 的区域渐变之后覆盖
	get_tree().node_added.connect(_on_node_added)
	# 着色器里的 global uniform 要在换代码（编译）之前注册好
	Tune.register_globals()
	var want := -1
	for a: String in OS.get_cmdline_user_args():
		if a == "--cel":
			want = 3
		elif a.begins_with("--cel="):
			want = int(a.substr(6))
		elif a == "--no-cel":
			want = 0
	if want < 0:
		# --max-lv 是给用户试玩的满级档（raid_profile._gm_max），也算正常开游戏
		var testing := bool((load("res://scripts/raid_profile.gd") as GDScript).call("test_mode"))
		want = 0 if testing and not OS.get_cmdline_user_args().has("--max-lv") else 3
	set_level(want)


func _exit_tree() -> void:
	set_level(0)


func _unhandled_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_F8:
		set_level((level + 1) % 4)
		_toast()
	elif k.keycode == KEY_F7 and level >= 3:
		lines_user = 0.0 if _lines_now()[0] > 0.0 else 0.6
		world_lines = 0.0
		_toast()
	elif k.keycode == KEY_F9:
		toggle_tuner()
		get_viewport().set_input_as_handled()


func cur_level() -> int:
	return level


## 调参面板（F9）：第一次打开才建
func toggle_tuner() -> void:
	if _tuner == null or not is_instance_valid(_tuner):
		_tuner = (load(TUNER) as GDScript).new()
		_tuner.set("cm", self)
		_tuner.set("font", main.get("font") if main != null else null)
		add_child(_tuner)
		_tuner.call("open")
		return
	if _tuner.visible:
		_tuner.call("close")
	else:
		_tuner.call("open")


func set_level(n: int) -> void:
	n = clampi(n, 0, 3)
	if n == level:
		return
	var was := level
	level = n
	for sw: Array in SWAPS:
		_swap(str(sw[0]), str(sw[1]), n >= int(sw[2]))
	for ij: Array in INJECT:
		_inject(str(ij[0]), n >= int(ij[1]))
	if n >= 2 and was < 2:
		_dress_all()
	elif n < 2 and was >= 2:
		_undress_all()
	if n >= 1 and was == 0:
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		RenderingServer.directional_shadow_atlas_set_size(8192, true)
		RenderingServer.screen_space_roughness_limiter_set_active(false, 0.25, 0.18)
		# 硬阴影边、描线都是一像素的硬边：电脑上加一层屏幕空间抗锯齿（SMAA）磨一下
		_aa0 = get_viewport().screen_space_aa
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	elif n == 0 and was >= 1:
		get_viewport().screen_space_aa = _aa0
		_release()
		RenderingServer.directional_soft_shadow_filter_set_quality(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)) as RenderingServer.ShadowQuality)
		RenderingServer.positional_soft_shadow_filter_set_quality(int(ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality", 2)) as RenderingServer.ShadowQuality)
		RenderingServer.directional_shadow_atlas_set_size(int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096)), true)
		RenderingServer.screen_space_roughness_limiter_set_active(true, 0.25, 0.18)
	_set_ink(n >= 3)
	print("[cel] 档位 %d" % n)


# ---------- 着色器换代码 ----------

func _swap(path: String, cel_path: String, on: bool) -> void:
	var sh := load(path) as Shader
	if sh == null:
		return
	if on:
		if not _code.has(path):
			_code[path] = sh.code
		var cc := (load(cel_path) as Shader).code
		if sh.code != cc:
			sh.code = cc
	elif _code.has(path) and sh.code != str(_code[path]):
		sh.code = str(_code[path])


## 场景着色器原地插进三渲二光照（cel_light.gdshaderinc：自定义 light()，亮 / 不亮两档）。已经有 light() 或不受光的不动
func _inject(path: String, on: bool) -> void:
	var sh := load(path) as Shader
	if sh == null:
		return
	if on:
		if not _code.has(path):
			_code[path] = sh.code
		var cc := _cel_code(str(_code[path]))
		if cc != "" and sh.code != cc:
			sh.code = cc
	elif _code.has(path) and sh.code != str(_code[path]):
		sh.code = str(_code[path])


static func _cel_code(code: String) -> String:
	if code.contains("void light(") or code.contains("unshaded"):
		return ""
	var rx := RegEx.new()
	rx.compile("(?m)^[ \\t]*render_mode[^;]*;")
	var m := rx.search(code)
	if m == null:
		rx.compile("(?m)^[ \\t]*shader_type[^;]*;")
		m = rx.search(code)
	if m == null:
		return ""
	return code.substr(0, m.get_end()) + "\n#include \"res://shaders/cel/cel_light.gdshaderinc\"\n" + code.substr(m.get_end())


# ---------- 怪的模型 ----------

func _on_node_added(n: Node) -> void:
	if level >= 2 and n is MeshInstance3D:
		_dress.call_deferred(n)


func _dress_all() -> void:
	for n: Node in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		_dress(n as MeshInstance3D)


## creature_model.gd 处理过的材质认得出来：自发光 = 贴图本身、乘法叠加（「自带一点底光」那一步）
## 参数不写类型：call_deferred 排队期间节点可能已经被释放，带类型的参数在调用那一刻就报「Cannot convert argument 1 from Object to Object」
func _dress(v: Variant) -> void:
	if not is_instance_valid(v) or not (v is MeshInstance3D):
		return
	var mi := v as MeshInstance3D
	if mi.mesh == null or mi.material_override != null:
		return
	var did := false
	for s in mi.mesh.get_surface_count():
		if mi.get_surface_override_material(s) != null:
			continue
		var src := mi.mesh.surface_get_material(s) as BaseMaterial3D
		if src == null or src.albedo_texture == null or not src.emission_enabled:
			continue
		if src.emission_operator != BaseMaterial3D.EMISSION_OP_MULTIPLY or src.emission_texture != src.albedo_texture:
			continue
		mi.set_surface_override_material(s, _cel_of(src))
		did = true
	if did:
		_dressed.append(weakref(mi))


func _cel_of(src: BaseMaterial3D) -> ShaderMaterial:
	if _cmat.has(src):
		return _cmat[src]
	var m := ShaderMaterial.new()
	m.shader = CREATURE_SH
	m.set_shader_parameter("albedo", src.albedo_color)
	m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("use_vcol", src.vertex_color_use_as_albedo)
	var cut := 0.0
	if src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		cut = src.alpha_scissor_threshold
	elif src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		cut = 0.5
	m.set_shader_parameter("alpha_cut", cut)
	_cmat[src] = m
	return m


func _undress_all() -> void:
	var mine := _cmat.values()
	for w: WeakRef in _dressed:
		var mi := w.get_ref() as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			if mine.has(mi.get_surface_override_material(s)):
				mi.set_surface_override_material(s, null)
	_dressed.clear()


# ---------- 描边 ----------

func _set_ink(on: bool) -> void:
	if not on:
		if _ink != null and is_instance_valid(_ink):
			_ink.queue_free()
		_ink = null
		return
	if _ink != null and is_instance_valid(_ink):
		return
	var cam_rig: Variant = main.get("cam") if main != null else null
	var cam: Camera3D = cam_rig.get("cam") if cam_rig != null else get_viewport().get_camera_3d()
	if cam == null:
		return
	var qm := QuadMesh.new()
	qm.size = Vector2(2.0, 2.0)
	_ink_mat = ShaderMaterial.new()
	_ink_mat.shader = INK_SH
	# 半透明里第二个画：back_blur.gd 是最小值（最先画），线画在虚化之后、所有特效之前
	_ink_mat.render_priority = Material.RENDER_PRIORITY_MIN + 1
	_ink = MeshInstance3D.new()
	_ink.name = "CelInk"
	_ink.mesh = qm
	_ink.material_override = _ink_mat
	_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ink.extra_cull_margin = 16384.0
	_ink.position = Vector3(0.0, 0.0, -1.0)
	cam.add_child(_ink)


# ---------- 光照 / 环境 ----------

func _process(dt: float) -> void:
	if _hint != null:
		_hint_t -= dt
		_hint.modulate.a = clampf(_hint_t / 0.4, 0.0, 1.0)
		if _hint_t <= 0.0:
			_hint.get_parent().queue_free()
			_hint = null
	if _ink != null and is_instance_valid(_ink):
		_ink.visible = get_viewport().get_camera_3d() == _ink.get_parent()
		var ln := _lines_now()
		_ink_mat.set_shader_parameter("world_lines", ln[0])
		_ink_mat.set_shader_parameter("world_far", ln[1])
		_ink_mat.set_shader_parameter("world_sens", ln[2])
		for k: String in ["ink_strength", "line_px", "normal_sens", "line_far"]:
			_ink_mat.set_shader_parameter(k, Tune.val(k))
	if level < 1:
		return
	# 光照 / 环境只在地表用方块世界着色器的地方改：大世界（配色表按区域）和主城（12-08 用户：「大厅这个场景光照太亮了」——
	# 主城的地面 / 建筑也是 block_world.gdshader，换了三渲二代码却还在原来那套亮环境光 + 电影感色调映射 + 粉雾下面，整片发白）。
	# 斗法场的地面是自己的着色器，没换，光照照原样
	var mode := _scene()
	if mode == "":
		if _env != null:
			_release()
		return
	var env := _cur_env()
	var sun := _cur_sun()
	if env != _env or sun != _sun:
		_release()
		_grab(env, sun)
	if _env == null:
		return
	var p: Dictionary = HUB
	match mode:
		"raid":
			p = _pal()
		"ex":
			p = _ex_pal()
		"brawl":
			p = BRAWL
		"test":
			p = TEST if main.get("level") != null else HALL
	# 暗部往灰拉（12-09 涩谷那套）：大世界按区域配色表的 ssat，新两关只在白天拉（夜里 / 洞窟的蓝留着）
	var ssat := SHADOW_SAT
	if mode == "raid" or mode == "hub":
		ssat = float(p.get("ssat", SHADOW_SAT))
	elif mode == "ex":
		ssat = lerpf(1.0, SHADOW_SAT, float(p.get("day_k", 0.0)))
	elif mode == "brawl" or mode == "test":
		ssat = 1.0
	# 调参面板的几项：暗部 / 受光的冷暖程度（往同亮度的灰拉或推开）和亮度倍率
	var shadow: Color = _tint(p["shadow"], Tune.val("cool_k") * ssat) * Tune.val("shadow_k")
	var lit: Color = _tint(p["lit"], Tune.val("warm_k")) * Tune.val("lit_k")
	var e := _env
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = shadow
	e.ambient_light_energy = 1.0
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.tonemap_exposure = 1.0
	e.ssao_enabled = false
	e.ssil_enabled = false
	e.sdfgi_enabled = false
	e.volumetric_fog_enabled = false
	# 远景：按距离淡进一层天色（参考图远处的楼微微发白）。大世界不要高度雾（谷底、柱脚一片白）；主城留着（岛下面的云海靠它）
	# 新两关的雾照它自己的（夜里 / 洞窟 / 沙暴的雾是玩法的一部分）
	# 斗法场 / 试剑台 / 教学场的雾也照它们自己的（星界地平线 / 灰场）
	if mode == "raid" or mode == "hub":
		_fog(e, p, mode)
	e.adjustment_enabled = true
	e.adjustment_color_correction = null
	e.adjustment_saturation = Tune.val("env_sat")
	e.adjustment_contrast = Tune.val("env_contrast")
	e.adjustment_brightness = Tune.val("env_bright")
	e.glow_enabled = true
	e.glow_intensity = (0.25 if mode == "hub" else 0.35) * Tune.val("glow_k")
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.08
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	if _sun != null:
		# 主光 = 受光色 − 暗部色，在线性空间里减（光是线性相加的）。12-09 以前在屏幕色里直接减，受光面比配色表暗、偏粉灰
		var ll := lit.srgb_to_linear()
		var ls := shadow.srgb_to_linear()
		var sc := Color(maxf(ll.r - ls.r, 0.0), maxf(ll.g - ls.g, 0.0), maxf(ll.b - ls.b, 0.0))
		var en := maxf(maxf(sc.r, sc.g), maxf(sc.b, 0.001))
		_sun.light_color = Color(sc.r / en, sc.g / en, sc.b / en).linear_to_srgb()
		_sun.light_energy = en
		_sun.shadow_blur = 0.0
		_sun.shadow_opacity = 1.0
		_sun.light_angular_distance = 0.0
	# 其余平行光（斗法场的暖补光）关掉：三渲二只认一盏主光，背光面就是环境光那块干净的颜色
	for d: Array in _dim:
		var dl := d[0] as DirectionalLight3D
		if is_instance_valid(dl):
			dl.light_energy = 0.0
	var sm := _sky_mat()
	if sm != null and mode == "ex":
		if _sky_kind == "block" and p.has("top"):
			var dk := float(p["day_k"])
			sm.set_shader_parameter("top_col", (sm.get_shader_parameter("top_col") as Color).lerp(p["top"], dk))
			sm.set_shader_parameter("hor_col", (sm.get_shader_parameter("hor_col") as Color).lerp(p["hor"], dk))
	elif sm != null:
		if _sky_kind == "block":
			sm.set_shader_parameter("top_col", p["top"])
			sm.set_shader_parameter("hor_col", p["hor"])
			sm.set_shader_parameter("low_col", (p["haze"] as Color).lerp(p["hor"], 0.5))
		elif _sky_kind == "pano":
			# 全景天空图：原来经电影感色调映射压过一道，换成线性以后会亮一截，压回去
			sm.set_shader_parameter("exposure", float(p.get("sky_expo", 1.0)))


## k = 1 原色；0 = 同亮度的灰；> 1 色相不变、离灰更远
func _tint(c: Color, k: float) -> Color:
	var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	return Color(maxf(l + (c.r - l) * k, 0.0), maxf(l + (c.g - l) * k, 0.0), maxf(l + (c.b - l) * k, 0.0))


func _fog(e: Environment, p: Dictionary, mode: String) -> void:
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = p["haze"]
	e.fog_light_energy = 1.0
	e.fog_density = float(p["haze_k"]) * Tune.val("haze_k")
	e.fog_aerial_perspective = 0.0
	e.fog_height_density = 0.0 if mode == "raid" else float(_snap_env.get("fog_height_density", 0.0))
	e.fog_sky_affect = 0.0
	e.fog_sun_scatter = 0.0
	e.fog_depth_begin = 160.0 if mode == "raid" else 240.0
	e.fog_depth_end = 1100.0 if mode == "raid" else 1600.0
	e.fog_depth_curve = 1.3


## 新两关：按关卡自己的昼夜 / 洞窟 / 沙暴取三渲二的明暗（day_k 给天空用：白天才加蓝）
func _ex_pal() -> Dictionary:
	var lv: Node = main.get("level")
	var tab: Dictionary = EX_PAL["lab" if str(lv.get("map_id")) == "lab" else "desert"]
	var day: Dictionary = tab["day"]
	if str(lv.get("layer")) == "cavern":
		var cv: Dictionary = tab["cave"]
		return {"shadow": cv["shadow"], "lit": cv["lit"], "day_k": 0.0}
	var nk := clampf(float(lv.call("night_k")) if lv.has_method("night_k") else 0.0, 0.0, 1.0)
	var ngt: Dictionary = tab["night"]
	var sh: Color = (day["shadow"] as Color).lerp(ngt["shadow"], nk)
	var lt: Color = (day["lit"] as Color).lerp(ngt["lit"], nk)
	var sk := clampf(float(lv.get("_storm_k")) if lv.get("_storm_k") != null else 0.0, 0.0, 1.0)
	if sk > 0.001:
		# 沙暴：暗部偏沙黄、日光弱一半（同 ex_level 的 STORM：sun_e × (1 − 0.45 sk)）
		sh = sh.lerp(STORM_SHADOW, sk * 0.5)
		lt = sh + (lt - sh) * (1.0 - 0.45 * sk)
	return {"shadow": sh, "lit": lt, "top": day["top"], "hor": day["hor"], "day_k": 1.0 - nk}


func _raid() -> Node:
	var lv: Variant = main.get("level") if main != null else null
	if lv == null or not is_instance_valid(lv):
		return null
	var rd: Variant = (lv as Node).get("raid")
	return rd if rd != null and is_instance_valid(rd) else null


## 主城（不在任何关卡里、主城开着）：和 back_blur.gd 判「在主城」的条件一样
func _hub() -> Node:
	if main == null:
		return null
	var lv: Variant = main.get("level")
	if lv != null and is_instance_valid(lv):
		return null
	var hub: Variant = main.get("hub")
	if hub == null or not is_instance_valid(hub) or not bool((hub as Node).get("active")):
		return null
	return hub


func _scene() -> String:
	if _raid() != null:
		var lv: Variant = main.get("level")
		if (lv as Node).get("map_id") != null and (lv as Node).has_method("night_k"):
			return "ex"
		return "raid"
	if _hub() != null:
		return "hub"
	var lv: Variant = main.get("level") if main != null else null
	if lv != null and is_instance_valid(lv):
		var sc: Script = (lv as Node).get_script()
		var sp := str(sc.resource_path) if sc != null else ""
		if sp.ends_with("brawl_level.gd"):
			return "brawl"
		if sp.contains("/tutor/"):
			return "test"
		return ""
	if _hall() != null:
		return "test"
	return ""


## 试剑台（老大厅）：不在关卡里、主城没开、老大厅那棵树显示着
func _hall() -> Node:
	if main == null:
		return null
	var hr: Variant = main.get("_hall_root")
	if hr == null or not is_instance_valid(hr) or not (hr as Node3D).visible:
		return null
	var hl: Variant = main.get("hall")
	return hl if hl != null and is_instance_valid(hl) else hr


## 斗法场 / 教学场 / 试剑台：关卡根下找环境和平行光
func _scene_root() -> Node:
	var lv: Variant = main.get("level") if main != null else null
	if lv != null and is_instance_valid(lv):
		return lv
	return _hall()


func _scene_lights() -> Array:
	var root := _scene_root()
	if root == null:
		return []
	return root.find_children("*", "DirectionalLight3D", true, false)


func _lines_now() -> Array:
	var dl: Array = LINES.get(_scene(), [0.0, 120.0, 1.0])
	var wl := float(dl[0])
	var far := float(dl[1])
	var sens := float(dl[2])
	if scene_lines > 0.0:
		wl = scene_lines
		far = scene_far
		sens = 1.0
	if lines_user >= 0.0:
		wl = lines_user
	return [maxf(maxf(wl, world_lines), Tune.val("world_lines")), far, sens]


func _cur_env() -> Environment:
	var rd := _raid()
	if rd != null and rd.get("_env") != null:
		return rd.get("_env")
	var hub := _hub()
	if hub != null:
		var we: Variant = hub.get("_env")
		if we != null and is_instance_valid(we):
			return (we as WorldEnvironment).environment
	var root := _scene_root()
	if root != null:
		for n: Node in root.find_children("*", "WorldEnvironment", true, false):
			if n.is_inside_tree() and (n as WorldEnvironment).environment != null:
				return (n as WorldEnvironment).environment
	var w := get_viewport().find_world_3d()
	return w.environment if w != null else null


func _cur_sun() -> DirectionalLight3D:
	var rd := _raid()
	if rd != null and rd.get("_sun") != null:
		return rd.get("_sun")
	var hub := _hub()
	if hub != null and hub.get("_sun") != null:
		return hub.get("_sun")
	# 斗法场 / 试剑台 / 教学场：带影子的那盏是主光
	for n: Node in _scene_lights():
		if (n as DirectionalLight3D).shadow_enabled and (n as Node3D).is_visible_in_tree():
			return n
	return null


var _sky_kind := ""

func _sky_mat() -> ShaderMaterial:
	if _env == null or _env.sky == null:
		return null
	var sm := _env.sky.sky_material as ShaderMaterial
	if sm == null or sm.shader == null:
		return null
	var path := str(sm.shader.resource_path)
	if path.ends_with("block_sky.gdshader"):
		_sky_kind = "block"
	elif path.ends_with("pano_sky.gdshader"):
		_sky_kind = "pano"
	else:
		return null
	return sm


func _pal() -> Dictionary:
	var pl: Variant = main.get("player") if main != null else null
	if _raid() == null or pl == null:
		return PAL[0]
	var p := (pl as Node3D).global_position
	var w := Data.region_weights(p.x, p.z)
	var out := {"shadow": Color(0, 0, 0), "lit": Color(0, 0, 0), "top": Color(0, 0, 0), "hor": Color(0, 0, 0), "haze": Color(0, 0, 0), "haze_k": 0.0, "ssat": 0.0}
	for i in PAL.size():
		var k := float(w[i])
		for key: String in out:
			if key == "haze_k" or key == "ssat":
				out[key] = float(out[key]) + float(PAL[i][key]) * k
			else:
				out[key] = (out[key] as Color) + (PAL[i][key] as Color) * k
	return out


func _grab(env: Environment, sun: DirectionalLight3D) -> void:
	_env = env
	_sun = sun
	_snap_env.clear()
	_snap_sun.clear()
	_snap_sky.clear()
	if _env != null:
		for k: String in ENV_KEYS:
			_snap_env[k] = _env.get(k)
		var sm := _sky_mat()
		if sm != null:
			for k: String in (SKY_KEYS if _sky_kind == "block" else ["exposure"]):
				_snap_sky[k] = sm.get_shader_parameter(k)
	if _sun != null:
		for k: String in SUN_KEYS:
			_snap_sun[k] = _sun.get(k)
	_dim.clear()
	if _sun != null and _hub() == null and _raid() == null:
		for n: Node in _scene_lights():
			if n != _sun:
				_dim.append([n, (n as DirectionalLight3D).light_energy])


func _release() -> void:
	if _env != null:
		for k: String in _snap_env:
			_env.set(k, _snap_env[k])
		var sm := _sky_mat()
		if sm != null:
			for k: String in _snap_sky:
				sm.set_shader_parameter(k, _snap_sky[k])
	if _sun != null and is_instance_valid(_sun):
		for k: String in _snap_sun:
			_sun.set(k, _snap_sun[k])
	for d: Array in _dim:
		if is_instance_valid(d[0]):
			(d[0] as DirectionalLight3D).light_energy = float(d[1])
	_dim.clear()
	_env = null
	_sun = null
	_snap_env.clear()
	_snap_sun.clear()
	_snap_sky.clear()


# ---------- 切档提示 ----------

const NAMES := ["原画面", "光照 + 地形", "+ 角色和怪", "+ 描边（全套）"]

func _toast() -> void:
	if _hint == null:
		var cl := CanvasLayer.new()
		cl.layer = 120
		add_child(cl)
		_hint = Label.new()
		_hint.position = Vector2(24.0, 120.0)
		_hint.add_theme_font_size_override("font_size", 22)
		_hint.add_theme_color_override("font_color", Color(1, 1, 1))
		_hint.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.16))
		_hint.add_theme_constant_override("outline_size", 6)
		cl.add_child(_hint)
	_hint.text = "三渲二 %d/3：%s%s" % [level, NAMES[level], "（场景也描线）" if level >= 3 and _lines_now()[0] > 0.0 else "（场景不描线）" if level >= 3 else ""]
	_hint_t = 1.8
