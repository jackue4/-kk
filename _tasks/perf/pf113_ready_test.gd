extends SceneTree
## PF-113 等待使用实际主脚本，门和视图用空节点替身，避免把下载与网络时延当作分帧行为。

class Host extends "res://scripts/main.gd":
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_DISABLED

	func _exit_tree() -> void:
		pass

class Candidate extends Node3D:
	var complete := false
	var failed := false
	var polls := 0

	func view_ready() -> bool:
		polls += 1
		return complete

	func view_failed() -> bool:
		return failed

var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, case_name: String) -> void:
	if not ok:
		errors += 1
		push_error("PF113 " + case_name)

func _run() -> void:
	var host := Host.new()
	root.add_child(host)
	var gate := Host.RoomGate.new()
	host.add_child(gate)
	host._room_gate = gate
	host._room_state = "ready"
	host._room_round = 1
	host._switching = true
	var view := Candidate.new()
	host.add_child(view)
	host.level = view
	host._level_id = "nyc"
	# 关闭预热和使用旧预热基线时，也必须等分帧提交完成。
	host._warm = false
	view.set_deferred("complete", true)
	await host._room_warm()
	_check(view.polls >= 2 and view.complete, "关闭预热时未等待")
	host._warm = true
	host._pf134_base = true
	view.complete = false
	view.polls = 0
	view.set_deferred("complete", true)
	await host._room_warm()
	_check(view.polls >= 2 and view.complete, "基线未等待")
	view.failed = true
	_check(not await host._room_wait_for_view(view, gate, 1), "错误不能视作完成")
	view.failed = false
	view.complete = false
	host.set_deferred("_room_round", 2)
	_check(not await host._room_wait_for_view(view, gate, 1), "跨轮次未退出")
	host.set_deferred("_room_state", "reconnecting")
	_check(not await host._room_wait_for_view(view, gate, 2), "断线未退出")
	host._room_state = "ready"
	host.set_deferred("_switching", false)
	_check(not await host._room_wait_for_view(view, gate, 2), "取消后未退出")
	host._switching = true
	var sync := Node3D.new()
	host.add_child(sync)
	host.set_deferred("level", sync)
	_check(not await host._room_wait_for_view(view, gate, 2), "换图时仍等旧视图")
	_check(await host._room_wait_for_view(sync, gate, 2), "同步场景被拦截")
	host.free()
	print("PF113 READY RESULT failures=", errors)
	quit(1 if errors else 0)
