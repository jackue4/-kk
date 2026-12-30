extends SceneTree
## 用窗口 GL 兼容档单独运行。默认检查持包冷取和复取，加 --pf55m-baseline 则单测原现拼路径。
const Props := preload("res://scripts/city/city_props.gd")


# 只包原函数，避免另写一套加载逻辑掩盖改走现拼的情况。
class Meter extends "res://scripts/city/city_props.gd":
	var baked_us := -1
	var images := 0
	var missing := 0

	func _baked_atlas() -> Texture2D:
		var t := Time.get_ticks_usec()
		var tex := super._baked_atlas()
		baked_us = Time.get_ticks_usec() - t
		return tex

	func _load_img(path: String) -> Image:
		images += 1
		var img := super._load_img(path)
		if img == null:
			missing += 1
		return img


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	var content := root.get_node("Content")
	var pack := Props.ATLAS_PACK
	if not content.call("ensure", pack) and not await content.call("wait_ready", pack):
		quit(2)
		return
	var path := String(content.call("path", pack, Props.ATLAS_BAKED))
	var cached := ResourceLoader.has_cached(path)
	var fallback := OS.get_cmdline_user_args().has("--pf55m-baseline")
	var view := SubViewport.new()
	view.size = Vector2i(256, 128)
	view.own_world_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	var cam := Camera3D.new()
	cam.position.z = 2.0
	view.add_child(cam)
	cam.current = true
	var p := Meter.new()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	view.add_child(p)
	await process_frame
	var slices := Props._BuildSlices.new()
	slices.tree = self
	await p._build_atlas(slices)
	slices.finish("atlas")
	var tex := p.atlas
	var first := p.baked_us
	var again := -1
	# 着色器参数返回 Variant，显式限定判断结果，避免导出时无法推断类型。
	var ok: bool = tex != null and tex.get_size() == Vector2(2048, 2048) and p.board_mat.get_shader_parameter("atlas") == tex
	if fallback:
		ok = ok and tex is ImageTexture and first == -1 and p.images == 40 and p.missing == 0
	else:
		# 第二次只核对同一张票保留的对象，不能在首次取用前预读或提前建材质。
		ok = ok and not cached and tex is CompressedTexture2D and tex.resource_path == path and first >= 0 and p.images == 0
		ok = ok and p._baked_atlas() == tex
		again = p.baked_us if ok else -1
	print("PF112 ATLAS cached=", cached, " baked_us=", first, " again_us=", again, " work_us=", slices.work["atlas"],
		" waits_us=", slices.wait_us, " images=", p.images, " missing=", p.missing, " type=", tex.get_class() if tex != null else "-",
		" path=", tex.resource_path if tex != null else "-")
	# 只挂一张原广告面，排除边框。帧后信号包含其它渲染工作，不能当成纹理上传或 GPU 完成计时。
	await p._build_boards([[1, 0, 0, 0, 0, 1, 2, 1, 0, 0]], slices)
	(p.get_node("BoardFrames") as Node3D).hide()
	for i in 2:
		await process_frame
		var start := Time.get_ticks_usec()
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		print("PF112 ATLAS draw=", i + 1, " to_post_us=", Time.get_ticks_usec() - start)
	# 两次计时完成才回读中心像素，空画面不能代签绘制。
	var image := view.get_texture().get_image()
	ok = ok and image != null and not image.is_empty() and image.get_pixel(128, 64).a > 0.0
	# 与建场对照相同，先释放显示节点与本地引用，再归还本次内容票。
	view.free()
	tex = null
	content.call("release", pack)
	print("PF112 ATLAS ok=", ok)
	quit(0 if ok else 1)
