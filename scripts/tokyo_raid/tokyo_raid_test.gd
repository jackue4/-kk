extends Node
## 东京搜打撤自检（2026-12-15 TK-RAID）：`res://scripts/tokyo_tower/tokyo_tower_test.tscn -- --max-lv --profile-tag=tk --tt-raid-test [--tag=名]`（要渲染：run_hidden 起，约一分半）。
## 查：管理器挂上、三圈点表都有、落点都在露天地面 / 楼顶上且不在 Boss 场里、出生在港区外缘、飞上去回不了主城、小地图底图；
## 每圈去几处刷怪点：等级在本圈段位、种类在本圈怪池；楼顶点站在楼顶；搜点 / 传送阵建得出来；两只巢穴首领刷得出来；打死一只记击杀；
## 烛阴遗藏走管理器撒一地（不当场入库）。拍 tkr_<名>_*.jpg。打印 [tk-test]，末行 RESULT 后退出。故意不写 class_name。

const Prog := preload("res://scripts/progression.gd")
const ExMobs := preload("res://scripts/ex/ex_mobs.gd")
const Profile := preload("res://scripts/raid_profile.gd")

var glue: Node = null
var m: Node = null
var level: Node3D = null
var mgr: Node = null
var player: Node3D = null
var cam: Node = null
var tag := "d"
var fails: Array = []


func _ready() -> void:
	_run.call_deferred()


func _process(_dt: float) -> void:
	if player != null and is_instance_valid(player) and not bool(player.get("dead")):
		(player.get("melee") as Node).set("hp", 100.0)


func _wait(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _check(ok: bool, what: String) -> void:
	print("[tk-test] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _put(p: Vector3, look: Vector3) -> void:
	player.global_position = Vector3(p.x, float(level.call("floor_at", p.x, p.z, p.y + 2.0)) + 0.05, p.z)
	player.set("velocity", Vector3.ZERO)
	var d := look - p
	cam.set("yaw", atan2(-d.x, -d.z))


func _near_mobs(cp: Vector3, r := 24.0) -> Array:
	var out: Array = []
	for mb: Variant in mgr.get("_mobs"):
		if is_instance_valid(mb) and (mb as Node3D).global_position.distance_to(cp) < r and bool(mb.is_alive()):
			out.append(mb)
	return out


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	level = glue.get("level")
	mgr = glue.get("raid")
	m = level.get_parent()
	player = level.get("player")
	cam = level.get("cam")
	cam.set("capture_mouse", false)
	var t := 0.0
	while bool(m.get("_switching")) and t < 60.0:
		await _wait(0.2)
		t += 0.2
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _wait(1.5)
	_check(mgr != null and level.get("raid") == mgr and bool(mgr.get("running")), "东京挂上了搜打撤管理器（TokyoRaid、level.raid、running）")
	var geo: RefCounted = mgr.get("geo")
	var f: Vector2 = geo.call("focus")
	var camps: Array = geo.call("camp_points")
	var sites: Array = geo.call("search_points")
	var gates: Array = geo.call("gates")
	var lairs: Array = geo.call("lairs")
	var per := [0, 0, 0]
	var roof := 0
	var bad := 0
	for c: Dictionary in camps:
		var p: Vector3 = c["pos"]
		per[int(geo.call("zone_at", p.x, p.z))] += 1
		if str(c["id"]).begins_with("roof"):
			roof += 1
			if p.y - float(level.call("ground", p.x, p.z)) < 8.0:
				bad += 1
		elif absf(float(level.call("floor_at", p.x, p.z)) - float(level.call("ground", p.x, p.z))) > 0.1:
			bad += 1
		if Vector2(p.x, p.z).distance_to(f) < 111.0:
			bad += 1
	for s: Dictionary in sites + gates:
		var p2: Vector3 = s["pos"]
		if absf(float(level.call("floor_at", p2.x, p2.z)) - float(level.call("ground", p2.x, p2.z))) > 0.1 or Vector2(p2.x, p2.z).distance_to(f) < 111.0:
			bad += 1
	_check(int(per[0]) >= 60 and int(per[1]) >= 50 and int(per[2]) >= 30 and roof >= 20 and bad == 0, "刷怪点 港区 / 芝公园 / 塔下 %s（楼顶 %d），落点不对 %d" % [str(per), roof, bad])
	_check(sites.size() >= 50 and gates.size() == 8 and lairs.size() == 2, "搜点 %d、传送阵 %d、巢穴 %d" % [sites.size(), gates.size(), lairs.size()])
	var sp: Vector3 = level.call("spawn_point")
	var sl := int(geo.call("level_at", sp.x, sp.z))
	_check(sl >= 41 and sl <= 46 and Vector2(player.global_position.x - sp.x, player.global_position.z - sp.z).length() < 6.0, "出生在港区外缘 %s（%d 级的地方）" % [str(sp), sl])
	# 这个入口（tt_boot）直接挂关卡，没走准备内容包那一步，自己补上再等底图
	get_node("/root/Content").call("ensure", "map_tokyo_tower")
	await _wait(2.0)
	var sheet: RefCounted = preload("res://scripts/worldmap/map_host.gd").current.sheet
	_check(sheet.ready, "地图底图（%s 米）" % str((sheet.rect as Rect2).size))
	await m.call("_shot", "tkr_%s_spawn" % tag)
	# 飞到出口高度：搜打撤进行中不该离开
	var gone := [false]
	level.connect("exit_requested", func() -> void: gone[0] = true)
	player.global_position = sp + Vector3(0.0, 570.0, 0.0)
	await _wait(0.4)
	_check(not bool(gone[0]) and not bool(level.get("_exit_sent")), "搜打撤进行中飞过 560 米不回主城")
	_put(sp, sp + Vector3.FORWARD)
	while float(mgr.get("run_t")) < 7.0:
		await _wait(0.2)
	# 每圈去几处：地面 2 处 + 楼顶 1 处
	var tag_bad := 0
	var pool_bad := 0
	var empty := 0
	var dens: Array = []
	var killed := false
	for ti in (0 if OS.get_cmdline_user_args().has("--tk-lair") else 3):      # --tk-lair：跳过刷怪点那一轮，只看搜点 / 巢穴 / 遗藏
		var left := {"g": 2, "r": 1}
		var zn: Dictionary = geo.get("zones")[ti]
		var allowed := {}
		for e: Array in (zn["pool"] as Array) + (zn["elite"] as Array):
			allowed[str((ExMobs.MOBS[str(e[0])] as Dictionary)["name"])] = true
		for c2: Dictionary in camps:
			var cp: Vector3 = c2["pos"]
			var k := "r" if str(c2["id"]).begins_with("roof") else "g"
			if int(geo.call("zone_at", cp.x, cp.z)) != ti or int(left[k]) <= 0:
				continue
			left[k] = int(left[k]) - 1
			var dir := Vector3(cp.x - f.x, 0.0, cp.z - f.y).normalized()
			if k == "r":
				player.global_position = cp + dir * 3.0 + Vector3.UP * 0.2
				cam.set("yaw", atan2(dir.x, dir.z))
			else:
				_put(cp + dir * 14.0, cp)
			await _wait(4.0)
			var here := _near_mobs(cp)
			if here.is_empty():
				await _wait(3.0)
				here = _near_mobs(cp)
			if here.is_empty():
				empty += 1
			var names: Array = []
			for mb: Node3D in here:
				var lv := int(mb.get("lv"))
				if lv < 41 + ti * 10 or lv > 50 + ti * 10 or Prog.mob_tag(int(mb.get("region")), lv) != int(zn["rank"]):
					tag_bad += 1
				if not allowed.has(str((mb.get("def") as Dictionary).get("name", ""))):
					pool_bad += 1
				names.append("%s Lv%d" % [str(mb.get("display_name")), lv])
			dens.append(_near_mobs(player.global_position, 100.0).size())
			print("[tk-test] %s（%s，%s）：%s" % [str(c2["id"]), str(zn["name"]), str(geo.call("layer_name", cp)), "、".join(names)])
			await m.call("_shot", "tkr_%s_z%d%s%d" % [tag, ti, k, int(left[k])])
			if not killed and not here.is_empty():
				killed = true
				var k0 := int(mgr.get("kills"))
				var mb3: Node3D = here[0]
				for i in 60:
					if not is_instance_valid(mb3) or not bool(mb3.call("is_alive")):
						break
					mb3.call("net_damage", float(mb3.get("hp")) + 1.0, Vector3.FORWARD, true, "", 2.0)
					await _wait(0.1)
				await _wait(1.0)
				_check(int(mgr.get("kills")) > k0, "打死一只记击杀（%d → %d）" % [k0, int(mgr.get("kills"))])
	_check(empty == 0 and tag_bad == 0 and pool_bad == 0, "九处刷怪点：空 %d、等级 / 档不符 %d、不在本圈怪池 %d；到场时身边 100 米 %s 只" % [empty, tag_bad, pool_bad, str(dens)])
	# 搜点：每种去一处看样子
	var seen := {}
	for s2: Dictionary in sites:
		if seen.has(str(s2["kind"])):
			continue
		seen[str(s2["kind"])] = true
		var p3: Vector3 = s2["pos"]
		_put(p3 + Vector3(3.5, 0.0, 3.5), p3)
		await _wait(1.2)
		await m.call("_shot", "tkr_%s_site_%s" % [tag, str(s2["kind"])])
	_check(seen.size() >= 4, "搜点种类 %s" % str(seen.keys()))
	for lr: Dictionary in lairs:
		var lp: Vector3 = lr["pos"]
		_put(lp + Vector3(0.0, 0.0, 20.0), lp)
		await _wait(3.5)
		var boss: Node3D = null
		for b4: Dictionary in mgr.get("_bosses"):
			var n4: Variant = b4.get("node")
			if int(b4["lid"]) == int(lr["lid"]) and n4 != null and is_instance_valid(n4):
				boss = n4
		_check(boss != null, "巢穴首领 %s（%s）刷出来了：Lv%d" % [str(lr["name"]), str(lr["title"]), int(boss.get("lv")) if boss != null else -1])
		if boss != null:
			var bp := boss.global_position
			_check(Vector2(bp.x - lp.x, bp.z - lp.z).length() < 30.0 and absf(bp.y - float(level.call("ground", bp.x, bp.z))) < 2.0, "%s 站在巢穴里（巢穴 %s，它在 %s，主角在 %s）" % [
					str(lr["name"]), str(lp.round()), str(bp.round()), str(player.global_position.round())])
		await m.call("_shot", "tkr_%s_lair_%d" % [tag, int(lr["lid"])])
	# 烛阴遗藏：撒进管理器、不当场入库
	level.call("goto_boss")
	await _wait(1.0)
	var st0 := (Profile.data()["stash"] as Array).size()
	var n0 := (mgr.get("_pickups") as Array).size()
	var bl: Node3D = (load("res://scripts/tt_boss/tb_loot.gd") as GDScript).new()
	bl.set("level", level)
	bl.set("player", player)
	bl.set("cam", cam)
	level.add_child(bl)
	var got := int(bl.call("drop", level.get("tower_pos") as Vector3, "烛阴"))
	await _wait(2.0)
	var n1 := (mgr.get("_pickups") as Array).size()
	_check(got >= 20 and n1 - n0 >= got - 4 and (Profile.data()["stash"] as Array).size() == st0, "烛阴遗藏 %d 件撒进管理器（地上 %d → %d），没有当场入库；Lv%d" % [got, n0, n1, int(bl.get("lv"))])
	await m.call("_shot", "tkr_%s_loot" % tag)
	print("[tk-test] RESULT %s%s" % ["PASS" if fails.is_empty() else "FAIL", "" if fails.is_empty() else "：" + "；".join(fails)])
	await _wait(0.5)
	get_tree().quit(0 if fails.is_empty() else 1)
