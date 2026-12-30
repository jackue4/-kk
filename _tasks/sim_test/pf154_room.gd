extends RefCounted
## 只有显式自检才在实房创建对照，避免把双视口的成本或读回延迟归进正式帧时。
# 沿用 PF-113c 实验验证过的低层号，避免子视口保留层被网页剔除。
const OLD_LAYER := 2
const NEW_LAYER := 4
const VIEWS := [["low", 5.0, -0.45], ["mid", 90.0, -0.50], ["far", 200.0, -0.42]]
const PARAMS := ["cls_l", "glow_tex", "paint_tex", "org", "size_m", "core", "srgb_in",
		"wet_k", "arena", "boss", "tower_dir", "noise_tex"]
const B_SHA := "ca5788e3adc0f5ed333c56e65864aa9f80f4a2425c26e4ec23edda7aab42547a"
# 固定 PF-113c loop27 的 A，防止新改过水面或导数后仍套用旧实验结论。
const BASE_LF := "f7f682649073e2809f9e77073523987abe9baf31c3edf6ce13c46a1e69ebe508"
# 三引号在 Windows 上可能保留脚本自己的回车，和归一化后的着色器不匹配。两边统一显式换行。
const A := ("\t\tslab = mix(slab, vec3(0.27, 0.25, 0.38), band(0.0, 0.9, pz, px));\n"
		+ "\t\tslab = mix(slab, vec3(0.60, 0.57, 0.70), band(0.9, 1.05, pz, px));\n"
		+ "\n"
		+ "\t\tcol = mix(walk, slab, aastep(0.0, pz, px));")
const B := ("\t\t// 两道收边在 0.9 米重合，另一个零米边界与广场混色相同。复用原抗锯齿覆盖率，避免另设截断值。\n"
		+ "\t\tfloat slab_begin = aastep(0.0, pz, px);\n"
		+ "\t\tfloat slab_join = aastep(0.9, pz, px);\n"
		+ "\t\tslab = mix(slab, vec3(0.27, 0.25, 0.38), slab_begin * (1.0 - slab_join));\n"
		+ "\t\tslab = mix(slab, vec3(0.60, 0.57, 0.70), slab_join * (1.0 - aastep(1.05, pz, px)));\n"
		+ "\n"
		+ "\t\tcol = mix(walk, slab, slab_begin);")

# 两台相机只在地表层上不同，避免把夜景光照、程序噪声和水面时间差算成像素误差。
static func _eye(parent: Node, src: Camera3D, mask: int) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = src.fov
	camera.near = src.near
	camera.far = src.far
	camera.environment = src.environment
	camera.attributes = src.attributes
	camera.cull_mask = mask
	parent.add_child(camera)
	camera.make_current()
	return camera


static func _image(vp: SubViewport) -> Image:
	var img := vp.get_texture().get_image()
	if img == null or img.get_size() != vp.size:
		return null
	img.convert(Image.FORMAT_RGB8)
	return img


static func _capture(lv: Node, src: Camera3D, tiles: Array, alts: Dictionary,
		poses: Dictionary, shot: Callable) -> Dictionary:
	var main := lv.get_viewport()
	var size := Vector2i(main.get_visible_rect().size * main.scaling_3d_scale)
	var pair: Array[SubViewport] = []
	var eyes: Array[Camera3D] = []
	var masks := src.cull_mask & ~(OLD_LAYER | NEW_LAYER)
	for layer: int in [OLD_LAYER, NEW_LAYER]:
		var vp := SubViewport.new()
		vp.size = size
		vp.world_3d = lv.get_world_3d()
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		lv.add_child(vp)
		pair.append(vp)
		eyes.append(_eye(vp, src, masks | layer))
	var copies: Array[MeshInstance3D] = []
	var saved := []
	# 原图临时排除试样层，双视口仍看见同一座城。网格和贴图只读，共用原 RID。
	var old := src.cull_mask
	src.cull_mask = masks | OLD_LAYER
	for tile: MeshInstance3D in tiles:
		saved.append(tile.layers)
		tile.layers = OLD_LAYER
		var other := MeshInstance3D.new()
		other.mesh = tile.mesh
		other.layers = NEW_LAYER
		other.material_override = tile.material_override
		other.cast_shadow = tile.cast_shadow
		other.transform = tile.transform
		tile.get_parent().add_child(other)
		copies.append(other)
	var result := {"valid":true, "control":false, "negative":false, "same":true, "size":[size.x, size.y], "images":{}}
	# 两边初始使用同一原材质。先保证两个副本都能看见地表，才切候选，防止缺图也通过负对照。
	for eye: Camera3D in eyes:
		eye.global_transform = poses["low"]
	for i in 12:
		await RenderingServer.frame_post_draw
	var old_a := _image(pair[0])
	var old_b := _image(pair[1])
	result.control = old_a != null and old_b != null and old_a.get_data() == old_b.get_data()
	old_a = null
	old_b = null
	for other in copies:
		other.material_override = alts[other.material_override]
	# 模拟包的并行编译可能临时跳过绘制。给试样完整热身，负对照还要检查同一视口换参数前后的变化。
	for i in 56:
		await RenderingServer.frame_post_draw
	for key: String in poses:
		for eye: Camera3D in eyes:
			eye.global_transform = poses[key]
		for i in 8:
			await RenderingServer.frame_post_draw
		if key == "low":
			# 负对照排除读取同一视口、地面没画、层号互串等假一致。
			var lit := _image(pair[1])
			# 默认溢光由着色器声明。网页动态材质不保证能读回未显式赋值的默认参数，
			# 只用相机遮罩做负对照，禁止将临时读回值写进候选材质。
			eyes[1].cull_mask = masks
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var a := _image(pair[0])
			var b := _image(pair[1])
			result.negative = a != null and b != null and lit != null and a.get_data() != b.get_data() and lit.get_data() != b.get_data()
			eyes[1].cull_mask = masks | NEW_LAYER
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
		var left := _image(pair[0])
		var right := _image(pair[1])
		if left == null or right == null:
			result.valid = false
			break
		var equal := left.get_data() == right.get_data()
		result.images[key] = equal
		result.same = result.same and equal
		await shot.call("tokyo_tower_pf154_" + key + "_a", left)
		await shot.call("tokyo_tower_pf154_" + key + "_b", right)
	for vp in pair:
		vp.free()
	for i in tiles.size():
		copies[i].free()
		tiles[i].layers = saved[i]
	src.cull_mask = old
	result.valid = result.valid and result.control and result.negative and result.images.size() == 3
	return result


static func run(lv: Node, tree: SceneTree, sample: Callable, shot: Callable) -> Dictionary:
	var terrain := lv.get_node_or_null("Terrain")
	var src := lv.get_viewport().get_camera_3d()
	var spawn: Vector3 = lv.call("spawn_point")
	if terrain == null or src == null or spawn.distance_to(Vector3(405, 7.06, 128)) > 0.03:
		return {"valid":false, "error":"地表或出生点不符", "spawn":str(spawn)}
	var poses := {}
	var yaw := float(lv.call("spawn_yaw"))
	for row: Array in VIEWS:
		poses[row[0]] = Transform3D(Basis.from_euler(Vector3(row[2], yaw, 0.0)), spawn + Vector3.UP * float(row[1]))
	var tiles := terrain.get_children()
	var saved := []
	var alts := {}
	var shader := Shader.new()
	var core: ShaderMaterial
	var inside := 0
	for tile: MeshInstance3D in tiles:
		var mat := tile.material_override as ShaderMaterial
		if mat == null or mat.shader == null or not tile.visible:
			return {"valid":false, "error":"地表块异常"}
		if not alts.has(mat):
			# 正式包直接读生效中的代码，脚本里不放第二份完整着色器。
			var source := mat.shader.code.replace("\r\n", "\n")
			if source.sha256_text() != BASE_LF or source.count(A) != 1 or source.replace(A, B).sha256_text() != B_SHA:
				return {"valid":false, "error":"地表着色器版本未对齐", "hash":source.sha256_text()}
			if alts.is_empty():
				shader.code = source.replace(A, B)
			var next := ShaderMaterial.new()
			next.shader = shader
			# 外圈只继承原来绑定过的贴图和尺寸，绝不把省略的默认参数变成动态覆盖。
			for key: String in PARAMS:
				if mat.get_shader_parameter("core") == false and key in ["paint_tex", "wet_k", "arena", "boss", "tower_dir"]:
					continue
				var value: Variant = mat.get_shader_parameter(key)
				if value != null:
					next.set_shader_parameter(key, value)
			alts[mat] = next
			if mat.get_shader_parameter("core") == true:
				core = next
		if alts[mat] == core:
			inside += 1
		saved.append(mat)
	if core == null or alts.size() != 2 or inside != 64 or inside >= tiles.size():
		return {"valid":false, "error":"内外区数量错误", "inside":inside, "tiles":tiles.size()}
	var result := await _capture(lv, src, tiles, alts, poses, shot)
	result["tiles"] = tiles.size()
	result["spawn"] = [spawn.x, spawn.y, spawn.z, yaw]
	# 画差即拒绝。仅在画面相同后用单视口依次切换材质，去掉比较、读回和切换的帧。
	if not result.valid or not result.same:
		return result
	var eye := _eye(lv, src, src.cull_mask)
	var windows := {}
	for key: String in poses:
		eye.global_transform = poses[key]
		windows[key] = []
		for use_b: bool in [false, true, true, false]:
			for i in tiles.size():
				tiles[i].material_override = alts[saved[i]] if use_b else saved[i]
			for i in 8:
				await tree.process_frame
			var d: Dictionary = await sample.call(1.5)
			windows[key].append([use_b, d.frames.n, d.frames.p50, d.frames.p95, d.frames.max,
					d.draws, d.scale3d, d.pk_lv, d.tex_mb])
			result.valid = result.valid and d.frames.n >= 8 and eye.is_current()
	src.make_current()
	eye.free()
	result["windows"] = windows
	result.valid = result.valid and src.is_current() and terrain.get_child_count() == tiles.size()
	for i in tiles.size():
		result.valid = result.valid and tiles[i].material_override == saved[i]
	return result
