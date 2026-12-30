extends RefCounted
## PF-184 界面「变了才重画」的对拍，由 pf184_ui.gd 的 `--pf184-same=<存图目录>` 调用。
## 把 3D 画面关掉、每一步按固定的 1/60 秒手动推，走一遍常点的操作，每步存一张图：
##   1. 原地强制全部重画再拍一张，两张差一个像素都算漏画（「漏」那一列应该是 0）；
##   2. 改前改后各跑一遍，同名的图逐像素比（artifacts/pcwin-1226/same.py）。

const DT := 1.0 / 60.0

var dir := ""
var rows: Array = []


static func dir_of() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf184-same="):
			return a.trim_prefix("--pf184-same=")
	return ""


func fajue(tree: SceneTree, page: Control) -> void:
	_begin(tree)
	page.set_process(false)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(page.get("_back") as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	(page.get("stage") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	page.set("_t", 1.0)
	var chain0: Array = (page.get("chain") as Array).duplicate()      # 存档里的诀链，走完要放回去，下一趟才从同一处开始
	var xinfa0: Array = (page.get("xinfa") as Array).duplicate()
	page.set("_lit", _zeros((page.get("_lit") as Array).size()))
	await _step(tree, page, "fj_00", 60, func() -> void: pass)
	page.set("_age", 0.0)
	for i: int in 6:      # 进场：各块依次进来
		await _step(tree, page, "fj_in%d" % i, 9, func() -> void: pass)
	await _step(tree, page, "fj_settled", 60, func() -> void: pass)
	await _step(tree, page, "fj_idle", 20, func() -> void: pass)
	await _step(tree, page, "fj_preset", 1, func() -> void: page.call("_tap_roster", (page.call("_preset_rect", 0) as Rect2).get_center()))
	await _step(tree, page, "fj_preset_mid", 8, func() -> void: pass)
	await _step(tree, page, "fj_preset_end", 80, func() -> void: pass)
	await _step(tree, page, "fj_lit", 6, func() -> void:
		var lit: Array = page.get("_lit")
		lit[0] = 1.0
		lit[1] = 0.8)
	await _step(tree, page, "fj_lit_end", 60, func() -> void: pass)
	await _step(tree, page, "fj_page", 5, func() -> void: page.call("_page_roster", 1))
	await _step(tree, page, "fj_page_end", 60, func() -> void: pass)
	for k: int in [1, 2, 0]:
		await _step(tree, page, "fj_tab%d" % k, 7, func() -> void: _press(page, (page.call("_tab_rect", k) as Rect2).get_center()))
		await _step(tree, page, "fj_tab%d_end" % k, 80, func() -> void: pass)
	# 点托盘里的一枚：诀位满了会抖，没满就装上
	var c: Vector2 = page.call("_tray_c", 2)
	await _step(tree, page, "fj_down", 4, func() -> void: _press(page, c))
	await _step(tree, page, "fj_up", 5, func() -> void: page.call("_release", c))
	await _step(tree, page, "fj_up_end", 90, func() -> void: pass)
	# 从诀位上拖一枚到旁边那格，再拖出去取下
	var s0: Vector2 = page.call("_slot_c", 0)
	var s1: Vector2 = page.call("_slot_c", 1)
	await _step(tree, page, "fj_drag0", 3, func() -> void: _press(page, s0))
	await _step(tree, page, "fj_drag1", 3, func() -> void: _drag(page, (s0 + s1) * 0.5 + Vector2(0.0, -30.0)))
	await _step(tree, page, "fj_drag2", 3, func() -> void: _drag(page, s1))
	await _step(tree, page, "fj_drop", 4, func() -> void: page.call("_release", s1))
	await _step(tree, page, "fj_out0", 3, func() -> void:
		_press(page, s0)
		_drag(page, s0 + Vector2(40.0, -220.0)))
	await _step(tree, page, "fj_out1", 5, func() -> void: page.call("_release", s0 + Vector2(40.0, -220.0)))
	await _step(tree, page, "fj_out_end", 90, func() -> void: pass)
	await _step(tree, page, "fj_xslot", 6, func() -> void: _press(page, page.call("_xslot_c", 0) as Vector2))
	await _step(tree, page, "fj_xslot_end", 80, func() -> void: pass)
	await _step(tree, page, "fj_x_tap", 6, func() -> void:
		page.call("_release", Vector2.ZERO)
		_press(page, page.call("_tray_c", 0) as Vector2))
	await _step(tree, page, "fj_x_tap_end", 80, func() -> void: pass)
	for id: String in (load("res://scripts/fajue/fj_arts.gd") as GDScript).get("ORDER"):
		page.set("_reveal", {"id": id, "t": 0.0})
		break
	await _step(tree, page, "fj_reveal", 30, func() -> void: pass)
	await _step(tree, page, "fj_reveal_end", 200, func() -> void: pass)
	await _step(tree, page, "fj_hide", 8, func() -> void: page.call("_toggle_ui"))
	await _step(tree, page, "fj_hide_end", 40, func() -> void: pass)
	await _step(tree, page, "fj_back", 8, func() -> void: page.call("_toggle_ui"))
	await _step(tree, page, "fj_back_end", 60, func() -> void: pass)
	(page.get("chain") as Array).assign(chain0)
	(page.get("xinfa") as Array).assign(xinfa0)
	page.call("_recompile")
	page.mouse_filter = Control.MOUSE_FILTER_STOP
	page.set_process(true)
	_end(tree)


func garage(tree: SceneTree, page: Node) -> void:
	_begin(tree)
	page.set_process(false)
	(page.get("_ui") as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	(page.get("_view") as Control).modulate = Color.BLACK
	var skins0: Dictionary = (page.get("skins") as Dictionary).duplicate()
	page.set("_hover", "")
	var nop := func() -> void: pass
	await _step(tree, page, "ga_00", 60, nop)
	page.set("_t", 0.0)
	for i: int in 6:
		await _step(tree, page, "ga_in%d" % i, 8, nop)
	await _step(tree, page, "ga_settled", 90, nop)
	for h: String in ["x", "use", "back", "detail", "skin1", "drop", "card_" + str((page.get("ids") as Array)[1]), ""]:
		await _step(tree, page, "ga_hover_" + h, 2, func() -> void: page.set("_hover", h))
	await _step(tree, page, "ga_press", 2, func() -> void: page.set("_press", "use"))
	page.set("_press", "")
	var n := (page.get("ids") as Array).size()
	for i: int in mini(7, n):
		await _step(tree, page, "ga_sel%d" % i, 9, func() -> void: page.call("select", i))
		await _step(tree, page, "ga_sel%d_end" % i, 90, nop)
	await _step(tree, page, "ga_last", 9, func() -> void: page.call("select", n - 1))
	await _step(tree, page, "ga_last_end", 90, nop)
	await _step(tree, page, "ga_buy", 6, func() -> void: page.set("_buy_to", 1))
	await _step(tree, page, "ga_buy_end", 60, nop)
	await _step(tree, page, "ga_buy_hover", 2, func() -> void: page.set("_hover", "buy_no"))
	await _step(tree, page, "ga_buy_no", 5, func() -> void: page.call("tap", "buy_no"))
	page.set("_hover", "")
	await _step(tree, page, "ga_buy_no_end", 60, nop)
	await _step(tree, page, "ga_say", 10, func() -> void: page.call("_say", "对拍用的一句提示"))
	await _step(tree, page, "ga_say_end", 150, nop)
	await _step(tree, page, "ga_first", 90, func() -> void: page.call("select", 0))
	await _step(tree, page, "ga_skin", 3, func() -> void: page.call("set_skin", 1))
	await _step(tree, page, "ga_detail", 6, func() -> void: page.call("tap", "detail"))
	await _step(tree, page, "ga_detail_end", 60, nop)
	await _step(tree, page, "ga_drop", 5, func() -> void: page.call("tap", "drop"))
	await _step(tree, page, "ga_drop_end", 60, nop)
	await _step(tree, page, "ga_drop_hover", 2, func() -> void: page.set("_hover", "opt1"))
	await _step(tree, page, "ga_kind", 6, func() -> void: page.call("tap", "opt1"))
	page.set("_hover", "")
	await _step(tree, page, "ga_kind_end", 120, nop)
	await _step(tree, page, "ga_kind_all", 120, func() -> void: page.call("tap", "opt0"))
	await _step(tree, page, "ga_scroll", 4, func() -> void: page.set("_scroll_to", 260.0))
	await _step(tree, page, "ga_scroll_end", 90, nop)
	page.set("skins", skins0)
	(page.get("_view") as Control).modulate = Color.WHITE
	(page.get("_ui") as Control).mouse_filter = Control.MOUSE_FILTER_STOP
	page.set_process(true)
	_end(tree)


func _zeros(n: int) -> Array:
	var a: Array = []
	a.resize(n)
	a.fill(0.0)
	return a


func _press(page: Control, p: Vector2) -> void:
	page.call("_press", p)


func _drag(page: Control, p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p * float(page.get("_k")) + (page.get("_off") as Vector2)
	page.call("_gui_input", e)


func _begin(tree: SceneTree) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	tree.root.disable_3d = true
	# 大厅的时钟和随机的玩家名每趟不一样，藏掉大厅界面、名字写死
	var m := tree.current_scene
	var net: Variant = m.get("net")
	if is_instance_valid(net):
		(net as Node).set("my_name", "对拍")
	for key: String in ["hub", "hud"]:
		var n: Variant = m.get(key)
		if n is CanvasLayer:
			(n as CanvasLayer).visible = false
		elif n is CanvasItem:
			(n as CanvasItem).visible = false


func _end(tree: SceneTree) -> void:
	tree.root.disable_3d = false
	var bad := 0
	for r: Array in rows:
		if float(r[1]) > 0.0:
			bad += 1
	print("PF184SAME 步数 ", rows.size(), " 漏画 ", bad)


func _step(tree: SceneTree, page: Node, label: String, ticks: int, fn: Callable) -> void:
	fn.call()
	for i: int in ticks:
		page.call("_process", DT)
	var a := await _grab(tree)
	a.save_png(dir.path_join(label + ".png"))
	var d := -1.0
	if page.has_method("_repaint"):
		if page.get("_rev") != null:
			page.set("_rev", int(page.get("_rev")) + 1)
		else:
			(page.get("_seen") as Dictionary).clear()
		page.call("_repaint")
		d = float((await _grab(tree)).compute_image_metrics(a, false)["max"])
	rows.append([label, d])
	if d > 0.0:
		print("PF184SAME 漏 ", label, " ", d)


func _grab(tree: SceneTree) -> Image:
	for i: int in 2:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var im := tree.root.get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im
