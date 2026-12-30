extends Node
## PF-182 电脑版（Forward+）显卡耗时归因。map_route.gd 加 `--mr-pcgpu` 时在每个机位跑一次，只在电脑上用，要配 --disable-vsync。
## 做法：先记原样的显卡毫秒，再把画面功能一项项关掉各量一次，关完恢复；差值就是这一项大约花了多少。各项之间有重叠，加起来不等于总数。
## 引擎的调试器开着（命令行加 -d）时，另附引擎自己的分段时间戳。

const HOLD := 24      # 关掉以后先等这么多帧再量，避开重建缓冲
const TAKE := 60


static func run(tree: SceneTree) -> Dictionary:
	var probe: Node = (load("res://_tasks/perf/pf182_pc_gpu.gd") as GDScript).new()
	probe.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(probe)
	var out: Dictionary = await probe.call("_scan")
	probe.free()
	return out


func _ms() -> Array:
	var vp := get_tree().root.get_viewport_rid()
	for i in HOLD:
		await RenderingServer.frame_post_draw
	var g := PackedFloat32Array()
	var c := PackedFloat32Array()
	for i in TAKE:
		await RenderingServer.frame_post_draw
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		c.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
	g.sort()
	c.sort()
	return [snappedf(g[TAKE / 2], 0.01), snappedf(c[TAKE / 2], 0.01), _load()]


# 主画面和影子各画了多少次、多少万面
func _load() -> Array:
	var vp := get_tree().root.get_viewport_rid()
	var out: Array = []
	for t: int in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		out.append(RenderingServer.viewport_get_render_info(vp, t, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		out.append(snappedf(RenderingServer.viewport_get_render_info(vp, t, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) / 10000.0, 0.1))
	return out


# 把场景逐块藏掉量一次：先按大块，省得多的再往下拆
func _blocks() -> Array:
	var rows: Array = []
	var base: Array = await _ms()
	var todo: Array = []
	for top in get_tree().root.get_children():
		todo.append([top, 0])
	while not todo.is_empty():
		var row: Array = todo.pop_front()
		if not is_instance_valid(row[0]):
			continue
		var n: Node = row[0]
		if n is Node3D and (n as Node3D).visible:
			if (n as Node3D).find_children("*", "GeometryInstance3D", true, false).is_empty() and not n is GeometryInstance3D:
				continue
			(n as Node3D).visible = false
			var at: Array = await _ms()
			if is_instance_valid(n):
				(n as Node3D).visible = true
			var saved: float = float(base[0]) - float(at[0])
			var sc := n.get_script() as Script
			rows.append([str(n.get_path()).right(70), sc.resource_path.get_file() if sc != null else n.get_class(), snappedf(saved, 0.01),
					int(base[2][0]) - int(at[2][0]), snappedf(float(base[2][1]) - float(at[2][1]), 0.1), int(base[2][2]) - int(at[2][2]), snappedf(float(base[2][3]) - float(at[2][3]), 0.1), row[1]])
			if saved < 1.2 or int(row[1]) > 6:
				continue
		elif n is CanvasItem or n is Window and n != get_tree().root:
			continue
		if is_instance_valid(n) and n.get_child_count() < 160:
			for c in n.get_children():
				if c is Node3D or c.get_child_count() > 0:
					todo.append([c, int(row[1]) + 1])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	return rows.slice(0, 45)


func _passes() -> Array:
	if not EngineDebugger.is_active() or not EngineDebugger.has_profiler("visual"):
		return []
	EngineDebugger.profiler_enable("visual", true)
	var rd := RenderingServer.get_rendering_device()
	var sum := {}
	var order: Array[String] = []
	var n := 0
	for i in 50:
		await RenderingServer.frame_post_draw
		var count := rd.get_captured_timestamps_count()
		if i < 10 or count < 2:
			continue
		n += 1
		for k in count - 1:
			var nm := rd.get_captured_timestamp_name(k)
			if not sum.has(nm):
				sum[nm] = 0.0
				order.append(nm)
			sum[nm] += float(rd.get_captured_timestamp_gpu_time(k + 1) - rd.get_captured_timestamp_gpu_time(k)) / 1.0e6
	EngineDebugger.profiler_enable("visual", false)
	var out: Array = []
	for nm in order:
		var ms: float = sum[nm] / maxf(n, 1.0)
		if ms > 0.05:
			out.append([nm, snappedf(ms, 0.01)])
	return out


func _suns(root: Node, out: Array[DirectionalLight3D]) -> void:
	for n in root.find_children("*", "DirectionalLight3D", true, false):
		if (n as DirectionalLight3D).is_visible_in_tree():
			out.append(n as DirectionalLight3D)


func _scan() -> Dictionary:
	var root := get_tree().root
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var cam := root.get_camera_3d()
	var env: Environment = cam.environment if cam.environment != null else root.world_3d.environment
	var suns: Array[DirectionalLight3D] = []
	_suns(root, suns)
	var out := {"size": str(root.size), "msaa": root.msaa_3d, "scale": root.scaling_3d_scale, "aa": root.screen_space_aa, "taa": root.use_taa,
			"env": {"ssao": env.ssao_enabled, "ssr": env.ssr_enabled, "ssil": env.ssil_enabled, "sdfgi": env.sdfgi_enabled, "glow": env.glow_enabled,
				"fog": env.fog_enabled, "vfog": env.volumetric_fog_enabled, "adj": env.adjustment_enabled, "tonemap": env.tonemap_mode},
			"suns": suns.map(func(s: DirectionalLight3D) -> Array: return [str(s.name), s.shadow_enabled, s.directional_shadow_mode, s.directional_shadow_max_distance]),
			"passes": await _passes()}
	var rows: Array = [["原样", await _ms()]]
	for key: String in ["ssao_enabled", "ssr_enabled", "glow_enabled", "fog_enabled", "volumetric_fog_enabled", "adjustment_enabled"]:
		if bool(env.get(key)):
			env.set(key, false)
			rows.append(["关 " + key, await _ms()])
			env.set(key, true)
	var msaa := root.msaa_3d
	for v: int in [Viewport.MSAA_2X, Viewport.MSAA_DISABLED]:
		if msaa > v:
			root.msaa_3d = v as Viewport.MSAA
			rows.append(["抗锯齿 %d" % v, await _ms()])
	root.msaa_3d = msaa
	for s in suns:
		if s.shadow_enabled:
			s.shadow_enabled = false
			rows.append(["关影子 " + str(s.name), await _ms()])
			s.shadow_enabled = true
	var lamps: Array = root.find_children("*", "OmniLight3D", true, false) + root.find_children("*", "SpotLight3D", true, false)
	lamps = lamps.filter(func(n: Node) -> bool: return (n as Light3D).visible)
	for n: Variant in lamps:
		if is_instance_valid(n):
			(n as Light3D).visible = false
	rows.append(["关全部点灯 %d 盏" % lamps.size(), await _ms()])
	for n: Variant in lamps:
		if is_instance_valid(n):      # 量的这一会儿里，场景会照常收掉几盏
			(n as Light3D).visible = true
	root.scaling_3d_scale = 0.5
	rows.append(["3D 倍率 0.5", await _ms()])
	root.scaling_3d_scale = float(out.scale)
	root.disable_3d = true
	rows.append(["不画 3D", await _ms()])
	root.disable_3d = false
	rows.append(["原样再量", await _ms()])
	out["rows"] = rows
	if OS.get_cmdline_user_args().has("--pcgpu-blocks"):
		out["blocks"] = await _blocks()
	return out
