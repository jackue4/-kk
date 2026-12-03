extends "res://_tasks/promo/shots/g_lib.gd"
## 木兰草原 · 玄冰系 / 雷系神通高光：玄冰狱 + 碎冰、九霄冰陨、冰魄神针、剑冰合璧、引雷、天罚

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

	# A 玄冰狱冻住一片 → 九剑碎冰
	await reset(func() -> void: pack(9, 13.0, 4.2, [0, 4, 0, 2], 1.0e12), ["sky", "linger", "ice", "tri", "tri", "sword"], ["frost"])
	cam_move(V(3.0, 8.5, 5.5, 13.0, 0.0, 1.0, 52.0), V(7.0, 7.5, 1.6, 13.0, 0.0, 1.4, 48.0), 5.6, "io")
	await frames(4)
	clip("g_w_bingyu_shatter")
	await wait(0.4)
	cast()
	await wait(2.6)
	cast()
	await wait(3.0)
	clip_end()

	# B 九霄冰陨：九枚玄冰接连砸下
	await reset(func() -> void: pack(11, 15.0, 6.0, [0, 0, 4, 2], 1.0), ["sky", "tri", "tri", "ice"])
	cam_move(V(4.0, 9.0, 0.7, 15.0, 0.0, 4.8, 56.0), V(6.0, 8.0, 0.6, 15.0, 0.0, 3.6, 54.0), 4.0, "out")
	await frames(4)
	clip("g_w_jiuxiao")
	await wait(0.4)
	cast()
	await wait(4.2)
	clip_end()

	# C 冰魄神针：五枚冰针一线穿空
	await reset(func() -> void:
		for i in 8:
			mob(0 if i % 2 == 0 else 2, 9.0 + 2.8 * float(i), (float(i % 2) - 0.5) * 1.2, 8.0), ["tri", "swift", "ice"])
	cam_move(V(-2.6, 1.7, 1.5, 22.0, 0.0, 1.0, 50.0), V(-1.8, 1.3, 1.2, 22.0, 0.0, 1.0, 46.0), 3.0, "out")
	await frames(4)
	clip("g_w_shenzhen")
	await wait(0.4)
	cast()
	await wait(0.9)
	cast()
	await wait(2.0)
	clip_end()

	# D 剑冰合璧：剑裹玄冰同出，打首领
	await reset(func() -> void: mob(11, 15.0, 0.0, 1.0e12), ["twin", "sword", "ice"])
	cam_move(V(3.6, -3.2, 1.3, 10.0, 0.6, 1.8, 50.0), V(5.5, -4.4, 1.5, 13.0, 0.4, 2.0, 50.0), 4.0, "io")
	await frames(4)
	clip("g_w_hebi")
	await wait(0.4)
	for i in 4:
		cast()
		await wait(0.85)
	await wait(0.8)
	clip_end()

	# E 引雷：法术落点一道接一道落雷
	await reset(func() -> void: pack(10, 15.0, 6.5, [0, 4, 0, 2], 1.5e8), ["thunder", "tri", "sword", "sky", "thunder", "tri", "ice"])
	cam_move(V(2.0, 10.5, 1.0, 14.0, 0.0, 4.0, 56.0), V(5.0, 9.0, 0.8, 15.0, 0.0, 3.4, 54.0), 5.0, "io")
	await frames(4)
	clip("g_w_thunder")
	await wait(0.4)
	cast()
	await wait(1.5)
	cast()
	await wait(3.2)
	clip_end()

	# F 天罚：双发 + 天降巨剑 + 天降迸裂冰
	await reset(func() -> void:
		mob(10, 16.0, 0.0, 6.0e8)
		pack(6, 16.0, 5.5, [0, 4], 2.0), ["twin", "sky", "giant", "sword", "sky", "burst", "ice"])
	cam_move(V(-5.5, -3.2, 2.6, 16.0, 0.0, 3.6, 56.0), V(-7.0, -4.0, 3.4, 16.0, 0.0, 3.0, 58.0), 4.0, "out")
	await frames(4)
	clip("g_w_tianfa")
	await wait(0.4)
	cast()
	await wait(4.0)
	clip_end()
