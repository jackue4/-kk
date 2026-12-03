extends RefCounted
## 赤棘血池（chiji_xuechi）的双开 PvP 实测剧本（2026-12-02，灵阶批 D）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py chiji_xuechi [--only=e,z,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd；u = 设计单位（未乘熟练 / 觉醒）。本剧本加的键：
##   a_hp     a 这一步开拍前的气血（a_prep 设；缺省 100）。注意工具每帧把 a 低于 40 的血补回 100 —— 狂化那步用 45 血 + 觉醒（m = 0.55 + 0.2）
##   bled     a 这一步花了 ≥ bled 点血（kit.bled 的差；a_check）· leech a 这一步吸回 ≥ leech 点（kit.healed 的差）
##   thorn    b 这一步被反刺打到（b 掉了血、而且没有因此硬直）
## 对照的「怎么破」：_tasks/inherit/chiji_xuechi/DESIGN.md 第四节（看红裂缝横移 / 飞高、血鞭侧移 / 护体、离开血池、墙缝走出去、远程风筝）。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 棘刺突：红裂缝 0.25 秒 → 刺从近到远 0.3 秒；站着吃 0.85；a 花 4 点血
	{"name": "e", "shot_at": 0.55, "do": "skill", "slot": 0, "dist": 8.0, "expect": "hit", "u": 0.85, "stun": 0.2, "fx": [15, 2], "bled": 3.5},
	# 飞高 8 米：刺够不着；出手 0.05 秒横闪：刺冒到时人不在线上
	{"name": "e_high", "do": "skill", "slot": 0, "dist": 8.0, "b_h": 8.0, "expect": "miss"},
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 8.0, "b": "blink", "b_at": 0.05, "expect": "miss"},
	# Z 血鞭：0.7 + 拽 4 米；护体挡下 = 不被拽；出手 0.05 秒横闪 = 打空
	{"name": "z", "shot_at": 0.55, "do": "skill", "slot": 1, "dist": 9.0, "expect": "hit", "u": 0.7, "pull": true, "pull_m": 2.5, "fx": [3, 4]},
	{"name": "z_guard", "do": "skill", "slot": 1, "dist": 9.0, "b": "guard", "expect": "block", "u": 0.7},
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 9.0, "b": "blink", "b_at": 0.05, "expect": "miss", "a_whiff": true},
	# Q 血池：b 站在池里 6 秒 —— 池刺每秒一根（≤5 × 0.12）；b 那边建了池（+5）
	{"name": "q", "shot_at": 1.20, "do": "skill", "slot": 2, "dist": 3.0, "expect": "hit", "u": 0.6, "lo": 0.4, "hi": 1.4, "wait": 6.2, "fx": [5, 6]},
	# 离开血池：池子出来就横移出去（3 米 → 5 米外要走 0.4 秒）—— 最多挨第一根池刺，≤ 站着吃满的 3 成、不硬直连段
	{"name": "q_out", "do": "skill", "slot": 2, "dist": 3.0, "b": "move", "b_at": 0.35, "expect": "any", "wait": 3.0, "less": 0.3, "less_u": 0.6},
	# 串联：血池 → 血鞭拽进池 → 池里 M1 三下吸血（a 回血）。b 吃：血鞭 0.7 + 三下 M1 + 池刺 ≈ 1.9 单位
	{"name": "q_z_m1", "shot_at": 1.60, "do": "seq", "seq": [["skill", 2], ["wait", 0.55], ["skill", 1], ["wait", 0.7], ["m1", 3, 0.3]], "dist": 8.0, "a_hp": 60.0,
		"expect": "hit", "u": 1.9, "lo": 0.5, "hi": 1.6, "wait": 1.8, "fx": [5, 3, 9], "leech": 0.5},
	# 反刺：b 近身连打 a 1.5 秒 → b 自己掉血（真人 10%：a 挨 8 点、b 掉 0.8 点 ≈ 0.02 单位，量小但不能是 0），不硬直（a 不出手）
	{"name": "thorns", "shot_at": 0.60, "do": "none", "dist": 2.5, "b": "attack", "b_at": 0.1, "b_secs": 1.5, "expect": "any", "wait": 2.2, "fx": [10], "thorn": true},
	# R 血祭：0.6 秒合拢 1.1；0.2 秒闪出墙缝 = 空
	{"name": "r", "shot_at": 0.60, "do": "skill", "slot": 3, "dist": 8.0, "expect": "hit", "u": 1.1, "fx": [7, 8], "a_hp": 60.0, "leech": 1.0},
	{"name": "r_out", "do": "skill", "slot": 3, "dist": 8.0, "b": "blink", "b_at": 0.25, "expect": "miss"},
	# 狂化：45 血 + 觉醒 → m = 0.75 → 远端木偶第 17 位
	{"name": "frenzy", "shot_at": 1.00, "do": "none", "aw": true, "a_hp": 45.0, "dist": 8.0, "expect": "any", "form": true, "wait": 1.2},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 8.0, "expect": "hit", "u": 0.5, "lo": 0.5, "hi": 2.3},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 9.0, "expect": "hit", "u": 0.7, "lo": 0.5, "hi": 2.3, "pull": true, "pull_m": 2.0},
	{"name": "aw_q", "shot_at": 1.30, "do": "skill", "slot": 2, "aw": true, "dist": 3.0, "expect": "hit", "u": 1.2, "lo": 0.35, "hi": 1.3, "wait": 7.2},
	{"name": "fin", "shot_at": 2.20, "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 8.0, "a_hp": 60.0, "expect": "hit", "u": 2.1, "lo": 0.5, "hi": 1.6, "wait": 4.0, "fx": [13, 14], "leech": 1.0},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## a 每步开拍前：池收掉、气血按这一步要的摆好，记下花血 / 吸血的起点
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	var p: Node = ctx.get("p")
	if k == null or not is_instance_valid(k) or p == null:
		return
	for pd: Dictionary in k.get("_pools"):
		var n: Node = (pd["wr"] as WeakRef).get_ref() as Node
		if n != null:
			n.call("end_now")
	(k.get("_pools") as Array).clear()
	k.set("_miss_t", 0.0)
	p.get("melee").set("hp", float(s.get("a_hp", 100.0)))
	ctx["_bled0"] = float(k.get("bled"))
	ctx["_heal0"] = float(k.get("healed"))


static func a_check(ctx: Dictionary, s: Dictionary, _a_res: Dictionary) -> String:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k):
		return ""
	var bl := float(k.get("bled")) - float(ctx.get("_bled0", 0.0))
	var hl := float(k.get("healed")) - float(ctx.get("_heal0", 0.0))
	print("[inhpvp] a    %s：花血 %.1f 点 · 吸回 %.1f 点 · a 气血 %.0f" % [str(s.get("name", "")), bl, hl, float((ctx["p"] as Node).get("melee").get("hp"))])
	if s.has("bled") and bl < float(s["bled"]):
		return "花血 %.1f < %.1f" % [bl, float(s["bled"])]
	if s.has("leech") and hl < float(s["leech"]):
		return "吸血 %.1f < %.1f" % [hl, float(s["leech"])]
	return ""


static func b_check(_bctx: Dictionary, s: Dictionary, b_res: Dictionary) -> String:
	if bool(s.get("thorn", false)):
		if float(b_res.get("units", 0.0)) < 0.005:
			return "b 近身打了却没被反刺（掉 %.2f）" % float(b_res.get("units", 0.0))
		if float(b_res.get("stun", 0.0)) > 0.05:
			return "反刺打出了硬直 %.2f 秒" % float(b_res.get("stun", 0.0))
	if s.has("less"):
		var cap := float(s["less"]) * float(s.get("less_u", 1.0)) * 1.3      # × PvP 熟练封顶 1.3
		if float(b_res.get("units", 0.0)) > cap:
			return "走出去了还吃 %.2f 单位（应 ≤ %.2f）" % [float(b_res.get("units", 0.0)), cap]
	return ""
