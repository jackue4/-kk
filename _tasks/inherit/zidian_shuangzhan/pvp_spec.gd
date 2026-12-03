extends RefCounted
## 紫电双斩（zidian_shuangzhan）的双开 PvP 实测剧本（2026-12-02，灵阶批 B）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py zidian_shuangzhan [--only=m1,m1_beat,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头；u = 设计单位（未乘熟练 / 觉醒，b 那边按 PvP 熟练封顶 1.3、觉醒 ×1.3 折算）。
## 对照 DESIGN 第十二节：M1 换了且远端看得到双刀 / 节拍完美斩在真人身上也生效 / 残雷线横移躲 / X 的左右是空的（横闪躲）/
## 千斩起手闪出 10 米落空 / 缠身第 17 位 / 串联 / 觉醒 + 终结 / 乱打不锁死。
## 本剧本自己多判的：a_check 的 "a_stat"（kit 计数这一步至少多了多少）。按节拍按 M1 走剧本函数 a_m1_beat / a_m1_late / a_m1_early（照走查的按法）。

const PVP_PATH := "res://_tasks/inherit/pvp/inh_pvp.gd"

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# M1 紫电六斩：3 米、不按节拍（每刀判定后马上按）→ 2.9，木偶放 zs22_a* 姿势、收到 FX_SLASH
	{"name": "m1", "do": "fn", "fn": "a_m1_early", "dist": 3.0, "expect": "hit", "u": 2.9, "lo": 0.5, "hi": 1.3, "fx": [2], "pose": "zs22_a", "wait": 2.4},
	# 按节拍：完美斩在真人身上也生效（+25%、雷印、完美电花 FX_PERFECT、雷印 FX_MARKS）
	{"name": "m1_beat", "do": "fn", "fn": "a_m1_beat", "dist": 3.0, "expect": "hit", "u": 3.54, "lo": 0.5, "hi": 1.3, "fx": [2, 3, 4], "wait": 2.4,
		"a_stat": {"perfect": 3}},
	# E 雷步：站着挨穿身 0.5 + 残雷线 0.3
	{"name": "e", "do": "skill", "slot": 0, "dist": 6.0, "expect": "hit", "u": 0.8, "lo": 0.5, "hi": 1.4, "fx": [5, 15, 6], "wait": 1.8},
	# 残雷线怎么破：穿身后横移离开那条线 → 只吃穿身 0.5
	{"name": "e_move", "do": "skill", "slot": 0, "dist": 6.0, "b": "move", "b_at": 0.2, "expect": "hit", "u": 0.5, "lo": 0.55, "hi": 1.35, "wait": 1.8, "pre_wait": 1.0},
	# 护体挡穿身（不破防）
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 6.0, "b": "guard", "expect": "block", "u": 0.5, "wait": 1.8, "pre_wait": 1.5},
	# Z 交叉斩：站着挨 0.75
	{"name": "z", "do": "skill", "slot": 1, "dist": 9.0, "expect": "hit", "u": 0.75, "fx": [7]},
	# X 的左右是空的：出手后 0.1 秒横闪（前摇 0.25 + 飞 9 米 0.22 = 判定在 0.45 秒以后）→ 空
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 9.0, "b": "blink", "b_at": 0.1, "expect": "miss", "pre_wait": 1.5},
	{"name": "z_guard", "do": "skill", "slot": 1, "dist": 9.0, "b": "guard", "expect": "block", "u": 0.75},
	# Q 紫电缠身：远端木偶第 17 位（刀上缠满电）
	{"name": "q", "do": "skill", "slot": 2, "dist": 8.0, "expect": "any", "form": true, "fx": [8], "wait": 1.6},
	# 缠身里晚 0.07 秒按也算完美 + 跳电（chip）（真实时间、离 0.07 最近的那一帧）
	{"name": "q_m1", "do": "seq", "seq": [["skill", 2], ["wait", 0.45], ["fn", "a_m1_late"]], "dist": 3.0, "expect": "hit", "u": 3.54, "lo": 0.45, "hi": 1.5,
		"wait": 2.4, "fx": [9], "a_stat": {"perfect": 2, "arc_hits": 2}},
	# R 紫电千斩：0 印 = 3 刀 + 交叉 = 0.6
	{"name": "r", "do": "skill", "slot": 3, "dist": 6.0, "expect": "hit", "u": 0.6, "lo": 0.5, "hi": 1.5, "fx": [10, 11, 18], "wait": 2.2},
	# 千斩怎么破：起手 0.4 秒里横闪出 10 米 → 落空
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 8.5, "b": "blink", "b_at": 0.05, "expect": "miss", "wait": 2.0, "a_stat": {"r_miss": 1}},
	# 串联：E 穿身 → 按节拍砍五刀（第五刀收、不出第六刀的击飞；四次完美 = 4 印）→ R（3 + 4 = 7 刀 + 交叉）
	{"name": "chain", "do": "seq", "seq": [["skill", 0], ["wait", 0.7], ["fn", "a_m1_beat5"], ["wait", 0.12], ["skill", 3]], "dist": 6.0,
		"expect": "hit", "u": 4.2, "lo": 0.3, "hi": 1.35, "wait": 2.8, "a_stat": {"perfect": 3, "r_cuts": 5}},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 7.0, "expect": "hit", "u": 1.65, "lo": 0.3, "hi": 1.4, "wait": 2.2},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 9.0, "expect": "hit", "u": 1.35, "lo": 0.4, "hi": 1.4, "wait": 2.4, "fx": [7, 16]},
	{"name": "aw_q", "do": "seq", "aw": true, "seq": [["skill", 2], ["wait", 0.45], ["fn", "a_m1_early"]], "dist": 3.0, "expect": "hit", "u": 3.5,
		"lo": 0.35, "hi": 1.5, "wait": 2.4, "a_stat": {"perfect_auto": 3}},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 8.0, "expect": "hit", "u": 2.6, "lo": 0.45, "hi": 1.6, "wait": 4.0,
		"fx": [13, 14, 19]},
	# 无限控：9 秒里 M1 连按 + 四招冷却一好就放
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001


## 打一套六斩：mode "beat" 每刀在节拍点 + off 秒按；"early" 判定后马上按（离节拍点早 0.1 秒以上，不算完美）；upto = 最多按到第几刀（5 = 第五刀收，不出第六刀）
static func _combo(ctx: Dictionary, mode: String, off: float, upto := 6) -> void:
	var ip: GDScript = load(PVP_PATH)
	var p: Player = ctx["p"]
	var hub = ctx["hub"]
	var duel = ctx["duel"]
	var aw := p.air.awake_t > 0.0
	var pup: Node3D = ctx["pup"]
	if is_instance_valid(pup):
		p.air.target = pup
	p.air.press_attack()
	var pressed := {}
	var t0 := _now()
	var fdt := 1.0 / 60.0
	var last := _now()
	while _now() - t0 < 3.2:
		ip.call("_a_keep", p, duel, aw)
		await hub.get_tree().process_frame
		fdt = lerpf(fdt, clampf(_now() - last, 0.004, 0.1), 0.5)
		last = _now()
		var air := p.air
		if air.state == air.A.ATTACK and str(air.move_id).begins_with("zs22_"):
			var id := str(air.move_id)
			if pressed.has(id) or id.ends_with("6") or int(id.right(1)) >= upto:
				continue
			var mv: Dictionary = air._mv(id)
			if not mv.has("beat"):
				continue
			# 2026-12-03：beat 模式按真实时间（kit.beat_left_real）挑离 off 最近的那一帧按，和走查一样（低帧率时按招式时间挑会晚将近一帧）
			var go := float(air._t) >= float(mv["hit"]) - 0.02
			if mode == "beat" and p.kit != null and p.kit.has_method("beat_left_real"):
				go = go and -float(p.kit.call("beat_left_real")) >= off - fdt * 0.5
			if go:
				pressed[id] = true
				air.press_attack()
		elif air.state == air.A.IDLE and pressed.size() >= upto - 1:
			break


static func a_m1_beat(ctx: Dictionary) -> void:
	await _combo(ctx, "beat", 0.005)


static func a_m1_beat5(ctx: Dictionary) -> void:
	await _combo(ctx, "beat", 0.005, 5)


static func a_m1_late(ctx: Dictionary) -> void:
	await _combo(ctx, "beat", 0.07)


static func a_m1_early(ctx: Dictionary) -> void:
	await _combo(ctx, "early", 0.0)


## 每一步开拍前：雷印清零（上一步攒的别混进来）、缠身 / 场地收掉
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("_reset_state"):
		k.call("_reset_state")
		k.call("_mark_set", 0)


static func a_check(_ctx: Dictionary, step: Dictionary, a_res: Dictionary) -> String:
	var kst: Dictionary = a_res.get("kit_stat", {})
	if step.get("a_stat") is Dictionary:
		for key: Variant in (step["a_stat"] as Dictionary).keys():
			if int(kst.get(str(key), 0)) < int((step["a_stat"] as Dictionary)[key]):
				return "kit 计数 %s = %d（应 ≥ %d）" % [str(key), int(kst.get(str(key), 0)), int((step["a_stat"] as Dictionary)[key])]
	return ""
