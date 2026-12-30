extends RefCounted
## 只接受已通过场景门的本图下行。复原换代时序号可能已追平旧值，必须等同代完整基线再换图层。
const Versions := preload("res://scripts/net_v2/map_geometry_versions.gd")
# 海岸切换后旧几何不可复用，跟随同次生成的地图和几何双版本，拒绝跨版破坏。
const MAP_VERSION := Versions.CITY_MAP
const GEOMETRY_VERSION := Versions.CITY_GEOMETRY
const MAX_U32 := 0xffffffff
const PAGE_BYTES := 864
const MAX_BUFFER := 16 * 1024 * 1024
const SIZES := {1: 18, 2: 18, 3: 18, 4: 11, 5: 8, 6: 18, 7: 22, 16: 7, 17: 5}
const PARAMETERS := {1: [100, 800, 2500], 2: [80, 1800, 4000], 3: [120, 400, 2500], 6: [650, 650, 1200]}

var rid: int
var last_tick := -1
var last_seq := 0
var _minimum: int
var _sink: Object
var _seed := -1
var _base := -1
var _frames := {}
var _bytes := 0
var _ready := false
var _tokyo := false
# 金门保留同样的厘米精度，只有横向坐标和块编号需要宽域。
var _sf := false
var _generation := -1


func _init(round_id: int, baseline_tick: int, sink: Object, tokyo := false, sf := false) -> void:
	_tokyo = tokyo
	_sf = sf
	rid = round_id
	_minimum = baseline_tick
	_sink = sink


# 桌面和网页桥的 JSON 均可能把整数交成浮点。先验范围及整数性，禁止用 int 截断伪造操作号。
static func _uint(v: Variant) -> bool:
	return (v is int or v is float) and v >= 0 and v <= MAX_U32 and int(v) == v


# 引擎解码器会对中间填充和非法字符打印错误。先检查字符表和末尾填充，再交给引擎。
static func _base64(data: String) -> bool:
	var end := data.length()
	if data.ends_with("=="):
		end -= 2
	elif data.ends_with("="):
		end -= 1
	for i in end:
		var c := data.unicode_at(i)
		if not ((65 <= c and c <= 90) or (97 <= c and c <= 122) or (48 <= c and c <= 57) or c == 43 or c == 47):
			return false
	return true


func receive(msg: Dictionary) -> bool:
	var version := Versions.TOKYO_MAP if _tokyo else MAP_VERSION
	var geom := Versions.TOKYO_GEOMETRY if _tokyo else GEOMETRY_VERSION
	if _sf:
		version = Versions.SFGATE_MAP
		geom = Versions.SFGATE_GEOMETRY
	var explicit := msg.has("generation")
	if rid <= 0 or not is_instance_valid(_sink) or msg.size() != (13 if explicit else 12) or msg.get("mapVersion") != version \
			or msg.get("geometryVersion") != geom or not msg.get("full") is bool or not msg.get("data") is String \
			or ((_tokyo or _sf) and not explicit) or not _uint(msg.get("generation", 0)):
		return false
	for k: String in ["recoveryId", "roomSeed", "tick", "base", "previous", "lastSeq", "count", "part"]:
		if not _uint(msg.get(k)):
			return false
	var seed := int(msg.roomSeed)
	var base := int(msg.base)
	var tick := int(msg.tick)
	var prev := int(msg.previous)
	var index := int(msg.part)
	var count := int(msg.count)
	var full := bool(msg.full)
	var data: String = msg.data
	# 新代只能从更晚的整份基线开始，零代与上次已收但尚未拼完的旧代分片均不得混入。
	var generation := int(msg.get("generation", 0))
	if generation < _generation or (generation > _generation and _generation >= 0 and (base <= _base or not full)):
		return false
	if int(msg.recoveryId) != rid or base < _minimum or base < _base or tick <= last_tick or count > 65535 \
			or index >= count or data.length() > PAGE_BYTES * 4 / 3 or data.length() % 4 != 0 \
			or (_seed >= 0 and seed != _seed) or (base > _base and _base >= 0 and not full):
		return false
	if (full and (tick != base or prev != 0)) or (not full and (prev < base or tick <= prev or prev < last_tick)):
		return false
	var frame: Dictionary = _frames.get(tick, {}) if base == _base else {}
	if not frame.is_empty() and (frame.prev != prev or frame.last != int(msg.lastSeq) or frame.count != count \
			or frame.parts.has(index)):
		return false
	if not _base64(data) or (data.is_empty() and (not full or count != 1 or int(msg.lastSeq) != 0)):
		return false
	# 校验字节和记录边界，坏尾项不得让前面的合法爆点进入 DK。
	var raw := Marshalls.base64_to_raw(data) if not data.is_empty() else PackedByteArray()
	if raw.size() > PAGE_BYTES or (not data.is_empty() and (raw.is_empty() or Marshalls.raw_to_base64(raw) != data)):
		return false
	var rows := _decode(raw, tick)
	if rows.is_empty() and not raw.is_empty():
		return false
	if base != _base:
		_frames.clear()
		_bytes = 0
		_base = base
		_generation = generation
		_ready = false
		_seed = seed
	if _bytes + raw.size() > MAX_BUFFER or (frame.is_empty() and _frames.size() >= 1024):
		return false
	if frame.is_empty():
		frame = {"prev": prev, "tick": tick, "full": full, "count": count, "last": int(msg.lastSeq),
			"parts": {}, "byte_count": 0}
		_frames[tick] = frame
	frame.parts[index] = rows
	frame.byte_count += raw.size()
	_bytes += raw.size()
	if frame.parts.size() != count:
		return true
	return _flush()


func _flush() -> bool:
	# 实时差分可先于末片到达。按 previous 而非 seq 拼接，纯瓦砾消退也会推进这一条链。
	while not _frames.is_empty():
		var next: Dictionary = {}
		for f: Dictionary in _frames.values():
			if f.parts.size() == f.count and ((not _ready and f.full) or (_ready and not f.full and f.prev == last_tick)):
				next = f
				break
		if next.is_empty():
			break
		_frames.erase(next.tick)
		_bytes -= int(next.byte_count)
		var batch := _assemble(next)
		if batch.is_empty() or not _sink.call("room_publish", batch):
			return false
		_ready = true
		last_tick = int(next.tick)
		last_seq = int(next.last)
		for t: int in _frames.keys():
			if t <= last_tick or int(_frames[t].prev) < last_tick:
				_bytes -= int(_frames[t].byte_count)
				_frames.erase(t)
	return true


func _assemble(f: Dictionary) -> Dictionary:
	var used := {}
	var blocks := {}
	var cuts := {}
	var falls := {}
	var rubble := {}
	var blasts := []
	var cursor := 0 if f.full else last_seq
	var latest := cursor
	var prev_blast := 0
	for i in int(f.count):
		for row: Array in f.parts[i]:
			var tag := int(row[0])
			if tag == 16 or tag == 17:
				if rubble.has(row[1]) or (tag == 17 and f.full):
					return {}
				rubble[row[1]] = row[2]
				continue
			var seq := int(row[1])
			if seq < 1 or seq > int(f.last):
				return {}
			if tag == 7:
				if falls.has(seq):
					return {}
				falls[seq] = row
				continue
			if used.has(seq) or (not f.full and seq != cursor + 1):
				return {}
			used[seq] = tag
			cursor = seq
			latest = maxi(latest, seq)
			if tag == 4:
				if blocks.has(row[2]):
					return {}
				blocks[row[2]] = row[3]
			elif tag == 5:
				if cuts.has(row[2]):
					return {}
				cuts[row[2]] = row
			else:
				if seq <= prev_blast:
					return {}
				prev_blast = seq
				blasts.append(row)
	if latest != int(f.last) or (f.full and int(f.last) > 0 and blasts.is_empty() and (not _tokyo or cuts.is_empty())):
		return {}
	# 同楼可二次截断。历史快照只含最新断面，旧段的下落不能盖掉更低的新断面。
	for seq: int in falls:
		var fall: Array = falls[seq]
		var cut: Array = cuts.get(fall[2], [])
		if cut.is_empty() or (seq != cut[1] and (not f.full or seq > int(cut[1]))) \
				or (seq == cut[1] and fall[3] != cut[3]):
			return {}
	return {"generation": _generation, "seed": _seed, "full": f.full, "tick": f.tick, "last": f.last,
		"blasts": blasts, "blocks": blocks, "cuts": cuts, "falls": falls, "rubble": rubble}


func _decode(raw: PackedByteArray, tick: int) -> Array:
	var rows := []
	var at := 0
	while at < raw.size():
		var code := int(raw[at])
		# 只有东京的导演切面能带楼脚标志，截断高度由同版环楼表按编号读取。
		var exact := _tokyo and code == (5 | 32)
		# 金门的爆点和受损块采用专属宽域位。其他图及普通切面均不能借该位改变记录长度。
		var wide := (code & 64) != 0
		var tag := 5 if exact else code & ~(8 | 64)
		if not SIZES.has(tag) or wide != (_sf and tag in [1, 2, 3, 4, 6]):
			return []
		var size := int(SIZES[tag]) + ((2 if tag == 4 else 4) if wide else 0)
		if at + size > raw.size():
			return []
		var quiet := (code & 8) != 0
		if quiet and tag not in [1, 2, 3]:
			return []
		var seq := raw.decode_u32(at + 1)
		if tag == 16 or tag == 17:
			var cell := Vector2i(raw.decode_s16(at + 1), raw.decode_s16(at + 3))
			if _sf and not _sink.call("room_heap", cell):
				return []
			if not _sf and (cell.x < -240 or cell.x >= 240 or cell.y < -240 or cell.y >= 240):
				return []
			rows.append([tag, cell, raw.decode_s16(at + 5) * 0.01 if tag == 16 else null])
		elif tag in [4, 5, 7]:
			var b := raw.decode_u16(at + 5)
			var cy := raw.decode_s8(at + ((9 if wide else 8) if tag == 4 else 7))
			if (not _tokyo and not _sf and (cy < -1 or cy > 27)) or not _sink.call("room_layer", b, cy):
				return []
			if tag == 4:
				var key := Vector4i(b, raw.decode_s16(at + 7) if wide else raw.decode_s8(at + 7), cy,
						raw.decode_s16(at + 10) if wide else raw.decode_s8(at + 9))
				var ratio := int(raw[at + size - 1])
				if ratio == 255 or not _sink.call("room_block", key, ratio):
					return []
				rows.append([tag, seq, key, ratio])
			elif tag == 5:
				if exact and not _sink.call("room_base", b, cy):
					return []
				rows.append([tag, seq, b, cy, true] if exact else [tag, seq, b, cy])
			else:
				var start := raw.decode_u32(at + 8)
				var land := raw.decode_u32(at + 12)
				var height := raw.decode_u16(at + 16) / 100.0
				var axis := Vector2(raw.decode_s16(at + 18), raw.decode_s16(at + 20)) / 32767.0
				if start > tick or tick >= land or land - start < 44 or land - start > 100 \
						or height <= 3 or (not _tokyo and not _sf and height > 232) or absf(axis.length() - 1.0) > 0.00005:
					return []
				rows.append([tag, seq, b, cy, start, land, height, axis.normalized()])
		else:
			var p := Vector3(raw.decode_s32(at + 5), raw.decode_s16(at + 9), raw.decode_s32(at + 11)) if wide else Vector3(
					raw.decode_s16(at + 5), raw.decode_s16(at + 7), raw.decode_s16(at + 9))
			p /= 50.0
			# 从记录尾部回读共用段，避免长短坐标错位后把方向读成半径。
			var tail := at + size
			var r := raw.decode_u16(tail - 7)
			var power := raw.decode_u16(tail - 5)
			var dir := Vector3(raw.decode_s8(tail - 3), raw.decode_s8(tail - 2), raw.decode_s8(tail - 1))
			if dir != Vector3.ZERO:
				var twice := dir.abs() * 2.0
				if (twice - Vector3.ONE).max(Vector3.ZERO).length_squared() > 64516.0 or (twice + Vector3.ONE).length_squared() < 64516.0:
					return []
				dir /= 127.0
			var bounds: Array = PARAMETERS[tag]
			if r < int(bounds[0]) or r > int(bounds[1]) or power < 300 or power > int(bounds[2]) \
					or (tag == 6 and power != 1200) or (tag in [3, 6] and dir == Vector3.ZERO) \
					or (dir != Vector3.ZERO and absf(dir.length() - 1.0) > 0.007) \
					or (not _tokyo and not _sf and (p.x < -576 or p.x >= 576 or p.z < -576 or p.z >= 576 \
					or p.y + r * 0.0118 < -8 or p.y - r * 0.0118 > 224)) \
					or ((_tokyo or _sf) and not _sink.call("room_blast", p, r)):
				return []
			rows.append([tag, seq, p, r * 0.01, power * 0.001, dir, quiet])
		at += size
	return rows
