extends RefCounted
## PF-97b：只在玩家选了档位或单项时覆盖旧读法。空配置保留平台默认，避免首次运行改变现有画面。

const MemTier := preload("res://scripts/mem_tier.gd")
const CONFIG_PATH: String = "user://quality.cfg"
const ORDER: Array[String] = ["low", "mid", "high", "ultra"]
const NAMES: Dictionary = {"auto": "自动", "low": "低", "mid": "中", "high": "高", "ultra": "极高（PC）"}
## 「自动」不是一套取值，按设备映射到四档之一（见 auto_target）
const AUTO: String = "auto"
const SHADOWS: Array[String] = ["关", "低：单级 · 阴影图 1024", "中：单级 · 2048", "高：两级 · 2048", "极高：四级 · 全尺寸"]
const CELS: Array[String] = ["关（原画面）", "1 光照 + 调色", "2 + 角色材质", "3 + 全屏漫画描边"]
const CITY_SHADOW_M: Array[float] = [80.0, 380.0]

## 前七项保留 Q1 的取值。涩谷雾尾保留现有手机档 50 m 余量，远近切换沿用 20 m 滞回。
## city_view = (视距, 雾起, 雾止)，cape_steps = (近档, 中档) 帧间隔。
## 2026-12-12 删涩谷老体素破坏：voxel_far / voxel_cap 两项（PF-54 体素退化 / 回收上限）随老系统删掉。
## 主方案未定四档值的项沿用现有手机 / 桌面值，避免把动态开关清单的建议值当成生效值。
const PRESETS: Dictionary = {
	"low": {
		"mobile": true, "scale": 0.67, "shadow": 1, "glow": false, "debris_lite": true, "cel": 0,
		"city_view": Vector3(500.0, 150.0, 450.0), "far_win": 300.0, "dust_cap": 260,
		"puppets": 12,
		"cape_steps": Vector2i(2, 4), "cape_cap": 8,
	},
	"mid": {
		"mobile": true, "scale": 0.0, "shadow": 2, "glow": true, "debris_lite": true, "cel": 0,
		"city_view": Vector3(700.0, 150.0, 650.0), "far_win": 300.0, "dust_cap": 260,
		"puppets": 12,
		"cape_steps": Vector2i(2, 4), "cape_cap": 8,
	},
	"high": {
		"mobile": true, "scale": 0.0, "shadow": 3, "glow": true, "debris_lite": false, "cel": 0,
		"city_view": Vector3(1200.0, 220.0, 1150.0), "far_win": 0.0, "dust_cap": 900,
		"puppets": 12,
		"cape_steps": Vector2i(1, 2), "cape_cap": 16,
	},
	"ultra": {
		"mobile": false, "scale": 0.0, "shadow": 4, "glow": true, "debris_lite": false, "cel": 3,
		"city_view": Vector3(2600.0, 220.0, 1500.0), "far_win": 0.0, "dust_cap": 900,
		"puppets": 12,
		"cape_steps": Vector2i(1, 2), "cape_cap": 16,
	},
}
## fps：帧率上限单独一项（0 = 不限），四档都不带它；可选值见 FPS_CHOICES
const FPS_CHOICES: Array[int] = [0, 30, 60, 120]
const ITEM_TYPES: Dictionary = {
	"fps": TYPE_INT, "scale": TYPE_FLOAT, "msaa": TYPE_INT, "lite": TYPE_BOOL, "lights": TYPE_BOOL, "shadow": TYPE_INT, "glow": TYPE_BOOL, "debris_lite": TYPE_BOOL, "cel": TYPE_INT, "scene_lines": TYPE_BOOL,
}
static var _args: PackedStringArray = OS.get_cmdline_user_args()
static var baseline: bool = _args.has("--pf97b-baseline")
static var debris_source_baseline: bool = _args.has("--pf92-baseline") or _args.has("--pf92-baseline-debris")
static var _id: String = ""
static var _preset: Dictionary = {}
static var _items: Dictionary = {}


static func _static_init() -> void:
	# 只在脚本首次加载时读一次配置，披风和远景读缓存即可。
	if baseline:
		return
	var cfg: ConfigFile = ConfigFile.new()
	# 电脑上用 --web-tier 模拟网页 / 手机时，不读本机存过的档位（否则存着的「极高」会盖掉模拟），
	# 要指定就同时写 --quality=...（2026-12-11：自动测试曾因此多读 10 MB）
	var skip_saved: bool = _args.has("--web-tier") and not OS.has_feature("web")
	if not skip_saved and cfg.load(CONFIG_PATH) == OK:
		var id: String = str(cfg.get_value("quality", "preset", ""))
		if id.is_empty() or _available(id):
			_id = id
			_preset = PRESETS.get(auto_target() if id == AUTO else id, {})
			for key: String in ITEM_TYPES:
				if cfg.has_section_key("items", key):
					var item: Variant = cfg.get_value("items", key)
					if typeof(item) == int(ITEM_TYPES[key]):
						_items[key] = _validated_item(key, item)
	# 2026-12-11：自动测试（安卓真机 / 网页探针）用命令行临时指定档位和帧率，只在本次启动生效、不存盘
	for arg: String in _args:
		if arg.begins_with("--quality="):
			var qid: String = arg.trim_prefix("--quality=")
			if qid == "none":
				# 自动测试用：忽略本机存过的档位和单项，按平台默认跑（不改存档）
				_id = ""
				_preset = {}
				_items.clear()
			elif _available(qid):
				_id = qid
				_preset = PRESETS[auto_target() if qid == AUTO else qid]
		elif arg.begins_with("--fps="):
			_items["fps"] = _validated_item("fps", int(arg.trim_prefix("--fps=")))


static func _available(id: String) -> bool:
	return id == AUTO or (PRESETS.has(id) and (id != "ultra" or _native_pc()))


## 「自动」档按设备挑：原生 PC（Forward+）极高、原生兼容渲染器高；网页低内存档（iPhone 等）低；
## 网页手机中；网页电脑高。2026-12-11 主控定的初值，实测后可调。
static func auto_target() -> String:
	if _native_pc():
		return "ultra" if RenderingServer.get_current_rendering_method() == "forward_plus" else "high"
	if MemTier.decide():
		return "low"
	if OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("android") or OS.has_feature("ios"):
		return "mid"
	return "high"


## 当前实际用的档（「自动」解析成四档之一）
static func effective() -> String:
	return auto_target() if _id == AUTO else _id


## 选过档后又单独改过画面项，就算「自定义」（帧率、场景描线不算，它们本来就独立）
static func customized() -> bool:
	for key: String in _items:
		if key != "fps" and key != "scene_lines":
			return true
	return false


## 面板 / 设置页显示用：例如「自动（→中）」「自定义（基于 高）」
static func label() -> String:
	if _id.is_empty():
		return "未选（平台默认）"
	var name: String = str(NAMES.get(_id, _id))
	if _id == AUTO:
		name += "（→%s）" % str(NAMES.get(auto_target(), ""))
	return ("自定义（基于 %s）" % name) if customized() else name


static func _native_pc() -> bool:
	return not (OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios")
			or _args.has("--touch") or DisplayServer.is_touchscreen_available())


static func ultra_visible(host: Node) -> bool:
	return _native_pc() and is_instance_valid(host) and host.get("touch") == null


static func current() -> String:
	return _id


static func value(key: String, fallback: Variant) -> Variant:
	# 保留来源脚本的默认值和对照开关，尤其是 PF-92、PF-93。
	if baseline:
		return fallback
	return _items.get(key, _preset.get(key, fallback))


static func select_preset(host: Node, id: String) -> bool:
	if baseline or not is_instance_valid(host) or not _available(id) or (id == "ultra" and not ultra_visible(host)):
		return false
	_id = id
	_preset = PRESETS[auto_target() if id == AUTO else id]
	var lines: Variant = _items.get("scene_lines")
	var fps: Variant = _items.get("fps")      # 帧率和档位无关，换档保留
	_items.clear()
	if lines != null:
		_items["scene_lines"] = lines
	if fps != null:
		_items["fps"] = fps
	_save()
	return true


static func _validated_item(key: String, item: Variant) -> Variant:
	if key == "fps":
		return int(item) if FPS_CHOICES.has(int(item)) else 0
	if key == "scale":
		return clampf(float(item), 0.0, 1.0)
	if key == "msaa":
		return clampi(int(item), 0, 3)
	if key == "shadow":
		return clampi(int(item), 0, SHADOWS.size() - 1)
	if key == "cel":
		return clampi(int(item), 0, CELS.size() - 1)
	return item


static func _save() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("quality", "preset", _id)
	for key: String in _items:
		cfg.set_value("items", key, _items[key])
	var err: Error = cfg.save(CONFIG_PATH)
	if err != OK:
		push_warning("画质配置保存失败：%s" % error_string(err))


## 切关后补回关卡表现；首次接入时也恢复已存的视口设置。
static func apply(level_node: Node, host: Node = null) -> void:
	if baseline or (_preset.is_empty() and _items.is_empty()):
		return
	if host == null and is_instance_valid(level_node):
		host = level_node.get_tree().current_scene if level_node.is_inside_tree() else null
	if not is_instance_valid(host) or (_id == "ultra" and not ultra_visible(host)):
		return
	if not host.has_meta("debug_quality_preset") or host.get_meta("debug_quality_preset") != _id:
		if not _preset.is_empty():
			_apply_rendering(host, _id, _preset)
		_apply_personal_items(host)
	_apply_scene(host, level_node)
	if is_instance_valid(level_node) and level_node.has_method("_apply_quality_far"):
		level_node.call("_apply_quality_far")


## 面板点击仍立即切 Q1 的表现。建场用的窗距、相机视距与池容量等下一次进图。
static func apply_selection(host: Node, level_node: Node) -> void:
	_apply_rendering(host, _id, _preset)
	_apply_personal_items(host)
	_apply_scene(host, level_node)


static func _apply_rendering(host: Node, id: String, preset: Dictionary) -> void:
	host.set_meta("debug_quality_preset", id)
	host.remove_meta("debug_quality_scale")
	host.remove_meta("debug_quality_msaa")
	var mobile: bool = bool(preset["mobile"])
	# 主场景、关卡和城市的 mobile 还会影响玩法，档位只切视口和特效。
	Vfx.lite = mobile
	Vfx.lights = not mobile
	var vp: Viewport = host.get_viewport()
	var window: Window = host.get_window()
	var fit: Callable = Callable(host, "_fit_3d_scale")
	if mobile:
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
		if fit.is_valid() and not window.size_changed.is_connected(fit):
			window.size_changed.connect(fit)
	else:
		if window.size_changed.is_connected(fit):
			window.size_changed.disconnect(fit)
		vp.msaa_3d = int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0)) as Viewport.MSAA
		vp.scaling_3d_mode = int(ProjectSettings.get_setting("rendering/scaling_3d/mode", 0)) as Viewport.Scaling3DMode
		RenderingServer.directional_soft_shadow_filter_set_quality(int(ProjectSettings.get_setting(
				"rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)) as RenderingServer.ShadowQuality)
	# 无日光节点的关卡也保留 Q1 的视口图集切换。
	var project_atlas: int = int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096))
	var atlas: int = int(host.get_meta("pf84_shadow_atlas", 2048)) if mobile else project_atlas
	RenderingServer.directional_shadow_atlas_set_size(_shadow_atlas(host, atlas), true)
	var scale: float = float(preset["scale"])
	if scale > 0.0:
		host.set_meta("debug_quality_scale", scale)
		vp.scaling_3d_scale = scale
	elif mobile and fit.is_valid():
		fit.call()
	else:
		vp.scaling_3d_scale = float(ProjectSettings.get_setting("rendering/scaling_3d/scale", 1.0))
	# 2026-12-11 用户定：帧率不随档位走（低档不再锁 30），改成单独的「fps」项，见 _apply_item


static func _apply_personal_items(host: Node) -> void:
	if _items.has("fps"):
		Engine.max_fps = maxi(0, int(_items["fps"]))
	# 3D 分辨率 / 抗锯齿 / 精简特效 / 动态灯光：单独改过就压过档位值（档位刚把它们设回默认）
	for key: String in ["scale", "msaa", "lite", "lights"]:
		if _items.has(key):
			_apply_item(host, null, key, _items[key])
	var cel: Variant = value("cel", null)
	if cel != null:
		_set_cel(host, int(cel))
	if _items.has("scene_lines"):
		_set_scene_lines(host, bool(_items["scene_lines"]))


static func _apply_scene(host: Node, level: Node) -> void:
	var shadow: Variant = value("shadow", null)
	if shadow != null:
		_set_shadow(host, level, int(shadow))
	var glow: Variant = value("glow", null)
	if glow != null:
		_set_glow(host, bool(glow))
	var debris: Variant = value("debris_lite", null)
	if debris != null:
		_set_debris_lite(host, level, bool(debris))


## 单项来自面板，切关重放时走上面的场景入口，避免每次进图写磁盘。
static func set_item(host: Node, level: Node, key: String, item: Variant) -> void:
	if not ITEM_TYPES.has(key) or typeof(item) != int(ITEM_TYPES[key]):
		return
	item = _validated_item(key, item)
	if not baseline:
		_items[key] = item
		_save()
	_apply_item(host, level, key, item)


static func _apply_item(host: Node, level: Node, key: String, item: Variant) -> void:
	match key:
		"fps": Engine.max_fps = maxi(0, int(item))
		"scale": _set_scale(host, float(item))
		"msaa":
			host.set_meta("debug_quality_msaa", int(item))
			host.get_viewport().msaa_3d = int(item) as Viewport.MSAA
		"lite": Vfx.lite = bool(item)
		"lights": Vfx.lights = bool(item)
		"shadow": _set_shadow(host, level, int(item))
		"glow": _set_glow(host, bool(item))
		"debris_lite": _set_debris_lite(host, level, bool(item))
		"cel": _set_cel(host, int(item))
		"scene_lines": _set_scene_lines(host, bool(item))


## 对照模式的面板只预览 Q1 即时画面，建场读取照旧，预览也不能改玩法平台标记。
static func preview_q1(host: Node, level: Node, id: String) -> void:
	var preset: Dictionary = PRESETS[id]
	_apply_rendering(host, id, preset)
	for key: String in ["cel", "shadow", "glow", "debris_lite"]:
		_apply_item(host, level, key, preset[key])


static func reapply_q1(host: Node, level: Node) -> void:
	for key: String in ["shadow", "glow", "debris_lite"]:
		var meta: String = "debug_quality_" + key
		if host.has_meta(meta):
			_apply_item(host, level, key, host.get_meta(meta))


static func _shadow_atlas(host: Node, fallback: int) -> int:
	if not MemTier.low_mem or _args.has("--pf84-baseline"):
		return fallback
	# PF-84 的命令行覆盖优先；没有元数据的原生开发档同样兑现低内存兜底。
	for arg: String in _args:
		if arg.begins_with("--pf84-shadow="):
			return clampi(int(arg.get_slice("=", 1)), 256, 8192)
	return int(host.get_meta("pf84_shadow_atlas", 1024))


static func cel_node(host: Node) -> Node:
	return host.get_node_or_null("CelMode") if host != null else null


static func sun_of(level: Node) -> DirectionalLight3D:
	if level == null or not is_instance_valid(level):
		return null
	var sun := level.get("sun") as DirectionalLight3D
	return sun if sun != null else level.get("_sun") as DirectionalLight3D


static func _shadow_range(level: Node, sun: DirectionalLight3D) -> Array:
	if level.has_method("dx_city_blast"):
		return CITY_SHADOW_M
	# 其他地图：按第一次看到的距离，不改远近
	if not sun.has_meta("q_shadow_m"):
		sun.set_meta("q_shadow_m", sun.directional_shadow_max_distance)
	var d := float(sun.get_meta("q_shadow_m"))
	return [d, d]


## 阴影级别：0 关 / 1 低 / 2 中 / 3 高 / 4 极高（SHADOWS）
static func _set_shadow(host: Node, level: Node, idx: int) -> void:
	idx = clampi(idx, 0, SHADOWS.size() - 1)
	host.set_meta("debug_quality_shadow", idx)
	var sun := sun_of(level)
	if sun == null:
		return
	sun.shadow_enabled = idx > 0
	if idx == 0:
		return
	var r := _shadow_range(level, sun)
	var atlas := int(host.get_meta("pf84_shadow_atlas", 2048))
	match idx:
		1:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = float(r[0])
			atlas = 1024
		2:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = float(r[0])
		3:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = (float(r[0]) + float(r[1])) * 0.5
		_:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = float(r[1])
			# 三渲二开着时它要 8192 的硬阴影图（cel_mode.gd），否则用工程设置
			var cel := cel_node(host)
			atlas = 8192 if cel != null and int(cel.call("cur_level")) >= 1 else \
					int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096))
	RenderingServer.directional_shadow_atlas_set_size(_shadow_atlas(host, atlas), true)


static func shadow_index(host: Node, level: Node) -> int:
	if host.has_meta("debug_quality_shadow"):
		return int(host.get_meta("debug_quality_shadow"))
	var sun := sun_of(level)
	if sun == null or not sun.shadow_enabled:
		return 0
	match sun.directional_shadow_mode:
		DirectionalLight3D.SHADOW_ORTHOGONAL:
			return 2
		DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS:
			return 3
	return 4


static func _env(host: Node) -> Environment:
	var vp := host.get_viewport()
	var cam := vp.get_camera_3d()
	if cam != null and cam.environment != null:
		return cam.environment
	var world := vp.find_world_3d()
	return world.environment if world != null else null


static func _set_glow(host: Node, on: bool) -> void:
	host.set_meta("debug_quality_glow", on)
	var env := _env(host)
	if env != null:
		env.glow_enabled = on and not MemTier.glow_off()


static func glow_on(host: Node) -> bool:
	var env := _env(host)
	return env != null and env.glow_enabled


static func _debris(level: Node) -> Node:
	if level == null or not is_instance_valid(level):
		return null
	var world := level.get("world") as Node
	if world == null:
		return null
	var debris := world.get("debris") as Node
	return debris if debris != null and debris.get("pf92_on") != null else null


## 碎块精简（PF-92）：150 m 外不出碎块和扬尘；碎块池上限进图时定（重进生效）
static func _set_debris_lite(host: Node, level: Node, on: bool) -> void:
	host.set_meta("debug_quality_debris_lite", on)
	var debris := _debris(level)
	if debris != null and (baseline or not debris_source_baseline):
		debris.set("pf92_on", on)


static func debris_lite(level: Node) -> int:
	var debris := _debris(level)
	return -1 if debris == null else (1 if bool(debris.get("pf92_on")) else 0)


static func _set_cel(host: Node, n: int) -> void:
	var cel := cel_node(host)
	if cel != null:
		cel.call("set_level", n)
		# 三渲二会自己重设图集，随后恢复低内存档的限制。
		var forced: int = _shadow_atlas(host, 0)
		if forced > 0:
			RenderingServer.directional_shadow_atlas_set_size(forced, true)


## 场景也描线（F7 同款）：-1 跟场景默认，0 关
static func _set_scene_lines(host: Node, on: bool) -> void:
	var cel := cel_node(host)
	if cel != null:
		cel.set("lines_user", -1.0 if on else 0.0)


## 3D 分辨率单项：0 = 随档位（手机档按窗口自适应），其余为固定比例
static func _set_scale(host: Node, scale: float) -> void:
	var vp: Viewport = host.get_viewport()
	if scale > 0.0:
		host.set_meta("debug_quality_scale", scale)
		vp.scaling_3d_scale = scale
		return
	host.remove_meta("debug_quality_scale")
	var preset_scale: float = float(_preset.get("scale", 0.0))
	if preset_scale > 0.0:
		vp.scaling_3d_scale = preset_scale
	elif host.has_method("_fit_3d_scale") and bool(_preset.get("mobile", true)):
		host.call("_fit_3d_scale")
	else:
		vp.scaling_3d_scale = float(ProjectSettings.get_setting("rendering/scaling_3d/scale", 1.0))
