extends RefCounted
## 飞花遁影（feihua_dunying）的双开 PvP 实测剧本（2026-12-02，D 批实现会话写；字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py feihua_dunying [--only=e,mirror,...] [--shots]
## 画面号偏移：0 吃 · 1 散 · 2 花影（出现 / 位置 / 散 / 照招）· 3 飞花刃 · 4 换位 · 5 花雨 · 6 花冢 · 7 冲出去 · 8 花瀑 · 9 一团花 · 10 花葬一斩
## 对照的「怎么破」：DESIGN 第三节（护体挡飞花刃；打花茧 = 伤害 ×1.5 + 打断出窍；花雨 0.6 秒预警走出去）。
## 出窍那两步用 a 这边的 a_possess / a_possess_still：按 Q 出窍 → 推摇杆让花影跑过去（或不动）→ 花影放 E；
## b 那一端的探针量「对面眼里的花影」：远端花影节点在不在、离 a 的身子（花茧）多远（位置流跟上了没）、身子上有没有花茧。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 飞花刃：身前 9 米 60° 扇面 0.5；护体挡
	{"name": "e", "do": "skill", "slot": 0, "dist": 6.0, "expect": "hit", "u": 0.5, "fx": [3]},
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 6.0, "b": "guard", "expect": "block", "u": 0.5},
	# 串联：Z 留花影冲进去 → E 两处夹击（本体 0.5 + 花影照招 0.3）
	{"name": "mirror", "do": "seq", "seq": [["skill", 1], ["wait", 0.45], ["skill", 0]], "dist": 8.0, "expect": "hit", "u": 0.8, "lo": 0.55, "hi": 1.5,
		"fx": [2, 3, 7], "wait": 2.2},
	# 再按 Z = 和花影换位（两处各炸一团花 0.2；冷却由剧本清掉，实战里隔几秒）
	{"name": "swap", "do": "seq", "seq": [["skill", 1], ["wait", 0.5], ["fn", "a_cd0"], ["skill", 1]], "dist": 8.0, "expect": "hit", "u": 0.2, "lo": 0.5, "hi": 2.6,
		"fx": [4], "wait": 2.0},
	# Q 花影出窍：身子结茧、花影跑过去、E 从花影放（全额 0.5）；对面看得到花影在跑（位置流）、身子上有花茧（第 17 位）
	{"name": "possess", "do": "fn", "fn": "a_possess", "dist": 14.0, "expect": "hit", "u": 0.5, "lo": 0.55, "hi": 1.6, "form": true, "fx": [2, 3],
		"b": "fn", "b_fn": "b_probe_clone", "b_at": 1.2, "wait": 2.2},
	# 破法：打花茧 —— b 冲上去打 a 的身子：伤害 ×1.5、强制回神（a 那边判）
	# （花影先往 a 身后跑开 —— 不然 b 冲上来先碰散花影，出窍就已经断了，打不到花茧）
	{"name": "cocoon", "do": "fn", "fn": "a_possess_away", "dist": 3.0, "b": "attack", "b_at": 0.75, "b_secs": 1.2, "expect": "any", "wait": 2.2},
	# R 落花如雨：0.6 秒预警（没花影 = 只落在 a 这儿）；预警里闪出去 = 空
	{"name": "r", "do": "skill", "slot": 3, "dist": 3.0, "expect": "hit", "u": 0.65, "fx": [5], "wait": 2.2},
	{"name": "r_dodge", "do": "skill", "slot": 3, "dist": 3.0, "b": "blink", "b_at": 0.15, "expect": "miss", "wait": 2.2, "pre_wait": 1.0},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 6.0, "expect": "hit", "u": 0.9, "lo": 0.45, "hi": 1.45, "fx": [3]},
	# （千幻出手 0.08 秒就判：先等 0.25 秒，让 b 那边开始量了再放 —— 不然掉血发生在量的窗口之前，只记到受击事件、没记到掉血）
	{"name": "aw_z", "do": "seq", "aw": true, "seq": [["wait", 0.25], ["skill", 1]], "dist": 8.0, "expect": "hit", "u": 0.7, "lo": 0.6, "hi": 1.6,
		"fx": [2, 4, 9], "wait": 2.2},
	{"name": "aw_q", "do": "fn", "fn": "a_possess", "aw": true, "dist": 14.0, "expect": "hit", "u": 0.3, "lo": 0.5, "hi": 3.5, "fx": [2, 3], "wait": 2.2},
	# 终结 花葬：三个花影 + 自己四面围住 → 四斩 0.3 → 花冢 0.6
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 6.0, "expect": "hit", "u": 1.8, "lo": 0.45, "hi": 1.6, "wait": 3.6, "fx": [6, 10]},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func _inh() -> GDScript:
	return load("res://_tasks/inherit/pvp/inh_pvp.gd") as GDScript


## a 每步开拍前：花影 / 出窍清掉；记下这一步（a_possess 要知道是不是觉醒版）
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	ctx["step"] = s
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("fd_reset"):
		k.call("fd_reset")


static func a_cd0(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k):
		for i in 4:
			(k.get("cds") as Array)[i] = 0.0
			(k.get("cds_aw") as Array)[i] = 0.0


static func _keep_for(ctx: Dictionary, sec: float) -> void:
	var hub: Node = ctx["hub"]
	var aw := bool((ctx.get("step", {}) as Dictionary).get("aw", false))
	var t1 := Time.get_ticks_msec() * 0.001 + sec
	while Time.get_ticks_msec() * 0.001 < t1:
		_inh().call("_a_keep", ctx["p"], ctx["duel"], aw)
		await hub.get_tree().process_frame


## 出窍 → 推摇杆让花影朝 b 跑 0.55 秒（停在他 5 米左右，别贴上去一碰就散）→ 花影放 E
static func a_possess(ctx: Dictionary) -> void:
	var k: Node = ctx["kit"]
	k.call("press", 2)
	await _keep_for(ctx, 0.3)
	Input.action_press("move_forward")
	await _keep_for(ctx, 0.55)
	Input.action_release("move_forward")
	await _keep_for(ctx, 0.12)
	k.call("press", 0)
	await _keep_for(ctx, 0.3)


## 出窍、花影往 a 身后跑开 0.45 秒（离 b 远远的），身子留在原地等 b 来打花茧
static func a_possess_away(ctx: Dictionary) -> void:
	var k: Node = ctx["kit"]
	k.call("press", 2)
	await _keep_for(ctx, 0.15)
	Input.action_press("move_back")
	await _keep_for(ctx, 0.45)
	Input.action_release("move_back")


## b：出窍 1.2 秒时（花影跑完、正放 E）—— 对面这边的花影节点在不在、离 a 的身子多远；身子上有没有花茧
## （第一版 0.85 秒：两端步子起点差开时，b 量的那一刻花影还没跑出 4 米）
static func b_probe_clone(ctx: Dictionary) -> void:
	var pup: Node3D = ctx["pup"]
	var best: Node3D = null
	var bd := 99.0
	for c in (ctx["p"] as Node).get_tree().root.find_children("FdClone*", "Node3D", true, false):
		var cl := c as Node3D
		if cl == null or not bool(cl.get("remote")) or not bool(cl.call("is_alive")):
			continue
		var d := cl.global_position.distance_to(pup.global_position)
		if best == null or d > bd or bd == 99.0:
			best = cl
			bd = d
	var co := 0.0
	var h: Variant = pup.get("hero")
	if h is Node3D:
		var b: Node = (h as Node3D).get_node_or_null("FdBody")
		if b != null:
			co = float(b.call("cocoon_k"))
	ctx["probe"] = {"clone": best != null, "from_body": bd if best != null else -1.0, "cocoon": co}


static func b_check(ctx: Dictionary, s: Dictionary, _r: Dictionary) -> String:
	if str(s.get("name", "")) == "possess":
		var pr: Dictionary = ctx.get("probe", {})
		if not bool(pr.get("clone", false)) or float(pr.get("from_body", 0.0)) < 4.0:
			return "对面看不到跑出去的花影（位置流）：%s" % str(pr)
		if float(pr.get("cocoon", 0.0)) < 0.5:
			return "对面看不到身上的花茧：%s" % str(pr)
	return ""


static func a_check(_ctx: Dictionary, s: Dictionary, ar: Dictionary) -> String:
	var ks: Dictionary = ar.get("kit_stat", {})
	match str(s.get("name", "")):
		"mirror":
			if int(ks.get("mirror", 0)) < 1:
				return "花影没照招：%s" % str(ks)
		"swap":
			if int(ks.get("swap", 0)) < 1:
				return "没换位：%s" % str(ks)
		"possess", "aw_q":
			if int(ks.get("poss", 0)) < 1:
				return "没出窍：%s" % str(ks)
		"cocoon":
			if int(ks.get("poss_hurt", 0)) < 1:
				return "打花茧没打断出窍：%s" % str(ks)
	return ""
