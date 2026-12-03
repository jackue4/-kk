extends RefCounted
## 虚空摄石（xukong_sheshi）的双开 PvP 实测剧本（2026-12-02，灵阶批 D）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py xukong_sheshi [--only=e,z_e,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd；u = 设计单位（未乘熟练 / 觉醒）。本剧本加的键（b_check / a_check 读）：
##   stones  a 这一步开拍前身上几颗紫晶（a_prep 设；缺省 6）
##   no_guard b 这一步护体一下都没挡到（石头从背后来）
##   passed  a 这一步穿门 ≥ 1 次（kit stat.pass_n）· port a 这一步石头穿门 ≥ port 颗
##   less / less_u  b 这一步掉的 ≤ less × less_u × 1.3（躲开了一大半）
##   swat    b 这一步护体拨开飞行物（air_swat）≥ swat 次（b_check 第一次被调时挂监听，之后按差值数）
## 对照的「怎么破」：_tasks/inherit/xukong_sheshi/DESIGN.md 第四节（侧移躲直线石头、护体正面拨、看出口 / 出口闪光时横闪、离开 6 米裂纹圈、坍缩拍子之间闪）。

const PVP := "res://_tasks/inherit/pvp/inh_pvp.gd"

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 投石：3 颗直线（45 米/秒）每颗 0.3；护体正面一拨就崩飞
	{"name": "e", "shot_at": 0.50, "do": "skill", "slot": 0, "dist": 12.0, "stones": 3, "expect": "hit", "u": 0.9, "lo": 0.55, "hi": 1.35, "fx": [2, 16]},
	# 护体正面：紫晶是飞行物，护体单手一拨就崩飞（air_swat，不掉血）—— 剧本的 block 只认 air_guard / 瞬身，拨开在 b_check 里另数
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 12.0, "stones": 3, "b": "guard", "expect": "miss", "swat": 1},
	# Z 裂隙：b 那边建了一对门（+3 入口 / +4 出口），出口开在 b 身后 4 米（吸 2.2 米：站着不吃）
	{"name": "z", "shot_at": 0.80, "do": "skill", "slot": 1, "dist": 10.0, "stones": 0, "expect": "any", "fx": [3, 4], "wait": 1.2},
	# 核心：门开好扔石头 → 石头从 b 背后的出口出来（+7 出口闪）—— 面朝 a 按住护体也挡不住
	{"name": "z_e", "shot_at": 1.00, "do": "seq", "seq": [["skill", 1], ["wait", 0.45], ["skill", 0]], "dist": 10.0, "stones": 3, "expect": "hit", "u": 0.9,
		"lo": 0.5, "hi": 1.4, "wait": 2.0, "fx": [3, 4, 7], "port": 2},
	{"name": "z_e_guard", "do": "seq", "seq": [["skill", 1], ["wait", 0.45], ["skill", 0]], "dist": 10.0, "stones": 3, "b": "guard", "b_at": 0.0,
		"expect": "hit", "u": 0.9, "lo": 0.4, "hi": 1.4, "wait": 2.0, "no_guard": true},
	# 看出口能躲：出口白光一闪（石头进门那一刻瞄准定死、0.2 秒后才出来、不追）就横闪
	{"name": "z_e_blink", "do": "seq", "seq": [["skill", 1], ["wait", 0.45], ["skill", 0]], "dist": 10.0, "stones": 3, "b": "blink", "b_at": 0.66,
		"expect": "any", "wait": 2.0, "less": 0.5, "less_u": 0.9},
	# 自己穿门：a 走进入口 → 远端收到 +6、b 那边看到 a 的木偶挪了一大段
	{"name": "pass", "shot_at": 1.20, "do": "seq", "seq": [["skill", 1], ["wait", 0.5], ["fn", "a_walk_in"], ["wait", 0.8]], "dist": 12.0, "stones": 0, "expect": "any",
		"fx": [3, 4, 6], "passed": true, "wait": 1.5},
	# Q 摄石：6 米内拽 3 米（0.35）；护体挡下 = 不被拽
	{"name": "q", "shot_at": 0.70, "do": "skill", "slot": 2, "dist": 5.0, "stones": 0, "expect": "hit", "u": 0.35, "pull": true, "pull_m": 1.5, "fx": [8, 15]},
	{"name": "q_guard", "do": "skill", "slot": 2, "dist": 5.0, "stones": 0, "b": "guard", "expect": "block", "u": 0.35},
	# 0.3 秒裂纹预警里闪出 6 米 = 没事
	{"name": "q_blink", "do": "skill", "slot": 2, "dist": 5.0, "stones": 0, "b": "blink", "b_at": 0.05, "b_dir": "left", "expect": "any", "less": 0.5, "less_u": 0.35},
	# R 坍缩：6 颗 = 三拍 0.3 + 0.6 + 0.18 = 1.08；第一拍后急闪 = 少吃
	{"name": "r", "shot_at": 0.75, "do": "skill", "slot": 3, "dist": 10.0, "stones": 6, "expect": "hit", "u": 1.08, "lo": 0.5, "hi": 1.4, "wait": 2.6, "fx": [10, 11]},
	{"name": "r_blink", "do": "skill", "slot": 3, "dist": 10.0, "stones": 6, "b": "blink", "b_at": 0.62, "expect": "any", "wait": 2.6, "less": 0.55, "less_u": 1.08},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 12.0, "expect": "hit", "u": 1.5, "lo": 0.35, "hi": 1.35, "wait": 2.2},
	{"name": "aw_z", "shot_at": 0.80, "do": "skill", "slot": 1, "aw": true, "dist": 10.0, "stones": 0, "expect": "any", "fx": [3, 4], "wait": 1.2},
	{"name": "aw_q", "shot_at": 0.80, "do": "skill", "slot": 2, "aw": true, "dist": 7.0, "stones": 0, "expect": "hit", "u": 0.5, "pull": true, "pull_m": 2.0},
	{"name": "fin", "shot_at": 1.50, "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 10.0, "expect": "hit", "u": 2.1, "lo": 0.5, "hi": 1.6, "wait": 4.0, "fx": [13, 14]},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## a 每步开拍前：门收掉、紫晶按这一步要的颗数摆好
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k) or not k.has_method("_set_stones"):
		return
	k.call("_pairs_end_all")
	k.call("_set_stones", int(s.get("stones", 6)))


## seq 里的 ["fn", "a_walk_in"]：a 朝入口冲过去（12 米/秒，0.5 秒内碰到入口就穿过去）
static func a_walk_in(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	var p: Node = ctx.get("p")
	if k == null or p == null:
		return
	var pairs: Array = k.get("_pairs")
	if pairs.is_empty():
		return
	var rin: Node3D = ((pairs[0] as Dictionary)["in"] as WeakRef).get_ref() as Node3D
	if rin == null:
		return
	var n: Vector3 = rin.get("normal")
	var off: Vector3 = (p.call("center") as Vector3) - (p.get("global_position") as Vector3)
	p.set("global_position", rin.global_position + n * 1.0 - off)
	p.set("velocity", -n * 12.0)
	await (ctx["hub"] as Node).get_tree().create_timer(0.1).timeout


static func a_check(_ctx: Dictionary, s: Dictionary, a_res: Dictionary) -> String:
	var ks: Dictionary = a_res.get("kit_stat", {})
	if bool(s.get("passed", false)) and int(ks.get("pass_n", 0)) < 1:
		return "a 没穿过门"
	if s.has("port") and int(ks.get("port_n", 0)) < int(s["port"]):
		return "石头穿门 %d 颗 < %d" % [int(ks.get("port_n", 0)), int(s["port"])]
	return ""


static func b_check(bctx: Dictionary, s: Dictionary, b_res: Dictionary) -> String:
	var why: Array = []
	# 护体拨开（air_swat）不在 b_res 的事件表里：第一次调到时在 b 自己身上挂个计数（00 look 那步就挂上），之后按差值数
	if not bctx.has("_swat_cnt"):
		var cnt0 := {"n": 0}
		bctx["_swat_cnt"] = cnt0
		bctx["_swat0"] = 0
		var p: Node = bctx.get("p")
		var mel: Variant = p.get("melee") if p != null and is_instance_valid(p) else null
		if mel is Object and (mel as Object).has_signal("combat_event"):
			(mel as Object).connect("combat_event", func(kind: String, _d: Dictionary) -> void:
				if kind == "air_swat":
					cnt0["n"] = int(cnt0["n"]) + 1)
	var cnt: Dictionary = bctx["_swat_cnt"]
	var sw := int(cnt["n"]) - int(bctx.get("_swat0", 0))
	bctx["_swat0"] = int(cnt["n"])
	if s.has("swat"):
		print("[inhpvp] b    %s：护体拨开 %d 次" % [str(s.get("name", "")), sw])
		if sw < int(s["swat"]):
			why.append("护体没拨开紫晶（拨开 %d 次）" % sw)
	if bool(s.get("no_guard", false)):
		var ev: Dictionary = b_res.get("ev", {})
		if int(ev.get("air_guard", 0)) + int(ev.get("air_vanish", 0)) > 0:
			why.append("从背后来的石头被护体挡了（挡 %d 瞬身 %d）" % [int(ev.get("air_guard", 0)), int(ev.get("air_vanish", 0))])
	if s.has("less"):
		var cap := float(s["less"]) * float(s.get("less_u", 1.0)) * 1.3
		if float(b_res.get("units", 0.0)) > cap:
			why.append("躲了还吃 %.2f 单位（应 ≤ %.2f）" % [float(b_res.get("units", 0.0)), cap])
	return "；".join(why)
