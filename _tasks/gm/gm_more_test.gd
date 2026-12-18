extends Node
## GM 面板「Boss / 成长 / 资源」三页自检（2026-12-18）：正式进图 → F10 → 逐页点。带 -- 参数 = 测试存档，不碰正式档。
##   python -I _tasks/trailer/run_hidden.py . _shots/gmx --resolution 1600x900 res://_tasks/gm/gm_more_test.tscn -- --city-hour=13 [--map=city|sfgate|tokyo_tower] [--tag=a]
## 图：_shots/preview/gmx<tag>_*.jpg；结论一行 [gmx] PASS / FAIL。故意不写 class_name。

const Profile := preload("res://scripts/raid_profile.gd")
const WX := preload("res://scripts/weapon_xp/wx.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const BkDir := preload("res://scripts/boss_kit/bk_director.gd")

var m: Node
var tag := "a"
var _bad := 0


func _arg(k: String, d := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.get_slice("=", 1)
	return d


func _ready() -> void:
	get_tree().create_timer(300.0, true, false, true).timeout.connect(func() -> void:
		print("[gmx] 超时退出")
		get_tree().quit(2))
	_run.call_deferred()


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func ok(nm: String, c: bool, txt := "") -> void:
	print("[gmx] ", "PASS " if c else "FAIL ", nm, "  ", txt)
	if not c:
		_bad += 1


func _tap(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	var u := e.duplicate() as InputEventKey
	u.pressed = false
	Input.parse_input_event(u)
	await _secs(0.3)


func snap(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.resize(1280, 1280 * im.get_height() / im.get_width())
	im.save_jpg("res://_shots/preview/gmx%s_%s.jpg" % [tag, nm], 0.88)


func _page(panel: Node, nm: String) -> Node:
	panel.call("show_page", nm)
	await _secs(0.5)
	return (panel.get("_gm") as Dictionary).get(nm)


func _run() -> void:
	m = get_parent()
	tag = _arg("--tag", "a")
	while bool(m.get("_switching")) or m.get("player") == null or m.get("level_ui") == null:
		await get_tree().process_frame
	await _secs(1.0)
	m.call("_enter_level", _arg("--map", "city"))
	while m.get("level") == null or bool(m.get("_switching")):
		await get_tree().process_frame
	await _secs(3.0)
	(m.get("cam") as Node).set("capture_mouse", false)
	var pl: Node3D = m.get("player")
	var en: Node = m.get_node("GameDebugEntry")
	await _tap(KEY_F10)
	await _secs(2.0)
	ok("F10 打开 GM 面板", bool(en.call("panel_open")))
	var panel: Node = en.get("_panel")
	var tabs: TabContainer = panel.get("_tabs")
	var titles: Array[String] = []
	for i in tabs.get_tab_count():
		titles.append(tabs.get_tab_title(i))
	print("[gmx] 页签：", " / ".join(titles))
	for need: String in ["Boss", "成长", "资源"]:
		ok("有「%s」页" % need, titles.has(need))

	# ---- 成长 ----
	var g: Node = await _page(panel, "成长")
	g.call("set_lv", 45)
	await _secs(0.3)
	ok("玩家等级设到 45", Profile.lv() == 45 and int(pl.get("realm_idx")) == 4, "lv=%d 段位=%d" % [Profile.lv(), int(pl.get("realm_idx"))])
	g.call("set_lv", 3)
	ok("玩家等级往下设到 3", Profile.lv() == 3 and int(pl.get("realm_idx")) == 0)
	g.call("set_wlv", "sword", 15)
	g.call("set_wlv", "fist", 7)
	ok("武器等级 剑 15 / 拳 7", WX.lv("sword") == 15 and WX.lv("fist") == 7)
	g.call("set_inherit", 20, 3)
	var bid := Store.bound_id()
	ok("本命传承 熟练 20 觉醒 3", bid != "" and Store.lv(bid) == 20 and Store.aw(bid) == 3, bid)
	g.call("set_inherit", 5, 1)
	ok("传承往下调到 5 / 1", Store.lv(bid) == 5 and Store.aw(bid) == 1)
	g.call("set_lv", 90)      # 下面打 Boss：低等级会被登场演出直接打死
	await snap("grow")

	# ---- 资源 ----
	var r: Node = await _page(panel, "资源")
	var ls0 := Profile.lingshi()
	Profile.add_lingshi(10000)
	r.call("sync")
	ok("灵石 +1 万", Profile.lingshi() == ls0 + 10000)
	var sg0 := Store.mat("shougu")
	var st0 := Profile.stash().size()
	r.call("give_set", 4)
	ok("仓库发一套传说装备", Profile.stash().size() == st0 + 5, "%d → %d" % [st0, Profile.stash().size()])
	var d := {}
	for k: String in Defs.DRAW_COST:
		d[k] = int(Defs.DRAW_COST[k]) * 10
	Store.add_mats(d)
	r.call("sync")
	ok("加 10 抽材料", Store.mat("shougu") == sg0 + int(Defs.DRAW_COST["shougu"]) * 10)
	await snap("res")

	# ---- Boss ----
	var b: Node = await _page(panel, "Boss")
	if b == null:
		ok("这张图有 Boss 页", false)
	elif b.get("cur") != null:
		var dir: Node = b.get("cur")
		b.call("go_arena")
		await _secs(0.5)
		b.call("appear_now")
		await _secs(1.0)
		ok("立刻开打", int(dir.get("state")) == BkDir.D.INTRO or int(dir.get("state")) == BkDir.D.FIGHT, str(dir.get("state")))
		var t := 0.0
		while int(dir.get("state")) != BkDir.D.FIGHT and t < 15.0:
			await _secs(0.25)
			t += 0.25
			if fmod(t, 1.0) < 0.01:
				print("[gmx] t=%.0f 主角 %s 导演 %d" % [t, str(pl.global_position.snapped(Vector3.ONE)), int(dir.get("state"))])
		var boss: Node = dir.get("boss")
		ok("进入战斗", int(dir.get("state")) == BkDir.D.FIGHT and boss != null)
		await _tap(KEY_F10)
		panel.call("show_page", "Boss")
		await _secs(0.4)
		b.call("set_phase", 1)
		await _secs(0.3)
		ok("跳到第 2 阶段", int(boss.get("phase")) == 1, str(boss.get("phase")))
		await snap("boss_phase")
		await _secs(4.0)
		b.call("set_hp", 0.1)
		await _secs(0.2)
		ok("血量设到 10% 不越锁血线", float(boss.call("hp_ratio")) >= float((boss.get("phase_at") as Array)[1]) - 0.01, "%.2f" % float(boss.call("hp_ratio")))
		b.call("kill")
		t = 0.0
		while int(dir.get("state")) != BkDir.D.WON and t < 10.0:
			await _secs(0.25)
			t += 0.25
		ok("击杀 → 导演 WON（走正常结算）", int(dir.get("state")) == BkDir.D.WON, "胜 %d 次" % int(dir.get("wins")))
		await snap("boss_won")
		b.call("appear_now")
		await _secs(1.0)
		ok("打赢后能再次立刻开打", int(dir.get("state")) == BkDir.D.INTRO or int(dir.get("state")) == BkDir.D.FIGHT)
		await _secs(1.0)
		b.call("retreat")
		await _secs(0.5)
		ok("撤走（不结算）", int(dir.get("state")) == BkDir.D.WAIT and dir.get("boss") == null)
	var lairs: Array = b.call("lairs", m.get("level")) if b != null else []
	print("[gmx] 巢穴首领 %d 只" % lairs.size())
	if not lairs.is_empty():
		var lb: Dictionary = lairs[0]
		b.call("lair_go", lb)
		await _secs(0.5)
		b.call("lair_spawn", lb)
		await _secs(1.5)
		ok("召唤巢穴首领 %s" % str(lb.get("name")), int(lb.get("state")) == 1)
		b.call("lair_kill", lb)
		await _secs(2.0)
		ok("击杀巢穴首领", int(lb.get("state")) == 2, str(lb.get("state")))
		await snap("lair")
	print("[gmx] 结论 ", "PASS" if _bad == 0 else "FAIL × %d" % _bad)
	get_tree().quit()
