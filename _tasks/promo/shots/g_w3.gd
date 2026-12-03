extends "res://_tasks/promo/shots/g_lib.gd"
## 木兰草原 · 补拍：天剑（两个机位）/ 天罚 / 冰魄神针（两个机位）/ 回风剑轮 / 剑冢 低机位近景

func reset(spawn: Callable, chain: Array, xinfa: Array = []) -> void:
	cam_off()
	clear_mobs()
	home()
	set_chain(chain, xinfa)
	await frames(6)
	spawn.call()
	home()
	await wait(0.4)


func shoot(name: String, pre: float, casts: int, gap: float, post: float) -> void:
	await frames(4)
	clip(name)
	await wait(pre)
	for i in casts:
		cast()
		if i < casts - 1:
			await wait(gap)
	await wait(post)
	clip_end()


func run() -> void:
	fj_init()
	await world_begin(7)
	site(Vector3(-127.0, 0.0, -83.0), 0.0)
	await wait(1.5)
	home()
	await wait(0.3)
	var king := func() -> void: mob(10, 16.0, 0.0, 2.0e8)
	var line := func() -> void:
		for i in 8:
			mob(0 if i % 2 == 0 else 2, 9.0 + 2.8 * float(i), (float(i % 2) - 0.5) * 1.0, 8.0)

	# 天剑 · 首领脚边低机位仰拍天门
	await reset(king, ["sky", "giant", "sword"])
	cam_move(V(10.5, 7.0, 0.6, 16.5, 0.0, 5.6, 60.0), V(11.5, 6.0, 0.5, 16.5, 0.0, 4.6, 58.0), 3.2, "out")
	await shoot("g_w_tianjian_low", 0.4, 1, 0.0, 3.4)

	# 天剑 · 主角身后低机位（人在前景，天门在首领头顶）
	await reset(king, ["sky", "giant", "sword"])
	cam_move(V(-3.4, 2.4, 0.9, 15.0, 0.0, 4.6, 54.0), V(-2.8, 2.0, 0.8, 16.0, 0.0, 4.2, 52.0), 3.2, "out")
	await shoot("g_w_tianjian_ots", 0.4, 1, 0.0, 3.4)

	# 天罚 · 怪群边上低机位
	await reset(func() -> void:
		mob(10, 16.0, 0.0, 6.0e8)
		pack(7, 16.0, 5.5, [0, 4], 2.0), ["twin", "sky", "giant", "sword", "sky", "burst", "ice"])
	cam_move(V(8.0, 8.5, 0.8, 16.0, 0.0, 4.6, 60.0), V(9.5, 7.5, 0.7, 16.0, 0.0, 3.8, 58.0), 3.6, "out")
	await shoot("g_w_tianfa_low", 0.4, 1, 0.0, 3.8)

	# 冰魄神针 · 从队尾迎着冰针看（长焦压缩）
	await reset(line, ["tri", "swift", "ice"])
	cam_move(V(34.0, 2.6, 1.5, 0.0, 0.0, 1.3, 34.0), V(33.0, 2.2, 1.4, 0.0, 0.0, 1.3, 32.0), 3.0, "out")
	await shoot("g_w_shenzhen_front", 0.4, 2, 0.9, 1.8)

	# 冰魄神针 · 侧前方斜看一线贯穿
	await reset(line, ["tri", "swift", "ice"])
	cam_move(V(3.0, 5.5, 1.3, 17.0, 0.0, 1.1, 54.0), V(5.0, 5.0, 1.2, 19.0, 0.0, 1.1, 52.0), 3.0, "out")
	await shoot("g_w_shenzhen_side", 0.4, 2, 0.9, 1.8)

	# 回风剑轮 · 贴近的侧面跟拍
	await reset(func() -> void:
		for i in 7:
			mob(0 if i % 2 == 0 else 4, 8.0 + 2.6 * float(i), (float(i % 2) - 0.5) * 1.4, 5.0e8), ["boomer", "giant", "sword"])
	cam_move(V(4.0, -6.0, 1.2, 12.0, 0.0, 1.2, 58.0), V(10.0, -6.5, 1.3, 16.0, 0.0, 1.2, 56.0), 4.2, "io")
	await shoot("g_w_jianlun_near", 0.4, 1, 0.0, 4.4)

	# 剑冢 · 低机位近景（飞剑从天上一柄接一柄落下）
	await reset(func() -> void: pack(9, 12.0, 3.6, [0, 4, 0, 2], 1.6e8), ["linger", "sword"])
	cam_move(V(7.0, 6.0, 0.9, 12.0, 0.0, 2.4, 58.0), V(8.5, 4.8, 0.8, 12.0, 0.0, 1.8, 54.0), 5.0, "io")
	await shoot("g_w_jianzhong_low", 0.4, 1, 0.0, 5.2)
