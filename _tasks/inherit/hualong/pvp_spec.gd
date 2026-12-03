extends RefCounted
## 化龙（hualong，神阶 · 兽）的双开 PvP 实测剧本（2026-12-02，凡阶会话写；工具 _tasks/inherit/pvp/inh_pvp.gd，说明 framework.md 第十三节）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py hualong [--only=look,e,...] [--shots]
## 化龙是老传承：联机画面号段是自己的 100 ~ 129（kit_dragon.FX_*、驭龙 dragon_rider 120 ~ 127），不在名录号段（1270~）里 ——
## 所以这里不用步里的 "fx"（工具按名录号段过滤），改用 "dfx"（绝对号）在 b_check 里直接查 HeroFx.recv_log；
## 驭龙 / 神龙的状态位（128 神龙 · 第 15 位驭龙 · 第 16 位缩回）也在 b_check 里按 "bits_need" 查。
## u = 设计单位（kit_dragon / dragon_rider / dragon_summon 里的常量；b 那边按 PvP 熟练封顶 × 觉醒 1.3 折算）。
## 对照的「怎么破」（memory fruit-dragon + _tasks/fruit/DESIGN2/3）：龙息 = 护体挡 / 横移出火流（a 不转向时）；龙爪 = 护体挡（真人对打起手预告）；
## 摆尾 = 离开 7.8 米 / 高飞；召龙飞龙 = 能打散；驭龙神龙降世吞咬 = 冲刺 0.5 秒里侧闪 / 闪现（GULP_TURN 3.2 弧度 / 秒「侧闪 / 闪现还躲得开」）。

const HeroFx := preload("res://scripts/hero_fx.gd")
const INH_PVP := "res://_tasks/inherit/pvp/inh_pvp.gd"
const RIDE_BIT := 1 << 15
const SHRINK_BIT := 1 << 16

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.2},
	# ---- E 龙息：按住喷（3 秒火量、合计最多 1.5）----
	{"name": "e", "do": "skill", "slot": 0, "hold": 3.0, "dist": 7.0, "expect": "hit", "u": 1.5, "lo": 0.3, "hi": 1.5, "wait": 3.4,
		"dfx": [110, 111, 112]},
	# 同一高度悬空、12 米外（12-02 实测 6 / 6 打空 → 12-03 吸附对悬空的人瞄身子）
	{"name": "e_air12", "do": "skill", "slot": 0, "hold": 3.0, "dist": 12.0, "expect": "hit", "u": 1.5, "lo": 0.3, "hi": 1.5, "wait": 3.4},
	# 走得出火（12-03：对真人只有第一跳硬直、之后 chip）：第一跳之后 b 横移 —— 比站着挨（e_air12）少
	{"name": "e_walkout", "do": "skill", "slot": 0, "hold": 3.0, "dist": 12.0, "b": "move", "b_at": 0.75, "expect": "hit", "wait": 3.4,
		"less_than": "e_air12"},
	# 同样 12 米：他在地上 / 我比他高 3 米 —— 都中
	{"name": "e_ground", "do": "skill", "slot": 0, "hold": 3.0, "dist": 12.0, "b_h": 0.6, "expect": "hit", "u": 1.5, "lo": 0.3, "hi": 1.5, "wait": 3.4},
	{"name": "e_above", "do": "skill", "slot": 0, "hold": 3.0, "dist": 12.0, "a_dy": 3.0, "expect": "hit", "u": 1.5, "lo": 0.3, "hi": 1.5, "wait": 3.4},
	# 护体：龙息是远程（ranged、不重），护体正面一拨就崩飞（air_swat，花灵力）—— 工具只数 air_guard / air_vanish，这里自己数 air_swat
	{"name": "e_guard", "do": "skill", "slot": 0, "hold": 2.0, "dist": 12.0, "b_h": 0.6, "b": "guard", "expect": "miss", "swat_need": true, "wait": 2.6},
	# 喷火可操控：a 朝偏开 b 35° 的方向开喷（吸附只管 ±8°），b 站着 —— 不转 = 一直喷在旁边；用技能摇杆往他那边拖（±75°、120° / 秒）= 扫过去烧上
	# （第三轮先试了「b 横移、a 追」：龙息一烧上每 0.2 秒一跳、每跳硬直 0.5 秒，b 根本走不掉，转不转都一样 1.43 —— 量不出操控，改成这样）
	{"name": "e_fixed", "do": "fn", "fn": "a_breath_fixed", "dist": 12.0, "b_h": 0.6, "expect": "miss", "wait": 0.6},
	{"name": "e_steer", "do": "fn", "fn": "a_breath_track", "dist": 12.0, "b_h": 0.6, "expect": "hit", "u": 1.5, "lo": 0.2, "hi": 1.5,
		"wait": 0.6, "more_than": "e_fixed"},
	# ---- Z 龙爪：瞬身突进 12 米，三道爪痕（0.6）+ 上撩掀飞（0.7）----
	{"name": "z", "do": "skill", "slot": 1, "dist": 9.0, "expect": "hit", "u": 1.3, "stun": 0.5, "dfx": [103]},
	{"name": "z_guard", "do": "skill", "slot": 1, "dist": 9.0, "b": "guard", "expect": "block", "u": 1.3},
	{"name": "z_blink", "do": "skill", "slot": 1, "dist": 9.0, "b": "blink", "b_at": 0.03, "expect": "any"},
	# ---- Q 神龙摆尾：原地一圈（判定 7.8 米，1.0），把人扫开 ----
	{"name": "q", "do": "skill", "slot": 2, "dist": 4.5, "expect": "hit", "u": 1.0, "stun": 0.3, "dfx": [104]},
	{"name": "q_out", "do": "skill", "slot": 2, "dist": 11.0, "expect": "miss"},
	{"name": "q_high", "do": "skill", "slot": 2, "dist": 3.0, "b_h": 12.0, "a_dy": -9.0, "expect": "miss"},
	# ---- R 召龙：灵体飞龙自己找人打（整段 1.6，满级持续 14.7 秒，每 1.2~1.8 秒一下）—— 量 5 秒里挨了多少 ----
	# 飞龙自己找人打：整段 1.6 摊在满级 14.7 秒里，6 秒窗口里五轮量到 0.10 / 0.30 / 0.40 / 0.60 单位（第一下 2~4 秒）—— 只判「打到了」，单位看报告
	{"name": "r", "do": "skill", "slot": 3, "dist": 9.0, "expect": "hit", "wait": 6.0},
	# ---- 串联：龙息烧住 → 龙爪突进掀飞收尾（12-02 测的 Z → Q → E 接不上：Z 把人掀飞 23~41 米。龙爪手感不改，设计说明改成「先烧再爪」）----
	{"name": "combo", "do": "seq", "seq": [["skill", 0, 1.2], ["wait", 0.15], ["skill", 1]],
		"dist": 9.0, "expect": "hit", "u": 2.0, "lo": 0.45, "hi": 1.4, "wait": 2.4},
	# ---- 觉醒 = 驭龙（22 米金赤神龙）：状态位 / 攻键三段 / 四招从龙身放 ----
	{"name": "ride_look", "do": "none", "aw": true, "dist": 14.0, "expect": "any", "wait": 1.4, "bits_need": [128, RIDE_BIT], "dfx": [120]},
	{"name": "ride_m1", "do": "m1", "n": 3, "gap": 0.75, "aw": true, "dist": 6.0, "expect": "hit", "u": 2.8, "lo": 0.2, "hi": 1.4, "wait": 2.0},
	# 焚天从龙嘴喷：同样站位两轮 2.64 / 0.81 单位（龙头朝向 / 龙嘴高度每回不一样），下限放宽到 0.15、报告里写散布
	{"name": "aw_e", "do": "skill", "slot": 0, "hold": 3.0, "aw": true, "dist": 10.0, "expect": "hit", "u": 2.4, "lo": 0.15, "hi": 1.5, "wait": 3.6},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 9.0, "expect": "hit", "u": 2.4, "lo": 0.35, "hi": 1.4, "wait": 2.6},
	# 驭龙的龙卷圆心在龙身 35% 处（dragon_rider._cast_tail：_body(0.35)，龙头后约 7.7 米）：贴着龙头 2 米中
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 2.0, "expect": "hit", "u": 2.0, "lo": 0.35, "hi": 1.4, "wait": 2.8, "dfx": [107]},
	# 龙头前 8 米（12-02 实测 5 / 5 打空：圆心在龙身 35% 处 → 12-03 改到龙嘴前方 3 米）
	{"name": "aw_q_far", "do": "skill", "slot": 2, "aw": true, "dist": 8.0, "expect": "hit", "u": 2.0, "lo": 0.35, "hi": 1.4, "wait": 2.8},
	# 驭龙时 b 打 a：只有龙头受击、伤害减半、不硬直（a_check 看 a 掉没掉血、还在不在驭龙）
	{"name": "ride_hit", "do": "none", "aw": true, "dist": 3.0, "b": "attack", "b_at": 0.1, "b_secs": 2.0, "expect": "any", "wait": 2.4},
	# 觉醒到时：龙盘着缩回人形（第 16 位）
	{"name": "ride_off", "do": "fn", "fn": "a_ride_off", "aw": true, "dist": 14.0, "expect": "any", "wait": 0.6, "bits_need": [SHRINK_BIT], "dfx": [121]},
	# ---- 终结：驭龙神龙降世（锁 ±60° / 40 米内的敌方玩家 → 0.5 秒冲过去 → 4 米内咬中 → 叼起拔高甩两下砸地）----
	# 破法：冲刺里侧闪（扑空不结束、R 冷却 4 秒）。12-02 实测 0.15 秒闪 6 回只躲开 4 回（一路追着他）→ 12-03 落点在按下那一刻定死
	{"name": "fin_dodge", "do": "skill", "slot": 3, "aw": true, "dist": 14.0, "b": "blink", "b_at": 0.15, "expect": "miss", "wait": 2.4},
	# 叼住连续动不了 ≤ 4.6 秒（12-02 实测最长 5.66：攻方掉帧把叼着那段按真实时间拉长 → 12-03 咬中 2.4 秒还没砸就马上砸）
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 14.0, "expect": "hit", "u": 3.0, "lo": 0.4, "hi": 1.6, "wait": 5.0,
		"bits_need": [128], "dfx": [126], "run_max_le": 4.6},
	# ---- 无限控：9 秒里 M1 连按 + 四招冷却一好就放（含召龙飞龙一直在旁边打）----
	{"name": "lock", "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001


static func _rider(p: Node) -> Node:
	var r := p.get_node_or_null("DragonRider")
	return r if r != null and is_instance_valid(r) else null


static func _keep(ctx: Dictionary, aw: bool) -> void:
	(load(INH_PVP) as GDScript).call("_a_keep", ctx["p"], ctx["duel"], aw)


## a 每步开拍前：上一步召出的飞龙收掉（不然它接着打 b，下一步量的数不准）、龙息能量回满；觉醒步等驭龙真的进了 RIDE
static func a_prep(ctx: Dictionary, s: Dictionary) -> void:
	var p: Node = ctx["p"]
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k):
		if k.has_method("summon_node"):
			var sn: Variant = k.call("summon_node")
			if sn != null and is_instance_valid(sn) and (sn as Object).has_method("dismiss"):
				(sn as Object).call("dismiss")
		if k.has_method("breath_refill"):
			k.call("breath_refill")
	var hub: Node = ctx["hub"]
	# b 的木偶先落定在 b 这一步的家里（上一步把他打飞 30 米时，木偶的位置要晚半秒多才同步回来 —— 第一轮 q 就是按旧位置站的、扫了个空）
	var pup: Node3D = ctx["pup"]
	var c: Vector3 = (load("res://scripts/hub_arena.gd") as GDScript).call("center", 0) + Vector3(6.0, 0.0, 0.0)
	var home := Vector3(c.x, HeroFx.floor_y(p, c) + float(s.get("b_h", 3.0)), c.z)
	var th := _now()
	while _now() - th < 4.0 and is_instance_valid(pup) and pup.global_position.distance_to(home) > 1.2:
		_keep(ctx, bool(s.get("aw", false)))
		await hub.get_tree().process_frame
	ctx["home_wait"] = snappedf(_now() - th, 0.01)
	ctx["home_off"] = snappedf(pup.global_position.distance_to(home), 0.1) if is_instance_valid(pup) else -1.0
	# 飞龙散干净（dismiss 后飞回来化进龙魂）
	var t0 := _now()
	while _now() - t0 < 2.5:
		var sn2: Variant = k.call("summon_node") if k != null and is_instance_valid(k) and k.has_method("summon_node") else null
		if sn2 == null or not is_instance_valid(sn2):
			break
		_keep(ctx, bool(s.get("aw", false)))
		await hub.get_tree().process_frame
	if bool(s.get("aw", false)):
		var t1 := _now()
		var tries := 0
		while _now() - t1 < 9.0:
			var r := _rider(p)
			if r != null and int(r.get("ph")) == 2:
				break
			# 终结收掉化龙后马上重吃 + 觉醒，有一回 6 秒里驭龙没起来（没有 DragonRider）：3 秒没起来就把觉醒收掉重开一次
			if r == null and tries == 0 and _now() - t1 > 3.0:
				tries = 1
				var air: Node = p.get("air")
				air.set("awake_t", 0.001)
				var tw := _now() + 0.6
				while _now() < tw:
					_keep(ctx, false)
					await hub.get_tree().process_frame
				air.set("awaken", 100.0)
				air.call("press_awaken")
				print("[inhpvp] a 驭龙 3 秒没起来：重开觉醒")
			_keep(ctx, true)
			await hub.get_tree().process_frame
		ctx["ride_retry"] = tries
		var r2 := _rider(p)
		ctx["ride_ph"] = int(r2.get("ph")) if r2 != null else -1
		ctx["ride_wait"] = snappedf(_now() - t1, 0.01)


## 龙息不转：按住 2.6 秒，技能摇杆一直回中（火流钉在出手方向）
static func a_breath_fixed(ctx: Dictionary) -> void:
	await _breath(ctx, false)


## 龙息追着转：按住 2.6 秒，技能摇杆按 b 的木偶偏了多少往那边拖（触屏的玩法；±75°、120° / 秒由 kit 限）
static func a_breath_track(ctx: Dictionary) -> void:
	await _breath(ctx, true)


static func _breath(ctx: Dictionary, track: bool) -> void:
	var hub: Node = ctx["hub"]
	var p: Node3D = ctx["p"]
	var pup: Node3D = ctx["pup"]
	var k: Node = p.get("kit")
	# 朝偏开 b 35° 的方向出手（龙息不锁目标：kit_move 拿镜头朝向当出手方向）
	var d0 := pup.global_position - p.global_position
	var off := atan2(-d0.x, -d0.z) + deg_to_rad(35.0)
	p.get("air").set("target", null)
	hub.get("cam").call("snap", off, -0.12, float(hub.get("cam").get("zoom")))
	p.call("face_now", off)
	p.get("air").set("face_yaw", off)
	p.get("air").set("has_face", true)
	await hub.get_tree().process_frame
	k.call("press", 0)
	var t1 := _now() + 2.6
	var max_off := 0.0
	while _now() < t1:
		_keep(ctx, false)
		var x := 0.0
		var br: Variant = k.get("_br")
		if track and br is Dictionary and not (br as Dictionary).is_empty() and is_instance_valid(pup):
			var d := pup.global_position - p.global_position
			var want := atan2(-d.x, -d.z)
			var base := float((br as Dictionary)["base"])
			var sm := maxf(float((br as Dictionary)["steer_max"]), 0.01)
			x = clampf(-wrapf(want - base, -PI, PI) / sm, -1.0, 1.0)
			max_off = maxf(max_off, absf(wrapf(float((br as Dictionary)["yaw"]) - base, -PI, PI)))
		k.call("steer_input", 0, x)
		await hub.get_tree().process_frame
	k.call("release", 0)
	ctx["steer_deg"] = snappedf(rad_to_deg(max_off), 0.1)
	print("[inhpvp] a 龙息%s：火流最多偏离出手方向 %.1f°" % ["追转" if track else "不转", rad_to_deg(max_off)])


## 觉醒到时：觉醒收掉 → 驭龙盘着缩回人形（等 1.4 秒，看缩回的状态位）
static func a_ride_off(ctx: Dictionary) -> void:
	var hub: Node = ctx["hub"]
	var p: Node = ctx["p"]
	p.get("air").set("awake_t", 0.001)
	var t1 := _now() + 1.4
	while _now() < t1:
		_keep(ctx, false)
		await hub.get_tree().process_frame


## a 这边多判：驭龙步确实在驭龙；ride_hit 时龙头挨得到、挨了也还在驭龙
static func a_check(ctx: Dictionary, s: Dictionary, a_res: Dictionary) -> String:
	var nm := str(s.get("name", ""))
	var p: Node = ctx["p"]
	if bool(s.get("aw", false)) and nm != "ride_off" and int(ctx.get("ride_ph", -1)) != 2:
		return "开拍前驭龙没进 RIDE（ph=%d，等了 %s 秒）" % [int(ctx.get("ride_ph", -1)), str(ctx.get("ride_wait", "-"))]
	if nm == "ride_hit":
		var r := _rider(p)
		var still := r != null and int(r.get("ph")) == 2
		print("[inhpvp] a 驭龙挨打：a 掉 %.1f 点 · 还在驭龙 %s · air 状态 %d" % [float(a_res.get("a_lost", 0.0)), str(still), int(p.get("air").get("state"))])
		if not still:
			return "驭龙被打断了"
	if nm == "fin_dodge":
		var r3 := _rider(p)
		var gs: Variant = r3.get("gulp_stat") if r3 != null else null
		print("[inhpvp] a 吞咬破法：gulp_stat %s · 传承中 %s（%s）" % [str(gs), str(a_res.get("fruit")), str(a_res.get("last_end"))])
	if nm == "r":
		var k: Node = ctx.get("kit")
		var sn: Variant = k.call("summon_node") if k != null and is_instance_valid(k) and k.has_method("summon_node") else null
		print("[inhpvp] a 召龙飞龙：在场 %s · stat %s" % [str(sn != null), str((sn as Object).get("stat")) if sn != null else "-"])
	print("[inhpvp] a %s 开拍前等 b 落定 %s 秒（离家 %s 米）" % [nm, str(ctx.get("home_wait", "-")), str(ctx.get("home_off", "-"))])
	if nm == "e_fixed" or nm == "e_steer":
		print("[inhpvp] a %s：火流最多偏 %s°" % [nm, str(ctx.get("steer_deg", "-"))])
	return ""


## b 这边多判：化龙自己的画面号（绝对号）、驭龙 / 神龙 / 缩回的状态位；e_steer 要比 e_fixed 多挨
static func b_check(ctx: Dictionary, s: Dictionary, bres: Dictionary) -> String:
	var why: Array = []
	# 护体拨开远程（air_swat）自己数：第一次进来时挂上，之后每步看增量
	var cnt: Dictionary = ctx.get("_swat", {"n": 0})
	if not ctx.has("_swat"):
		ctx["_swat"] = cnt
		var pl: Node = ctx["p"]
		pl.get("melee").combat_event.connect(func(k: String, _i: Dictionary) -> void:
			if k == "air_swat":
				cnt["n"] = int(cnt["n"]) + 1)
	var swat_d := int(cnt["n"]) - int(ctx.get("_swat_last", 0))
	ctx["_swat_last"] = int(cnt["n"])
	if bool(s.get("swat_need", false)) and swat_d < 1:
		why.append("护体没拨开龙息（air_swat %d）" % swat_d)
	var got: Array = []
	for kk: Variant in HeroFx.recv_log.keys():
		if int(kk) >= 100 and int(kk) <= 129:
			got.append(int(kk))
	got.sort()
	var bits := int(bres.get("bits", 0))
	var nm := str(s.get("name", ""))
	for want: int in s.get("dfx", []):
		if not got.has(want):
			why.append("没收到化龙画面 %d" % want)
	for bn: int in s.get("bits_need", []):
		if (bits & bn) == 0:
			why.append("木偶没出现状态位 %d" % bn)
	var zl: Dictionary = ctx.get("_zlog", {})
	zl[nm] = float(bres.get("units", 0.0))
	ctx["_zlog"] = zl
	if s.has("less_than"):
		var other2 := float(zl.get(str(s["less_than"]), -1.0))
		if other2 >= 0.0 and float(bres.get("units", 0.0)) >= other2 - 0.05:
			why.append("走出火（%.2f）没比站着挨（%.2f）少" % [float(bres.get("units", 0.0)), other2])
	if s.has("run_max_le") and float(bres.get("run_max", 0.0)) > float(s["run_max_le"]):
		why.append("连续动不了 %.2f 秒 > %.1f" % [float(bres.get("run_max", 0.0)), float(s["run_max_le"])])
	if s.has("more_than"):
		var other := float(zl.get(str(s["more_than"]), -1.0))
		if other >= 0.0 and float(bres.get("units", 0.0)) <= other + 0.05:
			why.append("追着转的龙息（%.2f）没比不转的（%.2f）多" % [float(bres.get("units", 0.0)), other])
	print("[inhpvp] b 化龙 %s：画面号 %s · 拨开 %d · 状态位 %d（神龙 %s / 驭龙 %s / 缩回 %s）· 最近离 a %.1f 米" % [nm, str(got), swat_d, bits,
			str((bits & 128) != 0), str((bits & RIDE_BIT) != 0), str((bits & SHRINK_BIT) != 0), float(bres.get("d_a_min", 0.0))])
	return "；".join(why)
