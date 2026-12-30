extends SceneTree
## PF-134：用真实主脚本、场景门、加载按钮和断线挡板，按指定帧打断揭幕，避免网络延迟掩盖竞态。
## --headless --path 游戏源码 --script res://_tasks/perf/pf134_recovery.gd

const VERSION := "1234567890abcdef"


class Source extends "res://scripts/content/content.gd":
	# 不下载整图，保留场景门的持包、提交和退包顺序。
	var held := 0

	func ensure(_pack: String) -> bool:
		held += 1
		return true

	func release(_pack: String) -> void:
		held -= 1

	func is_ready(_pack: String) -> bool:
		return held > 0

	func stage(_pack: String) -> int:
		return Stage.READY

	func get_desc(_pack: String) -> Dictionary:
		return {"map_version": VERSION}


class Transport extends RefCounted:
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := false
	var applied_round := 0
	var submitted := ""

	func applied(epoch: int) -> void:
		applied_round = epoch

	func switch_scene(id: String, _version: String) -> bool:
		submitted = id
		return true

	func state(value: String) -> void:
		ready = value == "ready"
		received.emit("state", {"state": value}, PackedFloat32Array())

	func baseline(epoch: int, id: String) -> void:
		var scene := {"mapId": id, "mapVersion": "" if id == "lobby" else VERSION}
		received.emit("baseline", {"recoveryId": epoch, "scene": scene, "motion": true, "selfEntityId": 1},
				PackedFloat32Array([1, 0, 0, 0]))


class View extends Node3D:
	var built := false
	var navigation := false

	func view_ready() -> bool:
		return built

	func set_navigation(enabled: bool) -> void:
		navigation = enabled


class Pawn extends Player:
	# 不装配模型和战斗部件，仍检查真实角色的处理模式和移动层开关。
	func _ready() -> void:
		set_process(false)
		set_physics_process(false)
		set_process_unhandled_input(false)


class Host extends "res://scripts/main.gd":
	func _ready() -> void:
		set_process(false)
		set_process_unhandled_input(false)
		_server_room = true
		player = Pawn.new()
		add_child(player)
		level_ui = LevelSelect.new()
		add_child(level_ui)
		_room_auth = RoomAuth.new()
		add_child(_room_auth)
		_room_gate = RoomGate.new()
		add_child(_room_gate)
		_room_gate.received.connect(_room_packet)
		_room_gate.transition_failed.connect(_room_transition_failed)
		_set_room_navigation(false)

	func _install_room_view(_motion: bool) -> void:
		# 省略实体地图绑定和摆放，保留场景门递交的候选与真实基线、揭幕流程。
		_level_id = "" if _room_gate.map_id == "lobby" else _room_gate.map_id
		level = null if _level_id.is_empty() else _room_gate.active_view()
		_set_room_navigation(false)


var host := Host.new()
var link := Transport.new()
var source := Source.new()
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, note: String) -> void:
	if not ok:
		errors += 1
		push_error("PF134 " + note)


func _input_state(enabled: bool, note: String) -> void:
	_check(host._room_navigation == enabled and host._room_motion._enabled == enabled
			and (host.player.process_mode == Node.PROCESS_MODE_INHERIT) == enabled
			and (host.level == null or host.level.navigation == enabled), note)
	if enabled:
		_check(not host._switching and not host._room_auth.blocking() and host._room_gate.can_input(), note + "，挡板仍在")


func _confirm(epoch: int, id: String) -> void:
	link.state("synchronizing")
	link.baseline(epoch, id)
	await process_frame
	await process_frame
	_check(link.applied_round == epoch, "未确认本轮基线 " + str(epoch))
	link.state("ready")
	await process_frame
	await process_frame


func _switch_to(id: String) -> void:
	link.submitted = ""
	_check(host._request_room_scene(id), "无法切图 " + id)
	_input_state(false, "切图仍可移动")
	await process_frame
	await process_frame
	_check(link.submitted == id, "没有提交目标地图 " + id)


func _run() -> void:
	create_timer(15.0, true, false, true).timeout.connect(func() -> void:
		push_error("PF134 自检超时")
		quit(1))
	root.add_child(source)
	root.add_child(host)
	Host.RoomProfile.bind_remote(link)
	var account := Host.RoomProfile.remote_actions()
	account.refreshed.connect(host._resume_after_account)
	host._room_gate.configure(link, source, host, Node.new(),
			func(id: String, _pack: String) -> Node: return Node.new() if id == "lobby" else View.new())
	await _confirm(1, "lobby")
	_input_state(true, "大厅首次就绪")
	# 同帧取消时旧的遮幕还没画完，须检查等两段动画都结束后不会重新变黑。
	_check(host._request_room_scene("nyc"), "无法发起待取消切图")
	host._map_loading._cancel.pressed.emit()
	await create_timer(0.5).timeout
	_input_state(true, "取消后导航未恢复")
	_check(host.level_ui._fade.color.a < 0.001 and host.level_ui._fade.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and host._map_loading == null and source.held == 0 and link.submitted.is_empty(), "取消后残留遮挡或仍提交切图")
	await _switch_to("nyc")
	host._cancel_room_build()
	_input_state(false, "提交后取消抢先恢复导航")
	await _confirm(2, "nyc")
	_input_state(false, "网格未就绪就揭幕")
	link.state("reconnecting")
	link.baseline(2, "nyc")
	_check(host._room_round == 0 and host._room_auth.blocking(), "旧轮基线被接受")
	await _confirm(3, "nyc")
	_input_state(false, "重连未等视图就绪")
	host.level.built = true
	await create_timer(0.6).timeout
	_input_state(false, "本人档未到就恢复导航")
	_check(not host._switching and host._room_auth.blocking(), "未进入等待本人档状态")
	# 只替换本进程的本人档快照，避免把账号分片校验与揭幕检查混在一起。
	account._proxy._view = {"realm": 0}
	account._awaiting = false
	account.refreshed.emit()
	_input_state(true, "补齐本人档后未恢复")
	await _switch_to("lobby")
	await _confirm(4, "lobby")
	await create_timer(0.6).timeout
	_input_state(true, "返厅后导航未恢复")
	_check(host.level == null and source.held == 0, "返厅未退包")
	await _switch_to("nyc")
	await _confirm(5, "nyc")
	host.level.built = true
	await create_timer(0.6).timeout
	_input_state(true, "再进图未恢复导航")
	_check(host._room_round == 5 and source.held == 1, "重复持包或轮号错误")
	host._room_gate.shutdown()
	host.free()
	_check(source.held == 0, "退出未退包")
	source.free()
	print("PF134 RECOVERY RESULT round=", link.applied_round, " errors=", errors)
	quit(0 if errors == 0 else 1)
