extends RefCounted
## 雷神宙斯走查分片 lz48_chg（2026-12-07）：蓄力「凝雷 · 贯空」（lz_charge）+ 雷桩表（lz_anchor）。
##   python -I _tasks/inherit/leishen_zeus/tools/gpu_run.py _shots/lz_chg --v2 --timeout=600 -- --tsb-show=yujian --tsb-only=lz48_chg --touch
##   （再加 --gl / --fps=24 各复跑一遍）
## 量的东西（每条一行 `lz48 chg-<名> PASS/FAIL：量到的数`）：
##   一、三档：真实时间 IDS.CHG_TIERS（12-07 晚 0.25 / 0.55 / 0.90）、CHG_ARMOR_AT 起换成带霸体的 lz48_chg2、三档到点自动放、攻键换字 / 量条、镜头请求、画面号、收招硬直、后坐
##   二、三档单位（直击 0.9 / 1.5 / 1.8 + 裂隙合拢 0.4，都 × 熟练倍率）；每一发都落地：折点 = 贯穿第一个目标后 10 米、blast 被调、成桩
##   三、没有目标：朝天放 = 45 米处折向地面；朝地面放 = 落在准星点；三档的落点爆（0.4、晚 0.15 秒、单独一个包；二档没有）
##   四、雷桩：上限 3（第 4 根把最老的挤掉）、6 秒寿命（真实时间）、kit.hold_life 冻结、detonate_all、kit.anchors()
##   五、裂隙二段：0.65 秒（战斗时钟）后合拢，0.4、往缝里拉、kb 11、pstun 0.25，一发对一个目标只拉一次
##   六、护体：一档被挡（返回 1、不掉血）、三档 brk 破防（返回 2、掉血、长硬直）
##   七、触屏左摇杆：下拉立桩（脚前 6 米）、横偏 25°、上抬 10°
##   八、真人在场：定势 0.20、弹速 90、命中包（ranged / pstun）、吸附锥按档位收窄（一档 12° 吸、三档 5° 不吸）
##   九、打断：一档后挨打 → 散掉、发 FORM_CHG_OFF、不出手；0.80 后挨打 → 霸体扛住、照样放
##   十、0.24 秒门槛（经 lz_m1 的真实按键路径；lz_m1 还没接管攻键时这条跳过）
##   十一、remote_fx：FORM / FIRE / FIRE2 / ROD 各子类型调一遍，节点自己收干净
##   十二、传承结束：蓄到一半 / 矛在路上时收掉，什么都不剩、落点爆不再触发
## 直接进蓄力的那些条不经 lz_m1（kit.ask("charge", "start")，按键状态用 Input.action_press 摆）—— 量的是 lz_charge 自己。
## 时间一律按 kit.now()（真实秒）和 lz_charge 的战斗时钟读，不按墙上时钟：隐藏窗口里头一回现编着色器的那几帧不算数。故意不写 class_name。

const IDS := preload("res://scripts/inherit/leishen_zeus/lz_ids.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Destruct := preload("res://scripts/destruct.gd")
const CHG_PATH := "res://scripts/inherit/leishen_zeus/lz_charge.gd"
const ANC_PATH := "res://scripts/inherit/leishen_zeus/lz_anchor.gd"
const TOL := 0.06             # 档位时刻的容差（真实秒）：24 帧下一帧 0.042
const FRAME2 := 0.09          # 「到点后的下一两帧」
const FULL_HOLD := 2.4               # 「蓄满不自动放」那条：蓄满后再撑 1.1 秒才松手
const HOLD := [0.32, 0.66, 1.10]     # 想放第几档就按多久（三档蓄满不自动放：按到 1.1 秒松手；12-07 晚三档改成 0.25 / 0.55 / 0.90）
const FOE_GUARD := 6          # air_foe.S.GUARD
const FOE_CRUSH := 15         # air_foe.S.CRUSH

var w: Variant
var s: Variant
var player: Variant
var kit: Variant
var ch: Variant               # lz_charge 模块对象
var an: Variant               # lz_anchor 模块对象
var dk := 1.0
var _extra: Array = []        # 这一片自己加的木桩 / 陪练（WeakRef），最后收掉
var _nsnap := 0


## 探针木桩：把挨的每一下命中包原样记下来
class Spy extends EnemyDummy:
	var got: Array = []

	func air_hit(attacker: Node3D, info: Dictionary) -> int:
		var r := super.air_hit(attacker, info)
		var one := info.duplicate()
		one["_res"] = r
		got.append(one)
		return r


# ================================================================ 小工具

func _a(name: String, ok: bool, got: String) -> void:
	w._say("lz48 chg-%s %s：%s" % [name, w._pf(ok), got])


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


func _snap(name: String) -> void:
	_nsnap += 1
	await s.call("snap", "lz48_chg_%02d_%s" % [_nsnap, name])


func _keys_up() -> void:
	for act: String in ["attack", "move_back", "move_forward", "move_left", "move_right"]:
		Input.action_release(act)


func _idle() -> bool:
	return int(player.air.state) == int(player.air.A.IDLE)


## 回到干净的起点：传承开着、站在中间木桩前 4 米锁着它、主矛在手、没有桩、没在蓄
func _fresh(aw := false) -> bool:
	_keys_up()
	s.call("_reset")
	if not await w._keep(aw):
		return false
	kit = w.kit
	kit.ask("charge", "active")
	kit.ask("anchor", "count")
	ch = (kit._mods as Dictionary).get("charge")
	an = (kit._mods as Dictionary).get("anchor")
	if ch == null or an == null:
		return false
	var fr: Node = player.fruit
	fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 60.0))
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	await _until(func() -> bool: return int(player.air.state) != int(player.air.A.ATTACK) or str(player.air.move_id) != IDS.MV_EAT, 3.0)
	await _until(func() -> bool: return not bool(ch.busy()) and int(ch.shots()) == 0, 3.0)
	await _until(_idle, 2.5)
	if int(player.air.state) == int(player.air.A.ATTACK):
		player.air._to_idle()
	if int(kit.spear_state()) != IDS.SP_HAND:
		kit.spear_set(IDS.SP_HAND)
	kit.hold_life(false)
	an.clear()
	player.air.set("_iframe", 0.0)
	player.air.set("_prot", 0.0)
	s.call("_park", 4.0)
	await _frames(2)
	return _idle()


func _fwd() -> Vector3:
	var f: Vector3 = player.cam.flat_forward()
	return f.normalized()


func _lost(d: Variant) -> float:
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _sent(off: int) -> int:
	return int((kit.sent as Dictionary).get(off, 0))


func _dz() -> int:
	return int(Destruct.stat["blasts"]) + int(Destruct.stat["merged"])


func _host() -> Node:
	return (w._d(1) as Node).get_parent()


func _spy(pos: Vector3, as_player := false) -> Spy:
	var d := Spy.new()
	d.kind = 0
	d.max_hp = 1000000.0
	d.hp = d.max_hp
	d.position = pos
	if as_player:
		d.set_meta("as_player", true)
	_host().add_child(d)
	_extra.append(weakref(d))
	return d


func _foe(pos: Vector3) -> Node3D:
	var foe: Node3D = (load("res://scripts/air_foe.gd") as GDScript).new()
	foe.set("player", player)
	foe.set("raid", true)
	foe.set("hostile", true)
	foe.set("ai_enabled", false)
	foe.set("no_react", true)
	foe.set("hp_max", 1.0e6)
	foe.set("hp", 1.0e6)
	foe.set("floor_fn", player.cam.floor_fn)
	_host().add_child(foe)
	foe.global_position = pos
	_extra.append(weakref(foe))
	return foe


func _free_extra() -> void:
	for wr: WeakRef in _extra:
		var d: Variant = wr.get_ref()
		if d != null and is_instance_valid(d):
			(d as Node).queue_free()
	_extra.clear()


## 三个木桩挪到一边去、不锁人（这一条要自己摆目标 / 要空放）
func _away() -> void:
	var side := _fwd().cross(Vector3.UP).normalized()
	for i in 3:
		var d: Node3D = w._d(i)
		d.position = (d.get("home") as Vector3) + side * 150.0
	player.air.target = null


## 从第 from 条起找模块流水里名字是 what 的那一条（[名字, kit.now(), 战斗时钟, 附带]）；没有 = []
func _log(what: String, from: int) -> Array:
	var lg: Array = ch.log
	for i in range(from, lg.size()):
		if str((lg[i] as Array)[0]) == what:
			return lg[i]
	return []


## 开始量一条之前：把模块流水清掉（它有条数上限、满了丢最老的，下标会挪），返回起点 0
func _log_n() -> int:
	(ch.log as Array).clear()
	return 0


func _lt(what: String, from: int) -> float:
	var e := _log(what, from)
	return float(e[1]) if not e.is_empty() else -1.0


## 直接进蓄力（不经 lz_m1）：按住攻 → start → 蓄到 hold 真实秒松手（比三档还长 = 一直按到自动放）→ 等出膛。
## each 每帧调一次（凝结 / 定势期间）。返回这一发的明细（lz_charge.last_shot 那个字典，飞行中还在更新）；没放出来 = {}
func _shoot(hold: float, each := Callable()) -> Dictionary:
	var fire0 := int(ch.stat["fire"])
	Input.action_press("attack")
	if not bool(kit.ask("charge", "start", [true])):
		Input.action_release("attack")
		return {}
	var t0 := _now()
	while bool(ch.active()) and _now() - t0 < 3.0:
		if each.is_valid():
			each.call()
		if float(ch.held()) >= hold and Input.is_action_pressed("attack"):
			Input.action_release("attack")
		await s.get_tree().process_frame
	Input.action_release("attack")
	if int(ch.stat["fire"]) == fire0:
		return {}
	return ch.last_shot


## 2026-12-07 觉醒「一化三」：三档出膛后分出两根，各自落地；连拍分叉 / 三根落地
func _t_split() -> void:
	if not await _fresh(true):
		_a("一化三", false, "觉醒状态没起来")
		return
	var sp0 := int(ch.stat.get("split", 0))
	var tl0 := int(ch.stat.get("twin_land", 0))
	var th0 := int(ch.stat.get("twin_hit", 0))
	var snapped := [false]
	var shot: Dictionary = await _shoot(float(HOLD[2]))
	if shot.is_empty():
		_a("一化三", false, "没放出来")
		return
	await _until(func() -> bool: return int(ch.stat.get("split", 0)) > sp0, 0.5)
	await _snap("split")
	await _until(func() -> bool: return int(ch.stat.get("twin_land", 0)) >= tl0 + 2, 1.5)
	await _snap("split_land")
	await _sleep(0.2)
	await _snap("split_land_b")
	await _landed(shot)
	var n_sp := int(ch.stat.get("split", 0)) - sp0
	var n_tl := int(ch.stat.get("twin_land", 0)) - tl0
	_a("一化三", n_sp == 1 and n_tl == 2,
			"觉醒三档出膛：分叉 %d 次（应 1）、分出去的两根落地 %d 根（应 2）、副矛命中 %d 次" % [n_sp, n_tl, int(ch.stat.get("twin_hit", 0)) - th0])
	await _done()


func _landed(shot: Dictionary) -> void:
	await _until(func() -> bool: return bool(shot.get("landed", false)), 3.0)


func _done() -> void:
	await _until(func() -> bool: return int(ch.shots()) == 0 and not bool(ch.busy()), 4.0)


func _v(p: Variant) -> String:
	if p is Vector3 and (p as Vector3).is_finite():
		return "(%.1f, %.1f, %.1f)" % [(p as Vector3).x, (p as Vector3).y, (p as Vector3).z]
	return "-"


# ================================================================ 入口

func run(wk: Variant) -> void:
	w = wk
	s = w.s
	player = w.player
	if not await _fresh(false):
		_a("起步", false, "传承没开起来 / 模块没载进来（charge %s，anchor %s）" % [str(ch != null), str(an != null)])
		return
	dk = float(player.fruit.call("dmg_k", false))
	w._say("lz48 chg 开始：熟练倍率 %.2f，触屏模式 %s，lz_m1 接管攻键 %s，帧率上限 %d" % [dk, str(bool(player.cam.touch_mode)), str(bool(kit._m1_has)), Engine.max_fps])
	await _t_tiers()
	await _t_show()
	await _t_units()
	await _t_far()
	await _t_burst()
	await _t_rods()
	await _t_tear()
	await _t_break()
	await _t_aim()
	await _t_real()
	await _t_cut()
	await _t_gate()
	await _t_remote()
	await _t_end()
	await _t_split()      # 觉醒的放最后：觉醒状态会带进后面的分片
	_keys_up()
	_free_extra()
	s.call("flush")


# ================================================================ 一、三档

func _t_tiers() -> void:
	if not await _fresh():
		_a("三档", false, "起步失败")
		return
	var i0 := _log_n()
	var f_form := _sent(IDS.FX_FORM)
	var f_fire := _sent(IDS.FX_FIRE)
	var f_fire2 := _sent(IDS.FX_FIRE2)
	var f_rod := _sent(IDS.FX_ROD)
	var seen := {"mv": "", "txt": "", "ring0": [], "ring2": [], "cam": {}, "pos": Vector3.ZERO, "blink": true, "st": true, "far_d": 0.0, "far_y": 0.0, "dir_a": Vector3.ZERO, "dir_b": Vector3.ZERO}
	var each := func() -> void:
		var h := float(ch.held())
		var rq: Dictionary = player.cam.req
		seen["far_d"] = maxf(float(seen["far_d"]), float(rq["dist"]))
		seen["far_y"] = maxf(float(seen["far_y"]), float(rq["yaw"]))
		if h < 0.12:
			seen["dir_a"] = ch._aim_dir()
		seen["dir_b"] = ch._aim_dir()
		seen["pos"] = player.global_position
		if int(player.air.state) != int(player.air.A.ATTACK):
			seen["st"] = false
		if h > 0.1 and h < 0.3:
			seen["mv"] = str(player.air.move_id)
			seen["txt"] = str(kit.btn_text("attack"))
			seen["cam"] = ch.cam()
			seen["blink"] = bool(ch.locked_blink())
		if h > 0.06 and h < 0.18:      # 量条 = 蓄了多久 ÷ 三档（12-07 晚三档 0.90）
			seen["ring0"] = kit.btn_ring("attack")
		if h > 0.75 and h < 0.85:
			seen["ring2"] = kit.btn_ring("attack")
	var shot: Dictionary = await _shoot(FULL_HOLD, each)
	if shot.is_empty():
		_a("三档", false, "没放出来（start 被拒 / 中途断了）：状态 %d，招 %s" % [int(player.air.state), str(player.air.move_id)])
		return
	# 12-08 蓄力机位（用户：「缓慢移动到斜侧面越肩视角，并且镜头拉远……能看到长矛飞出去，结束后镜头恢复，迅速拉近」）
	var rec_lock0 := bool(ch.locked_blink())      # 下面量镜头要等 1 秒多：硬直里闪现锁没锁在这里先记（原来在落地后记）
	var rt0 := Time.get_ticks_msec() * 0.001
	var hold_d := 9.0
	var snap_d := 9.0
	var back_y := 9.0
	while Time.get_ticks_msec() * 0.001 - rt0 < IDS.CAM_CHG_HOLD + IDS.CAM_CHG_SNAP + 0.9:
		var e := Time.get_ticks_msec() * 0.001 - rt0
		var rq: Dictionary = player.cam.req
		if e < IDS.CAM_CHG_HOLD - 0.05:
			hold_d = minf(hold_d, float(rq["dist"]))
		elif e > IDS.CAM_CHG_HOLD and e < IDS.CAM_CHG_HOLD + IDS.CAM_CHG_SNAP + 0.12:
			snap_d = minf(snap_d, float(rq["dist"]))
		else:
			back_y = absf(float(rq["yaw"]))
		await s.get_tree().process_frame
	var turn := rad_to_deg((seen["dir_a"] as Vector3).angle_to(seen["dir_b"] as Vector3))
	_a("蓄力机位", float(seen["far_d"]) >= 1.5 and float(seen["far_y"]) >= 0.38 and hold_d >= 1.4 and snap_d <= 0.95 and back_y < 0.06 and turn < 3.0,
			"蓄力时拉远到 ×%.2f（≥ 1.5）、绕到斜侧 %.0f°（≥ 22）；出膛后 %.1f 秒内还在远处 ×%.2f（≥ 1.4）→ 推回来最近 ×%.2f（≤ 0.95，推过头）→ 回正后斜侧还剩 %.1f°（< 3.4）；镜头绕过去时出手方向偏了 %.1f°（< 3，瞄准扣回视角）" % [
			float(seen["far_d"]), rad_to_deg(float(seen["far_y"])), IDS.CAM_CHG_HOLD, hold_d, snap_d, rad_to_deg(back_y), turn])
	var ts := _lt("start", i0)
	var t1 := _lt("tier1", i0) - ts
	var t2 := _lt("tier2", i0) - ts
	var t3 := _lt("tier3", i0) - ts
	var c1 := float(IDS.CHG_TIERS[0])
	var c2 := float(IDS.CHG_TIERS[1])
	var c3 := float(IDS.CHG_TIERS[2])
	var ok_t := t1 >= c1 - 0.001 and t1 <= c1 + TOL and t2 >= c2 - 0.001 and t2 <= c2 + TOL and t3 >= c3 - 0.001 and t3 <= c3 + TOL
	_a("三档时刻", ok_t, "一档 %.3f、二档 %.3f、三档 %.3f 秒（应 %.2f / %.2f / %.2f，真实时间，容差 +%.2f）" % [t1, t2, t3, c1, c2, c3, TOL])
	var ta := _lt("armor", i0) - ts
	var arm2 := bool((player.air._mv(IDS.MV_CHG2) as Dictionary).get("armor", false))
	var arm1 := bool((player.air._mv(IDS.MV_CHG) as Dictionary).get("armor", false))
	_a("霸体换招", ta >= float(IDS.CHG_ARMOR_AT) - 0.001 and ta <= float(IDS.CHG_ARMOR_AT) + TOL and str(seen["mv"]) == IDS.MV_CHG and arm2 and not arm1 and bool(seen["st"]),
			"0.1~0.3 秒时的招 %s（不带霸体 %s），%.3f 秒换成 %s（带霸体 %s），全程在出招状态 %s" % [str(seen["mv"]), str(not arm1), ta, IDS.MV_CHG2, str(arm2), str(seen["st"])])
	var tf := _lt("fire", i0) - ts
	var set_e := _log("settle", i0)
	var settle := float(set_e[3]) if not set_e.is_empty() else -1.0
	var rel := _log("release", i0)
	var tr := _lt("release", i0) - ts if not rel.is_empty() else -1.0
	var tfull := _lt("full_hold", i0) - ts if not _log("full_hold", i0).is_empty() else -1.0
	_a("三档蓄满等松手", int(shot["tier"]) == 3 and tfull >= float(IDS.CHG_TIERS[2]) - 0.001 and tfull <= float(IDS.CHG_TIERS[2]) + TOL and tr >= FULL_HOLD - 0.001 and tf >= tr + IDS.CHG_SETTLE - 0.001 and tf <= tr + IDS.CHG_SETTLE + FRAME2 + TOL and is_equal_approx(settle, IDS.CHG_SETTLE),
			"%.3f 秒蓄满进蓄势（应 %.2f）、撑到 %.3f 秒才松手（应 ≥ %.1f）、松手后 %.3f 秒出膛（定势 %.2f，应 %.2f），档位 %d" % [tfull, float(IDS.CHG_TIERS[2]), tr, FULL_HOLD, tf - tr, settle, IDS.CHG_SETTLE, int(shot["tier"])])
	var r0: Array = seen["ring0"]
	var r2: Array = seen["ring2"]
	var k0 := float(r0[0]) if r0.size() >= 2 else -1.0
	var k2 := float(r2[0]) if r2.size() >= 2 else -1.0
	_a("界面", str(seen["txt"]) == IDS.BTN_FIRE and k0 > 0.07 and k0 < 0.24 and k2 > 0.76 and k2 < 0.97 and float((seen["cam"] as Dictionary).get("dist", 0.0)) > 1.0 and float((seen["cam"] as Dictionary).get("yaw", 0.0)) > 0.0 and not bool(seen["blink"]),
			"攻键换字「%s」，量条 0.06~0.18 秒时 %.2f、0.75~0.85 秒时 %.2f，镜头请求 %s，凝结中能闪走 %s" % [str(seen["txt"]), k0, k2, str(seen["cam"]), str(not bool(seen["blink"]))])
	await _landed(shot)
	var rec_lock := rec_lock0
	await _until(func() -> bool: return not _log("idle", i0).is_empty(), 2.0)
	var idle := _log("idle", i0)
	var fire := _log("fire", i0)
	var rec := float(idle[2]) - float(fire[2]) if not idle.is_empty() else -1.0
	_a("收招硬直", rec >= IDS.CHG_RECOVER[2] - 0.001 and rec <= float(IDS.CHG_RECOVER[2]) + FRAME2 and rec_lock,
			"三档出膛到能动 %.3f 秒（战斗时钟，应 %.1f）；硬直里闪现锁着 %s" % [rec, float(IDS.CHG_RECOVER[2]), str(rec_lock)])
	var d0: Vector3 = shot["dir0"]
	var back := Vector3(-d0.x, 0.0, -d0.z).normalized()
	var moved := ((player.global_position as Vector3) - (seen["pos"] as Vector3)).dot(back)
	_a("后坐", moved >= IDS.CHG_RECOIL - 0.2 and moved <= IDS.CHG_RECOIL + 0.2, "出膛后人往后退了 %.2f 米（应 %.1f）" % [moved, IDS.CHG_RECOIL])
	await _done()
	var n_form := _sent(IDS.FX_FORM) - f_form
	var n_fire := _sent(IDS.FX_FIRE) - f_fire
	var n_fire2 := _sent(IDS.FX_FIRE2) - f_fire2
	var n_rod := _sent(IDS.FX_ROD) - f_rod
	_a("画面号", n_form == 4 and n_fire == 1 and n_fire2 == 1 and n_rod == 1,
			"FORM %d 个（起 1 + 换档 3）、FIRE %d、FIRE2 %d、ROD %d（立桩）" % [n_form, n_fire, n_fire2, n_rod])


# ================================================================ 连拍（不量数，只留图）

func _t_show() -> void:
	if not await _fresh():
		return
	Input.action_press("attack")
	if not bool(kit.ask("charge", "start", [true])):
		Input.action_release("attack")
		return
	var marks := [[0.45, "t1"], [0.95, "t2"], [1.28, "t3"], [1.75, "full_hold"]]
	var mi := 0
	var t0 := _now()
	var fire0 := int(ch.stat["fire"])
	while bool(ch.active()) and _now() - t0 < 3.0 and int(ch.stat["fire"]) == fire0 and mi < marks.size():
		if mi < marks.size() and float(ch.held()) >= float((marks[mi] as Array)[0]):
			await _snap(str((marks[mi] as Array)[1]))
			mi += 1
		else:
			await s.get_tree().process_frame
	Input.action_release("attack")
	# 出膛那一下的镜头后处理（视野拉宽 / 四周径向抹开 / 色散 / 过曝 / 光斑 / 漏光）：等真出膛了按时间连拍几张，后处理各通道强度打到日志
	await _until(func() -> bool: return int(ch.stat["fire"]) > fire0, 0.6)
	var LP: GDScript = load("res://scripts/inherit/leishen_zeus/lz_post.gd")
	var tf := _now()
	for pt: float in [0.0, 0.05, 0.12, 0.22, 0.38]:
		while _now() - tf < pt:
			await s.get_tree().process_frame
		var lv: Dictionary = LP.call("levels")
		w._say("lz48 chg 出膛后处理 +%.2fs：视野 %.1f° · %s" % [_now() - tf, float(player.cam.cam.fov) if player.cam.get("cam") != null else -1.0, str(lv)])
		await _snap("post_%03d" % int(pt * 100.0))
	var shot: Dictionary = ch.last_shot
	await _snap("fire")
	await _frames(1)
	await _snap("fly")
	await _landed(shot)
	await _snap("land")
	await _sleep(0.08)
	await _snap("land_b")
	await _sleep(0.12)
	await _snap("land_c")
	await _sleep(0.25)
	await _snap("rod")
	await _sleep(0.5)
	await _snap("land_d")
	await _sleep(0.45)
	await _snap("tear_close")
	await _done()
	s.call("flush")


# ================================================================ 二、三档单位 + 每一发都落地

func _t_units() -> void:
	for tier: int in [1, 2, 3]:
		if not await _fresh():
			_a("单位-%d档" % tier, false, "起步失败")
			continue
		var d1: Node3D = w._d(1)
		var b0 := int(ch.stat["blast"])
		var dz0 := _dz()
		var tr0 := int(Destruct.stat["trenches"])
		var shot: Dictionary = await _shoot(float(HOLD[tier - 1]))
		if shot.is_empty():
			_a("单位-%d档" % tier, false, "没放出来")
			continue
		await _until(func() -> bool: return int(shot["hits"]) > 0 or bool(shot["landed"]), 1.5)
		await _frames(1)
		var direct := _lost(d1)
		var fy0 := float(kit.floor_y(player.global_position))
		await _landed(shot)
		var blasts := int(ch.stat["blast"]) - b0
		var dz := _dz() - dz0
		var trn := int(Destruct.stat["trenches"]) - tr0
		var rid := int(shot.get("rod", -1))
		var rod: Dictionary = an.get_rod(rid)
		var land: Vector3 = shot["land"]
		var from: Vector3 = shot["from"]
		var bend: Variant = shot["bend"]
		var bend_s := from.distance_to(bend) if (bend as Vector3).is_finite() else -1.0
		var first_s := float(shot["first_s"])
		var fly_t := float(shot["ct_land"]) - float(shot["ct0"])
		var path := float(shot["s"])
		await _done()
		await _sleep(0.3)
		var total := _lost(d1)
		var others := _lost(w._d(0)) + _lost(w._d(2))
		var want := float(IDS.CHG_U[tier - 1]) * dk
		var want_tear := IDS.TEAR_U * dk
		_a("单位-%d档" % tier, int(shot["tier"]) == tier and absf(direct - want) <= want * 0.03 and absf(total - direct - want_tear) <= want_tear * 0.05 and others <= 0.001,
				"直击 %.3f（应 %.3f = %.1f × %.2f），裂隙合拢后合计 %.3f（再 +%.3f，应 +%.3f），旁边两根木桩 %.3f" % [direct, want, float(IDS.CHG_U[tier - 1]), dk, total, total - direct, want_tear, others])
		_a("落地-%d档" % tier, bool(shot["landed"]) and bend_s > 0.0 and first_s > 0.0 and absf(bend_s - (first_s + IDS.CHG_DIVE_AFTER)) <= 0.25 and land.y <= fy0 + 0.8
				and is_equal_approx(float(shot["speed"]), IDS.CHG_SPEED) and absf(fly_t - path / IDS.CHG_SPEED) <= 0.05,
				"%.1f 米处打中第一个目标 → %.1f 米处折向地面（应 = +%.0f）→ 落点 %s（离地 %.2f，%s），全程 %.1f 米、战斗时钟 %.3f 秒（弹速 %.0f 应 %.3f）" % [
				first_s, bend_s, IDS.CHG_DIVE_AFTER, _v(land), land.y - fy0, str(shot["why"]), path, fly_t, float(shot["speed"]), path / IDS.CHG_SPEED])
		var bh := (bend as Vector3).y - fy0 if (bend as Vector3).is_finite() else -1.0
		_a("炸坑-%d档" % tier, blasts == 1 and dz >= 1 and bh >= 0.0 and bh < IDS.CHG_TRENCH_H and float(shot.get("trench", 0.0)) >= 1.0 and trn == 1,
				"lz_charge 调 blast %d 次（半径 %.1f），场景破坏那边收到 %d 次（含并掉的）；折点离地 %.1f 米（不到 %.0f 米）→ 沿最后一段犁沟 %.1f 米（场景破坏那边 trench %d 次）" % [
				blasts, float(IDS.CHG_BLAST[tier - 1]), dz, bh, IDS.CHG_TRENCH_H, float(shot.get("trench", 0.0)), trn])
		var rpos: Vector3 = rod.get("pos", Vector3.INF)
		var in_list := false
		for e: Dictionary in kit.anchors():
			if str(e.get("kind", "")) == "rod" and int(e.get("id", -1)) == rid:
				in_list = true
		_a("成桩-%d档" % tier, rid >= 0 and not rod.is_empty() and rpos.distance_to(land) <= 1.5 and is_equal_approx(float(rod.get("size", 0.0)), float(IDS.CHG_LEN[tier - 1])) and in_list,
				"桩 id %d 在 %s（离落点 %.2f 米），尺寸 %.2f（应 %.2f），还剩 %.2f 秒，kit.anchors() 里有它 %s" % [rid, _v(rpos), rpos.distance_to(land) if rpos.is_finite() else -1.0,
				float(rod.get("size", 0.0)), float(IDS.CHG_LEN[tier - 1]), float(rod.get("left", 0.0)), str(in_list)])


# ================================================================ 三、没有目标

func _t_far() -> void:
	# 朝天：视线什么都碰不到 → 45 米处折向地面
	if not await _fresh():
		_a("空放", false, "起步失败")
		return
	_away()
	var up := func() -> void:
		player.cam.pitch = 0.3
	for i in 12:
		up.call()
		await s.get_tree().process_frame
	var shot: Dictionary = await _shoot(float(HOLD[0]), up)
	if shot.is_empty():
		_a("空放", false, "没放出来")
	else:
		await _landed(shot)
		var from: Vector3 = shot["from"]
		var bend: Vector3 = shot["bend"]
		var bend_s := from.distance_to(bend) if bend.is_finite() else -1.0
		var h := bend.y - float(kit.floor_y(bend)) if bend.is_finite() else -1.0
		await _snap("far_land")
		var ok := bool(shot["landed"]) and int(shot["rod"]) >= 0 and shot["target"] == null and (h < IDS.CHG_TRENCH_H or not shot.has("trench"))
		ok = ok and ((bend_s > 0.0 and absf(bend_s - IDS.CHG_RANGE) <= 0.3) or (bend_s < 0.0 and float(shot["s"]) < IDS.CHG_RANGE))
		_a("空放", ok, "没有目标、朝天放：%s，落点 %s（%s），成桩 id %d" % [
				("%.1f 米处（离地 %.1f 米）折向地面（应 %.0f；高处折下来不犁沟 %s）" % [bend_s, h, IDS.CHG_RANGE, str(not shot.has("trench"))]) if bend_s > 0.0 else ("%.1f 米处先撞上了实心" % float(shot["s"])),
				_v(shot["land"]), str(shot["why"]), int(shot["rod"])])
		await _done()
	# 朝地面：落在准星点
	if not await _fresh():
		_a("朝地面", false, "起步失败")
		return
	_away()
	await _frames(6)
	var shot2: Dictionary = await _shoot(float(HOLD[0]))
	if shot2.is_empty():
		_a("朝地面", false, "没放出来")
		return
	await _landed(shot2)
	var pt: Vector3 = shot2["point"]
	var land2: Vector3 = shot2["land"]
	var rod2: Dictionary = an.get_rod(int(shot2["rod"]))
	var rp2: Vector3 = rod2.get("pos", Vector3.INF)
	_a("朝地面", bool(shot2["landed"]) and land2.distance_to(pt) <= 1.0 and rp2.distance_to(land2) <= 1.5 and float(shot2["s"]) < IDS.CHG_RANGE,
			"没有目标、镜头照常俯着：准星落点 %s，矛落在 %s（差 %.2f 米，飞了 %.1f 米），桩在 %s" % [_v(pt), _v(land2), land2.distance_to(pt), float(shot2["s"]), _v(rp2)])
	await _done()


# ================================================================ 三点五、三档的落点爆（晚 0.15 秒、单独一个包）

func _t_burst() -> void:
	if not bool(player.cam.touch_mode):
		w._say("lz48 chg-落点爆 跳过：不是触屏模式（这条用左摇杆下拉把矛射在脚前，跑的时候带 --touch）")
		return
	var got_n := [0, 0]
	var info := {}
	var dt := -1.0
	var bursts := [0, 0]
	var dist := -1.0
	for k in 2:
		var tier: int = 3 if k == 0 else 2
		if not await _fresh():
			_a("落点爆", false, "起步失败")
			return
		_away()
		await _frames(4)
		# 探针摆在落点（脚前 6 米）旁边 3 米：直击（半径 1.4）和裂隙（半宽 0.8）都够不着，落点爆（半径 4.2）够得着
		var f := _fwd()
		var feet: Vector3 = player.global_position
		var lp := feet + f * IDS.AIM_GROUND_NEAR
		lp.y = float(kit.floor_y(lp))
		var p := _spy(lp + f.cross(Vector3.UP).normalized() * 3.0)
		await _frames(2)
		_log_n()
		var b0 := int(ch.stat["burst"])
		Input.action_press("move_back")
		var shot: Dictionary = await _shoot(float(HOLD[tier - 1]))
		Input.action_release("move_back")
		if shot.is_empty():
			_a("落点爆", false, "%d 档没放出来" % tier)
			return
		await _landed(shot)
		await _done()
		await _sleep(0.4)
		got_n[k] = p.got.size()
		bursts[k] = int(ch.stat["burst"]) - b0
		if k == 0:
			if p.got.size() >= 1:
				info = p.got[0]
			dt = _lt("burst", 0) - float(shot["t_land"])
			dist = p.aim_point().distance_to(shot["land"])
		_free_extra()
	var u := float(info.get("dmg", 0.0)) / float(player.call("hero_base"))
	_a("落点爆", int(got_n[0]) == 1 and int(bursts[0]) == 1 and absf(u - IDS.CHG_BURST_U * dk) <= 0.02 and not bool(info.get("heavy", true)) and not bool(info.get("ranged", false))
			and dt >= IDS.CHG_BURST_DELAY - 0.001 and dt <= IDS.CHG_BURST_DELAY + FRAME2 and int(got_n[1]) == 0 and int(bursts[1]) == 0,
			"三档射在脚前：落点旁 %.1f 米的探针只挨了 %d 下 —— %.3f 单位（应 %.3f）、轻击 %s、不带 ranged %s，落地后 %.3f 秒（真实时间，应 %.2f）；二档同样摆法：挨 %d 下、落点爆 %d 次" % [
			dist, int(got_n[0]), u, IDS.CHG_BURST_U * dk, str(not bool(info.get("heavy", true))), str(not bool(info.get("ranged", false))), dt, IDS.CHG_BURST_DELAY, int(got_n[1]), int(bursts[1])])


# ================================================================ 四、雷桩

func _t_rods() -> void:
	if not await _fresh():
		_a("桩上限", false, "起步失败")
		return
	var f_rod := _sent(IDS.FX_ROD)
	var crowd0 := int(an.stat["crowd"])
	var ids: Array = []
	var lands: Array = []
	var n3 := -1
	for i in 4:
		var shot: Dictionary = await _shoot(float(HOLD[0]))
		if shot.is_empty():
			_a("桩上限", false, "第 %d 发没放出来" % (i + 1))
			return
		await _landed(shot)
		ids.append(int(shot["rod"]))
		lands.append(float(shot["t_land"]))
		if i == 2:
			n3 = int(an.count())
			await _snap("rods3")
		await _until(func() -> bool: return not bool(ch.busy()), 2.0)
	var n4 := int(an.count())
	var first_gone := (an.get_rod(int(ids[0])) as Dictionary).is_empty()
	var rest := 0
	for i in range(1, 4):
		if not (an.get_rod(int(ids[i])) as Dictionary).is_empty():
			rest += 1
	var span := float(lands[3]) - float(lands[0])
	var n_fx := _sent(IDS.FX_ROD) - f_rod
	_a("桩上限", n3 == 3 and n4 == IDS.ROD_MAX and first_gone and rest == 3 and int(an.stat["crowd"]) - crowd0 == 1 and n_fx == 5 and span < IDS.ROD_LIFE,
			"连放 4 发（%.2f 秒内）：第 3 发后 %d 根，第 4 发后 %d 根，最老的那根（id %d）被挤掉 %s，后三根都在 %d/3；ROD 画面号 %d 个（立 4 + 挤掉 1）" % [
			span, n3, n4, int(ids[0]), str(first_gone), rest, n_fx])
	# 6 秒寿命：第 2 根到期的时刻
	var id1 := int(ids[1])
	await _until(func() -> bool: return (an.get_rod(id1) as Dictionary).is_empty(), 8.0)
	var lived := _now() - float(lands[1])
	_a("桩寿命", lived >= IDS.ROD_LIFE - 0.02 and lived <= IDS.ROD_LIFE + 0.1 and int(an.count()) == 2, "第 2 根从落地到熄掉 %.3f 秒（真实时间，应 %.1f），还剩 %d 根" % [lived, IDS.ROD_LIFE, int(an.count())])
	# 冻结（终结升空那一刻用）
	var l2 := float((an.get_rod(int(ids[2])) as Dictionary).get("left", -1.0))
	var l3 := float((an.get_rod(int(ids[3])) as Dictionary).get("left", -1.0))
	kit.hold_life(true)
	await _sleep(1.2 + maxf(l3, 0.0))
	var l2b := float((an.get_rod(int(ids[2])) as Dictionary).get("left", -1.0))
	var l3b := float((an.get_rod(int(ids[3])) as Dictionary).get("left", -1.0))
	var held_n := int(an.count())
	kit.hold_life(false)
	var t_un := _now()
	await _until(func() -> bool: return int(an.count()) == 0, 4.0)
	var after := _now() - t_un
	_a("桩冻结", held_n == 2 and l2 > 0.0 and l3 > 0.0 and is_equal_approx(l2, l2b) and is_equal_approx(l3, l3b) and after >= l3 - 0.02 and after <= l3 + 0.1,
			"hold_life 开着等了 %.1f 秒（比剩下的寿命长）：两根都还在 %s，剩余 %.2f / %.2f 秒没动；松开后 %.3f 秒熄完（应 %.2f）" % [1.2 + maxf(l3, 0.0), str(held_n == 2), l2b, l3b, after, l3])
	# 全部引爆 + kit 的口
	var f2 := _sent(IDS.FX_ROD)
	var blow0 := int(an.stat["blow"])
	var base: Vector3 = (w._d(1).get("home") as Vector3)
	var ra := int(kit.add_rod(base + _fwd() * 6.0))
	var rb := int(kit.add_rod(base + _fwd() * 9.0, 3.0, 2.0))
	var rods_in := 0
	for e: Dictionary in kit.anchors():
		if str(e.get("kind", "")) == "rod":
			rods_in += 1
	var near: Dictionary = an.nearest(base + _fwd() * 8.6, 3.0)
	var out: Variant = kit.ask("anchor", "detonate_all")
	var out_n := (out as Array).size() if out is Array else -1
	_a("桩引爆", ra > 0 and rb > ra and rods_in == 2 and int(near.get("id", -1)) == rb and out_n == 2 and int(an.count()) == 0 and int(an.stat["blow"]) - blow0 == 2 and _sent(IDS.FX_ROD) - f2 == 4,
			"kit.add_rod 立了两根（id %d / %d），kit.anchors() 里 %d 根，nearest 找到 id %d；detonate_all 返回 %d 条、表里剩 %d 根，ROD 画面号 %d 个（立 2 + 引爆 2）" % [
			ra, rb, rods_in, int(near.get("id", -1)), out_n, int(an.count()), _sent(IDS.FX_ROD) - f2])


# ================================================================ 五、裂隙二段

func _t_tear() -> void:
	if not await _fresh():
		_a("裂隙", false, "起步失败")
		return
	var home: Vector3 = w._d(1).get("home")
	_away()
	# A 在正前（瞄着它）、B 在 A 后面 5 米、偏出线 0.5 米（直击半径和缝宽之内）
	var a := _spy(home)
	player.air.target = a
	await _frames(2)
	var c: Vector3 = player.center()
	var dir := (a.aim_point() - c).normalized()
	var lat := dir.cross(Vector3.UP).normalized()
	var b := _spy(a.aim_point() + dir * 5.0 + lat * 0.5 - Vector3(0.0, 1.15, 0.0))
	await _frames(2)
	var i0 := _log_n()
	var shot: Dictionary = await _shoot(float(HOLD[0]))
	if shot.is_empty():
		_a("裂隙", false, "没放出来")
		return
	await _frames(2)
	await _snap("tear_open")
	await _done()
	await _sleep(0.2)
	var hit_ct := -1.0
	var tear_ct := -1.0
	var tear_rt := -1.0
	var hit_rt := -1.0
	var lg: Array = ch.log
	for i in range(i0, lg.size()):
		var e: Array = lg[i]
		if e[3] is Dictionary and int((e[3] as Dictionary).get("id", 0)) == b.get_instance_id():
			if str(e[0]) == "hit":
				hit_ct = float(e[2])
				hit_rt = float(e[1])
			elif str(e[0]) == "tear":
				tear_ct = float(e[2])
				tear_rt = float(e[1])
	var gap := tear_ct - hit_ct
	var base := float(player.call("hero_base"))
	var ok_b := b.got.size() == 2
	var t_dir := Vector3.ZERO
	var t_kb := -1.0
	var t_ps := -1.0
	var t_u := -1.0
	var t_heavy := true
	if ok_b:
		var t: Dictionary = b.got[1]
		t_dir = t["dir"]
		t_kb = float(t.get("kb", 0.0))
		t_ps = float(t.get("pstun", 0.0))
		t_u = float(t.get("dmg", 0.0)) / base
		t_heavy = bool(t.get("heavy", false))
	# 「往缝里拉」应该指向哪：B 到这一发实际弹道（起点 + 方向）上最近的那一点
	var sf: Vector3 = shot["from"]
	var sd: Vector3 = shot["dir0"]
	var bp := b.aim_point()
	var to_seam := sf + sd * (bp - sf).dot(sd) - bp
	var off_m := to_seam.length()
	var want_dir := to_seam.normalized() if off_m > 0.01 else -lat
	_a("裂隙合拢时刻", hit_ct > 0.0 and gap >= IDS.TEAR_CLOSE - 0.001 and gap <= IDS.TEAR_CLOSE + FRAME2,
			"矛扫过 B 之后 %.3f 秒（战斗时钟，应 %.2f）缝合上判了它；真实时间隔了 %.3f 秒（含落地顿帧）" % [gap, IDS.TEAR_CLOSE, tear_rt - hit_rt])
	_a("裂隙命中包", ok_b and absf(t_u - IDS.TEAR_U * dk) <= 0.02 and is_equal_approx(t_kb, IDS.TEAR_KB) and is_equal_approx(t_ps, IDS.TEAR_PSTUN) and not t_heavy and t_dir.dot(want_dir) >= 0.98 and off_m <= IDS.TEAR_W * 0.5,
			"B（离弹道 %.2f 米）一共挨了 %d 下；第二下 %.3f 单位（应 %.3f）、kb %.1f（应 %.0f）、pstun %.2f（应 %.2f）、轻击 %s，方向 · 指向缝 = %.2f（应 ≈ 1）" % [
			off_m, b.got.size(), t_u, IDS.TEAR_U * dk, t_kb, IDS.TEAR_KB, t_ps, IDS.TEAR_PSTUN, str(not t_heavy), t_dir.dot(want_dir)])
	var a_dir := Vector3.ZERO
	if a.got.size() >= 2:
		a_dir = (a.got[1] as Dictionary)["dir"]
	var d0: Vector3 = shot["dir0"]
	var first: Dictionary = a.got[0] if a.got.size() >= 1 else {}
	_a("裂隙只拉一次", a.got.size() == 2 and a_dir.dot(-d0) >= 0.95 and bool(first.get("ranged", false)) and is_equal_approx(float(first.get("pstun", 0.0)), IDS.CHG_T1_PSTUN) and int(shot["tears"]) == 2,
			"A（就在线上）挨了 %d 下：直击（ranged %s、pstun %.2f）+ 合拢 1 下，合拢那下顺着缝往回拽（方向 · 来向 = %.2f）；这一发裂隙一共判了 %d 人次" % [
			a.got.size(), str(bool(first.get("ranged", false))), float(first.get("pstun", 0.0)), a_dir.dot(-d0), int(shot["tears"])])
	_free_extra()


# ================================================================ 六、护体 / 破防

func _t_break() -> void:
	if not await _fresh():
		_a("护体", false, "起步失败")
		return
	var home: Vector3 = w._d(1).get("home")
	_away()
	var foe := _foe(home + Vector3.UP * 0.4)
	await _sleep(0.6)
	var base := float(player.call("hero_base"))
	var res := [-9, -9]
	var lost := [0.0, 0.0]
	var gd := [0.0, 0.0]
	var st_after := [-1, -1]
	for k in 2:
		if k == 1:
			if not await _fresh():
				break
			_away()
		var tier: int = 1 if k == 0 else 3
		player.air.target = foe
		var fd: Vector3 = foe.call("center") - player.center()
		foe.set("_facing", atan2(fd.x, fd.z))
		foe.set("guard_hp", float(foe.get("guard_max")))
		foe.call("_enter", FOE_GUARD, 6.0)
		var hp0 := float(foe.get("hp"))
		var g0 := float(foe.get("guard_hp"))
		var i0 := _log_n()
		var keep := func() -> void:
			if int(foe.get("state")) != FOE_GUARD:
				foe.call("_enter", FOE_GUARD, 6.0)
			var fd2: Vector3 = foe.call("center") - player.center()
			foe.set("_facing", atan2(fd2.x, fd2.z))
		var shot: Dictionary = await _shoot(float(HOLD[tier - 1]), keep)
		if shot.is_empty():
			continue
		await _until(func() -> bool: return int(shot["hits"]) > 0 or bool(shot["landed"]), 1.5)
		var he := _log("hit", i0)
		res[k] = int((he[3] as Dictionary).get("res", -9)) if not he.is_empty() else -9
		await _frames(1)
		lost[k] = (hp0 - float(foe.get("hp"))) / base
		gd[k] = g0 - float(foe.get("guard_hp"))
		st_after[k] = int(foe.get("state"))
		if k == 1:
			await _snap("break")
		await _done()
	_a("护体挡一档", int(res[0]) == 1 and float(lost[0]) <= 0.001 and float(gd[0]) > 0.0, "陪练正面护体：一档返回 %d（1 = 被挡），掉血 %.3f 单位，护体值削了 %.1f" % [int(res[0]), float(lost[0]), float(gd[0])])
	var want := float(IDS.CHG_U[2]) * dk
	_a("三档破防", int(res[1]) == 2 and absf(float(lost[1]) - want) <= want * 0.05 and int(st_after[1]) == FOE_CRUSH,
			"三档（brk）返回 %d（2 = 破防），掉血 %.3f 单位（应 %.3f），陪练状态 %d（%d = 破防硬直）" % [int(res[1]), float(lost[1]), want, int(st_after[1]), FOE_CRUSH])
	_free_extra()


# ================================================================ 七、触屏左摇杆瞄准

func _t_aim() -> void:
	var touch := bool(player.cam.touch_mode)
	if not touch:
		w._say("lz48 chg-左摇杆 跳过：不是触屏模式（左摇杆瞄准只在触屏生效，跑的时候带 --touch）")
		return
	# 下拉到底：射脚前的地面，主动立桩
	if not await _fresh():
		_a("下拉立桩", false, "起步失败")
		return
	_away()
	await _frames(4)
	var box := {"pos": Vector3.ZERO}
	var each := func() -> void:
		box["pos"] = player.global_position
	var b0 := int(ch.stat["blast"])
	Input.action_press("move_back")
	var shot: Dictionary = await _shoot(float(HOLD[0]), each)
	Input.action_release("move_back")
	if shot.is_empty():
		_a("下拉立桩", false, "没放出来")
	else:
		await _landed(shot)
		await _snap("plant")
		var land: Vector3 = shot["land"]
		var feet: Vector3 = box["pos"]
		var hd := Vector2(land.x - feet.x, land.z - feet.z).length()
		var rod: Dictionary = an.get_rod(int(shot["rod"]))
		var rp: Vector3 = rod.get("pos", Vector3.INF)
		_a("下拉立桩", bool(shot["plant"]) and hd >= IDS.AIM_GROUND_NEAR - 0.8 and hd <= IDS.AIM_GROUND_NEAR + 0.8 and rp.distance_to(land) <= 1.5 and int(ch.stat["blast"]) - b0 == 1,
				"左摇杆下拉到底：矛落在脚前 %.2f 米（拉满应 %.0f，范围 %.0f~%.0f），桩在 %s，blast %d 次" % [hd, IDS.AIM_GROUND_NEAR, IDS.AIM_GROUND_NEAR, IDS.AIM_GROUND_FAR, _v(rp), int(ch.stat["blast"]) - b0])
		await _done()
	# 横偏 / 上抬
	var names := ["右偏", "上抬"]
	var acts := ["move_right", "move_forward"]
	for k in 2:
		if not await _fresh():
			_a("左摇杆" + str(names[k]), false, "起步失败")
			continue
		_away()
		await _frames(4)
		var bx := {"base": Vector3.FORWARD}
		var each2 := func() -> void:
			bx["base"] = (kit.target_or_aim({"from": player.center(), "range": IDS.CHG_RANGE}) as Dictionary)["dir"]
		Input.action_press(str(acts[k]))
		var sh: Dictionary = await _shoot(0.6, each2)
		Input.action_release(str(acts[k]))
		if sh.is_empty():
			_a("左摇杆" + str(names[k]), false, "没放出来")
			continue
		var d0: Vector3 = sh["dir0"]
		var bd: Vector3 = bx["base"]
		var off: Vector2 = ch._off
		if k == 0:
			var a0 := Vector2(bd.x, bd.z).angle_to(Vector2(d0.x, d0.z))      # 俯视：正 = 往右
			var deg := rad_to_deg(a0)
			_a("左摇杆右偏", rad_to_deg(off.x) >= IDS.AIM_YAW_DEG - 1.0 and rad_to_deg(off.x) <= IDS.AIM_YAW_DEG + 0.1 and deg >= 18.0 and deg <= 42.0,
					"右推到底：瞄准偏移 %.1f°（应 %.0f°）；出手方向比不推时往右偏了 %.1f°（准星视线从镜头出发、人在镜头前面，所以比 25° 大一些）" % [rad_to_deg(off.x), IDS.AIM_YAW_DEG, deg])
		else:
			var up_deg := rad_to_deg(asin(clampf(d0.y, -1.0, 1.0)) - asin(clampf(bd.y, -1.0, 1.0)))
			_a("左摇杆上抬", rad_to_deg(off.y) >= IDS.AIM_UP_DEG - 0.5 and rad_to_deg(off.y) <= IDS.AIM_UP_DEG + 0.1 and up_deg >= 5.0 and up_deg <= 25.0,
					"前推到底：瞄准偏移 +%.1f°（应 +%.0f°）；出手方向比不推时抬了 %.1f°" % [rad_to_deg(off.y), IDS.AIM_UP_DEG, up_deg])
		await _landed(sh)
		await _done()
	# 2026-12-07 攻键摇杆（按住「攻」的手指拖）：触屏控件把读数写在 player 的 meta "atk_stick"，这里直接写它（左拖到底 / 上拖到底）
	var anames := ["左偏", "上抬"]
	var avs := [Vector2(-1.0, 0.0), Vector2(0.0, -1.0)]
	for k in 2:
		if not await _fresh():
			_a("攻键摇杆" + str(anames[k]), false, "起步失败")
			continue
		_away()
		await _frames(4)
		var bx3 := {"base": Vector3.FORWARD, "on": false}
		var each3 := func() -> void:
			bx3["base"] = (kit.target_or_aim({"from": player.center(), "range": IDS.CHG_RANGE}) as Dictionary)["dir"]
			bx3["on"] = bool(bx3["on"]) or bool(kit.call("atk_stick_on"))
		player.set_meta("atk_stick", avs[k])
		var sh3: Dictionary = await _shoot(float(HOLD[0]) + 0.1, each3)
		player.set_meta("atk_stick", Vector2.ZERO)
		if sh3.is_empty():
			_a("攻键摇杆" + str(anames[k]), false, "没放出来")
			continue
		var d3: Vector3 = sh3["dir0"]
		var b3: Vector3 = bx3["base"]
		var off3: Vector2 = ch._off
		if k == 0:
			var deg3 := rad_to_deg(Vector2(b3.x, b3.z).angle_to(Vector2(d3.x, d3.z)))
			_a("攻键摇杆左偏", bool(bx3["on"]) and rad_to_deg(off3.x) <= -IDS.AIM_DRAG_YAW_DEG + 1.5 and deg3 <= -28.0 and deg3 >= -70.0,
					"按住「攻」往左拖到底：攻键轮盘亮着 %s；瞄准偏移 %.1f°（应 −%.0f°）；出手方向比不拖时往左偏了 %.1f°" % [str(bx3["on"]), rad_to_deg(off3.x), IDS.AIM_DRAG_YAW_DEG, -deg3])
		else:
			var up3 := rad_to_deg(asin(clampf(d3.y, -1.0, 1.0)) - asin(clampf(b3.y, -1.0, 1.0)))
			_a("攻键摇杆上抬", bool(bx3["on"]) and rad_to_deg(off3.y) >= IDS.AIM_DRAG_UP_DEG - 1.5 and up3 >= 12.0 and up3 <= 40.0,
					"按住「攻」往上拖到底：攻键轮盘亮着 %s；瞄准偏移 +%.1f°（应 +%.0f°）；出手方向比不拖时抬了 %.1f°" % [str(bx3["on"]), rad_to_deg(off3.y), IDS.AIM_DRAG_UP_DEG, up3])
		await _landed(sh3)
		await _done()


# ================================================================ 八、真人在场

func _t_real() -> void:
	# 定势 0.20、弹速 90、命中包
	if not await _fresh():
		_a("真人定势", false, "起步失败")
		return
	var home: Vector3 = w._d(1).get("home")
	_away()
	var r := _spy(home, true)
	player.air.target = r
	await _frames(2)
	var i0 := _log_n()
	var shot: Dictionary = await _shoot(float(HOLD[0]))
	if shot.is_empty():
		_a("真人定势", false, "没放出来")
	else:
		await _landed(shot)
		var set_e := _log("settle", i0)
		var settle := float(set_e[3]) if not set_e.is_empty() else -1.0
		var took := _lt("fire", i0) - _lt("settle", i0)
		var fly_t := float(shot["ct_land"]) - float(shot["ct0"])
		var path := float(shot["s"])
		var first: Dictionary = r.got[0] if r.got.size() >= 1 else {}
		_a("真人定势", is_equal_approx(settle, IDS.CHG_SETTLE_REAL) and took >= IDS.CHG_SETTLE_REAL - 0.001 and took <= IDS.CHG_SETTLE_REAL + FRAME2,
				"附近有真人：定势 %.2f 秒（应 %.2f），松手到出膛实际 %.3f 秒" % [settle, IDS.CHG_SETTLE_REAL, took])
		_a("真人弹速", is_equal_approx(float(shot["speed"]), IDS.CHG_SPEED_REAL) and absf(fly_t - path / IDS.CHG_SPEED_REAL) <= 0.05 and bool(shot["real"]),
				"弹速 %.0f 米/秒（应 %.0f）：%.1f 米飞了 %.3f 秒（战斗时钟，应 %.3f）" % [float(shot["speed"]), IDS.CHG_SPEED_REAL, path, fly_t, path / IDS.CHG_SPEED_REAL])
		var u1 := float(first.get("dmg", 0.0)) / float(player.call("hero_base"))
		_a("真人命中包", bool(first.get("ranged", false)) and not bool(first.get("heavy", true)) and is_equal_approx(float(first.get("pstun", 0.0)), IDS.CHG_T1_PSTUN)
				and is_equal_approx(float(first.get("kb", 0.0)), float(IDS.CHG_KB[0])) and absf(u1 - float(IDS.CHG_U[0]) * dk) <= 0.03,
				"一档打在扮真人的木桩上：%.3f 单位（应 %.3f）、ranged %s、轻击 %s、kb %.0f、pstun %.2f" % [u1, float(IDS.CHG_U[0]) * dk, str(bool(first.get("ranged", false))),
				str(not bool(first.get("heavy", true))), float(first.get("kb", 0.0)), float(first.get("pstun", 0.0))])
		await _done()
	_free_extra()
	# 吸附锥按档位收窄：真人偏在视线右边 8.5°。一档（12°）吸过去打中；三档（5°）不吸，矛照准星直飞、打不到他
	var deg := 8.5
	for k in 2:
		var tier: int = 1 if k == 0 else 3
		var nm := "真人锥-%d档" % tier
		if not await _fresh():
			_a(nm, false, "起步失败")
			continue
		_away()
		var bx := {"spy": null, "ang": -1.0}
		var place_at := 0.25 if tier == 1 else 1.0
		var each := func() -> void:
			player.cam.pitch = 0.0
			if bx["spy"] == null and float(ch.held()) >= place_at:
				var ray: Array = kit._aim_ray(Vector2.ZERO)
				var o: Vector3 = ray[0]
				var d: Vector3 = ray[1]
				var dr := d.rotated(Vector3.UP, -deg_to_rad(deg))
				bx["spy"] = _spy(o + dr * 16.0 - Vector3(0.0, 1.15, 0.0), true)
		for i in 12:
			player.cam.pitch = 0.0
			await s.get_tree().process_frame
		var sh: Dictionary = await _shoot(float(HOLD[tier - 1]), each)
		if sh.is_empty() or bx["spy"] == null:
			_a(nm, false, "没放出来 / 没摆上目标")
			continue
		var p: Spy = bx["spy"]
		await _landed(sh)
		await _frames(2)
		var tw: Variant = sh["target"]
		var tgt: Variant = (tw as WeakRef).get_ref() if tw is WeakRef else null
		var ranged_n := 0
		for g: Dictionary in p.got:
			if bool(g.get("ranged", false)):
				ranged_n += 1
		var d0: Vector3 = sh["dir0"]
		var from: Vector3 = sh["from"]
		var v := p.aim_point() - from
		var side := (v - d0 * v.dot(d0)).length()
		if tier == 1:
			_a(nm, tgt == p and ranged_n == 1, "真人偏出视线 %.1f°，一档收窄锥 %.0f°：吸过去了 %s，直击打中 %d 下（弹道离他 %.2f 米）" % [deg, float(IDS.CHG_CONE_REAL_DEG[0]), str(tgt == p), ranged_n, side])
		else:
			_a(nm, tgt == null and ranged_n == 0 and side > float(IDS.CHG_R_REAL[2]), "真人偏出视线 %.1f°，三档收窄锥 %.0f°：没吸 %s，直击打中 %d 下（弹道离他 %.2f 米，判定半径 %.1f）" % [
					deg, float(IDS.CHG_CONE_REAL_DEG[2]), str(tgt == null), ranged_n, side, float(IDS.CHG_R_REAL[2])])
		await _done()
		_free_extra()


# ================================================================ 九、打断 / 霸体

func _poke() -> int:
	player.air.set("_iframe", 0.0)
	player.air.set("_prot", 0.0)
	return int(player.air.call("receive_attack", w._d(1), {"dmg": 1.0, "dir": -_fwd(), "heavy": false, "kb": 2.0, "contact": player.center()}))


func _t_cut() -> void:
	# 一档出了以后（矛已经成形）挨一下：散掉、不出手
	if not await _fresh():
		_a("打断", false, "起步失败")
		return
	var f_form := _sent(IDS.FX_FORM)
	var fire0 := int(ch.stat["fire"])
	var cut0 := int(ch.stat["cancel"])
	var i0 := _log_n()
	Input.action_press("attack")
	var started := bool(kit.ask("charge", "start", [true]))
	await _until(func() -> bool: return float(ch.held()) >= 0.4 or not bool(ch.active()), 2.0)
	var formed := ch._form_node() != null
	var tier0 := int(ch.tier())
	var ret := _poke()
	await _frames(3)
	var off_now := not bool(ch.active()) and not bool(ch.busy())
	var form_left := ch._form_node() != null
	await _sleep(1.2)
	Input.action_release("attack")
	var n_form := _sent(IDS.FX_FORM) - f_form
	var why := _log("cancel", i0)
	_a("打断", started and tier0 == 1 and ret == 0 and off_now and int(ch.stat["cancel"]) - cut0 == 1 and int(ch.stat["fire"]) == fire0 and n_form == 3 and int(ch.shots()) == 0 and not form_left,
			"蓄到 0.4 秒（一档，身前的矛节点在 %s）挨一下轻击（返回 %d）：3 帧内退出蓄力 %s（%s），之后 1.2 秒没出手 %s；FORM 画面号 %d 个（起 + 一档 + 被打断），矛节点还在 %s" % [
			str(formed), ret, str(off_now), str(why[3]) if not why.is_empty() else "-", str(int(ch.stat["fire"]) == fire0), n_form, str(form_left)])
	# 0.80 之后：霸体扛住，照样蓄到三档放出去
	if not await _fresh():
		_a("霸体", false, "起步失败")
		return
	var bx := {"ret": -9, "st": -1, "mv": "", "act": false, "at": -1.0, "hp0": 0.0, "hp1": 0.0}
	var each := func() -> void:
		if int(bx["ret"]) == -9 and float(ch.held()) >= 0.95:
			bx["hp0"] = float(player.melee.hp)
			bx["at"] = float(ch.held())
			bx["ret"] = _poke()
			bx["hp1"] = float(player.melee.hp)
			bx["st"] = int(player.air.state)
			bx["mv"] = str(player.air.move_id)
			bx["act"] = bool(ch.active())
	var shot: Dictionary = await _shoot(float(HOLD[2]), each)
	_a("霸体", int(bx["ret"]) == 0 and int(bx["st"]) == int(player.air.A.ATTACK) and str(bx["mv"]) == IDS.MV_CHG2 and bool(bx["act"]) and not shot.is_empty() and int(shot.get("tier", 0)) == 3,
			"蓄到 %.2f 秒挨一下轻击（返回 %d，血 %.1f → %.1f）：还在 %s、蓄力没断 %s，照样蓄满放出三档 %s" % [float(bx["at"]), int(bx["ret"]), float(bx["hp0"]), float(bx["hp1"]),
			str(bx["mv"]), str(bool(bx["act"])), str(not shot.is_empty() and int(shot.get("tier", 0)) == 3)])
	await _done()


# ================================================================ 十、0.24 秒门槛（经 lz_m1）

func _t_gate() -> void:
	if not bool(kit._m1_has):
		w._say("lz48 chg-门槛 跳过：lz_m1 还没接管攻键（没写 m1_press）；lz_charge.start() 由它在 S1 沉身按满 %.2f 秒时调" % IDS.HOLD_T)
		return
	# 点按：不进蓄力
	if not await _fresh():
		_a("门槛-点按", false, "起步失败")
		return
	var st0 := int(ch.stat["start"])
	Input.action_press("attack")
	player.air.press_attack()
	await _sleep(0.10)
	Input.action_release("attack")
	kit.call("m1_release")
	await _sleep(0.7)
	_a("门槛-点按", int(ch.stat["start"]) == st0, "按 0.10 秒就松：没进蓄力 %s（主矛状态 %s）" % [str(int(ch.stat["start"]) == st0), str(IDS.SP_NAMES[int(kit.spear_state())])])
	# 长按：0.24 秒进蓄力，接着蓄到一档松手
	if not await _fresh():
		_a("门槛-长按", false, "起步失败")
		return
	var i0 := _log_n()
	var d1: Node3D = w._d(1)
	Input.action_press("attack")
	player.air.press_attack()
	var tp := _now()
	var mv0 := str(player.air.move_id)
	await _until(func() -> bool: return bool(ch.active()), 1.0)
	var took := _lt("start", i0) - tp
	var went := bool(ch.active())
	await _until(func() -> bool: return float(ch.held()) >= float(HOLD[0]) or not bool(ch.active()), 2.0)
	Input.action_release("attack")
	kit.call("m1_release")
	await _until(func() -> bool: return not bool(ch.active()), 1.0)
	var shot: Dictionary = ch.last_shot if went else {}
	if went:
		await _until(func() -> bool: return int(shot.get("hits", 0)) > 0 or bool(shot.get("landed", false)), 1.5)
		await _frames(1)
	var direct := _lost(d1)
	var want := float(IDS.CHG_U[0]) * dk
	_a("门槛-长按", went and took >= IDS.HOLD_T - 0.02 and took <= IDS.HOLD_T + FRAME2 and int(shot.get("tier", 0)) == 1 and absf(direct - want) <= want * 0.03,
			"按下后先是 %s，%.3f 秒（应 %.2f）转进蓄力 %s；再蓄到一档松手：放出 %d 档，木桩直击 %.3f 单位（应 %.3f）" % [mv0, took, IDS.HOLD_T, str(went), int(shot.get("tier", 0)), direct, want])
	await _done()


# ================================================================ 十一、remote_fx

func _t_remote() -> void:
	if not await _fresh():
		_a("远端画面", false, "起步失败")
		return
	_away()
	var cs: GDScript = load(CHG_PATH)
	var asr: GDScript = load(ANC_PATH)
	var tree: SceneTree = s.get_tree()
	var n0 := tree.get_nodes_in_group(IDS.REMOTE_GROUP).size()
	var c: Vector3 = player.center() + _fwd() * 6.0 + Vector3.UP * 1.0
	var f := _fwd()
	var calls := 0
	var yes := 0
	var peak := 0
	for aw_on: bool in [false, true]:
		for sub: int in [IDS.FORM_CHG, IDS.FORM_CHG_TIER, IDS.FORM_CHG_OFF]:
			for val: int in ([1, 2, 3] if sub == IDS.FORM_CHG_TIER else [0]):
				calls += 1
				if bool(cs.call("remote_fx", IDS.FX_FORM, c, f, IDS.roll(sub, val, aw_on), Color.WHITE)):
					yes += 1
		for tier: int in [1, 2, 3]:
			calls += 2
			if bool(cs.call("remote_fx", IDS.FX_FIRE, c, f * 22.0, IDS.roll(tier, 70, aw_on), Color.WHITE)):
				yes += 1
			var bend := c + f * 22.0
			var land := bend + (f * 0.42 + Vector3.DOWN).normalized() * 2.5
			if bool(cs.call("remote_fx", IDS.FX_FIRE2, bend, land - bend, IDS.roll(tier, 70, aw_on), Color.WHITE)):
				yes += 1
		var rp: Vector3 = c + f * (10.0 if aw_on else 14.0)
		rp.y = float(kit.floor_y(rp))
		for it: Array in [[IDS.ROD_UP, 12], [IDS.ROD_PULSE, 0], [IDS.ROD_POP, 1], [IDS.ROD_UP, 12], [IDS.ROD_BLOW, 0]]:
			calls += 1
			if bool(asr.call("remote_fx", IDS.FX_ROD, rp, (f * 0.42 + Vector3.DOWN).normalized() * 3.0, IDS.roll(int(it[0]), int(it[1]), aw_on), Color.WHITE)):
				yes += 1
		peak = maxi(peak, tree.get_nodes_in_group(IDS.REMOTE_GROUP).size() - n0)
		await _frames(3)
		if not aw_on:
			await _snap("remote")
	var not_mine := bool(cs.call("remote_fx", IDS.FX_FORM, c, f, IDS.roll(IDS.FORM_S5, 0, false), Color.WHITE)) or bool(cs.call("remote_fx", IDS.FX_ROD, c, f, 0.0, Color.WHITE)) \
			or bool(asr.call("remote_fx", IDS.FX_FIRE, c, f, 0.0, Color.WHITE))
	await _sleep(4.0)
	var left := tree.get_nodes_in_group(IDS.REMOTE_GROUP).size() - n0
	var form_left := tree.get_nodes_in_group("lz48_rform").size()
	_a("远端画面", yes == calls and not not_mine and left <= 0 and form_left == 0,
			"FORM / FIRE / FIRE2 / ROD 各子类型 × 平时 / 觉醒 共 %d 次，认下 %d 次；不归自己的号没认 %s；远端节点最多同时 %d 个，4 秒后剩 %d 个（凝结的矛剩 %d）" % [
			calls, yes, str(not not_mine), peak, left, form_left])


# ================================================================ 十二、传承结束的清理

func _t_end() -> void:
	# 蓄到一半（矛已成形、带着霸体）时传承收掉
	if not await _fresh():
		_a("结束清理", false, "起步失败")
		return
	_away()
	var fr: Node = player.fruit
	var rid := int(kit.add_rod((player.global_position as Vector3) + _fwd() * 9.0))
	Input.action_press("attack")
	var started := bool(kit.ask("charge", "start", [true]))
	await _until(func() -> bool: return float(ch.held()) >= 1.0 or not bool(ch.active()), 2.0)
	var mid := bool(ch.active())
	fr.call("end", "reset")
	Input.action_release("attack")
	await _frames(3)
	var ok1 := started and mid and rid > 0 and not bool(ch.active()) and not bool(ch.busy()) and int(ch.shots()) == 0 and int(an.count()) == 0 and ch._form_node() == null
	_a("结束清理-蓄力中", ok1, "蓄到 1.0 秒时传承结束：蓄力还开着 %s、飞行物 %d、雷桩 %d 根、身前的矛节点还在 %s" % [str(bool(ch.busy())), int(ch.shots()), int(an.count()), str(ch._form_node() != null)])
	# 三档的矛在路上 / 刚落地（落点爆还没到点）时传承收掉
	if not await _fresh():
		_a("结束清理-飞行中", false, "重吃失败")
		return
	_away()
	var up := func() -> void:
		player.cam.pitch = 0.3
	for i in 12:
		up.call()
		await s.get_tree().process_frame
	var shot: Dictionary = await _shoot(float(HOLD[2]), up)
	if shot.is_empty():
		_a("结束清理-飞行中", false, "没放出来")
		return
	await _frames(2)
	var flying := int(ch.shots())
	var landed0 := bool(shot["landed"])
	(player.fruit as Node).call("end", "reset")
	await _frames(3)
	var burst0 := int(ch.stat["burst"])
	var land0 := int(ch.stat["land"])
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 900:
		await s.get_tree().process_frame
	_a("结束清理-飞行中", flying == 1 and not landed0 and int(ch.shots()) == 0 and not bool(ch.busy()) and int(an.count()) == 0 and int(ch.stat["burst"]) == burst0 and int(ch.stat["land"]) == land0,
			"三档出膛 2 帧后（矛在路上 %s）传承结束：飞行物 %d、雷桩 %d 根；之后 0.9 秒没再落地 / 没补落点爆（落地 %d → %d，落点爆 %d → %d）" % [
			str(flying == 1 and not landed0), int(ch.shots()), int(an.count()), land0, int(ch.stat["land"]), burst0, int(ch.stat["burst"])])
