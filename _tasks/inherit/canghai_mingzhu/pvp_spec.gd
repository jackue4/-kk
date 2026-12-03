extends RefCounted
## 沧海明珠（canghai_mingzhu）的双开 PvP 实测剧本（2026-12-02，灵阶批 C）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py canghai_mingzhu [--only=e_push,e_pull,...] [--shots]
## 字段见 _tasks/inherit/pvp/inh_pvp.gd 的说明；u = 设计单位（未乘熟练 / 觉醒）。
## step 里的 "tide" / "tide_in" = 出手前把 a 的潮相拨到哪（a_prep：0 涨 / 1 落，这一相已过几秒）。对照的「怎么破」：DESIGN.md 第四节 / 第十二节。

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# 潮相在对面那一端也对：等一次潮转，b 收到 FX_TIDE（+2）
	{"name": "tide_sync", "do": "none", "tide": 0, "tide_in": 2.4, "expect": "any", "fx": [2], "wait": 1.6},
	# E 沧浪：涨潮推远；落潮拉近（拉的更痛）
	{"name": "e_push", "do": "skill", "slot": 0, "tide": 0, "tide_in": 0.6, "dist": 9.0, "expect": "hit", "u": 0.6, "disp": 3.0, "fx": [3, 15]},
	# 浪能躲：前摇 0.3 + 浪 25 米/秒（12 米外 ≥ 0.75 秒）—— 0.1 秒横闪就空；护体正面挡
	{"name": "e_blink", "do": "skill", "slot": 0, "tide": 0, "tide_in": 0.6, "dist": 12.0, "b": "blink", "b_at": 0.1, "expect": "miss"},
	# 拉：排在同为 12 米的 e_blink 后面 —— a 不用换位，b 那一端量「拉近」的起点才准（a 的木偶从 9 米滑到 12 米的半路上量，会少算 3 米）
	{"name": "e_pull", "do": "skill", "slot": 0, "tide": 1, "tide_in": 0.6, "dist": 12.0, "expect": "hit", "u": 0.8, "pull": true, "pull_m": 3.0, "fx": [3]},
	# 护体：浪是远程轻击 → 底层的「单手一拨」（swat，不掉血、不记 air_guard）；判 b 掉的 ≤ 0.25（b_check）
	{"name": "e_guard", "do": "skill", "slot": 0, "tide": 0, "tide_in": 0.6, "dist": 9.0, "b": "guard", "expect": "any"},
	# 潮转双浪：落潮尾巴上放（先拉 0.8 再推 0.2）—— 潮相在出手那一刻拨（a_turn），别让摆位的那一两秒把潮转窗口错过去
	{"name": "e_turn", "do": "seq", "seq": [["fn", "a_turn"], ["skill", 0]], "dist": 9.0, "expect": "hit", "u": 1.0, "lo": 0.5, "wait": 2.4, "fx": [3]},
	# Z 明珠弹：涨潮大珠；落潮近处三珠
	{"name": "z_big", "do": "skill", "slot": 1, "tide": 0, "tide_in": 0.6, "dist": 8.0, "expect": "hit", "u": 0.6, "fx": [4]},
	{"name": "z_three", "do": "skill", "slot": 1, "tide": 1, "tide_in": 0.6, "dist": 4.0, "expect": "hit", "u": 0.9, "lo": 0.3, "hi": 1.4, "fx": [4]},
	# 珠中游：对面那一端看得见第 17 位（木偶罩水珠）
	{"name": "bubble", "do": "skill", "slot": 2, "dist": 8.0, "expect": "any", "form": true, "fx": [6], "wait": 2.0},
	# 珠中 M1：珠弹三连，木偶放的是 cm4_ 姿势
	{"name": "bubble_m1", "do": "seq", "seq": [["skill", 2], ["wait", 0.5], ["m1", 3, 0.42]], "dist": 7.0, "expect": "hit", "u": 1.1, "lo": 0.4, "hi": 1.4,
		"form": true, "pose": "cm4_", "fx": [8], "wait": 2.2},
	# 破法：b 蓄力重击一下打破水珠（a 那边 pops +1）
	{"name": "bubble_pop", "do": "skill", "slot": 2, "dist": 3.0, "b": "smash", "b_at": 0.5, "expect": "any", "wait": 2.4, "fx": [6, 7]},
	# R 潮汐：涨潮浪墙推飞；落潮漩涡三拍 + 水柱
	# 浪墙是打飞（launch fwd）：落定后 b 有起身保护 —— 多等一会儿，别让保护拖进下一步的漩涡
	{"name": "r_wall", "do": "skill", "slot": 3, "tide": 0, "tide_in": 0.4, "dist": 6.0, "expect": "hit", "u": 0.8, "disp": 3.0, "fx": [9, 15], "wait": 3.8},
	{"name": "r_vortex", "do": "skill", "slot": 3, "tide": 1, "tide_in": 0.4, "dist": 6.0, "expect": "hit", "u": 1.1, "lo": 0.45, "hi": 1.4, "fx": [10, 11], "wait": 2.6},
	# 漩涡拍子之间闪出圈：只吃头一拍
	{"name": "r_vortex_out", "do": "skill", "slot": 3, "tide": 1, "tide_in": 0.4, "dist": 7.0, "b": "blink", "b_at": 0.6, "expect": "any", "wait": 2.6},
	# 串联：落潮 E 拉过来 → 落潮 R 漩涡
	{"name": "e_r", "do": "seq", "seq": [["skill", 0], ["wait", 0.75], ["skill", 3]], "tide": 1, "tide_in": 0.2, "dist": 11.0, "expect": "hit", "u": 1.9, "lo": 0.4, "hi": 1.35, "wait": 2.6},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 9.0, "expect": "hit", "u": 1.3, "lo": 0.4, "hi": 1.4, "wait": 2.4},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 5.0, "expect": "hit", "u": 1.2, "lo": 0.2, "hi": 1.4, "wait": 2.6},
	# 沧海遗珠：碰到珠子才掉 —— a 进珠后朝 b 漂过去（a_steer：真人是摇杆 + 跳上浮；这里直接给水珠速度）。
	# 5.5 米外起手，躲开起手那圈水花（那一下在 b 开始量之前就到了，量不进来）
	{"name": "aw_q", "do": "seq", "aw": true, "seq": [["skill", 2], ["fn", "a_steer"]], "dist": 5.5, "expect": "hit", "u": 1.0, "lo": 0.4, "hi": 1.5, "wait": 1.5},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 9.0, "expect": "hit", "u": 2.55, "lo": 0.45, "hi": 1.6, "wait": 4.0, "fx": [13, 14]},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## 每一步开拍前：上一步的浪 / 珠 / 水珠收掉；潮相拨到这一步要的
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k) or not k.has_method("_clear_all"):
		return
	k.call("_clear_all")
	if s.has("tide"):
		k.call("set_tide", int(s["tide"]), float(s.get("tide_in", 0.6)))


## a 这边：b 蓄力重击打破水珠
static func a_check(_ctx: Dictionary, s: Dictionary, r: Dictionary) -> String:
	if str(s.get("name", "")) == "bubble_pop":
		var ks: Dictionary = r.get("kit_stat", {})
		if float(ks.get("pops", 0.0)) < 1.0:
			return "水珠没被重击打破（kit 计数 %s）" % str(ks)
	return ""


## a 这边（seq 里的 fn）：潮相拨到落潮还剩 0.4 秒 —— E 0.3 秒出浪时正在潮转窗口里（先拉后推）
static func a_turn(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k):
		k.call("set_tide", 1, 3.0 - 0.4)


## a 这边（seq 里的 fn）：珠中游朝 b 漂 3.2 秒（水平 5 米/秒，比 b 低就上浮）—— 等于真人推摇杆 + 按跳
static func a_steer(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	var p: Node3D = ctx.get("p")
	var pup: Node3D = ctx.get("pup")
	var hub: Node = ctx.get("hub")
	var t0 := Time.get_ticks_msec() + 800
	while Time.get_ticks_msec() < t0 and is_instance_valid(k) and (k.call("bubble_info") as Dictionary).is_empty():
		await hub.get_tree().process_frame      # 等 0.25 秒的入珠
	var t1 := Time.get_ticks_msec() + 3200
	while Time.get_ticks_msec() < t1 and is_instance_valid(k) and is_instance_valid(pup) and is_instance_valid(p):
		var bub: Dictionary = k.call("bubble_info")
		if bub.is_empty():
			break
		var to: Vector3 = (pup.call("center") as Vector3) - (p.call("center") as Vector3)
		var fl := Vector3(to.x, 0.0, to.z)
		bub["vel"] = fl.normalized() * 5.0 if fl.length() > 0.9 else Vector3.ZERO
		bub["kick"] = 0.12 if to.y > 0.3 else 0.0
		var fr: Variant = p.get("fruit")
		if fr is Node and bool((fr as Node).get("active")):
			(fr as Node).set("fruit_t", maxf(float((fr as Node).get("fruit_t")), 8.0))
		var air: Variant = p.get("air")
		if air is Node and float((air as Node).get("awake_t")) > 0.0:
			(air as Node).set("awake_t", maxf(float((air as Node).get("awake_t")), 10.0))
		await hub.get_tree().process_frame


## b 这边：漩涡拍子之间闪出圈 —— 只吃到头一拍（< 两拍）；护体挡浪 —— 几乎不掉
static func b_check(_ctx: Dictionary, s: Dictionary, r: Dictionary) -> String:
	match str(s.get("name", "")):
		"r_vortex_out":
			if float(r["units"]) > 0.2 * 1.3 * 2.0:
				return "闪出漩涡还掉了 %.2f 单位（应 ≤ 一拍 %.2f）" % [float(r["units"]), 0.2 * 1.3]
		"e_guard":
			if float(r["units"]) > 0.25:
				return "护体正面挡浪还掉了 %.2f 单位（应 ≤ 0.25）" % float(r["units"])
	return ""
