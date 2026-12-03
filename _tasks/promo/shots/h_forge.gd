extends "res://_tasks/promo/shots/h_common.gd"
## 传承养成 / 炼化：主城点「传承」→ 养成页（熟练度环 / 技能觉醒）→ 碎片合成觉醒 +1 → 炼化：八合一融合（卡片消融旋进光核）→ 全部分解（一波消融）。


func setup_profile() -> void:
	_h_load()
	Store.call("data")
	Store.call("grant", "hualong", 12, 2, true)
	Store.call("add_exp", "hualong", 1700.0)
	Store.call("grant", "jiuxiao_yinlei", 3, 1, false)
	Store.call("grant", "lihuo_hulu", 6, 4, false)
	Store.call("grant", "zhoutian_xingpan", 2, 0, false)
	Store.call("grant", "tayun_bu", 1, 0, false)
	var own: Dictionary = (Store.call("data") as Dictionary)["owned"]
	for id: String in ["baigu_liekongzhao", "xuanbing_pozhenqiang", "qiyao_jianzhen"]:
		Store.call("grant", id, 1, 4, false)
		(own[id] as Dictionary)["cnt"] = 3 if id != "qiyao_jianzhen" else 2
	Store.call("grant", "feipu_ningshuang", 1, 4, false)
	(own["feipu_ningshuang"] as Dictionary)["cnt"] = 3
	Store.call("clear_all_new")
	Store.call("add_mats", {"shougu": 640, "lingjing": 120, "guhun": 3})
	var cost: Array = Defs.get_script_constant_map()["SYNTH_COST"]
	Store.call("add_shards", 0, 37)
	Store.call("add_shards", 1, 19)
	Store.call("add_shards", 2, int(cost[2]))
	Store.call("add_shards", 3, 12)
	Store.call("add_shards", 4, int(cost[4]) * 2 + 7)


func run() -> void:
	await wait(2.5)
	clip("h_fg_grow")
	await wait(0.8)
	await open_from_hud("_inh_btn")
	if ui == null:
		return
	var pg: Control = ui.get("page")
	say("tab=%s id=%s" % [str(ui.call("tab_key")), str(pg.get("_id"))])
	if str(pg.get("_id")) != "hualong":
		pg.call("goto", "hualong")
	await wait(3.0)
	var aw0 := int(Store.call("aw", "hualong"))
	await click_ctl(pg.get("_btn") as Button)
	await wait(4.0)
	say("觉醒 %d → %d" % [aw0, int(Store.call("aw", "hualong"))])
	clip("h_fg_fuse")
	Store.call("seed_rng", 5)
	ui.call("open_page", "forge", "fuse")
	await wait(1.4)
	pg = ui.get("page")
	say("forge mode=%s" % str(pg.call("mode")))
	pg.call("pick_tier", 2)
	await wait(1.0)
	pg.call("auto_fill")
	await wait(2.0)
	say("fuse_count=%s" % str(pg.call("fuse_count")))
	pg.call("do_fuse")
	await wait(0.3)
	await wait_until(func() -> bool: return not bool(pg.call("busy")), 30.0)
	say("fuse done (clip帧 %d)" % (_mf - _clip_f0))
	await wait(1.8)
	clip("h_fg_decomp")
	pg.call("set_mode", "decomp")
	await wait(1.0)
	pg.call("select", "feipu_ningshuang")
	await wait(1.0)
	pg.call("_ask_decomp_all")
	await wait(0.7)
	say("modal=%s" % str(ui.call("modal_open")))
	ui.call("press_confirm")
	await wait(0.3)
	await wait_until(func() -> bool: return not bool(pg.call("busy")), 15.0)
	say("decomp done (clip帧 %d)" % (_mf - _clip_f0))
	await wait(1.6)
	clip_end()
