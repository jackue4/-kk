extends SceneTree
## PF-68：用独立内容票树验证界面字节汇总，不触碰自动加载单例或正式缓存。
const Packs := preload("res://scripts/content/content.gd")
const View := preload("res://scripts/content/loading_view.gd")
var _errors := 0
var _content := Packs.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error("PF68 " + message)
		_errors += 1


func _ticket(id: String, done: int, total: int) -> Packs.Ticket:
	var ticket := Packs.Ticket.new()
	ticket.id = id
	ticket.done_bytes = done
	ticket.total_bytes = total
	ticket.phase = Packs.Stage.DOWNLOAD
	_content._tasks[id] = ticket
	return ticket


func _run() -> void:
	root.add_child(_content)
	var cached := _ticket("mob_cached", 500, 500)
	_content._ready_ticket(cached)
	var ui := View.new()
	root.add_child(ui)
	ui.start("city", "涩谷", "map_shibuya", _content)
	var map := _ticket("map_shibuya", 0, 0)
	var shared := _ticket("common_shared", 60, 200)
	var a := _ticket("mob_a", 20, 50)
	var b := _ticket("mob_b", 0, 70)
	a.deps.append(shared)
	b.deps.append(shared)
	shared.refs = 2
	map.deps.append_array([cached, a, b])
	_content.progress.emit(shared.id, shared.phase, 60, 200)
	_check(ui.done_bytes == 80 and ui.total_bytes == 320, "重复计算热包或菱形依赖")
	_content.progress.emit("other", Packs.Stage.DOWNLOAD, 77, 90)
	_check(ui.done_bytes == 80, "其他请求污染")
	shared.done_bytes = 0
	_content.progress.emit(shared.id, shared.phase, 0, 200)
	_check(ui.done_bytes == 20, "重试没有退回真实进度")
	for ticket: Packs.Ticket in [shared, a, b]:
		ticket.done_bytes = ticket.total_bytes
		_content._ready_ticket(ticket)
	_check(not ui.ready_pack and ui.done_bytes == 320, "子票提前挂载")
	map.done_bytes = 50
	map.total_bytes = 100
	_content.progress.emit(map.id, map.phase, 50, 100)
	_check(ui.done_bytes == 370 and ui.total_bytes == 420, "根包和子包汇总不符")
	map.done_bytes = 100
	_content._ready_ticket(map)
	_check(ui.ready_pack and ui.done_bytes == 420 and ui.milestone == 1, "整图准备")
	ui.finish()
	_content.release(map.id)
	_check(_content._tasks.is_empty() and _content.progress.get_connections().is_empty(), "残留监听或票")
	_content.free()
	await process_frame
	print("PF68 PROGRESS errors=", _errors)
	quit(0 if _errors == 0 else 1)
