extends SceneTree
## 模拟进图时角色停算却仍要参与渲染的两帧，再手动推动首次近档求解。

const Cape := preload("res://scripts/cape_cloth.gd")
const VoxelHero := preload("res://scripts/voxel_hero.gd")
const STEP := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("PF14C 需要窗口渲染器")
		_finish(false)
		return

	var fixture := Node3D.new()
	root.add_child(fixture)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.4, 4.0)
	fixture.add_child(camera)
	camera.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	fixture.add_child(sun)

	var saved_lite := Vfx.lite
	Vfx.lite = OS.get_cmdline_user_args().has("--touch")
	var driver := Node3D.new()
	driver.add_to_group("player")
	driver.process_mode = Node.PROCESS_MODE_DISABLED
	var hero := VoxelHero.new({}, true, false, 0)
	driver.add_child(hero)
	fixture.add_child(driver)
	hero.set_process(false)
	var cape := hero.cloth as Cape
	if cape == null:
		printerr("PF14C 方块人没有创建披风")
		Vfx.lite = saved_lite
		_finish(false)
		return

	# 模拟角色已经停算，再改出生位置和朝向。只看节点可见标记会漏掉网格仍在旧坐标的情况。
	driver.position = Vector3(0.6, 0.1, -0.5)
	driver.rotation.y = 0.65
	var created_on_entry := cape.mesh.get_surface_count() == 1
	for i in 2:
		await RenderingServer.frame_post_draw
	var before := _surface_format(cape.mesh)
	var rid := cape.mesh.get_rid()
	var material := cape.material_override
	var visible := _visible_at_shoulder(cape, camera)
	var unticked := not cape.can_process() and cape._last_tick_frame == -1 and cape._t == 0.0
	var reserved := cape._local_player and cape._admitted and not cape._frozen and cape._budget.frame == -1
	var static_format := _static_format(cape.mesh)

	# 镜头远过冻结阈值，且名额表还没排过序。主角的第一步仍应实际按近档推进。
	camera.position.z += 100.0
	driver.process_mode = Node.PROCESS_MODE_INHERIT
	cape.tick(STEP)
	var near_ok := reserved and cape._t > 0.0 and not cape._frozen and cape._mid_due == -1 and cape._budget.frame == -1
	var after := _surface_format(cape.mesh)
	var format_ok := before != 0 and before == after and cape.mesh.get_rid() == rid and cape.material_override == material \
		and (before & Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE) != 0 and (before ^ static_format) == Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE

	# 已经摆过的披风也会穿过进图黑场，停算后必须让原曲面跟到新钉点。
	var tick_frame := cape._last_tick_frame
	driver.process_mode = Node.PROCESS_MODE_DISABLED
	driver.position = Vector3(2.0, 0.2, -6.0)
	driver.rotation.y += PI * 0.5
	camera.position = driver.position + Vector3(0.0, 1.4, 4.0)
	for i in 2:
		await RenderingServer.frame_post_draw
	var moved := _visible_at_shoulder(cape, camera) and cape._last_tick_frame == tick_frame and not cape.can_process()
	print("PF14C lite=%s entry_surface=%s visible=%s unticked=%s reserved=%s near=%s moved=%s format_before=%d format_after=%d format_static=%d" % [
		Vfx.lite, created_on_entry, visible, unticked, reserved, near_ok, moved, before, after, static_format])
	Vfx.lite = saved_lite
	fixture.free()
	_finish(created_on_entry and visible and unticked and near_ok and moved and format_ok)


func _visible_at_shoulder(cape: Cape, camera: Camera3D) -> bool:
	var anchor := cape.upper.global_transform * Cape.PIN
	return cape.is_visible_in_tree() and (cape.layers & camera.cull_mask) != 0 and camera.is_position_in_frustum(anchor) \
		and cape.global_position.is_equal_approx(anchor)


func _surface_format(amesh: ArrayMesh) -> int:
	return amesh.surface_get_format(0) if amesh.get_surface_count() == 1 else 0


func _static_format(amesh: ArrayMesh) -> int:
	if amesh.get_surface_count() != 1:
		return 0
	# 旧实现没显式填写切线，引擎会从法线补齐。用同样的数组输入验证动态位之外的格式。
	var arrays := amesh.surface_get_arrays(0)
	arrays[Mesh.ARRAY_TANGENT] = null
	var reference := ArrayMesh.new()
	reference.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _surface_format(reference)


func _finish(passed: bool) -> void:
	print("PF14C RESULT pass=%s" % passed)
	quit(0 if passed else 1)
