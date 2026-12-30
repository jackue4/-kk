extends SceneTree
## PF-182 精简着色器编译检查。每个着色器原版和精简版各画一帧，编译错误由引擎打到日志里（SHADER ERROR）。
## 用法（要真窗口，headless 不编译）：
##   godot --path . --rendering-method gl_compatibility -s res://_tasks/perf/pf182_shaders.gd -- --pf182-lite
## 结尾打一行 [pf182] 汇总：每个着色器是否拿到精简版、源码长度。日志里没有 SHADER ERROR 且 missing 为空才算过。

const PATHS := [
	"res://shaders/city/city_ground.gdshader",
	"res://content/map_shibuya/shaders/city_bldg.gdshader",
	"res://content/map_shibuya/shaders/city_bldg_dk.gdshader",
	"res://content/map_shibuya/shaders/city_dk.gdshader",
	"res://shaders/city_hero/hr_bldg.gdshader",
	"res://shaders/city_hero/hr_bldg_dk.gdshader",
]


func _initialize() -> void:
	_run()


func _run() -> void:
	var lite: GDScript = load("res://scripts/city/city_lite.gd")
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 4)
	root.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	root.add_child(sun)
	var missing := PackedStringArray()
	var extra := OS.get_cmdline_user_args().has("--all") 
	var paths := PackedStringArray(PATHS)
	if extra:
		for f in DirAccess.get_files_at("res://content/map_shibuya/shaders"):
			if f.ends_with(".gdshader") and not paths.has("res://content/map_shibuya/shaders/" + f):
				paths.append("res://content/map_shibuya/shaders/" + f)
	for path in paths:
		var src := load(path) as Shader
		var out: Shader = lite.pick(src)
		if out == src:
			missing.append(path.get_file())
		for sh: Shader in [src, out]:
			var mat := ShaderMaterial.new()
			mat.shader = sh
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.use_colors = true
			mm.mesh = QuadMesh.new()
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.material_override = mat
			root.add_child(node)
			print("[pf182] 画 ", path.get_file(), " ", "精简" if sh != src else "原版", " ", sh.code.length(), " 字")
			for i in 3:
				await process_frame
			node.queue_free()
			await process_frame
	print("[pf182] 完成 ", paths.size(), " 个，没有精简版：", missing)
	quit()
