extends SceneTree
## 主控执行。只比较同一进程、同一份手机档数据，避免把静态碰撞表相同误判成运行时盒号也相同。
const Level := preload("res://scripts/sfgate/sf_level.gd")
const Bridge := preload("res://scripts/sfgate/sf_bridge.gd")
const Data := preload("res://scripts/sfgate/sf_data.gd")
const FIELDS := ["bx", "bz", "bhx", "bhz", "bc", "bs", "by0", "by1a", "by1b", "bdk", "_grid"]


func _initialize() -> void:
	_run.call_deferred()


func _build(staged: bool) -> Node3D:
	# 离树手动驱动，避免单机 _ready 启动本地破坏和自动传送。
	var level := Level.new()
	level.data = Data.new()
	if not level.data.load_all():
		level.free()
		return null
	level.mobile = true
	var bridge := Bridge.new()
	bridge.mobile = true
	level.bridge = bridge
	level.add_child(bridge)
	bridge.build(level.data, staged)
	if staged:
		level.begin_visuals()
	level._pick_spawn()
	return level


func _same(a: Level, b: Level) -> bool:
	if a.spawn_point() != b.spawn_point() or a.spawn_yaw() != b.spawn_yaw():
		return false
	for field: String in FIELDS:
		if a.data.get(field) != b.data.get(field):
			printerr("[pf113b] 碰撞列不同 ", field)
			return false
	if a.bridge.get("wreck").get("brk") != b.bridge.get("wreck").get("brk"):
		return false
	for i in a.data.box_count():
		var x := a.data.bx[i]
		var z := a.data.bz[i]
		for y: float in [a.data.by0[i] - 0.05, a.data.by1a[i], a.data.by1b[i]]:
			if a.floor_at(x, z, y) != b.floor_at(x, z, y) or a._sc(x, z, y) != b._sc(x, z, y):
				return false
	return true


func _count(node: Node) -> int:
	var count := 1 if node is MeshInstance3D or node is MultiMeshInstance3D else 0
	for child in node.get_children():
		count += _count(child)
	return count


func _run() -> void:
	var content := root.get_node("Content")
	content.call("ensure", "map_sfgate")
	if not await content.call("wait_ready", "map_sfgate"):
		quit(1)
		return
	var a: Level = _build(false)
	var b: Level = _build(true)
	var ok := a != null and b != null and _same(a, b)
	var frames := 0
	var done := false
	var paused := false
	var previous := 0
	while ok and not done and frames < 3000:
		await process_frame
		done = b.step_visuals()
		frames += 1
		var visible := _count(b)
		ok = not b.build_failed and visible - previous <= 2
		previous = visible
		# 主动中止一次城区流再继续，核对没有漏块或重复提交。
		if not paused and b._stream != null and Level.STAGES[b._stage] == "mid" and b._sent >= 7:
			b.pause_visuals()
			paused = true
	if b != null:
		b.stop_visuals()
	ok = ok and done and paused and _same(a, b) and b.get_node("Terrain").get_child_count() == 72
	if ok:
		var wreck: Node = b.bridge.get("wreck")
		ok = int(a.bridge.get("tris")) == int(b.bridge.get("tris")) + int(wreck.get("tris")) + int(wreck.get("mtris"))
	print("[pf113b] ok=", ok, " frames=", frames, " visible=", previous, " resumed=", paused)
	if a != null:
		a.free()
	if b != null:
		b.free()
	content.call("release", "map_sfgate")
	quit(0 if ok else 1)
