extends Node
## 涩谷联机双开自检（2026-12-10）：`boss_test.tscn -- --max-lv --cb-lan=host` + 另一个进程 `boss_test.tscn -- --max-lv --cb-lan=join`
## （同一台机器、测试端口 +100，cb_boot.gd 负责建房 / 入房，然后挂这个）。两边用 net 的通用小消息「cbt_*」对剧本：
##   1 两人进同一间涩谷房、互相看见，权威是房主；
##   2 搜点每人一份：房主搜过的点，加入方那边没被标成已搜、自己还能搜出东西；
##   3 Boss 活动时间线：房主触发预警，加入方同一条倒计时（差 < 1.6 秒）；
##   4 开打同步：加入方的 Boss 是镜像、房主的是真身；
##   5 加入方打镜像 → 房主那边掉同样的血；
##   6 房主那边出的招，加入方照出（招数对得上）；
##   7 目标跟最近的人：加入方走近、房主走远 → Boss 改盯加入方（两边的 target_id 一样）；
##   8 转阶段同步；9 击破同步、两边各爆一份遗藏；
##   10 再开一场后房主离开房间 → 加入方的镜像转真身、接着打。
## 两边都每帧把主角血加满（别让搜打撤的陨落规则打断剧本）。打印 [cb-lan] 后退出。故意不写 class_name。

var m: Node = null
var role := ""

var net: Node
var lv: Node
var dir: Node
var bn: Node
var raid: Node
var search: Node
var player: Node3D
var fails: Array = []
var inbox: Array = []
var _heal := true


func _ready() -> void:
	_run.call_deferred()


func _process(_dt: float) -> void:
	if _heal and player != null and is_instance_valid(player):
		var me: Variant = player.get("melee")
		if me != null and not bool(player.get("dead")):
			(me as Node).set("hp", 100.0)


func _check(ok: bool, what: String) -> void:
	print("[cb-lan] %s %s %s" % [role, "OK  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)


func _wait(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if bool(cond.call()):
			return true
		await _wait(0.1)
		t += 0.1
	return bool(cond.call())


func _on_msg(_from: int, tag: String, data: Array) -> void:
	if tag.begins_with("cbt"):
		inbox.append([tag, data])


func _send(tag: String, data: Array) -> void:
	net.call("send_ext", tag, data, true, 0)


func _recv(tag: String, secs: float) -> Array:
	var t := 0.0
	while t < secs:
		for i in inbox.size():
			if str(inbox[i][0]) == tag:
				var d: Array = inbox[i][1]
				inbox.remove_at(i)
				return d
		await _wait(0.1)
		t += 0.1
	print("[cb-lan] %s 等 %s 超时" % [role, tag])
	return []


func _put(p: Vector3) -> void:
	var g := float(lv.call("ground", p.x, p.z))
	player.global_position = Vector3(p.x, float(lv.call("floor_at", p.x, p.z, g + 1.0)) + 0.05, p.z)
	player.set("velocity", Vector3.ZERO)


func _boss() -> Node3D:
	var b: Variant = dir.get("boss")
	return b as Node3D if b != null and is_instance_valid(b) else null


func _pickups_near(c: Vector3, r: float) -> int:
	var n := 0
	for pk: Variant in raid.get("_pickups"):
		if is_instance_valid(pk) and Vector2((pk as Node3D).global_position.x - c.x, (pk as Node3D).global_position.z - c.z).length() < r:
			n += 1
	return n


func _search(site: Dictionary) -> bool:
	var sp: Vector3 = site["pos"]
	var t := 0.0
	while not bool(site["done"]) and t < 14.0:
		player.global_position = Vector3(sp.x + 0.8, float(lv.call("floor_at", sp.x + 0.8, sp.z, sp.y + 1.0)) + 0.05, sp.z)
		player.set("velocity", Vector3.ZERO)
		await _wait(0.2)
		t += 0.2
	await _wait(1.5)
	return bool(site["done"])


func _moves(b: Node3D) -> int:
	var n := 0
	var st: Dictionary = b.get("stat")
	for k: String in st:
		if k != "hits" and k != "blocked":
			n += int(st[k])
	return n


func _run() -> void:
	net = m.get("net")
	lv = m.get("level")
	player = m.get("player")
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	raid = lv.get("raid") if lv != null else null
	dir = lv.get_node_or_null("CityBoss") if lv != null else null
	if lv == null or raid == null or dir == null or not bool(net.get("active")):
		_check(false, "进涩谷联机房（关卡 %s 搜打撤 %s 导演 %s 联机 %s）" % [lv != null, raid != null, dir != null, net.get("active")])
		_end()
		return
	bn = dir.get("bn")
	search = raid.get("search")
	net.connect("ext_msg", _on_msg)
	var ev: Node = dir.get("event")
	ev.set("_roll", 1.0e9)            # 自检自己触发活动，别随机掷中打乱剧本
	print("[cb-lan] %s 进图：我是 %d，房里 %d 人，图 %s" % [role, int(net.get("my_id")), (net.get("players") as Dictionary).size(), str(net.get("map_id"))])
	var seen := await _until(func() -> bool: return (net.get("remotes") as Dictionary).size() >= 1, 60.0)
	_check(seen, "看见对方的木偶（remotes %d）" % (net.get("remotes") as Dictionary).size())
	if not seen:
		_end()
		return
	_check(bool(bn.call("is_auth")) == (role == "host"), "权威是房主（我 %d、权威 %d）" % [int(net.get("my_id")), int(bn.call("auth_id"))])
	if role == "host":
		await _host(ev)
	else:
		await _join(ev)
	_end()


# ---------------------------------------------------------------- 房主

func _host(ev: Node) -> void:
	# 加入方进完图、接上消息才开始：木偶先出现、图后进完，涩谷扩建后（2026-12-16）第一条消息会发在它开始听之前，后面全错位
	await _recv("cbt_ready", 90.0)
	await _wait(3.0)
	# 2 搜点每人一份
	var site: Dictionary = {}
	for s: Dictionary in search.get("sites"):
		if str(s["kind"]) == "jar":
			site = s
			break
	var ok := await _search(site)
	_check(ok, "房主搜完 %d 号搜点" % int(site["id"]))
	_send("cbt_site", [int(site["id"])])
	var r := await _recv("cbt_site_ok", 40.0)
	_check(r.size() >= 3 and int(r[0]) == 0 and int(r[1]) == 1 and int(r[2]) > 0,
			"搜点每人一份：加入方那边没被标成已搜（%s）、自己搜出 %s 件" % [str(r[0]) if r.size() > 0 else "?", str(r[2]) if r.size() > 2 else "?"])
	# 3 活动时间线
	_put(Vector3(30.0, 0.0, 40.0))
	_send("cbt_go", [])
	await _wait(3.0)
	ev.call("trigger", 8.0)
	var w := await _recv("cbt_warn", 8.0)
	var lft := float(ev.call("left"))
	_check(w.size() >= 1 and absf(float(w[0]) - lft) < 1.6, "活动预警同步：房主还剩 %.1f 秒、加入方报 %s 秒" % [lft, str(w[0]) if w.size() > 0 else "?"])
	# 4 开打同步
	var fought := await _until(func() -> bool: return int(dir.get("state")) == 2, 30.0)
	var boss := _boss()
	_check(fought and boss != null and not bool(boss.get("puppet")), "房主这边开打、Boss 是真身")
	var f := await _recv("cbt_fight", 12.0)
	_check(f.size() >= 1 and int(f[0]) == 1, "加入方的 Boss 是镜像")
	if boss == null:
		return
	# 5 伤害同步
	await _wait(1.0)
	var hp0 := float(boss.get("hp"))
	_send("cbt_hit", [])
	var h := await _recv("cbt_hit_done", 10.0)
	await _wait(1.2)
	var drop := hp0 - float(boss.get("hp"))
	_check(h.size() >= 1 and float(h[0]) > 0.0 and drop >= float(h[0]) * 0.8 - 1.0,
			"加入方打镜像 %s → 房主这边掉血 %.0f" % [str(h[0]) if h.size() > 0 else "?", drop])
	# 6 出招同步
	await _wait(14.0)
	var nh := _moves(boss)
	_send("cbt_stat", [nh])
	var s2 := await _recv("cbt_stat_r", 6.0)
	_check(s2.size() >= 1 and nh >= 2 and absi(int(s2[0]) - nh) <= 1, "出招同步：房主出了 %d 招、加入方照出 %s 招" % [nh, str(s2[0]) if s2.size() > 0 else "?"])
	# 7 目标跟最近的人
	var bp := boss.global_position
	_put(bp + Vector3(110.0, 0.0, 30.0))
	_send("cbt_close", [bp])
	var c := await _recv("cbt_close_r", 10.0)
	await _wait(0.5)
	var jid := -1
	for id: int in (net.get("players") as Dictionary).keys():
		if id != int(net.get("my_id")):
			jid = id
	_check(int(boss.get("target_id")) == jid and c.size() >= 1 and int(c[0]) == jid, "目标改盯走近的加入方（房主那边 %d、加入方那边 %s、加入方是 %d）" % [int(boss.get("target_id")), str(c[0]) if c.size() > 0 else "?", jid])
	# 8 转阶段同步
	var pa: Array = boss.get("phase_at")
	boss.call("net_damage", "", float(boss.get("hp")) - float(pa[0]) * float(boss.get("max_hp")) + 1.0, 0.0)
	await _wait(1.5)
	_send("cbt_phase", [])
	var ph := await _recv("cbt_phase_r", 6.0)
	_check(int(boss.get("phase")) == 1 and ph.size() >= 1 and int(ph[0]) == 1, "转阶段同步：房主 %d、加入方 %s" % [int(boss.get("phase")), str(ph[0]) if ph.size() > 0 else "?"])
	# 9 击破同步、各爆一份
	await _wait(3.5)
	_put(boss.global_position + Vector3(40.0, 0.0, 20.0))
	var c0 := boss.global_position
	var pk0 := _pickups_near(c0, 60.0)
	var w0 := int(dir.get("wins"))
	boss.call("_die")
	var won := await _until(func() -> bool: return int(dir.get("wins")) > w0, 10.0)
	await _wait(10.0)      # 2026-12-15 先演场景复原（boss_kit/bk_restore.gd），演完才爆遗藏
	var got := _pickups_near(c0, 60.0) - pk0
	_check(won and got >= 15, "房主：击破、爆了 %d 件遗藏" % got)
	var wr := await _recv("cbt_won", 15.0)
	_check(wr.size() >= 2 and int(wr[0]) > 0 and int(wr[1]) >= 15, "加入方：同时击破（wins %s）、自己也爆了 %s 件" % [str(wr[0]) if wr.size() > 0 else "?", str(wr[1]) if wr.size() > 1 else "?"])
	# 10 房主走了，加入方接手
	await _wait(3.0)
	_put(Vector3(30.0, 0.0, 40.0))
	dir.call("start")
	var f2 := await _recv("cbt_fight", 15.0)
	_check(f2.size() >= 1 and int(f2[0]) == 1, "再开一场：加入方又是镜像")
	await _wait(8.0)
	_send("cbt_bye", [])
	await _wait(1.0)
	print("[cb-lan] host 收发：%s" % str(bn.get("stat")))
	bn = null
	m.call("_return_to_hall")      # 回主城（房主回主城房间不散，名单上记「不在场」→ 加入方成了权威）
	print("[cb-lan] host 回主城（看加入方接手）")
	await _wait(6.0)


# ---------------------------------------------------------------- 加入方

func _join(ev: Node) -> void:
	_send("cbt_ready", [])
	# 2 搜点每人一份
	var sid := await _recv("cbt_site", 90.0)
	if sid.size() >= 1:
		var site: Dictionary = search.get("sites")[int(sid[0])]
		var was := bool(site["done"])
		var pk0 := _pickups_near(site["pos"], 12.0)
		var ok := await _search(site)
		var n := _pickups_near(site["pos"], 12.0) - pk0
		_check(not was and ok and n > 0, "房主搜过的 %d 号：我这边没被标成已搜、自己搜出 %d 件" % [int(sid[0]), n])
		_send("cbt_site_ok", [1 if was else 0, 1 if ok else 0, n])
	await _recv("cbt_go", 30.0)
	_put(Vector3(-30.0, 0.0, 35.0))
	# 3 活动时间线
	var okw := await _until(func() -> bool: return int(ev.get("phase")) == 1, 15.0)
	_send("cbt_warn", [float(ev.call("left"))])
	_check(okw, "收到权威掷的预警（倒计时 %.1f 秒）" % float(ev.call("left")))
	# 4 开打同步
	var fo := await _until(func() -> bool: return _boss() != null and (int(dir.get("state")) == 1 or int(dir.get("state")) == 2), 30.0)
	var boss := _boss()
	_send("cbt_fight", [1 if boss != null and bool(boss.get("puppet")) else 0])
	_check(fo and boss != null and bool(boss.get("puppet")), "开打同步：我这边的 Boss 是镜像")
	if boss == null:
		return
	# 5 伤害同步
	await _recv("cbt_hit", 20.0)
	var part: Node = null
	for p: Node in (boss.get("parts") as Dictionary).values():
		part = p
		break
	var d0 := float(boss.get("my_dmg"))
	for i in 3:
		boss.call("part_hit", part, {"dmg": 300.0}, player)
		await _wait(0.15)
	var eff := float(boss.get("my_dmg")) - d0
	_send("cbt_hit_done", [eff])
	_check(eff > 0.0, "打镜像出了伤害 %.0f（发给权威）" % eff)
	# 6 出招同步
	var st := await _recv("cbt_stat", 30.0)
	await _wait(0.3)
	var nj := _moves(boss)
	_send("cbt_stat_r", [nj])
	_check(st.size() >= 1 and absi(int(st[0]) - nj) <= 1, "照房主出招：房主 %s 招、我 %d 招" % [str(st[0]) if st.size() > 0 else "?", nj])
	# 7 目标
	var cl := await _recv("cbt_close", 20.0)
	if cl.size() >= 1:
		var bp: Vector3 = cl[0]
		_put(bp + Vector3(-26.0, 0.0, -10.0))
	await _wait(2.5)
	_send("cbt_close_r", [int(boss.get("target_id"))])
	_check(int(boss.get("target_id")) == int(net.get("my_id")), "Boss 改盯我（target_id %d）" % int(boss.get("target_id")))
	# 8 转阶段
	await _recv("cbt_phase", 15.0)
	_send("cbt_phase_r", [int(boss.get("phase"))])
	_check(int(boss.get("phase")) == 1, "转阶段同步（我这边阶段 %d）" % int(boss.get("phase")))
	# 9 击破
	var c0 := boss.global_position
	var pk1 := _pickups_near(c0, 60.0)
	var won := await _until(func() -> bool: return int(dir.get("wins")) > 0, 20.0)
	await _wait(10.0)      # 2026-12-15 先演场景复原（boss_kit/bk_restore.gd），演完才爆遗藏
	var got := _pickups_near(c0, 60.0) - pk1
	_send("cbt_won", [int(dir.get("wins")), got])
	_check(won and got >= 15, "击破同步、我这边也爆了 %d 件（打出过伤害 %.0f）" % [got, float(boss.get("my_dmg")) if is_instance_valid(boss) else -1.0])
	# 10 接手
	var f2 := await _until(func() -> bool:
		var b := _boss()
		return b != null and b != boss and (int(dir.get("state")) == 1 or int(dir.get("state")) == 2), 20.0)
	var b2 := _boss()
	_send("cbt_fight", [1 if b2 != null and bool(b2.get("puppet")) else 0])
	_check(f2 and b2 != null and bool(b2.get("puppet")), "第二场开打：我这边又是镜像")
	await _recv("cbt_bye", 30.0)
	var took := await _until(func() -> bool: return b2 != null and is_instance_valid(b2) and not bool(b2.get("puppet")), 12.0)
	_check(took, "房主走了：我这边的 Boss 转成真身（接手 %d 次）" % int((bn.get("stat") as Dictionary)["promote"]))
	if took:
		var n0 := _moves(b2)
		await _wait(10.0)
		_check(_moves(b2) > n0, "接手后 Boss 自己接着出招（%d → %d）" % [n0, _moves(b2)])


func _end() -> void:
	_heal = false
	if bn != null and is_instance_valid(bn):
		print("[cb-lan] %s 收发：%s" % [role, str(bn.get("stat"))])
	print("[cb-lan] %s 结果 %s" % [role, "全部通过" if fails.is_empty() else "失败 " + str(fails)])
	await _wait(1.0)
	get_tree().quit()
