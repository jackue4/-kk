extends SceneTree
## 涩谷 Boss 特效小样（不进游戏）：照 Boss 战的天色、镜头搭一块街面，一样样放、按时间拍一排。改特效先在这里看，几秒一轮。
##   python -I -X utf8 _tasks/trailer/run_hidden.py . _shots/cbfx -s res://_tasks/city_boss/fx_lab.gd -- --fx=ray,beam,rift [--tag=a] [--lite]
##   网页档再加 --rendering-method gl_compatibility（放在 -s 前面）
## 输出 _shots/preview/cbfx_<tag><效果>.jpg

const Nv := preload("res://scripts/nova_fx/nv.gd")
const Fx := preload("res://scripts/city_boss/cb_fx.gd")
const Rift := preload("res://scripts/city_boss/cb_rift.gd")

var world: Node3D
var cam: Camera3D
var tag := ""
var man_p := Vector3(0.0, 0.0, 30.0)


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, def := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--" + name + "="):
			return a.substr(name.length() + 3)
	return def


func _film(name: String, times: Array, cols := 3, cell_w := 800) -> void:
	if _arg("cell") != "":
		cell_w = int(_arg("cell"))
		cols = 2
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
	sheet.save_jpg("res://_shots/preview/cbfx_%s%s.jpg" % [tag, name], 0.9)
	print("[cbfx] ", name)


func _look(eye: Vector3, to: Vector3, fov := 70.0) -> void:
	cam.position = eye
	cam.look_at(to, Vector3.UP)
	cam.fov = fov


## Boss 战的跟随机位：主角身后 20 米、高 7 米，看 Boss 胸口
func _fight(h := 12.0) -> void:
	_look(man_p + Vector3(3.0, 7.0, 20.0), Vector3(0.0, h, 0.0))


func _box(size: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	b.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	b.material_override = m
	b.position = pos
	world.add_child(b)
	return b


func _until(t: float) -> void:
	while Nv.now < t:
		await process_frame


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
	e.background_color = Color(0.62, 0.46, 0.74) if _arg("sky") == "bright" else Color(0.30, 0.17, 0.42)
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	e.glow_hdr_threshold = 1.08
	e.glow_bloom = 0.0
	we.environment = e
	world.add_child(we)
	_box(Vector3(400.0, 0.2, 400.0), Vector3(0.0, -0.1, 0.0), Color(0.34, 0.32, 0.40))
	for i in 8:
		_box(Vector3(1.4, 0.05, 10.0), Vector3(-12.0 + float(i) * 3.0, 0.03, 42.0), Color(0.85, 0.85, 0.9))
	# 两边的楼（天裂前面 / 后面都有东西，看得出大小和遮挡）
	for i in 7:
		_box(Vector3(22.0, 40.0 + float((i * 37) % 50), 22.0), Vector3(-96.0 + float(i) * 32.0, 25.0, -90.0 - float(i % 2) * 14.0), Color(0.22, 0.22, 0.42))
	var boss := _box(Vector3(14.0, 34.0, 10.0), Vector3(0.0, 17.0, 0.0), Color(0.20, 0.07, 0.20))
	boss.set_meta("boss", true)
	var man := _box(Vector3(0.7, 1.8, 0.5), man_p + Vector3(0.0, 0.9, 0.0), Color(0.9, 0.9, 0.95))
	cam = Camera3D.new()
	cam.far = 4000.0
	world.add_child(cam)
	cam.make_current()
	var par := Node3D.new()
	world.add_child(par)
	var lite := RenderingServer.get_current_rendering_method() == "gl_compatibility" or OS.get_cmdline_user_args().has("--lite")
	Fx.setup(par, lite)
	for i in 10:
		await process_frame
	for f: String in _arg("fx", "ray,beam").split(","):
		boss.visible = true
		man.visible = true
		_fight()
		match f:
			"ray":
				# 侧面看：和参考图一样的构图
				boss.visible = false
				_look(Vector3(0.0, 9.0, 26.0), Vector3(4.0, 12.0, 0.0), 58.0)
				var a := Vector3(-14.0, 5.0, 0.0)
				Fx.ray(func() -> Vector3: return a, func() -> Vector3: return Vector3(60.0, 44.0, -6.0), 2.4, 1.6)
				await _film("ray", [0.05, 0.14, 0.35, 0.7, 1.1, 1.45])
			_:
				if has_method("_" + f):
					await call("_" + f)
		for c: Node in Nv.root.get_children():
			if c is Nv.Fx:
				c.queue_free()
		await _until(Nv.now + 0.3)
	quit()


## 天裂：开的全过程（登场镜头：主角身后仰看）
func _rift() -> void:
	for b: Node in world.get_children():
		if b.has_meta("boss"):
			(b as Node3D).visible = false
	_look(man_p + Vector3(4.0, 3.0, 42.0), Vector3(0.0, 40.0, 0.0), 62.0)
	var rf := _mk_rift()
	rf.begin()
	var times: Array = []
	for s: String in _arg("at", "0.08,0.33,0.5,0.7,0.95,1.25,1.46,1.58,1.66,1.72,1.82,2.3").split(","):
		times.append(float(s))
	await _film("rift", times, 3)
	rf.queue_free()


func _mk_rift() -> Node3D:
	var rf: Node3D = Rift.new()
	Nv.root.add_child(rf)
	rf.global_position = Vector3(0.0, 54.0, -26.0)
	rf.set("cam", cam)
	rf.call("setup", 62.0, 20.0, Fx.lite)
	return rf


## 天坠晶柱：头顶裂开一颗小天裂 → 一道激光砸下来（Boss 战的机位看）
func _beam() -> void:
	var p := Vector3(-9.0, 0.0, 14.0)
	var H := 62.0
	Fx.tele(p, 6.5, 1.05)
	Fx.gate(p + Vector3.UP * H, 22.0, 1.05)
	_at(Nv.now + 1.05, func() -> void: Fx.beam(p, 6.5, H))
	await _film("beam", [0.3, 0.75, 1.0, 1.10, 1.18, 1.30, 1.45, 1.62, 1.9])


## 远远看一整根（看得到裂口）
func _beamfar() -> void:
	_look(Vector3(60.0, 12.0, 78.0), Vector3(0.0, 34.0, 0.0), 62.0)
	var p := Vector3(14.0, 0.0, 14.0)
	var H := 62.0
	Fx.tele(p, 6.5, 1.05)
	Fx.gate(p + Vector3.UP * H, 22.0, 1.05)
	_at(Nv.now + 1.05, func() -> void: Fx.beam(p, 6.5, H))
	await _film("beamfar", [0.35, 0.7, 1.0, 1.12, 1.25, 1.55])


func _wave() -> void:
	Fx.wave(Vector3.ZERO, 8.0, 40.0, 3.6, 1.15)
	await _film("wave", [0.06, 0.2, 0.4, 0.6, 0.8, 1.0])


func _ringlow() -> void:
	Fx.wave(Vector3.ZERO, 15.0, 24.0, 2.6, 4.2)
	await _film("ringlow", [0.15, 0.5, 0.9, 1.3, 2.0, 3.0])


func _ringair() -> void:
	Fx.wave(Vector3(0.0, 14.0, 0.0), 15.0, 24.0, 4.0, 4.2, {"air": true, "vis": 1.5})
	Fx.wave(Vector3(0.0, 6.0, 0.0), 15.0, 24.0, 4.0, 4.2, {"air": true, "vis": 1.5})
	await _film("ringair", [0.15, 0.4, 0.8, 1.2, 2.0, 3.0])


func _sweep() -> void:
	_look(Vector3(20.0, 34.0, 96.0), Vector3(0.0, 14.0, 0.0), 62.0)
	Fx.warn_cyl(Vector3.ZERO, 40.0, 0.0, 26.0, 0.9)
	Fx.tele(Vector3.ZERO, 40.0, 0.9)
	_at(Nv.now + 0.9, func() -> void:
		Fx.sweep(Vector3.ZERO, 40.0, 2.0, 26.0, Vector3.RIGHT, 0.3, -1.0))
	await _film("sweep", [0.2, 0.55, 0.85, 0.96, 1.02, 1.08, 1.15, 1.24, 1.36])


func _tele() -> void:
	_look(Vector3(4.0, 16.0, 46.0), Vector3(0.0, 0.0, 14.0), 62.0)
	for i in 3:
		Fx.tele(Vector3(-16.0 + 16.0 * float(i), 0.0, 14.0), 7.0, 1.2, {"kind": i})
	await _film("tele", [0.1, 0.35, 0.65, 0.95, 1.15, 1.24])


func _crack() -> void:
	var t0 := Nv.now
	for i in 3:
		var d := Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, (float(i) - 1.0) * 0.5)
		var ck := Fx.crack(d * 6.0, d, 60.0, 5.5, 3.4)
		var w: WeakRef = weakref(ck)
		Nv.run(3.4, func(_nd: Node3D, t: float, _dt: float) -> void:
			var c := w.get_ref() as Node3D
			if c != null:
				c.set_meta("reach", clampf(t / 0.4, 0.0, 1.0))
				c.set_meta("heat", 0.45 * minf(t / 0.9, 1.0) if t < 0.9 else 1.0))
		_at(t0 + 0.9, func() -> void: _spikes(d))
	await _film("crack", [0.2, 0.5, 0.85, 1.1, 1.4, 1.75, 2.1, 2.6, 2.95])


func _spikes(d: Vector3) -> void:
	var row := Fx.spike_row(d * 6.0, 13, 2.9, 70.0)
	var t0 := Nv.now
	for j in 13:
		_at(t0 + float(j) * 4.5 / 58.0, func() -> void:
			Fx.row_spike(row, d * (6.0 + (float(j) + 0.5) * 4.5), randf_range(7.0, 10.5), randf_range(1.5, 2.1), 1.0, d, 0.32))


func _bolt() -> void:
	_look(Vector3(0.0, 3.0, 30.0), Vector3(0.0, 8.0, 0.0), 60.0)
	var bs: Array[Node3D] = []
	for i in 5:
		var b := Fx.bolt_node()
		b.global_position = Vector3(-12.0 + 6.0 * float(i), 11.0, 0.0)
		bs.append(b)
	Nv.run(2.2, func(_nd: Node3D, t: float, dt: float) -> void:
		for i in bs.size():
			var b: Node3D = bs[i]
			var to := (Vector3(8.0, 2.0, 20.0) - Vector3(-12.0 + 6.0 * float(i), 11.0, 0.0)).normalized()
			b.basis = Basis.looking_at(to, Vector3.UP)
			if t > 0.8 + 0.1 * float(i):
				b.global_position += to * 26.0 * dt)
	_at(Nv.now + 1.75, func() -> void: Fx.bolt_pop(Vector3(2.0, 5.0, 12.0)))
	await _film("bolt", [0.5, 1.1, 1.35, 1.6, 1.8, 1.95])
	await _until(Nv.now + 0.5)


func _impact() -> void:
	Fx.impact(Vector3(0.0, 0.0, 10.0), 16.0, 1.2)
	await _film("impact", [0.04, 0.1, 0.2, 0.34, 0.5, 0.9])


func _ult() -> void:
	_look(Vector3(30.0, 22.0, 110.0), Vector3(0.0, 24.0, 0.0), 62.0)
	for i in 4:
		var a := PI * 0.25 + PI * 0.5 * float(i)
		var ap := Vector3(sin(a), 0.0, cos(a)) * 52.0 + Vector3.UP * (32.0 + 7.0 * float(i % 2))
		Fx.anchor(ap)
		Fx.boom(ap, 8.0, true)
		Fx.tether(func() -> Vector3: return ap, func() -> Vector3: return Vector3(0.0, 20.0, 0.0), 0.7)
	await _film("ult", [0.1, 0.5, 1.2, 1.8], 2, 1000)


## 定时（按战斗时钟）
func _at(t: float, f: Callable) -> void:
	Nv.run(maxf(t - Nv.now, 0.0) + 0.5, func(nd: Node3D, _t: float, _dt: float) -> void:
		if Nv.now >= t and not nd.has_meta("did"):
			nd.set_meta("did", true)
			f.call())
