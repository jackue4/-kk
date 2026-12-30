extends RefCounted
## PF-185 同一局里交替切画面项，量每项省多少显卡毫秒。map_route.gd 的 `--mr-pf185ab=<机位,…>` 调用，只在电脑 Forward+ 上跑，要关垂直同步。
## 机位：street 出生点近处、cross 十字路口中间朝北、ave 大街低机位、town 中心区转角、jet 95 米高朝市中心、coast 海边。
## 每测三项插一次原样，差值减的是前后两次原样的平均。切换后等管线编完再记。--pf185-only=名字,… 只量这几项。

const TAKE := 36
const EYES := {
	"street": [Vector3(24, 3.4, 30), Vector3(0, 6, -40)],
	"cross": [Vector3(0, 2.6, 34), Vector3(-30, 14, -60)],
	"ave": [Vector3(-60, 2.4, -120), Vector3(-160, 8, -40)],
	"town": [Vector3(150, 3.0, 120), Vector3(40, 10, 20)],
	"jet": [Vector3(0, 95, 420), Vector3(0, 40, -300)],
	"coast": [Vector3(1180, 40, 300), Vector3(700, 10, 0)],
	"high": [Vector3(121, 218, 145), Vector3(-100, 110, 110)],
	"camp": [Vector3(-16, 5, 72), Vector3(-40, 3, 40)],
	"w0": [Vector3(-43, 5, 84), Vector3(-43, 4, 44)],
	"w1": [Vector3(-43, 5, 84), Vector3(-3, 4, 84)],
	"w2": [Vector3(-43, 5, 84), Vector3(-43, 4, 124)],
	"w3": [Vector3(-43, 5, 84), Vector3(-83, 4, 84)],
}


static func _leaf(lv: Node, k: float) -> void:
	for n: Node in lv.find_children("*", "GeometryInstance3D", true, false):
		var mat := (n as GeometryInstance3D).material_override as ShaderMaterial
		if mat != null and mat.shader != null and mat.shader.resource_path.get_file() == "mc_leaf.gdshader":
			mat.set_shader_parameter("shade_keep", k)


## 临时换一档，不存盘
static func _pick(q: GDScript, m: Node, lv: Node, id: String) -> void:
	q.set("_id", id)
	q.set("_preset", q.call("_preset_of", id) if id != "" else {})
	if id != "":
		q.call("apply_selection", m, lv)


static func _vars(vp: Viewport, env: Environment, sun: DirectionalLight3D, m: Node, lv: Node) -> Dictionary:
	var rs := RenderingServer
	var far := sun.directional_shadow_max_distance
	var ms0 := vp.msaa_3d
	var aa0 := vp.screen_space_aa
	var ssr0 := env.ssr_enabled
	var ao0 := env.ssao_enabled
	var sc0 := vp.scaling_3d_scale
	var q: GDScript = load("res://scripts/quality.gd")
	var id0 := str(q.call("current"))
	var pick := func(id: String) -> void: _pick(q, m, lv, id)
	return {
		"流畅": [pick.bind("smooth"), pick.bind(id0)],
		"极高": [pick.bind("ultra"), pick.bind(id0)],
		"影2级": [func() -> void:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_split_1 = 0.16, func() -> void:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_split_1 = 0.06],
		"影2级4096": [func() -> void:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_split_1 = 0.16
			rs.directional_shadow_atlas_set_size(4096, true), func() -> void:
			sun.directional_shadow_split_1 = 0.06
			pick.call(id0)],
		"泛光线性": [func() -> void: rs.environment_glow_set_use_bicubic_upscale(false), func() -> void: rs.environment_glow_set_use_bicubic_upscale(true)],
		"叶影全": [func() -> void: _leaf(lv, 1.0), func() -> void: _leaf(lv, 0.5)],
		"影图8192": [func() -> void: rs.directional_shadow_atlas_set_size(8192, true), func() -> void: pick.call(id0)],
		"影图4096": [func() -> void: rs.directional_shadow_atlas_set_size(4096, true), func() -> void: pick.call(id0)],
		"msaa2": [func() -> void: vp.msaa_3d = Viewport.MSAA_2X, func() -> void: vp.msaa_3d = ms0],
		"msaa0": [func() -> void: vp.msaa_3d = Viewport.MSAA_DISABLED, func() -> void: vp.msaa_3d = ms0],
		"smaa关": [func() -> void: vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED, func() -> void: vp.screen_space_aa = aa0],
		"fxaa": [func() -> void: vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA, func() -> void: vp.screen_space_aa = aa0],
		"ssr关": [func() -> void: env.ssr_enabled = false, func() -> void: env.ssr_enabled = ssr0],
		"ssr12步": [func() -> void: env.ssr_max_steps = 12, func() -> void: env.ssr_max_steps = 32],
		"ssao关": [func() -> void: env.ssao_enabled = false, func() -> void: env.ssao_enabled = ao0],
		"ssao极低": [func() -> void: rs.environment_set_ssao_quality(rs.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 2, 50.0, 300.0), func() -> void: rs.environment_set_ssao_quality(rs.ENV_SSAO_QUALITY_MEDIUM, true, 0.5, 2, 50.0, 300.0)],
		"屏幕三样全关": [func() -> void:
			env.ssr_enabled = false
			env.ssao_enabled = false
			env.glow_enabled = false, func() -> void:
			env.ssr_enabled = ssr0
			env.ssao_enabled = ao0
			env.glow_enabled = true],
		"泛光关": [func() -> void: env.glow_enabled = false, func() -> void: env.glow_enabled = true],
		"泛光2-3级": [func() -> void:
			env.set_glow_level(4, 0.0)
			env.set_glow_level(5, 0.0), func() -> void:
			env.set_glow_level(4, 1.0)
			env.set_glow_level(5, 1.0)],
		"影260": [func() -> void: sun.directional_shadow_max_distance = 260.0, func() -> void: sun.directional_shadow_max_distance = far],
		"影180": [func() -> void: sun.directional_shadow_max_distance = 180.0, func() -> void: sun.directional_shadow_max_distance = far],
		"影2级260": [func() -> void:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 260.0, func() -> void:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = far],
		"影滤1": [func() -> void: rs.directional_soft_shadow_filter_set_quality(rs.SHADOW_QUALITY_SOFT_VERY_LOW), func() -> void: rs.directional_soft_shadow_filter_set_quality(rs.SHADOW_QUALITY_SOFT_LOW)],
		"影硬": [func() -> void: rs.directional_soft_shadow_filter_set_quality(rs.SHADOW_QUALITY_HARD), func() -> void: rs.directional_soft_shadow_filter_set_quality(rs.SHADOW_QUALITY_SOFT_LOW)],
		"影图2048": [func() -> void: rs.directional_shadow_atlas_set_size(2048, true), func() -> void: rs.directional_shadow_atlas_set_size(4096, true)],
		"日影关": [func() -> void: sun.shadow_enabled = false, func() -> void: sun.shadow_enabled = true],
		"倍率0.9": [func() -> void: vp.scaling_3d_scale = 0.9, func() -> void: vp.scaling_3d_scale = sc0],
		"倍率0.8": [func() -> void: vp.scaling_3d_scale = 0.8, func() -> void: vp.scaling_3d_scale = sc0],
		"倍率0.8fsr": [func() -> void:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
			vp.scaling_3d_scale = 0.8, func() -> void:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = sc0],
		"倍率0.25": [func() -> void: vp.scaling_3d_scale = 0.25, func() -> void: vp.scaling_3d_scale = sc0],
		"简化门槛2": [func() -> void: vp.mesh_lod_threshold = 2.0, func() -> void: vp.mesh_lod_threshold = 1.0],
		"雾关": [func() -> void: env.fog_enabled = false, func() -> void: env.fog_enabled = true],
		"调色关": [func() -> void: env.adjustment_enabled = false, func() -> void: env.adjustment_enabled = true],
		"界面收起": [func() -> void: _hud(m, false), func() -> void: _hud(m, true)],
		"组合A": [func() -> void:
			vp.msaa_3d = Viewport.MSAA_2X
			env.ssr_enabled = false, func() -> void:
			vp.msaa_3d = ms0
			env.ssr_enabled = ssr0],
		"组合B": [func() -> void:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			env.ssr_enabled = false, func() -> void:
			vp.msaa_3d = ms0
			env.ssr_enabled = ssr0],
		"组合C": [func() -> void:
			vp.msaa_3d = Viewport.MSAA_2X
			env.ssr_enabled = false
			env.ssao_enabled = false
			sun.directional_shadow_max_distance = 220.0, func() -> void:
			vp.msaa_3d = ms0
			env.ssr_enabled = ssr0
			env.ssao_enabled = ao0
			sun.directional_shadow_max_distance = far],
	}


static var _hid: Array[CanvasLayer] = []


static func _hud(m: Node, on: bool) -> void:
	if on:
		for h in _hid:
			if is_instance_valid(h):
				h.visible = true
		_hid.clear()
		return
	for n: Node in m.get_tree().root.find_children("*", "CanvasLayer", true, false):
		if (n as CanvasLayer).visible:
			_hid.append(n as CanvasLayer)
			(n as CanvasLayer).visible = false


static func _pipes() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))


static func _ms(tree: SceneTree) -> Array:
	var vp := tree.root.get_viewport_rid()
	var quiet := 0
	var last := _pipes()
	for i in 240:      # 新管线还在编就接着等，编完再过 10 帧
		await RenderingServer.frame_post_draw
		var now := _pipes()
		quiet = quiet + 1 if now == last else 0
		last = now
		if quiet >= 10:
			break
	var g := PackedFloat32Array()
	var c := PackedFloat32Array()
	for i in TAKE:
		await RenderingServer.frame_post_draw
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		c.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu())
	g.sort()
	c.sort()
	return [snappedf(g[TAKE / 2], 0.01), snappedf(c[TAKE / 2], 0.01)]


static func run(route: Node, m: Node, lv: Node, tree: SceneTree) -> void:
	var vp := tree.root as Viewport
	var q: GDScript = load("res://scripts/quality.gd")
	var env: Environment = q.call("_env", m)
	var sun: DirectionalLight3D = q.call("sun_of", lv)
	var eye := Camera3D.new()
	lv.add_child(eye)
	var old: Camera3D = m.get("cam").get("cam")
	eye.fov = old.fov
	eye.far = old.far
	eye.near = old.near
	var hang: Array[Node] = []      # 描边和远景虚化挂在主镜头上，跟着搬过来，不然少算两趟
	for n: String in ["CelInk", "BackBlur"]:
		if old.has_node(n):
			hang.append(old.get_node(n))
			hang.back().reparent(eye, false)
	var all := _vars(vp, env, sun, m, lv)
	var only := PackedStringArray()
	var shots := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf185-only="):
			only = a.get_slice("=", 1).split(",", false)
		shots = shots or a == "--pf185-abshots"
	var dir := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf185-dir="):
			dir = a.trim_prefix("--pf185-dir=")
	for spot: String in str(route.call("_arg_of", "--mr-pf185ab=")).get_slice("=", 1).split(",", false):
		var e: Array = EYES[spot]
		var at: Vector3 = e[0]
		(m.get("player") as Node3D).global_position = Vector3(at.x, float(lv.call("floor_at", at.x, at.z)) + 0.05, at.z) + Vector3(3, 0, 3)
		eye.global_position = Vector3(at.x, (float(lv.call("floor_at", at.x, at.z, 3.0)) if at.y < 20.0 else 0.0) + at.y, at.z)
		eye.look_at(e[1])
		eye.make_current()
		await route.call("_wait", 3.0)
		var rows := []
		var base: Array = await _ms(tree)
		var first := base
		var group := []
		var names: Array = all.keys() if only.is_empty() else Array(only)
		for k in names.size():
			var v: Array = all[names[k]]
			(v[0] as Callable).call()
			var r: Array = await _ms(tree)
			if shots:
				var im := vp.get_texture().get_image()
				im.save_png(dir.path_join("ab_%s_%s.png" % [spot, names[k]]))
			(v[1] as Callable).call()
			group.append([names[k], r[0], r[1]])
			if group.size() == 3 or k == names.size() - 1:
				var next: Array = await _ms(tree)
				for g: Array in group:
					rows.append([g[0], snappedf((float(base[0]) + float(next[0])) * 0.5 - float(g[1]), 0.01), snappedf((float(base[1]) + float(next[1])) * 0.5 - float(g[2]), 0.01)])
				base = next
				group.clear()
		if shots:
			vp.get_texture().get_image().save_png(dir.path_join("ab_%s_原样.png" % spot))
		route.call("_emit", "ab185." + spot, {"gpu": first[0], "cpu": first[1], "gpu_end": base[0], "rows": rows})
	for n: Node in hang:
		n.reparent(old, false)
	old.make_current()
	eye.queue_free()


## `--mr-pf185mat=<机位,…>`：按着色器文件分组，整组换成不受光的白材质，看主画面这一趟各省多少（引擎分段，要配 -d）。会改顶点位置的着色器换了就变形，跳过
static func mats(route: Node, m: Node, lv: Node, tree: SceneTree) -> void:
	var tool: Node = (load("res://_tasks/perf/pf184_gpu.gd") as GDScript).new()
	tree.root.add_child(tool)
	tool.set("_vp", tree.root.get_viewport_rid())
	EngineDebugger.profiler_enable("visual", true)
	var plain := StandardMaterial3D.new()
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var eye := Camera3D.new()
	lv.add_child(eye)
	var old: Camera3D = m.get("cam").get("cam")
	eye.fov = old.fov
	eye.far = old.far
	eye.near = old.near
	for spot: String in str(route.call("_arg_of", "--mr-pf185mat=")).get_slice("=", 1).split(",", false):
		if EYES.has(spot):
			var at: Vector3 = EYES[spot][0]
			(m.get("player") as Node3D).global_position = Vector3(at.x + 3.0, float(lv.call("floor_at", at.x + 3.0, at.z + 3.0)) + 0.05, at.z + 3.0)
			eye.global_position = Vector3(at.x, (float(lv.call("floor_at", at.x, at.z, 3.0)) if at.y < 20.0 else 0.0) + at.y, at.z)
			eye.look_at(EYES[spot][1])
			eye.make_current()
		await route.call("_wait", 2.5)
		var groups := {}
		var moved := {}
		for g: GeometryInstance3D in lv.find_children("*", "GeometryInstance3D", true, false):
			if not g.is_visible_in_tree() or g is Label3D:
				continue
			var mt: Material = g.material_override
			if mt == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
				mt = (g as MeshInstance3D).get_active_material(0)
			var sh := (mt as ShaderMaterial).shader if mt is ShaderMaterial else null
			var nm := sh.resource_path.get_file() if sh != null else "自带材质"
			if sh != null and nm == "":      # 现拼的着色器（pc_ground.gd 等）没有文件名，用节点名分
				nm = "现拼 " + str(g.get_path()).trim_prefix("/root/Main/City/").get_slice("/", 0) + "/" + str(g.name).get_slice("_", 0).left(12)
			if sh != null:
				if not moved.has(nm):
					moved[nm] = sh.code.contains("VERTEX +=") or sh.code.contains("VERTEX=") or sh.code.contains("VERTEX =") or sh.code.contains("POSITION")
					moved[nm] = (moved[nm] or nm == "cl_folk.gdshader") and not nm.begins_with("现拼")
				if moved[nm]:
					nm = "改顶点 " + nm
			(groups.get_or_add(nm, []) as Array).append(g)
		var rows := []
		var base: Dictionary = await tool.call("_pass_ms")
		var swap := func(list: Array, kept: Array) -> void:
			for g: Variant in list:
				kept.append((g as GeometryInstance3D).material_override if is_instance_valid(g) else null)
				if is_instance_valid(g):
					(g as GeometryInstance3D).material_override = plain
		var back := func(list: Array, kept: Array) -> void:
			for i in list.size():
				if is_instance_valid(list[i]):
					(list[i] as GeometryInstance3D).material_override = kept[i]
		var every := []
		for nm: String in groups:
			if nm.begins_with("改顶点"):
				continue
			every.append_array(groups[nm])
			var kept := []
			swap.call(groups[nm], kept)
			var d: Dictionary = await tool.call("_pass_ms")
			back.call(groups[nm], kept)
			rows.append([nm, (groups[nm] as Array).size(), tool.call("_less", base, d)["Opaque Pass"]])
		var kept := []
		swap.call(every, kept)
		var flat: Dictionary = await tool.call("_pass_ms")
		back.call(every, kept)
		rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
		var keep := {}
		for k: String in base:
			if float(base[k]) > 0.05:
				keep[k.right(34)] = [snappedf(base[k], 0.01), snappedf(flat.get(k, 0.0), 0.01)]
		route.call("_emit", "mat185." + spot, {"rows": rows.slice(0, 24), "passes": keep, "skip": groups.keys().filter(func(x: String) -> bool: return x.begins_with("改顶点"))})
	EngineDebugger.profiler_enable("visual", false)
	tool.queue_free()
	eye.queue_free()
	old.make_current()


## `--mr-pf185pass=<机位,…>`：当前画质下每个机位的引擎分段毫秒（要配 -d）和主画面、阴影各画了多少。两档各开一局比，免得同局切换时管线没编完。
## 带 --pf185-only=名字,… 时每个机位在原样之后逐项切换再各量一次
static func passes(route: Node, m: Node, lv: Node, tree: SceneTree) -> void:
	var tool: Node = (load("res://_tasks/perf/pf184_gpu.gd") as GDScript).new()
	tree.root.add_child(tool)
	tool.set("_vp", tree.root.get_viewport_rid())
	EngineDebugger.profiler_enable("visual", true)
	var q: GDScript = load("res://scripts/quality.gd")
	var all := _vars(tree.root, q.call("_env", m), q.call("sun_of", lv), m, lv)
	var only := PackedStringArray()
	var dir := ""
	var shots := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf185-only="):
			only = a.get_slice("=", 1).split(",", false)
		if a.begins_with("--pf185-dir="):
			dir = a.trim_prefix("--pf185-dir=")
		shots = shots or a == "--pf185-abshots"
	var eye := Camera3D.new()
	lv.add_child(eye)
	var old: Camera3D = m.get("cam").get("cam")
	eye.fov = old.fov
	eye.far = old.far
	eye.near = old.near
	var hang: Array[Node] = []
	for n: String in ["CelInk", "BackBlur"]:
		if old.has_node(n):
			hang.append(old.get_node(n))
			hang.back().reparent(eye, false)
	var vp := tree.root.get_viewport_rid()
	for spot: String in str(route.call("_arg_of", "--mr-pf185pass=")).get_slice("=", 1).split(",", false):
		var at: Vector3 = EYES[spot][0]
		(m.get("player") as Node3D).global_position = Vector3(at.x + 3.0, float(lv.call("floor_at", at.x + 3.0, at.z + 3.0)) + 0.05, at.z + 3.0)
		eye.global_position = Vector3(at.x, (float(lv.call("floor_at", at.x, at.z, 3.0)) if at.y < 20.0 else 0.0) + at.y, at.z)
		eye.look_at(EYES[spot][1])
		eye.make_current()
		await route.call("_wait", 2.0)
		if spot == "street":
			_readers(tree)
		var rows := {}
		for nm: String in ["原样"] + Array(only):
			if nm != "原样":
				((all[nm] as Array)[0] as Callable).call()
			var ms: Array = await _ms(tree)
			var one: Dictionary = await tool.call("_pass_ms")
			for k: String in one.keys():
				one[k] = snappedf(float(one[k]), 0.01)
				if float(one[k]) < 0.04:
					one.erase(k)
			rows[nm] = {"gpu": ms[0], "cpu": ms[1], "pass": one,
				"tri": [RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)],
				"draw": [RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)]}
			if shots:
				tree.root.get_texture().get_image().save_png(dir.path_join("pass_%s_%s.png" % [spot, nm]))
			if nm != "原样":
				((all[nm] as Array)[1] as Callable).call()
		route.call("_emit", "pass185." + spot, rows)
	for n: Node in hang:
		n.reparent(old, false)
	old.make_current()
	eye.queue_free()
	EngineDebugger.profiler_enable("visual", false)


## 场上正显示着的、读整屏画面 / 深度 / 法线的东西
static func _readers(tree: SceneTree) -> void:
	for n: Node in tree.root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var mats: Array = [g.material_override, g.material_overlay]
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
			for i in (g as MeshInstance3D).get_surface_override_material_count():
				mats.append((g as MeshInstance3D).get_surface_override_material(i))
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				mats.append(mesh.surface_get_material(i))
		for mt: Variant in mats:
			var code := ""
			if mt is ShaderMaterial and (mt as ShaderMaterial).shader != null:
				code = (mt as ShaderMaterial).shader.code
			elif mt is BaseMaterial3D and ((mt as BaseMaterial3D).refraction_enabled or (mt as BaseMaterial3D).proximity_fade_enabled):
				code = "hint_screen_texture 自带材质"
			var hit := PackedStringArray()
			for k: String in ["hint_screen_texture", "hint_depth_texture", "hint_normal_roughness_texture"]:
				if code.contains(k):
					hit.append(k)
			if not hit.is_empty():
				print("READ185 ", g.get_path(), " ", hit, " ", (mt as ShaderMaterial).shader.resource_path if mt is ShaderMaterial else "")


## `--mr-pf185shade=<机位,…>`：按「所在摊子 + 着色器」分组，整组不投影时阴影那一趟省多少毫秒、少多少三角形（要配 -d）
static func shades(route: Node, m: Node, lv: Node, tree: SceneTree) -> void:
	var tool: Node = (load("res://_tasks/perf/pf184_gpu.gd") as GDScript).new()
	tree.root.add_child(tool)
	tool.set("_vp", tree.root.get_viewport_rid())
	EngineDebugger.profiler_enable("visual", true)
	var eye := Camera3D.new()
	lv.add_child(eye)
	var old: Camera3D = m.get("cam").get("cam")
	eye.fov = old.fov
	eye.far = old.far
	eye.near = old.near
	var vp := tree.root.get_viewport_rid()
	for spot: String in str(route.call("_arg_of", "--mr-pf185shade=")).get_slice("=", 1).split(",", false):
		var at: Vector3 = EYES[spot][0]
		(m.get("player") as Node3D).global_position = Vector3(at.x + 3.0, float(lv.call("floor_at", at.x + 3.0, at.z + 3.0)) + 0.05, at.z + 3.0)
		eye.global_position = Vector3(at.x, (float(lv.call("floor_at", at.x, at.z, 3.0)) if at.y < 20.0 else 0.0) + at.y, at.z)
		eye.look_at(EYES[spot][1])
		eye.make_current()
		await route.call("_wait", 2.0)
		var groups := {}
		for n: Node in tree.root.find_children("*", "GeometryInstance3D", true, false):
			var g := n as GeometryInstance3D
			if not g.is_visible_in_tree() or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				continue
			var mat: Material = g.material_override
			if mat == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
				mat = (g as MeshInstance3D).get_active_material(0)
			var nm := "自带材质"
			if mat is ShaderMaterial and (mat as ShaderMaterial).shader != null:
				nm = (mat as ShaderMaterial).shader.resource_path.get_file()
			var path := str(g.get_path()).trim_prefix("/root/Main/")
			(groups.get_or_add(path.get_slice("/", 0) + "/" + path.get_slice("/", 1) + "/" + path.get_slice("/", 2).left(12) + " " + nm, []) as Array).append(g)
		var base := await _shade(tool, vp)
		var rows := []
		# 先各关两帧数三角形，只给最多的十几组计时
		var rank := []
		for nm: String in groups:
			for gg: Variant in groups[nm]:
				if is_instance_valid(gg):
					(gg as Object).set_meta("cast185", (gg as GeometryInstance3D).cast_shadow)
					(gg as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			rank.append([int(base[1]) - RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), nm])
			for g: Variant in groups[nm]:
				if is_instance_valid(g) and (g as Object).has_meta("cast185"):
					(g as GeometryInstance3D).cast_shadow = (g as GeometryInstance3D).get_meta("cast185")
		rank.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for one: Array in rank.slice(0, 16):
			var nm: String = one[1]
			var kept := {}
			for gg: Variant in groups[nm]:
				if not is_instance_valid(gg):
					continue
				var g := gg as GeometryInstance3D
				kept[g] = g.cast_shadow
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var d := await _shade(tool, vp)
			for g: Variant in kept:
				if is_instance_valid(g):
					(g as GeometryInstance3D).cast_shadow = kept[g]
			if float(base[1]) - float(d[1]) > 3000.0:
				rows.append([nm, kept.size(), snappedf(float(base[0]) - float(d[0]), 0.01), int(base[1]) - int(d[1]), int(base[2]) - int(d[2])])
		rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[2]) > float(b[2]))
		route.call("_emit", "shade185." + spot, {"base": base, "rows": rows.slice(0, 22)})
	old.make_current()
	eye.queue_free()
	EngineDebugger.profiler_enable("visual", false)


static func _shade(tool: Node, vp: RID) -> Array:
	var one: Dictionary = await tool.call("_pass_ms")
	return [snappedf(float(one.get("Render Directional/SpotLight Shadows", one.get("> Render Directional/SpotLight Shadows", 0.0))), 0.01),
		RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)]
