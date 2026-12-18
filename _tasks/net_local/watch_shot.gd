extends SceneTree
## 第二个号同房旁观：记录别人的法诀画面和撤离闪点。和 skill_shot.gd 连同一个试玩服一起开。
## godot --path . --script res://_tasks/net_local/watch_shot.gd -- --xiuxian-desktop --server=… --debug-player=名字 --shots=目录

func _initialize() -> void:
	_run.call_deferred()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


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
	var sync: RefCounted = main.get("_room_combat")
	var seen := {"starts": 0, "others": {}}
	sync.connect("notice", func(e: Dictionary) -> void:
		if int(e.get("kind", 0)) == 2 and int(e.get("source", -1)) != int(sync.get("self_id")):
			seen.starts += 1)
	var shots := 0
	var last := 0
	var alarm := false
	for i in 400:
		await _wait(0.15)
		if seen.starts > last and shots < 8:
			last = seen.starts
			# 正对着出招的人再截。
			for id: int in main.get("_room_people"):
				var badge := (main.get("_room_people") as Dictionary)[id] as Label3D
				if is_instance_valid(badge) and not sync.call("monster", id):
					var d := badge.global_position - (main.get("player") as Node3D).global_position
					if d.length() > 0.5:
						main.get("cam").call("snap", atan2(-d.x, -d.z), -0.1, 8.0)
			await _wait(0.1)
			root.get_texture().get_image().save_jpg("%s/W%d.jpg" % [dir, shots], 0.8)
			shots += 1
		var map: Node = main.get("hud").get("_lvmap")
		if not alarm and is_instance_valid(map) and not (map.get("pings") as Array).is_empty():
			alarm = true
			print("SHOT 旁观 看到撤离闪点 ", map.get("pings"))
			root.get_texture().get_image().save_jpg(dir + "/Walarm.jpg", 0.8)
	print("SHOT 旁观 别人弹道起点数 ", seen.starts, " 截图 ", shots, " 闪点 ", alarm)
	quit()
