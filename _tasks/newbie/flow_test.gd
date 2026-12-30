extends Node
## NQ-01 新手任务自检：全新测试档，从开机一路走。用传送和直接结算代替真人跑图、打怪，任务的判定全走正式代码。
##   python _tasks/trailer/run_hidden.py . _shots/nqf --resolution 1600x900 res://_tasks/newbie/flow_test.tscn -- --new-player --profile-tag=nqf --part=ch1 [--touch] [--tag=d]
##   --part=ch1 开机落地 → 1-6；--part=ch1b 配 --quest=1-7：到变身、撤离、回学院穿装备；--part=ch2 / ch3 / end 配 --quest=2-1 / 3-1 / 3-4；--part=edge 倒下、跳过、开过背包、没带装备
##   --part=act 配 --quest=1-3：用真按键打、闪、放招、变身、翻背包、扫描，看每个动作认不认得出来；--part=pick 搜完没东西可捡
##   --part=hall 配 --quest=1-10 / 2-1：只看学院里的样子（二十来秒）
##   机器上别的 Godot 开着时一次只跑一个：两个涩谷一起跑帧率会掉到个位数，等待就不准了
## 图：_shots/preview/nqf_<tag>_*.jpg；结论一行 [nqf] RESULT PASS / FAIL。故意不写 class_name。

const QStore := preload("res://scripts/quest/qs_store.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Items := preload("res://scripts/raid_items.gd")
const Mob := preload("res://scripts/raid_mob.gd")

var m: Node
var p: Player
var qc: Node = null
var tag := "d"
var part := "ch1"
var bad := 0
var t0 := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	t0 = Time.get_ticks_msec()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.get_slice("=", 1)
		elif a.begins_with("--part="):
			part = a.get_slice("=", 1)
	get_tree().create_timer(570.0, true, false, true).timeout.connect(func() -> void:
		print("[nqf] 超时，停在 ", QStore.cur(), " phase ", qc.get("phase") if is_instance_valid(qc) else "没了")
		_done(2))
	_run.call_deferred()


func _done(code: int) -> void:
	print("[nqf] RESULT ", "PASS" if code == 0 and bad == 0 else "FAIL", " ", part, "，错 ", bad, "，用时 %.0f 秒" % ((Time.get_ticks_msec() - t0) / 1000.0))
	get_tree().quit(code if code != 0 else mini(bad, 1))


func ok(c: bool, nm: String, txt := "") -> void:
	print("[nqf] ", "PASS " if c else "FAIL ", nm, "  ", txt)
	if not c:
		bad += 1


func secs(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


## 等到 f() 为真；最多 t 秒
func until(f: Callable, t: float) -> bool:
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while not bool(f.call()):
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().process_frame
	return true


func snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(1280, 1280 * im.get_height() / im.get_width())
	im.save_jpg("res://_shots/preview/nqf_%s_%s.jpg" % [tag, nm], 0.88)


func key(code: Key) -> void:
	for on: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = on
		Input.parse_input_event(e)
		await get_tree().process_frame


func raid() -> Node:
	return (m.get("level") as Node).get("raid")


func goto(x: float, z: float) -> void:
	p.force_ground()
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(x, float((m.get("level") as Node).call("floor_at", x, z)) + 0.05, z)


func to_target() -> void:
	var t: Variant = (qc.get("track") as Node).get("_target")
	if t is Vector3:
		goto((t as Vector3).x + 2.0, (t as Vector3).z)
	elif is_instance_valid(t):
		goto((t as Node3D).global_position.x + 2.5, (t as Node3D).global_position.z)


func cur() -> String:
	return QStore.cur()


## 等到第 id 条、已经亮出来
func on_quest(id: String, t := 40.0) -> bool:      # 刚进学院要先预热，机器忙时十几秒
	var r: bool = await until(func() -> bool: return cur() == id and str(qc.get("phase")) != "new", t)
	ok(r, "接到 " + id, "现在 %s / %s" % [cur(), qc.get("phase")])
	return r


## 等教学卡弹出来 → 截图 → 翻完
func read_card(id: String, shot := false) -> void:
	qc.set("_gap", 999.0)      # 自检不等 20 秒间隔
	var r: bool = await until(func() -> bool: return is_instance_valid(qc.get("card")) and str((qc.get("card") as Node).get("card")) == id, 24.0)
	ok(r, "教学卡 " + id)
	if not r:
		return
	await secs(1.0)
	if shot:
		await snap("card_" + id)
	var c: Node = qc.get("card")
	for i in 40:
		if not is_instance_valid(c) or bool(c.get("_closing")):
			break
		c.call("next")
		await secs(0.12)
	await secs(0.3)
	ok(not get_tree().paused, "关卡片后世界继续")


## 任务的东西为什么没亮出来
func why() -> String:
	var r := raid() if m.get("level") != null else null
	return "phase %s 可亮 %s 忙 %s cine %.2f 帧 %d 倒下 %s 搜打撤 %s" % [qc.get("phase"), qc.call("_ui_ok"),
			(qc.get("track") as Node).call("busy") if is_instance_valid(qc.get("track")) else "没有条", float((m.get("cam") as Node).get("cine_k")),
			int(Engine.get_frames_per_second()), p.dead, r.get("running") if r != null else "无"]


func accept() -> void:
	var r: bool = await until(func() -> bool: return bool((qc.get("say") as Node).call("waiting")), 15.0)
	ok(r, "接头人当面说话", "" if r else why())
	await secs(0.5)
	await snap("talk_" + cur())
	for i in 6:
		if bool((qc.get("say") as Node).call("waiting")):
			(qc.get("say") as Node).call("next")
			await secs(0.1)


func near_mob(elite := false) -> Node3D:
	var best: Node3D = null
	var bd := 140.0
	for x: Variant in raid().get("_mobs"):
		if is_instance_valid(x) and bool(x.call("is_alive")) and bool(x.get("elite")) == elite and not bool(x.get("boss")):
			var d := (x as Node3D).global_position.distance_to(p.global_position)
			if d < bd:
				bd = d
				best = x
	return best


## 打倒 n 只（走怪自己的受伤入口，死法和真打一样）
func slay(n: int, elite := false) -> void:
	for i in n:
		var got: bool = await until(func() -> bool: return near_mob(elite) != null, 14.0)
		if not got:
			ok(false, "找得到%s怪" % ("精英" if elite else ""))
			return
		var x := near_mob(elite)
		if x.global_position.distance_to(p.global_position) > 14.0:
			goto(x.global_position.x + 4.0, x.global_position.z)
			await secs(0.3)
		if is_instance_valid(x):
			x.call("net_damage", 9.0e9, Vector3.FORWARD, true, "", 0.0)
		await secs(0.35)


func sweep_left() -> Array:
	return qc.call("_left")


## 目标做到以后把剩下的怪清掉，直到换下一条
func clear_rest(t := 20.0) -> void:
	var id := cur()
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while cur() == id and Time.get_ticks_msec() < end:
		for x: Variant in sweep_left():
			if is_instance_valid(x) and bool(x.call("is_alive")):
				x.call("net_damage", 9.0e9, Vector3.FORWARD, true, "", 0.0)
		await secs(0.2)


## 打怪任务：次数够了、同一群里还有活的 → 不能换任务，追踪条改指剩下的；全倒下才换
func _hold(id: String, need := 0) -> void:
	await secs(0.8)
	var n := sweep_left().size() if cur() == id else 0
	print("[nqf] %s 次数够了，还剩 %d 只" % [id, n])
	if n == 0:
		ok(need == 0, id + " 应该还有没清的怪", cur())
		return
	ok(cur() == id, id + " 怪没清完不收尾", cur())
	ok(str(qc.get("_shown")).contains("清掉") and str((qc.get("track") as Node).get("_note")) == "还剩 %d 只" % sweep_left().size(), id + " 追踪条改成清怪", "%s / %s" % [qc.get("_shown"), (qc.get("track") as Node).get("_note")])
	ok(sweep_left().has((qc.get("track") as Node).get("_target")), id + " 指着剩下的怪")
	ok(str(qc.get("phase")) == "run" and not is_instance_valid(qc.get("card")), id + " 清怪时不冒下一条的话和教学卡")
	await snap("hold_" + id)
	await clear_rest()
	ok(cur() != id, id + " 清完就换下一条", cur())


func say_did(act: String, n := 1) -> void:
	for i in n:
		(qc.get("watch") as RefCounted).emit_signal("did", act)
		await get_tree().process_frame


func _run() -> void:
	m = get_parent()
	while m.get("quest_boot") == null or m.get("player") == null:
		await get_tree().process_frame
	(m.get("net") as Node).set("port_off", 2000 + OS.get_process_id() % 400 * 10)
	p = m.get("player")
	qc = (m.get("quest_boot") as Node).get("quest")
	ok(is_instance_valid(qc), "新号有新手任务")
	if not is_instance_valid(qc):
		_done(1)
		return
	(m.get("cam") as Node).set("capture_mouse", false)
	match part:
		"ch1":
			await _ch1()
		"ch1b":
			await _ch1b()
		"edge":
			await _edge()
		"ch2":
			await _ch2()
		"ch3":
			await _ch3()
		"end":
			await _end_part()
		"act":
			await _acts_real()
		"talk":
			await _talk_part()
		"clear":
			await _clear_part()
		"hall":
			# 只看学院里的样子（配 --quest=1-10 或 2-1），不进涩谷，二十来秒
			QStore.mark_seen("gear")      # 教学卡开着时菜单本来就不让开：这里只看菜单，不弹卡
			qc.set("_card_id", "")
			await until(func() -> bool: return str(qc.get("place")) == "hall", 60.0)
			await _clear_hall()
			await on_quest(cur())
			await secs(0.9)
			var tr: Node = qc.get("track")
			ok(tr != null and (tr as Control).is_visible_in_tree(), "学院里有追踪条", str(qc.get("_shown")))
			await snap("hall_" + cur())
			qc.call("open_menu")
			await secs(0.5)
			await snap("menu_" + cur())
			ok(is_instance_valid(qc.get("menu")), "菜单打得开")
			if not is_instance_valid(qc.get("menu")):
				_done(1)
				return
			((qc.get("menu") as Node).get("btns") as Array)[0].pressed.emit()
			await secs(0.3)
			var cd := is_instance_valid(qc.get("card"))      # 刚好轮到教学卡弹出来，世界是它停的
			ok(not get_tree().paused or cd, "菜单关掉以后世界继续", "教学卡开着" if cd else "")
			ok(not is_instance_valid(qc.get("menu")), "菜单收掉了")
		"hit":
			# 只试连招和传承命中（配 --quest=1-3），顺便记下战斗事件
			await _in_city()
			_guard_hp()
			(qc.get("watch") as RefCounted).connect("did", func(a: String) -> void: seen[a] = int(seen.get(a, 0)) + 1)
			p.melee.combat_event.connect(func(k: String, i: Dictionary) -> void:
				print("[nqf]   事件 %.1f %s step=%s heavy=%s layer=%s 变身=%s" % [Time.get_ticks_msec() / 1000.0, k, i.get("step"), i.get("heavy"), i.get("layer"), p.fruit.get("active")]))
			qc.set("_card_id", "")
			goto(-724.0, -716.0)
			await secs(1.0)
			for r in 3:
				await try_act("combo", _hit_once, 12.0)
			await try_act("trial", func() -> void:
				await tap("fruit")
				await secs(1.6), 12.0)
			# 龙息往镜头朝的方向去（kit_dragon：不锁目标，只在 ±8 度里吸附）：隔 6 米，背对着喷、正对着喷各三次
			var foe := near_mob()
			foe.set("hp_max", 1.0e6)      # 别喷死了换下一只：瞬移过去会打断变身
			foe.set("hp", 1.0e6)
			var got := []
			for turn: float in [PI, 0.0]:
				seen.erase("fruit_hit")
				for r in 3:
					p.global_position = foe.global_position + Vector3(6.0, 1.2, 0.0)
					await _breath(turn)
				got.append(int(seen.get("fruit_hit", 0)))
			print("[nqf] 喷三次数到打中：镜头背对着怪 %d 次，正对着怪 %d 次，变身还在 %s（%s）" % [got[0], got[1], p.fruit.get("active"), p.fruit.get("last_end")])
			ok(int(got[1]) > 0, "正对着怪喷得中")
		"pick":
			await _in_city()
			_guard_hp()
			QStore.mark_seen("search")
			qc.set("_card_id", "")
			# 搜完了、地上只有会自己吸走的材料：要指下一处，不能卡住
			await say_did("search", 2)
			await secs(1.2)
			ok(str(qc.get("_shown")).contains("再搜") and (qc.get("track") as Node).get("_target") != null, "没东西可捡就指下一处箱子", str(qc.get("_shown")))
			raid().call("spill", p.global_position + Vector3(6, 1, 0), [Items.herb(0, 1.0)], p.global_position + Vector3(6, 0, 0))
			await secs(3.0)
			ok(str(qc.get("_shown")).contains("捡起"), "掉了东西就指过去", str(qc.get("_shown")))
			await snap("pick")
			to_target()
			for i in 10:
				raid().call("pick_nearest")
				await secs(0.3)
			ok(cur() == "1-7", "捡起来就算", cur())
	_done(0)


func _in_city(t := 260.0) -> void:
	var r: bool = await until(func() -> bool: return str(qc.get("place")) == "city", t)
	ok(r, "进了涩谷", "%.0f 秒" % ((Time.get_ticks_msec() - t0) / 1000.0))


## 别让自检的主角被打死
func _guard_hp() -> void:
	while is_instance_valid(p) and part != "edge":
		p.melee.hp = p.melee.HP_MAX
		await get_tree().process_frame


func _ch1() -> void:
	await _in_city()
	_guard_hp()
	ok(Vector2(p.global_position.x + 720.0, p.global_position.z + 600.0).length() < 6.0, "落在大鸟居外", str(p.global_position.round()))
	await on_quest("1-1")
	await secs(1.2)
	await snap("1_land")
	var foes := 0
	for x: Variant in raid().get("_mobs"):
		if is_instance_valid(x) and (x as Node3D).global_position.distance_to(p.global_position) < 26.0:
			foes += 1
	ok(foes == 0, "落点 26 米内没有怪", str(foes))
	goto(-716.0, -622.0)
	p.face_now(PI)
	await until(func() -> bool: return cur() == "1-2", 6.0)
	await accept()
	await on_quest("1-2")
	await secs(1.5)
	await snap("2_run")
	goto(-720.0, -716.0)
	await on_quest("1-3")
	await read_card("attack", true)
	await slay(3)
	await say_did("combo")
	await _hold("1-3")
	await on_quest("1-4")
	print("[nqf] 1-4 下一群怪离这儿 ", _far())
	await secs(1.2)
	await snap("3_dodge")
	ok(not is_instance_valid(qc.get("card")), "没到怪跟前不弹闪避卡")
	to_target()
	await secs(1.0)
	to_target()
	await read_card("dodge")
	await say_did("dodge", 3)
	await clear_rest()
	await on_quest("1-5")
	print("[nqf] 1-5 下一群怪离这儿 ", _far())
	await read_card("skill")
	await say_did("skill", 2)
	await clear_rest()
	await on_quest("1-6")
	await read_card("search")
	# 真去搜：站到标记那个点旁边，等它自己翻完，再捡
	var bag0 := (raid().get("bag") as Array).size()
	for i in 2:
		await secs(0.8)
		to_target()
		var want := i + 1
		var got: bool = await until(func() -> bool: return int((qc.get("cnt") as Dictionary).get("search", 0)) >= want or cur() != "1-6", 20.0)
		ok(got, "搜完第 %d 处" % want)
		if i == 0:
			await snap("4_search")
	for i in 40:
		if cur() != "1-6":
			break
		if i % 8 == 0:      # 跟着标记走：指着掉落就去捡，没东西可捡会指下一处箱子
			await secs(1.0)
			print("[nqf] 捡东西：", qc.get("_shown"))
			to_target()
			await secs(0.3)
		raid().call("pick_nearest")
		await secs(0.4)
	ok((raid().get("bag") as Array).size() > bag0, "捡起来的进了背包", str((raid().get("bag") as Array).size()))
	await on_quest("1-7")


func _far() -> String:
	var t: Variant = (qc.get("track") as Node).get("_target")
	if t is Vector3:
		return "%d 米（刷怪点）" % int((t as Vector3).distance_to(p.global_position))
	return "%d 米" % int((t as Node3D).global_position.distance_to(p.global_position)) if is_instance_valid(t) else "没有"


func _ch1b() -> void:
	await _in_city()
	_guard_hp()
	goto(-720.0, -716.0)
	await on_quest("1-7")
	await read_card("bag")
	(raid().get("hud") as Node).call("toggle_bag")
	await secs(0.5)
	(raid().get("hud") as Node).call("toggle_bag")
	await clear_rest()
	await on_quest("1-8")
	goto(-720.0, -740.0)
	await secs(1.5)
	await snap("5_shrine")
	var both := func() -> bool: return bool((qc.get("say") as Node).call("is_open")) and str((qc.call("quest_tip") as Dictionary).get("tip", "")) != ""
	ok(not bool(both.call()), "对话条和按钮提示字不同时出")
	await read_card("dragon")
	ok(not bool(qc.get("_relax")), "石台附近有精英")
	(p.fruit as Node).call("_begin_eat", false)
	await secs(3.0)
	await snap("6_dragon")
	ok(int((qc.get("cnt") as Dictionary).get("trial", 0)) == 1, "数到变身")
	await slay(1, true)
	await _hold("1-8")
	await on_quest("1-9", 14.0)
	await read_card("extract")
	var e: Dictionary = (qc.get("anchor") as RefCounted).call("torii")
	ok(not e.is_empty() and bool(e["active"]) and str(e["kind"]) == "gate", "鸟居传送阵亮着、免费", str(e.get("name")))
	# 背包里放一件能穿的普通装备（自检用；正式游戏靠打怪掉）
	(raid().get("bag") as Array).append(Items.gear(0, 0, -1, 1, true))
	goto((e["pos"] as Vector3).x, (e["pos"] as Vector3).z)
	await secs(2.0)
	await snap("7_gate")
	var back: bool = await until(func() -> bool: return str(qc.get("place")) == "hall", 45.0)
	ok(back, "撤离回到学院")
	ok(cur() == "1-10", "接着教穿装备", cur())
	await _hall_gear()


func _hall_gear() -> void:
	await _clear_hall()      # 等级开放卡（2 级开放了什么）先弹，点掉它
	await on_quest("1-10", 10.0)
	await secs(1.0)
	await snap("9_hall")
	await read_card("gear")
	var i0 := -1
	for i in Profile.stash().size():
		if str(Profile.stash()[i].get("kind", "")) == "gear":
			i0 = i
			break
	ok(i0 >= 0 and Profile.equip(i0) == "", "穿上带回来的那件")
	await on_quest("2-1")
	await secs(1.2)
	await snap("10_gate")
	var tg: Variant = (qc.get("track") as Node).get("_target")
	ok(tg is Vector3, "指向超能传送门", str(tg))


## 当面说话：站着不收，走开就收（配 --quest=1-1）
func _talk_part() -> void:
	await _in_city()
	_guard_hp()
	await on_quest("1-1")
	var sy: Node = qc.get("say")
	goto(-716.0, -622.0)
	ok(await until(func() -> bool: return bool(sy.call("waiting")), 8.0), "走到凛跟前就说话")
	await secs(1.0)
	ok(bool(sy.call("waiting")), "站着不动不会收")
	await snap("talk_near")
	goto(-713.0, -619.0)      # 7 米
	await secs(0.5)
	ok(bool(sy.call("waiting")), "挪两步不会收")
	goto(-713.0, -615.0)      # 11 米
	var t := Time.get_ticks_msec()
	ok(await until(func() -> bool: return not bool(sy.call("is_open")), 2.0), "走开就收", "%d 毫秒" % (Time.get_ticks_msec() - t))
	await secs(0.5)
	await snap("talk_left")
	ok(cur() == "1-2" and str(qc.get("phase")) == "run" and str(qc.get("_shown")).begins_with("1-2"), "任务照样接下，追踪条写着去哪", str(qc.get("_shown")))
	goto(-714.0, -623.0)
	await secs(1.0)
	ok(not bool(sy.call("is_open")), "走回来不重复说")


## 清怪收尾的几种情况（配 --quest=1-3）
func _clear_part() -> void:
	await _in_city()
	_guard_hp()
	QStore.mark_seen("attack")
	qc.set("_card_id", "")
	goto(-720.0, -716.0)
	await on_quest("1-3")
	# 只真打倒一只，次数补满：同一群里没动手的那几只也要清（瞬移过来的，先等这群怪站齐）
	await secs(3.0)
	await slay(1)
	await say_did("kill", 2)
	await say_did("combo")
	await _hold("1-3", 1)
	# 闪够了 / 放够了，怪一只没倒：照样要清
	for a: Array in [["1-4", "dodge", 3], ["1-5", "skill", 2]]:
		QStore.mark_seen(str(a[1]))
		await on_quest(str(a[0]))
		qc.set("_card_id", "")
		await secs(1.0)
		print("[nqf] %s 下一群怪离这儿 %s" % [a[0], _far()])
		to_target()
		await secs(1.0)
		to_target()
		ok(await until(_winding, 12.0), "怪抬手了")
		await secs(0.3)
		await say_did(str(a[1]), int(a[2]))
		await _hold(str(a[0]), 1)
	# 不是打怪的任务：有怪追着我也先不换
	await on_quest("1-6")
	QStore.mark_seen("search")
	qc.set("_card_id", "")
	var x := near_mob()
	ok(x != null, "附近还有怪")
	if x == null:
		return
	goto(x.global_position.x + 5.0, x.global_position.z)
	x.call("alert")
	await secs(0.3)
	await say_did("search", 2)
	await say_did("pick")
	await secs(0.8)
	ok(cur() == "1-6" and str(qc.get("_shown")).contains("追你的怪"), "被追着的时候不换任务", str(qc.get("_shown")))
	await snap("hold_chase")
	# 甩开它们也行
	goto(-720.0, -600.0)
	ok(await until(func() -> bool: return cur() == "1-7", 8.0), "甩开了就换下一条", cur())


func _edge() -> void:
	await _in_city()
	await on_quest("1-1")
	# 开过背包：以后那条接到时看完卡就过
	(raid().get("hud") as Node).call("toggle_bag")
	await secs(0.4)
	(raid().get("hud") as Node).call("toggle_bag")
	ok(QStore.life("bag") == 1, "记住开过背包")
	# 先撞上怪：直接跳到打架
	goto(-728.0, -712.0)
	await say_did("combo")
	await on_quest("1-3")
	# 倒下：东西掉在地上，追踪条改成回去捡
	(raid().get("bag") as Array).append(Items.herb(0, 1.0))
	(raid().get("bag") as Array).append(Items.herb(0, 1.0))
	goto(-745.0, -690.0)
	await secs(0.3)
	var where := p.global_position
	p.melee.hp = 0.0
	raid().call("_die")
	await until(func() -> bool: return not bool(raid().get("_dying")), 15.0)
	await secs(1.5)
	ok(Vector2(p.global_position.x + 720.0, p.global_position.z + 600.0).length() < 6.0, "倒下后在鸟居外再起", str(p.global_position.round()))
	ok(str(qc.get("_shown")) == "_bag", "追踪条改成回去捡", str(qc.get("_shown")))
	await snap("edge_bag")
	goto(where.x, where.z)
	for i in 20:
		raid().call("pick_nearest")
		await secs(0.15)
	await secs(1.0)
	ok(str(qc.get("_shown")) != "_bag" and cur() == "1-3", "捡完接着原任务", str(qc.get("_shown")))
	await read_card("attack")
	# 菜单：跳过一步
	qc.call("open_menu")
	await secs(0.5)
	await snap("edge_menu")
	var mn: Node = qc.get("menu")
	ok(is_instance_valid(mn) and get_tree().paused, "菜单打开、世界停住")
	(mn.get("btns") as Array)[1].pressed.emit()
	await secs(0.3)
	ok(cur() == "1-4" and not get_tree().paused, "跳过这一步", cur())
	# 走到 1-7：开过背包，看完卡就过
	for id: String in ["1-4", "1-5", "1-6"]:
		await until(func() -> bool: return cur() == id, 5.0)
		qc.call("skip_step")
	await on_quest("1-7")
	await secs(1.0)
	ok(cur() == "1-7", "没看卡之前不算过")
	await read_card("bag")
	await on_quest("1-8")
	# 试用提前用掉、又倒下一次：改成打倒 4 只
	(load("res://scripts/unlocks.gd") as GDScript).call("use_trial")
	qc.call("_set_relax")
	ok((qc.call("_acts") as Array) == [["kill", 4]], "打不动精英时换成 4 只小怪", str(qc.call("_acts")))
	qc.call("skip_step")
	await on_quest("1-9")
	# 没带装备撤离：1-10 先放一放
	await say_did("extract")
	await until(func() -> bool: return cur() == "2-1", 5.0)
	ok(cur() == "2-1" and (QStore.data()["later"] as Array).has("1-10"), "没装备时先跳过穿装备", cur())
	qc.call("skip_all")
	await secs(0.5)
	ok(not QStore.active() and not is_instance_valid(qc), "全部跳过后总控拆掉")
	ok(bool((load("res://scripts/unlocks.gd") as GDScript).call("lv") == 1), "跳过不改等级")
	await snap("edge_after")


func _ch2() -> void:
	await until(func() -> bool: return str(qc.get("place")) == "hall", 60.0)
	await on_quest("2-1")
	m.call("enter_from_gate", "city")
	await _in_city()
	_guard_hp()
	await on_quest("2-2")
	await read_card("car")
	m.call("ensure_vehicle")
	ok(bool((m.get("_veh") as Node).call("enter")), "上车")
	await on_quest("2-3")
	await secs(1.5)
	await snap("c2_drive")
	(m.get("_veh") as Node).call("leave", true)
	await secs(0.5)
	for w: String in ["ring_1", "ring_2", "ring_3"]:
		var v: Vector3 = (qc.get("anchor") as RefCounted).call("spot", w)
		ok((qc.get("track") as Node).get("_target") is Vector3 and ((qc.get("track") as Node).get("_target") as Vector3).distance_to(v) < 5.0, "指向路点 " + w, str((qc.get("track") as Node).get("_target")))
		goto(v.x, v.z)
		await secs(1.3)
	goto(676.0, -484.0)
	await accept()
	await on_quest("2-4")
	await secs(1.5)
	await snap("c2_level")
	print("[nqf] 说明 ", (qc.get("track") as Node).get("_note"))
	while Profile.lv() < 4:
		raid().call("add_exp", 60.0)
	await clear_rest()
	await on_quest("2-6")
	await read_card("scan")
	(raid().get("shenshi") as Node).call("scan")
	await secs(0.6)
	ok(int((qc.get("cnt") as Dictionary).get("scan", 0)) >= 1, "数到扫描")
	await say_did("search")
	await clear_rest()
	await on_quest("2-7")
	goto(716.0, -600.0)
	await secs(1.5)
	await snap("c2_tower")
	await slay(1, true)
	await _hold("2-7")
	await on_quest("2-8", 14.0)
	await read_card("gates")
	await say_did("extract")
	await until(func() -> bool: return cur() == "3-1", 5.0)
	ok(cur() == "3-1", "第二章做完", cur())


func _ch3() -> void:
	await until(func() -> bool: return str(qc.get("place")) == "hall", 60.0)
	m.call("enter_from_gate", "city")
	await _in_city()
	_guard_hp()
	await on_quest("3-1")
	goto(1008.0, -388.0)
	await until(func() -> bool: return cur() == "3-2", 6.0)
	await accept()
	await on_quest("3-2")
	await secs(1.0)
	await snap("c3_sea")
	while Profile.lv() < 7:
		raid().call("add_exp", 200.0)
	await clear_rest()
	await on_quest("3-3")
	await say_did("extract")
	await until(func() -> bool: return cur() == "3-4", 5.0)
	await until(func() -> bool: return str(qc.get("_shown")) == "_back", 10.0)
	ok(str(qc.get("_shown")) == "_back", "在涩谷时先指回传送阵", str(qc.get("_shown")))
	await secs(0.5)
	await snap("c3_back")


## 学院：关掉「等级开放」卡，直到大厅空下来
func _clear_hall() -> void:
	var calm := 0
	for i in 60:
		var unl: Variant = (m.get("hud") as Node).get("_unl")
		if is_instance_valid(unl) and bool(unl.call("is_open")):
			unl.call("close")
			calm = 0
		else:
			calm += 1
		if calm > 8:
			break
		await secs(0.25)


func _end_part() -> void:
	await until(func() -> bool: return str(qc.get("place")) == "hall", 60.0)
	var inh: GDScript = load("res://scripts/inherit/inherit_store.gd")
	Profile.data()["lv"] = 7
	await _clear_hall()
	await on_quest("3-4")
	await secs(1.0)
	await snap("c3_hall")
	await read_card("inherit")
	ok((inh.call("draw", 10, 0) as Array).size() == 10, "十连", str(inh.get("last_err")))
	await on_quest("3-5")
	await secs(1.0)
	var fan := ""
	for id: String in inh.call("owned_ids"):
		if int((load("res://scripts/inherit/inherit_defs.gd") as GDScript).call("tier_of", id)) == 0:
			fan = id
	ok(fan != "", "抽到了凡阶", fan)
	ok(str(inh.call("bind", fan, true)) == "", "吃下凡阶", str(inh.get("last_err")))
	await on_quest("3-6")
	m.call("enter_from_gate", "city")
	await until(func() -> bool: return str(qc.get("place")) == "city", 60.0)
	_guard_hp()
	ok(Vector2(p.global_position.x - 1008.0, p.global_position.z + 382.0).length() < 8.0, "第三章落在阿岬旁边", str(p.global_position.round()))
	await secs(1.0)
	await snap("c3_land")
	await read_card("inherit_use")
	await say_did("fruit")
	await say_did("fruit_hit", 3)
	await clear_rest()
	await on_quest("3-7")
	# 毕业那段话没听完就走开：收起来、不算毕业；走回来重新说
	goto(1008.0, -388.0)
	ok(await until(func() -> bool: return bool((qc.get("say") as Node).call("waiting")), 6.0), "走到跟前就说话")
	goto(1008.0, -374.0)
	await secs(0.6)
	ok(not bool((qc.get("say") as Node).call("is_open")) and cur() == "3-7" and not is_instance_valid(qc.get("card")), "没听完走开不算毕业", cur())
	goto(1008.0, -388.0)
	await accept()
	await read_card("danger")
	await until(func() -> bool: return cur() == "", 5.0)
	await secs(1.0)
	await snap("c3_end")
	ok(not QStore.active(), "毕业", cur())


# ---------- 真按键 ----------

func act(a: String, on: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = on
	ev.strength = 1.0 if on else 0.0
	Input.parse_input_event(ev)


func tap(a: String, hold := 0.08) -> void:
	act(a, true)
	await secs(hold)
	act(a, false)


var seen := {}


func saw(a: String) -> bool:
	return int(seen.get(a, 0)) > 0


## 反复做 f，直到看出动作 a；最多 t 秒
func try_act(a: String, f: Callable, t: float) -> void:
	seen.erase(a)
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while not saw(a) and Time.get_ticks_msec() < end:
		await f.call()
	ok(saw(a), "真按键认得出 " + a, "%.1f 秒内" % (t - (end - Time.get_ticks_msec()) / 1000.0))


func _close_in(r := 5.0) -> void:
	var x := near_mob()
	if x != null and x.global_position.distance_to(p.global_position) > r:
		goto(x.global_position.x + 2.6, x.global_position.z)
		await secs(0.15)
	if x != null:
		var d := x.global_position - p.global_position
		p.face_now(atan2(-d.x, -d.z))


func _winding() -> bool:
	return bool(qc.call("_windup"))


func _acts_real() -> void:
	await _in_city()
	_guard_hp()
	(qc.get("watch") as RefCounted).connect("did", func(a: String) -> void: seen[a] = int(seen.get(a, 0)) + 1)
	for c: String in ["attack", "dodge", "skill", "search", "bag", "dragon", "scan"]:
		QStore.mark_seen(c)      # 这一段只看按键，不弹卡
	qc.set("_card_id", "")
	goto(-724.0, -716.0)
	await secs(1.0)
	p.melee.combat_event.connect(func(k: String, i: Dictionary) -> void:
		if k in ["air_skill", "fruit_begin", "fruit_end"]:
			print("[nqf]   事件 %.1f %s layer=%s 变身=%s 帧 %d" % [Time.get_ticks_msec() / 1000.0, k, i.get("layer"), p.fruit.get("active"), int(Engine.get_frames_per_second())]))
	await try_act("combo", _hit_once, 20.0)
	var pk: Dictionary = (qc.get("watch") as RefCounted).get("_pack")
	ok(not pk.is_empty(), "真打中的怪记进要清的那群", "%d 只" % pk.size())
	await try_act("kill", func() -> void:
		await _close_in()
		await tap("attack")
		await secs(0.2), 25.0)
	await try_act("dodge", func() -> void:
		await _close_in()
		if await until(_winding, 3.0):
			act("move_left", true)
			await tap("sprint")
			await secs(0.3)
			act("move_left", false), 20.0)
	while Profile.lv() < 4:      # 扫描 4 级开放（任务 2-4 就是升到 4 级）
		raid().call("add_exp", 60.0)
	await secs(0.5)
	await try_act("skill", func() -> void:
		await _close_in(7.0)
		await tap("air_shot", 1.2)
		await secs(1.0), 20.0)
	await try_act("scan", func() -> void:
		await key(KEY_C)
		await secs(0.6), 6.0)
	await try_act("bag", func() -> void:
		await tap("bag")
		await secs(0.4)
		await tap("bag")
		await secs(0.2), 5.0)
	await try_act("trial", func() -> void:
		await tap("fruit")
		await secs(2.5), 12.0)
	await try_act("fruit_hit", _breath, 14.0)


func _hit_once() -> void:
	await _close_in()
	await tap("attack")
	await secs(0.2)


func _breath(turn := 0.0) -> void:
	await _close_in(7.0)
	var x := near_mob()
	if x != null:      # 喷吐跟镜头走：真人是看着怪放的，脚本得把镜头也转过去
		var d := x.global_position - p.global_position
		(m.get("cam") as Node).set("yaw", atan2(-d.x, -d.z) + turn)
	print("[nqf]   放招前：变身=%s 最近的怪 %.1f 米 状态 %s" % [p.fruit.get("active"), x.global_position.distance_to(p.global_position) if x != null else -1.0, p.air.state])
	await tap("air_shot", 0.4)
	await secs(1.0)
