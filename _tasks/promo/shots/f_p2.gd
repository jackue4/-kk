extends "res://_tasks/promo/shots/f_lib.gd"
## 金刚佛掌 · PvP（主城擂台 1v1，对 AI 陪练，带真实界面）：上台匹配 → 倒数 → 开传承 → 神识压制 → 裂缝飞掌 → 佛光掌三连 → 觉醒 → 伏魔印 → 如来神掌终结 → 胜。

func tap(i: int) -> void:
	skill(i)
	await frames(1)
	skill_up(i)


func run() -> void:
	lib_init()
	set_realm(4)
	inh_set(FOZHANG, 30, 4)
	await wait(1.0)
	var hub = m.get("hub")
	var duel = hub.get("duel")
	var ArenaS: GDScript = load("res://scripts/hub_arena.gd")
	duel.set("use_net", false)
	duel.set("queue_t", 1.2)
	var c: Vector3 = ArenaS.call("center", 1)
	say("arena center=%s H=%s" % [str(c), str(ArenaS.get("H"))])
	var east := Vector3(1, 0, 0)
	P.global_position = Vector3(c.x - 10.0, float(ArenaS.get("H")) + 0.15, c.z)
	P.velocity = Vector3.ZERO
	P.face_now(yaw_of(east))
	P.cam.snap(yaw_of(east), P.cam.PITCH_DEFAULT, P.cam.zoom)
	keep_safe = false
	await frames(6)
	# ---- 匹配 + 入场倒数（真实界面）----
	clip("f_p2_match")
	var ok := await wait_until(func() -> bool: return int(duel.get("phase")) == 3, 12.0)
	say("fight=%s phase=%d kind=%s" % [str(ok), int(duel.get("phase")), str(duel.get("kind"))])
	var foe = duel.get("foe")
	keep_safe = true
	await wait(0.5)
	clip("f_p2_fight1")
	# 开传承（登场特写）
	P.air.target = foe
	eat()
	await wait(2.6)
	say("kit=%s foe_hp=%.0f/%.0f d=%.1f" % [str(P.kit.name), float(foe.get("hp")), float(foe.get("hp_max")), P.global_position.distance_to(foe.global_position)])
	foe.set("hp", foe.get("hp_max"))
	# 神识压制（游戏自己拉远景）
	P.air.target = foe
	skill(3)
	await wait(2.4)
	await wait_move_done()
	# 裂缝飞掌拍倒
	skill(1)
	await wait(1.5)
	# 佛光掌三连推飞
	P.air.target = foe
	await tap(0)
	await wait(0.9)
	await tap(0)
	await wait(0.9)
	await tap(0)
	await wait(1.6)
	say("foe_hp=%.0f" % float(foe.get("hp")) if is_instance_valid(foe) else "foe gone")
	clip("f_p2_fight2")
	# 觉醒（漫画帧）
	if is_instance_valid(foe):
		foe.set("hp", maxf(float(foe.get("hp")), float(foe.get("hp_max")) * 0.5))
	awaken()
	await wait(2.6)
	# 伏魔印三连
	cds_clear()
	for k in 3:
		if is_instance_valid(foe):
			P.air.target = foe
		skill(0)
		await wait(0.95)
	await wait(0.5)
	# 终结：如来神掌
	keep_awake = false
	keep_fruit = false
	P.air.awake_t = 14.0
	P.fruit.set("fruit_t", 14.0)
	if is_instance_valid(foe):
		P.air.target = foe
		foe.set("hp", float(foe.get("hp_max")) * 0.04)
	skill(3)
	await wait(4.0)
	if is_instance_valid(foe) and bool(foe.call("is_alive")):
		say("foe 还活着 hp=%.1f，补一下" % float(foe.get("hp")))
		foe.set("hp", 0.5)
		foe.call("air_hit", P, {"dmg": 8.0, "dir": Vector3.FORWARD, "heavy": true, "kb": 0.5})
	await wait(4.0)
	say("result=%s phase=%d" % [str(duel.get("last_result")), int(duel.get("phase"))])
	clip_end()
