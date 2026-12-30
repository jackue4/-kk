extends Node
## 大厅右上角那排入口实景（正常开机流程，手机入口也在；--hub-shot 里没有手机。单机没有任务和计划，四颗；六颗齐的看 _tasks/metro/entry_test.gd）：查两两不重叠、都在屏幕里、图标真画出来了，截一张。
## python -I _tasks/trailer/run_hidden.py . _shots/dkl --resolution 1600x900 [--rendering-method gl_compatibility] res://_tasks/vivid/dock_live.tscn -- --max-lv [--touch] [--tag=名] [--level]
## 出 _shots/preview/dock_live_<tag>.jpg，末行 [dock] RESULT PASS / FAIL

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(100.0, true, false, true).timeout.connect(func() -> void:
		print("[dock] RESULT FAIL 超时")
		get_tree().quit(2))
	_run.call_deferred()


func _run() -> void:
	var tag := "a"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	var m := get_parent()
	while m.get("player") == null or m.get("hud") == null or bool(m.get("_switching")) or not ((m.get("hud") as Node).get("_bag_btn") as Button).visible:
		await get_tree().process_frame
	for i in 90:
		await get_tree().process_frame
	var hud: Node = m.get("hud")
	var ph := m.get_node_or_null("Phone")
	var boxes := {}
	for k: String in ["_season_btn", "_quest_btn", "_draw_btn", "_bag_btn", "_shop_btn"]:
		var b: Button = hud.get(k)
		if b.visible:
			boxes[k] = b.get_global_rect()
	if ph != null:
		boxes["phone"] = (ph.get("_btn") as Rect2)
	var bad := 0 if boxes.size() == 4 else 1
	var scr := get_viewport().get_visible_rect()
	var ks := boxes.keys()
	for i in ks.size():
		if not scr.encloses(boxes[ks[i]] as Rect2):
			bad += 1
			print("[dock] 出屏 ", ks[i], boxes[ks[i]])
		for j in range(i + 1, ks.size()):
			if (boxes[ks[i]] as Rect2).intersects(boxes[ks[j]] as Rect2):
				bad += 1
				print("[dock] 重叠 ", ks[i], " ", ks[j])
	# 开场 / 载入页还盖着时画面是黑的：等每颗格子里都真有图标（有亮有暗；全黑 = 还没揭开，全白 = 贴图丢了），最多等 40 秒
	var im: Image = null
	var blank: Array = []
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000:
		await get_tree().create_timer(0.5, true, false, true).timeout
		await RenderingServer.frame_post_draw
		im = get_viewport().get_texture().get_image()
		var k := float(im.get_width()) / scr.size.x
		blank = []
		for key: String in ks:
			var r := boxes[key] as Rect2
			var lit := 0
			for yy in 24:
				for xx in 24:
					var q := (r.position + r.size * Vector2(0.15 + 0.7 * xx / 23.0, 0.08 + 0.6 * yy / 23.0)) * k
					var c := im.get_pixelv(Vector2i(q).clamp(Vector2i.ZERO, im.get_size() - Vector2i.ONE))
					if c.get_luminance() > 0.8 and c.s < 0.12:
						lit += 1
			if lit < 15 or lit > 500:
				blank.append("%s(%d)" % [key, lit])
		if blank.is_empty():
			break
	if not blank.is_empty():
		bad += 1
		print("[dock] 没看到图标 ", blank)
	im.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/dock_live_%s.jpg" % tag), 0.93)
	print("[dock] 画布 ", scr.size, " 手机 ", boxes.get("phone"), " 商店 ", boxes["_shop_btn"])
	# --level：进图（关卡一挂上就查，不等加载完），那排收起来、手机钮回到角上的深色小钮
	if OS.get_cmdline_user_args().has("--level"):
		m.call("_enter_level", "city")
		while m.get("level") == null:
			await get_tree().process_frame
		await get_tree().create_timer(0.6, true, false, true).timeout
		var pb := ph.get("_btn") as Rect2
		var good := not (ph.get("_dock_r") as Rect2).has_area() and pb.size.x < 70.0 and not (hud.get("_bag_btn") as Button).visible
		print("[dock] 进图后手机钮 ", pb, " ", "OK" if good else "不对")
		bad += 0 if good else 1
	print("[dock] RESULT ", "PASS" if bad == 0 else "FAIL")
	get_tree().quit(0 if bad == 0 else 1)
