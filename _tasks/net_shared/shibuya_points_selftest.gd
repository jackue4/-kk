extends SceneTree
## PF-56e 一致性自检：同一进程里
##   1. 按客户端运行时路径进涩谷（city_test.tscn → city_level → city_raid 挂接 → raid_manager），取运行时几何对象实际用的点；
##   2. 清掉扫描缓存，再走离线导出路径重算一遍；
##   3. 两份都与 map_points/city/<mapVersion>.json 逐行（逐点）比对，并核对点数与 pointsHash。
## 用法（仓库根）：Godot --headless --path 游戏源码 --script res://_tasks/net_shared/shibuya_points_selftest.gd
## 打印 PF56E SELFTEST PASS / FAIL 与首个差异，失败非零退出。故意不写 class_name。

const Lib := preload("res://_tasks/net_shared/shibuya_points_lib.gd")
const RkGeo := preload("res://scripts/raid_kit/rk_geo.gd")
const SCENE := "res://scripts/city/city_test.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var errors := PackedStringArray()
	var version := Lib.map_version()
	var path := Lib.out_path(version)
	if not FileAccess.file_exists(path):
		_done(PackedStringArray(["缺少点表文件 " + path]))
		return
	var file_text := FileAccess.get_file_as_string(path)
	# 扫描结果按进程缓存：必须先跑运行时路径，保证运行时拿到的是它自己算的点
	if not RkGeo._pts_cache.is_empty():
		_done(PackedStringArray(["进程内扫描缓存非空，运行时结果不可信"]))
		return
	var t0 := Time.get_ticks_usec()
	change_scene_to_file(SCENE)
	var glue: Node = null
	for i in 3600:
		await process_frame
		var level := _find(root, "city_level.gd")
		if level != null and level.get("_raid_glue") != null:
			glue = level.get("_raid_glue")
			if glue.get("geo") != null and glue.get("raid") != null:
				break
			glue = null
	if glue == null:
		_done(PackedStringArray(["运行时进图失败（没等到 CityRaid 挂接）"]))
		return
	var runtime := Lib.collect(glue.get("geo"))
	var runtime_text := Lib.encode(runtime, version)
	print("PF56E runtime ready_ms=%.0f camps=%d sites=%d spawns=%d gates=%d lairs=%d" % [float(Time.get_ticks_usec() - t0) / 1000.0,
			(runtime["camps"] as Array).size(), (runtime["sites"] as Array).size(), (runtime["spawns"] as Array).size(),
			(runtime["gates"] as Array).size(), (runtime["lairs"] as Array).size()])
	var d := Lib.first_diff(file_text, runtime_text)
	if not d.is_empty():
		errors.append("运行时路径与导出文件不一致：" + d)
	# 离线路径：同进程清缓存重算（导出脚本用的就是它）
	RkGeo._pts_cache.clear()
	var env: Dictionary = await Lib.offline_geo(self)
	if env.is_empty():
		errors.append("离线路径加载失败")
	else:
		var offline_text := Lib.encode(Lib.collect(env["geo"]), version)
		d = Lib.first_diff(file_text, offline_text)
		if not d.is_empty():
			errors.append("离线路径与导出文件不一致：" + d)
		(env["level"] as Node).free()
	# 文件头的点数与哈希自洽
	var parsed: Variant = JSON.parse_string(file_text)
	if not parsed is Dictionary:
		errors.append("点表文件不是 JSON 对象")
	else:
		var j: Dictionary = parsed
		var counts: Dictionary = j.get("counts", {})
		for key: String in ["camps", "sites", "lairs", "spawns", "gates"]:
			if int(counts.get(key, -1)) != (j.get(key, []) as Array).size() or int(counts.get(key, -1)) != (runtime[key] as Array).size():
				errors.append("点数不符：" + key)
		var h := Lib.points_hash(Lib.canonical_lines(runtime, hash(str(runtime["mapId"]))))
		if str(j.get("pointsHash", "")) != h or str(j.get("mapVersion", "")) != version:
			errors.append("pointsHash / mapVersion 不符：文件 %s / %s，运行时 %s / %s" % [j.get("pointsHash"), j.get("mapVersion"), h, version])
	_done(errors)


func _done(errors: PackedStringArray) -> void:
	for e: String in errors:
		printerr("PF56E ", e)
	print("PF56E SELFTEST %s" % ("PASS" if errors.is_empty() else "FAIL（%d 处，首个：%s）" % [errors.size(), errors[0].get_slice("\n", 0)]))
	quit(0 if errors.is_empty() else 1)


func _find(n: Node, want: String) -> Node3D:
	var s: Script = n.get_script()
	if s != null and s.resource_path.ends_with(want):
		return n as Node3D
	for c: Node in n.get_children():
		var r := _find(c, want)
		if r != null:
			return r
	return null
