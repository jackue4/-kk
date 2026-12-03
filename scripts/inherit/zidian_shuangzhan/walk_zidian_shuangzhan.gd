extends RefCounted
## 上古传承「紫电双斩」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=zs22_look,zs22_m1,zs22_3c,zs22_e,zs22_z,zs22_q,zs22_r,zs22_chain,zs22_aw,zs22_end,zs22_net --touch
## 试剑台、面前三个木桩（tsb_show 摆的：中间一根，两侧各一根靠后 1.5 米、左右 3.4 米；地上的木桩 kind 0）。
## 每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_zs22_*.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = 招式单位 × 熟练倍率 dk × 觉醒倍率 ak（ak = air._base / hero_base）。
## 断言量的是机制本身：M1 换成六斩、按节拍的完美斩（+25%、雷印、雷闪终位移）、早按不算完美；节拍环只在连段里出；
## E 穿身 + 残雷线延时炸 + 花两印折返；Z 的 X 只打两条斜臂（横偏 1.7 米的木桩不中）、印加伤；Q 窗口变宽 + 跳电；R 按印数多刀、12 米外落空；
## 觉醒三招 + 终结收掉传承；M1 → E → Z → R 实战串印数；远端画面不报错、节点收干净。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/zidian_shuangzhan/kit_zidian_shuangzhan.gd")
const ZsFx := preload("res://scripts/inherit/zidian_shuangzhan/zs_fx.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "zidian_shuangzhan"
const TAGS := ["zs22_look", "zs22_m1", "zs22_3c", "zs22_e", "zs22_z", "zs22_q", "zs22_r", "zs22_chain", "zs22_aw", "zs22_end", "zs22_net"]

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


func _base_hp() -> void:
	_h0.clear()
	for i in 3:
		_h0.append(float(_d(i).get("hp")))


func _got(i: int) -> float:
	return (float(_h0[i]) - float(_d(i).get("hp"))) / _hb()


func _st(k: String) -> Variant:
	return (kit.get("stat") as Dictionary).get(k, 0)


func _sti(k: String) -> int:
	return int(_st(k))


func _marks() -> int:
	return int(kit.get("_marks"))


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("zs22_look"):
		await _look()
	if only.has("zs22_m1"):
		await _m1()
	if only.has("zs22_3c"):
		await _3c()
	if only.has("zs22_e"):
		await _e()
	if only.has("zs22_z"):
		await _z()
	if only.has("zs22_q"):
		await _q()
	if only.has("zs22_r"):
		await _r()
	if only.has("zs22_chain"):
		await _chain()
	if only.has("zs22_aw"):
		await _aw()
	if only.has("zs22_end"):
		await _finisher()
	if only.has("zs22_net"):
		await _net()
	s.call("flush")
	_say("zs22 总 %s（PASS %d / FAIL %d）" % ["PASS" if all_ok else "FAIL", npass, nfail])


## 测试存档里把这枚摆成 Lv lv、觉醒 aw，设成本命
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
	var ok := kit != null and str(kit.name) == "ZidianShuangzhanKit"
	if not ok:
		_say("zs22 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		nfail += 1
	return ok


## 开拍前：传承中（aw = 觉醒中）、木桩回原位回满、冷却 / 雷印清掉、站到中间木桩前 dist 米
func _prep(dist: float, aw := false, marks := 0) -> bool:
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
	if int(air.state) == int(air.A.ATTACK):
		air.call("_to_idle")
	s.call("_reset")
	s.call("_keep_fruit_t")
	air.set("combo", 0)
	air.set("_string_n", 0)
	if aw:
		air.set("awake_t", maxf(float(air.get("awake_t")), 9.0))
	kit.call("_reset_state")
	kit.call("_mark_set", marks)
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	# 镜头先摆回木桩阵的正面（_park 按「现在的镜头朝向」往后退：上一条把镜头转歪了，人就站到侧面去了）
	var far: Vector3 = (_d(0).get("home") + _d(2).get("home")) * 0.5 - _d(1).get("home")
	far.y = 0.0
	var cam: Node = player.get("cam")
	if far.length_squared() > 0.01:
		far = far.normalized()
		cam.call("snap", atan2(-far.x, -far.z), float(cam.PITCH_DEFAULT), float(cam.get("zoom")))
	s.call("_park", dist)
	await s.call("wait", 0.45)
	_base_hp()
	return true


## 等到 fn() 为真（真实时间最多 limit 秒）：机器忙、帧掉得厉害时按游戏里的进度等，不按死时间（死时间等会在掉帧时拍早、量早）
func _until(fn: Callable, limit := 5.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		if bool(fn.call()):
			return true
		await s.get_tree().process_frame
	return false


func _rn_reset() -> void:
	(kit.get("stat") as Dictionary)["r_n"] = -1


## 按下第 i 招后，等到出手那一刻（kit 的 stat[key] 变了）再按节拍拍 n 张
func _snap_after(key: String, v0: int, tag: String, n: int, gap: float, limit := 1.5) -> void:
	var t := 0.0
	while t < limit and _sti(key) == v0:
		await s.get_tree().process_frame
		t += s.get_process_delta_time()
	await _snaps(tag, n, gap)


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await s.call("wait", gap)


func _side() -> Vector3:
	var f: Vector3 = player.get("cam").call("flat_forward")
	return f.cross(Vector3.UP).normalized()


func _idle() -> bool:
	var air: Node = player.get("air")
	return int(air.state) == int(air.A.IDLE)


func _attacking() -> bool:
	var air: Node = player.get("air")
	return int(air.state) == int(air.A.ATTACK)


## 打一套 M1：mode "beat" = 每刀在节拍点按（off 秒偏移）；"early" = 判定后马上按（离节拍点早 0.1 秒以上）。返回按了几下
## 按节拍按（2026-12-03 改成按真实时间）：beat 模式 = 在离节拍点真实偏差最接近 off 的那一帧按（kit.beat_left_real 按锚点外推）；
## 原来是「招式时间刚过 beat + off 的那一帧按」—— 低帧率时一帧 40~50 毫秒，实际按下去比想要的晚将近一帧，早按会落进完美窗口。
func _m1_combo(mode: String, off := 0.0, snap_tag := "", max_t := 8.0) -> int:
	var air: Node = player.get("air")
	air.call("press_attack")
	var pressed := {}
	var n := 1
	var t0 := Time.get_ticks_msec()
	var shot := 0
	var fdt := 1.0 / 60.0
	var last_us := Time.get_ticks_usec()
	while Time.get_ticks_msec() - t0 < int(max_t * 1000.0):
		await s.get_tree().process_frame
		var now_us := Time.get_ticks_usec()
		fdt = lerpf(fdt, clampf(float(now_us - last_us) * 1e-6, 0.004, 0.1), 0.5)
		last_us = now_us
		if _attacking() and bool(kit.call("_is_m1", str(air.get("move_id")))):
			var id := str(air.get("move_id"))
			if snap_tag != "" and shot < 6 and not pressed.has(id + "_s") and float(air.get("_t")) >= 0.1:
				pressed[id + "_s"] = true
				await s.call("snap", "%s_%d" % [snap_tag, shot])
				shot += 1
			if pressed.has(id) or id.ends_with("6"):
				continue
			var mv: Dictionary = air.call("_mv", id)
			var hit := float(mv["hit"])
			var go := false
			if mode == "beat":
				var left := float(kit.call("beat_left_real"))
				go = float(air.get("_t")) >= hit - 0.02 and -left >= off - fdt * 0.5      # 再等一帧就离 off 更远了：就这一帧
			else:
				go = float(air.get("_t")) >= hit - 0.02
			if go:
				pressed[id] = true
				air.call("press_attack")
				n += 1
		elif _idle() and n >= 6:
			break
	return n


# ---------- 常驻外形 ----------

func _look() -> void:
	if not await _prep(6.0):
		return
	await s.call("wait", 0.6)
	await _snaps("zs22_look", 3, 0.25)
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("ZsBlades")
	var hr := hero.get("hand_r") as Node3D
	var hl := hero.get("hand_l") as Node3D
	var br := hr.get_node_or_null("ZsBlade_hand_r") if hr != null else null
	var bl := hl.get_node_or_null("ZsBlade_hand_l") if hl != null else null
	var tip_d := 0.0
	if body != null:
		tip_d = (body.call("tip_pos", 0) as Vector3).distance_to(body.call("base_pos", 0) as Vector3)
	kit.call("_mark_set", 3)
	await s.call("wait", 0.3)
	var vis := 0
	if body != null:
		for c: Node in body.get_children():
			if c is MeshInstance3D and (c as MeshInstance3D).visible:
				vis += 1
	await s.call("snap", "zs22_look_marks")
	var ok1 := body != null and br != null and bl != null and tip_d > 0.8 and int(body.get("marks")) == 3 and vis == 3
	_say("zs22_look 平时 %s：双刀在手 %s / %s · 刀长 %.2f 米 · 雷印 3 枚可见 %d" % [_pf(ok1), str(br != null), str(bl != null), tip_d, vis])
	# 觉醒：白雷色 + 雷印给满 5
	if not await _prep(6.0, true):
		return
	await s.call("wait", 0.3)
	body = hero.get_node_or_null("ZsBlades")
	await _snaps("zs22_look_aw", 2, 0.25)
	var ok2 := body != null and bool(body.get("aw")) and int(body.get("marks")) == 5
	# _prep 清过印：觉醒开场给满 5 是开场那一下的事，这里再验一遍开场
	kit.call("_awk_hit")
	await s.call("wait", 0.2)
	ok2 = body != null and bool(body.get("aw")) and int(body.get("marks")) == 5 and _marks() == 5
	_say("zs22_look 觉醒 %s：白雷配色 %s · 开场雷印 %d（应 5）" % [_pf(ok2), str(body.get("aw") if body != null else "-"), _marks()])


# ---------- M1 紫电六斩 ----------

func _m1() -> void:
	if not await _prep(2.6):
		return
	var air: Node = player.get("air")
	air.call("_m1_sync")
	var atk: Array = air.get("ATK")
	var ok0 := bool(air.call("m1_override")) and atk == Kit.M1
	var dk := _dk()
	var ak := _ak()
	var p0: int = _sti("perfect")
	await _m1_combo("early", 0.0, "zs22_m1_early")
	await s.call("wait", 0.5)
	var g_early := _got(1)
	var want := 2.9 * dk * ak
	var ok1 := ok0 and absf(g_early - want) <= want * 0.12 and _marks() == 0 and _sti("perfect") == p0
	_say("zs22_m1 早按 %s：M1 换成六斩 %s · 中间木桩 %.2f（应 ≈ %.2f）· 雷印 %d · 完美 %d" % [_pf(ok1), str(ok0), g_early, want, _marks(), _sti("perfect") - p0])
	# 按节拍：五次完美、雷印 5、第六刀雷闪终
	if not await _prep(2.6):
		return
	var f0: int = _sti("thunder_flash")
	var pp0: int = _sti("perfect")
	await _m1_combo("beat", 0.005, "zs22_m1_beat")
	await s.call("wait", 0.5)
	var g_beat := _got(1)
	var want2 := (0.35 + (0.35 + 0.4 + 0.4 + 0.5 + 0.9) * Kit.PERFECT_K) * dk * ak
	var fd := float(_st("flash_dist"))
	var ok2 := _sti("perfect") - pp0 >= 5 and _marks() == 5 and g_beat >= want2 * 0.88 and _sti("thunder_flash") > f0 and fd >= 4.5
	_say("zs22_m1 按节拍 %s：完美 %d · 雷印 %d · 中间木桩 %.2f（应 ≈ %.2f，比早按多 %.0f%%）· 雷闪终位移 %.1f 米" % [_pf(ok2), _sti("perfect") - pp0, _marks(),
			g_beat, want2, (g_beat / maxf(g_early, 0.01) - 1.0) * 100.0, fd])


# ---------- 3C：节拍环 / 窗口 / 镜头 ----------

func _3c() -> void:
	if not await _prep(2.6):
		return
	var beat: Node = kit.get("_beat")
	var cam: Node = player.get("cam")
	var air: Node = player.get("air")
	var f0 := int(beat.get("shown_frames")) if beat != null else -1
	var m0: int = _sti("beat_miss")
	var p0: int = _sti("perfect")
	# 每刀比节拍点早 0.1 秒以上按（真实时间：离节拍点还有 ≥ 0.1 秒的最后一帧按）：都不算完美（窗口 ±0.06）。
	# 2026-12-03：原来按「招式时间刚过 beat − 0.1 的那一帧」—— 24 帧时那一帧实际只早 0.04~0.07 秒，网页探针 / --max-fps 24 判成完美 2
	air.call("press_attack")
	var pressed := {}
	var t := 0.0
	var dist_min := 9.0
	var punched := false
	var fdt := 1.0 / 60.0
	var last_us := Time.get_ticks_usec()
	var offs: Array = []
	while t < 3.0:
		await s.get_tree().process_frame
		t += s.get_process_delta_time()
		var now_us := Time.get_ticks_usec()
		fdt = lerpf(fdt, clampf(float(now_us - last_us) * 1e-6, 0.004, 0.1), 0.5)
		last_us = now_us
		dist_min = minf(dist_min, float((cam.get("req") as Dictionary).get("dist", 1.0)))
		if _attacking() and bool(kit.call("_is_m1", str(air.get("move_id")))):
			var id := str(air.get("move_id"))
			if pressed.has(id) or id.ends_with("6"):
				continue
			var mv: Dictionary = air.call("_mv", id)
			var left := float(kit.call("beat_left_real"))
			# 门槛用连段自己收按键的时刻（hit − 0.04）：用 hit − 0.02 时 30 帧下第三刀的帧落在 0.067 / 0.100，前一帧被门槛挡、后一帧已经不够早，按不下去连段就断了
			if float(air.get("_t")) >= float(mv["hit"]) - 0.04 and left >= 0.1 and left - fdt * 1.5 < 0.1:
				pressed[id] = true
				offs.append(-left)
				if pressed.size() == 2:
					await s.call("snap", "zs22_3c_ring")
				air.call("press_attack")
		elif _idle() and pressed.size() >= 5:
			break
	await s.call("wait", 0.4)
	var shown := int(beat.get("shown_frames")) - f0 if beat != null else 0
	var off_now := beat != null and not bool(beat.get("last_on"))
	var early_ok := _sti("perfect") == p0 and _sti("beat_miss") - m0 >= 4
	var off_txt := ""
	for o: Variant in offs:
		off_txt += "%+.3f " % float(o)
	# 再打一套按节拍的：看推镜（_punch 被设成 -2）
	if not await _prep(2.6):
		return
	air.call("press_attack")
	var t2 := 0.0
	var did := false
	var ring_on := false
	while t2 < 1.2 and not did:
		await s.get_tree().process_frame
		t2 += s.get_process_delta_time()
		if _attacking() and str(air.get("move_id")) == "zs22_a1":
			var mv2: Dictionary = air.call("_mv", "zs22_a1")
			if float(air.get("_t")) >= float(mv2["hit"]) - 0.02 and float(kit.call("beat_left_real")) <= s.get_process_delta_time() / maxf(Engine.time_scale, 1e-3) * 0.5:
				ring_on = beat == null or bool(beat.get("last_on"))      # 按节拍那一刻环在画
				air.call("press_attack")
				did = true
				punched = float(cam.get("_punch")) < -0.5
				await s.call("snap", "zs22_3c_perfect")
	await s.call("wait", 1.2)
	# 环画了几帧跟帧率走（环在判定之后才出来，早按的那一刀可能一帧都不露）：只要求露过、按节拍那一刻环在画
	var ok := shown >= 1 and ring_on and off_now and early_ok and dist_min < 0.93 and punched
	_say("zs22_3c %s：节拍环画了 %d 帧、按节拍时在画 %s、连段外收掉 %s · 早 0.1 秒按：完美 %d、记早 %d（按下时离节拍点 %s秒，帧长 %.3f）· M1 中镜头距离 ×%.2f · 完美推镜 %s" % [_pf(ok), shown, str(ring_on), str(off_now),
			_sti("perfect") - p0, _sti("beat_miss") - m0, off_txt, fdt, dist_min, str(punched)])


# ---------- E 雷步 ----------

func _e() -> void:
	if not await _prep(5.0):
		return
	var dk := _dk()
	var ak := _ak()
	var p_before: Vector3 = player.get("global_position")
	var h0: int = _sti("e_hits")
	var lb0: int = _sti("line_bursts")
	var c0: int = _sti("e_cast")
	kit.call("press", 0)
	await _snap_after("e_cast", c0, "zs22_e", 5, 0.06)
	await _until(func() -> bool: return _sti("line_bursts") > lb0, 6.0)
	await s.call("wait", 0.25)
	var g1 := _got(1)
	var moved := (player.get("global_position") as Vector3).distance_to(p_before)
	var want := (Kit.E_U + Kit.LINE_U) * dk * ak
	var ok1 := _sti("e_hits") > h0 and _sti("line_bursts") > lb0 and g1 >= Kit.E_U * dk * ak * 0.9 and moved >= 7.0
	_say("zs22_e 雷步 %s：穿身 %d · 冲了 %.1f 米 · 残雷线炸 %d（命中 %d）· 中间木桩 %.2f（穿身 + 残雷 应 ≈ %.2f）" % [_pf(ok1), _sti("e_hits") - h0, moved,
			_sti("line_bursts") - lb0, _sti("line_hits"), g1, want])
	# 雷印 2：折返再穿一次、印清零
	if not await _prep(5.0, false, 2):
		return
	var b0: int = _sti("e_back_hits")
	kit.call("press", 0)
	await _snaps("zs22_e_back", 3, 0.12)
	await _until(func() -> bool: return _sti("e_back_hits") > b0 and (kit.get("_dash") as Dictionary).is_empty(), 6.0)
	await s.call("wait", 0.3)
	var g2 := _got(1)
	var ok2 := _sti("e_back_hits") > b0 and _marks() == 0 and g2 >= (Kit.E_U + Kit.E_BACK_U) * dk * ak * 0.9
	_say("zs22_e 花印折返 %s：折返穿身 %d · 雷印 %d · 中间木桩 %.2f（应 ≥ %.2f）" % [_pf(ok2), _sti("e_back_hits") - b0, _marks(), g2, (Kit.E_U + Kit.E_BACK_U) * dk * ak])


# ---------- Z 交叉斩 ----------

func _z() -> void:
	if not await _prep(6.0):
		return
	var dk := _dk()
	var ak := _ak()
	# 左边那根挪到离瞄准线横偏 1.7 米（X 的左右是空的）
	var side := _side()
	var d0 := _d(0)
	d0.position = _d(1).home - side * 1.7
	await s.call("wait", 0.1)
	_base_hp()
	var zc0: int = _sti("z_cast")
	kit.call("press", 1)
	await _snap_after("z_cast", zc0, "zs22_z", 5, 0.05)
	await _until(func() -> bool: return (kit.get("_xws") as Array).is_empty(), 5.0)
	await s.call("wait", 0.2)
	var g1 := _got(1)
	var g0 := _got(0)
	var ok1 := absf(g1 - Kit.Z_U * dk * ak) <= Kit.Z_U * dk * ak * 0.12 and g0 < 0.01 and _got(2) < 0.01
	_say("zs22_z 交叉斩 %s：中间 %.2f（应 %.2f）· 横偏 1.7 米的木桩 %.2f（应 0）· 右边 %.2f" % [_pf(ok1), g1, Kit.Z_U * dk * ak, g0, _got(2)])
	if not await _prep(6.0, false, 3):
		return
	var zc1: int = _sti("z_cast")
	kit.call("press", 1)
	await _until(func() -> bool: return _sti("z_cast") > zc1 and (kit.get("_xws") as Array).is_empty(), 6.0)
	await s.call("wait", 0.2)
	var g2 := _got(1)
	var want2 := (Kit.Z_U + Kit.Z_PER * 2.0) * dk * ak
	var ok2 := absf(g2 - want2) <= want2 * 0.1 and _marks() == 1
	_say("zs22_z 花印 %s：中间 %.2f（应 %.2f）· 剩印 %d（3 − 2）" % [_pf(ok2), g2, want2, _marks()])


# ---------- Q 紫电缠身 ----------

func _q() -> void:
	if not await _prep(2.4):
		return
	var a0: int = _sti("arc_hits")
	var p0: int = _sti("perfect")
	var q0: int = _sti("q_cast")
	kit.call("press", 2)
	await _until(func() -> bool: return _sti("q_cast") > q0 and _idle(), 4.0)
	await s.call("wait", 0.15)
	await s.call("snap", "zs22_q_aura")
	var win := float(kit.call("_win"))
	var mk := float(kit.call("move_k"))
	var bits := int(kit.call("net_bits"))
	# 比节拍点晚 0.07 秒按（真实时间，离 0.07 最近的那一帧）：平时窗口 ±0.06 不算，缠身 ±0.1 算（20 帧时一帧 0.05 秒，按下去在 0.045~0.095 之间，仍在 ±0.1 里）
	await _m1_combo("beat", 0.07, "zs22_q_m1")
	await s.call("wait", 0.4)
	var perf := _sti("perfect") - p0
	var arcs := _sti("arc_hits") - a0
	var ok := absf(win - Kit.WIN_Q) < 1e-3 and absf(mk - Kit.Q_MOVE) < 1e-3 and (bits & (1 << 17)) != 0 and perf >= 3 and arcs >= 2 and (_got(0) + _got(2)) > 0.05
	_say("zs22_q 紫电缠身 %s：窗口 ±%.2f · 移速 ×%.2f · 第 17 位 %s · 晚 0.07 秒按的完美 %d · 跳电 %d（旁边木桩 %.2f）" % [_pf(ok), win, mk,
			str((bits & (1 << 17)) != 0), perf, arcs, _got(0) + _got(2)])


# ---------- R 紫电千斩 ----------

func _r() -> void:
	var dk := _dk()
	if not await _prep(4.0):
		return
	var ak := _ak()
	var rc0: int = _sti("r_cast")
	_rn_reset()
	kit.call("press", 3)
	await _snap_after("r_cast", rc0, "zs22_r", 6, 0.07)
	await _until(func() -> bool: return int(_st("r_n")) >= 0, 6.0)
	await s.call("wait", 0.3)
	var g0 := _got(1)
	var want0 := (Kit.R_FIN_U + Kit.R_U * 3.0) * dk * ak
	var ok0 := absf(g0 - want0) <= want0 * 0.12 and int(_st("r_n")) == 3
	_say("zs22_r 0 印 %s：%d 刀 · 中间木桩 %.2f（应 %.2f）" % [_pf(ok0), int(_st("r_n")), g0, want0])
	if not await _prep(4.0, false, 5):
		return
	_rn_reset()
	kit.call("press", 3)
	await _until(func() -> bool: return int(_st("r_n")) >= 0, 7.0)
	await s.call("wait", 0.3)
	var g5 := _got(1)
	var want5 := (Kit.R_FIN_U + Kit.R_U * 8.0) * dk * ak
	var ok5 := absf(g5 - want5) <= want5 * 0.12 and int(_st("r_n")) == 8 and _marks() == 0
	_say("zs22_r 5 印 %s：%d 刀 · 中间木桩 %.2f（应 %.2f）· 剩印 %d" % [_pf(ok5), int(_st("r_n")), g5, want5, _marks()])
	if not await _prep(12.5):
		return
	var m0: int = _sti("r_miss")
	kit.call("press", 3)
	await _until(func() -> bool: return _sti("r_miss") > m0, 4.0)
	await s.call("wait", 0.2)
	var okm := _sti("r_miss") > m0 and _got(1) < 0.01
	_say("zs22_r 12.5 米外 %s：落空 %d · 中间木桩 %.2f（应 0）" % [_pf(okm), _sti("r_miss") - m0, _got(1)])


# ---------- 实战串：M1 按节拍攒满 → E 折返（−2）→ Z（−2）→ R（剩 1 印 = 4 刀）----------

func _chain() -> void:
	if not await _prep(2.6):
		return
	var dk := _dk()
	var ak := _ak()
	await _m1_combo("beat", 0.005)
	await s.call("wait", 0.3)
	var m_after := _marks()
	s.call("_park", 5.0)
	await s.call("wait", 0.3)
	kit.call("press", 0)
	await _until(func() -> bool: return _sti("e_back") > 0 and (kit.get("_dash") as Dictionary).is_empty() and (kit.get("_dash_plan") as Dictionary).get("back", true) == false, 6.0)
	await s.call("wait", 0.4)
	var m_e := _marks()
	s.call("_park", 6.0)
	await s.call("wait", 0.3)
	var zc2: int = _sti("z_cast")
	kit.call("press", 1)
	await _until(func() -> bool: return _sti("z_cast") > zc2 and (kit.get("_xws") as Array).is_empty(), 6.0)
	var m_z := _marks()
	s.call("_park", 4.0)
	await s.call("wait", 0.3)
	_rn_reset()
	kit.call("press", 3)
	await _snaps("zs22_chain_r", 3, 0.12)
	await _until(func() -> bool: return int(_st("r_n")) >= 0, 6.0)
	await s.call("wait", 0.3)
	var tot := _got(0) + _got(1) + _got(2)
	var ok := m_after == 5 and m_e == 3 and m_z == 1 and int(_st("r_n")) == 4 and tot >= 4.5 * dk * ak
	_say("zs22_chain M1 → E → Z → R %s：印 5 → %d → %d · R %d 刀 · 合计 %.2f 单位（应 ≥ %.2f）" % [_pf(ok), m_e, m_z, int(_st("r_n")), tot, 4.5 * dk * ak])


# ---------- 觉醒三招 ----------

func _aw() -> void:
	var dk := _dk()
	if not await _prep(5.0, true):
		return
	var ak := _ak()
	var h0: int = _sti("e_hits")
	var lb0: int = _sti("line_bursts")
	var aec: int = _sti("e_cast")
	kit.call("press", 0)
	await _snap_after("e_cast", aec, "zs22_ae", 6, 0.08)
	await _until(func() -> bool: return _sti("line_bursts") - lb0 >= 3, 7.0)
	await s.call("wait", 0.2)
	var g1 := _got(1)
	var ok1 := _sti("e_hits") - h0 >= 2 and _sti("line_bursts") - lb0 >= 2 and g1 >= 2.0 * Kit.AE_U * dk * ak
	_say("zs22_aw 雷霆步 %s：穿身 %d · 残雷线 %d · 中间木桩 %.2f（应 ≥ %.2f）" % [_pf(ok1), _sti("e_hits") - h0, _sti("line_bursts") - lb0, g1, 2.0 * Kit.AE_U * dk * ak])
	if not await _prep(6.0, true):
		return
	var f0: int = _sti("field")
	var fh0: int = _sti("field_hits")
	var azc: int = _sti("z_cast")
	kit.call("press", 1)
	await _snap_after("z_cast", azc, "zs22_az", 6, 0.15)
	await _until(func() -> bool: return _sti("field") > f0 and (kit.get("_fields") as Array).is_empty(), 7.0)
	var ok2 := _sti("field") > f0 and _sti("field_hits") - fh0 >= 1
	_say("zs22_aw 十字雷狱 %s：雷场 %d · 雷场命中 %d · 中间木桩 %.2f" % [_pf(ok2), _sti("field") - f0, _sti("field_hits") - fh0, _got(1)])
	if not await _prep(2.4, true):
		return
	var pa0: int = _sti("perfect_auto")
	var aq0: int = _sti("q_cast")
	kit.call("press", 2)
	await _until(func() -> bool: return _sti("q_cast") > aq0 and _idle(), 4.0)
	await s.call("wait", 0.1)
	await _m1_combo("early", 0.0, "zs22_aq")
	await s.call("wait", 0.4)
	var ok3 := _sti("perfect_auto") - pa0 >= 4 and _marks() >= 4
	_say("zs22_aw 极 %s：早按也算完美 %d · 雷印 %d" % [_pf(ok3), _sti("perfect_auto") - pa0, _marks()])


# ---------- 终结 ----------

func _finisher() -> void:
	var dk := _dk()
	if not await _prep(6.0, true, 5):
		return
	var ak := _ak()
	var fr: Node = player.get("fruit")
	kit.call("press", 3)
	var t := 0.0
	var shot := 0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
		if shot < 12 and int(t * 10.0) % 2 == 0:
			await s.call("snap", "zs22_fin_%d" % shot)
			shot += 1
	await s.call("snap", "zs22_fin_after")
	var g1 := _got(1)
	var want := Kit.F_U * dk * ak
	var ok := not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and g1 >= want * 1.5 and int(_st("fin_land")) >= 1 and int(_st("fin_bolt_hits")) >= 6 \
			and not bool(kit.get("_hidden"))
	_say("zs22_end 万雷归一 %s：%.1f 秒后传承收掉（原因 %s）· 白雷命中 %d · 印 %d · 中间木桩 %.2f（交叉 %.2f + 雷 + 印）· 现身 %s" % [_pf(ok), t,
			str(fr.get("last_end")), int(_st("fin_bolt_hits")), int(_st("fin_marks")), g1, want, str(not bool(kit.get("_hidden")))])


# ---------- 远端：remote_fx 每个号放一遍 + 假联机木偶挂外形 / 换色 / 缠身 / 雷印 / 摘掉；不报错，3.5 秒后节点收干净 ----------

func _net() -> void:
	if not await _prep(8.0):
		return
	var look: GDScript = load("res://scripts/inherit/zidian_shuangzhan/look_zidian_shuangzhan.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	look.call("attach_half", vh, false)
	await s.call("wait", 0.6)
	var body_ok := vh.get_node_or_null("ZsBlades") != null
	look.call("set_form", vh, true, false)
	var g := Vector3(c.x, gy, c.z)
	var dm := Proj.aim_of(_d(1))
	var seq: Array = [
		[0.0, Kit.FX_EAT, c - side * 3.0 - f * 2.0, Vector3.UP, 0.0],
		[0.3, Kit.FX_SLASH, c - f * 3.0, f, 2.0],
		[0.2, Kit.FX_SLASH, c - f * 3.0, f, 115.0],
		[0.2, Kit.FX_PERFECT, dm, Vector3.UP, 3.0],
		[0.2, Kit.FX_MARKS, vh.global_position + Vector3.UP * 0.95, Vector3.UP, 4.0],
		[0.2, Kit.FX_STEP, c - f * 8.0, f * 9.0, 0.0],
		[0.0, Kit.FX_RLINE, c - f * 8.0, f * 9.0, 0.0],
		[0.5, Kit.FX_STEP_BURST, c - f * 8.0, f * 9.0, 0.0],
		[0.3, Kit.FX_CROSS, c - f * 8.0, f, 14.0],
		[0.4, Kit.FX_AURA, c - side * 3.0, Vector3.UP, 2.5],
		[0.2, Kit.FX_ARC, c - side * 2.0, side * 3.0, 0.0],
		[0.2, Kit.FX_FLURRY_WARN, g, Vector3.UP, 1.9],
		[0.3, Kit.FX_FLURRY_CUT, c - f * 2.0, side * 3.0, 0.0],
		[0.1, Kit.FX_FLURRY, dm, f, 5.0],
		[0.3, Kit.FX_AWK, g - side * 3.0, Vector3.UP, 8.0],
		[0.3, Kit.FX_FIELD, g + f * 2.0, f, 8.0],
		[0.5, Kit.FX_FIELD_TICK, g + f * 2.0, f, 8.0],
		[0.2, Kit.FX_FIN_STORM, g + f * 3.0, Vector3.UP, 1.2],
		[0.2, Kit.FX_FIN_BOLT, dm, Vector3.UP * 8.0, 1000.0],
		[0.8, Kit.FX_FIN_CROSS, g + f * 3.0 + Vector3.UP * 1.3, f, 5.0],
		[0.2, Kit.FX_FLASH, c - f * 4.0, f * 6.0, 0.0],
		[0.1, Kit.FX_END, c - side * 3.0 - f * 2.0, Vector3.UP, 0.0],
	]
	var shot := 0
	var marks_seen := false
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		if int(e[1]) == Kit.FX_MARKS:
			await s.call("wait", 0.05)
			var bd := vh.get_node_or_null("ZsBlades")
			marks_seen = bd != null and int(bd.get("marks")) == 4
		if int(e[1]) in [Kit.FX_SLASH, Kit.FX_STEP, Kit.FX_CROSS, Kit.FX_FLURRY, Kit.FX_FIN_CROSS, Kit.FX_FIELD]:
			await s.call("wait", 0.1)
			await s.call("snap", "zs22_net_%d" % shot)
			shot += 1
	var aura_ok := vh.get_node_or_null("ZsBlades") != null and bool(vh.get_node("ZsBlades").get("_aura"))
	look.call("set_half_aw", vh, true)
	await s.call("wait", 0.3)
	var aw_ok := vh.get_node_or_null("ZsBlades") != null and bool(vh.get_node("ZsBlades").get("aw"))
	look.call("detach_half", vh, 0.3)
	await _until(func() -> bool: return s.get_tree().get_nodes_in_group(ZsFx.GROUP).is_empty(), 8.0)
	await s.call("wait", 0.3)
	var left := s.get_tree().get_nodes_in_group(ZsFx.GROUP).size()
	var gone := vh.get_node_or_null("ZsBlades") == null and vh.get_node_or_null("ZsBlades_out") == null
	var hr := vh.get("hand_r") as Node3D
	var blade_gone := hr == null or hr.get_node_or_null("ZsBlade_hand_r") == null
	vh.queue_free()
	_say("zs22_net %s：木偶外形 %s · 缠身 %s · 远端雷印 %s · 换觉醒 %s · 远端画面 %d 条放完 · 3.5 秒后剩下的节点 %d（应 0）· 外形 / 刀摘干净 %s / %s" % [
			_pf(body_ok and aura_ok and marks_seen and aw_ok and left == 0 and gone and blade_gone), str(body_ok), str(aura_ok), str(marks_seen), str(aw_ok),
			seq.size(), left, str(gone), str(blade_gone)])
