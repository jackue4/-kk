extends "res://scripts/xiu_map_selftest.gd"
## 按等级开放自检（2026-12-02，设计 _tasks/unlock/DESIGN.md）：`-- --unlock-test [--touch]`（unlock_ui.gd 看到这个参数时建这个节点），
## 测试存档（新号：炼气一层），打印 [xiu] 各项，截图 _shots/preview/unl_*.jpg（--headless 时不截）。
##   1 主城 · 炼气一层：自动弹「初入仙途」卡（技能一 / 闪身 / 御剑）；右上角只有 英雄 / 备战 / 境界；技能二三四不露、按了放不出；
##     护体放不出、觉醒槽不攒；「果」= 化龙试用（能吃）
##   2 进涩谷：第一条引导是化龙试用（手机上圈「果」）→ 吃下 / 收掉 → 试用用掉、「果」藏起来 → 引导换成技能一 → 陨落回城
##   3 炼气三层：卡（护体 / 神识 / 上古传承）；传承三颗入口出来；本命化龙是神阶 →「果」锁着写化神；护体能用了
##   4 筑基一层：卡；技能二露出来；坊市压暗带锁（预告），点了不开
##   5 结丹一层：卡（三层的东西一起，排两列）；境界页写下一个开放
##   6 元婴一层：卡；觉醒槽满了能觉醒
## 2026-12-17 技能二三四改成按武器等级开（weapon_xp/wx_skill.gd）：开放卡里不再有它们；第 4 / 5 步改测存档里拳到 Lv5 / Lv15 时露出来。
## 故意不写 class_name。

const Unl := preload("res://scripts/unlocks.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")

var hud: Node
var ui: Node


func _run() -> void:
	await wait(2.0)
	player = m.get("player")
	cam = m.get("cam")
	hud = m.get("hud")
	ui = hud.get("_unl") if hud != null else null
	arg = "city"
	say("按等级开放自检：测试存档 %s 等级 %d（%s）英雄 %s" % [Profile.test_mode(), Unl.lv(), Unl.lv_name(Unl.lv()), player.hero_id])
	check("新号从觉醒者一层起", Unl.lv() == 1 and ui != null, "lv %d ui %s" % [Unl.lv(), str(ui)])
	await _step_lv1()
	await _step_level_tips()
	# 2026-12-10 LV-90：一段位 10 级，开放点挪到 7 / 11 / 21 / 31 级（unlocks.gd 的 LIST；老版是 3 / 4 / 7 / 10）
	await _set_lv(7, 0)
	await _step_lv3()
	await _set_lv(11, 1)
	await _step_lv4()
	await _set_lv(21, 2)
	await _step_lv7()
	await _set_lv(31, 3)
	await _step_lv10()
	say("总计 失败 %d 项（通过 %d 项，用时 %.0f 秒）" % [fails, passes, float(Time.get_ticks_msec() - _t0) / 1000.0])
	await wait(0.5)
	get_tree().quit(0 if fails == 0 else 1)


func _shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await m.call("_shot", "unl_" + tag)


## 2026-12-17 改存档里武器 id 的等级（weapon_xp/wx.gd 的 "wxp" 键）
func _set_wlv(id: String, l: int) -> void:
	var all: Variant = Profile.data().get("wxp", {})
	if not (all is Dictionary):
		all = {}
	(all as Dictionary)[id] = [l, 0.0]
	Profile.data()["wxp"] = all


## 改存档里的等级 / 境界（主角境界跟着），等主城自己弹开放卡
func _set_lv(lv_v: int, realm: int) -> void:
	Profile.data()["realm"] = realm
	Profile.data()["lv"] = lv_v
	Profile.data()["xp"] = 0.0
	player.set_realm(realm, false)
	Profile.save()
	await frames(2)


## 等开放卡弹出来（n = 第几次），拍一张，点「知道了」
func _card(n: int, tag: String, want: Array) -> void:
	var tw := 0.0
	while int(ui.get("shown_n")) < n and tw < 6.0:
		await wait(0.1)
		tw += 0.1
	var ids: Array = ui.get("last_items")
	var ok := int(ui.get("shown_n")) == n and bool(ui.call("is_open"))
	for w: String in want:
		ok = ok and ids.has(w)
	check("开放卡 · %s" % Unl.lv_name(Unl.lv()), ok and get_tree().paused, "等了 %.1f 秒 内容 %s 暂停 %s" % [tw, str(ids), str(get_tree().paused)])
	# 一层一页：挨页拍，最后一页点「知道了」
	var pi: Vector2i = ui.call("page_info")
	check("开放卡分页（一层一页）", pi.y == _levels(ids), "%d 页" % pi.y)
	for p in pi.y:
		await wait(1.4)      # 圆片一个个化开
		await _shot("card_%s_p%d" % [tag, p + 1])
		if p < pi.y - 1:
			ui.call("_next_page")
	ui.call("close")
	await wait(0.4)
	check("开放卡收起 → 记进存档", not bool(ui.call("is_open")) and not get_tree().paused and Unl.pending().is_empty(),
			"seen %d" % int(Unl._st().get("seen", -1)))


## 这些开放项跨了几层
func _levels(ids: Array) -> int:
	var ls := {}
	for id: String in ids:
		ls[Unl.lv_of(id)] = true
	return ls.size()


func _dock_vis() -> Dictionary:
	var out := {}
	for k: String in ["_fj_btn", "_codex_btn", "_draw_btn", "_inh_btn", "_bag_btn"]:
		var b: Variant = hud.get(k)
		if b != null:
			out[k] = [bool((b as Button).visible), bool((b as Button).get_meta("locked", false))]
	var d: Array = hud.get("_dock")
	for i in d.size():
		out["dock%d" % i] = [bool((d[i] as Button).visible), bool((d[i] as Button).get_meta("locked", false))]
	return out


func _air() -> void:
	if player.st != Player.St.AIR:
		player.enter_air_combat()
	await frames(3)


# ---------- 1 炼气一层 ----------

func _step_lv1() -> void:
	await _card(1, "lv1", ["skill1", "dash", "fly"])
	await frames(3)
	var dv := _dock_vis()
	# 2026-12-03 英雄入口去掉了：_dock = [坊市, 境界]
	var dock_ok := bool(dv["_bag_btn"][0]) and bool(dv["dock1"][0]) and not bool(dv["dock0"][0]) \
			and not bool(dv.get("_inh_btn", [false])[0]) and not bool(dv.get("_fj_btn", [false])[0])
	check("右上角入口：只有 备战 / 境界", dock_ok, str(dv))
	var kit: Node = player.kit
	check("技能二三四不露", bool(kit.call("btn_visible", 0)) and not bool(kit.call("btn_visible", 1)) and not bool(kit.call("btn_visible", 2))
			and not bool(kit.call("btn_visible", 3)), "")
	await _air()
	var n0: int = (kit.get("log_lines") as Array).size()
	kit.call("press", 1)
	kit.call("press", 3)
	await frames(2)
	check("按没开放的技能放不出", (kit.get("log_lines") as Array).size() == n0, "")
	var a = player.air
	a.press_guard()
	await frames(2)
	check("护体没开放", a.state != a.A.GUARD, "state %d" % int(a.state))
	a.release_guard()
	a.awaken = 100.0
	await frames(2)
	check("觉醒槽不攒、觉醒不了", a.awaken == 0.0 and not a.can_awaken(), "awaken %.0f" % a.awaken)
	var fr: Node = player.fruit
	check("果 = 化龙试用（能吃）", int(fr.call("btn_mode")) == 1 and str(fr.call("lv_block")) == "" and str(fr.call("equipped_id")) == "hualong",
			"mode %d block「%s」本命 %s" % [int(fr.call("btn_mode")), str(fr.call("lv_block")), str(fr.call("equipped_id"))])
	await _shot("hub_lv1")
	player.force_ground()
	await frames(3)


# ---------- 2 关卡里的引导 ----------

func _step_level_tips() -> void:
	if not await enter(0):
		return
	keep = true
	await wait(1.5)
	check("第一条引导 = 化龙试用", str(ui.get("last_tip")) == "trial", "tip %s" % str(ui.get("last_tip")))
	var tc: Variant = m.get("touch")
	if tc != null:
		check("手机：圈的是「果」", str(tc.get("tip_btn")) == "fruit" and str(tc.get("tip_text")) != "", "btn %s 字 %s" % [str(tc.get("tip_btn")), str(tc.get("tip_text"))])
	await _shot("tip_trial")
	var fr: Node = player.fruit
	var ate := bool(fr.call("eat"))
	await wait(0.6)
	check("试用：吃下化龙", ate and bool(fr.get("active")) and bool(Unl._st().get("trial", false)), "")
	await _shot("trial_on")
	fr.call("end", "time")
	await wait(1.2)
	check("试用结束：「果」藏起来", int(fr.call("btn_mode")) == 0 and not bool(fr.call("eat")), "mode %d 提示「%s」" % [int(fr.call("btn_mode")), str(fr.call("lv_block"))])
	await _shot("trial_end")
	await wait(1.2)
	check("引导换成技能一", str(ui.get("last_tip")) == "skill1", "tip %s" % str(ui.get("last_tip")))
	await _shot("tip_skill1")
	# 放一下技能一：这条引导就收掉
	await _air()
	var kit: Node = player.kit
	for i in 20:
		kit.call("press", 0)
		await wait(0.15)
		if Unl.used("skill1"):
			break
	check("放过技能一 → 引导收掉", Unl.used("skill1"), "used %s" % str(Unl._st().get("used")))
	await wait(0.5)
	check("下一条引导 = 闪身", str(ui.get("last_tip")) == "dash", "tip %s" % str(ui.get("last_tip")))
	keep = false
	player.force_ground()      # 空战里只把气血改成 0 不会判死（空战那边挨打才结算）：先落地
	await frames(3)
	player.melee.hp = 0.0      # 气血归零 → 陨落。2026-12-10 常驻世界（涩谷）：不出图，停几秒原地附近满状态再起
	var tw := 0.0
	while not bool(mgr.get("_dying")) and not player.dead and tw < 6.0:
		await get_tree().process_frame
		tw += get_process_delta_time()
	if not bool(mgr.get("_dying")) and not player.dead:
		player.die_now()      # 兜底：还没判死就直接判死
	tw = 0.0
	while (bool(mgr.get("_dying")) or player.dead) and tw < 10.0:
		await get_tree().process_frame
		tw += get_process_delta_time()
	check("陨落后原地附近再起（不出图）", m.get("level") != null and not player.dead, "等了 %.1f 秒" % tw)
	m.call("_return_to_hall")      # 走传送阵回主城那条路
	var back := await wait_hub(40.0)
	check("再起后回主城", back, "")
	await wait(1.0)


# ---------- 3 炼气三层 ----------

func _step_lv3() -> void:
	await _card(2, "lv3", ["guard", "shenshi", "inherit"])
	await frames(3)
	var dv := _dock_vis()
	check("传承三颗入口出来", bool(dv.get("_inh_btn", [false])[0]) and bool(dv.get("_draw_btn", [false])[0]) and bool(dv.get("_codex_btn", [false])[0]), str(dv))
	var fr: Node = player.fruit
	var blk := str(fr.call("lv_block"))
	check("本命化龙（神阶）锁着、写领域者", int(fr.call("btn_mode")) == 2 and blk.contains("领域者"), "mode %d「%s」" % [int(fr.call("btn_mode")), blk])
	await _air()
	var a = player.air
	a.press_guard()
	await frames(2)
	check("护体能用了", a.state == a.A.GUARD and Unl.used("guard"), "state %d" % int(a.state))
	a.release_guard()
	player.force_ground()
	await frames(3)


# ---------- 4 筑基一层 ----------

func _step_lv4() -> void:
	await _card(3, "lv4", ["farm", "tier1"])
	await frames(3)
	var kit: Node = player.kit
	check("玩家升到 11 级、拳还是 Lv1：技能二仍藏着", not bool(kit.call("btn_visible", 1)), "")
	_set_wlv("fist", 5)
	check("拳 Lv5：技能二露出来、三四还藏着", bool(kit.call("btn_visible", 1)) and not bool(kit.call("btn_visible", 2)), "")
	var dv := _dock_vis()
	check("坊市压暗带锁（预告）", bool(dv["dock0"][0]) and bool(dv["dock0"][1]), str(dv["dock0"]))
	var shop: Button = (hud.get("_dock") as Array)[0]
	hud.call("_dock_press", shop, func() -> void: say("（不该开）"))
	await wait(0.4)
	check("点锁着的坊市不开页", not bool(m.get("level_ui").call("is_open")), "")
	await _shot("hub_lv4")


# ---------- 5 结丹一层 ----------

func _step_lv7() -> void:
	await _card(4, "lv7", ["charge", "shop", "fajue", "clash"])
	await frames(3)
	var kit: Node = player.kit
	_set_wlv("fist", 15)
	check("拳 Lv15：四个技能都露", bool(kit.call("btn_visible", 2)) and bool(kit.call("btn_visible", 3)), "")
	var dv := _dock_vis()
	check("坊市 / 法诀入口打开", bool(dv["dock0"][0]) and not bool(dv["dock0"][1]) and bool(dv.get("_fj_btn", [false])[0]), str(dv))
	hud.call("_open_meta", "rank")
	await wait(1.2)
	var ab: Variant = m.get("level_ui").get("_abode")
	var up := ""
	if is_instance_valid(ab):
		var pg: Variant = null
		for c: Node in (ab as Node).find_children("*", "Control", true, false):
			if c.get("_up") is Label:
				pg = c
				break
		if pg != null:
			up = str((pg.get("_up") as Label).text)
	var nxt := Unl.lv_name(Unl.lv_of("arena"))
	check("境界页写下一个开放（%s · 擂台）" % nxt, up.contains(nxt) and up.contains("擂台"), "「%s」" % up)
	await _shot("rank_lv7")
	if is_instance_valid(ab):
		ab.call("_close")
	await wait(0.8)


# ---------- 6 元婴一层 ----------

func _step_lv10() -> void:
	await _card(5, "lv10", ["awaken", "tier3"])
	await _air()
	var a = player.air
	a.awaken = 100.0
	await frames(2)
	check("觉醒槽满了能觉醒", a.awaken >= 100.0 and a.can_awaken(), "awaken %.0f state %d" % [a.awaken, int(a.state)])
	player.force_ground()
