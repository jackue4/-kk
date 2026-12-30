extends SceneTree

func _initialize() -> void:
	for key: String in ["trash","safe_big","cargo","cone"]:
		var scene: PackedScene=load("res://content/map_shibuya/models/hb_stock_"+key+".glb")
		var node:=scene.instantiate()
		var mesh: Mesh=(node.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D).mesh
		var colors: Variant=mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var m:=mesh.surface_get_material(0) as BaseMaterial3D
		print(key," color as albedo ",m.vertex_color_use_as_albedo," srgb ",m.vertex_color_is_srgb," ",colors[0] if colors else "none"," ",colors[112] if colors else "none")
		node.free()
	quit()
