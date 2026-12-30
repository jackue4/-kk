extends Node
## PF-182 三维绘制次数归因。map_route.gd 加 `--mr-geo` 时在大厅和每个机位各跑一次。
## 逐个把可见的网格 / 多实例 / 粒子藏掉（只告诉渲染服务器，节点自己的 visible 不动），看场景和投影的绘制次数、图元各少多少。
## 电脑上隐藏窗口跑即可；数的是引擎提交次数，和显卡快慢无关。


static func run(tree: SceneTree) -> Dictionary:
	var probe: Node = (load("res://_tasks/sim_test/pf182_geo.gd") as GDScript).new()
	probe.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(probe)
	var out: Dictionary = await probe.call("_scan", tree.root)
	probe.free()
	return out


func _count() -> Array:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var vp := get_tree().root.get_viewport_rid()
	var out: Array = []
	for type: int in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
		for info: int in [RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME]:
			out.append(RenderingServer.viewport_get_render_info(vp, type, info))
	return out


func _scan(root: Node) -> Dictionary:
	var rows: Array = []
	var cam := get_viewport().get_camera_3d()
	var whole: Array = await _count()
	var all := root.find_children("*", "GeometryInstance3D", true, false)
	for item: Variant in all:
		if not is_instance_valid(item):
			continue
		var n: GeometryInstance3D = item
		if not n.is_visible_in_tree() or n.get_world_3d() != cam.get_world_3d():
			continue
		var a: Array = await _count()
		if not is_instance_valid(n):
			continue
		RenderingServer.instance_set_visible(n.get_instance(), false)
		var b: Array = await _count()
		if not is_instance_valid(n):
			continue
		RenderingServer.instance_set_visible(n.get_instance(), n.is_visible_in_tree())
		var d: Array = [a[0] - b[0], a[2] - b[2], a[1] - b[1], a[3] - b[3]]
		if d[0] > 0 or d[1] > 0:
			d.append(str(n.get_path()).trim_prefix("/root/Main/"))
			d.append(n.get_class())
			rows.append(d)
	return {"whole": [whole[0], whole[2], whole[1], whole[3]], "rows": rows, "ground": _ground()}


## 城市根下按名字前缀数网格：件数、总图元、包围盒对角线的中位数。判断切得碎不碎、并起来有多大
func _ground() -> Dictionary:
	var out := {}
	var host := get_tree().root.find_child("CityGeometry", true, false)
	if host == null:
		return out
	for c in host.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var key := str(mi.name).get_slice("_", 0).rstrip("-0123456789")
		var tris := 0
		for i in mi.mesh.get_surface_count():
			var im := mi.mesh as ArrayMesh
			if im != null:
				tris += (im.surface_get_array_index_len(i) if im.surface_get_array_index_len(i) > 0 else im.surface_get_array_len(i)) / 3
		var kept: Array = out.get_or_add(key, [0, 0, []])
		kept[0] += 1
		kept[1] += tris
		(kept[2] as Array).append([snappedi(int(mi.get_aabb().size.length()), 1), tris])
	return out
