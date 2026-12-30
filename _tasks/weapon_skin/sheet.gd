extends Node3D
## 剑光外观的对照表：八套 × 几刀 / 飞行 / 命中，或三种蓄力 × 几个时刻，拼成一张图。
##   python -I _tasks/trailer/run_hidden.py . _shots/ws res://_tasks/weapon_skin/sheet.tscn -- --out=_shots/preview/ws.jpg [--lite] [--charge] [--icons] [--night]
## --icons：每套拍一张透明底的图标，写到 assets/weapon_skin/<id>.webp

const WS := preload("res://scripts/weapon_skin/ws.gd")
const Stage := preload("res://scripts/weapon_skin/ws_stage.gd")
const Charge := preload("res://scripts/weapon_skin/charge_fx.gd")
const W := 480
const H := 270

var cam: Camera3D
var vp: SubViewport
var world: Node3D


func _arg(k: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	Vfx.lite = args.has("--lite") or args.has("--icons")      # 图标不要碎屑：叠加的亮点落在透明底上是黑的
	var icons := args.has("--icons")
	vp = SubViewport.new()
	vp.size = Vector2i(512, 512) if icons else Vector2i(W, H)
	vp.own_world_3d = true
	vp.transparent_bg = icons
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	Vfx.root = world
	cam = Camera3D.new()
	cam.fov = 60.0
	world.add_child(cam)
	cam.current = true
	if not icons:
		_scene(args.has("--night"))
	await get_tree().process_frame
	if icons:
		await _icons()
	elif args.has("--charge"):
		await _charge_sheet()
	else:
		await _skin_sheet()
	if args.has("--mats"):
		_mats(world, {})
	get_tree().quit()


## 打印用到的着色器和网格格式，抄进 pc/pc_keep_mats.gd
func _mats(n: Node, seen: Dictionary) -> void:
	var mesh: Mesh = n.mesh if n is MeshInstance3D else (n.multimesh.mesh if n is MultiMeshInstance3D else null)
	if mesh != null and mesh.get_surface_count() > 0:
		var mat: Material = (n as GeometryInstance3D).material_override
		if mat == null and n is MeshInstance3D:
			mat = (n as MeshInstance3D).get_active_material(0)
		if mat == null:
			mat = mesh.surface_get_material(0)
		if mat is ShaderMaterial:
			var fmt := ("%x" % (mesh as ArrayMesh).surface_get_format(0)) if mesh is ArrayMesh else mesh.get_class()
			var row := "[mat] %s %s multi=%s" % [(mat as ShaderMaterial).shader.resource_path, fmt, n is MultiMeshInstance3D]
			if not seen.has(row):
				seen[row] = true
				print(row)
	for c in n.get_children(true):
		_mats(c, seen)


func _scene(night: bool) -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("141a2c") if night else Color("8fc0ee")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 0.25 if night else 0.8
	we.environment = e
	world.add_child(we)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	g.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("9aa3ad")
	g.material_override = m
	world.add_child(g)
	var man := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.height = 1.75
	c.radius = 0.28
	man.mesh = c
	man.position.y = 0.9
	world.add_child(man)
	cam.look_at_from_position(Vector3(1.1, 2.5, 5.4), Vector3(0.1, 1.35, -1.5))


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return vp.get_texture().get_image()


func _clear(s: Node3D) -> void:
	for i in range((s.get("live") as Array).size() - 1, -1, -1):
		s.call("_drop", i)
	s.call("_process", 0.0)


func _run(s: Node3D, t: float) -> void:
	s.set_process(false)
	var left := t
	while left > 0.0:
		s.call("_process", minf(left, 1.0 / 60.0))
		left -= 1.0 / 60.0
	s.set_process(false)


func _skin_sheet() -> void:
	var s := Stage.stage()
	var f := Vector3.FORWARD
	var cols := [["cut", 0, 0.12], ["cut", 3, 0.16], ["cut", 7, 0.18], ["cut", 0, 0.24], ["fly", 0, 0.05], ["fly", 0, 0.16], ["burst", 0, 0.05]]
	var out := Image.create(W * cols.size(), H * 8, false, Image.FORMAT_RGB8)
	for k in 8:
		for j in cols.size():
			var c: Array = cols[j]
			_clear(s)
			var at := Vector3(0, 1.2, 0) + f * 1.3
			match c[0]:
				"cut":
					var sw: Vector3 = [Vector3(-0.45, 1, 0), Vector3.ZERO, Vector3.ZERO, Vector3(0.8, -1, 0), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0, 0)][c[1]]
					Stage.cut(at, f, sw.normalized(), 2.6 if c[1] == 0 else 3.3, c[1], k, true)
				"fly":
					Stage.fly(Vector3(0, 1.2, 0) + f * 1.6, f, Vector3(0.8, 0.5, 0).normalized(), 1.9, k, true, 62.0, 46.0, 1.5)
				"burst":
					Stage.burst(Vector3(0, 1.3, -3), f, Vector3(0.8, 0.5, 0).normalized(), 1.8, k, true)
			_run(s, c[2])
			var img: Image = await _grab()
			img.convert(Image.FORMAT_RGB8)
			out.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(W * j, H * k))
	out.save_jpg("res://" + _arg("--out"), 0.88)
	print("sheet ok peak=", s.get("peak"))


func _charge_sheet() -> void:
	var who := Node3D.new()
	world.add_child(who)
	var marks := [0.1, 0.25, 0.4, 0.6, 0.75, 1.2, 1.9, -0.1, -0.35]
	var out := Image.create(W * marks.size(), H * 3, false, Image.FORMAT_RGB8)
	for k in 3:
		var cur: Node3D = null
		var t := 0.0
		var rel := 0.0
		for j in marks.size():
			var to: float = marks[j]
			while (to > 0.0 and t < to) or (to < 0.0 and rel < -to):
				if to < 0.0 and rel == 0.0:
					Charge.step(cur, who, k, false, 0.0, false)
				if to > 0.0:
					t += 1.0 / 60.0
					cur = Charge.step(cur, who, k, true, clampf(t / 0.7, 0.0, 1.0), false)
				else:
					rel += 1.0 / 60.0
				cur.call("_process", 1.0 / 60.0)
				cur.set_process(false)
			var img: Image = await _grab()
			img.convert(Image.FORMAT_RGB8)
			out.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(W * j, H * k))
		cur.call("_stop")
	out.save_jpg("res://" + _arg("--out"), 0.88)
	print("charge ok")


func _icons() -> void:
	var s := Stage.stage()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/weapon_skin"))
	cam.fov = 34.0
	cam.look_at_from_position(Vector3(0, 0, 9), Vector3.ZERO)
	for k in 8:
		_clear(s)
		Stage.cut(Vector3.ZERO, Vector3.FORWARD, Vector3(1, 0.75, 0).normalized(), 2.45, 3, k, true, 1.0)
		_run(s, 0.165)
		var img: Image = await _grab()
		_crop(img).save_webp("res://assets/weapon_skin/%s.webp" % WS.ORDER[k], true, 0.9)
	print("icons ok")


func _crop(img: Image) -> Image:
	img.convert(Image.FORMAT_RGBA8)
	var r := img.get_used_rect()
	var side := maxi(r.size.x, r.size.y) + 16
	var out := Image.create(side, side, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, r, (Vector2i(side, side) - r.size) / 2)
	out.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	# 画面是预乘的，存图前除回去，不然半透的边发灰
	for y in 256:
		for x in 256:
			var c := out.get_pixel(x, y)
			if c.a > 0.0:
				out.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a))
	return out
