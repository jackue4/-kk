extends SceneTree
## boss_kit 特效小样（2026-12-09）：一块街面 + 一根 34 米的柱子当 Boss + 一个 1.8 米的方块当主角，镜头按 Boss 战的远景锁定摆
## （主角身后 20 米、高 7 米、看 Boss 胸口），逐个放 BkFx 的特效、按时间点截 800×450 的 JPG。改特效时先在这里看，比跑整场自检快得多。
##   python _tasks/trailer/run_hidden.py . <日志前缀> --resolution 1600x900 [--rendering-method gl_compatibility] -s res://_tasks/boss_kit/fx_lab.gd -- <输出目录> [只跑的名字…]
## 名字：wave / air / warn / sweep / beam / beam_on / spikes / crystal

const BkFx := preload("res://scripts/boss_kit/bk_fx.gd")

var out := "user://bk_lab"
var w: Node3D
var cam: Camera3D
var boss_p := Vector3(0.0, 0.0, 0.0)
var man_p := Vector3(0.0, 0.0, 30.0)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var only: Array[String] = []
	if args.size() > 0:
		out = args[0]
	for i in range(1, args.size()):
		only.append(args[i])
	DirAccess.make_dir_recursive_absolute(out)
	_setup()
	await process_frame
	_cam_fight()
	await _wait(0.2)
	var plan := ["wave", "air", "warn", "sweep", "beam", "beam_on", "spikes", "crystal"]
	for nm: String in plan:
		if only.is_empty() or only.has(nm):
			await call("_" + nm)
			await _clear()
	quit()


func _setup() -> void:
	w = Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.36, 0.2, 0.46)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.7, 0.85)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	w.add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.4, 0.5)
	g.material_override = gm
	w.add_child(g)
	# 斑马线几道，看得出地面尺度
	for i in 8:
		var z := MeshInstance3D.new()
		var zb := BoxMesh.new()
		zb.size = Vector3(1.4, 0.05, 10.0)
		z.mesh = zb
		var zm := StandardMaterial3D.new()
		zm.albedo_color = Color(0.85, 0.85, 0.9)
		z.material_override = zm
		z.position = Vector3(-12.0 + float(i) * 3.0, 0.03, 42.0)
		w.add_child(z)
	var b := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(14.0, 34.0, 10.0)
	b.mesh = bb
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.35, 0.12, 0.3)
	b.material_override = bmat
	b.position = boss_p + Vector3(0.0, 17.0, 0.0)
	w.add_child(b)
	var man := MeshInstance3D.new()
	var mb := BoxMesh.new()
	mb.size = Vector3(0.7, 1.8, 0.5)
	man.mesh = mb
	man.position = man_p + Vector3(0.0, 0.9, 0.0)
	w.add_child(man)
	cam = Camera3D.new()
	cam.fov = 70.0
	w.add_child(cam)
	Vfx.root = w
	BkFx.setup(w)


func _cam_fight() -> void:
	cam.position = man_p + Vector3(3.0, 7.0, 20.0)
	cam.look_at(boss_p + Vector3(0.0, 12.0, 0.0))


func _wait(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.resize(800, 450, Image.INTERPOLATE_BILINEAR)
	img.save_jpg("%s/%s.jpg" % [out, nm], 0.85)
	print("[bk-lab] ", nm)


## 按时间点依次截（秒，从调用起算）
func _shots(prefix: String, at: Array) -> void:
	var t0 := Time.get_ticks_msec()
	for a: float in at:
		while Time.get_ticks_msec() - t0 < int(a * 1000.0):
			await process_frame
		await _shot("%s_%03d" % [prefix, int(a * 100.0)])


func _clear() -> void:
	BkFx.clear()
	await _wait(0.1)
	BkFx.setup(w)
	_cam_fight()
	await _wait(0.1)


func _wave() -> void:
	BkFx.wave(boss_p, 5.0, 40.0, 3.6, 1.15)
	await _shots("wave", [0.1, 0.35, 0.65, 0.95])


func _air() -> void:
	cam.position = man_p + Vector3(3.0, 16.0, 20.0)
	cam.look_at(boss_p + Vector3(0.0, 14.0, 0.0))
	BkFx.wave(boss_p + Vector3.UP * 12.0, 8.0, 24.0, 4.0, 4.2, {"air": true, "vis": 1.5})
	BkFx.wave(boss_p + Vector3.UP * 20.0, 8.0, 24.0, 4.0, 4.2, {"air": true, "vis": 1.5})
	BkFx.wave(boss_p, 8.0, 24.0, 2.6, 4.2)
	await _shots("air", [0.3, 0.8, 1.3])


func _warn() -> void:
	man_p = Vector3(0.0, 0.0, 18.0)
	_cam_fight()
	BkFx.warn_cyl(boss_p, 26.0, 0.0, 17.0, 1.3)
	BkFx.tele(boss_p + Vector3.UP * 0.2, 26.0, 1.3)
	await _shots("warn", [0.4, 1.0])
	man_p = Vector3(0.0, 0.0, 30.0)


func _sweep() -> void:
	man_p = Vector3(0.0, 0.0, 18.0)
	_cam_fight()
	BkFx.sweep(boss_p, 26.0, 1.7, 17.0, Vector3.RIGHT, 0.3, -1.0)
	BkFx.wave(boss_p + Vector3.UP * 10.7, 18.0, 42.0, 3.0, 0.4, {"air": true, "vis": 2.0})
	await _shots("sweep", [0.08, 0.17, 0.28, 0.42])
	man_p = Vector3(0.0, 0.0, 30.0)


func _beam() -> void:
	BkFx.beam(Vector3(-14.0, 0.0, 12.0), 6.5)
	await _shots("beam", [0.04, 0.12, 0.25, 0.42])


func _beam_on() -> void:
	BkFx.beam(man_p, 6.5)
	await _shots("beamon", [0.04, 0.12, 0.25])


func _spikes() -> void:
	var dir := (man_p - boss_p).normalized()
	for j in 14:
		var p := boss_p + dir * (8.0 + float(j) * 4.5)
		BkFx.spike(p + dir.cross(Vector3.UP) * randf_range(-1.0, 1.0), randf_range(7.0, 10.5), randf_range(1.5, 2.1), 1.0, dir, 0.32)
	await _shots("spikes", [0.2, 0.7])


func _crystal() -> void:
	# 静止的一排晶体（看色阶 / 描边 / 尖端），不同 glow
	for i in 5:
		var n := Node3D.new()
		BkFx.root.add_child(n)
		n.global_position = man_p + Vector3(-10.0 + float(i) * 5.0, 0.0, -14.0)
		n.scale = Vector3(1.8, 9.0, 1.8)
		n.rotation.y = float(i) * 0.7
		var m := BkFx.crystal_mat(float(i) * 0.25, 0.14)
		BkFx.mesh_node(BkFx.crystal(), m, n)
	await _shots("crystal", [0.2])
