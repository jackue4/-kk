extends RefCounted
## PF-113a：烘焙文件是单条 gzip 流，不能按裸偏移 seek。只把下一段需要的字节送出环形缓冲，
## 避免 33 MiB 的整份楼体、切片和网格数组同时占用网页堆。调用方每个文件独占一个实例。

# 楼体法线压缩率很高，控制每次输入，防止一批就塞满环形缓冲。
const INPUT_SIZE := 4096

var crc := 0
var remaining := 0
var failed := false
var _file: FileAccess
var _gzip := StreamPeerGZIP.new()
var _pending := PackedByteArray()
var _capacity := 0


func open(path: String, capacity := 1048576) -> bool:
	_file = FileAccess.open(path, FileAccess.READ)
	if _file == null or _file.get_length() < 18:
		return false
	_file.seek_end(-8)
	crc = _file.get_32()
	remaining = _file.get_32()
	_file.seek(0)
	_capacity = capacity
	return _gzip.start_decompression(false, capacity) == OK


# 超时返回空数组，未消费的输出留在流里，下一帧仍按同一长度取。同步查询数据不设截止时间。
func read(count: int, deadline := 0) -> PackedByteArray:
	if failed or count <= 0 or count > remaining or count > _capacity:
		failed = true
		return PackedByteArray()
	while _gzip.get_available_bytes() < count:
		if deadline > 0 and Time.get_ticks_usec() >= deadline:
			return PackedByteArray()
		if _pending.is_empty():
			_pending = _file.get_buffer(INPUT_SIZE)
		if _pending.is_empty():
			failed = true
			return PackedByteArray()
		var sent := _gzip.put_partial_data(_pending)
		var used := int(sent[1])
		if sent[0] != OK or used == 0:
			failed = true
			return PackedByteArray()
		# 只有压缩输入横跨缓冲边界时才留下短尾，输出通道不再切片。
		_pending = PackedByteArray() if used == _pending.size() else _pending.slice(used)
	var result := _gzip.get_data(count)
	if result[0] != OK or (result[1] as PackedByteArray).size() != count:
		failed = true
		return PackedByteArray()
	remaining -= count
	return result[1]


func close() -> void:
	if _file != null:
		_file.close()
		_file = null
	_gzip.clear()
	_pending = PackedByteArray()
