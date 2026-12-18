extends SceneTree
## 用主城正式入口验证涩谷按已就绪的文件建场。Python 夹具比较同一数据下的直读、下载和整文件对照。

const ContentScript := preload("res://scripts/content/content.gd")
const Download := preload("res://scripts/content/content_download.gd")

const PACK: String = "map_shibuya"
const GRID: String = "data/grid_layers.bin"
const EXPECTED_COUNTS: Array[int] = [950, 342, 306, 81]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var content: Node = root.get_node("Content")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var remote: bool = args.has("--content-download")
	var offline: bool = args.has("--pf63-offline")
	if remote:
		# 先核对 user:// 落在夹具目录，避免污染玩家缓存。
		var scratch: String = ""
		for arg: String in args:
			if arg.begins_with("--pf63-user-dir="):
				scratch = arg.trim_prefix("--pf63-user-dir=").replace("\\", "/").trim_suffix("/") + "/"
		var user_dir: String = ProjectSettings.globalize_path("user://").replace("\\", "/")
		if scratch.is_empty() or not user_dir.begins_with(scratch):
			_fail("user:// 未隔离：" + user_dir)
			return
	if change_scene_to_file("res://scenes/main.tscn") != OK:
		_fail("主城场景无法读取")
		return
	await scene_changed
	var main: Node = current_scene
	var hint: Label = main.get("level_ui").get("_loading")
	var download_failure: Array[String] = []
	var capture: Callable = func() -> void:
		if download_failure.is_empty() and hint.text.contains("下载失败："):
			download_failure.append(hint.text)
	process_frame.connect(capture)
	var rounds: int = 2 if remote and not offline else 1
	for round: int in range(rounds):
		await main.call("_enter_level", "city")
		await process_frame
		if offline:
			while bool(main.get("_switching")):
				await process_frame
			if main.get("level") != null or content.call("refcount", PACK) != 0 or download_failure.is_empty():
				_fail("断网后未提示原因、退回主城或归还引用")
				return
			print("PF63 OFFLINE PASS ", download_failure[0])
			break
		var city: Node = main.get("level")
		if city == null or not bool(city.get("_load_ready")) or content.call("refcount", PACK) != 1:
			_fail("未建成涩谷或入口未持有包")
			return
		var path: String = content.call("file_path", PACK, GRID)
		var data: Object = city.get("data")
		var prefix: String = "user://content/map_shibuya/" if remote else "res://content/map_shibuya/"
		if not path.begins_with(prefix) or path.get_base_dir() + "/" != data.get("package_dir"):
			_fail("地图读取目录与 Content 返回值不一致：" + path)
			return
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_buffer(4).get_string_from_ascii() != "CSG2":
			_fail("无法打开 Content 返回的 CSG2 路径")
			return
		var size: int = file.get_32()
		file.seek(20 + size)
		if file.get_16() != 0x8b1f:
			_fail("无法 seek 到 CSG2 第二层的 gzip 头")
			return
		file.close()
		var world: Node = city.get("world")
		var counts: Array[int] = [int(data.get("count")) - 1, 0, 0, 0]
		for child: Node in world.get_children():
			if child is MeshInstance3D and child.mesh != null:
				var label: String = String(child.name)
				if label.begins_with("T"):
					counts[1] += 1
				elif label.begins_with("G"):
					counts[2] += 1
					counts[3] += 1 if label.ends_with("_2") else 0
		if counts != EXPECTED_COUNTS:
			_fail("实建楼体或地面网格计数不符：" + str(counts))
			return
		# 采样实际查询，并核对临时压缩数据与句柄已释放，便于发现数据源或基线接错。
		var samples: Array = []
		for point: Vector2 in [Vector2.ZERO, Vector2(125.5, -39.0), Vector2(-487.5, 102.5), Vector2(715.0, 388.0)]:
			samples.append([data.call("height", point.x, point.y), data.call("bid_at", point.x, point.y),
				data.call("land_at", point.x, point.y), data.call("road_cov", point.x, point.y)])
		var whole: PackedByteArray = data.get("_grid_whole")
		var timings: Object = city.get("load_timings")
		var sections: Dictionary = timings.get("sections")
		if (not bool(data.get("layered_grid")) or data.get("_grid") != null or not whole.is_empty()
				or not sections.has_all(["分层栅格索引", "解压地形", "解压楼号", "解压地表", "地面网格"])):
			_fail("分层阶段或读取生命周期不符")
			return
		data = null
		world = null
		city = null
		await main.call("_return_to_hall")
		await process_frame
		if (main.get("level") != null or content.call("refcount", PACK) != 0
				or (remote and (not str(content.call("file_path", PACK, GRID)).is_empty() or not FileAccess.file_exists(path)))):
			_fail("离场未释放内容引用，或磁盘缓存不能复用")
			return
		print("PF63 DATA ", JSON.stringify({"counts": counts, "samples": samples}))
		print("PF63 PATH round=%d %s" % [round + 1, path])
	process_frame.disconnect(capture)
	if remote and not offline and not _check_temporary_cleanup():
		_fail("临时文件未按引用和未认领任务回收")
		return
	unload_current_scene()
	await process_frame
	await process_frame
	print("PF63 RESULT pass=true rounds=%d" % rounds)
	quit()


func _check_temporary_cleanup() -> bool:
	# 原生夹具里模拟 Web 两个完成结果，一个已交给票据，一个尚未认领。
	var isolated := ContentScript.new()
	root.add_child(isolated)
	var download := Download.new()
	isolated.add_child(download)
	isolated._download = download
	var ticket := ContentScript.Ticket.new()
	ticket.id = PACK
	ticket.refs = 2
	isolated._tasks[PACK] = ticket
	var names: Array[String] = ["data/owned.bin", "data/unclaimed.bin"]
	for rel: String in names:
		var path: String = "user://pf63_" + rel.get_file()
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			isolated.queue_free()
			return false
		file.close()
		var job := Download.FileJob.new()
		job.spec = {"path": rel}
		job.result = {"path": path, "temporary_path": path}
		job.changed.connect(isolated._update_progress.bind(ticket, job))
		ticket.required_jobs.append(job)
	ticket.files[names[0]] = ticket.required_jobs[0].result
	isolated.release(PACK)
	var held: bool = FileAccess.file_exists("user://pf63_owned.bin") and FileAccess.file_exists("user://pf63_unclaimed.bin")
	isolated.release(PACK)
	var removed: bool = not FileAccess.file_exists("user://pf63_owned.bin") and not FileAccess.file_exists("user://pf63_unclaimed.bin")
	# 混合包挂载后会出现 pack.json，在网页重进仍应先准备外置 data/。
	isolated._remote = true
	var packaged: bool = isolated._is_local(PACK)
	isolated._descs[PACK] = {"files": {}}
	var external: bool = not isolated._is_local(PACK)
	isolated.queue_free()
	if held and removed and packaged and external:
		print("PF63 LIFECYCLE PASS temporary_release=true remote_origin=true")
		return true
	return false


func _fail(reason: String) -> void:
	push_error("PF63 RESULT pass=false " + reason)
	quit(1)
