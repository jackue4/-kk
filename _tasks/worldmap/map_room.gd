extends SceneTree
## 联机房间里的小地图和世界地图：底图在载入页底下就解好了、撤离阵上了图、能开能关。
## 先在 服务端/xiuxian-server 下开一份自己的本机服：
##   node --import tsx ../../游戏源码/_tasks/net_local/play_server.mjs --port=2633 --store=map-probe
## 再跑：python _tasks/trailer/run_hidden.py . <日志> --resolution 1600x900 --rendering-method gl_compatibility -s res://_tasks/worldmap/map_room.gd -- --xiuxian-desktop --server=http://127.0.0.1:2633 --debug-player=mapA --at=nyc [--touch]
## 每行 MAPROOM 过 / 错，图在 _shots/preview/map_room_<关卡>_*.jpg

const Store := preload("res://scripts/worldmap/map_store.gd")
const Marks := preload("res://scripts/worldmap/map_markers.gd")
const LIMIT := 100.0

var _bad := 0
var _good := 0
var _id := "city"


func _initialize() -> void:
	create_timer(LIMIT, true, false, true).timeout.connect(func() -> void:
		print("MAPROOM 错 超过 %d 秒" % int(LIMIT))
		quit(2))
	_run.call_deferred()


func _ok(good: bool, what: String) -> void:
	print("MAPROOM ", "过 " if good else "错 ", what)
	_good += 1 if good else 0
	_bad += 0 if good else 1


func _secs(t: float) -> void:
	await create_timer(t, true, false, true).timeout


func _snap(what: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(ProjectSettings.globalize_path("res://_shots/preview/map_room_%s_%s.jpg" % [_id, what]), 0.88)


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			_id = a.trim_prefix("--at=")
	print("MAPROOM 探索存档 ", Store.path())
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	var end := Time.get_ticks_msec() + 80000
	while Time.get_ticks_msec() < end:
		await _secs(0.5)
		if current_scene != null and current_scene.has_method("enter_from_gate") and current_scene.call("enter_from_gate", _id):
			break
	var m := current_scene
	var lm: Node = null
	while Time.get_ticks_msec() < end:
		await process_frame
		var v: Variant = m.get("hud").get("_lvmap") if is_instance_valid(m.get("hud")) else null
		if is_instance_valid(v) and is_instance_valid(v.get("map")):
			lm = v
			break
	if lm == null:
		_ok(false, "进了房间、小地图出来了")
		quit(1)
		return
	var h: Node = lm.get("map").get("host")
	var covered := is_instance_valid(m.get("_map_loading"))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() < end and not h.get("sheet").ready:
		await process_frame
	_ok(h.get("sheet").ready and h.get("level_id") == _id, "底图是这张图的（%s，%d 片）" % [h.get("level_id"), h.get("sheet").tiles.size()])
	_ok(float(h.get("load_max")) < 12000.0, "切片在载入页底下解好了：小地图取的时候最长一步 %.1f 毫秒，共 %d 毫秒，那时载入页%s" % [float(h.get("load_max")) / 1000.0, Time.get_ticks_msec() - t0, "还盖着" if covered else "已揭"])
	while Time.get_ticks_msec() < end and not bool(h.call("can_open")):
		await _secs(0.2)
	await _secs(4.0)
	var ex: Array = lm.get("_extracts")
	if _id == "nyc":      # 纽约房间是观光图，服务端不发撤离阵
		_ok(ex.is_empty(), "没有撤离阵的图不写")
	else:
		_ok(not ex.is_empty(), "房间给的撤离阵进了小地图（%d 座）" % ex.size())
	var me: Vector3 = (m.get("player") as Node3D).global_position
	var b := Marks.Batch.new()
	var got := Marks.collect(b, Rect2(-20000, -20000, 40000, 40000), false, me, func(_p: Vector2) -> bool: return true)
	var n := got.filter(func(k: Marks.Mark) -> bool: return k.type == "extract").size()
	_ok(n == ex.size(), "世界地图上一座不少（%d）" % n)
	var inside := ex.filter(func(e: Dictionary) -> bool: return (h.get("sheet").rect as Rect2).has_point(Vector2(e.pos.x, e.pos.z))).size()
	_ok(inside == ex.size(), "都落在底图范围里（%d）" % inside)
	_ok(str(lm.get("map").get("_chip_txt")).begins_with("撤离点") != ex.is_empty(), "小地图下面写着最近的撤离点：" + str(lm.get("map").get("_chip_txt")))
	_ok(int(h.get("explore").opened) > 0, "脚下开了 %d 格" % int(h.get("explore").opened))
	await _snap("hud")
	h.call("open_world")
	await _secs(3.6)
	_ok(is_instance_valid(h.get("page")) and h.get("page").showing, "世界地图开着")
	await _snap("world")
	h.get("page").call("shut")
	await _secs(0.6)
	_ok(not h.get("page").showing and m.get("level") != null, "关掉回到房间")
	print("MAPROOM %s 完：过 %d，错 %d" % [_id, _good, _bad])
	quit(0 if _bad == 0 else 1)
