extends RefCounted
## 打野怪的受击反馈 / 伤害飘字 / 死亡收尾自检（2026-11-30）：`-- --duel-shot --spark --pve-hit [--touch]`（main.gd 的 _run_spark_demo 调 run），打印 [pvehit]。
## 在试剑台里直接摆大世界的怪（raid_mob.gd），用 air_hit 直接喂伤害（不走主角出招，画面和档位可控）：
##   1 普通连打 6 下 → 截图（小字 + 受击变红）
##   2 重击 / 高伤 / 大招（mark_ult）各一下 → 各拍入场和飘走
##   3 打死一只（最后一下高伤）→ 拍白闪、压暗、塌掉，量「从死到尸身没了」多少秒（以前最长 2.75 秒）
##   4 一群怪同时挨大招（手机档同帧限量 / 飘字上限）量最长帧
## 截图 _shots/preview/pvehit_*.jpg。故意不写 class_name：用 load 引用。

const Mob := preload("res://scripts/raid_mob.gd")
const RaidData := preload("res://scripts/raid_data.gd")
const DmgPop := preload("res://scripts/dmg_pop.gd")


static func _shot(main: Node, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await main._shot("pvehit_" + tag)


static func _spawn(main: Node, idx: int, pos: Vector3, hp: float) -> Node3D:
	var m := Mob.new()
	m.player = main.player
	m.def = RaidData.MOBS[idx]
	m.region = 0
	m.lv = 1
	m.elite = false
	m.hp_max = hp
	m.hp = hp
	m.atk = 0.0
	m.xp_k = 0.0
	m.floor_fn = func(_x: float, _z: float) -> float: return 0.0
	m.position = pos
	main.add_child(m)
	m.set("_facing", PI)
	m.rotation.y = PI
	return m


static func _hit(m: Node3D, player: Node3D, dmg: float, heavy := false) -> void:
	if is_instance_valid(m) and int(m.get("state")) != 8:
		m.call("air_hit", player, {"dmg": dmg, "dir": Vector3(0.0, 0.0, -1.0), "heavy": heavy, "kb": 0.0, "stun": 0.3})


static func _hold(m: Variant) -> void:
	# 定住（不追不扑），受击闪光 / 形变照常
	if is_instance_valid(m):
		m.set("_cd", 99.0)
		m.set("_slam_cd", 99.0)
		m.set("_spd", 0.0)      # 2026-12-16 没轮到出手的怪会自己绕开、拉开间距：这里要它们原地挤着


static func run(main: Node) -> void:
	var player: Player = main.player
	var cam: CameraRig = main.cam
	cam.lock_turn = true
	for e: Variant in [main.foe, main.rival, main.sandbag, main.duelist]:
		if is_instance_valid(e):
			if e.get("ai_enabled") != null:
				e.set("ai_enabled", false)
			if e.has_method("demo_reset") and e != main.duelist:
				e.call("demo_reset", Vector3(120.0, 0.0, 120.0))
			elif e == main.duelist:
				(e as Node3D).global_position = Vector3(-120.0, 0.0, 120.0)
	print("[pvehit] 渲染器 %s  lite=%s" % [RenderingServer.get_current_rendering_method(), Vfx.lite])
	main._home()
	await main._wait(0.3)
	var home: Vector3 = player.global_position
	home.y = 0.0
	player.face_now(0.0)
	var fails: Array = []

	# ---- 1 普通连打 ----
	var m := _spawn(main, 0, home + Vector3(-3.2, 0.0, -6.0), 1.0e6)
	await main._wait(0.4)
	_hold(m)
	cam.snap(0.0, CameraRig.PITCH_DEFAULT, 7.5)
	await main._wait(0.5)
	DmgPop.tier_count = [0, 0, 0, 0, 0]
	for i in 6:
		_hit(m, player, 100.0 + randf() * 30.0)
		_hold(m)
		await main._wait(0.11)
		if i == 2:
			await _shot(main, "1_normal_flash")
	await main._wait(0.05)
	await _shot(main, "1_normal")
	print("[pvehit] 1 普通 6 下：档位计数 ", DmgPop.tier_count)
	if int(DmgPop.tier_count[1]) < 6:
		fails.append("普通连打没全是 0 档")
	await main._wait(1.0)

	# ---- 2 重击 / 高伤 / 大招 ----
	DmgPop.tier_count = [0, 0, 0, 0, 0]
	_hit(m, player, 180.0, true)
	await main._wait(0.08)
	await _shot(main, "2_heavy_in")
	await main._wait(0.9)
	_hit(m, player, 520.0, false)
	await main._wait(0.06)
	await _shot(main, "2_big_in")
	await main._wait(0.35)
	await _shot(main, "2_big_hold")
	await main._wait(0.9)
	DmgPop.mark_ult(1.0)
	_hit(m, player, 28600.0, true)
	await main._wait(0.07)
	await _shot(main, "2_ult_slam")
	await main._wait(0.3)
	await _shot(main, "2_ult_hold")
	await main._wait(0.75)
	await _shot(main, "2_ult_float")
	print("[pvehit] 2 重击 / 高伤 / 大招：档位计数 ", DmgPop.tier_count)
	if int(DmgPop.tier_count[2]) < 1 or int(DmgPop.tier_count[3]) < 1 or int(DmgPop.tier_count[4]) < 1:
		fails.append("重击 / 高伤 / 大招档位不对")
	await main._wait(1.0)
	if is_instance_valid(m):
		m.queue_free()
	cam.lock = null

	# ---- 3 打死 ----
	var m2 := _spawn(main, 10, home + Vector3(-3.4, 0.0, -7.0), 600.0)
	await main._wait(0.4)
	_hold(m2)
	await main._wait(0.4)
	var clips: Dictionary = m2.get("_clips")
	var anim: AnimationPlayer = m2.get("_anim")
	var old_t := -1.0
	if anim != null and clips.has("death"):
		old_t = minf(anim.get_animation(str(clips["death"])).length, 2.0) + 0.4 + 0.35
	for i in 3:
		_hit(m2, player, 110.0)
		_hold(m2)
		await main._wait(0.15)
	var body: Node3D = m2.get("_body")
	var t0 := Time.get_ticks_msec()
	_hit(m2, player, 400.0)
	await main._wait(0.05)
	await _shot(main, "3_kill_flash")
	await main._wait(0.15)
	await _shot(main, "3_kill_grey")
	await main._wait(0.25)
	await _shot(main, "3_kill_sink")
	var gone := -1.0
	while Time.get_ticks_msec() - t0 < 4000:
		if not is_instance_valid(body):
			gone = float(Time.get_ticks_msec() - t0) * 0.001
			break
		await main.get_tree().process_frame
	print("[pvehit] 3 击杀：尸身 %.2f 秒后消失（改之前按死亡动画算 %.2f 秒；含三张截图的等待）" % [gone, old_t])
	# 再打死一只，不截图（截图那几帧很长），量干净的尸身时长
	var m3 := _spawn(main, 10, home + Vector3(-3.4, 0.0, -7.0), 100.0)
	await main._wait(0.5)
	_hold(m3)
	var body3: Node3D = m3.get("_body")
	var t3 := Time.get_ticks_msec()
	_hit(m3, player, 400.0)
	var gone3 := -1.0
	var fr := 0
	var ts := ""
	var gt := 0.0
	while Time.get_ticks_msec() - t3 < 4000:
		if not is_instance_valid(body3):
			gone3 = float(Time.get_ticks_msec() - t3) * 0.001
			break
		await main.get_tree().process_frame
		gt += main.get_process_delta_time()
		fr += 1
		if fr % 6 == 0:
			ts += "%.2f/%.0fms " % [Engine.time_scale, main.get_process_delta_time() * 1000.0]
	print("[pvehit] 3b 击杀（不截图）：尸身 %.2f 秒后消失 = 游戏时间 %.2f 秒（击杀慢动作把真实时间拉长；%d 帧；time_scale/帧长 %s）" % [gone3, gt, fr, ts])
	if gone3 < 0.0 or gt > 0.9:
		fails.append("尸身停留游戏时间 %.2f 秒" % gt)
	await main._wait(0.6)

	# ---- 4 一群一起挨大招 ----
	var group: Array = []
	for k in 8:
		group.append(_spawn(main, [0, 5, 7, 10][k % 4], home + Vector3(-6.0 + 1.7 * float(k), 0.0, -9.0 - float(k % 2) * 2.0), 2000.0))
	await main._wait(0.8)
	for g: Variant in group:
		_hold(g as Node3D)
	var worst := 0.0
	DmgPop.mark_ult(2.0)
	var last := Time.get_ticks_usec()
	for w in 4:
		for g: Variant in group:
			if is_instance_valid(g):
				_hit(g as Node3D, player, 600.0 + 200.0 * float(w))
		for f in 8:
			await main.get_tree().process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, float(now - last) * 0.001)
			last = now
		if w == 1:
			await _shot(main, "4_group")
			last = Time.get_ticks_usec()
	await main._wait(0.3)
	await _shot(main, "4_group_dead")
	print("[pvehit] 4 八只一起挨大招打死：最长帧 %.1f ms，飘字在场 %d" % [worst, (DmgPop.inst.get("_live") as Array).size() if DmgPop.inst != null else -1])
	await main._wait(1.5)
	for g: Variant in group:
		if is_instance_valid(g):
			(g as Node).queue_free()
	# ---- 5 真出拳打进一群（PvE 横扫：挤在一起的怪一起挨）----
	await main._wait(0.5)
	var air: Variant = player.air
	var pack: Array = []
	for k in 5:
		var off := Vector3([0.0, -1.5, 1.5, -0.8, 0.8][k], 0.0, [0.0, -0.6, -0.6, -1.9, -1.9][k])
		pack.append(_spawn(main, [0, 5, 0, 5, 0][k], home + Vector3(0.0, 0.0, -9.0) + off, 5000.0))
		_hold(pack[k])      # 一出来就定住：不然它们一只只迎上来，队形就散了
	await main._wait(0.6)
	for g: Variant in pack:
		_hold(g)
	player.set_realm(2, false)
	for k in 4:
		if player.st == Player.St.AIR:
			break
		player.take_air()
		await main._wait(0.9)
	player.global_position = home + Vector3(0.0, 0.4, -4.0)
	player.face_now(0.0)
	var m0: Node3D = pack[0]
	air.target = m0
	air._engage = 99.0
	cam.lock = m0
	cam.snap(0.5, CameraRig.PITCH_DEFAULT, 9.0)
	await main._wait(0.4)
	var c0: int = int(air.stat_cleave)
	for i in 5:
		for g: Variant in pack:
			_hold(g)
		air.press_attack()
		await main._wait(0.34)
		if i == 2:
			await _shot(main, "5_cleave")
	var hurt := 0
	for g: Variant in pack:
		if is_instance_valid(g) and float(g.get("hp")) < 5000.0:
			hurt += 1
	print("[pvehit] 5 空战出拳 5 下打进 5 只一群：挨打的 %d / 5 只，横扫额外命中 %d 次" % [hurt, int(air.stat_cleave) - c0])
	if hurt < 4:
		fails.append("横扫只打到 %d 只" % hurt)
	cam.lock = null
	for g: Variant in pack:
		if is_instance_valid(g):
			(g as Node).queue_free()
	print("[pvehit] 共出飘字 %d 个；%s" % [DmgPop.n_spawned, "PASS" if fails.is_empty() else "FAIL " + str(fails)])
	print("[pvehit] 完")
