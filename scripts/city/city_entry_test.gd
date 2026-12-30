extends "res://scripts/city/city_boot.gd"
## 涩谷正式入口自检（main.gd 自检表 `-- --city-entry [--touch] [--city-no-raid]`，正常主场景启动；网页版不能在命令行指定场景，也走这里）：
##   涩谷不卡境界 → 把人放到涩谷星球边上等空间跳跃进图 → 拍到达画面 →
##   挂着搜打撤：飞过 EXIT_Y 不会被送回主城（只能走传送阵 / 陨落离开），走到亮着的古传送阵读条撤离 → 结算页放完回主城；
##   `--city-no-raid`（没挂搜打撤）：飞过 EXIT_Y 就回主城。
##   打印 [city-entry] 各项、末行 RESULT 后退出；图在 _shots/preview/city_entry_*.jpg。加 `--city-loop` 顺便跑循环世界那套。
## 2026-12-11 从 city_boot.gd 的 _entry_test 拆出来：那份还是老规则（涩谷要元婴、飞高空回主城），涩谷 12-10 改成新手关 + 搜打撤以后过不了。
##   当时 city_boot.gd 别的会话占着，所以用继承只换掉 _entry_test，等主场景 / 拍照那些照用它的。
## 故意不写 class_name。

const EXIT_WAIT := 3.0          # 停在 EXIT_Y 上面这么久，看会不会被送走（老规则是当帧就走）
const GATE_WAIT := 25.0         # 古传送阵读条 6 秒，给足
const BACK_WAIT := 45.0         # 结算页动画 + 黑场

var _fails := 0


func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
	print("[city-entry] %s %s" % ["OK " if cond else "BAD", what])


func _entry_test() -> void:
	await _entry_steps()
	print("[city-entry] RESULT %s（%d 项不对）" % ["PASS" if _fails == 0 else "FAIL", _fails])


func _entry_steps() -> void:
	var player: Node3D = m.get("player")
	var hub: Node = m.get("hub")
	var cam: Node = m.get("cam")
	cam.set("capture_mouse", false)      # 自检别抓鼠标
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var P: GDScript = load("res://scripts/hub_planets.gd")
	var idx := int(P.call("index_of", "city"))
	var realm := int((load("res://scripts/raid_profile.gd") as GDScript).call("realm"))
	var lock := str(m.call("hard_level_lock", "city"))
	_ok(lock == "", "涩谷是新手关，不卡境界：存档境界 %d，锁=「%s」" % [realm, lock])
	_ok(idx >= 0 and hub != null, "主城里有涩谷星球（第 %d 颗）" % (idx + 1))
	if idx < 0 or hub == null:
		return

	# ---- 飞近星球 → 跳跃进图 ----
	await _secs(1.0)
	var pd: Dictionary = P.PLANETS[idx]
	var c: Vector3 = pd["pos"]
	var r := float(pd["r"])
	# 放在星球正下方、离表面 60 米：星球那边的跳跃检测（JUMP_D 以内）该接手
	player.set("velocity", Vector3.ZERO)
	player.global_position = c - Vector3(0.0, r + 60.0, 0.0)
	var t := 0.0
	var jumped := false
	while t < 25.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if not jumped:
			player.global_position = player.global_position.move_toward(c, get_process_delta_time() * 25.0)
		if bool(m.get("_switching")):
			jumped = true
		if _in_city():
			break
	_ok(_in_city(), "飞近涩谷星球 → 空间跳跃进图：跳了=%s 用时 %.1fs" % [jumped, t])
	if not _in_city():
		return
	var lv: Node = m.get("level")
	await _secs(2.5)
	await _snap("city_entry_arrive")
	await _secs(4.0)
	print("[city-entry] 落地：主角 %s · 关卡 %s" % [player.global_position, str(lv.call("stats_text")).replace("\n", " | ")])
	await _snap("city_entry_ground")
	if OS.get_cmdline_user_args().has("--city-loop"):
		await _loop_test(lv)

	# ---- 飞过 EXIT_Y ----
	var raid: Node = lv.get("raid")
	var has_raid := raid != null and bool(raid.get("running"))
	_ok(has_raid != OS.get_cmdline_user_args().has("--city-no-raid"), "搜打撤挂上了=%s（只有 --city-no-raid 不挂）" % has_raid)
	if has_raid:
		raid.set("_credits", -1.0e9)      # 压住刷怪：下面读条时挨打会从头读
	var ey := float(lv.get("EXIT_Y"))
	var up := Vector3(player.global_position.x, ey + 8.0, player.global_position.z)
	t = 0.0
	while t < EXIT_WAIT and m.get("level") == lv and not bool(m.get("_switching")):
		player.set("velocity", Vector3.ZERO)
		player.global_position = up
		await get_tree().process_frame
		t += get_process_delta_time()
	if not has_raid:
		var left := await _wait_hub()
		_ok(left, "没挂搜打撤：飞过 %.0f 米回主城" % ey)
		await _snap("city_entry_back")
		return
	var stayed := _in_city() and is_instance_valid(raid) and bool(raid.get("running"))
	_ok(stayed, "搜打撤进行中：飞过 %.0f 米停 %.1f 秒，没被送回主城" % [ey, t])
	if not stayed:
		return
	await _snap("city_entry_high")

	# ---- 走传送阵撤离 ----
	var gate: Dictionary = {}
	t = 0.0
	while t < GATE_WAIT and is_instance_valid(raid) and bool(raid.get("running")):
		# 传送阵会按世界时间轮换：脚下这座熄了 / 变成付费阵就换一座
		if gate.is_empty() or not bool(gate["active"]) or str(gate["kind"]) != "gate":
			gate = _lit_gate(raid)
			if gate.is_empty():
				break
		var gp: Vector3 = gate["pos"]
		player.set("velocity", Vector3.ZERO)
		player.global_position = Vector3(gp.x, float(lv.call("floor_at", gp.x, gp.z, gp.y + 1.0)) + 0.05, gp.z)
		await get_tree().process_frame
		t += get_process_delta_time()
	_ok(not gate.is_empty(), "有亮着的古传送阵")
	if gate.is_empty():
		return
	var out := not is_instance_valid(raid) or not bool(raid.get("running"))
	_ok(out, "%s 撤离（读条 %.1f 秒）" % [str(gate["name"]), t])
	if not out:
		return
	await _secs(1.5)
	await _snap("city_entry_result")
	var back := await _wait_hub()
	_ok(back, "结算完回到主城，主角 %s" % player.global_position)
	_ok(not bool((m.get("net") as Node).get("active")), "回主城后断开了世界")
	await _secs(1.5)
	await _snap("city_entry_back")


func _in_city() -> bool:
	var lv: Variant = m.get("level")
	return lv != null and is_instance_valid(lv) and str((lv as Node).name) == "City" and not bool(m.get("_switching"))


## 等回到主城（结算页自己放完关掉、黑场过完）
func _wait_hub() -> bool:
	var hub: Node = m.get("hub")
	var t := 0.0
	while t < BACK_WAIT:
		if m.get("level") == null and not bool(m.get("_switching")):
			break
		await get_tree().process_frame
		t += get_process_delta_time()
	return m.get("level") == null and bool(hub.get("active"))


## 现在亮着的一座古传送阵（不要钱的那种）；没有 = 空
func _lit_gate(raid: Node) -> Dictionary:
	for e: Dictionary in raid.get("_extracts"):
		if bool(e["active"]) and str(e["kind"]) == "gate":
			return e
	return {}
