extends SceneTree
## 用真实角色验证没有新输入时的本人回拉。头部可乱序，位移只能来自本轮最后一次未结束的受击。

const Motion := preload("res://scripts/net_v2/motion.gd")


class Pilot extends Player:
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_DISABLED


var pilot := Pilot.new()
var motion := Motion.new()
var errors := 0
var checks := 0


func _check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(why)


func _status(tick: int, start: int, active: bool, x: float, air := true, rid := 1) -> bool:
	return motion.force_state({"recoveryId": rid, "tick": tick, "forced": {
		"start": start, "active": active, "x": x, "y": 10.0, "z": 0.0, "air": air}}, pilot, null)


# 站在地上而房间认为人在上方四米：一步抬上去让人自己落。空中的同样偏差仍平滑。
func _check_ground_lift() -> void:
	for state: int in [Player.St.GROUND, Player.St.AIR]:
		motion.baseline(4 + state, false, 0)
		motion.set_enabled(true)
		pilot.st = state as Player.St
		pilot.global_position = Vector3(0, 71, 0)
		motion._serial = 1
		motion._sent_ids[1] = 1
		motion._sent_seqs[1] = 1
		motion._predicted[1] = pilot.global_position
		motion._applied = Vector3.ZERO
		motion._prior_correction[1] = Vector3.ZERO
		var camera := CameraRig.new()
		motion.frame({"recoveryId": 4 + state, "tick": 50, "lastProcessedInputSeq": 1}, Vector3(0, 75, 0), pilot, camera)
		_check(absf(pilot.global_position.y - (75.0 if state == Player.St.GROUND else 71.0)) < 0.01, "高度差处理 " + str(state))
		camera.free()
	motion.baseline(0, false, 0)
	pilot.st = Player.St.AIR


# 击飞途中阵亡再起，房间不会补旧击飞的结束点。
func _check_fall_revive() -> void:
	motion.baseline(7, false, 0)
	motion.set_enabled(true)
	pilot.st = Player.St.AIR
	var row := {"start": 20, "active": true, "air": true, "x": 0.0, "y": 10.0, "z": 0.0}
	motion.force_state({"recoveryId": 7, "tick": 20, "hp": 15.0, "forced": row}, pilot, null)
	motion.force_state({"recoveryId": 7, "tick": 21, "hp": 15.0}, pilot, null)
	_check(pilot.room_forced, "活着时缺字段不算解除")
	motion.force_state({"recoveryId": 7, "tick": 25, "hp": 0.0, "result": "dead"}, pilot, null)
	_check(pilot.room_forced, "阵亡期间仍不放开")
	_check(motion.force_state({"recoveryId": 7, "tick": 90, "hp": 100.0}, pilot, null) and not pilot.room_forced, "再起即解除旧击飞")
	_check(pilot.st == Player.St.GROUND, "再起从地面开始")
	pilot.st = Player.St.AIR
	motion.force_state({"recoveryId": 7, "tick": 91, "hp": 0.0}, pilot, null)
	motion.force_state({"recoveryId": 7, "tick": 92, "hp": 100.0}, pilot, null)
	_check(pilot.st == Player.St.GROUND, "空中阵亡也从地面再起")
	row.start = 95
	motion.force_state({"recoveryId": 7, "tick": 95, "hp": 90.0, "forced": row}, pilot, null)
	_check(pilot.room_forced, "再起后照常受击")
	motion.baseline(0, false, 0)
	pilot.st = Player.St.AIR


# 传承带人走要在两个权威点之间补画，瞬移和交还控制仍一步到位。
func _check_kit_glide() -> void:
	motion.baseline(3, false, 0)
	motion.set_enabled(true)
	pilot.global_position = Vector3(0, 10, 0)
	var row := {"start": 30, "active": true, "air": true, "kit": true, "x": 0.0, "y": 10.0, "z": 0.0}
	motion.force_state({"recoveryId": 3, "tick": 30, "forced": row}, pilot, null)
	motion.frame({"recoveryId": 3, "tick": 31}, Vector3(1, 10, 0), pilot, null)
	_check(pilot.global_position.x < 0.01, "新点不立刻跳过去")
	motion.glide_step(0.025, pilot)
	_check(absf(pilot.global_position.x - 0.5) < 0.01, "半程走一半")
	motion.glide_step(0.05, pilot)
	_check(absf(pilot.global_position.x - 1.0) < 0.001, "到点停住不越过")
	motion.frame({"recoveryId": 3, "tick": 32}, Vector3(20, 10, 0), pilot, null)
	_check(absf(pilot.global_position.x - 20.0) < 0.001, "瞬移一步到位")
	motion.frame({"recoveryId": 3, "tick": 33}, Vector3(21, 10, 0), pilot, null)
	row.active = false
	row.x = 21.0
	motion.force_state({"recoveryId": 3, "tick": 34, "forced": row}, pilot, null)
	_check(not pilot.room_forced and absf(pilot.global_position.x - 21.0) < 0.001, "交还控制时落在最后一点")
	motion.glide_step(0.05, pilot)
	_check(absf(pilot.global_position.x - 21.0) < 0.001, "交还后不再补画")
	motion.baseline(0, false, 0)


# 真实空战脚本的滑移时钟应覆盖提前抬键、跨觉醒回执、一次完整按住、受击和重连。
func _check_glide() -> void:
	# 隔离树不会启动主场景的输入初始化。只临时补齐真实滑移读取的四个方向，既有绑定原样保留。
	var added: Array[StringName] = []
	for action: StringName in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			added.append(action)
	var drive := Motion.Drive.new()
	var camera := CameraRig.new()
	pilot.cam = camera
	pilot.air = preload("res://scripts/air_melee.gd").new()
	pilot.air.player = pilot
	pilot.st = Player.St.AIR
	drive.player = pilot
	# 聚气时即使上一帧在冲刺，也不能在移动采样之后被角色输入加速推走。
	pilot.velocity = Vector3.RIGHT * 40.0
	pilot.room_focus = "gather"
	pilot.call("_air", 0.05)
	_check(pilot.velocity == Vector3.ZERO, "聚气实际空战停步")
	pilot.room_focus = ""
	for row: Array in [["zy_heat", 0.79, 1.64], ["zy_brth", 0.98, 1.48], ["zy_ray", 1.37, 2.77]]:
		var move := String(row[0])
		drive.glide(move, 1)
		drive.release_glide()
		drive.step(float(row[1]) - 0.001)
		_check(drive.active(), move + " 提前抬键不能提前加速")
		drive.release_glide()
		drive.step(0.002)
		_check(not drive.active(), move + " 重复抬键不延长最低持续")
		drive.glide(move, 1)
		drive.step(float(row[2]) - 0.001)
		_check(drive.active(), move + " 按住到最大持续")
		drive.step(0.002)
		_check(not drive.active(), move + " 遗失抬键也能自行解开")
	drive.glide("zy_heat", 1)
	drive.step(0.1)
	drive.release_glide()
	drive.glide("zy_ray", 1, true)
	drive.step(1.269)
	_check(drive.active(), "觉醒回执补齐日曜时长")
	drive.step(0.002)
	_check(not drive.active(), "日曜回执沿用本轮时钟")
	drive.glide("zy_heat", 90)
	drive.hurt()
	_check(not drive.active(), "受击中止")
	drive.glide("zy_brth", 90)
	drive.clear()
	drive.step(0.1)
	_check(not drive.active(), "重连清理")
	# 服务端会把近地的下劈改判上挑。实际英雄表与普通第三段的姿势、收招时长不同，不能只比较段号。
	var moves: Array[String] = []
	drive.opened.connect(func(move: String, _stage: int) -> void: moves.append(move))
	drive.pick = func(_r: float, _current := -1) -> int: return 40
	drive.look = func(_id: int) -> Array: return []
	for sword: bool in [false, true]:
		var hero: Dictionary = preload("res://scripts/hero_defs.gd").HEROES["canghong" if sword else "yujian"]
		pilot.air.apply_hero(hero)
		var prefix := "kd_" if sword else "d_"
		drive.clear()
		drive.confirm(2, sword, false)
		drive.press(sword, false, "down")
		# 有目标编号但当前画面还没有对手的坐标，预演仍不得进入剑阵、乱舞或拉取单机目标。
		for i in range(40):
			drive.step(0.016)
			if moves.back() == prefix + "dn":
				break
		_check(moves.back() == prefix + "dn", "方向经缓冲只接入第三段")
		_check(not drive.confirm(3, sword, false, "up") and moves.back() == prefix + "up", "贴地改判纠正本人动作")
		drive.step(0.49)
		_check(drive.active(), "上挑未收招")
		drive.step(0.02)
		_check(not drive.active() and drive.get("_link") == 0, "上挑终段不续普通第四段")
		drive.clear()
		drive.confirm(2, sword, false)
		drive.press(sword, false, "up")
		for i in range(40):
			drive.step(0.016)
			if moves.back() == prefix + "up":
				break
		_check(drive.confirm(3, sword, false, "up"), "本人预演一致时不重启")
		drive.clear()
		# 无对手实体不能凭方向键瞬移，真回执仍允许正常出招，左右连按只接回第四段。
		drive.confirm(3, sword, false, "left")
		_check(moves.back() == prefix + "fl", "确认绕身使用真实英雄表")
		drive.press(sword, false, "right")
		for i in range(20):
			drive.step(0.016)
		_check(moves.back() == ("cg4" if sword else "zy4"), "绕身不重复绕身")
		drive.clear()
		# 冲刺的起手借首段号显示，接招与收招后补按都要直达第三段。
		for delay: float in [0.0, 0.52]:
			drive.confirm(1, sword, false, "dash")
			_check(moves.back() == ("k_dash" if sword else "dash"), "冲刺回执不播普通首段")
			if delay > 0.0:
				drive.step(delay)
			drive.press(sword, false)
			for i in range(16):
				drive.step(0.016)
			_check(moves.back() == ("cg3" if sword else "zy3"), "冲刺直达第三段")
			drive.clear()
		# 判定尚未抵达时不在本地补首击，目标换代直接中止。空中终结只看实际武器的重击动作。
		drive.same_birth = func(id: int, birth: int) -> bool: return id == 40 and birth == 60
		drive.pursue(8, 40, 61, 0.0)
		_check(not drive.active(), "追身不认错代")
		drive.pursue(8, 40, 60, 0.05)
		_check(drive.kind == Motion.Drive.Kind.RUSH, "真实追身等待抵达")
		drive.same_birth = func(_id: int, _birth: int) -> bool: return false
		drive.step(0.016)
		_check(not drive.active(), "目标失效不再续追")
		for stage in range(1, 4):
			drive.confirm(stage, sword, false, "j" + str(stage))
			_check(moves.back() == ("kj" if sword else "j") + str(stage), "空中三段读取英雄表")
		for branch: String in ["fin_fwd", "fin_up", "fin_down"]:
			drive.confirm(4, sword, false, branch)
			_check(moves.back() == branch and drive.get("_row") == pilot.air.SMASH[branch.trim_prefix("fin_")], "终结方向来自权威视向")
		drive.clear()
	pilot.air.free()
	# 隔离支架不进树，_ready 不会收养内部相机，必须先释放它以归还渲染资源。
	camera.cam.free()
	camera.free()
	for action in added:
		InputMap.erase_action(action)


# 模拟侧车只保存最后一笔待发坐标。用实际发送回执释放，无需等待房间处理回执。
class Relay extends RefCounted:
	var sent: Array[Dictionary] = []

	func stage_motion(rid: int, serial: int, point: Vector3, mode: int) -> bool:
		sent.append({"rid": rid, "sample": serial, "point": point, "mode": mode})
		return true


func _check_blink() -> void:
	var relay := Relay.new()
	motion.baseline(3, false, 0)
	motion.set_enabled(true)
	pilot.st = Player.St.FLY
	pilot._shift_t = 1.0
	pilot.realm = {"blink": 8.0}
	var origin := Vector3(55.045914, 406.75479, -78.900986)
	pilot.global_position = origin
	motion.step(0.016, relay, pilot)
	_check(relay.sent.size() == 1 and relay.sent.back().mode == Motion.Mode.FLY_FAST, "高速飞行采样")
	motion.frame({"recoveryId": 3, "sentMotion": {"sample": 1, "inputSeq": 1}}, null, pilot, null)
	# 两包共 27.8 米，最后 6 米来自三帧瞬身。飞行末点在采样周期内仍必须保留。
	var end := Vector3(72.25147, 406.75479, -100.74436)
	var dir := origin.direction_to(end)
	pilot.global_position = end - dir * 6.0
	pilot._dash_left = 8.0
	motion.step(0.016, relay, pilot)
	_check(relay.sent.size() == 2 and relay.sent.back().mode == Motion.Mode.FLY_FAST and relay.sent.back().point == pilot.global_position, "切档前最后位置仍属飞行")
	for i in range(1, 4):
		pilot._dash_left = 8.0 - 2.0 * i
		pilot.global_position = end - dir * (6.0 - 2.0 * i)
		motion.step(0.016, relay, pilot)
	_check(relay.sent.size() == 2, "瞬身不覆盖待发的飞行末点")
	motion.frame({"recoveryId": 3, "sentMotion": {"sample": 2, "inputSeq": 2}}, null, pilot, null)
	pilot._dash_left = 0.0
	pilot.global_position = end + dir * 2.0
	motion.step(0.016, relay, pilot)
	_check(relay.sent.size() == 3 and relay.sent.back().mode == Motion.Mode.DODGE and relay.sent.back().point == end, "送出真实瞬身采样")
	motion.step(0.016, relay, pilot)
	_check(relay.sent.size() == 3, "恢复高速前仍保留瞬身")
	motion.frame({"recoveryId": 3, "sentMotion": {"sample": 3, "inputSeq": 3}}, null, pilot, null)
	motion.step(0.016, relay, pilot)
	_check(relay.sent.size() == 4 and relay.sent.back().mode == Motion.Mode.FLY_FAST, "恢复高速飞行")
	pilot._dash_left = 4.0
	motion.step(0.016, relay, pilot)
	motion.baseline(4, false, 0)
	motion.set_enabled(true)
	pilot._dash_left = 0.0
	motion.step(0.016, relay, pilot)
	_check(relay.sent.size() == 5 and relay.sent.back().mode == Motion.Mode.FLY_FAST and relay.sent.back().rid == 4, "切图不重放旧轨迹")


# 主场景英雄表让最低两境也走 LIGHT。复用真实角色切态，同时检查起手不会挤掉尚未发出的巡航尾程。
func _check_combat_enter() -> void:
	var fx := Node3D.new()
	root.add_child(fx)
	Vfx.root = fx
	var camera := CameraRig.new()
	pilot.cam = camera
	pilot.ult = preload("res://scripts/gate_array.gd").new()
	pilot.melee = preload("res://scripts/player_melee.gd").new()
	pilot.hero_id = "yujian"
	pilot._shift_t = -1.0
	for realm: int in [0, 8]:
		pilot.realm_idx = realm
		pilot.realm = pilot.call("_hero_realm")
		var relay := Relay.new()
		motion.baseline(5, false, 0)
		motion.set_enabled(true)
		pilot.st = Player.St.GROUND
		pilot.global_position = Vector3(10.0, 0.0, 0.0)
		_check(not motion.combat_enter(4, relay, pilot) and pilot.st == Player.St.GROUND, "旧轮按攻不能起飞")
		pilot.room_forced = true
		_check(not motion.combat_enter(5, relay, pilot), "回拉期间不抢位移")
		pilot.room_forced = false
		_check(motion.combat_enter(5, relay, pilot) and pilot.st == Player.St.AIR and pilot._air_t == 0.0, "英雄地面按键托起")
		_check(relay.sent.size() == 1 and relay.sent.back().mode == Motion.Mode.AIR and motion.entering_air, "首个人形样本独立送出")
		# combat.input 早于本步记姿态，只发出还不可以按 J/K。
		motion.frame({"recoveryId": 5, "sentMotion": {"sample": 1, "inputSeq": 5}, "lastProcessedInputSeq": 4}, null, pilot, null)
		_check(motion.entering_air, "尚未确认托举")
		motion.frame({"recoveryId": 5, "lastProcessedInputSeq": 5}, null, pilot, null)
		_check(not motion.entering_air, "已处理托举才放行按键")
		motion.baseline(6, false, 0)
		motion.set_enabled(true)
		pilot.st = Player.St.FLY
		pilot.velocity = Vector3.RIGHT * 100.0
		motion.step(0.016, relay, pilot)
		motion.frame({"recoveryId": 6, "sentMotion": {"sample": 1, "inputSeq": 1}}, null, pilot, null)
		pilot.global_position += Vector3.RIGHT
		_check(motion.combat_enter(6, relay, pilot) and pilot._air_t == Player.AIR_RISE, "近地巡航切态也不额外托起")
		_check(motion.entering_air and relay.sent.back().mode == Motion.Mode.FLY and relay.sent.back().point == pilot.global_position, "保留最后巡航点")
		motion.frame({"recoveryId": 5, "sentMotion": {"sample": 2, "inputSeq": 2}}, null, pilot, null)
		motion.step(0.016, relay, pilot)
		_check(motion.entering_air and relay.sent.size() == 3, "跨轮回执不能提前开招")
		motion.frame({"recoveryId": 6, "sentMotion": {"sample": 2, "inputSeq": 2}}, null, pilot, null)
		motion.step(0.016, relay, pilot)
		_check(motion.entering_air and relay.sent.back().mode == Motion.Mode.AIR and relay.sent.size() == 4, "巡航末样送出后先转空")
		motion.frame({"recoveryId": 6, "sentMotion": {"sample": 3, "inputSeq": 3}, "lastProcessedInputSeq": 2}, null, pilot, null)
		_check(motion.entering_air, "不能借用巡航处理号")
		motion.frame({"recoveryId": 6, "lastProcessedInputSeq": 3}, null, pilot, null)
		_check(not motion.entering_air, "人形档处理后再提交攻或御")
		for st: int in [Player.St.DIVE, Player.St.TAKEOFF]:
			pilot.st = st as Player.St
			_check(not motion.combat_enter(6, relay, pilot), "起飞和俯冲不能抢切")
		pilot.st = Player.St.FLY
		pilot._dash_left = 3.0
		_check(not motion.combat_enter(6, relay, pilot), "瞬身不被覆盖")
		pilot._dash_left = 0.0
	pilot.ult.free()
	pilot.melee.free()
	camera.cam.free()
	camera.free()
	Vfx.root = null
	fx.free()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.add_child(pilot)
	motion.baseline(1, true, 7)
	motion.set_enabled(true)
	pilot.global_position = Vector3(959.5, 10.0, 0.0)
	pilot.velocity = Vector3(10, 0, 0)
	motion._remaining = Vector3(2, 0, 0)
	motion._rise_first = 1
	motion._serial = 2
	motion._sent_ids[2] = 2
	_check(_status(10, 10, true, 959.5), "静止受击也必须开始")
	_check(pilot.room_forced and pilot.velocity == Vector3.ZERO and not pilot.jump() and not pilot.blink(), "不能叠加跳跃和瞬身")
	_check(motion._sent_ids[2] == 0 and motion._rise_first == 0 and motion._remaining == Vector3.ZERO, "旧预测及起飞缓存已撤销")
	motion.step(0.05, null, pilot)
	_check(motion._serial == 2 and pilot.st == Player.St.AIR, "无主动上报，恢复实际空中姿态")
	motion.frame({"recoveryId": 1, "tick": 12, "lastProcessedInputSeq": 7}, Vector3(-959.5, 10, 0), pilot, null)
	_check(pilot.global_position == Vector3(960.5, 10, 0), "无新序号仍逐帧跨缝跟随")
	motion.frame({"recoveryId": 1, "tick": 11}, Vector3(959, 10, 0), pilot, null)
	_check(not _status(11, 10, true, 959) and pilot.global_position.x == 960.5, "迟到的中间帧不能拉回")
	_check(_status(13, 13, true, -959, false) and pilot.st == Player.St.GROUND, "第二次受击替换方向和姿态")
	_check(not _status(14, 10, false, 959) and pilot.room_forced, "旧招解除不能撤销新一击")
	# 普通帧抢先到达时不能把受击永久卡住。
	_check(not motion.force_state({"recoveryId": 1, "tick": 16}, pilot, null) and pilot.room_forced, "普通帧不解除控制")
	_check(_status(15, 13, false, -958.75, false) and not pilot.room_forced, "按本人结束点交还控制")
	_check(not _status(16, 13, true, 959) and pilot.global_position.x == 961.25, "已结束的控制不可重放")
	_check(_status(20, 19, false, -958, false) and not pilot.room_forced, "只收到结束点也能正确落位")
	_check(_status(21, 21, true, -958), "新一代控制可生效")
	motion.baseline(2, false, 9)
	motion.set_enabled(true)
	_check(not pilot.room_forced and not _status(22, 21, true, 0), "重连新基线清理并拒绝旧轮")
	_check(not _status(23, 24, true, 1, true, 2) and not _status(24, 24, true, INF, true, 2), "拒绝未来起点和非法位置")
	_check(_status(25, 25, true, 961.25, false, 2), "新图可原地受击")
	motion.baseline(0, false, 0)
	_check(not pilot.room_forced, "跨图清理")
	_check_ground_lift()
	_check_kit_glide()
	_check_fall_revive()
	_check_glide()
	_check_blink()
	_check_combat_enter()
	pilot.free()
	print("forced_motion_check ", checks - errors, "/", checks)
	quit(1 if errors else 0)
