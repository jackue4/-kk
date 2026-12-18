extends RefCounted
## 学院大厅自检（`-- --hub-shot [--touch] [--ac-hour=19]`）：定妆图 + 走一遍（落点按钮、公告 / 排行、实心、掉落、六座门的锁和穿门）。
## 图存 _shots/preview/hub_ac_*.jpg。`--ac-shot=spawn,g2` 只拍这几张；`--ac-gates` 把六座门真走一遍（进图再回来）。

static func _arg(k: String, d: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.substr(k.length() + 3)
	return d


static func run(hub: Node3D) -> void:
	var tree := hub.get_tree()
	var player: Player = hub.get("player")
	var cam: CameraRig = hub.get("cam")
	var main: Node = hub.get("main")
	var tag := ("m" if bool(hub.get("mobile")) else "d") + ("w" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "")
	var wait := func(sec: float) -> void:
		await tree.create_timer(sec, true, false, true).timeout
	var shot := func(nm: String) -> void:
		await RenderingServer.frame_post_draw
		var im := hub.get_viewport().get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/hub_ac_%s_%s.jpg" % [tag, nm]), 0.9)
	await wait.call(2.0)
	if OS.get_cmdline_user_args().has("--ac-zdump"):
		(load("res://scripts/academy/ac_zdump.gd") as GDScript).call("dump", hub)
		return
	var only := _arg("ac-shot", "")
	# 站位：[名字, 站哪 (x, z), 朝向 yaw, 俯仰]
	var views: Array = [["spawn", Vector2(0, 71), 0.0, -0.10], ["plaza", Vector2(0, 32), 0.0, -0.06], ["shop", Vector2(-50, 30), 0.95, -0.08],
			["rank", Vector2(48, 25), -1.1, -0.04], ["hall", Vector2(0, -98), 0.0, 0.10], ["back", Vector2(0, 50), PI, -0.1], ["farm", Vector2(60, 51), -0.85 + PI, -0.1],
			["stairs", Vector2(1.0, 53.0), PI, -0.5], ["stairs2", Vector2(1.0, -63.0), 0.0, -0.4],
			["arena", Vector2(-90, -20), PI * 0.5, -0.1], ["npc1", Vector2(-3.0, 61.0), 0.55, -0.05], ["npc2", Vector2(-38.6, 12.4), 1.15, -0.02],
			["npc3", Vector2(-1.6, -34.4), 0.15, -0.02], ["npc4", Vector2(38.4, 13.6), -1.2, -0.02], ["npc5", Vector2(-45.5, 24.2), 1.2, -0.02], ["board2", Vector2(32.0, 24.0), -1.05, 0.14]]
	for i in 6:
		var xf: Transform3D = (hub.get("_gate_xf") as Array)[i]
		var q := xf * Vector3(0, 0, 14.0)
		views.append(["g%d" % i, Vector2(q.x, q.z), float(((hub.get("campus") as Node).get("gates") as Array)[i]["yaw"]), -0.02])
	for v: Array in views:
		if only != "" and not only.split(",").has(str(v[0])):
			continue
		var xz: Vector2 = v[1]
		player.force_ground()
		player.global_position = Vector3(xz.x, float(hub.call("ground", xz.x, xz.y)) + 0.1, xz.y)
		player.velocity = Vector3.ZERO
		player.face_now(float(v[2]))
		cam.snap(float(v[2]), float(v[3]), CameraRig.ZOOM_DEFAULT)
		await wait.call(0.8)
		await shot.call(str(v[0]))
		print("[hub-ac] 图 %s 位置 %s 绘制 %d 图元 %dk" % [v[0], str(player.global_position.snapped(Vector3.ONE * 0.1)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)])
	if OS.get_cmdline_user_args().has("--ac-gates"):
		await _gates(hub, wait, shot)
		return
	if OS.get_cmdline_user_args().has("--ac-meteor"):
		# 夜里站着看天：30 秒下了几颗、截几张（配 --ac-hour=22；白天应是 0 颗）
		var mt: Node = hub.find_child("Meteors", true, false)
		player.global_position = Vector3(0, 2.6, 71.0)
		cam.snap(0.0, 0.25, CameraRig.ZOOM_DEFAULT)
		var seen := 0
		for k in 300:
			await wait.call(0.1)
			if int(mt.get("launched")) > seen:
				seen = int(mt.get("launched"))
				await wait.call(0.9)
				await shot.call("meteor%d" % seen)
		print("[hub-ac] 流星：30 秒 %d 颗，夜 %.2f" % [int(mt.get("launched")), float((hub.get("daynight") as Node).get("night"))])
		return
	if OS.get_cmdline_user_args().has("--ac-arena"):
		# 两座擂台：从石阶口走上台、站住，看排不排队
		for s: float in [-1.0, 1.0]:
			player.force_ground(true)
			player.global_position = Vector3(s * 92.0, 0.2, -28.0)
			cam.snap(-s * PI * 0.5, -0.1, 6.5)
			Input.action_press("move_forward")
			var tr := ""
			for k in 13:
				await wait.call(0.5)
				tr += "(%.0f,%.1f,%.0f) " % [player.global_position.x, player.global_position.y, player.global_position.z]
			Input.action_release("move_forward")
			await wait.call(2.0)
			var gs := ""
			for k in 20:
				gs += "%d:%.1f " % [90 + k * 4, float(hub.call("ground", s * (90.0 + k * 4.0), -28.0))]
			print("[hub-ac] 路 ", tr, " 地 ", gs)
			var du: Node = hub.get("duel")
			print("[hub-ac] 擂台 %d：人在 %s 阶段=%d 台=%d" % [int(s), str(player.global_position.snapped(Vector3.ONE * 0.1)), int(du.get("phase")), int(du.get("side"))])
			await shot.call("ring%d" % int(s))
			player.global_position = Vector3(0, 2.6, 71.0)
			await wait.call(4.0)
		return
	if only != "" and not only.split(",").has("use"):
		return
	await _use_spots(hub, wait, shot)
	if only != "":
		return
	# 出界：掉下去送回来
	player.global_position = Vector3(40.0, 5.0, 112.0)
	await wait.call(4.5)
	print("[hub-ac] 掉出岛外 4.5 秒后在 %s（应在校门内 (0, 2.4, 71) 附近）" % str(player.global_position.snapped(Vector3.ONE * 0.1)))
	# 一路从出生点往北走到主楼门口：台阶全走得上去
	player.force_ground(true)
	player.global_position = Vector3(9.0, 2.5, 70.0) * Vector3(0.8, 1, 1)
	cam.snap(0.0, -0.2, 6.5)
	Input.action_press("move_forward")
	var log := ""
	for k in 34:
		await wait.call(1.0)
		var pp := player.global_position
		log += "(%.0f,%.1f,%.0f) " % [pp.x, pp.y, pp.z]
	Input.action_release("move_forward")
	print("[hub-ac] 往北走 34 秒：", log)


## 四个落点：走到跟前出不出按钮、按下去开没开、开着时暂停没、关掉恢复没
static func _use_spots(hub: Node3D, wait: Callable, shot: Callable) -> void:
	var player: Player = hub.get("player")
	var tree := hub.get_tree()
	var spots: Dictionary = hub.get("_spots")
	for k: String in spots:
		var p: Vector2 = spots[k]
		player.force_ground()
		player.global_position = Vector3(p.x, float(hub.call("ground", p.x, p.y)) + 0.1, p.y)
		await wait.call(0.5)
		var btn: Button = hub.get("_use_btn")
		var seen := btn.visible
		var txt := btn.text
		hub.call("use")
		await wait.call(0.9)
		var opened := bool(hub.call("page_open")) or bool(hub.call("_abode_open"))
		var paused := tree.paused
		await shot.call("use_" + k)
		if bool(hub.call("page_open")):
			(hub.get("page") as Node).call("close")
		elif bool(hub.call("_abode_open")):
			var ab: Node = hub.call("_abode_node")
			if ab.has_method("_close"):
				ab.call("_close")
		await wait.call(0.5)
		print("[hub-ac] 落点 %s：按钮=%s「%s」 打开=%s 开着时暂停=%s 关掉后恢复=%s" % [k, seen, txt, opened, paused, not tree.paused])


## `--ac-gates[=city,nyc]`：六座门真的走进去、载好、再回来，看落在哪
static func _gates(hub: Node3D, wait: Callable, shot: Callable) -> void:
	var player: Player = hub.get("player")
	var cam: CameraRig = hub.get("cam")
	var main: Node = hub.get("main")
	var gates: Array = (hub.get("campus") as Node).get("gates")
	var only := _arg("ac-gate", "")
	for i in gates.size():
		var g: Dictionary = gates[i]
		var id := str(g["id"])
		if only != "" and not only.split(",").has(id):
			continue
		var xf: Transform3D = (hub.get("_gate_xf") as Array)[i]
		var q := xf * Vector3(0.6, 0, 9.0)
		player.force_ground()
		player.global_position = Vector3(q.x, float(hub.call("ground", q.x, q.z)) + 0.1, q.z)
		player.velocity = Vector3.ZERO
		player.face_now(float(g["yaw"]))
		cam.snap(float(g["yaw"]), -0.05, CameraRig.ZOOM_DEFAULT)
		await wait.call(1.2)
		var lock := str(hub.call("gate_lock", i))
		Input.action_press("move_forward")
		var t0 := Time.get_ticks_msec()
		while not bool(hub.get("gate_busy")) and Time.get_ticks_msec() - t0 < 5000:
			await wait.call(0.05)
			if lock != "" and Time.get_ticks_msec() - t0 > 3000:
				break
		Input.action_release("move_forward")
		if not bool(hub.get("gate_busy")):
			await shot.call("gate_%s_lock" % id)
			print("[hub-ac] 门 %s：没进去（锁=「%s」），人在 %s" % [id, lock, str(player.global_position.snapped(Vector3.ONE * 0.1))])
			continue
		await wait.call(0.4)
		await shot.call("gate_%s_a" % id)
		await wait.call(0.9)
		await shot.call("gate_%s_b" % id)
		var t1 := Time.get_ticks_msec()
		while (bool(hub.get("gate_busy")) or bool(main.get("_switching"))) and Time.get_ticks_msec() - t1 < 90000:
			await wait.call(0.1)
			if (hub.get("warp") as CanvasLayer).visible and main.get("level") != null and not bool(main.get("_switching")):
				break
		var lv: Variant = main.get("level")
		print("[hub-ac] 门 %s：%.1f 秒后 关卡=%s 大厅开着=%s 人在 %s 能动=%s" % [id, (Time.get_ticks_msec() - t0) / 1000.0, str((lv as Node).name) if lv != null else "无",
				hub.get("active"), str(player.global_position.snapped(Vector3.ONE * 0.1)), player.process_mode != Node.PROCESS_MODE_DISABLED])
		await wait.call(1.6)
		await shot.call("gate_%s_in" % id)
		# 回来
		if id == "test":
			main.call("_test_hall_back") if main.has_method("_test_hall_back") else main.call("_goto_hub")
		elif lv != null:
			if id == "brawl" and main.has_method("brawl_swap_out"):
				main.call("_return_to_hall")
			else:
				main.call("_return_to_hall")
		var t2 := Time.get_ticks_msec()
		await wait.call(1.0)
		while (not bool(hub.get("active")) or bool(main.get("_switching"))) and Time.get_ticks_msec() - t2 < 30000:
			await wait.call(0.1)
		await wait.call(0.8)
		var gate_p: Vector3 = xf.origin
		print("[hub-ac] 门 %s 回来：大厅开着=%s 人在 %s 离门 %.1f 米" % [id, hub.get("active"), str(player.global_position.snapped(Vector3.ONE * 0.1)),
				Vector2(player.global_position.x - gate_p.x, player.global_position.z - gate_p.z).length()])
		await shot.call("gate_%s_back" % id)
