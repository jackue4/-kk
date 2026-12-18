extends SceneTree
## VA-01 飞行器 · 驾驶员摆位小样（量 va_tune 的 seat / 姿势）：
##   python -I _tasks/trailer/run_hidden.py . _shots/vapl --resolution 1280x720 -s res://_tasks/vehicle_air/pilot_lab.gd -- <标签> [--id=jet]
## 用真正的飞行器外形（va_craft.gd）+ 主角模型（VoxelHero），按 va_tune 摆好，侧 / 斜后 / 追尾三张；输出 _shots/preview/vapl_<标签>_<id>_*.jpg
const Craft := preload("res://scripts/vehicle/va_craft.gd")
const T := preload("res://scripts/vehicle/va_tune.gd")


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
	sun.shadow_enabled = true
	w.add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.47, 0.5)
	g.material_override = gm
	w.add_child(g)
	var cam := Camera3D.new()
	cam.fov = 50
	w.add_child(cam)
	var ids: Array = T.ORDER if only == "" else [only]
	for id: String in ids:
		var c: Node3D = Craft.new()
		w.add_child(c)
		var hero: Node3D = (load("res://scripts/voxel_hero.gd") as GDScript).new({}, true, false, 2, "")
		c.call("build", id, 0, true)
		c.call("seat_pilot", hero)
		c.position = Vector3(0, 1.6, 0)
		for i in 20:
			c.call("pose", 1.0 / 60.0, 18.0 if i > 10 else 0.0, 0.0, 0.0, 0.3, 0.0)
		var nk := 0.55 if args.has("--near") else 1.0
		var tz := 0.6
		cam.fov = 50.0 * nk
		cam.look_at_from_position(Vector3(-5.0, 2.4, tz), Vector3(0, 2.0, tz * 0.3))
		await _shot("vapl_%s_%s_side" % [tag, id])
		cam.look_at_from_position(Vector3(2.8, 3.8, -4.6), Vector3(0, 2.0, 0.2))
		await _shot("vapl_%s_%s_back" % [tag, id])
		cam.look_at_from_position(Vector3(0.0, 3.6, -7.5), Vector3(0, 2.2, 1.0))
		await _shot("vapl_%s_%s_chase" % [tag, id])
		cam.look_at_from_position(Vector3(3.5, 2.6, 4.5), Vector3(0, 2.0, 0.0))
		await _shot("vapl_%s_%s_front" % [tag, id])
		c.queue_free()
		await process_frame
	quit()


func _shot(nm: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.resize(640, 360)
	img.save_jpg("res://_shots/preview/%s.jpg" % nm, 0.85)
	print("[vapl] ", nm)
