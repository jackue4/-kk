extends Node
## 内容包管理（自动加载名 Content）。编辑器和原生默认使用工程资源，发布 Web 使用 PF-61 清单。
## 调用方先 ensure，再 await wait_ready，最后 release；path 始终返回包在工程里的逻辑路径。

const ContentPack := preload("res://scripts/content/content_pack.gd")
const Manifest := preload("res://scripts/content/content_manifest.gd")
const Download := preload("res://scripts/content/content_download.gd")
const MAX_ERRORS := 64
# 单机预备和房间核心可以同时持包，分开记票，避免核心就绪时误报扩城也已可用。
const CITY_LOCAL := "@city_local"
# 房间按明确选择借分片，不能借用单机默认全开的票或改变地图版本。
const CITY_ROOM := "@city_room"
const ROOM_VIEWS := ["ce", "co", "mc", "cu", "hr", "cl"]
# 扩城、海岸和晴湾互相借材质和数据，拆成四包只为了压住单包大小，要取就一起取。
## 联机涩谷默认挂的楼。EffectiveCity 已经把旧楼从底图里挖掉，这几套不挂，十字路口和外圈几片区就只剩看不见的碰撞（2026-12-25 修）。
## 行人车流（cl）不替换任何旧楼，仍要显式开。
const ROOM_BUILT := ["hr", "ce", "co", "mc", "cu"]
const CITY_WIDE := ["map_shibuya_ext", "map_shibuya_kit", "map_shibuya_bay", "map_shibuya_port"]

enum Stage { NONE, CHECK, DOWNLOAD, VERIFY, MOUNT, READY, FAILED }

signal progress(pack: String, stage: int, done_bytes: int, total_bytes: int)
signal failed(pack: String, reason: String)
signal data_failed(pack: String, rel: String, reason: String)
signal _manifest_loaded()

var _descs: Dictionary = {}
var _tasks: Dictionary = {}
var _failures: Dictionary = {}
var _errors: PackedStringArray = PackedStringArray()
var _download: Download
var _manifest_loading: bool = false
var _manifest_ready: bool = false
var _manifest_error: String
var _source: String
var _root: String
var _configured: bool = false
var _remote: bool = false
var _forced: bool = false      # 命令行强制走下载（--content-download / --content-manifest）


class Ticket extends RefCounted:
	signal finished()

	var id: String
	var refs: int = 1
	var phase: int = Stage.CHECK
	var terminal: bool = false
	var deps: Array[Ticket] = []
	var held: Dictionary = {}
	var files: Dictionary = {}
	var pending_files: Dictionary = {}
	# 同票重建只记录已回收的相对路径，无需再持有一份文件字节。
	var consumed: Dictionary = {}
	var city_reader: int = 0
	var required_jobs: Array[Download.FileJob] = []
	var done_bytes: int = 0
	var total_bytes: int = 0


## 返回 true 表示已就绪；false 表示正在准备或已失败。失败已回滚引用。
func ensure(pack: String) -> bool:
	_configure()
	return _ensure_ticket(pack, PackedStringArray()).phase == Stage.READY


func wait_ready(pack: String) -> bool:
	var ticket: Ticket = _tasks.get(pack)
	if ticket == null:
		return false
	if not ticket.terminal:
		await ticket.finished
	return ticket.phase == Stage.READY


func release(pack: String) -> void:
	var ticket: Ticket = _tasks.get(pack)
	if ticket != null:
		_release_ticket(ticket)
	elif not _failures.has(pack):
		push_warning("[content] release(%s) 但它的引用计数已经是 0：ensure / release 没成对" % pack)


func is_ready(pack: String) -> bool:
	return stage(pack) == Stage.READY


## 路径只用于定位资源，B 类在挂载后才可由 ResourceLoader 访问，A 类经数据接口取用。
func path(pack: String, rel: String) -> String:
	if not ContentPack.name_ok(pack):
		_report("Content.path：包名「%s」不合法" % pack)
		return ""
	if not ContentPack.rel_ok(rel) or not ContentPack.in_subdir(rel):
		_report("Content.path：%s 的相对路径「%s」不合法（要在固定子目录内，不能含 ..）" % [pack, rel])
		return ""
	return ContentPack.pack_dir(pack).path_join(rel)


## A 类文件的可 seek 路径。本地独立测试可直读；远端只公开已就绪、当前引用持有的路径。
## 网页的 required data/ 文件在 ensure 阶段写入内存文件系统，release 归零即回收。
func file_path(pack: String, rel: String) -> String:
	_configure()
	if not Manifest.file_path_ok(rel, false):
		return ""
	var logical: String = path(pack, rel)
	if logical.is_empty():
		return ""
	if _is_local(pack):
		# PC 与编辑器直接读烘焙源。只有远端从生活包的版本目录取演出数据。
		if pack == "map_shibuya_life" and rel == "data/life.bin":
			logical = path("map_shibuya", rel)
		return logical if FileAccess.file_exists(logical) else ""
	pack = _city_owner(pack, rel)
	var ticket: Ticket = _tasks.get(pack)
	if ticket == null or ticket.phase != Stage.READY:
		return ""
	var result: Dictionary = ticket.files.get(rel, {})
	var prepared: String = result.get("path", "")
	return prepared if not prepared.is_empty() and FileAccess.file_exists(prepared) else ""


# PF-182：涩谷的数据按模块分到各片，烘焙源和读取方都还写 map_shibuya。远端按清单找到真正带这份文件的分片，
# 分片没启用时照旧返回核心包，读取方会按「没有这份文件」处理。
func _city_owner(pack: String, rel: String) -> String:
	if pack != "map_shibuya" or _is_local(pack) or (_descs.get(pack, {}).get("files", {}) as Dictionary).has(rel):
		return pack
	for part: String in Manifest.SHIBUYA_DATA:
		if is_ready(part) and (_descs.get(part, {}).get("files", {}) as Dictionary).has(rel):
			return part
	return pack


func load_res(pack: String, rel: String, type_hint: String = "") -> Resource:
	var ticket: Ticket = _tasks.get(pack)
	if ticket == null or ticket.phase != Stage.READY:
		_report("Content.load_res：内容包 %s 还没就绪，先 ensure（%s）" % [pack, rel])
		return null
	if ticket.held.has(rel):
		return ticket.held[rel] as Resource
	var resource_path: String = path(pack, rel)
	if resource_path.is_empty():
		return null
	var resource: Resource = ResourceLoader.load(resource_path, type_hint)
	if resource == null:
		_report("Content.load_res：加载失败 %s" % resource_path)
		return null
	ticket.held[rel] = resource
	return resource


## 需要可 seek 的文件只保留路径，避免准备阶段在 wasm 里预留整份字节；stream 数据按需分块送入。
func read_bytes(pack: String, rel: String) -> PackedByteArray:
	pack = _city_owner(pack, rel)
	var ticket: Ticket = _tasks.get(pack)
	if ticket == null or ticket.phase != Stage.READY:
		_report("Content.read_bytes：内容包 %s 还没就绪，先 ensure（%s）" % [pack, rel])
		return PackedByteArray()
	if _is_local(pack):
		var local_path: String = path(pack, rel)
		if not local_path.is_empty() and FileAccess.file_exists(local_path):
			return FileAccess.get_file_as_bytes(local_path)
	else:
		var result: Dictionary = ticket.files.get(rel, {})
		if result.has("bytes"):
			return result["bytes"]
		if result.has("path") and rel.begins_with("data/") and FileAccess.file_exists(result["path"]):
			return FileAccess.get_file_as_bytes(result["path"])
	_report("Content.read_bytes：文件没有就绪或已丢失 %s/%s" % [pack, rel])
	return PackedByteArray()


# 只回收已证明后续不再按路径读取的涩谷临时文件。海岸、街区、场地和生活演出一直保留随机读。
const CITY_ONCE := ["data/bldg.bin", "data/mesh.bin.gz", "data/meta_props_compact.json", "data/grid_layers.bin",
	"data/ground_mesh.bin", "data/road_paint.bin", "data/meta.json"]


# 新票已在 ensure 中校验全部文件。同票重新建城则先补齐上个视图已读完的文件，不能靠旧路径猜测命中。
func prepare_city_data(reader: int) -> int:
	const PACK := "map_shibuya"
	_configure()
	if not OS.has_feature("web") or _is_local(PACK):
		return 0
	var ticket: Ticket = _tasks.get(PACK)
	if ticket == null or ticket.phase != Stage.READY:
		return -1
	# 同票出现另一个读者时无法断言第一个已读完，保守留到退票。只记编号，避免反向持有关卡。
	if ticket.city_reader == 0:
		ticket.city_reader = reader
	elif ticket.city_reader != reader:
		ticket.city_reader = -1
	for rel: String in ticket.consumed.keys():
		if not await _prepare_file(ticket, rel) or not _current(ticket):
			return -1
	return ticket.get_instance_id()


func discard_city_file(rel: String, serial: int, reader: int) -> void:
	var ticket: Ticket = _tasks.get("map_shibuya")
	# 取消后同版重进可能重用完全相同的文件名。旧回调不得删除新票文件，组合票也必须只有一个持有者。
	if ticket == null or ticket.get_instance_id() != serial or ticket.city_reader != reader \
			or ticket.phase != Stage.READY or ticket.refs != 1 or refcount(CITY_LOCAL) > 1 or refcount(CITY_ROOM) > 1 or rel not in CITY_ONCE:
		return
	var result: Dictionary = ticket.files.get(rel, {})
	var target: String = result.get("temporary_path", "")
	if target.is_empty() or target != result.get("path") or ticket.pending_files.has(rel):
		return
	_download.discard_file(result)
	if not FileAccess.file_exists(target):
		ticket.files.erase(rel)
		ticket.consumed[rel] = true


## stream 文件按需取，多个等待者共用同一文件任务。关卡可以取消该文件或随整包 release。
func read_bytes_async(pack: String, rel: String) -> PackedByteArray:
	pack = _city_owner(pack, rel)
	if _is_local(pack) or not is_ready(pack):
		return read_bytes(pack, rel)
	var ticket: Ticket = _tasks[pack]
	if not await _prepare_file(ticket, rel) or not _current(ticket):
		return PackedByteArray()
	return read_bytes(pack, rel)


# 逐文件恢复与流式读取共用取消、合并、完整性校验和失败通知。需要 seek 的调用方不再额外拷一份到 WASM。
func _prepare_file(ticket: Ticket, rel: String) -> bool:
	var pack := ticket.id
	var stored: Dictionary = ticket.files.get(rel, {})
	if stored.has("bytes") or (stored.has("path") and FileAccess.file_exists(stored["path"])):
		return true
	var desc: Dictionary = _descs[pack]
	var spec: Dictionary = desc["files"].get(rel, {})
	if spec.is_empty() or not rel.begins_with("data/"):
		_report("Content.read_bytes_async：清单没有数据文件 %s/%s" % [pack, rel])
		return false
	var job: Download.FileJob = ticket.pending_files.get(rel)
	if job == null:
		job = _download.enqueue(pack, desc["version"], spec)
		ticket.pending_files[rel] = job
	if job.result.is_empty():
		await job.finished
	if not _current(ticket) or job.cancelled:
		return false
	if ticket.pending_files.get(rel) == job:
		ticket.pending_files.erase(rel)
		if job.result.has("error"):
			var reason: String = job.result["error"]
			_report("内容数据 %s/%s 准备失败：%s" % [pack, rel, reason])
			data_failed.emit(pack, rel, reason)
		else:
			ticket.files[rel] = job.result
			ticket.consumed.erase(rel)
	if job.result.has("error") or not _current(ticket):
		return false
	return true


func cancel_data(pack: String, rel: String) -> void:
	pack = _city_owner(pack, rel)
	var ticket: Ticket = _tasks.get(pack)
	if ticket == null or ticket.phase != Stage.READY:
		return
	var job: Download.FileJob = ticket.pending_files.get(rel)
	if job != null:
		ticket.pending_files.erase(rel)
		_download.cancel(job)


func warmup_paths(pack: String) -> PackedStringArray:
	var paths := PackedStringArray()
	var desc: Dictionary = _descs.get(pack, {})
	for rel: String in desc.get("warmup", PackedStringArray()):
		paths.append(ContentPack.pack_dir(pack).path_join(rel))
	return paths


func stage(pack: String) -> int:
	var ticket: Ticket = _tasks.get(pack)
	if ticket != null:
		return ticket.phase
	return Stage.FAILED if _failures.has(pack) else Stage.NONE


# PF-68：界面开始前已就绪的包不会重新下载。只记票号，不持有引用，退场重开同名包不能命中旧票。
func ready_tickets() -> Dictionary:
	var ids := {}
	for ticket: Ticket in _tasks.values():
		if ticket.phase == Stage.READY:
			ids[ticket.get_instance_id()] = true
	return ids


# 仍按单包发布 progress，避免改变现有业务监听。界面读取当前票树快照，按票去重而不累加事件，
# 这样一个公共依赖经两条路径到达、重试退回零字节或取消再进时，都不会重复计算。
func progress_tree(pack: String, changed: String, already_ready: Dictionary) -> Dictionary:
	var ticket: Ticket = _tasks.get(pack)
	if ticket == null:
		return {}
	var seen := {}
	var pending: Array[Ticket] = [ticket]
	var done := 0
	var total := 0
	var matched := false
	while not pending.is_empty():
		var part: Ticket = pending.pop_back()
		var key := part.get_instance_id()
		if seen.has(key):
			continue
		seen[key] = true
		if part.id == changed:
			matched = true
		if not already_ready.has(key):
			done += part.done_bytes
			total += part.total_bytes
		pending.append_array(part.deps)
	if not matched:
		return {}
	return {"done": done, "total": total, "ready": ticket.phase == Stage.READY}


func refcount(pack: String) -> int:
	var ticket: Ticket = _tasks.get(pack)
	return ticket.refs if ticket != null else 0


func held_count(pack: String) -> int:
	var ticket: Ticket = _tasks.get(pack)
	return ticket.held.size() if ticket != null else 0


func get_desc(pack: String) -> Dictionary:
	return (_descs.get(pack, {}) as Dictionary).duplicate(true)


func get_failure(pack: String) -> String:
	return _failures.get(pack, "")


func get_errors() -> PackedStringArray:
	return _errors.duplicate()


func _configure() -> void:
	if _configured:
		return
	_configured = true
	_remote = OS.has_feature("web")
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--content-download":
			_remote = true
			_forced = true
		elif arg.begins_with("--content-manifest="):
			_remote = true
			_forced = true
			_source = arg.trim_prefix("--content-manifest=")
		elif arg.begins_with("--content-root="):
			_root = arg.trim_prefix("--content-root=")
	if not _remote:
		return
	# 只在首次请求时触碰清单；编辑器和桌面默认继续同步取工程文件。
	if _source.is_empty():
		if OS.has_feature("web"):
			_source = Manifest.FILE
		else:
			var base: String = ProjectSettings.globalize_path("res://")
			if OS.has_feature("template"):
				base = OS.get_executable_path().get_base_dir()
			_source = base.path_join(Manifest.FILE)
	_download = Download.new()
	_download.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_download)


func _ensure_ticket(pack: String, ancestors: PackedStringArray) -> Ticket:
	# 本地递归需要在复用前查环。远端依赖图已由清单校验，允许并发复用同一准备任务。
	if ancestors.has(pack):
		var rejected := Ticket.new()
		rejected.phase = Stage.FAILED
		_report("内容包依赖成环：%s → %s" % [" → ".join(ancestors), pack])
		return rejected
	var ticket: Ticket = _tasks.get(pack)
	if ticket != null:
		ticket.refs += 1
		return ticket
	ticket = Ticket.new()
	ticket.id = pack
	_failures.erase(pack)
	_tasks[pack] = ticket
	if pack in [CITY_LOCAL, CITY_ROOM]:
		_prepare_city_views(ticket)
	elif not ContentPack.name_ok(pack):
		_fail(ticket, "包名不合法")
	elif not _is_local(pack):
		_prepare_remote.call_deferred(ticket)
	else:
		ancestors = ancestors.duplicate()
		ancestors.append(pack)
		_prepare_local(ticket, ancestors)
	return ticket


# 只选择单机 city_level 会挂的表现，不在清单里把地图包连成静态依赖。
# 海岸和新场地分别复用分区与街区材质。关生活不影响精品楼，降画质不会跳过碰撞数据。
static func city_views(args: PackedStringArray) -> PackedStringArray:
	var selected := PackedStringArray(["map_shibuya"])
	var coast := not args.has("--city-coast=off")
	var districts := not args.has("--ce-off") and not args.has("--city-districts=off")
	if districts or coast or not args.has("--city-machi=off") or not args.has("--city-up=off"):
		selected.append_array(CITY_WIDE)
	if not args.has("--city-hero=off"):
		selected.append("map_shibuya_hero")
	if coast and not args.has("--city-life=off"):
		selected.append("map_shibuya_life")
	return selected


# 不带开关挂 ROOM_BUILT，--room-city-views=off 全关做对照。重复开关或未知模块按全关处理，避免拼错后多拉分片。
static func room_city_views(args: PackedStringArray) -> PackedStringArray:
	var views := PackedStringArray()
	var found := false
	for arg in args:
		if not arg.begins_with("--room-city-views="):
			continue
		if found:
			return PackedStringArray()
		found = true
		var raw := arg.trim_prefix("--room-city-views=").strip_edges().to_lower()
		if raw == "all":
			views = PackedStringArray(ROOM_VIEWS)
			continue
		for item in raw.split(","):
			var key := item.strip_edges()
			if key not in ROOM_VIEWS:
				return PackedStringArray()
			if key not in views:
				views.append(key)
	return views if found else PackedStringArray(ROOM_BUILT)


static func room_city_packs(args: PackedStringArray) -> PackedStringArray:
	var views := room_city_views(args)
	var selected := PackedStringArray(["map_shibuya"])
	# 行人独开也借用扩城表面材质，精品楼则独立取材质，不引入海岸网格。
	if views.size() > (1 if "hr" in views else 0):
		selected.append_array(CITY_WIDE)
	if "hr" in views:
		selected.append("map_shibuya_hero")
	if "cl" in views:
		selected.append("map_shibuya_life")
	return selected


func _prepare_city_views(ticket: Ticket) -> void:
	# 真实包仍由原下载器校验、去重。新一轮取消和错误只释放本组持有的引用。
	var args := OS.get_cmdline_user_args()
	var packs := room_city_packs(args) if ticket.id == CITY_ROOM else city_views(args)
	for pid: String in packs:
		var child := _ensure_ticket(pid, PackedStringArray())
		if not _current(ticket):
			_release_ticket(child)
			return
		ticket.deps.append(child)
	for child: Ticket in ticket.deps:
		if not child.terminal:
			child.finished.connect(_city_views_changed.bind(ticket), CONNECT_ONE_SHOT)
	_city_views_changed(ticket)


func _city_views_changed(ticket: Ticket) -> void:
	# 任何一片失败就撤销其余准备，不能等慢片全部下载完才让玩家重试。
	if not _current(ticket) or ticket.terminal:
		return
	var ready := true
	for child: Ticket in ticket.deps:
		if not child.terminal:
			ready = false
		elif child.phase != Stage.READY:
			_fail(ticket, "分片 %s 准备失败：%s" % [child.id, get_failure(child.id)])
			return
	if ready:
		_ready_ticket(ticket)


func _prepare_local(ticket: Ticket, ancestors: PackedStringArray) -> void:
	var desc: Dictionary = _descs.get(ticket.id, {})
	if desc.is_empty():
		var parsed: Dictionary = ContentPack.load_desc(ticket.id)
		for warning: String in parsed["warnings"]:
			push_warning("[content] " + warning)
		if not parsed["ok"]:
			_fail(ticket, "；".join(parsed["errors"]))
			return
		desc = parsed["desc"]
		_descs[ticket.id] = desc
	for dep: String in desc["deps"]:
		if not ContentPack.dep_allowed(ticket.id, dep):
			_fail(ticket, "依赖违规：%s" % dep)
			return
		var needed: Ticket = _ensure_ticket(dep, ancestors)
		if not _current(ticket):
			_release_ticket(needed)
			return
		if needed.phase != Stage.READY:
			_fail(ticket, "依赖 %s 准备失败" % dep)
			return
		ticket.deps.append(needed)
	_ready_ticket(ticket)


## 已经打进主包的内容包（调试演示包不排除 content/ 时）在网页上也按本地读，不去找下载清单。
## 强制下载的测试仍走远程清单，便于验证完整网页按需下载流程。
func _is_local(pack: String) -> bool:
	if not _remote:
		return true
	if _forced:
		return false
	# 远端 PCK 也会注册 pack.json。清单描述带 files，用它识别已认领的远端包，重进时仍准备外置数据。
	var desc: Dictionary = _descs.get(pack, {})
	return not desc.has("files") and FileAccess.file_exists(ContentPack.pack_json_path(pack))


func _prepare_remote(ticket: Ticket) -> void:
	if not _current(ticket):
		return
	progress.emit(ticket.id, Stage.CHECK, 0, 0)
	if not _current(ticket):
		return
	var reason: String = await _get_manifest()
	if not _current(ticket):
		return
	if not reason.is_empty():
		_fail(ticket, reason)
		return
	var desc: Dictionary = _download.packs.get(ticket.id, {})
	if desc.is_empty():
		_fail(ticket, "内容清单未列出该包")
		return
	_descs[ticket.id] = desc
	for dep: String in desc["deps"]:
		ticket.deps.append(_ensure_ticket(dep, PackedStringArray()))
	for dep: Ticket in ticket.deps.duplicate():
		if not dep.terminal:
			await dep.finished
		if not _current(ticket):
			return
		if dep.phase != Stage.READY:
			_fail(ticket, "依赖 %s 准备失败：%s" % [dep.id, get_failure(dep.id)])
			return

	for rel: String in desc["required"]:
		var job: Download.FileJob = _download.enqueue(ticket.id, desc["version"], desc["files"][rel])
		ticket.required_jobs.append(job)
		job.changed.connect(_update_progress.bind(ticket, job))
	for job: Download.FileJob in ticket.required_jobs.duplicate():
		if job.result.is_empty():
			await job.finished
		if not _current(ticket):
			return
		if job.result.has("error"):
			_fail(ticket, "%s：%s" % [job.spec["path"], job.result["error"]])
			return
		ticket.files[job.spec["path"]] = job.result
	if not desc.has("warmup") and desc["kind"] != "data":
		# 旧清单只在 PCK 中带 pack.json，等挂载成功后再补读预热列表。
		var local_desc: Dictionary = ContentPack.load_desc(ticket.id)
		if local_desc["ok"]:
			desc["warmup"] = local_desc["desc"]["warmup"]
	_clear_required_jobs(ticket)
	_ready_ticket(ticket)


func _get_manifest() -> String:
	# 空清单也算已成功读取，后续对不存在的包直接报告。
	if _manifest_ready:
		return ""
	if _manifest_loading:
		await _manifest_loaded
		return _manifest_error
	_manifest_loading = true
	_manifest_error = await _download.load_manifest(_source, _root)
	_manifest_ready = _manifest_error.is_empty()
	var reason: String = _manifest_error
	_manifest_loading = false
	_manifest_loaded.emit()
	return reason


func _update_progress(ticket: Ticket, changed: Download.FileJob) -> void:
	if not _current(ticket):
		return
	# 进度字节跨文件累计，阶段跟随本次事件，避免并行文件掩盖缓存重下或短暂的挂载。
	var phase: int = Stage.CHECK
	match changed.phase:
		"mount": phase = Stage.MOUNT
		"verify": phase = Stage.VERIFY
		"download": phase = Stage.DOWNLOAD
	var done: int = 0
	var total: int = 0
	for job: Download.FileJob in ticket.required_jobs:
		if job.needs_download:
			var size: int = job.spec["bytes"]
			total += size
			done += mini(size, job.received)
	ticket.phase = phase
	ticket.done_bytes = done
	ticket.total_bytes = total
	progress.emit(ticket.id, phase, done, total)


func _ready_ticket(ticket: Ticket) -> void:
	ticket.phase = Stage.READY
	ticket.terminal = true
	progress.emit(ticket.id, Stage.READY, ticket.done_bytes, ticket.total_bytes)
	ticket.finished.emit()


func _fail(ticket: Ticket, reason: String) -> void:
	_failures[ticket.id] = reason
	ticket.phase = Stage.FAILED
	_report("内容包 %s 准备失败：%s" % [ticket.id, reason])
	_end_ticket(ticket, reason)


func _release_ticket(ticket: Ticket) -> void:
	if not _current(ticket):
		return
	ticket.refs -= 1
	if ticket.refs == 0:
		ticket.phase = Stage.NONE
		_end_ticket(ticket)
		if not _tasks.has(ticket.id):
			progress.emit(ticket.id, Stage.NONE, 0, 0)


func _end_ticket(ticket: Ticket, reason: String = "") -> void:
	# 先摘除这一轮，后清理文件和依赖；旧等待者醒来时不会采纳后一次 ensure 的状态。
	_tasks.erase(ticket.id)
	ticket.refs = 0
	ticket.terminal = true
	_clear_required_jobs(ticket)
	for job: Download.FileJob in ticket.pending_files.values():
		_download.cancel(job)
	ticket.pending_files.clear()
	# 等关卡退树、最后一个引用归还再删除文件，避免流式构建仍持有读取句柄。
	for result: Dictionary in ticket.files.values():
		_download.discard_file(result)
	ticket.files.clear()
	ticket.held.clear()
	for dep: Ticket in ticket.deps:
		_release_ticket(dep)
	ticket.deps.clear()
	# 等待者恢复时，失败原因和对外信号都应已发布。
	if ticket.phase == Stage.FAILED and _failures.get(ticket.id) == reason:
		progress.emit(ticket.id, Stage.FAILED, ticket.done_bytes, ticket.total_bytes)
		if _failures.get(ticket.id) == reason:
			failed.emit(ticket.id, reason)
	ticket.finished.emit()


func _clear_required_jobs(ticket: Ticket) -> void:
	for job: Download.FileJob in ticket.required_jobs:
		job.changed.disconnect(_update_progress.bind(ticket, job))
		_download.cancel(job)
		# 两个下载槽可能乱序完成。失败或取消时也要回收尚未来得及交给 ticket 的文件。
		if not ticket.files.has(job.spec["path"]):
			_download.discard_file(job.result)
	ticket.required_jobs.clear()


func _current(ticket: Ticket) -> bool:
	return _tasks.get(ticket.id) == ticket


func _report(msg: String) -> void:
	push_error("[content] " + msg)
	_errors.append(msg)
	if _errors.size() > MAX_ERRORS:
		_errors = _errors.slice(_errors.size() - MAX_ERRORS)


## 保留 PF-62a 的注入接口，避免其自检需要建立真实的违规内容包目录。
func _debug_put_desc(raw: Dictionary) -> bool:
	var parsed: Dictionary = ContentPack.normalize(raw, "")
	for message: String in parsed["errors"]:
		_report(message)
	if not parsed["ok"]:
		return false
	var desc: Dictionary = parsed["desc"]
	_descs[desc["id"]] = desc
	return true


func _debug_forget(pack: String) -> void:
	var ticket: Ticket = _tasks.get(pack)
	if ticket != null:
		ticket.phase = Stage.NONE
		_end_ticket(ticket)
	_descs.erase(pack)
	_failures.erase(pack)
