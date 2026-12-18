extends SceneTree
## 对照房间的全量修订包，在正式手机档实桥上核对缺口、脚底、车辆、换轮和复原。

const View := preload("res://scripts/net_v2/sf_terrain_view.gd")
var _view: View
var _version := ""
var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_bad += 1
		printerr("PF42 SF FAIL ", reason)


func _push(rid: int, tick: int, rev: int, armed: bool, rows: Array, dead := [], hidden := [], version := "") -> void:
	_view.receive({"recoveryId": rid, "tick": tick, "sf": {
		"revision": rev, "armed": armed, "changes": rows, "dead": dead, "hidden": hidden, "round": 1,
		"timeline": {"tick": tick, "mapVersion": _version if version == "" else version, "phase": "OPEN" if armed else "COOL"}}})


func _run() -> void:
	var content := root.get_node("Content")
	content.call("ensure", "map_sfgate")
	if not await content.call("wait_ready", "map_sfgate"):
		quit(1)
		return
	_version = str(content.call("get_desc", "map_sfgate").map_version)
	# 复用正式进图的只读建桥顺序，避免离线关卡先挂上本地破坏逻辑。
	var scene := Node3D.new()
	root.add_child(scene)
	scene.set_script(load("res://scripts/sfgate/sf_level.gd"))
	scene.set_process(false)
	scene.set_physics_process(false)
	var data := preload("res://scripts/content/level_pack.gd").prepare(content, "map_sfgate")
	scene.set("data", data)
	var bridge := preload("res://scripts/sfgate/sf_bridge.gd").new()
	scene.add_child(bridge)
	scene.set("bridge", bridge)
	bridge.mobile = true
	bridge.build(data)
	_view = View.new()
	scene.add_child(_view)
	_view.setup(scene, _version)
	_view.reset(7)
	_push(7, 90, 1, true, [], [], [], "unknown")
	_check(_view._deck == null, "不同图包不能开桥")
	_push(7, 91, 1, true, [])
	var deck := _view._deck
	_check(deck.armed and not deck.is_processing(), "活动中进场应直接换桥且不跑本地倒计时")
	var cell_id := -1
	var box := -1
	for i in deck.cells.size():
		var cell: Dictionary = deck.cells[i]
		if not cell["void"] and not cell.boxes.is_empty():
			cell_id = i
			box = cell.boxes[0]
			break
	var width := float(data.get("bhx")[box])
	var parts: Array = bridge.wreck.get("brk")
	var prop := -1
	var hull := -1
	for i in parts.size():
		if not parts[i][1].is_empty():
			prop = i + 1
			hull = parts[i][1][0]
			break
	var original := float(data.get("bhx")[hull])
	_check(width > 0.0 and original > 0.0, "原桥和车辆应有承重盒")
	var gone := [{"id": cell_id, "state": "gone"}]
	_push(7, 95, 2, true, gone, [prop], [hull])
	_check(data.get("bhx")[box] < 0.0 and data.get("bhx")[hull] < 0.0, "断桥与车辆须同时失去碰撞")
	_check(_view._mask.get_pixel(prop & 255, prop >> 8).r == 1.0, "破损车辆仍显示")
	_view.reset(8)
	_push(7, 120, 4, false, [])
	_push(8, 100, 2, true, gone, [prop], [hull])
	_push(8, 99, 3, false, [])
	_check(deck.armed and data.get("bhx")[box] < 0.0, "旧轮或迟到包误复原")
	var m: Vector2 = deck.cells[cell_id].mid
	var row := {"id": cell_id, "state": "float", "since": 100, "end": 120, "s": deck.s0 + m.x,
			"u": m.y, "y": 99.0, "yaw": 0.2, "settled": false}
	_push(8, 104, 3, true, [row], [prop], [hull])
	# 故意让本地显示时间先走完，仍须等待落稳包才能创建平台。
	_view._process(2.0)
	_check(deck.cells[cell_id].fbox.is_empty(), "未落稳的浮台不应可站")
	row.settled = true
	_push(8, 120, 4, true, [row], [prop], [hull])
	_check(not deck.cells[cell_id].fbox.is_empty(), "落稳后缺脚底")
	_push(8, 124, 5, false, [])
	_check(not deck.armed and data.get("bhx")[hull] == original and deck.cells[cell_id].fbox.is_empty(), "战损或浮台复原错误")
	_check(_view._mask.get_pixel(prop & 255, prop >> 8).r == 0.0, "整件复原后仍被隐藏")
	# 再走一次按时收到的预警和坠落，覆盖中途加入时直接隐去旧块以外的路径。
	_push(8, 128, 6, true, [{"id": cell_id, "state": "crack", "fallTick": 135, "push": 2.0}])
	_view._process(1.0)
	_check(data.get("bhx")[box] == width, "预警提前拆桥")
	_push(8, 135, 7, true, [{"id": cell_id, "state": "fall", "push": 2.0}])
	_check(data.get("bhx")[box] < 0.0, "权威坠落后仍可站")
	_push(8, 136, 8, false, [])
	_check(scene.get("brk") == null and scene.get("dk") == null and scene.get("raid") == null, "意外挂入单机逻辑")
	print("PF42 SF TERRAIN ", _version, " cell=", cell_id, " prop=", prop, " errors=", _bad)
	scene.free()
	content.call("release", "map_sfgate")
	quit(0 if _bad == 0 else 1)
