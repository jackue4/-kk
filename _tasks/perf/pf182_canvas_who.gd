extends RefCounted
## PF-182 诊断：一张画布里谁画的小图元多。逐层把控件藏起来，看主视口的 2D 图元数少了多少，再往多的那边钻下去。
## 兼容渲染器一遍画布装满 2048 个图元就要再开一块 256 KB 的缓冲，而且不回收，所以一页不要超过这个数。
## 跑法：pf182_room.gd 的 ui 段加 `--pf182-who`（同时加 `--pf182-no-page`，让页面直接画在主视口里）


static func run(tree: SceneTree, root: Node, floor_prims := 300, depth := 0) -> void:
	for c: Node in root.get_children():
		var ci := c as CanvasItem
		var cost := 0
		if ci != null:
			if not ci.is_visible_in_tree():
				continue
			var with := await _prims(tree)
			ci.set_block_signals(true)
			RenderingServer.canvas_item_set_visible(ci.get_canvas_item(), false)
			cost = with - await _prims(tree)
			RenderingServer.canvas_item_set_visible(ci.get_canvas_item(), true)
			ci.set_block_signals(false)
			if cost < floor_prims:
				continue
			print("PF182WHO %s%d %s [%s] %s" % ["  ".repeat(depth), cost, c.name, c.get_class(), c.get_script().resource_path.get_file() if c.get_script() else ""])
		if not (c is Viewport) and depth < 14:
			await run(tree, c, floor_prims, depth + 1)


static func _prims(tree: SceneTree) -> int:
	for i in 3:
		await tree.process_frame
	return tree.root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
