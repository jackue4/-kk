extends SceneTree
## PF-182：玩家昵称从距离场字换成位图字的对照图。左列距离场，右列位图，从近到远 6 / 14 / 28 米。
## 跑法：Godot --path . --rendering-method gl_compatibility -s res://_tasks/perf/pf182_name_shot.gd -- --web-tier --pf182-lite --out=<图片>

const VK := preload("res://scripts/vivid/vk.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("6f8fb5")
	world.add_child(env)
	var eye := Camera3D.new()
	eye.fov = 60.0
	world.add_child(eye)
	eye.make_current()
	var i := 0
	for z: float in [6.0, 14.0, 28.0]:
		for plain in 2:
			var l := Label3D.new()
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.font = VK.body()
			world.add_child(l)
			if plain == 1:
				VK.name_font(l, true)
			l.text = "摸鱼大队长" if i % 2 == 0 else "Echo丶星野"
			var h := tan(deg_to_rad(30.0)) * z
			l.position = Vector3((-0.7 if plain == 0 else 0.7) * h, (0.55 - 0.5 * float(i)) * h, -z)
		i += 1
	for f in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			root.get_texture().get_image().save_jpg(a.trim_prefix("--out="), 0.92)
	quit()
