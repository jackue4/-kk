extends RefCounted
## 2026-12-11 冲刺 / 近身规矩的自检：`-- --duel-shot --spark --spark-feat --dash-pvp [--touch]`（fight_feat_selftest.gd 转进来，约 1 分钟，
## headless 也能跑），打印 [dash]：
##   自由冲刺  按住「闪」推摇杆往右 / 往后：往推的方向飞，不往锁定的目标身上拐；不推摇杆 = 不冲
##   打怪      30 米外点「攻」：真冲过去（不瞬移）打到、给飞扑运镜；8 米外点「攻」：冲过去打到、不给运镜
##   真人斗法  （木人挂 inh_pvp_cap = 按真人规矩）起手：12 米外点「攻」不冲不吸；贴近点「攻」吸上去、一套连段不脱手；
##             自己冲过去途中点「攻」踢得到；远处松蓄力不会飞过去；瞬身不挪位置。
##             2026-12-14 打进连段以后（拳）：打飞 / 上挑 / 下砸之后点「攻」追上去接得上，被打退到 7 米外点「攻」冲过去接得上；
##             剑（苍鸿）先照旧不追（另一个会话在改剑）
##   每一段都盯着有没有瞬移（一帧里挪的距离比 170 米 / 秒还快：追身 / 飞扑最快 150 米 / 秒）。老招式结丹 / 炼虚 / 大乘、镇岳（拳）、苍鸿（剑）各跑一遍。
## 截图 duel_dash_*（只在有窗口时）。故意不写 class_name：用 load 引用。

const DUEL := "duel_"
const Combat := preload("res://scripts/combat.gd")
const AirFoe := preload("res://scripts/air_foe.gd")
const Moves := preload("res://scripts/air_moves.gd")
const CUT := 100.0      # 一帧里挪得比这个速度（米 / 秒）还快 0.5 米以上 = 瞬移


## 每帧盯着主角：瞬移次数、最大的一次、最快速度、出现过的状态
class Spy extends Node:
	var player: Player
	var prev := Vector3.INF
	var n := 0
	var worst := 0.0
	var vmax := 0.0
	var seen := {}

	func reset() -> void:
		prev = Vector3.INF
		n = 0
		worst = 0.0
		vmax = 0.0
		seen = {}

	func _process(dt: float) -> void:
		var p := player.global_position
		if prev != Vector3.INF:
			var mv := p.distance_to(prev)
			var over := mv - 170.0 * dt      # 最快的正经飞法是追身 / 飞扑 150 米 / 秒（HOMING_SPD、SMASH_FLY_SPD），再快就是瞬移
			if over > 0.5:
				n += 1
				worst = maxf(worst, mv)
		prev = p
		vmax = maxf(vmax, player.velocity.length())
		seen[int(player.air.state)] = true


static var _bad := 0
static var _spy: Spy


static func _ok(tag: String, good: bool, msg: String) -> void:
	if not good:
		_bad += 1
	print("[dash] %s %s：%s" % ["过  " if good else "FAIL", tag, msg])


static func run(main: Node) -> void:
	var player: Player = main.player
	_bad = 0
	(main.foe as AirFoe).ai_enabled = false
	(main.rival as AirFoe).ai_enabled = false
	_spy = Spy.new()
	_spy.player = player
	_spy.process_priority = 100
	main.add_child(_spy)
	# 先空打一下：头一次放音效会卡
	await _place(main, 3.0, false)
	player.air.press_attack()
	await main._wait(1.5)
	for c: Array in [[2, ""], [5, ""], [7, ""], [2, "yujian"], [7, "yujian"], [5, "canghong"]]:
		var r: int = c[0]
		player.set_realm(r, false)
		player.set_hero(c[1])      # 先境界再英雄（main._apply_combat_mode 的顺序）
		await main._wait(0.3)
		if not player.is_air_combat():
			player.enter_air_combat()
			await main._wait(0.4)
		print("[dash] ---- %s（%s）----" % [player.realm["name"], player.hero_id])
		if c == [2, ""]:
			await _free(main)
		await _pve(main)
		await _duel(main)
	player.set_hero("")
	await _vanish(main)
	await _ground(main)
	(main.sandbag as AirFoe).remove_meta("inh_pvp_cap")
	_spy.queue_free()
	print("[dash] 完，FAIL %d 项" % _bad)


static func _place(main: Node, dist: float, duel: bool) -> AirFoe:
	var sb: AirFoe = main.sandbag
	var air: Player.AirMelee = main.player.air
	if duel:
		sb.set_meta("inh_pvp_cap", true)
	elif sb.has_meta("inh_pvp_cap"):
		sb.remove_meta("inh_pvp_cap")
	sb.hp_max = 99999.0
	sb.hp = 99999.0
	sb.demo_reset(Vector3(-9.0, 18.0, -13.0))
	air._link_until = -10.0      # 摆一次 = 重新开一架：上一项打进去的连携不带过来（窗口卡的时候战斗时钟走得比计时器慢）
	if air.state != Player.AirMelee.A.IDLE:
		air._to_idle()
	if not main.player.is_air_combat():
		main.player.enter_air_combat()      # 上一项把人砸到地上 / 踩进坑里落了地：重新腾空
		await main._wait(0.5)
	main._spark_setup(sb, dist, 8.0)
	main.cam.lock_turn = true
	main.cam.snap(0.0, -0.06, 8.0)
	await main._wait(0.5)
	_spy.reset()
	return sb


static func _shot(main: Node, tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await main._shot(tag)


static func _tap(main: Node) -> void:
	Input.action_press("attack")
	main.player.air.press_attack()
	await main._wait(0.05)
	Input.action_release("attack")


static func _hold_dash(main: Node, on: bool) -> void:
	main.player.set("_shift_used", true)
	main.player.set("_shift_t", 1.0 if on else -1.0)


# ---------- 自由冲刺 ----------

static func _free(main: Node) -> void:
	var player: Player = main.player
	var cam: CameraRig = main.cam
	for duel: bool in [false, true]:
		var who := "真人" if duel else "打怪"
		for c: Array in [["move_right", "往右"], ["move_back", "往后"], ["move_forward", "往前（冲着目标）"]]:
			var sb: AirFoe = await _place(main, 24.0, duel)
			var d0 := player.center().distance_to(sb.center())
			Input.action_press(c[0])
			await main._wait(0.1)
			_hold_dash(main, true)
			var went: bool = await main._wait_until(func() -> bool: return int(player.air.state) == Player.AirMelee.A.DASH, 0.6)
			await main._wait(0.35)
			var b := cam.look_basis()
			var want: Vector3 = {"move_right": b.x, "move_back": b.z, "move_forward": -b.z}[c[0]]
			if c[0] == "move_forward":
				want = Vector3(want.x, want.y + 0.08, want.z).normalized()      # 锁定取景自己低看一点
			var along := player.velocity.normalized().dot(want)
			var to_t := player.velocity.normalized().dot((sb.center() - player.center()).normalized())
			var sp := player.velocity.length()
			if c[0] != "move_back":
				await _shot(main, DUEL + "dash_free_%s_%s" % ["pvp" if duel else "pve", c[0]])
			var d1 := player.center().distance_to(sb.center())
			_hold_dash(main, false)
			Input.action_release(c[0])
			_ok("自由冲刺 %s %s" % [who, c[1]], went and along > 0.9 and sp > 30.0 and _spy.n == 0,
					"速度 %.0f，和推的方向吻合 %.2f，朝着目标的分量 %.2f，和目标的距离 %.1f → %.1f 米，瞬移 %d 次" % [sp, along, to_t, d0, d1, _spy.n])
			await main._wait(0.8)
	var sb2: AirFoe = await _place(main, 24.0, false)
	var p0 := player.global_position
	_hold_dash(main, true)
	await main._wait(0.6)
	var mv := player.global_position.distance_to(p0)
	_hold_dash(main, false)
	_ok("自由冲刺 不推摇杆", mv < 2.0 and not _spy.seen.has(int(Player.AirMelee.A.DASH)), "按住「闪」0.6 秒挪了 %.1f 米（目标 %.0f 米）" % [mv, player.center().distance_to(sb2.center())])
	await main._wait(0.6)


# ---------- 打怪 ----------

static func _pve(main: Node) -> void:
	var player: Player = main.player
	var cam: CameraRig = main.cam
	var air := player.air
	for c: Array in [[30.0, true], [8.0, false]]:
		var dist: float = c[0]
		var sb: AirFoe = await _place(main, dist, false)
		var hp0 := sb.hp
		var n0: int = cam.fly_n
		var t0 := Time.get_ticks_msec()
		await _tap(main)
		if dist > 20.0:
			await main._wait(0.16)
			await _shot(main, DUEL + "dash_pve_rush_%d" % int(player.realm_idx))
		var hit: bool = await main._wait_until(func() -> bool: return sb.hp < hp0, 2.0)
		var used := float(Time.get_ticks_msec() - t0) * 0.001
		# 到打中为止的瞬移才算（打中以后高境界贴身绕背的瞬步是保留的）
		var tele := _spy.n
		var fly := cam.fly_n > n0
		_ok("打怪 %d 米点「攻」" % int(dist), hit and tele == 0 and fly == bool(c[1]),
				"打到=%s 用时 %.2f 秒 最快 %.0f 米/秒 瞬移 %d 次（%.1f 米） 飞扑运镜=%s（应 %s） 状态 %s" % [hit, used, _spy.vmax, tele, _spy.worst, fly, c[1], air.state_name()])
		await main._wait(1.4)


# ---------- 真人斗法 ----------

static func _duel(main: Node) -> void:
	var player: Player = main.player
	var air := player.air
	var AM := Player.AirMelee
	# 1 隔着 12 米连点「攻」：不冲、不吸
	var sb: AirFoe = await _place(main, 12.0, true)
	var hp0 := sb.hp
	var p0 := player.global_position
	for i in 6:
		await _tap(main)
		await main._wait(0.2)
	var mv := player.global_position.distance_to(p0)
	if player.hero_id == "canghong":
		# 2026-12-14 苍鸿的 M1 在另一个会话里重做（御剑冲过去是那一套自己的走位）：这里只记一笔，不判
		print("[dash] 记录 苍鸿 12 米连点「攻」：挪了 %.1f 米 掉血 %.0f 瞬移 %d 次（剑的 M1 另一个会话在改，不判）" % [mv, hp0 - sb.hp, _spy.n])
	else:
		_ok("真人 12 米连点「攻」", mv < 2.0 and sb.hp == hp0 and _spy.n == 0 and not _spy.seen.has(int(AM.A.RUSH)) and not _spy.seen.has(int(AM.A.DASH)),
				"挪了 %.1f 米 掉血 %.0f 瞬移 %d 次" % [mv, hp0 - sb.hp, _spy.n])
	await main._wait(1.0)
	# 2 贴近：吸上去、一套连段不脱手
	sb = await _place(main, 4.0, true)
	var g0: float = air._gd(sb)
	var landed := 0
	var gaps: Array = []
	for i in air.ATK.size():
		var h := sb.hp
		air.press_attack()
		await main._wait_until(func() -> bool: return int(air.state) == AM.A.ATTACK and air.step == i and air._hit_done, 1.5)
		await main._wait(0.05)
		if sb.hp < h:
			landed += 1
		gaps.append("%.1f" % air._gd(sb))
		if i == 1:
			await _shot(main, DUEL + "dash_pvp_stick_%d" % int(player.realm_idx))
	_ok("真人 贴近连段", landed == air.ATK.size() and _spy.n == 0, "起手差 %.1f 米，%d / %d 下打中，每下之后差 %s 米，瞬移 %d 次（%.1f 米）" % [g0, landed, air.ATK.size(), gaps, _spy.n, _spy.worst])
	# 3 打进连段以后：打飞 / 上挑 / 下砸，点「攻」追上去接（拳）；剑先照旧不追
	await main._wait(1.0)
	for c: Array in [["", "打飞"], ["move_forward", "上挑"], ["move_back", "下砸"]]:
		sb = await _place(main, 4.0, true)
		var up: bool = await _launch_by(main, sb, c[0])
		await main._wait(0.3)
		var d1 := player.center().distance_to(sb.center())
		_spy.reset()
		var can: bool = air._can_chase()
		hp0 = sb.hp
		await _tap(main)
		var hit: bool = await main._wait_until(func() -> bool: return sb.hp < hp0, 3.0)
		await main._wait(0.05)
		if player.hero_id == "canghong":
			_ok("真人 剑%s后不追（剑先不动）" % c[1], up and not can and not _spy.seen.has(int(AM.A.DASH)),
					"打飞了=%s 能追=%s 相距 %.1f 米" % [up, can, d1])
			break
		if c[0] == "move_forward":
			await _shot(main, DUEL + "dash_pvp_chase_%d" % int(player.realm_idx))
		var how: String = air.state_name()      # 追身 / 追击·截 / 已经砸进地里了就是坠星踏，都算接上
		_ok("真人 %s后点「攻」追上去接" % c[1], up and (can or how == "坠星踏") and hit and _spy.n == 0,
				"打飞了=%s 相距 %.1f 米 能追=%s 接上=%s（%s）最快 %.0f 米/秒 瞬移 %d 次" % [up, d1, can, hit, air.state_name(), _spy.vmax, _spy.n])
		await main._wait(1.4)
	# 3b 打中一下以后被打退到 7 米外：点「攻」冲过去接；连携过了（1.2 秒）就又得自己冲
	if player.hero_id != "canghong":
		for late: bool in [false, true]:
			sb = await _place(main, 3.5, true)
			air.press_attack()
			await main._wait_until(func() -> bool: return int(air.state) == AM.A.ATTACK and air._hit_done, 1.5)
			await main._wait(0.15 if not late else 1.6)
			sb.demo_reset(sb.global_position + (sb.global_position - player.global_position).normalized() * 6.0)
			await main._wait(0.05)
			_spy.reset()
			var d2 := player.center().distance_to(sb.center())
			hp0 = sb.hp
			await _tap(main)
			var hit2: bool = await main._wait_until(func() -> bool: return sb.hp < hp0, 1.0)
			var good: bool = (not hit2 and not _spy.seen.has(int(AM.A.RUSH))) if late else (hit2 and _spy.n == 0)
			_ok("真人 打中后被打退 %s点「攻」" % ("过了连携时间再" if late else ""), good,
					"相距 %.1f 米 冲过去接上=%s 瞬移 %d 次（应%s）" % [d2, hit2, _spy.n, "不冲" if late else "冲过去接上"])
			await main._wait(1.0)
	# 4 自己冲过去踢
	sb = await _place(main, 16.0, true)
	hp0 = sb.hp
	Input.action_press("move_forward")
	await main._wait(0.05)
	_hold_dash(main, true)
	var near: bool = await main._wait_until(func() -> bool: return air._gd(sb) < 6.0, 1.5)
	var v1 := player.velocity.length()
	await _tap(main)
	var hit: bool = await main._wait_until(func() -> bool: return sb.hp < hp0, 0.8)
	await _shot(main, DUEL + "dash_pvp_kick_%d" % int(player.realm_idx))
	_hold_dash(main, false)
	Input.action_release("move_forward")
	_ok("真人 冲过去踢", near and hit and _spy.n == 0, "冲到 6 米内=%s（速度 %.0f）踢到=%s 瞬移 %d 次" % [near, v1, hit, _spy.n])
	await main._wait(1.2)
	# 5 一直冲着人按住不放：到身前收住，不穿过去
	sb = await _place(main, 16.0, true)
	Input.action_press("move_forward")
	await main._wait(0.05)
	_hold_dash(main, true)
	var log_a: Array = []
	for k in 12:
		await main._wait(0.075)
		var rel := sb.center() - player.center()
		var lk: Vector3 = -main.cam.look_basis().z
		if k < 8:
			log_a.append("差%.1f 偏航%+d° 俯仰%+d°(镜头%+d°)" % [air._gd(sb), int(rad_to_deg(wrapf(atan2(-rel.x, -rel.z) - atan2(-lk.x, -lk.z), -PI, PI))),
				int(rad_to_deg(asin(rel.normalized().y))), int(rad_to_deg(asin(lk.y)))])
	print("[dash]      冲的过程：", "  ".join(log_a))
	var behind := (sb.center() - player.center()).dot(Vector3(0.0, 0.0, -1.0)) < 0.0
	var gd: float = air._gd(sb)
	_hold_dash(main, false)
	Input.action_release("move_forward")
	_ok("真人 冲到身前收住", not behind and gd < 3.0, "差 %.1f 米 冲过头=%s" % [gd, behind])
	await main._wait(0.8)
	# 6 远处蓄力松手：只往前蹿一小段
	sb = await _place(main, 22.0, true)
	p0 = player.global_position
	hp0 = sb.hp
	air._start_smash("fwd", 1.0, true)
	await main._wait(0.9)
	mv = player.global_position.distance_to(p0)
	_ok("真人 远处蓄力重击", mv < Moves.PVP_SMASH_R + 2.0 and sb.hp == hp0 and _spy.n == 0, "往前 %.1f 米 打到=%s 瞬移 %d 次" % [mv, sb.hp < hp0, _spy.n])
	await main._wait(1.2)


## 贴着打一套，把它打飞出去（stick = 第三下带的方向：空 = 顺着连段打到最后一下打飞，move_forward = 挑月，move_back = 坠星）
static func _launch_by(main: Node, sb: AirFoe, stick: String) -> bool:
	var air: Player.AirMelee = main.player.air
	var AM := Player.AirMelee
	for i in 8:
		if stick != "" and i == 2:
			Input.action_press(stick)
		var h := sb.hp
		var id0: String = air.move_id
		air.press_attack()
		# 等这一下真打出去（换了招、打中了）再按下一下：按早了会进缓冲、几下并成一下
		await main._wait_until(func() -> bool: return sb.hp < h and air.move_id != id0 or sb.is_launched(), 1.5)
		if stick != "" and i == 2:
			Input.action_release(stick)
		await main._wait(0.1)
		if OS.get_cmdline_user_args().has("--dash-debug"):
			print("[dash]   第 %d 下「%s」木人「%s」打飞=%s 我记的打飞对象=%s 相距 %.1f" % [i, air.state_name(), sb.state_name(), sb.is_launched(),
					air._launched == sb, main.player.center().distance_to(sb.center())])
		if sb.is_launched() or air._is_launched(sb):
			return true
	return false


## 瞬身：真人规矩下不挪位置，随后的反击也不瞬移
static func _vanish(main: Node) -> void:
	var player: Player = main.player
	var air := player.air
	var foe: AirFoe = main.foe
	player.set_realm(7, false)
	await _place(main, 40.0, true)
	foe.set_meta("inh_pvp_cap", true)
	foe.hp_max = 9999.0
	foe.demo_reset(Vector3(-9.0, 18.0, -13.0))
	main._spark_setup(foe, 2.6, 8.0)
	await main._wait(0.6)
	_spy.reset()
	foe.force_attack(false)
	await main._wait_until(func() -> bool: return foe.time_to_hit() <= 0.18, 2.0)
	var p0 := player.global_position
	var van: bool = air.try_vanish_press()
	await main._wait(0.12)
	var mv := player.global_position.distance_to(p0)
	var hp0 := foe.hp
	air.press_attack()
	var hit: bool = await main._wait_until(func() -> bool: return foe.hp < hp0, 1.0)
	_ok("真人 瞬身反击", van and mv < 1.5 and _spy.n == 0, "瞬身=%s 挪了 %.1f 米 反击打到=%s 瞬移 %d 次" % [van, mv, hit, _spy.n])
	foe.remove_meta("inh_pvp_cap")
	await main._wait(1.0)


## 地面（炼气）：闪避之后的那一刀 —— 打怪一步冲过去、不瞬移；真人规矩只是平常的踏步
static func _ground(main: Node) -> void:
	var player: Player = main.player
	var ml: Node = player.melee
	var clip := load("res://scripts/melee_clip_selftest.gd") as GDScript
	for duel: bool in [false, true]:
		player.set_realm(0, false)
		player.force_ground()
		player.global_position = Vector3(40.0, 0.1, 40.0)
		player.face_now(0.0)
		main.cam.snap(0.0, -0.26, 8.0)
		var m: Node3D = clip.call("_spawn", main, 0, Vector3(40.0, 0.0, 33.5))
		await main._wait(0.4)
		m.set_process(false)
		if duel:
			m.set_meta("inh_pvp_cap", true)
		_spy.reset()
		var hp0: float = m.get("hp")
		var p0 := player.global_position
		ml._warp_tgt = m
		ml._warp_until = ml._clock + 1.0
		ml.press_attack()
		await main._wait(0.6)
		var mv := player.global_position.distance_to(p0)
		var hit: bool = float(m.get("hp")) < hp0
		var good := _spy.n == 0 and ((not hit and mv < 2.0) if duel else (hit and mv > 3.0))
		_ok("地面闪避后出刀 %s" % ("真人" if duel else "打怪"), good, "往前 %.1f 米 打到=%s 瞬移 %d 次" % [mv, hit, _spy.n])
		m.queue_free()
		await main._wait(0.8)
