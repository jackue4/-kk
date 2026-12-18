extends SceneTree
## 只在工程内加载实际脚本和桌面解包器，不启动侧车、外部网络、本地战斗或存档。网页按同一 JSON 帧头往返。

const View := preload("res://scripts/net_v2/sync.gd")
const Desktop := preload("res://scripts/net_v2/desktop.gd")
const HIGH := 4294967301
const TOP := 9007199254740991
const POS := [0.0, 0.0, 10.0, 0.0, 1.0, 1.0, 10.0, 0.0, 40.0, 2.0, 10.0, 0.0]


class Bridge:
	extends RefCounted
	var busy := false
	var sent: Array[Dictionary] = []

	func stage_combat(round_id: int, sample: int, intent: Dictionary) -> bool:
		if busy:
			return false
		# 保持与 transport.gd 和 desktop.gd 相同的完整精度序列化，避免用字典直传掩盖高位丢失。
		var body := JSON.stringify(intent, "", false, true)
		sent.append({"round": round_id, "sample": sample, "intent": JSON.parse_string(body), "json": body})
		return true


# 模拟两次轮询之间点按，控制显示时机，避免靠睡眠碰运气测试帧边界。
class AsyncBridge:
	extends Bridge
	var late := true

	func wait_for_combat_frame() -> bool:
		return late


var _errors := 0
var _checks := 0
var _events: Array[int] = []
# 真正送出去的起手。转向和松手不算。
var _outs: Array[int] = []
var _view := View.new()
var _bridge := Bridge.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	_checks += 1
	if not ok:
		_errors += 1
		push_error(reason)


func _header(rid: int) -> Dictionary:
	return {"recoveryId": rid, "baselineTick": 20, "selfEntityId": 0, "tickMs": 50, "entityCount": 3,
			"lastReceivedInputSeq": 4, "lastProcessedInputSeq": 4, "combat": true,
			"actors": [{"id": 0, "incarnation": HIGH}, {"id": 1, "incarnation": 2}, {"id": 40, "incarnation": TOP}]}


func _web(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data, "", false, true))


func _desktop(transport: RefCounted, kind: String, header: Dictionary, positions: PackedFloat32Array) -> bool:
	var envelope := JSON.stringify({"kind": kind, "header": header}, "", false, true).to_utf8_buffer()
	var packet := PackedByteArray()
	packet.resize(4)
	packet.encode_u32(0, envelope.size())
	packet.append_array(envelope)
	packet.append_array(positions.to_byte_array())
	return bool(transport.call("_receive", packet))


func _receive(kind: String, header: Dictionary, positions: PackedFloat32Array) -> void:
	if kind == "baseline":
		_check(_view.baseline(header, positions), "侧车基线")
	elif kind == "frame":
		_check(_view.frame(header, positions), "侧车增量")
	else:
		_view.control(kind, header)


func _frame(tick: int, extra := {}, rows := PackedFloat32Array()) -> void:
	var header := {"tick": tick, "recoveryId": _view.round_id, "state": true, "events": []}
	header.merge(extra, true)
	_check(_view.frame(_web(header), rows), "本轮有效帧 %d" % tick)


func _start() -> bool:
	return _view.cast(_bridge, View.CLAP, Vector3.RIGHT)


func _sent(seq: int) -> Dictionary:
	return {"sample": _bridge.sent.back().sample, "inputSeq": seq}


func _cast(seq: int, tick: int, ok: bool) -> Dictionary:
	return {"kind": 4, "id": 0, "incarnation": HIGH, "tick": tick, "castSeq": seq, "skill": View.CLAP, "ok": ok}


func _baseline_and_input() -> void:
	var pc := Desktop.new()
	pc.received.connect(_receive)
	_check(_desktop(pc, "baseline", _header(1), PackedFloat32Array(POS)), "侧车二进制封套")
	_check(_view.actor_reference(40).get("incarnation") == TOP and _view.actor_reference(0).get("incarnation") == HIGH, "高位代次")
	_check(not _start(), "末片未确认不能发送")
	_check(_desktop(pc, "state", {"state": "ready"}, PackedFloat32Array()), "本轮就绪")
	_view.control("applied", {"lastTick": 22})
	_check(not _start(), "未显示不能发送")
	_view.displayed(_bridge)
	_check(_view.render_tick == 22 and not _view.monster(1) and _view.monster(40), "末片时间与角色分池")
	_check(not _view.cast(_bridge, View.HEAT, Vector3.RIGHT), "持续招不能当一次性招发")
	_check(not _view.cast(_bridge, View.CLAP, Vector3.ZERO), "零方向不能占位")
	_bridge.busy = true
	_check(not _start() and _view.result == "busy", "桥忙即时拒绝")
	_bridge.busy = false
	_check(_start() and not _start(), "同帧只暂存一次")
	var first: Dictionary = _bridge.sent.back()
	_check(_view.cast_seq == 0 and int(first.intent.renderTick) == 22, "起手带本次显示步")
	_check(first.intent.size() == 6 and not first.intent.has("target") and not first.intent.has("damage"), "只发技能和朝向，不带目标与结果")
	_view.control("combatRejected", {"recoveryId": 1, "sample": first.sample - 1})
	_check(not _start(), "迟到拒绝不解除当前占位")
	_view.control("combatRejected", {"recoveryId": 1, "sample": first.sample})
	_check(_view.result == "bridge-rejected" and _start(), "侧车异步拒绝后可再次按键")
	_frame(23, {"sentCombat": {"sample": first.sample, "inputSeq": 6}})
	_check(_view.cast_seq == 0 and not _start(), "错采样不得绑定")
	_frame(24, {"sentCombat": _sent(7)})
	_view.control("game:rejected", {"reason": "input-busy"})
	_check(_view.result == "input-busy" and _view.cast_seq == 7 and not _start(), "队列背压，未显示新帧不能再按")
	_view.displayed(_bridge)
	_check(_start(), "拒绝后仅新按键生效")
	_frame(25, {"sentCombat": _sent(9)})
	_frame(26, {"events": [_cast(7, 25, true), _cast(9, 26, false)]})
	_check(_view.result == "cast-rejected" and _view.phase == View.Phase.IDLE, "旧序号不串入，本次起手拒绝")


func _impact(id: int, life: int, kind: int) -> Dictionary:
	return {"kind": kind, "id": id, "incarnation": life, "source": 0, "sourceIncarnation": HIGH,
			"skill": View.CLAP, "castSeq": 11, "claimSeq": 0, "hitIndex": 0, "ok": true, "tick": 36,
			"amount": 3000, "hpAfter": 0}


func _confirmed_contact() -> void:
	_view.displayed(_bridge)
	_check(_start(), "显示最新步后重新起手")
	_frame(27, {"sentCombat": _sent(11)})
	_frame(28, {"events": [_cast(11, 28, true)]})
	_check(_view.result == "cast-confirmed" and _view.phase == View.Phase.IDLE, "一次性招起手即结束占位")
	_view.displayed(_bridge)
	var before := _bridge.sent.size()
	_frame(32, {"state": false, "events": [{"kind": 2, "id": 940}]})
	_view.displayed(_bridge)
	_check(_view.render_tick == 28 and _view.effect_visible(940) and not _view.known(940), "拥塞仅有事件，投射不进选敌池")
	_frame(33)
	_view.displayed(_bridge)
	_frame(34)
	_check(_view.render_tick == 33, "收帧不能代替显示")
	_view.displayed(_bridge)
	_check(_bridge.sent.size() == before, "拳招从不申报命中")
	_events.clear()
	_frame(36, {"events": [{"kind": 1, "id": 40}, _impact(40, TOP, 5), _impact(40, TOP, 6),
			_impact(40, TOP, 7), {"kind": 3, "id": 940}]})
	_check(_events == [5, 6, 7, 3], "同帧移除前消费命中、伤害和死亡")
	_check(not _view.known(40) and not _view.effect_visible(940), "移除和效果终止分别生效")


func _reuse_and_cancel() -> void:
	_events.clear()
	_frame(37, {"actors": [{"id": 40, "incarnation": HIGH + 1}], "events": [_impact(40, TOP, 7)]},
			PackedFloat32Array([40, 3, 10, 0]))
	_check(_events.is_empty() and _view.actor_reference(40).get("incarnation") == HIGH + 1, "同号重生拒绝旧死亡")
	_view.displayed(_bridge)
	_check(_start(), "新代次可另行起手")
	_frame(38, {"sentCombat": _sent(15)})
	_frame(39, {"events": [_cast(15, 39, true)]})
	var before := _bridge.sent.size()
	_frame(45, {"state": false})
	_view.displayed(_bridge)
	_frame(46)
	_view.displayed(_bridge)
	_check(_view.cast(_bridge, View.SWORD, Vector3.FORWARD), "飞剑只发起手")
	_frame(47, {"sentCombat": _sent(17)})
	var sword := _cast(17, 48, true)
	sword.skill = 249
	_frame(48, {"events": [sword]})
	_view.displayed(_bridge)
	_check(_view.result == "cast-confirmed" and _bridge.sent.size() == before + 1, "投射轨迹由服务器推进")
	_check(_start(), "另一起手")
	_frame(49, {"sentCombat": _sent(19)})
	_frame(50, {"events": [_cast(19, 50, true), {"kind": 1, "id": 40}]})
	_view.displayed(_bridge)
	_check(_view.result == "cast-confirmed" and not _view.known(40), "怪物离开不影响本人起手")
	_check(_view.cast(_bridge, View.SWORD, Vector3.RIGHT), "切图前暂存")
	_view.cancel()
	_frame(51, {"sentCombat": _sent(21)})
	_check(_view.phase == View.Phase.IDLE and _view.cast_seq == 0 and _view.render_tick == -1, "切图取消后不绑定迟到序号")
	_view.control("state", {"state": "reconnecting"})
	_check(_view.round_id == 0 and not _view.known(0) and not _start(), "断线清空目标与授权")
	var legacy := _header(2)
	legacy.erase("combat")
	_check(not _view.baseline(_web(legacy), PackedFloat32Array(POS)), "未授权席不启用战斗")
	for invalid in [0, TOP + 1, 1.25, "123"]:
		var bad := _header(2)
		bad.actors[2].incarnation = invalid
		_check(not _view.baseline(_web(bad), PackedFloat32Array(POS)) and not _view.known(0), "无效代次整轮拒绝")
	_check(_view.baseline(_web(_header(3)), PackedFloat32Array(POS)), "网页新轮次")
	_view.control("state", {"state": "ready"})
	_view.displayed(_bridge)
	_check(not _view.frame({"tick": 100, "recoveryId": 1}, PackedFloat32Array()) and _start(), "旧轮次无效")
	_view.control("state", {"state": "synchronizing"})
	_check(_view.round_id == 0 and _view.phase == View.Phase.IDLE, "切图清除占位与代次")


func _labels() -> void:
	# 先挂空节点再挂真实脚本，避免执行完整场景的启动、登录和资源构建。
	var main_script := load("res://scripts/main.gd") as Script
	var avatar_script := load("res://scripts/player.gd") as Script
	if main_script == null or not main_script.can_instantiate() or avatar_script == null or not avatar_script.can_instantiate():
		_check(false, "主工程脚本必须能载入")
		return
	var host := Node3D.new()
	host.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(host)
	host.set_script(main_script)
	# 起手就画满距离会让旁观者误判安全位置，核对等级、前摇和光头推进的边界。
	for lv: int in [1, 45, 90]:
		var k := float(lv - 1) / 89.0
		for skill: int in [View.HEAT, View.RAY]:
			var cap := float(host.call("_room_beam_cap", skill, lv))
			var expected := lerpf(60.0, 120.0, k) if skill == View.RAY else lerpf(32.0, 60.0, k)
			_check(is_equal_approx(cap, expected), "光束按起手等级取射程")
			_check(float(host.call("_room_beam_length", cap, 0.0)) == 8.0, "光束刚起步")
			_check(is_equal_approx(float(host.call("_room_beam_length", cap, 0.05)), 21.0), "光束推进一拍")
			_check(float(host.call("_room_beam_length", cap, 1.0)) == cap, "光束到顶")
	_check(float(host.call("_room_beam_cap", View.BREATH, 90)) == 24.0, "吐息射程不随等级增长")
	# 旁观靠房间的实际长度和时钟，起光时不能直接画满，收光不能因为缺少长度被丢弃。
	var full := 0x80000000 | (450 << 16) | 12000
	_check(bool(host.call("_room_beam_valid", View.RAY, full, false)), "旁观日冕满程")
	_check(not bool(host.call("_room_beam_valid", View.HEAT, full, false)), "热视线不能画成日冕")
	_check(not bool(host.call("_room_beam_valid", View.RAY, 0x80000000 | 801, false)), "旁观起手不能超过八米")
	_check(not bool(host.call("_room_beam_valid", View.RAY, 0, false)), "旧包没有光长不猜等级")
	_check(bool(host.call("_room_beam_valid", View.RAY, 0, true)), "空申报仍能收光")
	var avatar := CharacterBody3D.new()
	host.add_child(avatar)
	avatar.set_script(avatar_script)
	avatar.position.y = 10.0
	host.set("player", avatar)
	host.set("_room_self", 0)
	host.set("_room_round", 7)
	var view: View = host.get("_room_combat")
	var rows := PackedFloat32Array(POS)
	_check(view.baseline(_web(_header(7)), rows), "主场景战斗基线")
	# 恢复时本人私有状态可能晚于地图、账号和可见帧。必须在同轮完整回执后才交还战斗手势。
	for scene in ["city", "tokyo_tower", "sfgate"]:
		host.set("_level_id", scene)
		_check(not host.call("_room_combat_recovered"), "只有战斗基线不能恢复 " + scene)
	host.set("_level_id", "")
	_check(host.call("_room_combat_recovered"), "大厅不等待战斗状态")
	host.set("_level_id", "city")
	view.control("state", {"state": "ready"})
	_check(not host.call("_room_combat_recovered"), "只有就绪不能恢复")
	var receipt := {"recoveryId": 7, "tick": 20, "hp": 98.0, "mp": 30.0, "awake": 14.55, "inherit": ""}
	for bad in [{"recoveryId": 6}, {"tick": 19}, {"hp": INF}, {"mp": null}, {"awake": -1}, {"awaken": "满"}]:
		var row := receipt.duplicate()
		row.merge(bad, true)
		_check(not view.raid_state(row) and not host.call("_room_combat_recovered"), "错误或旧轮回执不解挡")
	_check(view.raid_state(_web(receipt)) and host.call("_room_combat_recovered"), "本人觉醒回执才可恢复")
	_check(not view.raid_state(receipt), "同一步状态不重复提交")
	view.clear()
	_check(host.call("_room_combat_recovered"), "无战斗能力基线不等待")
	_check(view.baseline(_web(_header(7)), rows) and not host.call("_room_combat_recovered"), "新基线清本人确认")
	_check(view.raid_state({"recoveryId": 7, "tick": 21, "hp": 0, "mp": 0, "result": "dead"}) and host.call("_room_combat_recovered") and not view.known(0), "陨落恢复结算不恢复出招")
	_check(view.baseline(_web(_header(7)), rows) and view.raid_state({"recoveryId": 7, "tick": 21, "hp": 100, "mp": 1}), "空槽且未觉醒允许恢复")
	host.set("_level_id", "")
	host.call("_update_room_people", rows)
	var badges: Dictionary = host.get("_room_people")
	_check(badges[1].text == "道友 1" and badges[40].text == "妖兽 40", "授权席按类型标识")
	# 真实房间事件不进本地扣血流程。范围命中只震一次，旧生命、旁观者和零伤害都不能占飘字预算。
	var camera := CameraRig.new()
	host.set("cam", camera)
	view.notice.connect(Callable(host, "_room_combat_notice"))
	var clock := Engine.time_scale
	var mp := float(avatar.get("mp"))
	var hit := _impact(40, TOP, 6)
	hit.skill = View.BLITZ
	hit.hitIndex = 8
	hit.hpAfter = 12
	for patch: Dictionary in [{"sourceIncarnation": 7}, {"source": 1}, {"amount": 0}, {"incarnation": 3}]:
		var wrong := hit.duplicate()
		wrong.merge(patch, true)
		view.call("_event", wrong)
	_check(host.get("_room_pop_count") == 0 and camera.get("_trauma") == 0.0, "旧代与他人伤害不抢本人反馈")
	for i in range(10):
		hit.hpAfter = 12 - i
		view.call("_event", hit)
	_check(host.get("_room_pop_count") == 8 and badges[40].text.ends_with("3.0"), "同帧超预算仍更新血量标签")
	_check(is_equal_approx(float(camera.get("_trauma")), 0.4), "同段镜头只震一次")
	# 砸地有自己的编号。它只更新血量和飘字，不能震出一剑开天门。
	var slam := hit.duplicate()
	slam.merge({"skill": View.SLAM, "hitIndex": 0, "castSeq": 0x80000000 + 36, "hpAfter": 2}, true)
	# 上面已用完本帧飘字预算，先清零，不然两条都在到镜头之前就返回了。
	host.set("_room_pop_count", 0)
	view.call("_event", slam)
	_check(is_equal_approx(float(camera.get("_trauma")), 0.4) and badges[40].text.ends_with("2.0"), "砸地不播开天门的震屏")
	slam.skill = View.GATE
	slam.castSeq = 12
	view.call("_event", slam)
	_check(float(camera.get("_trauma")) > 0.9, "真正的开天门照常震屏")
	# 觉醒槽和剩余时间只照房间下发的写，旧轮次的不算。
	host.call("_room_awaken_state", {"recoveryId": 6, "awaken": 80.0})
	_check(host.get("_room_awake") == false, "旧轮次的觉醒状态不受理")
	host.call("_room_peer_awaken", {"rows": [{"id": 1, "incarnation": 2, "kind": "player", "alive": true, "awake": true},
			{"id": 2, "incarnation": 3, "kind": "player", "alive": true}]})
	_check(host.get("_room_peer_awake") == {1: 2}, "旁人只记正在觉醒的那几个")
	_check(Engine.time_scale == clock and float(avatar.get("mp")) == mp, "表现不回灵且不改全局时钟")
	# 此处故意不进树，_ready 没有把相机挂到支架上，须显式释放。
	camera.cam.free()
	camera.free()
	var removed := _web({"recoveryId": 7, "tick": 22, "state": true, "events": [{"kind": 1, "id": 40}]})
	host.call("_room_packet", "frame", removed, PackedFloat32Array())
	_check(not badges.has(40), "移除后无可选目标")
	host.call("_clear_room_people")
	host.free()


func _held_keys() -> void:
	# 没有真实起手号时立即抬键，也只能在收到本轮送出序号后按显示步发一次。
	for skill: int in [View.HEAT, View.BREATH, View.RAY, View.QI, View.QI_AWAKE, View.DRAGON_E, View.DRAGON_E + 4, View.MIRROR_E, View.MIRROR_E + 4]:
		_check(_view.baseline(_header(12), PackedFloat32Array(POS)), "持续动作基线")
		_view.control("state", {"state": "ready"})
		_view.displayed(_bridge)
		# 驭龙觉醒槽必须从本人真实上座回执取得，未确认时拒绝，随后保留完整松手与中断检查。
		if skill == View.DRAGON_E + 4:
			_check(_view.hold(_bridge, skill, Vector3.RIGHT) == 0, "未上座不允许觉醒龙息")
			_check(_view.raid_state({"recoveryId": 12, "tick": 20, "hp": 100, "mp": 12, "inherit": "hualong",
					"awake": 10.0, "forced": {"active": true, "air": true, "start": 20, "x": 1, "y": 2, "z": 3},
					"ride": {"phase": "ready", "yaw": 0.0, "pitch": 0.0}}), "驭龙实席资格")
		var n := _bridge.sent.size()
		_check(_view.hold(_bridge, View.CLAP, Vector3.RIGHT) == 0, "普通动作不能借用持续入口")
		var sample := _view.hold(_bridge, skill, Vector3.RIGHT)
		_check(sample > 0 and _view.release_hold(12, sample), "点按先于实际送出号")
		_view.displayed(_bridge)
		_check(_bridge.sent.size() == n + 1 and not _view.release_hold(12, sample), "还未送出不猜起手或重复")
		_frame(21, {"sentCombat": _sent(9)})
		_view.displayed(_bridge)
		_view.displayed(_bridge)
		var data: Dictionary = _bridge.sent.back().intent
		_check(_bridge.sent.size() == n + 2 and data.size() == 3 and data.kind == "release" and data.castSeq == 9 and data.renderTick == 21, "仅一次松手且无时长或结果")
		_frame(22, {"sentCombat": _sent(10)})
		_view.displayed(_bridge)
		_check(_view.phase == View.Phase.IDLE and _view.result == "release-sent", "送出不等于技能生效")
		var next := _view.hold(_bridge, skill, Vector3.RIGHT)
		var ok := _cast(11, 24, true)
		ok.skill = skill
		_frame(23, {"sentCombat": _sent(11)})
		_frame(24, {"events": [ok]})
		_frame(59)
		_view.displayed(_bridge)
		_check(_view.phase == View.Phase.HELD and not _view.release_hold(11, next) and not _view.release_hold(12, sample), "持续按住不被旧轮或旧键释放")
		_check(_view.release_hold(12, next), "只认当前采样")
		_view.cancel()
		_view.displayed(_bridge)
		_check(_bridge.sent.size() == n + 3 and not _view.release_hold(12, next), "取消清空松手")
		var denied := _view.hold(_bridge, skill, Vector3.RIGHT)
		ok.ok = false
		ok.castSeq = 12
		ok.tick = 61
		_frame(60, {"sentCombat": _sent(12)})
		_frame(61, {"events": [ok]})
		_check(not _view.release_hold(12, denied) and _view.result == "cast-rejected", "拒绝后不能松手")
		_check(_view.baseline(_header(13), PackedFloat32Array(POS)) and not _view.release_hold(12, denied), "基线重建丢弃旧输入")


# 按住期间的朝向刷新：另占发送号，但松手仍引用最初那次起手。桥忙或被拒只丢这一次，不作废整段按住。
func _aiming() -> void:
	_outs.clear()
	_check(_view.baseline(_header(31), PackedFloat32Array(POS)), "持续瞄准基线")
	_view.control("state", {"state": "ready"})
	_view.displayed(_bridge)
	var sample := _view.hold(_bridge, View.HEAT, Vector3.RIGHT)
	_check(not _view.aim(_bridge, sample, Vector3.BACK), "起手未确认不能改朝向")
	var event := _cast(11, 22, true)
	event.skill = View.HEAT
	_frame(21, {"sentCombat": _sent(11)})
	_frame(22, {"events": [event]})
	_check(not _view.aim(_bridge, sample, Vector3.BACK), "未显示本步不能报朝向")
	_view.displayed(_bridge)
	var n := _bridge.sent.size()
	_bridge.busy = true
	_check(not _view.aim(_bridge, sample, Vector3.BACK) and _view.phase == View.Phase.HELD, "桥忙不作废按住")
	_bridge.busy = false
	_check(not _view.aim(_bridge, sample + 1, Vector3.BACK) and not _view.aim(_bridge, sample, Vector3.ZERO), "旧键与零方向不受理")
	_check(_view.aim(_bridge, sample, Vector3.BACK) and not _view.aim(_bridge, sample, Vector3.BACK), "一次只占一个发送位")
	var intent: Dictionary = _bridge.sent.back().intent
	_check(_bridge.sent.size() == n + 1 and intent.kind == "cast" and int(intent.skill) == View.HEAT and is_equal_approx(float(intent.dz), 1.0) \
			and not intent.has("target"), "刷新沿用起手报文")
	_view.control("combatRejected", {"recoveryId": 31, "sample": _bridge.sent.back().sample})
	_check(_view.phase == View.Phase.HELD and _view.aim(_bridge, sample, Vector3.LEFT), "侧车拒绝后仍可再报")
	_check(_view.release_hold(31, sample), "刷新途中松手")
	_view.displayed(_bridge)
	_check(_bridge.sent.size() == n + 2, "刷新未送出前先不松手")
	_frame(23, {"sentCombat": _sent(13)})
	_view.displayed(_bridge)
	var data: Dictionary = _bridge.sent.back().intent
	_check(_bridge.sent.size() == n + 3 and data.kind == "release" and data.castSeq == 11 and _view.cast_seq == 11, "松手仍引用最初起手")
	_check(_outs == [View.HEAT], "走位只认起手那一包")


# 剑气状态里每按一下都是完整的按下与松手，各有自己的起手号，不沿用第一下的。其余三招一次按键就走完。
func _sword() -> void:
	_check(_view.baseline(_header(41), PackedFloat32Array(POS)), "剑招基线")
	_view.control("state", {"state": "ready"})
	_view.displayed(_bridge)
	_check(not _view.cast(_bridge, View.QI, Vector3.RIGHT), "剑气不能当一次性招发")
	var tick := 21
	for seq: int in [11, 21]:
		var sample := _view.hold(_bridge, View.QI, Vector3.RIGHT)
		_check(sample > 0, "剑气按下")
		_frame(tick, {"sentCombat": _sent(seq)})
		var event := _cast(seq, tick + 1, true)
		event.skill = View.QI
		_frame(tick + 1, {"events": [event]})
		_view.displayed(_bridge)
		_check(_view.hold(_bridge, View.QI, Vector3.RIGHT) == 0 and _view.phase == View.Phase.HELD, "没松手不能再按一下")
		_check(_view.aim(_bridge, sample, Vector3.BACK), "按住期间可以转向")
		_frame(tick + 2, {"sentCombat": _sent(seq + 1)})
		_check(_view.release_hold(41, sample), "剑气松手")
		_view.displayed(_bridge)
		var data: Dictionary = _bridge.sent.back().intent
		_check(data.kind == "release" and int(data.castSeq) == seq, "松手引用本次按下的号")
		_frame(tick + 3, {"sentCombat": _sent(seq + 2)})
		_view.displayed(_bridge)
		tick += 4
	for skill: int in [View.SHIELD, View.DROP, View.SEA]:
		_check(_view.hold(_bridge, skill, Vector3.RIGHT) == 0, "单次剑招不占按住位")
		_check(_view.cast(_bridge, skill, Vector3.RIGHT) and not _bridge.sent.back().intent.has("target"), "剑招只发方向，不带目标")
		_view.cancel()
		_view.displayed(_bridge)


# 普攻送出去就腾出发送位，觉醒招只认回执。客户端从不上报觉醒招、后几段普攻和砸地的编号。
func _taps() -> void:
	_check(View.ATTACK_FIST == 259 and View.ATTACK_SWORD == 267 and View.AWAKEN == 275 and View.SLAM == 276, "编号与 cast_input.ts 一致")
	_check(_view.baseline(_header(51), PackedFloat32Array(POS)), "普攻基线")
	_view.control("state", {"state": "ready"})
	_view.displayed(_bridge)
	for skill: int in [View.RAY, View.FLURRY, View.BOOM, View.SUN, View.DOMAIN, View.RIFT, View.GATE, View.ATTACK_FIST + 1, View.ATTACK_SWORD + 4, View.SLAM]:
		_check(not _view.cast(_bridge, skill, Vector3.RIGHT) and not _view.attack(_bridge, skill, Vector3.RIGHT), "不能上报 %d" % skill)
	_check(_view.attack(_bridge, View.ATTACK_FIST, Vector3.RIGHT) and not _view.attack(_bridge, View.ATTACK_FIST, Vector3.RIGHT), "普攻同帧只占一个发送位")
	_frame(21, {"sentCombat": _sent(11)})
	_check(_view.phase == View.Phase.IDLE and _view.result == "attack-sent" and _outs.back() == View.ATTACK_FIST, "普攻送出即空出来")
	_view.displayed(_bridge)
	_check(_view.attack(_bridge, View.ATTACK_FIST, Vector3.RIGHT), "不等回执就能接着点")
	_frame(22, {"sentCombat": _sent(12)})
	_view.displayed(_bridge)
	# 早按的技能房间留着没回执，换一颗键再按以新的为准，旧的回执晚到也不影响。
	_check(_view.cast(_bridge, View.BLITZ, Vector3.RIGHT), "先按一颗")
	_frame(23, {"sentCombat": _sent(13)})
	_view.displayed(_bridge)
	_check(_view.cast(_bridge, View.CLAP, Vector3.RIGHT), "等回执时可以换一颗")
	_frame(24, {"sentCombat": _sent(14)})
	var old := _cast(13, 25, false)
	old.skill = View.BLITZ
	var ok := _cast(14, 25, true)
	ok.skill = View.SUN
	_frame(25, {"events": [old, ok]})
	_check(_view.phase == View.Phase.IDLE and _view.result == "cast-confirmed", "觉醒中同一颗键的回执是觉醒那一招")
	_view.displayed(_bridge)
	# 觉醒中按住 E 放出射线，报朝向改用射线的编号。按住 Q 放出音爆，一次放完就不再等松手。
	var sample := _view.hold(_bridge, View.HEAT, Vector3.RIGHT)
	_frame(26, {"sentCombat": _sent(15)})
	var ray := _cast(15, 27, true)
	ray.skill = View.RAY
	_frame(27, {"events": [ray]})
	_view.displayed(_bridge)
	_check(_view.phase == View.Phase.HELD and _view.aim(_bridge, sample, Vector3.BACK) and int(_bridge.sent.back().intent.skill) == View.RAY, "按住的是射线")
	_frame(28, {"sentCombat": _sent(16)})
	_view.displayed(_bridge)
	_check(_view.attack(_bridge, View.ATTACK_FIST, Vector3.RIGHT) and _view.cast_seq == 15, "按住时点攻击不动起手号")
	_frame(29, {"sentCombat": _sent(17)})
	_check(_view.phase == View.Phase.HELD and _view.release_hold(51, sample), "送出后仍按着")
	_view.displayed(_bridge)
	_check(int(_bridge.sent.back().intent.castSeq) == 15, "松手仍引用最初起手")
	_frame(30, {"sentCombat": _sent(18)})
	_view.displayed(_bridge)
	_check(_view.hold(_bridge, View.BREATH, Vector3.RIGHT) > 0, "觉醒中按 Q")
	_frame(31, {"sentCombat": _sent(19)})
	var boom := _cast(19, 32, true)
	boom.skill = View.BOOM
	_frame(32, {"events": [boom]})
	_check(_view.phase == View.Phase.IDLE, "音爆不占按住位")
	_view.displayed(_bridge)
	_check(_view.cast(_bridge, View.AWAKEN, Vector3.RIGHT), "觉醒键")
	_frame(33, {"sentCombat": _sent(20)})
	var denied := _cast(20, 34, false)
	denied.skill = View.AWAKEN
	_frame(34, {"events": [denied]})
	_check(_view.result == "cast-rejected", "槽没满由房间拒绝")


func _focus_keys() -> void:
	for key: int in [View.GATHER_KEY, View.GUARD_KEY]:
		_check(_view.baseline(_header(13), PackedFloat32Array(POS)), "聚气护体新基线")
		_view.control("state", {"state": "ready"})
		_view.displayed(_bridge)
		var life := {"recoveryId": 13, "hp": 100.0, "mp": 90.0, "tick": 20}
		_check(_view.raid_state(life) and _view.hold(_bridge, key, Vector3.RIGHT) == 0, "未声明能力的旧服不发新按键")
		life.merge({"tick": 21, "focus": "idle"}, true)
		_check(_view.raid_state(life) and not _view.cast(_bridge, key, Vector3.RIGHT), "持续动作不能借点按发出")
		var sample := _view.hold(_bridge, key, Vector3.RIGHT)
		_check(sample > 0 and _bridge.sent.back().intent.skill == key and not _bridge.sent.back().intent.has("target"), "聚气护体只报无目标按键")
		_frame(22, {"sentCombat": _sent(9)})
		life.merge({"tick": 22, "focusSeq": 8}, true)
		_check(_view.raid_state(life) and _view.phase == View.Phase.SENT, "旧空闲状态不能收回本次起手")
		life.merge({"tick": 23, "focusSeq": 9, "focus": "guard" if key == View.GUARD_KEY else "gather"}, true)
		_check(_view.raid_state(life) and _view.phase == View.Phase.HELD, "按住由同号本人状态确认")
		_frame(70)
		_check(_view.phase == View.Phase.HELD and not _view.release_hold(12, sample), "超出普通招式回执等待不丢起手号")
		life.merge({"tick": 70, "focus": "gather"}, true)
		_check(_view.raid_state(life) and _view.focus == "gather" and _view.release_hold(13, sample), "转聚气沿用御的松手号")
		_bridge.busy = true
		_view.displayed(_bridge)
		_bridge.busy = false
		life.tick = 71
		_check(_view.raid_state(life), "桥忙后仍按本人结果收回原动作")
		_view.displayed(_bridge)
		_check(_bridge.sent.back().intent.kind == "release" and _bridge.sent.back().intent.castSeq == 9, "只补发原号松手")
		_frame(72, {"sentCombat": _sent(10)})
		life.merge({"tick": 72, "focus": "idle"}, true)
		_check(_view.raid_state(life) and _view.phase == View.Phase.IDLE and _view.focus == "idle", "按住结束归还输入")
		_view.displayed(_bridge)
		sample = _view.hold(_bridge, key, Vector3.RIGHT)
		_check(sample > 0 and _view.release_hold(13, sample), "早松手不猜测序号")
		_frame(73, {"sentCombat": _sent(11)})
		_view.displayed(_bridge)
		_check(_bridge.sent.back().intent.kind == "release" and _bridge.sent.back().intent.castSeq == 11, "早松手使用新号")
		_view.clear()
		_check(_view.focus == "" and not _view.release_hold(13, sample), "换轮撤销全部旧号")


# 先只到帧头，重现按键比 displayed 早一个画面。跨代、取消和设备松开都不应重放。
func _focus_gap() -> void:
	for key: int in [View.GUARD_KEY, View.GATHER_KEY]:
		for action: String in ["ok", "release", "lost", "cancel", "disconnect", "expire", "busy", "other"]:
			_check(_view.baseline(_header(14), PackedFloat32Array(POS)), "等待首按的基线")
			_view.control("state", {"state": "ready"})
			_view.displayed(_bridge)
			_view.control("applied", {"lastTick": 21})
			_check(_view.raid_state({"recoveryId": 14, "tick": 21, "hp": 100, "mp": 90, "focus": "idle"}), "等待首按的本人状态")
			var count := _bridge.sent.size()
			var keep := _view.focus_press(_bridge, key, Vector3.RIGHT, 0.25)
			_check(keep == View.FOCUS_PENDING and _view.focus_press(_bridge, key, Vector3.RIGHT, 0.25) == 0 and _bridge.sent.size() == count, "过期显示步不占发送号、不重复缓冲")
			match action:
				"release":
					_check(not _view.release_hold(13, keep) and _view.release_hold(14, keep), "抬键撤销本轮缓冲")
				"cancel":
					_view.cancel()
				"disconnect":
					_view.control("state", {"state": "offline"})
				"busy":
					_bridge.busy = true
			_view.displayed(_bridge)
			if action == "other":
				_check(_view.attack(_bridge, View.ATTACK_FIST, Vector3.LEFT), "其它起手优先")
				count += 1
			var sent := _view.focus_resume(_bridge, Vector3.LEFT, 0.26 if action == "expire" else 0.016, action != "lost")
			_bridge.busy = false
			if action == "ok":
				count += 1
				_check(sent == 1 and _bridge.sent.back().intent.renderTick == 21 and _bridge.sent.back().intent.skill == key, "按住时按最新画面取样一次")
			else:
				_check(sent == 0, "失效不得补发 " + action)
			_check(_view.focus_resume(_bridge, Vector3.LEFT, 0.016, true) == 0 and _bridge.sent.size() == count, "缓冲只可消费一次")
			_view.clear()


# 升级能力和本人同代标记均须真实成立，普通命中序号与错代回执不能被识别为派生。
func _direction_keys() -> void:
	# 最新显示步已经可用，但巡航末样仍待发。御必须和实际转空一起上报。
	_check(_view.baseline(_header(16), PackedFloat32Array(POS)), "巡航转空基线")
	_view.control("state", {"state": "ready"})
	_view.displayed(_bridge)
	_check(_view.raid_state({"recoveryId": 16, "tick": 20, "hp": 100, "mp": 90, "focus": "idle"}), "巡航转空本人状态")
	var count := _bridge.sent.size()
	_check(_view.focus_press(_bridge, View.GUARD_KEY, Vector3.RIGHT, 0.25, true) == View.FOCUS_PENDING, "人形首步之前不送御")
	_check(_view.focus_resume(_bridge, Vector3.RIGHT, 0.05, true, true) == View.FOCUS_PENDING and _bridge.sent.size() == count, "等待时不占技能号")
	_check(_view.focus_resume(_bridge, Vector3.RIGHT, 0.016, true, false) == 1 and _bridge.sent.size() == count + 1, "切态后只发一次御")
	_view.clear()
	for key: int in [View.ATTACK_FIST, View.ATTACK_SWORD]:
		# 远距冲刺只有首段可见，不能抢占其它段位、真人受击或错误代次。
		for stage in range(8):
			var dash := {"id": 0, "source": 0, "kind": View.Event.HIT, "incarnation": HIGH, "sourceIncarnation": HIGH,
					"skill": key + stage, "castSeq": 8, "claimSeq": 0, "hitIndex": 0x5679, "ok": false}
			_check(View.melee_branch(dash) == ("dash" if stage % 4 == 0 else ""), "远距首段限定")
			# 瞬身只提示服务端确认的一次反击，不能伪造真实命中或连段。
			_check(View.melee_branch(dash.merged({"hitIndex": 105}, true)) == ("counter" if stage % 4 == 0 else ""), "瞬身首段限定")
			_check(View.melee_branch(dash.merged({"hitIndex": 105, "ok": true}, true)) == "", "实伤不触发瞬身")
			# 追踏和瞬身不能共用一个保留值，也不能污染普通第二段。
			_check(View.melee_branch(dash.merged({"hitIndex": 103}, true)) == ("stomp" if stage % 4 == 0 else ""), "追踏首段限定")
			# 空中前三段与方向终结互斥，只有自指同代能读取这些保留值。
			# 三个蓄力方向仍只允许同代第四段自指，紧邻的未分配编号继续拒绝。
			for tag: int in [119, 117, 115, 113, 111, 109, 107]:
				var want := ""
				if tag == 119 and stage % 4 < 3:
					want = "j" + str(stage % 4 + 1)
				elif stage % 4 == 3 and tag != 119:
					want = {117: "fin_fwd", 115: "fin_up", 113: "fin_down", 111: "sm_fwd", 109: "sm_up", 107: "sm_down"}[tag]
				_check(View.melee_branch(dash.merged({"hitIndex": tag}, true)) == want, "追身段位限定")
				_check(View.melee_branch(dash.merged({"hitIndex": tag, "source": 1}, true)) == "", "空中连击不能借别人的命中")
			for bad: Dictionary in [{"id": 1}, {"ok": true}, {"claimSeq": 2}, {"hitIndex": 101}, {"sourceIncarnation": 1}]:
				_check(View.melee_branch(dash.merged(bad, true)) == "", "冲刺不借用命中")
		for stick: String in ["up", "down", "left", "right", ""]:
			for legacy: bool in [false, true]:
				_check(_view.baseline(_header(15), PackedFloat32Array(POS)), "派生新基线")
				_view.control("state", {"state": "ready"})
				_view.displayed(_bridge)
				if not legacy:
					_check(_view.raid_state({"recoveryId": 15, "tick": 20, "hp": 100, "mp": 90, "focus": "idle"}), "派生能力已送达")
				var expected := key
				if not legacy and stick != "":
					# 与协议号逐项核对，不能让客户端和服务端同时把左右编码反了。
					expected = ({"up": 280, "down": 281, "left": 284, "right": 285}[stick] as int) + (2 if key == View.ATTACK_SWORD else 0)
				_check(_view.attack(_bridge, key, Vector3.RIGHT, stick) and _bridge.sent.back().intent.skill == expected and not _bridge.sent.back().intent.has("target"), "方向只上报无目标按键")
				_frame(21, {"sentCombat": _sent(9)})
				_check(_view.phase == View.Phase.IDLE and _outs.back() == expected, "方向沿用普攻发送回执")
				if legacy or stick == "":
					continue
				var h := {"id": 0, "source": 0, "kind": View.Event.HIT, "incarnation": HIGH, "sourceIncarnation": HIGH,
						"skill": key + 2, "castSeq": 9, "claimSeq": 0, "hitIndex": {"up": 129, "down": 127, "left": 125, "right": 123}[stick], "ok": false}
				for bad: Dictionary in [{"id": 1}, {"skill": key}, {"ok": true}, {"claimSeq": 2}, {"hitIndex": 3}, {"sourceIncarnation": 1}]:
					_check(View.melee_branch(h.merged(bad, true)) == "", "错误视向不能开派生")
				_view.call("_event", _web(h))
				_check(_view.confirmed_branch({"castSeq": 8, "skill": key + 2}) == "" and _view.confirmed_branch({"castSeq": 9, "skill": key + 3}) == "", "迟到或错段不能取走派生")
				_check(_view.confirmed_branch(h) == stick and _view.confirmed_branch(h) == "", "同号同段派生只取一次")
	_view.clear()


# 真实输入序号加本轮目标引用缺一不可。收招、重连和跨代都要拒绝旧的追身状态。
# 原边沿、方向和抬键共用发送槽，不能拿方向的序号代替攻键，也不能在收齐本人能力之前发新版上行。
# 同轮受击回执才放行御，擒拿只开连点和方向，不承接旧轮或冲突轨道。
func _grip() -> void:
	for action: String in ["grab", "hurt", "toss"]:
		_check(_view.baseline(_header(19), PackedFloat32Array(POS)), "擒拿基线")
		_view.control("state", {"state": "ready"})
		_view.displayed(_bridge)
		var force := {"active": true, "air": true, "start": 20, "x": 0, "y": 10, "z": 0}
		force[action] = true if action == "hurt" else 0
		var state := {"recoveryId": 19, "tick": 20, "hp": 99, "mp": 80, "burst": 1.08, "forced": force}
		_check(_view.raid_state(_web(state)) and _view.grip_start == 20, "同轮轨道确认")
		_check(_view.burst_ready == (action != "toss"), "不能借主动抡摔挣脱")
		if action == "toss":
			_view.grip_displayed(_bridge, Vector3.RIGHT, false)
			_check(_bridge.sent.back().intent.skill == View.M1_CHANGE and _bridge.sent.back().intent.dx == 1.0, "甩出只传方向")
		else:
			_check(_view.grip_press(_bridge, View.ATTACK_FIST, Vector3.RIGHT) == (action == "grab"), "只有被擒允许点攻")
			if action == "hurt":
				_check(_view.grip_press(_bridge, View.GUARD_KEY, Vector3.RIGHT), "挨打时只发御键")
		_view.cancel()
		for invalid: Dictionary in [{"burst": 3}, {"burst": "1"}, {"ride": {}}, {"brawl": {}}, {"forced": force.merged({"stomp": 0})}]:
			state.tick += 1
			_check(_view.raid_state(_web(state.merged(invalid, true))) and _view.grip_start == -1, "无效罡气或冲突状态不可用")
		_view.clear()
		_check(_view.grip_start == -1 and not _view.burst_ready, "换轮清空受控按键")


func _melee_hold() -> void:
	for key: int in [View.ATTACK_FIST, View.ATTACK_SWORD]:
		for stick: String in ["", "up", "down", "left", "right"]:
			_check(_view.baseline(_header(19), PackedFloat32Array(POS)), "蓄重基线")
			_view.control("state", {"state": "ready"})
			_view.displayed(_bridge)
			_check(_view.melee_press(_bridge, key, Vector3.RIGHT, stick) == 0, "未声明能力不能发握键")
			_check(_view.raid_state({"recoveryId": 19, "tick": 20, "hp": 100, "mp": 80, "focus": "idle", "m1": true}), "同轮确认攻键")
			var sample := _view.melee_press(_bridge, key, Vector3.RIGHT, stick)
			var code := (342 if key == View.ATTACK_FIST else 347) + ["", "up", "down", "left", "right"].find(stick)
			_check(sample > 0 and int(_bridge.sent.back().intent.skill) == code, "握键只报兵器与方向")
			_frame(21, {"sentCombat": _sent(12)})
			_check(_view.phase == View.Phase.HELD, "等待远处不依赖首段回执")
			_check(not _view.release_hold(18, sample), "旧轮不能松掉当前握键")
			_view.melee_direction(sample, "down" if stick == "up" else "up")
			_check(_view.release_hold(19, sample), "松开当前握键")
			_view.displayed(_bridge)
			_check(_bridge.sent.back().intent.get("skill") == (354 if stick == "up" else 353), "抬键方向先采样")
			_frame(22, {"sentCombat": _sent(13)})
			_view.displayed(_bridge)
			_check(_bridge.sent.back().intent.get("castSeq") == 12, "松手引用起手号")
			_frame(23, {"sentCombat": _sent(14)})
			_check(_view.phase == View.Phase.IDLE and not _view.release_hold(19, sample), "抬键不重复")
			_check(_view.raid_state({"recoveryId": 19, "tick": 26, "hp": 100, "mp": 80, "focus": "idle", "m1": {"seq": 12, "start": 25, "k": 0.5}}) and _view.charging == 12, "真实同轮进度")
			_check(_view.raid_state({"recoveryId": 19, "tick": 27, "hp": 100, "mp": 80, "focus": "idle", "m1": {"seq": 12, "start": 25, "k": 1.5}}) and not _view.has_melee_hold, "非法进度不开放能力")
			_view.cancel()
			_check(_view.charging == 0 and not _view.has_melee_hold, "新轮无旧势")


func _pursuit() -> void:
	var row := {"seq": 7, "id": 40, "incarnation": TOP, "start": 22}
	for bad: Dictionary in [{}, {"seq": 8}, {"id": 1, "incarnation": 2}, {"incarnation": TOP - 1}, {"start": 35}, {"start": 0}]:
		_check(_view.baseline(_header(18), PackedFloat32Array(POS)), "追身基线")
		_view.control("state", {"state": "ready"})
		_view.displayed(_bridge)
		_check(_view.attack(_bridge, View.ATTACK_FIST, Vector3.RIGHT), "追身只需普通攻键")
		_frame(21, {"sentCombat": _sent(7)})
		var msg := {"recoveryId": 18, "tick": 84 if bad.get("start") == 0 else 23, "hp": 100, "mp": 80,
				"pursuit": row.merged(bad, true)}
		_check(_view.raid_state(_web(msg)), "追身本人状态")
		if not bad.is_empty():
			_check(_view.pursuit_seq == 0, "拒绝过期、未知或错误追身目标")
			continue
		_check(_view.pursuit_seq == 7 and _view.pursuit_id == 40 and _view.pursuit_birth == TOP and is_equal_approx(_view.pursuit_age, 0.05), "追身保持大整数")
		_check(not _view.raid_state(msg.merged({"tick": 22}, true)) and _view.pursuit_seq == 7, "乱序状态不终止追身")
		_frame(24, {"events": [_cast(7, 24, true).merged({"skill": View.ATTACK_FIST}, true)]})
		_check(_view.raid_state(msg.merged({"tick": 25}, true)) and _view.pursuit_seq == 0, "出手后迟到的追身不能重启")
		_check(_view.baseline(_header(19), PackedFloat32Array(POS)), "重连追身基线")
		_check(_view.raid_state(msg.merged({"recoveryId": 19}, true)) and _view.pursuit_seq == 0, "新轮不续接旧追身")
	_view.clear()


func _delayed_display() -> void:
	var b := AsyncBridge.new()
	for mode in ["quick", "busy", "focus", "lost", "timeout", "reload", "down", "missed", "cancel"]:
		_check(_view.baseline(_header(61), PackedFloat32Array(POS)), "显示间隙基线")
		_view.control("state", {"state": "ready"})
		_view.life_state({"recoveryId": 61, "tick": 20, "hp": 100, "focus": "idle"})
		_view.displayed(b)
		b.sent.clear()
		b.late = true
		b.busy = mode == "busy"
		var id := _view.hold(b, View.GUARD_KEY if mode == "focus" else View.HEAT, Vector3.RIGHT)
		_check(id > 0 and b.sent.is_empty() and _view.phase == View.Phase.WAIT_DISPLAY, "晚到按键只留方向 " + mode)
		_check(not _view.attack(b, View.ATTACK_FIST, Vector3.RIGHT), "不覆盖已有输入 " + mode)
		_view.displayed(b)
		_check(b.sent.is_empty(), "同一显示步不提前发 " + mode)
		match mode:
			"quick", "focus":
				_check(_view.release_hold(61, id), "快速抬键 " + mode)
			"timeout":
				_view._press_deadline = 0
			"reload":
				_check(_view.baseline(_header(62), PackedFloat32Array(POS)), "重连取消未取样输入")
				_view.control("state", {"state": "ready"})
			"down":
				_view.life_state({"recoveryId": 61, "tick": 21, "hp": 0})
			"cancel":
				_view.cancel()
		b.late = false
		_frame(24 if mode == "missed" else 21)
		_view.displayed(b, mode != "lost")
		if mode == "quick":
			_check(b.sent.size() == 1 and b.sent[0].intent.renderTick == 21 and b.sent[0].sample == id, "首个新显示步才生成意图")
			_frame(22, {"sentCombat": {"sample": id, "inputSeq": 9}})
			_view.displayed(b)
			_check(b.sent.size() == 2 and b.sent.back().intent.kind == "release" and b.sent.back().intent.castSeq == 9, "快速点按只释放真实起手")
		else:
			b.busy = false
			_view.displayed(b)
			_check(b.sent.is_empty() and _view.phase == View.Phase.IDLE, "取消或桥忙不补发 " + mode)
			if mode == "focus":
				var replacement := _view.hold(b, View.GUARD_KEY, Vector3.RIGHT)
				_check(replacement > id and not _view.release_hold(61, id), "旧抬键不能释放新护体")
	_view.clear()


func _late_aim() -> void:
	# 射线首按已被确认。迟到的方向只留最后一个，抬键之后不能继续上报瞄准。
	var b := AsyncBridge.new()
	b.late = false
	_check(_view.baseline(_header(71), PackedFloat32Array(POS)), "侧车转向基线")
	_view.control("state", {"state": "ready"})
	_view.displayed(b)
	var id := _view.hold(b, View.HEAT, Vector3.RIGHT)
	_frame(21, {"sentCombat": {"sample": id, "inputSeq": 10}})
	_frame(22, {"events": [_cast(10, 22, true).merged({"skill": View.HEAT}, true)]})
	b.late = true
	_view.sample_aim(b, id, Vector3.LEFT)
	_view.sample_aim(b, id, Vector3.BACK)
	_view.displayed(b)
	_check(b.sent.size() == 1, "帧末不送过旧的转向")
	b.late = false
	_frame(23)
	_view.displayed(b)
	_check(b.sent.size() == 2 and b.sent.back().intent.dz == 1.0 and b.sent.back().intent.renderTick == 23, "新显示步只取最后朝向")
	_frame(24, {"sentCombat": {"sample": int(b.sent.back().sample), "inputSeq": 12}})
	b.late = true
	_view.sample_aim(b, id, Vector3.RIGHT)
	_check(_view.release_hold(71, id), "晚到松手")
	_view.displayed(b)
	_check(b.sent.size() == 2, "松手不能被瞄准挤掉")
	b.late = false
	_frame(25)
	_view.displayed(b)
	_check(b.sent.size() == 3 and b.sent.back().intent.kind == "release" and b.sent.back().intent.renderTick == 25, "抬键优先且不补发转向")
	_view.clear()


func _run() -> void:
	_view.notice.connect(func(event: Dictionary) -> void: _events.append(int(event.kind)))
	_view.sent_out.connect(func(skill: int, _direction: Vector3) -> void: _outs.append(skill))
	_baseline_and_input()
	_confirmed_contact()
	_reuse_and_cancel()
	_labels()
	_held_keys()
	_aiming()
	_sword()
	_taps()
	_focus_keys()
	_focus_gap()
	_direction_keys()
	_melee_hold()
	_grip()
	_pursuit()
	_delayed_display()
	_late_aim()
	print("PF42C2A checks=%d errors=%d" % [_checks, _errors])
	quit(1 if _errors else 0)
