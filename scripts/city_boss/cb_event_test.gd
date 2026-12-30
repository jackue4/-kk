extends Node
## Boss 随机降临活动（cb_event.gd）的自检：`res://scripts/city_boss/boss_test.tscn -- --max-lv --cb-event-test`。
## 走一遍：掷骰不提前开打 → 预警（大字播报 + 顶部条，拍 cbe_warn1 / cbe_warn2 / cbe_hot）→ 预警中导演不开打 → 降临后人在路口就开打（cbe_intro）
## → 跑远退场 + 窗口过期 =「已离去」（cbe_gone）→ 打赢过的导演（OUT）下一次降临能再开打。打印 [cbe-test] 后退出。故意不写 class_name。

var ev: Node = null
var fails: Array = []


func _ready() -> void:
	_run.call_deferred()


func _secs(t: float) -> void:
	var a := 0.0
	while a < t:
		await get_tree().process_frame
		a += get_process_delta_time()


func _check(ok: bool, what: String) -> void:
	print("[cbe-test] ", "OK  " if ok else "FAIL", " ", what)
	if not ok:
		fails.append(what)


func _run() -> void:
	var dir: Node = ev.get("dir")
	# PF-182：bk_event.gd 自带一份导演状态的编号（免得为几个数把整个导演编进联机），两边要一直对得上
	var mine: Variant = (load("res://scripts/boss_kit/bk_event.gd") as GDScript).get_script_constant_map().get("D")
	var theirs: Variant = (load("res://scripts/boss_kit/bk_director.gd") as GDScript).get_script_constant_map().get("D")
	_check(mine is Dictionary and mine == theirs, "活动脚本里的导演状态编号和导演一致")
	var m: Node = dir.get("main")
	var player: Node3D = dir.get("player")
	var t := 0.0
	while m != null and bool(m.get("_switching")) and t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	var cam: Node = dir.get("cam")
	cam.set("capture_mouse", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	(load("res://scripts/city_boss/cb_selftest.gd") as GDScript).call("to_crossing", dir.get("level"), player)
	await _secs(1.0)
	var d0 := Vector2(player.global_position.x, player.global_position.z).length()
	print("[cbe-test] 主角离路口 %.0f 米（导演 wake_r %.0f）" % [d0, float(dir.get("wake_r"))])
	await _secs(9.0)      # 老规矩是进图 7 秒就开打：现在没中签就不能打
	_check(int(dir.get("state")) == 0, "没有活动时进图 10 秒 Boss 不出（导演仍在 WAIT）")
	ev.call("trigger", 12.0)
	await _secs(1.3)
	await m.call("_shot", "cbe_warn1")
	await _secs(3.0)
	await m.call("_shot", "cbe_warn2")
	_check(int(dir.get("state")) == 0 and not bool(dir.call("_can_start")), "预警倒计时中导演不开打")
	while float(ev.call("left")) > 4.3:
		await get_tree().process_frame
	await m.call("_shot", "cbe_hot")
	while int(ev.get("phase")) == 1:
		await get_tree().process_frame
	_check(int(ev.get("phase")) == 2, "倒计时到 0 进入降临窗口")
	await _secs(2.0)
	_check(int(dir.get("state")) == 1 or int(dir.get("state")) == 2, "降临后人在路口 → 开打（登场演出）")
	await _secs(1.5)
	await m.call("_shot", "cbe_intro")
	# 跑远退场 + 窗口到时 → 已离去
	dir.call("_retreat", "flee")
	ev.set("_t", 999.0)
	await _secs(0.8)
	_check(int(ev.get("phase")) == 3, "窗口过期没在打 → 冷却")
	await m.call("_shot", "cbe_gone")
	# 打赢过一次（导演停在 OUT）→ 下一次降临还能再开打
	dir.set("state", 4)
	ev.set("phase", 0)
	ev.call("trigger", 2.0)
	await _secs(4.5)
	_check(int(dir.get("state")) == 1 or int(dir.get("state")) == 2, "上一场打赢后的下一次降临能再开打")
	print("[cbe-test] 结果 ", "全部通过" if fails.is_empty() else "失败 %s" % str(fails))
	get_tree().quit()
