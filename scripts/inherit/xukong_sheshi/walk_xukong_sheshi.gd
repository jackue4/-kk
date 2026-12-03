extends RefCounted
## 上古传承「虚空摄石」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=xs21_look,xs21_e,xs21_z,xs21_3c,xs21_portal,xs21_q,xs21_r,xs21_aw,xs21_end,xs21_net --touch
## 试剑台、面前三个木桩。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_xs21_*.jpg。
## 断言量的是机制：吃下去给 3 颗紫晶；投石按颗数打、耗石头、没石头按不出；一对门的位置（入口身前 3 米、出口在目标身后）、5 秒后合上；
##   穿门（碰到入口 → 出口外 1.6 米、速度原样带出、0.4 秒内不重复穿、镜头 warp_follow）、闪现进门扣一次闪现；石头穿门从目标背后打中；
##   摄石的坑 / 补石头 / 拽人；坍缩按石头数；觉醒三招；终结 2.1 收掉传承；远端画面 17 个号都放一遍、节点收干净。
## 故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/xukong_sheshi/kit_xukong_sheshi.gd")
const XsFx := preload("res://scripts/inherit/xukong_sheshi/xs_fx.gd")
const XsRift := preload("res://scripts/inherit/xukong_sheshi/xs_rift.gd")
const XsStone := preload("res://scripts/inherit/xukong_sheshi/xs_stone.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const Combat := preload("res://scripts/combat.gd")
const ID := "xukong_sheshi"
const TAGS := ["xs21_look", "xs21_e", "xs21_z", "xs21_3c", "xs21_portal", "xs21_q", "xs21_r", "xs21_aw", "xs21_end", "xs21_net"]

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


func _pdist(i: int) -> float:
	var p: Vector3 = player.call("center")
	var a := Proj.aim_of(_d(i))
	return Vector2(a.x - p.x, a.z - p.z).length()


func _side() -> Vector3:
	var f: Vector3 = player.get("cam").call("flat_forward")
	return f.cross(Vector3.UP).normalized()


func _pairs() -> Array:
	return kit.get("_pairs")


func _rift(pair: Dictionary, key: String) -> Node3D:
	return (pair[key] as WeakRef).get_ref() as Node3D


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("xs21_look"):
		await _look()
	if only.has("xs21_e"):
		await _e()
	if only.has("xs21_z") or only.has("xs21_3c"):
		await _z3c()
	if only.has("xs21_portal"):
		await _portal()
	if only.has("xs21_q"):
		await _q()
	if only.has("xs21_r"):
		await _r()
	if only.has("xs21_aw"):
		await _aw()
	if only.has("xs21_end"):
		await _finisher()
	if only.has("xs21_net"):
		await _net()
	_say("xs21 总 %s（PASS %d / FAIL %d）" % ["PASS" if all_ok else "FAIL", npass, nfail])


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
	await _cwait(0.2)


func _keep(aw: bool) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "XukongSheshiKit"
	if not ok:
		_say("xs21 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		nfail += 1
	return ok


func _prep(dist: float, aw := false, stones := 3) -> bool:
	if not await _keep(aw):
		return false
	var air: Node = player.get("air")
	if not aw and float(air.get("awake_t")) > 0.0:
		air.call("end_awaken")
		var g := 0
		while g < 60 and float(air.get("awake_t")) > 0.0:
			g += 1
			await s.get_tree().process_frame
		await _cwait(0.2)
		kit = player.get("kit")
	s.call("_reset")
	s.call("_keep_fruit_t")
	if aw:
		air.set("awake_t", maxf(float(air.get("awake_t")), 8.0))
	kit.call("_pairs_end_all")
	kit.call("_set_stones", stones)
	for i in 4:
		(kit.get("cds") as Array)[i] = 0.0
		(kit.get("cds_aw") as Array)[i] = 0.0
	player.set("dash_n", 3.0)
	s.call("_park", dist)
	_face_dummy()
	await _cwait(0.6)
	_base_hp()
	return true


func _face_dummy() -> void:
	var cam: Node = player.get("cam")
	var d: Vector3 = (_d(1).get("home") as Vector3) - (player.get("global_position") as Vector3)
	d.y = 0.0
	if cam == null or d.length_squared() < 0.01:
		return
	cam.call("snap", atan2(-d.x, -d.z), float(cam.get("PITCH_DEFAULT")), float(cam.get("zoom")))
	cam.set("lock", null)      # 上一条留下的镜头锁定会让 pick_target 先认它（锁定还会把镜头拉远到 15 米）：清掉，目标交给 air.target
	player.get("air").set("target", _d(1))
	var th: Variant = player.get("threat")
	if th is Dictionary:
		(th as Dictionary).clear()      # 「最近打过我的」优先：上一条挨过打的侧边木桩别抢目标


## 等到条件成立（最多 max_s 秒真实时间）：机器忙、帧率低的时候按条件等，别按时间掐
func _until(cond: Callable, max_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(max_s * 1000.0):
		if bool(cond.call()):
			return true
		await s.get_tree().process_frame
	return false


## 按战斗时间等（战斗时钟每帧最多走 1/30 秒：机器忙、帧率低时比真实时间慢 —— 招式 / 雾 / 池都按它走，量的时候也按它等）
func _cwait(sec: float) -> void:
	var acc := 0.0
	while acc < sec:
		await s.get_tree().process_frame
		acc += Combat.cdt(s.get_process_delta_time())


func _snaps(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("snap", "%s_%d" % [tag, k])
		await _cwait(gap)


# ---------- 常驻外形：3 颗紫晶 + 掌心黑洞；觉醒 6 颗 ----------

func _look() -> void:
	if not await _prep(6.0, false, 3):
		return
	await _cwait(0.5)
	await _snaps("xs21_look", 3, 0.3)
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("XsBody")
	var cn := (body.get("_crys") as Array).size() if body != null else -1
	var vd: Node = body.get("_void") if body != null else null
	_say("xs21_look 平时 %s：外形 %s · 紫晶 %d 颗（应 3）· 掌心黑洞 %s" % [_pf(body != null and cn == 3 and vd != null), str(body != null), cn, str(vd != null)])
	await _keep(true)
	await _cwait(0.5)
	s.call("_park", 6.0)
	_face_dummy()
	await _cwait(0.5)
	await _snaps("xs21_look_aw", 2, 0.3)
	body = hero.get_node_or_null("XsBody")
	var cn2 := (body.get("_crys") as Array).size() if body != null else -1
	_say("xs21_look 觉醒 %s：换星渊 %s · 紫晶 %d 颗（觉醒开场补满 6）" % [_pf(body != null and bool(body.get("aw")) and cn2 == 6), str(body.get("aw") if body != null else false), cn2])
	s.call("flush")


# ---------- E 投石：3 颗 0.9、耗石头、无石按不出 ----------

func _e() -> void:
	if not await _prep(12.0, false, 3):
		return
	var dk := _dk()
	var ec0 := int(_st("e_cast"))
	kit.call("press", 0)
	await _cwait(0.25)
	await _snaps("xs21_e", 4, 0.06)
	await _until(func() -> bool: return int(_st("e_cast")) > ec0 and (kit.get("_flying") as Array).is_empty() and (kit.get("_evs") as Array).is_empty(), 3.0)
	var g1 := _got(1)
	var left := int(kit.get("stones"))
	(kit.get("cds") as Array)[0] = 0.0
	var ns0 := int(_st("no_stone"))
	var cast0 := int(_st("e_cast"))
	kit.call("press", 0)
	await _cwait(0.3)
	var denied := int(_st("no_stone")) == ns0 + 1 and int(_st("e_cast")) == cast0
	var ok := _near(g1, Kit.E_U * 3.0 * dk, 0.2) and left == 0 and denied
	_say("xs21_e 投石 %s：3 颗打中间木桩 %.2f（应 %.2f）· 紫晶 3 → %d · 没石头再按：被拒 %s" % [_pf(ok), g1, Kit.E_U * 3.0 * dk, left, str(denied)])
	s.call("flush")


# ---------- Z 裂隙 / 3C 穿门 ----------

func _z3c() -> void:
	if not await _prep(10.0, false, 0):
		return
	kit.call("press", 1)
	await _cwait(0.15)
	await s.call("snap", "xs21_z_open")
	await _cwait(0.3)
	await _snaps("xs21_z", 2, 0.25)
	var pairs := _pairs()
	var ok_pos := false
	var in_d := -1.0
	var out_d := -1.0
	var rin: Node3D = null
	var rout: Node3D = null
	if pairs.size() == 1:
		rin = _rift(pairs[0], "in")
		rout = _rift(pairs[0], "out")
		if rin != null and rout != null:
			in_d = rin.global_position.distance_to(player.call("center"))
			var dm := Proj.aim_of(_d(1))
			out_d = rout.global_position.distance_to(dm)
			var pc: Vector3 = player.call("center")
			var behind := (rout.global_position - dm).dot(dm - pc) > 0.0
			ok_pos = absf(in_d - Kit.Z_IN_AHEAD) < 0.8 and absf(out_d - Kit.Z_BEHIND) < 1.2 and behind
	_say("xs21_z 裂隙 %s：一对门 %d · 入口离人 %.1f 米（应 3）· 出口离木桩 %.1f 米、在木桩身后（应 4）" % [_pf(ok_pos and bool(rin.call("is_open"))), pairs.size(), in_d, out_d])
	# 3C：以 12 米/秒走进入口 → 出口外 1.6 米冲出来、速度带出；0.4 秒内不重复穿
	var pass0 := int(_st("pass_n"))
	var n_in: Vector3 = rin.get("normal")
	var off: Vector3 = (player.call("center") as Vector3) - (player.get("global_position") as Vector3)
	player.set("global_position", rin.global_position + n_in * 1.0 - off)
	player.set("velocity", -n_in * 12.0)
	await s.get_tree().process_frame
	await s.get_tree().process_frame
	await s.call("snap", "xs21_3c_pass")
	var cam: Node = player.get("cam")
	var warp: Vector3 = cam.get("_warp_off") if cam.get("_warp_off") is Vector3 else Vector3.ZERO
	var out_dist := float(_st("pass_out_d"))
	warp = Vector3.FORWARD * float(_st("pass_jump"))      # 穿门那一下挪了多远（镜头 warp_follow 的偏移就是它）
	var sp := float(_st("pass_speed"))
	var vel: Vector3 = kit.get("_pass_vel")      # 穿门那一下给的速度（之后 0.35 秒 drive_move 按它冲）
	var n_out: Vector3 = rout.get("normal")
	var along := vel.normalized().dot(n_out) if vel.length() > 0.5 else 0.0
	# 马上再塞回入口：0.4 秒内不重复穿
	player.set("global_position", rin.global_position + n_in * 1.0 - off)
	await s.get_tree().process_frame
	var again := int(_st("pass_n")) - pass0
	await _cwait(0.2)
	await _snaps("xs21_3c_out", 2, 0.12)
	var ok3c := int(_st("pass_n")) - pass0 >= 1 and again == 1 and absf(out_dist - 1.6) < 0.3 and sp >= 11.5 and along > 0.7 and warp.length() > 10.0
	_say("xs21_3c 穿门 %s：穿了 %d 次（0.4 秒内再碰入口仍是 %d）· 出口外 %.1f 米（应 1.6）· 带出速度 %.1f 米/秒 · 朝出口方向 %.2f · 镜头滑过去 %.1f 米" % [
			_pf(ok3c), int(_st("pass_n")) - pass0, again, out_dist, sp, along, warp.length()])
	# 闪现进门：入口 2.5 米内按闪现 = 穿门、扣一次闪现（截图耗时，先重开一对门）
	(kit.get("cds") as Array)[1] = 0.0
	s.call("_park", 10.0)
	_face_dummy()
	await _cwait(0.2)
	kit.call("press", 1)
	await _cwait(0.6)
	pairs = _pairs()
	rin = _rift(pairs[0], "in") if not pairs.is_empty() else null
	if rin == null:
		_say("xs21_3c 闪现进门 %s：门没开" % _pf(false))
		return
	n_in = rin.get("normal")
	player.set("dash_n", 3.0)
	player.set("_blink_cd", 0.0)
	player.set("global_position", rin.global_position + n_in * 2.5 - off)
	player.set("velocity", Vector3.ZERO)
	await s.get_tree().process_frame
	await s.get_tree().process_frame      # process_frame 在节点 _process 之前发：等两帧 kit 才算过 near_in
	var bp0 := int(_st("blink_pass"))
	var dn0 := float(player.get("dash_n"))
	var txt := str(kit.call("btn_text", "dash"))
	var ok_b := bool(player.call("blink"))
	await s.get_tree().process_frame
	var ok_blink := ok_b and int(_st("blink_pass")) == bp0 + 1 and float(player.get("dash_n")) <= dn0 - 0.9 and txt == "入"
	_say("xs21_3c 闪现进门 %s：入口 2.5 米触屏字「%s」· 闪现进门 %d 次 · 闪现 %.1f → %.1f" % [_pf(ok_blink), txt, int(_st("blink_pass")) - bp0, dn0, float(player.get("dash_n"))])
	# 5 秒后门合上
	await _cwait(4.6)
	var gone := _pairs().is_empty() and XsRift.all(s.get_tree(), true).is_empty()
	var ages: Array = []
	for r: Node in XsRift.all(s.get_tree(), true):
		ages.append(snappedf(float(r.get("age")), 0.1))
	_say("xs21_z 门 5 秒合上 %s（剩 %d 对、门龄 %s）" % [_pf(gone), _pairs().size(), str(ages)])
	s.call("flush")


# ---------- 石头穿门：从木桩背后打中 ----------

func _portal() -> void:
	if not await _prep(11.0, false, 3):
		return
	var dk := _dk()
	kit.call("press", 1)
	await _cwait(0.55)
	(kit.get("cds") as Array)[0] = 0.0
	var port0 := int(_st("port_n"))
	var ph0 := int(_st("port_hits"))
	var ec1 := int(_st("e_cast"))
	kit.call("press", 0)
	await _cwait(0.3)
	await _snaps("xs21_portal", 5, 0.07)
	await _until(func() -> bool: return int(_st("e_cast")) > ec1 and (kit.get("_flying") as Array).is_empty() and (kit.get("_evs") as Array).is_empty(), 3.0)
	await _cwait(0.1)
	var g1 := _got(1)
	var ok := int(_st("port_n")) - port0 >= 2 and int(_st("port_hits")) - ph0 >= 2 and _near(g1, Kit.E_U * 3.0 * dk, 0.35)
	_say("xs21_portal 石头穿门 %s：穿门 %d 颗 · 从背后打中 %d 颗 · 中间木桩 %.2f（应 %.2f）" % [_pf(ok), int(_st("port_n")) - port0, int(_st("port_hits")) - ph0,
			g1, Kit.E_U * 3.0 * dk])
	s.call("flush")


# ---------- Q 摄石：3 个坑、紫晶 +3、拽近 ----------

func _q() -> void:
	if not await _prep(5.5, false, 0):
		return
	var dk := _dk()
	var dist0 := _pdist(1)
	var cr0 := int(_st("q_craters"))
	kit.call("press", 2)
	await _cwait(0.2)
	await s.call("snap", "xs21_q_warn")
	await _cwait(0.15)
	await _snaps("xs21_q", 3, 0.12)
	await _cwait(0.5)
	var st := int(kit.get("stones"))
	var g1 := _got(1)
	var pulled := dist0 - _pdist(1)
	var ok := int(_st("q_craters")) - cr0 == 3 and st == 3 and _near(g1, Kit.Q_U * dk) and pulled >= 2.0
	_say("xs21_q 摄石 %s：坑 %d 个（应 3）· 紫晶 0 → %d · 木桩 %.2f（应 %.2f）· 拽近 %.1f 米（≥ 2）" % [_pf(ok), int(_st("q_craters")) - cr0, st, g1, Kit.Q_U * dk, pulled])
	s.call("flush")


# ---------- R 坍缩：6 颗 1.08、石头清零；1 颗按不出 ----------

func _r() -> void:
	if not await _prep(10.0, false, 6):
		return
	var dk := _dk()
	var rc0 := int(_st("r_cast"))
	kit.call("press", 3)
	await _cwait(0.3)
	await _snaps("xs21_r", 6, 0.15)
	await _until(func() -> bool: return int(_st("r_cast")) > rc0 and (kit.get("_evs") as Array).is_empty(), 4.0)
	await _cwait(0.1)
	var g1 := _got(1)
	var want := (Kit.R_PULSE_U * 3.0 + Kit.R_U + Kit.R_PER * 6.0) * dk
	var ok := _near(g1, want, 0.2) and int(kit.get("stones")) == 0
	_say("xs21_r 坍缩 %s：6 颗 · 中间木桩 %.2f（应 %.2f = 三拍 0.3 + 0.6 + 0.18）· 石头清零 %s" % [_pf(ok), g1, want, str(int(kit.get("stones")) == 0)])
	if not await _prep(10.0, false, 1):
		return
	var ns0 := int(_st("no_stone"))
	var rc_deny := int(_st("r_cast"))
	kit.call("press", 3)
	await _cwait(0.4)
	_say("xs21_r 一颗石头 %s：被拒 %s" % [_pf(int(_st("no_stone")) == ns0 + 1 and int(_st("r_cast")) == rc_deny), str(int(_st("no_stone")) == ns0 + 1)])
	s.call("flush")


# ---------- 觉醒：星陨（6 颗不耗石头）/ 回廊（两对门、穿门回闪现）/ 万石归墟（6 坑 +6）----------

func _aw() -> void:
	if not await _prep(12.0, true, 6):
		return
	var dk := _dk()
	var ak := _ak()
	var st0 := int(kit.get("stones"))
	var ec2 := int(_st("e_cast"))
	kit.call("press", 0)
	await _cwait(0.25)
	await _snaps("xs21_ae", 4, 0.1)
	await _until(func() -> bool: return int(_st("e_cast")) > ec2 and (kit.get("_flying") as Array).is_empty() and (kit.get("_evs") as Array).is_empty(), 4.0)
	await _cwait(0.1)
	var ge := _got(0) + _got(1) + _got(2)
	var we := Kit.AE_U * 6.0 * dk * ak
	var ok_e := _near(ge, we, 0.3) and int(kit.get("stones")) == st0
	_say("xs21_aw E 星陨三连 %s：三根合计 %.2f（应 %.2f）· 紫晶不耗 %d → %d" % [_pf(ok_e), ge, we, st0, int(kit.get("stones"))])
	s.call("flush")
	if not await _prep(10.0, true, 0):
		return
	kit.call("press", 1)
	await _cwait(0.5)
	await s.call("snap", "xs21_az")
	var np := _pairs().size()
	var rin: Node3D = _rift(_pairs()[0], "in") if np > 0 else null
	var dn0 := 1.0
	var refund := false
	if rin != null:
		player.set("dash_n", dn0)
		var n_in: Vector3 = rin.get("normal")
		var off: Vector3 = (player.call("center") as Vector3) - (player.get("global_position") as Vector3)
		player.set("global_position", rin.global_position + n_in * 1.0 - off)
		await s.get_tree().process_frame
		await s.get_tree().process_frame
		refund = float(player.get("dash_n")) >= dn0 + 0.9
	_say("xs21_aw Z 虚空回廊 %s：门 %d 对（应 2）· 穿门回一次闪现 %s" % [_pf(np == 2 and refund), np, str(refund)])
	s.call("flush")
	if not await _prep(5.5, true, 0):
		return
	var cr0 := int(_st("q_craters"))
	kit.call("press", 2)
	await _cwait(0.4)
	await _snaps("xs21_aq", 3, 0.12)
	await _cwait(0.4)
	var ok_q := int(_st("q_craters")) - cr0 == 6 and int(kit.get("stones")) == 6
	_say("xs21_aw Q 万石归墟 %s：坑 %d 个（应 6）· 紫晶 %d（应 6）· 诊断 stat.stones %s · 待办 %d · 传承中 %s" % [_pf(ok_q), int(_st("q_craters")) - cr0, int(kit.get("stones")),
			str(_st("stones")), (kit.get("_evs") as Array).size(), str(player.get("fruit").get("active"))])
	s.call("flush")


# ---------- 终结 归墟：2.1、传承收掉 ----------

func _finisher() -> void:
	if not await _prep(10.0, true, 6):
		return
	var dk := _dk()
	var ak := _ak()
	kit.call("press", 3)
	var fr: Node = player.get("fruit")
	await _cwait(0.25)
	await _snaps("xs21_fin", 9, 0.13)
	var t := 1.4
	while bool(fr.get("active")) and t < 6.0:
		await _cwait(0.1)
		t += 0.1
	await s.call("snap", "xs21_fin_after")
	var g1 := _got(1)
	var want := Kit.F_U * dk * ak
	var ok := not bool(fr.get("active")) and str(fr.get("last_end")) == "finisher" and g1 >= want * 0.85 and int(_st("fin_land")) >= 1
	_say("xs21_end 归墟 %s：%.1f 秒后传承收掉（原因 %s）· 中间木桩 %.2f（应 ≥ %.2f）· 砸中 %d 个" % [_pf(ok), t, str(fr.get("last_end")), g1, want, int(_st("fin_hits"))])
	s.call("flush")


# ---------- 远端：remote_fx 每个号放一遍 + 假联机木偶挂外形 / 紫晶数 / 换色 / 摘掉 ----------

func _net() -> void:
	if not await _prep(8.0, false, 3):
		return
	var look: GDScript = load("res://scripts/inherit/xukong_sheshi/look_xukong_sheshi.gd")
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	_d(1).get_parent().add_child(vh)
	vh.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	look.call("attach_half", vh, false)
	await _cwait(0.6)
	var body_ok := vh.get_node_or_null("XsBody") != null
	look.call("set_stones", vh, 5)
	await _cwait(0.4)
	await s.call("snap", "xs21_net_puppet")
	var st_ok := body_ok and (vh.get_node("XsBody").get("_crys") as Array).size() == 5
	var g := Vector3(c.x, gy, c.z)
	var in_c := c - f * 6.0
	var out_c := c + f * 4.0 + side * 3.0
	var seq: Array = [
		[0.0, Kit.FX_EAT, c - side * 3.0 - f * 2.0, Vector3.UP, 0.0],
		[0.3, Kit.FX_RIFT_IN, in_c, -f, 5.0 + 100.0 * 42.0],
		[0.0, Kit.FX_RIFT_OUT, out_c, -side, 5.0 + 100.0 * 42.0],
		[0.4, Kit.FX_STONE, in_c - f * 6.0, f, 0.0],
		[0.25, Kit.FX_EMERGE, out_c - side * 0.6, -side, 0.0],
		[0.4, Kit.FX_HIT, c, f, 0.0],
		[0.2, Kit.FX_PASS, in_c, (out_c - in_c).normalized(), in_c.distance_to(out_c)],
		[0.3, Kit.FX_QWARN, c - side * 3.0, Vector3.DOWN * 1.0, 6.0],
		[0.3, Kit.FX_RIP, g + side * 2.0, Vector3.UP, 1.0],
		[0.2, Kit.FX_STONES, vh.global_position + Vector3.UP, Vector3.UP, 2.0],
		[0.2, Kit.FX_SINGULARITY, c + f * 2.0, Vector3.UP, 4.0],
		[0.9, Kit.FX_COLLAPSE, c + f * 2.0, Vector3.UP, 5.0],
		[0.3, Kit.FX_AWK, g - side * 3.0 + Vector3.UP, Vector3.UP, 8.0],
		[0.3, Kit.FX_RIFT_END, c, Vector3.UP, 42.0],
		[0.2, Kit.FX_FIN_RIFT, g + Vector3.UP * Kit.F_RIFT_H, Vector3.DOWN, Kit.F_RIFT_S],
		[1.0, Kit.FX_FIN_FALL, g, Vector3.UP, Kit.F_R],
		[0.6, Kit.FX_END, c - side * 3.0 - f * 2.0, Vector3.UP, 0.0],
	]
	var shot := 0
	var kinds := {}
	for e: Array in seq:
		await _cwait(float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		kinds[int(e[1])] = true
		if int(e[1]) in [Kit.FX_RIFT_OUT, Kit.FX_EMERGE, Kit.FX_SINGULARITY, Kit.FX_FIN_RIFT, Kit.FX_FIN_FALL]:
			await _cwait(0.15)
			await s.call("snap", "xs21_net_%d" % shot)
			shot += 1
	var st2 := (vh.get_node("XsBody").get("_crys") as Array).size() if vh.get_node_or_null("XsBody") != null else -1
	look.call("set_half_aw", vh, true)
	await _cwait(0.3)
	var aw_ok := vh.get_node_or_null("XsBody") != null and bool(vh.get_node("XsBody").get("aw"))
	look.call("detach_half", vh, 0.3)
	await _cwait(4.0)
	var left := 0
	var names: Array = []
	for grp: String in [XsFx.GROUP, XsRift.GROUP, XsStone.GROUP]:
		for n: Node in s.get_tree().get_nodes_in_group(grp):
			left += 1
			var sc: Variant = n.get_script()
			names.append("%s:%s(%s)" % [grp, str(n.name), (sc as Script).resource_path.get_file() if sc is Script else n.get_class()])
	if left > 0:
		_say("xs21_net 剩下的：%s" % str(names))
	var gone := vh.get_node_or_null("XsBody") == null and vh.get_node_or_null("XsBody_out") == null
	vh.queue_free()
	s.call("flush")
	_say("xs21_net %s：木偶外形 %s · 远端 5 颗 %s（FX_STONES 2 后 %d）· 换觉醒 %s · 远端画面 %d 种号放完 · 4 秒后剩下的节点 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and st_ok and aw_ok and left == 0 and gone and kinds.size() == 17), str(body_ok), str(st_ok), st2, str(aw_ok), kinds.size(), left, str(gone)])
