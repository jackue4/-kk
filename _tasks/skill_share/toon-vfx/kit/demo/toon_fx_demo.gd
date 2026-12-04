extends Node3D
## 演示场：白地（最难读的底色）+ 一个方块人 + 跟随视角（人身后 8 米），轮流放六组特效。
## 打开 toon_fx_demo.tscn 直接运行。按 1~6 放对应那组，空格放下一组；不按就自动轮播。
## 截图自检：godot --path <项目> res://toon_vfx/demo/toon_fx_demo.tscn -- --toon-shots=<输出目录> [--toon-only=0,2]
##   每组按固定时间点截几张 JPG（demo<组>_<序号>.jpg）后自动退出；再用 tools/film_sheet.py 拼成总览。

const NAMES := ["挥砍三连", "飞剑气 + 破空", "水龙 + 落地浪花", "漫画烟雾弹", "蓄力收气 → 炸开", "过场级：漫画冲击帧"]
const SHOT_TIMES := [0.06, 0.16, 0.3, 0.5, 0.8]

var cam: Camera3D
var hero: Node3D
var label: Label
var _idx := -1
var _auto := 0.0
var _shots_dir := ""
var _only: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--toon-shots="):
			_shots_dir = a.get_slice("=", 1)
		elif a.begins_with("--toon-only="):
			for s in a.get_slice("=", 1).split(","):
				_only.append(int(s))
		elif a == "--toon-lite":
			ToonFx.lite = true
	_build()
	ToonFx.root = self
	ToonFx.lite = ToonFx.lite or OS.has_feature("mobile") or OS.has_feature("web")
	await ToonFx.warm(cam)
	if _shots_dir != "":
		_run_shots()


func _build() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.72, 0.84, 0.96)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.82, 0.88)
	e.ambient_light_energy = 0.6
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.shadow_enabled = true
	# Compatibility（手机 / 网页）渲染器的带影子主光比桌面亮一截，白地会曝成一片
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		sun.light_energy = 0.45
	add_child(sun)
	# 白格子地：最考验「暗边 / 墨线」的底色
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var c := 0.93 if ((x / 32) + (y / 32)) % 2 == 0 else 0.84
			if x % 32 == 0 or y % 32 == 0:
				c = 0.7
			img.set_pixel(x, y, Color(c, c, c))
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = ImageTexture.create_from_image(img)
	gm.uv1_scale = Vector3(40, 40, 1)
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(160, 160)
	ground.mesh = pm
	ground.material_override = gm
	add_child(ground)
	# 方块人
	hero = Node3D.new()
	add_child(hero)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 1.1, 0.4)
	body.mesh = bm
	body.position.y = 1.15
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.3, 0.45)
	body.material_override = mat
	hero.add_child(body)
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.55, 0.55, 0.55)
	head.mesh = hm
	head.position.y = 2.0
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.95, 0.8, 0.65)
	head.material_override = hmat
	hero.add_child(head)
	# 常驻外形示例：一对发光尖角（toon_solid + 背面墨线；UV2.x 写尖端发光）
	for sx in [-1.0, 1.0]:
		var horn := MeshInstance3D.new()
		horn.mesh = _horn_mesh()
		horn.material_override = ToonFx.solid_mat(Color(0.2, 0.45, 0.95), Color(0.5, 1.0, 1.0), 0.02)
		horn.position = Vector3(0.2 * sx, 2.22, 0.0)
		horn.rotation = Vector3(0.25, 0.0, -0.5 * sx)
		hero.add_child(horn)
	var legs := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.6, 0.6, 0.35)
	legs.mesh = lm
	legs.position.y = 0.3
	legs.material_override = mat
	hero.add_child(legs)
	cam = Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	cam.position = Vector3(0.0, 3.4, 8.0)
	cam.look_at(Vector3(0.0, 1.6, -6.0))
	cam.current = true
	var ui := CanvasLayer.new()
	add_child(ui)
	label = Label.new()
	label.position = Vector2(16, 12)
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Color(0.1, 0.1, 0.15))
	label.text = "1~6 放特效 / 空格下一组"
	ui.add_child(label)


## 四棱锥尖角：根部深、尖端 UV2.x = 1 发光
func _horn_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.09
	var h := 0.55
	var base := [Vector3(-w, 0, -w), Vector3(w, 0, -w), Vector3(w, 0, w), Vector3(-w, 0, w)]
	var mid_k := 0.62
	for i in 4:
		var a: Vector3 = base[i]
		var b: Vector3 = base[(i + 1) % 4]
		var am := a * (1.0 - mid_k) + Vector3.UP * h * mid_k
		var bm := b * (1.0 - mid_k) + Vector3.UP * h * mid_k
		var tip := Vector3.UP * h
		var n := ((a + b) * 0.5).normalized()
		n = (n + Vector3.UP * 0.25).normalized()
		for q in [[a, 0.0], [bm, 1.0], [b, 0.0], [a, 0.0], [am, 1.0], [bm, 1.0], [am, 1.0], [tip, 1.0], [bm, 1.0]]:
			st.set_normal(n)
			st.set_uv2(Vector2(q[1], 0.0))
			st.add_vertex(q[0])
	return st.commit()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var k: int = ev.keycode
		if k >= KEY_1 and k <= KEY_6:
			play(k - KEY_1)
		elif k == KEY_SPACE:
			play((_idx + 1) % NAMES.size())


func _process(dt: float) -> void:
	if _shots_dir != "":
		return
	_auto += dt
	if _auto > 2.4:
		play((_idx + 1) % NAMES.size())


func play(i: int) -> void:
	_idx = i
	_auto = 0.0
	label.text = "%d  %s" % [i + 1, NAMES[i]]
	var c := hero.global_position + Vector3.UP * 1.2
	var fwd := Vector3.FORWARD
	# 大件放在人的「侧前方」：镜头在人身后 8 米，正后方 / 正前方顺着视线的东西不是糊屏就是只剩断面
	var side := Vector3.RIGHT
	var to_cam := (cam.global_position - c).normalized()
	match i:
		0:
			# 斜劈（不是水平横扫）：水平的新月从人身后看只剩一条线
			var col := Color(0.35, 0.8, 1.0)
			var swings := [Vector3(1, -0.9, 0), Vector3(-1, -0.7, 0), Vector3(0.3, -1, 0)]
			for k in 3:
				get_tree().create_timer(0.16 * k).timeout.connect(func() -> void:
					var p := c + fwd * 1.6 + side * (0.6 - 0.6 * k)
					ToonFx.slash(p, (fwd + to_cam * 0.35).normalized(), swings[k], 2.4 + 0.5 * k, 160, col)
					ToonFx.space_wave(p + fwd * 1.0, fwd, 1.0, col, 0.3, 0.05)
					ToonFx.shake(cam, 0.08 + 0.05 * k, 0.15))
		1:
			var col2 := Color(0.95, 0.15, 0.2)
			ToonFx.space_wave(c, Vector3.UP, 3.5, col2, 0.25, 0.06, true)
			get_tree().create_timer(0.22).timeout.connect(func() -> void:
				ToonFx.slash(c + fwd * 1.2, (fwd + to_cam * 0.3).normalized(), Vector3(1, -0.6, 0), 3.0, 170, col2, 0.2)
				ToonFx.fly_slash(c + fwd * 1.5, fwd, Vector3(1, -0.25, 0), 3.2, col2, 40.0, 55.0, 4.5, 1.6, true)
				ToonFx.shake(cam, 0.22, 0.2))
		2:
			# 水龙从人左前方横穿画面，砸在右前方
			var colw := Color(0.08, 0.45, 0.95)
			var a := c + fwd * 3.0 - side * 1.0 + Vector3.UP * 0.6
			var g := hero.global_position + fwd * 7.0 + side * 4.5
			var d := (g + Vector3.UP * 0.8 - a)
			ToonFx.flow_band(a, d.normalized(), d.length(), 1.8, colw, 0.75, to_cam)
			get_tree().create_timer(0.2).timeout.connect(func() -> void:
				ToonFx.splash_impact(g, 2.8, colw)
				ToonFx.shake(cam, 0.18, 0.2))
		3:
			ToonFx.puff(c + fwd * 3.0 + side * 2.2 - Vector3.UP * 0.3, 2.2, Color(0.7, 0.68, 0.92), 0.4)
			ToonFx.spray(c + fwd * 3.0 + side * 2.2, Vector3.UP, 28, 7.0, 1.4, 0.22, Color(0.75, 0.7, 0.95), 0.0)
		4:
			var colf := Color(1.0, 0.5, 0.08)
			var g2 := hero.global_position + fwd * 6.0 + side * 2.5
			ToonFx.space_wave(g2 + Vector3.UP * 0.2, Vector3.UP, 5.0, colf, 0.3, 0.06, true)
			get_tree().create_timer(0.3).timeout.connect(func() -> void:
				ToonFx.foam_crown(g2, 2.6, 3.6, colf, 0.0, 15)
				ToonFx.foam_crown(g2, 1.5, 5.0, Color(1.0, 0.85, 0.3), 0.05, 9)
				ToonFx.spray(g2 + Vector3.UP * 0.5, Vector3.UP, 50, 13.0, 0.9, 0.4, colf, 0.0)
				ToonFx.space_wave(g2 + Vector3.UP * 0.2, Vector3.UP, 7.0, colf, 0.5, 0.07)
				ToonFx.hitstop(0.08)
				ToonFx.shake(cam, 0.3, 0.3))
		5:
			var cola := Color(0.6, 0.3, 1.0)
			ToonFx.manga_flash(0.28, Vector2(0.5, 0.55), 1)
			get_tree().create_timer(0.1).timeout.connect(func() -> void:
				ToonFx.fly_slash(c + fwd, fwd, Vector3(1, -0.3, 0), 4.5, cola, 45.0, 60.0, 4.0, 1.6, true))


func _run_shots() -> void:
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	for i in NAMES.size():
		if not _only.is_empty() and not _only.has(i):
			continue
		play(i)
		var t0 := Time.get_ticks_msec()
		for j in SHOT_TIMES.size():
			while (Time.get_ticks_msec() - t0) / 1000.0 < SHOT_TIMES[j]:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_jpg(_shots_dir.path_join("demo%d_%d.jpg" % [i, j]), 0.85)
		# 等这一组放完、节点清零再放下一组
		await get_tree().create_timer(1.6).timeout
	print("toon shots done: ", _shots_dir, "  leftover fx nodes: ", get_child_count())
	get_tree().quit()
