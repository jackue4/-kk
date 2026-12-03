extends "res://_tasks/promo/shots/b_common.gd"
## 遁光的逐档速度感（蒙太奇用）：炼气 / 结丹 / 化神 / 大乘，同一个起点、同一个方向，游戏自己的跟随镜头（速度线、变焦、音爆、空间波动都是它的）。
## 片段 b_fly_<境界>：起飞 → 三段音爆 → 巡航。

func run() -> void:
	libs()
	set_realm(0)
	await enter_level("mulan")
	var sp := spot("plaza")
	hide_all()
	mobs_freeze(true, true)
	var yaw := float(arg("yaw", "0.0"))
	for r: int in [0, 2, 4, 7]:
		set_realm(r)
		cam_off()
		await goto(float(sp[0]), float(sp[1]), yaw)
		cam.call("snap", yaw, -0.22, 7.5)
		await wait(0.8)
		clip("b_fly_%d" % r)
		await wait(0.5)
		player.call("toggle_flight")
		act("move_forward", true)
		await wait(0.7)
		act("sprint", true)
		await wait(4.3)
		clip_end()
		act("sprint", false)
		act("move_forward", false)
		await wait(0.2)
		say("r=%d 飞到 %s 速度 %.0f" % [r, str(player.global_position), (player.get("velocity") as Vector3).length()])
		player.call("force_ground")
		await wait(0.3)
