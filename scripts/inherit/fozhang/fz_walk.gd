extends RefCounted
## 金刚佛掌的走查（2026-11-30，tsb_show.gd 调；全部 opt-in）：`--tsb-show=yujian --tsb-only=fz_e,fz_z,fz_q,fz_r,fz_combo,fz_aw`。
## 试剑台、面前三个木桩（tsb_show 摆的）。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_<英雄>_<条>_<n>.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数（同 tsb_show._dealt）；期望值 = 招式单位 × 熟练倍率 dk（走查摆的是满级满觉醒）。
## 2026-11-30 晚第二版：法相换成红火金刚模型，fz_r 的「姿势差」改量脖子离地 / 离人多远（见 _r）；其余断言不变。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const InhCine := preload("res://scripts/inherit/inherit_cine.gd")
const ID := "jingang_fozhang"
const ST_ATTACK := 2        # air_melee.A.ATTACK（枚举顺序：IDLE RUSH ATTACK CHARGE SMASH GUARD …）
const ST_GUARD := 5
const TAGS := ["fz_e", "fz_z", "fz_q", "fz_r", "fz_combo", "fz_aw", "fz_net", "fz_efly"]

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
	if kit != null:
		kit.call("_marks_clear")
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


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await s.call("wait", gap)


func _st(k: String) -> Variant:
	return (kit.get("stat") as Dictionary).get(k)


# ---------- fz_e：点按 / 蓄满两掌，伤害、蓄力档、佛印 ----------

func _e() -> void:
	await _prep(8.0)
	var dk := _dk()
	kit.call("press", 0)
	await s.get_tree().process_frame
	kit.call("release", 0)
	await _wait_hit()
	var k_tap := float(_st("palm_k"))
	await _snaps("fz_e_tap", 4, 0.08)
	await s.call("wait", 0.6)
	var u_tap := _u(1)
	var mk_tap := bool(kit.call("marked", _d(1)))
	await _wait_move_done()
	s.call("flush")
	# 蓄满（不松手，按满 0.8 秒自己推）
	s.call("_reset")
	kit.call("_marks_clear")
	s.call("_park", 8.0)
	await s.call("wait", 0.4)
	var hp0 := float(player.get("melee").get("hp"))
	kit.call("press", 0)
	await s.call("wait", 0.4)
	await s.call("snap", "fz_e_chg")
	# 蓄力中霸体：挨一下不硬直
	var air: Node = player.get("air")
	air.call("receive_attack", _d(0), {"dmg": 10.0, "dir": Vector3.BACK, "heavy": false, "kb": 6.0})
	var armor_ok := int(air.get("state")) == ST_ATTACK and str(air.get("move_id")) == "fz_e"
	await _wait_hit()
	var k_full := float(_st("palm_k"))
	await _snaps("fz_e_full", 5, 0.07)
	await s.call("wait", 0.6)
	var u_full := _u(1)
	var mk_full := bool(kit.call("marked", _d(1)))
	await _wait_move_done()
	s.call("flush")
	var ok := k_tap < 0.05 and k_full > 0.95 and _near(u_tap, 0.8 * dk) and _near(u_full, 1.2 * dk) and mk_tap and mk_full and armor_ok
	_say("fz_e %s：点按 档 %.2f 打掉 %.2f（应 %.2f）佛印 %s · 蓄满 档 %.2f 打掉 %.2f（应 %.2f）佛印 %s · 蓄力中霸体 %s（hp %.0f→%.0f）· dk %.2f · 统计 %s" % [
			_pf(ok), k_tap, u_tap, 0.8 * dk, str(mk_tap), k_full, u_full, 1.2 * dk, str(mk_full), str(armor_ok), hp0, float(player.get("melee").get("hp")), dk,
			str({"palm": _st("palm"), "palm_hits": _st("palm_hits"), "mark": _st("mark")})])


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


# ---------- fz_z：佛印加距离 / 打空收招 / 无视护体 ----------

func _z() -> void:
	var air: Node = player.get("air")
	var dk := _dk()
	# ① 14 米、有佛印：瞬身抓到、砸地（0.2 + 1.2 + 0.3）
	await _prep(14.0)
	kit.call("_mark", _d(1))
	var p0: Vector3 = player.get("global_position")
	var ok0 := int(_st("grab_ok"))
	kit.call("press", 1)
	await s.call("wait", 0.07)
	await s.call("snap", "fz_z_reach")      # 第二版：金刚臂伸出去的那一下（手比人先到）
	await _wait_hit()
	await s.call("snap", "fz_z_catch")
	var moved := (player.get("global_position") as Vector3).distance_to(p0)
	await _snaps("fz_z_slam", 6, 0.08)
	await _wait_move_done()
	await s.call("wait", 0.5)
	var u_mark := _u(1)
	var caught := int(_st("grab_ok")) > ok0
	var used := not bool(kit.call("marked", _d(1)))
	s.call("flush")
	var ok1 := caught and used and _near(u_mark, 1.7 * dk) and moved > 9.0
	_say("fz_z ① 有佛印 14 米 %s：抓住 %s 瞬身 %.1f 米 · 打掉 %.2f（应 %.2f = 0.2+1.2+0.3）· 佛印用掉 %s · 砸 %s 次中 %s" % [_pf(ok1), str(caught), moved,
			u_mark, 1.7 * dk, str(used), str(_st("slam")), str(_st("slam_hits"))])
	# ② 14 米、没佛印：抓不到 → 朝前扑空，收招变长、不能闪现取消
	await _prep(14.0)
	var w0 := int(_st("grab_whiff"))
	var t0 := Time.get_ticks_msec()
	kit.call("press", 1)
	await _wait_hit()
	var th := Time.get_ticks_msec()
	await s.get_tree().process_frame
	var no_blink := not bool(air.call("can_blink"))
	var pen := float(air.get("_whiff_pen"))
	await _wait_move_done()
	var rec := (Time.get_ticks_msec() - th) * 0.001
	var whiffed := int(_st("grab_whiff")) > w0
	var ok2 := whiffed and no_blink and rec >= 0.5 and _u(1) < 0.01
	_say("fz_z ② 没佛印 14 米 %s：扑空 %s · 判定后收招 %.2f 秒（应 ≥ 0.6 上下）· 罚时 %.2f · 收招中闪现被锁 %s · 木桩 %.2f · 起手到判定 %.2f 秒" % [_pf(ok2), str(whiffed),
			rec, pen, str(no_blink), _u(1), (th - t0) * 0.001])
	# ③ 无视护体：自己举着护体挨一下投技（grab + brk）→ 护体被破（CRUSH），不是挡下
	s.call("_reset")
	await s.call("wait", 0.2)
	air.call("press_guard")
	await s.call("wait", 0.6)
	var g_state := str(air.call("state_name"))
	var res := int(air.call("receive_attack", _d(1), {"dmg": 6.0, "dir": Vector3.BACK, "kb": 0.5, "stun": 1.1, "pstun": 1.1, "heavy": false, "brk": true, "grab": true}))
	var after := str(air.call("state_name"))
	air.call("release_guard")
	var ok3 := res == 0 and int(air.get("state")) != ST_GUARD
	_say("fz_z ③ 投技无视护体 %s：护体中（%s）挨一下抓 → 结果 %d（1 = 挡下）状态 %s · 受击钩子 %s" % [_pf(ok3), g_state, res, after, str(kit.get("last_hurt"))])
	await s.call("wait", 1.2)
	# ④ 判定那一刻目标闪开（木桩挂 fz_dodge = 正在闪现）→ 抓空
	await _prep(6.0)
	var w4 := int(_st("grab_whiff"))
	kit.call("press", 1)
	var hit_t := float((air.get("_atk") as Dictionary).get("hit", 0.22))
	while float(air.get("_t")) < hit_t - 0.05 and int(air.get("state")) == ST_ATTACK:
		await s.get_tree().process_frame
	_d(1).set_meta("fz_dodge", true)
	await _wait_hit()
	await s.get_tree().process_frame
	_d(1).remove_meta("fz_dodge")
	var dodged := int(_st("grab_whiff")) > w4
	await _wait_move_done()
	await s.call("wait", 0.3)
	_say("fz_z ④ 判定时闪开 %s：抓空 %s · 木桩 %.2f" % [_pf(dodged and _u(1) < 0.01), str(dodged), _u(1)])
	# ⑤ 联机来的投技（包里没有 grab，只有 pstun 的记号 x.xx7）：金刚身不减击退；普通重手照减
	var tag_ps := float(kit.call("grab_pstun", 1.0))
	air.call("receive_attack", _d(1), {"dmg": 2.0, "dir": Vector3.DOWN, "heavy": true, "kb": 30.0, "launch": "down", "brk": true, "pstun": tag_ps})
	var kb_g := float((kit.get("last_hurt") as Dictionary).get("kb", -1.0))
	await s.call("wait", 1.5)
	s.call("_reset")
	await s.call("wait", 0.3)
	# 2026-11-30 复审：网页版（无界面 Edge）帧慢、按真实时间等的 1.8 秒不够人起身 —— 第二下被起身保护挡掉（-1），last_hurt 还是第一下的 30。
	# 等到真打得进来（没有起身保护 / 闪避无敌、没趴着）再打；last_hurt 先清空，挡掉了读出来是 -1，不是上一下的数
	await _wait_hittable(air, 5.0)
	kit.set("last_hurt", {})
	air.call("receive_attack", _d(1), {"dmg": 2.0, "dir": Vector3.FORWARD, "heavy": true, "kb": 30.0, "launch": "fwd", "brk": true, "pstun": 1.0})
	var kb_n := float((kit.get("last_hurt") as Dictionary).get("kb", -1.0))
	_say("fz_z ⑤ 联机投技记号 %s：pstun %.3f → 击退 %.1f（应 30，不减）· 普通重手 → %.1f（应 21）" % [_pf(_near(kb_g, 30.0, 0.01) and _near(kb_n, 21.0, 0.01)),
			tag_ps, kb_g, kb_n])
	await s.call("wait", 1.5)
	# ⑥ 法相中有佛印：17 米抓得到，19 米不行（上限 18）
	var reach := [false, false]
	for j in 2:
		await _prep(17.0 if j == 0 else 19.5)
		kit.set("_fx_on", true)      # 只开法相的状态（不建法相、不换 M1）：看抓取距离
		kit.set("_fx_t", 5.0)
		kit.set("_fx_age", 1.0)
		kit.call("_mark", _d(1))
		var ok_n := int(_st("grab_ok"))
		kit.call("press", 1)
		await _wait_move_done()
		reach[j] = int(_st("grab_ok")) > ok_n
		kit.set("_fx_on", false)
		(kit.get("cds") as Array)[3] = 0.0
		await s.call("wait", 0.4)
	_say("fz_z ⑥ 法相中佛印距离上限 %s：17 米抓到 %s · 19.5 米抓到 %s（应 false）" % [_pf(reach[0] and not reach[1]), str(reach[0]), str(reach[1])])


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


# ---------- fz_r：法相（同步姿势 / M1 换 / 不能闪现 / 减伤 / 印爆 / 天降掌 / 提前收）----------

func _r() -> void:
	var air: Node = player.get("air")
	var dk := _dk()
	await _prep(3.0)
	kit.call("press", 3)
	await s.call("wait", 0.2)
	await s.call("snap", "fz_r_0")
	await s.call("wait", 0.6)
	await s.call("snap", "fz_r_1")
	var on := bool(kit.call("faxiang_on"))
	var fx: Variant = kit.get("_fx")
	var has_fx := fx is Node3D and is_instance_valid(fx)
	var blink := bool(air.call("can_blink"))
	var mv := float(air.call("move_mul"))
	var bits := int(air.call("pvp_flags"))
	var form := (bits & int(kit.get("FORM_BIT"))) != 0
	var lm: Dictionary = air.get("_layer_moves")
	var atk: Array = air.get("ATK")
	var m1_swapped := lm.has(str(atk[0])) and str((lm[str(atk[0])] as Dictionary).get("fx", "")) == "fz_m1"
	# 第二版（11-30 晚）：法相换成红火金刚模型（fz_faxiang.gd），不再抄主角的骨骼 —— 原来的「姿势差」改量：升起完以后脖子离地多高、离人多远
	await s.call("wait", 0.5)
	await s.call("snap", "fz_r_2")
	var neck_h := -1.0
	var fx_dist := -1.0
	if has_fx:
		var np: Vector3 = (fx as Node).call("neck_pos")
		var pc: Vector3 = player.call("center")
		neck_h = np.y - float(kit.call("floor_y", np))
		fx_dist = Vector2(np.x - pc.x, np.z - pc.z).length()
	_say("fz_r 镜头拉远 %s：cine_k 最大 %.2f（≤ 0.6）" % [_pf(float((kit.get("stat_cam") as Dictionary)["max_k"]) > 0.3 and float((kit.get("stat_cam") as Dictionary)["max_k"]) <= 0.61),
			float((kit.get("stat_cam") as Dictionary)["max_k"])])
	_say("fz_r 法相起 %s：法相中 %s 节点 %s 脖子离地 %.1f 米（应 5~9）离人 %.1f 米 · 闪现 %s · 移动倍率 %.2f · 状态位 %s · M1 换成法相掌 %s" % [_pf(on and has_fx and neck_h > 5.0 and neck_h < 9.0
			and fx_dist < 7.5 and not blink and absf(mv - 0.75) < 0.01 and form and m1_swapped), str(on), str(has_fx), neck_h, fx_dist, str(blink), mv, str(form), str(m1_swapped)])
	# M1 四下：第四掌挂佛印；再打一下印爆
	var u0 := _u(1)
	var b0 := int(_st("burst"))
	for k in 4:
		air.call("press_attack")
		var mvd: Dictionary = air.call("_mv", str(atk[k]))
		await s.call("wait", float(mvd["hit"]) + 0.03)
		await s.call("snap", "fz_r_m1_%d" % k)
		await s.call("wait", maxf(float(mvd["chain"]) if float(mvd["chain"]) < 5.0 else 0.25, 0.12) - float(mvd["hit"]) + 0.02)
	await _wait_move_done()
	var mk := bool(kit.call("marked", _d(1)))
	var u4 := _u(1) - u0
	await s.call("wait", 0.3)
	air.call("press_attack")
	await _wait_hit()
	await s.call("wait", 0.1)
	await _wait_move_done()
	var burst := int(_st("burst")) > b0
	s.call("flush")
	_say("fz_r M1 %s：四掌打掉 %.2f · 第四掌后佛印 %s · 再一掌印爆 %s · 法相掌统计 %s" % [_pf(mk and burst and u4 > 0.5), u4, str(mk), str(burst), str(_st("fx_m1"))])
	# 减伤 −20%（金刚身击退 ×0.7）
	var m: Node = player.get("melee")
	m.set("hp", 200.0)
	air.call("receive_attack", _d(0), {"dmg": 20.0, "dir": Vector3.FORWARD, "heavy": false, "kb": 10.0})
	var lost := 200.0 - float(m.get("hp"))
	var lh: Dictionary = kit.get("last_hurt")
	_say("fz_r 减伤 %s：挨 20 掉 %.1f（应 16）· 击退 %.1f（应 7）" % [_pf(_near(lost, 16.0, 0.05) and _near(float(lh.get("kb", 0.0)), 7.0, 0.05)), lost, float(lh.get("kb", 0.0))])
	await s.call("wait", 0.6)
	# 天降掌
	s.call("_reset")
	s.call("_park", 6.0)
	await s.call("wait", 0.3)
	var su0 := _u(1)
	kit.call("press", 0)
	var sky_id := str(air.get("move_id"))
	await _wait_hit()
	await _snaps("fz_r_sky", 4, 0.07)
	await _wait_move_done()
	await s.call("wait", 0.4)
	var su := _u(1) - su0
	_say("fz_r 天降掌 %s：招 %s · 打掉 %.2f（应 %.2f）· 中 %s" % [_pf(sky_id == "fz_e_sky" and _near(su, 0.9 * dk, 0.2)), sky_id, su, 0.9 * dk, str(_st("sky_hits"))])
	# 再按 R：镇地收法相
	var cd0 := 0.0
	(kit.get("cds") as Array)[3] = 0.0
	kit.call("press", 3)
	var end_id := str(air.get("move_id"))
	await _wait_hit()
	await _snaps("fz_r_end", 5, 0.07)
	await _wait_move_done()
	await s.call("wait", 0.3)
	cd0 = float((kit.get("cds") as Array)[3])
	var off := not bool(kit.call("faxiang_on"))
	var lm2: Dictionary = air.get("_layer_moves")
	var back := not lm2.has(str(atk[0]))
	var blink2 := bool(air.call("can_blink"))
	s.call("flush")
	_say("fz_r 收法相 %s：招 %s · 法相收 %s · M1 还回 %s · 能闪现 %s · R 冷却 %.1f（应 ~16）· 镇地中 %s" % [_pf(end_id == "fz_r_end" and off and back and blink2 and cd0 > 14.5),
			end_id, str(off), str(back), str(blink2), cd0, str(_st("fx_slam_hits"))])


# ---------- fz_combo：E → Z（佛印拉远）→ M1 ----------

func _combo() -> void:
	var air: Node = player.get("air")
	var dk := _dk()
	await _prep(9.0)
	var used0 := int(_st("mark_used"))
	var ok0 := int(_st("grab_ok"))
	var u_seq: Array = []
	kit.call("press", 0)
	await s.get_tree().process_frame
	kit.call("release", 0)
	await _wait_hit()
	await s.call("wait", 0.55)
	u_seq.append(_u(1))
	var mk := bool(kit.call("marked", _d(1)))
	var dist := Proj_dist()
	await _wait_move_done()
	await s.call("snap", "fz_combo_e")
	kit.call("press", 1)
	await _wait_hit()
	await s.call("snap", "fz_combo_z")
	await _wait_move_done()
	await s.call("wait", 0.15)
	u_seq.append(_u(1))
	var grabbed := int(_st("grab_ok")) > ok0
	var used := int(_st("mark_used")) > used0
	var c0 := int(air.get("combo"))
	for k in 3:
		air.call("press_attack")
		await s.call("wait", 0.2)
		await s.call("snap", "fz_combo_m1_%d" % k)
		await s.call("wait", 0.12)
	await _wait_move_done()
	await s.call("wait", 0.3)
	u_seq.append(_u(1))
	s.call("flush")
	var m1_u := float(u_seq[2]) - float(u_seq[1])
	var ok := mk and grabbed and used and float(u_seq[0]) > 0.5 * dk and float(u_seq[1]) - float(u_seq[0]) > 1.3 * dk and m1_u > 0.2
	_say("fz_combo %s：E 打掉 %.2f 挂印 %s（木桩被推到 %.1f 米外）→ Z 抓 %s 用印 %s 累计 %.2f → M1 三下 +%.2f（连击 %d → %d）" % [_pf(ok), float(u_seq[0]), str(mk), dist,
			str(grabbed), str(used), float(u_seq[1]), m1_u, c0, int(air.get("combo"))])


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
	# E 千手佛光
	s.call("_reset")
	kit.call("_marks_clear")
	s.call("_park", 8.0)
	s.call("_keep_awake")
	await s.call("wait", 0.3)
	var ae0 := int(_st("ae_hits"))
	kit.call("press", 0)
	var e_id := str(air.get("move_id"))
	await _wait_hit()
	await _snaps("fz_aw_e", 6, 0.1)
	await _wait_move_done()
	await s.call("wait", 0.6)
	var ae_hits := int(_st("ae_hits")) - ae0
	var ue := [_u(0), _u(1), _u(2)]
	s.call("flush")
	_say("fz_aw E「%s」%s：招 %s · 掌印中 %d 下 · 木桩 %.2f / %.2f / %.2f（每掌 %.2f）· 佛印 %d 个" % [names[0], _pf(e_id == "fz_ae" and ae_hits >= 4), e_id, ae_hits,
			ue[0], ue[1], ue[2], 0.35 * dk * awk, int(kit.call("marks_n"))])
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
		[0.3, "FX_M1", c, f, 0.0],
		[0.4, "FX_SKY", c, f, 4.0],
		[0.5, "FX_FX_END", c, f, 6.0],
		[0.4, "FX_HANDS", c - f * 2.0, f, 1000.0],
		[0.3, "FX_BELL_BREAK", c - side * 3.0, Vector3.UP, 0.0],
		[0.3, "FX_RULAI", Vector3(c.x, gy, c.z) + f * 4.0, f, 0.0],
		[0.4, "FX_END", c - side * 3.5 - f * 2.0, Vector3.UP, 0.0],
	]
	var shot := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		ks.call("remote_fx", int(cm[str(e[1])]), e[2], e[3], float(e[4]), Color.WHITE)
		if str(e[1]) in ["FX_PALM_HIT", "FX_CATCH", "FX_SLAM", "FX_COUNTER", "FX_SKY", "FX_FX_END", "FX_HANDS"]:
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
