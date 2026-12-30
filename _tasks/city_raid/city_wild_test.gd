extends Node
## 涩谷城外大世界投放自检（CW-01）：
##   Godot --path . res://scripts/city/city_test.tscn -- --max-lv --city-wild-test [--touch] [--wild-dump]
## 查：点表数量 / 落点合法（陆地、不在楼里、脚下就是地面）/ 各区域等级、宝地齐全、传送阵和巢穴、小地图底图盖到海岸；
##     挨个区域走过去看怪真刷出来、站在地上、等级对；搜一只宝舱出东西、光柱灭；两只巢穴首领走近会出来；城外撤离成功。拍 cw_*.jpg。
## --wild-dump：只把点表写到 _shots/cw_points.json 就退（画分布图用）。故意不写 class_name。

const Wild := preload("res://scripts/city_raid/city_wild.gd")
const Data := preload("res://scripts/raid_data.gd")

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
	print("[cw-test] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _put(p: Vector3, look: Vector3) -> void:
	player.global_position = Vector3(p.x, float(level.call("floor_at", p.x, p.z, p.y + 1.0)) + 0.05, p.z)
	player.set("velocity", Vector3.ZERO)
	var d := look - p
	cam.set("yaw", atan2(-d.x, -d.z))


func _clear_mobs() -> void:
	for mb: Variant in (mgr.get("_mobs") as Array).duplicate():
		if is_instance_valid(mb):
			(mgr.get("_mobs") as Array).erase(mb)
			(mb as Node).queue_free()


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
	while level.get("coast_view") == null or float(level.get("coast_view").get("build_ms")) <= 0.0:
		await get_tree().process_frame
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(1.0)
	var geo: RefCounted = mgr.get("geo")
	var wild: RefCounted = geo.get("wild")
	var camps: Array = geo.call("camp_points")
	var sites: Array = geo.call("search_points")
	var gates: Array = geo.call("gates")
	var zones: Array = geo.get("zones")
	var wz := int(geo.get("wz"))
	if OS.get_cmdline_user_args().has("--wild-dump"):
		var f := FileAccess.open("res://_shots/cw_points.json", FileAccess.WRITE)
		var row := func(e: Dictionary) -> Array: return [e["pos"].x, e["pos"].y, e["pos"].z, str(e.get("id", e.get("kind", ""))), bool(e.get("elite", false)), int(geo.call("tier_of", e["pos"])), int(geo.call("level_at", e["pos"].x, e["pos"].z)), int(e.get("n", 0))]
		f.store_string(JSON.stringify({"camps": camps.map(row), "sites": sites.map(row), "gates": gates.map(row), "lairs": (geo.call("lairs") as Array).map(row), "wz": wz, "zones": zones.map(func(z: Dictionary) -> String: return str(z["name"])),
				"cells": (wild.call("cells") as Array).map(func(c: Array) -> Array: return [c[0].x, c[0].y, c[0].z, c[1]])}))
		f.close()
		print("[cw-test] 写好点表，扫城外 %.0f ms" % float(wild.get("ms")))
		get_tree().quit()
		return
	var co: RefCounted = level.get("coast")
	# ---------- 点表 ----------
	var nc: Array[int] = []
	var ns: Array[int] = []
	var nm: Array[int] = []
	nc.resize(zones.size())
	ns.resize(zones.size())
	nm.resize(zones.size())
	var bad := 0
	var lv_bad := 0
	for e: Dictionary in camps + sites + gates:
		var p: Vector3 = e["pos"]
		var i := int(geo.call("tier_of", p))
		if e.has("kinds"):
			nc[i] += 1
			nm[i] += int(e["n"])
		elif e.has("kind"):
			ns[i] += 1
		if i < wz:
			continue
		var lv := int(geo.call("level_at", p.x, p.z))
		if lv < int(zones[i]["lv"][0]) or lv > int(zones[i]["lv"][1]):
			lv_bad += 1
		var top := float(level.call("floor_at", p.x, p.z))
		var pier := absf(p.z - 420.0) < 14.0 and p.x > 1061.0
		if absf(top - p.y) > 0.7 or (not pier and (bool(co.call("in_water", p.x, p.z)) or top - float(level.call("ground", p.x, p.z)) > 0.6)):
			bad += 1
			print("[cw-test] 落点不对 %s 落脚 %.2f" % [str(p), top])
	for i in range(wz, zones.size()):
		print("[cw-test] %-10s Lv%d~%d 刷怪点 %d（怪 %d 只）搜点 %d" % [str(zones[i]["name"]), int(zones[i]["lv"][0]), int(zones[i]["lv"][1]), nc[i], nm[i], ns[i]])
	print("[cw-test] 合计 刷怪点 %d 搜点 %d 传送阵 %d，城外扫空地 %.0f ms（%d 格）" % [camps.size(), sites.size(), gates.size(), float(wild.get("ms")), (wild.call("cells") as Array).size()])
	_check(bad == 0 and lv_bad == 0, "城外落点不合法 %d 个、等级越界 %d 个" % [bad, lv_bad])
	var thin := 0
	for i in range(wz, zones.size()):
		if nc[i] < 8 or ns[i] < 5:
			thin += 1
	_check(zones.size() - wz == 7 and thin == 0, "七个区域都铺上了（太少的 %d 个）" % thin)
	var spots: Array = wild.call("spots")
	var full := 0
	for s: Dictionary in spots:
		if (s["sites"] as Array).size() >= 1 and (s["guards"] as Array).size() >= 1:
			full += 1
		else:
			print("[cw-test] 宝地缺东西：", s)
	_check(full == (Wild.SPOTS as Array).size(), "宝地 %d / %d 处齐全" % [full, (Wild.SPOTS as Array).size()])
	_check(gates.size() == 14 and (geo.call("lairs") as Array).size() == 2 + Wild.FIELD.size() and int(geo.call("gates_free")) == 5, "传送阵 %d 座（应 14）、巢穴 %d" % [gates.size(), (geo.call("lairs") as Array).size()])
	var sheet: RefCounted = preload("res://scripts/worldmap/map_host.gd").current.sheet
	_check(sheet.ready and (sheet.rect as Rect2).size.x > 4000.0, "地图底图盖到海岸（%.0f 米）" % (sheet.rect as Rect2).size.x)
	var marks: Node = cr.get_node_or_null("WildMarks")
	_check(marks != null and (marks.get("marks") as Array).size() >= 13, "宝地光柱 %d 道" % ((marks.get("marks") as Array).size() if marks != null else 0))
	if OS.get_cmdline_user_args().has("--field-only"):
		await _field()
		print("[cw-test] RESULT ", "PASS" if fails.is_empty() else "FAIL %s" % str(fails))
		await _wait(0.5)
		get_tree().quit()
		return
	# ---------- 每一跳的开销 ----------
	var pp := player.global_position
	var u0 := Time.get_ticks_usec()
	for k in 50:
		mgr.get("camps").call("tick", pp, false)
	var u1 := Time.get_ticks_usec()
	for k in 50:
		mgr.get("search").call("tick", pp, 0.0)
	var u2 := Time.get_ticks_usec()
	print("[cw-test] 0.4 秒一跳：刷怪点 %.2f ms、搜点 %.2f ms（%d / %d 个）" % [float(u1 - u0) / 50000.0, float(u2 - u1) / 50000.0, camps.size(), sites.size()])
	# ---------- 挨个区域 ----------
	var shots := 0
	for i in range(wz, zones.size()):
		var seen := 0
		var off := 0
		var wrong := 0
		var names := {}
		var tried := 0
		for c: Dictionary in camps:
			if int(geo.call("tier_of", c["pos"])) != i or bool(c["elite"]):
				continue
			tried += 1
			if tried > 3:
				break
			var cp: Vector3 = c["pos"]
			_put(cp + Vector3(13.0, 0.0, 9.0), cp)
			await _wait(2.6)
			for mb: Variant in mgr.get("_mobs"):
				if not is_instance_valid(mb) or not bool(mb.is_alive()) or (mb as Node3D).global_position.distance_to(cp) > 26.0:
					continue
				var q: Vector3 = (mb as Node3D).global_position
				seen += 1
				names["%s Lv%d" % [str(mb.get("display_name")), int(mb.get("lv"))]] = true
				if not bool((mb.get("def") as Dictionary).get("fly", false)) and absf(q.y - float(level.call("floor_at", q.x, q.z, q.y + 1.0))) > 1.6:
					off += 1
					print("[cw-test] 悬空：%s 在 %s，脚下 %.2f" % [str(mb.get("display_name")), str(q), float(level.call("floor_at", q.x, q.z, q.y + 1.0))])
				var zl: Array = zones[int(geo.call("tier_of", q))]["lv"]
				if int(mb.get("lv")) < int(zl[0]) - 1 or int(mb.get("lv")) > int(zl[1]) + 1:
					wrong += 1
			if tried == 1:
				await m.call("_shot", "cw_zone_%s" % str(zones[i]["id"]))
				shots += 1
		_check(seen >= 5 and off == 0 and wrong <= 2, "%s：三处刷出 %d 只（悬空 %d、等级不符 %d）%s" % [str(zones[i]["name"]), seen, off, wrong, "、".join(names.keys())])
	# ---------- 宝地：搜、光柱灭 ----------
	var mk: Dictionary = {}
	for k: Dictionary in marks.get("marks"):
		if str(k["name"]) == "石栈桥":
			mk = k
	var sp: Vector3 = mk["pos"]
	_put(sp + Vector3(-190.0, 0.0, 0.0), sp)
	await _wait(1.2)
	await m.call("_shot", "cw_beam")
	_clear_mobs()      # 步道上的怪占着同屏名额
	_put(sp + Vector3(-11.0, 0.0, 0.0), sp)
	await _wait(3.5)
	var gn := 0
	for mb2: Variant in mgr.get("_mobs"):
		if is_instance_valid(mb2) and (mb2 as Node3D).global_position.distance_to(sp) < 60.0 and absf((mb2 as Node3D).global_position.y - sp.y) < 3.0:
			gn += 1
	await m.call("_shot", "cw_pier")
	_check(gn >= 3, "栈桥守卫站在桥面上 %d 只" % gn)
	mgr.set("_credits", -1.0e9)      # 搜点的时候别再刷怪来打断
	_clear_mobs()
	var st: Dictionary = mk["site"]
	var tw := 0.0
	while not bool(st["done"]) and tw < 14.0:
		player.global_position = sp + Vector3(1.2, 0.05, 0.0)
		_clear_mobs()
		await _wait(0.2)
		tw += 0.2
	await _wait(1.0)
	_check(bool(st["done"]) and not bool(mk["on"]), "搜完石栈桥的宝舱，光柱灭了（%.1f 秒）" % tw)
	# ---------- 巢穴首领 ----------
	await _field()
	for lr: Dictionary in geo.call("lairs"):
		if bool(lr["field"]):
			continue
		var lp: Vector3 = lr["pos"]
		_put(lp + Vector3(20.0, 0.0, 14.0), lp)
		var boss: Node3D = null
		var tb := 0.0
		while boss == null and tb < 8.0:
			await _wait(0.3)
			tb += 0.3
			for b: Dictionary in mgr.get("_bosses"):
				if int(b["lid"]) == int(lr["lid"]) and is_instance_valid(b["node"]):
					boss = b["node"]
		await _wait(0.8)
		await m.call("_shot", "cw_lair_%s" % str(lr["id"]))
		_check(boss != null and not (boss.get("_model") as Dictionary).is_empty(), "巢穴首领 %s（%s）%s" % [str(lr["name"]), str(lr["title"]), "Lv%d 在 %s" % [int(boss.get("lv")), str(boss.global_position)] if boss != null else "没出来"])
	# ---------- 城外撤离 ----------
	var gate: Dictionary = {}
	for e2: Dictionary in mgr.get("_extracts"):
		if e2.has("base") and Wild.outside((e2["pos"] as Vector3).x, (e2["pos"] as Vector3).z):
			if gate.is_empty() or bool(e2["active"]):
				gate = e2
	if not bool(gate["active"]) or str(gate["kind"]) != "gate":
		gate["kind"] = "gate"      # 这一轮城外没亮：直接点亮一座来测（轮换本身城里的自检测过）
		mgr.call("_set_extract_active", gate, true)
	var gp: Vector3 = gate["pos"]
	_put(gp + Vector3(0, 0, 10), gp)
	await _wait(0.6)
	await m.call("_shot", "cw_gate")
	var tw2 := 0.0
	while bool(mgr.get("running")) and tw2 < 16.0:
		player.global_position = gp + Vector3(0.0, 0.05, 0.0)
		_clear_mobs()
		await _wait(0.2)
		tw2 += 0.2
	_check(not bool(mgr.get("running")), "%s 撤离成功（%.1f 秒）" % [str(gate["name"]), tw2])
	print("[cw-test] RESULT ", "PASS" if fails.is_empty() else "FAIL %s" % str(fails))
	await _wait(0.5)
	get_tree().quit()


## 野外精英：十二处都刷得出、站在地上、比普通怪大、顶部血条挂上；打死一只：掉落、血条收、冷却 240 秒、到点再刷
func _field() -> void:
	var bar: Node = cr.get_node_or_null("EliteBar")
	var rows: Array = (mgr.get("_bosses") as Array).filter(func(b: Dictionary) -> bool: return bool(b.get("field", false)))
	_check(rows.size() == Wild.FIELD.size() and bar != null, "野外精英 %d 处" % rows.size())
	var seen := {}
	var last: Dictionary = {}
	for b: Dictionary in rows:
		var lp: Vector3 = b["pos"]
		var u := Time.get_ticks_usec()
		_clear_mobs()
		_put(lp + Vector3(11.0, 0.0, 8.0), lp)
		var t := 0.0
		var worst := 0.0
		while not is_instance_valid(b["node"]) and t < 8.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			worst = maxf(worst, get_process_delta_time())
		if not is_instance_valid(b["node"]):
			_check(false, "野外精英 %s（%s）没出来" % [str(b["name"]), str(b["title"])])
			continue
		await _wait(0.9)
		var e: Node3D = b["node"]
		var q := e.global_position
		var gy := float(level.call("floor_at", q.x, q.z, q.y + 1.0))
		var ok: bool = not (e.get("_model") as Dictionary).is_empty() and absf(q.y - gy) < 2.5 and bool(bar.get("on")) and bar.get("mob") == e
		_check(ok, "%s（%s）Lv%d 血 %.0f 攻 %.1f 高 %.1f 米，离地 %.1f，血条 %s，最长一帧 %.0f ms" % [str(b["name"]), str(b["title"]), int(e.get("lv")),
				float(e.get("hp_max")), float(e.get("atk")), float(e.get("_top")), q.y - gy, str(bar.get("on")), worst * 1000.0])
		if not seen.has(b["id"]):
			seen[b["id"]] = true
			await m.call("_shot", "cw_field_%s" % str(b["id"]))
		last = b
	var e2: Node3D = last["node"]
	var lvl := int(e2.get("lv"))
	var ri := int(last["region"])
	for id: String in ["sf_giant", "city_raptor", "city_gale"]:
		var c: Node3D = mgr.call("_spawn_mob", Data.ex_def(id), ri, e2.global_position + Vector3(30, 0, 0), id != "city_gale", lvl)
		print("[cw-test] 同级对比 %s：血 %.0f 攻 %.1f 高 %.1f（这只精英 血 %.0f 攻 %.1f 高 %.1f）" % [id, float(c.get("hp_max")), float(c.get("atk")), float(c.get("_top")), float(e2.get("hp_max")), float(e2.get("atk")), float(e2.get("_top"))])
		c.queue_free()
	var n0 := (mgr.get("_pickups") as Array).size()
	e2.set("hp", float(e2.get("hp_max")) * 0.45)
	await _wait(0.5)
	await m.call("_shot", "cw_field_half")
	e2.call("_take_raw", 1.0e9, Vector3.FORWARD, true)
	await _wait(0.5)
	await m.call("_shot", "cw_field_dead")
	await _wait(2.0)
	var n1 := (mgr.get("_pickups") as Array).size()
	var left := float(last["back"]) - float(mgr.call("world_t"))
	_check(int(last["state"]) == 2 and left > 225.0 and left <= 240.5, "倒下后冷却（还剩 %.0f 秒）" % left)
	_check(n1 > n0 and not bool(bar.get("on")), "掉落 %d 堆、血条收了" % (n1 - n0))
	last["back"] = float(mgr.call("world_t")) - 1.0
	await _wait(2.0)
	_check(is_instance_valid(last["node"]) and int(last["state"]) == 1, "冷却到点又刷出来了")
