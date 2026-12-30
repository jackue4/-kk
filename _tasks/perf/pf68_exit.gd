extends SceneTree
## 只隔离脚本加载顺序。真进图仍用 PF-62b，避免另造退场流程改变持有者。
## --headless --verbose -s res://_tasks/perf/pf68_exit.gd -- --pf68-load=main,city

const CASES := {
	"main": "res://scripts/main.gd",
	"city": "res://scripts/city/city_level.gd",
	"warm": "res://scripts/warmup.gd",
	"scene": "res://scenes/main.tscn",
	"hub": "res://scripts/hub_hall.gd",
	"combat": "res://scripts/combat.gd",
	"world": "res://scripts/city/city_world.gd",
	"dk": "res://scripts/city/city_dk.gd",
}


func _initialize() -> void:
	_run.call_deferred()


func _load_group(keys: PackedStringArray) -> bool:
	# 与入口一样让前一份脚本保持到后续脚本编译完成，函数返回时自然释放，不清静态表。
	var held: Array[Resource] = []
	for key: String in keys:
		var path: String = CASES.get(key, "")
		if path.is_empty():
			if not key.ends_with(".gd") or ".." in key or ":" in key or "\\" in key or key.begins_with("/"):
				push_error("PF68 未知脚本 " + key)
				return false
			path = "res://scripts/" + key
		var before := ResourceLoader.has_cached(path)
		var resource: Resource = load(path)
		if resource == null or (resource is GDScript and not (resource as GDScript).can_instantiate()):
			push_error("PF68 脚本或主场景加载失败 " + path)
			return false
		held.append(resource)
		print("PF68 LOAD ", key, " cached_before=", before, " id=", resource.get_instance_id())
	return true


func _static_ids() -> void:
	# 旧退出日志只列原生类。仅查询已加载脚本并打印三个候选对象的编号，能与同进程 verbose 逐一匹配。
	for pair: Array in [
		["spell_projectile.gd", "_target_groups"],
		["combat/combat_registry.gd", "_all_groups"],
		["inherit/inherit_store.gd", "_rng"],
	]:
		var script := ResourceLoader.get_cached_ref("res://scripts/" + str(pair[0])) as GDScript
		if script == null:
			continue
		var candidate := script.get(StringName(pair[1])) as RefCounted
		if candidate != null:
			print("PF68 STATIC ", pair[0], ".", pair[1], " id=", candidate.get_instance_id())


func _run() -> void:
	var order := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf68-load="):
			order = arg.trim_prefix("--pf68-load=")
	if order.is_empty():
		push_error("PF68 请指定 --pf68-load=none 或逗号分隔的脚本，如 main,city")
		quit(1)
		return
	var keys := PackedStringArray() if order == "none" else order.split(",", false)
	var ok := _load_group(keys)
	await process_frame
	await process_frame
	_static_ids()
	# 此时静态表仍归脚本语言层，只有引擎完成清理后的退出日志才算残留。
	print("PF68 EXIT order=", order, " loaded=", ok, " live_before_quit=", Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	quit(0 if ok else 1)
