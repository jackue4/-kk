extends SceneTree
## 编译 DK 相关着色器（隐藏窗口跑：python -I _tasks/trailer/run_hidden.py . _shots/dk/sc -s res://_tasks/destruct_kit/shader_check.gd [--rendering-method gl_compatibility]）

const SH := ["res://shaders/nyc/ny_bldg.gdshader", "res://shaders/nyc/ny_bldg_dk.gdshader", "res://shaders/nyc/ny_dk.gdshader",
	"res://shaders/destruct_kit/dk_debris.gdshader", "res://shaders/destruct_kit/dk_dust.gdshader"]


func _initialize() -> void:
	var root3 := Node3D.new()
	root.add_child(root3)
	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.position = Vector3(0, 0, 5)
	var x := -4.0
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
		print("[sc] 载入 ", p, " 参数 ", sh.get_shader_uniform_list().size())
	create_timer(1.0).timeout.connect(func() -> void:
		print("[sc] done ", RenderingServer.get_current_rendering_method())
		quit())
