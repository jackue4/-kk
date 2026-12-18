extends Node
## 东京铁塔「烛阴」随机降临活动自检（2026-12-15）：`res://scripts/tt_boss/tt_boss_test.tscn -- --max-lv --tt-event-test [--tag=名]`。
## 站在塔底：没活动龙不出 → 预警（ttev_<名>_warn）中不开打 → 到点开打 → 打断塔、打死 → 冷却、塔和楼当场复原（撤离那套消融，ttev_<名>_out / in）→ 复原完才爆遗藏 → 冷却中不再开打 →
## 下一次预警（ttev_<名>_warn2）→ 再次降临能再打 → 窗口过期「已离去」。打印 [tt-ev] 后退出。故意不写 class_name。

var ev: Node = null
var fails: Array = []


func _ready() -> void:
	_run.call_deferred()


func _process(_dt: float) -> void:
	var pl: Variant = (ev.get("dir") as Node).get("player") if ev != null else null
	if pl != null and is_instance_valid(pl) and not bool((pl as Node).get("dead")):
		((pl as Node).get("melee") as Node).set("hp", 100.0)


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
	print("[tt-ev] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _run() -> void:
	var tag := "d"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.trim_prefix("--tag=")
	var dir: Node = ev.get("dir")
	var m: Node = dir.get("main")
	var player: Node3D = dir.get("player")
	var lv: Node = dir.get("level")
	await _until(func() -> bool: return not bool(m.get("_switching")), 60.0)
	var cam: Node = dir.get("cam")
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _secs(1.0)
	lv.call("goto_boss")
	var fighting := func() -> bool: return int(dir.get("state")) == 1 or int(dir.get("state")) == 2
	print("[tt-ev] 主角离塔心 %.0f 米（wake_r %.0f）" % [Vector2(player.global_position.x - float(dir.get("center").x), player.global_position.z - float(dir.get("center").z)).length(), float(dir.get("wake_r"))])
	await _secs(8.0)
	_check(int(dir.get("state")) == 0, "没有活动时站在塔底 8 秒龙不出")
	ev.call("trigger", 8.0)
	await _secs(1.4)
	await m.call("_shot", "ttev_%s_warn" % tag)
	await _until(func() -> bool: return float(ev.call("left")) < 4.0, 10.0)
	await m.call("_shot", "ttev_%s_bar" % tag)
	_check(int(dir.get("state")) == 0, "预警中不开打")
	_check(await _until(fighting, 10.0), "倒计时到 0，人在塔底 → 开打")
	await _until(func() -> bool: return int(dir.get("state")) == 2, 20.0)
	var boss: Node = dir.get("boss")
	var tw: Node = dir.get("tower")
	boss.call("test_phase", 2)
	await _until(func() -> bool: return bool(tw.get("severed")), 15.0)
	_check(bool(tw.get("severed")), "打到三阶，塔断了")
	await _secs(2.0)
	# 顺手拆几栋楼：等会儿也要放回去
	var cen: Vector3 = dir.get("center")
	for i in 12:
		for r: float in [70.0, 95.0, 120.0]:
			var p := cen + Vector3(sin(TAU * i / 12.0), 0.0, cos(TAU * i / 12.0)) * r
			p.y = float(lv.call("ground", p.x, p.z)) + 5.0
			if bool(lv.call("solid_at", p)):
				lv.call("dx_city_blast", p, 10.0, 2.0, Vector3.UP, {})
	await _secs(3.0)
	var tk: Node = lv.get_node_or_null("TbDk")
	var dkg: Variant = (lv.get("dk") as Node).get("g") if lv.get("dk") != null else null
	_check(dkg != null and not (dkg.get("col_dmg") as Dictionary).is_empty(), "外圈的楼也拆了（%d 列，%s）" % [(dkg.get("col_dmg") as Dictionary).size() if dkg != null else 0, "TbDk" if tk != null else "-"])
	await m.call("_shot", "ttev_%s_wreck" % tag)
	boss.call("_die")
	_check(await _until(func() -> bool: return int(dir.get("wins")) == 1, 30.0), "打赢")
	await _secs(1.0)
	_check(int(ev.get("phase")) == 3, "活动进入冷却")
	_check(await _until(func() -> bool: return dir.get_node_or_null("Restore") != null, 8.0), "复原演出开始")
	_check(lv.get_node_or_null("TbLoot") == null and bool(tw.get("severed")), "这时塔还断着、遗藏还没爆")
	var rn: Node = dir.get_node_or_null("Restore")
	await _secs(1.35)
	await m.call("_shot", "ttev_%s_out" % tag)
	await _until(func() -> bool: return bool(rn.get("applied")), 5.0)
	await _secs(0.9)
	await m.call("_shot", "ttev_%s_in" % tag)
	await _until(func() -> bool: return dir.get_node_or_null("Restore") == null, 6.0)
	await _secs(0.5)
	_check(not bool(tw.get("severed")) and float(lv.get("tb_cut_y")) > 1.0e6, "塔复原了")
	_check(((lv.get("dk") as Node).get("g").get("col_dmg") as Dictionary).is_empty(), "拆掉的楼复原了")
	_check(not bool(lv.call("solid_at", player.global_position + Vector3.UP)), "人没被埋住")
	_check(lv.get_node_or_null("TbLoot") != null, "复原完爆了遗藏")
	await _secs(1.5)
	await m.call("_shot", "ttev_%s_after" % tag)
	await _secs(8.0)
	_check(not bool(fighting.call()), "冷却中龙不再出（state %d）" % int(dir.get("state")))
	ev.call("trigger", 6.0)
	await _secs(1.5)
	_check(not bool(tw.get("severed")) and float(lv.get("tb_cut_y")) > 1.0e6, "下一次预警：塔是好的")
	await m.call("_shot", "ttev_%s_warn2" % tag)
	_check(await _until(fighting, 12.0), "再次降临能再打")
	await _secs(1.0)
	var b2: Variant = dir.get("boss")
	_check(b2 != null and is_instance_valid(b2) and b2 != boss and int((b2 as Node).get("phase")) == 0, "是新的一条、从一阶开始")
	dir.call("_retreat", "flee")
	ev.set("_t", 999.0)
	await _secs(0.8)
	_check(int(ev.get("phase")) == 3, "窗口过期没在打 → 离去、冷却")
	print("[tt-ev] 结果 ", "全部通过" if fails.is_empty() else "失败 %s" % str(fails))
	get_tree().quit()
