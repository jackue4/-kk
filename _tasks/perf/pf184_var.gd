extends Node
## PF-184：同一个定住的画面里换着色器写法，逐个量引擎分段毫秒，并存原始画面给 vardiff.py 逐像素比。
## 用法：map_route.gd 加 `--mr-pf184var=<json 绝对路径>`，命令行要带 -d（引擎分段时间）和 --city-hour=<时辰>。
## json：{"out": 存图目录, "match": 着色器路径或代码里的一段, "poses": [[名, x, z, 离地, 朝向度, 俯仰度], ...],
##        "set": {材质参数: 值}, "vars": [{"name", "edits": [[旧, 新], ...], "files": {"res://…inc": 顶替它的文件}, "pic": true}]}
##        写法里给了 "defines" 就再走一遍正式的整理（scripts/pc/pc_bake.gd）；"grid": true 先备好随机格点图。
## 改写作用在把 #include 全部展开后的代码上；第一个写法固定是原样，最后再量一次原样看漂移。

const Bake := preload("res://scripts/pc/pc_bake.gd")
const Ground := preload("res://scripts/pc/pc_ground.gd")
var take := 16             # 每个写法取多少帧；{"take": 8} 可以调小，项数多的时候用

var _vp: RID


static func run(tree: SceneTree, lv: Object, path: String) -> Dictionary:
	var probe: Node = (load("res://_tasks/perf/pf184_var.gd") as GDScript).new()
	probe.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(probe)
	var out: Dictionary = await probe.call("_go", lv, JSON.parse_string(FileAccess.get_file_as_string(path)))
	probe.free()
	return out


func _wait(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw


static func _mid(a: Array[float]) -> float:
	a.sort()
	return a[a.size() / 2]


func _pass_ms() -> Dictionary:
	var rd := RenderingServer.get_rendering_device()
	var all := {"Pre-Pass": [] as Array[float], "Shadows": [] as Array[float], "Opaque Pass": [] as Array[float], "Transparent Pass": [] as Array[float], "gpu": [] as Array[float]}
	await _wait(3)
	for i in take:
		await RenderingServer.frame_post_draw
		var one := {}
		for k in rd.get_captured_timestamps_count() - 1:
			var nm := rd.get_captured_timestamp_name(k)
			for key: String in all:
				if nm.contains(key):
					one[key] = float(one.get(key, 0.0)) + float(rd.get_captured_timestamp_gpu_time(k + 1) - rd.get_captured_timestamp_gpu_time(k)) / 1.0e6
		one["gpu"] = RenderingServer.viewport_get_measured_render_time_gpu(_vp)
		for key: String in one:
			(all[key] as Array[float]).append(one[key])
	var out := {}
	for key: String in all:
		if not (all[key] as Array[float]).is_empty():
			out[key] = snappedf(_mid(all[key]), 0.01)
	return out


## 把 #include 展开；files 里有的换成外面的文件
static func _open(code: String, files: Dictionary, depth := 0) -> String:
	var re := RegEx.create_from_string("(?m)^\\s*#include\\s+\"([^\"]+)\"[^\\n]*$")
	var out := ""
	var at := 0
	for m: RegExMatch in re.search_all(code):
		out += code.substr(at, m.get_start() - at)
		var p := m.get_string(1)
		out += _open(FileAccess.get_file_as_string(str(files.get(p, p))).replace("\r\n", "\n"), files, depth + 1)
		at = m.get_end()
	return out + code.substr(at)


func _go(lv: Object, job: Dictionary) -> Dictionary:
	var root := get_tree().root
	_vp = root.get_viewport_rid()
	take = int(job.get("take", 16))
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	EngineDebugger.profiler_enable("visual", true)
	get_tree().paused = true
	Engine.time_scale = 0.0
	var veils: Array = root.find_children("*", "CanvasLayer", true, false).filter(func(c: CanvasLayer) -> bool: return c.visible)
	for c: CanvasLayer in veils:
		c.visible = false
	# 用这个着色器的材质
	var mats := {}
	for g: GeometryInstance3D in root.get_node("Main").find_children("*", "GeometryInstance3D", true, false):
		var ms: Array = [g.material_override, g.material_overlay]
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				ms.append(mesh.surface_get_material(i))
				if g is MeshInstance3D:
					ms.append((g as MeshInstance3D).get_surface_override_material(i))
		for m: Variant in ms:
			if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
				var sh := (m as ShaderMaterial).shader
				if job.has("white") or sh.resource_path.contains(str(job["match"])) or sh.code.contains(str(job["match"])):
					mats[m] = sh
	var log_lines: Array = []
	var swaps: Array = []
	# {"toggle": 节点名}：不改写着色器，直接开关正式模块（要有 use(bool) 和 mat），vars 固定两个：原样、整理过
	var part: Node = root.get_node("Main").find_child(str(job["toggle"]), true, false) if job.has("toggle") else null
	if job.has("toggle"):
		mats = {}
		if part == null:
			return {"miss": ["没有这个节点：" + str(job["toggle"])]}
		mats[part.get("mat")] = (part.get("mat") as ShaderMaterial).shader
	for v: Dictionary in job["vars"]:
		var made := {}
		for sh: Shader in mats.values():
			if made.has(sh):
				continue
			var code := _open(sh.code.replace("\r\n", "\n"), v.get("files", {}))
			for e: Array in v.get("edits", []):
				if not code.contains(str(e[0])):
					log_lines.append("%s 没找到：%s" % [v["name"], str(e[0]).left(60)])
				code = code.replace(str(e[0]), str(e[1]))
			var s := Shader.new()
			s.code = code
			if v.has("defines"):      # 走正式那套整理：开关写成常量、按段落删
				var got := Bake.text(s, mats.find_key(sh), v.get("fixed", Ground.FIXED))
				s = Bake.build(got, v["defines"]) if not got.is_empty() else s
			made[sh] = s
		swaps.append(made)
	if job.has("seen") or job.has("view"):
		mats = {}
	# {"white": 每项至少几份材质才算}：每种着色器轮流换成一片白，看它的像素在各段里值多少毫秒
	var kinds := {}
	if job.has("white"):
		job["vars"] = [{"name": "base"}]
		for m: ShaderMaterial in mats:
			var sh: Shader = mats[m]
			var label := sh.resource_path.get_file()
			if label.is_empty():
				label = "地面（整理过）" if sh.code.contains("noise_grid") else str(sh.get_meta("lite_of", "现编 %d 字" % sh.code.length())).get_file()
			if not kinds.has(label):
				kinds[label] = []
				job["vars"].append({"name": label})
			(kinds[label] as Array).append(m)
		swaps.clear()
		swaps.resize(job["vars"].size())
	var white := Shader.new()
	white.code = "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(0.4); ROUGHNESS = 1.0; }"
	var hero: Object = lv.get("hero_view") if bool(job.get("hero", false)) else null
	var walls: Array = []
	if hero != null:
		walls = (hero.get("meshes") as Array).filter(func(mi: MeshInstance3D) -> bool: return mi.material_override == hero.get("mat_solid"))
		log_lines.append("实墙 %d 块 / 共 %d 块" % [walls.size(), (hero.get("meshes") as Array).size()])
	var envs: Environment = root.get_camera_3d().get_world_3d().environment if bool(job.get("envs", false)) else null
	var keep := {}
	if envs != null:
		for v: Dictionary in job["vars"]:
			for key: String in v.get("env", {}):
				keep[key] = envs.get(key)
		log_lines.append(str(keep))
	var grid: Texture2D = null
	if bool(job.get("grid", false)):
		var tg := Time.get_ticks_usec()
		grid = Bake.grid_finish(Bake.grid_begin())
		log_lines.append("格点图 %d ms" % ((Time.get_ticks_usec() - tg) / 1000))
	for m: ShaderMaterial in mats:
		if grid != null:
			m.set_shader_parameter("noise_grid", grid)
		for key: String in job.get("set", {}):
			m.set_shader_parameter(key, job["set"][key])
	var cam := root.get_camera_3d()
	DirAccess.make_dir_recursive_absolute(str(job["out"]))
	var rows := {}
	for pose: Array in job["poses"]:
		if pose.size() > 1:
			var y: float = lv.call("ground", pose[1], pose[2])
			cam.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(pose[5]), deg_to_rad(pose[4]), 0.0)), Vector3(pose[1], y + float(pose[3]), pose[2]))
		await _wait(10)
		var first := {}
		if job.has("view"):
			for key: String in ["msaa_3d", "screen_space_aa", "scaling_3d_mode", "scaling_3d_scale"]:
				first[key] = root.get(key)
			for key: String in ["ssr_enabled", "ssao_enabled", "glow_enabled"]:
				first[key] = cam.get_world_3d().environment.get(key)
			log_lines.append(str(first))
		var was := {}
		if job.has("seen"):
			for g: GeometryInstance3D in root.get_node("Main").find_children("*", "GeometryInstance3D", true, false):
				was[g] = g.visible
		var row: Array = []
		for i in swaps.size() + 1:
			var k := i % swaps.size()
			if job.has("white"):
				for m: ShaderMaterial in mats:
					if m.shader != mats[m]:
						m.shader = mats[m]
				for m: ShaderMaterial in kinds.get(job["vars"][k]["name"], []):
					m.shader = white
			elif hero != null:          # {"hero": true}：精品楼实墙在「带镂空判断」和「不带」两份材质之间换
				for mi: MeshInstance3D in walls:
					mi.material_override = hero.get("mat_solid" if k > 0 else "mat")
			elif envs != null:       # vars 里写 {"env": {属性: 值}}：只改环境设置
				for key: String in keep:
					envs.set(key, (job["vars"][k].get("env", {}) as Dictionary).get(key, keep[key]))
			elif part != null:
				part.call("use", k > 0)
			elif job.has("view"):    # {"view": true}：vars 里 "vp" = {视口属性: 值}、"shadow" = 太阳阴影图边长、"env" = {环境属性: 值}
				var world_env := cam.get_world_3d().environment
				for key: String in ["msaa_3d", "screen_space_aa", "scaling_3d_mode", "scaling_3d_scale"]:
					root.set(key, (job["vars"][k].get("vp", {}) as Dictionary).get(key, first[key]))
				for key: String in ["ssr_enabled", "ssao_enabled", "glow_enabled"]:
					world_env.set(key, (job["vars"][k].get("env", {}) as Dictionary).get(key, first[key]))
				RenderingServer.directional_shadow_atlas_set_size(int(job["vars"][k].get("shadow", 8192)), true)
			elif job.has("seen"):    # {"seen": true}：vars 里 "hide" = 藏掉的节点名
				for g: GeometryInstance3D in was:
					g.visible = was[g] and not (job["vars"][k].get("hide", []) as Array).has(str(g.name))
			else:
				for m: ShaderMaterial in mats:
					m.shader = swaps[k][mats[m]]
			await _wait(8 if take >= 16 else 3)
			row.append(await _pass_ms())
			if bool(job["vars"][k].get("pic", false)) or k == 0:
				var img := root.get_texture().get_image()
				img.convert(Image.FORMAT_RGB8)
				var f := FileAccess.open("%s/%s__%s.raw" % [job["out"], pose[0], str(job["vars"][k]["name"]) + ("" if i < swaps.size() else "_again")], FileAccess.WRITE)
				f.store_32(img.get_width())
				f.store_32(img.get_height())
				f.store_buffer(img.get_data())
				f.close()
		rows[pose[0]] = row
	for m: ShaderMaterial in mats:
		m.shader = mats[m]
	if part != null:
		part.call("use", true)
	for mi: MeshInstance3D in walls:
		mi.material_override = hero.get("mat_solid")
	for key: String in keep:
		envs.set(key, keep[key])
	for c: Variant in veils:
		if is_instance_valid(c):
			(c as CanvasLayer).visible = true
	EngineDebugger.profiler_enable("visual", false)
	Engine.time_scale = 1.0
	get_tree().paused = false
	return {"var": rows, "names": job["vars"].map(func(v: Dictionary) -> String: return v["name"]), "mats": mats.size(), "miss": log_lines, "out": job["out"], "cam": str(cam.global_transform)}
