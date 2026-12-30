extends SceneTree
## 不预载任何游戏类，分开记录入口场景冷读取与实例化。实例不进树，避免离线脚本伪造网页入房或预热。

var paths := PackedStringArray()
var held := {}


func _scan(dir: String) -> void:
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			paths.append(dir.path_join(file))
	for child in DirAccess.get_directories_at(dir):
		_scan(dir.path_join(child))


func _record(stage: String, elapsed: int, memory: int) -> void:
	# 只问引擎当前是否持有，不用 load 探测缺失项，避免审计本身把延后脚本变成常驻。
	var added := PackedStringArray()
	for path in paths:
		if not held.has(path) and ResourceLoader.has_cached(path):
			held[path] = true
			added.append(path.trim_prefix("res://scripts/"))
	print("PF160 ", JSON.stringify({"stage": stage, "us": elapsed, "static_delta": memory,
			"count": added.size(), "scanned": paths.size(), "added": added}))


# 隔离试验先保留入口的其他直接脚本，再各补读一次候选，避免把共享依赖的耗时重复归给三组。
var kept: Array[Resource] = []


func _group(stage: String, items: Array) -> bool:
	var mem := OS.get_static_memory_usage()
	var start := Time.get_ticks_usec()
	for item: String in items:
		var path := "res://scripts/" + item
		if not paths.has(path):
			return false
		var res := ResourceLoader.load(path)
		if res == null:
			return false
		kept.append(res)
	_record(stage, Time.get_ticks_usec() - start, OS.get_static_memory_usage() - mem)
	return true


func _split(path: String) -> bool:
	var order: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not order is Array or not _group("rest", order):
		return false
	var check := ["net.gd", "net_v2/dragon_view.gd", "net_v2/fajue_view.gd"]
	if OS.get_cmdline_user_args().has("--pf160-reverse"):
		check.reverse()
	for item: String in check:
		if not _group(item, [item]):
			return false
	return true


func _initialize() -> void:
	_scan("res://scripts")
	_record("before", 0, 0)
	# 只有显式传入扫描器产生的直连表才改顺序，普通冷启动记录不被拆分试验污染。
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pf160-split=") and not _split(arg.trim_prefix("--pf160-split=")):
			quit(3)
			return
	var start_mem := OS.get_static_memory_usage()
	var start := Time.get_ticks_usec()
	var scene := ResourceLoader.load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
	_record("load", Time.get_ticks_usec() - start, OS.get_static_memory_usage() - start_mem)
	if scene == null or not scene.can_instantiate():
		quit(1)
		return
	start_mem = OS.get_static_memory_usage()
	start = Time.get_ticks_usec()
	var main := scene.instantiate()
	_record("instance", Time.get_ticks_usec() - start, OS.get_static_memory_usage() - start_mem)
	if main == null or main.get_script() == null or not held.has("res://scripts/main.gd"):
		quit(2)
		return
	main.free()
	quit()
