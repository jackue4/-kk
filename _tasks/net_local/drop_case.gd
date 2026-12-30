extends SceneTree
## NET-01 断线自检的客户端：照 drop_rig.py 逐条发来的指令做动作、报现状。只在做动作时碰主角，不持续改位置。
## 指令写在 --cmd=目录 下的 N.txt，做完打一行 DONE N；现状打成 DROP <json>。

var main: Node
var player: Node3D
var dir := "user://"
var held := {}


func _initialize() -> void:
	_run.call_deferred()


func _arg(k: String, d: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.trim_prefix(k + "=")
	return d


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	held[code] = down


func _tap(code: Key, hold := 0.06) -> void:
	_key(code, true)
	await _wait(hold)
	_key(code, false)
	await _wait(0.04)


func _run() -> void:
	dir = _arg("--shots", "user://")
	var cmd := _arg("--cmd", "")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	var n := 1
	while true:
		await _wait(0.05)
		main = current_scene
		var path := "%s/%d.txt" % [cmd, n]
		if main == null or not FileAccess.file_exists(path):
			continue
		var text := FileAccess.get_file_as_string(path).strip_edges()
		if text == "":
			continue
		player = main.get("player")
		var link: Object = main.get("_room_transport")
		if link != null and not link.is_connected("received", _trace):
			link.connect("received", _trace)
		var w := text.split(" ", false)
		var ok := true
		match w[0]:
			"wait": ok = await _until(w[1], float(w[2]))
			"enter": ok = await _enter(w.size() > 1)
			"do": await _do(w[1])
			"rep": _rep(w[1])
			"shot": await _shot(w[1])
			"click": ok = _click(w[1])
			"sleep": await _wait(float(w[1]))
			"release":
				for k: Key in held:
					if held[k]: _key(k, false)
			"home": main.call("_return_to_hall")
			"quit":
				print("DONE %d" % n)
				quit()
				return
		print("DONE %d %s" % [n, "ok" if ok else "FAIL"])
		n += 1


## 传输层的状态和错误原文，界面上只有一句「连接失败」
func _trace(kind: String, header: Dictionary, _rows: PackedFloat32Array) -> void:
	if kind == "state" or kind == "error":
		print("TRACE %d %s %s" % [Time.get_ticks_msec(), kind, str(header.get("state", header.get("message", "")))])


func _cond(what: String) -> bool:
	var st := str(main.get("_room_state"))
	var nav := bool(main.get("_room_navigation"))
	match what:
		"closed": return st == "closed"
		"reconnecting": return st == "reconnecting"
		"lobby": return st == "ready" and nav and main.get("level") == null
		"city": return st == "ready" and is_instance_valid(main.get("level")) and not bool(main.get("_switching")) and nav
		"loading": return str(main.get("_field_loading")) != ""
		"level": return is_instance_valid(main.get("level"))
	return false


func _until(what: String, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		if _cond(what):
			return true
		await _wait(0.05)
	return false


func _enter(nowait: bool) -> bool:
	for i in 40:
		if bool(main.call("enter_from_gate", _arg("--map", "city"))):
			return true if nowait else await _until("city", 240.0)
		await _wait(0.25)
	return false


func _click(which: String) -> bool:
	var b: Variant = (main.get("_room_auth") as Object).get("_" + which)
	if not (b is Button) or not (b as Button).is_visible_in_tree():
		return false
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = (b as Button).get_global_rect().get_center() * root.get_final_transform()
		e.global_position = e.position
		e.pressed = down
		root.push_input(e, false)
	return true


func _do(what: String) -> void:
	var veh: Object = main.get("_veh")
	match what:
		"fist": await _tap(KEY_1)
		"sword": await _tap(KEY_2)
		"fight":
			await _tap(KEY_2)
			await _wait(0.5)
			for i in 3: await _tap(KEY_J)
			_tap(KEY_E)
		"fly":
			await _tap(KEY_F)
			_key(KEY_W, true)
			_key(KEY_SHIFT, true)
			await _wait(4.0)
		"car", "jet", "meteor":
			var id := "meteor" if what == "car" else what
			print("summon ", veh.call("summon", id))
			await _wait(1.0)
			_key(KEY_W, true)
			if what == "jet": _key(KEY_SPACE, true)
			await _wait(3.0)
		"morph":
			print("eat ", (player.get("fruit") as Object).call("eat"))
			await _wait(2.0)
		"die":
			player.get("melee").set("hp", 0.0)
			player.call("die_now")
			await _wait(1.0)
		"extract":
			var rd: Object = (main.get("level") as Object).get("raid")
			rd.call("_leave", {})
			await _wait(1.2)
		"hunt": await _hunt(40.0, 5)
		"refresh":
			print("refresh ", ((load("res://scripts/raid_profile.gd") as GDScript).call("remote_actions") as Object).call("refresh"))
			await _wait(2.0)
		"m1":      # 剑连着砍，断开那一下正在出招
			await _tap(KEY_2)
			await _wait(0.5)
			var end := Time.get_ticks_msec() + 60000
			while Time.get_ticks_msec() < end and is_instance_valid(main.get("level")):
				await _tap(KEY_J)
		"bag": await _tap(KEY_B)
		"hold_charge":
			await _tap(KEY_2)
			_key(KEY_J, true)
			await _wait(1.0)


## 飞到最近的怪身边打，边打边捡，直到包里有 want 件或到点
func _hunt(secs: float, want: int) -> void:
	var raid: Object = (main.get("level") as Object).get("raid")
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	await _tap(KEY_2)
	while Time.get_ticks_msec() < end and (raid.get("bag") as Array).size() < want:
		player.get("melee").set("hp", 100.0)
		raid.call("pick_nearest")
		var best: Node3D = null
		for m: Variant in (raid.get("_mobs") as Array):
			if is_instance_valid(m) and float((m as Object).get("hp")) > 0.0 and (best == null or (m as Node3D).global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position)):
				best = m
		if best == null:
			await _wait(0.2)
			continue
		var d := best.global_position - player.global_position
		if d.length() > 3.0:
			player.global_position += d.limit_length(minf(d.length() - 2.0, 60.0 * root.get_process_delta_time()))
			await process_frame
			continue
		(main.get("cam") as Object).set("yaw", atan2(-d.x, -d.z))
		await _tap(KEY_J)
		await _wait(0.1)


func _v(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]


func _rep(tag: String) -> void:
	var P: GDScript = load("res://scripts/raid_profile.gd")
	var hub: Node3D = main.get("hub")
	var cam: Node3D = main.get("cam")
	var veh: Variant = main.get("_veh")
	var hud: Object = main.get("hud")
	var auth: Object = main.get("_room_auth")
	var mel: Object = player.get("melee")
	var d := {"tag": tag, "ms": Time.get_ticks_msec(), "state": main.get("_room_state"), "nav": main.get("_room_navigation"), "sw": main.get("_switching"),
			"level": is_instance_valid(main.get("level")), "lid": main.get("_level_id"), "round": main.get("_room_round"),
			"auth": auth.get("_recovery") if auth != null else -1, "msg": (auth.get("_message") as Label).text if auth != null and auth.get("_message") != null else "",
			"at": _v(player.global_position), "vel": _v(player.get("velocity")), "st": player.get("st"), "pmode": player.process_mode, "dead": player.get("dead"),
			"floor": (player as CharacterBody3D).is_on_floor(), "vis": (player.get("visual") as Node3D).visible, "xf": _v((player.get("visual") as Node3D).position),
			"weapon": player.get("weapon"), "acct_weapon": P.call("weapon"), "hp": snappedf(float(mel.get("hp")), 0.1), "mp": snappedf(float(player.get("mp")), 0.1),
			"morph": player.get("fruit") != null and bool((player.get("fruit") as Object).get("active")), "awake": player.get("air").get("awakened"),
			"hub_on": hub.get("active"), "hub_vis": hub.visible, "spawn": _v(hub.call("spawn_point")), "cam": _v((cam.get("cam") as Node3D).global_position), "cine": cam.get("cine_k"), "rig": [cam.is_processing(), cam.can_process(), _v(cam.global_position), (cam.get("target") as Node3D) == player, snappedf(float(cam.get("yaw")), 0.01), (cam.get("cam") as Camera3D).current, _v(cam.get("_warp_off")), snappedf(float(cam.get("_occ_d")), 0.01)],
			"lobby_hud": hud.get("lobby"), "compact": hud.get("compact"), "veh": [veh.get("driving"), veh.call("_flying"), (veh.get("hud") as Node).get("visible"), (veh.get("air") as Object).get("hud").visible] if is_instance_valid(veh) else [],
			"hud_a": ((hud.get("_combat") as CanvasItem).modulate.a if hud.get("_combat") is CanvasItem else -1.0), "speed": [(hud.get("_speed") as CanvasItem).is_visible_in_tree(), (hud.get("_speed") as CanvasItem).modulate.a],
			"ts": Engine.time_scale, "paused": paused, "mouse": Input.mouse_mode, "fade": snappedf(float((main.get("level_ui") as Object).get("_fade").color.a), 0.01),
			"blur": (main.get("_blur_rect") as CanvasItem).visible, "no3d": root.disable_3d,
			"acct": {}}
	if P.call("remote_actions") != null:
		d["acct"] = {"ready": P.call("remote_ready"), "money": P.call("lingshi"), "stash": (P.call("stash") as Array).size(), "carry": ((P.call("remote_actions") as Object).call("field", "carry", []) as Array).size(), "gear": (P.call("gear") as Array).size(), "lv": P.call("lv"), "wxp": (P.call("remote_actions") as Object).call("field", "wxp", null), "stats": (P.call("remote_actions") as Object).call("field", "stats", null)}
	if is_instance_valid(main.get("level")) and is_instance_valid((main.get("level") as Object).get("raid")):
		var rd: Object = (main.get("level") as Object).get("raid")
		d["bag"] = (rd.get("bag") as Array).size()
		d["running"] = rd.get("running")
		if rd.get("_claims") != null:
			d["claims"] = (rd.get("_claims") as Object).call("size")
	var layers: Array = []
	for c: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		if c.visible:
			layers.append(str(c.name).left(18))
	d["layers"] = layers
	print("DROP ", JSON.stringify(d))


func _shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [dir, tag], 0.82)
