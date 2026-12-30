extends RefCounted
## PF-113b：三层地形均为单条 gzip 流。只解到当前通道，避免城区整份 24.6 MB 与上传数组共存。
const HALF := 128 * 257
const ROW := 257
var total := -1
var tile := 0
var part := 0
var failed := false
var _file: FileAccess
var _gzip := StreamPeerGZIP.new()
var _pending := PackedByteArray()
var _left := 0
var _nv := 0
var _ni := 0
var _pos := PackedVector3Array()
var _nrm := PackedVector3Array()
var _ix := PackedInt32Array()
var _adjusted := 0


func open(path: String) -> bool:
	_file = FileAccess.open(path, FileAccess.READ)
	if not _file or _file.get_length() < 18:
		return false
	_file.seek_end(-4)
	_left = _file.get_32()
	_file.seek(0)
	return _gzip.start_decompression(false, 2097152) == OK


func close() -> void:
	if _file:
		_file.close()
		_file = null
	_gzip.clear()
	_pending = PackedByteArray()
	_clear_tile()


func _read(n: int, end_us: int) -> PackedByteArray:
	if n <= 0 or n > _left or n > 2097152:
		failed = true
		return PackedByteArray()
	while _gzip.get_available_bytes() < n:
		if Time.get_ticks_usec() >= end_us:
			return PackedByteArray()
		if _pending.is_empty():
			_pending = _file.get_buffer(8192)
		if _pending.is_empty():
			failed = true
			return PackedByteArray()
		var result := _gzip.put_partial_data(_pending)
		var used := int(result[1])
		if result[0] != OK or used <= 0:
			failed = true
			return PackedByteArray()
		_pending = PackedByteArray() if used == _pending.size() else _pending.slice(used)
	var chunk := _gzip.get_data(n)
	if chunk[0] != OK or (chunk[1] as PackedByteArray).size() != n:
		failed = true
		return PackedByteArray()
	_left -= n
	return chunk[1]


func next_surface(end_us: int) -> Array:
	if total < 0:
		var head := _read(4, end_us)
		if head.is_empty():
			return []
		total = head.decode_u32(0)
		if total <= 0:
			failed = true
			return []
	if _nv == 0:
		var header := _read(16, end_us)
		if header.is_empty():
			return []
		_nv = header.decode_u32(8)
		_ni = header.decode_u32(12)
		if _nv > 65535 and (_nv != 257 * 257 or _ni != 256 * 256 * 6):
			failed = true
			return []
	if _pos.is_empty():
		_pos = _read(_nv * 12, end_us).to_vector3_array()
		if _pos.is_empty():
			return []
	if _nrm.is_empty():
		_nrm = _read(_nv * 12, end_us).to_vector3_array()
		if _nrm.is_empty():
			return []
	var split := _nv > 65535
	if _ix.is_empty():
		_ix = _read(_ni * (2 if split else 4), end_us).to_int32_array()
		if _ix.is_empty():
			return []
	# 探针核对满格块的共享行，后半块只减基址。分批平移，避免脚本循环独占一帧。
	if part == 1:
		while _adjusted < _ix.size():
			if Time.get_ticks_usec() >= end_us:
				return []
			var stop := mini(_adjusted + 2048, _ix.size())
			for i in range(_adjusted, stop):
				_ix[i] -= HALF
			_adjusted = stop
	var start := part * HALF
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pos.slice(start, start + HALF + ROW) if split else _pos
	arrays[Mesh.ARRAY_NORMAL] = _nrm.slice(start, start + HALF + ROW) if split else _nrm
	arrays[Mesh.ARRAY_INDEX] = _ix
	_ix = PackedInt32Array()
	if split and part == 0:
		part = 1
	else:
		_clear_tile()
		tile += 1
		failed = tile == total and _left != 0
	return arrays


func _clear_tile() -> void:
	_nv = 0
	_ni = 0
	part = 0
	_adjusted = 0
	_pos = PackedVector3Array()
	_nrm = PackedVector3Array()
	_ix = PackedInt32Array()
