extends "res://_tasks/promo/shots/e_lib.gd"
## 真打（镇岳 对 会还手的 AI 修士，主城擂台）：按规则出手的「假玩家」（冲上去连点、护体、瞬身、蓄力、放技能）和真人式打法的 AI 互殴。
## 先不带界面用游戏自己的空战镜头打一段，再带着真实 HUD 打一段

var rng := RandomNumberGenerator.new()


func bot(e: Node3D, secs: float, use_skills := true) -> void:
	var air = P.air
	var A = air.A
	var think := 0.0
	var tt := 0.0
	var guard_until := -1.0
	var dir_until := -1.0
	var skill_cd := 2.5
	while tt < secs:
		var dt := 1.0 / FPS
		tt += dt
		think -= dt
		skill_cd -= dt
		var st: int = air.state
		if float(e.get("hp")) < float(e.get("hp_max")) * 0.25:
			e.set("hp", e.get("hp_max"))
		if P.st != P.St.AIR:
			P.take_air()
		if guard_until > 0.0 and tt >= guard_until:
			guard_until = -1.0
			air.release_guard()
		if dir_until > 0.0 and tt >= dir_until:
			dir_until = -1.0
			Input.action_release("move_forward")
			Input.action_release("move_right")
		if think <= 0.0:
			think = 0.12
			var d: float = P.center().distance_to(e.call("center"))
			var launched := bool(e.call("is_launched"))
			if air.can_burst():
				if rng.randf() < 0.3:
					air.press_guard()
					air.release_guard()
			elif air.vanish_cue() and guard_until < 0.0:
				if rng.randf() < 0.45:
					air.try_vanish_press()
			elif air.counter_ready():
				air.press_attack()
			elif air.is_blown():
				if air.can_blink() and rng.randf() < 0.3:
					P.request_blink()
			elif st == A.DASH:
				if d < 16.0 and rng.randf() < 0.4:
					air.press_attack()
			elif st == A.IDLE and d > 9.0 and not launched:
				air.demo_dash = true
			elif st == A.IDLE or st == A.ATTACK or st == A.SMASH:
				air.demo_dash = false
				var r := rng.randf()
				if use_skills and skill_cd <= 0.0 and st == A.IDLE and d < 11.0 and not launched:
					skill_cd = 3.2
					var pick: int = [0, 1, 3, 2][rng.randi() % 4]
					if float(P.kit.call("cd_ratio", pick)) <= 0.0:
						skill(pick)
					else:
						air.press_attack()
				elif st == A.IDLE and r < 0.06 and not launched:
					air.press_guard()
					guard_until = tt + 0.6
				elif st == A.IDLE and r < 0.13 and not launched:
					air.demo_heavy("fwd", 0.45)
				else:
					if r > 0.8 and dir_until < 0.0:
						Input.action_press("move_forward" if r > 0.9 else "move_right")
						dir_until = tt + 0.25
					air.press_attack()
		await process_frame
	air.demo_dash = false
	air.release_guard()
	Input.action_release("move_forward")
	Input.action_release("move_right")


func run() -> void:
	rng.seed = 20261201
	seed(77)
	await prep("yujian", 4)
	ui_hide()
	keep_hp = true
	var hub = m.get("hub")
	var c: Vector3 = load("res://scripts/hub_arena.gd").center(1)
	c.y = float(hub.call("ground", c.x, c.z))
	var e := spawn_foe(c + Vector3(-7.0, 1.4, -2.0), "魔修·厉无咎", true, 6000.0)
	e.set("skill", 0.55)
	e.set("dmg_mul", 0.5)
	e.set("volley_init", false)
	e.set("ai_enabled", false)
	await wait(0.5)
	park(e, 12.0, Vector3(-1, 0, 0))
	P.cam.snap(PI * 0.5, -0.06, 7.0)
	cam_off()
	await wait(0.8)
	e.set("ai_enabled", true)
	e.set("_cd", 0.6)
	clip("ft_live_a")
	await bot(e, 14.0)
	clip("ft_live_b")
	await bot(e, 14.0)
	clip_end()
	# 带真实 HUD 的一段
	ui_show()
	await wait(0.3)
	clip("ft_live_hud")
	await bot(e, 12.0)
	clip_end()
	ui_hide()
	# 外部机位的一段
	cam_duo(e, 5.5, 0.5, 0.7, 50.0, 1.0, 0.5, 0.16, 0.25, 1.0, 0.05, 30.0)
	await wait(0.3)
	clip("ft_live_side")
	await bot(e, 14.0)
	clip_end()
	e.set("ai_enabled", false)
