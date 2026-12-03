extends "res://_tasks/promo/shots/g_lib.gd"
## 木兰草原 · 飞剑系神通高光：万剑归宗（三个机位）/ 天剑 / 回风剑轮 / 剑冢 / 周天剑阵

const W33 := ["tri", "tri", "tri", "tri", "seek", "sword"]


func reset(spawn: Callable, chain: Array, xinfa: Array = []) -> void:
	cam_off()
	clear_mobs()
	home()
	set_chain(chain, xinfa)
	await frames(6)
	spawn.call()
	home()
	await wait(0.4)


func run() -> void:
	fj_init()
	await world_begin(7)
	# 踩点选的开阔草甸（g_scout 的 2 号点）：朝北站，身后远处是天南城的天际线
	site(Vector3(-127.0, 0.0, -83.0), 0.0)
	await wait(1.5)
	home()
	await wait(0.3)
	var wolves := func() -> void: pack(12, 15.0, 5.5, [0, 0, 4, 0, 2])

	# A 万剑归宗 · 正面低机位（剑伞在身后撑开）
	await reset(wolves, W33)
	cam_move(V(6.0, 2.0, 0.8, 0.0, 0.0, 2.4, 50.0), V(5.0, 3.4, 1.1, 0.4, 0.0, 2.7, 54.0), 2.6, "out")
	await frames(4)
	clip("g_w_wanjian_front")
	await wait(0.5)
	cast()
	await wait(3.4)
	clip_end()

	# B 万剑归宗 · 身后高机位（看剑雨落进怪群）
	await reset(wolves, W33)
	cam_move(V(-6.0, 2.6, 3.0, 9.0, 0.0, 1.4, 55.0), V(-8.5, 3.6, 4.8, 11.0, 0.0, 0.8, 58.0), 3.2, "out")
	await frames(4)
	clip("g_w_wanjian_back")
	await wait(0.5)
	cast()
	await wait(3.6)
	clip_end()

	# C 万剑归宗 · 侧面全景
	await reset(wolves, W33)
	cam_move(V(6.5, 16.0, 1.9, 7.0, 0.0, 2.4, 58.0), V(7.5, 14.0, 1.5, 7.5, 0.0, 2.2, 56.0), 3.4, "out")
	await frames(4)
	clip("g_w_wanjian_side")
	await wait(0.5)
	cast()
	await wait(3.6)
	clip_end()

	# D 天剑：天门落下擎天巨剑，砸首领
	await reset(func() -> void:
		mob(10, 17.0, 0.0, 2.0e8)
		pack(4, 17.0, 5.0, [0, 0]), ["sky", "giant", "sword"])
	cam_move(V(8.0, 9.5, 0.7, 16.0, 0.0, 5.2, 52.0), V(9.5, 8.0, 0.6, 16.5, 0.0, 4.4, 50.0), 3.0, "out")
	await frames(4)
	clip("g_w_tianjian")
	await wait(0.4)
	cast()
	await wait(3.6)
	clip_end()

	# E 回风剑轮：巨剑抡成剑轮，一路去回
	await reset(func() -> void:
		for i in 7:
			mob(0 if i % 2 == 0 else 4, 9.0 + 3.0 * float(i), (float(i % 2) - 0.5) * 1.6, 3.0), ["boomer", "giant", "sword"])
	cam_move(V(5.0, -11.0, 1.6, 13.0, 0.0, 1.3, 58.0), V(11.0, -11.5, 1.9, 16.0, 0.0, 1.3, 56.0), 4.2, "io")
	await frames(4)
	clip("g_w_jianlun")
	await wait(0.4)
	cast()
	await wait(4.6)
	clip_end()

	# F 剑冢：九柄飞剑一柄接一柄落下插一地
	await reset(func() -> void: pack(9, 13.0, 4.0, [0, 4, 0, 2], 4.0e8), ["linger", "sword"])
	cam_move(V(4.0, 7.5, 6.0, 13.0, 0.0, 0.6, 50.0), V(7.5, 8.5, 3.6, 13.0, 0.0, 1.0, 50.0), 4.5, "io")
	await frames(4)
	clip("g_w_jianzhong")
	await wait(0.4)
	cast()
	await wait(5.4)
	clip_end()

	# G 周天剑阵：六剑绕身护体，怪从四面扑上来；散阵齐射
	mob_spd = 2.4
	await reset(func() -> void:
		for i in 9:
			var a := TAU * float(i) / 9.0 + 0.3
			mob(0 if i % 3 != 0 else 4, cos(a) * 8.5, sin(a) * 8.5, 2.0, false, false), ["orbit", "tri", "sword"])
	cam_orbit(player, 6.5, 5.0, 2.6, 1.5, 2.2, 4.6, 7.6, 52.0, 48.0, 1.3, "io")
	await frames(4)
	clip("g_w_zhoutian")
	await wait(0.4)
	cast()
	await wait(7.6)
	clip_end()
