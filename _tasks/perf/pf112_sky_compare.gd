extends SceneTree
## 两种天空程序都触发过长编译，要对照同帧可见天空及引擎实际生成的反射全景。
## 仅在本机窗口运行。读回与截图有同步开销，本探针不用于估算帧时和编译时间。

const Mood := preload("res://scripts/city/city_mood.gd")
const SOURCE := "res://shaders/city/city_sky.gdshader"
const SIZE := Vector2i(1280, 720)
const PANO := Vector2i(256, 128)
var views: Array[SubViewport] = []
var eyes: Array[Camera3D] = []
var suns: Array[DirectionalLight3D] = []
var programs: Array[Shader] = []
var out := ""
var failed := false
var pairs := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var path := ""
	var pair := "AB"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pf112-sky-old="):
			path = arg.trim_prefix("--pf112-sky-old=")
		elif arg.begins_with("--pf112-sky-out="):
			out = arg.trim_prefix("--pf112-sky-out=")
		elif arg.begins_with("--pf112-sky-pair="):
			pair = arg.trim_prefix("--pf112-sky-pair=")
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(path) or not out.is_absolute_path():
		printerr("PF112SKY 需要渲染窗口、冻结版文件和输出目录绝对路径")
		quit(2)
		return
	var old := FileAccess.get_file_as_string(path).replace("\r", "")
	var candidate := FileAccess.get_file_as_string(SOURCE).replace("\r", "")
	if old == candidate or not old.contains("vec3 cube_dir(") or not candidate.contains("vec3 cube_dir(") or pair not in ["AB", "AA", "BB"]:
		printerr("PF112SKY 两份独立源码或对照组参数无效")
		quit(2)
		return
	if DirAccess.dir_exists_absolute(out) or DirAccess.make_dir_recursive_absolute(out) != OK:
		printerr("PF112SKY 请给未使用的输出目录，避免覆盖证据")
		quit(2)
		return
	print("PF112SKY pair=", pair, " A=", old.sha256_text(), " B=", candidate.sha256_text())
	var noise := _cloud()
	# 噪声异步生成，等真实图像到位后再为两侧建天，避免反射贴图用到临时占位纹理。
	for i in 600:
		if noise.get_image() != null:
			break
		await process_frame
	if noise.get_image() == null:
		printerr("PF112SKY 云纹理未就绪")
		quit(2)
		return
	_build(candidate if pair == "BB" else old)
	_build(old if pair == "AA" else candidate)
	var prior_screen := PackedByteArray()
	var prior_pano := PackedByteArray()
	for mood: String in ["old", "day", "dusk", "night"]:
		var preset: Dictionary = Mood.PRESETS.get(mood, {})
		var sd: Vector3 = preset.get("sun", Vector3(-0.90, 0.42, -0.10))
		sd = sd.normalized()
		for i in 2:
			_set_sky(i, preset.get("sky", {}), sd, noise)
		# 固定地平线验证换氛围生效，夜空另覆盖四方、天顶、面缝和主星。
		var angles: Dictionary = {"level": Vector3.FORWARD, "light": sd, "top": Vector3.UP}
		if mood == "night":
			angles.merge({"east": Vector3(1, 0.4, 0), "west": Vector3(-1, 0.4, 0),
					"south": Vector3(0, 0.4, 1), "seam": Vector3.ONE, "pole": Vector3(-0.78, 0.55, -0.30)})
		for angle: String in angles:
			var axis := Vector3.FORWARD if angle == "top" else Vector3.UP
			for eye in eyes:
				eye.look_at(angles[angle], axis)
			for wait in (6 if angle == "level" else 2):
				await RenderingServer.frame_post_draw
			var screen := _check(mood + "_" + angle, views[0].get_texture().get_image(), views[1].get_texture().get_image(), SIZE)
			if angle == "level":
				var pano := _check(mood + "_cube", _pano(0), _pano(1), PANO)
				if screen == prior_screen or pano == prior_pano:
					printerr("PF112SKY 换预设后画面或反射全景未更新 ", mood)
					failed = true
				prior_screen = screen
				prior_pano = pano
	for view in views:
		view.queue_free()
	await process_frame
	await process_frame
	print("PF112SKY ", pair, " pairs=", pairs, " ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _cloud() -> NoiseTexture2D:
	# 对齐 city_level_env._build_env 的云图，不另选一张会改变边缘导数的测试纹理。
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.0065
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 5
	fn.fractal_gain = 0.5
	fn.seed = 31
	nt.noise = fn
	return nt


func _build(code: String) -> void:
	# 分开世界、相机和日光，避免后创建的天空或日光覆盖另一个视口。
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.world_3d = World3D.new()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	views.append(vp)
	var eye := Camera3D.new()
	eye.fov = 94.0
	vp.add_child(eye)
	eye.make_current()
	eyes.append(eye)
	var sun := DirectionalLight3D.new()
	vp.add_child(sun)
	suns.append(sun)
	var shader := Shader.new()
	shader.code = code
	programs.append(shader)


func _set_sky(i: int, params: Dictionary, sd: Vector3, noise: NoiseTexture2D) -> void:
	# 每个预设从材质默认值开始，避免夜间参数残留在另一时段；飞机云法线按 CityMood.apply 计算。
	suns[i].transform = Transform3D(Basis.looking_at(-sd, Vector3.UP), Vector3.ZERO)
	sd = suns[i].transform.basis.z.normalized()
	var mat := ShaderMaterial.new()
	mat.shader = programs[i]
	mat.set_shader_parameter("cloud_noise", noise)
	for k: String in params:
		mat.set_shader_parameter(k, params[k])
	if float(params.get("trail_k", 0.0)) > 0.0:
		var a := (sd + Vector3(0.0, 0.55, 0.0) + sd.cross(Vector3.UP) * 0.5).normalized()
		var b := (sd * 0.3 + Vector3(0.0, 1.0, 0.0) - sd.cross(Vector3.UP) * 0.9).normalized()
		mat.set_shader_parameter("trail_n", a.cross(b).normalized())
	var sky := Sky.new()
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	eyes[i].environment = env


func _pano(i: int) -> Image:
	return RenderingServer.sky_bake_panorama(eyes[i].environment.sky.get_rid(), 1.0, false, PANO)


func _check(tag: String, a: Image, b: Image, size: Vector2i) -> PackedByteArray:
	pairs += 1
	if a == null or b == null or a.get_size() != size or b.get_size() != size or a.get_format() != b.get_format():
		printerr("PF112SKY 读回失败 ", tag)
		failed = true
		return PackedByteArray()
	# 先对照原始字节，浮点全景不能降成八位后再判等；只有存图时才转格式。
	var raw := a.get_data()
	var equal := raw == b.get_data()
	var changed := 0
	var peak := 0.0
	if not equal:
		failed = true
		for y in size.y:
			for x in size.x:
				var ca := a.get_pixel(x, y)
				var cb := b.get_pixel(x, y)
				if ca != cb:
					changed += 1
					for c in 4:
						peak = maxf(peak, absf(ca[c] - cb[c]))
	print("PF112SKY ", tag, " equal=", equal, " diff_px=", changed, " peak=", peak, " format=", a.get_format())
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	if a.save_png(out.path_join(tag + "_L.png")) != OK or b.save_png(out.path_join(tag + "_R.png")) != OK:
		printerr("PF112SKY 截图失败 ", tag)
		failed = true
	return raw
