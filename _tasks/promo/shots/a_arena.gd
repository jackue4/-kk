extends "res://_tasks/promo/promo_base.gd"
## 主城线 5：擂台 1v1（走上擂台 → 匹配 → AI 陪练入场 → 3 2 1 → 对打 → 觉醒 → 终结 → 胜）
## 带真实 HUD（顶上的对决血条 / 倒数 / 胜负大字）；镜头：游戏自己的跟随机位和设计的双人机位交替。

const AIR := 3            # Player.St.AIR
const PH_READY := 2
const PH_FIGHT := 3
const PH_RESULT := 4
const A_IDLE := 0
const A_ATTACK := 2
const A_DASH := 11

var hub: Node
var duel: Node
var foe: Node3D
var air: Node
var kit: Node
var C := Vector3(122, 3, -28)
var _ft := 0.0
var _awk_done := false
var _fin_done := false
var _hero_id := "canghong"


func setup_profile() -> void:
	var d: Dictionary = Profile.call("data")
	d["realm"] = 4
	d["lv"] = 13
	for a: String in args:
		if a.begins_with("--hero="):
			_hero_id = a.get_slice("=", 1)
	d["hero"] = _hero_id


func go(pos: Vector3, yaw: float) -> void:
	player.call("force_ground")
	player.global_position = pos
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	cam.call("snap", yaw, -0.26, 8.0)
	hub.set("_last_xz", Vector2(pos.x, pos.z))


func foe_ok() -> bool:
	return foe != null and is_instance_valid(foe)


## 双人机位：机位在两人连线的一侧（side 是世界方向，整段不翻面），距离跟着两人的间距走
func two_shot(side: Vector3, base: float, k: float, h: float, fov: float, orbit := 0.0, blend := 0.35) -> void:
	var st := {"p": Vector3.INF, "l": Vector3.INF}
	side = side.normalized()
	cam_fn(func(t: float) -> Dictionary:
		if not foe_ok():
			return {}
		var a: Vector3 = player.global_position + Vector3(0, 1.0, 0)
		var b: Vector3 = foe.global_position + Vector3(0, 1.0, 0)
		var mid := a.lerp(b, 0.42)
		var sep := a.distance_to(b)
		var sd := side.rotated(Vector3.UP, orbit * t)
		var want_p := mid + sd * (base + sep * k) + Vector3(0, h + sep * 0.1, 0)
		want_p.y = maxf(want_p.y, C.y + 0.9)
		if (st["p"] as Vector3) == Vector3.INF:
			st["p"] = want_p
			st["l"] = mid
		else:
			st["p"] = (st["p"] as Vector3).lerp(want_p, 1.0 - exp(-(1.0 / FPS) / 0.3))
			st["l"] = (st["l"] as Vector3).lerp(mid, 1.0 - exp(-(1.0 / FPS) / 0.14))
		return {"pos": st["p"], "look": st["l"], "fov": fov}, blend)


## 主角的打法（每 0.12 秒想一次）：远了放刀光 / 冲过去，近了连点，技能好了就放
var _think := 0.0
var _e_chain := 0
var _e_next := 0.0
func bot(dt: float) -> void:
	_think -= dt
	if not foe_ok():
		return
	var mel: Object = player.get("melee")
	if float(mel.get("hp")) < 38.0:
		mel.set("hp", 38.0)
	if int(player.get("st")) != AIR:
		player.call("enter_air_combat")
	air.set("target", foe)
	# 飞光 / 赤霄：连按的一串
	if _e_chain > 0:
		_e_next -= dt
		if _e_next <= 0.0:
			kit.call("press", 0)
			_e_chain -= 1
			_e_next = 0.3
		return
	if _think > 0.0:
		return
	_think = 0.12
	var d: float = (player.call("center") as Vector3).distance_to(foe.call("center"))
	var stt := int(air.get("state"))
	var aw := float(air.get("awake_t")) > 0.0
	var cds: Array = kit.get("cds_aw") if aw else kit.get("cds")
	if bool(air.call("counter_ready")):
		air.call("press_attack")
		return
	if bool(air.call("is_blown")):
		if bool(air.call("can_blink")) and randf() < 0.4:
			player.call("request_blink")
		return
	if stt != A_IDLE and stt != A_ATTACK and stt != A_DASH:
		return
	if d > 10.0 and float(cds[0]) <= 0.0:
		kit.call("press", 0)
		_e_chain = 5 if aw else 2
		_e_next = 0.3
		return
	if d < 13.0 and float(cds[2]) <= 0.0 and randf() < 0.5:
		kit.call("press", 2)
		return
	if d < 7.0 and float(cds[3]) <= 0.0 and not aw and randf() < 0.5:
		kit.call("press", 3)
		return
	if d > 9.0 and stt == A_IDLE:
		air.set("demo_dash", true)
		return
	air.set("demo_dash", false)
	air.call("press_attack")


func foe_ratio() -> float:
	return clampf(float(foe.get("hp")) / maxf(float(foe.get("hp_max")), 1.0), 0.0, 1.0) if foe_ok() else 0.0


func fighting() -> bool:
	return int(duel.get("phase")) == PH_FIGHT


## 打 sec 秒（或打到对手血量降到 until_ratio 以下 / 对决结束）
func fight(sec: float, until_ratio := -1.0) -> void:
	var n := int(sec * FPS)
	while n > 0 and fighting():
		bot(1.0 / FPS)
		_ft += 1.0 / FPS
		if until_ratio >= 0.0 and foe_ratio() <= until_ratio:
			break
		await process_frame
		n -= 1


func run() -> void:
	hub = m.get("hub")
	duel = hub.get("duel")
	duel.set("use_net", false)
	duel.set("queue_t", 2.4)
	duel.set("verbose", true)
	set_realm(4)
	await wait(1.5)
	air = player.get("air")
	kit = player.get("kit")
	say("hero=%s kit=%s realm=%s" % [str(player.get("hero_id")), str(kit), str(player.get("realm_idx"))])
	# ================= 定场 + 走上擂台 =================
	var x0 := 63.0
	go(Vector3(x0, float(hub.call("ground", x0, C.z)) + 0.1, C.z), -PI * 0.5)
	await wait(0.5)
	cam_move({"pos": Vector3(58, 24, 8), "look": C + Vector3(-6, 0, 0), "fov": 50.0},
			{"pos": Vector3(72, 14, -6), "look": C + Vector3(-12, 1, 0), "fov": 46.0}, 5.0, "io")
	await frames(4)
	clip("a_arena_wide")
	Input.action_press("move_forward")
	await wait(3.8)
	# 换成身后跟拍：踏上台面，匹配牌子出来
	cam_fn(func(_t: float) -> Dictionary:
		var pp: Vector3 = player.global_position
		return {"pos": pp + Vector3(-6.2, 2.4, 2.6), "look": pp + Vector3(6.0, 2.0, -0.6), "fov": 50.0})
	await frames(4)
	clip("a_arena_enter")
	await wait_until(func() -> bool: return player.global_position.x > C.x - 20.0 or int(duel.get("phase")) >= PH_READY, 6.0)
	Input.action_release("move_forward")
	say("on stage at %s phase=%s" % [str(player.global_position), str(duel.get("phase"))])
	# ================= AI 陪练入场 + 倒数 =================
	await wait_until(func() -> bool: return int(duel.get("phase")) >= PH_READY, 8.0)
	foe = duel.get("foe")
	say("ready: foe=%s my=%s" % [str(foe.global_position) if foe_ok() else "none", str(player.global_position)])
	if not foe_ok():
		say("FAIL no foe")
		return
	var my: Vector3 = player.global_position
	var fm: Vector3 = foe.get("home")
	var dirn := (fm - my)
	dirn.y = 0.0
	dirn = dirn.normalized()
	var perp := Vector3(-dirn.z, 0, dirn.x)
	# 机位一：贴近仰拍陪练从天而降
	cam_fn(func(_t: float) -> Dictionary:
		if not foe_ok():
			return {}
		return {"pos": fm - dirn * 6.5 + perp * 2.2 + Vector3(0, -0.5, 0), "look": foe.global_position + Vector3(0, 1.0, 0), "fov": 42.0})
	await frames(4)
	clip("a_arena_ready")
	await wait(1.25)
	# 机位二：对峙——主角在近处左侧，长焦把远处的陪练拉近，慢慢推
	cam_move({"pos": my - dirn * 8.0 + perp * 2.9 + Vector3(0, 1.2, 0), "look": my.lerp(fm, 0.5) + Vector3(0, 1.7, 0), "fov": 31.0},
			{"pos": my - dirn * 6.6 + perp * 2.5 + Vector3(0, 1.1, 0), "look": my.lerp(fm, 0.5) + Vector3(0, 1.7, 0), "fov": 28.0}, 2.2, "lin")
	await wait_until(func() -> bool: return fighting(), 5.0)
	await wait(0.3)
	# ================= 开打 =================
	# 第一段：游戏自己的对决镜头（真实游玩视角）
	cam_off(0.35)
	clip("a_arena_f1")
	await fight(6.0)
	# 第二段：侧面双人机位，低，慢慢绕
	two_shot(perp, 5.5, 0.48, 0.9, 47.0, 0.12)
	clip("a_arena_f2")
	await fight(6.5, 0.62)
	# 觉醒：游戏自己的觉醒演出（漫画冲击帧）
	if fighting():
		cam_off(0.2)
		clip("a_arena_awaken")
		air.set("awaken", 100.0)
		var okw := await wait_until(func() -> bool: return bool(air.call("can_awaken")) or not fighting(), 3.0)
		if fighting() and okw:
			_awk_done = bool(air.call("press_awaken"))
		say("awaken=%s" % str(_awk_done))
		await wait(2.0)
	# 第三段：觉醒后，另一侧仰拍
	if fighting():
		two_shot(-perp, 5.0, 0.46, 0.1, 50.0, -0.1)
		clip("a_arena_f3")
		await fight(7.0, 0.3)
	# 第四段：游戏镜头，打到残血
	if fighting():
		cam_off(0.3)
		clip("a_arena_f4")
		await fight(8.0, 0.2)
	# 终结：觉醒 R（一线天自带镜头）
	if fighting():
		if float(air.get("awake_t")) <= 0.0:
			air.set("awaken", 100.0)
			await wait_until(func() -> bool: return bool(air.call("can_awaken")) or not fighting(), 2.0)
			air.call("press_awaken")
			await wait(1.9)
		clip("a_arena_finish")
		if foe_ok():
			foe.set("hp", minf(float(foe.get("hp")), float(foe.get("hp_max")) * 0.05))      # 让终结技这一下定胜负
		(kit.get("cds_aw") as Array)[3] = 0.0
		var tries := 0
		while fighting() and tries < 40:
			var stt := int(air.get("state"))
			if stt == A_IDLE or stt == A_DASH:
				kit.call("press", 3)
				if float((kit.get("cds_aw") as Array)[3]) > 0.0:
					break
			tries += 1
			await frames(6)
		say("finisher pressed tries=%d foe=%.2f" % [tries, foe_ratio()])
		await wait(3.2)
		# 还没倒：接着打
		var guard := 0
		while fighting() and guard < 12 * FPS:
			if foe_ok() and guard > 4 * FPS:
				foe.set("hp", minf(float(foe.get("hp")), float(foe.get("hp_max")) * 0.03))
			bot(1.0 / FPS)
			guard += 1
			await process_frame
	say("fight over phase=%s result=%s t=%.1f" % [str(duel.get("phase")), str(duel.get("last_result")), _ft])
	# ================= 结算 =================
	var pp := player.global_position
	cam_orbit(player, 6.5, 4.8, 1.0, 1.4, 2.4, 3.3, 3.4, 48.0, 44.0, 1.1, "io", 0.5)
	clip("a_arena_win")
	await wait(3.6)
	clip_end()
