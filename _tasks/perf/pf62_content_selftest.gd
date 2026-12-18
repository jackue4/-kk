extends SceneTree
## 走真实 HTTP 和磁盘后端；Python 夹具另外统计请求次数，避免只看状态就误判为缓存命中。

const MAIN := "common_pf62_main"
const DEP := "common_pf62_dep"
const STREAM := "data/stream.bin"

var _content: Node
var _cache: String
var _checks: int = 0
var _failures: int = 0
var _events: Array[Array] = []
var _reasons: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("--pf62-cache="):
			_cache = arg.trim_prefix("--pf62-cache=")
	create_timer(35.0).timeout.connect(func() -> void:
		push_error("PF62 自检超时")
		quit(1)
	)
	_content = root.get_node_or_null("Content")
	if _content == null or _cache.is_empty():
		push_error("PF62 自检缺少 Content 或临时缓存路径")
		quit(1)
		return
	if args.has("--pf62-local"):
		_check(_content.ensure("common_example"), "默认后端同步就绪")
		_check(await _content.wait_ready("common_example"), "本地等待立即结束")
		_check(_content.load_res("common_example", "materials/example.tres") is StandardMaterial3D,
			"本地工程材质可读")
		_content.release("common_example")
		_done()
		return

	_content._configure()
	_content._download.disk_cache_root = _cache
	_content.progress.connect(func(pack: String, phase: int, done: int, total: int) -> void:
		_events.append([pack, phase, done, total])
	)
	_content.failed.connect(func(pack: String, reason: String) -> void:
		_reasons[pack] = reason
	)

	_check(not _content.ensure(MAIN) and not _content.ensure(MAIN), "冷缓存两个 ensure 共用准备任务")
	_check(_content.refcount(MAIN) == 2, "两个调用分别持有引用")
	_check(await _content.wait_ready(MAIN), "冷缓存下载、校验、挂载后就绪")
	_check(_content.refcount(DEP) == 1, "父包只持有一份依赖引用")
	_check(_saw(MAIN, _content.Stage.DOWNLOAD) and _saw(MAIN, _content.Stage.VERIFY)
		and _saw(MAIN, _content.Stage.MOUNT), "报告下载、校验和挂载阶段")
	_check(_content._download.peak_active == 2, "两个文件槽位实际占满")
	var resource_path: String = _content.path(MAIN, "materials/example.tres")
	_check(ResourceLoader.exists(resource_path), "PCK 逻辑路径挂载后可见")
	var material: Resource = _content.load_res(MAIN, "materials/example.tres")
	_check(material is StandardMaterial3D, "PCK 中的材质可加载")
	var held: WeakRef = weakref(material)
	material = null
	var data: PackedByteArray = _content.read_bytes(MAIN, "data/a.bin")
	_check(data.size() == 256 * 1024 and data[0] == 97 and data[-1] == 97, "下载数据内容正确")
	_check(_content.warmup_paths(MAIN) == PackedStringArray([resource_path]), "清单保留预热路径")
	var stream: PackedByteArray = await _content.read_bytes_async(MAIN, STREAM)
	_check(stream.get_string_from_utf8() == "later", "stream 文件按需取")
	_content.release(MAIN)
	_check(_content.refcount(MAIN) == 1 and held.get_ref() != null, "仍有引用时保留资源")
	_content.release(MAIN)
	_check(_content.refcount(MAIN) == 0 and _content.refcount(DEP) == 0
		and _content.held_count(MAIN) == 0 and held.get_ref() == null, "归零释放本包资源与依赖")

	_events.clear()
	_content.ensure(MAIN)
	_check(await _content.wait_ready(MAIN), "热缓存重新校验后就绪")
	_check(not _saw(MAIN, _content.Stage.DOWNLOAD), "热缓存跳过下载")
	var desc: Dictionary = _content.get_desc(MAIN)
	var cached: String = _cache.path_join(MAIN).path_join(desc["version"]).path_join("data/a.bin")
	_content.release(MAIN)
	_check(DirAccess.remove_absolute(cached) == OK, "模拟缓存被清")
	_events.clear()
	_content.ensure(MAIN)
	_check(await _content.wait_ready(MAIN) and _saw(MAIN, _content.Stage.DOWNLOAD), "丢失缓存自动重下")
	_content.release(MAIN)
	var file: FileAccess = FileAccess.open(cached, FileAccess.READ_WRITE)
	if file != null:
		file.store_8(0)
		file.close()
	_events.clear()
	_content.ensure(MAIN)
	_check(file != null and await _content.wait_ready(MAIN) and _saw(MAIN, _content.Stage.DOWNLOAD),
		"同长度缓存被篡改后重下")
	_content.release(MAIN)

	await _expect_failure("common_pf62_missing", "HTTP 404")
	await _expect_failure("common_pf62_disconnect", "重试已用完")
	await _expect_failure("common_pf62_bad_hash", "SHA-256")
	_check(_content.refcount(DEP) == 0, "文件失败回滚父包的依赖引用")

	var cancel_id: String = "common_pf62_cancel"
	_content.ensure(cancel_id)
	create_timer(0.1).timeout.connect(func() -> void: _content.release(cancel_id))
	_check(not await _content.wait_ready(cancel_id) and _content.refcount(cancel_id) == 0,
		"下载中 release 唤醒旧等待者且归零")
	_content.ensure(cancel_id)
	_check(await _content.wait_ready(cancel_id), "取消后新一轮取得完整文件")
	_content.release(cancel_id)
	_done()


func _expect_failure(pack: String, expected: String) -> void:
	_content.ensure(pack)
	_check(not await _content.wait_ready(pack), "%s：就绪等待返回失败" % pack)
	_check(_content.stage(pack) == _content.Stage.FAILED and _content.refcount(pack) == 0
		and _content.get_failure(pack).contains(expected) and _reasons.get(pack, "") == _content.get_failure(pack),
		"%s：失败状态、原因、信号和引用一致" % pack)


func _saw(pack: String, phase: int) -> bool:
	for event: Array in _events:
		if event[0] == pack and event[1] == phase:
			return true
	return false


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PF62 %s %s" % ["PASS" if ok else "FAIL", message])


func _done() -> void:
	print("PF62 RESULT checks=%d fails=%d" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
