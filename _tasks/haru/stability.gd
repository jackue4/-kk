extends "res://_tasks/haru/route.gd"

# 从项目根目录运行 Godot --fixed-fps 60 res://_tasks/haru/stability.tscn -- --city-look --city-no-raid --city-rain=off --city-hour=13.15 --pk-lv=0
# --tree-frames --tag=... 另外保留原图，默认只输出统计。比较期间不要改变分辨率和降档级别。
func _look(lv: Node) -> void:
	var rig: CameraRig = m.get("cam")
	rig.capture_mouse = false
	var sun: DirectionalLight3D = lv.get("sun")
	lv.get("_mood").call("gm_hour",13.15)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):
			label = arg.get_slice("=",1).validate_filename()
	var folder := "res://_shots/stability/" + label
	var dump := OS.get_cmdline_user_args().has("--tree-frames")
	if dump:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var original := _shadow_state(sun)
	for shot: Vector4 in [Vector4(51.72,277.2,2.70,0.098),Vector4(40,314,-2.29,0.11)]:
		_place(lv,Vector3(shot.x,0,shot.y),shot.z,shot.w,4.45)
		await _frames(24)
		await _press_view()
		await _frames(36)
		print("[tree] ",rig.cam.global_position," sun ",sun.shadow_enabled," ",sun.directional_shadow_max_distance," scale ",get_viewport().scaling_3d_scale)
		var previous := PackedByteArray()
		var changed := 0
		var samples := 0
		# 以 800×450 为参考取左上樱花、右下树影，避开行人、车辆和主角。
		var canopy := int(shot.y) == 277
		var roi := Rect2i(4,5,149,132) if canopy else Rect2i(578,343,218,91)
		for i in 24:
			await RenderingServer.frame_post_draw
			var frame := get_viewport().get_texture().get_image()
			if dump and frame.save_png(folder+"/%d_%02d.png" % [int(shot.y),i]) != OK:
				push_error("连续帧保存失败")
				get_tree().quit(2)
				return
			var scale := Vector2(frame.get_size()) / Vector2(800,450)
			var part := frame.get_region(Rect2i(Vector2i(Vector2(roi.position)*scale),Vector2i(Vector2(roi.size)*scale)))
			part.convert(Image.FORMAT_L8)
			var current := part.get_data()
			if i > 0:
				samples += current.size()
				for index in current.size():
					if absi(current[index]-previous[index]) > 15:
						changed += 1
			previous = current
			await get_tree().process_frame
		var ratio := float(changed)/samples
		print("[tree] z=%d consecutive frames >15: %.3f%%" % [int(shot.y),ratio*100.0])
		# 树叶正常风摆仍有少量轮廓变化。旧着色器的静止机位超过三成像素跳变。
		if canopy and (ratio > 0.12 or changed == 0):
			push_error("静止机位树冠闪烁超限或采样帧没有变化")
			get_tree().quit(8)
			return
		print("[tree] end ",rig.cam.global_position," sun ",sun.shadow_enabled," ",sun.directional_shadow_max_distance," scale ",get_viewport().scaling_3d_scale)
		lv.get_node("StreetView").call("set_active",false)
		await _frames(4)
	_check_lods(lv)
	var pk := lv.get_node("PkLevel")
	var n := int(pk.call("step_names").size())
	# 强制走遍降档、恢复路径，验证开和关两种玩家设置都不会被覆盖。
	for enabled: bool in [true,false]:
		sun.shadow_enabled = enabled
		var expected := _shadow_state(sun)
		for stage in 2*n+1:
			pk.call("_go",n-absi(n-stage),"投影回归")
			await _frames(2)
			if _shadow_state(sun) != expected:
				push_error("自动降档改变阴影 %s -> %s" % [expected,_shadow_state(sun)])
				get_tree().quit(3)
				return
		print("[tree] shadow stages ",n," down/up stable ",expected)
	sun.shadow_enabled = original[0]
	_place(lv,Vector3(22,0,26),0.85,-0.02,9.0)
	await _frames(20)
	if _shadow_state(sun) != original:
		push_error("进出街区改变了阴影设置")
		get_tree().quit(4)
	print("[tree] outside ",_shadow_state(sun))

func _shadow_state(light: DirectionalLight3D) -> Array:
	return [light.shadow_enabled,light.directional_shadow_mode,light.directional_shadow_max_distance]

func _check_lods(lv: Node) -> void:
	var cells := {}
	var total := 0
	var largest := 0.0
	var mc: Node = lv.get("machi_view")
	for mi in mc.get_children():
		if not mi is GeometryInstance3D or not mi.custom_aabb.has_volume():
			continue
		var box: AABB = mi.transform * mi.custom_aabb
		var center := box.get_center().snapped(Vector3.ONE*0.01)
		largest = maxf(largest,box.size.length())
		cells.get_or_add(center,[]).append(Vector2(mi.visibility_range_begin,mi.visibility_range_end))
		total += 1
		if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			push_error("树木档位丢失投影")
			get_tree().quit(5)
	var expected := {}
	for group: Array in mc.get("data").head["groups"]:
		if str(group[6]).begins_with("tree"):
			expected[group[7]] = true
	for ranges: Array in cells.values():
		for r: Vector2 in ranges:
			if r.y > 0 and not ranges.any(func(b: Vector2) -> bool: return is_equal_approx(b.x,r.y)):
				push_error("树木 LOD 缺档 %s" % [ranges])
				get_tree().quit(6)
	print("[tree] LOD cells=",cells.size()," batches=",total," largest=",largest)
	if cells.is_empty() or cells.size() != expected.size() or largest > 100.0:
		push_error("树木剔除范围异常")
		get_tree().quit(7)
