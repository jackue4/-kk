extends "res://_tasks/promo/shots/g_lib.gd"
## 肩侧八卦诀盘近景：出手时诀盘转动、亮字

func run() -> void:
	fj_init()
	await world_begin(7)
	# 踩点选的开阔草甸（g_scout 的 2 号点）：朝北站，身后远处是天南城的天际线
	site(Vector3(-127.0, 0.0, -83.0), 0.0)
	await wait(1.5)
	home()
	await wait(0.3)
	clear_mobs()
	home()
	set_chain(["sword", "ice", "tri", "sword", "giant", "ice", "sky", "sword"])
	pack(5, 20.0, 5.0, [2, 2], 1.0e12, true)
	home()
	await wait(0.5)
	var wheel: Node3D = fj().get("wheel")
	say("wheel=%s at %s player %s" % [str(wheel), str(wheel.global_position if wheel != null else Vector3.ZERO), str(player.global_position)])
	# A 绕着诀盘的近景（先在人前侧，慢慢转到肩后顺着出手方向看出去）
	cam_fn(func(t: float) -> Dictionary:
		var w: Vector3 = wheel.global_position if is_instance_valid(wheel) else player.global_position + Vector3(0, 1.4, 0)
		var u := ease_io(t / 8.0)
		var ang := lerpf(0.7, PI - 0.55, u)
		var r := lerpf(2.3, 3.0, u)
		var cpos := w + (F * cos(ang) + S * sin(ang)) * r
		cpos.y = w.y + lerpf(0.15, 0.7, u)
		return {"pos": cpos, "look": w + F * lerpf(0.0, 3.0, u) + Vector3(0.0, 0.05, 0.0), "fov": lerpf(40.0, 46.0, u)})
	await frames(4)
	clip("g_wheel_close")
	await wait(0.8)
	for i in 9:
		cast()
		await wait(0.78)
	clip_end()
	# B 正面半身：人 + 诀盘，法术迎着镜头擦过去
	clear_mobs()
	home()
	pack(5, 22.0, 5.0, [2, 2], 1.0e12, true)
	home()
	set_chain(["tri", "sword", "ice", "tri", "seek", "sword"])
	await wait(0.4)
	cam_move(V(3.4, -1.4, 1.1, 0.0, 0.3, 1.35, 42.0), V(2.8, -1.9, 1.2, 0.0, 0.3, 1.4, 40.0), 5.0, "io")
	await frames(4)
	clip("g_wheel_front")
	await wait(0.6)
	for i in 6:
		cast()
		await wait(0.7)
	clip_end()
