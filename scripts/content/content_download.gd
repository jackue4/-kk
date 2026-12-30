extends Node
## 下载后端按文件共用两个槽位，避免同一时段在浏览器里展开过多下载缓冲、校验缓冲和挂载文件。

const Manifest := preload("res://scripts/content/content_manifest.gd")
const WebModule := preload("res://scripts/content/web/content_web_module.gd")
const PARALLEL := 2
const ATTEMPTS := 4
const TIMEOUT_SEC := 45.0
const SLICE_BYTES := 128 * 1024
# 涩谷相邻点位和路面文件合计约 380 KiB。每槽上限 256 KiB，首份已耗时则第二份让到下一帧。
const WEB_SMALL_BYTES := 256 * 1024
const WEB_COPY_BUDGET_USEC := 600
const WEB_FILES := "/tmp/xiuxian-content"

var packs: Dictionary = {}
var peak_active: int = 0
# 自检使用临时目录，避免碰到用户已有的磁盘缓存。
var disk_cache_root: String = "user://content"

var _web: bool = OS.has_feature("web")
var _bridge: JavaScriptObject
var _root: String
var _next_handle: int = 0
var _web_frame: int = -1
var _web_copy_start_usec: int = 0
var _web_copy_bytes: int = 0
var _web_copy_count: int = 0
var _queued: Array[FileJob] = []
var _active: Array[FileJob] = []
var _mounted: Dictionary = {}
var _pump_queued: bool = false


class FileJob extends RefCounted:
	signal changed()
	signal finished()

	var key: String
	var spec: Dictionary
	var handle: int
	var phase: String = "check"
	var received: int = 0
	var needs_download: bool = false
	var cancelled: bool = false
	var result: Dictionary = {}
	var request: HTTPRequest
	var _last_progress_usec: int = 0

	func update(next_phase: String, bytes: int = 0, download: bool = false) -> void:
		if cancelled:
			return
		var transitioned: bool = phase != next_phase or (download and not needs_download)
		phase = next_phase
		received = maxi(received, bytes)
		needs_download = needs_download or download
		var now: int = Time.get_ticks_usec()
		# 字节变化限频，防止多个下载文件每帧重复扫描整包的进度。
		if transitioned or (download and now - _last_progress_usec >= 100_000):
			_last_progress_usec = now
			changed.emit()


func load_manifest(source: String, root_override: String) -> String:
	var bytes: PackedByteArray
	if _web:
		JavaScriptBridge.eval(WebModule.SOURCE, true)
		var host: JavaScriptObject = JavaScriptBridge.get_interface("XiuxianWeb")
		if host == null or not host.content is JavaScriptObject:
			return "网页内容模块注入失败"
		_bridge = host.content
		var handle: int = _new_handle()
		var job: JavaScriptObject = _bridge.startManifest(handle, source, Manifest.MAX_BYTES)
		if job == null:
			return "网页内容清单请求未启动"
		while str(job.phase) not in ["done", "error"]:
			await get_tree().process_frame
		var reason: String = str(job.error)
		if reason.is_empty():
			bytes = str(job.text).to_utf8_buffer()
			source = str(job.url)
			if root_override.is_empty():
				root_override = str(job.rootOverride)
		_bridge.finish(handle)
		if not reason.is_empty():
			return reason
	elif Manifest.http_url(source):
		var result: Dictionary = await _http(source, Manifest.MAX_BYTES)
		if result.has("error"):
			return result["error"]
		bytes = result["body"]
	else:
		var file: FileAccess = FileAccess.open(source, FileAccess.READ)
		if file == null or file.get_length() > Manifest.MAX_BYTES:
			return "无法读取内容清单或清单超出大小上限：%s" % source
		bytes = file.get_buffer(file.get_length())

	var parsed: Dictionary = Manifest.parse(bytes)
	if parsed.has("error"):
		return parsed["error"]
	var root: String = parsed["root"] if root_override.is_empty() else root_override
	if _web:
		_root = str(_bridge.resolveRoot(root, source))
	else:
		_root = Manifest.native_root(source, root)
	if _root.is_empty() or _root.contains("?") or _root.contains("#"):
		return "内容根地址无效：%s" % root
	packs = parsed["packs"]
	return ""


func enqueue(id: String, version: String, spec: Dictionary) -> FileJob:
	var job := FileJob.new()
	job.key = "%s/%s/%s" % [id, version, spec["path"]]
	job.spec = spec
	job.handle = _new_handle()
	_queued.append(job)
	_schedule_pump()
	return job


func cancel(job: FileJob) -> void:
	if job.cancelled or not job.result.is_empty():
		return
	job.cancelled = true
	_queued.erase(job)
	if is_instance_valid(job.request):
		job.request.cancel_request()
	if _web and _bridge != null:
		_bridge.finish(job.handle)
	job.result = {"error": "内容请求已取消"}
	job.finished.emit()


func discard_file(result: Dictionary) -> void:
	# 只回收 Web A 类临时文件。原生缓存供下次校验复用，挂载的 PCK 仍由引擎读取。
	var target: String = result.get("temporary_path", "")
	if not target.is_empty() and DirAccess.remove_absolute(target) != OK and FileAccess.file_exists(target):
		push_warning("[content] 网页临时文件删除失败：%s" % target)


func _schedule_pump() -> void:
	if not _pump_queued:
		_pump_queued = true
		_pump.call_deferred()


func _pump() -> void:
	_pump_queued = false
	while _active.size() < PARALLEL and not _queued.is_empty():
		var job: FileJob = _queued.pop_front()
		_active.append(job)
		peak_active = maxi(peak_active, _active.size())
		_run(job)


func _run(job: FileJob) -> void:
	var result: Dictionary
	if _web:
		result = await _web_file(job)
	else:
		result = await _native_file(job)
	_active.erase(job)
	if not job.cancelled:
		job.result = result
		job.finished.emit()
	else:
		discard_file(result)
	_schedule_pump()


func _web_file(job: FileJob) -> Dictionary:
	if job.spec["pck"] and _mounted.has(job.key):
		return {"path": _mounted[job.key]}
	var size: int = job.spec["bytes"]
	var record: JavaScriptObject = _bridge.startFile(job.handle, _file_url(job.key), job.key, size, job.spec["sha256"])
	if record == null:
		return {"error": "网页内容文件请求未启动"}
	var result: Dictionary
	while not job.cancelled:
		var phase: String = str(record.phase)
		if phase == "error":
			result = {"error": str(record.error)}
			break
		if phase == "done":
			# 下载可能在两个采样帧之间结束，完成时再同步一次计数。
			job.update("verify", int(record.doneBytes), bool(record.needsDownload))
			if not job.cancelled:
				result = await _use_web_bytes(job, record, size)
			break
		job.update(phase, int(record.doneBytes), bool(record.needsDownload))
		await get_tree().process_frame
	_bridge.finish(job.handle)
	return result


func _use_web_bytes(job: FileJob, record: JavaScriptObject, size: int) -> Dictionary:
	var pck: bool = job.spec["pck"]
	# 进场必需的 data/ 文件会被同步读取或 seek。stream 数据仍按需分片送入 wasm。
	if pck or job.spec["load"] == "required":
		if pck:
			job.update("mount")
		if not await _take_web_frame(job, 0 if pck else size):
			return {}
		var target: String = WEB_FILES.path_join(job.key)
		var reason: String = str(_bridge.copyPack(job.handle, target))
		if not reason.is_empty():
			DirAccess.remove_absolute(target)
			return {"error": reason}
		if not pck:
			return {"path": target, "temporary_path": target}
		# 拷贝和引擎解析目录表分开两帧，因为两者都是引擎提供的整步操作。
		if not await _take_web_frame(job):
			DirAccess.remove_absolute(target)
			return {}
		var result: Dictionary = _mount(job.key, target)
		if result.has("error"):
			DirAccess.remove_absolute(target)
		return result

	# 预分配后按块写入，避免 PackedByteArray 反复扩容时复制已经传完的数据。
	var out := StreamPeerBuffer.new()
	if size > 0 and not await _take_web_frame(job):
		return {}
	out.resize(size)
	var offset: int = 0
	while offset < size:
		if not await _take_web_frame(job):
			return {}
		var length: int = mini(SLICE_BYTES, size - offset)
		_bridge.selectChunk(job.handle, offset, length)
		var chunk: PackedByteArray = JavaScriptBridge.js_buffer_to_packed_byte_array(record.chunk)
		if chunk.size() != length or out.put_data(chunk) != OK:
			return {"error": "网页数据块传入引擎失败"}
		offset += length
	return {"bytes": out.data_array}


func _take_web_frame(job: FileJob, data_size: int = 0) -> bool:
	# 大文件、PCK 拷贝与挂载、流式写入仍各占一帧。小文件直接依次拷贝，不拼第二块缓冲。
	var small: bool = data_size > 0 and data_size <= WEB_SMALL_BYTES
	while not job.cancelled:
		var frame: int = Engine.get_process_frames()
		if _web_frame != frame:
			_web_frame = frame
			_web_copy_start_usec = Time.get_ticks_usec() if small else 0
			_web_copy_bytes = data_size if small else 0
			_web_copy_count = 1
			return true
		if small and _web_copy_bytes > 0 and _web_copy_count < PARALLEL \
				and _web_copy_bytes + data_size <= 2 * WEB_SMALL_BYTES \
				and Time.get_ticks_usec() - _web_copy_start_usec < WEB_COPY_BUDGET_USEC:
			_web_copy_bytes += data_size
			_web_copy_count += 1
			return true
		await get_tree().process_frame
	return false


func _native_file(job: FileJob) -> Dictionary:
	var target: String = disk_cache_root.path_join(job.key)
	if FileAccess.file_exists(target):
		job.update("verify")
		if not job.cancelled and await _verify_disk(target, job):
			return _use_native_file(job, target)
		if job.cancelled:
			return {}
		# 校验不符才逐出，取消时保留原来缓存，留给下次重新检查。
		var removed: Error = DirAccess.remove_absolute(target)
		if removed != OK and FileAccess.file_exists(target):
			return {"error": "清除坏缓存失败：%s" % error_string(removed)}
	var bundled: String = ""
	if not Manifest.http_url(_root):
		# 随包 PCK 可直接挂载。A 类数据走版本缓存，确保 file_path 始终交出同一缓存目录下的已校验文件。
		bundled = _root.path_join(job.key)
		if job.spec["pck"]:
			job.update("verify")
			if not job.cancelled and await _verify_disk(bundled, job):
				return _use_native_file(job, bundled)
			return {"error": "随包内容缺失或字节数 / SHA-256 不符"}
		var source: FileAccess = FileAccess.open(bundled, FileAccess.READ)
		if source == null or source.get_length() != job.spec["bytes"]:
			return {"error": "随包内容缺失或字节数不符"}
		source.close()
	var make_dir: Error = DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	if make_dir != OK:
		return {"error": "创建内容缓存目录失败：%s" % error_string(make_dir)}
	var part: String = "%s.%d.%d.part" % [target, OS.get_process_id(), job.handle]
	if bundled.is_empty():
		var response: Dictionary = await _http(_file_url(job.key), job.spec["bytes"], job, part)
		if response.has("error") or job.cancelled:
			DirAccess.remove_absolute(part)
			return response
	else:
		var copied: Error = DirAccess.copy_absolute(bundled, part)
		if copied != OK:
			DirAccess.remove_absolute(part)
			return {"error": "写入随包内容缓存失败：%s" % error_string(copied)}
	# 无响应体的成功请求在某些版本不会创建文件，空文件仍需参与 SHA-256 校验。
	if job.spec["bytes"] == 0 and not FileAccess.file_exists(part):
		var empty: FileAccess = FileAccess.open(part, FileAccess.WRITE)
		if empty == null:
			return {"error": "写入空的缓存文件失败"}
		empty.close()
	job.update("verify", job.spec["bytes"], bundled.is_empty())
	var valid: bool = not job.cancelled and await _verify_disk(part, job)
	if not valid:
		DirAccess.remove_absolute(part)
		return {"error": "下载文件字节数或 SHA-256 与清单不符"}
	# 校验完成后才发布最终文件名，保证失败或中断时不会留下半份可见缓存。
	var rename: Error = DirAccess.rename_absolute(part, target)
	if rename != OK:
		DirAccess.remove_absolute(part)
		return {"error": "写入内容缓存失败（检查磁盘配额）：%s" % error_string(rename)}
	return _use_native_file(job, target)


func _use_native_file(job: FileJob, path: String) -> Dictionary:
	if job.spec["pck"]:
		job.update("mount")
		if job.cancelled:
			return {}
		return _mount(job.key, path)
	return {"path": path}


func _verify_disk(path: String, job: FileJob) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	var size: int = job.spec["bytes"]
	if file == null or file.get_length() != size:
		return false
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return false
	var offset: int = 0
	while offset < size and not job.cancelled:
		var length: int = mini(SLICE_BYTES, size - offset)
		var part: PackedByteArray = file.get_buffer(length)
		if part.size() != length or context.update(part) != OK:
			file.close()
			return false
		offset += length
		if offset < size:
			await get_tree().process_frame
	# 协程可能在释放局部引用之前恢复上层，Windows 改名或删除前要显式关句柄。
	file.close()
	return not job.cancelled and context.finish().hex_encode() == job.spec["sha256"]


func _http(url: String, bytes: int, job: FileJob = null, destination: String = "") -> Dictionary:
	var reason: String = ""
	for attempt: int in range(ATTEMPTS):
		if job != null:
			job.update("download", 0, true)
			if job.cancelled:
				return {"error": "内容请求已取消"}
		var request := HTTPRequest.new()
		request.use_threads = true
		request.timeout = TIMEOUT_SEC
		# 清单写原始字节数，避免压缩传输长度和进度上限使用不同口径。
		request.accept_gzip = false
		request.body_size_limit = bytes
		request.download_file = destination
		add_child(request)
		if job != null:
			job.request = request
		var reply: Array = []
		request.request_completed.connect(func(code: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
			reply.assign([code, status, body])
		)
		var started: Error = request.request(url)
		if started == OK:
			while reply.is_empty() and (job == null or not job.cancelled):
				if job != null:
					job.update("download", request.get_downloaded_bytes(), true)
					if job.cancelled:
						break
				await get_tree().process_frame
		if job != null:
			job.request = null
		request.queue_free()
		if job != null and job.cancelled:
			return {"error": "内容请求已取消"}
		if started != OK:
			reason = error_string(started)
		elif reply[1] > 0 and reply[1] != 200:
			# 404 的错误页可能超过内容文件的字节上限，优先保留 HTTP 状态和重试。
			reason = "HTTP %d" % int(reply[1])
		elif reply[0] == HTTPRequest.RESULT_SUCCESS:
			return {"body": reply[2]}
		elif reply[0] == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			return {"error": "字节数超出清单或大小上限"}
		elif reply[0] in [HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN, HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR]:
			return {"error": "写入内容缓存失败（检查权限或磁盘配额）"}
		else:
			reason = "HTTP 请求失败（结果码 %d）" % int(reply[0])
		if attempt + 1 < ATTEMPTS:
			await get_tree().create_timer(0.25 * (1 << attempt), true, false, true).timeout
	return {"error": reason + "（重试已用完）"}


func _mount(key: String, path: String) -> Dictionary:
	# 4.7.2 没有卸载接口，同一版本只注册一次，文件路径也必须留给后续 ResourceLoader。
	if not _mounted.has(key):
		if not ProjectSettings.load_resource_pack(path, false):
			return {"error": "PCK 挂载失败：%s" % key}
		_mounted[key] = path
	return {"path": _mounted[key]}


func _file_url(key: String) -> String:
	return _root.trim_suffix("/") + "/" + Manifest.encoded_key(key)


func _new_handle() -> int:
	_next_handle += 1
	return _next_handle
