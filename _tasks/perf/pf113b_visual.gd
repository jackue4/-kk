extends SceneTree
## 同一目录先跑 --pf113b-baseline 再跑默认。取正式联机视图，避免单机搜撤、联网和随机房间出生点干扰建场对照。
const Bridge := preload("res://scripts/sfgate/sf_bridge.gd")
const View := preload("res://scripts/net_v2/sfgate_view.gd")
const Level := preload("res://scripts/sfgate/sf_level.gd")
const Damage := preload("res://scripts/net_v2/sf_damage.gd")
const Pack := preload("res://scripts/content/level_pack.gd")
const Route := preload("res://_tasks/sim_test/map_route.gd")
const PACK := "map_sfgate"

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
			# 固定在作者南引桥出生点，依照地面相机的取景中心和后移量摆放，避免模拟跟随和遮挡插值。
			eye += Vector3.UP * 1.45 + basis * Vector3(0.0, 0.3, float(v[3]))
		poses[v[0]] = Transform3D(basis, eye)
	# 沿主跨向北俯视断口与桥面残骸，再从海面上方回看南塔底座、横撑和桥底。
	var bridge := level.bridge as Bridge
	var road: Vector3 = bridge.at_s(1440.0)[0]
	var gap: Vector3 = bridge.at_s(1385.0)[0]
	poses["deck"] = Transform3D(Basis.IDENTITY, road + Vector3(-4, 17, 0)).looking_at(gap)
	poses["under"] = Transform3D(Basis.IDENTITY, Vector3(-124, 13, -519)).looking_at(Vector3(-116, 40, -417))
	return poses


func _settle(level: Level) -> bool:
	var sky := level.env.sky.sky_material as ShaderMaterial
	var terrain := level.get_node("Terrain").get_child(0) as MeshInstance3D
	var ground := terrain.material_override as ShaderMaterial
	var water := (level.get_node("Sea") as MeshInstance3D).material_override as ShaderMaterial
	var smoke := (level.get_node("GoldenGate/Wreck/Smoke") as MultiMeshInstance3D).material_override as ShaderMaterial
	var textures: Array[NoiseTexture2D] = [sky.get_shader_parameter("cloud_noise"),
			ground.get_shader_parameter("noise_tex"), water.get_shader_parameter("wave_noise")]
	# 两条建场路径耗时不同，只冻结测试实例的海浪和烟火相位，不改资源和照明。
	for mat: ShaderMaterial in [water, smoke]:
		if not mat.shader.code.contains("TIME"):
			return false
		var still := mat.shader.duplicate() as Shader
		still.code = mat.shader.code.replace("TIME", "1.0")
		mat.shader = still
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


func _probe(level: Level, fixed_count: int) -> PackedByteArray:
	# 原 verify 只问盒中心。另查坡的两端、柱脚同一高度的内外缘，防止中心相同却沿局部轴错位。
	var d := level.data
	var samples := PackedFloat64Array()
	var slopes := 0
	var piers := 0
	for i in fixed_count:
		var pier := i >= d.first_pier
		if not pier and d.by1a[i] == d.by1b[i]:
			continue
		if pier:
			piers += 1
		else:
			slopes += 1
		var axis := Vector2(d.bc[i], d.bs[i])
		for side: float in [-1.0, 1.0]:
			for extent: float in ([d.bhx[i] - 0.1, d.bhx[i] + 0.1] if pier else [d.bhx[i] * 0.85]):
				var p := Vector2(d.bx[i], d.bz[i]) + axis * side * extent
				var top := lerpf(d.by1a[i], d.by1b[i], (1.0 + side * extent / d.bhx[i]) * 0.5)
				var y := (d.by0[i] + top) * 0.5 if pier else top - 0.1
				samples.append(level.floor_at(p.x, p.y, y))
				samples.append(level._sc(p.x, p.y, d.by0[i] - 0.1))
				samples.append(float(level.solid_at(Vector3(p.x, y, p.y))))
				samples.append(float(level.solid_at(Vector3(p.x, top + 0.1, p.y))))
	if slopes == 0 or piers == 0:
		_bad += 1
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(samples.to_byte_array())
	var digest := ctx.finish()
	print("PF113b PROBE slopes=", slopes, " piers=", piers, " sites=", samples.size() / 4, " sha=", digest.hex_encode())
	return digest


func _compare(img: Image, key: String) -> void:
	var path := _dir.path_join("base_" + key + ".png")
	if not FileAccess.file_exists(path):
		_bad += 1
		printerr("PF113b NO_BASE ", key)
		return
	var base := Image.load_from_file(path)
	if base == null or base.get_size() != img.get_size():
		_bad += 1
		printerr("PF113b 基线文件或尺寸不匹配 ", key)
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
	print("PF113b DIFF ", key, " changed=", changed, " over8=", over, " peak=", peak, " mean=", float(total) / a.size())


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
	print("PF113b SHOT ", key, " eye=", pose.origin, " size=", img.get_size(), " stable=", stable, " colors=", colors.size(), " file=", path)
	if _mode == "staged":
		_compare(img, key)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_dir = arg.trim_prefix("--out=").replace("\\", "/").simplify_path()
	if DisplayServer.get_name() == "headless" or not _dir.is_absolute_path() or DirAccess.make_dir_recursive_absolute(_dir) != OK:
		printerr("PF113b 需要可渲染窗口和 --out=绝对路径")
		quit(1)
		return
	var content := root.get_node("Content")
	content.call("ensure", PACK)
	if not await content.call("wait_ready", PACK):
		quit(1)
		return
	# 与主入口一样准备一份地面供桥、护瞳晶和楼共用，在运行时追加残骸前记录静态盒子上限。
	var prepared := Pack.prepare(content, PACK)
	if prepared == null:
		content.call("release", PACK)
		quit(1)
		return
	var fixed_count := int(prepared.call("box_count"))
	var view := View.new()
	view.source = Level
	view.data = Damage.ground_layer(prepared)
	# 只提供房间入口需要的玩家字段，不启动角色逻辑、控制器或角色绘制。
	var avatar := CharacterBody3D.new()
	avatar.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(avatar)
	avatar.set_script(load("res://scripts/player.gd"))
	var rig := CameraRig.new()
	rig.capture_mouse = false
	root.add_child(rig)
	rig.set_process(false)
	root.add_child(view)
	seed(11320261218)
	view.activate_view(avatar, rig)
	view.set_navigation(false)
	var level := view._scene as Level
	_mode = "staged" if level._staged else "base"
	var before := _probe(level, fixed_count)
	var deadline := Time.get_ticks_msec() + 120000
	while not view.view_ready() and not view.view_failed() and Time.get_ticks_msec() < deadline:
		await process_frame
	if view.view_ready() and await _settle(level):
		print("PF113b PROFILE ", _mode, " renderer=", RenderingServer.get_current_rendering_method(), " scale=", root.scaling_3d_scale,
				" far=", rig.cam.far, " fov=", rig.cam.fov, " shadow=", level.sun.directional_shadow_max_distance, " fog=", level.env.fog_depth_end)
		var views := _views(level)
		# 同目录旧图若取景、灯光或地面探针不同，不能拿来通过本轮验收。
		var profile := var_to_bytes([views, root.size, RenderingServer.get_current_rendering_method(), root.scaling_3d_scale,
				rig.cam.far, rig.cam.fov, level.sun.transform, level.sun.light_color, level.sun.light_energy,
				level.sun.directional_shadow_max_distance, level.env.ambient_light_color, level.env.fog_depth_end, before])
		var path := _dir.path_join("base_profile.bin")
		for key: String in views:
			await _shoot(rig, key, views[key])
		if before != _probe(level, fixed_count):
			printerr("PF113b 建场或换镜前后碰撞不同")
			_bad += 1
		if _mode == "base" and _bad == 0:
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file != null:
				file.store_buffer(profile)
				file.close()
			if file == null or FileAccess.get_file_as_bytes(path) != profile:
				_bad += 1
		elif _mode == "staged" and (not FileAccess.file_exists(path) or FileAccess.get_file_as_bytes(path) != profile):
			printerr("PF113b 基线取景、灯光或碰撞不同")
			_bad += 1
	else:
		_bad += 1
		printerr("PF113b 地图、噪声或动态材质未就绪")
	view.free()
	avatar.free()
	rig.free()
	content.call("release", PACK)
	print("PF113b VISUAL ", _mode, " errors=", _bad)
	quit(0 if _bad == 0 else 1)
