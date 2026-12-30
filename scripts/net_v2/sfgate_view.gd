extends Node3D
## 只装配作者现有的渲染和脚底组件。预备包仅持有数据，取消或换图不能把单机玩法挂进房间。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
signal exit_requested

var data: RefCounted
var font: Font
var player: Node3D
var raid: Node
var sun: DirectionalLight3D
var env: Environment
var _room_active := false
# 同图重连会复用关卡，只有新一轮基线允许重建上一步的碰撞起点。
var _nav_rid := 0
var _nav_pending := false
var _raid_view: Node3D
var _exit_sent := false
var _scene: Node3D
var _terrain: Node
var _yuantong: Node
var source: GDScript
# 导航在黑幕下也会关闭，不能拿它当作断线信号，否则主控等不到就绪。
var _navigating := false
var _building := false
var _complete := false
var _failed := false
var _connection: RefCounted


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	process_priority = -100


func activate_view(avatar: Node3D, camera: Node) -> void:
	if _room_active:
		return
	_room_active = true
	player = avatar
	# 让空节点先完成就绪，再绑定关卡方法。否则作者的 _ready 会注册本地破坏、传送与高空离场。
	_scene = Node3D.new()
	_scene.name = "Terrain"
	add_child(_scene)
	assert(_scene.is_node_ready())
	_scene.set_script(source)
	_scene.process_priority = 10
	_scene.process_physics_priority = 50
	_scene.set_process_unhandled_input(false)
	_scene.set("player", player)
	_scene.set("cam", camera)
	_scene.set("data", data)
	# 镜头绑定的是子地形，预测必须装在同一节点，不能把断线复用的外层视图当成活动地图。
	preload("res://scripts/net_v2/motion.gd").Wall.install(_scene, data)
	# H-17 全房统一手机档，按原顺序登记盒号，桌面也不得用更密的独立布景。
	_scene.set("mobile", true)
	# 总开关与单项对照需共用PF-113b 的取值。
	var baseline := PerfFlags.baseline("PF-113b")
	_scene.call("_build_env")
	# 视觉只借用当前联机地形的环境，取消候选或退场时随图释放。
	preload("res://scripts/net_v2/room_edge.gd").install(_scene, "sfgate")
	if baseline:
		for method in ["_build_terrain", "_build_water", "_build_buildings", "_build_trees"]:
			_scene.call(method)
	sun = _scene.get("sun")
	env = _scene.get("env")
	var bridge: Node3D = (load("res://scripts/sfgate/sf_bridge.gd") as GDScript).new()
	bridge.name = "GoldenGate"
	_scene.set("bridge", bridge)
	_scene.add_child(bridge)
	bridge.set("mobile", true)
	bridge.call("build", data, not baseline)
	_complete = baseline
	_building = not baseline
	if _building:
		_scene.call("begin_visuals")
	# 只接受当前内容包对应的服务器桥面修订，掉线原图复用它，换图则随场景释放。
	_terrain = (load("res://scripts/net_v2/sf_terrain_view.gd") as GDScript).new()
	add_child(_terrain)
	var desc: Dictionary = get_node("/root/Content").call("get_desc", "map_sfgate")
	_terrain.call("setup", _scene, str(desc.get("map_version", "")))
	# 模型与桥面使用同一内容包身份和恢复轮次；活动中途进图也只建只读投影。
	_yuantong = (load("res://scripts/net_v2/yuantong_view.gd") as GDScript).new()
	add_child(_yuantong)
	# 护瞳晶的脚底矮盒进入同一份地图实例，不改变原始地图数据文件。
	_yuantong.call("setup", str(desc.get("map_version", "")), data)
	_scene.call("_pick_spawn")
	# 沿用原图脚下的局部支撑体，房间的出生基线随后覆盖临时定位。
	var support := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 2.0, 6.0)
	collider.shape = box
	support.add_child(collider)
	_scene.set("_floor", support)
	_scene.add_child(support)
	support.global_position = spawn_point() - Vector3.UP
	player.set("bound", 1.0e9)
	player.set("ground_ref", spawn_point().y)
	var lens: Camera3D = camera.get("cam")
	_scene.set("_old_far", lens.far)
	lens.far = 6000.0
	camera.set("floor_fn", Callable(_scene, "_cam_floor"))
	camera.set("occl_fn", Callable(_scene, "_cam_occl"))
	process_mode = Node.PROCESS_MODE_INHERIT
	# 房间换脚本不走单机就绪。只在激活时挂到视图根，首击和换代由地形的 dk 赋值接续当前预算。
	_scene.call("attach_perf", self)
	set_navigation(true)


# 房间出生点距桥面可超过两公里，原地环视看不到按距离裁剪的战损道具和烟柱。
# 借已有的遮幕帧试画实际材质，地图、相机和可见距离均不改，也不等待样本完成才揭幕。
func warm_view() -> void:
	if not OS.has_feature("web") or OS.get_cmdline_user_args().has("--pf116-sf-baseline"):
		return
	var main := get_tree().current_scene
	var ui := main.get("level_ui") as Node if main != null else null
	if is_instance_valid(ui):
		_warm_bridge(main, ui.get("_fade") as ColorRect)


func _warm_bridge(main: Node, veil: ColorRect) -> void:
	if not _complete or not is_instance_valid(_scene) or has_node("BridgeWarm"):
		return
	var bridge := _scene.get("bridge") as Node
	var batch := BridgeWarm.new()
	batch.name = "BridgeWarm"
	batch.main = main
	batch.veil = veil
	batch.eye = get_viewport().get_camera_3d()
	batch.epoch = int(main.get("_room_round"))
	batch.wreck = bridge.get("wreck") as Node
	add_child(batch)


class BridgeWarm extends Node3D:
	var main: Node
	var veil: ColorRect
	var eye: Camera3D
	var epoch: int
	var wreck: Node
	var frame := 0
	var prop: MeshInstance3D

	func _process(_dt: float) -> void:
		# 每种样本连续提交两帧。换轮、切相机或提前揭幕时先隐藏再销毁，不能混入可操作画面。
		if (frame >= 6 or not is_instance_valid(veil) or not veil.is_visible_in_tree() or veil.color.a < 0.999
				or not is_instance_valid(main) or main.get("level") != get_parent() or get_parent().is_queued_for_deletion()
				or not main.get("_switching") or not main.get("_room_warming") or main.get("_room_state") != "ready"
				or epoch <= 0 or main.get("_room_round") != epoch or not is_instance_valid(wreck)
				or not is_instance_valid(eye) or get_viewport().get_camera_3d() != eye):
			hide()
			queue_free()
			return
		global_transform = Transform3D(Basis.IDENTITY, eye.global_position - eye.global_basis.z * 4.0)
		match frame:
			0:
				# 与实桥同为普通网格，打开投影同时覆盖深度程序。道具号置零，不参与房间破坏遮罩。
				var arrays := BoxMesh.new().get_mesh_arrays()
				var ids := PackedVector2Array()
				ids.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
				arrays[Mesh.ARRAY_TEX_UV2] = ids
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				prop = MeshInstance3D.new()
				prop.mesh = mesh
				prop.material_override = wreck.get("brk_mats")[0]
				add_child(prop)
			2:
				var mats: Array = wreck.get("brk_mats")
				if mats.size() > 1:
					prop.material_override = mats[1]
			4:
				prop.hide()
				prop.queue_free()
				# 烟柱需要实例自定义通道，普通网格会编译出另一份程序。只借网格和材质，绝不挪动真烟柱。
				var source := wreck.get("_smoke") as MultiMeshInstance3D
				if is_instance_valid(source):
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.use_custom_data = true
					mm.mesh = source.multimesh.mesh
					mm.instance_count = 1
					mm.set_instance_transform(0, Transform3D.IDENTITY)
					mm.set_instance_custom_data(0, Color(0.25, 1.1, 0.1, 1.0))
					var smoke := MultiMeshInstance3D.new()
					smoke.multimesh = mm
					smoke.material_override = source.material_override
					smoke.cast_shadow = source.cast_shadow
					add_child(smoke)
		frame += 1


func view_ready() -> bool:
	return _complete


func view_failed() -> bool:
	return _failed


func _process(_dt: float) -> void:
	if is_queued_for_deletion():
		return
	if _navigating:
		# 约束移动前保留一份原速度，防止瞬身被普通碰墙回推。
		_scene.set("_v_pre", player.get("velocity"))
	if not _building:
		return
	var done: bool = _scene.call("step_visuals")
	_failed = _scene.get("build_failed")
	if _failed or done:
		_stop_build()
		if _failed:
			push_error("[sfgate] 渲染数据不可用，建场中止")
			return
		_bind_late_bridge()
		_complete = true


func _disconnect_build() -> void:
	if _connection != null:
		_connection.disconnect("received", _on_build_packet)
		_connection = null


func _stop_build() -> void:
	_disconnect_build()
	_building = false
	set_process(_navigating)
	if is_instance_valid(_scene):
		_scene.call("stop_visuals")


func _exit_tree() -> void:
	if not _complete:
		_stop_build()


func _on_build_packet(kind: String, header: Dictionary, _positions: PackedFloat32Array) -> void:
	if kind != "state" or header.get("state") not in ["reconnecting", "closed", "synchronizing"]:
		return
	# 同图重连会沿用本节点。立即关闭流和旧轮监听，仅保留关卡自己的布局与游标。
	_disconnect_build()
	_building = false
	set_process(false)
	_scene.call("pause_visuals")


# 活动中途入场时，权威包可能先完成断桥的材质扫描。只补迟到的显示节点，
# 不重做 arm 或恢复碰撞，否则会重复追加浮台与护瞳晶的盒号。
func _bind_late_bridge() -> void:
	var deck: Node = _terrain.get("_deck")
	if deck == null or deck.get("_map") == null:
		return
	var bridge: Node = _scene.get("bridge")
	var wreck: Node = bridge.get("wreck")
	var s0: float = deck.get("s0")
	var s1: float = deck.get("s1")
	var half: float = deck.get("hw") + 2.0
	var box := AABB(deck.call("at", s0, -half, -12.0), Vector3.ZERO)
	for point: Vector3 in [deck.call("at", s0, half, 14.0), deck.call("at", s1, -half, 0.0), deck.call("at", s1, half, 0.0)]:
		box = box.expand(point)
	var swap: Array = deck.get("_swap")
	var known := {}
	var cache := {}
	for entry: Array in swap:
		known[entry[0]] = true
		cache[entry[1]] = entry[2]
	for root: Node in [bridge, wreck]:
		for child in root.get_children():
			var mi := child as MeshInstance3D
			if mi == null or known.has(mi):
				continue
			var ab := mi.global_transform * mi.mesh.get_aabb()
			var mat := mi.material_override as ShaderMaterial
			if mat == null or not ab.intersects(box) or (ab.size.length() > 420.0 and mi.name != "Cables"):
				continue
			if not cache.has(mat):
				cache[mat] = deck.call("_clip_mat", mat, true)
				deck.get("_cut_mats").append(cache[mat])
			swap.append([mi, mat, cache[mat], root == wreck])
			if deck.get("armed"):
				mi.material_override = cache[mat]
	if deck.get("armed") and deck.get("_smoke_xf").is_empty():
		deck.call("_smoke", true)


func spawn_point() -> Vector3:
	return _scene.call("spawn_point")


func spawn_yaw() -> float:
	return _scene.call("spawn_yaw")


func sky_arrive_h() -> float:
	return _scene.call("sky_arrive_h")


func ground(x: float, z: float) -> float:
	return _scene.call("ground", x, z)


func floor_at(x: float, z: float, y := INF) -> float:
	return _scene.call("floor_at", x, z, y)


func period() -> float:
	return 0.0


func near(p: Vector3, _ref: Vector3) -> Vector3:
	return p


func wrap(p: Vector3) -> Vector3:
	return p


func set_navigation(enabled: bool) -> void:
	# 断线期间禁止旧输入触发离场，等新基线确认后再恢复。
	_navigating = enabled
	set_process(enabled or _building)
	if is_instance_valid(_scene):
		if enabled and _nav_pending:
			# 主场景在重置阵位之后才落本人坐标。等解挡时再取脚底，避免桥下旧净空把人压回水面。
			var p := player.global_position
			var h: float = _scene.call("_fl_own", p)
			var support: StaticBody3D = _scene.get("_floor")
			_scene.set("_last", p)
			_scene.set("_last_phys", Vector2(p.x, p.z))
			_scene.set("_v_pre", player.get("velocity"))
			support.global_position = Vector3(p.x, h - 1.0, p.z)
			player.set("ground_ref", h)
			_nav_pending = false
		_scene.set_process(enabled)
		_scene.set_physics_process(enabled)


# 联机不启动单机搜打撤。由本轮服务端私有投影显示阵位和掉落，撤离结果不能在客户端自行推断。
func room_raid_reset(rid: int, transport: RefCounted) -> void:
	# 新基线才恢复未完成的渲染，避免上一轮回调持有传输对象或操作已退树的地图。
	if _room_active and not _complete and not _failed:
		_disconnect_build()
		if transport != null and transport.has_signal("received"):
			_connection = transport
			_connection.connect("received", _on_build_packet)
		_building = true
		set_process(true)
	# 同轮重复就绪和取消切图都不是传送，不能借重新开导航跳过沿途碰撞。
	if rid != _nav_rid:
		_nav_rid = rid
		_nav_pending = rid > 0
	if is_instance_valid(_raid_view):
		_raid_view.queue_free()
		_raid_view = null
	if is_instance_valid(_terrain):
		_terrain.call("reset", rid)
	if is_instance_valid(_yuantong):
		_yuantong.call("reset", rid)
	if not _room_active or rid <= 0:
		return
	_exit_sent = false
	_raid_view = (load("res://scripts/net_v2/raid_view.gd") as GDScript).new()
	_raid_view.set("rid", rid)
	_raid_view.set("transport", transport)
	_raid_view.set("avatar", player)
	_raid_view.set("wrap_period", 0.0)
	# 回城要等本席结算动画关闭，旧恢复轮的回调不得退出当前地图。
	_raid_view.connect("result_closed", _raid_return.bind(_raid_view))
	add_child(_raid_view)


func room_raid(kind: String, packet: Dictionary) -> void:
	if kind == "game:raid-state" and packet.has("sf") and is_instance_valid(_terrain):
		_terrain.call("receive", packet)
	if kind == "game:raid-state" and is_instance_valid(_yuantong):
		_yuantong.call("receive", packet)
	if is_instance_valid(_raid_view) and _raid_view.call("receive", kind, packet):
		_raid_return(_raid_view)


func _raid_return(source: Node3D) -> void:
	if source == _raid_view and not _exit_sent:
		_exit_sent = true
		exit_requested.emit()


func resume_exit() -> void:
	_exit_sent = false
