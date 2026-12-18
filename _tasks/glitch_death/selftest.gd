extends RefCounted
## 死亡「彩色闪烁 + 电子分解」自检（2026-12-15）：`-- --duel-shot --spark --glitch-death`（main.gd 的 _run_spark_demo 用 load 挂的），打印 [gdeath]。
## 野怪那条（本体交出去）在 pve_hit_selftest.gd 里看；这里看「拍替身」那条（Vfx.shatter → Vfx.glitch_death → GlitchDeath.snapshot）：
##   1 空战陪练木人被打死：替身放了、本体藏了，拍 3 张
##   2 主角在地上陨落（player.die_now）：替身放了、本体藏了，拍 2 张；revive 后本体显回来
## 截图 _shots/preview/gdeath_*.jpg。故意不写 class_name。

const GlitchDeath := preload("res://scripts/glitch_death.gd")


static func _shot(main: Node, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await main._shot("gdeath_" + tag)


static func run(main: Node) -> void:
	var player: Player = main.player
	var cam: CameraRig = main.cam
	cam.lock_turn = true
	var fails: Array = []
	for e: Variant in [main.foe, main.rival, main.sandbag, main.duelist]:
		if is_instance_valid(e):
			if e.get("ai_enabled") != null:
				e.set("ai_enabled", false)
			if e.has_method("demo_reset") and e != main.duelist:
				e.call("demo_reset", Vector3(120.0, 0.0, 120.0))
			elif e == main.duelist:
				(e as Node3D).global_position = Vector3(-120.0, 0.0, 120.0)
	print("[gdeath] 渲染器 %s  lite=%s" % [RenderingServer.get_current_rendering_method(), Vfx.lite])
	main._home()
	await main._wait(0.3)
	var home: Vector3 = player.global_position
	home.y = 0.0
	player.face_now(0.0)

	# ---- 1 空战木人 ----
	var bag: Node3D = main.sandbag
	bag.call("demo_reset", home + Vector3(-1.5, 1.2, -6.0))
	cam.snap(0.0, CameraRig.PITCH_DEFAULT, 7.5)
	await main._wait(0.8)
	var n0: int = GlitchDeath.played
	var vis: Node3D = bag.get("visual")
	bag.call("_die", bag.call("center"))
	if GlitchDeath.played != n0 + 1:
		fails.append("木人死了没放电子分解")
	if vis.visible:
		fails.append("木人本体没藏")
	await main._wait(0.06)
	await _shot(main, "1_foe_flash")
	await main._wait(0.22)
	await _shot(main, "1_foe_eat")
	await main._wait(0.22)
	await _shot(main, "1_foe_cubes")
	await main._wait(1.2)
	if GlitchDeath.live != 0:
		fails.append("放完没收干净，还剩 %d 个" % GlitchDeath.live)
	bag.call("demo_reset", Vector3(120.0, 0.0, 120.0))

	# ---- 2 主角地面陨落 ----
	cam.snap(PI * 0.75, CameraRig.PITCH_DEFAULT, 6.0)
	await main._wait(0.4)
	n0 = GlitchDeath.played
	player.die_now()
	if GlitchDeath.played != n0 + 1:
		fails.append("主角陨落没放电子分解")
	if player.visual.visible:
		fails.append("主角本体没藏")
	await main._wait(0.04)
	await _shot(main, "2_me_flash")
	await main._wait(0.1)
	if player.visual.visible:
		fails.append("主角陨落 0.14 秒后本体又显出来了（谁在每帧写 visual.visible？）")
	await _shot(main, "2_me_eat")
	await main._wait(0.12)
	await _shot(main, "2_me_cubes")
	await main._wait(0.8)
	player.revive()
	if not player.visual.visible:
		fails.append("复活后主角没显回来")
	await main._wait(0.3)
	print("[gdeath] 一共放了 %d 次；%s" % [GlitchDeath.played, "PASS" if fails.is_empty() else "FAIL " + str(fails)])
	print("[gdeath] 完")
