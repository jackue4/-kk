extends SceneTree
## PF-09b：无头只核开关，图形版从真实学院入口进试剑台。用同一组固定镜头比对，关影组仅限诊断。
## --web-tier --quality=none --pf09b-out=绝对目录；加 --pf09b-single 验手机启动值并反序。额外加 --pf09b-off 可看关影。
var _args := OS.get_cmdline_user_args()
var _errors := 0
var _out := "user://pf09b"
var _frames := 90
var _cap := 0
var _prefix := ""
var _main: Node
var _hall: TestHall
var _sun: DirectionalLight3D
var _stock: DirectionalLight3D
var _camera: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		_errors += 1
		push_error("PF09B " + why)


func _settings(light: DirectionalLight3D) -> Dictionary:
	return {"enabled": light.shadow_enabled, "mode": light.directional_shadow_mode,
			"blend": light.directional_shadow_blend_splits, "distance": light.directional_shadow_max_distance,
			"blur": light.shadow_blur, "opacity": light.shadow_opacity}


func _assert_sun(single: bool) -> void:
	_check(_sun.shadow_enabled, "投影没有启用")
	_check(_sun.directional_shadow_mode == (DirectionalLight3D.SHADOW_ORTHOGONAL if single else _stock.directional_shadow_mode), "级联不符")
	_check(_sun.directional_shadow_blend_splits == (false if single else _stock.directional_shadow_blend_splits), "级联混合不符")
	_check(is_equal_approx(_sun.directional_shadow_max_distance, 80.0 if single else 220.0), "投影距离不符")


func _check_instance(hall: TestHall) -> DirectionalLight3D:
	var lights := hall.find_children("*", "DirectionalLight3D", false, false)
	_check(lights.size() == 1, "试剑台主光数量")
	if lights.size() != 1:
		return null
	_sun = lights[0] as DirectionalLight3D
	_assert_sun(hall.mobile and _args.has("--pf09b-single"))
	print("PF09B START mobile=", hall.mobile, " fps=", Engine.max_fps, " actual=", JSON.stringify(_settings(_sun)))
	return _sun


func _inventory(group: Node, tag: String) -> void:
	# 统计有资格投影的实例，不能把这个数量当成进入当前阴影贴图的实际绘制次数。
	var count := 0
	var off := 0
	var instances := 0
	var labels := 0
	var mats := {}
	for n: GeometryInstance3D in group.find_children("*", "GeometryInstance3D", true, false):
		if not n.is_visible_in_tree() or n.get_viewport() != root:
			continue
		if n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			off += 1
			continue
		count += 1
		if n is MultiMeshInstance3D:
			var mm := (n as MultiMeshInstance3D).multimesh
			if mm != null:
				instances += mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
		if n is Label3D:
			labels += 1
		if n.material_override != null:
			mats[n.material_override.get_instance_id()] = true
	print("PF09B CAST ", tag, " eligible=", count, " off=", off, " multi_instances=", instances,
			" labels=", labels, " override_materials=", mats.size())


func _run() -> void:
	_stock = TestHall.make_sun()
	print("PF09B FACTORY ", JSON.stringify(_settings(_stock)))
	_check(_stock.shadow_enabled and is_equal_approx(_stock.directional_shadow_max_distance, 220.0), "公共日光默认变化")
	if DisplayServer.get_name() == "headless":
		# 两档独立建实际试剑台，比较工厂在候选前后的状态；不在无头驱动上报告绘制成绩。
		_cap = Engine.max_fps
		for mobile: bool in [true, false]:
			var hall := TestHall.new()
			hall.mobile = mobile
			hall.font = ThemeDB.fallback_font
			root.add_child(hall)
			_check_instance(hall)
			_inventory(hall, "static")
			hall.free()
		_finish()
		return
	for arg: String in _args:
		if arg.begins_with("--pf09b-out="):
			_out = arg.trim_prefix("--pf09b-out=")
		if arg.begins_with("--pf09b-frames="):
			_frames = clampi(int(arg.trim_prefix("--pf09b-frames=")), 30, 600)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	create_timer(300.0, true, false, true).timeout.connect(func() -> void:
		printerr("PF09B TIMEOUT")
		quit(1))
	if change_scene_to_file("res://scenes/main.tscn") != OK:
		quit(1)
		return
	while true:
		await process_frame
		_main = current_scene
		if _main == null or _main.get("hub") == null or _main.get("level_ui") == null:
			continue
		var fade := (_main.get("level_ui") as Node).get("_fade") as ColorRect
		var player := _main.get("player") as Player
		if fade != null and fade.color.a < 0.02 and player != null and player.process_mode == Node.PROCESS_MODE_INHERIT and not bool(_main.get("_switching")):
			break
	if bool(_main.get("_server_room")):
		printerr("PF09B 只运行本机试剑台，不向房间请求切场")
		quit(1)
		return
	_cap = Engine.max_fps
	var rig := _main.get("cam") as CameraRig
	rig.capture_mouse = false
	await _main.call("_goto_test_hall")
	_hall = _main.get("hall") as TestHall
	if _hall == null or not _hall.is_visible_in_tree() or _check_instance(_hall) == null:
		printerr("PF09B 未进入试剑台")
		quit(1)
		return
	_check(_hall.mobile == bool(_main.get("_mobile")), "实例没有沿用主程序档位")
	for key: String in ["hall", "spar", "arena", "hall_portal", "player"]:
		var group := _main.get(key) as Node
		if group != null:
			_inventory(group, key)
	var active := 0
	for light: DirectionalLight3D in _main.find_children("*", "DirectionalLight3D", true, false):
		if light.is_visible_in_tree() and light.shadow_enabled and light.get_viewport() == root:
			active += 1
			print("PF09B LIGHT ", light.get_path(), " ", JSON.stringify(_settings(light)))
	_check(active == 1, "可见投影日光数量不是一盏")
	var single := _hall.mobile and _args.has("--pf09b-single")
	var modes := ["single", "stock"] if single else (["stock", "single"] if _hall.mobile else ["stock"])
	if _args.has("--pf09b-off"):
		modes.append("off")
	_prefix = ("mobile" if _hall.mobile else "desktop") + ("_reverse_" if single else "_normal_")
	# 镜头独立于角色与锁敌，看到剑冢边缘时也不挪动玩家触发开战。保留原有字幕、刻度和 HUD。
	_camera = Camera3D.new()
	_camera.near = rig.cam.near
	_camera.far = rig.cam.far
	_camera.fov = 55.0
	_camera.environment = rig.cam.environment
	_camera.attributes = rig.cam.attributes
	_camera.cull_mask = rig.cam.cull_mask
	_main.add_child(_camera)
	_camera.make_current()
	var views := [
		["spawn", Vector3(5, 5, 11), Vector3(0, 1, 0)],
		["corridor", Vector3(10, 39, 31), Vector3(0, 8, -105)],
		["boss", TestHall.BOSS_ARENA + Vector3(-44, 31, 58), TestHall.BOSS_ARENA + Vector3.UP * 3.0],
	]
	for mode: String in modes:
		_select_shadows(mode)
		for v: Array in views:
			await _sample(mode, v[0], v[1], v[2])
	_select_shadows("single" if single else "stock")
	_camera.queue_free()
	rig.cam.make_current()
	await _main.call("_goto_hub")
	for _i in 4:
		await process_frame
	_check(not is_instance_valid(_sun) or not _sun.is_visible_in_tree(), "回城仍在投影")
	unload_current_scene()
	for _i in 4:
		await process_frame
	_finish()


func _select_shadows(mode: String) -> void:
	_sun.shadow_enabled = mode != "off"
	_sun.directional_shadow_mode = _stock.directional_shadow_mode
	_sun.directional_shadow_max_distance = _stock.directional_shadow_max_distance
	_sun.directional_shadow_blend_splits = _stock.directional_shadow_blend_splits
	if mode == "single":
		TestHall.apply_trial_shadow(_sun)


func _sample(mode: String, tag: String, eye: Vector3, target: Vector3) -> void:
	var xf := Transform3D(Basis.looking_at(target - eye, Vector3.UP), eye)
	_camera.global_transform = xf
	for _i in 20:
		await process_frame
	var times := PackedFloat64Array()
	var draws := 0
	var prims := 0
	var start := Time.get_ticks_usec()
	for _i in _frames:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append(float(now - start) / 1000.0)
		start = now
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	times.sort()
	_check(root.get_camera_3d() == _camera and _camera.global_transform.is_equal_approx(xf), "机位漂移 " + tag)
	_check(draws > 0 and prims > 0 and Engine.max_fps == _cap, "渲染读数或帧率限制异常")
	if mode != "off":
		_assert_sun(mode == "single")
	else:
		_check(not _sun.shadow_enabled, "诊断关影未生效")
	var key := _prefix + mode + "_" + tag
	var row := {"sample": key, "sun": _settings(_sun), "eye": str(eye), "frames": _frames,
			"p50": times[int((_frames - 1) * 0.5)], "p95": times[int((_frames - 1) * 0.95)], "max": times[-1],
			"draws": float(draws) / _frames, "prims": float(prims) / _frames, "scale": root.scaling_3d_scale,
			"fps_limit": Engine.max_fps, "size": str(root.size)}
	print("PF09B FRAME ", JSON.stringify(row))
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	_check(img != null and not img.is_empty() and img.save_png(_out.path_join(key + ".png")) == OK, "截图失败 " + key)


func _finish() -> void:
	var later := TestHall.make_sun()
	_check(_settings(later) == _settings(_stock), "公共工厂被污染")
	_check(Engine.max_fps == _cap, "帧率限制改变")
	later.free()
	_stock.free()
	print("PF09B RESULT errors=", _errors, " out=", ProjectSettings.globalize_path(_out))
	quit(0 if _errors == 0 else 1)
