extends RefCounted
## 引魂铃（yinhun_ling）的双开 PvP 实测剧本（2026-12-02，灵阶规划会话写，用来验 _tasks/inherit/pvp/inh_pvp.gd）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py yinhun_ling [--only=e,z,...] [--shots]
## 字段见 inh_pvp.gd 的说明；u = 设计单位（未乘熟练 / 觉醒，b 那边按 PvP 熟练封顶 1.3、觉醒 ×1.3 折算）。
## 对照的「怎么破」：_tasks/inherit/yinhun_ling/DESIGN.md 第四节。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 震魂铃：锥形声浪，0.24 秒前摇 + 30 米/秒推过去；护体挡、侧闪出锥就空
	{"name": "e", "do": "skill", "slot": 0, "dist": 9.0, "expect": "hit", "u": 0.7, "stun": 0.15, "fx": [2, 10]},
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 9.0, "b": "guard", "expect": "block", "u": 0.7},
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 9.0, "b": "blink", "b_at": 0.03, "expect": "miss"},
	# 记数不判：看到出手 0.13 秒才闪（真人反应）—— 对面那一端的木偶落后 0.1~0.2 秒，这一档躲不躲得开看运气（2026-12-02 实测两回一躲一中）
	{"name": "e_blink_late", "do": "skill", "slot": 0, "dist": 9.0, "b": "blink", "b_at": 0.13, "expect": "any", "pre_wait": 6.5},
	# Z 引魂索：直线勾人拽回身前；侧闪 = 打空，a 那边收索 0.5 秒（attack_locked）
	# 12-02 晚改过：按下那一刻锁方向（预告线 + 收拢的环，fx 15），0.24 秒甩出、50 米每秒（至少飞 0.18 秒）→ 13 米出手到判定约 0.48 秒；b 0.15 秒拍一张看预告
	{"name": "z", "do": "skill", "slot": 1, "dist": 13.0, "expect": "hit", "u": 0.8, "pull": true, "pull_m": 4.0, "fx": [3, 4, 15], "shot_at": 0.15},
	# 闪现躲（断言）：方向在按下时就锁死、甩出那一下不再重新瞄木偶，判定在 ≥ 0.42 秒 —— 对面的木偶落后 0.1~0.2 秒也来得及挪出线
	# （12-02 下午老版本：甩出那一下按木偶当前位置重新瞄、再飞 0.16 秒，实测两回一躲一中，这一步当时只记数）
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 13.0, "b": "blink", "b_at": 0.02, "expect": "miss"},
	# 记数不判：真人反应那一档（看到出手 0.13 秒才闪）—— 设计上也该躲得开，先看两回的数
	{"name": "z_blink_late", "do": "skill", "slot": 1, "dist": 13.0, "b": "blink", "b_at": 0.13, "expect": "any"},
	# Q 镇魂钟：预警 0.45 秒里闪出去全空；落地后两响之间走出钟只吃落地那一下
	{"name": "q", "do": "skill", "slot": 2, "dist": 8.0, "expect": "hit", "u": 0.9, "wait": 3.0, "fx": [5, 6, 7]},
	{"name": "q_dodge", "do": "skill", "slot": 2, "dist": 8.0, "b": "blink", "b_at": 0.15, "expect": "miss", "wait": 3.0},
	{"name": "q_out", "do": "skill", "slot": 2, "dist": 8.0, "b": "blink", "b_at": 1.15, "expect": "hit", "u": 0.6, "lo": 0.5, "hi": 1.25, "wait": 3.0},
	# R 摄魂：没印时（身边 5 米外）基本没用
	{"name": "r_nomark", "do": "skill", "slot": 3, "dist": 9.0, "pre_wait": 6.5, "expect": "miss"},
	# 串联：钟罩满两响 → 三枚印 → R 收魂（定身 + 拽）
	{"name": "q_r", "do": "seq", "seq": [["skill", 2], ["wait", 2.4], ["skill", 3]], "dist": 8.0, "expect": "hit", "u": 2.0, "lo": 0.45, "hi": 1.35,
		"wait": 2.4, "fx": [5, 7, 9]},
	# 实战顺序 E → Z → Q → R（看真人对打规则下连段断在哪、R 还吃不吃得满）
	{"name": "combo", "do": "seq", "seq": [["skill", 0], ["wait", 0.55], ["skill", 1], ["wait", 0.7], ["skill", 2], ["wait", 2.3], ["skill", 3]],
		"dist": 9.0, "expect": "hit", "u": 3.5, "lo": 0.35, "hi": 1.3, "wait": 2.4},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 9.0, "expect": "hit", "u": 1.2, "lo": 0.3, "hi": 1.4},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 12.0, "expect": "hit", "u": 0.8, "pull": true, "pull_m": 3.0},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 8.0, "expect": "hit", "u": 1.6, "lo": 0.45, "hi": 1.35, "wait": 3.6},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "expect": "hit", "u": 2.1, "lo": 0.45, "hi": 1.8, "wait": 4.0, "fx": [12, 13]},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]
