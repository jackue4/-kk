extends RefCounted
## 镇岳山印（zhenyue_shanyin）的双开 PvP 实测剧本（2026-12-02，灵阶批 B）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py zhenyue_shanyin [--only=m1,peak_wall,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒，b 那边按 PvP 熟练封顶 1.3、觉醒 ×1.3 折算）。
## 对照 DESIGN 第十二节：M1 换了 / 山峰在对面那一端是实心的（b 往 a 走被山挡住）/ 立山能躲（裂圈出来后横闪）/ 地裂离地躲 / 推倒砸人 /
## 重身（b 打 a、a 被推得很近）/ 站桩第 17 位 / 觉醒 + 终结 / 乱打不锁死。
## 被打飞的那一步之后 b 有起身保护（挨不着）：紧跟在打飞之后的几步加了 pre_wait 2 秒左右，等保护过去。
## 每一步收尾 / 开拍前两边都把上一步的山收掉、擂台台面复原（b 在 b_check 里、a 在 a_prep 里）：b 摆位在 a_prep 之前，
## 不在 b 这边先收，b 会被摆进上一步留下的山体里（aw_z 全剧本不稳的根因，见 _b_peaks_clear）。
## 本剧本自己多判的：a_check 的 "a_stat"（kit 计数至少多了多少）· "a_push_max"（a 这一步离开起点最多多远：重身被推不远）；
##   b_check 的 "b_gap_min"（b 离 a 最近不小于多少：被山挡住）。剧本函数：a_peak_between（a、b 之间 4 米处拱一座山）· a_peak_under（b 脚下拱一座，b 浮在山顶上）。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# M1 山印三盖：3 米连按三下 → 3.1，木偶放 zs41_m1* 姿势、收到 FX_STAMP
	{"name": "m1", "do": "m1", "n": 3, "gap": 0.42, "dist": 3.0, "b_h": 0.6, "expect": "hit", "u": 3.1, "lo": 0.5, "hi": 1.35, "fx": [2], "pose": "zs41_m1", "wait": 2.4},
	# 山峰在对面那一端是实心的：a、b 之间拱一座山，b 往 a 走 → 撞上山（记数：被挡住 / 顺着圆山体滑过去都算 —— 「绕过去」本来就是破法）
	{"name": "peak_wall", "do": "fn", "fn": "a_peak_between", "dist": 10.0, "b_h": 0.6, "b": "approach", "b_at": 0.9, "expect": "any", "wait": 2.8,
		"fx": [4]},
	# E 立山：站着挨 0.6 + 顶飞
	{"name": "e", "do": "skill", "slot": 0, "dist": 9.0, "b_h": 0.6, "expect": "hit", "u": 0.6, "disp": 1.0, "fx": [3, 4], "wait": 2.0},
	# 立山能躲：裂圈出来（0.3 前摇）后 0.2 秒横闪出 3 米
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 9.0, "b_h": 0.6, "b": "blink", "b_at": 0.45, "expect": "miss", "wait": 2.0, "pre_wait": 2.2},
	# Z 山崩：贴地挨 0.6
	{"name": "z", "do": "skill", "slot": 1, "dist": 9.0, "b_h": 0.6, "expect": "hit", "u": 0.6, "fx": [6], "wait": 1.6, "pre_wait": 2.2},
	# 地裂只走地面：b 高 4 米 → 不中
	{"name": "z_high", "do": "skill", "slot": 1, "dist": 9.0, "b_h": 4.0, "expect": "miss", "wait": 1.6},
	# 推倒砸人：E 立在 b 身前（a、b 之间）→ 0.8 秒 → Z 推倒（地裂 0.6 + 山倒 0.3 = 0.9）
	{"name": "topple", "do": "seq", "pre_wait": 1.5, "seq": [["fn", "a_peak_between"], ["wait", 0.9], ["skill", 1]], "dist": 9.0, "b_h": 0.6, "expect": "hit", "u": 0.9,
		"lo": 0.5, "hi": 1.4, "fx": [4, 6, 7], "wait": 2.2, "a_stat": {"topples": 1}},
	# 重身：b 连打 a → a 被推得很近（击退 ×0.3）
	{"name": "heavy", "do": "fn", "fn": "a_mark", "dist": 3.0, "b_h": 0.6, "b": "attack", "b_at": 0.2, "b_secs": 1.4, "expect": "any", "wait": 2.0,
		"a_stat": {"heavy_took": 1}, "a_push_max": 4.0},
	# Q 不动如山：远端第 17 位；山脚 4 米的人吃山震（a、b 之间先拱一座）
	{"name": "q", "do": "seq", "seq": [["fn", "a_peak_between"], ["wait", 0.8], ["skill", 2]], "dist": 7.0, "b_h": 0.6, "expect": "any", "form": true,
		"fx": [8, 9], "wait": 2.4, "a_stat": {"q_cast": 1}},
	# R 镇岳：站着挨 1.0（方影 0.6 秒）
	{"name": "r", "do": "skill", "slot": 3, "dist": 9.0, "b_h": 0.6, "expect": "hit", "u": 1.0, "lo": 0.5, "hi": 1.4, "fx": [10, 11, 4], "wait": 2.4},
	# 看见方影走出去：方影 0.2 秒出现（落点这时锁定）、0.8 秒砸下 → 出手后 0.35 秒横闪 → 空
	# （原来 0.25 秒：离锁定只差 0.05 秒，两个进程的时钟差 + 联机延迟偶尔让 a 这边锁定时木偶已经开始挪，巨印跟着落到闪出去的地方 —— 12-03 全剧本复跑里出过一回）
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 9.0, "b_h": 0.6, "b": "blink", "b_at": 0.35, "expect": "miss", "wait": 2.4, "pre_wait": 0.5},
	# 串联：E 立山 → Z 推倒
	{"name": "chain", "do": "seq", "seq": [["skill", 0], ["wait", 1.0], ["skill", 1]], "dist": 9.0, "b_h": 0.6, "expect": "hit", "u": 1.5, "lo": 0.35,
		"hi": 1.4, "wait": 2.4},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 10.0, "b_h": 0.6, "expect": "hit", "u": 0.5, "lo": 0.5, "hi": 2.2, "fx": [4], "wait": 2.2},
	{"name": "aw_z", "do": "seq", "aw": true, "pre_wait": 3.5, "seq": [["fn", "a_peak_between"], ["wait", 0.9], ["skill", 1]], "dist": 9.0, "b_h": 0.6, "expect": "hit",
		"u": 0.9, "lo": 0.6, "hi": 1.4, "wait": 2.2},
	# 站在山顶上的人：b 浮在 5 米山的顶上（离地 5.6 米，地裂够不着）→ 山河崩推倒脚下这座 → 跟着摔下来挨山倒 0.3
	{"name": "aw_z_top", "do": "seq", "aw": true, "pre_wait": 1.5, "seq": [["fn", "a_peak_under"], ["wait", 0.9], ["skill", 1]], "dist": 9.0, "b_h": 5.6,
		"expect": "hit", "u": 0.3, "lo": 0.6, "hi": 1.4, "fx": [4, 7], "wait": 2.2, "a_stat": {"topple_top": 1}},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 10.0, "b_h": 0.6, "expect": "hit", "u": 2.1, "lo": 0.45, "hi": 1.5, "wait": 3.6,
		"fx": [14, 15]},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "b_h": 0.6, "expect": "lock"},
]


## a、b 之间（离 a 4 米）拱一座山
static func a_peak_between(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	var p: Player = ctx["p"]
	var pup: Node3D = ctx["pup"]
	if k == null or not is_instance_valid(k) or not is_instance_valid(pup):
		return
	var c := p.center()
	var t: Vector3 = (load("res://scripts/spell_projectile.gd") as GDScript).call("aim_of", pup)
	var dir := Vector3(t.x - c.x, 0.0, t.z - c.z)
	dir = dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
	var g := c + dir * 4.0
	k.call("_peak_new", Vector3(g.x, float(k.call("floor_y", g)), g.z), 5.0, 6.0, bool(p.air.awake_t > 0.0))


## b 木偶脚下拱一座山（b 浮在山顶上：aw_z_top）
static func a_peak_under(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	var pup: Node3D = ctx["pup"]
	if k == null or not is_instance_valid(k) or not is_instance_valid(pup):
		return
	var g := pup.global_position
	k.call("_peak_new", Vector3(g.x, float(k.call("floor_y", g)), g.z), 5.0, 6.0, true)


## 擂台台面复原（2026-12-03 查 aw_z 不稳查出来的）：前面几步（镇岳巨印、山倒砸地、三盖）把 b 落脚那几格台面砸成 1 米的坑，
## 擂台 30 秒后才自己复原。b 被摆回去时落在坑底、碰地就出了空战，剧本每帧补的 enter_air_combat 带一下起飞（v.y 15），
## b 就浮到离地 3.6 米 —— 地裂只走地面（离地 3.4 米以上不中），于是只吃到山倒。单独跑没有坑，所以单跑都过。
## 两边每一步开拍前都把台面复原：a 在 a_prep 里，b 在上一步的 b_check 里（b 摆位在 a_prep 之前）。
static func _floor_fix(hub) -> int:
	var n := 0
	if hub == null or not is_instance_valid(hub):
		return n
	var root: Variant = hub.get("_root")
	if not (root is Node) or not is_instance_valid(root):
		return n
	for ch: Node in (root as Node).get_children():
		if ch.has_method("repair_all") and ch.has_method("dx_tiles"):
			n += (ch.get("broken") as Dictionary).size()
			ch.call("repair_all")
	return n


## b 这边（远端）的山收掉（2026-12-03 aw_z 全剧本不稳的根因）：觉醒群峰中间那座正好立在 b 的落脚点上（a 离 b 10 米、三座在 6 / 10 / 14 米），
## 远端那座带碰撞、活 6 秒。剧本的顺序是 b 先摆位、报 ready，a 才跑 a_prep 清山 —— 下一步 b 被直接摆进还没沉的山体里，
## 物理把人往下挤进台面（2.64 / 2.83 来回抖）→ 算落地、出了空战 → 开拍那一帧剧本补 enter_air_combat 带一下起飞（v.y 15）→ b 浮到离地 3.6 米，
## 地裂只走地面打不到，只吃到山倒。单跑时山多半已经自己沉了，所以单跑过、全剧本不过。b 每一步收尾时把自己这边的山收掉。
static func _b_peaks_clear(hub) -> void:
	if hub == null or not is_instance_valid(hub):
		return
	for pk: Node in hub.get_tree().get_nodes_in_group("zs41_peak"):
		if is_instance_valid(pk) and pk.has_method("end"):
			pk.call("end")


## 每一步开拍前：山峰 / 站桩 / 地裂收掉、擂台台面复原
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	_floor_fix(ctx.get("hub"))
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("_reset_state"):
		k.call("_reset_state")
		k.call("_peaks_clear")



## 记下 a 这会儿站在哪（重身那一步量被推多远）；不出手
static func a_mark(ctx: Dictionary) -> void:
	var p: Player = ctx["p"]
	ctx["a_p0"] = p.global_position


static func a_check(ctx: Dictionary, step: Dictionary, a_res: Dictionary) -> String:
	var kst: Dictionary = a_res.get("kit_stat", {})
	if step.get("a_stat") is Dictionary:
		for key: Variant in (step["a_stat"] as Dictionary).keys():
			if int(kst.get(str(key), 0)) < int((step["a_stat"] as Dictionary)[key]):
				return "kit 计数 %s = %d（应 ≥ %d）" % [str(key), int(kst.get(str(key), 0)), int((step["a_stat"] as Dictionary)[key])]
	if step.has("a_push_max"):
		var p: Player = ctx["p"]
		var p0: Vector3 = ctx.get("a_p0", p.global_position)
		var d := Vector2(p.global_position.x - p0.x, p.global_position.z - p0.z).length()
		if d > float(step["a_push_max"]):
			return "a 被推了 %.1f 米（重身应 ≤ %.1f）" % [d, float(step["a_push_max"])]
	return ""


static func b_check(ctx: Dictionary, step: Dictionary, b_res: Dictionary) -> String:
	_floor_fix(ctx.get("hub"))      # 下一步 b 摆位前：这一步砸出来的坑复原（见 _floor_fix）
	_b_peaks_clear(ctx.get("hub"))  # 下一步 b 摆位前：这一步在 b 这边建的山收掉（见 _b_peaks_clear）
	if step.has("b_gap_min"):
		var g := float(b_res.get("d_a_min", 99.0))
		if g < float(step["b_gap_min"]):
			return "b 离 a 最近 %.1f 米（应 ≥ %.1f：中间有山挡着）" % [g, float(step["b_gap_min"])]
	return ""


