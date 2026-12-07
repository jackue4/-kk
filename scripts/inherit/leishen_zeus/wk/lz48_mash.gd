extends RefCounted
## 雷神宙斯走查分片 lz48_mash（2026-12-07 打击感专项）：一直按攻击会不会卡住 + 丢矛命中率。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_mash --v2 -- --tsb-show=yujian --tsb-only=lz48_mash --touch
## 四种按法，每种按一段时间，记「一直在按、连段却没有任何进展」的最长一段（进展 = 模块记了新的事 / 主矛状态变了 / 换招 / 蓄力模块动了）：
##   A 连按（每 0.1 秒点一下）· B 不锁目标、背对木桩连按 · C 长按（蓄满后撑到 1.7 秒松手再按住）· D 木桩来回横移时连按
## 每种打印：最长卡顿秒数、卡顿那段的状态、掷矛次数、命中次数、命中率。卡顿 > MAX_GAP 或命中率 < MIN_HIT 记 FAIL。
## 故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const STICKS := ["move_left", "move_right", "move_forward", "move_back"]
const MAX_GAP := 1.6           # 一直在按：这么久连段没有一点进展 = 卡住（S3 五下 + S4 + S5 整套最长一段约 1.2 秒）
const MIN_HIT := 0.8           # 掷出去的矛至少这么多成命中
const HOLD_FULL_LET := 1.7     # C 长按：蓄满（1.3 秒）后再撑一下就松手

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var m: Variant
var f0 := Vector3.FORWARD


func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 mash-%s %s：%s" % [name, w._pf(ok), got])


func _frames(n: int) -> void:
	for i in n:
		await s.get_tree().process_frame


func _now() -> float:
	return Time.get_ticks_msec() * 0.001


func _until(cond: Callable, max_sec: float) -> void:
	var t0 := _now()
	while not bool(cond.call()) and _now() - t0 < max_sec:
		await s.get_tree().process_frame


func _press() -> void:
	Input.action_press("attack")
	player.air.press_attack()


func _release() -> void:
	if Input.is_action_pressed("attack"):
		Input.action_release("attack")
		player.air._m1_kit_release()      # 同 air_melee._unhandled_input 的松手


func _stick_off() -> void:
	for a: String in STICKS:
		if Input.is_action_pressed(a):
			Input.action_release(a)


func _setup(dist: float, lock: bool, turn_deg: float) -> bool:
	_release()
	_stick_off()
	s.call("_reset")
	if not await w._keep(false):
		return false
	kit = w.kit
	var fr: Node = player.fruit
	fr.set("fruit_t", 999.0)
	m = (kit._mods as Dictionary).get("m1")
	if m == null:
		_a("模块", false, "kit._mods 里没有 m1")
		return false
	await _until(func() -> bool: return Engine.time_scale > 0.99, 1.5)
	s.call("_park", dist)
	await s.call("wait", 0.3)
	if int(player.air.state) == int(player.air.A.ATTACK):
		player.air._to_idle()
	if int(kit.spear_state()) != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND, null, Vector3.INF, {"force": true, "quiet": true})
	if kit.ledger != null:
		kit.ledger.clear()
	var d1: Node3D = w._d(1)
	var yaw := atan2(-f0.x, -f0.z) + deg_to_rad(turn_deg)
	player.global_position = (d1.get("home") as Vector3) - f0 * dist + Vector3(0.0, 0.6, 0.0)
	player.velocity = Vector3.ZERO
	player.face_now(yaw)
	player.cam.snap(yaw, player.cam.PITCH_DEFAULT, player.cam.zoom)
	player.air.target = d1 if lock else null
	if not lock and player.cam.get("lock") != null:
		player.cam.set("lock", null)
	await _frames(3)
	m.clear()
	m.marks.clear()
	return true


func _snap_state() -> String:
	var a: Variant = player.air
	var ch: Variant = (kit._mods as Dictionary).get("charge")
	return "ph %d · 矛 %s · air %s %s t=%.2f hit_done %s whiff_pen %.2f · m1._want %.2f _down %s _gp %s · 蓄力 %s · 键 %s · 闪现锁 %s" % [
		int(m.get("_ph")), str(IDS.SP_NAMES[int(kit.spear_state())]), str(a.state_name()) if a.has_method("state_name") else str(a.state),
		str(a.move_id), float(a._t), str(a._hit_done), float(a.get("_whiff_pen")), float(m.get("_want")), str(m.get("_down")), str(m.get("_gp")),
		str(ch.get("_st")) if ch != null else "-", str(Input.is_action_pressed("attack")), str(kit.call("attack_locked"))]


## mode："tap"（每 period 秒点一下）/ "hold"（一直按着）· strafe：木桩横移的速度（米 / 秒，0 = 不动）
func _run(name: String, sec: float, mode: String, period: float, strafe: float) -> Dictionary:
	var d1: Node3D = w._d(1)
	var home: Vector3 = d1.get("home")
	var t0 := _now()
	var last_prog := t0
	var gap := 0.0
	var gap_at := ""
	var prev_sig := ""
	var prev_marks := 0
	var next_tap := t0
	var holding := false
	var leaves := 0
	var hits := 0
	var throws_seen := {}
	var ch: Variant = (kit._mods as Dictionary).get("charge")
	if mode == "hold":
		_press()
		holding = true
	while _now() - t0 < sec:
		var now := _now()
		if strafe > 0.0:
			var side := Vector3.UP.cross(f0).normalized()
			var p := home + side * sin((now - t0) * strafe / 3.0) * 3.0
			d1.set("home", p)
			d1.position = p
		if mode == "hold" and ch != null and bool(ch.active()) and float(ch.held()) >= HOLD_FULL_LET:
			# 三档蓄满不自动放（12-07）：长按的人蓄满后撑一下就松手放出去，再按住
			_release()
			await s.get_tree().process_frame
			_press()
		if mode == "tap" and now >= next_tap:
			if holding:
				_release()
				holding = false
				next_tap = now + period * 0.5
			else:
				_press()
				holding = true
				next_tap = now + period * 0.5
		await s.get_tree().process_frame
		# 进展
		var mk: Array = m.marks
		var prog := false
		for i in range(mini(prev_marks, mk.size()), mk.size()):
			var nm := str(mk[i][0])
			if nm != "press":
				prog = true
			if nm == "s1_leave":
				leaves += 1
			elif nm == "s1_hit":
				hits += 1
		prev_marks = mk.size()
		var a: Variant = player.air
		var sig := "%d|%s|%s|%s" % [int(kit.spear_state()), str(a.move_id), str(a.state), str(ch.get("_st")) if ch != null else ""]
		if sig != prev_sig:
			prog = true
			prev_sig = sig
		if prog:
			last_prog = _now()
		elif _now() - last_prog > gap:
			gap = _now() - last_prog
			gap_at = _snap_state()
		if mk.size() > 200:
			mk.clear()
			prev_marks = 0
	_release()
	d1.set("home", home)
	d1.position = home
	var rate := float(hits) / float(leaves) if leaves > 0 else 0.0
	var ok := gap <= MAX_GAP and (leaves == 0 or rate >= MIN_HIT)
	_a(name, ok, "按了 %.0f 秒：最长没进展 %.2f 秒（上限 %.1f）%s；掷矛 %d 次、命中 %d 次（命中率 %.0f%%，下限 %.0f%%）" % [
		sec, gap, MAX_GAP, ("，卡在：" + gap_at) if gap > 0.8 else "", leaves, hits, rate * 100.0, MIN_HIT * 100.0])
	return {"gap": gap, "leaves": leaves, "hits": hits}


func run(walk: Variant) -> void:
	w = walk
	s = w.s
	player = w.player
	var d0: Node3D = w._d(0)
	var d2: Node3D = w._d(2)
	var s0: Vector3 = ((d2.get("home") as Vector3) - (d0.get("home") as Vector3))
	s0.y = 0.0
	s0 = s0.normalized()
	f0 = Vector3.UP.cross(s0).normalized()
	if await _setup(9.0, true, 0.0):
		await _run("A连按", 14.0, "tap", 0.1, 0.0)
	if await _setup(10.0, false, 75.0):
		await _run("B不锁背对", 10.0, "tap", 0.1, 0.0)
	if await _setup(9.0, true, 0.0):
		await _run("C长按", 8.0, "hold", 0.0, 0.0)
	if await _setup(12.0, false, 0.0):
		await _run("D横移连按", 12.0, "tap", 0.12, 6.0)
	if await _setup(9.0, true, 0.0):
		await _run("E慢按", 12.0, "tap", 0.35, 0.0)
	_release()
	_stick_off()
	if kit != null and int(kit.spear_state()) != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND, null, Vector3.INF, {"force": true, "quiet": true})
	s.call("flush")
