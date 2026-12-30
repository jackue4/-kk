extends SceneTree
## 缺图期间只替换下载计时和套接字，直接检查正式场景门如何作废旧回调、释放持票与确认本轮。
const Gate := preload("res://scripts/net_v2/scene_gate.gd")
const VERSION := "1234567890abcdef"
signal built

class Source extends "res://scripts/content/content.gd":
	var held := 0
	var valid := true

	func ensure(_pack: String) -> bool:
		held += 1
		valid = true
		return true

	func release(_pack: String) -> void:
		held -= 1

	func is_ready(_pack: String) -> bool:
		return valid and held > 0

	func stage(_pack: String) -> int:
		return Stage.READY

	func get_desc(_pack: String) -> Dictionary:
		return {"map_version": VERSION}


class Link extends RefCounted:
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := false
	var acks: Array[int] = []
	var resumes: Array[String] = []

	func applied(epoch: int) -> void:
		acks.append(epoch)

	func switch_scene(_id: String, _version: String) -> bool:
		return true

	func state(value: String) -> void:
		ready = value == "ready"
		received.emit("state", {"state": value}, PackedFloat32Array())

	func resync(v: String) -> bool:
		if not ready and offline:
			return false
		resumes.append(v)
		state("synchronizing")
		return true

	var offline := false

	func baseline(epoch: int, id: String) -> void:
		var scene := {"mapId": id, "mapVersion": "" if id == "lobby" else VERSION}
		received.emit("baseline", {"recoveryId": epoch, "scene": scene}, PackedFloat32Array([1, 0, 0, 0]))


var source := Source.new()
var link := Link.new()
var gate := Gate.new()
var blocked := false
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _build(_id: String, _pack: String) -> Node:
	var view := Node.new()
	if blocked:
		await built
	return view


func _check(ok: bool, note: String) -> void:
	if not ok:
		failures.append(note)
		push_error(note)


func _run() -> void:
	root.add_child(source)
	root.add_child(gate)
	gate.configure(link, source, root, Node.new(), _build)
	link.state("synchronizing")
	link.baseline(1, "lobby")
	await process_frame
	_check(link.acks.is_empty(), "未装好就确认")
	gate.baseline_applied(1)
	gate.baseline_applied(1)
	await process_frame
	link.state("ready")
	_check(link.acks == [1] and gate.request("city"), "大厅重发或提交失败")
	await process_frame
	link.state("synchronizing")
	link.baseline(2, "city")
	gate.baseline_applied(2)
	link.state("reconnecting")
	await process_frame
	_check(link.acks == [1] and not gate.can_input(), "断线前迟到确认")
	# 缓存被清空，旧票随包失效，重建完成前过来的两轮都不能确认。
	source.valid = false
	source.held = 0
	blocked = true
	link.state("synchronizing")
	link.baseline(3, "city")
	await process_frame
	_check(link.resumes == [""] and source.held == 1, "缺包未撤销旧轮")
	link.state("reconnecting")
	link.state("synchronizing")
	link.baseline(4, "city")
	gate.baseline_applied(3)
	await process_frame
	_check(link.acks == [1] and source.held == 1 and not gate.can_input(), "跨轮确认或重复持票")
	link.offline = true
	link.state("reconnecting")
	built.emit()
	link.offline = false
	link.state("synchronizing")
	link.received.emit("error", {"message":"MAP_REQUIRED: city package required"}, PackedFloat32Array())
	_check(link.resumes == ["", "", VERSION], "重连后未用真实版本重取")
	link.baseline(5, "city")
	gate.baseline_applied(5)
	await process_frame
	link.state("ready")
	_check(link.acks == [1, 5] and gate.can_input(), "新轮确认异常")
	_check(gate.request("lobby"), "返厅准备失败")
	await process_frame
	_check(gate.cancel(), "未提交不能取消")
	built.emit()
	await process_frame
	_check(source.held == 1 and gate.can_input() and gate.map_id == "city", "取消后晚到视图污染原图")
	_check(gate.request("lobby", 0.01), "超时准备失败")
	await create_timer(0.05).timeout
	built.emit()
	await process_frame
	_check(source.held == 1 and gate.can_input() and gate.map_id == "city", "超时晚到视图未回收")
	blocked = false
	_check(gate.request("lobby"), "返厅重试失败")
	await process_frame
	link.state("synchronizing")
	link.baseline(6, "lobby")
	gate.baseline_applied(6)
	await process_frame
	_check(link.acks == [1, 5, 6] and source.held == 0, "退图泄漏或误确认")
	gate.shutdown()
	gate.free()
	source.free()
	print("SV19 scene acks=", link.acks, " errors=", failures)
	quit(0 if failures.is_empty() else 1)
