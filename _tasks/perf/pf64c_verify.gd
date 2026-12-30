extends SceneTree
## PF-64c：用实际主脚本、按钮、内容票与场景门。仅替换下载源、房间运输和耗时的建场，
## 按指定帧让下载完成或失败，检查多个入口共持票时的取消及提交之后的授权边界。
## --headless --path 游戏源码 -s res://_tasks/perf/pf64c_verify.gd，非无头可选 -- --pf64c-shots=目录
const UiStyle := preload("res://scripts/ui_style.gd")
const MAPS := ["city", "sfgate", "nyc", "tokyo_tower"]


class Host extends "res://scripts/main.gd":
	func _ready() -> void:
		set_process(false)
		set_process_unhandled_input(false)
		level_ui = LevelSelect.new()
		add_child(level_ui)
		_room_auth = RoomAuth.new()
		add_child(_room_auth)

	func _exit_tree() -> void:
		pass

	# 不建角色与战斗系统，记录原场景门要求的输入开关，检查下载按钮不会开导航。
	func _set_room_navigation(enabled: bool) -> void:
		_room_navigation = enabled

	func hard_level_lock(_id: String) -> String:
		return ""


class Source extends "res://scripts/content/content.gd":
	func _is_local(_pack: String) -> bool:
		return false

	func _prepare_remote(ticket: Ticket) -> void:
		if _current(ticket):
			ticket.phase = Stage.DOWNLOAD
			ticket.done_bytes = 2500000
			ticket.total_bytes = 10000000
			progress.emit(ticket.id, ticket.phase, ticket.done_bytes, ticket.total_bytes)

	func _report(msg: String) -> void:
		# 故障注入是预期输入，其余错误仍需中断检查。
		if not msg.ends_with("模拟断包"):
			super._report(msg)

	func break_pack(pack: String) -> void:
		_fail(_tasks[pack], "模拟断包")

	func finish_pack(pack: String) -> void:
		var ticket: Ticket = _tasks[pack]
		_descs[pack] = {"map_version": "1234567890abcdef"}
		ticket.done_bytes = ticket.total_bytes
		_ready_ticket(ticket)


# 模拟涩谷预热结束后的就绪位，以及东京、纽约明确的视图错误，避免把耗时零误判为失败。
class BrokenLevel extends Node3D:
	var _load_ready := false

	func view_failed() -> bool:
		return not _load_ready


class Transport extends RefCounted:
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := true
	var sent := 0
	var applied_round := 1

	func applied(round_id: int) -> void:
		applied_round = round_id

	func switch_scene(_target: String, _version: String) -> bool:
		sent += 1
		return true


var _host := Host.new()
var _source := Source.new()
var _transport := Transport.new()
var _errors := 0
var _shots := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, note: String) -> void:
	if not ok:
		_errors += 1
		push_error("PF64C " + note)


func _run() -> void:
	# 桌面截图也能强制使用随包字库，检查网页上正文和按钮字是否齐备。
	UiStyle.force_bundled = OS.get_cmdline_user_args().has("--web-fonts")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf64c-shots="):
			_shots = arg.trim_prefix("--pf64c-shots=")
			DirAccess.make_dir_recursive_absolute(_shots)
	create_timer(25.0, true, false, true).timeout.connect(func() -> void:
		push_error("PF64C 超时")
		quit(1)
	)
	# 独立自检进程中替换自动加载的网络数据源，退出前还原名称，不读写真实缓存。
	var original := root.get_node("Content")
	original.name = "OriginalContent"
	_source.name = "Content"
	root.add_child(_source)
	root.add_child(_host)
	var broken := BrokenLevel.new()
	for id: String in ["city", "nyc", "tokyo_tower"]:
		broken._load_ready = false
		_check(_host._map_view_failed(id, broken), "显式失败未识别 " + id)
		broken._load_ready = true
		_check(not _host._map_view_failed(id, broken), "零耗时误判 " + id)
	broken.free()
	for id: String in MAPS:
		await _local(id, Host.PF62B_LEVEL_PACKS[id])
	var gate := Host.RoomGate.new()
	_host.add_child(gate)
	_host._server_room = true
	_host._room_gate = gate
	_host._room_state = "ready"
	_host._room_navigation = true
	gate.configure(_transport, _source, _host, Node.new(), func(_id: String, _pack: String) -> Node: return Node3D.new())
	gate.transition_failed.connect(_host._room_transition_failed)
	# 本探针独立装配空视图，不走主场景消费者，安装后也要明确通知场景门。
	gate.received.connect(func(kind: String, header: Dictionary, _positions: PackedFloat32Array) -> void:
		if kind == "baseline":
			_host.level = gate.active_view()
			gate.baseline_applied(int(header.recoveryId)))
	gate.set("_accepted_round", 1)
	for id: String in MAPS:
		await _online(id, Host.PF62B_LEVEL_PACKS[id])
		await _warm_pack(id, Host.PF62B_LEVEL_PACKS[id])
	_check(_source.progress.get_connections().is_empty(), "遗留进度监听")
	_host.free()
	_source.free()
	original.name = "Content"
	print("PF64C RESULT maps=", MAPS.size(), " submitted=", _transport.sent, " errors=", _errors)
	quit(0 if _errors == 0 else 1)


func _drawn() -> void:
	await process_frame
	await process_frame


func _shot(name: String) -> void:
	if not _shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(_shots.path_join(name + ".png")) == OK, "截图失败")


func _button(name: String) -> void:
	var ui := _host._map_loading
	var button := ui.find_child(name, true, false) as Button if ui != null else null
	_check(button != null and button.is_visible_in_tree(), "缺按钮 " + name)
	if button != null:
		button.pressed.emit()


func _local(id: String, pack: String) -> void:
	# 旧夹具只有一份核心下载，不能发现缺片时误放行或取消后残留的表现票。
	var parts := PackedStringArray([pack])
	if id == "city":
		parts = Source.city_views(OS.get_cmdline_user_args())
		_check(Source.city_views(PackedStringArray()) == PackedStringArray([
			pack, "map_shibuya_ext", "map_shibuya_kit", "map_shibuya_bay", "map_shibuya_port", "map_shibuya_hero", "map_shibuya_life"]), "全量缺分片")
		_check(Source.city_views(PackedStringArray(["--city-life=off"])) == PackedStringArray([
			pack, "map_shibuya_ext", "map_shibuya_kit", "map_shibuya_bay", "map_shibuya_port", "map_shibuya_hero"]), "关闭生活仍取演出")
		_check(Source.city_views(PackedStringArray(["--ce-off", "--city-up=off", "--city-machi=off",
			"--city-coast=off", "--city-hero=off"])) == PackedStringArray([pack]), "纯核心仍取表现")
	_host._enter_level(id)
	await _drawn()
	var ui := _host._map_loading
	_check(ui.done_bytes == 2500000 * parts.size() and ui.total_bytes == 10000000 * parts.size() and ui.milestone == 0, "下载字节 " + id)
	_source.progress.emit("other", 2, 9, 10)
	_check(ui.done_bytes == 2500000 * parts.size(), "混入其他包 " + id)
	_source.break_pack(pack)
	await _drawn()
	_check(ui.failed and not _host._switching and _source.refcount(pack) == 0, "断包回滚 " + id)
	_button("重试")
	await _drawn()
	_check(_host._map_loading != ui and _source.refcount(pack) == 1, "仅本轮重试持包 " + id)
	if parts.size() > 1:
		# 故意让核心先完成，实际分片未齐时必须仍能取消，失败重试不能带上旧票。
		_source.finish_pack(pack)
		await _drawn()
		_check(not _host._map_loading.ready_pack, "核心完成提前放行")
		_source.break_pack(parts[parts.size() - 1])
		await _drawn()
		_check(_host._map_loading.failed and not _host._switching, "缺片未回滚")
		for pid: String in parts:
			_check(_source.refcount(pid) == 0, "缺片后残留 " + pid)
		_button("重试")
		await _drawn()
	_source.ensure(pack)
	_button("取消加载")
	_check(not _host._switching and _host._map_loading == null and _source.refcount(pack) == 1, "误取消共持包 " + id)
	for pid: String in parts:
		if pid != pack:
			_check(_source.refcount(pid) == 0, "取消后残留 " + pid)
			_source.ensure(pid)
	await _drawn()
	for pid: String in parts:
		_source.finish_pack(pid)
	_check(_host.level == null and _host._level_id == "", "迟到的就绪回调 " + id)
	# 复用持有中的热包不发新进度事件，仍应跳过下载，并且只归还当前入口所持的一次引用。
	var release := await _host._pf62b_wait_pack(id, id, _host.level_ui.set_loading, "")
	_check(release.is_valid() and _host._map_loading.ready_pack and _host._map_loading.total_bytes == 0, "热包 " + id)
	release.call()
	for pid: String in parts:
		_check(_source.refcount(pid) == 1, "热包共持计数 " + pid)
		_source.release(pid)
		_check(_source.refcount(pid) == 0, "热包残留 " + pid)
	_host._hide_map_loading()


func _online(id: String, pack: String) -> void:
	var before := _transport.sent
	_check(_host._request_room_scene(id), "场景门未接入 " + id)
	await _drawn()
	if id == "city":
		await create_timer(0.9).timeout
		await _shot("download")
	_check(not _host._room_navigation and _source.refcount(pack) == 1, "等待时导航已开 " + id)
	_button("取消加载")
	_check(_host._room_navigation and _source.refcount(pack) == 0 and _host._map_loading == null, "联机取消 " + id)
	_host._request_room_scene(id)
	await _drawn()
	_source.break_pack(pack)
	await _drawn()
	_check(_host._map_loading.failed and _source.refcount(pack) == 0 and _transport.sent == before, "失败已提交 " + id)
	if id == "city":
		await _shot("failure")
	_button("重试")
	await _drawn()
	_source.finish_pack(pack)
	await _drawn()
	if id == "city":
		await _shot("prepare")
	var ui := _host._map_loading
	_check(_transport.sent == before + 1 and ui.milestone == 2 and not ui._cancel.visible, "提交阶段 " + id)
	_host._cancel_room_build()
	_check(not _host._room_navigation and _source.refcount(pack) == 1, "误取消已提交请求 " + id)
	_transport.received.emit("game:rejected", {"reason": "map_version"}, PackedFloat32Array())
	_button("返回大厅")
	_check(_host._room_navigation and _host._map_loading == null and _source.refcount(pack) == 0, "回厅 " + id)
	await _drawn()


# 已有持包者的热进入走同步命中，场景门不会再收到一轮 READY。用基线和清字模拟原有视图安装与揭幕。
func _warm_pack(id: String, pack: String) -> void:
	_source.ensure(pack)
	await _drawn()
	_source.finish_pack(pack)
	_host._request_room_scene(id)
	await _drawn()
	var ui := _host._map_loading
	_check(ui.ready_pack and ui.milestone == 2 and ui.total_bytes == 0, "联机命中热包 " + id)
	var scene := {"mapId": id, "mapVersion": "1234567890abcdef"}
	var next := _transport.applied_round + 1
	_transport.received.emit("baseline", {"recoveryId": next, "scene": scene}, PackedFloat32Array())
	_host.level = _host._room_gate.active_view()
	_host._level_id = id
	await _drawn()
	_check(ui.milestone == 3 and _transport.applied_round == next and not _host._room_navigation, "准备阶段 " + id)
	_host.level_ui.set_loading("")
	await _drawn()
	_check(_host._map_loading == null and not _host._room_navigation, "揭幕不能提前开导航 " + id)
	_host._switching = false
	_host._request_room_scene("lobby")
	await _drawn()
	_transport.received.emit("baseline", {"recoveryId": next + 1, "scene": {"mapId": "lobby"}}, PackedFloat32Array())
	_host.level = null
	_host._level_id = ""
	_host.level_ui.set_loading("")
	_host._switching = false
	_host._room_navigation = _host._room_gate.can_input()
	await _drawn()
	_check(_source.refcount(pack) == 1 and _host._room_navigation, "回厅仅归还门的引用 " + id)
	_source.release(pack)
