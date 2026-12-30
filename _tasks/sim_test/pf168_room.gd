extends RefCounted
## 在已入场的房间里只移动独立相机，原玩家、相机控制、退出条件和权威脚点始终照常运行。
const FLAGS := preload("res://scripts/perf_flags.gd")
const DIRECTIONS := {"n":Vector2.UP, "ne":Vector2(1, -1), "e":Vector2.RIGHT, "se":Vector2.ONE,
		"s":Vector2.DOWN, "sw":Vector2(-1, 1), "w":Vector2.LEFT, "nw":Vector2(-1, -1)}


# 只保留弱引用。观光返厅后能确认原地形、环境和拍摄相机都已卸下，不用扫描场景树。
static var _tracked := {}


static func released() -> Dictionary:
	var kept := []
	for key: String in _tracked:
		if (_tracked[key] as WeakRef).get_ref() != null:
			kept.append(key)
	var count := _tracked.size()
	_tracked.clear()
	return {"valid":count >= 3 and kept.is_empty(), "checked":count, "kept":kept}


static func _world(id: String, data: RefCounted, p: Vector2) -> Vector2:
	# 纽约边角必须先定位在原始影像，再反转到世界，不能直接量活动区的外接框。
	return data.call("from_px", p) if id == "nyc" else p


static func _fog(env: Environment) -> Vector3:
	return Vector3(env.fog_depth_begin, env.fog_depth_end, env.fog_density)


static func _center(eye: Camera3D, center: Vector2, tree: SceneTree) -> void:
	eye.global_position = Vector3(center.x, 170, center.y)
	await tree.process_frame
	await tree.process_frame


static func run(id: String, lv: Node, tree: SceneTree, sample: Callable, shot: Callable) -> Dictionary:
	if id not in ["sfgate", "nyc", "tokyo_tower"] or not is_instance_valid(lv):
		return {"valid":false, "error":"房间地图无效"}
	var level := lv.get("_scene") as Node if id == "sfgate" else lv
	var src := lv.get_viewport().get_camera_3d()
	if not is_instance_valid(level) or src == null or not level.is_processing():
		return {"valid":false, "error":"导航未激活"}
	var base := FLAGS.baseline("PF-168")
	var old := id == "tokyo_tower" and OS.get_cmdline_user_args().has("--pf113c-edge-fog")
	var active := level.has_node("RoomEdge")
	var data := level.get("data") as RefCounted
	var env := level.get("env") as Environment
	if data == null or env == null or active != (not base and not old):
		return {"valid":false, "error":"环境或同包开关不符"}
	var constants := (level.get_script() as GDScript).get_script_constant_map()
	var edge := float(constants["EDGE"])
	var cap := float(constants["FLY_CAP"])
	var low: Vector2 = data.get("lo")
	var high: Vector2 = data.get("hi")
	if id == "nyc":
		low = Vector2.ZERO
		high = Vector2.ONE * float(data.get("_n"))
	var center := _world(id, data, (low + high) * 0.5)
	var eye := Camera3D.new()
	eye.near = src.near
	eye.far = src.far
	eye.fov = src.fov
	eye.cull_mask = src.cull_mask
	eye.environment = src.environment
	eye.attributes = src.attributes
	_tracked = {"level":weakref(level), "eye":weakref(eye), "environment":weakref(env)}
	if active:
		_tracked["edge"] = weakref(level.get_node("RoomEdge"))
	lv.add_child(eye)
	eye.make_current()
	await _center(eye, center, tree)
	if not is_instance_valid(eye):
		return {"valid":false, "error":"采样前场景已释放"}
	var interior := _fog(env)
	var rows := {}
	var valid := env.fog_enabled and env.fog_mode == Environment.FOG_MODE_DEPTH
	# 距硬边一米，地面用实际可站高度，空中取本图固定飞行上限。所有对照使用相同视场和俯角。
	for tag: String in DIRECTIONS:
		var side: Vector2 = DIRECTIONS[tag]
		var point := (low + high) * 0.5 + ((high - low) * 0.5 - Vector2.ONE * (edge + 1.0)) * side
		var at := _world(id, data, point)
		var forward := (at - _world(id, data, point - side * 32.0)).normalized()
		var floor_y := float(level.call("floor_at", at.x, at.y))
		for flying in [false, true]:
			var label := tag + ("_air" if flying else "_ground")
			var pos := Vector3(at.x, cap if flying else floor_y + 2.0, at.y)
			eye.global_position = pos
			eye.look_at(pos + Vector3(forward.x, -0.47 if flying else -0.08, forward.y))
			# 留出三帧应用相机与环境，再开始计时，截图只在计时结束后读回。
			for i in 3:
				await tree.process_frame
			var stats: Dictionary = await sample.call(0.7)
			if not is_instance_valid(eye) or not is_instance_valid(level):
				return {"valid":false, "error":"采样期间切图"}
			var fog := _fog(env)
			var ft: Dictionary = stats.get("frames", {})
			var ok: bool = eye.is_current() and eye.global_position.is_equal_approx(pos) and level.is_processing() \
					and int(ft.get("n", 0)) > 0 and fog.is_finite() and fog.x < fog.y and floor_y < cap
			if active:
				ok = ok and fog.y < interior.y and fog.z >= interior.z
			elif base and not old:
				ok = ok and fog.is_equal_approx(interior)
			valid = valid and ok
			rows[label] = {"eye":[pos.x, pos.y, pos.z], "fog":[fog.x, fog.y, fog.z], "valid":ok,
					"n":ft.get("n", 0), "p95":ft.get("p95", -1), "max":ft.get("max", -1),
					"scale":stats.get("scale3d"), "draws":stats.get("draws"), "pk":stats.get("pk_lv")}
			await shot.call(id + "_edge_" + label)
			if not is_instance_valid(eye):
				return {"valid":false, "error":"取证期间切图"}
	await _center(eye, center, tree)
	var restored := _fog(env).is_equal_approx(interior)
	# 雾距离复原还不够，返城后夜景天际线也必须恢复，不能带着上一轮的边缘色。
	if active:
		var sky := env.sky.sky_material as ShaderMaterial
		restored = restored and sky != null and sky.get_shader_parameter("room_edge_haze") == Vector4.ZERO
	if is_instance_valid(src):
		src.make_current()
	if is_instance_valid(eye):
		eye.queue_free()
	# 搜撤地图不允许绕过结算返厅，至少在本轮内实查独立镜头已释放。
	await tree.process_frame
	await tree.process_frame
	var returned := is_instance_valid(src) and src.is_current() and not is_instance_valid(eye)
	return {"valid":valid and rows.size() == 16 and restored and returned, "baseline":base, "old":old,
			"interior":[interior.x, interior.y, interior.z], "restored":restored, "camera":returned, "rows":rows}
