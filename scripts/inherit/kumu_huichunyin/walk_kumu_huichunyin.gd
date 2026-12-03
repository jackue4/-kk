extends RefCounted
## 上古传承「枯木回春印」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=kh30_look,kh30_e,kh30_z,kh30_q,kh30_r,kh30_3c,kh30_chain,kh30_aw,kh30_end,kh30_net --touch
## 试剑台、面前三个木桩。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_kh30_<条>_<n>.jpg（每条结束 flush）。
## 摇杆 = Input.action_press("move_*")（kit 的 stick() 读的就是这几个动作）；木桩打我 = air.receive_attack(木桩, …)。
## 断言量的是机制：藤蔓在目标脚下钻出 + 伤害、回春 1.5 秒回 10%、扎根后推摇杆不动 / 减伤 35% / 挨打 +1 春意 / 按闪 = 拔根不扣闪现、
## 春意 5 层开花的伤害和回血、扎根炮台（3C）：准星推出去 10 米以上 / 镜头往下歪 −0.35 + 抬高 / E 打中 15 米外的木桩 / 触屏「根」「拔」/ 拔根后镜头回位、
## 觉醒三招、终结收尾、远端画面清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/kumu_huichunyin/kit_kumu_huichunyin.gd")
const Look := preload("res://scripts/inherit/kumu_huichunyin/look_kumu_huichunyin.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "kumu_huichunyin"
const TAGS := ["kh30_look", "kh30_e", "kh30_z", "kh30_q", "kh30_r", "kh30_3c", "kh30_chain", "kh30_aw", "kh30_end", "kh30_net"]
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


func _dk() -> float:
	return float(player.get("fruit").call("dmg_k", false))


func _stat(k: String) -> int:
	return int((kit.get("stat") as Dictionary).get(k, 0))


func _snap(tag: String) -> void:
	await s.call("snap", tag)


func _hp() -> float:
	return float((player.get("melee") as Node).get("hp"))


func _set_hp(v: float) -> void:
	(player.get("melee") as Node).set("hp", v)


func _req() -> Dictionary:
	return player.get("cam").get("req")


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("kh30_look"):
		await _look()
	if only.has("kh30_e"):
		await _e()
	if only.has("kh30_z"):
		await _z()
	if only.has("kh30_q"):
		await _q()
	if only.has("kh30_r"):
		await _r()
	if only.has("kh30_3c"):
		await _3c()
	if only.has("kh30_chain"):
		await _chain()
	if only.has("kh30_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("kh30_end"):
		await _finisher()
	if only.has("kh30_net"):
		await _net()
	s.call("flush")
	_say("kh30 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "KumuHuichunyinKit"
	if not ok:
		_say("kh30 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	s.call("_reset")
	kit.call("kh_refill")
	(kit.get("stat") as Dictionary).clear()
	s.call("_park", dist)
	await s.call("wait", 0.35)
	var t := 0.0
	var air = player.get("air")
	while t < 1.2 and (int(player.get("st")) != int(Player.St.AIR) or int(air.state) != int(air.A.IDLE)):
		await s.call("wait", 0.05)
		t += 0.05
	_set_hp(100.0)
	return true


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
		if t - tp >= 0.1:
			kit.call("press", i)
			tp = t
		await s.call("wait", 0.02)
		t += 0.02
	return false


func _wait_stat(k: String, n: int, limit: float) -> float:
	var t := 0.0
	while _stat(k) < n and t < limit:
		await s.call("wait", 0.03)
		t += 0.03
	return t


## 木桩 i 打我一下（真的走受击：减伤 / 春意 / 不吃击退都在 hurt_hook 里）
func _hit_me(i: int, dmg := 20.0) -> void:
	var d := _d(i)
	var dir := ((player as Node3D).call("center") as Vector3) - Proj.aim_of(d)
	player.get("air").call("receive_attack", d, {"dmg": dmg, "dir": dir.normalized(), "kb": 8.0, "stun": 0.3, "heavy": false, "contact": (player as Node3D).call("center")})


func _hold(action: String, secs: float) -> void:
	Input.action_press(action, 1.0)
	await s.call("wait", secs)
	Input.action_release(action)


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 7.0):
		return
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("KhBody")
	await s.call("wait", 0.5)
	await _snap("kh30_look_0")
	var cam: Node = player.get("cam")
	var y0 := float(cam.get("yaw"))
	cam.set("yaw", y0 + 2.6)
	await s.call("wait", 0.5)
	await _snap("kh30_look_1")
	cam.set("yaw", y0)
	_say("kh30 外形 %s：枯枝冠 / 新叶 / 树皮臂铠 / 春意五叶 %s、枝冠 %.2f 米高" % [
			_pf(body != null and bool(body.call("parts_ok")) and float(body.call("crown_h")) >= 0.8), str(body != null and bool(body.call("parts_ok"))), float(body.call("crown_h")) if body != null else -1.0])
	s.call("flush")


# ---------- E 枯藤缚 ----------

func _e() -> void:
	if not await _begin(false, 9.0):
		return
	var b1 := _u(1)
	await _press(0)
	await s.call("wait", 0.2)
	await _snap("kh30_e_warn")
	var early := _u(1) - b1
	await _wait_stat("vine", 1, 1.0)
	await s.call("wait", 0.06)
	await _snap("kh30_e_vine")
	await s.call("wait", 0.15)
	await _snap("kh30_e_vine2")
	var got := _u(1) - b1
	var want := Kit.E_U * _dk()
	_say("kh30 E %s：裂纹预警时掉 %.2f（应 0）、藤蔓钻出命中 %d、中间木桩 %.2f 单位（应 %.2f）" % [
			_pf(early < 0.02 and _stat("vine_hit") >= 1 and got >= want * 0.85 and got <= want * 1.2), early, _stat("vine_hit"), got, want])
	s.call("flush")


# ---------- Z 回春 ----------

func _z() -> void:
	if not await _begin(false, 3.0):
		return
	_set_hp(70.0)
	var b1 := _u(1)
	await _press(1)
	await s.call("wait", 0.2)
	await _snap("kh30_z_0")
	await s.call("wait", 1.5)
	await _snap("kh30_z_1")
	var healed := float(kit.get("healed_total"))
	var got := _u(1) - b1
	_say("kh30 Z %s：1.5 秒回了 %.1f（应 10 ± 1，HP_MAX 100）、气血 70 → %.0f、气浪推人命中 %d、中间木桩 %.2f 单位（应 %.2f）" % [
			_pf(absf(healed - 10.0) <= 1.0 and _stat("heal_hit") == 1 and got >= Kit.Z_U * _dk() * 0.85), healed, _hp(), _stat("heal_hit"), got, Kit.Z_U * _dk()])
	s.call("flush")


# ---------- Q 扎根：不动 / 减伤 / 春意 / 按闪拔根 ----------

func _q() -> void:
	if not await _begin(false, 6.0):
		return
	# 不扎根时挨一下：基准
	_set_hp(100.0)
	_hit_me(1)
	await s.call("wait", 0.05)
	var drop0 := 100.0 - _hp()
	await s.call("wait", 0.9)
	s.call("_reset")
	await s.call("wait", 0.2)
	_set_hp(100.0)
	await _press(2)
	await _wait_stat("plant", 1, 0.6)
	await s.call("wait", 0.4)
	await _snap("kh30_q_0")
	var p0 := (player as Node3D).global_position
	await _hold("move_right", 1.0)
	var moved := p0.distance_to((player as Node3D).global_position)
	await _snap("kh30_q_1")
	var sp0 := int(kit.call("spring"))
	_set_hp(100.0)
	_hit_me(1)
	await s.call("wait", 0.05)
	var drop1 := 100.0 - _hp()
	var sp1 := int(kit.call("spring"))
	var bits := int(kit.call("net_bits"))
	var dash0 := float(player.get("dash_n"))
	player.set("_blink_cd", 0.0)
	var pb := (player as Node3D).global_position
	var ok_b := bool(player.call("blink"))
	await s.call("wait", 0.35)
	var unrooted := not bool(kit.call("rooted"))
	var moved_b := pb.distance_to((player as Node3D).global_position)
	var dash1 := float(player.get("dash_n"))
	var ratio := drop1 / maxf(drop0, 0.001)
	_say("kh30 Q %s：扎根 %s（第 17 位 %s）、推摇杆 1 秒位移 %.2f 米（应 < 0.1）、挨一下掉 %.1f / 不扎根 %.1f = ×%.2f（应 0.65）、春意 %d → %d（挨打 +1）、按闪拔根 %s（位移 %.2f、闪现 %.1f → %.1f 不扣）" % [
			_pf(_stat("plant") == 1 and (bits & (1 << 17)) != 0 and moved < 0.1 and absf(ratio - (1.0 - Kit.ROOT_DR)) < 0.05 and _stat("spring_hit") == 1 and sp1 >= sp0 + 1 and ok_b and unrooted and moved_b < 0.1 and dash1 >= dash0 - 0.01),
			str(_stat("plant") == 1), str((bits & (1 << 17)) != 0), moved, drop1, drop0, ratio, sp0, sp1, str(ok_b and unrooted), moved_b, dash0, dash1])
	s.call("flush")


# ---------- R 枯木逢春：春意 5 层 ----------

func _r() -> void:
	if not await _begin(false, 3.0):
		return
	kit.call("kh_set_spring", 5)
	_set_hp(70.0)
	var b1 := _u(1)
	await _press(3)
	await s.call("wait", 0.25)
	await _snap("kh30_r_buds")
	await _wait_stat("bloom", 1, 1.0)
	await s.call("wait", 0.06)
	await _snap("kh30_r_bloom")
	var got := _u(1) - b1
	var want := minf(Kit.R_U + Kit.R_SPRING_U * 5.0, Kit.R_CAP) * _dk()
	var heal := float(kit.get("last_heal"))
	_say("kh30 R %s：春意 5 → %d、中间木桩 %.2f 单位（应 %.2f）、回血 %.1f（应 ≈ 10）" % [
			_pf(int(kit.call("spring")) == 0 and got >= want * 0.85 and got <= want * 1.15 and absf(heal - 10.0) <= 0.5), int(kit.call("spring")), got, want, heal])
	s.call("flush")


# ---------- 3C：扎根炮台 ----------

func _3c() -> void:
	if not await _begin(false, 18.0):
		return
	await _press(2)
	await _wait_stat("plant", 1, 0.6)
	await s.call("wait", 0.3)
	var me := (player as Node3D).global_position
	var home: Vector3 = _d(1).get("home")
	var r0: Vector3 = kit.call("reticle_pos")
	# 先把准星拉回身边（最近 3 米），再往前推 1 秒
	await _hold("move_back", 1.6)
	var r1: Vector3 = kit.call("reticle_pos")
	var d1 := Vector2(r1.x - me.x, r1.z - me.z).length()
	await _snap("kh30_3c_near")
	await _hold("move_forward", 1.0)
	var r2: Vector3 = kit.call("reticle_pos")
	var d2 := Vector2(r2.x - me.x, r2.z - me.z).length()
	var moved := me.distance_to((player as Node3D).global_position)
	var rq := _req()
	var pitch := float(rq.get("pitch", 0.0))
	var height := float(rq.get("height", 0.0))
	await _snap("kh30_3c_far")
	# 接着推到中间木桩脚下（18 米外）
	var t := 0.0
	Input.action_press("move_forward", 1.0)
	while t < 0.6:
		var rp: Vector3 = kit.call("reticle_pos")
		if Vector2(rp.x - home.x, rp.z - home.z).length() < 1.0 or Vector2(rp.x - me.x, rp.z - me.z).length() > Vector2(home.x - me.x, home.z - me.z).length():
			break
		await s.call("wait", 0.016)
		t += 0.016
	Input.action_release("move_forward")
	var r3: Vector3 = kit.call("reticle_pos")
	var far := Vector2(home.x - me.x, home.z - me.z).length()
	var b1 := _u(1)
	await _press(0)
	await _wait_stat("vine", 1, 1.0)
	await s.call("wait", 0.1)
	await _snap("kh30_3c_vine")
	var got := _u(1) - b1
	var ta := str(kit.call("btn_text", "attack"))
	var tdash := str(kit.call("btn_text", "dash"))
	player.set("_blink_cd", 0.0)
	player.call("blink")
	await s.call("wait", 1.2)
	var rq2 := _req()
	var pitch2 := float(rq2.get("pitch", 0.0))
	var h2 := float(rq2.get("height", 0.0))
	await _snap("kh30_3c_after")
	_say("kh30 3C 扎根炮台 %s：准星默认在 %.1f 米、拉回 %.1f 米 → 推 1 秒 %.1f 米（+%.1f，应 ≥ 10）、人位移 %.2f（应 < 0.1）、镜头 pitch %.2f（应 −0.35±0.05）高 +%.1f（应 ≥ 2）、准星推到 %.1f 米外的木桩脚下（差 %.1f 米）E 命中 %.2f 单位（应 ≥ %.2f）、触屏「%s」「%s」、拔根 1.2 秒后镜头 pitch %.3f 高 %.2f（应回位）" % [
			_pf(d2 - d1 >= 10.0 and moved < 0.1 and absf(pitch + 0.35) <= 0.05 and height >= 2.0 and far > 15.0 and got >= Kit.E_U * _dk() * 0.85 and ta == "根" and tdash == "拔" and absf(pitch2) < 0.05 and h2 < 0.3),
			Vector2(r0.x - me.x, r0.z - me.z).length(), d1, d2, d2 - d1, moved, pitch, height, far, Vector2(r3.x - home.x, r3.z - home.z).length(), got, Kit.E_U * _dk(), ta, tdash, pitch2, h2])
	s.call("flush")


# ---------- 串联：Q → 挨打 3 下 → 准星 R 定住 ----------

func _chain() -> void:
	if not await _begin(false, 8.0):
		return
	await _press(2)
	await _wait_stat("plant", 1, 0.6)
	await s.call("wait", 0.3)
	for k in 3:
		_hit_me(k % 3, 10.0)
		await s.call("wait", 0.3)
	var sp := int(kit.call("spring"))
	await _snap("kh30_chain_0")
	var b1 := _u(1)
	await _press(3)
	await _wait_stat("bloom", 1, 1.0)
	await s.call("wait", 0.06)
	await _snap("kh30_chain_1")
	var got := _u(1) - b1
	_say("kh30 串联 %s：扎根后挨 3 下春意 %d（应 ≥ 3）、准星开花定住 %d、中间木桩 %.2f 单位（应 ≥ %.2f）" % [
			_pf(sp >= 3 and _stat("bloom_root") >= 1 and got >= (Kit.R_U + Kit.R_SPRING_U * 3.0) * _dk() * 0.85), sp, _stat("bloom_root"), got, (Kit.R_U + Kit.R_SPRING_U * 3.0) * _dk()])
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 8.0):
		return
	var b1 := _u(1)
	await _press(0)
	await s.call("wait", 0.3)
	await _snap("kh30_ae_0")
	await _wait_stat("vine", Kit.AE_N, 1.6)
	await s.call("wait", 0.05)
	await _snap("kh30_ae_1")
	var got := _u(1) - b1
	_say("kh30 觉醒 E 千藤林 %s：一排 %d 丛（应 5）、中间木桩 %.2f 单位（应 %.2f~%.2f）" % [
			_pf(_stat("vine") == Kit.AE_N and got >= Kit.AE_U * AWK * _dk() * 0.85 and got <= Kit.AE_CAP * AWK * _dk() * 1.05), _stat("vine"), got, Kit.AE_U * AWK * _dk(), Kit.AE_CAP * AWK * _dk()])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 3.0):
		return
	_set_hp(70.0)
	var b1 := _u(1)
	await _press(1)
	await s.call("wait", 0.3)
	await _snap("kh30_az_0")
	await s.call("wait", 1.4)
	var healed := float(kit.get("healed_total"))
	var got := _u(1) - b1
	_say("kh30 觉醒 Z 万木回春 %s：回了 %.1f（应 15 ± 1）、推人 %d、中间木桩 %.2f 单位（应 %.2f）" % [
			_pf(absf(healed - 15.0) <= 1.0 and _stat("heal_hit") == 1 and got >= Kit.AZ_U * AWK * _dk() * 0.85), healed, _stat("heal_hit"), got, Kit.AZ_U * AWK * _dk()])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 4.0):
		return
	var b1 := _u(1)
	await _press(2)
	await _wait_stat("plant", 1, 0.6)
	await s.call("wait", 0.5)
	await _snap("kh30_aq_0")
	_set_hp(100.0)
	_hit_me(1)
	await s.call("wait", 0.05)
	var drop := 100.0 - _hp()
	await s.call("wait", 1.2)
	await _snap("kh30_aq_1")
	await s.call("wait", 2.4)
	# 扎根 4 秒按战斗时钟算（顿帧会让它比走查的真实时间慢一点）：最多再等 1 秒
	var tw := 0.0
	while bool(kit.call("rooted")) and tw < 1.0:
		await s.call("wait", 0.05)
		tw += 0.05
	var got := _u(1) - b1
	_say("kh30 觉醒 Q 神木 %s：树枝抽人 %d 下（4 秒内应 ≥ 3）、挨一下掉 %.1f（20 减伤 50%%：应 ≈ 10）、中间木桩 %.2f 单位（≤ %.2f）、到时拔根 %s" % [
			_pf(_stat("whip_hit") >= 3 and absf(drop - 20.0 * (1.0 - Kit.AQ_DR)) <= 0.6 and got <= (Kit.AQ_WHIP_CAP + Kit.Q_U) * AWK * _dk() * 1.05 and not bool(kit.call("rooted"))), _stat("whip_hit"), drop, got,
			(Kit.AQ_WHIP_CAP + Kit.Q_U) * AWK * _dk(), str(not bool(kit.call("rooted")))])
	s.call("flush")


# ---------- 觉醒 R = 终结 ----------

func _finisher() -> void:
	if not await _begin(true, 5.0):
		return
	_set_hp(60.0)
	var b1 := _u(1)
	await _press(3)
	for k in 4:
		await s.call("wait", 0.3)
		await _snap("kh30_end_%d" % k)
	await _wait_stat("ar_done", 1, 2.0)
	await s.call("wait", 0.05)
	await _snap("kh30_end_hit")
	var got := _u(1) - b1
	var heal := float(kit.get("last_heal"))
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	await s.call("wait", 1.5)
	await _snap("kh30_end_after")
	var rq := _req()
	var want := Kit.AR_WAVE_U * Kit.AR_WAVES * AWK * _dk()
	_say("kh30 终结 %s：三阵花雨命中 %d、中间木桩 %.2f 单位（应 ≥ %.2f）、回血 %.1f（应 ≈ 25）、%.1f 秒后传承收掉 %s、镜头回位 pitch %.3f" % [
			_pf(_stat("ar_hit") >= 3 and got >= want * 0.85 and absf(heal - 25.0) <= 1.0 and not bool(fr.get("active")) and absf(float(rq.get("pitch", 0.0))) < 0.05),
			_stat("ar_hit"), got, want, heal, t, str(not bool(fr.get("active"))), float(rq.get("pitch", 0.0))])
	s.call("flush")


# ---------- 远端视角 ----------

func _count() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		if not is_instance_valid(c):
			continue
		if c.name.begins_with("KhTree") or c.name.begins_with("KhReticle"):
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
	await s.call("wait", 0.6)
	var body := vh.get_node_or_null("KhBody")
	var body_ok := body != null and bool(body.call("parts_ok"))
	Look.set_form(vh, true, false)
	await s.call("wait", 0.4)
	var roots_on := body != null and bool(body.call("roots_on"))
	await _snap("kh30_net_root")
	var g := Vector3(c.x, gy, c.z)
	var vg := vh.global_position
	var seq: Array = [
		[0.0, Kit.FX_EAT, vg + Vector3.UP, Vector3.UP, 0.0],
		[0.3, Kit.FX_ROOT, vg, f, 1.0],
		[0.2, Kit.FX_RETICLE, g + side * 2.0, Vector3.UP, 0.0],
		[0.25, Kit.FX_RETICLE, g + side * 2.5, Vector3.UP, 0.0],
		[0.25, Kit.FX_VINE, g + side * 2.5, Vector3.UP, 24.0 + 400.0],
		[0.6, Kit.FX_SPRING, vg + Vector3.UP, Vector3.UP, 3.0],
		[0.2, Kit.FX_BLOOM, vg + Vector3.UP, Vector3.UP, 4.0],
		[0.4, Kit.FX_BLOOM, g, Vector3.UP, 4.5 + 100.0],
		[0.6, Kit.FX_TREE, vg, f, 2.0 + 1000.0],
		[0.4, Kit.FX_WHIP, vg + Vector3.UP * 5.0, (g + Vector3.UP) - (vg + Vector3.UP * 5.0), 0.0],
		[0.4, Kit.FX_BLOOM, g, Vector3.UP, 9.0 + 200.0 + 1000.0],
		[0.3, Kit.FX_EAT, vg + Vector3.UP, Vector3.UP, 1000.0],
		[0.3, Kit.FX_ROOT, vg, f, 0.0],
		[0.3, Kit.FX_END, vg + Vector3.UP, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		peak = maxi(peak, _count())
		await s.call("wait", 0.06)
		await _snap("kh30_net_%d" % shot)
		shot += 1
	Look.set_half_aw(vh, true)
	await s.call("wait", 0.3)
	await _snap("kh30_net_aw")
	Look.set_form(vh, false, true)
	# 树根 0.25 秒收掉：机器忙时帧少，最多等 1.2 秒
	var tr := 0.0
	while body != null and is_instance_valid(body) and bool(body.call("roots_on")) and tr < 1.2:
		await s.call("wait", 0.05)
		tr += 0.05
	var roots_off := body != null and is_instance_valid(body) and not bool(body.call("roots_on"))
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.4)
	var left := _count()
	var gone := vh.get_node_or_null("KhBody") == null and vh.get_node_or_null("KhBody_out") == null
	vh.queue_free()
	_say("kh30 远端 %s：木偶外形 %s · 扎根树根 开 %s / 关 %s · 远端画面 %d 条（同时最多 %d 个树 / 准星）· 3 秒后剩 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and roots_on and roots_off and peak >= 1 and left == 0 and gone), str(body_ok), str(roots_on), str(roots_off), seq.size(), peak, left, str(gone)])
	s.call("flush")
