extends Node3D
## MC-01 样板间（见 lab.py 的说明）。不进关卡：同一份材质 + 涩谷白天的光照，摆件、拍照、退出。

const McData := preload("res://scripts/city_machi/mc_data.gd")
const McKit := preload("res://scripts/city_machi/mc_kit.gd")


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	var nm := "x"
	var args := OS.get_cmdline_user_args()
	for a: String in args:
		if a.begins_with("--lab="):
			nm = a.get_slice("=", 1)
	var d := McData.new()
	if not d.open(ProjectSettings.globalize_path("res://_shots/_mclab_%s.bin" % nm)):
		get_tree().quit()
		return
	var content := get_tree().root.get_node_or_null("Content")
	if content != null and not bool(content.call("ensure", McData.PACK)):
		await content.call("wait_ready", McData.PACK)
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var kit := McKit.new(args.has("--lab-mobile"))
	kit.raw = true
	await kit.load_all(content)
	kit.set_night(float(d.head.get("night", 0.0)))
	for a: String in args:
		if a.begins_with("--leaf-") or a.begins_with("--surf-"):      # 调参：--leaf-puff=0.7
			(kit.leaf if a.begins_with("--leaf-") else kit.surf).set_shader_parameter(a.substr(7).get_slice("=", 0), a.get_slice("=", 1).to_float())
	_light(d.head["sun"])
	var gm := PlaneMesh.new()
	gm.size = Vector2(160, 160)
	var gnd := MeshInstance3D.new()
	var arr := gm.get_mesh_arrays()
	var n: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var uv := PackedVector2Array()
	var l2 := PackedVector2Array()
	var col := PackedColorArray()
	for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
		uv.append(Vector2(v.x, v.z) / 2.4)
		l2.append(Vector2(3.0, 0.0))
		col.append(Color(0.76, 0.75, 0.76, 1.0))
	gnd.mesh = McData.to_mesh([arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], uv, l2, col, arr[Mesh.ARRAY_INDEX]])
	gnd.material_override = kit.surf
	gnd.position.y = -0.02
	add_child(gnd)
	if bool(d.head.get("ruler", true)):
		var b := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.24
		cm.height = 1.6
		b.mesh = cm
		b.position.y = 0.8
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.85, 0.2, 0.3)
		b.material_override = sm
		add_child(b)
	var protos := {}
	var tri := {}
	for k: String in d.head["protos"]:
		protos[k] = []
		tri[k] = 0
		for s: Array in (d.head["protos"] as Dictionary)[k]:
			(protos[k] as Array).append([McData.to_mesh(d.mesh_tables("p." + k + str(s[0]))), str(s[0]) == "~"])
			tri[k] += int(s[2]) / 3
	print("[lab] 三角形 ", tri)
	var group := {}
	for q: Array in d.head["inst"]:
		var xf := Transform3D(Basis(Vector3.UP, float(q[4])).scaled(Vector3.ONE * float(q[5])), Vector3(float(q[1]), float(q[2]), float(q[3])))
		if not group.has(q[0]):
			group[q[0]] = []
		(group[q[0]] as Array).append(xf)
	for k: String in group:
		for part: Array in protos[k]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = part[0]
			mm.instance_count = (group[k] as Array).size()
			for i in mm.instance_count:
				mm.set_instance_transform(i, group[k][i])
				mm.set_instance_color(i, Color.WHITE)
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.material_override = kit.leaf if part[1] else kit.surf
			mi.extra_cull_margin = 4.0
			add_child(mi)
	var cam := Camera3D.new()
	cam.far = 800.0
	cam.near = 0.05
	add_child(cam)
	cam.current = true
	for ch in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(ch as CanvasLayer).visible = false
	for c: Array in d.head["cams"]:
		var e: Array = c[1]
		var t: Array = c[2]
		cam.fov = float(c[3])
		var eye := Vector3(float(e[0]), float(e[1]), float(e[2]))
		var at := Vector3(float(t[0]), float(t[1]), float(t[2]))
		cam.look_at_from_position(eye, at, Vector3.UP if absf((at - eye).normalized().y) < 0.99 else Vector3.BACK)
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/mclab_%s_%s%s.jpg" % [nm, str(c[0]), "_gl" if compat else ""]), 0.92)
	print("[lab] 拍完 ", nm)
	get_tree().quit()


func _light(s: Array) -> void:
	# 和 city_mood 的 sea 预设（12-17 加深后的影子）同一口径：环境光 = 暗部色，主光 = 受光 − 暗部（线性里减）
	var shadow := Color(0.46, 0.52, 0.68)
	var lit := Color(1.07, 1.02, 0.94)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--lab-shadow="):
			var v := a.get_slice("=", 1).split_floats(",")
			shadow = Color(v[0], v[1], v[2])
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.30, 0.60, 0.90)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = shadow
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.02
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	var dir := Vector3(float(s[0]), float(s[1]), float(s[2])).normalized()
	sun.transform = Transform3D(Basis.looking_at(-dir, Vector3.UP), Vector3.ZERO)
	var a := lit.srgb_to_linear()
	var b := shadow.srgb_to_linear()
	var k := Color(a.r - b.r, a.g - b.g, a.b - b.b)
	var en := maxf(maxf(k.r, k.g), maxf(k.b, 0.001))
	sun.light_color = Color(k.r / en, k.g / en, k.b / en).linear_to_srgb()
	sun.light_energy = en
	sun.shadow_enabled = true
	sun.shadow_blur = 0.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.0
	sun.directional_shadow_max_distance = 160.0
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.45
	add_child(sun)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
