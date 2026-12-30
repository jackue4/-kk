extends SceneTree
## 不连服，用样例数据画联机的地上传承、身上份数、背包、收获提示、撤离结算页和阵亡页并截图，只看排版。
## godot --path . --script res://_tasks/net_local/raid_ui_shot.gd -- --shots=目录 [--phone]（手机排版，配 --resolution 1480x720）

# 背包开关会放开鼠标，这里没有主场景的镜头，垫一个。
class Look extends Node:
	var capture_mouse := false


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(name, 0.85)


func _run() -> void:
	var dir := "user://"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.trim_prefix("--shots=")
		elif a == "--phone":
			Input.emulate_touch_from_mouse = true      # 界面按有没有触屏决定排版
	var Result := load("res://scripts/net_v2/raid_result_view.gd") as GDScript
	var Inh := load("res://scripts/inherit/inherit_defs.gd") as GDScript
	var ids: Array = [Inh.call("released_ids", 0)[0], Inh.call("released_ids", 1)[0], Inh.call("released_ids", 2)[0]]
	var gear := {"kind": "gear", "slot": "glove", "set": "", "tier": 3}
	var base := {"kills": 23, "value": 5230, "stashed": 3, "identified": 1, "ring": 1, "sold": 2, "soldValue": 860, "paid": 750, "balance": 104500,
		"insight": 18230.0, "lv": 35, "xp": 1200.0, "items": [gear, {"kind": "herb", "region": 2}, {"kind": "tool", "use": "rune"}],
		"books": [], "mastery": [{"id": "hualong", "lv": 3, "xp": 10.0, "gained": 320.0, "endLv": 4, "endXp": 20.0}],
		"copies": [{"id": ids[0], "outcome": "new", "aw": 0}, {"id": ids[1], "outcome": "copy", "aw": 2}, {"id": ids[2], "outcome": "copy", "aw": 1}],
		"lostCopies": [ids[0], ids[2]], "shards": 34,
		"dropped": 4, "lostUnid": 2, "spells": 1, "kept": 1, "worn": 4}
	await _ground(dir, ids)
	var feed: Control = (load("res://scripts/net_v2/raid_feed.gd") as GDScript).new()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var th := Theme.new()
	th.default_font = feed.get_script().get_script_constant_map().get("VK", load("res://scripts/vivid/vk.gd")).body()
	feed.theme = th
	layer.add_child(feed)
	feed.call("receive", {"kills": 3, "items": base.items, "copies": [ids[1], ids[0], ids[1]], "shards": 7, "spells": 1, "mastery": 120.0, "insight": 860.0, "level": 36})
	await create_timer(1.0).timeout
	await _shot(dir + "/ui_feed.jpg")
	layer.queue_free()
	for kind: String in ["out", "dead"]:
		var page: CanvasLayer = Result.new()
		root.add_child(page)
		var s := base.duplicate(true)
		s.kind = kind
		page.call("present", s)
		await create_timer(6.5 if kind == "out" else 0.5).timeout
		await _shot(dir + "/ui_" + kind + ".jpg")
		page.queue_free()
	quit()


# 走联机画面真正的收包入口，不直接摆节点：地上三份传承、一件装备、一座付费阵，再捡起两份。
func _ground(dir: String, ids: Array) -> void:
	Vfx.font = (load("res://scripts/vivid/vk.gd") as GDScript).call("body")      # 平时由主场景设好
	if not InputMap.has_action("bag"):
		InputMap.add_action("bag")
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.72, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.85, 0.95)
	world.add_child(env)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.42, 0.45, 0.5)
	plane.material = paint
	floor_mesh.mesh = plane
	world.add_child(floor_mesh)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 3.2, 9.0), Vector3(0, 1.2, 0))
	cam.make_current()
	var view: Node3D = (load("res://scripts/net_v2/raid_view.gd") as GDScript).new()
	var avatar := Node3D.new()
	world.add_child(avatar)
	avatar.position = Vector3(0, 0, 20)
	view.set("avatar", avatar)
	view.set("rid", 1)
	world.add_child(view)
	var adds: Array = []
	for i in ids.size():
		adds.append({"key": "drop:%d" % i, "x": -4.0 + 4.0 * i, "y": 0.0, "z": 0.0,
				"data": {"id": i, "position": [-4.0 + 4.0 * i, 0, 0], "items": [], "chest": false, "readyAt": 0, "extras": [{"kind": "copy", "id": ids[i], "from": "found"}]}})
	adds.append({"key": "drop:9", "x": 6.5, "y": 0.0, "z": 1.0, "data": {"id": 9, "position": [6.5, 0, 1], "items": [{}], "chest": false, "readyAt": 0}})
	var pack := {"rev": 1, "bag": [], "gear": [], "ring": [], "ringCap": 4}
	view.call("receive", "game:raid", {"recoveryId": 1, "tick": 1, "add": adds, "update": [], "remove": [], "pack": pack})
	var state := {"recoveryId": 1, "tick": 2, "hp": 900.0, "mp": 80, "poor": true,
			"gates": [{"id": "g1", "active": true, "kind": "paid", "position": [-7.0, 0.0, -4.0]}]}
	view.call("receive", "game:raid-state", state)
	await create_timer(1.2).timeout
	await _shot(dir + "/ui_ground.jpg")
	state = {"recoveryId": 1, "tick": 3, "hp": 900.0, "mp": 80,
			"feed": {"items": [], "copies": [ids[1], ids[0], ids[1]], "shards": 4, "mastery": 0, "spells": 0, "kills": 1, "insight": 0.0, "level": 21}}
	view.call("receive", "game:raid-state", state)
	view.call("receive", "game:raid", {"recoveryId": 1, "tick": 4, "add": [], "update": [], "remove": ["drop:0", "drop:1"],
			"pack": pack.merged({"rev": 2, "copies": [ids[1], ids[0], ids[1]], "shards": 4}, true)})
	await create_timer(0.8).timeout
	await _shot(dir + "/ui_picked.jpg")
	var bag: CanvasLayer = view.call("_pack_ui")
	var look := Look.new()
	world.add_child(look)
	bag.get("mgr").set("cam", look)
	bag.call("toggle_bag")
	await create_timer(0.8).timeout
	await _shot(dir + "/ui_bag.jpg")
	bag.call("toggle_bag")
	view.call("receive", "game:raid-state", {"recoveryId": 1, "tick": 5, "hp": 0.0, "mp": 0, "result": "dead"})
	print("SHOT 倒下后身上传承 ", (bag.get("_held") as Array).size(), "（应 0） 地上 ", (view.get("_tags") as Dictionary).keys())
	world.queue_free()
	await process_frame
