extends Node3D
## 只装配作者现有的渲染和脚底组件。预备包仅持有数据，取消或换图不能把单机玩法挂进房间。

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
	# H-17 全房统一手机档，按原顺序登记盒号，桌面也不得用更密的独立布景。
	_scene.set("mobile", true)
	for method in ["_build_env", "_build_terrain", "_build_water", "_build_buildings", "_build_trees"]:
		_scene.call(method)
	sun = _scene.get("sun")
	env = _scene.get("env")
	var bridge: Node3D = (load("res://scripts/sfgate/sf_bridge.gd") as GDScript).new()
	bridge.name = "GoldenGate"
	_scene.set("bridge", bridge)
	_scene.add_child(bridge)
	bridge.set("mobile", true)
	bridge.call("build", data)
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
	set_navigation(true)


func _process(_dt: float) -> void:
	# 约束移动前保留一份原速度，防止瞬身被普通碰墙回推。
	_scene.set("_v_pre", player.get("velocity"))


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
	set_process(enabled)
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
