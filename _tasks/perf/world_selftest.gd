extends Node
## 只供自检入口按需加载，移到开发目录避免随正式包常驻分发。
## 2026-12-10 常驻世界自检（main.gd 自检表 `--world-test`，可 --headless）：
##   `-- --world-test`          单人：星球表只剩 涩谷 / 旧金山 / 试剑台；从天上进涩谷 → 连上「世界」（自己撑着、固定种子、系统时钟、没有局时长）；
##                              背包塞一件东西后陨落 → 不出图、东西落在原地、几秒后出生点满状态再起；回主城 → 断开；
##                              旧金山境界不够进不去（门槛 = main.LEVEL_MIN_REALM）→ 测试存档提到够的境界 → 进得去、挂着搜打撤管理器，
##                              连世界 / 陨落 / 再起和涩谷同一套检查；回主城。打印 [world-test] 各项，末行 RESULT 后退出。
##                              带 --max-lv 也能跑（一开始境界就够，跳过「进不去」那一步）
##   2026-12-11：跟上 LV-90 —— 旧金山要共鸣者才能进、挂上了搜打撤管理器（SfRaid），不再挂 WorldPresence
##   `-- --world-test=a` + 另一个进程 `-- --world-test=b`（同一台机器，测试端口 +100；b 晚 8 秒起）：
##                              a 先进涩谷撑着；b 进来连上 a（同种子、互相看得见）；a 回主城 → b 留在图里接着撑（换人撑联机）；
##                              a 再进涩谷 → 连上 b 撑着的那份。两边各打印 [world-lan] 各项，末行 RESULT 后退出
##   `=a2` + `=b2`：同上，但 a 在 b 刚连上、还在载入涩谷时就走（换人撑联机发生在 b 的关卡建好之前）
## 故意不写 class_name。

const WorldClock := preload("res://scripts/world/world_clock.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Prog := preload("res://scripts/progression.gd")

var m: Node
var arg := ""
var _fails := 0
var _tag := "[world-test]"


func _ready() -> void:
	_run.call_deferred()


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	print("%s %s %s" % [_tag, "OK " if cond else "BAD", what])


func _run() -> void:
	if m == null:
		m = get_parent()
	var t := 0.0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.2 and not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null:
			break
	if ["a", "b", "a2", "b2"].has(arg):
		_tag = "[world-lan] " + arg
		await _lan(arg.left(1), arg.ends_with("2"))
	else:
		await _solo()
	print("%s RESULT %s（%d 项不对）" % [_tag, "PASS" if _fails == 0 else "FAIL", _fails])
	await _secs(0.5)
	get_tree().quit(0 if _fails == 0 else 1)


## 进一张常驻世界的图（走星球那条正式入口 enter_from_sky），等载完
func _enter(lid: String, node_name: String) -> Node:
	var ok := bool(m.call("enter_from_sky", lid))
	_ok(ok, "enter_from_sky(%s) 放行" % lid)
	var t := 0.0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var lv0: Variant = m.get("level")
		if lv0 != null and is_instance_valid(lv0) and str((lv0 as Node).name) == node_name and not bool(m.get("_switching")):
			break
	var lv: Variant = m.get("level")
	var inside: bool = lv != null and is_instance_valid(lv) and str((lv as Node).name) == node_name
	_ok(inside, "进了 %s（%.1f 秒）" % [lid, t])
	return lv as Node if inside else null


func _back() -> void:
	m.call("_return_to_hall")
	var t := 0.0
	while t < 20.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if m.get("level") == null and not bool(m.get("_switching")):
			break
	var net: Node = m.get("net")
	_ok(m.get("level") == null, "回到主城（%.1f 秒）" % t)
	_ok(not bool(net.get("active")), "回主城后断开了世界（联机=%s）" % net.get("active"))


func _world_ok(lid: String) -> void:
	var net: Node = m.get("net")
	var seed_want := WorldClock.map_seed(lid)
	_ok(str(net.get("map_id")) == lid, "联机按图：map_id=%s" % net.get("map_id"))
	if OS.has_feature("web"):
		return
	_ok(bool(net.get("active")), "连上了世界（联机=%s 撑着=%s 房里 %d 人）" % [net.get("active"), net.get("is_host"), (net.get("players") as Dictionary).size()])
	_ok(int(net.get("seed_v")) == seed_want, "种子是这张图固定的那个（%d / 应 %d）" % [int(net.get("seed_v")), seed_want])
	_ok(absf(float(net.get("room_t")) - WorldClock.now()) < 15.0, "世界时间按系统时钟（%.0f / 现在 %.0f）" % [float(net.get("room_t")), WorldClock.now()])


func _solo() -> void:
	var P: GDScript = load("res://scripts/hub_planets.gd")
	var ids: Array = []
	for p: Dictionary in P.PLANETS:
		ids.append(str(p["id"]))
	_ok(ids == ["city", "sfgate", "test"], "星球表只剩 涩谷 / 旧金山 / 试剑台：%s" % str(ids))
	# 境界门槛：main 的表和星球表要对得上；涩谷是新手关，谁都能进
	var mins: Dictionary = m.get("LEVEL_MIN_REALM")
	for p: Dictionary in P.PLANETS:
		if mins.has(p["id"]):
			_ok(int(mins[p["id"]]) == int(p["realm"]), "%s 的境界门槛两张表一致（main %d / 星球 %d）" % [p["name"], int(mins[p["id"]]), int(p["realm"])])
	_ok(str(m.call("hard_level_lock", "city")) == "", "涩谷不卡境界（存档境界 %d）" % Profile.realm())

	# ---- 涩谷 ----
	var lv := await _enter("city", "City")
	if lv == null:
		return
	await _raid_world(lv, "city", "涩谷")
	await _back()

	# ---- 旧金山：境界不够进不去，够了才进 ----
	await _secs(1.0)
	var need := int(mins.get("sfgate", 0))
	if Profile.realm() < need:
		var lock := str(m.call("hard_level_lock", "sfgate"))
		_ok(m.get("level") == null and not bool(m.get("_switching")), "人在主城、没在切换（下面被拦只能是境界的缘故）")
		var let_in := bool(m.call("enter_from_sky", "sfgate"))
		_ok(not let_in and lock != "", "境界不够（%d / 要 %d）进不了旧金山：放行=%s，提示「%s」" % [Profile.realm(), need, let_in, lock])
		if let_in:
			return
		if not Profile.test_mode():
			_ok(false, "不是测试存档，不敢改境界")
			return
		# 只改测试存档（每次开机清空的那份）
		Profile.data()["realm"] = need
		Profile.data()["lv"] = need * Prog.LV_PER_REALM + 1
		Profile.data()["xp"] = 0.0
		(m.get("player") as Node).call("set_realm", need, false)
	else:
		print("%s     存档境界 %d 已经够进旧金山（要 %d），跳过「进不去」那一步" % [_tag, Profile.realm(), need])
	_ok(str(m.call("hard_level_lock", "sfgate")) == "", "境界够了（%d）旧金山放行" % Profile.realm())
	lv = await _enter("sfgate", "SfGate")
	if lv == null:
		return
	await _raid_world(lv, "sfgate", "旧金山")
	_ok(lv.get_node_or_null("SfRaid") != null and lv.get_node_or_null("WorldPresence") == null, "旧金山挂的是搜打撤（SfRaid），没再挂单独的在场节点")
	await _back()


## 一张挂着局内循环（raid_manager）的常驻世界图：连上世界、没有局时长、按系统时钟；陨落 → 不出图、东西落原地、出生点满状态再起
func _raid_world(lv: Node, lid: String, title: String) -> void:
	var player: Node3D = m.get("player")
	var net: Node = m.get("net")
	await _secs(2.0)
	_world_ok(lid)
	var raid: Node = lv.get("raid")
	_ok(raid != null and bool(raid.get("running")), "%s挂着局内循环（raid_manager）" % title)
	if raid == null:
		return
	_ok(OS.has_feature("web") or net.get("raid") == raid, "联机的 raid 指向这张图的局内循环")
	_ok(float(raid.call("time_left")) == 0.0, "没有局时长：time_left=%.1f" % float(raid.call("time_left")))
	_ok(absf(float(raid.call("world_t")) - WorldClock.now()) < 15.0, "局内时间 = 世界时间（%.0f）" % float(raid.call("world_t")))
	_ok(int(raid.call("_room_seed")) == WorldClock.map_seed(lid), "局内种子 = %s固定种子" % title)
	# 陨落：背包里塞一件 → 气血打空 → 不出图，东西落地，出生点再起
	var Data: GDScript = load("res://scripts/raid_data.gd")
	(raid.get("bag") as Array).append(Data.call("make_herb", 0))
	var pk0 := (raid.get("_pickups") as Array).size()
	var orbs0 := get_tree().get_nodes_in_group("loot_orbs").size()
	player.global_position += Vector3(6.0, 0.0, 6.0)
	(player.get("melee") as Node).set("hp", 0.0)
	await _secs(0.6)
	_ok(bool(raid.get("_dying")), "气血打空 → 进入陨落（_dying）")
	var pk1 := (raid.get("_pickups") as Array).size()
	var orbs1 := get_tree().get_nodes_in_group("loot_orbs").size()
	_ok((raid.get("bag") as Array).is_empty(), "背包清空")
	print("%s     原地掉落：拾取物 %d → %d，光圈 %d → %d" % [_tag, pk0, pk1, orbs0, orbs1])
	await _secs(4.0)
	_ok(m.get("level") == lv and bool(raid.get("running")), "没出图、局内循环还在跑")
	_ok(not bool(raid.get("_dying")) and not bool(player.get("dead")), "已经再起（dead=%s）" % player.get("dead"))
	var hp := float((player.get("melee") as Node).get("hp"))
	_ok(hp > 1.0, "满状态再起：气血 %.0f" % hp)
	var sp: Vector3 = lv.call("spawn_point")
	print("%s     再起位置 %s（出生点 %s）" % [_tag, player.global_position, sp])
	_ok(bool(net.get("active")) and str(net.get("map_id")) == lid, "陨落后还连着世界")


## 双开：a 先撑、b 连进来；a 走 → b 接着撑；a 回来 → 连上 b。early：a 在 b 还在载入时就走
func _lan(role: String, early: bool) -> void:
	var net: Node = m.get("net")
	net.set("my_name", "世界甲" if role == "a" else "世界乙")
	if role == "b":
		await _secs(8.0)
	var lv := await _enter("city", "City")
	if lv == null:
		return
	await _secs(1.0)
	_world_ok("city")
	if role == "a":
		_ok(bool(net.get("is_host")), "先到的撑着这份世界")
		var t := 0.0
		while t < 30.0 and (net.get("players") as Dictionary).size() < 2:
			await get_tree().process_frame
			t += get_process_delta_time()
		_ok((net.get("players") as Dictionary).size() == 2, "乙连进来了（等了 %.1f 秒）" % t)
		if early:
			await _secs(1.0)
			print("%s     乙还在载入，现在就走" % _tag)
		else:
			t = 0.0
			while t < 30.0 and (net.get("remotes") as Dictionary).size() < 1:
				await get_tree().process_frame
				t += get_process_delta_time()
			_ok((net.get("remotes") as Dictionary).size() == 1, "看得见乙（等了 %.1f 秒）" % t)
			await _secs(2.0)
		await _back()
		print("%s     回主城了，等乙接手 8 秒后再进涩谷" % _tag)
		await _secs(8.0)
		lv = await _enter("city", "City")
		if lv == null:
			return
		await _secs(1.0)
		_world_ok("city")
		_ok(not bool(net.get("is_host")) and (net.get("players") as Dictionary).size() == 2, "再进来连上了乙撑着的那份（撑着=%s 房里 %d 人）" % [net.get("is_host"), (net.get("players") as Dictionary).size()])
		t = 0.0
		while t < 20.0 and (net.get("remotes") as Dictionary).size() < 1:
			await get_tree().process_frame
			t += get_process_delta_time()
		_ok((net.get("remotes") as Dictionary).size() == 1, "又看得见乙（等了 %.1f 秒）" % t)
		await _secs(4.0)      # 让乙那边把「甲回来了」看完再走
		return
	# b
	var raid: Node = lv.get("raid")
	if not early:
		_ok(not bool(net.get("is_host")) and (net.get("players") as Dictionary).size() == 2, "连上了甲撑着的那份（撑着=%s 房里 %d 人）" % [net.get("is_host"), (net.get("players") as Dictionary).size()])
		var t1 := 0.0
		while t1 < 20.0 and (net.get("remotes") as Dictionary).size() < 1:
			await get_tree().process_frame
			t1 += get_process_delta_time()
		_ok((net.get("remotes") as Dictionary).size() == 1, "看得见甲（等了 %.1f 秒）" % t1)
	var t2 := 0.0
	var mig := false
	while t2 < 40.0:
		if bool(net.get("is_host")) and bool(net.get("active")) and not bool(net.get("migrating")):
			mig = true
			break
		await get_tree().process_frame
		t2 += get_process_delta_time()
	_ok(mig, "甲走了 → 我接着撑（等了 %.1f 秒）" % t2)
	_ok(m.get("level") == lv and raid != null and is_instance_valid(raid) and bool(raid.get("running")), "人还在涩谷里、局内循环没停")
	_ok(net.get("raid") == raid, "联机重新挂上了这份世界（net.raid = 涩谷的 raid_manager）")
	_ok(int(net.get("seed_v")) == WorldClock.map_seed("city"), "接手后种子不变")
	var t3 := 0.0
	while t3 < 40.0 and (net.get("players") as Dictionary).size() < 2:
		await get_tree().process_frame
		t3 += get_process_delta_time()
	_ok((net.get("players") as Dictionary).size() == 2, "甲又连进来了（等了 %.1f 秒）" % t3)
	t3 = 0.0
	while t3 < 20.0 and (net.get("remotes") as Dictionary).size() < 1:
		await get_tree().process_frame
		t3 += get_process_delta_time()
	_ok((net.get("remotes") as Dictionary).size() == 1, "又看得见甲（等了 %.1f 秒）" % t3)
	await _secs(8.0)      # 等甲那边查完再走（我一退，甲又得接着撑）
