extends SceneTree
## 在同一输出目录先跑 --pf113a-baseline 再跑默认建法，保留两组 PNG 和逐机位差异统计。
## 只挂正式房间地图，避开联网、人物和提示文字随时刻变化带来的误差。

const Factory := preload("res://scripts/net_v2/nyc_view.gd")
const Level := preload("res://scripts/nyc/ny_level.gd")
const Route := preload("res://_tasks/sim_test/map_route.gd")
const PACK := "map_nyc"

var _dir := ""
var _mode := ""
var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _views(level: Level) -> Dictionary:
	var poses := {}
	var spawn := level.spawn_point()
	for v: Array in Route.VIEWS:
		var basis := Basis.from_euler(Vector3(float(v[2]), level.spawn_yaw(), 0.0))
		var eye := spawn + Vector3.UP * float(v[1])
		if v[0] == "near":
			# 取黑鲨路线 nyc.near 的稳定机位 (10,25.6,-129)，避免无角色时跟拍相机缺少目标。
			eye = Vector3(spawn.x, 25.6, spawn.z - float(v[3]))
		poses[v[0]] = Transform3D(basis, eye)
	# 沿实际旋转边界内侧一米向南看，能同时看到城市边、河面和外圈衬底。
	var data := level.data
	var uv := data.to_px(932.7, -1480.8)
	uv.x = data._n - Level.EDGE - 1.0
	var p := data.from_px(uv)
	var q := data.from_px(uv + Vector2(-185, 540))
	poses["edge"] = Transform3D(Basis.IDENTITY, Vector3(p.x, 210, p.y)).looking_at(Vector3(q.x, 42, q.y))
	# 核心区南接缝在 z=512，俯视同时覆盖两层地面和近侧帝国大厦。
	poses["seam"] = Transform3D(Basis.IDENTITY, Vector3(-124, 470, 650)).looking_at(Vector3(-88, 65, 490))
	return poses


func _settle(level: Level) -> bool:
	var sky := level.env.sky.sky_material as ShaderMaterial
	var terrain := level.get_node("Terrain").get_child(0) as MeshInstance3D
	var ground := terrain.material_override as ShaderMaterial
	var water := (level.get_node("River") as MeshInstance3D).material_override as ShaderMaterial
	var textures: Array[NoiseTexture2D] = [sky.get_shader_parameter("cloud_noise"),
			ground.get_shader_parameter("noise_tex"), water.get_shader_parameter("wave_noise")]
	# 只复制测试实例的水面着色器，固定波纹相位，保留原有颜色、距离场与噪声。
	if not water.shader.code.contains("float t = TIME;"):
		return false
	var still := water.shader.duplicate() as Shader
	still.code = water.shader.code.replace("float t = TIME;", "float t = 0.0;")
	water.shader = still
	var deadline := Time.get_ticks_msec() + 30000
	for tex in textures:
		if tex == null:
			return false
		while tex.get_image() == null:
			if Time.get_ticks_msec() >= deadline:
				return false
			await process_frame
	await level.prewarm()
	return true


func _compare(img: Image, key: String) -> void:
	var path := _dir.path_join("base_" + key + ".png")
	if not FileAccess.file_exists(path):
		_bad += 1
		printerr("PF113a NO_BASE ", key)
		return
	var base := Image.load_from_file(path)
	if base == null or base.get_size() != img.get_size():
		_bad += 1
		printerr("PF113a 基线文件或尺寸不匹配 ", key)
		return
	base.convert(Image.FORMAT_RGB8)
	var a := base.get_data()
	var b := img.get_data()
	var peak := 0
	var changed := 0
	var over := 0
	var total := 0
	# 报原始差值，不把像素阈值替代视觉结论。八级以上的差异另计便于定位明显变化。
	if a != b:
		for i in range(0, a.size(), 3):
			var r := absi(int(a[i]) - int(b[i]))
			var g := absi(int(a[i + 1]) - int(b[i + 1]))
			var blue := absi(int(a[i + 2]) - int(b[i + 2]))
			total += r + g + blue
			var d := maxi(r, maxi(g, blue))
			peak = maxi(peak, d)
			changed += int(d > 0)
			over += int(d > 8)
	print("PF113a DIFF ", key, " changed=", changed, " over8=", over, " peak=", peak, " mean=", float(total) / a.size())


func _shoot(rig: CameraRig, key: String, pose: Transform3D) -> void:
	rig.global_transform = pose
	# 换镜后等阴影、背景和材质都渲染，再检查连续两张图，防止把加载中的半帧当基线。
	for i in 8:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		_bad += 1
		return
	img.convert(Image.FORMAT_RGB8)
	var stable := false
	for i in 6:
		await RenderingServer.frame_post_draw
		var next := root.get_texture().get_image()
		next.convert(Image.FORMAT_RGB8)
		stable = img.get_data() == next.get_data()
		img = next
		if stable:
			break
	var path := _dir.path_join(_mode + "_" + key + ".png")
	# 窗口失去绘制能力时可能连续得到相同的空帧，不能算作两条路径相同。
	var colors := {}
	for y in range(0, img.get_height(), 24):
		for x in range(0, img.get_width(), 24):
			colors[img.get_pixel(x, y).to_rgba32()] = true
	if img.save_png(path) != OK or not stable or colors.size() < 8 or root.get_camera_3d() != rig.cam:
		_bad += 1
	print("PF113a SHOT ", key, " eye=", pose.origin, " size=", img.get_size(), " stable=", stable, " colors=", colors.size(), " file=", path)
	if _mode == "staged":
		_compare(img, key)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_dir = arg.trim_prefix("--out=").replace("\\", "/").simplify_path()
	if DisplayServer.get_name() == "headless" or not _dir.is_absolute_path() or DirAccess.make_dir_recursive_absolute(_dir) != OK:
		printerr("PF113a 需要可渲染窗口和 --out=绝对路径")
		quit(1)
		return
	var content := root.get_node("Content")
	content.call("ensure", PACK)
	if not await content.call("wait_ready", PACK):
		quit(1)
		return
	var level := Factory.create_view(content, "res://scripts/nyc/ny_level.gd") as Level
	if level == null:
		content.call("release", PACK)
		quit(1)
		return
	_mode = "base" if level.data.baseline else "staged"
	var rig := CameraRig.new()
	rig.capture_mouse = false
	root.add_child(rig)
	# 只停相机跟随，让 Camera3D 继续参与实际的窗口绘制。
	rig.set_process(false)
	level.mobile = true
	root.add_child(level)
	level.activate_view(null, rig)
	level.set_navigation(false)
	# 不让两次进图的不同速度触发稳帧降档，地图本身的手机档、灯光和雾保持不变。
	var pk := level.get_node_or_null("PkLevel")
	if pk != null:
		pk.process_mode = Node.PROCESS_MODE_DISABLED
	for child in level.get_children():
		if child is CanvasLayer:
			child.visible = false
	var deadline := Time.get_ticks_msec() + 120000
	while not level.view_ready() and not level.view_failed() and Time.get_ticks_msec() < deadline:
		await process_frame
	if level.view_ready() and await _settle(level):
		print("PF113a PROFILE ", _mode, " renderer=", RenderingServer.get_current_rendering_method(), " scale=", root.scaling_3d_scale,
				" far=", rig.cam.far, " fov=", rig.cam.fov, " shadow=", level.sun.directional_shadow_max_distance, " fog=", level.env.fog_depth_end)
		var views := _views(level)
		for key: String in views:
			await _shoot(rig, key, views[key])
	else:
		_bad += 1
		printerr("PF113a 地图、噪声或水面未就绪")
	level.free()
	rig.free()
	content.call("release", PACK)
	print("PF113a VISUAL ", _mode, " errors=", _bad)
	quit(0 if _bad == 0 else 1)
