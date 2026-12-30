extends RefCounted
## 只在模拟包首次大厅另建车库。不挂接实际手机和玩家，地图及后续大厅只取快照。
static var _ran := false


static func _snapshot(tree: SceneTree) -> Dictionary:
	var data := {"viewports": tree.root.find_children("*", "SubViewport", true, false).size(),
		"static_b": OS.get_static_memory_usage(), "video_b": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"texture_b": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))}
	# 路过的图可能从未加载这些脚本，不能为了统计把它们引进大厅或留在缓存。
	for item: Array in [["sfgate/sf_models", "_raw", "_mat"], ["inherit/inherit_ui", "_tex_cache", "_snd_cache"],
			["fajue/fj_page", "_mod_texs"], ["fajue/fj_world", "_tex"], ["vivid/load_screen", "_pick_bg"]]:
		var path := "res://scripts/%s.gd" % item[0]
		if ResourceLoader.has_cached(path):
			var script := load(path) as GDScript
			for i in range(1, item.size()):
				var value: Variant = script.get(item[i])
				data[item[i]] = value.size() if value is Dictionary or value is PackedByteArray else int(value != null)
	return data


static func _pixels(vp: SubViewport) -> int:
	# 无窗口渲染器没有帧缓冲，不能用虚构的图像值冒充实测。取样发生在计时之外。
	if DisplayServer.get_name() == "headless":
		return -1
	var img := vp.get_texture().get_image()
	if img == null or img.is_empty():
		return 0
	img.resize(40, 24)
	var n := 0
	for y in 24:
		for x in 40:
			var col := img.get_pixel(x, y)
			if col.a > 0.1 and maxf(col.r, maxf(col.g, col.b)) > 0.1:
				n += 1
	return n


static func _gallery(tree: SceneTree, host: SubViewport) -> Dictionary:
	var start := Time.get_ticks_usec()
	var page := (load("res://scripts/phone/ph_garage.gd") as GDScript).new() as CanvasLayer
	page.set("mobile", true)
	page.set("touch", true)
	host.add_child(page)
	page.set_process_input(false)
	var ids: Array = page.get("ids")
	var valid := ids.size() == 12
	var peak := Time.get_ticks_usec() - start
	var modes: Array = []
	var vp: SubViewport
	for i in (ids.size() + 4):
		var tick := Time.get_ticks_usec()
		var ready := bool(page.call("build_step"))
		peak = maxi(peak, Time.get_ticks_usec() - tick)
		vp = page.get("_vp") as SubViewport
		modes.append(vp.render_target_update_mode)
		if ready:
			break
		await tree.process_frame
	valid = valid and modes.size() == ids.size() + 4 and modes[0] == SubViewport.UPDATE_DISABLED and modes[1] == SubViewport.UPDATE_DISABLED
	valid = valid and modes[2] == SubViewport.UPDATE_ONCE and modes.count(SubViewport.UPDATE_ALWAYS) == 1 and modes.back() == SubViewport.UPDATE_ALWAYS
	var thumbs: Dictionary = page.get("_thumbs")
	valid = valid and thumbs.size() == ids.size()
	for thumb: SubViewport in thumbs.values():
		valid = valid and thumb.render_target_update_mode in [SubViewport.UPDATE_DISABLED, SubViewport.UPDATE_ONCE]
	page.call("reveal")
	await tree.process_frame
	var elapsed := Time.get_ticks_usec() - start
	var first := _pixels(vp)
	var tile := _pixels(thumbs[ids[0]])
	# 本页只替换本地模型。连续换车必须只剩本轮的进出两车，动画结束后再查一次。
	for i in [1, 3, 2, 0]:
		page.set("sel", i)
		page.call("_show_car", ids[i], true)
	var turn := page.get("_turn") as Node3D
	var shown := 0
	for car: Node3D in turn.get_children():
		shown += int(car.visible)
	page.call("_tick3d", 0.6)
	await tree.process_frame
	var switched := _pixels(vp)
	valid = valid and shown == 2 and turn.get_child_count() == 1 and first != 0 and tile != 0 and switched != 0
	var during := _snapshot(tree)
	page.free()
	await tree.process_frame
	return {"valid": valid and not is_instance_valid(vp), "first_us": elapsed, "build_peak_us": peak, "modes": modes,
		"thumbs": ids.size(), "switch_visible": shown, "pixels": [first, tile, switched], "open": during, "closed": _snapshot(tree)}


static func _cards(tree: SceneTree, host: SubViewport) -> Dictionary:
	# 已在树里的空节点只借用截图函数，不调用手机入口初始化，不接收真实按键。
	var ctl := Node.new()
	host.add_child(ctl)
	ctl.set_script(load("res://scripts/phone/ph_ctl.gd"))
	ctl.set_process(false)
	ctl.set_process_unhandled_input(false)
	ctl.set("touch", true)
	var old := Control.new()
	var next := Control.new()
	ctl.add_child(old)
	ctl.add_child(next)
	ctl.set("phone", old)
	var tex: Texture2D = ctl.call("car_tex")
	var a := ctl.get("_snap") as SubViewport
	var valid: bool = a.get_parent() == old and tex == ctl.call("car_tex")
	await tree.process_frame
	var first := _pixels(a)
	ctl.set("phone", next)
	ctl.call("car_tex")
	var b := ctl.get("_snap") as SubViewport
	old.free()
	await tree.process_frame
	var second := _pixels(b)
	valid = valid and not is_instance_valid(a) and b == ctl.get("_snap") and b.get_parent() == next
	next.free()
	valid = valid and not is_instance_valid(b) and ctl.get("_snap") == null and first != 0 and second != 0
	ctl.free()
	return {"valid": valid, "pixels": [first, second]}


static func _blur(tree: SceneTree, host: SubViewport) -> Dictionary:
	# 无主相机的大厅不抢镜。只到半开，绝不触发主窗口关闭三维的路径。
	if tree.root.get_camera_3d() == null:
		return {"valid": true, "available": false}
	var blur := (load("res://scripts/phone/ph_blur.gd") as GDScript).new() as ColorRect
	host.add_child(blur)
	blur.set_process(false)
	var mat := blur.material as ShaderMaterial
	mat.shader = load("res://shaders/phone/ph_blur_vp.gdshader")
	var valid := true
	for i in 2:
		blur.set("amt", 0.5)
		blur.call("_vp_tick", Vector2(host.size))
		var sv := blur.get("_sv") as SubViewport
		blur.set("amt", 0.1)
		blur.call("_vp_tick", Vector2(host.size))
		valid = valid and sv != null and blur.get("_sv") == sv and mat.get_shader_parameter("src") != null
		blur.set("amt", 0.0)
		blur.call("_vp_tick", Vector2(host.size))
		await tree.process_frame
		valid = valid and not is_instance_valid(sv) and blur.get("_sv") == null and mat.get_shader_parameter("src") == null
	blur.free()
	return {"valid": valid, "available": true}


static func run(_main: Node, lv: Node, tree: SceneTree) -> Dictionary:
	var data := {"valid": true, "before": _snapshot(tree)}
	if lv != null or _ran:
		return data
	# 试车开关使车辆权限查询不进入存档路径。缺少开关时整段跳过并明确报错。
	if not OS.get_cmdline_user_args().has("--cars-all"):
		return {"valid": false, "error": "模拟车库缺 --cars-all"}
	_ran = true
	var disabled := tree.root.disable_3d
	var cam := tree.root.get_camera_3d()
	var host := SubViewport.new()
	host.size = Vector2i(960, 540)
	host.own_world_3d = true
	host.gui_disable_input = true
	host.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(host)
	data.first = await _gallery(tree, host)
	data.reopen = await _gallery(tree, host)
	data.cards = await _cards(tree, host)
	data.blur = await _blur(tree, host)
	host.free()
	await tree.process_frame
	data.after = _snapshot(tree)
	data.valid = data.first.valid and data.reopen.valid and data.cards.valid and data.blur.valid and cam == tree.root.get_camera_3d() and disabled == tree.root.disable_3d
	return data
