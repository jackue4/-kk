extends RefCounted
## 玄铁奔雷拳（xuantie_benleiquan）的双开 PvP 实测剧本（2026-12-02，灵阶批 C）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py xuantie_benleiquan [--only=e,q,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 的说明；u = 设计单位（未乘熟练 / 觉醒，b 那边按 PvP 熟练封顶 1.3、觉醒 ×1.3 折算）。
## 对照的「怎么破」：DESIGN.md 第四节 / 第十二节。step 里的 "charge" = 出手前 a 的雷劲（a_prep 设；100 = 满雷版）。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# 满雷在对面那一端看得见（第 17 位：雷纹全亮、拳上缠电）
	{"name": "full_look", "do": "none", "charge": 100.0, "expect": "any", "form": true, "wait": 1.0},
	# E 奔雷拳：收拳 0.2 秒 → 突进 6 米；护体挡；拉开到 11 米够不着
	{"name": "e", "do": "skill", "slot": 0, "dist": 7.0, "expect": "hit", "u": 0.8, "stun": 0.3, "fx": [2, 14]},
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 7.0, "b": "guard", "expect": "block", "u": 0.8},
	{"name": "e_far", "do": "skill", "slot": 0, "dist": 11.5, "expect": "miss", "fx": [2]},
	# 满雷：雷崩拳 —— 拳 0.8 + 雷柱 0.25；拉开 13 米也吃得到雷柱
	{"name": "e_full", "do": "skill", "slot": 0, "dist": 7.0, "charge": 100.0, "expect": "hit", "u": 1.05, "fx": [2, 3], "form": true},
	{"name": "e_full_far", "do": "skill", "slot": 0, "dist": 13.0, "charge": 100.0, "expect": "hit", "u": 0.25, "lo": 0.5, "hi": 1.8, "fx": [3]},
	# Z 雷鸣踏：只打贴地的（飞高 2 米以上就躲开）
	{"name": "z_ground", "do": "skill", "slot": 1, "dist": 3.5, "b_h": 0.6, "expect": "hit", "u": 0.6, "stun": 0.3, "fx": [4, 16]},
	{"name": "z_high", "do": "skill", "slot": 1, "dist": 3.5, "b_h": 4.5, "expect": "miss", "fx": [16]},
	{"name": "z_full", "do": "skill", "slot": 1, "dist": 3.5, "b_h": 0.6, "charge": 100.0, "expect": "hit", "u": 0.9, "lo": 0.5, "wait": 2.8, "fx": [4, 17]},
	# Q 奔雷冲锋：站着挨 = 撞 0.35 + 顶着走 + 重砸 0.35；蓄力时横闪躲开（方向起蓄就定了）；护体挡下不被顶走
	{"name": "q", "do": "skill", "slot": 2, "hold": 0.6, "dist": 9.0, "expect": "hit", "u": 0.7, "disp": 4.0, "fx": [5, 6, 7, 8], "wait": 3.0},
	{"name": "q_blink", "do": "skill", "slot": 2, "hold": 0.6, "dist": 9.0, "b": "blink", "b_at": 0.12, "expect": "miss", "wait": 3.0},
	{"name": "q_strafe", "do": "skill", "slot": 2, "hold": 0.6, "dist": 12.0, "b": "move", "b_at": 0.1, "expect": "any", "wait": 3.0},
	{"name": "q_guard", "do": "skill", "slot": 2, "hold": 0.6, "dist": 9.0, "b": "guard", "expect": "block", "u": 0.35, "wait": 3.0},
	# R 天雷贯顶：落点在起跳那一刻锁死（预警圈），0.2 秒闪出圈就空
	{"name": "r", "do": "skill", "slot": 3, "dist": 9.0, "b_h": 0.6, "expect": "hit", "u": 0.9, "stun": 0.4, "fx": [9, 19], "wait": 2.4},
	{"name": "r_dodge", "do": "skill", "slot": 3, "dist": 9.0, "b_h": 0.6, "b": "blink", "b_at": 0.2, "expect": "miss", "wait": 2.4},
	{"name": "r_full", "do": "skill", "slot": 3, "dist": 9.0, "b_h": 0.6, "charge": 100.0, "expect": "hit", "u": 1.2, "fx": [9, 10, 19], "wait": 2.4},
	# 串联：Q 冲锋 → E → R（DESIGN 第四节）
	{"name": "q_e_r", "do": "seq", "seq": [["skill", 2, 0.5], ["wait", 1.4], ["skill", 0], ["wait", 0.6], ["skill", 3]], "dist": 9.0,
		"expect": "hit", "u": 2.4, "lo": 0.3, "hi": 1.3, "wait": 2.6},
	# 觉醒
	{"name": "aw_e", "do": "seq", "aw": true, "seq": [["skill", 0], ["wait", 0.45], ["skill", 0], ["wait", 0.45], ["skill", 0]], "dist": 6.0,
		"expect": "hit", "u": 1.6, "lo": 0.35, "hi": 1.4, "wait": 2.0},
	# 4.7 米：在头两环的重叠带里（5 米环 [1.4, 5]、8 米环 [4.4, 8]）—— 头一环往外打 1 米，第二环还套得住（4 米时第二环打在木偶的旧位置上、空）
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 4.7, "b_h": 0.6, "expect": "hit", "u": 1.0, "lo": 0.4, "hi": 1.4, "fx": [20]},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "hold": 0.5, "dist": 9.0, "expect": "hit", "u": 1.0, "lo": 0.4, "hi": 1.4, "wait": 3.5},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "b_h": 0.6, "expect": "hit", "u": 2.1, "lo": 0.45, "hi": 1.8, "wait": 4.0, "fx": [12, 13, 21]},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## 每一步开拍前：雷劲设成这一步要的（缺省 0）、上一步的冲锋 / 雷域收掉
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k) or not k.has_method("set_charge"):
		return
	k.call("_clear_all")
	k.call("set_charge", float(s.get("charge", 0.0)))


## a 这边：要满雷的那几步，满雷版真的用掉了
static func a_check(_ctx: Dictionary, s: Dictionary, r: Dictionary) -> String:
	if float(s.get("charge", 0.0)) >= 100.0 and str(s.get("do", "")) == "skill":
		var ks: Dictionary = r.get("kit_stat", {})
		if float(ks.get("full_used", 0.0)) < 1.0:
			return "满雷版没放出来（kit 计数 %s）" % str(ks)
	return ""


## b 这边：顶人不锁死（被顶 + 重砸最长连续动不了 ≤ 2.2 秒）；护体挡下冲锋不被顶走
static func b_check(_ctx: Dictionary, s: Dictionary, r: Dictionary) -> String:
	match str(s.get("name", "")):
		"q":
			if float(r["run_max"]) > 2.2:
				return "被顶 + 重砸连续动不了 %.2f 秒（应 ≤ 2.2）" % float(r["run_max"])
		"q_guard":
			if float(r["disp"]) >= 4.0:
				return "护体挡下了还被顶走 %.1f 米（应 < 4）" % float(r["disp"])
	return ""
