extends Node
## PF-182 界面绘制次数归因。map_route.gd 加 `--mr-ui` 时在大厅和近处机位各跑一次。
## 做法：逐个把画布节点整棵藏掉（只告诉渲染服务器，节点自己的 visible 不动），看界面绘制次数少了几次。少两次以上的再往下拆一层。


static func run(tree: SceneTree) -> Dictionary:
	var probe: Node = (load("res://_tasks/sim_test/pf182_ui.gd") as GDScript).new()
	probe.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(probe)
	var out: Dictionary = await probe.call("_scan", tree.root)
	probe.free()
	return out


func _count() -> int:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return RenderingServer.viewport_get_render_info(get_tree().root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)


func _tops(n: Node, out: Array) -> void:
	if n is SubViewport:
		return
	if n is CanvasItem:
		if (n as CanvasItem).is_visible_in_tree():
			out.append(n)
		return
	if n is CanvasLayer and not (n as CanvasLayer).visible:
		return
	for c in n.get_children():
		_tops(c, out)


func _scan(root: Node) -> Dictionary:
	var rows: Array = []
	var tops: Array = []
	_tops(root, tops)
	var whole: int = await _count()
	var todo: Array = tops.map(func(n: Node) -> Array: return [n, 0])
	while not todo.is_empty():
		var row: Array = todo.pop_front()
		var n: CanvasItem = row[0] if is_instance_valid(row[0]) else null
		if n == null or not n.is_visible_in_tree():
			continue
		var a: int = await _count()
		RenderingServer.canvas_item_set_visible(n.get_canvas_item(), false)
		var b: int = await _count()
		if is_instance_valid(n):
			RenderingServer.canvas_item_set_visible(n.get_canvas_item(), n.visible)
			var cost := a - b
			if cost > 0:
				var sc := n.get_script() as Script
				rows.append([cost, row[1], str(n.get_path()).trim_prefix("/root/"), sc.resource_path.get_file() if sc != null else n.get_class()])
			if cost >= 2:
				for c in n.get_children():
					if c is CanvasItem and (c as CanvasItem).is_visible_in_tree():
						todo.append([c, int(row[1]) + 1])
	return {"whole": whole, "rows": rows}
