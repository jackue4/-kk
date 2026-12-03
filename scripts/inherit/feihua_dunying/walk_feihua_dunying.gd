extends RefCounted
## 上古传承「飞花遁影」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=fd37_look,fd37_e,fd37_z,fd37_q,fd37_r,fd37_3c,fd37_chain,fd37_aw,fd37_end,fd37_net --touch
## 试剑台、面前三个木桩（中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米）。每条打一行 PASS / FAIL + 量到的数；
## 连拍存 _shots/preview/tsb_yujian_fd37_<条>_<n>.jpg。伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = kit 的单位 × 熟练倍率（觉醒招再 ×1.3）。
## 断言量的是机制本身：照招（花影那边也放了、多掉 0.3）、留花影冲出去 / 换位（位置对调）、野怪改追花影、出窍（身子不动、花影跑远、E 从花影放、再按 Q 遁过去）、
## 镜头交给花影再交回来（取景中心离谁多远）、闪 = 回神不扣次数、花茧受伤 ×1.5、两处花雨 + 每人封顶、终结收尾、远端花影位置流不报错且清零。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/feihua_dunying/kit_feihua_dunying.gd")
const Look := preload("res://scripts/inherit/feihua_dunying/look_feihua_dunying.gd")
const Remote := preload("res://scripts/remote_player.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "feihua_dunying"
const TAGS := ["fd37_look", "fd37_e", "fd37_z", "fd37_q", "fd37_r", "fd37_3c", "fd37_chain", "fd37_aw", "fd37_end", "fd37_net"]
const AWK := 1.3
const FB := 1 << 17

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


func _bits() -> int:
	return int(player.get("fruit").call("net_bits"))


func _fwd() -> Vector3:
	return player.get("cam").call("flat_forward")


func _side() -> Vector3:
	return _fwd().cross(Vector3.UP).normalized()


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("fd37_look"):
		await _look()
	if only.has("fd37_e"):
		await _e()
	if only.has("fd37_z"):
		await _z()
	if only.has("fd37_q"):
		await _q()
	if only.has("fd37_r"):
		await _r()
	if only.has("fd37_3c"):
		await _c3()
	if only.has("fd37_chain"):
		await _chain()
	if only.has("fd37_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("fd37_end"):
		await _finisher()
	if only.has("fd37_net"):
		await _net()
	Input.action_release("move_forward")
	s.call("flush")
	_say("fd37 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "FeihuaDunyingKit"
	if not ok:
		_say("fd37 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


func _begin(aw: bool, dist: float) -> bool:
	Input.action_release("move_forward")
	var air0 = player.get("air")
	if not aw and float(air0.get("awake_t")) > 0.0:
		# 前面别的传承的觉醒条目没收（单跑 bd16_aw,fd37_q 时踩到：不觉醒的 Q 放成了觉醒的双生）
		air0.set("awake_t", 0.001)
		await s.call("wait", 0.4)
	s.call("_reset")
	if not await _keep(aw):
		return false
	s.call("_reset")
	kit.call("fd_reset")
	_face_row()
	(kit.get("stat") as Dictionary).clear()
	s.call("_park", dist)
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


func _wait_stat(k: String, n: int, limit: float) -> float:
	var t := 0.0
	while _stat(k) < n and t < limit:
		await s.call("wait", 0.05)
		t += 0.05
	return t


func _wait_idle(limit := 2.0) -> void:
	var t := 0.0
	var air = player.get("air")
	while t < limit and int(air.state) != int(air.A.IDLE):
		await s.call("wait", 0.05)
		t += 0.05


func _clone() -> Node3D:
	var cs: Array = kit.call("clones")
	return cs[0] if not cs.is_empty() else null


func _spawn_at(feet: Vector3, face: Vector3, life := 6.0, aw := false) -> Node3D:
	return kit.call("_spawn_clone", feet, face, life, aw)


func _pivot() -> Vector3:
	return player.get("cam").get("_rq_piv")


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 6.0):
		return
	await s.call("wait", 0.4)
	var b := (player.get("hero") as Node3D).get_node_or_null("FdBody")
	var parts := int(b.call("parts_n")) if b != null else 0
	var g0 := int(b.get("ghosts")) if b != null else 0
	var d0 := int(b.get("drifts")) if b != null else 0
	for k in 8:
		(player as Node3D).global_position += _side() * 0.5
		await s.call("wait", 0.1)
	await _snap("fd37_look_0")
	var g1 := (int(b.get("ghosts")) if b != null else 0) - g0
	var d1 := (int(b.get("drifts")) if b != null else 0) - d0
	var tw := (b.get("_twig") as Node3D).global_basis.get_scale().y if b != null else 0.0
	var line_k := float((player.get("hero") as Node).get("_aw_k"))
	_say("fd37 外形 %s：部件 %d（枝 + 四朵花 + 花茧 + 腰间一圈梨花）· 背上梨枝长 %.2f 米（应 ≈ 1.1）· 走 4 米留墨影 %d 道（应 ≥ 2）· 袖口飞花 %d 片（应 ≥ 4）· 胭脂描边 %.2f（应 ≥ 0.4）" % [
			_pf(parts >= 11 and tw > 0.9 and g1 >= 2 and d1 >= 4 and line_k >= 0.4), parts, tw, g1, d1, line_k])
	s.call("flush")


# ---------- E 飞花刃：本体 + 花影照招 ----------

func _e() -> void:
	if not await _begin(false, 4.0):
		return
	var b0 := _u(1)
	await _press(0)
	await s.call("wait", 0.1)
	await _snap("fd37_e_0")
	await _wait_idle()
	var got0 := _u(1) - b0
	# 有花影：摆在中间木桩左前方 2.3 米（它最近的敌人就是中间那根）
	if not await _begin(false, 4.0):
		return
	var mid: Vector3 = _d(1).get("home")
	var cl := _spawn_at(mid - _side() * 1.8 - _fwd() * 1.5, _side(), 6.0)
	await s.call("wait", 0.2)
	var m0 := int(kit.get("mirror_n"))
	var b1 := _u(1)
	await _press(0)
	await s.call("wait", 0.1)
	await _snap("fd37_e_1")
	await s.call("wait", 0.1)
	await _snap("fd37_e_2")
	await _wait_idle()
	var got1 := _u(1) - b1
	var m1 := int(kit.get("mirror_n")) - m0
	var w0 := Kit.E_U * _dk()
	var w1 := (Kit.E_U + Kit.E_U * Kit.MIRROR_K) * _dk()
	_say("fd37 E %s：没花影 %.2f 单位（应 %.2f）· 有花影 照招 %d 次、%.2f 单位（应 %.2f）· 花影还在 %s" % [
			_pf(got0 >= w0 * 0.85 and got0 <= w0 * 1.2 and m1 == 1 and got1 >= w1 * 0.88 and got1 <= w1 * 1.2 and is_instance_valid(cl)),
			got0, w0, m1, got1, w1, str(is_instance_valid(cl))])
	s.call("flush")


# ---------- Z 遁影：留花影冲出去 → 换位；野怪改追花影 ----------

func _mob_stub(at: Vector3) -> Node3D:
	var gs := GDScript.new()
	gs.source_code = "extends Node3D\nvar decoy: Node3D = null\nvar puppet := false\nfunc is_alive() -> bool:\n\treturn true\nfunc center() -> Vector3:\n\treturn global_position + Vector3.UP\n"
	gs.reload()
	var m: Node3D = gs.new()
	m.name = "FdMobStub"
	_d(1).get_parent().add_child(m)
	m.global_position = at
	return m


func _z() -> void:
	if not await _begin(false, 13.0):
		return
	var p0 := (player as Node3D).global_position
	# 一只假野怪：站在起点后面 5 米（离留下的花影比离冲出去的我近）
	var mob := _mob_stub(p0 - _fwd() * 5.0)
	mob.add_to_group("enemies")
	# 锁定前面那排的中间木桩：统一索敌挑「最近的」，身后 5 米这只假野怪比 13 米外的木桩近，不锁的话遁影会朝它冲
	# （兼容渲染器那轮实测冲了 3 米 = 5 − 2；桌面档那轮碰巧挑了木桩）
	player.get("cam").set("lock", _d(1))
	await _press(1)
	await s.call("wait", 0.05)
	await _snap("fd37_z_0")
	await _wait_idle()
	await _snap("fd37_z_1")
	var cl := _clone()
	var p1 := (player as Node3D).global_position
	var left_d := cl.global_position.distance_to(p0) if cl != null else 99.0
	var moved := Vector2(p1.x - p0.x, p1.z - p0.z).length()
	var lured: bool = cl != null and mob.get("decoy") == cl
	player.get("cam").set("lock", null)
	mob.queue_free()
	_say("fd37 Z 留影 %s：花影留在起点 %.2f 米内（应 ≤ 0.3）· 人冲出 %.1f 米（应 ≥ 8）· 野怪改追花影 %s" % [
			_pf(cl != null and left_d < 0.35 and moved >= 8.0 and lured), left_d, moved, str(lured)])
	# 换位
	(kit.get("cds") as Array)[1] = 0.0
	var me0 := (player as Node3D).global_position
	var cl0 := cl.global_position if cl != null else Vector3.ZERO
	await _press(1)
	await s.call("wait", 0.05)
	await _snap("fd37_z_2")
	await s.call("wait", 0.15)
	await _snap("fd37_z_3")
	var me1 := (player as Node3D).global_position
	var cl1 := cl.global_position if cl != null and is_instance_valid(cl) else Vector3.INF
	var e1 := Vector2(me1.x - cl0.x, me1.z - cl0.z).length()
	var e2 := Vector2(cl1.x - me0.x, cl1.z - me0.z).length() if cl1 != Vector3.INF else 99.0
	_say("fd37 Z 换位 %s：我到了花影原处（差 %.2f 米）· 花影到了我原处（差 %.2f 米）· 换位 %d（应 ≤ 0.5）" % [_pf(e1 < 0.5 and e2 < 0.5 and _stat("swap") == 1), e1, e2, _stat("swap")])
	s.call("flush")


# ---------- Q 出窍：身子不动、花影跑、E 从花影放、再按 Q 遁过去 ----------

func _q() -> void:
	if not await _begin(false, 16.0):
		return
	var b0 := (player as Node3D).global_position
	await _press(2)
	await s.call("wait", 0.25)
	var cl := _clone()
	var c0 := cl.global_position if cl != null else Vector3.ZERO
	Input.action_press("move_forward")
	for k in 4:
		await s.call("wait", 0.2)
		if k == 1:
			await _snap("fd37_q_0")
	Input.action_release("move_forward")
	await s.call("wait", 0.15)
	await _snap("fd37_q_1")
	var body_mv := (player as Node3D).global_position.distance_to(b0)
	var cl_mv := cl.global_position.distance_to(c0) if cl != null and is_instance_valid(cl) else 0.0
	var poss := bool(kit.call("possessing"))
	var cocoon := (int(_bits()) & FB) != 0
	var before := _u(1)
	await _press(0)
	await s.call("wait", 0.15)
	await _snap("fd37_q_2")
	await s.call("wait", 0.2)
	var got := _u(1) - before
	var want := Kit.E_U * _dk()
	var cp := cl.global_position if cl != null and is_instance_valid(cl) else Vector3.INF
	kit.call("press", 2)
	await s.call("wait", 0.1)
	await _snap("fd37_q_3")
	var swp := (player as Node3D).global_position.distance_to(cp) if cp != Vector3.INF else 99.0
	_say("fd37 Q %s：出窍中 %s · 花茧位 %s · 推摇杆 0.8 秒 身子动了 %.2f 米（应 < 0.1）花影跑了 %.1f 米（应 ≥ 8）· 花影放 E 中间木桩 %.2f 单位（应 %.2f，全额）· 再按 Q 身子到花影处 差 %.2f 米 · 出窍收 %s" % [
			_pf(poss and cocoon and body_mv < 0.1 and cl_mv >= 8.0 and got >= want * 0.85 and got <= want * 1.25 and swp < 0.6 and not bool(kit.call("possessing"))),
			str(poss), str(cocoon), body_mv, cl_mv, got, want, swp, str(not bool(kit.call("possessing")))])
	s.call("flush")


# ---------- R 落花如雨：两处 + 每人封顶 ----------

func _r() -> void:
	if not await _begin(false, 3.0):
		return
	var left: Vector3 = _d(0).get("home")
	_spawn_at(left - _fwd() * 2.0, _fwd(), 6.0)
	await s.call("wait", 0.2)
	var b := [_u(0), _u(1), _u(2)]
	await _press(3)
	await s.call("wait", 0.25)
	await _snap("fd37_r_0")
	await _wait_stat("rain_hit", 1, 1.0)
	await s.call("wait", 0.05)
	await _snap("fd37_r_1")
	await s.call("wait", 0.2)
	await _snap("fd37_r_2")
	var dm := _u(1) - float(b[1])
	var dl := _u(0) - float(b[0])
	var w := Kit.R_U * _dk()
	var cap := Kit.R_CAP * _dk()
	_say("fd37 R %s：中间木桩（我这处）%.2f · 左木桩（花影那处）%.2f（各应 ≥ %.2f、≤ %.2f 封顶）· 照招 %d" % [
			_pf(dm >= w * 0.85 and dl >= w * 0.85 and dm <= cap * 1.05 and dl <= cap * 1.05 and _stat("mirror") >= 1), dm, dl, w, cap, _stat("mirror")])
	s.call("flush")


# ---------- 3C：镜头交给花影 / 交回来；闪 = 回神不扣次数；花茧受伤 ×1.5；触屏改字；指身子的箭头 ----------

func _c3() -> void:
	if not await _begin(false, 16.0):
		return
	var tc: Node = s.get("touch") if s.get("touch") != null else null
	await _press(2)
	Input.action_press("move_forward")
	await s.call("wait", 0.8)
	Input.action_release("move_forward")
	await s.call("wait", 0.5)
	var cl := _clone()
	var piv := _pivot()
	var dcl := piv.distance_to(cl.call("center")) if cl != null else 99.0
	var dbody := piv.distance_to(player.call("center"))
	var fk := float(player.get("cam").get("req_follow_k"))
	var dash_txt := str(kit.call("btn_text", "dash"))
	var q_txt := str(kit.call("touch_text", 2))
	var arrow := bool(kit.call("arrow_shown"))
	var al: Label = kit.get("_arrow")
	var vs: Vector2 = player.get_viewport().get_visible_rect().size
	var apos := al.position if al != null else Vector2(-999, -999)
	arrow = arrow and apos.x >= vs.x * 0.15 and apos.y >= vs.y * 0.12 and apos.x <= vs.x * 0.7 and apos.y <= vs.y * 0.74      # 在安全区里（不被修为条 / 摇杆 / 技能键盖住）
	await _snap("fd37_3c_0")
	_say("fd37 3C 镜头跟花影 %s：取景中心离花影 %.2f 米（应 ≤ 1.5）离身子 %.1f 米（应 ≥ 5）follow_k %.2f · 触屏「闪」写「%s」Q 写「%s」· 指身子的箭头 %s（「%s」在 %s，屏幕 %s）" % [
			_pf(dcl <= 1.5 and dbody >= 5.0 and fk > 0.9 and dash_txt == "回" and q_txt == "遁" and arrow), dcl, dbody, fk, dash_txt, q_txt, str(arrow),
			al.text if al != null else "-", str(apos), str(vs)])
	# 闪 = 回神（不扣闪现次数），镜头平滑回到身子
	player.set("_blink_cd", 0.0)
	player.set("dash_n", 2.0)
	var ok := bool(player.call("blink"))
	var dn := float(player.get("dash_n"))
	await s.call("wait", 0.1)
	var mid_k := float(player.get("cam").get("req_follow_k"))
	await _snap("fd37_3c_1")
	await s.call("wait", 0.6)
	var piv2 := _pivot()
	var back := piv2.distance_to(player.call("center"))
	var decoy_left := cl != null and is_instance_valid(cl) and bool(cl.call("is_alive"))
	await _snap("fd37_3c_2")
	_say("fd37 3C 回神 %s：闪现被接管 %s · 闪现次数 %.1f（应 2.0）· 0.1 秒时 follow_k %.2f（平滑，不跳 0）· 0.7 秒后取景中心离身子 %.2f 米（应 ≤ 1.5）· 花影留下当诱饵 %s" % [
			_pf(ok and absf(dn - 2.0) < 0.01 and mid_k > 0.2 and mid_k < 0.95 and back <= 1.5 and decoy_left and _stat("poss_blink") == 1), str(ok), dn, mid_k, back, str(decoy_left)])
	# 花茧受伤 ×1.5：先量一下平时挨一下掉多少，再出窍挨同样一下
	var melee: Node = player.get("melee")
	var air: Node = player.get("air")
	await _wait_idle(1.0)
	melee.set("hp", 100.0)
	air.call("receive_attack", _d(0), {"dmg": 6.0, "dir": Vector3.FORWARD, "kb": 1.0, "heavy": false, "contact": player.call("center")})
	var drop0 := 100.0 - float(melee.get("hp"))
	await s.call("wait", 0.9)
	await _wait_idle(1.0)
	kit.call("fd_reset")
	await _press(2)
	await s.call("wait", 0.3)
	melee.set("hp", 100.0)
	air.call("receive_attack", _d(0), {"dmg": 6.0, "dir": Vector3.FORWARD, "kb": 1.0, "heavy": false, "contact": player.call("center")})
	var drop1 := 100.0 - float(melee.get("hp"))
	await s.call("wait", 0.05)
	var forced := not bool(kit.call("possessing")) and _stat("poss_hurt") == 1
	melee.set("hp", 100.0)
	_say("fd37 3C 花茧 %s：平时挨一下掉 %.2f · 出窍时掉 %.2f（应 ×%.1f = %.2f）· 强制回神 %s" % [
			_pf(drop0 > 0.1 and absf(drop1 - drop0 * Kit.COCOON_K) < drop0 * 0.12 and forced), drop0, drop1, Kit.COCOON_K, drop0 * Kit.COCOON_K, str(forced)])
	s.call("flush")


# ---------- 串联：Z 留影冲进去 → E 两处夹击 → Z 换回去 → R 两处花雨 ----------

func _chain() -> void:
	if not await _begin(false, 8.0):
		return
	var before := _u(1)
	await _press(1)
	await _wait_idle()
	await _press(0)
	await s.call("wait", 0.1)
	await _snap("fd37_chain_0")
	await _wait_idle()
	var after_e := _u(1) - before
	(kit.get("cds") as Array)[1] = 0.0      # 实战里被追了几秒再换位：遁影冷却 7 秒，走查里直接清掉
	await _press(1)
	await s.call("wait", 0.1)
	await _snap("fd37_chain_1")
	await _wait_idle()
	await _press(3)
	await _wait_stat("rain_hit", 1, 1.2)
	await s.call("wait", 0.1)
	await _snap("fd37_chain_2")
	var got := _u(1) - before
	var want := (Kit.E_U + Kit.E_U * Kit.MIRROR_K + Kit.R_U) * _dk()
	_say("fd37 串联 %s：Z 冲进去后 E 夹击 %.2f（应 ≥ %.2f）· 换位 %d · 花雨 %d · 合计 %.2f 单位（应 ≥ %.2f）" % [
			_pf(after_e >= (Kit.E_U + Kit.E_U * Kit.MIRROR_K) * _dk() * 0.88 and _stat("swap") == 1 and got >= want * 0.9), after_e,
			(Kit.E_U + Kit.E_U * Kit.MIRROR_K) * _dk(), _stat("swap"), _stat("rain"), got, want * 0.9])
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 4.0):
		return
	var before := _u(1)
	await _press(0)
	for k in 4:
		await s.call("wait", 0.12)
		await _snap("fd37_ae_%d" % k)
	await _wait_idle()
	var got := _u(1) - before
	var want := Kit.AE_CAP * AWK * _dk()
	_say("fd37 觉醒 E %s：三阵 %d · 木桩 %.2f 单位（应 %.2f = 封顶 0.9）" % [_pf(_stat("fan") == Kit.AE_N and got >= want * 0.85 and got <= want * 1.08), _stat("fan"), got, want])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 9.0):
		return
	var p0: Vector3 = player.call("center")
	var dc := Proj.aim_of(_d(1))
	var before := _u(1)
	await _press(1)
	await _wait_stat("az", 1, 0.5)
	var made := _stat("clone")
	await _snap("fd37_az_0")
	await s.call("wait", 0.25)
	await _snap("fd37_az_1")
	var pc: Vector3 = player.call("center")
	var a := Vector2(p0.x - dc.x, p0.z - dc.z)
	var b := Vector2(pc.x - dc.x, pc.z - dc.z)
	var ang := rad_to_deg(absf(a.angle_to(b)))
	var left := (kit.call("clones") as Array).size()
	var got := _u(1) - before
	_say("fd37 觉醒 Z 千幻 %s：放了花影 %d 个（应 3）· 我换到他背后 %.0f°（应 > 120°）· 另两个炸完剩 %d 个（应 1：换到我原处那个）· 木桩 %.2f 单位（两团各 0.35）" % [
			_pf(made == 3 and ang > 120.0 and left == 1 and got >= Kit.AZ_U * AWK * _dk() * 0.85), made, ang, left, got])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 9.0):
		return
	await _press(2)
	await s.call("wait", 0.3)
	var twin := bool(kit.call("possessing")) and bool((kit.get("_poss") as Dictionary).get("twin", false))
	var cocoon := (_bits() & FB) != 0
	var m0 := int(kit.get("mirror_n"))
	var before := _u(1)
	await _press(0)
	await s.call("wait", 0.6)
	await _snap("fd37_aq_0")
	var m1 := int(kit.get("mirror_n")) - m0
	var got := _u(1) - before
	_say("fd37 觉醒 Q 双生花 %s：出窍（双生）%s · 身子不结茧 %s · 身子跟着照放 %d 阵 · 木桩 %.2f 单位" % [_pf(twin and not cocoon and m1 >= 1 and got > 0.0), str(twin), str(not cocoon), m1, got])
	s.call("flush")


# ---------- 觉醒 R 花葬 = 终结 ----------

func _finisher() -> void:
	if not await _begin(true, 6.0):
		return
	var before := _u(1)
	await _press(3)
	await s.call("wait", 0.3)
	var n := (kit.call("clones") as Array).size()
	await _snap("fd37_end_0")
	await _wait_stat("fin_cut", 2, 1.0)
	await _snap("fd37_end_1")
	await _wait_stat("fin_hit", 1, 1.5)
	await s.call("wait", 0.03)
	await _snap("fd37_end_2")
	await s.call("wait", 0.15)
	await _snap("fd37_end_3")
	var got := _u(1) - before
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	await s.call("wait", 0.5)
	var left := 0
	for c in Vfx.root.get_children():
		if c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("fd_clone.gd"):
			left += 1
	var fk := float(player.get("cam").get("req_follow_k"))
	var want := (Kit.AR_U * Kit.AR_N + Kit.AR_TOMB_U) * AWK * _dk()
	_say("fd37 终结 %s：就位花影 %d（应 3）· 四斩 %d · 中间木桩 %.2f 单位（应 %.2f，≥ 1.8 × 熟练）· 传承收掉 %s · 花影剩 %d（应 0）· 镜头 follow_k %.2f（应 0）" % [
			_pf(n == 3 and _stat("fin_cut") == Kit.AR_N and got >= want * 0.85 and got >= 1.8 * _dk() and not bool(fr.get("active")) and left == 0 and fk < 0.01),
			n, _stat("fin_cut"), got, want, str(not bool(fr.get("active"))), left, fk])
	s.call("flush")


# ---------- 远端视角：remote_fx 每个号 + 花影位置流 2 秒 + 第 17 位花茧，3 秒后清零 ----------

func _count_clones() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		if c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("fd_clone.gd"):
			n += 1
	return n


func _petals_alive() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		if c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("fd_petals.gd"):
			n += int(c.call("alive_n"))
	return n


func _net() -> void:
	if not await _begin(false, 8.0):
		return
	var f := _fwd()
	var side := _side()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var r: Node3D = Remote.new()
	r.set("player", player)
	r.set("peer_id", 4245)
	_d(1).get_parent().add_child(r)
	r.call("set_info", {"name": "飞花"}, false)
	var rp := Vector3(c.x, gy, c.z) - side * 4.0
	var idx := InhDefs.index_of(ID)
	var base := 64 | (((idx + 1) & 63) << 8)
	for k in 6:
		r.call("push_state", rp, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, base)
		await s.call("wait", 0.1)
	var hero: Node3D = r.get("hero")
	var body_ok := hero.get_node_or_null("FdBody") != null
	await _snap("fd37_net_look")
	# 花茧（第 17 位）
	for k in 5:
		r.call("push_state", rp, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, base | FB)
		await s.call("wait", 0.1)
	var co_on := hero.get_node_or_null("FdBody") != null and float(hero.get_node("FdBody").call("cocoon_k")) > 0.9
	await _snap("fd37_net_cocoon")
	# 花影：出现 → 位置流 2 秒（每 0.15 秒一包）→ 照招 → 散
	var p := rp + f * 1.6
	Kit.remote_fx(Kit.FX_CLONE, p, f, 0.0 + 10.0 * 3.0, Color.WHITE)
	await s.call("wait", 0.05)
	var made := _count_clones() == 1
	var tt := 0.0
	var follow_err := 0.0
	while tt < 2.0:
		p += (side * 0.6 + f * 0.4) * 1.5
		Kit.remote_fx(Kit.FX_CLONE, p, side, 1.0 + 10.0 * 3.0, Color.WHITE)
		await s.call("wait", 0.15)
		tt += 0.15
	await s.call("wait", 0.3)
	var rc: Node3D = null
	for ch in Vfx.root.get_children():
		if ch.get_script() != null and (ch.get_script() as Script).resource_path.ends_with("fd_clone.gd"):
			rc = ch
	follow_err = rc.global_position.distance_to(p) if rc != null else 99.0
	await _snap("fd37_net_clone")
	Kit.remote_fx(Kit.FX_CLONE, p, side, 3.0 + 10.0 * 3.0, Color.WHITE)
	await s.call("wait", 0.2)
	Kit.remote_fx(Kit.FX_CLONE, p, side, 2.0 + 10.0 * 3.0, Color.WHITE)
	await s.call("wait", 0.1)
	var gone := _count_clones() == 0
	# 其余每个号放一遍
	var seq: Array = [
		[0.0, Kit.FX_EAT, c, Vector3.UP, 0.0],
		[0.2, Kit.FX_BLADE, c - f * 3.0, f * Kit.E_RANGE, 0.0],
		[0.2, Kit.FX_BLADE, c - side * 3.0, side * Kit.E_RANGE, 1.0 + 1000.0],
		[0.25, Kit.FX_SWAP, c - side * 3.0, side * 6.0, 0.0],
		[0.25, Kit.FX_DASH, c - f * 4.0, f * 6.0, 0.0],
		[0.25, Kit.FX_RAIN, c + side * 2.0, Vector3.UP, Kit.rain_roll(Kit.R_R, Kit.R_WARN, false)],
		[0.0, Kit.FX_LINE, c + side * 2.0, -side * 5.0, Kit.R_WARN],
		[0.8, Kit.FX_BURST, c - side * 2.0, Vector3.UP, Kit.Z_R + 1000.0],
		[0.25, Kit.FX_CUT, c, f, 1000.0],
		[0.2, Kit.FX_TOMB, c, Vector3.UP, Kit.AR_GATHER + 1000.0],
		[0.6, Kit.FX_EAT, c, Vector3.UP, 1000.0],
		[0.2, Kit.FX_END, c, Vector3.UP, 0.0],
	]
	var shot := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		if int(e[1]) in [Kit.FX_BLADE, Kit.FX_RAIN, Kit.FX_TOMB, Kit.FX_BURST]:
			await s.call("wait", 0.08)
			await _snap("fd37_net_%d" % shot)
			shot += 1
	await s.call("wait", 0.8)
	await _snap("fd37_net_fall")
	for k in 5:
		r.call("push_state", rp, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, base)
		await s.call("wait", 0.1)
	await s.call("wait", 0.4)
	var co_off := hero.get_node_or_null("FdBody") != null and float(hero.get_node("FdBody").call("cocoon_k")) < 0.01
	for k in 4:
		r.call("push_state", rp, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, 0)
		await s.call("wait", 0.1)
	# 我自己的传承也收掉（袖口一直在飘花瓣，和远端的共用一个发射器）
	var fr: Node = player.get("fruit")
	if bool(fr.get("active")):
		fr.call("end", "reset")
	await s.call("wait", 3.0)
	var left_c := _count_clones()
	var left_p := _petals_alive()
	var body_gone := hero.get_node_or_null("FdBody") == null
	r.queue_free()
	_say("fd37 远端 %s：木偶外形 %s · 花茧位开 %s / 关 %s · 花影出现 %s、位置流 2 秒跟到最后一包差 %.2f 米（应 ≤ 0.6）· 散掉 %s · 3 秒后剩 花影 %d 花瓣 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and co_on and co_off and made and follow_err <= 0.6 and gone and left_c == 0 and left_p == 0 and body_gone),
			str(body_ok), str(co_on), str(co_off), str(made), follow_err, str(gone), left_c, left_p, str(body_gone)])
	s.call("flush")


## 镜头朝向回到「正对木桩那一排」：前一条（别的传承 / 终结技绕着人瞬移）可能把镜头转歪了，_park 按镜头前方摆人，歪了中间那根就不是最近的
func _face_row() -> void:
	var a: Vector3 = _d(0).get("home")
	var m: Vector3 = _d(1).get("home")
	var b: Vector3 = _d(2).get("home")
	var f := (a + b) * 0.5 - m
	f.y = 0.0
	if f.length_squared() < 1e-4:
		return
	f = f.normalized()
	(player.get("cam") as Node).set("yaw", atan2(-f.x, -f.z))
