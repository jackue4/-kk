extends SceneTree
## 验收 SCN-06。独立运行 --resolution 800x450 -s res://_tasks/urban_drive/gallery.gd [-- --lite]
## 使用关卡的按块读取、网格、着色器和实例染色。桌面看前面，GL 也能检查停放色和看穿材质。

const KINDS := ["c_kei", "c_sedan", "c_taxi", "c_van", "c_lorry", "c_bus", "c_gt", "c_race", "c_tune", "r_super", "r_jeep", "r_cat"]
const PAINT := ["b7dbcd", "3b6899", "ffffff", "d6e3eb", "f09e31", "ffffff", "dd2438", "ffb121", "5275ba", "10b8cc", "809374", "ffd38a"]


func _initialize() -> void:
	_show.call_deferred()


func _show() -> void:
	var content: Node = root.get_node("Content")
	if not bool(content.call("ensure", "map_shibuya")) and not bool(await content.call("wait_ready", "map_shibuya")):
		quit(1)
		return
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var lite := OS.get_cmdline_user_args().has("--lite")
	var life: Node3D = load("res://scripts/city_life/cl_life.gd").new()
	var coast: Node3D = load("res://scripts/city_coast/co_build.gd").new()
	root.add_child(life)
	root.add_child(coast)
	coast.set_process(false)
	life.set("coast_view", coast)
	life.set("mobile", lite)
	await life.call("_prepare_cars")
	var models: Dictionary = life.get("_meshes")
	if models.size() != 13:
		push_error("SCN-06 模型未加载完整")
		quit(2)
		return
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("b0d3f4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b2caef")
	env.ambient_light_energy = 0.60
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-43, 28, 0)
	light.light_color = Color("fff1dc")
	light.light_energy = 0.85
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 25.0
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	root.add_child(light)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 200
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color("7a899f")
	plane.material = asphalt
	ground.mesh = plane
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 31
	cam.environment = env
	root.add_child(cam)
	cam.current = true
	var unit := MultiMeshInstance3D.new()
	root.add_child(unit)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/city_life/cl_prop.gdshader")
	mat.set_shader_parameter("motor",content.call("load_res","map_shibuya","textures/hb_motor.webp","Texture2D"))
	preload("res://scripts/city_harbor/finish.gd").dress(mat)
	mat.set_shader_parameter("srgb_in", not gl)
	mat.set_shader_parameter("alb", 0.9 if gl else 1.0)
	mat.set_shader_parameter("glow", 0.35)
	unit.material_override = mat
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	for d: int in [1, -1]:
		var sheet := Image.create(1440, 1080, false, Image.FORMAT_RGB8)
		for i in KINDS.size():
			var parked := i == 1 and d == -1
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = not parked
			mm.mesh = models["c_sedan@" if parked else KINDS[i]]
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			var paint := Color(PAINT[i])
			mm.set_instance_color(0, paint if parked else Color.WHITE)
			if not parked:
				mm.set_instance_custom_data(0, Color((i+1)/32., 1.+i*.029, roundf(paint.r * 31) * 32 + roundf(paint.g * 31), roundf(paint.b * 31) + 1))
			unit.multimesh = mm
			var size := mm.mesh.get_aabb().size
			var at := Vector3.UP * size.y * 0.48
			var dist := maxf(size.z * 1.52, size.y * 3.49)
			cam.position = at + Vector3(0.77, 0.31, d * 0.84).normalized() * dist
			cam.look_at(at)
			for frame in (6 if i == 0 else 2):
				await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			image.resize(480, 270, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(image, Rect2i(0, 0, 480, 270), Vector2i(i % 3 * 480, i / 3 * 270))
		var path := "res://_shots/preview/drive_%s_%s.jpg" % ["gl" if gl else "pc", "front" if d == 1 else "rear"]
		print("[urban-drive] ", path, " ", error_string(sheet.save_jpg(path, 0.95)))
	content.call("release", "map_shibuya")
	quit()
