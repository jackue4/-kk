extends SceneTree
## PF-107 用假房间驱动真实探针，避免依赖断网时机和人工点击重试。
## godot --headless --path 游戏源码 -s res://_tasks/perf/pf107_fail.gd

class Loading extends Node:
	var failed := true
	var target := "city"
	var _note := "模拟下载失败"
	var mode := ""


class Room extends Node:
	signal transition_failed(reason: String)
	var _server_room := true
	var _mobile := true
	var _room_gate: Node
	var _switching := false
	var _room_state := "ready"
	var _room_navigation := true
	var _room_round := 1
	var _level_id := ""
	var level: Node
	var enter_marks := []
	var _map_loading: Loading
	var level_ui: Loading
	var cam: Node
	var capture_mouse := true
	var kind := ""
	var requests := 0

	func _request_room_scene(id: String) -> bool:
		requests += 1
		match kind:
			"reject":
				return false
			"popup":
				_map_loading = level_ui
			"content":
				# 下一帧前到达的信号也必须截住，并且不能把临时下载地址原样写进结果。
				_switching = true
				call_deferred("emit_signal", "transition_failed", "content:https://example.invalid/?secret Error: IndexedDB 超时或被阻塞")
			"cancel":
				transition_failed.emit("cancelled")
			"closed":
				_room_state = "closed"
			"build":
				level = self
				_switching = true
				_level_id = id
				_room_round = 0
			"success":
				level = self
				_level_id = id
		return true

	func _enter_level(id: String) -> void:
		requests += 1
		_map_loading = level_ui
		_map_loading.target = id


# 跳过相机、采样与联网，让失败路径仍经过真实的 _run、_enter 和结束段。
class Probe extends "res://_tasks/sim_test/map_route.gd":
	var events := {}

	func _ready() -> void:
		pass

	func _hub_ready(_limit_s: float) -> bool:
		return true

	func _wait(_sec: float) -> void:
		pass

	func _shot(_tag: String) -> void:
		pass

	func _sample(_secs: float) -> Dictionary:
		return {}

	func _emit(seg: String, d: Dictionary) -> void:
		events[seg] = d

	func _finish() -> void:
		pass


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	# 旧代码会等满几分钟。用独立看门狗让这类退化能够在自检中迅速暴露。
	create_timer(5.0).timeout.connect(func() -> void:
		printerr("PF107_FAIL timeout")
		quit(1))
	var errors := 0
	for kind: String in ["reject", "popup", "content", "cancel", "closed", "build", "solo", "success", "reveal"]:
		var room := Room.new()
		room.kind = "success" if kind == "reveal" else kind
		room._room_gate = room
		room.cam = room
		room._server_room = kind != "solo"
		room.level_ui = Loading.new()
		room.add_child(room.level_ui)
		root.add_child(room)
		var probe := Probe.new()
		probe.m = room
		probe.arg = "city,nyc"
		room.add_child(probe)
		probe.set_process(false)
		var ok := false
		if kind in ["success", "reveal"]:
			probe._room = true
			probe._reveal = kind == "reveal"
			var lv := await probe._enter("city", 0)
			var entry: Dictionary = probe.events.get("city.enter1", {})
			ok = lv == room and entry.get("ok") == true and entry.has("total_ms") and entry.has("black")
		else:
			await probe._run()
			var entry: Dictionary = probe.events.get("city.enter1", {})
			var done: Dictionary = probe.events.get("done", {})
			var reason := str(entry.get("reason", ""))
			ok = probe.events.keys() == ["boot", "hub", "city.enter1", "done"] \
				and entry.get("ok") == false and entry.get("valid") == false and not entry.has("total_ms") \
				and done.get("ok") == false and done.get("valid") == false and not done.has("total_ms") \
				and done.get("failed_seg") == "city.enter1" and done.get("reason") == reason \
				and not reason.is_empty() and not reason.contains("secret") \
				and (kind != "content" or reason.contains("IndexedDB 超时或被阻塞"))
		if not ok or room.requests != 1 or probe._entry or not room.transition_failed.get_connections().is_empty():
			printerr("PF107_FAIL failed ", kind, " requests=", room.requests, " events=", probe.events)
			errors += 1
		room.free()
	print("PF107_FAIL cases=9 errors=", errors)
	quit(1 if errors else 0)
