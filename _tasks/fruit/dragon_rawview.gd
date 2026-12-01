extends SceneTree
## 正交三视图看 GLB 的朝向：--glb=res://... 输出 _shots/preview/glb_<视图>.jpg
var _n := 0
var _cam: Camera3D
var _views := [["sideY", Vector3(0, 1, 0), Vector3(0, 0, 1)], ["topZ", Vector3(0, 0, 1), Vector3(1, 0, 0)], ["frontX", Vector3(1, 0, 0), Vector3(0, 0, 1)]]
func _init() -> void:
	var path := "res://assets/fruit/shenlong.glb"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--glb="): path = a.substr(6)
	var w := Node3D.new()
	root.add_child(w)
	var inst: Node3D = (load(path) as PackedScene).instantiate()
	w.add_child(inst)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.27, 0.3)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	w.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 1000.0
	_cam.far = 5000.0
	w.add_child(_cam)
	_cam.current = true
	process_frame.connect(_tick)
func _tick() -> void:
	_n += 1
	var vi := (_n / 6)
	if vi >= _views.size():
		quit()
		return
	var v = _views[vi]
	var c := Vector3(-160, 0, -100)
	_cam.look_at_from_position(c + v[1] * 2000.0, c, v[2])
	if _n % 6 == 5:
		var img := root.get_viewport().get_texture().get_image()
		img.save_jpg("res://_shots/preview/dragonraw_" + str(v[0]) + ".jpg", 0.85)
