extends RefCounted
## 三渲二调参（2026-12-08 晚用户：「做一个工具，把一些能调的参数给我，我自己来调」）。
## 这里是参数表 + 读写 user://cel_tune.json；面板是 cel_tuner.gd（游戏里按 F9）。
## 存档只记和默认值不一样的那几项：以后改默认值，用户没动过的项跟着新默认走。
## 用这些值的地方（「去处」一列）：
##   g 着色器全局参数（cel_*）：cel_mode 开机时用 RenderingServer 注册，shaders/cel/ 下的地形 / 角色着色器 `global uniform` 读，拖动立刻生效
##   e 环境光照：cel_mode._process 每帧覆盖环境 / 主光时乘上去
##   i 描边：cel_mode 每帧写进描边材质
## 故意不写 class_name：用 preload 引用。

const PATH := "user://cel_tune.json"
const TEST_PATH := "user://cel_tune_selftest.json"     # --cel-tune-test 自检用，不碰用户调好的那份

## [键, 名字, 分组, 默认, 最小, 最大, 步长, 去处, 说明]
## 默认值 12-08 晚第二轮（用户：「饱和度又有点过重了」）：地形饱和度 1.4 → 1.25、整体饱和度 1.12 → 1.05、灰白方块 1.1 → 1.05
const PARAMS := [
	["cel_sat", "地形饱和度", "场景颜色", 1.25, 0.8, 1.8, 0.01, "g", "草、沙、屋顶、树这些本来有颜色的方块"],
	["cel_sat_grey", "灰白方块饱和度", "场景颜色", 1.05, 0.8, 1.5, 0.01, "g", "灰石头、白墙、铺地（颜色很淡的方块）。太高会泛粉"],
	["cel_brighten", "地形提亮", "场景颜色", 0.55, 0.0, 1.0, 0.01, "g", "固有色往亮里提多少。越高越通透，但也越淡"],
	["cel_sat_jit", "每格艳淡变化", "场景颜色", 0.14, 0.0, 0.5, 0.01, "g", "每格方块饱和度随机差一点，像手涂的色块。0 = 一样艳"],
	["cel_grain", "每格明暗变化", "场景颜色", 0.065, 0.0, 0.2, 0.005, "g", "每格方块深浅随机差一点。0 = 完全平涂"],
	["cel_seam", "方块接缝暗边", "场景颜色", 0.05, 0.0, 0.3, 0.01, "g", "方块之间那道暗边的深浅"],
	["lit_k", "受光面亮度", "光照", 1.0, 0.6, 1.4, 0.01, "e", "太阳照到的地方有多亮"],
	["shadow_k", "暗部亮度", "光照", 1.0, 0.5, 1.4, 0.01, "e", "背光面和影子有多亮。高了明暗对比变弱"],
	["cool_k", "暗部蓝紫程度", "光照", 1.0, 0.0, 2.0, 0.02, "e", "影子偏蓝紫的程度。0 = 灰影子，1 = 现在，2 = 更蓝"],
	["warm_k", "受光暖色程度", "光照", 1.0, 0.0, 3.0, 0.05, "e", "阳光偏暖黄的程度。0 = 白光"],
	["haze_k", "远景雾浓度", "光照", 1.0, 0.0, 2.0, 0.02, "e", "远处淡进天色的程度（沙海、天工用它们自己的雾，不受这项影响）"],
	["glow_k", "泛光", "光照", 1.0, 0.0, 3.0, 0.05, "e", "亮处（天空、白墙、特效）往外晕开的光"],
	["env_sat", "整体饱和度", "整体画面", 1.05, 0.7, 1.5, 0.01, "e", "整个 3D 画面（连角色、特效）一起加减饱和"],
	["env_contrast", "整体对比度", "整体画面", 1.0, 0.7, 1.4, 0.01, "e", ""],
	["env_bright", "整体亮度", "整体画面", 1.0, 0.7, 1.3, 0.01, "e", ""],
	["cel_char_sat", "角色和怪饱和度", "角色和怪", 1.12, 0.8, 1.6, 0.01, "g", "主角、道友、怪的贴图颜色"],
	["cel_char_brighten", "角色和怪提亮", "角色和怪", 0.12, 0.0, 0.6, 0.01, "g", ""],
	["cel_rim", "角色边缘光", "角色和怪", 0.4, 0.0, 1.2, 0.02, "g", "受光那一侧轮廓上的一道亮边，让人从背景里跳出来"],
	["ink_strength", "描边浓度", "描边", 0.92, 0.0, 1.0, 0.01, "i", "0 = 不描边"],
	["line_px", "描边粗细", "描边", 1.25, 0.5, 3.0, 0.05, "i", "720p 下的半宽像素，画面大了自动跟着粗"],
	["normal_sens", "内部折线阈值", "描边", 1.2, 0.3, 3.0, 0.05, "i", "越小，衣服、头发里面画的线越多"],
	["line_far", "描边可见距离", "描边", 160.0, 40.0, 400.0, 5.0, "i", "多远以外的角色和怪不描边（米）"],
	["world_lines", "场景也描线", "描边", 0.0, 0.0, 1.0, 0.02, "i", "地形、房子也描线的浓度（F7 是 0 / 0.6 快捷切换）"],
]

static var v := {}
static var _loaded := false
static var _registered := false


static func ensure() -> void:
	if _loaded:
		return
	_loaded = true
	for p: Array in PARAMS:
		v[p[0]] = float(p[3])
	if not FileAccess.file_exists(path()):
		return
	var f := FileAccess.open(path(), FileAccess.READ)
	if f == null:
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		for k: String in d:
			if v.has(k):
				v[k] = clampf(float(d[k]), float(row(k)[4]), float(row(k)[5]))


static func path() -> String:
	return TEST_PATH if OS.get_cmdline_user_args().has("--cel-tune-test") else PATH


static func row(k: String) -> Array:
	for p: Array in PARAMS:
		if p[0] == k:
			return p
	return []


static func val(k: String) -> float:
	ensure()
	return float(v.get(k, 0.0))


static func default_of(k: String) -> float:
	return float(row(k)[3])


static func set_val(k: String, x: float) -> void:
	ensure()
	v[k] = x
	if str(row(k)[7]) == "g":
		RenderingServer.global_shader_parameter_set(k, x)


static func reset_all() -> void:
	for p: Array in PARAMS:
		set_val(str(p[0]), float(p[3]))


## 只存和默认值不一样的项
static func save() -> void:
	var d := {}
	for p: Array in PARAMS:
		var k: String = p[0]
		if absf(float(v[k]) - float(p[3])) > 0.0001:
			d[k] = snappedf(float(v[k]), 0.0001)
	if d.is_empty():
		if FileAccess.file_exists(path()):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path()))
		return
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d, "\t"))


## 全部参数（复制给别人 / 发给 Claude 定成默认用）
static func dump() -> String:
	var lines: PackedStringArray = []
	for p: Array in PARAMS:
		var k: String = p[0]
		var mark := "" if absf(float(v[k]) - float(p[3])) <= 0.0001 else "   ← 改过（默认 %s）" % _fmt(float(p[3]), float(p[6]))
		lines.append("%s（%s）= %s%s" % [p[1], k, _fmt(float(v[k]), float(p[6])), mark])
	return "三渲二调参\n" + "\n".join(lines)


static func _fmt(x: float, step: float) -> String:
	if step >= 1.0:
		return "%d" % roundi(x)
	if step >= 0.01:
		return "%.2f" % x
	return "%.3f" % x


static func fmt(k: String) -> String:
	return _fmt(val(k), float(row(k)[6]))


## 着色器里 `global uniform` 用到的参数：要在换进三渲二代码（编译）之前注册好，不然着色器编译失败。
## 一个进程只注册一次（RenderingServer 的 global_shader_parameter_get_list / get 只能在编辑器里用，运行时一调就报错，所以自己记）
static func register_globals() -> void:
	ensure()
	for p: Array in PARAMS:
		if str(p[7]) != "g":
			continue
		var k: String = p[0]
		if _registered:
			RenderingServer.global_shader_parameter_set(k, float(v[k]))
		else:
			RenderingServer.global_shader_parameter_add(k, RenderingServer.GLOBAL_VAR_TYPE_FLOAT, float(v[k]))
	_registered = true
