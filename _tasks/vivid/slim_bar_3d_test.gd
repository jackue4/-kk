extends SceneTree
## 头顶 3D 细条样张（2026-12-17，scripts/vivid/slim_bar_3d.gd）：几根不同比例 / 颜色的条，远近各一排，截一张。
##   python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/vivid/slim_bar_3d_test.gd -- --tag=d
## 出 _shots/preview/sb3d_<tag>.jpg，日志 [sb3d]。

const SlimBar3D := preload("res://scripts/vivid/slim_bar_3d.gd")

var _tag := "d"


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.trim_prefix("--tag=")
	var root3 := Node3D.new()
	root.add_child(root3)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8fb8e8")
	root3.add_child(env)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("d8dce6")
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground.material_override = gm
	root3.add_child(ground)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 2.4, 6.0)
	cam.basis = Basis.looking_at(Vector3(0, 1.8, 0) - cam.position)
	root3.add_child(cam)
	var specs := [[1.0, Color("39c27a"), Color("9be36b")], [0.62, Color("39c27a"), Color("9be36b")], [0.25, Color("e8323c"), Color("ff8f2e")],
		[0.8, Color(0.35, 0.72, 1.0), Color(0.6, 0.92, 1.0)], [0.05, Color(1.0, 0.82, 0.35), Color(0, 0, 0, 0)]]
	for i in specs.size():
		var sp: Array = specs[i]
		for z: float in [0.0, -14.0]:
			var b := SlimBar3D.make(1.1, 0.085, sp[1], sp[2])
			b.position = Vector3(-2.4 + float(i) * 1.2, 2.3 - float(i % 2) * 0.35, z)
			root3.add_child(b)
			SlimBar3D.set_k(b, float(sp[0]))
	# 一块挡在前面的墙：条不做深度测试，应当压在墙前面
	var wall := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.4, 0.6, 0.1)
	wall.mesh = bm
	wall.position = Vector3(1.2, 2.2, 1.0)
	root3.add_child(wall)
	_run.call_deferred()


func _run() -> void:
	for i in 12:
		await process_frame
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	var out := ProjectSettings.globalize_path("res://_shots/preview/sb3d_%s.jpg" % _tag)
	img.save_jpg(out, 0.9)
	print("[sb3d] 截图 ", out, " 渲染器 ", RenderingServer.get_current_rendering_method())
	quit(0)
