extends RefCounted
## 传承双开 PvP 实测（2026-12-02 灵阶批量；用法 .claude/skills/inherit-forge/references/framework.md 第十三节「PvP 实测」）。
## 走擂台联机那条路（hub_hall → arena_selftest → pvp_rules_selftest 的 --pvp-rules=inh 分流过来），同一台电脑两个隐藏窗口：
##   a = 用传承的人（满级满觉醒、本命、吃下去），按剧本一招一招放；b = 真人号（联机木偶那一头），按剧本站着 / 护体 / 闪现 / 横移 / 高飞。
## 两个窗口靠 _shots/inhpvp/<tag>/a.json、b.json 对节拍（同一台机器，墙上时钟一致；--pvp-run 防止读到上一回的旧文件）。
## 量的东西都在 b 那一边（受击方是真的联机玩家）：每招掉了多少（擂台点数 ÷ 2.4 = 招式单位）、硬直 / 击飞 / 被拉多远、
## 收到了 a 的哪些联机画面号（HeroFx.recv_log）、a 的木偶身上出现过哪些状态位（64 传承中 / 第 17 位形态 / 第 18 位隐身 / 下标）和哪些姿势名、
## 护体挡下 / 瞬身 / 保护 / 脱身各几次；整套乱打时最长连续多久动不了（无限控检查）。
## 剧本：_tasks/inherit/<id>/pvp_spec.gd 的 const STEPS（没有就用这里的 DEFAULT_STEPS：四招 + 觉醒四招 + 终结 + 乱打）。
## 打印：[inhpvp] 开头；每一步 b 一行（PASS / FAIL / INFO），末尾 `[inhpvp] b RESULT …` / `[inhpvp] a RESULT …`。
## 故意不写 class_name。

const Arena := preload("res://scripts/hub_arena.gd")
const HeroFx := preload("res://scripts/hero_fx.gd")
const InhDefs := preload("res://scripts/inherit/inherit_defs.gd")
const AirMelee := preload("res://scripts/air_melee.gd")
const CS := preload("res://scripts/combat_stats.gd")

## 剧本每一步的字段（都可省）：
##   name     步名（打印用）
##   do       "skill"（slot 0..3 = E Z Q R；hold 秒 = 按住多久再松）· "m1"（n 下，gap 秒一下）· "m1_hold"（按住 hold 秒）
##            · "seq"（seq = [["skill", i, hold?], ["m1", n], ["wait", 秒], ["fn", "a_xxx"]] 按顺序）· "fn"（fn = 剧本脚本里的 static 函数名，参数 ctx）
##            · "spam"（secs 秒里 M1 连按 + 四招冷却一好就放：无限控检查）· "none"（不出手，只看外形 / 状态位）
##   aw       true = 觉醒中放（已觉醒的槽换觉醒版）· fin = true：这一步是终结（放完 a 那边传承应以 finisher 收掉，下一步自动重吃）
##   dist     a 站在 b 的木偶前多少米（水平；默认 8）· a_dy a 比 b 高多少（默认 0）· b_h b 离地多高（默认 3：浮空；0.6 = 贴地；8 = 高飞）
##   b        "stand"（默认）· "guard"（b_at 时按下护体、按住不松）· "blink"（b_at 秒时横向闪现）· "move"（b_at 起一直横移）· "approach"（b_at 起朝 a 走）
##            · "attack"（b_at 起朝 a 连按「攻」b_secs 秒，默认 1.5）· "smash"（b_at 起按住「攻」0.75 秒蓄力、松手一记重击：破防的那种）
##            · "skill"（b_at 时放自己英雄的第 b_slot 个技能：远程打 a 用）· "fn"（b_at 时调剧本的 static b_fn 名字的函数，参数 ctx）
##   b_at     b 的动作在 a 出手后几秒（默认 0.1）· b_dir "left" / "right"（横向往哪边，默认 left）
##   wait     a 出手后量多久（默认 2.2 秒）
##   expect   "hit"（掉血）· "miss"（没掉）· "block"（护体挡下 / 瞬身；guard 在出手那一刻按下、按住不松）· "lock"（无限控检查）· "look"（外形 / 状态位）· "any"（只记数）
##   u        期望单位（未乘熟练 / 觉醒；b 那边按 a 报的 PvP 熟练倍率 × 觉醒倍率折算，落在 [lo, hi] 倍内算对，默认 0.55 ~ 1.6）
##   stun     b 至少硬直多久（秒）· disp b 至少被推 / 拉多远（米）· pull = true：b 和 a 的木偶之间的距离缩短了至少 pull_m 米（默认 2；谁动的都算 —— 验拉人时 b 站着、a 不冲）
##   fx       必须收到的画面号（相对本传承号段起点的偏移，如 [2, 4]）· form / stealth = true：a 的木偶出现过第 17 / 18 位 · pose 前缀（a 的木偶放过这个前缀的姿势）
##   pre_wait a 准备前先等几秒（等上一步的标记 / 场地散掉）
## 剧本脚本里可选的 static 函数：a_prep(ctx, step)（a 每步开拍前）· a_check(ctx, step, a_res) -> String（a 这边多判一条，非空 = 不过）
##   · b_check(ctx, step, b_res) -> String（b 这边多判一条）· 以及 do = "fn" / seq 里 ["fn", 名] / b = "fn" 指的函数（参数 ctx：hub / p / pup / duel / step / kit……）
const DEFAULT_STEPS := [
	{"name": "look", "do": "none", "expect": "look", "wait": 1.2},
	{"name": "e", "do": "skill", "slot": 0, "dist": 7.0, "expect": "any"},
	{"name": "e_guard", "do": "skill", "slot": 0, "dist": 7.0, "b": "guard", "expect": "any"},
	{"name": "e_blink", "do": "skill", "slot": 0, "dist": 7.0, "b": "blink", "b_at": 0.08, "expect": "any"},
	{"name": "z", "do": "skill", "slot": 1, "dist": 7.0, "expect": "any"},
	{"name": "q", "do": "skill", "slot": 2, "dist": 7.0, "expect": "any", "wait": 3.0},
	{"name": "r", "do": "skill", "slot": 3, "dist": 7.0, "expect": "any", "wait": 3.0},
	{"name": "m1", "do": "m1", "n": 4, "dist": 3.0, "expect": "any"},
	{"name": "aw_e", "do": "skill", "slot": 0, "aw": true, "dist": 7.0, "expect": "any"},
	{"name": "aw_z", "do": "skill", "slot": 1, "aw": true, "dist": 7.0, "expect": "any"},
	{"name": "aw_q", "do": "skill", "slot": 2, "aw": true, "dist": 7.0, "expect": "any", "wait": 3.0},
	{"name": "fin", "do": "skill", "slot": 3, "aw": true, "fin": true, "dist": 7.0, "expect": "hit", "wait": 4.0},
	{"name": "lock", "do": "spam", "secs": 8.0, "dist": 4.0, "expect": "lock"},
]

const LOCK_MAX := 4.6        # 无限控检查：一套最长连续动不了的上限（PVP_COMBO_T 3.2 + 脱身 0.22 + 最后一下击飞 / 余量）


static func _arg(prefix: String, def := "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return def


static func _has(flag: String) -> bool:
	return OS.get_cmdline_user_args().has(flag)


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001


static func _wait(hub, sec: float) -> void:
	var t1 := _now() + sec
	while _now() < t1:
		await hub.get_tree().process_frame


# ---------- 对节拍的两个文件 ----------

static func _dir(tag: String) -> String:
	return ProjectSettings.globalize_path("res://_shots/inhpvp/%s" % tag)


static func _peer_write(tag: String, who: String, d: Dictionary) -> void:
	var dir := _dir(tag)
	DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.json" % [dir, who]
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(d))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	DirAccess.rename_absolute(tmp, path)


static func _peer_read(tag: String, who: String, run_id: String) -> Dictionary:
	var path := "%s/%s.json" % [_dir(tag), who]
	if not FileAccess.file_exists(path):
		return {}
	var s := FileAccess.get_file_as_string(path)
	var v: Variant = JSON.parse_string(s) if s != "" else null
	if v is Dictionary and str((v as Dictionary).get("run", "")) == run_id:
		return v
	return {}


## 等对面文件里某个条件成立（返回最新的那份；超时返回 {}）
static func _await_peer(hub, tag: String, who: String, run_id: String, cond: Callable, sec: float, duel) -> Dictionary:
	var t0 := _now()
	while _now() - t0 < sec:
		if duel != null:
			duel.set("_t", 0.0)
		var d := _peer_read(tag, who, run_id)
		if not d.is_empty() and bool(cond.call(d)):
			return d
		await hub.get_tree().process_frame
	return {}


# ---------- 剧本 ----------

static func _spec(id: String) -> Array:
	var p := "res://_tasks/inherit/%s/pvp_spec.gd" % id
	if ResourceLoader.exists(p):
		var s: Variant = load(p)
		if s is GDScript:
			var c: Dictionary = (s as GDScript).get_script_constant_map()
			if c.get("STEPS") is Array:
				return c["STEPS"]
	return DEFAULT_STEPS


static func _spec_script(id: String) -> GDScript:
	var p := "res://_tasks/inherit/%s/pvp_spec.gd" % id
	return load(p) as GDScript if ResourceLoader.exists(p) else null


static func _steps(id: String) -> Array:
	var all := _spec(id)
	var only := _arg("--pvp-only=")
	if only == "":
		return all
	var keep := only.split(",")
	return all.filter(func(s: Dictionary) -> bool: return keep.has(str(s.get("name", ""))))


# ---------- 入口 ----------

static func run(hub, role: String, pup: Node3D) -> void:
	var id := _arg("--pvp-inh=")
	if id == "" or not InhDefs.has(id) or not InhDefs.playable(id):
		print("[inhpvp] %s：--pvp-inh=%s 不是能装配的传承，中止" % [role, id])
		return
	var tag := _arg("--pvp-tag=", id)
	var run_id := _arg("--pvp-run=", "0")
	var p: Player = hub.player
	hub.cam.set("capture_mouse", false)
	print("[inhpvp] %s：开始 传承=%s 标签=%s 剧本 %d 步（%s）" % [role, id, tag, _steps(id).size(),
			"pvp_spec.gd" if _spec_script(id) != null else "默认剧本"])
	if role == "a":
		await _run_a(hub, p, pup, id, tag, run_id)
	else:
		await _run_b(hub, p, pup, id, tag, run_id)


# ================= a：用传承的人 =================

static func _eat(hub, p: Player, id: String) -> bool:
	var store: GDScript = load("res://scripts/inherit/inherit_store.gd")
	store.call("grant", id, 1, 0, true)
	var data: Dictionary = store.call("data")
	var e: Dictionary = (data["owned"] as Dictionary)[id]
	e["lv"] = InhDefs.MAX_LV
	e["aw"] = 4
	data["bound"] = id
	data["eq"] = id
	var fr: Node = p.fruit
	fr.call("equipped_id", true)
	fr.call("refresh", id)
	fr.set("cd_t", 0.0)
	fr.set("weak_t", 0.0)
	if p.st != Player.St.AIR:
		p.enter_air_combat()
	var ok := bool(fr.call("eat"))
	await _wait(hub, 1.9)      # 登场演出
	return ok


static func _a_keep(p: Player, duel, aw: bool) -> void:
	duel.set("_t", 0.0)
	var fr: Node = p.fruit
	if bool(fr.get("active")):
		fr.set("fruit_t", maxf(float(fr.get("fruit_t")), 8.0))
	if aw and p.air.awake_t > 0.0:
		p.air.awake_t = maxf(p.air.awake_t, 10.0)
	if p.melee.hp < 40.0:
		p.melee.hp = 100.0
	if p.st != Player.St.AIR and not p.dead:
		p.enter_air_combat()


static func _a_place(hub, p: Player, pup: Node3D, dist: float, dy: float) -> void:
	var bc: Vector3 = pup.global_position
	var to := bc + Vector3(-dist, dy, 0.0)
	if p.st != Player.St.AIR:
		p.enter_air_combat()
	p.air._to_idle()
	p.global_position = to
	p.velocity = Vector3.ZERO
	var d := bc - to
	var yaw := atan2(-d.x, -d.z)
	p.face_now(yaw)
	p.air.face_yaw = yaw
	p.air.has_face = true
	p.air.target = pup
	hub.cam.snap(yaw, -0.12, float(hub.cam.get("zoom")))


static func _a_reset_cds(p: Player) -> void:
	for i in 4:
		(p.kit.get("cds") as Array)[i] = 0.0
		(p.kit.get("cds_aw") as Array)[i] = 0.0
	p.mp = p.mp_max()
	p.dash_n = Player.DASH_MAX


static func _a_skill(hub, p: Player, duel, slot: int, hold: float, aw: bool) -> void:
	p.kit.call("press", slot)
	if hold > 0.0:
		var t1 := _now() + hold
		while _now() < t1:
			_a_keep(p, duel, aw)
			await hub.get_tree().process_frame
		p.kit.call("release", slot)


static func _a_m1(hub, p: Player, duel, n: int, gap: float, aw: bool) -> void:
	for k in n:
		p.air.press_attack()
		var t1 := _now() + gap
		while _now() < t1:
			_a_keep(p, duel, aw)
			await hub.get_tree().process_frame


static func _a_act(hub, ctx: Dictionary, s: Dictionary) -> void:
	var p: Player = ctx["p"]
	var duel = ctx["duel"]
	var aw := bool(s.get("aw", false))
	match str(s.get("do", "skill")):
		"skill":
			await _a_skill(hub, p, duel, int(s.get("slot", 0)), float(s.get("hold", 0.0)), aw)
		"m1":
			await _a_m1(hub, p, duel, int(s.get("n", 4)), float(s.get("gap", 0.27)), aw)
		"m1_hold":
			var ev := InputEventAction.new()
			ev.action = "attack"
			ev.pressed = true
			Input.parse_input_event(ev)
			var t1 := _now() + float(s.get("hold", 1.0))
			while _now() < t1:
				_a_keep(p, duel, aw)
				await hub.get_tree().process_frame
			var ev2 := InputEventAction.new()
			ev2.action = "attack"
			ev2.pressed = false
			Input.parse_input_event(ev2)
		"seq":
			for it: Array in s.get("seq", []):
				match str(it[0]):
					"skill":
						await _a_skill(hub, p, duel, int(it[1]), float(it[2]) if it.size() > 2 else 0.0, aw)
					"m1":
						await _a_m1(hub, p, duel, int(it[1]), float(it[2]) if it.size() > 2 else 0.27, aw)
					"wait":
						var t2 := _now() + float(it[1])
						while _now() < t2:
							_a_keep(p, duel, aw)
							await hub.get_tree().process_frame
					"fn":
						var sp: GDScript = ctx["spec"]
						if sp != null and sp.has_method(str(it[1])):
							await sp.call(str(it[1]), ctx)
		"fn":
			var sp2: GDScript = ctx["spec"]
			if sp2 != null and sp2.has_method(str(s.get("fn", ""))):
				await sp2.call(str(s["fn"]), ctx)
		"spam":
			var t3 := _now() + float(s.get("secs", 8.0))
			var next_sk := 0.0
			var k := 0
			while _now() < t3 and is_instance_valid(ctx["pup"]):
				_a_keep(p, duel, aw)
				var pup: Node3D = ctx["pup"]
				p.air.target = pup
				if (pup.global_position - p.global_position).length() > 9.0:
					_a_place(hub, p, pup, 4.0, 0.0)      # 打远了：贴回去接着乱打（真人里就是追上去）
				p.air.press_attack()
				if _now() >= next_sk:
					next_sk = _now() + 0.55
					for i in 4:
						(p.kit.get("cds") as Array)[i] = 0.0
					if not bool(s.get("no_skill", false)):
						p.kit.call("press", k % 4)
					k += 1
				var t4 := _now() + 0.12
				while _now() < t4:
					await hub.get_tree().process_frame
		_:
			pass


static func _run_a(hub, p: Player, pup: Node3D, id: String, tag: String, run_id: String) -> void:
	var duel = hub.duel
	var steps := _steps(id)
	var spec := _spec_script(id)
	var fx: Array = InhDefs.fx_range(id)
	var st := {"run": run_id, "inh": id, "fx0": int(fx[0]), "fx1": int(fx[1]), "idx": InhDefs.index_of(id),
			"a_base": float(p.realm["dmg"]), "dk": 1.0, "awk_k": AirMelee.AWAKE_DMG, "ate": false, "go": -1, "done": -1, "a_res": {}, "end": false}
	_peer_write(tag, "a", st)
	# b 先记下我没吃传承时木偶的样子（外形挂件数的基数）
	await _await_peer(hub, tag, "b", run_id, func(d: Dictionary) -> bool: return bool(d.get("base", false)), 25.0, duel)
	var ate := await _eat(hub, p, id)
	var fr: Node = p.fruit
	st["dk"] = float(fr.call("dmg_k", true))
	st["ate"] = ate
	_peer_write(tag, "a", st)
	print("[inhpvp] a：吃 %s %s · PvP 熟练倍率 %.2f · 基数 %.1f · 号段 %d~%d" % [id, str(ate), float(st["dk"]), float(st["a_base"]), int(fx[0]), int(fx[1])])
	var ctx := {"hub": hub, "p": p, "pup": pup, "duel": duel, "spec": spec, "id": id, "kit": p.kit}
	var a_fail := 0
	for i in steps.size():
		var s: Dictionary = steps[i]
		var aw := bool(s.get("aw", false))
		var bd := await _await_peer(hub, tag, "b", run_id, func(d: Dictionary) -> bool: return int(d.get("ready", -1)) >= i, 25.0, duel)
		if bd.is_empty() or not is_instance_valid(pup) or duel.phase != duel.Ph.FIGHT:
			print("[inhpvp] a：第 %d 步 %s 等不到 b（对决 phase=%d），中止" % [i, str(s.get("name", "")), int(duel.phase)])
			break
		# 准备：站到远处（觉醒开场那一圈够不着 b）、传承在、觉醒按需开 / 关、冷却清零
		_a_place(hub, p, pup, 26.0, 0.0)
		if float(s.get("pre_wait", 0.0)) > 0.0:
			var t_pw := _now() + float(s["pre_wait"])      # 等上一步留下的标记 / 场地散掉
			while _now() < t_pw:
				_a_keep(p, duel, false)
				await hub.get_tree().process_frame
		if not bool(fr.get("active")):
			fr.set("cd_t", 0.0)
			fr.set("weak_t", 0.0)
			fr.call("eat")
			await _wait(hub, 1.9)
		if aw and p.air.awake_t <= 0.0:
			p.air.awaken = 100.0
			p.air.press_awaken()
			await _wait(hub, 2.1)      # 觉醒演出
		elif not aw and p.air.awake_t > 0.0:
			p.air.awake_t = 0.001
			await _wait(hub, 0.4)
		_a_reset_cds(p)
		ctx["kit"] = p.kit
		if spec != null and spec.has_method("a_prep"):
			await spec.call("a_prep", ctx, s)      # 剧本自己的准备（补弹药、清标记……）
		_a_place(hub, p, pup, float(s.get("dist", 8.0)), float(s.get("a_dy", 0.0)))
		var t_set := _now()
		while _now() - t_set < 0.45:
			_a_keep(p, duel, aw)
			await hub.get_tree().process_frame
		_a_place(hub, p, pup, float(s.get("dist", 8.0)), float(s.get("a_dy", 0.0)))      # 木偶插值落定后再贴一次
		duel.set("_heat_out", 0.0)
		var kit0: Node = p.kit      # 这一步出手的那个 kit（终结放完传承收掉、p.kit 换回英雄的，数还按它数）
		var log0 := (kit0.get("log_lines") as Array).size()
		var hits0: int = (p.air.stat_hits as Array).size()
		var hp0: float = p.melee.hp
		var kst0: Dictionary = (kit0.get("stat") as Dictionary).duplicate() if kit0.get("stat") is Dictionary else {}
		var pv0: Vector3 = pup.global_position
		var view_disp := 0.0
		var view_t3 := -1.0
		var t_go := _now()
		st["go"] = i
		st["go_ms"] = Time.get_ticks_msec()
		_peer_write(tag, "a", st)
		await _a_act(hub, ctx, s)
		var t_w := _now()
		var w := float(s.get("wait", 2.2))
		var locked_seen := false
		while _now() - t_w < w or (bool(s.get("fin", false)) and bool(fr.get("active")) and _now() - t_w < w + 6.0):
			_a_keep(p, duel, aw and not bool(s.get("fin", false)))
			if p.kit != null and p.kit.has_method("attack_locked") and bool(p.kit.call("attack_locked")):
				locked_seen = true
			# a 这一端看到的 b（木偶）挪了多远、什么时候挪出 3 米 —— 闪现 / 横移躲招时，判定是按这一端的木偶算的
			if is_instance_valid(pup):
				var vd: float = pup.global_position.distance_to(pv0)
				view_disp = maxf(view_disp, vd)
				if view_t3 < 0.0 and vd > 3.0:
					view_t3 = _now() - t_go
			await hub.get_tree().process_frame
		var kst: Dictionary = {}
		if is_instance_valid(kit0) and kit0.get("stat") is Dictionary:
			for kk: Variant in (kit0.get("stat") as Dictionary).keys():
				var v1: Variant = (kit0.get("stat") as Dictionary)[kk]
				var v0: Variant = kst0.get(kk, 0)
				if (v1 is int or v1 is float) and (v0 is int or v0 is float) and absf(float(v1) - float(v0)) > 1e-4 and not str(kk).ends_with("_ms"):
					kst[str(kk)] = snappedf(float(v1) - float(v0), 0.01)
		var casts := (kit0.get("log_lines") as Array).size() - log0 if is_instance_valid(kit0) else 0
		var ar := {"casts": casts, "m1_hits": (p.air.stat_hits as Array).size() - hits0, "fruit": bool(fr.get("active")),
				"last_end": str(fr.get("last_end")), "a_lost": maxf(hp0 - p.melee.hp, 0.0), "whiff_lock": locked_seen,
				"view_disp": snappedf(view_disp, 0.1), "view_t3": snappedf(view_t3, 0.01), "kit_stat": kst}
		var ok := true
		var why := ""
		if str(s.get("do", "skill")) == "skill" and casts < 1:
			ok = false
			why = "技能没放出来"
		if bool(s.get("fin", false)) and str(fr.get("last_end")) != "finisher":
			ok = false
			why = "终结后传承没以 finisher 收掉（last_end=%s 传承中=%s）" % [str(fr.get("last_end")), str(fr.get("active"))]
		if s.has("a_whiff") and bool(s["a_whiff"]) != locked_seen:
			ok = false
			why = "打空惩罚（attack_locked）期望 %s 实际 %s" % [str(s["a_whiff"]), str(locked_seen)]
		if spec != null and spec.has_method("a_check"):
			var extra: Variant = spec.call("a_check", ctx, s, ar)
			if extra is String and str(extra) != "":
				ok = false
				why = str(extra)
		ar["ok"] = ok
		(st["a_res"] as Dictionary)[str(i)] = ar
		st["done"] = i
		_peer_write(tag, "a", st)
		if not ok:
			a_fail += 1
		print("[inhpvp] a %s %02d %s：放了 %d 招 · M1 判定 %d · 传承中 %s（%s）· 打空锁 %s · a 自己掉 %.1f · 这一端看 b 挪了 %.1f 米（%s 秒挪出 3 米）· kit 计数 %s %s" % [
				"PASS" if ok else "FAIL", i, str(s.get("name", "")), casts, int(ar["m1_hits"]), str(ar["fruit"]), str(ar["last_end"]), str(locked_seen),
				float(ar["a_lost"]), view_disp, ("%.2f" % view_t3) if view_t3 >= 0.0 else "没", str(kst), why])
	st["end"] = true
	_peer_write(tag, "a", st)
	await _await_peer(hub, tag, "b", run_id, func(d: Dictionary) -> bool: return bool(d.get("end", false)), 20.0, duel)
	print("[inhpvp] a RESULT %s：%d 步，a 这边 %d 条不过" % ["PASS" if a_fail == 0 else "FAIL", steps.size(), a_fail])


# ================= b：真人号（受击方，量的都在这边） =================

static func _b_home(hub, p: Player, h: float) -> Vector3:
	var c: Vector3 = Arena.center(0) + Vector3(6.0, 0.0, 0.0)
	var fy := HeroFx.floor_y(p, c)
	return Vector3(c.x, fy + h, c.z)


static func _b_face(hub, p: Player, pup: Node3D) -> void:
	if not is_instance_valid(pup):
		return
	var d: Vector3 = pup.global_position - p.global_position
	d.y = 0.0
	if d.length() < 0.1:
		return
	var yaw := atan2(-d.x, -d.z)
	hub.cam.yaw = yaw
	p.face_now(yaw)
	p.air.face_yaw = yaw      # 空战里护体看的是 air 的朝向（正面才挡）
	p.air.has_face = true
	p.air.target = pup


static func _desc(n: Node) -> int:
	var c := 0
	for ch in n.get_children():
		c += 1 + _desc(ch)
	return c


static func _shot(hub, tag: String, name: String) -> void:
	if DisplayServer.get_name() == "headless" or not _has("--pvp-shots"):
		return
	await RenderingServer.frame_post_draw
	var img: Image = hub.get_viewport().get_texture().get_image()
	if img == null:
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://_shots/preview"))
	img.save_jpg(ProjectSettings.globalize_path("res://_shots/preview/inhpvp_%s_%s.jpg" % [tag, name]), 0.86)


static func _run_b(hub, p: Player, pup: Node3D, id: String, tag: String, run_id: String) -> void:
	var duel = hub.duel
	var steps := _steps(id)
	var spec := _spec_script(id)
	var bctx := {"hub": hub, "p": p, "pup": pup, "duel": duel, "spec": spec, "id": id, "role": "b"}
	var A = p.air.A
	var stun_set := [A.HURT, A.BLOWN, A.DOWN, A.CRUSH, A.GRABBED]      # b 动不了的状态（硬直 / 击飞 / 倒地 / 破防 / 被擒）
	var ev := {}
	p.melee.combat_event.connect(func(k: String, _i: Dictionary) -> void:
		ev[k] = int(ev.get(k, 0)) + 1)
	var bst := {"run": run_id, "base": false, "ready": -1, "res": {}, "end": false}
	_peer_write(tag, "b", bst)
	var ad := await _await_peer(hub, tag, "a", run_id, func(_d: Dictionary) -> bool: return true, 40.0, duel)
	if ad.is_empty():
		print("[inhpvp] b：等不到 a 的文件，中止")
		return
	var pup_hero: Node = pup.get("hero")
	var desc0 := _desc(pup_hero) if pup_hero != null else 0
	bst["base"] = true
	_peer_write(tag, "b", bst)
	ad = await _await_peer(hub, tag, "a", run_id, func(d: Dictionary) -> bool: return bool(d.get("ate", false)), 40.0, duel)
	var fx0 := int(ad.get("fx0", 0))
	var fx1 := int(ad.get("fx1", 0))
	var idx := int(ad.get("idx", -1))
	var dk := float(ad.get("dk", 1.0))
	var awk_k := float(ad.get("awk_k", 1.3))
	var fails := 0
	var lock_max := 0.0
	HeroFx.recv_on = true
	for i in steps.size():
		var s: Dictionary = steps[i]
		var nm := str(s.get("name", str(i)))
		# ---- 复位：回家、不在保护里、不在硬直里 ----
		Input.action_release("guard")
		p.air.release_guard()
		for mv: String in ["move_left", "move_right", "move_forward", "move_back"]:
			Input.action_release(mv)
		var t_r := _now()
		while _now() - t_r < 6.0:
			duel.set("_t", 0.0)
			p.melee.hp = 100.0
			if p.st != Player.St.AIR and not p.dead:
				p.enter_air_combat()
			if not p.air.protected() and not stun_set.has(int(p.air.state)) and _now() - t_r > 0.5:
				break
			await hub.get_tree().process_frame
		var home := _b_home(hub, p, float(s.get("b_h", 3.0)))
		p.global_position = home
		p.velocity = Vector3.ZERO
		p.mp = p.mp_max()
		p.dash_n = Player.DASH_MAX
		p.set("_blink_cd", 0.0)
		_b_face(hub, p, pup)
		var bmode := str(s.get("b", "stand"))
		HeroFx.recv_log.clear()
		var pst0: Dictionary = (p.air.pvp_stat as Dictionary).duplicate()
		var ev0 := ev.duplicate()
		bst["ready"] = i
		_peer_write(tag, "b", bst)
		# ---- 等 a 出手 ----
		ad = await _await_peer(hub, tag, "a", run_id, func(d: Dictionary) -> bool: return int(d.get("go", -1)) >= i, 40.0, duel)
		if ad.is_empty():
			print("[inhpvp] b：第 %d 步 %s 等不到 a 出手，中止" % [i, nm])
			fails += 1
			break
		duel.set("_heat", 0.0)
		var t0 := _now()
		var go_pos := p.global_position
		var a_pos0: Vector3 = pup.global_position if is_instance_valid(pup) else go_pos
		var d_a0 := go_pos.distance_to(a_pos0)
		var lost := 0.0
		var hp_prev: float = p.melee.hp
		var stun_t := 0.0
		var run_t := 0.0
		var run_max := 0.0
		var free_t := 0.0
		var free_windows := 0
		var disp := 0.0
		var d_a_min := d_a0
		var bits := 0
		var poses := {}
		var b_done := false
		var b_at := float(s.get("b_at", 0.0 if bmode == "guard" else 0.1))
		var blink_t := -1.0
		var blink_ok := false
		var hit_t := -1.0
		var side := "move_left" if str(s.get("b_dir", "left")) == "left" else "move_right"
		var w := float(s.get("wait", 2.2)) + (float(s.get("secs", 0.0)) if str(s.get("do", "")) == "spam" else 0.0) + 0.5
		var last := t0
		var shot_done := false
		while true:
			await hub.get_tree().process_frame
			var now := _now()
			var dt := now - last
			last = now
			var el := now - t0
			duel.set("_t", 0.0)
			# 掉了多少：先记再补（别把这一场打完）
			if p.melee.hp < hp_prev - 0.001:
				lost += hp_prev - p.melee.hp
				if hit_t < 0.0:
					hit_t = el
			if p.melee.hp < 35.0:
				p.melee.hp = 100.0
			hp_prev = p.melee.hp
			if p.st != Player.St.AIR and not p.dead:
				p.enter_air_combat()
			# 动不了的时长（硬直 / 击飞 / 倒地 / 破防 / 被擒），最长连续多久
			if stun_set.has(int(p.air.state)):
				stun_t += dt
				run_t += dt
				run_max = maxf(run_max, run_t)
				if free_t >= 0.5:
					free_windows += 1
				free_t = 0.0
			else:
				run_t = 0.0
				free_t += dt
			disp = maxf(disp, p.global_position.distance_to(go_pos))
			if is_instance_valid(pup):
				d_a_min = minf(d_a_min, p.global_position.distance_to(pup.global_position))
				bits |= int(pup.get("flags"))
				var rg: Variant = pup.get("rig")
				if rg != null and is_instance_valid(rg):
					poses[str((rg as Object).get("last_name"))] = true
			# b 的动作
			if not b_done and el >= b_at:
				match bmode:
					"guard":
						_b_face(hub, p, pup)
						Input.action_press("guard")
						p.air.press_guard()
						b_done = true
					"blink":
						_b_face(hub, p, pup)
						Input.action_press(side)
						blink_ok = p.blink()
						blink_t = el
						b_done = true
					"move":
						Input.action_press(side)
						b_done = true
					"approach":
						_b_face(hub, p, pup)
						Input.action_press("move_forward")
						b_done = true
					"attack", "smash":
						_b_face(hub, p, pup)
						b_done = true
					"skill":
						_b_face(hub, p, pup)
						if p.kit != null and is_instance_valid(p.kit):
							for kk in 4:
								(p.kit.get("cds") as Array)[kk] = 0.0
							p.kit.call("press", int(s.get("b_slot", 0)))
						b_done = true
					"fn":
						bctx["step"] = s
						if spec != null and spec.has_method(str(s.get("b_fn", ""))):
							await spec.call(str(s["b_fn"]), bctx)
						b_done = true
					_:
						b_done = true
			# 连按「攻」/ 蓄力重击（b 打 a：测反刺、破壳、镜子挡箭这些要 b 出手的）
			if b_done and bmode == "attack" and el < b_at + float(s.get("b_secs", 1.5)):
				if now >= float(bctx.get("_next_atk", 0.0)):
					bctx["_next_atk"] = now + 0.15
					_b_face(hub, p, pup)
					p.air.press_attack()
			if b_done and bmode == "smash":
				var sh := el - b_at
				if sh < 0.75 and not bool(bctx.get("_sm_on", false)):
					bctx["_sm_on"] = true
					_b_face(hub, p, pup)
					Input.action_press("attack")
					p.air.press_attack()
				elif sh >= 0.75 and bool(bctx.get("_sm_on", false)):
					bctx["_sm_on"] = false
					Input.action_release("attack")
			if bmode == "blink" and b_done and el > b_at + 0.3:
				Input.action_release(side)
			if bmode == "guard" and b_done:
				# 真人按住护体看着对面出招：别让「按住 0.7 秒没人打 → 聚气」把架势松掉（真人对打里技能起手不报 time_to_hit，这一条会误判；见 framework.md 第十三节）
				# 按住的时刻钉在「0.4 秒前」：比瞬身窗口（0.22 秒）早 —— 挨打算护体挡下、不算瞬身；比聚气门槛（0.7 秒）晚 —— 不会松成聚气
				if el > b_at + 0.4:
					p.air.set("_guard_at", float(p.air.get("_clock")) - 0.4)
				if int(p.air.state) == int(A.IDLE):
					p.air.press_guard()
			if not shot_done and el >= float(s.get("shot_at", 0.45)):
				shot_done = true
				_b_face(hub, p, pup)
				await _shot(hub, tag, "%02d_%s" % [i, nm])
			var adn := _peer_read(tag, "a", run_id)
			if el >= w and (adn.is_empty() or int(adn.get("done", -1)) >= i):
				break
			if el > w + 12.0:
				break
		for mv2: String in ["move_left", "move_right", "move_forward"]:
			Input.action_release(mv2)
		if bool(bctx.get("_sm_on", false)):
			bctx["_sm_on"] = false
			Input.action_release("attack")
		bctx["_next_atk"] = 0.0
		if bmode == "guard":
			Input.action_release("guard")
			p.air.release_guard()
		# ---- 结算这一步 ----
		var units := lost / CS.ARENA_UNIT
		var aw := bool(s.get("aw", false))
		var want_u := float(s.get("u", -1.0))
		var exp_u := want_u * dk * (awk_k if aw else 1.0) if want_u >= 0.0 else -1.0
		var kinds: Array = []
		for k: int in HeroFx.recv_log.keys():
			if k >= fx0 and k <= fx1:
				kinds.append(k - fx0)
		kinds.sort()
		var pst: Dictionary = p.air.pvp_stat
		var dpst := {}
		for k2: String in ["combos", "max_hits", "escapes", "protects", "prot_whiffs"]:
			dpst[k2] = int(pst.get(k2, 0)) - (int(pst0.get(k2, 0)) if k2 != "max_hits" else 0)
		var dev := {}
		for k3: String in ["air_guard", "air_vanish", "air_hurt", "air_protect", "air_tech", "air_frozen", "air_armor"]:
			dev[k3] = int(ev.get(k3, 0)) - int(ev0.get(k3, 0))
		var pull_m := d_a0 - d_a_min
		var ok := true
		var why: Array = []
		var expect := str(s.get("expect", "any"))
		match expect:
			"hit":
				if units < 0.05:
					ok = false
					why.append("没掉血")
			"miss":
				if units >= 0.05:
					ok = false
					why.append("应该躲开却掉了 %.2f 单位" % units)
			"block":
				if int(dev["air_guard"]) + int(dev["air_vanish"]) < 1:
					ok = false
					why.append("护体没挡下（挡 %d 瞬身 %d）" % [int(dev["air_guard"]), int(dev["air_vanish"])])
				if exp_u > 0.0 and units > maxf(exp_u * 0.35, 0.3):
					ok = false
					why.append("挡下了还掉 %.2f 单位" % units)
			"lock":
				if run_max > LOCK_MAX:
					ok = false
					why.append("连续动不了 %.2f 秒（上限 %.1f）" % [run_max, LOCK_MAX])
			"look":
				if (bits & 64) == 0 or ((bits >> 8) & 63) != idx + 1:
					ok = false
					why.append("木偶状态位没有传承中 / 下标（%d）" % bits)
				if pup_hero != null and _desc(pup_hero) <= desc0:
					ok = false
					why.append("木偶身上没挂外形（节点 %d → %d）" % [desc0, _desc(pup_hero)])
		if exp_u > 0.0 and (expect == "hit"):
			var lo := float(s.get("lo", 0.55))
			var hi := float(s.get("hi", 1.6))
			if units < exp_u * lo or units > exp_u * hi:
				ok = false
				why.append("单位 %.2f 不在期望 %.2f 的 [%.2f, %.2f] 倍内" % [units, exp_u, lo, hi])
		if s.has("stun") and stun_t < float(s["stun"]):
			ok = false
			why.append("硬直 %.2f < %.2f 秒" % [stun_t, float(s["stun"])])
		if s.has("disp") and disp < float(s["disp"]):
			ok = false
			why.append("位移 %.2f < %.2f 米" % [disp, float(s["disp"])])
		if bool(s.get("pull", false)) and pull_m < float(s.get("pull_m", 2.0)):
			ok = false
			why.append("没被拉近（%.2f 米）" % pull_m)
		for want_k: int in s.get("fx", []):
			if not kinds.has(want_k):
				ok = false
				why.append("没收到画面 +%d" % want_k)
		if bool(s.get("form", false)) and (bits & (1 << 17)) == 0:
			ok = false
			why.append("木偶没出现形态位（第 17 位）")
		if bool(s.get("stealth", false)) and (bits & (1 << 18)) == 0:
			ok = false
			why.append("木偶没出现隐身位（第 18 位）")
		if s.has("pose"):
			var pfx := str(s["pose"])
			if not poses.keys().any(func(n: Variant) -> bool: return str(n).begins_with(pfx)):
				ok = false
				why.append("木偶没放过 %s* 姿势（%s）" % [pfx, str(poses.keys().slice(0, 6))])
		if spec != null and spec.has_method("b_check"):
			var bres := {"units": units, "stun": stun_t, "run_max": run_max, "disp": disp, "pull": pull_m, "fx": kinds, "bits": bits, "poses": poses.keys(),
					"ev": dev, "pvp": dpst, "d_a_min": d_a_min, "lost": lost}
			bctx["step"] = s
			var bx: Variant = spec.call("b_check", bctx, s, bres)
			if bx is String and str(bx) != "":
				ok = false
				why.append(str(bx))
		if expect == "lock":
			lock_max = maxf(lock_max, run_max)
		var judged := expect != "any" or s.has("stun") or s.has("disp") or s.has("fx") or s.has("pose") or bool(s.get("form", false)) or bool(s.get("pull", false)) 				or (spec != null and spec.has_method("b_check"))
		var verdict := ("PASS" if ok else "FAIL") if judged else "INFO"
		if verdict == "FAIL":
			fails += 1
		var res := {"name": nm, "hit_t": snappedf(hit_t, 0.01), "blink_t": snappedf(blink_t, 0.01), "blink_ok": blink_ok, "units": snappedf(units, 0.01), "exp_u": snappedf(exp_u, 0.01), "stun": snappedf(stun_t, 0.01), "run_max": snappedf(run_max, 0.01),
				"free_windows": free_windows, "disp": snappedf(disp, 0.01), "pull": snappedf(pull_m, 0.01), "fx": kinds, "bits": bits, "pvp": dpst, "ev": dev,
				"verdict": verdict, "why": why}
		(bst["res"] as Dictionary)[str(i)] = res
		_peer_write(tag, "b", bst)
		print("[inhpvp] b %s %02d %s：掉 %.2f 单位（期望 %s）· %s · 硬直 %.2f 秒（最长连续 %.2f）· 位移 %.1f 米 · 拉近 %.1f 米 · 画面 %s · 状态位 %s · 连段 %s · 事件 %s %s" % [
				verdict, i, nm, units, ("%.2f" % exp_u) if exp_u > 0.0 else "-",
				("第一下在 %.2f 秒" % hit_t if hit_t >= 0.0 else "没挨") + ((" · 闪现 %.2f 秒 %s" % [blink_t, "成" if blink_ok else "没闪出去"]) if blink_t >= 0.0 else ""), stun_t, run_max, disp, pull_m, str(kinds), _bits_s(bits, idx), str(dpst), str(dev),
				("· " + "；".join(why)) if not why.is_empty() else ""])
	HeroFx.recv_on = false
	bst["end"] = true
	_peer_write(tag, "b", bst)
	print("[inhpvp] b RESULT %s：%d 步，%d 条不过 · 乱打时最长连续动不了 %.2f 秒（上限 %.1f）" % ["PASS" if fails == 0 else "FAIL", steps.size(), fails, lock_max, LOCK_MAX])


static func _bits_s(b: int, idx: int) -> String:
	var out: Array = []
	if (b & 64) != 0:
		out.append("传承中")
	var bi := (b >> 8) & 63
	if bi != 0:
		out.append("下标%d%s" % [bi - 1, "" if bi == idx + 1 else "≠"])
	if (b & (1 << 14)) != 0:
		out.append("觉醒色")
	if (b & (1 << 17)) != 0:
		out.append("形态")
	if (b & (1 << 18)) != 0:
		out.append("隐身")
	if (b & 128) != 0:
		out.append("终结形态")
	return "/".join(out) if not out.is_empty() else "无"
