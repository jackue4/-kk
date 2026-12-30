extends SceneTree
## PF-56h 静态点表导出：调现成的确定性扫描写点表（路径见 map_points_lib.gd 的 out_path）。
## 一般由 map_points.py 调用（它先登记 geometryVersion）。单独用法（仓库根）：
## Godot --headless --path 游戏源码 --script res://_tasks/net_shared/map_points_export.gd -- --map=sfgate|tokyo_tower|city [--check] [--tier=mobile|desktop]
## --check 只读，与磁盘文件逐字节相同才通过。
## 手机档和桌面档各扫一遍，点位相同才写成通用表；不同就打印差异，按该图在 map_points_lib.gd 里的默认档出表（旧金山 = 手机档），
## 没有默认档就失败、不写文件。--tier 临时换一档。只给一档出的表，另一档的客户端照旧扫描。涩谷不重新编码：核对 PF-56e 的点表仍与扫描一致后，原样放进内容包，保证双端同一份字节。
## 故意不写 class_name。

const Lib := preload("res://_tasks/net_shared/map_points_lib.gd")
const Points := preload("res://scripts/raid_kit/rk_points.gd")
const Shibuya := preload("res://_tasks/net_shared/shibuya_points_lib.gd")

var _id := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_id = Lib.arg("map")
	if not Lib.MAPS.has(_id):
		_fail("--map 要写 sfgate、tokyo_tower 或 city")
		return
	var res := {}
	if _id == "city":
		res = await _city()
	else:
		res = await _build()
	if res.has("error"):
		_fail(str(res["error"]))
		return
	var text := str(res["text"])
	var path := Lib.out_path(_id)
	var old := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	# 旧金山新表在 Windows 工作区按 CRLF 写入，Git 检出可为 LF，校验只消除这一种平台差异。
	# 涩谷原表与内容包同样允许 Git 按 LF 检出，输出仍写统一的 CRLF。
	if _id in ["sfgate", "city"]:
		text = text.replace("\r\n", "\n").replace("\n", "\r\n")
		old = old.replace("\r\n", "\n").replace("\n", "\r\n")
	var head: Dictionary = JSON.parse_string(text)
	print("PF56H %s %s tier=%s pointsHash=%s bytes=%d sha256=%s" % [_id, Lib.counts(res["raw"]), str(head.get("tier", "any")),
			str(head["pointsHash"]), text.to_utf8_buffer().size(), text.sha256_text()])
	if OS.get_cmdline_user_args().has("--check"):
		if old.is_empty():
			_fail("缺少点表 " + path)
			return
		if old != text:
			_fail("点表已过期，要重导 %s\n%s" % [path, Shibuya.first_diff(old, text)])
			return
		print("PF56H RESULT %s check=OK path=%s" % [_id, path])
	else:
		if old != text:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f == null or not f.store_string(text):
				_fail("无法写入 " + path)
				return
			f.close()
		print("PF56H RESULT %s written=%s path=%s" % [_id, str(old != text), path])
	quit(0)


func _build() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(Lib.GEOMETRY)) if FileAccess.file_exists(Lib.GEOMETRY) else null
	var version := str((parsed as Dictionary).get(_id, "")) if parsed is Dictionary else ""
	if version.length() != 16:
		return {"error": "没有登记 geometryVersion，先跑 map_points.py"}
	var only := Lib.default_tier(_id)
	if not ["", "mobile", "desktop"].has(only):
		return {"error": "档位只能是 mobile 或 desktop"}
	# 先扫陪比的一档并释放，再扫出表的一档：旧金山整关进树，破坏系统只认一个当前关卡
	var mobile := only != "desktop"
	var other: Dictionary = await Lib.scan(self, _id, not mobile)
	if other.is_empty():
		return {"error": "地图数据或关卡加载失败"}
	var other_raw: Dictionary = other["raw"]
	# 两档都要查自己的真实地面。原始档位差异仍按纠偏前的点表比对，不用投影掩盖战损差异。
	var other_export := Lib.sf_export(other_raw, other["geo"], other["level"]) if _id == "sfgate" else {}
	(other["level"] as Node).free()
	if other_export.has("error"):
		return other_export
	var env: Dictionary = await Lib.scan(self, _id, mobile)
	if env.is_empty():
		return {"error": "地图数据或关卡加载失败"}
	var raw: Dictionary = env["raw"]
	var tiers := ["手机档", "桌面档"] if mobile else ["桌面档", "手机档"]
	var d := Lib.diff_all(raw, other_raw)
	for line: String in d:
		print("PF56H %s %s / %s：%s" % [_id, tiers[0], tiers[1], line])
	if not d.is_empty():
		print("PF56H %s %s %s；%s %s" % [_id, tiers[0], Lib.counts(raw), tiers[1], Lib.counts(other_raw)])
	if _id == "sfgate":
		var corrected := Lib.sf_export(raw, env["geo"], env["level"])
		if corrected.has("error"):
			(env["level"] as Node).free()
			return corrected
		# 两档出现不同纠偏时也不允许冒充通用表，保留每张图既定的档位策略。
		raw = corrected["raw"]
		if d.is_empty():
			d = Lib.diff_all(raw, other_export["raw"])
	var out := {}
	if not d.is_empty() and only.is_empty():
		out = {"error": "手机档与桌面档点位不同，又没定以哪档为准，未写文件"}
	else:
		var text := Lib.encode(raw, env["geo"], _id, "any" if d.is_empty() else only, version)
		# 写出去之前先还原一遍，必须和经校正的出表结果逐值相等，防止小数位数丢精度或漏字段
		var back := Points.decode(text, env["geo"], true)
		if back.has("error"):
			out = {"error": "还原失败：" + str(back["error"])}
		else:
			var lost := Lib.diff_all(raw, back["points"])
			if lost.is_empty():
				out = {"raw": raw, "text": text}
			else:
				out = {"error": "还原结果与扫描不一致：" + "；".join(lost)}
	(env["level"] as Node).free()
	return out


func _city() -> Dictionary:
	var src := Shibuya.out_path(Shibuya.map_version())
	if not FileAccess.file_exists(src):
		return {"error": "缺少 PF-56e 点表 %s，先跑 shibuya_points_export.gd" % src}
	var text := FileAccess.get_file_as_string(src)
	var env: Dictionary = await Lib.scan(self, "city", true)
	if env.is_empty():
		return {"error": "地图数据加载失败"}
	var raw: Dictionary = env["raw"]
	var back := Points.decode(text, env["geo"], true)
	(env["level"] as Node).free()
	if back.has("error"):
		return {"error": "PF-56e 点表还原失败：" + str(back["error"])}
	var lost := Lib.diff_all(raw, back["points"])
	if not lost.is_empty():
		return {"error": "PF-56e 点表与扫描不一致：" + "；".join(lost)}
	return {"raw": raw, "text": text}


func _fail(msg: String) -> void:
	printerr("PF56H FAIL 地图 %s：%s" % [_id, msg])
	print("PF56H RESULT %s FAIL" % _id)
	quit(1)
