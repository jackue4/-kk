extends Node
## 涩谷搜打撤自检（2026-12-10，CR-01）：`res://scripts/city/city_test.tscn -- --max-lv --city-raid-test [--touch]`。
## 查：管理器挂上了、几何是 CityGeo、点表数量和落点（都在空地、玩法范围内）、小地图走固定底图；
##   挨个刷怪点走过去：七种怪都刷得出来、都是带骨骼的模型（不是方块造型），拍 cr_mob_*.jpg；打死一只有心得 / 掉落；
##   五种搜点都是城市外形（名字 / 道具模型都对上、没有退回方块），拍 cr_site_<种类>.jpg；
##   搜一个点出东西、搜完「东西」收走「地方」留着；走到亮着的传送阵撤离成功（running = false）。打印 [cr-test] 后退出。故意不写 class_name。

const ExMobs := preload("res://scripts/ex/ex_mobs.gd")
const CityGeo := preload("res://scripts/city_raid/city_geo.gd")
const Prog := preload("res://scripts/progression.gd")
const CeZones := preload("res://scripts/city_ext/ce_zones.gd")
const CS := preload("res://scripts/combat_stats.gd")

var cr: Node = null
var fails: Array = []
var m: Node = null
var level: Node3D = null
var mgr: Node = null
var player: Node3D = null
var cam: Node = null


func _ready() -> void:
	_run.call_deferred()


func _wait(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _check(ok: bool, what: String) -> void:
	print("[cr-test] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _put(p: Vector3, look: Vector3) -> void:
	player.global_position = Vector3(p.x, float(level.call("floor_at", p.x, p.z, p.y + 1.0)) + 0.05, p.z)
	player.set("velocity", Vector3.ZERO)
	var d := look - p
	cam.set("yaw", atan2(-d.x, -d.z))


func _run() -> void:
	level = cr.get("level")
	m = level.get_parent()
	mgr = cr.get("raid")
	player = level.get("player")
	cam = level.get("cam")
	var t := 0.0
	while m != null and bool(m.get("_switching")) and t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(1.0)
	var geo: RefCounted = mgr.get("geo")
	_check(level.get("raid") == mgr and bool(mgr.get("running")), "涩谷挂上了搜打撤管理器（level.raid，running）")
	_check(str(geo.get_script().resource_path).ends_with("city_geo.gd"), "几何转接是 city_geo.gd")
	var edge: float = CityGeo.EDGE
	var camps: Array = geo.call("camp_points")
	var sites: Array = geo.call("search_points")
	var gates: Array = geo.call("gates")
	var bad := 0
	var zn := int(geo.call("city_zones"))      # 只查城里的（城外大世界 2026-12-16 另有 --city-wild-test）：3 圈；CE-01 外圈分区开着（--city-districts）时末尾多三圈
	var per: Array[int] = []
	var site_per: Array[int] = []
	var in_city := func(e: Dictionary) -> bool: return int(geo.call("tier_of", e["pos"])) < zn
	camps = camps.filter(in_city)
	sites = sites.filter(in_city)
	if geo.get("wild") != null:
		edge = 958.0      # 接了海岸：城边一圈也放点
	per.resize(zn)
	site_per.resize(zn)
	for c: Dictionary in camps + sites:
		var p: Vector3 = c["pos"]
		if bool(c.get("roof", false)):
			continue      # 楼顶点另查
		if absf(p.x) > edge + 1.0 or absf(p.z) > edge + 1.0 or float(level.call("floor_at", p.x, p.z)) - float(level.call("ground", p.x, p.z)) > 0.6:
			bad += 1
	for c4: Dictionary in camps:
		if not bool(c4.get("roof", false)):
			per[int(geo.call("tier_of", c4["pos"]))] += 1
	for s4: Dictionary in sites:
		site_per[int(geo.call("tier_of", s4["pos"]))] += 1
	_check(bad == 0 and gates.size() == (8 if geo.get("wild") == null else 14), "点表：刷怪点 %d（外 / 中 / 内城街面 %s）、搜点 %d（%s）、传送阵 %d，落点不在空地 / 范围外 %d 个" % [
			camps.size(), str(per), sites.size(), str(site_per), gates.size(), bad])
	_check(int(per[0]) >= 150 and int(per[1]) >= 60 and int(per[2]) >= 20, "全城都有刷怪点（外城 %d ≥ 150、中城 %d ≥ 60、内城 %d ≥ 20）" % [int(per[0]), int(per[1]), int(per[2])])
	var sp0: Vector3 = level.call("spawn_point")
	var sd := Vector2(sp0.x, sp0.z).length()
	_check(sd > 650.0 and player.global_position.distance_to(sp0) < 3.0, "出生在外城（离路口 %.0f 米，主角就在出生点）" % sd)
	var mt: Dictionary = level.call("map_tex", player.global_position)
	_check(mt.has("tex") and mt["tex"] is Texture2D and float(mt.get("span", 0.0)) >= 1900.0, "小地图固定底图（整城 %s 米）" % str(mt.get("span", "?")))
	await m.call("_shot", "cr_spawn")
	# ---------- 挨个刷怪点：每圈先看两处（等级对不对），再找没见过的怪 ----------
	var want := ["city_crystal", "city_rune", "city_apostle", "city_gunner", "city_bat", "city_phantom", "city_raptor"]
	var seen := {}
	var by_name := {}
	for w0: String in want:
		by_name[str((ExMobs.MOBS[w0] as Dictionary)["name"])] = w0
	var visit: Array = []
	var tier_n: Array[int] = []
	tier_n.resize(zn)
	for c5: Dictionary in camps:
		var tt := int(geo.call("tier_of", c5["pos"]))
		if not bool(c5.get("roof", false)) and int(tier_n[tt]) < (2 if zn == 3 else 4) and (zn == 3 or CeZones.pocket_at(c5["pos"].x, c5["pos"].z, 24.0).is_empty()):
			tier_n[tt] += 1
			visit.append(c5)
	for c6: Dictionary in camps:
		if not visit.has(c6) and not bool(c6.get("roof", false)):
			visit.append(c6)
	var lv_seen: Array[Dictionary] = []
	for zi in zn:
		lv_seen.append({})
	var tag_bad := 0
	var shot_n := 0
	var killed := false
	var n_vis := 0
	for c2: Dictionary in visit:
		var kinds: Array = c2["kinds"]
		var fresh := n_vis < (6 if zn == 3 else 12)      # 开着分区时多走几处：头一两处常常还没刷出来
		for kd: String in kinds:
			fresh = fresh or not seen.has(kd)
		if not fresh:
			continue
		if n_vis >= (18 if zn == 3 else 24):
			break
		n_vis += 1
		var cp: Vector3 = c2["pos"]
		var tier := int(geo.call("tier_of", cp))
		var dir := Vector3(cp.x, 0.0, cp.z).normalized()
		if dir.length() < 0.5:
			dir = Vector3.BACK
		_put(cp + dir * 16.0, cp)
		await _wait(2.5)
		var here: Array = []
		for mb: Variant in mgr.get("_mobs"):
			if is_instance_valid(mb) and (mb as Node3D).global_position.distance_to(cp) < 24.0 and bool(mb.is_alive()):
				here.append(mb)
		var names: Array = []
		var blocks := 0
		for mb2: Node3D in here:
			var d: Dictionary = mb2.get("def")
			var id := str(by_name.get(str(d.get("name", "")), ""))
			if id != "":
				seen[id] = true
			var lv := int(mb2.get("lv"))
			names.append("%s Lv%d" % [str(mb2.get("display_name")), lv])
			if (mb2.get("_model") as Dictionary).is_empty():
				blocks += 1
			if zn > 3 and not CeZones.pocket_at(mb2.global_position.x, mb2.global_position.z, 12.0).is_empty():
				continue      # CE-01 异象口袋：里面故意高 6 级，不按圈查
			(lv_seen[tier] as Dictionary)[lv] = true
			if Prog.mob_tag(int(mb2.get("region")), lv) != int(geo.get("zones")[tier]["rank"]):
				tag_bad += 1
		print("[cr-test] 刷怪点 %s（%s，离路口 %.0f 米）%s：%s" % [str(c2["id"]), str(geo.get("zones")[tier]["name"]), Vector2(cp.x, cp.z).length(), str(kinds), "、".join(names)])
		if blocks > 0:
			_check(false, "刷怪点 %s 有 %d 只是方块造型（模型没载上）" % [str(c2["id"]), blocks])
		if shot_n < 4 and not here.is_empty():
			await m.call("_shot", "cr_mob_%d" % shot_n)
			shot_n += 1
		if not killed and not here.is_empty():
			var k0 := int(mgr.get("kills"))
			var mb3: Node3D = here[0]
			var tk := 0.0
			while is_instance_valid(mb3) and bool(mb3.is_alive()) and tk < 6.0:
				mb3.call("net_damage", float(mb3.get("hp")) + 1.0, Vector3.FORWARD, true, "", 2.0)
				await _wait(0.1)
				tk += 0.1
			await _wait(1.5)
			killed = true
			_check(int(mgr.get("kills")) > k0, "打死一只记进击杀（%d → %d）" % [k0, int(mgr.get("kills"))])
	var miss: Array = []
	for w2: String in want:
		if not seen.has(w2):
			miss.append(w2)
	_check(miss.is_empty(), "七种怪都刷出来了（缺 %s）" % str(miss))
	var lv_ok := true
	var rng_ok := [[1, 10], [11, 20], [21, 30]]      # 2026-12-10 LV-90：觉醒者 / 掌控者 / 共鸣者
	for ti in 3:
		for lvk: int in (lv_seen[ti] as Dictionary).keys():
			if lvk < int(rng_ok[ti][0]) or lvk > int(rng_ok[ti][1]):
				lv_ok = false
		if (lv_seen[ti] as Dictionary).is_empty():
			lv_ok = false
	_check(lv_ok and tag_bad == 0, "三圈等级：外城 %s / 中城 %s / 内城 %s（应为觉醒者 1~10 / 掌控者 11~20 / 共鸣者 21~30），段位档不符 %d 只" % [
			str((lv_seen[0] as Dictionary).keys()), str((lv_seen[1] as Dictionary).keys()), str((lv_seen[2] as Dictionary).keys()), tag_bad])
	# ---------- Boss 挡位：血量固定按共鸣者档、伤害按主角段位 ----------
	var bk: Node = (load("res://scripts/city_boss/cb_boss.gd") as GDScript).new()
	bk.call("setup_hp", 0)
	var h0 := float(bk.get("max_hp"))
	bk.call("setup_hp", 7)
	var h7 := float(bk.get("max_hp"))
	bk.free()
	var want_hp := 30000.0 * 0.6 * CS.boss_k(2)
	_check(absf(h0 - want_hp) < 1.0 and absf(h7 - want_hp) < 1.0, "Boss 血量按共鸣者档固定：觉醒者 %.0f / 超越者 %.0f（应 %.0f）" % [h0, h7, want_hp])
	var dk: Array = (load("res://scripts/city_boss/cb_director.gd") as GDScript).get_script_constant_map()["DMG_BY_REALM"]
	_check(float(dk[0]) > float(dk[2]) and float(dk[2]) > float(dk[4]), "Boss 伤害倍率按境界递减 %s" % str(dk))
	# ---------- 楼顶刷怪点（12-10 用户：房顶上也要有怪） ----------
	var roofs: Array = []
	for c3: Dictionary in camps:
		if bool(c3.get("roof", false)):
			roofs.append(c3)
	_check(roofs.size() >= 5, "楼顶刷怪点 %d 处" % roofs.size())
	var roof_ok := 0
	var roof_shot := false
	for rc: Dictionary in roofs.slice(0, 3):
		var rp: Vector3 = rc["pos"]
		_put(rp + Vector3(0.0, 0.0, 7.0), rp)
		await _wait(2.5)
		var on_roof := 0
		var tot := 0
		for mb5: Variant in mgr.get("_mobs"):
			if is_instance_valid(mb5) and Vector2((mb5 as Node3D).global_position.x - rp.x, (mb5 as Node3D).global_position.z - rp.z).length() < 12.0:
				tot += 1
				if absf((mb5 as Node3D).global_position.y - rp.y) < 1.5:
					on_roof += 1
		print("[cr-test] 楼顶 %s %s 高 %.1f 米：%d 只，站在楼顶 %d 只" % [str(rc["id"]), str(rc["kinds"]), rp.y, tot, on_roof])
		if tot > 0 and on_roof == tot:
			roof_ok += 1
		if not roof_shot and tot > 0:
			_put(rp + Vector3(0.0, 0.0, 11.0), rp)
			await _wait(0.5)
			await m.call("_shot", "cr_roof")
			roof_shot = true
	_check(roof_ok >= 2, "楼顶的怪刷在楼顶上（%d / 3 处全站在楼顶）" % roof_ok)
	# ---------- Boss 遗藏（直接调 boss_loot，在路口中心爆） ----------
	mgr.set("_credits", -1.0e9)
	for mb6: Variant in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb6):
			(mgr.get("_mobs") as Array).erase(mb6)
			(mb6 as Node).queue_free()
	var bpos := Vector3(0.0, float(level.call("floor_at", 0.0, 0.0)), 0.0)
	_put(bpos + Vector3(0.0, 0.0, 24.0), bpos)
	await _wait(0.6)
	var pk0 := (mgr.get("_pickups") as Array).size()
	var nloot := int(cr.call("boss_loot", bpos))
	await _wait(2.2)
	var gear_hi := 0
	var near_n := 0
	for pk: Variant in mgr.get("_pickups"):
		if is_instance_valid(pk) and (pk as Node3D).global_position.distance_to(bpos) < 22.0:
			near_n += 1
			var it: Dictionary = pk.get("item")
			if str(it.get("kind", "")) == "gear" and int(it.get("tier", 0)) >= 2:
				gear_hi += 1
	await m.call("_shot", "cr_bossloot")
	_check(nloot >= 20 and gear_hi >= 9 and near_n >= nloot - 2, "Boss 遗藏：爆 %d 件（地上 %d 件、法宝以上 %d 件；之前地上 %d 件）" % [nloot, near_n, gear_hi, pk0])
	# ---------- 搜点 ----------
	var search: Node = mgr.get("search")
	mgr.set("_credits", -1.0e9)
	for mb4: Variant in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb4):
			(mgr.get("_mobs") as Array).erase(mb4)
			(mb4 as Node).queue_free()
	var nv := int(search.call("count_kind", "vault"))
	var vin := 0
	for sv: Dictionary in search.get("sites"):
		var pv: Vector3 = sv["pos"]
		if str(sv["kind"]) == "vault" and int(geo.call("tier_of", pv)) >= zn:
			nv -= 1      # 城外宝地的
		elif str(sv["kind"]) == "vault" and (Vector2(pv.x, pv.z).length() < CityGeo.R_IN or int(geo.call("tier_of", pv)) >= 3):
			vin += 1
	_check(nv >= 2 and vin == nv, "珠宝金库 %d 座，都在内城（开了外圈分区时也可以在分区里）（%d）" % [nv, vin])
	# 五种搜点的城市外形（2026-12-10）：名字换了、道具都是 cprop 模型、没有退回方块
	for kind: String in ["jar", "herb", "grave", "vault", "urn"]:
		var site: Dictionary = {}
		var bd := 1.0e9
		for s0: Dictionary in search.get("sites"):
			var q0: Vector3 = s0["pos"]
			if str(s0["kind"]) == kind and not bool(s0["done"]) and Vector2(q0.x, q0.z).distance_to(Vector2(player.global_position.x, player.global_position.z)) < bd:
				bd = Vector2(q0.x, q0.z).distance_to(Vector2(player.global_position.x, player.global_position.z))
				site = s0
		if site.is_empty():
			_check(false, "找不到搜点 " + kind)
			continue
		var q: Vector3 = site["pos"]
		# 站在搜点斜后方、不进读条半径，镜头顺着一个方向看：搜点在主角身边，不被身子挡住
		var vk := 1.45 if kind == "vault" else 1.0
		var vdir := Vector3(-0.6, 0.0, -0.8)
		var side := Vector3(0.8, 0.0, -0.6)
		var pp := q - vdir * 3.2 * vk + side * 2.6 * vk
		_put(pp, pp + vdir)
		await _wait(0.6)
		var nd: Variant = site["node"]
		if not is_instance_valid(nd):
			_check(false, "搜点 %s 没建出来" % kind)
			continue
		var want_name: String = str(mgr.get("geo").call("site_look", kind)["name"])
		var lab := ""
		var props := 0
		var boxes := 0
		var pkeys: PackedStringArray = []
		for c: Node in (nd as Node3D).get_children():
			if c is Label3D:
				lab = (c as Label3D).text
			elif c.get_child_count() > 0 and not (c is MeshInstance3D):
				props += 1
				for cc: Node in c.get_children():
					if cc is MeshInstance3D and (cc as MeshInstance3D).mesh is BoxMesh:
						boxes += 1
					elif cc is Node3D:
						pkeys.append(str(cc.name))
		_check(lab == want_name and props >= 2 and boxes == 0, "搜点 %s → 「%s」，%d 件道具、%d 件退回方块 %s" % [kind, lab, props, boxes, ",".join(pkeys)])
		await m.call("_shot", "cr_site_" + kind)
	var best: Dictionary = {}
	for s: Dictionary in search.get("sites"):
		if str(s["kind"]) == "jar" and not bool(s["done"]):
			best = s
			break
	if best.is_empty():
		_check(false, "找不到街角杂物堆")
	else:
		var sp: Vector3 = best["pos"]
		_put(sp + Vector3(0.8, 0.0, 0.0), sp + Vector3(0, 0, -6))
		await _wait(0.4)
		await m.call("_shot", "cr_site")
		var tw := 0.0
		while not bool(best["done"]) and tw < 12.0:
			await _wait(0.2)
			tw += 0.2
			player.global_position = Vector3(sp.x + 0.8, float(level.call("floor_at", sp.x + 0.8, sp.z, sp.y + 1.0)) + 0.05, sp.z)
		await _wait(1.8)
		var n := 0
		for pk: Variant in mgr.get("_pickups"):
			if is_instance_valid(pk) and (pk as Node3D).global_position.distance_to(sp) < 9.0:
				n += 1
		_check(bool(best["done"]) and n > 0, "搜点（街角杂物堆）读条 %.1f 秒，散出 %d 件" % [tw, n])
		var hid := 0
		var stay := 0
		if is_instance_valid(best["node"]):
			for c2: Node in (best["node"] as Node3D).get_children():
				if c2.has_meta("loot"):
					hid += 0 if (c2 as Node3D).visible else 1
				elif c2.get_child_count() > 0 and not (c2 is MeshInstance3D) and (c2 as Node3D).visible:
					stay += 1
		_check(hid >= 1 and stay >= 1, "搜完：木箱收走 %d 只、垃圾桶留着 %d 个" % [hid, stay])
		var pd := sp - Vector3(-0.6, 0.0, -0.8) * 3.2 + Vector3(0.8, 0.0, -0.6) * 2.6
		_put(pd, pd + Vector3(-0.6, 0.0, -0.8))
		await _wait(0.4)
		await m.call("_shot", "cr_site_done")
	# ---------- 撤离 ----------
	var gate: Dictionary = {}
	for e: Dictionary in mgr.get("_extracts"):
		if bool(e.get("active", false)) and str(e.get("kind", "")) == "gate":
			gate = e
			break
	if gate.is_empty():
		_check(false, "没有亮着的传送阵")
	else:
		var gp: Vector3 = gate["pos"]
		_put(gp + Vector3(0, 0, 10), gp)
		await _wait(0.6)
		await m.call("_shot", "cr_gate")
		var tw2 := 0.0
		while bool(mgr.get("running")) and tw2 < 15.0:
			await _wait(0.2)
			tw2 += 0.2
			player.global_position = Vector3(gp.x, float(level.call("floor_at", gp.x, gp.z, gp.y + 1.0)) + 0.05, gp.z)
		_check(not bool(mgr.get("running")), "%s 撤离成功（读条 %.1f 秒）" % [str(gate["name"]), tw2])
	print("[cr-test] 结果 ", "全部通过" if fails.is_empty() else "失败 %s" % str(fails))
	await _wait(0.5)
	get_tree().quit()
