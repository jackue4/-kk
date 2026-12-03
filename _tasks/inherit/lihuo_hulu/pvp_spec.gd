extends RefCounted
## 离火葫芦（lihuo_hulu）的双开 PvP 实测剧本（2026-12-02，灵阶批 A）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py lihuo_hulu [--only=spray,e,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒）。
## 对照 DESIGN 第十二节：喷火不锁人（chip）/ 顶着火能冲过去 / 火球能躲能挡 / 过热窗口 / 远端（第 17 位 + FX_SPRAY）/ R 能绕 / 觉醒 + 终结 / 乱打不锁死。
## 本剧本自己多判的：a_check 的 "a_stat"（kit 计数至少多少）；b_check 的 "max_u"（最多掉几个设计单位，按 PvP 熟练 1.3 折算）· "max_run"（最长连续动不了几秒）。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# 喷火：a 按住 2.5 秒（摇杆推着往前顶住反冲）对着 b → 掉血、但 b 一直能动（chip 只扣血不打断）、木偶第 17 位 + 收到 FX_SPRAY、放的是 lh13_spray 姿势
	{"name": "spray", "do": "fn", "fn": "a_spray", "dist": 6.0, "expect": "hit", "u": 2.1, "lo": 0.4, "hi": 1.3, "wait": 1.0, "fx": [2], "form": true,
		"pose": "lh13_spray", "max_run": 0.25, "a_stat": {"spray_hits": 8}},
	# 顶着火冲过去：同上，b 在 0.5 秒开始朝 a 走 → 冲到 a 身前（喷火打不断他）
	{"name": "spray_rush", "do": "fn", "fn": "a_spray", "dist": 7.0, "b": "approach", "b_at": 0.5, "expect": "any", "pull": true, "pull_m": 4.0, "wait": 1.0,
		"max_run": 0.25},
	# 点按：一颗火珠（远程正面 0.35）
	{"name": "pellet", "do": "m1", "n": 1, "dist": 8.0, "expect": "hit", "u": 0.35, "lo": 0.55, "hi": 1.3, "fx": [3], "pose": "lh13_pellet"},
	# E 葫芦炮：站着挨 0.8；0.1 秒横闪 = 躲开（方向按键那一下定死、前摇 0.25 + 飞 0.3 秒）；护体正面拨开
	{"name": "e", "do": "skill", "slot": 0, "dist": 9.0, "expect": "hit", "u": 0.8, "lo": 0.55, "hi": 1.3, "fx": [4, 5]},
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 9.0, "b": "blink", "b_at": 0.1, "expect": "miss"},
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 9.0, "b": "guard", "expect": "miss"},
	# 过热窗口：a 火候设到 100 → 1.5 秒里 M1 / E 放不出来（kit 计数 overheat_denied）
	{"name": "overheat", "do": "fn", "fn": "a_overheat", "dist": 8.0, "expect": "miss", "wait": 1.2, "a_stat": {"overheat_denied": 2}},
	# Z 火墙：b 贴地站在墙上（身前 6 米）→ 穿墙 0.35 + 灼烧 4 × 0.05，全程能动；飞过去（离地 3.5 米，墙高 3）= 不碰
	{"name": "z", "do": "skill", "slot": 1, "dist": 6.0, "b_h": 0.6, "expect": "hit", "u": 0.55, "lo": 0.5, "hi": 1.3, "wait": 3.0, "fx": [6], "max_run": 0.25},
	{"name": "z_fly", "do": "skill", "slot": 1, "dist": 6.0, "b_h": 3.6, "expect": "miss", "wait": 2.0},
	# Q 离火遁：冲过 b（碰到 0.3，只扣血）
	{"name": "q", "do": "skill", "slot": 2, "dist": 6.0, "expect": "hit", "u": 0.3, "lo": 0.5, "hi": 1.4, "fx": [7], "max_run": 0.25},
	# R 三昧真火：站着挨 ≤ 1.08（chip，不锁）；前摇结束时开始横移 → 火柱每秒只转 60°，吃得明显少
	{"name": "r", "do": "skill", "slot": 3, "dist": 9.0, "expect": "hit", "u": 1.08, "lo": 0.5, "hi": 1.1, "wait": 2.6, "fx": [8], "max_run": 0.25},
	{"name": "r_move", "do": "skill", "slot": 3, "dist": 9.0, "b": "move", "b_at": 0.5, "expect": "any", "wait": 2.6, "max_u": 0.75},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 10.0, "expect": "hit", "u": 1.5, "lo": 0.4, "hi": 1.3, "wait": 2.6},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 6.0, "b_h": 0.6, "expect": "hit", "u": 1.2, "lo": 0.4, "hi": 1.2, "wait": 4.4, "fx": [13], "max_run": 0.25},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "expect": "hit", "u": 2.55, "lo": 0.45, "hi": 1.4, "wait": 4.0, "fx": [11, 12]},
	# 无限控：9 秒里 M1 连按（火珠）+ 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 6.0, "expect": "lock"},
]


static func _wait(ctx: Dictionary, sec: float) -> void:
	var hub: Node = ctx["hub"]
	var p: Node = ctx["p"]
	var t1 := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < t1:
		var fr: Node = p.get("fruit")
		if bool(fr.get("active")):
			fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 8.0))
		var duel: Variant = ctx.get("duel")
		if duel != null:
			(duel as Object).set("_t", 0.0)
		await hub.get_tree().process_frame


static func a_prep(ctx: Dictionary, _step: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("lh_set_heat"):
		k.call("_spray_stop", "spec")
		k.call("lh_set_heat", 0.0)


## 按住「攻」2.5 秒喷火，摇杆推着往前（顶住反冲、别把自己喷出射程）
static func a_spray(ctx: Dictionary) -> void:
	var p: Node = ctx["p"]
	Input.action_press("attack")
	p.get("air").call("press_attack")
	Input.action_press("move_forward")
	await _wait(ctx, 2.5)
	Input.action_release("attack")
	Input.action_release("move_forward")
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k):
		k.call("m1_release")


## 火候设到 100（过热）→ 喷、E 都按一下（应被拒）→ 0.5 秒后再按一次
static func a_overheat(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	var p: Node = ctx["p"]
	if k == null or not is_instance_valid(k):
		return
	k.call("lh_set_heat", 100.0)
	p.get("air").call("press_attack")
	k.call("m1_release")
	k.call("press", 0)
	await _wait(ctx, 0.5)
	p.get("air").call("press_attack")
	k.call("m1_release")
	k.call("press", 0)


static func a_check(_ctx: Dictionary, step: Dictionary, a_res: Dictionary) -> String:
	var kst: Dictionary = a_res.get("kit_stat", {})
	if step.get("a_stat") is Dictionary:
		for key: Variant in (step["a_stat"] as Dictionary).keys():
			if int(kst.get(str(key), 0)) < int((step["a_stat"] as Dictionary)[key]):
				return "kit 计数 %s = %d（应 ≥ %d）" % [str(key), int(kst.get(str(key), 0)), int((step["a_stat"] as Dictionary)[key])]
	return ""


static func b_check(_ctx: Dictionary, step: Dictionary, b_res: Dictionary) -> String:
	if step.has("max_u"):
		var cap := float(step["max_u"]) * 1.3 * (1.3 if bool(step.get("aw", false)) else 1.0)
		if float(b_res.get("units", 0.0)) > cap + 0.02:
			return "掉了 %.2f 单位（最多 %.2f）" % [float(b_res.get("units", 0.0)), cap]
	if step.has("max_run"):
		if float(b_res.get("run_max", 0.0)) > float(step["max_run"]):
			return "最长连续动不了 %.2f 秒（chip 应 ≈ 0，上限 %.2f）" % [float(b_res.get("run_max", 0.0)), float(step["max_run"])]
	return ""
