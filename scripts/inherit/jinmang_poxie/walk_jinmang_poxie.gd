extends RefCounted
## 上古传承「金芒破邪」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=jp26_look,jp26_e,jp26_3c,jp26_nail,jp26_z,jp26_q,jp26_r,jp26_aw,jp26_end,jp26_net --touch
## 试剑台、面前三个木桩（地上的 kind 0）。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_jp26_*.jpg。
## 断言量的是机制本身：按住 E 扫屏点星（扫过才点、同一个人扫两次 2 枚、满 4 不再加）、镜头收窄、松手追踪（侧移 3 米照中）、每一下都带破防；
## 打空的钉在地上、两钉之间连链、碰链 0.15；Z 落点预警期不掉血、0.6；Q 拽到链上；R 星阵预警 0.5 秒、1.0 + 钉子补射；觉醒；终结收掉；远端画面不报错。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/jinmang_poxie/kit_jinmang_poxie.gd")
const JpFx := preload("res://scripts/inherit/jinmang_poxie/jp_fx.gd")
const JpBody := preload("res://scripts/inherit/jinmang_poxie/jp_body.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "jinmang_poxie"
const TAGS := ["jp26_look", "jp26_e", "jp26_3c", "jp26_nail", "jp26_z", "jp26_q", "jp26_r", "jp26_chain", "jp26_aw", "jp26_end", "jp26_net", "jp26_film"]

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


func _near(v: float, want: float, tol := 0.15) -> bool:
	return absf(v - want) <= maxf(want * tol, 0.03)


func _base_hp() -> void:
	_h0.clear()
	for i in 3:
		_h0.append(float(_d(i).get("hp")))


func _got(i: int) -> float:
	return (float(_h0[i]) - float(_d(i).get("hp"))) / _hb()


func _st(k: String) -> Variant:
	return (kit.get("stat") as Dictionary).get(k, 0)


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
	for pair: Array in [["jp26_look", _look], ["jp26_e", _e], ["jp26_nail", _nail], ["jp26_z", _z], ["jp26_q", _q], ["jp26_r", _r],
			["jp26_chain", _chain], ["jp26_aw", _aw], ["jp26_end", _finisher], ["jp26_film", _film], ["jp26_net", _net]]:
		if only.has(str(pair[0])) or (str(pair[0]) == "jp26_e" and only.has("jp26_3c")):
			await (pair[1] as Callable).call()
	_say("jp26 总 %s（PASS %d / FAIL %d）" % ["PASS" if all_ok else "FAIL", npass, nfail])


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
	var ok := kit != null and str(kit.name) == "JinmangPoxieKit"
	if not ok:
		_say("jp26 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		nfail += 1
	return ok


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
	s.call("_reset")
	s.call("_keep_fruit_t")
	if aw:
		player.get("air").set("awake_t", maxf(float(player.get("air").get("awake_t")), 9.0))
	kit.call("_clear_all")
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	s.call("_park", dist)
	await s.call("wait", 0.45)
	await _wait_idle()
	_base_hp()
	return true


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await s.call("wait", gap)


func _wait_stat(key: String, want: int, limit := 4.0) -> void:
	var t0 := Time.get_ticks_msec()
	while int(_st(key)) < want and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


func _wait_idle(limit := 2.5) -> void:
	var air: Node = player.get("air")
	var t0 := Time.get_ticks_msec()
	while int(air.get("state")) != 0 and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


func _wait_darts(limit := 4.0) -> void:
	var t0 := Time.get_ticks_msec()
	while not (kit.get("_darts") as Array).is_empty() and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await s.get_tree().process_frame


## 镜头从眼睛那里对准 t（再偏 off 度），按住 sec 秒（touch_look = 玩家在拖镜头）
func _aim_cam(t: Node3D, off: float, sec: float) -> void:
	var cam: Node = player.get("cam")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		var c3 := (player as Node3D).get_viewport().get_camera_3d()
		if c3 != null and t != null:
			var v := Proj.aim_of(t) - c3.global_position
			cam.set("yaw", atan2(-v.x, -v.z) + deg_to_rad(off))
			cam.set("pitch", atan2(v.y, Vector2(v.x, v.z).length()))
		cam.call("touch_look")
		await s.get_tree().process_frame


# ---------- 常驻外形 ----------

func _look() -> void:
	if not await _prep(6.0):
		return
	await s.call("wait", 0.7)
	await _snaps("jp26_look", 3, 0.25)
	var hero: Node3D = player.get("hero")
	var b := JpBody.of(hero)
	var disc_ok := b != null and b.get("_disc") != null and (b.get("_disc") as Node3D).global_position.distance_to(player.call("center")) < 1.6
	var tals := (b.get("_tals") as Array).size() if b != null else 0
	var tips: Array = b.call("tips") if b != null else []
	var span := 0.0
	for p: Vector3 in tips:
		span = maxf(span, p.distance_to((b.get("_disc") as Node3D).global_position))
	_say("jp26_look 平时 %s：外形 %s · 背后星盘 %s（星尖离盘心 %.2f 米 ≈ 0.6）· 额前星 %s · 黄符 %d 张" % [_pf(b != null and disc_ok and tals == 2 and span >= 0.5 and b.get("_brow") != null),
			str(b != null), str(disc_ok), span, str(b.get("_brow") != null if b != null else false), tals])
	await _keep(true)
	await s.call("wait", 0.5)
	s.call("_park", 6.0)
	await s.call("wait", 0.4)
	await _snaps("jp26_look_aw", 2, 0.25)
	b = JpBody.of(hero)
	_say("jp26_look 觉醒 %s：日曜配色 %s" % [_pf(b != null and bool(b.get("aw"))), str(b.get("aw") if b != null else false)])
	s.call("flush")


# ---------- E / 3C：按住扫屏点星 → 松手追踪齐射 ----------

func _e() -> void:
	if not await _prep(11.0):
		return
	var dk := _dk()
	var cam: Node = player.get("cam")
	# 先对着左边那根（准星离中间那根远一点），再按住
	await _aim_cam(_d(0), 0.0, 0.3)
	kit.call("press", 0)
	await _aim_cam(_d(0), 0.0, 0.35)
	var rq: Dictionary = cam.get("req")
	var cam_ok := absf(float(rq["fov"]) + 8.0) < 1.2 and float(rq["dist"]) < 0.9
	var form := (int(kit.call("net_bits")) & (1 << 17)) != 0
	await s.call("snap", "jp26_3c_0")
	# 扫到中间 → 右边 → 回中间（第二枚）→ 左边（满 4 了，不再加）
	await _aim_cam(_d(1), 0.0, 0.3)
	await _aim_cam(_d(2), 0.0, 0.3)
	await s.call("snap", "jp26_3c_1")
	await _aim_cam(_d(1), 0.0, 0.3)
	await s.call("snap", "jp26_3c_2")
	var total4 := int(kit.call("paint_total"))
	await _aim_cam(_d(2), 0.0, 0.25)
	await _aim_cam(_d(0), 0.0, 0.3)
	var total_after := int(kit.call("paint_total"))
	var painted_mid := JpFx.paint_count(_d(1))
	var cd_before := float((kit.get("cds") as Array)[0])
	_say("jp26_3c ① 扫屏点星 %s：镜头 fov %.1f（−8）dist %.2f · 形态位 %s · 扫了左 / 中 / 右 / 中 = %d 枚（应 4）· 再扫左边还是 %d（满了）· 中间那根头上 %d 颗（应 2）· 点星时没进冷却 %s · E 键字「%s」" % [
			_pf(cam_ok and form and total4 == 4 and total_after == 4 and painted_mid == 2 and cd_before <= 0.0), float(rq["fov"]), float(rq["dist"]), str(form), total4, total_after,
			painted_mid, str(cd_before <= 0.0), str(kit.call("touch_text", 0))])
	# 松手：四道追踪星芒；中间那根马上往旁边挪 3 米（追踪照中）
	var brk0 := int(_st("brk_hits"))
	kit.call("release", 0)
	await s.call("wait", 0.15)
	_d(1).position += _side() * 3.0
	await _snaps("jp26_e", 4, 0.1)
	await _wait_darts()
	await s.call("wait", 0.2)
	var g0 := _got(0)
	var g1 := _got(1)
	var g2 := _got(2)
	var brk := int(_st("brk_hits")) - brk0
	var hits := int(round((g0 + g1 + g2) / (Kit.E_U * dk)))
	var ok := _near(g1, 2.0 * Kit.E_U * dk, 0.2) and _near(g0, Kit.E_U * dk, 0.2) and _near(g2, Kit.E_U * dk, 0.2) and brk == hits and float((kit.get("cds") as Array)[0]) > 5.0
	_say("jp26_e ② 松手齐射 %s：左 %.2f · 中（侧移 3 米）%.2f（2 枚）· 右 %.2f（每枚 %.2f）· 破防的下数 %d / 命中 %d（每一下都带 brk）· 松手才进冷却 %.1f" % [_pf(ok), g0, g1, g2,
			Kit.E_U * dk, brk, hits, float((kit.get("cds") as Array)[0])])
	s.call("_reset")
	s.call("flush")


# ---------- 星芒钉 / 星链：点按往前射空 → 钉地上 → 两钉连链 → 碰链 0.15 ----------

func _nail() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	# 镜头转开（前面没人），点按 E：3 道往前、落地成钉
	await _aim_cam(_d(1), 70.0, 0.3)
	var h0 := int(_st("dart_hits"))
	kit.call("press", 0)
	kit.call("release", 0)
	await s.call("wait", 0.3)
	await _wait_darts()
	await s.call("wait", 0.2)
	var nails := int(kit.call("nails_n"))
	var links := int(kit.call("links_n"))
	var dh := int(_st("dart_hits")) - h0
	await s.call("snap", "jp26_nail_0")
	_say("jp26_nail ① 打空成钉 %s：点按 3 道 = 打中 %d + 钉了 %d 枚（合计应 3、钉 ≥ 2）· 连链 %d 根" % [_pf(nails + dh == 3 and nails >= 2 and links >= 1), dh, nails, links])
	# 中间木桩两边各钉一枚（相距 6 米）→ 链从木桩身上穿过
	kit.call("_clear_all")
	_base_hp()
	var c: Vector3 = _d(1).global_position
	var f := _fwd()
	kit.call("jp_nails", [c - f * 3.0, c + f * 3.0])
	await s.call("wait", 0.4)
	await s.call("snap", "jp26_nail_link")
	await s.call("wait", 0.8)
	var gl := _got(1)
	_say("jp26_nail ② 碰链 %s：链上的木桩 %.2f（0.15 × 1 秒一次，应 %.2f~%.2f）· 碰链 %d 次" % [_pf(gl >= Kit.LINK_U * dk * 0.9 and gl <= Kit.LINK_U * dk * 2.1),
			gl, Kit.LINK_U * dk, Kit.LINK_U * dk * 2.0, int(_st("link_hits"))])
	s.call("flush")


# ---------- Z 破邪钉：落点预警期不掉血、0.6、钉成大钉 ----------

func _z() -> void:
	if not await _prep(12.0):
		return
	var dk := _dk()
	var z0 := int(_st("z_land"))
	kit.call("press", 1)
	await s.call("wait", 0.45)
	var early := _got(1)
	await s.call("snap", "jp26_z_warn")
	await _wait_stat("z_land", z0 + 1, 2.0)
	await _snaps("jp26_z", 3, 0.1)
	var g1 := _got(1)
	_say("jp26_z 破邪钉 %s：0.45 秒时 %.2f（还在飞，应 0）· 木桩 %.2f（应 %.2f）· 钉成大钉 %s" % [_pf(early < 0.01 and _near(g1, Kit.Z_U * dk, 0.15) and int(kit.call("nails_n")) >= 1),
			early, g1, Kit.Z_U * dk, str(int(kit.call("nails_n")) >= 1)])
	s.call("flush")


# ---------- Q 星链：链边 1.5 米内的木桩被拽到链上、0.25 ----------

func _q() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	var c: Vector3 = _d(1).global_position
	var f := _fwd()
	var sd := _side()
	# 三枚钉：一根链在木桩侧边 1.2 米
	kit.call("jp_nails", [c + sd * 1.2 - f * 3.5, c + sd * 1.2 + f * 3.5, c + sd * 7.0])
	await s.call("wait", 0.15)
	_base_hp()
	var p0: Vector3 = _d(1).global_position
	var q0 := int(_st("q_cast"))
	kit.call("press", 2)
	await _wait_stat("q_cast", q0 + 1, 1.5)
	await _snaps("jp26_q", 3, 0.1)
	await s.call("wait", 0.2)
	var moved := Vector2(_d(1).global_position.x - p0.x, _d(1).global_position.z - p0.z).length()
	var g1 := _got(1)
	_say("jp26_q 星链 %s：拽了 %d 个 · 木桩往链上挪了 %.2f 米（应 ≈ 1.2）· 木桩 %.2f（应 ≥ %.2f）· 链 %d 根" % [_pf(int(_st("q_pulled")) >= 1 and moved >= 0.8 and g1 >= Kit.Q_U * dk * 0.9),
			int(_st("q_pulled")), moved, g1, Kit.Q_U * dk, int(kit.call("links_n"))])
	s.call("_reset")
	s.call("flush")


# ---------- R 天罡破邪：预警期不掉血、1.0 + 钉子补射 ----------

func _r() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	var c: Vector3 = _d(1).global_position
	var sd := _side()
	kit.call("jp_nails", [c + sd * 9.0, c - sd * 9.0, c + _fwd() * 9.0])
	await s.call("wait", 0.15)
	_base_hp()
	var r0 := int(_st("r_land"))
	kit.call("press", 3)
	await s.call("wait", 0.6)
	var early := _got(1)
	await s.call("snap", "jp26_r_warn")
	await _wait_stat("r_land", r0 + 1, 2.0)
	await _snaps("jp26_r", 3, 0.1)
	await _wait_darts()
	await s.call("wait", 0.2)
	var g1 := _got(1)
	var want := Kit.R_U * dk
	_say("jp26_r 天罡破邪 %s：0.6 秒时 %.2f（预警中，应 0）· 阵心木桩 %.2f（1.0 + 钉子补射，应 %.2f~%.2f）" % [_pf(early < 0.01 and g1 >= want * 0.95 and g1 <= (Kit.R_U + 0.12) * dk * 1.05),
			early, g1, want, (Kit.R_U + 0.12) * dk])
	s.call("flush")


# ---------- 串联：点按打空 → 钉在地上 → Q 拍手把人拽上链 → R 星印 + 钉子补射 ----------

func _chain() -> void:
	if not await _prep(10.0):
		return
	var dk := _dk()
	# 三根木桩挪到中间那根身后一排（点按的三道都打空、钉在它前后）
	var c: Vector3 = _d(1).global_position
	await _aim_cam(_d(1), 0.0, 0.2)
	# 点按：往前射 3 道（打在木桩身上的那道算中、其余钉在后面）
	player.get("air").set("target", null)
	kit.call("press", 0)
	kit.call("release", 0)
	await _wait_darts()
	var n1 := int(kit.call("nails_n"))
	# 钉不够就补两枚在木桩两侧（链从它身边过）
	if n1 < 2:
		kit.call("jp_nails", [c + _side() * 1.0 - _fwd() * 4.0, c + _side() * 1.0 + _fwd() * 4.0])
	await s.call("wait", 0.2)
	_base_hp()
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
	kit.call("press", 2)
	await _wait_stat("q_cast", int(_st("q_cast")) + 1, 1.5)
	await s.call("wait", 0.4)
	await _wait_idle()
	var gq := _got(1)
	var r0 := int(_st("r_land"))
	kit.call("press", 3)
	await _wait_stat("r_land", r0 + 1, 2.5)
	await _wait_darts()
	await s.call("wait", 0.2)
	await s.call("snap", "jp26_chain_0")
	var gt := _got(1)
	_say("jp26_chain 钉 → 链 → 星印 %s：钉 %d 枚 · Q 后木桩 %.2f（拽 + 碰链）· R 后合计 %.2f（应 ≥ %.2f）" % [_pf(int(kit.call("nails_n")) >= 2 and gq >= Kit.Q_U * dk * 0.9 and gt >= gq + Kit.R_U * dk * 0.95),
			int(kit.call("nails_n")), gq, gt, gq + Kit.R_U * dk])
	s.call("_reset")
	s.call("flush")


# ---------- 觉醒：天罡星锁 8 枚 / 镇邪七星 / 星河链 ----------

func _aw() -> void:
	if not await _prep(11.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	kit.call("press", 0)
	for k in 4:
		for i in 3:
			await _aim_cam(_d(i), 0.0, 0.18)
	var tot := int(kit.call("paint_total"))
	var mid := JpFx.paint_count(_d(1))
	await s.call("snap", "jp26_ae_paint")
	kit.call("release", 0)
	await s.call("wait", 0.3)
	await _snaps("jp26_ae", 3, 0.1)
	await _wait_darts()
	await s.call("wait", 0.2)
	var g1 := _got(1)
	_say("jp26_aw E 天罡星锁 %s：点了 %d 枚（应 8）· 中间那根 %d 颗（≤ 3）· 中间木桩 %.2f（%d × %.2f）" % [_pf(tot == 8 and mid <= 3 and _near(g1, float(mid) * Kit.AE_U * dk * ak, 0.2)),
			tot, mid, g1, mid, Kit.AE_U * dk * ak])
	s.call("_reset")
	# 镇邪七星
	if not await _prep(10.0, true):
		return
	ak = _ak()
	kit.call("press", 1)
	await s.call("wait", 0.9)
	await _snaps("jp26_az", 3, 0.25)
	await s.call("wait", 2.8)
	var gz := _got(1)
	_say("jp26_aw Z 镇邪七星 %s：钉 %d 枚（应 ≥ 7）· 阵里的木桩 %.2f（应 ≤ %.2f、≥ 4 跳）· 跳 %d" % [_pf(int(_st("nails")) >= 7 and gz <= Kit.AZ_U * 6.0 * dk * ak * 1.02 + 0.01 and gz >= Kit.AZ_U * 4.0 * dk * ak),
			int(_st("nails")), gz, Kit.AZ_U * 6.0 * dk * ak, int(_st("seal_hits"))])
	s.call("flush")


# ---------- 终结 诛邪万芒 ----------

func _finisher() -> void:
	if not await _prep(9.0, true):
		return
	var dk := _dk()
	var ak := _ak()
	kit.call("press", 3)
	var fr: Node = player.get("fruit")
	await s.call("wait", 0.4)
	await _snaps("jp26_fin", 8, 0.2)
	var t := 2.0
	while bool(fr.get("active")) and t < 7.0:
		await s.call("wait", 0.1)
		t += 0.1
	await s.call("snap", "jp26_fin_after")
	var g1 := _got(1)
	var want := (Kit.F_RAIN_U * float(Kit.F_RAIN_N) + Kit.F_SEAL_U) * dk * ak
	var ok := not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and g1 >= want * 0.85
	_say("jp26_end 诛邪万芒 %s：%.1f 秒后传承收掉（原因 %s）· 木桩 %.2f（应 ≈ %.2f）· 万芒 %d 下 · 星印砸中 %d" % [_pf(ok), t, str(fr.get("last_end")), g1, want,
			int(_st("fin_rain_hits")), int(_st("fin_hits"))])
	s.call("flush")


# ---------- 逐帧总览（看画面用，不断言）----------

func _film() -> void:
	# E：点两个、松手
	if await _prep(11.0):
		kit.call("press", 0)
		await _aim_cam(_d(0), 0.0, 0.3)
		await s.call("snap", "jp26_film_e_0")
		await _aim_cam(_d(1), 0.0, 0.3)
		await s.call("snap", "jp26_film_e_1")
		await _aim_cam(_d(2), 0.0, 0.3)
		await s.call("snap", "jp26_film_e_2")
		kit.call("release", 0)
		for k in 6:
			await s.call("wait", 0.06)
			await s.call("snap", "jp26_film_e_%d" % (k + 3))
		await s.call("wait", 0.6)
		s.call("flush")
	for p: Array in [["z", 1, false, 12.0, 0.15, 8, 0.1], ["q", 2, false, 10.0, 0.15, 5, 0.12], ["r", 3, false, 10.0, 0.2, 8, 0.1],
			["az", 1, true, 10.0, 0.3, 6, 0.2], ["fin", 3, true, 9.0, 0.25, 12, 0.16]]:
		if not await _prep(float(p[3]), bool(p[2])):
			return
		if str(p[0]) == "q" or str(p[0]) == "r":
			var c: Vector3 = _d(1).global_position
			kit.call("jp_nails", [c + _side() * 1.2 - _fwd() * 3.5, c + _side() * 1.2 + _fwd() * 3.5, c - _side() * 6.0])
			await s.call("wait", 0.3)
		kit.call("press", int(p[1]))
		await s.call("wait", float(p[4]))
		await _snaps("jp26_film_" + str(p[0]), int(p[5]), float(p[6]))
		await s.call("wait", 0.8)
		s.call("flush")
	_say("jp26_film 逐帧总览拍完")


# ---------- 远端 ----------

func _net() -> void:
	if not await _prep(8.0):
		return
	var look: GDScript = load("res://scripts/inherit/jinmang_poxie/look_jinmang_poxie.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f := _fwd()
	var side := _side()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	look.call("attach_half", vh, false)
	await s.call("wait", 0.6)
	var body_ok := JpBody.of(vh) != null
	look.call("set_form", vh, true, false)
	await s.call("wait", 0.2)
	var form_ok: bool = JpBody.of(vh) != null and bool(JpBody.of(vh).get("_paint"))
	look.call("set_form", vh, false, false)
	var g := Vector3(c.x, gy, c.z)
	var dm := Proj.aim_of(_d(1))
	var from := c - f * 8.0 + Vector3.UP * 0.5
	var seq: Array = [
		[0.0, Kit.FX_EAT, vh.global_position + Vector3.UP, Vector3.UP, 0.0],
		[0.2, Kit.FX_PAINT, dm, Vector3.UP, 2.0],
		[0.3, Kit.FX_DART, from, (f + Vector3.UP * 0.3).normalized(), 1.0],
		[0.05, Kit.FX_DART, from, f, 0.0],
		[0.4, Kit.FX_NAIL, g + side * 3.0, Vector3.UP, 4.0],
		[0.1, Kit.FX_NAIL, g - side * 3.0, Vector3.UP, 104.0],
		[0.2, Kit.FX_LINK, g + side * 3.0 + Vector3.UP, -side * 6.0, 3.0],
		[0.3, Kit.FX_SEAL_WARN, g + f * 3.0, Vector3.UP, 6.0 + 85.0],
		[0.5, Kit.FX_SEAL, g + f * 3.0, Vector3.UP, 6.0 + 500.0],
		[0.6, Kit.FX_BREAK, dm, -f, 0.0],
		[0.2, Kit.FX_THROW, from, g - from, 50.0],
		[0.6, Kit.FX_SEAL, g, Vector3.UP, 3.0],
		[0.3, Kit.FX_NAIL_END, g + side * 3.0, Vector3.UP, 1.0],
		[0.2, Kit.FX_AWK, c - side * 3.0, Vector3.UP, 8.0],
		[0.3, Kit.FX_FIN_SUN, g + Vector3.UP * 12.0, -Vector3.UP * 12.0, 1.0],
		[1.0, Kit.FX_FIN_RAIN, g, Vector3.UP, 8.0],
		[0.6, Kit.FX_SEAL, g, Vector3.UP, 6.0 + 200.0 + 1000.0],
		[0.4, Kit.FX_END, vh.global_position + Vector3.UP, Vector3.UP, 0.0],
	]
	var shot := 0
	var paint_ok := false
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		if int(e[1]) == Kit.FX_PAINT:
			await s.call("wait", 0.05)
			paint_ok = JpFx.paint_count(_d(1)) == 2
		if int(e[1]) in [Kit.FX_DART, Kit.FX_LINK, Kit.FX_SEAL, Kit.FX_FIN_SUN]:
			await s.call("wait", 0.15)
			await s.call("snap", "jp26_net_%d" % shot)
			shot += 1
	look.call("set_half_aw", vh, true)
	await s.call("wait", 0.3)
	var aw_ok := JpBody.of(vh) != null and bool(JpBody.of(vh).get("aw"))
	look.call("detach_half", vh, 0.3)
	await s.call("wait", 6.0)
	var left := s.get_tree().get_nodes_in_group(JpFx.GROUP).size()
	var gone := vh.get_node_or_null("JpBody") == null and vh.get_node_or_null("JpBody_out") == null
	vh.queue_free()
	s.call("flush")
	_say("jp26_net %s：木偶外形 %s · 点星形态 %s · 远端点星挂上 %s · 换觉醒 %s · 远端画面 %d 条放完 · 6 秒后剩下的节点 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and form_ok and paint_ok and aw_ok and left == 0 and gone), str(body_ok), str(form_ok), str(paint_ok), str(aw_ok), seq.size(), left, str(gone)])
