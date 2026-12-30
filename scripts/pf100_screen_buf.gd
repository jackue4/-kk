extends Node
## PF-100：开机预热完以后放掉主视口的「读屏缓冲」（兼容渲染器 / 网页）。
## 为什么：开机预热（warmup.gd）会把读屏类着色器都画一遍 —— 2D 的冲击帧 / 漫画帧（impact_warp、manga_frame、speed_blur，
## 读 SCREEN_TEXTURE）和 3D 的空间波动、气泡、神识环（aura_warp、space_wave、qi_bubble、shenshi_ring）。引擎第一次遇到它们时
## 按需建读屏缓冲，之后一直留着（PF-84 卡第 5 节：DPR 2 下 2D 约 4.2 MB（画布大小、带 mip）+ 3D 约 6.3 MB（3D 内部尺寸，颜色 + 深度））。
## 主城里平时不放这些效果，这两块缓冲白占显存，网页上算浏览器进程内存（iPhone 丢上下文的风险项）。
##
## 引擎里（../godot-engine/source/godot-4.7.2，只读核对过）：
##   · 3D 读屏缓冲在 RenderSceneBuffersGLES3::check_backbuffer 里按需建；只有 configure() → free_render_buffer_data() 会放。
##     configure 由 RendererViewport::_configure_3d_render_buffers 调。viewport_set_texture_mipmap_bias 没有「值没变就返回」的判断，
##     按原值重设一次就会重配：放掉 3D 读屏缓冲，内部缓冲 / 辉光链下一帧按原尺寸重建（画面不变）。
##   · 2D 读屏缓冲是渲染目标的一部分（TextureStorage::_create_render_target_backbuffer），只有 _clear_render_target 会放；
##     能从脚本触发它、又不改任何设置的只有改尺寸（render_target_set_size，尺寸没变会直接返回）。所以把主视口在渲染服务器里的尺寸
##     高 +1 再改回原值：两次调用在同一帧里连着做，中间没有绘制，画面不变；场景侧的 Viewport 不知道（不发 size_changed，界面不重排）。
##     这条路和玩家拖窗口大小是同一条代码路径（渲染目标重建 + 场景缓冲重配），顺带把 3D 那块也放了。
##   · 代价：下一次真用到读屏效果的那一帧要现建缓冲（2D 一张带 mip 的画布大小贴图；3D 颜色 + 深度各一张）。
##     性能规范单次 ≤ 4 ms，没实测前**默认关**（enabled = false），由 _tasks/perf/pf100_screenbuf_probe.gd 量；量完 ≤ 4 ms 再由主控改默认。
##
## 开关：
##   --pf100-screenbuf   打开（不改默认值时用它实测）
##   --pf100-baseline    关（旧路径：读屏缓冲不放）
##   enabled             默认值（静态变量，留给画质 / 内存档位以后从外部改；登记见任务卡报告）
## 挂接：main._boot_warm 预热结束后 add_child 一个本节点；本节点等后处理预热帧走完再放，放完自己删掉。
## 读数写在 main 的 meta「pf100_screen_buf」里，给探针看。
## 故意不写 class_name。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
static var enabled := true        # 2026-12-11 主控实测后默认开：开机放 12.9 MB 贴图显存，首次重用读屏只多 0.3 ms（PF-100 审查记录）
static var free_2d := true        # 放 2D 读屏缓冲（主视口尺寸 +1 再还原；同时会重配 3D）
static var free_3d := true        # 只放 3D 的时候走 mipmap_bias 原值重设

const WAIT_MAX := 30              # 最多等几帧 main._fx_warm 归零（后处理两层在开头几帧亮着、会读屏）

var _host: Node = null
var _n := 0


static func want() -> bool:
	var args := OS.get_cmdline_user_args()
	# 总开关与单项对照需共用PF-100 的取值。
	if PerfFlags.baseline("PF-100", args):
		return false
	if args.has("--pf100-screenbuf"):
		return true
	return enabled


## 涩谷自己的 prewarm 之后还会跑 Warm.run。等进场加载条收起再放，通用预热才不会把缓冲重建回来。
static func arm_level_release(level: Node) -> void:
	# 总开关与单项对照需共用PF-101 的取值。
	if not want() or PerfFlags.baseline("PF-101") \
			or RenderingServer.get_current_rendering_method() != "gl_compatibility" or DisplayServer.get_name() == "headless":
		return
	var host: Node = level.get_parent()
	if host == null or host != level.get_tree().current_scene or host.get("level") != level:
		return
	var level_ui: Node = host.get("level_ui")
	if level_ui == null:
		return
	var load_fx: Control = level_ui.get("_load_fx")
	var fade: ColorRect = level_ui.get("_fade")
	if load_fx == null or not load_fx.visible:
		return
	# set_loading("") 同步收起进度条，下一步才揭幕。监听一次即可，免得在游玩帧里轮询或动共用切场入口。
	load_fx.visibility_changed.connect(func() -> void:
		if load_fx.visible or not is_instance_valid(level) or level.is_queued_for_deletion():
			return
		var black: bool = fade != null and fade.is_visible_in_tree() and fade.color.a >= 1.0
		if not black:
			return
		var result: Dictionary = release(level.get_tree().root, free_2d, free_3d)
		result["cover"] = "black"
		level.set_meta(&"pf101_screen_buf", result)
	, CONNECT_ONE_SHOT)


func _ready() -> void:
	_host = get_parent()
	# 只在兼容渲染器上做：上面的引擎分析是 GLES3 的；Forward+（桌面）的缓冲管理不同，不碰
	if not want() or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		set_process(false)      # 删掉之前的这一帧也不能跑 _process
		queue_free()
		return


func _process(_dt: float) -> void:
	_n += 1
	var fw: Variant = _host.get("_fx_warm") if is_instance_valid(_host) else null
	var busy := fw != null and int(fw) > 0
	# 后处理预热帧还亮着就再等（最多 WAIT_MAX 帧）；之后再多等 2 帧，让预热最后一帧的读屏画完
	if busy and _n < WAIT_MAX:
		return
	if _n < 3:
		return
	var r := release(get_viewport(), free_2d, free_3d)
	r["tag"] = "boot"
	r["wait_frames"] = _n
	if is_instance_valid(_host):
		_host.set_meta("pf100_screen_buf", r)
	queue_free()


## 主视口（根窗口）在渲染服务器里的尺寸。只认确定和 Window.size 相同的配置（canvas_items / disabled 拉伸、expand / ignore 比例、
## 非整数缩放）；别的配置算不准就返回 0（只放 3D，不碰尺寸，免得改错分辨率）
static func rs_size(vp: Viewport) -> Vector2i:
	var w := vp as Window
	if w == null:
		return Vector2i.ZERO
	if w.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT:
		return Vector2i.ZERO
	if w.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_INTEGER:
		return Vector2i.ZERO
	if w.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and w.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_EXPAND \
			and w.content_scale_aspect != Window.CONTENT_SCALE_ASPECT_IGNORE:
		return Vector2i.ZERO
	return w.size


## 放主视口的读屏缓冲。返回读数：调用前后的引擎贴图显存（MB，同一帧内读，内部缓冲还没重建，所以 tex_drop 比净省的多）、调用耗时、
## 走了哪条路。净省多少要隔几帧再读（探针做）
static func release(vp: Viewport, do_2d: bool, do_3d: bool) -> Dictionary:
	var r := {"ok": false, "path": "none"}
	if vp == null:
		return r
	var rid := vp.get_viewport_rid()
	var tex0 := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	var t0 := Time.get_ticks_usec()
	var sz := rs_size(vp) if do_2d else Vector2i.ZERO
	if sz.x > 1 and sz.y > 1:
		# 尺寸 +1 再还原：渲染目标（含 2D 读屏缓冲）重建、场景缓冲重配（含 3D 读屏缓冲）
		RenderingServer.viewport_set_size(rid, sz.x, sz.y + 1)
		RenderingServer.viewport_set_size(rid, sz.x, sz.y)
		r["path"] = "size_flip"
		r["size"] = "%dx%d" % [sz.x, sz.y]
		r["ok"] = true
	elif do_3d:
		# 只重配场景缓冲：mipmap 偏移按原值重设（引擎不判相等，必定重配）
		RenderingServer.viewport_set_texture_mipmap_bias(rid, vp.texture_mipmap_bias)
		r["path"] = "mipmap_bias"
		r["ok"] = true
	r["call_ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	r["tex_before_mb"] = tex0 / 1048576.0
	r["tex_after_mb"] = Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	return r
