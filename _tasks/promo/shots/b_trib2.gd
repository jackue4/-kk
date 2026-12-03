extends "res://_tasks/promo/shots/b_common.gd"
## 九天紫金雷劫（合体 → 大乘，坠魔谷）的干净画面两遍：
##   b_trial_7     游戏自己的渡劫镜头、雷劫界面藏掉（和 b_trial_1…6 同一套构图，蒙太奇的最后一格），到「大乘期」题字写完
##   b_trib_wide / b_trib_close / b_trib_done  电影机位：远景看劫云压顶和落雷 → 低机位贴着主角绕（法相在身后）→ 破境、题字
## 电影机位那一遍把雷劫脚本的镜头接口换成一个不在场景里的替身（它每帧写机位写到替身上），震动 / 空间破碎由这里按每道雷转发给真镜头。

func run() -> void:
	libs()
	var to := 7
	set_realm(to - 1)
	await enter_level("mulan")
	var sp := spot("demon")
	var yaw := float(sp[2])
	await goto(float(sp[0]), float(sp[1]), yaw)
	var o := find_open(float(sp[0]), float(sp[1]))
	await goto(o.x, o.y, yaw)
	hide_all()
	banner_on()
	(rd().get("_mob_root") as Node).set("visible", false)
	player.call("set_invuln", 900.0)
	var f := fwd_of(yaw)
	var s := right_of(yaw)
	var base: Vector3 = player.global_position
	cam.call("snap", yaw, -0.15, 6.5)
	await wait(1.0)
	# ---- 第一遍：游戏镜头，界面藏掉 ----
	clip("b_trial_7")
	await wait(0.4)
	rd().call("gm_tribulation", to)
	await wait_until(func() -> bool: return bool(rd().call("trib_active")), 5.0)
	var tb: Node = rd().get("_trib")
	drive_trib(tb, false)
	await wait_until(func() -> bool: return not bool(rd().get("_in_trib")), 60.0)
	await wait(3.4)
	clip_end()
	# ---- 第二遍：电影机位 ----
	await wait(1.5)
	player.call("set_realm", to - 1, false)
	player.call("force_ground")
	player.global_position = base
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	cam.call("snap", yaw, -0.15, 6.5)
	await wait(0.6)
	var lift := 4.0 + 0.6 * float(to)
	var pc := base + Vector3(0, lift + 0.95, 0)
	# 远景：身后低处仰看——主角被托在半空、法相现形、劫云和天环压在头顶；缓慢横移推近
	cam_fn(func(t: float) -> Dictionary:
		var e := ease_io(t / 5.2)
		var pos := base - f * lerpf(42.0, 31.0, e) + s * lerpf(-13.0, 5.0, e) + Vector3(0, lerpf(2.5, 4.5, e), 0)
		return {"pos": pos, "look": base + Vector3(0, lerpf(22.0, 25.0, e), 0), "fov": 64.0})
	await frames(4)
	clip("b_trib_wide")
	await wait(0.5)
	rd().call("gm_tribulation", to)
	await wait_until(func() -> bool: return bool(rd().call("trib_active")), 5.0)
	tb = rd().get("_trib")
	var sink: Node = (load("res://scripts/camera_rig.gd") as GDScript).new()
	tb.set("cam", sink)
	drive_trib(tb, false)
	_forward_fx(tb, to)
	await wait(5.3)
	# 近景：低机位贴着主角绕，仰拍落雷和身后的法相
	cam_fn(func(t: float) -> Dictionary:
		var a := yaw + PI * 0.8 + t * 0.4
		var r := lerpf(5.4, 6.4, clampf(t / 6.0, 0.0, 1.0))
		return {"pos": pc + Vector3(sin(a) * r, -2.3, cos(a) * r), "look": pc + Vector3(0, 1.3, 0), "fov": 56.0})
	hand = 0.4
	await frames(4)
	clip("b_trib_close")
	await wait_until(func() -> bool: return not is_instance_valid(tb) or int(tb.get("_phase")) == 2, 30.0)
	await wait(0.5)
	# 收尾：正面低机位跟着人落回地面，拉开看破境的剑环 / 天环和题字（人在左、题字在右）
	hand = 0.0
	var st := {"q": player.global_position}
	cam_fn(func(t: float) -> Dictionary:
		st["q"] = (st["q"] as Vector3).lerp(player.global_position, 0.2)
		var q: Vector3 = st["q"]
		var e := ease_out(t / 4.5)
		var d := lerpf(4.6, 8.6, e)
		return {"pos": q - f * d - s * (1.0 + 0.12 * d) + Vector3(0, lerpf(0.2, -0.4, e), 0), "look": q - s * (0.36 * d) + Vector3(0, lerpf(1.1, 2.4, e), 0), "fov": lerpf(46.0, 54.0, e)})
	await frames(4)
	clip("b_trib_done")
	await wait_until(func() -> bool: return not bool(rd().get("_in_trib")), 20.0)
	cam.set("impact_r", 0.95)
	await wait(3.6)
	clip_end()
	sink.free()


## 把每道雷的镜头震动 / 空间破碎转发给真镜头（雷劫脚本这一遍写的是替身）
func _forward_fx(tb: Node, r: int) -> void:
	var last := 0
	while is_instance_valid(tb):
		var d := int(tb.get("_done"))
		if d > last:
			last = d
			cam.call("add_trauma", 0.25 + 0.04 * float(r))
			cam.call("impact", 0.3 + 0.06 * float(r))
		if int(tb.get("_phase")) == 2 and last < 1000:
			last = 1000
			cam.call("impact", 1.0)
		await process_frame
