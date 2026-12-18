extends RefCounted
## 调试面板的画质档位切换（PF-58 第 4 轮，仅供编辑器及内部调试包）。
## 全局开关就是主场景的 `_mobile`（main.gd 开机按「触屏或网页」定），关卡进场时从它取 `mobile`，
## 所以改它之后再进图，各关卡就按新档位建；运行时能改的开关这里立即改，供主场景和特效读取。
##
## 档位开关盘点：
## | 开关 | 手机档 | 桌面档 | 何时生效 |
## | Vfx.lite（特效数量减半、line_sparks 等） | true | false | 立即 |
## | Vfx.lights（动态灯光） | false | true | 立即（已经建好的灯不补） |
## | 3D 抗锯齿 MSAA | 关 | 工程设置（2x） | 立即 |
## | 3D 渲染分辨率 | 按 720 线缩放（_fit_3d_scale） | 1.0 | 立即，窗口变化时跟随 |
## | 平行光软阴影质量 / 阴影图 | 最低 / 2048 | 工程设置 | 立即 |
## | 网页设备像素比封顶（PF-09a） | 2 | 不封顶 | 立即（只网页） |
## | 涩谷日光阴影正交 80 m / 4 级 380 m | ✓ | ✓ | 立即（city_level_env 的 sun） |
## | 涩谷城市 / 碎块 mobile（爆点反馈碎块数、碎块抽样上限） | ✓ | ✓ | 立即 |
## | 涩谷碎块池 240 / 96、尘池、楼体远景减量（PF-52c）、树分档、路面漆远距、天空辐射图 | | | 重进涩谷 |
## | 主场景背景虚化 / 全屏模糊（LINES / BLUR） | | | 重启游戏（开机时建） |
## | 渲染器（forward_plus / gl_compatibility） | | | 只能命令行 --rendering-method；网页只有兼容渲染器 |

## 当前档位的一行说明（性能页标题、[yqd-city] 读数共用），截图对比时不混
static func label(tree: SceneTree) -> String:
	var host := tree.current_scene if tree != null else null
	var mobile := bool(host.get("_mobile")) if host != null and host.get("_mobile") != null else Vfx.lite
	return "%s · %s%s" % ["手机档" if mobile else "桌面档", RenderingServer.get_current_rendering_method(),
			" · 网页" if OS.has_feature("web") else ""]


static func is_mobile(host: Node) -> bool:
	return bool(host.get("_mobile")) if host != null and host.get("_mobile") != null else Vfx.lite


## 切档：改全局开关和能立即生效的开关。level 为当前关卡（可空），按它有的节点改阴影和城市档位
static func apply(host: Node, level: Node, mobile: bool) -> void:
	if host == null:
		return
	# 切预设恢复档位建议值，分辨率和 MSAA 仍可在下方单独覆盖。
	host.remove_meta("debug_quality_scale")
	host.remove_meta("debug_quality_msaa")
	host.set("_mobile", mobile)
	Vfx.lite = mobile
	Vfx.lights = not mobile
	var vp := host.get_viewport()
	var window := host.get_window()
	var fit := Callable(host, "_fit_3d_scale")
	if mobile:
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		if host.has_method("_fit_3d_scale"):
			host.call("_fit_3d_scale")
			if not window.size_changed.is_connected(fit):
				window.size_changed.connect(fit)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
		RenderingServer.directional_shadow_atlas_set_size(int(host.get_meta("pf84_shadow_atlas", 2048)), true)
	else:
		if window.size_changed.is_connected(fit):
			window.size_changed.disconnect(fit)
		vp.msaa_3d = int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0)) as Viewport.MSAA
		vp.scaling_3d_mode = int(ProjectSettings.get_setting("rendering/scaling_3d/mode", 0)) as Viewport.Scaling3DMode
		vp.scaling_3d_scale = float(ProjectSettings.get_setting("rendering/scaling_3d/scale", 1.0))
		RenderingServer.directional_soft_shadow_filter_set_quality(
				int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2)) as RenderingServer.ShadowQuality)
		RenderingServer.directional_shadow_atlas_set_size(
				int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 4096)), true)
	if OS.has_feature("web"):
		# 低内存档和命令行的像素比限制仍优先于面板档位。
		var original_cap := float(host.get_meta("pf84_dpr_cap", 2.0))
		var dpr_cap := original_cap if mobile or original_cap < 2.0 or Array(OS.get_cmdline_user_args()).any(
				func(arg: String) -> bool: return arg.begins_with("--dpr-cap=")) else 16.0
		JavaScriptBridge.eval("window.__dprCap=%f;" % dpr_cap, true)
	if level == null:
		return
	if level.get("mobile") != null:
		level.set("mobile", mobile)
	var sun := level.get("sun") as DirectionalLight3D
	if sun != null and level.has_method("dx_city_blast"):
		# 涩谷的日光档（city_level_env.gd 进图时按 mobile 定）
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if mobile else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 80.0 if mobile else 380.0
	var world := level.get("world") as Node
	if world != null and world.get("mobile") != null:
		world.set("mobile", mobile)
		var debris := world.get("debris") as Node
		if debris != null and debris.get("mobile") != null:
			debris.set("mobile", mobile)


static func set_render_scale(host: Node, scale: float) -> void:
	var vp := host.get_viewport()
	if scale > 0.0:
		# 写到主视口以便当前帧起使用，主场景的窗口回调会保留显式比例。
		host.set_meta("debug_quality_scale", scale)
		vp.scaling_3d_scale = scale
	else:
		host.remove_meta("debug_quality_scale")
		if is_mobile(host) and host.has_method("_fit_3d_scale"):
			host.call("_fit_3d_scale")
		else:
			vp.scaling_3d_scale = float(ProjectSettings.get_setting("rendering/scaling_3d/scale", 1.0))


static func set_msaa(host: Node, value: Viewport.MSAA) -> void:
	# 持有明确选择，普通关卡建好后可恢复视口参数。
	host.set_meta("debug_quality_msaa", value)
	host.get_viewport().msaa_3d = value


static func set_fps_cap(value: int) -> void:
	# 引擎属性在游戏运行中读取，包含 0 表示跟随平台原本的刷新限制。
	Engine.max_fps = maxi(0, value)
