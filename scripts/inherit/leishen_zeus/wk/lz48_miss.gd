extends RefCounted
## 雷神宙斯走查分片 lz48_miss（2026-12-07）：S1 打空以后的几条路 —— 插地 / 悬空 → 追矛 → 拔起收手（12-07 起不再自动接 S1，再点一下才出）；长按召矛（接住转蓄力 / 路上的轻击 / 回手路上按键锁存）；
## 觉醒打空自己飞回（模块 lz_m1.gd；DESIGN 第四节的追矛 / 召矛两行 + 第二节转移表里 S1 相关的边）。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_miss --v2 -- --tsb-show=yujian --tsb-only=lz48_miss --touch
## 输入口同 lz48_m1.gd：点按 = press_attack()；按住 = Input.action_press("attack") + press_attack()，松手 = action_release + kit.m1_release()。
## 「打空」的做法：矛离脚以后把锁着的木桩临时标成不在场（alive = false，飞行判定和锁定都认这个），矛穿过去飞到打空的落点，再把木桩放回来。
## 每条一行 `lz48 miss-<名> PASS/FAIL：量到的数`。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const TOL := 0.12
const MINE := "lz48_m1"        # = lz_m1.NODE_META

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var m: Variant
var dk := 1.0
var f0 := Vector3.FORWARD
var s0 := Vector3.RIGHT
var _extra: Array = []


# ================================================================ 小工具

func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 miss-%s %s：%s" % [name, w._pf(ok), got])


func _frames(n: int) -> void:
	for i in n:
		await s.get_tree().process_frame


func _now() -> float:
	return float(kit.now())


func _until(cond: Callable, max_sec: float) -> float:
	var t0 := _now()
	while not bool(cond.call()) and _now() - t0 < max_sec:
		await s.get_tree().process_frame
	return _now() - t0


func _sleep(sec: float) -> void:
	var t0 := _now()
	while _now() - t0 < sec:
		await s.get_tree().process_frame


func _st() -> int:
	return int(kit.spear_state())


func _stn() -> String:
	return str(IDS.SP_NAMES[_st()])


func _lost(d: Node3D) -> float:
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _near(a: float, b: float, tol := TOL) -> bool:
	return absf(a - b) <= maxf(absf(b) * tol, 0.004)


func _in(v: float, lo: float, hi: float) -> bool:
	return v >= lo and v <= hi


func _mi(name: String, from := 0) -> int:
	var mk: Array = m.marks
	for i in range(from, mk.size()):
		if str((mk[i] as Array)[0]) == name:
			return i
	return -1


func _mk(name: String, from := 0) -> Array:
	var i := _mi(name, from)
	return (m.marks[i] as Array) if i >= 0 else []


func _wait_mark(name: String, max_sec: float, from := 0) -> Array:
	await _until(func() -> bool: return _mi(name, from) >= 0, max_sec)
	return _mk(name, from)


func _t(mark: Array) -> float:
	return float(mark[1]) if mark.size() >= 2 else -1.0


func _d(mark: Array) -> Dictionary:
	return (mark[3] as Dictionary) if mark.size() >= 4 else {}


func _tap() -> void:
	player.air.press_attack()


func _press_hold() -> void:
	Input.action_press("attack")
	player.air.press_attack()


func _let_go() -> void:
	if Input.is_action_pressed("attack"):
		Input.action_release("attack")
		kit.call("m1_release")


func _chg() -> Variant:
	return (kit._mods as Dictionary).get("charge")


func _chg_busy() -> bool:
	var c: Variant = _chg()
	return c != null and c.has_method("busy") and bool(c.busy())


func _dummy(pos: Vector3, as_player: bool) -> Node3D:
	var d: Node3D = s.call("_gulp_dummy", pos, as_player)
	_extra.append(weakref(d))
	return d


func _free_extra() -> void:
	for wr: WeakRef in _extra:
		var d: Variant = wr.get_ref()
		if d != null and is_instance_valid(d):
			(d as Node).queue_free()
	_extra.clear()


## 木桩临时不在场 / 放回来（不碰它的血和位置）
func _away(d: Node3D, on: bool) -> void:
	d.set("alive", not on)
	d.set("_respawn", 99.0 if on else 0.0)


func _floor(p: Vector3) -> float:
	return float(kit.floor_y(p))


## 回到干净的起点：传承开着（aw = 觉醒着）、主矛在手、站在中间木桩正前方 dist 米、离地 up 米（木桩也抬到同样高）、锁着它
func _setup(dist: float, up := 0.0, aw := false) -> bool:
	_let_go()
	s.call("_reset")
	var d1: Node3D = w._d(1)
	_away(d1, false)
	if not await w._keep(aw):
		return false
	kit = w.kit
	var fr: Node = player.fruit
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 60.0))
	m = (kit._mods as Dictionary).get("m1")
	if m == null:
		_a("模块", false, "kit._mods 里没有 m1")
		return false
	await _until(func() -> bool: return not _chg_busy(), 4.0)
	await _until(func() -> bool: return Engine.time_scale > 0.99, 1.5)
	s.call("_park", dist)
	await s.call("wait", 0.3)
	await _until(func() -> bool: return int(player.air.state) != int(player.air.A.ATTACK) or str(player.air.move_id) != IDS.MV_EAT, 3.0)
	if int(player.air.state) == int(player.air.A.ATTACK):
		player.air._to_idle()
	if _st() != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND, null, Vector3.INF, {"force": true, "quiet": true})
	if kit.ledger != null:
		kit.ledger.clear()
	kit.hold_life(false)
	var yaw := atan2(-f0.x, -f0.z)
	var home: Vector3 = d1.get("home")
	d1.position = home + Vector3(0.0, up, 0.0)
	player.global_position = home - f0 * dist + Vector3(0.0, 0.6 + up, 0.0)
	player.velocity = Vector3.ZERO
	player.face_now(yaw)
	player.cam.snap(yaw, player.cam.PITCH_DEFAULT, player.cam.zoom)
	player.air.target = d1
	await _frames(3)
	m.clear()
	m.marks.clear()
	dk = float(fr.call("dmg_k", false))
	return true


## 点按 S1，矛离脚后让木桩不在场，等矛落定。返回 s1_miss 那条记录（没等到 = []）
func _throw_miss() -> Array:
	var d1: Node3D = w._d(1)
	_tap()
	var lv := await _wait_mark("s1_leave", 1.0)
	if lv.is_empty():
		return []
	_away(d1, true)
	var ms := await _wait_mark("s1_miss", 1.5)
	_away(d1, false)
	d1.position = d1.get("home")
	player.air.target = d1
	return ms


# ================================================================ 入口

func run(walk: Variant) -> void:
	w = walk
	s = w.s
	player = w.player
	var d0: Node3D = w._d(0)
	var d2: Node3D = w._d(2)
	s0 = ((d2.get("home") as Vector3) - (d0.get("home") as Vector3))
	s0.y = 0.0
	s0 = s0.normalized()
	f0 = Vector3.UP.cross(s0).normalized()
	await _t_ground()
	await _t_hang()
	await _t_free_summon()
	await _t_free_fly()
	await _t_summon_hit()
	await _t_aw_return()
	await _t_leftover()
	_let_go()
	_free_extra()
	_away(w._d(1), false)
	if kit != null and _st() != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND, null, Vector3.INF, {"force": true, "quiet": true})
	s.call("flush")


## 追矛 → 拔起收手 → 再点才出 S1 的那一段（两条路共用）：返回 [过没过, 说明]
func _fetch_then_s1(tag: String) -> Array:
	var d1: Node3D = w._d(1)
	var sp: Vector3 = kit.spear_pos()
	var dist := sp.distance_to(player.center())
	var before := _lost(d1)
	var i0: int = (m.marks as Array).size()
	_tap()
	var fs := await _wait_mark("fetch_start", 0.6, i0)
	var go := await _wait_mark("fetch_go", 0.6, i0)
	if tag != "":
		await _frames(1)
		await s.call("snap", tag + "_2")
	var pull := await _wait_mark("fetch_pull", 1.0, i0)
	if fs.is_empty() or pull.is_empty():
		return [false, "没追到（主矛 %s）" % _stn()]
	var gap := sp.distance_to(player.center())
	# 2026-12-07 用户：「第一段没命中、过去捡矛后又自动攻击了」→ 拔起来就收手：之后 0.7 秒里不该自己出 S1、矛在手里
	var auto_s1 := await _wait_mark("s1_start", 0.7, i0)
	if tag != "":
		await s.call("snap", tag + "_3")
	var in_hand := _st() == IDS.SP_HAND
	var idle_ok: bool = int(player.air.state) != int(player.air.A.ATTACK)
	# 再点一下才出 S1（正常起手：有沉身，不跳过）
	var i1: int = (m.marks as Array).size()
	_tap()
	var s1 := await _wait_mark("s1_start", 0.4, i1)
	var lv := await _wait_mark("s1_leave", 0.8, i1)
	var h1 := await _wait_mark("s1_hit", 1.0, i1)
	await _until(func() -> bool: return _st() == IDS.SP_IN_FOE, 0.5)
	var want_dash := clampf(dist / IDS.FETCH_SPEED, IDS.FETCH_MIN, IDS.FETCH_MAX)
	var t_fetch := _t(pull) - _t(fs)
	var got := _lost(d1) - before
	var ok := not go.is_empty() and _in(t_fetch, IDS.FETCH_SINK + want_dash - 0.03, IDS.FETCH_SINK + want_dash + 0.07) and absf(float(_d(pull)["moved"]) - (dist - 0.6)) < 0.8 and gap < 1.6 \
		and auto_s1.is_empty() and in_hand and idle_ok and not s1.is_empty() and not bool(_d(s1).get("skip", true)) and not lv.is_empty() and not h1.is_empty() \
		and _near(got, IDS.S1_U * dk) and _st() == IDS.SP_IN_FOE
	return [ok, "矛在 %.1f 米外：压身 + 冲 %.3f 秒（应 %.2f + %.3f），位移 %.2f 米，拔起时离矛 %.2f 米；拔起后 0.7 秒内自己出了 S1 %s（应 false）、矛在手里 %s、人回到待机 %s；再点一下才起 S1 %s（沉身没跳过 %s）、离脚 %s，这一矛命中木桩 %.3f 单位（应 %.3f），主矛 %s" % [
		dist, t_fetch, IDS.FETCH_SINK, want_dash, float(_d(pull)["moved"]), gap, str(not auto_s1.is_empty()), str(in_hand), str(idle_ok),
		str(not s1.is_empty()), str(not bool(_d(s1).get("skip", true))), str(not lv.is_empty()), got, IDS.S1_U * dk, _stn()]]


# ---------------------------------------------------------------- 一、打空 → 插地 → 追矛 → 接 S1

func _t_ground() -> void:
	if not await _setup(8.0):
		return
	var ms := await _throw_miss()
	if ms.is_empty():
		_a("打空插地", false, "矛没落定（主矛 %s）" % _stn())
		return
	var lv := _d(_mk("s1_leave"))
	var info: Dictionary = kit.spear_info()
	var pos: Vector3 = info["pos"]
	var from: Vector3 = lv["from"]
	var flat := Vector2(pos.x - from.x, pos.z - from.z).length()
	var stop := float(lv["stop"])
	var h := pos.y - _floor(pos)
	var fly_t := _t(ms) - _t(_mk("s1_leave"))
	await _frames(3)
	await s.call("snap", "lz48_miss_g_1")
	_a("打空插地", _st() == IDS.SP_IN_GROUND and not bool(info["hang"]) and absf(h) < 0.05 and bool(lv["tgt"]) and absf(stop - minf(IDS.SPEAR_MISS_MAX, from.distance_to(Proj.aim_of(w._d(1))) + IDS.SPEAR_MISS_ADD)) < 0.3
		and absf(flat - stop) < 0.8 and _in(fly_t, stop / IDS.S1_SPEED - 0.04, stop / IDS.S1_SPEED + 0.07),
		"目标躲开：矛飞过他再走 %.0f 米停下（共 %.2f 米，水平 %.2f 米，飞了 %.3f 秒）；停点离地 ≤ %.1f 米 → 贴地插住（主矛 %s，悬空 %s，高出地面 %.2f）" % [
		IDS.SPEAR_MISS_ADD, stop, flat, fly_t, IDS.SPEAR_HANG_H, _stn(), str(bool(info["hang"])), h])
	var r := await _fetch_then_s1("lz48_miss_g")
	_a("追矛接S1", bool(r[0]), str(r[1]))
	await _sleep(0.3)


# ---------------------------------------------------------------- 二、打空 → 悬空 → 追矛

func _t_hang() -> void:
	if not await _setup(8.0, 6.0):
		return
	var y0: float = player.global_position.y
	var ms := await _throw_miss()
	if ms.is_empty():
		_a("打空悬空", false, "矛没落定（主矛 %s）" % _stn())
		return
	var info: Dictionary = kit.spear_info()
	var pos: Vector3 = info["pos"]
	var h := pos.y - _floor(pos)
	await _frames(3)
	await s.call("snap", "lz48_miss_h_1")
	_a("打空悬空", _st() == IDS.SP_IN_GROUND and bool(info["hang"]) and h > IDS.SPEAR_HANG_H,
		"在离地 %.1f 米的空中打空：停点离地 %.2f 米（> %.1f）→ 钉在半空（主矛 %s，悬空 %s）" % [y0 - _floor(player.global_position), h, IDS.SPEAR_HANG_H, _stn(), str(bool(info["hang"]))])
	var r := await _fetch_then_s1("lz48_miss_h")
	_a("追悬空的矛", bool(r[0]), str(r[1]))
	await _sleep(0.3)


# ---------------------------------------------------------------- 三、没有目标的打空 → 长按召矛 → 接住还按着 = 转蓄力

func _t_free_summon() -> void:
	if not await _setup(8.0):
		return
	# 转身背对木桩：前面什么都没有
	var yaw := atan2(f0.x, f0.z)
	player.air.target = null
	player.face_now(yaw)
	player.cam.snap(yaw, player.cam.PITCH_DEFAULT, player.cam.zoom)
	# 2026-12-07 丢矛改成自动索敌（背后的也能锁）：这一条要的是「附近真的没人」，木桩先都退场
	var gone: Array = []          # [节点, 退出的组]
	for e: Node3D in Proj.targets(s.get_tree()):
		var gs: Array = []
		for g: String in ["enemies", "swordsmen", "air_foes", "combat_foes"]:
			if e.is_in_group(g):
				e.remove_from_group(g)
				gs.append(g)
		gone.append([e, gs])
	await _frames(3)
	_tap()
	var lv := await _wait_mark("s1_leave", 1.0)
	var ms := await _wait_mark("s1_miss", 1.5)
	for it: Array in gone:
		if is_instance_valid(it[0]):
			for g: String in it[1]:
				(it[0] as Node).add_to_group(g)
	if lv.is_empty() or ms.is_empty():
		_a("无目标打空", false, "矛没落定（主矛 %s）" % _stn())
		return
	var from: Vector3 = _d(lv)["from"]
	var pos: Vector3 = kit.spear_pos()
	_a("无目标打空", _st() == IDS.SP_IN_GROUND and not bool(_d(lv)["tgt"]) and float(_d(lv)["stop"]) <= IDS.SPEAR_MISS_FREE + 0.01 and from.distance_to(pos) <= IDS.SPEAR_MISS_FREE + 1.5,
		"前面没有目标：朝准星方向飞，预定 %.2f 米处停（上限 %.0f），实际落在 %.2f 米外（撞墙 / 触地 %s），主矛 %s" % [
		float(_d(lv)["stop"]), IDS.SPEAR_MISS_FREE, from.distance_to(pos), str(bool(_d(ms)["wall"])), _stn()])
	await _sleep(0.25)
	# 长按召矛
	var i0: int = (m.marks as Array).size()
	_press_hold()
	var sm := await _wait_mark("summon", 1.0, i0)
	var t_s := (_t(sm) - _t(_mk("press", i0))) if not sm.is_empty() else -1.0
	var st_s := _stn()
	await _frames(2)
	await s.call("snap", "lz48_miss_s_1")
	var t_back := await _until(func() -> bool: return _st() == IDS.SP_HAND, 1.5)
	var ct := await _wait_mark("summon_catch", 0.3, i0)
	await _frames(3)
	var c: Variant = _chg()
	var active: bool = c != null and c.has_method("active") and bool(c.active())
	await s.call("snap", "lz48_miss_s_2")
	_a("长按召矛", not sm.is_empty() and _in(t_s, IDS.HOLD_T - 0.02, IDS.HOLD_T + 0.06) and st_s == "RETURNING" and _mi("fetch_start", i0) < 0 and _st() == IDS.SP_HAND
		and t_back <= IDS.RET_SHAKE + IDS.RET_MAX + 0.25 and not ct.is_empty() and bool(_d(ct)["down"]) and active,
		"矛在地上按住真实 %.3f 秒（应 %.2f）→ 召矛（主矛 %s，没有追矛 %s）；抖 %.1f 秒 + 弧线飞回共 %.2f 秒到手（应 ≤ %.2f）；接住时还按着 → 0 过渡进凝雷 %s" % [
		t_s, IDS.HOLD_T, st_s, str(_mi("fetch_start", i0) < 0), IDS.RET_SHAKE, t_back, IDS.RET_SHAKE + IDS.RET_MAX, str(active)])
	_let_go()
	await _until(func() -> bool: return not _chg_busy(), 4.0)
	await _sleep(0.4)


# ---------------------------------------------------------------- 三之二（2026-12-07）：没有敌人 → 矛顺着准星飞远 → 追矛飞过去（空战飞扑运镜：镜头滞后 + 侧倾 + 拖尾）
## 用户：「第一次攻击飞出去的矛，周围没有敌人的话，矛的攻击朝向就跟随玩家准星的朝向，飞出去的距离可以远一点，好表现飞起来的镜头」
## 第一遍量（不截图）：矛的方向和准星差多少度、飞了多远；追矛路上镜头最多落后几米、侧倾几度、有没有拖尾；到了以后多久追上。
## 第二遍同样再来一次，路上按真实时间连拍 lz48_miss_f_0 ~ 5（看画面）。
func _no_foes() -> Array:
	var gone: Array = []
	for e: Node3D in Proj.targets(s.get_tree()):
		var gs: Array = []
		for g: String in ["enemies", "swordsmen", "air_foes", "combat_foes"]:
			if e.is_in_group(g):
				e.remove_from_group(g)
				gs.append(g)
		gone.append([e, gs])
	return gone


func _foes_back(gone: Array) -> void:
	for it: Array in gone:
		if is_instance_valid(it[0]):
			for g: String in it[1]:
				(it[0] as Node).add_to_group(g)


func _free_fly_once(shots: bool) -> Dictionary:
	if not await _setup(8.0, 10.0):
		return {}
	var yaw := atan2(f0.x, f0.z) - 0.6
	player.air.target = null
	player.face_now(yaw)
	player.cam.snap(yaw, 0.02, player.cam.zoom)     # 准星略高于地平线：顺着准星能飞满
	var gone := _no_foes()
	await _frames(3)
	var cb: Basis = player.cam.cam.global_basis
	var aim := -cb.z
	_tap()
	var lv := await _wait_mark("s1_leave", 1.0)
	var ms := await _wait_mark("s1_miss", 2.0)
	if lv.is_empty() or ms.is_empty():
		_foes_back(gone)
		return {"err": "矛没落定（主矛 %s）" % _stn()}
	var ldir: Vector3 = _d(lv)["dir"]
	var from: Vector3 = _d(lv)["from"]
	var pos: Vector3 = kit.spear_pos()
	await _sleep(0.2)
	var n0: int = int(player.cam.get("fly_n"))
	var i0: int = (m.marks as Array).size()
	_tap()
	var lag_max := 0.0
	var roll_max := 0.0
	var trail := false
	var t0 := _now()
	var k := 0
	while _now() - t0 < 1.2 and _mi("fetch_pull", i0) < 0:
		lag_max = maxf(lag_max, float(player.cam.get("fly_lag")))
		roll_max = maxf(roll_max, absf(float(player.cam.get("fly_roll"))))
		trail = trail or player.has_meta("fly_trail")
		if shots and _mi("fetch_go", i0) >= 0 and k < 6 and _now() - t0 > 0.08 * float(k) + 0.06:
			await s.call("snap", "lz48_miss_f_%d" % k)
			k += 1
		else:
			await s.get_tree().process_frame
	var pull := await _wait_mark("fetch_pull", 0.3, i0)
	var t_pull := _now()
	var catch_t := -1.0
	while _now() - t_pull < 1.5:
		roll_max = maxf(roll_max, absf(float(player.cam.get("fly_roll"))))
		if float(player.cam.get("fly_lag")) < 0.5 and catch_t < 0.0:
			catch_t = _now() - t_pull
		if shots and k < 8 and _now() - t_pull > 0.12 * float(k - 5):
			await s.call("snap", "lz48_miss_f_%d" % k)
			k += 1
		else:
			await s.get_tree().process_frame
		if catch_t >= 0.0 and (not shots or k >= 8):
			break
	_foes_back(gone)
	return {"ang": rad_to_deg(ldir.angle_to(aim)), "dist": from.distance_to(pos), "stop": float(_d(lv)["stop"]), "tgt": bool(_d(lv)["tgt"]),
		"fly": int(player.cam.get("fly_n")) - n0, "lag": lag_max, "roll": rad_to_deg(roll_max), "trail": trail, "pulled": not pull.is_empty(),
		"catch": catch_t, "fdist": float(_d(_mk("fetch_start", i0)).get("dist", 0.0)) if _mi("fetch_start", i0) >= 0 else -1.0}


func _t_free_fly() -> void:
	var r := await _free_fly_once(false)
	if r.is_empty():
		return
	if r.has("err"):
		_a("准星远掷", false, str(r["err"]))
		return
	_a("准星远掷", not bool(r["tgt"]) and float(r["ang"]) < 6.0 and float(r["dist"]) >= 40.0,
		"身边没有敌人：矛和准星方向差 %.1f°（< 6°），飞了 %.1f 米（预定 %.1f，≥ 40）" % [float(r["ang"]), float(r["dist"]), float(r["stop"])])
	_a("追矛飞扑运镜", bool(r["pulled"]) and int(r["fly"]) == 1 and float(r["lag"]) >= 5.0 and float(r["roll"]) >= 5.0 and bool(r["trail"]) and _in(float(r["catch"]), 0.0, 1.2),
		"追 %.1f 米：开了 %d 次飞扑镜头，取景中心最多落后 %.1f 米（≥ 5）、侧倾最大 %.1f°（≥ 5），拖尾 %s；到了 %.2f 秒后镜头追上（≤ 1.2）" % [
		float(r["fdist"]), int(r["fly"]), float(r["lag"]), float(r["roll"]), str(r["trail"]), float(r["catch"])])
	await _sleep(0.3)
	await _free_fly_once(true)
	await _sleep(0.3)


# ---------------------------------------------------------------- 四、召矛路上的轻击 + 回手路上按键锁存

func _t_summon_hit() -> void:
	if not await _setup(8.0):
		return
	var ms := await _throw_miss()
	if ms.is_empty():
		_a("召矛轻击", false, "矛没落定（主矛 %s）" % _stn())
		return
	await _sleep(0.3)
	# 弧线回手的路上摆一个木桩（召矛是抛物线，鼓出去的高度 = 距离 × RET_ARC：半路上地面的目标在弧线下面，够不着）
	var from: Vector3 = kit.spear_pos()
	var to: Vector3 = kit.hand_pos()
	var bulge := minf(from.distance_to(to) * IDS.RET_ARC, IDS.RET_ARC_MAX)
	var k := 0.6
	var on_arc := from.lerp(to, k * k) + Vector3.UP * sin(PI * k) * bulge
	var x := _dummy(on_arc - Vector3(0.0, 1.15, 0.0), false)
	var d1: Node3D = w._d(1)
	await _frames(3)
	var before_x := _lost(x)
	var before_1 := _lost(d1)
	var i0: int = (m.marks as Array).size()
	_press_hold()
	var sm := await _wait_mark("summon", 1.0, i0)
	_let_go()
	await _frames(2)
	_tap()                      # 回手路上按：锁存，接住当帧出 S1
	var st_tap := _stn()
	await _until(func() -> bool: return _st() != IDS.SP_RETURNING, 1.5)
	var t_hand := _now()
	var got_x := _lost(x) - before_x
	var got_1 := _lost(d1) - before_1
	var s1 := await _wait_mark("s1_start", 0.5, i0)
	var dt_s1 := (_t(s1) - t_hand) if not s1.is_empty() else -1.0
	_a("召矛轻击", not sm.is_empty() and _near(got_x, IDS.RET_U * dk) and got_1 < 0.001,
		"弧线上的木桩掉 %.3f 单位（应 %.3f = %.1f × 熟练 %.2f，只算一次）；弧线下面地上的中间木桩掉 %.3f（弧顶 %.1f 米，够不着）" % [got_x, IDS.RET_U * dk, IDS.RET_U, dk, got_1, bulge])
	_a("回手锁存", st_tap == "RETURNING" and not s1.is_empty() and _in(dt_s1, -0.05, 0.12) and _mi("summon_catch", i0) >= 0,
		"矛在回手路上（%s）按攻：锁存，到手后 %.3f 秒 S1 起手（应当帧；松着手所以没转蓄力）" % [st_tap, dt_s1])
	await _wait_mark("s1_hit", 1.0, i0)
	_free_extra()
	await _sleep(0.3)


# ---------------------------------------------------------------- 五、觉醒：打空 0.5 秒后自己飞回

func _t_aw_return() -> void:
	if not await _setup(8.0, 0.0, true):
		return
	if not bool(kit.aw()):
		_a("觉醒打空自回", false, "没觉醒上（kit.aw() = false）")
		return
	var ms := await _throw_miss()
	if ms.is_empty():
		_a("觉醒打空自回", false, "矛没落定（主矛 %s）" % _stn())
		return
	var t_ret := await _until(func() -> bool: return _st() == IDS.SP_RETURNING or _st() == IDS.SP_HAND, 1.5)
	var since := _now() - _t(ms)
	var t_home := await _until(func() -> bool: return _st() == IDS.SP_HAND, 1.5)
	_a("觉醒打空自回", _in(since, IDS.S1_AW_RETURN - 0.03, IDS.S1_AW_RETURN + 0.1) and _st() == IDS.SP_HAND and _mi("fetch_start") < 0,
		"觉醒中打空：落定后 %.3f 秒矛自己起飞（应 %.1f），再过 %.2f 秒回到手上（主矛 %s），不用追 %s（等了 %.2f）" % [
		since, IDS.S1_AW_RETURN, t_home, _stn(), str(_mi("fetch_start") < 0), t_ret])
	# 收掉觉醒：别带到后面的分片里
	player.air.awake_t = minf(float(player.air.awake_t), 0.05)
	await _sleep(0.4)


# ---------------------------------------------------------------- 六、远端画面 + 残留

## 场景里这枚传承的常驻画面节点（矛 / 雷影 / 雷桩 / 裂隙）：[[脚本名, 父节点名, 是不是 lz_m1 造的, 在不在远端组里]]
func _scan(n: Node, out: Array) -> void:
	for c: Node in n.get_children():
		if c.is_queued_for_deletion():
			continue
		var sc: Variant = c.get_script()
		var path := (sc as Script).resource_path if sc is Script else ""
		var file := path.get_file()
		if file in ["lz_spear.gd", "lz_shade.gd", "lz_rod.gd", "lz_tear.gd"]:
			out.append([file, str(c.get_parent().name), c.has_meta(MINE), c.is_in_group(IDS.REMOTE_GROUP), str(c.name), str(c.get_meta_list()), str(c.get_groups())])
			continue
		_scan(c, out)


func _mine_n(list: Array) -> int:
	var n := 0
	for e: Array in list:
		if bool(e[2]):
			n += 1
	return n


func _t_leftover() -> void:
	if not await _setup(8.0):
		return
	# ① 远端画面：这个模块的四个号各放一遍（平时 / 觉醒），不是我的子类型要放过去
	var gs: GDScript = load("res://scripts/inherit/leishen_zeus/lz_m1.gd")
	var c: Vector3 = player.center() + f0 * 2.0 + Vector3.UP * 1.5
	var took := 0
	var want := 0
	for aw_on: bool in [false, true]:
		for one: Array in [[IDS.FX_THROW, IDS.THROW_S1], [IDS.FX_THROW, IDS.THROW_S5],
				[IDS.FX_RUSH, IDS.RUSH_CHARGE], [IDS.FX_RUSH, IDS.RUSH_GO], [IDS.FX_RUSH, IDS.RUSH_SHORT], [IDS.FX_RUSH, IDS.RUSH_FETCH], [IDS.FX_RUSH, IDS.RUSH_ARRIVE],
				[IDS.FX_MELEE, 0], [IDS.FX_MELEE, 4], [IDS.FX_MELEE, IDS.MELEE_KICK], [IDS.FX_MELEE, IDS.MELEE_BACK],
				[IDS.FX_FORM, IDS.FORM_S5], [IDS.FX_FORM, IDS.FORM_S5_HOLD], [IDS.FX_FORM, IDS.FORM_S5_OFF]]:
			want += 1
			if bool(gs.call("remote_fx", int(one[0]), c, f0 * 10.0, IDS.roll(int(one[1]), 35, aw_on), Color.WHITE)):
				took += 1
	var pass_shade := not bool(gs.call("remote_fx", IDS.FX_THROW, c, f0 * 10.0, IDS.roll(IDS.THROW_SHADE, 35, false), Color.WHITE))
	var pass_line := not bool(gs.call("remote_fx", IDS.FX_THROW, c, f0 * 10.0, IDS.roll(IDS.THROW_LINE, 35, false), Color.WHITE))
	var pass_chg := not bool(gs.call("remote_fx", IDS.FX_FORM, c, f0, IDS.roll(IDS.FORM_CHG, 0, false), Color.WHITE))
	var pass_other := not bool(gs.call("remote_fx", IDS.FX_STICK, c, f0, 0.0, Color.WHITE))
	await _frames(2)
	var now_list: Array = []
	_scan(s.get_tree().root, now_list)
	var flying := _mine_n(now_list)
	await s.call("snap", "lz48_miss_r_1")
	await s.call("wait", 1.6)
	var later: Array = []
	_scan(s.get_tree().root, later)
	_a("远端画面", took == want and pass_shade and pass_line and pass_chg and pass_other and flying == 4 and _mine_n(later) == 0,
		"THROW（S1 / S5）· RUSH · MELEE · FORM（S5）%d 个子类型全接了 %d 个；影矛 / 归矛 / 蓄力的 FORM / 别的号放过去 %s；远端的飞矛画面 %d 把（应 4），1.6 秒后还剩 %d 把（应 0）" % [
		want, took, str(pass_shade and pass_line and pass_chg and pass_other), flying, _mine_n(later)])
	# ② 打一整套再结束传承：这个模块造的节点不许留下
	var d1: Node3D = w._d(1)
	_tap()
	await _wait_mark("s1_hit", 1.5)
	await _until(func() -> bool: return _st() == IDS.SP_IN_FOE, 0.5)
	_tap()
	await _wait_mark("s3_2", 2.5)
	_press_hold()
	await _wait_mark("s5_hover", 2.5)
	var mid: Array = []
	_scan(s.get_tree().root, mid)
	player.fruit.call("end", "reset")       # 悬着矛的时候传承结束
	_let_go()
	await s.call("wait", 1.5)
	var ts := Engine.time_scale
	var rest: Array = []
	_scan(s.get_tree().root, rest)
	var names: Array = []
	for e: Array in rest:
		names.append("%s@%s%s%s 名字 %s 记号 %s 组 %s" % [str(e[0]), str(e[1]), "（lz_m1 的）" if bool(e[2]) else "", "（远端组）" if bool(e[3]) else "", str(e[4]), str(e[5]), str(e[6])])
	_a("结束无残留", _mine_n(mid) == 1 and _mine_n(rest) == 0 and absf(ts - 1.0) < 0.01 and Proj.alive(d1),
		"S5 悬矛中传承结束：结束前这个模块的画面节点 %d 个（掌前的雷矛），结束 1.5 秒后还剩 %d 个（应 0），time_scale %.2f（应 1：慢动作放掉了）；这时场景里这枚传承别的常驻节点 %d 个 %s" % [
		_mine_n(mid), _mine_n(rest), ts, rest.size() - _mine_n(rest), str(names)])
