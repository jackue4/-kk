extends SceneTree
## PF-182 精简地面改写前后逐像素对图：真涩谷、同一机位，两份地面着色器各画一张比差值。A 画两遍，先看同一份自己差多少（时辰和云在动）。
## 要真窗口（隐藏窗口也行）：python -I -X utf8 _tasks/trailer/run_hidden.py . <日志前缀> --rendering-method gl_compatibility --resolution 1276x589
##   -s res://_tasks/perf/pf182_ground_pair.gd -- --pf182-lite --a=<着色器甲> --b=<着色器乙> --out=<目录绝对路径>
## --all 不藏别的东西，看整幅画面。结尾一行 PAIR 完成，每个机位打平均差、超过 6 级和 24 级的像素比例。

const View := preload("res://scripts/net_v2/city_view.gd")
# [机位, 看向]
const SPOTS := [
	[Vector3(24, 14, 26), Vector3(-10, 0, -8)], [Vector3(3, 5, 8), Vector3(0, 0, -1)], [Vector3(0, 60, 60), Vector3(0, 0, -10)],
	[Vector3(-45, 9, 27), Vector3(-90, 0, 10)], [Vector3(98, 7, -4), Vector3(98, 0, -40)], [Vector3(100, 14, -20), Vector3(110, 0, -60)],
	[Vector3(-401, 12, -505), Vector3(-370, 0, -470)], [Vector3(300, 30, -300), Vector3(240, 0, -240)], [Vector3(-630, 10, -291), Vector3(-600, 0, -330)],
	[Vector3(41, 4, 297), Vector3(60, 0, 330)], [Vector3(700, 80, 850), Vector3(600, 0, 700)], [Vector3(116, 3, 97), Vector3(140, 1, 120)],
	[Vector3(-120, 25, 60), Vector3(-160, 0, 100)], [Vector3(-940, 40, 100), Vector3(-860, 0, 100)], [Vector3(0, 200, 0), Vector3(1, 0, -160)],
]


func _initialize() -> void:
	_run.call_deferred()


func _arg(k: String, or_else: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.get_slice("=", 1)
	return or_else


func _shot() -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im


func _gap(a: Image, b: Image) -> Array:
	var x := a.get_data()
	var y := b.get_data()
	var sum := 0
	var n6 := 0
	var n24 := 0
	for i in range(0, x.size(), 3):
		var d := maxi(absi(x[i] - y[i]), maxi(absi(x[i + 1] - y[i + 1]), absi(x[i + 2] - y[i + 2])))
		sum += d
		if d > 6:
			n6 += 1
			if d > 24:
				n24 += 1
	var n := x.size() / 3.0
	return [snappedf(sum / n, 0.001), snappedf(100.0 * n6 / n, 0.01), snappedf(100.0 * n24 / n, 0.01)]


func _run() -> void:
	var city: View = View.new()
	root.add_child(city)
	if not await city.prepare_view():
		printerr("PAIR 涩谷地图未就绪")
		quit(1)
		return
	city.visible = true
	var cam := Camera3D.new()
	cam.far = 1500.0
	cam.fov = 70.0
	root.add_child(cam)
	cam.make_current()
	var mats := {}
	var tiles: Array[GeometryInstance3D] = []
	for n: Node in city.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var mat := g.material_override as ShaderMaterial
		if mat == null and g is MeshInstance3D and (g as MeshInstance3D).mesh != null and (g as MeshInstance3D).mesh.get_surface_count() > 0:
			mat = (g as MeshInstance3D).get_active_material(0) as ShaderMaterial
		var ground := mat != null and mat.shader != null and str(mat.shader.get_meta("lite_of", mat.shader.resource_path)).get_file().begins_with("city_ground")
		if ground:
			mats[mat] = mat.shader
			tiles.append(g)
		elif not OS.get_cmdline_user_args().has("--all"):
			g.layers = 0
	if mats.is_empty():
		printerr("PAIR 没找到地面材质")
		quit(1)
		return
	var a := load(_arg("a", "res://shaders/city/city_ground_lite.gdshader")) as Shader
	var b := load(_arg("b", "res://shaders/city/city_ground_lite.gdshader")) as Shader
	var out := _arg("out", "")
	# 这里不接玩家和时辰，自己给一套白天的灯，把远处日影、店面灯光和雾都打开
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 48.0
	root.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.7, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.8)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 150.0
	env.fog_depth_end = 450.0
	env.fog_depth_curve = 1.3
	env.fog_density = 0.6
	env.fog_light_color = Color(0.7, 0.82, 0.95)
	env.fog_sun_scatter = 0.3 if OS.get_cmdline_user_args().has("--sunset") else 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	for mat: ShaderMaterial in mats:
		var toward := sun.global_basis.z
		mat.set_shader_parameter("hb_beam", Vector4(toward.x, toward.y, toward.z, 48.0))
		mat.set_shader_parameter("hb_strength", 0.8)
		mat.set_shader_parameter("spill", 0.5)
		mat.set_shader_parameter("hb_book", load("res://content/map_shibuya/textures/hb_swatches.png"))
		mat.set_shader_parameter("hb_stock", true)
		mat.set_shader_parameter("hb_grain", load("res://content/map_shibuya/textures/hb_grain.png"))
		mat.set_shader_parameter("hb_grain_on", 1.0)
		var tall: Variant = mat.get_shader_parameter("hb_center")
		if tall == null:
			tall = (city.world.get("mat_bldg") as ShaderMaterial).get_shader_parameter("hb_center")
			mat.set_shader_parameter("hb_center", tall)
		mat.set_shader_parameter("hb_center_on", 1.0 if tall != null else 0.0)
		(load("res://scripts/city/city_lite.gd") as GDScript).call("air", env)
		print("PAIR 参数 ", ["fitted", "gmap_rgba", "hb_stock", "hb_center_on", "hr_gnd_on", "walk_lane_on", "paint_on", "paint_w", "paint_far", "srgb_in", "hb_cuts"].map(func(k: String) -> String: return "%s=%s" % [k, mat.get_shader_parameter(k)]))
	(load("res://_tasks/sim_test/pf182_room.gd") as GDScript).call("left_out", root)
	print("PAIR 地面块 ", tiles.size(), " 看得见 ", tiles.filter(func(t: GeometryInstance3D) -> bool: return t.is_visible_in_tree()).size(), " 相机 ", root.get_camera_3d() == cam, " 关3D ", root.disable_3d, " 层 ", tiles[0].layers, " 位 ", tiles[0].global_position)
	print("PAIR 地面材质 ", mats.size(), " 现用 ", (mats.values()[0] as Shader).resource_path)
	for i in SPOTS.size():
		var from: Vector3 = SPOTS[i][0]
		var to: Vector3 = SPOTS[i][1]
		from.y += city.floor_at(from.x, from.z)
		to.y += city.floor_at(to.x, to.z)
		cam.look_at_from_position(from, to)
		paused = false
		for k in 20:
			await process_frame
		paused = true
		var pics: Array[Image] = []
		for sh: Shader in [a, a, b]:
			for mat: ShaderMaterial in mats:
				mat.shader = sh
			pics.append(await _shot())
		print("PAIR 机位 ", i, " 绘制 ", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), " 看向 ", cam.global_position, " 自己和自己 ", _gap(pics[0], pics[1]), " 甲乙 ", _gap(pics[1], pics[2]))
		if out != "":
			pics[1].save_png("%s/g%02d_a.png" % [out, i])
			pics[2].save_png("%s/g%02d_b.png" % [out, i])
	print("PAIR 完成")
	quit()
