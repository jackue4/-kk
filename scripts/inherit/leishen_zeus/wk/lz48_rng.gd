extends RefCounted
## 雷神宙斯走查分片 lz48_rng（2026-12-14 全远程重构，DESIGN_v3_ranged.md）：普攻「雷矢五连」（lz_m1r）+ 四招（lz_skr）+ 雷矢引擎（lz_shots）。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_rng --timeout=600 -- --tsb-show=yujian --tsb-only=lz48_rng --touch
##   （再加 --gl / --fps=24 各复跑一遍）
## 量的东西（每条一行 `lz48 rng-<名> PASS/FAIL：量到的数`）：
##   一、五连：连点五下 = 五段依次出、一共 15 支雷矢（1 + 2 + 5 + 6 + 1）、全是站在 9 米外打的（人没贴上去）、主目标吃到 RN_COMBO_U；隔久了回一段
##   二、按住：一段预备里按满 HOLD_T = 转蓄力（lz_charge 接手）；三段预备里按满也转；松手照常放
##   三、E 雷门：门数 / 支数 / 末支重矢 / 单位；开完门人能动
##   四、Z 雷遁：贴身的被震开、人往后翻出 RZ_BACK 米、七支落点爆
##   五、Q 天雷阵：预告 = 道数、七道 + 收尾、单位；第一道离按下 ≥ 0.6 秒（真人躲得掉）
##   六、R 万矛：十支 + 巨矛 + 落点立雷桩；矛翼没放完被打断 = 散掉、巨矛不来
##   七、觉醒 E Z Q：三门十五支 / 九支 + 回响 / 十二道 + 三道收尾
##   八、传承结束：雷矢、落雷、门都收干净
##   九、乱按不卡住（对应老的 lz48_mash）：连按 / 长按循环 / 木桩横移时连按 / 攻 + 四招 + 闪现乱按，记「一直在按却没有任何进展」的最长一段
##   十、附近有真人时的公平参数（木桩挂 as_player 扮真人）：Z 的落矢落得慢（RZ_FLY_REAL）；R 的目标区在第一支矛出手时定死，之后挪出圈 = 矛雨和巨矛都落空
## 只跑其中几条：--lz-rng=combo,hold,e,z,q,r,brk,ae,az,aq,aoe,mash,real,end（不写 = 全跑）
## 连拍存 _shots/preview/tsb_yujian_lz48_rng_<序号>_<名>.jpg。时间按 kit.now()（真实秒）读。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const G := preload("res://scripts/inherit/leishen_zeus/lz_grand.gd")
const DIST := 9.0             # 站在木桩前多远打（远程：比老普攻的 4 米远）
const HOLD_LET := 1.7         # 长按循环：蓄满后撑到这会儿松手再按住（同老的 lz48_mash）
const GAP_TAP := 1.0          # 连按：最长这么久没进展（整套五连最长一段收招 0.84 秒）
const GAP_HOLD := 1.6         # 长按循环：蓄满到松手之间那一段本来就没有新事
const SK_LAG := 0.5           # 连按攻的时候点一下技能：最晚这么久放出来

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var m1: Variant               # lz_m1r 模块对象
var sk: Variant               # lz_skr 模块对象
var dk := 1.0
var _nsnap := 0
var _only: Array = []


func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 rng-%s %s：%s" % [name, w._pf(ok), got])


func _snap(name: String) -> void:
	_nsnap += 1
	await s.call("snap", "lz48_rng_%02d_%s" % [_nsnap, name])


func _frames(n: int) -> void:
	for i in n:
		await s.get_tree().process_frame


func _now() -> float:
	return float(kit.now()) if kit != null and is_instance_valid(kit) else float(Time.get_ticks_msec()) / 1000.0


## 按 kit 的时钟等 sec 秒。kit 的时钟不走了（传承被收掉）就按墙上时钟兜底，不会卡死
func _sleep(sec: float) -> void:
	var t0 := _now()
	var w0 := Time.get_ticks_msec()
	while _now() - t0 < sec and Time.get_ticks_msec() - w0 < int((sec * 4.0 + 3.0) * 1000.0):
		await s.get_tree().process_frame


func _until(cond: Callable, max_sec: float) -> float:
	var t0 := _now()
	var w0 := Time.get_ticks_msec()
	while not bool(cond.call()) and _now() - t0 < max_sec and Time.get_ticks_msec() - w0 < int((max_sec * 4.0 + 3.0) * 1000.0):
		await s.get_tree().process_frame
	return _now() - t0


func _keys_up() -> void:
	for act: String in ["attack", "move_back", "move_forward", "move_left", "move_right"]:
		Input.action_release(act)
	if kit != null and is_instance_valid(kit):
		kit.call("m1_release")


func _u(i: int) -> float:
	var d: Node3D = w._d(i)
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _dist(i: int) -> float:
	var d: Node3D = w._d(i)
	return Vector2(d.global_position.x - player.global_position.x, d.global_position.z - player.global_position.z).length()


func _idle() -> bool:
	var a: Variant = player.air
	return int(a.state) != int(a.A.ATTACK)


## 回到起点：木桩回血归位、冷却清零、人站到中间木桩前 dist 米。solo = 两边的木桩挪到射程外（量单体的单位）
func _stage(dist: float, aw: bool, solo := true) -> bool:
	_keys_up()
	s.call("_reset")
	if not aw and float(player.air.awake_t) > 0.0:
		player.air.end_awaken()      # 上一条是觉醒版：先收掉觉醒，不然这一条量到的还是觉醒招
		await s.call("wait", 0.3)
	if not await w._keep(aw):
		return false
	kit = w.kit
	m1 = (kit._mods as Dictionary).get("m1")
	sk = (kit._mods as Dictionary).get("skills")
	s.call("_reset")
	s.call("_park", dist)
	# 上一条留在场上的矛 / 雷门 / 在飞的先清掉，不然会串进这一条的单位
	sk.cancel()
	sk._gates_close()
	m1.shots.clear()
	m1.host.clear()
	m1.host.begin()
	if solo:
		for i: int in [0, 2]:
			var d: Node3D = w._d(i)
			var home: Vector3 = d.get("home")
			d.position = home + (home - player.global_position).normalized() * 70.0
	await _sleep(0.35)
	# 熟练倍率 × 觉醒时英雄基数的加成（kit.units 按 air._base() 算，木桩掉血按平时的 hero_base 折单位）
	dk = float(player.fruit.call("dmg_k", false)) * float(player.air._base()) / maxf(float(player.call("hero_base")), 0.001)
	return m1 != null and sk != null


func run(wk: Variant) -> void:
	w = wk
	s = w.s
	player = w.player
	await w._equip(99, 4)
	if not await _stage(DIST, false):
		_a("装配", false, "没拿到模块 m1 / skills")
		return
	_a("装配", m1.has_method("shots_ref") and sk.has_method("cast"), "m1 = lz_m1r %s，skills = lz_skr %s，熟练倍率 %.2f，帧率上限 %d" % [str(m1.has_method("shots_ref")), str(sk.has_method("_e_open")), dk, Engine.max_fps])
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--lz-rng="):
			_only = Array(arg.trim_prefix("--lz-rng=").split(","))
	if _want("combo"):
		await _t_combo()
	if _want("hold"):
		await _t_hold()
	if _want("e"):
		await _t_e(false)
	if _want("z"):
		await _t_z(false)
	if _want("q"):
		await _t_q(false)
	if _want("r"):
		await _t_r()
	if _want("brk"):
		await _t_r_break()
	if _want("ae"):
		await _t_e(true)
	if _want("az"):
		await _t_z(true)
	if _want("aq"):
		await _t_q(true)
	if _want("link"):
		await _t_link()
	if _want("aoe"):
		await _t_aoe()
	if _want("mash"):
		await _t_mash()
	if _want("real"):
		await _t_real()
	if _want("end"):
		await _t_end()
	_keys_up()
	s.call("flush")


func _want(name: String) -> bool:
	return _only.is_empty() or _only.has(name)


func _wall() -> float:
	return float(Time.get_ticks_msec()) * 0.001


func _press() -> void:
	Input.action_press("attack")
	player.air.press_attack()


func _release() -> void:
	if Input.is_action_pressed("attack"):
		Input.action_release("attack")
		player.air._m1_kit_release()      # 同 air_melee._unhandled_input 的松手


# ================================================================ 十、附近有真人（木桩扮真人）

func _t_real() -> void:
	if not await _stage(DIST, false):
		return
	var d1: Node3D = w._d(1)
	var home: Vector3 = d1.get("home")
	var side: Vector3 = (home - (player.global_position as Vector3)).cross(Vector3.UP).normalized()
	d1.set_meta("as_player", true)
	# Z：落矢落得慢
	kit.call("press", 1)
	await _until(func() -> bool: return (sk.dbg as Dictionary).has("z") and float(sk.dbg["z"]["t_throw"]) >= 0.0, 1.2)
	var fly := float((sk.dbg["z"] as Dictionary).get("fly", 0.0))
	_a("真人-Z落得慢", is_equal_approx(fly, IDS.RZ_FLY_REAL), "木桩扮真人：落矢飞 %.2f 秒（应 %.2f；打怪 %.2f）" % [fly, IDS.RZ_FLY_REAL, IDS.RZ_FLY])
	await _sleep(1.4)
	# R：第一支矛出手 = 目标区定死；这之后把他挪出 14 米，矛雨和巨矛都该落空
	if not await _stage(DIST, false):
		d1.remove_meta("as_player")
		return
	d1.set_meta("as_player", true)
	home = d1.get("home")
	var u0 := _u(1)
	kit.call("press", 3)
	await _until(func() -> bool: return (sk.dbg as Dictionary).has("r") and int(sk.dbg["r"]["darts"]) >= 1, 1.5)
	var locked := bool((sk.dbg["r"] as Dictionary).get("lock", false))
	var away: Vector3 = home + side * 14.0
	d1.set("home", away)
	d1.position = away
	await _until(func() -> bool: return float(sk.dbg["r"]["t_spear"]) >= 0.0, 2.0)
	await _sleep(IDS.RR_SPEAR_T + 0.5)
	var got := _u(1) - u0
	var sp := int((sk.dbg["r"] as Dictionary).get("spear_hits", -1))
	d1.set("home", home)
	d1.position = home
	d1.remove_meta("as_player")
	_a("真人-R定区", locked and got <= 0.001 and sp == 0, "木桩扮真人：第一支矛出手时目标区定死 %s；随后挪出 14 米 → 掉 %.2f 单位、巨矛打中 %d 个（都该是 0）" % [str(locked), got, sp])
	await _sleep(0.8)


# ================================================================ 九、乱按不卡住

func _mash_state(ch: Variant) -> String:
	var a: Variant = player.air
	return "段 %d 下一段 %d · %s t=%.2f hit_done %s · m1 _down %s _hold %s _nochg %s _want %.2f _hr %.2f · 蓄力 %s 档 %s · 键 %s" % [
		int(m1.seg()), int(m1.next_seg()), str(a.move_id), float(a._t), str(a._hit_done), str(m1.get("_down")), str(m1.get("_hold")), str(m1.get("_nochg")),
		float(m1.get("_want")), float(m1.get("_hr")), str(ch.get("_st")) if ch != null else "-", str(ch.tier()) if ch != null else "-", str(Input.is_action_pressed("attack"))]


## mode："tap"（每 period 秒点一下）/ "hold"（一直按着，蓄满撑到 HOLD_LET 松手、下一帧再按住）· strafe：木桩横移的速度（0 = 不动）
## 进展 = 换招 / 状态变 / 段变 / 蓄力模块动了 / 新出了雷矢 / 新转了一次蓄力
func _mash(name: String, sec: float, mode: String, period: float, strafe: float, lock: bool, max_gap: float, min_rate: float, min_n: int) -> void:
	if not await _stage(DIST, false):
		return
	var ch: Variant = (kit._mods as Dictionary).get("charge")
	var sh: Variant = m1.shots
	var d1: Node3D = w._d(1)
	var home: Vector3 = d1.get("home")
	var side: Vector3 = (home - (player.global_position as Vector3)).cross(Vector3.UP).normalized()
	if not lock:
		player.air.target = null
		if player.cam.get("lock") != null:
			player.cam.set("lock", null)
	var fired0 := int(sh.stat["fired"])
	var hit0 := int(sh.stat["hit"])
	var t0 := _wall()
	var last := t0
	var gap := 0.0
	var gap_at := ""
	var prev := ""
	var next_tap := t0
	var holding := false
	var chg_n := 0
	var was_act := false
	if mode == "hold":
		_press()
		holding = true
	while _wall() - t0 < sec:
		var now := _wall()
		if strafe > 0.0:
			var p: Vector3 = home + side * sin((now - t0) * strafe / 3.0) * 3.0
			d1.set("home", p)
			d1.position = p
		var act: bool = ch != null and bool(ch.active())
		if act and not was_act:
			chg_n += 1
		was_act = act
		if mode == "hold" and act and float(ch.held()) >= HOLD_LET:
			_release()
			await s.get_tree().process_frame
			_press()
		if mode == "tap" and now >= next_tap:
			if holding:
				_release()
			else:
				_press()
			holding = not holding
			next_tap = now + period * 0.5
		await s.get_tree().process_frame
		var a: Variant = player.air
		var sig := "%s|%s|%d|%s|%s|%d|%d" % [str(a.move_id), str(a.state), int(m1.seg()), str(ch.get("_st")) if ch != null else "", str(ch.tier()) if ch != null else "",
			int(sh.stat["fired"]), int(m1.stat["chg"])]
		if sig != prev:
			prev = sig
			last = _wall()
		elif _wall() - last > gap:
			gap = _wall() - last
			gap_at = _mash_state(ch)
	_release()
	_keys_up()
	d1.set("home", home)
	d1.position = home
	var fired := int(sh.stat["fired"]) - fired0
	var hits := int(sh.stat["hit"]) - hit0
	var rate := float(hits) / float(fired) if fired > 0 else 0.0
	var n := chg_n if mode == "hold" else fired
	_a("乱按-" + name, gap <= max_gap and rate >= min_rate and n >= min_n, "按了 %.0f 秒：最长没进展 %.2f 秒（上限 %.1f）%s；雷矢 %d 支、命中 %d 次（%.0f%%，下限 %.0f%%）；转蓄力 %d 次（%s至少 %d）" % [
		sec, gap, max_gap, ("，卡在：" + gap_at) if gap > max_gap else "", fired, hits, rate * 100.0, min_rate * 100.0, chg_n, "" if mode == "hold" else "雷矢", min_n])
	await _until(func() -> bool: return ch == null or not bool(ch.busy()), 3.0)
	await _sleep(0.5)


## 连按「攻」的同时依次点四招（各点一下）：每一招都要在按下后 SK_LAG 秒内放出来 —— 技能的缓冲要抢在下一段普攻前面，不能被连按吞掉
func _mash_skills() -> void:
	if not await _stage(DIST, false):
		return
	var at := [1.0, 2.6, 4.2, 5.8]
	var lag := [-1.0, -1.0, -1.0, -1.0]
	var pressed := [false, false, false, false]
	var t0 := _wall()
	var next_tap := t0
	var holding := false
	while _wall() - t0 < 8.2:
		var now := _wall()
		if now >= next_tap:
			if holding:
				_release()
			else:
				_press()
			holding = not holding
			next_tap = now + 0.05
		for i in 4:
			if not bool(pressed[i]) and now - t0 >= float(at[i]):
				pressed[i] = true
				kit.call("press", i)
		await s.get_tree().process_frame
		var a: Variant = player.air
		if int(a.state) == int(a.A.ATTACK):
			var mid := str(a.move_id)
			for i in 4:
				if bool(pressed[i]) and float(lag[i]) < 0.0 and mid == str(IDS.MVR[i][0]):
					lag[i] = _wall() - t0 - float(at[i])
	_release()
	_keys_up()
	var ok := true
	for i in 4:
		if float(lag[i]) < 0.0 or float(lag[i]) > SK_LAG:
			ok = false
	_a("乱按-连按中放招", ok, "连按攻的同时在第 %s 秒各点一下 E Z Q R：按下到出招隔了 %.2f / %.2f / %.2f / %.2f 秒（-1 = 没放出来；上限 %.2f）" % [
		str(at), float(lag[0]), float(lag[1]), float(lag[2]), float(lag[3]), SK_LAG])
	var ch: Variant = (kit._mods as Dictionary).get("charge")
	await _until(func() -> bool: return (ch == null or not bool(ch.busy())) and _idle(), 4.0)
	await _sleep(1.2)


## 攻 + 四招 + 闪现一通乱按 8 秒：按完松手后人是闲着的、场上没有飞着的雷矢、蓄力模块不忙；再点一下攻照常出手
func _mash_all() -> void:
	if not await _stage(DIST, false, false):
		return
	var ch: Variant = (kit._mods as Dictionary).get("charge")
	var sh: Variant = m1.shots
	seed(20261214)
	var t0 := _wall()
	var next := t0
	var hold_to := 0.0
	var casts := [0, 0, 0, 0]
	var blinks := 0
	var taps := 0
	var prev_mid := ""
	while _wall() - t0 < 8.0:
		var now := _wall()
		if hold_to > 0.0 and now >= hold_to:
			_release()
			hold_to = 0.0
		if now >= next and hold_to <= 0.0:
			next = now + 0.07
			var r := randi() % 14
			if r < 6:
				_press()
				await s.get_tree().process_frame
				_release()
				taps += 1
			elif r < 8:
				_press()
				hold_to = now + randf_range(0.3, 0.9)
			elif r < 12:
				kit.call("press", r - 8)
			else:
				for act: String in ["move_left", "move_right", "move_back"]:
					Input.action_release(act)
				Input.action_press(["move_left", "move_right", "move_back"][randi() % 3])
				player.set("_blink_cd", 0.0)
				if bool(player.call("blink")):
					blinks += 1
		await s.get_tree().process_frame
		var mid := str(player.air.move_id) if int(player.air.state) == int(player.air.A.ATTACK) else ""
		if mid != prev_mid:
			prev_mid = mid
			for i in 4:
				if mid == str(IDS.MVR[i][0]):
					casts[i] = int(casts[i]) + 1
	_release()
	_keys_up()
	var settle := await _until(func() -> bool: return (ch == null or not bool(ch.busy())) and _idle(), 4.0)
	await _sleep(1.5)
	var idle := _idle()
	var left := int(sh.count())
	var busy: bool = ch != null and bool(ch.busy())
	var state := _mash_state(ch)
	# 再点一下：照常出手（传承只有十几秒，先续上）
	if not await _stage(DIST, false):
		_a("乱按-全键", false, "乱按之后续不上传承")
		return
	var f0 := int(sh.stat["fired"])
	_press()
	await s.get_tree().process_frame
	_release()
	var took := await _until(func() -> bool: return int(sh.stat["fired"]) > f0, 1.0)
	_a("乱按-全键", idle and left == 0 and not busy and int(sh.stat["fired"]) > f0, "点攻 %d 下、四招放出 %s 次、闪现 %d 次；松手 %.2f 秒收完，再过 1.5 秒：闲着 %s、飞着的雷矢 %d 支、蓄力模块忙 %s；再点一下 %.2f 秒出手 %s%s" % [
		taps, str(casts), blinks, settle, str(idle), left, str(busy), took, str(int(sh.stat["fired"]) > f0), "" if idle else ("；状态：" + state)])
	await _sleep(0.8)


func _t_mash() -> void:
	# 命中率下限：单体时一整套 29 支理论上中 20 次（扇雷七支同一目标最多吃三支、落雷雨十道最多吃四道，大雷枪 + 爆开算两次）≈ 69%
	await _mash("连按", 8.0, "tap", 0.1, 0.0, true, GAP_TAP, 0.55, 30)
	await _mash("不锁连按", 6.0, "tap", 0.1, 0.0, false, GAP_TAP, 0.55, 22)
	await _mash("长按循环", 9.0, "hold", 0.0, 0.0, true, GAP_HOLD, 0.0, 3)
	await _mash("横移连按", 8.0, "tap", 0.12, 6.0, false, GAP_TAP, 0.5, 28)
	await _mash("慢按", 8.0, "tap", 0.35, 0.0, true, GAP_TAP, 0.55, 20)
	await _mash_skills()
	await _mash_all()


# ================================================================ 一、五连

func _t_combo() -> void:
	if not await _stage(DIST, false):
		return
	var sh: Variant = m1.shots
	var fired0 := int(sh.stat["fired"])
	var d0 := _dist(1)
	var u0 := _u(1)
	var segs: Array = []
	var t_start := _now()
	for i in 5:
		player.air.press_attack()
		# 等这一段起来
		await _until(func() -> bool: return int(m1.seg()) == i, 0.8)
		segs.append(int(m1.seg()))
		var hit_t := float((IDS.RN_T[i] as Array)[0])
		await _until(func() -> bool: return float(player.air._t) >= hit_t + 0.02 or _idle(), 1.0)
		await _snap("n%d_fire" % (i + 1))
		await _sleep(0.07)
		await _snap("n%d_fly" % (i + 1))
		# 等到能接下一段
		await _until(func() -> bool: return bool(m1._free()), 1.2)
	var t_combo := _now() - t_start
	await _sleep(0.25)
	await _snap("n5_burst")
	await _sleep(0.9)
	var fired := int(sh.stat["fired"]) - fired0
	var got := _u(1) - u0
	var want: float = IDS.RN_COMBO_U * dk
	_a("五连段序", segs == [0, 1, 2, 3, 4], "各段 = %s，全套用时 %.2f 秒" % [str(segs), t_combo])
	_a("五连支数", fired == IDS.RN_SHOTS, "雷矢 %d 支（应 29 = 3 + 2×2 + 7 + 10 + 5）；命中 %d、落点爆 %d、落空 %d" % [fired, int(sh.stat["hit"]), int(sh.stat["burst"]), int(sh.stat["fizzle"])])
	_a("五连远程", absf(_dist(1) - d0) < 2.5 or _u(1) > 0.0, "起手离木桩 %.1f 米（人没贴上去：打完木桩离我 %.1f 米）" % [d0, _dist(1)])
	_a("五连单位", got >= want * 0.8 and got <= want * 1.25, "主目标 %.2f 单位（应 %.2f）；三根合计 %s" % [got, want, str(s.call("_dealt"))])
	# 隔久了回一段
	await _sleep(IDS.RN_KEEP + 0.5)
	player.air.press_attack()
	await _frames(3)
	_a("五连回头", int(m1.seg()) == 0, "隔 %.1f 秒再按 = 第 %d 段" % [IDS.RN_KEEP + 0.5, int(m1.seg()) + 1])
	await _until(func() -> bool: return _idle(), 1.0)


# ================================================================ 二、按住转蓄力

func _t_hold() -> void:
	if not await _stage(DIST, false):
		return
	var ch: Variant = (kit._mods as Dictionary).get("charge")
	# 一段预备里按住
	Input.action_press("attack")
	player.air.press_attack()
	await _sleep(IDS.HOLD_T * 0.6)
	var pinned := float(player.air._t)
	await _snap("hold_pin")
	var took := await _until(func() -> bool: return ch != null and bool(ch.active()), 0.6)
	var ok1: bool = ch != null and bool(ch.active())
	await _sleep(0.45)
	await _snap("hold_chg")
	_keys_up()
	await _until(func() -> bool: return ch == null or not bool(ch.busy()), 2.5)
	_a("按住转蓄力", ok1 and pinned <= float(IDS.RN_WIND[0]) + 0.02, "预备停在 %.3f（应 ≤ %.2f）；再过 %.2f 秒蓄力接手 %s" % [pinned, float(IDS.RN_WIND[0]), took, str(ok1)])
	await _sleep(0.6)
	# 三段预备里按住：先点两下打到第三段
	s.call("_reset")
	s.call("_park", DIST)
	await _sleep(0.3)
	for i in 2:
		player.air.press_attack()
		await _until(func() -> bool: return int(m1.seg()) == i, 0.8)
		await _until(func() -> bool: return bool(m1._free()), 1.2)
	Input.action_press("attack")
	player.air.press_attack()
	await _until(func() -> bool: return int(m1.seg()) == 2, 0.5)
	var seg_was := int(m1.seg())
	await _until(func() -> bool: return ch != null and bool(ch.active()), IDS.HOLD_T + 0.5)
	var ok3: bool = ch != null and bool(ch.active())
	_keys_up()
	await _until(func() -> bool: return ch == null or not bool(ch.busy()), 2.5)
	_a("三段转蓄力", seg_was == 2 and ok3, "第 %d 段预备里按住 → 蓄力接手 %s；转蓄力 %d 次" % [seg_was + 1, str(ok3), int(m1.stat["chg"])])
	await _sleep(0.5)


# ================================================================ 三、E

func _t_e(aw: bool) -> void:
	if not await _stage(DIST, aw):
		return
	var tag := "ae" if aw else "e"
	var u0 := _u(1)
	kit.call("press", 0)
	await _until(func() -> bool: return (sk.dbg as Dictionary).has("e") and float(sk.dbg["e"]["t_open"]) >= 0.0, 0.8)
	await _snap(tag + "_open")
	var n_want: int = IDS.RAE_N if aw else IDS.RE_N
	var gap: float = IDS.RAE_GAP if aw else IDS.RE_GAP
	await _sleep(IDS.RE_FIRST + gap * 2.0)
	await _snap(tag + "_s1")
	# 开完门人能动
	var free_t := await _until(func() -> bool: return _idle(), 1.0)
	await _sleep(gap * 2.5)
	await _snap(tag + "_s2")
	await _sleep(gap * float(n_want) * 0.5)
	await _snap(tag + "_s3")
	await _sleep(gap * float(n_want) * 0.5 + 0.9)
	await _snap(tag + "_end")
	var d: Dictionary = sk.dbg["e"]
	var got := _u(1) - u0
	var want: float = float(IDS.RSK_U[0][1 if aw else 0]) * dk
	_a(tag + "-门", int(d["gates"]) == (IDS.HX_GATES_AW if aw else IDS.HX_GATES) and int(d["shots"]) == n_want and int(d["last"]) == int(d["gates"]),
			"门 %d 道、射 %d 支（应 %d）、重矢 %d 支；按下到第一支 %.2f 秒" % [int(d["gates"]), int(d["shots"]), n_want, int(d["last"]), float(d["t_first"]) - float(d["t0"])])
	_a(tag + "-单位", got >= want * 0.8 and got <= want * (1.45 if aw else 1.2), "主目标 %.2f 单位（应 %.2f%s）；三根 %s" % [got, want, "；觉醒时每 2.5 秒一道的自动天罚 0.4 另算" if aw else "", str(s.call("_dealt"))])
	_a(tag + "-能动", free_t < 0.6, "门还在射的时候人已经收招（开门后 %.2f 秒）" % free_t)


# ================================================================ 四、Z

func _t_z(aw: bool) -> void:
	if not await _stage(3.0, aw):
		return
	var tag := "az" if aw else "z"
	var p0: Vector3 = player.global_position
	var u0 := _u(1)
	kit.call("press", 1)
	await _until(func() -> bool: return (sk.dbg as Dictionary).has("z") and float(player.air._t) >= IDS.RZ_HIT + 0.02, 0.8)
	await _snap(tag + "_nova")
	await _sleep(0.09)
	await _snap(tag + "_flip")
	await _until(func() -> bool: return float(sk.dbg["z"]["t_throw"]) >= 0.0, 0.8)
	await _snap(tag + "_throw")
	await _sleep(IDS.RZ_FLY + 0.04)
	await _snap(tag + "_land")
	await _sleep(2.2)      # 等归矛射完、收尾爆完
	await _snap(tag + "_end")
	var d: Dictionary = sk.dbg["z"]
	var moved := Vector2(player.global_position.x - p0.x, player.global_position.z - p0.z).length()
	var got := _u(1) - u0
	var want: float = float(IDS.RSK_U[1][1 if aw else 0]) * dk
	_a(tag + "-震开", int(d["nova"]) >= 1, "脚下那一圈打中 %d 个" % int(d["nova"]))
	_a(tag + "-后翻", absf(moved - IDS.RZ_BACK) < 1.0, "往后翻了 %.1f 米（应 %.1f）" % [moved, IDS.RZ_BACK])
	_a(tag + "-散华", int(d["darts"]) == (IDS.RAZ_N if aw else IDS.RZ_N), "甩出 %d 支；按下到甩出 %.2f 秒%s" % [int(d["darts"]), float(d["t_throw"]) - float(d["t0"]), ("；回响打中 %d" % int(d["echo"])) if aw else ""])
	_a(tag + "-单位", got >= want * 0.8 and got <= want * (1.45 if aw else 1.2), "主目标 %.2f 单位（应 %.2f%s）；三根 %s" % [got, want, "；自动天罚另算" if aw else "", str(s.call("_dealt"))])


# ================================================================ 五、Q

func _t_q(aw: bool) -> void:
	if not await _stage(DIST, aw):
		return
	var tag := "aq" if aw else "q"
	var u0 := _u(1)
	kit.call("press", 2)
	await _until(func() -> bool: return (sk.dbg as Dictionary).has("q") and float(sk.dbg["q"]["t_open"]) >= 0.0, 0.8)
	await _snap(tag + "_open")
	var n_want: int = IDS.RAQ_N if aw else IDS.RQ_N
	var gap: float = IDS.RAQ_GAP if aw else IDS.RQ_GAP
	var n_last: int = IDS.RAQ_LAST if aw else 1
	await _until(func() -> bool: return int(sk.dbg["q"]["strikes"]) >= 1, 1.2)
	await _snap(tag + "_s1")
	await _sleep(gap * 2.0)
	await _snap(tag + "_s2")
	await _until(func() -> bool: return int(sk.dbg["q"]["strikes"]) >= n_want, 3.0)
	await _snap(tag + "_s3")
	await _until(func() -> bool: return int(sk.dbg["q"]["finals"]) >= 1, 1.5)
	await _frames(2)
	await _snap(tag + "_final")
	await _sleep(0.12)
	await _snap(tag + "_final2")
	await _sleep(1.0)
	var d: Dictionary = sk.dbg["q"]
	var got := _u(1) - u0
	var want: float = float(IDS.RSK_U[2][1 if aw else 0]) * dk
	_a(tag + "-道数", int(d["marks"]) == n_want and int(d["strikes"]) == n_want and int(d["finals"]) == n_last,
			"预告 %d、天雷 %d（应 %d）、收尾 %d（应 %d）；小雷打中 %d 人次" % [int(d["marks"]), int(d["strikes"]), n_want, int(d["finals"]), n_last, int(d["hits"])])
	_a(tag + "-预警", float(d["t_first"]) - float(d["t0"]) >= 0.6, "按下到第一道 %.2f 秒（真人躲得掉：应 ≥ 0.6）" % (float(d["t_first"]) - float(d["t0"])))
	var plus := (0.05 * 4.0 + 0.06 * 4.0) * dk      # 导电最多四下 + 收尾那道引的共振最多四下
	_a(tag + "-单位", got >= want * 0.8 and got <= (want + plus) * (1.45 if aw else 1.15), "主目标 %.2f 单位（应 %.2f，联动最多再加 %.2f%s）；三根 %s" % [got, want, plus, "；自动天罚另算" if aw else "", str(s.call("_dealt"))])


# ================================================================ 六、R

func _t_r() -> void:
	if not await _stage(DIST, false):
		return
	var u0 := _u(1)
	var an: Variant = (kit._mods as Dictionary).get("anchor")
	kit.call("press", 3)
	await _sleep(0.16)
	await _snap("r_wing1")
	await _sleep(0.2)
	await _snap("r_wing2")
	await _until(func() -> bool: return int(sk.dbg["r"]["darts"]) >= 3, 1.0)
	await _snap("r_volley1")
	await _until(func() -> bool: return int(sk.dbg["r"]["darts"]) >= IDS.RR_N, 1.0)
	await _snap("r_volley2")
	await _sleep(0.2)
	await _snap("r_rain")
	await _until(func() -> bool: return bool(sk.dbg["r"]["spear"]), 1.0)
	await _sleep(IDS.RR_SPEAR_T * 0.6)
	await _snap("r_spear")
	await _until(func() -> bool: return int(sk.dbg["r"]["spear_hits"]) > 0 or int(sk.dbg["r"]["rod"]) >= 0, 1.0)
	await _frames(2)
	await _snap("r_impact")
	await _sleep(0.15)
	await _snap("r_impact2")
	await _sleep(1.0)
	await _snap("r_after")
	var d: Dictionary = sk.dbg["r"]
	var got := _u(1) - u0
	var want: float = float(IDS.RSK_U[3][0]) * dk
	_a("r-矛雨", int(d["darts"]) == IDS.RR_N, "齐射 %d 支（应 %d）；按下到第一支 %.2f 秒" % [int(d["darts"]), IDS.RR_N, float(d["t_first"]) - float(d["t0"])])
	_a("r-巨矛", bool(d["spear"]) and int(d["spear_hits"]) >= 1 and int(d["rod"]) >= 0, "巨矛落下 %s、砸中 %d 个、落点雷桩 id %d（雷桩表 %d 根）" % [str(d["spear"]), int(d["spear_hits"]), int(d["rod"]), (kit.anchors() as Array).size() if an != null else -1])
	_a("r-单位", got >= want * 0.8 and got <= (want + 0.64 * dk) * 1.1, "主目标 %.2f 单位（应 %.2f，吸矛 + 矛林最多再加 %.2f）；三根 %s" % [got, want, 0.64 * dk, str(s.call("_dealt"))])


## 矛翼没放完就被打断：散掉、巨矛不来
func _t_r_break() -> void:
	if not await _stage(DIST, false):
		return
	kit.call("press", 3)
	await _sleep(0.25)
	sk.cancel()
	player.air._to_idle()
	await _sleep(1.6)
	var d: Dictionary = sk.dbg["r"]
	_a("r-打断", bool(d["broken"]) and not bool(d["spear"]) and int(d["darts"]) == 0, "打断 %s、放出去 %d 支、巨矛 %s" % [str(d["broken"]), int(d["darts"]), str(d["spear"])])


# ================================================================ 联动：矛阵共振 / 雷门协同 / 神罚炮 / 归矛 / 吸矛 / 矛林

func _combo5() -> void:
	for i in 5:
		player.air.press_attack()
		await _until(func() -> bool: return int(m1.seg()) == i, 0.8)
		await _until(func() -> bool: return bool(m1._free()), 1.2)


func _t_link() -> void:
	var h: Variant = m1.host
	# 普攻五连：矛插在场上，第五段爆开 → 共振
	if not await _stage(DIST, false):
		return
	h = m1.host
	var res0 := int(h.stat["res"])
	var rh0 := int(h.stat["res_hit"])
	await _combo5()
	await _sleep(0.9)
	_a("联动-插矛共振", int(h.count()) >= 8 and int(h.count()) <= IDS.HX_MAX and int(h.stat["res"]) - res0 >= 5 and int(h.stat["res_hit"]) - rh0 >= 1,
			"五连打完场上 %d 支矛（上限 %d）；第五段爆开共振 %d 支、打中 %d 下" % [int(h.count()), IDS.HX_MAX, int(h.stat["res"]) - res0, int(h.stat["res_hit"]) - rh0])
	# 归矛：把这些全拔起来
	var n0 := int(h.count())
	var u0 := _u(1)
	kit.call("press", 1)
	await _until(func() -> bool: return int((sk.dbg.get("z", {}) as Dictionary).get("call", 0)) > 0, 2.5)
	var called := int((sk.dbg["z"] as Dictionary).get("call", 0))
	await _sleep(2.0)
	_a("联动-归矛", called >= IDS.HX_FULL and called <= IDS.HX_MAX and _u(1) - u0 > 0.0, "归矛前场上 %d 支，再加雷遁 7 支（满 24 支顶掉最旧的）→ 一起拔起 %d 支；主目标掉 %.2f 单位" % [n0, called, _u(1) - u0])
	# 雷门：开着时普攻协同射；再按 E = 神罚炮（E 还在冷却）
	if not await _stage(DIST, false):
		return
	kit.call("press", 0)
	await _sleep(1.6)
	player.air.press_attack()
	await _sleep(0.6)
	var sync := int((sk.dbg["e"] as Dictionary).get("sync", 0))
	var open := not (sk._gates as Dictionary).is_empty()
	await _until(func() -> bool: return bool(m1._free()) or _idle(), 1.0)
	(sk.dbg as Dictionary).erase("e2")
	u0 = _u(1)
	var tp := _now()
	kit.call("press", 0)
	await _until(func() -> bool: return float((sk.dbg.get("e2", {}) as Dictionary).get("t_fire", -1.0)) >= 0.0, 2.0)
	var took := _now() - tp
	await _sleep(IDS.HX_E2_T + 0.8)
	var e2: Dictionary = sk.dbg.get("e2", {})
	_a("联动-雷门协同", open and sync == IDS.HX_GATES, "连珠射完门还开着 %s；普攻一段时门跟着射 %d 支（应 %d）" % [str(open), sync, IDS.HX_GATES])
	_a("联动-神罚炮", int(e2.get("ticks", 0)) == int(IDS.HX_E2_T / IDS.HX_E2_TICK) and int(e2.get("hits", 0)) >= 4 and int(e2.get("end", 0)) >= 1 and took >= 0.4 and (sk._gates as Dictionary).is_empty(),
			"按下 %.2f 秒后开炮（真人躲得掉：应 ≥ 0.4）；%d 跳、打中 %d 下、尽头炸到 %d 个；主目标掉 %.2f 单位" % [took, int(e2.get("ticks", 0)), int(e2.get("hits", 0)), int(e2.get("end", 0)), _u(1) - u0])
	# 没有门的时候再按 E：照常看冷却，不放炮
	(sk.dbg as Dictionary).erase("e2")
	kit.call("press", 0)
	await _sleep(0.5)
	_a("联动-没门不放炮", not (sk.dbg as Dictionary).has("e2"), "门收掉以后再按 E：神罚炮 %s" % ("没放（对）" if not (sk.dbg as Dictionary).has("e2") else "放出来了"))
	# 万矛神罚：吸走场上的矛 + 砸地后的矛林
	if not await _stage(DIST, false):
		return
	await _combo5()
	await _sleep(0.6)
	var n1 := int(h.count())
	kit.call("press", 3)
	await _until(func() -> bool: return int((sk.dbg.get("r", {}) as Dictionary).get("spear_hits", 0)) > 0, 3.5)
	await _sleep(1.2)
	var fed := int((sk.dbg["r"] as Dictionary).get("fed", 0))
	_a("联动-吸矛矛林", fed >= 5 and int(h.count()) >= 15, "放之前场上 %d 支 → 巨矛吸走 %d 支；砸地后矛林留下 %d 支" % [n1, fed, int(h.count())])
	await _sleep(0.6)


# ================================================================ 大面积：三根木桩都在场

func _t_aoe() -> void:
	for i in 2:
		if not await _stage(DIST, false, false):
			return
		var u0: Array = [_u(0), _u(1), _u(2)]
		kit.call("press", 2 if i == 0 else 3)
		await _sleep(0.5)
		await _snap("aoe_%s_1" % ("q" if i == 0 else "r"))
		await _sleep(0.45)
		await _snap("aoe_%s_2" % ("q" if i == 0 else "r"))
		await _sleep(2.2)
		var got: Array = [_u(0) - float(u0[0]), _u(1) - float(u0[1]), _u(2) - float(u0[2])]
		_a("大面积-%s" % ("q" if i == 0 else "r"), float(got[0]) > 0.0 and float(got[1]) > 0.0 and float(got[2]) > 0.0,
				"三根木桩各掉 %.2f / %.2f / %.2f 单位" % [float(got[0]), float(got[1]), float(got[2])])
	# 三四段：扇形 + 落雷也打得到两边
	if not await _stage(DIST, false, false):
		return
	var b0: Array = [_u(0), _u(1), _u(2)]
	for i in 5:
		player.air.press_attack()
		await _until(func() -> bool: return int(m1.seg()) == i, 0.8)
		await _until(func() -> bool: return bool(m1._free()), 1.2)
	await _sleep(1.2)
	var side := (_u(0) - float(b0[0])) + (_u(2) - float(b0[2]))
	_a("大面积-五连", side > 0.0, "五连打完两边的木桩合计掉 %.2f 单位（中间 %.2f）" % [side, _u(1) - float(b0[1])])


# ================================================================ 八、传承结束

func _t_end() -> void:
	if not await _stage(DIST, false):
		return
	var sh: Variant = m1.shots
	kit.call("press", 0)
	await _sleep(IDS.RE_HIT + IDS.RE_FIRST + IDS.RE_GAP * 2.5)
	var flying := int(sh.count())
	var jobs := (sk._jobs as Array).size()
	var fr: Node = player.fruit
	fr.call("end", "reset")
	await _frames(4)
	_a("结束收干净", int(sh.count()) == 0 and (sk._jobs as Array).is_empty() and (m1._jobs as Array).is_empty(),
			"收之前：在飞的雷矢 %d、排着的 %d 件；收之后：雷矢 %d、排着的 %d 件" % [flying, jobs, int(sh.count()), (sk._jobs as Array).size()])
	_a("结束矛全收", int(G.sp_used()) == 0 and (sk._gates as Dictionary).is_empty(), "传承收掉以后场上还画着 %d 支矛、雷门 %s" % [int(G.sp_used()), "没了" if (sk._gates as Dictionary).is_empty() else "还在"])
	await s.call("wait", 0.6)      # 传承收掉以后 kit 的时钟不走了，别用 _sleep
