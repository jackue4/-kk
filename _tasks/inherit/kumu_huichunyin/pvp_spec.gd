extends RefCounted
## 枯木回春印（kumu_huichunyin）的双开 PvP 实测剧本（2026-12-02，批 C 会话写；跑法 / 字段见 .claude/skills/inherit-forge/references/framework.md 第十三节、_tasks/inherit/pvp/inh_pvp.gd 文件头）：
##   python -I _tasks/inherit/pvp/run_inh_pvp.py kumu_huichunyin [--only=e,q,...] [--shots]
## 对照的「怎么破」：_tasks/inherit/kumu_huichunyin/DESIGN.md 第三节 / 第六节：
##   枯藤地上裂纹预警 0.45 秒（走出圈）· 回春推开后它追不上 · 扎根 = 站桩：拉开距离风筝（准星最远 22 米）· 开花前花苞 0.4 秒 · 扎根按闪拔根（不扣闪现）。
## b 默认浮空 3 米（空战真实高度）：藤蔓 / 开花都要够得着浮空的人（2026-12-02 实测前修过：原来只认离地 3.5 / 4 米以内）。
## 号段偏移：0 吃下 · 1 散去 · 2 枯藤 · 3 回春 / 开花 · 4 扎根 / 拔根 · 5 春意 · 6 准星 · 7 神木 · 8 抽人。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 枯藤缚：最近的人脚下裂开 0.45 秒 → 藤蔓钻出来（长到够得着浮空的人）
	{"name": "e", "do": "skill", "slot": 0, "dist": 9.0, "expect": "hit", "u": 0.5, "stun": 0.2, "fx": [2]},
	{"name": "e_dodge", "do": "skill", "slot": 0, "dist": 9.0, "b": "blink", "b_at": 0.15, "expect": "miss"},
	# Z 回春：身周 4 米一圈气浪 0.25、往外推 7
	# 出手前先等 0.5 秒：这招 0.14 秒就打到，b 那边看到「出手」有 0.3 秒左右的延迟（两开时帧率低），不等的话掉血记在开拍之前
	{"name": "z", "do": "seq", "seq": [["wait", 0.5], ["skill", 1]], "dist": 3.0, "expect": "hit", "u": 0.25, "lo": 0.5, "hi": 1.7, "disp": 0.8, "fx": [3]},
	# Q 扎根：树根一圈 3 米（0.2）、第 17 位、准星一包包发出去
	{"name": "q", "do": "seq", "seq": [["wait", 0.5], ["skill", 2], ["wait", 1.2]], "dist": 2.5, "expect": "hit", "u": 0.2, "lo": 0.4, "hi": 1.8, "form": true, "fx": [4, 6],
		"a_rooted": true},
	# 扎根中挨打：春意 +1、减伤（a 这边记）
	{"name": "q_tank", "do": "seq", "seq": [["skill", 2], ["wait", 2.2]], "dist": 4.0, "b": "attack", "b_at": 0.5, "b_secs": 1.5, "expect": "any",
		"a_stat": {"spring_hit": 1}},
	# 扎根按闪 = 拔根（不扣闪现、不位移）
	{"name": "q_blink", "do": "seq", "seq": [["skill", 2], ["wait", 0.7], ["fn", "a_blink"], ["wait", 0.5]], "dist": 6.0, "expect": "any", "blink_unroot": true},
	# 破法：拉开距离风筝 —— 站 26 米外，扎根的准星（22 米）够不着
	{"name": "kite", "do": "seq", "seq": [["skill", 2], ["wait", 0.6], ["skill", 0]], "dist": 26.0, "expect": "miss", "wait": 1.6},
	# R 枯木逢春（春意 5 层）：身周 6 米 0.5 + 0.08 × 5
	{"name": "r", "do": "skill", "slot": 3, "dist": 3.0, "expect": "hit", "u": 0.9, "lo": 0.5, "hi": 1.5, "fx": [3], "spring": 5},
	# 破法：花苞 0.4 秒 —— 闪出去
	{"name": "r_dodge", "do": "skill", "slot": 3, "dist": 3.0, "b": "blink", "b_at": 0.15, "expect": "miss", "spring": 5},
	# 串联：扎根 → 准星开花（准星默认在他脚下），定住
	{"name": "q_r", "do": "seq", "seq": [["skill", 2], ["wait", 0.6], ["skill", 3]], "dist": 8.0, "expect": "hit", "u": 0.66, "lo": 0.4, "hi": 1.8, "stun": 0.4,
		"spring": 2, "wait": 2.0},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 8.0, "expect": "hit", "u": 0.6, "lo": 0.4, "hi": 1.6, "wait": 2.4},
	{"name": "aw_z", "do": "seq", "seq": [["wait", 0.5], ["skill", 1]], "aw": true, "dist": 3.0, "expect": "hit", "u": 0.35, "lo": 0.5, "hi": 1.6, "disp": 0.6},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 4.0, "expect": "hit", "u": 0.75, "lo": 0.3, "hi": 1.6, "wait": 4.4, "fx": [7, 8], "form": true},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 5.0, "expect": "hit", "u": 1.8, "lo": 0.45, "hi": 1.8, "stun": 0.5, "wait": 3.0, "fx": [7]},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## 每一步开拍前：拔根、春意清零（要春意的步骤直接摆上）
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k):
		return
	if k.has_method("kh_refill"):
		k.call("kh_refill")
	if s.has("spring") and k.has_method("kh_set_spring"):
		k.call("kh_set_spring", int(s["spring"]))


static func a_blink(ctx: Dictionary) -> void:
	var p: Player = ctx["p"]
	var k: Node = ctx.get("kit")
	ctx["kh_rooted0"] = k != null and is_instance_valid(k) and bool(k.call("rooted"))
	ctx["kh_dash0"] = p.dash_n
	ctx["kh_pos0"] = p.global_position
	p.set("_blink_cd", 0.0)
	p.blink()
	ctx["kh_dash1"] = p.dash_n
	ctx["kh_rooted1"] = k != null and is_instance_valid(k) and bool(k.call("rooted"))


static func a_check(ctx: Dictionary, s: Dictionary, ar: Dictionary) -> String:
	var ks: Dictionary = ar.get("kit_stat", {})
	for key: String in (s.get("a_stat", {}) as Dictionary).keys():
		if float(ks.get(key, 0)) < float(s["a_stat"][key]):
			return "kit 计数 %s = %s（应 ≥ %s）" % [key, str(ks.get(key, 0)), str(s["a_stat"][key])]
	if bool(s.get("a_rooted", false)) and float(ks.get("plant", 0)) < 1.0:
		return "没扎下根"
	if bool(s.get("blink_unroot", false)):
		var p: Player = ctx["p"]
		var moved := p.global_position.distance_to(ctx.get("kh_pos0", p.global_position))
		print("[inhpvp] a 扎根按闪：之前扎根 %s → 之后 %s · 闪现次数 %.1f → %.1f · 位移 %.2f 米" % [str(ctx.get("kh_rooted0")), str(ctx.get("kh_rooted1")),
				float(ctx.get("kh_dash0", 0.0)), float(ctx.get("kh_dash1", 0.0)), moved])
		if not bool(ctx.get("kh_rooted0", false)) or bool(ctx.get("kh_rooted1", true)):
			return "按闪没拔根"
		if float(ctx.get("kh_dash1", 0.0)) < float(ctx.get("kh_dash0", 0.0)) - 0.01:
			return "拔根扣了闪现"
		if moved > 0.3:
			return "拔根时人挪了 %.2f 米" % moved
	return ""
