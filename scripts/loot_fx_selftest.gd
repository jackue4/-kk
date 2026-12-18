extends "res://scripts/xiu_map_selftest.gd"
## 开箱爆出 / 拾取光圈 / 顶部获得提示的自检（2026-11-30）：`-- --loot-test [--touch]`（main.gd 的探针表 load 这个脚本），打印 [xiu] 各项。
## 正常开机到主城 → 进涩谷（测试存档）：
##   1 站在一只藏物陶罐边读条 → 东西一件件炸出来（截图爆开那一下 / 半空 / 落地），量都落稳了没有、落点离罐子多远
##   2 一件件点拾取 → 光圈先让开再飞进身体（截图半路）→ 顶部弹「获得」（截图）；近处起飞的光圈让开多远、飞到了几个、背包进了几件
##   3 摆一个本机的储物袋，走到跟前 → 自己炸开散一地
## 截图 _shots/preview/loot_*.jpg。故意不写 class_name。


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	arg = "city"
	say("开箱 / 拾取表现自检：测试存档 %s" % Profile.test_mode())
	if await enter(2):
		await _loot_steps()
	say("总计 失败 %d 项（通过 %d 项，用时 %.0f 秒）" % [fails, passes, float(Time.get_ticks_msec() - _t0) / 1000.0])
	await wait(0.5)
	get_tree().quit(0 if fails == 0 else 1)


func _fy(x: float, z: float, hint: float) -> float:
	return float(mgr.call("_floor", x, z, hint))


## 落脚用管理器的 _floor（老木兰草原没有 floor_at 时留下的写法，涩谷照样能用）
func put(p: Vector3) -> void:
	player.force_ground()
	player.global_position = Vector3(p.x, _fy(p.x, p.z, p.y + 1.0) + 0.05, p.z)
	player.velocity = Vector3.ZERO
	await wait(0.6)
	player.global_position = Vector3(p.x, _fy(p.x, p.z, p.y + 1.0) + 0.05, p.z)
	player.velocity = Vector3.ZERO
	await frames(2)


func _shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await m.call("_shot", "loot_" + tag)


func _aim_at(target: Vector3) -> void:
	var d := target - player.global_position
	var yaw := atan2(-d.x, -d.z)
	player.face_now(yaw)
	cam.snap(yaw, CameraRig.PITCH_DEFAULT, 8.5)


func _loot_steps() -> void:
	keep = true
	await hush()
	var search: Node = mgr.get("search")
	var best: Dictionary = {}
	var bd := INF
	var pp := player.global_position
	for s: Dictionary in search.get("sites"):
		if str(s["kind"]) == "jar" and not bool(s["done"]):
			var d := (s["pos"] as Vector3).distance_to(pp)
			if d < bd:
				bd = d
				best = s
	if best.is_empty():
		check("找陶罐", false)
		return
	var sp: Vector3 = best["pos"]
	var stand := sp + Vector3(0.0, 0.0, 2.6)
	await put(stand)
	_aim_at(sp)
	await wait(0.4)
	var n0: int = int(mgr.get("n_spilled"))
	var tw := 0.0
	while not bool(best["done"]) and tw < 12.0:
		await frames(1)
		tw += get_process_delta_time()
		player.global_position = Vector3(stand.x, float(_fy(stand.x, stand.z, stand.y + 1.0)) + 0.05, stand.z)
	var t_done := Time.get_ticks_msec()
	await wait(0.08)
	await _shot("1_burst")
	await wait(0.22)
	await _shot("1_air")
	await wait(0.33)
	await _shot("1_hop")
	var spilled: Array = []
	for pk: Variant in mgr.get("_pickups"):
		if is_instance_valid(pk) and not bool(pk.is_chest()) and (pk as Node3D).global_position.distance_to(sp) < 10.0:
			spilled.append(pk)
	var landed_t := -1.0
	# 落地连不连贯：第一件的模型从主弧末尾到落稳后 0.4 秒，逐帧挪了多少（以前落地那一下会「瞬移」0.5 米）
	var watch: Node3D = null
	for pkw: Variant in spilled:
		if is_instance_valid(pkw) and bool(pkw.get("_air")) and str((pkw.get("item") as Dictionary).get("kind", "")).begins_with("inh_") == false:
			watch = pkw
			break
	var jump := 0.0
	var jinfo := ""
	var last_bp := Vector3.INF
	var prev_late := false
	var after := 0.0
	if watch != null:
		while is_instance_valid(watch) and after < 0.4 and Time.get_ticks_msec() - t_done < 4000:
			await frames(1)
			if not is_instance_valid(watch):
				break
			var bx: Node3D = watch.get("_box")
			var bp := bx.global_position
			var late := not bool(watch.get("_air")) or float(watch.get("_fly")) / float(watch.get("_fly_dur")) >= 0.65
			if late and prev_late and last_bp.is_finite():
				# 超出「小跳最快也就每秒 9 米」的那部分（隐藏窗口的帧长忽长忽短，按速度上限扣掉，剩下的才是跳变）
				var jj := bp.distance_to(last_bp) - 9.0 * get_process_delta_time()
				if jj > jump:
					jump = jj
					jinfo = "u %.2f air %s dt %.3f d %s node %s" % [float(watch.get("_fly")) / float(watch.get("_fly_dur")), str(watch.get("_air")), get_process_delta_time(), str((bp - last_bp).snapped(Vector3.ONE * 0.01)), str(watch.global_position.snapped(Vector3.ONE * 0.01))]
			last_bp = bp
			prev_late = late
			if not bool(watch.get("_air")):
				after += get_process_delta_time()
	check("落地连贯（不瞬移）", watch == null or jump < 0.05, "小跳到落稳后 0.4 秒，逐帧位移超出速度上限最多 %.3f 米 %s" % [jump, jinfo])
	while Time.get_ticks_msec() - t_done < 4000:
		var air := 0
		for pk2: Variant in spilled:
			if is_instance_valid(pk2) and bool(pk2.get("_air")):
				air += 1
		if air == 0:
			landed_t = float(Time.get_ticks_msec() - t_done) * 0.001
			break
		await frames(1)
	await wait(0.4)
	await _shot("1_landed")
	var dists: Array = []
	var bad_y := 0
	for pk3: Variant in spilled:
		if is_instance_valid(pk3):
			var q := (pk3 as Node3D).global_position
			dists.append(snappedf(Vector2(q.x - sp.x, q.z - sp.z).length(), 0.1))
			if absf(q.y - float(_fy(q.x, q.z, q.y + 1.0))) > 0.3:
				bad_y += 1
	check("搜完东西炸出来散在地上（不进背包、没有储物袋）", int(mgr.get("n_spilled")) - n0 == spilled.size() and spilled.size() >= 1 and landed_t > 0.0 and bad_y == 0,
			"%d 件，%.2f 秒全落稳，离罐子 %s 米，没贴地 %d 件" % [spilled.size(), landed_t, str(dists), bad_y])

	# ---- 2 一件件拾取 ----
	var orb: Node = mgr.get("_orb_fx")
	var bag0 := (mgr.get("bag") as Array).size()
	var a0: int = int(orb.get("n_arrived"))
	var f0: int = int(mgr.get("hud").get("n_feed"))
	var k := 0
	var picks := 0
	for pk4: Variant in spilled:
		if not is_instance_valid(pk4) or str((pk4.get("item") as Dictionary).get("kind", "")).begins_with("inh_"):
			continue      # 传承材料 / 碎片走到跟前自己吸过来，下面一起等
		if k == 0:
			# 第一件：人站到它跟前 1.3 米再拾（看「离得很近先让开一步」）
			var q4 := (pk4 as Node3D).global_position
			await put(q4 + Vector3(0.0, 0.0, 1.3))
			_aim_at(q4 + Vector3(0.0, 0.0, -2.0))
			await wait(0.3)
		mgr.call("pick_up", pk4, -1)
		picks += 1
		k += 1
		if k == 1:
			await wait(0.16)
			await _shot("2_orb_side")
			await wait(0.16)
			await _shot("2_orb_in")
		else:
			await wait(0.14)
	await wait(0.9)
	await _shot("2_feed")
	var arrived: int = int(orb.get("n_arrived")) - a0
	var fed: int = int(mgr.get("hud").get("n_feed")) - f0
	check("拾取化光圈飞进身体、顶部弹获得", arrived >= picks and picks >= 1 and fed >= 1 and float(orb.get("max_side")) >= 1.2
			and (mgr.get("bag") as Array).size() > bag0,
			"拾 %d 件，光圈到了 %d 个，顶部弹 %d 条，近处让开 %.2f 米，背包 %d → %d" % [picks, arrived, fed, float(orb.get("max_side")),
			bag0, (mgr.get("bag") as Array).size()])

	# ---- 3 本机的储物袋：走到跟前自己炸开 ----
	var cp := stand + Vector3(5.0, 0.0, 0.0)
	cp.y = float(_fy(cp.x, cp.z, cp.y + 1.0))
	var its: Array = [Items.herb(0), Items.herb(0), Items.mat(0), Items.herb(0), Items.tool("reveal")]
	var n1: int = int(mgr.get("n_spilled"))
	mgr.call("_drop_chest", cp, its, "测试的储物袋")      # 2026-11-30 起本机的箱子掉出来当场就炸开
	await wait(0.8)
	_aim_at(cp)
	await put(cp + Vector3(0.0, 0.0, 2.2))
	_aim_at(cp)
	await wait(0.25)
	await _shot("3_chest_burst")
	await wait(1.6)
	await _shot("3_chest_landed")
	var still := false
	for pk5: Variant in mgr.get("_pickups"):
		if is_instance_valid(pk5) and bool(pk5.is_chest()) and str(pk5.get("title")) == "测试的储物袋":
			still = true
	check("本机储物袋掉出来就炸开", not still and int(mgr.get("n_spilled")) - n1 == its.size(), "爆出 %d 件，袋子还在 %s" % [int(mgr.get("n_spilled")) - n1, str(still)])
	# 拾完剩下的，看顶部合并（同名的 ×N）
	for pk6: Variant in (mgr.get("_pickups") as Array).duplicate():
		if is_instance_valid(pk6) and not bool(pk6.is_chest()) and (pk6 as Node3D).global_position.distance_to(cp) < 9.0:
			mgr.call("pick_up", pk6, -1)
			await wait(0.1)
	await wait(0.75)
	await _shot("3_feed_merge")

	# ---- 4 怪死了掉的单件（_drop_item）：同样弹出来、弧线落地；传承材料落稳后自己吸过来化光圈 ----
	var dp := player.global_position + Vector3(-1.4, 0.0, -1.0)
	var a1: int = int(orb.get("n_arrived"))
	var it_g: Dictionary = Items.herb(0)
	mgr.call("_drop_item", dp, it_g, 0.5)
	mgr.call("_drop_item", dp, (load("res://scripts/inherit/inherit_defs.gd") as GDScript).call("mat_item", "shougu", 2), 0.45)
	var drops: Array = (mgr.get("_pickups") as Array).slice(-2)
	var flying := 0
	for d0: Variant in drops:
		if is_instance_valid(d0) and bool(d0.get("_air")):
			flying += 1
	await wait(0.25)
	await _shot("4_mob_drop")
	await wait(2.6)
	var herb_ok := false
	for d1: Variant in mgr.get("_pickups"):
		if is_instance_valid(d1) and d1.get("item") == it_g and not bool(d1.get("_air")):
			var q1 := (d1 as Node3D).global_position
			herb_ok = absf(q1.y - _fy(q1.x, q1.z, q1.y + 1.0)) < 0.3 and Vector2(q1.x - dp.x, q1.z - dp.z).length() > 0.5
	check("单件掉落也弹出来落地、传承材料自己吸过来", flying == 2 and herb_ok and int(orb.get("n_arrived")) - a1 >= 1,
			"刚掉时在飞 %d / 2，灵草落稳在旁边 %s，吸过来的光圈 %d" % [flying, str(herb_ok), int(orb.get("n_arrived")) - a1])

	# ---- 5 品阶光柱（2026-12-14 重做，scripts/loot_beam.gd）：稀有 / 史诗 / 传说各掉一件 + 一只箱子，落稳后光柱都立起来；拍一张（远近 / 两档渲染器的样子看 _tasks/loot_beam/lab.tscn）----
	var bp := player.global_position + Vector3(0.0, 0.0, -7.0)
	for bt in 3:
		mgr.call("_drop_item", bp + Vector3(float(bt - 1) * 3.2, 0.0, 0.0), Items.gear(bt + 2, bt), 0.5)
	var bcp := bp + Vector3(6.4, 0.0, -1.0)
	bcp.y = float(_fy(bcp.x, bcp.z, bcp.y + 1.0))
	mgr.call("_drop_chest", bcp, [Items.gear(4, 0)], "精英的遗物", "", false)
	_aim_at(bp)
	await wait(2.6)
	await _shot("5_beam_near")
	var beams := 0
	for pk7: Variant in mgr.get("_pickups"):
		if not is_instance_valid(pk7) or bool(pk7.get("_air")):
			continue
		for c7: Node in (pk7 as Node).get_children():
			var mi7 := c7 as MeshInstance3D
			if mi7 != null and mi7.visible and mi7.material_override is ShaderMaterial \
					and (mi7.material_override as ShaderMaterial).shader.resource_path.ends_with("loot_beam.gdshader") \
					and absf(mi7.scale.x - 1.0) < 0.05:
				beams += 1
	check("法宝阶以上 / 箱子落稳后立起光柱", beams >= 4, "立着的光柱 %d 根（应 ≥ 4）" % beams)
	keep = false
