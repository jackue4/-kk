extends "res://_tasks/promo/shots/f_ride.gd"
## 化龙 · PvP（主城擂台 1v1，对 AI 陪练，带真实界面）：开传承 → 龙息 → 龙爪上撩 → 召龙追人 → 觉醒驭龙 → 扑咬 / 火球 → 神龙降世叼起砸地 → 胜。

func run() -> void:
	lib_init()
	set_realm(4)
	inh_set(HUALONG, 30, 4)
	await wait(1.0)
	var hub = m.get("hub")
	var duel = hub.get("duel")
	var ArenaS: GDScript = load("res://scripts/hub_arena.gd")
	duel.set("use_net", false)
	duel.set("queue_t", 0.6)
	var c: Vector3 = ArenaS.call("center", 0)
	var west := Vector3(-1, 0, 0)
	P.global_position = Vector3(c.x + 10.0, float(ArenaS.get("H")) + 0.15, c.z)
	P.velocity = Vector3.ZERO
	P.face_now(yaw_of(west))
	P.cam.snap(yaw_of(west), P.cam.PITCH_DEFAULT, P.cam.zoom)
	keep_safe = false
	var ok := await wait_until(func() -> bool: return int(duel.get("phase")) == 3, 12.0)
	say("fight=%s phase=%d" % [str(ok), int(duel.get("phase"))])
	var foe = duel.get("foe")
	keep_safe = true
	await wait(0.4)
	# ---- 第一段：化龙 → 龙息 → 龙爪 → 召龙（游戏自己的对战机位 + 界面）----
	clip("f_p3_fight1")
	P.air.target = foe
	eat()
	await wait(3.3)
	foe.set("hp", foe.get("hp_max"))
	# 龙息：按住喷，朝向跟着对手
	act("air_shot", true)
	for i in int(2.2 * FPS):
		if is_instance_valid(foe):
			var to: Vector3 = foe.global_position - P.global_position
			P.cam.yaw = lerp_angle(P.cam.yaw, yaw_of(to), 0.08)
		await frames(1)
	act("air_shot", false)
	await wait(0.6)
	# 龙爪突进 + 上撩
	if is_instance_valid(foe):
		P.air.target = foe
	skill(1)
	await wait(0.34)
	skill(1)
	await wait(1.3)
	# 召龙
	skill(3)
	await wait(4.2)
	clip_end()
	say("foe_hp=%.2f d=%.1f" % [float(foe.get("hp")) / float(foe.get("hp_max")), P.global_position.distance_to(foe.global_position)] if is_instance_valid(foe) else "foe gone")
	# ---- 第二段：觉醒驭龙 → 扑咬三连 → 神龙降世 ----
	if is_instance_valid(foe):
		foe.set("hp", maxf(float(foe.get("hp")), float(foe.get("hp_max")) * 0.6))
	cds_clear()
	clip("f_p3_fight2")
	awaken()
	var rode := await wait_until(func() -> bool: return riding(), 7.0)
	say("rode=%s" % str(rode))
	await wait(0.8)
	for k in 3:
		if is_instance_valid(foe):
			var to2: Vector3 = foe.global_position - head()
			ride_yaw = yaw_of(to2)
			P.air.target = foe
		P.air.press_attack()
		await wait(0.8)
	await wait(0.3)
	# 神龙降世：对手要在龙头前方 ±60°、40 米内
	if is_instance_valid(foe):
		var to3: Vector3 = foe.global_position - head()
		to3.y = 0.0
		var r := rider()
		if r != null:
			r.set("h_yaw", yaw_of(to3))
		ride_yaw = yaw_of(to3)
		foe.set("hp", float(foe.get("hp_max")) * 0.03)
		say("gulp: d=%.1f" % to3.length())
	keep_awake = false
	keep_fruit = false
	P.air.awake_t = 14.0
	P.fruit.set("fruit_t", 14.0)
	(P.kit.get("cds_aw") as Array)[3] = 0.0
	await frames(2)
	skill(3)
	await wait(4.5)
	if is_instance_valid(foe) and bool(foe.call("is_alive")):
		say("foe 还活着 hp=%.1f，补一下" % float(foe.get("hp")))
		foe.set("hp", 0.5)
		foe.call("air_hit", P, {"dmg": 8.0, "dir": Vector3.FORWARD, "heavy": true, "kb": 0.5})
	await wait(4.0)
	say("result=%s phase=%d fruit=%s" % [str(duel.get("last_result")), int(duel.get("phase")), str(fruit_on())])
	clip_end()
