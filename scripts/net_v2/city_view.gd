extends "res://scripts/city/city_level.gd"
## SDK 城市用原涩谷的地图数据和渲染，只播放房间中已确认的楼况和角色结果，不能开启本机战斗导演。

var _activated := false
# 联机视图没有把关卡挂到本机 Destruct，撞楼预测必须在本帧城市挡墙前介入。
const RamPrediction := preload("res://scripts/net_v2/ram_prediction.gd")
var _ram := RamPrediction.new()


func _ready() -> void:
	# 加载阶段不能抢大厅相机、环境和 Player，城市网格仍走既有分帧读取。
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	set_process(false)
	set_physics_process(false)
	set_process_unhandled_input(false)


# 栅格预备和原有实图加载并行，首击前不改变楼体材质和碰撞入口。
var _room_grid := PackedByteArray()
var _grid_pending := false


func _prepare_room_grid() -> void:
	_grid_pending = true
	_room_grid = await CityDk.DkSrcCity.prepare_room(data, CityDk.HALF_M, self)
	_grid_pending = false


func prepare_view() -> bool:
	load_timings = CityData.LoadTimings.new()
	data = CityData.new()
	_show_load_stage("读取和校验地图")
	if not await data.load_all(load_timings, get_tree()):
		return false
	_prepare_room_grid()
	_show_load_stage("搭建楼体、道路和街景")
	world = CityWorld.new()
	world.name = "CityGeometry"
	world.mobile = mobile
	add_child(world)
	var prepared := await world.setup(data, load_timings, true)
	# 切图或断线可能取消原视图，废弃的栅格不能被下次进城复用。
	while prepared and _grid_pending and is_inside_tree() and not is_queued_for_deletion():
		await get_tree().process_frame
	_load_ready = prepared and is_inside_tree() and not is_queued_for_deletion() and not _room_grid.is_empty()
	return _load_ready


func activate_view(avatar: Player, camera: CameraRig) -> void:
	if _activated or not _load_ready:
		return
	_activated = true
	player = avatar
	cam = camera
	world.target = player
	_load_sky()
	_build_ui()
	_floor = StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6.0, 2.0, 6.0)
	collider.shape = shape
	_floor.add_child(collider)
	add_child(_floor)
	_floor.global_position = spawn_point() - Vector3.UP
	_old_far = cam.cam.far
	cam.cam.far = PF93_FAR if mobile and not pf93_base else 2600.0
	cam.floor_fn = _cam_floor
	cam.occl_fn = _cam_occl
	player.bound = 1.0e9
	player.ground_ref = spawn_point().y
	# 本地物理只用于镜头和飞行入口，不运行搜打撤、Boss、破坏或调试攻击。
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	set_process(true)
	set_physics_process(true)


# 跟随角色的临时地板会在俯冲接触后继续横滑，甚至滑出楼沿。按原脚下查询截取真实首碰，
# 让上报的落地位移仍沿着俯冲方向，不靠提高服务端横移限额消化多余路程。
func dive_contact(a: Vector3, b: Vector3) -> Vector4:
	# 高速一步也可能跨过薄桥板，按水平和下降距离共同分段，避免末点已经落在桥下。
	var steps := maxi(1, ceili(a.distance_to(b) * 2.0))
	var low := a
	for i in range(1, steps + 1):
		var high := a.lerp(b, float(i) / float(steps))
		if high.y <= _fl_own(high):
			for j in 12:
				var mid := low.lerp(high, 0.5)
				if mid.y <= _fl_own(mid):
					high = mid
				else:
					low = mid
			var floor_y := _fl_own(high)
			if floor_y > high.y + 0.06:
				# 楼侧是立面，不可把脚下高度突然升到楼顶。停在墙前原水平位置，余程只允许继续下降。
				var foot := Vector3(low.x, b.y, low.z)
				floor_y = _fl_own(foot)
				return Vector4(foot.x, maxf(foot.y, floor_y), foot.z, 1.0 if foot.y <= floor_y else 0.0)
			return Vector4(high.x, floor_y, high.z, 1.0)
		low = high
	return Vector4(b.x, b.y, b.z, 0.0)


func _room_prepare_dk() -> void:
	# 预览和正式操作共享栅格，只在首次碰到可拆楼或首个已确认操作时初始化。
	if dk_city != null:
		return
	dk_city = CityDk.new()
	add_child(dk_city)
	dk_city.build(self, true, _room_grid)
	_room_grid = PackedByteArray()
	dk = dk_city.dk


func _ram_stop(at: Vector3) -> void:
	# 清掉上一帧的挡墙起点和飞行惯性，防止已撤销的路段被当作下一次撞击。
	_last = at
	_last_phys = Vector2(at.x, at.z)
	player.flight._spd = 0.0
	player.flight._v_out = Vector3.ZERO
	player.velocity = Vector3.ZERO


func room_ram_ack(rid: int, sent: Vector3, confirmed: Vector3) -> bool:
	if _room_damage == null or rid != _room_damage.rid or _ram.holes.is_empty():
		return false
	if not _ram.acknowledge(self, sent, confirmed):
		return false
	_ram_stop(confirmed)
	return true


func _ram_cancel(rewind: bool) -> void:
	var at := _ram.fallback
	_ram.clear(self)
	if rewind and at.is_finite() and is_instance_valid(player):
		_ram_rewind(at)


func _ram_rewind(at: Vector3) -> void:
	var off := at - player.global_position
	_ram_stop(at)
	player.global_position = at
	player.reset_physics_interpolation()
	if is_instance_valid(cam):
		cam.warp_follow(-off)


func _constrain(dt: float) -> void:
	# 不能把飞行临时碰撞带到瞬身、俯冲或下一条命。仍卡在未确认的墙里时先退出墙体。
	if not _ram.holes.is_empty() and (player.st != Player.St.FLY or player.is_dashing() or player.dead):
		_ram_cancel(not player.dead and world.solid_at(player.center()))
	if _room_damage != null and _room_damage._ready:
		var stale := _ram.advance(self, dt)
		if stale.is_finite():
			_ram_rewind(stale)
		_ram.probe(self, player, _last, dt)
	# 开洞只作用于本地移动的墙和脚下查询，不向旧玩法的攻击或实体查询泄漏未确认的孔洞。
	if _ram.holes.is_empty():
		super._constrain(dt)
		return
	dk_city.g.ram_local = true
	super._constrain(dt)
	dk_city.g.ram_local = false


func _physics_process(dt: float) -> void:
	if _ram.holes.is_empty():
		super._physics_process(dt)
		return
	# 物理步可能夹在两次渲染之间，同一孔洞也要参与临时地板的高度查询。
	dk_city.g.ram_local = true
	super._physics_process(dt)
	dk_city.g.ram_local = false


func _cam_occl(x: float, z: float) -> float:
	if _ram.holes.is_empty():
		return super._cam_occl(x, z)
	# 镜头沿用同一份临时列遮挡，不调用本机飞行的镜头补炸。
	dk_city.g.ram_local = true
	var h := super._cam_occl(x, z)
	dk_city.g.ram_local = false
	return h


func set_navigation(enabled: bool) -> void:
	# 断线或等权威切图时，不让旧帧的本地飞行触发出口。
	if not enabled:
		_ram_cancel(true)
	set_physics_process(enabled)
	set_process(enabled)


func resume_exit() -> void:
	# 权威拒绝或请求超时后可以再次使用飞行出口。
	_exit_sent = false


func stats_text() -> String:
	return "涩谷 · 已加载 %d 栋建筑" % (data.count - 1) if _load_ready else "涩谷 · 准备中"


func dx_city_blast(_pos: Vector3, _r: float, _power: float, _dir: Vector3, _opts: Dictionary) -> bool:
	return false


func dx_city_trench(_from: Vector3, _to: Vector3, _width: float, _power: float) -> void:
	pass


func _exit_tree() -> void:
	# 离图后不再保有预测引用，旧视图的坐标禁止覆盖新关卡。
	_ram.clear(self)
	if not _activated or not is_instance_valid(cam) or not is_instance_valid(player):
		return
	# 只清理由本视图接管的镜头与导航边界，避免碰旧玩法的全局破坏持有者。
	cam.floor_fn = Callable()
	cam.occl_fn = Callable()
	cam.cam.far = _old_far
	player.ground_ref = 0.0
	player.bound = Player.BOUND


# 活动时钟驻留在当前地图。跨恢复轮只丢弃旧模型，巨像身份用出生代次判断。
var _event_view: Node
var _giant_view: Node3D
var _giant_birth := -1


func room_crystal(packet: Dictionary) -> void:
	if not _activated or not packet.get("timeline") is Dictionary:
		return
	if not is_instance_valid(_event_view):
		_event_view = (load("res://scripts/city_boss/cb_event.gd") as GDScript).new()
		_event_view.set("room_mirror", true)
		add_child(_event_view)
	if not _event_view.call("room_apply", packet.timeline):
		return
	var g: Dictionary = packet.get("giant", {})
	var birth := int(g.get("incarnation", -1))
	if birth != _giant_birth and is_instance_valid(_giant_view):
		_giant_view.queue_free()
		_giant_view = null
	_giant_birth = birth
	if birth < 0:
		return
	if not is_instance_valid(_giant_view):
		_giant_view = (load("res://scripts/city_boss/cb_boss.gd") as GDScript).new()
		_giant_view.set("room_mirror", true)
		_giant_view.set("mobile", mobile)
		_giant_view.set("level", self)
		add_child(_giant_view)
	# 姿态来自权威片段，世界位置在相邻包之间平滑。断流时隐藏，避免停在半空。
	var old := _giant_view.global_position
	_giant_view.call("room_pose", g)
	_giant_goal = _giant_view.global_position
	if _giant_age < 1.5 and old.distance_squared_to(_giant_goal) < 900.0:
		_giant_view.global_position = old
	_giant_age = 0.0


# 只创建镜像视图，离场或重连时整轮释放，局内背包不能沿用旧图缓存。
var _raid_view: Node3D


func room_raid_reset(rid: int, transport: RefCounted) -> void:
	if is_instance_valid(_raid_view):
		_raid_view.queue_free()
		_raid_view = null
	if rid > 0 and _activated:
		_raid_view = (load("res://scripts/net_v2/raid_view.gd") as GDScript).new()
		_raid_view.set("rid", rid)
		_raid_view.set("transport", transport)
		_raid_view.set("avatar", player)
		# 回城要等本席结算动画关闭，旧恢复轮的回调不得退出当前地图。
		_raid_view.connect("result_closed", _raid_return.bind(_raid_view))
		add_child(_raid_view)


func room_raid(kind: String, packet: Dictionary) -> void:
	if is_instance_valid(_raid_view) and _raid_view.call("receive", kind, packet):
		_raid_return(_raid_view)


func _raid_return(source: Node3D) -> void:
	if source == _raid_view and not _exit_sent:
		_exit_sent = true
		exit_requested.emit()


var _giant_age := 2.0
var _giant_goal := Vector3.ZERO


func room_step(delta: float) -> void:
	if is_instance_valid(_giant_view):
		_giant_age += delta
		if _giant_age > 1.5:
			_giant_view.visible = false
		else:
			_giant_view.global_position = _giant_view.global_position.lerp(_giant_goal, 1.0 - exp(-14.0 * delta))

# 只在有历史爆点时建立 DK。完整城市重连保留已挖的洞，旧轮未交付的分片随接收器一起丢弃。
const Damage := preload("res://scripts/net_v2/damage.gd")
var _room_damage: Damage
# 同场景重连保留当前代，避免恢复后的首片把刚换好的楼况还原到战前。
var _room_generation := -1
var _room_tick := 0


# 地面查询包含服务端当前可踩的堆高，与站面查询使用同一张表。
func ground(x: float, z: float) -> float:
	return maxf(data.height(x, z), world.rubble_at(x, z)) if _load_ready else SPAWN.y


func room_damage_reset(rid: int, tick: int) -> void:
	# 新基线会单独给出权威坐标，不能让旧轮计时器把玩家拉回过期起点。
	_ram_cancel(false)
	_room_damage = Damage.new(rid, tick, self) if rid > 0 else null
	_room_tick = tick


func room_damage(packet: Dictionary, rid: int) -> bool:
	return _room_damage != null and rid == _room_damage.rid and _room_damage.receive(packet)


func room_damage_tick(tick: int) -> void:
	if tick <= _room_tick or tick > 0xffffffff:
		return
	_room_tick = tick
	if dk_city != null:
		dk_city.dk.room_tick = tick


# 同版地图仍核对实际可拆楼号、层及余量可达性。相邻楼可占同一块，不能只查中心点。
func room_layer(b: int, cy: int) -> bool:
	if data == null or not data.is_core(b):
		return false
	var lo := maxi(cy * 4, ceili((data.b_base[b] - 1.0) * 0.5))
	var hi := mini(cy * 4 + 3, floori((data.b_top[b] - 1.0) * 0.5))
	return lo <= hi


func room_block(k: Vector4i, ratio: int) -> bool:
	if k.y < -72 or k.y >= 72 or k.w < -72 or k.w >= 72:
		return false
	var n := 0
	for i in 4:
		for j in 4:
			if data.bid_at(k.y * 8 + i * 2 + 1, k.w * 8 + j * 2 + 1) == k.x:
				n += 1
	if n == 0:
		return false
	var lo := maxi(k.z * 4, ceili((data.b_base[k.x] - 1.0) * 0.5))
	var hi := mini(k.z * 4 + 3, floori((data.b_top[k.x] - 1.0) * 0.5))
	n *= hi - lo + 1
	return n > 0 and roundi(roundi(float(ratio * n) / 255.0) * 255.0 / float(n)) == ratio


func room_publish(batch: Dictionary) -> bool:
	if world == null or not _load_ready:
		return false
	var generation := int(batch.get("generation", 0))
	if generation < _room_generation or (generation > _room_generation and not batch.full):
		return false
	# 全量重建可能替换整个 DK 实例，必须先释放旧的临时表面。
	if batch.full and not _ram.holes.is_empty():
		_ram_cancel(true)
	# 同一步又发生拆楼时，新基线序号可能高于旧值，不能靠序号回退判断复原。
	if _room_generation >= 0 and generation > _room_generation and dk_city != null:
		# 未命中楼的房间也有序号，reset 返回 false 只表示没必要重建网格，仍会清除旧游标。
		dk_city.reset()
	if dk_city == null and int(batch.last) > 0:
		_room_prepare_dk()
	# 地面和截断直接提交，挖洞只消费服务端原件，队列延迟不应延长已经消失的楼体。
	if dk_city != null:
		if not dk_city.room_apply(batch, maxi(_room_tick, int(batch.tick))):
			return false
		dk = dk_city.dk
	world.room_geometry(batch)
	_room_generation = generation
	# 仅接收经过轮次、分片、版本、操作号和真实地图校验的整批爆点。
	_ram.received(self, batch)
	return true
