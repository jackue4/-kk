extends Node
## PF-107 四图 + 大厅统一测量路线（2026-12-16）。涩谷原有的 --city-web-perf 只能测涩谷，另三张图没有同口径读数，
## 这里用同一套机位、同一套字段跑全部地图，客户端优化各卡改前 / 改后都用它对照。
## 由 main.gd 自检表按 `-- --map-route[=图,图]` 建本节点，原生和网页通用：
##   原生：godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -- --web-tier --quality=none --max-lv --map-route --mr-quit
##   网页：build_sim.py --with-probe 出的包才带本文件（正式包排除 _tasks/*），由 _tasks/web_probe/route_probe.py 打开。
##         网页版只有联机流程，所以连本机试玩服、经房间切图进退，测到的就是玩家真实路径；原生缺省走离线进图
## 参数：--map-route=city,nyc,sfgate,tokyo_tower（缺省四张全跑）· --mr-secs=4 每机位采样秒数 · --mr-settle=2 摆好后先等几秒
##       --mr-reveal 首个可操作帧即测，跳过大厅连续稳定判定与机位静置。--mr-first-only 每图只量第一机位，供联机预热对照。
##       --mr-early-bridge 仅在旧金山机位统计结束后跑隔离桥面，分开记录提前开战和断口处理，不能把脚本耗时算成玩家帧时。
##       --mr-room-views 只查房间实装分片和权威地图抽样，--mr-room-laps 在首窗后检查环视遗漏。
##       --mr-pf168 在普通机位统计后单测实际房间边界。--mr-pf154 同帧比对东京地面，检查后交叉计时。
##       --mr-pf158 在能操作后量一次已开剑的冷加载、实际建样与首招，不碰真实玩家。
##       --mr-ablate 在 mid 机位把关卡的每个大块轮流藏起来各采一段，看谁占帧时（只用来定位，不算成绩）
##       --mr-prepare=600 仅测量用，把本轮地图准备时限从正式的 60 秒放宽（慢机超时会被送回大厅，测不到地图）
##       --mr-pf182[=ui,fly,crowd,cast,blast] 涩谷压力场景：界面首开、高速飞行、百人同屏、百人放技能、百人拆楼（pf182_room.gd）
##       --mr-cpu 大厅和每个机位各加测一段，按脚本文件拆开每帧脚本耗时（pf182_cpu.gd）
##       --mr-soak=15 跟在 --mr-pf182 后面，同样的压力场景再循环这么多分钟，查内存是否一直涨
##       --mr-boot-cpu 开机预热期间按节点拆脚本耗时，打进日志
##       --mr-pf184gpu 每个机位数一遍各块东西送了多少面、挑大的开关交替量显卡毫秒（_tasks/perf/pf184_gpu.gd，配 --city-hour 固定太阳）
##       --mr-pf184var=<json> 定住画面换着色器写法，量分段毫秒并存图逐像素比（_tasks/perf/pf184_var.gd，要配 -d）
##       --mr-pcgpu 每个机位把画面功能逐项关掉量显卡毫秒（_tasks/perf/pf182_pc_gpu.gd，只在电脑 Forward+ 上跑）
##       --mr-ui 大厅和近处机位各查一次，界面的绘制次数是谁画的（pf182_ui.gd，只在电脑上跑）
##       --mr-pf184ui[=页] 大厅里每个界面开两遍、切页、关掉，逐帧记卡顿；--mr-pf184city[=页] 同样的事在涩谷里做（_tasks/perf/pf184_ui.gd）
##       --mr-pf185soak=<分钟> 一边打怪一边改窗口、最小化、换画质档，找单独渲染线程会不会崩（_tasks/perf/pf185_soak.gd）
##       --mr-pf185ev=<次数> 单次事件（来一个对手、来一只怪）那几帧各多花多少毫秒（_tasks/perf/pf185_events.gd）
##       --mr-pf185=<walk,town,cross,ring,coast,jet,sword,mobs> 走固定路线：走路、开车、飞行、打怪（_tasks/perf/pf185_route.gd）
##       --mr-pf184fight[=self,boss,all] 单机涩谷：主角首次放招、首领战、首领叠百人叠拆楼（_tasks/perf/pf184_fight.gd）
##       --mr-fixed-spot 单机涩谷改用固定出生点，前后截图对得上
##       --mr-rounds=2 每张图进几次（第 2 次起是热进）· --mr-shot 每机位存图（只原生）· --mr-quit 跑完退出（只原生）
## 每段打印一行 `PFROUTE <段名> {json}`，网页上同时写 window.__pfRoute = {segs: [...], done: bool}。
## Boss 和刷怪导演保持原样，只关自动开打，避免机位读数被登场演出打断。

const LEVELS: Array[String] = ["city", "nyc", "sfgate", "tokyo_tower"]
const MIB := 1048576.0
## [段名, 相对出生点的高度（0 = 站在地上）, 俯角, 镜头距离]。朝向一律用出生朝向，四图同口径
const VIEWS := [["near", 0.0, -0.02, 9.0], ["mid", 90.0, -0.5, 12.0], ["far", 200.0, -0.42, 12.0]]

var m: Node = null      # main.gd
var arg := ""           # --map-route= 后面的图名
var _t0 := 0
var _prev := 0
var _ft := PackedFloat64Array()
var _dc := PackedFloat64Array()
var _pr := PackedFloat64Array()
var _rec := false
var _entry := false
var _black := PackedFloat64Array()
var _black_ms := 0.0
var _static_max := 0.0
var _entry_at := 0
var _gaps: Array = []      # 进图时每个长帧：[开始后多少毫秒, 这一帧多长, 当时加载页写着什么]
var _eye: Camera3D = null     # 高处机位用独立镜头。联机时挪角色会被服务端位置校验拉回，机位就不准了
var _reveal := false
var _room := false            # 走联机房间切图

# 仅在分段复测时记录持续黑幕下的真实绘制。沿用原相机与预热，不强制绘制或等待 GPU。
const EntryGate := preload("res://scripts/net_v2/scene_gate.gd")
const EntryPacks := preload("res://scripts/content/content.gd")
var _timed := false
var _entry_pack := ""
var _warm_stats: Dictionary
var _sweeping := false


func _timing_mark(key: String) -> void:
	JavaScriptBridge.eval("window.__pf149Mark?.(" + JSON.stringify(key) + ")", true)


func _entry_progress(pack: String, stage: int, _done: int, _total: int) -> void:
	if pack == _entry_pack and stage == EntryPacks.Stage.READY:
		_timing_mark("content")


func _begin_timing(target: String) -> void:
	_timed = OS.has_feature("web") and OS.get_cmdline_user_args().has("--mr-entry-timing")
	if not _timed:
		return
	_sweeping = false
	_warm_stats = {"frames": 0, "draws": 0, "prims": 0, "sweep_frames": 0}
	_entry_pack = str(EntryGate.MAP_PACKS.get(target, ""))
	# 扩城分片可能晚于核心返回，组合票齐备才算内容就绪，不能把其余下载算进建场。
	if _room and target == "city" and not EntryPacks.room_city_views(OS.get_cmdline_user_args()).is_empty():
		_entry_pack = EntryPacks.CITY_ROOM
	var packs := get_tree().root.get_node("Content")
	packs.connect("progress", _entry_progress)
	JavaScriptBridge.eval("window.__pf149Begin?.(" + JSON.stringify(target) + ")", true)
	if packs.call("is_ready", _entry_pack):
		_timing_mark("content")


func _timing_frame() -> void:
	if not bool(m.get("_room_warming")):
		return
	if _warm_stats.frames == 0:
		_timing_mark("warm")
	_warm_stats.frames += 1
	_warm_stats.draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_warm_stats.prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	# Warm._sweep 使用唯一的 110 度临时相机，六个水平面和上、下方向各两帧。
	var eye := get_viewport().get_camera_3d()
	var sweeping := eye != null and is_equal_approx(eye.fov, 110.0)
	if sweeping != _sweeping:
		_timing_mark("sweep_start" if sweeping else "sweep_end")
		_sweeping = sweeping
	if sweeping:
		_warm_stats.sweep_frames += 1


func _ready() -> void:
	if get_tree().root.has_meta("pf_map_route"):
		return
	get_tree().root.set_meta("pf_map_route", true)
	process_priority = 1000
	if m == null:
		m = get_parent()
	_split_begin()
	if OS.get_cmdline_user_args().has("--pf184-long"):
		(load("res://_tasks/perf/pf184_long.gd") as GDScript).call("attach", get_tree())
	if OS.get_cmdline_user_args().has("--mr-boot-cpu"):
		_boot_cpu.call_deferred()
	_run.call_deferred()


# 开机预热时谁占着每一帧：四秒一段，连量六段，直接打进日志
func _boot_cpu() -> void:
	for i in 6:
		var sent := [0.0, 0, 0]
		var before := func() -> void: sent[2] = Time.get_ticks_usec()
		var after := func() -> void:
			sent[0] += float(Time.get_ticks_usec() - int(sent[2])) / 1000.0
			sent[1] += 1
		RenderingServer.frame_pre_draw.connect(before)
		RenderingServer.frame_post_draw.connect(after)
		var t := Time.get_ticks_msec()
		var d: Dictionary = await (load("res://_tasks/sim_test/pf182_cpu.gd") as GDScript).call("run", get_tree(), 4.0)
		RenderingServer.frame_pre_draw.disconnect(before)
		RenderingServer.frame_post_draw.disconnect(after)
		print("[perf] BOOTCPU 段%d %d 帧 %d ms｜脚本每帧 %.1f｜画 %d 次共 %.0f ms｜%s｜长 %s" % [i, d.frames, Time.get_ticks_msec() - t, d.ms_per_frame,
				sent[1], sent[0], str((d.top as Array).slice(0, 7)), str((d.spikes as Array).slice(0, 8))])


func _argf(prefix: String, dflt: float) -> float:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return float(a.trim_prefix(prefix))
	return dflt


# PF-182 把一帧拆成脚本、提交绘制和其余三份。其余包含物理、等显卡、等垂直同步和浏览器自己的开销。
# 每帧只记几个时间戳，采样窗口外直接返回。桌面另记显卡用时，网页取不到。
class FrameStart extends Node:
	var at := 0

	func _process(_dt: float) -> void:
		at = Time.get_ticks_usec()


var _first: FrameStart
var _draw_at := 0
var _script_ms := PackedFloat64Array()
var _draw_ms := PackedFloat64Array()
var _phys_ms := PackedFloat64Array()
var _gpu_ms := PackedFloat64Array()
var _measure_gpu := false


func _split_begin() -> void:
	_first = FrameStart.new()
	_first.process_priority = -1000000
	_first.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_first)
	RenderingServer.frame_pre_draw.connect(func() -> void: _draw_at = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void:
		if _rec and _draw_at > 0:
			_draw_ms.append(float(Time.get_ticks_usec() - _draw_at) / 1000.0))
	_measure_gpu = not OS.has_feature("web") and OS.get_cmdline_user_args().has("--mr-gpu")
	if _measure_gpu:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func _split_frame() -> void:
	_script_ms.append(float(Time.get_ticks_usec() - _first.at) / 1000.0)
	_phys_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	if _measure_gpu:
		_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))


func _split_report(d: Dictionary) -> void:
	d["script"] = _stats(_script_ms)
	d["draw_cpu"] = _stats(_draw_ms)
	d["physics"] = _stats(_phys_ms)
	if _measure_gpu:
		d["gpu"] = _stats(_gpu_ms)


func _arg_of(prefix: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a
	return ""


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := float(now - _prev) / 1000.0
	var first := _prev == 0
	_prev = now
	if first:
		return
	if _entry:
		if _timed:
			_timing_frame()
		_static_max = maxf(_static_max, float(OS.get_static_memory_usage()) / MIB)
		if _covered():
			_black.append(ms)
			_black_ms += ms
		if ms > 120.0 and _gaps.size() < 160:
			_gaps.append([roundi(float(now - _entry_at) / 1000.0), roundi(ms), _entry_text()])
	if _rec:
		_split_frame()
		_ft.append(ms)
		_dc.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		_pr.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))


func _run() -> void:
	_t0 = Time.get_ticks_usec()
	var secs := _argf("--mr-secs=", 4.0)
	# PF-134 要量刚揭开的前六秒，稳定后再计时会漏掉首次绘制和输入恢复时的卡顿。
	_reveal = OS.get_cmdline_user_args().has("--mr-reveal")
	var first_only := OS.get_cmdline_user_args().has("--mr-first-only")
	var settle := 0.0 if _reveal else _argf("--mr-settle=", 2.0)
	var rounds := int(_argf("--mr-rounds=", 1.0))
	_room = bool(m.get("_server_room"))
	if not await _hub_ready(300.0):
		_emit("done", {"ok": false, "reason": "开机没就绪"})
		_finish()
		return
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var vs := get_viewport().get_visible_rect().size
	_emit("boot", {"web": OS.has_feature("web"), "mobile": bool(m.get("_mobile")), "renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "view": [vs.x, vs.y], "win": [get_window().size.x, get_window().size.y],
		"scale3d": get_viewport().scaling_3d_scale, "engine_ms": Time.get_ticks_msec(), "room": _room, "args": Array(OS.get_cmdline_user_args())})
	await _wait(settle)
	_emit("hub", await _sample(secs))
	# --mr-hubqab=<清单>：和 --pf182-qab= 一样轮流换设置，量的是大厅。跟 --mr-hub-only 一起用，量完就收
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--mr-hubqab="):
			var hub_done: Array[String] = []
			await (load("res://_tasks/sim_test/pf182_room.gd") as GDScript).call("_qab", self, m, m.get("hub"), null, a.trim_prefix("--mr-hubqab="), hub_done, "hub.qab.")
	if not _arg_of("--mr-pf184ui").is_empty():
		await (load("res://_tasks/perf/pf184_ui.gd") as GDScript).call("run", self, m, get_tree())
	if OS.get_cmdline_user_args().has("--mr-hub-only"):
		_emit("done", {"ok": true})
		_finish()
		return
	if OS.get_cmdline_user_args().has("--mr-geo"):
		_emit("hub.geo", await (load("res://_tasks/sim_test/pf182_geo.gd") as GDScript).call("run", get_tree()))
	if OS.get_cmdline_user_args().has("--mr-ui"):
		_emit("hub.ui", await (load("res://_tasks/sim_test/pf182_ui.gd") as GDScript).call("run", get_tree()))
	if OS.get_cmdline_user_args().has("--mr-cpu"):
		_emit("hub.cpu", await (load("res://_tasks/sim_test/pf182_cpu.gd") as GDScript).call("run", get_tree(), 6.0))
	if OS.get_cmdline_user_args().has("--mr-frames"):
		# 真机只打开设置和检查命中区域，不改用户偏好；换档与重启留在隔离自检里。
		var ph := m.get_node_or_null("Phone")
		if ph != null and ph.call("_can_open"):
			# 从真实按钮中心派发，避免只调打开函数遗漏其他 HUD 遮挡或触摸拦截。
			var center: Vector2 = (ph.get("_btn") as Rect2).get_center()
			for down: bool in [true, false]:
				var click := InputEventMouseButton.new()
				click.position = center
				click.global_position = center
				click.button_index = MOUSE_BUTTON_LEFT
				click.pressed = down
				get_viewport().push_input(click, true)
				await get_tree().process_frame
			await _wait(1.2)
		var panel: Control = ph.get("phone") if ph != null else null
		var hits: Array = []
		var home := false
		if panel != null:
			var screen := panel.get("_scr") as Control
			var buttons: Dictionary = panel.get("_hits")
			home = buttons.has("app_quality") and buttons.has("app_car") and buttons.has("d_gear")
			await _shot("phone")
			if home:
				var at := screen.get_global_transform() * (buttons["app_quality"] as Rect2).get_center()
				for down: bool in [true, false]:
					var click := InputEventMouseButton.new()
					click.position = at
					click.global_position = at
					click.button_index = MOUSE_BUTTON_LEFT
					click.pressed = down
					get_viewport().push_input(click, true)
					await get_tree().process_frame
				await _wait(0.4)
			var rects: Dictionary = panel.get("_hits")
			for key: String in rects:
				if key.begins_with("q_"):
					var center := (rects[key] as Rect2).get_center()
					if panel.call("_hit", screen.get_global_transform() * center) == key:
						hits.append(key)
			await _shot("settings")
			ph.call("close_phone")
		const FrameQuality := preload("res://scripts/quality.gd")
		_emit("settings", {"build": Engine.get_version_info().build, "cap": FrameQuality.frame_cap(),
			"compat": FrameQuality.compat_mode(), "quality": FrameQuality.current(), "shadow": FrameQuality.value("shadow", -1),
			"keys": hits, "home": home, "room_mode": ph != null and ph.get("room_mode")})
		var valid := hits.has("q_low") and hits.has("q_back") and hits.has("q_high")
		for limit: int in FrameQuality.FPS_CHOICES:
			valid = valid and (hits.has("q_fps_" + str(limit)) != FrameQuality.compat_mode())
		_emit("done", {"ok": home and valid and (not _room or ph.get("room_mode"))})
		_finish()
		return
	# 按已应用的同一时相核太阳和校舍。房间时钟可能刚校正，不能靠改时间造出相符结果。
	if OS.get_cmdline_user_args().has("--mr-pf164"):
		var first_sky: Dictionary = preload("res://_tasks/sim_test/pf164_room.gd").run(m, null, get_tree())
		_emit("hub.pf164", first_sky)
		if not first_sky.get("valid", false):
			_emit("done", {"ok": false, "reason": "学院首屏昼夜不一致"})
			_finish()
			return
	# 大厅只记已缓存项，避免为了量首屏在这里反向载入战斗脚本。
	if OS.get_cmdline_user_args().has("--mr-pf160"):
		var hub_load: Dictionary = preload("res://_tasks/sim_test/pf160_room.gd").run(m, null, get_tree())
		_emit("hub.pf160", hub_load)
		if not hub_load.get("valid", false):
			_emit("done", {"ok": false, "reason": "大厅主脚本缓存锚点缺失"})
			_finish()
			return
	await _shot("hub")
	# 缓存和音乐自检在常规机位之后进行，不能提前载入首屏要查的资源。
	if not await _media_sample("hub", null):
		_emit("done", {"ok": false, "reason": "大厅音乐或车库检查失败"})
		_finish()
		return
	var ids: Array[String] = []
	for s: String in arg.split(",", false):
		if LEVELS.has(s):
			ids.append(s)
	if ids.is_empty():
		ids = LEVELS.duplicate()
	var ok := true
	for id: String in ids:
		for r in rounds:
			var lv := await _enter(id, r)
			if lv == null:
				# 失败轮不能继续采样或被下一次进图覆盖。网页采集器只看结束段也能识别无效样本。
				_emit("done", {"ok": false, "valid": false, "failed_seg": "%s.enter%d" % [id, r + 1], "reason": _enter_failure})
				_finish()
				return
			var trace_city := id == "city" and OS.get_cmdline_user_args().has("--mr-room-views")
			# 只有首轮采机位，热进只看进图耗时和往返内存
			if r == 0:
				# 单机涩谷每次随机出生。前后对图要同一机位，这里改回地图自带的固定出生点。
				if id == "city" and OS.get_cmdline_user_args().has("--mr-fixed-spot") and lv.get("_raid_glue") != null:
					(lv.get("_raid_glue") as Object).set("spawn", Vector3.INF)
					var hero: Node3D = m.get("player")
					hero.global_position = lv.call("spawn_point")
					hero.set("velocity", Vector3.ZERO)
					await _wait(6.0)
				for v: Array in VIEWS:
					# 房间角色实际复位点与桥面出生点可不同。独立对图时用固定桥头镜头，普通路线仍跟随玩家。
					if id == "sfgate" and v[0] == "near" and OS.get_cmdline_user_args().has("--mr-bridge-eye"):
						_place(lv, 6.0, -0.17, 9.0)
					else:
						_place(lv, float(v[1]), float(v[2]), float(v[3]))
					await _wait(settle)
					var d := await _sample(secs)
					var at := get_viewport().get_camera_3d().global_position
					d["eye"] = [_round(at.x), _round(at.y), _round(at.z)]
					_emit("%s.%s" % [id, v[0]], d)
					await _shot("%s_%s" % [id, v[0]])
					if v[0] == "near" and OS.get_cmdline_user_args().has("--mr-ui"):
						_emit("%s.ui" % id, await (load("res://_tasks/sim_test/pf182_ui.gd") as GDScript).call("run", get_tree()))
					if OS.get_cmdline_user_args().has("--mr-pcgpu"):
						_emit("%s.pcgpu.%s" % [id, v[0]], await (load("res://_tasks/perf/pf182_pc_gpu.gd") as GDScript).call("run", get_tree()))
					if OS.get_cmdline_user_args().has("--mr-pf184readers"):
						_emit("%s.readers.%s" % [id, v[0]], {"rows": (load("res://_tasks/perf/pf184_tris.gd") as GDScript).call("readers", get_tree())})
					if OS.get_cmdline_user_args().has("--mr-pf184tris"):
						_emit("%s.tris.%s" % [id, v[0]], (load("res://_tasks/perf/pf184_tris.gd") as GDScript).call("run", get_tree()))
						_emit("%s.passes.%s" % [id, v[0]], await (load("res://_tasks/perf/pf184_tris.gd") as GDScript).call("passes", get_tree()))
					if OS.get_cmdline_user_args().has("--mr-pf184gpu") or OS.get_cmdline_user_args().has("--mr-pf184gpu=mat"):
						_emit("%s.gpu184.%s" % [id, v[0]], await (load("res://_tasks/perf/pf184_gpu.gd") as GDScript).call("run", get_tree()))
					for ua: String in OS.get_cmdline_user_args():
						if ua.begins_with("--mr-pf184var="):
							_emit("%s.var184.%s" % [id, v[0]], await (load("res://_tasks/perf/pf184_var.gd") as GDScript).call("run", get_tree(), lv, ua.get_slice("=", 1)))
					if OS.get_cmdline_user_args().has("--mr-geo"):
						_emit("%s.geo.%s" % [id, v[0]], await (load("res://_tasks/sim_test/pf182_geo.gd") as GDScript).call("run", get_tree()))
					# 同包对照只需首个机位，保留返厅及下一张图的完整流程。
					if first_only:
						break
					if OS.get_cmdline_user_args().has("--mr-cpu"):
						_emit("%s.cpu.%s" % [id, v[0]], await (load("res://_tasks/sim_test/pf182_cpu.gd") as GDScript).call("run", get_tree(), 6.0))
					if v[0] == "mid" and OS.get_cmdline_user_args().has("--mr-ablate"):
						await _ablate(id, lv)
				_drop_eye()
				# 同包首招会主动加载资源，取证必须放在它之前。
				if OS.get_cmdline_user_args().has("--mr-pf160"):
					var first_load: Dictionary = preload("res://_tasks/sim_test/pf160_room.gd").run(m, lv, get_tree())
					_emit(id + ".pf160", first_load)
					if not first_load.get("valid", false):
						ok = false
						break
				if id == "city" and OS.get_cmdline_user_args().has("--mr-pf158"):
					var sword: Dictionary = await preload("res://_tasks/sim_test/pf158_room.gd").run(m, lv, get_tree())
					_emit(id + ".sword", sword)
					if not sword.get("valid", false):
						ok = false
						break
				# 四十席石环材质与释放 使用隔离对象，失败必须反映在本轮结果，禁止污染常规机位的帧时。
				if id == "city" and OS.get_cmdline_user_args().has("--mr-pf166"):
					var pf166: Dictionary = await preload("res://_tasks/sim_test/pf166_room.gd").run(m, lv, get_tree())
					_emit(id + ".pf166", pf166)
					if not pf166.get("valid", false):
						ok = false
						break
				# 四十席同步帧分项重放 使用隔离对象，失败必须反映在本轮结果，禁止污染常规机位的帧时。
				if id == "city" and OS.get_cmdline_user_args().has("--mr-sv22"):
					var sv22: Dictionary = await preload("res://_tasks/sim_test/sv22_room.gd").run(m, lv, get_tree())
					_emit(id + ".sv22", sv22)
					if not sv22.get("valid", false):
						ok = false
						break
				# 触控快照只读核对 使用隔离对象，失败必须反映在本轮结果，禁止污染常规机位的帧时。
				if id == "city" and OS.get_cmdline_user_args().has("--mr-pf167"):
					var pf167: Dictionary = await preload("res://_tasks/sim_test/pf167_room.gd").run(m, lv, get_tree())
					_emit(id + ".pf167", pf167)
					if not pf167.get("valid", false):
						ok = false
						break
				# 纽约只取烘焙数据做隔离回放，三图都不得给真实房间下发测试战损。
				if id in ["city", "nyc", "sfgate"] and OS.get_cmdline_user_args().has("--mr-dk-stress"):
					var stress: Dictionary = await preload("res://_tasks/sim_test/pf159_room.gd").run(m, lv, get_tree())
					_emit(id + ".stress", stress)
					if not stress.get("valid", false):
						ok = false
						break
				if id == "city" and not _arg_of("--mr-pf184look").is_empty():
					await (load("res://_tasks/perf/pf184_look.gd") as GDScript).call("run", self, m, lv, get_tree(), _arg_of("--mr-pf184look").get_slice("=", 1))
				if id == "city" and not _arg_of("--mr-pf184city").is_empty():
					await (load("res://_tasks/perf/pf184_ui.gd") as GDScript).call("run_city", self, m, get_tree())
				if id == "city" and not _arg_of("--mr-pf185ab=").is_empty():
					await (load("res://_tasks/perf/pf185_ab.gd") as GDScript).call("run", self, m, lv, get_tree())
				if id == "city" and not _arg_of("--mr-pf185shade=").is_empty():
					await (load("res://_tasks/perf/pf185_ab.gd") as GDScript).call("shades", self, m, lv, get_tree())
				if id == "city" and not _arg_of("--mr-pf185pass=").is_empty():
					await (load("res://_tasks/perf/pf185_ab.gd") as GDScript).call("passes", self, m, lv, get_tree())
				if id == "city" and not _arg_of("--mr-pf185mat=").is_empty():
					await (load("res://_tasks/perf/pf185_ab.gd") as GDScript).call("mats", self, m, lv, get_tree())
				if id == "city" and not _arg_of("--mr-pf185soak=").is_empty():
					await (load("res://_tasks/perf/pf185_soak.gd") as GDScript).call("run", self, m, lv, get_tree())
				if id == "city" and not _arg_of("--mr-pf185ev=").is_empty():
					await (load("res://_tasks/perf/pf185_events.gd") as GDScript).call("run", self, m, lv, get_tree())
				if id == "city" and not _arg_of("--mr-pf185=").is_empty():
					await (load("res://_tasks/perf/pf185_route.gd") as GDScript).call("run", self, m, lv, get_tree())
				if id == "city" and _argf("--mr-net01=", 0.0) > 0.0:      # NET-01：手机上自己打、有人陪着打各一段
					await (load("res://_tasks/sim_test/net01_fight.gd") as GDScript).call("run", self, m, lv, get_tree(), _argf("--mr-net01=", 0.0))
				if id == "city" and not _arg_of("--mr-pf184fight").is_empty():
					await (load("res://_tasks/perf/pf184_fight.gd") as GDScript).call("run", self, m, lv, get_tree())
				# 百人、技能和破坏压力会改本地楼体，只能放在所有常规读数之后。用 load 避免改变平时的常驻脚本。
				if id == "city" and not _arg_of("--mr-pf182").is_empty():
					var heavy: Dictionary = await (load("res://_tasks/sim_test/pf182_room.gd") as GDScript).call("run", self, m, lv, get_tree())
					_emit(id + ".pf182", heavy)
					if not heavy.get("valid", false):
						ok = false
						break
					# 长时间运行查内存：同样的压力场景循环到点为止，每圈报一次对象数和显存
					var soak_end := Time.get_ticks_msec() + int(_argf("--mr-soak=", 0.0) * 60000.0)
					var lap := 0
					while Time.get_ticks_msec() < soak_end and is_instance_valid(lv):
						lap += 1
						await (load("res://_tasks/sim_test/pf182_room.gd") as GDScript).call("run", self, m, lv, get_tree())
						await _wait(3.0)
						_emit(id + ".soak", {"lap": lap, "objects": Performance.get_monitor(Performance.OBJECT_COUNT), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
								"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), "resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
								"tex_mb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MIB, 0.1), "buf_mb": snappedf(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MIB, 0.1),
								"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / MIB, 0.1)})
				# 早开战重放会集中创建及释放桥面资源，放在普通采样之后，避免污染首窗与入图计时。
				if id == "sfgate" and OS.get_cmdline_user_args().has("--mr-early-bridge"):
					_place(lv, 6.0, -0.17, 9.0)
					var early: Dictionary = await preload("res://_tasks/sim_test/pf157_room.gd").run(lv, get_tree())
					_drop_eye()
					_emit(id + ".early_bridge", early)
					if not early.get("valid", false):
						ok = false
						break
				if id in ["city", "sfgate"] and OS.get_cmdline_user_args().has("--mr-materials"):
					var probe := await _asset_probe(id)
					_emit(id + ".materials", probe)
					if not probe.valid:
						ok = false
						break
				# 同帧双视口的开销不能混入正常机位；单独汇报采样是否有效和候选是否等画质。
				if id == "tokyo_tower" and OS.get_cmdline_user_args().has("--mr-pf154"):
					var ground: Dictionary = await preload("res://_tasks/sim_test/pf154_room.gd").run(lv, get_tree(), _sample, _shot)
					_emit(id + ".ground", ground)
					if not ground.get("valid", false):
						ok = false
						break
				if id in ["sfgate", "nyc", "tokyo_tower"] and OS.get_cmdline_user_args().has("--mr-pf168"):
					var edge: Dictionary = await preload("res://_tasks/sim_test/pf168_room.gd").run(id, lv, get_tree(), _sample, _shot)
					_emit(id + ".edge", edge)
					if not edge.get("valid", false):
						ok = false
						break
			if trace_city:
				var view_probe := _room_views(lv)
				_emit("city.views" + str(r + 1), view_probe)
				if not view_probe.valid:
					ok = false
					break
				if OS.get_cmdline_user_args().has("--mr-room-laps") and not await _room_laps(lv):
					ok = false
					break
			# 故障用例与常规计时分开。失败必须反映在整轮结果里，不能被下一轮返场覆盖。
			if id == "city" and r == 0 and OS.get_cmdline_user_args().has("--mr-reopen"):
				var result := await _verify_city_reopen(lv)
				_emit("city.reopen", result)
				if not result.valid:
					ok = false
					break
			if not await _media_sample(id + ".in" + str(r + 1), lv):
				ok = false
				break
			if id == "city" and r == 0 and OS.get_cmdline_user_args().has("--mr-recover"):
				var recovery := await _verify_recovery()
				# 房间恢复可能替换视图。不能只看恢复代次，实际挂载模块也必须还在。
				if trace_city and recovery.valid:
					recovery["views"] = _room_views(m.get("level"))
					recovery["valid"] = recovery.views.valid
				_emit("city.recovered", recovery)
				if not recovery.valid:
					ok = false
					break
			# 仅隔离的缓存往返自检等待本轮真实撤离。普通实房仍在这里结束，绝不伪发返厅。
			var need_gate := _room and id in ["sfgate", "tokyo_tower"]
			if need_gate and not OS.get_cmdline_user_args().has("--mr-pf165-roundtrip"):
				# 这两张图在房间里只能撤离结算后离开，服务端会拒绝直接返厅。量到这里为止，后面的图由探针重开页面再跑
				_emit("done", {"ok": true, "total_ms": _round(float(Time.get_ticks_usec() - _t0) / 1000.0), "mem": _mem()})
				return
			var old_view: WeakRef = weakref(m.get("level")) if trace_city else null
			if not need_gate:
				m.call("_return_to_hall")
			if not await _hub_ready(120.0):
				ok = false
				break
			await _wait(settle)
			# 开机那段大厅混着首编着色器，回来这段才是大厅稳态
			_emit("%s.back%d" % [id, r + 1], await _sample(secs))
			# 切图可能留下上一关的环境，复用首屏规则再检查一次。
			if OS.get_cmdline_user_args().has("--mr-pf164"):
				var back_sky: Dictionary = preload("res://_tasks/sim_test/pf164_room.gd").run(m, null, get_tree())
				_emit("%s.pf164_%d" % [id, r + 1], back_sky)
				# 时钟和灯光状态正确仍可能画出旧字形的色块。只在显式截图轮保存前两次回厅的实际画面。
				if id in ["city", "nyc"] and r < 2 and OS.get_cmdline_user_args().has("--mr-web-shot"):
					await _shot("%s_hub%d" % [id, r + 1])
				if not back_sky.get("valid", false):
					ok = false
					break
			if not await _media_sample(id + ".out" + str(r + 1), null):
				ok = false
				break
			# 纽约观光可直接回厅。另两图须实战撤离，不能靠试验脚本假造回执。
			if id == "nyc" and r == 0 and OS.get_cmdline_user_args().has("--mr-pf168"):
				var left: Dictionary = preload("res://_tasks/sim_test/pf168_room.gd").released()
				_emit("nyc.released", left)
				if not left.get("valid", false):
					ok = false
					break
			if trace_city:
				var released := _room_views(old_view.get_ref(), true)
				_emit("city.released" + str(r + 1), released)
				if not released.valid:
					ok = false
					break
		if not ok:
			break
	_emit("done", {"ok": ok, "total_ms": _round(float(Time.get_ticks_usec() - _t0) / 1000.0), "mem": _mem()})
	_finish()


# 只读本次地图的持有者。失败时留下出错机位，不把后续空场景当作释放成功。
func _media_sample(stage: String, level: Node) -> bool:
	var args := OS.get_cmdline_user_args()
	if args.has("--mr-pf163"):
		var music: Dictionary = await preload("res://_tasks/sim_test/pf163_room.gd").run(m, level, get_tree())
		_emit(stage + ".music", music)
		if not music.get("valid", false):
			return false
	if args.has("--mr-pf165"):
		var cache: Dictionary = await preload("res://_tasks/sim_test/pf165_room.gd").run(m, level, get_tree())
		_emit(stage + ".cache", cache)
		if not cache.get("valid", false):
			return false
	return true


func _entry_text() -> String:
	var m := get_tree().current_scene
	var ui: Variant = m.get("level_ui") if m != null else null
	var t: Variant = (ui as Node).get("_loading") if is_instance_valid(ui) else null
	return str((t as Label).text) if is_instance_valid(t) and t is Label else ""


# 失败不能把人工重试或弹窗停留算进进图耗时，入口和结束段须指向同一次失败。
var _enter_failure := ""


func _enter(id: String, r: int) -> Node:
	_enter_failure = ""
	var before := _mem()
	var prepare := _argf("--mr-prepare=", 0.0)
	_black = PackedFloat64Array()
	_black_ms = 0.0
	_static_max = 0.0
	var t := Time.get_ticks_usec()
	_entry_at = t
	_gaps = []
	var gate: Node = null
	# 有些拒绝或取消不留弹窗。只记公开分类，避免下载地址和房间标识进网页日志。
	var failed := func(reason: String) -> void:
		if reason.begins_with("content:"):
			# 黑鲨上缓存事务超时和网络失败使用同一弹窗，探针只提取固定错误，不复述完整上下文。
			if reason.contains("IndexedDB 超时或被阻塞"):
				_enter_failure = "地图缓存失败，IndexedDB 超时或被阻塞"
			elif reason.contains("IndexedDB"):
				_enter_failure = "地图缓存失败，IndexedDB 不可用"
			else:
				_enter_failure = "地图内容下载或校验失败"
		elif reason in ["timeout", "cancelled", "build", "transport", "map_version", "original_scene", "scene_unavailable"]:
			_enter_failure = "场景门失败 " + reason
		else:
			_enter_failure = "房间拒绝切图"
	if _room:
		# 只等待既有的解锁演出或收尾结束。请求一旦被拒绝，本轮就失效，不再发第二次。
		var until := Time.get_ticks_msec() + 30000
		while (get_tree().paused or bool(m.get("_switching"))) and Time.get_ticks_msec() < until:
			await get_tree().process_frame
		t = Time.get_ticks_usec()
		gate = m.get("_room_gate") as Node
		if get_tree().paused or bool(m.get("_switching")):
			_enter_failure = "请求前等待解锁或切图收尾超时"
		elif not is_instance_valid(gate):
			_enter_failure = "场景门不可用"
		else:
			gate.connect("transition_failed", failed)
			_begin_timing(id)
			if not bool(m.call("_request_room_scene", id)) and _enter_failure.is_empty():
				_enter_failure = "切图请求未受理"
			elif prepare > 0.0:
				_extend_prepare(gate, prepare)
	else:
		(m.get("level_ui") as Node).set("mode", "solo")
		m.call("_enter_level", id)
	_entry = _enter_failure.is_empty()
	var lv: Node = null
	var limit := Time.get_ticks_msec() + int(maxf(240.0, prepare + 180.0) * 1000.0)
	while _enter_failure.is_empty() and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
		if not _enter_failure.is_empty():
			break
		var ui: Variant = m.get("_map_loading")
		if is_instance_valid(ui) and ui.target == id and ui.failed:
			_enter_failure = "地图加载失败 " + str(ui.get("_note"))
			break
		if _room and (not is_instance_valid(gate) or m.get("_room_gate") != gate or str(m.get("_room_state")) in ["closed", "leaving"]):
			_enter_failure = "房间关闭或场景门已替换"
			break
		var cand: Variant = m.get("level")
		if cand != null and is_instance_valid(cand):
			# 已收到地图基线后建场失败走鉴权重试提示，不一定有地图下载弹窗。
			if _room and str(m.get("_level_id")) == id and str(m.get("_room_state")) == "ready" and int(m.get("_room_round")) == 0:
				_enter_failure = "房间地图建场失败"
				break
			for n: String in ["CityBoss", "SfBoss", "TtBoss"]:
				var dir := (cand as Node).get_node_or_null(n)
				if dir != null and dir.get("auto") != null:
					dir.set("auto", false)
			# 切图失败或重连时旧视图也可能仍在，首窗须等目标房间真正恢复导航。
			if not bool(m.get("_switching")) and (not (_reveal and _room) or (str(m.get("_level_id")) == id and bool(m.get("_room_navigation")) and str(m.get("_room_state")) == "ready")):
				lv = cand
				break
	if is_instance_valid(gate) and gate.is_connected("transition_failed", failed):
		gate.disconnect("transition_failed", failed)
	if _timed:
		_timing_mark("movable" if lv != null else "failed")
		get_tree().root.get_node("Content").disconnect("progress", _entry_progress)
	_entry = false
	if lv == null:
		if _enter_failure.is_empty():
			_enter_failure = "等待地图就绪超时"
		# 保留失败前等待时间作诊断，常规统计只读取成功段的 total_ms 和 black。
		_emit("%s.enter%d" % [id, r + 1], {"ok": false, "valid": false, "reason": _enter_failure,
			"elapsed_ms": _round(float(Time.get_ticks_usec() - t) / 1000.0)})
		return null
	var marks: Array = []
	for mk: Variant in (m.get("enter_marks") as Array):
		marks.append([str(mk[0]), _round(float(int(mk[1]) - t) / 1000.0)])
	var entry_data := {"ok": lv != null, "total_ms": _round(float(Time.get_ticks_usec() - t) / 1000.0),
		"black_ms": _round(_black_ms), "black": _stats(_black), "static_frame_max_mb": _round(_static_max), "before": before, "mem": _mem(), "marks": marks, "gaps": _gaps}
	# 建场分段耗时（city_data.gd 的 LoadTimings），联机进图不会自己打印
	var load_at: Variant = lv.get("load_timings")
	if load_at is RefCounted:
		var parts: Array = []
		for key: String in ((load_at as RefCounted).get("sections") as Dictionary):
			parts.append([key, roundi(float(int((load_at as RefCounted).get("sections")[key])) / 1000.0)])
		entry_data["load"] = parts
	if _timed:
		# 记录刚刚恢复操控时的真实步骤，避免把首窗里的降档误认为进图之前就已触发。
		_quality_sample(entry_data, lv)
	_emit("%s.enter%d" % [id, r + 1], entry_data)
	return lv


# K20 这类慢机准备地图会超过正式的 60 秒，被场景门送回大厅，后面什么都测不到。
# 只在显式给了 --mr-prepare 时把本轮已经挂上的计时器延长，正式时限不变；报告里要写明用了它。
func _extend_prepare(gate: Node, seconds: float) -> void:
	for link: Dictionary in gate.get_incoming_connections():
		if (link["callable"] as Callable).get_method() != &"_prepare_timeout":
			continue
		var timer := (link["signal"] as Signal).get_object() as SceneTreeTimer
		if timer != null:
			timer.time_left = seconds
			_emit("prepare_limit", {"seconds": seconds})


## 每项前后都回到原样。阴影只缩距离不关开关，网页上关开关会让全场材质重编，量到的就是编译时间了。
func _ablate(id: String, lv: Node) -> void:
	var parts: Array = []
	_parts(lv, "", parts, 0)
	for p: Array in parts:
		var n: Node3D = p[1]
		if not is_instance_valid(n) or not n.visible:
			continue
		n.visible = false
		await _wait(0.6)
		var d := await _sample(2.0)
		n.visible = true
		_emit("%s.hide.%s" % [id, p[0]], d)
	var sun: DirectionalLight3D = lv.get("sun")
	if sun != null:
		var far := sun.directional_shadow_max_distance
		sun.directional_shadow_max_distance = 1.0
		await _wait(0.6)
		_emit("%s.hide.阴影" % id, await _sample(2.0))
		sun.directional_shadow_max_distance = far
	var env := lv.get("env") as Environment
	if env != null and env.background_mode == Environment.BG_SKY:
		env.background_mode = Environment.BG_COLOR
		await _wait(0.6)
		_emit("%s.hide.天空" % id, await _sample(2.0))
		env.background_mode = Environment.BG_SKY
	var vp := get_viewport()
	var k := vp.scaling_3d_scale
	vp.scaling_3d_scale = k * 0.5
	await _wait(0.6)
	_emit("%s.hide.分辨率减半" % id, await _sample(2.0))
	vp.scaling_3d_scale = k
	for ui: String in ["hud", "touch"]:
		var layer: Variant = m.get(ui)
		if layer is CanvasLayer or layer is CanvasItem:
			layer.set("visible", false)
			await _wait(0.6)
			_emit("%s.hide.%s" % [id, ui], await _sample(2.0))
			layer.set("visible", true)
	lv.process_mode = Node.PROCESS_MODE_DISABLED
	await _wait(0.6)
	_emit("%s.hide.关卡脚本" % id, await _sample(2.0))
	lv.process_mode = Node.PROCESS_MODE_INHERIT
	await _wait(0.6)
	_emit("%s.hide.无" % id, await _sample(2.0))


## 关卡的直接子块。只有一个子块的外壳（联机视图包着原关卡）再往里走一层
func _parts(n: Node, path: String, out: Array, depth: int) -> void:
	var kids: Array = []
	for c: Node in n.get_children():
		if c is Node3D and not c is Camera3D and (c is GeometryInstance3D or not c.find_children("*", "GeometryInstance3D", true, false).is_empty()):
			kids.append(c)
	if depth < 2 and kids.size() <= 2 and not kids.is_empty():
		for c: Node in kids:
			_parts(c, path + str(c.name) + "/", out, depth + 1)
		if not out.is_empty():
			return
	for c: Node in kids:
		out.append([path + str(c.name), c])


func _place(lv: Node, h: float, pitch: float, zoom: float) -> void:
	var sp: Vector3 = lv.call("spawn_point")
	var yaw: float = lv.call("spawn_yaw")
	var rig: Node = m.get("cam")
	_drop_eye()
	rig.call("snap", yaw, pitch, zoom)
	if h <= 0.0:
		return
	var src: Camera3D = rig.get("cam")
	_eye = Camera3D.new()
	_eye.fov = src.fov
	_eye.near = src.near
	_eye.far = src.far
	_eye.environment = src.environment
	_eye.attributes = src.attributes
	_eye.cull_mask = src.cull_mask
	lv.add_child(_eye)
	_eye.global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), sp + Vector3(0, h, 0))
	_eye.make_current()


func _drop_eye() -> void:
	if _eye != null and is_instance_valid(_eye):
		_eye.queue_free()
		(m.get("cam").get("cam") as Camera3D).make_current()
	_eye = null


func _sample(secs: float) -> Dictionary:
	_ft = PackedFloat64Array()
	_dc = PackedFloat64Array()
	_pr = PackedFloat64Array()
	_script_ms = PackedFloat64Array()
	_draw_ms = PackedFloat64Array()
	_phys_ms = PackedFloat64Array()
	_gpu_ms = PackedFloat64Array()
	_rec = true
	await _wait(secs)
	_rec = false
	var d := _mem()
	_split_report(d)
	d["frames"] = _stats(_ft)
	# 原始帧间隔已经存好，在采样结束后才回推最慢帧的位置。黑场只收遮幕时的帧，不能用这套连续时间算法。
	if not _ft.is_empty():
		var idx := 0
		for j in range(1, _ft.size()):
			if _ft[j] > _ft[idx]:
				idx = j
		var since := 0.0
		for i in range(idx + 1, _ft.size()):
			since += _ft[i]
		d["_peak_end_us"] = _prev - roundi(since * 1000.0)
		d["frames"]["peak_index"] = idx
	d["draws"] = _avg(_dc)
	d["prims"] = _avg(_pr)
	# 只看最后一帧：场景、投影、界面各占多少次绘制和多少面
	var rid := get_viewport().get_viewport_rid()
	var split := []
	for kind: int in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS]:
		split.append([RenderingServer.viewport_get_render_info(rid, kind, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
				RenderingServer.viewport_get_render_info(rid, kind, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)])
	d["draw_split"] = split
	# 分屏档位随时会被稳帧套件改，记下来才知道读数是在哪一档采的
	d["scale3d"] = snappedf(get_viewport().scaling_3d_scale, 0.01)
	var lv: Variant = m.get("level")
	if lv != null and is_instance_valid(lv):
		_quality_sample(d, lv)
	return d


func _quality_sample(d: Dictionary, lv: Node) -> void:
	var pk := lv.get_node_or_null("PkLevel")
	d["pk_lv"] = int(pk.get("lv")) if pk != null else -1
	if pk != null and OS.get_cmdline_user_args().has("--mr-entry-timing"):
		# 主线程慢时允许跳过分辨率档。只看档数推不出哪些效果发生了变化。
		var steps: Array = pk.call("step_names")
		var active: Array = []
		for slot: int in pk.get("_stack"):
			active.append(steps[slot])
		d["pk_steps"] = steps
		d["pk_active"] = active
		d["pk_stats"] = pk.get("stats").duplicate()
		d["scale_exact"] = get_viewport().scaling_3d_scale


func _mem() -> Dictionary:
	return {"static_mb": _round(OS.get_static_memory_usage() / MIB), "static_peak_mb": _round(OS.get_static_memory_peak_usage() / MIB),
		"video_mb": _round(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MIB),
		"tex_mb": _round(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MIB),
		"buf_mb": _round(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MIB),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "objects": int(Performance.get_monitor(Performance.OBJECT_COUNT))}


func _stats(ft: PackedFloat64Array) -> Dictionary:
	var n := ft.size()
	if n == 0:
		return {"n": 0}
	var s := ft.duplicate()
	s.sort()
	var sum := 0.0
	var over := 0
	# 按 60 Hz 屏幕的节拍数：占一拍、两拍、三拍、四拍以上的各几帧。限 30 帧时该全是两拍
	var beats := [0, 0, 0, 0]
	for v: float in s:
		sum += v
		beats[clampi(roundi(v * 0.06), 1, 4) - 1] += 1
		if v > 100.0:
			over += 1
	return {"n": n, "fps": _round(1000.0 * n / sum), "p50": _round(s[int((n - 1) * 0.5)]), "p95": _round(s[int((n - 1) * 0.95)]),
		"p99": _round(s[int((n - 1) * 0.99)]), "max": _round(s[n - 1]), "over100": over, "beats": beats}


func _avg(a: PackedFloat64Array) -> float:
	var sum := 0.0
	for v: float in a:
		sum += v
	return _round(sum / a.size()) if a.size() > 0 else 0.0


func _round(v: float) -> float:
	return snappedf(v, 0.1)


func _covered() -> bool:
	var fade := (m.get("level_ui") as Node).get("_fade") as ColorRect
	return fade != null and fade.color.a >= 0.999


func _hub_ready(limit_s: float) -> bool:
	var limit := Time.get_ticks_msec() + int(limit_s * 1000.0)
	var good := 0
	while Time.get_ticks_msec() < limit:
		await get_tree().process_frame
		var ui: Variant = m.get("level_ui")
		var p: Variant = m.get("player")
		if ui == null or p == null or m.get("hub") == null or bool(m.get("_switching")) or m.get("level") != null \
				or (_room and (str(m.get("_room_state")) != "ready" or not bool(m.get("_room_navigation")))):
			good = 0
			continue
		var fade := (ui as Node).get("_fade") as ColorRect
		if fade != null and fade.color.a < 0.02 and (p as Node).process_mode == Node.PROCESS_MODE_INHERIT:
			good += 1
			# 首窗沿用同一套可操作条件，常规路线仍需连续稳定 31 帧。
			if _reveal or good > 30:
				return true
		else:
			good = 0
	return false


func _wait(sec: float) -> void:
	var end := Time.get_ticks_usec() + int(sec * 1000000.0)
	while Time.get_ticks_usec() < end:
		await get_tree().process_frame


# SV-21 只读检查真实房间。禁用的分片不主动 ensure，防止诊断本身掩盖漏装或延迟释放。
func _room_views(lv: Node, back := false) -> Dictionary:
	var args := OS.get_cmdline_user_args()
	var fields := {"ce": "ext", "co": "coast_view", "mc": "machi_view",
		"cu": "up", "hr": "hero_view", "cl": "life"}
	var requested := ""
	var counted := 0
	for opt in args:
		if opt.begins_with("--room-city-views="):
			counted += 1
			requested = opt.trim_prefix("--room-city-views=").strip_edges().to_lower()
	if counted > 1:
		requested = "off"
	var enabled: Array = []
	if requested == "all":
		enabled = fields.keys()
	elif requested not in ["", "off"]:
		for option in requested.split(","):
			var item := option.strip_edges()
			if not fields.has(item):
				enabled.clear()
				break
			if not enabled.has(item):
				enabled.append(item)
	var packs := get_tree().root.get_node("Content")
	var refs := {}
	var valid := _room
	for pack: String in ["map_shibuya", "map_shibuya_ext", "map_shibuya_kit", "map_shibuya_bay", "map_shibuya_port", "map_shibuya_hero", "map_shibuya_life"]:
		var expected := pack == "map_shibuya"
		if pack in ["map_shibuya_ext", "map_shibuya_kit", "map_shibuya_bay", "map_shibuya_port"]:
			for key: String in ["ce", "co", "mc", "cu", "cl"]:
				expected = expected or enabled.has(key)
		if pack == "map_shibuya_hero":
			expected = enabled.has("hr")
		if pack == "map_shibuya_life":
			expected = enabled.has("cl")
		var n := int(packs.call("refcount", pack))
		refs[pack] = n
		if back:
			valid = valid and n == 0
		else:
			valid = valid and (n > 0 and bool(packs.call("is_ready", pack)) if expected else n == 0)
	var record := {"valid": valid, "requested": requested, "refs": refs}
	if back:
		record.valid = valid and not is_instance_valid(lv)
		return record
	if not is_instance_valid(lv) or not lv.is_inside_tree() or lv != m.get("level"):
		return {"valid": false, "reason": "房间视图已失效"}
	var shown := {}
	for key: String in fields:
		var part: Node = lv.get(fields[key])
		var live := is_instance_valid(part) and part.is_inside_tree() and not part.is_queued_for_deletion()
		shown[key] = part.get_child_count() if live else -1
		valid = valid and (live == enabled.has(key))
	# 仅读取房内现有碰撞。对照不同组合的出生点、三处分区边线及海岸，避免表现切换误改地形。
	var data: RefCounted = lv.get("data")
	var sp: Vector3 = lv.call("spawn_point")
	var rows := []
	for pt: Vector2 in [Vector2(sp.x, sp.z), Vector2(-684, -727), Vector2(-840, -708), Vector2(-839.75, -708),
			Vector2(600, -623), Vector2(600.25, -623), Vector2(-600, 662), Vector2(-600.25, 662),
			Vector2(962, 140), Vector2(1240, -77), Vector2(-1100, 340), Vector2(20, 15)]:
		rows.append([pt.x, pt.y, data.call("bid_at", pt.x, pt.y), lv.call("ground", pt.x, pt.y), lv.call("floor_at", pt.x, pt.y)])
	# 固定命中三座实楼，避免全取道路而使楼号总返回零的回归通过。期望来自服务端同版承重查询。
	for building: Array in [[-45, 27, 35.5, 195], [-630, -291, 29.0, 394], [-41, -83, 33.0, 34]]:
		var x := float(building[0])
		var z := float(building[1])
		var floor_y := float(lv.call("floor_at", x, z))
		var bid := int(data.call("bid_at", x, z))
		valid = valid and bid == building[3] and is_equal_approx(floor_y, float(building[2]))
		rows.append([x, z, bid, lv.call("ground", x, z), floor_y])
	var gate: Node = m.get("_room_gate")
	var version := str(packs.call("get_desc", "map_shibuya").get("map_version", ""))
	record.merge({"shown": shown, "map_version": version, "samples": rows, "round": int(m.get("_room_round")),
		"buildings": int(data.get("count")), "local_director": lv.has_node("CityBoss")})
	record.valid = valid and not version.is_empty() and is_instance_valid(gate) and gate.call("active_view") == lv \
			and gate.get("_active_version") == version and not record.local_director and record.round > 0
	return record


# 在首窗采完后重复环视，区分漏预热和不在镜头内的模块。重连时不复用已经退场的相机。
func _room_laps(lv: Node) -> bool:
	for lap in 2:
		for n in 8:
			if not is_instance_valid(lv) or m.get("level") != lv or lv.is_queued_for_deletion():
				_drop_eye()
				return false
			_place(lv, 60.0, -0.35, 9.0)
			_eye.rotate_y(n * TAU / 8.0)
			await RenderingServer.frame_post_draw
			await get_tree().process_frame
		_drop_eye()
		_emit("city.lap" + str(lap + 1), _mem())
	return true


# 扩城房间准入前，普通路线不能主动预取表现分片。仅在独立诊断段显式持有和释放，
# 分别记录引擎读到的类型、层数和加载耗时，和浏览器逐段的压缩上传相互校验。
func _asset_probe(id: String) -> Dictionary:
	var packs := get_tree().root.get_node("Content")
	var city := id == "city"
	var pack := "map_shibuya" if city else "map_sfgate"
	var acquired: Array[String] = []
	var counts := {}
	var ok := bool(packs.call("is_ready", pack))
	if city:
		for extra in ["map_shibuya_ext", "map_shibuya_life"]:
			counts[extra] = packs.call("refcount", extra)
			packs.call("ensure", extra)
			acquired.append(extra)
			if not await packs.call("wait_ready", extra):
				ok = false
				break
	var arrays := {"cu_skin.png": 8, "ce_surf_s.webp": 20, "mc_surf_s.webp": 28, "cl_front_s.webp": 16}
	var files := PackedStringArray(["props_atlas.webp"])
	if city:
		files.clear()
		for file: String in arrays:
			files.append(file)
		for stem in ["ce_signs", "mc_sign", "mc_goods", "mc_leaf", "mc_petal", "co_leaf", "co_rock", "co_signs", "cl_folk", "cl_rides", "cl_tags", "cl_minis"]:
			files.append(stem + ".webp")
	var rows := {}
	var before := _mem()
	if ok:
		for file: String in files:
			var layers := int(arrays.get(file, 1))
			var start := Time.get_ticks_usec()
			var tex: Resource = packs.call("load_res", pack, "textures/" + file, "TextureLayered" if layers > 1 else "Texture2D")
			var item := {"load_us": Time.get_ticks_usec() - start}
			rows[file] = item
			if tex is TextureLayered:
				item["layers"] = tex.get_layers()
				item["format"] = tex.get_format()
				item["mips"] = tex.has_mipmaps()
				ok = ok and tex.get_layers() == layers and tex.has_mipmaps()
			elif tex is Texture2D:
				ok = ok and layers == 1
			else:
				ok = false
				continue
			item["size"] = [tex.call("get_width"), tex.call("get_height")]
			item["kind"] = tex.get_class()
			# 分开观察逐张上传，避免把整组重图解码合成一个不可用于性能统计的长帧。
			await get_tree().process_frame
	var after := _mem()
	for extra in acquired:
		packs.call("release", extra)
		ok = ok and int(packs.call("refcount", extra)) == int(counts[extra])
	return {"valid": ok, "items": rows, "before": before, "after": after, "refs_before": counts}


func _shot(tag: String, captured: Image = null) -> void:
	if OS.has_feature("web"):
		# 桌面网页与手机按同一帧的视口取证。普通计时绝不读回像素，避免把截图开销算进后一个机位。
		if OS.get_cmdline_user_args().has("--mr-web-shot"):
			await _web_shot(tag, captured)
		return
	if not OS.get_cmdline_user_args().has("--mr-shot"):
		return
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://_shots/preview/")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_jpg(dir + "route_%s.jpg" % tag, 0.85)


# 只向回环探针上报相机尚未切走时的画面。取图或写入失败要留下明确失败段。
func _web_shot(tag: String, captured: Image) -> void:
	var origin: Variant = JavaScriptBridge.eval("location.hostname === '127.0.0.1' ? location.origin : ''", true)
	var ok := false
	if origin is String and not str(origin).is_empty():
		# 同帧比较的两张图须在任何上传前一起取出，避免网络耗时改变水面和昼夜。
		var image := captured
		if image == null:
			await RenderingServer.frame_post_draw
			image = get_viewport().get_texture().get_image()
		if image != null and not image.is_empty():
			var req := HTTPRequest.new()
			add_child(req)
			req.timeout = 10.0
			var url := str(origin) + "/capture/" + tag
			var headers := PackedStringArray(["Content-Type: image/png"])
			if req.request_raw(url, headers, HTTPClient.METHOD_POST, image.save_png_to_buffer()) == OK:
				var response: Array = await req.request_completed
				ok = int(response[0]) == HTTPRequest.RESULT_SUCCESS and int(response[1]) == 200
			req.queue_free()
	_emit("capture." + tag, {"valid": ok})


# 只读本次 HUD 和场景手上实际使用的贴图。主动调用 load_res 会掩盖原入口回退到实时拼图的问题。
func _city_textures(in_city: bool) -> Dictionary:
	var content := get_tree().root.get_node_or_null("Content")
	if content == null:
		return {"error": "no_content"}
	var out := {"refs": int(content.call("refcount", "map_shibuya")), "ready": bool(content.call("is_ready", "map_shibuya"))}
	var ticket: Variant = content.get("_tasks").get("map_shibuya")
	if ticket != null:
		out["released"] = ticket.consumed.keys()
	if not in_city:
		return out
	var host: Node = preload("res://scripts/worldmap/map_host.gd").current
	var level := m.get("level") as Node
	var world := level.get("world") as Node if is_instance_valid(level) else null
	var props := world.get("props") as Node if is_instance_valid(world) else null
	var atlas := props.get("atlas") as Texture2D if is_instance_valid(props) else null
	var tex: Texture2D
	if is_instance_valid(host):
		out["static_ok"] = bool(host.sheet.ready)
		tex = host.sheet.tiles[0]["tex"] as Texture2D if host.sheet.ready else null
	for pair: Array in [["wm_city_00", tex], ["boards_atlas", atlas]]:
		var image := pair[1] as Texture2D
		var key := str(pair[0])
		var expected := str(content.call("path", "map_shibuya", "textures/" + key + (".webp" if key.begins_with("wm_") else ".png")))
		out[key] = {"error": "missing"} if image == null else {"path": image.resource_path, "match": image.resource_path == expected,
			"size": [image.get_width(), image.get_height()], "class": image.get_class()}
	return out


func _emit(seg: String, d: Dictionary) -> void:
	if _timed and seg.contains(".enter"):
		d["warm_draw"] = _warm_stats
		_timed = false
	# 仅在局域网内容包复测时附证，正常性能路线不遍历 HUD。
	if (seg == "city.near" or seg.begins_with("city.back")) and OS.get_cmdline_user_args().has("--mr-content-trace"):
		d["content_probe"] = _city_textures(seg == "city.near")
	# 网页时钟与引擎时钟起点不同，传相对时间供页面收报时还原，精度受序列化和控制台输出影响。
	if d.has("_peak_end_us"):
		d["frames"]["peak_ago_ms"] = _round(float(Time.get_ticks_usec() - int(d["_peak_end_us"])) / 1000.0)
		d.erase("_peak_end_us")
	d["seg"] = seg
	d["t_ms"] = _round(float(Time.get_ticks_usec() - _t0) / 1000.0)
	var js := JSON.stringify(d, "", false)
	print("PFROUTE %s %s" % [seg, js])
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(){var r=" + js + ";r.page_ms=Math.round(performance.now());if(window.__mem_snap){try{r.page=JSON.parse(window.__mem_snap());}catch(e){}}" +
			"var P=window.__pfRoute=window.__pfRoute||{segs:[],done:false};P.segs.push(r);if(r.seg==='done')P.done=true;" +
			"if(window.__pfRoutePost)window.__pfRoutePost(r);})();", true)


func _finish() -> void:
	if OS.get_cmdline_user_args().has("--mr-quit") and not OS.has_feature("web"):
		get_tree().quit()


# 只在独立重开用例中重新申请同一张票上的数据，避免把重读耗时混入进图样本。
func _verify_city_reopen(lv: Node) -> Dictionary:
	var packs := get_tree().root.get_node("Content")
	var ticket: Variant = packs.get("_tasks").get("map_shibuya")
	if ticket == null:
		return {"valid": false, "reason": "涩谷票已丢失"}
	var dropped: Array = ticket.consumed.keys()
	# 独立期望清单能查出只释放一项也被判通过的回归。跨到海岸并回城后验证破坏表现仍可读取现场数据。
	var expected := ["data/bldg.bin", "data/grid_layers.bin", "data/ground_mesh.bin", "data/mesh.bin.gz",
		"data/meta.json", "data/meta_props_compact.json", "data/road_paint.bin"]
	dropped.sort()
	if dropped != expected or not ticket.pending_files.is_empty():
		return {"valid": false, "released": dropped, "reason": "回收集合或待处理队列不符"}
	for x: float in [959.0, 961.0, 1025.0, 960.0, -959.0, -961.0, -1025.0, -960.0]:
		var y: float = lv.call("floor_at", x, 0.0)
		if not is_finite(y):
			return {"valid": false, "reason": "跨边查询失败"}
	# 使用真实远端播放入口，不提交伤害或修改服务端战损。
	lv.call("remote_blast", lv.call("spawn_point"), 3.0)
	await get_tree().process_frame
	var checked: Array = []
	for rel: String in ["data/cu_sites.bin", "data/coast.bin", "data/machi.bin", "data/ground_dig.bin"]:
		var fh := FileAccess.open(packs.call("file_path", "map_shibuya", rel), FileAccess.READ)
		if fh == null or fh.get_length() < 2:
			return {"valid": false, "reason": rel}
		fh.seek_end(-1)
		if fh.get_buffer(1).size() != 1:
			return {"valid": false, "reason": rel}
		fh.close()
		checked.append(rel)
	var copy: RefCounted = (load("res://scripts/city/city_data.gd") as GDScript).new()
	# 下载器下一次延迟调度前取消第一个缺项，必须拒绝半成品且允许原票重试。
	var first: String = ticket.consumed.keys()[0]
	packs.call_deferred("cancel_data", "map_shibuya", first)
	var accepted: bool = await copy.call("load_all", null, get_tree())
	if accepted or not ticket.consumed.has(first) or not ticket.pending_files.is_empty():
		return {"valid": false, "reason": "取消后出现半成品或残留任务"}
	var ok: bool = await copy.call("load_all", null, get_tree())
	for rel: String in dropped:
		if not FileAccess.file_exists(packs.call("file_path", "map_shibuya", rel)):
			ok = false
	return {"valid": ok and ticket.consumed.is_empty() and ticket.pending_files.is_empty(),
		"cancelled": first, "released": dropped, "seek": checked, "pending": ticket.pending_files.size()}


# 仅配合 --drop-at city.disconnect。旧视图仍可见不代表重连成功，须等新轮恢复操作才能正常退图。
func _verify_recovery() -> Dictionary:
	var before := int(m.get("_room_round"))
	_emit("city.disconnect", {"before": before})
	var end := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		var current := int(m.get("_room_round"))
		if current > before and m.get("_room_state") == "ready" and m.get("_room_navigation") and not m.get("_switching"):
			var view: Node = m.get("level")
			var world: Node3D = view.get("world") if is_instance_valid(view) else null
			var cam := get_viewport().get_camera_3d()
			return {"valid": is_instance_valid(world) and world.is_visible_in_tree() and cam != null
				and not is_equal_approx(cam.fov, 110.0), "before": before, "after": current}
	return {"valid": false, "reason": "未恢复可操作状态"}
