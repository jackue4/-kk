extends SceneTree
## PF-56e 涩谷离线点表导出：调客户端现成的确定性扫描（city_geo.gd / rk_geo.gd），写 map_points/city/<mapVersion>.json。
## 用法（仓库根）：Godot --headless --path 游戏源码 --script res://_tasks/net_shared/shibuya_points_export.gd [-- --check]
## --check 只读：重算结果与磁盘文件逐字节相同才通过，否则打印首个差异行并非零退出。
## 故意不写 class_name。

const Lib := preload("res://_tasks/net_shared/shibuya_points_lib.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var check := OS.get_cmdline_user_args().has("--check")
	var version := Lib.map_version()
	if version.length() != 16:
		_fail("读不到 pack.json 的 map_version")
		return
	var t0 := Time.get_ticks_usec()
	var env: Dictionary = await Lib.offline_geo(self)
	if env.is_empty():
		_fail("涩谷地图数据加载失败")
		return
	var t1 := Time.get_ticks_usec()
	var raw := Lib.collect(env["geo"])
	var t2 := Time.get_ticks_usec()
	var bad := Lib.problems(raw)
	if not bad.is_empty():
		_fail("; ".join(bad))
		return
	var text := Lib.encode(raw, version)
	var path := Lib.out_path(version)
	var old := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	print("PF56E load_ms=%.0f scan_ms=%.0f camps=%d sites=%d lairs=%d spawns=%d gates=%d bytes=%d" % [
			float(t1 - t0) / 1000.0, float(t2 - t1) / 1000.0, (raw["camps"] as Array).size(), (raw["sites"] as Array).size(),
			(raw["lairs"] as Array).size(), (raw["spawns"] as Array).size(), (raw["gates"] as Array).size(), text.to_utf8_buffer().size()])
	if check:
		if old.is_empty():
			_fail("缺少点表文件 " + path)
			return
		var diff := Lib.first_diff(old, text)
		if not diff.is_empty():
			_fail("点表已过期 %s\n%s" % [path, diff])
			return
		print("PF56E RESULT check=OK path=%s" % path)
	else:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Lib.OUT_DIR))
		if old != text:
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f == null:
				_fail("无法写入 " + path)
				return
			f.store_string(text)
			f.close()
		print("PF56E RESULT written=%s path=%s" % ["true" if old != text else "false(unchanged)", path])
	(env["level"] as Node).free()
	quit(0)


func _fail(msg: String) -> void:
	printerr("PF56E FAIL ", msg)
	print("PF56E RESULT FAIL")
	quit(1)
