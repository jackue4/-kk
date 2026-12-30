extends SceneTree
## 数一下手机档涩谷里，用普通楼材质的完好楼面都有哪几种面（UV2.y：0 外墙 1 屋顶 2 楼板内墙 3 断面）。
## godot --headless --path . -s res://_tasks/perf/bs4s_kinds.gd -- --web-tier --touch --pf182-mid
const View := preload("res://scripts/net_v2/city_view.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var depot := root.get_node_or_null("Content")
	if depot != null:
		depot.call("ensure", "@city_room")
		await depot.call("wait_ready", "@city_room")
	var city: View = View.new()
	city.mobile = true
	root.add_child(city)
	if not await city.prepare_view():
		printerr("KINDS 涩谷没建好")
		quit(1)
		return
	var lite := load("res://scripts/city/city_lite.gd") as GDScript
	var tris := {}
	var area := {}
	var seen := 0
	for g: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := g.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat := g.get_active_material(s) as ShaderMaterial
			if mat == null or str(lite.call("file_of", mat.shader)) != "city_bldg.gdshader":
				continue
			seen += 1
			var arr := mesh.surface_get_arrays(s)
			var uv2: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
			var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx := PackedInt32Array()
			if arr[Mesh.ARRAY_INDEX] != null:
				idx = arr[Mesh.ARRAY_INDEX]
			var n := idx.size() if idx.size() > 0 else pos.size()
			for i in range(0, n, 3):
				var a := idx[i] if idx.size() > 0 else i
				var b := idx[i + 1] if idx.size() > 0 else i + 1
				var c := idx[i + 2] if idx.size() > 0 else i + 2
				var k := int(uv2[a].y + 0.5)
				tris[k] = int(tris.get(k, 0)) + 1
				area[k] = float(area.get(k, 0.0)) + (pos[b] - pos[a]).cross(pos[c] - pos[a]).length() * 0.5
	print("KINDS 面片 ", seen, " 三角 ", tris, " 面积 ", area)
	quit(0)
