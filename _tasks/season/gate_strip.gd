extends "res://_tasks/dailyquest/phone_flow.gd"
## 都市计划和任务页走公用转场的连续帧：大厅按钮进都市计划 → 换到任务页 → 换回来。真的手机总控 + 假服务端，每 3 帧拍一格。
## python -I _tasks/metro/run.py _tasks/season/gate_strip.gd [--web] -- --tag=pc
## 图：_shots/preview/sgate_<tag>_<哪一步>.jpg；headless 只查没有哪一帧露出底下。

const COLS := 5


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.get_slice("=", 1)
	create_timer(90.0, true, false, true).timeout.connect(func() -> void:
		print("[dq] FAIL 超时")
		quit(2))
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-sgate-%d.json" % OS.get_process_id())
	var bg := ColorRect.new()      # 大厅的替身：露出来一眼看得见
	bg.color = Color("3fae5a")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	_m = Room.new()
	root.add_child(_m)
	_c = Ctl.new()
	_c.set("main", _m)
	Profile.bind_remote(_t)
	_emit("baseline", {"recoveryId": 1, "scene": {"mapId": "lobby"}})
	_row["lv"] = 26
	_push()
	_m.add_child(_c)
	await _secs(0.8)
	await _strip("season", func() -> void: _c.call("open_season"))
	await _strip("quest", func() -> void: (_c.get("quests") as Node).emit_signal("switched", "quest"))
	await _strip("back", func() -> void: (_c.get("quests") as Node).emit_signal("switched", "season"))
	(_c.get("quests") as Node).call("shut", false, true)
	await _strip("dock_quest", func() -> void: _c.call("open_quests"))
	Profile.unbind_remote()
	_m.queue_free()
	await _secs(0.2)
	print("[dq] %s %s" % ["PASS" if _bad == 0 else "FAIL", _tag])
	quit(1 if _bad else 0)


func _strip(nm: String, act: Callable) -> void:
	var head := DisplayServer.get_name() == "headless"
	var shots: Array[Image] = []
	act.call()
	var t0 := Time.get_ticks_msec()
	var after := 0
	for i in 500:
		await process_frame
		if not head and i % 3 == 0 and shots.size() < 45:
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.resize(480, int(480.0 * float(im.get_height()) / float(im.get_width())), Image.INTERPOLATE_BILINEAR)
			shots.append(im)
		after = after + 1 if not is_instance_valid(_c.get("_veil")) else 0
		if after > 50:
			break
	_need(_c.get("quests") != null, nm + " 没开成")
	print("[dq] %s %d 毫秒" % [nm, Time.get_ticks_msec() - t0])
	if shots.is_empty():
		return
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var out := Image.create(w * COLS, h * ceili(shots.size() / float(COLS)), false, shots[0].get_format())
	for i in shots.size():
		out.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % COLS) * w, (i / COLS) * h))
	out.save_jpg("res://_shots/preview/sgate_%s_%s.jpg" % [_tag, nm], 0.85)
