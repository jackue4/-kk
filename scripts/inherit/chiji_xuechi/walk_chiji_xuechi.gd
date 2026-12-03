extends RefCounted
## 上古传承「赤棘血池」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=cx43_look,cx43_cost,cx43_e,cx43_z,cx43_q,cx43_r,cx43_3c,cx43_thorns,cx43_chain,cx43_aw,cx43_end,cx43_net --touch
## 断言量的是机制：血价（E 扣 4%、7% 时被拒）、刺按冒到时还在线上才中（侧移躲开）、鞭拽人、池里吸血 / 池刺封顶、血祭合拢一夹回血、
##   血怒（移速 / 冷却 / 心跳屏幕层 / fov 随心跳 / 第 17 位）、近身反刺（远程不反）、Z → 池里 M1 回血的串、觉醒三招、终结收掉、远端 17 个号。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/chiji_xuechi/kit_chiji_xuechi.gd")
const CxFx := preload("res://scripts/inherit/chiji_xuechi/cx_fx.gd")
const CxPool := preload("res://scripts/inherit/chiji_xuechi/cx_pool.gd")
const CxPulse := preload("res://scripts/inherit/chiji_xuechi/cx_pulse.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")
const ID := "chiji_xuechi"
const TAGS := ["cx43_look", "cx43_cost", "cx43_e", "cx43_z", "cx43_q", "cx43_r", "cx43_3c", "cx43_thorns", "cx43_chain", "cx43_aw", "cx43_end", "cx43_net"]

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


func _hp() -> float:
	return float(player.get("melee").get("hp"))


## tsb_show 每帧把气血抬到 ≥ 60（_on_frame，连在 process_frame 上）：要测低血时由这里每帧按住（连得比它晚，后执行）
var _hold := -1.0


func _hold_cb() -> void:
	if _hold < 0.0 or player == null or not is_instance_valid(player):
		return
	var m: Variant = player.get("melee")
	if m != null:
		(m as Object).set("hp", _hold)


func _set_hp(v: float) -> void:
	_hold = v if v < 60.0 else -1.0
	player.get("melee").set("hp", v)


func _pdist(i: int) -> float:
	var p: Vector3 = player.call("center")
	var a := Proj.aim_of(_d(i))
	return Vector2(a.x - p.x, a.z - p.z).length()


func _side() -> Vector3:
	var f: Vector3 = player.get("cam").call("flat_forward")
	return f.cross(Vector3.UP).normalized()


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	s.get_tree().process_frame.connect(_hold_cb)
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("cx43_look"):
		await _look()
	if only.has("cx43_cost"):
		await _cost()
	if only.has("cx43_e"):
		await _e()
	if only.has("cx43_z"):
		await _z()
	if only.has("cx43_q"):
		await _q()
	if only.has("cx43_r"):
		await _r()
	if only.has("cx43_3c"):
		await _rage3c()
	if only.has("cx43_thorns"):
		await _thorns()
	if only.has("cx43_chain"):
		await _chain()
	if only.has("cx43_aw"):
		await _aw()
	if only.has("cx43_end"):
		await _finisher()
	if only.has("cx43_net"):
		await _net()
	_set_hp(100.0)
	player.set("regen_k", 1.0)
	if s.get_tree().process_frame.is_connected(_hold_cb):
		s.get_tree().process_frame.disconnect(_hold_cb)
	_say("cx43 总 %s（PASS %d / FAIL %d）" % ["PASS" if all_ok else "FAIL", npass, nfail])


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
	await _cwait(0.2)


func _keep(aw: bool) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "ChijiXuechiKit"
	if not ok:
		_say("cx43 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		nfail += 1
	return ok


func _prep(dist: float, aw := false, hp := 100.0) -> bool:
	if not await _keep(aw):
		return false
	var air: Node = player.get("air")
	if not aw and float(air.get("awake_t")) > 0.0:
		air.call("end_awaken")
		var g := 0
		while g < 60 and float(air.get("awake_t")) > 0.0:
			g += 1
			await s.get_tree().process_frame
		await _cwait(0.2)
		kit = player.get("kit")
	s.call("_reset")
	s.call("_keep_fruit_t")
	if aw:
		air.set("awake_t", maxf(float(air.get("awake_t")), 8.0))
	for pd: Dictionary in kit.get("_pools"):
		var n: Node = (pd["wr"] as WeakRef).get_ref() as Node
		if n != null:
			n.call("end_now")
	(kit.get("_pools") as Array).clear()
	kit.set("_miss_t", 0.0)
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	_set_hp(hp)
	player.set("regen_k", 0.0)      # 空战 6 秒没挨打每秒回 6 点：走查里关掉，设的血量才停得住（结束时还原）
	s.call("_park", dist)
	_face_dummy()
	await _cwait(0.6)
	_base_hp()
	return true


func _face_dummy() -> void:
	var cam: Node = player.get("cam")
	var d: Vector3 = (_d(1).get("home") as Vector3) - (player.get("global_position") as Vector3)
	d.y = 0.0
	if cam == null or d.length_squared() < 0.01:
		return
	cam.call("snap", atan2(-d.x, -d.z), float(cam.get("PITCH_DEFAULT")), float(cam.get("zoom")))
	cam.set("lock", null)
	player.get("air").set("target", _d(1))
	var th: Variant = player.get("threat")
	if th is Dictionary:
		(th as Dictionary).clear()


func _until(cond: Callable, max_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		if bool(cond.call()):
			return true
		await s.get_tree().process_frame
	return false


## 按战斗时间等（战斗时钟每帧最多走 1/30 秒：机器忙、帧率低时比真实时间慢 —— 招式 / 雾 / 池都按它走，量的时候也按它等）
func _cwait(sec: float) -> void:
	var acc := 0.0
	while acc < sec:
		await s.get_tree().process_frame
		acc += Combat.cdt(s.get_process_delta_time())


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await _cwait(gap)


# ---------- 常驻外形：荆冠 + 两臂藤；低血刺变长；觉醒换色 ----------

func _look() -> void:
	if not await _prep(6.0):
		return
	await _cwait(0.5)
	await _snaps("cx43_look", 2, 0.3)
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("CxBody")
	var crown: Node = body.get("_crown") if body != null else null
	var vines := (body.get("_vines") as Array).size() if body != null else 0
	var th0 := _thorn_scale(body)
	_set_hp(30.0)
	await _cwait(1.0)
	await _snaps("cx43_look_rage", 2, 0.3)
	var th1 := _thorn_scale(body)
	_say("cx43_look 平时 %s：外形 %s · 荆冠 %s · 藤 %d 条（应 2）· 刺长 满血 %.2f → 30%% 气血 %.2f（应 ≥ 1.4 倍）" % [_pf(body != null and crown != null and vines == 2 and th1 >= th0 * 1.4),
			str(body != null), str(crown != null), vines, th0, th1])
	_set_hp(100.0)
	await _keep(true)
	await _cwait(0.5)
	s.call("_park", 6.0)
	_face_dummy()
	await _cwait(0.4)
	await _snaps("cx43_look_aw", 2, 0.3)
	body = hero.get_node_or_null("CxBody")
	_say("cx43_look 觉醒 %s：换血月 %s" % [_pf(body != null and bool(body.get("aw"))), str(body.get("aw") if body != null else false)])
	s.call("flush")


func _thorn_scale(body: Node) -> float:
	if body == null:
		return 0.0
	var arr: Array = body.get("_thorns")
	if arr.is_empty():
		return 0.0
	var th: Node3D = (arr[0] as Array)[0]
	return th.scale.y / float((arr[0] as Array)[1]) if is_instance_valid(th) else 0.0


# ---------- 血价：E 扣 4%、气血 7% 时被拒 ----------

func _cost() -> void:
	if not await _prep(9.0):
		return
	var h0 := _hp()
	kit.call("press", 0)
	await _cwait(0.15)
	var lost := h0 - _hp()
	await _cwait(0.6)
	if not await _prep(9.0, false, 7.0):
		return
	var nb0 := int(_st("no_blood"))
	var ec0 := int(_st("e_cast"))
	kit.call("press", 0)
	await _cwait(0.5)
	var denied := int(_st("no_blood")) == nb0 + 1 and int(_st("e_cast")) == ec0 and _hp() >= 6.9
	_set_hp(100.0)
	_say("cx43_cost 血价 %s：E 扣 %.1f 点（应 4）· 气血 7%% 再按 E：被拒 %s" % [_pf(absf(lost - 4.0) < 0.3 and denied), lost, str(denied)])
	s.call("flush")


# ---------- E 棘刺突：0.85、刺冒到时横移就躲开 ----------

func _e() -> void:
	if not await _prep(8.0):
		return
	var dk := _dk()
	var ec0 := int(_st("e_cast"))
	kit.call("press", 0)
	await _cwait(0.1)
	await s.call("snap", "cx43_e_crack")
	await _cwait(0.15)
	await _snaps("cx43_e", 4, 0.06)
	await _until(func() -> bool: return int(_st("e_cast")) > ec0 and (kit.get("_evs") as Array).is_empty(), 2.0)
	var g1 := _got(1)
	var ok1 := _near(g1, Kit.E_U * dk)
	_say("cx43_e 棘刺突 %s：中间木桩 %.2f（应 %.2f）" % [_pf(ok1), g1, Kit.E_U * dk])
	# 出手后横移 4 米（红裂缝预警 0.25 秒 + 刺走 0.3 秒）
	if not await _prep(8.0):
		return
	var ec1 := int(_st("e_cast"))
	var dg0 := int(_st("e_dodged"))
	kit.call("press", 0)
	await _cwait(0.1)
	_d(1).position += _side() * 4.0
	await _until(func() -> bool: return int(_st("e_cast")) > ec1 and (kit.get("_evs") as Array).is_empty(), 2.0)
	_say("cx43_e 横移躲 %s：木桩 %.2f（应 0）· 躲开 %d" % [_pf(_got(1) < 0.01 and int(_st("e_dodged")) > dg0), _got(1), int(_st("e_dodged")) - dg0])
	s.call("flush")


# ---------- Z 血鞭：0.7、拽近 ≥ 3 米；打空收鞭 ----------

func _z() -> void:
	if not await _prep(9.0):
		return
	var dk := _dk()
	var d0 := _pdist(1)
	var zc0 := int(_st("z_cast"))
	kit.call("press", 1)
	await _cwait(0.25)
	await _snaps("cx43_z", 4, 0.06)
	await _until(func() -> bool: return int(_st("z_cast")) > zc0 and (kit.get("_evs") as Array).is_empty(), 2.0)
	await _cwait(0.3)
	var g1 := _got(1)
	var pulled := d0 - _pdist(1)
	_say("cx43_z 血鞭 %s：%.2f（应 %.2f）· 拽近 %.1f 米（≥ 3）" % [_pf(_near(g1, Kit.Z_U * dk) and pulled >= 3.0), g1, Kit.Z_U * dk, pulled])
	if not await _prep(9.0):
		return
	var zc1 := int(_st("z_cast"))
	var zm0 := int(_st("z_miss"))
	kit.call("press", 1)
	await _until(func() -> bool: return int(_st("z_cast")) > zc1, 1.0)
	_d(1).position += _side() * 5.0
	await _until(func() -> bool: return int(_st("z_miss")) > zm0, 1.5)
	var locked := bool(kit.call("attack_locked"))
	var mk := float(kit.call("move_k"))
	await s.call("snap", "cx43_z_miss")
	_say("cx43_z 打空 %s：木桩 %.2f（应 0）· 收鞭中 %s（移动 ×%.2f）" % [_pf(_got(1) < 0.01 and locked and mk < 0.6), _got(1), str(locked), mk])
	s.call("flush")


# ---------- Q 血池：5 米 5 秒；池里打中吸血；池刺封顶 5 ----------

func _q() -> void:
	if not await _prep(3.0, false, 60.0):
		return
	var dk := _dk()
	kit.call("press", 2)
	await _cwait(0.5)
	await _snaps("cx43_q", 3, 0.15)
	var pools := CxPool.all(s.get_tree(), true)
	var r := float(pools[0].get("r")) if not pools.is_empty() else 0.0
	var inp := bool(kit.call("in_pool"))
	# 池里打中人吸血：放一记 E（技能打中 → 回 0.85 × 基数 × 0.3 ×（1 + 0.5 m））
	var heal0 := float(kit.get("healed"))
	(kit.get("cds") as Array)[0] = 0.0
	kit.call("press", 0)
	await _cwait(1.0)
	var healed := float(kit.get("healed")) - heal0
	var m := 1.0 - (_hp() / 100.0)
	await _snaps("cx43_q_pool", 2, 0.2)
	await _cwait(4.2)
	var spikes := int(_st("pool_spikes"))
	var gone := CxPool.all(s.get_tree(), true).is_empty()
	var ok := absf(r - Kit.Q_R) < 0.01 and inp and healed > 0.5 and spikes >= 3 and gone
	_say("cx43_q 血池 %s：半径 %.1f（应 5）· 我在池里 %s · 池里放 E 吸回 %.1f 点 · 池刺（三根木桩合计）%d 下 · 5 秒后池散 %s" % [_pf(ok), r, str(inp), healed, spikes, str(gone)])
	_set_hp(100.0)
	s.call("flush")


# ---------- R 血祭：0.6 秒合拢、1.1、回血；墙缝走出去 = 空 ----------

func _r() -> void:
	if not await _prep(8.0, false, 60.0):
		return
	var dk := _dk()
	var heal0 := float(kit.get("healed"))
	var rc0 := int(_st("r_crush"))
	kit.call("press", 3)
	await _cwait(0.3)
	await _snaps("cx43_r", 4, 0.1)
	await _until(func() -> bool: return int(_st("r_crush")) > rc0, 2.0)
	await _cwait(0.1)
	var g1 := _got(1)
	var healed := float(kit.get("healed")) - heal0
	var ok := _near(g1, Kit.R_U * dk) and healed > 1.0
	_say("cx43_r 血祭 %s：中间木桩 %.2f（应 %.2f）· 回血 %.1f 点" % [_pf(ok), g1, Kit.R_U * dk, healed])
	if not await _prep(8.0):
		return
	var rc1 := int(_st("r_crush"))
	kit.call("press", 3)
	await _cwait(0.35)
	_d(1).position += _side() * 4.0
	await _until(func() -> bool: return int(_st("r_crush")) > rc1, 2.0)
	_say("cx43_r 走出墙缝 %s：木桩 %.2f（应 0）" % [_pf(_got(1) < 0.01), _got(1)])
	_set_hp(100.0)
	s.call("flush")


# ---------- 3C 血怒：移速 / 冷却 / 心跳屏幕层 / fov 随心跳 / 狂化第 17 位 ----------

func _rage3c() -> void:
	if not await _prep(8.0):
		return
	var res: Array = []
	for hp: float in [100.0, 50.0, 20.0]:
		_set_hp(hp)
		await _cwait(0.9)
		var mk := float(kit.call("move_k"))
		var pl := CxPulse.level()
		var bits := int(kit.call("net_bits"))
		var fov_max := 0.0
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 1200:
			fov_max = maxf(fov_max, float((player.get("cam").get("req") as Dictionary).get("fov", 0.0)))
			await s.get_tree().process_frame
		res.append([hp, mk, pl, (bits & (1 << 17)) != 0, fov_max])
		if hp == 20.0:
			await _snaps("cx43_3c_rage", 3, 0.2)
	# 冷却：20% 气血时每（战斗）秒走 1 + 0.4 × 0.8 = 1.32 秒；按战斗时间量 1.5 秒走掉多少（机器忙时真实时间不准）
	(kit.get("cds") as Array)[0] = 4.0
	await _cwait(1.5)
	var cd_k := (4.0 - float((kit.get("cds") as Array)[0])) / 1.5
	var r100: Array = res[0]
	var r50: Array = res[1]
	var r20: Array = res[2]
	var ok := _near(float(r100[1]), 1.0, 0.02) and _near(float(r50[1]), 1.175, 0.03) and _near(float(r20[1]), 1.28, 0.03) \
			and float(r20[2]) > float(r50[2]) and float(r50[2]) > 0.3 and not bool(r50[3]) and bool(r20[3]) and float(r20[4]) > 0.3 and cd_k > 1.2 and cd_k < 1.45
	_say("cx43_3c 血怒 %s：移速 100%% ×%.2f · 50%% ×%.2f · 20%% ×%.2f（应 1.0 / 1.18 / 1.28）· 心跳屏幕层 %.2f → %.2f · 狂化第 17 位 50%% %s / 20%% %s · 心跳 fov 最大 %.2f · 冷却走速 ×%.2f（应 1.32）" % [
			_pf(ok), float(r100[1]), float(r50[1]), float(r20[1]), float(r50[2]), float(r20[2]), str(r50[3]), str(r20[3]), float(r20[4]), cd_k])
	_set_hp(100.0)
	s.call("flush")


# ---------- 反刺：近身打 → 攻击方掉 15%；远程打 → 不反 ----------

func _thorns() -> void:
	if not await _prep(3.0):
		return
	var air: Node = player.get("air")
	var d1 := _d(1)
	var th0 := int(_st("thorns_n"))
	var dir: Vector3 = ((player.call("center") as Vector3) - Proj.aim_of(d1)).normalized()
	air.call("receive_attack", d1, {"dmg": 20.0, "dir": dir, "kb": 2.0, "stun": 0.1, "heavy": false, "launch": ""})
	await _cwait(0.3)
	await s.call("snap", "cx43_thorns")
	var got := (float(_h0[1]) - float(d1.get("hp")))
	var refl := float(_st("thorn_dmg"))
	var n1 := int(_st("thorns_n")) - th0
	_base_hp()
	air.call("receive_attack", d1, {"dmg": 20.0, "dir": dir, "kb": 2.0, "stun": 0.1, "heavy": false, "launch": "", "ranged": true})
	await _cwait(0.3)
	var n2 := int(_st("thorns_n")) - th0
	var ok := n1 == 1 and _near(got, 20.0 * Kit.THORN, 0.1) and n2 == 1
	_say("cx43_thorns 反刺 %s：近身挨 20 点 → 攻击方掉 %.2f 点（应 %.1f）· 反了 %d 次 · 再挨一下远程：反刺 %d（应仍是 1）" % [_pf(ok), got, 20.0 * Kit.THORN, n1, n2])
	_set_hp(100.0)
	s.call("flush")


# ---------- Z 拉进池 → 池里 M1 三下回血 ----------

func _chain() -> void:
	if not await _prep(8.0, false, 60.0):
		return
	kit.call("press", 2)
	await _cwait(0.8)
	var zc0 := int(_st("z_cast"))
	kit.call("press", 1)
	await _until(func() -> bool: return int(_st("z_cast")) > zc0 and (kit.get("_evs") as Array).is_empty(), 2.0)
	await _cwait(0.4)
	await s.call("snap", "cx43_chain_0")
	var pulled_in := bool(kit.call("in_pool")) and _pdist(1) < 5.5
	var heal0 := float(kit.get("healed"))
	var air: Node = player.get("air")
	for k in 3:
		if player.get("st") != Player.St.AIR:
			player.call("enter_air_combat")
		air.set("target", _d(1))
		air.call("press_attack")
		await _cwait(0.35)
	await s.call("snap", "cx43_chain_1")
	await _cwait(0.3)
	var healed := float(kit.get("healed")) - heal0
	_say("cx43_chain Z 拽进池 → 池里 M1 %s：木桩被拽到 %.1f 米（池 5 米内）%s · M1 三下回血 %.1f 点（> 0）" % [_pf(pulled_in and healed > 0.3), _pdist(1), str(pulled_in), healed])
	_set_hp(100.0)
	s.call("flush")


# ---------- 觉醒：万棘林 / 双血鞭 / 血海 ----------

func _aw() -> void:
	if not await _prep(8.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	var ec0 := int(_st("e_cast"))
	kit.call("press", 0)
	await _cwait(0.3)
	await _snaps("cx43_ae", 3, 0.1)
	await _until(func() -> bool: return int(_st("e_cast")) > ec0 and (kit.get("_evs") as Array).is_empty(), 2.0)
	var ge := _got(1)
	_say("cx43_aw E 万棘林 %s：中间木桩 %.2f（应 1~2 排 × %.2f）" % [_pf(ge >= Kit.AE_U * dk * ak * 0.85 and ge <= Kit.AE_U * 2.0 * dk * ak * 1.15), ge, Kit.AE_U * dk * ak])
	s.call("flush")
	if not await _prep(8.0, true):
		return
	var zc0 := int(_st("z_cast"))
	var zh0 := int(_st("z_hit"))
	kit.call("press", 1)
	await _cwait(0.25)
	await _snaps("cx43_az", 3, 0.08)
	await _until(func() -> bool: return int(_st("z_cast")) > zc0 and (kit.get("_evs") as Array).is_empty(), 2.0)
	_say("cx43_aw Z 双血鞭 %s：两鞭打中 %d 下" % [_pf(int(_st("z_hit")) - zh0 >= 1), int(_st("z_hit")) - zh0])
	s.call("flush")
	if not await _prep(4.0, true):
		return
	kit.call("press", 2)
	await _cwait(0.6)
	await _snaps("cx43_aq", 2, 0.2)
	var pools := CxPool.all(s.get_tree(), true)
	var ok_q := pools.size() == 1 and absf(float(pools[0].get("r")) - Kit.AQ_R) < 0.01 and bool(pools[0].get("sea"))
	_say("cx43_aw Q 血海 %s：池 %d、半径 %.1f（应 8）" % [_pf(ok_q), pools.size(), float(pools[0].get("r")) if not pools.is_empty() else 0.0])
	s.call("flush")


# ---------- 终结 血月荆冠：2.1、回血、留血海、传承收掉 ----------

func _finisher() -> void:
	if not await _prep(8.0, true, 60.0):
		return
	var dk := _dk()
	var ak := _ak()
	var heal0 := float(kit.get("healed"))
	kit.call("press", 3)
	var fr: Node = player.get("fruit")
	await _cwait(0.25)
	await _snaps("cx43_fin", 8, 0.12)
	var t := 1.3
	var sea := false
	while bool(fr.get("active")) and t < 6.0:
		await _cwait(0.1)
		t += 0.1
		for p: Node in CxPool.all(s.get_tree(), true):
			if float(p.get("r")) >= Kit.F_SEA_R - 0.01:
				sea = true
	await s.call("snap", "cx43_fin_after")
	var g1 := _got(1)
	var want := Kit.F_U * dk * ak
	var healed := float(kit.get("healed")) - heal0
	var ok := not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and g1 >= want * 0.85 and int(_st("fin_land")) >= 1 and sea and healed > 1.0
	_say("cx43_end 血月荆冠 %s：%.1f 秒后传承收掉（原因 %s）· 中间木桩 %.2f（应 ≥ %.2f）· 夹中 %d 个 · 回血 %.1f · 留血海 %s" % [_pf(ok), t, str(fr.get("last_end")), g1, want,
			int(_st("fin_hits")), healed, str(sea)])
	_set_hp(100.0)
	s.call("flush")


# ---------- 远端 ----------

func _net() -> void:
	if not await _prep(8.0):
		return
	var look: GDScript = load("res://scripts/inherit/chiji_xuechi/look_chiji_xuechi.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	look.call("attach_half", vh, false)
	await _cwait(0.6)
	var body_ok := vh.get_node_or_null("CxBody") != null
	look.call("set_rage", vh, 0.8)
	look.call("set_form", vh, true, false)
	await _cwait(0.5)
	await s.call("snap", "cx43_net_puppet")
	var g := Vector3(c.x, gy, c.z)
	var a := g - f * 6.0
	var seq: Array = [
		[0.0, Kit.FX_EAT, a + Vector3.UP, Vector3.DOWN, 0.0],
		[0.3, Kit.FX_CRACK, a, f, 12.0],
		[0.25, Kit.FX_SPIKES, a, f, 12.0],
		[0.4, Kit.FX_WHIP, a + Vector3.UP * 1.2, f, 90.0],
		[0.2, Kit.FX_DRAG, c, -f, 3.0],
		[0.3, Kit.FX_POOL, g + side * 3.0, Vector3.UP, 50.0 + 3000.0],
		[0.3, Kit.FX_POOL_SPIKE, g + side * 3.0, Vector3.UP, 0.0],
		[0.2, Kit.FX_LEECH, c, -f, 4.0],
		[0.2, Kit.FX_THORNS, a + Vector3.UP, f, 3.0],
		[0.2, Kit.FX_RAGE, vh.global_position + Vector3.UP, Vector3.UP, 85.0],
		[0.2, Kit.FX_CAGE_WARN, g, Vector3.UP, 3.6],
		[0.0, Kit.FX_CAGE, g, Vector3.UP, 3.6],
		[0.8, Kit.FX_AWK, a + Vector3.UP, Vector3.DOWN, 8.0],
		[0.3, Kit.FX_FIN_MOON, c, Vector3.UP, 1.6],
		[0.0, Kit.FX_FIN_CROWN, c, (a + Vector3.UP * 2.0 - c).normalized(), (a + Vector3.UP * 2.0 - c).length() * 10.0],
		[0.3, Kit.FX_COST, a + Vector3.UP, f, 0.0],
		[1.2, Kit.FX_END, a + Vector3.UP, Vector3.UP, 0.0],
	]
	var shot := 0
	var kinds := {}
	for e: Array in seq:
		await _cwait(float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		kinds[int(e[1])] = true
		if int(e[1]) in [Kit.FX_SPIKES, Kit.FX_WHIP, Kit.FX_POOL, Kit.FX_CAGE, Kit.FX_FIN_CROWN]:
			await _cwait(0.15)
			await s.call("snap", "cx43_net_%d" % shot)
			shot += 1
	look.call("set_half_aw", vh, true)
	await _cwait(0.3)
	var aw_ok := vh.get_node_or_null("CxBody") != null and bool(vh.get_node("CxBody").get("aw"))
	look.call("detach_half", vh, 0.3)
	await _cwait(5.5)
	var left := 0
	var names: Array = []
	for grp: String in [CxFx.GROUP, CxPool.GROUP]:
		for n: Node in s.get_tree().get_nodes_in_group(grp):
			if n.has_meta("cx43_body"):
				continue      # 本机身上一直在滴的血珠（不是远端画面）
			left += 1
			var sc: Variant = n.get_script()
			names.append("%s:%s(%s)" % [grp, str(n.name), (sc as Script).resource_path.get_file() if sc is Script else n.get_class()])
	if left > 0:
		_say("cx43_net 剩下的：%s" % str(names))
	var gone := vh.get_node_or_null("CxBody") == null and vh.get_node_or_null("CxBody_out") == null
	vh.queue_free()
	s.call("flush")
	_say("cx43_net %s：木偶外形 %s · 换觉醒 %s · 远端画面 %d 种号放完 · 5.5 秒后剩下的节点 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and aw_ok and left == 0 and gone and kinds.size() == 17), str(body_ok), str(aw_ok), kinds.size(), left, str(gone)])
