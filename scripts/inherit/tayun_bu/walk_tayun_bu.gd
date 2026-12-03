extends RefCounted
## 上古传承「踏云步」的走查（2026-12-02；tsb_show 按 TAGS 自动调，全部 opt-in）：
##   --tsb-show=yujian --tsb-only=tb44_look,tb44_e,tb44_z,tb44_q,tb44_r,tb44_3c,tb44_chain,tb44_aw,tb44_end,tb44_net --touch
## 试剑台、面前三个木桩（tsb_show 摆的：中间那根在前方，两侧的偏 3.4 米、再往前 1.5 米）。每条打一行 PASS / FAIL + 量到的数；
## 连拍存 _shots/preview/tsb_yujian_tb44_<条>_<n>.jpg（每条结束 flush）。伤害按「单位」量：木桩掉的血 ÷ 英雄基数；期望 = kit 的单位 × 熟练倍率（觉醒招再 ×1.3）。
## 断言量的是机制本身：重力（不按键 1 秒掉多少）、踏（上升多少、生云、云势、踏数、第四下不起）、站云（1 秒高度不变、踏数回满）、
## 镜头慢跟（踏那一下取景中心落后多少）、触屏「踏」、踢中弹起、下踩弹高、云梯能站、九天踏最高 / 落点 / 云势加成、
## 流云千踏人数 / 同人上限、天柱踏云柱、云海无限踏、终结收尾 + 重力关掉、远端画面不报错且节点清零。招式改了就改断言，别删。故意不写 class_name。

const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const InhStore := preload("res://scripts/inherit/inherit_store.gd")
const Kit := preload("res://scripts/inherit/tayun_bu/kit_tayun_bu.gd")
const Look := preload("res://scripts/inherit/tayun_bu/look_tayun_bu.gd")
const InhCine := preload("res://scripts/inherit/inherit_cine.gd")
const ID := "tayun_bu"
const TAGS := ["tb44_look", "tb44_e", "tb44_z", "tb44_q", "tb44_r", "tb44_3c", "tb44_chain", "tb44_aw", "tb44_end", "tb44_net", "tb44_film"]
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


func _p() -> Node3D:
	return player as Node3D


func _alt() -> float:
	return float(kit.call("alt"))


func run(show: Node) -> void:
	s = show
	player = s.get("player")
	var only: Array = s.get("_only")
	if not TAGS.any(func(t: String) -> bool: return only.has(t)):
		return
	await _equip(InhDefs.MAX_LV, 4)
	if only.has("tb44_look"):
		await _look()
	if only.has("tb44_e"):
		await _e()
	if only.has("tb44_z"):
		await _z()
	if only.has("tb44_q"):
		await _q()
	if only.has("tb44_r"):
		await _r()
	if only.has("tb44_3c"):
		await _three_c()
	if only.has("tb44_chain"):
		await _chain()
	if only.has("tb44_aw"):
		await _ae()
		await _az()
		await _aq()
	if only.has("tb44_end"):
		await _finisher()
	if only.has("tb44_net"):
		await _net()
	if only.has("tb44_film"):
		await _film()
	s.call("flush")
	_say("tb44 总 %s（PASS %d · FAIL %d）" % ["PASS" if all_ok else "FAIL", _pass, _fail])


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
	var ok := kit != null and str(kit.name) == "TayunBuKit"
	if not ok:
		_say("tb44 FAIL 不是本传承的 kit：%s" % (str(kit.name) if kit != null else "-"))
		all_ok = false
		_fail += 1
	return ok


## 每条开头：木桩回满、冷却清、踏数回满、场上的云清掉，站到中间木桩前 dist 米（空战，脚离地 0.6 米）
func _begin(aw: bool, dist: float) -> bool:
	s.call("_reset")
	if not await _keep(aw):
		return false
	# 头一回吃（隐藏窗口里着色器现编）登场演出会拖过 tsb_show 等的 150 帧：演出还在的时候人被按在原地、按跳不算
	var tc := 0.0
	while InhCine.node_of(player) != null and tc < 6.0:
		await s.call("wait", 0.1)
		tc += 0.1
	s.call("_reset")
	kit.call("tb_refill")
	(kit.get("stat") as Dictionary).clear()
	player.get("cam").set("yaw", _home_yaw())
	s.call("_park", dist)
	await s.call("wait", 0.3)
	var t := 0.0
	var air = player.get("air")
	while t < 1.2 and int(air.state) != int(air.A.IDLE):
		await s.call("wait", 0.05)
		t += 0.05
	return true


## 把人放到离地 h 米的空中（空战、静止、刚腾空的上托已经过了）
func _hover(h: float) -> void:
	if int(player.get("st")) != int(Player.St.AIR):
		player.call("enter_air_combat")
	player.set("_air_t", 5.0)
	var p := _p().global_position
	var fy := float(kit.call("floor_y", p))
	_p().global_position = Vector3(p.x, fy + h, p.z)
	player.set("velocity", Vector3.ZERO)
	# 挪过去之后刷一遍碰撞（不然 _touching_floor 还认挪之前那一帧踩着的地面，drive_move 当场落地）
	(player as CharacterBody3D).move_and_slide()
	player.set("velocity", Vector3.ZERO)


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


## 真按一下跳（走 player._air 的 Input 那条路，验接口接上了）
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
	while str(kit.call("act_kind")) != "" and t < limit:
		await s.call("wait", 0.05)
		t += 0.05


# ---------- 平时外形 ----------

func _look() -> void:
	if not await _begin(false, 6.0):
		return
	_hover(9.0)
	await s.call("wait", 0.5)
	await _snap("tb44_look_0")
	var hero: Node3D = player.get("hero")
	var body := hero.get_node_or_null("TbBody")
	var feet := 0
	var seal_ok := false
	var beads := -1
	if body != null:
		for n: String in ["TbFoot0", "TbFoot1"]:
			var f := body.get_node_or_null(n) as MeshInstance3D
			if f != null and f.visible and f.global_basis.get_scale().x >= 0.2:
				feet += 1
		var sl := body.get_node_or_null("TbSeal") as MeshInstance3D
		seal_ok = sl != null and sl.visible and sl.global_basis.get_scale().x >= 0.5
		beads = int(body.call("steps_shown"))
	await _jump()
	await s.call("wait", 0.15)
	await _snap("tb44_look_1")
	var mom_shown := int(body.call("mom_shown")) if body != null else -1
	await s.call("wait", 0.5)
	await _snap("tb44_look_2")
	_say("tb44 外形 %s：脚下云 %d 朵（应 2，≥ 0.2 米）、腰后祥云纹 %s、踏数珠 %d 颗（应 3）、踏一下后云势道 %d（应 1）" % [
			_pf(body != null and feet == 2 and seal_ok and beads == 3 and mom_shown == 1), feet, str(seal_ok), beads, mom_shown])
	s.call("flush")


# ---------- E 踏云腿 ----------

func _e() -> void:
	if not await _begin(false, 9.0):
		return
	var before := _u(1)
	await _press(0)
	kit.call("tb_set_steps", 1)
	for k in 3:
		await s.call("wait", 0.06)
		await _snap("tb44_e_%d" % k)
	await _wait_stat("kick_hit", 1, 0.8)
	var y0 := _p().global_position.y
	var steps1 := int(kit.call("steps"))
	await _snap("tb44_e_hit")
	await s.call("wait", 0.3)
	var y1 := _p().global_position.y
	await _snap("tb44_e_up")
	var got := _u(1) - before
	var want := Kit.E_U * _dk()
	_say("tb44 E %s：踢中 %d、木桩 %.2f 单位（应 %.2f）、踢中后 0.3 秒高了 %.2f 米（应 ≥ 1）、踏数 1 → %d（应 2）、云势 %d（应 1）" % [
			_pf(_stat("kick_hit") == 1 and got >= want * 0.85 and got <= want * 1.3 and y1 - y0 >= 1.0 and steps1 == 2 and int(kit.call("mom")) == 1),
			_stat("kick_hit"), got, want, y1 - y0, steps1, int(kit.call("mom"))])
	await s.call("wait", 0.5)
	s.call("flush")


# ---------- Z 落云踏 ----------

func _z() -> void:
	if not await _begin(false, 5.0):
		return
	_hover(7.0)
	var before := _u(1)
	await _press(1)
	await s.call("wait", 0.08)
	await _snap("tb44_z_0")
	await s.call("wait", 0.12)
	await _snap("tb44_z_1")
	await _wait_stat("stomp", 1, 1.2)
	await _snap("tb44_z_2")
	var got := _u(1) - before
	var hi := 0.0
	var t := 0.0
	while t < 1.4:
		hi = maxf(hi, _alt())
		await s.call("wait", 0.03)
		t += 0.03
		if t > 0.1 and t < 0.14:
			await _snap("tb44_z_3")
	await _snap("tb44_z_4")
	var want := Kit.Z_U * _dk()
	_say("tb44 Z %s：踩中 %d、木桩 %.2f 单位（应 %.2f）、之后最高离地 %.1f 米（应 ≥ 5）" % [
			_pf(_stat("stomp_hit") == 1 and got >= want * 0.85 and got <= want * 1.3 and hi >= 5.0), _stat("stomp_hit"), got, want, hi])
	await s.call("wait", 0.4)
	s.call("flush")


# ---------- Q 云梯 ----------

func _q() -> void:
	if not await _begin(false, 8.0):
		return
	_hover(2.0)
	kit.call("tb_set_steps", 0)
	await _press(2)
	await _wait_stat("stair", 1, 0.6)
	await s.call("wait", 0.1)
	var cl: Array = kit.call("clouds")
	var n := cl.size()
	var steps := int(kit.call("steps"))
	var mom := int(kit.call("mom"))
	await _snap("tb44_q_0")
	await s.call("wait", 0.2)
	await _snap("tb44_q_1")
	var stand_ok := false
	var dy := 99.0
	if n >= 2:
		var c2: Node3D = cl[1]
		_p().global_position = c2.global_position + Vector3.UP * 0.5
		player.set("velocity", Vector3.ZERO)
		var t := 0.0
		while not bool(kit.call("on_cloud")) and t < 1.0:
			await s.call("wait", 0.03)
			t += 0.03
		var y0 := _p().global_position.y
		await s.call("wait", 1.0)
		await _snap("tb44_q_stand")
		dy = absf(_p().global_position.y - y0)
		stand_ok = bool(kit.call("on_cloud")) and dy < 0.2
	_say("tb44 Q %s：云 %d 朵（应 4）、踏数 %d（应 3）、云势 %d（应 2）、站上第二朵 1 秒高度变化 %.2f 米（应 < 0.2）%s" % [
			_pf(n == Kit.Q_N and steps == 3 and mom == 2 and stand_ok), n, steps, mom, dy, "" if stand_ok else "（没站住）"])
	await s.call("wait", 0.3)
	s.call("flush")


# ---------- R 九天踏 ----------

func _r() -> void:
	if not await _begin(false, 12.0):
		return
	kit.call("tb_set_mom", 2)
	var before := _u(1)
	await _press(3)
	await s.call("wait", 0.25)
	await _snap("tb44_r_0")
	await s.call("wait", 0.3)
	await _snap("tb44_r_1")
	await s.call("wait", 0.15)
	await _snap("tb44_r_2")
	await _wait_stat("leap_hit", 1, 1.6)
	await s.call("wait", 0.03)
	await _snap("tb44_r_3")
	await s.call("wait", 0.2)
	await _snap("tb44_r_4")
	var peak := float(kit.get("r_peak"))
	var lw: Vector3 = kit.get("last_warn")
	var ll: Vector3 = kit.get("last_land")
	var off := Vector2(lw.x - ll.x, lw.z - ll.z).length() if lw != Vector3.INF and ll != Vector3.INF else 99.0
	var got := _u(1) - before
	var want := minf(Kit.R_U + 2.0 * Kit.MOM_U, Kit.R_CAP) * _dk()
	_say("tb44 R %s：最高离地 %.1f 米（应 ≥ 10）、落点离预警圈心 %.2f 米（应 ≤ 1）、吃云势 %d、木桩 %.2f 单位（应 %.2f，含两层云势）" % [
			_pf(peak >= 10.0 and off <= 1.0 and _stat("mom_eaten") == 2 and got >= want * 0.85 and got <= want * 1.25), peak, off, _stat("mom_eaten"), got, want])
	await s.call("wait", 0.6)
	s.call("flush")


# ---------- 3C：重力 / 踏 / 站云 / 镜头 / 触屏 / 结束恢复悬停 ----------

func _three_c() -> void:
	if not await _begin(false, 10.0):
		return
	var cam: Node = player.get("cam")
	# 1) 重力：空中不按键 1 秒
	_hover(14.0)
	await s.call("wait", 0.05)
	var y0 := _p().global_position.y
	await s.call("wait", 1.0)
	var drop := y0 - _p().global_position.y
	await _snap("tb44_3c_0")
	# 2) 踏一下：0.3 秒内上升、脚下生云、云势 +1；镜头取景中心竖直落后
	_hover(10.0)
	await s.call("wait", 0.4)
	kit.call("tb_refill")
	var base_off := (player.call("center") as Vector3).y - (cam.get("_rq_piv") as Vector3).y
	var clouds0 := (kit.call("clouds") as Array).size()
	var ya := _p().global_position.y
	await _jump()
	var lag := 0.0
	var t := 0.0
	var ymax := ya
	while t < 0.3:
		await s.call("wait", 0.02)
		t += 0.02
		ymax = maxf(ymax, _p().global_position.y)
		lag = maxf(lag, (player.call("center") as Vector3).y - (cam.get("_rq_piv") as Vector3).y - base_off)
	await _snap("tb44_3c_1")
	var rise := ymax - ya
	var clouds1 := (kit.call("clouds") as Array).size()
	var mom1 := int(kit.call("mom"))
	var req_lag := float((cam.get("req") as Dictionary).get("lag", 0.0))
	# 3) 连按：三踏之后第四下不起
	await s.call("wait", 0.15)
	await _jump()
	await s.call("wait", 0.18)
	await _jump()
	await s.call("wait", 0.18)
	await _snap("tb44_3c_2")
	var n_step := _stat("step")
	var vy_before := float((player.get("velocity") as Vector3).y)
	await _jump()
	await s.call("wait", 0.05)
	var vy_after := float((player.get("velocity") as Vector3).y)
	var denied := _stat("step_denied")
	# 4) 落到云上：站住、踏数回满
	t = 0.0
	while not bool(kit.call("on_cloud")) and t < 3.0:
		await s.call("wait", 0.03)
		t += 0.03
	var ys := _p().global_position.y
	await s.call("wait", 1.0)
	await _snap("tb44_3c_3")
	var dys := absf(_p().global_position.y - ys)
	var st_ok := bool(kit.call("on_cloud")) and dys < 0.2 and int(kit.call("steps")) == 3
	# 5) 触屏：空战里「飞」写「踏N」、发 jump
	var tc: Variant = s.get("m").get("touch")
	var txt := ""
	var act := ""
	if tc != null and is_instance_valid(tc) and (tc as Object).has_method("_kit_btn"):
		txt = str((tc as Object).call("_kit_btn", "btn_text", "move"))
		act = str((tc as Object).call("_kit_btn", "btn_act", "move"))
	var touch_ok := txt.begins_with("踏") and act == "jump"
	_say("tb44 3C %s：不按键 1 秒掉了 %.1f 米（应 ≥ 4）· 踏一下 0.3 秒升 %.1f 米（应 ≥ 2）、云 %d → %d、云势 %d（应 1）· 镜头 lag %.2f、取景中心落后最多 %.2f 米（应 ≥ 0.4）· 连按踏了 %d 下（应 3）、第四下 %d 次拒（应 1，vy %.1f → %.1f）· 落云站住 %s（1 秒变化 %.2f、踏数 %d）· 触屏「%s」/ %s" % [
			_pf(drop >= 4.0 and rise >= 2.0 and clouds1 == clouds0 + 1 and mom1 == 1 and lag >= 0.4 and n_step == 3 and denied == 1 and vy_after <= vy_before + 0.5 and st_ok and touch_ok),
			drop, rise, clouds0, clouds1, mom1, req_lag, lag, n_step, denied, vy_before, vy_after, str(st_ok), dys, int(kit.call("steps")), txt, act])
	# 6) 传承结束：空战恢复悬停（1 秒不掉）
	var fr: Node = player.get("fruit")
	fr.call("end", "reset")
	await s.call("wait", 0.3)
	_hover(8.0)
	await s.call("wait", 0.1)
	var yh := _p().global_position.y
	await s.call("wait", 1.0)
	var dh := absf(_p().global_position.y - yh)
	var tc_txt := ""
	if tc != null and is_instance_valid(tc) and (tc as Object).has_method("_kit_btn"):
		tc_txt = str((tc as Object).call("_kit_btn", "btn_text", "move"))
	await _snap("tb44_3c_4")
	_say("tb44 3C 结束 %s：传承收掉后空战 1 秒高度变化 %.2f 米（应 < 0.3，悬停）、触屏「飞」字恢复「%s」（应空）" % [_pf(dh < 0.3 and tc_txt == ""), dh, tc_txt])
	s.call("flush")


# ---------- 串联：踏 × 2 → E 弹起 → Z 吃三层 → R ----------

func _chain() -> void:
	if not await _begin(false, 8.0):
		return
	_hover(3.0)
	await s.call("wait", 0.1)
	var before := _u(1)
	await _jump()
	await s.call("wait", 0.2)
	await _jump()
	await s.call("wait", 0.15)
	var m0 := int(kit.call("mom"))
	await _press(0)
	await _wait_stat("kick_hit", 1, 0.8)
	await _wait_idle(0.5)
	var m1 := int(kit.call("mom"))
	await _snap("tb44_chain_0")
	await _press(1)
	await _wait_stat("stomp", 1, 1.4)
	var eaten := _stat("mom_eaten")
	await _snap("tb44_chain_1")
	await _wait_idle(0.5)
	await s.call("wait", 0.25)
	await _press(3)
	await _wait_stat("leap", 1, 0.6)
	await s.call("wait", 0.3)
	await _snap("tb44_chain_2")
	var tt := 0.0
	while _stat("leap_hit") + _stat("leap_miss") < 1 and tt < 2.0:
		await s.call("wait", 0.03)
		tt += 0.03
	await s.call("wait", 0.05)
	await _snap("tb44_chain_3")
	var got := _u(1) - before
	var want := (Kit.E_U + Kit.Z_U + 3.0 * Kit.MOM_U + Kit.R_U) * _dk()
	_say("tb44 串联 %s：踏两下云势 %d、E 踢中 %d 后云势 %d（应 3）、Z 吃掉 %d 层、R 落地 %d、中间木桩合计 %.2f 单位（应 ≥ %.2f）" % [
			_pf(m0 == 2 and _stat("kick_hit") == 1 and m1 == 3 and eaten == 3 and _stat("leap_hit") == 1 and got >= want * 0.85), m0, _stat("kick_hit"), m1, eaten,
			_stat("leap_hit"), got, want * 0.85])
	await s.call("wait", 0.4)
	s.call("flush")


# ---------- 觉醒 E / Z / Q ----------

func _ae() -> void:
	if not await _begin(true, 6.0):
		return
	_hover(2.5)
	var b := [_u(0), _u(1), _u(2)]
	await _press(0)
	for k in 5:
		await s.call("wait", 0.1)
		await _snap("tb44_ae_%d" % k)
	await _wait_idle(1.5)
	var dmg := [_u(0) - float(b[0]), _u(1) - float(b[1]), _u(2) - float(b[2])]
	var one := Kit.AE_U * AWK * _dk()
	var hit_n := 0
	var capped := true
	for x: float in dmg:
		if x > one * 0.5:
			hit_n += 1
		if x > one * Kit.AE_SAME * 1.15 + 0.02:
			capped = false
	_say("觉醒 tb44 E %s：连环踢 %d 脚、踢到 %d 个木桩（应 3）、%.2f / %.2f / %.2f（每脚 %.2f，同一人 ≤ %.2f）" % [
			_pf(_stat("ae_hit") == 3 and hit_n == 3 and capped), _stat("ae_hit"), hit_n, dmg[0], dmg[1], dmg[2], one, one * Kit.AE_SAME])
	# 只剩一个人：同一人两脚
	_d(0).position = (_d(0).get("home") as Vector3) + Vector3(0.0, -50.0, 0.0)
	_d(2).position = (_d(2).get("home") as Vector3) + Vector3(0.0, -50.0, 0.0)
	_d(0).set("alive", false)
	_d(2).set("alive", false)
	s.call("_reset")
	_d(0).set("alive", false)
	_d(2).set("alive", false)
	_d(0).position = (_d(0).get("home") as Vector3) + Vector3(0.0, -50.0, 0.0)
	_d(2).position = (_d(2).get("home") as Vector3) + Vector3(0.0, -50.0, 0.0)
	(kit.get("stat") as Dictionary).clear()
	s.call("_park", 6.0)
	_hover(2.5)
	await s.call("wait", 0.2)
	var b1 := _u(1)
	await _press(0)
	await _wait_idle(1.5)
	var one_d := _u(1) - b1
	_say("觉醒 tb44 E 单人 %s：踢了 %d 脚（应 2）、%.2f 单位（应 %.2f）" % [_pf(_stat("ae_hit") == Kit.AE_SAME and one_d >= one * Kit.AE_SAME * 0.85 and one_d <= one * Kit.AE_SAME * 1.2),
			_stat("ae_hit"), one_d, one * Kit.AE_SAME])
	s.call("_reset")
	await s.call("wait", 0.3)
	s.call("flush")


func _az() -> void:
	if not await _begin(true, 5.0):
		return
	_hover(6.0)
	var before := _u(1)
	await _press(1)
	await _wait_stat("stomp", 1, 1.2)
	await s.call("wait", 0.05)
	await _snap("tb44_az_0")
	await s.call("wait", 0.15)
	await _snap("tb44_az_1")
	await s.call("wait", 0.3)
	var got := _u(1) - before
	var want := (Kit.AZ_U + Kit.AZ_PILLAR_U) * AWK * _dk()
	_say("觉醒 tb44 Z %s：踩中 %d、云柱 %d、中间木桩 %.2f 单位（应 %.2f）" % [
			_pf(_stat("stomp_hit") == 1 and _stat("pillar") == 1 and got >= want * 0.85 and got <= want * 1.25), _stat("stomp_hit"), _stat("pillar"), got, want])
	await s.call("wait", 0.4)
	s.call("flush")


func _aq() -> void:
	if not await _begin(true, 3.0):
		return
	_hover(2.0)
	await _press(2)
	await _wait_stat("sea", 1, 0.6)
	await s.call("wait", 0.05)
	await _snap("tb44_aq_0")
	kit.call("tb_set_steps", 0)
	for k in 6:
		await _jump()
		await s.call("wait", 0.22)
		if k == 3:
			await _snap("tb44_aq_1")
	var ticks := _stat("sea_tick")
	await s.call("wait", 0.6)
	await _snap("tb44_aq_2")
	_say("觉醒 tb44 Q %s：云海 %s、踏数 0 时在云海上方连踏 %d 下（应 6，不扣次数的 %d）、被拒 %d（应 0）、云海黏住木桩 %d 下" % [
			_pf(bool(kit.call("sea_on")) and _stat("step") == 6 and _stat("step_free") == 6 and _stat("step_denied") == 0 and _stat("sea_tick") + ticks >= 1),
			str(kit.call("sea_on")), _stat("step"), _stat("step_free"), _stat("step_denied"), _stat("sea_tick")])
	await s.call("wait", 0.3)
	s.call("flush")


# ---------- 觉醒 R 九霄踏月 = 终结：放完觉醒和传承一起收掉、重力关掉、云清掉 ----------

func _finisher() -> void:
	if not await _begin(true, 9.0):
		return
	var before := _u(1)
	await _press(3)
	await s.call("wait", 0.3)
	await _snap("tb44_end_0")
	await s.call("wait", 0.4)
	await _snap("tb44_end_1")
	var t0 := 0.0
	while _stat("moon_hit") + _stat("moon_miss") < 1 and t0 < 3.0:
		await s.call("wait", 0.03)
		t0 += 0.03
		if t0 > 0.3 and t0 < 0.34:
			await _snap("tb44_end_2")
	await s.call("wait", 0.04)
	await _snap("tb44_end_3")
	await s.call("wait", 0.2)
	await _snap("tb44_end_4")
	var peak := float(kit.get("r_peak"))
	var got := _u(1) - before
	var fr: Node = player.get("fruit")
	var t := 0.0
	while bool(fr.get("active")) and t < 6.0:
		await s.call("wait", 0.1)
		t += 0.1
	await s.call("wait", 0.4)
	var left := _count()
	_hover(8.0)
	await s.call("wait", 0.1)
	var yh := _p().global_position.y
	await s.call("wait", 0.8)
	var dh := absf(_p().global_position.y - yh)
	await _snap("tb44_end_5")
	var want := Kit.AR_U * AWK * _dk()
	_say("tb44 终结 %s：最高离地 %.1f 米（应 ≥ 20）、砸中 %d、中间木桩 %.2f 单位（应 ≥ %.2f）、%.1f 秒后传承收掉 %s、云剩 %d 朵（应 0）、之后空战 0.8 秒高度变化 %.2f（应 < 0.3）" % [
			_pf(peak >= 20.0 and _stat("moon_hit") == 1 and got >= want * 0.85 and not bool(fr.get("active")) and left == 0 and dh < 0.3),
			peak, _stat("moon_hit"), got, want, t, str(not bool(fr.get("active"))), left, dh])
	s.call("flush")


# ---------- 远端视角：remote_fx 每个号放一遍 + 联机木偶挂外形 / 第 17 位，3 秒后节点清零 ----------

func _count() -> int:
	var n := 0
	for c in Vfx.root.get_children():
		var sc: Variant = c.get_script()
		if sc != null and (sc as Script).resource_path.ends_with("tb_cloud.gd") and not c.is_queued_for_deletion():
			n += 1
	return n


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
	Look.set_form(vh, true, false)
	await s.call("wait", 0.7)
	var body := vh.get_node_or_null("TbBody")
	var body_ok := body != null and body.get_node_or_null("TbSeal") != null
	await _snap("tb44_net_look")
	var vc := vh.global_position
	var g := Vector3(c.x, gy, c.z)
	var seq: Array = [
		[0.0, Kit.FX_EAT, vc, Vector3.UP, 0.0],
		[0.3, Kit.FX_STEP, vc + Vector3.UP * 2.0, Vector3.UP, Kit.CLOUD_R + 100.0 * Kit.CLOUD_LIFE],
		[0.3, Kit.FX_KICK, vc + Vector3.UP * 1.0, c - (vc + Vector3.UP * 1.0), 1.0],
		[0.3, Kit.FX_STOMP, g, Vector3.UP, Kit.Z_R],
		[0.3, Kit.FX_STAIR, vc + f * 3.0 + Vector3.UP * 2.0, f * 3.0 + Vector3.UP * 2.0, float(Kit.Q_N) + 100.0 * 2.0],
		[0.3, Kit.FX_LEAP, vc, g + side * 2.0 - vc, 0.8],
		[0.5, Kit.FX_STOMP, g + side * 2.0, Vector3.UP, Kit.R_R + 100.0],
		[0.3, Kit.FX_SEA, g - side * 2.0, Vector3.UP, Kit.AQ_R + 100.0 * 2.0],
		[0.3, Kit.FX_PILLAR, g, Vector3.UP, 6.0 + 1000.0],
		[0.3, Kit.FX_MOON, vc + f * 10.0 + Vector3.UP * 6.0, -f, 0.8],
		[0.3, Kit.FX_KICK, vc + Vector3.UP * 1.0, c - (vc + Vector3.UP * 1.0), 1001.0],
		[0.3, Kit.FX_STEP, vc + Vector3.UP * 3.0, Vector3.UP, 2.0 + 300.0 + 1000.0],
		[0.3, Kit.FX_EAT, vc, Vector3.UP, 1000.0],
		[0.3, Kit.FX_END, vc, Vector3.UP, 0.0],
	]
	var shot := 0
	var peak := 0
	for e: Array in seq:
		await s.call("wait", float(e[0]))
		Kit.remote_fx(int(e[1]), e[2], e[3], float(e[4]), Color.WHITE)
		peak = maxi(peak, _count())
		if int(e[1]) in [Kit.FX_STEP, Kit.FX_STOMP, Kit.FX_STAIR, Kit.FX_SEA, Kit.FX_MOON]:
			await s.call("wait", 0.08)
			await _snap("tb44_net_%d" % shot)
			shot += 1
	Look.set_half_aw(vh, true)
	Look.set_form(vh, false, true)
	await s.call("wait", 0.4)
	Look.detach_half(vh, 0.3)
	await s.call("wait", 3.2)
	var left := _count()
	var gone := vh.get_node_or_null("TbBody") == null and vh.get_node_or_null("TbBody_out") == null
	vh.queue_free()
	_say("tb44 远端 %s：木偶外形 %s · 远端画面 %d 条放完（同时最多 %d 朵云）· 3 秒后剩 %d 朵（应 0）· 外形摘干净 %s" % [
			_pf(body_ok and peak >= 5 and left == 0 and gone), str(body_ok), seq.size(), peak, left, str(gone)])
	s.call("flush")


# ---------- 美术逐帧（2026-12-02 美术打磨）：每招放一遍、连拍，拼总览和化龙 / 佛掌 / 熔岩同一时刻并排看 ----------
# 存 _shots/preview/tsb_yujian_tb44_film_<招>_<nn>.jpg；断言只管「这一招真的放出来了」（画面靠看）

func _film_shots(tag: String, n: int, gap: float) -> void:
	for k in n:
		await s.call("wait", gap)
		await _snap("tb44_film_%s_%02d" % [tag, k])


func _film() -> void:
	var done: Array = []
	# 踏：连踏三下
	if await _begin(false, 7.0):
		_hover(4.0)
		await s.call("wait", 0.15)
		for k in 3:
			await _jump()
			await _film_shots("step%d" % k, 3, 0.08)
			await s.call("wait", 0.12)
		done.append("step×%d" % _stat("step"))
		s.call("flush")
	var moves := [["e", 0, false, 9.0, 1.5, 8, 0.06], ["z", 1, false, 5.0, 7.0, 10, 0.07], ["q", 2, false, 7.0, 2.0, 8, 0.08],
			["r", 3, false, 11.0, 0.0, 14, 0.09], ["ae", 0, true, 6.0, 2.5, 12, 0.08], ["az", 1, true, 5.0, 6.0, 10, 0.07],
			["aq", 2, true, 6.0, 2.0, 8, 0.1], ["ar", 3, true, 9.0, 0.0, 16, 0.12]]
	for mv: Array in moves:
		if not await _begin(bool(mv[2]), float(mv[3])):
			continue
		if float(mv[4]) > 0.0:
			_hover(float(mv[4]))
			await s.call("wait", 0.1)
		var n0 := (kit.get("log_lines") as Array).size()
		await _press(int(mv[1]))
		await _film_shots(str(mv[0]), int(mv[5]), float(mv[6]))
		done.append("%s:%s" % [mv[0], "出" if (kit.get("log_lines") as Array).size() > n0 else "没出"])
		await _wait_idle(1.5)
		s.call("flush")
	_say("tb44 逐帧 %s：%s" % [_pf(not done.any(func(x: String) -> bool: return x.ends_with("没出"))), ", ".join(done)])
