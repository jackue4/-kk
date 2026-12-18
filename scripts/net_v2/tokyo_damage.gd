extends Node
## 复用东京场景已经建好的楼号、占地与演出网格，不另开单机导演和本地承重结算。
const Damage := preload("res://scripts/net_v2/damage.gd")
const Versions := preload("res://scripts/net_v2/map_geometry_versions.gd")
const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")

# 只覆盖本图本房的地形查询。原高程与碰撞字节数组只读共享，瓦砾由完整分片提交和清除。
class Ground extends "res://scripts/tokyo_tower/tt_data.gd":
	var piles := {}

	func terrain(x: float, z: float) -> float:
		var floor_y := super.terrain(x, z)
		if piles.is_empty():
			return floor_y
		return maxf(floor_y, float(piles.get(Vector2i(floori(x / 4.0), floori(z / 4.0)), -INF)))


var _layer: Variant
var _reader: Damage
var _level: Variant
var _g: Variant
var _tick := 0
var _generation := -1
var _seed := -1
var _seq := 0


func reset(rid: int, tick: int) -> bool:
	_reader = null
	_level = get_parent()
	var content := get_node_or_null("/root/Content")
	if not is_instance_valid(_level) or rid <= 0 or not _level.room_candidate or not _level._room_active or content == null:
		return false
	var desc: Dictionary = content.call("get_desc", "map_tokyo_tower")
	if str(desc.get("map_version", "")) != Versions.TOKYO_MAP or not is_instance_valid(_level.dk):
		return false
	if _layer == null:
		# 只复制字段引用，不改动内容包缓存，原始数组不会在接收器中写入。
		_layer = Ground.new()
		for prop: Dictionary in _level.data.get_property_list():
			if int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				_layer.set(prop.name, _level.data.get(prop.name))
		_level.data = _layer
		_level._tb.data = _layer
	_tick = tick
	_bind()
	_reader = Damage.new(rid, tick, self, true)
	return true


func _bind() -> void:
	# tt_level 的 dx_city_blast 已拒绝本机写入，DK 内部的碎块二次伤害也不能抢在权威差分之前拆楼。
	var dk: Variant = _level.dk
	dk.room_authority = true
	dk.room_tick = _tick
	_g = dk.g


func advance(tick: int) -> void:
	if _reader != null and tick > _tick:
		_tick = tick
		if is_instance_valid(_level.dk):
			_level.dk.room_tick = _tick


func receive(msg: Dictionary, rid: int) -> bool:
	return _reader != null and _reader.rid == rid and _reader.receive(msg)


func room_base(b: int, cy: int) -> bool:
	var ring: Array = _level._tb.ring
	return b >= 1 and b <= ring.size() and floori(float(ring[b - 1].base) / 8.0) == cy


func room_layer(b: int, cy: int) -> bool:
	# 只有第一部件号代表一整栋楼。多高度档共享同一切面，不能按部件最高点独立截断。
	return b > 0 and b < _g.p_bld.size() and _g.p_bld[b] == b and cy >= _g.cy_min and cy <= _g.cy_max and _g.b_top[b] >= cy * 8.0


func room_block(key: Vector4i, ratio: int) -> bool:
	var count := 0
	for i in 4:
		for j in 4:
			var p := int(_g.part_at(key.y * 8 + 2 * i + 1, key.w * 8 + 2 * j + 1))
			if p <= 0 or int(_g.p_bld[p]) != key.x:
				continue
			var lo := maxi(4 * key.z, ceili((float(_g.p_base[p]) - 1.0) / 2.0))
			var hi := mini(4 * key.z + 3, floori((float(_g.p_top[p]) - 1.0) / 2.0))
			count += maxi(0, hi - lo + 1)
	return count > 0 and roundi(roundi(float(ratio * count) / 255.0) * 255.0 / count) == ratio


func room_blast(p: Vector3, r: int) -> bool:
	# 东京核心区域与涩谷尺寸不同，爆炸范围要以本包承重格为准。
	return (p.x >= _g.r_x0 and p.x < _g.r_x0 + _g.r_w and p.z >= _g.r_z0 and p.z < _g.r_z0 + _g.r_h
			and p.y + r * 0.0118 >= _g.cy_min * 8 and p.y - r * 0.0118 <= (_g.cy_max + 1) * 8)


# 两图的部件和楼号规则不同，复原过程由各自场景负责。操作号和演出只消费同一份完整批次。
func _restore_dk() -> void:
	_level.dk_reset()
	_bind()


func room_publish(batch: Dictionary) -> bool:
	var generation := int(batch.generation)
	if generation < _generation or (generation > _generation and not batch.full) or (_seed >= 0 and _seed != int(batch.seed)):
		return false
	if generation == _generation and int(batch.last) < _seq:
		return false
	if generation > _generation:
		if _generation >= 0:
			_restore_dk()
		_generation = generation
		_seed = int(batch.seed)
		_seq = 0
	var dk: Variant = _level.dk
	advance(int(batch.tick))
	if batch.full:
		_layer.piles.clear()
		_g.room_blocks.clear()
		_g.room_cut.resize(_g.b_top.size())
		_g.room_cut.fill(1.0e6)
	for row: Array in batch.blasts:
		if int(row[1]) > _seq:
			var seed_key := 2166136261
			# 与 destructSeed 的两个小端字一致，重连时绝不因表现随机数重算承重。
			for n: int in [_seed, int(row[1])]:
				for shift in range(0, 32, 8):
					seed_key = ((seed_key ^ ((n >> shift) & 255)) * 16777619) & 0xffffffff
			dk.blast(row[2], row[3], row[4], row[5], bool(batch.full) or bool(row[6]), seed_key & 0x3fffffff)
	_g.room_blocks.merge(batch.blocks, true)
	for k: Vector4i in batch.blocks:
		_g.col_dmg[Grid.colk(k.y, k.w)] = true
	for b: int in batch.cuts:
		var row: Array = batch.cuts[b]
		var h := float(_level._tb.ring[b - 1].base) if row.size() == 5 else float(row[3]) * 8.0
		_g.room_cut[b] = h
		# 切面可能没有伴随爆点。落楼网格分帧准备期间，脚底查询必须当步转入房间列。
		for i in range(int(_g.b_rect[b * 4]) >> 3, (int(_g.b_rect[b * 4 + 2]) >> 3) + 1):
			for j in range(int(_g.b_rect[b * 4 + 1]) >> 3, (int(_g.b_rect[b * 4 + 3]) >> 3) + 1):
				_g.col_dmg[Grid.colk(i, j)] = true
		dk.room_cut(b, h, batch.falls.get(row[1], []))
	for cell: Vector2i in batch.rubble:
		if batch.rubble[cell] == null:
			_layer.piles.erase(cell)
		else:
			_layer.piles[cell] = batch.rubble[cell]
	_seq = int(batch.last)
	return true
