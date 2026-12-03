extends "res://_tasks/promo/shots/e_cglib.gd"
## 实战连段（苍鸿，沙海古墟）：轻 → 轻 → 挑空 → 瞬身追击 → 空中连击 → 终结重击，连追三轮，最后把人砸进地里。
## 拍两遍：游戏自己的空战镜头（真实游玩视角，不带界面）+ 外部跟拍机位

func hit_next(timeout := 1.5) -> bool:
	var air = P.air
	var k0 := "%s/%s/%s" % [str(air.move_id), str(air.step), str(air.state)]
	attack()
	var changed := await wait_until(func() -> bool: return ("%s/%s/%s" % [str(air.move_id), str(air.step), str(air.state)]) != k0, 0.6)
	var ok := await wait_until(func() -> bool: return bool(air.get("_hit_done")), timeout)
	await wait(0.03)
	return changed and ok


func combo(rounds := 3) -> void:
	var air = P.air
	for i in 2:
		await hit_next()
	Input.action_press("move_forward")
	var lift := await hit_next(2.0)
	Input.action_release("move_forward")
	say("launcher %s move=%s launched=%s" % [str(lift), str(air.move_id), str(f0.call("is_launched"))])
	for rnd in rounds:
		var r: Array = []
		for k in 3:
			r.append(await hit_next())
		# 终结重击的去向：前两轮推「上」越打越高，最后一轮追击次数用完固定往下砸 → 从高处砸进地里
		if rnd < rounds - 1:
			Input.action_press("move_forward")
		r.append(await hit_next())
		Input.action_release("move_forward")
		say("chase %d: %s state=%s move=%s foe=%s" % [rnd + 1, str(r), air.state_name(), str(air.move_id), str(f0.call("state_name"))])
		await wait(0.1)
	var crashed := await wait_until(func() -> bool: return int(f0.get("state")) == 9, 3.0)      # S.DOWN
	say("crashed=%s combo=%d" % [str(crashed), int(air.combo)])


func run() -> void:
	await open_world("canghong", "desert")

	# A 游戏自己的空战镜头
	await stage(5.0)
	P.mp = P.mp_max()
	cam_off()
	await wait(0.9)
	clip("ft_combo_game")
	await combo(3)
	await wait(2.2)
	clip_end()

	# B 外部跟拍：侧面跟着两个人走，升空 / 下砸都在画里
	await stage(5.0)
	P.mp = P.mp_max()
	cam_duo(f0, 5.5, 0.5, 0.6, 50.0, 1.0, 0.5, 0.16, 0.25, 1.0, 0.06, 30.0)
	await wait(0.9)
	clip("ft_combo_side")
	await combo(3)
	await wait(2.2)
	clip_end()

	# C 外部跟拍 · 仰角更低、更近
	await stage(5.0)
	P.mp = P.mp_max()
	cam_duo(f0, 4.0, 0.45, -0.4, 46.0, -1.0, 0.5, 0.12, -0.3, 1.0, 0.0, 30.0)
	await wait(0.9)
	clip("ft_combo_low")
	await combo(2)
	await wait(2.2)
	clip_end()
