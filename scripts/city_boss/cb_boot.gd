extends Node
## 涩谷 Boss 战的试玩 / 自检入口：scripts/city_boss/boss_test.tscn（= 主场景 + 这个节点）。**不改 main.gd 的启动流程**：
## 正常开机到主城后，这里调 main._enter_level("city") 走正式入口进涩谷（导演由 main 的钩子挂上，6 秒后开打）。
##   `Godot --path . res://scripts/city_boss/boss_test.tscn -- --max-lv`            直接进涩谷打 Boss（大乘 99 的测试存档）
##   `... -- --max-lv --inherit-max --cb-now`                                        试玩直召（2026-12-11）：进图就把人放到路口、立刻召唤 Boss（不等随机降临活动），
##       所有可玩传承满级满觉醒（本命用 --inherit-max / --inherit-grant 定），打赢 / 倒下后 Boss 自动再来；
##       Boss 血量换到主角境界那一档（正式档是新手血量，满级几秒就打死），要正式血量写 `--cb-now=real`
##   `... -- --max-lv --cb-test[=all|die|moves]`                                     自检（cb_selftest.gd），拍 _shots/preview/cb_*.jpg、打印 [cb-test] 后退出
##   `... -- --max-lv --cb-lan=host` + `... -- --max-lv --cb-lan=join`              联机双开自检（cb_lan_test.gd），打印 [cb-lan] 后退出
##   `... -- --max-lv --cb-restore-test [--tag=名]`                                 打完场景复原自检（cb_restore_test.gd），打印 [cb-restore] 后退出
## 故意不写 class_name。

const BkDir := preload("res://scripts/boss_kit/bk_director.gd")

var m: Node


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	m = get_parent()
	var t := 0.0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > 1.2 and not bool(m.get("_switching")) and m.get("level") == null and m.get("player") != null and m.get("level_ui") != null:
			break
	var lan := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cb-lan="):
			lan = a.get_slice("=", 1)
	if lan == "host" or lan == "join":
		await _lan_enter(lan)
		return
	var now := ""
	for a: String in OS.get_cmdline_user_args():
		if a == "--cb-now" or a.begins_with("--cb-now="):
			now = a.get_slice("=", 1) if "=" in a else "full"
	if now != "":
		_max_inherits()
	# 自检 / 直召试玩按 --profile-tag 各用一套端口：都挤在测试端口 +100 上会串进别的会话正在打的那一局（2026-12-16 又踩到）。
	# 同一个标签的两个窗口照样能碰到一起
	var tag := "city_boss"
	var alone := now != ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--profile-tag="):
			tag = a.get_slice("=", 1)
		elif a == "--cb-test" or a.begins_with("--cb-test="):
			alone = true
	if alone and m.get("net") != null:
		(m.get("net") as Node).set("port_off", 400 + absi(tag.hash()) % 400 * 2)      # 每套占两个号（房间 / 发现）
	m.call("_enter_level", "city")
	if OS.get_cmdline_user_args().has("--cb-restore-test"):
		var tn: Node = (load("res://scripts/city_boss/cb_restore_test.gd") as GDScript).new()
		tn.set("m", m)
		add_child(tn)
		return
	if now != "":
		await _summon(now == "real")


## 试玩直召：可玩的传承全部满级满觉醒（只给，不动本命——本命由 --inherit-max / --inherit-grant 定）
func _max_inherits() -> void:
	var defs: GDScript = load("res://scripts/inherit/inherit_defs.gd")
	var store: GDScript = load("res://scripts/inherit/inherit_store.gd")
	var n := 0
	for id: String in defs.call("ids"):
		if bool(defs.call("playable", id)):
			store.call("grant", id, int(defs.get_script_constant_map()["MAX_LV"]), 4, false, 99)
			n += 1
	var b := str(store.call("bound_id"))
	print("[cb-now] %d 枚可玩传承满级满觉醒 · 本命 %s Lv%d 觉醒 %d/4" % [n, b, int(store.call("lv", b)), int(store.call("aw", b))])


## 试玩直召：等进图完 → 人放到路口、面朝路口中心 → 撤掉随机降临活动 → 马上开打；之后一直看着：
## 打赢 8 秒后再来一只，倒下再起后送回路口（出生点在七百米外的外城），Boss 由导演的 retry 自己再来
func _summon(real_hp: bool) -> void:
	var dir: Node = null
	var t := 0.0
	while t < 120.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var lvl0: Node = m.get("level")
		if lvl0 != null and not bool(m.get("_switching")):
			dir = lvl0.get_node_or_null("CityBoss")
			if dir != null:
				break
	if dir == null:
		push_error("[cb-now] 没等到涩谷的 Boss 导演")
		return
	var ev: Variant = dir.get("event")
	if ev != null and is_instance_valid(ev):
		dir.set("event", null)
		(ev as Node).queue_free()
	dir.set("wake_delay", 1.0)
	_to_crossing(dir)
	await get_tree().create_timer(0.6).timeout
	dir.call("start")
	var last: Node = null        # 已经换过血量的那一只
	var was_dead := false
	var won := 0.0
	while is_instance_valid(dir) and dir.is_inside_tree():
		var b: Variant = dir.get("boss")
		if b != null and is_instance_valid(b) and b != last:
			last = b
			if not real_hp:
				_hp_to_realm(b as Node, dir)
		# 倒下再起（搜打撤的陨落 / 导演的 player_died 都把人放到外城出生点）：一站起来就送回路口
		var pl: Variant = dir.get("player")
		if pl != null and is_instance_valid(pl):
			if bool((pl as Node).get("dead")) or bool(dir.get("_reviving")):
				was_dead = true
			elif was_dead:
				was_dead = false
				_to_crossing(dir)
		# 打赢后导演停在 D.OUT、不会自己再来：这里收掉尸体、退回 WAIT
		if int(dir.get("state")) == BkDir.D.OUT:
			won += get_process_delta_time()
			if won > 3.0:
				won = 0.0
				if b != null and is_instance_valid(b):
					(b as Node).queue_free()
				dir.set("boss", null)
				dir.set("_st", 0.0)
				dir.set("state", BkDir.D.WAIT)
		else:
			won = 0.0
		await get_tree().process_frame


func _to_crossing(dir: Node) -> void:
	var lvl: Node = dir.get("level")
	var pl: Node3D = dir.get("player")
	if lvl == null or pl == null:
		return
	(load("res://scripts/city_boss/cb_selftest.gd") as GDScript).call("to_crossing", lvl, pl)
	var cam: Node = dir.get("cam")
	if cam != null:
		cam.set("yaw", atan2(pl.global_position.x, pl.global_position.z))      # 面朝路口中心


## Boss 血量从新手档（cb_boss.TIER_REALM × HP_K）换到主角境界那一档，部位自己的血一起乘
func _hp_to_realm(b: Node, dir: Node) -> void:
	var cs: GDScript = load("res://scripts/combat_stats.gd")
	var pl: Node = dir.get("player")
	var old := float(b.get("max_hp"))
	var want := float(b.get("hp_base")) * float(cs.call("boss_k", int(pl.get("realm_idx"))))
	var k := want / maxf(old, 1.0)
	b.set("max_hp", want)
	b.set("hp", want)
	for p: Node in (b.get("parts") as Dictionary).values():
		p.set("own_max", float(p.get("own_max")) * k)
		p.set("own_hp", float(p.get("own_max")))
	print("[cb-now] Boss 血量 %d → %d（×%.1f，主角境界 %d 档）" % [int(old), int(want), k, int(pl.get("realm_idx"))])


## 联机双开自检（2026-12-10）：`-- --max-lv --cb-lan=host` + 另一个进程 `-- --max-lv --cb-lan=join`（同一台机器、测试端口 +100）。
## 房主建房进涩谷、加入方晚 8 秒连 127.0.0.1 进同一间房，然后两边挂 cb_lan_test.gd 照剧本走
func _lan_enter(role: String) -> void:
	var net: Node = m.get("net")
	net.set("my_name", "房主甲" if role == "host" else "加入乙")
	net.set("port_off", 360)      # 自己一套端口：别的会话的自检都挤在 +100 上，会串进同一间房（2026-12-15 踩到）
	var ui: Node = m.get("level_ui")
	if role == "join":
		await get_tree().create_timer(8.0).timeout
	for attempt in (1 if role == "host" else 5):
		ui.set("team_size", 2)
		ui.set("mode", role)
		ui.set("join_ip", "127.0.0.1")
		await m.call("_enter_level", "city")
		while bool(m.get("_switching")):
			await get_tree().process_frame
		if m.get("level") != null and bool(net.get("active")):
			break
		print("[cb-lan] %s 第 %d 次没进去，4 秒后再试" % [role, attempt + 1])
		await get_tree().create_timer(4.0).timeout
	var tn: Node = (load("res://scripts/city_boss/cb_lan_test.gd") as GDScript).new()
	tn.set("m", m)
	tn.set("role", role)
	add_child(tn)
