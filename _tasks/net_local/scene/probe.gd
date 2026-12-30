extends Control

signal release_late_builder

const PACK := "map_shibuya"
const EVENT_REMOVE := 1
var _net := preload("res://transport.gd").new()
var _gate := preload("res://scene_gate.gd").new()
var _page: JavaScriptObject
var _id := ""
var _case := ""
var _round := 0
var _self := -1
var _tick := 0
var _seen := {}
var _sampled_round := 0
var _visible := -1
var _late_view: WeakRef
var _failed := false


func _ready() -> void:
	_page = JavaScriptBridge.get_interface("Probe")
	_id = str(_page.call("client"))
	add_child(_gate)
	var world := Node.new()
	add_child(world)
	var lobby := Node.new()
	lobby.set_meta("map", "lobby")
	_gate.configure(_net, Content, world, lobby, _build)
	_gate.received.connect(_packet)
	_gate.transition_failed.connect(_transition_failed)
	_gate.baseline_deferred.connect(func(round_id: int): _event("baseline_deferred", {"pending_round": round_id}))
	if not _net.start():
		_fail("联机桥未启动")


func _process(_delta: float) -> void:
	if _failed:
		return
	var command := str(_page.call("next"))
	if not command.is_empty():
		_command(command)
	if _gate.can_input() and _tick > 0:
		if _round != _sampled_round:
			_sampled_round = _round
			_event("ready")
		if _seen.size() != _visible:
			_visible = _seen.size()
			_event("visible")


func _packet(kind: String, message: Dictionary, positions: PackedFloat32Array) -> void:
	if kind == "baseline":
		_round = int(message.recoveryId)
		_tick = 0
		var self_id := int(message.selfEntityId)
		if _self != -1 and _self != self_id:
			_fail("切图或恢复更换了房间实体")
			return
		_self = self_id
		_seen.clear()
		_apply(positions)
		if not _seen.has(_self) or _net.applied(_round - 1):
			_fail("基线不完整或接受了旧轮次")
			return
		# 探针与正式消费者都在本人坐标实际写入之后才通知场景门。
		_gate.baseline_applied(_round)
	elif kind == "frame":
		_apply(positions)
		for item in message.get("events", []):
			if int(item.get("kind", 0)) == EVENT_REMOVE:
				_seen.erase(int(item.id))
		_tick = int(message.tick)
	elif kind == "state" and message.get("state") == "reconnecting":
		_event("drop")
	elif kind == "error":
		# 仅模拟清缓存断线时允许 SDK 在 close 前发的无错误码瞬态提示。
		if _case == "lost" and message.get("message") == "colyseus undefined: undefined":
			_event("drop_warning")
		else:
			_fail(str(message))


func _apply(positions: PackedFloat32Array) -> void:
	for i in range(0, positions.size(), 4):
		_seen[int(positions[i])] = true


func _build(target: String, pack: String) -> Node:
	if _case == "build_fail":
		return null
	var view := Node.new()
	view.set_meta("map", target)
	if target == "city":
		# 实际打开 PCK 注册的贴图与外置地图文件，内容拿不到时不申请房内切图。
		var texture := Content.load_res(pack, "textures/wm_city_00.webp", "Texture2D") as Texture2D
		if texture == null or Content.file_path(pack, "data/bldg.bin").is_empty():
			view.free()
			return null
		var marker := TextureRect.new()
		marker.texture = texture
		marker.size = Vector2(48, 48)
		view.add_child(marker)
	if _case == "late":
		# 暂存节点已经构建，等待测试在下一轮成功后放出旧回调。
		_late_view = weakref(view)
		_event("late_build")
		await release_late_builder
	return view


func _command(command: String) -> void:
	match command:
		"cancel":
			if not _gate.cancel():
				_fail("当前准备没有取消")
		"finish_late":
			release_late_builder.emit()
			_verify_late.call_deferred()
		"recover":
			if not _net.resync():
				_fail("主动恢复请求未发出")
		"lost":
			_case = "lost"
			if not _gate.recover_content():
				_fail("丢缓存后未重新准备城市")
			else:
				_event("reload_started")
		"return":
			_case = "return"
			if not _gate.request("lobby"):
				_fail("返厅请求未发出")
		"done":
			_gate.shutdown()
			_net.leave()
			_event("left")
			set_process(false)
		_:
			_case = command
			Content.version_case = "old" if command in ["old", "room_timeout"] else ("empty" if command == "empty" else "")
			var budget := 0.25 if command == "timeout" else 60.0
			if not _gate.request("city", budget):
				_fail("未开始准备: " + command)


func _verify_late() -> void:
	if _late_view == null or _late_view.get_ref() != null or _gate.map_id != "city" or Content.refcount(PACK) != 1:
		_fail("过期建场回调修改了当前关卡或未释放暂存节点")
		return
	_event("stale_clean")


func _transition_failed(reason: String) -> void:
	if Content.refcount(PACK) != 0 or _gate.map_id != "lobby":
		_fail("失败后未释放本轮引用或改变原场景: " + reason)
		return
	_event("failed", {"reason": reason})


func _event(kind: String, extra := {}) -> void:
	var row := {"event": kind, "case": _case, "map": _gate.map_id, "round": _round,
		"self": _self, "visible": _seen.size(), "refs": Content.refcount(PACK),
		"input": _gate.can_input()}
	row.merge(extra)
	_page.call("event", JSON.stringify(row))


func _fail(reason: String) -> void:
	if not _failed:
		_failed = true
		_page.call("event", JSON.stringify({"event": "error", "error": _id + " " + reason}))
