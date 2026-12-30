extends SceneTree
## PF-56h 双重自检：同一进程里用真实进图路径反复进同一张图，拿运行时实际用的点，与离线重扫、点表经加载器还原的结果逐值比对。
##   1 冷启动（缓存空，强制扫描）  2 重进（沿用进程缓存）  3 清缓存后重进（再扫一遍）
##   4 离线路径重扫  5 点表经 rk_points.decode 还原  6 改坏的点表必须被拒绝
##   点表只给一档出的图（旧金山），在另一档下 5 改为查「必须因档位不符被拒绝」，7 必须仍走扫描
##   7 清缓存、放开点表再进一次（适配当前档位时必须实际读表）
## 用法（仓库根）：Godot --headless --path 游戏源码 --script res://_tasks/net_shared/map_points_selftest.gd -- --map=sfgate|tokyo_tower|city --max-lv --profile-tag=pf56h [--web-tier]
## 不带 --web-tier 走桌面画质档，带上走手机档，两档都要跑。打印 PF56H SELFTEST PASS / FAIL，失败非零退出。故意不写 class_name。

const Lib := preload("res://_tasks/net_shared/map_points_lib.gd")
const Points := preload("res://scripts/raid_kit/rk_points.gd")
const RkGeo := preload("res://scripts/raid_kit/rk_geo.gd")
const WAIT_MS := 240000

var _errors := PackedStringArray()
var _id := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_id = Lib.arg("map")
	var path := Lib.out_path(_id) if Lib.MAPS.has(_id) else ""
	if path.is_empty() or not FileAccess.file_exists(path):
		_errors.append("--map 不对或缺少点表 " + path)
		_done()
		return
	if not RkGeo._pts_cache.is_empty():
		_errors.append("进程内扫描缓存非空，运行时结果不可信")
		_done()
		return
	Points.scan_only = true
	var first: Dictionary = await _enter("冷启动")
	if first.is_empty():
		_done()
		return
	var base: Dictionary = first["raw"]
	await _leave()
	# 缓存没清，这一次拿到的必须是冷启动留下的
	if not _cached():
		_errors.append("离开关卡后进程缓存不全，重进测不到缓存路径")
	var again: Dictionary = await _enter("重进")
	_compare("重进", base, again)
	await _leave()
	RkGeo._pts_cache.clear()
	var rescan: Dictionary = await _enter("清缓存重进")
	_compare("清缓存重进", base, rescan)
	await _leave()

	# 缓存、冷启动和离线扫描比较原样本。只有实际接受该档点表时，才改用严格核过的出表副本。
	var expected := base
	var env: Dictionary = await Lib.scan(self, _id, bool(first["mobile"]))
	var text := FileAccess.get_file_as_string(path)
	var head: Variant = JSON.parse_string(text)
	# 涩谷第 1 版没有 tier，两档通用
	var tier := str((head as Dictionary).get("tier", "any")) if head is Dictionary else "any"
	var fits := tier == "any" or tier == ("mobile" if bool(first["mobile"]) else "desktop")
	if env.is_empty():
		_errors.append("离线路径加载失败")
	else:
		_compare("离线重扫", base, env)
		if _id == "sfgate":
			var published := Lib.sf_export(env["raw"], env["geo"], env["level"])
			if published.has("error"):
				_errors.append(str(published["error"]))
			else:
				var corrected: Dictionary = published["raw"]
				# 逐项还原获准变动的位置，连同营地顺序、点数和收益字段一起与独立的冷启动扫描比对。
				var restored := corrected.duplicate(true)
				for i: int in published["changed"]:
					restored["sites"][i]["pos"] = base["sites"][i]["pos"]
				_compare("纠偏回填原坐标", base, {"raw": restored})
				if fits:
					expected = corrected
		var back := Points.decode(text, env["geo"], true)
		if not fits:
			if str(back.get("error", "")).contains("画质档"):
				print("PF56H %s 点表只给 %s 档，本档已按预期拒绝" % [_id, tier])
			else:
				_errors.append("点表只给 %s 档，本档却没有因档位被拒绝" % tier)
		elif back.has("error"):
			_errors.append("点表还原失败：" + str(back["error"]))
		else:
			_compare("点表还原", expected, {"raw": back["points"]})
		if fits:      # 档位不符时先被档位拦下，测不到其余几类
			_reject(text, env["geo"])
		(env["level"] as Node).free()

	RkGeo._pts_cache.clear()
	Points.scan_only = false
	Points.last = ""
	var loaded: Dictionary = await _enter("放开点表进图")
	_compare("放开点表进图", expected, loaded)
	match Points.last:
		# 三图已正式登记，漏挂加载器或清单会掩盖运行时仍在扫描的问题。
		"table" when fits:
			print("PF56H %s 真实进图已读点表" % _id)
		"scan" when not fits:
			print("PF56H %s 本档不用点表，按预期走扫描" % _id)
		_:
			_errors.append("加载器已接上但没用点表（%s），看前面的告警" % Points.last)
	# 最后一次读表也可能先于东京预热结束，退出前让试玩脚本完成切图并释放场景。
	if _id == "tokyo_tower":
		await _leave()
	_done()


## 走真实进图路径，返回 {"raw", "mobile"}，失败返回空字典
func _enter(step: String) -> Dictionary:
	var e: Dictionary = Lib.MAPS[_id]
	change_scene_to_file(str(e["scene"]))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < WAIT_MS:
		await process_frame
		var level := _find(root, str(e["level"]))
		if level == null:
			continue
		var raid: Variant = level.get("raid")
		if not raid is Node or (raid as Node).get("geo") == null:
			continue
		# 管理器建好时五类点都已问过，这里必须全在缓存里；否则 collect 会替运行时补算，测不出顺序问题
		if not _cached():
			_errors.append(step + "：管理器建好后还有点位没算")
		var mobile: bool = level.get("mobile") == true
		var raw := Lib.collect((raid as Node).get("geo"))
		print("PF56H %s %s %d ms 画质档=%s %s" % [_id, step, Time.get_ticks_msec() - t0, "mobile" if mobile else "desktop", Lib.counts(raw)])
		return {"raw": raw, "mobile": mobile}
	_errors.append(step + "：等不到关卡挂上搜打撤")
	return {}


func _leave() -> void:
	if current_scene != null:
		# 三张试玩图都能先给出点表。东京还在等待 prewarm 时拆场，会让协程恢复到已销毁的对象。
		var deadline := Time.get_ticks_msec() + WAIT_MS
		# 东京试玩入口会与大厅开机或补预热并行，切图结束时大厅可能仍在用替身贴图，不能只看上轮已完成的 Warm.done。
		const PixelSheet := preload("res://scripts/pixel_sheet.gd")
		while (bool(current_scene.get("_switching")) or (_id == "tokyo_tower" and PixelSheet.hold_stub)) and Time.get_ticks_msec() < deadline:
			await process_frame
		if bool(current_scene.get("_switching")) or (_id == "tokyo_tower" and PixelSheet.hold_stub):
			_errors.append(_id + " 切图或预热未能结束")
		elif _id in ["sfgate", "tokyo_tower"]:
			# 旧金山有两秒后的定位，东京有延时释放特效的回调，拆场前先等它们落完。
			await create_timer(2.2).timeout
	unload_current_scene()
	for _i in 5:
		await process_frame
	# 三条试玩入口都销毁整个 Main 再重建，静态音效池不能跨场景复用已释放的播放器。
	const Sfx := preload("res://scripts/sfx.gd")
	Sfx._pool.clear()
	Sfx._next = 0


func _cached() -> bool:
	for k: String in Points.KEYS:
		if not RkGeo._pts_cache.has(_id + "|" + k):
			return false
	return true


func _compare(step: String, base: Dictionary, got: Dictionary) -> void:
	if got.is_empty():
		return      # 进图失败已经记过
	var d := Lib.diff_all(base, got["raw"])
	print("PF56H %s 对照样本 对 %s：%s" % [_id, step, "逐点一致" if d.is_empty() else "不一致"])
	for line: String in d:
		_errors.append("%s 与对照样本不一致：%s" % [step, line])


## 点表坏了要整表拒绝，加载器才会退回扫描
func _reject(text: String, geo: RefCounted) -> void:
	var at := text.find("\"pos\":[") + 7
	var cases := {
		"截断": text.substr(0, text.length() >> 1),
		"改坐标": text.substr(0, at) + "1" + text.substr(at),
		"换地图": text.replace("\"mapId\": \"%s\"" % _id, "\"mapId\": \"nyc\""),
		"改种子": text.replace("\"seed\": ", "\"seed\": 9"),
	}
	# 地图重烘焙、关卡表改动后没重导，必须认得出来。涩谷按 mapVersion 认，其余图按来源文件和关卡表认
	if _id == "city":
		cases["旧版本"] = text.replace("\"mapVersion\": \"", "\"mapVersion\": \"0")
	else:
		cases["数据换过"] = text.replace("\"sha256\":\"", "\"sha256\":\"0")
		cases["关卡表改过"] = text.replace("\"specHash\": \"", "\"specHash\": \"0")
	for nm: String in cases:
		var bad := str(cases[nm])
		var res := Points.decode(bad, geo, true)
		if bad == text or not res.has("error"):
			_errors.append("坏点表没有被拒绝：" + nm)
		else:
			print("PF56H %s 坏点表 %s 已拒绝：%s" % [_id, nm, str(res["error"])])


func _done() -> void:
	for e: String in _errors:
		printerr("PF56H 地图 %s：%s" % [_id, e])
	print("PF56H SELFTEST %s %s" % [_id, "PASS" if _errors.is_empty() else "FAIL（%d 处，首个：%s）" % [_errors.size(), _errors[0]]])
	quit(0 if _errors.is_empty() else 1)


func _find(n: Node, want: String) -> Node3D:
	var s: Script = n.get_script()
	if s != null and s.resource_path.ends_with(want):
		return n as Node3D
	for c: Node in n.get_children():
		var r := _find(c, want)
		if r != null:
			return r
	return null
