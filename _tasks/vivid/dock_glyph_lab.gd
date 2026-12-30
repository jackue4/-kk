extends SceneTree
## 主城入口图标小样：不进游戏，几秒出图。四行 = 平时（夜空 / 亮云）/ 锁着（压暗 + 小锁）/ 窄屏缩到 0.7 + 红点。
## python -I _tasks/trailer/run_hidden.py . _shots/dgl --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/vivid/dock_glyph_lab.gd -- [--tag=名]
## 出 _shots/preview/dock_glyph_<tag>.jpg

func _initialize() -> void:
	_run()


func _run() -> void:
	var tag := "a"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	var dg := load("res://scripts/vivid/dock_glyph.gd") as GDScript
	var bgs: Array[Color] = [Color("2a2560"), Color("f4f7ff"), Color("4a9cff"), Color("d9b8ee")]
	var order: Array = dg.get("ORDER")
	for row in 4:
		var bg := ColorRect.new()
		bg.color = bgs[row]
		bg.position = Vector2(0, 115 * row)
		bg.size = Vector2(860, 115)
		root.add_child(bg)
		for i in order.size():      # 第八颗 = 手机（游戏里由 ph_ctl 画）
			var b: Button = dg.call("tile", "meta_icon_" + str(order[i]), 84.0)
			if row == 3:
				b.custom_minimum_size *= 0.7
				b.size = b.custom_minimum_size
			b.position = Vector2(20 + (b.size.x + 8.0) * i, 6)
			if row == 2:
				b.modulate = Color(0.78, 0.8, 0.86, 0.82)      # 同 hud._layout_dock_apply
				b.draw.connect(func() -> void: dg.call("lock", b))
			elif row == 3 or i == 1 or i == 2:
				b.draw.connect(func() -> void: dg.call("dot", b, Rect2(Vector2.ZERO, b.size)))
			bg.add_child(b)
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var p := ProjectSettings.globalize_path("res://_shots/preview/dock_glyph_%s.jpg" % tag)
	print("[dock-glyph] ", root.get_texture().get_image().save_jpg(p, 0.95), " ", p)
	quit(0)
