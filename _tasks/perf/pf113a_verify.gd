extends SceneTree
## 走真实场景门和纽约建场，只有切图确认在本地回放，避免把模拟服务端延迟计入建场检查。

const Gate := preload("res://scripts/net_v2/scene_gate.gd")
const Factory := preload("res://scripts/net_v2/nyc_view.gd")
const Level := preload("res://scripts/nyc/ny_level.gd")
const Packs := preload("res://scripts/content/content.gd")
const Flags := preload("res://scripts/perf_flags.gd")
const Tier := preload("res://scripts/mem_tier.gd")
const PACK := "map_nyc"

class Room extends RefCounted:
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := true
	var rid := 0

	func switch_scene(id: String, version: String) -> bool:
		rid += 1
		received.emit("baseline", {"recoveryId": rid, "scene": {"mapId": id, "mapVersion": version}}, PackedFloat32Array())
		return true

	func applied(_id: int) -> bool:
		# 假房间没有网络层，应用完成后立即接受当前轮回执。
		return _id == rid


var _content: Packs
var _gate := Gate.new()
var _avatar: Player
var _rig := CameraRig.new()
var _reference := []
var _triangles := 0
var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	if not ok:
		_bad += 1
		printerr("PF113a FAIL ", why)


func _candidate(id: String, _pack: String) -> Node:
	if id == "lobby":
		return Node.new()
	# 静态脚本类型不能直接访问资源实例的路径，传入与房间注册表相同的路径。
	return Factory.create_view(_content, "res://scripts/nyc/ny_level.gd")


func _switch(id: String) -> bool:
	if not _gate.request(id):
		return false
	for i in 600:
		await process_frame
		# 换图后还要等基线确认，避免把禁止输入的中间帧当成可退图状态。
		if _gate.can_input():
			return _gate.map_id == id
	return false


func _edges(level: Level) -> void:
	# 纽约烘焙图转过角度，沿世界轴取外接框会把真实四边和四角漏掉。
	var data := level.data
	var n := data._n
	for x: float in [-12.0, n * 0.5, n + 12.0]:
		for z: float in [-12.0, n * 0.5, n + 12.0]:
			if x == z and x == n * 0.5:
				continue
			var outside := data.from_px(Vector2(x, z))
			_avatar.global_position = Vector3(outside.x, 550.0, outside.y)
			_avatar.velocity = Vector3(20.0, 0.0, 20.0)
			_avatar.st = Player.St.FLY
			level._last = _avatar.global_position
			level._constrain(1.0 / 60.0)
			var p := _avatar.global_position
			var expected := Vector2(x, z).clamp(Vector2.ONE * Level.EDGE, Vector2.ONE * (n - Level.EDGE))
			_check(data.to_px(p.x, p.z).distance_to(expected) < 0.002 and _avatar.velocity == Vector3.ZERO, "越界夹回或速度异常")
			_check(level.period() == 0.0 and level.wrap(p) == p and level.near(p, -p) == p, "错误循环")
	_avatar.global_position = level.spawn_point()


func _samples(level: Level) -> void:
	# 现图把 Queensboro Bridge 入口烘成道路，西侧 x=925 为楼盒边。帝国大厦 x=-89 两侧有两级屋顶。
	var spawn := level.spawn_point()
	var samples := [spawn, level.spawn_yaw(), level.data.box_count()]
	var points: Array[Vector2] = [Vector2(spawn.x, spawn.z), Vector2(10, -106), Vector2(932.7, -1480.8),
		Vector2(924.9, -1480.8), Vector2(925.1, -1480.8), Vector2(939.75, -1480.8),
		Vector2(-89.1, 451), Vector2(-88.9, 451), Vector2(202, -280)]
	# 取核心区转外圈两侧，核对分帧前后高度层选择和落脚结果。
	for side: float in [-512.0, 512.0]:
		for offset: float in [-0.1, 0.1]:
			points.append(Vector2(side + offset, 0))
			points.append(Vector2(0, side + offset))
	for p in points:
		var h := level.ground(p.x, p.y)
		var top := level.floor_at(p.x, p.y)
		var foot := Vector3(p.x, top, p.y)
		_check(is_finite(top) and top >= h and not level.solid_at(foot + Vector3.UP * 0.1), "脚面异常 %s" % p)
		samples.append([h, top, level.floor_at(p.x, p.y, h), level.solid_at(foot - Vector3.UP * 0.1),
				level._sc(p.x, p.y, h), level.y_cap(foot)])
	_check(absf(level.floor_at(spawn.x, spawn.z) + 0.05 - spawn.y) < 0.001, "出生悬空")
	_check(not level.blocked(spawn, Vector3(10, spawn.y, -106)), "第五大道街面阻挡")
	_check(level.blocked(Vector3(926, 20, -1480.8), Vector3(924, 20, -1480.8)), "桥西侧楼体穿透")
	_check(level.blocked(Vector3(-90, 344, 451), Vector3(-88, 344, 451)), "屋顶台阶穿透")
	if _reference.is_empty():
		_reference = samples
	else:
		_check(samples == _reference, "出生、脚底、顶板或实心盒与同步建法不同")


func _count(level: Level) -> int:
	var total := 0
	for path: String in ["Terrain", "Buildings", "FarCity"]:
		var group := level.get_node_or_null(path)
		if group != null:
			total += group.get_child_count()
	return total + int(level.has_node("River")) + int(level.has_node("Cars"))


func _build(level: Level, cancel: bool, label: String) -> void:
	_samples(level)
	var frames := 0
	var count := _count(level)
	var peak := 0
	while not level.view_ready() and not level.view_failed() and frames < 1200:
		await process_frame
		frames += 1
		var next := _count(level)
		peak = maxi(peak, next - count)
		count = next
		# 必须真正打断楼体流。若只停在准备阶段，测试无法发现打开文件后退出泄漏。
		if cancel and level._stream != null and level._stream.building and level._stream.remaining > 0:
			break
	print("PF113a ", label, " low=", Tier.low_mem, " frames=", frames, " max_added=", peak,
			" meshes=", count, " triangles=", level.tri_count, " ready=", level.view_ready())
	_check(peak <= 2 and not level.view_failed(), "单帧提交超限或建场失败")
	if cancel:
		_check(not level.view_ready() and level._stream != null and level._stream.building, "未触发在途取消")
		return
	_check(level.view_ready() and level._stream == null and level._builder == null, "建场超时或残留任务")
	if not level.view_ready():
		return
	_check(count == (117 if level.data.baseline else 119), "地形、楼体、水或车辆不全")
	if level.data.baseline:
		_triangles = level.tri_count
	_check(level.tri_count == _triangles and _triangles > 0, "三角形总数变化")
	_samples(level)


func _retired(level: Level) -> void:
	# 退树发生在场景门归还包之前，不能等到对象销毁才关闭读取句柄。
	_check(_content.refcount(PACK) == 1 and level._stream == null and level._builder == null, "关流与归还包顺序错误")


func _room_run(label: String, baseline: bool, cancel: bool) -> void:
	Flags.choose("PF-113a", baseline)
	Flags.apply_level()
	var old_far := _rig.cam.far
	if not await _switch("nyc"):
		_check(false, "场景门进图失败")
		return
	var level := _gate.active_view() as Level
	_check(_content.refcount(PACK) == 1 and level.data.baseline == baseline, "持包或对照档错误")
	level.mobile = true
	level.activate_view(_avatar, _rig)
	level.set_navigation(false)
	_check(level.view_ready() == baseline and level.dk == null and _rig.floor_fn.is_valid(), "激活当帧状态不符")
	_edges(level)
	await _build(level, cancel, label)
	# 场景门先退树再释放包。保留弱引用，避免自检自己把数据和流留到下一轮。
	var data_ref: WeakRef = weakref(level.data)
	var stream_ref: WeakRef = weakref(level._stream) if level._stream != null else null
	var file_ref: WeakRef = weakref(level._stream._file) if level._stream != null else null
	level.tree_exited.connect(_retired.bind(level), CONNECT_ONE_SHOT)
	_check(await _switch("lobby"), "返厅失败")
	await process_frame
	_check(not is_instance_valid(level) and data_ref.get_ref() == null and _content.refcount(PACK) == 0, "返厅残留地图或内容包")
	_check(not _rig.floor_fn.is_valid() and not _rig.occl_fn.is_valid() and _rig.cam.far == old_far, "相机未还原")
	_check(_avatar.ground_ref == 0.0 and _avatar.bound == Player.BOUND, "玩家约束未还原")
	if cancel:
		_check(stream_ref != null and stream_ref.get_ref() == null and file_ref != null and file_ref.get_ref() == null, "取消后仍持有流或文件")


func _run() -> void:
	_content = root.get_node("Content")
	# 先入树再挂脚本，仅使用玩家约束和相机接口，避免角色初始化改变测试路线。
	var body := CharacterBody3D.new()
	root.add_child(body)
	body.set_script(load("res://scripts/player.gd"))
	body.process_mode = Node.PROCESS_MODE_DISABLED
	_avatar = body as Player
	_rig.add_child(_rig.cam)
	var room := Room.new()
	root.add_child(_gate)
	_gate.configure(room, _content, root, Node.new(), _candidate)
	# 测试用空基线没有实体要应用，消费完成时仍须走真实场景门的逐轮确认。
	_gate.received.connect(func(kind: String, header: Dictionary, _positions: PackedFloat32Array) -> void:
		if kind == "baseline":
			_gate.baseline_applied(int(header["recoveryId"]))
	)
	room.switch_scene("lobby", "")
	for i in 10:
		if _gate.can_input():
			break
		await process_frame
	_check(_gate.can_input(), "大厅基线未确认")
	await _room_run("baseline", true, false)
	await _room_run("cancel", false, true)
	await _room_run("staged", false, false)
	await _room_run("hot", false, false)
	_gate.shutdown()
	_gate.free()
	_avatar.free()
	_rig.free()
	# 联机观光不挂 DK，单机才需要核对低内存档和拆块后逐张登记。
	_content.ensure(PACK)
	if await _content.wait_ready(PACK):
		var solo := Level.new()
		solo.mobile = true
		root.add_child(solo)
		await _build(solo, false, "solo")
		_check(solo.dk != null and solo.dk.get("low_memory") == Tier.low_mem, "单机 DK 内存档错误")
		if solo.dk != null and solo.has_node("Buildings"):
			var buildings := solo.get_node("Buildings")
			_check(solo.dk.get("_intact").size() == buildings.get_child_count(), "单机 DK 漏登记楼块")
			_check(solo.dk.get("shown_cap") == (1024 if Tier.low_mem else 2048), "单机 DK 驻留上限错误")
			# 只触发 DK 变体切换，覆盖拆出的后半块，避免主动炸楼改变前后的碰撞样本。
			solo.dk.call("_swap_intact", -3000.0, -3000.0, 3000.0, 3000.0)
			for mesh: MeshInstance3D in buildings.get_children():
				_check(mesh.material_override == solo._mat_bldg_dk, "单机 DK 换材质遗漏 " + str(mesh.name))
			_samples(solo)
		solo.free()
		_content.release(PACK)
	else:
		_check(false, "单机取包失败")
	_check(_content.refcount(PACK) == 0, "测试结束仍持包")
	print("PF113a RESULT errors=", _bad)
	quit(0 if _bad == 0 else 1)
