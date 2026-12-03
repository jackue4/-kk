extends "res://_tasks/promo/shots/c_base.gd"
## 神识一扫（带界面 / 不带界面 / 俯瞰）+ 探索发现（御风飞到禁制宝库前落地，镜头推到宝库）

func run() -> void:
	set_realm(6)
	lv = await enter_level("mulan")
	var rd: Node = lv.get("raid")
	var ss: Node = rd.get("shenshi")
	var Data: GDScript = load("res://scripts/raid_data.gd")
	(rd.get("_mob_root") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	# 找离出生点最近的禁制宝库
	var vault := {}
	var vd := INF
	for s: Dictionary in (rd.get("search").get("sites") as Array):
		if str(s["kind"]) == "vault" and not bool(s["done"]):
			var b: Vector2 = s["base"]
			if b.length() < vd and b.length() > 120.0:
				vd = b.length()
				vault = s
	var vb: Vector2 = vault["base"]
	say("vault at %s dist %.0f" % [str(vb), vd])
	var dir := vb.normalized()
	var side := Vector2(-dir.y, dir.x)
	var p2 := vb - dir * 60.0
	var yaw := atan2(-dir.x, -dir.y)
	var place := func(fwd: float, lat: float) -> Vector3:
		var q := p2 + dir * fwd + side * lat
		return Vector3(q.x, gy(q.x, q.y), q.y)
	player.call("force_ground")
	player.global_position = (place.call(0.0, 0.0) as Vector3) + Vector3(0, 0.2, 0)
	player.call("face_now", yaw)
	cam.call("snap", yaw, -0.2, 9.0)
	await settle(12.0)
	var reg: Dictionary = Data.REGIONS[0]
	var elite: Node3D = rd.call("_spawn_mob", int(reg["mobs"][0]), 0, place.call(30.0, -13.0), true, 3)
	var boss: Node3D = rd.call("_spawn_mob", int(reg["boss"]), 0, place.call(92.0, 30.0), false, 3)
	(rd.get("_mobs") as Array).append(elite)
	(rd.get("_mobs") as Array).append(boss)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	rd.call("_drop_item", place.call(22.0, 10.0), Data.call("make_gear", 3, rng), 999.0)
	rd.call("_drop_item", place.call(42.0, -2.0), Data.call("make_gear", 4, rng), 999.0)
	await wait(1.5)
	var hp: Vector3 = player.global_position
	var f3 := Vector3(dir.x, 0.0, dir.y)
	var r3 := Vector3(side.x, 0.0, side.y)

	# ---- 1 带界面的真实游玩视角 ----
	cam_off()
	ui_show()
	await wait(0.8)
	clip("c_scan_hud")
	await wait(0.6)
	ss.set("cd_left", 0.0)
	ss.call("scan")
	await wait(5.5)
	clip_end()
	await wait(4.0)

	# ---- 2 电影机位：肩后高处看光波扫过地形，再降下来推向被描边的目标 ----
	ui_hide()
	cam_path([
		{"pos": hp - f3 * 7.0 + r3 * 3.0 + Vector3(0, 3.0, 0), "look": hp + f3 * 20.0 + Vector3(0, 1.5, 0), "fov": 58.0},
		{"pos": hp - f3 * 16.0 + r3 * 6.0 + Vector3(0, 12.0, 0), "look": hp + f3 * 45.0, "fov": 62.0},
		{"pos": hp + f3 * 4.0 + r3 * 9.0 + Vector3(0, 7.0, 0), "look": hp + f3 * 60.0 + Vector3(0, 2.0, 0), "fov": 50.0},
	], 7.0)
	await frames(4)
	clip("c_scan_cine")
	await wait(0.8)
	ss.set("cd_left", 0.0)
	ss.call("scan")
	await wait(6.4)
	clip_end()
	await wait(4.0)

	# ---- 3 俯瞰：一圈光波从主角脚下荡开，扫过整片地形 ----
	cam_move({"pos": hp + Vector3(0, 70.0, 0) - f3 * 40.0, "look": hp + f3 * 20.0, "fov": 60.0},
			{"pos": hp + Vector3(0, 120.0, 0) - f3 * 70.0, "look": hp + f3 * 40.0, "fov": 60.0}, 6.0, "io")
	await frames(4)
	clip("c_scan_top")
	await wait(0.5)
	ss.set("cd_left", 0.0)
	ss.call("scan")
	await wait(5.5)
	clip_end()
	await wait(3.0)

	# ---- 4 探索发现：筑基御风飞向宝库，落地，镜头越过主角推到宝库 ----
	if is_instance_valid(elite):
		elite.queue_free()
	if is_instance_valid(boss):
		boss.queue_free()
	set_realm(1)
	var vp: Vector3 = Vector3(vb.x, gy(vb.x, vb.y), vb.y)
	var start: Vector3 = (place.call(-10.0, 0.0) as Vector3) + Vector3(0, 0.2, 0)
	player.global_position = start
	player.call("face_now", yaw)
	cam.call("snap", yaw, -0.2, 9.0)
	await wait(0.5)
	player.call("toggle_flight")
	await wait(0.8)
	player.global_position = start + Vector3(0, 9.0, 0)
	var land: Vector3 = vp - f3 * 11.0
	fly(land + Vector3(0, 2.0, 0), true)
	cam_follow(player, r3 * 4.5 - f3 * 7.5 + Vector3(0, 2.2, 0), f3 * 14.0 + Vector3(0, 0.6, 0), 55.0, 0.22)
	await frames(4)
	clip("c_discover")
	await wait_until(func() -> bool: return player.global_position.distance_to(land + Vector3(0, 2.0, 0)) < 4.0, 6.0)
	fly_stop()
	player.call("toggle_flight")      # 落地
	var now := cam_now()
	cam_move(now, {"pos": vp - f3 * 6.5 + r3 * 2.0 + Vector3(0, 1.6, 0), "look": vp + Vector3(0, 1.4, 0), "fov": 46.0}, 3.4, "io")
	await wait(4.4)
	clip_end()
