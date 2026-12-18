extends Node
## 房内场景门只管理本地准备和内容引用，最终场景由房间基线确认。

signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
signal transition_failed(reason: String)
signal baseline_deferred(round_id: int)

const Packs := preload("res://scripts/content/content.gd")
# 纽约观光也持有独立的内容包，切图失败时只释放暂存的目标包。
# 金门战损和门阵共用同一版内容，恢复时也必须校验原包。
const MAP_PACKS: Dictionary[String, String] = {"city": "map_shibuya", "tokyo_tower": "map_tokyo_tower", "nyc": "map_nyc", "sfgate": "map_sfgate"}
const PREPARE_TIMEOUT := 60.0

var map_id := "lobby"
var _transport: Variant
var _content: Packs
var _mount: Node
var _builder: Callable
var _active: Node
var _active_pack := ""
var _active_version := ""
var _accepted_round := 0
var _waiting_header := {}
var _waiting_positions := PackedFloat32Array()
var _net_state := ""
var _serial := 0
var _phase := ""
var _pending_map := ""
var _pending_pack := ""
var _pending_version := ""
var _pending_owned := false
var _prepared: Node


## builder(map_id, pack) 可分帧返回已准备的离树 Node 或 null；调用方从 received 应用基线。
func configure(transport: RefCounted, content: Packs, mount: Node, lobby: Node, builder: Callable) -> void:
	_transport = transport
	_content = content
	_mount = mount
	_builder = builder
	_active = lobby
	if _active.get_parent() == null:
		_mount.add_child(_active)
	_transport.received.connect(_packet)


func can_input() -> bool:
	return _transport != null and _transport.ready and _phase.is_empty() and _accepted_round > 0 and is_instance_valid(_active)


func active_view() -> Node:
	return _active


func preparation_generation() -> int:
	return _serial


func stage_view(view: Node, generation: int) -> bool:
	# 预加载可跨帧，过期构建不得占用新一轮的候选或内容引用。
	if generation != _serial or _phase != "preparing" or _prepared != null or view.get_parent() != null:
		return false
	_prepared = view
	_mount.add_child(view)
	return true


func request(target: String, timeout_seconds := PREPARE_TIMEOUT) -> bool:
	# 和大厅共用入口，尚未登记内容包的地图留在当前场景。
	if not can_input() or target == map_id or (target != "lobby" and not MAP_PACKS.has(target)):
		return false
	return _begin(target, false, timeout_seconds)


func cancel() -> bool:
	# 请求发出后可能已被服务端提交，只能等同座位基线或拒绝决定归属。
	if _phase != "preparing":
		return false
	_abort("cancelled")
	return true


func recover_content(timeout_seconds := PREPARE_TIMEOUT) -> bool:
	if not MAP_PACKS.has(map_id) or _transport == null or not _phase.is_empty():
		return false
	# 先退掉已损坏的关卡及引用，让 Content 在下一轮实际重新校验或下载。
	_dispose_active()
	return _begin(map_id, true, timeout_seconds)


func _begin(target: String, recovery: bool, timeout_seconds: float) -> bool:
	_serial += 1
	var serial := _serial
	_phase = "preparing"
	_pending_map = target
	# 同一个映射供切图和补包复用，以免恢复时读到另一张地图的版本。
	_pending_pack = MAP_PACKS.get(target, "")
	get_tree().create_timer(timeout_seconds).timeout.connect(_prepare_timeout.bind(serial), CONNECT_ONE_SHOT)
	_prepare.call_deferred(serial, recovery)
	return true


func _prepare_timeout(serial: int) -> void:
	if serial == _serial and _phase == "preparing":
		_abort("timeout")


func _prepare(serial: int, recovery: bool) -> void:
	if serial != _serial:
		return
	var pack := _pending_pack
	if not pack.is_empty():
		_pending_owned = true
		var loaded := _content.ensure(pack)
		if not loaded:
			loaded = await _content.wait_ready(pack)
		if serial != _serial:
			return
		if not loaded:
			# Content 失败已撤销这一轮全部引用，不能误减后来重试的引用。
			_pending_owned = false
			_abort("content:" + _content.get_failure(pack))
			return
		_pending_version = str(_content.get_desc(pack).get("map_version", ""))
		if not _valid_version(_pending_version) or (recovery and _pending_version != _active_version):
			_abort("map_version")
			return

	var built: Variant = await _builder.call(_pending_map, pack)
	if serial != _serial:
		if built is Node and is_instance_valid(built) and built.get_parent() == null:
			built.free()
		return
	if not built is Node or not is_instance_valid(built) or (built.get_parent() != null and built != _prepared):
		_abort("build")
		return
	_prepared = built
	_phase = "submitted"
	if recovery and not _waiting_header.is_empty():
		var header := _waiting_header
		var positions := _waiting_positions
		_clear_waiting()
		_baseline(header, positions)
		return
	# 分片基线有自己的时限。准备好关卡才申请切图，让基线抵达即可应用和确认。
	var sent: bool = _transport.resync(_pending_version) if recovery else _transport.switch_scene(_pending_map, _pending_version)
	# 若 SDK 正在重连，下一份同座位基线可直接应用已经备好的场景。
	if not sent and (not recovery or _net_state != "reconnecting"):
		_abort("transport")


func _valid_version(version: String) -> bool:
	return version.length() == 16 and version[0] not in ["+", "-"] \
		and version == version.to_lower() and version.is_valid_hex_number(false)


func _packet(kind: String, header: Dictionary, positions: PackedFloat32Array) -> void:
	if kind == "baseline":
		_baseline(header, positions)
		return
	if kind == "state":
		_net_state = str(header.get("state"))
		if _net_state != "ready":
			# SDK 新一轮同步会作废上一份未确认基线，旧数据不能被加载回调拿来确认。
			_clear_waiting()
		if _net_state == "closed":
			_drop_pending()
			_dispose_active()
			_accepted_round = 0
	elif kind == "game:rejected" and _phase == "submitted":
		_abort(str(header.get("reason", "rejected")))
	if kind != "frame" or (is_instance_valid(_active) and int(header.get("recoveryId", 0)) == _accepted_round):
		received.emit(kind, header, positions)


func _baseline(header: Dictionary, positions: PackedFloat32Array) -> void:
	var round_id := int(header.get("recoveryId", 0))
	if round_id <= _accepted_round or round_id <= int(_waiting_header.get("recoveryId", 0)):
		return
	var scene: Dictionary = header.get("scene", {})
	var confirmed := str(scene.get("mapId", ""))
	var version := str(scene.get("mapVersion", ""))
	# 两张派包图都要在当前文件仍可用时才接续旧画面，否则等原包重新校验。
	var has_pack := MAP_PACKS.has(confirmed)
	if _phase == "submitted" and confirmed == _pending_map and version == _pending_version and is_instance_valid(_prepared):
		_dispose_active()
		_active = _prepared
		_active_pack = _pending_pack
		_active_version = _pending_version
		_pending_owned = false
		_prepared = null
		map_id = confirmed
		if _active.get_parent() == null:
			_mount.add_child(_active)
		_drop_pending()
	elif confirmed == map_id and version == _active_version and is_instance_valid(_active) \
			and (not has_pack or _content.is_ready(_active_pack)):
		# 超时或断线后服务端仍在原场景，用基线确认继续留在原关卡。
		if not _phase.is_empty():
			_abort("original_scene")
	elif has_pack and confirmed == map_id and version == _active_version:
		# 如果断线时另一张图还在准备，先撤回候选，给原场景的补包让出引用和建场位置。
		if not _phase.is_empty() and _pending_map != confirmed:
			_abort("original_scene")
		# 只等最新同座位基线。下载或建场完成后一次确认，期间不呈现旧图也不开放输入。
		_waiting_header = header
		_waiting_positions = positions
		if _phase.is_empty():
			recover_content()
		baseline_deferred.emit(round_id)
		return
	else:
		# 没有已准备的目标画面时保持输入关闭，等呼叫者重新准备并申请同座位恢复。
		_accepted_round = 0
		transition_failed.emit("scene_unavailable")
		return
	_accepted_round = round_id
	received.emit("baseline", header, positions)
	_confirm.call_deferred(round_id)


func _clear_waiting() -> void:
	_waiting_header = {}
	_waiting_positions = PackedFloat32Array()


func _confirm(round_id: int) -> void:
	if _transport != null and round_id == _accepted_round and is_instance_valid(_active):
		_transport.applied(round_id)


func _abort(reason: String) -> void:
	_drop_pending()
	transition_failed.emit(reason)


func _drop_pending(exiting := false) -> void:
	_serial += 1
	var pack := _pending_pack
	var held := _pending_owned
	var view := _prepared
	_phase = ""
	_pending_map = ""
	_pending_pack = ""
	_pending_version = ""
	_pending_owned = false
	_prepared = null
	var release_pack := pack if held and _content.stage(pack) != Packs.Stage.FAILED else ""
	if not _retire_view(view, release_pack, exiting) and not release_pack.is_empty():
		_content.release(release_pack)


func _dispose_active(exiting := false) -> void:
	var previous := _active
	var pack := _active_pack
	_active = null
	_active_pack = ""
	var release_pack := pack if not pack.is_empty() and _content.is_ready(pack) else ""
	if not _retire_view(previous, release_pack, exiting) and not release_pack.is_empty():
		_content.release(release_pack)


func _retire_view(view: Node, pack: String, exiting: bool) -> bool:
	if not is_instance_valid(view):
		return false
	var parent := view.get_parent()
	if exiting and parent != null:
		# 父节点可能正在退树，不能从退出回调改它的子节点列表。
		var release_after_exit := view.is_inside_tree() and not pack.is_empty()
		if release_after_exit:
			view.tree_exited.connect(_content.release.bind(pack), CONNECT_ONE_SHOT)
		view.queue_free()
		return release_after_exit
	# 正常切图先让关卡退树收掉读取句柄，再释放引用。
	if parent != null:
		parent.remove_child(view)
		view.queue_free()
	else:
		view.free()
	return false


func shutdown(exiting := false) -> void:
	_drop_pending(exiting)
	_dispose_active(exiting)
	_clear_waiting()
	_accepted_round = 0
	if _transport != null and _transport.received.is_connected(_packet):
		_transport.received.disconnect(_packet)
	_transport = null


func _exit_tree() -> void:
	if _transport != null:
		shutdown(true)
