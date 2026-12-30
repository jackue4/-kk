extends SceneTree
## 触屏新图标的布局预览用底图：涩谷实机（手机布局），拍一张带旧按钮的、一张把触屏按钮藏掉的。
## 跑法：python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1701x900 --rendering-method gl_compatibility -s res://_tasks/vivid/touch_glyph_bg.gd -- <输出目录> --max-lv --cb-event=40 --touch

var _dir := ""
var _m: Node


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if not a.begins_with("--") and _dir == "":
			_dir = a
	_m = (load("res://scripts/city_boss/boss_test.tscn") as PackedScene).instantiate()
	root.add_child.call_deferred(_m)
	_run.call_deferred()


func _run() -> void:
	await process_frame
	current_scene = _m
	var touch: Node = null
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 80000:
		await create_timer(0.5).timeout
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		touch = _find(root)
		print("[tgbg] ", (Time.get_ticks_msec() - t0) / 1000, "s 关卡=", _m.get("level") if is_instance_valid(_m) else "没了", " 触屏层=", touch != null)
		if touch != null and touch.get("player") != null and is_instance_valid(_m) and _m.get("level") != null:
			await create_timer(24.0).timeout      # 等载入页收掉、预警条出来
			break
	print("[tgbg] touch=", touch, " t=", Time.get_ticks_msec() - t0)
	if touch == null:
		quit(1)
		return
	_shot("tg_old")
	await process_frame
	for v: CanvasItem in touch.get("_views"):
		v.modulate.a = 0.0
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	_shot("tg_bg")
	quit(0)


func _find(n: Node) -> Node:
	if n.get_script() != null and str((n.get_script() as Script).resource_path).ends_with("scripts/touch_controls.gd"):
		return n
	for c: Node in n.get_children():
		var r := _find(c)
		if r != null:
			return r
	return null


func _shot(n: String) -> void:
	var im := root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	print("[tgbg] ", n, " ", im.get_size(), " ", im.save_jpg(_dir.path_join(n + ".jpg"), 0.94))
