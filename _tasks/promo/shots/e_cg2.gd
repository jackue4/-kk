extends "res://_tasks/promo/shots/e_cglib.gd"
## 苍鸿（剑修）· 平时：沙海古墟里的平砍 + 归剑 / 飞光（两个机位）/ 裂空 / 落英 / 觉醒过场

func run() -> void:
	await open_world("canghong", "desert")

	# 1 平砍三剑 + 归剑引爆：贴近侧前
	await stage(3.0)
	cam_stage(H, T, 0.85, 3.4, 0.9, 0.45, 1.0, 40.0, 3.5, 0.3, 0.25)
	await wait(0.7)
	clip("cg_m1")
	await m1()
	await wait(1.6)
	clip_end()

	# 2a 飞光三连：苍鸿的侧前中景，看三下挥剑和刀光出手
	await stage(14.0, true, Vector3.ZERO, 0.1)
	cam_stage(H, T, 0.22, 3.2, 0.9, 0.06, 1.05, 42.0, 2.5, 0.3, -0.2)
	await wait(0.7)
	clip("cg_e_hero")
	skill(0)
	await chain_e()
	await wait_done()
	await wait(1.0)
	clip_end()

	# 2b 飞光三连：机位在挨打的人身后，刀光迎面飞来
	await restage(14.0)
	cam_stage(H, T, 1.2, 1.5, 0.9, 0.55, 1.0, 40.0, 2.5, 0.4, 0.0)
	await wait(0.7)
	clip("cg_e_recv")
	skill(0)
	await chain_e()
	await wait_done()
	await wait(1.2)
	clip_end()

	# 3 裂空：对手在前景，身上凭空裂开三道斩痕；苍鸿在后面隔空一挑
	await stage(8.0, true, Vector3.ZERO, 0.8)
	cam_stage(H, T, 1.32, 1.9, 0.9, 0.8, 1.05, 40.0, 2.5, 0.3, 0.15)
	await wait(0.7)
	clip("cg_q")
	skill(2)
	await wait(0.2)
	await wait_done()
	await wait(1.6)
	clip_end()

	# 4 落英：绕着对手五次闪身斩 + 归剑五痕齐爆
	await stage(5.0, true, Vector3.ZERO, 0.9)
	cam_stage(H, T, 1.0, 5.6, 1.0, 1.0, 1.0, 44.0, 3.6, 0.6, 0.6)
	await wait(0.7)
	clip("cg_r")
	skill(3)
	await wait(0.3)
	await wait_done(6.0)
	await wait(1.8)
	clip_end()

	# 5 觉醒过场（游戏自己的镜头：蓄势 → 漫画冲击帧 → 气浪）
	await stage(6.0)
	cam_off()
	await wait(0.9)
	clip("cg_awk")
	say("awaken=%s" % str(await awaken()))
	await wait(2.4)
	clip_end()

	# 6 觉醒后的平砍（赤霄：每斩送一道短刀光）
	keep_awake(30.0)
	await stage(3.0)
	keep_awake(30.0)
	cam_stage(H, T, 0.85, 3.4, 0.9, 0.45, 1.0, 40.0, 3.5, 0.3, 0.25)
	await wait(0.7)
	clip("cg_am1")
	await m1()
	await wait(1.6)
	clip_end()
