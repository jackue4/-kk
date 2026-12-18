extends RefCounted
## 真人对打规则的双开自检（2026-11-23，规则见 air_moves.gd 的「真人对打」）。走擂台联机那条路（arena_selftest.gd 的 _run_net 开头分流过来），
## 同一台电脑开两个窗口：`-- --hub-shot --arena-duel --arena-net=a --pvp-rules=<剧本>` 和 `… --arena-net=b --pvp-rules=<剧本>`
## 剧本：
##   mash     a 每 0.11 秒点一下「攻」一直打，b 站着不动 —— 量 b 最长连续多久动不了、每次脱出来能自由多久、a 打空了多少
##   defend   a 照旧乱按；b 也按「攻」，另外会卡「御」的提示圈瞬身、被打飞了按「闪」受身、挨打里有罡气就挣脱 —— 量两边各掉多少血
##   clash    a 朝 b 连发飞剑；b 等预警过了再过 1 秒才点「剑」接波（--pvp-early：预警里 0.4 秒就点）—— 看两边进没进对波
## 其他参数：`--pvp-legacy` 关掉新规则（改之前的对照）· `--pvp-realm=5` 两边的境界（默认炼虚：近身是缩地；3 元婴是冲过去）· `--pvp-secs=22` 量多久
##   `--pvp-shots` 存几张截图（_shots/arena/pvp_*.jpg）。打印以 [pvp] 开头，末尾一行 `[pvp] RESULT …` 是汇总。
## 为了量得久，两边的气血每帧补回 60 以上（掉了多少另外累计）；被打出台子太远就挪回台心附近（出界判负会把这一场结束掉）。
## 故意不写 class_name。

const Arena := preload("res://scripts/hub_arena.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const AirMelee := preload("res://scripts/air_melee.gd")
const Remote := preload("res://scripts/remote_player.gd")
const Moves := preload("res://scripts/air_moves.gd")


static func _arg(prefix: String, def := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


static func _has(flag: String) -> bool:
	return OS.get_cmdline_user_args().has(flag)


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001


static func _wait(hub, sec: float) -> void:
	var t1 := _now() + sec
	while _now() < t1:
		await hub.get_tree().process_frame


static func _until(hub, cond: Callable, sec: float) -> float:
	var t0 := _now()
	while _now() - t0 < sec:
		if bool(cond.call()):
			return _now() - t0
		await hub.get_tree().process_frame
	return _now() - t0 if bool(cond.call()) else -1.0


static func _shot(hub, tag: String) -> void:
	if DisplayServer.get_name() == "headless" or not _has("--pvp-shots"):
		return
	await RenderingServer.frame_post_draw
	var img: Image = hub.get_viewport().get_texture().get_image()
	if img == null:
		return
	img.resize(1100, int(1100.0 * float(img.get_height()) / float(img.get_width())), Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/arena"))
	img.save_jpg(ProjectSettings.globalize_path("res://_shots/arena/pvp_%s.jpg" % tag), 0.86)
	print("[pvp] shot ", tag)


static func run(hub, role: String) -> void:
	var p: Player = hub.player
	var duel = hub.duel
	var is_a := role == "a"
	var scen := _arg("--pvp-rules=", "mash")
	var legacy := _has("--pvp-legacy")
	var realm := int(_arg("--pvp-realm=", "5"))
	var secs := float(_arg("--pvp-secs=", "22"))
	if legacy:
		AirMelee.pvp_legacy = true
		Remote.pvp_rules = false
	if scen == "hero" or scen == "ride" or scen == "fsum" or scen == "gulp" or scen == "inh":
		# 2026-11-25 英雄技能对真人：先换英雄再配对（握手里带的是这时的英雄）
		p.set_hero(_arg("--pvp-hero-%s=" % role, "yujian"))
	# 2026-11-25 主干解耦：英雄档下 set_realm 也生效了（以前被吞掉、两边实际都是结丹）。两个窗口要给同一个 --pvp-realm，
	# 不然伤害 / 封顶会多出 ×1.08^境界差（CS.PVP_REALM_ADV）
	p.set_realm(realm, false)
	Profile.data()["lv"] = 3 * realm + 1
	duel.queue_t = 45.0
	await _wait(hub, 2.0 if is_a else 6.0)
	p.force_ground()
	p.global_position = Arena.center(0) + Vector3(-3.0 if is_a else 3.0, 0.1, 5.0)
	p.velocity = Vector3.ZERO
	hub.cam.snap(PI * 0.5 if is_a else -PI * 0.5, -0.25, 9.0)
	var tq := await _until(hub, func() -> bool: return duel.busy(), 50.0)
	if duel.kind != "pvp":
		print("[pvp] %s：没配到真人（等了 %.1f 秒，对手类型=%s），自检中止" % [role, tq, duel.kind])
		hub.get_tree().quit()
		return
	await _until(hub, func() -> bool: return duel.phase == duel.Ph.FIGHT, 8.0)
	var pup: Node3D = duel._rival_puppet()
	if pup == null:
		print("[pvp] %s：没有对手的木偶，自检中止" % role)
		hub.get_tree().quit()
		return
	p.enter_air_combat()
	await _wait(hub, 1.4)
	p.mp = p.mp_max()
	print("[pvp] %s：开打。剧本=%s 旧规则=%s 境界 %d（%s）灵力上限 %.0f 我在空战=%s 对手木偶离我 %.1f 米" % [role, scen, legacy, realm, str(p.realm["name"]),
			p.mp_max(), p.st == Player.St.AIR, pup.global_position.distance_to(p.global_position)])
	if scen == "hero":
		await _hero(hub, role, pup)
	elif scen == "ride":
		await _ride(hub, role, pup)
	elif scen == "fsum":
		await _fsum(hub, role, pup)      # 2026-11-30 化龙三期 §四（工作者 S）：召出的飞龙打真人 / 被真人打
	elif scen == "gulp":
		await _gulp(hub, role, pup)      # 2026-11-30 化龙三期 §五（工作者 G）：驭龙神龙降世叼住真人 → 砸地；超时 / 掉线放开
	elif scen == "clash":
		await _clash(hub, role, pup)
	elif scen == "fajue":
		await _fajue(hub, role, pup)      # 2026-12-01 法诀斗法：法诀打真人 / 读诀 / 挡 / 对撞 / 弹反
	elif scen == "fajue2":
		await _fajue2(hub, role, pup)     # 2026-12-01 法诀斗法二期：闪身甩掉追魂、看红圈躲天降
	elif scen == "fajue_mx":
		await _fajue_mx(hub, role, pup)   # 2026-12-01 法诀斗法三期：两个真人拿不同的诀链 / 心法对轰，量每一组的数
	elif scen == "clash2":
		await _clash2(hub, role, pup)
	elif scen == "inh":
		# 2026-12-02 灵阶批量：任意一枚传承的双开 PvP 实测（_tasks/inherit/pvp/inh_pvp.gd，剧本 _tasks/inherit/<id>/pvp_spec.gd；不进包，所以按路径懒加载）
		var ip := "res://_tasks/inherit/pvp/inh_pvp.gd"
		if ResourceLoader.exists(ip):
			await (load(ip) as GDScript).call("run", hub, role, pup)
		else:
			print("[pvp] %s：没有 %s（正式包里不带 _tasks），自检中止" % [role, ip])
	else:
		await _fight(hub, role, pup, scen, secs, legacy, realm)
	await _wait(hub, 0.5)
	hub.get_tree().quit()


## mash / defend：打 secs 秒，逐帧量
static func _fight(hub, role: String, pup: Node3D, scen: String, secs: float, legacy: bool, realm: int) -> void:
	var p: Player = hub.player
	var duel = hub.duel
	var air: AirMelee = p.air
	var is_a := role == "a"
	var defend := scen == "defend" and not is_a
	var attack := is_a or defend
	var A := air.A
	var t0 := _now()
	var last := t0
	var press_t := 0.0
	var guard_until := -1.0
	var stun_run := 0.0
	var stun_max := 0.0
	var stun_total := 0.0
	var free_run := 0.0
	var frees: Array[float] = []
	var was_stun := false
	var dmg_taken := 0.0
	var hits_taken := 0
	var hp_prev: float = p.melee.hp
	var mp_min: float = p.mp
	var mp_sum := 0.0
	var frames := 0
	var since_stun := 9.0
	var press_run := 0.0
	var press_max := 0.0
	var press_sum := 0.0
	var press_n := 0
	var ts_sum := 0.0
	var open_t := 0.0
	var prot_t := 0.0
	var hold_t := 0.0
	var cnt := {"vanish": 0, "tech": 0, "burst": 0}      # 事件回调里数（匿名函数改不了外面的局部变量，用字典）
	var cue_n := 0
	var cue_was := false
	var back_n := 0
	var trace := _has("--pvp-trace")
	var st_prev := -1
	var key_prev := ""
	var mv_prev := ""
	var pr_prev := false
	var shot_prot := false
	var shot_cue := false
	var ev := func(k: String, _i: Dictionary) -> void:
		if k == "air_vanish":
			cnt["vanish"] = int(cnt["vanish"]) + 1
		elif k == "air_tech":
			cnt["tech"] = int(cnt["tech"]) + 1
		elif k == "air_burst":
			cnt["burst"] = int(cnt["burst"]) + 1
	p.melee.combat_event.connect(ev)
	while _now() - t0 < secs and duel.phase == duel.Ph.FIGHT and is_instance_valid(pup):
		await hub.get_tree().process_frame
		var now := _now()
		var dt := now - last
		last = now
		frames += 1
		# 气血：掉了多少累计下来，再补回去（别把这一场打完）
		var hp: float = p.melee.hp
		if hp < hp_prev - 0.01:
			dmg_taken += hp_prev - hp
			hits_taken += 1
		if hp < 60.0:
			p.melee.hp = 60.0
		hp_prev = p.melee.hp
		if p.st != Player.St.AIR and not p.dead:
			p.enter_air_combat()      # 被砸回地面 / 落地了：再升起来
		# 被打出台子太远：挪回台心附近
		var c: Vector3 = Arena.center(0)
		if Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length() > 46.0:
			p.global_position = c + Vector3(-6.0 if is_a else 6.0, 9.0, 0.0)
			p.velocity = Vector3.ZERO
			back_n += 1
		if trace and (air.state != st_prev or air.move_id != mv_prev or air.protected() != pr_prev):
			print("[pvp] %s t=%.2f %s%s 连段 %d 下 / 飞 %d 次 保护 %.2f 灵力 %.0f 离对手 %.1f 米%s" % [role, now - t0, air.state_name(),
					("·" + air.move_id) if air.state == A.ATTACK else "", air._pc_n, air._pc_launch, air._prot, p.mp,
					pup.global_position.distance_to(p.global_position), "（对手木偶：被打飞）" if bool(pup.call("is_launched")) else ("（对手木偶：保护中）" if bool(pup.call("protected")) else "")])
			st_prev = air.state
			mv_prev = air.move_id
			pr_prev = air.protected()
		if trace and is_a and _has("--pvp-trace2"):
			var key := "%s %s q=%s wl=%s hd=%s w=%s" % [air.state_name(), air.move_id, air._queued, air._whiff_lock, air._hit_done, air._whiff]
			if key != key_prev:
				key_prev = key
				print("[pvp] a2 t=%.3f _t=%.3f %s hold=%.2f buf=%.2f combo=%d" % [now - t0, air._t, key, air._open_hold, air._now() - air._buf_at, air.combo])
		var stun: bool = air.state == A.HURT or air.state == A.BLOWN or air.state == A.DOWN or air.state == A.CRUSH
		if stun:
			stun_run += dt
			stun_total += dt
			stun_max = maxf(stun_max, stun_run)
			if not was_stun and free_run > 0.0 and hits_taken > 0:
				frees.append(free_run)
			free_run = 0.0
		else:
			stun_run = 0.0
			free_run += dt
		was_stun = stun
		# 被压着打的一整段：挨第一下起算，硬直里出来 0.5 秒没再挨打才算断（规则开不开都这么量）
		since_stun = 0.0 if stun else since_stun + dt
		if stun or (press_run > 0.0 and since_stun < 0.5):
			press_run += dt
			press_max = maxf(press_max, press_run)
		else:
			if press_run > 0.0:
				press_n += 1
				press_sum += press_run
			press_run = 0.0
		mp_min = minf(mp_min, p.mp)
		mp_sum += p.mp
		ts_sum += Engine.time_scale
		if air.is_open():
			open_t += dt
		if air.protected():
			prot_t += dt
			if not shot_prot and air._prot < 0.7:
				shot_prot = true
				await _shot(hub, "%s_%s_%s_protect" % [scen, "old" if legacy else "new", role])
		if air._open_hold > 0.0:
			hold_t += dt
		var cue: bool = air.vanish_cue()
		if cue and not cue_was:
			cue_n += 1
			if not shot_cue:
				shot_cue = true
				await _shot(hub, "%s_%s_%s_cue" % [scen, "old" if legacy else "new", role])
		cue_was = cue
		# 出手
		if attack and (is_a or now - t0 > 3.0):      # 会防守的一方开头 3 秒先不出手：让乱按的先手打一套
			var far: bool = pup.global_position.distance_to(p.global_position) > 4.5      # 2026-12-11 点「攻」不再冲过去了：离得远就自己冲
			air.demo_dash = far and is_a
			if air.demo_dash:
				# 御风突进是往镜头看的方向冲（不追人）：自己把镜头转向对手
				var av := pup.global_position - p.global_position
				p.cam.yaw = atan2(-av.x, -av.z)
				p.cam.pitch = clampf(atan2(av.y, maxf(Vector2(av.x, av.z).length(), 2.5)) - 0.08, -1.2, 0.95)
			press_t -= dt
			if press_t <= 0.0 and (not far or not is_a):
				press_t = 0.11
				air.press_attack()
		if defend:
			if guard_until > 0.0 and now >= guard_until:
				guard_until = -1.0
				air.release_guard()
			if cue and guard_until < 0.0:
				var v0: int = cnt["vanish"]
				var st0: String = air.state_name()
				var tth := float(pup.call("time_to_hit"))
				air.press_guard()             # 提示圈亮了：卡着按「御」= 瞬身
				guard_until = now + 0.12
				if trace:
					print("[pvp] %s t=%.2f 提示圈亮：还有 %.3f 秒打到，按「御」前状态=%s 灵力 %.0f → 瞬身了=%s 按后状态=%s" % [role, now - t0, tth, st0, p.mp, int(cnt["vanish"]) > v0, air.state_name()])
			elif air.tech_ready() or (legacy and air.state == A.BLOWN and air.can_blink()):
				p.request_blink()             # 被打飞了：受身
			elif air.can_burst() and air._pc_n >= 4 and guard_until < 0.0:
				air.press_guard()             # 连着挨了四下以上、有罡气：挣脱
				guard_until = now + 0.05
	p.melee.combat_event.disconnect(ev)
	air.demo_dash = false
	var el := maxf(_now() - t0, 0.01)
	var fmin := 0.0
	var favg := 0.0
	if not frees.is_empty():
		fmin = frees.min()
		for f in frees:
			favg += f
		favg /= float(frees.size())
	print("[pvp] RESULT 剧本=%s 规则=%s 境界=%d 角色=%s(%s) 时长=%.1f | 掉血 %.0f（%d 次） 被压着打最长一段 %.2f 秒（%d 段，平均 %.2f） 最长连续动不了 %.2f 秒 共 %.1f 秒（%.0f%%） 两段硬直之间能自由 最短 %.2f 平均 %.2f 秒（%d 段）| 保护中 %.1f 秒 起手前摇 %.1f 秒 收招破绽 %.1f 秒 | 灵力 最低 %.0f 平均 %.0f / %.0f | 瞬身 %d 受身 / 脱身 %d 挣脱 %d 提示圈亮 %d 次 | 挪回场内 %d 次 | 帧率 %.0f 时间流速 %.2f | 账 %s" % [
			scen, "旧" if legacy else "新", realm, role, "乱按" if is_a else ("会防守" if defend else "不动"), el,
			dmg_taken, hits_taken, press_max, press_n, press_sum / float(maxi(press_n, 1)), stun_max, stun_total, 100.0 * stun_total / el, fmin, favg, frees.size(),
			prot_t, hold_t, open_t, mp_min, mp_sum / float(maxi(frames, 1)), p.mp_max(), int(cnt["vanish"]), int(cnt["tech"]), int(cnt["burst"]), cue_n, back_n, float(frames) / el, ts_sum / float(maxi(frames, 1)), str(air.pvp_stat)])


## clash：a 连发飞剑，b 接波
static func _clash(hub, role: String, pup: Node3D) -> void:
	var p: Player = hub.player
	var air: AirMelee = p.air
	var is_a := role == "a"
	var early := _has("--pvp-early")
	air.target = pup
	if is_a:
		await _wait(hub, 2.5)
		Input.action_press("air_shot")
		var tc := await _until(hub, func() -> bool: return p.caster.channeling, 4.0)
		var tg: Variant = p.caster.aim_target()
		print("[pvp] a：按住「剑」%.2f 秒后开始连发=%s，瞄着的是对手木偶=%s" % [tc, p.caster.channeling, tg == pup])
		var ti := await _until(hub, func() -> bool: return air.in_clash(), 8.0)
		print("[pvp] a：%s" % ("%.2f 秒后被接波，进了对波" % ti if ti >= 0.0 else "8 秒里一直没进对波（对面没接上）"))
		air.demo_mash = 6.0
		if ti >= 0.0:
			await _wait(hub, 1.0)
			await _shot(hub, "clash_a")
		var te := await _until(hub, func() -> bool: return not air.in_clash(), 12.0)
		Input.action_release("air_shot")
		air.demo_mash = 0.0
		print("[pvp] RESULT 剧本=clash%s 角色=a 进了对波=%s 对波打了 %.1f 秒 结束后状态=%s 气血 %.0f" % ["-early" if early else "", ti >= 0.0, maxf(te, 0.0), air.state_name(), p.melee.hp])
	else:
		var hp0: float = p.melee.hp
		var tw := await _until(hub, func() -> bool: return air.warn_k() > 0.0, 10.0)
		print("[pvp] b：%s" % ("%.2f 秒后收到对波预警" % tw if tw >= 0.0 else "10 秒里没收到对波预警"))
		# 早接：预警窗口里；晚接：预警过了（1 秒）再等 1 秒 —— 这时候 a 的飞剑已经在往身上打了
		await _wait(hub, 0.4 if early else 2.0)
		var st_before: String = air.state_name()
		var can: bool = air.can_accept_clash()
		print("[pvp] b：要点「剑」了：这会儿状态=%s 气血 %.0f → %.0f 对方在连发=%s 能接波=%s" % [st_before, hp0, p.melee.hp, bool(pup.call("is_volleying")), can])
		var ok := false
		var tries := 0
		var t1 := _now()
		while _now() - t1 < 4.0 and not ok:
			air.press_shot()
			tries += 1
			await _wait(hub, 0.15)
			ok = air.in_clash()
		air.demo_mash = 6.0
		print("[pvp] b：点了 %d 下「剑」（%.2f 秒），进了对波=%s" % [tries, _now() - t1, ok])
		if ok:
			await _wait(hub, 1.0)
			await _shot(hub, "clash_b")
		var te := await _until(hub, func() -> bool: return not air.in_clash(), 12.0)
		air.demo_mash = 0.0
		print("[pvp] RESULT 剧本=clash%s 角色=b 收到预警=%s 点「剑」前的状态=%s 进了对波=%s（点了 %d 下）对波打了 %.1f 秒 结束后状态=%s 气血 %.0f" % ["-early" if early else "", tw >= 0.0, st_before, ok, tries,
				maxf(te, 0.0), air.state_name(), p.melee.hp])
		await _wait(hub, 1.5)


## clash2：两边都按住「剑」连发（a 先按，b 晚 0.7 秒也按住，不另外点）—— 两股剑流对上应该自动进对波。
## 顺带量 b 这边：a 连发期间被时停了多久（Engine.time_scale < 0.5 的真实时间）、收到几次预警、挨了多少飞剑
static func _clash2(hub, role: String, pup: Node3D) -> void:
	var p: Player = hub.player
	var air: AirMelee = p.air
	var is_a := role == "a"
	air.target = pup
	var warns := {"n": 0}
	var ev := func(k: String, _i: Dictionary) -> void:
		if k == "air_clash_warn":
			warns["n"] = int(warns["n"]) + 1
	p.melee.combat_event.connect(ev)
	var hold_b := not _has("--pvp-nohold")      # --pvp-nohold：b 不还手，只挨着（量时停 / 预警次数 / 掉血）
	await _wait(hub, 2.5 if is_a else 3.2)
	if is_a or hold_b:
		Input.action_press("air_shot")
	var t0 := _now()
	var slow := 0.0
	var hp0: float = p.melee.hp
	var t_in := -1.0
	var last := t0
	while _now() - t0 < 7.0:
		await hub.get_tree().process_frame
		var now := _now()
		if Engine.time_scale < 0.5:
			slow += now - last
		last = now
		if t_in < 0.0 and air.in_clash():
			t_in = now - t0
			air.demo_mash = 6.0
			break
	var st: String = air.state_name()
	var te := -1.0
	if t_in >= 0.0:
		te = await _until(hub, func() -> bool: return not air.in_clash(), 12.0)
	Input.action_release("air_shot")
	air.demo_mash = 0.0
	p.melee.combat_event.disconnect(ev)
	print("[pvp] RESULT 剧本=clash2 角色=%s 按住「剑」后 %s 进了对波=%s（对波打了 %.1f 秒）| 这 %.1f 秒里：被时停 %.2f 秒 收到预警 %d 次 掉血 %.0f 状态=%s 我在连发=%s 对方在连发=%s" % [role,
			("%.2f 秒" % t_in) if t_in >= 0.0 else "7 秒内都没", t_in >= 0.0, maxf(te, 0.0), (t_in if t_in >= 0.0 else 7.0), slow, int(warns["n"]), hp0 - p.melee.hp, st,
			p.caster.channeling, bool(pup.call("is_volleying"))])
	await _wait(hub, 1.0)


## 2026-11-25 英雄技能对真人（--pvp-rules=hero --pvp-hero-a=<id> --pvp-hero-b=<id>）：
## a 把自己这位英雄的 M1 / 四技能 / 觉醒 / 觉醒四式挨个朝 b 放两轮；b 第一轮一直按着护体、第二轮不防，逐帧记自己挨了什么。
## 看的是：打到真人身上算不算数（每招的判定结果）、破防 / 硬直 / 冻结过没过网、范围招打不打得到木偶、对面看得见画面（联机画面号有没有收到）。
static func _hero(hub, role: String, pup: Node3D) -> void:
	var p: Player = hub.player
	var duel = hub.duel
	var is_a := role == "a"
	var ev := {}
	p.melee.combat_event.connect(func(k: String, _i: Dictionary) -> void:
		ev[k] = int(ev.get(k, 0)) + 1)
	# 机器忙的时候（同时好几个隐藏窗口）开打前的倒数会拖过 run() 里等的那 8 秒：这里再等一次
	await _until(hub, func() -> bool: return duel.phase == duel.Ph.FIGHT, 40.0)
	p.enter_air_combat()
	await _wait(hub, 1.0)
	print("[pvp] %s：进入对决 phase=%d 空战=%s 英雄=%s" % [role, int(duel.phase), p.st == Player.St.AIR, p.hero_id])
	var t0 := _now()
	var A := p.air.A
	if not is_a:
		# b：前 28 秒按着护体，之后不防；记各状态最长持续、掉了多少血
		var longest := {}
		var cur := -1
		var cur_t := 0.0
		var lost := 0.0
		var hp_prev: float = p.melee.hp
		var guard_on := false
		while _now() - t0 < 110.0 and duel.phase == duel.Ph.FIGHT and is_instance_valid(pup):
			await hub.get_tree().process_frame
			duel.set("_t", 0.0)      # 别让对决到点结束（这套要跑一分多钟）
			if p.melee.hp < hp_prev:
				lost += hp_prev - p.melee.hp
			if p.melee.hp < 60.0:
				p.melee.hp = 100.0
			if p.st != Player.St.AIR and not p.dead:
				p.enter_air_combat()
			p.mp = maxf(p.mp, 80.0)
			var c: Vector3 = Arena.center(0)
			if Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length() > 30.0 or p.global_position.y > c.y + 30.0:
				p.global_position = c + Vector3(6.0, 6.0, 0.0)
				p.velocity = Vector3.ZERO
			var want := _now() - t0 < 50.0
			if want != guard_on:
				guard_on = want
				if want:
					Input.action_press("guard")
					p.air.press_guard()
				else:
					Input.action_release("guard")
					p.air.release_guard()
			elif want and p.air.state == A.IDLE:
				p.air.press_guard()
			var st: int = p.air.state
			if st != cur:
				cur = st
				cur_t = _now()
			var nm: String = p.air.state_name()
			longest[nm] = maxf(float(longest.get(nm, 0.0)), _now() - cur_t)
		Input.action_release("guard")
		print("[pvp] b 结果：掉血 %.0f 点；事件 %s；各状态最长持续 %s；霸体扛 %d" % [lost, str(ev), str(longest), p.air.stat_armor])
		return
	# a：两轮
	var names := ["M1", "E", "Z", "Q", "R", "觉醒", "觉E", "觉Z", "觉Q", "觉R"]
	for round_i in 2:
		for step in names.size():
			if duel.phase != duel.Ph.FIGHT or not is_instance_valid(pup):
				break
			duel.set("_t", 0.0)
			if p.st != Player.St.AIR:
				p.enter_air_combat()
			var pc: Vector3 = pup.global_position
			var back := (p.global_position - pc)
			back.y = 0.0
			back = back.normalized() if back.length() > 0.1 else Vector3.BACK
			p.global_position = pc + back * 4.5
			p.velocity = Vector3.ZERO
			p.air.target = pup
			p.mp = p.mp_max()
			for i in 4:
				(p.kit.get("cds") as Array)[i] = 0.0
				(p.kit.get("cds_aw") as Array)[i] = 0.0
			await _wait(hub, 0.5)
			var n0: int = p.air.stat_hits.size()
			var mark: int = n0
			var what: String = names[step]
			if step == 0:
				for k in p.air.ATK.size():
					p.air.press_attack()
					await _wait(hub, 0.27)
			elif step <= 4:
				if p.air.awake_t > 0.0:
					p.air.awake_t = 0.001
					await _wait(hub, 0.1)
				p.kit.call("press", step - 1)
			elif step == 5:
				p.air.awaken = 100.0
				p.air.press_awaken()
			else:
				if p.air.awake_t <= 0.0:
					p.air.awaken = 100.0
					p.air.press_awaken()
					await _wait(hub, 1.9)      # 觉醒演出（awaken_cine.gd）约 1.55 秒，演完才出得了招
				p.air.awake_t = maxf(p.air.awake_t, 6.0)
				p.kit.call("press", step - 6)
			var nm2: String = p.air.state_name()
			await _wait(hub, 0.3)
			var g := 0
			while p.air.state == A.ATTACK and g < 400:
				g += 1
				await hub.get_tree().process_frame
			await _wait(hub, 1.2)
			var res: Array = []
			var hits: Array = p.air.stat_hits
			for k in range(maxi(hits.size() - 14, 0), hits.size()):
				res.append("%s:%d" % [str((hits[k] as Array)[0]), int((hits[k] as Array)[2])])
			if not is_instance_valid(pup):
				print("[pvp] a：对手没了（对决结束 phase=%d），中止" % int(duel.phase))
				return
			print("[pvp] a 第 %d 轮 %s（%s）：最近判定 %s 木偶状态 %s 被保护=%s" % [round_i + 1, what, nm2, " ".join(res.slice(-8)), str(pup.call("state_name")),
					str(pup.call("protected"))])
			if _has("--pvp-shots") and step >= 1:
				await _shot(hub, "hero_%s_%d_%d" % [role, round_i, step])
			mark = hits.size()
	print("[pvp] a 结果：事件 %s；技能记录 %d 条" % [str(ev), (p.kit.get("log_lines") as Array).size()])


## 2026-11-27 化龙二期 C 觉醒驭龙（--pvp-rules=ride）：a 吃化龙（满级满觉醒）→ 觉醒 → 变成神龙绕着飞、三段攻击 + 摆尾打 b → 觉醒收掉缩回人形；
## b 不动，每 0.5 秒记一次 a 的木偶身上的神龙（有没有、多长、人身藏没藏、在不在缩）并拍图（_shots/preview/pvp_ride_b_*.jpg）
static func _ride(hub, role: String, pup: Node3D) -> void:
	var p: Player = hub.player
	var duel = hub.duel
	var is_a := role == "a"
	await _until(hub, func() -> bool: return duel.phase == duel.Ph.FIGHT, 40.0)
	p.enter_air_combat()
	await _wait(hub, 1.0)
	var t0 := _now()
	if not is_a:
		var seen := {"serp": 0, "len": 0.0, "hidden": 0, "n": 0, "shrink": 0}
		var k := 0
		var next := 0.0
		var hp_prev: float = p.melee.hp
		var lost := 0.0
		while _now() - t0 < 24.0 and duel.phase == duel.Ph.FIGHT and is_instance_valid(pup):
			await hub.get_tree().process_frame
			duel.set("_t", 0.0)
			if p.melee.hp < hp_prev:
				lost += hp_prev - p.melee.hp
			if p.melee.hp < 60.0:
				p.melee.hp = 100.0
			hp_prev = p.melee.hp
			if p.st != Player.St.AIR and not p.dead:
				p.enter_air_combat()
			if _now() - t0 < next:
				continue
			next += 0.5
			var sp: Variant = pup.get("_dr_serp")
			var has := sp is Node3D and is_instance_valid(sp)
			var ln := float((sp as Node3D).get("length_m")) if has else 0.0
			var hid := not bool((pup.get("hero") as Node3D).visible)
			seen["n"] = int(seen["n"]) + 1
			if has:
				seen["serp"] = int(seen["serp"]) + 1
				seen["len"] = maxf(float(seen["len"]), ln)
			if hid:
				seen["hidden"] = int(seen["hidden"]) + 1
			if bool(pup.get("_dr_shrink")):
				seen["shrink"] = int(seen["shrink"]) + 1
			print("[pvp] b %.1f 秒：对面的神龙 %s 长 %.1f 人身藏 %s 缩 %s 状态位 %d" % [_now() - t0, str(has), ln, str(hid), str(pup.get("_dr_shrink")), int(pup.get("flags"))])
			if has and k < 24:
				# 镜头转向对面那条龙（拍得到）
				var hc: Vector3 = (sp as Node3D).call("body_point", 0.3)
				var d := hc - p.center()
				hub.cam.yaw = atan2(-d.x, -d.z)
				hub.cam.pitch = clampf(atan2(d.y, maxf(Vector2(d.x, d.z).length(), 1.0)) - 0.15, -1.2, 0.9)
				if DisplayServer.get_name() != "headless":
					await RenderingServer.frame_post_draw
					var img: Image = hub.get_viewport().get_texture().get_image()
					if img != null:
						img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/pvp_ride_b_%02d.jpg" % k), 0.86)
				k += 1
		var ok := int(seen["serp"]) >= 6 and float(seen["len"]) > 20.0 and int(seen["hidden"]) >= 6 and int(seen["shrink"]) >= 1
		print("[pvp] b RESULT 驭龙远端 %s：看到神龙 %d / %d 次 最长 %.1f 米 人身藏 %d 次 缩回 %d 次 · 挨了 %.0f 血" % ["PASS" if ok else "FAIL", int(seen["serp"]), int(seen["n"]),
				float(seen["len"]), int(seen["hidden"]), int(seen["shrink"]), lost])
		return
	# a：吃化龙 → 觉醒驭龙
	var store: GDScript = load("res://scripts/inherit/inherit_store.gd")
	store.call("grant", "hualong", 1, 0, true)
	var e: Dictionary = ((store.call("data") as Dictionary)["owned"] as Dictionary)["hualong"]
	e["lv"] = 30
	e["aw"] = 4
	(store.call("data") as Dictionary)["bound"] = "hualong"
	(store.call("data") as Dictionary)["eq"] = "hualong"
	var fr: Node = p.fruit
	fr.call("equipped_id", true)
	fr.call("refresh", "hualong")
	fr.set("cd_t", 0.0)
	var ate := bool(fr.call("eat"))
	await _wait(hub, 1.6)
	duel.set("_t", 0.0)
	p.air.awaken = 100.0
	var aw := bool(p.air.press_awaken())
	var rode := await _until(hub, func() -> bool: return p.air.riding(), 6.0)
	print("[pvp] a：吃化龙 %s 觉醒 %s %.1f 秒后驭龙 %s" % [str(ate), str(aw), rode, str(p.air.riding())])
	p.air.awake_t = maxf(p.air.awake_t, 30.0)
	var c: Vector3 = Arena.center(0)
	# 绕着台子飞两圈（前 + 右），中间升一下
	Input.action_press("move_forward")
	Input.action_press("move_right")
	var t1 := _now()
	while _now() - t1 < 5.0:
		await hub.get_tree().process_frame
		duel.set("_t", 0.0)
		if Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length() > 40.0:
			p.global_position = c + Vector3(0.0, 8.0, 12.0)
		if _now() - t1 > 2.0 and _now() - t1 < 2.8:
			Input.action_press("jump")
		else:
			Input.action_release("jump")
	Input.action_release("move_forward")
	Input.action_release("move_right")
	Input.action_release("jump")
	# 回到 b 跟前：三段 + 摆尾
	var pc: Vector3 = pup.global_position
	p.global_position = pc + Vector3(0.0, 3.0, 16.0)
	p.air.target = pup
	await _wait(hub, 0.6)
	for i in 3:
		duel.set("_t", 0.0)
		p.air.press_attack()
		await _wait(hub, 0.55)
	await _wait(hub, 1.0)
	(p.kit.get("cds_aw") as Array)[2] = 0.0
	p.kit.call("press", 2)
	await _wait(hub, 2.0)
	var r: Node = p.get_node_or_null("DragonRider")
	var st: Variant = r.get("stat") if r != null else {}
	# 收：觉醒结束，龙缩回人形
	p.air.awake_t = 0.5
	await _wait(hub, 2.5)
	print("[pvp] a RESULT 驭龙：%s 驭龙统计 %s 收回后人身 %s 化龙 %s" % ["PASS" if ate and aw and rode >= 0.0 else "FAIL", str(st), str(p.visual.visible), str(fr.get("active"))])



## fsum（2026-11-30 化龙三期 §四，工作者 S）：a 吃化龙（Lv30）、在 b 跟前放 R 召出飞龙 → 飞龙自己去打 b；b 先站着挨 4 秒，再连按「攻」打飞龙（的木偶）直到打散。
## 两边各打一行 RESULT：a = 飞龙打中 b 几下、被别人打掉多少、怎么收的；b = 看到木偶没有、挨了几下（来源认没认成龙的木偶）、几秒打散、木偶动得顺不顺
static func _fsum_puppet(hub, peer: int) -> Node3D:
	for n: Node in hub.get_tree().get_nodes_in_group("combatants"):
		if is_instance_valid(n) and bool(n.get("puppet")) and int(n.get("owner_peer")) == peer and bool(n.call("is_alive")):
			return n as Node3D
	return null


static func _fsum(hub, role: String, pup: Node3D) -> void:
	var p: Player = hub.player
	var duel = hub.duel
	var is_a := role == "a"
	await _until(hub, func() -> bool: return duel.phase == duel.Ph.FIGHT, 40.0)
	p.enter_air_combat()
	await _wait(hub, 1.0)
	if is_a:
		var store: GDScript = load("res://scripts/inherit/inherit_store.gd")
		store.call("grant", "hualong", 1, 0, true)
		var e: Dictionary = ((store.call("data") as Dictionary)["owned"] as Dictionary)["hualong"]
		e["lv"] = 30
		e["aw"] = 0
		(store.call("data") as Dictionary)["bound"] = "hualong"
		(store.call("data") as Dictionary)["eq"] = "hualong"
		var fr: Node = p.fruit
		fr.call("equipped_id", true)
		fr.call("refresh", "hualong")
		fr.set("cd_t", 0.0)
		var ate := bool(fr.call("eat"))
		await _wait(hub, 1.8)
		duel.set("_t", 0.0)
		p.global_position = pup.global_position + Vector3(0.0, 0.6, 10.0)
		p.velocity = Vector3.ZERO
		p.air.target = pup
		await _wait(hub, 0.4)
		(p.kit.get("cds") as Array)[3] = 0.0
		p.kit.call("press", 3)
		await _wait(hub, 0.8)
		var s: Node3D = p.kit.call("summon_node")
		var t1 := _now()
		while _now() - t1 < 24.0 and is_instance_valid(s) and bool(s.call("alive_or_coming")) and duel.phase == duel.Ph.FIGHT:
			await hub.get_tree().process_frame
			duel.set("_t", 0.0)
			fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 5.0))
			if p.melee.hp < 60.0:
				p.melee.hp = 100.0
			if p.st != Player.St.AIR and not p.dead:
				p.enter_air_combat()
		var st: Dictionary = s.get("stat") if is_instance_valid(s) else {}
		var ok: bool = ate and is_instance_valid(s) and int(st.get("hits", 0)) >= 2 and str(st.get("targets", [])).contains("player:") \
				and str(st.get("end", "")) == "killed" and int(st.get("hit_by", 0)) >= 2
		print("[pvp] a RESULT 飞龙 %s：吃化龙 %s · 目标 %s · 出手 %s 命中 %d 下（%.2f 单位）· 被打 %d 下掉 %.2f / %.2f 单位 · 打了 %.1f 秒 收尾 %s" % [
				"PASS" if ok else "FAIL", str(ate), str(st.get("targets", [])), str(st.get("attacks", {})), int(st.get("hits", 0)), float(st.get("dealt_u", 0.0)),
				int(st.get("hit_by", 0)), float(st.get("taken_u", 0.0)), float(s.get("max_hp")) if is_instance_valid(s) else -1.0, float(st.get("hunt", 0.0)), str(st.get("end", ""))])
		await _wait(hub, 2.0)
		return
	# b：等对面的飞龙木偶出来
	var a_peer := int(pup.call("pvp_peer"))
	var t0 := _now()
	var sp: Node3D = null
	while _now() - t0 < 14.0 and sp == null:
		await hub.get_tree().process_frame
		duel.set("_t", 0.0)
		sp = _fsum_puppet(hub, a_peer)
	if sp == null:
		print("[pvp] b RESULT 飞龙远端 FAIL：等了 %.1f 秒没看到飞龙木偶" % (_now() - t0))
		return
	var foe := bool(sp.call("is_foe"))
	var in_t := ((load("res://scripts/spell_projectile.gd") as GDScript).call("targets", hub.get_tree()) as Array).has(sp)
	var lost := 0.0
	var hurt_n := 0
	var threat_sum := false
	var hp_prev2: float = p.melee.hp
	var last := sp.global_position
	var steps: Array = []
	var jdbg := 0
	var last_st := {}
	var k := 0
	var next_shot := 0.0
	var t_seen := _now()
	var t_hit0 := -1.0
	var killed_t := -1.0
	var pressed := 0
	var press_next := 0.0
	var hp_k0 := float(sp.call("hp_ratio"))
	var hp_k_min := hp_k0
	while _now() - t_seen < 20.0 and duel.phase == duel.Ph.FIGHT:
		await hub.get_tree().process_frame
		duel.set("_t", 0.0)
		if p.melee.hp < hp_prev2 - 0.01:
			lost += hp_prev2 - p.melee.hp
			hurt_n += 1
		if p.melee.hp < 60.0:
			p.melee.hp = 100.0
		hp_prev2 = p.melee.hp
		if p.st != Player.St.AIR and not p.dead:
			p.enter_air_combat()
		if is_instance_valid(sp):
			last_st = (sp.get("stat") as Dictionary).duplicate()
		if not is_instance_valid(sp) or not bool(sp.call("is_alive")):
			if killed_t < 0.0:
				killed_t = _now() - t_hit0 if t_hit0 > 0.0 else -1.0
			break
		if p.threat.has(sp):
			threat_sum = true
		var now := _now()
		var pos := sp.global_position
		# 帧间隔用引擎这一帧的 delta（木偶自己就按它走）；自检循环里截图会让两次取样之间的真实时间忽长忽短，按墙上时钟除会冒出假的「跳变」
		var fdt: float = hub.get_process_delta_time()
		if fdt > 1e-5:
			steps.append([fdt, pos.distance_to(last)])
			var vj := pos.distance_to(last) / maxf(fdt, 0.008)
			if vj > 70.0 and jdbg < 6:
				jdbg += 1
				var sn: Array = sp.get("_snaps")
				print("[pvp] b 跳变 帧 %.3f 秒 位移 %.2f 米 · 快照 %d 个 · 动作 %d" % [fdt, pos.distance_to(last), sn.size(), int(sp.get("act"))])
		last = pos
		hp_k_min = minf(hp_k_min, float(sp.call("hp_ratio")))
		var el := now - t_seen
		if el > 4.0:
			# 开打：锁住飞龙、连按「攻」
			if t_hit0 < 0.0:
				t_hit0 = now
			p.air.target = sp
			if now >= press_next:
				press_next = now + 0.11
				p.air.press_attack()
				pressed += 1
		if el >= next_shot and k < 16 and DisplayServer.get_name() != "headless":
			next_shot = el + 0.7
			var hc: Vector3 = sp.call("center")
			var d := hc - p.center()
			hub.cam.yaw = atan2(-d.x, -d.z)
			hub.cam.pitch = clampf(atan2(d.y, maxf(Vector2(d.x, d.z).length(), 1.0)) - 0.15, -1.2, 0.9)
			await RenderingServer.frame_post_draw
			var img: Image = hub.get_viewport().get_texture().get_image()
			if img != null:
				img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/pvp_fsum_b_%02d.jpg" % k), 0.86)
			k += 1
	# 顺不顺：每帧位移 ÷ 这一帧的 delta（至少按 8 毫秒算），快过 70 米 / 秒（龙最快冲 44）= 跳了一下
	var jumps := 0
	var vmax := 0.0
	for stp: Array in steps:
		var v := float(stp[1]) / maxf(float(stp[0]), 0.008)
		vmax = maxf(vmax, v)
		if v > 70.0:
			jumps += 1
	# 木偶自己记的（按它每帧真正用的 dt）：上面那份是自检循环两次取样之间的，截图会让取样跨帧，只当参考
	var pst: Dictionary = sp.get("stat") if is_instance_valid(sp) else last_st
	var pj := int(pst.get("jumps", 0))
	var ok: bool = foe and in_t and hurt_n >= 2 and threat_sum and killed_t > 0.0 and pj <= 2
	print("[pvp] b RESULT 飞龙远端 %s：木偶敌对 %s 在索敌里 %s · 挨龙打 %d 次 共 %.0f 血（来源认成龙 %s）· 打它 %d 下 %.1f 秒打散（血 %.2f → %.2f）· 动得顺：木偶 %d 帧里跳 %d 帧、最快 %.0f 米 / 秒、外推 %d 帧、延后 %.2f 秒（取样口径 %d / %d、%.0f）" % [
			"PASS" if ok else "FAIL", str(foe), str(in_t), hurt_n, lost, str(threat_sum), pressed, killed_t, hp_k0, hp_k_min, int(pst.get("frames", 0)), pj,
			float(pst.get("vmax", 0.0)), int(pst.get("extrap", 0)), float(sp.get("_lag")) if is_instance_valid(sp) else -1.0, jumps, steps.size(), vmax])
	await _wait(hub, 1.5)



# ---------- 2026-11-30 化龙三期 §五（工作者 G）：--pvp-rules=gulp ----------
## a：吃化龙（满级满觉醒）→ 觉醒驭龙 →
##   第 1 回：先在驭龙中直接叫 b 叼住 1 秒、之后不管（b 那边到点自己放开 = 超时）；再把龙头摆到 b 跟前 14 米按 R：索敌 → 冲过去 → 叼住 → 拔高 → 咬着砸地
##   第 2 回：再吃再觉醒再按 R，叼住拔高的那一下直接退出（掉线：b 那边木偶没了要立刻放开）
## b：不动；逐帧看自己是不是被叼着（air_melee.dragon_held）、离 a 木偶的龙嘴多远、每次放开的原因、砸地那一下掉了多少血，拍图 _shots/preview/pvp_gulp_b_*.jpg
static func _gulp(hub, role: String, pup: Node3D) -> void:
	var p: Player = hub.player
	var duel = hub.duel
	await _until(hub, func() -> bool: return duel.phase == duel.Ph.FIGHT, 40.0)
	p.enter_air_combat()
	await _wait(hub, 1.0)
	if role != "a":
		await _gulp_b(hub, p, duel, pup)
		return
	var store: GDScript = load("res://scripts/inherit/inherit_store.gd")
	store.call("grant", "hualong", 1, 0, true)
	var e: Dictionary = ((store.call("data") as Dictionary)["owned"] as Dictionary)["hualong"]
	e["lv"] = 30
	e["aw"] = 4
	(store.call("data") as Dictionary)["bound"] = "hualong"
	(store.call("data") as Dictionary)["eq"] = "hualong"
	var fr: Node = p.fruit
	var nt: Node = pup.get("net")
	var peer := int(pup.call("pvp_peer"))
	for round_i in 2:
		fr.call("equipped_id", true)
		fr.call("refresh", "hualong")
		fr.set("cd_t", 0.0)
		fr.set("weak_t", 0.0)
		if p.st != Player.St.AIR:
			p.enter_air_combat()
		if p.air.state == p.air.A.ATTACK:
			p.air._to_idle()
		var ate := bool(fr.call("eat"))
		await _gulp_keep(hub, duel, 1.8)
		var aw := false
		var why0 := ""
		for k in 40:      # 上一回砸完人落在坑边（可能还在地上 / 收招里）：进空战、收招，再觉醒
			if p.st != Player.St.AIR:
				p.enter_air_combat()
			if p.air.state == p.air.A.ATTACK:
				p.air._to_idle()
			p.air.awaken = 100.0
			aw = bool(p.air.press_awaken())
			if aw:
				break
			why0 = "st=%d air=%s awake_t=%.2f dash=%s" % [p.st, p.air.state_name(), p.air.awake_t, str(p.is_dashing())]
			await _gulp_keep(hub, duel, 0.1)
		if not aw:
			print("[pvp] a：觉醒不了（%s）" % why0)
		var rode := await _until(hub, func() -> bool:
			duel.set("_t", 0.0)
			return p.air.riding() and p.get_node_or_null("DragonRider") != null and int(p.get_node("DragonRider").get("ph")) == 2, 8.0)
		p.air.awake_t = maxf(p.air.awake_t, 30.0)
		print("[pvp] a 第 %d 回：吃化龙 %s 觉醒 %s %.1f 秒后驭龙 %s" % [round_i + 1, str(ate), str(aw), rode, str(p.air.riding())])
		if round_i == 0:
			_gulp_place(hub, p, pup, 9.0)
			await _gulp_keep(hub, duel, 0.4)
			nt.call("send_dragon_hold", peer, 1, 1.0)      # 只叼不放：b 那边 1 秒后自己放开（超时）
			print("[pvp] a：发了只叼不放（1 秒）")
			await _gulp_keep(hub, duel, 2.4)
		_gulp_place(hub, p, pup, 14.0)
		await _gulp_keep(hub, duel, 0.25)
		_gulp_place(hub, p, pup, 14.0)
		(p.kit.get("cds_aw") as Array)[3] = 0.0
		var dk: Node = p.kit
		p.kit.call("press", 3)
		var gs: Dictionary = {}
		var t0 := _now()
		var chomp_at := -1.0
		while _now() - t0 < 7.0:
			await hub.get_tree().process_frame
			duel.set("_t", 0.0)
			var r: Node = p.get_node_or_null("DragonRider")
			if r != null and is_instance_valid(r):
				gs = (r.get("gulp_stat") as Dictionary).duplicate()
				if str(r.get("_act")) == "chomp" and chomp_at < 0.0:
					chomp_at = _now() - t0
			if round_i == 1 and chomp_at >= 0.0 and _now() - t0 > chomp_at + 0.3:
				break
			if round_i == 0 and not bool(fr.get("active")) and p.air.awake_t <= 0.0 and _now() - t0 > 1.0:
				break
		var ks: Dictionary = dk.get("stat")
		var ds: Dictionary = nt.get("dhold_stat")
		if round_i == 0:
			var ok0 := int(gs.get("hit", 0)) >= 1 and str(ks.get("gulp_release")) == "slam" and int(ks.get("gulp_slam", 0)) >= 1 and str(fr.get("last_end")) == "finisher"
			print("[pvp] a RESULT 吞咬砸地 %s：%.2f 秒咬中 · 吞咬 %s · 放开 %s 砸中 %s 被拒 %s · 网络 %s · 结束 %s" % ["PASS" if ok0 else "FAIL", chomp_at, str(gs),
					str(ks.get("gulp_release")), str(ks.get("gulp_slam", 0)), str(ks.get("gulp_refused", 0)), str(ds), str(fr.get("last_end"))])
			await _gulp_keep(hub, duel, 2.5)
		else:
			var holding := dk.call("gulp_holding") != null
			nt.call("leave")      # 掉线：直接断开这间房（b 那边对面的木偶被收掉 → 放开）
			var t2 := _now()
			while _now() - t2 < 2.5:
				await hub.get_tree().process_frame
			var ks2: Dictionary = dk.get("stat")
			var ok1 := chomp_at >= 0.0 and holding and dk.call("gulp_holding") == null and not bool(fr.get("active"))
			print("[pvp] a RESULT 叼住时掉线 %s：%.2f 秒咬中、叼着 %s · 断开后 2.5 秒：还叼着 %s 化龙 %s 结束 %s 放开原因 %s" % ["PASS" if ok1 else "FAIL", chomp_at,
					str(holding), str(dk.call("gulp_holding") != null), str(fr.get("active")), str(fr.get("last_end")), str(ks2.get("gulp_release"))])
			return


## 驭龙中把龙头摆到 b（木偶）跟前 dist 米、高 4 米、朝他
static func _gulp_place(hub, p: Player, pup: Node3D, dist: float) -> void:
	var to: Vector3 = pup.global_position - p.global_position
	var f := Vector3(to.x, 0.0, to.z).normalized() if Vector2(to.x, to.z).length() > 0.5 else Vector3.FORWARD
	var head: Vector3 = pup.call("center") - f * dist + Vector3.UP * 4.0
	p.global_position = head - Vector3.UP * 0.95
	p.velocity = Vector3.ZERO
	var r: Node = p.get_node_or_null("DragonRider")
	if r != null:
		r.set("h_yaw", atan2(-f.x, -f.z))
		r.set("h_pitch", 0.0)
		r.set("spd", 0.0)
		r.call("warp_reset")
	hub.cam.snap(atan2(-f.x, -f.z), -0.3, 9.0)


static func _gulp_keep(hub, duel, sec: float) -> void:
	var t1 := _now() + sec
	while _now() < t1:
		duel.set("_t", 0.0)
		await hub.get_tree().process_frame


static func _gulp_b(hub, p: Player, duel, pup: Node3D) -> void:
	var t0 := _now()
	var held_prev := false
	var events: Array = []
	var max_gap := 0.0
	var held_frames := 0
	var hp_prev: float = p.melee.hp
	var lost := 0.0
	var slam_at := -1.0
	var slam_lost := 0.0
	var gone_at := -1.0
	var shots := 0
	var next_shot := 0.0
	while _now() - t0 < 80.0:
		await hub.get_tree().process_frame
		if duel.phase == duel.Ph.FIGHT:
			duel.set("_t", 0.0)
		var hp: float = p.melee.hp
		var drop := maxf(hp_prev - hp, 0.0)
		lost += drop
		if slam_at >= 0.0 and _now() - slam_at < 1.2:
			slam_lost += drop
		if p.st != Player.St.AIR and not p.dead:
			p.enter_air_combat()
		var held := bool(p.air.dragon_held())
		if held:
			held_frames += 1
			if is_instance_valid(pup) and int(p.air.dragon_stat["frames"]) > 3:
				max_gap = maxf(max_gap, p.center().distance_to(pup.call("dragon_mouth")))
			if DisplayServer.get_name() != "headless" and shots < 24 and _now() - t0 >= next_shot and is_instance_valid(pup):
				next_shot = _now() - t0 + 0.12
				await RenderingServer.frame_post_draw
				var img: Image = hub.get_viewport().get_texture().get_image()
				if img != null:
					img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/pvp_gulp_b_%02d.jpg" % shots), 0.86)
				shots += 1
		if held != held_prev:
			var drop2 := 0.0
			if not held:
				await hub.get_tree().process_frame      # 放开的原因：状态被别的事改掉时 air_melee 下一帧才记
				await hub.get_tree().process_frame
				drop2 = maxf(hp - p.melee.hp, 0.0)      # 砸地那一下 _hit 和「放开」同一包到：这两帧里掉的也算
				lost += drop2
			var why := "" if held else str(p.air.dragon_stat["released"])
			events.append("叼住" if held else "放开:" + why)
			print("[pvp] b %.1f 秒：%s（叼了 %.2f 秒、贴龙嘴 %d 帧）· 血 %.0f" % [_now() - t0, "被叼住" if held else "放开（%s）" % why,
					float(p.air.dragon_stat["held_t"]), int(p.air.dragon_stat["frames"]), p.melee.hp])
			if not held and (why == "slam" or why == "hit"):
				slam_at = _now()
				slam_lost += drop + drop2
			held_prev = held
		if p.melee.hp < 60.0:
			p.melee.hp = 100.0
		hp_prev = p.melee.hp
		if not is_instance_valid(pup) or duel.phase != duel.Ph.FIGHT:
			if gone_at < 0.0:
				gone_at = _now()
			if _now() - gone_at > 1.5 and not held:
				break
	var seq := ",".join(events)
	var ok := events.size() >= 6 and str(events[1]) == "放开:timeout" and (str(events[3]) == "放开:slam" or str(events[3]) == "放开:hit") \
			and (str(events[5]) == "放开:gone" or str(events[5]) == "放开:not_dragon" or str(events[5]) == "放开:off") and slam_lost > 0.0 and max_gap < 3.0
	print("[pvp] b RESULT 被叼 %s：经过 %s · 叼着 %d 帧、离对面龙嘴最远 %.2f 米 · 砸地掉血 %.1f（总共 %.1f）· 拒绝 %d · 网络 %s" % ["PASS" if ok else "FAIL", seq, held_frames,
			max_gap, slam_lost, lost, int(p.air.dragon_stat["refused"]), str((pup.get("net") as Node).get("dhold_stat")) if is_instance_valid(pup) else "（木偶已没）"])


# ---------- 2026-12-01 法诀斗法（scripts/fajue/）：两个真人互丢法诀 ----------
## 时间线（两边都从开打算起，各自按自己的时钟走）：
##   0 ~ 6 秒   a 朝 b 一直放飞剑，b 不动 → b 掉血；b 身上看得到 a 的诀盘（读诀）
##   6 ~ 12 秒  a 接着放，b 按住「御」→ b 挡下、不掉血、扣灵力
##   12 ~ 18 秒 两边对着放 → 半路对撞
##   18 ~ 26 秒 a 放，b 在剑到身前时按「御」→ 弹反，a 挨自己的剑
static func _fajue(hub, role: String, pup: Node3D) -> void:
	var p: Player = hub.player
	var duel = hub.duel
	var is_a := role == "a"
	await _until(hub, func() -> bool: return duel.phase == duel.Ph.FIGHT, 40.0)
	p.enter_air_combat()
	await _wait(hub, 1.0)
	var fj: Node = p.get("fajue")
	if fj == null:
		print("[pvp] %s RESULT 法诀 FAIL：主角身上没有法诀节点" % role)
		return
	var Store: GDScript = load("res://scripts/fajue/fj_store.gd")
	Store.call("force", ["sword", "sword", "sword"], 3)
	Store.call("force_xinfa", [])
	fj.call("reload")
	var guard: Node = fj.get("guard")
	var clash: Node = (load("res://scripts/fajue/fj_clash.gd") as GDScript).call("inst")
	var Peers: GDScript = load("res://scripts/fajue/fj_peers.gd")
	var lost := [0.0, 0.0, 0.0, 0.0]
	var casts := [0, 0, 0, 0]
	var clash0 := int(clash.get("clashes"))
	var clash_c := 0
	var saw_wheel := false
	var blocked0 := int(guard.get("blocked"))
	var parried0 := int(guard.get("parried"))
	var absorbed0 := int(guard.get("absorbed"))
	var mp_b := 0.0
	var hp_prev: float = p.melee.hp
	var holding := false
	var pressed_at := -10.0
	var t0 := _now()
	var ph := 0
	while _now() - t0 < 26.0 and duel.phase == duel.Ph.FIGHT and is_instance_valid(pup):
		await hub.get_tree().process_frame
		duel.set("_t", 0.0)
		var t := _now() - t0
		ph = 0 if t < 6.0 else (1 if t < 12.0 else (2 if t < 18.0 else 3))
		if p.melee.hp < hp_prev:
			lost[ph] += hp_prev - p.melee.hp
		if p.melee.hp < 60.0:
			p.melee.hp = 100.0
		hp_prev = p.melee.hp
		if p.st != Player.St.AIR and not p.dead:
			p.enter_air_combat()
		# 一直对着对手（挡要正面）
		var to: Vector3 = pup.call("center") - p.center()
		p.air.set("face_yaw", atan2(-to.x, -to.z))
		p.air.target = pup
		var shoot := is_a or ph == 2
		# 弹反那一段 a 隔 1.6 秒才放一发（不然它自己接连放出去的剑会在半路把弹回来的那柄撞掉）
		if is_a and ph == 3 and _now() - pressed_at < 1.6:
			shoot = false
		if shoot:
			p.mp = maxf(p.mp, p.mp_max() * 0.8)
			if float(fj.get("cd")) <= 0.0:
				if is_a and ph == 3:
					pressed_at = _now()
				var c0 := int(fj.get("casts"))
				fj.call("press")
				casts[ph] += int(fj.get("casts")) - c0
		if not is_a:
			if ph == 0 and not saw_wheel:
				var w: Variant = Peers.call("wheel_of", pup)
				saw_wheel = w != null and is_instance_valid(w)
			var want_hold := ph == 1
			if want_hold != holding:
				holding = want_hold
				if holding:
					mp_b = p.mp
					Input.action_press("guard")
				else:
					Input.action_release("guard")
			if ph == 1:
				p.mp = maxf(p.mp, 60.0)
			if ph == 3 and _now() - pressed_at > 0.5:
				for v: Variant in (load("res://scripts/fajue/fj_clash.gd") as GDScript).call("live"):
					if is_instance_valid(v) and int((v as Node).call("team")) == 1 and (v as Node3D).global_position.distance_to(p.center()) < 4.2:
						guard.call("press")
						pressed_at = _now()
						break
		if ph == 2:
			clash_c = int(clash.get("clashes")) - clash0
	Input.action_release("guard")
	var blocked := int(guard.get("blocked")) - blocked0
	var parried := int(guard.get("parried")) - parried0
	var absorbed := int(guard.get("absorbed")) - absorbed0
	print("[pvp] %s 法诀：放 %s 掉血 %s；对撞 %d 回；挡 %d 弹 %d 抵消 %d；看到对面的诀盘=%s" % [role, str(casts),
			str(lost.map(func(x: float) -> String: return "%.1f" % x)), clash_c, blocked, parried, absorbed, str(saw_wheel)])
	var ok := true
	var why: Array = []
	if is_a:
		if int(casts[0]) < 3:
			ok = false
			why.append("前 6 秒没放出几发")
		if float(lost[3]) <= 0.0:
			ok = false
			why.append("对面弹反了我却没挨到")
	else:
		if float(lost[0]) <= 0.0:
			ok = false
			why.append("法诀打真人不掉血")
		if not saw_wheel:
			ok = false
			why.append("看不到对面的诀盘")
		if blocked < 1 or float(lost[1]) > 3.0:
			ok = false
			why.append("按住御没挡住（挡 %d，掉 %.1f）" % [blocked, float(lost[1])])
		if parried < 1:
			ok = false
			why.append("弹反没弹到")
	if clash_c < 1:
		ok = false
		why.append("对放没撞上")
	print("[pvp] %s RESULT 法诀 %s %s" % [role, "PASS" if ok else "FAIL", "；".join(why)])



## 二期：躲得掉。a 一直放，b 按时间段 躲 / 不躲（不躲的那段证明这一招本来打得中）：
##   0 ~ 9 秒  追魂飞剑，b 在剑到身前 7 米时侧闪 7 米 → 不掉血
##   9 ~ 13 秒 追魂飞剑，b 不躲 → 掉血
##   13 ~ 22 秒 天降飞剑，b 看见红圈 0.35 秒后闪 6 米 → 不掉血
##   22 ~ 27 秒 天降飞剑，b 不躲 → 掉血
static func _fajue2(hub, role: String, pup: Node3D) -> void:
	var p: Player = hub.player
	var duel = hub.duel
	var is_a := role == "a"
	await _until(hub, func() -> bool: return duel.phase == duel.Ph.FIGHT, 40.0)
	p.enter_air_combat()
	await _wait(hub, 1.0)
	var fj: Node = p.get("fajue")
	var Store: GDScript = load("res://scripts/fajue/fj_store.gd")
	var Clash: GDScript = load("res://scripts/fajue/fj_clash.gd")
	Store.call("force_xinfa", [])
	Store.call("force", ["seek", "sword", "seek", "sword", "seek", "sword"], 6)
	fj.call("reload")
	var lost := [0.0, 0.0, 0.0, 0.0]
	var dodges := [0, 0, 0, 0]
	var warns := 0
	var hp_prev: float = p.melee.hp
	var t0 := _now()
	var ph := 0
	var last_shot := -10.0
	var warn_at := -1.0
	var stepped := -10.0
	var dir_sign := 1.0
	var home := p.global_position
	while _now() - t0 < 27.0 and duel.phase == duel.Ph.FIGHT and is_instance_valid(pup):
		await hub.get_tree().process_frame
		duel.set("_t", 0.0)
		var t := _now() - t0
		var nph := 0 if t < 9.0 else (1 if t < 13.0 else (2 if t < 22.0 else 3))
		if nph != ph and nph == 2 and is_a:
			Store.call("force", ["sky", "sword", "sky", "sword", "sky", "sword"], 6)
			fj.call("reload")
		ph = nph
		if p.melee.hp < hp_prev:
			lost[ph] += hp_prev - p.melee.hp
		if p.melee.hp < 60.0:
			p.melee.hp = 100.0
		hp_prev = p.melee.hp
		if p.st != Player.St.AIR and not p.dead:
			p.enter_air_combat()
		var to: Vector3 = pup.call("center") - p.center()
		p.air.set("face_yaw", atan2(-to.x, -to.z))
		p.air.target = pup
		if is_a:
			p.mp = maxf(p.mp, p.mp_max() * 0.8)
			if _now() - last_shot > 1.8 and float(fj.get("cd")) <= 0.0:
				fj.call("press")
				last_shot = _now()
			continue
		# b
		var flat := Vector3(to.x, 0.0, to.z).normalized()
		var side := flat.cross(Vector3.UP).normalized()
		if ph == 0:
			for v: Variant in Clash.call("live"):
				if is_instance_valid(v) and int((v as Node).call("team")) == 1 and (v as Node3D).global_position.distance_to(p.center()) < 7.0 						and _now() - stepped > 0.6:
					p.global_position += side * 7.0 * dir_sign
					dir_sign = -dir_sign
					stepped = _now()
					dodges[0] += 1
					break
		elif ph == 2:
			var red := false
			for n: Node in Vfx.root.get_children():
				if n.has_meta("fj_warn") and bool(n.get_meta("fj_warn")):
					red = true
			if red and warn_at < 0.0:
				warn_at = _now()
				warns += 1
			if not red:
				warn_at = -1.0
			if warn_at > 0.0 and _now() - warn_at > 0.35 and _now() - stepped > 0.9:
				p.global_position += side * 6.0 * dir_sign
				dir_sign = -dir_sign
				stepped = _now()
				dodges[2] += 1
		elif ph == 3:
			var red3 := false
			for n: Node in Vfx.root.get_children():
				if n.has_meta("fj_warn") and bool(n.get_meta("fj_warn")):
					red3 = true
			if red3 and warn_at < 0.0:
				warn_at = _now()
				warns += 1
			if not red3:
				warn_at = -1.0
	print("[pvp] %s 法诀二期：掉血 %s；闪 %s；看到红圈 %d 次" % [role, str(lost.map(func(x: float) -> String: return "%.1f" % x)), str(dodges), warns])
	if is_a:
		print("[pvp] a RESULT 法诀二期 PASS（a 只管放）")
		return
	var ok := true
	var why: Array = []
	if int(dodges[0]) < 2 or float(lost[0]) > 2.5:
		ok = false
		why.append("闪身没甩掉追魂（闪 %d，掉 %.1f）" % [int(dodges[0]), float(lost[0])])
	if float(lost[1]) <= 0.0:
		ok = false
		why.append("不躲时追魂没打中")
	if warns < 2:
		ok = false
		why.append("没看到天降的红圈")
	if int(dodges[2]) < 2 or float(lost[2]) > 2.5:
		ok = false
		why.append("看圈躲天降没躲掉（闪 %d，掉 %.1f）" % [int(dodges[2]), float(lost[2])])
	if float(lost[3]) <= 0.0:
		ok = false
		why.append("不躲时天降没打中")
	print("[pvp] b RESULT 法诀二期 %s %s" % ["PASS" if ok else "FAIL", "；".join(why)])



# ---------- 2026-12-01 法诀斗法三期：组合矩阵 ----------
## 每一轮两边各拿一条诀链（+ 心法），开打 FJ_MX_FIGHT 秒：都是能放就放（灵力不补 —— 贪的诀链会哑火），d = 守方的防守脚本
##   （"" 不防；"bot" = 剑到身前 3.4 米按四成概率弹反，身前 10 米内同时有三道以上就按住御半秒）。
## 两边按「开打后过了多久」对齐轮次（各自的时钟，差不了几帧）。每轮每边打一行 [mx] JSON：掉血、出手 / 哑火、对撞、阵拦、挡 / 弹 / 抵、
## 最大一下、最长连续受制、帧耗时、诀链里认出来的神通；b 每轮在第 2.5 / 5.5 / 8.5 / 11.5 秒各拍一张（_shots/preview/mx_rNN_k.jpg）。
## 汇总：python -I _tasks/fajue/mx_report.py <标签>
const FJ_MX_FIGHT := 12.0
const FJ_MX_PREP := 1.2
const FJ_MX := [
	{"n": "三才对三才", "a": ["tri", "sword", "ice"], "b": ["tri", "sword", "ice"]},
	{"n": "万剑归宗 vs 周天剑阵", "a": ["tri", "tri", "seek", "sword", "ice", "ice"], "b": ["orbit", "tri", "sword", "sword"]},
	{"n": "天剑 vs 冰魄神针", "a": ["sky", "giant", "sword", "ice"], "b": ["tri", "swift", "ice", "sword"]},
	{"n": "回风剑轮 vs 剑冢驻阵", "a": ["boomer", "giant", "sword"], "b": ["linger", "sword", "tri", "sword"]},
	{"n": "玄冰狱 vs 剑冰合璧", "a": ["sky", "linger", "ice"], "b": ["twin", "sword", "ice"]},
	{"n": "九霄冰陨 vs 回风穿云", "a": ["sky", "tri", "tri", "ice"], "b": ["pierce", "boomer", "sword"]},
	{"n": "化巨连砸 vs 冰锥连发", "a": ["giant", "sword", "giant", "ice"], "b": ["ice", "ice", "ice", "focus", "ice"]},
	{"n": "追魂 vs 环身", "a": ["seek", "sword", "seek", "ice"], "b": ["orbit", "sword", "orbit", "ice"]},
	{"n": "迸裂 vs 双发天降", "a": ["burst", "ice", "tri", "sword"], "b": ["twin", "sword", "ice", "sky", "sword"]},
	{"n": "剑系心法 vs 冰系心法", "a": ["tri", "sword", "ice", "sword"], "ax": ["chain", "third", "surge"],
		"b": ["ice", "ice", "sword", "ice"], "bx": ["cold", "frost", "heart"]},
	{"n": "淬锋凝芒 vs 折光凝霜", "a": ["temper", "sword", "dense", "ice"], "b": ["bounce", "sword", "rime", "ice"]},
	{"n": "引雷一化三 vs 移形绵延驻阵", "a": ["thunder", "tri", "sword"], "b": ["blink", "sword", "extend", "linger", "ice"]},
	{"n": "三才对三才 · b 会防", "a": ["tri", "sword", "ice"], "b": ["tri", "sword", "ice"], "d": "bot"},
	{"n": "万剑归宗 vs 会防的", "a": ["tri", "tri", "seek", "sword", "ice", "ice"], "b": ["sword", "ice"], "d": "bot"},
	# 元素（父会话加的毒 / 灼；斗法里对真人走 chip：只扣血不打断）
	{"n": "蚀毒 vs 灼火", "a": ["venom", "tri", "sword", "venom", "ice"], "b": ["flame", "sword", "flame", "ice"]},
	{"n": "蚀毒 vs 三才", "a": ["venom", "tri", "sword", "venom", "ice"], "b": ["tri", "sword", "ice"]},
	{"n": "灼火 vs 三才", "a": ["flame", "sword", "flame", "ice"], "b": ["tri", "sword", "ice"]},
]


static func _fajue_mx(hub, role: String, pup: Node3D) -> void:
	var p: Player = hub.player
	var duel = hub.duel
	var is_a := role == "a"
	await _until(hub, func() -> bool: return duel.phase == duel.Ph.FIGHT, 40.0)
	p.enter_air_combat()
	await _wait(hub, 1.0)
	var fj: Node = p.get("fajue")
	var Store: GDScript = load("res://scripts/fajue/fj_store.gd")
	var Clash: GDScript = load("res://scripts/fajue/fj_clash.gd")
	var clash: Node = Clash.call("inst")
	var guard: Node = fj.get("guard")
	var only := _arg("--fj-mx=", "")
	var rounds: Array = []
	for i in FJ_MX.size():
		if only == "" or (only.split(",") as Array).has(str(i)):
			rounds.append(i)
	var ev := {"frozen": 0}
	p.melee.combat_event.connect(func(k: String, _i: Dictionary) -> void:
		if k == "air_frozen":
			ev["frozen"] = int(ev["frozen"]) + 1)
	var slot := FJ_MX_FIGHT + FJ_MX_PREP
	var t0 := _now()
	var shots := not (DisplayServer.get_name() == "headless") and not is_a
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	for ri in rounds.size():
		var r: Dictionary = FJ_MX[rounds[ri]]
		var rs := t0 + slot * float(ri)
		# ---- 准备：回位、满血满灵力、换诀链
		while _now() < rs:
			await hub.get_tree().process_frame
		if duel.phase != duel.Ph.FIGHT or not is_instance_valid(pup):
			break
		duel.set("_t", 0.0)
		var mine: Array = r["a"] if is_a else r["b"]
		var mx: Array = r.get("ax" if is_a else "bx", [])
		Store.call("force", mine, maxi(mine.size(), 3))
		Store.call("force_xinfa", mx)
		fj.call("reload")
		var c := Arena.center(0)
		p.global_position = c + Vector3(-12.0 if is_a else 12.0, 5.0, 0.0)
		p.velocity = Vector3.ZERO
		p.melee.hp = 100.0
		p.mp = p.mp_max()
		fj.set("cd", 0.0)
		for v: Variant in Clash.call("live"):
			if is_instance_valid(v):
				(v as Node).queue_free()
		for f: Variant in (clash.get("_fields") as Array).duplicate():
			if is_instance_valid(f):
				(f as Node).queue_free()      # 上一轮插下的阵别留到这一轮
		while _now() < rs + FJ_MX_PREP:
			await hub.get_tree().process_frame
			p.global_position = c + Vector3(-12.0 if is_a else 12.0, 5.0, 0.0)
			p.velocity = Vector3.ZERO
			p.melee.hp = 100.0
			p.mp = p.mp_max()
		# ---- 开打
		var comp: Dictionary = fj.get("comp")
		var arts: Array = comp.get("arts", [])
		var defend := str(r.get("d", "")) == "bot" and not is_a
		var taken := 0.0
		var max_hit := 0.0
		var hp_prev: float = p.melee.hp
		var casts0 := int(fj.get("casts"))
		var fz0 := int(fj.get("fizzles"))
		var cl0 := int(clash.get("clashes"))
		var ic0 := int(clash.get("intercepts"))
		var bl0 := int(guard.get("blocked"))
		var pa0 := int(guard.get("parried"))
		var ab0 := int(guard.get("absorbed"))
		var frz0 := int(ev["frozen"])
		var ctrl := 0.0
		var ctrl_max := 0.0
		var refills := 0
		var ft: Array = []
		var last_us := Time.get_ticks_usec()
		var seen := {}
		var hold_until := 0.0
		var shot_k := 0
		var fs := rs + FJ_MX_PREP
		while _now() - fs < FJ_MX_FIGHT and duel.phase == duel.Ph.FIGHT and is_instance_valid(pup):
			await hub.get_tree().process_frame
			duel.set("_t", 0.0)
			var us := Time.get_ticks_usec()
			ft.append(float(us - last_us) * 0.001)
			last_us = us
			var hp: float = p.melee.hp
			if hp < hp_prev:
				taken += hp_prev - hp
				max_hit = maxf(max_hit, hp_prev - hp)
			if hp < 30.0:
				p.melee.hp = 100.0
				refills += 1
			hp_prev = p.melee.hp
			if p.st != Player.St.AIR and not p.dead:
				p.enter_air_combat()
			# 两边都在左右游走（正弦，振幅 6 米、4 秒一个来回，两边错开四分之一周期）：站桩对放每一道都撞在一起，不像真人
			if not bool(r.get("still", false)):
				var ph := (_now() - fs) * TAU / 4.0 + (0.0 if is_a else PI * 0.5)
				p.global_position.z += cos(ph) * 6.0 * TAU / 4.0 * float(ft[ft.size() - 1]) * 0.001
			# 别飘出擂台
			if p.global_position.distance_to(c) > 34.0:
				p.global_position = c + Vector3(-12.0 if is_a else 12.0, 5.0, 0.0)
				p.velocity = Vector3.ZERO
			var to: Vector3 = pup.call("center") - p.center()
			p.air.set("face_yaw", atan2(-to.x, -to.z))
			p.air.target = pup
			var dt_ctrl: float = ft[ft.size() - 1] * 0.001
			if p.air.state == p.air.A.HURT:
				ctrl += dt_ctrl
				ctrl_max = maxf(ctrl_max, ctrl)
			else:
				ctrl = 0.0
			if float(fj.get("cd")) <= 0.0:
				fj.call("press")
			if defend:
				var near_n := 0
				for v: Variant in Clash.call("live"):
					if not is_instance_valid(v) or int((v as Node).call("team")) != 1:
						continue
					var d := (v as Node3D).global_position.distance_to(p.center())
					if d < 10.0:
						near_n += 1
					var id := (v as Node).get_instance_id()
					if d < 3.4 and not seen.has(id):
						seen[id] = true
						if randf() < 0.4:
							guard.call("press")
				var want := near_n >= 3 and p.mp > p.mp_max() * 0.3
				if want and _now() > hold_until:
					hold_until = _now() + 0.5
					Input.action_press("guard")
				elif _now() > hold_until:
					Input.action_release("guard")
			if shots and shot_k < 4 and _now() - fs > 2.5 + 3.0 * float(shot_k):
				await RenderingServer.frame_post_draw
				var img: Image = hub.get_viewport().get_texture().get_image()
				if img != null:
					img.resize(960, int(960.0 * float(img.get_height()) / float(img.get_width())), Image.INTERPOLATE_BILINEAR)
					img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/mx_r%02d_%d.jpg" % [int(rounds[ri]), shot_k]), 0.85)
				shot_k += 1
		Input.action_release("guard")
		ft.sort()
		var n := ft.size()
		var avg := 0.0
		for x: float in ft:
			avg += x
		avg /= maxf(float(n), 1.0)
		var line := {"role": role, "r": int(rounds[ri]), "name": str(r["n"]), "chain": mine, "xinfa": mx, "arts": arts,
				"taken": snappedf(taken, 0.1), "max_hit": snappedf(max_hit, 0.1), "refills": refills,
				"casts": int(fj.get("casts")) - casts0, "fizzles": int(fj.get("fizzles")) - fz0,
				"clashes": int(clash.get("clashes")) - cl0, "intercepts": int(clash.get("intercepts")) - ic0,
				"blocked": int(guard.get("blocked")) - bl0, "parried": int(guard.get("parried")) - pa0, "absorbed": int(guard.get("absorbed")) - ab0,
				"frozen": int(ev["frozen"]) - frz0, "ctrl_max": snappedf(ctrl_max, 0.01),
				"ft_avg": snappedf(avg, 0.1), "ft_p95": snappedf(float(ft[int(float(n) * 0.95)]) if n > 0 else 0.0, 0.1),
				"ft_max": snappedf(float(ft[n - 1]) if n > 0 else 0.0, 0.1), "mp_end": snappedf(p.mp, 0.1), "def": defend}
		print("[mx] " + JSON.stringify(line))
	print("[pvp] %s RESULT 法诀矩阵 PASS（%d 轮跑完；判断看 mx_report）" % [role, rounds.size()])
