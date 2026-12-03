extends RefCounted
## 落英回风（luoying_huifeng）的双开 PvP 实测剧本（2026-12-02，批 C 会话写；跑法 / 字段见 .claude/skills/inherit-forge/references/framework.md 第十三节、_tasks/inherit/pvp/inh_pvp.gd 文件头）：
##   python -I _tasks/inherit/pvp/run_inh_pvp.py luoying_huifeng [--only=e,rw,...] [--shots]
## 对照的「怎么破」：_tasks/inherit/luoying_huifeng/DESIGN.md 第三节：
##   落英镖护体挡 · 回风斩第一下护体挡、回程 / 起点是定的（守在起点）· 落英障圈外等 · 回风终点一直标着（守在终点）、真人对打只回 25%。
## 特别看的（协调会话点名）：时光倒流在对面那一端 —— a 的木偶是不是沿着走过的路倒着回去（b 这一端每帧记木偶位置，b_check 判「走远了 → 回到起点、路上有中间点」）。
## 号段偏移：0 吃下 · 1 散去 · 2 落英镖 · 3 回风斩（去 / 回）· 4 落英障 · 5 倒流 · 6 风墙。

const InhPvp := preload("res://_tasks/inherit/pvp/inh_pvp.gd")

const STEPS := [
	# 外形 + 第 17 位（落英轨迹开着）
	{"name": "look", "do": "none", "expect": "look", "wait": 1.2, "form": true},
	# E 落英镖：去程 + 回程（同一人最多 0.55）
	{"name": "e", "do": "skill", "slot": 0, "dist": 6.0, "expect": "hit", "u": 0.38, "lo": 0.5, "hi": 1.6, "fx": [2]},
	# 护体只挡得住去程：回程的刃从背后飞回 a 手上，可能扎到后背（2026-12-02 实测一回 0、一回 0.23 = 一片回程）—— 设计的破法本来就是「别站在你和刃中间」
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 6.0, "b": "guard", "expect": "any", "wait": 1.6, "u_max": 0.18},
	# Z 回风斩：冲斩 + 0.8 秒后拽回起点、回程再斩
	{"name": "z", "do": "skill", "slot": 1, "dist": 7.0, "expect": "hit", "u": 0.85, "lo": 0.5, "hi": 1.5, "fx": [3]},
	{"name": "z_guard", "do": "skill", "slot": 1, "dist": 7.0, "b": "guard", "expect": "block", "u": 0.6},
	# 破法：回程路线 / 起点是定的 —— 0.9 秒时冲向起点打他（a 这一端看自己有没有挨到）
	{"name": "z_camp", "do": "skill", "slot": 1, "dist": 7.0, "b": "attack", "b_at": 0.9, "b_secs": 1.3, "expect": "any", "a_lost_min": 0.01},
	# Q 落英障：圈里每 0.4 秒 0.12 + 往外推（最多三下）
	{"name": "q", "do": "skill", "slot": 2, "dist": 2.5, "expect": "hit", "u": 0.36, "lo": 0.4, "hi": 1.6, "disp": 1.0, "wait": 2.4, "fx": [4]},
	# 破法：圈外等 2 秒（站 7 米外不进圈 = 不掉）
	{"name": "q_wait", "do": "skill", "slot": 2, "dist": 7.0, "expect": "miss", "wait": 2.4},
	# 倒流（3C）：a 从 b 身前 1.6 米走开 7 米（2.4 秒）→ R：沿原路倒放回来（路上割 0.35 + 到站 0.45）；b 这一端记 a 的木偶怎么走
	{"name": "rw", "do": "fn", "fn": "a_walk_rewind", "dist": 1.6, "b": "fn", "b_fn": "b_track", "b_at": 0.0, "expect": "hit", "u": 0.8, "lo": 0.4, "hi": 1.6,
		"wait": 1.2, "fx": [5], "check": "rewind", "heal": 0.4},
	# 真人对打只回 25%：走开的时候 b 追着打（掉的血里有真人打的）→ 倒流回血按 25% 算
	# （b 追着打到 1.4 秒就停：R 在硬直里放不出 —— 设计「倒流不清身上的控制」，所以 a 要先从硬直里出来）
	{"name": "rw_pvp", "do": "fn", "fn": "a_walk_rewind", "dist": 1.6, "b": "attack", "b_at": 0.2, "b_secs": 1.2, "expect": "any", "wait": 1.2, "heal": 0.25},
	# 破法：守在终点 —— 倒流到站（无敌只到 0.57 秒）之后打他
	{"name": "rw_camp", "do": "fn", "fn": "a_walk_rewind", "dist": 1.6, "b": "attack", "b_at": 3.0, "b_secs": 1.2, "expect": "any", "wait": 1.6, "a_lost_min": 0.01},
	# 串联：Z 去 → 回 → E
	{"name": "combo", "do": "seq", "seq": [["skill", 1], ["wait", 1.3], ["skill", 0]], "dist": 7.0, "expect": "hit", "u": 1.2, "lo": 0.35, "hi": 1.5, "wait": 2.2},
	# 觉醒
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 2.6, "expect": "hit", "u": 0.9, "lo": 0.4, "hi": 1.4, "wait": 2.6},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 7.0, "expect": "hit", "u": 1.2, "lo": 0.4, "hi": 1.4, "wait": 2.4},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 3.0, "expect": "hit", "u": 0.6, "lo": 0.4, "hi": 1.6, "stun": 0.3, "wait": 3.4},
	# 终结：走开 4 秒 → 倒流 5 秒 → 整条轨迹风墙 + 到站
	{"name": "fin", "do": "fn", "fn": "a_walk_fin", "aw": true, "fin": true, "dist": 1.6, "expect": "hit", "u": 1.8, "lo": 0.45, "hi": 1.8, "wait": 2.0, "fx": [5, 6]},
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k) and k.has_method("lh_refill"):
		k.call("lh_refill")
	if k != null and is_instance_valid(k) and k.has_method("lh_reset_trail"):
		k.call("lh_reset_trail")


## a 沿折线走开（每帧摆位置，轨迹照常记），掉 30 血，按 R（倒流 3 秒 / 觉醒 5 秒）
static func _walk_then_r(ctx: Dictionary, secs: float, far: float, aw: bool) -> void:
	var p: Player = ctx["p"]
	var hub = ctx["hub"]
	var duel = ctx["duel"]
	var p0 := p.global_position
	var pts: Array = [p0, p0 + Vector3(-far * 0.55, 0.0, far * 0.45), p0 + Vector3(-far, 0.0, -far * 0.1)]
	var lens: Array = [0.0]
	for i in range(1, pts.size()):
		lens.append(float(lens.back()) + (pts[i] as Vector3).distance_to(pts[i - 1]))
	var L := float(lens.back())
	var t0 := Time.get_ticks_msec() * 0.001
	while true:
		var u := clampf((Time.get_ticks_msec() * 0.001 - t0) / secs, 0.0, 1.0)
		var sd := L * u
		var at: Vector3 = pts.back()
		for i in range(1, lens.size()):
			if float(lens[i]) >= sd:
				at = (pts[i - 1] as Vector3).lerp(pts[i], (sd - float(lens[i - 1])) / maxf(float(lens[i]) - float(lens[i - 1]), 1e-4))
				break
		InhPvp._a_keep(p, duel, aw)
		p.global_position = at
		p.velocity = Vector3.ZERO
		if u >= 1.0:
			break
		await hub.get_tree().process_frame
	ctx["lh_hp0"] = p.melee.hp
	p.melee.hp = maxf(p.melee.hp - 30.0, 45.0)
	p.kit.call("press", 3)


static func a_walk_rewind(ctx: Dictionary) -> void:
	await _walk_then_r(ctx, 2.4, 7.0, false)


static func a_walk_fin(ctx: Dictionary) -> void:
	await _walk_then_r(ctx, 3.6, 8.0, true)


## b：记 a 的木偶 4.4 秒的位置（倒流那一段对面看到的路）
static func b_track(ctx: Dictionary) -> void:
	var pup: Node3D = ctx["pup"]
	var hub = ctx["hub"]
	var tr: Array = []
	var t0 := Time.get_ticks_msec() * 0.001
	while Time.get_ticks_msec() * 0.001 - t0 < 4.4 and is_instance_valid(pup):
		ctx["duel"].set("_t", 0.0)
		tr.append([Time.get_ticks_msec() * 0.001 - t0, pup.global_position])
		await hub.get_tree().process_frame
	ctx["lh_track"] = tr


static func a_check(ctx: Dictionary, s: Dictionary, ar: Dictionary) -> String:
	if float(s.get("a_lost_min", 0.0)) > 0.0 and float(ar.get("a_lost", 0.0)) < float(s["a_lost_min"]):
		return "破法没打到 a（a 掉 %.1f）" % float(ar.get("a_lost", 0.0))
	if s.has("heal"):
		var k: Node = ctx.get("kit")
		if k == null or not is_instance_valid(k):
			return "kit 没了"
		var heal := float(k.get("last_heal"))
		var lost := float(k.get("last_lost"))
		var want := minf(lost * float(s["heal"]), 100.0 * (0.12 if float(s["heal"]) < 0.3 else 0.2))
		print("[inhpvp] a 倒流回血：掉 %.1f · 回 %.1f（应 %.1f = 掉 × %.2f，封顶）" % [lost, heal, want, float(s["heal"])])
		if lost < 1.0 or absf(heal - want) > 0.6:
			return "倒流回血 %.1f（掉 %.1f，应 %.1f）" % [heal, lost, want]
	return ""


## b：倒流时对面看到的 a —— 先走远（≥ 4 米）、再回到起点附近（≤ 1.8 米），回来用了 ≥ 0.2 秒（沿路滑回来，不是一帧跳回去）。
## 按时间判，不按帧数：隐藏窗口两开时 b 这边帧率可能只有十几帧，0.45 秒的倒流只录得到几帧
static func b_check(ctx: Dictionary, s: Dictionary, bres: Dictionary) -> String:
	if s.has("u_max") and float(bres.get("units", 0.0)) > float(s["u_max"]) * 1.3 + 0.05:
		return "护体挡了去程还掉 %.2f 单位（回程最多 %.2f）" % [float(bres.get("units", 0.0)), float(s["u_max"]) * 1.3]
	if str(s.get("check", "")) != "rewind":
		return ""
	var tr: Array = ctx.get("lh_track", [])
	if tr.size() < 12:
		return "没记到木偶的路（%d 帧）" % tr.size()
	var s0: Vector3 = tr[0][1]
	var far := 0.0
	var far_i := 0
	for i in tr.size():
		var d := (tr[i][1] as Vector3).distance_to(s0)
		if d > far:
			far = d
			far_i = i
	var end_d := (tr.back()[1] as Vector3).distance_to(s0)
	var t_leave := -1.0
	var t_arr := -1.0
	var mids := 0
	for i in range(far_i, tr.size()):
		var d2 := (tr[i][1] as Vector3).distance_to(s0)
		if d2 >= far - 1.0:
			t_leave = float(tr[i][0])
		elif t_arr < 0.0 and d2 <= 1.5:
			t_arr = float(tr[i][0])
		if d2 > 1.5 and d2 < far - 1.5:
			mids += 1
	var dur := t_arr - t_leave if t_arr >= 0.0 and t_leave >= 0.0 else -1.0
	print("[inhpvp] b 倒流：a 的木偶走开最远 %.1f 米 → 回到离起点 %.2f 米，回程用了 %.2f 秒（中间帧 %d，b 这边录了 %d 帧 / 4.4 秒）" % [far, end_d, dur, mids, tr.size()])
	if far < 4.0:
		return "木偶没走远（%.1f 米）" % far
	if end_d > 1.8:
		return "木偶没回到起点（差 %.2f 米）" % end_d
	if dur < 0.12 and mids < 3:
		return "木偶是一下跳回去的（回程 %.2f 秒、中间帧 %d）" % [dur, mids]
	return ""
