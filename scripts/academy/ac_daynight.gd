extends Node3D
## 超能学院大厅的昼夜（2026-12-11）：清晨 → 白天 → 黄昏 → 夜 → 清晨，24 小时压成 DAY_SEC 秒走一圈，按公共时钟算（同一局域网里大家看到的是同一个时辰）。
## 天空 / 阳光 / 暗部色 / 雾 / 霓虹都从 KEYS 里按钟点插值。光照口径同涩谷、东京铁塔（tt_level._cel_env）：
## 环境光 = 暗部色，主光 = 受光色 − 暗部色（线性空间减），线性色调映射 —— 画面上看到的颜色就是表里写的颜色。
## 主光（和影子）一小步一小步地转（SUN_STEP 秒一次），不然影子的锯齿会一直爬。

const SH_SKY := preload("res://shaders/academy/ac_sky.gdshader")
const WorldClock := preload("res://scripts/world/world_clock.gd")

const DAY_SEC := 720.0        # 一天 = 12 分钟
const SUN_STEP := 1.0
const COMPAT_E := 1.2          # 网页 / 手机：带影主光的亮度系数（角色 / 怪的着色器按这个不过曝），场景在 ac_light.gdshaderinc 里补回来

## 钟点 → 画面。z/m/h 天顶 / 天中 / 地平线；a/b 云海亮 / 暗；c1/c2/c3 云的亮 / 中 / 暗；lit/sh 受光色 / 暗部色；hz 雾；n 夜（窗灯、霓虹）；st 星；mo 月；su 太阳光晕；sc 太阳色；gl 辉光
const KEYS: Array = [
	{"t": 0.0, "z": "0f1650", "m": "2a3a96", "h": "6674cf", "a": "8f9be6", "b": "4a58b4", "c1": "a9b4f2", "c2": "6674c8", "c3": "3a4596", "lit": "9aaaf4", "sh": "4f5cb2", "hz": "5462b8", "n": 1.0, "st": 1.0, "mo": 1.0, "su": 0.0, "sc": "ffffff", "gl": 0.38},
	{"t": 4.2, "z": "131b5c", "m": "3548a6", "h": "8a86d8", "a": "a8a6ea", "b": "5c62bd", "c1": "c0b8f4", "c2": "7c7ed0", "c3": "474fa0", "lit": "b0b8f6", "sh": "626ebc", "hz": "6a70c4", "n": 0.95, "st": 0.8, "mo": 0.7, "su": 0.0, "sc": "ffd0b0", "gl": 0.36},
	{"t": 5.6, "z": "3f63d0", "m": "8ea2f2", "h": "ffc9c2", "a": "ffe3dc", "b": "b9a8e0", "c1": "fff0e4", "c2": "f4bcd0", "c3": "a09ad8", "lit": "ffe2d6", "sh": "8f94d8", "hz": "d8b8de", "n": 0.35, "st": 0.15, "mo": 0.1, "su": 1.0, "sc": "ffc8a0", "gl": 0.3},
	{"t": 7.2, "z": "2f7cec", "m": "72b8ff", "h": "d9f1ff", "a": "f8fbff", "b": "bcd2f4", "c1": "ffffff", "c2": "dfe9fb", "c3": "a9bdec", "lit": "fff8ea", "sh": "a3b7ee", "hz": "bfdcfa", "n": 0.0, "st": 0.0, "mo": 0.0, "su": 1.0, "sc": "fff0cc", "gl": 0.22},
	{"t": 12.0, "z": "1a62e2", "m": "4ea4ff", "h": "bde6ff", "a": "f4faff", "b": "b2cdf4", "c1": "ffffff", "c2": "dde9fb", "c3": "a2b9ec", "lit": "ffffff", "sh": "a0b6ee", "hz": "b4d8fa", "n": 0.0, "st": 0.0, "mo": 0.0, "su": 0.8, "sc": "fffbe8", "gl": 0.2},
	{"t": 16.2, "z": "2468e0", "m": "62acfb", "h": "dcecf8", "a": "fbf8f4", "b": "bccdf0", "c1": "fffdf6", "c2": "e6e6f8", "c3": "a8b4e6", "lit": "fff6e2", "sh": "a4b2ea", "hz": "c4daf4", "n": 0.0, "st": 0.0, "mo": 0.0, "su": 1.0, "sc": "fff0c8", "gl": 0.22},
	{"t": 17.6, "z": "4668d6", "m": "c09cdc", "h": "ffcf96", "a": "ffdcae", "b": "c896c8", "c1": "fff0cc", "c2": "fcb8a4", "c3": "a878c0", "lit": "ffe0b4", "sh": "9a90d8", "hz": "eec0b8", "n": 0.15, "st": 0.0, "mo": 0.0, "su": 1.2, "sc": "ffd890", "gl": 0.28},
	{"t": 18.6, "z": "37399e", "m": "b45cb4", "h": "ff9c78", "a": "ffb896", "b": "96589e", "c1": "ffcfa4", "c2": "e880a0", "c3": "7a4a9e", "lit": "ffbe96", "sh": "8674c8", "hz": "d88ab0", "n": 0.55, "st": 0.15, "mo": 0.2, "su": 1.2, "sc": "ff9c60", "gl": 0.34},
	{"t": 19.8, "z": "1a1c66", "m": "56389e", "h": "c87cc8", "a": "b28ae0", "b": "5a4aa8", "c1": "dca8ec", "c2": "8a64c0", "c3": "43408e", "lit": "c0a8f2", "sh": "6660b8", "hz": "7e62b8", "n": 0.95, "st": 0.7, "mo": 0.8, "su": 0.0, "sc": "ff9c60", "gl": 0.36},
	{"t": 21.0, "z": "0f1650", "m": "2c3998", "h": "6a72d0", "a": "929be8", "b": "4c58b6", "c1": "acb2f2", "c2": "6874c8", "c3": "3b4598", "lit": "9aaaf4", "sh": "4f5cb2", "hz": "5662b8", "n": 1.0, "st": 1.0, "mo": 1.0, "su": 0.0, "sc": "ffffff", "gl": 0.38},
	{"t": 24.0, "z": "0f1650", "m": "2a3a96", "h": "6674cf", "a": "8f9be6", "b": "4a58b4", "c1": "a9b4f2", "c2": "6674c8", "c3": "3a4596", "lit": "9aaaf4", "sh": "4f5cb2", "hz": "5462b8", "n": 1.0, "st": 1.0, "mo": 1.0, "su": 0.0, "sc": "ffffff", "gl": 0.38},
]
const COLS: Array[String] = ["z", "m", "h", "a", "b", "c1", "c2", "c3", "lit", "sh", "hz", "sc"]
const NUMS: Array[String] = ["n", "st", "mo", "su", "gl"]
const NAMES: Array = [[0.0, "深夜"], [4.5, "清晨"], [7.0, "早上"], [11.0, "正午"], [14.0, "午后"], [17.0, "黄昏"], [19.2, "夜晚"], [23.0, "深夜"]]

var env: Environment
var sun: DirectionalLight3D
var campus: Node3D                 # ac_campus.gd
var mobile := false
var fixed_hour := -1.0             # ≥ 0：钉死在这个钟点（自检）
var space_k := 0.0                 # 飞高了：天混成宇宙（ac_hall.gd 给）
var hour := 10.0
var night := 0.0
var cur: Dictionary = {}
var active := true
var _compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"

var we: WorldEnvironment
var _sky: ShaderMaterial
var _keys: Array = []
var _t := 0.0
var _last_space := -1.0


func setup(is_mobile: bool, c: Node3D) -> void:
	mobile = is_mobile
	campus = c
	for k: Dictionary in KEYS:
		var d := {"t": float(k["t"])}
		for s: String in COLS:
			d[s] = Color(str(k[s]))
		for s: String in NUMS:
			d[s] = float(k[s])
		_keys.append(d)
	env = Environment.new()
	_sky = ShaderMaterial.new()
	_sky.shader = SH_SKY
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.008
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 5
	fn.fractal_gain = 0.5
	fn.seed = 21
	nt.noise = fn
	_sky.set_shader_parameter("cloud_noise", nt)
	var sk := Sky.new()
	sk.sky_material = _sky
	sk.radiance_size = Sky.RADIANCE_SIZE_32
	sk.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sk
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 120.0
	env.fog_depth_end = 1600.0
	env.fog_depth_curve = 1.0
	env.fog_density = 0.32
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = 0.0
	# 网页上各场景都留一点散射（看不出来）：引擎按它是不是 0 编两套着色器，大厅是 0、城里不是 0 时，进图要把大厅编过的五十几个重编一遍
	env.fog_sun_scatter = .001 if OS.has_feature("web") else 0.0
	env.fog_height_density = 0.0
	env.glow_enabled = true
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for i in 7:
		env.set_glow_level(i, 1.0 if i >= 1 and i <= 4 else 0.0)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.0
	env.adjustment_brightness = 1.0
	we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	# 阴影滤波和模糊沿用工程与画质选项，避免切回学院时污染其他场景。
	sun.shadow_opacity = 1.0
	sun.light_angular_distance = 0.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 2.2
	# 手机端单级联覆盖常用视距，避免整个学院重复投影，桌面保留原四级。
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if mobile else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = false
	sun.directional_shadow_max_distance = 80.0 if mobile else 210.0
	sun.directional_shadow_split_1 = 0.22 if mobile else 0.09
	sun.directional_shadow_split_2 = 0.25
	sun.directional_shadow_split_3 = 0.55
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)
	_apply(true)


func set_active(on: bool) -> void:
	active = on
	visible = on
	sun.visible = on
	# 环境节点摘下来（不是把 environment 置空）：斗法场的天窗还要拿 hub._env.environment 去画窗里的样子；摘着的时候由 hub_hall._exit_tree 释放
	if on and we.get_parent() == null:
		add_child(we)
	elif not on and we.get_parent() == self:
		remove_child(we)
	if on:
		# 这里仅恢复昼夜参数，不再全局强设硬阴影。
		_apply(true)


static func clock_hour() -> float:
	return fposmod(WorldClock.now() / DAY_SEC, 1.0) * 24.0


## 现在叫什么时辰（清晨 / 早上 / …）
func label() -> String:
	var out := "深夜"
	for p: Array in NAMES:
		if hour < float(p[0]):
			break
		out = str(p[1])
	return out


func _process(dt: float) -> void:
	if not active or env == null:
		return
	_t -= dt
	if absf(space_k - _last_space) > 0.004:
		_last_space = space_k
		_sky.set_shader_parameter("mix_b", space_k)
	if _t <= 0.0:
		_t = SUN_STEP
		_apply(false)


func sample(h: float) -> Dictionary:
	var i := 0
	while i < _keys.size() - 2 and float(_keys[i + 1]["t"]) <= h:
		i += 1
	var a: Dictionary = _keys[i]
	var b: Dictionary = _keys[i + 1]
	var k := clampf((h - float(a["t"])) / maxf(float(b["t"]) - float(a["t"]), 0.001), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var o := {}
	for s: String in COLS:
		o[s] = (a[s] as Color).lerp(b[s], k)
	for s: String in NUMS:
		o[s] = lerpf(float(a[s]), float(b[s]), k)
	return o


## 太阳在天上的方向（指向太阳）：东边升、从南边（校门那边）过、西边落 —— 白天主楼正面一直是亮的
static func sun_path(h: float) -> Vector3:
	var th := clampf((h - 5.6) / 13.0, -0.05, 1.05) * PI
	return Vector3(cos(th), maxf(sin(th), 0.0) * 0.95 + 0.06, 0.62).normalized()


## 主光方向：白天跟太阳（最低抬到 24°，不然影子拉得没边），夜里从左前上方来
static func key_dir(h: float) -> Vector3:
	var d := sun_path(h)
	d.y = maxf(d.y, 0.42)
	d = d.normalized()
	var nd := Vector3(-0.46, 0.72, 0.52).normalized()
	var k := 0.0
	if h >= 18.6:
		k = smoothstep(18.6, 19.8, h)
	elif h <= 5.6:
		k = 1.0 - smoothstep(4.2, 5.6, h)
	return d.slerp(nd, k)


## 主光的颜色 / 亮度 = 受光色 − 暗部色。桌面在线性空间里减；网页 / 手机（兼容渲染器）带影子的平行光是另画一遍、
## 在屏幕色里叠上去的（hub_hall 里那个 0.11 就是为这个），所以在屏幕色里减，再换回线性的亮度
static func sun_light(lit: Color, sh: Color, compat: bool) -> Array:
	if compat:
		var d := Color(maxf(lit.r - sh.r, 0.0), maxf(lit.g - sh.g, 0.0), maxf(lit.b - sh.b, 0.0))
		d = d.srgb_to_linear()
		var m := maxf(maxf(d.r, d.g), maxf(d.b, 0.001))
		return [Color(d.r / m, d.g / m, d.b / m).linear_to_srgb(), m * COMPAT_E]
	var ll := lit.srgb_to_linear()
	var ls := sh.srgb_to_linear()
	var sc := Color(maxf(ll.r - ls.r, 0.0), maxf(ll.g - ls.g, 0.0), maxf(ll.b - ls.b, 0.0))
	var en := maxf(maxf(sc.r, sc.g), maxf(sc.b, 0.001))
	return [Color(sc.r / en, sc.g / en, sc.b / en).linear_to_srgb(), en]


static func _v3(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func apply_now() -> void:
	_apply(true)


func _apply(force: bool) -> void:
	hour = fixed_hour if fixed_hour >= 0.0 else clock_hour()
	var c := sample(hour)
	cur = c
	night = float(c["n"])
	_sky.set_shader_parameter("zenith", _v3(c["z"]))
	_sky.set_shader_parameter("mid", _v3(c["m"]))
	_sky.set_shader_parameter("horizon", _v3(c["h"]))
	_sky.set_shader_parameter("sea_a", _v3(c["a"]))
	_sky.set_shader_parameter("sea_b", _v3(c["b"]))
	_sky.set_shader_parameter("cloud_lit", _v3(c["c1"]))
	_sky.set_shader_parameter("cloud_mid", _v3(c["c2"]))
	_sky.set_shader_parameter("cloud_dark", _v3(c["c3"]))
	_sky.set_shader_parameter("sun_col", _v3(c["sc"]))
	_sky.set_shader_parameter("sun_k", float(c["su"]))
	_sky.set_shader_parameter("star_k", float(c["st"]))
	_sky.set_shader_parameter("moon_k", float(c["mo"]))
	_sky.set_shader_parameter("sun_dir", sun_path(hour))
	_sky.set_shader_parameter("moon_dir", Vector3(-0.42, 0.36 + 0.1 * cos((hour - 1.0) / 24.0 * TAU), -0.78).normalized())
	_sky.set_shader_parameter("cloud_off", Vector2(0.13 + hour * 0.010, 0.71 + hour * 0.004))
	if force:
		_sky.set_shader_parameter("mix_b", space_k)
	var sh: Color = c["sh"]
	var lit: Color = c["lit"]
	env.ambient_light_color = sh
	env.fog_light_color = c["hz"]
	env.fog_light_energy = 1.0
	env.glow_intensity = float(c["gl"])
	var sl := sun_light(lit, sh, _compat)
	sun.light_color = sl[0]
	sun.light_energy = sl[1]
	var d := key_dir(hour)
	sun.transform = Transform3D(Basis.looking_at(-d, Vector3.UP), Vector3.ZERO)
	if campus != null:
		var m: Color = c["m"]
		campus.set("hour", hour)
		campus.call("set_night", night)
		campus.call("set_sky", m.lerp(c["h"], 0.6), m.lerp(c["z"], 0.35), (c["h"] as Color).lerp(m, 0.35), (c["a"] as Color).lerp(c["h"], 0.4))
