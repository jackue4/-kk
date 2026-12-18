extends "res://scripts/xiu_map_selftest.gd"
## 撤离成功结算页的自检（2026-12-04，raid_result_fx.gd）：`-- --result-test [--touch]`（main.gd 的探针表 load 这个脚本），打印 [xiu] 各项，
## 截图 _shots/preview/rst_*.jpg。正常开机到主城 → 进涩谷（测试存档，结丹）→ 把修为调到差一点升级 → 杀几只（真流程记修为）→
## 背包塞几件（有重复的）、记几份传承材料 → 撤离（直接结算 _finish(true)）：
##   1 背景拍到了、下面的界面层藏了
##   2 逐段截图：标题 / 数字在滚 / 跨级 / 格子一个个出来 / 放完
##   3 放完：数字 = 本局修为、条 = 存档、跨了级（升级弹出过）、格子数 = 合并后的种数、重复的写了 ×N
##   4 自己关掉、回到主城、藏掉的界面层都还原了
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const INH_ID := "hualong"


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	arg = "city"
	say("结算页自检：测试存档 %s" % Profile.test_mode())
	if await enter(2):
		await _steps()
	say("总计 失败 %d 项（通过 %d 项，用时 %.0f 秒）" % [fails, passes, float(Time.get_ticks_msec() - _t0) / 1000.0])
	await wait(0.5)
	get_tree().quit(0 if fails == 0 else 1)


func _shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await m.call("_shot", "rst_" + tag)


func _steps() -> void:
	keep = true
	await hush()
	var yaw := float(cam.get("yaw"))
	player.face_now(yaw)
	cam.snap(yaw, CameraRig.PITCH_DEFAULT, 8.5)
	await wait(0.6)
	var r := int(player.realm_idx)
	# 修为调到本境界第一级、差一只首领就升级（结算页要演一次跨级）
	var lv_a := r * 3 + 1
	var est := float(mgr.call("kill_exp", Prog.REALM_MOB_LV[r], 14.0, int(mgr.get("here_ri"))))
	Profile.set_cult(lv_a, maxf(Prog.xp_need(lv_a) - est * 0.6, 0.0))
	mgr.call("_sync_cult")
	await wait(0.3)
	var fwd := -player.global_basis.z
	for i in 5:
		var at := player.global_position + fwd * 3.0 + Vector3(0.0, 0.6, 0.0)
		mgr.call("add_insight", Prog.REALM_MOB_LV[r], 14.0 if i == 0 else 1.0, at, 2 if i == 0 else 0, int(mgr.get("here_ri")))
		await frames(4)
	var t := 0.0
	while t < 4.0 and int((mgr.get("_ins_fx") as Node).call("pending")) > 0:
		await frames(1)
		t += get_process_delta_time()
	var ins := float(mgr.get("insight"))
	# 背包：四件，其中两件同名同阶（应合成一格 ×2）
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var loot: Array = Data.roll_loot(int(mgr.get("here_ri")), 26, rng, 0.9, 0.9)
	var bag: Array = mgr.get("bag")
	bag.clear()
	for it: Dictionary in loot:
		bag.append(it)
	bag.append((loot[0] as Dictionary).duplicate(true))
	# 传承材料 / 碎片：记账（不占背包）
	mgr.call("_inh_book", {"kind": InhDefs.KIND_MAT, "id": "shougu", "n": 3}, true)
	mgr.call("_inh_book", {"kind": InhDefs.KIND_SHARD, "tier": 2, "n": 2}, true)
	var want_cards := 0
	var keys := {}
	for it: Dictionary in bag:
		var key := "%s|%d|%s" % [str(it.get("name", "")), int(it.get("tier", 0)), str(it.get("kind", ""))]
		if not keys.has(key):
			keys[key] = true
			want_cards += 1
	want_cards += 2
	# 传承熟练：化龙 Lv5，本局攒了够升到 Lv6 的熟练（Lv6 解锁第三招）→ 结算页多一行
	InhStore.grant(INH_ID, 5, 0, true)
	var ilv0 := InhStore.lv(INH_ID)
	var ix0 := InhStore.xp(INH_ID)
	var igain := float(InhDefs.xp_need(ilv0)) * 1.25 - ix0
	player.fruit.set("run_exp", {INH_ID: igain})
	var hud: Node = mgr.get("hud")
	var lv_end := int(mgr.get("lv"))
	say("  本局修为 %s（Lv.%d → Lv.%d），背包 %d 件（%d 种）+ 兽骨 ×3 + 玄阶碎片 ×2" % [Prog.short_num(ins), lv_a, lv_end, bag.size(), keys.size()])
	# ---------- 撤离 ----------
	mgr.call("_finish", true)
	var fx: Node = null
	t = 0.0
	# 2026-12-14 结算页前多了约 5.3 秒撤离演出（extract_cine.gd）：按演出时钟截几张（闪 / 消融中 / 消完 / 白点），查人藏了、界面藏了
	var cine: Node = null
	for c: Node in mgr.get_children():
		if c.has_signal("done") and c.has_method("give_back_layers"):
			cine = c
	check("撤离演出开始了", cine != null)
	var cshots := [[0.5, "x0_glitch"], [1.2, "x1_glitch"], [2.35, "x2_far"], [2.8, "x3_mid"], [3.25, "x4_near"], [3.9, "x5_void"], [4.9, "x6_dot"]]
	var ci := 0
	var gone_ok := false
	while t < 8.0 and fx == null:
		await frames(1)
		t += get_process_delta_time()
		if cine != null and is_instance_valid(cine) and ci < cshots.size() and float(cine.get("t")) >= float(cshots[ci][0]):
			if ci == 1:
				var pl := get_tree().get_first_node_in_group("player_plate") as CanvasItem
				gone_ok = not player.visible and not (hud as CanvasLayer).visible and (pl == null or not pl.is_visible_in_tree())
			say("  演出 %s：t=%.2f" % [str(cshots[ci][1]), float(cine.get("t"))])
			await _shot(str(cshots[ci][1]))
			ci += 1
		fx = hud.get("_rfx") as Node if is_instance_valid(hud.get("_rfx")) else null
	check("演出中人和界面都藏了", gone_ok)
	check("演出截图都拍到", ci == cshots.size(), "%d / %d" % [ci, cshots.size()])
	if not check("结算页出来了", fx != null):
		return
	while float(fx.get("t")) < 0.0 and t < 10.0:
		await frames(1)
		t += get_process_delta_time()
	var hidden: Array = fx.get("_hidden")
	var plate := get_tree().get_first_node_in_group("player_plate") as CanvasItem
	check("背景拍到了、下面的界面藏了", (bool(fx.get("bg_ok")) or DisplayServer.get_name() == "headless") and hidden.size() >= 1 and (plate == null or not plate.is_visible_in_tree()),
			"背景 %s，藏了 %d 层" % [str(fx.get("bg_ok")), hidden.size()])
	var shots := [[0.35, "a_bg"], [0.62, "b_title"], [1.05, "c_roll"], [-1.0, "d_lvup"], [-4.0, "d2_inh"], [-2.0, "e_cards"], [-3.0, "f_done"]]
	var si := 0
	var lv_seen := false
	var roll_mid := -1.0
	while si < shots.size():
		await frames(1)
		if not is_instance_valid(fx):
			break
		var ft := float(fx.get("t"))
		if roll_mid < 0.0 and ft > 1.0 and float(fx.get("shown_ins")) > 0.0 and float(fx.get("shown_ins")) < ins:
			roll_mid = float(fx.get("shown_ins"))
		var at: float = shots[si][0]
		var go := false
		if at > 0.0:
			go = ft >= at
		elif at == -1.0:
			go = int(fx.get("lvups_shown")) > 0 or ft > 4.0
			lv_seen = int(fx.get("lvups_shown")) > 0
		elif at == -4.0:
			go = int(fx.get("inh_lvups")) > 0 or ft > 6.0
		elif at == -2.0:
			go = int(fx.get("cards_shown")) >= maxi(want_cards / 2, 1)
		else:
			go = bool(fx.get("finished"))
		if go:
			await _shot(str(shots[si][1]))
			si += 1
	if not is_instance_valid(fx):
		check("结算页放完才关", false)
		return
	check("数字滚过（中途有不到总数的值）、滚到总数", roll_mid > 0.0 and absf(float(fx.get("shown_ins")) - ins) < 0.5,
			"中途 %s，最后 %s（本局 %s）" % [Prog.short_num(roll_mid), Prog.short_num(float(fx.get("shown_ins"))), Prog.short_num(ins)])
	check("修为条跨了级、停在存档上", lv_seen and int(fx.get("bar_lv")) == lv_end,
			"跨级 %d 次，条 Lv.%d（存档 Lv.%d），条进度 %.3f" % [int(fx.get("lvups_shown")), int(fx.get("bar_lv")), lv_end, float(fx.get("bar_k"))])
	check("传承熟练一行：滚到本局所得、跨级、弹了解锁", absf(float(fx.get("inh_shown")) - igain) < 0.5 and int(fx.get("inh_lvups")) >= 1 and bool(fx.get("unl_shown"))
			and int(fx.get("inh_bar_lv")) == InhStore.lv(INH_ID),
			"「%s」+%s（应 +%s），Lv.%d → Lv.%d（存档 Lv.%d），解锁 %s" % [str(fx.get("inh_name")), Prog.short_num(float(fx.get("inh_shown"))), Prog.short_num(igain),
			ilv0, int(fx.get("inh_bar_lv")), InhStore.lv(INH_ID), str(fx.get("inh_unl"))])
	var cards: Array = fx.get("_cards")
	var dup := 0
	for d: Dictionary in cards:
		if int((d["node"] as Node).get("n")) > 1:
			dup += 1
	check("收获格子：同名叠起来", cards.size() == want_cards and int(fx.get("cards_shown")) == want_cards and dup >= 3,
			"%d 格（应 %d），出来了 %d 格，带 ×N 的 %d 格" % [cards.size(), want_cards, int(fx.get("cards_shown")), dup])
	await wait(0.6)
	await _shot("g_hint")
	var rows := {}
	for d: Dictionary in cards:
		rows[roundi(float((d["node"] as Node2D).position.y))] = true
	check("「点击继续」不压收获格子", float(fx.call("layout_overlap")) <= 0.0,
			"%d 排，格子 %.0f 像素，重叠 %.0f 像素" % [rows.size(), float((cards[0]["node"] as Node).get("s")) if not cards.is_empty() else 0.0, float(fx.call("layout_overlap"))])
	# ---------- 自己关、回主城 ----------
	var t_done := float(fx.get("t"))
	var back := await wait_hub(20.0)
	check("放完自己关掉、回到主城", back, "放完在第 %.1f 秒" % t_done)
	await wait(0.6)
	plate = get_tree().get_first_node_in_group("player_plate") as CanvasItem
	var bad := 0
	for cl: Variant in hidden:
		if is_instance_valid(cl) and not (cl as CanvasLayer).visible:
			bad += 1
	check("藏掉的界面层都还原了", bad == 0 and (plate == null or plate.is_visible_in_tree()), "还藏着 %d 层" % bad)
	check("回主城后人现身、能动", player.visible and player.process_mode != Node.PROCESS_MODE_DISABLED)
	keep = false
