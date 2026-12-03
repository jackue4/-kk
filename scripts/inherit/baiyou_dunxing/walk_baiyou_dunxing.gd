extends RefCounted
## 上古传承「白幽遁形」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=bd16_look,bd16_e,bd16_z,bd16_q,bd16_r,bd16_3c,bd16_chain,bd16_aw,bd16_end,bd16_net --touch
## 试剑台、面前三个木桩（中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米）。每条打一行 PASS / FAIL + 量到的数；
## 连拍存 _shots/preview/tsb_yujian_bd16_<条>_<n>.jpg。伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = kit 的单位 × 熟练倍率（觉醒招再 ×1.3）。
## 断言量的是机制本身：隐身的状态位 / 自己半透明 / 镜头收窄 / 远端木偶按距离淡没 + 自动索敌跳过、出手 / 挨打 / 到时现形、
## 雾影留在原地 + 野怪改追、幽袭 / 背袭加成、幽步落在背后、吞魂回血、终结收尾、远端画面不报错且节点清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/baiyou_dunxing/kit_baiyou_dunxing.gd")
const Look := preload("res://scripts/inherit/baiyou_dunxing/look_baiyou_dunxing.gd")
const BdFx := preload("res://scripts/inherit/baiyou_dunxing/bd_fx.gd")
const Remote := preload("res://scripts/remote_player.gd")
const Proj := preload("res://scripts/spell_projectile.gd")
const ID := "baiyou_dunxing"
const TAGS := ["bd16_look", "bd16_e", "bd16_z", "bd16_q", "bd16_r", "bd16_3c", "bd16_chain", "bd16_aw", "bd16_end", "bd16_net"]
const AWK := 1.3
const SB := 1 << 18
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


func _bits() -> int:
	return int(player.get("fruit").call("net_bits"))


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("bd16_look"):
		await _look()
	if only.has("bd16_e"):
		await _e()
	if only.has("bd16_z"):
		await _z()
	if only.has("bd16_q"):
		await _q()
	if only.has("bd16_r"):
		await _r()
	if only.has("bd16_3c"):
		await _c3()
	if only.has("bd16_chain"):
		await _chain()
	if only.has("bd16_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("bd16_end"):
		await _finisher()
	if only.has("bd16_net"):
		await _net()
	s.call("flush")
	_say("bd16 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "BaiyouDunxingKit"
	if not ok:
		_say("bd16 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	s.call("_reset")
	kit.call("bd_reset")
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
		await s.call("wait", 0.05)
		t += 0.05
	return t


func _wait_idle(limit := 2.0) -> void:
	var t := 0.0
	var air = player.get("air")
	while t < limit and int(air.state) != int(air.A.IDLE):
		await s.call("wait", 0.05)
		t += 0.05


## player.visual 下第一个看得见的网格的透明度（-1 = 没找到）
func _first_tr(n: Node) -> float:
	if n is GeometryInstance3D and (n as GeometryInstance3D).visible and not (n as Node).has_meta("bd_part"):
		return (n as GeometryInstance3D).transparency
	for c in n.get_children():
		var v := _first_tr(c)
		if v >= 0.0:
			return v
	return -1.0


func _body() -> Node3D:
	return (player.get("hero") as Node3D).get_node_or_null("BdBody")


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 6.0):
		return
	await s.call("wait", 0.5)
	var b := _body()
	var n := int(b.call("parts_n")) if b != null else 0
	# 兜帽比头大一圈、面纱 ≥ 0.3 米、雾缕拖出去 ≥ 0.6 米
	var hood_ok := false
	var veil_w := 0.0
	var tail := 0.0
	if b != null:
		var hood: Array = b.get("_hood")
		hood_ok = hood.size() == 4 and (hood[0] as Node3D).global_basis.get_scale().x >= 0.55
		veil_w = ((b.get("_veil") as Array)[0] as Node3D).global_basis.get_scale().x
		var st0: Array = (b.get("_spts") as Array)[2]
		var h := (player.get("hero") as Node3D).get("head") as Node3D
		if h != null and st0.size() > 0 and st0.back() != Vector3.INF:
			tail = (st0.back() as Vector3).distance_to(h.global_position)
	await _snap("bd16_look_0")
	(player.get("cam") as Node).set("yaw", float(player.get("cam").get("yaw")) + 2.4)
	await s.call("wait", 0.6)
	await _snap("bd16_look_1")
	(player.get("cam") as Node).set("yaw", float(player.get("cam").get("yaw")) - 2.4)
	var line_k := float((player.get("hero") as Node).get("_aw_k"))
	_say("bd16 外形 %s：部件 %d 个（应 %d）· 兜帽 %s · 面纱宽 %.2f 米（应 ≥ 0.3）· 雾缕梢离头 %.2f 米（应 ≥ 0.6）· 磷青描边 %.2f（应 ≥ 0.4）" % [
			_pf(n == 4 + 3 + 3 * 6 + 4 + 3 and hood_ok and veil_w >= 0.3 and tail >= 0.6 and line_k >= 0.4), n, 4 + 3 + 18 + 4 + 3, str(hood_ok), veil_w, tail, line_k])
	s.call("flush")


# ---------- E 幽爪 ----------

func _e() -> void:
	if not await _begin(false, 6.0):
		return
	var d0 := (player as Node3D).global_position.distance_to(_d(1).get("home") as Vector3)
	var before := _u(1)
	await _press(0)
	for k in 5:
		await s.call("wait", 0.07)
		await _snap("bd16_e_%d" % k)
	await _wait_idle()
	var d1 := (player as Node3D).global_position.distance_to(_d(1).get("home") as Vector3)
	var got := _u(1) - before
	var want := Kit.E_U * Kit.E_N * _dk()
	_say("bd16 E %s：冲过去 %.1f → %.1f 米、三抓 %d 下、中间木桩 %.2f 单位（应 %.2f）" % [
			_pf(d1 < d0 - 2.5 and _stat("claws") == 3 and got >= want * 0.85 and got <= want * 1.2), d0, d1, _stat("claws"), got, want])
	# 隐身中出手 = 幽袭（Z 在 6 米外放，雾遁的圈罩不到木桩）
	if not await _begin(false, 6.0):
		return
	await _press(1)
	await s.call("wait", 0.4)
	var hid := bool(kit.call("stealthed"))
	var b2 := _u(1)
	await _press(0)
	await s.call("wait", 0.1)
	await _snap("bd16_e_amb0")
	await s.call("wait", 0.12)
	await _snap("bd16_e_amb1")
	await _wait_idle()
	var got2 := _u(1) - b2
	var want2 := (Kit.E_U * Kit.E_N + Kit.AMB_U) * _dk()
	_say("bd16 E 幽袭 %s：隐身 %s、鬼火先亮 %d、幽袭 %d、出手后现形 %s、木桩 %.2f 单位（应 %.2f）" % [
			_pf(hid and _stat("eyes") == 1 and _stat("ambush") == 1 and not bool(kit.call("stealthed")) and _stat("reveal_strike") == 1 and got2 >= want2 * 0.88 and got2 <= want2 * 1.2),
			str(hid), _stat("eyes"), _stat("ambush"), str(not bool(kit.call("stealthed"))), got2, want2])
	s.call("flush")


# ---------- Z 雾遁：隐身 + 雾影 + 野怪改追 + 提前现身 ----------

func _mob_stub(at: Vector3) -> Node3D:
	var gs := GDScript.new()
	gs.source_code = "extends Node3D\nvar decoy: Node3D = null\nvar puppet := false\nfunc is_alive() -> bool:\n\treturn true\nfunc center() -> Vector3:\n\treturn global_position + Vector3.UP\n"
	gs.reload()
	var m: Node3D = gs.new()
	m.name = "BdMobStub"
	_d(1).get_parent().add_child(m)
	m.global_position = at
	m.add_to_group("enemies")
	return m


func _z() -> void:
	if not await _begin(false, 3.0):
		return
	var feet := (player as Node3D).global_position
	var side: Vector3 = (player.get("cam").call("flat_forward") as Vector3).cross(Vector3.UP).normalized()
	var mob := _mob_stub(feet - side * 12.0)
	var before := _u(1)
	await _press(1)
	await _wait_stat("stealth_z", 1, 0.5)
	var t_on := Time.get_ticks_msec()
	await s.call("wait", 0.05)
	await _snap("bd16_z_0")
	await s.call("wait", 0.15)
	await _snap("bd16_z_1")
	var hid := bool(kit.call("stealthed"))
	var bits := _bits()
	var ds: Array = kit.call("decoys")
	var dec: Node3D = ds[0] if ds.size() == 1 else null
	var dec_d := dec.global_position.distance_to(feet) if dec != null else 99.0
	var lured: bool = is_instance_valid(mob) and mob.get("decoy") == dec and dec != null
	var got := _u(1) - before
	# 人往旁边挪开：雾影留在原地
	(player as Node3D).global_position += side * 5.0
	await s.call("wait", 0.4)
	await _snap("bd16_z_2")
	_say("bd16 Z %s：隐身 %s · 状态位 18 %s / 17 %s · 雾影 %d 个离原地 %.2f 米 · 野怪改追雾影 %s · 雾炸木桩 %.2f 单位（应 %.2f）" % [
			_pf(hid and (bits & SB) != 0 and (bits & FB) != 0 and dec != null and dec_d < 0.3 and lured and got >= Kit.Z_U * _dk() * 0.85),
			str(hid), str((bits & SB) != 0), str((bits & FB) != 0), ds.size(), dec_d, str(lured), got, Kit.Z_U * _dk()])
	# 3 秒到时：现形、雾影散、野怪的诱饵失效
	var t := 0.0
	while bool(kit.call("stealthed")) and t < 4.0:
		await s.call("wait", 0.05)
		t += 0.05
	t = float(Time.get_ticks_msec() - t_on) * 0.001
	await s.call("wait", 0.5)
	await _snap("bd16_z_3")
	var gone := (kit.call("decoys") as Array).is_empty()
	var mob_free := not is_instance_valid(mob.get("decoy")) or not bool((mob.get("decoy") as Node).call("is_alive"))
	_say("bd16 Z 到时 %s：%.2f 秒后现形（应 ≈ %.1f）· 雾影散了 %s · 野怪诱饵失效 %s · 状态位 18 清掉 %s" % [
			_pf(t > Kit.ST_DUR - 0.35 and t < Kit.ST_DUR + 0.5 and gone and mob_free and (_bits() & SB) == 0 and _stat("reveal_time") == 1),
			t, Kit.ST_DUR, str(gone), str(mob_free), str((_bits() & SB) == 0)])
	mob.queue_free()
	# 隐身中再按 Z = 提前现身（不走冷却）
	if not await _begin(false, 6.0):
		return
	await _press(1)
	await s.call("wait", 0.5)
	var txt := str(kit.call("touch_text", 1))
	kit.call("press", 1)
	await s.call("wait", 0.05)
	_say("bd16 Z 提前现身 %s：触屏字「%s」（应「现」）· 再按后隐身 %s（应 false）· reveal_press %d" % [
			_pf(txt == "现" and not bool(kit.call("stealthed")) and _stat("reveal_press") == 1), txt, str(kit.call("stealthed")), _stat("reveal_press")])
	s.call("flush")


# ---------- Q 幽步：落在背后 + 背袭 ----------

func _q() -> void:
	if not await _begin(false, 9.0):
		return
	var p0 := (player as Node3D).global_position
	var dc := Proj.aim_of(_d(1))
	await _press(2)
	await s.call("wait", 0.06)
	await _snap("bd16_q_0")
	await s.call("wait", 0.1)
	await _snap("bd16_q_1")
	var pc: Vector3 = player.call("center")
	var a := Vector2(p0.x - dc.x, p0.z - dc.z)
	var b := Vector2(pc.x - dc.x, pc.z - dc.z)
	var ang := rad_to_deg(absf(a.angle_to(b)))
	var dist := b.length()
	await _wait_idle(0.6)
	var before := _u(1)
	await _press(0)
	await _wait_idle()
	await _snap("bd16_q_2")
	var got := _u(1) - before
	var want := (Kit.E_U * Kit.E_N + Kit.BACK_U) * _dk()
	_say("bd16 Q %s：落点在木桩背后 %.0f°（应 > 120°）离木桩 %.2f 米（应 ≈ %.1f）· 背袭 %d · E %.2f 单位（应 %.2f）" % [
			_pf(ang > 120.0 and dist > 1.4 and dist < 3.2 and _stat("backstab") == 1 and got >= want * 0.88 and got <= want * 1.2), ang, dist, Kit.Q_BACK, _stat("backstab"), got, want])
	s.call("flush")


# ---------- R 吞魂：四吸 + 回血；抓空 0.5 秒收招 ----------

func _r() -> void:
	if not await _begin(false, 2.5):
		return
	var melee: Node = player.get("melee")
	melee.set("hp", 50.0)
	var before := _u(1)
	await _press(3)
	for k in 4:
		await s.call("wait", 0.3)
		await _snap("bd16_r_%d" % k)
	await _wait_stat("devour_done", 1, 1.0)
	var got := _u(1) - before
	var want := Kit.R_U * Kit.R_N * _dk()
	var healed := float(kit.get("healed"))
	var hw := Kit.R_U * Kit.R_N * Kit.U2HP * Kit.R_HEAL
	_say("bd16 R %s：吸了 %d 下（应 %d）、木桩 %.2f 单位（应 %.2f）、回血 %.2f（应 %.2f，气血条点数）" % [
			_pf(_stat("devour_tick") == Kit.R_N and got >= want * 0.85 and got <= want * 1.2 and absf(healed - hw) < 0.2), _stat("devour_tick"), Kit.R_N, got, want, healed, hw])
	# 抓空：0.5 秒收招
	if not await _begin(false, 9.0):
		return
	await _press(3)
	var t0 := Time.get_ticks_msec()
	await _wait_idle(2.0)
	var dt := float(Time.get_ticks_msec() - t0) * 0.001
	_say("bd16 R 抓空 %s：抓空 %d、%.2f 秒收招（前摇 0.42 + 0.3 ≈ 0.72，抓到才是 1.7）" % [_pf(_stat("devour_miss") == 1 and dt < 1.0), _stat("devour_miss"), dt])
	melee.set("hp", 100.0)
	s.call("flush")


# ---------- 3C：自己这边（半透明 / 镜头 / 暗角 / 移速 / 脚下雾）+ 对面那边（按距离淡没、索敌跳过）+ 挨打现形 ----------

func _c3() -> void:
	if not await _begin(false, 6.0):
		return
	var cam: Node = player.get("cam")
	await s.call("wait", 0.3)
	var fov0 := float((cam.get("cam") as Camera3D).fov)
	await _press(1)
	await s.call("wait", 1.1)
	var tr := _first_tr(player.get("visual"))
	var fov1 := float((cam.get("cam") as Camera3D).fov)
	var rq: Dictionary = cam.get("req")
	var vig := float(kit.call("vignette_k"))
	var mk := float(kit.call("move_k"))
	var b := _body()
	var st0 := int(b.get("steps")) if b != null else 0
	for k in 3:
		(player as Node3D).global_position += (cam.call("flat_forward") as Vector3) * -1.4
		await s.call("wait", 0.05)
	var steps := (int(b.get("steps")) if b != null else 0) - st0
	await _snap("bd16_3c_self")
	_say("bd16 3C 自己 %s：身体透明度 %.2f（应 ≈ %.2f）· 视野 %.1f → %.1f（收窄 ≥ 4）req.fov %.1f lag %.2f · 暗角 %.2f · 移速 ×%.2f · 走 4.2 米冒雾 %d 团（应 ≥ 3）" % [
			_pf(absf(tr - (1.0 - Kit.SELF_A)) < 0.06 and fov0 - fov1 >= 4.0 and float(rq["lag"]) > 0.15 and vig > 0.8 and absf(mk - Kit.MOVE_K) < 0.01 and steps >= 3),
			tr, 1.0 - Kit.SELF_A, fov0, fov1, float(rq["fov"]), float(rq["lag"]), vig, mk, steps])
	# 对面那边：拿我真的状态位推给一个远端木偶（= 对手屏幕上的我），站 8 米 / 3 米
	var r: Node3D = Remote.new()
	r.set("player", player)
	r.set("peer_id", 4243)
	_d(1).get_parent().add_child(r)
	r.call("set_info", {"name": "白幽探针"}, false)
	var fwd: Vector3 = cam.call("flat_forward")
	var far: Vector3 = (player as Node3D).global_position + fwd * 8.0
	var near: Vector3 = (player as Node3D).global_position + fwd * 3.0
	var bits := _bits()
	for k in 8:
		r.call("push_state", far, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, bits)
		await s.call("wait", 0.1)
	var vis_far := bool((r.get("visual") as Node3D).visible)
	var pk := Proj.pick_target(player, 60.0, null)
	var air_pk: Variant = player.get("air").call("pick_target")
	var in_near := Proj.nearest(player.get_tree(), r.call("center"), 2.0, 4).has(r) or not Proj.hidden(r)
	var tag_vis := bool((r.get("_tag") as Node3D).visible)
	var foot := r.get("hero").get_node_or_null("BdBody") != null
	await _snap("bd16_3c_far")
	for k in 8:
		r.call("push_state", near, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, bits)
		await s.call("wait", 0.1)
	var vis_near := bool((r.get("visual") as Node3D).visible)
	var tr_near := _first_tr(r.get("visual"))
	var st_near := bool(r.call("stealthed"))
	await _snap("bd16_3c_near")
	_say("bd16 3C 对面 %s：8 米外 木偶看得见 %s（应 false）· 自动索敌挑中他 %s / 空战索敌 %s（应 false）· nearest 里 %s · 名牌 %s · 外形挂上 %s ｜ 3 米内 看得见 %s 透明度 %.2f（应 ≈ 0.7）stealthed %s" % [
			_pf(not vis_far and pk != r and air_pk != r and not in_near and not tag_vis and foot and vis_near and tr_near > 0.6 and tr_near < 0.8 and not st_near),
			str(vis_far), str(pk == r), str(air_pk == r), str(in_near), str(tag_vis), str(foot), str(vis_near), tr_near, str(st_near)])
	# 挨打即现形 → 对面那边 1 秒内看得见
	var air: Node = player.get("air")
	# 截图吃掉了时间：前面这段可能已经到时现形 —— 重新隐身（Z 的出招上面验过了）再挨打
	kit.call("_enter_stealth", 2.0, "z")
	await s.call("wait", 0.1)
	var hid_before := bool(kit.call("stealthed"))
	air.call("receive_attack", _d(0), {"dmg": 1.0, "dir": Vector3.FORWARD, "kb": 1.0, "heavy": false, "contact": player.call("center")})
	await s.call("wait", 0.05)
	var hid_after := bool(kit.call("stealthed"))
	var bits2 := _bits()
	for k in 8:
		r.call("push_state", far, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, bits2)
		await s.call("wait", 0.1)
	var vis_back := bool((r.get("visual") as Node3D).visible) and _first_tr(r.get("visual")) < 0.05
	await s.call("wait", 0.4)
	var tr_self := _first_tr(player.get("visual"))
	await _snap("bd16_3c_hurt")
	_say("bd16 3C 挨打现形 %s：挨打后隐身 %s · 状态位 18 %s · 8 米外木偶看得见 %s · 自己透明度回 %.2f（应 0）· reveal_hurt %d" % [
			_pf(hid_before and not hid_after and (bits2 & SB) == 0 and vis_back and tr_self < 0.02 and _stat("reveal_hurt") >= 1), str(hid_after), str((bits2 & SB) != 0), str(vis_back), tr_self, _stat("reveal_hurt")])
	r.queue_free()
	await s.call("wait", 1.5)
	var rq2: Dictionary = cam.get("req")
	_say("bd16 3C 回位 %s：镜头 req.fov %.2f lag %.2f（应回 0）" % [_pf(absf(float(rq2["fov"])) < 0.3 and float(rq2["lag"]) < 0.02), float(rq2["fov"]), float(rq2["lag"])])
	s.call("flush")


# ---------- 串联：Z 雾遁 → Q 幽步到背后 → E（幽袭 + 背袭）----------

func _chain() -> void:
	if not await _begin(false, 7.0):
		return
	var before := _u(1)
	await _press(1)
	await s.call("wait", 0.45)
	await _press(2)
	await s.call("wait", 0.3)
	var hid := bool(kit.call("stealthed"))
	await _snap("bd16_chain_0")
	await _press(0)
	for k in 3:
		await s.call("wait", 0.1)
		await _snap("bd16_chain_%d" % (k + 1))
	await _wait_idle()
	var got := _u(1) - before
	var want := (Kit.E_U * Kit.E_N + Kit.AMB_U + Kit.BACK_U) * _dk()
	_say("bd16 串联 %s：幽步后还隐身 %s · 幽袭 %d · 背袭 %d · 木桩 %.2f 单位（应 ≥ %.2f）· 雾影留在原地 %d" % [
			_pf(hid and _stat("ambush") == 1 and _stat("backstab") == 1 and got >= want * 0.9), str(hid), _stat("ambush"), _stat("backstab"), got, want * 0.9,
			(kit.call("decoys") as Array).size()])
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 7.0):
		return
	var before := _u(1)
	await _press(0)
	for k in 5:
		await s.call("wait", 0.1)
		await _snap("bd16_ae_%d" % k)
	await _wait_idle()
	var got := _u(1) - before
	var want := Kit.AE_U * Kit.AE_N * AWK * _dk()
	_say("bd16 觉醒 E %s：五抓 %d 下、木桩 %.2f 单位（应 %.2f）" % [_pf(_stat("claws") == Kit.AE_N and got >= want * 0.85 and got <= want * 1.2), _stat("claws"), got, want])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 5.0):
		return
	await _press(1)
	await s.call("wait", 0.4)
	await _snap("bd16_az_0")
	var hid := bool(kit.call("stealthed"))
	# 雾里出手：现形，AZ_RE 秒后重新隐去
	var pe := await _press(0)
	await s.call("wait", 0.25)
	var shown := not bool(kit.call("stealthed"))
	var dbg := "E 出手 %s 抓 %d reveal_strike %d field %s" % [str(pe), _stat("claws"), _stat("reveal_strike"), str(kit.get("_field"))]
	await _wait_idle()
	await s.call("wait", 0.7)
	var rehid := bool(kit.call("stealthed"))
	await _snap("bd16_az_1")
	# 走出雾 = 现形
	var side: Vector3 = (player.get("cam").call("flat_forward") as Vector3).cross(Vector3.UP).normalized()
	(player as Node3D).global_position += side * 11.0
	await s.call("wait", 0.1)
	var out := not bool(kit.call("stealthed"))
	(player as Node3D).global_position -= side * 11.0
	await s.call("wait", 3.0)
	var ended := not bool(kit.call("stealthed"))
	_say("bd16 觉醒 Z 千雾 %s：雾里隐身 %s · 出手后现形 %s · %.1f 秒后重新隐去 %s · 走出雾现形 %s · 4 秒后雾散 %s（%s）" % [
			_pf(hid and shown and rehid and out and ended), str(hid), str(shown), Kit.AZ_RE, str(rehid), str(out), str(ended), dbg])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 8.0):
		return
	var pq := await _press(2)
	# 等雾影真的出来（招式 0.1 秒判；负载高时一帧 0.1 秒多，定死等 0.15 秒会早量 —— 12-02 PvP 那轮合跑时偶发 0 个）
	var tq := 0.0
	while tq < 0.8 and (kit.call("decoys") as Array).size() < Kit.AQ_N:
		await s.call("wait", 0.05)
		tq += 0.05
	await _snap("bd16_aq_0")
	var n := (kit.call("decoys") as Array).size()
	if not pq:
		_say("bd16 觉醒 Q：按 Q 没出招（log 没变）")
	var hid := bool(kit.call("stealthed"))
	await s.call("wait", 1.1)
	var hid2 := bool(kit.call("stealthed"))
	await _snap("bd16_aq_1")
	_say("bd16 觉醒 Q 鬼影重重 %s：他身周雾影 %d 个（应 %d）· 真身隐身 %s · %.1f 秒后现形 %s" % [
			_pf(n == Kit.AQ_N and hid and not hid2), n, Kit.AQ_N, str(hid), Kit.AQ_ST, str(not hid2)])
	s.call("flush")


# ---------- 觉醒 R 白幽归墟 = 终结 ----------

func _finisher() -> void:
	if not await _begin(true, 6.0):
		return
	var before := _u(1)
	await _press(3)
	await s.call("wait", 0.35)
	var hid := bool(kit.call("stealthed"))
	var gk := float(kit.get("_ghost_k"))
	await _snap("bd16_end_0")
	await s.call("wait", 0.5)
	await _snap("bd16_end_1")
	await s.call("wait", 0.25)
	await _snap("bd16_end_2")
	await _wait_stat("fin_hit", 1, 1.5)
	await s.call("wait", 0.03)
	await _snap("bd16_end_3")
	await s.call("wait", 0.15)
	await _snap("bd16_end_4")
	var got := _u(1) - before
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	await s.call("wait", 0.4)
	var tr := _first_tr(player.get("visual"))
	var want := (Kit.AR_U * Kit.AR_N + Kit.AR_FIN_U) * AWK * _dk()
	_say("bd16 终结 %s：隐去 %s（自己 %.2f 实）· 三现身 %d · 中间木桩 %.2f 单位（应 %.2f，≥ 1.8 × 熟练）· %.1f 秒后传承收掉 %s · 状态位 18 清 %s · 自己透明度 %.2f（应 0）" % [
			_pf(hid and gk < 0.5 and _stat("fin_claw") == Kit.AR_N and got >= want * 0.85 and got >= 1.8 * _dk() and not bool(fr.get("active")) and (_bits() & SB) == 0 and tr < 0.02),
			str(hid), gk, _stat("fin_claw"), got, want, t, str(not bool(fr.get("active"))), str((_bits() & SB) == 0), tr])
	s.call("flush")


# ---------- 远端视角：remote_fx 每个号放一遍 + 远端木偶挂外形 / 形态位，雾影进对面索敌、一打就散，3 秒后节点清零 ----------

func _count_bd() -> Array:
	var dec := 0
	var drv := 0
	var mist := 0
	for c in Vfx.root.get_children():
		var sc: Variant = c.get_script()
		if sc != null and (sc as Script).resource_path.ends_with("bd_decoy.gd"):
			dec += 1
		elif sc != null and (sc as Script).resource_path.ends_with("bd_drv.gd"):
			drv += 1
		elif c is Node3D:
			for m in c.get_children():
				if m is MeshInstance3D and (m as MeshInstance3D).material_override is ShaderMaterial \
						and ((m as MeshInstance3D).material_override as ShaderMaterial).shader in [BdFx.SH, BdFx.SH_TOON]:
					mist += 1
					break
			if c is MeshInstance3D and (c as MeshInstance3D).material_override is ShaderMaterial \
					and ((c as MeshInstance3D).material_override as ShaderMaterial).shader in [BdFx.SH, BdFx.SH_TOON]:
				mist += 1
	return [dec, drv, mist]


func _net() -> void:
	if not await _begin(false, 8.0):
		return
	var cam: Node = player.get("cam")
	var f: Vector3 = cam.call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := float(kit.call("floor_y", c))
	# 对手屏幕上的「我」：一个远端木偶，状态位 = 传承中 + 名录下标（外形挂上）
	var r: Node3D = Remote.new()
	r.set("player", player)
	r.set("peer_id", 4244)
	_d(1).get_parent().add_child(r)
	r.call("set_info", {"name": "白幽"}, false)
	var rp := Vector3(c.x, gy, c.z) - side * 4.0
	var idx := InhDefs.index_of(ID)
	var base := 64 | (((idx + 1) & 63) << 8)
	for k in 6:
		r.call("push_state", rp, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, base)
		await s.call("wait", 0.1)
	var hero: Node3D = r.get("hero")
	var body_ok := hero.get_node_or_null("BdBody") != null
	await _snap("bd16_net_look")
	var vc: Vector3 = r.call("center")
	# 雾影：远端拷他木偶的模型，进对面的索敌（真身隐身 8 米外被跳过 → 自动索敌挑中雾影）
	Kit.remote_fx(Kit.FX_DECOY, rp, f, 3.0, Color.WHITE)
	await s.call("wait", 0.05)
	var dec: Node3D = null
	for ch in Vfx.root.get_children():
		if ch.get_script() != null and (ch.get_script() as Script).resource_path.ends_with("bd_decoy.gd"):
			dec = ch
	var dec_ok := dec != null and Proj.targets(player.get_tree()).has(dec) and str(dec.get("display_name")) == "白幽"
	# 真身隐身走远（8 米外）、雾影还站着
	var away := (player as Node3D).global_position + f * 2.0 + side * 9.0
	away.y = (player as Node3D).global_position.y
	for k in 8:
		r.call("push_state", away, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, base | SB | FB)
		await s.call("wait", 0.1)
	var form_on := hero.get_node_or_null("BdBody") != null and bool((hero.get_node("BdBody") as Node).get("form"))
	# 对面的自动索敌：真身被跳过（Proj.hidden），雾影那儿找得到「他」
	var fooled := Proj.hidden(r) and dec != null and Proj.nearest(player.get_tree(), dec.call("center"), 2.0, 4).has(dec) 			and not Proj.nearest(player.get_tree(), r.call("center"), 2.0, 4).has(r)
	await _snap("bd16_net_decoy")
	# 对面打雾影一下：炸成雾
	if dec != null and is_instance_valid(dec):
		dec.call("air_hit", player, {"dmg": 1.0, "dir": f})
	await s.call("wait", 0.1)
	var popped := dec == null or not is_instance_valid(dec) or not bool(dec.call("is_alive"))
	await _snap("bd16_net_pop")
	# 其余每个号放一遍
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_MIST, c + side * 2.0, Vector3.UP, Kit.Z_R],
		[0.3, Kit.FX_EYES, vc, f, 0.0],
		[0.15, Kit.FX_STEP, vc, (c - f * 2.2) - vc, 0.0],
		[0.25, Kit.FX_CLAW, c, f, 1.0],
		[0.15, Kit.FX_CLAW, c, f.rotated(Vector3.UP, 0.5), 1000.0],
		[0.25, Kit.FX_DEVOUR, c, vc - c, Kit.R_DUR],
		[1.3, Kit.FX_MIST, c - side * 3.0, Vector3.UP, 6.0 + 100.0 * 2.0 + 1000.0],
		[0.3, Kit.FX_VANISH, r.call("center"), Vector3.UP, 0.6],
		[0.1, Kit.FX_APPEAR, c + f * 2.0, -f, 1000.0],
		[0.15, Kit.FX_REVEAL, c - side * 2.0, f, 0.0],
		[0.3, Kit.FX_DEVOUR, c, vc - c, 0.3 + 10.0 + 1000.0],
		[0.3, Kit.FX_EAT, vc, Vector3.UP, 1000.0],
		[0.2, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var hid_seen := false
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		if int(e[1]) == Kit.FX_VANISH:
			await s.call("wait", 0.05)
			hid_seen = not hero.visible
		if int(e[1]) in [Kit.FX_MIST, Kit.FX_CLAW, Kit.FX_DEVOUR, Kit.FX_APPEAR]:
			await s.call("wait", 0.06)
			await _snap("bd16_net_%d" % shot)
			shot += 1
	await s.call("wait", 0.8)
	var back_vis := hero.visible
	# 第 17 / 18 位关掉：木偶回来、形态收起
	for k in 8:
		r.call("push_state", rp, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, base)
		await s.call("wait", 0.1)
	var vis_again := bool((r.get("visual") as Node3D).visible) and _first_tr(r.get("visual")) < 0.05
	var form_off := hero.get_node_or_null("BdBody") != null and not bool((hero.get_node("BdBody") as Node).get("form"))
	for k in 4:
		r.call("push_state", rp, 0.0, 3, 3, 100.0, "", 0, 1, Vector3.ZERO, 0)
		await s.call("wait", 0.1)
	await s.call("wait", 3.0)
	var cnt := _count_bd()
	var gone := hero.get_node_or_null("BdBody") == null
	r.queue_free()
	_say("bd16 远端 %s：木偶外形 %s · 雾影进对面索敌 + 名牌 %s · 真身隐身后自动索敌挑中雾影 %s · 雾影一打就散 %s · 形态位开 %s / 关 %s · 完全隐去藏木偶 %s → 回来 %s · 木偶回来看得见 %s · 3 秒后剩 雾影 %d 驱动 %d 雾 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and dec_ok and fooled and popped and form_on and form_off and hid_seen and back_vis and vis_again and cnt[0] == 0 and cnt[1] == 0 and cnt[2] == 0 and gone),
			str(body_ok), str(dec_ok), str(fooled), str(popped), str(form_on), str(form_off), str(hid_seen), str(back_vis), str(vis_again), cnt[0], cnt[1], cnt[2], str(gone)])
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
