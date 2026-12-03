extends "res://_tasks/promo/shots/e_cglib.gd"
## 苍鸿 · 补拍：平砍 + 归剑 / 裂空 / 落英 / 觉醒平砍（上一轮机位偏低，人顶到画面上沿）

func run() -> void:
	await open_world("canghong", "desert")

	# 1 平砍三剑 + 归剑引爆
	await stage(3.0)
	cam_duo(f0, 3.0, 0.4, 0.3, 42.0, 1.0, 0.5, 0.22, -0.3, 0.9, 0.08, 5.0)
	await wait(0.7)
	clip("cg_m1")
	await m1()
	await wait(1.6)
	clip_end()

	# 2 落英：绕着对手五次闪身斩 + 归剑五痕齐爆（机位跟对手）
	await stage(5.0, true, Vector3.ZERO, 0.9)
	cam_stage(H, T, 1.0, 6.0, 1.1, 1.0, 1.2, 46.0, 3.6, 0.6, 0.6, f0, 0.6, 0.2)
	await wait(0.7)
	clip("cg_r")
	skill(3)
	await wait(0.3)
	await wait_done(6.0)
	await wait(1.8)
	clip_end()

	# 3 裂空：对手身上凭空裂开三道斩痕，苍鸿在后面隔空一挑
	await stage(8.0, true, Vector3.ZERO, 0.8)
	cam_stage(H, T, 1.12, 3.4, 1.2, 0.88, 1.2, 42.0, 2.5, 0.3, 0.2, f0, 0.5, 0.2)
	await wait(0.7)
	clip("cg_q")
	skill(2)
	await wait(0.2)
	await wait_done()
	await wait(1.6)
	clip_end()

	# 4 觉醒后的平砍（赤霄：每斩送一道短刀光）
	await stage(6.0)
	await pre_awaken()
	await stage(3.0)
	keep_awake(30.0)
	cam_duo(f0, 3.0, 0.4, 0.3, 42.0, 1.0, 0.5, 0.22, -0.3, 0.9, 0.08, 5.0)
	await wait(0.7)
	clip("cg_am1")
	await m1()
	await wait(1.6)
	clip_end()

	# 5 落英 · 第二机位：高一点的俯角环绕
	P.air.end_awaken()
	await wait(0.4)
	await stage(5.0, true, Vector3.ZERO, 0.9)
	cam_stage(H, T, 1.0, 7.0, 3.6, 1.0, 1.2, 46.0, 3.6, 0.8, -0.7, f0, 0.6, 0.2)
	await wait(0.7)
	clip("cg_r_high")
	skill(3)
	await wait(0.3)
	await wait_done(6.0)
	await wait(1.8)
	clip_end()
