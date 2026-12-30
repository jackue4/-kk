extends SceneTree
## 对照房间的全量修订包，在正式手机档实桥上核对缺口、脚底、车辆、换轮和复原。

const View := preload("res://scripts/net_v2/sf_terrain_view.gd")
var _view: View
var _version := ""
var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_bad += 1
		printerr("PF42 SF FAIL ", reason)


func _push(rid: int, tick: int, rev: int, armed: bool, rows: Array, dead := [], hidden := [], version := "") -> void:
	_view.receive({"recoveryId": rid, "tick": tick, "sf": {
		"revision": rev, "armed": armed, "changes": rows, "dead": dead, "hidden": hidden, "round": 1,
		"timeline": {"tick": tick, "mapVersion": _version if version == "" else version, "phase": "OPEN" if armed else "COOL"}}})


const Gate := preload("res://scripts/net_v2/sfgate_view.gd")
const Damage := preload("res://scripts/net_v2/sf_damage.gd")
const Perf := preload("res://scripts/perf_kit/pk_level.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const World := preload("res://scripts/destruct_kit/dk_world.gd")


func _damage_packet(rid: int, tick: int, generation: int, with_hit: bool) -> Dictionary:
	# 合成宽域战损仅用于检查接入时序。真实落点与切面由 sf_damage_check 及房间联验负责。
	var raw := PackedByteArray()
	if with_hit:
		raw.resize(22)
		raw[0] = 1 | 64
		raw.encode_u32(1, 1)
		raw.encode_s32(5, 200 * 50)
		raw.encode_s16(9, 50 * 50)
		raw.encode_s32(11, 2456 * 50)
		raw.encode_u16(15, 400)
		raw.encode_u16(17, 1500)
		raw.encode_s8(20, -127)
	return {"recoveryId": rid, "roomSeed": 9, "tick": tick, "base": tick, "previous": 0,
			"generation": generation, "lastSeq": int(with_hit), "count": 1, "part": 0, "full": true,
			"mapVersion": _version, "geometryVersion": Damage.Versions.SFGATE_GEOMETRY,
			"data": Marshalls.raw_to_base64(raw) if with_hit else ""}


func _cycle(content: Node, index: int) -> void:
	# 用真实激活和分帧建场入口，不替测试对象手动挂 Perf。断线发生在桥网格出现以前。
	var gate := Gate.new()
	root.add_child(gate)
	gate.source = load("res://scripts/sfgate/sf_level.gd")
	var prepared := preload("res://scripts/content/level_pack.gd").prepare(content, "map_sfgate")
	gate.data = Damage.ground_layer(prepared)
	var avatar := CharacterBody3D.new()
	root.add_child(avatar)
	avatar.set_script(load("res://scripts/player.gd"))
	var camera := Node3D.new()
	root.add_child(camera)
	camera.set_script(load("res://scripts/camera_rig.gd"))
	camera.add_child(camera.get("cam"))
	var posts := RenderingServer.frame_post_draw.get_connections().size()
	var off := OS.get_cmdline_user_args().has("--pk-off")
	_check(not gate.has_node("PkLevel") and gate._scene == null, "候选提前接管")
	gate.activate_view(avatar, camera)
	gate.activate_view(avatar, camera)
	gate.set_navigation(false)
	gate.room_raid_reset(7, null)
	var pk := gate.get_node_or_null("PkLevel") as Perf
	var scene := gate._scene
	_view = gate._terrain as View
	_check((pk == null) == off and scene.get("dk") == null and not scene.has_node("PkLevel"), "房间稳帧入口重复或提前装池")
	if pk != null:
		_check(pk.opts.dk == null and pk.opts.sun == gate.sun and pk.opts.env == gate.env and HeroFx.gate == pk._gate
				and RenderingServer.frame_post_draw.is_connected(pk._post), "稳帧未挂本关")
		pk._go(1, "延迟楼池前收档")
	var damage := Damage.new()
	gate.add_child(damage)
	_check(damage.reset(7, 1), "本轮战损未就绪")
	var empty := _damage_packet(7, 1, 0, false)
	_check(damage.receive(empty, 7) and scene.get("dk") == null, "空基线创建楼池")
	if index == 1:
		_push(7, 2, 1, true, [])
	var live := _damage_packet(7, 2, 0, true)
	_check(not damage.receive(live, 6) and scene.get("dk") == null, "旧轮先建楼池")
	_check(damage.receive(live, 7), "首个宽域战损")
	var pool := scene.get("dk") as World
	if pool != null:
		_check(pool.room_authority and pool.room_tick == 2 and not damage.receive(live, 7), "楼池权限、时钟或重放")
		if pk != null:
			_check(pk.opts.dk == pool and pool.process_priority == 50 and pool.soft_us == 8000
					and is_equal_approx(pool.load_k, 0.65), "迟建楼池未继承当前档")
		else:
			_check(pool.soft_us == 0, "关闭稳帧却接管楼池")
	else:
		_check(false, "首击无楼池")
	_push(7, 3, 2, true, [{"id": 61, "state": "gone"}])
	var deck := _view._deck
	var box := int(deck.cells[61].boxes[0])
	var count := int(gate.data.call("box_count"))
	_check(deck.armed and gate.data.get("bhx")[box] < 0, "早开未移走承重")
	gate._on_build_packet("state", {"state": "reconnecting"}, PackedFloat32Array())
	gate.room_raid_reset(8, null)
	_check(damage.reset(8, 4) and not damage.receive(live, 8), "新恢复轮接受旧战损")
	_check(damage.receive(_damage_packet(8, 4, 0, true), 8) and scene.get("dk") == pool, "同代重复装池")
	_push(7, 99, 3, false, [])
	_push(8, 4, 2, true, [{"id": 61, "state": "gone"}])
	_check(_view._deck == deck and deck.armed and gate.data.call("box_count") == count
			and gate.get_node_or_null("PkLevel") == pk and gate.data.get("bhx")[box] < 0, "重连重搭实桥或复活断口")
	if index == 0:
		# 只跑一轮完整建场，另两轮模拟断线恢复中退出，检查迟到材质不会重装盒子。
		for step in 4000:
			if gate.view_ready() or gate.view_failed():
				break
			gate._process(1.0 / 60.0)
		_check(gate.view_ready() and not deck._swap.is_empty() and gate.data.call("box_count") == count, "迟到桥面重建碰撞")
		for item: Array in deck._swap:
			_check(item[0].material_override == item[2], "迟到材质未接入断口")
	_push(8, 5, 3, false, [])
	_check(not deck.armed and scene.get("dk") == pool and damage._seq == 1, "修桥误清楼况")
	_check(damage.receive(_damage_packet(8, 6, 1, false), 8), "整图换代")
	var next := scene.get("dk") as World
	_check(is_instance_valid(next) and next != pool and next.room_authority and next.room_tick == 6, "换代未接管新池")
	if pk != null and is_instance_valid(pool):
		_check(pk.opts.dk == next and next.soft_us == 8000 and pool.soft_us == 0 and is_equal_approx(pool.load_k, 1.0),
				"旧池仍持有稳帧预算")
	gate.free()
	_check(not is_instance_valid(pk) and not is_instance_valid(deck) and not is_instance_valid(next)
			and not HeroFx.gate.is_valid() and RenderingServer.frame_post_draw.get_connections().size() == posts, "退场残留回调")
	camera.free()
	avatar.free()
	print("SV33 cycle=", index + 1, " off=", off, " errors=", _bad)


func _run() -> void:
	var content := root.get_node("Content")
	content.call("ensure", "map_sfgate")
	if not await content.call("wait_ready", "map_sfgate"):
		quit(1)
		return
	_version = str(content.call("get_desc", "map_sfgate").map_version)
	# 复用正式进图的只读建桥顺序，避免离线关卡先挂上本地破坏逻辑。
	var scene := Node3D.new()
	root.add_child(scene)
	scene.set_script(load("res://scripts/sfgate/sf_level.gd"))
	scene.set_process(false)
	scene.set_physics_process(false)
	var data := preload("res://scripts/content/level_pack.gd").prepare(content, "map_sfgate")
	scene.set("data", data)
	var bridge := preload("res://scripts/sfgate/sf_bridge.gd").new()
	scene.add_child(bridge)
	scene.set("bridge", bridge)
	bridge.mobile = true
	bridge.build(data)
	# 模拟包的测量必须在独立副本里完成，不能给后续同图实战留下换盒或材质。
	if OS.get_cmdline_user_args().has("--mr-early-bridge"):
		var widths: PackedFloat32Array = data.get("bhx").duplicate()
		var result: Dictionary = await preload("res://_tasks/sim_test/pf157_room.gd").run(scene, self)
		print("SV33 PROBE ", JSON.stringify(result))
		_check(result.valid and data.get("bhx") == widths, "隔离桥面探针")
	_view = View.new()
	scene.add_child(_view)
	_view.setup(scene, _version)
	_view.reset(7)
	_push(7, 90, 1, true, [], [], [], "unknown")
	_check(_view._deck == null, "不同图包不能开桥")
	_push(7, 91, 1, true, [])
	var deck := _view._deck
	_check(deck.armed and not deck.is_processing(), "活动中进场应直接换桥且不跑本地倒计时")
	var cell_id := -1
	var box := -1
	for i in deck.cells.size():
		var cell: Dictionary = deck.cells[i]
		if not cell["void"] and not cell.boxes.is_empty():
			cell_id = i
			box = cell.boxes[0]
			break
	var width := float(data.get("bhx")[box])
	var parts: Array = bridge.wreck.get("brk")
	var prop := -1
	var hull := -1
	for i in parts.size():
		if not parts[i][1].is_empty():
			prop = i + 1
			hull = parts[i][1][0]
			break
	var original := float(data.get("bhx")[hull])
	_check(width > 0.0 and original > 0.0, "原桥和车辆应有承重盒")
	var gone := [{"id": cell_id, "state": "gone"}]
	_push(7, 95, 2, true, gone, [prop], [hull])
	_check(data.get("bhx")[box] < 0.0 and data.get("bhx")[hull] < 0.0, "断桥与车辆须同时失去碰撞")
	_check(_view._mask.get_pixel(prop & 255, prop >> 8).r == 1.0, "破损车辆仍显示")
	_view.reset(8)
	_push(7, 120, 4, false, [])
	_push(8, 100, 2, true, gone, [prop], [hull])
	_push(8, 99, 3, false, [])
	_check(deck.armed and data.get("bhx")[box] < 0.0, "旧轮或迟到包误复原")
	var m: Vector2 = deck.cells[cell_id].mid
	var row := {"id": cell_id, "state": "float", "since": 100, "end": 120, "s": deck.s0 + m.x,
			"u": m.y, "y": 99.0, "yaw": 0.2, "settled": false}
	_push(8, 104, 3, true, [row], [prop], [hull])
	# 故意让本地显示时间先走完，仍须等待落稳包才能创建平台。
	_view._process(2.0)
	_check(deck.cells[cell_id].fbox.is_empty(), "未落稳的浮台不应可站")
	row.settled = true
	_push(8, 120, 4, true, [row], [prop], [hull])
	_check(not deck.cells[cell_id].fbox.is_empty(), "落稳后缺脚底")
	_push(8, 124, 5, false, [])
	_check(not deck.armed and data.get("bhx")[hull] == original and deck.cells[cell_id].fbox.is_empty(), "战损或浮台复原错误")
	_check(_view._mask.get_pixel(prop & 255, prop >> 8).r == 0.0, "整件复原后仍被隐藏")
	# 再走一次按时收到的预警和坠落，覆盖中途加入时直接隐去旧块以外的路径。
	_push(8, 128, 6, true, [{"id": cell_id, "state": "crack", "fallTick": 135, "push": 2.0}])
	_view._process(1.0)
	_check(data.get("bhx")[box] == width, "预警提前拆桥")
	_push(8, 135, 7, true, [{"id": cell_id, "state": "fall", "push": 2.0}])
	_check(data.get("bhx")[box] < 0.0, "权威坠落后仍可站")
	_push(8, 136, 8, false, [])
	_check(scene.get("brk") == null and scene.get("dk") == null and scene.get("raid") == null, "意外挂入单机逻辑")
	scene.free()
	# 隔离脚本单跑时不叠加完整建场时间。普通自检固定三轮进退和两种首包顺序。
	if not OS.get_cmdline_user_args().has("--mr-early-bridge"):
		for i in 3:
			_cycle(content, i)
			await process_frame
	print("PF42 SF TERRAIN ", _version, " cell=", cell_id, " prop=", prop, " errors=", _bad)
	content.call("release", "map_sfgate")
	quit(0 if _bad == 0 else 1)
