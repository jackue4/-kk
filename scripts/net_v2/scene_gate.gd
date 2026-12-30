extends Node
## 房内场景门只管理本地准备和内容引用，最终场景由房间基线确认。

signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
signal transition_failed(reason: String)
signal baseline_deferred(round_id: int)

const Packs := preload("res://scripts/content/content.gd")
const PkGl := preload("res://scripts/perf_kit/pk_gl.gd")
const Quality := preload("res://scripts/quality.gd")
# 纽约观光也持有独立的内容包，切图失败时只释放暂存的目标包。
# 金门战损和门阵共用同一版内容，恢复时也必须校验原包。
const MAP_PACKS: Dictionary[String, String] = {"city": "map_shibuya", "tokyo_tower": "map_tokyo_tower", "nyc": "map_nyc", "sfgate": "map_sfgate"}
# 准备期间本人仍是大厅里的在线席位，服务端到提交那一刻才介入，放宽总时限不占用任何保留名额。
const PREPARE_TIMEOUT := 300.0
# 慢机首次进图要一百多秒，一直在前进也会被六十秒的总时限送回大厅。改成连续这么久没有进展才放弃，不比原来更严。
const PREPARE_STALL := 60.0
# 断线补包时服务端和网页桥都只给六十秒，本地等得更久也会先被断开，沿用原值。
const RECOVER_TIMEOUT := 60.0


# 黑幕盖严后停画大厅的 3D。慢机建场的让帧，大半在等一座看不见的大厅画完。
# 只拨渲染服务端的开关，不写 root.disable_3d。手机界面、车库和图鉴都按那个属性记账，放开时照它当时的值还原，互不覆盖。
class Blackout extends RefCounted:
	var _root: Window
	var _veil: ColorRect
	var _frames := 0
	var _dark_at := 0      # 从哪一刻起没画过，0 = 正常在画

	func take(root: Window, veil: ColorRect) -> void:
		if _root != null or root == null or not is_instance_valid(veil):
			return
		_root = root
		_veil = veil
		_frames = 0
		RenderingServer.frame_pre_draw.connect(_check)
		if OS.has_feature("web"):
			_root.get_tree().process_frame.connect(_pace)

	func _covered() -> bool:
		return is_instance_valid(_veil) and _veil.color.a >= 0.999 and _veil.is_visible_in_tree()

	# 老内核在显卡线程上编着色器，这时再交一帧，主线程要干等它编完，读脚本和建场都停着（K20 一帧等 0.5～0.9 秒）。
	# 盖严之后编译期间先不画，主循环也不等浏览器的动画帧；每编完一批补画一帧更新进度。最多连着 2.5 秒不画，防止一直等不到。
	func _pace() -> void:
		var now := Time.get_ticks_msec()
		var hold := _frames >= 2 and _covered() and PkGl.jammed() and (_dark_at == 0 or now - _dark_at < 2500)
		if hold and _dark_at == 0:
			_dark_at = now
		elif not hold:
			_dark_at = 0
		RenderingServer.render_loop_enabled = not hold
		PkGl.loose(hold)

	func _check() -> void:
		var was := _frames >= 2
		var covered := _covered()
		# 载入页的不透明度比遮幕晚一帧，盖严的第二帧才停画。
		_frames = mini(_frames + 1, 2) if covered else 0
		if _frames >= 2:
			# 手机界面在这期间收起会重新打开 3D，盖着时每帧重申一次，只是写一个标志。
			RenderingServer.viewport_set_disable_3d(_root.get_viewport_rid(), true)
			PkGl.go()
			Quality.rush(true)
		elif was:
			_restore()

	func _restore() -> void:
		Quality.rush(false)
		if is_instance_valid(_root):
			RenderingServer.viewport_set_disable_3d(_root.get_viewport_rid(), _root.disable_3d)

	func drop() -> void:
		if _root == null:
			return
		RenderingServer.frame_pre_draw.disconnect(_check)
		if is_instance_valid(_root) and _root.get_tree().process_frame.is_connected(_pace):
			_root.get_tree().process_frame.disconnect(_pace)
		RenderingServer.render_loop_enabled = true
		PkGl.stop()
		_dark_at = 0
		if _frames >= 2:
			_restore()
		_root = null
		_veil = null
		_frames = 0


var map_id := "lobby"
var _transport: Variant
var _content: Packs
var _mount: Node
var _builder: Callable
var _active: Node
var _active_pack := ""
var _active_version := ""
var _accepted_round := 0
# 只留轮号，不把已超时的基线和实体数组留到下载结束后再回放。
var _latest_round := 0
var _applying_round := 0
var _resume_after_drop := false
var _net_state := ""
var _serial := 0
var _phase := ""
var _pending_map := ""
var _pending_pack := ""
var _pending_version := ""
var _pending_owned := false
var _prepared: Node
var _blackout := Blackout.new()
# 提交那一刻新图第一次上屏，弱机要连着编好几秒着色器（K20 实测一帧 5 秒多），确认包堵在这一帧后面，
# 会超过房间的 8 秒时限被请出去。所以提交后先不画，房间认可这一轮再放开。
var _hold_dark := false
# 准备期的停滞计时。只累加帧间隔，切到后台没有帧就不计时，单次长阻塞也只算一小段。
var _limit: SceneTreeTimer
var _limit_left := 0.0
var _limit_stretched := false
var _idle := 0.0
var _look := 0.0
var _build_seen := 0
var _bytes_seen := {}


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
	_content.progress.connect(_content_progress)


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
	note_progress()
	return true


# 切图期间由主脚本交来遮幕。离开准备或提交阶段都走 _drop_pending，只在那里放开。
func cover_with(veil: ColorRect) -> void:
	if not _phase.is_empty() and is_inside_tree():
		_blackout.take(get_tree().root, veil)


# 还没有候选视图的阶段（分帧预读脚本）由主脚本在关口报一次。
func note_progress() -> void:
	_idle = 0.0


func _content_progress(pack: String, stage: int, done: int, _total: int) -> void:
	if _phase != "preparing" or stage in [Packs.Stage.NONE, Packs.Stage.FAILED]:
		return
	if stage == Packs.Stage.DOWNLOAD:
		# 断网重试时下载阶段照样每 0.1 秒报一次，字节没有增长不算前进。
		# 单个文件重试会把它的字节清零，要从新的低点算增长，否则重下期间一直在收字节也会被当成停滞。
		var last := int(_bytes_seen.get(pack, -1))
		_bytes_seen[pack] = done
		if done <= last:
			return
	note_progress()


# 各图建场没有统一的进度信号。节点数和分段耗时只要还在变，就不是卡死。
func _build_mark() -> int:
	if not is_instance_valid(_prepared):
		return 0
	var sum := 1 + _prepared.get_child_count()
	for child: Node in _prepared.get_children():
		sum += child.get_child_count()
	var timings: Variant = _prepared.get("load_timings")
	if timings is RefCounted and (timings as RefCounted).has_method("work_ms"):
		sum += int(float((timings as RefCounted).call("work_ms")) * 1000.0)
	return sum


func _process(delta: float) -> void:
	if _phase != "preparing":
		set_process(false)
		return
	_idle += delta
	_look += delta
	if _look < 0.5:
		return
	_look = 0.0
	# 测量脚本用 --mr-prepare 拉长总时限，那一轮只认总时限，不按停滞中止。
	if _limit != null:
		_limit_stretched = _limit_stretched or _limit.time_left > _limit_left + 1.0
		_limit_left = _limit.time_left
	var mark := _build_mark()
	if mark != _build_seen:
		_build_seen = mark
		note_progress()
	elif _idle >= PREPARE_STALL and not _limit_stretched:
		_abort("timeout")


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


func recover_content(timeout_seconds := RECOVER_TIMEOUT) -> bool:
	if not MAP_PACKS.has(map_id) or _transport == null or not _phase.is_empty():
		return false
	# 先退掉已损坏的关卡及引用，让 Content 在下一轮实际重新校验或下载。
	_dispose_active()
	_applying_round = 0
	_begin(map_id, true, timeout_seconds)
	# 明确撤回本图可用声明，房间停发旧轮；重建不占用一份失效快照的八秒应用窗口。
	if _net_state != "reconnecting" and not _transport.resync(""):
		_abort("transport")
		return false
	return true


func _begin(target: String, recovery: bool, timeout_seconds: float) -> bool:
	_serial += 1
	var serial := _serial
	_phase = "preparing"
	_pending_map = target
	# 同一个映射供切图和补包复用，以免恢复时读到另一张地图的版本。
	_pending_pack = MAP_PACKS.get(target, "")
	# 组合票只用于持有和退还分片，普通房间仍只借核心包。
	if target == "city" and not Packs.room_city_views(OS.get_cmdline_user_args()).is_empty():
		_pending_pack = Packs.CITY_ROOM
	_limit = get_tree().create_timer(timeout_seconds)
	_limit.timeout.connect(_prepare_timeout.bind(serial), CONNECT_ONE_SHOT)
	_limit_left = timeout_seconds
	_limit_stretched = false
	_look = 0.0
	_build_seen = 0
	_bytes_seen.clear()
	note_progress()
	set_process(true)
	_prepare.call_deferred(serial, recovery)
	return true


func _prepare_timeout(serial: int) -> void:
	if serial == _serial and _phase == "preparing":
		_abort("timeout")


func _prepare(serial: int, recovery: bool) -> void:
	if serial != _serial:
		return
	var pack := _pending_pack
	# 恢复和进图只报核心的权威版本，表现组合不能成为另一张地图。
	var source: String = MAP_PACKS.get(_pending_map, "")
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
		_pending_version = str(_content.get_desc(source).get("map_version", ""))
		if not _valid_version(_pending_version) or (recovery and _pending_version != _active_version):
			_abort("map_version")
			return

	var built: Variant = await _builder.call(_pending_map, source)
	if serial != _serial:
		if built is Node and is_instance_valid(built) and built.get_parent() == null:
			built.free()
		return
	if not built is Node or not is_instance_valid(built) or (built.get_parent() != null and built != _prepared):
		_abort("build")
		return
	_prepared = built
	_phase = "submitted"
	# 分片基线有自己的时限。准备好关卡才申请切图，让基线抵达即可应用和确认。
	var sent: bool = _transport.resync(_pending_version) if recovery else _transport.switch_scene(_pending_map, _pending_version)
	# 若 SDK 正在重连，下一份同座位基线可直接应用已经备好的场景。
	if not sent:
		if recovery and _net_state == "reconnecting":
			_resume_after_drop = true
		else:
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
			_applying_round = 0
		elif _phase.is_empty():
			_blackout.drop()
		if _net_state == "closed":
			_drop_pending()
			_dispose_active()
			_accepted_round = 0
	elif kind == "error" and str(header.get("message", "")).begins_with("MAP_REQUIRED:"):
		# 构建恰好在断线期间结束，服务端还以为本地缺包，只补交一次已验版本。
		if _resume_after_drop and _phase == "submitted" and is_instance_valid(_prepared):
			_resume_after_drop = false
			if not _transport.resync(_pending_version):
				_abort("transport")
			return
		if _phase == "preparing" and _pending_map == map_id:
			return
	elif kind == "game:rejected" and _phase == "submitted":
		_abort(str(header.get("reason", "rejected")))
	if kind != "frame" or (is_instance_valid(_active) and int(header.get("recoveryId", 0)) == _accepted_round):
		received.emit(kind, header, positions)


func _baseline(header: Dictionary, positions: PackedFloat32Array) -> void:
	var round_id := int(header.get("recoveryId", 0))
	if round_id <= _latest_round or _net_state in ["reconnecting", "closed"]:
		return
	_latest_round = round_id
	_applying_round = 0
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
		_hold_dark = true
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
		# 断线时旧图在服务端仍合法，但本地还需重建。撤销这轮等待，准备完成后取新基线。
		if _phase.is_empty():
			if not recover_content():
				return
		elif _phase == "preparing" and not _transport.resync(""):
			_abort("transport")
			return
		baseline_deferred.emit(round_id)
		return
	else:
		# 没有已准备的目标画面时保持输入关闭，等呼叫者重新准备并申请同座位恢复。
		_accepted_round = 0
		transition_failed.emit("scene_unavailable")
		return
	_applying_round = round_id
	received.emit("baseline", header, positions)


func baseline_applied(round_id: int) -> void:
	# 消费者安装完毕后再离开桥接回调栈，旧轮或被取消的构建不能确认新一轮。
	if round_id == _applying_round and round_id > 0:
		_confirm.call_deferred(round_id)


func _confirm(round_id: int) -> void:
	if _transport != null and round_id == _applying_round and is_instance_valid(_active):
		_applying_round = 0
		_accepted_round = round_id
		_transport.applied(round_id)


func _abort(reason: String) -> void:
	_drop_pending()
	transition_failed.emit(reason)


func _drop_pending(exiting := false) -> void:
	_serial += 1
	# 取消、超时、失败和断线都从这里还原 3D。提交成功的那一次留到房间认可后，遮幕提前变透明时它自己会还原。
	if not _hold_dark:
		_blackout.drop()
	_hold_dark = false
	_limit = null
	var pack := _pending_pack
	var held := _pending_owned
	var view := _prepared
	_phase = ""
	_pending_map = ""
	_pending_pack = ""
	_pending_version = ""
	_pending_owned = false
	_resume_after_drop = false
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
	_latest_round = 0
	_applying_round = 0
	_accepted_round = 0
	if _transport != null and _transport.received.is_connected(_packet):
		_transport.received.disconnect(_packet)
	_transport = null


func _exit_tree() -> void:
	if _transport != null:
		shutdown(true)
