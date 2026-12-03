extends "res://_tasks/promo/shots/d_common.gd"
## 搜 → 拾 → 背包 → 撤离结算（真实界面）：木兰草原里破开禁制宝库（--site=jar|herb|grave|vault|urn）爆出一地、逐件拾取（光圈 + 顶部绶带）、开背包、古传送阵读条撤离、结算清单

func run() -> void:
	await boot_raid("mulan", 2, "canghong")
	god = true
	var Items: GDScript = load("res://scripts/raid_items.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var search: Node = rd.get("search")
	var pp := player.global_position
	# 最近的没搜过的陶罐
	var best: Dictionary = {}
	var bd := INF
	var kinds := {}
	var want_kind := "vault"
	for a: String in args:
		if a.begins_with("--site="):
			want_kind = a.get_slice("=", 1)
	for s: Dictionary in search.get("sites"):
		kinds[str(s["kind"])] = int(kinds.get(str(s["kind"]), 0)) + 1
		if str(s["kind"]) == want_kind and not bool(s["done"]):
			var d := (s["pos"] as Vector3).distance_to(pp)
			if d < bd and d > 30.0:
				bd = d
				best = s
	say("sites %s nearest site %.0fm at %s" % [str(kinds), bd, str(best.get("pos", Vector3.ZERO))])
	var sp: Vector3 = best["pos"]
	var start := sp + Vector3(0.0, 0.0, 9.0)
	await tp(on_ground(start.x, start.z), 0.0, 3.0)
	clear_mobs()
	(cam as Node).call("snap", 0.0, -0.2, 7.5)
	await wait(0.5)
	# ---- 1 搜点：走过去、读条、炸出一地 ----
	clip("d_loop_search")
	await walk_to(sp + Vector3(0, 0, 2.4), 0.5, 5.0)
	for _i in 60:
		if bool(best["done"]):
			break
		clear_mobs()      # 宝库破禁会招来守卫：清掉，别打断读条
		await wait(0.25)
	await wait(2.2)
	# ---- 2 拾取：一件件走过去拾（卡片 / 光圈 / 顶部绶带）----
	clip("d_loop_pick")
	var n := 0
	for pk: Variant in (rd.get("_pickups") as Array).duplicate():
		if not is_instance_valid(pk) or (pk as Node3D).global_position.distance_to(sp) > 12.0:
			continue
		await walk_to((pk as Node3D).global_position, 1.5, 3.0)
		await wait(0.25)
		if is_instance_valid(pk):
			rd.call("pick_up", pk, -1)
			n += 1
		await wait(0.3)
	say("picked %d bag=%d" % [n, (rd.get("bag") as Array).size()])
	await wait(1.6)
	clip_end()
	# 背包里再添几件像样的（法宝 / 丹药 / 灵草 / 材料），结算清单好看
	for it: Dictionary in [Items.call("rand_gear", 2, rng), Items.call("rand_gear", 3, rng), Items.call("rpill", 2, 1), Items.call("rpill", 2, 0),
			Items.call("herb", 1), Items.call("herb", 1), Items.call("mat", 1), Items.call("rand_gear", 1, rng), Items.call("rpill", 2, 2)]:
		rd.call("_take", it, true)
	# ---- 3 背包 ----
	var rh: Node = rd.get("hud")
	rh.call("toggle_bag")
	await wait(0.4)
	clip("d_loop_bag")
	await wait(3.0)
	clip_end()
	rh.call("toggle_bag")
	await wait(0.3)
	# ---- 4 撤离：古传送阵读条 → 结算 ----
	var gate: Dictionary = {}
	var gd := INF
	for e: Dictionary in rd.get("_extracts"):
		if bool(e["active"]) and str(e.get("kind", "")) == "gate":
			var d2 := (e["pos"] as Vector3).distance_to(player.global_position)
			if d2 < gd:
				gd = d2
				gate = e
	var gp: Vector3 = gate["pos"]
	say("gate %s at %s (%.0fm)" % [str(gate["name"]), str(gp), gd])
	var g_start := gp + Vector3(0.0, 0.0, 13.0)
	await tp(on_ground(g_start.x, g_start.z), 0.0, 3.0)
	clear_mobs()
	# 4a 电影镜头：传送阵全景，主角走进去
	ui_hide()
	cam_move({"pos": gp + Vector3(10.0, 7.0, 16.0), "look": gp + Vector3(0, 3.0, 0), "fov": 50.0},
			{"pos": gp + Vector3(6.0, 2.2, 11.0), "look": gp + Vector3(0, 2.0, 0), "fov": 44.0}, 4.0)
	await frames(4)
	clip("d_loop_gate")
	walk_to(gp, 0.8, 6.0)
	await wait(3.6)
	# 4b 带界面：读条到结算
	clip("d_loop_extract")
	ui_show()
	orbit_g(gp, 8.0, 6.5, 2.4, 1.8, 0.5, 1.5, 7.0, 50.0, 46.0, 1.2)
	await wait_until(func() -> bool: return not bool(rd.get("running")), 12.0)
	say("extracted=%s" % str(not bool(rd.get("running"))))
	clip("d_loop_result")
	await wait(4.0)
	clip_end()
