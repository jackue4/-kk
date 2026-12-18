extends SceneTree
## VH-01 · 对灯位 / 喷口位：四台车正后、正前、正侧的正交图，0.25 米一格。`-- --ids=twist,pioneer,duck,pump` 换四台（出 vhlamp_<第一台>.jpg）
func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.75, 0.80, 0.86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.9, 0.95)
	we.environment = env
	w.add_child(we)
	var Car: GDScript = load("res://scripts/vehicle/vh_car.gd")
	var Tune: GDScript = load("res://scripts/vehicle/vh_tune.gd")
	var ids: Array = ["meteor", "wolf", "cat", "wild"]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ids="):
			ids = Array(a.trim_prefix("--ids=").split(","))
	for v in 3:
		for i in ids.size():
			var c: Node3D = Car.new()
			w.add_child(c)
			c.call("build", ids[i])
			c.call("pose", 0.016)
			c.call("put", &"brake", 1.0)
			c.call("put", &"head", 1.0)
			var d: Dictionary = Tune.call("of", ids[i])
			for nm: String in ["exh", "seat"]:
				var s := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = float(d["exr"]) if nm == "exh" else 0.06
				sm.height = sm.radius * 2.0
				s.mesh = sm
				var m := StandardMaterial3D.new()
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				m.no_depth_test = true
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_color = Color(0, 1, 0.3, 0.45) if nm == "exh" else Color(1, 0, 1, 0.8)
				s.material_override = m
				s.position = d[nm]
				c.add_child(s)
			c.rotation.y = [0.0, PI, PI * 0.5][v]
			c.position = Vector3(5.1 - float(i) * 3.4, 2.4 - float(v) * 2.4, 0)
	for k in 60:
		for a in 2:
			var b := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.008, 8, 0.008) if a == 0 else Vector3(14, 0.008, 0.008)
			b.mesh = bm
			var m2 := StandardMaterial3D.new()
			m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m2.albedo_color = Color(0.45, 0.5, 0.6)
			b.material_override = m2
			b.position = Vector3(-7.4 + 0.25 * k, 1.2, 3) if a == 0 else Vector3(0, -2.4 + 0.25 * k, 3)
			w.add_child(b)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 7.6
	w.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.3, -12), Vector3(0, 1.3, 0))
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://_shots/preview/vhlamp%s.jpg" % ("" if str(ids[0]) == "meteor" else "_" + str(ids[0])), 0.92)
	quit()
