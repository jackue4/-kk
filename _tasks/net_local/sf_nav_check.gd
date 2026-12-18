extends SceneTree
## 重放 gap9 的同一水平坐标、桥下旧净空与桥上新基线，防止重连首帧又被压回桥下。

const View := preload("res://scripts/net_v2/sfgate_view.gd")
const Terrain := preload("res://scripts/net_v2/sf_terrain_view.gd")
const START := Vector3(-167.58488, 71.0, -1027.94402)
const OLD := Vector3(-167.58488, 66.79713, -1027.94402)
var _checks := 0
var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	_checks += 1
	if not ok:
		_bad += 1
		printerr("PF37 SF NAV FAIL ", reason)


func _run() -> void:
	var content := root.get_node("Content")
	content.call("ensure", "map_sfgate")
	if not await content.call("wait_ready", "map_sfgate"):
		quit(1)
		return
	var version := str(content.call("get_desc", "map_sfgate").map_version)
	# 先入树再绑定作者脚本，只复用真实桥盒与约束，不启动单机玩法或本地输入。
	var view := View.new()
	root.add_child(view)
	var scene := Node3D.new()
	view.add_child(scene)
	scene.set_script(load("res://scripts/sfgate/sf_level.gd"))
	var avatar := CharacterBody3D.new()
	root.add_child(avatar)
	avatar.set_script(load("res://scripts/player.gd"))
	var data := preload("res://scripts/content/level_pack.gd").prepare(content, "map_sfgate")
	var bridge := preload("res://scripts/sfgate/sf_bridge.gd").new()
	var support := StaticBody3D.new()
	scene.add_child(bridge)
	scene.add_child(support)
	scene.set("bridge", bridge)
	scene.set("data", data)
	scene.set("player", avatar)
	scene.set("_floor", support)
	bridge.mobile = true
	bridge.build(data)
	var terrain := Terrain.new()
	view.add_child(terrain)
	terrain.setup(scene, version)
	view.player = avatar
	view._scene = scene
	view._terrain = terrain
	view._room_active = true
	view.set_navigation(false)
	view.room_raid_reset(2, null)
	var sf := {"timeline": {"tick": 40, "mapVersion": version, "phase": "OPEN"},
			"revision": 9, "armed": true, "changes": [], "dead": [], "hidden": [], "round": 1}
	terrain.receive({"recoveryId": 2, "tick": 40, "sf": sf})
	avatar.global_position = OLD
	view.set_navigation(true)
	var deck_y := view.floor_at(START.x, START.z, START.y)
	_check(absf(deck_y - 70.997) < 0.01, "第 61 块不是预期的完整桥面")
	_check(absf(float(scene.call("y_cap", OLD)) - OLD.y) < 0.01, "旧起点未命中桥底")
	# 原始约束在同轮仍要拦住穿桥，不能通过放宽净空消除重连症状。
	avatar.global_position = START
	scene.call("_constrain", 1.0 / 60.0)
	_check(absf(avatar.global_position.y - OLD.y) < 0.01, "同轮穿桥没有被原算法拦截")
	view.set_navigation(false)
	scene.set("_last_phys", Vector2(OLD.x - 1.0, OLD.z))
	scene.set("_v_pre", Vector3.RIGHT * 99.0)
	view.room_raid_reset(3, null)
	avatar.global_position = START
	terrain.receive({"recoveryId": 3, "tick": 40, "sf": sf})
	view.set_navigation(false)
	_check(OLD.is_equal_approx(scene.get("_last")) and support.global_position.y < 1.0, "遮挡时抢先消费了基线")
	view.set_navigation(true)
	_check(scene.get("_last") == START, "仍沿用桥下净空")
	_check(scene.get("_last_phys") == Vector2(START.x, START.z), "物理步仍沿用上次水平起点")
	_check(scene.get("_v_pre") == avatar.velocity, "沿用旧轮瞬身速度")
	_check(support.global_position.is_equal_approx(Vector3(START.x, deck_y - 1.0, START.z)), "支撑盒未同步")
	_check(absf(float(avatar.get("ground_ref")) - deck_y) < 0.01, "飞行起算高度仍是旧值")
	scene.call("_physics_process", 1.0 / 60.0)
	scene.call("_constrain", 1.0 / 60.0)
	_check(absf(avatar.global_position.y - deck_y) < 0.01, "解挡首帧掉到桥下")
	# 普通开关、重复就绪不构成新轮。真断桥后再恢复也不能凭上轮缓存造出承重面。
	avatar.global_position += Vector3.RIGHT
	view.set_navigation(true)
	view.set_navigation(false)
	view.set_navigation(true)
	_check(scene.get("_last") == START, "导航开关重置了正常一步的起点")
	view.set_navigation(false)
	view.room_raid_reset(4, null)
	avatar.global_position = START
	sf["revision"] = 10
	sf["changes"] = [{"id": 61, "state": "gone"}]
	terrain.receive({"recoveryId": 4, "tick": 40, "sf": sf})
	view.set_navigation(true)
	_check(absf(support.global_position.y + 1.0) < 0.01, "新轮断桥仍使用旧桥脚底")
	_check(avatar.global_position == START, "地形接管不应擅自改写角色基线")
	print("PF37 SF NAV checks=", _checks, " errors=", _bad)
	view.free()
	avatar.free()
	content.call("release", "map_sfgate")
	quit(0 if _bad == 0 else 1)
