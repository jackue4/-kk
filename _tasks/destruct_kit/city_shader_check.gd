extends SceneTree
## 编译涩谷换 DK 用到的着色器（两档各跑一遍，看 _err.txt 里有没有 SHADER ERROR）：
##   python -I _tasks/trailer/run_hidden.py . _shots/dk/csc -s res://_tasks/destruct_kit/city_shader_check.gd
##   python -I _tasks/trailer/run_hidden.py . _shots/dk/csc2 --rendering-method gl_compatibility -s res://_tasks/destruct_kit/city_shader_check.gd

# 与生产环境共用地图包内的实际程序，避免继续读到已经移出的主包路径。
const SH := ["res://content/map_shibuya/shaders/city_bldg.gdshader", "res://content/map_shibuya/shaders/city_bldg_dk.gdshader", "res://content/map_shibuya/shaders/city_dk.gdshader"]


func _initialize() -> void:
	var root3 := Node3D.new()
	root.add_child(root3)
	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.position = Vector3(0, 0, 5)
	var x := -3.0
	for p: String in SH:
		var sh: Shader = load(p)
		var m := ShaderMaterial.new()
		m.shader = sh
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		mi.mesh = bm
		mi.material_override = m
		mi.position = Vector3(x, 0, 0)
		x += 2.0
		root3.add_child(mi)
		print("[csc] 载入 ", p, " 参数 ", sh.get_shader_uniform_list().size())
	create_timer(1.5).timeout.connect(func() -> void:
		print("[csc] done ", RenderingServer.get_current_rendering_method())
		quit())
