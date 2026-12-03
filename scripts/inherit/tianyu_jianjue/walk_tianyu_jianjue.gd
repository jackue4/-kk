extends RefCounted
## 上古传承「天羽剑诀」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=tj0_look,tj0_m1,tj0_e,tj0_z,tj0_q,tj0_3c,tj0_r,tj0_chain,tj0_aw,tj0_end,tj0_net --touch
## 试剑台、面前三个木桩（tsb_show 摆的：中间一根，两侧各一根靠后 1.5 米、左右 3.4 米；地上的木桩 kind 0 = 贴地 → 重翎打中就钉）。
## 每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_tj0_*.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = 招式单位 × 熟练倍率 dk × 觉醒倍率 ak。
## 断言量的是机制本身：远程 M1 原地出手 / 翎数增减 / 翎尽退回拳脚；扇面远近吃几根；钉身要贴地（浮空身后空的不钉、被推开）+30%；
## 凌空的镜头 / 耗翎 / 振翼 / 准星（偏开目标的那一枪不吸附）；R 预警期不掉血、圈内 ≤ 1.0、羽桩能捡回；觉醒三招；终结收掉；远端画面不报错、节点收干净。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/tianyu_jianjue/kit_tianyu_jianjue.gd")
const TjFx := preload("res://scripts/inherit/tianyu_jianjue/tj_fx.gd")
const TjWings := preload("res://scripts/inherit/tianyu_jianjue/tj_wings.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "tianyu_jianjue"
const TAGS := ["tj0_look", "tj0_m1", "tj0_e", "tj0_z", "tj0_q", "tj0_3c", "tj0_r", "tj0_chain", "tj0_aw", "tj0_end", "tj0_net", "tj0_film"]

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


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("tj0_look"):
		await _look()
	if only.has("tj0_m1"):
		await _m1()
	if only.has("tj0_e"):
		await _e()
	if only.has("tj0_z"):
		await _z()
	if only.has("tj0_q") or only.has("tj0_3c"):
		await _q()
	if only.has("tj0_r"):
		await _r()
	if only.has("tj0_chain"):
		await _chain()
	if only.has("tj0_aw"):
		await _aw()
	if only.has("tj0_end"):
		await _finisher()
	if only.has("tj0_film"):
		await _film()
	if only.has("tj0_net"):
		await _net()
	_say("tj0 总 %s（PASS %d / FAIL %d）" % ["PASS" if all_ok else "FAIL", npass, nfail])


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
	var ok := kit != null and str(kit.name) == "TianyuJianjueKit"
	if not ok:
		_say("tj0 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		nfail += 1
	return ok


## 开拍前：传承中（aw = 觉醒中）、木桩回原位回满、冷却清、翎回满、悬停收掉、站到中间木桩前 dist 米
func _prep(dist: float, aw := false) -> bool:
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
	kit.call("_hover_end", "walk")
	kit.call("_clear_all")
	kit.call("tj_set_ammo", 12.0)
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	for i in 3:
		var d := _d(i)
		d.set("kind", 0)
	s.call("_park", dist)
	await s.call("wait", 0.45)
	_base_hp()
	return true


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await s.call("wait", gap)


## 等 kit 的计数 key 涨到 want（招式按战斗时钟走：机器忙、帧率掉的时候按墙上时间等会拍早）
func _wait_stat(key: String, want: int, limit := 4.0) -> void:
	var t0 := Time.get_ticks_msec()
	while int(_st(key)) < want and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


## 等飞着的翎都落定
func _wait_darts(limit := 4.0) -> void:
	var t0 := Time.get_ticks_msec()
	while not (kit.get("_darts") as Array).is_empty() and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


## 等招式收完（state 回 IDLE）再按：上一招的收招段里按「攻」会进 0.25 秒缓冲、过期就丢
func _wait_idle(limit := 1.5) -> void:
	var air: Node = player.get("air")
	var t0 := Time.get_ticks_msec()
	while int(air.get("state")) != 0 and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


## 镜头从眼睛那里对准 t（再偏开 off 度），按住 sec 秒（每帧 touch_look = 玩家在拖镜头：锁定不回正）
func _aim_cam(t: Node3D, off: float, sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		_aim_step(t, off)
		await s.get_tree().process_frame


func _hold_aim(t: Node3D, off: float, sec: float) -> void:
	await _aim_cam(t, off, sec)


func _aim_step(t: Node3D, off: float) -> void:
	var cam: Node = player.get("cam")
	var c3 := (player as Node3D).get_viewport().get_camera_3d()
	if c3 == null:
		return
	var v := Proj.aim_of(t) - c3.global_position
	cam.set("yaw", atan2(-v.x, -v.z) + deg_to_rad(off))
	cam.set("pitch", atan2(v.y, Vector2(v.x, v.z).length()))
	cam.call("touch_look")


func _m1_press(n: int, gap := 0.24) -> void:
	for k in n:
		player.get("air").call("press_attack")
		await s.call("wait", gap)


# ---------- 常驻外形：平时 / 觉醒 ----------

func _look() -> void:
	if not await _prep(6.0):
		return
	await s.call("wait", 0.8)
	await _snaps("tj0_look", 3, 0.25)
	var hero: Node3D = player.get("hero")
	var w := TjWings.of(hero)
	var feathers := 0
	var span := 0.0
	var back_ok := false
	if w != null:
		var side := _side()
		var lo := INF
		var hi := -INF
		for f: Variant in w.get("_feathers"):
			var mi := f as MeshInstance3D
			if mi != null and mi.visible:
				feathers += 1
				var tip := mi.global_transform * Vector3(0, 0, -1)
				var x := (tip - hero.global_position).dot(side)
				lo = minf(lo, x)
				hi = maxf(hi, x)
		span = hi - lo
		var pv := (w.get("_pivots") as Array)[0] as Node3D
		back_ok = pv != null and pv.global_position.distance_to(player.call("center")) < 1.0
	var sword_ok := w != null and w.get("_sword") != null
	_say("tj0_look 平时 %s：外形 %s · 翎 %d 根（应 12）· 翼展 %.2f 米（≥ 1.4）· 翼根离人 < 1 米 %s · 腰间短剑 %s" % [
			_pf(w != null and feathers == 12 and span >= 1.4 and back_ok and sword_ok), str(w != null), feathers, span, str(back_ok), str(sword_ok)])
	# 翎数 = 翼上根数：用掉 5 根 → 翼上剩 7 根
	kit.call("tj_set_ammo", 7.0)
	await s.call("wait", 0.5)
	await s.call("snap", "tj0_look_ammo7")
	var vis := 0
	if w != null:
		for f2: Variant in w.get("_feathers"):
			if (f2 as MeshInstance3D).visible:
				vis += 1
	_say("tj0_look 翎数上翼 %s：翎 7 → 翼上看得见 %d 根（应 7）" % [_pf(vis == 7), vis])
	kit.call("tj_set_ammo", 12.0)
	# 觉醒：朱羽
	await _keep(true)
	await s.call("wait", 0.5)
	s.call("_park", 6.0)
	await s.call("wait", 0.5)
	await _snaps("tj0_look_aw", 2, 0.25)
	w = TjWings.of(hero)
	_say("tj0_look 觉醒 %s：翼换朱羽 %s" % [_pf(w != null and bool(w.get("aw"))), str(w.get("aw") if w != null else false)])
	s.call("flush")


# ---------- M1 翎射：远程原地出手、三段 1.8、翎 12 → 8、翎尽退回拳脚 ----------

func _m1() -> void:
	if not await _prep(16.0):
		return
	var air: Node = player.get("air")
	var dk := _dk()
	await s.call("wait", 0.1)
	var over := bool(air.call("m1_override"))
	var atk: Array = air.get("ATK")
	var table_ok := atk.size() == 3 and str(atk[0]) == "tj0_m1a"
	var p0: Vector3 = player.get("global_position")
	var sh0 := int(_st("m1_shots"))
	for k in 3:
		player.get("air").call("press_attack")
		await _wait_stat("m1_shots", sh0 + k + 1, 1.5)
		await s.call("snap", "tj0_m1_%d" % k)
	var ammo_after := float(kit.get("ammo"))
	await _wait_darts()
	await s.call("wait", 0.2)
	await s.call("snap", "tj0_m1_3")
	var moved := Vector2((player.get("global_position") as Vector3).x - p0.x, (player.get("global_position") as Vector3).z - p0.z).length()
	var g1 := _got(1)
	var want := (0.45 + 0.3 * 2.0 + 0.25 * 3.0) * dk
	var ok := over and table_ok and moved < 0.6 and _near(g1, want, 0.12) and ammo_after <= 8.3 and ammo_after >= 7.7
	_say("tj0_m1 翎射 %s：换表 %s（%s）· 16 米外原地出手（挪了 %.2f 米）· 三段合计 %.2f（应 %.2f）· 翎 12 → %.1f（应 8）· 第三段钉上 %d" % [_pf(ok), str(over),
			str(atk.slice(0, 3)), moved, g1, want, ammo_after, int(_st("pins"))])
	# 翎尽：M1 退回英雄拳脚
	kit.call("tj_set_ammo", 0.0)
	kit.set("_spend_t", -10.0)      # 别马上回翎
	await s.call("wait", 0.15)
	air.call("_m1_sync")
	var back := not bool(air.call("m1_override"))
	var atk2: Array = air.get("ATK")
	_say("tj0_m1 翎尽 %s：M1 退回英雄表 %s（%s）· 触屏攻写「%s」" % [_pf(back and str(atk2[0]) != "tj0_m1a"), str(back), str(atk2.slice(0, 2)),
			str(kit.call("btn_text", "attack"))])
	kit.call("tj_set_ammo", 12.0)
	await s.call("wait", 0.2)
	# 长按：剑翎贯日（蓄力松手走 kit）
	if not await _prep(14.0):
		return
	var cs0 := int(_st("cs_shots"))
	kit.call("on_charge_release", 0.8, "fwd")
	await s.call("wait", 0.3)
	await s.call("snap", "tj0_m1_lance")
	await s.call("wait", 0.6)
	var gl := _got(1)
	var wl := (Kit.CS_U0 + Kit.CS_UK * 0.8) * dk
	_say("tj0_m1 剑翎贯日 %s：放了 %d 次 · 中间木桩 %.2f（应 %.2f）· 翎 −3（剩 %.1f）· 钉上 %s" % [_pf(int(_st("cs_shots")) == cs0 + 1 and _near(gl, wl, 0.15)),
			int(_st("cs_shots")) - cs0, gl, wl, float(kit.get("ammo")), str(float(_st("pin_t")) > 0.0)])
	s.call("flush")


# ---------- E 剑羽风暴：8 米吃 ≥ 4 根；20 米、横移 3 米的 ≤ 2 根；翎 −4；冷却 7 ----------

func _e() -> void:
	if not await _prep(8.0):
		return
	var dk := _dk()
	var ec0 := int(_st("e_cast"))
	kit.call("press", 0)
	await _wait_stat("e_cast", ec0 + 1, 2.0)
	var ammo1 := float(kit.get("ammo"))
	await _snaps("tj0_e", 4, 0.06)
	await _wait_darts()
	await s.call("wait", 0.2)
	var g1 := _got(1)
	var n_near := int(round(g1 / (Kit.E_U * dk)))
	var cd_full := float(kit.call("_cd_full", 0, false))
	var ok1 := n_near >= 4 and n_near <= Kit.E_MAX and ammo1 <= 8.4 and absf(cd_full - 7.0) < 0.01
	_say("tj0_e ① 8 米 %s：中间木桩 %.2f（%d 根，应 4~5）· 翎 %.1f（应 8）· 冷却 %.1f" % [_pf(ok1), g1, n_near, ammo1, cd_full])
	s.call("flush")
	# 20 米处、离瞄准线 3 米的木桩：扇缝大，最多吃 2 根
	if not await _prep(20.0):
		return
	var d0 := _d(0)
	d0.position = _d(1).position + _side() * 3.0
	d0.set("home", d0.position)
	await s.call("wait", 0.1)
	_base_hp()
	kit.call("press", 0)
	await s.call("wait", 1.2)
	await s.call("snap", "tj0_e_far")
	var g0 := _got(0)
	var n_far := int(round(g0 / (Kit.E_U * dk)))
	_say("tj0_e ② 20 米横移 3 米 %s：吃了 %d 根（%.2f，应 ≤ 2）· 中间的 %.2f" % [_pf(n_far <= 2), n_far, g0, _got(1)])
	s.call("_reset")
	s.call("flush")


# ---------- Z 剑翎钉：贴地的钉住 ≥ 0.9 秒、钉后 M1 一发 ×1.3；浮空身后空的不钉、被推 ≥ 8 米 ----------

func _z() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	var pins0 := int(_st("pins"))
	var zh0 := int(_st("z_hits"))
	kit.call("press", 1)
	await s.call("wait", 0.2)
	await s.call("snap", "tj0_z_aim")
	await _wait_stat("z_hits", zh0 + 1, 2.0)
	await _snaps("tj0_z", 3, 0.05)
	var left := float(kit.call("pin_left", _d(1)))
	var gz := _got(1)
	var pinned_ok := int(_st("pins")) == pins0 + 1 and float(_st("pin_t")) >= 0.9
	# 钉着：M1 一发 = 0.45 × 1.3
	await _wait_idle()
	_base_hp()
	player.get("air").call("press_attack")
	await s.call("wait", 0.42)
	await s.call("snap", "tj0_z_pinned")
	var gm := _got(1)
	var ok1 := pinned_ok and _near(gz, Kit.Z_U * dk) and _near(gm, 0.45 * Kit.PIN_BONUS * dk, 0.12)
	_say("tj0_z ① 贴地钉身 %s：Z %.2f（应 %.2f）· 钉 %d 次、%.1f 秒（出手后还剩 %.2f）· 钉着 M1 一发 %.2f（应 %.2f = ×1.3）" % [_pf(ok1), gz, Kit.Z_U * dk,
			int(_st("pins")) - pins0, float(_st("pin_t")), left, gm, 0.45 * Kit.PIN_BONUS * dk])
	s.call("flush")
	# 浮空 6 米、身后空：不钉、被推开
	if not await _prep(10.0):
		return
	var d1 := _d(1)
	d1.set("kind", 1)
	d1.set("home", (d1.get("home") as Vector3) + Vector3.UP * 6.0)
	await s.call("wait", 0.2)
	s.call("_park", 10.0)
	await s.call("wait", 0.3)
	_base_hp()
	var pins1 := int(_st("pins"))
	kit.call("press", 1)
	# 等翎打到（掉血那一帧记下位置），再看 0.9 秒后被推出去多远（去掉浮空桩自己的上下飘）
	var t0 := Time.get_ticks_msec()
	while float(d1.get("hp")) >= float(_h0[1]) - 0.01 and Time.get_ticks_msec() - t0 < 1500:
		await s.get_tree().process_frame
	var k0: Vector3 = d1.get("_koff")
	await s.call("wait", 0.3)
	await s.call("snap", "tj0_z_push")
	await s.call("wait", 0.9)
	var pushed := ((d1.get("_koff") as Vector3) - k0).length()
	var ok2 := int(_st("pins")) == pins1 and pushed >= 8.0 and _got(1) > 0.5 * dk
	_say("tj0_z ② 浮空不钉 %s：钉 %d 次（应 0）· 1.2 秒被推 %.1f 米（≥ 8）· %.2f" % [_pf(ok2), int(_st("pins")) - pins1, pushed, _got(1)])
	d1.set("kind", 0)
	d1.set("home", (d1.get("home") as Vector3) - Vector3.UP * 6.0)
	d1.set("_kv", Vector3.ZERO)
	d1.set("_koff", Vector3.ZERO)
	s.call("_reset")
	s.call("flush")


# ---------- Q 凌空（3C）：镜头 / 耗翎 / 振翼 / 准星；退出回位 ----------

func _q() -> void:
	if not await _prep(12.0):
		return
	var cam: Node = player.get("cam")
	kit.call("press", 2)
	await s.call("wait", 0.65)
	var rq: Dictionary = cam.get("req")
	var cam_ok := absf(float(rq["side"]) - 1.1) < 0.15 and absf(float(rq["fov"]) + 6.0) < 0.9 and float(rq["dist"]) < 0.75
	var hov := bool(kit.call("hovering"))
	var form := (int(kit.call("net_bits")) & (1 << 17)) != 0
	await _snaps("tj0_q", 3, 0.15)
	# 耗翎：悬停每过 1 秒（按悬停自己的战斗时钟量）≈ 1.5 根
	var a0 := float(kit.get("ammo"))
	var h0 := float(kit.get("_hover"))
	await s.call("wait", 1.0)
	var drain := (a0 - float(kit.get("ammo"))) / maxf(h0 - float(kit.get("_hover")), 0.05)
	_say("tj0_q ① 凌空 %s：悬停 %s · 形态位 %s · 镜头 side %.2f（1.1）fov %.1f（−6）dist %.2f · 1 秒耗翎 %.2f（应 1.5）· 触屏 攻「%s」飞「%s」Q「%s」" % [
			_pf(hov and form and cam_ok and _near(drain, 1.5, 0.2)), str(hov), str(form), float(rq["side"]), float(rq["fov"]), float(rq["dist"]), drain,
			str(kit.call("btn_text", "attack")), str(kit.call("btn_text", "move")), str(kit.call("touch_text", 2))])
	# 振翼：跳一下上升 3 米
	var y0 := (player.get("global_position") as Vector3).y
	var took := bool(kit.call("jump_press"))
	await s.call("wait", 0.45)
	await s.call("snap", "tj0_3c_rise")
	var rise := (player.get("global_position") as Vector3).y - y0
	_say("tj0_3c ② 振翼 %s：接管 %s · 上升 %.2f 米（应 ≈ 3）" % [_pf(took and rise >= 2.4 and rise <= 4.2), str(took), rise])
	# 准星：镜头偏开目标 12°，M1 往准星飞（不吸附目标）；镜头对着目标再射 → 中。
	# 镜头在右肩后 2 米多：「对着目标」= 从镜头眼睛看过去对准（迭代几次，机位跟着转）；拖着镜头时（touch_look）锁定不回正
	kit.call("tj_set_ammo", 12.0)
	var d1 := _d(1)
	await _aim_cam(d1, 12.0, 0.45)
	_base_hp()
	var sh0 := int(_st("m1_shots"))
	player.get("air").call("press_attack")
	await _hold_aim(d1, 12.0, 0.12)
	await s.call("snap", "tj0_3c_offaim")
	var sd: Variant = _st("m1_dir")
	var ang_off := rad_to_deg((sd as Vector3).angle_to((Proj.aim_of(d1) - (player.call("center") as Vector3)).normalized())) if sd is Vector3 else -1.0
	await _hold_aim(d1, 12.0, 0.5)
	var off_hit := _got(1)
	await _wait_idle()
	await _aim_cam(d1, 0.0, 0.45)
	_base_hp()
	player.get("air").call("press_attack")
	await _hold_aim(d1, 0.0, 0.12)
	await s.call("snap", "tj0_3c_onaim")
	await _hold_aim(d1, 0.0, 0.5)
	var on_hit := _got(1)
	_say("tj0_3c ③ 准星 %s：偏开 12° 那一枪 方向偏 %.1f°、木桩 %.2f（应 0）· 对准后 %.2f（应 > 0）· 射了 %d 枪" % [_pf(off_hit < 0.01 and ang_off >= 6.0 and on_hit > 0.2),
			ang_off, off_hit, on_hit, int(_st("m1_shots")) - sh0])
	# 退出：再按 Q → 悬停收掉、镜头回位
	kit.call("press", 2)
	await s.call("wait", 0.9)
	var tq := Time.get_ticks_msec()
	while absf(float((cam.get("req") as Dictionary)["side"])) > 0.12 and Time.get_ticks_msec() - tq < 2000:
		await s.get_tree().process_frame
	rq = cam.get("req")
	var out_ok := not bool(kit.call("hovering")) and absf(float(rq["side"])) < 0.15 and float((kit.get("cds") as Array)[2]) > 8.0
	_say("tj0_q ④ 退出 %s：悬停 %s · 镜头 side %.2f（回 0）· Q 冷却 %.1f（从落下起算 10）" % [_pf(out_ok), str(kit.call("hovering")), float(rq["side"]),
			float((kit.get("cds") as Array)[2])])
	s.call("flush")


# ---------- R 天羽穿云：预警期不掉血、圈内 ≤ 1.0、羽桩 8 根能捡回 ----------

func _r() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	# 两侧木桩挪开（别占羽桩的位置）
	_d(0).position = _d(1).position + _side() * 14.0
	_d(2).position = _d(1).position - _side() * 14.0
	await s.call("wait", 0.1)
	_base_hp()
	var picks0 := int(_st("picks"))
	var big0 := int(_st("r_big"))
	kit.call("press", 3)
	await s.call("wait", 0.3)
	await s.call("snap", "tj0_r_warn")
	await s.call("wait", 0.5)
	var early := _got(1)
	await s.call("wait", 0.12)
	await _snaps("tj0_r", 4, 0.08)
	await _wait_stat("r_big", big0 + 1, 4.0)
	await s.call("wait", 0.3)
	var g1 := _got(1)
	var stakes := int(kit.call("stakes_n"))
	var want := (Kit.R_U * float(Kit.R_MAX) + Kit.R_BIG_U) * dk
	var ok1 := early < 0.01 and g1 <= want * 1.08 and g1 >= want * 0.7 and stakes >= 6
	_say("tj0_r ① 落翎 %s：0.8 秒时 %.2f（预警中，应 0）· 圈心木桩 %.2f（应 ≤ %.2f）· 羽桩 %d 根（应 8）· 中心巨翎 %d · 钉 %s" % [_pf(ok1), early, g1, want, stakes,
			int(_st("r_big")), str(kit.call("pinned", _d(1)))])
	s.call("flush")
	# 飞过去捡：挨个站到桩上
	kit.call("tj_set_ammo", 1.0)
	kit.set("_spend_t", -30.0)
	var st_list: Array = kit.get("_stakes")
	var spots: Array = []
	for sk: Array in st_list:
		spots.append(sk[1])
	for sp: Vector3 in spots:
		player.set("global_position", sp + Vector3.UP * 0.6)
		player.set("velocity", Vector3.ZERO)
		await s.call("wait", 0.12)
	await s.call("snap", "tj0_r_pick")
	var picked := int(_st("picks")) - picks0
	var a1 := float(kit.get("ammo"))
	_say("tj0_r ② 拾羽桩 %s：捡了 %d 根（桩 %d）· 翎 1 → %.1f" % [_pf(picked >= 6 and picked == spots.size() and a1 >= 1.0 + float(picked) - 0.2), picked, spots.size(), a1])
	s.call("_reset")
	s.call("flush")


# ---------- 串联：Z 钉 → M1 三段 = 1.8 × 1.3 ----------

func _chain() -> void:
	if not await _prep(8.0):
		return
	var dk := _dk()
	await _wait_idle()
	var zh0 := int(_st("z_hits"))
	kit.call("press", 1)
	var t0 := Time.get_ticks_msec()
	while int(_st("z_hits")) == zh0 and Time.get_ticks_msec() - t0 < 1500:
		await s.get_tree().process_frame
	await _wait_idle()
	var gz := _got(1)
	_base_hp()
	await _m1_press(3, 0.24)
	await s.call("snap", "tj0_chain_0")
	await s.call("wait", 0.5)
	var gm := _got(1)
	var want := 1.8 * Kit.PIN_BONUS * dk
	_say("tj0_chain Z→M1×3 %s：Z %.2f · 钉着的 M1 三段 %.2f（应 %.2f = 1.8 × 1.3）· 钉身加成命中 %d" % [_pf(_near(gm, want, 0.12) and gz > 0.5 * dk), gz, gm, want,
			int(_st("pin_bonus_hits"))])
	s.call("flush")


# ---------- 觉醒：千翎追踪 / 贯日一线三个都钉 / 天翼不耗反回 ----------

func _aw() -> void:
	if not await _prep(10.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	var d1 := _d(1)
	var home1: Vector3 = d1.get("home")
	# 两侧的木桩挪远（只量追踪：别让翎去追离得更近的那两根）
	_d(0).position = d1.position + _side() * 16.0
	_d(2).position = d1.position - _side() * 16.0
	await s.call("wait", 0.1)
	_base_hp()
	kit.call("press", 0)
	await s.call("wait", 0.3)
	# 发出去之后木桩往旁边挪 3 米：追踪的翎照样拐过去
	d1.position += _side() * 3.0
	d1.set("home", d1.position)
	await _snaps("tj0_ae", 4, 0.08)
	await _wait_stat("ae_cast", 1, 1.0)
	await s.call("wait", 0.6)
	await _wait_darts()
	await s.call("wait", 0.2)
	var ge := _got(1)
	var ne := int(round(ge / (Kit.AE_U * dk * ak)))
	_say("tj0_aw E 千翎 %s：侧移 3 米的木桩吃了 %d 根（%.2f，应 ≥ 6）· 翎没少（%.1f）" % [_pf(ne >= 6 and float(kit.get("ammo")) >= 11.5), ne, ge, float(kit.get("ammo"))])
	d1.set("home", home1)
	d1.position = home1
	s.call("_reset")
	s.call("flush")
	# 觉醒 Z：三个木桩排成一线，贯日长翎一线都钉
	if not await _prep(6.0, true):
		return
	ak = _ak()
	var f := _fwd()
	var base: Vector3 = _d(1).get("home")
	var homes0: Array = []
	for i in 3:
		var dd := _d(i)
		homes0.append(dd.get("home"))
		dd.position = base + f * (float(i) * 3.5 - 1.0)
		dd.set("home", dd.position)
	await s.call("wait", 0.15)
	s.call("_park", 7.0)
	await s.call("wait", 0.3)
	_base_hp()
	var pins0 := int(_st("pins"))
	var azh0 := int(_st("az_hits"))
	kit.call("press", 1)
	await s.call("wait", 0.4)
	await _snaps("tj0_az", 3, 0.06)
	await _wait_stat("az_hits", azh0 + 3, 2.0)
	await s.call("wait", 0.2)
	var np := int(_st("pins")) - pins0
	var hit_n := 0
	for i in 3:
		if _got(i) > 0.5 * Kit.AZ_U * dk * ak:
			hit_n += 1
	_say("tj0_aw Z 贯日 %s：一线 3 个木桩中了 %d 个、钉了 %d 个（应 3 / 3）· 中间的 %.2f（应 %.2f）" % [_pf(hit_n == 3 and np >= 3), hit_n, np, _got(1),
			Kit.AZ_U * dk * ak])
	for i in 3:
		var dd2 := _d(i)
		dd2.set("home", homes0[i])
		dd2.position = homes0[i]
	s.call("_reset")
	s.call("flush")
	# 觉醒 Q：天翼不耗翎、反而每秒回 1 根
	if not await _prep(10.0, true):
		return
	kit.call("tj_set_ammo", 6.0)
	kit.call("press", 2)
	await s.call("wait", 0.5)
	await s.call("snap", "tj0_aq")
	var a0 := float(kit.get("ammo"))
	var h1 := float(kit.get("_hover"))
	await s.call("wait", 1.0)
	var gain := (float(kit.get("ammo")) - a0) / maxf(h1 - float(kit.get("_hover")), 0.05)
	_say("tj0_aw Q 天翼 %s：悬停 %s · 1 秒翎 %+.2f（应 ≈ +1）· 翼展放大 %.2f" % [_pf(bool(kit.call("hovering")) and gain >= 0.8), str(kit.call("hovering")), gain,
			float(TjWings.of(player.get("hero")).get("_span")) if TjWings.of(player.get("hero")) != null else 0.0])
	kit.call("_hover_end", "walk")
	s.call("flush")


# ---------- 觉醒 R 九天落翎 = 终结：巨剑砸下 2.1、传承收掉 ----------

func _finisher() -> void:
	if not await _prep(8.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	var y0 := (player.get("global_position") as Vector3).y
	kit.call("press", 3)
	var fr: Node = player.get("fruit")
	await s.call("wait", 0.55)
	var rose := (player.get("global_position") as Vector3).y - y0
	await _snaps("tj0_fin", 6, 0.2)
	rose = maxf(rose, (player.get("global_position") as Vector3).y - y0)
	var t := 1.8
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	await s.call("snap", "tj0_fin_after")
	var g1 := _got(1)
	var want := Kit.F_U * dk * ak
	var ok := not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and g1 >= want * 0.85 and rose >= 3.0
	_say("tj0_end 九天落翎 %s：飞上 %.1f 米 · %.1f 秒后传承收掉（原因 %s）· 中间木桩 %.2f（应 ≥ %.2f）· 砸中 %d 个" % [_pf(ok), rose, t, str(fr.get("last_end")), g1, want,
			int(_st("fin_hits"))])
	s.call("flush")


# ---------- 逐帧总览（看画面用，不断言）：每招从出手连拍 ----------

func _film() -> void:
	# [名, 第几招, 觉醒, 站多远, 出手后先等多久, 拍几张, 间隔]
	# z / az 从 0.12 秒起拍（0.3 秒起拍时长翎已经扎在木桩上，飞的那一段没拍到）
	var plan: Array = [["e", 0, false, 9.0, 0.26, 8, 0.035], ["z", 1, false, 12.0, 0.12, 8, 0.035], ["q", 2, false, 10.0, 0.05, 6, 0.12],
			["r", 3, false, 10.0, 0.3, 10, 0.1], ["ae", 0, true, 10.0, 0.22, 8, 0.07], ["az", 1, true, 12.0, 0.12, 8, 0.035], ["fin", 3, true, 8.0, 0.2, 12, 0.16]]
	for p: Array in plan:
		if not await _prep(float(p[3]), bool(p[2])):
			return
		await _wait_idle()
		await s.call("wait", 0.3)
		var c0 := (kit.get("log_lines") as Array).size()
		kit.call("press", int(p[1]))
		await s.call("wait", float(p[4]))
		await _snaps("tj0_film_" + str(p[0]), int(p[5]), float(p[6]))
		await s.call("wait", 0.8)
		_say("tj0_film %s：放了 %d 招 · 计数 %s" % [str(p[0]), (kit.get("log_lines") as Array).size() - c0, str(kit.get("stat")).substr(0, 220)])
		kit.call("_hover_end", "walk")
		s.call("flush")
	# M1 三连
	if not await _prep(12.0):
		return
	await _wait_idle()
	for k in 3:
		player.get("air").call("press_attack")
		await s.call("wait", 0.08)
		await s.call("snap", "tj0_film_m1_%d" % k)
		await s.call("wait", 0.16)
	s.call("flush")
	_say("tj0_film 逐帧总览拍完")


# ---------- 远端：remote_fx 每个号放一遍 + 假联机木偶挂外形 / 换色 / 悬停形态 / 翎数 / 摘掉；不报错，3.5 秒后节点收干净 ----------

func _net() -> void:
	if not await _prep(8.0):
		return
	var look: GDScript = load("res://scripts/inherit/tianyu_jianjue/look_tianyu_jianjue.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f := _fwd()
	var side := _side()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	look.call("attach_half", vh, false)
	await s.call("wait", 0.7)
	var body_ok := TjWings.of(vh) != null
	look.call("set_form", vh, true, false)
	await s.call("wait", 0.5)
	await s.call("snap", "tj0_net_form")
	var form_ok := TjWings.of(vh) != null and bool(TjWings.of(vh).get("_beat"))
	look.call("set_form", vh, false, false)
	var g := Vector3(c.x, gy, c.z)
	var dm := Proj.aim_of(_d(1))
	var from := c - f * 9.0 + Vector3.UP * 0.5
	var seq: Array = [
		[0.0, Kit.FX_EAT, vh.global_position + Vector3.UP, Vector3.UP, 0.0],
		[0.3, Kit.FX_SHOT, from, f, 1.0],
		[0.25, Kit.FX_SHOT, from, f, 2.0 + 10.0],
		[0.25, Kit.FX_SHOT, from, f, 5.0 + 20.0 + 1000.0],
		[0.3, Kit.FX_SHOT, from, f, 1.0 + 90.0],
		[0.3, Kit.FX_FAN, from, f, 8.0],
		[0.3, Kit.FX_FAN, from, f, 12.0 + 1000.0],
		[0.4, Kit.FX_SPIKE, from, f, 34.0],
		[0.35, Kit.FX_SPIKE, from, f, 536.0],
		[0.3, Kit.FX_PIN, dm, f, 100.0],
		[0.2, Kit.FX_STAKE, g + side * 2.0, Vector3.DOWN, 0.0],
		[0.4, Kit.FX_PICK, g + side * 2.0, -side, 0.0],
		[0.1, Kit.FX_STAKE, g - side * 2.0, Vector3.DOWN, 1000.0],
		[0.3, Kit.FX_PICK, g - side * 2.0, Vector3.UP, 1.0],
		[0.2, Kit.FX_RAIN_WARN, g + f * 3.0, Vector3.UP, 6.0],
		[0.45, Kit.FX_RAIN, g + f * 3.0, Vector3.UP, 16.0],
		[0.4, Kit.FX_GUST, c - side * 3.0, Vector3.UP, 2.5],
		[0.3, Kit.FX_AWK, c - side * 3.0, Vector3.UP, 8.0],
		[0.3, Kit.FX_AMMO, vh.global_position + Vector3.UP, Vector3.UP, 5.0],
		[0.3, Kit.FX_FIN_FORM, g + f * 4.0, Vector3.UP, 1.2],
		[1.2, Kit.FX_FIN_SLAM, g + f * 4.0, Vector3.UP, 7.0],
		[0.2, Kit.FX_END, vh.global_position + Vector3.UP, Vector3.UP, 0.0],
	]
	var shot := 0
	var ammo_ok := false
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		if int(e[1]) == Kit.FX_AMMO:
			await s.call("wait", 0.5)
			ammo_ok = TjWings.of(vh) != null and int(TjWings.of(vh).call("ammo")) == 5
		if int(e[1]) in [Kit.FX_SHOT, Kit.FX_FAN, Kit.FX_SPIKE, Kit.FX_RAIN, Kit.FX_FIN_SLAM]:
			await s.call("wait", 0.15)
			await s.call("snap", "tj0_net_%d" % shot)
			shot += 1
	look.call("set_half_aw", vh, true)
	await s.call("wait", 0.3)
	var aw_ok := TjWings.of(vh) != null and bool(TjWings.of(vh).get("aw"))
	look.call("detach_half", vh, 0.3)
	await s.call("wait", 6.0)
	var left := s.get_tree().get_nodes_in_group(TjFx.GROUP).size()
	var gone := vh.get_node_or_null("TjWings") == null and vh.get_node_or_null("TjWings_out") == null
	vh.queue_free()
	s.call("flush")
	_say("tj0_net %s：木偶外形 %s · 悬停形态 %s · 翎数同步 %s · 换觉醒 %s · 远端画面 %d 条放完 · 6 秒后剩下的节点 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and form_ok and ammo_ok and aw_ok and left == 0 and gone), str(body_ok), str(form_ok), str(ammo_ok), str(aw_ok), seq.size(), left, str(gone)])
