extends "res://_tasks/promo/shots/b_common.gd"
## 渡劫（大世界）：合体圆满 → 九天紫金雷劫 → 大乘。拍两遍：
##   b_trib_play  游戏自己的渡劫镜头 + 真实界面（「挡」的圆钮、连击、渡劫成功）
##   b_trib_wide / b_trib_close  藏界面的电影机位：远景看劫云压顶和落雷 → 低机位绕着主角硬抗
## --to=N 换成别的劫（1 三九 … 7 九天紫金）。

func run() -> void:
	libs()
	var to := int(arg("to", "7"))
	set_realm(to - 1)
	await enter_level("mulan")
	var sp := spot("demon")
	await goto(float(sp[0]), float(sp[1]), float(sp[2]))
	if arg("open", "1") == "1":
		var o := find_open(float(sp[0]), float(sp[1]))
		await goto(o.x, o.y, float(sp[2]))
	hide_all()
	banner_on()
	(rd().get("_mob_root") as Node).set("visible", false)
	player.call("set_invuln", 900.0)
	var yaw := float(sp[2])
	var f := fwd_of(yaw)
	var s := right_of(yaw)
	cam.call("snap", yaw, -0.15, 6.5)
	await wait(1.0)
	# ---- 第一遍：游戏镜头 + 真实界面 ----
	clip("b_trib_play")
	await wait(0.5)
	rd().call("gm_tribulation", to)
	await wait_until(func() -> bool: return bool(rd().call("trib_active")), 5.0)
	var tb: Node = rd().get("_trib")
	drive_trib(tb, true)
	await wait_until(func() -> bool: return not bool(rd().get("_in_trib")), 60.0)
	await wait(3.0)
	clip_end()
	say("第一遍完：境界 %d" % int(player.get("realm_idx")))
	# ---- 第二遍：电影机位 ----
	await wait(2.5)
	player.call("set_realm", to - 1, false)
	await wait(0.5)
	var base: Vector3 = player.global_position
	var lift := 4.0 + 0.6 * float(to)
	var pc := base + Vector3(0, lift + 1.0, 0)
	# 远景：斜后方高处的全景——广场、被托到半空的主角、头顶压下来的劫云和天环；缓慢横移 + 推近
	cam_fn(func(t: float) -> Dictionary:
		var u := clampf(t / 8.0, 0.0, 1.0)
		var e := ease_io(u)
		var pos := base - f * lerpf(46.0, 36.0, e) + s * lerpf(-15.0, 7.0, e) + Vector3(0, lerpf(13.0, 9.0, e), 0)
		return {"pos": pos, "look": base + Vector3(0, lerpf(17.0, 19.0, e), 0), "fov": lerpf(64.0, 58.0, e)})
	await frames(4)
	clip("b_trib_wide")
	await wait(0.6)
	rd().call("gm_tribulation", to)
	await wait_until(func() -> bool: return bool(rd().call("trib_active")), 5.0)
	tb = rd().get("_trib")
	drive_trib(tb, false)
	await wait(7.2)
	# 近景：低机位贴着主角绕，仰拍落雷
	cam_fn(func(t: float) -> Dictionary:
		var a := yaw + PI * 0.75 + t * 0.42
		var r := lerpf(6.2, 7.6, clampf(t / 8.0, 0.0, 1.0))
		return {"pos": pc + Vector3(sin(a) * r, -2.6, cos(a) * r), "look": pc + Vector3(0, 1.6, 0), "fov": 58.0})
	hand = 0.5
	await frames(4)
	clip("b_trib_close")
	await wait_until(func() -> bool: return not is_instance_valid(tb) or int(tb.get("_phase")) == 2, 30.0)
	await wait(1.3)
	clip("b_trib_done")
	hand = 0.0
	# 收尾：从近处拉开，看破境的天环和题字
	var p2: Vector3 = player.global_position
	cam_move({"pos": p2 + f * 5.0 - s * 1.6 + Vector3(0, -1.0, 0), "look": p2 - s * 1.4 + Vector3(0, 1.0, 0), "fov": 46.0},
			{"pos": p2 + f * 13.0 - s * 4.0 + Vector3(0, -3.0, 0), "look": p2 - s * 3.0 + Vector3(0, 3.0, 0), "fov": 56.0}, 3.5, "out")
	await wait_until(func() -> bool: return not bool(rd().get("_in_trib")), 20.0)
	await wait(3.2)
	clip_end()
