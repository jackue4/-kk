extends SceneTree
## PF-182 自己算环境光和雾（hb_air.gdshaderinc）和引擎算法的逐像素对照。每个着色器画同一堆乱色方块，开投影主光、环境光和雾，再各加一盏点光。
##   python _tasks/trailer/run_hidden.py <工程目录> <日志前缀> --rendering-method gl_compatibility --resolution 640x480 -s res://_tasks/perf/pf182_air_same.gd -- --pf182-lite
## 环境光用的是贴合式，差 1～3 级是正常的。
## 打印：平均差、差超过 3 级和 12 级的像素比例（%）。结尾一行「过 / 没过」。日志里不能有 SHADER ERROR。

const FILES := [
	"res://content/map_shibuya/shaders/city_bldg.gdshader", "res://content/map_shibuya/shaders/city_bldg_dk.gdshader",
	"res://shaders/city/city_board.gdshader", "res://content/map_shibuya/shaders/hb_signal.gdshader", "res://content/map_shibuya/shaders/hb_ac.gdshader",
	"res://shaders/city_hero/hr_bldg.gdshader",
]
var env: Environment
var sun: DirectionalLight3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var lite: GDScript = load("res://scripts/city/city_lite.gd")
	var cel: GDScript = load("res://scripts/city/city_cel.gd")
	var mood: GDScript = load("res://scripts/city/city_mood.gd")
	var wall: GDScript = load("res://scripts/city_life/cl_wall.gd")
	for i in 3:
		await process_frame
	var cam := Camera3D.new()
	cam.position = Vector3(0, 6, 16)
	root.add_child(cam)
	cam.look_at(Vector3(0, 0, -20))
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.5, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.8)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.7, 0.82, 0.95)
	env.fog_density = 0.6
	env.fog_depth_begin = 12.0
	env.fog_depth_end = 70.0
	env.fog_depth_curve = 1.3
	env.fog_sun_scatter = 0.3 if OS.get_cmdline_user_args().has("--scatter") else 0.0      # 朝太阳的雾染色精简档不做，默认不比
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	root.add_child(sun)
	sun.look_at_from_position(Vector3(4, 9, -12), Vector3.ZERO)
	for a: String in OS.get_cmdline_user_args():      # 找偏差来源：--no=fog,amb,scatter,shadow
		if a.begins_with("--no="):
			env.fog_enabled = not a.contains("fog")
			if a.contains("amb"):
				env.ambient_light_color = Color.BLACK
			if a.contains("scatter"):
				env.fog_sun_scatter = 0.0
			if a.contains("sun"):
				sun.light_energy = 0.0001
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-3, 3, 2)
	lamp.omni_range = 9.0
	lamp.light_energy = 1.5
	root.add_child(lamp)
	var node := MeshInstance3D.new()
	node.mesh = _pile()
	root.add_child(node)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pairs="):
			await _pairs(node, lamp, a.trim_prefix("--pairs="))
			quit()
			return
	var rows: Array = []
	for path: String in FILES:
		var src := load(path) as Shader
		var made: Shader = lite.call("pick", src)
		if made != src:
			rows.append([path.get_file(), made.code])
	lite.set("towns", 1)
	rows.append(["街道通用", lite.call("street", cel.get("UNI_BODY"), "")])
	rows.append(["街道高架", lite.call("street", cel.get("UNI_BODY"), "elev")])
	rows.append(["街道碎块", lite.call("street", cel.get("UNI_BODY"), "debris")])
	rows.append(["行道树", lite.call("street", mood.get("TREE_SHADER"))])
	var bad := PackedStringArray()
	for row: Array in rows + rows.map(func(r: Array) -> Array: return [str(r[0]) + " 夜", r[1]]):
		# 第二轮换成夜里的光，看值变了材质跟不跟
		var night := str(row[0]).ends_with(" 夜")
		env.ambient_light_color = Color(0.2, 0.24, 0.45) if night else Color(0.55, 0.6, 0.8)
		env.fog_light_color = Color(0.16, 0.2, 0.4) if night else Color(0.7, 0.82, 0.95)
		env.fog_depth_curve = 0.9 if night else 1.3
		for woven: bool in [false, true]:
			var one: String = row[1]
			if woven:
				one = wall.call("weave", one)
				if one == "":
					continue
			var two := _undo(one)
			for lit: bool in [false, true]:
				lamp.visible = lit
				for tweak: Dictionary in ([{}, {"cel_spec": 0.7, "cel_rim": 0.35, "cel_soft": 0.2, "use_vcol": true}] if str(row[0]).begins_with("街道通用") else [{}]):
					var a := await _shot(node, two, tweak)
					var b := await _shot(node, one, tweak)
					var d := _diff(a, b)
					if not lit and not woven and OS.get_cmdline_user_args().has("--dots"):
						for q: Vector2i in [Vector2i(320, 400), Vector2i(200, 300), Vector2i(420, 250), Vector2i(320, 200)]:
							print("DOT ", row[0], " ", q, " ", a.get_pixelv(q).to_html(false), " ", b.get_pixelv(q).to_html(false))
					var name := "%s%s%s %s" % [row[0], " 看穿" if woven else "", " 点光" if lit else "", str(tweak) if not tweak.is_empty() else ""]
					print("SAME ", name, " ", d)
					if d[0] > 2.5 or d[2] > 0.1 or one == two or d[3] < 5.0:
						bad.append(name)
	# 街道那份是重写的，再和原公式（合并着色器走 HB_LITE）对一遍
	for kind: String in ["", "elev", "debris"]:
		var was: String = lite.call("one", "#define HB_LITE\n" + str(cel.get("UNI_BODY")))
		var tweak := {"use_vcol": true, "cel_soft": 0.2} if kind == "" else {kind: true}
		for lit: bool in [false, true]:
			lamp.visible = lit
			var d := _diff(await _shot(node, was, tweak), await _shot(node, lite.call("street", cel.get("UNI_BODY"), kind), tweak))
			print("SAME 街道重写 ", kind, " 点光" if lit else "", " ", d)
			if d[0] > 0.3 or d[1] > 0.1 or d[3] < 5.0:
				bad.append("街道重写 " + kind)
	print("SAME ", "过" if bad.is_empty() else "没过：" + ", ".join(bad))
	quit()


## 两份着色器文件直接比：--pairs=甲,乙,参数JSON;…（绝对路径，参数可省）。改写着色器时用
func _pairs(node: MeshInstance3D, lamp: Light3D, list: String) -> void:
	for one: String in list.split(";", false):
		var p := one.split(",", true, 2)
		var tweak: Dictionary = JSON.parse_string(p[2]) if p.size() > 2 else {}
		for lit: bool in [false, true]:
			lamp.visible = lit
			var a := await _shot(node, FileAccess.get_file_as_string(p[0]), tweak)
			var b := await _shot(node, FileAccess.get_file_as_string(p[1]), tweak)
			print("SAME ", p[0].get_file(), " → ", p[1].get_file(), " 点光" if lit else "", " ", tweak, " ", _diff(a, b))


## 把接上去的几行去掉，就是引擎的算法
static func _undo(code: String) -> String:
	code = code.replace("#include \"res://shaders/city/hb_air.gdshaderinc\"", "").replace("\tAIR_END\n", "")
	return code.replace("ambient_light_disabled, ", "").replace("ambient_light_disabled", "blend_mix")


func _shot(node: MeshInstance3D, code: String, params: Dictionary) -> Image:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	m.set_shader_parameter("srgb_in", false)
	m.set_shader_parameter("hb_book", load("res://content/map_shibuya/textures/hb_swatches.png"))
	m.set_shader_parameter("hb_stock", true)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	node.material_override = m
	var lite: GDScript = load("res://scripts/city/city_lite.gd")
	lite.call("tag", m.shader)
	lite.call("join", m)
	lite.call("air", env)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


static func _diff(a: Image, b: Image) -> Array:
	var pa := a.get_data()
	var pb := b.get_data()
	var step := pa.size() / (a.get_width() * a.get_height())
	var sum := 0
	var over3 := 0
	var over12 := 0
	var used := 0
	var total := 0
	for i in range(0, pa.size(), step):
		var d := maxi(absi(pa[i] - pb[i]), maxi(absi(pa[i + 1] - pb[i + 1]), absi(pa[i + 2] - pb[i + 2])))
		total += 1
		if absi(pa[i] - 77) + absi(pa[i + 1] - 128) + absi(pa[i + 2] - 179) > 6:
			used += 1
		sum += d
		over3 += int(d > 3)
		over12 += int(d > 12)
	return [snappedf(float(sum) / total, 0.001), snappedf(100.0 * over3 / total, 0.01), snappedf(100.0 * over12 / total, 0.01), snappedf(100.0 * used / total, 0.1)]


static func _pile() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var box := BoxMesh.new()
	var arr := box.get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	for n in 140:
		var at := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1, 1, 1) * rng.randf_range(1.0, 5.0)),
				Vector3(rng.randf_range(-22, 22), rng.randf_range(-2, 5), rng.randf_range(-60, 4)))
		if n == 0:
			at = Transform3D(Basis().scaled(Vector3(120, 1, 160)), Vector3(0, -3, -40))
		var col := Color(rng.randf(), rng.randf(), rng.randf(), 1.0 if rng.randf() < 0.7 else rng.randf())
		for i: int in arr[Mesh.ARRAY_INDEX]:
			st.set_color(col)
			st.set_uv(uvs[i])
			st.set_uv2(Vector2(n % 6, n % 4))
			st.set_normal((at.basis.inverse().transposed() * ns[i]).normalized())
			st.add_vertex(at * vs[i])
	return st.commit()
