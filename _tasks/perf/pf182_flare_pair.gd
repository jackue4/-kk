extends SceneTree
## 太阳光晕前后对图：同一份源码里旧画法（baseline）和新画法各画一张。-- --out=<目录绝对路径>

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var bg := ColorRect.new()
	bg.color = Color("4a78b0")
	bg.size = Vector2(960, 540)
	root.add_child(bg)
	var env := load("res://scripts/city/city_level_env.gd") as GDScript
	var cls := env.get_script_constant_map()["_Flare"] as GDScript
	for old: bool in [true, false]:
		var f := cls.new() as Control
		f.set("baseline", old)
		f.size = Vector2(960, 540)
		root.add_child(f)
		for spot: Array in [[Vector2(260, 150), 1.0, "a"], [Vector2(700, 90), 0.45, "b"]]:
			f.set("sun_px", spot[0])
			f.set("k", spot[1])
			if old:
				f.queue_redraw()
			else:
				f.call("place")
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var n := int(root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
			root.get_texture().get_image().save_png("%s/flare_%s_%s.png" % [out, "old" if old else "new", spot[2]])
			print("FLARE ", "旧" if old else "新", " ", spot[2], " 绘制 ", n)
		f.queue_free()
		await process_frame
	quit()
