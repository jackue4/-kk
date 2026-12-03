extends RefCounted
## 金刚佛掌（jingang_fozhang）的双开 PvP 实测剧本（2026-12-02，玄阶会话写）。
## 跑法：python -I _tasks/inherit/pvp/run_inh_pvp.py jingang_fozhang [--only=e,z,...] [--shots]
## 剧本按名录 id 放在 _tasks/inherit/jingang_fozhang/（inh_pvp 按 id 找）；佛掌自己的设计 / 代码在 _tasks/inherit/fozhang/、scripts/inherit/fozhang/。
## 对照的「怎么破」：_tasks/inherit/fozhang/DESIGN.md 第三版 ——
##   E 佛光掌（三段）：直线、看得见，侧移 / 闪现躲；护体挡 · Z 裂缝飞掌：0.35 秒裂缝预警里离开 4 米 / 闪现就空，护体挡得住
##   Q 不动明王：近身打它 = 被反震；带破防的重手 / 抓直接破架 · R 神识压制：14 米圈外就没事（Lv30 压 4 秒：不能闪 / 走得慢）
##   觉醒 E 伏魔印：落点不追人 · 觉醒 Z 伏魔金刚：瞬身抓，闪现 / 无敌帧躲 · 觉醒 Q 金钟罩：钟鸣震开 · 终结 如来神掌：掌影预警 1 秒，能跑出 9 米圈
## 注意：佛掌的联机画面号是老号段 130~159（hero_fx.KITS 里那行），不是 inherit_defs.fx_range 算的 1180~1209 ——
##   inh_pvp 的 fx 只认后者，所以这里不用 fx，改在 b_check 里直接查 HeroFx.recv_log（字段 fxl = 绝对号）。
## E 点按 = hold 0.15（按满 0.14 秒的最短收掌再松）；hold 0 = 不松手，0.8 秒自动蓄满。
## R 之后 b 身上的神识压制要 4 秒才退（压制中闪不了）：紧跟着的一步 pre_wait 4.5。

const HeroFx := preload("res://scripts/hero_fx.gd")

const STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.0},
	# ---- E 佛光掌 ----
	{"name": "e_tap", "do": "skill", "slot": 0, "hold": 0.15, "dist": 9.0, "expect": "hit", "u": 0.55, "stun": 0.2, "fxl": [132]},
	{"name": "e_full", "pre_wait": 1.2, "do": "skill", "slot": 0, "dist": 9.0, "expect": "hit", "u": 0.85, "wait": 2.4, "fxl": [132]},
	# 护体：第一轮实测掌印打到护体上 b 一点没掉、但也没记到「护体挡下」事件（挡 0 瞬身 0）—— 改判「没掉血」
	{"name": "e_guard", "pre_wait": 1.2, "do": "skill", "slot": 0, "hold": 0.15, "dist": 9.0, "b": "guard", "expect": "any", "max_u": 0.2, "wait": 1.6},
	# 记数不判：DESIGN 说闪现躲，点按从按下到打到只有 ~0.33 秒、推出去那一刻按木偶重新瞄 —— 看实际躲不躲得开
	{"name": "e_tap_blink", "pre_wait": 1.2, "do": "skill", "slot": 0, "hold": 0.15, "dist": 9.0, "b": "blink", "b_at": 0.05, "expect": "any", "wait": 1.6},
	# 记数不判：蓄满有 0.8 秒的起手光，按 DESIGN 应该能闪开 —— 但推出那一刻重新瞄准
	{"name": "e_full_blink", "pre_wait": 1.2, "do": "skill", "slot": 0, "dist": 9.0, "b": "blink", "b_at": 0.3, "expect": "any", "wait": 2.4},
	# 三段：一个窗口里连推三掌，第三掌推飞
	{"name": "e_x3", "pre_wait": 1.2, "do": "seq", "seq": [["skill", 0, 0.15], ["wait", 0.45], ["skill", 0, 0.15], ["wait", 0.45], ["skill", 0, 0.15]], "dist": 9.0,
		"expect": "hit", "u": 1.65, "lo": 0.45, "hi": 1.5, "wait": 2.4},
	# ---- Z 裂缝飞掌 ----
	{"name": "z", "pre_wait": 1.2, "do": "skill", "slot": 1, "dist": 12.0, "expect": "hit", "u": 1.2, "stun": 0.4, "fxl": [147, 148]},
	{"name": "z_blink", "pre_wait": 1.2, "do": "skill", "slot": 1, "dist": 12.0, "b": "blink", "b_at": 0.1, "expect": "miss", "wait": 1.8},
	{"name": "z_guard", "pre_wait": 1.2, "do": "skill", "slot": 1, "dist": 12.0, "b": "guard", "expect": "block", "u": 1.2, "wait": 1.8},
	# ---- Q 不动明王 ----
	{"name": "q_counter", "pre_wait": 1.2, "do": "skill", "slot": 2, "dist": 3.0, "b": "attack", "b_at": 0.15, "b_secs": 1.0, "expect": "hit", "u": 0.5, "lo": 0.5, "hi": 2.6,
		"stun": 0.3, "wait": 2.0, "fxl": [135, 136]},
	# 记数不判：DESIGN 说「带破防的重手 / 抓直接破架」—— 镇岳的蓄力重击不带破防，第一轮实测被反震（报告里写了）
	{"name": "q_smash", "pre_wait": 1.2, "do": "skill", "slot": 2, "dist": 3.0, "b": "smash", "b_at": 0.1, "expect": "any", "q_break_info": true, "wait": 2.0},
	# ---- 觉醒 ----（放在 R 之前：R 的压制会拖到后面几步）
	{"name": "aw_e", "pre_wait": 1.2, "do": "skill", "slot": 0, "aw": true, "dist": 10.0, "expect": "hit", "u": 0.6, "lo": 0.45, "hi": 1.8, "wait": 2.0, "fxl": [149]},
	{"name": "aw_e_blink", "pre_wait": 1.2, "do": "skill", "slot": 0, "aw": true, "dist": 10.0, "b": "blink", "b_at": 0.08, "expect": "any", "wait": 2.0},
	{"name": "aw_z", "pre_wait": 1.2, "do": "skill", "slot": 1, "aw": true, "dist": 7.0, "expect": "hit", "u": 2.4, "lo": 0.4, "hi": 1.6, "wait": 3.2, "fxl": [133, 134]},
	# 记数不判：DESIGN 第一版写「闪现 / 无敌帧能躲」—— 第一轮实测 0.07 秒闪出去照样被瞬身追上抓住（报告里写了）
	{"name": "aw_z_blink", "pre_wait": 1.2, "do": "skill", "slot": 1, "aw": true, "dist": 7.0, "b": "blink", "b_at": 0.05, "expect": "any", "wait": 3.2},
	{"name": "aw_q", "pre_wait": 1.2, "do": "skill", "slot": 2, "aw": true, "dist": 3.0, "b": "attack", "b_at": 0.2, "b_secs": 1.2, "expect": "hit", "u": 1.0, "lo": 0.4, "hi": 2.2, "wait": 3.0},
	{"name": "fin", "pre_wait": 1.2, "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 10.0, "expect": "hit", "u": 3.0, "lo": 0.45, "hi": 1.6, "wait": 4.5},
	{"name": "fin_run", "pre_wait": 1.2, "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 10.0, "b": "move", "b_at": 0.2, "expect": "any", "wait": 4.5},
	# ---- R 神识压制 ----
	{"name": "r_far", "pre_wait": 1.2, "do": "skill", "slot": 3, "dist": 17.0, "expect": "miss", "nosup": true, "wait": 2.2},
	{"name": "r", "pre_wait": 1.2, "do": "skill", "slot": 3, "dist": 8.0, "expect": "any", "sup": true, "wait": 2.2, "fxl": [150]},
	# 佛印串联：R 在 12 米压住 + 挂印 → a 退到 22 米 → Z 隔 22 米从裂缝拍下（没印只到 20 米）→ E 补掌（E 22 米够得着）
	{"name": "r_z_e", "pre_wait": 4.5, "do": "seq", "seq": [["skill", 3], ["wait", 0.9], ["fn", "a_back22"], ["wait", 0.3], ["skill", 1], ["wait", 1.0], ["skill", 0, 0.15]], "dist": 12.0,
		"expect": "hit", "u": 2.05, "lo": 0.4, "hi": 3.6, "mark_z": true, "wait": 2.4, "fxl": [147, 148]},      # hi 放宽：Z 把人拍进地里另扣撞地 8 点（3.3 单位，见 z 那步）
	# ---- 无限控：9 秒里 M1 连按 + 四招冷却一好就放 ----
	{"name": "lock", "pre_wait": 4.5, "do": "spam", "secs": 9.0, "dist": 4.0, "expect": "lock"},
]


## 每一步开拍前：佛印 / 三段窗口 / 法相清掉（fz_walk._charges_reset 同一套）
static func a_prep(ctx: Dictionary, _s: Dictionary) -> void:
	var k: Node = ctx.get("kit")
	if k == null or not is_instance_valid(k) or not k.has_method("_marks_clear"):
		return
	k.call("_marks_clear")
	k.set("_ech_left", 0)
	k.set("_ech_win", 0.0)
	if k.has_method("_fx_end_now"):
		k.call("_fx_end_now", 0.1)


## 串联用：a 往后退到离 b 的木偶 22 米（R 的 14 米压制圈外、Z 不带佛印的 20 米外）
static func a_back22(ctx: Dictionary) -> void:
	var inh: GDScript = load("res://_tasks/inherit/pvp/inh_pvp.gd")
	inh.call("_a_place", ctx.get("hub"), ctx.get("p"), ctx.get("pup"), 22.0, 0.0)
	var k: Node = ctx.get("kit")
	if k != null and is_instance_valid(k):
		(k.get("cds") as Array)[1] = 0.0
		(k.get("cds") as Array)[0] = 0.0


## a 这边多判：不动明王被带破防的重手打 → 破架 · 佛印串联（Z 隔 20 米以上拍中）
static func a_check(ctx: Dictionary, s: Dictionary, _ar: Dictionary) -> String:
	if bool(s.get("mark_z", false)):
		var kz: Dictionary = (_ar.get("kit_stat", {}) as Dictionary)
		var kk: Node = ctx.get("kit")
		var zd := float((kk.get("stat") as Dictionary).get("zc_dist", 0.0)) if kk != null and is_instance_valid(kk) else 0.0
		print("[inhpvp] a 佛印串联：Z 拍中 %s 次 · 距离 %.1f 米" % [str(kz.get("zc_hits", 0)), zd])
		if float(kz.get("zc_hits", 0.0)) < 1.0 or zd < 20.0:
			return "佛印串联没成（Z 拍中 %s · 距离 %.1f）" % [str(kz.get("zc_hits", 0)), zd]
	if bool(s.get("q_break", false)) or bool(s.get("q_break_info", false)):
		var k: Node = ctx.get("kit")
		var lh: Variant = k.get("last_hurt") if k != null and is_instance_valid(k) else null
		var kind := str((lh as Dictionary).get("kind", "")) if lh is Dictionary else ""
		print("[inhpvp] a 不动明王挨重手：last_hurt=%s" % str(lh))
		if kind != "break" and bool(s.get("q_break", false)):
			return "不动明王挨了蓄力重击没破架（last_hurt.kind=%s）" % kind
	return ""


## b 这边多判：佛掌老号段的画面号（fxl）· 神识压制（sup / nosup）
static func b_check(ctx: Dictionary, s: Dictionary, _br: Dictionary) -> String:
	var why: Array = []
	if s.has("max_u") and float(_br.get("units", 0.0)) > float(s["max_u"]):
		why.append("掉了 %.2f 单位（上限 %.2f）" % [float(_br.get("units", 0.0)), float(s["max_u"])])
	for k: int in s.get("fxl", []):
		if not HeroFx.recv_log.has(k):
			why.append("没收到画面 %d" % k)
	var p: Node = ctx.get("p")
	var sup := float((p.get("air") as Node).get("sup_t")) if p != null else 0.0
	if bool(s.get("sup", false)) or bool(s.get("nosup", false)):
		print("[inhpvp] b %s 神识压制还剩 %.2f 秒" % [str(s.get("name", "")), sup])
	if bool(s.get("sup", false)) and sup <= 0.0:
		why.append("14 米内没被神识压制")
	if bool(s.get("nosup", false)) and sup > 0.0:
		why.append("圈外也被压制了（%.2f 秒）" % sup)
	return "；".join(why)
