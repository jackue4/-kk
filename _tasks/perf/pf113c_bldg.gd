extends "res://_tasks/perf/pf113c_ground.gd"
## 复用同帧读回和逐像素比较。默认只画体素面，追加 --pf113c-bldg-all 分别核验未损和挖孔后的整块楼。
## --pf113c-bldg-old=旧版着色器包含文件绝对路径 --pf113c-out=新截图目录绝对路径

const SOURCE := "res://shaders/tokyo_tower/tt_bldg.gdshaderinc"
const INTACT := "res://shaders/tokyo_tower/tt_bldg.gdshader"
const HIDE := "res://shaders/tt_boss/tb_bldg_dk.gdshader"
const QUAD := "res://shaders/tt_boss/tb_dk.gdshader"
const World := preload("res://scripts/destruct_kit/dk_world.gd")


func _run() -> void:
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pf113c-bldg-old="):
			path = arg.trim_prefix("--pf113c-bldg-old=")
		if arg.begins_with("--pf113c-out="):
			out = arg.trim_prefix("--pf113c-out=")
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(path) or not out.is_absolute_path():
		printerr("PF113CB 需要窗口、旧版文件和输出目录")
		quit(2)
		return
	var before := FileAccess.get_file_as_string(path).replace("\r", "")
	var after := FileAccess.get_file_as_string(SOURCE).replace("\r", "")
	if before == after or not before.contains("DK_QUAD_VERTEX") or not after.contains("DK_QUAD_VERTEX"):
		printerr("PF113CB 缺少楼体源码或前后同版")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		quit(2)
		return
	var old := Shader.new()
	old.code = "shader_type spatial;\n#define DK_QUAD\n" + before
	print("PF113CB source_lf A=", before.sha256_text(), " B=", after.sha256_text(), " size=", root.size)
	var content := root.get_node("Content")
	content.call("ensure", PACK)
	if await content.call("wait_ready", PACK):
		failed = not await _damage(old, before)
	else:
		failed = true
	eyes.clear()
	while not views.is_empty():
		views.pop_back().free()
	content.call("release", PACK)
	await process_frame
	print("PF113CB ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _damage(old: Shader, before: String) -> bool:
	var world := World3D.new()
	for i in 2:
		var vp := SubViewport.new()
		vp.world_3d = world
		vp.size = root.size
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		views.append(vp)
		var eye := Camera3D.new()
		eye.cull_mask = 2 << i
		vp.add_child(eye)
		eye.make_current()
		eyes.append(eye)
	var light := DirectionalLight3D.new()
	light.layers = 6
	light.rotation_degrees = Vector3(-50, -25, 0)
	views[0].add_child(light)
	var level := Level.new()
	level.room_candidate = true
	level.mobile = true
	level.data = Data.new()
	views[0].add_child(level)
	if not level.data.load_all():
		return false
	level._glow_tex = level._image("glow", int(level.data.meta["core"]["size"]), Image.FORMAT_RGB8, 3)
	level._build_buildings()
	level._build_tb_dk()
	var dk := level.dk as World
	if dk == null or level.dk_ring().is_empty() or level._glow_tex == null:
		return false
	# 不启动关卡和网络。仅推进独立的破坏世界，固定两个挖孔种子，分别露出墙内和屋顶断面。
	var b: Dictionary = level.dk_ring()[0]
	var wall := Vector3((b.x0 + b.x1) * 0.5, b.base + 6.0, b.z1)
	var roof := Vector3(wall.x, b.top, (b.z0 + b.z1) * 0.5)
	var check_all := OS.get_cmdline_user_args().has("--pf113c-bldg-all")
	if check_all and not await _intact(level, before, false, wall, roof):
		return false
	_pose(wall, Vector3(3, 2, 14))
	level.dk_ember(Color(1.0, 0.42, 0.10), 0.8)
	dk.process_mode = Node.PROCESS_MODE_ALWAYS
	dk.blast(wall, 4.0, 1.0, Vector3.FORWARD, true, 17)
	dk.blast(roof, 4.0, 1.0, Vector3.DOWN, true, 29)
	for i in 240:
		await process_frame
		if dk.backlog() == 0 and not dk.render.has_dirty():
			break
	dk.process_mode = Node.PROCESS_MODE_DISABLED
	var kinds := PackedInt32Array([0, 0, 0, 0])
	for group: PackedInt32Array in dk.render.chunk_q.values():
		for code in group:
			kinds[(code >> 19) & 3] += 1
	print("PF113CB wall roof inside cut=", kinds, " pending=", dk.backlog())
	if kinds.has(0) or dk.backlog() != 0 or dk.render.has_dirty():
		return false
	if check_all:
		if not await _intact(level, before, true, wall, roof):
			return false
		_pose(wall, Vector3(3, 2, 14))
	for region in dk.render.regions.values():
		var src: MultiMeshInstance3D = region.mmi
		var mat := src.material_override as ShaderMaterial
		if mat.shader.resource_path != QUAD or mat.get_shader_parameter("dk_quads") == null:
			return false
		src.layers = 4
		# 只复制材质绑定，共享实际上传的四边形码、部件表和地面光照，避免重复炸楼带来噪声。
		var ref := ShaderMaterial.new()
		ref.shader = old
		for key in ["dk_org", "dk_quads", "tb_ras", "tb_tab", "tb_r0", "tb_rsz", "ember", "ember_k",
				"glow_tex", "wall_glow", "win_k", "lit_k", "srgb_in"]:
			var value: Variant = mat.get_shader_parameter(key)
			if value != null:
				ref.set_shader_parameter(key, value)
		var copy := MultiMeshInstance3D.new()
		copy.layers = 2
		copy.multimesh = src.multimesh
		copy.custom_aabb = src.custom_aabb
		copy.material_override = ref
		src.get_parent().add_child(copy)
	for label: String in ["wall", "roof"]:
		if label == "roof":
			_pose(roof, Vector3(-6, 15, 7))
		if not await _nonempty_pair(label):
			return false
	return not failed


func _intact(level: Level, before: String, damaged: bool, wall: Vector3, roof: Vector3) -> bool:
	# 只复制符合当前程序的网格。受损对照不能把没切到 DK_HIDE 的普通楼混进来凑足非空图像。
	var target := HIDE if damaged else INTACT
	var tag := "hide" if damaged else "intact"
	var old := Shader.new()
	old.code = "shader_type spatial;\n" + ("#define DK_HIDE\n" if damaged else "") + before
	var pair := Node3D.new()
	views[0].add_child(pair)
	var refs := {}
	for group: String in ["Buildings", "Details"]:
		for src: MeshInstance3D in level.get_node(group).get_children():
			var mat := src.material_override as ShaderMaterial
			if mat == null or mat.shader.resource_path != target:
				continue
			if not refs.has(mat):
				if damaged and (mat.get_shader_parameter("dk_on") != true or mat.get_shader_parameter("dk_cols") == null):
					printerr("PF113CB 受损状态未绑定")
					return false
				# 原版沿用同一份状态纹理与楼表。两侧都用独立实例，保证绘制顺序和距离剔除参数相同。
				var ref := ShaderMaterial.new()
				ref.shader = old
				for key in ["glow_tex", "wall_glow", "win_k", "lit_k", "srgb_in", "dk_on", "dk_cols",
						"dk_cut", "dk_area", "dk_cymin", "tb_lut"]:
					if not damaged and (key.begins_with("dk_") or key == "tb_lut"):
						continue
					var value: Variant = mat.get_shader_parameter(key)
					if value != null:
						ref.set_shader_parameter(key, value)
				refs[mat] = ref
			for side in 2:
				var copy := MeshInstance3D.new()
				copy.layers = 2 << side
				copy.mesh = src.mesh
				copy.material_override = refs[mat] if side == 0 else mat
				copy.visibility_range_end = src.visibility_range_end
				copy.visibility_range_end_margin = src.visibility_range_end_margin
				copy.cast_shadow = src.cast_shadow
				copy.transform = src.global_transform
				pair.add_child(copy)
	print("PF113CB ", tag, " instances=", pair.get_child_count() >> 1)
	if refs.is_empty():
		return false
	for pose: String in ["wall", "roof", "far"]:
		if pose == "wall":
			_pose(wall, Vector3(3, 2, 14))
		elif pose == "roof":
			_pose(roof, Vector3(-6, 15, 7))
		else:
			_pose(wall, Vector3(90, 115, 155))
		if not await _nonempty_pair(tag + "-" + pose):
			return false
	pair.free()
	return true


func _nonempty_pair(label: String) -> bool:
	# 负对照逐个机位记录空层，防止两台相机都未命中目标时误判相等。
	eyes[1].cull_mask = 0
	for i in 4:
		await RenderingServer.frame_post_draw
	var blank := views[1].get_texture().get_image().get_data()
	eyes[1].cull_mask = 4
	for i in 4:
		await RenderingServer.frame_post_draw
	for vp in views:
		if vp.get_texture().get_image().get_data() == blank:
			printerr("PF113CB 空图 ", label)
			return false
	_pixels(label)
	return not failed


func _pose(target: Vector3, offset: Vector3) -> void:
	for eye in eyes:
		eye.look_at_from_position(target + offset, target)
