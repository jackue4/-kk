extends "res://_tasks/promo/shots/e_cglib.gd"
## 苍鸿（剑修）· 觉醒「赤霄」：赤霄六连 / 蓄力血刃（迎面 + 侧面全景，沿途真破坏）/ 终结技一线天（自带过场）

func charge_release() -> void:
	P.air.demo_heavy("fwd", 0.75)
	await wait_until(func() -> bool: return P.air.state != P.air.A.CHARGE, 4.0)
	await wait_done()


func run() -> void:
	await open_world("canghong", "desert")
	await stage(6.0)
	await pre_awaken()

	# 1a 赤霄六连：苍鸿侧前中景
	await stage(15.0, true, Vector3.ZERO, 0.1)
	keep_awake(30.0)
	cam_stage(H, T, 0.2, 3.3, 0.9, 0.05, 1.05, 42.0, 3.5, 0.4, -0.25)
	await wait(0.7)
	clip("cg_ae_hero")
	skill(0)
	await chain_e()
	await wait_done()
	await wait(1.2)
	clip_end()

	# 1b 赤霄六连：挨打的人身后，红色刀光迎面连着飞来
	await restage(15.0)
	keep_awake(30.0)
	cam_stage(H, T, 1.2, 1.6, 0.9, 0.55, 1.0, 40.0, 3.5, 0.5, 0.0)
	await wait(0.7)
	clip("cg_ae_recv")
	skill(0)
	await chain_e()
	await wait_done()
	await wait(1.4)
	clip_end()

	# 2a 蓄力血刃：机位在三十米外的刀路旁边，长焦看它一路犁过来
	await stage(14.0, true, Vector3.ZERO, 0.15)
	keep_awake(30.0)
	cam_stage(H, T, 2.3, 4.0, 0.9, 0.3, 1.2, 36.0, 3.0, 0.0, 0.0)
	await wait(0.7)
	clip("cg_acs_front")
	await charge_release()
	await wait(2.4)
	clip_end()

	# 2b 蓄力血刃：侧面全景，看整条刀路和沿途炸开的地面
	await stage(14.0, true, Vector3.ZERO, 0.15)
	keep_awake(30.0)
	cam_stage(H, H + D * 40.0, 0.42, 15.0, 3.2, 0.42, 1.4, 54.0, 3.0, 1.5, 0.0)
	await wait(0.7)
	clip("cg_acs_side")
	await charge_release()
	await wait(2.4)
	clip_end()

	# 3 一线天（终结技，游戏自己的镜头：压暗近景 → 黑白冲击帧 → 远景挂线 → 齐断）
	await stage(8.0, false)
	keep_awake(30.0)
	cam_off()
	await wait(0.9)
	clip("cg_ar")
	skill(3)
	await wait(0.4)
	await wait_done(8.0)
	await wait(2.2)
	clip_end()
