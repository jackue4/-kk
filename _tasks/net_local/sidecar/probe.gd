extends SceneTree

# 只驱动桥和服务器视图，隔离工程不会加载游戏的自动加载项或玩家存档。
var _net := preload("res://scripts/net_v2/desktop.gd").new()
var _id := ""
var _version := ""
var _self := -1
var _round := 0
var _phase := 0
var _map := ""
var _frames := 0
var _map_requested := false
var _dropped := false
var _failed := false
var _seen := {}


func _initialize() -> void:
	_boot.call_deferred()


func _boot() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--probe="):
			_id = arg.substr("--probe=".length())
		elif arg.begins_with("--probe-version="):
			_version = arg.substr("--probe-version=".length())
	# Windows 控制台程序可能是外层包装进程，报告实际运行探针的引擎 PID。
	_mark("started", {"enginePid": OS.get_process_id()})
	_net.received.connect(_packet)
	process_frame.connect(_step)
	if (_id != "A" and _id != "B") or _version.is_empty() or not _net.start():
		_fail("未启动原生开发桥")


func _packet(kind: String, meta: Dictionary, positions: PackedFloat32Array) -> void:
	match kind:
		"baseline":
			_round = int(meta.recoveryId)
			var own := int(meta.selfEntityId)
			if _self != -1 and own != _self:
				_fail("切图或恢复更换了座位实体")
				return
			_self = own
			_map = str(meta.scene.mapId)
			_frames = 0
			_seen.clear()
			_apply_positions(positions)
			if not _seen.has(_self) or _net.applied(_round - 1) or not _net.applied(_round) or _net.applied(_round):
				_fail("基线确认或旧轮次拒绝错误")
		"frame":
			_apply_positions(positions)
			for event in meta.events:
				# 房内切图只影响相关视图，大厅同伴应通过服务端移除事件更新。
				if int(event.get("kind", 0)) == 1:
					_seen.erase(int(event.id))
			_frames += 1
		"state":
			if meta.state == "reconnecting":
				_dropped = true
				_mark("drop")
		"game:rejected":
			if _id != "A" or _phase != 2 or _map != "lobby" or _round != 1 or meta.reason != "invalid-map":
				_fail("地图版本拒绝改变了旧视图")
				return
			_mark("invalid_map")
			_phase = 3
			if not _net.switch_scene("city", _version):
				_fail("有效切图未发出")
		"error":
			var message := str(meta.get("message", ""))
			# SDK 会先把 WebSocket ErrorEvent 当错误通知，再以 close 进入 onDrop。
			# 只在主控脚本已触发的城市断线允许这条无错误码提示，恢复仍必须经过原座位与新轮次。
			if _id == "A" and _phase == 4 and _round == 2 and _map == "city" \
					and FileAccess.file_exists("res://drop.flag") and message == "colyseus undefined: undefined":
				_mark("drop_warning", {"message": message})
			else:
				_fail(str(meta))


func _apply_positions(positions: PackedFloat32Array) -> void:
	for i in range(0, positions.size(), 4):
		if not is_finite(positions[i + 1]) or not is_finite(positions[i + 2]) or not is_finite(positions[i + 3]):
			_fail("坐标无效")
			return
		_seen[int(positions[i])] = true


func _step() -> void:
	if _failed or not _net.ready or _frames == 0:
		return
	if _phase == 0:
		_phase = 1
		_mark("ready", {
			"pid": _net.get("_sidecar_pid"),
			"port": FileAccess.get_file_as_string(str(_net.get("_receipt"))).strip_edges().to_int(),
		})
	if _id == "A":
		_process_a()
	else:
		_process_b()


func _process_a() -> void:
	if _phase == 1 and _seen.size() == 2:
		_mark("joined")
		_phase = 2
	elif _phase == 2 and not _map_requested and FileAccess.file_exists("res://switch.flag"):
		# 两端都确认看见同伴后再切图，避免慢启动的一端错过大厅视图。
		_map_requested = true
		if not _net.switch_scene("city", "0000000000000000"):
			_fail("无效版本请求未交给服务端校验")
	elif _phase == 3 and _map == "city" and _round == 2 and _seen.size() == 1:
		_mark("city")
		_phase = 4
	elif _phase == 4 and _dropped and _map == "city" and _round == 3 and _seen.size() == 1:
		_mark("recovered")
		_phase = 5
		if not _net.resync():
			_fail("主动恢复未发出")
	elif _phase == 5 and _map == "city" and _round == 4:
		_mark("resynced")
		_phase = 6
		if not _net.switch_scene("lobby"):
			_fail("返回大厅请求未发出")
	elif _phase == 6 and _map == "lobby" and _round == 5 and _seen.size() == 2:
		_mark("returned")
		_phase = 7
	elif _phase == 7 and FileAccess.file_exists("res://exit.flag"):
		_net.leave()
		_mark("left")
		quit()


func _process_b() -> void:
	if _map != "lobby" or _round != 1 or _dropped:
		_fail("另一端的切图或掉线影响了大厅座位")
		return
	if _phase == 1 and _seen.size() == 2:
		_mark("peer_joined")
		_phase = 2
	elif _phase == 2 and _seen.size() == 1:
		_mark("peer_city")
		_phase = 3
	elif _phase == 3 and _seen.size() == 2:
		_mark("peer_returned")
		_phase = 4
	elif _phase == 4 and _seen.size() == 1:
		_mark("peer_left")
		_phase = 5


func _mark(event: String, extra := {}) -> void:
	var row := {"event": event, "client": _id, "round": _round, "map": _map, "self": _self, "seen": _seen.size()}
	row.merge(extra)
	print("PF45B " + JSON.stringify(row))


func _fail(message: String) -> void:
	if not _failed:
		_failed = true
		_mark("error", {"message": message})
		# 退出时先清理有效桥对象，避免在引擎销毁脚本后再调它的方法。
		if is_instance_valid(_net):
			_net.leave()
		quit.call_deferred(1)
