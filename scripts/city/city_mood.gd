extends Node
## 涩谷关卡的「氛围」预设（2026-12-14 美术实验）。
## 负责人原话：「基于这些资料（美术资源/08_参考图/异环），优化一下涉谷这关的美术整体表现，看起来更细腻，有质感，关卡更有氛围感，
## 强化一下二次元的感觉，光照效果，材质表现，环境氛围……先针对涉谷这关做个小实验……发挥你自己的想象更创意」
## 做法：一套预设 = 一组颜色 / 参数，统一灌给天空、环境光 / 主光 / 雾 / 辉光（city_level.cel）、楼、广告屏；
## 着色器里的新参数默认值都是原来的白天，所以 `old` = 完全不灌、和 12-11 的画面一样。
##   dusk  黄昏：太阳压到西北 15° 高、金橙主光 + 蓝紫暗部、粉金的天和云边、三成窗亮灯、
##         远处的楼淡进粉金色的雾、一半行道树开成樱花、飘几片花瓣
##   day   晴天午后：原来的白天 + 一点远景雾 + 樱花
##   night 星河夜（12-15 负责人给了一张星河夜空的参考图，「加入一点流星划过的效果，天空环境也细腻一点」）：
##         冷月光 + 深蓝暗部、约三成窗亮灯、霓虹和大屏更亮；街面仰视压低星河亮度，保留流星；
##         流星是这里另一张加色的 MultiMesh（METEOR_SHADER）：隔两三秒在镜头朝的那片天划过一道，`--city-meteor=倍数` 可以调多少（截图时调大）
##   old   12-11 的画面（对照）
##   sea   海风晴空（CO-01，接了海岸以后的白天）：高太阳、湛蓝的天、一圈手绘积云、远山淡进水蓝的雾，暗部是干净的蓝紫
##   dawn / gold / blue  清晨 / 金色午后 / 日落后的蓝调（12-16 统一时间加的过渡色）
## **12-16 起默认是 cycle：全图一个时辰，按公共时钟在上面这几套之间连续走**（见「统一时间」一节）。
## 开关：`-- --city-mood=预设名` 钉死一套、`--city-hour=钟点` 钉死时辰、`--city-day=秒` 改一天多长；调试版进涩谷 F10 GM 面板的「时段」页（拖钟点 / 快进 / 换地点），`--tod-gm` = 进图就开。
## 12-14 负责人看过第一版：「整体的氛围感倒是可以，就是地上的反射这些效果不是很好，先不要加入这个效果」
## → 湿地面那一整套（反天色 / 楼影 / 夕阳光路 / 广告屏倒影）删了，地面着色器还原成 12-11 的干地面；以后要再做先问。
## 同日接着说：「楼也不要反射的效果，不要玻璃反射」→ 玻璃映的天 / 云 / 太阳亮斑 / 斜高光带也都去掉，三套预设的玻璃都是一块平涂的玻璃色（m_glass_flat）；
## 只有 `old` 还是 12-11 原样（玻璃上有画出来的反光），留着对照。
## 故意不写 class_name：用 preload / load 引用。

# 三个程序已移入地图包。按本图材质文件名识别，避免遍历楼格时反复读取清单。
const CityLite := preload("res://scripts/city/city_lite.gd")
const CityArt := preload("res://scripts/city_harbor/palette.gd")
const CityArea := preload("res://scripts/city/city_area.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")
const BLDG_SHADERS: Array[String] = ["city_bldg.gdshader", "city_bldg_dk.gdshader", "city_dk.gdshader"]

## 颜色都是屏幕色（sRGB 原值）。sun = 指向太阳；cel = city_level.cel 那张表（环境光 / 主光 / 雾 / 辉光 / 调色）；
## sky / bldg / board = 对应着色器的参数；sakura = 行道树开樱花的比例；petals = 飘的花瓣数；flare = 镜头光晕的颜色；
## night = 入夜几成（分区招牌、海边灯）；glint = 海面碎光的亮度
const PRESETS := {
	"sea": {
		"sun": Vector3(0.52, 0.66, 0.54),
		# SCN-12：阳光干净偏暖、暗部是透亮的天蓝，远景淡进浅天蓝；街面 160 米内不起雾
		"cel": {"shadow": Color(0.70, 0.755, 0.87), "lit": Color(1.13, 1.105, 1.065), "haze": Color(0.665, 0.84, 0.985), "haze_k": 0.50,
				"glow": 0.22, "sat": 1.04, "con": 1.02, "bri": 1.0, "glow_th": 1.30, "fog_begin": 160.0, "fog_end": 2400.0, "fog_curve": 1.05,
				"sun_scatter": 0.04, "expo": 1.0, "gl_trim": 1.10},
		"sky": {"mood_k": 1.0, "zenith": Vector3(0.065, 0.31, 0.74), "horizon": Vector3(0.535, 0.785, 0.955), "horizon_sun": Vector3(0.70, 0.875, 0.99),
				"haze": Vector3(0.74, 0.90, 0.995), "haze_sun": Vector3(0.84, 0.94, 0.99), "ground_c": Vector3(0.60, 0.82, 0.95), "band_k": 0.0,
				"grad_pow": 0.60, "sun_col": Vector3(1.0, 0.98, 0.90), "sun_energy": 10.0, "sun_size": 0.99960,
				"halo_col": Vector3(0.26, 0.24, 0.18), "halo_pow": 46.0, "wide_col": Vector3(0.05, 0.05, 0.04), "wide_pow": 6.0,
				"cloud_cover": 0.685, "cloud_rim": Vector3(0.03, 0.035, 0.04), "trail_k": 0.35, "trail_col": Vector3(1.0, 1.0, 1.0), "cumulus_k": 0.78},
		"bldg": {"m_glass_flat": Vector4(0.50, 0.70, 0.89, 1.0),
				"m_grad_lo": Vector3(0.95, 0.965, 0.99), "m_grad_hi": Vector3(1.01, 1.008, 1.01), "m_grad_h": 34.0, "m_sign_glow": 0.19},
		"board": {},
		"sea": {"c_shal": Vector3(0.56, 0.89, 0.84), "c_mid": Vector3(0.19, 0.70, 0.80), "c_deep": Vector3(0.13, 0.50, 0.80), "c_far": Vector3(0.27, 0.58, 0.86), "c_foam": Vector3(0.967, 0.998, 1.0), "haze": Vector3(0.665, 0.84, 0.985)},
		"sakura": 0.17, "petals": 14, "petal_col": Color(1.0, 0.84, 0.90), "flare": Color(1.0, 0.98, 0.92, 0.28),
	},
	"dusk": {
		"sun": Vector3(-0.84, 0.27, -0.42),
		"cel": {"shadow": Color(0.51, 0.50, 0.77), "lit": Color(1.18, 0.93, 0.70), "haze": Color(0.99, 0.72, 0.66), "haze_k": 0.50,
				"glow": 0.42, "sat": 1.08, "con": 1.03, "bri": 1.0, "glow_th": 1.02, "fog_begin": 70.0, "fog_end": 1300.0, "fog_curve": 0.9,
				"sun_scatter": 0.30, "expo": 1.12, "gl_trim": 1.4},
		"sky": {"mood_k": 1.0, "zenith": Vector3(0.19, 0.25, 0.62), "horizon": Vector3(0.80, 0.62, 0.80), "horizon_sun": Vector3(1.0, 0.76, 0.44),
				"haze": Vector3(0.90, 0.70, 0.82), "haze_sun": Vector3(1.0, 0.84, 0.56), "ground_c": Vector3(0.62, 0.52, 0.66),
				"band": Vector3(0.82, 0.50, 0.74), "band_sun": Vector3(1.0, 0.56, 0.48), "band_h": 0.17, "band_w": 0.15, "band_k": 0.55,
				"grad_pow": 0.62, "sun_col": Vector3(1.0, 0.86, 0.60), "sun_energy": 2.4, "sun_size": 0.99900,
				"halo_col": Vector3(0.50, 0.30, 0.12), "halo_pow": 60.0, "wide_col": Vector3(0.30, 0.14, 0.04), "wide_pow": 5.0,
				"cloud_cover": 0.50, "cloud_lit": Vector3(1.0, 0.86, 0.70), "cloud_mid": Vector3(0.96, 0.68, 0.70),
				"cloud_dark": Vector3(0.62, 0.50, 0.74), "cloud_rim": Vector3(0.45, 0.30, 0.12),
				"star_k": 0.30, "moon_k": 0.9, "moon_dir": Vector3(0.52, 0.66, 0.54), "moon_col": Vector3(1.0, 0.96, 0.92),
				"trail_k": 0.85, "trail_col": Vector3(1.0, 0.84, 0.66),
				"cumulus_k": 1.0, "cumulus_lit": Vector3(1.0, 0.84, 0.70), "cumulus_mid": Vector3(0.93, 0.66, 0.70), "cumulus_dark": Vector3(0.64, 0.50, 0.74)},
		"bldg": {"m_glass_flat": Vector4(0.54, 0.54, 0.76, 1.0),
				"m_lit_win": 0.22, "m_win_glow": 0.95, "m_win_b": Vector3(0.74, 0.86, 0.98),
				"m_grad_lo": Vector3(0.88, 0.86, 1.0), "m_grad_hi": Vector3(1.10, 1.0, 0.92), "m_grad_h": 90.0,
				"m_sign_glow": 0.60, "shop_glow": 1.2, "ceil_glow": 1.3},
		"board": {"screen_glow": 1.10, "board_glow": 0.30, "night_k": 0.35}, "night": 0.6,
		"sakura": 0.5, "petals": 90, "petal_col": Color(1.0, 0.80, 0.84), "flare": Color(1.0, 0.74, 0.46, 0.28),
	},
	"day": {
		"sun": Vector3(-0.90, 0.42, -0.10),
		"cel": {"shadow": Color(0.70, 0.755, 0.87), "lit": Color(1.13, 1.105, 1.065), "haze": Color(0.665, 0.84, 0.985), "haze_k": 0.50,
				"glow": 0.22, "sat": 1.04, "con": 1.02, "bri": 1.0, "glow_th": 1.30, "fog_begin": 160.0, "fog_end": 2400.0, "fog_curve": 1.05,
				"sun_scatter": 0.04, "expo": 1.0, "gl_trim": 1.10},
		"sky": {"mood_k": 1.0, "zenith": Vector3(0.10, 0.36, 0.86), "horizon": Vector3(0.58, 0.78, 0.97), "horizon_sun": Vector3(0.74, 0.86, 0.97),
				"haze": Vector3(0.72, 0.85, 0.98), "haze_sun": Vector3(0.92, 0.93, 0.95), "band_k": 0.0,
				"grad_pow": 0.55, "sun_col": Vector3(1.0, 0.96, 0.86), "sun_energy": 12.0, "sun_size": 0.99960,
				"halo_col": Vector3(0.32, 0.28, 0.20), "halo_pow": 50.0, "wide_col": Vector3(0.10, 0.09, 0.06), "wide_pow": 6.0,
				"cloud_cover": 0.44, "cloud_rim": Vector3(0.10, 0.09, 0.06), "trail_k": 0.9, "trail_col": Vector3(1.0, 1.0, 1.0)},
		"bldg": {"m_glass_flat": Vector4(0.62, 0.72, 0.88, 1.0),
				"m_grad_lo": Vector3(0.93, 0.94, 1.0), "m_grad_hi": Vector3(1.04, 1.02, 1.0), "m_grad_h": 90.0, "m_sign_glow": 0.34},
		"board": {},
		"sakura": 0.17, "petals": 14, "petal_col": Color(1.0, 0.84, 0.90), "flare": Color(1.0, 0.95, 0.85, 0.36),
	},
	"night": {
		"sun": Vector3(0.34, 0.80, 0.50),
		"cel": {"shadow": Color(0.265, 0.327, 0.456), "lit": Color(0.463, 0.544, 0.668), "haze": Color(0.14, 0.21, 0.32), "haze_k": 0.54,
				"glow": 0.48, "sat": 1.035, "con": 1.025, "bri": 1.0, "glow_th": 0.94, "fog_begin": 60.0, "fog_end": 1200.0, "fog_curve": 0.9,
				"sun_scatter": 0.0, "expo": 1.17, "gl_trim": 1.9},
		"sky": {"mood_k": 1.0, "zenith": Vector3(0.018, 0.047, 0.109), "horizon": Vector3(0.137, 0.214, 0.35), "horizon_sun": Vector3(0.15, 0.225, 0.36),
				"haze": Vector3(0.16, 0.235, 0.34), "haze_sun": Vector3(0.18, 0.26, 0.39), "ground_c": Vector3(0.127, 0.18, 0.29),
				"band": Vector3(0.075, 0.154, 0.27), "band_sun": Vector3(0.09, 0.17, 0.31), "band_h": 0.30, "band_w": 0.24, "band_k": 0.26,
				"grad_pow": 0.60, "sun_col": Vector3(0.0, 0.0, 0.0), "sun_energy": 0.0,
				"halo_col": Vector3(0.0, 0.0, 0.0), "halo_pow": 60.0, "moon_halo": Vector3(0.10, 0.12, 0.22), "wide_col": Vector3(0.0, 0.0, 0.0),
				"cloud_cover": 0.45, "cloud_lit": Vector3(0.155, 0.24, 0.365), "cloud_mid": Vector3(0.092, 0.16, 0.27),
				"cloud_dark": Vector3(0.044, 0.087, 0.166), "cloud_rim": Vector3(0.14, 0.21, 0.30),
				"star_k": 0.0, "moon_k": 1.0, "moon_dir": Vector3(0.34, 0.80, 0.50), "moon_col": Vector3(1.0, 0.98, 0.94), "trail_k": 0.0,
				"cosmos_k": 0.19, "mw_k": 0.19,
				"cumulus_k": 0.8, "cumulus_lit": Vector3(0.145, 0.21, 0.34), "cumulus_mid": Vector3(0.086, 0.148, 0.255), "cumulus_dark": Vector3(0.057, 0.096, 0.175)},
		"meteor": 0.42, "meteor_head": Color(1.0, 0.97, 0.90), "meteor_tail": Color(0.42, 0.66, 1.0),
		"bldg": {"m_glass_flat": Vector4(0.22, 0.27, 0.48, 1.0),
				"m_lit_win": 0.33, "m_win_glow": 1.20, "m_win_b": Vector3(0.62, 0.796, 0.96),
				"m_grad_lo": Vector3(1.34, 1.10, 1.0), "m_grad_hi": Vector3(0.80, 0.86, 1.06), "m_grad_h": 38.0,
				"m_sign_glow": 0.72, "shop_glow": 1.05, "ceil_glow": 1.35},
		"board": {"screen_glow": 0.88, "board_glow": 0.34, "night_k": 1.0}, "night": 1.0, "glint": 0.45,
		"sakura": 0.17, "petals": 10, "petal_col": Color(0.67, 0.73, 0.84), "flare": Color(0.7, 0.8, 1.0, 0.0),
	},
	# CU-01 雨夜（12-17 负责人定：和星河夜隔天轮换、不做任何反射）：阴云压顶、青色低雾、城市灯光把低云染成紫粉，霓虹 / 窗灯 / 大屏加亮；
	# 雨丝和溅点是 scripts/city_up/cu_rain.gd 画的（rain = 雨多大），路面压暗在 _write 里按 rain 加
	"rain": {
		"sun": Vector3(0.34, 0.80, 0.50),
		"cel": {"shadow": Color(0.216, 0.311, 0.435), "lit": Color(0.383, 0.482, 0.588), "haze": Color(0.131, 0.281, 0.35), "haze_k": 0.64,
				"glow": 0.70, "sat": 1.05, "con": 1.024, "bri": 1.0, "glow_th": 0.88, "fog_begin": 30.0, "fog_end": 640.0, "fog_curve": 0.8,
				"sun_scatter": 0.0, "expo": 1.17, "gl_trim": 1.9},
		"sky": {"mood_k": 1.0, "zenith": Vector3(0.03, 0.06, 0.10), "horizon": Vector3(0.10, 0.25, 0.31), "horizon_sun": Vector3(0.10, 0.25, 0.31),
				"haze": Vector3(0.13, 0.31, 0.37), "haze_sun": Vector3(0.13, 0.31, 0.37), "ground_c": Vector3(0.10, 0.17, 0.23),
				"band": Vector3(0.38, 0.18, 0.44), "band_sun": Vector3(0.38, 0.18, 0.44), "band_h": 0.10, "band_w": 0.14, "band_k": 0.55,
				"grad_pow": 0.60, "sun_col": Vector3(0.0, 0.0, 0.0), "sun_energy": 0.0,
				"halo_col": Vector3(0.0, 0.0, 0.0), "halo_pow": 60.0, "moon_halo": Vector3(0.0, 0.0, 0.0), "wide_col": Vector3(0.0, 0.0, 0.0),
				"cloud_cover": 1.0, "cloud_lit": Vector3(0.20, 0.30, 0.40), "cloud_mid": Vector3(0.12, 0.19, 0.27),
				"cloud_dark": Vector3(0.06, 0.10, 0.16), "cloud_rim": Vector3(0.10, 0.14, 0.18),
				"star_k": 0.0, "moon_k": 0.0, "trail_k": 0.0, "cosmos_k": 0.0, "mw_k": 0.0,
				"cumulus_k": 1.0, "cumulus_lit": Vector3(0.18, 0.26, 0.34), "cumulus_mid": Vector3(0.11, 0.17, 0.24), "cumulus_dark": Vector3(0.06, 0.10, 0.15)},
		"bldg": {"m_glass_flat": Vector4(0.16, 0.26, 0.36, 1.0),
				"m_lit_win": 0.32, "m_win_glow": 1.30, "m_win_b": Vector3(0.50, 0.80, 0.95),
				"m_grad_lo": Vector3(1.20, 1.10, 1.05), "m_grad_hi": Vector3(0.75, 0.88, 1.0), "m_grad_h": 38.0,
				"m_sign_glow": 0.95, "shop_glow": 1.30, "ceil_glow": 1.50},
		"board": {"screen_glow": 1.05, "board_glow": 0.45, "night_k": 0.8}, "night": 1.0, "glint": 0.25, "rain": 1.0,
		"sakura": 0.5, "petals": 30, "petal_col": Color(0.60, 0.55, 0.80), "flare": Color(0.7, 0.8, 1.0, 0.0),
	},
	# 受光色的蓝要比暗部的蓝高一截：主光 = 受光 − 暗部，蓝减成 0 的话网页档（主光在屏幕色里叠）受光面发黄绿；只有黄昏故意要那么暖
	# ---- 下面三套是时辰之间的过渡色（12-16）：单看也成立，主要是让相邻两套混到一半时不发灰 ----
	"dawn": {
		"sun": Vector3(0.94, 0.25, -0.24),
		"cel": {"shadow": Color(0.54, 0.56, 0.80), "lit": Color(1.09, 0.95, 0.90), "haze": Color(0.97, 0.82, 0.82), "haze_k": 0.50,
				"glow": 0.36, "sat": 1.06, "con": 1.02, "bri": 1.0, "glow_th": 1.02, "fog_begin": 120.0, "fog_end": 2200.0, "fog_curve": 0.9,
				"sun_scatter": 0.20, "expo": 1.12, "gl_trim": 1.4},
		"sky": {"mood_k": 1.0, "zenith": Vector3(0.26, 0.45, 0.86), "horizon": Vector3(0.80, 0.78, 0.92), "horizon_sun": Vector3(1.0, 0.84, 0.64),
				"haze": Vector3(0.90, 0.80, 0.88), "haze_sun": Vector3(1.0, 0.88, 0.72), "ground_c": Vector3(0.70, 0.68, 0.80),
				"band": Vector3(0.88, 0.70, 0.84), "band_sun": Vector3(1.0, 0.72, 0.66), "band_h": 0.14, "band_w": 0.13, "band_k": 0.45,
				"grad_pow": 0.60, "sun_col": Vector3(1.0, 0.90, 0.72), "sun_energy": 3.0, "sun_size": 0.99920,
				"halo_col": Vector3(0.42, 0.28, 0.16), "halo_pow": 55.0, "wide_col": Vector3(0.22, 0.12, 0.05), "wide_pow": 5.0,
				"cloud_cover": 0.62, "cloud_lit": Vector3(1.0, 0.92, 0.86), "cloud_mid": Vector3(0.96, 0.80, 0.84),
				"cloud_dark": Vector3(0.68, 0.66, 0.86), "cloud_rim": Vector3(0.30, 0.20, 0.10),
				"star_k": 0.0, "moon_k": 0.25, "moon_dir": Vector3(-0.54, 0.72, 0.50), "moon_col": Vector3(1.0, 0.98, 0.96),
				"trail_k": 0.0, "trail_col": Vector3(1.0, 0.92, 0.85),
				"cumulus_k": 1.0, "cumulus_lit": Vector3(1.0, 0.92, 0.86), "cumulus_mid": Vector3(0.94, 0.79, 0.86), "cumulus_dark": Vector3(0.70, 0.68, 0.88)},
		"bldg": {"m_glass_flat": Vector4(0.66, 0.72, 0.90, 1.0), "m_lit_win": 0.12, "m_win_glow": 0.80, "m_win_b": Vector3(0.74, 0.86, 0.98),
				"m_grad_lo": Vector3(0.92, 0.92, 1.0), "m_grad_hi": Vector3(1.07, 1.01, 0.96), "m_grad_h": 90.0,
				"m_sign_glow": 0.55, "shop_glow": 1.15, "ceil_glow": 1.2},
		"board": {"screen_glow": 1.15, "board_glow": 0.36}, "night": 0.3,
		"sakura": 0.5, "petals": 70, "petal_col": Color(1.0, 0.82, 0.88), "flare": Color(1.0, 0.82, 0.62, 0.30),
	},
	"gold": {
		"sun": Vector3(-0.86, 0.40, 0.02),
		"cel": {"shadow": Color(0.57, 0.60, 0.82), "lit": Color(1.12, 1.0, 0.91), "haze": Color(0.90, 0.84, 0.82), "haze_k": 0.48,
				"glow": 0.36, "sat": 1.08, "con": 1.02, "bri": 1.0, "glow_th": 1.03, "fog_begin": 180.0, "fog_end": 2500.0, "fog_curve": 0.88,
				"sun_scatter": 0.18, "expo": 1.08, "gl_trim": 1.4},
		"sky": {"mood_k": 1.0, "zenith": Vector3(0.14, 0.38, 0.82), "horizon": Vector3(0.74, 0.80, 0.93), "horizon_sun": Vector3(1.0, 0.90, 0.66),
				"haze": Vector3(0.86, 0.84, 0.90), "haze_sun": Vector3(1.0, 0.92, 0.74), "ground_c": Vector3(0.68, 0.74, 0.84),
				"band": Vector3(0.82, 0.76, 0.88), "band_sun": Vector3(1.0, 0.80, 0.62), "band_h": 0.15, "band_w": 0.14, "band_k": 0.25,
				"grad_pow": 0.60, "sun_col": Vector3(1.0, 0.93, 0.74), "sun_energy": 6.0, "sun_size": 0.99945,
				"halo_col": Vector3(0.40, 0.30, 0.16), "halo_pow": 52.0, "wide_col": Vector3(0.16, 0.11, 0.05), "wide_pow": 5.5,
				"cloud_cover": 0.68, "cloud_lit": Vector3(1.0, 0.96, 0.86), "cloud_mid": Vector3(0.94, 0.84, 0.84),
				"cloud_dark": Vector3(0.66, 0.66, 0.84), "cloud_rim": Vector3(0.24, 0.18, 0.08),
				"trail_k": 0.85, "trail_col": Vector3(1.0, 0.95, 0.84),
				"cumulus_k": 1.0, "cumulus_lit": Vector3(1.0, 0.95, 0.85), "cumulus_mid": Vector3(0.95, 0.84, 0.83), "cumulus_dark": Vector3(0.70, 0.69, 0.87)},
		"bldg": {"m_glass_flat": Vector4(0.64, 0.75, 0.90, 1.0), "m_grad_lo": Vector3(0.93, 0.93, 1.0), "m_grad_hi": Vector3(1.07, 1.02, 0.96), "m_grad_h": 90.0,
				"m_sign_glow": 0.42, "shop_glow": 1.05, "ceil_glow": 1.15},
		"board": {"screen_glow": 1.08, "board_glow": 0.34}, "night": 0.1,
		"sakura": 0.5, "petals": 70, "petal_col": Color(1.0, 0.83, 0.87), "flare": Color(1.0, 0.86, 0.62, 0.34),
	},
	"blue": {
		"sun": Vector3(-0.94, 0.25, -0.24),
		"cel": {"shadow": Color(0.25, 0.28, 0.56), "lit": Color(0.40, 0.43, 0.74), "haze": Color(0.27, 0.27, 0.56), "haze_k": 0.50,
				"glow": 0.52, "sat": 1.09, "con": 1.04, "bri": 1.0, "glow_th": 0.97, "fog_begin": 70.0, "fog_end": 1500.0, "fog_curve": 0.9,
				"sun_scatter": 0.10, "expo": 1.17, "gl_trim": 1.9},
		"sky": {"mood_k": 1.0, "zenith": Vector3(0.05, 0.09, 0.34), "horizon": Vector3(0.22, 0.26, 0.60), "horizon_sun": Vector3(0.50, 0.38, 0.58),
				"haze": Vector3(0.30, 0.30, 0.62), "haze_sun": Vector3(0.84, 0.52, 0.44), "ground_c": Vector3(0.22, 0.22, 0.44),
				"band": Vector3(0.19, 0.20, 0.56), "band_sun": Vector3(0.28, 0.24, 0.58), "band_h": 0.20, "band_w": 0.17, "band_k": 0.65,
				"grad_pow": 0.52, "sun_col": Vector3(1.0, 0.70, 0.50), "sun_energy": 0.6, "sun_size": 0.99900,
				"halo_col": Vector3(0.26, 0.14, 0.08), "halo_pow": 40.0, "moon_halo": Vector3(0.05, 0.06, 0.12), "wide_col": Vector3(0.05, 0.03, 0.03), "wide_pow": 5.0,
				"cloud_cover": 0.60, "cloud_lit": Vector3(0.44, 0.36, 0.64), "cloud_mid": Vector3(0.25, 0.24, 0.54),
				"cloud_dark": Vector3(0.14, 0.15, 0.40), "cloud_rim": Vector3(0.34, 0.18, 0.12),
				"star_k": 0.45, "moon_k": 1.0, "moon_dir": Vector3(0.52, 0.72, 0.50), "moon_col": Vector3(1.0, 0.97, 0.93),
				"trail_k": 0.0, "trail_col": Vector3(1.0, 0.70, 0.60),
				"cumulus_k": 1.0, "cumulus_lit": Vector3(0.36, 0.32, 0.60), "cumulus_mid": Vector3(0.22, 0.23, 0.52), "cumulus_dark": Vector3(0.14, 0.15, 0.40)},
		"bldg": {"m_glass_flat": Vector4(0.30, 0.33, 0.58, 1.0), "m_lit_win": 0.30, "m_win_glow": 1.05, "m_win_b": Vector3(0.60, 0.78, 0.96),
				"m_grad_lo": Vector3(1.16, 1.00, 1.0), "m_grad_hi": Vector3(0.92, 0.92, 1.02), "m_grad_h": 56.0,
				"m_sign_glow": 0.70, "shop_glow": 1.1, "ceil_glow": 1.35},
		"board": {"screen_glow": 0.95, "board_glow": 0.34, "night_k": 0.90}, "night": 0.9, "glint": 0.5,
		"sakura": 0.5, "petals": 80, "petal_col": Color(0.78, 0.64, 0.86), "flare": Color(1.0, 0.70, 0.50, 0.20),
	},
}

const TREE_SHADER := """
shader_type spatial;
// 行道树（city_props 的 PROP_SHADER 同款光照）+ 一部分树的树冠换成樱花粉（按树的位置取随机数，12-14 氛围实验）
#define CEL_SOFT 0.22
#include "res://shaders/city/hb_cap.gdshaderinc"
#include "res://shaders/cel/cel_light.gdshaderinc"
uniform bool srgb_in = true;
uniform float sakura = 0.5;
uniform vec3 pink_lo = vec3(0.90, 0.48, 0.66);
uniform vec3 pink_hi = vec3(1.0, 0.80, 0.88);
varying flat float v_h;
uniform float lod_far = 0.0;      // 手机档远树逐棵缩没，同 city_props 的 PROP_SHADER（PF-52c）
uniform float lod_fade = 1.0;
void vertex() {
	if (lod_far > 0.0) {
		float dist = distance(MODEL_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz);
		VERTEX *= clamp((lod_far - dist) / max(lod_fade, 0.001), 0.0, 1.0);
	}
	vec2 o = floor(MODEL_MATRIX[3].xz * 0.5);
	v_h = fract(sin(dot(o, vec2(12.9898, 78.233))) * 43758.5453);
}
void fragment() {
	vec3 c = COLOR.rgb;
	float leaf = step(c.r + 0.05, c.g);
	if (v_h < sakura) {
		c = mix(c, mix(pink_lo, pink_hi, smoothstep(0.46, 0.68, c.g)), leaf);
	} else {
		c = mix(c, min(c * vec3(1.02, 1.10, 0.94), vec3(0.86)), leaf);      // SCN-12：鲜绿，不再压成青灰
	}
	c = srgb_in ? pow(c, vec3(2.2)) : c;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	HB_CAP
}
"""

const PETAL_MAX := 120
const METEOR_MAX := 10
## 飘的花瓣：每片在镜头周围一个 BOX 米的盒子里循环（位置 = 随机起点 + 风 × 时间，再按盒子取模折回镜头身边），
## 朝着镜头的小面片、边转边翻（横向按余弦压扁 = 翻面），硬边不半透；快到盒子边上时缩没，不会凭空冒出来
const PETAL_SHADER := """
shader_type spatial;
// 走半透明那一趟、不写深度：三渲二的描边是按深度描的，写了深度每片花瓣都会被描一圈墨线（小小一片整个变黑）
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;
uniform sampler2D tex : filter_linear_mipmap;
uniform vec3 col = vec3(1.0, 0.8, 0.85);
uniform vec3 box = vec3(22.0, 11.0, 22.0);
uniform vec3 wind = vec3(1.5, -0.85, 0.7);
uniform float size = 0.24;
varying float v_shade;
float ph(float n) { return fract(sin(n * 91.3458) * 47453.5453); }
void vertex() {
	float id = float(INSTANCE_ID);
	vec3 rnd = vec3(ph(id + 0.13), ph(id + 7.31), ph(id + 13.7));
	float t = TIME;
	vec3 p = rnd * box + wind * t * mix(0.7, 1.3, ph(id + 3.3));
	// 左右晃着往下飘
	p.x += sin(t * mix(0.6, 1.4, rnd.y) + id) * 0.9;
	p.z += cos(t * mix(0.5, 1.2, rnd.x) + id * 1.7) * 0.9;
	vec3 cam = INV_VIEW_MATRIX[3].xyz + vec3(0.0, 2.0, 0.0);
	vec3 rel = mod(p - cam, box) - box * 0.5;
	vec3 e = abs(rel) / (box * 0.5);
	float edge = 1.0 - smoothstep(0.82, 1.0, max(e.x, max(e.y, e.z)));
	// 太贴脸的不画（会糊一大块在镜头上）
	edge *= smoothstep(2.7, 5.0, length(rel + vec3(0.0, 2.0, 0.0)));
	float ang = t * mix(1.2, 3.2, ph(id + 5.5)) * (ph(id + 9.9) > 0.5 ? 1.0 : -1.0) + id;
	float flip = cos(t * mix(1.5, 3.5, ph(id + 21.0)) + id * 3.1);
	vec2 q = VERTEX.xy * vec2(1.0, 0.72);
	q.x *= mix(0.25, 1.0, abs(flip));
	q = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * q;
	float sz = size * mix(0.58, 1.08, ph(id + 17.0)) * edge;
	vec3 wp = cam + rel + (INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y) * sz;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	v_shade = flip > 0.0 ? 1.0 : 0.82;
}
void fragment() {
	vec4 t4 = texture(tex, UV);
	float aa = fwidth(t4.a) * 0.7 + 0.001;
	ALBEDO = col * v_shade * mix(0.86, 1.0, step(0.47, UV.y));
	ALPHA = smoothstep(0.5 - aa, 0.5 + aa, t4.a);
}
"""

## 流星：一条细长的四边形，加色、不写深度、不吃雾。位置 / 走向由脚本在发的那一刻定死（见 _spawn_meteor），这里只按时间推。
## 实例变换里塞的不是真的变换：origin = 起点方向（离镜头 1 的球面上），basis.x = 走向 × 角速度；custom = (发的时刻, 活多久, 尾巴多长, 多宽)
const METEOR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never, fog_disabled;
uniform float now = 0.0;
uniform float dist = 2000.0;
uniform vec3 col_head = vec3(1.0, 0.97, 0.9);
uniform vec3 col_tail = vec3(0.4, 0.65, 1.0);
uniform float gain = 2.0;
varying float v_a;
void vertex() {
	vec3 s0 = MODEL_MATRIX[3].xyz;
	vec3 vel = MODEL_MATRIX[0].xyz;
	float t = now - INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.01);
	float k = clamp(t / life, 0.0, 1.0);
	v_a = (t < 0.0 || t > life) ? 0.0 : smoothstep(0.0, 0.10, k) * (1.0 - smoothstep(0.55, 1.0, k));
	vec3 dirn = normalize(vel);
	vec3 head = s0 + vel * t;
	float u = VERTEX.x + 0.5;                       // 0 = 尾，1 = 头
	float len = INSTANCE_CUSTOM.z * smoothstep(0.0, 0.30, k);
	vec3 pv = mat3(VIEW_MATRIX) * (head - dirn * len * (1.0 - u));
	vec3 dv = mat3(VIEW_MATRIX) * dirn;
	vec3 side = normalize(cross(dv, pv) + vec3(1e-6));
	pv += side * VERTEX.y * INSTANCE_CUSTOM.w * step(0.001, v_a);
	VERTEX = pv * dist;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}
void fragment() {
	float u = UV.x;
	float v = abs(UV.y - 0.5) * 2.0;
	// 尾巴细、头粗；中间一道实的芯 + 外面一点淡的边
	float w = mix(0.10, 1.0, u * u);
	float core = 1.0 - smoothstep(w * 0.20, w * 0.42, v);
	float soft = (1.0 - smoothstep(0.0, w, v));
	float cap = 1.0 - smoothstep(0.985, 1.0, u);
	float along = pow(u, 1.7);
	float a = (core * 0.85 + soft * soft * 0.35) * along * cap * v_a;
	// 尾巴从青蓝往紫偏一点，头是白的
	vec3 c = mix(col_tail * vec3(1.15, 0.80, 1.10), col_tail, smoothstep(0.0, 0.5, u));
	c = mix(c, col_head, smoothstep(0.55, 0.97, u));
	ALBEDO = c * gain;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

## 12-15 试过给主角脚下加一块贴地的硬边圆影（负责人先说「脚底也没有阴影，像是浮空走路」），他看了说「有个硬边圆形这个很丑，不要」→ 删了。
## 现在靠夜里把月亮抬高（约 53°），人自己的投影落在脚边就看得到；脚下别再加圆影 / 假影子。

# ---------- 统一时间（12-16）----------

## 负责人 12-16：「优化一下涉谷关卡的整个光照，时间要统一，时间过渡要自然一点，现在是去了不同的地方光照时间都不一样」
## → 整张涩谷只有一个时辰：按公共时钟（world_clock.gd）走，和人在哪个分区无关，同房的人看到的也一样；
##   太阳真的从东边升、西边落，落下去以后月亮接班；颜色在 KEYS 里相邻两套之间连续混，没有一步跳过去的地方。
## 天光只有这一个脚本写：异象口袋（ce_mood.gd）和 Boss 战压暗（cb_director.gd）只把「染什么色、染多少」交进来，
## 在当前时辰的底色上染，不再各记各的底、各写各的天。
const WorldClock := preload("res://scripts/world/world_clock.gd")
const DAY_SEC := 1440.0         # 一天 = 24 分钟（1 分钟 = 1 小时）
const COLOR_STEP := 0.5         # 颜色多久写一次（秒）；白天 / 深夜的平台期不写
const BLDG_STEP := 2.0          # 楼的窗灯 / 招牌多久写一次
## 钟点 → 哪套预设；DAY = 接了海岸用 sea、没接用 day。两个相邻的相同 = 平台期
const KEYS := [[0.0, "night"], [3.7, "night"], [5.1, "dawn"], [7.0, "DAY"], [15.4, "DAY"], [17.3, "gold"], [18.7, "dusk"], [19.7, "blue"], [20.8, "night"], [24.0, "night"]]
const SUNRISE := 4.9
const SUNSET := 19.3
const MIN_SUN_Y := 0.25         # 主光最低压到约 14°：再低影子拉得没边。天上画的太阳照样落到地平线下
const BLDG_KEYS: Array[String] = ["m_glass_flat", "m_lit_win", "m_win_a", "m_win_b", "m_win_glow", "m_grad_lo", "m_grad_hi", "m_grad_h", "m_sign_glow", "shop_glow", "ceil_glow"]
const BOARD_KEYS: Array[String] = ["screen_glow", "board_glow", "night_k"]
## 异象口袋：整片落在一个色相里，但亮度、太阳、云都还是当前时辰的
const POCKET_HUE := {"red": Vector3(1.55, 0.62, 0.66), "blue": Vector3(0.55, 1.0, 1.75)}
const POCKET_SKY: Array[String] = ["zenith", "horizon", "horizon_sun", "haze", "haze_sun", "ground_c", "band", "band_sun", "cloud_lit", "cloud_mid", "cloud_dark", "cumulus_lit", "cumulus_mid", "cumulus_dark"]

var level: Node3D
var mood := ""                  # cycle = 按时间走；其余 = 钉死在哪套预设
var hour := 12.0
var sky_sun := Vector3.UP       # 天上画的太阳在哪（可以在地平线下）；镜头光晕跟它
var light_k := 1.0              # 主光现在给几成（日落后、月亮接班前是 0）
var _full := {}                 # 预设名 → 补齐了缺省值的整套参数
var _day_nm := "day"
var _pin := -1.0                # `--city-hour=钟点`：钉死
var _day_sec := DAY_SEC         # `--city-day=秒`：一天多长（看过渡用）
var _base_cel := {}
var _base_sun := Transform3D.IDENTITY
var _sig := ""
var _bsig := ""
var _tc := 0.0
var _tb := 0.0
var _ts := 0.0
var _pocket := {}               # red / blue → 0~1
var _boss_sky := {}
var _boss_cel := {}
var _boss_k := 0.0
var _tree_mat: ShaderMaterial
var _tree_old: Material
var _tree_near_old: Material
var _tree_far_mat: ShaderMaterial
var _petals: MultiMeshInstance3D
var _petal_mat: ShaderMaterial
var _compat := false


# 房间按模块准入，接管环境时各个已选模块都已建好。保留上一次楼体参数供延迟建 DK。
var _room_views := false
var _room_bldg := {}

# PF-182：昼夜过渡时每半秒重写一整套颜色，手机上会顿一下。手机档拆成几步，每帧做一步，做完才算下一轮。
# 换模式、场景刚建好（deep）和桌面档仍在当帧写完。
var _slice := false
var _jobs: Array[Callable] = []
var _rush := false                 # Boss 压天色、口袋染色正在变：一两秒就变完，不等分帧，照原来的节奏整套写
# DK 自己建的材质（破坏区域、正在塌的楼）随打随增，每轮现找。给过整套的记在 _dk_known，之后只写变了的几项，没见过的给整套。
const DK_STEP_US := 400
var _dk_known := {}
var _dk_seen := {}
var _dk_sent := {}                 # 目前为止给出去的整套参数
var _dk_diff := {}
var _dk_nodes: Array[Node] = []
var _dk_at := 0


func setup(lv: Node3D, room_views := false) -> void:
	_room_views = room_views
	level = lv
	_compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_slice = bool(lv.get("mobile")) and not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
	_base_cel = (lv.get("cel") as Dictionary).duplicate(true)
	_base_sun = (lv.get("sun") as DirectionalLight3D).transform
	_day_nm = "sea" if lv.get("coast") != null else "day"
	_resolve()
	var want := "cycle"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--city-mood="):
			want = a.get_slice("=", 1)
		elif a.begins_with("--city-hour="):
			_pin = fposmod(a.get_slice("=", 1).to_float(), 24.0)
		elif a.begins_with("--city-day="):
			_day_sec = maxf(a.get_slice("=", 1).to_float(), 5.0)
		elif a.begins_with("--city-meteor="):
			_m_mul = a.get_slice("=", 1).to_float()
	_meteor_build()
	apply(want)
	if OS.get_cmdline_user_args().has("--tod-gm") and level.get_parent().has_node("GameDebugEntry"):
		level.get_parent().get_node("GameDebugEntry").call_deferred("open_page", "时段")


## 各套预设写的参数不一样多：没写的补成着色器默认，任意两套之间才能逐项混
func _resolve() -> void:
	var sm := _sky_mat()
	var content := level.get_node_or_null("/root/Content")
	if content != null and content.call("is_ready", "map_shibuya"):
		var bank := CityArt.fetch(content, "textures/hb_air.png", "Texture2D") as Texture2D
		_hb_clouds = bank != null
		if _hb_clouds:
			sm.set_shader_parameter("hb_air", bank)
			sm.set_shader_parameter("hb_banks", 1.0)
			if bool(level.get("mobile")):
				sm.shader = CityLite.sky(sm.shader)
			var hills := CityArt.fetch(content, "textures/hb_ridge.png", "Texture2D") as Texture2D
			if hills != null:
				sm.set_shader_parameter("hb_ridge", hills)
				sm.set_shader_parameter("hb_hills", 1.0)
	var mb := _world_mat("mat_bldg")
	var props: Variant = (level.get("world") as Object).get("props") if level.get("world") != null else null
	var board: ShaderMaterial = (props as Object).get("board_mat") as ShaderMaterial if props != null else null
	var sky0 := {}
	for P: Dictionary in PRESETS.values():
		for k: String in P["sky"]:
			if not sky0.has(k):
				var v: Variant = _default(sm, k)
				sky0[k] = v if v != null else P["sky"][k] * 0.0      # 无头跑（自检）时引擎不给着色器默认值
	var bl0 := {}
	for k: String in BLDG_KEYS:
		bl0[k] = _default(mb, k)
	var bd0 := {}
	for k: String in BOARD_KEYS:
		bd0[k] = _default(board, k)
	var lite: bool = level.get("mobile")
	for nm: String in PRESETS.keys() + ["old"]:
		var P: Dictionary = PRESETS.get(nm, {})
		var cel := _base_cel.duplicate()
		cel.merge(P.get("cel", {}), true)
		var sky := sky0.duplicate()
		sky.merge(P.get("sky", {}), true)
		if lite and float(sky["cosmos_k"]) > 0.0:
			# 手机档：银河 / 四层星 / 星系是逐像素现算的，不开；换成便宜的那一层疏星
			sky["star_k"] = 0.85
			sky["cosmos_k"] = 0.0
		var bl := bl0.duplicate()
		bl.merge(P.get("bldg", {}), true)
		var bd := bd0.duplicate()
		bd.merge(P.get("board", {}), true)
		_full[nm] = {"cel": cel, "sky": sky, "bldg": bl, "board": bd, "sea": _sea_of(P, cel, sky), "night": float(P.get("night", 0.0)), "rain": float(P.get("rain", 0.0)),
				"meteor": float(P.get("meteor", 0.0)), "petal_col": P.get("petal_col", Color(1, 0.8, 0.85)), "flare": P.get("flare", Color(1, 1, 1, 1))}


static func _default(m: ShaderMaterial, k: String) -> Variant:
	return RenderingServer.shader_get_parameter_default(m.shader.get_rid(), k) if m != null else null


## 海的颜色：没单独写的预设，按它的受光色和天色推一套
static func _sea_of(P: Dictionary, cel: Dictionary, sky: Dictionary) -> Dictionary:
	var fl: Color = P.get("flare", Color(1.0, 0.97, 0.88, 0.35))
	var glint := Vector3(fl.r, fl.g, fl.b) * float(P.get("glint", 1.0))
	var m: Dictionary = (P.get("sea", {}) as Dictionary).duplicate()
	if m.is_empty():
		var lit: Color = cel["lit"]
		var k := Vector3(lit.r, lit.g, lit.b)
		var hz: Vector3 = sky["haze"]
		m = {"c_shal": Vector3(0.62, 0.92, 0.88) * k, "c_mid": Vector3(0.20, 0.72, 0.82) * k, "c_deep": Vector3(0.10, 0.46, 0.76) * k,
				"c_far": (Vector3(0.26, 0.58, 0.88) * k).lerp(hz, 0.35), "c_foam": Vector3(0.98, 1.0, 1.0) * k, "haze": hz}
	# 漫射水色取决于天空和天光。浅滩在暮色中先收青，暗部保留一点蓝，
	# 不让浪沫、浅底比同位置的沙滩亮一个时段。
	var twilight := smoothstep(0.1, 1.0, float(P.get("night", 0.0)))
	if twilight > 0.0:
		var w := _v3(cel["haze"])
		var shore_color := Vector3(.075,.169,.257).lerp(w, .21)
		m["c_shal"] = (m["c_shal"] as Vector3).lerp(shore_color, twilight * .94)
		m["c_mid"] = (m["c_mid"] as Vector3).lerp(Vector3(.061,.121,.196).lerp(w, .12), twilight)
		m["c_deep"] = (m["c_deep"] as Vector3).lerp(Vector3(.043,.081,.151), twilight)
		m["c_foam"] = (m["c_foam"] as Vector3).lerp(Vector3(.413,.49,.64), twilight)
		m["c_far"] = (m["c_far"] as Vector3).lerp(w * .71, twilight)
		m["haze"] = (m["haze"] as Vector3).lerp(w, twilight * .85)
	m["sun_col"] = glint
	return m


## 换模式（开局 / 命令行）。cycle = 按时间走
func apply(nm: String) -> void:
	if nm != "cycle" and not _full.has(nm):
		push_warning("[city-mood] 没有这个氛围：%s" % nm)
		nm = "cycle"
	mood = nm
	if nm == "cycle":
		_place_sun()
	else:
		var P: Dictionary = PRESETS.get(nm, {})
		var sun: DirectionalLight3D = level.get("sun")
		if P.has("sun"):
			sun.transform = Transform3D(Basis.looking_at(-(P["sun"] as Vector3).normalized(), Vector3.UP), Vector3.ZERO)
		else:
			sun.transform = _base_sun
		sky_sun = sun.transform.basis.z.normalized()
		light_k = 1.0
		_sky_mat().set_shader_parameter("sky_sun", Vector3.ZERO)      # 0 = 跟主光
	# 飞机云：从午后太阳的右上方斜着往头顶拉的一道，位置定死，不跟着太阳转
	var sd := sun_path(16.5) if nm == "cycle" else sky_sun
	var a := (sd + Vector3(0.0, 0.55, 0.0) + sd.cross(Vector3.UP) * 0.5).normalized()
	var b := (sd * 0.3 + Vector3.UP - sd.cross(Vector3.UP) * 0.9).normalized()
	_sky_mat().set_shader_parameter("trail_n", a.cross(b).normalized())
	var P0: Dictionary = PRESETS.get(_day_nm if nm == "cycle" else nm, {})
	_trees(float(P0.get("sakura", 0.0)))
	_petal_set(int(P0.get("petals", 0)))
	refresh()
	print("[city-mood] 氛围 = %s%s" % [nm, "（%05.2f 点，一天 %.0f 秒）" % [hour, _day_sec] if nm == "cycle" else ""])


## 路灯照在地上的光：分区、海岸都建好了再收灯的位置（city_level 载入末尾调）
var _lamps: Node = null


func lamps_ready() -> void:
	if _lamps != null or level.get("world") == null:
		return
	# 进图开始时原树已按时辰染色，街景在后面才加载，给新树再同步一次。
	var preset: Dictionary = PRESETS.get(_day_nm if mood == "cycle" else mood, {})
	_trees(float(preset.get("sakura", 0.0)))
	var made: Variant = level.get("lamps_made")      # 手机联机房建场时分帧算好的
	_lamps = made if is_instance_valid(made) else (load("res://scripts/city/city_lamps.gd") as GDScript).new()
	_lamps.call("setup", level)
	level.add_child(_lamps)
	var late := CityLite.join_all(level as Node)
	if late > 0:
		print("[city] 复制出来的材质补登环境光：%d 份" % late)
	refresh()


## 场景里多了要跟着变的东西（分区 / 海岸建好了）：整套重写一遍
func refresh() -> void:
	_sig = ""
	_bsig = ""
	_write(true)


## 海岸建好以后（city_level 调）：给天空挂上积云图，把海的颜色对上
var _coast_view: Node = null
var _hb_clouds := false


func coast_ready(view: Node) -> void:
	_coast_view = view
	refresh()


## 异象口袋的染色（ce_mood.gd 调）：ws = {"red": 0~1, "blue": 0~1}
func set_pocket(ws: Dictionary) -> void:
	_pocket = ws.duplicate()
	_tc = 0.0
	_rush = true


## Boss 战压暗天色（cb_director.gd 调）：在当前时辰上往 sky / cel 这两张表混 k
func set_boss(sky: Dictionary, cel: Dictionary, k: float) -> void:
	_boss_sky = sky
	_boss_cel = cel
	_boss_k = k
	_tc = minf(_tc, 0.05)
	_rush = true


# ---------- 钟点、太阳、月亮 ----------

func _clock_hour() -> float:
	return _pin if _pin >= 0.0 else fposmod(WorldClock.now() / _day_sec, 1.0) * 24.0


## 太阳在天上的方向（指向太阳）：东边升、从南边过（正午约 63° 高）、落到西北；夜里在地平线下绕回东边，首尾相接
static func sun_path(h: float) -> Vector3:
	var th := 0.0
	if h >= SUNRISE and h <= SUNSET:
		th = PI * (h - SUNRISE) / (SUNSET - SUNRISE)
	else:
		th = PI + PI * fposmod(h - SUNSET, 24.0) / (24.0 - SUNSET + SUNRISE)
	return Vector3(cos(th), sin(th) * 0.86 + 0.04, sin(th) * 0.75 - 0.30).normalized()


## 月亮：傍晚在东南、半夜正南、天亮前西南，一直在 45~55° 高（人的影子落在脚边看得到）
static func moon_path(h: float) -> Vector3:
	var u := clampf((fposmod(h - 12.0, 24.0) - 6.0) / 12.0, 0.0, 1.0)
	return Vector3(cos(deg_to_rad(lerpf(40.0, 140.0, u))) * 0.7, 0.72, 0.5).normalized()


## 主光 = [方向, 给几成]。场景里只有一盏带影子的平行光，日月要轮着用它：太阳落山时影子先淡没（整条街只剩天光，正好是蓝调时刻），
## 这时才把灯转到月亮那边再淡进来 —— 看不到影子扫过半座城
static func key_light(h: float) -> Array:
	if h >= 4.5 and h < 19.35:
		var d := sun_path(h)
		d.y = maxf(d.y, MIN_SUN_Y)
		return [d.normalized(), smoothstep(4.55, 5.4, h) * (1.0 - smoothstep(18.55, 19.33, h))]
	var m := fposmod(h - 12.0, 24.0) + 12.0
	return [moon_path(h), smoothstep(19.4, 20.1, m) * (1.0 - smoothstep(27.6, 28.45, m))]


func _place_sun() -> void:
	hour = _clock_hour()
	sky_sun = sun_path(hour)
	var kl := key_light(hour)
	light_k = kl[1]
	(level.get("sun") as DirectionalLight3D).transform = Transform3D(Basis.looking_at(-(kl[0] as Vector3), Vector3.UP), Vector3.ZERO)
	var sm := _sky_mat()
	sm.set_shader_parameter("sky_sun", sky_sun)
	sm.set_shader_parameter("moon_dir", moon_path(hour))


## 这个钟点夹在哪两套之间：[前一套, 后一套, 混多少]
func _span(h: float) -> Array:
	for i in KEYS.size() - 1:
		if h < float(KEYS[i + 1][0]):
			var a: String = KEYS[i][1]
			var b: String = KEYS[i + 1][1]
			a = _day_nm if a == "DAY" else (_night_nm() if a == "night" else a)
			b = _day_nm if b == "DAY" else (_night_nm() if b == "night" else b)
			var k := (h - float(KEYS[i][0])) / (float(KEYS[i + 1][0]) - float(KEYS[i][0]))
			return [a, b, 0.0 if a == b else k]
	return [_night_nm(), _night_nm(), 0.0]


## CU-01：今晚是星河夜还是雨夜。`--city-rain=alt`（默认）隔天轮换（按中午换日，一整夜不会半路变）、`on` 天天下、`off` 不下；
## 关了全城升级（`--city-up=off`）就没有雨
func _night_nm() -> String:
	var cu: Variant = level.get("up")
	if cu == null or not _full.has("rain"):
		return "night"
	var rm := "alt"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--city-rain="):
			rm = a.get_slice("=", 1)
	if rm == "on":
		return "rain"
	if rm == "off" or _pin >= 0.0:      # 钉了钟点（截图 / 自检）：同样的参数出同样的画面，要雨夜就显式 --city-rain=on
		return "night"
	return "rain" if posmod(int(floor(WorldClock.now() / _day_sec - 0.5)), 2) == 1 else "night"


func _process(dt: float) -> void:
	if level == null or _full.is_empty():
		return
	if mood == "cycle":
		_ts -= dt
		if _ts <= 0.0:
			_ts = 0.5 if bool(level.get("mobile")) else 0.2
			_place_sun()
	_tb -= dt
	_tc -= dt
	if not _jobs.is_empty() and not (_rush and _tc <= 0.0):
		_next_job()
	elif _tc <= 0.0:
		_finish_jobs()
		_rush = false
		_tc = COLOR_STEP
		_write(false)
	_tick_meteors(dt)


func _next_job() -> void:
	var job: Callable = _jobs.pop_front()
	job.call()


func _finish_jobs() -> void:
	while not _jobs.is_empty():
		_next_job()


func _run(jobs: Array[Callable], deep: bool) -> void:
	if _slice and not deep:
		_jobs.append_array(jobs)
		return
	for job: Callable in jobs:
		job.call()


# ---------- 往外写 ----------

func _sky_mat() -> ShaderMaterial:
	return (level.get("env") as Environment).sky.sky_material as ShaderMaterial


func _world_mat(nm: String) -> ShaderMaterial:
	var world: Node = level.get("world")
	return world.get(nm) as ShaderMaterial if world != null else null


static func _mix(a: Variant, b: Variant, k: float) -> Variant:
	if a == null or b == null:
		return b if a == null else a
	if a is float or a is int:
		return lerpf(float(a), float(b), k)
	return lerp(a, b, k)


static func _mix_all(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var o := {}
	for q: String in a:
		o[q] = _mix(a[q], b.get(q), k)
	return o


static func _v3(c: Variant) -> Vector3:
	return Vector3((c as Color).r, (c as Color).g, (c as Color).b) if c is Color else c as Vector3


static func _tinted(c: Vector3, hue: Vector3, k: float) -> Vector3:
	return c.lerp(hue * c.dot(Vector3(0.2126, 0.7152, 0.0722)), k)


## 算出这一刻的整套颜色写下去。没变（平台期、没有口袋 / Boss 在染）就直接返回
func _write(deep: bool) -> void:
	var sp: Array = _span(hour) if mood == "cycle" else [mood, mood, 0.0]
	var sig := "%s|%s|%.4f|%.3f|%s|%.3f" % [sp[0], sp[1], sp[2], light_k, str(_pocket), _boss_k]
	if sig == _sig:
		return
	_sig = sig
	if deep:
		_jobs.clear()      # 下面整套重写，上一轮没做完的不用再做
	var A: Dictionary = _full[sp[0]]
	var B: Dictionary = _full[sp[1]]
	var k: float = sp[2]
	# 环境光 / 主光 / 雾：换 city_level.cel 这张表，它自己 0.2 秒内会重配（_cel_env）
	var cel := _mix_all(A["cel"], B["cel"], k)
	cel["lit"] = (cel["shadow"] as Color).lerp(cel["lit"], light_k)
	var sky := _mix_all(A["sky"], B["sky"], k)
	if _hb_clouds:
		var sunny := lerpf(1.0 if sp[0] in ["sea","day"] else 0.0, 1.0 if sp[1] in ["sea","day"] else 0.0, k)
		sky["hb_clear"] = sunny * (1.0 - _boss_k) * light_k
	for hue: String in _pocket:
		var w := float(_pocket[hue])
		for q: String in POCKET_SKY:
			if sky.has(q):
				sky[q] = _tinted(_v3(sky[q]), POCKET_HUE[hue], w * 0.8)
		for q: String in ["shadow", "lit", "haze"]:
			var t := _tinted(_v3(cel[q]), POCKET_HUE[hue], w * (0.8 if q == "haze" else 0.5))
			cel[q] = Color(t.x, t.y, t.z)
	if _boss_k > 0.0:
		for q: String in _boss_sky:
			if sky.has(q):
				sky[q] = _v3(sky[q]).lerp(_v3(_boss_sky[q]), _boss_k)
		for q: String in ["lit", "mid", "dark"]:      # 海岸的积云和高空的云一起压暗
			if _boss_sky.has("cloud_" + q):
				sky["cumulus_" + q] = _v3(sky["cumulus_" + q]).lerp(_v3(_boss_sky["cloud_" + q]), _boss_k)
		for q: String in _boss_cel:
			# Boss 那套是按白天配的：只压暗、不提亮，深夜开打时街面才不会反而亮成白天
			var bc: Color = _boss_cel[q]
			var m := minf(1.0, (cel[q] as Color).get_luminance() * 1.1 / maxf(bc.get_luminance(), 0.01))
			cel[q] = (cel[q] as Color).lerp(Color(bc.r * m, bc.g * m, bc.b * m), _boss_k)
	var lc: Dictionary = level.get("cel")
	lc.clear()
	lc.merge(cel)
	# 房间基线先清空世界时间，首条名册可能在遮幕中才校到白天。此时导航暂停，
	# 关卡的十帧刷新不会执行，须让当前试画先拿到时钟对应的散射程序，避免揭幕后集中编译。
	if _room_views and not level.is_processing():
		var room_env := level.get("env") as Environment
		if room_env != null:
			# 夜里预设是 0，网页上不能真给 0，见 ac_daynight.gd
			var scatter := float(cel.get("sun_scatter", 0.0))
			room_env.fog_sun_scatter = maxf(.001, scatter) if OS.has_feature("web") else scatter
	var sm := _sky_mat()
	for q: String in sky:
		if q == "moon_dir" and mood == "cycle":
			continue
		sm.set_shader_parameter(q, sky[q])
	var fl: Variant = level.get("_flare")
	if fl is CanvasItem:
		var fc: Color = _mix(A["flare"], B["flare"], k)
		fc.a *= light_k * (1.0 - _boss_k)
		(fl as CanvasItem).modulate = fc
	_petal_color(_mix(A["petal_col"], B["petal_col"], k))
	_meteor_set(lerpf(A["meteor"], B["meteor"], k) if mood != "cycle" or light_k > 0.5 else 0.0)
	var night := lerpf(A["night"], B["night"], k)
	var rk := lerpf(A["rain"], B["rain"], k)       # CU-01 雨多大
	var cu: Variant = level.get("up")
	if cu != null:
		(cu as Object).call("set_rain", rk)
	var jobs: Array[Callable] = []
	if _coast_view != null and is_instance_valid(_coast_view):
		var sea := _mix_all(A["sea"], B["sea"], k)
		sea["sun_col"] = (sea["sun_col"] as Vector3) * light_k
		jobs.append(func() -> void:
			if not is_instance_valid(_coast_view):
				return
			var seaside:=level.get("sun") as DirectionalLight3D
			_coast_view.call("apply_mood",sea,seaside.transform.basis.z.normalized(),seaside.directional_shadow_max_distance if seaside.shadow_enabled else 0.)
			_coast_view.call("set_night", night, cel["lit"], cel["shadow"], rk,hour)
			var land := _coast_view.get("mat_land") as ShaderMaterial
			if land != null:
				CityArea.put(land, "pave_dim", smoothstep(0.45, 1.0, night) * 0.24 + rk * 0.18)
			var lane := _coast_view.get("mat_road") as ShaderMaterial
			if lane != null:
				CityArea.put(lane, "pave_dim", smoothstep(0.45, 1.0, night) * 0.21 + rk * 0.02)
			# 手机档的远景网格：夜里往雾色收，别往天边那道亮紫收（不然远处的楼比近处还亮）
			var vista := _coast_view.get("mat_far") as ShaderMaterial
			if vista != null:
				vista.set_shader_parameter("haze", (sea["haze"] as Vector3).lerp(_v3(cel["haze"]), smoothstep(0.35, 1.0, night) * 0.85)))
		jobs.append(func() -> void:
			if level.get("machi_view") != null:
				(level.get("machi_view") as Object).call("set_night", night,Color.WHITE,Color.BLACK,rk)
			var sites: Variant = level.get("up")
			if sites != null:
				(sites as Object).call("set_night", night))      # CU-01 新场地（没开樱丘时自己的贴图材质）
		jobs.append(func() -> void:
			if level.get("life") != null:
				(level.get("life") as Object).call("set_night", night)
			if level.get("boulevard") != null:
				(level.get("boulevard") as Object).call("set_night", night))
		jobs.append(func() -> void:
			if level.get("harbor_view") != null:
				(level.get("harbor_view") as Object).call("set_night", night, rk, cel["haze"],hour,cel["lit"],cel["shadow"]))
	elif _room_views:
		# 独开街区、场地或行人也要入夜，不要求先挂海岸材质。
		for key: String in ["machi_view", "up", "life"]:
			jobs.append(func() -> void:
				var module := level.get(key) as Node
				if is_instance_valid(module) and module.is_inside_tree() and not module.is_queued_for_deletion():
					module.call("set_night", night))
	# 楼 / 广告屏 / 分区招牌：要挨个材质灌，放慢一点
	var bsig := "%s|%s|%.3f" % [sp[0], sp[1], k]
	if bsig == _bsig or (not deep and _tb > 0.0):
		if bsig != _bsig:
			_sig = ""      # 这次没轮到楼：下一轮接着写，别停在半路
		_run(jobs, deep)
		return
	_bsig = bsig
	_tb = BLDG_STEP
	var buildings:=_mix_all(A["bldg"], B["bldg"], k)
	jobs.append(func() -> void:
		var ext: Variant = level.get("ext")
		var kit: Variant = (ext as Object).get("kit") if ext != null and is_instance_valid(ext) else null
		if kit != null:
			(kit as Object).call("set_night", night))
	var mg := _world_mat("mat_ground")
	if mg != null:
		var lamp:=level.get("sun") as DirectionalLight3D
		if is_instance_valid(lamp):
			var solar:=lamp.global_basis.z.normalized()
			var radius:=lamp.directional_shadow_max_distance if lamp.shadow_enabled else 0.
			buildings["hb_beam"]=Vector4(solar.x,solar.y,solar.z,radius)
			buildings["hb_strength"]=.928*(1.-night)*(.997-.48*rk)*smoothstep(.02,.18,solar.y)
			mg.set_shader_parameter("hb_beam",buildings["hb_beam"])
			mg.set_shader_parameter("hb_strength",buildings["hb_strength"])
		mg.set_shader_parameter("hb_rain",rk)
		mg.set_shader_parameter("spill", smoothstep(0.45, 0.95, night) * 0.68)
		mg.set_shader_parameter("pave_dim", smoothstep(0.45, 1.0, night) * 0.21 + rk * 0.02)      # SCN-13：雨夜路面不再反光，少压一点，别黑成一片
	jobs.append(func() -> void:
		if _lamps != null:
			_lamps.call("set_night", night if mood != "old" else 0.0))
	var boards := _mix_all(A["board"], B["board"], k)
	jobs.append(func() -> void: _push_mats(buildings, boards, deep))
	_run(jobs, deep)


## 把这套参数灌给所有用到的材质：记着的几份（完整楼 / 体素 / DK 完整楼 / 广告屏）+ DK 以后新建区域要带的那张表 +
## DK 已经建出来的区域、坍塌体（各有自己的一份材质）。以后新建的不用管：要么是从这几份复制的、要么照那张表建。
## deep = 整个关卡走一遍（只在换模式 / 场景刚建好时）；平时随时间变只走 DK 那一支
func _push_mats(bp: Dictionary, bd: Dictionary, deep: bool) -> void:
	var world: Node = level.get("world")
	if world == null:
		return
	bp["m_fresh"] = 1.0 if level.get("coast") != null else 0.0      # CO-01 海边清爽配色
	var lf: Variant = level.get("life")
	if lf != null:
		bp.merge((lf as Object).get("front"), true)      # CL-01 店面 / 窗户贴图
	var cu: Variant = level.get("up")
	if cu != null:
		bp.merge((cu as Object).get("skin"), true)      # CU-01 高楼墙面贴图 / 受光分档
		bd.merge((cu as Object).get("screens"), true)   # CU-01 大屏轮播游戏画面
	var props: Variant = world.get("props")
	if props != null:
		_set_all((props as Object).get("board_mat") as ShaderMaterial, bd)
		var cap: RefCounted=(props as Object).get("shadow_cap")
		if cap and not cap.is_connected("mask_changed",_mask_changed):
			cap.connect("mask_changed",_mask_changed)
			var limits: Texture2D=cap.get("texture")
			bp["hb_limits"]=limits
			bp["hb_cuts"]=limits!=null
	_building_materials(world,bp,deep)


## 时间锁定或静止时也响应第一次破坏和重置。后续伤害原位更新同一张纹理。
func _mask_changed(limits:Texture2D) -> void:
	var world:Node=level.get("world")
	# 排着的那轮带的还是旧裁高图，先做完再换新的。
	_finish_jobs()
	if world:
		_building_materials(world,{"hb_limits":limits,"hb_cuts":limits!=null},false)
		_finish_jobs()
		var hero:Node=level.get("hero_view")
		if hero:
			hero.call("bind_cut_height",limits)


func _building_materials(world:Node,bp:Dictionary,deep:bool) -> void:
	for nm: String in ["mat_bldg", "_mat_intact", "_mat_far"]:
		_set_all(world.get(nm) as ShaderMaterial, bp)
	if _room_views:
		_room_bldg = bp
	var dk: Variant = level.get("dk")
	_sync_dk_params(dk, bp)
	if deep:
		_dk_known.clear()
		_dk_sent = bp.duplicate()
		_walk(level, bp)
	elif dk is Node and is_instance_valid(dk):
		_dk_push(dk, bp)


## DK 那一支：公用的几份和建新材质的表上面刚写过，这之后新建的已经是新颜色，所以先列名单、分几帧写也不会漏。
func _dk_push(dk: Node, bp: Dictionary) -> void:
	_dk_diff = {}
	for k: String in bp:
		if not _dk_sent.has(k) or not is_same(_dk_sent[k], bp[k]):
			_dk_diff[k] = bp[k]
	_dk_sent.merge(bp, true)
	_dk_nodes = dk.find_children("*", "GeometryInstance3D", true, false)
	_dk_seen = {}
	_dk_at = 0
	if _slice:
		_jobs.push_front(_dk_step)
	else:
		_dk_step()


func _dk_step() -> void:
	var end := Time.get_ticks_usec() + DK_STEP_US
	while _dk_at < _dk_nodes.size():
		var n: Variant = _dk_nodes[_dk_at]
		_dk_at += 1
		if not is_instance_valid(n):
			continue
		var m := (n as GeometryInstance3D).material_override as ShaderMaterial
		if m == null or m.shader == null:
			continue
		var id := m.get_instance_id()
		if _dk_seen.has(id):
			continue
		if _dk_known.has(id):
			_set_all(m, _dk_diff)
		elif BLDG_SHADERS.has(CityLite.file_of(m.shader)):
			_set_all(m, _dk_sent)
		else:
			continue
		_dk_seen[id] = true
		if _slice and Time.get_ticks_usec() >= end:
			break
	if _dk_at < _dk_nodes.size():
		_jobs.push_front(_dk_step)
		return
	_dk_known = _dk_seen
	_dk_seen = {}
	_dk_nodes = []


# 首击或重连只更新新实例的着色器参数，避免为一个新节点重新递归扫描整座城。
func room_dk_ready() -> void:
	if _room_views and not _room_bldg.is_empty() and is_instance_valid(level):
		_sync_dk_params(level.get("dk"), _room_bldg)


func _sync_dk_params(dk: Variant, bp: Dictionary) -> void:
	var dkc: Variant = level.get("dk_city")
	if is_instance_valid(dkc):
		_set_all((dkc as Object).get("mat_dk") as ShaderMaterial, bp)
	if dk != null and is_instance_valid(dk):
		var qp: Variant = (dk as Object).get("quad_params")
		if qp is Dictionary:
			(qp as Dictionary).merge(bp, true)


static func _set_all(m: ShaderMaterial, params: Dictionary) -> void:
	if m == null:
		return
	for k: String in params:
		m.set_shader_parameter(k, params[k])


func _walk(n: Node, bp: Dictionary) -> void:
	if n is GeometryInstance3D:
		var m := (n as GeometryInstance3D).material_override as ShaderMaterial
		if m != null and m.shader != null and BLDG_SHADERS.has(CityLite.file_of(m.shader)):
			_set_all(m, bp)
	for ch: Node in n.get_children():
		_walk(ch, bp)


# ---------- 行道树 ----------

func _trees(frac: float) -> void:
	var boulevard: Node = level.get("boulevard")
	if boulevard != null and boulevard.has_method("set_sakura") and bool(boulevard.call("set_sakura", frac)):
		return
	var world: Node = level.get("world")
	var props: Node = world.get("props") if world != null else null
	if props == null:
		return
	# 海岸和新街区把行道树换成了叶片网格，叶片靠它自己的着色器在顶点段展开。这里再盖一层普通材质，树冠会缩成一点，只剩树干。
	# 单机有主城大道挡在前面，联机涩谷没有，直接改叶片材质的换色比例。
	var coast: Variant = level.get("coast_view")
	if is_instance_valid(coast) and (coast as Object).get("mat_city_tree") is ShaderMaterial:
		((coast as Object).get("mat_city_tree") as ShaderMaterial).set_shader_parameter("sakura", frac)
		return
	if _tree_mat == null:
		var sh := Shader.new()
		sh.code = CityLite.street(TREE_SHADER)
		CityLite.tag(sh)
		_tree_mat = ShaderMaterial.new()
		_tree_mat.shader = sh
		CityLite.join(_tree_mat)
		_tree_mat.set_shader_parameter("srgb_in", not _compat)
	_tree_mat.set_shader_parameter("sakura", frac)
	var far_mat := _tree_mat
	var near: Variant = props.get("_tree_near")
	var lod_mat: ShaderMaterial = props.get("_tree_far_mat")
	if lod_mat != null:
		if _tree_far_mat == null:
			_tree_far_mat = _tree_mat.duplicate() as ShaderMaterial
			CityLite.join(_tree_far_mat)
			for k: String in ["lod_far", "lod_fade"]:
				_tree_far_mat.set_shader_parameter(k, lod_mat.get_shader_parameter(k))
		_tree_far_mat.set_shader_parameter("sakura", frac)
		far_mat = _tree_far_mat
	for ch: Node in props.get_children():
		if ch is MultiMeshInstance3D and (String(ch.name) == "tree" or String(ch.name).begins_with("tree_")):
			var mi := ch as MultiMeshInstance3D
			if _tree_old == null and mi.material_override != far_mat:
				_tree_old = mi.material_override
			mi.material_override = far_mat if mood != "old" else _tree_old
	# 手机档近处整模的树单独一张表（PF-52c），跟着一起换
	if near is MultiMeshInstance3D and is_instance_valid(near):
		if _tree_near_old == null:
			_tree_near_old = (near as MultiMeshInstance3D).material_override
		(near as MultiMeshInstance3D).material_override = _tree_mat if mood != "old" else _tree_near_old


# ---------- 花瓣 ----------

## 一张 MultiMesh，位置全在顶点着色器里按时间算（见 PETAL_SHADER）：镜头飞多快花瓣都在身边，不用每帧挪节点、也不补发
func _petal_set(n: int) -> void:
	if n <= 0:
		if _petals != null:
			_petals.visible = false
		return
	if _petals == null:
		_petals = MultiMeshInstance3D.new()
		_petals.name = "Petals"
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		var sh := Shader.new()
		sh.code = PETAL_SHADER
		_petal_mat = ShaderMaterial.new()
		_petal_mat.shader = sh
		_petal_mat.set_shader_parameter("tex", _petal_tex())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = q
		mm.instance_count = PETAL_MAX
		for i in PETAL_MAX:
			mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.custom_aabb = AABB(Vector3(-1.0e5, -1.0e4, -1.0e5), Vector3(2.0e5, 2.0e4, 2.0e5))
		_petals.multimesh = mm
		_petals.material_override = _petal_mat
		_petals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_petals.extra_cull_margin = 16384.0
		add_child(_petals)
	_petals.multimesh.visible_instance_count = mini(n, PETAL_MAX)
	_petals.visible = true


func _petal_color(col: Color) -> void:
	if _petal_mat != null:
		_petal_mat.set_shader_parameter("col", _v3(col if _compat else col.srgb_to_linear()))


# ---------- 流星 ----------

var _meteors: MultiMeshInstance3D = null
var _meteor_mat: ShaderMaterial = null
var _m_now := 0.0
var _m_next := 0.0
var _m_hide := 1.0
var _m_slot := 0
var _m_rate := 0.0          # 平均每秒几颗；0 = 不发
var _m_mul := 1.0           # `--city-meteor=倍数`


## rate = 平均每秒几颗；入夜时从 0 慢慢加上来
func _meteor_set(rate: float) -> void:
	if _m_rate <= 0.0 and rate > 0.0:
		_m_next = 0.6
	_m_rate = rate * _m_mul


## 进图黑幕里就建好、画上一秒（一颗都没发，看不见），着色器那时编掉；不然天黑那一刻现建会卡一下
func _meteor_build() -> void:
	_meteors = MultiMeshInstance3D.new()
	_meteors.name = "Meteors"
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var sh := Shader.new()
	sh.code = METEOR_SHADER
	_meteor_mat = ShaderMaterial.new()
	_meteor_mat.shader = sh
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = METEOR_MAX
	for i in METEOR_MAX:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(-1000.0, 1.0, 0.0, 0.0))
	mm.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	_meteors.multimesh = mm
	_meteors.material_override = _meteor_mat
	_meteors.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_meteors.extra_cull_margin = 16384.0
	add_child(_meteors)
	var P: Dictionary = PRESETS["night"]
	for ct: Array in [["col_head", P["meteor_head"]], ["col_tail", P["meteor_tail"]]]:
		_meteor_mat.set_shader_parameter(ct[0], _v3(ct[1] if _compat else (ct[1] as Color).srgb_to_linear()))


## 在镜头朝的那片天发一颗：起点 / 走向这一刻定死（之后转镜头它不跟着转），从右上往左下斜着划，同一阵的走向差不多
func _spawn_meteor(cam: Camera3D) -> void:
	var fw := -cam.global_basis.z
	var f := Vector3(fw.x, 0.0, fw.z)
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	var right := Vector3(-f.z, 0.0, f.x)
	var az := randf_range(-0.95, 0.95)
	var el := randf_range(0.28, 0.95)
	var s0 := ((f * cos(az) + right * sin(az)) * cos(el) + Vector3.UP * sin(el)).normalized()
	var left_t := Vector3.UP.cross(s0).normalized()
	var up_t := s0.cross(left_t)
	var dirn := (left_t * 0.82 - up_t * 0.57).normalized().rotated(s0, randf_range(-0.14, 0.14))
	var speed := randf_range(0.50, 0.90)
	var life := randf_range(0.9, 1.5)
	s0 -= dirn * speed * life * 0.5
	var mm := _meteors.multimesh
	mm.set_instance_transform(_m_slot, Transform3D(Basis(dirn * speed, Vector3.UP, Vector3.BACK), s0))
	mm.set_instance_custom_data(_m_slot, Color(_m_now, life, randf_range(0.32, 0.62), randf_range(0.011, 0.018)))
	_m_slot = (_m_slot + 1) % METEOR_MAX


func _tick_meteors(dt: float) -> void:
	_m_now += dt
	if _m_rate <= 0.0 or _meteor_mat == null:
		# 刚停发时等天上的几颗划完再收
		if _meteors != null and _meteors.visible and _m_now > _m_hide:
			_meteors.visible = false
		return
	_meteors.visible = true
	_m_hide = _m_now + 2.0
	_meteor_mat.set_shader_parameter("now", _m_now)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_meteor_mat.set_shader_parameter("dist", cam.far * 0.85)
	_m_next -= dt
	if _m_next <= 0.0:
		_spawn_meteor(cam)
		# 偶尔紧跟着再来一颗
		_m_next = randf_range(0.15, 0.35) if randf() < 0.22 else randf_range(0.6, 1.4) / _m_rate


## 花瓣的形状：一头尖一头有个小缺口的椭圆（硬边，不半透）
static func _petal_tex() -> ImageTexture:
	var n := 32
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (float(x) + 0.5) / n * 2.0 - 1.0
			var v := (float(y) + 0.5) / n * 2.0 - 1.0
			var w := 0.62 * sqrt(maxf(1.0 - u * u, 0.0)) * (0.55 + 0.45 * (u * 0.5 + 0.5))
			var a := absf(v) < w
			if u > 0.72 and absf(v) < (u - 0.72) * 0.9:
				a = false
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0 if a else 0.0))
	return ImageTexture.create_from_image(img)


## 把钟点停在 h（< 0 = 还给公共时钟），下一帧就写到画面上
func gm_hour(h: float) -> void:
	_pin = h
	if mood != "cycle":
		apply("cycle")
	_ts = 0.0
	_tc = 0.0
	_tb = 0.0
