extends SceneTree
## VH-01 · 车的近景小样：python _tasks/trailer/run_hidden.py . _shots/vhlab --resolution 1280x720 [--rendering-method gl_compatibility] -s res://_tasks/vehicle/lab.gd -- <标签>
func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var tag: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "a"
	var w := Node3D.new()
	root.add_child(w)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.78, 0.98)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.95)
	env.ambient_light_energy = 0.75
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 0.7, 0)
	sun.shadow_enabled = true
	w.add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.44, 0.48)
	g.material_override = gm
	w.add_child(g)
	var cam := Camera3D.new()
	cam.fov = 60
	w.add_child(cam)
	var Car: GDScript = load("res://scripts/vehicle/vh_car.gd")
	var ids := ["meteor", "wolf", "cat", "wild"]
	for i in ids.size():
		var c: Node3D = Car.new()
		w.add_child(c)
		c.call("build", ids[i])
		c.position = Vector3(float(i) * 3.8 - 5.7, 0, 0)
		c.set("steer_vis", 0.4)
		c.call("pose", 0.016)
		c.call("put", &"brake", 1.0)
		c.call("put", &"head", 1.0)
		var man := MeshInstance3D.new()      # 1.75 米的人站旁边，比大小
		var cp := CapsuleMesh.new()
		cp.radius = 0.28
		cp.height = 1.75
		man.mesh = cp
		man.position = Vector3(float(i) * 3.8 - 3.8, 0.875, 0.8)
		w.add_child(man)
	cam.look_at_from_position(Vector3(0, 3.0, -9.5), Vector3(0, 0.6, 0))
	await _shot("vhlab_%s_back" % tag)
	cam.look_at_from_position(Vector3(5, 2.4, 9.0), Vector3(0, 0.6, 0))
	await _shot("vhlab_%s_front" % tag)
	for i in ids.size():
		var x := float(i) * 3.8 - 5.7
		cam.look_at_from_position(Vector3(x + 1.6, 1.9, -5.2), Vector3(x, 0.75, 0.4))
		await _shot("vhlab_%s_%s" % [tag, ids[i]])
	# 涂装
	for c in w.get_children():
		if c.has_method("set_skin"):
			c.queue_free()
	for i in ids.size():
		for k in 4:
			var c: Node3D = Car.new()
			w.add_child(c)
			c.call("build", ids[i], k)
			c.position = Vector3(float(i) * 3.2 - 4.8, 0, float(k) * 4.0 - 4.0)
			c.call("pose", 0.016)
	cam.look_at_from_position(Vector3(0, 9.5, 14.0), Vector3(0, 0, 1.8))
	await _shot("vhlab_%s_paint" % tag)
	quit()


func _shot(nm: String) -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.resize(960, 540)
	im.save_jpg("res://_shots/preview/%s.jpg" % nm, 0.9)
