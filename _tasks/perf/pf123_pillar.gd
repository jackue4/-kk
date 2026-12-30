extends SceneTree
## 在兼容渲染器同一帧比较新旧天门分层，不依赖关卡、玩家或存档。
## --pf123-reference=冻结副本的旧版光柱文件绝对路径。仅接受核过的原文，防止误把同一版比两次。
## --pf123-shaders=冻结副本的着色器绝对目录，同时测长剑光、剑身、光圈和光波。两组参数可一起用。
## --pf123-trail=冻结剑迹绝对路径。另测首刀、副弧、对称剑气、直光带，避免只测默认参数漏掉分支。
const TRAIL_BEFORE := "b6192a9a4ef8cae70120485fbef943c11d141f2b30adc8bbb7e4b8c8e457a84e"
const TRAIL_CASES := ["trail", "echo", "symmetric", "mirror"]
const LAYERS := {
	"long": "1a3213a8db202779b963927689e69b59343d23a06cbadb6c6495334045a0ef56",
	"blade": "a78a7e0ac790d157c6d54a61e8cfc48f8a5e53d1bdc4be57a9f9b9914a4b27da",
	"halo": "fdc4d40ceb406be80e14400dc0d11487254634ed4302a5885e731c9ee04b0f13",
	"wave": "ea4e27d2ccc085784c59a4a69d33dd001109405f42e93b5278e81fe1125d6d00",
}
const BEFORE := "466e0d4017ffd9b9e8e679ab18015ac397447e107a4330eda6aa40a58d5cb61f"
const SIZE := Vector2i(416, 480)


func _initialize() -> void:
	_compare.call_deferred()


func _view(shader: Shader, kind: String) -> SubViewport:
	# 两个独立世界同构，使用实际 104 × 120 面片。正交画满视口便于逐像素比较透明边缘与核心。
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	var eye := Camera3D.new()
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.size = 120.0
	eye.position = Vector3(0.0, 0.0, 150.0)
	vp.add_child(eye)
	eye.current = true
	var plane := MeshInstance3D.new()
	plane.name = "Pillar"
	var quad := QuadMesh.new()
	quad.size = Vector2(104.0, 120.0)
	plane.mesh = quad
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = shader
	if kind == "pillar":
		mat.set_shader_parameter("len", 120.0)
		mat.set_shader_parameter("wid", 104.0)
	elif kind == "halo":
		# 光圈按摄像机方向裁掉背面或正面，倾斜面片以便两侧都有可见像素。
		plane.rotation.x = -0.48
	mat.render_priority = 1
	plane.material_override = mat
	vp.add_child(plane)
	return vp


func _stage(vp: SubViewport, kind: String, index: int, u: float, seed: float) -> void:
	# 对照 cg_gate._silks_tick 的展宽、上升和消散过程。两视口共享同一帧的 TIME，不替换任何着色表达式。
	var mat := (vp.get_node("Pillar") as MeshInstance3D).material_override as ShaderMaterial
	mat.set_shader_parameter("seed", seed * 10.0 if TRAIL_CASES.has(kind) else seed)
	# 除原版光柱时间点，取 cg_gate 各层的展开、凝结、消散及两侧裁切参数，避免仅测默认的静态图。
	match kind:
		"trail", "echo", "symmetric", "mirror":
			# 四组沿用真实的刀头扫过、拖尾和散尽前参数。统一铺开整块纹理坐标域，放大丝线边缘差异。
			mat.set_shader_parameter("age", u)
			mat.set_shader_parameter("arc_len", 8.0 if kind == "mirror" else deg_to_rad(150.0))
			if kind == "echo" or kind == "mirror":
				mat.set_shader_parameter("sweep", 0.34 if kind == "echo" else 0.2)
				mat.set_shader_parameter("thick", 0.2 if kind == "echo" else 1.0)
				mat.set_shader_parameter("threads", 0.0)
				mat.set_shader_parameter("halo", 0.3 if kind == "echo" else 0.0)
				mat.set_shader_parameter("linger", 0.8)
				mat.set_shader_parameter("mirror", 1.0 if kind == "mirror" else 0.0)
			elif kind == "symmetric":
				mat.set_shader_parameter("sym", 1.0)
				mat.set_shader_parameter("thick", 1.0)
				mat.set_shader_parameter("halo", 0.7)
		"long":
			mat.set_shader_parameter("open", [0.6, 0.42, 0.7, 1.0, 1.0][index])
			mat.set_shader_parameter("heat", [1.0, 1.0, 0.5, 0.0, 0.0][index])
			mat.set_shader_parameter("lead", 1.0 if seed < 0.5 else -1.0)
			mat.set_shader_parameter("rise", 0.4 if index == 0 else 1.0)
			mat.set_shader_parameter("fade", 0.5 if index == 4 else 0.0)
		"blade":
			mat.set_shader_parameter("form", [0.25, 0.65, 1.0, 1.0, 1.0][index])
			mat.set_shader_parameter("jet", 1.0 if index < 2 else 0.7)
			mat.set_shader_parameter("heat", 1.0 if index > 2 else 0.0)
			mat.set_shader_parameter("fade", 0.5 if index == 4 else 0.0)
		"halo":
			mat.set_shader_parameter("arc", 0.9 if index < 3 else 0.6)
			mat.set_shader_parameter("thick", 0.026 if index < 3 else 0.022)
			mat.set_shader_parameter("spin", seed + float(index) * 0.11)
			mat.set_shader_parameter("cut", [0.0, 1.0, -1.0, 1.0, -1.0][index])
		"wave":
			mat.set_shader_parameter("w0", 0.25 if index < 3 else 0.8)
			mat.set_shader_parameter("w1", 0.9 if index < 3 else 0.0)
			mat.set_shader_parameter("flow", 9.0)
			mat.set_shader_parameter("open", 0.6 if index == 0 else 1.0)
			mat.set_shader_parameter("rise", 0.4 if index == 0 else 1.0)
			mat.set_shader_parameter("fade", 0.5 if index == 4 else 0.0)
		"pillar":
			var opening := 1.0 - pow(1.0 - clampf(u / 0.05, 0.0, 1.0), 2.6)
			opening *= 1.0 + 0.5 * (1.0 - clampf(u / 0.25, 0.0, 1.0))
			mat.set_shader_parameter("open", opening)
			mat.set_shader_parameter("rise", clampf(u / 0.1, 0.0, 1.0))
			mat.set_shader_parameter("fade", clampf((u - 1.25) / 0.6, 0.0, 1.0))
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _compare() -> void:
	var files := {}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf123-reference="):
			files["pillar"] = arg.trim_prefix("--pf123-reference=")
		elif arg.begins_with("--pf123-trail="):
			for kind: String in TRAIL_CASES:
				files[kind] = arg.trim_prefix("--pf123-trail=")
		elif arg.begins_with("--pf123-shaders="):
			for kind: String in LAYERS:
				files[kind] = arg.trim_prefix("--pf123-shaders=").path_join("cg_gate_" + kind + ".gdshader")
	if files.is_empty() or DisplayServer.get_name() == "headless":
		printerr("PF123 PILLAR 需要原版路径和窗口渲染器")
		quit(2)
		return
	var count := 0
	for kind: String in files:
		var result: int = await _one(kind, str(files[kind]))
		if result != 15:
			printerr("PF123 PILLAR 失败 ", kind)
			quit(1)
			return
		count += result
	print("PF123 PILLAR pairs=", count, " ok=true")
	quit(0)


func _one(kind: String, reference: String) -> int:
	# 只从已核过摘要的冻结文本构造对照，候选通过实际工程路径加载，共用文件缺失也要报错。
	var trail := TRAIL_CASES.has(kind)
	var path := "res://shaders/cg_trail.gdshader" if trail else "res://shaders/cg_gate_" + kind + ".gdshader"
	if not FileAccess.file_exists(reference) or not FileAccess.file_exists(path):
		return -1
	var digest := TRAIL_BEFORE if trail else (BEFORE if kind == "pillar" else str(LAYERS[kind]))
	var source := FileAccess.get_file_as_string(reference).replace("\r\n", "\n")
	var current := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
	if source.sha256_text() != digest or current == source or current.is_empty():
		printerr("PF123 PILLAR 参照不是冻结原版或候选无差异")
		return -1
	var prior := Shader.new()
	prior.code = source
	var actual := load(path) as Shader
	if actual == null:
		return -1
	var a := _view(prior, kind)
	var b := _view(actual, kind)
	var passed := true
	var count := 0
	await process_frame
	var stages := [0.08, 0.24, 0.4, 0.67, 0.88] if trail else [0.03, 0.08, 0.6, 1.42, 1.61]
	for seed: float in [0.0, 0.579, 0.9999]:
		for u: float in stages:
			_stage(a, kind, count % 5, u, seed)
			_stage(b, kind, count % 5, u, seed)
			await RenderingServer.frame_post_draw
			var left := a.get_texture().get_image()
			var right := b.get_texture().get_image()
			if left == null or right == null or left.get_size() != SIZE or right.get_size() != SIZE:
				printerr("PF123 PILLAR 渲染结果缺失")
				return -1
			left.convert(Image.FORMAT_RGBA8)
			right.convert(Image.FORMAT_RGBA8)
			var old := left.get_data()
			var candidate := right.get_data()
			var active := 0
			var different := 0
			# 同时防止空图或全屏错误材质被算作相同。每个像素的 RGBA 四通道都参与比较。
			for j in range(0, old.size(), 4):
				if old[j + 3] > 0:
					active += 1
				if old[j] != candidate[j] or old[j + 1] != candidate[j + 1] or old[j + 2] != candidate[j + 2] or old[j + 3] != candidate[j + 3]:
					different += 1
			if different != 0 or active == 0 or active >= SIZE.x * SIZE.y:
				passed = false
			count += 1
			print("PF123 PILLAR seed=", seed * 10.0 if trail else seed, " u=", u, " active=", active, " different=", different, " kind=", kind)
			await process_frame
	a.queue_free()
	b.queue_free()
	await process_frame
	return count if passed else -1
