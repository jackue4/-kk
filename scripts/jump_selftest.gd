extends RefCounted
## 空间跳跃的自检（2026-11-26，space_jump.gd，现在是默认过渡）。跑法：`-- --hub-shot --jump-test [--touch]`（要渲染：run_hidden），
## 打印 [jump] 各项，截图 `_shots/preview/jump_*.jpg`：黑洞张开 → 飞入 → 隧道（斜前方镜头）→ 载完转到身后 → 闪白 → 空间波动 → 到达。

static func run(hub: Node) -> void:
	var tree := hub.get_tree()
	var main: Node = hub.get("main")
	var player: Player = hub.get("player")
	var cam: CameraRig = hub.get("cam")
	var P: GDScript = load("res://scripts/hub_planets.gd")
	var R := func(i: int) -> float: return float((P.PLANETS[i] as Dictionary)["r"])     # 星球半径从表里读
	var ok_n := [0]
	var bad: Array[String] = []
	var check := func(name: String, ok: bool, info := "") -> void:
		print("[jump] %s %s %s" % ["OK " if ok else "BAD", name, info])
		if ok:
			ok_n[0] += 1
		else:
			bad.append(name)
	var shot := func(tag: String) -> void:
		await RenderingServer.frame_post_draw
		var img := hub.get_viewport().get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
		img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/jump_%s.jpg" % tag), 0.85)
	var wait := func(sec: float) -> void:
		await tree.create_timer(sec).timeout
	await wait.call(2.0)
	if bool(main.get("_warm")):
		# 带 --warm：先走一遍正式开机的载入预热（网页 / 手机版的开机流程），看主城里有没有残留的伤害飘字 / 特效
		var snap := func() -> Dictionary:
			var d := {}
			var stack: Array = [hub.get_tree().root]
			var depth := {hub.get_tree().root: 0}
			while not stack.is_empty():
				var nd: Node = stack.pop_back()
				d[nd] = true
				if int(depth[nd]) < 3:
					for c in nd.get_children():
						depth[c] = int(depth[nd]) + 1
						stack.append(c)
			return d
		var before: Dictionary = snap.call()
		await main.call("_boot_warm")
		var after: Dictionary = snap.call()
		var leftovers: Array = []
		for nd: Node in after.keys():
			if not before.has(nd) and is_instance_valid(nd):
				leftovers.append("%s(%s)<%s>" % [nd.name, nd.get_class(), nd.get_parent().name if nd.get_parent() != null else "-"])
		print("[jump] 开机预热后新多出来的节点（三层内）：", leftovers)
		var pop0: Node = hub.get_tree().root.get_node_or_null("DmgPop")
		var live0 := (pop0.get("_live") as Array).size() if pop0 != null and pop0.get("_live") != null else 0
		await shot.call("0a_hub_curtain_lifted")
		check.call("开机预热的黑幕撤掉那一刻没有伤害飘字", live0 == 0, "还在飘的 %d 个" % live0)
		await wait.call(1.5)
		await shot.call("0_hub_after_boot_warm")
		var pop: Node = hub.get_tree().root.get_node_or_null("DmgPop")
		var live := (pop.get("_live") as Array).size() if pop != null and pop.get("_live") != null else 0
		check.call("开机预热后主城没有残留的伤害飘字", live == 0, "还在飘的 %d 个" % live)
	var jump: Node = main.get_node_or_null("SpaceJump")
	check.call("实验节点挂在 main 下", jump != null)
	# 1 飞到木兰草原的加载区：正对星球（星球在头顶前方）
	player.set_realm(0, false)
	var mp: Vector3 = P.planet_pos(0)
	var start := mp + Vector3(0.0, -30.0, float(R.call(0)) + 235.0)   # 从主城这边（南面）飞过去，离表面约 240 米（加载区 260 米以内）
	var to := (mp - start).normalized()
	cam.snap(atan2(-to.x, -to.z), 0.35, CameraRig.ZOOM_DEFAULT)
	player.global_position = start
	player.velocity = Vector3.ZERO
	var t0 := Time.get_ticks_msec()
	for _i in 10:
		if String(jump.get("phase")) != "":
			break
		player.global_position = start
		await tree.physics_frame
	check.call("进加载区开黑洞", String(jump.get("phase")) == "open" and bool(main.get("_switching")))
	await wait.call(0.45)
	await shot.call("1_hole_opening")
	await wait.call(0.55)
	await shot.call("2_hole_open")
	var tw := 0.0
	var eng_shot := false
	while String(jump.get("phase")) == "open" and tw < 6.0:
		await tree.process_frame
		tw += tree.root.get_process_delta_time()
		if not eng_shot and float(jump.get("_engulf")) > 0.55:
			eng_shot = true
			await shot.call("2b_engulf")
	check.call("飞进黑洞进隧道", String(jump.get("phase")) == "tunnel", "%.1fs" % tw)
	await wait.call(0.08)
	await shot.call("2c_enter_burst")
	await wait.call(0.25)
	await shot.call("2d_enter_ripple")
	await wait.call(0.5)
	await shot.call("3_tunnel_front")
	await wait.call(0.8)
	await shot.call("4_tunnel_front_b")
	# 等载完、转镜头
	tw = 0.0
	while String(jump.get("phase")) == "tunnel" and tw < 120.0:
		await tree.process_frame
		tw += tree.root.get_process_delta_time()
	check.call("载完转到身后加速", String(jump.get("phase")) == "exit" and main.get("level") != null)
	await wait.call(0.35)
	await shot.call("5_exit_turning")
	await wait.call(0.5)
	await shot.call("6_exit_behind")
	while String(jump.get("phase")) == "exit" and tw < 130.0:
		await tree.process_frame
		tw += tree.root.get_process_delta_time()
	await shot.call("7_flash")
	await wait.call(0.25)
	await shot.call("8_ripple")
	await wait.call(0.5)
	await shot.call("9_ripple_b")
	tw = 0.0
	while bool(main.get("_switching")) and tw < 10.0:
		await wait.call(0.1)
		tw += 0.1
	await wait.call(0.8)
	await shot.call("10_arrived")
	var lv: Node = main.get("level")
	var gy := 0.0
	if lv != null and lv.has_method("spawn_point"):
		gy = (lv.call("spawn_point") as Vector3).y
	check.call("到了木兰草原高空", lv != null and String(main.get("_level_id")) == "mulan" and player.global_position.y > gy + 60.0,
			"y=%.1f 出生点 %.1f 全程 %.1fs" % [player.global_position.y, gy, (Time.get_ticks_msec() - t0) / 1000.0])
	check.call("镜头还给玩家、主角能动", cam.cine_k == 0.0 and player.process_mode == Node.PROCESS_MODE_INHERIT and String(jump.get("phase")) == "")
	# 回主城
	main.call("_return_to_hall")
	tw = 0.0
	while (bool(main.get("_switching")) or main.get("level") != null) and tw < 30.0:
		await wait.call(0.25)
		tw += 0.25
	check.call("回到主城", bool(hub.get("active")))
	# 化神去试剑台（同一套跳跃）
	player.set_realm(4, false)
	var tp: Vector3 = P.planet_pos(3)
	var s2 := tp + Vector3(0.0, -float(R.call(3)) - 240.0, 0.0)
	for _i in 10:
		if String(jump.get("phase")) != "":
			break
		player.global_position = s2
		await tree.physics_frame
	tw = 0.0
	while (bool(main.get("_switching")) or bool(hub.get("active"))) and tw < 30.0:
		await wait.call(0.25)
		tw += 0.25
	await wait.call(1.0)
	await shot.call("11_test_hall")
	check.call("跳进试剑台", not bool(hub.get("active")) and String(jump.get("phase")) == "" and player.process_mode == Node.PROCESS_MODE_INHERIT)
	main.call("_goto_hub")
	tw = 0.0
	while bool(main.get("_switching")) and tw < 20.0:
		await wait.call(0.25)
		tw += 0.25
	await wait.call(0.5)
	# 大乘开着遁光（人形化成光剑、隐掉）飞进去：隧道里要看得见角色
	player.set_realm(7, false)
	await wait.call(0.3)
	var mp2: Vector3 = P.planet_pos(3)      # 试剑台（不受「上一局没结束」的限制；前面进过木兰草原没走结算）
	var st2 := mp2 + Vector3(0.0, -float(R.call(3)) - 230.0, 0.0)
	player.global_position = st2
	if player.has_method("enter_air_combat"):
		player.call("enter_air_combat")
	player.call("_set_dun", true)
	player.call("_update_morph", 10.0)
	var vis_before := (player.get("visual") as Node3D).visible
	for _i in 10:
		if String(jump.get("phase")) != "":
			break
		player.global_position = st2
		await tree.physics_frame
	tw = 0.0
	while String(jump.get("phase")) == "open" and tw < 6.0:
		await tree.process_frame
		tw += tree.root.get_process_delta_time()
	await wait.call(0.3)
	await shot.call("12_dun_tunnel")
	check.call("遁光化剑时进隧道也看得见角色", not vis_before and (player.get("visual") as Node3D).visible and (String(jump.get("phase")) == "tunnel" or String(jump.get("phase")) == "exit"),
			"进之前人形可见=%s 隧道里=%s" % [str(vis_before), str((player.get("visual") as Node3D).visible)])
	print("[jump] 结果 %d 项通过，%d 项不过 %s" % [int(ok_n[0]), bad.size(), str(bad)])
