extends Node
## SF-BOSS 金门大桥 Boss 自检 / 截图（入口 sf_boss_test.tscn，`-- --sfb=<模式> [--tag=名]`；导演看到 --sfb 就挂上这个）。
##   pose            看模型：悬停 / 闭眼 / 睁大 / 合拢 / 外张 / 碎晶离体
##   intro           登场演出，隔 --dt 秒一张、共 --n 张；顺带报帧率 / 显卡耗时（--nosnap 不截图，读数才准）
##   cut             登场演到第 --at 秒（默认 5）被打断：天色换回来、黑洞收掉
##   late            联机打到一半才进来：跳过登场、直接接上
##   move:<招>[:<阶段 0~2>]  点一招截图。招名另有 shift（转下一阶段）/ ult / down / die / refl
##                   --view=play（默认，玩家自己的镜头）/ side / top / far；--dt --n --skip（先等几秒再拍）--air=主角飞多高 --dodge（站到安全点）
##   crash           只看塌桥：裂 → 塌 → 浮起 → 复原，并核对碰撞 / 地面 / 道具还原
##   restore         消融复原演出
##   shut            闭目那招的规矩：AI 打它不算数（停手 → 破绽），真人打四下 → 反击
##   raid[:dead]     带搜打撤走一遍（入口换成 scripts/sf_raid/sf_raid_play.tscn）：打倒寒雾巨卫不再唤醒 → 降临 → 登场 → 打赢掉遗藏；dead = 主角倒下 → 退场、桥放回去
##   fight           让它自己打 --sec 秒，报出过哪些招、帧率、有没有卡住；--bot=1 主角持续掉它的血走完三阶段到击败
## 主角每帧回满血。打印 [sfb] 结果后退出。故意不写 class_name。

const BkBoss := preload("res://scripts/boss_kit/bk_boss.gd")

var dir: Node = null
var m: Node = null
var boss: Node3D = null
var deck: Node3D = null
var player: Player = null
var cam: CameraRig = null
var fails: Array[String] = []
var _heal := true
var _hold := true
var _lost := 0.0
var _tag := ""
var _arg := {}
var _view := Callable()
var _fov := 62.0


func _ready() -> void:
	process_priority = 50
	_run.call_deferred()


var _w_last := 0
var _stalls: PackedStringArray = []


func _process(_d: float) -> void:
	# --stall：记下卡顿落在这一状态的第几秒（打完才往外打印）
	if _arg.has("stall") and boss != null and is_instance_valid(boss):
		var now := Time.get_ticks_usec()
		if _w_last > 0 and now - _w_last > 60000:
			_stalls.append("[sfb] ! 卡 %d ms，状态 %d 第 %.2f 秒，塌 %d 块" % [(now - _w_last) / 1000, int(boss.get("state")), float(boss.get("_state_t")), int(deck.get("fallen"))])
		_w_last = now
	if _heal and player != null and not player.dead:
		_lost += maxf(float(player.melee.HP_MAX) - float(player.melee.hp), 0.0)
		player.melee.hp = player.melee.HP_MAX
		player.mp = player.mp_max()
	if _hold and boss != null and is_instance_valid(boss):
		boss.set("_gap", 99.0)
	if _view.is_valid() and cam != null:
		var r: Array = _view.call()
		var d := ((r[1] as Vector3) - (r[0] as Vector3)).normalized()
		cam.cine_xf = Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else Vector3.FORWARD), r[0])
		cam.cine_fov = _fov
		cam.cine_k = 1.0


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _bsecs(t: float) -> void:
	var t0 := float(boss.get("_t"))
	var real := 0.0
	while is_instance_valid(boss) and float(boss.get("_t")) - t0 < t and real < t * 8.0 + 2.0:
		await get_tree().process_frame
		real += get_process_delta_time()


func _snap(nm: String) -> void:
	await m.call("_shot", "sfb_%s%s" % [_tag, nm])


func _check(ok: bool, what: String) -> void:
	print("[sfb] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _f(k: String, d: float) -> float:
	return float(str(_arg[k])) if _arg.has(k) else d


func _run() -> void:
	m = dir.get("main")
	player = dir.get("player")
	cam = dir.get("cam")
	deck = dir.get("deck")
	var mode := "pose"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--sfb="):
			mode = a.get_slice("=", 1)
		elif a.begins_with("--tag="):
			_tag = a.get_slice("=", 1) + "_"
		elif a.begins_with("--"):
			_arg[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1) if a.contains("=") else "1"
	if mode.begins_with("raid"):
		await _raid(mode.ends_with("dead"))
		_finish()
		return
	var t := 0.0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if BkBoss._hd(player.global_position, dir.get("center")) < 100.0:
			break
	await _secs(1.2)
	player.set_realm(int(_f("realm", 4.0)), false)
	print("[sfb] 模式 ", mode, " 段位 ", player.realm_idx, " 位置 ", player.global_position.snapped(Vector3.ONE))
	if mode == "crash":
		await _crash()
		_finish()
		return
	if mode == "fight":
		var f0 := Engine.get_frames_drawn()
		var u0 := Time.get_ticks_usec()
		await _secs(3.0)
		print("[sfb] 开打前平均 %.0f 帧，画 %d 次 / %d 面" % [float(Engine.get_frames_drawn() - f0) / (float(Time.get_ticks_usec() - u0) / 1.0e6),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
	if mode == "late":
		# 联机打到一半才进来：不演登场，直接接上
		dir.call("net_start", dir.call("_pick_spot"), 0.0, true, 0.0, 0)
		boss = dir.get("boss")
		await _fight_on()
		_check(not is_instance_valid(dir.get("_gate")), "中途加入：没有留下黑洞 / 裂口")
		await _secs(4.0)
		_check(int(dir.get("_stage")) == 0, "中途加入：天色是一阶段的")
		_check(absf(float(boss.get("grow")) - 1.0) < 0.01 and float(boss.get("_dimk")) < 0.05, "中途加入：Boss 大小、亮度正常")
		await _snap("late")
		_finish()
		return
	if mode == "cut":
		# 登场演到一半人走了：天要换回来、黑洞收掉
		var sm: ShaderMaterial = (((dir.get("level") as Node).get("env") as Environment).sky.sky_material) as ShaderMaterial
		var z0: Vector3 = _v3(_param(sm, "zenith"))
		dir.call("start")
		await _secs(_f("at", 5.0))
		_check(is_instance_valid(dir.get("_gate")), "演到一半：黑洞在")
		dir.call("_retreat", "far")
		await _secs(9.0)
		_check(not is_instance_valid(dir.get("_gate")), "打断后：黑洞 / 裂口收掉了")
		var z1: Vector3 = _v3(_param(sm, "zenith"))
		_check(z0.distance_to(z1) < 0.02, "打断后：天色换回来了 %s → %s" % [z0, z1])
		await _snap("cut")
		_finish()
		return
	var t0 := Time.get_ticks_usec()
	dir.call("start")
	print("[sfb] 开打准备 %.0f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	boss = dir.get("boss")
	_check(boss != null and is_instance_valid(boss), "Boss 建出来了")
	if boss == null:
		_finish()
		return
	match mode.get_slice(":", 0):
		"intro":
			for i in int(_f("n", 12.0)):
				var vp := get_viewport().get_viewport_rid()
				RenderingServer.viewport_set_measure_render_time(vp, true)
				var n0 := Engine.get_frames_drawn()
				var u0 := Time.get_ticks_usec()
				await _secs(_f("dt", 0.6))
				print("[sfb] · 登场 %.1f 秒：%.0f 帧，显卡 %.1f ms，处理器画面 %.1f ms，脚本 %.1f ms" % [float(dir.get("_st")), float(Engine.get_frames_drawn() - n0) / (float(Time.get_ticks_usec() - u0) / 1.0e6),
						RenderingServer.viewport_get_measured_render_time_gpu(vp), RenderingServer.viewport_get_measured_render_time_cpu(vp), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
				if not _arg.has("nosnap"):
					await _snap("intro_%02d" % i)
			await _fight_on()
		"pose":
			await _fight_on()
			await _pose()
		"move":
			await _fight_on()
			await _move(mode.get_slice(":", 1), int(mode.get_slice(":", 2)) if mode.get_slice_count(":") > 2 else 0)
		"restore":
			await _fight_on()
			await _restore()
		"shut":
			await _fight_on()
			await _shut_rule()
		"fight":
			await _fight_on()
			await _fight()
	_finish()


func _finish() -> void:
	for l in _stalls:
		print(l)
	print("[sfb] 结果：", "全部通过" if fails.is_empty() else "失败 %d 项：%s" % [fails.size(), str(fails)])
	await _secs(0.2)
	get_tree().quit()


func _fight_on() -> void:
	var t := 0.0
	while t < 60.0 and int(dir.get("state")) != 2:
		await get_tree().process_frame
		t += get_process_delta_time()
	_check(int(dir.get("state")) == 2, "进入战斗（%.1f 秒）" % t)


func _eye_view(off: Vector3) -> void:
	_fov = 55.0
	_view = func() -> Array:
		var f: Vector3 = boss.call("_fwd")
		var c := boss.global_position
		return [c + f * off.z + f.cross(Vector3.UP) * off.x + Vector3.UP * off.y, c]


func _pose() -> void:
	await _secs(1.5)
	await _snap("pose_play")
	_eye_view(Vector3(10.0, -4.0, 52.0))
	await _secs(1.2)
	await _snap("pose_idle")
	for g: Array in [["shut", 0.0, 0.0], ["open", 1.0, 0.0], ["rage", 1.0, 1.0]]:
		boss.set("open_goal", g[1])
		boss.set("rage_goal", g[2])
		boss.set("glow_goal", g[2])
		await _secs(1.2)
		await _snap("pose_" + str(g[0]))
	boss.set("rage_goal", 0.0)
	boss.set("glow_goal", 0.0)
	for a: Array in [["clamp", boss.get("A_CLAMP"), 0.8], ["spread", boss.get("A_SPREAD"), 0.9], ["bulge", boss.get("A_BULGE"), 0.8], ["atk", boss.get("A_ATK"), 2.0]]:
		boss.call("_play", a[1], 1.0)
		await _secs(float(a[2]))
		await _snap("pose_" + str(a[0]))
	await _secs(1.5)
	for k: String in ["A", "B", "C", "D", "E", "F", "G"]:
		boss.call("sh_free", k)
		var sh: Dictionary = boss.get("sh")
		sh[k]["p"] = (sh[k]["p"] as Vector3) + ((sh[k]["p"] as Vector3) - boss.global_position).normalized() * 12.0
	await _secs(0.5)
	await _snap("pose_free")


func _put(air: float) -> void:
	var p: Vector3 = deck.call("at", _f("s", 1440.0), _f("u", 8.0))
	p.y = float((dir.get("level") as Node).call("floor_at", p.x, p.z, p.y + 3.0)) + 0.1 + air
	player.global_position = p
	player.velocity = Vector3.ZERO
	if air > 3.0:
		player.call("enter_air_combat")


func _set_view(v: String) -> void:
	_fov = _f("fov", 64.0)
	match v:
		"side":
			_view = func() -> Array:
				var mid := boss.global_position.lerp(player.global_position, 0.5)
				var d: Vector3 = deck.get("dir")
				return [mid + d * _f("cam", 75.0) + Vector3.UP * _f("up", 12.0), mid]
		"top":
			_view = func() -> Array:
				var p := player.global_position
				return [p + Vector3(0.1, _f("cam", 95.0), 14.0), p]
		"far":
			_view = func() -> Array:
				var c: Vector3 = dir.get("center")
				return [c + (deck.get("rgt") as Vector3) * _f("cam", 150.0) + (deck.get("dir") as Vector3) * _f("lat", 80.0) + Vector3.UP * _f("up", 50.0), c + Vector3.UP * _f("aim", 5.0)]


func _move(nm: String, ph: int) -> void:
	_put(_f("air", 0.0))
	await _secs(1.2)
	if ph > 0 and nm != "ult":
		boss.call("_shift", 1)
		boss.set("hp", float(boss.get("max_hp")) * 0.6)
		await _bsecs(9.2)
		if ph > 1:
			boss.set("phase", 2)
		_put(_f("air", 0.0))
		await _secs(1.0)
	_set_view(str(_arg.get("view", "play")))
	# 让主角慢慢往一边走（不是木桩），招式才看得出追不追得上
	await _secs(0.3)
	_lost = 0.0
	var d0 := int(deck.get("fallen"))
	match nm:
		"shift":
			boss.call("_shift", 1)
		"ult":
			boss.set("hp", float(boss.get("max_hp")) * 0.34)
			boss.call("_shift", 2)
		"down":
			boss.call("_down", 5.0)
		"die":
			boss.call("_die")
		"refl":
			boss.call("attack", "shut")
			await _bsecs(1.2)
			boss.call("_reflect")
		_:
			boss.call("attack", nm)
	if _arg.has("skip"):
		await _bsecs(_f("skip", 0.0))
	for i in int(_f("n", 8.0)):
		await _bsecs(_f("dt", 0.5))
		if _arg.has("dodge") and nm == "ult":
			var sf: Array = (boss.get("_u") as Dictionary).get("safe", [])
			if not sf.is_empty() and int((boss.get("_u") as Dictionary).get("i", -1)) < 2:
				player.global_position = (sf[0] as Vector3) + Vector3.UP * 0.2
				player.velocity = Vector3.ZERO
		await _snap("%s%d_%02d" % [nm, ph, i])
	print("[sfb] %s 挨了 %.0f 血，塌了 %d 块，状态 %d，人在 %s" % [nm, _lost, int(deck.get("fallen")) - d0, int(boss.get("state")), str(player.global_position.snapped(Vector3.ONE))])


func _floor(s1: float, u: float) -> float:
	var p: Vector3 = deck.call("at", s1, u)
	return float((dir.get("level") as Node).call("floor_at", p.x, p.z, p.y + 3.0)) - p.y


func _crash() -> void:
	_set_view("far")
	_check(bool(deck.get("ready_ok")), "桥面准备好了：%d 块" % int(deck.get("total")))
	var f0 := []
	for i in 20:
		f0.append(_floor(1290.0 + 10.0 * float(i), 8.0))
	var t0 := Time.get_ticks_usec()
	deck.call("arm")
	print("[sfb] arm %.0f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	await _secs(0.5)
	await _snap("crash_0")
	var same := true
	for i in 20:
		if absf(_floor(1290.0 + 10.0 * float(i), 8.0) - float(f0[i])) > 0.15:
			same = false
			print("[sfb]   s=%d 原 %.2f 现 %.2f" % [1290 + 10 * i, float(f0[i]), _floor(1290.0 + 10.0 * float(i), 8.0)])
	_check(same, "换成一块一块的之后，桥面高度没变")
	var leak := 0
	var np := 0
	for a in range(0, 300):
		for b2 in range(0, 60):
			var s1 := 1308.0 + float(a) * 0.5 + 0.13
			var u1 := -19.2 + float(b2) * 0.65
			if bool(((dir.get("level") as Node).get("bridge") as Node).call("in_hole", s1, u1, 0.3)):
				continue
			np += 1
			if _floor(s1, u1) < -2.0:
				leak += 1
	_check(leak == 0, "桥面没有漏缝（%d 点里漏 %d）" % [np, leak])
	var ids: Array = deck.call("cells_in", 1430.0, 4.0, 16.0)
	deck.call("break_cells", ids, 1.0, 4.0)
	for i in 5:
		await _secs(0.45)
		await _snap("crash_%d" % (1 + i))
	await _secs(1.0)
	_check(_floor(1430.0, 4.0) < -20.0, "塌掉的地方踩空（%.1f）" % _floor(1430.0, 4.0))
	deck.call("float_up", int(ids[0]), 1430.0, 4.0, 6.0, 1.5, 0.3)
	await _secs(2.2)
	await _snap("crash_float")
	_check(absf(_floor(1430.0, 4.0) - 6.0) < 1.0 or _floor(1430.0, 4.0) > 2.0, "浮上来的那块能站（%.1f）" % _floor(1430.0, 4.0))
	deck.call("restore")
	await _secs(0.6)
	await _snap("crash_back")
	same = true
	for i in 20:
		var h := _floor(1290.0 + 10.0 * float(i), 8.0)
		if absf(h - float(f0[i])) > 0.15:
			same = false
			print("[sfb]   s=%d 原 %.2f 现 %.2f" % [1290 + 10 * i, float(f0[i]), h])
	_check(same, "复原后桥面和开打前一样")


func _raid(dead: bool) -> void:
	dir.set("auto", true)
	var ev: Node = dir.get("event")
	ev.set("_roll", 1.0e9)      # 自己点火，别让它随机掷中
	var lv: Node = dir.get("level")
	var t := 0.0
	while t < 60.0 and (bool(m.get("_switching")) or lv.get("raid") == null or not bool((lv.get("raid") as Node).get("running"))):
		await get_tree().process_frame
		t += get_process_delta_time()
	await _secs(8.0)           # 进图头 6 秒内站到刷怪点上，那个点要等人走开 40 米才刷（raid_camps._hold）
	_put(0.0)
	var mgr: Node = lv.get("raid")
	var key: Node = null
	t = 0.0
	while t < 70.0 and key == null:
		await _secs(0.5)
		t += 0.5
		if fmod(t, 8.0) < 0.01:
			_put(0.0)           # 被桥上的怪打飞了就放回来
		for mb: Variant in (mgr.get("_mobs") as Array):
			if is_instance_valid(mb) and str((mb as Node).get("display_name")).contains("寒雾巨卫"):
				key = mb
	_check(key != null, "断桥南头刷出寒雾巨卫（%.1f 秒），场上 %d 只" % [t, (mgr.get("_mobs") as Array).size()])
	if key == null:
		return
	await _secs(1.5)
	await _snap("raid_0")
	_put(0.0)
	key.call("_die", Vector3.FORWARD)
	await _secs(6.0)
	_check(int(dir.get("state")) == 0, "打倒寒雾巨卫不再唤醒它")
	_put(0.0)
	ev.call("trigger", 3.0)
	t = 0.0
	while t < 20.0 and int(dir.get("state")) == 0:
		await get_tree().process_frame
		t += get_process_delta_time()
	_check(int(dir.get("state")) == 1, "预警开始 %.1f 秒后登场" % t)
	boss = dir.get("boss")
	_hold = false
	await _fight_on()
	print("[sfb] 登场后桥上还剩 %d 只怪" % (mgr.get("_mobs") as Array).size())
	await _secs(2.0)
	if dead:
		deck.call("break_cells", deck.call("cells_in", 1400.0, 8.0, 20.0), 0.2, 2.0)
		await _secs(2.0)
		_heal = false
		player.melee.hp = 0.5
		dir.call("hit_player", {"dmg": 60.0, "heavy": true, "kb": 10.0}, player.global_position + Vector3.UP * 5.0)
		t = 0.0
		while t < 15.0 and int(dir.get("state")) == 2:
			await get_tree().process_frame
			t += get_process_delta_time()
		_check(int(dir.get("state")) != 2, "主角倒下后 %.1f 秒退场（dead=%s）" % [t, str(player.dead)])
		await _secs(3.0)
		_check(not bool(deck.get("armed")), "桥放回去了")
		_check(float(mgr.get("_wave_t")) < 900.0, "刷怪放开了")
		await _snap("raid_dead")
		return
	_check(float(mgr.get("_wave_t")) > 900.0, "打的时候不刷怪")
	boss.call("_die")
	await _secs(5.0)
	t = 0.0
	while t < 20.0 and (bool(dir.get("restoring")) or bool(deck.get("armed"))):
		await get_tree().process_frame
		t += get_process_delta_time()
	_check(not bool(deck.get("armed")), "桥复原了")
	await _secs(1.5)
	await _snap("raid_loot")
	_check(int((lv.get_node("SfRaid") as Node).get("boss_drops")) > 0, "掉了 %d 件遗藏" % int((lv.get_node("SfRaid") as Node).get("boss_drops")))
	_check(float(mgr.get("_wave_t")) < 900.0, "刷怪放开了")


func _restore() -> void:
	var ids: Array = deck.call("cells_in", 1420.0, 4.0, 30.0)
	deck.call("break_cells", ids, 0.5, 4.0)
	await _bsecs(3.0)
	_put(0.0)
	dir.call("_retreat", "test")
	for i in int(_f("n", 12.0)):
		await _secs(_f("dt", 0.42))
		await _snap("restore_%02d" % i)
	await _secs(2.0)
	_check(not bool(deck.get("armed")) and not bool(dir.get("restoring")), "桥放回去了")


var _log: PackedStringArray = []       # 打的时候不往外打印：写日志会卡住主线程（这台机器上一次几百毫秒），量出来的就不是游戏自己的卡顿


func _shut_rule() -> void:
	var ai := Node.new()
	ai.set_script(load("res://scripts/sf_boss/se_selftest_ai.gd"))
	add_child(ai)
	var core: Node = (boss.get("parts") as Dictionary)["core"]
	for who: Array in [[ai, "AI 打了 20 下、主角停手 → 它自己睁眼露破绽"], [player, "主角打了 20 下 → 反击（没有破绽）"]]:
		boss.call("attack", "shut")
		await _secs(0.6)
		var got := 0
		for i in 20:
			boss.call("part_hit", core, {"dmg": 1.0, "dir": Vector3.UP}, who[0])
			await _secs(0.05)
		_check(bool(boss.get("_shut")) == (who[0] == ai), "打完 20 下后%s" % ("还闭着" if who[0] == ai else "已经睁眼反击"))
		for i in 40:
			await _secs(0.1)
			got = maxi(got, 1 if int(boss.get("state")) == 6 else 0)
		_check(got == (1 if who[0] == ai else 0), str(who[1]))
		await _secs(6.0)
	ai.queue_free()


func _fight() -> void:
	_hold = false
	boss.set("_gap", 1.0)
	var n0 := 0
	var t0 := 0.0
	var sec := _f("sec", 90.0)
	var bot := _arg.has("bot")
	var seen := {}
	boss.get("net_event").connect(func(k: String, d: Array) -> void:
		if k == "a":
			seen[d[0]] = int(seen.get(d[0], 0)) + 1
			_log.append("[sfb] %.1f 阶段 %d 招 %s" % [float(boss.get("_t")), int(boss.get("phase")), d[0]]))
	var t := 0.0
	var n := 0
	var worst := 0.0
	var idle := 0.0
	var i := 0
	var mob := 0
	var w0 := Time.get_ticks_usec()
	while t < sec and is_instance_valid(boss) and int(dir.get("state")) == 2:
		await get_tree().process_frame
		var ms := float(Time.get_ticks_usec() - w0) / 1000.0
		w0 = Time.get_ticks_usec()
		if ms > 70.0 and t > 1.0:
			_log.append("[sfb] ! 卡 %.0f ms @ %.1f 秒，招 %s +%.2f 秒，状态 %d，塌 %d 块，主角状态 %s" % [ms, t, str(boss.get("cur")), float(boss.get("_t")), int(boss.get("state")), int(deck.get("fallen")), str(player.st)])
		var dt := get_process_delta_time()
		t += dt
		n += 1
		if t > 2.0:
			worst = maxf(worst, dt)
		idle = idle + dt if int(boss.get("state")) == 1 else 0.0
		if idle > 12.0:
			_check(false, "发呆超过 12 秒")
			idle = 0.0
		# 掉海里了：放回还在的桥面上
		if player.global_position.y < 25.0:
			mob += 1
			var up: Array = deck.call("up_cells")
			if not up.is_empty():
				player.global_position = (deck.call("cell_pos", int(up[up.size() / 2])) as Vector3) + Vector3.UP * 0.5
				player.velocity = Vector3.ZERO
		if bot and int(boss.get("state")) != 6:
			var parts: Dictionary = boss.get("parts")
			var core: Node = parts["core"]
			if n % 12 == 0:
				boss.call("part_hit", core, {"dmg": float(boss.get("max_hp")) * _f("dps", 0.016) * 0.2, "dir": Vector3.UP}, player)
		if int(t / _f("dt", 5.0)) > i:
			i += 1
			var vp := get_viewport().get_viewport_rid()
			RenderingServer.viewport_set_measure_render_time(vp, true)
			print("[sfb] · %3.0f 秒 阶段 %d：%.0f 帧，脚本 %.1f ms，显卡 %.1f ms，画 %d 次，节点 %d" % [t, int(boss.get("phase")), float(n - n0) / maxf(t - t0, 0.01),
					Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, RenderingServer.viewport_get_measured_render_time_gpu(vp),
					int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
			await _snap("fight_%02d" % i)
			n0 = n
			t0 = t
			w0 = Time.get_ticks_usec()
	for l in _log:
		print(l)
	print("[sfb] 打了 %.0f 秒，平均 %.0f 帧，最卡一帧 %.0f ms，挨了 %.0f 血，掉海 %d 次；出招 %s；塌 %d 块" % [t, float(n) / t, worst * 1000.0, _lost, mob, str(seen), int(deck.get("fallen"))])
	if bot:
		await _secs(0.5)
		for j in 10:
			await _secs(1.0)
			await _snap("end_%02d" % j)
		_check(int(dir.get("state")) != 2, "打赢了")
		_check(not bool(deck.get("armed")), "桥复原了")


static func _v3(v: Variant) -> Vector3:
	if v is Color:
		return Vector3((v as Color).r, (v as Color).g, (v as Color).b)
	return v if v is Vector3 else Vector3.ZERO


## 没设过的参数读出来是空的：换成着色器里写的默认值
static func _param(m: ShaderMaterial, k: String) -> Variant:
	var v: Variant = m.get_shader_parameter(k)
	return v if v != null else RenderingServer.shader_get_parameter_default(m.shader.get_rid(), k)
