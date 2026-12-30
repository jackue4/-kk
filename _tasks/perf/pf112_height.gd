extends SceneTree
## PF-112 用 --pf112-data=<冻结的 city_data.gd 绝对路径>。两侧载入同一份实图，避免街景脚本共用新版取高漏掉差异。
const Data := preload("res://scripts/city/city_data.gd")
const FROZEN := "cbfa668a7efdd9a47c38737683281198568c64bcf6d1c1446023a150e7b20c0a"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pf112-data="):
			path = arg.trim_prefix("--pf112-data=")
	if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != FROZEN:
		printerr("PF112 HEIGHT 需要冻结的取高源码")
		quit(2)
		return
	var prior := GDScript.new()
	prior.source_code = FileAccess.get_file_as_string(path)
	if prior.source_code == FileAccess.get_file_as_string("res://scripts/city/city_data.gd") or prior.reload() != OK:
		quit(2)
		return
	var content := root.get_node("Content")
	if not content.call("ensure", Data.PACK) and not await content.call("wait_ready", Data.PACK):
		quit(2)
		return
	var d := Data.new()
	var ok := await d.load_all(null, self)
	if ok:
		ok = _compare(prior.new(), d)
	content.call("release", Data.PACK)
	await process_frame
	print("PF112 HEIGHT ok=", ok)
	quit(0 if ok else 1)


# 两个脚本都走同一动态入口，使用原始双精度坐标，避免 Vector2 或哈希掩盖低位变化。
func _sample(d: Variant, points: PackedFloat64Array) -> PackedByteArray:
	var out := PackedFloat64Array()
	out.resize(points.size() >> 1)
	for i in out.size():
		out[i] = d.height(points[2 * i], points[2 * i + 1])
	return out.to_byte_array()


func _compare(old: Variant, d: Data) -> bool:
	var points := PackedFloat64Array()
	var props := d.props()
	for kind: String in ["lamps", "signals", "poles", "trees", "hedges"]:
		for row: Array in props[kind]:
			points.append(float(row[0]))
			points.append(float(row[2]))
	if points.size() != 5918 * 2 or d.terr.size() != d.n * d.n * 2 or d.period <= 0.0:
		return false
	old.n = d.n
	old.half = d.half
	old.period = d.period
	old.terr = d.terr
	var expected := _sample(old, points)
	if _sample(d, points) != expected:
		return false
	# 预热后交错取样，比较放在计时外。只看同一批点位的取高工作，不把这段当作整图时间。
	var before := 0
	var after := 0
	for i in 16:
		var first := (i % 4 == 0 or i % 4 == 3)
		var source: Variant = old if first else d
		var start := Time.get_ticks_usec()
		var values := _sample(source, points)
		var elapsed := Time.get_ticks_usec() - start
		if values != expected:
			return false
		if first:
			before += elapsed
		else:
			after += elapsed
	# 接缝两侧、多周期、非循环末行末列都单测。最后另造高位为 1 的邻值，覆盖奇列非四字节对齐。
	var edges := PackedFloat64Array()
	var half := d.period * 0.5
	for edge in [-d.period * 2.5, -half, -0.5, 0.5, half, d.period * 2.5]:
		for dx in [-0.000001, 0.0, 0.000001]:
			edges.append(edge + dx)
			edges.append(-edge + dx)
	if _sample(old, edges) != _sample(d, edges):
		return false
	old.period = 0.0
	d.period = 0.0
	if _sample(old, edges) != _sample(d, edges):
		return false
	var bytes := PackedByteArray()
	bytes.resize(32)
	for i in 16:
		bytes.encode_u16(i * 2, 65535 - i if i % 2 else i)
	d.n = 4
	d.half = 2
	d.terr = bytes
	old.n = d.n
	old.half = d.half
	old.terr = bytes
	edges.append(0.125)
	edges.append(-0.25)
	print("PF112 HEIGHT points=5918 repeats=8 old_us=", before, " new_us=", after)
	return _sample(old, edges) == _sample(d, edges)
