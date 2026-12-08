extends Node
## 2026-12-08 排查「R 放不出来」：`-- --weapon-test=r`（weapon_selftest 见 arg == "r" 转到这里）。
## 试剑台里拳 / 剑各按一次 R：先没有对手、再身边放一个木桩对手；每次打印按之前各道门（等级锁 / ult.active / 冷却 / 灵力 / 状态 / 目标）
## 和按之后 0.5 秒内有没有出招（kit.log_lines 多没多、air 当前招式）。

const Unl := preload("res://scripts/unlocks.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

var m: Node
var player: Player


func say(s: String) -> void:
	print("[rprobe] " + s)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func run_probe(main: Node) -> void:
	m = main
	player = m.get("player")
	var cam: Node = m.get("cam")
	if cam != null:
		cam.set("capture_mouse", false)
	await wait(1.5)
	await m.call("_goto_test_hall")
	await wait(1.2)
	var t0 := Time.get_ticks_msec()
	while get_tree().paused and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame
	await wait(0.3)
	say("lv=%d realm=%d open4=%s test_all=%s" % [Unl.lv(), player.realm_idx, str(Unl.skill_open(3)), "-"])
	if OS.get_cmdline_user_args().has("--rprobe-zeus"):
		await _zeus()
		say("done")
		get_tree().quit()
		return
	player.set_realm(6, false)
	for dist in [0.0, 20.0, 30.0, 50.0]:
		await _one("sword", dist, 6)
	say("done")
	get_tree().quit()


func _gates(tag: String) -> void:
	var k: Object = player.kit
	var cdl := float(k.call("_cd_left", 3, bool(k.call("_awake")))) if k.has_method("_cd_left") else -1.0
	var mpneed := float((k.call("_def", 3) as Dictionary).get("mp", 0.0)) if k.has_method("_def") else -1.0
	var t: Variant = player.air.pick_target()
	var td := -1.0
	if t != null and is_instance_valid(t):
		td = Proj.aim_of(t).distance_to(player.center())
	say("  %s weapon=%s hero=%s kit=%s st=%d dead=%s downed=%s ult.active=%s lv_locked=%s cd=%.2f mp=%.0f/%.0f fajue=%s swap_block='%s' target=%s d=%.1f air_state=%s" % [
		tag, player.weapon, player.hero_id, k.get_script().resource_path.get_file(), player.st, str(player.dead), str(player.is_downed()),
		str(player.ult.active), str(k.call("lv_locked", 3)), cdl, player.mp, mpneed, str(player.fajue_mode()),
		str(player.call("swap_block")) if player.has_method("swap_block") else "?", str(t), td,
		str(player.air.call("state_name")) if player.air.has_method("state_name") else str(player.air.get("state"))])


func _one(w: String, dist: float, realm: int) -> void:
	var with_foe := dist > 0.0
	player.set_weapon(w, true, true)
	await wait(0.4)
	# 收掉上一次的冷却、补满灵力
	var k: Object = player.kit
	for arr in ["cds", "cds_aw"]:
		var a: Variant = k.get(arr)
		if a is Array:
			for i in (a as Array).size():
				a[i] = 0.0
	player.mp = 9999.0
	var foe: Node3D = null
	if with_foe:
		foe = (load("res://scripts/air_foe.gd") as GDScript).new()
		foe.set("player", player)
		foe.set("hostile", true)
		foe.set("ai_enabled", false)
		foe.set("no_react", true)
		foe.set("hp_max", 1.0e6)
		foe.set("hp", 1.0e6)
		foe.set("floor_fn", player.cam.floor_fn)
		player.get_parent().add_child(foe)
		var f := -player.global_transform.basis.z
		foe.global_position = player.global_position + Vector3(f.x, 0, f.z).normalized() * dist + Vector3.UP * 1.0
		await wait(0.3)
	say("== realm %d %s 对手距离 %.0f" % [realm, w, dist])
	_gates("按前")
	var n0: int = (k.get("log_lines") as Array).size()
	var ev := InputEventAction.new()
	ev.action = "ult"
	ev.pressed = true
	Input.parse_input_event(ev)
	await wait(0.05)
	if DisplayServer.get_name() != "headless":
		await wait(0.12)
		await m.call("_shot", "rprobe_%d" % int(dist))
	var ev2 := InputEventAction.new()
	ev2.action = "ult"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	await wait(0.5)
	var n1: int = (k.get("log_lines") as Array).size()
	say("  结果：%s（log %d→%d）buf_i=%s" % ["放出来了" if n1 > n0 else "没放出来", n0, n1, str(k.get("_buf_i"))])
	_gates("按后")
	await wait(1.5)
	if foe != null and is_instance_valid(foe):
		foe.queue_free()
	await wait(0.3)


## 雷神（网页版默认常驻）：吃下去后按 R
func _zeus() -> void:
	player.set_realm(6, false)
	for w in ["fist", "sword"]:
		player.set_weapon(w, true, true)
		await wait(0.4)
		if player.fruit == null:
			say("fruit 层没有"); return
		say("== 雷神 %s btn_mode=%s" % [w, str(player.fruit.call("btn_mode"))])
		var ev := InputEventAction.new()
		ev.action = "fruit"
		ev.pressed = true
		Input.parse_input_event(ev)
		await wait(0.05)
		ev = InputEventAction.new(); ev.action = "fruit"; ev.pressed = false
		Input.parse_input_event(ev)
		await wait(1.5)
		var k: Object = player.kit
		say("  吃后 kit=%s hero=%s" % [k.get_script().resource_path.get_file(), player.hero_id])
		for with_foe in [false, true]:
			var foe: Node3D = null
			if with_foe:
				foe = (load("res://scripts/air_foe.gd") as GDScript).new()
				foe.set("player", player); foe.set("hostile", true); foe.set("ai_enabled", false); foe.set("no_react", true)
				foe.set("hp_max", 1.0e6); foe.set("hp", 1.0e6); foe.set("floor_fn", player.cam.floor_fn)
				player.get_parent().add_child(foe)
				var f := -player.global_transform.basis.z
				foe.global_position = player.global_position + Vector3(f.x, 0, f.z).normalized() * 6.0 + Vector3.UP
				await wait(0.3)
			k = player.kit
			for arr in ["cds", "cds_aw"]:
				var a: Variant = k.get(arr)
				if a is Array:
					for i in (a as Array).size():
						a[i] = 0.0
			player.mp = 9999.0
			var ll: Variant = k.get("log_lines")
			var n0: int = (ll as Array).size() if ll is Array else -1
			_gates("R 前 foe=%s" % str(with_foe))
			var e1 := InputEventAction.new(); e1.action = "ult"; e1.pressed = true
			Input.parse_input_event(e1)
			await wait(0.05)
			var e2 := InputEventAction.new(); e2.action = "ult"; e2.pressed = false
			Input.parse_input_event(e2)
			await wait(0.6)
			ll = k.get("log_lines")
			var n1: int = (ll as Array).size() if ll is Array else -1
			say("  雷神 R 结果：log %d→%d" % [n0, n1])
			_gates("R 后")
			await wait(2.5)
			if foe != null and is_instance_valid(foe):
				foe.queue_free()
		await wait(16.0)
