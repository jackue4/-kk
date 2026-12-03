extends RefCounted
## 白幽遁形（baiyou_dunxing）的双开 PvP 实测剧本（2026-12-02，D 批实现会话写；字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py baiyou_dunxing [--only=e,z_far,...] [--shots]
## 画面号偏移：0 吃 · 1 散 · 2 雾 · 3 雾影 · 4 幽步 · 5 一抓 · 6 鬼火 · 7 吞魂 · 8 完全隐去 · 9 现身 · 10 幽袭现形
## 对照的「怎么破」：_tasks/inherit/baiyou_dunxing/DESIGN.md 第三节 / 第十二节以后（4.5 米内看得见、范围招照打、护体、出手前鬼火、吞魂前摇里闪走、背袭破架）。
## b 那一端的探针（b_probe_*）在出手后某一刻量「对面眼里的我」：远处木偶看不见 + 自动索敌跳过 + 雾影顶上；近身看得见幽影。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 幽爪：冲 7 米三抓（0.18 × 3）；护体挡
	{"name": "e", "do": "skill", "slot": 0, "dist": 6.0, "expect": "hit", "u": 0.54, "stun": 0.15, "fx": [5]},
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 6.0, "b": "guard", "expect": "block", "u": 0.54},
	# Z 雾遁：8 米外放 —— 雾炸不到，但对面眼里：木偶没了、自动索敌找不到他、原地雾影顶上（进对面的索敌）
	{"name": "z_far", "do": "skill", "slot": 1, "dist": 8.0, "expect": "miss", "wait": 2.4, "fx": [2, 3], "stealth": true,
		"b": "fn", "b_fn": "b_probe_far", "b_at": 0.9},
	# 4.5 米内看得见幽影（3 米放：雾炸到 0.2）
	{"name": "z_near", "do": "skill", "slot": 1, "dist": 3.0, "expect": "hit", "u": 0.2, "lo": 0.5, "hi": 2.2, "wait": 2.4, "fx": [2], "stealth": true,
		"b": "fn", "b_fn": "b_probe_near", "b_at": 0.9},
	# 串联：Z 隐身 → E 幽袭（鬼火先亮、+0.25、惊魂）
	{"name": "ambush", "do": "seq", "seq": [["skill", 1], ["wait", 0.55], ["skill", 0]], "dist": 6.0, "expect": "hit", "u": 0.79, "lo": 0.55, "hi": 1.5,
		"stun": 0.35, "fx": [6, 10], "wait": 2.2},
	# Q 幽步 → 背袭（+0.2、破架）：b 护体也挡不住
	{"name": "q_back", "do": "seq", "seq": [["skill", 2], ["wait", 0.3], ["skill", 0]], "dist": 9.0, "expect": "hit", "u": 0.74, "fx": [4, 5], "wait": 2.2},
	{"name": "q_back_guard", "do": "seq", "seq": [["skill", 2], ["wait", 0.3], ["skill", 0]], "dist": 9.0, "b": "guard", "expect": "hit", "u": 0.74,
		"lo": 0.4, "hi": 1.6, "wait": 2.2},
	# R 吞魂：抓住吸 1.2 秒（四下 0.2，被抓的人硬直）；前摇 0.42 秒里闪走 = 抓空
	{"name": "r", "do": "skill", "slot": 3, "dist": 2.5, "expect": "hit", "u": 0.8, "stun": 0.8, "fx": [6, 7], "wait": 2.6},
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 2.5, "b": "blink", "b_at": 0.08, "expect": "miss", "wait": 2.2, "pre_wait": 1.0},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 7.0, "expect": "hit", "u": 1.0, "lo": 0.45, "hi": 1.5, "fx": [5]},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 4.0, "expect": "hit", "u": 0.2, "lo": 0.5, "hi": 2.2, "wait": 2.4, "fx": [2, 3], "stealth": true},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 9.0, "expect": "any", "fx": [3, 4], "stealth": true, "wait": 2.0},
	# 终结 白幽归墟：完全隐去 0.8 秒 → 三处现身各抓 0.3 → 一口吞下 0.9
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 5.0, "expect": "hit", "u": 1.8, "lo": 0.45, "hi": 1.6, "wait": 3.6, "fx": [8, 9]},
	# 无限控
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## a 每步开拍前：隐身 / 雾影 / 吞魂这些状态清掉（不然上一步的隐身拖进下一步）
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("bd_reset"):
		k.call("bd_reset")


static func _decoy_near(p: Node, at: Vector3) -> Node3D:
	for e in p.get_tree().get_nodes_in_group("combat_foes"):
		var sc: Variant = (e as Node).get_script()
		if sc != null and (sc as Script).resource_path.ends_with("bd_decoy.gd") and bool((e as Node).call("is_alive")) \
				and (e as Node3D).global_position.distance_to(at) < 4.0:
			return e as Node3D
	return null


## b：a 隐身 0.9 秒时，远处（8 米）—— a 的木偶看不见、名牌藏起、自动索敌挑不到他、原地雾影进了索敌
static func b_probe_far(ctx: Dictionary) -> void:
	var p: Node = ctx["p"]
	var pup: Node3D = ctx["pup"]
	if pup == null or not is_instance_valid(pup):
		ctx["probe"] = {"err": "没有木偶"}
		return
	var Proj: GDScript = load("res://scripts/spell_projectile.gd")
	var vis := bool((pup.get("visual") as Node3D).visible)
	var tag_vis := bool((pup.get("_tag") as Node3D).visible) if pup.get("_tag") != null else true
	var pick: Variant = Proj.call("pick_target", p, 60.0, null)
	var dec := _decoy_near(p, pup.global_position)
	ctx["probe"] = {"vis": vis, "tag": tag_vis, "stealthed": bool(pup.call("stealthed")), "pick_a": pick == pup,
		"decoy": dec != null, "pick_decoy": dec != null and pick == dec, "d": (p as Node3D).global_position.distance_to(pup.global_position)}


## b：a 隐身 0.9 秒时，近身（3 米）—— 看得见、但是 30% 的幽影
static func b_probe_near(ctx: Dictionary) -> void:
	var pup: Node3D = ctx["pup"]
	if pup == null or not is_instance_valid(pup):
		ctx["probe"] = {"err": "没有木偶"}
		return
	var tr := -1.0
	for n in (pup.get("visual") as Node).find_children("*", "GeometryInstance3D", true, false):
		if (n as GeometryInstance3D).visible:
			tr = (n as GeometryInstance3D).transparency
			break
	ctx["probe"] = {"vis": bool((pup.get("visual") as Node3D).visible), "stealthed": bool(pup.call("stealthed")), "tr": tr,
		"d": (ctx["p"] as Node3D).global_position.distance_to(pup.global_position)}


static func b_check(ctx: Dictionary, s: Dictionary, _r: Dictionary) -> String:
	var nm := str(s.get("name", ""))
	if nm == "z_far":
		var pr: Dictionary = ctx.get("probe", {})
		if pr.has("err"):
			return str(pr["err"])
		if bool(pr.get("vis", true)) or bool(pr.get("tag", true)) or not bool(pr.get("stealthed", false)) or bool(pr.get("pick_a", true)):
			return "远处隐身没藏住：%s" % str(pr)
		if not bool(pr.get("decoy", false)):
			return "对面这边没有雾影：%s" % str(pr)
		ctx["probe_last"] = pr
	elif nm == "z_near":
		var pr2: Dictionary = ctx.get("probe", {})
		if pr2.has("err"):
			return str(pr2["err"])
		if not bool(pr2.get("vis", false)) or bool(pr2.get("stealthed", true)) or float(pr2.get("tr", -1.0)) < 0.5:
			return "近身应看得见幽影：%s" % str(pr2)
	return ""


## a 这边多判：串联里幽袭真的触发了、背袭真的触发了、吞魂真的抓到 / 抓空
static func a_check(_ctx: Dictionary, s: Dictionary, ar: Dictionary) -> String:
	var ks: Dictionary = ar.get("kit_stat", {})
	match str(s.get("name", "")):
		"ambush":
			if int(ks.get("ambush", 0)) < 1:
				return "幽袭没触发：%s" % str(ks)
		"q_back", "q_back_guard":
			if int(ks.get("backstab", 0)) < 1:
				return "背袭没触发：%s" % str(ks)
		"r":
			if int(ks.get("devour_tick", 0)) < 4:
				return "吞魂没吸满四下：%s" % str(ks)
		"r_blink":
			if int(ks.get("devour_miss", 0)) < 1:
				return "闪走了还抓到了：%s" % str(ks)
	return ""
