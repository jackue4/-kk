extends "res://scripts/net_v2/tokyo_damage.gd"
## 只复用房间分片发布、爆破演出和承重格心校验。金门的稀疏部件与楼号都从本图安装。

class SeaGround extends "res://scripts/sfgate/sf_data.gd":
	var piles := {}

	func height(x: float, z: float) -> float:
		var y := super.height(x, z)
		if piles.is_empty():
			return y
		return maxf(y, float(piles.get(Vector2i(floori(x / 4.0), floori(z / 4.0)), -INF)))


# 场景预备时仅共享原包字段，瓦砾与后续战损只写本图。桥面和护瞳晶不能各自持有一份盒表。
static func ground_layer(prepared: RefCounted) -> RefCounted:
	var layer := SeaGround.new()
	for prop: Dictionary in prepared.get_property_list():
		if int(prop.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			layer.set(prop.name, prepared.get(prop.name))
	return layer


func reset(rid: int, tick: int) -> bool:
	_reader = null
	var view := get_parent()
	var content := get_node_or_null("/root/Content")
	if not is_instance_valid(view) or rid <= 0 or not view.get("_room_active") or content == null:
		return false
	var desc: Dictionary = content.call("get_desc", "map_sfgate")
	_level = view.get("_scene")
	if str(desc.get("map_version", "")) != Versions.SFGATE_MAP or not is_instance_valid(_level):
		return false
	_layer = _level.data
	if not _layer is SeaGround or _level.brk != null:
		return false
	_tick = tick
	if is_instance_valid(_level.dk):
		_bind()
	_reader = Damage.new(rid, tick, self, false, true)
	return true


# 进图默认不展开楼池，首个需要校验的非空操作才加载作者烘好的稀疏表，房间权威禁止本地补炸。
func _prepare() -> bool:
	if _g != null:
		return true
	_level.call("_build_dk")
	if not is_instance_valid(_level.dk):
		return false
	_bind()
	return _g.tiled


func _restore_dk() -> void:
	if _g == null:
		return
	# 只在全城换代重建；渊瞳的局部桥面复原不能清掉两岸楼况。
	var old: Node = _level.dk
	for e: Array in old.get("_intact"):
		if is_instance_valid(e[0]):
			(e[0] as MeshInstance3D).material_override = e[1]
	old.set_process(false)
	_level.remove_child(old)
	old.queue_free()
	_level.dk = null
	_g = null
	_prepare()


func room_layer(b: int, cy: int) -> bool:
	# 金门以烘焙楼序编号，多部件共享楼号，不要求首部件号与楼号相等。
	return _prepare() and b > 0 and b < _g.b_top.size() and cy >= _g.cy_min and cy <= _g.cy_max and _g.b_top[b] >= cy * 8.0


func room_blast(p: Vector3, r: int) -> bool:
	return _prepare() and super.room_blast(p, r)


func room_heap(cell: Vector2i) -> bool:
	# 倒楼堆向四边各超出原楼脚四米，取格心校验，不得拿东京的宽度截断。
	if not _prepare():
		return false
	var x := cell.x * 4 + 2
	var z := cell.y * 4 + 2
	return x >= _g.r_x0 - 4 and x < _g.r_x0 + _g.r_w + 4 and z >= _g.r_z0 - 4 and z < _g.r_z0 + _g.r_h + 4


func room_publish(batch: Dictionary) -> bool:
	# 无损进图仍需绑定种子与代次，不为零字节基线提前分配整套楼体纹理。
	if _g == null:
		if not batch.full or int(batch.last) != 0 or int(batch.generation) < _generation or (_seed >= 0 and int(batch.seed) != _seed):
			return false
		_generation = int(batch.generation)
		_seed = int(batch.seed)
		advance(int(batch.tick))
		return true
	return super.room_publish(batch)
