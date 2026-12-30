extends "res://scripts/xiu_map_selftest.gd"
## 杀怪修为飘字 + 左上角修为条的自检（2026-12-04）：`-- --xp-pop-test [--touch]`（main.gd 的探针表 load 这个脚本），打印 [xiu] 各项，
## 截图 _shots/preview/xpp_*.jpg。正常开机到主城 → 进涩谷（测试存档，结丹）→ 清掉怪，在主角身边直接记杀怪（mgr.add_insight，真流程：光点 → 飘字 → 飞进身体）：
##   1 普通怪一只：飘字逐段截图（弹出 / 悬停 / 吸入 / 到了），飘字档 0；飞进去之前修为条不涨、飞进去以后追平
##   2 精英 / 大块 / 首领各一只：档 1 / 2 / 3，四档同屏截一张
##   3 一口气杀 6 只：并成一两条（不刷一排），全部飞进去以后信息牌、修为条都和真数对上
##   4 差一点升级时杀首领：条先涨满、亮「升级！」、从头涨（lvups_shown +1），头像角上的等级跟着变
##   5 帧耗时：飘字在飞 / 没在飞交替量
## 故意不写 class_name。


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	arg = "city"
	say("修为飘字 / 修为条自检：测试存档 %s" % Profile.test_mode())
	if await enter(2):
		await _steps()
	say("总计 失败 %d 项（通过 %d 项，用时 %.0f 秒）" % [fails, passes, float(Time.get_ticks_msec() - _t0) / 1000.0])
	await wait(0.5)
	get_tree().quit(0 if fails == 0 else 1)


func _shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await m.call("_shot", "xpp_" + tag)


func _fx() -> Node:
	return mgr.get("_ins_fx")


func _pop() -> Node:
	var f := _fx()
	return f.get("_pop") if f != null else null


func _plate() -> Control:
	return get_tree().get_first_node_in_group("player_plate") as Control


## 在主角前面 dist 米处「杀」一只：kind 0 普通 / 1 精英 / 2 首领；k 经验系数
func _kill_at(dist: float, side: float, kind: int, k: float) -> float:
	var r := int(player.realm_idx)
	var fwd := -player.global_basis.z
	var rt := player.global_basis.x
	var at := player.global_position + fwd * dist + rt * side + Vector3(0.0, 0.6, 0.0)
	return float(mgr.call("add_insight", Prog.REALM_MOB_LV[r], k, at, kind, int(mgr.get("here_ri"))))


func _all_in(limit := 4.0) -> float:
	var t := 0.0
	while t < limit and int(_fx().call("pending")) > 0:
		await frames(1)
		t += get_process_delta_time()
	await frames(3)
	return t


func _steps() -> void:
	keep = true
	await hush()
	var yaw := float(cam.get("yaw"))
	player.face_now(yaw)
	cam.snap(yaw, CameraRig.PITCH_DEFAULT, 8.5)
	await wait(0.8)
	var pop := _pop()
	var plate := _plate()
	if not check("飘字层在", pop != null and plate != null):
		return
	# ---------- 1 普通怪一只：逐段截图 ----------
	await _all_in()
	var k0 := float(plate.get("_d_k")) * float(plate.get("_d_need"))      # 条上显示的修为（绝对数：一只普通怪在结丹只占一级的万分之几）
	var lv0 := int(plate.get("_d_lv"))
	var got := _kill_at(3.0, 1.2, 0, 1.0)
	var t := 0.0
	var shots := [[0.42, "a_orb"], [0.66, "b_pop"], [1.1, "c_hold"]]
	var si := 0
	var k_before := -1.0
	var first_t := -1.0
	var tier_seen := -1
	var absorb_done := {}
	while t < 2.2:
		await frames(1)
		t += get_process_delta_time()
		if first_t < 0.0 and int(pop.get("spawned")) > 0:
			first_t = t
			var live: Array = pop.get("_live")
			if not live.is_empty():
				tier_seen = int((live[0] as Dictionary)["tier"])
		if k_before < 0.0 and t > 0.9:
			k_before = float(plate.get("_d_k")) * float(plate.get("_d_need"))
		# 吸入这一段按飘字自己的时钟拍：蓄 / 半路 / 快到 / 到了
		var lv_: Array = pop.get("_live")
		if not lv_.is_empty():
			var pt := float((lv_[0] as Dictionary)["t"])
			for ab: Array in [[0.92, "d1_absorb"], [1.05, "d2_absorb"], [1.17, "d3_absorb"]]:
				if pt >= float(ab[0]) and not bool(absorb_done.get(ab[1], false)):
					absorb_done[ab[1]] = true
					await _shot(str(ab[1]))
		elif first_t > 0.0 and not bool(absorb_done.get("e", false)):
			absorb_done["e"] = true
			await _shot("e_arrive")
		if si < shots.size() and t >= float(shots[si][0]):
			await _shot(str(shots[si][1]))
			si += 1
	await _all_in()
	var k1 := float(plate.get("_d_k")) * float(plate.get("_d_need"))
	check("普通怪：飘字出来、档 0", int(pop.get("spawned")) == 1 and tier_seen == 0, "修为 +%s，%.2f 秒出飘字，档 %d" % [Prog.short_num(got), first_t, tier_seen])
	check("飞进去之前修为条不涨、飞进去以后涨", absf(k_before - k0) < 0.5 and absf(k1 - k0 - got) < maxf(got * 0.02, 1.0) and int(plate.get("_d_lv")) == lv0,
			"条上修为 %.1f → 悬停时 %.1f → 飞进去后 %.1f（应 +%.1f，Lv.%d）" % [k0, k_before, k1, got, int(plate.get("_d_lv"))])
	check("飞进去了 1 条", int(pop.get("absorbed")) == 1, "absorbed %d" % int(pop.get("absorbed")))
	# ---------- 2 四档同屏 ----------
	var n0 := [int((pop.get("tier_n") as Array)[0]), int((pop.get("tier_n") as Array)[1]), int((pop.get("tier_n") as Array)[2]), int((pop.get("tier_n") as Array)[3])]
	# 隔 0.8 秒一只（过了并字的窗口，各出一条），各在悬停时截一张
	# 颜色档按「这个境界在自己常去的区域打一只普通怪」的几倍定；这里是木兰草原（低一区、还被天道压制），按实际一只的数折算经验系数
	var rr := int(player.realm_idx)
	var unit := float(mgr.call("kill_exp", Prog.REALM_MOB_LV[rr], 1.0, int(mgr.get("here_ri"))))
	var base := Prog.insight(Prog.REALM_MOB_LV[rr], 1.0, Prog.REALM_REGION[rr])
	var kk := base / maxf(unit, 0.001)
	var tl := [[0, 3.0 * kk, "f_tier1"], [0, 7.0 * kk, "g_tier2"], [2, 14.0 * kk, "h_tier3"]]
	for e: Array in tl:
		var g := _kill_at(3.0, 0.0, int(e[0]), float(e[1]))
		say("  一只 kind %d k %.2f：修为 +%s（一只普通怪 %s）→ 档 %d" % [int(e[0]), float(e[1]), Prog.short_num(g), Prog.short_num(base),
				int(pop.call("tier_for", g, rr, int(e[0]) > 0))])
		await wait(0.95)
		await _shot(str(e[2]))
	await wait(0.2)
	await _all_in()
	var dn := []
	for i in 4:
		dn.append(int((pop.get("tier_n") as Array)[i]) - int(n0[i]))
	check("四档颜色都出过", (int(dn[0]) >= 1 or tier_seen == 0) and int(dn[1]) >= 1 and int(dn[2]) >= 1 and int(dn[3]) >= 1, "第一步档 %d，这一步各档新出 %s" % [tier_seen, str(dn)])
	# ---------- 3 一口气 6 只：并起来 ----------
	var s0 := int(pop.get("spawned"))
	var m0 := int(pop.get("merged"))
	for i in 6:
		_kill_at(2.5 + 0.3 * float(i), -2.0 + 0.8 * float(i), 0, 1.0)
		await frames(3)
	await wait(0.7)
	await _shot("k_burst6")
	await _all_in()
	var ds := int(pop.get("spawned")) - s0
	var dm := int(pop.get("merged")) - m0
	check("连杀 6 只并成一两条", ds <= 3 and ds + dm >= 1, "新飘字 %d 条，并进去 %d 次" % [ds, dm])
	var shown := float(mgr.get("insight_shown"))
	var ins := float(mgr.get("insight"))
	var cu := Profile.cult(int(player.realm_idx))
	var need := Prog.xp_need(int(cu[0]))
	check("全部飞进去以后：信息牌 = 真数、修为条 = 存档", absf(shown - ins) < 0.01 and absf(float(plate.get("_d_k")) - clampf(float(cu[1]) / need, 0.0, 1.0)) < 0.003,
			"信息牌 %.1f / %.1f　条 %.4f 存档 %.4f" % [shown, ins, float(plate.get("_d_k")), float(cu[1]) / need])
	# ---------- 4 差一点升级时杀首领 ----------
	var r := int(player.realm_idx)
	var lv_a := int(cu[0])      # 就从现在这一级升，段位里有几级以后还会改
	var est := float(mgr.call("kill_exp", Prog.REALM_MOB_LV[r], 14.0, int(mgr.get("here_ri"))))
	Profile.set_cult(lv_a, maxf(Prog.xp_need(lv_a) - est * 0.5, 0.0))      # 首领一只就能跨级
	mgr.call("_sync_cult")
	await wait(0.6)
	var up0 := int(plate.get("lvups_shown"))
	_kill_at(3.0, 0.0, 2, 14.0)
	t = 0.0
	var lv_shot := false
	var plate_lv_mid := -1
	while t < 3.0:
		await frames(1)
		t += get_process_delta_time()
		if not lv_shot and int(plate.get("lvups_shown")) > up0:
			lv_shot = true
			plate_lv_mid = int(plate.get("_lv"))
			await _shot("i_levelup")
	await _all_in()
	await _shot("j_after")
	var cu2 := Profile.cult(r)
	check("跨级：条涨满、亮升级、从头涨，头像等级跟着变", int(plate.get("lvups_shown")) > up0 and int(plate.get("_d_lv")) == int(cu2[0]) and plate_lv_mid == lv_a + 1,
			"翻级 %d 次，条 Lv.%d（存档 Lv.%d）、头像 Lv.%d" % [int(plate.get("lvups_shown")) - up0, int(plate.get("_d_lv")), int(cu2[0]), plate_lv_mid])
	# ---------- 5 帧耗时 ----------
	var on_ms: Array = []
	var off_ms: Array = []
	for rnd in 3:
		for i in 4:
			_kill_at(2.5, -1.0 + 0.6 * float(i), i % 3, [1.0, 3.0, 14.0][i % 3])
			await frames(4)
		var t1 := 0.0
		while t1 < 1.2:
			var a := Time.get_ticks_usec()
			await frames(1)
			on_ms.append(float(Time.get_ticks_usec() - a) / 1000.0)
			t1 += get_process_delta_time()
		await _all_in()
		t1 = 0.0
		while t1 < 1.2:
			var a := Time.get_ticks_usec()
			await frames(1)
			off_ms.append(float(Time.get_ticks_usec() - a) / 1000.0)
			t1 += get_process_delta_time()
	on_ms.sort()
	off_ms.sort()
	say("帧间隔：飘字在飞 中位 %.2f ms / 最长 %.2f　没有 中位 %.2f ms / 最长 %.2f" % [on_ms[on_ms.size() / 2], on_ms[-1], off_ms[off_ms.size() / 2], off_ms[-1]])
	check("飘字收干净", int(pop.call("live_count")) == 0 and int(pop.get("spawned")) == int(pop.get("absorbed")),
			"spawned %d absorbed %d" % [int(pop.get("spawned")), int(pop.get("absorbed"))])
