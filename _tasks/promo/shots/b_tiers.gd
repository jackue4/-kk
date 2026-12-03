extends "res://_tasks/promo/shots/b_common.gd"
## 同一记蓄满的重击，逐档打出去的分量（蒙太奇用）：炼气 / 结丹 / 化神 / 大乘。
## 半空中、木桩侧后方的近机位：主角从左后冲进来出拳——看飘出来的伤害数字（炼气个位数 → 大乘上亿）、顿帧、冲击圈和木桩被轰出去多远。
## 片段 b_tier_<境界>。

func run() -> void:
	libs()
	set_realm(0)
	await enter_level("mulan")
	var sp := spot("plaza")
	var yaw := float(sp[2])
	await goto(float(sp[0]), float(sp[1]), yaw)
	hide_all()
	mobs_freeze(true, true)
	var f := fwd_of(yaw)
	var s := right_of(yaw)
	var base: Vector3 = player.global_position
	var Dummy: GDScript = load("res://scripts/enemy_dummy.gd")
	var air: Node = player.get("air")
	for r: int in [0, 2, 4, 7]:
		set_realm(r)
		player.call("force_ground")
		player.global_position = base
		player.set("velocity", Vector3.ZERO)
		var d: Node3D = Dummy.new()
		d.set("kind", 1)
		d.set("max_hp", 1.0e9)
		d.set("hp", 1.0e9)
		d.position = base + f * 9.0 + Vector3(0, 15.0, 0)
		lvl().add_child(d)
		await wait(0.3)
		player.call("enter_air_combat")
		await wait(0.9)
		player.global_position = d.global_position - f * 6.5 + Vector3(0, -0.4, 0)
		player.set("velocity", Vector3.ZERO)
		player.call("face_now", yaw)
		cam.call("snap", yaw, -0.1, 6.5)
		air.set("target", d)
		# 近机位：在木桩的侧后方，主角从画面左后冲进来出拳，木桩往右前方的纵深飞出去；镜头的视线带一点滞后地跟着木桩
		var d0: Vector3 = d.global_position
		var st := {"l": d0 + f * 1.0}
		cam_fn(func(_t: float) -> Dictionary:
			var want: Vector3 = d0 + f * 1.0
			if is_instance_valid(d):
				want = d0.lerp(d.global_position, 0.6) + f * 1.0
			st["l"] = (st["l"] as Vector3).lerp(want, 0.06)
			return {"pos": d0 - f * 4.2 + s * 5.2 + Vector3(0, -0.5, 0), "look": st["l"], "fov": 50.0})
		await wait(0.6)
		clip("b_tier_%d" % r)
		await wait(0.4)
		var p0: Vector3 = d.global_position
		air.call("demo_heavy", "fwd", 1.2)
		await wait(3.4)
		clip_end()
		say("r=%d 木桩飞出 %.1f 米" % [r, d.global_position.distance_to(p0)])
		d.queue_free()
		await wait(0.2)
