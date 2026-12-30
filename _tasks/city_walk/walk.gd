extends "res://scripts/city/city_boot.gd"
## SCN-01. 复用实际进图，固定机位对照。--city-look --tag=scn_base --city-hour=14 --city-no-raid

const SHOTS := [
	["cross", 22, 26, 0.85, 0.092, 14.0],
	["road", -30, -6, -2.0, 0.035, 14.0],
	["shop", 87, 6, 0.08, 0.045, 14.0],
	["hill", -0.5, 444, 0.07, 0.03, 14.0],
	["evening", 4, 6, 0.25, 0.19, 18.0],
	["night", 22, 26, 0.85, 0.08, 21.5],
]


func _views() -> Array:
	var views: Array = []
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--eye="):
			var v := arg.trim_prefix("--eye=").split(",")
			if v.size() == 6:
				views.append([v[0], float(v[1]), float(v[2]), float(v[3]), float(v[4]), float(v[5])])
	if not OS.get_cmdline_user_args().has("--only-eyes"):
		views.append_array(SHOTS)
	return views


func _press_view() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_P
		key.pressed = down
		Input.parse_input_event(key)
		await _frames(2)


func _look(lv: Node) -> void:
	var rig: CameraRig = m.get("cam")
	var body: Player = m.get("player")
	var hud: CanvasLayer = m.get("hud")
	var mood: Node = lv.get("_mood")
	var tag := "scn"
	var args := OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("--tag="):
			tag = arg.get_slice("=", 1)
	var walk: Node = lv.get_node_or_null("StreetView")
	var manual := walk == null
	if args.has("--walk-film"):
		await _record(lv, rig, body, mood, walk)
		return
	if manual:
		body.body_root.hide()
		hud.hide()
		rig.set_process(false)
	for v: Array in _views():
		var yaw := float(v[3])
		var pitch := float(v[4])
		_place(lv, Vector3(v[1], 0, v[2]), yaw, pitch, 8.0)
		mood.call("gm_hour", float(v[5]))
		if manual:
			rig.global_transform = Transform3D(rig.look_basis(), body.global_position + Vector3.UP * 1.62)
			rig.cam.rotation = Vector3.ZERO
			rig.cam.fov = 57.0
		elif not bool(walk.get("active")):
			await _press_view()
		if args.has("--walk-play"):
			print("[street] play ", v, " ", body.global_position)
			while is_inside_tree():
				await get_tree().process_frame
			return
		await _frames(18)
		await _secs(0.55)
		if not manual and not bool(walk.get("active")):
			push_error("SCN street mode not active at %s" % v[0])
		print("[street] ", v[0], " ", rig.cam.global_position, " fov ", rig.cam.fov, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prim ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		await m.call("_shot", tag + "_" + str(v[0]))
		if args.has("--walk-profile") and str(v[0]) == "gate":
			var samples := PackedFloat32Array()
			var t0 := Time.get_ticks_usec()
			for i in 150:
				await get_tree().process_frame
				var t1 := Time.get_ticks_usec()
				if i >= 30:
					samples.append(float(t1 - t0) * 0.001)
				t0 = t1
			samples.sort()
			print("[street] gate 120 frames p50/p95/max ms ", samples[59], " / ", samples[113], " / ", samples[119])
		if args.has("--walk-dk") and str(v[0]) == "gate":
			await _damage(lv, tag)
	if not manual:
		await _press_view()
		await _frames(3)
		print("[street] restored ", body.body_root.visible and hud.visible and rig.cam.fov > 59.0)
		await m.call("_shot", tag + "_return")
		if args.has("--walk-touch"):
			for on in [true, false]:
				for down in [true, false]:
					var finger := InputEventScreenTouch.new()
					finger.index = 0
					finger.pressed = down
					finger.double_tap = down
					finger.position = get_viewport().get_visible_rect().size * Vector2(0.5, 0.07)
					# 测试点是拉伸后的画布坐标，避免将 1600×900 当成手机窗口像素再次拉伸。
					get_viewport().push_input(finger, true)
					await _frames(3)
				print("[street] touch expected ", on, " actual ", walk.get("active"))


func _damage(lv: Node, tag: String) -> void:
	const Destruct := preload("res://scripts/destruct.gd")
	var data: Object = lv.get("data")
	var dc: Node = lv.get("dk_city")
	var dk: Node = dc.get("dk")
	var box: PackedInt32Array = data.get("b_box")
	var half: int = data.get("half")
	var b := 21
	var base := float((data.get("b_base") as PackedFloat32Array)[b])
	var y := floorf((base + 4.0) / 8.0) * 8.0 + 4.0
	for x in range(box[b * 4] - half + 3, box[b * 4 + 2] - half + 1, 9):
		for z in range(box[b * 4 + 1] - half + 3, box[b * 4 + 3] - half + 1, 9):
			Destruct.blast(Vector3(x, y, z), 7.5, 1.0, Vector3.ZERO, {"remote": true})
	await _secs(1.0)
	var end := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < end and (int(dk.call("collapses_pending")) > 0 or not (dk.get("_falls") as Array).is_empty()):
		await get_tree().process_frame
	await _secs(4.4)
	print("[street] 21 cut ", dk.call("cut_of", b), " base ", base)
	await m.call("_shot", tag + "_after")
	lv.call("dk_reset")
	await _secs(1.6)
	print("[street] 21 reset ", dc.get("dk") != dk)
	await m.call("_shot", tag + "_reset")


## 用实际场景和街景相机录制。--fixed-fps 24，分镜为帧数、钟点、起止 (x,z,偏航,仰角)。
func _record(lv: Node, rig: CameraRig, body: Player, mood: Node, walk: Node) -> void:
	var takes := [
		[168, 12.70, Vector4(96.1, -5.8, -0.021, 0.13), Vector4(96.55, -23, -0.02, 0.047)],
		[84, 12.70, Vector4(96.22, -20.5, 1.05, 0.08), Vector4(95.75, -24.5, 1.75, 0.075)],
		[84, 12.70, Vector4(96.25, -20, -0.99, 0.065), Vector4(96.81, -24.45, -1.58, 0.023)],
		[96, 12.70, Vector4(97.6, -39, -0.29, 0.098), Vector4(100.85, -49, -0.255, 0.14)],
		[72, 21.50, Vector4(22.2, 26.5, 0.94, 0.10), Vector4(19.15, 23.1, 0.615, 0.165)],
		[96, 21.50, Vector4(96.2, -5.58, -0.021, 0.095), Vector4(96.5, -12.4, -0.01, 0.145)],
	]
	var dir := "res://_shots/walk_frames/"
	DirAccess.make_dir_recursive_absolute(dir)
	var frame := 0
	for take: Array in takes:
		var a: Vector4 = take[2]
		var b: Vector4 = take[3]
		_place(lv, Vector3(a.x, 0, a.y), a.z, a.w, 8.0)
		mood.call("gm_hour", float(take[1]))
		if not bool(walk.get("active")):
			await _press_view()
		await _frames(26)
		print("[street] take ", frame, " ", a, " -> ", b)
		for i in int(take[0]):
			var t := float(i) / (float(take[0]) - 1.0)
			var pos := a.lerp(b, t)
			rig.yaw = pos.z
			rig.pitch = pos.w
			body.global_position = Vector3(pos.x, float(lv.call("floor_at", pos.x, pos.y)), pos.y)
			await RenderingServer.frame_post_draw
			if not bool(walk.get("active")):
				push_error("SCN lost camera on frame %d" % frame)
				return
			var img := get_viewport().get_texture().get_image()
			var err := img.save_jpg(dir + "%04d.jpg" % frame, 0.956)
			if err != OK:
				push_error("SCN recording error %d" % err)
				return
			frame += 1
			await get_tree().process_frame
	print("[street] recorded ", frame)
	walk.call("set_active", false)
