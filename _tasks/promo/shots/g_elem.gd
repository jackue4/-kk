extends "res://_tasks/promo/shots/g_lib.gd"
## 带 HUD 的实战：元素状态（毒 / 灼 / 感电 / 寒）上色飘字；再拍一段整套诀链清场

func run() -> void:
	fj_init()
	await world_begin(7)
	# 踩点选的开阔草甸（g_scout 的 2 号点）：朝北站，身后远处是天南城的天际线
	site(Vector3(-127.0, 0.0, -83.0), 0.0)
	await wait(1.5)
	home()
	await wait(0.3)

	# A 元素飘字（游戏自己的身后机位 + HUD）
	clear_mobs()
	home()
	set_chain(["tri", "venom", "sword", "giant", "flame", "sword", "thunder", "tri", "ice"])
	mob_spd = 1.0
	pack(7, 13.0, 4.0, [2, 4, 0, 2, 4], 1.0e12, false)
	ui_show()
	cam_off()
	cam.set("zoom", 7.0)
	cam.set("pitch", -0.22)
	await wait(0.5)
	clip("g_elem_hud")
	var n := 0
	while n < 60 * 11:
		await process_frame
		n += 1
		cam.set("yaw", 0.0 + 0.12 * sin(float(n) / 150.0))
		if float(fj().get("cd")) <= 0.0:
			cast()
	clip_end()

	# B 同一场，外部机位贴近怪群看上色的数字
	ui_hide()
	clear_mobs()
	home()
	mob_spd = 1.0
	pack(7, 13.0, 4.0, [2, 4, 0, 2, 4], 1.0e12, false)
	await wait(0.4)
	cam_move(V(6.0, 7.0, 2.2, 12.0, 0.0, 1.6, 46.0), V(8.5, 6.0, 1.8, 12.0, 0.0, 1.6, 44.0), 9.0, "io")
	await frames(4)
	clip("g_elem_close")
	n = 0
	while n < 60 * 9:
		await process_frame
		n += 1
		if float(fj().get("cd")) <= 0.0:
			cast()
	clip_end()
