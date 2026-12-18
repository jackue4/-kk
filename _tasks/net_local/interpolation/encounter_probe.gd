extends SceneTree
## 只驱动主场景与原生侧车。探针不创建实体、不改玩家位置，不持有服务端对象，也不调用施放或命中处理器。

const Profile := preload("res://scripts/raid_profile.gd")
const View := preload("res://scripts/net_v2/sync.gd")
const Desktop := preload("res://scripts/net_v2/desktop.gd")

# 对照也走同一场景和两次恢复，唯一差别是服务端没挂战斗处理器，客户端不发送 E。
var _baseline := OS.get_cmdline_user_args().has("--encounter-baseline")
# 仅实走路线把前进键交给主场景。怪物由服务器控制，不能预设站位。
var _moving := OS.get_cmdline_user_args().has("--encounter-moving")
# 另三键复用同一房和场景。四招都只上行按键和松手，命中全由房间给，客户端没有申报。
# E 热视线和 Q 寒气要松手，Z 连打和 R 拍掌按一下就走完。
const BUTTONS := {"--breath": KEY_Q, "--blitz": KEY_Z, "--clap": KEY_R}
var _button := KEY_E
var _phase := "boot"
var _deadline := 0
var _main: Node
var _view: View
var _wire: Desktop
var _first_round := 0
var _first_tick := 0
var _attack_round := 0
var _attack_tick := 0
# 主工程实际按跳进入空战，留足上升和回落时间，不向房间指定姿态。
var _jumped_at := -1
var _post_round := 0
var _target := {}
var _sent: Array[int] = []
var _notices: Array[Dictionary] = []
var _raw: Array[Dictionary] = []
var _clears := 0
var _removed := false
var _last_tick := -1
# 第一下按出去那一刻显示到哪一步。一下打不死就隔一会儿再按。
var _first_render := -1
var _pressed := 0
var _press_tick := -1
var _kept: Array[int] = []


func _initialize() -> void:
	for flag: String in BUTTONS:
		if OS.get_cmdline_user_args().has(flag):
			_button = BUTTONS[flag]
	_launch.call_deferred()


func _launch() -> void:
	_progress("boot", {}, 25000)
	if change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene"))) != OK:
		_fail("主工程启动失败")
		return
	process_frame.connect(_probe)


func _progress(stage: String, info := {}, wait_ms := 12000) -> void:
	_phase = stage
	_deadline = Time.get_ticks_msec() + wait_ms
	info.stage = stage
	print("PF42C2B " + JSON.stringify(info, "", false, true))


func _fail(reason: String) -> void:
	if _phase == "failed":
		return
	Input.action_release("move_forward")
	Input.action_release("jump")
	var data := {"at": _phase, "reason": reason, "tick": _last_tick, "sent": _sent, "receipts": _raw}
	if _view != null:
		data.merge({"round": _view.round_id, "render": _view.render_tick, "phase": _view.phase, "result": _view.result})
	if is_instance_valid(_main):
		data["room"] = _main.get("_room_state")
		data["paused"] = paused
		data["focus"] = str(root.gui_get_focus_owner())
	_progress("failed", data)
	if _wire != null:
		_wire.leave()
	quit(1)


func _packet(kind: String, header: Dictionary, _positions: PackedFloat32Array) -> void:
	if kind == "state" and header.get("state") == "synchronizing":
		# 信号顺序在主工程之后。旧轮画面必须在看到新基线之前清空，不能依靠新生实体恰好换号。
		if _view.round_id != 0 or _view.render_tick != -1 or _view.phase != View.Phase.IDLE \
				or not (_main.get("_room_people") as Dictionary).is_empty():
			_fail("恢复时仍持有旧轮可见目标或输入")
		else:
			_clears += 1
	elif kind == "frame":
		var rid := int(header.recoveryId)
		_last_tick = int(header.tick)
		if header.has("sentCombat"):
			if rid != _attack_round or _sent.size() >= _pressed * (2 if _button in [KEY_E, KEY_Q] else 1):
				_fail("非本轮输入或重复发包")
				return
			_sent.append(int(header.sentCombat.inputSeq))
		for event: Dictionary in header.get("events", []):
			if int(event.kind) == View.Event.REMOVE and int(event.id) == int(_target.get("id", -1)):
				_removed = true
			if int(event.kind) >= View.Event.CAST:
				_raw.append(event)
				if rid != _attack_round:
					_fail("回执跨轮")
				elif int(event.kind) == View.Event.HIT and event.get("ok") != true:
					_fail("收到了给旁人看的出招朝向或被拒的命中")
	elif kind in ["combatRejected", "game:rejected", "error"]:
		_fail(kind + " " + str(header.get("reason", header.get("message", ""))))


func _monster() -> int:
	for id: int in _main.get("_room_people"):
		if _view.monster(id):
			return id
	return -1


# 镜头对着怪的胸口。出招方向取自镜头，怪会走动也会被推开，每一帧都跟着转。
func _face(marker: Label3D) -> void:
	var rig: CameraRig = _main.get("cam")
	var diff: Vector3 = marker.global_position - Vector3.UP - (_main.get("player") as Node3D).call("center")
	rig.yaw = atan2(-diff.x, -diff.z)
	rig.pitch = clampf(atan2(diff.y, maxf(Vector2(diff.x, diff.z).length(), 0.1)), CameraRig.PITCH_MIN + 0.2, 0.9)


func _press_action() -> void:
	_pressed += 1
	_press_tick = _view.render_tick
	# 从视口分发按下和松开，必须经过界面焦点、_unhandled_input、主场景选敌与真实侧车暂存。
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = _button
		key.keycode = _button
		key.pressed = down
		root.push_input(key, true)


func _probe() -> void:
	if _phase in ["failed", "done"]:
		return
	if Time.get_ticks_msec() > _deadline:
		_fail("阶段超时")
		return
	if _main == null:
		_main = current_scene
	if _main == null or _main.get("player") == null:
		return
	if paused:
		# 等级夹具可能触发解锁弹层，只通过正常确认关闭。
		var unlock: Node = _main.get("hud").get("_unl")
		if is_instance_valid(unlock) and unlock.call("is_open"):
			unlock.call("close")
		return
	var gate: Node = _main.get("_room_gate")
	if gate == null or not gate.call("can_input") or _main.get("_switching") or not Profile.remote_ready():
		return
	var rid := int(_main.get("_room_round"))
	var scene := str(gate.get("map_id"))
	if _phase == "boot":
		_view = _main.get("_room_combat")
		_wire = _main.get("_room_transport") as Desktop
		if _wire == null or _main.get("net") != null or scene != "lobby" or _view.round_id or Profile.weapon() != "fist":
			_fail("未从无战斗授权的真实侧车大厅进入")
			return
		_wire.received.connect(_packet)
		_view.notice.connect(func(e: Dictionary) -> void:
			if int(e.kind) >= View.Event.CAST:
				_notices.append(e))
		_progress("enter", {"lobby": rid, "sidecar": _wire.get("_sidecar_pid"), "baseline": _baseline}, 70000)
		if not _main.call("enter_from_gate", "city"):
			_fail("涩谷入口拒绝")
		return
	if _phase == "return":
		if scene != "lobby" or rid <= _post_round:
			return
		if _view.round_id or _view.render_tick >= 0 or _view.phase != View.Phase.IDLE or _monster() >= 0 \
				or root.get_node("Content").call("refcount", "map_shibuya") != 0 or _clears != 4 \
				or _raw.is_empty() != _baseline or _raw != _notices or _sent.is_empty() != _baseline:
			_fail("返厅后仍有旧状态、内容引用或重复事件")
			return
		_progress("done", {"round": rid, "sent": _sent, "receipts": _notices, "clears": _clears})
		_shutdown.call_deferred()
		return
	if scene != "city":
		return
	if _baseline:
		_baseline_step(rid)
		return
	if _view.round_id != rid or _view.render_tick < 0:
		return
	if _phase == "enter":
		var level: Node = _main.get("level")
		if not is_instance_valid(level) or level.get_node_or_null("CityGeometry") == null \
				or root.get_node("Content").call("refcount", "map_shibuya") != 1 or _main.get("_room_motion").round_id != (rid if _moving else 0):
			_fail("原图未建好或本轮移动能力不符")
			return
		if _monster() < 0:
			return
		_first_round = rid
		_first_tick = _view.render_tick
		_progress("observe", {"round": rid, "tick": _first_tick, "target": _view.actor_reference(_monster())}, 18000)
	elif _phase == "observe" and _view.render_tick >= _first_tick + 125:
		# 完整经过入场保护期后请求真实恢复。无需假设玩家或怪物每次同步都更换代次。
		_progress("recover")
		if not _wire.resync():
			_fail("同图恢复请求未发出")
	elif _phase == "recover" and rid > _first_round and _monster() >= 0:
		_attack_round = rid
		_attack_tick = _view.render_tick
		_progress("near", {"round": rid, "tick": _attack_tick})
	elif _phase == "near" and _view.render_tick >= _attack_tick + 3:
		if _moving:
			# 只按实际显示的怪物方向转向，移动仍走 Player、预测、量化和服务端碰撞路径。
			var mob := _monster()
			if mob < 0:
				Input.action_release("move_forward")
				return
			var avatar: Node3D = _main.get("player")
			var marker: Label3D = _main.get("_room_people")[mob]
			var diff := marker.global_position - avatar.global_position
			var distance := Vector2(diff.x, diff.z).length()
			var rig: CameraRig = _main.get("cam")
			rig.yaw = atan2(-diff.x, -diff.z)
			# 先在拳距外腾空。托举结束后将镜头对向目标上方，按原飞行方向接近，避免下压触地。
			if _jumped_at < 0 and distance < 10.0:
				Input.action_release("move_forward")
				Input.action_press("jump")
				_jumped_at = _view.render_tick
				return
			if _jumped_at >= 0:
				if _view.render_tick < _jumped_at + 2:
					return
				Input.action_release("jump")
				if _view.render_tick < _jumped_at + 13:
					return
				var angle := atan2(diff.y - 1.05, maxf(distance, 0.1))
				rig.pitch = CameraRig.PITCH_DEFAULT + angle * (CameraRig.PITCH_DEFAULT - CameraRig.PITCH_MIN) / (PI * 0.47)
			if distance > 1.9:
				Input.action_press("move_forward")
				return
			Input.action_release("move_forward")
		var picked := _monster()
		if picked < 0 or not _main.call("_room_combat_allowed"):
			return
		_face(_main.get("_room_people")[picked])
		# 镜头下一帧才到位。
		if _view.render_tick < _attack_tick + 5:
			return
		_target = _view.actor_reference(picked)
		var badge: Label3D = _main.get("_room_people")[picked]
		if not badge.text.begins_with("妖兽 ") or _target.is_empty() or _clears != 2:
			_fail("未取得当前轮已显示的怪物引用")
			return
		_first_render = _view.render_tick
		_progress("key", {"round": rid, "target": _target, "render": _first_render, "key": OS.get_keycode_string(_button)}, 60000)
		_press_action()
		if _view.phase != View.Phase.STAGING:
			_fail("视口按键没有进入主场景暂存")
	elif _phase == "key":
		var badge := _main.get("_room_people").get(int(_target.id)) as Label3D
		if not _removed and is_instance_valid(badge):
			_face(badge)
			# 冷却里和硬直里按的会被回绝，那一下不算错，隔两秒再按。
			if _view.phase == View.Phase.IDLE and _view.render_tick >= _press_tick + 40 and _main.call("_room_combat_allowed"):
				_press_action()
			return
		if _view.phase != View.Phase.IDLE or not _removed or _view.known(int(_target.id)) or badge != null:
			return
		var landed := _raw.filter(func(e: Dictionary) -> bool: return int(e.kind) == View.Event.CAST and e.ok == true)
		if landed.is_empty() or _notices != _raw or int(_raw.back().kind) != View.Event.DEATH or int(_raw.back().id) != int(_target.id) \
				or not _sent.has(int(landed[0].castSeq)):
			_fail("起手、送出序号或回执消费不匹配")
			return
		_progress("killed", {"presses": _pressed, "sent": _sent, "receipts": _raw})
		if not _wire.resync():
			_fail("击杀后重建请求未发送")
	elif _phase == "killed" and rid > _attack_round:
		_post_round = rid
		# 仅在新轮检查旧号是否被本机桥挡住。旧申报不得进入网络，房间另核对真实按键和应有的申报数。
		var expired := {"kind": "claim", "target": _target, "castSeq": _sent[0], "renderTick": _first_render, "hitIndex": 0}
		if _wire.stage_combat(_attack_round, 3, expired) or _view.known(int(_target.id)) or _view.cast_seq:
			_fail("旧轮输入或死亡目标进入恢复轮")
			return
		_kept = [_sent.size(), _raw.size()]
		_progress("quiet", {"round": rid, "old_rejected": true})
		_attack_tick = _view.render_tick
	elif _phase == "quiet" and _view.render_tick >= _attack_tick + 8:
		if [_sent.size(), _raw.size()] != _kept or _monster() >= 0:
			_fail("重放了死亡或输入")
			return
		_progress("return")
		_main.call("_return_to_hall")


func _shutdown() -> void:
	# 立即退出会让场景和延迟释放的材质一起进入引擎清场。先离房、卸载主场景，再给帧末释放和渲染队列独立的收尾时间。
	process_frame.disconnect(_probe)
	_wire.received.disconnect(_packet)
	_wire.leave()
	_wire = null
	_view = null
	_main = null
	unload_current_scene()
	for i in range(12):
		await process_frame
	quit()


func _baseline_step(rid: int) -> void:
	if _view.round_id or _main.get("_room_motion").round_id or _monster() >= 0 or not _sent.is_empty() or not _raw.is_empty():
		_fail("未授权对照出现战斗、移动能力或输入")
		return
	if _phase == "enter":
		var level: Node = _main.get("level")
		if not is_instance_valid(level) or level.get_node_or_null("CityGeometry") == null \
				or root.get_node("Content").call("refcount", "map_shibuya") != 1:
			_fail("对照场景未加载相同静态包")
			return
		_first_round = rid
		_first_tick = _last_tick
		_progress("observe", {"round": rid, "tick": _last_tick}, 18000)
	elif _phase == "observe" and _last_tick >= _first_tick + 125:
		_progress("recover")
		if not _wire.resync():
			_fail("对照第一次恢复请求未发出")
	elif _phase == "recover" and rid > _first_round:
		_attack_round = rid
		_attack_tick = _last_tick
		_progress("near", {"round": rid, "tick": _last_tick})
	elif _phase == "near" and _last_tick >= _attack_tick + 14:
		_progress("recover_again")
		if not _wire.resync():
			_fail("对照第二次恢复请求未发出")
	elif _phase == "recover_again" and rid > _attack_round:
		_post_round = rid
		_attack_tick = _last_tick
		_progress("quiet", {"round": rid})
	elif _phase == "quiet" and _last_tick >= _attack_tick + 8:
		_progress("return")
		_main.call("_return_to_hall")
