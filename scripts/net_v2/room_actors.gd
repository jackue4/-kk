extends Node3D

const Remote := preload("res://scripts/remote_player.gd")
const Mob := preload("res://scripts/raid_mob.gd")
const Data := preload("res://scripts/raid_data.gd")
const Motion := preload("res://scripts/net_v2/motion.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")
const CrowdFar := preload("res://scripts/net_v2/crowd_far.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")
const VK := preload("res://scripts/vivid/vk.gd")
const PLAYER_ROW := {"kind": "player"}
const UNKNOWN := {}
# 涩谷的敌对修士也会在放行时亮名牌，预热与正式显示共用这四个本地字，不能去读真人或助战名称。
const RIVAL_LABEL := "敌对修士"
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
var _blades := {}        # 真人槽 → 剑光外观（没下发 = 默认那套）
var _font: Font
var _age := 0.0
var _since_resolve := 0.0
var _material: StandardMaterial3D
var _spares: Array[Node] = []
var _tags: Array[Label3D] = []
# 回收池随本轮 RoomActors 存亡，和地图中的未借预热节点分开，不能被重连后的新视图借到。
var _idle_peers: Array[Remote] = []
var _idle_mobs: Array[Node3D] = []
var _idle_tags: Array[Label3D] = []
var _idle_time := 0.0
var _name_lives := {}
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
# 两图重连时不能把预热推测出的网格留在静态表，也不能删进图前就有的共享模型。
var _warm_meshes := {}
# PF-182 远处的真人换成合批的低模假人，近处留 _keep 个完整模型。假人也登记在 _nodes 里，读位置的地方不用改。
var _crowd_on := CrowdFar.enabled()
var _keep := CrowdFar.keep()
var _crowd: CrowdFar
var _far := {}
# 助战和真人用同一套木偶，首领战里一来十几个。手机档也算进完整模型的名额，超出的换低模。
var _aid_far: bool = _crowd_on and Vfx.lite
var _aid_on := {}        # 在场的助战 → 出生号。他们的标签一直收着，不能拿标签亮没亮判断人在不在
# 骑龙的要藏人身、觉醒的有描边，都挂在完整模型上。
var _riders := {}
var _awake := {}
# 正在跟本人交手的，到这个时刻（毫秒）为止一直用完整模型。
var _hold := {}
var _self_id := -1
var _heard: Sync
var _full := 0
var _rank_at := 0.0
var _swap_at := 0.0
# PF-182 站住不动、已经跟到位的怪：服务端不重发静止怪的位置，所以大半的怪逐帧算下来都是「没有要更新的」。
# 记下跟到位时的出生号和服务端位置，后面的帧先核对这两样，都没变就整条跳过。换代、死亡、名牌收起、
# 形象或名册重发（_full）、大跨缝、断流恢复都不走这条；位置一变也自然对不上。
var _still := {}         # id → 出生号
var _still_at := {}      # id → 当时的服务端位置（未折回近像）
var _full_pass := true   # 名册或形象来过，下一次核对要把每个人都过一遍
# 还在走动的人和怪：上次从头核对完一切正常的，记下出生号和名牌上的字。之后只来了新位置时，这两样没变就只搬位置，
# 不再重拼名牌、重查休战和隐身。名册和形象一来（_full_pass）全部重核。
var _plain := {}         # id → 出生号
var _plain_text := {}    # id → 名牌上的字
var _at_rest := false    # 刚跑完的那次 _follow：是只怪、已经跟到位、什么也没更新。不走返回值，SV-24 的回放脚本覆写了 _follow
static var _pf182_base: bool = PerfFlags.baseline("PF-182", OS.get_cmdline_user_args())
# 百人同屏：名单和形象来了只重核真变了的人，平时一人升级不再让全场重拼名牌。--bs-room-old 单独退回整份重来。
static var _by_row: bool = not _pf182_base and not OS.get_cmdline_user_args().has("--bs-room-old")
var _looks := {}         # 真人槽 → 上一份形象
var _mute := {}          # 还没有名字和身子的真人槽，名牌只收绘制层，visible 照旧给选敌用
# 两包之间的显示帧只有还在追位置的完整模型要动。上一次核对时记下是哪几个，其余的人和名牌这一帧连看都不用看。
var _movers: Array[int] = []
var _saw_dead := PackedByteArray()      # 上一次核对时全场的生死，对不上就从头核对
var _saw_born := PackedInt64Array()
var _orphan := false     # 有真人槽换了命而名字还没重新绑定，等下一包名单
# 别人的昵称什么字都有，字形只能现做：桌面档一个字近 6 毫秒，满员房名单一到会整整卡住三秒。
# 所以新名字先收着名牌排队，_spell_step 备齐了字再写上去。被名次挤掉不画的先不备。
var _spell := {}         # 真人槽 → 名牌
var _told := {}          # 真人槽 → 已经写上名牌的名字
var _want := {}          # 排队的人里名次排得上、该亮的
var _ranked := false     # 这一档限了名牌张数
var _batch := {}                 # 正在一起备的几个人：真人槽 → 名字
var _ink_jobs: Array = []        # 他们还没备过的字 [字, 字体编号, 字号, 描边]
var _ink_task := -1
var _ink_from := 0               # 到这一帧才开下一批
static var _inked := {}  # 字体 → {备过的字: true}，跟着字体整局常驻
static var _inline: bool = OS.has_feature("web") or OS.get_cmdline_user_args().has("--pf182-lite")


# 模型包常比进场基线晚到，放行后才同时显示十几个名牌会在网页单线程集中生成距离场。
# 借原预热的帧等本轮模型，每帧只排一个字或建一种网格；换图、换轮或遮幕结束就丢掉余量，不挡揭幕。
func warm_city_badges(city: Node3D, main: Node, veil: ColorRect, map_id := "city") -> void:
	var prefix := str({"city": "city_", "sfgate": "sf_", "tokyo_tower": "tk_"}.get(map_id, ""))
	if prefix.is_empty():
		return
	# 假人的着色器也趁这段黑幕编好。prepare 那时地图还藏着、3D 也停画，编不出来。不等它，也不挡揭幕。
	if _crowd_on:
		CrowdFar.warm(city)
	var prepared := {}
	var epoch := int(main.get("_room_round"))
	var done := {}
	var ts := TextServerManager.get_primary_interface()
	var sample: MeshInstance3D
	# 扩城先按空基线试画，名册到达后可能切到白天。网格已缓存仍可能缺另一套日光散射程序。
	# 只守到原有遮幕结束，名牌已齐时不再扫描名册，同一材质最多额外试画一次。
	var mood_env := city.get("env") as Environment if map_id == "city" and city.has_node("CityMood") else null
	var watch_mesh: Mesh
	var scatter := false
	var labels_done := false
	while done.size() < 32 or watch_mesh != null or sample != null:
		await get_tree().process_frame
		# 试画只占一个已有的遮幕帧。即使换轮、揭幕或模型消失，也要先摘掉样本再核对退出条件。
		if is_instance_valid(sample):
			sample.free()
			sample = null
		if (not is_inside_tree() or is_queued_for_deletion()
				or not is_instance_valid(city) or city.is_queued_for_deletion() or not city.is_inside_tree()
				or not is_instance_valid(veil) or not veil.is_visible_in_tree() or veil.color.a < 0.999
				or not is_instance_valid(main) or main.get("level") != city or main.get("_room_actors") != self
				or main.get("_room_round") != epoch or main.get("_room_state") != "ready"
				or not main.get("_switching") or not main.get("_room_warming")):
			return
		if watch_mesh != null and (mood_env.fog_sun_scatter > 0.0) != scatter:
			var current := get_viewport().get_camera_3d()
			if current != null and current.get_cull_mask_value(1) and is_visible_in_tree():
				sample = _warm_part(watch_mesh, current)
				watch_mesh = null
				# 样本下一帧必须先被清理，不能因为 32 字已满而跳出循环。
				continue
		if labels_done or done.size() >= 32:
			if watch_mesh != null:
				continue
			return
		if _models.is_empty():
			continue
		var tags: Dictionary = main.get("_room_people")
		var next_char := ""
		var badge: Label3D
		var used_frame := false
		var eye := get_viewport().get_camera_3d() if _material == null and is_visible_in_tree() else null
		# 只取当前可见集的本地怪物和涩谷敌对修士，跳过真人、助战和未到的标签。
		for id: int in _models:
			if id < Sync.PLAYERS:
				continue
			var row: Dictionary = _models[id]
			var rival: bool = map_id == "city" and row.kind == "rival"
			# 野外精英也属涩谷，但其编号以 field_ 开头。只在实际同屏时预备，避免全城额外加载六种网格。
			var wild := map_id == "city" and str(row.kind).begins_with("field_")
			if not rival and ((not wild and not str(row.kind).begins_with(prefix)) or not Data.ExMobs.IDS.has(row.kind)):
				continue
			badge = tags.get(id) as Label3D
			if not is_instance_valid(badge) or badge.is_queued_for_deletion() or not badge.is_inside_tree():
				continue
			var label: String = _labels.get(id, "")
			if label.is_empty() or (rival and label != RIVAL_LABEL):
				continue
			# 涩谷在 prepare 已经建过网格。另两图只给实际到场的前八种做 _make 会用的三块网格，
			# 不创建木偶、不写标签或待出场队列；关掉距离场也可独立复用这些网格。
			if (map_id != "city" or wild) and prepared.size() < 8 and not prepared.has(row.kind):
				var cfg := Data.mob_def(Data.ex_def(str(row.kind)))
				prepared[row.kind] = true
				if not Mob._mesh_cache.has(cfg.name):
					var made := Mob._meshes(cfg)
					_warm_meshes[cfg.name] = made
					_shell(made)
					used_frame = true
					break
			# 单纯缓存网格不触发网页的受光、双面顶点色变体。摄像机前只试画一块已备好的躯干，
			# 与首个真实镜像共用材质，不生成战斗节点，不借走修士，也不改变出场队列。
			if not rival and eye != null and eye.get_cull_mask_value(1):
				var name_key: String = Data.mob_def(Data.ex_def(str(row.kind))).name
				var meshes: Array = Mob._mesh_cache.get(name_key, [])
				if not meshes.is_empty():
					sample = _warm_part(meshes[0], eye)
					if mood_env != null:
						watch_mesh = sample.mesh
						scatter = mood_env.fog_sun_scatter > 0.0
					used_frame = true
					break
			if not badge.has_meta(&"pf10d") or badge.font == null:
				continue
			for ch: String in label:
				if ch != " " and not done.has(ch):
					next_char = ch
					break
			if not next_char.is_empty():
				break
		if used_frame:
			continue
		if next_char.is_empty():
			if done.is_empty() and prepared.is_empty():
				continue
			if watch_mesh != null:
				labels_done = true
				continue
			return
		# 使用名牌实际字体和字号排版，让文字服务选后备字库，避免给错误的字库生成字形。
		var line := TextLine.new()
		line.add_string(next_char, badge.font, badge.font_size)
		for glyph: Dictionary in ts.shaped_text_get_glyphs(line.get_rid()):
			var rid: RID = glyph["font_rid"]
			if rid.is_valid() and ts.font_is_multichannel_signed_distance_field(rid) and int(glyph["index"]) > 0:
				ts.font_render_glyph(rid, Vector2i(badge.font_size, 0), int(glyph["index"]))
		done[next_char] = true


# 在涩谷已校验、尚未交给玩家时分帧编好首批网格。候选场景回滚时随场景释放，不能跨图沿用旧身份。
static func prepare(city: Node3D, font: Font) -> void:
	var pool := Node3D.new()
	pool.name = "WarmMirrors"
	pool.visible = true
	city.add_child(pool)
	for kind in Data.ExMobs.IDS:
		if str(kind).begins_with("city_"):
			_shell(Mob._meshes(Data.mob_def(Data.ex_def(str(kind)))))
			await city.get_tree().process_frame
			if not is_instance_valid(city) or not city.is_inside_tree():
				return
	# 一次进场可能同帧首见全房的人和二十多只怪，将标签创建分摊在黑幕内，避免堵住权威帧转交。
	# 总帧数不变，满员房每帧多建几个（电脑上一个约 0.2 毫秒）。
	for group in 8:
		for i in (ceili((Sync.PLAYERS + 24) / 8.0) if _by_row else 4):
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
	# 地图这时还藏着，只烘骨骼表，着色器留给 warm_city_badges。
	await CrowdFar.warm(pool, false)


# 名单有三种包：本轮首包带整份 list；之后有人进出、升级只带 rows（按编号换行，没有的接在末尾）和 gone，
# 近处名额只带 near 和 far；什么都没变就只有时钟。返回空表 = 还没拿到过整份，接不上。
static func merge_roster(old: Dictionary, msg: Dictionary) -> Dictionary:
	if not msg.has("list") and not old.has("list"):
		return {}
	var next := old.duplicate()
	next.merge(msg, true)
	if not msg.has("list") and (msg.has("rows") or msg.has("gone")):
		var fresh := {}
		for row: Dictionary in msg.get("rows", []):
			fresh[row.id] = row
		var gone: Array = msg.get("gone", [])
		var list: Array = (old.list as Array).duplicate()
		# 离开又回来的人先删后加，排到末尾，和房间里的次序一致
		if not gone.is_empty():
			list = list.filter(func(row: Dictionary) -> bool: return not gone.has(row.id))
		for i in list.size():
			if fresh.is_empty():
				break
			var id: String = list[i].id
			if fresh.has(id):
				list[i] = fresh[id]
				fresh.erase(id)
		list.append_array(fresh.values())
		next.list = list
	if msg.has("near") or msg.has("far"):
		var slots: Dictionary = (old.get("entities", {}) as Dictionary).duplicate()
		for id: String in msg.get("far", []):
			slots.erase(id)
		slots.merge(msg.get("near", {}), true)
		next.entities = slots
	for key: String in ["rows", "gone", "near", "far"]:
		next.erase(key)
	return next


# 只对时的包每人每秒一份，不值得把全场名牌重核一遍。有人在同一个槽里换了命、名字还空着时例外，借它重新绑上。
func wants(msg: Dictionary) -> bool:
	return not _by_row or _orphan or msg.has("rows") or msg.has("gone") or _moved(msg)


# 近处名额动过没有
static func _moved(msg: Dictionary) -> bool:
	return msg.has("list") or msg.has("entities") or msg.has("near") or msg.has("far")


# 只读权威名单给出的实体槽，匿名号同名时仍独立。旧帧不再有名额的木偶立即释放。
# msg 是并好的整份名单，patch 是刚收到的那一包：只有几个人改了资料时就只看这几个。
func presence(msg: Dictionary, patch := {}) -> void:
	_dirty = true
	var few: bool = _by_row and not _orphan and patch.has("rows") and not _moved(patch) and (patch.get("gone", []) as Array).is_empty()
	_orphan = false
	var fresh := {}
	for peer: Dictionary in (patch.rows if few else msg.list):
		if msg.entities.has(peer.id):
			fresh[int(msg.entities[peer.id])] = str(peer.name) if peer.name else "同学"
	if not _by_row:
		_full_pass = true
		_names = fresh
		# 同一匿名名册在圈内进退时不一定重发，只有新名册能把名字绑定到另一个生命。
		_name_lives.clear()
		return
	if not few:
		for id: int in _names.keys():
			if not fresh.has(id):
				_names.erase(id)
				_name_lives.erase(id)
				_recheck(id)
	for id: int in fresh:
		# 名字没换、上次绑的那条命也还在，就不用再核。命换过的照旧由这份新名册重新绑定。
		if _names.get(id, "") == fresh[id] and _heard != null and _name_lives.has(id) and _heard.matches_birth(id, _name_lives[id]):
			continue
		_names[id] = fresh[id]
		_name_lives.erase(id)
		_recheck(id)


# 下一次核对时这一个人从头过一遍，其余照样只搬位置。
func _recheck(id: int) -> void:
	_plain.erase(id)
	_still.erase(id)


func _drop_look(id: int) -> void:
	_truces.erase(id)
	_veils.erase(id)
	_riders.erase(id)
	_awake.erase(id)
	fajue_looks.erase(id)
	_blades.erase(id)


func blade_look(id: int) -> String:
	return str(_blades.get(id, ""))


func models(msg: Dictionary) -> void:
	_dirty = true
	if not _by_row:
		_full_pass = true
		_models.clear()
		_truces.clear()
		_veils.clear()
		_riders.clear()
		_awake.clear()
		fajue_looks.clear()
		_blades.clear()
	var seen := {}
	for row: Dictionary in msg.rows:
		var id := int(row.id)
		seen[id] = true
		# 真人外观也只认本次可见集，离开视野时不沿用旧装配。
		if id < Sync.PLAYERS:
			if _by_row:
				if _looks.get(id) == row:
					continue
				_looks[id] = row
				_drop_look(id)
				_recheck(id)
			if row.get("fj") is String and row.fj.length() <= 40:
				fajue_looks[id] = row
			if row.get("blade") is String and row.blade.length() <= 16:
				_blades[id] = row.blade
			if row.get("truce") == true:
				_truces[id] = int(row.incarnation)
			if row.get("veiled") == true:
				_veils[id] = int(row.incarnation)
			if row.get("riding") == true:
				_riders[id] = true
			if row.get("awake") == true:
				_awake[id] = true
			continue
		# 收过木偶的（forget）出生号已经清掉，行没变也要重建
		if _by_row:
			if _births.get(id, -1) == int(row.incarnation) and _models.get(id) == row:
				continue
			_recheck(id)
		_models[id] = row
		# 可见集变更才查怪物表，避免每帧生成临时名称和配置字典。
		if _births.get(id, -1) != int(row.incarnation):
			forget(id)
			_births[id] = int(row.incarnation)
			_bodies[id] = _body_of(row)
			_labels[id] = "助战 · " + str(row.get("name", "同学")) if row.kind == "aid" else RIVAL_LABEL if row.kind == "rival" else ("精英 · " if row.elite else "") + str(Data.mob_def(Data.ex_def(row.kind)).name)
	if _by_row:
		# 整表仍是删除的唯一依据：这份里没有的就是离开视野了
		for id: int in _looks.keys():
			if not seen.has(id):
				_looks.erase(id)
				_drop_look(id)
				_recheck(id)
		for id: int in _models.keys():
			if not seen.has(id):
				_models.erase(id)
				_recheck(id)
	# 假人刚隐身或刚上龙，下一帧就换，不等排队的 0.15 秒。
	for id: int in _far:
		if _must_full(id):
			_rank_at = 0.0


# 近的先亮，正在打的那个始终亮，休战的人往前排。只关绘制层：选敌和木偶都拿 visible 当在不在场，不能动它。
# rule.x 最多亮几张、rule.y 多少米内（0 = 不限），prey 是本人手上打着的那一只。
static func rank_tags(tags: Dictionary, here: Vector3, view: Node3D, rule: Vector2, prey: int) -> void:
	# 距离和序号拼成一个整数排，百来张名牌不必逐对回调脚本比大小
	var order := PackedInt64Array()
	var badges: Array[Label3D] = []
	var ids := PackedInt32Array()
	var gaps := PackedFloat32Array()
	var now := Time.get_ticks_msec()
	if view != null:
		view._ranked = true
		view._want.clear()
	for id: int in tags:
		var badge := tags[id] as Label3D
		if not is_instance_valid(badge) or not badge.visible:
			continue
		var away := badge.global_position.distance_to(here)
		var rank := away
		if view != null:
			# 还没名字的由 advance 收着，不占名额
			if view._mute.has(id):
				continue
			if int(view._hold.get(id, 0)) > now:
				rank = -1.0
			elif view._truces.has(id):
				rank *= 0.5
		if id == prey:
			rank = -1.0
		# 亮着的让一截，站在边界上的人不会来回闪。
		if badge.layers != 0:
			away *= 0.92
			rank *= 0.85
		order.append((int((rank + 1.0) * 256.0) << 12) | badges.size())
		badges.append(badge)
		ids.append(id)
		gaps.append(-1.0 if rank < 0.0 else away)
	order.sort()
	for i in order.size():
		var k := int(order[i]) & 4095
		var on := gaps[k] < 0.0 or (i < int(rule.x) and (rule.y <= 0.0 or gaps[k] <= rule.y))
		var badge := badges[k]
		# 名字还没备好的先占着名次，备好了自己会亮
		if view != null and view._spell.has(ids[k]):
			if on:
				view._want[ids[k]] = true
		elif (badge.layers != 0) != on:
			badge.layers = 1 if on else 0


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
	if _crowd_on and id < Sync.PLAYERS and _nodes.has(id):
		# 近处冲着本人来的，马上换回完整模型。
		var gap: Vector3 = _last_origin - (_nodes[id] as Node3D).global_position
		if gap.length_squared() < 625.0 and Vector3(-sin(yaw), 0.0, -cos(yaw)).dot(Vector3(gap.x, 0.0, gap.z).normalized()) > 0.9:
			hold_full(id)
	if _far.has(id):
		if _far[id].visible:
			_crowd.play(_far[id], yaw, seq)
		return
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
	# 再借的标签保留字体和预热设置，旧身份、血量与怪物颜色已在归还时清掉。
	if not _idle_tags.is_empty():
		var saved := _idle_tags.pop_back() as Label3D
		saved.show()
		return saved
	if _tags.is_empty():
		return Label3D.new()
	var tag := _tags.pop_back() as Label3D
	_borrowed.append(tag)
	tag.visible = true
	return tag


# 预建木偶挂在城市下面，同图重连只释放本轮实际借用的实例。
func _exit_tree() -> void:
	if _ink_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_ink_task)
		_ink_task = -1
	# 退场可能晚于新基线，只回收这轮新增且之后未被替换的项，不触碰已由其他节点引用的网格本体。
	for key: String in _warm_meshes:
		if is_same(Mob._mesh_cache.get(key), _warm_meshes[key]):
			Mob._mesh_cache.erase(key)
	_warm_meshes.clear()
	# 预建镜像也可能刚归还。其父节点是地图，重连时必须与当前视图一起清掉。
	for peer in _idle_peers:
		if is_instance_valid(peer) and peer.get_parent() != self:
			peer.queue_free()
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


# 只有正式 REMOVE 可以入池。临时缺少形象、失配换代、身份不明仍由 forget 整体销毁。
func retire(id: int, tag: Label3D) -> void:
	if is_instance_valid(tag) and not tag.is_queued_for_deletion():
		tag.hide()
		if _idle_tags.size() < Sync.PLAYERS and tag.get_child_count() == 0:
			tag.text = ""
			VK.name_font(tag, false)
			tag.modulate = Color.WHITE
			tag.remove_meta(&"room_hp")
			_idle_tags.append(tag)
			_idle_time = 0.0
		else:
			tag.queue_free()
	var puppet := _nodes.get(id) as Node3D
	if is_instance_valid(puppet) and not puppet.is_queued_for_deletion():
		if puppet is Remote:
			if _idle_peers.size() < 8 and puppet.room_park():
				_idle_peers.append(puppet)
				_idle_time = 0.0
				_nodes.erase(id)
		elif id >= Sync.PLAYERS and not _far.has(id) and _bodies.has(id) and _idle_mobs.size() < 12 and puppet.get_child_count() == 1:
			puppet.hide()
			_idle_mobs.append(puppet)
			_idle_time = 0.0
			_nodes.erase(id)
	_drop_look(id)
	_looks.erase(id)
	_mute.erase(id)
	_spell.erase(id)
	_told.erase(id)
	_want.erase(id)
	# 他可能换一条命回到同一个槽，名单却没变，下一包得把名字重新绑一遍
	_orphan = _orphan or _names.has(id)
	forget(id)


# 高速往返只保留短暂空闲。静置后每帧至多析构一个，避免长时间挂着多余模型或一起释放。
func _trim(dt: float) -> void:
	if _idle_peers.is_empty() and _idle_mobs.is_empty() and _idle_tags.is_empty():
		return
	_idle_time += dt
	if _idle_time < 3.0:
		return
	# 远近换人随时要用完整模型，有假人时留两个现成的，免得每换一次就新建一个。
	if _idle_peers.size() > (0 if _far.is_empty() else 2):
		_idle_peers.pop_back().queue_free()
	elif not _idle_mobs.is_empty():
		_idle_mobs.pop_back().queue_free()
	elif not _idle_tags.is_empty():
		_idle_tags.pop_back().queue_free()


func forget(id: int) -> void:
	_pending.erase(id)
	_labels.erase(id)
	_births.erase(id)
	_bodies.erase(id)
	_tracks.erase(id)
	_hold.erase(id)
	_still.erase(id)
	_still_at.erase(id)
	_aid_on.erase(id)
	if _far.has(id):
		_crowd.drop(_far[id])
		_far.erase(id)
		_nodes.erase(id)
	if _nodes.has(id):
		_nodes[id].queue_free()
		_nodes.erase(id)


# 对时前后都用真实木偶的同一块躯干，避免为预热分配第二种材质。
func _warm_part(mesh: Mesh, eye: Camera3D) -> MeshInstance3D:
	var part := _mob_part(mesh)
	part.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(part)
	part.scale = Vector3.ONE * 0.25
	part.global_position = eye.global_position - eye.global_basis.z * 2.0 - mesh.get_aabb().get_center() * 0.25
	return part


# 两条路径必须使用相同的材质、面剔除和阴影设置，否则预热到的是别的着色器。
func _mob_part(mesh: Mesh) -> MeshInstance3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = _material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


# 镜像不摆手脚，躯干和两组肢体从来不动，合成一块画，每只怪少两次绘制。
# 结果接在同一份缓存的末尾，前五项照旧给单机怪用，释放时也跟着那一份走。
static func _shell(meshes: Array) -> Mesh:
	if meshes.size() < 6:
		var st := SurfaceTool.new()
		for i in 3:
			var at: Vector3 = meshes[i + 2] if i > 0 else Vector3.ZERO
			st.append_from(meshes[i], 0, Transform3D(Basis.IDENTITY, at))
		meshes.append(st.commit())
	return meshes[5]


# 复用怪物的缓存网格，不生成本地 RaidMob、碰撞、掉落或寻路节点。
func _make(row: Dictionary) -> Node3D:
	if row.kind in ["rival", "player", "aid"]:
		# 不重复进出场景树，骨骼和部件重挂本身也会占用一帧。
		# 优先使用同轮已归还的无特效镜像；借出时才恢复骨骼，沿用原有每帧一个上限。
		if not _idle_peers.is_empty():
			var saved := _idle_peers.pop_back() as Remote
			saved.room_reuse()
			return saved
		if not _spares.is_empty():
			var peer := _spares.pop_back() as Node3D
			peer.visible = true
			return peer
		var puppet := Remote.new()
		puppet.room_mirror = true
		return puppet
	var cfg := Data.mob_def(Data.ex_def(str(row.kind)))
	# 精英离开进场预热范围后才首次出现也会新建网格。只记本轮新增的项，退场沿用同一性校验。
	var own := str(row.kind).begins_with("field_") and not Mob._mesh_cache.has(cfg.name)
	var meshes := Mob._meshes(cfg)
	if own:
		_warm_meshes[cfg.name] = meshes
	var shell := _shell(meshes)
	# 怪物只借无脚本的外壳。不同体型必须重绑网格和比例，判定仍查该代的 _bodies。
	if not _idle_mobs.is_empty():
		var saved := _idle_mobs.pop_back() as Node3D
		saved.transform = Transform3D.IDENTITY
		(saved.get_child(0) as MeshInstance3D).mesh = shell
		saved.scale = Vector3.ONE * float(row.size)
		saved.show()
		return saved
	var body := Node3D.new()
	body.add_child(_mob_part(shell))
	body.scale = Vector3.ONE * float(row.size)
	return body


# 断流隐藏，跨缝选近像，大位移直接吸附。目标位置与起手显示步仍由原有战斗通道独立核对。
func advance(dt: float, tags: Dictionary, targets: Dictionary, sync: RefCounted, origin: Vector3, period: float) -> void:
	_age += dt
	_since_resolve += dt
	var fresh := _age < 1.5
	# 长帧之后要整体核对一遍。一直低于十帧的机器不必帧帧都做，隔四分之一秒一次。
	var long := dt >= 0.1 and _since_resolve >= 0.25
	var resolve := _dirty or fresh != visible or long
	# 只是来了新位置（没换名册、形象，也没断过流）的核对，站住不动的怪不必重拼名牌
	var lean := not (_full_pass or fresh != visible or long)
	if resolve:
		_full_pass = false
		_since_resolve = 0.0
		if not lean:
			_plain.clear()
	_dirty = false
	visible = fresh
	# 大跨缝仍需重取近像；普通帧直接沿用本轮刚核过的标签与目标。
	var shifted := period > 0.0 and origin.distance_squared_to(_last_origin) > 0.0625 * period * period
	_last_origin = origin
	_self_id = (sync as Sync).self_id
	# 近处每帧跟随，远处模型交错更新。标签仍按最新同步帧更新，跨缝或瞬移不等分档。
	_schedule += 1
	var timeline := sync as Sync
	var blend := 1.0 - exp(-16.0 * dt)
	if _crowd_on:
		if _heard != timeline:
			_heard = timeline
			timeline.notice.connect(_on_notice)
		if visible:
			_rank(dt)
	# 假人的位置由 _crowd 轮着推，没有新数据的帧这里只核对他还活着、名牌还亮着。
	var calm := not resolve and not shifted and timeline.round_id > 0 and not _far.is_empty()
	var born := timeline._birth
	var dead := timeline._dead
	var live := timeline.round_id > 0
	if _by_row and live and visible and not resolve and not shifted and dead == _saw_dead and born == _saw_born:
		_glide(tags, targets, born, origin, period, blend, dt)
		return
	var skip := live and not shifted and (lean or not resolve) and not _still.is_empty()
	var half := period * 0.5 if period > 0.0 else INF
	for id: int in tags:
		var tag: Label3D = tags[id]
		var lit: bool = tag.visible or born[id] > 0 and _aid_on.get(id, 0) == born[id]
		if calm and _far.has(id) and born[id] > 0 and dead[id] == 0 and lit:
			continue
		if skip:
			var life: int = _still.get(id, 0)
			if life > 0 and born[id] == life and dead[id] == 0 and lit:
				if not resolve:
					continue
				# 近像还是它本身（没跨过半圈）时，名牌和木偶该在的位置也就没变
				var at: Vector3 = _still_at[id]
				if targets.get(id) == at and absf(at.x - origin.x) < half and absf(at.z - origin.z) < half:
					continue
		if lean and resolve and live and visible and _plain.has(id) and born[id] == _plain[id] and dead[id] == 0 and lit and tag.text == _plain_text[id]:
			var there := Motion.nearest(targets.get(id, tag.global_position), origin, period)
			var held: Variant = _nodes.get(id)
			if is_instance_valid(held) and held.visible:
				if tag.global_position != there:
					tag.global_position = there
				if _far.has(id):
					held.to = there - Vector3.UP * 2.0
				else:
					_follow(held, there - Vector3.UP * 2.0, id, origin, period, blend, dt)
					_settle(id, there, targets, born)
				continue
		# 快路径只更新模型。位置帧或状态帧抵达会置脏，下一个显示步前完整更新目标。
		if not resolve and not shifted and live and _nodes.has(id) and id < Sync.ACTORS and born[id] > 0 and dead[id] == 0 and lit:
			var spot := tag.global_position
			_follow(_nodes[id], spot - Vector3.UP * 2.0, id, origin, period, blend, dt)
			_settle(id, spot, targets, born)
			continue
		var row: Dictionary = _models.get(id, UNKNOWN)
		# 战斗目标与名称使用最近一次真实帧，平滑只改模型，禁止平滑产生新的命中位置。
		var point := Motion.nearest(targets.get(id, tag.global_position), origin, period)
		if timeline.round_id > 0 and tag.global_position != point:
			tag.global_position = point
		var label: String = ""
		# 同号换代早于下一份名册时不沿用旧人的名字；同一次出生重新入圈则可继续使用。
		if id < Sync.PLAYERS and _names.has(id) and timeline.known(id):
			if not _name_lives.has(id):
				_name_lives[id] = timeline._birth[id]
			elif not timeline.matches_birth(id, _name_lives[id]):
				_names.erase(id)
				_orphan = true
		if id < Sync.PLAYERS and _names.has(id):
			row = PLAYER_ROW
			label = _names[id]
			if _truces.has(id) and timeline.matches_birth(id, _truces[id]):
				# 名牌也只用随包字库已有的字，保证网页和桌面提示一致。
				label += " · 禁止互攻"
		elif id >= Sync.PLAYERS and not row.is_empty() and timeline.matches_birth(id, int(row.incarnation)):
			label = _labels.get(id, "")
		# 初始描述可能迟于位置，先保留服务器已确认的目标标识，不借用上一代模型。
		# 插值不能复活已被死亡回执隐藏的标签，玩家再起后同一木偶直接跟到新位置。
		var active := visible and (timeline.round_id <= 0 or timeline.known(id))
		# 助战不是可选目标。收起会被近身选敌遍历到的标签，名字改挂在木偶身上，免得招式白放。
		var aid: bool = row.get("kind") == "aid"
		if aid and active and live and not _pf182_base:
			_aid_on[id] = born[id]
		elif not _aid_on.is_empty():
			_aid_on.erase(id)
		var shown: bool = active and not aid and not (_veils.has(id) and timeline.matches_birth(id, _veils[id]))
		if tag.visible != shown:
			tag.visible = shown
			if not shown:
				tag.remove_meta(&"room_hp")
		if label.is_empty():
			if _nodes.has(id) or _pending.has(id):
				forget(id)
			# 没名字的真人也没有身子，只剩一块写着槽号的牌子飘着。收掉绘制层，名单到了再亮。
			if _by_row and live and id < Sync.PLAYERS and not _mute.has(id):
				_mute[id] = true
				_spell.erase(id)
				tag.layers = 0
			continue
		# 受伤后仍要响应真人休战的开关，按本轮名字、休战和血量拼合。怪物沿用原回执标签。
		if tag.has_meta(&"room_hp"):
			if id < Sync.PLAYERS:
				label += str(tag.get_meta(&"room_hp"))
			else:
				label = tag.text
		if _by_row and live and id < Sync.PLAYERS and _told.get(id, "") != _names[id]:
			# 字还没备好。改了名的也收起来等，不留着旧名字
			if not _spell.has(id):
				if _spell.is_empty():
					_ink_from = maxi(_ink_from, Engine.get_process_frames() + 4)
				_spell[id] = tag
				_mute.erase(id)
				tag.layers = 0
				tag.text = ""
		else:
			if tag.text != label:
				# 助战那张收着的名牌也写着玩家起的名字，Label3D 藏着照样要生成字形
				VK.name_font(tag, id < Sync.PLAYERS or aid)
				tag.text = label
			if _spell.has(id) or _mute.has(id):
				_spell.erase(id)
				_mute.erase(id)
				tag.layers = 1
		var to := point - Vector3.UP * 2.0
		var puppet := _nodes.get(id) as Node3D
		if puppet == null:
			if not active:
				_pending.erase(id)
				continue
			# 近处名额已满，新来的先用假人，离得更近时由 _rank 换成完整模型。
			if not _pending.has(id) and _start_far(id):
				_far[id] = _crowd.add(to, 0.0, false)
				_nodes[id] = _far[id]
				if aid:
					_font = tag.font
					_name_aid(_far[id], label)
				continue
			# 同帧多包只保留最新落点；模型创建与骨骼绘制在表现阶段按帧限额。假人不占模型名额。
			if _nodes.size() - _far.size() + _pending.size() < MAX_PUPPETS or _pending.has(id):
				if _person(id) and not _pending.has(id):
					_full += 1
				_pending[id] = [row, to]
				_font = tag.font
			continue
		if _far.has(id):
			var fake: CrowdFar.Far = _far[id]
			fake.to = to
			if fake.visible != active:
				fake.visible = active
				_crowd.place(fake, to)
			if not active:
				_pending.erase(id)
			elif (shown or aid) and live and not _pf182_base:
				_plain[id] = born[id]
				_plain_text[id] = tag.text
			continue
		if not active:
			if puppet.visible:
				puppet.visible = false
			continue
		if not puppet.visible:
			puppet.global_position = to
			puppet.visible = true
		_follow(puppet, to, id, origin, period, blend, dt)
		_settle(id, point, targets, born)
		if (shown or aid) and live and id < Sync.ACTORS and born[id] > 0 and not _pf182_base:
			_plain[id] = born[id]
			_plain_text[id] = tag.text
	if _by_row:
		_saw_dead = dead.duplicate()
		_saw_born = born.duplicate()
		_movers.clear()
		for id: int in _nodes:
			# 倒下的人木偶收着，不用带。隐身的名牌收着但人还在走，所以看木偶不看名牌
			if not _far.has(id) and not _still.has(id) and _nodes[id].visible:
				_movers.append(id)
	if not _far.is_empty():
		_crowd.advance(origin, period, shifted)


# 没来新包也没跨缝、没人生死有变的显示帧，只把还没跟到位的往前带。
func _glide(tags: Dictionary, targets: Dictionary, born: PackedInt64Array, origin: Vector3, period: float, blend: float, dt: float) -> void:
	for id in _movers:
		if _far.has(id) or _still.has(id) or not _nodes.has(id) or not tags.has(id):
			continue
		var spot: Vector3 = tags[id].global_position
		_follow(_nodes[id], spot - Vector3.UP * 2.0, id, origin, period, blend, dt)
		_settle(id, spot, targets, born)
	if not _far.is_empty():
		_crowd.advance(origin, period, false)


# 近的先来，几个人攒成一批，备齐了一起写：每多写一次，整张字形图就要重传一次（桌面档一次二十多毫秒）。
# 桌面档一个字形近 6 毫秒，放后台线程做。网页没有线程，字形也便宜，一帧最多忙两毫秒。
# 写名字交给下一次核对，那里才知道要不要带休战和血量。
func _spell_step() -> void:
	if _ink_task >= 0:
		if not WorkerThreadPool.is_task_completed(_ink_task):
			return
		WorkerThreadPool.wait_for_task_completion(_ink_task)
		_ink_task = -1
	if _batch.is_empty():
		if _spell.is_empty() or _ranked and _want.is_empty() or Engine.get_process_frames() < _ink_from:
			return
		var order := []
		for id: int in _spell:
			var one: Variant = _spell[id]
			if is_instance_valid(one) and one.visible and _names.has(id) and (not _ranked or _want.has(id)) and _told.get(id, "") != _names[id]:
				order.append([one.global_position.distance_squared_to(_last_origin), id])
		order.sort()
		for row: Array in order.slice(0, 8 if _inline else 24):
			var id: int = row[1]
			var tag: Label3D = _spell[id]
			_batch[id] = _names[id]
			VK.name_font(tag, true)
			if tag.font == null:
				continue
			var done: Dictionary = _inked.get_or_add(tag.font, {})
			for ch: String in _batch[id]:
				if not done.has(ch):
					done[ch] = true
					_ink_jobs.append([ch, tag.font.get_rids(), tag.font_size, tag.outline_size])
	if not _ink_jobs.is_empty() and not _inline:
		# 一次只交八个字，离场时最多等这几十毫秒
		_ink_task = WorkerThreadPool.add_task(_ink.bind(_ink_jobs.slice(0, 8)))
		_ink_jobs = _ink_jobs.slice(8)
		return
	var until := Time.get_ticks_usec() + 2000
	while not _ink_jobs.is_empty():
		_ink([_ink_jobs.pop_back()])
		if Time.get_ticks_usec() >= until:
			return
	for id: int in _batch:
		if _spell.has(id):
			_told[id] = _batch[id]
			_recheck(id)
			_dirty = true
	_batch.clear()
	# 刚写上的这批要排版，和后台抢同一把锁会卡住整批的时间，错开几帧
	_ink_from = Engine.get_process_frames() + 4


# 排一遍版，文字服务就把这个字的字形做好了，描边要另做。只碰编号，不碰节点和资源，后台线程也能跑。
# 文字服务按字体加锁。每做一个歇一下，主线程这时要排版也插得进来。
static func _ink(jobs: Array) -> void:
	var ts := TextServerManager.get_primary_interface()
	for job: Array in jobs:
		var line := ts.create_shaped_text()
		ts.shaped_text_add_string(line, job[0], job[1], job[2])
		for glyph: Dictionary in ts.shaped_text_get_glyphs(line):
			var rid: RID = glyph["font_rid"]
			if int(job[3]) > 0 and int(glyph["index"]) > 0 and rid.is_valid() and not ts.font_is_multichannel_signed_distance_field(rid):
				ts.font_render_glyph(rid, Vector2i(job[2], job[3]), int(glyph["index"]))
		ts.free_rid(line)
		if jobs.size() > 1:
			OS.delay_usec(1000)


# 近处名额满了、骨骼表也烘好了，才能直接用假人出场。
func _start_far(id: int) -> bool:
	if not _crowd_on or not _person(id) or _full < _keep or _must_full(id):
		return false
	if _crowd == null:
		_crowd = CrowdFar.new()
		add_child(_crowd)
	return _crowd.ready_now()


# 占完整模型名额的：真人，手机档再加上助战。怪物和敌对修士不算。
func _person(id: int) -> bool:
	return id < Sync.PLAYERS or _aid_far and _models.get(id, UNKNOWN).get("kind") == "aid"


# 这几种人不管多远都用完整模型：隐身要淡出，骑龙要藏人身，跟本人交手的要看清动作。
func _must_full(id: int) -> bool:
	return _veils.has(id) or _riders.has(id) or int(_hold.get(id, 0)) > Time.get_ticks_msec()


## 接下来几秒这个人一直用完整模型，姿势每帧都摆。打中本人、被本人打中、冲着本人出招时自动调，别处要盯住谁也可以调
func hold_full(id: int, seconds := 5.0) -> void:
	if not _crowd_on or id < 0 or not _person(id):
		return
	_hold[id] = maxi(int(_hold.get(id, 0)), Time.get_ticks_msec() + int(seconds * 1000.0))
	if _far.has(id):
		_rank_at = 0.0
	var peer := _nodes.get(id) as Remote
	if peer != null:
		peer.set("room_focus_until", _hold[id])


func _on_notice(event: Dictionary) -> void:
	if int(event.get("kind", 0)) != Sync.Event.DAMAGE:
		return
	var from := int(event.get("source", -1))
	var hurt := int(event.get("id", -1))
	if hurt == _self_id:
		hold_full(from)
	elif from == _self_id and (_hold.has(hurt) or _hold.size() < _keep):
		# 一记大范围招扫到一片人时，不能把他们全换回来。已经在交手的照样续上。
		hold_full(hurt)


# 每 0.15 秒排一次远近，一次最多换一个。假人要比最远的完整模型近两成才换，免得两个人差不多远时来回跳。
func _rank(dt: float) -> void:
	_rank_at -= dt
	_swap_at -= dt
	# 没在进图时烘过的图，人多起来以后一帧烘一小件。
	if _crowd != null and _full > _keep:
		_crowd.ready_now()
	if _rank_at > 0.0:
		return
	_rank_at = 0.15
	for id: int in _hold.keys():
		if int(_hold[id]) <= Time.get_ticks_msec():
			_hold.erase(id)
	var worst := -1
	var worst_d := 0.0
	var best := -1
	var best_d := INF
	_full = 0
	for id: int in _nodes:
		if not _person(id):
			continue
		var held: Variant = _nodes[id]
		# 倒下的人不画，既不占名额也不用换。
		if not is_instance_valid(held) or not held.visible:
			continue
		var body: Node3D = held
		var fake := _far.has(id)
		if not fake and not body is Remote:
			continue
		if fake and _pending.has(id):
			_full += 1
			continue
		var must := _must_full(id)
		var gap := body.global_position.distance_squared_to(_last_origin) * (0.25 if _awake.has(id) else 1.0)
		if id >= Sync.PLAYERS:
			gap *= 4.0      # 名额先给真人
		if fake:
			if must:
				gap = -1.0
			if gap < best_d:
				best_d = gap
				best = id
		else:
			_full += 1
			if not must and gap > worst_d:
				worst_d = gap
				worst = id
	for id: int in _pending:
		if not _nodes.has(id) and _person(id):
			_full += 1
	if _crowd == null:
		if _full <= _keep:
			return
		_crowd = CrowdFar.new()
		add_child(_crowd)
	# 必须换回的先换，多出来的下一轮再退掉最远的。
	if best >= 0 and (best_d < 0.0 or _full < _keep):
		_pending[best] = [PLAYER_ROW if best < Sync.PLAYERS else _models[best], _crowd.shown(_far[best])]
	elif _full > _keep:
		if worst >= 0 and _crowd.ready_now():
			_to_far(worst)
	elif best >= 0 and worst >= 0 and best_d * 1.44 < worst_d and _swap_at <= 0.0:
		_to_far(worst)
		_pending[best] = [PLAYER_ROW if best < Sync.PLAYERS else _models[best], _crowd.shown(_far[best])]
		# 手里没有现成的模型就得新建，隔久一点再换。
		_swap_at = 0.15 if not _idle_peers.is_empty() or not _spares.is_empty() else 1.0


func _to_far(id: int) -> void:
	var peer := _nodes[id] as Remote
	var fake := _crowd.add(peer.global_position, peer.rotation.y, float(peer.hero.get("_move")) > 0.3)
	# 一招打到一半的接着打完。
	if peer.rig != null and peer.rig.w_up_target > 0.5 and peer.rig.time() < 0.5:
		_crowd.play(fake, peer.rotation.y, peer.rig.last_name, peer.rig.time())
	_far[id] = fake
	_nodes[id] = fake
	if id >= Sync.PLAYERS:
		_move_name(peer, fake)
	if _idle_peers.size() < 8 and peer.room_park():
		_idle_peers.append(peer)
		_idle_time = 0.0
	else:
		peer.queue_free()


# 完整模型备好了才收掉假人，从他画面上的位置、朝向和那一招接着走。
func _from_far(id: int, peer: Remote) -> void:
	var fake: CrowdFar.Far = _far[id]
	peer.global_position = _crowd.shown(fake)
	peer.rotation.y = fake.yaw + fake.turn
	peer.visible = fake.visible
	var since := _crowd.swinging(fake)
	if since >= 0.0 and peer.rig != null:
		peer.rig.w_up_target = 1.0
		peer.rig.w_leg_target = 1.0
		peer.rig.play(fake.seq)
		peer.rig.update(since)
	if id >= Sync.PLAYERS:
		_move_name(fake, peer)
	_crowd.drop(fake)
	_far.erase(id)


# 助战的名牌挂在身上，换模型时一起搬过去。留在旧木偶上他就没法回收。
static func _move_name(from: Node3D, to: Node3D) -> void:
	for one in from.get_children():
		if one is Label3D:
			from.remove_child(one)
			to.add_child(one)


# 站住了就记下，动起来就划掉。spot = 名牌现在的位置：只记和服务端位置分毫不差的（没折到另一侧近像），后面才能只比服务端位置。
func _settle(id: int, spot: Vector3, targets: Dictionary, born: PackedInt64Array) -> void:
	if _at_rest and not _pf182_base and id >= Sync.PLAYERS and id < Sync.ACTORS and targets.get(id) == spot and born[id] > 0:
		_still[id] = born[id]
		_still_at[id] = spot
	elif not _still.is_empty():
		_still.erase(id)


func _follow(puppet: Node3D, to: Vector3, id: int, origin: Vector3, period: float, blend: float, dt: float) -> void:
	_at_rest = false
	var here := puppet.global_position
	var pos := Motion.nearest(here, origin, period)
	var shift := to - pos
	# 站着不动、已经跟到位的怪和车，没有要更新的
	if shift.length_squared() < 0.0000001 and pos == here and not puppet is Remote:
		_at_rest = true
		return
	var snap := shift.length_squared() > 900.0
	var far := to.distance_squared_to(origin) > 3600.0
	if far and not snap and pos == here and ((_schedule + id) & 1) != 0:
		return
	var rate := blend * (2.0 - blend) if far else blend
	if shift.length_squared() > 0.000001 or pos != here:
		puppet.global_position = to if snap else pos + shift * rate
	if shift.x * shift.x + shift.z * shift.z > 0.0001:
		puppet.rotation.y = lerp_angle(puppet.rotation.y, atan2(-shift.x, -shift.z), rate)
	if puppet is Remote:
		puppet.room_stride(dt * 2.0 if far else dt, 0.0 if snap else shift.length() * rate)
		puppet.room_veil(_veils.has(id), to.distance_to(origin), dt * 2.0 if far else dt)


# 在主场景完成目标位置更新后最多建一个模型。替换、删除或断流会取消旧任务。
func _process(delta: float) -> void:
	# 空池清理由表现帧推进，不占同步消息回调。
	_trim(delta)
	if visible:
		_spell_step()
	if _pending.is_empty() or not visible:
		return
	var id: int = _pending.keys()[0]
	var task: Array = _pending[id]
	_pending.erase(id)
	var puppet := _make(task[0])
	if puppet.get_parent() == null:
		add_child(puppet)
	if task[0].get("kind") == "aid" and not _far.has(id):
		_name_aid(puppet, _labels.get(id, "助战"))
	puppet.global_position = task[1]
	if _far.has(id):
		_from_far(id, puppet as Remote)
	if _hold.has(id):
		puppet.set("room_focus_until", _hold[id])
	# 回收对象上一次的插值端点可能在地图另一端，新身份从首个权威位置开始。
	puppet.reset_physics_interpolation()
	_nodes[id] = puppet
	# 新来的要排进下一次核对
	_dirty = true

# 名牌随木偶一起释放，不占选敌用的标签。
func _name_aid(puppet: Node3D, text: String) -> void:
	var badge := Label3D.new()
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.font = _font
	badge.modulate = Color("9be8c4")
	badge.position = Vector3.UP * 2.0
	puppet.add_child(badge)
	# 助战的名字是别的玩家起的。进树时会换成距离场字体，换回来再写字
	VK.name_font(badge, true)
	badge.text = text
