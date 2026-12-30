extends Node
## PF-108 只在一次性副本替换 _tasks/sim_test/map_route.gd。用窗口输入穿过学院门面或星球跃迁圈。
## 权限、坐标、移动、下载、建场与服务器确认均由原流程处理，探针只转镜头、输入和观察。
const Planets := preload("res://scripts/hub_planets.gd")
const Packs := preload("res://scripts/net_v2/scene_gate.gd")
var m: Node
var arg := ""
var _p: Player
var _hub: Node
# 直接使用场景门声明的返回类型，避免动态 call 把整条布尔验收式降为 Variant。
var _gate: Packs
# 星球和传送门已共用场景门，等待已删除的空间跳跃节点会让真实大厅永远无法就绪。
var _planets: Node
var _content: Node
var _sky := false
var _pack := ""
var _index := -1
var _xf := Transform3D.IDENTITY
var _planet := -1
var _error := ""
var _fail_count := 0
var _origin_round := 0
var _transition := false
var _seen_pending := false
var _seen_loading := false
var _held := false
var _start := 0
var _fault_mode := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _local() -> bool:
	if not OS.has_feature("web") or not bool(m.get("_server_room")) or not Packs.MAP_PACKS.has(arg):
		return false
	var args := OS.get_cmdline_user_args()
	if not args.has("--pf108-local") or args.has("--ac-nolock"):
		return false
	return bool(JavaScriptBridge.eval("location.hostname==='127.0.0.1' && location.pathname==='/route_probe.html' && " +
			"/^r[0-9]+g[0-9]+$/.test(new URLSearchParams(location.search).get('seat')) && !!window.XiuxianTransport && " +
			"typeof window.__pfRoutePost==='function' && window.__pf108local===true", true))


func _emit(seg: String, data: Dictionary) -> void:
	data["seg"] = seg
	data["map"] = arg
	data["approach"] = "sky" if _sky else "gate"
	data["mode"] = _fault_mode
	data["ms"] = Time.get_ticks_msec() - _start
	if is_instance_valid(_p):
		var pos := _p.global_position
		data["pos"] = [pos.x, pos.y, pos.z]
		data["state"] = _p.st
		data["player"] = _p.can_process()
	if is_instance_valid(_gate) and is_instance_valid(_hub):
		data["room_map"] = _gate.get("map_id")
		data["round"] = m.get("_room_round")
		data["navigation"] = m.get("_room_navigation")
		data["can_input"] = _gate.call("can_input")
		data["switching"] = m.get("_switching")
		data["gate_busy"] = _hub.get("gate_busy")
		data["planet_entering"] = _sky and is_instance_valid(_planets) and bool(_planets.get("_entering"))
		data["refs"] = _content.call("refcount", _pack)
		data["held"] = _content.call("held_count", _pack)
		data["loading_seen"] = _seen_loading
		data["pending_seen"] = _seen_pending
	var js := JSON.stringify(data, "", false)
	print("PFROUTE %s %s" % [seg, js])
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(){var r=" + js + ";r.page_ms=Math.round(performance.now());" +
				"if(window.__mem_snap)r.page=JSON.parse(window.__mem_snap());if(window.__pfRoutePost)window.__pfRoutePost(r)})();", true)


func _stop() -> void:
	if _held:
		Input.action_release(&"move_forward")
		_held = false


func _exit_tree() -> void:
	_stop()


func _finish(reason: String) -> void:
	_stop()
	_emit("done", {"ok": reason.is_empty(), "reason": reason, "fail_count": _fail_count})


func _open() -> bool:
	return is_instance_valid(_gate) and _gate.can_input() and bool(m.get("_room_navigation")) \
			and not bool(m.get("_switching")) and _p.can_process() and not _p.room_forced \
			and not get_tree().paused and str(m.get("_room_state")) == "ready"


func _ready_hall() -> bool:
	var ui := m.get("level_ui") as Node
	if not is_instance_valid(ui) or not is_instance_valid(_hub) or not is_instance_valid(_p) or not _open():
		return false
	var fade := ui.get("_fade") as ColorRect
	return m.get("level") == null and bool(_hub.get("active")) and str(_gate.get("map_id")) == "lobby" \
			and not bool(_hub.get("gate_busy")) and (not _sky or not bool(_planets.get("_entering"))) \
			and fade != null and fade.color.a < 0.02


func _on_failure(reason: String) -> void:
	_fail_count += 1
	_emit("failure", {"why": reason.left(160)})
	if _fault_mode == "success" or not reason.begins_with("content:"):
		_error = "意外的切图失败 " + reason.left(100)


func _fly() -> void:
	# 走实际输入分发，不能直接设置移动状态或手调起飞许可。
	for down in [true, false]:
		var ev := InputEventAction.new()
		ev.action = &"fly"
		ev.pressed = down
		get_viewport().push_input(ev)


func _approach() -> String:
	var start := Time.get_ticks_msec()
	var crossed := false
	var launched := false
	var initial := _p.global_position
	var last_z := (_xf.affine_inverse() * initial).z
	# 迎宾台和门之间有不可穿过的广场雕塑。先走到侧面，外围两座门从广场南缘斜切。
	var inner := absf(_xf.origin.x) < 30.0
	var mid := Vector3(12.0 * signf(_xf.origin.x) if inner else 0.0, 0.0, 20.0)
	var turn := false
	if _sky:
		_fly()
	while Time.get_ticks_msec() - start < 55000:
		var p := _p.global_position
		var wish := Vector3.ZERO
		if _sky:
			launched = launched or _p.st == Player.St.FLY
			var d := Planets.planet_pos(_planet) - p
			if launched and d.length() - float(Planets.PLANETS[_planet]["r"]) <= Planets.JUMP_D:
				crossed = true
			if bool(_planets.get("_entering")):
				# 只认星球记录的真实触发圈，并核查场景门正在准备同一目标，避免普通切换冒充飞行。
				_stop()
				if not crossed or int(_planets.get("_jump_from")) != _planet or str(_gate.get("_pending_map")) != arg:
					return "未从实际飞行进入目标圈"
				_transition = true
				break
			wish = d
			# 先越过学院楼顶，再按飞行俯仰反算镜头。沿途仍由真实飞行处理碰撞和耗蓝。
			var angle := 1.18 if p.y < 105.0 else atan2(d.y, Vector2(d.x, d.z).length())
			var limit := CameraRig.PITCH_MAX - CameraRig.PITCH_DEFAULT if angle > 0.0 else CameraRig.PITCH_DEFAULT - CameraRig.PITCH_MIN
			_p.cam.pitch = CameraRig.PITCH_DEFAULT + limit * angle / (PI * 0.47)
		else:
			var z := (_xf.affine_inverse() * p).z
			if last_z > 0.3 and z <= 0.3 and _p.st == Player.St.GROUND:
				crossed = true
			last_z = z
			if bool(_hub.get("gate_busy")):
				_stop()
				if not crossed or int(_hub.get("_ret_gate")) != _index:
					return "未实际穿过目标门面"
				_transition = true
				break
			turn = turn or p.z <= mid.z + 1.0
			wish = (_xf.origin if turn else mid) - p
		if not _open():
			return "到达前导航关闭"
		_p.cam.yaw = atan2(-wish.x, -wish.z)
		if not _held:
			Input.action_press(&"move_forward")
			_held = true
		await get_tree().process_frame
	_stop()
	if not _transition or initial.distance_to(_p.global_position) < 60.0:
		return "未抵达目标入口"
	_emit("cross", {"ground_cross": not _sky, "flight": launched, "distance": initial.distance_to(_p.global_position)})
	return ""


func _click(button: Button) -> bool:
	if not is_instance_valid(button) or button.disabled or not button.is_visible_in_tree():
		return false
	var where := button.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = where
		event.global_position = where
		get_viewport().push_input(event, true)
		await get_tree().process_frame
	return true


func _check_failure() -> String:
	var deadline := Time.get_ticks_msec() + 9000
	while not _ready_hall() and Time.get_ticks_msec() < deadline:
		if _fail_count > 1 or (_sky and str(_gate.get("_pending_map")) == arg):
			return "未操作已再次触发跃迁"
		await get_tree().process_frame
	var ui := m.get("_map_loading") as Node
	if not _ready_hall() or _fail_count != 1 or int(m.get("_room_round")) != _origin_round \
			or not is_instance_valid(ui) or not bool(ui.get("failed")) or str(ui.get("target")) != arg \
			or int(_content.call("refcount", _pack)) != 0 or int(_content.call("held_count", _pack)) != 0 \
			or _gate.get("_prepared") != null or not _seen_pending or not _seen_loading:
		return "失败没有干净退回原大厅和失败面板"
	if not _sky and (_xf.affine_inverse() * _p.global_position).z <= 0.3:
		return "退门位置仍在门后"
	_emit("recovered", {"safe": true})
	if not await _click(ui.get("_retry" if _fault_mode == "retry" else "_back") as Button):
		return "失败按钮不可操作"
	if _fault_mode == "retry":
		return ""
	# 观察窗口不能只看 abort 当帧。仍在星球触发圈内可能立刻自动重入。
	var until := Time.get_ticks_msec() + 1700
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		if not _ready_hall() or is_instance_valid(m.get("_map_loading")) or _fail_count != 1 \
				or int(_content.call("refcount", _pack)) != 0 or int(m.get("_room_round")) != _origin_round:
			return "返回大厅后未保持授权或发生自动重入"
	return ""


func _run() -> void:
	_start = Time.get_ticks_msec()
	# 这条标记只属于启动日志，不能作为学院已就绪或已穿门的证据。
	print("PF108CHECK mounted ", arg)
	if not _local():
		_finish("只允许本机独立试玩路线")
		return
	_fault_mode = str(JavaScriptBridge.eval("window.__pf108mode", true))
	_sky = OS.get_cmdline_user_args().has("--pf108-sky")
	_pack = Packs.MAP_PACKS[arg]
	_content = get_node("/root/Content")
	var stable := 0
	var next_log := _start + 5000
	while stable < 36:
		await get_tree().process_frame
		_p = m.get("player") as Player
		_hub = m.get("hub") as Node
		_gate = m.get("_room_gate") as Packs
		_planets = _hub.get("planets") as Node if is_instance_valid(_hub) else null
		stable = stable + 1 if (not _sky or _planets != null) and _ready_hall() and _p.is_on_floor() else 0
		# 等待超时时区分连接、导航和角色站稳，不能只凭网页心跳认定脚本正常。
		if Time.get_ticks_msec() >= next_log:
			print("PF108CHECK hall room=", m.get("_room_state"), " navigation=", m.get("_room_navigation"),
					" gate=", is_instance_valid(_gate), " planets=", is_instance_valid(_planets),
					" player=", is_instance_valid(_p), " stable=", stable)
			# 登录成功和角色可移动是两个独立状态。卡住时打印真实地面接触、遮罩和房间输入条件。
			if is_instance_valid(_gate) and is_instance_valid(_p) and is_instance_valid(_hub):
				var menu := m.get("level_ui") as Node
				var veil := menu.get("_fade") as ColorRect if is_instance_valid(menu) else null
				print("PF108CHECK input=", _open(), " hall=", _ready_hall(), " ground=", _p.is_on_floor(),
						" state=", _p.st, " forced=", _p.room_forced, " pos=", _p.global_position,
						" alpha=", veil.color.a if veil != null else -1.0, " active=", _hub.get("active"),
						" switching=", m.get("_switching"), " map=", _gate.map_id)
			next_log += 15000
		if Time.get_ticks_msec() - _start > 180000:
			_finish("学院启动超时")
			return
	_origin_round = int(m.get("_room_round"))
	_index = int(_hub.call("gate_index", arg))
	_planet = Planets.index_of(arg)
	if _index < 0 or str(_hub.call("gate_lock", _index)) != "" or (_sky and (_planet < 0 \
			or not bool((_hub.get("planets") as Node).call("unlocked", _planet)))):
		_finish("对应入口不存在或未解锁")
		return
	_xf = (_hub.get("_gate_xf") as Array)[_index]
	_gate.connect("transition_failed", _on_failure)
	_emit("boot", {"realm": _p.realm_idx, "gate": _index, "planet": _planet})
	var result := await _approach()
	if not result.is_empty():
		_finish(result)
		return
	var checked := false
	var deadline := Time.get_ticks_msec() + 150000
	while Time.get_ticks_msec() < deadline:
		var ui := m.get("_map_loading") as Node
		_seen_loading = _seen_loading or (is_instance_valid(ui) and str(ui.get("target")) == arg)
		_seen_pending = _seen_pending or str(_gate.get("_pending_map")) == arg
		if not _error.is_empty():
			_finish(_error)
			return
		if _fail_count > 0 and not checked:
			checked = true
			result = await _check_failure()
			if not result.is_empty() or _fault_mode == "back":
				_finish(result)
				return
		var view := m.get("level") as Node
		if is_instance_valid(view) and _open() and not bool(_hub.get("gate_busy")):
			var good: bool = str(m.get("_level_id")) == arg and str(_gate.get("map_id")) == arg \
					and _gate.active_view() == view and int(m.get("_room_round")) > _origin_round \
					and int(_content.call("refcount", _pack)) == 1 and bool(_content.call("is_ready", _pack)) \
					and _seen_loading and _seen_pending and _fail_count == (1 if _fault_mode == "retry" else 0) \
					and _fault_mode != "back" and (not view.has_method("view_ready") or bool(view.call("view_ready")))
			_finish("" if good else "场景、票、加载或房间基线不一致")
			return
		await get_tree().process_frame
	_finish("切图等待超时")
