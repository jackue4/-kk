extends SceneTree
## PF-52d 涩谷每帧开销归因探针（窗口跑，不能 headless）。主控用法（在 游戏源码/ 下）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf52d_frame_cost.gd -- --max-lv --web-tier --pf52d-baseline
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf52d_frame_cost.gd -- --max-lv --web-tier --pf52d-compare=base
## （--pf52d-baseline 让 PF-52d 改过的几处走旧路径，tag 默认 base；不带就是 on。--pf52d-tag=<名> 改 tag，--pf52d-secs=<秒> 改每段采样时长，默认 4。
##   --pf52d-baseline 同时让 hud 的 PF-14f / PF-14g 走旧路径；只看技能栏可单用 --pf14g-baseline，tag 照样用 --pf52d-tag 区分。）
##
## 进涩谷（city_test.tscn，和 pf52c 同口径）后分三步：
##   1. play：主角站在出生点、游戏原镜头，不动任何东西，先采一段「帧分段」：
##        phys = physics_frame 信号 → 最后一个物理节点；proc = process_frame 信号 → 最后一个 _process 节点（全部脚本 _process 合计）；
##        post = 最后一个 _process 节点 → frame_post_draw（消息队列 / 删除队列 / 补间 / 计时器 / 渲染提交）；frame = 相邻两帧开头的间隔。
##        同时记 Performance.TIME_PROCESS（引擎口径：每秒内单帧「处理 + 渲染提交」的最大值，PF-50 网页报的 process_ms 就是它）、
##        视口渲染 CPU / GPU 和帧准备时间、可见 / 阴影两趟的绘制调用。
##   2. scripts：接管所有开着 _process / _physics_process 的脚本节点（先关掉它们自己的处理，由探针在同一帧最前面按原优先级顺序逐个调用、
##        逐个计时），采同样时长，按脚本输出每帧 µs 排行（平均 / p95 / 最长 / 节点数）。只量 GDScript 的回调；引擎内部处理的节点
##        （粒子、动画播放器等）按类计数，耗时落在 proc / post 里。hud.refresh 由 main._process 调，另报 hud.pf14e_us 的每帧增量。
##        接管期间回调提前到帧首、顺序整体不变，量的是开销，不用于判画面。采完恢复原处理状态。
##   3. views：探针相机摆远 / 中 / 近三个机位（同 pf52c），每个机位采帧分段 + 绘制调用分类（楼格 / 外圈合并组 / 地面 / 高架 / 道具 / 树 /
##        广告 / 镜像 / 体素 / 碎块 / 其他：视锥内、在可见距离内的实例数和表面数；阴影候选 = 开投影且离镜头不超过日光阴影距离的，估）。
##   4.（可选，PF-52e，加 --pf52d-boss）三机位之后还回主角和原镜头，CityBoss.start()，进入 FIGHT 后再采一段帧分段（PART boss）
##        和每脚本计时（PF52D BOSS SCRIPT / BOSS KIT：boss_kit、city_boss 脚本单列）。Boss 会拆城，所以放最后。
## 末行：PF52D RESULT pass=<bool> …；读数存 _shots/pf52d/pf52d_<tag>.json，--pf52d-compare=<基线 tag> 打印逐项差值。
## 注意：这是 PC 原生读数（--web-tier 同档），网页 wasm 调试包的绝对值要乘一个倍数，看排行和占比，不看绝对值。

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const OUT_DIR := "res://_shots/pf52d"
const LAST_PRIORITY := 1_000_000_000
const FIRST_PRIORITY := -1_000_000_000
const RESCAN_FRAMES := 30

var _args := OS.get_cmdline_user_args()
var _baseline := _args.has("--pf52d-baseline")
var _secs := 4.0
var _tag := ""
var _city: Node
var _world: Node
var _props: Node
var _debris: Node
var _hud: Node
var _camera: Camera3D
var _vp := RID()
var _failures := PackedStringArray()
var _rows := {}

# ---- 帧分段 ----
var _seg_on := false
var _t_frame := 0
var _t_proc0 := 0
var _t_proc1 := 0
var _t_phys0 := 0
var _phys_acc := 0
var _f_frame := PackedFloat64Array()
var _f_proc := PackedFloat64Array()
var _f_phys := PackedFloat64Array()
var _f_post := PackedFloat64Array()
var _f_rcpu := PackedFloat64Array()
var _f_rgpu := PackedFloat64Array()
var _f_setup := PackedFloat64Array()
var _f_tproc := PackedFloat64Array()
var _f_draw_vis := PackedFloat64Array()
var _f_draw_sh := PackedFloat64Array()
var _f_draw_tot := PackedFloat64Array()
var _f_prims := PackedFloat64Array()
var _last: Node
var _first: Node
var _orig_cam: Camera3D       # 游戏原镜头（三机位前存下，Boss 段还回去）
var _heal: Player = null      # Boss 段：主角每帧回满血 / 灵力（同 city_boot._wp_boss / cb_selftest）

# ---- 脚本接管 ----
var _take_on := false
var _taken_proc: Array[Node] = []
var _taken_phys: Array[Node] = []
var _cost := {}             # 脚本键 → {us: PackedFloat64Array（每帧合计）, nodes: {}}
var _frame_cost := {}       # 本帧 脚本键 → µs
var _take_frames := 0
var _rescan_in := 0


class _Hook extends Node:
	var on_proc: Callable
	var on_phys: Callable

	func _process(dt: float) -> void:
		on_proc.call(dt)

	func _physics_process(dt: float) -> void:
		on_phys.call(dt)


func _initialize() -> void:
	for a: String in _args:
		if a.begins_with("--pf52d-secs="):
			_secs = clampf(float(a.substr(13)), 1.0, 30.0)
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or change_scene_to_file(CITY_SCENE) != OK:
		_finish("reason=window_or_scene")
		return
	var deadline := Time.get_ticks_msec() + 240_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(current_scene) and not bool(current_scene.get("_switching")):
			_city = current_scene.get("level") as Node
			if is_instance_valid(_city) and _city.get("world") != null and bool(_city.get("_load_ready")):
				break
	if not is_instance_valid(_city) or _city.get("world") == null or not bool(_city.get("_load_ready")):
		_finish("reason=city_load_timeout")
		return
	_world = _city.get("world")
	_props = _world.get("props") as Node
	_debris = _world.get("debris") as Node
	_hud = current_scene.get("hud") as Node
	var mobile := bool(_city.get("mobile"))
	_tag = _arg("--pf52d-tag=", "base" if _baseline else "on") + ("_lite" if mobile else "_desktop")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	_install_hooks()
	# 等黑场后的预热、道具显示和第一轮远景切换稳定下来
	await create_timer(3.0, true, false, true).timeout
	var vs := root.get_visible_rect().size
	var setup := {"tag": _tag, "mobile": mobile, "baseline": _baseline, "renderer": RenderingServer.get_current_rendering_method(),
		"window": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y], "viewport": [vs.x, vs.y],
		"scale3d": root.scaling_3d_scale, "res3d": [roundi(vs.x * root.scaling_3d_scale), roundi(vs.y * root.scaling_3d_scale)],
		"msaa3d": root.msaa_3d, "nodes": get_node_count(), "adapter": RenderingServer.get_video_adapter_name()}
	print("PF52D SETUP ", JSON.stringify(setup))
	_rows["setup"] = setup

	# ---- 1. play：原镜头、原主角，不碰任何东西 ----
	_rows["play"] = await _measure("play")
	# ---- 2. 脚本逐个计时 ----
	var hud_us0 := int(_hud.get("pf14e_us")) if _hud != null and _hud.get("pf14e_us") != null else -1
	var native := _native_processing()
	print("PF52D NATIVE ", JSON.stringify(native))
	_rows["native"] = native
	await _take_scripts()
	var hud_us1 := int(_hud.get("pf14e_us")) if _hud != null and _hud.get("pf14e_us") != null else -1
	var ranking := _ranking()
	_rows["scripts"] = ranking
	var hud_per_frame := float(hud_us1 - hud_us0) / maxf(1.0, float(_take_frames)) if hud_us0 >= 0 else -1.0
	_rows["hud_refresh_us"] = hud_per_frame
	var total := 0.0
	for i in ranking.size():
		var r: Dictionary = ranking[i]
		total += float(r["avg_us"])
		if i < 30:
			print("PF52D SCRIPT #%d avg=%.1fus p95=%.1fus max=%.1fus nodes=%d %s" % [i + 1, float(r["avg_us"]), float(r["p95_us"]),
				float(r["max_us"]), int(r["nodes"]), str(r["key"])])
	print("PF52D SCRIPTS total_avg_us=%.1f scripts=%d frames=%d hud_refresh_us=%.1f（含在 main.gd 里）" % [total, ranking.size(), _take_frames, hud_per_frame])
	_rows["scripts_total_us"] = total
	_check(_take_frames > 10, "scripts_sampled")
	# ---- 2b.（PF-14f）hud.refresh 子项：脚本计时段之后、正常运行下单采一段（子项计时自带十几次取时，不混进上面的总数） ----
	if _hud != null and _hud.get("pf14f_parts") != null:
		_rows["hud_parts"] = await _hud_parts()

	# ---- 3. 三机位 ----
	_place_camera()
	var street_y := float(_city.call("ground", 22.0, 26.0)) + 2.5
	var views := [
		["far", Vector3(-160.0, 200.0, 260.0), Vector3(20.0, 12.0, -40.0)],
		["mid", Vector3(150.0, 55.0, 170.0), Vector3(-60.0, 18.0, -40.0)],
		["near", Vector3(22.0, street_y, 26.0), Vector3(-14.0, street_y + 4.0, -34.0)],
	]
	for view: Array in views:
		_camera.look_at_from_position(view[1], view[2])
		await create_timer(1.0, true, false, true).timeout
		var key: String = view[0]
		var row := await _measure(key)
		var br := _draw_breakdown()
		row["breakdown"] = br
		_rows[key] = row
		print("PF52D DRAWS %s engine_visible=%.0f engine_shadow=%.0f %s" % [key, float(row["draw_visible_p50"]), float(row["draw_shadow_p50"]), JSON.stringify(br)])
	# ---- 4.（可选，PF-52e）Boss 段：--pf52d-boss ----
	if _args.has("--pf52d-boss"):
		_rows["boss"] = await _boss_part()
	var f :=FileAccess.open("%s/pf52d_%s.json" % [OUT_DIR, _tag], FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_rows, "\t"))
		f = null
	_compare(_arg("--pf52d-compare=", ""))
	var top := ""
	for i in mini(3, ranking.size()):
		top += "%s=%.0f;" % [str((ranking[i] as Dictionary)["key"]).get_file(), float((ranking[i] as Dictionary)["avg_us"])]
	var p: Dictionary = _rows["play"]
	_finish("mode=%s play_proc_avg_ms=%.3f play_post_avg_ms=%.3f play_frame_p50_ms=%.2f scripts_total_us=%.1f top=%s far_draw=%.0f mid_draw=%.0f near_draw=%.0f near_shadow_draw=%.0f near_rcpu_ms=%.3f near_rgpu_ms=%.3f" % [
		_tag, float(p["proc_avg_ms"]), float(p["post_avg_ms"]), float(p["frame_p50_ms"]), total, top,
		float(_rows["far"]["draw_total_p50"]), float(_rows["mid"]["draw_total_p50"]), float(_rows["near"]["draw_total_p50"]),
		float(_rows["near"]["draw_shadow_p50"]), float(_rows["near"]["rcpu_avg_ms"]), float(_rows["near"]["rgpu_avg_ms"])])


# ---------- 帧分段 ----------

func _install_hooks() -> void:
	_first = _Hook.new()
	(_first as _Hook).on_proc = _first_proc
	(_first as _Hook).on_phys = _first_phys
	_first.name = "PF52DFirst"
	_first.process_priority = FIRST_PRIORITY
	_first.process_physics_priority = FIRST_PRIORITY
	_first.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(_first)
	_last = _Hook.new()
	(_last as _Hook).on_proc = _last_proc
	(_last as _Hook).on_phys = _last_phys
	_last.name = "PF52DLast"
	_last.process_priority = LAST_PRIORITY
	_last.process_physics_priority = LAST_PRIORITY
	_last.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(_last)
	process_frame.connect(_on_process_frame)
	physics_frame.connect(_on_physics_frame)
	RenderingServer.frame_post_draw.connect(_on_post_draw)


func _on_process_frame() -> void:
	var now := Time.get_ticks_usec()
	if _seg_on and _t_frame > 0:
		_f_frame.append(float(now - _t_frame) / 1000.0)
		_f_phys.append(float(_phys_acc) / 1000.0)
	_phys_acc = 0
	_t_frame = now
	_t_proc0 = now


func _on_physics_frame() -> void:
	_t_phys0 = Time.get_ticks_usec()


func _first_proc(dt: float) -> void:
	if _take_on:
		_run_taken(dt, false)


func _first_phys(dt: float) -> void:
	if _take_on:
		_run_taken(dt, true)


func _last_proc(_dt: float) -> void:
	_t_proc1 = Time.get_ticks_usec()
	if _seg_on:
		_f_proc.append(float(_t_proc1 - _t_proc0) / 1000.0)


func _last_phys(_dt: float) -> void:
	_phys_acc += Time.get_ticks_usec() - _t_phys0


func _on_post_draw() -> void:
	if not _seg_on or _t_proc1 <= 0:
		return
	_f_post.append(float(Time.get_ticks_usec() - _t_proc1) / 1000.0)
	_f_rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(_vp))
	_f_rgpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_vp))
	_f_setup.append(RenderingServer.get_frame_setup_time_cpu())
	_f_tproc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_f_draw_vis.append(float(RenderingServer.viewport_get_render_info(_vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)))
	_f_draw_sh.append(float(RenderingServer.viewport_get_render_info(_vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)))
	_f_draw_tot.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	_f_prims.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))


func _measure(key: String) -> Dictionary:
	# 打包数组是写时复制，放进数组里再 clear 清不到成员本身，逐个清
	_f_frame.clear()
	_f_proc.clear()
	_f_phys.clear()
	_f_post.clear()
	_f_rcpu.clear()
	_f_rgpu.clear()
	_f_setup.clear()
	_f_tproc.clear()
	_f_draw_vis.clear()
	_f_draw_sh.clear()
	_f_draw_tot.clear()
	_f_prims.clear()
	_t_frame = 0
	_t_proc1 = 0
	_seg_on = true
	await create_timer(_secs, true, false, true).timeout
	_seg_on = false
	var row := {"frames": _f_frame.size(),
		"frame_p50_ms": _q(_f_frame, 0.5), "frame_p95_ms": _q(_f_frame, 0.95), "frame_max_ms": _q(_f_frame, 1.0),
		"proc_avg_ms": _avg(_f_proc), "proc_p95_ms": _q(_f_proc, 0.95),
		"phys_avg_ms": _avg(_f_phys), "phys_p95_ms": _q(_f_phys, 0.95),
		"post_avg_ms": _avg(_f_post), "post_p95_ms": _q(_f_post, 0.95),
		"rcpu_avg_ms": _avg(_f_rcpu), "rgpu_avg_ms": _avg(_f_rgpu), "setup_avg_ms": _avg(_f_setup),
		"time_process_monitor_ms": _q(_f_tproc, 0.5),
		"draw_visible_p50": _q(_f_draw_vis, 0.5), "draw_shadow_p50": _q(_f_draw_sh, 0.5), "draw_total_p50": _q(_f_draw_tot, 0.5),
		"primitives_p50": _q(_f_prims, 0.5)}
	print("PF52D PART %s %s" % [key, JSON.stringify(row)])
	return row


# ---------- 脚本接管 ----------

func _script_key(n: Node) -> String:
	var s := n.get_script() as Script
	if s == null:
		return n.get_class()
	var path := s.resource_path
	if path.is_empty():
		# 内部类：挂在哪个脚本里看不出来，用「父节点的脚本 + 本节点类名 / 名字」
		var host := "?"
		if n.get_parent() != null and n.get_parent().get_script() != null:
			host = (n.get_parent().get_script() as Script).resource_path
		return "%s::<内部类 %s>" % [host, String(n.name).rstrip("0123456789@")]
	return path


func _scan_taken() -> void:
	var order: Array[Node] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var kids := n.get_children()
		for i in range(kids.size() - 1, -1, -1):
			stack.append(kids[i])
		if n == _first or n == _last or n.get_script() == null:
			continue
		order.append(n)
	for n: Node in order:
		if n.is_processing() and n.has_method(&"_process") and not _taken_proc.has(n):
			n.set_process(false)
			_taken_proc.append(n)
		if n.is_physics_processing() and n.has_method(&"_physics_process") and not _taken_phys.has(n):
			n.set_physics_process(false)
			_taken_phys.append(n)
	var idx := {}
	for i in order.size():
		idx[order[i]] = i
	var by_prio := func(a: Node, b: Node, phys: bool) -> bool:
		var pa := a.process_physics_priority if phys else a.process_priority
		var pb := b.process_physics_priority if phys else b.process_priority
		if pa != pb:
			return pa < pb
		return int(idx.get(a, 0)) < int(idx.get(b, 0))
	_taken_proc = _taken_proc.filter(func(n: Node) -> bool: return is_instance_valid(n))
	_taken_phys = _taken_phys.filter(func(n: Node) -> bool: return is_instance_valid(n))
	_taken_proc.sort_custom(func(a: Node, b: Node) -> bool: return by_prio.call(a, b, false))
	_taken_phys.sort_custom(func(a: Node, b: Node) -> bool: return by_prio.call(a, b, true))


func _run_taken(dt: float, phys: bool) -> void:
	if not phys:
		_rescan_in -= 1
		if _rescan_in <= 0:
			_rescan_in = RESCAN_FRAMES
			_scan_taken()
		_flush_frame_cost()
	var list := _taken_phys if phys else _taken_proc
	var method := &"_physics_process" if phys else &"_process"
	for n: Node in list:
		if not is_instance_valid(n) or not n.is_inside_tree() or not n.can_process():
			continue
		# 节点自己又打开了处理：先关掉，免得同一帧里再被引擎调一次
		if phys:
			if n.is_physics_processing():
				n.set_physics_process(false)
		elif n.is_processing():
			n.set_process(false)
		var key := _script_key(n)
		var t0 := Time.get_ticks_usec()
		n.call(method, dt)
		var us := Time.get_ticks_usec() - t0
		_frame_cost[key] = int(_frame_cost.get(key, 0)) + us
		if not _cost.has(key):
			_cost[key] = {"us": PackedFloat64Array(), "nodes": {}}
		((_cost[key] as Dictionary)["nodes"] as Dictionary)[n.get_instance_id()] = true


## 把上一帧（含该帧的物理）各脚本的合计记进去
func _flush_frame_cost() -> void:
	if _frame_cost.is_empty() and _take_frames == 0:
		return
	_take_frames += 1
	for key: String in _cost:
		var arr: PackedFloat64Array = (_cost[key] as Dictionary)["us"]
		arr.append(float(_frame_cost.get(key, 0)))
		(_cost[key] as Dictionary)["us"] = arr
	_frame_cost.clear()


func _take_scripts() -> void:
	_cost.clear()
	_frame_cost.clear()
	_take_frames = 0
	_rescan_in = 0
	_take_on = true
	await create_timer(_secs, true, false, true).timeout
	_take_on = false
	_frame_cost.clear()
	for n: Node in _taken_proc:
		if is_instance_valid(n):
			n.set_process(true)
	for n: Node in _taken_phys:
		if is_instance_valid(n):
			n.set_physics_process(true)
	_taken_proc.clear()
	_taken_phys.clear()


func _ranking() -> Array:
	var out: Array = []
	for key: String in _cost:
		var arr: PackedFloat64Array = ((_cost[key] as Dictionary)["us"] as PackedFloat64Array).duplicate()
		# 中途才出现的脚本：前面没记的帧按 0 算
		var sum := 0.0
		for v: float in arr:
			sum += v
		arr.sort()
		out.append({"key": key, "avg_us": sum / maxf(1.0, float(_take_frames)), "p95_us": _q(arr, 0.95), "max_us": _q(arr, 1.0),
			"nodes": ((_cost[key] as Dictionary)["nodes"] as Dictionary).size()})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["avg_us"]) > float(b["avg_us"]))
	return out


## 引擎内部每帧处理的节点（不是脚本回调）：按类计数
func _native_processing() -> Dictionary:
	var out := {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n.is_processing_internal() or n.is_physics_processing_internal():
			var c := n.get_class()
			out[c] = int(out.get(c, 0)) + 1
	return out


# ---------- 绘制调用分类 ----------

func _place_camera() -> void:
	var current := root.get_camera_3d()
	_orig_cam = current
	_camera = Camera3D.new()
	if current != null:
		_camera.fov = current.fov
		_camera.near = current.near
		_camera.far = current.far
		_camera.cull_mask = current.cull_mask
	_city.add_child(_camera)
	_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var player := _city.get("player") as Node
	if player != null:
		player.process_mode = Node.PROCESS_MODE_DISABLED
	_city.set_physics_process(false)


func _category(gi: GeometryInstance3D) -> String:
	var nm := String(gi.name)
	var n: Node = gi
	var under_props := false
	var under_debris := false
	var top: Node = null           # world 的直接子节点
	while n != null and n != _world:
		if n == _props:
			under_props = true
		if n == _debris:
			under_debris = true
		top = n
		n = n.get_parent()
	if n != _world:
		return "other"
	if under_debris:
		return "debris"
	if under_props:
		if nm.begins_with("BoardFrames"):
			return "ad_frames"
		if nm.begins_with("Boards"):
			return "ads"
		if nm.begins_with("tree") or nm == "_tree_near" or (_props.get("_tree_near") != null and gi == _props.get("_tree_near")):
			return "trees"
		return "props"
	if top == gi:
		if nm.begins_with("T"):
			return "bldg_tiles"
		if nm.begins_with("G"):
			return "ground"
		if nm == "Elevated":
			return "elevated"
		return "voxel_or_other_world"
	if top != null and String(top.name) == "FarBldg":
		return "bldg_far_groups"
	if top is Node3D and top.get_class() == "Node3D":
		return "mirror_bldg" if nm == "Building" else "mirror_other"
	return "voxel_or_other_world"


func _draw_breakdown() -> Dictionary:
	var planes := _camera.get_frustum()
	var cp := _camera.global_position
	var sun := _city.get("sun") as DirectionalLight3D
	var sh_dist := sun.directional_shadow_max_distance if sun != null and sun.shadow_enabled else 0.0
	var out := {}
	var stack: Array[Node] = [current_scene]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var gi := n as GeometryInstance3D
		if gi == null or not gi.is_visible_in_tree():
			continue
		var box := gi.global_transform * gi.get_aabb()
		var dist := box.get_center().distance_to(cp)
		if (gi.visibility_range_begin > 0.0 and dist < gi.visibility_range_begin) or (gi.visibility_range_end > 0.0 and dist >= gi.visibility_range_end):
			continue
		var cat := _category(gi)
		if not out.has(cat):
			out[cat] = {"inst": 0, "surf": 0, "shadow_cand": 0}
		var row: Dictionary = out[cat]
		var surf := 1
		var mi := gi as MeshInstance3D
		if mi != null and mi.mesh != null:
			surf = mi.mesh.get_surface_count()
		var mmi := gi as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null and mmi.multimesh.mesh != null:
			surf = mmi.multimesh.mesh.get_surface_count()
		if _in_frustum(box, planes):
			row["inst"] = int(row["inst"]) + 1
			row["surf"] = int(row["surf"]) + surf
		# 估：开投影、包围盒离镜头在日光阴影距离内（引擎实际按光照方向的柱体剔除，还会多收高楼）
		if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and sh_dist > 0.0 \
				and cp.distance_to(cp.clamp(box.position, box.end)) <= sh_dist:
			row["shadow_cand"] = int(row["shadow_cand"]) + surf
	return out


static func _in_frustum(box: AABB, planes: Array[Plane]) -> bool:
	for pl: Plane in planes:
		var corner := Vector3(box.end.x if pl.normal.x >= 0.0 else box.position.x,
			box.end.y if pl.normal.y >= 0.0 else box.position.y,
			box.end.z if pl.normal.z >= 0.0 else box.position.z)
		if pl.distance_to(corner) < 0.0:
			return false
	return true


# ---------- 对照、工具 ----------

## PF-14f：打开 hud.pf14f_parts 采 _secs 秒，按子项输出每帧 µs（perf 性能读数 / text 境界条与 F1 字 / combat 架势与目标 /
## cross 准星 / place 玩家牌摆放与关卡小地图 / plate 玩家牌 / unl 开放与引导 / hub_help 主城排队话与 F1 说明 / dock 洞府按钮与右上入口 / air 技能栏与觉醒条）
func _hud_parts() -> Dictionary:
	_hud.set("pf14f_us", {})
	_hud.set("pf14f_parts", true)
	var us0 := int(_hud.get("pf14e_us"))
	var f0 := Engine.get_process_frames()
	await create_timer(_secs, true, false, true).timeout
	_hud.set("pf14f_parts", false)
	var frames := maxi(1, Engine.get_process_frames() - f0)
	var total := float(int(_hud.get("pf14e_us")) - us0) / float(frames)
	var parts: Dictionary = _hud.get("pf14f_us")
	var out := {"frames": frames, "total_us": total}
	var line := ""
	var sum := 0.0
	# PF-14g：air 在 hud._refresh_air 里再细分（air_head 根显隐与取值 / air_skills 英雄四格与传承格 / air_wpn 兵器行 /
	# air_legacy 老模式两格 / air_combo 连击 / air_awk 觉醒条 / air_clash 对波与蓄力条）；refresh 里原来的 "air" 计到的是细分后剩下的零头。
	# 这里 air 仍报 _refresh_air 合计（= 各 air_* + 零头），和 PF-14f 的读数同口径；细分另起一行，不重复加进 parts_sum
	var air_sub := ["air_head", "air_skills", "air_wpn", "air_legacy", "air_combo", "air_awk", "air_clash"]
	var air_rest := float(int(parts.get("air", 0))) / float(frames)
	var air_sum := air_rest
	var sub_line := ""
	for k: String in air_sub:
		var v := float(int(parts.get(k, 0))) / float(frames)
		out[k] = v
		air_sum += v
		sub_line += " %s=%.1f" % [k, v]
	out["air_rest"] = air_rest
	for k: String in ["perf", "text", "combat", "cross", "place", "plate", "unl", "hub_help", "dock", "air"]:
		var v := air_sum if k == "air" else float(int(parts.get(k, 0))) / float(frames)
		out[k] = v
		sum += v
		line += " %s=%.1f" % [k, v]
	out["parts_sum_us"] = sum
	print("PF52D HUD PARTS frames=%d total_us=%.1f parts_sum_us=%.1f%s" % [frames, total, sum, line])
	print("PF52D HUD AIR PARTS air=%.1f%s air_rest=%.1f" % [air_sum, sub_line, air_rest])
	return out


func _compare(base_tag: String) -> void:
	if base_tag.is_empty():
		return
	var suffix := _tag.substr(_tag.rfind("_"))
	var path := "%s/pf52d_%s%s.json" % [OUT_DIR, base_tag, suffix]
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		print("PF52D COMPARE missing=", path)
		_check(false, "compare_baseline_missing")
		return
	var base: Dictionary = data
	for key: String in ["play", "far", "mid", "near"]:
		if not base.has(key):
			continue
		for metric: String in ["proc_avg_ms", "post_avg_ms", "phys_avg_ms", "frame_p50_ms", "rcpu_avg_ms", "draw_visible_p50", "draw_shadow_p50", "primitives_p50"]:
			print("PF52D COMPARE %s %s %.3f -> %.3f" % [key, metric, float(base[key].get(metric, 0.0)), float(_rows[key].get(metric, 0.0))])
	var old := {}
	for r: Dictionary in base.get("scripts", []):
		old[str(r["key"])] = float(r["avg_us"])
	for r: Dictionary in _rows["scripts"]:
		var k := str(r["key"])
		if old.has(k) and absf(float(old[k]) - float(r["avg_us"])) >= 5.0:
			print("PF52D COMPARE script %s %.1f -> %.1f us" % [k, float(old[k]), float(r["avg_us"])])
	print("PF52D COMPARE scripts_total_us %.1f -> %.1f" % [float(base.get("scripts_total_us", 0.0)), float(_rows["scripts_total_us"])])
	print("PF52D COMPARE hud_refresh_us %.1f -> %.1f" % [float(base.get("hud_refresh_us", 0.0)), float(_rows.get("hud_refresh_us", 0.0))])
	if base.get("hud_parts") is Dictionary and _rows.get("hud_parts") is Dictionary:      # PF-14f 子项
		var hb: Dictionary = base["hud_parts"]
		var hn: Dictionary = _rows["hud_parts"]
		for k: String in hn.keys():
			if k != "frames":
				print("PF52D COMPARE hud_part %s %.1f -> %.1f us" % [k, float(hb.get(k, 0.0)), float(hn[k])])
	# 本卡改动只减不增：play 段脚本合计不应比基线高出 10% 以上（机器抖动给 10% 容差）
	if not _baseline:
		_check(float(_rows["scripts_total_us"]) <= float(base.get("scripts_total_us", 0.0)) * 1.1 + 50.0, "scripts_not_worse")


func _arg(prefix: String, fallback: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length()).validate_filename()
	return fallback


static func _q(values: PackedFloat64Array, fraction: float) -> float:
	if values.is_empty():
		return 0.0
	var s := values.duplicate()
	s.sort()
	return s[clampi(ceili(s.size() * fraction) - 1, 0, s.size() - 1)]


static func _avg(values: PackedFloat64Array) -> float:
	if values.is_empty():
		return 0.0
	var sum := 0.0
	for v: float in values:
		sum += v
	return sum / float(values.size())


# ---------- Boss 段（PF-52e，--pf52d-boss） ----------

## 三机位之后：还回主角和游戏镜头，CityBoss.start()，等进入 FIGHT 后采一段帧分段 + 一段每脚本计时，单独列 boss_kit / city_boss 脚本。
## Boss 会拆城，所以放在最后；主角每帧回满（同 city_boot._wp_boss），Boss 照常自己出招。
func _boss_part() -> Dictionary:
	var dir: Node = _city.get_node_or_null("CityBoss")
	if dir == null:
		_check(false, "boss_director")
		return {}
	_heal = _city.get("player") as Player
	if _heal != null:
		_heal.process_mode = Node.PROCESS_MODE_INHERIT
	_city.set_physics_process(true)
	if _orig_cam != null and is_instance_valid(_orig_cam):
		_orig_cam.make_current()
	process_frame.connect(_heal_tick)
	dir.call("start")
	var dl := Time.get_ticks_msec() + 30_000
	while int(dir.get("state")) == 1 and Time.get_ticks_msec() < dl:      # BkDirector.D.INTRO
		await process_frame
	var fight := int(dir.get("state")) == 2                                 # BkDirector.D.FIGHT
	_check(fight, "boss_fight")
	await create_timer(1.0, true, false, true).timeout
	var part := await _measure("boss")
	await _take_scripts()
	process_frame.disconnect(_heal_tick)
	var ranking := _ranking()
	var total := 0.0
	var kit := []
	for i in ranking.size():
		var r: Dictionary = ranking[i]
		total += float(r["avg_us"])
		var key := str(r["key"])
		if i < 30:
			print("PF52D BOSS SCRIPT #%d avg=%.1fus p95=%.1fus max=%.1fus nodes=%d %s" % [i + 1, float(r["avg_us"]), float(r["p95_us"]),
				float(r["max_us"]), int(r["nodes"]), key])
		if key.contains("/boss_kit/") or key.contains("/city_boss/"):
			kit.append(r)
	var kit_us := 0.0
	for r: Dictionary in kit:
		kit_us += float(r["avg_us"])
		print("PF52D BOSS KIT avg=%.1fus p95=%.1fus max=%.1fus %s" % [float(r["avg_us"]), float(r["p95_us"]), float(r["max_us"]), str(r["key"])])
	print("PF52D BOSS fight=%s scripts_total_us=%.1f kit_us=%.1f frames=%d" % [fight, total, kit_us, _take_frames])
	return {"fight": fight, "part": part, "scripts": ranking, "scripts_total_us": total, "kit_us": kit_us}


func _heal_tick() -> void:
	if _heal != null and is_instance_valid(_heal) and not _heal.dead:
		_heal.melee.hp = _heal.melee.HP_MAX
		_heal.mp = _heal.mp_max()


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures.append(name)


func _finish(note: String) -> void:
	var ok := _failures.is_empty() and not note.begins_with("reason=")
	print("PF52D RESULT pass=%s %s failures=%s" % [ok, note, ",".join(_failures)])
	quit(0 if ok else 1)
