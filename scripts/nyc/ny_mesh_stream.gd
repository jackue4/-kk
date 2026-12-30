extends "res://scripts/nyc/ny_stream.gd"
## PF-113a：按位置、法线、两组楼体纹理坐标、索引依次读入，提交后不保留网格数组。
## 两个超限块沿完整面拆分，切点由 _tasks/perf/pf113a_probe.py 逐面核对。
## 重烘后校验码不同则禁用旧切点，须用探针重新核对通道容量与分区。
const BLDG_CRC := 4176873570
const CUTS := {Vector2i(-1, 0): Vector2i(34140, 51210), Vector2i(0, 0): Vector2i(44024, 66036)}
const SLOTS := [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]
const STRIDES := [12, 12, 8, 8]

var building := false
var tile := 0
var total := -1
var key := Vector2i.ZERO
var part := 0
var _channel := 0
var _sizes: Array[Vector2i] = []
var _arrays: Array[Array] = []
var _indices := PackedInt32Array()
var _adjusted := 0


func _begin_tile(header: PackedByteArray) -> void:
	key = Vector2i(header.decode_s32(0), header.decode_s32(4))
	var size := Vector2i(header.decode_u32(8), header.decode_u32(12))
	if building and crc == BLDG_CRC and CUTS.has(key):
		var cut: Vector2i = CUTS[key]
		_sizes.append(cut)
		size -= cut
	_sizes.append(size)
	for _i in _sizes.size():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		_arrays.append(arr)


# 每次至多交一张。返回空数组时由调用方区分时间片用尽和数据损坏。
func next_surface(deadline: int) -> Array:
	if total < 0:
		var count := read(4, deadline)
		if count.is_empty():
			return []
		total = count.decode_u32(0)
		if total == 0:
			failed = true
			return []
	if _sizes.is_empty():
		var header := read(16, deadline)
		if header.is_empty():
			return []
		_begin_tile(header)
	while _channel < SLOTS.size():
		if Time.get_ticks_usec() >= deadline:
			return []
		var bytes := read(_sizes[part].x * int(STRIDES[_channel]), deadline)
		if bytes.is_empty():
			return []
		_arrays[part][SLOTS[_channel]] = bytes.to_vector3_array() if _channel < 2 else bytes.to_vector2_array()
		part += 1
		if part == _sizes.size():
			part = 0
			_channel += 1
			if not building and _channel == 2:
				_channel = SLOTS.size()
	if _indices.is_empty():
		var bytes := read(_sizes[part].y * 4, deadline)
		if bytes.is_empty():
			return []
		_indices = bytes.to_int32_array()
	# 引擎入口收 32 位数组，按局部顶点数自动落成 16 位索引。只平移后半块，保持面序与绕序。
	if part > 0:
		var base := _sizes[0].x
		while _adjusted < _indices.size():
			if Time.get_ticks_usec() >= deadline:
				return []
			var end := mini(_indices.size(), _adjusted + 2048)
			for i in range(_adjusted, end):
				_indices[i] -= base
			_adjusted = end
	var result := _arrays[part]
	result[Mesh.ARRAY_INDEX] = _indices
	_indices = PackedInt32Array()
	_adjusted = 0
	return result


func submitted() -> void:
	_arrays[part].clear()
	part += 1
	if part == _sizes.size():
		_arrays.clear()
		_sizes.clear()
		_channel = 0
		part = 0
		tile += 1
		if tile == total and remaining != 0:
			failed = true
