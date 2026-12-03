extends RefCounted
## 金刚佛掌的走查（2026-11-30，tsb_show.gd 调；全部 opt-in）：`--tsb-show=yujian --tsb-only=fz_e,fz_z,fz_q,fz_r,fz_combo,fz_aw`。
## 试剑台、面前三个木桩（tsb_show 摆的）。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_<英雄>_<条>_<n>.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数（同 tsb_show._dealt）；期望值 = 招式单位 × 熟练倍率 dk（走查摆的是满级满觉醒）。
## 2026-11-30 晚第二版：法相换成红火金刚模型，fz_r 的「姿势差」改量脖子离地 / 离人多远（见 _r）；其余断言不变。
## 2026-12-01 第三版（改机制）：fz_e 三段 / fz_z 裂缝飞掌 / fz_r 神识压制 / fz_aw 的 E 伏魔印五段 / fz_combo R → Z → E 全部重写，法相形态那些断言删掉。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const InhCine := preload("res://scripts/inherit/inherit_cine.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const CombatS := preload("res://scripts/combat.gd")
const NetS := preload("res://scripts/net.gd")
const ID := "jingang_fozhang"
const ST_ATTACK := 2        # air_melee.A.ATTACK（枚举顺序：IDLE RUSH ATTACK CHARGE SMASH GUARD …）
const ST_GUARD := 5
const TAGS := ["fz_e", "fz_z", "fz_q", "fz_r", "fz_combo", "fz_aw", "fz_net", "fz_efly", "fz_look"]

var s: Node          # tsb_show
var player: Node
var kit: Node = null
var all_ok := true


func _say(t: String) -> void:
	s.call("say", t)


func _pf(ok: bool) -> String:
	if not ok:
		all_ok = false
	return "PASS" if ok else "FAIL"


func _d(i: int) -> Node3D:
	return (s.get("dummies") as Array)[i]


## 第 i 个木桩掉了多少单位
func _u(i: int) -> float:
	var d := _d(i)
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _dk() -> float:
	return float(player.get("fruit").call("dmg_k", false))


func _near(v: float, want: float, tol := 0.15) -> bool:
	return absf(v - want) <= maxf(want * tol, 0.05)


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	var any := false
	for t: String in TAGS:
		if only.has(t):
			any = true
	if not any:
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("fz_e"):
		await _e()
	if only.has("fz_z"):
		await _z()
	if only.has("fz_q"):
		await _q()
	if only.has("fz_r"):
		await _r()
	if only.has("fz_combo"):
		await _combo()
	if only.has("fz_aw"):
		await _aw()
	if only.has("fz_net"):
		await _net()
	if only.has("fz_efly"):
		await _efly()
	if only.has("fz_look"):
		await _look()
	_say("fz 总 %s" % ("PASS" if all_ok else "FAIL"))


## 测试存档里把金刚佛掌摆成 Lv lv、觉醒 aw，设成本命；正在用别的传承就先收掉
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


## 保证在佛掌传承中（kit 换好）
func _keep() -> void:
	await s.call("_keep_fruit")
	kit = player.get("kit")
	if kit == null or str(kit.name) != "FozhangKit":
		_say("FAIL 不是佛掌 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false


func _prep(dist: float) -> void:
	await _keep()
	s.call("_reset")
	s.call("_keep_fruit_t")
	if kit != null:
		kit.call("_marks_clear")
		_charges_reset()
	s.call("_park", dist)
	await s.call("wait", 0.4)


func _wait_move_done(limit := 4.0) -> void:
	var air: Node = player.get("air")
	var t0 := Time.get_ticks_msec()
	while int(air.get("state")) == ST_ATTACK and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


func _wait_hit(limit := 2.0) -> void:
	var air: Node = player.get("air")
	var t0 := Time.get_ticks_msec()
	while not bool(air.get("_hit_done")) and int(air.get("state")) == ST_ATTACK and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


## 等主角打得进来：air_melee.receive_attack 开头那几道（起身保护 _prot、闪避无敌 _iframe、趴着 DOWN）都过了
func _wait_hittable(air: Node, limit: float) -> void:
	var a_enum: Dictionary = (air.get_script() as Script).get_script_constant_map().get("A", {})
	var st_down := int(a_enum.get("DOWN", -99))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		if float(air.get("_prot")) <= 0.0 and float(air.get("_iframe")) <= 0.0 and int(air.get("state")) != st_down:
			return
		await s.get_tree().process_frame


## 段数窗口 / 觉醒冷却清掉（tsb_show._reset 只清 cds）；木桩的压制 / 首领记号 / 挪开的偏移一起清
func _charges_reset() -> void:
	kit.set("_ech_left", 0)
	kit.set("_ech_win", 0.0)
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	for i in 3:
		var d := _d(i)
		for m: String in ["sup_until", "boss", "fz_dodge"]:
			if d.has_meta(m):
				d.remove_meta(m)
		d.set("_koff", Vector3.ZERO)
		d.set("_kv", Vector3.ZERO)


## 离主角最近的木桩（Z 不带佛印时挑它）
func _nearest_dummy() -> int:
	var c: Vector3 = player.call("center")
	var bi := 0
	var bd := INF
	for i in 3:
		var dd := Proj.aim_of(_d(i)).distance_to(c) - Proj.body_r(_d(i))
		if dd < bd:
			bd = dd
			bi = i
	return bi


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await s.call("wait", gap)


func _st(k: String) -> Variant:
	return (kit.get("stat") as Dictionary).get(k)


# ---------- fz_e（第三版）：三段 —— 窗口、最短间隔、段数用完才冷却、第三掌推飞、伤害 0.55 / 0.85 ----------

func _e() -> void:
	await _prep(8.0)
	var dk := _dk()
	var air: Node = player.get("air")
	var cds: Array = kit.get("cds")
	var ch0: Vector2i = kit.call("skill_charges", 0)
	# 第一掌：点按。同一帧再按一下：两掌之间最短 0.35 秒（记在冷却上），按不出来、段数不少
	kit.call("press", 0)
	var cd_gap := float(cds[0])
	kit.call("press", 0)
	var gap_block: bool = (kit.call("skill_charges", 0) as Vector2i) == Vector2i(2, 3)
	await s.get_tree().process_frame
	kit.call("release", 0)
	await _wait_hit()
	var k_tap := float(_st("palm_k"))
	var i1 := int(_st("palm_idx"))
	var last1 := bool(_st("palm_last"))
	var l1 := str(_st("palm_launch"))
	await _snaps("fz_e_tap", 3, 0.08)
	await s.call("wait", 0.5)
	var u1 := _u(1)
	var koff1 := (_d(1).get("_koff") as Vector3).length()
	var mk1 := bool(kit.call("marked", _d(1)))
	var ch1: Vector2i = kit.call("skill_charges", 0)
	await _wait_move_done()
	# 第二掌：点按（只硬直）
	kit.call("press", 0)
	await s.get_tree().process_frame
	kit.call("release", 0)
	await _wait_hit()
	var i2 := int(_st("palm_idx"))
	var last2 := bool(_st("palm_last"))
	var l2 := str(_st("palm_launch"))
	await s.call("wait", 0.5)
	var u2 := _u(1) - u1
	var koff2 := (_d(1).get("_koff") as Vector3).length()
	await _wait_move_done()
	# 第三掌：蓄满（不松手，0.8 秒自己推）→ 推飞 + 破防；段数用完进整段冷却
	var hp0 := float(player.get("melee").get("hp"))
	kit.call("press", 0)
	await s.call("wait", 0.4)
	await s.call("snap", "fz_e_chg")
	air.call("receive_attack", _d(0), {"dmg": 10.0, "dir": Vector3.BACK, "heavy": false, "kb": 6.0})
	var armor_ok := int(air.get("state")) == ST_ATTACK and str(air.get("move_id")) == "fz_e"
	await _wait_hit()
	var cd_full := float(cds[0])
	var k_full := float(_st("palm_k"))
	var i3 := int(_st("palm_idx"))
	var last3 := bool(_st("palm_last"))
	await _snaps("fz_e_full", 5, 0.07)
	await s.call("wait", 0.3)
	var u3 := _u(1) - u1 - u2
	var flew := str(_st("palm_launch")) == "fwd" and l1 == "" and l2 == ""      # 地面木桩挨打不动：看招式参数（前两掌不带击飞、第三掌 fwd）
	var ch3: Vector2i = kit.call("skill_charges", 0)
	await _wait_move_done()
	s.call("flush")
	var ok1 := ch0 == Vector2i(3, 3) and k_tap < 0.05 and i1 == 1 and not last1 and gap_block and cd_gap > 0.3 and cd_gap <= 0.36 and ch1 == Vector2i(2, 3) \
			and _near(u1, 0.55 * dk) and mk1 and koff1 < 1.5 and i2 == 2 and not last2 and _near(u2, 0.55 * dk) and koff2 < 2.5 \
			and i3 == 3 and last3 and k_full > 0.95 and _near(u3, 0.85 * dk) and flew and cd_full > 9.0 and ch3 == Vector2i(0, 3) and armor_ok
	_say("fz_e ① 三段 %s：段数 %s → %s → %s · 第 %d 掌 档 %.2f 打掉 %.2f（应 %.2f）推开 %.1f 米 佛印 %s · 马上再按被挡 %s（间隔冷却 %.2f）· 第 %d 掌 %.2f（应 %.2f）推开 %.1f · 第 %d 掌 蓄满 档 %.2f 打掉 %.2f（应 %.2f）推飞 %s · 最后一段 %s/%s/%s · 用完冷却 %.1f（应 10）· 蓄力霸体 %s（hp %.0f→%.0f）· dk %.2f" % [
			_pf(ok1), str(ch0), str(ch1), str(ch3), i1, k_tap, u1, 0.55 * dk, koff1, str(mk1), str(gap_block), cd_gap, i2, u2, 0.55 * dk, koff2,
			i3, k_full, u3, 0.85 * dk, str(flew), str(last1), str(last2), str(last3), cd_full, str(armor_ok), hp0, float(player.get("melee").get("hp")), dk])
	# ② 窗口到点：推一掌后不再按，6 秒后剩下的两段作废、整段冷却
	await _prep(8.0)
	var ex0 := int(_st("ech_expire"))
	kit.call("press", 0)
	await s.get_tree().process_frame
	kit.call("release", 0)
	await _wait_hit()
	await _wait_move_done()
	var win0 := float(kit.call("charge_window"))
	await s.call("wait", 3.0)
	s.call("_keep_fruit_t")
	var mid_ch: Vector2i = kit.call("skill_charges", 0)
	var win_mid := float(kit.call("charge_window"))
	var cd_mid := float(cds[0])
	await s.call("wait", 3.0)
	s.call("_keep_fruit_t")
	await s.call("wait", 0.3)
	var expired := int(_st("ech_expire")) > ex0
	var cd_exp := float(cds[0])
	var end_ch: Vector2i = kit.call("skill_charges", 0)
	var ok2 := win0 > 4.5 and win0 <= 6.0 and mid_ch == Vector2i(2, 3) and win_mid > 0.0 and cd_mid <= 0.0 and expired and cd_exp > 9.0 and end_ch == Vector2i(0, 3)
	_say("fz_e ② 窗口到点 %s：推完一掌窗口剩 %.1f 秒 · 3 秒后段数 %s 窗口剩 %.1f 冷却 %.2f · 6 秒到 作废 %s 冷却 %.1f（应 ~9.7）段数 %s" % [_pf(ok2),
			win0, str(mid_ch), win_mid, cd_mid, str(expired), cd_exp, str(end_ch)])


# ---------- fz_efly：只拍画面 —— 木桩摆在 30 米外（够不着），看掌飞在空地上的样子（用户嫌「飞出去一点压迫都没」） ----------

func _efly() -> void:
	await _prep(30.0)
	kit.call("press", 0)
	await s.get_tree().process_frame
	kit.call("release", 0)
	await _snaps("fz_efly_tap", 8, 0.05)
	await _wait_move_done()
	await s.call("wait", 0.8)
	s.call("_reset")
	kit.call("_marks_clear")
	s.call("_park", 30.0)
	await s.call("wait", 0.4)
	kit.call("press", 0)
	await s.call("wait", 0.82)
	await _snaps("fz_efly_full", 10, 0.05)
	await _wait_move_done()
	s.call("flush")
	# 帧耗时（不拍照的一遍）：站着不动 1 秒 vs 蓄满一掌推出去那 1 秒（掌影 / 地痕 / 空气墙全在），网页版看第二版画面贵不贵
	await s.call("wait", 0.8)
	s.call("_reset")
	kit.call("_marks_clear")
	s.call("_park", 30.0)
	await s.call("wait", 0.6)
	var idle := await _frame_stats(1.0)
	kit.call("press", 0)
	await s.call("wait", 0.8)
	var fly := await _frame_stats(1.0)
	await _wait_move_done()
	# 对照：关掉复审加的掌影 + 掌底地痕，同样再推一掌（看贵在哪）
	await s.call("wait", 0.8)
	s.call("_reset")
	kit.call("_marks_clear")
	s.call("_park", 30.0)
	(kit.get("cds") as Array)[0] = 0.0
	await s.call("wait", 0.6)
	Vfx.root.set_meta("fz_noghost", true)
	kit.call("press", 0)
	await s.call("wait", 0.8)
	var bare := await _frame_stats(1.0)
	await _wait_move_done()
	Vfx.root.remove_meta("fz_noghost")
	_say("fz_efly 帧耗时：站着 平均 %.1f 毫秒 / 最慢 %.1f（%d 帧）· 蓄满推掌 平均 %.1f / 最慢 %.1f（%d 帧，>50 毫秒的 %d 帧）· 不带掌影地痕 平均 %.1f / 最慢 %.1f（>50 的 %d 帧）· 手机档 %s" % [
			idle[0], idle[1], int(idle[2]), fly[0], fly[1], int(fly[2]), int(fly[3]), bare[0], bare[1], int(bare[3]), str(Vfx.lite)])
	_say("fz_efly 拍完（只看图）")


## fz_look（第三版复审，只拍图）：主角往旁边挪 5 米斜着看木桩（走查默认木桩正好被人挡住），连拍 Z 裂缝飞掌 / 觉醒 E 伏魔印落下那几帧 + 手上的虚化掌印
func _look() -> void:
	await _prep(11.0)
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	for i in 3:
		_d(i).position = _d(i).home + side * 7.0      # 木桩挪到右前方（锁定镜头会把正前方的木桩挡在人身后）
	(player.get("air") as Node).set("target", null)
	await s.call("wait", 0.4)
	await s.call("snap", "fz_look_idle")
	kit.call("press", 1)
	await s.call("wait", 0.2)
	await _snaps("fz_look_z", 8, 0.03)
	await _wait_move_done()
	await s.call("wait", 0.6)
	await s.call("_keep_fruit_awake")
	kit = player.get("kit")
	s.call("_reset")
	_charges_reset()
	s.call("_park", 11.0)
	for i in 3:
		_d(i).position = _d(i).home + side * 7.0
	(player.get("air") as Node).set("target", null)
	s.call("_keep_awake")
	await s.call("wait", 0.4)
	kit.call("press", 0)
	await s.call("wait", 0.2)
	await _snaps("fz_look_ae", 12, 0.035)
	await _wait_move_done()
	s.call("flush")
	_say("fz_look 拍完（只看图）")


## sec 秒里每帧的真实耗时：[平均毫秒, 最慢毫秒, 帧数, 超过 50 毫秒的帧数]
func _frame_stats(sec: float) -> Array:
	var t0 := Time.get_ticks_usec()
	var last := t0
	var n := 0
	var worst := 0.0
	var slow := 0
	while Time.get_ticks_usec() - t0 < int(sec * 1e6):
		await s.get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := float(now - last) / 1000.0
		last = now
		n += 1
		worst = maxf(worst, ms)
		if ms > 50.0:
			slow += 1
	return [float(Time.get_ticks_usec() - t0) / 1000.0 / maxf(float(n), 1.0), worst, n, slow]


# ---------- fz_z（第三版）：裂缝飞掌 —— 选最近 / 佛印优先、预警期离开或闪现就空、护体挡、没目标不进冷却 ----------

## 按 Z、等到巨掌拍落（招式判定 + 飞出 0.1 秒）再多等 wait
func _z_go(wait := 0.5) -> void:
	kit.call("press", 1)
	await _wait_hit()
	await s.call("wait", 0.1 + wait)


func _z() -> void:
	var air: Node = player.get("air")
	var dk := _dk()
	# ① 有佛印、22 米（超过平时的 20 米，佛印 26 米内够得着）：裂缝开在它身边、拍倒、用掉佛印、主角原地不动
	await _prep(22.0)
	var cds: Array = kit.get("cds")
	kit.call("_mark", _d(1))
	var p0: Vector3 = player.get("global_position")
	var h0 := int(_st("zc_hits"))
	kit.call("press", 1)
	var mv_id := str(air.get("move_id"))
	var cd1 := float(cds[1])
	await s.call("wait", 0.15)
	await s.call("snap", "fz_z_crack")
	await _wait_hit()
	await s.call("wait", 0.06)
	await s.call("snap", "fz_z_fly")
	await s.call("wait", 0.08)
	await _snaps("fz_z_slap", 4, 0.08)
	await s.call("wait", 0.4)
	var moved := (player.get("global_position") as Vector3).distance_to(p0)
	var u_mark := _u(1)
	var used := not bool(kit.call("marked", _d(1)))
	var tgt1 := str(_st("zc_target"))
	var hit1 := int(_st("zc_hits")) > h0
	var down1 := bool(_d(1).call("is_launched")) or (_d(1).get("_koff") as Vector3).length() > 1.0
	s.call("flush")
	var ok1 := mv_id == "fz_z" and hit1 and tgt1 == str(_d(1).name) and used and _near(u_mark, 1.5 * dk) and moved < 0.6 and cd1 > 8.0
	_say("fz_z ① 有佛印 22 米 %s：招 %s · 拍的 %s（应 %s）中 %s 拍下去 %s · 打掉 %.2f（应 %.2f = 1.2+0.3）· 佛印用掉 %s · 主角挪了 %.2f 米 · 冷却 %.1f" % [_pf(ok1),
			mv_id, tgt1, str(_d(1).name), str(hit1), str(down1), u_mark, 1.5 * dk, str(used), moved, cd1])
	# ② 没佛印、14 米：挑最近的那个（不一定是正前方的）
	await _prep(14.0)
	var ni := _nearest_dummy()
	var un0 := _u(ni)
	await _z_go()
	var tgt2 := str(_st("zc_target"))
	var u_near := _u(ni) - un0
	var ok2 := tgt2 == str(_d(ni).name) and _near(u_near, 1.2 * dk)
	_say("fz_z ② 没佛印 14 米挑最近 %s：拍的 %s（最近的是 %s）打掉 %.2f（应 %.2f）" % [_pf(ok2), tgt2, str(_d(ni).name), u_near, 1.2 * dk])
	# ③ 没目标（都在 20 米外、没佛印）：不出招、不进冷却
	await _prep(32.0)
	var none0 := int(_st("zc_none"))
	var zc0 := int(_st("zc"))
	kit.call("press", 1)
	await s.call("wait", 0.5)
	var ok3 := int(_st("zc_none")) > none0 and int(_st("zc")) == zc0 and float(cds[1]) <= 0.0 and int(air.get("state")) != ST_ATTACK
	_say("fz_z ③ 没目标 %s：没出招 %s · 冷却 %.2f（应 0）· 出招中 %s" % [_pf(ok3), str(int(_st("zc")) == zc0), float(cds[1]), str(int(air.get("state")) == ST_ATTACK)])
	# ④ 预警期闪现（木桩挂 fz_dodge）→ 拍空；⑤ 预警期挪开 6 米 → 拍空
	var res4: Array = []
	for j in 2:
		await _prep(10.0)
		var ti := _nearest_dummy()
		var w0 := int(_st("zc_whiff"))
		var u0 := _u(ti)
		kit.call("press", 1)
		await s.call("wait", 0.12)
		var zc_t := str(_st("zc_target"))
		var td := _d(ti)
		for i in 3:
			if str(_d(i).name) == zc_t:
				td = _d(i)
				ti = i
		if j == 0:
			td.set_meta("fz_dodge", true)
		else:
			var away := ((td.global_position - (player.call("center") as Vector3)) * Vector3(1, 0, 1)).normalized()
			td.position += away * 6.5      # 地面木桩（kind 0）不吃 _koff：直接挪
		await _wait_hit()
		await s.call("wait", 0.35)
		if j == 1:
			await s.call("snap", "fz_z_miss")
		td.remove_meta("fz_dodge")
		res4.append([int(_st("zc_whiff")) > w0, _u(ti) - u0])
	s.call("flush")
	_say("fz_z ④ 预警期闪现 %s：拍空 %s 木桩 %.2f · ⑤ 预警期挪开 6.5 米 %s：拍空 %s 木桩 %.2f" % [_pf(bool(res4[0][0]) and float(res4[0][1]) < 0.01),
			str(res4[0][0]), float(res4[0][1]), _pf(bool(res4[1][0]) and float(res4[1][1]) < 0.01), str(res4[1][0]), float(res4[1][1])])
	# ⑥ 护体挡得住：这招不再是投技（没有 grab / brk），举着护体挨同样参数的一下 = 挡下（结果 1）
	s.call("_reset")
	await s.call("wait", 0.2)
	await _wait_hittable(air, 5.0)
	air.call("press_guard")
	await s.call("wait", 0.6)
	var st1 := str(air.call("state_name"))
	# 12-02 修：方向要从主角正面打过来（-朝向 = 把人往后推）。原来写死世界的 BACK —— 护体只挡正面，主角朝向一变（跑完化龙那几条以后）就成了从背后打、照吃（结果 0）
	var fwd6: Vector3 = air.call("_fwd")
	var res6 := int(air.call("receive_attack", _d(1), {"dmg": 6.0, "dir": -fwd6, "kb": 24.0, "stun": 1.0, "pstun": 0.9, "heavy": true, "launch": "down"}))
	air.call("release_guard")
	_say("fz_z ⑥ 护体挡得住 %s：举护体（%s）正面挨一下裂缝掌 → 结果 %d（1 = 挡下）" % [_pf(res6 == 1), st1, res6])
	await s.call("wait", 1.2)
	# ⑦ 联机来的投技（觉醒 Z 伏魔金刚还在用：包里没有 grab，只有 pstun 的记号 x.xx7）：金刚身不减击退；普通重手照减
	await _wait_hittable(air, 5.0)
	var tag_ps := float(kit.call("grab_pstun", 1.0))
	air.call("receive_attack", _d(1), {"dmg": 2.0, "dir": Vector3.DOWN, "heavy": true, "kb": 30.0, "launch": "down", "brk": true, "pstun": tag_ps})
	var kb_g := float((kit.get("last_hurt") as Dictionary).get("kb", -1.0))
	await s.call("wait", 1.5)
	s.call("_reset")
	await s.call("wait", 0.3)
	await _wait_hittable(air, 5.0)
	kit.set("last_hurt", {})
	air.call("receive_attack", _d(1), {"dmg": 2.0, "dir": Vector3.FORWARD, "heavy": true, "kb": 30.0, "launch": "fwd", "brk": true, "pstun": 1.0})
	var kb_n := float((kit.get("last_hurt") as Dictionary).get("kb", -1.0))
	_say("fz_z ⑦ 联机投技记号 %s：pstun %.3f → 击退 %.1f（应 30，不减）· 普通重手 → %.1f（应 21）" % [_pf(_near(kb_g, 30.0, 0.01) and _near(kb_n, 21.0, 0.01)),
			tag_ps, kb_g, kb_n])
	await s.call("wait", 1.5)


# ---------- fz_q：减伤 / 反震 / 飞来的不反 / 结束震波 / 被抓破架 / 不能动 ----------

func _q() -> void:
	var air: Node = player.get("air")
	var dk := _dk()
	await _prep(3.0)
	var m: Node = player.get("melee")
	kit.call("press", 2)
	await s.call("wait", 0.12)
	await s.call("snap", "fz_q_0")
	var in_q := str(kit.call("stance")) == "q"
	var mv := float(air.call("move_mul"))
	m.set("hp", 200.0)
	var hp0 := float(m.get("hp"))
	var ctr0 := int(_st("q_ctr"))
	air.call("receive_attack", _d(1), {"dmg": 20.0, "dir": Vector3.FORWARD, "heavy": false, "kb": 6.0, "contact": player.call("center")})
	var lost := hp0 - float(m.get("hp"))
	var ctr := int(_st("q_ctr")) > ctr0
	await s.call("snap", "fz_q_ctr")
	await s.call("wait", 0.4)
	var u_ctr := _u(1)
	# 再近身打两下：每架最多反 2 下
	for k in 2:
		m.set("hp", 200.0)
		air.call("receive_attack", _d(1), {"dmg": 20.0, "dir": Vector3.FORWARD, "heavy": false, "kb": 6.0, "contact": player.call("center")})
		await s.call("wait", 0.25)
	var n_ctr := int(_st("q_ctr")) - ctr0
	# 飞来的：只减伤不反
	m.set("hp", 200.0)
	var ctr1 := int(_st("q_ctr"))
	air.call("receive_attack", _d(0), {"dmg": 20.0, "dir": Vector3.FORWARD, "heavy": false, "kb": 3.0, "ranged": true})
	var lost_r := 200.0 - float(m.get("hp"))
	var no_ctr_r := int(_st("q_ctr")) == ctr1
	# 到时间：一圈小震波
	var end0 := int(_st("q_end"))
	var eh0 := int(_st("q_end_hits"))
	var g := 0
	while str(kit.call("stance")) != "" and g < 200:
		g += 1
		await s.get_tree().process_frame
	await s.call("snap", "fz_q_end")
	var ended := int(_st("q_end")) > end0
	var end_hits := int(_st("q_end_hits")) - eh0
	s.call("flush")
	var ok1 := in_q and mv < 0.01 and _near(lost, 8.0, 0.05) and ctr and _near(u_ctr, 0.5 * dk, 0.25) and n_ctr == 2 and _near(lost_r, 8.0, 0.05) and no_ctr_r and ended
	_say("fz_q ① %s：架势 %s 移动倍率 %.2f · 近身挨 20 掉 %.1f（应 8）反震 %s 木桩 %.2f（应 %.2f）· 近身连挨 3 下反了 %d 次（应 2）· 飞来的挨 20 掉 %.1f 不反 %s · 收尾震波 %s 打中 %d" % [_pf(ok1), str(in_q), mv,
			lost, str(ctr), u_ctr, 0.5 * dk, n_ctr, lost_r, str(no_ctr_r), str(ended), end_hits])
	# ③ 起架 0.5 秒内按攻击不取消架势，过了就能
	s.call("_reset")
	await s.call("wait", 0.3)
	kit.call("press", 2)
	await s.call("wait", 0.15)
	air.call("press_attack")
	await s.call("wait", 0.1)
	var held_early := str(kit.call("stance")) == "q" and int(air.get("state")) == ST_GUARD
	await s.call("wait", 0.45)
	var held_buf := str(kit.call("stance")) == "q"
	air.call("press_attack")
	await s.call("wait", 0.1)
	var cut_late := str(kit.call("stance")) == "" and int(air.get("state")) == ST_ATTACK
	_say("fz_q ③ 起架锁攻击 %s：0.15 秒按攻击 → 还在架势 %s · 缓冲过期后还在 %s · 0.6 秒再按 → 出拳收架 %s" % [_pf(held_early and held_buf and cut_late),
			str(held_early), str(held_buf), str(cut_late)])
	await _wait_move_done()
	# ② 被抓（投技）破架
	s.call("_reset")
	await s.call("wait", 0.3)
	kit.call("press", 2)
	await s.call("wait", 0.15)
	var b0 := int(_st("q_break"))
	var res := int(air.call("receive_attack", _d(1), {"dmg": 6.0, "dir": Vector3.FORWARD, "kb": 0.5, "stun": 1.1, "pstun": 1.1, "heavy": false, "brk": true, "grab": true}))
	var broke := int(_st("q_break")) > b0 and str(kit.call("stance")) == ""
	var st_after := str(air.call("state_name"))
	var ok2 := broke and int(air.get("state")) != ST_GUARD
	_say("fz_q ② 被抓破架 %s：架势散 %s · 结果 %d · 状态 %s" % [_pf(ok2), str(broke), res, st_after])
	await s.call("wait", 1.2)


# ---------- fz_r（第三版）：神识压制 —— 半径 14、时长按 Lv、减速 / 禁闪 / 前摇变慢 / 挂佛印、首领减半、远端玩家也中 ----------

func _r() -> void:
	var air: Node = player.get("air")
	var fr: Node = player.get("fruit")
	var lv := int(fr.get("lv"))
	var want_n := maxf(2.0 + 0.1 * float(lv - 10), 2.0)
	# ① 8 米：木桩都在圈里（d1 当首领）
	await _prep(8.0)
	var cds: Array = kit.get("cds")
	_d(1).set_meta("boss", true)
	var h0 := int(_st("sup_hits"))
	var atk: Array = air.get("ATK")
	kit.call("press", 3)
	await s.call("wait", 0.25)
	await s.call("snap", "fz_r_0")
	await s.call("wait", 0.35)
	await s.call("snap", "fz_r_1")
	await s.call("wait", 0.2)
	var n := float(_st("sup_n"))
	var hits := int(_st("sup_hits")) - h0
	var left0 := CombatS.sup_left(_d(0))
	var left1 := CombatS.sup_left(_d(1))
	var mk0 := bool(kit.call("marked", _d(0)))
	var fx: Variant = kit.get("_fx")
	var has_fx := fx is Node3D and is_instance_valid(fx)
	var fx_h := float((fx as Node).get("height")) if has_fx else 0.0
	var behind := false
	if has_fx:
		var rel := (fx as Node3D).global_position - (player.get("global_position") as Vector3)
		behind = rel.dot(player.get("cam").call("flat_forward") as Vector3) < 0.0
	var bits := int(air.call("pvp_flags"))
	var form := (bits & int(kit.get("FORM_BIT"))) != 0
	var blink := bool(air.call("can_blink"))
	var lm: Dictionary = air.get("_layer_moves")
	var m1_same := not lm.has(str(atk[0]))
	var cd := float(cds[3])
	await s.call("wait", 0.4)
	await s.call("snap", "fz_r_2")
	await s.call("wait", 0.6)
	await s.call("snap", "fz_r_sup")
	await s.call("wait", 0.6)
	await s.call("snap", "fz_r_sup2")
	var ok1 := _near(n, want_n, 0.02) and hits == 3 and _near(left0, n, 0.12) and _near(left1, n * 0.5, 0.2) and mk0 and has_fx and fx_h > 15.0 and behind \
			and form and blink and m1_same and cd > 17.0
	_say("fz_r ① 压制 %s：熟练 Lv%d → %.1f 秒（应 %.1f）· 压中 %d 个（应 3）· 木桩剩 %.1f / 首领 %.1f（应一半）· 佛印 %s · 虚影 %s 高 %.0f 米 在身后 %s · 状态位 %s · 自己能闪 %s · M1 不换 %s · R 冷却 %.1f（应 ~18）" % [
			_pf(ok1), lv, n, want_n, hits, left0, left1, str(mk0), str(has_fx), fx_h, str(behind), str(form), str(blink), str(m1_same), cd])
	_say("fz_r 镜头拉远 %s：cine_k 最大 %.2f（应 ~0.92，远景）" % [_pf(float((kit.get("stat_cam") as Dictionary)["max_k"]) > 0.85 and float((kit.get("stat_cam") as Dictionary)["max_k"]) <= 0.93),
			float((kit.get("stat_cam") as Dictionary)["max_k"])])
	# 压制到点：虚影散、状态位落
	var g := 0
	while bool(kit.call("faxiang_on")) and g < 600:
		g += 1
		s.call("_keep_fruit_t")
		await s.get_tree().process_frame
	await s.call("wait", 0.2)
	var off := not bool(kit.call("faxiang_on")) and (int(air.call("pvp_flags")) & int(kit.get("FORM_BIT"))) == 0
	var left_end := CombatS.sup_left(_d(0))
	s.call("flush")
	_say("fz_r ② 到点收 %s：虚影散 %s · 木桩压制剩 %.2f（应 0）" % [_pf(off and left_end <= 0.05), str(off), left_end])
	# ③ 半径：20 米外的不中
	await _prep(20.0)
	kit.call("press", 3)
	await s.call("wait", 0.9)
	var far := CombatS.sup_left(_d(1))
	_say("fz_r ③ 半径 14 %s：20 米外的木桩压制 %.2f（应 0）" % [_pf(far <= 0.0), far])
	# ③b 威压场开着时走进圈的也压（剩下的时间）
	var pc: Vector3 = player.call("center")
	_d(1).position = Vector3(pc.x, _d(1).position.y, pc.z) + (player.get("cam").call("flat_forward") as Vector3) * 8.0
	await s.call("wait", 0.5)
	var late := CombatS.sup_left(_d(1))
	await s.call("snap", "fz_r_late")
	_say("fz_r ③b 后进圈 %s：走进来 0.5 秒后压制剩 %.2f（应 > 0）" % [_pf(late > 0.5), late])
	await s.call("wait", 0.5)
	# ④ 远端玩家：命中包附加表带秒数（net.gd 的 sup_out / sup_in，封顶 6 秒），收到的这边记在自己身上 —— 减速 / 禁闪 / 起不了飞 / 前摇变慢 / 画面
	var so := float(NetS.sup_out({"dmg": 0.0, "sup": 3.0}))
	var si := float(NetS.sup_in({"sup": 9.0}))
	var s0 := float(NetS.sup_in({}))
	await _prep(6.0)
	s.call("_park", 2.2)
	await s.call("wait", 0.3)
	await _wait_hittable(air, 5.0)
	var mv0 := float(air.call("move_mul"))
	var t_norm := await _e_windup()
	await _wait_move_done()
	await s.call("wait", 0.4)
	air.call("suppress", 2.5)
	await s.call("wait", 0.25)
	await s.call("snap", "fz_r_self")
	var mv1 := float(air.call("move_mul"))
	var blink1 := bool(air.call("can_blink"))
	player.call("toggle_flight")
	var st_air := bool(player.call("is_air_combat"))
	var t_sup := await _e_windup()
	await _wait_move_done()
	var ui_ok := false
	if player.has_meta("fz_sup_node"):
		var sn: Variant = (player.get_meta("fz_sup_node") as WeakRef).get_ref()
		ui_ok = sn != null and is_instance_valid(sn) and (sn as Node).get("_lbl") != null and str(((sn as Node).get("_lbl") as Label).text).begins_with("神识压制")
	s.call("flush")
	var ok4 := _near(so, 3.0, 0.01) and _near(si, 6.0, 0.01) and s0 == 0.0 and _near(mv1 / maxf(mv0, 0.01), 0.55, 0.03) and not blink1 and st_air \
			and t_sup > t_norm * 1.15 and ui_ok
	_say("fz_r ④ 远端玩家（收包这边）%s：包里秒数 发 %.1f / 收 9 → %.1f（封顶）/ 没有 → %.1f · 移动倍率 %.2f → %.2f · 能闪 %s · 按 F 还在空战 %s · E 蓄满前摇 %.3f → %.3f 秒（应 ×1.25） · 左上提示 %s" % [
			_pf(ok4), so, si, s0, mv0, mv1, str(blink1), str(st_air), t_norm, t_sup, str(ui_ok)])
	var g2 := 0
	while float(air.get("sup_t")) > 0.0 and g2 < 400:
		g2 += 1
		await s.get_tree().process_frame
	await s.call("wait", 0.5)


## 按住 E 不放（蓄满 0.8 秒自己推），量到推出去的真实秒数（前摇长，帧数误差小）
func _e_windup() -> float:
	var air: Node = player.get("air")
	_charges_reset()
	var t0 := Time.get_ticks_usec()
	kit.call("press", 0)
	await s.get_tree().process_frame
	var g := 0
	while not bool(air.get("_hit_done")) and g < 240:
		g += 1
		await s.get_tree().process_frame
	return float(Time.get_ticks_usec() - t0) / 1e6


# ---------- fz_combo（第三版）：R 压住（挂佛印）→ Z 从裂缝把有佛印的拍倒 → E 补掌 ----------

func _combo() -> void:
	var dk := _dk()
	await _prep(12.0)
	var used0 := int(_st("mark_used"))
	var u_all := [_u(0), _u(1), _u(2)]
	kit.call("press", 3)
	await s.call("wait", 0.8)
	var sup := CombatS.sup_left(_d(1)) > 0.0
	var mk := bool(kit.call("marked", _d(1)))
	await s.call("snap", "fz_combo_r")
	await _wait_move_done()
	kit.call("press", 1)
	await _wait_hit()
	var z_t := str(_st("zc_target"))
	var zi := 1
	for i in 3:
		if str(_d(i).name) == z_t:
			zi = i      # 三个木桩都挂了佛印：Z 拍离得最近的那个（谁都行），后面按它量
	await s.call("wait", 0.2)
	await s.call("snap", "fz_combo_z")
	await _wait_move_done()
	await s.call("wait", 0.2)
	var u1 := _u(zi) - float(u_all[zi])
	var used := int(_st("mark_used")) > used0
	kit.call("press", 0)
	await s.get_tree().process_frame
	kit.call("release", 0)
	await _wait_hit()
	await s.call("wait", 0.5)
	await s.call("snap", "fz_combo_e")
	var u2 := _u(zi) - float(u_all[zi]) - u1
	await _wait_move_done()
	s.call("flush")
	var ok := sup and mk and used and _near(u1, 1.5 * dk) and _near(u2, 0.55 * dk)
	_say("fz_combo %s：R 压住 %s 挂印 %s → Z 拍的 %s（第 %d 个）用印 %s 打掉 %.2f（应 %.2f）→ E 补 %.2f（应 %.2f）" % [_pf(ok), str(sup), str(mk), z_t, zi, str(used),
			u1, 1.5 * dk, u2, 0.55 * dk])


func Proj_dist() -> float:
	return (player.call("center") as Vector3).distance_to(_d(1).global_position)


# ---------- fz_aw：觉醒四招（占位版也要能从头跑到尾）----------

func _aw() -> void:
	var air: Node = player.get("air")
	var dk := _dk()
	await _keep()
	await s.call("_keep_fruit_awake")
	kit = player.get("kit")
	var awk := float(air.call("_base")) / float(player.call("hero_base"))      # 觉醒中招式伤害 ×1.3（air_melee.AWAKE_DMG，同化龙）
	var names: Array = []
	for i in 4:
		names.append(str(kit.call("skill_name", i)))
	# E 伏魔印（第三版）：每次 = 头顶一掌（0.3、定住）+ 原地连拍三下（每下 0.1）；落点不追人；一次冷却五次
	s.call("_reset")
	kit.call("_marks_clear")
	_charges_reset()
	s.call("_park", 9.0)
	s.call("_keep_awake")
	await s.call("wait", 0.3)
	var fm0 := int(_st("fm_hits"))
	var ft0 := int(_st("fm_tap_hits"))
	var u_e0 := _u(1)
	kit.call("press", 0)
	var e_id := str(air.get("move_id"))
	await s.call("wait", 0.12)
	await s.call("snap", "fz_aw_e_warn")
	await s.call("wait", 0.2)
	await _snaps("fz_aw_e", 5, 0.07)
	await s.call("wait", 0.4)
	var fm_hits := int(_st("fm_hits")) - fm0
	var tap_hits := int(_st("fm_tap_hits")) - ft0
	var ue := _u(1) - u_e0
	var mk_e := bool(kit.call("marked", _d(1)))
	var ch1: Vector2i = kit.call("skill_charges", 0)
	await _wait_move_done()
	# 第二次：第一掌一落就把木桩挪开 6 米 —— 后面三下拍空（落点不追人）
	_d(1).position = _d(1).home
	s.call("_keep_awake")
	await s.call("wait", 0.4)
	var ft1 := int(_st("fm_tap_hits"))
	kit.call("press", 0)
	await s.get_tree().process_frame
	var gap_cd := float((kit.get("cds_aw") as Array)[0])
	kit.call("press", 0)      # 马上再按：两次之间最短 0.45 秒，这一下不该出（段数不该少）
	await s.call("wait", 0.05 + 0.3 + 0.03 - 0.02)
	var away := ((_d(1).global_position - (player.call("center") as Vector3)) * Vector3(1, 0, 1)).normalized()
	_d(1).position += away * 6.0
	await s.call("wait", 0.6)
	var tap_miss := int(_st("fm_tap_hits")) - ft1
	var ch2: Vector2i = kit.call("skill_charges", 0)
	var gap_ok := gap_cd > 0.3 and gap_cd <= 0.46 and ch2 == Vector2i(3, 5)
	await _wait_move_done()
	s.call("flush")
	var ok_e := e_id == "fz_ae" and fm_hits >= 1 and tap_hits >= 3 and _near(ue, (0.3 + 0.3) * dk * awk, 0.2) and mk_e and ch1 == Vector2i(4, 5) 			and tap_miss == 0 and gap_ok
	_say("fz_aw E「%s」%s：招 %s · 第一掌中 %d 连拍中 %d（应 3）· 木桩 %.2f（应 %.2f = (0.3+0.3) × 熟练 × 觉醒）· 佛印 %s · 段数 %s → %s · 挪开后连拍中 %d（应 0，不追人）· 间隔 %s" % [
			names[0], _pf(ok_e), e_id, fm_hits, tap_hits, ue, 0.6 * dk * awk, str(mk_e), str(ch1), str(ch2), tap_miss, "%s（%.2f 秒）" % [str(gap_ok), gap_cd]])
	await s.call("wait", 0.8)
	# Z 伏魔金刚
	s.call("_reset")
	kit.call("_marks_clear")
	s.call("_park", 5.0)
	s.call("_keep_awake")
	await s.call("wait", 0.3)
	var sl0 := int(_st("slam_hits"))
	kit.call("press", 1)
	var z_id := str(air.get("move_id"))
	await _wait_hit()
	await _snaps("fz_aw_z", 8, 0.12)
	await _wait_move_done(5.0)
	await s.call("wait", 0.5)
	var slams := int(_st("slam_hits")) - sl0
	var uz := _u(1)
	s.call("flush")
	_say("fz_aw Z「%s」%s：招 %s · 砸中 %d 次（应 3）· 打掉 %.2f（应 %.2f = 2.4 × 熟练 × 觉醒 %.2f）" % [names[1], _pf(z_id == "fz_az" and slams == 3 and _near(uz, 2.4 * dk * awk, 0.2)), z_id, slams, uz,
			2.4 * dk * awk, awk])
	# Q 金钟罩：钟外飞来的弹回、钟内近身减 70%
	s.call("_reset")
	s.call("_park", 8.0)
	s.call("_keep_awake")
	await s.call("wait", 0.3)
	kit.call("press", 2)
	await s.call("wait", 0.25)
	await s.call("snap", "fz_aw_q")
	var bell := str(kit.call("stance")) == "bell"
	var m: Node = player.get("melee")
	m.set("hp", 200.0)
	var rf0 := int(_st("bell_reflect"))
	var r1 := int(air.call("receive_attack", _d(1), {"dmg": 20.0, "dir": Vector3.FORWARD, "heavy": false, "kb": 3.0, "ranged": true}))
	var reflected := int(_st("bell_reflect")) > rf0 and r1 == 1 and is_equal_approx(float(m.get("hp")), 200.0)
	await s.call("wait", 0.2)
	var u_ref := _u(1)
	m.set("hp", 200.0)
	air.call("receive_attack", _d(1), {"dmg": 20.0, "dir": Vector3.FORWARD, "heavy": false, "kb": 6.0})
	var lost := 200.0 - float(m.get("hp"))
	var g := 0
	while str(kit.call("stance")) != "" and g < 240:
		g += 1
		await s.get_tree().process_frame
	await s.call("snap", "fz_aw_q_end")
	s.call("flush")
	_say("fz_aw Q「%s」%s：钟 %s · 钟外飞来的弹回 %s（木桩挨 %.2f）· 钟内近身挨 20 掉 %.1f（应 6）· 钟鸣打中 %s" % [names[2], _pf(bell and reflected and _near(lost, 6.0, 0.05)),
			str(bell), str(reflected), u_ref, lost, str(_st("q_end_hits"))])
	# R 如来神掌（终结）：放完觉醒和传承一起收
	s.call("_reset")
	s.call("_park", 10.0)
	s.call("_keep_awake")
	await s.call("wait", 0.3)
	var fr: Node = player.get("fruit")
	kit.call("press", 3)
	var r_id := str(air.get("move_id"))
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < 6000 and bool(fr.get("active")):
		if Time.get_ticks_msec() - t0 >= n * 150 and n < 30:
			await s.call("snap", "fz_aw_r_%02d" % n)
			n += 1
		else:
			await s.get_tree().process_frame
	var secs := (Time.get_ticks_msec() - t0) * 0.001
	await s.call("wait", 0.5)
	var ur := _u(1)
	s.call("flush")
	var ok_r := r_id == "fz_ar" and not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and float(air.get("awake_t")) <= 0.0 and ur > 2.0 * dk
	_say("fz_aw R「%s」%s：招 %s · %.2f 秒后传承收（原因 %s）· 觉醒剩 %.1f · 木桩 %.2f（应 ≥ %.2f）· 走的 %s · 中 %s" % [names[3], _pf(ok_r), r_id, secs,
			str(fr.get("last_end")), float(air.get("awake_t")), ur, 3.0 * dk, str(_st("rulai_path")), str(_st("rulai_hits"))])


# ---------- fz_net（第二版）：别人机器上看到的佛掌 —— remote_fx 各号的画面 + 联机木偶的外形 / 法相（fozhang_look），不报错、节点自己收掉 ----------

func _net() -> void:
	await _keep()
	s.call("_reset")
	s.call("_park", 8.0)
	await s.call("wait", 0.3)
	var ks: GDScript = load("res://scripts/inherit/fozhang/kit_fozhang.gd")
	var cm: Dictionary = ks.get_script_constant_map()
	var look: GDScript = load("res://scripts/inherit/fozhang/fozhang_look.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	# 一个假的联机木偶（方块人）：挂外形、升法相
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) + f * 10.0 + side * 6.0      # 木桩后面偏右：它的法相站在远处，不挡下面这些远端画面
	look.call("attach_half", vh, false)
	await s.call("wait", 0.7)
	var body_ok := vh.get_node_or_null("FzBody") != null
	look.call("set_form", vh, true, false)
	await s.call("wait", 1.2)
	await s.call("snap", "fz_net_form")
	var fx_ok := vh.has_meta("fz_faxiang")
	var seq: Array = [
		[0.0, "FX_EAT", c - side * 3.5 - f * 2.0, Vector3.UP, 0.0],
		[0.3, "FX_PALM", c - f * 7.0, f, 1.5],
		[0.12, "FX_PALM_HIT", c - f * 0.6, f, 1.5],
		[0.4, "FX_ARM", c + side * 3.4 + Vector3.UP * 2.8 - f * 3.0, (c - (c + side * 3.4 + Vector3.UP * 2.8 - f * 3.0)).normalized(), 7.0],
		[0.11, "FX_CATCH", c, f, 0.0],
		[0.36, "FX_SLAM", Vector3(c.x, gy, c.z), Vector3.UP, 1.0],
		[0.5, "FX_STANCE", c + side * 3.0, f, 0.0],
		[0.3, "FX_COUNTER", c + side * 3.0, -f, 0.0],
		[0.6, "FX_STANCE_END", c + side * 3.0, Vector3.UP, 0.0],
		[0.3, "FX_STANCE", c - side * 3.0, f, 1.0],
		[0.6, "FX_STANCE_END", c - side * 3.0, Vector3.UP, 1.0],
		[0.3, "FX_FX_ON", vh.global_position + Vector3.UP, Vector3.UP, 0.0],
		[0.4, "FX_SUP", vh.global_position + Vector3.UP, Vector3.UP, 14.0],
		[0.4, "FX_ZCRACK", c + side * 2.5 + Vector3.UP * 1.6, -side, 0.0],
		[0.45, "FX_ZSLAP", Vector3(c.x, gy, c.z), (Vector3(c.x, gy, c.z) - (c + side * 2.5 + Vector3.UP * 1.6)).normalized(), 3.2],
		[0.5, "FX_FUMO", Vector3(c.x, gy, c.z) - side * 4.0, f, 1000.0],
		[0.3, "FX_BELL_BREAK", c - side * 3.0, Vector3.UP, 0.0],
		[0.3, "FX_RULAI", Vector3(c.x, gy, c.z) + f * 4.0, f, 0.0],
		[0.4, "FX_END", c - side * 3.5 - f * 2.0, Vector3.UP, 0.0],
	]
	var shot := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		ks.call("remote_fx", int(cm[str(e[1])]), e[2], e[3], float(e[4]), Color.WHITE)
		if str(e[1]) in ["FX_PALM_HIT", "FX_CATCH", "FX_SLAM", "FX_COUNTER", "FX_SUP", "FX_ZCRACK", "FX_ZSLAP", "FX_FUMO"]:
			await s.call("wait", 0.06)
			await s.call("snap", "fz_net_%d" % shot)
			shot += 1
	look.call("set_half_aw", vh, true)
	await s.call("wait", 0.4)
	look.call("set_form", vh, false, true)
	look.call("detach_half", vh, 0.3)
	await s.call("wait", 3.2)
	var left := 0
	for g: String in ["fz2_palm", "fz2_arm", "fz2_mandorla", "fz2_faxiang"]:
		left += s.get_tree().get_nodes_in_group(g).size()
	var gone := vh.get_node_or_null("FzBody") == null and vh.get_node_or_null("FzBody_out") == null
	vh.queue_free()
	s.call("flush")
	_say("fz_net %s：木偶外形 %s · 法相 %s · 远端画面 %d 种放完 · 3 秒后剩下的节点 %d（应 0）· 外形摘干净 %s" % [_pf(body_ok and fx_ok and left == 0 and gone),
			str(body_ok), str(fx_ok), seq.size(), left, str(gone)])
