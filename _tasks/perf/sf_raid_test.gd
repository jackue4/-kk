extends Node
## 只供自检入口按需加载，移到开发目录避免随正式包常驻分发。
## 旧金山搜打撤自检（2026-12-10 LV-90）：main.gd 自检表 `-- --max-lv --profile-tag=sf --sf-raid-test`（要渲染：run_hidden 起，约一分钟）。
## 从主城 enter_from_sky("sfgate") 进图（走正式那条路：main._enter_level 挂 SfRaid），查：
##   · 管理器挂上了、几何是 sf_raid_geo.gd、点表数量、落点都在陆地 / 桥面上；三圈各自的刷怪点都有；出生在外圈最远那一带；
##   · 「飞上去回主城」被顶住（_exit_sent）；小地图走 geo 的固定底图；
##   · 每圈去两三处刷怪点：怪的等级在这一圈的段位里（外 21~30 / 中 31~40 / 内 41~50）、档 = 段位、种类在这一圈的怪池里；拍 sfr_mob_*.jpg（sf_* 是 SF-01 关卡自己的）；
##   · 桥面刷怪点站得在桥上；打死一只有修为；两只巢穴首领刷得出来、等级 41~50；
##   · 掉落：三圈各掷 300 件，装备等级在本带、套装是本带的两套。打印 [sf-test]、末行 RESULT 后退出。故意不写 class_name。

const Prog := preload("res://scripts/progression.gd")
const SfGeo := preload("res://scripts/sf_raid/sf_raid_geo.gd")
const Rules := preload("res://scripts/raid_kit/rk_rules.gd")
const ExMobs := preload("res://scripts/ex/ex_mobs.gd")
const Gear := preload("res://scripts/gear/gear.gd")
const Data := preload("res://scripts/raid_data.gd")

var m: Node = null
var sr: Node = null
var level: Node3D = null
var mgr: Node = null
var player: Node3D = null
var cam: Node = null
var fails: Array = []


func _ready() -> void:
	_run.call_deferred()


func _wait(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _check(ok: bool, what: String) -> void:
	print("[sf-test] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _put(p: Vector3, look: Vector3) -> void:
	player.global_position = Vector3(p.x, float(level.call("floor_at", p.x, p.z, p.y + 2.0)) + 0.05, p.z)
	player.set("velocity", Vector3.ZERO)
	var d := look - p
	cam.set("yaw", atan2(-d.x, -d.z))


func _run() -> void:
	if m == null:
		m = get_parent()
	var t := 0.0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.2 and not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null:
			break
	_check(bool(m.call("enter_from_sky", "sfgate")), "enter_from_sky(sfgate) 放行（--max-lv）")
	t = 0.0
	while t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var lv0: Variant = m.get("level")
		if lv0 != null and is_instance_valid(lv0) and str((lv0 as Node).name) == "SfGate" and not bool(m.get("_switching")):
			break
	level = m.get("level")
	if level == null or str(level.name) != "SfGate":
		_check(false, "进了旧金山（%.1f 秒）" % t)
		_end()
		return
	sr = level.get_node_or_null("SfRaid")
	mgr = level.get("raid")
	player = level.get("player")
	cam = level.get("cam")
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(1.5)
	_check(sr != null and mgr != null and bool(mgr.get("running")), "旧金山挂上了搜打撤管理器（SfRaid、level.raid、running）")
	if mgr == null:
		_end()
		return
	var geo: RefCounted = mgr.get("geo")
	var zone_at := func(x: float, z: float) -> int: return int(geo.call("zone_at", x, z))
	var level_at := func(x: float, z: float) -> int: return int(geo.call("level_at", x, z))
	_check(str(geo.get_script().resource_path).ends_with("sf_raid_geo.gd"), "几何转接是 sf_raid_geo.gd")
	var camps: Array = geo.call("camp_points")
	var sites: Array = geo.call("search_points")
	var gates: Array = geo.call("gates")
	var lairs: Array = geo.call("lairs")
	var per := [0, 0, 0]
	var site_per := [0, 0, 0]
	var deck := 0
	var bad := 0
	var lv_bad := 0
	for c: Dictionary in camps:
		var p: Vector3 = c["pos"]
		var tt: int = zone_at.call(p.x, p.z)
		per[tt] += 1
		if str(c["id"]).begins_with("deck"):
			deck += 1
			if p.y < 30.0:
				bad += 1
		elif float(level.call("ground", p.x, p.z)) < 1.0:
			bad += 1
		var l: int = level_at.call(p.x, p.z)
		if l < 21 + 10 * tt or l > 30 + 10 * tt:
			lv_bad += 1
	for s: Dictionary in sites:
		site_per[zone_at.call((s["pos"] as Vector3).x, (s["pos"] as Vector3).z)] += 1
	print("[sf-test] 用时：扫空地 %.0f ms" % float(sr.get("ms_scan")))
	_check(int(per[0]) >= 150 and int(per[1]) >= 100 and int(per[2]) >= 40 and camps.size() <= 1400,
			"三圈都有刷怪点：外 / 中 / 内 %s，共 %d（桥面 %d）" % [str(per), camps.size(), deck])
	_check(bad == 0 and lv_bad == 0, "刷怪点落点：不在陆地 / 桥面上 %d 个，等级不在本圈段位 %d 个" % [bad, lv_bad])
	_check(sites.size() >= 150 and gates.size() >= 7 and lairs.size() == 2, "搜点 %d（%s）、传送阵 %d、巢穴 %d" % [sites.size(), str(site_per), gates.size(), lairs.size()])
	_deck_checks(geo, camps, sites)
	var sp0: Vector3 = level.call("spawn_point")
	var sl: int = level_at.call(sp0.x, sp0.z)
	var pp := player.global_position
	var pd := Vector2(pp.x - sp0.x, pp.z - sp0.z).length()      # 只看水平：从星球跳进来是从天上落下（空间跳跃到达）
	_check(sl >= 21 and sl <= 25 and pd < 6.0, "出生在外圈远处（%s，%d 级的地方；主角在 %s，水平离出生点 %.1f 米）" % [str(sp0), sl, str(pp), pd])
	_check(bool(level.get("_exit_sent")), "搜打撤进行中「飞上去回主城」被顶住")
	var sheet: RefCounted = preload("res://scripts/worldmap/map_host.gd").current.sheet
	_check(sheet.ready and maxf(sheet.rect.size.x, sheet.rect.size.y) >= 5000.0, "地图底图（%s 米）" % str((sheet.rect as Rect2).size))
	await m.call("_shot", "sfr_spawn")
	# ---------- 每圈去几处刷怪点 ----------
	var visit: Array = []
	var tier_n := [0, 0, 0]
	var deck_n := 0
	for c2: Dictionary in camps:
		var tt2: int = zone_at.call((c2["pos"] as Vector3).x, (c2["pos"] as Vector3).z)
		var is_deck := str(c2["id"]).begins_with("deck")
		if is_deck and deck_n < 1:
			deck_n += 1
			visit.append(c2)
		elif not is_deck and int(tier_n[tt2]) < 3 and (visit.size() % 2 == 0 or int(tier_n[tt2]) == 0):
			tier_n[tt2] += 1
			visit.append(c2)
	var tag_bad := 0
	var pool_bad := 0
	var lv_rng := [{}, {}, {}]
	var shot_n := 0
	var killed := false
	var x0 := float(mgr.get("insight"))
	while float(mgr.get("run_t")) < 7.0:
		await _wait(0.2)      # 开局 6 秒内 32 米内的点先不建（raid_camps 的 _hold）
	for c3: Dictionary in visit:
		var cp: Vector3 = c3["pos"]
		var tier: int = zone_at.call(cp.x, cp.z)
		var dir := Vector3(cp.x - SfGeo.A_S.x, 0.0, cp.z - SfGeo.A_S.y).normalized()
		_put(cp + dir * 18.0, cp)
		await _wait(3.5)
		var allowed := {}
		for e: Array in geo.get("zones")[tier]["pool"]:
			allowed[str((ExMobs.MOBS[str(e[0])] as Dictionary)["name"])] = true
		for ek: String in geo.get("zones")[tier]["elite"]:
			allowed[str((ExMobs.MOBS[ek] as Dictionary)["name"])] = true
		var names: Array = []
		var here: Array = _near_mobs(cp)
		if here.is_empty():
			await _wait(3.0)
			here = _near_mobs(cp)
		for mb2: Node3D in here:
			var lv := int(mb2.get("lv"))
			(lv_rng[tier] as Dictionary)[lv] = true
			if Prog.mob_tag(int(mb2.get("region")), lv) != int(geo.get("zones")[tier]["rank"]):
				tag_bad += 1
			var nm := str((mb2.get("def") as Dictionary).get("name", ""))
			if not allowed.has(nm):
				pool_bad += 1
			names.append("%s Lv%d" % [str(mb2.get("display_name")), lv])
		print("[sf-test] 刷怪点 %s（%s %s，y %.0f）：%s" % [str(c3["id"]), str(geo.get("zones")[tier]["name"]), str(geo.call("layer_name", cp)), cp.y, "、".join(names)])
		if not here.is_empty() and shot_n < 4:
			await m.call("_shot", "sfr_mob_%d" % shot_n)
			shot_n += 1
		if not killed and not here.is_empty():
			var k0 := int(mgr.get("kills"))
			var mb3: Node3D = here[0]
			var lv3 := int(mb3.get("lv"))
			var ri3 := int(mb3.get("region"))
			var tk := 0.0
			while is_instance_valid(mb3) and bool(mb3.is_alive()) and tk < 6.0:
				mb3.call("net_damage", float(mb3.get("hp")) + 1.0, Vector3.FORWARD, true, "", 2.0)
				await _wait(0.1)
				tk += 0.1
			await _wait(1.2)
			killed = true
			# --max-lv 存档已经 90 级满级、修为加不进去：查击杀记上了 + 这只怪本身给的修为 > 0
			var ke := float(mgr.call("kill_exp", lv3, 1.0, ri3))
			_check(int(mgr.get("kills")) > k0 and ke > 0.0, "打死一只记进击杀（%d → %d），这只给修为 %.0f（本局修为 %.0f → %.0f，满级不涨）" % [
					k0, int(mgr.get("kills")), ke, x0, float(mgr.get("insight"))])
	var rng_ok := true
	for ti in 3:
		for lvk: int in (lv_rng[ti] as Dictionary).keys():
			if lvk < 21 + 10 * ti or lvk > 30 + 10 * ti:
				rng_ok = false
		if (lv_rng[ti] as Dictionary).is_empty():
			rng_ok = false
	_check(rng_ok and tag_bad == 0 and pool_bad == 0, "三圈怪的等级：外 %s / 中 %s / 内 %s（应为 21~30 / 31~40 / 41~50），档不符 %d、不在本圈怪池 %d" % [
			str((lv_rng[0] as Dictionary).keys()), str((lv_rng[1] as Dictionary).keys()), str((lv_rng[2] as Dictionary).keys()), tag_bad, pool_bad])
	# ---------- 桥面巡视（DK-01）：站在几处段落南边往北看，拍 sfr_deck_*.jpg ----------
	var dk: RefCounted = geo.get("deck")
	if dk != null and bool(dk.call("ok")):
		var tour := ["断桥南头", "伏击车队", "坠机点星链宝舱", "前沿阵地"]
		for ti2 in tour.size():
			for e: Array in dk.get("placed"):
				if str(e[0]) != tour[ti2]:
					continue
				var tp: Vector3 = e[2]
				var back: Vector3 = dk.call("pt", float(e[1]) + 20.0, 3.0)
				_put(back, tp)
				await _wait(4.0)
				var nm2: Array = []
				for mb4: Node3D in _near_mobs(tp):
					nm2.append("%s Lv%d" % [str(mb4.get("display_name")), int(mb4.get("lv"))])
				print("[sf-test] 桥面巡视 %s：%s" % [tour[ti2], "、".join(nm2) if not nm2.is_empty() else "（没有怪）"])
				await m.call("_shot", "sfr_deck_%d" % ti2)
				break
	# ---------- 巢穴首领 ----------
	for lr: Dictionary in lairs:
		var lp: Vector3 = lr["pos"]
		_put(lp + Vector3(0.0, 0.0, 26.0), lp)
		await _wait(3.0)
		var boss: Node3D = null
		for b4: Dictionary in mgr.get("_bosses"):
			var n4: Variant = b4.get("node")
			if int(b4["lid"]) == int(lr["lid"]) and n4 != null and is_instance_valid(n4):
				boss = n4
		var blv := int(boss.get("lv")) if boss != null else -1
		_check(boss != null and blv >= 41 and blv <= 50, "巢穴首领 %s（%s）刷出来了：Lv%d" % [str(lr["name"]), str(lr["title"]), blv])
		if boss != null:
			await m.call("_shot", "sfr_boss_%d" % int(lr["lid"]))
	# ---------- 掉落：三圈各掷 300 件 ----------
	var rr := RandomNumberGenerator.new()
	rr.seed = 99
	for ti2 in 3:
		var ri := int(Rules.place(float(geo.get("zones")[ti2]["lv"][0]))[0])
		var sets: Array = Gear.D.REGION_SETS[ri]
		var ilv_bad := 0
		var set_bad := 0
		var qn := [0, 0, 0, 0, 0]
		for i in 300:
			var it: Dictionary = Gear.roll_drop(ri, rr.randf(), [0.0, 0.5, 1.4][i % 3], rr)
			var il := Gear.ilv(it)
			if il < 21 + 10 * ti2 or il > 30 + 10 * ti2:
				ilv_bad += 1
			if str(it["set"]) != "" and not sets.has(str(it["set"])):
				set_bad += 1
			qn[int(it["tier"])] += 1
		_check(ilv_bad == 0 and set_bad == 0, "%s 掉装备：等级不在本带 %d 件、套装不是本带的（%s）%d 件，品质分布 %s" % [
				str(geo.get("zones")[ti2]["name"]), ilv_bad, str(sets), set_bad, str(qn)])
	_end()


func _near_mobs(cp: Vector3) -> Array:
	var out: Array = []
	for mb: Variant in mgr.get("_mobs"):
		if is_instance_valid(mb) and (mb as Node3D).global_position.distance_to(cp) < 24.0 and bool(mb.is_alive()):
			out.append(mb)
	return out


func _end() -> void:
	print("[sf-test] RESULT %s（%d 项不对）%s" % ["PASS" if fails.is_empty() else "FAIL", fails.size(), "" if fails.is_empty() else "：" + "；".join(fails)])
	await _wait(0.5)
	get_tree().quit(0 if fails.is_empty() else 1)


## 2026-12-14 DK-01 桥面投放（sf_raid_deck.gd）：空场按段落编组、另找的三处、桥上的搜点、精英、守卫落点
func _deck_checks(geo: RefCounted, camps: Array, sites: Array) -> void:
	var dk: RefCounted = geo.get("deck")
	_check(dk != null and bool(dk.call("ok")), "桥面投放挂上了（有战损布景）")
	if dk == null or not bool(dk.call("ok")):
		return
	var named := 0
	var elites: Array = []
	var deck_mobs := 0
	var off := 0
	for c: Dictionary in camps:
		if not str(c["id"]).begins_with("deck"):
			continue
		deck_mobs += int(c["n"])
		if c.has("title"):
			named += 1
		if bool(c["elite"]):
			elites.append("%s Lv%d" % [str(c.get("title", "?")), int(geo.call("level_at", (c["pos"] as Vector3).x, (c["pos"] as Vector3).z))])
		if not bool(dk.call("on_deck", c["pos"])):
			off += 1
	var bsites: Array = sites.filter(func(st: Dictionary) -> bool: return st.has("title"))
	var soff := 0
	var kinds := {}
	for st: Dictionary in bsites:
		kinds[str(st["kind"])] = int(kinds.get(str(st["kind"]), 0)) + 1
		if not bool(dk.call("on_deck", st["pos"])):
			soff += 1
	for e: Array in dk.get("placed"):
		var pp: Vector3 = e[2]
		print("[sf-test] 桥面 %s（s %.0f）Lv%d" % [str(e[0]), float(e[1]), int(geo.call("level_at", pp.x, pp.z))])
	var miss: Array = dk.get("missed")
	_check(named >= 30 and elites.size() == 3 and off == 0 and miss.is_empty(),
			"桥面刷怪点 %d 个按段落编组、共 %d 只怪，精英 %s，不在桥面上 %d，没放成 %s" % [named, deck_mobs, str(elites), off, str(miss)])
	_check(bsites.size() == 10 and soff == 0 and int(kinds.get("vault", 0)) == 1 and int(kinds.get("urn", 0)) == 1,
			"桥上搜点 %d 处 %s，不在桥面上 %d" % [bsites.size(), str(kinds), soff])
	# 军械库的守卫在桥上找得到落点、怪池是桥上的四种
	var vs: Array = bsites.filter(func(st: Dictionary) -> bool: return str(st["kind"]) == "vault")
	if not vs.is_empty():
		var vp: Vector3 = vs[0]["pos"]
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var got := 0
		var gbad := 0
		for i in 12:
			var q: Vector3 = geo.call("spot_near", vp, 6.0, 12.0, rng)
			if q.is_finite():
				got += 1
				if absf(q.y - vp.y) > 3.0 or not bool(dk.call("on_deck", q)):
					gbad += 1
		var pool: Array = geo.call("mob_pool", vp)
		_check(got >= 10 and gbad == 0 and pool.size() == 4, "桥上军械库守卫落点 %d/12 找到、不对 %d，怪池 %d 种" % [got, gbad, pool.size()])
