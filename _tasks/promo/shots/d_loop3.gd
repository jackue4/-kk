extends "res://_tasks/promo/shots/d_common.gd"
## 搜 → 拾 → 撤（第三版：机位换到西南侧避开宝库东边那棵树、不用遮挡回避——宝库 / 阵柱自己就是实心盒子；带界面）：破开禁制宝库爆出一地 → 逐件拾取（光圈 + 顶部绶带）→ 走进古传送阵 → 读条 → 结算清单
## 用法：rec.py d_loop3 [-- --site=vault|urn|grave]

func run() -> void:
	await boot_raid("mulan", 2, "canghong")
	god = true
	var Items: GDScript = load("res://scripts/raid_items.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var want_kind := "vault"
	for a: String in args:
		if a.begins_with("--site="):
			want_kind = a.get_slice("=", 1)
	var search: Node = rd.get("search")
	# 候选搜点：要的那一类里，按离出生点由近到远，逐个传过去看周围有没有方块摆的东西挡着，挑最空旷的
	var cands: Array = []
	for s: Dictionary in search.get("sites"):
		if str(s["kind"]) == want_kind and not bool(s["done"]):
			cands.append(s)
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["pos"] as Vector3).length() < (b["pos"] as Vector3).length())
	var best: Dictionary = {}
	var best_s := 1.0e9
	for i in mini(cands.size(), 5):
		var sp0: Vector3 = cands[i]["pos"]
		await tp(on_ground(sp0.x, sp0.z + 9.0), 0.0, 2.4)
		clear_mobs()
		var so := solids_near(sp0.x, sp0.z, 14.0)
		say("site %d %s solids=%.1f" % [i, str(sp0), so])
		if so < best_s:
			best_s = so
			best = cands[i]
		if so < 3.5:
			break
	var sp: Vector3 = best["pos"]
	say("use site %s solids=%.1f" % [str(sp), best_s])
	await tp(on_ground(sp.x - 9.0, sp.z + 3.0), -PI * 0.5, 2.6)
	clear_mobs()
	# ---- 1 搜点：从西边走过去破禁（读条），机位在西南侧低低地绕 ----
	var yaw0 := -1.25
	cam_orbit(sp, 8.0, 6.5, 2.0, 2.3, yaw0, yaw0 + 0.75, 14.0, 44.0, 42.0, 1.0, "lin")
	await frames(4)
	walk_to(sp + Vector3(-2.5, 0, 0.5), 0.5, 5.0, 9.0)
	var t0 := _mf
	var clipped := false
	for _i in 80:
		if bool(best["done"]):
			break
		clear_mobs()
		if not clipped and _mf - t0 > int(5.6 * FPS):
			clipped = true
			clip("d_loop_search")
		await wait(0.2)
	if not clipped:
		clip("d_loop_search")
	say("search done=%s after %.1fs" % [str(bool(best["done"])), float(_mf - t0) / FPS])
	await wait(2.6)
	# ---- 2 拾取：机位留在外圈慢慢转，主角一件件走过去拾 ----
	clip("d_loop_pick")
	cam_orbit(sp, 7.5, 7.0, 2.6, 3.0, yaw0 + 0.75, yaw0 + 1.5, 12.0, 46.0, 44.0, 0.8, "lin", 0.4)
	var n := 0
	for pk: Variant in (rd.get("_pickups") as Array).duplicate():
		if not is_instance_valid(pk) or (pk as Node3D).global_position.distance_to(sp) > 12.0:
			continue
		await walk_to((pk as Node3D).global_position, 1.5, 3.0, 9.0)
		await wait(0.2)
		if is_instance_valid(pk):
			rd.call("pick_up", pk, -1)
			n += 1
		await wait(0.3)
	say("picked %d bag=%d" % [n, (rd.get("bag") as Array).size()])
	await wait(1.8)
	clip_end()
	for it: Dictionary in [Items.call("rand_gear", 2, rng), Items.call("rand_gear", 3, rng), Items.call("rpill", 2, 1), Items.call("rpill", 2, 0),
			Items.call("herb", 1), Items.call("mat", 1), Items.call("rand_gear", 1, rng), Items.call("rpill", 2, 2)]:
		rd.call("_take", it, true)
	# ---- 3 撤离：古传送阵 ----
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
	await tp(on_ground(gp.x + 3.0, gp.z + 15.0), 0.0, 3.0)
	clear_mobs()
	# 3a 全景：主角走向传送阵（界面藏起）
	ui_hide()
	var stg := {}
	cam_fn(func(t: float) -> Dictionary:
		var u := ease_io(t / 4.2)
		var pc := player.global_position + Vector3(0, 1.0, 0)
		return guard({"pos": gp + Vector3(lerpf(9.0, 6.5, u), lerpf(4.5, 2.0, u), lerpf(19.0, 14.0, u)), "look": pc.lerp(gp + Vector3(0, 3.0, 0), 0.6), "fov": lerpf(44.0, 40.0, u)}, stg))
	await frames(4)
	clip("d_loop_gate")
	await wait(0.6)
	walk_to(gp, 0.8, 8.0, 9.0)
	await wait(3.4)
	# 3b 读条（带界面）：机位在阵外，光柱和主角都在画面里
	clip("d_loop_extract")
	ui_show()
	cam_orbit(gp, 13.0, 11.5, 3.2, 2.6, 0.45, 1.0, 8.0, 32.0, 30.0, 1.6, "lin", 0.3)
	await wait_until(func() -> bool: return not bool(rd.get("running")), 12.0)
	say("extracted=%s" % str(not bool(rd.get("running"))))
	clip("d_loop_result")
	await wait(4.0)
	clip_end()
