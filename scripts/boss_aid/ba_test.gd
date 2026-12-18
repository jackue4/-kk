extends Node
## Boss 助战的自检入口（BA-01）：scripts/boss_aid/aid_test.tscn = 主场景 + 这个节点。
##   `... -- --max-lv --aid-lair[=第几处] --aid-probe=60`      进旧金山、站到一处巢穴首领跟前动手，看叫不叫得来人（数据由 ba_probe 打印）
##   `... -- --max-lv --aid-lan=host` + 另一个进程 `--aid-lan=join`   双开（不同队）：镜像名单 / 位置对不对得上 → Boss 战里互相打不着 → 打赢后 10 秒恢复 →
##       再开一场、房主回主城，加入方接手算 AI。打印 [aid-lan] 后退出
##   `... -- --max-lv --aid-city --aid-probe=60`   单人涩谷（自己一个端口，不会撞进别的会话的测试世界）
##   `... -- --aid-brawl`     斗法场回归：助战 AI 和斗法场共用基类，直接换场进去看 20 秒有没有照常打
## 故意不写 class_name。

const Truce := preload("res://scripts/boss_aid/ba_truce.gd")
const Aid := preload("res://scripts/boss_aid/ba_aid.gd")

var m: Node
var net: Node
var dir: Node
var role := ""
var fails := 0
var _in := {}
var _base := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("[aid-lan] %s %s %s" % [role, "√" if ok else "× 不通过", what])


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _until(c: Callable, secs: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(secs * 1000.0):
		if bool(c.call()):
			return true
		await get_tree().process_frame
	return false


func _recv(tag: String, secs: float) -> Array:
	await _until(func() -> bool: return _in.has(tag), secs)
	var a: Array = _in.get(tag, [])
	_in.erase(tag)
	return a


func _send(tag: String, d: Array) -> void:
	net.call("send_ext", tag, d, true, 0)


func _run() -> void:
	m = get_parent()
	var t := 0.0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.2 and not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null:
			break
	var lair := -1
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--aid-lan="):
			role = a.get_slice("=", 1)
		elif a.begins_with("--aid-lair"):
			lair = int(a.get_slice("=", 1)) if "=" in a else 0
	if OS.get_cmdline_user_args().has("--aid-brawl"):
		await _brawl()
	elif OS.get_cmdline_user_args().has("--aid-city"):
		await _city()
	elif role != "":
		await _lan()
	elif lair >= 0:
		await _lair(lair)


func _put(p: Vector3) -> void:
	var pl: Player = m.get("player")
	var lv: Node = m.get("level")
	p.y = float(lv.call("floor_at", p.x, p.z, p.y + 2.0)) + 0.1
	pl.global_position = p
	pl.velocity = Vector3.ZERO


# ---------------------------------------------------------------- 涩谷单人

func _city() -> void:
	net = m.get("net")
	net.set("port_off", 341)
	await m.call("_enter_level", "city")
	await _until(func() -> bool: return not bool(m.get("_switching")) and m.get("level") != null, 60.0)
	dir = (m.get("level") as Node).get_node_or_null("CityBoss")
	var ev: Variant = dir.get("event")
	if ev != null and is_instance_valid(ev):
		(ev as Node).set_process(false)
	dir.set("auto", false)
	_put((dir.get("center") as Vector3) + Vector3(40.0, 0.0, 34.0))
	await _wait(1.0)
	dir.call("start")


# ---------------------------------------------------------------- 巢穴首领

func _lair(i: int) -> void:
	m.call("enter_from_sky", "sfgate")
	await _until(func() -> bool: return not bool(m.get("_switching")) and m.get("level") != null and (m.get("level") as Node).get("raid") != null, 60.0)
	var rm: Node = (m.get("level") as Node).get("raid")
	await _wait(2.0)
	var bs: Array = rm.get("_bosses")
	if bs.is_empty():
		print("[aid-lair] 这张图没有巢穴首领")
		get_tree().quit(1)
		return
	var b: Dictionary = bs[i % bs.size()]
	_put((b["pos"] as Vector3) + Vector3(0.0, 0.0, 14.0))
	var ok := await _until(func() -> bool: return b["node"] != null and is_instance_valid(b["node"]), 15.0)
	print("[aid-lair] 首领 %s 刷出来=%s" % [str(b["name"]), ok])
	if not ok:
		get_tree().quit(1)
		return
	await _wait(1.0)
	(m.get("level") as Node).get("cam").set("yaw", 0.0)
	(b["node"] as Node).call("alert")
	var came := await _until(func() -> bool: return Aid.busy(), 8.0)
	print("[aid-lair] 动手后叫人=%s key=%s" % [came, str(Aid.cur.get("key")) if came else "-"])
	var cam: Node3D = (m.get("level") as Node).get("cam")
	for i2 in 8:      # 机位离主角多远：开 / 关 AI（--no-aid）各跑一遍比
		await _wait(3.0)
		var cp := get_viewport().get_camera_3d().global_position
		print("[aid-lair] 镜头离主角 %.1f 米 锁着 %s" % [cp.distance_to((m.get("player") as Node3D).global_position), str(cam.get("lock_zoom"))])
	if not came:
		get_tree().quit(1)


# ---------------------------------------------------------------- 斗法场回归（助战 AI 和它共用基类）：不走主城的门，直接换场进去看 20 秒

func _brawl() -> void:
	m.call("brawl_prebuild")
	m.call("brawl_rush")
	await m.call("brawl_swap_in", Label.new())      # 光幕上的字（载入进度写在上面），这里用不着看
	await _wait(20.0)
	var lv: Node = m.get("level")
	var d: Node = lv.get("director") if lv != null else null
	var fs: Array = d.get("fighters") if d != null else []
	var modes := {}
	var hurt := 0
	for f: Node3D in fs:
		modes[int(f.get("mode"))] = int(modes.get(int(f.get("mode")), 0)) + 1
		hurt += 1 if float(f.get("hp")) < 99.0 else 0
	print("[aid-brawl] 斗法场 AI %d 人，各状态 %s，掉过血的 %d 人，目标组里有主角的敌人 %d 个" % [fs.size(), str(modes), hurt, get_tree().get_nodes_in_group("air_foes").size()])
	get_tree().quit(0 if fs.size() > 0 and hurt > 0 else 1)


# ---------------------------------------------------------------- 双开

func _squad() -> Node:
	return Aid.cur if Aid.busy() else null


func _remote() -> Node3D:
	for r: Variant in (net.get("remotes") as Dictionary).values():
		if is_instance_valid(r):
			return r
	return null


func _lan() -> void:
	net = m.get("net")
	net.set("port_off", 340)      # 自己一个端口：别的会话的双开自检都挤在 +100 上，会进到同一个世界里
	net.set("my_name", "房主甲" if role == "host" else "加入乙")
	var ui: Node = m.get("level_ui")
	if role == "join":      # 听到房主那份世界再进（先进会变成自己一个人的世界，之后就不试了）
		net.call("start_discovery")
		await _until(func() -> bool: return not (net.get("rooms") as Dictionary).is_empty(), 100.0)
		net.call("stop_discovery")
		await _wait(1.0)
	for attempt in (1 if role == "host" else 6):
		ui.set("team_size", 1)      # 一人一队：是对手
		ui.set("mode", role)
		ui.set("join_ip", "127.0.0.1")
		await m.call("_enter_level", "city")
		while bool(m.get("_switching")):
			await get_tree().process_frame
		if m.get("level") != null and bool(net.get("active")):
			break
		await _wait(4.0)
	net.connect("ext_msg", func(_f: int, tag: String, d: Array) -> void:
		if tag.begins_with("at_"):
			_in[tag] = d)
	dir = (m.get("level") as Node).get_node_or_null("CityBoss")
	_check(dir != null and bool(net.get("active")), "进了联机的涩谷")
	if dir == null:
		get_tree().quit(1)
		return
	var ev: Variant = dir.get("event")
	if ev != null and is_instance_valid(ev) and role == "host":
		(ev as Node).set_process(false)
	dir.set("auto", false)
	_check(await _until(func() -> bool: return _remote() != null, 60.0), "看见对方")
	var c: Vector3 = dir.get("center")
	_put(c + (Vector3(40.0, 0.0, 34.0) if role == "host" else Vector3(46.0, 0.0, 30.0)))
	await _wait(2.0)
	if role == "host":
		await _host()
	else:
		await _join()
	print("[aid-lan] %s %s" % [role, "通过" if fails == 0 else "%d 项不通过" % fails])
	await _wait(1.0)
	get_tree().quit(1 if fails > 0 else 0)


func _heal() -> void:
	(m.get("player") as Player).melee.hp = 100.0


func _process(_dt: float) -> void:
	if role != "" and m != null and dir != null and not OS.get_cmdline_user_args().has("--aid-no-heal"):
		var pl: Player = m.get("player")
		if pl != null and not pl.dead and not _in.has("hold_hp"):
			pl.melee.hp = 100.0


## 打对方一下：正门（木偶的 _send）+ 绕过发送这头的闸直接塞一个命中包（老客户端 / 作弊的会这样），看对面拦不拦
func _punch() -> Array:
	var r := _remote()
	var info := {"dmg": 6.0, "dir": Vector3.RIGHT, "kb": 2.0}
	var res := int(r.call("_send", info))
	net.call("rpc_id", int(r.get("peer_id")), "_hit", 6.0, Vector3.RIGHT, 2.0, false, "", false, {})
	return [res, r.is_in_group("air_foes"), bool(r.call("is_hostile"))]


func _host() -> void:
	_send("at_ready", [])
	await _recv("at_ready", 30.0)
	await _until(func() -> bool: return not bool(_remote().call("protected")), 10.0)      # 刚落地的保护过了再试
	var pre := _punch()
	_check(int(pre[0]) == 0 and bool(pre[1]), "没在打 Boss：打得着对方（返回 %d、在目标组 %s）" % [int(pre[0]), str(pre[1])])
	_send("at_pre", [])
	await _wait(1.0)
	dir.call("start")
	_check(await _until(func() -> bool: return _squad() != null and int(_squad().call("alive_count")) >= 10, 120.0), "AI 到了至少 10 人")
	var s := _squad()
	_check(not bool(s.get("puppet")), "房主这边是真身")
	await _wait(1.0)
	var names: Array = []
	var pos: Array = []
	for f: Node3D in s.get("fighters"):
		names.append("%s/%s" % [str(f.get("display_name")), str(f.get("inh"))])
		pos.append(f.get("sp"))
	_send("at_roster", [names, pos])
	var p := _punch()
	_check(int(p[0]) == -1 and not bool(p[1]) and not bool(p[2]), "Boss 战里：打不着（返回 %d、在目标组 %s、敌对 %s）" % [int(p[0]), str(p[1]), str(p[2])])
	_send("at_punched", [])
	await _wait(14.0)
	(dir.get("boss") as Node).call("_die")
	_check(await _until(func() -> bool: return int(dir.get("state")) >= 3 and s.get("ended") == true, 60.0), "Boss 倒下，算打赢")
	var t0 := Time.get_ticks_msec()
	await _wait(5.0)
	var p2 := _punch()
	_check(int(p2[0]) == -1, "打赢后 5 秒：还打不着（剩 %.1f 秒）" % Truce.left())
	# 画面卡住的那一段不能算在休战头上：记下最后一次看到「还在休战」和第一次看到「到点了」各是几时，10 秒该落在两者之间
	var seen := 0.0
	var gap := 0.0
	var took := 0.0
	while true:
		var now := float(Time.get_ticks_msec() - t0) * 0.001
		gap = maxf(gap, now - seen) if seen > 0.0 else 0.0
		if not Truce.active():
			took = now
			break
		seen = now
		if now > 40.0:
			break
		await get_tree().process_frame
	print("[aid-lan] host 最后还在休战 %.2f 秒，第一次看到到点 %.2f 秒，这段最长一帧 %.2f 秒" % [seen, took, gap])
	_check(took > 9.5 and seen < 10.3, "从打赢到能打：%.1f 秒（到点那一刻画面没卡住的话就是 10 秒）" % took)
	await _wait(1.2)
	_send("at_free", [])
	await _wait(0.3)
	var p3 := _punch()
	_check(int(p3[0]) == 0 and bool(p3[1]), "之后打得着（返回 %d）" % int(p3[0]))
	await _wait(4.0)
	# 换人接手
	var b: Variant = dir.get("boss")
	if b != null and is_instance_valid(b):
		(b as Node).queue_free()
	dir.set("boss", null)
	dir.set("state", 0)
	_send("at_again", [])
	await _wait(1.0)
	_put((dir.get("center") as Vector3) + Vector3(40.0, 0.0, 34.0))
	dir.call("start")
	_check(await _until(func() -> bool: return _squad() != null and int(_squad().call("alive_count")) >= 10, 120.0), "再开一场，AI 又到齐")
	_send("at_bye", [])
	await _wait(1.0)
	m.call("_return_to_hall")
	await _wait(10.0)


func _join() -> void:
	_send("at_ready", [])
	await _recv("at_ready", 60.0)
	_send("at_ready", [])
	await _recv("at_pre", 30.0)
	await _wait(0.5)      # 开打前那一下先落地
	var in0 := int(Truce.stat["in"])      # 名单和硬塞的包是同一帧到的，得在这之前记数
	var r := await _recv("at_roster", 160.0)
	var s := _squad()
	_check(s != null and bool(s.get("puppet")), "这边是镜像")
	if s == null or r.size() < 2:
		return
	var names: Array = []
	var far := 0.0
	var fs: Array = s.get("fighters")
	for i in fs.size():
		names.append("%s/%s" % [str(fs[i].get("display_name")), str(fs[i].get("inh"))])
		if i < (r[1] as Array).size():
			far += (s.call("_near", (r[1] as Array)[i]) as Vector3).distance_to(fs[i].get("sp"))
	_check(names == r[0], "名单、传承和房主一样（%d 人）" % names.size())
	_check(far / maxf(float(fs.size()), 1.0) < 9.0, "位置对得上：平均差 %.1f 米（人都在飞，一拍就是几米）" % (far / maxf(float(fs.size()), 1.0)))
	await _recv("at_punched", 10.0)
	await _wait(0.6)
	_check(int(Truce.stat["in"]) > in0, "对方硬塞的命中包被这边拦下（%d 个）" % (int(Truce.stat["in"]) - in0))
	await _wait(3.0)
	print("[aid-lan] join 镜像里出招 %d 次" % int((s.get("stat") as Dictionary).get("casts", 0)))
	_check(int((s.get("stat") as Dictionary).get("casts", 0)) > 10, "镜像照着出招")
	await _recv("at_free", 140.0)
	_check(not Truce.active(), "这边也休战到点了")
	var in1 := int(Truce.stat["in"])
	_in["hold_hp"] = []
	(m.get("player") as Player).melee.hp = 100.0
	await _wait(1.5)
	_check(int(Truce.stat["in"]) == in1 and (m.get("player") as Player).melee.hp < 100.0, "到点后挨得着（血 %.0f）" % (m.get("player") as Player).melee.hp)
	_in.erase("hold_hp")
	await _recv("at_again", 60.0)
	var b: Variant = dir.get("boss")
	if b != null and is_instance_valid(b):
		(b as Node).queue_free()
	dir.set("boss", null)
	dir.set("state", 0)
	_put((dir.get("center") as Vector3) + Vector3(46.0, 0.0, 30.0))
	await _recv("at_bye", 140.0)
	s = _squad()
	var before: Array = []
	if s != null:
		for f: Node3D in s.get("fighters"):
			before.append(str(f.get("display_name")))
	_check(await _until(func() -> bool: return _squad() != null and not bool(_squad().get("puppet")), 15.0), "房主走了，这边接手算")
	await _wait(4.0)
	s = _squad()
	var after: Array = []
	if s != null:
		for f: Node3D in s.get("fighters"):
			after.append(str(f.get("display_name")))
	_check(before == after and before.size() >= 10, "还是那 %d 个人" % after.size())
	var tk := Time.get_ticks_msec()
	await _until(func() -> bool: return _squad() != null and float(_squad().get("dealt")) > 0.002, 25.0)
	print("[aid-lan] join 接手 4 秒后再过 %.1f 秒看到新伤害" % (float(Time.get_ticks_msec() - tk) * 0.001))
	_check(s != null and float(s.get("dealt")) > 0.0, "接手后继续打 Boss（%.2f%%）" % ((float(s.get("dealt")) if s != null else 0.0) * 100.0))
