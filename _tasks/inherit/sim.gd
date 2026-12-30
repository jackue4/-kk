extends SceneTree
## 上古传承 数据 / 本地存档层自检（无界面）。用法：
##   Godot --headless --path . -s res://_tasks/inherit/sim.gd
## 存读档改到 user://xiuxian_profile_inhsim.json（Profile.path_override），不碰玩家的档，跑完删掉。
## 内容：名录和开放池 → 见面礼 → 扣费 → 基础概率 → 保底（首抽 / 30 / 200 / 十连）→ 公示概率 → 觉醒进度 → 神阶定向 → 绑定和替换提醒
## → 熟练曲线 / 解锁 / 伤害 → 历练锁 → 结算 → 存读档往返 / 坏数据 → 自检开关。每条 PASS / FAIL，最后一行「[inh-sim] bad=N」。

const Profile := preload("res://scripts/raid_profile.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")
const SIM_PATH := "user://xiuxian_profile_inhsim.json"

static var bad := 0
static var passed := 0


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var n := run_all()
	print("[inh-sim] %d PASS, %.1f s" % [passed, float(Time.get_ticks_msec() - t0) / 1000.0])
	print("[inh-sim] bad=", n)
	quit(1 if n > 0 else 0)


static func run_all() -> int:
	bad = 0
	passed = 0
	Profile.path_override = SIM_PATH
	if Profile._path() != SIM_PATH:
		print("FAIL 存档路径没改到自检文件，停")
		return 1
	_rm()
	Store.seed_rng(20261228)
	_t_roster()
	_t_fresh()
	_t_price()
	_t_base_odds()
	_t_pity()
	_t_odds_now()
	_t_awaken()
	_t_rate_up()
	_t_bind()
	_t_curve()
	_t_add_exp()
	_t_unlock_dmg()
	_t_lock()
	_t_settle()
	_t_news()
	_t_roundtrip()
	_t_junk()
	_t_cmdline()
	_rm()
	Profile.path_override = ""
	Profile._d = {}
	Store.autosave = true
	return bad


# ---------- 小工具 ----------

static func ok(cond: bool, label: String, detail := "") -> bool:
	if cond:
		passed += 1
		print("PASS ", label, ("  " + detail) if detail != "" else "")
	else:
		bad += 1
		print("FAIL ", label, ("  " + detail) if detail != "" else "")
	return cond


static func info(s: String) -> void:
	print("     ", s)


static func _rm() -> void:
	var p := ProjectSettings.globalize_path(SIM_PATH)
	if FileAccess.file_exists(SIM_PATH):
		DirAccess.remove_absolute(p)


## 内存里换一份新档（不读文件）；save 照常写自检文件
static func fresh(autosave := false) -> void:
	Store.autosave = autosave
	Profile._d = Profile._fresh()
	Store.data()


static func _rich(n: int) -> void:
	Profile.data()["diamonds"] = n


# ---------- 见面礼 / 扣费 ----------

static func _t_fresh() -> void:
	print("== 新号")
	fresh()
	ok(Profile.diamonds() == int(Econ.ECON.START_DIAMONDS), "开局星钻", str(Profile.diamonds()))
	ok(Store.bound_id() == "hualong" and Store.cnt("hualong") == 0 and Store.aw("hualong") == 0 and Store.lv("hualong") == 1, "化龙直接是本命，没有备份")
	ok(Store.collect_count() == 1 and Store.awaken_progress("hualong") == [0, 0, 200], "只有化龙；觉醒 0，点第一招要 200 碎片")


static func _t_price() -> void:
	print("== 扣费")
	fresh()
	_rich(99)
	ok(Store.draw(1).is_empty() and Store.last_err == "还差 1 星钻" and Profile.diamonds() == 99, "99 星钻不能单抽：" + Store.last_err)
	_rich(960)
	ok(Store.draw(10).is_empty() and Store.draw_short(10) == 40 and Profile.diamonds() == 960 and int(Store.pity()["draws"]) == 0, "960 星钻不能十连，差 40，什么都没变")
	ok(Store.draw(3).is_empty() and Profile.diamonds() == 960, "只有一次和十次两种")
	ok(Store.draw_max() == 9, "够抽 9 次")
	_rich(1100)
	ok(Store.draw(10).size() == 10 and Profile.diamonds() == 100 and Store.draw(1).size() == 1 and Profile.diamonds() == 0, "十连 1,000、单抽 100")


# ---------- 概率 / 保底 ----------

static func _t_base_odds() -> void:
	print("== 基础概率（10 万次）")
	const N := 100000
	Store.seed_rng(7)
	var c := [0, 0, 0, 0, 0]
	for i in N:
		c[Store.roll_base()] += 1
	var good := true
	var row: Array = []
	for t in 5:
		var want := float(Defs.ODDS[t])
		var got := 100.0 * float(c[t]) / N
		row.append("%.2f" % got)
		if absf(got - want) > 4.0 * sqrt(want * (100.0 - want) / N) + 0.01:
			good = false
	ok(good, "和公示的 %s 对得上" % str(Defs.ODDS), " / ".join(row))


static func _t_pity() -> void:
	print("== 保底（4000 次十连 + 2 万次单抽）")
	fresh()
	Store.seed_rng(4242)
	_rich(100000000)
	var gap := [0, 0]
	var top := [0, 0]
	var no_mid := 0
	var c := [0, 0, 0, 0, 0]
	var closed := 0
	var first := -1
	var total := 0
	for b in 24000:
		var r := Store.draw(10 if b < 4000 else 1)
		var mid := false
		for it: Dictionary in r:
			var t := int(it["tier"])
			total += 1
			if first < 0:
				first = t
			if not Defs.released_ids(t).has(it["id"]):
				closed += 1
			if b >= 4000:
				c[t] += 1
			mid = mid or t >= 2
			gap[0] = 0 if t >= 3 else int(gap[0]) + 1
			gap[1] = 0 if t >= 4 else int(gap[1]) + 1
			top[0] = maxi(int(top[0]), int(gap[0]))
			top[1] = maxi(int(top[1]), int(gap[1]))
		if b < 4000 and not mid:
			no_mid += 1
	ok(first >= 3, "第一抽必出天阶以上", str(first))
	ok(closed == 0, "只出已开放的传承", "%d 抽" % total)
	ok(no_mid == 0, "每次十连都有玄阶以上")
	ok(int(top[0]) < Defs.PITY_HI and int(top[1]) < Defs.PITY_TOP, "%d 抽内有天阶以上、%d 抽内有神阶" % [Defs.PITY_HI, Defs.PITY_TOP], "最长连空 %d / %d" % top)
	var eff := Store.effective_odds()
	var row: Array = []
	var good := true
	for t in 5:
		var want := float(eff["p"][t])
		var got := 100.0 * float(c[t]) / 20000.0
		row.append("%.2f/%.2f" % [got, want])
		if absf(got - want) > 5.0 * sqrt(want * (100.0 - want) / 20000.0) + 0.02:
			good = false
	ok(good, "含保底的单抽实际概率和「综合概率」对得上（实际/公示）", "  ".join(row) + "  平均 %.0f 抽一个神阶" % float(eff["cycle"]))


static func _t_odds_now() -> void:
	print("== 下一抽的概率")
	fresh()
	var a := Store.odds_now()
	ok(a[0] == 0.0 and a[2] == 0.0 and absf(float(a[3]) + float(a[4]) - 100.0) < 1e-6 and Store.pity()["first"], "首抽只出天 / 神")
	var h := Store.data()
	h["draws"] = 1
	var p: Dictionary = h["pity"]
	ok(absf(float(Store.odds_now()[4]) - float(Defs.ODDS[4])) < 1e-6, "平时 = 基础概率")
	p["since_hi"] = Defs.PITY_HI - 1
	ok(Store.odds_now()[2] == 0.0 and Store.pity()["hi_left"] == 1, "第 %d 抽只出天 / 神" % Defs.PITY_HI)
	p["since_hi"] = 5
	p["since_top"] = Defs.SOFT_TOP - 1
	ok(absf(float(Store.odds_now()[4]) - float(Defs.ODDS[4]) - Defs.SOFT_STEP) < 1e-6 and Store.pity()["soft"], "第 %d 抽起神阶概率逐抽加" % Defs.SOFT_TOP)
	p["since_top"] = Defs.PITY_TOP - 1
	ok(Store.odds_now()[4] == 100.0 and Store.pity()["top_left"] == 1, "第 %d 抽必出神阶" % Defs.PITY_TOP)


# ---------- 觉醒 ----------

static func _t_awaken() -> void:
	print("== 觉醒碎片")
	fresh()
	var id := "tayun_bu"
	var rows: Array = []
	for i in 12:
		var g := Store._gain(id)
		rows.append([g["outcome"], g["aw"], g["cnt"]])
	ok(rows[0] == ["new", 0, 1] and rows.slice(1).all(func(r: Array) -> bool: return r[0] == "copy" and r[1] == 0), "得到多少份都不加觉醒", str(rows))
	ok(Store.cnt(id) == 12, "每份重复都加可用份数")
	Profile.data()["shards"] = 599 + 2000
	var paid: Array = []
	for i in 4:
		var was := Profile.shards()
		ok(Store.awaken(id) == "", "凡阶第 %d 招" % (i + 1), Store.last_err)
		paid.append(was - Profile.shards())
	ok(paid == [60, 120, 180, 240] and Store.cnt(id) == 12, "凡阶四招 60 / 120 / 180 / 240，不动份数", str(paid))
	ok(Store.awaken(id) != "" and Profile.shards() == 1999, "满了不再收")
	for i in 3:
		Store.awaken("hualong")
	ok(Store.aw("hualong") == 3 and Profile.shards() == 799 and not Store.can_awaken("hualong"), "同一种碎片点神阶，差一个也不行", str(Profile.shards()))
	ok(Store.awaken("hualong") != "" and Store.aw("hualong") == 3 and Profile.shards() == 799, "不够时什么都不扣")
	Profile.data()["shards"] = 800
	ok(Store.awaken("hualong") == "" and Profile.shards() == 0, "够了就能点满")
	ok(Store.skill_awakened(id, 3) and not Store.skill_awakened("jingang_fozhang", 0), "按招觉醒")


static func _t_rate_up() -> void:
	print("== 神阶定向")
	fresh()
	ok(Store.rate_up_id() == "", "神阶只开放一枚时没有定向")
	Defs._released[4] = ["hualong", "chiya_longshi"]
	ok(Store.rate_up_id() == "hualong", "有第二枚神阶、本命是神阶 → 定向本命")
	Store.seed_rng(99)
	_rich(200000000)
	var n := [0, 0]
	for b in 20000:
		for it: Dictionary in Store.draw(10):
			if int(it["tier"]) == 4:
				n[0] += 1
				n[1] += 1 if it["id"] == "hualong" else 0
	var got := float(n[1]) / float(n[0])
	var want := Defs.RATE_UP + (1.0 - Defs.RATE_UP) * 0.5
	ok(absf(got - want) < 0.05, "定向的出现率 ≈ %.3f" % want, "%.3f（%d 次神阶）" % [got, n[0]])
	Defs._released.clear()


# ---------- 绑定 ----------

static func _t_bind() -> void:
	print("== 带上")
	fresh()
	Store.grant("tayun_bu", 1, 0, false, 2)
	Store.grant("rongyan_bengquan", 1, 0, false, 0)
	Store.grant("liuli_huti", 1, 0, false, 1)
	ok(Store.replace_warning("hualong", "tayun_bu") == "化龙一份多的都没有，换下来想再带，得重新去弄", Store.replace_warning("hualong", "tayun_bu"))
	ok(Store.replace_warning("tayun_bu", "hualong").contains("剩余 2 份"), Store.replace_warning("tayun_bu", "hualong"))
	ok(Store.replace_warning("", "tayun_bu") == "" and Store.replace_warning("hualong", "hualong") == "", "不是替换就没有提醒")
	ok(Store.bind("tayun_bu") != "" and Store.last_replace and Store.bound_id() == "hualong" and Store.cnt("tayun_bu") == 2, "没确认不替换：" + Store.last_err)
	ok(Store.bind("tayun_bu", true) == "" and Store.bound_id() == "tayun_bu" and Store.cnt("tayun_bu") == 1, "确认后替换，花 1 份")
	ok(Store.bind("hualong", true) == Defs.NO_COPY_HINT and Store.bound_id() == "tayun_bu", "化龙没备份，换不回来：" + Store.last_err)
	ok(Store.bind("tayun_bu") == Defs.BOUND_HINT and Store.bind("nope") != "" and Store.bind("zhusha_pilidan") != "", "已是本命 / 不认识 / 没得到都拒绝")
	Store.unequip()
	ok(Store.bound_id() == "" and Store.bind("tayun_bu") == "" and Store.cnt("tayun_bu") == 0 and Store.aw("tayun_bu") == 0, "没有本命时直接带上；用掉份数不影响觉醒")


# ---------- 名录 ----------

static func _t_roster() -> void:
	print("== 名录")
	var cnt := [0, 0, 0, 0, 0, 0]
	var seen := {}
	var dup := false
	var types := {}
	for t: Array in Defs.TYPES:
		types[t[0]] = 0
	var bad_type := 0
	var no_icon: Array = []
	var playable: Array = []
	for e: Dictionary in Defs.ROSTER:
		for k: String in ["id", "name", "sub", "tier", "type", "icon", "def"]:
			if not e.has(k):
				ok(false, "名录条目缺字段", "%s %s" % [e.get("id", "?"), k])
		cnt[int(e["tier"])] += 1
		if seen.has(e["id"]):
			dup = true
		seen[e["id"]] = true
		if types.has(e["type"]):
			types[e["type"]] = int(types[e["type"]]) + 1
		else:
			bad_type += 1
		if not ResourceLoader.exists(str(e["icon"])):
			no_icon.append(e["id"])
		if Defs.playable(str(e["id"])):
			playable.append(e["id"])
	ok(Defs.ROSTER.size() == 49, "名录 49 枚", str(Defs.ROSTER.size()))
	ok(cnt == [12, 13, 11, 8, 4, 1], "品阶数量 凡12 灵13 玄11 天8 神4 帝1", str(cnt))
	ok(not dup, "id 不重复")
	ok(bad_type == 0, "类型都在 TYPES 里", str(types))
	ok(no_icon.is_empty(), "49 张图标都导入了", str(no_icon))
	ok(playable.size() == 29 and playable.has("leishen_zeus"), "已做好的 29 枚（含雷神）", str(playable.size()))
	var rel: Array = []
	for t in 6:
		rel.append(Defs.released_ids(t).size())
	ok(rel == [12, 13, 1, 1, 1, 0], "启灵池每阶已开放数", str(rel))
	ok(Defs.source_text("leishen_zeus") == Defs.NOT_OPEN and Defs.source_text("hualong") == "抽传承", "来源文字：雷神暂未开放、化龙只能抽传承")
	var dd := Defs.get_def("hualong")
	ok((dd.get("skills", []) as Array).size() == 4 and float(dd.get("dur", 0.0)) == 15.0, "化龙 def：四技能、时长 15")
	ok(Defs.get_def("chiya_longshi").is_empty() and Defs.get_def("nope").is_empty(), "未开放 / 不认识的 def 为空")
	ok(Defs.tier_of("hualong") == 4 and Defs.type_of("hualong") == "beast" and Defs.entry("hualong")["sub"] == "青龙游身", "化龙：神阶 / 兽 / 副名青龙游身")
	var s := 0
	for t: Array in Defs.TYPES:
		s += Defs.by_type(str(t[0])).size()
	ok(s == 49 and Defs.by_type("all").size() == 49 and Defs.by_type("").size() == 49, "按类型分完 = 49")
	var s2 := 0
	for t in 6:
		s2 += Defs.by_tier(t).size()
	ok(s2 == 49 and Defs.by_tier(6).is_empty() and Defs.by_tier(-1).is_empty(), "按品阶分完 = 49，越界为空")
	ok(Defs.TIERS.size() == 6 and Defs.TIERS[4]["name"] == "神阶" and Defs.TIERS[5]["name"] == "帝阶" and Defs.TIERS[0]["col"] is Color, "TIERS 6 档，带 name / col")
	# 2026-12-07 帝阶：不进启灵池（ODDS 只有 5 项）、只有雷神宙斯一枚
	ok(Defs.DRAW_TOP == 4 and Defs.APEX_TIER == 5 and Defs.APEX_TIER == Defs.TIERS.size() - 1 and Defs.ODDS.size() == Defs.DRAW_TOP + 1
			and Defs.ids_by_tier(Defs.APEX_TIER) == ["leishen_zeus"] and Defs.tier_of("leishen_zeus") == 5 and Defs.ROSTER[48]["id"] == "leishen_zeus",
			"帝阶：DRAW_TOP 4 / APEX_TIER 5、ODDS 只有 5 项、名录第 49 条（下标 48）= 雷神宙斯", str(Defs.ids_by_tier(Defs.APEX_TIER)))
	ok(Defs.skill_row("hualong", 0)["name"] == "龙息" and Defs.skill_row("hualong", 3)["finisher"] == true
			and Defs.skill_row("chiya_longshi", 2)["name"] == "技能未公布" and Defs.skill_row("chiya_longshi", 2)["unlock"] == int(Defs.UNLOCK[2]), "skill_row：化龙读 def，未开放写「技能未公布」")
	# 和 roster.json 逐项对
	var f := FileAccess.open("res://_tasks/inherit/roster.json", FileAccess.READ)
	if f != null:
		var js: Variant = JSON.parse_string(f.get_as_text())
		var diff := 0
		if js is Array and (js as Array).size() == Defs.ROSTER.size():
			for i in (js as Array).size():
				var a: Dictionary = (js as Array)[i]
				var b: Dictionary = Defs.ROSTER[i]
				if a["id"] != b["id"] or a["name"] != b["name"] or int(a["tier"]) != int(b["tier"]) or a["type"] != b["type"] \
						or a["icon"] != b["icon"] or str(a.get("sub", "")) != b["sub"] or str(a.get("def", "")) != b["def"]:
					diff += 1
					info("不一致：%s" % a["id"])
		else:
			diff = 999
		ok(diff == 0, "ROSTER 和 roster.json 逐项一致")


# ---------- 熟练度曲线 ----------

static func _t_curve() -> void:
	print("== 熟练度曲线（按 %d 经验 / 小时）" % int(Defs.XP_REF_PER_H))
	info("Lv  升下一级   累计到本级   小时   伤害   PvP    解锁 / 里程碑")
	var mono := true
	var cum := 0
	var hrs := {}
	for l in range(1, Defs.MAX_LV + 1):
		var need := Defs.xp_need(l)
		if l > 1 and need <= Defs.xp_need(l - 1):
			mono = false
		var tag := ""
		for i in 4:
			if int(Defs.UNLOCK[i]) == l:
				tag += "解锁 " + str(Defs.SKILL_KEYS[i]) + " "
		for m: Array in Defs.MILESTONES:
			if int(m[0]) == l:
				tag += str(m[1]) + " "
		var h := float(cum) / Defs.XP_REF_PER_H
		hrs[l] = h
		info("%2d  %8s   %10d   %5.2f  %4.2f   %4.2f   %s" % [l, "-" if l >= Defs.MAX_LV else str(need), cum, h, Defs.dmg_at(l), Defs.dmg_at(l, true), tag])
		if cum != Defs.xp_total(l):
			mono = false
		cum += need
	ok(Defs.xp_need(1) == 300 and Defs.xp_need(2) == 336 and mono, "need(1) = 300、逐级递增、累计和 xp_total 一致")
	ok(absf(float(hrs[5]) - 0.33) < 0.05 and absf(float(hrs[10]) - 1.03) < 0.1 and absf(float(hrs[15]) - 2.26) < 0.15
			and absf(float(hrs[20]) - 4.43) < 0.2 and absf(float(hrs[30]) - 14.97) < 0.6,
			"时长：Lv5 %.2f h、Lv10 %.2f h、Lv15 %.2f h、Lv20 %.2f h、Lv30 %.2f h（DESIGN 写 0.3 / 1 / 2.2 / 4.3 / 14.5）" % [hrs[5], hrs[10], hrs[15], hrs[20], hrs[30]])
	ok(Defs.kill_exp(1.0) == 10 and Defs.kill_exp(0.9) == 9 and Defs.kill_exp(2.4) == 24 and Defs.kill_exp(3.0) == 30
			and Defs.kill_exp(14.0, true) == 280 and Defs.kill_exp(5.0) == 50 and Defs.kill_exp(1.0, false, true) == 3 and Defs.kill_exp(-2.0) == 0,
			"击杀经验：普通 10 / 浮空 9 / 巨型 24 / 精英 30 / Boss 280 / AI 修士 50 / 压制 ×0.25")


## 从 a 级升到 b 级途中新解锁的技能下标（照 UNLOCK）
static func _unl(a: int, b: int) -> Array:
	var out: Array = []
	for i in 4:
		if int(Defs.UNLOCK[i]) > a and int(Defs.UNLOCK[i]) <= b:
			out.append(i)
	return out


static func _t_add_exp() -> void:
	print("== 熟练经验")
	fresh()
	var id := "hualong"
	var r := Store.add_exp(id, float(Defs.xp_total(5)))
	ok(r["lv0"] == 1 and r["lv1"] == 5 and r["unlocked"] == _unl(1, 5) and Store.xp(id) == 0.0, "Lv1 + %d → Lv5、解锁 %s" % [Defs.xp_total(5), str(_unl(1, 5))], str(r))
	r = Store.add_exp(id, float(Defs.xp_need(5) + Defs.xp_need(6)) + 10.5)
	ok(r["lv1"] == 7 and absf(Store.xp(id) - 10.5) < 1e-6, "溢出接着升：Lv5 → Lv7 余 10.5", str(r))
	ok(absf(Store.lv_frac(id) - 10.5 / float(Defs.xp_need(7))) < 1e-6, "lv_frac")
	r = Store.add_exp(id, 1.0e12)
	ok(r["lv1"] == 30 and r["unlocked"] == _unl(7, 30) and r["milestones"] == [20, 25, 30] and Store.xp(id) == 0.0 and Store.lv_frac(id) == 1.0,
			"一次给很多 → 满级、解锁 %s、跨过三个里程碑" % str(_unl(7, 30)), str(r))
	ok(absf(float(r["gained"]) - float(Defs.xp_total(30) - Defs.xp_total(7)) + 10.5) < 1e-3, "满级多出来的不算 gained", "%.1f" % float(r["gained"]))
	r = Store.add_exp(id, 500.0)
	ok(r["lv1"] == 30 and float(r["gained"]) == 0.0, "满级后不再涨")
	fresh()
	Store.add_exp(id, 100.0)
	Store.add_exp(id, -50.0)
	Store.add_exp(id, NAN)
	ok(Store.lv(id) == 1 and Store.xp(id) == 100.0, "负数 / NaN 不算")
	r = Store.add_exp("tayun_bu", 9999.0)
	ok(r["lv0"] == 0 and r["lv1"] == 0 and not Store.is_owned("tayun_bu"), "没拥有的不记")


static func _t_unlock_dmg() -> void:
	print("== 解锁等级 / 伤害 / 里程碑")
	var good := true
	for l in range(1, 31):
		fresh()
		Store.grant("hualong", l, 0)
		var got := ""
		var want := ""
		for i in 4:
			got += "1" if Store.skill_unlocked("hualong", i) else "0"
			want += "1" if l >= int(Defs.UNLOCK[i]) else "0"
		if got != want:
			good = false
			info("Lv%d：%s ≠ %s" % [l, got, want])
	ok(good, "Lv%d E、Lv%d Z、Lv%d Q、Lv%d R 逐级核对（Lv1..30）" % Defs.UNLOCK)
	ok(Store.unlock_lv("hualong", 0) == 1 and Store.unlock_lv("hualong", 3) == int(Defs.UNLOCK[3]) and Store.unlock_lv("tayun_bu", 1) == int(Defs.UNLOCK[1]) and not Store.skill_unlocked("hualong", 4),
			"unlock_lv 默认表、越界下标不解锁")
	var rows: Array = []
	var expect := {1: [1.0, 1.0], 5: [1.08, 1.08], 10: [1.18, 1.18], 15: [1.28, 1.28], 16: [1.30, 1.30], 20: [1.38, 1.30], 25: [1.48, 1.30], 30: [1.58, 1.30]}
	var dgood := true
	for l: int in expect.keys():
		fresh()
		Store.grant("hualong", l, 0)
		var pve := Store.dmg_mult("hualong")
		var pvp := Store.dmg_mult("hualong", true)
		rows.append("Lv%d %.2f/%.2f" % [l, pve, pvp])
		if absf(pve - float(expect[l][0])) > 1e-6 or absf(pvp - float(expect[l][1])) > 1e-6:
			dgood = false
	ok(dgood, "伤害 1 + 0.02 × (Lv − 1)，PvP 封顶 +30%", " ".join(rows))
	ok(Store.dmg_mult("tayun_bu") == 1.0 and Store.dmg_mult("nope", true) == 1.0, "没拥有 / 不认识 = 1")
	fresh()
	Store.grant("hualong", 19, 0)
	var a := [Store.dur_bonus("hualong"), Store.cd_mult("hualong"), Store.perfect("hualong")]
	Store.grant("hualong", 20, 0)
	var b := [Store.dur_bonus("hualong"), Store.cd_mult("hualong")]
	Store.grant("hualong", 25, 0)
	var c := [Store.cd_mult("hualong"), Store.perfect("hualong")]
	Store.grant("hualong", 30, 0)
	ok(a == [0.0, 1.0, false] and b == [2.0, 1.0] and c == [0.9, false] and Store.perfect("hualong"), "里程碑：Lv20 时长 +2、Lv25 冷却 ×0.9、Lv30 圆满")


# ---------- 历练锁 / 结算 / 红点 ----------

static func _t_lock() -> void:
	print("== 历练中（Profile.live 不为空）")
	fresh()
	Store.grant("tayun_bu", 1, 0, false, 1)
	_rich(1000)
	Profile.data()["live"] = {"gear": [], "carry": []}
	ok(Store.draw(1).is_empty() and Store.last_err == Store.LOCK_DRAW and Profile.diamonds() == 1000, "启灵拒绝：" + Store.last_err)
	ok(Store.bind("tayun_bu", true) == Store.LOCK_EQUIP and Store.unequip() == Store.LOCK_EQUIP and Store.bound_id() == "hualong" and Store.cnt("tayun_bu") == 1, "换本命拒绝：" + Store.LOCK_EQUIP)
	Store.add_exp("hualong", 400.0)
	ok(Store.lv("hualong") == 2, "熟练经验局内照样能记")
	Profile.data()["live"] = null
	ok(Store.draw(1).size() == 1, "出来以后能启灵")


static func _t_settle() -> void:
	print("== 一局结算")
	fresh()
	ok(Store.settle("hualong", 350.0)["exp"]["lv1"] == 2 and Store.lv("hualong") == 2, "熟练经验全收")
	ok(Store.settle("", 999.0)["exp"]["lv1"] == 0, "没用传承的局不记")


static func _t_news() -> void:
	print("== 红点")
	fresh()
	Store.clear_all_new()
	_rich(99)
	ok(not Store.has_news(), "不够一抽不亮")
	_rich(300)
	ok(Store.has_news(), "够抽了亮")
	Store.mark_seen()
	ok(not Store.has_news(), "看过启灵页就灭")
	_rich(400)
	ok(Store.draw_news(), "又攒了再亮")
	Store._gain("tayun_bu")
	ok(Store.is_new("tayun_bu") and Store.any_new(), "新得的标新")
	Store.clear_new("tayun_bu")
	ok(not Store.is_new("tayun_bu"), "看过就消")


# ---------- 存读档 ----------

static func _load_file() -> void:
	Profile._d = {}
	Profile.data()
	Store.data()


static func _write(d: Dictionary) -> void:
	var f := FileAccess.open(SIM_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f = null


static func _t_roundtrip() -> void:
	print("== 存读档往返")
	_rm()
	Store.autosave = true
	_load_file()
	_rich(1000)
	Store.draw(10)
	Store.add_exp("hualong", 1234.5)
	var snap: Dictionary = Store.data().duplicate(true)
	_load_file()
	ok(Store.data() == snap, "读回来和存进去的一样（%d 枚传承）" % (snap["owned"] as Dictionary).size())
	ok(typeof(Store.data()["draws"]) == TYPE_INT and typeof(Store.owned("hualong")["n"]) == TYPE_INT and typeof(Store.owned("hualong")["xp"]) == TYPE_FLOAT, "计数读回来是 int，经验是 float")
	ok(Profile.diamonds() == 0, "星钻也存住了")


static func _t_junk() -> void:
	print("== 坏数据")
	var junk := Profile._fresh()
	junk["inherit"] = {"owned": {"hualong": {"n": -3.0, "cnt": -2.0, "lv": 99.0, "xp": -5.0, "aw": 9.0, "new": "yes"},
			"ghost_id": {"n": 2.0, "lv": 4.0}, "liuxia_fuxianling": "bad", "tayun_bu": {"lv": 3.0, "xp": 1e9}},
			"bound": "ghost_id", "pity": {"since_hi": 999.0, "since_top": -4.0}, "draws": -1, "granted": true}
	_write(junk)
	_load_file()
	var o := Store.owned("hualong")
	# AWK-01 起觉醒花碎片，不再从累计次数倒推，所以次数只夹到至少 1
	ok(o["cnt"] == 0 and o["n"] == 1 and o["aw"] == 4 and o["lv"] == 30 and o["xp"] == 0.0 and o["new"] == false, "坏字段夹回范围，累计次数和觉醒各管各的", str(o))
	ok(Store.collect_count() == 2 and not Store.is_owned("ghost_id") and not Store.is_owned("liuxia_fuxianling") and Store.bound_id() == "", "不认识的 id 不算、坏条目丢掉")
	var p := Store.pity()
	ok(p["since_hi"] == Defs.PITY_HI - 1 and p["since_top"] == 0 and p["draws"] == 0, "保底计数夹回范围", str(p))
	junk["inherit"] = "garbage"
	_write(junk)
	_load_file()
	ok(Store.bound_id() == "hualong", "inherit 不是字典 → 当新号")


static func _t_cmdline() -> void:
	print("== 自检开关")
	fresh()
	info(Store.apply_cmdline(PackedStringArray(["--inherit-max", "--inherit-grant=liuxia_fuxianling:12:2", "--inherit-grant=nope:3", "--inherit-grant=tayun_bu:2:1:7", "--inherit-mats=50", "--other"])))
	ok(Store.lv("hualong") == 30 and Store.aw("hualong") == 4 and Store.cnt("hualong") == 99, "--inherit-max：化龙满级满觉醒 ×99")
	ok(Store.lv("liuxia_fuxianling") == 12 and Store.aw("liuxia_fuxianling") == 2 and Store.cnt("liuxia_fuxianling") == 1 and not Store.is_owned("nope"), "--inherit-grant=id:lv:aw")
	ok(Store.cnt("tayun_bu") == 7 and Store.bound_id() == "tayun_bu", "--inherit-grant=id:lv:aw:cnt")
	ok(Profile.diamonds() == 50, "--inherit-mats=n 设星钻")
	Store.apply_cmdline(PackedStringArray(["--inherit-draws=12"]))
	ok(Store.draw_max() == 10 and Profile.diamonds() == 1200, "--inherit-draws=n")
	ok(Store.apply_cmdline(PackedStringArray(["--raid-shot"])) == "", "没有开关 → 什么都不做")
