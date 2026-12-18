extends SceneTree
## VA-01 飞行器 · 机身近景（量座位、朝向、大小）：
##   python -I _tasks/trailer/run_hidden.py . _shots/valab --resolution 1280x720 -s res://_tasks/vehicle_air/air_lab.gd -- <标签> [--id=jet]
## 每架拍 侧 / 顶 / 正后 / 斜后四张；旁边站一个 1.75 米的胶囊比大小；机身原点画一个红点，+z 画一根蓝棍（机头）。
func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var tag: String = args[0] if not args.is_empty() else "a"
	var only := ""
	for a: String in args:
		if a.begins_with("--id="):
			only = a.substr(5)
	var w := Node3D.new()
	root.add_child(w)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.78, 0.98)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.82, 0.95)
	env.ambient_light_energy = 0.9
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 0.7, 0)
	w.add_child(sun)
	var cam := Camera3D.new()
	w.add_child(cam)
	var Air: GDScript = load("res://scripts/vehicle/vh_air.gd")
	var ids: Array = Air.get("ORDER") if only == "" else [only]
	for id: String in ids:
		for c in w.get_children():
			if c.has_meta("lab"):
				c.queue_free()
		var m: Node3D = Air.call("model", id, 0, false)
		m.set_meta("lab", true)
		w.add_child(m)
		var box: Vector3 = (Air.call("of", id) as Dictionary)["box"]
		var man := MeshInstance3D.new()
		var cp := CapsuleMesh.new()
		cp.radius = 0.28
		cp.height = 1.75
		man.mesh = cp
		man.position = Vector3(box.x + 0.9, 0.875, 0.0)
		man.set_meta("lab", true)
		w.add_child(man)
		for q: Array in [[Vector3.ZERO, Color.RED, 0.06], [Vector3(0, 0, 1.0), Color.BLUE, 0.04], [Vector3(0, box.z, 0), Color.GREEN, 0.04]]:
			var dot := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = q[2]
			sm.height = float(q[2]) * 2.0
			dot.mesh = sm
			var mm := StandardMaterial3D.new()
			mm.albedo_color = q[1]
			mm.no_depth_test = true
			mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dot.material_override = mm
			dot.position = q[0]
			dot.set_meta("lab", true)
			w.add_child(dot)
		var r := maxf(box.x, box.y) * 2.2 + 1.5
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = r * 1.1
		cam.look_at_from_position(Vector3(-20, box.z * 0.5, 0), Vector3(0, box.z * 0.5, 0))
		await _shot("valab_%s_%s_side" % [tag, id])
		cam.look_at_from_position(Vector3(0, 20, 0.001), Vector3(0, 0, 0), Vector3.FORWARD)
		await _shot("valab_%s_%s_top" % [tag, id])
		cam.look_at_from_position(Vector3(0, box.z * 0.5, -20), Vector3(0, box.z * 0.5, 0))
		await _shot("valab_%s_%s_back" % [tag, id])
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.fov = 60
		cam.look_at_from_position(Vector3(r * 0.5, r * 0.55 + 1.0, -r * 1.1), Vector3(0, box.z * 0.5, 0))
		await _shot("valab_%s_%s_persp" % [tag, id])
	quit()


func _shot(nm: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("res://_shots/%s.png" % nm)
	print("[valab] ", nm)
