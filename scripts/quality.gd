extends RefCounted
## PF-97b：只在玩家选了档位或单项时覆盖旧读法。空配置保留平台默认，避免首次运行改变现有画面。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const MemTier := preload("res://scripts/mem_tier.gd")
const FramePolicy := preload("res://scripts/web_frame_policy.gd")
# 兼容包和现代包可能共用站点存储，避免兼容低档覆盖现代包已选的画质、帧率。
const COMPAT_CONFIG := "user://quality_compat.cfg"
static var _frame := FramePolicy.new()
static var _default_fps := 0
const CONFIG_PATH: String = "user://quality.cfg"
const ORDER: Array[String] = ["low", "mid", "high", "smooth", "ultra"]
const NAMES: Dictionary = {"auto": "自动", "low": "低", "mid": "中", "high": "高", "smooth": "流畅（PC）", "ultra": "极高（PC）"}
## 只在电脑客户端里能选的档：走桌面渲染，手机和网页没有
const PC_ONLY: Array[String] = ["smooth", "ultra"]
## 「自动」不是一套取值，按设备映射到四档之一（见 auto_target）
const AUTO: String = "auto"
const SHADOWS: Array[String] = ["关", "低：单级 · 阴影图 1024", "中：单级 · 2048", "高：两级 · 2048", "极高：四级 · 全尺寸"]
const CELS: Array[String] = ["关（原画面）", "1 光照 + 调色", "2 + 角色材质", "3 + 全屏漫画描边"]

## 楼体碎块与街景的精简开关独立。中、高、极高和未选档保留所在平台现值，只有低档采用已确认的手机观感。
## 同步爆点和分帧重排是两个阶段，主角与首领共享前者。这里不提供坍塌名额，防止偏移瓦砾和连锁。
const DK_PLATFORM := [
	{"chips": 5000, "dust": 1024, "big": 24, "per_frame": 260, "distance": 300.0, "budget": 1500, "sync": 5000},
	{"chips": 1500, "dust": 512, "big": 10, "per_frame": 90, "distance": 200.0, "budget": 1400, "sync": 3000},
	{"chips": 500, "dust": 256, "big": 6, "per_frame": 40, "distance": 160.0, "budget": 1200, "sync": 2500},
]

## 前七项保留 Q1 的取值。涩谷雾尾保留现有手机档 50 m 余量，远近切换沿用 20 m 滞回。
## city_view = (视距, 雾起, 雾止)，cape_steps = (近档, 中档) 帧间隔。
## 2026-12-12 删涩谷老体素破坏：voxel_far / voxel_cap 两项（PF-54 体素退化 / 回收上限）随老系统删掉。
## 主方案未定四档值的项沿用现有手机 / 桌面值，避免把动态开关清单的建议值当成生效值。
# crowd_full：旁人最多几个用完整模型，其余用合批低模；name_tags：旁人名牌最多几张、多少米内（0 = 不限）；peer_beams：旁人整套光束同时几道（0 = 不限）；
# peer_shadow：旁人有没有实时投影；peer_pose_near：近处旁人隔几帧摆一次姿势。PF-182
const PRESETS: Dictionary = {
	"low": {
		"dk_compact": true,
		"lite_city": true,
		"mobile": true, "scale": 0.67, "shadow": 1, "glow": false, "debris_lite": true, "cel": 0,
		"city_view": Vector3(500.0, 190.0, 490.0), "far_win": 300.0, "dust_cap": 260,
		"puppets": 12,
		"cape_steps": Vector2i(2, 4), "cape_cap": 8,
		"crowd_full": 4, "name_tags": Vector2(12.0, 60.0), "peer_beams": 3, "peer_shadow": false, "peer_pose_near": 1,
	},
	"mid": {
		"dk_compact": false,
		"lite_city": false,
		"mobile": true, "scale": 0.0, "shadow": 2, "glow": true, "debris_lite": true, "cel": 0,
		"city_view": Vector3(700.0, 240.0, 690.0), "far_win": 300.0, "dust_cap": 260,
		"puppets": 12,
		"cape_steps": Vector2i(2, 4), "cape_cap": 8,
		"crowd_full": 5, "name_tags": Vector2(16.0, 80.0), "peer_beams": 4, "peer_shadow": false, "peer_pose_near": 1,
	},
	"high": {
		"dk_compact": false,
		"lite_city": false,
		"mobile": true, "scale": 0.0, "shadow": 3, "glow": true, "debris_lite": false, "cel": 0,
		"city_view": Vector3(1200.0, 300.0, 1180.0), "far_win": 0.0, "dust_cap": 900,
		"puppets": 12,
		"cape_steps": Vector2i(1, 2), "cape_cap": 16,
		"crowd_full": 10, "name_tags": Vector2(24.0, 120.0), "peer_beams": 6, "peer_shadow": true, "peer_pose_near": 1,
	},
	# PF-185：电脑客户端给中低端显卡用，以 GTX 1050 Ti、1080P 稳 60 帧为准。画面项和极高一致，只收看不太出来又贵的：
	# 屏幕反射、屏幕遮蔽、远景虚化关；描线换省的那版；抗锯齿 4 倍改 2 倍；日影四级改两级、图边长减半、照得近一点，树叶投影减半；泛光放大用简单的。
	# 3D 画面按八成边长画，再用 FSR 1 放大（界面不受影响）：静态图和原生几乎分不出，比九成直接拉伸又清楚又省
	"smooth": {
		"dk_compact": false,
		"lite_city": false,
		"mobile": false, "scale": 0.8, "upscale": 1, "shadow": 3, "glow": true, "debris_lite": false, "cel": 3,
		"city_view": Vector3(2600.0, 220.0, 1500.0), "far_win": 0.0, "dust_cap": 900,
		"puppets": 12,
		"cape_steps": Vector2i(1, 2), "cape_cap": 16,
		"crowd_full": 20, "name_tags": Vector2.ZERO, "peer_beams": 0, "peer_shadow": true, "peer_pose_near": 1,
		"shadow_px": 4096, "shadow_split": 0.16, "glow_fine": false,
		"msaa": 1, "ssr": false, "ssao": false, "back_blur": false, "ink_fast": true, "shadow_far": 240.0, "leaf_shade": 0.5, "lean_life": true,
	},
	"ultra": {
		"dk_compact": false,
		"lite_city": false,
		"mobile": false, "scale": 0.0, "shadow": 4, "glow": true, "debris_lite": false, "cel": 3,
		"city_view": Vector3(2600.0, 220.0, 1500.0), "far_win": 0.0, "dust_cap": 900,
		"puppets": 12,
		"cape_steps": Vector2i(1, 2), "cape_cap": 16,
		"crowd_full": 20, "name_tags": Vector2.ZERO, "peer_beams": 0, "peer_shadow": true, "peer_pose_near": 1,
	},
}
## 弱显卡手机、画质交给自动的：在低档上把画面往上提，以 K20 稳 30 帧为准（用户 2026-12-23 定：稳 30 帧的前提下画质尽量高）。
## 显卡跟不上时由稳帧套件（pk_level.gd）临时收，缓过来再放回。手选「低」的不提，留给更弱的机器。
## shadow_m / shadow_px：低档日影照多远、阴影图多大。PF-182
## scale：这类手机的画布提到了 2 倍（mem_tier.gd），0.75 等于原来 1.5 倍画布的满分辨率，3D 花费不变，界面和文字更清楚
const PHONE_30: Dictionary = {
	"scale": 0.75, "glow": true, "city_view": Vector3(700.0, 240.0, 690.0), "crowd_full": 8, "shadow_m": 80.0, "shadow_px": 2048,
}
## 手选「低」时画布一样大了，倍率按同样的比例收回去，3D 像素数和原来一样
const PHONE_LOW: Dictionary = {"scale": 0.5}
## fps：帧率上限单独一项（0 = 不限），四档都不带它；可选值见 FPS_CHOICES
const FPS_CHOICES: Array[int] = [0, 30, 60, 120]
const ITEM_TYPES: Dictionary = {
	"fps": TYPE_INT, "scale": TYPE_FLOAT, "msaa": TYPE_INT, "lite": TYPE_BOOL, "lights": TYPE_BOOL, "shadow": TYPE_INT, "glow": TYPE_BOOL, "debris_lite": TYPE_BOOL, "cel": TYPE_INT, "scene_lines": TYPE_BOOL,
}
static var _args: PackedStringArray = OS.get_cmdline_user_args()
# 总开关与单项对照需共用PF-97b 的取值。
static var baseline: bool = PerfFlags.baseline("PF-97b", _args)
# 总开关与单项对照需共用PF-92 的取值。
static var debris_source_baseline: bool = PerfFlags.baseline("PF-92", _args) or _args.has("--pf92-baseline-debris")
static var _id: String = ""
static var _preset: Dictionary = {}
static var _items: Dictionary = {}
static var _glow_fine: bool = true


static func _static_init() -> void:
	# 只在脚本首次加载时读一次配置，披风和远景读缓存即可。
	# 兼容包即使在对照模式下也保留硬上限；普通端沿用原有画质默认值。
	if baseline:
		return
	var cfg: ConfigFile = ConfigFile.new()
	# 电脑上用 --web-tier 模拟网页 / 手机时，不读本机存过的档位（否则存着的「极高」会盖掉模拟），
	# 要指定就同时写 --quality=...（2026-12-11：自动测试曾因此多读 10 MB）
	var skip_saved: bool = _args.has("--web-tier") and not OS.has_feature("web")
	if not skip_saved and cfg.load(_config_path()) == OK:
		var id: String = str(cfg.get_value("quality", "preset", ""))
		if id.is_empty() or _available(id):
			_id = id
			_preset = _preset_of(id)
			for key: String in ITEM_TYPES:
				if cfg.has_section_key("items", key):
					var item: Variant = cfg.get_value("items", key)
					if typeof(item) == int(ITEM_TYPES[key]) and (key != "fps" or FPS_CHOICES.has(int(item))):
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
				_preset = _preset_of(qid)
		elif arg.begins_with("--fps="):
			_items["fps"] = _validated_item("fps", int(arg.trim_prefix("--fps=")))
		elif arg.begins_with("--qi="):
			# PF-182：逐项压过档位值，真机上一项一项量画质用。写法同 PRESETS，例如 --qi=scale:1.0;glow:true;city_view:Vector3(700,150,650)
			for one: String in arg.trim_prefix("--qi=").split(";", false):
				var v: Variant = str_to_var(one.get_slice(":", 1))
				if v != null:
					_items[one.get_slice(":", 0)] = v

	# 无配置和测量用的 --quality=none 都代表当前构建的平台默认。
	if _frame.compat and _id.is_empty():
		_id = "low"
		_preset = _preset_of(_id)
	elif _id.is_empty() and not customized() and not _args.has("--quality=none") and _weak_phone():
		# PF-182：没选过画质的弱显卡手机直接按「自动」走，自动会落到低档。选过档或单项的不动，--quality=none 仍是平台默认。
		_id = AUTO
		_preset = _preset_of(AUTO)


static func _preset_of(id: String) -> Dictionary:
	var row: Dictionary = PRESETS.get(id, {}) if id != AUTO else PRESETS[auto_target()]
	if not _weak_phone():
		return row
	if id == AUTO and not _frame.compat:
		return row.merged(PHONE_30, true)
	return row.merged(PHONE_LOW, true) if id == "low" or id == AUTO else row


## 弱显卡手机：网页读到的显卡型号落在 mem_tier.gd 的中低端表里。只按内存判低的机型（多数 iPhone）不算。
static func _weak_phone() -> bool:
	if PerfFlags.baseline("PF-182", _args) or not MemTier.decide():
		return false
	return MemTier.gpu_low(str(MemTier.info.get("gpu", ""))) != "" and not MemTier.mobile_family(MemTier.info).is_empty()


## 弱显卡手机、画质交给自动的：稳帧以 30 帧为准（pk_level.gd）
static func calm() -> bool:
	return dynamic_allowed() and _weak_phone()


static func _config_path() -> String:
	return COMPAT_CONFIG if _frame.compat else CONFIG_PATH


static func compat_mode() -> bool:
	return _frame.compat


static func platform_fps(mobile: bool, device: Dictionary) -> int:
	# 电脑网页也走移动渲染，触屏电脑也可能有触点，二者都不能直接当作手机限帧。
	return 60 if mobile or not MemTier.mobile_family(device).is_empty() else 0


static func start_frames() -> void:
	# 主场景已经读取设备信息，只缓存平台初值，不能从限帧后的引擎值反推用户选择。
	var mobile := OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	_default_fps = platform_fps(mobile, MemTier.info)
	if _weak_phone():
		_default_fps = 30      # 跑不满 60 的机器锁 30，帧间隔才均匀，也不那么烫。玩家仍可在手机设置里改
	apply_frames()
	print("[frames] build=%s cap=%d quality=%s" % [_frame.build_id, _frame.cap, _id])


static func fps_limit() -> int:
	return FramePolicy.COMPAT_CAP if _frame.compat else int(_items.get("fps", _default_fps))


static func apply_frames(backgrounded := false) -> void:
	_frame.apply_cap(int(_items.get("fps", _default_fps)), backgrounded)


## 现在生效的帧率上限，0 = 不限。网页限 30 / 60 时不能看 Engine.max_fps，见 web_frame_policy.gd
static func frame_cap() -> int:
	return _frame.cap


## 黑幕盖严的时候放开限帧
static func rush(on: bool) -> void:
	_frame.rush(on)


static func measure_unlimited() -> void:
	# 性能探针可临时解限，兼容构建仍走同一个 30 帧约束，永不写回玩家配置。
	_frame.apply_cap(0, false)


static func _available(id: String) -> bool:
	return id == AUTO or (PRESETS.has(id) and (not PC_ONLY.has(id) or _native_pc()))


## 「自动」档按设备挑：原生 PC（Forward+）极高、显卡弱的流畅、原生兼容渲染器高；网页低内存档（iPhone 等）低；
## 网页手机中；网页电脑高。2026-12-11 主控定的初值，实测后可调。
static func auto_target() -> String:
	# PF-115：原生机强制低内存做对照时也要先走兜底，不能被桌面自动档盖掉。
	if _frame.compat or MemTier.decide():
		return "low"
	if _native_pc():
		if RenderingServer.get_current_rendering_method() != "forward_plus":
			return "high"
		return "smooth" if _modest_card(RenderingServer.get_video_adapter_name()) else "ultra"
	# PF-153：只为显式自动档补上桌面 UA 的移动设备。保留引擎标记兜底，不重新探测或覆盖手选。
	if (OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("android") or OS.has_feature("ios")
			or not MemTier.mobile_family(MemTier.info).is_empty()):
		return "mid"
	return "high"


## PF-185：1080P 下极高档到不了 60 帧的电脑显卡，以 GTX 1050 Ti 实测为准往下收，比它强一倍以上的不算。只有「自动」看它，手选的不动
static func _modest_card(card: String) -> bool:
	var re := RegEx.create_from_string("(?i)GTX (9[56]0|10[56]0|16[35]0)|GT 1030|GeForce MX|Intel\\(R\\) (U?HD|Iris)|Radeon RX (4[67]0|5[5-8]0)\\b|Radeon(\\(TM\\))? (Vega|Graphics)|Vega \\d+ Graphics")
	return re.search(card) != null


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


## PF-115：按玩家的选择判断，自动解析出的具体档位仍允许收放。
static func dynamic_allowed() -> bool:
	return _id.is_empty() or _id == AUTO


static func value(key: String, fallback: Variant) -> Variant:
	# 保留来源脚本的默认值和对照开关，尤其是 PF-92、PF-93。
	if baseline:
		return fallback
	# 兼容低档只关日光投影，仍保留光照、人物和界面，普通包低档的阴影不变。
	if _frame.compat and key == "shadow" and effective() == "low":
		return 0
	return _items.get(key, _preset.get(key, fallback))


## 低档上限不抬高地图自己的邻格范围。低内存自动选低档，手选中高档仍沿用平台值和原有内存保护。
static func dk_limits(tier: int, mirror_m: float) -> Dictionary:
	var limits: Dictionary = DK_PLATFORM[clampi(tier, 0, 2)].duplicate()
	limits["dust_distance"] = 900.0
	limits["mirror"] = mirror_m
	limits["compact"] = bool(value("dk_compact", false))
	if limits["compact"]:
		limits.merge({"chips": 48, "dust": 130, "big": 6, "per_frame": 40, "distance": 150.0,
			"dust_distance": 150.0, "mirror": minf(mirror_m, 500.0), "budget": 1200}, true)
	return limits


static func select_preset(host: Node, id: String) -> bool:
	if baseline or not is_instance_valid(host) or not _available(id) or (PC_ONLY.has(id) and not ultra_visible(host)):
		return false
	_id = id
	_preset = _preset_of(id)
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
		return int(item) if FPS_CHOICES.has(int(item)) else _default_fps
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
	var err: Error = cfg.save(_config_path())
	if err != OK:
		push_warning("画质配置保存失败：%s" % error_string(err))


## 切关后补回关卡表现；首次接入时也恢复已存的视口设置。
static func apply(level_node: Node, host: Node = null) -> void:
	apply_frames()
	if baseline:
		return
	# 关卡退树会留下硬阴影或项目默认滤波。回到移动房间大厅时，即使未选档或档位没变，
	# 也要在首帧前恢复开机的日影滤波，否则学院材质会重新链接；不重设玩家的其他画质项。
	if is_instance_valid(host) and is_instance_valid(level_node) and host.get("hub") == level_node \
			and host.get("_server_room") == true and host.get("_mobile") == true and bool(value("mobile", true)):
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
	if _preset.is_empty() and _items.is_empty():
		return
	if host == null and is_instance_valid(level_node):
		host = level_node.get_tree().current_scene if level_node.is_inside_tree() else null
	if not is_instance_valid(host) or (PC_ONLY.has(_id) and not ultra_visible(host)):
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
	apply_frames()
	_apply_rendering(host, _id, _preset)
	_apply_personal_items(host)
	_apply_scene(host, level_node)
	# 关卡自带的远景开关也要跟着手选档暂停，避免切档后仍裁邻格。
	if is_instance_valid(level_node):
		var pk := level_node.get_node_or_null("PkLevel")
		if pk != null:
			pk.call("sync_map_steps")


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
		vp.msaa_3d = int(preset.get("msaa", ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0))) as Viewport.MSAA
		vp.scaling_3d_mode = int(preset.get("upscale", ProjectSettings.get_setting("rendering/scaling_3d/mode", 0))) as Viewport.Scaling3DMode
		RenderingServer.directional_soft_shadow_filter_set_quality(int(ProjectSettings.get_setting(
				"rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)) as RenderingServer.ShadowQuality)
	# 泛光最后放大用不用双三次，只有「流畅（PC）」关掉；没动过就不去碰引擎的设置
	var fine: bool = bool(preset.get("glow_fine", true))
	if fine != _glow_fine:
		_glow_fine = fine
		RenderingServer.environment_glow_set_use_bicubic_upscale(fine and int(ProjectSettings.get_setting("rendering/environment/glow/upscale_mode", 1)) > 0)
	# 无日光节点的关卡也保留 Q1 的视口图集切换。
	var project_atlas: int = int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096))
	var atlas: int = int(host.get_meta("pf84_shadow_atlas", 2048)) if mobile else project_atlas
	RenderingServer.directional_shadow_atlas_set_size(_shadow_atlas(host, atlas), true)
	# 有已保存的单项时由下一步直接写最终基准，避免先按档位重建一次渲染目标。
	if not _items.has("scale"):
		_set_scale(host, 0.0, preset)
	# 2026-12-11 用户定：帧率不随档位走（低档不再锁 30），改成单独的「fps」项，见 _apply_item


static func _apply_personal_items(host: Node) -> void:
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
	# 池和已有邻格实例在重进时重建，距离及每帧发射量、调度预算随面板即时更新。
	if is_instance_valid(level):
		var dk := level.get("dk") as Node
		if is_instance_valid(dk) and dk.has_method("apply_quality"):
			dk.call("apply_quality")
	var shadow: Variant = value("shadow", null)
	if shadow != null:
		_set_shadow(host, level, int(shadow))
	var glow: Variant = value("glow", null)
	if glow != null:
		_set_glow(host, bool(glow))
	var debris: Variant = value("debris_lite", null)
	if debris != null:
		_set_debris_lite(host, level, bool(debris))
	var env := _env(host)
	if env != null:
		fit_screen_fx(env)
	_set_leaf_shade(level)


## 单项来自面板，切关重放时走上面的场景入口，避免每次进图写磁盘。
static func set_item(host: Node, level: Node, key: String, item: Variant) -> void:
	if not ITEM_TYPES.has(key) or typeof(item) != int(ITEM_TYPES[key]):
		return
	# 锁定时忽略调试面板或旧界面的超限请求，不能把它存成已选值。
	if key == "fps" and (_frame.compat or not FPS_CHOICES.has(int(item))):
		apply_frames()
		return
	item = _validated_item(key, item)
	if not baseline:
		_items[key] = item
		_save()
	_apply_item(host, level, key, item)


static func _apply_item(host: Node, level: Node, key: String, item: Variant) -> void:
	match key:
		"fps": _frame.apply_cap(int(item), false)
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
	var px := int(value("shadow_px", 0))
	if px > 0:
		return px
	# 总开关与单项对照需共用PF-84 的取值。
	if not MemTier.low_mem or PerfFlags.baseline("PF-84", _args):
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


## PF-115：同一张图的本地与联机节点继承同一声明。没声明时要记住降档前的原值。
static func _shadow_range(level: Node, sun: DirectionalLight3D) -> Vector2:
	var declared: Variant = level.get("quality_shadow_m")
	if declared is Vector2:
		return declared
	# 联机包装层可能只转出日光。仅向本关内直接挂灯的节点取声明，避免把大厅或其他场景的距离套进来。
	var source := sun.get_parent()
	if source != null and source != level and level.is_ancestor_of(source):
		var inner: Variant = source.get("quality_shadow_m")
		if inner is Vector2:
			return inner
	if not sun.has_meta("q_shadow_m"):
		sun.set_meta("q_shadow_m", sun.directional_shadow_max_distance)
	return Vector2.ONE * float(sun.get_meta("q_shadow_m"))


## 首次降档可能早于进图补档。距离、级联和开关一起按最新基准合成，回升不能强开阴影。
static func set_dynamic_shadow(sun: DirectionalLight3D, k: float, cut: bool = false) -> void:
	if not is_instance_valid(sun):
		return
	if not sun.has_meta("q_shadow_m"):
		sun.set_meta("q_shadow_m", sun.directional_shadow_max_distance)
	if not sun.has_meta("q_shadow_base"):
		sun.set_meta("q_shadow_base", sun.directional_shadow_max_distance)
		sun.set_meta("q_shadow_mode", sun.directional_shadow_mode)
		sun.set_meta("q_shadow_on", sun.shadow_enabled)
	sun.set_meta("q_shadow_k", clampf(k, 0.0, 1.0))
	sun.set_meta("q_shadow_cut", cut)
	_compose_shadow(sun)


static func _compose_shadow(sun: DirectionalLight3D) -> void:
	var k := float(sun.get_meta("q_shadow_k", 1.0)) if dynamic_allowed() else 1.0
	var full := dynamic_allowed() and RenderingServer.get_current_rendering_method() != "gl_compatibility"
	var mode := int(sun.get_meta("q_shadow_mode"))
	# 兼容渲染器切级联或开关会重编材质，桌面也只能从四级降到两级。
	if full and k < 1.0 and mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS:
		mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var enabled := bool(sun.get_meta("q_shadow_on")) and not (full and bool(sun.get_meta("q_shadow_cut", false)))
	if sun.shadow_enabled != enabled:
		sun.shadow_enabled = enabled
	if sun.directional_shadow_mode != mode:
		sun.directional_shadow_mode = mode as DirectionalLight3D.ShadowMode
	sun.directional_shadow_max_distance = float(sun.get_meta("q_shadow_base")) * k


## 阴影级别：0 关 / 1 低 / 2 中 / 3 高 / 4 极高（SHADOWS）
static func _set_shadow(host: Node, level: Node, idx: int) -> void:
	idx = clampi(idx, 0, SHADOWS.size() - 1)
	host.set_meta("debug_quality_shadow", idx)
	var sun := sun_of(level)
	if sun == null:
		return
	sun.set_meta("q_shadow_on", idx > 0)
	if idx == 0:
		sun.shadow_enabled = false
		return
	var r := _shadow_range(level, sun)
	var atlas := int(host.get_meta("pf84_shadow_atlas", 2048))
	match idx:
		1, 2:
			sun.set_meta("q_shadow_mode", DirectionalLight3D.SHADOW_ORTHOGONAL)
			sun.set_meta("q_shadow_base", r.x)
			if idx == 1:
				atlas = 1024
				# PF-182：弱显卡手机的低档只照近处，远处街具不再进阴影图，近处的影子反而更实
				if _weak_phone() and not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args()):
					sun.set_meta("q_shadow_base", minf(r.x, float(value("shadow_m", LITE_SHADOW_M))))
		3:
			sun.set_meta("q_shadow_mode", DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
			sun.set_meta("q_shadow_base", minf((r.x + r.y) * 0.5, float(value("shadow_far", r.y))))
		_:
			sun.set_meta("q_shadow_mode", DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
			sun.set_meta("q_shadow_base", minf(r.y, float(value("shadow_far", r.y))))
			# 三渲二开着时它要 8192 的硬阴影图（cel_mode.gd），否则用工程设置
			var cel := cel_node(host)
			atlas = 8192 if cel != null and int(cel.call("cur_level")) >= 1 else \
					int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096))
	# 两级时近的那级管多远（占总距离几成）。关卡写的是给四级用的，两级照搬的话近处清楚的范围太小
	if not sun.has_meta("q_shadow_split"):
		sun.set_meta("q_shadow_split", sun.directional_shadow_split_1)
	sun.directional_shadow_split_1 = float(value("shadow_split", sun.get_meta("q_shadow_split")))
	_compose_shadow(sun)
	RenderingServer.directional_shadow_atlas_set_size(_shadow_atlas(host, atlas), true)


const LITE_SHADOW_M := 48.0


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
		env.set_meta("q_glow_base", on)
		set_dynamic_glow(env, bool(env.get_meta("q_glow_cut", false)))


## 桌面稳帧回升也不能重开玩家或低内存档关掉的辉光。
static func set_dynamic_glow(env: Environment, cut: bool) -> void:
	if not env.has_meta("q_glow_base"):
		env.set_meta("q_glow_base", env.glow_enabled)
	env.set_meta("q_glow_cut", cut)
	env.glow_enabled = bool(env.get_meta("q_glow_base")) and not MemTier.glow_off() and not (cut and dynamic_allowed())


## PF-185：树叶投影画几成。只在涩谷的叶子材质上有这一项，没有的材质不受影响
static func _set_leaf_shade(level: Node) -> void:
	var k := float(value("leaf_shade", 1.0))
	if not is_instance_valid(level) or (k >= 1.0 and not level.has_meta("q_leaf_shade")):
		return
	level.set_meta("q_leaf_shade", k)
	var done := {}
	for n: Node in level.find_children("*", "GeometryInstance3D", true, false):
		var mat := (n as GeometryInstance3D).material_override as ShaderMaterial
		if mat == null or done.has(mat):
			continue
		done[mat] = true
		if mat.shader != null and mat.shader.resource_path.get_file() == "mc_leaf.gdshader":
			mat.set_shader_parameter("shade_keep", k)


## PF-185：屏幕反射、屏幕遮蔽按档位开关。场景自己开着什么记在环境上，换回极高档时照原样打开
static func fit_screen_fx(env: Environment) -> void:
	for key: String in ["ssr", "ssao"]:
		if not env.has_meta("q_" + key):
			env.set_meta("q_" + key, bool(env.get(key + "_enabled")))
		var want := bool(env.get_meta("q_" + key)) and bool(value(key, true))
		if bool(env.get(key + "_enabled")) != want:
			env.set(key + "_enabled", want)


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


## PF-115：基准跟着视口，只有第一次降档前才允许从未接管的桌面视口取默认值。
static func set_scale_base(vp: Viewport, base: float) -> void:
	vp.set_meta("q_scale_base", base)
	var k := float(vp.get_meta("q_scale_k", 1.0)) if dynamic_allowed() else 1.0
	# 延续原稳帧下限，但不能把更低的单项上调。
	vp.scaling_3d_scale = maxf(base * k, minf(0.25, base))


static func set_dynamic_scale(vp: Viewport, k: float) -> void:
	vp.set_meta("q_scale_k", clampf(k, 0.0, 1.0))
	set_scale_base(vp, float(vp.get_meta("q_scale_base", vp.scaling_3d_scale)))


## 3D 分辨率单项：0 = 随档位（手机档按窗口自适应），其余为固定比例
static func _set_scale(host: Node, scale: float, preset: Dictionary = _preset) -> void:
	var vp: Viewport = host.get_viewport()
	# 单项切回随档后窗口回调仍需认低档的固定比例，预览则用临时档位。
	var base := scale if scale > 0.0 else float(preset.get("scale", 0.0))
	if base > 0.0:
		host.set_meta("debug_quality_scale", base)
		set_scale_base(vp, base)
		return
	host.remove_meta("debug_quality_scale")
	if host.has_method("_fit_3d_scale") and bool(preset.get("mobile", true)):
		host.call("_fit_3d_scale")
	else:
		set_scale_base(vp, float(ProjectSettings.get_setting("rendering/scaling_3d/scale", 1.0)))
