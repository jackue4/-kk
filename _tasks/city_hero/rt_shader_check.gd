extends SceneTree
## HR 运行时自检：精品楼着色器能不能编（headless 下走着色器语言解析，报 SHADER ERROR 就是有错）。
## 用法：Godot --headless --path . -s res://_tasks/city_hero/rt_shader_check.gd


func _init() -> void:
	for p: String in ["res://shaders/city_hero/hr_bldg.gdshader", "res://shaders/city_hero/hr_bldg_dk.gdshader"]:
		var sh := load(p) as Shader
		var n := sh.get_shader_uniform_list().size() if sh != null else -1
		print("[hr-shader] %s uniform %d" % [p, n])
	quit()
