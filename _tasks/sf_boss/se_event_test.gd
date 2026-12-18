extends Node
## 金门大桥「渊瞳」随机降临活动自检（2026-12-15）：`res://scripts/sf_raid/sf_raid_play.tscn -- --max-lv --sf-event-test [--tag=名]`（正式搜打撤里跑）。
## 站在断口：没活动不出 → 打倒寒雾巨卫也不出 → 预警（sfev_<名>_warn / bar）中不开打 → 到点开打 → 塌桥、打死 → 冷却、桥复原、复原完才爆遗藏 →
## 冷却中不再来 → 冷却 240 秒一到回到「等着掷」 → 再次降临是新的一只 → 退场后窗口过期「已离去」。打印 [sf-ev] 后退出。故意不写 class_name。

var ev: Node = null
var fails: Array = []
var player: Node3D = null


func _ready() -> void:
	_run.call_deferred()


func _process(_dt: float) -> void:
	if player != null and is_instance_valid(player) and not bool(player.get("dead")):
		(player.get("melee") as Node).set("hp", 100.0)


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


func _check(ok: bool, what: String) -> void:
	print("[sf-ev] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _run() -> void:
	var tag := "d"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	var dir: Node = ev.get("dir")
	var m: Node = dir.get("main")
	var lv: Node = dir.get("level")
	await _until(func() -> bool: return not bool(m.get("_switching")) and lv.get("raid") != null and bool((lv.get("raid") as Node).get("running")), 90.0)
	player = dir.get("player")
	var deck: Node = dir.get("deck")
	var cam: Node = dir.get("cam")
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _secs(8.0)      # sf_raid_play 进图 2 秒后还要挪一次人
	var put := func() -> void:
		var p: Vector3 = deck.call("at", 1440.0, 8.0)
		p.y = float(lv.call("floor_at", p.x, p.z, p.y + 3.0)) + 0.1
		player.global_position = p
		player.set("velocity", Vector3.ZERO)
		var to: Vector3 = (deck.call("at", 1386.0, -30.0) as Vector3) - p
		cam.call("snap", atan2(-to.x, -to.z), -0.06, 9.0)
	var state := func() -> int: return int(dir.get("state"))
	var fighting := func() -> bool: return int(dir.get("state")) == 1 or int(dir.get("state")) == 2
	put.call()
	var raid: Node = lv.get("raid")
	var key := [null]
	await _until(func() -> bool:
		for mb: Variant in (raid.get("_mobs") as Array):
			if is_instance_valid(mb) and str((mb as Node).get("display_name")).contains("寒雾巨卫"):
				key[0] = mb
		return key[0] != null, 40.0)
	_check(key[0] != null, "断桥南头还有精英寒雾巨卫")
	await _secs(4.0)
	_check(int(state.call()) == 0, "没有活动时站在断口它不出")
	if key[0] != null and is_instance_valid(key[0]):
		(key[0] as Node).call("_die", Vector3.FORWARD)
	await _secs(6.0)
	_check(int(state.call()) == 0, "打倒寒雾巨卫 6 秒后它也不出")
	put.call()
	ev.call("trigger", 8.0)
	await _secs(1.4)
	await m.call("_shot", "sfev_%s_warn" % tag)
	await _until(func() -> bool: return float(ev.call("left")) < 4.0, 10.0)
	await m.call("_shot", "sfev_%s_bar" % tag)
	_check(int(state.call()) == 0, "预警中不开打")
	put.call()
	_check(await _until(fighting, 10.0), "倒计时到 0，人在断口 → 开打")
	await _secs(3.5)
	await m.call("_shot", "sfev_%s_intro" % tag)
	_check(await _until(func() -> bool: return int(dir.get("state")) == 2, 25.0), "登场完进战斗")
	var boss: Node = dir.get("boss")
	boss.set("_gap", 99.0)
	deck.call("break_cells", deck.call("cells_in", 1420.0, 4.0, 22.0), 0.3, 3.0)
	await _secs(3.0)
	put.call()
	await m.call("_shot", "sfev_%s_fight" % tag)
	var lt: Node = lv.get_node("SfRaid")
	boss.call("_die")
	_check(await _until(func() -> bool: return int(dir.get("wins")) == 1, 30.0), "打赢")
	await _secs(1.0)
	_check(int(ev.get("phase")) == 3, "活动进入冷却")
	_check(await _until(func() -> bool: return dir.get_node_or_null("Restore") != null, 8.0), "复原演出开始")
	_check(int(lt.get("boss_drops")) == 0 and bool(deck.get("armed")), "这时桥还塌着、遗藏还没爆")
	_check(await _until(func() -> bool: return not bool(dir.get("restoring")) and not bool(deck.get("armed")), 12.0), "桥复原了")
	await _secs(1.5)
	_check(int(lt.get("boss_drops")) > 0, "复原完爆了 %d 件遗藏" % int(lt.get("boss_drops")))
	await m.call("_shot", "sfev_%s_after" % tag)
	await _secs(12.0)
	_check(int(ev.get("phase")) == 3 and not bool(fighting.call()), "冷却中它不再来（state %d）" % int(state.call()))
	ev.set("_t", 239.0)
	await _secs(0.4)
	_check(int(ev.get("phase")) == 3, "冷却 239 秒还没到")
	await _until(func() -> bool: return int(ev.get("phase")) == 0, 3.0)
	_check(int(ev.get("phase")) == 0 and absf(float(ev.get("_roll")) - 40.0) < 1.0, "冷却满 240 秒 → 重新等着掷，下一掷在 %.0f 秒后" % float(ev.get("_roll")))
	ev.set("_roll", 1.0e9)
	put.call()
	ev.call("trigger", 5.0)
	_check(await _until(fighting, 12.0), "再次降临能再打")
	await _until(func() -> bool: return int(dir.get("state")) == 2, 25.0)
	var b2: Variant = dir.get("boss")
	_check(b2 != null and is_instance_valid(b2) and b2 != boss and int((b2 as Node).get("phase")) == 0 and float((b2 as Node).get("hp")) > 0.0, "是新的一只、从一阶开始")
	# 窗口没过、人走开了 → 退场；窗口过期 → 离去
	player.global_position = lv.call("spawn_point")
	player.set("velocity", Vector3.ZERO)
	_check(await _until(func() -> bool: return int(dir.get("state")) == 0, 8.0), "人跑远了 → 退场")
	await _secs(1.0)
	_check(not bool(deck.get("armed")) and int(ev.get("phase")) == 2, "桥当场放回去，窗口还开着")
	ev.set("_t", 999.0)
	await _secs(0.8)
	_check(int(ev.get("phase")) == 3, "窗口过期没在打 → 离去、冷却")
	await m.call("_shot", "sfev_%s_gone" % tag)
	print("[sf-ev] 结果 ", "全部通过" if fails.is_empty() else "失败 %s" % str(fails))
	get_tree().quit()
