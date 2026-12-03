extends RefCounted
## 上古传承「琉璃护体」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=lh17_look,lh17_m1,lh17_e,lh17_3c,lh17_z,lh17_block,lh17_q,lh17_r,lh17_chain,lh17_aw,lh17_end,lh17_net --touch
## 试剑台、面前三个木桩（中间一根，两侧各一根靠后 1.5 米、左右 3.4 米）。每条打一行 PASS / FAIL + 量到的数；连拍 _shots/preview/tsb_yujian_lh17_*.jpg。
## 伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = 招式单位 × 熟练倍率 dk × 觉醒倍率 ak。
## 断言量的是机制本身：M1 换成三击 + 起手到判定挡远程（判定后不挡）、近战减半；镜子 6 秒 / 最多两面 / 落下伤人；布镜按住 → 虚影 + 预览线 + 拖动转角度；
## 棱光弹不穿镜 0.55、穿镜分三道打镜后三根；镜子挡下穿过它的远程、绕开的照中；金身 ×0.4 + 到时碎开 + 破防提前碎一半；镜牢六面、光折六次、圈心 ≤ 1.08；
## 觉醒双镜 / 七彩二次分光 / 不坏晶刺；终结收掉传承；E → Z → R 实战串；远端画面 + 远端镜子不报错、节点收干净。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/liuli_huti/kit_liuli_huti.gd")
const LhFx := preload("res://scripts/inherit/liuli_huti/lh_fx.gd")
const LhPane := preload("res://scripts/inherit/liuli_huti/lh_pane.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "liuli_huti"
const TAGS := ["lh17_look", "lh17_m1", "lh17_e", "lh17_3c", "lh17_z", "lh17_block", "lh17_q", "lh17_r", "lh17_chain", "lh17_aw", "lh17_end", "lh17_net"]

var s: Node
var player: Node
var kit: Node = null
var all_ok := true
var _h0: Array = []
var npass := 0
var nfail := 0


func _say(t: String) -> void:
	s.call("say", t)


func _pf(ok: bool) -> String:
	if ok:
		npass += 1
	else:
		nfail += 1
		all_ok = false
	return "PASS" if ok else "FAIL"


func _d(i: int) -> Node3D:
	return (s.get("dummies") as Array)[i]


func _hb() -> float:
	return float(player.call("hero_base"))


func _dk() -> float:
	return float(player.get("fruit").call("dmg_k", false))


func _ak() -> float:
	return float(player.get("air").call("_base")) / _hb()


func _base_hp() -> void:
	_h0.clear()
	for i in 3:
		_h0.append(float(_d(i).get("hp")))


func _got(i: int) -> float:
	return (float(_h0[i]) - float(_d(i).get("hp"))) / _hb()


func _st(k: String) -> Variant:
	return (kit.get("stat") as Dictionary).get(k, 0)


func _sti(k: String) -> int:
	return int(_st(k))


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
	var ok := kit != null and str(kit.name) == "LiuliHutiKit"
	if not ok:
		_say("lh17 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		nfail += 1
	return ok


## 开拍前：传承中（aw = 觉醒中）、木桩回原位回满、冷却 / 雷印清掉、站到中间木桩前 dist 米
func _prep(dist: float, aw := false) -> bool:
	if not await _keep(aw):
		return false
	var air: Node = player.get("air")
	if not aw and float(air.get("awake_t")) > 0.0:
		air.call("end_awaken")
		var g := 0
		while g < 60 and float(air.get("awake_t")) > 0.0:
			g += 1
			await s.get_tree().process_frame
		await s.call("wait", 0.2)
		kit = player.get("kit")
	if int(air.state) == int(air.A.ATTACK):
		air.call("_to_idle")
	s.call("_reset")
	s.call("_keep_fruit_t")
	air.set("combo", 0)
	air.set("_string_n", 0)
	if aw:
		air.set("awake_t", maxf(float(air.get("awake_t")), 9.0))
	kit.call("_reset_state")
	kit.call("_panes_clear")
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	# 镜头先摆回木桩阵的正面（_park 按「现在的镜头朝向」往后退：上一条把镜头转歪了，人就站到侧面去了）
	var far: Vector3 = (_d(0).get("home") + _d(2).get("home")) * 0.5 - _d(1).get("home")
	far.y = 0.0
	var cam: Node = player.get("cam")
	if far.length_squared() > 0.01:
		far = far.normalized()
		cam.call("snap", atan2(-far.x, -far.z), float(cam.PITCH_DEFAULT), float(cam.get("zoom")))
	s.call("_park", dist)
	await s.call("wait", 0.45)
	player.call("set_invuln", 0.0)      # 新图里 _park 给了 3 秒无敌：金身 / 镜子这几条要真的挨打
	_base_hp()
	return true


## 等到 fn() 为真（真实时间最多 limit 秒）：机器忙、帧掉得厉害时按游戏里的进度等，不按死时间（死时间等会在掉帧时拍早、量早）
func _until(fn: Callable, limit := 5.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		if bool(fn.call()):
			return true
		await s.get_tree().process_frame
	return false


func _rn_reset() -> void:
	(kit.get("stat") as Dictionary)["r_n"] = -1


## 按下第 i 招后，等到出手那一刻（kit 的 stat[key] 变了）再按节拍拍 n 张
func _snap_after(key: String, v0: int, tag: String, n: int, gap: float, limit := 1.5) -> void:
	var t := 0.0
	while t < limit and _sti(key) == v0:
		await s.get_tree().process_frame
		t += s.get_process_delta_time()
	await _snaps(tag, n, gap)


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await s.call("wait", gap)


func _side() -> Vector3:
	var f: Vector3 = player.get("cam").call("flat_forward")
	return f.cross(Vector3.UP).normalized()


func _idle() -> bool:
	var air: Node = player.get("air")
	return int(air.state) == int(air.A.IDLE)


func _attacking() -> bool:
	var air: Node = player.get("air")
	return int(air.state) == int(air.A.ATTACK)




func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	for t: String in TAGS:
		if only.has(t):
			await call("_" + t.substr(5))
	s.call("flush")
	_say("lh17 总 %s（PASS %d / FAIL %d）" % ["PASS" if all_ok else "FAIL", npass, nfail])


func _panes() -> Array:
	return kit.call("_my_panes")


## E 点一下（按下马上松）
func _tap_e() -> void:
	kit.call("press", 0)
	await s.get_tree().process_frame
	kit.call("release", 0)


## 打一套三击：判定后马上按下一下
func _m1_combo(snap_tag := "") -> void:
	var air: Node = player.get("air")
	air.call("press_attack")
	var pressed := {}
	var t0 := Time.get_ticks_msec()
	var shot := 0
	while Time.get_ticks_msec() - t0 < 6000:
		await s.get_tree().process_frame
		if _attacking() and bool(kit.call("_is_m1", str(air.get("move_id")))):
			var id := str(air.get("move_id"))
			if snap_tag != "" and not pressed.has(id + "_s") and float(air.get("_t")) >= float((air.call("_mv", id) as Dictionary)["hit"]):
				pressed[id + "_s"] = true
				await s.call("snap", "%s_%d" % [snap_tag, shot])
				shot += 1
			if pressed.has(id) or id.ends_with("c"):
				continue
			if float(air.get("_t")) >= float((air.call("_mv", id) as Dictionary)["hit"]) - 0.02:
				pressed[id] = true
				air.call("press_attack")
		elif _idle() and pressed.size() >= 2:
			break


# ---------- 常驻外形 ----------

func _look() -> void:
	if not await _prep(6.0):
		return
	await s.call("wait", 0.6)
	await _snaps("lh17_look", 3, 0.25)
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("LhShield")
	var fl := hero.get("fore_l") as Node3D
	var piv := fl.get_node_or_null("LhShieldPivot") if fl != null else null
	var minis0 := int(body.get("minis")) if body != null else -1
	var le0: int = _sti("e_cast")
	await _tap_e()
	await _until(func() -> bool: return _sti("e_cast") > le0 and _idle(), 3.0)
	await s.call("wait", 0.2)
	var minis1 := int(body.get("minis")) if body != null else -1
	await s.call("snap", "lh17_look_pane")
	var ok1 := body != null and piv != null and minis0 == 2 and minis1 == 1
	_say("lh17_look 平时 %s：晶盾在左小臂 %s · 身边小镜 %d → 放一面后 %d" % [_pf(ok1), str(piv != null), minis0, minis1])
	if not await _prep(6.0, true):
		return
	await s.call("wait", 0.3)
	body = hero.get_node_or_null("LhShield")
	await _snaps("lh17_look_aw", 2, 0.25)
	var ok2 := body != null and bool(body.get("aw")) and int(body.get("minis")) == 4
	_say("lh17_look 觉醒 %s：墨琉璃 %s · 小镜 %d（应 4）" % [_pf(ok2), str(body.get("aw") if body != null else "-"), int(body.get("minis")) if body != null else -1])


# ---------- M1 晶盾三击 + 挡格帧 ----------

func _m1() -> void:
	if not await _prep(2.6):
		return
	var air: Node = player.get("air")
	air.call("_m1_sync")
	var ok0 := bool(air.call("m1_override")) and (air.get("ATK") as Array) == Kit.M1
	var dk := _dk()
	var ak := _ak()
	await _m1_combo("lh17_m1")
	await s.call("wait", 0.5)
	var g := _got(1)
	var want := 2.3 * dk * ak
	var ok1 := ok0 and absf(g - want) <= want * 0.12
	_say("lh17_m1 三击 %s：M1 换成晶盾三击 %s · 中间木桩 %.2f（应 ≈ %.2f）" % [_pf(ok1), str(ok0), g, want])
	# 挡格帧：起手到判定之间正面来的远程 → 挡下；判定之后 → 不挡；起手中的近战 → 减半
	if not await _prep(2.6):
		return
	var src := _d(1)
	air.call("press_attack")
	await _until(func() -> bool: return _attacking() and float(air.get("_t")) > 0.02, 2.0)
	var f: Vector3 = air.call("_fwd")
	var r1: Dictionary = kit.call("hurt_hook", src, {"dmg": 10.0, "ranged": true, "dir": -f, "kb": 3.0})
	var r2: Dictionary = kit.call("hurt_hook", src, {"dmg": 10.0, "ranged": false, "dir": -f, "kb": 3.0})
	await _until(func() -> bool: return not _attacking() or float(air.get("_t")) > float((air.call("_mv", str(air.get("move_id"))) as Dictionary)["hit"]) + 0.02, 2.0)
	var r3: Dictionary = kit.call("hurt_hook", src, {"dmg": 10.0, "ranged": true, "dir": -f, "kb": 3.0})
	var halved := r2.get("info") is Dictionary and absf(float((r2["info"] as Dictionary)["dmg"]) - 5.0) < 0.01
	var ok2 := int(r1.get("res", -9)) == 1 and halved and not r3.has("res")
	_say("lh17_m1 挡格帧 %s：起手中远程 %s（应 res 1）· 起手中近战减半 %s · 判定后远程 %s（应不挡）" % [_pf(ok2), str(r1), str(halved), str(r3)])


# ---------- E 琉璃镜 ----------

func _e() -> void:
	if not await _prep(4.0):
		return
	var dk := _dk()
	var ak := _ak()
	var e0: int = _sti("e_cast")
	await _tap_e()
	await _snap_after("e_cast", e0, "lh17_e", 3, 0.12)
	await s.call("wait", 0.3)
	var ps := _panes()
	var g1 := _got(1)
	var life := float((ps[0] as Node).get("life")) if ps.size() > 0 else -1.0
	var ok1 := ps.size() == 1 and absf(life - Kit.PANE_LIFE) < 0.01 and absf(g1 - Kit.E_U * dk * ak) <= Kit.E_U * dk * ak * 0.15
	_say("lh17_e 立镜 %s：镜子 %d 面 · 存在 %.1f 秒 · 落下砸中间木桩 %.2f（应 %.2f）" % [_pf(ok1), ps.size(), life, g1, Kit.E_U * dk * ak])
	for k in 2:
		(kit.get("cds") as Array)[0] = 0.0
		await _tap_e()
		await _until(func() -> bool: return _idle(), 2.0)
		await s.call("wait", 0.35)
	var n2 := _panes().size()
	await s.call("snap", "lh17_e_max")
	var ok2 := n2 == Kit.PANE_MAX
	_say("lh17_e 上限 %s：连立三面后剩 %d 面（应 %d，顶掉最老的）" % [_pf(ok2), n2, Kit.PANE_MAX])


# ---------- 3C：布镜（按住 → 虚影 + 预览线 + 拖动转角度 → 松手）----------

func _3c() -> void:
	if not await _prep(6.0):
		return
	var cam: Node = player.get("cam")
	kit.call("press", 0)
	await s.call("wait", 0.35)
	var aim: Dictionary = kit.get("_aim")
	var on := not aim.is_empty()
	var gh := (aim.get("ghosts", []) as Array).size()
	var lm: Variant = aim.get("line")
	var surf := 0
	if lm is MeshInstance3D and is_instance_valid(lm):
		surf = ((lm as MeshInstance3D).mesh as ImmediateMesh).get_surface_count()
	var spots0: Array = aim.get("spots", [])
	var n0: Vector3 = (spots0[0] as Array)[1] if spots0.size() > 0 else Vector3.ZERO
	await s.call("snap", "lh17_3c_aim0")
	kit.call("steer_input", 0, 0.5)
	await s.call("wait", 0.3)
	await s.call("snap", "lh17_3c_aim1")
	var pitch := float((cam.get("req") as Dictionary).get("pitch", 0.0))
	var spots1: Array = (kit.get("_aim") as Dictionary).get("spots", [])
	var n1: Vector3 = (spots1[0] as Array)[1] if spots1.size() > 0 else Vector3.ZERO
	var ang := rad_to_deg(absf(n0.signed_angle_to(n1, Vector3.UP)))
	kit.call("release", 0)
	await _until(func() -> bool: return _panes().size() > 0, 2.0)
	await s.call("wait", 0.2)
	await s.call("snap", "lh17_3c_placed")
	var ps := _panes()
	var pn: Vector3 = (ps[0] as Node).get("normal") if ps.size() > 0 else Vector3.ZERO
	var ang2 := rad_to_deg(absf(n0.signed_angle_to(pn, Vector3.UP)))
	var ok := on and gh == 1 and surf > 0 and pitch < -0.08 and absf(ang - 37.5) < 6.0 and ps.size() == 1 and absf(ang2 - 37.5) < 8.0
	_say("lh17_3c 布镜 %s：按住虚影 %d · 预览线 %s · 镜头往下歪 %.2f · 拖 0.5 → 转 %.0f°（应 ≈ 37°）· 松手立镜朝向转了 %.0f°" % [_pf(ok), gh, str(surf > 0),
			pitch, ang, ang2])


# ---------- Z 棱光弹（不穿镜 / 穿镜一分三）----------

func _z() -> void:
	if not await _prep(6.0):
		return
	var dk := _dk()
	var ak := _ak()
	var c0: int = _sti("z_cast")
	kit.call("press", 1)
	await _snap_after("z_cast", c0, "lh17_z", 3, 0.08)
	await _until(func() -> bool: return (kit.get("_bolts") as Array).is_empty(), 3.0)
	await s.call("wait", 0.2)
	var g1 := _got(1)
	var ok1 := absf(g1 - Kit.Z_U * dk * ak) <= Kit.Z_U * dk * ak * 0.12 and _got(0) < 0.01 and _got(2) < 0.01
	_say("lh17_z 直射 %s：中间 %.2f（应 %.2f）· 两边 %.2f / %.2f" % [_pf(ok1), g1, Kit.Z_U * dk * ak, _got(0), _got(2)])
	# 穿镜：身前 2.5 米立一面镜，三根木桩挪到镜后 ±20° / 0° 4.5 米
	if not await _prep(8.0):
		return
	var c := player.call("center") as Vector3
	var t1 := Proj.aim_of(_d(1))
	var dir := Vector3(t1.x - c.x, 0.0, t1.z - c.z).normalized()
	var pc := c + dir * 2.5
	kit.call("_pane_new", Vector3(pc.x, maxf(float(kit.call("floor_y", pc)), c.y - 1.75), pc.z), dir, 6.0, false, false)
	for k in 3:
		var a := [Kit.SPLIT_FAN, 0.0, -Kit.SPLIT_FAN][k] as float
		var p := pc + dir.rotated(Vector3.UP, a) * 4.5
		_d(k).position = Vector3(p.x, (_d(k).get("home") as Vector3).y, p.z)
	await s.call("wait", 0.4)
	_base_hp()
	var sp0: int = _sti("splits")
	var c1: int = _sti("z_cast")
	kit.call("press", 1)
	await _snap_after("z_cast", c1, "lh17_zs", 4, 0.06)
	await _until(func() -> bool: return (kit.get("_bolts") as Array).is_empty(), 3.0)
	await s.call("wait", 0.2)
	var hits := 0
	for k in 3:
		if _got(k) > 0.05:
			hits += 1
	var each := Kit.SPLIT_U * dk * ak
	var ok2 := _sti("splits") > sp0 and hits >= 2 and _got(1) <= each * Kit.SPLIT_CAP * 1.05
	_say("lh17_z 穿镜分光 %s：分了 %d 次 · 镜后三根被打中 %d 根（%.2f / %.2f / %.2f，每道 %.2f）" % [_pf(ok2), _sti("splits") - sp0, hits, _got(0), _got(1), _got(2), each])


# ---------- 镜子挡远程（真走 receive_attack）----------

func _block() -> void:
	if not await _prep(8.0):
		return
	var air: Node = player.get("air")
	var c := player.call("center") as Vector3
	var t1 := Proj.aim_of(_d(1))
	var dir := Vector3(t1.x - c.x, 0.0, t1.z - c.z).normalized()
	var pc := c + dir * 3.0
	kit.call("_pane_new", Vector3(pc.x, maxf(float(kit.call("floor_y", pc)), c.y - 1.75), pc.z), dir, 6.0, false, false)
	await s.call("wait", 0.4)
	var hp0 := float(player.get("melee").get("hp"))
	var r1 := int(air.call("receive_attack", _d(1), {"dmg": 20.0, "dir": (c - t1).normalized(), "kb": 3.0, "ranged": true, "contact": c}))
	var hp1 := float(player.get("melee").get("hp"))
	await s.call("snap", "lh17_block")
	await s.call("wait", 0.5)
	# 从正侧面（镜子旁边）打过来的远程：不穿镜，照中
	var sd := dir.cross(Vector3.UP).normalized()
	var r2 := int(air.call("receive_attack", null, {"dmg": 20.0, "dir": sd, "kb": 3.0, "ranged": true, "contact": c}))
	var hp2 := float(player.get("melee").get("hp"))
	var ok := r1 == 1 and absf(hp1 - hp0) < 0.01 and hp2 < hp1 - 1.0 and _sti("pane_blocks") >= 1
	_say("lh17_block %s：穿过镜子的远程 res %d、掉血 %.1f（应 0）· 从侧面绕开的 res %d、掉血 %.1f（应 > 0）· 镜子挡下 %d" % [_pf(ok), r1, hp0 - hp1, r2, hp1 - hp2,
			_sti("pane_blocks")])


# ---------- Q 琉璃金身 ----------

func _q() -> void:
	if not await _prep(2.5):
		return
	var dk := _dk()
	var ak := _ak()
	var air: Node = player.get("air")
	var q0: int = _sti("q_cast")
	kit.call("press", 2)
	await _until(func() -> bool: return _sti("q_cast") > q0, 2.0)
	await s.call("wait", 0.25)
	await s.call("snap", "lh17_q_shell")
	var bits := int(kit.call("net_bits"))
	var mk := float(kit.call("move_k"))
	var c := player.call("center") as Vector3
	var hp0 := float(player.get("melee").get("hp"))
	air.call("receive_attack", _d(1), {"dmg": 20.0, "dir": (c - Proj.aim_of(_d(1))).normalized(), "kb": 12.0, "contact": c})
	var lost := hp0 - float(player.get("melee").get("hp"))
	var sh0: int = _sti("shatter")
	await _until(func() -> bool: return _sti("shatter") > sh0, 4.0)
	await s.call("snap", "lh17_q_shatter")
	await s.call("wait", 0.3)
	var g1 := _got(1)
	var ok1 := (bits & (1 << 17)) != 0 and absf(mk - Kit.Q_MOVE) < 0.01 and absf(lost - 20.0 * Kit.Q_TAKE) < 0.6 and g1 >= Kit.Q_U * dk * ak * 0.85
	_say("lh17_q 金身 %s：第 17 位 %s · 移速 ×%.1f · 挨 20 掉 %.1f（应 %.1f）· 到时碎开中间木桩 %.2f（应 %.2f）" % [_pf(ok1), str((bits & (1 << 17)) != 0), mk, lost,
			20.0 * Kit.Q_TAKE, g1, Kit.Q_U * dk * ak])
	# 破防：提前碎、只炸一半
	if not await _prep(2.5):
		return
	var q1: int = _sti("q_cast")
	kit.call("press", 2)
	await _until(func() -> bool: return _sti("q_cast") > q1, 2.0)
	await s.call("wait", 0.25)
	var b0: int = _sti("shell_broken")
	air.call("receive_attack", _d(1), {"dmg": 20.0, "dir": (c - Proj.aim_of(_d(1))).normalized(), "kb": 12.0, "brk": true, "heavy": true, "contact": c})
	await s.call("wait", 0.4)
	var ok2 := _sti("shell_broken") > b0 and absf(float(_st("shatter_u")) - Kit.Q_U * 0.5) < 0.01 and float(kit.get("_shell_t")) <= 0.0
	_say("lh17_q 破防敲碎 %s：敲碎 %d · 碎开单位 %.2f（应 %.2f）" % [_pf(ok2), _sti("shell_broken") - b0, float(_st("shatter_u")), Kit.Q_U * 0.5])


# ---------- R 万象琉璃 ----------

func _r() -> void:
	if not await _prep(8.0):
		return
	var dk := _dk()
	var ak := _ak()
	var r0: int = _sti("r_done")
	var rc0: int = _sti("r_cast")
	kit.call("press", 3)
	await _snap_after("r_cast", rc0, "lh17_r", 6, 0.12)
	await _until(func() -> bool: return _sti("r_done") > r0, 4.0)
	await s.call("wait", 0.3)
	var cage_n := 0
	for pn: Node in _panes():
		if bool(pn.get("cage")):
			cage_n += 1
	var g1 := _got(1)
	var want := Kit.R_U * 6.0 * dk * ak
	var ok := cage_n == 6 and g1 >= want * 0.8 and g1 <= want * 1.1
	_say("lh17_r 镜牢 %s：镜子 %d 面（应 6）· 光折 %d 次 · 圈心木桩 %.2f（应 ≤ %.2f）" % [_pf(ok), cage_n, 6, g1, want])


# ---------- 实战串：E 立镜 → Z 穿镜分光 → R 镜牢 ----------

func _chain() -> void:
	if not await _prep(7.0):
		return
	var dk := _dk()
	var ak := _ak()
	var ce0: int = _sti("e_cast")
	await _tap_e()
	await _until(func() -> bool: return _sti("e_cast") > ce0 and _idle(), 2.0)
	await s.call("wait", 0.2)
	var sp0: int = _sti("splits")
	var cz0: int = _sti("z_cast")
	kit.call("press", 1)
	await _until(func() -> bool: return _sti("z_cast") > cz0 and (kit.get("_bolts") as Array).is_empty() and _idle(), 3.0)
	var r0: int = _sti("r_done")
	kit.call("press", 3)
	await _snaps("lh17_chain", 3, 0.25)
	await _until(func() -> bool: return _sti("r_done") > r0, 4.0)
	await s.call("wait", 0.3)
	var tot := _got(0) + _got(1) + _got(2)
	var ok := _sti("splits") > sp0 and tot >= 1.2 * dk * ak
	_say("lh17_chain E → Z → R %s：穿镜分光 %d · 合计 %.2f 单位（应 ≥ %.2f）" % [_pf(ok), _sti("splits") - sp0, tot, 1.2 * dk * ak])


# ---------- 觉醒三招 ----------

func _aw() -> void:
	var dk := _dk()
	if not await _prep(4.0, true):
		return
	var ak := _ak()
	var e0: int = _sti("e_cast")
	await _tap_e()
	await _snap_after("e_cast", e0, "lh17_ae", 2, 0.2)
	await s.call("wait", 0.3)
	var n1 := _panes().size()
	var ok1 := n1 == 2
	_say("lh17_aw 双镜 %s：一次立 %d 面（应 2）· 中间木桩 %.2f" % [_pf(ok1), n1, _got(1)])
	# 七彩：身前一面镜、木桩在镜后
	if not await _prep(8.0, true):
		return
	var c := player.call("center") as Vector3
	var t1 := Proj.aim_of(_d(1))
	var dir := Vector3(t1.x - c.x, 0.0, t1.z - c.z).normalized()
	var pc := c + dir * 2.5
	kit.call("_pane_new", Vector3(pc.x, maxf(float(kit.call("floor_y", pc)), c.y - 1.75), pc.z), dir, 6.0, true, false)
	var pc2 := pc + dir * 4.0 + dir.cross(Vector3.UP) * 1.6
	kit.call("_pane_new", Vector3(pc2.x, maxf(float(kit.call("floor_y", pc2)), c.y - 1.75), pc2.z), dir.rotated(Vector3.UP, 0.5), 6.0, true, false)
	await s.call("wait", 0.4)
	_base_hp()
	var sp0: int = _sti("splits")
	var zc: int = _sti("z_cast")
	kit.call("press", 1)
	await _snap_after("z_cast", zc, "lh17_az", 4, 0.07)
	await _until(func() -> bool: return (kit.get("_bolts") as Array).is_empty(), 3.0)
	var ok2 := _sti("splits") - sp0 >= 2 and _got(0) + _got(1) + _got(2) > 0.1
	_say("lh17_aw 七彩棱光 %s：分光 %d 次（第二面镜再分）· 三根合计 %.2f" % [_pf(ok2), _sti("splits") - sp0, _got(0) + _got(1) + _got(2)])
	# 不坏：4 秒、−75%、碎开留晶刺
	if not await _prep(3.0, true):
		return
	var q0: int = _sti("q_cast")
	kit.call("press", 2)
	await _until(func() -> bool: return _sti("q_cast") > q0, 2.0)
	var st := float(kit.get("_shell_t"))
	var sh0: int = _sti("shatter")
	await _until(func() -> bool: return _sti("shatter") > sh0, 6.0)
	await _snaps("lh17_aq", 2, 0.3)
	await s.call("wait", 1.0)
	var ok3 := st > 3.5 and _sti("spike_hits") >= 1
	_say("lh17_aw 不坏 %s：金身 %.1f 秒 · 晶刺命中 %d · 中间木桩 %.2f" % [_pf(ok3), st, _sti("spike_hits"), _got(1)])


# ---------- 终结 ----------

func _end() -> void:
	var dk := _dk()
	if not await _prep(8.0, true):
		return
	var ak := _ak()
	var fr: Node = player.get("fruit")
	kit.call("press", 3)
	var t := 0.0
	var shot := 0
	while bool(fr.get("active")) and t < 7.0:
		await s.call("wait", 0.15)
		t += 0.15
		if shot < 12:
			await s.call("snap", "lh17_fin_%d" % shot)
			shot += 1
	await s.call("snap", "lh17_fin_after")
	var g1 := _got(1)
	var want := 2.1 * dk * ak
	var ok := not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and g1 >= want * 0.75 and int(_st("fin_land")) >= 1
	_say("lh17_end 万华镜狱 %s：%.1f 秒后传承收掉（原因 %s）· 中间木桩 %.2f（应 ≈ %.2f）· 光 + 塌合计 %.2f 单位" % [_pf(ok), t, str(fr.get("last_end")), g1, want,
			float(_st("fin_u"))])


# ---------- 远端 ----------

func _net() -> void:
	if not await _prep(8.0):
		return
	var look: GDScript = load("res://scripts/inherit/liuli_huti/look_liuli_huti.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	look.call("attach_half", vh, false)
	await s.call("wait", 0.6)
	var body_ok := vh.get_node_or_null("LhShield") != null
	look.call("set_form", vh, true, false)
	await s.call("wait", 0.3)
	var shell_ok := vh.get_node_or_null("LhShield") != null and bool(vh.get_node("LhShield").get("_shell_on"))
	var g := Vector3(c.x, gy, c.z)
	var dm := Proj.aim_of(_d(1))
	var seq: Array = [
		[0.0, Kit.FX_EAT, vh.global_position + Vector3.UP, Vector3.UP, 0.0],
		[0.3, Kit.FX_M1, c - f * 3.0, f, 1.0],
		[0.2, Kit.FX_M1, c - f * 3.0, f, 2.0],
		[0.2, Kit.FX_PANE, g - f * 3.0, f, 6.0 + 10.0 * 7.0],
		[0.4, Kit.FX_PANE_HIT, g - f * 3.0 + Vector3.UP * 1.7, f, 0.0],
		[0.2, Kit.FX_BOLT, c - f * 8.0, f, 5.0],
		[0.2, Kit.FX_SPLIT, g - f * 3.0 + Vector3.UP * 1.7, f, 3.0 + 200.0],
		[0.3, Kit.FX_BLOCK, c - f * 2.0, f, 0.0],
		[0.2, Kit.FX_SHELL, c - side * 3.0, Vector3.UP, 2.5],
		[0.3, Kit.FX_SHATTER, c - side * 3.0, Vector3.UP, 4.5],
		[0.2, Kit.FX_CAGE, g + side * 4.0, Vector3.UP, 6.0],
		[0.2, Kit.FX_PANE, g + side * 4.0 + f * 6.0, f, 4.0 + 10.0 * 8.0 + 2000.0],
		[0.2, Kit.FX_BEAM, c - f * 4.0, f * 8.0, 1.0],
		[0.3, Kit.FX_AWK, g - side * 3.0, Vector3.UP, 8.0],
		[0.2, Kit.FX_SPIKES, g + f * 4.0, Vector3.UP, 3.0 + 100.0 + 1000.0],
		[0.3, Kit.FX_FIN_DOME, g + f * 2.0, Vector3.UP, 7.0],
		[0.2, Kit.FX_PANE, g + f * 2.0 + Vector3(1, 0, 0) * 3.6 + Vector3.UP * 3.4, Vector3(1, 0, 0), 3.0 + 10.0 * 9.0 + 1000.0 + 2000.0 + 4000.0],
		[0.5, Kit.FX_FIN_CRUSH, g + f * 2.0 + Vector3.UP * 1.8, Vector3.UP, 7.5],
		[0.3, Kit.FX_PANE_END, g - f * 3.0 + Vector3.UP * 1.75, Vector3.UP, 7.0],
		[0.1, Kit.FX_END, c - side * 3.0 - f * 2.0, Vector3.UP, 0.0],
	]
	var shot := 0
	var pane_seen := false
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		if int(e[1]) == Kit.FX_PANE and not pane_seen:
			await s.call("wait", 0.05)
			pane_seen = s.get_tree().get_nodes_in_group(LhPane.GROUP).size() >= 1
		if int(e[1]) in [Kit.FX_PANE, Kit.FX_SPLIT, Kit.FX_SHATTER, Kit.FX_BEAM, Kit.FX_FIN_CRUSH]:
			await s.call("wait", 0.1)
			await s.call("snap", "lh17_net_%d" % shot)
			shot += 1
	look.call("set_half_aw", vh, true)
	await s.call("wait", 0.3)
	var aw_ok := vh.get_node_or_null("LhShield") != null and bool(vh.get_node("LhShield").get("aw"))
	look.call("detach_half", vh, 0.3)
	await _until(func() -> bool: return s.get_tree().get_nodes_in_group(LhFx.GROUP).is_empty(), 9.0)
	await s.call("wait", 0.3)
	var left := s.get_tree().get_nodes_in_group(LhFx.GROUP).size() + s.get_tree().get_nodes_in_group(LhPane.GROUP).size()
	var gone := vh.get_node_or_null("LhShield") == null and vh.get_node_or_null("LhShield_out") == null
	vh.queue_free()
	_say("lh17_net %s：木偶外形 %s · 金身壳 %s · 远端镜子 %s · 换觉醒 %s · 远端画面 %d 条放完 · 收完后剩下的节点 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and shell_ok and pane_seen and aw_ok and left == 0 and gone), str(body_ok), str(shell_ok), str(pane_seen), str(aw_ok), seq.size(), left, str(gone)])
