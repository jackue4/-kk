extends SceneTree
## PF-113c 仅对照东京地表。传 --pf113c-ground-old=旧着色器绝对路径 --pf113c-out=新目录 --pf113c-frames=90。
## --pf113c-dry 只作离线诊断。由同一份正式源码生成干区对照，不需要 --pf113c-ground-old。
## 兼容渲染窗口，关闭垂直同步。截图和读回不进帧时，双视口共用世界、照明、网格与纹理。

const Level := preload("res://scripts/tokyo_tower/tt_level.gd")
const Data := preload("res://scripts/tokyo_tower/tt_data.gd")
const PACK := "map_tokyo_tower"
const SHADER := "res://shaders/tokyo_tower/tt_ground.gdshader"
const KEYS := ["cls_l", "glow_tex", "paint_tex", "org", "size_m", "core", "srgb_in",
		"glow_k", "wet_k", "arena", "boss", "tower_dir", "noise_tex"]

var views: Array[SubViewport] = []
var eyes: Array[Camera3D] = []
var out := ""
var frames := 90
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 干区对照从正式源码生成，不依赖旧测试目录里的候选文件。
	var dry_probe := OS.get_cmdline_user_args().has("--pf113c-dry")
	var path := SHADER if dry_probe else ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pf113c-ground-old="):
			path = arg.trim_prefix("--pf113c-ground-old=")
		if arg.begins_with("--pf113c-out="):
			out = arg.trim_prefix("--pf113c-out=")
		if arg.begins_with("--pf113c-frames="):
			frames = clampi(int(arg.get_slice("=", 1)), 1, 600)
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(path) or not out.is_absolute_path():
		printerr("PF113CG 需要渲染窗口、旧版路径和输出目录绝对路径")
		quit(2)
		return
	var old_code := FileAccess.get_file_as_string(path).replace("\r", "")
	var new_code := FileAccess.get_file_as_string(SHADER).replace("\r", "")
	# 干区仅在离线显式对照中加入额外程序。其余格必须和旧版同源，禁止混入冻结时钟等诊断。
	var dry_shader: Shader
	if dry_probe:
		if old_code != new_code:
			printerr("PF113CG 干区与原地面基线不符")
			quit(2)
			return
		new_code = _dry_code(new_code)
		if new_code.is_empty():
			printerr("PF113CG 正式着色器结构变化，请重新核对干区候选")
			quit(2)
			return
		dry_shader = Shader.new()
		dry_shader.code = new_code
	if not old_code.contains("uniform sampler2D cls_l") or old_code == new_code or new_code.is_empty():
		printerr("PF113CG 缺少地面源码或前后同版")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		printerr("PF113CG 输出目录不可用")
		quit(2)
		return
	# 旧版从隔离备份读取，避免把两个着色器都放进正式工程或引入额外导入文件。
	# 双侧同版对照用来区分动画、相机或不同执行路径引起的差异。只在显式传参时替换，绝不把同版算作新旧验证。
	var mode := "AB"
	if OS.get_cmdline_user_args().has("--pf113c-aa"):
		mode = "AA"
	elif OS.get_cmdline_user_args().has("--pf113c-bb"):
		mode = "BB"
	# 诊断只改内存里的两个副本，分别排查时间和水面亮点，不能拿诊断结果代替未改时钟的实图对照。
	var freeze := OS.get_cmdline_user_args().has("--pf113c-freeze")
	var skip_rip := OS.get_cmdline_user_args().has("--pf113c-no-rip")
	if dry_shader != null and (mode != "AB" or freeze or skip_rip):
		printerr("PF113CG 干区仅支持原时钟的完整新旧对照")
		quit(2)
		return
	var left := new_code if mode == "BB" else old_code
	var right := old_code if mode == "AA" else new_code
	if freeze:
		left = left.replace("TIME", "(3.75)")
		right = right.replace("TIME", "(3.75)")
	if skip_rip:
		const RIP := "step(0.62, rip)"
		if left.count(RIP) != 1 or right.count(RIP) != 1:
			printerr("PF113CG 水面诊断入口不唯一")
			quit(2)
			return
		left = left.replace(RIP, "0.0")
		right = right.replace(RIP, "0.0")
	var old_shader := Shader.new()
	old_shader.code = left
	var override_right: Shader
	if mode == "AA" or freeze or skip_rip:
		override_right = Shader.new()
		override_right.code = right
	print("PF113CG mode=", mode, " freeze=", freeze, " no_rip=", skip_rip)
	print("PF113CG source_lf A=", old_code.sha256_text(), " B=", new_code.sha256_text(),
			" size=", root.size, " adapter=", RenderingServer.get_video_adapter_name())
	var content := root.get_node("Content")
	content.call("ensure", PACK)
	if await content.call("wait_ready", PACK):
		await _pair(old_shader, override_right, dry_shader)
	else:
		printerr("PF113CG 未挂载东京地图")
		failed = true
	# 后建视口只引用同一世界，不留脚本引用跨到下一次对照。
	eyes.clear()
	while not views.is_empty():
		views.pop_back().free()
	content.call("release", PACK)
	await process_frame
	print("PF113CG ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


# 只复用正式的三段算术，不再存一份可能漂移的地面程序。导数采样按原顺序提到逐像素分支之外。
func _dry_code(source: String) -> String:
	var start := source.find("vec2 bp = p;")
	var end := source.find("if (cls != 1) {")
	if start < 0 or end <= start:
		return ""
	var body := source.substr(start, end - start)
	var noise := "fbm(p * 1.3 + 9.0)"
	if body.count(noise) != 1:
		return ""
	body = body.replace(noise, "crack_noise")
	var prefix := "float crack_noise = " + noise + ";\n"
	for key: String in ["worn", "pt", "on_road"]:
		var token := "float " + key + " ="
		if body.count(token) != 1:
			return ""
		var pos := body.find(token)
		var finish := body.find(";", pos)
		if finish < 0:
			return ""
		var line := body.substr(pos, finish + 1 - pos)
		prefix += line + "\n"
		body = body.replace(line, "")
	if body.contains("texture(") or body.contains("fbm("):
		return ""
	prefix += "float slab_k = aastep(0.0, pz, px);\nbool show_base = on_road < 1.0;\n"
	# 按插入顺序先将旧声明改为赋值，避免误改刚插入的外层声明。
	var changes := {
		"vec3 walk =": "walk =",
		"vec3 slab =": "slab =",
		"vec3 road =": "road =",
		"vec2 bp = p;": "vec3 walk = vec3(0.0);\nif (show_base && slab_k < 1.0) {\nvec2 bp = p;",
		"vec2 q = mat2": "}\nvec3 slab = vec3(0.0);\nif (show_base && slab_k > 0.0) {\nvec2 q = mat2",
		"col = mix(walk, slab, aastep(0.0, pz, px));": "}\ncol = mix(walk, slab, slab_k);",
		"vec3 asph =": "vec3 road = vec3(0.0);\nif (on_road > 0.0) {\nvec3 asph =",
	}
	for key: String in changes:
		if body.count(key) != 1:
			return ""
		body = body.replace(key, changes[key])
	body = prefix + body + "}\n"
	return source.left(start) + body + source.substr(end)


# 同一地表只在隔离测量时切换。常色保留顶点和光照函数，采样组额外保留原纹理坐标、导数位置与倒影触发条件。
# 不用无光照平涂直接代表光照成本，也不把诊断色当作正式画面对照。
func _layer_material(core: ShaderMaterial, mode: String) -> ShaderMaterial:
	if core == null or core.shader == null or core.get_shader_parameter("core") != true:
		return null
	var source := core.shader.code
	var code := _layer_code(source, mode)
	if code.is_empty() or code == source:
		return null
	var shader := Shader.new()
	shader.code = code
	return _ground_copy(core, shader)


func _layer_code(source: String, mode: String) -> String:
	if source.count("void fragment() {") != 1 or source.count("void vertex() {") != 1:
		return ""
	var cuts := []
	if mode == "lit":
		cuts = [["vec2 uv = (v_wp.xz - org)", "ALBEDO =", "vec3 col = vec3(0.31, 0.29, 0.39);\nvec3 emit = vec3(0.0);"]]
	elif mode in ["sampled", "road", "arena"]:
		# 五窗只查明了简混色和原图的差距。沿用原切点，分别恢复道路地类或场地光效，避免两组同时变化。
		# 所有保留的读取都进入颜色、发光或湿度，避免编译器删掉无用采样。
		var road_cuts := [
			["vec2 bp = p;", "float crack =", ""],
			["asph *= 1.0 - 0.38", "float on_road =", ""],
			["vec3 road =", "float worn =", ""],
			["vec3 white =", "float pt =", ""],
			["road = mix(road, white * worn, aastep", "wet = on_road *",
				"col = vec3(0.20) + 0.14 * vec3(n_big + worn, n_mid + pt, n_fine + crack) + g.rgb * 0.08;\nif (cls != 1) {"],
		]
		var arena_cuts := [
			["float an = atan(ap.", "float inside =", ""],
			["float ring_i =", "wet = mix(wet, 0.8", ""],
			["float pulse =", "vec2 tp = p - boss.xy;", "}"],
			["float tca =", "wet = mix(wet, 0.40", ""],
			["vec3 rd_c =", "vec3 gl = texture", "}"],
			["float li = max(gl.", "vec3 vw = v_wp", "emit += gl * glow_k * 0.25;"],
			["float rl = max(r.", "float streak =", ""],
			["r *= smoothstep(0.05", "emit += r * w", "r *= streak;"],
		]
		if mode != "road":
			cuts.append_array(road_cuts)
		if mode != "arena":
			cuts.append_array(arena_cuts)
	else:
		return ""
	# 顺次保留区间外的原文。任一标记不唯一或顺序变化时拒测，不能退回正式版跑出假的相同数据。
	var code := ""
	var pos := 0
	for cut: Array in cuts:
		var start: String = cut[0]
		var stop: String = cut[1]
		if source.count(start) != 1 or source.count(stop) != 1:
			return ""
		var a := source.find(start, pos)
		var b := source.find(stop, pos)
		if a < pos or b <= a:
			return ""
		code += source.substr(pos, a - pos) + str(cut[2]) + "\n"
		pos = b
	code += source.substr(pos)
	if mode != "lit":
		# 替换文本不发起采样，原文逐段顺序保留。若任何切点吃掉采样、导数或水面分支，直接拒测。
		for token: String in ["texture(", "texelFetch(", "fbm(", "fwidth(", "if (w > 0.01)", "float rip ="]:
			if code.count(token) == 0 or code.count(token) != source.count(token):
				return ""
	return code


# 保留同一份地类、噪声、霓虹、标线和场地参数，避免样本用到默认纹理或不同的湿度档位。
func _ground_copy(core: ShaderMaterial, shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for key: String in KEYS:
		var value: Variant = core.get_shader_parameter(key)
		if value != null:
			mat.set_shader_parameter(key, value)
	return mat


# 预先读真实分类图，不依赖烘焙序号。按着色器的世界坐标映射外扩一格，保守避开水边。
func _dry_tiles(terrain: Node, core: ShaderMaterial, shader: Shader) -> ShaderMaterial:
	var image := (core.get_shader_parameter("cls_l") as Texture2D).get_image()
	if image == null or image.get_format() != Image.FORMAT_RGBA8:
		return null
	var org: Vector2 = core.get_shader_parameter("org")
	var size: Vector2 = core.get_shader_parameter("size_m")
	var texels := Vector2(image.get_size()) / size
	var last := image.get_size() - Vector2i.ONE
	var pixels := image.get_data()
	var dry := _ground_copy(core, shader)
	var count := 0
	var total := 0
	for tile: MeshInstance3D in terrain.get_children():
		if tile.material_override != core:
			continue
		total += 1
		var box := tile.global_transform * tile.mesh.get_aabb()
		var lo := Vector2i(((Vector2(box.position.x, box.position.z) - org) * texels).floor()) - Vector2i.ONE
		var hi := Vector2i(((Vector2(box.end.x, box.end.z) - org) * texels).floor()) + Vector2i.ONE
		# 与外圈的接缝处更换材质会影响同深度的先后。超出分类图的块必须保留原程序和原材质。
		if lo.x < 0 or lo.y < 0 or hi.x > last.x or hi.y > last.y:
			continue
		var water := false
		for z in range(lo.y, hi.y + 1):
			var start := z * image.get_width()
			for x in range(lo.x, hi.x + 1):
				if pixels[(start + x) * 4] == 1:
					water = true
					break
			if water:
				break
		if not water:
			tile.material_override = dry
			count += 1
	print("PF113CG dry=", count, " core=", total, " original=", total - count)
	return dry if count > 0 and count < total else null


func _pair(old_shader: Shader, override_right: Shader, dry_shader: Shader) -> void:
	var data := Data.new()
	if not data.load_all():
		failed = true
		return
	var world := World3D.new()
	for i in 2:
		var vp := SubViewport.new()
		vp.world_3d = world
		vp.size = root.size
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		views.append(vp)
		var eye := Camera3D.new()
		# 原月光实例在第一层。两台相机都必须看见它，只有地面分别放入第二、第三层。
		eye.cull_mask = 1 | (2 << i)
		eye.fov = 62.0
		eye.far = 6000.0
		vp.add_child(eye)
		eye.make_current()
		eyes.append(eye)
	# 只借现有地表和灯光建造函数。禁止启动导航、角色、敌人和房间，让两次采样只差地面着色器。
	var level := Level.new()
	level.room_candidate = true
	level.mobile = true
	level.data = data
	var tw: Dictionary = data.meta["tower"]
	level.tower_pos = Vector3(tw["x"], tw["y0"], tw["z"])
	views[0].add_child(level)
	level._noise = level._noise_tex(0.03, 3, 11)
	level._build_env()
	level._build_terrain()
	var terrain := level.get_node("Terrain")
	var mats := {}
	var core: ShaderMaterial
	if terrain.get_child_count() != 128:
		printerr("PF113CG 地表块数不符")
		failed = true
		return
	for tile: MeshInstance3D in terrain.get_children():
		var mat := tile.material_override as ShaderMaterial
		if not mats.has(mat) and mat.shader.resource_path != SHADER:
			printerr("PF113CG 材质路径不符")
			failed = true
			return
		if not mats.has(mat):
			var ref := ShaderMaterial.new()
			ref.shader = old_shader
			for key: String in KEYS:
				var value: Variant = mat.get_shader_parameter(key)
				if value != null:
					ref.set_shader_parameter(key, value)
			mats[mat] = ref
			if override_right != null:
				mat.shader = override_right
				for key: String in KEYS:
					var value: Variant = ref.get_shader_parameter(key)
					if value != null:
						mat.set_shader_parameter(key, value)
			if mat.get_shader_parameter("core") == true:
				core = mat
		tile.layers = 4
		var copy := MeshInstance3D.new()
		copy.mesh = tile.mesh
		copy.layers = 2
		copy.cast_shadow = tile.cast_shadow
		copy.material_override = mats[mat]
		copy.transform = tile.transform
		terrain.add_child(copy)
	if mats.size() != 2 or core == null:
		printerr("PF113CG 内外圈地面材质不符")
		failed = true
		return
	if dry_shader != null:
		# 负对照也仅关闭候选格的溢光，不能用原程序仍在画的水边格冒充候选已通过。
		core = _dry_tiles(terrain, core, dry_shader)
		if core == null:
			printerr("PF113CG 干区分类图或分组无效")
			failed = true
			return
	# 噪声图在后台生成。未就绪时两边可能同用占位贴图，看似一致却漏验真实碎石和水面。
	var sky_mat := level.env.sky.sky_material as ShaderMaterial
	var clouds := sky_mat.get_shader_parameter("cloud_noise") as NoiseTexture2D
	for i in 600:
		if level._noise.get_image() != null and clouds.get_image() != null:
			break
		await process_frame
		if i == 599:
			printerr("PF113CG 噪声图未就绪")
			failed = true
			return
	# 与真实入口一致，出生纵坐标来自地表采样加 5 厘米，不能直接用元数据里的标高。
	level._pick_spawn()
	var spawn := level.spawn_point()
	var yaw := level.spawn_yaw()
	# 中、远机位沿用路线的出生点与朝向。近处加一处专看路缘和接缝的低空视角。
	for entry: Array in [["low", 5.0, -0.45], ["mid", 90.0, -0.50], ["far", 200.0, -0.42]]:
		var pose := Transform3D(Basis.from_euler(Vector3(entry[2], yaw, 0.0)), spawn + Vector3.UP * float(entry[1]))
		for eye in eyes:
			eye.transform = pose
		for vp in views:
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for i in 12:
			await RenderingServer.frame_post_draw
		var label: String = entry[0]
		print("PF113CG view=", label, " at=", pose.origin, " yaw=", yaw, " pitch=", entry[2])
		if label == "low":
			# 负对照排除空图、层遮罩串用、或两台相机误看同一材质。只在探针中短暂去掉候选地面溢光。
			core.set_shader_parameter("glow_k", 0.0)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			if views[0].get_texture().get_image().get_data() == views[1].get_texture().get_image().get_data():
				printerr("PF113CG 负对照没有产生像素差")
				failed = true
			core.set_shader_parameter("glow_k", 1.0)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
		_pixels(label)
		for index: int in [0, 1, 1, 0]:
			await _sample(label, index)


func _pixels(label: String) -> void:
	# 同一帧读回，不改动画时间。输出原图、差值数量和最坏通道，不能把只看截图当成像素一致。
	var pair: Array[PackedByteArray] = []
	for i in 2:
		var img := views[i].get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var file := out.path_join(label + ("-a.png" if i == 0 else "-b.png"))
		if img.get_size() != root.size or FileAccess.file_exists(file) or img.save_png(file) != OK:
			printerr("PF113CG 图像尺寸不符、重名或保存失败 ", file)
			failed = true
			return
		pair.append(img.get_data())
	var count := 0
	var peak := 0
	var total := 0
	var a := pair[0]
	var b := pair[1]
	if a != b:
		for i in range(0, a.size(), 3):
			var r := absi(a[i] - b[i])
			var g := absi(a[i + 1] - b[i + 1])
			var z := absi(a[i + 2] - b[i + 2])
			if r + g + z > 0:
				count += 1
				total += r + g + z
				peak = maxi(peak, maxi(r, maxi(g, z)))
		failed = true
	print("PF113CG pixels=", label, " changed=", count, " peak=", peak, " mae=", float(total) / a.size())


func _sample(label: String, active: int) -> void:
	for i in 2:
		views[i].render_target_update_mode = SubViewport.UPDATE_ALWAYS if i == active else SubViewport.UPDATE_DISABLED
	for i in 10:
		await RenderingServer.frame_post_draw
	var samples := PackedInt64Array()
	var start := Time.get_ticks_usec()
	for i in frames:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		samples.append(now - start)
		start = now
	samples.sort()
	print("PF113CG timing=", label, " side=", "A" if active == 0 else "B", " n=", frames,
			" p50_us=", samples[ceili(frames * 0.50) - 1], " p95_us=", samples[ceili(frames * 0.95) - 1], " max_us=", samples[-1])
