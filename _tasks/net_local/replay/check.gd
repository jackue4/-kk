extends SceneTree
## 仅从本机文件导入服务端自检生成的卷，离线重放全程不创建连接，避免误用真实角色或写入存档。

const REPLAY := preload("res://scripts/net_v2/replay.gd")
const SYNC := preload("res://scripts/net_v2/sync.gd")
const TICKS := 600


func _initialize() -> void:
	var path := ProjectSettings.globalize_path("res://../artifacts/PF-45c-B2/city.json")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--replay-file="):
			path = arg.trim_prefix("--replay-file=")
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/map_shibuya/pack.json"))
	var expected := {"mapId": "city", "mapVersion": pack.map_version, "level": 90, "seat": 3, "seed": 1729,
		"recoveryId": 23, "dataVersion": FileAccess.get_file_as_string("res://_tasks/net_shared/out/data_version.txt").strip_edges()}
	if not _check(FileAccess.get_file_as_string(path), expected):
		printerr("PF45C FAIL ", path)
		quit(1)
		return
	print("PF45C PASS ticks=", TICKS, " replay=3 readonly=true")
	quit(0)


func _check(text: String, expected: Dictionary) -> bool:
	var player := REPLAY.new()
	if text.is_empty() or not player.open(text, expected):
		return false
	# 失败后不能继续读上一次成功装载的旧卷，错座、异版、乱序及末帧丢失同样止于首帧。
	for key in expected:
		var bad := expected.duplicate()
		bad[key] = "wrong" if bad[key] is String else int(bad[key]) + 1
		if player.open(text, bad) or not player.step(0).is_empty():
			return false
	var tape: Dictionary = JSON.parse_string(text)
	var frames: Array = tape.frames
	frames[10].tick = 11
	if player.open(JSON.stringify(tape), expected):
		return false
	frames[10].tick = 10
	var last: Dictionary = frames.pop_back()
	if player.open(JSON.stringify(tape), expected):
		return false
	frames.append(last)
	var saved: String = last.header
	last.header = "{}"
	if player.open(JSON.stringify(tape), expected) or not player.step(0).is_empty():
		return false
	last.header = saved
	# 从同一份桥接原件在客户端再录一次。校验链必须跨语言逐步一致，不能只比较终点。
	var recorder := REPLAY.new()
	if not recorder.begin_record(tape.header, expected):
		return false
	for row: Dictionary in frames:
		var packet: PackedByteArray = PackedByteArray() if row.intent == "" else row.intent.hex_decode()
		if not recorder.record(int(row.tick), packet, row.header, REPLAY._positions(row.positions)):
			return false
	var copy := recorder.finish_record()
	if copy.is_empty() or JSON.parse_string(copy).seal != tape.seal:
		return false
	var reference: Array = []
	for pass_id in 3:
		var start := Time.get_ticks_usec()
		if not player.open(text if pass_id == 0 else copy, expected) or not player.step(1).is_empty():
			return false
		var loaded := Time.get_ticks_usec() - start
		var sync := SYNC.new()
		var events: Array = []
		sync.notice.connect(func(event: Dictionary) -> void: events.append(int(event.kind)))
		var route: Array = []
		var times: Array[int] = []
		var moved := false
		for tick in range(TICKS + 1):
			start = Time.get_ticks_usec()
			var row := player.step(tick)
			if row.is_empty() or row.size() != 3 or row.has("intent") or row.has("packet"):
				return false
			var positions: PackedFloat32Array = row.positions
			if tick == 0:
				if row.kind != "baseline" or not sync.baseline(row.header, positions) or not sync.monster(40):
					return false
			elif row.kind != "frame" or not sync.frame(row.header, positions):
				return false
			times.append(Time.get_ticks_usec() - start)
			for i in range(0, positions.size(), 4):
				if int(positions[i]) == sync.self_id and positions[i + 1] > 22.0:
					moved = true
			route.append([tick, row.header, positions])
		if not moved or events.slice(0, 6) != [4, 2, 5, 6, 7, 3] or not player.step(TICKS + 1).is_empty():
			return false
		if pass_id > 0 and reference != route:
			return false
		reference = route
		times.sort()
		print("PF45C offline pass=", pass_id, " load_us=", loaded, " p50/p95/p99/max_us=",
			[times[300], times[570], times[594], times.back()], " events=", events.size())
	return true
