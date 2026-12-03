extends "res://_tasks/promo/shots/e_cglib.gd"
## 镇岳（体修）· 觉醒「金身」：木兰草原里的觉醒过场 / 金身平砍 / 碎星（两个机位，犁沟）/ 千臂 / 撞山 / 终结技镇世（天降拳印，大坑）

func cast(i: int, tail := 1.6) -> void:
	keep_awake(30.0)
	skill(i)
	await wait(0.25)
	await wait_done(6.0)
	await wait(tail)


func run() -> void:
	await open_world("yujian", "mulan")

	# 1 觉醒过场
	await stage(6.0)
	cam_off()
	await wait(0.9)
	clip("zy_awk")
	say("awaken=%s" % str(await awaken()))
	await wait(2.4)
	clip_end()

	# 2 千臂：原地十拳 + 一掌全推飞，面前三个人
	await stage(2.8, false)
	set_home(f1, on_ground(T - R * 2.2 + D * 0.3, 1.3))
	set_home(f2, on_ground(T + R * 2.2 + D * 0.3, 1.3))
	keep_awake(30.0)
	cam_stage(H, T, 1.05, 4.2, 0.85, 0.5, 1.0, 44.0, 3.5, 0.5, 0.4)
	await wait(0.7)
	clip("zy_az")
	await cast(1, 1.6)
	clip_end()

	# 3a 碎星：机位在二十米外的拳路旁边，看它一路打穿、犁沟
	await stage(10.0, false, Vector3.ZERO, 0.15)
	set_home(f1, on_ground(T + D * 6.0, 1.3))
	set_home(f2, on_ground(T + D * 12.0, 1.3))
	keep_awake(30.0)
	cam_stage(H, T, 2.7, 3.2, 0.8, 0.4, 1.2, 38.0, 3.0, 0.0, 0.0)
	await wait(0.7)
	clip("zy_ae_front")
	await cast(0, 2.0)
	clip_end()

	# 3b 碎星：侧面全景
	await stage(10.0, false, Vector3.ZERO, 0.15)
	set_home(f1, on_ground(T + D * 6.0, 1.3))
	set_home(f2, on_ground(T + D * 12.0, 1.3))
	keep_awake(30.0)
	cam_stage(H, H + D * 26.0, 0.42, 12.0, 2.2, 0.42, 1.2, 52.0, 3.0, 1.2, 0.0)
	await wait(0.7)
	clip("zy_ae_side")
	await cast(0, 2.0)
	clip_end()

	# 4 撞山：迎着镜头一肩撞过来
	await stage(8.0)
	keep_awake(30.0)
	cam_stage(H, T, 1.45, 1.7, 0.8, 0.7, 1.0, 46.0, 2.5, 0.5, 0.0)
	await wait(0.7)
	clip("zy_aq")
	await cast(2, 1.6)
	clip_end()

	# 5a 镇世（终结技）：低机位仰拍，天上一只山一样的拳印砸下来
	await stage(8.0, false, Vector3.ZERO, 0.8)
	keep_awake(30.0)
	cam_stage(H, T, 0.55, 11.0, 0.8, 0.85, 4.5, 58.0, 4.0, 1.0, 0.2)
	await wait(0.7)
	clip("zy_ar_low")
	await cast(3, 2.8)
	clip_end()

	# 5b 镇世：镇岳身后过肩
	await stage(6.0)
	await pre_awaken()
	await stage(8.0, false, Vector3.ZERO, 0.8)
	keep_awake(30.0)
	cam_stage(H, T, -0.35, 1.6, 1.2, 0.9, 3.0, 54.0, 4.0, 0.5, 0.0)
	await wait(0.7)
	clip("zy_ar_back")
	await cast(3, 2.8)
	clip_end()
