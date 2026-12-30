extends SceneTree
## 与 tests/sv31_floor.test.ts 共用同一次房间输出。离线动画生成的堆高不能充当房间预期值。
## 用 --sv31-file= 指定 SV31_CITY_JSON 的绝对路径。此脚本只在隔离工程中运行，不写玩家设置。
const View := preload("res://scripts/net_v2/city_view.gd")
const Quality := preload("res://scripts/quality.gd")
const City := preload("res://scripts/city/city_dk.gd")
const TICKS := [0, 1, 10, 27, 28, 30, 45, 47, 48, 49, 60, 76, 77, 78, 80, 120]
const CUTS := {4: 0, 19: 0, 20: 0, 21: -8}
const CHAIN := [51, 52, 72, 83, 84, 100, 107, 108, 130, 140, 145, 150, 154, 155, 158, 159, 160, 164, 167]
const NEAR := Vector3(80, 12, -70)
const FAR := Vector3(-730, 12, 730)
var errors := 0
var points := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		errors += 1
		if errors <= 12:
			push_error("SV31 " + why)


func _run() -> void:
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sv31-file="):
			path = arg.trim_prefix("--sv31-file=")
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not source is Dictionary or source.get("map") != "city" or source.get("mapVersion") != View.Damage.MAP_VERSION \
			or source.get("geometryVersion") != View.Damage.GEOMETRY_VERSION or source.get("roomSeed") != 1216111 \
			or not source.get("samples") is Array or source.samples.size() != TICKS.size():
		push_error("SV31 缺少同版房间样本")
		quit(1)
		return
	var city := View.new()
	root.add_child(city)
	if not await city.prepare_view():
		push_error("SV31 涩谷分层或楼号预备失败")
		quit(1)
		return
	# 让首包前就能固定机位和名额，避免时序不同把远景当成近景。用正式入口建池、校包和改站面。
	Quality.baseline = false
	Quality._items.clear()
	city._room_prepare_dk()
	for mode: String in ["high", "low", "cap1", "far", "return", "rejoin"]:
		await _replay(city, source.samples, mode)
		if errors:
			break
	_check(points == TICKS.size() * CUTS.size() * 6 * 2, "样本未跑全")
	city.queue_free()
	await process_frame
	print("SV31 FLOOR ", "PASS" if not errors else "FAIL", " points=", points, " errors=", errors)
	quit(1 if errors else 0)


func _replay(city: View, samples: Array, mode: String) -> void:
	var full := mode == "rejoin"
	var rid := 2 if full else 1
	var quality := "high" if mode in ["high", "cap1"] else "low"
	Quality._id = quality
	Quality._preset = Quality.PRESETS[quality]
	var pages := 0
	var first_falls := 0
	for i in TICKS.size():
		var row: Dictionary = samples[i]
		var tick: int = TICKS[i]
		var label := "%s tick=%d " % [mode, tick]
		if row.tick != tick or row.baseline.is_empty() or row.points.size() != CUTS.size():
			_check(false, label + "取样步不完整")
			return
		# 重连样本每次从空池接收独立全量，不能沿用上一帧连锁或瓦砾来掩盖漏片。
		if full or tick == 0:
			city.dk_city.reset()
			city._room_bind_dk()
			city.room_damage_reset(rid, tick)
			await process_frame
		var w := city.dk_city.dk
		w.apply_quality()
		w.max_falls = 3 if mode in ["high", "low"] else 1
		w._cam = FAR if mode == "far" or (mode == "return" and tick < 15) else NEAR
		_check(w.room_authority and w.compact == (quality == "low"), label + "档位或权威")
		var packets: Array = row.baseline if full else row.events
		for packet: Dictionary in packets:
			city.room_damage_tick(int(packet.tick))
			if not city.room_damage(packet, rid):
				_check(false, label + "正式收包失败，片号 %d" % packet.part)
				return
			pages += 1
			# 同一栋楼会继续坍塌。第 45 步样本合并了 37、38、43 三次截断，须逐包核对。
			if not full:
				_chain_cuts(city, int(packet.tick), label)
		city.room_damage_tick(tick)
		var seq := int(row.baseline[0].lastSeq)
		_check(city._room_damage.last_seq == seq and w == city.dk_city.dk, label + "序号或网格换代")
		# 先比权威查询，再把截断和挖洞队列跑空复查，覆盖断面到达、堆高落定和消退的边界。
		_compare(city, row, label + "提交 ")
		w.soft_us = 0
		w.blast_budget_us = 1000000
		for step in 1024:
			if w.collapses_pending() == 0 and w.blasts_pending() == 0:
				break
			w._tick_collapse()
			w._drain_blasts()
		w._tick_falls(0.05)
		_check(not w.collapses_pending() and not w.blasts_pending(), label + "表现积压")
		_compare(city, row, label + "表现 ")
		if tick == 1:
			first_falls = w._live_falls()
			_check(first_falls == (0 if mode in ["far", "return"] else w.max_falls), label + "动画数 %d" % first_falls)
		_chain_cuts(city, tick, label)
		for op: int in CHAIN:
			if op <= seq:
				_check(w.g.op_s.has(City.replay_seed(1216111, op)), label + "缺连锁 %d" % op)
		if errors:
			return
	_check(pages == (33 if full else 25), mode + " 分片数")
	print("SV31 ", mode, " pages=", pages, " first_falls=", first_falls, " seq=", city._room_damage.last_seq, " chain=", CHAIN.size())


func _chain_cuts(city: View, tick: int, label: String) -> void:
	if tick >= 28:
		var height := 0.0 if tick >= 43 else (8.0 if tick >= 38 else 16.0)
		_check(city.world.cut[77] == height, label + "连锁 77 步 %d" % tick)
	if tick >= 37:
		_check(city.world.cut[78] == 0.0, label + "连锁 78 步 %d" % tick)


func _compare(city: View, row: Dictionary, label: String) -> void:
	var seen := {}
	for p: Dictionary in row.points:
		var b := int(p.b)
		if not CUTS.has(b) or seen.has(b):
			_check(false, label + "楼号重复或不匹配")
			return
		seen[b] = true
		var expected := float(p.floor)
		var actual := city.floor_at(p.x, p.z, p.y)
		var solid := city.world.solid_at(Vector3(p.x, 3.0, p.z))
		var where := label + "楼 %d " % b
		_check(absf(actual - expected) < 0.001 and absf(city.floor_at(p.x, p.z) - expected) < 0.001,
				where + "落脚 %.5f / %.5f" % [actual, expected])
		_check(solid == (expected > 3.0), where + "三米碰撞")
		if row.tick > 0:
			_check(city.world.cut[b] == float(CUTS[b]), where + "权威断面")
			_check(absf(city.ground(p.x, p.z) - expected) < 0.001, where + "瓦砾地面")
		points += 1
