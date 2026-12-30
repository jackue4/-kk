extends SceneTree
## 进房中途退图：在第 N 帧照 scene_gate._retire_view 的次序先摘出树、再排队释放，然后归还内容票，看有没有脚本报错（跑完由外面查 ERROR）。
## 摘的时机抢在各模块的让帧回调之前，它们会在「人已出树、还没释放」时再醒一次，这正是点取消那一帧的情形。
## --headless -s res://_tasks/perf/bs4s_room_cancel.gd -- --web-tier --touch --pf182-mid [--bs-entry=old] [--at=3,9,20 | --at=1-120] [--slice=14001]
##   --slice：把每帧时长压到这么多微秒（本机比手机快，不压就让不出几帧）；--keep=N：另外完整进出 N 次，看内存有没有留下

const Packs := preload("res://scripts/content/content.gd")


# 遮幕要盖严，否则每帧只交两块楼格，几百帧都走不到分区
class Cover extends Node:
	var _fade := ColorRect.new()
	func set_loading(_s: String) -> void:
		pass


class Stage extends Node3D:
	var level_ui := Cover.new()


func _initialize() -> void:
	_run.call_deferred()


func _arg(k: String, or_else: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.get_slice("=", 1)
	return or_else


func _view() -> Node:
	var script := load("res://scripts/net_v2/city_view.gd") as GDScript
	var slice := int(_arg("slice", "0"))
	if slice > 0:
		var sub := GDScript.new()
		sub.source_code = "extends \"res://scripts/net_v2/city_view.gd\"\nfunc _prepare_room_views(v: PackedStringArray, r: RoomTrain) -> bool:\n\tif build_slice_us > 0:\n\t\tbuild_slice_us = %d\n\treturn await super(v, r)\n" % slice
		sub.reload()
		script = sub
	var view: Node = script.new()
	view.set("mobile", true)
	return view


## 分区开工以后再把各自的每帧时长压小，让帧点一个不漏地都停一次，等于一台慢得多的机器
func _tighten(view: Node) -> void:
	if int(_arg("slice", "0")) <= 0:
		return
	var ext: Object = view.get("ext")
	if ext != null and ext.get("kit") != null:
		ext.get("kit").set("slice_ms", 0.5)
	var co: Object = view.get("coast_view")
	if co != null and int(co.get("_slice")) > 14000:
		co.set("_slice", 14001)
		co.get("_hamacho").set("_slice", 500)
	var mc: Object = view.get("machi_view")
	if mc != null:
		mc.set("_slice", 500)


func _run() -> void:
	var stand := Stage.new()
	root.add_child(stand)
	current_scene = stand
	stand.add_child(stand.level_ui)
	stand.level_ui.add_child(stand.level_ui._fade)
	stand.level_ui._fade.color = Color(0, 0, 0, 1)
	var content := root.get_node("Content")
	var stops := PackedStringArray()
	var at := _arg("at", "2,8,12,18,24,30,36,42,48,54,60,66,72")
	if at.contains("-"):
		for i in range(int(at.get_slice("-", 0)), int(at.get_slice("-", 1)) + 1):
			stops.append(str(i))
	elif at != "0":
		stops = at.split(",")
	for s in stops:
		if not bool(content.call("ensure", Packs.CITY_ROOM)):
			await content.call("wait_ready", Packs.CITY_ROOM)
		var box: Array = [_view()]      # 匿名函数直接抓住节点，释放以后每次进来都要报一声
		var view: Node = box[0]
		stand.add_child(view)
		var done := [false]
		var left := [int(s)]
		# 先接上再开工，这样每帧都排在各模块的让帧回调前面
		var tick := func() -> void:
			if left[0] <= 0:
				return
			var it: Node = box[0]
			_tighten(it)
			left[0] -= 1
			if left[0] > 0:
				return
			var stage := "-"
			for key: String in ["hero_view", "ext", "coast_view", "machi_view", "up"]:
				if is_instance_valid(it.get(key)):
					stage = key
			printerr("CANCEL 第 %s 帧，已建子节点 %d，到 %s%s" % [s, it.get_child_count(), stage, "，已建完" if done[0] else ""])
			stand.remove_child(it)
			it.queue_free()
			content.call("release", Packs.CITY_ROOM)
		process_frame.connect(tick)
		var go := func() -> void:
			await (box[0] as Node).call("prepare_view")
			done[0] = true
		go.call()
		while left[0] > 0:
			await process_frame
		for i in 5:
			await process_frame
		process_frame.disconnect(tick)
		if done[0]:
			break
	for i in int(_arg("keep", "0")):
		if not bool(content.call("ensure", Packs.CITY_ROOM)):
			await content.call("wait_ready", Packs.CITY_ROOM)
		var view := _view()
		stand.add_child(view)
		var ok: bool = await view.call("prepare_view")
		var full := OS.get_static_memory_usage()
		stand.remove_child(view)
		view.queue_free()
		content.call("release", Packs.CITY_ROOM)
		view = null
		for q in 10:
			await process_frame
		print("KEEP 第 %d 次 ok=%s 建好时 %.1f MB（到此最高 %.1f），离开后 %.1f MB，对象 %d，资源 %d，孤儿 %d" % [i + 1, ok, full / 1048576.0, OS.get_static_memory_peak_usage() / 1048576.0, OS.get_static_memory_usage() / 1048576.0,
				Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	print("CANCEL 完成")
	quit()
