extends RefCounted
## 上古传承「落英回风」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=lh10_look,lh10_e,lh10_z,lh10_q,lh10_r,lh10_3c,lh10_chain,lh10_aw,lh10_end,lh10_net --touch
## 试剑台、面前三个木桩。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_lh10_<条>_<n>.jpg（每条结束 flush）。
## 人「走一段路」= 每帧把人摆到折线上（_walk），轨迹照常按 0.05 秒记。伤害按单位量（木桩掉的血 ÷ 英雄基数，期望 = 单位 × 熟练倍率，觉醒 ×1.3）。
## 断言量的是机制：轨迹终点旋花跟着 3 秒前走、镖去 / 回各中一次 + 每人封顶 + 镖回到手上、Z 0.8 秒后回到起点、Q 拨开飞来的东西 + 推人 + 移动 ×0.6、
## 倒流（3C）：0.5 秒内回到 3 秒前的位置、中途经过拐点、回血 = 掉血 × 0.4、全程无敌、镜头 lag 有 → 回位，觉醒三招、终结风墙 + 收尾、远端画面清零。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/luoying_huifeng/kit_luoying_huifeng.gd")
const Look := preload("res://scripts/inherit/luoying_huifeng/look_luoying_huifeng.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "luoying_huifeng"
const TAGS := ["lh10_look", "lh10_e", "lh10_z", "lh10_q", "lh10_r", "lh10_3c", "lh10_chain", "lh10_aw", "lh10_end", "lh10_net"]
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
	if only.has("lh10_look"):
		await _look()
	if only.has("lh10_e"):
		await _e()
	if only.has("lh10_z"):
		await _z()
	if only.has("lh10_q"):
		await _q()
	if only.has("lh10_r"):
		await _r()
	if only.has("lh10_3c"):
		await _3c()
	if only.has("lh10_chain"):
		await _chain()
	if only.has("lh10_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("lh10_end"):
		await _finisher()
	if only.has("lh10_net"):
		await _net()
	s.call("flush")
	_say("lh10 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "LuoyingHuifengKit"
	if not ok:
		_say("lh10 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	s.call("_reset")
	kit.call("lh_refill")
	(kit.get("stat") as Dictionary).clear()
	s.call("_park", dist)
	await s.call("wait", 0.35)
	var t := 0.0
	var air = player.get("air")
	while t < 1.2 and (int(player.get("st")) != int(Player.St.AIR) or int(air.state) != int(air.A.IDLE)):
		await s.call("wait", 0.05)
		t += 0.05
	kit.call("lh_reset_trail")
	(player.get("melee") as Node).set("hp", 100.0)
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


## 人沿折线走（每帧摆位置），secs 秒走完
func _walk(pts: Array, secs: float, tag := "", shots := 0) -> void:
	var lens: Array = [0.0]
	for i in range(1, pts.size()):
		lens.append(float(lens.back()) + (pts[i] as Vector3).distance_to(pts[i - 1]))
	var L := float(lens.back())
	var t0 := Time.get_ticks_msec()
	var shot_at := 0
	while true:
		var u := clampf(float(Time.get_ticks_msec() - t0) * 0.001 / secs, 0.0, 1.0)
		var sd := L * u
		var p: Vector3 = pts.back()
		for i in range(1, lens.size()):
			if float(lens[i]) >= sd:
				p = (pts[i - 1] as Vector3).lerp(pts[i], (sd - float(lens[i - 1])) / maxf(float(lens[i]) - float(lens[i - 1]), 1e-4))
				break
		(player as Node3D).global_position = p
		player.set("velocity", Vector3.ZERO)
		if tag != "" and shot_at < shots and u >= float(shot_at + 1) / float(shots + 1):
			await _snap("%s_w%d" % [tag, shot_at])
			shot_at += 1
		if u >= 1.0:
			break
		await s.call("wait", 0.016)


func _basis() -> Array:
	var f: Vector3 = player.get("cam").call("flat_forward")
	return [f, f.cross(Vector3.UP).normalized()]


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 8.0):
		return
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("LhBody")
	await s.call("wait", 0.4)
	await _snap("lh10_look_0")
	var fs := _basis()
	var f: Vector3 = fs[0]
	var side: Vector3 = fs[1]
	var p0 := (player as Node3D).global_position
	await _walk([p0, p0 - side * 4.0, p0 - side * 4.0 - f * 4.0], 2.0, "lh10_look", 2)
	await s.call("wait", 0.9)
	var em: Vector3 = body.call("end_marker_pos") if body != null else Vector3.INF
	var pn := (player as Node3D).global_position
	var d_end := Vector2(em.x - pn.x, em.z - pn.z).length() if em != Vector3.INF else -1.0
	var trail_n := int(body.call("trail_count")) if body != null else 0
	await _snap("lh10_look_1")
	var cam: Node = player.get("cam")
	var y0 := float(cam.get("yaw"))
	cam.set("yaw", y0 + 2.6)
	await s.call("wait", 0.5)
	await _snap("lh10_look_2")
	cam.set("yaw", y0)
	_say("lh10 外形 %s：樱枝 / 五朵花 / 腰间落英 / 轨迹 / 终点旋花 %s、走 2 秒停 0.9 秒后终点旋花离人 %.1f 米（应 ≥ 5）、轨迹花瓣 %d 片" % [
			_pf(body != null and bool(body.call("parts_ok")) and d_end >= 5.0 and trail_n >= 3), str(body != null and bool(body.call("parts_ok"))), d_end, trail_n])
	s.call("flush")


# ---------- E 落英镖 ----------

func _e() -> void:
	if not await _begin(false, 6.0):
		return
	var b1 := _u(1)
	await _press(0)
	for k in 4:
		await s.call("wait", 0.12)
		await _snap("lh10_e_%d" % k)
	var t := 0.0
	while (kit.call("darts") as Array).size() > 0 and t < 2.0:
		await s.call("wait", 0.05)
		t += 0.05
	await _snap("lh10_e_back")
	var got := _u(1) - b1
	var lo := (Kit.E_OUT_U + Kit.E_BACK_U) * _dk()
	var cap := Kit.E_CAP * _dk()
	_say("lh10 E %s：去程命中 %d、回程命中 %d、镖回到手上 %d 片（%.1f 秒后场上剩 %d）、中间木桩 %.2f 单位（应 %.2f~%.2f）" % [
			_pf(_stat("dart_hit_out") >= 1 and _stat("dart_hit_back") >= 1 and _stat("dart_home") == Kit.E_N and got >= lo * 0.85 and got <= cap * 1.05),
			_stat("dart_hit_out"), _stat("dart_hit_back"), _stat("dart_home"), t, (kit.call("darts") as Array).size(), got, lo, cap])
	s.call("flush")


# ---------- Z 回风斩 ----------

func _z() -> void:
	if not await _begin(false, 7.0):
		return
	var b1 := _u_all()
	var p0 := (player as Node3D).global_position
	await _press(1)
	for k in 3:
		await s.call("wait", 0.08)
		await _snap("lh10_z_%d" % k)
	await s.call("wait", 0.2)
	var away := p0.distance_to((player as Node3D).global_position)
	await _wait_stat("z_back", 1, 1.6)
	await s.call("wait", 0.05)
	await _snap("lh10_z_back")
	var back := p0.distance_to((player as Node3D).global_position)
	var got := _u_all() - b1
	var want := Kit.Z_U * _dk()
	_say("lh10 Z %s：冲出去 %.1f 米、0.8 秒后被拽回 → 离起点 %.2f 米（应 ≤ 1）、回程斩 %s、木桩合计 %.2f 单位（应 ≥ %.2f）" % [
			_pf(away >= 4.0 and back <= 1.0 and _stat("z_hit") == 1 and got >= want * 0.85), away, back, str(_stat("z_back_hit") == 1), got, want])
	s.call("flush")


# ---------- Q 落英障 ----------

func _q() -> void:
	if not await _begin(false, 2.6):
		return
	var b1 := _u(1)
	await _press(2)
	await s.call("wait", 0.25)
	await _snap("lh10_q_0")
	var air = player.get("air")
	var mm := float(air.call("move_mul"))
	var d := _d(1)
	var dir := ((player as Node3D).call("center") as Vector3) - Proj.aim_of(d)
	var r := int(air.call("receive_attack", d, {"dmg": 10.0, "dir": dir.normalized(), "ranged": true, "kb": 4.0, "stun": 0.3, "heavy": false}))
	await s.call("wait", 0.5)
	await _snap("lh10_q_1")
	await _wait_stat("screen_done", 1, 2.5)
	await _snap("lh10_q_2")
	var got := _u(1) - b1
	_say("lh10 Q %s：飞来的一下被拨开（受击返回 %d，应 1）、自己移动 ×%.2f（应 0.6）、推人 %d 下、中间木桩 %.2f 单位（应 %.2f~%.2f）" % [
			_pf(r == 1 and absf(mm - Kit.Q_MOVE) < 0.05 and _stat("screen_hit") >= 2 and got >= Kit.Q_U * 2.0 * _dk() * 0.85 and got <= Kit.Q_U * Kit.Q_MAX * _dk() * 1.05),
			r, mm, _stat("screen_hit"), got, Kit.Q_U * 2.0 * _dk(), Kit.Q_U * Kit.Q_MAX * _dk()])
	s.call("flush")


# ---------- R 回风：从木桩前走开，倒流回来（路上割一下 + 到站一圈）----------

func _r() -> void:
	if not await _begin(false, 1.4):
		return
	var fs := _basis()
	var f: Vector3 = fs[0]
	var side: Vector3 = fs[1]
	var p0 := (player as Node3D).global_position
	await s.call("wait", 0.2)
	await _walk([p0, p0 - f * 6.0 + side * 4.0], 2.4)
	await s.call("wait", 0.3)
	var b1 := _u(1)
	await _press(3)
	for k in 4:
		await s.call("wait", 0.1)
		await _snap("lh10_r_%d" % k)
	await _wait_stat("rw_done", 1, 1.0)
	await s.call("wait", 0.15)
	await _snap("lh10_r_end")
	var got := _u(1) - b1
	var back := p0.distance_to((player as Node3D).global_position)
	var want := (Kit.R_PATH_U + Kit.R_ARR_U) * _dk()
	_say("lh10 R %s：倒流回起点 %.2f 米（应 ≤ 1）、路上割 %d、到站 %s、中间木桩 %.2f 单位（应 %.2f）" % [
			_pf(back <= 1.0 and _stat("rw_path_hit") >= 1 and _stat("rw_arr_hit") == 1 and got >= want * 0.85 and got <= want * 1.15), back, _stat("rw_path_hit"), str(_stat("rw_arr_hit") == 1), got, want])
	s.call("flush")


# ---------- 3C：时光倒流（三段折线 → 掉 30 血 → R）----------

func _3c() -> void:
	if not await _begin(false, 13.0):
		return
	var fs := _basis()
	var f: Vector3 = fs[0]
	var side: Vector3 = fs[1]
	var p0 := (player as Node3D).global_position
	var c1 := p0 - side * 4.0
	var c2 := c1 - f * 4.0
	var p3 := c2 + side * 4.0
	await s.call("wait", 0.2)
	await _walk([p0, c1, c2, p3], 2.8, "lh10_3c", 2)
	var melee: Node = player.get("melee")
	var hp0 := float(melee.get("hp"))
	melee.set("hp", hp0 - 30.0)
	var hp1 := float(melee.get("hp"))
	var want_pos: Vector3 = kit.call("trail_start", 3.0)
	await _press(3)
	var t_press := Time.get_ticks_msec()
	await s.call("wait", 0.2)
	var inv := bool(player.call("is_invuln"))
	var lag_mid := float((player.get("cam").get("req") as Dictionary).get("lag", 0.0))
	await _snap("lh10_3c_mid")
	await _wait_stat("rw_done", 1, 1.0)
	var t_done := float(Time.get_ticks_msec() - t_press) * 0.001
	await _snap("lh10_3c_end")
	var pe := (player as Node3D).global_position
	var log: Array = kit.get("rw_log")
	var dc1 := INF
	var dc2 := INF
	for q: Vector3 in log:
		dc1 = minf(dc1, Vector2(q.x - c1.x, q.z - c1.z).length())
		dc2 = minf(dc2, Vector2(q.x - c2.x, q.z - c2.z).length())
	var heal := float(kit.get("last_heal"))
	var lost := float(kit.get("last_lost"))
	var hp2 := float(melee.get("hp"))
	await s.call("wait", 0.6)
	var lag_after := float((player.get("cam").get("req") as Dictionary).get("lag", 0.0))
	var to3 := Vector2(pe.x - want_pos.x, pe.z - want_pos.z).length()
	var to0 := Vector2(pe.x - p0.x, pe.z - p0.z).length()
	_say("lh10 3C 倒流 %s：%.2f 秒走完（应 ≤ 0.5）、离 3 秒前的位置 %.2f 米（应 ≤ 1，离起点 %.2f）、经过两个拐点 %.2f / %.2f 米（应 ≤ 1.5）、掉 %.0f 回 %.1f（应 ≈ %.1f）、气血 %.0f → %.0f、倒流中无敌 %s、镜头慢跟 %.2f → 到站 0.6 秒后 %.3f" % [
			_pf(t_done <= 0.55 and to3 <= 1.0 and dc1 <= 1.5 and dc2 <= 1.5 and absf(heal - 30.0 * Kit.R_HEAL) <= 30.0 * Kit.R_HEAL * 0.05 and hp2 >= hp1 + heal - 0.5 and inv and lag_mid > 0.3 and lag_after < 0.05),
			t_done, to3, to0, dc1, dc2, lost, heal, 30.0 * Kit.R_HEAL, hp1, hp2, str(inv), lag_mid, lag_after])
	s.call("flush")


# ---------- 串联：Z 去 → 回 → E → R（回血）----------

func _chain() -> void:
	if not await _begin(false, 7.0):
		return
	var b1 := _u_all()
	await _press(1)
	await _wait_stat("z_back", 1, 1.6)
	await s.call("wait", 0.1)
	await _press(0)
	await s.call("wait", 0.6)
	await _snap("lh10_chain_0")
	var melee: Node = player.get("melee")
	melee.set("hp", float(melee.get("hp")) - 25.0)
	await _wait_stat("dart_home", Kit.E_N, 1.5)
	await _press(3)
	await _wait_stat("rw_done", 1, 1.0)
	await s.call("wait", 0.1)
	await _snap("lh10_chain_1")
	var got := _u_all() - b1
	_say("lh10 串联 %s：Z 中 %d · 回程 %d · 镖中 去 %d / 回 %d · 倒流回血 %.1f（应 > 0）· 木桩合计 %.2f 单位" % [
			_pf(_stat("z_hit") == 1 and _stat("z_back") == 1 and _stat("dart_hit_out") >= 1 and float(kit.get("last_heal")) > 0.5), _stat("z_hit"), _stat("z_back"),
			_stat("dart_hit_out"), _stat("dart_hit_back"), float(kit.get("last_heal")), got])
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 2.6):
		return
	var b1 := _u(1)
	await _press(0)
	for k in 4:
		await s.call("wait", 0.25)
		await _snap("lh10_ae_%d" % k)
	var t := 0.0
	while (kit.call("darts") as Array).size() > 0 and t < 2.5:
		await s.call("wait", 0.05)
		t += 0.05
	var got := _u(1) - b1
	var cap := Kit.AE_CAP * AWK * _dk()
	_say("lh10 觉醒 E 千英回旋 %s：绕圈碰到 %d、飞去 %d、飞回 %d、收回 %d 片、中间木桩 %.2f 单位（应 %.2f~%.2f）" % [
			_pf(_stat("dart_hit_orbit") >= 1 and _stat("dart_hit_out") >= 1 and _stat("dart_home") == Kit.AE_N and got >= cap * 0.6 and got <= cap * 1.05),
			_stat("dart_hit_orbit"), _stat("dart_hit_out"), _stat("dart_hit_back"), _stat("dart_home"), got, cap * 0.6, cap])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 7.0):
		return
	var b1 := _u(1)
	var p0 := (player as Node3D).global_position
	await _press(1)
	for k in 6:
		await s.call("wait", 0.22)
		await _snap("lh10_az_%d" % k)
	await _wait_stat("az_done", 1, 1.0)
	await s.call("wait", 0.1)
	var got := _u(1) - b1
	var back := p0.distance_to((player as Node3D).global_position)
	var cap := Kit.AZ_CAP * AWK * _dk()
	_say("lh10 觉醒 Z 三回斩 %s：冲 %d 次（应 3）、中 %d、回程斩 %d、最后回到起点 %.2f 米、中间木桩 %.2f 单位（应 %.2f~%.2f）" % [
			_pf(_stat("az_go") == 3 and _stat("az_hit") == 3 and back <= 1.0 and got >= cap * 0.8 and got <= cap * 1.05), _stat("az_go"), _stat("az_hit"), _stat("az_back_hit"), back, got, cap * 0.8, cap])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 3.0):
		return
	var b1 := _u(1)
	await _press(2)
	await s.call("wait", 0.4)
	await _snap("lh10_aq_0")
	await s.call("wait", 1.0)
	await _snap("lh10_aq_1")
	await _wait_stat("screen_done", 1, 3.0)
	var got := _u(1) - b1
	var cap := Kit.AQ_U * Kit.AQ_MAX * AWK * _dk()
	_say("lh10 觉醒 Q 落英阵 %s：%d 下（中间木桩最多 %d）、中间木桩 %.2f 单位（应 %.2f~%.2f）" % [
			_pf(_stat("screen_hit") >= Kit.AQ_MAX and got >= cap * 0.85 and got <= cap * 1.05), _stat("screen_hit"), Kit.AQ_MAX, got, cap * 0.85, cap])
	s.call("flush")


# ---------- 觉醒 R = 终结：走开 4 秒、掉 40 血 → 倒流 5 秒 → 风墙 + 到站，传承收掉 ----------

func _finisher() -> void:
	if not await _begin(true, 1.8):
		return
	var fs := _basis()
	var f: Vector3 = fs[0]
	var side: Vector3 = fs[1]
	var p0 := (player as Node3D).global_position
	await s.call("wait", 0.25)
	await _walk([p0, p0 - f * 4.0 - side * 2.0, p0 - f * 8.0], 4.0)
	await s.call("wait", 0.3)
	var melee: Node = player.get("melee")
	melee.set("hp", float(melee.get("hp")) - 40.0)
	var b1 := _u(1)
	await _press(3)
	for k in 4:
		await s.call("wait", 0.2)
		await _snap("lh10_end_%d" % k)
	await _wait_stat("ar_done", 1, 1.5)
	await s.call("wait", 0.05)
	await _snap("lh10_end_hit")
	await s.call("wait", 0.3)
	await _snap("lh10_end_wall")
	var got := _u(1) - b1
	var heal := float(kit.get("last_heal"))
	var back := p0.distance_to((player as Node3D).global_position)
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	var want := (Kit.AR_WALL_U + Kit.AR_ARR_U) * AWK * _dk()
	_say("lh10 终结 %s：倒流 5 秒回到 %.2f 米外、风墙打中 %d、中间木桩 %.2f 单位（应 ≥ %.2f）、回血 %.1f（掉 40 × 0.6 封顶 20）、%.1f 秒后传承收掉 %s" % [
			_pf(back <= 1.2 and _stat("wall_hit") >= 1 and got >= want * 0.85 and absf(heal - 20.0) < 0.6 and not bool(fr.get("active"))), back, _stat("wall_hit"), got, want, heal, t, str(not bool(fr.get("active")))])
	s.call("flush")


# ---------- 远端视角：remote_fx 每个号 + 木偶外形（轨迹开关 / 倒流花河 / 风墙），3 秒后清零 ----------

func _count() -> Array:
	var darts := 0
	var clouds := 0
	for c in Vfx.root.get_children():
		var sc: Variant = c.get_script()
		if sc == null:
			continue
		var p := (sc as Script).resource_path
		if p.ends_with("lh_dart.gd"):
			darts += 1
		elif p.ends_with("lh_petals.gd") and not bool(c.get("persistent")):
			clouds += 1
	return [darts, clouds]


func _net() -> void:
	if not await _begin(false, 8.0):
		return
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var fs := _basis()
	var f: Vector3 = fs[0]
	var side: Vector3 = fs[1]
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	var v0 := Vector3(c.x, gy, c.z) - side * 4.0
	vh.global_position = v0
	Look.attach_half(vh, false)
	Look.set_form(vh, true, false)
	# 木偶走一段（它自己的位置历史）
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1500:
		var u := float(Time.get_ticks_msec() - t0) / 1500.0
		vh.global_position = v0.lerp(v0 - f * 5.0 - side * 2.0, u)
		await s.call("wait", 0.03)
	var body := vh.get_node_or_null("LhBody")
	var body_ok := body != null and bool(body.call("parts_ok"))
	await _snap("lh10_net_look")
	var vc := vh.global_position + Vector3.UP * 1.0
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_DART, vc, f * 12.0, 5.0],
		[0.4, Kit.FX_SLASH, vc, f * 6.0, 0.0],
		[0.5, Kit.FX_SLASH, vc + f * 6.0, -f * 6.0, 1.0],
		[0.3, Kit.FX_SCREEN, vc, Vector3.UP, 3.5 + 200.0],
		[0.6, Kit.FX_REWIND, vc, v0 - vh.global_position, 3.0],
		[0.4, Kit.FX_EAT, vc, Vector3.UP, 1000.0],
		[0.4, Kit.FX_WALL, vc, Vector3.UP, 5.0],
		[0.4, Kit.FX_DART, vc, -f * 12.0, 1005.0],
		[0.8, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		peak = maxi(peak, int(_count()[0]))
		await s.call("wait", 0.06)
		await _snap("lh10_net_%d" % shot)
		shot += 1
	# 木偶自己的倒流花河 / 风墙（FX_REWIND / FX_WALL 在真联机里找到的就是它）
	if body != null:
		body.call("rewind_fx", 1.5)
		body.call("wall_fx", 1.5)
	await s.call("wait", 0.2)
	await _snap("lh10_net_river")
	Look.set_half_aw(vh, true)
	await s.call("wait", 0.3)
	await _snap("lh10_net_aw")
	Look.set_form(vh, false, true)
	var trail_off: bool = body != null and is_instance_valid(body) and body.call("end_marker_pos") == Vector3.INF
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.4)
	var left: Array = _count()
	var gone := vh.get_node_or_null("LhBody") == null and vh.get_node_or_null("LhBody_out") == null
	vh.queue_free()
	_say("lh10 远端 %s：木偶外形 %s · 轨迹开关 %s · 远端画面 %d 条（同时最多 %d 片镖）· 3 秒后剩 镖 %d / 花瓣群 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and trail_off and peak >= 5 and int(left[0]) == 0 and int(left[1]) == 0 and gone), str(body_ok), str(trail_off), seq.size(), peak, left[0], left[1], str(gone)])
	s.call("flush")
