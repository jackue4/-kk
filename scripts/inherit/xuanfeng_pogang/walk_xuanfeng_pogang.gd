extends RefCounted
## 上古传承「旋风破罡」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=xp42_look,xp42_e,xp42_z,xp42_q,xp42_r,xp42_3c,xp42_chain,xp42_aw,xp42_end,xp42_net --touch
## 试剑台、面前三个木桩（tsb_show 摆的：中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米；地上的木桩能直接挪位置 = 能被托起 / 卷过来）。
## 每条打一行 PASS / FAIL + 量到的数；连拍存 _shots/preview/tsb_yujian_xp42_<条>_<n>.jpg。伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = 单位 × 熟练倍率（觉醒再 ×1.3）。
## 断言量的是机制本身：破罡层数、罡碎破防、风柱真的托起来、旋风身真的把人卷过来、龙卷枪吃层数、3C（贴地高度 / 速度上限 / 漂移转向 / 不吃击退 / 镜头摆 / 触屏字）、
## 觉醒风柱会追、终结收尾、远端画面不报错且节点清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/xuanfeng_pogang/kit_xuanfeng_pogang.gd")
const Look := preload("res://scripts/inherit/xuanfeng_pogang/look_xuanfeng_pogang.gd")
const ID := "xuanfeng_pogang"
const TAGS := ["xp42_look", "xp42_e", "xp42_z", "xp42_q", "xp42_r", "xp42_3c", "xp42_chain", "xp42_aw", "xp42_end", "xp42_net"]
const AWK := 1.3
const FOLDER := "xuanfeng_pogang"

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


func _fy(p: Vector3) -> float:
	return float(kit.call("floor_y", p))


func _flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("xp42_look"):
		await _look()
	if only.has("xp42_e"):
		await _e()
	if only.has("xp42_z"):
		await _z()
	if only.has("xp42_q"):
		await _q()
	if only.has("xp42_r"):
		await _r()
	if only.has("xp42_3c"):
		await _3c()
	if only.has("xp42_chain"):
		await _chain()
	if only.has("xp42_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("xp42_end"):
		await _finisher()
	if only.has("xp42_net"):
		await _net()
	s.call("flush")
	_say("xp42 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "XuanfengPogangKit"
	if not ok:
		_say("xp42 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


## 每条开头：木桩回满、冷却清、层数清，站到中间木桩前 dist 米；等人在空战里、闲着
func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	if bool(kit.call("whirl_on")):
		kit.call("_whirl_end", false)
	s.call("_reset")
	kit.call("_reset_state")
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


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 6.0):
		return
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("XpBody")
	var minis := int(body.call("minis_n")) if body != null else -1
	var arms := int(body.call("arms_n")) if body != null else -1
	for k in 3:
		await _snap("xp42_look_%d" % k)
		await s.call("wait", 0.25)
	_say("xp42 外形 %s：绕身小旋风 %d 股（应 3）、风缠臂 %d 条（应 2）" % [_pf(body != null and minis == 3 and arms == 2), minis, arms])
	s.call("flush")


# ---------- E 风刃 ----------

func _e() -> void:
	if not await _begin(false, 5.0):
		return
	var b := [_u(0), _u(1), _u(2)]
	await _press(0)
	for k in 4:
		await s.call("wait", 0.07)
		await _snap("xp42_e_%d" % k)
	await s.call("wait", 0.7)
	var c := _u(1) - float(b[0 + 1])
	var side := _u(0) - float(b[0]) + _u(2) - float(b[2])
	var want := Kit.E_CAP * _dk()
	var st := int(kit.call("stacks_of", _d(1)))
	_say("xp42 E %s：中间木桩 %.2f 单位（应 %.2f，一扇最多吃两道）、两侧合计 %.2f、中间破罡 %d 层（应 2）、头顶风环 %s" % [
			_pf(c >= want * 0.85 and c <= want * 1.05 + 0.02 and st == 2 and _d(1).has_meta("xp42_badge")), c, want, side, st, str(_d(1).has_meta("xp42_badge"))])
	await _snap("xp42_e_badge")
	s.call("flush")


# ---------- Z 卷风柱 ----------

func _z() -> void:
	if not await _begin(false, 8.0):
		return
	var b1 := _u(1)
	var d := _d(1)
	await _press(1)
	await s.call("wait", 0.2)
	var early := _u(1) - b1
	await _snap("xp42_z_warn")
	var peak := 0.0
	var t_peak := 0.0
	for k in 42:
		await s.call("wait", 0.05)
		var h := d.global_position.y - _fy(d.global_position)
		if h > peak:
			peak = h
			t_peak = float(k) * 0.05
		if k == 4 or k == 8 or k == 14:
			await _snap("xp42_z_%d" % k)
	var end_h := d.global_position.y - _fy(d.global_position)
	var got := _u(1) - b1
	var want := Kit.Z_U * _dk()
	var st := int(kit.call("stacks_of", d))
	_say("xp42 Z %s：预警中掉 %.2f（应 0）、木桩托起最高 %.1f 米（应 ≥ 3，%.2f 秒时）、落回 %.2f 米、%.2f 单位（应 %.2f）、破罡 %d 层（应 1）" % [
			_pf(early < 0.02 and peak >= 3.0 and end_h < 0.3 and got >= want * 0.85 and got <= want * 1.1 and st == 1), early, peak, t_peak, end_h, got, want, st])
	s.call("flush")


# ---------- Q 旋风身（卷人 + 散开一炸）----------

func _q() -> void:
	if not await _begin(false, 3.6):
		return
	var d := _d(1)
	var p := player as Node3D
	var d0 := _flat_d(p.global_position, d.global_position)
	var b1 := _u(1)
	await _press(2)
	var t := 0.0
	while not bool(kit.call("whirl_on")) and t < 0.6:
		await s.call("wait", 0.02)
		t += 0.02
	var on := bool(kit.call("whirl_on"))
	for k in 4:
		await s.call("wait", 0.35)
		await _snap("xp42_q_%d" % k)
	var d1 := _flat_d(p.global_position, d.global_position)
	var mid := _u(1) - b1
	kit.call("press", 2)      # 再按 Q：提前散开一炸
	await s.call("wait", 0.05)
	await _snap("xp42_q_burst")
	await s.call("wait", 0.4)
	var off := not bool(kit.call("whirl_on"))
	var hero: Node3D = player.get("hero")
	var got := _u(1) - b1
	var cap := (Kit.Q_CAP + Kit.Q_BURST_U) * _dk()
	_say("xp42 Q %s：化旋风 %s、木桩被卷近 %.1f → %.1f 米（应近 ≥ 1）、卷中 %.2f 单位（应 > 0、≤ %.2f）、再按 Q 散开 %s（一炸 %d）、合计 %.2f（≤ %.2f）、人回来 %s" % [
			_pf(on and d0 - d1 >= 1.0 and mid > 0.05 and mid <= Kit.Q_CAP * _dk() + 0.02 and off and _stat("q_burst") == 1 and got <= cap + 0.02 and hero.visible),
			str(on), d0, d1, mid, Kit.Q_CAP * _dk(), str(off), _stat("q_burst"), got, cap, str(hero.visible)])
	s.call("flush")


# ---------- R 破罡龙卷枪（吃层数、必定破防）----------

func _r() -> void:
	if not await _begin(false, 7.0):
		return
	var d := _d(1)
	kit.call("set_stacks", d, 2)
	var p := player as Node3D
	var p0 := p.global_position
	var b1 := _u(1)
	await _press(3)
	for k in 5:
		await s.call("wait", 0.08)
		await _snap("xp42_r_%d" % k)
	var t := 0.0
	while bool(kit.call("spear_on")) and t < 1.2:
		await s.call("wait", 0.05)
		t += 0.05
	await s.call("wait", 0.1)
	await _snap("xp42_r_end")
	var moved := p0.distance_to(p.global_position)
	var got := _u(1) - b1
	var want := (Kit.R_U + Kit.R_STACK_U * 2.0) * _dk()
	var st := int(kit.call("stacks_of", d))
	_say("xp42 R %s：钻了 %.1f 米（应 ≥ 10）、中间木桩 %.2f 单位（2 层应 %.2f）、吃掉层数后剩 %d（应 0）、枪记的层数 %d、命中 %d" % [
			_pf(moved >= 10.0 and got >= want * 0.9 and got <= want * 1.1 and st == 0 and int((kit.get("stat") as Dictionary).get("spear_stacks", -1)) == 2),
			moved, got, want, st, int((kit.get("stat") as Dictionary).get("spear_stacks", -1)), _stat("spear_hit")])
	s.call("flush")


# ---------- 3C：御风骑旋 ----------

func _3c() -> void:
	if not await _begin(false, 12.0):
		return
	var cam: Node = player.get("cam")
	var p := player as Node3D
	# 背对木桩跑（别把木桩卷进来）
	var yaw := float(cam.get("yaw")) + PI
	cam.call("snap", yaw, CameraRig.PITCH_DEFAULT, float(cam.get("zoom")))
	await s.call("wait", 0.2)
	var dist0 := float((cam.get("req") as Dictionary)["dist"])
	await _press(2)
	await s.call("wait", 0.45)
	var h := p.global_position.y - _fy(p.global_position)
	var hero: Node3D = player.get("hero")
	var hidden := not hero.visible
	var form_ok := hero.get_parent().get_node_or_null("XpWhirl") != null
	await _snap("xp42_3c_0")
	Input.action_press("move_forward")
	var rmin := 9.0
	var rmax := -9.0
	for k in 15:
		await s.call("wait", 0.1)
		var r := float((cam.get("req") as Dictionary)["roll"])
		rmin = minf(rmin, r)
		rmax = maxf(rmax, r)
		if k == 7:
			await _snap("xp42_3c_run")
	var v0: Vector3 = (kit.call("whirl_info") as Dictionary)["vel"]
	var spd := v0.length()
	Input.action_release("move_forward")
	Input.action_press("move_right")
	await s.call("wait", 0.4)
	var v1: Vector3 = (kit.call("whirl_info") as Dictionary)["vel"]
	await _snap("xp42_3c_turn")
	Input.action_release("move_right")
	var ang := rad_to_deg(Vector2(v0.x, v0.z).angle_to(Vector2(v1.x, v1.z)))
	var dist1 := float((cam.get("req") as Dictionary)["dist"])
	var hk: Dictionary = kit.call("hurt_hook", _d(1), {"kb": 20.0, "launch": "up", "dmg": 1.0})
	var kb0 := float((hk.get("info", {"kb": 99.0}) as Dictionary).get("kb", 99.0))
	var txt := str(kit.call("btn_text", "attack"))
	var qtxt := str(kit.call("touch_text", 2))
	var locked := bool(kit.call("attack_locked"))
	var bits := int(kit.call("net_bits"))
	await s.call("wait", 0.1)
	kit.call("press", 2)
	await s.call("wait", 0.9)
	var dist2 := float((cam.get("req") as Dictionary)["dist"])
	var back := hero.visible and not bool(kit.call("whirl_on")) and int(kit.call("net_bits")) == 0
	await _snap("xp42_3c_end")
	_say("xp42 3C 离地 %s：%.2f 米（应 1.2 ± 0.3）" % [_pf(absf(h - Kit.Q_H) <= 0.3), h])
	_say("xp42 3C 速度 %s：摇杆向前 1.5 秒 %.1f 米/秒（应 13.5~15.2）" % [_pf(spd >= 13.5 and spd <= 15.2), spd])
	_say("xp42 3C 漂移 %s：打右 0.4 秒速度方向只转了 %.0f°（应 15°~60°）" % [_pf(absf(ang) >= 15.0 and absf(ang) <= 60.0), absf(ang)])
	_say("xp42 3C 受击 %s：击退 20 → %.1f（应 0）" % [_pf(kb0 < 0.01), kb0])
	_say("xp42 3C 镜头 %s：roll 摆动 %.3f ~ %.3f（应有正有负）、距离 ×%.2f → ×%.2f（应 ≥ 1.3 倍于平时 ×%.2f）、结束 0.9 秒后 ×%.2f（应回到 < 1.05）" % [
			_pf(rmin < -0.004 and rmax > 0.004 and dist1 >= dist0 * 1.3 and dist2 < 1.05), rmin, rmax, dist0, dist1, dist0, dist2])
	_say("xp42 3C 外形 %s：英雄藏起 %s、龙卷在 %s、状态位 %d（应含第 17 位）、结束后人回来 + 位清零 %s" % [
			_pf(hidden and form_ok and (bits & (1 << 17)) != 0 and back), str(hidden), str(form_ok), bits, str(back)])
	_say("xp42 3C 触屏 %s：「攻」写「%s」（应 旋）、Q 写「%s」（应 散）、M1 锁 %s" % [_pf(txt == "旋" and qtxt == "散" and locked), txt, qtxt, str(locked)])
	s.call("flush")


# ---------- 串联：E（2 层）→ Z（3 层）→ E（罡碎破防）→ R ----------

func _chain() -> void:
	if not await _begin(false, 5.0):
		return
	var b1 := _u(1)
	var d := _d(1)
	await _press(0)
	await s.call("wait", 0.6)
	var s1 := int(kit.call("stacks_of", d))
	await _press(1)
	# 风柱 0.4 秒预警后才拔起：等第三层真的叠上（最多 1.2 秒）
	var tz := 0.0
	while tz < 1.2 and int(kit.call("stacks_of", d)) < 3:
		await s.call("wait", 0.05)
		tz += 0.05
	await s.call("wait", 0.1)
	var s2 := int(kit.call("stacks_of", d))
	await _snap("xp42_chain_0")
	(kit.get("cds") as Array)[0] = 0.0
	await _press(0)
	await s.call("wait", 0.1)
	await _snap("xp42_chain_1")
	await s.call("wait", 0.5)
	var brk := _stat("break")
	await _press(3)
	for k in 3:
		await s.call("wait", 0.15)
		await _snap("xp42_chain_%d" % (k + 2))
	await s.call("wait", 0.8)
	var got := _u(1) - b1
	var want := (Kit.E_CAP + Kit.Z_U + Kit.E_U + Kit.G_BONUS + Kit.R_U) * _dk()
	_say("xp42 串联 %s：E 后 %d 层（应 2）、Z 后 %d 层（应 3）、第二道 E 罡碎 %d 次（应 1）、龙卷枪中 %d、合计 %.2f 单位（应 ≥ %.2f）" % [
			_pf(s1 == 2 and s2 == 3 and brk >= 1 and _stat("spear_hit") >= 1 and got >= want * 0.9), s1, s2, brk, _stat("spear_hit"), got, want])
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 6.0):
		return
	var bs := [_u(0), _u(1), _u(2)]
	await _press(0)
	await s.call("wait", 0.25)
	var n := (kit.get("_blades") as Array).size()
	for k in 4:
		await s.call("wait", 0.15)
		await _snap("xp42_ae_%d" % k)
	await s.call("wait", 1.2)
	# 八道轮着分给最近的几个人（觉醒开场演出后镜头转了，人不一定正对中间那根）：量挨得最多的那根 + 三根合计
	var mx := 0.0
	var all := 0.0
	for i in 3:
		var du := _u(i) - float(bs[i])
		mx = maxf(mx, du)
		all += du
	var one := Kit.AE_U * AWK * _dk()
	var cap := (Kit.AE_CAP + Kit.AE_TOUCH_U) * AWK * _dk()
	_say("xp42 觉醒 E %s：风刃 %d 道（应 8）、挨得最多的一根 %.2f 单位（应 ≥ 两道 %.2f、≤ 封顶 %.2f）、三根合计 %.2f（应 ≥ 六道 %.2f）" % [
			_pf(n == Kit.AE_N and mx >= one * 2.0 * 0.85 and mx <= cap + 0.02 and all >= one * 6.0 * 0.85), n, mx, one * 2.0, cap, all, one * 6.0])
	s.call("flush")


func Proj_n() -> int:
	var pj: GDScript = load("res://scripts/spell_projectile.gd")
	return (pj.call("targets", player.get_tree()) as Array).size()


func _az() -> void:
	if not await _begin(true, 12.0):
		return
	var bs := [_u(0), _u(1), _u(2)]
	await _press(1)
	var tw := 0.0
	while (kit.get("_pills") as Array).is_empty() and tw < 0.6:
		await s.call("wait", 0.02)
		tw += 0.02
	var pills: Array = kit.get("_pills")
	var g0: Vector3 = (pills[0] as Dictionary)["p"] if not pills.is_empty() else Vector3.ZERO
	for k in 4:
		await s.call("wait", 0.35)
		await _snap("xp42_az_%d" % k)
	var g1: Vector3 = (pills[0] as Dictionary)["p"] if not (kit.get("_pills") as Array).is_empty() else g0
	var moved := _flat_d(g0, g1)
	var near0 := 99.0
	for i in 3:
		near0 = minf(near0, _flat_d(g0, _d(i).global_position))
	await s.call("wait", 1.3)
	# 追的是离风柱最近的那根（觉醒开场演出后镜头转了，人不一定正对中间那根）：量挨得最多的那根
	var best := 0
	var bu := -1.0
	for i in 3:
		var du := _u(i) - float(bs[i])
		if du > bu:
			bu = du
			best = i
	var end_d := _flat_d(g1, _d(best).global_position)
	var cap := Kit.AZ_TU * float(Kit.AZ_MAX) * AWK * _dk()
	_say("xp42 觉醒 Z %s：风柱起点离最近的木桩 %.1f 米、1.4 秒走了 %.1f 米（应 ≥ 起点距离 − 2.5）、停在第 %d 根旁 %.1f 米（应 ≤ 2）、那根 %.2f 单位（应 ≥ %.2f、≤ %.2f）、托着跳了 %d 下" % [
			_pf(moved >= near0 - 2.5 and moved >= 2.0 and end_d <= 2.0 and bu >= Kit.AZ_TU * 2.0 * AWK * _dk() * 0.85 and bu <= cap + 0.02),
			near0, moved, best, end_d, bu, Kit.AZ_TU * 2.0 * AWK * _dk(), cap, _stat("az_tick")])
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
		await _snap("xp42_aq_%d" % k)
	var d1 := _flat_d(p.global_position, d.global_position)
	# 升空：镜头抬到最高、推摇杆往前
	var cam: Node = player.get("cam")
	var pitch0 := float(cam.get("pitch"))
	Input.action_press("move_forward")
	for k in 25:
		cam.set("pitch", CameraRig.PITCH_MAX)
		await s.call("wait", 0.04)
	Input.action_release("move_forward")
	cam.set("pitch", pitch0)
	var h := p.global_position.y - _fy(p.global_position)
	await _snap("xp42_aq_up")
	var got := _u(1) - b1
	kit.call("press", 2)
	await s.call("wait", 0.5)
	var cap := Kit.AQ_CAP * AWK * _dk()
	_say("xp42 觉醒 Q %s：6.5 米卷人 %.1f → %.1f 米、升空到离地 %.1f 米（应 ≥ 3）、木桩 %.2f 单位（应 > 0、≤ %.2f + 一炸）" % [
			_pf(d0 - d1 >= 1.5 and h >= 3.0 and got > 0.05 and got <= cap + Kit.Q_BURST_U * AWK * _dk() + 0.02), d0, d1, h, got, cap])
	s.call("flush")


# ---------- 觉醒 R 九霄破罡 = 终结 ----------

func _finisher() -> void:
	if not await _begin(true, 6.0):
		return
	var p := player as Node3D
	var b1 := _u(1)
	var y0 := p.global_position.y
	await _press(3)
	var top := 0.0
	for k in 6:
		await s.call("wait", 0.2)
		top = maxf(top, p.global_position.y - y0)
		await _snap("xp42_end_%d" % k)
	var fr: Node = player.get("fruit")
	var t := 0.0
	while _stat("ar_hit") + _stat("ar_miss") < 1 and t < 2.0:
		await s.call("wait", 0.05)
		t += 0.05
	await s.call("wait", 0.03)
	await _snap("xp42_end_hit")
	await s.call("wait", 0.2)
	await _snap("xp42_end_after")
	var got := _u(1) - b1
	t = 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	var hero: Node3D = player.get("hero")
	var want := Kit.AR_U * AWK * _dk()
	_say("xp42 终结 %s：升到 %.1f 米高（应 ≥ 9）、中间木桩 %.2f 单位（应 ≥ %.2f）、%.1f 秒后传承收掉 %s、人在 %s" % [
			_pf(top >= 9.0 and got >= want * 0.85 and not bool(fr.get("active")) and hero.visible), top, got, want, t, str(not bool(fr.get("active"))), str(hero.visible)])
	s.call("flush")


# ---------- 远端视角：remote_fx 每个号放一遍 + 联机木偶挂外形 / 旋风身，3 秒后节点清零 ----------

func _count_nodes() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		if not (c as Node).is_queued_for_deletion() and _mine(c):
			n += 1
	return n


func _net() -> void:
	if not await _begin(false, 8.0):
		return
	var vhs: GDScript = load("res://scripts/voxel_hero.gd")
	var f: Vector3 = player.get("cam").call("flat_forward")
	var side := f.cross(Vector3.UP).normalized()
	var c := _d(1).global_position + Vector3.UP * 1.0
	var gy := _fy(c)
	var holder := Node3D.new()
	_d(1).get_parent().add_child(holder)
	holder.global_position = Vector3(c.x, gy, c.z) - side * 4.0
	var vh: Node3D = vhs.new({}, true, false, 2, "")
	holder.add_child(vh)
	Look.attach_half(vh, false)
	await s.call("wait", 0.6)
	var body := vh.get_node_or_null("XpBody")
	var body_ok := body != null and int(body.call("minis_n")) == 3
	await _snap("xp42_net_look")
	Look.set_form(vh, true, false)
	await s.call("wait", 0.4)
	var form_ok := not vh.visible and holder.get_node_or_null("XpWhirl") != null
	await _snap("xp42_net_form")
	Look.set_form(vh, false, false)
	await s.call("wait", 0.1)
	var unform_ok := vh.visible
	var vc := vh.global_position + Vector3.UP * 1.0
	var g := Vector3(c.x, gy, c.z)
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_BLADE, vc, (c - vc).normalized() * 20.0, 3.0],
		[0.4, Kit.FX_WARN, g + side * 3.0, Vector3.UP, 3.0 + 400.0],
		[0.4, Kit.FX_PILLAR, g + side * 3.0, Vector3.ZERO, 6.0 + 10.0 * 10.0],
		[0.3, Kit.FX_GUARD, c, Vector3.UP, 2.0],
		[0.3, Kit.FX_GUARD, c, Vector3.UP, 9.0],
		[0.3, Kit.FX_RWIND, vc, f, 0.3],
		[0.3, Kit.FX_SPEAR, vc, f * 14.0, 0.4],
		[0.5, Kit.FX_BURST, vc, Vector3.UP, 3.0],
		[0.3, Kit.FX_BLADE, vc, f * 20.0, 1008.0],
		[0.4, Kit.FX_PILLAR, g - side * 3.0, f * 6.0, 1006.0 + 10.0 * 15.0],
		[0.5, Kit.FX_GIANT, g - side * 6.0 + f * 6.0, Vector3.UP, 1.2],
		[1.2, Kit.FX_BURST, g - side * 6.0 + f * 6.0 + Vector3.UP, Vector3.UP, 1007.0],
		[0.3, Kit.FX_EAT, vc, Vector3.UP, 1000.0],
		[0.3, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		peak = maxi(peak, _count_nodes())
		if int(e[1]) in [Kit.FX_BLADE, Kit.FX_PILLAR, Kit.FX_SPEAR, Kit.FX_GIANT, Kit.FX_GUARD]:
			await s.call("wait", 0.08)
			await _snap("xp42_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	await s.call("wait", 0.4)
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.2)
	var left := _count_nodes()
	var gone := vh.get_node_or_null("XpBody") == null and holder.get_node_or_null("XpWhirl") == null
	holder.queue_free()
	_say("xp42 远端 %s：木偶外形 %s · 旋风身藏人换龙卷 %s / 收回 %s · 远端画面 %d 条放完（同时最多 %d 个节点）· 3 秒后剩 %d（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and form_ok and unform_ok and peak >= 3 and left == 0 and gone), str(body_ok), str(form_ok), str(unform_ok), seq.size(), peak, left, str(gone)])
	s.call("flush")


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
