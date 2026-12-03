extends RefCounted
## 踏云步（tayun_bu）的双开 PvP 实测剧本（2026-12-02，实现会话 B）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py tayun_bu [--only=e,z,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒）。对照的「怎么破」：_tasks/inherit/tayun_bu/DESIGN.md 第三节 / 第十四节。
## b 默认浮在离地 3 米（空战）：落云踏 / 九天踏踩的是他那个高度（PvP 实测后改的，见 DESIGN 第十四节）。

const STEPS := [
	# 外形 / 状态位：踏云中（空战里）第 17 位
	{"name": "look", "do": "none", "expect": "look", "form": true, "wait": 1.2},
	# 3C：连踏三下 —— 远端看得到云（FX_STEP）和踏的姿势
	{"name": "step", "do": "fn", "fn": "a_steps", "dist": 8.0, "expect": "any", "fx": [2], "pose": "tb44_", "wait": 1.6},
	# E 踏云腿：提膝 0.15 秒 → 飞踢，0.4 秒踢到 —— 站着挨；护体挡；闪开
	{"name": "e", "do": "skill", "slot": 0, "dist": 7.0, "expect": "hit", "u": 0.5, "stun": 0.2, "fx": [3]},
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 7.0, "b": "guard", "expect": "block", "u": 0.5},
	# 记数不判：踏云腿追人，0.12 秒反应的闪现在 a 那一端 0.57 秒才看到他挪开（踢在 0.4 秒）—— 闪现躲不开，破法写护体（DESIGN 第十四节）
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 7.0, "b": "blink", "b_at": 0.12, "expect": "any", "fx": [3]},
	# Z 落云踏：缩 0.3 秒 → 猛踩到他那个高度；闪现出 3 米圈 = 踩空
	{"name": "z", "do": "skill", "slot": 1, "dist": 7.0, "a_dy": 4.0, "expect": "hit", "u": 0.6, "stun": 0.3, "fx": [4]},
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 7.0, "a_dy": 4.0, "b": "blink", "b_at": 0.12, "expect": "miss", "fx": [4]},
	# Q 云梯：原地一团云炸开推开 2.5 米内的人
	{"name": "q", "do": "skill", "slot": 2, "dist": 2.0, "expect": "hit", "u": 0.2, "lo": 0.4, "hi": 2.0, "disp": 0.8, "fx": [5]},
	# R 九天踏：跃高 12 米、落点起跳时定死 + 预警圈 —— 站着挨；0.35 秒闪出去 = 砸空
	{"name": "r", "do": "skill", "slot": 3, "dist": 12.0, "expect": "hit", "u": 0.7, "lo": 0.5, "hi": 1.6, "wait": 2.8, "fx": [6, 4]},
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 12.0, "b": "blink", "b_at": 0.35, "expect": "miss", "wait": 2.8, "fx": [6]},
	# 串联：踏两下（2 层云势）→ E 踢中（3 层）→ Z 吃三层 → R
	{"name": "combo", "do": "seq", "seq": [["fn", "a_steps2"], ["skill", 0], ["wait", 0.55], ["skill", 1], ["wait", 1.3], ["skill", 3]],
		"dist": 7.0, "expect": "hit", "u": 2.1, "lo": 0.35, "hi": 1.35, "wait": 3.0},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 6.0, "expect": "hit", "u": 0.8, "lo": 0.4, "hi": 1.5, "wait": 2.4, "fx": [3]},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 7.0, "a_dy": 4.0, "expect": "hit", "u": 1.1, "lo": 0.4, "hi": 1.5, "fx": [4, 9]},
	# 觉醒 Q 云海：脚下 10 米宽、6 秒；里面的人每 0.6 秒被黏一顿（0 伤害）—— 看会不会变成锁死
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 3.0, "b_h": 1.2, "expect": "any", "fx": [7], "wait": 3.2},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "expect": "hit", "u": 1.8, "lo": 0.45, "hi": 1.8, "wait": 4.0, "fx": [8, 4]},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func _sleep(ctx: Dictionary, sec: float) -> void:
	var hub: Node = ctx.get("hub")
	if hub != null and is_instance_valid(hub):
		await hub.get_tree().create_timer(sec).timeout


## 每一步开拍前：踏数回满、云势清零、场上的云收掉
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("tb_refill"):
		k.call("tb_refill")


## 连踏三下（空战里按跳 = 踏云）
static func a_steps(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	for i in 3:
		if k != null and is_instance_valid(k):
			k.call("jump_press")
		await _sleep(ctx, 0.25)


## 踏两下（攒两层云势）
static func a_steps2(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	for i in 2:
		if k != null and is_instance_valid(k):
			k.call("jump_press")
		await _sleep(ctx, 0.22)
