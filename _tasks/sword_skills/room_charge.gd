extends SceneTree
## 连本机试玩服，用真实按键验剑（加 --fist 验拳）的长按蓄力：点按、满蓄、中途换方向、觉醒后的阴魔斩、觉醒大招。
## 用法：先开 charge_server.mjs，再 godot --path . --script res://_tasks/sword_skills/room_charge.gd -- --xiuxian-desktop --server=http://127.0.0.1:2611 --debug-player=名字 [--fist] [--touch] [--shots=目录]

var main: Node
var player: Player
var sync: RefCounted
var _dir := ""
var _touch := false
var _stay := false         # --stay：出生点没怪，不等怪也不查伤害，只看画面
var _wpn := "sword"
var _heavy := 0            # 拳：房间算到几下蓄力重拳
var _peer := false         # --peer：两个人各开一份，互相看对方的剑光是不是对方那套
var _bad := 0
var _hits := {}            # 起手号 → 打中几下
var _rows: Array = []      # 本人的回执
var _sights: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _ok(good: bool, what: String) -> void:
	print("[room] ", "ok   " if good else "错   ", what)
	_bad += 0 if good else 1


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _tap(code: Key) -> void:
	_key(code, true)
	await _wait(0.06)
	_key(code, false)


# 攻键：桌面走 J，触屏走真的触点，落在「攻」按钮上。
func _attack(down: bool) -> void:
	if not _touch:
		_key(KEY_J, down)
		return
	var pad: Node = main.get("touch")
	var list: Array = pad.get("BUTTONS")
	var b: Dictionary = list[list.find_custom(func(r: Dictionary) -> bool: return r.id == "attack")]
	var e := InputEventScreenTouch.new()
	e.index = 3
	e.position = root.get_final_transform() * (pad.call("_btn_pos", b) as Vector2)      # 按钮是画布坐标，触点要窗口像素
	e.pressed = down
	Input.parse_input_event(e)


func _shot(tag: String) -> void:
	if _dir == "":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_dir + "/" + tag + ".jpg", 0.85)


# 站到最近的怪前面去打，等不到就原地放。
func _near() -> float:
	var at: Variant = main.call("_room_sword_aim")
	return player.center().distance_to(at) if at is Vector3 else INF


func _approach(ms := 8000) -> void:
	if _stay:
		return
	var end := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < end and _near() > 30.0:
		await _wait(0.2)


# 正被怪推着走时按键不算数，等落稳。
func _free() -> void:
	var end := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < end and not main.call("_room_combat_allowed"):
		await _wait(0.1)


func _hold(sec: float, tag: String, order := "") -> Dictionary:
	await _approach(7000)      # 试玩服六秒一次把人挪到怪前，等挪完再按
	await _wait(0.5)
	await _free()
	_rows.clear()
	_sights.clear()
	var out := {"charging": false, "k": 0.0, "yin": false, "still": true, "open": "", "pose": false, "hurt": false, "fx": false, "kind": -1, "lag": 0.0, "after": false}
	var opened := func(move: String, _s: int) -> void:
		if out.open == "" or move.begins_with("cg_cs_") or move.begins_with("fin_"):
			out.open = move
	(main.get("_room_drive") as RefCounted).connect("opened", opened)
	_attack(true)
	var t0 := Time.get_ticks_msec()
	var n := 0
	var at := Vector3.INF
	var hp := float(main.get("_room_hp"))
	var epoch := int(main.get("_room_round"))
	out["flag"] = bool(sync.get("has_melee"))
	out["moved"] = false
	var last_ring: Node3D = null
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame
		if int(sync.get("charging")) > 0:
			if at == Vector3.INF:
				at = player.global_position
			out.charging = true
			out.k = maxf(out.k, float(main.get("_room_charge_k")))
			out.yin = out.yin or is_instance_valid(main.get("_room_yin"))
			var ring: Variant = main.get("_room_charge_fx")
			if is_instance_valid(ring):
				# 气旋的钟和蓄力差多少秒（蓄满以前量）
				out.fx = true
				out.kind = int(ring.get("kind"))
				last_ring = ring
				if float(main.get("_room_charge_k")) < 1.0:
					out.lag = maxf(out.lag, absf(float((ring.get("_fx") as Node).get("age")) - float(main.get("_room_charge_k")) * 0.7))
			out.pose = out.pose or str(player.air.rig.get("last_name")) == ("cg_chg" if _wpn == "sword" else "f_chg")
			out.still = out.still and player.global_position.distance_to(at) < 0.6
		out.moved = out.moved or int(main.get("_room_round")) != epoch
		out.hurt = out.hurt or player.room_forced or (float(main.get("_room_hp")) < hp - 0.01 and int(sync.get("charging")) == 0)
		if order != "" and Time.get_ticks_msec() - t0 > int(sec * 700.0):
			Input.action_press(order)
		if (Time.get_ticks_msec() - t0) / 300 > n:
			n += 1
			await _shot(tag + "_h" + str(n))
	_attack(false)
	var fly: Node3D = main.get("_room_yin")
	var up := Time.get_ticks_msec()
	n = 0
	while Time.get_ticks_msec() - up < 1300:
		await process_frame
		if fly == null and is_instance_valid(main.get("_room_yin")):
			fly = main.get("_room_yin")
		if n < 14 and (Time.get_ticks_msec() - up) / 100 > n:
			n += 1
			await _shot("%s_r%02d" % [tag, n])
	if order != "":
		Input.action_release(order)
	(main.get("_room_drive") as RefCounted).disconnect("opened", opened)
	out["cast"] = _rows.duplicate()
	out["sight"] = _sights.duplicate()
	out["left"] = is_instance_valid(main.get("_room_yin"))
	out["scale"] = Engine.time_scale
	out["clock"] = float((last_ring.get("_fx") as Node).get("age")) if last_ring != null else 0.0
	while last_ring != null and bool(last_ring.call("showing")) and Time.get_ticks_msec() - up < 4000:
		await process_frame
	out["gone"] = (Time.get_ticks_msec() - up) / 1000.0
	out["after"] = last_ring != null and bool(last_ring.call("showing"))
	print("[room] ", tag, " ", out, " 最近的怪 ", snappedf(_near(), 0.1))
	return out


func _notice(e: Dictionary) -> void:
	var me := int(sync.get("self_id"))
	var kind := int(e.get("kind", 0))
	if int(e.get("source", e.get("id", -1))) != me:
		return
	if kind == 4:
		_rows.append([int(e.get("skill", 0)), int(e.get("castSeq", 0)), e.get("ok")])
	elif int(e.get("id", -1)) == me:
		_sights.append(int(e.get("hitIndex", 0)) & 255)
	elif kind == 6:
		_heavy += 1 if int(e.get("hitIndex", 0)) == 3000 else 0
		_hits[int(e.get("castSeq", 0))] = int(_hits.get(int(e.get("castSeq", 0)), 0)) + 1


# 蓄着挨打会断，那是规则，不算没放出来：断了就再按一次，最多五次。
func _whole(sec: float, tag: String, order := "") -> Dictionary:
	var out := {}
	for i in 5:
		out = await _hold(sec, tag, order)
		if out.moved:
			continue      # 试玩服正好把人挪走，换了轮，这一按不算
		if not out.hurt:
			break
		_ok(not str(out.open).begins_with("cg_cs_") and not str(out.open).begins_with("fin_") and not out.left, "挨打断了蓄力，没放出去也没留东西")
	return out


func _ring(o: Dictionary, kind: int) -> void:
	_ok(o.fx and int(o.kind) == kind and float(o.lag) < 0.06 and not o.after, "脚下气旋第 %d 种，和蓄力最多差 %.3f 秒，松手 %.1f 秒内收干净" % [int(o.kind), float(o.lag), float(o.gone)])


## E 剑气和普攻都走当前这套剑光
func _skin_check() -> void:
	var WS: GDScript = load("res://scripts/weapon_skin/ws.gd")
	var stage: Node3D = (load("res://scripts/weapon_skin/ws_stage.gd") as GDScript).call("stage")
	print("[room] 用着剑光 ", WS.call("worn"))
	await _free()
	await _approach(7000)
	var seen := {}
	var end := Time.get_ticks_msec() + 3600
	var hit := 0
	while Time.get_ticks_msec() < end:
		await process_frame
		if Time.get_ticks_msec() > end - 3600 + hit * 380:      # 连点，把四段打完
			hit += 1
			_attack(true)
			await _wait(0.05)
			_attack(false)
			await _shot("skin_a%d" % hit)
		for s: Object in stage.get("live"):
			seen["%d/%d" % [int(s.get("kind")), int(s.get("style"))]] = true
	await _shot("skin_m1")
	await _free()
	await _tap(KEY_E)
	end = Time.get_ticks_msec() + 2600
	var n := 0
	while Time.get_ticks_msec() < end:
		await process_frame
		if Time.get_ticks_msec() > end - 2500 + n * 300:
			await _tap(KEY_E)
			await _shot("skin_e%d" % n)
			n += 1
		for s: Object in stage.get("live"):
			seen["%d/%d" % [int(s.get("kind")), int(s.get("style"))]] = true
	var want := int(WS.call("style", int(WS.call("own_index"))))
	_ok(seen.has("0/%d" % want) and seen.has("1/%d" % want), "普攻和剑气都是第 %d 套：%s，同时最多 %d 个，被名额挡下 %d 个" % [want, str(seen.keys()), int(stage.get("peak")), int(stage.get("refused"))])
	await _wait(4.0)


## 等到同房真的有别人再开始，边打边记别人的刀光是第几套
func _peer_look() -> void:
	var WS: GDScript = load("res://scripts/weapon_skin/ws.gd")
	var stage: Node3D = (load("res://scripts/weapon_skin/ws_stage.gd") as GDScript).call("stage")
	var mine := int(WS.call("style", int(WS.call("own_index"))))
	var seen := {}
	var wrong := 0
	var hit := 0
	# 先等看得见对方，再打 40 秒；对方出了几招、离多近也记下来，没画出来时好分清是没放还是没画
	var heard := {}
	var gap := INF
	var me := int(sync.get("self_id"))
	sync.connect("notice", func(e: Dictionary) -> void:
		var id := int(e.get("id", -1))
		if id != me and (main.get("_room_people") as Dictionary).has(id) and e.has("skill"):
			heard[int(e.skill)] = int(heard.get(int(e.skill), 0)) + 1)
	var near := func() -> float:
		var best := INF
		for tag: Variant in (main.get("_room_people") as Dictionary).values():
			if is_instance_valid(tag) and (tag as Label3D).is_visible_in_tree():
				best = minf(best, (tag as Label3D).global_position.distance_to(player.global_position))
		return best
	var until := Time.get_ticks_msec() + 50000
	while Time.get_ticks_msec() < until and float(near.call()) == INF:
		await _wait(0.2)
	print("[room] 开打，对方离 %.1f 米" % float(near.call()))
	var end := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < end:
		gap = minf(gap, float(near.call()))
		await _tap(KEY_E if hit % 8 == 7 else KEY_J)
		hit += 1
		var till := Time.get_ticks_msec() + 300
		while Time.get_ticks_msec() < till:
			await process_frame
			for s: Object in stage.get("live"):
				if bool(s.get("own")):
					wrong += 1 if int(s.get("style")) != mine else 0
				else:
					var key := "%d/%d" % [int(s.get("kind")), int(s.get("style"))]
					if not seen.has(key):
						await _shot("peer_%d_%d" % [mine, seen.size()])
					seen[key] = int(seen.get(key, 0)) + 1
	print("[room] 我用第 ", mine, " 套，看到别人的 ", seen, " 听到对方出招 ", heard, " 最近时 ", snappedf(gap, 0.1), " 米")
	_ok(wrong == 0, "自己的一直是自己那套")
	_ok(seen.keys().any(func(k: String) -> bool: return k.begins_with("0/") and not k.ends_with("/%d" % mine)), "看得到别人的普攻，而且是对方那套")
	_ok(seen.keys().all(func(k: String) -> bool: return not k.ends_with("/%d" % mine)), "没有把自己那套画到别人身上")
	print("[room] 结束，不对的 ", _bad)
	quit(1 if _bad > 0 else 0)


func _fist() -> void:
	var tap := await _hold(0.08, "ftap")
	_ok(not tap.charging and str(tap.open) in ["zy1", "dash"], "点按还是普通拳：" + str(tap.open))
	var full := await _whole(1.3, "ffull")
	_ok(full.charging and full.k > 0.9 and full.pose, "按住转蓄力，蓄到 %.2f，架势摆上" % full.k)
	_ok(str(full.open) == "fin_fwd", "松手打出重拳：" + str(full.open))
	_ok(full.still, "蓄力时站住没被拉走")
	_ring(full, 0 if _wpn == "fist" else 1)
	_ok(_stay or _heavy > 0, "房间算到重拳 %d 下" % _heavy)
	var up := await _whole(1.0, "fup", "jump")
	_ok(str(up.open) == "fin_up", "松手前按空格 = 往上挑：" + str(up.open))
	await _wait(0.3)
	await _tap(KEY_V)
	await _wait(2.4)
	_ok(main.get("_room_awake") == true, "觉醒")
	var n := _heavy
	var aw := await _whole(1.2, "faw")
	_ok(aw.charging and aw.pose and not aw.yin and str(aw.open) == "fin_fwd", "觉醒也能蓄，没有剑的血瞳：" + str(aw.open))
	print("[room] 觉醒重拳打中 %d 下（觉醒第一拳常把怪直接打死，那就是 0；命中由服务端测试 canghong.test.ts 保证）" % (_heavy - n))
	var auto := await _whole(2.6, "fauto")
	_ok(str(auto.open).begins_with("fin_"), "一直不放也会自己打出去：" + str(auto.open))
	var again := await _hold(0.08, "ftap2")
	_ok(not again.charging and again.open != "", "之后点按照常：" + str(again.open))
	print("[room] 打中 ", _hits, " 重拳 ", _heavy)
	print("[room] 结束，不对的 ", _bad)
	quit(1 if _bad > 0 else 0)


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			_dir = a.trim_prefix("--shots=")
		_touch = _touch or a == "--touch"
		_stay = _stay or a == "--stay"
		_peer = _peer or a == "--peer"
		if a == "--fist":
			_wpn = "fist"
	change_scene_to_file(str(ProjectSettings.get_setting("application/run/main_scene")))
	var end := Time.get_ticks_msec() + 130000
	while Time.get_ticks_msec() < end:
		await _wait(0.5)
		if current_scene != null and current_scene.has_method("enter_from_gate") and current_scene.call("enter_from_gate", "city"):
			break
	main = current_scene
	print("[room] 过门 ", Time.get_ticks_msec() / 1000.0, " 秒")
	while Time.get_ticks_msec() < end and not (main.get("level") != null and main.call("_room_combat_allowed")):
		await _wait(0.5)
	print("[room] 能打了 ", Time.get_ticks_msec() / 1000.0, " 秒 图=", main.get("level") != null, " 提示=", main.get("_room_transport").get("state") if main.get("_room_transport") != null else "无连接")
	await _wait(2.5)
	sync = main.get("_room_combat")
	player = main.get("player") as Player
	sync.connect("notice", _notice)
	for i in 6:
		if player.weapon == _wpn:
			break
		main.call("_room_weapon", _wpn)      # 切换盘和数字键最后都走这里
		await _wait(1.0)
	print("[room] 兵器 ", player.weapon, " 渲染 ", RenderingServer.get_current_rendering_method(), " 手机档 ", preload("res://scripts/vfx.gd").lite)
	await _free()
	if player.weapon != _wpn or not main.call("_room_combat_allowed"):
		print("[room] 错   没进到能打的房间，后面不测\n[room] 结束，不对的 1")
		quit(1)
		return
	if player.st != Player.St.AIR:
		await _tap(KEY_F)
		await _wait(1.0)
	_attack(true)
	await _wait(0.06)
	_attack(false)
	await _wait(1.2)
	await _approach()

	if _peer:
		await _peer_look()
		return
	if _wpn == "fist":
		await _fist()
		return
	var tap := await _hold(0.08, "tap")
	_ok(not tap.charging and str(tap.open) == "cg1", "点按还是普通斩：" + str(tap.open))
	var full := await _whole(1.3, "full")
	_ok(full.charging and full.k > 0.9 and full.pose, "按住转蓄力，蓄到 %.2f，架势摆上" % full.k)
	_ok(str(full.open) == "cg_cs_f", "松手放出光刀：" + str(full.open))
	_ok(full.still, "蓄力时站住没被拉走")
	_ring(full, 0 if _wpn == "fist" else 1)
	await _skin_check()
	var up := await _whole(1.0, "up", "jump")
	_ok(str(up.open) == "cg_cs_u", "松手前按空格 = 往上挑：" + str(up.open))
	await _wait(0.3)

	await _tap(KEY_V)
	await _wait(2.4)
	_ok(main.get("_room_awake") == true, "觉醒")
	var yin := await _whole(1.2, "yin")
	_ok(yin.charging and yin.yin and yin.pose, "觉醒按住：血瞳出来了，蓄到 %.2f" % yin.k)
	_ring(yin, 2)
	_ok(str(yin.open) == "cg_cs_f" and not yin.left, "松手放出阴魔斩，手上没留东西")
	# 大招要在这次觉醒里放，所以排在前面。
	await _approach(7000)
	await _wait(0.3)
	await _free()
	if main.get("_room_awake") != true:      # 前面重试太久，觉醒到点了：槽是满的，再开一次
		await _tap(KEY_V)
		await _wait(2.4)
		await _free()
	_rows.clear()
	await _tap(KEY_R)
	var gate: Node3D = null
	var turn := int(main.get("_room_round"))
	var stood := player.center()
	for i in 26:
		await _wait(0.25)
		if gate == null:
			for n: Node in (preload("res://scripts/vfx.gd").root as Node).get_children():
				if n.get_script() != null and str((n.get_script() as Script).resource_path).ends_with("cg_oath.gd"):
					gate = n
		await _shot("ult_%02d" % i)
		if gate != null and i == 8:
			var off := (gate.get("c") as Vector3).distance_to(stood)
			_ok(off < 6.0, "大招画面在出手的地方，差 %.1f 米（人这会儿挪开 %.1f 米，换轮 %s），走到 %.2f 秒" % [off, stood.distance_to(player.center()), int(main.get("_room_round")) != turn, float(gate.get("t"))])
	_ok(gate != null, "大招画面出来了")
	print("[room] 大招回执 ", _rows)
	_ok(_rows.any(func(r: Array) -> bool: return r[0] == 16 and r[2] == true), "觉醒大招房间受理")
	var auto := await _whole(2.6, "auto")
	_ok(str(auto.open).begins_with("cg_cs_"), "一直不放也会自己放出去：" + str(auto.open))
	var again := await _hold(0.08, "tap2")
	_ok(not again.charging and again.open != "", "之后点按照常：" + str(again.open))
	print("[room] 打中 ", _hits)
	_ok(_stay or _hits.size() > 0, "房间算到了伤害")
	print("[room] 结束，不对的 ", _bad)
	quit(1 if _bad > 0 else 0)
