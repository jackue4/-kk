extends SceneTree
## 东京塔实际入口的同步 / 分帧对照，检查激活即用的塔身、DK 和出生点，以及重连后背景不会重复。
## --headless --path 游戏源码 --script res://_tasks/perf/pf113c_verify.gd
const View := preload("res://scripts/net_v2/tokyo_view.gd")
const PACK := "map_tokyo_tower"
const ROOTS := {"Buildings": 29, "Details": 75, "Neon": 64, "TokyoTower": 1, "Terrain": 128, "FarCity": 116}
var errors := PackedStringArray()


class MockConnection extends RefCounted:
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var content := root.get_node("Content")
	content.call("ensure", PACK)
	if not await content.call("wait_ready", PACK):
		printerr("PF113C FAIL 地图未就绪")
		quit(1)
		return
	var previous := await _one(content, true)
	var current := await _one(content, false)
	content.call("release", PACK)
	if previous.is_empty() or previous != current:
		errors.append("建场、材质引用、落点或几何不等")
	if not errors.is_empty():
		printerr("PF113C FAIL ", errors)
		quit(1)
		return
	print("PF113C PASS ", current)
	quit()


func _one(content: Node, baseline: bool) -> Dictionary:
	var level := View.create_view(content)
	if level == null:
		errors.append("未建候选")
		return {}
	level.set("_baseline", baseline)
	level.set("mobile", not OS.get_cmdline_user_args().has("--desktop"))
	root.add_child(level)
	level.call("activate_view", null, null)
	level.call("set_navigation", false)
	var spawn: Vector3 = level.call("spawn_point")
	var floor_h: float = level.call("floor_at", spawn.x, spawn.z)
	for key in ["Buildings", "Details", "Neon", "TokyoTower"]:
		if not level.has_node(key) or level.get_node(key).get_child_count() != ROOTS[key]:
			errors.append("激活缺块 " + key)
	if level.get("dk") == null or (level.call("dk_ring") as Array).is_empty():
		errors.append("激活缺 DK")
	if level.has_node("TokyoRaid") or level.has_node("TtBoss"):
		errors.append("房间误挂单机管理器")
	if level.call("view_failed") or level.call("view_ready") != baseline:
		errors.append("激活就绪状态不符")
		level.free()
		return {}
	var channel := MockConnection.new()
	var resumed := false
	var batch_far: bool = not baseline and level.get("mobile")
	# 压缩候选保留每格的独立量化范围，只有默认手机档同时合并两层。
	var batch_ground: bool = batch_far and not level.get("_compress_terrain")
	var resumed_layers := {}
	if not baseline:
		level.call("_resume_build", channel)
	for _step in 1500:
		if level.call("view_ready") or level.call("view_failed"):
			break
		await process_frame
		if not resumed and level.has_node("Terrain") and level.get_node("Terrain").get_child_count() >= 4:
			var count := level.get_node("Terrain").get_child_count()
			channel.received.emit("state", {"state": "reconnecting"}, PackedFloat32Array())
			await process_frame
			await process_frame
			if level.get_node("Terrain").get_child_count() != count or level.get("_stream") != null:
				errors.append("暂停仍在提交或留流")
			level.call("_resume_build", channel)
			resumed = true
		# 两层分别在已有成组网格和待拼接格时重连。地表前 64 张是核心格，不能算成已交付的外圈。
		if batch_far and not (level.get("_far_groups") as Dictionary).is_empty():
			var layer := "FarCity" if level.has_node("FarCity") else "Terrain"
			var built := level.get_node(layer).get_child_count()
			if not resumed_layers.has(layer) and built > (64 if layer == "Terrain" else 0):
				channel.received.emit("state", {"state": "reconnecting"}, PackedFloat32Array())
				await process_frame
				if level.get_node(layer).get_child_count() != built or level.get("_stream") != null:
					errors.append(layer + " 暂停仍在提交或留流")
				level.call("_resume_build", channel)
				resumed_layers[layer] = true
	if not level.call("view_ready") or level.call("view_failed") or level.get("_stream") != null:
		errors.append("未完整结束建场")
		level.free()
		return {}
	if batch_ground != resumed_layers.has("Terrain") or batch_far != resumed_layers.has("FarCity"):
		errors.append("远景层重连覆盖不符")
	if not (level.get("_far_groups") as Dictionary).is_empty():
		errors.append("远景层仍留待拼接格")
	if not baseline:
		if not resumed or not channel.received.get_connections().is_empty():
			errors.append("未测到断线或监听未清")
		if not level.has_node("PkLevel") or int(level.get("_max_tiles")) not in [1, 2]:
			errors.append("稳帧或分帧提交上限不符")
	var triangles := 0
	for key: String in ROOTS:
		var group := level.get_node_or_null(key)
		# 远城合为 35 张，外圈地表合为 16 张。核心格、桌面和同步基线仍验原块数。
		var expected := 35 if batch_far and key == "FarCity" else int(ROOTS[key])
		if batch_ground and key == "Terrain":
			expected = 64 + 16
		if group == null or group.get_child_count() != expected:
			errors.append("最终块数不同 " + key)
			continue
		for child: MeshInstance3D in group.get_children():
			# 地表材质直接用烘焙坐标采样。关卡根或任意一格发生偏移、旋转或缩放都可能让地类和光斑错位。
			if key == "Terrain" and child.global_transform != Transform3D.IDENTITY:
				errors.append("地表块不再是世界坐标 " + str(child.name))
			var mesh := child.mesh as ArrayMesh
			if mesh == null or mesh.get_surface_count() != 1:
				errors.append("缺网格 " + str(child.name))
			else:
				triangles += mesh.surface_get_array_index_len(0) / 3
	var tower := _material(level, "TokyoTower")
	var neon := _material(level, "Neon")
	if tower == null or neon == null or (tower.shader == neon.shader) == baseline:
		errors.append("程序合并或对照错误")
	elif not baseline and neon.get_shader_parameter("neon_panel") != true:
		errors.append("灯牌未走对应分支")
	if triangles != 878091:
		errors.append("静态三角形不等 %d" % triangles)
	var result := {"spawn": spawn, "floor": floor_h, "deck": level.call("deck_point", 0, 0.0),
			"total": level.get("tri_count"), "triangles": triangles, "ring": (level.call("dk_ring") as Array).size(),
			"shards": level.get_node("Floating").get("n_shard"), "rocks": level.get_node("Floating").get("n_rock")}
	if spawn != level.call("spawn_point") or floor_h != level.call("floor_at", spawn.x, spawn.z):
		errors.append("建场中落点变化")
	level.free()
	await process_frame
	return result


func _material(level: Node3D, group: String) -> ShaderMaterial:
	var parent := level.get_node_or_null(group)
	if parent == null or parent.get_child_count() < 1:
		return null
	return (parent.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
