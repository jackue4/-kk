extends "res://_tasks/promo/shots/e_cglib.gd"
## 霜华（冰修）· 觉醒「玄冰之心」：连珠 / 凛冬 / 冰川（两个机位）/ 终结技永冻

func cast(i: int, tail := 1.6) -> void:
	keep_awake(30.0)
	skill(i)
	await wait(0.25)
	await wait_done(6.0)
	await wait(tail)


func run() -> void:
	await open_world("shuanghua", "desert", 4, 8, PI * 0.5)
	await stage(6.0)
	await pre_awaken()

	# 1 连珠：三根冰锥连发，机位在挨打的人身后
	await stage(13.0)
	keep_awake(30.0)
	cam_stage(H, T, 1.22, 1.6, 0.9, 0.5, 1.0, 40.0, 2.5, 0.4, 0.0)
	await wait(0.7)
	clip("sh_ae")
	await cast(0, 1.2)
	clip_end()

	# 2 凛冬：更大的一圈霜爆，三个人围着
	await stage(3.6, false)
	set_home(f1, on_ground(H + D * 0.6 + R * 3.8, 1.3))
	set_home(f2, on_ground(H + D * 0.6 - R * 3.8, 1.3))
	keep_awake(30.0)
	cam_stage(H, T, 2.2, 3.0, 2.8, 0.1, 1.0, 52.0, 3.0, 1.0, 0.3)
	await wait(0.7)
	clip("sh_az")
	await cast(1, 1.8)
	clip_end()

	# 3a 冰川：侧面全景
	await stage(11.0, false)
	keep_awake(30.0)
	cam_stage(H, T, 0.6, 7.5, 1.0, 0.65, 1.4, 50.0, 3.0, 1.0, 0.0, f0, 0.2, 0.4)
	await wait(0.7)
	clip("sh_aq_side")
	await cast(2, 1.8)
	clip_end()

	# 3b 冰川：迎面低机位
	await stage(11.0, false)
	keep_awake(30.0)
	cam_stage(H, T, 1.5, 2.0, 0.55, 0.55, 1.1, 44.0, 3.0, 0.3, 0.0)
	await wait(0.7)
	clip("sh_aq_recv")
	await cast(2, 1.8)
	clip_end()

	# 4a 永冻（终结技）：侧面全景，三个人
	await stage(8.0, false, Vector3.ZERO, 0.8)
	keep_awake(30.0)
	cam_stage(H, T, 0.85, 9.0, 1.3, 0.85, 2.2, 54.0, 4.0, 1.5, 0.3)
	await wait(0.7)
	clip("sh_ar_side")
	await cast(3, 2.6)
	clip_end()

	# 4b 永冻：霜华身后过肩（放完觉醒结束，所以先重新觉醒）
	await stage(6.0)
	await pre_awaken()
	await stage(8.0, false, Vector3.ZERO, 0.8)
	keep_awake(30.0)
	cam_stage(H, T, -0.32, 1.5, 1.3, 0.9, 1.8, 50.0, 4.0, 0.5, 0.0)
	await wait(0.7)
	clip("sh_ar_back")
	await cast(3, 2.6)
	clip_end()
