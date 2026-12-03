extends RefCounted
## 上古传承「天罗银丝」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=ty33_look,ty33_e,ty33_z,ty33_q,ty33_r,ty33_3c,ty33_chain,ty33_aw,ty33_end,ty33_net --touch
## 试剑台、面前三个木桩。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_ty33_<条>_<n>.jpg（每条结束 flush）。
## 断言量的是机制本身：缠层数 / 定身、射空的丝变绊丝（5 秒后没了）、牵丝把人拽过去 / 把定住的人拽过来、网落地两层定身、收网按层数加伤 + 清零 + 收掉场上的丝、
## 荡丝（挂点、圆弧、速度、松手甩出的速度和方向、三次用完、落地回满、镜头侧偏、触屏「丝」）、千丝人数和上限、傀儡丝两下、网墙弹回、终结茧 + 收尾清干净、远端画面。
## 招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const InhCine := preload("res://scripts/inherit/inherit_cine.gd")
const Kit := preload("res://scripts/inherit/tianluo_yinsi/kit_tianluo_yinsi.gd")
const Look := preload("res://scripts/inherit/tianluo_yinsi/look_tianluo_yinsi.gd")
const ID := "tianluo_yinsi"
const TAGS := ["ty33_look", "ty33_e", "ty33_z", "ty33_q", "ty33_r", "ty33_3c", "ty33_chain", "ty33_aw", "ty33_end", "ty33_net", "ty33_film"]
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


func _dk() -> float:
	return float(player.get("fruit").call("dmg_k", false))


func _stat(k: String) -> int:
	return int((kit.get("stat") as Dictionary).get(k, 0))


func _snap(tag: String) -> void:
	await s.call("snap", tag)


func _p() -> Node3D:
	return player as Node3D


func _count(suffix: String) -> int:
	var n := 0
	for c in Vfx.root.get_children():
		var sc: Variant = c.get_script()
		if sc != null and (sc as Script).resource_path.ends_with(suffix) and not c.is_queued_for_deletion():
			n += 1
	return n


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("ty33_look"):
		await _look()
	if only.has("ty33_e"):
		await _e()
	if only.has("ty33_z"):
		await _z()
	if only.has("ty33_q"):
		await _q()
	if only.has("ty33_r"):
		await _r()
	if only.has("ty33_3c"):
		await _three_c()
	if only.has("ty33_chain"):
		await _chain()
	if only.has("ty33_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("ty33_end"):
		await _finisher()
	if only.has("ty33_net"):
		await _net()
	if only.has("ty33_film"):
		await _film()
	s.call("flush")
	_say("ty33 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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


## 木桩摆位定的「正前方」对应的镜头朝向（tsb_show：中间木桩在前、两侧的再往前 1.5 米）——
## 每条站位前把镜头转回这个朝向：荡丝 / 绕圈会把镜头带着转，_park 按镜头朝向摆人，几枚走查连着跑时站位会跑到木桩另一边
func _home_yaw() -> float:
	var d0: Vector3 = _d(0).get("home")
	var d1: Vector3 = _d(1).get("home")
	var d2: Vector3 = _d(2).get("home")
	var f := (d0 + d2) * 0.5 - d1
	f.y = 0.0
	if f.length_squared() < 1e-4:
		return float(player.get("cam").get("yaw"))
	f = f.normalized()
	return atan2(-f.x, -f.z)


func _keep(aw: bool) -> bool:
	if aw:
		await s.call("_keep_fruit_awake")
	else:
		await s.call("_keep_fruit")
	kit = player.get("kit")
	var ok := kit != null and str(kit.name) == "TianluoYinsiKit"
	if not ok:
		_say("ty33 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	var tc := 0.0
	while InhCine.node_of(player) != null and tc < 6.0:
		await s.call("wait", 0.1)
		tc += 0.1
	s.call("_reset")
	kit.call("ty_refill")
	(kit.get("stat") as Dictionary).clear()
	player.get("cam").set("yaw", _home_yaw())
	s.call("_park", dist)
	await s.call("wait", 0.3)
	var t := 0.0
	var air = player.get("air")
	while t < 1.2 and (int(player.get("st")) != int(Player.St.AIR) or int(air.state) != int(air.A.IDLE)):
		await s.call("wait", 0.05)
		t += 0.05
	return true


func _hover(h: float) -> void:
	if int(player.get("st")) != int(Player.St.AIR):
		player.call("enter_air_combat")
	player.set("_air_t", 5.0)
	var p := _p().global_position
	var fy := float(kit.call("floor_y", p))
	_p().global_position = Vector3(p.x, fy + h, p.z)
	player.set("velocity", Vector3.ZERO)
	(player as CharacterBody3D).move_and_slide()
	player.set("velocity", Vector3.ZERO)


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


func _jump() -> void:
	s.call("_fire", "jump", true)
	await s.get_tree().process_frame
	await s.get_tree().process_frame
	s.call("_fire", "jump", false)
	await s.get_tree().process_frame


func _wait_stat(k: String, n: int, limit: float) -> float:
	var t := 0.0
	while _stat(k) < n and t < limit:
		await s.call("wait", 0.03)
		t += 0.03
	return t


func _wait_idle(limit: float) -> void:
	var t := 0.0
	var air = player.get("air")
	while (str(kit.call("act_kind")) != "" or int(air.state) != int(air.A.IDLE)) and t < limit:
		await s.call("wait", 0.05)
		t += 0.05


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 6.0):
		return
	_hover(4.0)
	await s.call("wait", 0.6)
	await _snap("ty33_look_0")
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("TyBody")
	var wheel_ok := false
	var spools := 0
	var dots := -1
	if body != null:
		var wh := body.get_node_or_null("TyWheel") as MeshInstance3D
		wheel_ok = wh != null and wh.visible and wh.global_basis.get_scale().x >= 0.4
		for n: String in ["TySpool0", "TySpool1"]:
			var sp := body.get_node_or_null(n) as MeshInstance3D
			if sp != null and sp.visible:
				spools += 1
		dots = int(body.call("swings_shown"))
	await s.call("wait", 0.3)
	await _snap("ty33_look_1")
	_say("ty33 外形 %s：背后网盘 %s（≥ 0.8 米宽）、腕上丝轮 %d 只（应 2）、荡丝次数网心 %d 颗（应 3）" % [
			_pf(body != null and wheel_ok and spools == 2 and dots == 3), str(wheel_ok), spools, dots])
	s.call("flush")


# ---------- E 银丝射 ----------

func _e() -> void:
	if not await _begin(false, 9.0):
		return
	var before := _u(1)
	await _press(0)
	var t_cast := Time.get_ticks_msec()
	for k in 4:
		await s.call("wait", 0.06)
		await _snap("ty33_e_%d" % k)
	await _wait_stat("bolt_hit", 1, 0.8)
	await s.call("wait", 0.6)
	await _snap("ty33_e_wire")
	var tg := int(kit.call("tangle_of", _d(1)))
	var wires := (kit.call("traps", 0) as Array).size()
	var got := _u(1) - before
	# 绊丝活 5 秒（从钉住那一刻算，丝飞到头要 0.5 秒）：等它们自己收掉，量从出手到全没了多久（应 5 ~ 6.2 秒）
	var tw := 0.0
	while ((kit.call("traps", 0) as Array).size() > 0 or _count("ty_trap.gd") > 0) and tw < 6.5:
		await s.call("wait", 0.1)
		tw += 0.1
	var gone_s := float(Time.get_ticks_msec() - t_cast) * 0.001
	var wires2 := (kit.call("traps", 0) as Array).size()
	var nodes2 := _count("ty_trap.gd")
	var want := Kit.E_U * _dk()
	_say("ty33 E %s：打中 %d 根、中间木桩缠 %d 层（应 ≥ 1）、%.2f 单位（应 ≥ %.2f）、射空的留了绊丝 %d 根（应 ≥ 1）、出手后 %.1f 秒绊丝全没了（应 5 ~ 6.5），剩 %d 根 / 节点 %d（应 0）" % [
			_pf(_stat("bolt_hit") >= 1 and tg >= 1 and got >= want * 0.85 and got <= want * Kit.E_CAP * 1.2 and wires >= 1 and wires2 == 0 and nodes2 == 0 and gone_s >= 4.8),
			_stat("bolt_hit"), tg, got, want, wires, gone_s, wires2, nodes2])
	s.call("flush")


# ---------- Z 牵丝：拽自己过去；定身的拽过来 ----------

func _z() -> void:
	if not await _begin(false, 9.0):
		return
	var home: Vector3 = _d(1).get("home")
	var d0 := Vector2(_p().global_position.x - home.x, _p().global_position.z - home.z).length()
	var before := _u(1)
	await _press(1)
	for k in 4:
		await s.call("wait", 0.08)
		await _snap("ty33_z_%d" % k)
	await _wait_stat("zkick", 1, 0.8)
	var d1 := Vector2(_p().global_position.x - home.x, _p().global_position.z - home.z).length()
	var got := _u(1) - before
	var want := Kit.Z_U * _dk()
	_say("ty33 Z %s：拽自己过去 %.1f → %.1f 米（应 ≤ 3）、一脚 %.2f 单位（应 ≥ %.2f）" % [_pf(_stat("pull_self") == 1 and d1 <= 3.0 and got >= want * 0.85 and got <= want * 1.3),
			d0, d1, got, want])
	await _wait_idle(0.8)
	# 定身的拽过来（木桩改成会被打退的那种）
	if not await _begin(false, 9.0):
		return
	var d := _d(1)
	d.set("kind", 1)
	d.set("_t", 0.0)
	await s.call("wait", 0.1)
	kit.call("ty_tangle", d, 2)
	var rooted := bool(kit.call("rooted", d))
	var mp := _p().global_position
	var dd0 := Vector2(d.global_position.x - mp.x, d.global_position.z - mp.z).length()
	await _press(1)
	await _wait_stat("pull_them", 1, 0.6)
	var dmin := dd0
	var t := 0.0
	while t < 0.9:
		await s.call("wait", 0.03)
		t += 0.03
		var pp := _p().global_position
		dmin = minf(dmin, Vector2(d.global_position.x - pp.x, d.global_position.z - pp.z).length())
		if t > 0.1 and t < 0.14:
			await _snap("ty33_z_pull")
	d.set("kind", 0)
	d.set("_koff", Vector3.ZERO)
	d.set("_kv", Vector3.ZERO)
	d.position = d.get("home")
	_say("ty33 Z 定身 %s：先缠两层定身 %s、拽人 %d、木桩离我 %.1f → 最近 %.1f 米（应拉近 ≥ 40%%）" % [
			_pf(rooted and _stat("pull_them") == 1 and dmin <= dd0 * 0.6), str(rooted), _stat("pull_them"), dd0, dmin])
	s.call("flush")


# ---------- Q 天罗网 ----------

func _q() -> void:
	if not await _begin(false, 8.0):
		return
	var before := _u(1)
	await _press(2)
	await s.call("wait", 0.15)
	await _snap("ty33_q_0")
	await _wait_stat("net_land", 1, 1.0)
	var tg := int(kit.call("tangle_of", _d(1)))
	var rooted := bool(kit.call("rooted", _d(1)))
	await s.call("wait", 0.05)
	await _snap("ty33_q_1")
	await s.call("wait", 1.1)
	await _snap("ty33_q_2")
	var got := _u(1) - before
	var want := Kit.Q_U * _dk()
	_say("ty33 Q %s：网落地 %d、木桩缠 %d 层（应 2）、定身 %s、%.2f 单位（应 %.2f）、网还在 %d" % [
			_pf(_stat("net_land") == 1 and tg == 2 and rooted and got >= want * 0.85 and got <= want * 1.3 and (kit.call("traps", 1) as Array).size() == 1),
			_stat("net_land"), tg, str(rooted), got, want, (kit.call("traps", 1) as Array).size()])
	s.call("flush")


# ---------- R 收网：先 E + Q ----------

func _r() -> void:
	if not await _begin(false, 8.0):
		return
	await _press(0)
	await _wait_stat("bolt_hit", 1, 0.8)
	await _wait_idle(0.6)
	await _press(2)
	await _wait_stat("net_land", 1, 1.0)
	await _wait_idle(0.6)
	var tg := int(kit.call("tangle_of", _d(1)))
	var traps0 := (kit.call("traps") as Array).size()
	var before := _u(1)
	await _press(3)
	await s.call("wait", 0.2)
	await _snap("ty33_r_0")
	await _wait_stat("reel", 1, 0.6)
	await s.call("wait", 0.04)
	await _snap("ty33_r_1")
	await s.call("wait", 0.25)
	await _snap("ty33_r_2")
	var got := _u(1) - before
	var tg2 := int(kit.call("tangle_of", _d(1)))
	var traps2 := (kit.call("traps") as Array).size()
	var want := minf(Kit.R_U + Kit.R_U_PER * float(tg), Kit.R_CAP) * _dk()
	_say("ty33 R %s：收网前缠 %d 层、场上丝 / 网 %d、收中 %d、木桩 %.2f 单位（应 %.2f）、之后缠 %d 层（应 0）、丝 / 网 %d（应 0）" % [
			_pf(tg == 2 and _stat("reel_hit") == 1 and got >= want * 0.85 and got <= want * 1.2 and tg2 == 0 and traps2 == 0 and traps0 >= 1),
			tg, traps0, _stat("reel_hit"), got, want, tg2, traps2])
	await s.call("wait", 0.4)
	s.call("flush")


# ---------- 3C：荡丝 ----------

func _three_c() -> void:
	if not await _begin(false, 12.0):
		return
	var cam: Node = player.get("cam")
	_hover(14.0)      # 11 → 14：机器忙（别的会话同时在跑测试）时荡得更远更低，松手 0.3 秒内就落地了
	await s.call("wait", 0.2)
	var p0 := _p().global_position
	await _jump()
	await s.call("wait", 0.02)
	var swinging := bool(kit.call("swinging"))
	var anc: Vector3 = kit.call("anchor")
	var side := 0.0
	var t := 0.0
	var t0 := Time.get_ticks_usec()
	var shot0 := false
	# 按真实经过的时间算（机器忙时一次 wait(0.03) 其实是一整帧 70 毫秒，按 0.03 累加会荡出两秒、松手相位全变）
	while t < 0.9 and bool(kit.call("swinging")):
		await s.call("wait", 0.03)
		t = float(Time.get_ticks_usec() - t0) / 1e6
		side = maxf(side, absf(float((cam.get("req") as Dictionary).get("side", 0.0))))
		if t > 0.3 and not shot0:
			shot0 = true
			await _snap("ty33_3c_0")
			t0 = Time.get_ticks_usec() - int(t * 1e6)      # 截图那一帧不算
	var dev := float(kit.get("sw_dev"))
	var vmax := float(kit.get("sw_vmax"))
	var moved := _p().global_position.distance_to(p0)
	await _snap("ty33_3c_1")
	# 再按跳：松手
	await _jump()
	await s.call("wait", 0.02)
	var rel_v: Vector3 = kit.get("sw_rel_v")
	var rel_tan: Vector3 = kit.get("sw_rel_tan")
	await s.call("wait", 0.2)      # 甩出去那一段 0.35 秒：0.28 在机器忙时一帧就跨过去了
	var v3: Vector3 = player.get("velocity")
	var dot := v3.normalized().dot(rel_v.normalized()) if v3.length() > 0.1 and rel_v.length() > 0.1 else 0.0
	var tan_dot := rel_v.normalized().dot(rel_tan) if rel_v.length() > 0.1 else 0.0
	await _snap("ty33_3c_2")
	_say("ty33 3C 荡 %s：挂上 %s（挂点离起点 %.1f 米）、荡了 %.2f 秒走 %.1f 米、绷紧后离挂点偏差最多 %.2f 米（应 ≤ 0.5）、最快 %.1f 米/秒（应 ≥ 10）、镜头侧偏 %.2f（应 ≠ 0）· 松手 %.1f 米/秒、0.2 秒后 %.1f 米/秒（应 ≥ 12）、方向和松手时 %.2f、松手速度和切线 %.2f（应 ≥ 0.75）" % [
			_pf(swinging and anc != Vector3.INF and dev <= 0.5 and vmax >= 10.0 and side > 0.3 and v3.length() >= 12.0 and dot >= 0.8 and tan_dot >= 0.75),
			str(swinging), anc.distance_to(p0) if anc != Vector3.INF else -1.0, t, moved, dev, vmax, side, rel_v.length(), v3.length(), dot, tan_dot])
	# 三次用完：第四下不出丝；落地回满
	kit.call("ty_refill")
	(kit.get("stat") as Dictionary).clear()
	_hover(14.0)
	await s.call("wait", 0.1)
	for k in 3:
		if float(kit.call("alt")) < 6.0:
			_hover(12.0)      # 机器忙时三荡会一路荡到地上（落地 = 回满、按钮也换回地面）：每荡之前不够高就抬回去，量的是「空中用完」
		await _jump()
		await s.call("wait", 0.12)
		await _jump()
		await s.call("wait", 0.08)
	var n3 := _stat("swing")
	if float(kit.call("alt")) < 6.0:
		_hover(12.0)
	await _jump()
	await s.call("wait", 0.05)
	var denied := _stat("swing_denied")
	var sw4 := bool(kit.call("swinging"))
	var tc: Variant = s.get("m").get("touch")
	var txt := ""
	var act := ""
	if tc != null and is_instance_valid(tc) and (tc as Object).has_method("_kit_btn"):
		txt = str((tc as Object).call("_kit_btn", "btn_text", "move"))
		act = str((tc as Object).call("_kit_btn", "btn_act", "move"))
	var why_btn := "空战 %s、离地 %.1f 米、传承中 %s、触屏 %s" % [str(player.st == Player.St.AIR), float(kit.call("alt")), str(kit.call("_fruit_on")), str(tc != null)]
	# 落地回满
	(player as Node).call("_land")
	await s.call("wait", 0.2)
	var refill := int(kit.call("swings"))
	await _snap("ty33_3c_3")
	_say("ty33 3C 次数 %s：连荡 %d 次（应 3）、第四下拒 %d（应 1，荡着 %s）、触屏「%s」/ %s（应「丝0」/ jump；%s）、落地回到 %d 次（应 3）" % [
			_pf(n3 == 3 and denied >= 1 and not sw4 and txt.begins_with("丝") and act == "jump" and refill == 3), n3, denied, str(sw4), txt, act, why_btn, refill])
	s.call("flush")


# ---------- 串联：E（一层）→ Q（定身）→ Z 拽过来 → R ----------

func _chain() -> void:
	if not await _begin(false, 8.0):
		return
	var d := _d(1)
	var before := _u(1)
	await _press(0)
	await _wait_stat("bolt_hit", 1, 0.8)
	await _wait_idle(0.6)
	await _snap("ty33_chain_0")
	await _press(2)
	await _wait_stat("net_land", 1, 1.0)
	var rooted := bool(kit.call("rooted", d))
	await _wait_idle(0.6)
	await _snap("ty33_chain_1")
	await _press(1)
	await _wait_stat("pull_them", 1, 0.6)
	await _wait_idle(0.8)
	await _snap("ty33_chain_2")
	await _press(3)
	await _wait_stat("reel", 1, 0.8)
	await s.call("wait", 0.05)
	await _snap("ty33_chain_3")
	var got := _u(1) - before
	var want := (Kit.E_U + Kit.Q_U + Kit.Z_U + Kit.R_U) * _dk()
	_say("ty33 串联 %s：E 打中 %d → 网定身 %s → 拽过来 %d → 收网 %d、中间木桩合计 %.2f 单位（应 ≥ %.2f）" % [
			_pf(_stat("bolt_hit") >= 1 and rooted and _stat("pull_them") == 1 and _stat("reel_hit") == 1 and got >= want * 0.85),
			_stat("bolt_hit"), str(rooted), _stat("pull_them"), _stat("reel_hit"), got, want * 0.85])
	await s.call("wait", 0.3)
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 7.0):
		return
	# 和木桩差不多高（人飘得高时一扇丝往下斜，两边的几根先扎进地里变绊丝，够不着两侧的木桩）
	_hover(1.2)
	await s.call("wait", 0.1)
	var b := [_u(0), _u(1), _u(2)]
	(kit.get("bolt_log") as Array).clear()
	await _press(0)
	for k in 3:
		await s.call("wait", 0.08)
		await _snap("ty33_ae_%d" % k)
	await s.call("wait", 0.8)
	var dmg := [_u(0) - float(b[0]), _u(1) - float(b[1]), _u(2) - float(b[2])]
	if _stat("bolt_hit") < 3:
		_say("ty33 AE 排查：我 %s 木桩 %s / %s / %s 活 %s %s %s 丝 %s" % [str(_p().global_position), str(_d(0).global_position), str(_d(1).global_position), str(_d(2).global_position),
				str(_d(0).get("alive")), str(_d(1).get("alive")), str(_d(2).get("alive")), str(kit.get("bolt_log"))])
	var one := Kit.AE_U * AWK * _dk()
	var hit_n := 0
	var capped := true
	for x: float in dmg:
		if x > one * 0.5:
			hit_n += 1
		if x > one * Kit.AE_CAP * 1.15 + 0.02:
			capped = false
	_say("觉醒 ty33 E %s：七根丝打中 %d 根、打到 %d 个木桩（应 3，扇面里的人各分到一根）、%.2f / %.2f / %.2f（每根 %.2f，同一人 ≤ %.2f）、绊丝 %d" % [
			_pf(_stat("shot") == Kit.AE_N and hit_n == 3 and capped), _stat("bolt_hit"), hit_n, dmg[0], dmg[1], dmg[2], one, one * Kit.AE_CAP, _stat("wire")])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 8.0):
		return
	var before := _u(1)
	await _press(1)
	await s.call("wait", 0.2)
	await _snap("ty33_az_0")
	await _wait_stat("az2", 1, 0.8)
	await s.call("wait", 0.04)
	await _snap("ty33_az_1")
	var got := _u(1) - before
	var want := (Kit.AZ_U + Kit.AZ_U2) * AWK * _dk()
	_say("觉醒 ty33 Z %s：钉住 %d、抡起 %d、砸到身后 %d、木桩 %.2f 单位（应 %.2f）" % [
			_pf(_stat("pin") == 1 and _stat("az1") == 1 and _stat("az2") == 1 and got >= want * 0.85 and got <= want * 1.2), _stat("pin"), _stat("az1"), _stat("az2"), got, want])
	await _wait_idle(0.8)
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 5.0):
		return
	var before := _u(1)
	await _press(2)
	await _wait_stat("net_land", 1, 0.8)
	await s.call("wait", 0.1)
	await _snap("ty33_aq_0")
	var domes: Array = kit.call("traps", 2)
	var got := _u(1) - before
	# 把中间木桩往外挪过网边：网墙弹回 + 两层缠
	var d := _d(1)
	var ok_dome := domes.size() == 1
	if ok_dome:
		var c: Vector3 = (domes[0] as Node).get("c")
		var out := Vector3(d.global_position.x - c.x, 0.0, d.global_position.z - c.z)
		out = out.normalized() if out.length_squared() > 0.01 else Vector3.RIGHT
		d.position = c + out * (Kit.AQ_R + 0.4) + Vector3(0.0, d.position.y - c.y, 0.0)
	await s.call("wait", 0.15)
	await _snap("ty33_aq_1")
	var tg := int(kit.call("tangle_of", d))
	d.position = d.get("home")
	var want := Kit.AQ_U * AWK * _dk()
	_say("觉醒 ty33 Q %s：半球网 %d、落下 %.2f 单位（应 %.2f）、木桩撞网边 %d 次、缠 %d 层（应 2）" % [
			_pf(ok_dome and got >= want * 0.85 and got <= want * 1.3 and _stat("wall") >= 1 and tg == 2), domes.size(), got, want, _stat("wall"), tg])
	await s.call("wait", 0.3)
	s.call("flush")


# ---------- 觉醒 R 万丝归茧 = 终结 ----------

func _finisher() -> void:
	if not await _begin(true, 8.0):
		return
	var before := _u(1)
	await _press(3)
	await s.call("wait", 0.25)
	await _snap("ty33_end_0")
	await s.call("wait", 0.35)
	await _snap("ty33_end_1")
	await s.call("wait", 0.35)
	await _snap("ty33_end_2")
	var t0 := 0.0
	while _stat("crush_hit") + _stat("crush_miss") < 1 and t0 < 2.5:
		await s.call("wait", 0.03)
		t0 += 0.03
	await s.call("wait", 0.04)
	await _snap("ty33_end_3")
	await s.call("wait", 0.2)
	await _snap("ty33_end_4")
	var got := _u(1) - before
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	await s.call("wait", 1.0)
	var left := _count("ty_silk.gd") + _count("ty_trap.gd") + _count("ty_wrap.gd")
	var want := Kit.AR_U * AWK * _dk()
	_say("ty33 终结 %s：裹茧 %d、踏碎 %d、中间木桩 %.2f 单位（应 ≥ %.2f）、%.1f 秒后传承收掉 %s、丝 / 网 / 缠圈剩 %d（应 0）" % [
			_pf(_stat("cocoon") == 1 and _stat("crush_hit") == 1 and got >= want * 0.85 and not bool(fr.get("active")) and left == 0),
			_stat("cocoon"), _stat("crush_hit"), got, want, t, str(not bool(fr.get("active"))), left])
	s.call("flush")


# ---------- 远端视角：remote_fx 每个号放一遍 + 联机木偶挂外形 / 第 17 位，3 秒后节点清零 ----------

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
	var body := vh.get_node_or_null("TyBody")
	var body_ok := body != null and body.get_node_or_null("TyWheel") != null
	await _snap("ty33_net_look")
	Look.set_form(vh, true, false)
	var vc := vh.global_position + Vector3.UP * 1.0
	var g := Vector3(c.x, gy, c.z)
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_SILK, vc, c - vc, 0.0],
		[0.2, Kit.FX_SILK, g + side * 3.0 + Vector3.UP, -side * 6.0, 1.0 + 100.0 * 2.0],
		[0.3, Kit.FX_NET, g, Vector3.UP, Kit.Q_R + 100.0 * 2.0],
		[0.5, Kit.FX_TANGLE, c, Vector3.UP, 2.0 + 10.0],
		[0.3, Kit.FX_REEL, vc, c - vc, 1.0],
		[0.3, Kit.FX_SWING, vc + Vector3.UP * 8.0 + f * 6.0, -(Vector3.UP * 8.0 + f * 6.0), 1.0],
		[0.4, Kit.FX_SWING, vc + Vector3.UP * 8.0 + f * 6.0, Vector3.UP, 0.0],
		[0.3, Kit.FX_NET, g - side * 3.0, Vector3.UP, 6.0 + 100.0 * 2.0 + 1000.0],
		[0.4, Kit.FX_TANGLE, c, Vector3.UP, -1.0],
		[0.3, Kit.FX_COCOON, c, Vector3.UP, 0.8],
		[0.4, Kit.FX_REEL, vc, g - vc, 2.0],
		[0.3, Kit.FX_EAT, vc, Vector3.UP, 1000.0],
		[0.3, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		peak = maxi(peak, _count("ty_trap.gd") + _count("ty_silk.gd") + _count("ty_wrap.gd"))
		if int(e[1]) in [Kit.FX_NET, Kit.FX_TANGLE, Kit.FX_SWING, Kit.FX_COCOON]:
			await s.call("wait", 0.08)
			await _snap("ty33_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	Look.set_form(vh, false, true)
	await s.call("wait", 0.4)
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.2)
	var left := _count("ty_trap.gd") + _count("ty_silk.gd") + _count("ty_wrap.gd")
	var gone := vh.get_node_or_null("TyBody") == null and vh.get_node_or_null("TyBody_out") == null
	vh.queue_free()
	_say("ty33 远端 %s：木偶外形 %s · 远端画面 %d 条放完（同时最多 %d 个丝 / 网节点）· 3 秒后剩 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and peak >= 3 and left == 0 and gone), str(body_ok), seq.size(), peak, left, str(gone)])
	s.call("flush")


# ---------- 美术逐帧（2026-12-02 美术打磨）：每招放一遍、连拍，拼总览和化龙 / 佛掌 / 熔岩同一时刻并排看 ----------
# 存 _shots/preview/tsb_yujian_ty33_film_<招>_<nn>.jpg；断言只管「这一招真的放出来了」（画面靠看）

func _film_shots(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("wait", gap)
		await _snap("ty33_film_%s_%02d" % [tag, k])


func _film() -> void:
	var done: Array = []
	# 荡丝：挂上 → 荡 → 松手甩出去
	if await _begin(false, 12.0):
		_hover(10.0)
		await s.call("wait", 0.15)
		await _jump()
		await _film_shots("swing", 8, 0.1)
		await _jump()
		await _film_shots("swing_rel", 4, 0.07)
		done.append("swing×%d/rel×%d" % [_stat("swing"), _stat("release")])
		s.call("flush")
	# R 先布丝：E + Q，再收
	var moves := [["e", 0, false, 9.0, 8, 0.05], ["z", 1, false, 9.0, 8, 0.06], ["q", 2, false, 8.0, 10, 0.08],
			["r", 3, false, 8.0, 8, 0.06], ["ae", 0, true, 7.0, 8, 0.05], ["az", 1, true, 8.0, 8, 0.07],
			["aq", 2, true, 5.0, 8, 0.1], ["ar", 3, true, 8.0, 16, 0.1]]
	for mv: Array in moves:
		if not await _begin(bool(mv[2]), float(mv[3])):
			continue
		if str(mv[0]) == "ae":
			_hover(1.2)
			await s.call("wait", 0.1)
		if str(mv[0]) == "r":
			await _press(0)
			await _wait_stat("bolt_hit", 1, 0.8)
			await _wait_idle(0.6)
			await _press(2)
			await _wait_stat("net_land", 1, 1.0)
			await _wait_idle(0.6)
		var n0 := (kit.get("log_lines") as Array).size()
		await _press(int(mv[1]))
		await _film_shots(str(mv[0]), int(mv[4]), float(mv[5]))
		done.append("%s:%s" % [mv[0], "出" if (kit.get("log_lines") as Array).size() > n0 else "没出"])
		await _wait_idle(1.5)
		s.call("flush")
	_say("ty33 逐帧 %s：%s" % [_pf(not done.any(func(x: String) -> bool: return x.ends_with("没出"))), ", ".join(done)])
