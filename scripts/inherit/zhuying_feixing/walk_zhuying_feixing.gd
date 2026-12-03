extends RefCounted
## 上古传承「逐影飞星」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=zf47_look,zf47_e,zf47_z,zf47_q,zf47_r,zf47_3c,zf47_chain,zf47_aw,zf47_end,zf47_net --touch
## 试剑台、面前三个木桩（中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米）。每条打一行 PASS / FAIL + 量到的数；
## 连拍存 _shots/preview/tsb_yujian_zf47_<条>_<n>.jpg（每条结束 flush）。伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = kit 的单位 × 熟练倍率（觉醒再 ×1.3）。
## 断言量的是机制：飞星扎在谁身上 / 两发 + 回发、星斩瞬到身边 + 收星、五颗星落进圈 + 每人封顶、千影步跳过的位置、
## 影闪（3C）：落在背后 1.8 米 / 扣一次闪现 / 镜头取景中心 0.1 秒还在半路、0.4 秒到位 / 背刺 +0.2 / 落在地上的星那儿 / 没星 = 普通闪现 / 触屏「影」，
## 觉醒七颗都是影位、影分身两下、星陨定身、终结收尾、远端画面不报错且节点清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/zhuying_feixing/kit_zhuying_feixing.gd")
const Look := preload("res://scripts/inherit/zhuying_feixing/look_zhuying_feixing.gd")
const ZfStar := preload("res://scripts/inherit/zhuying_feixing/zf_star.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "zhuying_feixing"
const TAGS := ["zf47_look", "zf47_e", "zf47_z", "zf47_q", "zf47_r", "zf47_3c", "zf47_chain", "zf47_aw", "zf47_end", "zf47_net"]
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
	if only.has("zf47_look"):
		await _look()
	if only.has("zf47_e"):
		await _e()
	if only.has("zf47_z"):
		await _z()
	if only.has("zf47_q"):
		await _q()
	if only.has("zf47_r"):
		await _r()
	if only.has("zf47_3c"):
		await _3c()
	if only.has("zf47_chain"):
		await _chain()
	if only.has("zf47_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("zf47_end"):
		await _finisher()
	if only.has("zf47_net"):
		await _net()
	s.call("flush")
	_say("zf47 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "ZhuyingFeixingKit"
	if not ok:
		_say("zf47 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


## 每条开头：木桩回满、冷却清、弹药回满、场上的星清掉，站到中间木桩前 dist 米
func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	s.call("_reset")
	kit.call("zf_refill")
	(kit.get("stat") as Dictionary).clear()
	player.set("dash_n", 3.0)
	player.set("_blink_cd", 0.0)
	s.call("_park", dist)
	await s.call("wait", 0.35)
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


## 镜头取景中心（慢跟的中心 _rq_piv + 换位滞后 _warp_off）从起点 a 往人现在的位置走了几成（水平投影，1 = 到了）
func _piv_k(cam: Node, a: Vector3) -> float:
	var rq: Vector3 = cam.get("_rq_piv")
	var wo: Vector3 = cam.get("_warp_off")
	var p := (player as Node3D).global_position
	if rq == Vector3.INF:
		rq = p
	var pv := rq + wo
	var ab := Vector2(p.x - a.x, p.z - a.z)
	if ab.length() < 0.1:
		return 1.0
	return Vector2(pv.x - a.x, pv.z - a.z).dot(ab) / ab.length_squared()


func _hosted_on(d: Node3D) -> int:
	var n := 0
	for st in kit.call("stars"):
		if bool(st.call("is_anchor")) and st.call("host") == d:
			n += 1
	return n


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 7.0):
		return
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("ZfBody")
	await s.call("wait", 0.5)
	await _snap("zf47_look_0")
	var cam: Node = player.get("cam")
	var y0 := float(cam.get("yaw"))
	cam.set("yaw", y0 + 2.4)
	await s.call("wait", 0.5)
	await _snap("zf47_look_1")
	cam.set("yaw", y0)
	var ok := body != null and int(body.call("stars_n")) == 4 and bool(body.call("has_scarf")) and int(body.call("lit_n")) == 2
	_say("zf47 外形 %s：腰间飞星 %d 枚（应 4）、亮 %d 枚（应 2 = E 两发）、长巾 %s" % [
			_pf(ok), int(body.call("stars_n")) if body != null else -1, int(body.call("lit_n")) if body != null else -1, str(body != null and bool(body.call("has_scarf")))])
	s.call("flush")


# ---------- E 飞星 ----------

func _e() -> void:
	if not await _begin(false, 9.0):
		return
	var before := _u_all()
	var t_first := Time.get_ticks_msec()
	await _press(0)
	for k in 3:
		await s.call("wait", 0.07)
		await _snap("zf47_e_%d" % k)
	var t_stick := await _wait_stat("stuck", 1, 1.0)
	await s.call("wait", 0.1)
	await _snap("zf47_e_stuck")
	var hosted := _hosted_on(_d(1))
	var got := _u_all() - before
	var want := Kit.E_U * _dk()
	var anchors := (kit.call("anchors") as Array).size()
	_say("zf47 E %s：%.2f 秒扎上中间木桩（影位 %d 个、在木桩身上 %d）、木桩 %.2f 单位（应 %.2f）" % [
			_pf(_stat("stuck") == 1 and hosted == 1 and anchors == 1 and got >= want * 0.85 and got <= want * 1.3), t_stick, anchors, hosted, got, want])
	# 两发 + 用完扔不出 + 3.5 秒回一发；扎在身上的星 3 秒后自己掉
	await s.call("wait", 0.3)
	await _press(0)
	await s.call("wait", 0.05)
	kit.call("press", 0)
	await s.call("wait", 0.05)
	var n_gap := _stat("thrown_e")
	var ammo0 := int(kit.call("ammo"))
	var ch: Vector2i = kit.call("skill_charges", 0)
	await _wait_stat("stuck", 2, 1.0)
	var t_stick2 := Time.get_ticks_msec()
	var tw := 0.0
	while int(kit.call("ammo")) < 1 and tw < 4.5:
		await s.call("wait", 0.05)
		tw += 0.05
	var regen_t := float(Time.get_ticks_msec() - t_first) * 0.001
	var alive_mid := _hosted_on(_d(1))
	while float(Time.get_ticks_msec() - t_stick2) * 0.001 < Kit.STAR_LIFE + 0.3:
		await s.call("wait", 0.05)
	# 星的寿命按战斗时钟算（顿帧会让它比真实时间慢一点）：最多再等 1 秒
	var tg := 0.0
	while _hosted_on(_d(1)) > 0 and tg < 1.0:
		await s.call("wait", 0.05)
		tg += 0.05
	var gone := _hosted_on(_d(1))
	var body := (player.get("hero") as Node3D).get_node_or_null("ZfBody")
	var lit := int(body.call("lit_n")) if body != null else -1
	_say("zf47 E 两发 %s：连按 %d 发（应 2）、用完剩 %d（界面 %d/%d）、%.2f 秒回到 %d 发（应 ≈ %.1f）、腰间亮 %d 枚、回发时木桩身上 %d 颗星、扎上 3 秒后还剩 %d 颗（应 0）" % [
			_pf(n_gap == 2 and ammo0 == 0 and ch == Vector2i(0, 2) and regen_t > Kit.E_REGEN - 0.4 and regen_t < Kit.E_REGEN + 0.8 and lit == 1 and alive_mid >= 1 and gone == 0),
			n_gap, ammo0, ch.x, ch.y, regen_t, int(kit.call("ammo")), Kit.E_REGEN, lit, alive_mid, gone])
	s.call("flush")


# ---------- Z 星斩 ----------

func _z() -> void:
	if not await _begin(false, 12.0):
		return
	await _press(0)
	await _wait_stat("stuck", 1, 1.0)
	await s.call("wait", 0.15)
	var before := _u_all()
	var d0 := (player as Node3D).global_position.distance_to(Proj.aim_of(_d(1)))
	await _press(1)
	for k in 4:
		await s.call("wait", 0.06)
		await _snap("zf47_z_%d" % k)
	await s.call("wait", 0.2)
	var d1 := (player as Node3D).global_position.distance_to(Proj.aim_of(_d(1)) - Vector3.UP * 1.0)
	var got := _u_all() - before
	var want := Kit.Z_U * _dk()
	var left := _hosted_on(_d(1))
	_say("zf47 Z 瞬斩 %s：离木桩 %.1f → %.1f 米（应 ≤ 2.5）、木桩 %.2f 单位（应 %.2f）、星收回 %s" % [
			_pf(_stat("z_warp") == 1 and d1 <= 2.5 and got >= want * 0.85 and got <= want * 1.3 and left == 0), d0, d1, got, want, str(left == 0)])
	# 没星：往前冲斩 9 米
	s.call("_reset")
	kit.call("zf_refill")
	(kit.get("stat") as Dictionary).clear()
	s.call("_park", 7.0)
	await s.call("wait", 0.4)
	var p0 := (player as Node3D).global_position
	var b2 := _u_all()
	await _press(1)
	for k in 3:
		await s.call("wait", 0.07)
		await _snap("zf47_z_dash_%d" % k)
	await s.call("wait", 0.3)
	var moved := p0.distance_to((player as Node3D).global_position)
	var got2 := _u_all() - b2
	var want2 := Kit.Z_DASH_U * _dk()
	_say("zf47 Z 冲斩 %s：冲了 %.1f 米（应 5~10）、木桩 %.2f 单位（应 %.2f）" % [
			_pf(_stat("z_dash") == 1 and moved >= 5.0 and moved <= 10.5 and got2 >= want2 * 0.85 and got2 <= want2 * 1.3), moved, got2, want2])
	s.call("flush")


# ---------- Q 星落 ----------

func _q() -> void:
	if not await _begin(false, 8.0):
		return
	var b1 := _u(1)
	var before := _u_all()
	await _press(2)
	await s.call("wait", 0.25)
	await _snap("zf47_q_0")
	await s.call("wait", 0.25)
	await _snap("zf47_q_1")
	await _wait_stat("landed", Kit.Q_N, 1.5)
	await s.call("wait", 0.05)
	await _snap("zf47_q_2")
	await s.call("wait", 0.3)
	await _snap("zf47_q_3")
	var anc: Array = kit.call("anchors")
	var home: Vector3 = _d(1).get("home")
	var in_ring := 0
	for a in anc:
		var p := (a as Node3D).global_position
		if Vector2(p.x - home.x, p.z - home.z).length() <= Kit.Q_R + 0.3:
			in_ring += 1
	var mid := _u(1) - b1
	var all := _u_all() - before
	var cap := Kit.Q_CAP * _dk()
	_say("zf47 Q %s：落地 %d 颗、影位 %d（圈里 %d，应 5）、中间木桩 %.2f 单位（应 %.2f~%.2f）、三根合计 %.2f" % [
			_pf(_stat("landed") == Kit.Q_N and in_ring == Kit.Q_N and mid >= Kit.Q_U * _dk() * 0.85 and mid <= cap * 1.05), _stat("landed"), anc.size(), in_ring,
			mid, Kit.Q_U * _dk(), cap, all])
	s.call("flush")


# ---------- R 千影步 ----------

func _r() -> void:
	if not await _begin(false, 8.0):
		return
	await _press(2)
	await _wait_stat("landed", Kit.Q_N, 1.5)
	await s.call("wait", 0.1)
	var pts: Array = []
	for a in kit.call("anchors"):
		pts.append((a as Node3D).global_position)
	s.call("_reset")
	var b1 := _u(1)
	await _press(3)
	for k in 6:
		await s.call("wait", 0.1)
		await _snap("zf47_r_%d" % k)
	await _wait_stat("r_done", 1, 1.5)
	await s.call("wait", 0.1)
	await _snap("zf47_r_end")
	var log: Array = kit.get("hop_log")
	var matched := 0
	for p: Vector3 in log:
		for q: Vector3 in pts:
			if p.distance_to(q) < 1.0:
				matched += 1
				break
	var got := _u(1) - b1
	var cap := (Kit.R_CAP + Kit.R_FIN_U) * _dk()
	_say("zf47 R %s：跳了 %d 处（星位 %d 个，对上 %d）、中间木桩 %.2f 单位（应 0.3~%.2f）、收尾 %s" % [
			_pf(log.size() >= 4 and matched >= 4 and got >= 0.3 * _dk() and got <= cap * 1.05 and _stat("r_done") == 1), log.size(), pts.size(), matched, got, cap, str(_stat("r_done") == 1)])
	s.call("flush")


# ---------- 3C：影闪 ----------

func _3c() -> void:
	if not await _begin(false, 9.0):
		return
	var cam: Node = player.get("cam")
	var txt0 := str(kit.call("btn_text", "dash"))
	await _press(0)
	await _wait_stat("stuck", 1, 1.0)
	await s.call("wait", 0.1)
	var txt1 := str(kit.call("btn_text", "dash"))
	var d := _d(1)
	var pb := (player as Node3D).global_position
	var dc := Proj.aim_of(d)
	var dash0 := float(player.get("dash_n"))
	var before := _u(1)
	var ok_blink := bool(player.call("blink"))
	var dash1 := float(player.get("dash_n"))
	await _snap("zf47_3c_0")
	await _wait_stat("flick", 1, 0.5)
	var w0 := _piv_k(cam, pb)
	await s.call("wait", 0.1)
	var w1 := _piv_k(cam, pb)
	await _snap("zf47_3c_1")
	await s.call("wait", 0.3)
	var w4 := _piv_k(cam, pb)
	await _snap("zf47_3c_2")
	var pa := (player as Node3D).global_position
	var pc: Vector3 = (player as Node3D).call("center")
	var dist := Vector2(pc.x - dc.x, pc.z - dc.z).length()
	var far := (pa - dc).dot(dc - pb) > 0.0
	var flick_t := float((cam.get("req") as Dictionary).get("fov", 0.0))
	_say("zf47 3C 影闪 %s：闪现归传承 %s、扣闪现 %.1f → %.1f、落在木桩背后 %.2f 米（应 1.8±0.5，%s 另一侧）、镜头取景中心滑过去（走了几成）：到时 %.2f · 0.1 秒 %.2f（应 < 0.9，还在半路）· 0.4 秒 %.2f（应 > 0.8，到位；双人取景会往他那边让一点）、视野 +%.1f、触屏「闪」%s → %s" % [
			_pf(ok_blink and dash1 <= dash0 - 0.99 and _stat("flick_behind") == 1 and absf(dist - Kit.BEHIND) <= 0.5 and far and w1 < 0.9 and w1 > 0.2 and w4 > 0.8 and txt1 == "影" and txt0 == ""),
			str(ok_blink), dash0, dash1, dist, "在" if far else "不在", w0, w1, w4, float(flick_t), txt0 if txt0 != "" else "闪", txt1])
	# 背刺：1 秒内 M1
	var b_stab := _u(1)
	player.get("air").call("press_attack")
	await s.call("wait", 0.45)
	await _snap("zf47_3c_stab")
	var stab_got := _u(1) - b_stab
	_say("zf47 3C 背刺 %s：影闪后 M1 背刺 %d 次、这一下木桩掉 %.2f 单位（含背刺 %.2f）" % [
			_pf(_stat("stab") == 1 and stab_got >= Kit.STAB_U * _dk() * 0.9), _stat("stab"), stab_got, Kit.STAB_U * _dk()])
	# 星扎在地上：E 往空地扔（没有锁定目标，朝镜头前方、往下）→ 闪到星那儿、星收回
	s.call("_reset")
	kit.call("zf_refill")
	(kit.get("stat") as Dictionary).clear()
	player.set("dash_n", 3.0)
	player.set("_blink_cd", 0.0)
	s.call("_park", 9.0)
	await s.call("wait", 0.4)
	var side: Vector3 = (cam.call("flat_forward") as Vector3).cross(Vector3.UP).normalized()
	var p0 := (player as Node3D).global_position
	var gtarget: Vector3 = p0 + side * 10.0
	gtarget.y = float(kit.call("floor_y", gtarget))
	var star: Node3D = ZfStar.make(false, 0.9, false)
	(kit.get("_stars") as Array).append(star)
	star.call("launch", (player as Node3D).call("center"), gtarget - ((player as Node3D).call("center") as Vector3), Kit.E_SPD, Kit.E_RANGE)
	await _wait_stat("anchor_ground", 1, 1.0)
	await s.call("wait", 0.15)
	var sp := star.global_position if is_instance_valid(star) else Vector3.INF
	await _snap("zf47_3c_g0")
	player.call("blink")
	await _wait_stat("flick", 1, 0.5)
	await s.call("wait", 0.1)
	await _snap("zf47_3c_g1")
	var pg := (player as Node3D).global_position
	var dg := Vector2(pg.x - sp.x, pg.z - sp.z).length() if sp != Vector3.INF else 99.0
	var recalled := not is_instance_valid(star) or int(star.get("state")) == 5
	_say("zf47 3C 地上的星 %s：星扎地 %s、闪到星那儿 %.2f 米（应 < 1.2）、星收回 %s" % [
			_pf(_stat("anchor_ground") == 1 and _stat("flick_star") == 1 and dg < 1.2 and recalled), str(_stat("anchor_ground") == 1), dg, str(recalled)])
	# 没有星：普通闪现
	await s.call("wait", 0.4)
	kit.call("zf_refill")
	player.set("dash_n", 3.0)
	player.set("_blink_cd", 0.0)
	var txt2 := str(kit.call("btn_text", "dash"))
	var q0 := (player as Node3D).global_position
	var n_before := _stat("flick_req")
	var ok2 := bool(player.call("blink"))
	await s.call("wait", 0.45)
	var moved := q0.distance_to((player as Node3D).global_position)
	var want_d := float((player.get("realm") as Dictionary).get("blink", 0.0))
	_say("zf47 3C 没星 %s：普通闪现 %s（归传承 %d 次，应 0）、位移 %.1f 米（境界闪现 %.1f）、触屏「闪」写「%s」（应照常）" % [
			_pf(ok2 and _stat("flick_req") == n_before and moved >= want_d * 0.5 and txt2 == ""), str(ok2), _stat("flick_req") - n_before, moved, want_d, txt2 if txt2 != "" else "闪"])
	s.call("flush")


# ---------- 串联：E → 闪 → M1 → E → Z → Q → R ----------

func _chain() -> void:
	if not await _begin(false, 9.0):
		return
	var b1 := _u(1)
	await _press(0)
	await _wait_stat("stuck", 1, 1.0)
	await s.call("wait", 0.05)
	player.call("blink")
	await _wait_stat("flick", 1, 0.5)
	await s.call("wait", 0.05)
	player.get("air").call("press_attack")
	await s.call("wait", 0.45)
	await _snap("zf47_chain_0")
	await _press(0)
	await _wait_stat("stuck", 2, 1.0)
	await s.call("wait", 0.1)
	await _press(1)
	await s.call("wait", 0.5)
	await _snap("zf47_chain_1")
	await _press(2)
	await _wait_stat("landed", Kit.Q_N, 1.6)
	await s.call("wait", 0.1)
	await _snap("zf47_chain_2")
	await _press(3)
	await _wait_stat("r_done", 1, 2.0)
	await s.call("wait", 0.2)
	await _snap("zf47_chain_3")
	var got := _u(1) - b1
	var want := (Kit.E_U * 2.0 + Kit.STAB_U + Kit.Z_U + Kit.Q_U + 0.3) * _dk()
	_say("zf47 串联 %s：扎上 %d、影闪 %d、背刺 %d、瞬斩 %d、星落 %d、千影步跳 %d 处收尾 %s、中间木桩合计 %.2f 单位（应 ≥ %.2f）" % [
			_pf(_stat("stuck") >= 2 and _stat("flick") == 1 and _stat("stab") == 1 and _stat("z_warp") == 1 and _stat("r_done") == 1 and got >= want * 0.85),
			_stat("stuck"), _stat("flick"), _stat("stab"), _stat("z_warp"), _stat("landed"), _stat("hop"), str(_stat("r_done") == 1), got, want])
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 9.0):
		return
	var b1 := _u(1)
	await _press(0)
	for k in 4:
		await s.call("wait", 0.15)
		await _snap("zf47_ae_%d" % k)
	await _wait_stat("thrown", Kit.AE_N, 1.0)
	await s.call("wait", 0.6)
	var anc := (kit.call("anchors") as Array).size()
	var got := _u(1) - b1
	var cap := Kit.AE_CAP * AWK * _dk()
	_say("zf47 觉醒 E 七星连珠 %s：掷出 %d 枚、影位 %d 个（应 7）、中间木桩 %.2f 单位（应 ≤ %.2f、≥ %.2f）" % [
			_pf(_stat("thrown") == Kit.AE_N and anc >= Kit.AE_N and got <= cap * 1.05 and got >= cap * 0.7), _stat("thrown"), anc, got, cap, cap * 0.7])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 8.0):
		return
	var b1 := _u(1)
	var pb := (player as Node3D).global_position
	await _press(1)
	for k in 4:
		await s.call("wait", 0.06)
		await _snap("zf47_az_%d" % k)
	await s.call("wait", 0.3)
	var got := _u(1) - b1
	var want := Kit.AZ_U * 2.0 * AWK * _dk()
	var dc := Proj.aim_of(_d(1))
	var far := ((player as Node3D).global_position - dc).dot(dc - pb) > 0.0
	_say("zf47 觉醒 Z 影分身斩 %s：背后一斩 %d、分身正面一斩 %d、落在另一侧 %s、木桩 %.2f 单位（应 %.2f）" % [
			_pf(_stat("az_back") == 1 and _stat("az_front") == 1 and far and got >= want * 0.85 and got <= want * 1.2), _stat("az_back"), _stat("az_front"), str(far), got, want])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 9.0):
		return
	var b1 := _u(1)
	await _press(2)
	await s.call("wait", 0.3)
	await _snap("zf47_aq_0")
	await _wait_stat("landed", Kit.AQ_N, 1.6)
	await s.call("wait", 0.05)
	await _snap("zf47_aq_1")
	await s.call("wait", 0.3)
	var got := _u(1) - b1
	var cap := Kit.AQ_CAP * AWK * _dk()
	_say("zf47 觉醒 Q 星陨 %s：落地 %d 颗（应 7）、定身命中 %d、中间木桩 %.2f 单位（应 %.2f~%.2f）" % [
			_pf(_stat("landed") == Kit.AQ_N and _stat("hit_aq") >= 2 and got >= Kit.AQ_U * AWK * _dk() * 0.85 and got <= cap * 1.05), _stat("landed"), _stat("hit_aq"), got, Kit.AQ_U * AWK * _dk(), cap])
	s.call("flush")


# ---------- 觉醒 R = 终结 ----------

func _finisher() -> void:
	if not await _begin(true, 8.0):
		return
	var b1 := _u(1)
	await _press(3)
	for k in 5:
		await s.call("wait", 0.2)
		await _snap("zf47_end_%d" % k)
	await _wait_stat("shower", 1, 2.5)
	await s.call("wait", 0.3)
	await _snap("zf47_end_rain0")
	await s.call("wait", 0.35)
	await _snap("zf47_end_rain1")
	await _wait_stat("ar_done", 1, 2.0)
	await s.call("wait", 0.05)
	await _snap("zf47_end_hit")
	var got := _u(1) - b1
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	await s.call("wait", 0.3)
	await _snap("zf47_end_after")
	var want := (Kit.AR_CAP + Kit.AR_RAIN_U) * AWK * _dk()
	var left := 0
	for c in Vfx.root.get_children():
		var sc: Variant = c.get_script()
		if sc != null and (sc as Script).resource_path.ends_with("zf_star.gd") and not bool(c.get("puppet")):
			left += 1
	var tx := str(kit.call("btn_text", "dash")) if is_instance_valid(kit) else ""
	_say("zf47 终结 %s：跳了 %d 处、流星雨 %d 下、中间木桩 %.2f 单位（应 ≥ %.2f）、%.1f 秒后传承收掉 %s、场上剩星 %d（应 0）、闪现恢复普通 %s" % [
			_pf(_stat("hop") >= 4 and _stat("rain_hit") >= Kit.AR_TICKS and got >= want * 0.85 and not bool(fr.get("active")) and left == 0 and tx == ""),
			_stat("hop"), _stat("rain_hit"), got, want, t, str(not bool(fr.get("active"))), left, str(tx == "")])
	s.call("flush")


# ---------- 远端视角：remote_fx 每个号放一遍 + 联机木偶挂外形，3 秒后节点清零 ----------

func _count_puppets() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		var sc: Variant = c.get_script()
		if sc != null and (sc as Script).resource_path.ends_with("zf_star.gd"):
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
	var body := vh.get_node_or_null("ZfBody")
	var body_ok := body != null and int(body.call("stars_n")) == 4
	await _snap("zf47_net_look")
	var vc := vh.global_position + Vector3.UP * 1.0
	var g := Vector3(c.x, gy, c.z)
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, f, 0.0],
		[0.2, Kit.FX_THROW, vc, (c - vc).normalized() * 12.0, 0.3],
		[0.25, Kit.FX_STICK, c, Vector3.UP, 1.0],
		[0.2, Kit.FX_THROW, vc, (g + side * 4.0 - vc).normalized() * 28.0, 0.6],
		[0.3, Kit.FX_STICK, g + side * 4.0, Vector3.UP, 0.0],
		[0.2, Kit.FX_STICK, c + Vector3.UP * 3.0, Vector3.UP, 2.0],
		[0.2, Kit.FX_STICK, c, Vector3.UP, 3.0],
		[0.15, Kit.FX_FLICK, vc, (c - f * 1.8) - vc, 1.0],
		[0.3, Kit.FX_XCUT, c, f, 0.0],
		[0.2, Kit.FX_RAIN, g + side * 2.0, vc - (g + side * 2.0), 5.0 + 400.0],
		[0.8, Kit.FX_CHAIN, vc, (g + side * 2.0 + Vector3.UP) - vc, 1.0],
		[0.15, Kit.FX_CHAIN, g + side * 2.0 + Vector3.UP, Vector3.ZERO, 99.0],
		[0.2, Kit.FX_STICK, g + side * 4.0, Vector3.UP, 9.0],
		[0.2, Kit.FX_EAT, vc, f, 1000.0],
		[0.6, Kit.FX_RAIN, g - side * 2.0, vc - (g - side * 2.0), 1007.0 + 600.0],
		[0.8, Kit.FX_SHOWER, g, Vector3.UP * 15.0, 1.0],
		[1.1, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		peak = maxi(peak, _count_puppets())
		if int(e[1]) in [Kit.FX_STICK, Kit.FX_RAIN, Kit.FX_SHOWER, Kit.FX_FLICK]:
			await s.call("wait", 0.06)
			await _snap("zf47_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	await s.call("wait", 0.4)
	await _snap("zf47_net_aw")
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.4)
	var left := _count_puppets()
	var gone := vh.get_node_or_null("ZfBody") == null and vh.get_node_or_null("ZfBody_out") == null
	vh.queue_free()
	_say("zf47 远端 %s：木偶外形 %s · 远端画面 %d 条放完（同时最多 %d 颗星）· 3 秒后剩 %d 颗（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and peak >= 5 and left == 0 and gone), str(body_ok), seq.size(), peak, left, str(gone)])
	s.call("flush")
