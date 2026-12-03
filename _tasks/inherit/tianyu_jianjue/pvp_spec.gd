extends RefCounted
## 天羽剑诀（tianyu_jianjue）的双开 PvP 实测剧本（2026-12-02，灵阶批 A）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py tianyu_jianjue [--only=m1,z,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒，b 那边按 PvP 熟练封顶 1.3、觉醒 ×1.3 折算）。
## 对照 DESIGN 第十二节：M1 换了且远端看得到 / 护体拨开远程 / 钉身要环境（贴地钉、高飞只推）/ Z 横闪躲 / R 走出圈 / 悬停的远端 + 重击打断 / 串联 / 觉醒 + 终结 / 乱打不锁死。
## 本剧本自己多判的：a_check 的 "a_pins"（这一步 a 那边钉了几次）· "a_stat"（kit 计数至少多少）；b_check 的 "max_u"（b 最多掉几个设计单位，已按 PvP 熟练 1.3 折算）。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# M1 翎射：12 米外连按三下（远程三段 1.8），木偶放的是 tj0_m1* 姿势、收到 FX_SHOT
	{"name": "m1", "do": "m1", "n": 3, "gap": 0.27, "dist": 12.0, "expect": "hit", "u": 1.8, "lo": 0.55, "hi": 1.3, "fx": [2], "pose": "tj0_m1"},
	# 护体（正面）单手拨开远程翎：不掉血（走 swat，不报 air_guard，所以按 miss 判）
	{"name": "m1_guard", "do": "m1", "n": 1, "dist": 12.0, "b": "guard", "expect": "miss"},
	# E 剑羽风暴：8 米站着挨（8 根扇面，一人最多 5 根）
	{"name": "e", "do": "skill", "slot": 0, "dist": 8.0, "expect": "hit", "u": 0.8, "lo": 0.45, "hi": 1.15, "fx": [3]},
	# E 远了扇缝大：20 米、一出手就横移 → 最多吃一两根
	{"name": "e_far_move", "do": "skill", "slot": 0, "dist": 20.0, "b": "move", "b_at": 0.0, "expect": "any", "max_u": 0.36},
	# 钉身要环境：贴地（离地 0.6）吃 Z → 钉住（硬直、收到 FX_PIN）
	{"name": "z_pin", "do": "skill", "slot": 1, "dist": 10.0, "b_h": 0.6, "expect": "hit", "u": 0.75, "stun": 0.45, "fx": [4, 5], "a_pins": 1},
	# 高飞（离地 8 米、身后空）吃 Z → 不钉、被推开
	{"name": "z_air", "do": "skill", "slot": 1, "dist": 10.0, "b_h": 8.0, "expect": "hit", "u": 0.75, "disp": 6.0, "a_pins": 0},
	# Z 怎么破：出手后 0.05 秒横闪（瞄准线 + 前摇 0.35 秒：判定在 0.4 秒以后）
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 14.0, "b": "blink", "b_at": 0.05, "expect": "miss"},
	# R 天羽穿云：站着（贴地）吃满 ≤ 1.0；圈心按键那一下就定死、0.95 秒后才落 → 0.3 秒闪出 6 米圈就空
	{"name": "r", "do": "skill", "slot": 3, "dist": 10.0, "b_h": 0.6, "expect": "hit", "u": 1.0, "lo": 0.45, "hi": 1.2, "wait": 2.6, "fx": [8, 9]},
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 10.0, "b_h": 0.6, "b": "blink", "b_at": 0.3, "expect": "miss", "wait": 2.6},
	# Q 凌空：远端木偶出现第 17 位（翼展开扇动）+ 起手风画面
	{"name": "q", "do": "skill", "slot": 2, "dist": 10.0, "expect": "any", "form": true, "fx": [10], "wait": 2.0},
	# 悬停怎么破：冲上去一记蓄力重击（破防）→ 悬停被打断
	{"name": "q_break", "do": "skill", "slot": 2, "dist": 5.0, "b": "smash", "b_at": 0.35, "expect": "any", "wait": 2.4, "a_stat": {"hover_end_break": 1}},
	# 串联：贴地的人 Z 钉 → 0.4 秒 → M1 三段（钉着 +30%）
	{"name": "z_m1", "do": "seq", "seq": [["skill", 1], ["wait", 0.62], ["m1", 3, 0.27]], "dist": 9.0, "b_h": 0.6, "expect": "hit",
		"u": 3.09, "lo": 0.45, "hi": 1.25, "wait": 2.0, "fx": [4, 5, 2]},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 10.0, "expect": "hit", "u": 1.2, "lo": 0.35, "hi": 1.3, "wait": 2.4},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 10.0, "b_h": 0.6, "expect": "hit", "u": 1.3, "lo": 0.55, "hi": 1.4, "fx": [4, 5]},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "expect": "hit", "u": 2.1, "lo": 0.45, "hi": 1.6, "wait": 4.0, "fx": [12, 13]},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 6.0, "expect": "lock"},
]


static func a_prep(ctx: Dictionary, _step: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("tj_set_ammo"):
		k.call("_hover_end", "spec")
		k.call("tj_set_ammo", 12.0)
		for i in 4:      # _hover_end 会把 Q 的冷却从落下起算重设：这里再清一次
			(k.get("cds") as Array)[i] = 0.0
			(k.get("cds_aw") as Array)[i] = 0.0


static func a_check(_ctx: Dictionary, step: Dictionary, a_res: Dictionary) -> String:
	var kst: Dictionary = a_res.get("kit_stat", {})
	if step.has("a_pins"):
		var n := int(kst.get("pins", 0))
		if n != int(step["a_pins"]):
			return "a 那边钉了 %d 次（应 %d）" % [n, int(step["a_pins"])]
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
	return ""
