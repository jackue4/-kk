extends SceneTree
## 登场天象（se_gate.gd）的小样，不进游戏：真的天空材质 + 一块海面 + 一截桥面，按时间连拍。跑法同 lab.gd：
##   python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/se_gate [--rendering-method gl_compatibility] -s res://_tasks/sf_boss/lab_gate.gd -- [--tag=a_] [--lite] [--at=1.0,2.0,…] [--cam=auto|far|wide]
## 输出 _shots/preview/gate_<tag>*.jpg

const Fx := preload("res://scripts/sf_boss/se_fx.gd")
const Vf := preload("res://scripts/vfx.gd")
const Gate := preload("res://scripts/sf_boss/se_gate.gd")
const SH_SKY := preload("res://shaders/city/city_sky.gdshader")

var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _box(w: Node3D, at: Vector3, sz: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	mi.material_override = m
	mi.position = at
	w.add_child(mi)


func _run() -> void:
	var av := OS.get_cmdline_user_args()
	var tag := ""
	var cm := "auto"
	var times: Array = [0.1, 1.2, 2.0, 2.9, 3.4, 3.75, 4.3, 4.7, 5.2, 5.6, 6.5, 6.8, 7.6, 8.2, 8.5, 8.9, 9.3, 9.7, 10.2, 10.8, 11.4, 12.4]
	for a: String in av:
		if a.begins_with("--tag="):
			tag = a.substr(6)
		elif a.begins_with("--cam="):
			cm = a.substr(6)
		elif a.begins_with("--at="):
			times = []
			for x: String in a.substr(5).split(","):
				times.append(float(x))
	var lite := av.has("--lite")
	root.get_window().size = Vector2i(1280, 720)
	var w := Node3D.new()
	root.add_child(w)
	var sm := ShaderMaterial.new()
	sm.shader = SH_SKY
	var nt := NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.0065
	fn.fractal_octaves = 5
	fn.seed = 77
	nt.noise = fn
	sm.set_shader_parameter("cloud_noise", nt)
	sm.set_shader_parameter("cloud_cover", 0.40)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sm
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.7)
	var we := WorldEnvironment.new()
	we.environment = env
	w.add_child(we)
	var sun := DirectionalLight3D.new()
	var sd := Vector3(-0.72, 0.62, 0.32).normalized()
	sun.transform = Transform3D(Basis.looking_at(-sd, Vector3.UP), Vector3.ZERO)
	w.add_child(sun)
	_box(w, Vector3(0.0, -1.0, 0.0), Vector3(9000.0, 2.0, 9000.0), Color(0.10, 0.36, 0.66))
	_box(w, Vector3(0.0, 70.0, 0.0), Vector3(900.0, 2.0, 27.0), Color(0.35, 0.36, 0.42))
	for i in 40:
		_box(w, Vector3(-300.0 + 15.0 * float(i), 71.8, -13.0), Vector3(0.5, 1.6, 0.5), Color(0.8, 0.2, 0.12))
	_box(w, Vector3(260.0, 110.0, -13.0), Vector3(8.0, 220.0, 8.0), Color(0.8, 0.2, 0.12))
	cam = Camera3D.new()
	cam.far = 7000.0
	w.add_child(cam)
	cam.current = true
	Fx.setup(w, lite)
	Vf.root = w
	await process_frame
	await process_frame
	await nt.changed if nt.get_image() == null else process_frame
	var hub := Vector3(0.0, 71.0 + 58.0, -105.0)
	var g: Node3D = Gate.new()
	w.add_child(g)
	cam.position = Vector3(30.0, 74.0, 10.0)
	g.call("setup", hub, Vector3.BACK, Vector3.RIGHT, 0.0, 71.0, sm, sd, lite)
	g.set("to_boss", func() -> Vector3: return Vector3(0.0, 85.0, -30.0))
	g.set("on_flip", func() -> void:
		var D: Script = load("res://scripts/sf_boss/se_director.gd")
		var to: Dictionary = (D.get_script_constant_map()["SKY"] as Array)[0]
		for k: String in to:
			var c: Color = to[k]
			sm.set_shader_parameter(k, Vector3(c.r, c.g, c.b)))
	var st := 0.0
	var i := 0
	while i < times.size():
		var c2 := cm
		if cm == "auto":
			c2 = "low" if st < 3.5 else ("front" if st < 8.5 else "wide")
		match c2:
			"low":
				cam.position = Vector3(30.0, 74.0, 10.0)
				cam.look_at(hub + Vector3.DOWN * 14.0)
				cam.fov = 70.0
			"front":
				cam.position = Vector3(10.0, 84.0, 14.0)
				cam.look_at(hub)
				cam.fov = 58.0
			"wide":
				cam.position = Vector3(6.0, 75.0, 22.0)
				cam.look_at(hub + Vector3.DOWN * 6.0)
				cam.fov = 92.0
			"far":
				cam.position = Vector3(6.0, 84.0, 60.0)
				cam.look_at(hub)
				cam.fov = 60.0
		await process_frame
		st += 1.0 / 60.0
		if is_instance_valid(g):
			g.call("tick", 1.0 / 60.0, st)
		if st >= float(times[i]):
			await RenderingServer.frame_post_draw
			var img := root.get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.save_jpg("res://_shots/preview/gate_%s%02d.jpg" % [tag, i], 0.92)
			i += 1
	quit()
