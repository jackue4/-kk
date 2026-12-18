extends "res://scripts/xiu_map_selftest.gd"
## 法诀 · 大世界掉落自检（2026-12-01）：`-- --fj-loot [--touch]`（main.gd 的探针表 load 这个脚本），打印 [xiu] 各项，测试存档。
##   0 存档：清掉测试档里的法诀 → 见面礼（飞剑 ×2 …）、心法一条没有、诀链按枚数修
##   1 进涩谷：脚边掉四件功法（修饰 / 心法 / 残谱 / 天阶修饰）→ 图标公告板 + 名字（截图）→ 走过去自己吸过来 → 顶部「获得」+ 左边功法卡（截图）
##   2 开一个「禁制宝库」（site_loot）：机缘必出功法，炸出来是图标
##   3 身死：身上的功法从身上炸出来掉在原地（截图），背包清空、存档里一枚没加；常驻世界不出图，原地附近再起
##   4 再进图捡两件 → 撤离（直接结算）→ 入库、结算页写「功法入库」（截图）
##   5 主城开「法诀」：托盘上的枚数、没有的放不上去（截图）
## 截图 _shots/preview/fj_loot_*.jpg。故意不写 class_name。

const FjStore := preload("res://scripts/fajue/fj_store.gd")
const FjWorld := preload("res://scripts/fajue/fj_world.gd")
const FjLoot := preload("res://scripts/fajue/fj_loot.gd")


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	arg = "city"
	say("法诀掉落自检：测试存档 %s" % Profile.test_mode())
	_step_store()
	if await enter(2):
		await _step_pick()
		await _step_cache()
		await _step_death()
	if await enter(2):
		await _step_extract()
	await _step_page()
	say("总计 失败 %d 项（通过 %d 项，用时 %.0f 秒）" % [fails, passes, float(Time.get_ticks_msec() - _t0) / 1000.0])
	await wait(0.5)
	get_tree().quit(0 if fails == 0 else 1)


func _fy(x: float, z: float, hint: float) -> float:
	return float(mgr.call("_floor", x, z, hint))


func put(p: Vector3) -> void:
	player.force_ground()
	player.global_position = Vector3(p.x, _fy(p.x, p.z, p.y + 1.0) + 0.05, p.z)
	player.velocity = Vector3.ZERO
	await wait(0.4)
	player.global_position = Vector3(p.x, _fy(p.x, p.z, p.y + 1.0) + 0.05, p.z)
	player.velocity = Vector3.ZERO
	await frames(2)


func _shot(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await m.call("_shot", "fj_loot_" + tag)


func _aim_at(target: Vector3, dist := 8.5) -> void:
	var d := target - player.global_position
	var yaw := atan2(-d.x, -d.z)
	player.face_now(yaw)
	cam.snap(yaw, CameraRig.PITCH_DEFAULT, dist)


func _fj_pickups(near: Vector3, r: float) -> Array:
	var out: Array = []
	for pk: Variant in mgr.get("_pickups"):
		if is_instance_valid(pk) and not bool(pk.is_chest()) and FjWorld.is_fj(pk.get("item")) and (pk as Node3D).global_position.distance_to(near) < r:
			out.append(pk)
	return out


# ---------- 0 存档 ----------

func _step_store() -> void:
	Profile.data()["fajue"] = {}      # 测试档：从头来（见面礼）
	var ok := FjStore.own_count("sword") == 2 and FjStore.own_count("ice") == 1 and FjStore.own_count("tri") == 1 \
			and FjStore.own_count("twin") == 0 and FjStore.xinfa_owned().is_empty() and not FjStore.has_hint("wanjian")
	check("新档见面礼", ok, "飞剑 %d 玄冰锥 %d 一化三 %d 双发 %d 心法 %d 条 万剑残谱 %s" % [FjStore.own_count("sword"), FjStore.own_count("ice"),
			FjStore.own_count("tri"), FjStore.own_count("twin"), FjStore.xinfa_owned().size(), str(FjStore.has_hint("wanjian"))])
	var f := FjStore.fit(["sword", "sword", "sword", "giant", "tri"])
	check("诀链按枚数修", f == ["sword", "sword", "", "", "tri"], str(f))
	FjStore.set_chain(["tri", "sword", "ice"], true)
	check("默认诀链排得出", FjStore.chain(0) == ["tri", "sword", "ice"], str(FjStore.chain(0)))


# ---------- 1 掉在脚边、吸过来、卡片 ----------

func _step_pick() -> void:
	keep = true
	await hush()
	FjStore.bag_reset()
	var p0 := player.global_position
	var at := p0 + Vector3(0.0, 0.0, -9.0)
	at.y = _fy(at.x, at.z, p0.y + 1.0)
	await put(p0)
	_aim_at(at, 7.0)
	var list: Array = [{"k": "item", "id": "seek"}, {"k": "item", "id": "twin"}, {"k": "xinfa", "id": "echo"}, {"k": "hint", "id": "wanjian"}]
	for i in list.size():
		var off := Vector3(-3.0 + 2.0 * float(i), 0.0, 0.0)
		mgr.call("_drop_item", at + off, FjWorld.item_of(list[i]), 0.6)
	await wait(0.35)
	await _shot("1_air")
	await wait(1.6)
	await _shot("1_ground")
	var drops := _fj_pickups(at, 7.0)
	var icon_ok := 0
	var named := 0
	for pk: Variant in drops:
		if bool(pk.call("is_inh")):
			icon_ok += 1
		for c: Node in (pk.get("_box") as Node).get_children():
			if c is Label3D and (c as Label3D).text != "":
				named += 1
	check("功法掉在地上 = 图标公告板 + 名字", drops.size() == 4 and icon_ok == 4 and named == 4, "%d 件，图标 %d，带名字 %d" % [drops.size(), icon_ok, named])
	var f0 := int(mgr.get("hud").get("n_feed"))
	# 走过去：一件件经过（4.2 米内自己吸过来）
	for i in list.size():
		await put(at + Vector3(-3.0 + 2.0 * float(i), 0.0, 1.2))
		_aim_at(at + Vector3(0.0, 0.0, -6.0), 8.5)
		await wait(0.25)
	await wait(0.55)
	await _shot("2_card")
	await wait(0.6)
	var cards: Node = (mgr.get("hud").get("_root") as Node).get_node_or_null("FjCards")
	check("走近吸过来 → 进功法背包、顶部获得、左边卡片", FjStore.bag_size() == 4 and int(mgr.get("hud").get("n_feed")) > f0 and cards != null,
			"背包 %d 件 %s，顶部 +%d，卡片 %s" % [FjStore.bag_size(), str(FjStore.bag()), int(mgr.get("hud").get("n_feed")) - f0,
			str(cards.call("count")) if cards != null else "没有"])
	check("背着的功法不算入库", FjStore.own_count("twin") == 0 and not FjStore.xinfa_owned().has("echo"), "双发 %d" % FjStore.own_count("twin"))
	# 心法 / 残谱已经背着一份：掉落表不再掉同一条
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var dup := 0
	for i in 400:
		for fj: Dictionary in FjLoot.roll("boss", 4, rng, func(id: String) -> bool: return FjStore.has_xinfa_or_bag(id),
				func(id: String) -> bool: return FjStore.has_hint_or_bag(id)):
			if (str(fj["k"]) == "xinfa" and str(fj["id"]) == "echo") or (str(fj["k"]) == "hint" and str(fj["id"]) == "wanjian"):
				dup += 1
	check("背着的心法 / 残谱不重复掉", dup == 0, "400 次首领掷出重复 %d 次" % dup)
	keep = false


# ---------- 2 机缘（禁制宝库） ----------

func _step_cache() -> void:
	keep = true
	var p := player.global_position + Vector3(6.0, 0.0, 6.0)
	p.y = _fy(p.x, p.z, player.global_position.y + 1.0)
	var n0 := _fj_pickups(p, 9.0).size()
	mgr.call("site_loot", [], p, "禁制宝库", "vault")
	await wait(0.2)
	var n1 := _fj_pickups(p, 9.0).size()
	check("禁制宝库（机缘）必出功法", n1 - n0 >= 1, "炸出功法 %d 件" % (n1 - n0))
	keep = false


# ---------- 3 身死：掉在原地 ----------

func _step_death() -> void:
	await hush()
	# 机缘炸出来的先收走（别和身死掉的混在一起数）
	for pk: Variant in _fj_pickups(player.global_position, 30.0):
		mgr.call("pick_up", pk, -1)
	await wait(0.8)
	var carried := FjStore.bag_size()
	var own_twin := FjStore.own_count("twin")
	var dp := player.global_position
	_aim_at(dp + Vector3(0.0, 0.0, -1.0), 9.5)
	keep = false
	await frames(2)
	player.melee.hp = 0.0
	var tw := 0.0
	while bool(mgr.get("running")) and tw < 5.0:
		await get_tree().process_frame
		tw += get_process_delta_time()
	await wait(1.1)
	await _shot("3_death")
	var dropped := _fj_pickups(dp, 8.0).size()
	check("身死：身上的功法掉在原地、一件不入库", carried >= 4 and FjStore.bag_size() == 0 and dropped == carried and FjStore.own_count("twin") == own_twin,
			"身上 %d 件 → 地上 %d 件，背包剩 %d，双发入库 %d" % [carried, dropped, FjStore.bag_size(), FjStore.own_count("twin")])
	await wait(1.0)
	await _shot("3_death_result")
	# 2026-12-10 常驻世界（涩谷）：陨落不出图，停 RESPAWN_T 秒在出生点满状态再起；自检这边再自己回主城，好接着测撤离
	var tr := 0.0
	while (bool(mgr.get("_dying")) or bool(player.get("dead"))) and tr < 10.0:
		await get_tree().process_frame
		tr += get_process_delta_time()
	check("身死后原地附近再起（不出图）", m.get("level") != null and not bool(mgr.get("_dying")) and not bool(player.get("dead")) and player.melee.hp > 1.0,
			"等了 %.1f 秒，气血 %.0f" % [tr, player.melee.hp])
	keep = true
	m.call("_return_to_hall")
	var back := await wait_hub()
	keep = false
	check("走传送阵回主城", back, "")


# ---------- 4 撤离入库 ----------

func _step_extract() -> void:
	keep = true
	await hush()
	check("进图功法背包是空的", FjStore.bag_size() == 0, str(FjStore.bag()))
	var p0 := player.global_position
	var list: Array = [{"k": "item", "id": "twin"}, {"k": "item", "id": "sword"}, {"k": "xinfa", "id": "echo"}]
	for i in list.size():
		mgr.call("_drop_item", p0 + Vector3(1.0 + float(i), 0.0, -2.0), FjWorld.item_of(list[i]), 0.3)
	await wait(1.4)
	var tw := 0.0
	while FjStore.bag_size() < list.size() and tw < 6.0:
		# 落点是随机弹开的：挨个走到还在地上的那几件跟前
		for pk: Variant in _fj_pickups(p0, 12.0):
			player.global_position = (pk as Node3D).global_position + Vector3(0.0, 0.05, 0.8)
			await wait(0.3)
			tw += 0.3
	check("捡起来", FjStore.bag_size() == list.size(), "%d 件 %.1f 秒" % [FjStore.bag_size(), tw])
	var sw0 := FjStore.own_count("sword")
	mgr.call("_finish", true)
	await wait(1.2)
	await _shot("4_result")
	check("撤离：功法入库", FjStore.own_count("twin") == 1 and FjStore.own_count("sword") == sw0 + 1 and FjStore.xinfa_owned().has("echo") and FjStore.bag_size() == 0,
			"双发 %d 飞剑 %d → %d 心法 %s" % [FjStore.own_count("twin"), sw0, FjStore.own_count("sword"), str(FjStore.xinfa_owned())])
	keep = false
	var back := await wait_hub()
	check("撤离后回主城", back, "")


# ---------- 5 主城的法诀页 ----------

func _step_page() -> void:
	await wait(0.6)
	var page: Control = (load("res://scripts/fajue/fj_page.gd") as GDScript).call("open", m) as Control
	await wait(1.0)
	var ch: Array = page.get("chain")
	var before := ch.duplicate()
	page.call("_put", 0, "giant")      # 一枚没有
	var blocked := (page.get("chain") as Array) == before and str(page.get("_note")) != ""
	var note1 := str(page.get("_note"))
	page.call("_put", 0, "twin")       # 有一枚
	var put_ok := str((page.get("chain") as Array)[0]) == "twin"
	page.call("_put", 1, "twin")       # 第二枚没有了
	var second := str((page.get("chain") as Array)[1]) != "twin"
	await wait(0.4)
	await _shot("5_page")
	check("法诀页：没有的放不上、有几枚放几枚", blocked and put_ok and second, "没有：%s / 放双发 %s / 第二枚被拦 %s（%s）" % [note1, str(put_ok), str(second), str(page.get("_note"))])
	page.call("close")
	await wait(0.5)
