extends RefCounted
## 朱砂霹雳弹（zhusha_pilidan）的双开 PvP 实测剧本（2026-12-02，灵阶规划会话写，用来验 _tasks/inherit/pvp/inh_pvp.gd）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py zhusha_pilidan [--only=e,e_shake,...] [--shots]
## 对照的「怎么破」：_tasks/inherit/zhusha_pilidan/DESIGN.md 第三节（甩弹：闪现把身上的朱砂弹甩掉；Z 护体挡；R 红圈走出去）。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 朱砂弹：粘上 → 1.6 秒引信 → 炸
	{"name": "e", "do": "skill", "slot": 0, "dist": 12.0, "expect": "hit", "u": 0.35, "lo": 0.5, "hi": 1.7, "wait": 2.8, "fx": [2, 3, 4]},
	# 甩弹：粘上之后（约 0.9 秒）闪现 —— 弹被甩在原地照炸，炸不到人
	{"name": "e_shake", "do": "skill", "slot": 0, "dist": 12.0, "b": "blink", "b_at": 0.9, "expect": "miss", "wait": 2.8, "fx": [4]},
	# Z 霹雳掌：冲过去一掌，上挑；护体挡得住
	{"name": "z", "do": "skill", "slot": 1, "dist": 8.0, "expect": "hit", "u": 0.75, "stun": 0.3, "fx": [3]},
	{"name": "z_guard", "do": "skill", "slot": 1, "dist": 8.0, "b": "guard", "expect": "block", "u": 0.75},
	# Q 地雷阵：身周一圈雷，冲进来的人吃雷
	{"name": "q_walkin", "do": "skill", "slot": 2, "dist": 7.0, "b": "approach", "b_at": 0.8, "expect": "hit", "u": 0.3, "lo": 0.5, "hi": 3.2, "wait": 2.6, "fx": [5]},
	# R 霹雳冲天：落点红圈 0.6 秒，闪出去就空
	{"name": "r", "do": "skill", "slot": 3, "dist": 12.0, "expect": "hit", "u": 0.85, "lo": 0.5, "hi": 1.6, "wait": 2.6, "fx": [6, 3]},
	{"name": "r_dodge", "do": "skill", "slot": 3, "dist": 12.0, "b": "blink", "b_at": 0.25, "expect": "miss", "wait": 2.6},
	# 串联：三颗粘满 → 一掌全点爆（设计上限 0.75 + 3 × 0.5 = 2.25）
	{"name": "combo", "do": "seq", "seq": [["skill", 0], ["wait", 0.36], ["skill", 0], ["wait", 0.36], ["skill", 0], ["wait", 0.55], ["skill", 1]],
		"dist": 9.0, "expect": "hit", "u": 2.25, "lo": 0.35, "hi": 1.3, "wait": 2.6},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 12.0, "expect": "hit", "u": 1.2, "lo": 0.3, "hi": 1.4, "wait": 2.6},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 9.0, "expect": "hit", "u": 1.1, "lo": 0.4, "hi": 1.4, "wait": 2.6},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 6.0, "expect": "hit", "u": 1.8, "lo": 0.45, "hi": 1.8, "wait": 3.6},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## 每一步开拍前：腰间三颗回满、场上的弹 / 雷收掉（不然上一步没炸的弹混进下一步）
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("zp_refill"):
		k.call("zp_refill")
