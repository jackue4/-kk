extends RefCounted
## 旋风破罡（xuanfeng_pogang）的双开 PvP 实测剧本（2026-12-02，凡阶 A 批会话写）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py xuanfeng_pogang [--only=e,z,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒）。
## 对照的「怎么破」：_tasks/inherit/xuanfeng_pogang/DESIGN.md 第三节表格。
## 自定义字段：stacks = 开拍前给 b 的木偶直接摆几层破罡（a_prep 里摆）。
const H := preload("res://_tasks/inherit/pvp/inh_pvp.gd")
const SP := preload("res://scripts/spell_projectile.gd")

## 画面号偏移（号段起点 2260）：2 风刃 · 3 风柱 · 4 破罡层数 · 5 龙卷枪 · 6 旋风身炸开 / 风暴眼 · 7 九霄巨龙卷 · 8 预警圈 · 9 龙卷枪蓄势

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 风刃：0.14 秒出手 + 40 米/秒；每道 0.3、同一人封顶 0.6，每中一道 +1 破罡
	{"name": "e", "do": "skill", "slot": 0, "dist": 8.0, "expect": "hit", "u": 0.6, "stun": 0.15, "fx": [2, 4]},
	# 护体挡得住（飞来的风刃是远程轻击：护体正面单手一拨 = 不掉血，不报「护体挡下」事件，所以按掉血判），挡住也 +1 层（a 那边看不出挡没挡，照样加）
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 8.0, "b": "guard", "expect": "any", "max_u": 0.05},
	# 12 米外看到风刃飞出来再闪（0.16 秒）：出手到打到 0.14 + 0.3 = 0.44 秒，来得及（闪得比出手还早 = 风刃朝闪完的位置放，照样中）
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 12.0, "b": "blink", "b_at": 0.16, "expect": "miss"},
	# 侧移（不闪）出扇：记数不判 —— 扇面越远越宽，看横走来不来得及（结果写回 DESIGN）
	{"name": "e_move", "do": "skill", "slot": 0, "dist": 14.0, "b": "move", "b_at": 0.05, "expect": "any"},
	# 3 层破罡 + 护体：第一道罡碎（破防 +0.2），第二道又被挡（12 米：护体按下 0.4 秒后才到 —— 0.22 秒内挨打算瞬身，瞬身连破防也躲得掉）
	{"name": "e_brk", "do": "skill", "slot": 0, "dist": 12.0, "b": "guard", "stacks": 3, "expect": "hit", "u": 0.5, "lo": 0.5, "hi": 1.7, "fx": [4]},
	# Z 卷风柱：0.16 出手 + 0.5 预警圈（半径 3）→ 卷上去（真人 = 往上掀 + 硬直 0.5，不击飞）
	{"name": "z", "do": "skill", "slot": 1, "dist": 10.0, "expect": "hit", "u": 0.6, "stun": 0.4, "disp": 1.0, "fx": [8, 3]},
	# 预警圈里走出去（一直横移）
	{"name": "z_walk", "do": "skill", "slot": 1, "dist": 10.0, "b": "move", "b_at": 0.05, "expect": "miss"},
	# 预警圈里闪出去
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 10.0, "b": "blink", "b_at": 0.15, "expect": "miss"},
	# Q 旋风身（载具）：开着追上去撞（a 一直朝 b 推摇杆 1.6 秒）；2.5 米内（圆柱）每 0.5 秒 0.1、封顶 0.5。真人卷不动 —— 要开着撞
	{"name": "q", "do": "fn", "fn": "a_q_chase", "dist": 4.0, "expect": "hit", "u": 0.5, "lo": 0.4, "hi": 1.4, "wait": 2.0, "form": true, "fx": [4]},
	# 转弯慢（漂移）：直冲过来时闪开 / 横走让开（a 只朝 b 原来的位置直冲 0.9 秒）
	{"name": "q_blink", "do": "fn", "fn": "a_q_charge", "dist": 5.0, "b": "blink", "b_at": 0.15, "expect": "any", "wait": 2.6, "max_u": 0.14},
	# 绕着跑：隔 9 米看到它直冲过来就横走（贴身了再跑来不及：每 0.5 秒一下硬直）
	{"name": "q_move", "do": "fn", "fn": "a_q_charge", "dist": 9.0, "b": "fn", "b_fn": "b_side", "b_at": 0.1, "expect": "any", "wait": 2.6, "max_u": 0.14, "shot_at": 2.4},
	# 远程照打旋风身（不免伤）：b 放空战剑诀第一式（飞剑）打 a
	{"name": "q_ranged", "do": "skill", "slot": 2, "dist": 7.0, "b": "fn", "b_fn": "b_shoot", "b_at": 0.4, "expect": "any", "wait": 3.0, "a_lost_min": 0.01},
	# 撞上去以后再按 Q = 提前散开一炸（3 米 0.2、推开 10）
	{"name": "q_burst", "do": "fn", "fn": "a_q_burst", "dist": 4.0, "expect": "hit", "u": 0.2, "lo": 0.8, "hi": 2.6, "disp": 1.5, "fx": [6], "wait": 1.4},
	# R 破罡龙卷枪：0.3 秒蓄势 + 0.4 秒钻 14 米；必定破防
	# （画面号走不可靠的 rpc：机器很忙时偶尔丢一个 —— 蓄势 +9 在后面几步 R 里再看）
	{"name": "r", "do": "skill", "slot": 3, "dist": 8.0, "expect": "hit", "u": 0.66, "stun": 0.4, "disp": 2.0, "fx": [5], "wait": 2.4},
	# 护体挡不住（破防：真人对打里护体被破 = 掉六成 + 长硬直）
	# （按下护体 0.22 秒内挨打 = 瞬身闪开，连破防也躲得掉 —— 机器忙时 b 慢半拍就会落进这个窗口，也算护体没「挡住」）
	{"name": "r_guard", "do": "skill", "slot": 3, "dist": 8.0, "b": "guard", "expect": "any", "guard_brk": true, "wait": 2.4},
	# 前摇 0.3 秒：方向在蓄势开始就定了 —— 闪开 / 侧移出那条线
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 8.0, "b": "blink", "b_at": 0.05, "expect": "miss", "fx": [9], "wait": 2.4},
	{"name": "r_move", "do": "skill", "slot": 3, "dist": 8.0, "b": "move", "b_at": 0.05, "expect": "miss", "wait": 2.4},
	# 吃层数：3 层时 0.96（和 0.66 拉得开：lo 0.8）
	{"name": "r_stack", "do": "skill", "slot": 3, "dist": 8.0, "stacks": 3, "expect": "hit", "u": 0.96, "lo": 0.8, "hi": 1.3, "fx": [4], "wait": 2.4},
	# 标准连段：E（2 层）→ Z（3 层）→ 空中 E（罡碎）→ R
	{"name": "chain", "do": "seq", "seq": [["skill", 0], ["wait", 0.6], ["skill", 1], ["wait", 0.6], ["fn", "a_cd"], ["skill", 0], ["wait", 0.45], ["skill", 3]],
		"dist": 8.0, "expect": "hit", "u": 2.76, "lo": 0.35, "hi": 1.3, "wait": 2.6, "need_break": true},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 9.0, "expect": "hit", "u": 0.75, "lo": 0.4, "hi": 1.5, "wait": 2.6, "fx": [2]},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 7.0, "expect": "hit", "u": 1.0, "lo": 0.4, "hi": 1.4, "wait": 4.0, "fx": [3]},
	{"name": "aw_q", "do": "fn", "fn": "a_q_chase_long", "aw": true, "dist": 5.0, "expect": "hit", "u": 0.72, "lo": 0.4, "hi": 1.5, "wait": 2.0, "form": true},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 7.0, "expect": "hit", "u": 1.8, "lo": 0.45, "hi": 1.8, "stun": 0.6, "wait": 4.0, "fx": [7, 6]},
	# 终结的破法：巨龙卷拔起 1.2 秒看得见（真人不卷），闪出 7.5 米就砸不到
	{"name": "fin_dodge", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 7.0, "b": "blink", "b_at": 0.3, "expect": "miss", "wait": 4.0},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func _kit(ctx: Dictionary) -> Node:
	var k: Variant = ctx.get("kit")
	if k != null and is_instance_valid(k) and (k as Object).has_method("whirl_on"):
		return k as Node
	return null


## 每步开拍前：收掉旋风身、清风刃 / 风柱 / 层数；要摆层数的摆上
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var k := _kit(ctx)
	if k == null:
		return
	if bool(k.call("whirl_on")):
		k.call("_whirl_end", false)
	k.call("_reset_state")
	var n := int(s.get("stacks", 0))
	var pup: Variant = ctx.get("pup")
	if n > 0 and pup != null and is_instance_valid(pup):
		k.call("set_stacks", pup, n)


## 朝 b 的木偶摆镜头、推 / 松前进（旋风身按镜头方向开）
static func _steer(ctx: Dictionary, on: bool) -> void:
	var p: Node3D = ctx["p"]
	var pup: Variant = ctx.get("pup")
	if pup != null and is_instance_valid(pup):
		var d: Vector3 = (pup as Node3D).global_position - p.global_position
		d.y = 0.0
		if d.length() > 0.1:
			ctx["hub"].cam.yaw = atan2(-d.x, -d.z)
	if on:
		Input.action_press("move_forward")
	else:
		Input.action_release("move_forward")


static func _flat_d(ctx: Dictionary) -> float:
	var pup: Variant = ctx.get("pup")
	if pup == null or not is_instance_valid(pup):
		return 0.0
	var d: Vector3 = (pup as Node3D).global_position - (ctx["p"] as Node3D).global_position
	d.y = 0.0
	return d.length()


## 开旋风身追着 b 撞 secs 秒（贴到 1.2 米内就松摇杆）
static func _chase(ctx: Dictionary, secs: float) -> void:
	var t1 := H._now() + secs
	while H._now() < t1:
		_steer(ctx, _flat_d(ctx) > 1.2)
		await ctx["hub"].get_tree().process_frame
	Input.action_release("move_forward")


static func a_q_chase(ctx: Dictionary) -> void:
	(ctx["p"] as Node).get("kit").call("press", 2)
	await _chase(ctx, 1.6)


static func a_q_chase_long(ctx: Dictionary) -> void:
	(ctx["p"] as Node).get("kit").call("press", 2)
	await _chase(ctx, 3.6)


## 朝 b 原来的位置直冲 0.9 秒（不再转向）
static func a_q_charge(ctx: Dictionary) -> void:
	(ctx["p"] as Node).get("kit").call("press", 2)
	_steer(ctx, true)
	await H._wait(ctx["hub"], 0.9)
	Input.action_release("move_forward")


static func a_q_burst(ctx: Dictionary) -> void:
	(ctx["p"] as Node).get("kit").call("press", 2)
	await _chase(ctx, 0.9)
	(ctx["p"] as Node).get("kit").call("press", 2)


## b：对着 a 的木偶连射三柄飞剑（远程；b 的英雄镇岳没有远程招，空战剑诀的 cast_skill 在英雄档下不出剑，这里直接放飞剑）
static func b_shoot(ctx: Dictionary) -> void:
	var p: Variant = ctx.get("p")
	var pup: Variant = ctx.get("pup")
	if p == null or pup == null or not is_instance_valid(pup):
		return
	H._b_face(ctx["hub"], p, pup as Node3D)
	var pl := p as Node3D
	var tg := pup as Node3D
	for i in 3:
		if not is_instance_valid(tg):
			return
		var side := Vector3(0.0, 0.0, 0.6 * float(i - 1))
		SP.launch(pl as Player, SP.K.SWORD, (pl.call("center") as Vector3) + Vector3.UP * 0.8 + side, tg, tg.call("center") as Vector3,
				{"dmg": float((pl.get("realm") as Dictionary)["dmg"]) * 0.3})
		await H._wait(ctx["hub"], 0.12)


## b：松开锁定、往世界里的一侧一直横走（锁着 a 的时候「左移」会绕着 a 转圈，直冲过来的浪 / 旋风正好撞上）
static func b_side(ctx: Dictionary) -> void:
	var p: Variant = ctx.get("p")
	if p == null:
		return
	(p as Object).get("air").set("target", null)
	Input.action_press("move_left")


## 连段里第二下 E 要冷却清零（真人里是 6 秒后才能再放；这里只验「罡碎」那一下接不接得上）
static func a_cd(ctx: Dictionary) -> void:
	var k := _kit(ctx)
	if k == null:
		return
	for i in 4:
		(k.get("cds") as Array)[i] = 0.0


static func a_check(_ctx: Dictionary, s: Dictionary, a_res: Dictionary) -> String:
	var ks: Dictionary = a_res.get("kit_stat", {})
	match str(s.get("name", "")):
		"e_guard":
			if float(ks.get("stack", 0.0)) < 1.0:
				return "挡住了没加破罡层（kit stack=%s）" % str(ks.get("stack", 0))
		"e_brk":
			if float(ks.get("break", 0.0)) < 1.0:
				return "3 层破罡没罡碎（kit break=%s）" % str(ks.get("break", 0))
	if bool(s.get("need_break", false)) and float(ks.get("break", 0.0)) < 1.0:
		return "连段里没出罡碎（kit %s）" % str(ks)
	if s.has("a_lost_min") and float(a_res.get("a_lost", 0.0)) < float(s["a_lost_min"]):
		return "远程没打到旋风身里的 a（a 掉 %.1f）" % float(a_res.get("a_lost", 0.0))
	return ""


static func b_check(_ctx: Dictionary, s: Dictionary, b_res: Dictionary) -> String:
	if bool(s.get("guard_brk", false)):
		var ev: Dictionary = b_res.get("ev", {})
		if float(b_res.get("stun", 0.0)) < 0.5 and int(ev.get("air_vanish", 0)) < 1:
			return "护体挡住了破罡龙卷枪（硬直 %.2f、瞬身 %d）" % [float(b_res.get("stun", 0.0)), int(ev.get("air_vanish", 0))]
	if s.has("max_u") and float(b_res.get("units", 0.0)) > float(s["max_u"]):
		return "掉了 %.2f 单位（上限 %.2f）" % [float(b_res.get("units", 0.0)), float(s["max_u"])]
	return ""
