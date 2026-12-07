extends RefCounted
## 雷神宙斯走查分片 lz48_sk（2026-12-07）：四招 E / Z / Q / R 和觉醒版 E / Z / Q 的真机制（模块 lz_skills.gd）。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_sk --v2 -- --tsb-show=yujian --tsb-only=lz48_sk --touch
## 试剑台、面前三个木桩（中间那个 = d1，两侧各偏 3.4 米、再靠后 1.5 米）。伤害按「单位」量：木桩掉的血 ÷ 英雄基数，
## 期望 = 底数 × 熟练倍率（× 觉醒 1.3）。时间分两种：招式时间轴的量（判定时刻 / 收招）按战斗时钟累计（24 帧下和 60 帧一样），
## 预警这种真实时间的量按 kit.now()。量到的数都从真东西上读（木桩血量、人的位置、kit.anchors() / shades() / sent、模块的 dbg）。
## 量的东西：
##   E：没有锚点（落在锁定目标处，1.2）· 落点 = 按下那一刻（预警里走出圈不挨）· 一个锚点（插着矛的人 1.2 + 0.3、续麻痹、归矛）·
##      三个锚点（主矛 + 两根雷桩：中间那个吃主锚一道 + 其余合计一道 = 2.1，两侧各 0.6）
##   Z：持矛（三段之字、位移、突刺 0.9、起点留雷影）· 空手（主矛直线飞回再刺 0.7）· 打空（0.5 秒收招、收招里不能闪）
##   Q：自雷 0.6 · 窗口里挨打（无效化 + 闪到对方身后 + 反制 0.5 + 麻痹 + 0.4 秒收招）· 窗口外挨打（照常挨）· chip / 召唤物不触发 ·
##      破防的一下破架势 · 12 米外只无效化
##   R：落点 = 按下那一刻（目标之后挪开也不跟）· 后跃升高 · 预警 0.65 秒 · 1.6 · 立雷桩 · 升空时被打断 = 不掷
##   觉醒 E（三连 9 道、同一目标封顶 2.8、雷墙穿过 0.5）· 觉醒 Z（五段 5 × 0.35、回到起点、镜头 follow 目标）· 觉醒 Q（r 7 三连、每个目标 0.8、窗口到 0.7）
## 每条一行 `lz48 sk-<名> PASS/FAIL：量到的数`。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var sk: Variant               # 模块 lz_skills（kit._mods["skills"]）
var _extra: Array = []        # 这一片自己加的木桩（WeakRef）
var _ct := 0.0                # 战斗时钟累计（每帧开头加上一帧的 kit.cdt()）
var _tp := 0.0                # 上一次按键那一刻的 _ct
var _sky_mod: Variant = null   # 暂时摘下来的 lz_sky


# ================================================================ 小工具

func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 sk-%s %s：%s" % [name, w._pf(ok), got])


func _on_frame() -> void:
	if kit != null and is_instance_valid(kit):
		_ct += float(kit.cdt())


func _frames(n: int) -> void:
	for i in n:
		await s.get_tree().process_frame


func _now() -> float:
	return float(kit.now())


## 等到 cond 成立（最多 max_sec 真实秒）；返回等了多久（真实秒）
func _until(cond: Callable, max_sec: float) -> float:
	var t0 := _now()
	while not bool(cond.call()) and _now() - t0 < max_sec:
		await s.get_tree().process_frame
	return _now() - t0


func _st() -> int:
	return int(kit.spear_state())


func _stn() -> String:
	return str(IDS.SP_NAMES[_st()])


func _sent(off: int) -> int:
	return int((kit.sent as Dictionary).get(off, 0))


func _dbg(name: String) -> Dictionary:
	var d: Variant = (sk.dbg as Dictionary).get(name)
	return d if d is Dictionary else {}


func _lost(d: Node3D) -> float:
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _l3() -> Array:
	return [_lost(w._d(0)), _lost(w._d(1)), _lost(w._d(2))]


## 伤害倍率：熟练 ×（觉醒着 1.3）
func _k() -> float:
	return float(player.fruit.call("dmg_k", false)) * float(player.air._base()) / float(player.call("hero_base"))


func _near(got: float, want: float, tol := 0.06) -> bool:
	return absf(got - want) <= maxf(absf(want) * tol, 0.02)


func _in(v: float, lo: float, hi: float) -> bool:
	return v >= lo and v <= hi


## 木桩那一排的朝向（和人、镜头现在朝哪无关）：_side 沿着排（0 号 → 2 号），_fwd 是从停人的那一侧看过去的正前方
func _side() -> Vector3:
	var v: Vector3 = w._d(2).home - w._d(0).home
	v.y = 0.0
	return v.normalized()


func _fwd() -> Vector3:
	return Vector3.UP.cross(_side()).normalized()


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, float(kit.floor_y(p)), p.z)


func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _idle() -> bool:
	return int(player.air.state) == int(player.air.A.IDLE)


func _attacking(id: String) -> bool:
	return int(player.air.state) == int(player.air.A.ATTACK) and str(player.air.move_id) == id


func _rods() -> Array:
	var out: Array = []
	for a: Dictionary in kit.anchors():
		if str(a.get("kind", "")) == "rod":
			out.append(a)
	return out


func _dummy(pos: Vector3) -> Node3D:
	var d: Node3D = s.call("_gulp_dummy", pos, false)
	_extra.append(weakref(d))
	return d


func _free_extra() -> void:
	for wr: WeakRef in _extra:
		var d: Variant = wr.get_ref()
		if d != null and is_instance_valid(d):
			(d as Node).queue_free()
	_extra.clear()


## 回到干净的起点：传承开着（aw = 觉醒着）、站在中间木桩前 4 米、主矛在手、场上没有雷桩 / 没落完的雷、木桩满血、冷却清零
func _fresh(aw := false) -> bool:
	s.call("_reset")
	if not await w._keep(aw):
		return false
	kit = w.kit
	var fr: Node = player.fruit
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 60.0))
	_park_now(4.0)
	await s.call("wait", 0.3)
	await _until(func() -> bool: return not _attacking(IDS.MV_EAT), 3.0)
	await _until(_idle, 2.0)
	if not _idle():
		player.air._to_idle()
	sk = (kit._mods as Dictionary).get("skills")
	if sk == null:
		_a("模块", false, "lz_skills 没建出来")
		return false
	_sky(true)
	sk.clear()
	kit.ask("anchor", "clear", [])
	kit.ask("blink", "clear", [])      # 上一条留下的雷影收掉（不然这一条出手时它们会掷影矛）
	if _st() != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND)
	kit.hold_life(false)
	if kit.ledger != null:
		kit.ledger.clear()
	_free_extra()
	s.call("_reset")
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 60.0))
	if aw:
		player.air.awake_t = maxf(float(player.air.awake_t), 12.0)
	_park_now(4.0)
	await _frames(3)
	return true


## 觉醒的自动天罚（lz_sky，每 2.5 秒一道 0.4）会混进木桩掉的血里：量觉醒招的那一两秒把 lz_sky 从分发表里摘下来，量完放回去
func _sky(on: bool) -> void:
	var mods: Dictionary = kit._mods
	if on:
		if _sky_mod != null:
			mods["sky"] = _sky_mod
			_sky_mod = null
	elif _sky_mod == null and mods.get("sky") != null:
		_sky_mod = mods["sky"]
		mods["sky"] = null


## 镜头先摆正（正对木桩那一排），再停到中间木桩前 dist 米：前面的条目闪到过目标身后 / 镜头跟过目标，不摆正的话人会斜着停、两侧木桩的远近就不对了
func _park_now(dist: float) -> void:
	var f := _fwd()
	player.cam.snap(atan2(-f.x, -f.z), player.cam.PITCH_DEFAULT, player.cam.zoom)
	s.call("_park", dist)


func _park(dist: float) -> void:
	_park_now(dist)
	await _frames(2)


## 按第 i 个技能键（在一帧的开头按：战斗时钟从这一帧算起），等模块接下这一招；返回接没接
func _cast(i: int, mode: String) -> bool:
	await _frames(1)
	kit.call("press", i)
	var t0 := _now()
	while str(sk._mode) != mode and _now() - t0 < 0.5:
		await _frames(1)
	_tp = _ct
	return str(sk._mode) == mode


func _fly(to: Vector3) -> bool:
	var from: Vector3 = kit.hand_pos()
	return bool(kit.spear_set(IDS.SP_FLYING, null, from, {"from": from, "to": to, "speed": IDS.S1_SPEED}))


## 把主矛插到木桩身上
func _stick(d: Node3D) -> bool:
	var aim := Proj.aim_of(d)
	_fly(aim)
	return bool(kit.spear_set(IDS.SP_IN_FOE, d, aim, {"para": 0.9, "dir": _fwd()}))


## 木桩打主角一下：[receive_attack 的返回值, 掉了多少血]
func _hit_me(src: Node3D, extra: Dictionary = {}) -> Array:
	player.set("_invuln_until", -1.0)
	player.air.set("_iframe", 0.0)
	player.air.set("_prot", 0.0)
	player.melee.hp = 100.0
	var dv: Vector3 = player.center() - Proj.aim_of(src)
	var info := {"dmg": 20.0, "heavy": false, "kb": 6.0, "dir": dv.normalized(), "contact": player.center()}
	info.merge(extra, true)
	var res := int(player.air.receive_attack(src, info))
	return [res, 100.0 - float(player.melee.hp)]


func _v(p: Variant) -> String:
	if not (p is Vector3):
		return "-"
	var q: Vector3 = p
	return "(%.1f, %.1f, %.1f)" % [q.x, q.y, q.z]


# ================================================================ 入口

func run(walk: Variant) -> void:
	w = walk
	s = w.s
	player = w.player
	s.get_tree().process_frame.connect(_on_frame)
	if await _fresh(false):
		await _t_e0()
		await _t_e_lock()
		await _t_e1()
		await _t_e3()
		await _t_z_hand()
		await _t_z_bare()
		await _t_z_whiff()
		await _t_q_self()
		await _t_q_counter()
		await _t_q_outside()
		await _t_q_chip()
		await _t_q_brk()
		await _t_q_far()
		await _t_r()
		await _t_r_cut()
		await _t_ae()
		await _t_az()
		await _t_aq()
		await _t_aq_win()
	_free_extra()
	if kit != null and is_instance_valid(kit):
		_sky(true)
	s.get_tree().process_frame.disconnect(_on_frame)
	s.call("flush")


# ---------------------------------------------------------------- E：没有锚点

func _t_e0() -> void:
	if not await _fresh(false):
		return
	var anc0 := (kit.anchors() as Array).size()
	var m0 := _sent(IDS.FX_E_MARK)
	var s0 := _sent(IDS.FX_E_STRIKE)
	var aim := Proj.aim_of(w._d(1))
	var b := _l3()
	var okc := await _cast(0, "e")
	await _until(func() -> bool: return bool(_dbg("e").get("fired", false)), 1.0)
	var fire_c := _ct - _tp
	await s.call("snap", "lz48_sk_e0_0")
	await _until(func() -> bool: return int(_dbg("e").get("strikes", 0)) >= 1, 2.0)
	var a := _l3()
	await s.call("snap", "lz48_sk_e0_1")
	var e := _dbg("e")
	var dk := _k()
	var warn := float(e.get("t_strike", -1.0)) - float(e.get("t_fire", 0.0))
	var at: Array = e.get("at", [])
	var off := (at[0] as Vector3).distance_to(aim) if at.size() == 1 else 99.0
	var g1 := float(a[1]) - float(b[1])
	var g02 := float(a[0]) - float(b[0]) + float(a[2]) - float(b[2])
	_a("E 无锚点", okc and anc0 == 0 and int(e.get("pts", 0)) == 1 and int(e.get("strikes", 0)) == 1 and off < 0.3 and _near(g1, IDS.E_U * dk) and g02 < 0.01
			and _in(fire_c, IDS.E_HIT - 0.01, IDS.E_HIT + 0.06) and _in(warn, IDS.E_WARN - 0.01, IDS.E_WARN + 0.06)
			and _sent(IDS.FX_E_MARK) == m0 + 1 and _sent(IDS.FX_E_STRIKE) == s0 + 1 and _st() == IDS.SP_HAND,
		"锚点 %d 个 → 落点 %d 处（离锁定目标 %.2f 米）、落雷 %d 道；中间木桩 %.3f 单位（应 %.3f = %.1f × %.2f），两侧合计 %.3f；圈在招式 %.2f 秒落下（应 %.2f），预警 %.2f 秒（应 %.2f）；预警 / 落雷包 +%d / +%d，主矛 %s" % [
			anc0, int(e.get("pts", 0)), off, int(e.get("strikes", 0)), g1, IDS.E_U * dk, IDS.E_U, dk, g02, fire_c, IDS.E_HIT, warn, IDS.E_WARN,
			_sent(IDS.FX_E_MARK) - m0, _sent(IDS.FX_E_STRIKE) - s0, _stn()])
	s.call("flush")


# ---------------------------------------------------------------- E：落点取按下那一刻（预警里走出圈 = 不挨）

func _t_e_lock() -> void:
	if not await _fresh(false):
		return
	var d1: Node3D = w._d(1)
	var aim := Proj.aim_of(d1)
	var b := _l3()
	var okc := await _cast(0, "e")
	await _until(func() -> bool: return bool(_dbg("e").get("fired", false)), 1.0)
	d1.position = d1.home + _fwd() * 6.0      # 圈落下以后目标往后走 6 米
	await _until(func() -> bool: return int(_dbg("e").get("strikes", 0)) >= 1, 2.0)
	await _frames(2)
	var a := _l3()
	var e := _dbg("e")
	var at: Array = e.get("at", [])
	var off := (at[0] as Vector3).distance_to(aim) if at.size() == 1 else 99.0
	var moved := Proj.aim_of(d1).distance_to(aim)
	var g := float(a[0]) - float(b[0]) + float(a[1]) - float(b[1]) + float(a[2]) - float(b[2])
	_a("E 落点锁在按下时", okc and int(e.get("strikes", 0)) == 1 and off < 0.3 and moved > IDS.E_R + 1.0 and g < 0.01,
		"落点离按下时目标的位置 %.2f 米；预警里目标挪开 %.1f 米（圈 r %.1f）→ 落雷 %d 道，三个木桩合计 %.3f 单位（应 0：不跟随）" % [off, moved, IDS.E_R, int(e.get("strikes", 0)), g])
	d1.position = d1.home


# ---------------------------------------------------------------- E：一个锚点（主矛插在中间木桩身上）

func _t_e1() -> void:
	if not await _fresh(false):
		return
	var d1: Node3D = w._d(1)
	var stuck := _stick(d1)
	await _frames(2)
	var anc: Array = kit.anchors()
	var b := _l3()
	var okc := await _cast(0, "e")
	await _until(func() -> bool: return int(_dbg("e").get("strikes", 0)) >= 1, 2.0)
	# 这一帧的开头：雷刚落完，归矛还没开始飞（路上的 0.4 是下一帧起的事）
	var a := _l3()
	var lh: Dictionary = (kit.last_hit as Dictionary).duplicate()
	var st_now := _stn()
	await s.call("snap", "lz48_sk_e1_0")
	var back := await _until(func() -> bool: return _st() == IDS.SP_HAND, 2.0)
	await _frames(2)
	var a2 := _l3()
	var e := _dbg("e")
	var dk := _k()
	var g1 := float(a[1]) - float(b[1])
	var g02 := float(a[0]) - float(b[0]) + float(a[2]) - float(b[2])
	var path := float(a2[1]) - float(a[1])
	var want := (IDS.E_U + IDS.E_HOST_U) * dk
	_a("E 一个锚点", okc and stuck and anc.size() == 1 and int(e.get("pts", 0)) == 1 and int(e.get("strikes", 0)) == 1 and _near(g1, want) and g02 < 0.01
			and _near(float(lh.get("u", 0.0)), IDS.E_U + IDS.E_HOST_U, 0.01) and float(lh.get("para", 0.0)) > 0.0
			and bool(e.get("ret", false)) and st_now == "RETURNING" and _st() == IDS.SP_HAND and path <= IDS.RET_U * dk * 1.1,
		"锚点 %d 个（主矛插着中间木桩）→ 落雷 %d 道；插着矛的木桩 %.3f 单位（应 %.3f =（%.1f + %.1f）× %.2f），续麻痹 %.2f 秒，两侧 %.3f；劈完主矛 %s，%.2f 秒后回手（%s）；归矛路上宿主又吃 %.3f（kit 的回手轻击 %.1f × %.2f = %.3f，只算一次）" % [
			anc.size(), int(e.get("strikes", 0)), g1, want, IDS.E_U, IDS.E_HOST_U, dk, float(lh.get("para", 0.0)), g02, st_now, back, _stn(),
			path, IDS.RET_U, dk, IDS.RET_U * dk])
	s.call("flush")


## 主矛插中间木桩 + 它两侧 1.8 米各立一根雷桩（每根都同时罩住中间和一侧的木桩）
func _three_anchors() -> Array:
	var d1: Node3D = w._d(1)
	var stuck := _stick(d1)
	var ra := int(kit.add_rod(_ground(d1.home + _side() * 1.8)))
	var rb := int(kit.add_rod(_ground(d1.home - _side() * 1.8)))
	return [stuck, ra, rb]


# ---------------------------------------------------------------- E：三个锚点

func _t_e3() -> void:
	if not await _fresh(false):
		return
	var d1: Node3D = w._d(1)
	var set3 := _three_anchors()
	await _frames(2)
	var anc: Array = kit.anchors()
	var rod0 := _sent(IDS.FX_ROD)
	var s0 := _sent(IDS.FX_E_STRIKE)
	var b := _l3()
	var okc := await _cast(0, "e")
	await _until(func() -> bool: return bool(_dbg("e").get("fired", false)), 1.0)
	await s.call("snap", "lz48_sk_e3_0")
	await _until(func() -> bool: return int(_dbg("e").get("strikes", 0)) >= 3, 2.0)
	var a := _l3()
	await s.call("snap", "lz48_sk_e3_1")
	await _until(func() -> bool: return _st() == IDS.SP_HAND, 2.0)
	var e := _dbg("e")
	var dk := _k()
	var g := [float(a[0]) - float(b[0]), float(a[1]) - float(b[1]), float(a[2]) - float(b[2])]
	var n1 := 0
	for h: Array in e.get("hits", []):
		if int(h[0]) == d1.get_instance_id():
			n1 += 1
	var want1 := (IDS.E_U + IDS.E_HOST_U + IDS.E_SIDE_U) * dk
	_a("E 三个锚点", okc and bool(set3[0]) and int(set3[1]) >= 0 and int(set3[2]) >= 0 and anc.size() == 3 and int(e.get("pts", 0)) == 3 and int(e.get("strikes", 0)) == 3
			and _near(float(g[1]), want1) and n1 == 2 and _near(float(g[0]), IDS.E_SIDE_U * dk) and _near(float(g[2]), IDS.E_SIDE_U * dk)
			and _sent(IDS.FX_E_STRIKE) == s0 + 3 and _sent(IDS.FX_ROD) >= rod0 + 2 and bool(e.get("ret", false)) and _st() == IDS.SP_HAND,
		"锚点 %d 个（主矛 + 两根雷桩，两根桩的圈都罩着中间木桩）→ 落雷 %d 道；中间木桩挨 %d 下共 %.3f 单位（应 2 下 %.3f = 主锚 %.1f + %.1f、其余合计一道 %.1f，× %.2f），两侧各 %.3f / %.3f（应 %.3f）；落雷包 +%d，雷桩亮一下的包 +%d，主矛归手 %s" % [
			anc.size(), int(e.get("strikes", 0)), n1, float(g[1]), want1, IDS.E_U, IDS.E_HOST_U, IDS.E_SIDE_U, dk, float(g[0]), float(g[2]), IDS.E_SIDE_U * dk,
			_sent(IDS.FX_E_STRIKE) - s0, _sent(IDS.FX_ROD) - rod0, _stn()])
	s.call("flush")


# ---------------------------------------------------------------- Z：持矛

func _t_z_hand() -> void:
	if not await _fresh(false):
		return
	await _park(12.0)
	var d1: Node3D = w._d(1)
	var c0: Vector3 = player.center()
	var aim := Proj.aim_of(d1)
	var dir := (aim - c0).normalized()
	var end_want := aim - dir * IDS.Z_GAP
	var sh0 := (kit.shades() as Array).size()
	var h0 := _sent(IDS.FX_Z_HOP)
	var e0 := _sent(IDS.FX_Z_END)
	var b := _l3()
	var okc := await _cast(1, "z")
	await _until(func() -> bool: return float(player.air._t) >= 0.12, 1.0)
	var lock_a := bool(kit.attack_locked())
	var lock_b := bool(kit.blink_locked())
	await s.call("snap", "lz48_sk_z_0")
	await _until(func() -> bool: return (_dbg("z").get("path", []) as Array).size() >= 2, 1.5)
	var hop_c := _ct - _tp
	var sh1 := (kit.shades() as Array).size()
	await s.call("snap", "lz48_sk_z_1")
	await _until(func() -> bool: return (_dbg("z").get("path", []) as Array).size() >= 3, 1.5)
	await s.call("snap", "lz48_sk_z_2")
	await _until(func() -> bool: return bool(_dbg("z").get("stab", false)), 3.0)
	var stab_c := _ct - _tp
	var a := _l3()
	var c1: Vector3 = player.center()
	await s.call("snap", "lz48_sk_z_3")
	var z := _dbg("z")
	var dk := _k()
	var path: Array = z.get("path", [])
	var lens: Array = []
	var lat: Array = []
	for i in range(1, path.size()):
		lens.append("%.1f" % (path[i] as Vector3).distance_to(path[i - 1]))
		var rel: Vector3 = (path[i] as Vector3) - c0
		lat.append((rel - dir * rel.dot(dir)).dot(Vector3(dir.x, 0.0, dir.z).cross(Vector3.UP).normalized()))
	var zig := lat.size() == 3 and absf(float(lat[0])) > 1.5 and absf(float(lat[1])) > 1.5 and float(lat[0]) * float(lat[1]) < 0.0 and absf(float(lat[2])) < 0.3
	var bm: Variant = (kit._mods as Dictionary).get("blink")
	var has_shade: bool = bm != null and bm.has_method("leave_shade")
	var shade_ok := int(z.get("shade_asks", 0)) == 1 and (not has_shade or sh1 == sh0 + 1)
	var g1 := float(a[1]) - float(b[1])
	_a("Z 持矛", okc and path.size() == 4 and zig and _flat_d(c1, end_want) < 0.3 and _near(g1, IDS.Z_U * dk) and not bool(z.get("bare", true))
			and _in(hop_c, IDS.Z_SINK - 0.01, IDS.Z_SINK + 0.06) and _in(stab_c, IDS.Z_HIT - 0.01, IDS.Z_HIT + 0.06) and shade_ok and lock_a and lock_b
			and _sent(IDS.FX_Z_HOP) == h0 + 3 and _sent(IDS.FX_Z_END) == e0 + 1,
		"三段 %s 米（之字：三个落点偏出正路 %.1f / %.1f / %.1f 米）共往前 %.1f 米，停在目标身前 %.2f 米（应 %.1f，水平离预定终点 %.2f 米）；招式 %.2f 秒下沉完起跳（应 %.2f）、%.2f 秒刺出（应 %.2f）；突刺 %.3f 单位（应 %.3f = %.1f × %.2f）；起点留雷影：叫了 %d 次，场上雷影 %d → %d（lz_blink 写了 leave_shade：%s）；下沉时攻 / 闪锁着 %s / %s；瞬移 / 终点包 +%d / +%d" % [
			"、".join(lens), float(lat[0]) if lat.size() > 0 else 0.0, float(lat[1]) if lat.size() > 1 else 0.0, float(lat[2]) if lat.size() > 2 else 0.0,
			(c1 - c0).dot(dir), c1.distance_to(aim), IDS.Z_GAP, _flat_d(c1, end_want), hop_c, IDS.Z_SINK, stab_c, IDS.Z_HIT, g1, IDS.Z_U * dk, IDS.Z_U, dk,
			int(z.get("shade_asks", 0)), sh0, sh1, str(has_shade), str(lock_a), str(lock_b), _sent(IDS.FX_Z_HOP) - h0, _sent(IDS.FX_Z_END) - e0])
	s.call("flush")


# ---------------------------------------------------------------- Z：空手（主矛插在一边的地上）

func _t_z_bare() -> void:
	if not await _fresh(false):
		return
	await _park(12.0)
	var g := _ground(player.global_position + _side() * 6.0)
	_fly(g)
	var planted := bool(kit.spear_set(IDS.SP_IN_GROUND, null, g, {"hang": false}))
	await _frames(2)
	var st0 := _stn()
	var thr0 := _sent(IDS.FX_THROW)
	var b := _l3()
	var okc := await _cast(1, "z")
	await _until(func() -> bool: return float(_dbg("z").get("wait", 0.0)) > 0.0, 2.0)
	var st_mid := _stn()
	await s.call("snap", "lz48_sk_zb_0")
	await _until(func() -> bool: return bool(_dbg("z").get("stab", false)), 3.0)
	var a := _l3()
	var st1 := _stn()
	await s.call("snap", "lz48_sk_zb_1")
	var z := _dbg("z")
	var dk := _k()
	var g1 := float(a[1]) - float(b[1])
	var real := float(z.get("t_stab", -1.0)) - float(z.get("t_end", 0.0))
	_a("Z 空手", okc and planted and st0 == "IN_GROUND" and bool(z.get("bare", false)) and bool(z.get("ret", false)) and st_mid == "RETURNING" and st1 == "HAND"
			and _near(float(z.get("u", 0.0)), IDS.Z_U_BARE, 0.01) and _near(g1, IDS.Z_U_BARE * dk) and _in(float(z.get("wait", 0.0)), 0.01, IDS.Z_RET_WAIT + 0.05)
			and _sent(IDS.FX_THROW) == thr0 + 1,
		"主矛 %s（插在起点侧面 6 米的地上）→ 到终点时叫它直线飞回（%s，归矛包 +%d），等了 %.2f 秒（上限 %.1f）矛到手（%s）才刺：到终点后真实 %.2f 秒刺出；空手版 %.3f 单位（应 %.3f = %.1f × %.2f）" % [
			st0, st_mid, _sent(IDS.FX_THROW) - thr0, float(z.get("wait", 0.0)), IDS.Z_RET_WAIT, st1, real, g1, IDS.Z_U_BARE * dk, IDS.Z_U_BARE, dk])
	s.call("flush")


# ---------------------------------------------------------------- Z：打空（第一段之后目标侧移 12 米）

func _t_z_whiff() -> void:
	if not await _fresh(false):
		return
	await _park(12.0)
	var d1: Node3D = w._d(1)
	var b := _l3()
	var okc := await _cast(1, "z")
	await _until(func() -> bool: return (_dbg("z").get("path", []) as Array).size() >= 2, 1.5)
	d1.position = d1.home + _side() * 12.0 + _fwd() * 6.0
	await _until(func() -> bool: return bool(_dbg("z").get("stab", false)), 3.0)
	var c_stab := _ct
	var whiff := bool(player.air._whiff)
	await _frames(3)
	var a := _l3()      # 刺出后马上量：起点那个雷影同时掷出的影矛（lz_blink，0.55 秒后到）不算在突刺里
	var lock_b := bool(kit.blink_locked()) or not bool(player.air.can_blink())
	var lock_a := bool(kit.attack_locked())
	await _until(func() -> bool: return not _attacking(IDS.MV_Z), 2.0)
	var rec := _ct - c_stab
	var z := _dbg("z")
	var g := float(a[0]) - float(b[0]) + float(a[1]) - float(b[1]) + float(a[2]) - float(b[2])
	_a("Z 打空", okc and int(z.get("hit", -1)) == 0 and whiff and g < 0.01 and _in(rec, IDS.Z_MISS_END - 0.03, IDS.Z_MISS_END + 0.07) and lock_a and lock_b,
		"第一段后目标侧移 12 米 → 突刺打中 %d 个、木桩合计 %.3f 单位；打空标记 %s，从刺出到收完 %.2f 秒（招式时间，应 %.1f），收招里攻 / 闪锁着 %s / %s" % [
			int(z.get("hit", -1)), g, str(whiff), rec, IDS.Z_MISS_END, str(lock_a), str(lock_b)])
	d1.position = d1.home


# ---------------------------------------------------------------- Q：自引天雷

func _t_q_self() -> void:
	if not await _fresh(false):
		return
	await _park(2.5)
	var q0 := _sent(IDS.FX_Q_STANCE)
	var f0 := _sent(IDS.FX_Q_SELF)
	var dist := Proj.aim_of(w._d(1)).distance_to(player.center())
	var b := _l3()
	var okc := await _cast(2, "q")
	await _until(func() -> bool: return float(player.air._t) >= 0.2, 1.0)
	var lock_a := bool(kit.attack_locked())
	var lock_b := bool(kit.blink_locked())
	await s.call("snap", "lz48_sk_q_0")
	await _until(func() -> bool: return int(_dbg("q").get("self", 0)) >= 1, 1.5)
	var self_c := _ct - _tp
	var a := _l3()
	await s.call("snap", "lz48_sk_q_1")
	await _until(func() -> bool: return not _attacking(IDS.MV_Q), 2.5)
	var end_c := _ct - _tp
	var q := _dbg("q")
	var dk := _k()
	var g1 := float(a[1]) - float(b[1])
	var g02 := float(a[0]) - float(b[0]) + float(a[2]) - float(b[2])
	_a("Q 自雷", okc and int(q.get("self", 0)) == 1 and _near(g1, IDS.Q_SELF_U * dk) and g02 < 0.01 and _in(self_c, IDS.Q_SELF_AT - 0.01, IDS.Q_SELF_AT + 0.06)
			and _in(end_c, IDS.Q_STANCE + IDS.Q_RECOVER - 0.01, IDS.Q_STANCE + IDS.Q_RECOVER + 0.07) and int(q.get("ctr", 0)) == 0 and lock_a and lock_b
			and _sent(IDS.FX_Q_STANCE) == q0 + 2 and _sent(IDS.FX_Q_SELF) == f0 + 1,
		"招式 %.2f 秒自雷落下（应 %.1f）：%.1f 米外的中间木桩 %.3f 单位（应 %.3f = %.1f × %.2f，圈 r %.1f），两侧（圈外）%.3f；没人打：一共 %.2f 秒收完（应 %.1f + %.1f）；架势里攻 / 闪锁着 %s / %s；架势起收包 +%d，自雷包 +%d" % [
			self_c, IDS.Q_SELF_AT, dist, g1, IDS.Q_SELF_U * dk, IDS.Q_SELF_U, dk, IDS.Q_SELF_R, g02, end_c, IDS.Q_STANCE, IDS.Q_RECOVER, str(lock_a), str(lock_b),
			_sent(IDS.FX_Q_STANCE) - q0, _sent(IDS.FX_Q_SELF) - f0])
	s.call("flush")


# ---------------------------------------------------------------- Q：窗口里挨打 = 无效化 + 闪到对方身后 + 反制

func _t_q_counter() -> void:
	if not await _fresh(false):
		return
	var d1: Node3D = w._d(1)
	var aim := Proj.aim_of(d1)
	var c0: Vector3 = player.center()
	var c_q0 := _sent(IDS.FX_Q_COUNTER)
	var b := _l3()
	var okc := await _cast(2, "q")
	await _until(func() -> bool: return float(player.air._t) >= 0.15, 1.0)
	var t_hit := float(player.air._t)
	var r := _hit_me(d1)
	var c_ctr := _ct
	var c1: Vector3 = player.center()
	var ifr := float(player.air._iframe)
	var to := Vector3(aim.x - c0.x, 0.0, aim.z - c0.z).normalized()
	var behind := Vector3(c1.x - aim.x, 0.0, c1.z - aim.z).dot(to)
	await s.call("snap", "lz48_sk_qc_0")
	await _until(func() -> bool: return int(_dbg("q").get("ctr_hit", -2)) != -2, 1.0)
	await _frames(1)
	var lh: Dictionary = (kit.last_hit as Dictionary).duplicate()
	var a := _l3()
	await s.call("snap", "lz48_sk_qc_1")
	await _until(func() -> bool: return not _attacking(IDS.MV_Q), 2.0)
	var rec := _ct - c_ctr
	var q := _dbg("q")
	var dk := _k()
	var g1 := float(a[1]) - float(b[1])
	_a("Q 窗口内反制", okc and int(r[0]) == 2 and float(r[1]) < 0.01 and int(q.get("ctr", 0)) == 1 and behind > 0.8 and _in(c1.distance_to(aim), 0.8, IDS.Q_CTR_REACH)
			and _near(ifr, IDS.Q_IFRAME, 0.05) and int(q.get("ctr_hit", -2)) >= 0 and _near(g1, IDS.Q_CTR_U * dk) and float(lh.get("para", 0.0)) > 0.0
			and int(q.get("self", 0)) == 0 and int(q.get("shade_asks", 0)) == 1 and _in(rec, IDS.Q_RECOVER - 0.03, IDS.Q_RECOVER + 0.07)
			and _sent(IDS.FX_Q_COUNTER) == c_q0 + 1,
		"招式 %.2f 秒（窗口 %.1f~%.1f）挨一下 20 血的近身：返回 %d（2 = 没打着）、掉血 %.1f；人从目标身前 %.1f 米闪到它身后 %.2f 米（越过目标 %.2f 米），无敌 %.2f 秒（应 %.1f）；反手一下 %.3f 单位（应 %.3f = %.1f × %.2f）+ 麻痹 %.2f 秒；自雷没再落（%d 道）；原地留雷影叫了 %d 次；反制后 %.2f 秒收完（应 %.1f）；反制包 +%d" % [
			t_hit, float(IDS.Q_WIN[0]), float(IDS.Q_WIN[1]), int(r[0]), float(r[1]), c0.distance_to(aim), c1.distance_to(aim), behind, ifr, IDS.Q_IFRAME,
			g1, IDS.Q_CTR_U * dk, IDS.Q_CTR_U, dk, float(lh.get("para", 0.0)), int(q.get("self", 0)), int(q.get("shade_asks", 0)), rec, IDS.Q_RECOVER,
			_sent(IDS.FX_Q_COUNTER) - c_q0])
	s.call("flush")


# ---------------------------------------------------------------- Q：窗口外挨打 = 照常挨

func _t_q_outside() -> void:
	if not await _fresh(false):
		return
	var d1: Node3D = w._d(1)
	var q0 := _sent(IDS.FX_Q_STANCE)
	var okc := await _cast(2, "q")
	await _until(func() -> bool: return float(player.air._t) >= float(IDS.Q_WIN[1]) + 0.03, 1.5)
	var t_hit := float(player.air._t)
	var c0: Vector3 = player.center()
	var r := _hit_me(d1)
	var hurt := int(player.air.state) == int(player.air.A.HURT) or int(player.air.state) == int(player.air.A.BLOWN)
	var c1: Vector3 = player.center()
	await _frames(3)
	var q := _dbg("q")
	_a("Q 窗口外挨打", okc and t_hit < IDS.Q_STANCE and int(r[0]) == 0 and float(r[1]) > 5.0 and hurt and int(q.get("ctr", 0)) == 0 and str(q.get("skip", "")) == "window"
			and c1.distance_to(c0) < 0.5 and str(sk._mode) == "" and _sent(IDS.FX_Q_STANCE) == q0 + 2,
		"招式 %.2f 秒（窗口到 %.1f，架势到 %.1f）挨同样一下：返回 %d、掉血 %.1f、进受击 %s、没瞬移（挪了 %.2f 米）、反制 %d 次（没接的原因：%s）；架势被打断后模块收干净 %s，架势起收包 +%d" % [
			t_hit, float(IDS.Q_WIN[1]), IDS.Q_STANCE, int(r[0]), float(r[1]), str(hurt), c1.distance_to(c0), int(q.get("ctr", 0)), str(q.get("skip", "")),
			str(str(sk._mode) == ""), _sent(IDS.FX_Q_STANCE) - q0])


# ---------------------------------------------------------------- Q：chip / 召唤物不触发

func _t_q_chip() -> void:
	if not await _fresh(false):
		return
	var d1: Node3D = w._d(1)
	var okc := await _cast(2, "q")
	await _until(func() -> bool: return float(player.air._t) >= 0.15, 1.0)
	var c0: Vector3 = player.center()
	var r := _hit_me(d1, {"chip": true})
	var q := _dbg("q")
	var skip1 := str(q.get("skip", ""))
	var still := _attacking(IDS.MV_Q) and str(sk._mode) == "q"
	var c1: Vector3 = player.center()
	var ctr1 := int(q.get("ctr", 0))
	# 架势还在：召唤物的一下也不触发（照常挨、架势被打断）
	var r2 := _hit_me(d1, {"sum": 1})
	var skip2 := str(_dbg("q").get("skip", ""))
	var hurt := not _attacking(IDS.MV_Q)
	await _frames(3)
	_a("Q chip 不触发", okc and int(r[0]) != 2 and float(r[1]) > 5.0 and skip1 == "chip" and still and c1.distance_to(c0) < 0.1 and ctr1 == 0
			and int(r2[0]) != 2 and skip2 == "summon" and hurt and int(_dbg("q").get("ctr", 0)) == 0,
		"窗口里挨一下 chip：返回 %d、掉血 %.1f、没瞬移（%.2f 米）、架势还在 %s（%s）；接着挨一下召唤物的：返回 %d、掉血 %.1f、照常受击 %s（%s）；反制一共 %d 次" % [
			int(r[0]), float(r[1]), c1.distance_to(c0), str(still), skip1, int(r2[0]), float(r2[1]), str(hurt), skip2, int(_dbg("q").get("ctr", 0))])


# ---------------------------------------------------------------- Q：破防的一下破架势

func _t_q_brk() -> void:
	if not await _fresh(false):
		return
	var d1: Node3D = w._d(1)
	var okc := await _cast(2, "q")
	await _until(func() -> bool: return float(player.air._t) >= 0.15, 1.0)
	var r := _hit_me(d1, {"brk": true, "heavy": true})
	var hurt := not _attacking(IDS.MV_Q)
	var q := _dbg("q")
	await _frames(3)
	_a("Q 被破防", okc and int(r[0]) == 0 and float(r[1]) > 5.0 and hurt and int(q.get("brk", 0)) == 1 and int(q.get("ctr", 0)) == 0,
		"窗口里挨一下带破防的：返回 %d、掉血 %.1f、架势被破 %s、反制 %d 次" % [int(r[0]), float(r[1]), str(hurt), int(q.get("ctr", 0))])


# ---------------------------------------------------------------- Q：12 米外的远程只无效化

func _t_q_far() -> void:
	if not await _fresh(false):
		return
	await _park(14.0)
	var d1: Node3D = w._d(1)
	var okc := await _cast(2, "q")
	await _until(func() -> bool: return float(player.air._t) >= 0.15, 1.0)
	var c0: Vector3 = player.center()
	var dist := Proj.aim_of(d1).distance_to(c0)
	var r := _hit_me(d1, {"ranged": true})
	var c1: Vector3 = player.center()
	var q := _dbg("q")
	var still := _attacking(IDS.MV_Q)
	await _frames(3)
	_a("Q 远程只无效化", okc and dist > IDS.Q_FAR and int(r[0]) == 2 and float(r[1]) < 0.01 and int(q.get("null", 0)) == 1 and int(q.get("ctr", 0)) == 0
			and c1.distance_to(c0) < 0.1 and still,
		"%.1f 米外（界线 %.0f）打来一下远程：返回 %d、掉血 %.1f、只无效化 %d 次、瞬移反制 %d 次、人没动（%.2f 米）、架势接着走 %s" % [
			dist, IDS.Q_FAR, int(r[0]), float(r[1]), int(q.get("null", 0)), int(q.get("ctr", 0)), c1.distance_to(c0), str(still)])


# ---------------------------------------------------------------- R：落点锁在按下时、预警、单位、立桩

func _t_r() -> void:
	if not await _fresh(false):
		return
	await _park(8.0)
	var d1: Node3D = w._d(1)
	var land_want := _ground(Proj.aim_of(d1))
	var p0: Vector3 = player.global_position
	var to_t: Vector3 = Proj.aim_of(d1) - player.center()
	var back_dir := -Vector3(to_t.x, 0.0, to_t.z).normalized()
	var rods0 := _rods().size()
	var t0 := _sent(IDS.FX_R_THROW)
	var i0 := _sent(IDS.FX_R_IMPACT)
	var b := _l3()
	var okc := await _cast(3, "r")
	d1.position = d1.home + _side() * 3.0      # 按下以后目标侧移 3 米（还在圈里）：落点不跟
	await _until(func() -> bool: return float(player.air._t) >= IDS.R_RISE_T + 0.1, 1.5)
	await s.call("snap", "lz48_sk_r_0")
	await _until(func() -> bool: return float(_dbg("r").get("t_throw", -1.0)) >= 0.0, 2.0)
	var throw_c := _ct - _tp
	var rods_mid := _rods().size()
	await s.call("snap", "lz48_sk_r_1")
	await _until(func() -> bool: return float(_dbg("r").get("t_impact", -1.0)) >= 0.0, 2.5)
	var a := _l3()
	await s.call("snap", "lz48_sk_r_2")
	await _frames(2)
	var r := _dbg("r")
	var dk := _k()
	var land: Vector3 = r.get("land", Vector3.INF)
	var top: Vector3 = r.get("top", p0)
	var rise := top.y - p0.y
	var back := Vector3(top.x - p0.x, 0.0, top.z - p0.z).dot(back_dir)
	var warn := float(r.get("t_impact", -1.0)) - float(r.get("t_throw", 0.0))
	var rod := {}
	for one: Dictionary in _rods():
		if _flat_d(one["pos"], land) < 1.0:
			rod = one
	var g := [float(a[0]) - float(b[0]), float(a[1]) - float(b[1]), float(a[2]) - float(b[2])]
	var now_g := _ground(Proj.aim_of(d1))
	_a("R 落点 / 预警 / 单位 / 立桩", okc and land.distance_to(land_want) < 0.2 and _flat_d(now_g, land) > 2.5 and _near(rise, IDS.R_RISE, 0.08) and _near(back, IDS.R_BACK, 0.1)
			and _in(throw_c, IDS.R_HIT - 0.01, IDS.R_HIT + 0.06) and _in(warn, IDS.R_WARN - 0.01, IDS.R_WARN + 0.06) and _near(float(g[1]), IDS.R_U * dk)
			and int(r.get("hit", -1)) == 3 and rods_mid == rods0 and not rod.is_empty() and _near(float(rod.get("size", 0.0)), IDS.R_SPEAR, 0.01)
			and float(rod.get("left", 0.0)) > IDS.R_ROD_LIFE - 0.5 and _sent(IDS.FX_R_THROW) == t0 + 1 and _sent(IDS.FX_R_IMPACT) == i0 + 1,
		"落点 %s = 按下时目标脚下（差 %.2f 米）；按下后目标侧移到 %.1f 米外，落点没跟；后跃升高 %.2f 米（应 %.1f）、后退 %.2f 米（应 %.1f）；招式 %.2f 秒掷出（应 %.2f），预警 %.2f 秒（应 %.2f）砸到；圈里 %d 个木桩各 %.3f / %.3f / %.3f 单位（应 %.3f = %.1f × %.2f）；砸地前后雷桩 %d → %d 根，新桩离落点 %.2f 米、长 %.1f、还剩 %.1f 秒；掷 / 砸包 +%d / +%d" % [
			_v(land), land.distance_to(land_want), _flat_d(now_g, land), rise, IDS.R_RISE, back, IDS.R_BACK, throw_c, IDS.R_HIT, warn, IDS.R_WARN,
			int(r.get("hit", -1)), float(g[0]), float(g[1]), float(g[2]), IDS.R_U * dk, IDS.R_U, dk, rods_mid, _rods().size(),
			_flat_d(rod["pos"], land) if not rod.is_empty() else -1.0, float(rod.get("size", 0.0)), float(rod.get("left", 0.0)),
			_sent(IDS.FX_R_THROW) - t0, _sent(IDS.FX_R_IMPACT) - i0])
	d1.position = d1.home
	s.call("flush")


# ---------------------------------------------------------------- R：升空时被打断 = 不掷

func _t_r_cut() -> void:
	if not await _fresh(false):
		return
	await _park(8.0)
	var d1: Node3D = w._d(1)
	var rods0 := _rods().size()
	var b := _l3()
	var okc := await _cast(3, "r")
	await _until(func() -> bool: return float(player.air._t) >= IDS.R_RISE_T + 0.05, 1.5)
	var t_hit := float(player.air._t)
	var r1 := _hit_me(d1)
	await s.call("wait", 1.3)
	var a := _l3()
	var r := _dbg("r")
	var g := float(a[0]) - float(b[0]) + float(a[1]) - float(b[1]) + float(a[2]) - float(b[2])
	_a("R 升空被打断", okc and t_hit < IDS.R_HIT and int(r1[0]) == 0 and float(r1[1]) > 5.0 and float(r.get("t_throw", 0.0)) < 0.0 and float(r.get("t_impact", 0.0)) < 0.0
			and g < 0.01 and _rods().size() == rods0 and (sk._jobs as Array).is_empty() and str(sk._mode) == "",
		"招式 %.2f 秒（举矛蓄势中，%.2f 才掷）挨一下：返回 %d、掉血 %.1f（不带霸体）→ 1.3 秒后没掷、没砸、木桩合计 %.3f 单位、雷桩 %d → %d 根、模块里没有挂着的雷" % [
			t_hit, IDS.R_HIT, int(r1[0]), float(r1[1]), g, rods0, _rods().size()])


# ---------------------------------------------------------------- 觉醒 E：三连、封顶 2.8、雷墙

func _t_ae() -> void:
	if not await _fresh(true):
		return
	_sky(false)
	var d1: Node3D = w._d(1)
	var set3 := _three_anchors()
	await _frames(2)
	var s0 := _sent(IDS.FX_E_STRIKE)
	var b := _l3()
	var okc := await _cast(0, "e")
	var mv := str(sk._id)
	await _until(func() -> bool: return bool(_dbg("e").get("fired", false)), 1.0)
	# 圈落下以后才加这个木桩（不然索敌可能挑到它）：先放远处，三连落完再拿它去穿雷墙
	var far: Vector3 = d1.home - _fwd() * 20.0 + _side() * 10.0
	var x := _dummy(far)
	await _until(func() -> bool: return int(_dbg("e").get("strikes", 0)) >= 3, 2.0)
	var t_first := _now()
	await s.call("snap", "lz48_sk_ae_0")
	await _until(func() -> bool: return int(_dbg("e").get("strikes", 0)) >= 9, 2.0)
	var span := _now() - t_first
	var a := _l3()
	var x0 := _lost(x)
	x.position = d1.home - _fwd() * 1.2 + _side() * 0.9      # 墙的这一边（没穿）
	await _frames(2)
	var w0 := int(_dbg("e").get("wall_hits", 0))
	x.position = d1.home + _fwd() * 1.2 + _side() * 0.9      # 穿到另一边
	await _frames(2)
	var w1 := int(_dbg("e").get("wall_hits", 0))
	var x1 := _lost(x)
	x.position = d1.home - _fwd() * 1.2 + _side() * 0.9      # 再穿回来：一次 E 只算一次
	await _frames(2)
	var w2 := int(_dbg("e").get("wall_hits", 0))
	var x2 := _lost(x)
	await s.call("snap", "lz48_sk_ae_1")
	var e := _dbg("e")
	var dk := _k()
	var sum1 := 0.0
	for h: Array in e.get("hits", []):
		if int(h[0]) == d1.get_instance_id():
			sum1 += float(h[1])
	var g := [float(a[0]) - float(b[0]), float(a[1]) - float(b[1]), float(a[2]) - float(b[2])]
	# 中间木桩量到的 = E 的 2.8 封顶（+ 归矛路上 kit 的回手轻击 0.4，不归 E 的账）
	var d1_ok := _near(float(g[1]), IDS.AE_CAP * dk, 0.03) or _near(float(g[1]), (IDS.AE_CAP + IDS.RET_U) * dk, 0.03)
	var side_want := (IDS.AE_SIDE_U * 3.0 + float(IDS.AE_U[2])) * dk
	_a("觉醒 E 三连 / 封顶 / 雷墙", okc and mv == IDS.MV_AE and bool(set3[0]) and int(e.get("pts", 0)) == 3 and int(e.get("strikes", 0)) == 9 and _near(sum1, IDS.AE_CAP, 0.01) and d1_ok
			and _near(float(g[0]), side_want) and _near(float(g[2]), side_want) and _in(span, IDS.AE_GAP * 2.0 - 0.02, IDS.AE_GAP * 2.0 + 0.08)
			and int(e.get("walls", 0)) == 3 and w0 == 0 and w1 == 1 and w2 == 1 and _near(x1 - x0, IDS.AE_WALL_U * dk) and _near(x2 - x0, IDS.AE_WALL_U * dk)
			and _sent(IDS.FX_E_STRIKE) == s0 + 12,
		"招式 %s，3 个锚点各三连 = 落雷 %d 道（平时 3 道），头尾相隔 %.2f 秒（应 %.2f）；中间木桩 E 的账 %.2f 单位底数（封顶 %.1f），量到 %.3f（%.3f = 2.8 × %.2f，再加归矛路上 kit 的 0.4 = %.3f）；两侧各 %.3f / %.3f（应 %.3f = 桩三连 3 × %.1f + 主锚第三圈 %.1f）；雷墙 %d 段：木桩没穿 %d 次 → 穿过去 %d 次（掉 %.3f，应 %.3f）→ 再穿回来还是 %d 次（共掉 %.3f）；落雷 + 雷墙包 +%d" % [
			mv, int(e.get("strikes", 0)), span, IDS.AE_GAP * 2.0, sum1, IDS.AE_CAP, float(g[1]), IDS.AE_CAP * dk, dk, (IDS.AE_CAP + IDS.RET_U) * dk,
			float(g[0]), float(g[2]), side_want, IDS.AE_SIDE_U, float(IDS.AE_U[2]), int(e.get("walls", 0)), w0, w1, x1 - x0, IDS.AE_WALL_U * dk, w2, x2 - x0,
			_sent(IDS.FX_E_STRIKE) - s0])
	_free_extra()
	s.call("flush")


# ---------------------------------------------------------------- 觉醒 Z：五段穿斩、回到起点

func _t_az() -> void:
	if not await _fresh(true):
		return
	_sky(false)
	await _park(6.0)
	var d1: Node3D = w._d(1)
	var aim := Proj.aim_of(d1)
	var home: Vector3 = player.global_position
	var h0 := _sent(IDS.FX_Z_HOP)
	var e0 := _sent(IDS.FX_Z_END)
	var b := _l3()
	var okc := await _cast(1, "az")
	await _until(func() -> bool: return float(player.air._t) >= 0.2, 1.0)
	await s.call("snap", "lz48_sk_az_0")
	await _until(func() -> bool: return int(_dbg("az").get("slashes", 0)) >= 1, 1.5)
	var first_c := _ct - _tp
	await _until(func() -> bool: return int(_dbg("az").get("slashes", 0)) >= 3, 1.5)
	var cam_rq: Dictionary = sk.cam()
	var away := (player.global_position as Vector3).distance_to(home)
	await s.call("snap", "lz48_sk_az_1")
	await _until(func() -> bool: return float(_dbg("az").get("t_back", -1.0)) >= 0.0, 3.0)
	var back_c := _ct - _tp
	var a := _l3()
	var home_d := (player.global_position as Vector3).distance_to(home)
	await s.call("snap", "lz48_sk_az_2")
	var z := _dbg("az")
	var dk := _k()
	var path: Array = z.get("path", [])
	var rad_ok := path.size() == 6
	var rads: Array = []
	for i in range(1, path.size()):
		var rr := _flat_d(path[i], aim)
		rads.append("%.1f" % rr)
		if absf(rr - IDS.AZ_RADIUS) > 0.3:
			rad_ok = false
	var g1 := float(a[1]) - float(b[1])
	var want := IDS.AZ_U * float(IDS.AZ_N) * dk
	_a("觉醒 Z 五段 / 回起点", okc and int(z.get("slashes", 0)) == IDS.AZ_N and _near(g1, want) and rad_ok and bool(z.get("back", false)) and home_d < 0.2 and away > 2.0
			and _in(first_c, IDS.AZ_LEAD - 0.01, IDS.AZ_LEAD + 0.06) and _in(back_c, IDS.AZ_HIT - 0.01, IDS.AZ_HIT + 0.06) and cam_rq.get("follow") == d1
			and _sent(IDS.FX_Z_HOP) == h0 + 7 and _sent(IDS.FX_Z_END) == e0 + 1,
		"先亮 %.2f 秒（应 %.1f）→ 穿斩 %d 段（平时 Z 是三段瞬移 + 一刺），五个落点离按下时的目标 %s 米（应 %.1f）；中间木桩 %.3f 单位（应 %.3f = %d × %.2f × %.2f）；第三段时人离起点 %.1f 米，招式 %.2f 秒回到起点（应 %.2f，差 %.2f 米）；镜头 follow 目标 %s；瞬移包 +%d（先亮 1 + 入阵 1 + 五段），收招包 +%d" % [
			first_c, IDS.AZ_LEAD, int(z.get("slashes", 0)), "、".join(rads), IDS.AZ_RADIUS, g1, want, IDS.AZ_N, IDS.AZ_U, dk, away, back_c, IDS.AZ_HIT, home_d,
			str(cam_rq.get("follow") == d1), _sent(IDS.FX_Z_HOP) - h0, _sent(IDS.FX_Z_END) - e0])
	s.call("flush")


# ---------------------------------------------------------------- 觉醒 Q：r 7 三连、每个目标 0.8

func _t_aq() -> void:
	if not await _fresh(true):
		return
	_sky(false)
	await _park(5.5)
	var f0 := _sent(IDS.FX_Q_SELF)
	var c_me: Vector3 = player.center()
	var dist := Proj.aim_of(w._d(1)).distance_to(c_me)
	var b := _l3()
	var okc := await _cast(2, "q")
	var mv := str(sk._id)
	await _until(func() -> bool: return int(_dbg("q").get("self", 0)) >= 1, 1.5)
	await s.call("snap", "lz48_sk_aq_0")
	await _until(func() -> bool: return int(_dbg("q").get("self", 0)) >= IDS.AQ_N, 2.0)
	var last_c := _ct - _tp
	var a := _l3()
	await s.call("snap", "lz48_sk_aq_1")
	var q := _dbg("q")
	var dk := _k()
	var g1 := float(a[1]) - float(b[1])
	var g02 := float(a[0]) - float(b[0]) + float(a[2]) - float(b[2])
	var dside := minf(Proj.aim_of(w._d(0)).distance_to(c_me), Proj.aim_of(w._d(2)).distance_to(c_me))
	_a("觉醒 Q 三连 r 7", okc and mv == IDS.MV_AQ and int(q.get("self", 0)) == IDS.AQ_N and dist > IDS.Q_SELF_R and dist < IDS.AQ_R and _near(g1, IDS.AQ_U * dk) and dside > IDS.AQ_R and g02 < 0.01
			and _in(last_c, IDS.AQ_HIT - 0.01, IDS.AQ_HIT + 0.06) and _sent(IDS.FX_Q_SELF) == f0 + IDS.AQ_N,
		"招式 %s，自雷 %d 道（平时 1 道），第三道在招式 %.2f 秒（应 %.2f）；%.1f 米外的木桩（平时的圈 r %.1f 够不着，觉醒 r %.1f）%.3f 单位（应 %.3f = %.1f × %.2f，三道里每个目标只吃一道），两侧木桩最近的在 %.1f 米（圈外）合计 %.3f；自雷包 +%d" % [
			mv, int(q.get("self", 0)), last_c, IDS.AQ_HIT, dist, IDS.Q_SELF_R, IDS.AQ_R, g1, IDS.AQ_U * dk, IDS.AQ_U, dk, dside, g02, _sent(IDS.FX_Q_SELF) - f0])
	s.call("flush")


# ---------------------------------------------------------------- 觉醒 Q：窗口到 0.7（平时 0.6 之后就不接了）

func _t_aq_win() -> void:
	if not await _fresh(true):
		return
	_sky(false)
	var d1: Node3D = w._d(1)
	var aim := Proj.aim_of(d1)
	var c0: Vector3 = player.center()
	var okc := await _cast(2, "q")
	await _until(func() -> bool: return float(player.air._t) >= float(IDS.Q_WIN[1]) + 0.03, 1.5)
	var t_hit := float(player.air._t)
	var r := _hit_me(d1)
	var c1: Vector3 = player.center()
	var to := Vector3(aim.x - c0.x, 0.0, aim.z - c0.z).normalized()
	var behind := Vector3(c1.x - aim.x, 0.0, c1.z - aim.z).dot(to)
	await _frames(2)
	var q := _dbg("q")
	_a("觉醒 Q 窗口到 0.7", okc and t_hit > float(IDS.Q_WIN[1]) and t_hit < float(IDS.AQ_WIN[1]) and int(r[0]) == 2 and float(r[1]) < 0.01 and int(q.get("ctr", 0)) == 1 and behind > 0.8,
		"招式 %.2f 秒（平时窗口到 %.1f、觉醒到 %.1f）挨一下：返回 %d、掉血 %.1f、反制 %d 次、闪到目标身后（越过 %.2f 米）—— 平时这个时刻是照常挨打（见「Q 窗口外挨打」）" % [
			t_hit, float(IDS.Q_WIN[1]), float(IDS.AQ_WIN[1]), int(r[0]), float(r[1]), int(q.get("ctr", 0)), behind])
	await _until(_idle, 2.0)
