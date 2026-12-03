extends "res://_tasks/promo/shots/f_ride.gd"
## 化龙 · 大世界 PvP（木兰草原，对敌对的 AI 修士）：带界面的真实对打（开传承 → 龙息 → 龙爪 → 召龙追人）→ 觉醒驭龙 → 神龙降世叼人砸地（修士陨落、遗物爆出）。

var mgr
var base := Vector3.ZERO

func rival(at: Vector3, hp_k := 1.0) -> Node3D:
	var r: Node3D = mgr.call("spawn_rival", at, true)
	r.set("hp_max", float(r.get("hp_max")) * hp_k)
	r.set("hp", r.get("hp_max"))
	return r


func ok_foe(r: Variant) -> bool:
	return r != null and is_instance_valid(r) and bool(r.call("is_alive"))


func run() -> void:
	lib_init()
	var fld: Dictionary = await open_field(4, 0)
	f = fld["f"]
	side = fld["side"]
	sun = fld["sun"]
	mgr = fld["mgr"]
	base = fld["base"]
	inh_set(HUALONG, 30, 4)
	await wait(0.5)
	stand(base, f)
	var rv := rival(on_floor(base + f * 20.0, 2.0), 60.0)
	var rv2 := rival(on_floor(base + f * 30.0 + side * 12.0, 3.0), 60.0)
	say("rival hp=%.0f name=%s" % [float(rv.get("hp_max")), str(rv.get("display_name"))])
	await wait(1.5)
	# ---- 带界面的真实对打（游戏自己的跟随 / 锁定机位）----
	cam_off()
	P.air.target = rv
	P.cam.snap(yaw_of(f), P.cam.PITCH_DEFAULT, P.cam.zoom)
	await frames(6)
	clip("f_p1_duel")
	await wait(0.6)
	eat()
	await wait(3.4)
	# 龙息喷修士
	if ok_foe(rv):
		P.air.target = rv
		P.face_now(yaw_of(rv.global_position - P.global_position))
	act("air_shot", true)
	await wait(2.3)
	act("air_shot", false)
	await wait(0.7)
	# 龙爪突进 + 上撩
	if ok_foe(rv):
		P.air.target = rv
	skill(1)
	await wait(0.34)
	skill(1)
	await wait(1.4)
	# 召龙追着人打
	skill(3)
	await wait(5.0)
	clip_end()
	say("d_rv=%.1f hp=%.2f" % [P.global_position.distance_to(rv.global_position) if ok_foe(rv) else -1.0, float(rv.get("hp")) / float(rv.get("hp_max")) if ok_foe(rv) else 0.0])
	# ---- 觉醒驭龙 → 神龙降世（电影感：藏界面）----
	ui_hide()
	cds_clear()
	stand(base, f)
	await wait(0.4)
	clip("f_p1_ride")
	awaken()
	var rode := await wait_until(func() -> bool: return riding(), 7.0)
	say("rode=%s" % str(rode))
	ride_yaw = yaw_of(f)
	await wait(0.8)
	# 游过去、扑咬、火球
	keys(["move_forward"], true)
	await wait(1.6)
	keys(["move_forward"], false)
	for k in 3:
		P.air.press_attack()
		await wait(0.75)
	await wait(0.4)
	clip_end()
	# 把修士摆到龙头前方 24 米、血压低，神龙降世
	var tgt: Node3D = rv if ok_foe(rv) else rv2
	if ok_foe(tgt):
		var hp := head()
		var d := hv()
		ride_place(Vector3(hp.x, floor_y(hp.x, hp.z) + 8.0, hp.z), d)
		tgt.global_position = on_floor(head() + d * 24.0, 2.5)
		tgt.set("home", tgt.global_position)
		tgt.set("hp", float(tgt.get("hp_max")) * 0.02)
	await wait(0.5)
	clip("f_p1_gulp")
	keep_awake = false
	keep_fruit = false
	P.air.awake_t = 14.0
	P.fruit.set("fruit_t", 14.0)
	(P.kit.get("cds_aw") as Array)[3] = 0.0
	skill(3)
	await wait(7.5)
	clip_end()
	say("after gulp: tgt alive=%s fruit=%s awake=%.1f" % [str(ok_foe(tgt)), str(fruit_on()), float(P.air.awake_t)])
