extends RefCounted
## 上古传承「离火葫芦」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=lh13_look,lh13_m1,lh13_3c,lh13_heat,lh13_e,lh13_z,lh13_q,lh13_r,lh13_chain,lh13_aw,lh13_end,lh13_net --touch
## 试剑台、面前三个木桩（地上的 kind 0）。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_lh13_*.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = 招式单位 × 熟练倍率 dk × 觉醒倍率 ak。
## 断言量的是机制本身：m1_press 接管（按住不进蓄力、点按出火珠）、喷火只扣血（chip）、火候涨 / 过热拒招 / 真火版更痛、喷火反冲（往前喷退、往后喷冲）、
## 火遁 14 米、火墙穿过 + 灼烧、火柱 1.2 秒封顶 1.08、放完过热；觉醒三招；终结收掉；远端画面不报错、节点收干净。
## 等待一律等游戏里的事件（喷了几跳、火球炸没炸、招收没收）：机器忙、帧率掉的时候按墙上时间等会拍早。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/lihuo_hulu/kit_lihuo_hulu.gd")
const LhFx := preload("res://scripts/inherit/lihuo_hulu/lh_fx.gd")
const LhGourd := preload("res://scripts/inherit/lihuo_hulu/lh_gourd.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "lihuo_hulu"
const TAGS := ["lh13_look", "lh13_m1", "lh13_3c", "lh13_heat", "lh13_e", "lh13_z", "lh13_q", "lh13_r", "lh13_chain", "lh13_aw", "lh13_end", "lh13_net", "lh13_film"]

var s: Node
var player: Node
var kit: Node = null
var all_ok := true
var _h0: Array = []
var npass := 0
var nfail := 0


func _say(t: String) -> void:
	s.call("say", t)


func _pf(ok: bool) -> String:
	if ok:
		npass += 1
	else:
		nfail += 1
		all_ok = false
	return "PASS" if ok else "FAIL"


func _d(i: int) -> Node3D:
	return (s.get("dummies") as Array)[i]


func _hb() -> float:
	return float(player.call("hero_base"))


func _dk() -> float:
	return float(player.get("fruit").call("dmg_k", false))


func _ak() -> float:
	return float(player.get("air").call("_base")) / _hb()


func _near(v: float, want: float, tol := 0.15) -> bool:
	return absf(v - want) <= maxf(want * tol, 0.03)


func _base_hp() -> void:
	_h0.clear()
	for i in 3:
		_h0.append(float(_d(i).get("hp")))


func _got(i: int) -> float:
	return (float(_h0[i]) - float(_d(i).get("hp"))) / _hb()


func _st(k: String) -> Variant:
	return (kit.get("stat") as Dictionary).get(k, 0)


func _fwd() -> Vector3:
	return player.get("cam").call("flat_forward")


func _side() -> Vector3:
	return _fwd().cross(Vector3.UP).normalized()


func _heat() -> float:
	return float(kit.get("heat"))


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	for pair: Array in [["lh13_look", _look], ["lh13_m1", _m1], ["lh13_3c", _3c], ["lh13_heat", _heat_t], ["lh13_e", _e], ["lh13_z", _z], ["lh13_q", _q],
			["lh13_r", _r], ["lh13_chain", _chain], ["lh13_aw", _aw], ["lh13_end", _finisher], ["lh13_film", _film], ["lh13_net", _net]]:
		if only.has(str(pair[0])):
			await (pair[1] as Callable).call()
	_say("lh13 总 %s（PASS %d / FAIL %d）" % ["PASS" if all_ok else "FAIL", npass, nfail])


func _equip(lv: int, aw: int) -> void:
	var fr: Node = player.get("fruit")
	if bool(fr.get("active")):
		fr.call("end", "reset")
	InhStore.grant(ID, 1, 0, true)
	var e: Dictionary = (InhStore.data()["owned"] as Dictionary)[ID]
	e["lv"] = clampi(lv, 1, InhDefs.MAX_LV)
	e["aw"] = clampi(aw, 0, 4)
	e["cnt"] = 99
	InhStore.data()["bound"] = ID
	InhStore.data()["eq"] = ID
	fr.call("equipped_id", true)
	fr.call("refresh", ID)
	await s.call("wait", 0.2)


func _keep(aw: bool) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "LihuoHuluKit"
	if not ok:
		_say("lh13 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		nfail += 1
	return ok


func _prep(dist: float, aw := false) -> bool:
	_release_all()
	if not await _keep(aw):
		return false
	var air: Node = player.get("air")
	if not aw and float(air.get("awake_t")) > 0.0:
		air.call("end_awaken")
		var g := 0
		while g < 60 and float(air.get("awake_t")) > 0.0:
			g += 1
			await s.get_tree().process_frame
		await s.call("wait", 0.2)
		kit = player.get("kit")
	s.call("_reset")
	s.call("_keep_fruit_t")
	if aw:
		player.get("air").set("awake_t", maxf(float(player.get("air").get("awake_t")), 9.0))
	kit.call("_spray_stop", "walk")
	kit.call("_clear_all")
	kit.call("lh_set_heat", 0.0)
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	s.call("_park", dist)
	await s.call("wait", 0.45)
	await _wait_idle()
	_base_hp()
	return true


func _release_all() -> void:
	for a: String in ["attack", "move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(a)


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await s.call("wait", gap)


func _wait_stat(key: String, want: int, limit := 4.0) -> void:
	var t0 := Time.get_ticks_msec()
	while int(_st(key)) < want and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


func _wait_idle(limit := 2.5) -> void:
	var air: Node = player.get("air")
	var t0 := Time.get_ticks_msec()
	while int(air.get("state")) != 0 and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


## 等飞着的火珠 / 火球都炸完
func _wait_shots(limit := 4.0) -> void:
	var t0 := Time.get_ticks_msec()
	while not (kit.get("_shots") as Array).is_empty() and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


## 按住「攻」sec 秒（喷火）；stick 推着往前；返回按住期间 air 进没进过蓄力。每帧 touch_look = 玩家在拖镜头（锁定不回正）
func _hold_spray(sec: float, stick := false, yaw_off := 0.0) -> bool:
	var air: Node = player.get("air")
	var cam: Node = player.get("cam")
	var charged := false
	Input.action_press("attack")
	air.call("press_attack")
	if stick:
		Input.action_press("move_forward")
	var t0 := Time.get_ticks_msec()
	var yaw0 := float(cam.get("yaw"))
	var retried := false
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		if yaw_off != 0.0:
			cam.set("yaw", yaw0 + yaw_off)
		cam.call("touch_look")
		if int(air.get("state")) == 3:
			charged = true
		if not retried and Time.get_ticks_msec() - t0 > 300 and not bool(kit.get("_spraying")):
			# 按下那一帧没被接住（上一招的收招 / 状态没回来）：再按一次（真人也会再按）
			retried = true
			_say("（喷火没起来：state=%d move=%s m1_down=%s 过热=%s，再按一次）" % [int(air.get("state")), str(air.get("move_id")), str(kit.get("_m1_down")), str(kit.call("overheated"))])
			air.call("press_attack")
		await s.get_tree().process_frame
	Input.action_release("attack")
	Input.action_release("move_forward")
	kit.call("m1_release")
	await s.get_tree().process_frame
	return charged


# ---------- 常驻外形：平时 / 火候三档 / 觉醒 ----------

func _look() -> void:
	if not await _prep(6.0):
		return
	await s.call("wait", 0.6)
	await _snaps("lh13_look", 3, 0.25)
	var hero: Node3D = player.get("hero")
	var g := LhGourd.of(hero)
	var in_hand: bool = g != null and (g.get("_gourd") as Node3D).get_parent() == hero.get("hand_r")
	var beads := (g.get("_beads") as Array).size() if g != null else 0
	var mp: Vector3 = g.call("mouth_pos") if g != null else Vector3.ZERO
	var mp_ok := mp.distance_to(player.call("center")) < 2.0
	_say("lh13_look 平时 %s：葫芦 %s · 在右手 %s · 葫芦嘴离人 %.2f 米 · 背后火珠 %d 颗（应 3）" % [_pf(g != null and in_hand and beads == 3 and mp_ok),
			str(g != null), str(in_hand), mp.distance_to(player.call("center")), beads])
	kit.call("lh_set_heat", 80.0)
	await s.call("wait", 0.4)
	await s.call("snap", "lh13_look_hot")
	var t1 := int(g.call("heat_tier")) if g != null else -1
	var crack: bool = g != null and (g.get("_crack") as Node3D).visible
	kit.call("lh_set_heat", 100.0)
	await s.call("wait", 0.4)
	await s.call("snap", "lh13_look_over")
	var t2 := int(g.call("heat_tier")) if g != null else -1
	var flame_off: bool = g != null and not (g.get("_flame") as Node3D).visible
	kit.call("lh_set_heat", 0.0)
	await s.call("wait", 0.3)
	var t0 := int(g.call("heat_tier")) if g != null else -1
	_say("lh13_look 火候三档 %s：80 → 档 %d（真火、火纹露出 %s）· 100 → 档 %d（过热、嘴上的火灭 %s）· 0 → 档 %d · 攻键字 %s" % [_pf(t1 == 1 and crack and t2 == 2 and flame_off and t0 == 0),
			t1, str(crack), t2, str(flame_off), t0, str(kit.call("btn_text", "attack"))])
	# 触屏攻键外圈画火候（btn_ring → touch_controls._kit_ring）：40 火色 / 80 真火色 / 过热白 ↔ 烟灰快闪、圈按剩余时间退
	var rings := []
	for hv: float in [40.0, 80.0]:
		kit.call("lh_set_heat", hv)
		await s.call("wait", 0.25)
		rings.append(_ring_now())
		await s.call("snap", "lh13_ring_%d" % int(hv))
	# 95：快过热的预警 —— 真火色往白里呼吸（几帧里颜色在变、一直偏红）
	kit.call("lh_set_heat", 95.0)
	var warn_cols := {}
	var warn_red := true
	for k in 14:
		await s.get_tree().process_frame
		var rw := _ring_now()
		if rw.size() >= 2:
			var wc: Color = rw[1]
			warn_cols[wc.to_html(false)] = true
			warn_red = warn_red and wc.r >= 0.95 and wc.g < wc.r
	await s.call("snap", "lh13_ring_95")
	var warn_ok: bool = warn_cols.size() >= 2 and warn_red
	kit.call("lh_set_heat", 100.0)
	await s.call("wait", 0.2)
	var ov_a := _ring_now()
	await s.call("snap", "lh13_ring_over_a")
	var ov_b := ov_a
	for k in 12:
		await s.get_tree().process_frame
		ov_b = _ring_now()
		if ov_b.size() >= 2 and ov_a.size() >= 2 and ov_b[1] != ov_a[1]:
			break
	await s.call("snap", "lh13_ring_over_b")
	await s.call("wait", 0.5)
	var ov_c := _ring_now()
	kit.call("lh_set_heat", 0.0)
	await s.call("wait", 0.2)
	var r_fire: Array = rings[0]
	var r_true: Array = rings[1]
	var fire_ok: bool = r_fire.size() >= 2 and absf(float(r_fire[0]) - 0.4) < 0.05 and r_fire[1] == Kit.RING_FIRE
	var true_ok: bool = r_true.size() >= 2 and absf(float(r_true[0]) - 0.8) < 0.05 and r_true[1] == Kit.RING_TRUE
	var over_ok: bool = ov_a.size() >= 2 and ov_b.size() >= 2 and ov_c.size() >= 2 and [Kit.RING_OVER_A, Kit.RING_OVER_B].has(ov_a[1]) \
			and ov_a[1] != ov_b[1] and float(ov_c[0]) < float(ov_a[0]) - 0.15
	var tc_ok: bool = _tc_ring_ok()
	_say("lh13_look 攻键火候圈 %s：触屏键接上了 %s · 40 → %s · 80 → %s · 95 预警呼吸 %s（%d 种颜色、偏红 %s）· 过热 %s → %s（闪）· 0.5 秒后圈 %.2f → %.2f（往回退）" % [
			_pf(fire_ok and true_ok and warn_ok and over_ok and tc_ok), str(tc_ok), _ring_s(r_fire), _ring_s(r_true), str(warn_ok), warn_cols.size(), str(warn_red),
			_ring_s(ov_a), _ring_s(ov_b), float(ov_a[0]) if ov_a.size() >= 2 else -1.0, float(ov_c[0]) if ov_c.size() >= 2 else -1.0])
	await _keep(true)
	await s.call("wait", 0.5)
	s.call("_park", 6.0)
	await s.call("wait", 0.4)
	await _snaps("lh13_look_aw", 2, 0.25)
	g = LhGourd.of(hero)
	kit.call("lh_set_heat", 50.0)
	await s.call("wait", 0.25)
	var r_aw := _ring_now()
	await s.call("snap", "lh13_ring_aw")
	kit.call("lh_set_heat", 85.0)
	await s.call("wait", 0.25)
	var r_awt := _ring_now()
	await s.call("snap", "lh13_ring_aw_true")
	kit.call("lh_set_heat", 0.0)
	var aw_ring_ok: bool = r_aw.size() >= 2 and r_aw[1] == Kit.RING_AW and r_awt.size() >= 2 and r_awt[1] == Kit.RING_AW_TRUE
	_say("lh13_look 觉醒 %s：三昧真火配色 %s · 攻键圈 50 → %s · 85 → %s（蓝白）" % [_pf(g != null and bool(g.get("aw")) and aw_ring_ok), str(g.get("aw") if g != null else false),
			_ring_s(r_aw), _ring_s(r_awt)])
	s.call("flush")


## 攻键外圈现在画的是什么（问 kit 的 btn_ring，和触屏每帧问的同一个）
func _ring_now() -> Array:
	var v: Variant = kit.call("btn_ring", "attack")
	return v as Array if v is Array else []


func _ring_s(r: Array) -> String:
	if r.size() < 2:
		return "（不画）"
	var c: Color = r[1]
	return "%.2f #%s" % [float(r[0]), c.to_html(false)]


## 触屏那边确实接上了：--touch 时 touch_controls._kit_ring("attack") 拿到的和 kit 给的一样；别的键不画
func _tc_ring_ok() -> bool:
	var m: Node = s.get("m")
	var tc: Variant = m.get("touch") if m != null else null
	if tc == null or not (tc is Node) or not (tc as Node).has_method("_kit_ring"):
		return true      # 没开触屏（PC 走查）：只验 kit 这边
	var a: Array = (tc as Node).call("_kit_ring", "attack")
	var gd: Array = (tc as Node).call("_kit_ring", "guard")
	return a.size() >= 2 and gd.is_empty()


# ---------- M1：点按火珠 / 按住喷火（chip、不进蓄力、火候涨）----------

func _m1() -> void:
	if not await _prep(8.0):
		return
	var dk := _dk()
	var air: Node = player.get("air")
	var p0 := int(_st("pellets"))
	air.call("press_attack")      # 点按：没按住（m1_held 为假）= 一颗火珠
	await _wait_stat("pellets", p0 + 1, 1.5)
	await s.call("snap", "lh13_m1_pellet")
	await _wait_shots()
	await s.call("wait", 0.2)
	var gp := _got(1)
	_say("lh13_m1 ① 点按火珠 %s：出了 %d 颗 · 木桩 %.2f（应 %.2f）" % [_pf(int(_st("pellets")) == p0 + 1 and _near(gp, Kit.PELLET_U * dk)), int(_st("pellets")) - p0, gp, Kit.PELLET_U * dk])
	# 按住 2 秒（摇杆推着往前顶住反冲）
	await _wait_idle()
	_base_hp()
	var h0 := _heat()
	var sh0 := int(_st("spray_hits"))
	var charged := await _hold_spray(2.0, true)
	var h1 := _heat()
	await s.call("snap", "lh13_m1_after")
	await s.call("wait", 0.2)
	var g1 := _got(1)
	var ticks := int(_st("spray_hits")) - sh0
	var want := Kit.SPRAY_U * float(ticks) * dk
	var ok := not charged and ticks >= 14 and _near(g1, want, 0.1) and g1 >= 1.3 * dk and g1 <= 2.0 * dk and h1 - h0 >= 16.0 and h1 - h0 <= 26.0
	_say("lh13_m1 ② 按住 2 秒 %s：喷了 %d 跳 · 木桩 %.2f（%d × 0.09 = %.2f，1.8 线）· 火候 %.0f → %.0f（应 +22）· 进没进蓄力 %s · 收招原因 %s" % [_pf(ok), ticks, g1, ticks, want,
			h0, h1, str(charged), str((kit.get("stat") as Dictionary).keys().filter(func(k: String) -> bool: return k.begins_with("spray_stop_")))])
	s.call("flush")


# ---------- 3C 喷火反冲：往前喷退 ≥ 6 米 / 往后喷冲 ≥ 6 米 / 火遁 14 米 ----------

func _3c() -> void:
	if not await _prep(8.0):
		return
	var to_t := Proj.aim_of(_d(1)) - (player.call("center") as Vector3)
	to_t.y = 0.0
	var tdir := to_t.normalized()
	var p0: Vector3 = player.get("global_position")
	await _hold_spray(1.0 + Kit.TAP_T, false)
	await s.call("snap", "lh13_3c_back")
	var back := -((player.get("global_position") as Vector3) - p0).dot(tdir)
	await _wait_idle()
	await s.call("wait", 0.3)
	kit.call("lh_set_heat", 0.0)
	# 转身往后喷（镜头转 180°）
	var p1: Vector3 = player.get("global_position")
	await _hold_spray(1.0 + Kit.TAP_T, false, PI)
	await s.call("snap", "lh13_3c_fwd")
	var fwd := ((player.get("global_position") as Vector3) - p1).dot(tdir)
	_say("lh13_3c ① 反冲 %s：对着木桩喷 1 秒往后退 %.1f 米（≥ 6）· 转身往后喷 1 秒往前冲 %.1f 米（≥ 6）" % [_pf(back >= 6.0 and fwd >= 6.0), back, fwd])
	# 火遁：Q 冲 14 米
	if not await _prep(16.0):
		return
	var c0: Vector3 = player.call("center")
	kit.call("press", 2)
	await _wait_stat("q_cast", int(_st("q_cast")) + 1, 1.0)
	await s.call("wait", 0.12)
	await s.call("snap", "lh13_3c_dash")
	await _wait_idle()
	var moved := (player.call("center") as Vector3).distance_to(c0)
	_say("lh13_3c ② 离火遁 %s：冲了 %.1f 米（应 14）· 火候 +%.0f（应 30）" % [_pf(absf(moved - 14.0) <= 2.5 and absf(_heat() - 30.0) <= 4.0), moved, _heat()])
	s.call("flush")


# ---------- 火候：过热拒招 1.5 秒 / 真火版 E 1.05 ----------

func _heat_t() -> void:
	if not await _prep(9.0):
		return
	var dk := _dk()
	kit.call("lh_set_heat", 92.0)
	var ov0 := int(_st("overheats"))
	await _hold_spray(1.0, true)
	var over := int(_st("overheats")) == ov0 + 1 and bool(kit.call("overheated"))
	await s.call("snap", "lh13_heat_over")
	# 过热中：喷 / E 都被拒
	var den0 := int(_st("overheat_denied"))
	player.get("air").call("press_attack")
	kit.call("m1_release")
	kit.call("press", 0)
	var den := int(_st("overheat_denied")) - den0
	var e_cd := float((kit.get("cds") as Array)[0])
	await s.call("wait", 1.7)
	var cleared := not bool(kit.call("overheated")) and _heat() < 1.0
	_say("lh13_heat ① 过热 %s：过热了 %s · 过热中 M1 / E 被拒 %d 次（应 2）· E 冷却没进 %s · 1.7 秒后恢复、火候清零 %s" % [_pf(over and den >= 2 and e_cd <= 0.0 and cleared),
			str(over), den, str(e_cd <= 0.0), str(cleared)])
	# 真火 E：火候 80 → 1.05
	if not await _prep(10.0):
		return
	kit.call("lh_set_heat", 80.0)
	var eh0 := int(_st("e_cast_hot"))
	kit.call("press", 0)
	await _wait_stat("e_cast_hot", eh0 + 1, 1.5)
	await _wait_shots()
	await s.call("wait", 0.3)
	var g1 := _got(1)
	await s.call("snap", "lh13_heat_true_e")
	_say("lh13_heat ② 真火弹 %s：火候 80 放的 E = 真火版 %s · 木桩 %.2f（应 %.2f）· 地上留了火 %s" % [_pf(int(_st("e_cast_hot")) == eh0 + 1 and _near(g1, Kit.ET_U * dk, 0.2)),
			str(int(_st("e_cast_hot")) == eh0 + 1), g1, Kit.ET_U * dk, str((kit.get("_fields") as Array).size() > 0)])
	s.call("flush")


# ---------- E 葫芦炮：0.8、泄火 −40 ----------

func _e() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	kit.call("lh_set_heat", 50.0)
	var e0 := int(_st("e_cast"))
	kit.call("press", 0)
	await s.call("wait", 0.2)
	await s.call("snap", "lh13_e_0")
	await _wait_stat("e_cast", e0 + 1, 1.5)
	var h1 := _heat()
	await _snaps("lh13_e", 3, 0.08)
	await _wait_shots()
	await s.call("wait", 0.25)
	var g1 := _got(1)
	var cd := float(kit.call("_cd_full", 0, false))
	_say("lh13_e 葫芦炮 %s：木桩 %.2f（应 %.2f）· 火候 50 → %.0f（应 10）· 冷却 %.1f" % [_pf(_near(g1, Kit.E_U * dk, 0.2) and absf(h1 - 10.0) <= 3.0 and absf(cd - 6.0) < 0.01),
			g1, Kit.E_U * dk, h1, cd])
	s.call("flush")


# ---------- Z 火墙：穿过 0.35 + 灼烧 4 跳 0.05、火候 +25 ----------

func _z() -> void:
	if not await _prep(6.0):
		return
	var dk := _dk()
	var z0 := int(_st("z_cast"))
	kit.call("press", 1)
	await _wait_stat("z_cast", z0 + 1, 1.5)
	var h1 := _heat()
	await _snaps("lh13_z", 3, 0.15)
	await s.call("wait", 2.4)
	await s.call("snap", "lh13_z_burn")
	var g1 := _got(1)
	var want := (Kit.Z_U + Kit.BURN_U * 4.0) * dk
	_say("lh13_z 火墙 %s：墙里的木桩 %.2f（0.35 + 灼烧 4 × 0.05 = %.2f）· 穿墙 %d · 灼烧 %d 跳 · 火候 +%.0f（应 25）" % [_pf(_near(g1, want, 0.15) and absf(h1 - 25.0) <= 3.0),
			g1, want, int(_st("wall_hits")), int(_st("burn_hits")), h1])
	s.call("flush")


# ---------- Q 离火遁：冲过木桩 0.3 ----------

func _q() -> void:
	if not await _prep(7.0):
		return
	var dk := _dk()
	var q0 := int(_st("q_cast"))
	kit.call("press", 2)
	await _wait_stat("q_cast", q0 + 1, 1.0)
	await _snaps("lh13_q", 3, 0.08)
	await _wait_idle()
	var g1 := _got(1)
	_say("lh13_q 离火遁 %s：冲过的木桩 %.2f（应 %.2f）· 碰到 %d" % [_pf(_near(g1, Kit.Q_U * dk, 0.2)), g1, Kit.Q_U * dk, int(_st("dash_hits"))])
	s.call("flush")


# ---------- R 三昧真火：前摇 0.45 不掉血、1.2 秒封顶 1.08、放完过热；真火 +0.2 + 火路 ----------

func _r() -> void:
	if not await _prep(9.0):
		return
	var dk := _dk()
	var r0 := int(_st("r_end"))
	kit.call("press", 3)
	await s.call("wait", 0.3)
	var early := _got(1)
	await s.call("snap", "lh13_r_swell")
	await s.call("wait", 0.3)
	await _snaps("lh13_r", 4, 0.2)
	await _wait_stat("r_end", r0 + 1, 3.0)
	var g1 := _got(1)
	var over := bool(kit.call("overheated"))
	_say("lh13_r ① 三昧真火 %s：0.3 秒时 %.2f（前摇中，应 0）· 木桩 %.2f（应 ≤ %.2f）· 放完过热 %s" % [_pf(early < 0.01 and g1 <= 1.08 * dk * 1.02 and g1 >= 0.8 * dk and over),
			early, g1, 1.08 * dk, str(over)])
	# 真火（火候 85 放）：+0.2、地上一条火路
	if not await _prep(9.0):
		return
	kit.call("lh_set_heat", 85.0)
	var rh0 := int(_st("r_cast_hot"))
	kit.call("press", 3)
	await _wait_stat("r_end", int(_st("r_end")) + 1, 3.0)
	var road := false
	for f: Dictionary in kit.get("_fields"):
		if str(f.get("mode")) == "road":
			road = true
	await s.call("snap", "lh13_r_road")
	var g2 := _got(1)
	_say("lh13_r ② 真火柱 %s：火候 85 = 真火 %s · 木桩 %.2f（应 ≈ %.2f）· 火路 %s" % [_pf(int(_st("r_cast_hot")) == rh0 + 1 and g2 > g1 and g2 <= 1.28 * dk * 1.02 and road),
			str(int(_st("r_cast_hot")) == rh0 + 1), g2, 1.28 * dk, str(road)])
	s.call("flush")


# ---------- 串联：喷到 75 → 真火 E → 火候 35 ----------

func _chain() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	kit.call("lh_set_heat", 66.0)
	await _hold_spray(0.75, true)
	var h_before := _heat()
	var eh0 := int(_st("e_cast_hot"))
	kit.call("press", 0)
	await _wait_stat("e_cast_hot", eh0 + 1, 1.5)
	var h_after := _heat()
	await _wait_shots()
	await s.call("wait", 0.3)
	_say("lh13_chain 喷→真火 E %s：喷到 %.0f（≥ 70）→ 真火 E %s → 火候 %.0f（−40）· 木桩合计 %.2f" % [_pf(h_before >= 70.0 and int(_st("e_cast_hot")) == eh0 + 1 and absf(h_after - (h_before - 40.0)) <= 4.0),
			h_before, str(int(_st("e_cast_hot")) == eh0 + 1), h_after, _got(1)])
	s.call("flush")


# ---------- 觉醒：真火连珠三颗 / 火海 / 火遁连爆 ----------

func _aw() -> void:
	if not await _prep(10.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	_d(0).position = _d(1).position + _side() * 16.0
	_d(2).position = _d(1).position - _side() * 16.0
	await s.call("wait", 0.1)
	_base_hp()
	kit.call("press", 0)
	await s.call("wait", 0.3)
	await _snaps("lh13_ae", 4, 0.12)
	await s.call("wait", 0.5)
	await _wait_shots()
	await s.call("wait", 0.3)
	var ge := _got(1)
	_say("lh13_aw E 真火连珠 %s：木桩 %.2f（三颗 × 0.5 = %.2f）" % [_pf(_near(ge, Kit.AE_U * 3.0 * dk * ak, 0.2)), ge, Kit.AE_U * 3.0 * dk * ak])
	s.call("_reset")
	# 火海
	if not await _prep(6.0, true):
		return
	ak = _ak()
	kit.call("press", 1)
	await s.call("wait", 0.5)
	await _snaps("lh13_az", 3, 0.3)
	await s.call("wait", 3.6)
	var gz := _got(1)
	_say("lh13_aw Z 火海 %s：圈里的木桩 %.2f（应 ≤ %.2f，≥ 4 跳）· 跳 %d" % [_pf(gz <= Kit.AZ_U * 6.0 * dk * ak * 1.02 and gz >= Kit.AZ_U * 4.0 * dk * ak), gz, Kit.AZ_U * 6.0 * dk * ak,
			int(_st("sea_hits"))])
	# 火遁连爆：两次
	if not await _prep(16.0, true):
		return
	var c0: Vector3 = player.call("center")
	var b0 := int(_st("dash_boom"))
	kit.call("press", 2)
	await s.call("wait", 0.3)
	await s.call("snap", "lh13_aq_0")
	await s.call("wait", 0.5)
	await s.call("snap", "lh13_aq_1")
	await _wait_idle()
	var moved := (player.call("center") as Vector3).distance_to(c0)
	_say("lh13_aw Q 火遁连爆 %s：起冲炸了 %d 次（应 2）· 一共挪了 %.1f 米" % [_pf(int(_st("dash_boom")) - b0 == 2 and moved >= 20.0), int(_st("dash_boom")) - b0, moved])
	s.call("flush")


# ---------- 觉醒 R 葫芦收天 = 终结：倒吸 + 火柱 2.1、传承收掉 ----------

func _finisher() -> void:
	if not await _prep(9.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	var dist0 := Proj.aim_of(_d(1)).distance_to(player.call("center"))
	kit.call("press", 3)
	var fr: Node = player.get("fruit")
	await s.call("wait", 0.4)
	await _snaps("lh13_fin", 8, 0.2)
	var t := 2.0
	while bool(fr.get("active")) and t < 7.0:
		await s.call("wait", 0.1)
		t += 0.1
	await s.call("snap", "lh13_fin_after")
	var g1 := _got(1)
	var want := (Kit.F_U + Kit.F_SUCK_U * 3.0) * dk * ak
	var ok := not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and g1 >= Kit.F_U * dk * ak * 0.95 and int(_st("fin_suck")) >= 3
	_say("lh13_end 葫芦收天 %s：%.1f 秒后传承收掉（原因 %s）· 木桩 %.2f（应 ≈ %.2f）· 倒吸 %d 下 · 砸中 %d · 木桩起初离人 %.1f 米" % [_pf(ok), t, str(fr.get("last_end")), g1, want,
			int(_st("fin_suck")), int(_st("fin_hits")), dist0])
	s.call("flush")


# ---------- 逐帧总览（看画面用，不断言）----------

func _film() -> void:
	# [名, 第几招(-1 喷火 / -2 火珠), 觉醒, 站多远, 出手后先等, 拍几张, 间隔, 先设火候]
	var plan: Array = [["spray", -1, false, 7.0, 0.35, 8, 0.12, 0.0], ["e", 0, false, 10.0, 0.18, 8, 0.06, 0.0], ["et", 0, false, 10.0, 0.18, 8, 0.07, 80.0],
			["z", 1, false, 9.0, 0.3, 6, 0.14, 0.0], ["q", 2, false, 12.0, 0.03, 6, 0.07, 0.0], ["r", 3, false, 10.0, 0.25, 9, 0.15, 0.0],
			["ae", 0, true, 10.0, 0.2, 8, 0.1, 0.0], ["az", 1, true, 7.0, 0.3, 6, 0.2, 0.0], ["fin", 3, true, 9.0, 0.25, 12, 0.16, 0.0]]
	for p: Array in plan:
		if not await _prep(float(p[3]), bool(p[2])):
			return
		kit.call("lh_set_heat", float(p[7]))
		await s.call("wait", 0.25)
		if int(p[1]) == -1:
			Input.action_press("attack")
			player.get("air").call("press_attack")
			Input.action_press("move_forward")
			await s.call("wait", float(p[4]))
			await _snaps("lh13_film_" + str(p[0]), int(p[5]), float(p[6]))
			_release_all()
			kit.call("m1_release")
		else:
			kit.call("press", int(p[1]))
			await s.call("wait", float(p[4]))
			await _snaps("lh13_film_" + str(p[0]), int(p[5]), float(p[6]))
		await s.call("wait", 0.8)
		s.call("flush")
	_say("lh13_film 逐帧总览拍完")


# ---------- 远端：remote_fx 每个号放一遍 + 假联机木偶挂外形 / 换色 / 喷火形态 / 火候 / 摘掉 ----------

func _net() -> void:
	if not await _prep(8.0):
		return
	var look: GDScript = load("res://scripts/inherit/lihuo_hulu/look_lihuo_hulu.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f := _fwd()
	var side := _side()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	look.call("attach_half", vh, false)
	await s.call("wait", 0.6)
	var body_ok := LhGourd.of(vh) != null
	look.call("set_form", vh, true, false)
	await s.call("wait", 0.2)
	var form_ok: bool = LhGourd.of(vh) != null and bool(LhGourd.of(vh).get("_spray"))
	look.call("set_form", vh, false, false)
	var g := Vector3(c.x, gy, c.z)
	var from := c - f * 8.0 + Vector3.UP * 0.3
	var seq: Array = [
		[0.0, Kit.FX_EAT, vh.global_position + Vector3.UP, Vector3.UP, 0.0],
		[0.2, Kit.FX_HEAT, vh.global_position + Vector3.UP, Vector3.UP, 1.0],
		[0.2, Kit.FX_SPRAY, from, f, 9.0],
		[0.15, Kit.FX_SPRAY, from, f, 9.0],
		[0.15, Kit.FX_SPRAY, from, f.rotated(Vector3.UP, 0.2), 109.0],
		[0.6, Kit.FX_PELLET, from, f, 0.0],
		[0.4, Kit.FX_BALL, from, f, 0.0],
		[0.3, Kit.FX_BALL, from, f, 1.0],
		[0.3, Kit.FX_BALL, from, f, 1011.0],
		[0.6, Kit.FX_BOOM, g + side * 3.0 + Vector3.UP, Vector3.UP, 103.5],
		[0.3, Kit.FX_WALL, g + f * 2.0, side, 410.0],
		[0.3, Kit.FX_DASH, from - side * 3.0, f * 14.0, 100.0],
		[0.5, Kit.FX_PILLAR, from, f, 12.0],
		[0.2, Kit.FX_SPRAY, from, f.rotated(Vector3.UP, 0.15), 516.0],
		[0.4, Kit.FX_SPRAY, from, f.rotated(Vector3.UP, 0.3), 516.0],
		[0.6, Kit.FX_HEAT, vh.global_position + Vector3.UP, Vector3.UP, 2.0],
		[0.3, Kit.FX_AWK, c - side * 3.0, Vector3.UP, 8.0],
		[0.3, Kit.FX_SEA, g - side * 4.0, Vector3.UP, 409.0 + 1000.0],
		[0.3, Kit.FX_ROAD, g + side * 2.0, f * 8.0, 4.0],
		[0.3, Kit.FX_FIN_SUCK, g + f * 2.0 + Vector3.UP * 2.0, -f, 12.0],
		[1.2, Kit.FX_FIN_FIRE, g + f * 2.0, Vector3.UP, 6.0],
		[0.4, Kit.FX_END, vh.global_position + Vector3.UP, Vector3.UP, 0.0],
	]
	var shot := 0
	var heat_ok := false
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		if int(e[1]) == Kit.FX_HEAT and float(e[4]) == 2.0:
			await s.call("wait", 0.05)
			heat_ok = LhGourd.of(vh) != null and int(LhGourd.of(vh).call("heat_tier")) == 2
		if int(e[1]) in [Kit.FX_SPRAY, Kit.FX_BALL, Kit.FX_WALL, Kit.FX_PILLAR, Kit.FX_SEA, Kit.FX_FIN_FIRE]:
			await s.call("wait", 0.15)
			await s.call("snap", "lh13_net_%d" % shot)
			shot += 1
	look.call("set_half_aw", vh, true)
	await s.call("wait", 0.3)
	var aw_ok := LhGourd.of(vh) != null and bool(LhGourd.of(vh).get("aw"))
	look.call("detach_half", vh, 0.3)
	await s.call("wait", 7.0)
	var left := s.get_tree().get_nodes_in_group(LhFx.GROUP).size()
	var gone := vh.get_node_or_null("LhGourd") == null and vh.get_node_or_null("LhGourd_out") == null
	vh.queue_free()
	s.call("flush")
	_say("lh13_net %s：木偶外形 %s · 喷火形态 %s · 火候过热同步 %s · 换觉醒 %s · 远端画面 %d 条放完 · 7 秒后剩下的节点 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and form_ok and heat_ok and aw_ok and left == 0 and gone), str(body_ok), str(form_ok), str(heat_ok), str(aw_ok), seq.size(), left, str(gone)])
