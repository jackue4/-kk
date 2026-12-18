extends SceneTree
## Web 可能在相邻两次网络发送间连续跑两次动作采样。用实测坐标验证首段不会被下一段覆盖。

const Motion := preload("res://scripts/net_v2/motion.gd")


class Pilot extends Player:
	func _ready() -> void:
		# 只要真实动作字段，避免挂上战斗和画面节点干扰时序。
		process_mode = Node.PROCESS_MODE_DISABLED


class Outbox extends RefCounted:
	var staged := {}
	func stage_motion(round_id: int, seq: int, pos: Vector3, mode: int) -> bool:
		staged = {"round": round_id, "sample": seq, "pos": pos, "mode": mode}
		return true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var pilot := Pilot.new()
	root.add_child(pilot)
	pilot.st = Player.St.FLY
	pilot.realm = {"blink": 8.0}
	pilot._shift_t = 1.0
	var motion := Motion.new()
	var link := Outbox.new()
	motion.baseline(1, true, 0)
	motion.set_enabled(true)
	pilot._dash_left = 2.0
	pilot.position = Vector3(702.84955, 228.23737, 22.09619)
	motion.step(0.05, link, pilot)
	motion.frame({"recoveryId": 1, "sentMotion": {"sample": 1, "inputSeq": 7}}, null, pilot, null)
	# 末两米瞬身和两个巡航物理帧合计 10.333 米。再经过三帧合计 22.833 米，超过一轮飞行额度。
	pilot._dash_left = 0.0
	pilot.position.x = 692.5163
	motion.step(0.05, link, pilot)
	var first := link.staged.duplicate()
	pilot.position.x = 680.01611
	motion.step(0.05, link, pilot)
	var held: bool = first.mode == 2 and first.sample == 2 and link.staged == first
	motion.frame({"recoveryId": 1, "sentMotion": {"sample": 2, "inputSeq": 8}}, null, pilot, null)
	motion.step(0.016, link, pilot)
	var resumed: bool = link.staged.sample == 3 and link.staged.pos == pilot.position
	# 无回执时必须有界释放。断线换代后原轮回执不得改变新轮的首样。
	pilot._dash_left = 2.0
	pilot.position.x -= 5.0
	motion.step(0.05, link, pilot)
	motion.frame({"recoveryId": 1, "sentMotion": {"sample": 4, "inputSeq": 9}}, null, pilot, null)
	pilot._dash_left = 0.0
	pilot.position.x -= 6.0
	motion.step(0.05, link, pilot)
	pilot.position.x -= 10.0
	motion.step(0.11, link, pilot)
	var bounded: bool = link.staged.pos == pilot.position
	motion.baseline(2, true, 0)
	motion.set_enabled(true)
	motion.frame({"recoveryId": 1, "sentMotion": {"sample": 1, "inputSeq": 10}}, null, pilot, null)
	motion.step(0.016, link, pilot)
	var fresh: bool = link.staged.round == 2 and link.staged.sample == 1
	# 飞行末笔还在侧车时立刻按俯冲，不能把最后四帧约 14.56 米塞进只有 12.5 米的蓄势步。
	pilot._shift_t = 0.0
	pilot.position = Vector3(572.4515, 226.5234, 261.87656)
	motion.step(0.05, link, pilot)
	motion.frame({"recoveryId": 2, "sentMotion": {"sample": 2, "inputSeq": 2}}, null, pilot, null)
	pilot.position.z = 272.9596
	motion.step(0.05, link, pilot)
	pilot.st = Player.St.DIVE
	pilot.position.z = 276.43216
	pilot._dive_t = 0.0
	motion.step(0.016, link, pilot)
	var tail: bool = link.staged.mode == 1 and link.staged.sample == 3
	motion.frame({"recoveryId": 2, "sentMotion": {"sample": 3, "inputSeq": 3}}, null, pilot, null)
	pilot._dive_t = 0.033
	motion.step(0.016, link, pilot)
	var wind: bool = link.staged.mode == 8 and link.staged.sample == 4
	print("PF37E EDGE hold=", held, " resume=", resumed, " bounded=", bounded, " fresh=", fresh, " tail=", tail, " wind=", wind)
	var lift := _check_lift(pilot, false) and _check_lift(pilot, true)
	pilot.free()
	quit(0 if held and resumed and bounded and fresh and tail and wind and lift else 1)


func _check_lift(pilot: Pilot, coalesced: bool) -> bool:
	# 回放浏览器积压的第一段托举。只有服务端步前进后才能消费下一段，不能重复等待完整往返。
	var motion := Motion.new()
	var link := Outbox.new()
	motion.baseline(3, true, 0)
	motion.set_enabled(true)
	pilot.position = Vector3(22, 0.04, 26)
	pilot.st = Player.St.GROUND
	motion.step(0.05, link, pilot)
	motion.frame({"recoveryId": 3, "tick": 849, "sentMotion": {"sample": 1, "inputSeq": 20},
		"lastProcessedInputSeq": 20}, pilot.position, pilot, null)
	pilot.st = Player.St.AIR
	var first := {}
	var positions: Array[Vector3] = []
	var held := true
	for i in range(1, 11):
		pilot._air_t = i / 60.0
		pilot.position.y += (15.0 - 0.5 * i) / 60.0
		positions.append(pilot.position)
		motion.step(1.0 / 60, link, pilot)
		if first.is_empty() and link.staged.mode == 4:
			first = link.staged.duplicate()
		if not first.is_empty():
			held = held and first == link.staged
		if i == 5 and not first.is_empty():
			motion.frame({"recoveryId": 3, "tick": 851, "sentMotion": {"sample": first.sample, "inputSeq": 21},
				"lastProcessedInputSeq": 20}, Vector3(22, 0.04, 26), pilot, null)
	if first.is_empty():
		push_error("PF37F 首笔未发送")
		return false
	motion.frame({"recoveryId": 3, "tick": 853, "lastProcessedInputSeq": 21}, first.pos, pilot, null)
	# 两个下行步在同一渲染帧送达时，允许跳至第二个已采时点，累计仍不能超过两步。
	if coalesced:
		motion.frame({"recoveryId": 3, "tick": 854, "lastProcessedInputSeq": 21}, first.pos, pilot, null)
	motion.step(1.0 / 60, link, pilot)
	var staged := link.staged.duplicate()
	var limit := 1.5 if coalesced else 0.75
	var stepped: bool = staged.sample == first.sample + 1 and positions.has(staged.pos) and staged.pos.y <= first.pos.y + limit
	# 第二段本地已经送出时，无需再次等完整往返；下一个服务端步可继续消费已经采过的位置。
	motion.frame({"recoveryId": 3, "tick": 855 if coalesced else 854, "lastProcessedInputSeq": 21,
		"sentMotion": {"sample": staged.sample, "inputSeq": 22}}, first.pos, pilot, null)
	motion.step(1.0 / 60, link, pilot)
	stepped = stepped and link.staged.sample == staged.sample + 1 and positions.has(link.staged.pos) \
		and link.staged.pos.y <= staged.pos.y + 0.75
	# 关闭后只允许当前动作。重连后从飞行切到空战，角色没有托举，不能重发上轮低高度。
	motion.set_enabled(false)
	motion.baseline(4, true, 0)
	motion.set_enabled(true)
	pilot.st = Player.St.FLY
	pilot.position.y = 25.0
	motion.step(0.05, link, pilot)
	motion.frame({"recoveryId": 4, "tick": 890, "sentMotion": {"sample": 1, "inputSeq": 1},
		"lastProcessedInputSeq": 1}, pilot.position, pilot, null)
	pilot.st = Player.St.AIR
	pilot._air_t = Player.AIR_RISE
	pilot.position.z -= 0.1
	motion.step(0.05, link, pilot)
	var fresh: bool = link.staged.round == 4 and link.staged.mode == 4 and link.staged.pos == pilot.position
	print("PF37F EDGE coalesced=", coalesced, " held=", held, " step=", stepped, " fresh=", fresh, " first=", first.pos.y, " second=", staged.pos.y)
	return held and stepped and fresh
