extends RefCounted
## 由页面注入官方 SDK 适配器，避免在 GDScript 内维护第二套握手和重连。

signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)

var _bridge: Object
var _callback: JavaScriptObject
var _round := 0
var _combat_enabled := false
var _field_enabled := false      # 野外席位（NET-01）：不收战斗意图，但背包、拾取、转发照样开
var ready := false


func start() -> bool:
	if not OS.has_feature("web") or _bridge != null:
		return false
	_bridge = JavaScriptBridge.get_interface("XiuxianTransport")
	if _bridge == null:
		return false
	# 保持强引用，避免浏览器仍在收包时回调被回收。
	_callback = JavaScriptBridge.create_callback(_receive)
	return bool(_bridge.call("start", _callback))


func _receive(args: Array) -> void:
	if _bridge == null or args.size() != 3:
		return
	var kind := str(args[0])
	var header: Variant = JSON.parse_string(str(args[1]))
	if not header is Dictionary:
		return
	var positions := PackedFloat32Array()
	if kind == "baseline" or kind == "frame":
		# 一次复制完整坐标块，拒绝错位的记录，防止上轮坐标串入当前场景。
		var data := JavaScriptBridge.js_buffer_to_packed_byte_array(args[2])
		if data.size() % 16 != 0:
			return
		positions = data.to_float32_array()
		var rid := int(header.get("recoveryId", 0))
		if kind == "baseline":
			if rid <= _round or positions.size() != int(header.get("entityCount", -1)) * 4:
				return
			_round = rid
			# 本轮基线缺少授权时必须关闭，不能沿用上次切图前的能力。
			_combat_enabled = header.get("combat", false) == true
			_field_enabled = header.get("field", false) == true
		elif rid != _round:
			return
	elif kind == "peers":
		# 别人的位置，每行 16 个小数。上一轮的编号对不上现在的人，直接丢
		var rows := JavaScriptBridge.js_buffer_to_packed_byte_array(args[2])
		if int(header.get("recoveryId", 0)) != _round or rows.size() % 64 != 0:
			return
		positions = rows.to_float32_array()
	elif kind == "state":
		ready = header.get("state") == "ready"
		if not ready:
			_combat_enabled = false
			_field_enabled = false
	received.emit(kind, header, positions)


func applied(round_id: int) -> bool:
	return _bridge != null and round_id == _round and bool(_bridge.call("applied", round_id))


func switch_scene(map_id: String, map_version := "") -> bool:
	if not ready or _bridge == null:
		return false
	# 大厅请求省略版本，避免让服务端把空版本字段当成无效大厅目标。
	if map_id == "lobby":
		return bool(_bridge.call("switchScene", map_id))
	return bool(_bridge.call("switchScene", map_id, map_version))


# 只透传固定的账号意图入口，JS 白名单与服务端都独立校验，不能直写账号快照。
func account_action(intent: Dictionary) -> bool:
	return ready and _bridge != null and bool(_bridge.call("accountAction", JSON.stringify(intent)))


# 只暂存本轮绝对世界坐标，序号和下行确认由共享桥在真正发包时合并。
func stage_motion(round_id: int, sample: int, pos: Vector3, mode: int) -> bool:
	return ready and _bridge != null and round_id == _round \
			and bool(_bridge.call("stageMotion", round_id, sample, pos.x, pos.y, pos.z, mode))


# 由共享桥保留首次成功暂存的意图。只有帧头的 sentCombat 才表示已经分配上行序号。
func stage_combat(round_id: int, sample: int, intent: Dictionary) -> bool:
	return ready and _combat_enabled and _bridge != null and round_id == _round \
			and bool(_bridge.call("stageCombat", round_id, sample, JSON.stringify(intent, "", false, true)))


func resync(map_version: Variant = null) -> bool:
	if _bridge == null:
		return false
	# 涩谷和东京铁塔补包后都能恢复等待中的原座位，不必先等旧轮次进入就绪。
	if map_version != null:
		return map_version is String and bool(_bridge.call("resync", map_version))
	return ready and bool(_bridge.call("resync"))


func leave() -> void:
	if _bridge != null:
		_bridge.call("leave")
	_bridge = null
	_callback = null
	_round = 0
	_combat_enabled = false
	_field_enabled = false
	ready = false


# 背包面板只报操作、位置和看到的修订号，结果等下一份背包。
func bag(rid: int, act: String, index: int, rev: int) -> bool:
	return ready and (_combat_enabled or _field_enabled) and rid == _round and _bridge != null and bool(_bridge.call("bag", rid, act, index, rev))


# 只请求本轮投影里的掉落，成功与否由下次背包和地面增量确认。
func pick(rid: int, id: String) -> bool:
	return ready and (_combat_enabled or _field_enabled) and rid == _round and _bridge != null and bool(_bridge.call("pick", rid, id))


# 野外图的位置、招式和伤害回执。整条 JSON 由 room_net 拼好并限频，桥只核对轮次和长度。
func relay(rid: int, text: String) -> bool:
	return ready and _field_enabled and rid == _round and _bridge != null and bool(_bridge.call("relay", rid, text))


# 野外图的奖励申报，结果走 game:loot。
func claim(rid: int, text: String) -> bool:
	return ready and _field_enabled and rid == _round and _bridge != null and bool(_bridge.call("claim", rid, text))
