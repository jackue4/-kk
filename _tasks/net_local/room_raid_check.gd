extends SceneTree
## NET-01 C2：真的涩谷关卡 + 真的 room_net / room_raid + 假房间，走一遍杀怪、搜点、掉包重连、拾取、背包、倒下、撤离。不联网、不写玩家存档。
## 跑法：Godot --headless --path 游戏源码 -s res://_tasks/net_local/room_raid_check.gd

const Profile := preload("res://scripts/raid_profile.gd")
const SCENE := "res://scenes/main.tscn"      # 新存档开机就进涩谷，不用再借 city_test（会载两遍）

var checks := 0
var errors := 0


class Link extends RefCounted:
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := true
	var up := true
	var claims: Array = []
	var picks: Array = []
	var bags: Array = []

	func account_action(_intent: Dictionary) -> bool:
		return up

	func relay(_rid: int, _text: String) -> bool:
		return up

	func claim(rid: int, text: String) -> bool:
		if up:
			claims.append([rid, JSON.parse_string(text)])
		return up

	func pick(rid: int, id: String) -> bool:
		if up:
			picks.append([rid, id])
		return up

	func bag(_rid: int, act: String, index: int, rev: int) -> bool:
		if up:
			bags.append([act, index, rev])
		return up


var link := Link.new()
var net: Node
var raid: Node
var level: Node3D
var player: Node3D
var rid := 1
var tick := 0
var left := false


func _initialize() -> void:
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-room-raid-%d.json" % OS.get_process_id())
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
	print("[rr] %s %s" % ["ok  " if ok else "FAIL", label])


func secs(t: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(t * 1000.0):
		await process_frame


func until(f: Callable, t := 4.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not bool(f.call()):
		if Time.get_ticks_msec() - t0 > int(t * 1000.0):
			return false
		await process_frame
	return true


func find(n: Node, want: String) -> Node:
	var s: Script = n.get_script()
	if s != null and s.resource_path.ends_with(want):
		return n
	for c: Node in n.get_children():
		var r := find(c, want)
		if r != null:
			return r
	return null


func say(kind: String, d: Dictionary) -> void:
	tick += 1
	d["recoveryId"] = rid
	if kind in ["game:raid", "game:raid-state"]:
		d["tick"] = tick
		# 过一遍 JSON：真连上时数字全是小数
		raid.call("room_packet", kind, JSON.parse_string(JSON.stringify(d)))
	else:
		net.call("packet", kind, JSON.parse_string(JSON.stringify(d)), PackedFloat32Array())


func state(extra := {}) -> void:
	var d := {"hp": 100, "mp": 100}
	d.merge(extra)
	say("game:raid-state", d)


func evs() -> Array:
	var out: Array = []
	for c: Array in link.claims:
		out.append_array(c[1]["ev"])
	return out


func herb() -> Dictionary:
	return {"kind": "herb", "tier": 0, "region": 0, "depth": 0.2, "value": 10}


func drop(id: String, p: Vector3, ready := 300, hold := false) -> Dictionary:
	var d := {"id": id, "items": [herb()], "extras": [], "pos": [p.x, p.y, p.z], "readyIn": ready}
	if hold:
		d["hold"] = 1
	return d


func ground(id: String, p: Vector3) -> Dictionary:
	return {"key": "drop:" + id, "x": p.x, "y": p.y, "z": p.z, "data": {"id": id, "position": [p.x, p.y, p.z], "items": [herb()], "extras": [], "chest": false, "readyAt": 0}}


func put(p: Vector3) -> void:
	player.global_position = Vector3(p.x, float(level.call("floor_at", p.x, p.z, p.y + 1.0)) + 0.05, p.z)
	player.set("velocity", Vector3.ZERO)


func calm() -> void:
	(player.get("melee") as Node).set("hp", 100.0)
	for m: Variant in raid.get("_mobs"):
		if is_instance_valid(m):
			(m as Node3D).set("atk", 0.0)


func _run() -> void:
	create_timer(900.0, true, false, true).timeout.connect(func() -> void:
		print("[rr] FAIL 超时")
		quit(2))
	change_scene_to_file(SCENE)
	var glue: Node = null
	for i in 36000:
		await process_frame
		level = find(root, "city_level.gd") as Node3D
		if level != null and level.get("_raid_glue") != null and (level.get("_raid_glue") as Node).get("raid") != null:
			glue = level.get("_raid_glue")
			break
	if glue == null:
		check(false, "涩谷没载入")
		quit(1)
		return
	var main := level.get_parent()
	# 关卡还在分帧搭的时候装载流程会挪人、停人，要等它放手
	check(await until(func() -> bool:
		var p: Node = level.get("player")
		return bool(level.get("_load_ready")) and p != null and p.process_mode != Node.PROCESS_MODE_DISABLED and not bool(main.get("_switching")), 600.0), "涩谷载完，人已放出来")
	await secs(3.0)
	player = level.get("player")
	check((glue.get("raid") as Node).get_script().resource_path.ends_with("raid_manager.gd"), "单机仍建 raid_manager")

	# 换成联机那份：本人档、房间节点、管理器都照 main / rk_glue 的次序来
	var old: Node = glue.get("raid")
	level.remove_child(old)
	old.process_mode = Node.PROCESS_MODE_DISABLED      # 新手引导还拿着它，退出时再放
	Profile.bind_remote(link)
	link.received.emit("baseline", {"recoveryId": rid, "scene": {"mapId": "city"}}, PackedFloat32Array())
	link.received.emit("game:account", {"recoveryId": rid, "baseRevision": 0, "revision": 1, "requestId": "", "index": 0, "count": 1,
			"serverTimeMs": 1800000000000, "body": JSON.stringify({"format": 2, "lv": 26, "realm": 2, "xp": 0.0, "weapon": "fist", "lingshi": 100, "diamonds": 0,
			"wxp": {"fist": [5, 0], "sword": [1, 0], "fajue": [1, 0]}, "stash_cap": 60, "garage": [], "weekly": [0, 0, 0, 1],
			"stats": {"raids": 0, "out": 0, "dead": 0, "best": 0, "kills": 0, "pk_kills": 0, "arena_wins": 0}, "stash": [], "gear": [], "ring_cap": 1, "ring": [], "carry": []})}, PackedFloat32Array())
	check(Profile.is_remote() and Profile.lv() == 26, "本人档就位")
	net = (load("res://scripts/net_v2/room_net.gd") as GDScript).new()
	net.name = "RoomNet"
	net.set("player", player)
	main.add_child(net)
	net.call("bind_room", link)
	net.call("open_level", "city", rid)
	level.set("net", net)
	raid = (load("res://scripts/net_v2/room_raid.gd") as GDScript).new()
	raid.name = "Raid"
	for k: String in ["geo", "level", "player", "cam", "font", "mobile"]:
		raid.set(k, glue.get("geo") if k == "geo" else level if k == "level" else level.get(k))
	raid.set("net", net)
	raid.set("map_id", "city")
	level.add_child(raid)
	level.set("raid", raid)
	glue.set("raid", raid)
	level.disconnect("exit_requested", main._return_to_hall)
	level.connect("exit_requested", func() -> void: left = true)
	net.call("set_live", true)
	await process_frame
	check(net.get("raid") == raid and bool(raid.get("running")) and int(raid.get("lv")) == 26, "管理器接上房间，等级用账号的")
	check(is_instance_valid(raid.get("hud")) and (raid.get("hud") as Node).is_inside_tree(), "局内界面在")

	# ---- 杀怪 ----
	var camps: Array = (raid.get("geo") as RefCounted).call("camp_points")
	(player.get("melee") as Node).set("hp", 100.0)
	var mob: Node3D = null
	for i in 30:
		put(camps[i]["pos"])
		await secs(1.2)
		calm()
		for m: Variant in raid.get("_mobs"):
			if is_instance_valid(m) and (m as Node).has_meta("camp") and not bool(m.elite) and (m as Node3D).global_position.distance_to(player.global_position) < 60.0:
				mob = m
				break
		if mob != null:
			break
	check(mob != null, "刷怪点照单机刷怪")
	var cd := int(mob.get_meta("camp"))
	var at := mob.global_position
	mob.call("receive_hit", player, {"dmg": 1.0e9, "dir": Vector3.FORWARD, "heavy": true})
	await secs(0.3)
	check(int(raid.get("kills")) == 1, "击败数照加")
	check(link.claims.is_empty(), "没拿到局号前只攒不发")
	state({"raid": "r1", "ack": 0, "busy": [], "gates": []})
	await until(func() -> bool: return not link.claims.is_empty())
	var ev: Dictionary = evs()[0]
	check(ev["t"] == "mob" and int(ev["c"]) == cd / 8 and int(ev["s"]) == cd % 8 and int(ev["q"]) == 1 and not ev.has("m"), "申报的怪位对 %s" % str(ev))
	var ppos := player.global_position
	say("game:loot", {"raid": "r1", "ack": 1, "res": [{"q": 1, "ok": 1, "drops": [drop("a1", ppos + Vector3(1.0, 0.0, 0.0))]}]})
	await process_frame
	var rows: Dictionary = raid.get("_rows")
	check(rows.has("a1") and (rows["a1"]["nodes"] as Array).size() == 1, "回答变成地上的真掉落")
	say("game:raid", {"add": [ground("a1", ppos + Vector3(1.0, 0.0, 0.0))], "update": [], "remove": []})
	check((raid.get("_pickups") as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and (n as Node).get_meta("did", "") == "a1").size() == 1, "地面清单和回答不重复")
	put(ppos)
	check(await until(func() -> bool: return not (raid.get("near_loot") as Array).is_empty(), 8.0), "拾取卡亮出来")
	var pk: Node3D = rows["a1"]["nodes"][0]
	print("[rr] 掉落 %s 人 %s grace %.2f claiming %s 飞行 %s" % [pk.global_position, player.global_position, pk.grace, pk.get_meta("claiming"), pk.is_processing()])
	check(link.picks.is_empty(), "不自动捡")

	# ---- 拾取 / 背包 ----
	raid.call("_claim", rows["a1"]["nodes"][0])
	await until(func() -> bool: return not link.picks.is_empty())
	check(link.picks == [[rid, "a1"]], "点了才问房间要")
	var pack := {"rev": 2, "bag": [10 << 4], "gear": [], "ring": [], "ringCap": 1, "copies": []}
	say("game:raid", {"add": [], "update": [], "remove": ["drop:a1"], "pack": pack})
	check((raid.get("bag") as Array).size() == 1 and not rows.has("a1"), "背包整份换新，地上收走")
	raid.call("use_item", 0, "drop")
	check(link.bags == [["drop", 0, 2]], "丢东西是请求")
	check((raid.get("bag") as Array).size() == 1, "没回来前背包不动")

	# ---- 装备、法诀、传承：样子取自服务端 field_raid 真发出来的 ----
	var gear := {"kind": "gear", "uid": "9ad259b7-fc9c-48c6-9e3d-fa1be11796e2", "slot": "goggle", "set": "scavenger", "tier": 4, "v0": 2670, "depth": 0.895, "ilv": 30, "lv": 0, "exp": 0, "lk": false, "unid": true, "b4": true, "main": "", "subs": []}
	var spot := player.global_position
	var gd := ground("g1", spot + Vector3(1.5, 0.0, 0.0))
	gd["data"]["items"] = [gear]
	var fj := ground("f1", spot + Vector3(30.0, 0.0, 0.0))
	fj["data"]["items"] = []
	fj["data"]["extras"] = [{"kind": "fajue", "drop": {"k": "hint", "id": "wanjian"}}]
	var cp := ground("c1", spot + Vector3(-30.0, 0.0, 0.0))
	cp["data"]["items"] = []
	cp["data"]["extras"] = [{"kind": "copy", "id": "hualong"}]
	say("game:raid", {"add": [gd, fj, cp], "update": [], "remove": []})
	await secs(1.2)
	check(["g1", "f1", "c1"].all(func(id: String) -> bool: return rows.has(id) and (rows[id]["nodes"] as Array).size() == 1), "装备、法诀、传承都摆出来")
	link.picks.clear()
	put(spot + Vector3(30.0, 0.0, 0.0))
	check(await until(func() -> bool: return link.picks.has([rid, "f1"])), "法诀走近了自己要")
	say("game:raid", {"add": [], "update": [], "remove": ["drop:f1", "drop:g1"], "pack": {"rev": 3, "bag": [{"kind": "gear", "uid": gear["uid"], "slot": "goggle", "set": "scavenger", "tier": 4, "ilv": 30, "lv": 0, "exp": 0, "lk": false, "unid": true, "main": "", "value": 2670, "ident_cost": 2250, "xp_in": 0, "subs": []}], "gear": [], "ring": [], "ringCap": 1, "copies": []}})
	check((raid.get("bag") as Array).size() == 1 and str(raid.get("bag")[0]["name"]) != "" and int(raid.get("_rev")) == 3, "未鉴定装备进背包")
	link.bags.clear()
	raid.call("use_item", 0, "equip")
	check(link.bags.is_empty(), "未鉴定的当场拦下，不问房间")
	raid.call("use_item", 0, "ring")
	check(link.bags == [["protect", 0, 3]], "放进储物戒是请求")
	put(spot)

	# ---- 掉线：申报攒着，换轮次整段重发 ----
	link.claims.clear()
	link.up = false
	raid.call("site_loot", [], player.global_position, "测试", "herb")
	raid.get("_claims").file({"t": "rival", "p": [0.0, 0.0, 0.0]}, {"at": player.global_position})
	await secs(0.6)
	check(link.claims.is_empty() and raid.get("_claims").size() >= 1, "断着的时候申报留着")
	link.up = true
	rid = 2
	net.call("round_changed", rid)
	state({"raid": "r1", "ack": 1, "gates": []})
	await until(func() -> bool: return not link.claims.is_empty())
	check(int(link.claims[0][0]) == 2 and int(link.claims[0][1]["recoveryId"]) == 2 and int(evs()[0]["q"]) == 2, "用新轮次从没答的那条接着报")
	link.claims.clear()
	rid = 3
	net.call("round_changed", rid)
	state({"raid": "r1", "ack": 1, "gates": []})
	await until(func() -> bool: return not link.claims.is_empty())
	check(int(evs()[0]["q"]) == 2, "回答丢在路上：再换一轮照样重发")
	var res: Array = []
	for e: Dictionary in evs():
		res.append({"q": e["q"], "ok": 1, "drops": []})
	say("game:loot", {"raid": "r1", "ack": 9, "res": res})
	check(raid.get("_claims").size() == 0, "答完清空")

	# ---- 搜点：先给看得见的，写进档才能捡 ----
	link.claims.clear()
	var search: Node = raid.get("search")
	var sites: Array = search.get("sites")
	var si := -1
	for s: Dictionary in sites:
		if str(s["kind"]) not in ["vault", "grave"] and not bool(s["done"]):
			si = int(s["id"])
			break
	put(sites[si]["pos"])
	await secs(0.3)
	var got := false
	for i in 900:
		await process_frame
		calm()
		if bool(sites[si]["done"]):
			got = true
			break
	check(got, "搜点照单机读条、搜完变灰")
	await until(func() -> bool: return evs().any(func(e: Dictionary) -> bool: return e["t"] == "site"))
	var se: Array = evs().filter(func(e: Dictionary) -> bool: return e["t"] == "site")
	check(se.size() == 1 and se[0]["id"] == "site.%03d" % si, "搜完申报 %s" % str(se))
	if se.size() == 1:
		var q := int(se[0]["q"])
		ppos = player.global_position
		say("game:loot", {"raid": "r1", "ack": q, "res": [{"q": q, "ok": 1, "drops": [drop("s1", ppos + Vector3(1, 0, 0), 0, true), drop("s2", ppos + Vector3(0, 0, 1), 0, true)]}]})
		check(rows.has("s1") and int(rows["s1"]["hold"]) == q, "没写进档的先摆出来")
		link.picks.clear()
		raid.call("_claim", rows["s1"]["nodes"][0])
		await secs(0.2)
		check(link.picks.is_empty(), "没写进档的捡不了")
		say("game:loot", {"raid": "r1", "ack": q, "res": [{"commit": q}]})
		check(int(rows["s1"]["hold"]) == 0, "写进档后能捡")
	say("game:raid", {"add": [{"key": "site:x", "x": 0, "y": 0, "z": 0, "data": {"pointId": "site.%03d" % ((si + 1) % sites.size()), "kind": "herb", "readyAt": 1800000000000 + 400000}}], "update": [], "remove": []})
	check(bool(sites[(si + 1) % sites.size()]["done"]), "服务端记着没到时间的搜点变灰")

	# ---- 修为 ----
	var x0 := float(raid.get("xp"))
	state({"feed": {"items": [], "copies": [], "mastery": 0, "spells": 0, "kills": 1, "insight": 5.0, "level": 0}})
	check(float(raid.get("xp")) > x0 or int(raid.get("lv")) > 26, "修为按服务端记的涨")

	# ---- 巢穴首领打死了房间没认：右上角说一声 ----
	link.claims.clear()
	var lair: Dictionary = raid.get("_bosses")[0]
	raid.call("_xb_award", lair, player.global_position)
	await until(func() -> bool: return evs().any(func(e: Dictionary) -> bool: return e["t"] == "lair"))
	var lq := int(evs().filter(func(e: Dictionary) -> bool: return e["t"] == "lair")[0]["q"])
	say("game:loot", {"raid": "r1", "ack": lq, "res": [{"q": lq, "no": "cooldown"}]})
	var told: Array = ((raid.get("hud") as Object).get("_note") as Object).get("_rows")
	check(not told.is_empty() and (told[-1]["rtl"] as RichTextLabel).text == "[b]%s[/b]：还在冷却，这次没有掉落" % str(lair["name"]), "巢穴奖励被拒有提示")

	# ---- 倒下再起 ----
	link.claims.clear()
	player.call("die_now")
	await until(func() -> bool: return evs().any(func(e: Dictionary) -> bool: return e["t"] == "die"))
	check(evs().any(func(e: Dictionary) -> bool: return e["t"] == "die") and bool(raid.get("_dying")), "倒下申报")
	check((raid.get("bag") as Array).is_empty(), "背包清空")
	state({"result": "dead", "hp": 0})
	await secs(3.4)
	check(bool(raid.get("_dying")), "房间没放人就先躺着")
	state({"raid": "r2", "ack": 0, "gates": []})
	check(await until(func() -> bool: return not bool(raid.get("_dying")) and not bool(player.get("dead")), 4.0), "新一局开了才站起来")
	say("game:raid", {"add": [ground("b1", player.global_position)], "update": [], "remove": [], "pack": {"rev": 1, "bag": [], "gear": [], "ring": [], "ringCap": 1, "copies": []}})
	check(rows.has("b1"), "倒下留的东西回到地上")
	link.claims.clear()
	raid.call("site_loot", [], sites[si]["pos"], "测试", "herb")
	await until(func() -> bool: return not link.claims.is_empty())
	check(str(link.claims[0][1]["raid"]) == "r2" and int(evs()[0]["q"]) == 1, "新一局从 1 编号")

	# ---- 撤离 ----
	var gates: Array = (raid.get("geo") as RefCounted).call("gates")
	var g: Vector3 = gates[0]["pos"]
	state({"gates": [{"id": "g0", "kind": "gate", "position": [g.x, g.y, g.z], "active": true}]})
	var lit: Array = (raid.get("_extracts") as Array).filter(func(e: Dictionary) -> bool: return bool(e["active"]))
	check(lit.size() == 1 and (lit[0]["pos"] as Vector3).distance_to(g) < 12.0, "只亮服务端说的那座阵")
	put(g)
	var top := 0.0
	var cuts := 0
	var hp := 0.0
	for i in 8:
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 250:
			await process_frame
			var k := float(raid.get("extract_k"))
			if k <= 0.0 and top > 0.0:
				cuts += 1
				if cuts == 1:
					print("[rr] 读条断了：血 %.2f → %.2f 离阵 %s 状态 %s" % [hp, player.melee.hp, player.global_position - g, player.dead])
			top = maxf(top, k)
			hp = player.melee.hp
		state({"exit": 0.05 * float(i + 1), "gate": "g0"})
	check(top > 0.05 and top < 0.7, "撤离读条在走，最高 %.2f，断过 %d 帧" % [top, cuts])
	check(bool(raid.get("running")), "本机不自己结算")
	state({"result": "out", "gate": "g0", "summary": {"kind": "out", "paid": 0, "stashed": 5, "identified": 0, "sold": 0, "soldValue": 0, "kept": 0, "lostUnid": 0, "dropped": 0, "spells": 1,
			"insight": 13434.09, "kills": 1, "value": 4540, "lv": 25, "xp": 13434.09, "balance": 300, "ring": 0, "worn": 0,
			"items": [{"kind": "mat", "region": 1}, {"kind": "gear", "slot": "goggle", "set": "scavenger", "tier": 4}, {"kind": "tool", "use": "reveal"}],
			"copies": [], "lostCopies": [], "mastery": [], "books": [{"k": "hint", "id": "wanjian", "count": 1}]}})
	check(not bool(raid.get("running")), "服务端说撤离就收场")
	# 无窗口不画图，撤离演出等的「这一帧画完」要替它发
	process_frame.connect(func() -> void: RenderingServer.frame_post_draw.emit())
	check(await until(func() -> bool: return find(raid, "raid_result_view.gd") != null, 20.0), "演完出结算页")
	await secs(1.0)
	var page := find(raid, "raid_result_view.gd")
	check(page != null and page.get_child_count() > 0 and not left, "结算页有内容，等玩家点")
	if page != null:
		page.emit_signal("dismissed")
	check(await until(func() -> bool: return left, 10.0), "点完回大厅")

	Profile.unbind_remote()
	old.free()
	print("[rr] %s %d/%d" % ["PASS" if errors == 0 else "FAIL", checks - errors, checks])
	quit(1 if errors else 0)
