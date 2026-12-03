extends RefCounted
## 琉璃护体（liuli_huti）的双开 PvP 实测剧本（2026-12-02，灵阶批 B）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py liuli_huti [--only=m1,pane_block,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒，b 那边按 PvP 熟练封顶 1.3、觉醒 ×1.3 折算）。
## 对照 DESIGN 第十二节：M1 换了 / 镜子挡对面的远程（这一枚最要紧：b 真放飞剑打 a，a 那边判穿没穿镜）/ 绕开镜子照中 / 挡格帧 / 折射 /
## 金身怎么破（破防重击提前敲碎、连打每下 ×0.4）/ 镜牢缝（长镜 0.6 秒里闪出去）/ 金身第 17 位 / 觉醒 + 终结 / 乱打不锁死。
## 本剧本自己多判的（a_check）："a_stat"（kit 计数至少多了多少）· "a_lost_max"（a 这一步最多掉多少血点）· "a_lost_min"（至少掉多少）。
## 剧本函数：a_pane_between（a、b 之间立一面镜）· a_pane_side（镜子立在 a 的侧面，不挡）· a_m1_guard（a 连起手盾击 1.6 秒）· b_shoot（b 朝 a 连放三把飞剑：远程）。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# M1 晶盾三击：3 米连按三下 → 2.3，木偶放 lh17_m1* 姿势、收到 FX_M1
	{"name": "m1", "do": "m1", "n": 3, "gap": 0.3, "dist": 3.0, "expect": "hit", "u": 2.3, "lo": 0.5, "hi": 1.35, "fx": [15], "pose": "lh17_m1", "wait": 2.2},
	# 镜子挡对面的远程：a、b 之间一面镜，b 连放三把飞剑打 a → a 不掉血、b 收到 FX_PANE / FX_PANE_HIT
	{"name": "pane_block", "do": "fn", "fn": "a_pane_between", "dist": 10.0, "b": "fn", "b_fn": "b_shoot", "b_at": 0.5, "expect": "any", "wait": 2.4,
		"fx": [2, 4], "a_stat": {"pane_blocks": 1}, "a_lost_max": 0.5},
	# 绕开镜子：镜子立在 a 的侧面（不在 a、b 之间）→ b 的飞剑照中 a
	{"name": "pane_side", "do": "fn", "fn": "a_pane_side", "dist": 10.0, "b": "fn", "b_fn": "b_shoot", "b_at": 0.5, "expect": "any", "wait": 2.4,
		"fx": [2], "a_lost_min": 1.0},
	# 挡格帧（记数）：a 连着起手盾击，b 放飞剑 —— 赶上起手那几帧的被盾挡下
	{"name": "m1_guard", "do": "fn", "fn": "a_m1_guard", "dist": 9.0, "b": "fn", "b_fn": "b_shoot", "b_at": 0.3, "expect": "any", "wait": 2.2},
	# Z 棱光弹：9 米站着挨 0.55
	{"name": "z", "do": "skill", "slot": 1, "dist": 9.0, "expect": "hit", "u": 0.55, "lo": 0.55, "hi": 1.4, "fx": [5]},
	# 怎么破：直线 —— 出手就横移（前摇 0.22 + 飞 9 米 0.22）
	{"name": "z_move", "do": "skill", "slot": 1, "dist": 9.0, "b": "move", "b_at": 0.0, "expect": "miss"},
	# 折射：镜子在 a、b 之间 → Z 穿镜一分三，b 吃中间那道（0.3，一人最多两道）
	{"name": "z_split", "do": "seq", "seq": [["fn", "a_pane_between"], ["wait", 0.45], ["skill", 1]], "dist": 10.0, "expect": "hit", "u": 0.3,
		"lo": 0.6, "hi": 2.2, "fx": [2, 5, 6], "wait": 2.0, "a_stat": {"splits": 1}},
	# Q 金身：b 连打 a → 每下 ×0.4（a 那边 shell_took）；远端木偶第 17 位
	{"name": "q_hit", "do": "skill", "slot": 2, "dist": 3.0, "b": "attack", "b_at": 0.3, "b_secs": 1.2, "expect": "any", "form": true, "fx": [7],
		"wait": 2.0, "a_stat": {"shell_took": 1}},
	# 金身怎么破：破防重击直接敲碎（a 那边 shell_broken）
	{"name": "q_break", "do": "skill", "slot": 2, "dist": 3.0, "b": "smash", "b_at": 0.3, "expect": "any", "wait": 2.2, "a_stat": {"shell_broken": 1}},
	# 到时碎开：b 站在 3 米 → 0.6 + 击退
	{"name": "q_shatter", "do": "skill", "slot": 2, "dist": 3.0, "expect": "hit", "u": 0.6, "lo": 0.5, "hi": 1.4, "fx": [7, 8], "wait": 3.4},
	# R 万象琉璃：站着挨六折（≤ 1.08）
	{"name": "r", "do": "skill", "slot": 3, "dist": 9.0, "expect": "hit", "u": 1.08, "lo": 0.45, "hi": 1.3, "fx": [2, 9, 10], "wait": 2.4},
	# 镜牢缝：圈心按下那一刻锁定（地上一圈预告），0.3 前摇 + 0.6 长镜里闪出去 → 空
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 9.0, "b": "blink", "b_at": 0.1, "expect": "miss", "wait": 2.4},
	# 串联：E 立镜（a、b 之间）→ Z 穿镜分光 → R 镜牢
	{"name": "chain", "do": "seq", "seq": [["fn", "a_pane_between"], ["wait", 0.45], ["skill", 1], ["wait", 0.7], ["skill", 3]], "dist": 10.0,
		"expect": "hit", "u": 1.38, "lo": 0.35, "hi": 1.5, "wait": 2.6, "a_stat": {"splits": 1}},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "hold": 0.1, "aw": true, "dist": 4.0, "expect": "any", "fx": [2], "wait": 1.4},
	{"name": "aw_z", "do": "seq", "aw": true, "seq": [["fn", "a_pane_between"], ["wait", 0.45], ["skill", 1]], "dist": 10.0, "expect": "hit", "u": 0.44,
		"lo": 0.4, "hi": 2.5, "fx": [5, 6], "wait": 2.0},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 3.0, "expect": "hit", "u": 1.0, "lo": 0.5, "hi": 1.8, "fx": [7, 8, 16], "wait": 5.2},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "expect": "hit", "u": 2.1, "lo": 0.4, "hi": 1.5, "wait": 4.0, "fx": [13, 14]},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001


## a、b 之间（离 a 3 米）立一面镜，朝 b
static func a_pane_between(ctx: Dictionary) -> void:
	_pane(ctx, 0.0)


## 镜子立在 a 的正侧面 4 米（不在 a、b 之间）
static func a_pane_side(ctx: Dictionary) -> void:
	_pane(ctx, 1.0)


static func _pane(ctx: Dictionary, side: float) -> void:
	var k: Node = ctx.get("kit")
	var p: Player = ctx["p"]
	var pup: Node3D = ctx["pup"]
	if k == null or not is_instance_valid(k) or not is_instance_valid(pup):
		return
	var c := p.center()
	var t := Proj_aim(pup)
	var dir := Vector3(t.x - c.x, 0.0, t.z - c.z)
	dir = dir.normalized() if dir.length_squared() > 1e-4 else Vector3.FORWARD
	var right := dir.cross(Vector3.UP).normalized()
	var pc := c + dir * 3.0 * (1.0 - side) + right * 4.0 * side
	k.call("_pane_new", Vector3(pc.x, maxf(float(k.call("floor_y", pc)), c.y - 1.75), pc.z), dir, 6.0, bool(p.air.awake_t > 0.0), false)


static func Proj_aim(n: Node3D) -> Vector3:
	return (load("res://scripts/spell_projectile.gd") as GDScript).call("aim_of", n)


## a 连着起手盾击 1.6 秒（每下都在起手里按下一下，正面的远程赶上起手那几帧就挡下）
static func a_m1_guard(ctx: Dictionary) -> void:
	var p: Player = ctx["p"]
	var hub = ctx["hub"]
	var pup: Node3D = ctx["pup"]
	var t0 := _now()
	while _now() - t0 < 1.6:
		if is_instance_valid(pup):
			p.air.target = pup
		p.air.press_attack()
		var t1 := _now() + 0.16
		while _now() < t1:
			await hub.get_tree().process_frame


## b 朝 a 的木偶连放三把飞剑（远程：remote_player.receive_hit 打上 ranged，a 那边 hurt_hook 按穿没穿镜判）
static func b_shoot(ctx: Dictionary) -> void:
	var p: Player = ctx["p"]
	var hub = ctx["hub"]
	var pup: Node3D = ctx["pup"]
	var proj: GDScript = load("res://scripts/spell_projectile.gd")
	for i in 3:
		if not is_instance_valid(pup):
			return
		var aim: Vector3 = proj.call("aim_of", pup)
		proj.call("launch", p, 0, p.center() + Vector3.UP * 0.3, pup, aim, {"dmg": p.air._base() * 0.4, "speed": 70.0, "straight": true})
		await hub.get_tree().create_timer(0.18).timeout


## 每一步开拍前：镜子 / 金身 / 镜牢收掉
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("_reset_state"):
		k.call("_reset_state")
		k.call("_panes_clear")


static func a_check(_ctx: Dictionary, step: Dictionary, a_res: Dictionary) -> String:
	var kst: Dictionary = a_res.get("kit_stat", {})
	if step.get("a_stat") is Dictionary:
		for key: Variant in (step["a_stat"] as Dictionary).keys():
			if int(kst.get(str(key), 0)) < int((step["a_stat"] as Dictionary)[key]):
				return "kit 计数 %s = %d（应 ≥ %d）" % [str(key), int(kst.get(str(key), 0)), int((step["a_stat"] as Dictionary)[key])]
	var lost := float(a_res.get("a_lost", 0.0))
	if step.has("a_lost_max") and lost > float(step["a_lost_max"]):
		return "a 掉了 %.1f（应 ≤ %.1f：镜子该挡下）" % [lost, float(step["a_lost_max"])]
	if step.has("a_lost_min") and lost < float(step["a_lost_min"]):
		return "a 掉了 %.1f（应 ≥ %.1f：镜子不在线上，该打中）" % [lost, float(step["a_lost_min"])]
	return ""
