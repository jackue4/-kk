extends RefCounted
## PF-185 折腾测试，由 map_route.gd 的 `--mr-pf185soak=<分钟>` 在涩谷里调用：一边打怪放招，一边改窗口大小、最小化再还原、换画质档、开关垂直同步。
## 专门找单独渲染线程（--render-thread separate / 导出包）会不会崩、会不会画错。每轮开头在固定机位各存一张流畅、极高、低档的图，前后几轮应该长得一样。
## 只在本进程里临时换档，不写存档。

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1000, 1040), Vector2i(1920, 1061), Vector2i(800, 600), Vector2i(1920, 1061)]


static func run(route: Node, m: Node, lv: Node, tree: SceneTree) -> void:
	var mins := maxf(float(str(route.call("_arg_of", "--mr-pf185soak=")).get_slice("=", 1)), 1.0)
	var dir := "user://"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf185-dir="):
			dir = a.trim_prefix("--pf185-dir=")
	var R: GDScript = load("res://_tasks/perf/pf185_route.gd")
	var AB: GDScript = load("res://_tasks/perf/pf185_ab.gd")
	var q: GDScript = load("res://scripts/quality.gd")
	var id0 := str(q.call("current"))
	var pl: Node3D = m.get("player")
	var keep: Node = (load("res://_tasks/perf/pf184_fight.gd") as GDScript).get("Keep").new()
	keep.set("p", pl)
	tree.root.add_child(keep)
	var win := tree.root
	var size0 := win.size
	var t0 := Time.get_ticks_msec()
	var round := 0
	var acts := 0
	while float(Time.get_ticks_msec() - t0) < mins * 60000.0:
		round += 1
		for id: String in ["smooth", "ultra", "low", "smooth"]:
			AB.call("_pick", q, m, lv, id)
			await _still(m, lv, tree, dir.path_join("soak_%02d_%s.png" % [round, id]) if not (id == "smooth" and acts % 2 == 1) else "")
			acts += 1
		var rec: Node = R.get("Rec").new()
		tree.root.add_child(rec)
		rec.set("eye", func() -> Vector3: return tree.root.get_viewport().get_camera_3d().global_position)
		var done := [false]
		var fight := func() -> void:
			await R.call("_mobs", route, m, lv, tree, rec, 45.0)
			done[0] = true
		fight.call()
		var k := 0
		while not done[0]:
			await tree.create_timer(2.5).timeout
			match k % 6:
				0, 2:
					win.size = SIZES[(k / 2 + round) % SIZES.size()]
				1:
					AB.call("_pick", q, m, lv, ["ultra", "smooth", "high", "smooth"][(k / 6 + round) % 4])
				3:
					win.mode = Window.MODE_MINIMIZED
					await tree.create_timer(1.2).timeout
					win.mode = Window.MODE_WINDOWED
				4:
					DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if (k / 6 + round) % 2 == 0 else DisplayServer.VSYNC_DISABLED)
				5:
					AB.call("_pick", q, m, lv, "smooth")
			k += 1
			acts += 1
		rec.queue_free()
		win.size = size0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		await tree.create_timer(1.0).timeout
		route.call("_emit", "soak185", {"round": round, "acts": acts, "min": snappedf(float(Time.get_ticks_msec() - t0) / 60000.0, 0.1), "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				"orphan": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), "mem": roundi(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
				"vram": roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0), "win": [win.size.x, win.size.y]})
	AB.call("_pick", q, m, lv, id0)
	keep.queue_free()


## 固定机位看街口，藏掉界面，存一张
static func _still(m: Node, lv: Node, tree: SceneTree, path: String) -> void:
	var old: Camera3D = m.get("cam").get("cam")
	var eye := Camera3D.new()
	lv.add_child(eye)
	eye.fov = old.fov
	eye.far = old.far
	eye.near = old.near
	var hang: Array[Node] = []
	for n: String in ["CelInk", "BackBlur"]:
		if old.has_node(n):
			hang.append(old.get_node(n))
			hang.back().reparent(eye, false)
	eye.global_position = Vector3(121, 60, 145)
	eye.look_at(Vector3(-60, 10, 0))
	eye.make_current()
	for i in 40:
		await tree.process_frame
	if path != "":
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png(path)
	for n: Variant in hang:      # 刚换过画质档时，旧的描边节点可能已经删了
		if is_instance_valid(n):
			(n as Node).reparent(old, false)
	old.make_current()
	eye.queue_free()
