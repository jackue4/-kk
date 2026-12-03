extends RefCounted
## 上古传承「红线同心」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=ht31_look,ht31_e,ht31_z,ht31_q,ht31_r,ht31_echo,ht31_3c,ht31_chain,ht31_aw,ht31_end,ht31_net --touch
## 试剑台、面前三个木桩（中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米）。每条打一行 PASS / FAIL + 量到的数；
## 连拍存 _shots/preview/tsb_yujian_ht31_<条>_<n>.jpg。伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = kit 的单位 × 熟练倍率（觉醒招再 ×1.3；同伤不乘）。
## 断言量的是机制本身：连上 / 拽线拉近、回响（打别人他也掉）、同伤（我掉血他也掉 25%，一次连结封顶）、鹊桥冲到身边、红线劫甩飞 + 线断、
## 双人镜头（取景中心挪向中点、拉远）、线长（我走不出去 / 他被拽回来）、拔河、连闪两次扯断、千里姻缘连 3 个、生死契 100% + 到时 1.8、
## 真人那边的退路（0 伤害脉冲会进硬直 → 不发；跑出线长 = 线断 + 抽一下）、远端线跟着两个人走、清零。木桩挪过的每条结束都放回原处。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/hongxian_tongxin/kit_hongxian_tongxin.gd")
const Remote := preload("res://scripts/remote_player.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "hongxian_tongxin"
const TAGS := ["ht31_look", "ht31_e", "ht31_z", "ht31_q", "ht31_r", "ht31_echo", "ht31_3c", "ht31_chain", "ht31_aw", "ht31_end", "ht31_net"]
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


func _home_all() -> void:
	for i in 3:
		_d(i).position = _d(i).get("home")


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("ht31_look"):
		await _look()
	if only.has("ht31_e"):
		await _e()
	if only.has("ht31_z"):
		await _z()
	if only.has("ht31_q"):
		await _q()
	if only.has("ht31_r"):
		await _r()
	if only.has("ht31_echo"):
		await _echo()
	if only.has("ht31_3c"):
		await _c3()
	if only.has("ht31_chain"):
		await _chain()
	if only.has("ht31_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("ht31_end"):
		await _finisher()
	if only.has("ht31_net"):
		await _net()
	Input.action_release("move_back")
	_home_all()
	s.call("flush")
	_say("ht31 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "HongxianTongxinKit"
	if not ok:
		_say("ht31 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


func _begin(aw: bool, dist: float) -> bool:
	Input.action_release("move_back")
	_home_all()
	s.call("_reset")
	if not await _keep(aw):
		return false
	s.call("_reset")
	kit.call("ht_reset")
	_face_row()
	_home_all()
	(kit.get("stat") as Dictionary).clear()
	(player.get("melee") as Node).set("hp", 100.0)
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


## E 连上中间木桩（等线飞到）
func _link_mid() -> bool:
	await _press(0)
	await _wait_stat("link", 1, 1.0)
	await _wait_idle(1.0)
	return (kit.call("linked") as Array).has(_d(1))


func _hit_me(dmg: float) -> float:
	var melee: Node = player.get("melee")
	var h0 := float(melee.get("hp"))
	(player.get("air") as Node).call("receive_attack", _d(0), {"dmg": dmg, "dir": Vector3.FORWARD, "kb": 1.0, "heavy": false, "contact": player.call("center")})
	return h0 - float(melee.get("hp"))


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 6.0):
		return
	await s.call("wait", 0.5)
	var b := (player.get("hero") as Node3D).get_node_or_null("HtBody")
	var parts := int(b.call("parts_n")) if b != null else 0
	var bell_s := ((b.get("_bells") as Array)[0] as Node3D).global_basis.get_scale().x if b != null else 0.0
	var knot_s := (b.get("_knot") as Node3D).global_basis.get_scale().x if b != null else 0.0
	await _snap("ht31_look_0")
	var line_k := float((player.get("hero") as Node).get("_aw_k"))
	_say("ht31 外形 %s：部件 %d（线 + 三铃 + 结）· 金铃 %.2f 米（应 ≥ 0.35）· 同心结 %.2f 米（应 ≥ 0.45）· 胭脂描边 %.2f（应 ≥ 0.4）" % [_pf(parts == 5 and bell_s >= 0.35 and knot_s >= 0.45 and line_k >= 0.4), parts, bell_s, knot_s, line_k])
	s.call("flush")


# ---------- E 牵丝红线：连上 + 拽线 ----------

func _e() -> void:
	if not await _begin(false, 10.0):
		return
	var b0 := _u(1)
	await _press(0)
	await s.call("wait", 0.15)
	await _snap("ht31_e_0")
	await _wait_stat("link", 1, 1.0)
	await s.call("wait", 0.05)
	await _snap("ht31_e_1")
	var linked := (kit.call("linked") as Array).has(_d(1))
	var got := _u(1) - b0
	var form := (_bits() & FB) != 0
	await _wait_idle(1.0)
	var d0 := (_d(1).global_position).distance_to((player as Node3D).global_position)
	(kit.get("cds") as Array)[0] = 0.0
	await _press(0)
	await s.call("wait", 0.4)
	await _snap("ht31_e_2")
	var d1 := (_d(1).global_position).distance_to((player as Node3D).global_position)
	var cd := float((kit.get("cds") as Array)[0])
	_say("ht31 E %s：连上中间木桩 %s · 第 17 位 %s · 线 %.2f 单位（应 ≥ %.2f）· 再按 E 拽线 %.1f → %.1f 米（应拉近 ≥ 4）· 拽线冷却 %.1f（应 ≈ %.0f）" % [
			_pf(linked and form and got >= Kit.E_U * _dk() * 0.85 and d0 - d1 >= 4.0 and cd > Kit.PULL_CD - 0.6 and cd <= Kit.PULL_CD + 0.01),
			str(linked), str(form), got, Kit.E_U * _dk(), d0, d1, cd, Kit.PULL_CD])
	s.call("flush")


# ---------- Z 同心结：连着中间木桩，打左边木桩 → 中间回响 ----------

func _z() -> void:
	if not await _begin(false, 10.0):
		return
	if not await _link_mid():
		_say("ht31 Z FAIL：没连上")
		_fail += 1
		all_ok = false
		return
	# 中间木桩往后挪 6 米（还连着），我站到左木桩跟前
	_d(1).position = (_d(1).get("home") as Vector3) + _fwd() * 6.0
	var left: Vector3 = _d(0).get("home")
	(player as Node3D).global_position = left - _fwd() * 2.3 + Vector3.UP * 0.6
	player.get("air").set("target", _d(0))
	await s.call("wait", 0.3)
	var bl := _u(0)
	var bm := _u(1)
	await _press(1)
	await s.call("wait", 0.25)
	await _snap("ht31_z_0")
	await _wait_idle()
	var gl := _u(0) - bl
	var gm := _u(1) - bm
	var we := Kit.Z_U * Kit.ECHO_K * _dk()
	_say("ht31 Z %s：左木桩 %.2f（应 %.2f）· 连着的中间木桩回响 %.2f（应 ≈ %.2f）· 回响 %d" % [
			_pf(gl >= Kit.Z_U * _dk() * 0.85 and gm >= we * 0.85 and gm <= we * 1.15 and _stat("echo") >= 1), gl, Kit.Z_U * _dk(), gm, we, _stat("echo")])
	_home_all()
	s.call("flush")


# ---------- Q 鹊桥：顺着线冲到他身边 ----------

func _q() -> void:
	if not await _begin(false, 11.0):
		return
	if not await _link_mid():
		_say("ht31 Q FAIL：没连上")
		_fail += 1
		all_ok = false
		return
	var b0 := _u(1)
	await _press(2)
	for k in 3:
		await s.call("wait", 0.1)
		await _snap("ht31_q_%d" % k)
	await _wait_idle()
	var d := Proj.aim_of(_d(1)).distance_to(player.call("center"))
	var got := _u(1) - b0
	_say("ht31 Q %s：冲到木桩身边 %.2f 米（应 ≤ 2）· 落地一脚 %.2f 单位（应 ≥ %.2f）" % [_pf(d <= 2.0 and got >= Kit.Q_U * _dk() * 0.85), d, got, Kit.Q_U * _dk()])
	s.call("flush")


# ---------- R 红线劫：收线 → 拽过来 → 抡 → 甩出去，线断 ----------

func _r() -> void:
	if not await _begin(false, 9.0):
		return
	if not await _link_mid():
		_say("ht31 R FAIL：没连上")
		_fail += 1
		all_ok = false
		return
	var p0 := _d(1).global_position
	var b0 := _u(1)
	await _press(3)
	await s.call("wait", 0.2)
	await _snap("ht31_r_0")
	await s.call("wait", 0.3)
	await _snap("ht31_r_1")
	await _wait_stat("fling", 1, 1.0)
	await s.call("wait", 0.1)
	await _snap("ht31_r_2")
	await s.call("wait", 0.35)
	await _snap("ht31_r_3")
	var flown := Vector2(_d(1).global_position.x - player.global_position.x, _d(1).global_position.z - player.global_position.z).length()      # 甩出去离我多远（朝镜头前方甩）
	var got := _u(1) - b0
	var still := (kit.call("linked") as Array).has(_d(1))
	var want := (Kit.R_PULL_U + Kit.R_FLING_U) * _dk()
	_say("ht31 R %s：收线 %d · 木桩甩到离我 %.1f 米（应 ≥ 10）· %.2f 单位（应 ≥ %.2f）· 线断 %s" % [
			_pf(_stat("reel") == 1 and flown >= 10.0 and got >= want * 0.85 and not still), _stat("reel"), flown, got, want, str(not still)])
	_home_all()
	s.call("flush")


# ---------- 同伤：我挨打，他掉我掉血 ÷ 10 × 25%；一次连结封顶 0.6 ----------

func _echo() -> void:
	if not await _begin(false, 10.0):
		return
	if not await _link_mid():
		_say("ht31 同伤 FAIL：没连上")
		_fail += 1
		all_ok = false
		return
	var b0 := _u(1)
	var drop := _hit_me(8.0)
	await s.call("wait", 0.1)
	var got := _u(1) - b0
	var want := drop / Kit.U2HP * Kit.SYNC_K
	await _snap("ht31_echo_0")
	for k in 8:
		await s.call("wait", 0.5)
		_hit_me(8.0)
	await s.call("wait", 0.1)
	var tot := _u(1) - b0
	(player.get("melee") as Node).set("hp", 100.0)
	_say("ht31 同伤 %s：我掉 %.2f → 中间木桩 %.3f 单位（应 ≈ %.3f）· 再挨 8 下合计 %.2f（封顶 %.2f）· 同伤 %d 次" % [
			_pf(drop > 1.0 and absf(got - want) <= want * 0.1 + 0.005 and tot <= Kit.LINK_CAP + 0.01 and tot >= Kit.LINK_CAP * 0.9), drop, got, want, tot, Kit.LINK_CAP, _stat("sync")])
	s.call("flush")


# ---------- 3C：双人镜头 / 线长（我走不出去、他被拽回来）/ 拔河 / 连闪扯断 / 断了镜头回位 ----------

func _c3() -> void:
	if not await _begin(false, 12.0):
		return
	var cam: Node = player.get("cam")
	await s.call("wait", 0.4)
	var piv0: Vector3 = cam.get("_rq_piv")
	var cd0 := (cam as Node3D).global_position.distance_to(piv0)
	if not await _link_mid():
		var tg := []
		for e in Proj.targets(player.get_tree()):
			tg.append("%s@%.1f" % [str(e.name), Proj.aim_of(e).distance_to(player.call("center"))])
		_say("ht31 3C FAIL：没连上（stat %s · 目标 %s）" % [str(kit.get("stat")), str(tg)])
		_fail += 1
		all_ok = false
		return
	await s.call("wait", 1.6)
	var piv: Vector3 = cam.get("_rq_piv")
	var shift := Vector2(piv.x - player.call("center").x, piv.z - player.call("center").z).length()
	var cd1 := (cam as Node3D).global_position.distance_to(piv)
	var fk := float(cam.get("req_focus_k"))
	await _snap("ht31_3c_0")
	_say("ht31 3C 双人镜头 %s：focus_k %.2f · 取景中心往中点挪 %.1f 米（应 ≥ 3）· 镜头距离 %.1f → %.1f 米（应 +1.5 以上）" % [
			_pf(fk > 0.9 and shift >= 3.0 and cd1 - cd0 >= 1.5), fk, shift, cd0, cd1])
	# 我背着他往外推 2 秒：走不出线长，拔河把木桩往我这边拽
	var m0 := _d(1).global_position
	Input.action_press("move_back")
	await s.call("wait", 1.0)
	await _snap("ht31_3c_tug")
	await s.call("wait", 1.0)
	Input.action_release("move_back")
	var dm := Vector2(_d(1).global_position.x - player.global_position.x, _d(1).global_position.z - player.global_position.z).length()
	var dragged := _d(1).global_position.distance_to(m0)
	_say("ht31 3C 线长 / 拔河 %s：往外推 2 秒后离木桩 %.1f 米（应 ≤ 14.5）· 拔河 %d 下、木桩被拽了 %.1f 米（应 ≥ 1.5）" % [
			_pf(dm <= 14.5 and _stat("tug") >= 2 and dragged >= 1.5), dm, _stat("tug"), dragged])
	# 木桩被挪到 18 米外：1 秒内拽回线长以内
	var away := (player as Node3D).global_position + _fwd() * 18.0
	away.y = _d(1).global_position.y
	_d(1).position = away
	await s.call("wait", 1.0)
	var dback := Vector2(_d(1).global_position.x - player.global_position.x, _d(1).global_position.z - player.global_position.z).length()
	await _snap("ht31_3c_back")
	_say("ht31 3C 拽回 %s：木桩挪到 18 米 → 1 秒后 %.1f 米（应 ≤ 14.5）· 还连着 %s" % [_pf(dback <= 14.5 and (kit.call("linked") as Array).has(_d(1))), dback, str((kit.call("linked") as Array).has(_d(1)))])
	# 他连闪两次（1 秒内两次瞬移 5 米）= 扯断
	_d(1).position = _d(1).position + _side() * 5.0
	await s.call("wait", 0.3)
	_d(1).position = _d(1).position - _side() * 5.0
	await s.call("wait", 0.2)
	var cut := not (kit.call("linked") as Array).has(_d(1)) and _stat("unlink_blink") == 1
	await s.call("wait", 1.6)
	var fk2 := float(cam.get("req_focus_k"))
	var piv2: Vector3 = cam.get("_rq_piv")
	var back := Vector2(piv2.x - player.call("center").x, piv2.z - player.call("center").z).length()
	await _snap("ht31_3c_cut")
	_say("ht31 3C 扯断 %s：连闪两次扯断 %s · 1.6 秒后 focus_k %.2f（应 0）取景中心离我 %.2f 米（应 ≤ 1）" % [_pf(cut and fk2 < 0.02 and back <= 1.0), str(cut), fk2, back])
	_home_all()
	s.call("flush")


# ---------- 串联：E 连上 → Q 鹊桥贴脸 → Z（+0.15）→ R 甩出去 ----------

func _chain() -> void:
	if not await _begin(false, 10.0):
		return
	var b0 := _u(1)
	if not await _link_mid():
		_say("ht31 串联 FAIL：没连上")
		_fail += 1
		all_ok = false
		return
	await _press(2)
	await _wait_idle()
	await _press(1)
	await s.call("wait", 0.2)
	await _snap("ht31_chain_0")
	await _wait_idle()
	await _press(3)
	await _wait_stat("fling", 1, 1.4)
	await s.call("wait", 0.1)
	await _snap("ht31_chain_1")
	var got := _u(1) - b0
	var want := (Kit.E_U + Kit.Q_U + Kit.Z_U + Kit.Z_BONUS + Kit.R_PULL_U + Kit.R_FLING_U) * _dk()
	_say("ht31 串联 %s：同心加成 %d · 甩飞 %d · 合计 %.2f 单位（应 ≥ %.2f）" % [_pf(_stat("knot_bonus") == 1 and _stat("fling") == 1 and got >= want * 0.88), _stat("knot_bonus"), _stat("fling"), got, want])
	_home_all()
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 9.0):
		return
	await _press(0)
	await s.call("wait", 0.1)
	await _snap("ht31_ae_0")
	await _wait_stat("link", 3, 1.2)
	await s.call("wait", 0.1)
	await _snap("ht31_ae_1")
	var n := (kit.call("linked") as Array).size()
	_say("ht31 觉醒 E 千里姻缘 %s：三根线 %d · 连上 %d 个（应 3）" % [_pf(_stat("shot") == 3 and n == 3), _stat("shot"), n])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 9.0):
		return
	await _press(0)
	await _wait_stat("link", 3, 1.2)
	await _wait_idle(1.0)
	var b := [_u(0), _u(1), _u(2)]
	await _press(1)
	await s.call("wait", 0.25)
	await _snap("ht31_az_0")
	await _wait_idle()
	var w := Kit.AZ_U * AWK * _dk()
	var ok := true
	var got := []
	for i in 3:
		var g := _u(i) - float(b[i])
		got.append(g)
		if g < w * 0.85:
			ok = false
	_say("ht31 觉醒 Z 心心相印 %s：心结 %d 处 · 三根木桩 %.2f / %.2f / %.2f（各应 ≥ %.2f）" % [_pf(ok and _stat("knot") == 1), 1 + 3, got[0], got[1], got[2], w])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 10.0):
		return
	await _press(0)
	await _wait_stat("link", 1, 1.2)
	await _wait_idle(1.0)
	var start := (player as Node3D).global_position
	var b0 := _u(1)
	await _press(2)
	await s.call("wait", 0.3)
	await _snap("ht31_aq_0")
	await _wait_stat("bridge_back", 1, 1.5)
	await s.call("wait", 0.1)
	await _snap("ht31_aq_1")
	var back := (player as Node3D).global_position.distance_to(start)
	var dd := _d(1).global_position.distance_to(start)
	var got := _u(1) - b0
	_say("ht31 觉醒 Q 鹊桥仙 %s：回到起点 %.1f 米内 · 木桩被拖到我起点 %.1f 米（应 ≤ 3.5）· %.2f 单位（应 ≥ %.2f）" % [
			_pf(back <= 1.5 and dd <= 3.5 and got >= (Kit.AQ_U + Kit.AQ_BACK_U) * AWK * _dk() * 0.85), back, dd, got, (Kit.AQ_U + Kit.AQ_BACK_U) * AWK * _dk()])
	_home_all()
	s.call("flush")


# ---------- 觉醒 R 生死同心 = 终结 ----------

func _finisher() -> void:
	if not await _begin(true, 9.0):
		return
	await _press(0)
	await _wait_stat("link", 3, 1.2)
	await _wait_idle(1.0)
	var b := [_u(0), _u(1), _u(2)]
	await _press(3)
	await _wait_stat("pact", 1, 0.6)
	await s.call("wait", 0.2)
	await _snap("ht31_end_0")
	var drop := _hit_me(10.0)
	await s.call("wait", 0.1)
	var sync_ok := true
	var syn := []
	for i in 3:
		var g := _u(i) - float(b[i])
		syn.append(g)
		if absf(g - 10.0 / Kit.U2HP * Kit.AR_SYNC) > 0.12:
			sync_ok = false
	await s.call("wait", 0.6)
	await _snap("ht31_end_1")
	await _wait_stat("pact_hit", 1, 2.5)
	await s.call("wait", 0.03)
	await _snap("ht31_end_2")
	var fin := []
	var fin_ok := true
	for i in 3:
		var g2 := _u(i) - float(b[i]) - float(syn[i])
		fin.append(g2)
		if g2 < 1.8 * _dk():
			fin_ok = false
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	_say("ht31 终结 %s：生死契里我挨 10 只掉 %.1f（减伤 30%%）· 三根木桩同掉 %.2f / %.2f / %.2f（应各 1.0）· 到时各 %.2f / %.2f / %.2f（应 ≥ %.2f）· 传承收掉 %s · 线全断 %d" % [
			_pf(absf(drop - 7.0) < 0.6 and sync_ok and fin_ok and not bool(fr.get("active")) and (kit.call("linked") as Array).is_empty()),
			drop, syn[0], syn[1], syn[2], fin[0], fin[1], fin[2], 1.8 * _dk(), str(not bool(fr.get("active"))), (kit.call("linked") as Array).size()])
	(player.get("melee") as Node).set("hp", 100.0)
	s.call("flush")


# ---------- 远端 + 真人退路 ----------

func _count_threads(live := true) -> int:
	var n := 0
	for c in Vfx.root.get_children():
		if c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("ht_thread.gd") and (not live or bool(c.call("alive"))):
			n += 1
	return n


func _net() -> void:
	if not await _begin(false, 8.0):
		return
	# (1) 受击方实测：0 伤害带击退的一下，在挨打那一边会不会进受击硬直（PLAN 第四节要的确认）
	var air: Node = player.get("air")
	air.call("receive_attack", _d(0), {"dmg": 0.0, "dir": Vector3.FORWARD, "kb": 9.0, "heavy": false, "contact": player.call("center")})
	await s.call("wait", 0.02)
	var hurt_anim := int(air.get("state")) == int(air.A.HURT)
	await _wait_idle(1.5)
	# (2) 真人退路：连上一个远端木偶，他跑出 14.5 米 → 线自己断 + 抽一下（不发 0 伤害脉冲）
	var f := _fwd()
	var side := _side()
	var r: Node3D = Remote.new()
	r.set("player", player)
	r.set("peer_id", 4246)
	_d(1).get_parent().add_child(r)
	r.call("set_info", {"name": "红线探针"}, false)
	var near: Vector3 = (player as Node3D).global_position + f * 6.0 + side * 3.0
	for k in 5:
		r.call("push_state", near, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, 0)
		await s.call("wait", 0.1)
	kit.call("_link", r, false)
	var pvp_link := not (kit.call("_link_of", r) as Dictionary).is_empty() and bool((kit.call("_link_of", r) as Dictionary).get("pvp", false))

	for k in 12:
		r.call("push_state", near + f * float(k) * 1.0, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, 0)
		await s.call("wait", 0.1)
	await s.call("wait", 0.3)
	var snapped := _stat("unlink_far") == 1 and _stat("whip") == 1 and not (kit.call("linked") as Array).has(r)
	await _snap("ht31_net_far")
	# (3) 远端画面：发线的人是远端木偶，被连的是我（我的小指上也挂上线）
	var rp := (player as Node3D).global_position + f * 5.0 - side * 3.0
	for k in 6:
		r.call("push_state", rp, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, 64 | (((InhDefs.index_of(ID) + 1) & 63) << 8))
		await s.call("wait", 0.1)
	var hero: Node3D = r.get("hero")
	var body_ok := hero.get_node_or_null("HtBody") != null
	var me_c: Vector3 = player.call("center")
	Kit.remote_fx(Kit.FX_SHOT, r.call("center"), me_c - (r.call("center") as Vector3), 0.15, Color.WHITE)
	await s.call("wait", 0.2)
	Kit.remote_fx(Kit.FX_LINK, me_c, (r.call("center") as Vector3) - me_c, 1.0, Color.WHITE)
	await s.call("wait", 0.1)
	var th_n := _count_threads()
	# 他走开几米：线跟着两个人走
	for k in 6:
		r.call("push_state", rp + side * float(k) * 0.8, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, 64 | (((InhDefs.index_of(ID) + 1) & 63) << 8) | FB)
		await s.call("wait", 0.1)
	var form_on := hero.get_node_or_null("HtBody") != null and bool((hero.get_node("HtBody") as Node).get("form"))
	var follow := 99.0
	for c in Vfx.root.get_children():
		if c.get_script() != null and (c.get_script() as Script).resource_path.ends_with("ht_thread.gd") and bool(c.call("alive")):
			follow = absf(float(c.get("len_now")) - me_c.distance_to(r.call("center")))
	await _snap("ht31_net_link")
	var seq: Array = [
		[0.0, Kit.FX_PULSE, r.call("center"), me_c - (r.call("center") as Vector3), 1.0],
		[0.2, Kit.FX_KNOT, me_c + f * 2.0, Vector3.UP, Kit.Z_R],
		[0.3, Kit.FX_BRIDGE, me_c + f * 6.0, -f * 4.0, 0.3],
		[0.4, Kit.FX_SWING, me_c + f * 3.0, side, 0.0],
		[0.3, Kit.FX_PACT, r.call("center"), Vector3.UP, 1.0],
		[0.3, Kit.FX_KNOT, me_c, Vector3.UP, Kit.AR_R + 1000.0],
		[0.3, Kit.FX_EAT, r.call("center"), Vector3.UP, 1000.0],
		[0.3, Kit.FX_LINK, me_c, (r.call("center") as Vector3) - me_c, 2.0],
		[0.2, Kit.FX_END, r.call("center"), Vector3.UP, 0.0],
	]
	var shot := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		if int(e[1]) in [Kit.FX_KNOT, Kit.FX_SWING, Kit.FX_PACT]:
			await s.call("wait", 0.08)
			await _snap("ht31_net_%d" % shot)
			shot += 1
	await s.call("wait", 0.7)
	var cut := _count_threads() == 0
	for k in 4:
		r.call("push_state", rp, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, 0)
		await s.call("wait", 0.1)
	await s.call("wait", 2.5)
	var body_gone := hero.get_node_or_null("HtBody") == null
	var left := _count_threads(false)
	r.queue_free()
	_say("ht31 远端 %s：0 伤害击退在受击方进硬直 %s（所以真人不发拽人脉冲）· 真人连线 %s、跑出线长 线断 + 抽一下 %s · 木偶外形 %s · 远端连线 %d 根、线长跟着两人差 %.2f 米 · 形态位 %s · 扯断后线收掉 %s · 3 秒后剩线 %d · 外形摘干净 %s" % [
			_pf(hurt_anim and pvp_link and snapped and body_ok and th_n == 1 and follow < 0.6 and form_on and cut and left == 0 and body_gone),
			str(hurt_anim), str(pvp_link), str(snapped), str(body_ok), th_n, follow, str(form_on), str(cut), left, str(body_gone)])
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
