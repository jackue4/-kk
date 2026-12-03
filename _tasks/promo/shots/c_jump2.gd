extends "res://_tasks/promo/shots/c_base.gd"
## 空间跳跃第二遍（沙海星，外部机位）：并排跟飞逼近 → 侧后方远景看黑洞撕开、遁光冲进去 → 隧道用游戏原镜头 → 沙海古墟高空环绕

func setup_profile() -> void:
	# 星球的境界锁（屏障、压暗、名字下的「××期方能飞抵」）看的是存档境界，不是主角身上临时设的：存档直接写成化神
	Profile.call("data")["realm"] = 4


func run() -> void:
	set_realm(4)
	ui_hide()
	await wait(0.6)
	var P: GDScript = load("res://scripts/hub_planets.gd")
	var jump: Node = m.get_node_or_null("SpaceJump")
	var dp: Vector3 = P.call("planet_pos", 1)
	var r := float((P.PLANETS[1] as Dictionary)["r"])
	await takeoff()
	var n := Vector3(-0.66, 0.22, 0.72).normalized()      # 从主城那一侧（西南偏上）逼近
	player.global_position = dp + n * (r + 560.0)
	player.set("velocity", -n * 90.0)
	fly(dp, true, true)
	var fwd := -n
	var side := fwd.cross(Vector3.UP).normalized()
	var up := side.cross(fwd).normalized()
	# 并排跟飞：遁光在画面左下，沙海星在右前方越来越大
	var s := {"p": Vector3.INF}
	cam_fn(func(t: float) -> Dictionary:
		var want: Vector3 = player.global_position - side * lerpf(9.0, 6.0, ease_io(t / 3.0)) + up * 1.6 - fwd * lerpf(4.0, 9.0, ease_io(t / 3.0))
		if (s["p"] as Vector3) == Vector3.INF:
			s["p"] = want
		s["p"] = (s["p"] as Vector3).lerp(want, 0.5)
		return {"pos": s["p"], "look": player.global_position + fwd * 120.0 + side * 10.0, "fov": 62.0})
	await frames(6)
	clip("c_jump2_approach")
	await wait_until(func() -> bool: return String(jump.get("phase")) != "", 8.0)
	# 黑洞撕开：机位停在侧后方高处，看遁光一路冲进洞口
	var p0: Vector3 = player.global_position
	var hole: Vector3 = p0 + fwd * 90.0
	var eye := p0 - fwd * 26.0 - side * 34.0 + up * 16.0
	var st := {"l": hole}
	cam_fn(func(t: float) -> Dictionary:
		st["l"] = (st["l"] as Vector3).lerp(hole.lerp(player.global_position, 0.35), 0.2)
		return {"pos": eye + fwd * t * 6.0, "look": st["l"], "fov": lerpf(58.0, 50.0, ease_io(t / 2.0))})
	clip("c_jump2_hole")
	await wait_until(func() -> bool: return String(jump.get("phase")) != "open", 6.0)
	clip_end()
	cam_off()
	fly_stop()
	await frames(3)
	clip("c_jump2_tunnel")
	await wait_until(func() -> bool: return String(jump.get("phase")) == "" and not bool(m.get("_switching")), 60.0)
	lv = m.get("level")
	say("arrived level=%s pos=%s" % [str(lv), str(player.global_position)])
	ui_hide()
	await wait(2.4)
	clip_end()

	# 到达沙海古墟高空：环绕拉开
	await settle(8.0)
	ui_hide()
	cam_orbit(player, 8.0, 30.0, 1.5, 10.0, 0.4, 2.6, 7.0, 50.0, 62.0, 1.0)
	await frames(4)
	clip("c_jump2_arrive")
	await wait(7.0)
	clip_end()
