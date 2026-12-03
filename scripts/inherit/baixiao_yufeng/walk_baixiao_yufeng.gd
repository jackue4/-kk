extends RefCounted
## 上古传承「白枭驭风」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=by2_look,by2_e,by2_z,by2_q,by2_3c,by2_r,by2_chain,by2_aw,by2_end,by2_net --touch
## 试剑台、面前三个木桩（中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米；地上的木桩）。高度靠把人往上挪 dy 米摆出来（空战里没有重力）。
## 每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_by2_<条>_<n>.jpg。伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = 单位 × 熟练倍率（觉醒再 ×1.3）。
## 断言量的是机制本身：势（高度）真的加伤害 / 砸地、E 自己蹿高、枭影提前出、锁猎镜头往下看、风柱螺旋上升 + 托人、R 低势先蹿高、
## 串联（风柱托高 → R 满势）、觉醒三扇 / 群枭 / 天风柱、终结收尾、远端画面不报错且节点清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/baixiao_yufeng/kit_baixiao_yufeng.gd")
const Look := preload("res://scripts/inherit/baixiao_yufeng/look_baixiao_yufeng.gd")
const ByBody := preload("res://scripts/inherit/baixiao_yufeng/by_body.gd")
const ID := "baixiao_yufeng"
const TAGS := ["by2_look", "by2_e", "by2_z", "by2_q", "by2_3c", "by2_r", "by2_chain", "by2_aw", "by2_end", "by2_net"]
const AWK := 1.3
const FOLDER := "baixiao_yufeng"
const REUSED := ["baixiao_yufeng", "rb_ghost", "zp_ring", "blade_wave", "xp_wind"]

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


func _stat(k: String) -> float:
	return float((kit.get("stat") as Dictionary).get(k, 0))


func _snap(tag: String) -> void:
	await s.call("snap", tag)


func _near(got: float, want: float, tol := 0.15) -> bool:
	return absf(got - want) <= maxf(want * tol, 0.03)


func _shots(tag: String, n: int, gap: float, k0 := 0) -> void:
	for k in n:
		await _snap("%s_%d" % [tag, k0 + k])
		await s.call("wait", gap)


func _shots_hit(tag: String, key: String, pre: int, post: int, gap := 0.05, limit := 2.0) -> void:
	var t := 0.0
	var k := 0
	while t < limit and not (kit.get("stat") as Dictionary).has(key):
		if k < pre:
			await _snap("%s_%d" % [tag, k])
			k += 1
		await s.call("wait", 0.08)
		t += 0.08
	await _shots(tag, post, gap, maxi(k, pre))


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("by2_look"):
		await _look()
	if only.has("by2_e"):
		await _e()
	if only.has("by2_z"):
		await _z()
	if only.has("by2_q"):
		await _q()
	if only.has("by2_3c"):
		await _3c()
	if only.has("by2_r"):
		await _r()
	if only.has("by2_chain"):
		await _chain()
	if only.has("by2_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("by2_end"):
		await _finisher()
	if only.has("by2_net"):
		await _net()
	s.call("flush")
	_say("by2 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "BaixiaoYufengKit"
	if not ok:
		_say("by2 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


## 每条开头：木桩回满、冷却清，站到中间木桩前 dist 米、再往上挪 dy 米；等人在空战里、闲着
func _begin(aw: bool, dist: float, dy := 0.0) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	var air0 = player.get("air")
	if not aw and float(air0.get("awake_t")) > 0.0:
		air0.set("awake_t", 0.001)      # 上一条（可能是别的传承的走查）留下的觉醒：这一条要平时版
		await s.call("wait", 0.45)
		await _keep(false)
	kit.call("_clear_all")
	s.call("_reset")
	(kit.get("stat") as Dictionary).clear()
	s.call("_park", dist)
	if dy != 0.0:
		player.set("global_position", (player.get("global_position") as Vector3) + Vector3.UP * dy)
		var cam: Node = player.get("cam")
		cam.call("snap", float(cam.get("yaw")), -0.3, float(cam.get("zoom")))
	await s.call("wait", 0.35)
	var t := 0.0
	var air = player.get("air")
	while t < 1.2 and (int(player.get("st")) != int(Player.St.AIR) or int(air.state) != int(air.A.IDLE)):
		await s.call("wait", 0.05)
		t += 0.05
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


func _air_idle(limit := 2.5) -> void:
	var t := 0.0
	var air = player.get("air")
	while t < limit and int(air.state) != int(air.A.IDLE):
		await s.call("wait", 0.05)
		t += 0.05


# ---------- 外形 ----------

func _look() -> void:
	if not await _begin(false, 6.0):
		return
	var hero: Node3D = player.get("hero")
	var body := ByBody.of(hero)
	var fn := int(body.get("feathers_n")) if body != null else 0
	await _shots("by2_look", 2, 0.25)
	var air = player.get("air")
	air.call("kit_move", "by2_eat", null, false, false)      # 张翼的姿势（看翼展）
	await s.call("wait", 0.32)
	await _snap("by2_look_spread")
	var span := 0.0
	if body != null:
		span = (body.call("tip", true) as Vector3).distance_to(body.call("tip", false) as Vector3)
	body.call("set_form", true)
	await s.call("wait", 0.4)
	await _snap("by2_look_form")
	body.call("set_form", false)
	player.get("cam").call("snap", float(player.get("cam").get("yaw")) + 1.4, -0.2, float(player.get("cam").get("zoom")))
	await s.call("wait", 0.3)
	await _snap("by2_look_side")
	_say("by2 外形 %s：羽 %d 片（两翼各 5 + 耳羽 2 = 12）· 张翼时翼尖相距 %.1f 米（应 ≥ 2.2）" % [_pf(body != null and fn == 12 and span >= 2.2), fn, span])
	s.call("flush")


# ---------- E 风翼 ----------

func _e() -> void:
	if not await _begin(false, 7.0):
		return
	var d1 := _d(1)
	var b0 := _u(1)
	var y0 := float((player.get("global_position") as Vector3).y)
	var ok := await _press(0)
	await _shots_hit("by2_e", "gust_hits", 3, 5, 0.06)
	await s.call("wait", 0.6)
	var got := _u(1) - b0
	var want := float(Kit.E_U) * _dk()
	var rise := float((player.get("global_position") as Vector3).y) - y0
	_say("by2 E %s：7 米外木桩 %.2f（应 %.2f）· 自己升高 %.1f 米（应 4.5~5.5）" % [_pf(ok and _near(got, want) and rise >= 4.3 and rise <= 5.7), got, want, rise])
	d1 = d1
	s.call("flush")


# ---------- Z 枭袭 ----------

func _z() -> void:
	# 同高：平扑，势 0
	if not await _begin(false, 12.0):
		return
	var b0 := _u(1)
	var ok := await _press(1)
	await _shots_hit("by2_z_lo", "dive_hit_t", 3, 4, 0.06)
	await s.call("wait", 0.6)
	var got := _u(1) - b0
	var want := float(Kit.Z_U0) * _dk()
	_say("by2 Z 低势 %s：同高平扑 %.2f（应 %.2f）· 势 %.2f" % [_pf(ok and _near(got, want) and _stat("dive_shi") < 0.05), got, want, _stat("dive_shi")])
	# 高 15 米：满势、砸地；比目标高 6 米以上 = 锁猎（按住），松手扑
	if not await _begin(false, 10.0, 15.0):
		return
	var b1 := _u(1)
	ok = await _press(1)
	await s.call("wait", 0.35)
	var hunting := bool(kit.call("hunting"))
	await _snap("by2_z_hunt_0")
	await s.call("wait", 0.3)
	var pitch := float((player.get("cam").get("req") as Dictionary)["pitch"])
	await _snap("by2_z_hunt_1")
	var t0 := Time.get_ticks_msec() * 0.001
	kit.call("release", 1)
	await _shots_hit("by2_z_hi", "dive_hit_t", 4, 5, 0.06)
	await s.call("wait", 0.6)
	var got2 := _u(1) - b1
	var want2 := (float(Kit.Z_U0) + float(Kit.Z_U1)) * _dk()
	var lead := _stat("dive_hit_t") - _stat("dive_t0")
	_say("by2 Z 高势 %s：锁猎 %s（镜头俯视 %.2f，应 ≈ −0.55）· 高 15 米扑 %.2f（应 %.2f）· 势 %.2f · 枭影提前 %.2f 秒（应 ≥ 0.4）" % [
			_pf(ok and hunting and pitch < -0.4 and _near(got2, want2) and _stat("dive_shi") > 0.9 and lead >= 0.4), str(hunting), pitch, got2, want2, _stat("dive_shi"), lead])
	t0 = t0
	s.call("flush")


# ---------- Q 升风柱 ----------

func _q() -> void:
	if not await _begin(false, 7.0):
		return
	var y0 := float((player.get("global_position") as Vector3).y)
	var b0 := _u(1)
	# 风柱立在木桩脚下（按住 Q 摇杆往前推）—— 先在木桩脚下立一根，木桩被托一次
	Input.action_press("move_forward")
	var ok := await _press(2)
	Input.action_release("move_forward")
	await _shots("by2_q", 4, 0.15)
	await s.call("wait", 0.8)
	var lift := _u(1) - b0
	_say("by2 Q 托人 %s：木桩脚下立柱 → 木桩 %.2f（应 %.2f，一次）· 托起 %d 次" % [_pf(ok and _near(lift, float(Kit.Q_U) * _dk(), 0.2) and _stat("col_lifts") >= 1), lift, float(Kit.Q_U) * _dk(), int(_stat("col_lifts"))])
	# 自己脚下立柱：螺旋上升
	if not await _begin(false, 9.0):
		return
	y0 = float((player.get("global_position") as Vector3).y)
	ok = await _press(2)
	await _shots("by2_q_up", 6, 0.15)
	await s.call("wait", 0.6)
	var rise := float((player.get("global_position") as Vector3).y) - y0
	var sr := _stat("spiral_rise")
	var sdt := _stat("spiral_dt")
	_say("by2 Q 螺旋 %s：进柱螺旋上升 %.1f 米 / %.2f 秒（应 ≥ 12 米、约 0.8 秒）· 总升高 %.1f" % [_pf(ok and sr >= 12.0 and sdt <= 1.2 and _stat("spiral") >= 1), sr, sdt, rise])
	s.call("flush")


## 3C：锁猎（镜头 pitch / 盘旋）、扑空收爪（attack_locked）、螺旋里横推出柱
func _3c() -> void:
	if not await _begin(false, 10.0, 12.0):
		return
	var p0: Vector3 = player.get("global_position")
	var ok := await _press(1)
	await s.call("wait", 1.0)
	var p1: Vector3 = player.get("global_position")
	var orbit := Vector2(p1.x - p0.x, p1.z - p0.z).length()
	var req: Dictionary = (player.get("cam").get("req") as Dictionary).duplicate()      # 复制一份：镜头那份之后会慢慢回位
	var form := (int(kit.call("net_bits")) & (1 << 17)) != 0
	await _snap("by2_3c_hunt")
	var auto := false
	var t := 0.0
	while t < 1.5 and bool(kit.call("hunting")):
		await s.call("wait", 0.05)
		t += 0.05
	auto = not bool(kit.call("hunting"))
	await _air_idle()
	_say("by2 3C 锁猎 %s：盘旋 1 秒挪了 %.1f 米（绕猎物）· pitch %.2f height %.1f dist %.2f · 第 17 位 %s · 2 秒自动扑 %s" % [
			_pf(ok and orbit > 0.8 and float(req["pitch"]) < -0.4 and float(req["height"]) > 1.5 and form and auto), orbit, float(req["pitch"]), float(req["height"]), float(req["dist"]), str(form), str(auto)])
	# 扑空：起扑后猎物横挪 5 米（落点只修正 2 米）→ 扑到地上收爪 0.5 秒（attack_locked）
	if not await _begin(false, 12.0):
		return
	var cam: Node = player.get("cam")
	var f: Vector3 = cam.call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	ok = await _press(1)
	await s.call("wait", 0.12)
	_d(1).global_position = _d(1).global_position + side * 5.0
	var locked := false
	t = 0.0
	while t < 1.2:
		if bool(kit.call("attack_locked")):
			locked = true
		await s.call("wait", 0.03)
		t += 0.03
	for i in 3:
		_d(i).set("alive", true)
	_say("by2 3C 扑空 %s：出手 %s · 没扑到人 → 收爪锁 %s · 扑空计数 %d · 扑到的 [%s]" % [_pf(ok and locked and _stat("dive_whiff") >= 1), str(ok), str(locked), int(_stat("dive_whiff")),
			str((kit.get("stat") as Dictionary).get("dive_hit_names", ""))])
	s.call("flush")


# ---------- R 枭神扑 ----------

func _r() -> void:
	# 满势：高 15 米
	if not await _begin(false, 10.0, 15.0):
		return
	var b0 := _u(1)
	var ok := await _press(3)
	await _shots_hit("by2_r_hi", "r_hit_t", 8, 5, 0.06)
	await s.call("wait", 0.6)
	var got := _u(1) - b0
	var want := (float(Kit.R_U0) + float(Kit.R_U1)) * _dk()
	_say("by2 R 满势 %s：木桩 %.2f（应 %.2f）· 势 %.2f · 砸进地里（势 ≥ 0.8）" % [_pf(ok and _near(got, want) and _stat("r_shi") >= 0.8), got, want, _stat("r_shi")])
	# 低势：同高 —— 先自动蹿高 8 米再扑
	if not await _begin(false, 10.0):
		return
	var b1 := _u(1)
	ok = await _press(3)
	await _shots_hit("by2_r_lo", "r_hit_t", 8, 4, 0.06)
	await s.call("wait", 0.6)
	var got2 := _u(1) - b1
	var s2 := _stat("r_shi")
	var want2 := (float(Kit.R_U0) + float(Kit.R_U1) * s2) * _dk()
	var lead := _stat("r_hit_t") - _stat("r_t0")
	_say("by2 R 低势 %s：先蹿高 %s · 扑时势 %.2f · 木桩 %.2f（应 %.2f）· 起手到砸 %.2f 秒（应 ≈ 1.3）" % [
			_pf(ok and _stat("r_low") >= 1 and _near(got2, want2) and lead > 1.0), str(_stat("r_low") >= 1), s2, got2, want2, lead])
	s.call("flush")


# ---------- 串联：风柱托高 → R 满势 ----------

func _chain() -> void:
	if not await _begin(false, 12.0):
		return
	var b0 := _u(1)
	var ok := await _press(2)
	var t := 0.0
	while t < 1.6 and (_stat("spiral") < 1 or not (kit.get("_spiral") as Dictionary).is_empty()):
		await s.call("wait", 0.05)
		t += 0.05
	await s.call("wait", 0.15)
	await _snap("by2_chain_top")
	var ok2 := await _press(3)
	await _shots_hit("by2_chain_r", "r_hit_t", 6, 4, 0.06)
	await s.call("wait", 0.6)
	var got := _u(1) - b0
	_say("by2 串联 %s：风柱托高 → R：势 %.2f（应 ≥ 0.8）· 木桩 %.2f（应 ≥ %.2f）" % [_pf(ok and ok2 and _stat("r_shi") >= 0.8 and got >= 1.0 * _dk() * 0.95), _stat("r_shi"), got, 1.0 * _dk()])
	s.call("flush")


# ---------- 觉醒 ----------

func _ae() -> void:
	if not await _begin(true, 7.0):
		return
	var y0 := float((player.get("global_position") as Vector3).y)
	var b0 := _u(1)
	var ok := await _press(0)
	await _shots("by2_ae", 7, 0.1)
	await s.call("wait", 0.6)
	var got := _u(1) - b0
	var rise := float((player.get("global_position") as Vector3).y) - y0
	var want := 3.0 * float(Kit.AE_U) * _dk() * AWK
	# 第三扇时人已经蹿到 8 米高、离 7 米外的木桩超过风刃射程 10 米 —— 打中两扇就对（三扇都中要贴近放）
	_say("by2 觉醒 E %s：三扇命中 %d 下 · 中间木桩 %.2f（两扇 %.2f ~ 三扇 %.2f）· 共升高 %.1f 米（应 ≥ 11）" % [
			_pf(ok and got >= want * 2.0 / 3.0 * 0.9 and got <= want * 1.05 and rise >= 10.5), int(_stat("gust_hits")), got, want * 2.0 / 3.0, want, rise])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 8.0, 6.0):
		return
	var a0 := _u_all()
	var ok := await _press(1)
	await _shots("by2_az", 7, 0.1)
	await s.call("wait", 0.8)
	var owls := int(_stat("az_owls"))
	var hit_n := 0
	for i in 3:
		if _u(i) > 0.01:
			hit_n += 1
	_say("by2 觉醒 Z %s：群枭 %d 只扑完（应 3）· 三根木桩各挨 %d 根（应 3）· 合计 %.2f" % [_pf(ok and owls == 3 and hit_n == 3), owls, hit_n, _u_all() - a0])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 6.0):
		return
	Input.action_press("move_forward")
	var ok := await _press(2)
	Input.action_release("move_forward")
	await _shots("by2_aq", 5, 0.4)
	await s.call("wait", 3.0)
	var ticks := int(_stat("col_ticks"))
	var mid := _u(1)
	var cap := float(Kit.AQ_CAP) * float(Kit.AQ_U) * _dk() * AWK
	_say("by2 觉醒 Q %s：天风柱风刃跳了 %d 下 · 中间木桩 %.2f（≤ %.2f = 6 下封顶）" % [_pf(ok and ticks >= 6 and mid <= cap + 0.05 and mid >= cap * 0.5), ticks, mid, cap])
	s.call("flush")


# ---------- 终结 ----------

func _finisher() -> void:
	if not await _begin(true, 9.0):
		return
	var b0 := _u(1)
	var ok := await _press(3)
	var fr: Node = player.get("fruit")
	var top := 0.0
	var t := 0.0
	var k := 0
	while bool(fr.get("active")) and t < 5.0:
		top = maxf(top, float(player.get("global_position").y) - float(kit.call("floor_y", player.get("global_position"))))
		if k < 14 and fmod(t, 0.22) < 0.06:
			await _snap("by2_end_%d" % k)
			k += 1
		await s.call("wait", 0.05)
		t += 0.05
	var got := _u(1) - b0
	var want := float(Kit.FIN_U) * _dk() * AWK
	_say("by2 终结 %s：升到离地 %.1f 米（应 ≥ 25）· 木桩 %.2f（应 %.2f）· 传承收掉 %s" % [
			_pf(ok and top >= 25.0 and _near(got, want) and not bool(fr.get("active"))), top, got, want, str(not bool(fr.get("active")))])
	s.call("flush")


# ---------- 远端 ----------

func _mine(n: Node, depth := 0) -> bool:
	var sc: Variant = n.get_script()
	if sc is Script:
		var sp := str((sc as Script).resource_path)
		if sp.contains(FOLDER) or sp.contains("xp_wind"):
			return true
	if n is GeometryInstance3D:
		var m: Variant = (n as GeometryInstance3D).material_override
		if m is ShaderMaterial:
			var sm := m as ShaderMaterial
			var paths: Array = [str(sm.shader.resource_path) if sm.shader != null else ""]
			if sm.next_pass is ShaderMaterial and (sm.next_pass as ShaderMaterial).shader != null:
				paths.append(str((sm.next_pass as ShaderMaterial).shader.resource_path))
			for pth: String in paths:
				for key: String in REUSED:
					if pth.contains(key):
						return true
	if depth < 3:
		for c in n.get_children():
			if _mine(c, depth + 1):
				return true
	return false


func _count_nodes() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		if not (c as Node).is_queued_for_deletion() and _mine(c):
			n += 1
	return n


func _net() -> void:
	if not await _begin(false, 8.0):
		return
	await s.call("wait", 0.5)
	var base := _count_nodes()
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var holder := Node3D.new()
	_d(1).get_parent().add_child(holder)
	holder.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	holder.add_child(vh)
	Look.attach_half(vh, false)
	await s.call("wait", 0.6)
	var body := ByBody.of(vh)
	var body_ok := body != null and int(body.get("feathers_n")) == 12
	await _snap("by2_net_look")
	Look.set_form(vh, true, false)
	await s.call("wait", 0.5)
	var form_ok := body != null and bool(body.get("form"))
	await _snap("by2_net_form")
	Look.set_form(vh, false, false)
	await s.call("wait", 0.1)
	var unform_ok := body != null and not bool(body.get("form"))
	var vc := vh.global_position + Vector3.UP * 1.0
	var g := Vector3(c.x, gy, c.z)
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_GUST, vc, f, 0.0],
		[0.3, Kit.FX_SHADOW, g, f, 22.0 + 400.0],
		[0.0, Kit.FX_DIVE, vc + Vector3.UP * 6.0, f * 6.0 - Vector3.UP * 6.0, 35.0],
		[0.4, Kit.FX_SLAM, g, f, 22.0 + 500.0],
		[0.3, Kit.FX_COLUMN, g + side * 4.0, Vector3(4.0, 16.0, 2.0), 0.0],
		[0.3, Kit.FX_LIFT, c, Vector3.UP, 0.0],
		[0.3, Kit.FX_EYE, c + Vector3.UP * 1.9, Vector3.UP, 80.0],
		[0.0, Kit.FX_DIVE, vc, f * 6.0, 35.0 + 5000.0],
		[0.4, Kit.FX_DIVE_END, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_AWK, vc, Vector3.UP, 8.0],
		[0.3, Kit.FX_OWL, vc + Vector3.UP * 2.0, f * 8.0, 0.4],
		[0.3, Kit.FX_FIN_RISE, g - side * 4.0, Vector3.UP, 20.0],
		[0.6, Kit.FX_FIN_SLAM, g + f * 4.0, Vector3.UP, 6.0],
		[0.3, Kit.FX_GUST, vc, f, 1000.0],
		[0.3, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	var kinds := {}
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		kinds[int(e[1])] = true
		peak = maxi(peak, _count_nodes())
		if int(e[1]) in [Kit.FX_GUST, Kit.FX_SHADOW, Kit.FX_SLAM, Kit.FX_COLUMN, Kit.FX_OWL, Kit.FX_FIN_SLAM, Kit.FX_EYE]:
			await s.call("wait", 0.1)
			await _snap("by2_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	await s.call("wait", 0.4)
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.5)
	var left := _count_nodes() - base
	var gone := ByBody.of(vh) == null
	holder.queue_free()
	_say("by2 远端 %s：木偶外形 %s · 第 17 位张翼 %s / 收回 %s · 远端画面 %d 种 %d 条放完（同时最多 %d 个节点）· 3.5 秒后剩 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and form_ok and unform_ok and kinds.size() >= 14 and peak >= 3 and left <= 0 and gone), str(body_ok), str(form_ok), str(unform_ok), kinds.size(), seq.size(), peak, left, str(gone)])
	s.call("flush")
