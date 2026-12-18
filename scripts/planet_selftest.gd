extends RefCounted
## 主城星球的自检（2026-11-26，hub_planets.gd）：按高度换天空、各境界的遁程（高度上限）、境界不够的星进不去。
## 进星球本身走 main.enter_from_sky（盖场 + 关卡载入页，2026-12-17 起空间跳跃删了），涩谷入口自检 `--city-entry` 覆盖。
## 跑法：`-- --hub-shot --planet-test [--planet-sky] [--touch]`（要渲染：run_hidden），打印 [planet] 各项，截图 `_shots/preview/planet_*.jpg`。

static func run(hub: Node) -> void:
	var tree := hub.get_tree()
	var main: Node = hub.get("main")
	var player: Player = hub.get("player")
	var cam: CameraRig = hub.get("cam")
	var pl: Node = hub.get("planets")
	var P: GDScript = load("res://scripts/hub_planets.gd")
	var R := func(i: int) -> float: return float((P.PLANETS[i] as Dictionary)["r"])     # 星球半径从表里读（11-27 拉近时半径改过）
	var ok_n := [0]      # 闭包里按值捕获，计数放数组里
	var bad: Array[String] = []
	var check := func(name: String, ok: bool, info := "") -> void:
		print("[planet] %s %s %s" % ["OK " if ok else "BAD", name, info])
		if ok:
			ok_n[0] += 1
		else:
			bad.append(name)
	var shot := func(tag: String) -> void:
		await RenderingServer.frame_post_draw
		var img := hub.get_viewport().get_texture().get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
		img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/planet_%s.jpg" % tag), 0.85)
	var wait := func(sec: float) -> void:
		await tree.create_timer(sec).timeout
	var frames := func(n: int) -> void:
		for _i in n:
			await tree.physics_frame
	var hold := func(pos: Vector3, n: int) -> void:
		for _i in n:
			player.global_position = pos
			player.velocity = Vector3.ZERO
			await tree.physics_frame
	await wait.call(2.0)
	if OS.get_cmdline_user_args().has("--planet-sky"):
		# 只看天：先用正常跟随镜头站在出生点朝北（一进主城看到的画面，11-30 要求第一颗星一眼能看到），
		# 再站在广场上往四个方向抬头 + 正上方（2026-11-26 星球分散开以后核对）
		cam.cine_k = 0.0
		player.face_now(0.0)
		cam.snap(0.0, float(P.HUB_PITCH), CameraRig.ZOOM_DEFAULT)
		for _i in 30:
			player.global_position = Vector3(0.0, 0.1, 78.0)
			player.velocity = Vector3.ZERO
			await tree.process_frame
		await shot.call("sky_spawn_view")
		var eye := Vector3(0.0, 4.0, 20.0)
		var dirs := [["n", 0.0], ["e", 90.0], ["s", 180.0], ["w", 270.0]]
		for dv: Array in dirs:
			var az := deg_to_rad(float(dv[1]))
			var look := eye + Vector3(sin(az), 1.0, -cos(az))
			cam.cine_xf = Transform3D(Basis.looking_at(look - eye, Vector3.UP), eye)
			cam.cine_fov = 80.0
			cam.cine_k = 1.0
			for _i in 20:
				player.global_position = Vector3(0.0, 2.0, 30.0)
				await tree.process_frame
			await shot.call("sky_" + str(dv[0]))
		cam.cine_xf = Transform3D(Basis.looking_at(Vector3(0.0, 1.0, 0.02), Vector3.FORWARD), eye)
		cam.cine_fov = 100.0
		for _i in 20:
			await tree.process_frame
		await shot.call("sky_up")
		cam.cine_k = 0.0
		return
	check.call("星球节点", pl != null and pl.get_child_count() >= P.PLANETS.size())
	# 1 定妆：主城低处（粉紫天空）、半空（换天）、宇宙里看星球。主角跟着镜头放（天空按镜头高度混）
	var views := [["0_low_sky", Vector3(0.0, 6.0, 90.0), Vector3(-60.0, 300.0, -400.0), 75.0, Vector3(0.0, 2.0, 80.0)],
			["1_mid_sky", Vector3(40.0, 230.0, 60.0), Vector3(-200.0, 900.0, -600.0), 75.0, Vector3(40.0, 230.0, 66.0)],
			["2_space", Vector3(100.0, 500.0, 100.0), Vector3(0.0, 1800.0, -800.0), 75.0, Vector3(100.0, 500.0, 106.0)],
			["3_mulan_near", Vector3(-60.0, 120.0, -60.0), P.planet_pos(0), 65.0, Vector3(-60.0, 120.0, -54.0)],
			["4_sfgate_near", Vector3(197.0, 290.0, -71.0), P.planet_pos(P.index_of("sfgate")), 65.0, Vector3(197.0, 290.0, -65.0)]]      # 2026-12-10 旧金山（离球心 480 米：在跃迁圈外，别把人吸进去）
	for v: Array in views:
		cam.cine_xf = Transform3D(Basis.looking_at((v[2] as Vector3) - (v[1] as Vector3), Vector3.UP), v[1])
		cam.cine_fov = float(v[3])
		cam.cine_k = 1.0
		for _i in 30:
			player.global_position = v[4]
			player.velocity = Vector3.ZERO
			await tree.process_frame
		await shot.call(str(v[0]))
		print("[planet] %s 宇宙程度 %.2f" % [v[0], float(pl.call("space_k"))])
	cam.cine_k = 0.0
	await hold.call(Vector3(0.0, 2.0, 80.0), 30)
	check.call("主城低处是原来的天空", float(pl.call("space_k")) < 0.01, "%.2f" % float(pl.call("space_k")))
	# 2 遁程（11-30 起：统一高度上限 + 去不了的星外面一圈屏障）
	var ceil0: float = pl.call("cap")
	print("[planet] 主城高度上限 %.0f；屏障半径 %s" % [ceil0, str(range(P.PLANETS.size()).map(func(i: int) -> float: return P.lock_radius(i)))])
	check.call("高度上限够飞进宇宙", ceil0 >= float(P.SPACE_Y1) + 100.0)
	# 出生点到每颗星的跃迁圈都不太远、站在主城岛上不会误触
	var sp := Vector3(0.0, 2.0, 78.0)
	var far_ok := true
	var near_ok := true
	for i in P.PLANETS.size():
		var dj := sp.distance_to(P.planet_pos(i)) - float(R.call(i)) - float(P.JUMP_D)
		far_ok = far_ok and dj < 1000.0
		for q: Vector3 in [Vector3(0, 3, -180), Vector3(-180, 3, -180), Vector3(180, 3, -180), Vector3(0, 25, -58)]:
			near_ok = near_ok and q.distance_to(P.planet_pos(i)) - float(R.call(i)) > float(P.JUMP_D) + 20.0
	check.call("出生点飞到各星的跃迁圈都在 1000 米内", far_ok)
	check.call("站在主城岛上碰不到跃迁圈", near_ok)
	# 炼气飞进试剑台的屏障：被推回屏障外；化神就不挡（2026-12-10 沙海古墟摘掉了，换成试剑台）
	var li: int = P.index_of("test")
	for rr in [0, 4]:
		player.set_realm(rr, false)
		pl.set("_realm_seen", -99)
		var dp: Vector3 = P.planet_pos(li)
		var inside := dp + (sp - dp).normalized() * (float(P.lock_radius(li)) - 40.0)
		player.global_position = inside
		player.velocity = Vector3.ZERO
		await frames.call(4)
		var dd := player.global_position.distance_to(dp)
		if rr == 0:
			check.call("觉醒者被试剑台的屏障挡回去", dd >= float(P.lock_radius(li)) - 1.0, "离球心 %.0f / 屏障 %.0f" % [dd, float(P.lock_radius(li))])
		else:
			check.call("领域者不被试剑台挡", dd < float(P.lock_radius(li)) - 20.0, "离球心 %.0f" % dd)
	player.set_realm(0, false)
	pl.set("_realm_seen", -99)
	player.global_position = sp
	await frames.call(2)
	# 3 （2026-12-10 拿掉：原来查「炼气进不了沙海古墟」走的是 main.hard_level_lock 的门槛表；沙海摘掉了，试剑台只靠上面那圈屏障挡）
	print("[planet] 结果 %d 项通过，%d 项不过 %s" % [int(ok_n[0]), bad.size(), str(bad)])
