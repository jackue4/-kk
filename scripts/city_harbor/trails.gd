extends RefCounted
## 沿街步道。只在加载城市生活时应用烘焙好的节点位移、分段和窄路标记。
## 保留 life.bin 的全部节点号，原活动点、路口灯组和寻路规则继续共用。

const Data := preload("res://scripts/city_machi/mc_data.gd")
const WAIT_COUNT := 12
const NARROW := 128
const CLEARANCE := 0.2


## 栈道、桥头平台这些「比地形高、只有实心盒」的地方：[半米格] → 台面高。_tasks/ow_audit/decks.py 按步道和活动点烘的（SCN-11），行人站到台面上，不再陷在里面。
static func decks(content: Node) -> Dictionary:
	var out := {}
	if content == null:
		return out
	var path := str(content.call("file_path", "map_shibuya", "data/hb_trails.bin"))
	var data := Data.new()
	if path.is_empty() or not data.open(path):
		return out
	if data.has_block("deck.at"):
		var at := data.block("deck.at").to_int32_array()
		var y := data.block("deck.y").to_float32_array()
		for i in y.size():
			out[Vector2i(at[i * 2], at[i * 2 + 1])] = y[i]
	data.close()
	return out


static func apply(content: Node, points: PackedVector2Array, starts: PackedInt32Array,
		dst: PackedInt32Array, kind: PackedByteArray, zone: PackedByteArray, activities: PackedFloat32Array, space: PackedByteArray, seats: PackedByteArray,
		stand: PackedByteArray, groups: PackedByteArray) -> void:
	if content == null:
		return
	var path := str(content.call("file_path", "map_shibuya", "data/hb_trails.bin"))
	if path.is_empty():
		return
	var data := Data.new()
	if not data.open(path):
		return
	var h := data.head
	if int(h.get("revision", 0)) != 1 or int(h.get("nodes", 0)) != points.size() or int(h.get("edges", 0)) != dst.size():
		data.close()
		push_warning("[harbor] 步道索引和本次路网不符，请重烘 hb_trails")
		return
	if int(h.get("spots", 0)) * 7 == activities.size():
		if data.has_block("groups"):
			groups.append_array(data.block("groups"))
		var rest := data.block("rest").to_float32_array()
		for i in range(0, rest.size(), 4):
			var base := int(rest[i]) * 7
			activities[base] = rest[i + 1]
			activities[base + 2] = rest[i + 2]
			activities[base + 6] = rest[i + 3]
	var shift := data.block("shift").to_float32_array()
	var tight := data.block("tight").to_int32_array()
	var turn := data.block("turn").to_int32_array()
	var corner := data.block("corner").to_float32_array()
	if data.has_block("space"):
		var sizes := data.block("space")
		var addresses := data.block("seats")
		var markers := data.block("stand")
		var count := corner.size()/7
		if sizes.size()==dst.size()+count*2 and addresses.size()==(points.size()+count)*2 and int(h.get("holds",0))==WAIT_COUNT and markers.size()%(WAIT_COUNT*2)==0:
			space.append_array(sizes)
			seats.append_array(addresses)
			stand.append_array(markers)
	data.close()
	for i in range(0, shift.size(), 3):
		points[int(shift[i])] = Vector2(shift[i + 1], shift[i + 2])
	for e in tight:
		kind[e] |= NARROW
	for i in range(0, turn.size(), 3):
		dst[turn[i]] = turn[i + 1]
		kind[turn[i]] = turn[i + 2]
	for i in range(0, corner.size(), 7):
		points.append(Vector2(corner[i], corner[i + 1]))
		zone.append(int(corner[i + 2]))
		dst.append(int(corner[i + 3]))
		dst.append(int(corner[i + 4]))
		kind.append(int(corner[i + 5]))
		kind.append(int(corner[i + 6]))
		starts.append(dst.size())
