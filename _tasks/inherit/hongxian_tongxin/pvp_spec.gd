extends RefCounted
## 红线同心（hongxian_tongxin）的双开 PvP 实测剧本（2026-12-02，D 批实现会话写；字段见 _tasks/inherit/pvp/inh_pvp.gd 文件头）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py hongxian_tongxin [--only=e,yank,...] [--shots]
## 画面号偏移：0 吃 · 1 散 · 2 红线飞行 · 3 连上 / 断 · 4 心结 · 5 鹊桥 · 6 抡甩 · 7 回响 / 同伤的心形光 · 8 生死契
## 对照的「怎么破」：DESIGN 第三节 + 第十二节（护体挡住 = 没连上；15 米外侧闪躲；连上后连闪两次扯断；收线那 0.45 秒闪一下就绷断；
##   真人跑出 14.5 米 = 线自己断 + 抽一下 —— 0 伤害的拽人脉冲会让对面进硬直，所以真人不发）。
## shot_at：b 那端截图会卡住 b 的这一步循环（负载高时近 1 秒），要 b 在 0.45 秒以后出手的步把截图挪到出手之后，免得 b 的动作被拖晚。

const HeroFx := preload("res://scripts/hero_fx.gd")

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# E 牵丝红线：0.3 + 连上（第 17 位）
	#   （开头先等 0.4 秒再放：负载高时 b 那端这一步的起点比 a 晚，E 0.3 秒就到，掉血会落在 b 开始量之前 —— 下面几步同理）
	{"name": "e", "do": "seq", "seq": [["wait", 0.4], ["skill", 0]], "dist": 10.0, "expect": "hit", "u": 0.3, "lo": 0.5, "hi": 1.8, "fx": [2, 3], "form": true},
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 10.0, "b": "guard", "expect": "block", "u": 0.3},
	# 远处（20 米）：b 看到 a 甩手（木偶摆出 ht31_flick）0.15 秒后侧闪 —— 甩手 0.12 + 铃飞 0.36 秒、线只轻轻追 → 打空
	#   （12-03 改成看甩手：第一版看金铃飞行画面（出手 0.12 秒后才发），负载高时 b 闪的时候 a 这端的木偶还没动，铃已经到了）
	{"name": "e_blink_far", "do": "skill", "slot": 0, "dist": 20.0, "b": "fn", "b_fn": "b_react", "react_pose": "ht31_flick", "react": 0.15, "react_do": "blink",
		"expect": "miss", "wait": 2.0},
	# 近处（8 米）：看到金铃飞出来、人的反应 0.3 秒再闪 —— 铃 0.15 秒就到，来不及（设计「近了躲不开」）
	#   （12-03：第一版反应只给 0.15 秒 = 比铃飞得还快，b 的闪现无敌帧把 a 那端已经判中的伤害吃掉了：a 连上、b 只掉 0.13 —— 那是预判闪，不是看到才闪）
	{"name": "e_blink_near", "do": "seq", "seq": [["wait", 0.4], ["skill", 0]], "dist": 8.0, "b": "fn", "b_fn": "b_react", "react_fx": 2, "react": 0.3, "react_do": "blink",
		"expect": "hit", "u": 0.3, "lo": 0.5, "hi": 1.9, "wait": 2.0},
	# 拽线：连上后再按 E —— 拉近 min(6, 距离 − 2) 米 + 0.3（a 不动，看两人距离缩短；pre_wait 等上一步闪走的 b 停稳，不然 a 第二次贴位让 b 量的起点偏；
	#   开头先等 0.4 秒：b 那端这一步的起点比 a 晚时（负载高），E 那一下落在 b 开始量之前、只记到拽线那一下）
	{"name": "yank", "do": "seq", "seq": [["wait", 0.4], ["skill", 0], ["fn", "a_wait_link"], ["fn", "a_cd0"], ["skill", 0]], "dist": 12.0, "expect": "hit", "u": 0.6,
		"lo": 0.55, "hi": 1.6, "pull": true, "pull_m": 4.0, "wait": 2.0, "pre_wait": 0.6},
	# 串联：连上 → Z 同心结（他就在圈里 +0.15）
	{"name": "knot", "do": "seq", "seq": [["skill", 0], ["fn", "a_wait_link"], ["skill", 1]], "dist": 3.0, "expect": "hit", "u": 1.0, "lo": 0.55, "hi": 1.5,
		"fx": [3, 4], "wait": 2.0},
	# 串联：连上 → Q 鹊桥顺着线冲过去一脚
	{"name": "bridge", "do": "seq", "seq": [["skill", 0], ["fn", "a_wait_link"], ["skill", 2]], "dist": 12.0, "expect": "hit", "u": 0.85, "lo": 0.55, "hi": 1.5,
		"stun": 0.3, "fx": [5], "wait": 2.2},
	# 串联：连上 → R 红线劫（拽过来 → 甩出去）
	{"name": "fling", "do": "seq", "seq": [["skill", 0], ["fn", "a_wait_link"], ["skill", 3]], "dist": 9.0, "expect": "hit", "u": 1.2, "lo": 0.55, "hi": 1.5,
		"disp": 5.0, "pull": true, "pull_m": 4.0, "fx": [6], "wait": 2.6},
	# 破法：收线那 0.45 秒里闪一下 = 线绷断，只吃到 E 的 0.3
	#   （b 看到 a 摆出收线的姿势 ht31_reel 0.15 秒后闪 —— 收线 0.45 秒，反应得过来）
	{"name": "fling_blink", "do": "seq", "seq": [["skill", 0], ["fn", "a_wait_link"], ["skill", 3]], "dist": 9.0, "b": "fn", "b_fn": "b_react",
		"react_pose": "ht31_reel", "react": 0.15, "react_do": "blink", "expect": "hit", "u": 0.3, "lo": 0.5, "hi": 1.9, "wait": 2.4, "shot_at": 1.6},
	# 同伤：连上后 b 打 a —— a 挨的 20%（真人）同步到 b 身上（a 那边判 sync 计数）
	{"name": "sync", "do": "skill", "slot": 0, "dist": 4.0, "b": "attack", "b_at": 0.9, "b_secs": 1.6, "expect": "any", "fx": [7], "wait": 2.8, "shot_at": 1.9},
	# 真人跑出线长：线自己断 + 抽一下（不发 0 伤害拽人脉冲）
	#   （b 被线打中（连上）就往旁边跑）
	#   （a 这端等 5 秒：b 起步晚时跑出 14.5 米要 2.5 秒以上，12-03 总回归第一遍 a 这端 3.4 秒就收了账、抽那一下记到了窗口外）
	{"name": "run_out", "do": "seq", "seq": [["wait", 0.4], ["skill", 0]], "dist": 9.0, "b": "fn", "b_fn": "b_react", "react_hurt": true, "react": 0.1, "react_do": "move",
		"expect": "hit", "u": 0.4, "lo": 0.5, "hi": 2.0, "wait": 5.0, "shot_at": 2.6},
	# 连闪两次扯断（1.5 秒内）
	{"name": "double_blink", "do": "skill", "slot": 0, "dist": 6.0, "b": "fn", "b_fn": "b_react", "react_hurt": true, "react": 0.2, "react_do": "blink2",
		"expect": "any", "wait": 2.6, "shot_at": 1.9},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 10.0, "expect": "hit", "u": 0.3, "lo": 0.5, "hi": 1.8, "fx": [2, 3]},
	{"name": "aw_z", "do": "seq", "aw": true, "seq": [["skill", 0], ["fn", "a_wait_link"], ["skill", 1]], "dist": 8.0, "expect": "hit", "u": 0.8, "lo": 0.5, "hi": 1.6,
		"fx": [4], "wait": 2.0},
	{"name": "aw_q", "do": "seq", "aw": true, "seq": [["skill", 0], ["fn", "a_wait_link"], ["skill", 2]], "dist": 10.0, "expect": "hit", "u": 1.1, "lo": 0.5, "hi": 1.5,
		"fx": [5], "wait": 2.4},
	# 终结 生死同心：连上 → 结契 2.5 秒（b 打 a：50% 同步）→ 到时 1.8
	{"name": "fin", "do": "seq", "aw": true, "fin": true, "seq": [["skill", 0], ["fn", "a_wait_link"], ["skill", 3]], "dist": 8.0, "b": "attack", "b_at": 0.9,
		"b_secs": 1.0, "expect": "hit", "u": 2.1, "lo": 0.45, "hi": 1.8, "fx": [8], "wait": 4.0, "shot_at": 2.0},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	ctx["step"] = s
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("ht_reset"):
		k.call("ht_reset")
	if OS.has_environment("HT_TRACK"):
		_track(ctx, str(s.get("name", "")))


## 调试（HT_TRACK 环境变量开）：a 这边每 0.05 秒记一次对面木偶的位置 / 状态
static func _track(ctx: Dictionary, nm: String) -> void:
	var hub: Node = ctx["hub"]
	var p: Node3D = ctx["p"]
	var pup: Node3D = ctx.get("pup")
	var t0 := Time.get_ticks_msec()
	var nxt := 0
	while Time.get_ticks_msec() - t0 < 3500:
		await hub.get_tree().process_frame
		if Time.get_ticks_msec() - t0 < nxt or pup == null or not is_instance_valid(pup):
			continue
		nxt += 50
		var rg: Variant = pup.get("rig")
		print("[HTDBG] %d %s pup=%s me=%s d=%.2f st=%d pose=%s" % [Time.get_ticks_msec(), nm, str(pup.global_position.snapped(Vector3.ONE * 0.01)),
			str(p.global_position.snapped(Vector3.ONE * 0.01)), p.global_position.distance_to(pup.global_position), int(pup.get("st")),
			str((rg as Object).get("last_name")) if rg != null else "?"])


## a：等线真的连上（再等 E 收招）才按下一招 —— 像人一样看到连上了再接；定死 0.45 秒的话，负载高（7~10 帧/秒）时线还在飞，
## 第二下 E 又射了一根而不是拽线（PvP 实测）
static func a_wait_link(ctx: Dictionary) -> void:
	var hub: Node = ctx["hub"]
	var k: Node = ctx["kit"]
	var p: Node = ctx["p"]
	var inh: GDScript = load("res://_tasks/inherit/pvp/inh_pvp.gd")
	var aw := bool((ctx.get("step", {}) as Dictionary).get("aw", false))
	var t0 := Time.get_ticks_msec() * 0.001
	while Time.get_ticks_msec() * 0.001 - t0 < 1.5 and (k.call("linked") as Array).is_empty():
		inh.call("_a_keep", p, ctx["duel"], aw)
		await hub.get_tree().process_frame
	var t1 := Time.get_ticks_msec() * 0.001
	while Time.get_ticks_msec() * 0.001 - t1 < 0.6 and bool(k.call("_locked")):
		inh.call("_a_keep", p, ctx["duel"], aw)
		await hub.get_tree().process_frame


static func a_cd0(ctx: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k):
		for i in 4:
			(k.get("cds") as Array)[i] = 0.0
			(k.get("cds_aw") as Array)[i] = 0.0


static func _wait_s(hub: Node, sec: float) -> void:
	var t1 := Time.get_ticks_msec() * 0.001 + sec
	while Time.get_ticks_msec() * 0.001 < t1:
		await hub.get_tree().process_frame


static func _blink_side(ctx: Dictionary, side: String) -> bool:
	var p: Node = ctx["p"]
	var hub: Node = ctx["hub"]
	(load("res://_tasks/inherit/pvp/inh_pvp.gd") as GDScript).call("_b_face", hub, p, ctx["pup"])      # 先转过来面对 a：左右才是相对 a 的侧闪
	p.set("_blink_cd", 0.0)
	Input.action_press(side)
	var ok := bool(p.call("blink"))
	await _wait_s(hub, 0.3)
	Input.action_release(side)
	return ok


## b 照「看到了什么」出手（不按钟点：两端的步子起点差得开，负载高时差到 1 秒）：
##   react_fx = 收到 a 的这个画面号（偏移）· react_pose = a 的木偶刚摆出这个姿势 · react_hurt = 自己掉了血 —— 之后等 react 秒（人的反应），再 react_do：
##   blink 侧闪一次 · blink2 隔 0.5 秒左右各闪一次（1.5 秒内两次 = 扯断）· move 往左跑（这一步结束时剧本统一松键）
static func b_react(ctx: Dictionary) -> void:
	var hub: Node = ctx["hub"]
	var s: Dictionary = ctx.get("step", {})
	var pup: Node3D = ctx["pup"]
	var want_fx := 1930 + int(s.get("react_fx", -1000))
	var want_pose := str(s.get("react_pose", ""))
	var p: Node = ctx["p"]
	var hp0 := float((p.get("melee") as Object).get("hp"))
	var t_end := Time.get_ticks_msec() * 0.001 + 3.0
	var seen := false
	while Time.get_ticks_msec() * 0.001 < t_end:
		if s.has("react_fx") and HeroFx.recv_log.has(want_fx):
			seen = true
		# react_hurt：自己挨了这一下才动（连上 = 被线打中）。别用连上的画面号 3：断线也发它，上一步收尾的断线晚到会被当成「连上了」（12-03 实测 b 一开步就跑、线打空）
		if bool(s.get("react_hurt", false)) and float((p.get("melee") as Object).get("hp")) < hp0 - 0.01:
			seen = true
		if want_pose != "" and is_instance_valid(pup):
			var rg: Variant = pup.get("rig")
			# 刚摆出来的才算（rig 上这个姿势放了 < 0.6 秒）：上一步结束时木偶常停在同一个姿势上（fling → fling_blink 都是 ht31_reel），不然一开步就「看到」了
			if rg != null and str((rg as Object).get("last_name")).contains(want_pose) and float((rg as Object).call("time")) < 0.6:
				seen = true
		if seen:
			break
		await hub.get_tree().process_frame
	ctx["react_seen"] = seen
	await _wait_s(hub, float(s.get("react", 0.15)))
	match str(s.get("react_do", "blink")):
		"blink":
			ctx["react_ok"] = await _blink_side(ctx, "move_left")
		"blink2":
			var a := await _blink_side(ctx, "move_left")
			await _wait_s(hub, 0.2)
			var b := await _blink_side(ctx, "move_right")
			ctx["react_ok"] = a and b
		"move":
			(load("res://_tasks/inherit/pvp/inh_pvp.gd") as GDScript).call("_b_face", hub, ctx["p"], pup)
			Input.action_press("move_left")
			ctx["react_ok"] = true


static func b_check(ctx: Dictionary, s: Dictionary, _r: Dictionary) -> String:
	if str(s.get("b_fn", "")) == "b_react":
		if not bool(ctx.get("react_seen", false)):
			return "b 没看到该反应的东西（画面 %s / 姿势 %s / 挨打 %s）" % [str(s.get("react_fx", "-")), str(s.get("react_pose", "-")), str(s.get("react_hurt", false))]
		if not bool(ctx.get("react_ok", false)):
			return "b 的反应动作没做成（闪现没出去）"
	return ""


static func a_check(_ctx: Dictionary, s: Dictionary, ar: Dictionary) -> String:
	var ks: Dictionary = ar.get("kit_stat", {})
	match str(s.get("name", "")):
		"e", "aw_e":
			if int(ks.get("link", 0)) < 1:
				return "没连上：%s" % str(ks)
		"e_guard":
			if int(ks.get("link", 0)) > 0:
				return "护体挡住了还连上了：%s" % str(ks)
		"e_blink_far":
			if int(ks.get("link", 0)) > 0:
				return "远处侧闪了还连上了：%s" % str(ks)
		"yank":
			if int(ks.get("yank", 0)) < 1:
				return "没拽线：%s" % str(ks)
		"knot":
			if int(ks.get("knot_bonus", 0)) < 1:
				return "同心加成没触发：%s" % str(ks)
		"fling":
			if int(ks.get("fling", 0)) < 1:
				return "没甩出去：%s" % str(ks)
		"fling_blink":
			if int(ks.get("reel_snap", 0)) < 1 or int(ks.get("fling", 0)) > 0:
				return "收线时闪了线没绷断：%s" % str(ks)
		"sync":
			if int(ks.get("sync", 0)) < 1:
				return "b 打 a 没同伤：%s" % str(ks)
		"run_out":
			if int(ks.get("unlink_far", 0)) < 1 or int(ks.get("whip", 0)) < 1:
				return "跑出线长没断线 + 抽一下：%s" % str(ks)
		"double_blink":
			if int(ks.get("unlink_blink", 0)) < 1:
				return "连闪两次没扯断：%s" % str(ks)
		"fin":
			if int(ks.get("pact", 0)) < 1:
				return "没结契：%s" % str(ks)
	return ""
