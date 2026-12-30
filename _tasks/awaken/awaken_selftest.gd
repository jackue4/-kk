extends "res://scripts/xiu_map_selftest.gd"
## 觉醒自检（2026-12-23 用户：「聚气也要干掉，觉醒值通过打斗获取，可以觉醒的时候，出来一个按钮即可」）：`-- --awaken-test [--touch]`。
## 主城地上不露键 → 进涩谷 → 按住 V 不涨槽 → 打怪把槽打满 → 键弹出来、出拳时不闪 → 半招按下去也能觉醒 → 地上按也行 → 法诀 / 倒地 / 觉醒中不露。
## 截图 _shots/preview/awk_*.jpg。故意不写 class_name。

var _tc: Node = null           # 触屏层（--touch 才有）


func _run() -> void:
	await wait(1.5)
	player = m.get("player")
	cam = m.get("cam")
	_tc = m.get("touch")
	player.air.awaken = 100.0
	await frames(3)
	check("主城地上不露觉醒键", not _shown(), "st %d" % player.st)
	player.air.awaken = 0.0
	if await enter(5):
		await _steps()
	say("总计 失败 %d 项（通过 %d 项，用时 %.0f 秒）" % [fails, passes, float(Time.get_ticks_msec() - _t0) / 1000.0])
	await wait(0.3)
	get_tree().quit(0 if fails == 0 else 1)


## 屏幕上现在有没有觉醒键
func _shown() -> bool:
	if _tc != null:
		for b: Dictionary in _tc.get("BUTTONS"):
			if str(b["id"]) == "awk":
				return bool(_tc.call("_btn_on", b))
		return false
	var k: Control = m.get("hud").get("_awk_key")
	return k != null and k.is_visible_in_tree() and bool(k.get("on"))


func _key(code: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = on
	Input.parse_input_event(e)


## 点觉醒键：电脑按 V，手机走触屏层发的那个动作
func _tap() -> void:
	for on: bool in [true, false]:
		if _tc != null:
			_tc.call("_fire", "awaken", on)
		else:
			_key(KEY_V, on)
		await frames(2)


func _shot(tag: String) -> void:
	if DisplayServer.get_name() != "headless":
		await m.call("_shot", "awk_" + tag)


func _foe() -> Node3D:
	var f := -player.global_transform.basis.z
	var q := player.global_position + Vector3(f.x, 0.0, f.z).normalized() * 3.0
	q.y = float(level.call("floor_at", q.x, q.z, q.y + 1.0)) + 0.05
	var mb: Node3D = mgr.call("_spawn_mob", 0, 0, q, false, 30, 60.0)
	return mb


func _steps() -> void:
	keep = true
	await hush()
	var a: Node = player.air
	player.set_weapon("fist", true, true)
	player.enter_air_combat()
	await wait(0.4)
	# 1. 按住 V 什么也不发生
	a.set("awaken", 40.0)
	player.mp = player.mp_max() * 0.5
	_key(KEY_V, true)
	var moved := false
	for i in 60:
		await get_tree().process_frame
		moved = moved or int(a.get("state")) != int(a.A.IDLE)
	_key(KEY_V, false)
	check("按住 V 不再攒觉醒、不摆姿势", is_equal_approx(float(a.get("awaken")), 40.0) and not moved, "awaken %.1f" % float(a.get("awaken")))
	check("没满不露键", not _shown())
	# 2. 打怪涨槽，打满弹键
	a.set("awaken", 70.0)
	var mb := _foe()
	var t := 0.0
	var hits := 0
	var last := 70.0
	while float(a.get("awaken")) < 100.0 and t < 45.0:
		if not is_instance_valid(mb) or not bool(mb.call("is_alive")) or mb.global_position.distance_to(player.global_position) > 14.0:
			if is_instance_valid(mb):
				mb.queue_free()
			mb = _foe()
		_key(KEY_J, true)
		await frames(2)
		_key(KEY_J, false)
		await wait(0.12)
		t += 0.15
		var g := float(a.get("awaken"))
		if g > last:
			hits += 1
			last = g
	check("只靠打怪把觉醒打满", float(a.get("awaken")) >= 100.0, "70 → %.0f，涨了 %d 次，%.0f 秒" % [float(a.get("awaken")), hits, t])
	await wait(0.6)
	check("满了弹出觉醒键", _shown())
	await _shot("1_ready")
	# 3. 接着出拳，键一帧都不许闪掉
	var gone := 0
	var busy := 0
	for i in 90:
		if i % 9 == 0:
			_key(KEY_J, true)
		elif i % 9 == 3:
			_key(KEY_J, false)
		await get_tree().process_frame
		if int(a.get("state")) == int(a.A.ATTACK):
			busy += 1
		if player.st == Player.St.AIR and not _shown():
			gone += 1
	_key(KEY_J, false)
	check("出拳时键不闪", gone == 0 and busy > 5, "少了 %d 帧 / 出拳 %d 帧" % [gone, busy])
	# 4. 拳刚起手就点：等这一下打完就觉醒
	player.enter_air_combat()
	await wait(0.8)
	_key(KEY_J, true)
	await frames(2)
	_key(KEY_J, false)
	var st0 := int(a.get("state"))
	await _tap()
	var w := 0.0
	while float(a.get("awake_t")) <= 0.0 and w < 1.2:
		await get_tree().process_frame
		w += get_process_delta_time()
	check("点一下就觉醒（出拳中也算数）", float(a.get("awake_t")) > 0.0, "按下时状态 %d，等了 %.2f 秒" % [st0, w])
	await frames(2)
	check("觉醒中键收起来", not _shown(), "剩 %.1f 秒" % float(a.get("awake_t")))
	await wait(2.2)
	await _shot("2_awake")
	a.call("end_awaken")
	await wait(0.3)
	# 5. 站在地上也行
	if is_instance_valid(mb):
		mb.queue_free()
	player.force_ground()
	await wait(0.6)
	a.set("awaken", 100.0)
	await wait(0.5)
	check("站在地上也露键", _shown(), "st %d" % player.st)
	await _shot("3_ground")
	await _tap()
	await wait(0.3)
	check("地上点：自己腾空并觉醒", float(a.get("awake_t")) > 0.0 and player.st == Player.St.AIR, "觉醒 %.1f st %d" % [float(a.get("awake_t")), player.st])
	await wait(2.0)
	a.call("end_awaken")
	await wait(0.3)
	# 6. 不该露的时候
	a.set("awaken", 100.0)
	player.set("_downed", true)
	await frames(3)
	check("倒地不露键", not _shown())
	player.set("_downed", false)
	player.set_weapon("fajue", true, true)
	await wait(0.4)
	a.set("awaken", 100.0)
	await frames(3)
	check("法诀没有觉醒键", not _shown() and player.fajue_mode())
	player.set_weapon("sword", true, true)
	await wait(0.4)
	a.set("awaken", 100.0)
	await wait(0.5)
	check("换回剑又露出来", _shown())
	await _shot("4_sword")
