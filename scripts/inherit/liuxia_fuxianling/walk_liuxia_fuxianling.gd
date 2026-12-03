extends RefCounted
## 上古传承「流霞缚仙绫」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=lf7_look,lf7_e,lf7_z,lf7_q,lf7_r,lf7_3c,lf7_chain,lf7_aw,lf7_end,lf7_net --touch
## 试剑台、面前三个木桩。每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_lf7_<条>_<n>.jpg。
## 断言量的是机制本身：缚的层数、两层定身、Z 对有缚的人拽过来、旋身拨开飞来的东西、绫舞拖人、3C 滑翔（停不下来 / 俯冲加速 / 压坡 / 遁光不出 / 松手回位）、
## 觉醒三招、终结收尾、远端画面不报错且节点清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/liuxia_fuxianling/kit_liuxia_fuxianling.gd")
const Look := preload("res://scripts/inherit/liuxia_fuxianling/look_liuxia_fuxianling.gd")
const ID := "liuxia_fuxianling"
const TAGS := ["lf7_look", "lf7_e", "lf7_z", "lf7_q", "lf7_r", "lf7_3c", "lf7_chain", "lf7_aw", "lf7_end", "lf7_net"]
const AWK := 1.3
const FOLDER := "liuxia_fuxianling"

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


func _fy(p: Vector3) -> float:
	return float(kit.call("floor_y", p))


func _flat_v(p: Node3D) -> Vector3:
	var v: Vector3 = p.get("velocity")
	v.y = 0.0
	return v.normalized() if v.length_squared() > 0.01 else Vector3.FORWARD


func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("lf7_look"):
		await _look()
	if only.has("lf7_e"):
		await _e()
	if only.has("lf7_z"):
		await _z()
	if only.has("lf7_q"):
		await _q()
	if only.has("lf7_r"):
		await _r()
	if only.has("lf7_3c"):
		await _3c()
	if only.has("lf7_chain"):
		await _chain()
	if only.has("lf7_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("lf7_end"):
		await _finisher()
	if only.has("lf7_net"):
		await _net()
	s.call("flush")
	_say("lf7 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "LiuxiaFuxianlingKit"
	if not ok:
		_say("lf7 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	s.call("_reset")
	kit.call("_reset_state")
	if bool(kit.call("gliding")):
		kit.call("_glide_off")
	player.set("_shift_t", -1.0)
	(kit.get("stat") as Dictionary).clear()
	for k in ["move_forward", "move_back", "move_left", "move_right"]:
		Input.action_release(k)
	s.call("_park", dist)
	await s.call("wait", 0.4)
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


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 6.0):
		return
	await s.call("wait", 0.8)
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("LfBody")
	var n := int(body.call("ribbons_n")) if body != null else -1
	var l0 := float(body.call("ribbon_len", 0)) if body != null else 0.0
	for k in 3:
		await _snap("lf7_look_%d" % k)
		await s.call("wait", 0.25)
	_say("lf7 外形 %s：飞天绫 %d 条（应 2）、一条长 %.1f 米（应 ≥ 3）" % [_pf(body != null and n == 2 and l0 >= 3.0), n, l0])
	s.call("flush")


# ---------- E 霞绫鞭 ----------

func _e() -> void:
	if not await _begin(false, 8.0):
		return
	var bs := [_u(0), _u(1), _u(2)]
	await _press(0)
	for k in 4:
		await s.call("wait", 0.08)
		await _snap("lf7_e_%d" % k)
	await s.call("wait", 0.4)
	var c := _u(1) - float(bs[1])
	var side := _u(0) - float(bs[0]) + _u(2) - float(bs[2])
	var want := Kit.E_U * _dk()
	var b := int(kit.call("binds_of", _d(1)))
	_say("lf7 E %s：中间木桩 %.2f 单位（应 %.2f）、缚 %d 层（应 1）、两侧 3.4 米外的 %.2f（应 0：一条线）" % [
			_pf(c >= want * 0.9 and c <= want * 1.1 and b == 1 and side < 0.02), c, want, b, side])
	s.call("flush")


# ---------- Z 缚仙索：第一下缠、第二下拽 + 定身 ----------

func _z() -> void:
	if not await _begin(false, 11.0):
		return
	var d := _d(1)
	var p := player as Node3D
	var b1 := _u(1)
	await _press(1)
	await s.call("wait", 0.15)
	await _snap("lf7_z_0")
	await s.call("wait", 0.4)
	var n1 := int(kit.call("binds_of", d))
	var got1 := _u(1) - b1
	var d0 := _flat_d(p.global_position, d.global_position)
	(kit.get("cds") as Array)[1] = 0.0
	var b2 := _u(1)
	await _press(1)
	await s.call("wait", 0.42)      # 12-02 绫 60 → 40 米/秒：11 米要飞 ~0.27 秒（+ 出手 0.14）才缠上
	await _snap("lf7_z_pull")
	await s.call("wait", 0.15)
	var rt := float(kit.call("rooted_left", d))
	await _snap("lf7_z_root")
	await s.call("wait", 0.2)
	var d1 := _flat_d(p.global_position, d.global_position)
	var got2 := _u(1) - b2
	_say("lf7 Z %s：第一下 %.2f 单位（应 %.2f）缚 %d · 第二下拽 %.1f → %.1f 米（应近 ≥ 6）、%.2f 单位（应 %.2f）、定身剩 %.2f 秒（应 > 0.4）" % [
			_pf(got1 >= Kit.Z_U * _dk() * 0.9 and n1 == 1 and d0 - d1 >= 6.0 and got2 >= (Kit.Z_U + Kit.Z_PULL_U) * _dk() * 0.9 and rt > 0.4),
			got1, Kit.Z_U * _dk(), n1, d0, d1, got2, (Kit.Z_U + Kit.Z_PULL_U) * _dk(), rt])
	# 打空：离木桩 26 米（射程 16 外）、背对着射 —— 收绫 0.4 秒不能出招
	s.call("_reset")
	(kit.get("stat") as Dictionary).clear()
	s.call("_park", 26.0)
	await s.call("wait", 0.3)
	var cam: Node = player.get("cam")
	cam.call("snap", float(cam.get("yaw")) + PI, CameraRig.PITCH_DEFAULT, float(cam.get("zoom")))
	player.get("air").set("target", null)
	await s.call("wait", 0.2)
	await _press(1)
	await s.call("wait", 0.7)       # 射满 16 米：0.14 + 16 / 40 = 0.54 秒才算射空，收绫锁到 0.94
	var locked := bool(kit.call("attack_locked"))
	_say("lf7 Z 打空 %s：射空 %d、收绫中不能出招 %s" % [_pf(_stat("z_miss") == 1 and locked), _stat("z_miss"), str(locked)])
	s.call("flush")


# ---------- Q 流霞旋：三下 + 拨开飞来的 ----------

func _q() -> void:
	if not await _begin(false, 3.0):
		return
	var b1 := _u(1)
	await _press(2)
	await s.call("wait", 0.3)
	await _snap("lf7_q_0")

	var air: Node = player.get("air")
	var r := int(air.call("receive_attack", _d(1), {"ranged": true, "dmg": 40.0, "dir": Vector3.BACK, "kb": 3.0, "stun": 0.3}))
	await s.call("wait", 0.3)
	await _snap("lf7_q_1")
	await s.call("wait", 0.8)
	await _snap("lf7_q_2")
	var got := _u(1) - b1
	var want := Kit.Q_TU * 3.0 * _dk()
	_say("lf7 Q %s：三下 %.2f 单位（应 %.2f）、飞来的一下被拨开（返回 %d，应 1；拨开 %d 次）、缚 %d" % [
			_pf(got >= want * 0.9 and got <= want * 1.1 and r == 1 and _stat("parry") >= 1), got, want, r, _stat("parry"), int(kit.call("binds_of", _d(1)))])

	s.call("flush")


# ---------- R 飞天绫舞：突进、扫中、两层缚的拖到终点 ----------

func _r() -> void:
	if not await _begin(false, 9.0):
		return
	var d := _d(1)
	kit.call("set_binds", d, 2)
	var p := player as Node3D
	var p0 := p.global_position
	var b1 := _u(1)
	await _press(3)
	for k in 5:
		await s.call("wait", 0.12)
		await _snap("lf7_r_%d" % k)
	var t := 0.0
	while bool(kit.call("dancing")) and t < 1.2:
		await s.call("wait", 0.02)
		t += 0.02
	var moved := p0.distance_to(p.global_position)
	var gap := _flat_d(p.global_position, d.global_position)
	var got := _u(1) - b1
	var want := (Kit.R_U + Kit.R_DRAG_U) * _dk()
	_say("lf7 R %s：突进 %.1f 米（应 ≥ 15）、两层缚的木桩拖到终点离人 %.1f 米（应 ≤ 4）、%.2f 单位（应 %.2f）、拖了 %d" % [
			_pf(moved >= 15.0 and gap <= 4.0 and got >= want * 0.9 and _stat("r_drag") >= 1), moved, gap, got, want, _stat("r_drag")])
	s.call("flush")


# ---------- 3C：御绫飞天 ----------

func _3c() -> void:
	if not await _begin(false, 14.0):
		return
	var cam: Node = player.get("cam")
	var p := player as Node3D
	player.get("air").set("target", null)
	# 往侧面飞（背对木桩那边是试剑台的星门：飞进去 = 跳关，传承也收了）
	var yaw := float(cam.get("yaw")) + PI * 0.5
	cam.call("snap", yaw, CameraRig.PITCH_DEFAULT, float(cam.get("zoom")))
	# 整段在离地 20 米的空中做（贴地滑会撞上试剑台的台阶 / 柱子）
	p.global_position += Vector3.UP * 10.0
	var home := p.global_position      # 每段飞完拉回这里（试剑台出了场地 / 飞太高会把人放回地上）
	await s.call("wait", 0.2)
	# 长按疾行 + 推前：起滑
	player.set("_shift_t", 0.5)
	Input.action_press("move_forward")
	var dun := false
	for k in 30:
		cam.set("pitch", CameraRig.PITCH_DEFAULT)
		await s.call("wait", 0.05)
		dun = dun or bool(player.get("dun_active"))
		if k == 15:
			await _snap("lf7_3c_glide")
	var gi: Dictionary = kit.call("glide_info")
	var v0 := float(gi["v"])
	var on := bool(gi["on"])
	var bits := int(kit.call("net_bits"))
	var dist1 := float((cam.get("req") as Dictionary)["dist"])
	# 松开方向（疾行还按着）：停不下来，还在往前飞
	Input.action_release("move_forward")
	await s.call("wait", 0.5)
	var hv := Vector2(p.get("velocity").x, p.get("velocity").z).length()
	var still := bool((kit.call("glide_info") as Dictionary)["on"])
	# 爬升 / 俯冲：直接把滑翔方向摆成往上 / 往下（不推摇杆 = 方向不变），量速度怎么变（镜头俯仰会被空战镜头自己拉回去，靠它不稳）
	p.global_position = home
	kit.set("_gd", (_flat_v(p) * 0.6 + Vector3.UP * 0.8).normalized())
	kit.set("_gv", 18.0)
	await s.call("wait", 0.6)
	var v_climb := float((kit.call("glide_info") as Dictionary)["v"])
	var alt := p.global_position.y - _fy(p.global_position)
	p.global_position = home
	kit.set("_gd", (_flat_v(p) * 0.6 + Vector3.DOWN * 0.8).normalized())
	await s.call("wait", 0.5)
	await _snap("lf7_3c_dive")
	var v_dive := float((kit.call("glide_info") as Dictionary)["v"])
	# 转弯：压坡侧倾
	p.global_position = home
	kit.set("_gd", _flat_v(p))
	Input.action_release("move_forward")
	Input.action_press("move_right")
	var rmax := 0.0
	for k in 12:
		cam.set("pitch", CameraRig.PITCH_DEFAULT)
		await s.call("wait", 0.05)
		rmax = maxf(rmax, absf(float((cam.get("req") as Dictionary)["roll"])))
	await _snap("lf7_3c_bank")
	Input.action_release("move_right")
	dun = dun or bool(player.get("dun_active"))
	# 松开疾行：回到悬停，1 秒内侧倾回位
	player.set("_shift_t", -1.0)
	await s.call("wait", 1.1)
	var roll_after := absf(float((cam.get("req") as Dictionary)["roll"]))
	var off := not bool(kit.call("gliding")) and int(kit.call("net_bits")) == 0
	_say("lf7 3C 起滑 %s：长按疾行 1.5 秒 速度 %.1f（应 ≥ 16）、滑翔中 %s、状态位 %d（应含第 17 位）、镜头距离 ×%.2f（应 > 1.1）" % [
			_pf(on and v0 >= 16.0 and (bits & (1 << 17)) != 0 and dist1 > 1.1), v0, str(on), bits, dist1])
	_say("lf7 3C 不能悬停 %s：松开方向 0.5 秒后横向速度 %.1f（应 ≥ 10）、还在滑 %s" % [_pf(still and hv >= 10.0), hv, str(still)])
	_say("lf7 3C 爬升 / 俯冲 %s：18 往上 0.6 秒掉到 %.1f（应 < 15，离地 %.1f 米）→ 往下 0.5 秒 %.1f（应涨 ≥ 3.5）" % [_pf(v_climb < 15.0 and v_dive - v_climb >= 3.5 and alt > 5.0), v_climb, alt, v_dive])
	_say("lf7 3C 压坡 %s：转弯侧倾最大 %.3f（应 > 0.01，≤ 0.07）、松手 1 秒后 %.3f（应 < 0.01）、遁光出没出 %s（应 false）、收了 %s" % [
			_pf(rmax > 0.01 and rmax <= 0.071 and roll_after < 0.01 and not dun and off), rmax, roll_after, str(dun), str(off)])
	s.call("flush")


# ---------- 串联：E（1）→ Z（拽 + 两层定身）→ Q ----------

func _chain() -> void:
	if not await _begin(false, 9.0):
		return
	var d := _d(1)
	var p := player as Node3D
	var b1 := _u(1)
	await _press(0)
	await s.call("wait", 0.45)
	var n1 := int(kit.call("binds_of", d))
	var d0 := _flat_d(p.global_position, d.global_position)
	await _press(1)
	await s.call("wait", 0.62)      # 绫 40 米/秒：飞到 + 拽完（0.22 秒）再量
	await _snap("lf7_chain_0")
	var rt := float(kit.call("rooted_left", d))
	var d1 := _flat_d(p.global_position, d.global_position)
	await _press(2)
	for k in 3:
		await s.call("wait", 0.3)
		await _snap("lf7_chain_%d" % (k + 1))
	await s.call("wait", 0.4)
	var got := _u(1) - b1
	var want := (Kit.E_U + Kit.Z_U + Kit.Z_PULL_U + Kit.Q_TU * 3.0) * _dk()
	_say("lf7 串联 %s：E 后缚 %d、Z 拽 %.1f → %.1f 米 + 定身 %.2f 秒、Q 三下，合计 %.2f 单位（应 ≥ %.2f）" % [
			_pf(n1 == 1 and d0 - d1 >= 4.0 and rt > 0.3 and got >= want * 0.9), n1, d0, d1, rt, got, want])
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 6.0):
		return
	var bs := [_u(0), _u(1), _u(2)]
	await _press(0)
	for k in 4:
		await s.call("wait", 0.12)
		await _snap("lf7_ae_%d" % k)
	await s.call("wait", 0.4)
	var mx := 0.0
	var best := 0
	for i in 3:
		var du := _u(i) - float(bs[i])
		if du > mx:
			mx = du
			best = i
	var one := Kit.AE_U * AWK * _dk()
	var cap := Kit.AE_CAP * AWK * _dk()
	var b := int(kit.call("binds_of", _d(best)))
	_say("lf7 觉醒 E %s：三鞭 %d 次、挨得最多的一根 %.2f 单位（应 ≥ %.2f、≤ %.2f）、缚 %d 层" % [
			_pf(_stat("lash_hit") + _stat("lash_miss") == 3 and mx >= one * 0.9 and mx <= cap + 0.02 and b >= 1), _stat("lash_hit") + _stat("lash_miss"), mx, one, cap, b])
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 8.0):
		return
	var d := _d(1)
	var b1 := _u(1)
	await _press(1)
	var peak := 0.0
	for k in 24:
		await s.call("wait", 0.05)
		peak = maxf(peak, d.global_position.y - _fy(d.global_position))
		if k == 8 or k == 14 or k == 20:
			await _snap("lf7_az_%d" % k)
	await s.call("wait", 0.3)
	var got := _u(1) - b1
	var want := (Kit.AZ_U + Kit.AZ_SLAM_U) * AWK * _dk()
	var end_h := d.global_position.y - _fy(d.global_position)
	_say("lf7 觉醒 Z %s：吊到 %.1f 米（应 ≥ 3）、砸回 %.2f 米、%.2f 单位（应 %.2f）、砸下 %d" % [
			_pf(peak >= 3.0 and end_h < 0.3 and got >= want * 0.9 and _stat("az_slam") == 1), peak, end_h, got, want, _stat("az_slam")])
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 5.5):
		return
	var d := _d(1)
	var p := player as Node3D
	var d0 := _flat_d(p.global_position, d.global_position)
	var b1 := _u(1)
	await _press(2)
	for k in 4:
		await s.call("wait", 0.4)
		await _snap("lf7_aq_%d" % k)
	await s.call("wait", 0.6)
	var d1 := _flat_d(p.global_position, d.global_position)
	var got := _u(1) - b1
	var cap := (Kit.AQ_TU * 4.0 + Kit.AQ_END_U) * AWK * _dk()
	_say("lf7 觉醒 Q %s：往里吸 %.1f → %.1f 米、%.2f 单位（应 > 0、≤ %.2f）、收尾一圈 %d" % [
			_pf(d0 - d1 >= 1.0 and got > 0.1 and got <= cap + 0.02 and _stat("aq_end") == 1), d0, d1, got, cap, _stat("aq_end")])
	s.call("flush")


# ---------- 觉醒 R 天女散花 = 终结 ----------

func _finisher() -> void:
	if not await _begin(true, 6.0):
		return
	var b1 := _u(1)
	var p := player as Node3D
	var y0 := p.global_position.y
	await _press(3)
	var top := 0.0
	for k in 6:
		await s.call("wait", 0.18)
		top = maxf(top, p.global_position.y - y0)
		await _snap("lf7_end_%d" % k)
	var t := 0.0
	while _stat("ar_hit") + _stat("ar_miss") < 1 and t < 2.0:
		await s.call("wait", 0.05)
		t += 0.05
	await s.call("wait", 0.03)
	await _snap("lf7_end_hit")
	await s.call("wait", 0.25)
	await _snap("lf7_end_after")
	var got := _u(1) - b1
	var fr: Node = player.get("fruit")
	t = 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	var want := Kit.AR_U * AWK * _dk()
	_say("lf7 终结 %s：升空 %.1f 米（应 ≥ 4）、中间木桩 %.2f 单位（应 ≥ %.2f）、传承收掉 %s" % [
			_pf(top >= 4.0 and got >= want * 0.9 and not bool(fr.get("active"))), top, got, want, str(not bool(fr.get("active")))])
	s.call("flush")


# ---------- 远端视角 ----------

func _count_lf() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		if not (c as Node).is_queued_for_deletion() and _mine(c):
			n += 1
	return n

## 这一枚自己的特效节点（Vfx.root 下的直接子节点）：脚本在本传承的文件夹里、或者（往下三层内）有网格用了本传承的着色器。
## 不按名字数：同名的兄弟节点会被 Godot 改名成 @MeshInstance3D@123 这种
func _mine(n: Node, depth := 0) -> bool:
	var sc: Variant = n.get_script()
	if sc is Script and str((sc as Script).resource_path).contains(FOLDER):
		return true
	if n is GeometryInstance3D:
		var m: Variant = (n as GeometryInstance3D).material_override
		if m is ShaderMaterial and (m as ShaderMaterial).shader != null and str((m as ShaderMaterial).shader.resource_path).contains(FOLDER):
			return true
	if depth < 3:
		for c in n.get_children():
			if _mine(c, depth + 1):
				return true
	return false



func _net() -> void:
	if not await _begin(false, 8.0):
		return
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := _fy(c)
	var g := Vector3(c.x, gy, c.z)
	var holder := Node3D.new()
	_d(1).get_parent().add_child(holder)
	holder.global_position = g - side * 4.0
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	holder.add_child(vh)
	Look.attach_half(vh, false)
	await s.call("wait", 0.8)
	var body := vh.get_node_or_null("LfBody")
	var body_ok := body != null and int(body.call("ribbons_n")) == 2
	Look.set_form(vh, true, false)
	await s.call("wait", 0.3)
	var form_ok := bool(body.get("glide")) if body != null else false
	await _snap("lf7_net_form")
	Look.set_form(vh, false, false)
	var vc := vh.global_position + Vector3.UP * 1.0
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_LASH, vc, (c - vc).normalized() * 11.0, 1.0],
		[0.4, Kit.FX_ROPE, vc, c - vc, 0.0],
		[0.4, Kit.FX_ROPE, vc, c - vc, 1.0],
		[0.3, Kit.FX_BIND, c, Vector3.UP, 2.0],
		[0.3, Kit.FX_BIND, c, Vector3.UP, 9.0],
		[0.3, Kit.FX_WHIRL, vc, Vector3.UP, 12.0 + 400.0],
		[0.3, Kit.FX_RWIND, vc, f, 0.25],
		[0.4, Kit.FX_DANCE, vc, f * 18.0, 0.55],
		[0.6, Kit.FX_ROPE, vc, f * 16.0, 3.0],
		[0.4, Kit.FX_SKY, g + f * 6.0, Vector3.UP, 1.0],
		[1.4, Kit.FX_EAT, vc, Vector3.UP, 1000.0],
		[0.3, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		peak = maxi(peak, _count_lf())
		if int(e[1]) in [Kit.FX_LASH, Kit.FX_ROPE, Kit.FX_WHIRL, Kit.FX_DANCE, Kit.FX_SKY, Kit.FX_BIND]:
			await s.call("wait", 0.1)
			await _snap("lf7_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	await s.call("wait", 0.4)
	Look.detach_half(vh, 0.3)
	# 木桩身上的绫圈 4 秒才散：等够
	await s.call("wait", 4.5)
	var left := _count_lf()
	if left > 0:
		var names: Array = []
		for cn in Vfx.root.get_children():
			if not (cn as Node).is_queued_for_deletion() and _mine(cn):
				names.append(str(cn.name))
		_say("lf7 远端 还剩：%s" % str(names))
	var gone := vh.get_node_or_null("LfBody") == null
	holder.queue_free()
	_say("lf7 远端 %s：木偶外形 %s · 滑翔展翼 %s · 远端画面 %d 条放完（同时最多 %d 个节点）· 4.5 秒后剩 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and form_ok and peak >= 8 and left == 0 and gone), str(body_ok), str(form_ok), seq.size(), peak, left, str(gone)])
	s.call("flush")
