extends "res://scripts/city/city_level.gd"
## SDK 城市用原涩谷的地图数据和渲染，只播放房间中已确认的楼况和角色结果，不能开启本机战斗导演。

var _activated := false
# 联机视图没有把关卡挂到本机 Destruct，撞楼预测必须在本帧城市挡墙前介入。
const RamPrediction := preload("res://scripts/net_v2/ram_prediction.gd")
var _ram := RamPrediction.new()
const EffectiveCity := preload("res://scripts/city/city_effective.gd")
const CityBaked := preload("res://scripts/city/city_baked.gd")
const CityArea := preload("res://scripts/city/city_area.gd")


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
# PF-182：分区网格的现成库，只在建分区那一段拿着。空 = 各分区照旧现拼。
var baked_mesh: RefCounted
# PF-182：手机进房黑幕盖严，分区建场一帧干满这么久再让（微秒）。0 = 各分区照自己的老节奏。
var build_slice_us := 0


func _prepare_room_grid() -> void:
	_grid_pending = true
	_room_grid = await CityDk.DkSrcCity.prepare_room(data, CityDk.HALF_M, self)
	_grid_pending = false


func prepare_view() -> bool:
	load_timings = CityData.LoadTimings.new()
	data = CityData.new()
	_show_load_stage("读取和校验地图")
	if not await data.load_all(load_timings, get_tree()) or not is_inside_tree():
		return false
	# DK 预备会缓存核心占地。必须等 CE、MC、HR 全部改完，再让破坏和可见楼共用同一份楼号。
	var t0 := Time.get_ticks_usec()
	# PF-182：补丁结果已离线算好就直接贴，逐字节相同；没有或过期照旧现算。
	var layers := await CityBaked.apply(data, get_tree())
	if layers.is_empty() and is_inside_tree() and not is_queued_for_deletion():
		layers = await EffectiveCity.apply(data, get_tree())
	load_timings.mark("城市补丁（含让帧）", t0)
	if mobile and CityBaked.on() and is_inside_tree() and not is_queued_for_deletion():
		build_slice_us = 40_000
		t0 = Time.get_ticks_usec()
		# 名单按默认那几个分区记的，只开一部分时让它们照旧自己读，不多占显存。
		if RoomPacks.room_city_views(OS.get_cmdline_user_args()) == PackedStringArray(RoomPacks.ROOM_BUILT):
			await CityBaked.fetch_art(data, get_tree(), build_slice_us)
		load_timings.mark("贴图（含让帧）", t0)
	if layers.is_empty() or not is_inside_tree() or is_queued_for_deletion():
		return false
	coast = layers["coast"]
	# 先挂同源碰撞，按房间时间更新列车和观景台；未开放的列车模型不会影响落脚高度。
	if coast.half != 2048.0 or coast.limit != 2010.0 or coast.city != 960.0:
		return false
	var rail := RoomTrain.new()
	add_child(rail)
	if not rail.setup_collision(coast):
		return false
	machi = layers["machi"]
	# 大小跟着 DK 的管辖半径，改过半径而没重烘就现裁。
	if layers.has("grid") and (layers["grid"] as PackedByteArray).size() == 8 * CityDk.HALF_M * CityDk.HALF_M:
		_room_grid = layers["grid"]
	else:
		_prepare_room_grid()
	_show_load_stage("搭建楼体、道路和街景")
	world = CityWorld.new()
	world.name = "CityGeometry"
	world.mobile = mobile
	# 地形已清掉樱丘旧楼和首都高，对应实体盒必须与世界一起生效。
	world.machi = machi
	# 不依赖城市场景的建模和刷点触发挂接。保留原数据对象，后续场地按需加载时共用其文件句柄。
	var sites := McData.new()
	if not sites.open(data.package_dir + "cu_sites.bin") or not _has_site_boxes(sites) or not _has_site_boxes(machi):
		world.free()
		return false
	world.up_sites = sites
	add_child(world)
	var prepared := await world.setup(data, load_timings, true)
	if data.period != 0.0:
		return false
	# 切图或断线可能取消原视图，废弃的栅格不能被下次进城复用。
	t0 = Time.get_ticks_usec()
	while prepared and _grid_pending and is_inside_tree() and not is_queued_for_deletion():
		await get_tree().process_frame
	load_timings.mark("等破坏裁剪图", t0)
	_load_ready = prepared and is_inside_tree() and not is_queued_for_deletion() and not _room_grid.is_empty()
	# 保持原落脚高度和有效障碍，表现组件只读取已校验的核心对象。
	var views := RoomPacks.room_city_views(OS.get_cmdline_user_args())
	if _load_ready and not views.is_empty():
		baked_mesh = CityBaked.meshes(data, mobile)
		_load_ready = await _prepare_room_views(views, rail) and world.up_sites == sites and world.machi == machi
		baked_mesh = null
	# PF-182：街区和海岸的表面换成只带自己那几段的着色器，桌面不变。
	if _load_ready:
		t0 = Time.get_ticks_usec()
		CityArea.split(self)
		load_timings.mark("街区着色器按地块", t0)
	# PF-182：默认房间不挂城市生活，没人启用停车筛选，全城的车每帧都画还投影。挂了城市生活的已经启用过，这里不重复。
	# 只动画面用的表，车位、击飞和复原仍走原记录。桌面档维持原画法。
	if _load_ready and mobile and not PerfFlags.baseline("PF-182", OS.get_cmdline_user_args()):
		world.props.setup_visible_cars(true)
	if _load_ready and mobile and not views.is_empty() and not OS.get_cmdline_user_args().has("--bs-attach=old"):
		t0 = Time.get_ticks_usec()
		_load_ready = await _attach_ahead()
		load_timings.mark("接入·先备（含让帧）", t0)
	return _load_ready


# 房间基线一到，activate_view 要在一帧里接好天空、氛围和路灯，手机上停过 1.1 秒。能先算的在这里分帧备好。
var _ahead_art: Array[Resource] = []


func _attach_ahead() -> bool:
	var content := get_node_or_null("/root/Content")
	for rel: String in ["textures/hb_air.png", "textures/hb_ridge.png"]:
		if content != null and content.call("is_ready", CityArt.PACK):
			_ahead_art.append(CityArt.fetch(content, rel, "Texture2D"))
		await get_tree().process_frame
		if not _room_live():
			return false
	CityLite.sky(load("res://shaders/city/city_sky.gdshader") as Shader)
	await get_tree().process_frame
	if not _room_live():
		return false
	lamps_made = (load("res://scripts/city/city_lamps.gd") as GDScript).new()
	await lamps_made.call("ahead", self, get_tree())
	return _room_live()


var lamps_made: Node      # 先算好的路灯光，city_mood 接入时挂上


# 房间表现只读 EffectiveCity 和已建的世界对象，不能调用会挂本地战斗、掉落和导航的单机关卡入口。
const RoomPacks := preload("res://scripts/content/content.gd")
const RoomTrain := preload("res://scripts/city_coast/co_train.gd")
const CityArt := preload("res://scripts/city_harbor/palette.gd")
var _rail_pose: RoomTrain
var _rail_model: RoomTrain


func _room_live() -> bool:
	return is_inside_tree() and not is_queued_for_deletion()


# 放宽了每帧时长以后，上一个分区的尾巴不能和下一个分区的开头挤在同一帧。
func _view_gap() -> void:
	if build_slice_us > 0 and is_inside_tree():
		await get_tree().process_frame


func _prepare_room_views(views: PackedStringArray, rail: RoomTrain) -> bool:
	var t0 := Time.get_ticks_usec()
	# 精品楼先挂到 world，街景遮挡扫描才能看到它。此时还没有 DK，等第一次权威操作再登记。
	if "hr" in views:
		var ahead: Array = []
		if build_slice_us > 0:
			# 精简着色器现拼现解析，一份二十多毫秒。先各占一帧拼好（要编号那一下才真正解析），建楼时取的是缓存。
			for sh: Shader in [preload("res://shaders/city_hero/hr_bldg.gdshader"), preload("res://shaders/city_hero/hr_bldg_dk.gdshader")]:
				ahead.append(CityLite.pick(sh))
				(ahead[-1] as Shader).get_rid()
				await _view_gap()
				if not _room_live():
					return false
		hero_view = (load(HR_BUILD) as GDScript).new()
		if not await hero_view.call("setup", self, true) or not _room_live():
			if is_instance_valid(hero_view) and hero_view.get_parent() == null:
				hero_view.free()
			hero_view = null
			return false
		load_timings.mark("精品楼", t0)
		await _view_gap()
		if not _room_live():
			return false
		t0 = Time.get_ticks_usec()
	if "ce" in views:
		ext = (load(CE_BUILD) as GDScript).new()
		add_child(ext)
		await ext.call("setup", self, true)
		if not _room_live():
			return false
		load_timings.mark("外圈片区", t0)
		await _view_gap()
		if not _room_live():
			return false
		t0 = Time.get_ticks_usec()
	if "co" in views:
		coast_view = _room_coast()
		add_child(coast_view)
		await coast_view.call("setup", self, true)
		if not _room_live():
			return false
		# 候选图仍禁调度，必须在它激活前关掉单机载人与实心盒写入，车模只跟随既有碰撞车。
		_rail_pose = rail
		_rail_model = coast_view.get("train") as RoomTrain
		if _rail_model == null or _rail_model.trains.size() != rail.trains.size():
			return false
		_rail_model.set_physics_process(false)
		_rail_model.set_process(false)
		_follow_room_train()
		load_timings.mark("海岸", t0)
		await _view_gap()
		if not _room_live():
			return false
		t0 = Time.get_ticks_usec()
	if "cl" in views and not await _prepare_room_life():
		return false
	if "cl" in views:
		load_timings.mark("行人车流", t0)
		t0 = Time.get_ticks_usec()
	if "mc" in views:
		machi_view = (load(MC_BUILD) as GDScript).new()
		add_child(machi_view)
		await machi_view.call("setup", self, true)
		if not _room_live():
			return false
		load_timings.mark("新街区", t0)
		t0 = Time.get_ticks_usec()
	if "cu" in views:
		up = CuSkin.new()
		add_child(up)
		up.call("setup", self)
		if (up.get("skin") as Dictionary).is_empty():
			return false
		load_timings.mark("新场地", t0)
	return _room_live()


func _room_coast() -> Node3D:
	var view: Node3D = (load(CO_BUILD) as GDScript).new()
	# 没开 CE 时海岸或生活工具会自行借一张表面贴图票，提前接退树信号以覆盖中途取消。
	if ext == null:
		view.tree_exiting.connect(func() -> void:
			if view.kit != null:
				view.kit.call("drop_tex")
		, CONNECT_ONE_SHOT)
	return view


func _prepare_room_life() -> bool:
	# CL 的网格和地表工具来自海岸。独开时只借工具，不调海岸 setup，不创建列车、碰撞与海景。
	var helper: Node3D
	if coast_view == null:
		helper = _room_coast()
		helper.name = "LifeSurfaces"
		helper.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(helper)
		helper.kit = ext.get("kit") if ext != null else null
		if helper.kit == null:
			helper.kit = (load("res://scripts/city_ext/ce_kit.gd") as GDScript).new(mobile, ground)
			helper.kit.set("st", get_tree())
			await helper.kit.call("load_tex")
			if not _room_live():
				return false
		coast_view = helper
	life = (load(CITY_LIFE) as GDScript).new()
	add_child(life)
	await life.setup(self, true)
	if helper != null:
		coast_view = null
	return _room_live() and life.props != null and not life.front.is_empty()


func _follow_room_train() -> void:
	# 碰撞车按房间绝对时间先采样。逐节共用同帧位姿，重连和跳时钟都不另推一套轨迹。
	for i in _rail_pose.trains.size():
		var pose: Dictionary = _rail_pose.trains[i]
		var draw: Dictionary = _rail_model.trains[i]
		draw.stop = pose.stop
		draw.xf = pose.xf
		for j in draw.cars.size():
			(draw.cars[j] as Node3D).transform = pose.xf[j]
		if _rail_model._mat_rail != null:
			_rail_model._mat_rail.set_shader_parameter("t%d" % i, (draw.cars[2] as Node3D).position)


# McData 也服务纯外观包，open 成功并不保证有实心盒。联机缺索引时不得保留无碰撞的视图。
static func _has_site_boxes(site: McData) -> bool:
	return site != null and not site._s.is_empty() and site._s.size() % 9 == 0 \
			and site._cs.size() == site.cw * site.ch + 1 and site._cs[0] == 0 and site._cs[-1] == site._ci.size()


func activate_view(avatar: Player, camera: CameraRig) -> void:
	if _activated or not _load_ready:
		return
	_activated = true
	player = avatar
	cam = camera
	world.target = player
	var t0 := Time.get_ticks_usec()
	_load_sky()
	t0 = load_timings.mark("接入·天空", t0)
	# 只有房间基线已确认才接环境和日照，防止加载失败或切图取消时污染大厅。
	if not RoomPacks.room_city_views(OS.get_cmdline_user_args()).is_empty():
		_mood = (load("res://scripts/city/city_mood.gd") as GDScript).new()
		_mood.name = "CityMood"
		add_child(_mood)
		_mood.call("setup", self, true)
		if coast_view != null:
			_mood.call("coast_ready", coast_view)
			_sun_bias()
		_mood.call("lamps_ready")
		t0 = load_timings.mark("接入·氛围", t0)
		# 黑幕里尚未开放导航，常规环境刷新也被停住。预热前主动套用最终散射变体，避免揭幕后才切换整批着色器。
		_cel_tune_values.clear()
		_cel_env()
		CityLite.air(env)
		t0 = load_timings.mark("接入·环境光", t0)
	_build_ui()
	t0 = load_timings.mark("接入·界面", t0)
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
	# 同包基线要连镜头步长一起回退。离开涩谷就还原，避免把这张图的采样间隔带到大厅和其他地图。
	var baseline := OS.get_cmdline_user_args().has("--pf134-baseline")
	if mobile and not baseline and not PerfFlags.baseline("PF-98"):
		var previous_step := cam.occl_step
		cam.occl_step = 0.5
		tree_exiting.connect(func() -> void:
			if is_instance_valid(camera):
				camera.occl_step = previous_step
		, CONNECT_ONE_SHOT)
	cam.floor_fn = _cam_floor
	cam.occl_fn = _cam_occl
	player.bound = 1.0e9
	player.ground_ref = spawn_point().y
	# 本地物理只用于镜头和飞行入口，不运行搜打撤、Boss、破坏或调试攻击。
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	set_process(true)
	set_physics_process(true)
	# PF-134：单机路径在 _connect_play_area 末尾挂稳帧套件，联机视图不走那里。楼体破坏首击才建，建好后由 _room_prepare_dk 补给它。
	if not baseline:
		Perf.attach(self, {"sun": sun, "env": env, "dk": null, "period": period(), "tier": (2 if OS.has_feature("web") else 1) if mobile else 0, "steps": world.perf_steps()})
	load_timings.mark("接入·镜头和稳帧", t0)


# 揭幕前由 main 调一次：碎块和尘土的材质先画出来，免得第一次打碎东西时现编。
func warm_view() -> void:
	if mobile:
		CityArea.warm(self)
	if world != null and world.debris != null:
		world.debris.piece(spawn_point() + Vector3(0, -30, 0), Vector3.ZERO, Vector3.ONE * 0.2, Color.GRAY)
		world.debris.dust(spawn_point() + Vector3(0, -30, 0), Vector3.ZERO, 0.2, 0.2)
	var main := get_tree().current_scene
	var ui := main.get("level_ui") as Node if main != null else null
	var veil := ui.get("_fade") as ColorRect if ui != null else null
	# 名牌在揭幕后才赋真名，借用现有黑幕分帧排字，不让揭幕等待，也不依赖破坏试画开关。
	if mobile and is_instance_valid(veil):
		var actors := main.get("_room_actors") as Node
		if is_instance_valid(actors):
			actors.call("warm_city_badges", self, main, veil)
	# 街景碎块和楼体破坏不是同一批程序。只在房间实图遮幕下试画，不提前接入 DK，也不改变权限或揭幕条件。
	# 移动网页首击会同步链接，沿用已验证的四帧样本，遮幕结束即停止，真实破坏世界仍等首击再建。
	var draw := PerfFlags.room_dk_draw(mobile and OS.has_feature("web"), OS.get_cmdline_user_args())
	if draw and world != null and not _room_grid.is_empty() and dk_city == null:
		var guard := func() -> bool:
			return (is_instance_valid(veil) and veil.color.a >= 0.999 and is_instance_valid(main)
					and main.get("level") == self and bool(main.get("_switching")) and main.get("_room_state") == "ready")
		CityDk.warm_room_draws(self, get_viewport().get_camera_3d(), guard, world, mobile)
		_dk_ahead(guard)


# PF-182：手机上楼体破坏接一次要几十毫秒，等第一发打中楼才接会顿一下。内存够的机器趁黑幕接好，低内存机仍等首击。
func _dk_ahead(covered: Callable) -> void:
	if not mobile or not OS.has_feature("web") or MemTier.low_mem or OS.get_cmdline_user_args().has("--bs-dk=late"):
		return
	# 试画样本占四帧，它看到已经接好就不画了，所以排在它后面
	for i in 6:
		await get_tree().process_frame
		if not _room_live():
			return
	if dk_city == null and bool(covered.call()):
		_room_prepare_dk()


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
	# 重连时 DK 自己重绑 extra_intact，不能按轮号往队列里重复追加精品楼。
	if is_instance_valid(hero_view):
		hero_view.call("_register_dk")
	_room_grid = PackedByteArray()
	_room_bind_dk()


func _room_bind_dk() -> void:
	# 首击建节点时稳帧可能已经降档。接续当前表现预算，不能等下一次切档才同步。
	dk = dk_city.dk
	# 首击和重连有可能在同一时辰内完成，楼体不能等下次变天才补贴图。
	if is_instance_valid(_mood) and _mood.is_inside_tree():
		_mood.call("room_dk_ready")
	var pk := get_node_or_null("PkLevel")
	if pk != null and is_instance_valid(dk):
		(pk.get("opts") as Dictionary)["dk"] = dk
		dk.load_k = float(pk.get("fx_k"))
		if int(pk.get("soft_us")) > 0:
			dk.soft_us = int(pk.get("soft_us"))
			dk.process_priority = 50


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
	# 碰撞车在优先级 -60 更新，沿用视图现成的物理步，无需再起计时器。
	if _rail_model != null:
		_follow_room_train()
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


# 撞墙的临时洞还没确认时不复用上一帧，整条线的查询也要看见这些洞。
func occl_rev(from: Vector3, to: Vector3) -> int:
	return super.occl_rev(from, to) if _ram.holes.is_empty() else -1


func occl_march(start: Vector3, soff: Vector3, n: int, margin: float, from: Vector3, own: float, own_solid: bool) -> int:
	if _ram.holes.is_empty():
		return super.occl_march(start, soff, n, margin, from, own, own_solid)
	dk_city.g.ram_local = true
	var i := super.occl_march(start, soff, n, margin, from, own, own_solid)
	dk_city.g.ram_local = false
	return i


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
	# 精品楼分帧建好后才挂树，切图取消可能先于挂接，离树对象要主动回收。
	if is_instance_valid(hero_view) and hero_view.get_parent() == null:
		hero_view.free()
		hero_view = null
	if is_instance_valid(lamps_made) and lamps_made.get_parent() == null:
		lamps_made.free()
	lamps_made = null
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
		# 全量更新可能换掉破坏节点。只在换实例时重绑，避免后续收放仍写向已退树的对象。
		if not is_instance_valid(dk) or dk != dk_city.dk:
			_room_bind_dk()
	world.room_geometry(batch)
	_room_generation = generation
	# 仅接收经过轮次、分片、版本、操作号和真实地图校验的整批爆点。
	_ram.received(self, batch)
	return true
