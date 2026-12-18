extends Node
## 首领掉落「每人独立一份」双开自检（2026-12-15，用户：「所有 boss 的掉落物，都要是独立的，所有参与的玩家独立获取」）。两个进程（可 headless，各用各的存档）：
##   Godot --headless --path . res://scripts/boss_kit/bk_loot_lan.tscn -- --max-lv --bk-lan=host --bk-map=sfgate --profile-tag=bkh
##   Godot --headless --path . res://scripts/boss_kit/bk_loot_lan.tscn -- --max-lv --bk-lan=join --bk-map=sfgate --profile-tag=bkj
## --bk-map=sfgate（巢穴首领，raid_manager._xb_award）：① 房主刷出来、加入方打过 → 打死后两边各爆一份、都不进共享表；
##   ② 加入方刷另一只、房主离得远没参与 → 只有加入方有；
## --bk-map=tokyo_tower（活动首领）：倒计时同步 → 两边一起开打（加入方是镜像）→ 加入方打过 → 打死后两边各自入库一份。
## --bk-map=sfgate --bk-event（金门大桥活动首领渊瞳）：同上，另加：房主中途倒下 → 只是自己脱离，Boss 接着跟加入方打；打完两边的桥都复原、各爆一份；
## --bk-map=<别的图> --bk-lairs [--bk-from=N]：别的图的巢穴（涩谷：0~1 巢穴首领、2 起是野外精英）走第一条那一套；
## 加 --bk-idle：只负责把两边凑进同一个房间，别的不做（给 _tasks/city_raid/mob_mass_test.gd 双开用）。
## 打印 [bk-loot]，末行 RESULT。故意不写 class_name。

var m: Node
var net: Node
var lv: Node
var player: Node3D
var role := ""
var map := "sfgate"
var fails: Array = []
var inbox: Array = []


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--bk-lan="):
			role = a.trim_prefix("--bk-lan=")
		elif a.begins_with("--bk-map="):
			map = a.trim_prefix("--bk-map=")
	_run.call_deferred()


func _process(_dt: float) -> void:
	if not OS.get_cmdline_user_args().has("--bk-idle") and player != null and is_instance_valid(player) and not bool(player.get("dead")):
		(player.get("melee") as Node).set("hp", 100.0)


func _check(ok: bool, what: String) -> void:
	print("[bk-loot] %s %s %s" % [role, "OK  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _until(f: Callable, t: float) -> bool:
	var a := 0.0
	while a < t and not bool(f.call()):
		await get_tree().process_frame
		a += get_process_delta_time()
	return bool(f.call())


func _send(tag: String, data: Array = []) -> void:
	net.call("send_ext", "bkt_" + tag, data, true, 0)


func _recv(tag: String, t: float) -> Array:
	var got := [null]
	await _until(func() -> bool:
		for i in inbox.size():
			if str(inbox[i][0]) == "bkt_" + tag:
				got[0] = inbox[i][1]
				inbox.remove_at(i)
				return true
		return got[0] != null, t)
	if got[0] == null:
		_check(false, "等 %s 超时" % tag)
		return []
	return got[0]


func _run() -> void:
	m = get_parent()
	await _until(func() -> bool: return m.get("level") == null and m.get("player") != null and m.get("level_ui") != null and not bool(m.get("_switching")), 40.0)
	await _secs(1.5)
	net = m.get("net")
	net.set("port_off", 340)      # 自己一套端口：别的会话的双开自检（+100）可能正占着
	net.set("my_name", "房主甲" if role == "host" else "加入乙")
	var ui: Node = m.get("level_ui")
	if role == "join":
		await _secs(10.0)
	for attempt in (1 if role == "host" else 6):
		ui.set("team_size", 2)
		ui.set("mode", role)
		ui.set("join_ip", "127.0.0.1")
		await m.call("_enter_level", map)
		await _until(func() -> bool: return not bool(m.get("_switching")), 120.0)
		if m.get("level") != null and bool(net.get("active")):
			break
		await _secs(4.0)
	lv = m.get("level")
	player = m.get("player")
	(m.get("cam") as Node).set("capture_mouse", false)
	if lv == null or not bool(net.get("active")):
		_check(false, "进联机房")
		await _end()
		return
	net.connect("ext_msg", func(_f: int, tag: String, data: Array) -> void:
		if tag.begins_with("bkt_"):
			inbox.append([tag, data]))
	if not await _until(func() -> bool: return (net.get("remotes") as Dictionary).size() >= 1, 150.0):
		_check(false, "看见对方")
		await _end()
		return
	print("[bk-loot] %s 进图 %s，我是 %d，房里 %d 人" % [role, map, int(net.get("my_id")), (net.get("players") as Dictionary).size()])
	if OS.get_cmdline_user_args().has("--bk-idle"):
		return
	# 握手：对方可能还没接上消息，每秒喊一声，听到了再回一声
	for i in 60:
		_send("hi")
		if await _until(func() -> bool: return inbox.any(func(e: Array) -> bool: return str(e[0]) == "bkt_hi"), 1.0):
			break
	_send("hi")
	await _recv("hi", 5.0)
	if map == "sfgate" and OS.get_cmdline_user_args().has("--bk-event"):
		await _event_sf()
	elif map == "sfgate" or OS.get_cmdline_user_args().has("--bk-lairs"):
		await _lairs()
	else:
		await _event()
	await _secs(1.5)
	_end()


func _end() -> void:
	print("[bk-loot] %s RESULT %s" % [role, "PASS" if fails.is_empty() else "FAIL %s" % str(fails)])
	await _secs(1.0)
	get_tree().quit()


# ---------------------------------------------------------------- 巢穴首领

func _put(p: Vector3) -> void:
	player.global_position = Vector3(p.x, float(lv.call("floor_at", p.x, p.z, p.y + 2.0)) + 0.05, p.z)
	player.set("velocity", Vector3.ZERO)


## 落在 c 周围的掉落物：[件数, 进了联机共享表的件数, 品名串]
func _drops(raid: Node, c: Vector3) -> Array:
	var n := 0
	var sh := 0
	var names: Array = []
	for pk: Variant in raid.get("_pickups"):
		if is_instance_valid(pk) and (pk as Node3D).global_position.distance_to(c) < 14.0:
			n += 1
			sh += 1 if (pk as Node).has_meta("nid") else 0
			names.append(str((pk.get("item") as Dictionary).get("name", "?")))
	return [n, sh, "、".join(names)]


func _lairs() -> void:
	var raid: Node = lv.get("raid")
	var bs: Array = raid.get("_bosses")
	if bs.size() < 2:
		_check(false, "巢穴不足两处")
		return
	var far: Vector3 = player.global_position
	var from := 0      # --bk-from=2：从第几座开始（涩谷的野外精英排在两只巢穴首领后面）
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--bk-from="):
			from = int(a.trim_prefix("--bk-from="))
	for k in 2:
		var b: Dictionary = bs[from + k]
		var mine := (role == "host") == (k == 0)      # 第一只房主刷，第二只加入方刷
		var both := k == 0
		var home: Vector3 = b["pos"]
		var alive := func() -> bool:
			var n: Variant = b["node"]
			return n != null and is_instance_valid(n) and bool((n as Node).call("is_alive"))
		if mine:
			_put(home + Vector3(0.0, 0.0, 14.0))
			_check(await _until(alive, 20.0), "%s：我刷出来了" % str(b["name"]))
			_send("up%d" % k)
			if both:
				await _recv("hit%d" % k, 60.0)
		else:
			await _recv("up%d" % k, 90.0)
			if both:
				_put(home + Vector3(10.0, 0.0, 10.0))
				_check(await _until(alive, 20.0) and bool((b["node"] as Node).get("puppet")), "%s：看到别人刷的那只（木偶）" % str(b["name"]))
				var n: Node3D = b["node"]
				var hp0 := float(n.get("hp"))
				n.call("receive_hit", player, {"dmg": 10.0, "dir": Vector3.FORWARD})
				await _until(func() -> bool: return float(n.get("hp")) < hp0, 3.0)
				_put(home + Vector3(70.0, 0.0, 70.0))      # 打一下就跑出战斗区：只凭「打过」也该有份
				_send("hit%d" % k)
			else:
				_put(far)
		var kills0 := int(raid.get("kills"))
		if mine:
			await _secs(1.0)
			_put(home + Vector3(0.0, 0.0, 14.0))
			var boss: Node3D = b["node"]
			for i in 400:
				if not is_instance_valid(boss) or not bool(boss.call("is_alive")):
					break
				_put(home + Vector3(0.0, 0.0, 14.0))
				boss.call("_take_raw", float(boss.get("hp_max")) * 0.1, Vector3.FORWARD, false, "me")
				await _secs(0.1)
			_check(not bool(alive.call()), "打死 %s" % str(b["name"]))
		else:
			_check(await _until(func() -> bool: return int(b["state"]) == 2, 60.0), "收到 %s 倒下" % str(b["name"]))
		await _secs(2.0)
		var at: Vector3 = b.get("die_pos", b["pos"]) if not mine else home
		var r := _drops(raid, at)
		if not mine or int(r[0]) == 0:
			r = _drops(raid, at)
		var want := mine or both
		_check((int(r[0]) >= 5) == want and int(r[1]) == 0, "%s：我这边 %d 件（该%s）、进共享表 %d 件：%s" % [str(b["name"]), int(r[0]), "有" if want else "没有", int(r[1]), str(r[2])])
		if want and not mine:
			_check(int(raid.get("kills")) > kills0, "一起打的也记击杀、分修为（击杀 %d → %d）" % [kills0, int(raid.get("kills"))])
		_send("done%d" % k, [r[2]])
		var o := await _recv("done%d" % k, 60.0)
		if both and o.size() > 0:
			_check(str(o[0]) != str(r[2]), "两边掉的不是同一份")


# ---------------------------------------------------------------- 活动首领

func _event() -> void:
	var dir: Node = lv.get_node_or_null("TtBoss")
	if dir == null:
		_check(false, "没有 Boss 导演")
		return
	var ev: Node = dir.get("event")
	ev.set("_roll", 1.0e9)
	lv.call("goto_boss")
	await _secs(2.0)
	if role == "host":
		ev.call("trigger", 8.0)
	var okw := await _until(func() -> bool: return int(ev.get("phase")) == 1, 15.0)
	await _secs(1.5)
	_send("left", [float(ev.call("left"))])
	var ol := await _recv("left", 15.0)
	_check(okw and ol.size() > 0 and absf(float(ol[0]) - float(ev.call("left"))) < 2.0, "同一条倒计时：我 %.1f 秒、对方 %s 秒" % [float(ev.call("left")), str(ol[0]) if ol.size() > 0 else "?"])
	_check(await _until(func() -> bool: return int(dir.get("state")) == 2, 40.0), "开打")
	var boss: Node = dir.get("boss")
	if boss == null or not is_instance_valid(boss):
		return
	_check(bool(boss.get("puppet")) == (role == "join"), "Boss 是%s" % ("镜像" if role == "join" else "真身"))
	await _secs(2.0)
	if role == "join":
		for p: Node in (boss.get("parts") as Dictionary).values():
			for i in 3:
				boss.call("part_hit", p, {"dmg": 300.0}, player)
				await _secs(0.2)
			break
		_send("hit", [float(boss.get("my_dmg"))])
		_check(float(boss.get("my_dmg")) > 0.0, "打镜像出了伤害 %.0f" % float(boss.get("my_dmg")))
	else:
		var h0 := float(boss.get("hp"))
		await _recv("hit", 30.0)
		await _secs(1.0)
		_check(float(boss.get("hp")) < h0, "加入方的伤害结算到真身（%.0f → %.0f）" % [h0, float(boss.get("hp"))])
		boss.call("_die")
	_check(await _until(func() -> bool: return int(dir.get("wins")) == 1, 40.0), "一起打赢")
	await _until(func() -> bool: return lv.get_node_or_null("TbLoot") != null, 15.0)      # 先演场景复原，演完才爆
	await _secs(1.0)
	var lt: Node = lv.get_node_or_null("TbLoot")
	var all: Array = lt.get("items_all") if lt != null else []
	var names := "、".join(all.map(func(i: Dictionary) -> String: return str(i.get("name", "?"))))
	_check(all.size() >= 20, "我这份遗藏 %d 件，入库 %s" % [all.size(), str(lt.get("booked")) if lt != null else "-"])
	_check(int(ev.get("phase")) == 3, "活动进冷却")
	_send("loot", [names])
	var o := await _recv("loot", 30.0)
	_check(o.size() > 0 and str(o[0]) != names, "两边掉的不是同一份")


# ---------------------------------------------------------------- 活动首领 · 金门大桥渊瞳

func _event_sf() -> void:
	var dir: Node = lv.get_node_or_null("SfBoss")
	if dir == null:
		_check(false, "没有 Boss 导演")
		return
	var ev: Node = dir.get("event")
	ev.set("_roll", 1.0e9)
	var deck: Node = dir.get("deck")
	var spot: Vector3 = deck.call("at", 1440.0, 8.0 if role == "host" else 3.0)
	await _secs(6.0)
	_put(spot)
	await _secs(2.0)
	if role == "host":
		ev.call("trigger", 10.0)
	var okw := await _until(func() -> bool: return int(ev.get("phase")) == 1, 15.0)
	await _secs(1.5)
	_send("left", [float(ev.call("left"))])
	var ol := await _recv("left", 15.0)
	_check(okw and ol.size() > 0 and absf(float(ol[0]) - float(ev.call("left"))) < 2.0, "同一条倒计时：我 %.1f 秒、对方 %s 秒" % [float(ev.call("left")), str(ol[0]) if ol.size() > 0 else "?"])
	_check(await _until(func() -> bool: return int(dir.get("state")) == 2, 50.0), "开打")
	var boss: Node = dir.get("boss")
	if boss == null or not is_instance_valid(boss):
		return
	_check(bool(boss.get("puppet")) == (role == "join"), "Boss 是%s" % ("镜像" if role == "join" else "真身"))
	_put(spot)
	await _secs(2.0)
	if role == "join":
		for i in 4:
			boss.call("part_hit", (boss.get("parts") as Dictionary)["core"], {"dmg": 300.0}, player)
			await _secs(0.2)
		_check(float(boss.get("my_dmg")) > 0.0, "打镜像出了伤害 %.0f" % float(boss.get("my_dmg")))
		_send("hit")
		await _recv("dead", 30.0)
		await _secs(3.0)
		_check(dir.get("boss") == boss and is_instance_valid(boss) and int(dir.get("state")) == 2, "房主倒下 3 秒后，我这边还在跟它打")
		_send("still")
	else:
		var h0 := float(boss.get("hp"))
		await _recv("hit", 30.0)
		await _secs(1.0)
		_check(float(boss.get("hp")) < h0, "加入方的伤害结算到真身（%.0f → %.0f）" % [h0, float(boss.get("hp"))])
		deck.call("break_cells", deck.call("cells_in", 1400.0, 8.0, 18.0), 0.2, 2.0)
		(player.get("melee") as Node).set("hp", 0.5)
		for i in 20:
			if bool(player.get("dead")):
				break
			dir.call("hit_player", {"dmg": 60.0, "heavy": true, "kb": 10.0}, player.global_position + Vector3.UP * 5.0)
			await _secs(0.2)
		_check(bool(player.get("dead")), "房主倒下")
		_send("dead")
		await _recv("still", 30.0)
		_check(int(dir.get("state")) == 2 and is_instance_valid(boss) and bool(boss.call("alive")), "我倒下后真身没退场")
		_check(await _until(func() -> bool: return not bool(player.get("dead")), 20.0), "我在出生点再起")
		_put(spot)
		await _secs(1.5)
		_check(bool(dir.get("engaged")), "走回断口又接上战斗")
		boss.call("_die")
	_check(await _until(func() -> bool: return int(dir.get("wins")) == 1, 60.0), "一起打赢")
	var sr: Node = lv.get_node("SfRaid")
	await _until(func() -> bool: return int(sr.get("boss_drops")) > 0, 20.0)
	await _secs(1.0)
	_check(not bool(deck.get("armed")) and not bool(dir.get("restoring")), "桥复原了")
	var r := _drops(lv.get("raid"), deck.call("at", 1386.0, 10.0))
	_check(int(sr.get("boss_drops")) >= 10 and int(r[1]) == 0, "我这份遗藏 %d 件、进共享表 %d 件" % [int(sr.get("boss_drops")), int(r[1])])
	_check(int(ev.get("phase")) == 3, "活动进冷却")
	_send("loot", [r[2]])
	var o := await _recv("loot", 30.0)
	_check(o.size() > 0 and str(o[0]) != str(r[2]), "两边掉的不是同一份")
