extends RefCounted
## 白枭驭风（baixiao_yufeng）的双开 PvP 实测剧本（2026-12-02，灵阶批 C）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py baixiao_yufeng [--only=z,r,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 的说明；u = 设计单位（未乘熟练 / 觉醒）。a_dy = a 比 b 高多少（= 势：高 3 米以内 0、高 15 米满）。
## 对照的「怎么破」：DESIGN.md 第四节 / 第十二节。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# 势真的管用：同高平扑 0.5；高 15 米 0.85、砸地（硬直更长）
	{"name": "z_flat", "do": "skill", "slot": 1, "dist": 10.0, "expect": "hit", "u": 0.5, "stun": 0.3, "fx": [3, 4, 5]},
	{"name": "z_high", "do": "skill", "slot": 1, "hold": 0.1, "dist": 10.0, "a_dy": 15.0, "expect": "hit", "u": 0.85, "stun": 0.5, "fx": [3, 4, 5], "form": true},
	# 锁猎（按住 0.8 秒）：对面那一端看得见第 17 位（张翼）；高 12 米 势 0.75
	{"name": "z_hunt", "do": "skill", "slot": 1, "hold": 0.8, "dist": 10.0, "a_dy": 12.0, "expect": "hit", "u": 0.76, "form": true, "wait": 2.6},
	# 枭影能躲：起扑落点定死、只修正 2 米 —— 0.1 秒横闪就空
	{"name": "z_blink", "do": "skill", "slot": 1, "hold": 0.1, "dist": 10.0, "a_dy": 15.0, "b": "blink", "b_at": 0.1, "expect": "miss", "fx": [4]},
	# 护体挡扑（同高、正面）
	{"name": "z_guard", "do": "skill", "slot": 1, "dist": 10.0, "b": "guard", "expect": "block", "u": 0.5},
	# E 风翼：锥形风刃、往外推；拉开 10 米就够不着。
	# 推多远：击退 9 打真人是轻硬直（_push 每秒衰减 30、0.3 秒推完）≈ 9² / 60 = 1.35 米，单跑实测 1.4 米 —— 判 ≥ 1.0（原来写的 2.0 是按木桩估的，真人推不到）
	{"name": "e", "do": "skill", "slot": 0, "dist": 7.0, "expect": "hit", "u": 0.55, "disp": 1.0, "fx": [2]},
	{"name": "e_far", "do": "skill", "slot": 0, "dist": 13.0, "expect": "miss", "fx": [2]},
	# 风柱托人：b 站在 a 身边 3 米（柱半径 4）→ 被托上天；成形 0.35 秒里闪出去就没事
	{"name": "q_lift", "do": "skill", "slot": 2, "dist": 3.0, "b_h": 0.6, "expect": "hit", "u": 0.15, "lo": 0.5, "hi": 2.0, "disp": 3.0, "fx": [6, 7], "wait": 2.4},
	{"name": "q_dodge", "do": "skill", "slot": 2, "dist": 3.0, "b_h": 0.6, "b": "blink", "b_at": 0.05, "expect": "miss", "fx": [6], "wait": 2.4},
	# R 枭神扑：头顶枭眼印（b 自己看得见 = 收到 +8）、满势 1.1；印亮后横闪就空
	{"name": "r", "do": "skill", "slot": 3, "dist": 10.0, "a_dy": 15.0, "expect": "hit", "u": 1.1, "stun": 0.5, "fx": [4, 5, 8], "wait": 2.4},
	{"name": "r_dodge", "do": "skill", "slot": 3, "dist": 10.0, "a_dy": 15.0, "b": "blink", "b_at": 0.3, "expect": "miss", "fx": [8], "wait": 2.4},
	# 串联：自己脚下立风柱螺旋升高 → R 满势
	{"name": "q_r", "do": "seq", "seq": [["skill", 2], ["wait", 1.4], ["skill", 3]], "dist": 7.0, "expect": "hit", "u": 1.05, "lo": 0.75, "hi": 1.35, "wait": 2.6},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 6.0, "expect": "hit", "u": 1.35, "lo": 0.3, "hi": 1.4, "wait": 2.4},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 8.0, "a_dy": 6.0, "expect": "hit", "u": 1.19, "lo": 0.4, "hi": 1.4, "wait": 2.4},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 3.0, "b_h": 0.6, "expect": "hit", "u": 0.9, "lo": 0.25, "hi": 1.4, "wait": 3.6},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "expect": "hit", "u": 2.1, "lo": 0.45, "hi": 1.8, "wait": 4.0, "fx": [10, 11]},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## 每一步开拍前：上一步的风柱 / 俯冲 / 群枭收掉
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("_clear_all"):
		k.call("_clear_all")
