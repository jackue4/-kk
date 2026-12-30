extends "res://scripts/nyc/ny_stream.gd"
## PF-113c：复用已测的 gzip 读取器，不复用纽约按坐标拆楼的规则。
## 东京的 DK 按原块名和 UV2 找楼号，可破坏楼必须保留所有顶点、面序和块边界。
const SLOTS := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]
const WIDTH := [12, 12, 8, 8, 4]

var total := -1
var tile := 0
var key := Vector2i.ZERO
var _nv := 0
var _ni := 0
var _channel := 0
var _arrays := []
# 只在当前核心地表流内复用，重连重开或切场时随流释放，避免图外常驻。
var _core_source := PackedByteArray()
var _core_order := PackedInt32Array()


# 一格读完就拼入同层的远景网格，四格齐了即可提交，避免等整层解压后再持有两套网格。
class FarBlock extends RefCounted:
	var arrays: Array = []
	var count := 0

	func add(src: Array) -> void:
		count += 1
		if arrays.is_empty():
			arrays = src
			return
		# 远景顶点已经是世界坐标，只偏移局部索引。原样拼接两套纹理坐标，避免窗格和样式错位。
		var base := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var indices: PackedInt32Array = src[Mesh.ARRAY_INDEX]
		for i in indices.size():
			indices[i] += base
		arrays[Mesh.ARRAY_INDEX].append_array(indices)
		for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			# 外圈地表只含位置和法线，不能为它补空纹理通道，否则网格格式与原材质不符。
			if src[slot] != null:
				arrays[slot].append_array(src[slot])


func _core_indices(bytes: PackedByteArray) -> PackedInt32Array:
	# 64 格共享同一份索引。重烘后形状或字节不同的块照原样读，不能拿首格覆盖缺面或改边的块。
	if _nv != 65 * 65 or _ni != 64 * 64 * 6:
		return bytes.to_int32_array()
	if not _core_source.is_empty():
		return _core_order if bytes == _core_source else bytes.to_int32_array()
	_core_source = bytes
	var src := bytes.to_int32_array()
	# 原来扫完一整行才回用相邻行的顶点。每次纵走四列，把两行共用的顶点留在小缓存内。
	# 每段整体复制四对原三角，保留对角线和绕序。只拼首块，避免在网页逐块遍历两万多个索引。
	for x in range(0, 64, 4):
		for z in 64:
			var start := (z * 64 + x) * 6
			_core_order.append_array(src.slice(start, start + 4 * 6))
	return _core_order


# 只保留当前块的通道。时间片耗尽时保留读游标，返回空数组，由调用者区分失败和下帧继续。
func next_tile(has_uv: bool, until_us: int, core := false) -> Array:
	if total < 0:
		var count := read(4, until_us)
		if count.is_empty():
			return []
		total = count.decode_u32(0)
		if total < 1 or total > remaining / 16:
			failed = true
			return []
	if _arrays.is_empty():
		var header := read(16, until_us)
		if header.is_empty():
			return []
		key = Vector2i(header.decode_s32(0), header.decode_s32(4))
		_nv = header.decode_u32(8)
		_ni = header.decode_u32(12)
		if _nv < 1 or _ni < 3 or _ni % 3 != 0 or _nv * (40 if has_uv else 24) + _ni * 4 > remaining:
			failed = true
			return []
		_arrays.resize(Mesh.ARRAY_MAX)
	while _channel < SLOTS.size():
		if until_us > 0 and Time.get_ticks_usec() >= until_us:
			return []
		var count: int = (_ni if _channel == 4 else _nv) * int(WIDTH[_channel])
		var bytes := read(count, until_us)
		if bytes.is_empty():
			return []
		match _channel:
			0, 1: _arrays[SLOTS[_channel]] = bytes.to_vector3_array()
			2, 3: _arrays[SLOTS[_channel]] = bytes.to_vector2_array()
			4: _arrays[SLOTS[_channel]] = _core_indices(bytes) if core and not has_uv else bytes.to_int32_array()
		_channel += 1
		if _channel == 2 and not has_uv:
			_channel = 4
	tile += 1
	if tile == total and remaining != 0:
		failed = true
		return []
	var result := _arrays
	_arrays = []
	_channel = 0
	return result
