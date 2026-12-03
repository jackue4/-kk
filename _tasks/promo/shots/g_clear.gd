extends "res://_tasks/promo/shots/g_lib.gd"
## 木兰草原实战：一套成型的诀链（十个诀位 + 三条心法）清掉一大群怪

const BUILD := ["tri", "tri", "seek", "sword", "sky", "linger", "ice", "thunder", "giant", "sword"]


func horde() -> void:
	mob_spd = 2.6
	for i in 22:
		var a := -1.1 + 2.2 * float(i % 11) / 10.0
		var r := 17.0 + 6.0 * float(i / 11) + 2.0 * sin(float(i) * 1.7)
		mob([0, 0, 4, 2, 0, 6][i % 6], cos(a) * r, sin(a) * r, 8.0e7, i % 9 == 4, false)
	mob(10, 30.0, 0.0, 3.0e9, false, false)


func fight(secs: float) -> void:
	var n := 0
	while n < int(secs * 60.0):
		await process_frame
		n += 1
		if float(fj().get("cd")) <= 0.0:
			cast()


func run() -> void:
	fj_init()
	await world_begin(7)
	# 踩点选的开阔草甸（g_scout 的 2 号点）：朝北站，身后远处是天南城的天际线
	site(Vector3(-127.0, 0.0, -83.0), 0.0)
	await wait(1.5)
	home()
	await wait(0.3)

	# A 摇臂：从主角身后低处升起、绕到侧上方，看整套诀链倾泻出去
	clear_mobs()
	home()
	set_chain(BUILD, ["echo", "chain", "frost"])
	horde()
	home()
	await wait(0.3)
	cam_path([V(-4.0, 1.2, 1.3, 14.0, 0.0, 1.6, 54.0), V(-7.0, 4.0, 4.2, 15.0, 0.0, 1.2, 56.0), V(-6.0, 11.0, 8.0, 15.0, 0.0, 0.8, 56.0), V(3.0, 16.0, 6.5, 15.0, 0.0, 1.0, 54.0)], 11.0, "io")
	await frames(4)
	clip("g_clear_crane")
	await wait(0.4)
	await fight(11.0)
	clip_end()

	# B 怪群视角：从怪群后方低机位看主角一人压一片
	clear_mobs()
	home()
	set_chain(BUILD, ["echo", "chain", "frost"])
	horde()
	home()
	await wait(0.3)
	cam_move(V(27.0, 5.0, 1.4, 0.0, 0.0, 2.4, 44.0), V(22.0, 3.0, 1.0, 0.0, 0.0, 2.6, 46.0), 8.0, "io")
	await frames(4)
	clip("g_clear_front")
	await wait(0.4)
	await fight(8.0)
	clip_end()

	# C 带 HUD 的真实游玩视角
	clear_mobs()
	home()
	set_chain(BUILD, ["echo", "chain", "frost"])
	horde()
	home()
	ui_show()
	cam_off()
	cam.set("zoom", 9.0)
	cam.set("pitch", -0.3)
	cam.set("yaw", 0.0)
	await wait(0.5)
	clip("g_clear_hud")
	await fight(9.0)
	clip_end()
	ui_hide()
