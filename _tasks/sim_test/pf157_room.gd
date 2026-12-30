extends RefCounted
## 仅模拟包显式 --mr-early-bridge 调用。在已进图的同一帧环境重放假包，
## 不改真实房间的地形、战损、相机、声效或物理状态，单次调用耗时不含两帧间的等待。

const Terrain := preload("res://scripts/net_v2/sf_terrain_view.gd")
const Deck := preload("res://scripts/sf_boss/se_deck.gd")
const Bridge := preload("res://scripts/sfgate/sf_bridge.gd")
const Wreck := preload("res://scripts/sfgate/sf_wreck.gd")
const Data := preload("res://scripts/sfgate/sf_data.gd")


class Trial extends Node3D:
	var bridge: Node3D
	var data: RefCounted
	var brk: Node
	var dk: Node


static func _material(original: Material, copies: Dictionary) -> Material:
	if original == null:
		return null
	if not copies.has(original):
		copies[original] = original.duplicate()
	return copies[original]


static func _copy(scene: Node, lv: Node) -> Trial:
	# 完整克隆会复制房间脚本和调用关系。只借不可变网格，所有可写材质、碰撞数组与烟柱另建。
	var trial := Trial.new()
	trial.visible = false
	trial.process_mode = Node.PROCESS_MODE_DISABLED
	lv.add_child(trial)
	var data := Data.new()
	var src: Object = scene.get("data")
	for key in ["bx", "bz", "bhx", "bhz", "bc", "bs", "by0", "by1a", "by1b", "bdk"]:
		data.set(key, src.get(key).duplicate())
	data._grid = (src.get("_grid") as Dictionary).duplicate(true)
	trial.data = data
	var base: Node3D = scene.get("bridge")
	var bridge := Bridge.new()
	trial.bridge = bridge
	trial.add_child(bridge)
	bridge.global_transform = base.global_transform
	for key in ["br", "deck", "deck_s", "deck_w", "holes"]:
		bridge.set(key, base.get(key))
	var source: Node3D = base.get("wreck")
	var wreck := Wreck.new()
	bridge.wreck = wreck
	bridge.add_child(wreck)
	wreck.global_transform = source.global_transform
	wreck.brk = source.get("brk")
	var copies := {}
	for mat: Material in source.get("brk_mats"):
		wreck.brk_mats.append(_material(mat, copies))
	for pair: Array in [[base, bridge], [source, wreck]]:
		for child: Node in pair[0].get_children():
			var original := child as MeshInstance3D
			if original == null or original.mesh == null:
				continue
			var mi := MeshInstance3D.new()
			mi.name = original.name
			mi.mesh = original.mesh
			mi.material_override = _material(original.material_override, copies)
			pair[1].add_child(mi)
			mi.global_transform = original.global_transform
	var smoke: MultiMeshInstance3D = source.get("_smoke")
	if is_instance_valid(smoke) and smoke.multimesh != null:
		var local := MultiMeshInstance3D.new()
		# 无窗口驱动不能整段回读实例缓冲，按作者实例布局逐项拷贝，副本隐藏烟柱时不能写到真桥。
		var original := smoke.multimesh
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = original.use_custom_data
		batch.mesh = original.mesh
		batch.instance_count = original.instance_count
		for i in batch.instance_count:
			batch.set_instance_transform(i, original.get_instance_transform(i))
			if batch.use_custom_data:
				batch.set_instance_custom_data(i, original.get_instance_custom_data(i))
		local.multimesh = batch
		wreck.add_child(local)
		wreck._smoke = local
		local.global_transform = smoke.global_transform
	return trial


static func _push(view: Terrain, tick: int, phase: String, rows := []) -> int:
	var packet := {"recoveryId": 1, "tick": tick, "sf": {
		"revision": tick, "armed": phase == "OPEN", "changes": rows, "dead": [], "hidden": [], "round": 1,
		"timeline": {"tick": tick, "mapVersion": view._version, "phase": phase}}}
	var start := Time.get_ticks_usec()
	view.receive(packet)
	return Time.get_ticks_usec() - start


static func _live(trial: Trial) -> bool:
	return is_instance_valid(trial) and trial.is_inside_tree() and not trial.get_parent().is_queued_for_deletion()


static func _measure(trial: Trial, tree: SceneTree, version: String, steps: int) -> Dictionary:
	var view := Terrain.new()
	trial.add_child(view)
	view.setup(trial, version)
	view.reset(1)
	var before: PackedFloat32Array = trial.data.get("bhx").duplicate()
	var times: Array[int] = []
	var warn := _push(view, 1, "WARN") if steps > 0 else 0
	var tail := 0
	for i in steps:
		await tree.process_frame
		if not _live(trial):
			return {"valid": false}
		var start := Time.get_ticks_usec()
		view._process(1.0 / 60.0)
		var dt := Time.get_ticks_usec() - start
		if i == 95:
			tail = dt
		else:
			times.append(dt)
	await tree.process_frame
	if not _live(trial) or trial.data.get("bhx") != before:
		return {"valid": false}
	var arm := _push(view, 2, "OPEN")
	var deck := view._deck
	if deck == null or not deck.armed or deck.cells.size() != 95 or deck._swap.is_empty():
		return {"valid": false}
	var meshes := 0
	var pending := 0
	for c: Dictionary in deck.cells:
		if c.top != null:
			meshes += 1
		if c.has("block"):
			pending += 1
	if meshes != int({0: 0, 1: 1, 41: 40, 95: 88, 96: 88}[steps]) or meshes + pending != 88:
		return {"valid": false}
	# 固定同一有效格和相邻格。用迟到的已沉没状态验断口，避免本地坠落触发全局音效和余烬。
	var cell: Dictionary = deck.cells[61]
	var box := int(cell.boxes[0])
	await tree.process_frame
	if not _live(trial):
		return {"valid": false}
	var crack := _push(view, 3, "OPEN", [{"id": 61, "state": "crack", "fallTick": 5, "push": 2.0}])
	var shader: bool = cell.crack != null
	var valid: bool = cell.st == Deck.CRACK and trial.data.get("bhx")[box] > 0.0
	await tree.process_frame
	if not _live(trial):
		return {"valid": false}
	var gone := _push(view, 5, "OPEN", [{"id": 61, "state": "gone"}])
	var rim := false
	for i in [56, 60, 62, 66]:
		var other: Dictionary = deck.cells[i]
		if not other.void and other.node.visible and other.rim != null and not other.top.visible:
			rim = true
	valid = valid and rim and cell.st == Deck.GONE and trial.data.get("bhx")[box] < 0.0
	await tree.process_frame
	if not _live(trial):
		return {"valid": false}
	var cool := _push(view, 6, "COOL")
	valid = valid and not deck.armed and trial.data.get("bhx").slice(0, before.size()) == before
	times.sort()
	var peak := times[-1] if not times.is_empty() else 0
	return {"valid": valid, "steps": steps, "meshes": meshes, "pending": pending, "crack_mesh": shader,
		"warn_us": warn, "prep95_us": times[ceili(0.95 * times.size()) - 1] if not times.is_empty() else 0,
		"prep_max_us": peak, "tail_us": tail, "arm_us": arm, "crack_us": crack, "gone_rim_us": gone,
		"restore_us": cool, "peak_us": [warn, peak, tail, arm, crack, gone, cool].max()}


static func run(lv: Node, tree: SceneTree) -> Dictionary:
	var result := {"valid": false, "runs": []}
	if not OS.get_cmdline_user_args().has("--mr-early-bridge") or not is_instance_valid(lv):
		return result
	var scene := lv.get_node_or_null("Terrain")
	if not is_instance_valid(scene) or not scene.get("bridge") is Bridge:
		scene = lv
	if not scene.get("bridge") is Bridge or not is_instance_valid(scene.get("bridge").wreck):
		return result
	var version := str(tree.root.get_node("Content").call("get_desc", "map_sfgate").map_version)
	result["version"] = version
	result["perf"] = lv.has_node("PkLevel")
	# 每条轨迹使用独立盒表，避免上一轮已废弃的盒号增加下一轮扫描成本。
	for steps in [96, 0, 1, 41, 95]:
		var trial := _copy(scene, lv)
		var sample := await _measure(trial, tree, version, steps)
		if is_instance_valid(trial):
			trial.free()
		result.runs.append(sample)
		if not sample.valid:
			return result
	result.valid = true
	return result
