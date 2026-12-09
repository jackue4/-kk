extends SceneTree
## 漫画拟声字小样（2026-12-09）：一块地面 + 一个 1.8 米的柱子当人，离镜头 12 米处弹一个「BUMP!」，按几个时间点截图。
##   & Godot_v4.7.2-stable_win64.exe --path . --script _tasks/comic_sfx/shot.gd -- <输出目录> [--gl 由引擎参数 --rendering-driver opengl3 控制]

const ComicSfx := preload("res://scripts/comic_sfx.gd")


func _init() -> void:
	var out := "user://comic_sfx"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.6, 0.68)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	w.add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	g.mesh = pm
	w.add_child(g)
	var man := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 1.8, 0.5)
	man.mesh = bm
	man.position = Vector3(-1.2, 0.9, -12.0)
	w.add_child(man)
	var cam := Camera3D.new()
	cam.fov = 70.0
	w.add_child(cam)
	await process_frame
	cam.position = Vector3(0, 3.2, -6.0)
	cam.look_at(Vector3(0, 1.5, -14.0))
	Vfx.root = w
	for i in 3:
		await process_frame
	ComicSfx.pop(Vector3(0.0, 1.7, -14.0), "BUMP!", {"size": 1.06, "life": 0.85})
	var t0 := Time.get_ticks_msec()
	for at: float in [0.04, 0.09, 0.2, 0.45, 0.7]:
		while Time.get_ticks_msec() - t0 < int(at * 1000.0):
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png("%s/bump_%03d.png" % [out, int(at * 100.0)])
	quit()

