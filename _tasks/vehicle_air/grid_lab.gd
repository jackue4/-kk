extends SceneTree
## VA-01 · 机身俯视 + 刻度（找座位用）：-s res://_tasks/vehicle_air/grid_lab.gd -- <id>
func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var id: String = OS.get_cmdline_user_args()[0]
	var w := Node3D.new()
	root.add_child(w)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.2, 0.25)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	we.environment = env
	w.add_child(we)
	var m: Node3D = (load("res://scripts/vehicle/vh_air.gd") as GDScript).call("model", id, 0, false)
	w.add_child(m)
	for x in range(-4, 5):
		for z in range(-6, 7):
			var d := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.04, 0.04, 0.04)
			d.mesh = sm
			var mm := StandardMaterial3D.new()
			mm.albedo_color = Color.RED if x == 0 or z == 0 else Color.YELLOW
			mm.no_depth_test = true
			mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			d.material_override = mm
			d.position = Vector3(x * 0.4, 2.0, z * 0.4)
			w.add_child(d)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 5.2
	cam.look_at_from_position(Vector3(0, 20, 0.001), Vector3.ZERO, Vector3.FORWARD)
	await _shot("grid_%s_top" % id)
	cam.look_at_from_position(Vector3(-20, 0.6, 0), Vector3(0, 0.6, 0))
	for c in w.get_children():
		if c is MeshInstance3D and c.mesh is BoxMesh:
			c.position.y = c.position.z * 0.0 + 0.0
	await _shot("grid_%s_side" % id)
	quit()


func _shot(nm: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_jpg("res://_shots/preview/%s.jpg" % nm, 0.9)
