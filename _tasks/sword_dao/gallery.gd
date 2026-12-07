extends SceneTree
## 剑武器换刀的小样（不进包）：刀光 6 段逐帧 + 刀身五档品质。
## python _tasks/trailer/run_hidden.py . _shots/dao_gal --resolution 1280x720 -s res://_tasks/sword_dao/gallery.gd -- <输出目录> [slash|blade|all]
## 网页档加 --rendering-method gl_compatibility

const Slash := preload("res://scripts/narmaya_slash.gd")
const Blade := preload("res://scripts/blade_flow.gd")

var cam: Camera3D
var out_dir := "user://"
var world: Node3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	var what := args[1] if args.size() > 1 else "all"
	_run(what)


func _env(bg: Color) -> void:
	world = Node3D.new()
	root.add_child(world)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = bg
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.6, 0.7)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.2
	world.add_child(sun)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.current = true


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _run(what: String) -> void:
	await process_frame
	_env(Color(0.36, 0.4, 0.46))
	Slash.warm()
	if what == "slash" or what == "all":
		await _slashes()
	if what == "blade" or what == "all":
		await _blades()
	if what == "float" or what == "all":
		await _float()
	quit()


func _slashes() -> void:
	# 人形参照：1.8 米高的胶囊，面朝 -Z
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.height = 1.8
	cm.radius = 0.3
	body.mesh = cm
	body.position.y = 0.9
	world.add_child(body)
	var nose := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.12, 0.4)
	nose.mesh = bm
	nose.position = Vector3(0, 1.5, -0.35)
	world.add_child(nose)
	var times := [0.0, 0.03, 0.07, 0.12, 0.2, 0.32, 0.5]
	var views := [[Vector3(1.6, 1.5, -2.3), Vector3(0, 0.9, 0)], [Vector3(0.01, 3.6, 0.0), Vector3(0, 0.9, 0)]]
	for id: String in Slash.IDS:
		for vi in views.size():
			var v: Array = views[vi]
			cam.look_at_from_position(v[0], v[1])
			var sheet := Image.create(256 * times.size(), 256, false, Image.FORMAT_RGBA8)
			for ti in times.size():
				var n := Slash.spawn(world, Transform3D.IDENTITY, id, 1.0, Color.WHITE, 0.0)
				n.set_process(false)
				n.call("seek_rel", float(times[ti]))
				await process_frame
				var img := await _grab()
				img.convert(Image.FORMAT_RGBA8)
				img = img.get_region(Rect2i(280, 0, 720, 720))
				img.resize(256, 256)
				sheet.blit_rect(img, Rect2i(0, 0, 256, 256), Vector2i(256 * ti, 0))
				n.queue_free()
			sheet.save_jpg(out_dir.path_join("slash_%s_v%d.jpg" % [id, vi]), 0.85)
	body.queue_free()
	nose.queue_free()


func _blades() -> void:
	var holders: Array[Node3D] = []
	for t in 5:
		var b := Blade.make(Color(0.45, 0.85, 1.0), [0, 2, 3, 4, 6][t])
		var h := Node3D.new()
		h.position = Vector3((t - 2) * 0.55, 0.0, 0.0)
		h.rotation_degrees = Vector3(0, 0, -12)
		world.add_child(h)
		h.add_child(b)
		holders.append(h)
	cam.fov = 40
	cam.look_at_from_position(Vector3(0.0, 0.2, 3.2), Vector3(0.0, 0.15, 0.0))
	for k in 4:
		for i in 6:
			await process_frame
		var img := await _grab()
		img.resize(960, 540)
		img.save_jpg(out_dir.path_join("blade_tiers_%d.jpg" % k), 0.88)
	# 近看一把（第 4 档）+ 侧面看刀刃朝向
	for h in holders:
		h.visible = false
	holders[3].visible = true
	holders[3].position = Vector3.ZERO
	cam.look_at_from_position(Vector3(0.6, 0.3, 1.3), Vector3(0.0, 0.15, 0.0))
	await process_frame
	var img2 := await _grab()
	img2.resize(960, 540)
	img2.save_jpg(out_dir.path_join("blade_close.jpg"), 0.88)


## 悬浮跟随 + 出手：假主人（有 center() / visual）往前走 → 停下 → 砍一刀，连拍拼一张
func _float() -> void:
	var src := GDScript.new()
	src.source_code = "extends Node3D
var visual := Node3D.new()
func _ready():
	add_child(visual)
func center() -> Vector3:
	return global_position + Vector3(0, 0.95, 0)
"
	src.reload()
	var own: Node3D = src.new()
	world.add_child(own)
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.height = 1.6
	cm.radius = 0.3
	body.mesh = cm
	body.position.y = 0.8
	own.add_child(body)
	var hand := Node3D.new()
	own.add_child(hand)
	var b := Blade.make(Color(0.45, 0.85, 1.0), 4)
	hand.add_child(b)
	b.call("set_float", own)
	var dummy := MeshInstance3D.new()
	var dm := CapsuleMesh.new()
	dummy.mesh = dm
	dummy.position = Vector3(0, 1.0, -4.0)
	world.add_child(dummy)
	cam.fov = 60
	var frames: Array[Image] = []
	var dt := 1.0 / 30.0
	for i in 72:
		# 0~1.2 秒往前走（-Z），之后停住；1.5 秒砍一刀
		if i < 36:
			own.position.z -= 3.0 * dt
		if i == 45:
			var tgt := Vector3(0, 1.0, own.position.z - 2.0)
			dummy.position = tgt
			b.call("strike", tgt, Vector3.FORWARD, Vector3(1, 0.3, 0), 150.0)
			Slash.place(world, tgt, Vector3.FORWARD, Vector3(1, 0.3, 0), 1.9, "4100", Color(1.0, 0.7, 0.25), 0.8)
		cam.look_at_from_position(own.position + Vector3(2.6, 1.8, 1.6), own.position + Vector3(0, 1.0, -1.2))
		await process_frame
		if (i < 40 and i % 4 == 0) or (i >= 44 and i % 2 == 0):
			var img := await _grab()
			img.convert(Image.FORMAT_RGBA8)
			img = img.get_region(Rect2i(160, 0, 960, 720))
			img.resize(240, 180)
			frames.append(img)
	var cols := 6
	cols = 8
	var sheet := Image.create(240 * cols, 180 * ceili(frames.size() / float(cols)), false, Image.FORMAT_RGBA8)
	for k in frames.size():
		sheet.blit_rect(frames[k], Rect2i(0, 0, 240, 180), Vector2i(240 * (k % cols), 180 * (k / cols)))
	sheet.save_jpg(out_dir.path_join("float_seq.jpg"), 0.85)
