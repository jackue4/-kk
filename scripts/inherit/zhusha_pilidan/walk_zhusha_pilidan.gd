extends RefCounted
## 上古传承「朱砂霹雳弹」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=zp36_e,zp36_z,zp36_q,zp36_r,zp36_chain,zp36_shake,zp36_aw,zp36_end,zp36_net --touch
## 试剑台、面前三个木桩（tsb_show 摆的：中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米）。每条打一行 PASS / FAIL + 量到的数；
## 连拍存 _shots/preview/tsb_yujian_zp36_<条>_<n>.jpg（每条结束 flush）。伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = kit 的单位 × 熟练倍率（觉醒招再 ×1.3）。
## 断言量的是机制本身：粘上没有、引信烧着的时候没掉血、弹药三发 / 最短间隔 / 回弹、冲天真的飞过去了、连爆的加成、闪现甩掉、千雷阵整圈连环 + 每人上限、
## 自爆蓄力时没掉血 + 放完传承收掉、远端画面不报错且节点清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/zhusha_pilidan/kit_zhusha_pilidan.gd")
const Look := preload("res://scripts/inherit/zhusha_pilidan/look_zhusha_pilidan.gd")
const ID := "zhusha_pilidan"
const TAGS := ["zp36_e", "zp36_z", "zp36_q", "zp36_r", "zp36_chain", "zp36_shake", "zp36_aw", "zp36_end", "zp36_net"]
const AWK := 1.3

var s: Node
var player: Node
var kit: Node = null
var all_ok := true
var _pass := 0
var _fail := 0


func _say(t: String) -> void:
	s.call("say", t)


func _pf(ok: bool) -> String:
	if not ok:
		all_ok = false
		_fail += 1
	else:
		_pass += 1
	return "PASS" if ok else "FAIL"


func _d(i: int) -> Node3D:
	return (s.get("dummies") as Array)[i]


func _u(i: int) -> float:
	var d := _d(i)
	return (float(d.get("max_hp")) - float(d.get("hp"))) / float(player.call("hero_base"))


func _u_all() -> float:
	var t := 0.0
	for i in (s.get("dummies") as Array).size():
		t += _u(i)
	return t


func _dk() -> float:
	return float(player.get("fruit").call("dmg_k", false))


func _stat(k: String) -> int:
	return int((kit.get("stat") as Dictionary).get(k, 0))


func _snap(tag: String) -> void:
	await s.call("snap", tag)


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("zp36_e"):
		await _e()
	if only.has("zp36_z"):
		await _z()
	if only.has("zp36_q"):
		await _q()
	if only.has("zp36_r"):
		await _r()
	if only.has("zp36_chain"):
		await _chain()
	if only.has("zp36_shake"):
		await _shake()
	if only.has("zp36_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("zp36_end"):
		await _finisher()
	if only.has("zp36_net"):
		await _net()
	s.call("flush")
	_say("zp36 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "ZhushaPilidanKit"
	if not ok:
		_say("zp36 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


## 每条开头：木桩回满、冷却清、弹药回满、场上的弹清掉，站到中间木桩前 dist 米
func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	s.call("_reset")
	kit.call("zp_refill")
	(kit.get("stat") as Dictionary).clear()
	s.call("_park", dist)
	await s.call("wait", 0.35)
	# 上一条的招 / 落地 / 起飞还没收干净时第一下会进输入缓冲（晚 0.3 秒才出）：等人在空战里、闲着再按
	var t := 0.0
	var air = player.get("air")
	while t < 1.2 and (int(player.get("st")) != int(Player.St.AIR) or int(air.state) != int(air.A.IDLE)):
		await s.call("wait", 0.05)
		t += 0.05
	return true


## 按第 i 个技能，等它真的出手（技能脚本记了一笔）；返回出没出手
func _press(i: int, limit := 0.6) -> bool:
	var lines: Array = kit.get("log_lines")
	var last0: Variant = lines.back() if not lines.is_empty() else null
	kit.call("press", i)
	var t := 0.0
	var tp := 0.0
	while t < limit:
		var l2: Array = kit.get("log_lines")
		if not l2.is_empty() and l2.back() != last0:
			return true
		# 冷却 / 最短间隔还差一点（走查的计时不跟顿帧，战斗时钟慢半拍）：被拒的那一下不进缓冲，过一会儿再按
		if t - tp >= 0.1:
			kit.call("press", i)
			tp = t
		await s.call("wait", 0.02)
		t += 0.02
	return false


func _wait_stat(k: String, n: int, limit: float) -> float:
	var t := 0.0
	while _stat(k) < n and t < limit:
		await s.call("wait", 0.05)
		t += 0.05
	return t


# ---------- E 朱砂弹 ----------

func _e() -> void:
	if not await _begin(false, 9.0):
		return
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("ZpBody")
	var look_ok := body != null and int(body.call("pellets_n")) == 3
	await _snap("zp36_e_0")
	var before := _u_all()
	await _press(0)
	for k in 3:
		await s.call("wait", 0.1)
		await _snap("zp36_e_%d" % (k + 1))
	var ammo_after := int(kit.call("ammo"))
	var t_stick := await _wait_stat("stuck", 1, 1.2)
	var stuck := _stat("stuck") == 1
	var host_ok := false
	for b in kit.call("bombs"):
		if b.call("host") == _d(1):
			host_ok = true
	await s.call("wait", 0.6)
	await _snap("zp36_e_fuse")
	await s.call("wait", 0.5)
	var u_mid := _u_all() - before
	await _wait_stat("boom_e", 1, 1.0)
	await s.call("wait", 0.05)
	await _snap("zp36_e_boom")
	await s.call("wait", 0.15)
	await _snap("zp36_e_boom2")
	var got := _u_all() - before
	var want := Kit.E_U * _dk()
	_say("zp36 E %s：腰间雷珠 3 颗 %s、扔后弹药 %d（应 2）、%.2f 秒粘上中间木桩 %s/%s、粘上 1.1 秒时掉 %.2f（应 0，引信在烧）、炸后 %.2f 单位（应 %.2f）" % [
			_pf(look_ok and ammo_after == 2 and stuck and host_ok and u_mid < 0.03 and got >= want * 0.85 and got <= want * 1.3),
			str(look_ok), ammo_after, t_stick, str(stuck), str(host_ok), u_mid, got, want])
	# 三发 + 最短间隔 + 用完不能扔 + 回弹
	kit.call("zp_refill")
	(kit.get("stat") as Dictionary).clear()
	await s.call("wait", 0.1)
	await _press(0)
	var t_first := Time.get_ticks_msec()
	await s.call("wait", 0.04)
	kit.call("press", 0)          # 0.3 秒间隔内：按不出
	var n_gap := _stat("thrown")
	await s.call("wait", 0.36)
	await _press(0)
	await s.call("wait", 0.36)
	await _press(0)
	await s.call("wait", 0.36)
	kit.call("press", 0)          # 三发用完：按不出
	await s.call("wait", 0.05)
	var n_all := _stat("thrown")
	var ammo0 := int(kit.call("ammo"))
	var ch: Vector2i = kit.call("skill_charges", 0)
	var tw := 0.0
	while int(kit.call("ammo")) < 1 and tw < 3.5:
		await s.call("wait", 0.05)
		tw += 0.05
	var regen_t := float(Time.get_ticks_msec() - t_first) * 0.001
	var ammo1 := int(kit.call("ammo"))
	var body_n := int(body.call("pellets_n")) if is_instance_valid(body) else -1
	_say("zp36 E 弹药 %s：间隔内第二下 %d 发（应 1）、连按四下 %d 发（应 3）、用完剩 %d（界面 %d/%d）、第一发后 %.2f 秒回到 %d（应 ≈ %.1f）（腰上 %d 颗）" % [
			_pf(n_gap == 1 and n_all == 3 and ammo0 == 0 and ch == Vector2i(0, 3) and ammo1 >= 1 and regen_t > Kit.E_REGEN - 0.3 and regen_t < Kit.E_REGEN + 0.6 and body_n == ammo1),
			n_gap, n_all, ammo0, ch.x, ch.y, regen_t, ammo1, Kit.E_REGEN, body_n])
	await s.call("wait", 2.0)
	s.call("flush")


# ---------- Z 霹雳掌 ----------

func _z() -> void:
	if not await _begin(false, 7.0):
		return
	var d0 := (player as Node3D).global_position.distance_to((_d(1).get("home") as Vector3))
	var before := _u_all()
	await _press(1)
	for k in 5:
		await s.call("wait", 0.07)
		await _snap("zp36_z_%d" % k)
	await s.call("wait", 0.5)
	var d1 := (player as Node3D).global_position.distance_to((_d(1).get("home") as Vector3))
	var got := _u_all() - before
	var want := Kit.Z_U * _dk()
	_say("zp36 Z %s：冲过去 %.1f → %.1f 米、木桩 %.2f 单位（应 ≥ %.2f）" % [_pf(d1 < d0 - 3.0 and got >= want * 0.85 and got <= want * 1.3), d0, d1, got, want])
	s.call("flush")


# ---------- Q 地雷阵 ----------

func _q() -> void:
	if not await _begin(false, 4.0):
		return
	var before := _u_all()
	await _press(2)
	await _wait_stat("mines", 1, 0.6)
	await s.call("wait", 0.05)
	var n := (kit.call("bombs") as Array).size()
	var early := _u_all() - before
	await _snap("zp36_q_0")
	await s.call("wait", 0.25)
	await _snap("zp36_q_1")
	await _wait_stat("boom_mine", 1, 1.5)
	await s.call("wait", 0.05)
	await _snap("zp36_q_2")
	await s.call("wait", 0.4)
	await _snap("zp36_q_3")
	var got := _u_all() - before
	var want := Kit.Q_U * _dk()
	_say("zp36 Q %s：布雷 %d 颗（应 %d）、上膛前掉 %.2f（应 0）、触发 %d 次、木桩 %.2f 单位（应 ≥ %.2f）" % [
			_pf(n == Kit.Q_N and early < 0.02 and _stat("mine_trig") >= 1 and got >= want * 0.85), n, Kit.Q_N, early, _stat("mine_trig"), got, want])
	await s.call("wait", 0.3)
	s.call("flush")


# ---------- R 霹雳冲天 ----------

func _r() -> void:
	if not await _begin(false, 12.0):
		return
	var p0 := (player as Node3D).global_position
	var before := _u_all()
	var b1 := _u(1)
	await _press(3)
	await s.call("wait", 0.15)
	await _snap("zp36_r_0")
	await s.call("wait", 0.15)
	var mid := bool(kit.call("leaping"))
	var hi := (player as Node3D).global_position.y - p0.y
	await _snap("zp36_r_1")
	await s.call("wait", 0.15)
	await _snap("zp36_r_2")
	var t := 0.0
	while bool(kit.call("leaping")) and t < 1.5:
		await s.call("wait", 0.05)
		t += 0.05
	await s.call("wait", 0.05)
	await _snap("zp36_r_3")
	await s.call("wait", 0.2)
	await _snap("zp36_r_4")
	var moved := p0.distance_to((player as Node3D).global_position)
	var got := _u(1) - b1
	var all := _u_all() - before
	var want := Kit.R_U * _dk()
	_say("zp36 R %s：飞行中 %s（半空高出 %.1f 米）、飞了 %.1f 米、中间木桩 %.2f 单位（应 %.2f，三根合计 %.2f：4 米圈罩住了两侧）" % [
			_pf(mid and hi > 1.0 and moved >= 6.0 and got >= want * 0.85 and got <= want * 1.2), str(mid), hi, moved, got, want, all])
	await s.call("wait", 0.4)
	s.call("flush")


# ---------- 串联：E 粘三颗 → Z 一掌全点爆 ----------

func _chain() -> void:
	if not await _begin(false, 7.0):
		return
	var before := _u_all()
	for k in 3:
		await _press(0)
		await s.call("wait", 0.32)
	await _wait_stat("stuck", 3, 1.0)
	var stuck := _stat("stuck")
	await _snap("zp36_chain_0")
	var mid := _u_all() - before
	await _press(1)
	for k in 4:
		await s.call("wait", 0.08)
		await _snap("zp36_chain_%d" % (k + 1))
	await s.call("wait", 0.6)
	var got := _u_all() - before
	var want := (Kit.Z_U + 3.0 * (Kit.E_U + Kit.CHAIN_U)) * _dk()
	_say("zp36 连爆 %s：扔出 %d、粘上 %d 颗、Z 前掉 %.2f（应 0）、连爆 %d 颗（其中加成 %d）、合计 %.2f 单位（应 ≥ %.2f）" % [
			_pf(stuck == 3 and mid < 0.03 and _stat("bonus") >= 3 and got >= want * 0.85), _stat("thrown"), stuck, mid, _stat("chain"), _stat("bonus"), got, want])
	await s.call("wait", 0.3)
	s.call("flush")


# ---------- 闪现甩掉：粘上之后把木桩瞬移 6 米 ----------

func _shake() -> void:
	if not await _begin(false, 8.0):
		return
	var before := _u_all()
	await _press(0)
	await _wait_stat("stuck", 1, 1.2)
	var stuck := _stat("stuck") == 1
	await s.call("wait", 0.3)
	var side: Vector3 = (player.get("cam").call("flat_forward") as Vector3).cross(Vector3.UP).normalized()
	var d := _d(1)
	d.position = (d.get("home") as Vector3) + side * 6.0      # 一帧挪开 6 米（≈ 闪现）
	await s.call("wait", 0.1)
	var shaken := _stat("shaken")
	await _snap("zp36_shake_0")
	await _wait_stat("boom_e", 1, 2.0)
	await s.call("wait", 0.05)
	await _snap("zp36_shake_1")
	var got := _u_all() - before
	d.position = d.get("home")
	_say("zp36 甩弹 %s：粘上 %s、瞬移后甩掉 %d 颗（应 1）、炸了 %d、木桩掉 %.2f（应 0）" % [
			_pf(stuck and shaken == 1 and _stat("boom_e") >= 1 and got < 0.02), str(stuck), shaken, _stat("boom_e"), got])
	await s.call("wait", 0.3)
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 9.0):
		return
	var before := _u_all()
	await _press(0)
	for k in 4:
		await s.call("wait", 0.1)
		await _snap("zp36_ae_%d" % k)
	await _wait_stat("boom_ae", 3, 2.5)
	await s.call("wait", 0.05)
	await _snap("zp36_ae_boom")
	await s.call("wait", 0.3)
	var got := _u_all() - before
	var want := Kit.AE_U * Kit.AE_N * AWK * _dk()
	_say("zp36 觉醒 E %s：三颗追踪 粘上 %d、炸了 %d、合计 %.2f 单位（应 ≥ %.2f）" % [
			_pf(_stat("boom_ae") >= 3 and _stat("stuck") >= 2 and got >= want * 0.85), _stat("stuck"), _stat("boom_ae"), got, want])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 7.0):
		return
	var before := _u_all()
	await _press(1)
	for k in 4:
		await s.call("wait", 0.07)
		await _snap("zp36_az_%d" % k)
	await s.call("wait", 0.3)
	var got1 := _u_all() - before
	var planted := _stat("planted")
	await _wait_stat("pull", 1, 1.5)
	await s.call("wait", 0.02)
	await _snap("zp36_az_pull")
	await s.call("wait", 0.3)
	var got := _u_all() - before
	var w1 := Kit.AZ_U * AWK * _dk()
	var want := (Kit.AZ_U + Kit.AZ_PULL_U) * AWK * _dk()
	_say("zp36 觉醒 Z %s：擒拿一掌 %.2f（应 ≥ %.2f）、种雷 %d、雷链拉回 %d、合计 %.2f 单位（应 ≥ %.2f）" % [
			_pf(got1 >= w1 * 0.85 and planted == 1 and _stat("pull") == 1 and got >= want * 0.85), got1, w1, planted, _stat("pull"), got, want])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 4.0):
		return
	var before := [_u(0), _u(1), _u(2)]
	await _press(2)
	await _wait_stat("mines", 1, 0.6)
	await s.call("wait", 0.05)
	var n := (kit.call("bombs") as Array).size()
	await _snap("zp36_aq_0")
	await _wait_stat("boom_mine", 1, 1.6)
	for k in 3:
		await s.call("wait", 0.1)
		await _snap("zp36_aq_%d" % (k + 1))
	await _wait_stat("boom_mine", Kit.AQ_N, 1.5)
	await s.call("wait", 0.2)
	var one := Kit.Q_U * AWK * _dk()
	var dmg := [_u(0) - float(before[0]), _u(1) - float(before[1]), _u(2) - float(before[2])]
	var capped := true
	for x: float in dmg:
		if x > one * Kit.AQ_CAP * 1.1 + 0.02:
			capped = false
	_say("zp36 觉醒 Q %s：布雷 %d 颗（应 %d）、整圈连环炸了 %d（应 %d）、三根木桩 %.2f / %.2f / %.2f（中间应 ≥ %.2f，每根 ≤ %.2f）" % [
			_pf(n == Kit.AQ_N and _stat("boom_mine") == Kit.AQ_N and float(dmg[1]) >= one * 0.85 and capped), n, Kit.AQ_N, _stat("boom_mine"), Kit.AQ_N,
			dmg[0], dmg[1], dmg[2], one, one * Kit.AQ_CAP])
	s.call("flush")


# ---------- 觉醒 R 霹雳朱砂劫 = 终结：蓄力时没掉血，自爆后觉醒和传承一起收掉 ----------

func _finisher() -> void:
	if not await _begin(true, 5.0):
		return
	var before := _u_all()
	await _press(3)
	await s.call("wait", 0.3)
	await _snap("zp36_end_0")
	await s.call("wait", 0.35)
	var charging := bool(kit.call("charging"))
	var mid := _u_all() - before
	await _snap("zp36_end_1")
	await _wait_stat("jie", 1, 0.1)
	var t0 := 0.0
	while _stat("jie_hit") + _stat("jie_miss") < 1 and t0 < 1.5:
		await s.call("wait", 0.03)
		t0 += 0.03
	await s.call("wait", 0.04)
	await _snap("zp36_end_2")
	await s.call("wait", 0.15)
	await _snap("zp36_end_3")
	var got := _u_all() - before
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	await _snap("zp36_end_4")
	var want := Kit.AR_U * AWK * _dk()
	_say("zp36 终结 %s：蓄力中 %s、蓄力时掉 %.2f（应 0）、自爆 %.2f 单位（中间木桩应 ≥ %.2f，三根都在 9 米圈里）、%.1f 秒后传承收掉 %s" % [
			_pf(charging and mid < 0.02 and got >= want * 0.85 and not bool(fr.get("active"))), str(charging), mid, got, want, t, str(not bool(fr.get("active")))])
	s.call("flush")


# ---------- 远端视角：remote_fx 每个号放一遍 + 联机木偶挂外形，3 秒后节点清零 ----------

func _count_pellets() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		var sc: Variant = c.get_script()
		if sc != null and (sc as Script).resource_path.ends_with("zp_pellet.gd"):
			n += 1
	return n


func _net() -> void:
	if not await _begin(false, 8.0):
		return
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	Look.attach_half(vh, false)
	await s.call("wait", 0.7)
	var body := vh.get_node_or_null("ZpBody")
	var body_ok := body != null and int(body.call("pellets_n")) == 3
	await _snap("zp36_net_look")
	var vc := vh.global_position + Vector3.UP * 1.0
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_TOSS, vc + Vector3.UP * 0.5, c - (vc + Vector3.UP * 0.5), 0.5],
		[0.5, Kit.FX_STICK, c, Vector3.UP, 1.2],
		[0.2, Kit.FX_MINE, c + side * 3.0, Vector3(2.5, 6.0, 0.0), 2.0],
		[0.3, Kit.FX_TOSS, vc, (c + side * 2.0) - vc, 1000.4],
		[0.5, Kit.FX_STICK, c + Vector3.UP * 0.3, Vector3.UP, Kit.AZ_FUSE + 100.0 + 1000.0],
		[0.3, Kit.FX_ZAP, c, side * 3.0, 0.0],
		[0.2, Kit.FX_BOOM, c, Vector3.UP, Kit.E_R],
		[0.3, Kit.FX_LEAP, vc, f * 6.0, 0.6],
		[0.6, Kit.FX_BOOM, vc + f * 6.0, Vector3.UP, Kit.R_R + 100.0],
		[0.3, Kit.FX_CHARGE, c - side * 2.0, Vector3.UP, 1.0],
		[1.0, Kit.FX_BOOM, c - side * 2.0, Vector3.UP, Kit.AR_R + 200.0 + 1000.0],
		[0.3, Kit.FX_EAT, vc, Vector3.UP, 1000.0],
		[0.3, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		peak = maxi(peak, _count_pellets())
		if int(e[1]) in [Kit.FX_STICK, Kit.FX_MINE, Kit.FX_BOOM, Kit.FX_CHARGE]:
			await s.call("wait", 0.06)
			await _snap("zp36_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	await s.call("wait", 0.4)
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.2)
	var left := _count_pellets()
	var gone := vh.get_node_or_null("ZpBody") == null and vh.get_node_or_null("ZpBody_out") == null
	vh.queue_free()
	_say("zp36 远端 %s：木偶外形 %s · 远端画面 %d 条放完（同时最多 %d 颗弹 / 雷）· 3 秒后剩 %d 颗（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and peak >= 6 and left == 0 and gone), str(body_ok), seq.size(), peak, left, str(gone)])
	s.call("flush")
