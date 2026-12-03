extends "res://_tasks/promo/shots/e_cglib.gd"
## 霜华（冰修）· 平时：沙海古墟里的平砍 / 霜环 / 冰棘（两个机位）/ 冰狱 → 冲上去碎冰 / 觉醒过场

func cast(i: int, tail := 1.6) -> void:
	skill(i)
	await wait(0.25)
	await wait_done(6.0)
	await wait(tail)


func run() -> void:
	await open_world("shuanghua", "desert", 4, 8, PI * 0.5)

	# 1 平砍四连（拂雪 / 挑霜 / 回风 / 霜华绽）
	await stage(3.0)
	cam_duo(f0, 3.0, 0.4, 0.3, 42.0, 1.0, 0.5, 0.22, -0.3, 0.9, 0.08, 5.0)
	await wait(0.7)
	clip("sh_m1")
	await m1()
	await wait(1.4)
	clip_end()

	# 2 霜环：三个人贴上来，一圈霜爆全震开
	await stage(3.4, false)
	set_home(f1, on_ground(H + D * 0.6 + R * 3.4, 1.3))
	set_home(f2, on_ground(H + D * 0.6 - R * 3.4, 1.3))
	cam_stage(H, T, 1.9, 2.6, 2.4, 0.1, 1.0, 50.0, 3.0, 0.8, 0.25)
	await wait(0.7)
	clip("sh_z")
	await cast(1, 1.6)
	clip_end()

	# 3a 冰棘：侧面看一排冰刺一路拱过去把人挑上天
	await stage(11.0)
	cam_stage(H, T, 0.55, 6.0, 0.8, 0.6, 1.2, 46.0, 3.0, 0.8, 0.0, f0, 0.25, 0.4)
	await wait(0.7)
	clip("sh_q_side")
	await cast(2, 1.6)
	clip_end()

	# 3b 冰棘：机位在目标身后低处，冰刺迎面拱过来
	await stage(11.0)
	cam_stage(H, T, 1.35, 1.7, 0.55, 0.55, 1.0, 42.0, 3.0, 0.3, 0.0)
	await wait(0.7)
	clip("sh_q_recv")
	await cast(2, 1.6)
	clip_end()

	# 4 冰狱 → 冻住 → 冲上去一套平砍把冰打碎
	await stage(9.0, false, Vector3.ZERO, 0.85)
	cam_stage(H, T, 1.0, 6.2, 1.2, 0.95, 1.3, 46.0, 5.0, 1.2, 0.45)
	await wait(0.7)
	clip("sh_r_combo")
	skill(3)
	await wait(0.25)
	await wait_done(4.0)
	await wait(0.55)
	await m1()
	await wait(1.6)
	clip_end()

	# 5 冰锥：霜华侧前近景，一指点出
	await stage(12.0, true, Vector3.ZERO, 0.1)
	cam_stage(H, T, 0.2, 2.6, 0.9, 0.04, 1.05, 40.0, 2.0, 0.3, -0.2)
	await wait(0.7)
	clip("sh_e")
	await cast(0, 1.0)
	clip_end()

	# 6 觉醒过场（游戏自己的镜头）
	await stage(6.0)
	cam_off()
	await wait(0.9)
	clip("sh_awk")
	say("awaken=%s" % str(await awaken()))
	await wait(2.4)
	clip_end()
