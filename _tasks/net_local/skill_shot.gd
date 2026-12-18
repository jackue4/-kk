extends SceneTree
## 连本机试玩服，从地面点按四个拳技能并截图，看本人画面有没有出来。
## 用法：先开 play_server.mjs，再 godot --path . --script res://_tasks/net_local/skill_shot.gd -- --xiuxian-desktop --server=… --debug-player=名字 --shots=目录

func _initialize() -> void:
	_run.call_deferred()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _tap(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(0.06)


func _run() -> void:
	var dir := "user://"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.trim_prefix("--shots=")
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	var end := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < end:
		await _wait(0.5)
		if current_scene != null and current_scene.has_method("enter_from_gate") and current_scene.call("enter_from_gate", "city"):
			break
	var main := current_scene
	while Time.get_ticks_msec() < end and not (main.get("level") != null and main.call("_room_combat_allowed")):
		await _wait(0.5)
	await _wait(3.0)
	var sync: RefCounted = main.get("_room_combat")
	sync.connect("notice", func(e: Dictionary) -> void:
		if int(e.get("kind", 0)) == 4 and int(e.id) == int(sync.get("self_id")):
			print("SHOT 回执 ", e.get("skill"), " ", e.get("ok")))
	var player := main.get("player") as Player
	for row: Array in [["E", KEY_E], ["Z", KEY_Z], ["Q", KEY_Q], ["R", KEY_R]]:
		print("SHOT 按 ", row[0], " 空中=", player.st == Player.St.AIR)
		var t0 := Time.get_ticks_msec()
		_tap(row[1])
		for i in 9:
			await _wait(0.12)
			await RenderingServer.frame_post_draw
			print("SHOT ", row[0], i, " ", Time.get_ticks_msec() - t0, " 动作=", player.air.rig.get("cur"))
			root.get_texture().get_image().save_jpg(dir + "/" + row[0] + str(i) + ".jpg", 0.8)
		await _wait(1.5)
	# 键盘 1 2 3 和 Tab 换兵器，等房间确认。
	for row: Array in [["2", KEY_2, "sword"], ["3", KEY_3, "fajue"], ["1", KEY_1, "fist"], ["Tab", KEY_TAB, "sword"]]:
		await _tap(row[1])
		await _wait(1.0)
		print("SHOT 换兵器 ", row[0], " ", player.weapon, " ", "通过" if player.weapon == row[2] else "失败")
	# 法诀按诀链一道道放，游标应当走完一轮回到开头。
	await _tap(KEY_3)
	await _wait(1.0)
	var slots := []
	for i in 5:
		slots.append(sync.get("fajue_slot"))
		print("SHOT 回执 位置 ", player.global_position.snapped(Vector3.ONE * 0.1))
		await _tap(KEY_J)
		for k in 4:
			await _wait(0.22)
			if i < 3:
				root.get_texture().get_image().save_jpg("%s/F%d%d.jpg" % [dir, i, k], 0.8)
	print("SHOT 换 法诀诀位 ", slots)
	await _tap(KEY_2)
	await _wait(0.8)
	print("SHOT 已用过 ", load("res://scripts/raid_profile.gd").data().get("tutorial", {}))
	await _tap(KEY_B)
	await _wait(0.3)
	print("SHOT 背包 ", main.call("_level_bag_open"))
	await _wait(0.6)
	root.get_texture().get_image().save_jpg(dir + "/bag.jpg", 0.8)
	var ui: CanvasLayer = (main.get("level").get("_raid_view") as Node).call("_pack_ui")
	var pack: Node = ui.get("mgr")
	var show := func(what: String) -> void:
		print("SHOT ", what, " 背包=", (pack.get("bag") as Array).map(func(it: Dictionary) -> String: return it.name),
				" 穿着=", (pack.get("gear") as Array).size(), " 戒=", (pack.get("ring") as Array).size())
	show.call("开局")
	var steps := [["取下", "unequip", 0], ["穿上", "equip", -1], ["收进戒", "protect", 0], ["取回", "take", 0], ["整理", "sort", 0]]
	for st: Array in steps:
		var at := int(st[2])
		if at < 0:
			at = (pack.get("bag") as Array).find_custom(func(it: Dictionary) -> bool: return it.kind == "gear")
		ui.call("ask", st[1], at)
		await _wait(0.7)
		show.call(st[0])
	for use: String in ["reveal", "rune"]:
		ui.call("ask", "use", (pack.get("bag") as Array).find_custom(func(it: Dictionary) -> bool: return it.get("use", "") == use))
		await _wait(1.2)
		show.call("用 " + use)
		if use == "reveal":
			print("SHOT 用 标点=", (ui.get("_marks").get("rows") as Array).size(), " 小地图=", is_instance_valid((main.get("hud").get("_lvmap") as Node).get("search")))
	await _tap(KEY_B)
	await _wait(0.5)
	print("SHOT 关上 ", not main.call("_level_bag_open"), " 阵=", (main.get("level").get("_raid_view").get("_tags") as Dictionary).keys().filter(func(k: String) -> bool: return k.contains("rune")))
	root.get_texture().get_image().save_jpg(dir + "/rune.jpg", 0.8)
	for i in 20:
		await _wait(1.0)
		if main.get("level") == null:
			print("SHOT 撤离 约 ", i + 1, " 秒后离图")
			break
		if i == 15:
			root.get_texture().get_image().save_jpg(dir + "/out.jpg", 0.8)
	quit()
