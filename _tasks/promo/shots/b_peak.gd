extends "res://_tasks/promo/shots/b_common.gd"
## 大乘期的「天花板」（云梦山最高的石峰顶，脚下是云海和石林）：
##   b_peak_stand   远处推近：峰顶上站着的人（正面，推到半身）
##   b_peak_launch  接上一镜：原地起飞，遁光贴着镜头顶上掠出画
##   b_peak_away    反打：峰顶后上方看遁光三段音爆冲向天边
##   b_peak_cruise  游戏跟随机位的疾遁巡航（速度线 / 空间波动 / 变焦）
##   b_peak_slam    高空俯冲砸回峰顶，镜头从 9 米推到 4.5 米，人从蹲伏里站起

func run() -> void:
	libs()
	set_realm(7)
	await enter_level("mulan")
	var sp := spot("cloud")
	var yaw := float(sp[2])
	await goto(float(sp[0]), float(sp[1]), yaw)
	var pk := find_peak(float(sp[0]), float(sp[1]), 90.0)
	say("峰顶 %s 高 %.1f" % [str(pk), gnd(pk.x, pk.y)])
	await goto(pk.x, pk.y, yaw)
	hide_all()
	mobs_freeze(true, true)
	player.call("set_invuln", 900.0)
	var f := fwd_of(yaw)
	var s := right_of(yaw)
	var p: Vector3 = player.global_position
	# 试拍里确认过没有松树挡的那条视线：主角 → 镜头的水平方向
	var dirc := (-f * 30.0 + s * 12.0).normalized()
	var yawc := atan2(-dirc.x, -dirc.z)
	player.call("face_now", yawc)
	cam.call("snap", yawc, -0.26 + 0.1, 7.5)
	await wait(0.5)
	# ---- 推近 + 起飞 ----
	cam_fn(func(t: float) -> Dictionary:
		var e := ease_io(t / 4.4)
		var d := lerpf(26.0, 5.6, e)
		var q: Vector3 = player.global_position
		var up := clampf((q.y - p.y) * 0.5, 0.0, 6.0)      # 起飞时视线跟着抬一点
		return {"pos": p + dirc * d + Vector3(0, lerpf(3.2, 1.25, e), 0), "look": p + Vector3(0, lerpf(0.4, 1.05, e) + up, 0), "fov": lerpf(50.0, 44.0, e)})
	await frames(4)
	clip("b_peak_stand")
	await wait(4.9)
	clip("b_peak_launch")
	await wait(0.5)
	player.call("toggle_flight")
	act("move_forward", true)
	await wait(2.2)
	clip_end()
	act("move_forward", false)
	# ---- 反打：从峰顶后上方看它冲向天边 ----
	player.call("force_ground")
	player.global_position = p
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yawc)
	cam.call("snap", yawc, -0.26 + 0.06, 7.5)
	var eye := p - dirc * 10.0 + Vector3(0, 8.5, 0)
	var st := {"l": p + Vector3(0, 1.0, 0)}
	cam_fn(func(_t: float) -> Dictionary:
		var q: Vector3 = player.global_position + Vector3(0, 1.0, 0)
		var far := eye.distance_to(q)
		st["l"] = (st["l"] as Vector3).lerp(q, 0.14)
		return {"pos": eye, "look": st["l"], "fov": clampf(remap(far, 14.0, 400.0, 56.0, 30.0), 30.0, 56.0)})
	await wait(1.0)
	clip("b_peak_away")
	await wait(0.6)
	player.call("toggle_flight")
	act("move_forward", true)
	await wait(1.3)
	act("sprint", true)
	await wait(2.4)
	clip_end()
	# ---- 巡航：游戏跟随机位 ----
	cam_off(0.0)
	await frames(4)
	clip("b_peak_cruise")
	await wait(4.6)
	clip_end()
	act("sprint", false)
	act("move_forward", false)
	await wait(0.3)
	# ---- 俯冲砸回峰顶 ----
	player.set("velocity", Vector3.ZERO)
	player.global_position = p + Vector3(0, 170.0, 0)
	cam.call("snap", yawc, -0.26, 7.5)
	await lvl().call("prewarm", 6.0)
	player.set("velocity", Vector3.ZERO)
	player.global_position = p + Vector3(0, 170.0, 0)
	var t_slam := {"t": -1.0}
	cam_fn(func(t: float) -> Dictionary:
		var d := 9.5
		var h := 1.7
		var lk := 2.4
		if float(t_slam["t"]) >= 0.0:
			var e := ease_io((t - float(t_slam["t"]) - 0.5) / 2.2)
			d = lerpf(9.5, 4.4, e)
			h = lerpf(1.7, 1.1, e)
			lk = lerpf(2.4, 0.95, e)
		return {"pos": p + dirc * d + Vector3(0, h, 0), "look": p + Vector3(0, lk, 0), "fov": 50.0})
	await wait(0.8)
	clip("b_peak_slam")
	await wait(0.7)
	player.call("toggle_flight")
	await wait_until(func() -> bool: return int(player.get("st")) == 0, 4.0)
	t_slam["t"] = _cam_t
	say("砸地 st=%d 位置 %s" % [int(player.get("st")), str(player.global_position - p)])
	player.call("face_now", yawc)
	await wait(4.2)
	clip_end()
