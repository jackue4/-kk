extends SceneTree
## PF-113c：验证实际生成的每条远景索引。共边反向一一抵消，外圈须逐个保留原始 2 米边，防止相邻块各选一档时漏缝。
const Lod := preload("res://scripts/tokyo_tower/tt_ground_lod.gd")
const Stream := preload("res://scripts/tokyo_tower/tt_mesh_stream.gd")
const Data := preload("res://scripts/tokyo_tower/tt_data.gd")
var _max_height := 0.0
var _max_normal := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var content := root.get_node("Content")
	content.call("ensure", "map_tokyo_tower")
	if not await content.call("wait_ready", "map_tokyo_tower"):
		quit(1)
		return
	# 只认隔离工程明确提供的独立旧版。普通自检不需要旧文件，也不能把同一份源码当成对照。
	var previous: GDScript
	var old_us := 0
	var new_us := 0
	if OS.get_cmdline_user_args().has("--pf113c-lod-compare"):
		var path := "res://_tasks/perf/pf113c_lod_old.gd"
		previous = load(path) as GDScript
		if previous == null or previous == Lod or FileAccess.get_file_as_string(path).replace("\r", "") == FileAccess.get_file_as_string("res://scripts/tokyo_tower/tt_ground_lod.gd").replace("\r", ""):
			printerr("PF113C LOD 缺少独立旧版")
			quit(1)
			return
	var stream := Stream.new()
	var ok := stream.open(Data.file_path("core_mesh.bin.gz"))
	var tri := 0
	for tile in 64:
		if not ok:
			break
		var arrays := stream.next_tile(false, 0)
		if arrays.is_empty():
			ok = false
			break
		var reduced: PackedInt32Array
		if previous == null:
			reduced = Lod.indices(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL])
		else:
			# 同一块共用顶点和法线。按奇偶块交换先后，计时只包两次同形式调用，逐项比较和拓扑检查在外。
			var original: PackedInt32Array
			for side in 2:
				var before := (tile & 1) == side
				var implementation: GDScript = previous if before else Lod
				var start := Time.get_ticks_usec()
				var result: PackedInt32Array = implementation.call("indices", arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL])
				var elapsed := Time.get_ticks_usec() - start
				if before:
					original = result
					old_us += elapsed
				else:
					reduced = result
					new_us += elapsed
			if original != reduced:
				printerr("PF113C LOD 新旧索引不一致 ", tile)
				ok = false
				break
		ok = _valid(reduced, arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL])
		if not ok:
			printerr("PF113C LOD 块校验失败 ", tile)
			break
		tri += reduced.size() / 3
	content.call("release", "map_tokyo_tower")
	ok = ok and stream.tile == 64 and stream.total == 64 and tri < 524288
	if previous != null:
		print("PF113C LOD compare=", ok, " tiles=", stream.tile, " old_us=", old_us, " new_us=", new_us)
	print("PF113C LOD topology=", ok, " triangles=", tri, " height=", _max_height, " normal=", _max_normal)
	quit(0 if ok else 1)


func _valid(ids: PackedInt32Array, v: PackedVector3Array, n: PackedVector3Array) -> bool:
	var edges := {}
	var used := PackedByteArray()
	used.resize(65 * 65)
	if ids.is_empty() or ids.size() % 3:
		return false
	var area := 0
	for k in range(0, ids.size(), 3):
		var a := ids[k]
		var b := ids[k + 1]
		var c := ids[k + 2]
		var twice := (b % 65 - a % 65) * (c / 65 - a / 65) - (c % 65 - a % 65) * (b / 65 - a / 65)
		if twice <= 0:
			return false
		area += twice
		for j in 3:
			var i := ids[k + j]
			var to := ids[k + (j + 1) % 3]
			if i < 0 or i >= used.size() or edges.has(Vector2i(i, to)):
				return false
			used[i] = 1
			if not edges.erase(Vector2i(to, i)):
				edges[Vector2i(i, to)] = true
	if area != 8192 or edges.size() != 256:
		return false
	for k in 64:
		if not (edges.has(Vector2i(k, k + 1)) and edges.has(Vector2i(4161 + k, 4160 + k))
				and edges.has(Vector2i(k * 65 + 64, k * 65 + 129)) and edges.has(Vector2i(k * 65 + 65, k * 65))):
			return false
	# 未入选的原点必须恰在新边中点，核对真实高度与法线偏差，不能只看总面数。
	for i in used.size():
		if used[i]:
			continue
		var odd_x := (i % 65) % 2 == 1
		var odd_z := (i / 65) % 2 == 1
		var step := 64 if odd_x and odd_z else (1 if odd_x else 65)
		if not (odd_x or odd_z) or not used[i - step] or not used[i + step]:
			return false
		_max_height = maxf(_max_height, absf(v[i].y - (v[i - step].y + v[i + step].y) * 0.5))
		_max_normal = maxf(_max_normal, (n[i] - (n[i - step] + n[i + step]) * 0.5).length())
	return _max_height <= 0.080001 and _max_normal <= 0.060001
