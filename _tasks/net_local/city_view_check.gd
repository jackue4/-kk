extends SceneTree
## 只替换房间传输，走正式场景门、分片持有、地形与视图接管。各档独立运行，避免上一轮资源驻留掩盖漏依赖。

const Gate := preload("res://scripts/net_v2/scene_gate.gd")
const View := preload("res://scripts/net_v2/city_view.gd")
const Packs := preload("res://scripts/content/content.gd")
const CORE := "map_shibuya"
const Actors := preload("res://scripts/net_v2/room_actors.gd")
# 与服务端实包对照同一组 x、z、落脚高和楼号，含城界、海岸和三栋确实命中的楼。
const SAMPLES := [[0, 0, 0, 0], [960, 560, 15.42, 0], [-1075, 96, 30.565, 0], [1120, -1120, 1.78, 0], [-1700, 2010, 1.78, 0], [-45, 27, 35.5, 195], [-630, -291, 29, 394], [-41, -83, 33, 34]]
const GROUP := {"ce": "ext", "co": "coast_view", "mc": "machi_view", "cu": "up", "hr": "hero_view", "cl": "life"}
var gate := Gate.new()
var bad := 0
var checks := 0
var stage_only := true


class Wire extends RefCounted:
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := true
	var accepted := 0
	var version := ""

	func switch_scene(_target: String, v: String) -> bool:
		version = v
		return true

	func applied(rid: int) -> void:
		accepted = rid

	func baseline(rid: int, target: String) -> void:
		received.emit("baseline", {"recoveryId": rid, "scene": {"mapId": target, "mapVersion": version}}, PackedFloat32Array())


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		bad += 1
		printerr("SV21 FAIL ", why)


func _build(target: String, source: String) -> Node:
	if target == "lobby":
		return Node.new()
	_check(source == CORE, "组合票越权")
	var lv := View.new()
	lv.mobile = true
	if not gate.stage_view(lv, gate.preparation_generation()):
		lv.free()
		return null
	if stage_only:
		# 在已经借票并挂树的时候取消，不能只测还未执行的延迟调用。
		gate.cancel()
		return null
	return lv if await lv.prepare_view() else null


func _run() -> void:
	for key: String in ["ce", "co", "mc", "cu", "hr", "cl", "all", "off", "co,X", ""]:
		var probe := PackedStringArray(["--room-city-views=" + key.to_upper()])
		var list := Packs.room_city_packs(probe)
		_check(list.has(CORE) and list.has(CORE + "_ext") == (key in ["ce", "co", "mc", "cu", "cl", "all"])
				and list.has(CORE + "_hero") == (key in ["hr", "all"]) and list.has(CORE + "_life") == (key in ["cl", "all"]), "分片 " + key)
	_check(Packs.room_city_views(PackedStringArray(["--room-city-views=hr", "--room-city-views=all"])).is_empty(), "重复参数")
	var args := OS.get_cmdline_user_args()
	var views := Packs.room_city_views(args)
	var packs := Packs.room_city_packs(args)
	var content := root.get_node("Content") as Packs
	var wire := Wire.new()
	root.add_child(gate)
	gate.configure(wire, content, root, Node.new(), _build)
	wire.baseline(1, "lobby")
	gate.baseline_applied(1)
	await process_frame
	_check(gate.request("city"), "请求候选")
	while gate._phase == "preparing":
		await process_frame
	_check(gate.can_input() and content.refcount(CORE) == 0 and content.refcount(Packs.CITY_ROOM) == 0, "取消退票")
	stage_only = false
	_check(gate.request("city"), "重进")
	while gate._phase == "preparing":
		await process_frame
	_check(gate._phase == "submitted" and wire.version == content.get_desc(CORE).get("map_version"), "核心版本")
	if gate._phase != "submitted":
		gate.shutdown()
		quit(1)
		return
	for pid: String in [CORE, CORE + "_ext", CORE + "_hero", CORE + "_life"]:
		_check(content.is_ready(pid) == packs.has(pid), "持票 " + pid)
	wire.baseline(2, "city")
	var lv := gate.active_view() as View
	_check(lv != null and not lv.visible and lv._raid_glue == null and lv.player == null and lv.dk_city == null, "激活前抢占")
	for key: String in GROUP:
		_check(is_instance_valid(lv.get(GROUP[key])) == views.has(key), key)
	_check(lv.data.has_meta("hero_trim") and lv.data.period == 0 and lv.world.machi == lv.machi and lv._has_site_boxes(lv.world.up_sites), "有效地图")
	var repeated := await View.EffectiveCity.apply(lv.data, self)
	_check(repeated.is_empty(), "重复套补丁")
	var sample := []
	for p: Array in SAMPLES:
		var floor_y := lv.floor_at(p[0], p[1])
		var bid := lv.data.bid_at(p[0], p[1])
		_check(absf(floor_y - p[2]) < 0.001 and bid == p[3], "端服落脚或楼号 " + str(p))
		sample.append([floor_y, bid])
	# 双视图重叠退场。借用者不能清创建者缓存，创建者退出则不得留住首次遭遇的精英网格。
	for kind: String in ["field_crab", "field_tricera", "field_stego", "field_dilo", "field_trex", "field_yeti"]:
		var key: String = Actors.Data.mob_def(Actors.Data.ex_def(kind)).name
		var before: Variant = Actors.Mob._mesh_cache.get(key)
		var first := Actors.new()
		var next := Actors.new()
		lv.add_child(first)
		lv.add_child(next)
		first.add_child(first._make({"kind": kind, "size": 1.0}))
		next.add_child(next._make({"kind": kind, "size": 1.0}))
		next.free()
		_check(Actors.Mob._mesh_cache.has(key), "误清共享模型 " + kind)
		first.free()
		_check(is_same(before, Actors.Mob._mesh_cache.get(key)), "残留精英网格 " + kind)
	print("SV21 views=", views, " packs=", packs, " version=", wire.version, " sample=", sample)
	# 与实房一致，等准备完成才给镜头和玩家，重复接管不得重复造节点。
	var avatar := CharacterBody3D.new()
	root.add_child(avatar)
	avatar.set_script(load("res://scripts/player.gd"))
	var camera := Node3D.new()
	root.add_child(camera)
	camera.set_script(load("res://scripts/camera_rig.gd"))
	camera.add_child(camera.get("cam"))
	lv.activate_view(avatar, camera)
	lv.activate_view(avatar, camera)
	lv.set_navigation(false)
	# 实房先收基线，名册带来的正确时辰较晚。即使导航已停，遮幕画面也应随时辰同步切换散射。
	if not views.is_empty():
		var mood := lv.get_node("CityMood")
		var saved := float(mood.get("_pin"))
		for hour: float in [0.0, 12.0, 23.0]:
			mood.set("_pin", hour)
			mood.call("apply", "cycle")
			_check((lv.env.fog_sun_scatter > 0.0) == (hour == 12.0) and not lv.is_processing(), "晚到时钟在揭幕后才生效")
		mood.set("_pin", saved)
		mood.call("apply", "cycle")
	gate.baseline_applied(2)
	await process_frame
	if lv.coast_view != null:
		var model := lv._rail_model
		_check(not model.is_physics_processing() and not model.is_processing(), "重复载人")
		lv._rail_pose.sample_collision(88.5)
		lv._follow_room_train()
		for i in model.trains.size():
			var cars: Array = model.trains[i].cars
			for j in cars.size():
				_check((cars[j] as Node3D).transform == lv._rail_pose.trains[i].xf[j], "列车脱离实心盒")
	if lv.life != null:
		_check(is_instance_valid(lv.life.folk) and is_instance_valid(lv.life.cars), "生活缺失")
	lv._room_prepare_dk()
	var expected := 0 if lv.hero_view == null else (lv.hero_view.get("meshes") as Array).size()
	_check(lv.dk_city.extra_intact.size() == expected and (expected > 0) == views.has("hr"), "精品楼未挂破坏")
	wire.baseline(3, "city")
	gate.baseline_applied(3)
	await process_frame
	lv._room_prepare_dk()
	_check(gate.active_view() == lv and wire.accepted == 3 and lv.dk_city.extra_intact.size() == expected, "重连接管重复")
	_check(gate.request("lobby"), "回厅")
	while gate._phase == "preparing":
		await process_frame
	wire.baseline(4, "lobby")
	gate.baseline_applied(4)
	await process_frame
	_check(not is_instance_valid(lv) and gate.map_id == "lobby", "旧图悬挂")
	for pid: String in packs:
		_check(content.refcount(pid) == 0, "回厅漏票 " + pid)
	_check(content.refcount(Packs.CITY_ROOM) == 0, "组合票未归还")
	gate.shutdown()
	gate.free()
	camera.free()
	avatar.free()
	print("SV21 city checks=", checks, " errors=", bad)
	quit(1 if bad else 0)
