extends SceneTree
func _initialize() -> void:
	var paths:=OS.get_cmdline_user_args()
	if paths.is_empty():
		paths=PackedStringArray(["content/map_shibuya/shaders/hb_city.gdshader","content/map_shibuya/shaders/hb_paving.gdshader","content/map_shibuya/shaders/hb_fittings.gdshader","shaders/city_coast/co_land.gdshader","shaders/city_coast/co_surf.gdshader","content/map_shibuya/shaders/hb_hama.gdshader"])
	for path:String in paths:
		var sh:=load("res://"+path) as Shader
		if sh==null or sh.get_shader_uniform_list().is_empty():
			quit(1)
			return
		print("[harbor] ",path," parameters ",sh.get_shader_uniform_list().size())
	quit(0)
