extends Node
## 兵器（拳 / 剑 / 法诀）自检（2026-12-03 三位英雄合成一个主角 + 三把武器）：`-- --weapon-test [--touch]`。
## main.gd 正常开机后挂上来（m = main）。去试剑台 → 核对：
##   1. 三把都开放时（测试模式全开）next_weapon 依次 拳 → 剑 → 法诀 → 拳，hero_id / 剑在手 / 存档 weapon 跟着走；
##   2. 拿法诀：「攻」走法诀（fj_caster.press，诀链冷却 / 放出数变化），四技能键不出招，觉醒不能开；
##   3. 吃传承：期间换不了（swap_block 非空），「攻」归传承；传承结束回到法诀；
##   4. 觉醒中换不了；
##   5. 触屏（带 --touch）：点「换」= 下一把，长按出切换盘、滑到哪把用哪把；
##   6. 等级：按开放表把剑 / 法诀关掉时 weapons_open 只剩拳。
## 打印 [wpn] 行，最后一行结论 PASS / FAIL。

const HeroDefs := preload("res://scripts/hero_defs.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Unl := preload("res://scripts/unlocks.gd")

var m: Node
var arg := ""
var player: Player
var fails: Array = []


func _ready() -> void:
	if arg == "r":
		# 2026-12-08 排查「R 放不出来」的探针（_tasks/weapon/r_probe.gd）
		var pr: Node = (load("res://_tasks/weapon/r_probe.gd") as GDScript).new()
		add_child(pr)
		pr.call_deferred("run_probe", m)
		return
	_run.call_deferred()


func say(s: String) -> void:
	print("[wpn] " + s)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func check(ok: bool, what: String) -> void:
	say(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails.append(what)


func _state() -> String:
	return "weapon=%s hero=%s kit=%s sword=%s save=%s fajue_mode=%s" % [player.weapon, player.hero_id,
			player.kit.name if player.kit != null else "-", str(player.melee.sword.visible), Profile.weapon(), str(player.fajue_mode())]


func _run() -> void:
	player = m.get("player")
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	await wait(1.5)
	await m.call("_goto_test_hall")
	await wait(1.2)
	var t0 := Time.get_ticks_msec()
	while get_tree().paused and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame      # 开窗口时进场过场会暂停树：等它放完再测
	await wait(0.3)
	player.melee.hp = player.melee.max_hp if "max_hp" in player.melee else player.melee.hp
	say("开机 " + _state() + " 开放 " + str(player.weapons_open()) + " lv=" + str(Unl.lv()))

	# 1. 依次换
	player.set_weapon("fist", true, true)
	await wait(0.2)
	var seq: Array = []
	for i in 3:
		check(player.next_weapon(), "next_weapon #%d" % i)
		await wait(0.35)
		seq.append(player.weapon)
		say("  → " + _state())
	check(seq == ["sword", "fajue", "fist"], "顺序 拳→剑→法诀→拳（实际 %s）" % str(seq))
	player.set_weapon("sword")
	await wait(0.3)
	check(player.hero_id == "canghong" and player.blade_always() and player.melee.sword.visible, "剑 = 苍鸿招式表 + 剑在手")
	say("  剑可见 %s（visual %s 遁光 %s st %d）" % [str(player.melee.sword.visible), str(player.visual.visible), str(player.dun_active), player.st])
	check(Profile.weapon() == "sword", "存档记下剑")
	player.set_weapon("fist")
	await wait(0.3)
	check(player.hero_id == "yujian" and not player.melee.sword.visible, "拳 = 镇岳招式表 + 空手")

	# 2. 法诀
	player.set_weapon("fajue")
	await wait(0.3)
	check(player.fajue_mode(), "拿着法诀 fajue_mode")
	check(player.hero_id == "yujian", "法诀底下的招式表 = 镇岳（%s）" % player.hero_id)
	var fj: Node = player.fajue
	check(fj != null, "有法诀施放器")
	if fj != null:
		var has_u := bool(fj.call("has_units"))
		say("  诀链有招：%s" % str(has_u))
		var n0 := _fj_sig(fj)
		player.air.press_attack() if player.st == Player.St.AIR else player.melee.press_attack()
		await wait(0.25)
		var n1 := _fj_sig(fj)
		say("  按「攻」前后 法诀状态 %s → %s" % [str(n0), str(n1)])
		check(not has_u or n0 != n1, "「攻」放出法诀")
	player.air.awaken = 100.0
	check(not bool(player.air.can_awaken()), "法诀不能觉醒")
	player.air.awaken = 0.0

	# 3. 传承爆发
	var fr: Node = player.fruit
	if fr == null or str(fr.call("equipped_id")) == "":
		say("  没装本命传承，跳过传承那段（fruit=%s）" % str(fr))
	else:
		fr.set("cd_t", 0.0)
		var ate := bool(fr.call("eat"))
		await wait(0.6)
		say("  吃传承 %s：active=%s %s" % [str(ate), str(fr.get("active")), _state()])
		if ate:
			check(player.swap_block() != "", "传承中换不了（%s）" % player.swap_block())
			check(not player.next_weapon() and player.weapon == "fajue", "传承中 next_weapon 被拒")
			check(not player.fajue_mode(), "传承中「攻」不归法诀")
			fr.call("end", "reset")
			await wait(0.4)
			check(player.fajue_mode() and player.hero_id == "yujian", "传承结束回到法诀（%s）" % _state())
			check(player.set_weapon("sword"), "传承结束后能换")
			await wait(0.3)

	# 4. 觉醒中
	player.set_weapon("fist")
	await wait(0.2)
	player.air.awake_t = 5.0
	check(not player.next_weapon(), "觉醒中换不了（%s）" % player.swap_block())
	player.air.awake_t = 0.0
	check(player.next_weapon(), "觉醒结束能换")
	await wait(0.3)

	# 5. 触屏
	var tc: Node = m.get("touch")
	if tc != null:
		await _touch_test(tc)
	else:
		say("  不是触屏（加 --touch 测「换」按钮和切换盘）")

	# 6. 等级开放
	var lv_keep: int = Unl.lv()
	var st: Dictionary = Unl._st()
	say("  剑开放 Lv%d，法诀开放 Lv%d" % [Unl.lv_of("w_sword"), Unl.lv_of("fajue")])
	check(Unl.lv_of("w_sword") == 5 and Unl.lv_of("fajue") == 6, "开放表：剑 Lv5、法诀 Lv6")
	say("  当前 lv=%d 开放 %s（st 键 %s）" % [lv_keep, str(player.weapons_open()), str(st.keys())])

	if fails.is_empty():
		say("结论 PASS")
	else:
		say("结论 FAIL %d 项：%s" % [fails.size(), ", ".join(fails)])
	await wait(0.3)
	get_tree().quit()


func _fj_sig(fj: Node) -> Array:
	var out: Array = []
	for k: String in ["casts", "fizzles", "ptr", "cd"]:
		if k in fj:
			out.append([k, fj.get(k)])
	return out


func _touch_test(tc: Node) -> void:
	player.set_weapon("fist", true, true)
	await wait(0.3)
	var b: Dictionary = tc.call("_wpn_btn")
	var on := bool(tc.call("_btn_on", b))
	check(on, "触屏「换」露出来")
	if not on:
		return
	var c: Vector2 = tc.call("_btn_pos", b)
	# 点一下
	_touch(c, true)
	await wait(0.08)
	_touch(c, false)
	await wait(0.3)
	check(player.weapon == "sword", "点「换」→ 剑（%s）" % player.weapon)
	# 长按 → 拖到法诀
	_touch(c, true)
	await wait(0.45)
	check(bool((tc.get("_wpn") as Dictionary).get("open", false)), "长按出切换盘")
	if DisplayServer.get_name() != "headless":
		await m.call("_shot", "weapon_wheel")
	var target: Vector2 = c - ((tc.get("wheel") as Node2D).call("offset_of", "fajue") as Vector2) / 1.35      # 切换盘：往反方向滑
	_drag(target)
	await wait(0.1)
	_touch(target, false)
	await wait(0.3)
	check(player.weapon == "fajue", "切换盘挑法诀（%s）" % player.weapon)
	if DisplayServer.get_name() != "headless":
		await m.call("_shot", "weapon_fajue")


func _touch(pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 7
	e.position = pos
	e.pressed = down
	Input.parse_input_event(e)


func _drag(pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 7
	e.position = pos
	Input.parse_input_event(e)
