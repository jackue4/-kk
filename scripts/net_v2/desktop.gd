extends RefCounted
## 原生开发实例复用与 Web 相同的桥事件，桌面脚本只负责本机传输和进程归属。

signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)

const WORKER := "res://_tasks/net_local/sidecar/serve.mjs"
const MAX_PACKET := 256 * 1024
# 电脑很忙时侧车光启动就能花几十秒。进程真退了会马上报错，不靠这个时限
const START_TIMEOUT_MS := 60000
const PACKETS_PER_FRAME := 16

var ready := false
var _tree: SceneTree
var _socket: WebSocketPeer
var _sidecar_pid := -1
var _receipt := ""
var _token := ""
var _deadline := 0
var _round := 0
var _awaiting := 0
var _combat_enabled := false
var _field_enabled := false      # 野外席位（NET-01）：不收战斗意图，但背包、拾取、转发照样开
var _combat_waiting := 0
# 桌面侧车比引擎先收到世界步，显示已久的帧可能在下一次轮询时错过合包。
var _received_usec := -1
var _last_combat := 0
var _switching := false


func start() -> bool:
	var args := OS.get_cmdline_user_args()
	# 源码编辑器的明确开关才可起子进程，导出模板或 Web 即使收到同一参数也不会启用。
	if _sidecar_pid != -1 or OS.has_feature("web") or not OS.has_feature("editor") \
			or Engine.is_editor_hint() or not args.has("--xiuxian-desktop") or not FileAccess.file_exists(WORKER):
		return false
	_tree = Engine.get_main_loop() as SceneTree
	if _tree == null:
		return false
	_token = Crypto.new().generate_random_bytes(16).hex_encode()
	if _token.length() != 32:
		return false
	_receipt = OS.get_temp_dir().path_join("xiuxian-sidecar-%s.port" % _token)
	var node := OS.get_environment("XIUXIAN_SIDECAR_NODE")
	var worker_args := PackedStringArray([
		ProjectSettings.globalize_path(WORKER),
		"--owner=%d" % OS.get_process_id(),
		"--receipt=" + _receipt,
		"--token=" + _token,
		"--server=" + _argument(args, "--server=", "http://127.0.0.1:2567"),
		"--room=" + _argument(args, "--room-id="),
		"--mode=" + _argument(args, "--mode=", "default"),
		"--player=" + _argument(args, "--debug-player="),
	])
	# 由本实例持有子进程，同一调试服的其他实例不会共用侧车或相互清理。
	_sidecar_pid = OS.create_process(node if not node.is_empty() else "node", worker_args)
	if _sidecar_pid == -1:
		leave()
		return false
	_deadline = Time.get_ticks_msec() + START_TIMEOUT_MS
	_tree.process_frame.connect(_poll)
	return true


func _argument(args: PackedStringArray, prefix: String, fallback := "") -> String:
	for arg in args:
		if arg.begins_with(prefix):
			return arg.substr(prefix.length())
	return fallback


func _poll() -> void:
	# 同一帧的信号可能已排入调用列表，主动离开后忽略最后一次回调。
	if _sidecar_pid < 1:
		return
	if _socket == null:
		if not OS.is_process_running(_sidecar_pid):
			_fail("桌面侧车未启动，请检查 Node、依赖与回环服参数")
			return
		if FileAccess.file_exists(_receipt):
			var value := FileAccess.get_file_as_string(_receipt).strip_edges()
			if value.is_valid_int() and value.to_int() > 0 and value.to_int() <= 65535:
				_socket = WebSocketPeer.new()
				_socket.inbound_buffer_size = MAX_PACKET * 2
				_socket.max_queued_packets = 64
				if _socket.connect_to_url("ws://127.0.0.1:%s/%s" % [value, _token]) != OK:
					_fail("无法连接桌面侧车")
					return
	if _socket == null:
		if Time.get_ticks_msec() >= _deadline:
			_fail("等待桌面侧车端口超时")
		return
	_socket.poll()
	var state := _socket.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED:
		_fail("桌面侧车连接已关闭")
		return
	if state != WebSocketPeer.STATE_OPEN:
		if Time.get_ticks_msec() >= _deadline:
			_fail("桌面侧车握手超时")
		return
	# 限制单帧搬运工作，防止暂停调试后积压的消息卡住引擎。
	for i in range(PACKETS_PER_FRAME):
		if _socket == null or _socket.get_available_packet_count() == 0:
			return
		var packet := _socket.get_packet()
		if _socket.was_string_packet() or not _receive(packet):
			_fail("桌面侧车数据包无效")
			return


func _receive(packet: PackedByteArray) -> bool:
	if packet.size() < 4 or packet.size() > MAX_PACKET:
		return false
	var length := packet.decode_u32(0)
	var offset := 4 + length
	if length == 0 or offset > packet.size():
		return false
	var envelope: Variant = JSON.parse_string(packet.slice(4, offset).get_string_from_utf8())
	if not envelope is Dictionary or not envelope.get("kind") is String or not envelope.get("header") is Dictionary:
		return false
	var kind: String = envelope.kind
	var header: Dictionary = envelope.header
	var positions := PackedFloat32Array()
	if kind == "baseline" or kind == "frame":
		if (packet.size() - offset) % 16 != 0:
			return false
		var round_id := int(header.get("recoveryId", 0))
		if kind == "baseline":
			# 跳过迟到轮次，避免旧场景确认打开新场景的输入。
			if round_id <= _round:
				return true
			if packet.size() - offset != int(header.get("entityCount", -1)) * 16:
				return false
			_round = round_id
			_awaiting = round_id
			# 旧轮次未兑现的操作不可在新场景自动重报。
			_combat_enabled = header.get("combat", false) == true
			_field_enabled = header.get("field", false) == true
			_combat_waiting = 0
			_last_combat = 0
			_switching = false
		elif round_id != _round:
			return true
		elif _combat_waiting > 0:
			var sent: Variant = header.get("sentCombat")
			if sent is Dictionary and int(sent.get("sample", 0)) == _combat_waiting:
				_last_combat = _combat_waiting
				_combat_waiting = 0
		if kind == "baseline" or header.get("state") == true:
			_received_usec = Time.get_ticks_usec()
		positions = packet.slice(offset).to_float32_array()
	elif kind == "peers":
		# 别人的位置，每行 16 个小数。上一轮的编号对不上现在的人，直接丢
		if (packet.size() - offset) % 64 != 0:
			return false
		if int(header.get("recoveryId", 0)) != _round:
			return true
		positions = packet.slice(offset).to_float32_array()
	elif packet.size() != offset:
		return false
	elif kind == "state":
		ready = header.get("state") == "ready"
		if not ready:
			_awaiting = 0
			_combat_enabled = false
			_field_enabled = false
			_combat_waiting = 0
			_switching = false
	elif kind == "combatRejected":
		# 侧车异步拒绝时只清当前请求，迟到的回复不能解锁下一次按键。
		if int(header.get("recoveryId", 0)) != _round or int(header.get("sample", 0)) != _combat_waiting:
			return true
		_combat_waiting = 0
	elif kind == "game:rejected":
		_switching = false
	received.emit(kind, header, positions)
	return true


func applied(round_id: int) -> bool:
	if _awaiting == 0 or round_id != _awaiting or not _send({"op": "applied", "round": round_id}):
		return false
	_awaiting = 0
	return true


func switch_scene(map_id: String, map_version := "") -> bool:
	# 东京铁塔和涩谷均随切图意图发送包版本，桌面与 Web 由同一房间校验。
	# 纽约与其他地图共用桥和房间，桌面端不能因白名单漏项回退本机。
	# 旧金山也须走同一场景门，不能绕开下载校验和房间授权。
	if not ready or map_id not in ["lobby", "city", "tokyo_tower", "nyc", "sfgate"]:
		return false
	var request := {"op": "scene", "mapId": map_id}
	if map_id != "lobby":
		request["mapVersion"] = map_version
	if not _send(request):
		return false
	# 已提交切图后等待权威基线或拒绝，不允许下个场景复用待发战斗意图。
	_switching = true
	_combat_waiting = 0
	return true


# 侧车只识别固定账号入口，仍由共享白名单检查意图，不能直传任意游戏消息。
func account_action(intent: Dictionary) -> bool:
	return ready and _send({"op": "account", "intent": intent})


# 本机只把待发采样交给侧车；游戏服仍收到一条与确认合并的二进制输入。
func stage_motion(round_id: int, sample: int, pos: Vector3, mode: int) -> bool:
	return ready and round_id == _round and _awaiting == 0 and _send({"op": "motion", "round": round_id,
		"sample": sample, "x": pos.x, "y": pos.y, "z": pos.z, "mode": mode})


# 只在刚收到状态的短时间内取新按键。原有一帧一包，留足侧车转交时间，不补发旧意图。
func wait_for_combat_frame() -> bool:
	return _received_usec < 0 or Time.get_ticks_usec() - _received_usec > 12000


# 侧车异步收包，本机也保留一个等待位，防止下一次按键覆盖尚未送出的意图。
func stage_combat(round_id: int, sample: int, intent: Dictionary) -> bool:
	if not ready or not _combat_enabled or _switching or round_id != _round or _awaiting != 0 \
			or _combat_waiting != 0 or sample <= _last_combat or sample > 0xffffffff:
		return false
	var command := JSON.stringify({"op": "combat", "round": round_id, "sample": sample, "intent": intent}, "", false, true)
	if command.to_utf8_buffer().size() > 512 or _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	if _socket.send_text(command) != OK:
		return false
	_combat_waiting = sample
	return true


func resync(map_version: Variant = null) -> bool:
	# 侧车沿用原字段，交由共享连接按权威场景匹配涩谷或东京铁塔。
	if map_version != null:
		return map_version is String and _send({"op": "resync", "cityVersion": map_version})
	return ready and _send({"op": "resync"})


func _send(request: Dictionary) -> bool:
	return _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN \
		and _socket.send_text(JSON.stringify(request)) == OK


func _fail(message: String) -> void:
	leave()
	received.emit("state", {"state": "closed"}, PackedFloat32Array())
	received.emit("error", {"message": message}, PackedFloat32Array())


func leave() -> void:
	# 先让当前实例失效，防止同帧已排队的回调或重复退出再次关闭连接。
	var pid := _sidecar_pid
	var socket := _socket
	var receipt := _receipt
	_sidecar_pid = -1
	_socket = null
	_receipt = ""
	_token = ""
	_round = 0
	_awaiting = 0
	_combat_enabled = false
	_field_enabled = false
	_combat_waiting = 0
	_last_combat = 0
	_switching = false
	ready = false
	if is_instance_valid(_tree) and _tree.process_frame.is_connected(_poll):
		_tree.process_frame.disconnect(_poll)
	_tree = null
	if socket != null:
		if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
			socket.send_text(JSON.stringify({"op": "leave"}))
		socket.close()
	elif pid > 0 and OS.is_process_running(pid):
		# 在端口公布前主动取消时尚无连接可通知，直接结束本实例尚未入房的子进程。
		OS.kill(pid)
	if not receipt.is_empty() and FileAccess.file_exists(receipt):
		DirAccess.remove_absolute(receipt)


# 背包面板只报操作、位置和看到的修订号，结果等下一份背包。
func bag(rid: int, act: String, index: int, rev: int) -> bool:
	return ready and (_combat_enabled or _field_enabled) and rid == _round and _send({"op": "bag", "round": rid, "act": act, "index": index, "rev": rev})


# 只请求本轮投影里的掉落，成功与否由下次背包和地面增量确认。
func pick(rid: int, id: String) -> bool:
	return ready and (_combat_enabled or _field_enabled) and rid == _round and _send({"op": "pick", "round": rid, "dropId": id})


# 野外图的位置、招式和伤害回执。整条 JSON 由 room_net 拼好并限频，侧车只核对轮次和长度。
func relay(rid: int, text: String) -> bool:
	return ready and _field_enabled and not _switching and rid == _round and _awaiting == 0 and _send({"op": "relay", "round": rid, "body": text})


# 野外图的奖励申报，结果走 game:loot。
func claim(rid: int, text: String) -> bool:
	return ready and _field_enabled and not _switching and rid == _round and _awaiting == 0 and _send({"op": "claim", "round": rid, "body": text})
