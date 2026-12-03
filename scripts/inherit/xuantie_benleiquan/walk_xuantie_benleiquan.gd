extends RefCounted
## 上古传承「玄铁奔雷拳」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=xb3_look,xb3_charge,xb3_e,xb3_z,xb3_q,xb3_3c,xb3_r,xb3_chain,xb3_aw,xb3_end,xb3_net --touch
## 试剑台、面前三个木桩（中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米；地上的木桩能直接挪位置 = 能被顶着走）。
## 每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_xb3_<条>_<n>.jpg。伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = 单位 × 熟练倍率（觉醒再 ×1.3）。
## 断言量的是机制本身：雷劲怎么攒 / 散 / 泄、满雷版换招并清零、Z 只打贴地的、冲锋（蓄力档速度 / 转向上限 / 顶着走 / 撞墙停 / 犁沟 / 镜头）、
## R 落点锁死 + 预警、串联（冲锋攒劲 → M1 → 满雷 E）、觉醒三连 / 雷环 / 战车拐向下一个、终结收尾、远端画面不报错且节点清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/xuantie_benleiquan/kit_xuantie_benleiquan.gd")
const Look := preload("res://scripts/inherit/xuantie_benleiquan/look_xuantie_benleiquan.gd")
const XbBody := preload("res://scripts/inherit/xuantie_benleiquan/xb_body.gd")
const ID := "xuantie_benleiquan"
const TAGS := ["xb3_look", "xb3_charge", "xb3_e", "xb3_z", "xb3_q", "xb3_3c", "xb3_r", "xb3_chain", "xb3_aw", "xb3_end", "xb3_net"]
const AWK := 1.3
const FOLDER := "xuantie_benleiquan"
const REUSED := ["xuantie_benleiquan", "rb_ghost", "zp_ring", "fj_bolt"]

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


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("xb3_look"):
		await _look()
	if only.has("xb3_charge"):
		await _charge()
	if only.has("xb3_e"):
		await _e()
	if only.has("xb3_z"):
		await _z()
	if only.has("xb3_q"):
		await _q()
	if only.has("xb3_3c"):
		await _3c()
	if only.has("xb3_r"):
		await _r()
	if only.has("xb3_chain"):
		await _chain()
	if only.has("xb3_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("xb3_end"):
		await _finisher()
	if only.has("xb3_net"):
		await _net()
	s.call("flush")
	_say("xb3 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "XuantieBenleiquanKit"
	if not ok:
		_say("xb3 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


## 招放完、kit 里没有在跑的东西了（突进 / 踏 / 雷域 / 雷环 / 蓄力 / 冲锋 / 收尾重砸 / 天雷 / 终结 / 三连排队），空战闲着
func _busy() -> bool:
	var air = player.get("air")
	if int(air.state) != int(air.A.IDLE):
		return true
	for k in ["_e", "_z", "_brace", "_rush", "_slam_q", "_r", "_fin"]:
		var v: Variant = kit.get(k)
		if v is Dictionary and not (v as Dictionary).is_empty():
			return true
	for k2 in ["_fields", "_arings"]:
		var a: Variant = kit.get(k2)
		if a is Array and not (a as Array).is_empty():
			return true
	return bool(kit.get("_ae_q"))


## 量结果前按状态等（不按死时间）：低于 30 帧时战斗时间按 1/30 秒一帧封顶推进（Combat.cdt / MAX_DT），
## 12 帧时招式在真实时间里慢到 0.4 倍 —— 写死的「等 0.5 秒」量的时候第三拳还没打出去（网页探针上的毛病）。最多等 limit 秒
func _settle(limit := 6.0) -> void:
	var t := 0.0
	while t < limit and _busy():
		await s.call("wait", 0.05)
		t += 0.05
	await s.call("wait", 0.1)


## 站位按三根木桩的「家」摆，不按镜头：tsb_show._park 是沿「这一刻镜头朝向」往后退 dist 米 ——
## 上一条把镜头转到侧面的木桩上、低帧率下镜头还没转回来，人就站歪了（20 帧时离侧边木桩 0.8 米，觉醒 Z / E 满雷的跳雷都跟着变）。
## 木桩一字排开：中间那根往前 1.5 米的左右各一根 → 「前」= 两侧中点减中间
func _repark(dist: float) -> void:
	var h0: Vector3 = _d(0).get("home")
	var h1: Vector3 = _d(1).get("home")
	var h2: Vector3 = _d(2).get("home")
	var fw := (h0 + h2) * 0.5 - h1
	fw.y = 0.0
	if fw.length() < 0.5:
		return
	fw = fw.normalized()
	var yaw := atan2(-fw.x, -fw.z)
	player.set("global_position", h1 - fw * dist + Vector3(0.0, 0.6, 0.0))
	player.set("velocity", Vector3.ZERO)
	player.call("face_now", yaw)
	s.set("_yaw0", yaw)
	var cam = player.get("cam")
	cam.snap(yaw, cam.PITCH_DEFAULT, cam.zoom)


## 每条开头：木桩回满、冷却清、雷劲清，站到中间木桩前 dist 米；等人在空战里、闲着
func _begin(aw: bool, dist: float, charge := 0.0) -> bool:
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
	_repark(dist)
	await s.call("wait", 0.35)
	var t := 0.0
	var air = player.get("air")
	while t < 1.2 and (int(player.get("st")) != int(Player.St.AIR) or int(air.state) != int(air.A.IDLE)):
		await s.call("wait", 0.05)
		t += 0.05
	kit.call("set_charge", charge)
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


func _shots(tag: String, n: int, gap: float, k0 := 0) -> void:
	for k in n:
		await _snap("%s_%d" % [tag, k0 + k])
		await s.call("wait", gap)


## 等 kit 记下 key（判定那一下才写的计数），然后连拍：前面 pre 张（等的时候每 0.08 秒一张）、判定后 post 张
func _shots_hit(tag: String, key: String, pre: int, post: int, gap := 0.05, limit := 1.6) -> void:
	var t := 0.0
	var k := 0
	while t < limit and not (kit.get("stat") as Dictionary).has(key):
		if k < pre:
			await _snap("%s_%d" % [tag, k])
			k += 1
		await s.call("wait", 0.08)
		t += 0.08
	await _shots(tag, post, gap, maxi(k, pre))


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
	var body := XbBody.of(hero)
	var fists := 0
	if body != null:
		for f: Array in (body.get("_fists") as Array):
			if is_instance_valid(f[0]) and (f[0] as Node3D).visible:
				fists += 1
	var segs := (body.get("_segs") as Array).size() if body != null else 0
	await _shots("xb3_look_0", 2, 0.2)
	kit.call("set_charge", 60.0)
	await s.call("wait", 0.15)
	var lit60 := int(body.get("lit_n")) if body != null else -1
	await _snap("xb3_look_60")
	kit.call("set_charge", 100.0)
	await s.call("wait", 0.5)
	var lit100 := int(body.get("lit_n")) if body != null else -1
	var form := (int(kit.call("net_bits")) & (1 << 17)) != 0
	var arcs := int(body.get("arcs_n")) if body != null else 0
	await _shots("xb3_look_full", 3, 0.18)
	# 侧面看一眼（雷纹在背后、拳甲在手上）
	player.get("cam").call("snap", float(player.get("cam").get("yaw")) + 1.4, -0.2, float(player.get("cam").get("zoom")))
	await s.call("wait", 0.3)
	await _snap("xb3_look_side")
	kit.call("set_charge", 0.0)
	await s.call("wait", 0.1)
	var lit0 := int(body.get("lit_n")) if body != null else -1
	_say("xb3 外形 %s：拳甲虚影 %d 只（应 2）· 雷纹 %d 截（应 5）· 雷劲 0 / 60 / 100 亮 %d / %d / %d 截（应 0 / 3 / 5）· 满雷第 17 位 %s · 拳上电弧 %d 道" % [
			_pf(body != null and fists == 2 and segs == 5 and lit0 == 0 and lit60 == 3 and lit100 == 5 and form and arcs >= 2), fists, segs, lit0, lit60, lit100, str(form), arcs])
	s.call("flush")


# ---------- 雷劲怎么攒 / 散 / 泄 ----------

func _charge() -> void:
	if not await _begin(false, 8.0):
		return
	player.get("air").set("target", null)
	var p0: Vector3 = player.get("global_position")
	var c0 := float(kit.get("charge"))
	Input.action_press("move_left")
	await s.call("wait", 2.6)
	Input.action_release("move_left")
	await s.call("wait", 0.1)
	var went := Vector2(p0.x, p0.z).distance_to(Vector2((player.get("global_position") as Vector3).x, (player.get("global_position") as Vector3).z))
	var c1 := float(kit.get("charge"))
	var run_ok := c1 - c0 >= went * 0.6 and c1 - c0 <= went * 1.25 + 4.0
	_say("xb3 雷劲·跑 %s：飞了 %.1f 米 → 雷劲 +%.1f（应约等于米数）" % [_pf(run_ok and went > 15.0), went, c1 - c0])
	await _snap("xb3_charge_run")
	# M1 打中三下
	s.call("_reset")
	s.call("_park", 2.5)
	await s.call("wait", 0.3)
	kit.call("set_charge", 0.0)
	var air = player.get("air")
	for k in 3:
		air.call("press_attack")
		await s.call("wait", 0.32)
	await s.call("wait", 0.3)
	await _settle()
	var hits := _stat("m1_hits")
	var c2 := float(kit.get("charge"))
	_say("xb3 雷劲·拳 %s：M1 打中 %d 下 → 雷劲 %.1f（应 ≥ %d）" % [_pf(hits >= 3 and c2 >= 24.0), int(hits), c2, 24])
	# 站着 5 秒散
	await _air_idle()
	kit.call("set_charge", 60.0)
	player.set("velocity", Vector3.ZERO)
	await s.call("wait", 5.0)
	var c3 := float(kit.get("charge"))
	_say("xb3 雷劲·散 %s：站 5 秒 60 → %.1f（应 −20 左右）" % [_pf(c3 >= 36.0 and c3 <= 46.0), c3])
	# 挨打泄
	kit.call("set_charge", 60.0)
	kit.call("hurt_hook", null, {})
	var c4 := float(kit.get("charge"))
	_say("xb3 雷劲·泄 %s：挨一下 60 → %.1f（应 50）" % [_pf(absf(c4 - 50.0) < 0.5), c4])
	s.call("flush")


# ---------- E 奔雷拳 ----------

func _e() -> void:
	if not await _begin(false, 8.0):
		return
	var before := _u(1)
	var ok := await _press(0)
	await _shots_hit("xb3_e", "e_dash", 3, 5)
	await s.call("wait", 0.5)
	await _settle()
	var got := _u(1) - before
	var want := float(Kit.E_U) * _dk()
	var dash := _stat("e_dash")
	_say("xb3 E %s：突进 %.1f 米（应 ≤ 6、≥ 4）· 中间木桩 %.2f 单位（应 %.2f）" % [_pf(ok and dash >= 4.0 and dash <= 6.4 and _near(got, want)), dash, got, want])
	# 满雷：雷崩拳 —— 拳 0.8 + 雷柱 0.25（同一个人）+ 跳雷到旁边木桩 0.25，雷劲清零
	if not await _begin(false, 4.0, 100.0):
		return
	var b0 := _u(1)
	var all0 := _u_all()
	ok = await _press(0)
	await _shots_hit("xb3_efull", "e_dash", 2, 6, 0.05)
	await s.call("wait", 0.5)
	await _settle()
	var g1 := _u(1) - b0
	var side := _u_all() - all0 - g1
	var w1 := (float(Kit.E_U) + float(Kit.E_BOLT_U)) * _dk()
	var w2 := float(Kit.E_JUMP_U) * _dk()
	var ch := float(kit.get("charge"))
	_say("xb3 E 满雷 %s：中间 %.2f（应 %.2f）· 跳雷到旁边 %.2f（应 %.2f）· 雷柱命中 %d · 跳雷 %d · 雷劲剩 %.0f（应 0）" % [
			_pf(ok and _near(g1, w1) and _near(side, w2, 0.3) and _stat("bolt_hits") >= 1 and _stat("jump_hits") == 1 and ch < 1.0), g1, w1, side, w2,
			int(_stat("bolt_hits")), int(_stat("jump_hits")), ch])
	s.call("flush")


# ---------- Z 雷鸣踏 ----------

func _z() -> void:
	if not await _begin(false, 3.0):
		return
	var b0 := _u(1)
	var ok := await _press(1)
	await _shots_hit("xb3_z", "z_hits", 3, 5, 0.06)
	await s.call("wait", 0.5)
	await _settle()
	var got := _u(1) - b0
	var want := float(Kit.Z_U) * _dk()
	_say("xb3 Z %s：贴地的中间木桩 %.2f（应 %.2f）" % [_pf(ok and _near(got, want)), got, want])
	# 离地 4.5 米的木桩：踏不着
	if not await _begin(false, 3.0):
		return
	var d1 := _d(1)
	d1.global_position = d1.global_position + Vector3.UP * 4.5
	var b1 := _u(1)
	ok = await _press(1)
	await s.call("wait", 0.8)
	await _settle()
	var got_hi := _u(1) - b1
	_say("xb3 Z 离地 %s：浮空 4.5 米的木桩 %.2f（应 0）· 判成太高 %d" % [_pf(ok and got_hi < 0.01 and _stat("z_high") >= 1), got_hi, int(_stat("z_high"))])
	# 满雷：雷域 2 秒，每 0.5 秒 0.1、最多 3 下
	if not await _begin(false, 3.0, 100.0):
		return
	var b2 := _u(1)
	ok = await _press(1)
	await _shots_hit("xb3_zfield", "z_hits", 1, 6, 0.3)
	await s.call("wait", 0.6)
	await _settle()
	var got2 := _u(1) - b2
	var want2 := (float(Kit.Z_U) + 3.0 * float(Kit.ZF_U)) * _dk()
	_say("xb3 Z 满雷 %s：中间 %.2f（应 %.2f = 0.6 + 雷域 3 × 0.1）· 雷域跳 %d 下 · 雷劲剩 %.0f" % [
			_pf(ok and _near(got2, want2) and _stat("field_ticks") >= 3 and float(kit.get("charge")) < 1.0), got2, want2, int(_stat("field_ticks")), float(kit.get("charge"))])
	s.call("flush")


# ---------- Q 奔雷冲锋 ----------

## 按住 Q hold 秒再松；返回冲锋真的开没开
func _hold_q(hold: float) -> bool:
	if not await _press(2):
		return false
	await s.call("wait", hold)
	kit.call("release", 2)
	var t := 0.0
	while t < 0.8 and not bool(kit.call("rushing")):
		await s.call("wait", 0.02)
		t += 0.02
	return bool(kit.call("rushing"))


func _q() -> void:
	if not await _begin(false, 9.0):
		return
	var b0 := _u(1)
	var c0 := float(kit.get("charge"))
	if not await _press(2):
		_say("xb3 Q FAIL 没蓄上")
		all_ok = false
		_fail += 1
		return
	await s.call("wait", 0.4)
	await _snap("xb3_q_brace0")
	var fov_b := float((player.get("cam").get("req") as Dictionary)["fov"])
	await s.call("wait", 0.5)
	await _snap("xb3_q_brace1")
	await s.call("wait", 0.45)      # 按满 1.2 秒（到点自己冲出去）
	kit.call("release", 2)
	var t := 0.0
	while t < 0.5 and not bool(kit.call("rushing")):
		await s.call("wait", 0.02)
		t += 0.02
	var spd := _stat("rush_spd")
	await _shots("xb3_q_rush", 6, 0.08)
	var fov_r := float((player.get("cam").get("req") as Dictionary)["fov"])
	t = 0.0
	while t < 3.0 and bool(kit.call("rushing")):
		await s.call("wait", 0.05)
		t += 0.05
	await _shots("xb3_q_slam", 4, 0.07)
	await s.call("wait", 0.6)
	await _settle()
	var got := _u(1) - b0
	var want := (float(Kit.Q_HIT_U) + float(Kit.Q_SLAM_U)) * _dk()
	var moved := _stat("pin_moved")
	var gain := float(kit.get("charge")) - c0
	_say("xb3 Q %s：蓄 1.2 秒冲 %.0f 米/秒（应 %.0f）· 顶着木桩走 %.1f 米（应 ≥ 6）· 木桩 %.2f（应 %.2f = 撞 0.35 + 砸 0.35）· 雷劲 +%.0f · 犁沟 %d 段 · 镜头 fov 蓄 %.1f / 冲 %.1f" % [
			_pf(_near(spd, float(Kit.Q_SPD1), 0.05) and moved >= 6.0 and _near(got, want) and gain >= 30.0 and _stat("rush_trench") >= 1 and fov_b < -1.0 and fov_r > 8.0),
			spd, float(Kit.Q_SPD1), moved, got, want, gain, int(_stat("rush_trench")), fov_b, fov_r])
	var ks: Dictionary = kit.get("stat")
	var why := {}
	for k2 in ["rush_wall", "rush_wall_slam", "rush_bounce", "rush_blocked", "pin_slip", "pin_push", "rush_fade", "rush_slam", "slam_hits", "slam_forced", "rush_hits", "rush_dur", "rush_dist"]:
		if ks.has(k2):
			why[k2] = ks[k2]
	_say("xb3 Q 计数：%s · 起冲离地 %.2f" % [str(why), _stat("rush_alt0")])
	s.call("flush")


## 3C：转向上限、撞墙停、短蓄的档位、急停
func _3c() -> void:
	# 1) 往右打满摇杆：每秒最多拐 70°
	if not await _begin(false, 9.0):
		return
	player.get("air").set("target", null)
	var ok := await _hold_q(0.4)
	Input.action_press("move_right")
	var f0: Vector3 = (kit.call("rush_info") as Dictionary).get("dir", Vector3.FORWARD)
	var k0 := float(kit.get("_clock"))
	await s.call("wait", 0.5)
	var f1: Vector3 = (kit.call("rush_info") as Dictionary).get("dir", f0)
	var el := float(kit.get("_clock")) - k0      # 真等了多久（低帧率下「等 0.5 秒」会多等一帧：30 帧时 0.533 秒 → 70°/秒 拐 37.3°）
	await _snap("xb3_3c_turn")
	Input.action_release("move_right")
	var turned := rad_to_deg(Vector2(f0.x, f0.z).angle_to(Vector2(f1.x, f1.z)))
	var tmax := _stat("rush_turn_max")
	var spd := _stat("rush_spd")
	var t := 0.0
	while t < 2.0 and bool(kit.call("rushing")):
		await s.call("wait", 0.05)
		t += 0.05
	var tcap := float(Kit.Q_TURN) * el * 1.03 + 0.5
	_say("xb3 3C 转向 %s：短蓄冲 %.0f 米/秒（应 %.0f）· %.2f 秒拐了 %.1f°（应 ≤ %.1f = 70°/秒 × 实际秒数）· 最快 %.0f°/秒（应 ≤ 72）" % [
			_pf(ok and _near(spd, float(Kit.Q_SPD0), 0.05) and absf(turned) > 10.0 and absf(turned) <= tcap and tmax <= 72.0), spd, float(Kit.Q_SPD0), el, absf(turned), tcap, tmax])
	# 2) 撞墙：侧面立一堵墙，冲过去 —— 撞上就停、重砸
	if not await _begin(false, 9.0):
		return
	var cam: Node = player.get("cam")
	var f: Vector3 = cam.call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var p0: Vector3 = player.get("global_position")
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.0, 6.0, 8.0)
	cs.shape = bs
	wall.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bs.size
	mi.mesh = bm
	wall.add_child(mi)
	_d(1).get_parent().add_child(wall)
	var wp := p0 - side * 12.0 + Vector3.UP * 2.0
	wall.global_transform = Transform3D(Basis.looking_at(side, Vector3.UP), wp)
	var air = player.get("air")
	air.set("target", null)
	player.call("face_now", atan2(side.x, side.z))
	air.set("face_yaw", atan2(side.x, side.z))
	air.set("has_face", true)
	cam.call("snap", atan2(side.x, side.z), -0.15, float(cam.get("zoom")))
	await s.call("wait", 0.25)
	ok = await _hold_q(0.9)
	t = 0.0
	while t < 2.5 and bool(kit.call("rushing")):
		await s.call("wait", 0.03)
		t += 0.03
	await _shots("xb3_3c_wall", 4, 0.08)
	var hit_wall := _stat("rush_wall") >= 1.0
	var stop_at := Vector2(p0.x, p0.z).distance_to(Vector2((player.get("global_position") as Vector3).x, (player.get("global_position") as Vector3).z))
	_say("xb3 3C 撞墙 %s：撞墙 %s · 停在起点 %.1f 米（墙在 12 米）· 重砸 %d" % [_pf(ok and hit_wall and stop_at < 12.5 and _stat("rush_wall_slam") >= 1), str(hit_wall), stop_at, int(_stat("rush_wall_slam"))])
	wall.queue_free()
	# 3) 冲锋中再按 Q = 急停重砸
	if not await _begin(false, 12.0):
		return
	player.get("air").set("target", null)
	ok = await _hold_q(0.6)
	await s.call("wait", 0.25)
	kit.call("press", 2)
	await s.call("wait", 0.05)
	var stopped := not bool(kit.call("rushing"))
	await s.call("wait", 0.5)
	await _settle()
	_say("xb3 3C 急停 %s：再按 Q 冲锋停下 %s · 重砸 %d · 拖尾 %s" % [_pf(ok and stopped and _stat("rush_slam") >= 1), str(stopped), int(_stat("rush_slam")), str(_stat("rush") >= 1)])
	s.call("flush")


# ---------- R 天雷贯顶 ----------

func _r() -> void:
	if not await _begin(false, 9.0):
		return
	var b0 := _u(1)
	var t0 := Time.get_ticks_msec() * 0.001
	var ok := await _press(3)
	var g: Vector3 = (kit.get("stat") as Dictionary).get("r_g", Vector3.INF)
	var dg := Vector2(g.x - _d(1).global_position.x, g.z - _d(1).global_position.z).length() if g != Vector3.INF else 99.0
	await _shots_hit("xb3_r", "r_hits", 8, 4, 0.06)
	await s.call("wait", 0.5)
	await _settle()
	var got := _u(1) - b0
	var want := float(Kit.R_U) * _dk()
	var lead := _stat("r_hit_t") - _stat("r_t0")
	_say("xb3 R %s：落点锁在木桩脚下（差 %.1f 米）· 预警到砸落 %.2f 秒（应 ≥ 0.75）· 木桩 %.2f（应 %.2f）" % [_pf(ok and dg < 1.0 and lead >= 0.7 and _near(got, want)), dg, lead, got, want])
	t0 = t0
	# 满雷：九天雷殛 —— 先劈天雷 0.3，再砸 0.9
	if not await _begin(false, 9.0, 100.0):
		return
	var b1 := _u(1)
	ok = await _press(3)
	await _shots_hit("xb3_rfull", "r_hits", 8, 4, 0.06)
	await s.call("wait", 0.5)
	await _settle()
	var got2 := _u(1) - b1
	var want2 := (float(Kit.R_U) + float(Kit.R_SKY_U)) * _dk()
	_say("xb3 R 满雷 %s：木桩 %.2f（应 %.2f）· 天雷命中 %d · 满雷用掉 %d（蹬起来那一路又攒回 %.0f）" % [_pf(ok and _near(got2, want2) and _stat("r_sky_hits") >= 1 and _stat("full_used") >= 1), got2, want2, int(_stat("r_sky_hits")), int(_stat("full_used")), float(kit.get("charge"))])
	s.call("flush")


# ---------- 串联：冲锋攒劲 → M1 → 满雷 E ----------

func _chain() -> void:
	if not await _begin(false, 9.0):
		return
	var ok := await _hold_q(1.2)
	var t := 0.0
	while t < 3.0 and bool(kit.call("rushing")):
		await s.call("wait", 0.05)
		t += 0.05
	await _air_idle()
	var after_q := float(kit.get("charge"))
	s.call("_reset")
	s.call("_park", 2.5)
	await s.call("wait", 0.25)
	var air = player.get("air")
	var n := 0
	while n < 6 and float(kit.get("charge")) < 99.9:
		air.call("press_attack")
		await s.call("wait", 0.3)
		n += 1
	await _air_idle()
	var full_ok := bool(kit.call("full"))
	await _snap("xb3_chain_full")
	s.call("_reset")
	s.call("_park", 4.0)
	await s.call("wait", 0.2)
	var b0 := _u(1)
	var used0 := _stat("full_used")
	var ok2 := await _press(0)
	await _shots("xb3_chain_e", 4, 0.07)
	await s.call("wait", 0.6)
	await _settle()
	var got := _u(1) - b0
	var want := (float(Kit.E_U) + float(Kit.E_BOLT_U)) * _dk()
	_say("xb3 串联 %s：冲锋后雷劲 %.0f（应 ≥ 50）→ M1 %d 下满雷 %s → 雷崩拳 %.2f（应 %.2f）· 满雷用掉 %d 次" % [
			_pf(ok and ok2 and after_q >= 50.0 and full_ok and _near(got, want) and _stat("full_used") > used0), after_q, n, str(full_ok), got, want, int(_stat("full_used") - used0)])
	s.call("flush")


# ---------- 觉醒 ----------

func _ae() -> void:
	if not await _begin(true, 9.0):
		return
	kit.call("set_charge", 0.0)
	var b0 := _u(1)
	var all0 := _u_all()
	var ok := await _press(0)
	await _shots("xb3_ae_1", 3, 0.08)
	await s.call("wait", 0.1)
	kit.call("press", 0)
	await _shots("xb3_ae_2", 3, 0.08)
	await s.call("wait", 0.1)
	kit.call("press", 0)
	await _shots("xb3_ae_3", 5, 0.07)
	await s.call("wait", 0.8)
	await _settle()
	var got := _u(1) - b0
	var want := (3.0 * float(Kit.AE_U) + float(Kit.E_BOLT_U)) * _dk() * AWK
	var n := int(_stat("ae_punch"))
	var ks: Dictionary = kit.get("stat")
	var dd: Variant = _d(1).call("aim_point")
	_say("xb3 觉醒 E 计数：e_hits %d · 补齐 %d · 拉回 %d · 最后突进 %.1f · 木桩离我 %.1f 米" % [int(ks.get("e_hits", 0)), int(ks.get("e_catch_up", 0)), int(ks.get("e_pull_back", 0)),
			float(ks.get("e_dash", 0.0)), (dd as Vector3).distance_to(player.get("global_position") as Vector3)])
	_say("xb3 觉醒 E %s：雷神三连出了 %d 下（应 3）· 第三下雷柱 %d · 中间木桩 %.2f（应 %.2f）· 合计 %.2f" % [
			_pf(ok and n == 3 and _stat("bolt_hits") >= 1 and _near(got, want, 0.2)), n, int(_stat("bolt_hits")), got, want, _u_all() - all0])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 3.0):
		return
	# 浮空木桩离地 2.2 米：中心正好卡在「贴地」的线上（3.2），两边的木桩一会儿算贴地一会儿不算 —— 这一条把三根都放到贴地的高度
	for i in 3:
		var di := _d(i)
		var gp: Vector3 = di.global_position
		di.global_position = Vector3(gp.x, float(kit.call("floor_y", gp)) + 0.6, gp.z)
	await s.call("wait", 0.1)
	var all0 := _u_all()
	var m0 := _u(1)
	var pre := []
	var u0 := []
	var pg := player.get("global_position") as Vector3
	for i in 3:
		var di2 := _d(i)
		var c2: Vector3 = di2.call("aim_point")
		pre.append("%.1f米/高%.1f" % [Vector2(c2.x - pg.x, c2.z - pg.z).length(), c2.y - float(kit.call("floor_y", c2))])
		u0.append(_u(i))
	var ok := await _press(1)
	var pre2 := []
	pg = player.get("global_position") as Vector3
	for i in 3:
		var c3: Vector3 = _d(i).call("aim_point")
		pre2.append("%.1f米/高%.1f" % [Vector2(c3.x - pg.x, c3.z - pg.z).length(), c3.y - float(kit.call("floor_y", c3))])
	await _shots("xb3_az", 6, 0.08)
	await s.call("wait", 0.6)
	await _settle()
	var got3 := []
	for i in 3:
		got3.append("%.2f" % (_u(i) - float(u0[i])))
	_say("xb3 觉醒 Z 摆位：放前 %s · 出手时 %s · 各挨 %s" % [str(pre), str(pre2), str(got3)])
	var mid := _u(1) - m0
	var hits := int(_stat("az_hits"))
	var cap := 2.0 * float(Kit.AZ_U) * _dk() * AWK
	_say("xb3 觉醒 Z %s：三道雷环打了 %d 下（三根木桩，应 ≥ 3；各环 %d / %d / %d）· 中间 %.2f（一人最多两环 = %.2f）· 合计 %.2f" % [
			_pf(ok and hits >= 3 and mid <= cap + 0.05 and mid >= float(Kit.AZ_U) * _dk() * AWK * 0.85), hits, int(_stat("az_ring0")), int(_stat("az_ring1")), int(_stat("az_ring2")),
			mid, cap, _u_all() - all0])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 9.0):
		return
	var all0 := _u_all()
	var ok := await _hold_q(0.5)
	await _shots("xb3_aq", 6, 0.1)
	var t := 0.0
	while t < 3.5 and bool(kit.call("rushing")):
		await s.call("wait", 0.05)
		t += 0.05
	await s.call("wait", 0.4)
	await _settle()
	var sl := int(_stat("aq_slams"))
	var rt := int(_stat("aq_retarget"))
	_say("xb3 觉醒 Q %s：雷霆战车重砸 %d 次（应 ≥ 2）· 撞完拐向下一个 %d 次（应 ≥ 1）· 合计 %.2f 单位" % [_pf(ok and sl >= 2 and rt >= 1), sl, rt, _u_all() - all0])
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
	while bool(fr.get("active")) and t < 10.0:      # 低帧率下战斗时间按 1/30 秒一帧封顶推进（Combat.cdt），终结整段在真实时间里会拉长
		top = maxf(top, float(player.get("global_position").y) - float(kit.call("floor_y", player.get("global_position"))))
		if k < 14 and fmod(t, 0.22) < 0.06:
			await _snap("xb3_end_%d" % k)
			k += 1
		await s.call("wait", 0.05)
		t += 0.05
	var got := _u(1) - b0
	var want := float(Kit.FIN_U) * _dk() * AWK
	_say("xb3 终结 %s：冲到离地 %.1f 米（应 ≥ 25）· 木桩 %.2f（应 %.2f）· %.1f 秒后传承收掉 %s" % [
			_pf(ok and top >= 25.0 and _near(got, want) and not bool(fr.get("active"))), top, got, want, t, str(not bool(fr.get("active")))])
	s.call("flush")


# ---------- 远端 ----------

func _mine(n: Node, depth := 0) -> bool:
	var sc: Variant = n.get_script()
	if sc is Script and str((sc as Script).resource_path).contains(FOLDER):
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


## 数场上的画面节点，但先把本机主角的雷拳外形藏 0.25 秒：它站着也每 0.4 秒冒一道 0.12 秒的小电弧（xb_body._tick_sparks），
## 量的那一刻刚好有一道活着就多算 1（20 帧时三遍挂两遍）—— 这一条只量远端画面放没放干净
func _count_quiet() -> int:
	var hv: Variant = player.get("hero")
	var vis0 := true
	if hv is Node3D:
		vis0 = (hv as Node3D).visible
		(hv as Node3D).visible = false
	await s.call("wait", 0.25)
	var n := _count_nodes()
	if hv is Node3D and is_instance_valid(hv):
		(hv as Node3D).visible = vis0
	return n


func _count_nodes() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		if not (c as Node).is_queued_for_deletion() and _mine(c):
			n += 1
	return n


func _net() -> void:
	if not await _begin(false, 8.0):
		return
	# 上一条（终结）还有排着队的画面没出来（低帧率下晚出现、被算到这一条头上）：等场上画面清空再记底数，最多等 5 秒
	var tw := 0.0
	while tw < 5.0 and _count_nodes() > 0:
		await s.call("wait", 0.1)
		tw += 0.1
	var base := await _count_quiet()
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
	var body := XbBody.of(vh)
	var body_ok := body != null and (body.get("_segs") as Array).size() == 5
	await _snap("xb3_net_look")
	Look.set_form(vh, true, false)
	await s.call("wait", 0.5)
	var form_ok := body != null and bool(body.get("full")) and int(body.get("lit_n")) == 5
	await _snap("xb3_net_form")
	Look.set_form(vh, false, false)
	await s.call("wait", 0.1)
	var unform_ok := body != null and not bool(body.get("full"))
	var vc := vh.global_position + Vector3.UP * 1.0
	var g := Vector3(c.x, gy, c.z)
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_DASH, vc, f * 6.0, 0.0],
		[0.0, Kit.FX_PUNCH, vc + f * 6.0, f, 1.0],
		[0.1, Kit.FX_BOLT_LINE, vc + f * 6.0, f * 14.0, 0.0],
		[0.1, Kit.FX_JUMP, c, side * 4.0, 0.0],
		[0.3, Kit.FX_ZWARN, g + side * 3.0, Vector3.UP, 5.0],
		[0.3, Kit.FX_STOMP, g + side * 3.0, Vector3.UP, 5.0 + 500.0],
		[0.0, Kit.FX_FIELD, g + side * 3.0, Vector3.UP, 7.0],
		[0.4, Kit.FX_BRACE, vc, f, 0.0],
		[0.6, Kit.FX_RUSH, vc, f, 12.0 + 500.0],
		[0.3, Kit.FX_SCAR, g, f * 6.0, 0.0],
		[0.3, Kit.FX_RUSH_END, vc, f, 1.0],
		[0.0, Kit.FX_SLAM, vc + f * 1.5, f, 32.0 + 500.0],
		[0.4, Kit.FX_R_WARN, g - side * 3.0, Vector3.UP, 45.0 + 500.0],
		[0.4, Kit.FX_SKYBOLT, g - side * 3.0, Vector3.UP, 0.0],
		[0.2, Kit.FX_RLAND, g - side * 3.0, Vector3.UP, 45.0 + 500.0],
		[0.4, Kit.FX_AWK, vc, Vector3.UP, 8.0],
		[0.3, Kit.FX_ARING, g, Vector3.UP, 8.0],
		[0.3, Kit.FX_FIN_UP, vc, Vector3.UP, 20.0],
		[0.3, Kit.FX_FIN_WARN, g + f * 6.0, Vector3.UP, 6.0],
		[1.0, Kit.FX_FIN_DOWN, g + f * 6.0, Vector3.UP, 6.0],
		[0.3, Kit.FX_PUNCH, vc, f, 1001.0],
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
		if int(e[1]) in [Kit.FX_BOLT_LINE, Kit.FX_STOMP, Kit.FX_RUSH, Kit.FX_SLAM, Kit.FX_RLAND, Kit.FX_FIN_DOWN, Kit.FX_FIN_WARN]:
			await s.call("wait", 0.08)
			await _snap("xb3_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	await s.call("wait", 0.4)
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.2)
	var left := await _count_quiet() - base
	if left > 0:
		var names := []
		for c9 in Vfx.root.get_children():
			if not (c9 as Node).is_queued_for_deletion() and _mine(c9):
				var sc: Variant = (c9 as Node).get_script()
				names.append("%s(%s)" % [(c9 as Node).name, (sc as Script).resource_path.get_file() if sc is Script else (c9 as Node).get_class()])
		_say("xb3 远端 剩下的：%s" % str(names))
	var gone := XbBody.of(vh) == null
	holder.queue_free()
	_say("xb3 远端 %s：木偶外形 %s · 满雷第 17 位 %s / 收回 %s · 远端画面 %d 种 %d 条放完（同时最多 %d 个节点）· 3 秒后剩 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and form_ok and unform_ok and kinds.size() >= 20 and peak >= 3 and left <= 0 and gone), str(body_ok), str(form_ok), str(unform_ok), kinds.size(), seq.size(), peak, left, str(gone)])
	s.call("flush")
