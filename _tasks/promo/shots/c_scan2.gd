extends "res://_tasks/promo/shots/c_base.gd"
## 神识透视描边的推近 + 探索发现重拍（从空中降向禁制宝库，落地后镜头推到宝库）

func run() -> void:
	set_realm(6)
	lv = await enter_level("mulan")
	ui_hide()
	var rd: Node = lv.get("raid")
	var ss: Node = rd.get("shenshi")
	var Data: GDScript = load("res://scripts/raid_data.gd")
	(rd.get("_mob_root") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	var vault := {}
	var vd := INF
	for s: Dictionary in (rd.get("search").get("sites") as Array):
		if str(s["kind"]) == "vault" and not bool(s["done"]):
			var b: Vector2 = s["base"]
			if b.length() < vd and b.length() > 120.0:
				vd = b.length()
				vault = s
	var vb: Vector2 = vault["base"]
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
	var boss: Node3D = rd.call("_spawn_mob", int(reg["boss"]), 0, place.call(52.0, 16.0), false, 3)
	(rd.get("_mobs") as Array).append(elite)
	(rd.get("_mobs") as Array).append(boss)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	rd.call("_drop_item", place.call(22.0, 10.0), Data.call("make_gear", 3, rng), 999.0)
	rd.call("_drop_item", place.call(40.0, -2.0), Data.call("make_gear", 4, rng), 999.0)
	await wait(1.5)
	var hp: Vector3 = player.global_position
	var f3 := Vector3(dir.x, 0.0, dir.y)
	var r3 := Vector3(side.x, 0.0, side.y)

	# ---- 1 透视描边：光波扫过之后，镜头从主角身边推向被描出来的精英 / 首领 / 法宝 ----
	var ep: Vector3 = elite.global_position
	cam_fix(hp - f3 * 6.0 + r3 * 2.6 + Vector3(0, 2.6, 0), hp + f3 * 30.0 + Vector3(0, 1.0, 0), 56.0)
	await frames(4)
	clip("c_scan_xray")
	await wait(0.5)
	ss.set("cd_left", 0.0)
	ss.call("scan")
	await wait(1.3)
	cam_move(cam_now(), {"pos": ep - f3 * 13.0 + r3 * 5.0 + Vector3(0, 3.2, 0), "look": ep + f3 * 14.0 + r3 * 6.0 + Vector3(0, 1.5, 0), "fov": 48.0}, 3.4, "io")
	await wait(4.6)
	clip_end()
	await wait(3.0)

	# ---- 2 探索发现：筑基御风从空中降向宝库，落地，镜头推到宝库 ----
	var vp := Vector3(vb.x, gy(vb.x, vb.y), vb.y)
	for mb: Variant in (rd.get("_mobs") as Array):
		if is_instance_valid(mb) and (mb as Node3D).global_position.distance_to(vp) < 70.0:
			(mb as Node3D).queue_free()
	set_realm(1)
	var land := vp - f3 * 12.0 + Vector3(0, 0.3, 0)
	land.y = gy(land.x, land.z) + 0.3
	var start := land - f3 * 46.0 + Vector3(0, 26.0, 0)
	player.call("toggle_flight")
	await wait(0.9)
	player.global_position = start
	player.set("velocity", Vector3.ZERO)
	fly(land + Vector3(0, 1.5, 0), true)
	cam_follow(player, r3 * 3.6 - f3 * 6.5 + Vector3(0, 2.6, 0), f3 * 16.0 + Vector3(0, -3.0, 0), 56.0, 0.2)
	await frames(6)
	clip("c_discover")
	await wait_until(func() -> bool: return player.global_position.distance_to(land + Vector3(0, 1.5, 0)) < 3.0, 7.0)
	fly_stop()
	player.call("toggle_flight")      # 落地
	_aim(f3)
	cam_move(cam_now(), {"pos": vp - f3 * 6.5 + r3 * 2.0 + Vector3(0, 1.6, 0), "look": vp + Vector3(0, 1.4, 0), "fov": 46.0}, 3.2, "io")
	await wait(4.2)
	clip_end()
