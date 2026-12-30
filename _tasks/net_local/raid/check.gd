extends SceneTree

# 用两个轮次确认旧包、撤回、重放与死亡都不能重复发送拾取。
class Link:
	extends RefCounted
	var picked := []
	func pick(rid: int, id: String) -> bool:
		picked.append([rid, id])
		return true


func _initialize() -> void:
	call_deferred("_check")


func _check() -> void:
	var view = load("res://scripts/net_v2/raid_view.gd").new()
	var link := Link.new()
	view.avatar = Node3D.new()
	root.add_child(view.avatar)
	view.rid = 2
	view.transport = link
	root.add_child(view)
	# 没有占背包的物品（传承份数、法诀）仍是走近自己收，旧包、撤回、重放那几条就用它查
	var drop := {"key": "drop:a", "x": 1, "y": 0, "z": 0, "data": {"id": "a", "chest": true}}
	var msg := {"recoveryId": 1, "tick": 5, "add": [drop], "remove": [], "update": [], "bag": []}
	view.receive("game:raid", msg)
	assert(view.entries.is_empty())
	msg.recoveryId = 2
	view.receive("game:raid", msg)
	var state := {"recoveryId": 2, "tick": 6, "hp": 80, "mp": 30}
	view.receive("game:raid-state", state)
	view.receive("game:raid-state", state)
	assert(link.picked == [[2, "a"]])
	state.merge({"tick": 30, "hp": 0, "result": "dead"}, true)
	view.receive("game:raid-state", state)
	# 没有撤回包时也必须立即清理上条生命，不能等下一局拾取才删。
	assert(link.picked.size() == 1 and view.entries.is_empty() and view.bag.is_empty())
	msg.merge({"tick": 31, "remove": ["drop:a"], "add": []}, true)
	view.receive("game:raid", msg)
	assert(view.entries.is_empty())
	state.merge({"tick": 32, "result": "out"}, true)
	assert(view.receive("game:raid-state", state))
	await _cards()
	print("PF36B PASS")
	quit()


# 2026-12-29 起占背包的掉落列成拾取卡：不点不发，点一下整叠发，匀着发，没结果的过一秒再露出来。
func _cards() -> void:
	var view = load("res://scripts/net_v2/raid_view.gd").new()
	var link := Link.new()
	view.avatar = Node3D.new()
	root.add_child(view.avatar)
	view.rid = 1
	view.transport = link
	root.add_child(view)
	var herb := {"kind": "herb", "region": 1, "depth": 0.3}
	var add := []
	for i in 11:
		add.append({"key": "drop:h%d" % i, "x": 0.1 * i, "y": 0, "z": 0, "data": {"id": "h%d" % i, "chest": false, "readyAt": 0, "items": [herb]}})
	add.append({"key": "drop:late", "x": 0, "y": 0, "z": 1, "data": {"id": "late", "chest": false, "readyAt": 2000, "items": [{"kind": "mat", "region": 2, "depth": 0}]}})
	add.append({"key": "drop:far", "x": 0, "y": 3.7, "z": 0, "data": {"id": "far", "chest": false, "readyAt": 0, "items": [{"kind": "mat", "region": 0, "depth": 0}]}})
	view.receive("game:raid", {"recoveryId": 1, "tick": 1, "add": add, "update": [], "remove": [], "pack": {"rev": 1, "bag": [], "gear": [], "ring": [], "ringCap": 1}})
	var state := {"recoveryId": 1, "tick": 2, "hp": 80, "mp": 30}
	view.receive("game:raid-state", state)
	var ui = view._bag_ui
	assert(link.picked.is_empty() and ui.mgr.loot.size() == 1 and ui.mgr.loot[0].n == 11 and ui._loot_wrap.visible)
	assert(view._tags["drop:h0"].text == "" and view._tags["drop:late"].text != "" and view._tags["drop:far"].text != "")      # 有卡的头顶不再飘字
	ui.mgr.pick_nearest()
	assert(link.picked.size() == 8)      # 房间一秒只收八个，剩下的跟着后面的状态发
	await process_frame
	await process_frame
	assert(ui.mgr.loot.is_empty())
	state.tick = 12
	view.receive("game:raid-state", state)
	assert(link.picked.size() == 11 and ui.mgr.loot.is_empty())
	# 八件捡到了，三件没有下文：过一秒三件的卡片回来，没有自己重发
	view.receive("game:raid", {"recoveryId": 1, "tick": 13, "add": [], "update": [], "remove": range(8).map(func(i: int) -> String: return "drop:h%d" % i)})
	state.tick = 33
	view.receive("game:raid-state", state)
	assert(link.picked.size() == 11 and ui.mgr.loot.size() == 1 and ui.mgr.loot[0].n == 3)
	state.tick = 41
	view.receive("game:raid-state", state)
	assert(ui.mgr.loot.size() == 2)      # 保护期过了才列；头顶够不着的一直不列
	view.avatar.position = Vector3(30, 0, 0)
	state.tick = 42
	view.receive("game:raid-state", state)
	assert(ui.mgr.loot.is_empty() and not ui._loot_wrap.visible and view._tags["drop:h9"].text == "战利品 ×1")      # 走开：卡片收起，字回来
	view.avatar.position = Vector3.ZERO
	state.tick = 43
	view.receive("game:raid-state", state)
	assert(ui.mgr.loot.size() == 2)
	# 满了：同样便宜的换不出来，不请求；更值钱的交给房间换
	var full := []
	full.resize(12)
	full.fill(int(ui.loot_item(herb).value) * 16 + 1)
	view.receive("game:raid", {"recoveryId": 1, "tick": 44, "add": [], "update": [], "remove": [], "pack": {"rev": 2, "bag": full, "gear": [], "ring": [], "ringCap": 1}})
	assert(ui.mgr.bag_used() == 12)
	ui.mgr.pick_nearest()
	assert(link.picked.size() == 11)
	assert(ui.mgr.fits(ui.loot_item({"kind": "herb", "region": 4, "depth": 1})))
	state.merge({"tick": 60, "hp": 0, "result": "dead"}, true)
	view.receive("game:raid-state", state)
	assert(ui.mgr.loot.is_empty() and not ui._loot_wrap.visible)
	view.queue_free()
