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
	print("PF36B PASS")
	quit()
