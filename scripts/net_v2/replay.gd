extends RefCounted
## 只在桌面编辑器的隔离自检中使用。读写的是内存卷，不持有连接、场景单例或账号接口。
## 录制端接收本机步进器的上行原件及桥接下行，回放只交付基线和帧，不能分派任意业务消息。

const DAMAGE := preload("res://scripts/net_v2/damage.gd")
const SYNC := preload("res://scripts/net_v2/sync.gd")
const LIMIT := 8 * 1024 * 1024
const TICKS := 6000
var _frames: Array = []
var _next := 0
var _header := ""
var _hash := ""
var _size := 0
var _expected: Dictionary = {}


func clear() -> void:
	_frames = []
	_next = 0
	_header = ""
	_expected = {}
	_hash = ""
	_size = 0


static func _parse(text: String) -> Dictionary:
	# 破损材料属于正常拒绝路径，不用会向引擎错误日志写入整段原文的快捷解析方法。
	var json := JSON.new()
	if json.parse(text) == OK and json.data is Dictionary:
		return json.data
	return {}


static func _hex(value: String) -> bool:
	for i in value.length():
		var code := value.unicode_at(i)
		if not ((code >= 48 and code <= 57) or (code >= 97 and code <= 102)):
			return false
	return true


static func _match(text: String, expected: Dictionary) -> bool:
	if not OS.has_feature("editor") or OS.has_feature("web") or text.length() > 1024:
		return false
	var m := _parse(text)
	# 期望值必须由测试调用方独立提供，不能从同一份录制里反推版本、等级、座位或轮次。
	if m.size() != 13 or m.get("format") != 2 or m.get("gameId") != "xiuxian-rpg" \
			or m.get("gameVersion") != "0.1.0" or m.get("protocolVersion") != 2 or m.get("tickMs") != 50 \
			or m.get("geometryVersion") != DAMAGE.GEOMETRY_VERSION or m.get("mapId") != "city" \
			or m.get("mapVersion") != DAMAGE.MAP_VERSION or not m.get("dataVersion") is String \
			or m.dataVersion.length() != 16 or not _hex(m.dataVersion):
		return false
	for key in ["mapId", "mapVersion", "dataVersion", "seat", "seed", "level", "recoveryId"]:
		if not m.has(key) or m[key] != expected.get(key):
			return false
	return SYNC._number(m.seat, SYNC.PLAYERS - 1) >= 0 and SYNC._number(m.seed) >= 0 \
		and SYNC._number(m.level, 90) >= 1 and SYNC._number(m.recoveryId) >= 1


static func _checksum(prev: String, tick: int, intent: String, header: String, positions: String) -> String:
	return "\n".join([prev, str(tick), intent, header, positions]).sha256_text()


# 保留原始桥接 JSON，避免不同语言重新排序键或格式化浮点时误判分歧。
func begin_record(manifest: String, expected: Dictionary) -> bool:
	clear()
	if not _match(manifest, expected):
		return false
	_header = manifest
	_hash = manifest.sha256_text()
	_expected = expected.duplicate()
	_size = manifest.length() + 128
	return true


func record(tick: int, packet: PackedByteArray, header: String, positions: PackedFloat32Array) -> bool:
	if _header.is_empty() or tick != _frames.size() or tick > TICKS or packet.size() > 55 \
			or header.length() > 512 * 1024 or positions.size() > SYNC.ACTORS * 4:
		clear()
		return false
	var intent := packet.hex_encode()
	var coords := positions.to_byte_array().hex_encode()
	_hash = _checksum(_hash, tick, intent, header, coords)
	var row := {"tick": tick, "intent": intent, "header": header, "positions": coords, "checksum": _hash}
	_size += JSON.stringify(row).length() + 1
	if _size > LIMIT:
		clear()
		return false
	_frames.append(row)
	return true


func finish_record() -> String:
	# 封卷前复用完整校验，早退或坏包不能导出可播放的前半段。
	if _header.is_empty() or _frames.size() < 2:
		clear()
		return ""
	var seal := (_hash + "\n" + str(_frames.size() - 1)).sha256_text()
	var text := JSON.stringify({"header": _header, "frames": _frames, "seal": seal})
	var ok := open(text, _expected)
	clear()
	return text if ok else ""


static func _input_seq(hex: String, tick: int, round_id: int, previous: int) -> int:
	# 回放不再向服务端提交输入，只对照轮次、输入号、包长和确认进度，拒绝串卷及重放。
	if hex == "":
		return previous
	if tick == 0 or hex.length() < 28 or hex.length() > 110 or hex.length() % 2 or not _hex(hex):
		return -1
	var bytes := hex.hex_decode()
	var seq := bytes.decode_u32(5)
	var action := bytes[9] & ~1
	var extra := 13 if bytes[9] & 1 else 0
	if action not in [0, 2, 4, 8] or bytes.size() != 14 + extra + int({0: 0, 2: 28, 4: 20, 8: 8}[action]) \
			or bytes[0] != 1 or bytes.decode_u32(1) >= tick or seq <= previous or bytes.decode_u32(10) != round_id:
		return -1
	if extra > 0 and (bytes[26] > 9 or not is_finite(bytes.decode_float(14)) \
			or not is_finite(bytes.decode_float(18)) or not is_finite(bytes.decode_float(22))):
		return -1
	return seq


static func _positions(hex: String) -> PackedFloat32Array:
	# 空心跳没有坐标流，直接返回空数组，避免调用解码器读取零字节。
	return PackedFloat32Array() if hex.is_empty() else hex.hex_decode().to_float32_array()


func open(text: String, expected: Dictionary) -> bool:
	clear()
	if text.length() > LIMIT:
		return false
	var tape := _parse(text)
	if tape.size() != 3 or not tape.get("header") is String or not _match(tape.header, expected) \
			or not tape.get("frames") is Array or tape.frames.size() < 2 or tape.frames.size() > TICKS + 1:
		return false
	var checksum: String = tape.header.sha256_text()
	var round_id := int(expected.recoveryId)
	var seq := 0
	# 整卷通过原战斗同步器的代次与时序检查后才开放首帧。这个实例没有信号订阅者，不会写回主场景。
	var sync := SYNC.new()
	for tick in range(tape.frames.size()):
		var row: Variant = tape.frames[tick]
		if not row is Dictionary or row.size() != 5 or row.get("tick") != tick or not row.get("intent") is String \
				or not row.get("header") is String or row.header.length() > 512 * 1024 or not row.get("positions") is String \
				or row.positions.length() > SYNC.ACTORS * 32 or row.positions.length() % 32 or not _hex(row.positions):
			return false
		checksum = _checksum(checksum, tick, row.intent, row.header, row.positions)
		seq = _input_seq(row.intent, tick, round_id, seq)
		if seq < 0 or checksum != row.get("checksum"):
			return false
		var h := _parse(row.header)
		if h.get("recoveryId") != round_id or h.get("lastProcessedInputSeq") != seq or h.get("lastReceivedInputSeq") != seq:
			return false
		var positions := _positions(row.positions)
		for value in positions:
			if not is_finite(value):
				return false
		if tick == 0:
			if h.get("baselineTick") != 0 or h.get("motion") != true or h.get("serverSimulation") != true \
					or not h.get("scene") is Dictionary or h.scene.get("mapId") != "city" \
					or h.scene.get("mapVersion") != DAMAGE.MAP_VERSION or not sync.baseline(h, positions):
				return false
		else:
			if h.get("tick") != tick or h.get("state") != true or not h.get("events") is Array:
				return false
			for event in h.events:
				if not event is Dictionary or SYNC._number(event.get("kind"), SYNC.Event.DEATH) < 1:
					return false
			if not sync.frame(h, positions):
				return false
	if tape.get("seal") != (checksum + "\n" + str(tape.frames.size() - 1)).sha256_text():
		return false
	_frames = tape.frames
	return true


func step(tick: int) -> Dictionary:
	# 只返回独立副本，禁止调用方改写后续帧或取出用于上行的原始意图。
	if not _header.is_empty() or tick != _next or tick >= _frames.size():
		return {}
	var row: Dictionary = _frames[tick]
	_next += 1
	return {"kind": "baseline" if tick == 0 else "frame", "header": _parse(row.header),
		"positions": _positions(row.positions)}
