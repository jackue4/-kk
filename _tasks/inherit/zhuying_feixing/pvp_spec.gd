extends RefCounted
## 逐影飞星（zhuying_feixing）的双开 PvP 实测剧本（2026-12-02，批 C 会话写；跑法 / 字段见 .claude/skills/inherit-forge/references/framework.md 第十三节、_tasks/inherit/pvp/inh_pvp.gd 文件头）：
##   python -I _tasks/inherit/pvp/run_inh_pvp.py zhuying_feixing [--only=e,flick,...] [--shots]
## 对照的「怎么破」：_tasks/inherit/zhuying_feixing/DESIGN.md 第三节 / 第六节：
##   飞星 = 直线飞行物（闪现 / 护体挡）· 扎在身上的星 3 秒自己掉 · 瞬斩 / 冲斩护体 · 星落预警圈走出去 · 影位公开。
## 特别看的（协调会话点名）：影闪在对面那一端 —— a 的木偶是不是真的出现在 b 背后（b_check 量木偶落点）。
## 号段偏移：0 吃下 · 1 散去 · 2 掷星 · 3 扎住 / 掉了 / 读招 · 4 影闪 · 5 X 斩 · 6 星落 · 7 千影步一跳 · 8 流星雨。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 飞星：45 米 / 秒直线，扎在人身上
	{"name": "e", "do": "skill", "slot": 0, "dist": 12.0, "expect": "hit", "u": 0.4, "stun": 0.1, "fx": [2, 3]},
	# 护体：飞星是飞行物，护体那一下是拨开（air_swat，不记 air_guard）—— 量「一点没掉」
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 12.0, "b": "guard", "expect": "miss"},
	# 16 米：出手 0.1 + 飞 0.36 = 0.46 秒到（≥ 0.4 秒，闪现躲得开）
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 16.0, "b": "blink", "b_at": 0.1, "expect": "miss"},
	# 影闪（3C）：E 扎上 → 闪现 → a 落在 b 背后 1.8 米（b 这一端看 a 的木偶落点）
	{"name": "flick", "do": "seq", "seq": [["skill", 0], ["wait", 0.6], ["fn", "a_flick"], ["wait", 0.5]], "dist": 10.0, "expect": "hit", "u": 0.4,
		"fx": [3, 4], "check": "behind"},
	# 背刺：影闪后 1 秒内 M1 +0.2
	{"name": "stab", "do": "seq", "seq": [["skill", 0], ["wait", 0.6], ["fn", "a_flick"], ["wait", 0.3], ["m1", 1]], "dist": 10.0, "expect": "hit",
		"u": 0.6, "lo": 0.6, "hi": 6.0, "a_stat": {"stab": 1}},
	# 破法：扎在身上的星 3 秒自己掉 —— 3.6 秒后再按闪现 = 普通闪现（闪不到他背后）
	{"name": "e_fall", "do": "seq", "seq": [["skill", 0], ["wait", 3.6], ["fn", "a_flick"]], "dist": 10.0, "expect": "hit", "u": 0.4, "wait": 1.6,
		"a_stat_max": {"flick": 0, "flick_req": 0}},
	# Z 星斩：星在他身上 → 瞬到身边 X 斩穿过去
	{"name": "z_warp", "do": "seq", "seq": [["skill", 0], ["wait", 0.6], ["skill", 1]], "dist": 10.0, "expect": "hit", "u": 1.1, "lo": 0.5, "hi": 1.5,
		"fx": [5], "a_stat": {"z_warp": 1}},
	# 破法：星先亮 0.12 秒 → 护体（早早按住：b 这边看到「出手」会晚 0.3~0.4 秒，按晚了 Z 已经打到；E 被拨开也算）
	{"name": "z_warp_guard", "do": "seq", "seq": [["skill", 0], ["wait", 0.6], ["skill", 1]], "dist": 10.0, "b": "guard", "b_at": 0.2, "expect": "any",
		"guarded": true, "u_max": 0.62},
	# 没星：冲斩 9 米；出手到判定 0.14 秒（太快，闪现不算破法）→ 护体挡
	# （出手前先等 0.5 秒：0.14 秒就打到的招，b 那边看到「出手」有 0.3 秒左右延迟，不等的话掉血记在开拍之前）
	{"name": "z_dash", "do": "seq", "seq": [["wait", 0.5], ["skill", 1]], "dist": 7.0, "expect": "hit", "u": 0.55, "fx": [4, 5]},
	{"name": "z_dash_guard", "do": "seq", "seq": [["wait", 0.5], ["skill", 1]], "dist": 7.0, "b": "guard", "b_at": 0.45, "expect": "block", "u": 0.55},
	# Q 星落：0.7 秒预警圈；闪出去全空
	{"name": "q", "do": "skill", "slot": 2, "dist": 8.0, "expect": "hit", "u": 0.45, "lo": 0.55, "hi": 1.15, "wait": 2.4, "fx": [6]},
	{"name": "q_out", "do": "skill", "slot": 2, "dist": 8.0, "b": "blink", "b_at": 0.3, "expect": "miss", "wait": 2.4},
	# 串联：Q 铺五个影位 → R 千影步依次瞬过
	{"name": "q_r", "do": "seq", "seq": [["skill", 2], ["wait", 1.0], ["skill", 3]], "dist": 8.0, "expect": "hit", "u": 1.0, "lo": 0.35, "hi": 1.5,
		"wait": 2.6, "fx": [6, 7], "a_stat": {"hop": 3}},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 10.0, "expect": "hit", "u": 0.9, "lo": 0.4, "hi": 1.4, "wait": 2.6, "pre_wait": 1.5},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 9.0, "expect": "hit", "u": 1.1, "lo": 0.5, "hi": 1.4},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 8.0, "expect": "hit", "u": 0.6, "lo": 0.55, "hi": 1.15, "stun": 0.15, "wait": 2.4},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "expect": "hit", "u": 1.8, "lo": 0.45, "hi": 1.8, "wait": 4.0, "fx": [7, 8]},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## 每一步开拍前：场上的星收掉、两发补满（不然上一步的影位混进来）
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("zf_refill"):
		k.call("zf_refill")


## a 按闪现（有影位 = 影闪；没有 = 普通闪现）
static func a_flick(ctx: Dictionary) -> void:
	var p: Player = ctx["p"]
	p.set("_blink_cd", 0.0)
	p.dash_n = Player.DASH_MAX
	p.blink()


## a 这边：kit 计数至少 / 至多
static func a_check(_ctx: Dictionary, s: Dictionary, ar: Dictionary) -> String:
	var ks: Dictionary = ar.get("kit_stat", {})
	for k: String in (s.get("a_stat", {}) as Dictionary).keys():
		if float(ks.get(k, 0)) < float(s["a_stat"][k]):
			return "kit 计数 %s = %s（应 ≥ %s）" % [k, str(ks.get(k, 0)), str(s["a_stat"][k])]
	for k2: String in (s.get("a_stat_max", {}) as Dictionary).keys():
		if float(ks.get(k2, 0)) > float(s["a_stat_max"][k2]):
			return "kit 计数 %s = %s（应 ≤ %s）" % [k2, str(ks.get(k2, 0)), str(s["a_stat_max"][k2])]
	return ""


## b 这边：影闪后 a 的木偶落在我背后（我面朝 a 的来向 = −x，背后 = +x）；护体挡下了瞬斩
static func b_check(ctx: Dictionary, s: Dictionary, bres: Dictionary) -> String:
	if str(s.get("check", "")) == "behind":
		var p: Player = ctx["p"]
		var pup: Node3D = ctx["pup"]
		if not is_instance_valid(pup):
			return "木偶没了"
		var rel := pup.global_position - p.global_position
		var hd := Vector2(rel.x, rel.z).length()
		print("[inhpvp] b 影闪落点：a 的木偶在我 x %+.2f z %+.2f（水平 %.2f 米）" % [rel.x, rel.z, hd])
		if rel.x < 0.5 or hd < 0.8 or hd > 3.0:
			return "对面看到的 a 不在背后（x %+.2f，水平 %.2f 米）" % [rel.x, hd]
	if bool(s.get("guarded", false)):
		var ev: Dictionary = bres.get("ev", {})
		if int(ev.get("air_guard", 0)) + int(ev.get("air_vanish", 0)) + int(ev.get("air_protect", 0)) < 1:
			return "护体没挡下瞬斩"
		var dk := 1.3
		if float(bres.get("units", 0.0)) > float(s.get("u_max", 1.0)) * dk:
			return "挡下了还掉 %.2f 单位" % float(bres.get("units", 0.0))
	return ""
