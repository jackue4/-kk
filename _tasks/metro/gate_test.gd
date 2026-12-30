extends "res://_tasks/metro/ui_case.gd"
## 公用转场（load_veil.gd）和整页怎么接：斜条扫入、盖严、菱形窗打开，窗开了这一屏才进场。不进大厅，只要几秒。
## 每页连开两次，第二次资源已经热了，也要走转场；再试从备战接着开商店。真从大厅走的在 entry_test.gd。
## 图：_shots/preview/gate_<tag>_<页>.jpg，一格一帧，从点下去排到停稳
## python -I _tasks/metro/run.py _tasks/metro/gate_test.gd [--web] -- --tag=pc [--only=prep,shop,next]

const Gate := preload("res://scripts/entry_gate.gd")
const LoadVeil := preload("res://scripts/load_veil.gd")
const COLS := 5


## 顶替 level_select 和 hud：只有开页要的那几样
class Host extends Control:
	const PAGES := {"prep": "res://scripts/loadout/lo_page.gd", "shop": "res://scripts/shop/sh_page.gd"}
	var page: Control

	func page_of(tab: String) -> String:
		return "shop" if tab.begins_with("shop") else "prep"

	func _open_abode(tab: String) -> void:
		page = (load(str(PAGES[page_of(tab)])) as GDScript).new()
		add_child(page)
		page.call("_set_tab", tab)
		page.connect("closed", func() -> void:
			if str(page.get("next")) != "":
				Gate.open(self, self, str(page.get("next")), page))

	func _mouse_back() -> void:
		pass


var host := Host.new()


func cases() -> void:
	name_ = "gate"
	f.rich()
	need(f.bind(), "假账号没被收下")
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var hall := ColorRect.new()      # 大厅的替身：露出来一眼看得见
	hall.color = Color("3fae5a")
	hall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(hall)
	await secs(0.3)
	for nm: String in ["prep1", "shop1", "shop2", "prep2"]:
		var k := nm.left(4)
		await _open(k, nm, func() -> void: Gate.open(host, host, k))
		if nm != "prep2":
			await shut_page()
			need(not root.disable_3d, nm + " 关了 3D 没恢复")
	await _open("shop", "next", func() -> void: page.call("leave_to", "shop"))
	await shut_page()
	f.unbind()


func _open(k: String, nm: String, act: Callable) -> void:
	var t0 := Time.get_ticks_msec()
	var saw := false                 # 盖过没有
	var early := false               # 还盖着就进场了
	var shots: Array[Image] = []
	var take := not check and (only.is_empty() or nm in only)
	act.call()
	page = null
	var calm := 0
	for i in 600:
		await process_frame
		if take and i % 3 == 0 and shots.size() < 60:
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.resize(480, int(480.0 * float(im.get_height()) / float(im.get_width())), Image.INTERPOLATE_BILINEAR)
			shots.append(im)
		var v: Control = null
		for c in host.get_children():
			if c.get_script() == LoadVeil and not c.is_queued_for_deletion():
				v = c
				saw = saw or bool(c.call("is_covered"))
		if is_instance_valid(host.page) and host.page.get_script() == load(str(Host.PAGES[k])) and float(host.page.get("_closing")) < 0.0:
			page = host.page
			if v != null and v.get_script() == LoadVeil and bool(v.call("covering")) and page.get("_veil") == null and page.is_inside_tree() and i > 1:
				early = true
			calm = calm + 1 if bool(page.call("settled")) and not Gate.busy() else 0
			if calm > 40:
				break
	need(page != null and calm > 40, nm + " 没开成")
	need(saw, nm + " 没走公用转场")
	need(not early, nm + " 还盖着就进场了")
	if page != null:
		await secs(0.6)
		still(nm)
		need(root.disable_3d, nm + " 开着 3D 没停")
	print("[gate] %s %d 毫秒停稳" % [nm, Time.get_ticks_msec() - t0])
	if take and not shots.is_empty():
		var w := shots[0].get_width()
		var h := shots[0].get_height()
		var out := Image.create(w * COLS, h * ceili(shots.size() / float(COLS)), false, shots[0].get_format())
		for i in shots.size():
			out.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % COLS) * w, (i / COLS) * h))
		out.save_jpg("res://_shots/preview/gate_%s_%s.jpg" % [tag, nm], 0.85)
