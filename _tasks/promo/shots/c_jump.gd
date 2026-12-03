extends "res://_tasks/promo/shots/c_base.gd"
## 空间跳跃全程（游戏自己的过场镜头）：飞近木兰星 → 黑洞 → 隧道 → 闪白 → 木兰草原高空；然后环绕揭示 + 俯冲落地

func setup_profile() -> void:
	# 星球的境界锁（屏障、压暗、名字下的「××期方能飞抵」）看的是存档境界，不是主角身上临时设的：存档直接写成化神
	Profile.call("data")["realm"] = 4


func run() -> void:
	set_realm(4)
	ui_hide()
	await wait(0.6)
	var P: GDScript = load("res://scripts/hub_planets.gd")
	var jump: Node = m.get_node_or_null("SpaceJump")
	var mp: Vector3 = P.call("planet_pos", 0)
	var r := float((P.PLANETS[0] as Dictionary)["r"])
	await takeoff()
	var n := Vector3(0.18, 0.52, 0.84).normalized()
	player.global_position = mp + n * (r + 720.0)
	player.set("velocity", -n * 90.0)
	fly(mp, true, true)
	# 逼近段：身后偏上的外部机位，星球越来越大
	var s := {"p": Vector3.INF}
	var side := (-n).cross(Vector3.UP).normalized()
	cam_fn(func(_t: float) -> Dictionary:
		var want: Vector3 = player.global_position + n * 9.0 + Vector3(0, 2.4, 0) + side * 2.6
		if (s["p"] as Vector3) == Vector3.INF:
			s["p"] = want
		s["p"] = (s["p"] as Vector3).lerp(want, 0.4)
		return {"pos": s["p"], "look": player.global_position - n * 80.0, "fov": 66.0})
	await frames(6)
	clip("c_jump_full")
	await wait_until(func() -> bool: return String(jump.get("phase")) != "", 8.0)
	say("phase=%s" % String(jump.get("phase")))
	cam_off()
	fly_stop()
	# 关卡是在隧道里建出来的，它自带的局内界面要重新藏一遍（每几帧补藏一次，到达那一刻就是干净的）
	var left := 60 * FPS
	while left > 0 and not (String(jump.get("phase")) == "" and not bool(m.get("_switching"))):
		await process_frame
		left -= 1
		if left % 6 == 0 and m.get("level") != null:
			ui_show()
			ui_hide()
	say("arrived level=%s pos=%s" % [str(m.get("level")), str(player.global_position)])
	lv = m.get("level")
	for _i in 156:
		await process_frame
		if _i % 6 == 0:
			ui_show()
			ui_hide()
	clip_end()

	# 到达后：绕主角拉开，脚下是整片木兰草原
	await settle(8.0)
	ui_show()
	ui_hide()
	cam_orbit(player, 6.0, 16.0, 1.2, 6.0, 2.6, 4.6, 7.0, 50.0, 60.0, 1.0)
	await frames(4)
	clip("c_arrive_orbit")
	await wait(7.0)
	clip_end()

	# 俯冲落地：地面仰拍，光剑从天而降砸进广场
	var sp: Vector3 = lv.call("spawn_point")
	var land := Vector3(player.global_position.x, sp.y, player.global_position.z)
	var eye := land + Vector3(9.0, 1.1, 12.0)
	var st := {"l": player.global_position}
	cam_fn(func(_t: float) -> Dictionary:
		st["l"] = (st["l"] as Vector3).lerp(player.global_position + Vector3(0, 1.0, 0), 0.25)
		return {"pos": eye, "look": st["l"], "fov": 52.0})
	await frames(4)
	clip("c_dive_land")
	await wait(0.8)
	player.call("toggle_flight")     # 空战 → 遁光
	await wait(0.25)
	player.call("toggle_flight")     # 遁光 + 够高 → 俯冲砸地
	await wait(4.5)
	clip_end()
