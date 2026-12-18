extends Node3D

const Remote := preload("res://scripts/remote_player.gd")
const Mob := preload("res://scripts/raid_mob.gd")
const Data := preload("res://scripts/raid_data.gd")
const Motion := preload("res://scripts/net_v2/motion.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")
const PLAYER_ROW := {"kind": "player"}
const UNKNOWN := {}
var _models := {}
var _labels := {}
var _births := {}
var _nodes := {}
var _names := {}
# 服务端认定正在休战的真人。只用来提示，能不能打由房间裁定。
var _truces := {}
# 同代隐身的修士。木偶按距离淡掉，名牌收起，近身选敌也就选不到。
var _veils := {}
# 弹道事件没有施法者代次，取外观时必须与最新可见席位核对。
var fajue_looks := {}
var _font: Font
var _age := 0.0
var _material: StandardMaterial3D
var _spares: Array[Node] = []
var _tags: Array[Label3D] = []
var _borrowed: Array[Label3D] = []
# 只有位置、生命、模型或名单变化时才需要重新匹配标签和出生号。
var _dirty := true
var _last_origin := Vector3.ZERO
var _schedule := 0
var _pending := {}
# 出手走位用：最近一次收到的位置、步号和走速，以及每个怪的胸口高和出手间距。只记角色槽，随本轮视图一起释放。
var _tracks := {}
var _bodies := {}
const MAX_PUPPETS := 64


# 在涩谷已校验、尚未交给玩家时分帧编好首批网格。候选场景回滚时随场景释放，不能跨图沿用旧身份。
static func prepare(city: Node3D, font: Font) -> void:
	var pool := Node3D.new()
	pool.name = "WarmMirrors"
	pool.visible = true
	city.add_child(pool)
	for kind in Data.ExMobs.IDS:
		if str(kind).begins_with("city_"):
			Mob._meshes(Data.mob_def(Data.ex_def(str(kind))))
			await city.get_tree().process_frame
			if not is_instance_valid(city) or not city.is_inside_tree():
				return
	# 一次进场可能同帧首见二十多只怪，将标签创建分摊在黑幕内，避免堵住权威帧转交。
	for group in 8:
		for i in 4:
			var badge := Label3D.new()
			badge.visible = false
			badge.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			badge.font = font
			pool.add_child(badge)
		await city.get_tree().process_frame
		if not is_instance_valid(city) or not city.is_inside_tree():
			return
	for i in 2:
		var peer := Remote.new()
		peer.room_mirror = true
		peer.visible = false
		pool.add_child(peer)
		await city.get_tree().process_frame
		if not is_instance_valid(city) or not city.is_inside_tree():
			return


# 只读权威名单给出的实体槽，匿名号同名时仍独立。旧帧不再有名额的木偶立即释放。
func presence(msg: Dictionary) -> void:
	_dirty = true
	_names.clear()
	for peer: Dictionary in msg.list:
		if msg.entities.has(peer.id):
			_names[int(msg.entities[peer.id])] = str(peer.name) if peer.name else "道友"


func models(msg: Dictionary) -> void:
	_dirty = true
	_models.clear()
	_truces.clear()
	_veils.clear()
	fajue_looks.clear()
	for row: Dictionary in msg.rows:
		var id := int(row.id)
		# 真人外观也只认本次可见集，离开视野时不沿用旧装配。
		if id < 40:
			if row.get("fj") is String and row.fj.length() <= 40:
				fajue_looks[id] = row
			if row.get("truce") == true:
				_truces[id] = int(row.incarnation)
			if row.get("veiled") == true:
				_veils[id] = int(row.incarnation)
			continue
		_models[id] = row
		# 可见集变更才查怪物表，避免每帧生成临时名称和配置字典。
		if _births.get(id, -1) != int(row.incarnation):
			forget(id)
			_births[id] = int(row.incarnation)
			_bodies[id] = _body_of(row)
			_labels[id] = "助战 · " + str(row.get("name", "道友")) if row.kind == "aid" else "敌对修士" if row.kind == "rival" else ("精英 · " if row.elite else "") + str(Data.mob_def(Data.ex_def(row.kind)).name)


# 和房间同一套方块体型（ai/mob.ts 的 mobBody）。x 是胸口离脚底多高，y 是出手时离胸口多远：身体表面外 0.95 米。
# 朝哪边不下发，按长的那一边算，站得稍远一点仍够得着。修士没有身体表面，按一米四。
static func _body_of(row: Dictionary) -> Vector2:
	if row.kind in ["rival", "aid"]:
		return Vector2(0.95, 1.4)
	var size := float(row.size)
	match str(Data.mob_def(Data.ex_def(str(row.kind))).get("shape", "")):
		"brute":
			return Vector2(1.5 * size, 0.95 + 0.65 * size)
		"beast":
			return Vector2(0.95 * size, 0.95 + 0.95 * size)
	return Vector2(0.95 * size, 0.95 + 0.5 * size)


# 每收到一次位置记一笔。走速按服务端步号算，不按到达时刻，网络抖动不会变成忽快忽慢。
func track(id: int, at: Vector3, tick: int, period: float) -> void:
	var row: Array = _tracks.get(id, [])
	if row.is_empty():
		_tracks[id] = [at, tick, Vector3.ZERO]
		return
	var steps := tick - int(row[1])
	if steps <= 0:
		return
	var v := (Motion.nearest(at, row[0], period) - (row[0] as Vector3)) * 20.0 / float(steps)
	row[0] = at
	row[1] = tick
	# 被打退、打飞和瞬移的不往前推，隔太久才来一次的也不推。
	row[2] = v if steps <= 4 and v.length_squared() <= 144.0 else Vector3.ZERO


# 这只怪现在的胸口位置和出手间距。lead 是画面比房间晚多久，把它往前推到自己出手那一包被处理的时候。
func seen(id: int, at: Vector3, tick: int, lead: float, origin: Vector3, period: float) -> Array:
	var row: Array = _tracks.get(id, [])
	var body: Vector2 = _bodies.get(id, Vector2(0.95, 1.4))
	# 两步没有新位置就是停下了，站着不动的怪房间也不会反复发。
	if not row.is_empty() and tick - int(row[1]) <= 2:
		at += (row[2] as Vector3) * lead
	return [Motion.nearest(at, origin, period) + Vector3.UP * body.x, body.y]


# 旁人出招：转向那边，摆出那一招的架势。seq 留空只转身。
func face(id: int, yaw: float, seq: String) -> void:
	var puppet := _nodes.get(id) as Remote
	if puppet == null or not puppet.visible:
		return
	puppet.rotation.y = yaw
	if seq != "" and puppet.rig != null:
		puppet.rig.w_up_target = 1.0
		puppet.rig.w_leg_target = 1.0
		puppet.rig.play(seq)


# 供表现层决定要不要锁他。旧代次的标记不算数。
func truced(id: int, birth: int) -> bool:
	return _truces.get(id, -1) == birth


func use_pool(pool: Node3D) -> void:
	if is_instance_valid(pool):
		for child in pool.get_children():
			if not child.visible and not child.is_queued_for_deletion():
				if child is Label3D:
					_tags.append(child)
				elif child is Remote:
					_spares.append(child)


func take_badge() -> Label3D:
	if _tags.is_empty():
		return Label3D.new()
	var tag := _tags.pop_back() as Label3D
	_borrowed.append(tag)
	tag.visible = true
	return tag


# 预建木偶挂在城市下面，同图重连只释放本轮实际借用的实例。
func _exit_tree() -> void:
	# 预热标签的父节点在地图中，不能留到下一轮占用旧席位。
	for tag in _borrowed:
		if is_instance_valid(tag):
			tag.queue_free()
	for puppet: Node3D in _nodes.values():
		if is_instance_valid(puppet) and puppet.get_parent() != self:
			puppet.queue_free()


func heartbeat() -> void:
	_dirty = true
	_age = 0.0


func forget(id: int) -> void:
	_pending.erase(id)
	_labels.erase(id)
	_births.erase(id)
	_bodies.erase(id)
	_tracks.erase(id)
	if _nodes.has(id):
		_nodes[id].queue_free()
		_nodes.erase(id)


# 复用怪物的缓存网格，不生成本地 RaidMob、碰撞、掉落或寻路节点。
func _make(row: Dictionary) -> Node3D:
	if row.kind in ["rival", "player", "aid"]:
		# 不重复进出场景树，骨骼和部件重挂本身也会占用一帧。
		if not _spares.is_empty():
			var peer := _spares.pop_back() as Node3D
			peer.visible = true
			return peer
		var puppet := Remote.new()
		puppet.room_mirror = true
		return puppet
	var body := Node3D.new()
	var cfg := Data.mob_def(Data.ex_def(str(row.kind)))
	var meshes := Mob._meshes(cfg)
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 3:
		var part := MeshInstance3D.new()
		part.mesh = meshes[i]
		part.material_override = _material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i > 0:
			part.position = meshes[i + 2]
		body.add_child(part)
	body.scale = Vector3.ONE * float(row.size)
	return body


# 断流隐藏，跨缝选近像，大位移直接吸附。目标位置与起手显示步仍由原有战斗通道独立核对。
func advance(dt: float, tags: Dictionary, targets: Dictionary, sync: RefCounted, origin: Vector3, period: float) -> void:
	_age += dt
	var fresh := _age < 1.5
	var resolve := _dirty or fresh != visible or dt >= 0.1
	_dirty = false
	visible = fresh
	# 大跨缝仍需重取近像；普通帧直接沿用本轮刚核过的标签与目标。
	var shifted := period > 0.0 and origin.distance_squared_to(_last_origin) > 0.0625 * period * period
	_last_origin = origin
	# 近处每帧跟随，远处模型交错更新。标签仍按最新同步帧更新，跨缝或瞬移不等分档。
	_schedule += 1
	var timeline := sync as Sync
	var blend := 1.0 - exp(-16.0 * dt)
	for id: int in tags:
		var tag: Label3D = tags[id]
		# 快路径只更新模型。位置帧或状态帧抵达会置脏，下一个显示步前完整更新目标。
		if not resolve and not shifted and _nodes.has(id) and timeline.known(id) and tag.visible:
			_follow(_nodes[id], tag.global_position - Vector3.UP * 2.0, id, origin, period, blend, dt)
			continue
		var row: Dictionary = _models.get(id, UNKNOWN)
		# 战斗目标与名称使用最近一次真实帧，平滑只改模型，禁止平滑产生新的命中位置。
		var point := Motion.nearest(targets.get(id, tag.global_position), origin, period)
		if timeline.round_id > 0 and tag.global_position != point:
			tag.global_position = point
		var label: String = ""
		if id < 40 and _names.has(id):
			row = PLAYER_ROW
			label = _names[id]
			if _truces.has(id) and timeline.matches_birth(id, _truces[id]):
				# 名牌也只用随包字库已有的字，保证网页和桌面提示一致。
				label += " · 禁止互攻"
		elif id >= 40 and not row.is_empty() and timeline.matches_birth(id, int(row.incarnation)):
			label = _labels.get(id, "")
		# 初始描述可能迟于位置，先保留服务器已确认的目标标识，不借用上一代模型。
		# 插值不能复活已被死亡回执隐藏的标签，玩家再起后同一木偶直接跟到新位置。
		var active := visible and (timeline.round_id <= 0 or timeline.known(id))
		# 助战不是可选目标。收起会被近身选敌遍历到的标签，名字改挂在木偶身上，免得招式白放。
		var shown: bool = active and row.get("kind") != "aid" and not (_veils.has(id) and timeline.matches_birth(id, _veils[id]))
		if tag.visible != shown:
			tag.visible = shown
			if not shown:
				tag.remove_meta(&"room_hp")
		if label.is_empty():
			if _nodes.has(id) or _pending.has(id):
				forget(id)
			continue
		# 受伤后仍要响应真人休战的开关，按本轮名字、休战和血量拼合。怪物沿用原回执标签。
		if tag.has_meta(&"room_hp"):
			if id < 40:
				label += str(tag.get_meta(&"room_hp"))
			else:
				label = tag.text
		if tag.text != label:
			tag.text = label
		var to := point - Vector3.UP * 2.0
		var puppet := _nodes.get(id) as Node3D
		if puppet == null:
			if not active:
				_pending.erase(id)
				continue
			# 同帧多包只保留最新落点；模型创建与骨骼绘制在表现阶段按帧限额。
			if _nodes.size() + _pending.size() < MAX_PUPPETS or _pending.has(id):
				_pending[id] = [row, to]
				_font = tag.font
			continue
		if not active:
			if puppet.visible:
				puppet.visible = false
			continue
		if not puppet.visible:
			puppet.global_position = to
			puppet.visible = true
		_follow(puppet, to, id, origin, period, blend, dt)


func _follow(puppet: Node3D, to: Vector3, id: int, origin: Vector3, period: float, blend: float, dt: float) -> void:
	var pos := Motion.nearest(puppet.global_position, origin, period)
	var shift := to - pos
	var snap := shift.length_squared() > 900.0
	var far := to.distance_squared_to(origin) > 3600.0
	if far and not snap and pos == puppet.global_position and ((_schedule + id) & 1) != 0:
		return
	var rate := blend * (2.0 - blend) if far else blend
	if shift.length_squared() > 0.000001 or pos != puppet.global_position:
		puppet.global_position = to if snap else pos + shift * rate
	if shift.x * shift.x + shift.z * shift.z > 0.0001:
		puppet.rotation.y = lerp_angle(puppet.rotation.y, atan2(-shift.x, -shift.z), rate)
	if puppet is Remote:
		puppet.room_stride(dt * 2.0 if far else dt, 0.0 if snap else shift.length() * rate)
		puppet.room_veil(_veils.has(id), to.distance_to(origin), dt * 2.0 if far else dt)


# 在主场景完成目标位置更新后最多建一个模型。替换、删除或断流会取消旧任务。
func _process(_delta: float) -> void:
	if _pending.is_empty() or not visible:
		return
	var id: int = _pending.keys()[0]
	var task: Array = _pending[id]
	_pending.erase(id)
	var puppet := _make(task[0])
	if puppet.get_parent() == null:
		add_child(puppet)
	if task[0].get("kind") == "aid":
		_name_aid(puppet, _labels.get(id, "助战"))
	puppet.global_position = task[1]
	_nodes[id] = puppet

# 名牌随木偶一起释放，不占选敌用的标签。
func _name_aid(puppet: Node3D, text: String) -> void:
	var badge := Label3D.new()
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.font = _font
	badge.text = text
	badge.modulate = Color("9be8c4")
	badge.position = Vector3.UP * 2.0
	puppet.add_child(badge)
