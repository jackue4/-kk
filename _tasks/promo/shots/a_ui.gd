extends "res://_tasks/promo/promo_base.gd"
## 主城线 4：主城右上入口的真实界面——英雄选择（3D 展台、切三位英雄）、备战（穿装备战力滚动）、坊市、境界

var Items: GDScript

func setup_profile() -> void:
	Items = load("res://scripts/raid_items.gd")
	var d: Dictionary = Profile.call("data")
	d["realm"] = 3
	d["lv"] = 11
	d["xp"] = 4200.0
	d["lingshi"] = 88888
	d["hero"] = "yujian"
	var st: Array = d["stash"]
	st.append(Items.call("gear", 3, 0))
	st.append(Items.call("gear", 3, 1))
	st.append(Items.call("gear", 2, 2))
	st.append(Items.call("gear", 2, 0))
	st.append(Items.call("gear", 1, 3))
	st.append(Items.call("gear", 0, 0))
	for _i in 6:
		st.append(Items.call("rpill", 3, 0))
	for _i in 3:
		st.append(Items.call("rpill", 3, 1))
	for _i in 2:
		st.append(Items.call("heal_pill"))
	st.append(Items.call("key", 4))
	for _i in 2:
		st.append(Items.call("frag", 4))
	for _i in 5:
		st.append(Items.call("herb", 0))
	for _i in 3:
		st.append(Items.call("herb", 2))
	st.append(Items.call("herb", 3))
	for _i in 4:
		st.append(Items.call("mat", 2))
	st.append(Items.call("tool", "rune"))
	st.append(Items.call("tool", "reveal"))
	(d["gear"] as Array).append(Items.call("gear", 1, 0))
	(d["carry"] as Array).append(Items.call("heal_pill"))
	var stats: Dictionary = d["stats"]
	stats["raids"] = 37
	stats["out"] = 29
	stats["dead"] = 8
	stats["best"] = 126800
	stats["kills"] = 1462
	stats["pk_kills"] = 23
	stats["arena_wins"] = 17


func hero_ui() -> Control:
	var host: Node = m.get("level_ui")
	for c in host.get_children():
		var scr: Variant = c.get_script()
		if scr is Script and (scr as Script).resource_path.ends_with("hero_select_ui.gd") and not c.is_queued_for_deletion():
			return c as Control
	return null


func abode() -> Control:
	var ui: Node = m.get("level_ui")
	var ab: Variant = ui.get("_abode")
	return ab as Control if is_instance_valid(ab) else null


func stash_i(nm: String) -> int:
	var s: Array = Profile.call("stash")
	for i in s.size():
		if str((s[i] as Dictionary).get("name", "")) == nm:
			return i
	return -1


func run() -> void:
	Items = load("res://scripts/raid_items.gd")
	set_realm(3)
	await wait(2.0)
	var hud: Node = m.get("hud")
	# 主城里先看一眼右上角那排入口（真实 HUD）
	cam.call("snap", 0.0, -0.12, 8.0)
	# ================= 英雄选择 =================
	clip("a_ui_hero")
	await wait(1.0)
	hud.call("_open_heroes")
	await frames(3)
	var ui := hero_ui()
	say("hero ui=%s" % str(ui))
	if ui != null:
		ui.set("wheel", false)
		await wait_until(func() -> bool: return bool(ui.get("_bg_ready")), 6.0)
		await wait(2.2)
		ui.call("_pick_skill", 1, true)
		await wait(1.6)
		ui.call("go", 1)
		await wait(1.9)
		say("now=%s" % str(ui.call("current_id")))
		ui.call("_pick_skill", 3, true)
		await wait(1.7)
		ui.call("go", 1)
		await wait(1.9)
		say("now=%s" % str(ui.call("current_id")))
		ui.call("_pick_skill", 5, true)
		await wait(1.7)
		var okp: bool = ui.call("pick")
		say("pick=%s" % str(okp))
		await wait(1.8)
		clip_end()
		ui.call("close")
		await wait(1.2)
	clip_end()
	# ================= 备战 =================
	clip("a_ui_prep")
	await wait(0.4)
	hud.call("_open_meta", "prep")
	await frames(3)
	var ab := abode()
	say("abode=%s tab=%s" % [str(ab), str(ab.call("tab_key")) if ab != null else "?"])
	if ab == null:
		return
	await wait_until(func() -> bool: return bool(ab.get("_bg_ready")), 6.0)
	await wait(2.2)
	var page: Control = ab.get("page")
	page.call("goto", "stash")
	await wait(1.0)
	var g0 := stash_i(str((Items.call("gear", 3, 0) as Dictionary)["name"]))
	page.call("select", "stash", g0)
	await wait(1.3)
	say("actions=%s power=%s" % [str(page.call("action_texts")), str(page.call("power_shown"))])
	page.call("press_action", "佩戴")
	await wait(1.8)
	var g1 := stash_i(str((Items.call("gear", 3, 1) as Dictionary)["name"]))
	if g1 >= 0:
		page.call("select", "stash", g1)
		await wait(1.0)
		page.call("press_action", "佩戴")
		await wait(1.8)
	say("power=%s" % str(page.call("power_shown")))
	await wait(0.8)
	# ================= 坊市 =================
	clip("a_ui_shop")
	ab.call("_set_tab", "shop")
	await wait(2.4)
	page = ab.get("page")
	say("shop cat=%s" % str(page.call("cat_key")))
	page.call("goto", "gear")
	await wait(1.4)
	page.call("select", 1)
	await wait(1.2)
	say("shop actions=%s" % str(page.call("action_texts")))
	var acts: Array = page.call("action_texts")
	if not acts.is_empty():
		page.call("press_action", str(acts[0]).substr(0, 1))
	await wait(1.6)
	page.call("goto", "pill")
	await wait(1.6)
	# ================= 境界 / 段位 =================
	clip("a_ui_rank")
	ab.call("_set_tab", "rank")
	await wait(5.0)
	clip_end()
	ab.call("_close")
	await wait(1.0)
