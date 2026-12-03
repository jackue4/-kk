extends Node
## 灵阶「换 M1」接口自检（2026-12-02，接口说明 .claude/skills/inherit-forge/references/framework.md 第十二节）。
## 跑法：python -I _tasks/trailer/run_hidden.py . _shots/m1_probe --resolution 1280x720 -- --m1-test --touch
## 正常开机 → 试剑台 → 主角换成英雄（镇岳）、元婴 → 前方放一个浮空木桩 → 挂一个假传承 kit（m1_probe_kit.gd）→ 逐个验：
##   不写钩子 = 英雄 M1 原样 · m1_chain 近战表顶替（出 kit 的招、熟练倍率、fx 回调、next 不接摇杆派生、kit 不给表就回英雄表）
##   · 远程表（proj / root）远处原地出手不冲、_layer_proj 拿到目标 · m1_press 接管（不出连段、按住不转蓄力、m1_release 收到）
##   · 觉醒：kit 表跟着 kit 换、kit 撤表回到英雄觉醒表 · 换回英雄 kit 后全部复原
## 每条一行 [m1] PASS / FAIL，最后一行汇总，退出码 = 有没有 FAIL。

const ProbeKit := preload("res://_tasks/inherit/batch_ling/m1_probe_kit.gd")
## 2026-12-03：等载入预热做完再开测（网页版预热 70~100 秒，期间主角 PROCESS_MODE_DISABLED；同 tsb_show）
const Warm := preload("res://scripts/warmup.gd")

var m: Node
var arg := ""
var player: Player
var kit: Node
var dummy: Node3D
var passes := 0
var fails := 0


func _ready() -> void:
	_run.call_deferred()


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


## 2026-12-03：等招式收完（回 IDLE）再往下走。低帧率（≤ 24 帧）下战斗时钟比真实时间慢（每帧最多走 1/30 秒），
## 按真实时间死等会撞上还没放完的觉醒开场招（镇岳「金身」zy_awk 不能取消）→ restore 误判
func _idle(timeout := 8.0) -> void:
	var t0 := Time.get_ticks_msec()
	while player.air.state != player.air.A.IDLE and Time.get_ticks_msec() - t0 < int(timeout * 1000.0):
		await get_tree().process_frame


func check(tag: String, ok: bool, detail: String) -> void:
	if ok:
		passes += 1
	else:
		fails += 1
	print("[m1] %s %s  %s" % ["PASS" if ok else "FAIL", tag, detail])


func _act(action: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = on
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


## 站到木桩前 dist 米、空战、对着它；动作收干净
func _park(dist: float) -> void:
	var air = player.air
	if player.st != Player.St.AIR:
		player.enter_air_combat()
		await wait(0.5)
	air._to_idle()
	var to: Vector3 = dummy.global_position
	var back := Vector3(1.0, 0.0, 0.0)
	player.global_position = to + back * dist - Vector3(0.0, 1.0, 0.0)
	player.velocity = Vector3.ZERO
	player.face_now(atan2(-(-back).x, -(-back).z))
	air.target = dummy
	air.face_yaw = atan2(-(-back).x, -(-back).z)
	air.has_face = true
	air.set("_last_id", "")
	air.set("_last_end", -10.0)
	dummy.set("hp", float(dummy.get("max_hp")))
	player.mp = player.mp_max()
	await wait(0.25)


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	if bool(m.get("_warm")):
		var tw0 := Time.get_ticks_msec()
		while (not Warm.done or player.process_mode == Node.PROCESS_MODE_DISABLED) and Time.get_ticks_msec() - tw0 < 240000:
			await get_tree().process_frame
		print("[m1] waited for warm-up: %.1f s (done=%s)" % [(Time.get_ticks_msec() - tw0) * 0.001, str(Warm.done)])
		await wait(1.0)
	(m.get("cam") as Node).set("capture_mouse", false)
	await m.call("_goto_test_hall")
	await wait(1.0)
	player.set_hero("yujian")
	player.set_realm(3, false)
	await wait(0.4)
	var air = player.air
	var hero_chain: Array = (air.ATK as Array).duplicate()
	var host: Node = m.get("_hall_root")
	if host == null:
		host = m
	var d := EnemyDummy.new()
	d.kind = 1
	d.max_hp = 1000000.0
	d.hp = d.max_hp
	d.position = player.global_position + Vector3(-8.0, 2.2, 0.0)
	host.add_child(d)
	dummy = d
	await wait(0.4)
	var hero_kit: Node = player.kit
	kit = ProbeKit.new()
	kit.name = "M1ProbeKit"
	kit.set("player", player)
	player.add_child(kit)
	player.kit = kit
	air._layer_moves = ProbeKit.MOVES

	# ---- 1. 不写钩子（mode ""）：英雄 M1 原样 ----
	await _park(3.0)
	var n_press0 := int(kit.get("press_n"))
	air.press_attack()
	await wait(0.05)
	check("none_hero_chain", not bool(air.m1_override()) and air.ATK == hero_chain and str(air.move_id) == str(hero_chain[0]),
			"override=%s ATK=%s move=%s（英雄表 %s）" % [str(air.m1_override()), str(air.ATK), str(air.move_id), str(hero_chain)])
	check("none_press_asked", int(kit.get("press_n")) == n_press0 + 1, "m1_press 问了 %d 次（kit 返回 false = 照常）" % (int(kit.get("press_n")) - n_press0))
	await wait(0.7)

	# ---- 2. 近战表顶替 ----
	kit.set("mode", "melee")
	await wait(0.05)
	check("melee_sync", bool(air.m1_override()) and air.ATK == ["m1p_a", "m1p_b"], "override=%s ATK=%s" % [str(air.m1_override()), str(air.ATK)])
	await _park(3.0)
	var hp0 := float(dummy.get("hp"))
	(kit.get("fx_log") as Array).clear()
	air.press_attack()
	await wait(0.03)
	var mv_a := str(air.move_id)
	# 摇杆前推着按第二下：kit 表不接英雄的摇杆派生（d_up），照 next 走
	await _act("move_forward", true)
	await wait(0.12)
	air.press_attack()
	await wait(0.02)
	var q_id := str(air.get("_queued_id"))
	await _act("move_forward", false)
	await wait(0.5)
	var dealt := (hp0 - float(dummy.get("hp"))) / float(player.hero_base())
	var hits := (kit.get("fx_log") as Array).filter(func(r: Array) -> bool: return r[0] == "hit" and bool(r[2]))
	check("melee_moves", mv_a == "m1p_a" and q_id == "m1p_b", "第一下 %s · 摇杆前推着接的下一下 %s（期望 m1p_a → m1p_b，不是英雄派生）" % [mv_a, q_id])
	check("melee_hits", dealt > 0.9 and hits.size() >= 2, "木桩掉 %.2f 单位（两段 0.5 + 0.6 × 熟练倍率 / 连段衰减）· fx 命中回调 %d 次 %s" % [dealt, hits.size(), str(kit.get("fx_log"))])

	# ---- 3. 远程表：远处原地出手，不冲过去 ----
	kit.set("mode", "ranged")
	await wait(0.05)
	await _park(16.0)
	var p0 := player.global_position
	(kit.get("proj_log") as Array).clear()
	air.press_attack()
	await wait(0.04)
	var mv_r := str(air.move_id)
	var st_r: int = air.state
	await wait(0.3)
	var moved := player.global_position.distance_to(p0)
	var pl: Array = kit.get("proj_log")
	check("ranged_rooted", mv_r == "m1p_r" and st_r == air.A.ATTACK and moved < 0.6,
			"出招 %s 状态 %d 位移 %.2f 米（16 米外的目标：原地出手，不冲）" % [mv_r, st_r, moved])
	check("ranged_proj", pl.size() == 1 and str((pl[0] as Array)[0]) == "probe_shot" and not bool((pl[0] as Array)[2]),
			"_layer_proj 记录 %s（kind / 招式 / 目标为空）" % str(pl))
	await wait(0.5)

	# ---- 4. m1_press 接管：不出连段、按住不转蓄力、松手 m1_release ----
	kit.set("mode", "")
	kit.set("take", true)
	await _park(4.0)
	var pn := int(kit.get("press_n"))
	var rn := int(kit.get("release_n"))
	await _act("attack", true)
	await wait(0.9)       # > 长按转蓄力的门槛
	var st_hold: int = air.state
	await _act("attack", false)
	await wait(0.1)
	check("press_take", int(kit.get("press_n")) == pn + 1 and st_hold == air.A.IDLE,
			"m1_press %d 次 · 按住 0.9 秒的状态 %s（期望 IDLE：不出连段、不转蓄力）" % [int(kit.get("press_n")) - pn, air.state_name() if st_hold == air.state else str(st_hold)])
	check("release_seen", int(kit.get("release_n")) >= rn + 1, "m1_release %d 次" % (int(kit.get("release_n")) - rn))
	kit.set("take", false)

	# ---- 5. 觉醒：kit 表跟着 kit；kit 撤表回到英雄觉醒表 ----
	air.awaken = 100.0
	air.press_awaken()
	await wait(2.0)
	await _idle()
	air.awake_t = maxf(float(air.awake_t), 8.0)
	var hero_aw: Array = air.get("_chain_awake")
	kit.set("mode", "aw")
	await wait(0.05)
	var aw_kit: Array = (air.ATK as Array).duplicate()
	kit.set("mode", "")
	await wait(0.05)
	var aw_back: Array = (air.ATK as Array).duplicate()
	var want_back: Array = hero_aw if not hero_aw.is_empty() else hero_chain
	check("awake_swap", aw_kit == ["m1p_b"] and aw_back == want_back, "觉醒中 kit 表 %s → 撤表后 %s（期望英雄觉醒表 %s）" % [str(aw_kit), str(aw_back), str(want_back)])
	air.awake_t = 0.001
	await wait(0.3)

	# ---- 6. 换回英雄 kit：全部复原 ----
	kit.set("mode", "melee")
	await wait(0.05)
	player.kit = hero_kit
	air._layer_moves = {}
	await wait(0.1)
	await _park(3.0)
	await _idle()
	air.press_attack()
	await wait(0.05)
	check("restore", not bool(air.m1_override()) and air.ATK == hero_chain and str(air.move_id) == str(hero_chain[0]),
			"override=%s ATK=%s move=%s" % [str(air.m1_override()), str(air.ATK), str(air.move_id)])
	kit.queue_free()
	print("[m1] 结果 %d PASS / %d FAIL" % [passes, fails])
	await wait(0.3)
	get_tree().quit(1 if fails > 0 else 0)
