extends SceneTree
## SF-BOSS 特效小样（不进游戏）：照旧金山白天的底色搭一块地，把激光 / 黑球 / 眼睛按时间拍一排。
##   python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/se_lab -s res://_tasks/sf_boss/lab.gd -- --fx=ray,iris [--tag=a]
##   网页档再加 --rendering-method gl_compatibility（放在 -s 前面）
## 输出 _shots/preview/se_lab_<tag><效果>.jpg

const Nv := preload("res://scripts/nova_fx/nv.gd")
const Fx := preload("res://scripts/sf_boss/se_fx.gd")

var world: Node3D
var cam: Camera3D
var tag := ""
var dimq: MeshInstance3D


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, def := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="):
			return a.substr(name.length() + 3)
	return def


func _film(name: String, times: Array, cols := 3, cell_w := 800) -> void:
	var t0 := Nv.now
	var cell_h := int(float(cell_w) * 9.0 / 16.0)
	var rows := int(ceil(float(times.size()) / float(cols)))
	var sheet := Image.create(cell_w * cols, cell_h * rows, false, Image.FORMAT_RGB8)
	for i in times.size():
		while Nv.now < t0 + float(times[i]):
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(cell_w, cell_h, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(img, Rect2i(0, 0, cell_w, cell_h), Vector2i((i % cols) * cell_w, (i / cols) * cell_h))
	sheet.save_jpg("res://_shots/preview/se_lab_%s%s.jpg" % [tag, name], 0.9)
	print("[se_lab] ", name)


func _look(eye: Vector3, to: Vector3, fov := 60.0) -> void:
	cam.position = eye
	cam.look_at(to, Vector3.UP)
	cam.fov = fov


func _dim(k: float, near := 12.0, far := 60.0) -> void:
	dimq.visible = k > 0.0
	var m := dimq.material_override as ShaderMaterial
	m.set_shader_parameter("k", k)
	m.set_shader_parameter("near", near)
	m.set_shader_parameter("far", far)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	root.get_window().size = Vector2i(1280, 720)
	tag = _arg("tag")
	if tag != "":
		tag += "_"
	world = Node3D.new()
	root.add_child(world)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.45, 0.66, 0.90)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.95)
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	e.glow_hdr_threshold = 1.08
	e.glow_bloom = 0.0
	we.environment = e
	world.add_child(we)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400.0, 400.0)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(0.42, 0.43, 0.50)
	g.material_override = gm
	world.add_child(g)
	for i in 12:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.0, 2.2, 5.0)
		b.mesh = bm
		var m2 := StandardMaterial3D.new()
		m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m2.albedo_color = Color(0.75, 0.35, 0.25) if i % 2 == 0 else Color(0.8, 0.8, 0.75)
		b.material_override = m2
		b.position = Vector3(-30.0 + float(i) * 6.0, 1.1, -18.0 + float(i % 3) * 5.0)
		world.add_child(b)
	cam = Camera3D.new()
	cam.far = 4000.0
	world.add_child(cam)
	cam.make_current()
	var par := Node3D.new()
	world.add_child(par)
	var lite := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	Fx.setup(par, lite)
	dimq = Fx.dim(cam)
	for i in 10:
		await process_frame
	for f: String in _arg("fx", "ray,aim,iris").split(","):
		_dim(0.0)
		match f:
			"ray":
				# 侧面看：和参考图一样的构图
				_look(Vector3(0.0, 7.0, 22.0), Vector3(2.0, 6.0, 0.0), 58.0)
				_dim(0.85, 16.0, 40.0)
				var a := Vector3(-12.0, 6.5, 0.0)
				Fx.orb(func() -> Vector3: return a, 9.0, 1.0)
				await _film("charge", [0.2, 0.6, 0.95])
				while Nv.root.get_child_count() > 3 and false:
					await process_frame
				var t1 := Nv.now
				while Nv.now < t1 + 0.08:
					await process_frame
				Fx.ray(func() -> Vector3: return a, func() -> Vector3: return Vector3(60.0, 5.5, -6.0), 2.2, 1.4)
				await _film("ray", [0.05, 0.14, 0.35, 0.6, 0.9, 1.25])
			"aim":
				# 主角的视角：迎面打过来、烧在前面的地上
				_look(Vector3(2.0, 3.0, 26.0), Vector3(0.0, 7.0, 0.0), 66.0)
				_dim(0.8, 14.0, 50.0)
				var src := Vector3(-6.0, 22.0, -55.0)
				var t0 := Nv.now
				var hit := func() -> Vector3: return Vector3(-14.0 + (Nv.now - t0) * 16.0, 0.0, 12.0)
				Fx.ray(func() -> Vector3: return src, hit, 1.8, 1.8)
				var sear := func() -> void:
					while Nv.now < t0 + 1.7:
						Fx.sear(hit.call(), (src - (hit.call() as Vector3)).normalized(), 1.8)
						await create_timer(0.04).timeout
				sear.call()
				await _film("aim", [0.06, 0.4, 0.8, 1.2, 1.5, 1.75])
			"iris":
				_look(Vector3(0.0, 6.0, 30.0), Vector3(0.0, 9.0, 0.0), 60.0)
				var ir := Fx.iris(Vector3(0.0, 12.0, -10.0), 12.0)
				ir.set_meta("look", cam.position)
				Fx.mark(Vector3(-9.0, 0.05, 8.0), 6.0, 2.0)
				Fx.tele(Vector3(9.0, 0.05, 8.0), 5.0, 2.0)
				var hm := Fx.halo_mat()
				var hq := MeshInstance3D.new()
				hq.mesh = Nv.quad2()
				hq.material_override = hm
				hq.scale = Vector3.ONE * 46.0
				hq.position = Vector3(0.0, 14.0, -40.0)
				world.add_child(hq)
				var t2 := Nv.now
				var tk := func() -> void:
					while Nv.now < t2 + 2.2:
						var u := clampf((Nv.now - t2) / 2.0, 0.0, 1.0)
						ir.set_meta("open", smoothstep(0.1, 0.5, u))
						ir.set_meta("rage", smoothstep(0.6, 1.0, u))
						hm.set_shader_parameter("t", Nv.now)
						hm.set_shader_parameter("open", u)
						hm.set_shader_parameter("rage", u)
						await process_frame
				tk.call()
				await _film("iris", [0.3, 0.8, 1.3, 1.9])
				ir.queue_free()
				hq.queue_free()
			"splash":
				_look(Vector3(0.0, 20.0, 60.0), Vector3(0.0, 8.0, 0.0), 60.0)
				Fx.splash(Vector3.ZERO, 7.0)
				await _film("splash", [0.2, 0.6, 1.2])
		var t9 := Nv.now
		while Nv.now < t9 + 1.2:
			await process_frame
	quit()
