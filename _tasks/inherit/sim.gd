extends SceneTree
## 上古传承 数据 / 存档层自检（无界面）。用法：
##   Godot --headless --path . -s res://_tasks/inherit/sim.gd
## 存读档改到 user://xiuxian_profile_inhsim.json（Profile.path_override），不碰玩家的档，跑完删掉。
## 内容：名录核对 → 见面礼 → 首抽保底 → 基础概率 10 万次 → 含保底的实际概率 10 万次（对 Markov 链理论值）→ 连抽保底
## → 十连保底 → 天灵加持 → 重复觉醒顺序 → 合成 / 融合 / 分解 → 熟练曲线表 / 解锁 / 伤害 → 历练锁 → 结算 → 存读档往返 → 老存档迁移 / 坏数据
## → 掉落表估算 → 份数（老存档 spare 迁移）→ §十四 本命传承（吃下绑定 / 替换 / 永久 / eq → bound 迁移）/ 统一碎片（折算迁移、合成价、五合一份数、分解一成）
## / 稀缺度对标（综合概率、econ_model 的同一套产出表）。每条 PASS / FAIL，最后一行「[inh-sim] bad=N」。

const Profile := preload("res://scripts/raid_profile.gd")
const Defs := preload("res://scripts/inherit/inherit_defs.gd")
const Store := preload("res://scripts/inherit/inherit_store.gd")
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
	Store.seed_rng(20261126)
	_t_roster()
	_t_fresh()
	_t_first()
	_t_base_odds()
	_t_effective()
	_t_hard_pity()
	_t_ten()
	_t_boost()
	_t_boost_skip()
	_t_rate_up()
	_t_news()
	_t_mats_check()
	_t_awaken_order()
	_t_synth()
	_t_fuse()
	_t_decompose()
	_t_curve()
	_t_add_exp()
	_t_unlock_dmg()
	_t_lock()
	_t_settle()
	_t_odds_now()
	_t_unknown_idem()
	_t_cmdline()
	_t_roundtrip()
	_t_migrate()
	_t_drops()
	_t_copies()
	_t_copy_migrate()
	_t_bind()
	_t_bind_migrate()
	_t_shard_migrate()
	_t_shard_x10()
	_t_scarcity()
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


static func _pct(a: Array, n: int) -> String:
	var s: Array = []
	for v: Variant in a:
		s.append("%6.2f" % (100.0 * float(v) / float(maxi(n, 1))))
	return " / ".join(s)


static func _sci(x: float) -> String:
	if x <= 0.0:
		return "0"
	var e := floori(log(x) / log(10.0))
	return "%.2f×10^%d" % [x / pow(10.0, float(e)), e]


## n 抽要的材料（一抽 = Defs.DRAW_COST）
static func _mats(n: int, guhun := 0) -> Dictionary:
	var d := {"guhun": guhun}
	for k: String in Defs.DRAW_COST.keys():
		d[k] = int(Defs.DRAW_COST[k]) * n
	return d


static func _fmt(a: Array) -> String:
	var s: Array = []
	for v: Variant in a:
		s.append("%6.2f" % float(v))
	return " / ".join(s)


## 老的五阶期望值补到现在的阶数（2026-12-07 帝阶：存档的 shard_tiers 多了一格，局内 / 老档里没有帝阶碎片 → 补 0）
static func _pad(a: Array) -> Array:
	var o := a.duplicate()
	while o.size() < Defs.TIERS.size():
		o.append(0)
	return o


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
	ok(playable == ["hualong"], "只有化龙可用", str(playable))
	var dd := Defs.get_def("hualong")
	ok((dd.get("skills", []) as Array).size() == 4 and float(dd.get("dur", 0.0)) == 15.0, "化龙 def：四技能、时长 15")
	ok(Defs.get_def("liuxia_fuxianling").is_empty() and Defs.get_def("nope").is_empty(), "未开放 / 不认识的 def 为空")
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
	# 2026-12-07 帝阶：不进启灵池（ODDS 只有 5 项）、局内不掉帝阶碎片（SHARD_TIER 只有 5 列）、只有雷神宙斯一枚
	ok(Defs.DRAW_TOP == 4 and Defs.APEX_TIER == 5 and Defs.APEX_TIER == Defs.TIERS.size() - 1 and Defs.ODDS.size() == Defs.DRAW_TOP + 1
			and Defs.ids_by_tier(Defs.APEX_TIER) == ["leishen_zeus"] and Defs.tier_of("leishen_zeus") == 5 and Defs.ROSTER[48]["id"] == "leishen_zeus",
			"帝阶：DRAW_TOP 4 / APEX_TIER 5、ODDS 只有 5 项、名录第 49 条（下标 48）= 雷神宙斯", str(Defs.ids_by_tier(Defs.APEX_TIER)))
	ok(Defs.SYNTH_COST.size() == 6 and Defs.DUP_SHARDS.size() == 6 and Defs.FUSE_COST.size() == 5 and Defs.SHARD_V2_RATE.size() == 6, "按品阶的表都补到帝阶（合成 / 分解 6 项、融合 5 项）")
	ok(Defs.skill_row("hualong", 0)["name"] == "龙息" and Defs.skill_row("hualong", 3)["finisher"] == true
			and Defs.skill_row("tayun_bu", 2)["name"] == "技能待参悟" and Defs.skill_row("tayun_bu", 2)["unlock"] == int(Defs.UNLOCK[2]), "skill_row：化龙读 def，未开放写「技能待参悟」")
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


# ---------- 见面礼 ----------

static func _t_fresh() -> void:
	print("== 新档见面礼")
	fresh()
	var o := Store.owned("hualong")
	ok(o.get("lv") == 1 and o.get("aw") == 0 and o.get("n") == 1 and o.get("cnt") == int(Defs.STARTER["cnt"]) and o.get("cnt") == 0 and o.get("perm") == false
			and not o.has("spare"), "化龙 Lv1 觉醒 0/4、×0 份（§十四 不送份数）、不是永久、没有 spare 键", str(o))
	ok(Store.equipped() == "hualong" and Store.bound_id() == "hualong" and Store.is_bound("hualong") and str(Store.data()["bound"]) == "hualong",
			"化龙已是本命传承（bound；老名字 equipped() 一样）")
	var st: Dictionary = Defs.STARTER["mats"]
	ok(Store.mat("shougu") == int(st["shougu"]) and Store.mat("lingjing") == int(st["lingjing"]) and Store.mat("guhun") == 1 and st["shougu"] == int(Defs.DRAW_COST["shougu"]) * 10
			and st["lingjing"] == int(Defs.DRAW_COST["lingjing"]) * 10, "仙缘：刚好一次十连 + 古魂 1", str(st))
	ok(Store.shards() == 0 and Store.shard_arr() == _pad([0, 0, 0, 0, 0]) and not Store.data().has("shards") and not Store.data().has("shard"),
			"各阶碎片都是 0（shard_tiers，含帝阶共 %d 格）、没有老的 shards / shard 键" % Store.shard_arr().size())
	ok(Store.draw_max() == 10 and Store.boost_avail() == 1, "一键放入：启灵 ×10、古魂 ×1")
	ok(Store.collect_count() == 1 and Store.has_news() and bool(Store.pity()["first"]), "收集 1/49、有红点、首抽未用")
	Store._ref = {}      # 逼它再核对一次：granted 在，不重发
	Store.data()
	ok(Store.mat("shougu") == int(st["shougu"]) and Store.collect_count() == 1, "再读一次不重发")


# ---------- 首抽保底 ----------

static func _t_first() -> void:
	print("== 新手首抽")
	var bad1 := 0
	var bad10 := 0
	var hist := [0, 0, 0, 0, 0]
	for s in 2000:
		fresh()
		Store.seed_rng(1000 + s)
		var r := Store.draw(1, 0) if s % 2 == 0 else Store.draw(10, 1 if s % 4 == 1 else 0)
		if r.is_empty():
			bad1 += 1
			continue
		var t := int(r[0]["tier"])
		hist[t] += 1
		if t < Defs.FIRST_MIN_TIER or r[0]["pity"] != "first":
			bad1 += 1
		for j in range(1, r.size()):
			if r[j]["pity"] == "first":
				bad10 += 1
	ok(bad1 == 0, "2000 个新档：第一抽都是天阶以上（单抽 / 十连 / 加持）", "天 %d 神 %d" % [hist[3], hist[4]])
	ok(bad10 == 0, "首抽保底只管第一张")
	var w4 := float(Defs.ODDS[4]) / (float(Defs.ODDS[3]) + float(Defs.ODDS[4]))
	ok(absf(float(hist[4]) / 2000.0 - w4) < 0.03, "首抽里神阶约 %.3f（= 神 / (天 + 神)）" % w4, "%.3f" % (float(hist[4]) / 2000.0))
	Store.seed_rng(20261126)


# ---------- 基础概率 ----------

static func _t_base_odds() -> void:
	print("== 基础概率（不看保底，10 万次）")
	const N := 100000
	var h := [0, 0, 0, 0, 0]
	for i in N:
		h[Store.roll_base(false)] += 1
	info("设定  " + _fmt(Defs.ODDS))
	info("实测  " + _pct(h, N))
	var good := true
	for t in 5:
		var p := float(Defs.ODDS[t]) / 100.0
		var sd := sqrt(p * (1.0 - p) / float(N))
		if absf(float(h[t]) / float(N) - p) > 4.5 * sd:
			good = false
	ok(good, "各阶都在 4.5 个标准差内")
	var hb := [0, 0, 0, 0, 0]
	for i in N:
		hb[Store.roll_base(true)] += 1
	var exp_b: Array = [0.0]
	for t in range(1, 5):
		exp_b.append(float(Defs.ODDS[t]) * 100.0 / (100.0 - float(Defs.ODDS[0])))
	info("加持设定 " + _fmt(exp_b))
	info("加持实测 " + _pct(hb, N))
	var good_b: bool = int(hb[0]) == 0
	for t in range(1, 5):
		var p := float(exp_b[t]) / 100.0
		if absf(float(hb[t]) / float(N) - p) > 4.5 * sqrt(p * (1.0 - p) / float(N)):
			good_b = false
	ok(good_b, "天灵加持：不出凡阶，其余按比例放大")


# ---------- 含保底的实际概率 ----------

## 理论值（精确，不靠模拟）：状态 (since_hi, since_top) 的 Markov 链每出一次神阶就回到 (0, 0)，按更新报酬定理
## 长期每抽各阶概率 = 一个「神阶周期」里各阶的期望张数 / 周期的期望长度。周期里 since_top 每抽 +1，只要逐抽推 since_hi 的分布。
static func _theory() -> Dictionary:
	var H := Defs.PITY_HI
	var f := PackedFloat64Array()      # 第 k 抽开始时、还没出神阶、since_hi = h 的概率
	f.resize(H)
	f[0] = 1.0
	var cnt := [0.0, 0.0, 0.0, 0.0, 0.0]
	var length := 0.0
	var forced_hi := 0.0
	var forced_top := 0.0
	var soft := 0.0
	for k in Defs.PITY_TOP:
		var nx := PackedFloat64Array()
		nx.resize(H)
		for hh in H:
			var m := f[hh]
			if m <= 0.0:
				continue
			var p: Array = Store._dist(false, hh + 1, k + 1, false, 0)["p"]
			length += m
			for t in 5:
				cnt[t] += m * float(p[t]) / 100.0
			if k + 1 >= Defs.PITY_TOP:
				forced_top += m
			elif hh + 1 >= Defs.PITY_HI:
				forced_hi += m
			if k + 1 >= Defs.SOFT_TOP:
				soft += m
			nx[0] += m * float(p[3]) / 100.0
			if hh + 1 < H:
				nx[hh + 1] += m * (float(p[0]) + float(p[1]) + float(p[2])) / 100.0
		f = nx
	var rate: Array = []
	for t in 5:
		rate.append(100.0 * float(cnt[t]) / length)
	return {"rate": rate, "cycle": length, "forced_hi": forced_hi / length, "forced_top": forced_top / length, "soft": soft / length,
			"reach_top": forced_top}


static func _t_effective() -> void:
	print("== 含保底的实际概率（10 万次单抽）")
	const N := 100000
	fresh()
	Store.seed_rng(777)
	Store.add_mats(_mats(N))
	var h := [0, 0, 0, 0, 0]
	var why := {}
	var gap_hi := 0
	var gap_top := 0
	var max_hi := 0
	var max_top := 0
	var top_at: Array = []        # 每次出神阶时是距上次的第几抽
	var seq_bad := 0
	var last_aw := {}            # id → 上一次的 aw（-1 = 没有）
	var last_cnt := {}           # id → 上一次之后的份数
	var cnt_bad := 0
	for oid: String in Store.owned_ids():
		last_aw[oid] = Store.aw(oid)      # 见面礼的化龙一开始就有（aw 0、×3 份）
		last_cnt[oid] = Store.cnt(oid)
	var outcome_n := {"new": 0, "awaken": 0, "copy": 0}
	var apex_n := 0              # 2026-12-07：帝阶（tier 5）不进启灵池
	for i in N:
		var r := Store.draw(1, 0)
		if r.size() != 1:
			ok(false, "单抽失败", Store.last_err)
			return
		var c: Dictionary = r[0]
		var t := int(c["tier"])
		if t > Defs.DRAW_TOP or str(c["id"]) == "leishen_zeus":
			apex_n += 1
			continue
		h[t] += 1
		why[c["pity"]] = int(why.get(c["pity"], 0)) + 1
		gap_hi += 1
		gap_top += 1
		if t >= 3:
			max_hi = maxi(max_hi, gap_hi)
			gap_hi = 0
		if t >= 4:
			max_top = maxi(max_top, gap_top)
			top_at.append(gap_top)
			gap_top = 0
		# 同一个 id 的结果顺序：new → awaken 1..4 → copy …；每一份都让份数 +1（2026-11-27 消耗品）
		var id := str(c["id"])
		var prev := int(last_aw.get(id, -1))
		var oc := str(c["outcome"])
		outcome_n[oc] = int(outcome_n.get(oc, 0)) + 1
		var want := "new" if prev < 0 else ("awaken" if prev < 4 else "copy")
		if oc != want or (oc == "awaken" and int(c["aw"]) != prev + 1) or (oc == "copy" and int(c["aw"]) != 4):
			seq_bad += 1
		last_aw[id] = 0 if prev < 0 else mini(prev + 1, 4)
		var want_c := int(last_cnt.get(id, 0)) + 1
		if int(c.get("cnt", -1)) != want_c or int(c.get("spare", -1)) != want_c:
			cnt_bad += 1
		last_cnt[id] = want_c
	max_hi = maxi(max_hi, gap_hi)
	max_top = maxi(max_top, gap_top)
	var th := _theory()
	info("设定（无保底）     " + _fmt(Defs.ODDS))
	info("理论（含保底）     " + _fmt(th["rate"]) + "   （神阶周期期望 %.2f 抽）" % float(th["cycle"]))
	info("实测（含保底）     " + _pct(h, N))
	info("保底触发：%s；理论上每抽被天阶保底强制 %.2f%%、被神阶保底强制 %.3f%%、处在软保底区 %.2f%%"
			% [str(why), 100.0 * float(th["forced_hi"]), 100.0 * float(th["forced_top"]), 100.0 * float(th["soft"])])
	var avg_top := 0.0
	for g: int in top_at:
		avg_top += float(g)
	avg_top /= float(maxi(top_at.size(), 1))
	var soft_n := 0
	for g: int in top_at:
		if g >= Defs.SOFT_TOP:
			soft_n += 1
	info("神阶平均 %.1f 抽一个（理论 %.2f，无保底是 %.0f）；%d 个神阶里 %d 个出在第 %d 抽以后" % [avg_top, float(th["cycle"]), 100.0 / float(Defs.ODDS[4]), top_at.size(), soft_n, Defs.SOFT_TOP])
	info("天阶以上实际 %.2f%%（设定 %.2f%%）；神阶实际 %.2f%%（设定 %.2f%%）" % [100.0 * float(h[3] + h[4]) / N, float(Defs.ODDS[3]) + float(Defs.ODDS[4]), 100.0 * float(h[4]) / N, float(Defs.ODDS[4])])
	var good := true
	for t in 5:
		var p := float(th["rate"][t]) / 100.0
		if absf(float(h[t]) / float(N) - p) > 5.0 * sqrt(p * (1.0 - p) / float(N)) + 0.0005:
			good = false
	ok(good, "实测和理论值一致（5 个标准差内）")
	var eff := Store.effective_odds()
	var same := absf(float(eff["cycle"]) - float(th["cycle"])) < 1e-9
	for t in 5:
		same = same and absf(float(eff["p"][t]) - float(th["rate"][t])) < 1e-9
	ok(same, "Store.effective_odds()（概率公示的综合概率）= 理论值", _fmt(eff["p"]))
	ok(apex_n == 0 and not Store.is_owned("leishen_zeus"), "启灵 %d 万抽不出帝阶（tier 5 不进池）" % int(N / 10000.0), "出了 %d 张" % apex_n)
	ok(max_hi <= Defs.PITY_HI, "没有超过 %d 抽不出天阶以上" % Defs.PITY_HI, "最长 %d" % max_hi)
	ok(max_top <= Defs.PITY_TOP, "没有超过 %d 抽不出神阶" % Defs.PITY_TOP, "最长 %d" % max_top)
	ok(int(why.get("hi", 0)) > 0 and int(why.get("soft", 0)) > 0, "天阶保底 / 神阶软保底都触发过",
			"第 %d 抽硬保底 %d 次：软保底从第 %d 抽起涨，走到硬保底的概率约 %s（下面单测）" % [Defs.PITY_TOP, int(why.get("top", 0)), Defs.SOFT_TOP, _sci(float(th["reach_top"]))])
	ok(seq_bad == 0, "重复的顺序：获得 → 觉醒 1..4 → +1 份 copy（逐抽核对）", str(outcome_n))
	ok(cnt_bad == 0 and Store.cnt("hualong") == int(last_cnt["hualong"]), "每抽到一份份数 +1（结果里的 cnt 逐抽核对；化龙从见面礼的 0 份接着加）", "化龙 ×%d" % Store.cnt("hualong"))
	ok(Store.mat("shougu") == int(Defs.STARTER["mats"]["shougu"]) and Store.mat("lingjing") == int(Defs.STARTER["mats"]["lingjing"]) and int(Store.pity()["draws"]) == N + 0,
			"材料按抽扣（%d + %d）、计数对" % [int(Defs.DRAW_COST["shougu"]), int(Defs.DRAW_COST["lingjing"])], "draws %d" % int(Store.pity()["draws"]))


## 硬保底单测：把计数摆到 PITY_TOP / PITY_HI 那一抽
static func _t_hard_pity() -> void:
	print("== 硬保底（摆计数）")
	fresh()
	Store.seed_rng(808)
	Store.add_mats(_mats(600, 150))
	var top_bad := 0
	var hi_bad := 0
	var p: Dictionary = Store.data()["pity"]
	for i in 300:
		p["since_top"] = Defs.PITY_TOP - 1
		p["since_hi"] = i % Defs.PITY_HI
		var r1 := Store.draw(1, i % 2)
		if r1.is_empty() or int(r1[0]["tier"]) != 4 or r1[0]["pity"] != "top" or int(p["since_top"]) != 0 or int(p["since_hi"]) != 0:
			top_bad += 1
		p["since_top"] = i % 50
		p["since_hi"] = Defs.PITY_HI - 1
		var r2 := Store.draw(1, 0)
		if r2.is_empty() or int(r2[0]["tier"]) < 3 or r2[0]["pity"] != "hi" or int(p["since_hi"]) != 0:
			hi_bad += 1
	ok(top_bad == 0 and hi_bad == 0, "计数摆到第 %d 抽必出神阶、第 %d 抽必出天阶以上（各 300 次），出了以后计数归零" % [Defs.PITY_TOP, Defs.PITY_HI], "%d / %d" % [top_bad, hi_bad])


# ---------- 十连保底 ----------

static func _t_ten() -> void:
	print("== 十连保底（5000 次十连）")
	const B := 5000
	fresh()
	Store.seed_rng(4242)
	Store.add_mats(_mats(10 * B))
	var nomid := 0
	var fired := 0
	var gap_hi := 0
	var gap_top := 0
	var max_hi := 0
	var max_top := 0
	for b in B:
		var r := Store.draw(10, 0)
		if r.size() != 10:
			ok(false, "十连失败", Store.last_err)
			return
		var mid := false
		for c: Dictionary in r:
			var t := int(c["tier"])
			mid = mid or t >= 2
			gap_hi += 1
			gap_top += 1
			if t >= 3:
				max_hi = maxi(max_hi, gap_hi)
				gap_hi = 0
			if t >= 4:
				max_top = maxi(max_top, gap_top)
				gap_top = 0
		if not mid:
			nomid += 1
		if r[9]["pity"] == "ten":
			fired += 1
	var p9 := pow((float(Defs.ODDS[0]) + float(Defs.ODDS[1])) / 100.0, 9.0)
	ok(nomid == 0, "每次十连都有玄阶以上", "十连保底触发 %d 次（%.1f%%，前 9 张全是凡 / 灵的概率约 %.1f%%）" % [fired, 100.0 * fired / B, 100.0 * p9])
	ok(max_hi <= Defs.PITY_HI and max_top <= Defs.PITY_TOP, "十连里天阶 / 神阶保底照样成立", "最长 %d / %d" % [max_hi, max_top])


# ---------- 天灵加持 ----------

static func _t_boost() -> void:
	print("== 天灵加持")
	fresh()
	Store.seed_rng(99)
	Store.add_mats(_mats(20000, 20000))
	var fan := 0
	var flagged := 0
	var refund := 0
	var wasted := 0
	for b in 2000:
		var rr := Store.draw(10, 10)
		refund += Store.last_refund
		for c: Dictionary in rr:
			if int(c["tier"]) == 0:
				fan += 1
			if c["boosted"]:
				flagged += 1
				if str(c["pity"]) in ["first", "hi", "top", "ten"]:
					wasted += 1
	ok(fan == 0 and flagged + refund == 20000 and wasted == 0, "2 万次加持抽：一张凡阶都没有，古魂只落在会出凡阶的抽上",
			"凡 %d，标加持 %d，落在保底抽上 %d，退回 %d" % [fan, flagged, wasted, refund])
	ok(Store.mat("guhun") == 1 + refund, "古魂按实际加持数扣、用不上的退回（剩见面礼那 1 个 + 退回的）", str(Store.mat("guhun")))
	Store.add_mats(_mats(10, 3))
	(Store.data()["pity"] as Dictionary)["since_hi"] = 0
	(Store.data()["pity"] as Dictionary)["since_top"] = 0
	var g0 := Store.mat("guhun")
	var r := Store.draw(10, 3)
	var pattern: Array = []
	for c: Dictionary in r:
		pattern.append(1 if c["boosted"] else 0)
	ok(pattern == [1, 1, 1, 0, 0, 0, 0, 0, 0, 0] and Store.mat("guhun") == g0 - 3, "十连放 3 个古魂：前 3 抽加持、扣 3 个", str(pattern))


## 古魂别白费：首抽 / 天阶保底 / 神阶保底 / 十连保底那几抽本来就不出凡阶，古魂往后挪；没处放的退回
static func _t_boost_skip() -> void:
	print("== 古魂不落在保底抽上")
	fresh()
	Store.seed_rng(31)
	var r := Store.draw(10, 1)
	ok(r.size() == 10 and not bool(r[0]["boosted"]) and str(r[0]["pity"]) == "first" and bool(r[1]["boosted"]) and Store.mat("guhun") == 0 and Store.last_refund == 0,
			"见面礼十连 + 1 古魂：第一抽（首抽保底）不加持，古魂给第二抽", "%s / %s" % [str(r[0]["boosted"]), str(r[1]["boosted"])])
	Store.add_mats(_mats(1, 1))
	(Store.data()["pity"] as Dictionary)["since_hi"] = Defs.PITY_HI - 1
	var r2 := Store.draw(1, 1)
	ok(r2.size() == 1 and not bool(r2[0]["boosted"]) and str(r2[0]["pity"]) == "hi" and Store.mat("guhun") == 1 and Store.last_refund == 1,
			"天阶保底那一抽放了古魂：不加持、古魂退回", "古魂 %d 退 %d" % [Store.mat("guhun"), Store.last_refund])
	Store.add_mats(_mats(1))
	(Store.data()["pity"] as Dictionary)["since_top"] = Defs.PITY_TOP - 1
	var r3 := Store.draw(1, 1)
	ok(r3.size() == 1 and int(r3[0]["tier"]) == 4 and not bool(r3[0]["boosted"]) and Store.mat("guhun") == 1, "神阶保底那一抽：同样退回")


## 定向：抽中神阶时本命的神阶有 RATE_UP 直接是它（再加上照常平均抽到它的那 1/4）
static func _t_rate_up() -> void:
	print("== 神阶定向")
	fresh()
	Store.seed_rng(77)
	Store.add_mats(_mats(9000))
	var own: Dictionary = Store.data()["owned"]
	var p: Dictionary = Store.data()["pity"]
	var hit := 0
	var flag := 0
	const N := 3000
	for i in N:
		(own["hualong"] as Dictionary)["aw"] = 0
		p["since_top"] = Defs.PITY_TOP - 1
		var r := Store.draw(1, 0)
		if str(r[0]["id"]) == "hualong":
			hit += 1
		if bool(r[0].get("rate_up", false)):
			flag += 1
	var want := Defs.RATE_UP + (1.0 - Defs.RATE_UP) / float(Defs.ids_by_tier(4).size())
	var sd := sqrt(want * (1.0 - want) / float(N))
	ok(absf(float(hit) / float(N) - want) < 4.0 * sd, "本命化龙、觉醒没满：神阶里化龙约 %.1f%%" % (want * 100.0), "%.1f%%（定向标记 %d）" % [100.0 * hit / N, flag])
	(own["hualong"] as Dictionary)["aw"] = 4
	hit = 0
	for i in N:
		p["since_top"] = Defs.PITY_TOP - 1
		var r := Store.draw(1, 0)
		if str(r[0]["id"]) == "hualong":
			hit += 1
	# 2026-11-27 消耗品以后：觉醒满了份数照样要吃，定向照旧（不看觉醒进度）
	ok(absf(float(hit) / float(N) - want) < 4.0 * sd and Store.rate_up_id() == "hualong", "觉醒满 4/4：照样定向、神阶里化龙约 %.1f%%" % (want * 100.0), "%.1f%%" % (100.0 * hit / N))
	Store.unequip()
	ok(Store.rate_up_id() == "", "没有本命：不定向")


## 红点：新得未看 / 看过启灵页以后又攒了材料
static func _t_news() -> void:
	print("== 红点")
	fresh()
	ok(Store.has_news() and Store.draw_news(), "新档：有新得、有没看过的材料")
	Store.clear_all_new()
	Store.mark_seen()
	ok(not Store.has_news() and not Store.draw_news() and Store.draw_max() > 0, "看过启灵页、新得也看了：材料够启灵也不亮")
	Store.add_mats({"lingjing": 1})
	ok(Store.draw_news() and Store.has_news(), "又捡了材料：亮")
	Store.mark_seen()
	Store.add_mats({"lingjing": -5})
	ok(not Store.draw_news(), "材料变少不亮")


# ---------- 材料检查 ----------

static func _t_mats_check() -> void:
	print("== 材料不足 / 参数")
	fresh()
	ok(Store.draw(0, 0).is_empty() and Store.last_err != "", "启灵 ×0 拒绝", Store.last_err)
	var r := Store.draw(15, 1)
	ok(r.size() == 10 and Store.mat("shougu") == 0 and Store.mat("lingjing") == 0 and Store.mat("guhun") == 0, "启灵 ×15 夹到 10（见面礼扣光）")
	ok(Store.draw(1, 0).is_empty() and Store.last_err.ends_with("不足"), "材料不够拒绝、不扣", Store.last_err)
	Store.add_mats(_mats(1))
	ok(Store.draw(1, 1).is_empty() and Store.last_err == "古魂不足" and Store.mat("shougu") == int(Defs.DRAW_COST["shougu"]), "古魂不够拒绝、不扣", Store.last_err)
	ok(Store.draw_max() == 1 and Store.boost_avail() == 0, "一键放入跟着材料变：×1、古魂 0")
	ok(Store.draw(1, -5).size() == 1 and Store.draw_max() == 0, "负的加持数当 0")


# ---------- 重复 → 觉醒顺序 ----------

static func _t_awaken_order() -> void:
	print("== 重复 → 觉醒 E → Z → Q → R → +1 份")
	fresh()
	var id := "liuxia_fuxianling"
	Store.add_shard(int(Defs.SYNTH_COST[0]) * 7)
	var outs: Array = []
	var aws: Array = []
	var marks: Array = []
	for i in 7:
		var r := Store.synth(id)
		outs.append(r.get("outcome", "?"))
		aws.append(r.get("aw", -1))
		var m := ""
		for s in 4:
			m += "1" if Store.skill_awakened(id, s) else "0"
		marks.append(m)
	ok(outs == ["new", "awaken", "awaken", "awaken", "awaken", "copy", "copy"], "结果顺序（觉醒满了 = copy）", str(outs))
	ok(aws == [0, 1, 2, 3, 4, 4, 4], "觉醒数", str(aws))
	ok(marks == ["0000", "1000", "1100", "1110", "1111", "1111", "1111"], "按 E Z Q R 依次点亮", str(marks))
	var o := Store.owned(id)
	ok(o["n"] == 7 and o["cnt"] == 7 and o["new"] == true and not o.has("spare"), "得过 7 份、手里 ×7、NEW 还在", str(o))


# ---------- 碎片合成 ----------

static func _t_synth() -> void:
	print("== 碎片合成（§十八 分阶碎片：花本阶碎片，价按品阶；2026-12-07 加帝阶）")
	fresh()
	var good := true
	for t in Defs.TIERS.size():
		var id := str(Defs.ids_by_tier(t)[1 if t == 4 else 0])
		var c := int(Defs.SYNTH_COST[t])
		Store.add_shards(t, c - 1)
		for t2 in Defs.TIERS.size():      # 别的阶塞满：不许拿别阶的碎片顶
			if t2 != t:
				Store.add_shards(t2, 9999)
		var r1 := Store.synth(id)
		var still := Store.shards(t) == c - 1
		Store.add_shards(t, 1)
		var others := Store.shard_total() - Store.shards(t)
		var r2 := Store.synth(id)
		var line := "%s %s：%d 个 → 差一个 %s，够了 %s / 剩 %d（别阶 %d 没动 %s）" % [Defs.tier_name(t), Defs.name_of(id), c, str(r1.get("err", "")), str(r2.get("outcome", r2.get("err"))), Store.shards(t),
				others, str(Store.shard_total() - Store.shards(t) == others)]
		info(line)
		if r1.get("ok", true) or not still or not r2.get("ok", false) or Store.shards(t) != 0 or r2["outcome"] != "new" or int(r2["cost"]) != c \
				or Store.shard_total() - Store.shards(t) != others or not str(r1.get("err", "")).begins_with(Defs.shard_name(t)):
			good = false
		for t2 in Defs.TIERS.size():
			Store.add_shards(t2, -999999)
	var costs: Array = []
	for v: Variant in Defs.SYNTH_COST:
		costs.append(str(int(v)))
	ok(good, "各阶的合成价 %s（Defs.SYNTH_COST，本阶碎片）：差一个拒绝不扣（错误写「X阶碎片不足」）、别阶碎片顶不了，够了扣光得一份" % " / ".join(costs))
	var rising := true
	for t in Defs.SYNTH_COST.size() - 1:
		rising = rising and int(Defs.SYNTH_COST[t + 1]) >= int(Defs.SYNTH_COST[t])
	var x10 := true
	for t in Defs.SYNTH_COST.size():      # §二十五：§十八 的 20 / 25 / 30 / 40 / 50 / 80、分解 2 / 2 / 3 / 4 / 5 / 8 各 ×SHARD_K
		x10 = x10 and int(Defs.SYNTH_COST[t]) == [20, 25, 30, 40, 50, 80][t] * Defs.SHARD_K and int(Defs.DUP_SHARDS[t]) == [2, 2, 3, 4, 5, 8][t] * Defs.SHARD_K
	ok(rising and x10 and int(Defs.SYNTH_COST[0]) >= 100 and int(Defs.SYNTH_COST[4]) <= 1000 and int(Defs.SYNTH_COST[5]) <= 1000,
			"合成价逐阶不降、量级几百个（%s = §十八 ×%d，分解同倍）——稀缺靠高阶碎片的掉率，不靠价" % [" / ".join(costs), Defs.SHARD_K])
	ok(Store.shard_arr().size() == 6 and Store.shards(-1) == Store.shard_total() and Store.shards(7) == Store.shard_total(), "shards(t) 分阶、-1 / 越界 = 合计")
	Store.add_shards(4, int(Defs.SYNTH_COST[4]))
	var r := Store.synth("hualong")
	ok(r.get("outcome") == "awaken" and r.get("aw") == 1 and r.get("cnt") == 1 and Store.cnt("hualong") == 1 and Store.shards(4) == 0, "合成已有的（本命化龙）→ 觉醒下一个、份数 +1（0 → 1）、神阶碎片扣光", str(r))
	ok(not Store.synth("nope").get("ok", true), "不认识的 id 拒绝")
	ok(Defs.shard_name(2) == "玄阶碎片" and Defs.shard_name() == Defs.SHARD_NAME and Defs.shard_name(9) == Defs.SHARD_NAME, "名字：%s / %s" % [Defs.shard_name(0), Defs.shard_name(4)])
	var icons_ok := true
	for t in Defs.TIERS.size():
		var tx := Defs.shard_icon(t)
		icons_ok = icons_ok and tx != null and tx.resource_path.ends_with("shard_%d.png" % t)
	ok(icons_ok and Defs.shard_icon() != null, "各阶图标 mats/shard_<t>.png")


# ---------- 融合 ----------
## §十四：份数从 cnt 里取；N 份随品阶变多（Defs.fuse_n：凡 5 / 灵 6 / 玄 8 / 天 20）；本命那枚也能用（不再「留一份」）

static func _t_fuse() -> void:
	print("== 融合（从份数里取，份数随品阶变多）")
	fresh()
	Store.seed_rng(5)
	var ns: Array = []
	for t in Defs.TIERS.size() - 1:
		ns.append(Defs.fuse_n(t))
	ok(ns == Defs.FUSE_COST and Defs.fuse_n(5) == 0 and Defs.fuse_n(-1) == 0 and int(ns[3]) >= 15 and int(ns[0]) <= int(ns[1]) and int(ns[1]) <= int(ns[2]) and int(ns[2]) <= int(ns[3])
			and int(ns[4]) >= 2,
			"份数凡 → 天逐阶不降、天 → 神 ≥ 15、神 → 帝 %d 份（%s）；帝阶 / 越界 → 0" % [int(ns[4]), str(ns)])
	var a := "liuxia_fuxianling"
	var b := "luoying_huifeng"
	Store.add_shard(int(Defs.SYNTH_COST[0]) * 8)
	for i in 5:
		Store.synth(a)       # 1 获得 + 4 觉醒 → ×5
	for i in 3:
		Store.synth(b)       # ×3
	ok(Store.cnt(a) == 5 and Store.cnt(b) == 3 and Store.spendable(a) == 5 and Store.spendable_count(0) == 8 and Store.spare_count(0) == 8,
			"备料：%s ×5、%s ×3（老接口 spare_count 同 spendable_count）" % [Defs.name_of(a), Defs.name_of(b)])
	var pick := Store.pick_copies(0)
	ok(pick.size() == Defs.fuse_n(0) and Store.fuse_pick(0) == pick and pick.count(a) == 5, "一键放入挑出 %d 份（份数多的先挑；老接口 fuse_pick 一样）" % Defs.fuse_n(0), str(pick))
	var aw_a := Store.aw(a)
	var r := Store.fuse([a, a, a, a, a])
	ok(r.get("ok", false) and int(r["tier"]) == 1 and Defs.tier_of(str(r["id"])) == 1 and Store.cnt(a) == 0 and int(r.get("cnt", 0)) >= 1,
			"5 份凡阶 → 1 份灵阶（a 用光）", "%s %s ×%d" % [Defs.name_of(str(r.get("id", ""))), str(r.get("outcome", "")), int(r.get("cnt", 0))])
	ok(Store.is_owned(a) and Store.aw(a) == aw_a and Store.lv(a) == 1 and not Store.can_use(a), "份数用光了：传承还在、觉醒 %d/4 留着" % aw_a)
	Store.add_shard(int(Defs.SYNTH_COST[0]) * 2)
	Store.synth(a)
	Store.synth(a)        # a ×2（觉醒满了：outcome copy）
	var r2 := Store.fuse([a, b, a, b, b])
	ok(r2.get("ok", false) and Store.cnt(a) == 0 and Store.cnt(b) == 0, "混着放（2 + 3）也行")
	Store.add_shard(int(Defs.SYNTH_COST[0]) * 4)
	for i in 4:
		Store.synth(a)        # a ×4
	ok(not Store.fuse([a, a, a, a]).get("ok", true), "4 份拒绝", Store.last_err)
	ok(not Store.fuse([a, a, a, a, a, a]).get("ok", true) and Store.cnt(a) == 4, "凡阶放 6 份也拒绝（要刚好 %d）" % Defs.fuse_n(0), Store.last_err)
	var rr := Store.fuse([a, a, a, a, a])
	ok(not rr.get("ok", true) and not bool(rr.get("keep", false)) and Store.cnt(a) == 4, "份数不够拒绝、不扣", Store.last_err)
	var t1 := str(Defs.ids_by_tier(1)[0])
	Store.grant(t1, 1, 4, false)
	Store.add_shards(1, int(Defs.SYNTH_COST[1]))
	Store.synth(t1)
	ok(not Store.fuse([a, a, a, a, t1]).get("ok", true) and Store.last_err == "只能融合同一品阶的传承" and Store.cnt(a) == 4, "混品阶拒绝", Store.last_err)
	ok(not Store.fuse([a, a, a, "nope", a]).get("ok", true), "不认识的 id 拒绝")
	# 灵阶要 6 份：5 份拒绝、6 份成
	var od0: Dictionary = Store.data()["owned"]
	(od0[t1] as Dictionary)["cnt"] = 6
	ok(not Store.fuse([t1, t1, t1, t1, t1]).get("ok", true) and Store.cnt(t1) == 6, "灵阶 5 份拒绝（要 %d）" % Defs.fuse_n(1), Store.last_err)
	var r6 := Store.fuse([t1, t1, t1, t1, t1, t1])
	ok(r6.get("ok", false) and Defs.tier_of(str(r6["id"])) == 2 and Store.cnt(t1) == 0, "灵阶 6 份 → 玄阶一份")
	# 本命那枚：§十四 不再「留一份」（白盒：把本命指到凡阶的 a）
	Store.add_shard(int(Defs.SYNTH_COST[0]))
	Store.synth(a)        # a ×5
	var b0 := str(Store.data()["bound"])
	Store.data()["bound"] = a
	ok(Store.keep_n(a) == 0 and Store.spendable(a) == 5 and Store.pick_copies(0).count(a) == 5, "本命那枚：不留一份（能动 5，一键放入照挑）")
	var rf := Store.fuse([a, a, a, a, a])
	ok(rf.get("ok", false) and Store.cnt(a) == 0 and not Store.last_keep and str(Store.data()["bound"]) == a, "本命那枚 5 份全用掉：照样融合、本命不变", str(rf.get("id", "")))
	Store.data()["bound"] = b0
	# 神阶：化龙（合成 6 次 = 6 份）
	Store.add_shards(4, int(Defs.SYNTH_COST[4]) * 6)
	for i in 6:
		Store.synth("hualong")
	# 2026-12-07 帝阶：神 ×3 → 帝（帝阶只有雷神宙斯一枚），帝阶才是「已臻极境」
	var rg := Store.fuse(["hualong", "hualong", "hualong", "hualong", "hualong"])
	ok(not rg.get("ok", true) and Store.cnt("hualong") == 6 and not Store.is_owned("leishen_zeus"), "神阶放 5 份拒绝（要刚好 %d）、不扣" % Defs.fuse_n(4), Store.last_err)
	var rz := Store.fuse(["hualong", "hualong", "hualong"])
	ok(rz.get("ok", false) and int(rz.get("tier", -1)) == Defs.APEX_TIER and str(rz.get("id", "")) == "leishen_zeus" and str(rz.get("outcome", "")) == "new"
			and Store.cnt("hualong") == 3 and Store.cnt("leishen_zeus") == 1 and Store.is_owned("leishen_zeus"),
			"神阶 %d 份 → 帝阶一份：只出雷神宙斯（新得 ×1，化龙 6 → 3）" % Defs.fuse_n(4), str(rz))
	var rz2 := Store.fuse(["leishen_zeus", "leishen_zeus", "leishen_zeus"])
	ok(not rz2.get("ok", true) and Store.last_err == "帝阶传承已臻极境，不能再融合" and Store.cnt("leishen_zeus") == 1, "帝阶不能再融合、不扣", Store.last_err)
	# 融合结果在高一阶里平均（白盒：直接塞份数）；神阶那一轮 = 2600 次都只出雷神宙斯
	for t in Defs.TIERS.size() - 1:
		var src := str(Defs.ids_by_tier(t)[0])
		Store.grant(src, 1, 4, false)
		var od: Dictionary = Store.data()["owned"]
		var se: Dictionary = od[src]
		var nn := Defs.fuse_n(t)
		se["cnt"] = nn * 2600
		var batch: Array = []
		for j in nn:
			batch.append(src)
		var hist := {}
		var wrong := 0
		for i in 2600:
			var rr2 := Store.fuse(batch)
			if not rr2.get("ok", false) or Defs.tier_of(str(rr2["id"])) != t + 1:
				wrong += 1
				continue
			hist[rr2["id"]] = int(hist.get(rr2["id"], 0)) + 1
		var pool := Defs.ids_by_tier(t + 1)
		var expn := 2600.0 / float(pool.size())
		var worst := 0.0
		for id: String in pool:
			worst = maxf(worst, absf(float(hist.get(id, 0)) - expn) / sqrt(expn))
		ok(wrong == 0 and hist.size() == pool.size() and worst < 4.5 and Store.cnt(src) == 0, "%s ×2600 融合（每次 %d 份）：都出 %s、%d 种都出过、最大偏差 %.1f σ" % [Defs.tier_name(t), nn, Defs.tier_name(t + 1), pool.size(), worst])


# ---------- 分解 ----------

static func _t_decompose() -> void:
	print("== 分解（从份数里取，得本阶碎片 ≈ 合成价一成）")
	fresh()
	var good := true
	for t in Defs.TIERS.size():
		var id := str(Defs.ids_by_tier(t)[2 if t < 4 else (1 if t == 4 else 0)])
		Store.grant(id, 1, 4, false)       # ×1
		Store.add_shards(t, int(Defs.SYNTH_COST[t]) * 2)
		for i in 2:
			Store.synth(id)      # ×3
		var s0 := Store.shards(t)
		var all0 := Store.shard_total()
		var g := Store.decompose(id)
		var g2 := Store.decompose(id, 99)
		var g3 := Store.decompose(id)
		info("%s：×3 → 一份 %d，再分 99 份（夹到 2）→ %d，没了 → %d「%s」" % [Defs.tier_name(t), g, g2, g3, Store.last_err])
		if g != int(Defs.DUP_SHARDS[t]) or g2 != 2 * int(Defs.DUP_SHARDS[t]) or g3 != 0 or Store.shards(t) != s0 + 3 * int(Defs.DUP_SHARDS[t]) or Store.shard_total() != all0 + 3 * int(Defs.DUP_SHARDS[t]) or Store.cnt(id) != 0 				or not Store.is_owned(id) or Store.aw(id) != 4:
			good = false
	ok(good, "分解得本阶碎片 %s（只进这一阶），份数夹到手里的；分光了传承和觉醒还在" % str(Defs.DUP_SHARDS))
	var tenth := true
	for t in Defs.TIERS.size():
		var f := float(Defs.DUP_SHARDS[t]) / float(Defs.SYNTH_COST[t])
		tenth = tenth and f >= 0.05 and f <= 0.12
	ok(tenth, "分解 ≈ 合成价一成（5%~12%）：「分解 → 合成」刷不出指定传承")
	Store.grant("tayun_bu", 1, 4, false)
	ok(Store.decompose("tayun_bu", -3) == 0 and Store.decompose("tayun_bu", 0) == 0 and Store.cnt("tayun_bu") == 1, "0 / 负数份不分")
	ok(Store.decompose("nope") == 0 and Store.decompose("zhusha_pilidan") == 0, "不认识 / 没拥有的不分")
	# 本命化龙：§十四 不留一份，全分也行，本命不变
	Store.add_shards(4, int(Defs.SYNTH_COST[4]) * 3)
	for i in 3:
		Store.synth("hualong")
	var s4 := Store.shards(4)
	var gk := Store.decompose("hualong", 99)
	ok(gk == 3 * int(Defs.DUP_SHARDS[4]) and Store.cnt("hualong") == 0 and not Store.last_keep and Store.shards(4) == s4 + gk and Store.equipped() == "hualong",
			"本命化龙 ×3 全分 → 3 份都分、本命还在（能力不靠份数）", "%d 碎片，剩 ×%d" % [gk, Store.cnt("hualong")])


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


# ---------- 历练锁 ----------

static func _t_lock() -> void:
	print("== 历练中（Profile.live 不为空）")
	fresh()
	Store.add_shard(int(Defs.SYNTH_COST[0]) * 5)      # §二十五 前是 100（= 5 份凡阶的价）
	Store.grant("tayun_bu", 1, 4, false)
	Store.synth("tayun_bu")
	Store.grant("liuxia_fuxianling", 1, 0, false, 0)
	Store.add_shards(4, int(Defs.SYNTH_COST[4]))
	Store.synth("chiya_longshi")       # 一枚别的神阶（未开放，吃不了）也备一份
	Store.add_shards(4, int(Defs.SYNTH_COST[4]))
	Store.synth("hualong")             # 化龙 ×1（本命那枚：局里不能「吃下」别的 / 换）
	Profile.data()["live"] = {"gear": [], "carry": []}
	ok(Profile.in_raid(), "模拟入境")
	var m0 := Store.mat("shougu")
	var s0 := Store.shards()
	ok(Store.draw(1, 0).is_empty() and Store.last_err == Store.LOCK_DRAW and Store.mat("shougu") == m0, "启灵拒绝：" + Store.last_err)
	var r := Store.synth("liuxia_fuxianling")
	ok(not r.get("ok", true) and r.get("err") == Store.LOCK_SYNTH and Store.shards() == s0, "合成拒绝：" + str(r.get("err")))
	r = Store.fuse(["tayun_bu", "tayun_bu", "tayun_bu", "tayun_bu", "tayun_bu"])
	ok(not r.get("ok", true) and r.get("err") == Store.LOCK_FUSE, "融合拒绝：" + str(r.get("err")))
	ok(Store.decompose("tayun_bu") == 0 and Store.last_err == Store.LOCK_DECOMP and Store.cnt("tayun_bu") == 2, "分解拒绝：" + Store.last_err)
	var c0 := Store.cnt("hualong")
	ok(Store.bind("hualong", true) == Store.LOCK_EQUIP and Store.equip("hualong") == Store.LOCK_EQUIP and Store.unequip() == Store.LOCK_EQUIP
			and Store.bound_id() == "hualong" and Store.cnt("hualong") == c0, "吃下 / 换本命 / 放弃都拒绝、不花份数：" + Store.LOCK_EQUIP)
	Store.add_exp("hualong", 400.0)
	Store.add_mats({"guhun": 2})
	var s1 := Store.shards(3)
	Store.add_shards(3, 3)
	ok(Store.lv("hualong") == 2 and Store.mat("guhun") == 3 and Store.shards(3) == s1 + 3, "结算类（经验 / 材料 / 碎片）局内照样能记")
	Profile.data()["live"] = null
	ok(Store.draw(1, 0).size() == 1, "出来以后能启灵")


# ---------- 结算 ----------

static func _t_settle() -> void:
	print("== 一局结算")
	fresh()
	var m0 := [Store.mat("shougu"), Store.mat("lingjing"), Store.mat("guhun")]
	var bag := [21, 9, 5, 3, 1]
	var r := Store.settle(true, "hualong", 350.0, {"shougu": 7, "lingjing": 3, "guhun": 1, "nope": 4}, bag)
	ok(Store.mat("shougu") == m0[0] + 7 and Store.mat("lingjing") == m0[1] + 3 and Store.mat("guhun") == m0[2] + 1
			and Store.shard_arr() == _pad(bag) and r["shards"] == bag and r["lost_shards"] == [0, 0, 0, 0, 0] and Store.lv("hualong") == 2, "撤离：五阶碎片全收 %s、经验全收" % str(bag), str(r["mats"]))
	r = Store.settle(false, "hualong", 336.0, {"shougu": 7, "lingjing": 3, "guhun": 1}, bag)
	var keep := [10, 4, 2, 2, 1]      # 凡 / 灵 / 玄向下取整，天 / 神向上取整（一片死了也不丢）
	var want := [31, 13, 7, 5, 2]
	ok(Store.mat("shougu") == m0[0] + 10 and Store.mat("lingjing") == m0[1] + 4 and Store.mat("guhun") == m0[2] + 2
			and Store.shard_arr() == _pad(want) and r["shards"] == keep and r["lost_shards"] == [11, 5, 3, 1, 0] and Store.lv("hualong") == 3,
			"身死：材料碎片每阶各留一半（向下取整；古魂、天 / 神阶碎片向上取整，带一个死了也不丢），经验全收", "留 %s 丢 %s / 碎片留 %s 丢 %s" % [str(r["mats"]), str(r["lost_mats"]), str(r["shards"]), str(r["lost_shards"])])
	r = Store.settle(true, "", 0.0, {}, 6)
	ok(Store.shards(0) == 31 + 6 and r["shards"] == [6, 0, 0, 0, 0], "老格式（一个数）记成凡阶")
	r = Store.settle(true, "", 0.0, {}, [1, 1])
	ok(Store.shards(0) == 38 and Store.shards(1) == 14 and Store.shards(2) == 7, "数组短了：缺的阶当 0")
	ok(Defs.death_keep_shard(3, 1) == 1 and Defs.death_keep_shard(4, 3) == 2 and Defs.death_keep_shard(2, 1) == 0 and Defs.death_keep_shard(0, 5) == 2 and Defs.death_keep_shard(4, -1) == 0,
			"death_keep_shard：天 / 神向上取整、凡 / 灵 / 玄向下")
	ok(Defs.death_keep(5) == 2 and Defs.death_keep(1) == 0 and Defs.death_keep(-3) == 0, "death_keep 向下取整、不为负")
	ok(Defs.death_keep_mat("guhun", 1) == 1 and Defs.death_keep_mat("guhun", 3) == 2 and Defs.death_keep_mat("shougu", 1) == 0 and Defs.death_keep_mat("guhun", -2) == 0,
			"death_keep_mat：古魂向上取整、兽骨照旧向下")
	r = Store.settle(true, "", 999.0, {}, 0)
	ok(r["exp"]["lv1"] == 0, "没用传承的局：经验不记")


# ---------- 公示概率 ----------

static func _t_odds_now() -> void:
	print("== 概率公示（odds_now）")
	fresh()
	var a := Store.odds_now()
	info("首抽       " + _fmt(a))
	var w3 := 100.0 * float(Defs.ODDS[3]) / (float(Defs.ODDS[3]) + float(Defs.ODDS[4]))
	ok(a[0] == 0.0 and a[2] == 0.0 and absf(float(a[3]) - w3) < 1e-6, "首抽：只出天 / 神（%.2f : %.2f）" % [float(Defs.ODDS[3]), float(Defs.ODDS[4])])
	Store.add_mats(_mats(1))
	Store.draw(1, 0)
	var p: Dictionary = Store.data()["pity"]
	p["since_hi"] = 0
	p["since_top"] = 0
	var b := Store.odds_now()
	var bb := Store.odds_now(true)
	info("平时       " + _fmt(b))
	info("平时加持   " + _fmt(bb))
	ok(absf(float(b[0]) - float(Defs.ODDS[0])) < 1e-6 and absf(float(b[4]) - float(Defs.ODDS[4])) < 1e-6 and bb[0] == 0.0, "平时 = 设定；加持不出凡")
	p["since_hi"] = Defs.PITY_HI - 1
	var c := Store.odds_now()
	info("第 %d 抽   " % Defs.PITY_HI + _fmt(c))
	ok(c[0] == 0.0 and c[1] == 0.0 and c[2] == 0.0, "第 %d 抽只出天 / 神" % Defs.PITY_HI)
	p["since_hi"] = 5
	p["since_top"] = Defs.SOFT_TOP - 1
	var d := Store.odds_now()
	p["since_top"] = Defs.SOFT_TOP + 10
	var e := Store.odds_now()
	p["since_top"] = Defs.PITY_TOP - 1
	var f := Store.odds_now()
	info("第 %d 抽   " % Defs.SOFT_TOP + _fmt(d))
	info("第 %d 抽   " % (Defs.SOFT_TOP + 11) + _fmt(e))
	info("第 %d 抽   " % Defs.PITY_TOP + _fmt(f))
	var d4 := float(Defs.ODDS[4]) + Defs.SOFT_STEP
	var e4 := float(Defs.ODDS[4]) + Defs.SOFT_STEP * 12.0
	ok(absf(float(d[4]) - d4) < 1e-6 and absf(float(e[4]) - e4) < 1e-6 and f[4] == 100.0,
			"软保底：第 %d 抽 %.2f%%、第 %d 抽 %.2f%%、第 %d 抽 100%%" % [Defs.SOFT_TOP, d4, Defs.SOFT_TOP + 11, e4, Defs.PITY_TOP])
	var sums := true
	for arr: Array in [a, b, bb, c, d, e, f]:
		var s := 0.0
		for v: float in arr:
			s += v
		if absf(s - 100.0) > 1e-6:
			sums = false
	ok(sums, "每种情况概率和 = 100")
	var pt := Store.pity()
	ok(pt["top_left"] == 1 and pt["hi_left"] == Defs.PITY_HI - 5 and pt["soft"] == true, "pity()：还差几抽 / 软保底区", str(pt))


# ---------- 不认识的 id / 重复操作 ----------

static func _t_unknown_idem() -> void:
	print("== 不认识的 id / 重复操作")
	fresh()
	ok(Store.owned("nope").is_empty() and not Store.is_owned("nope") and Store.lv("nope") == 0 and Store.aw("nope") == 0
			and not Store.skill_unlocked("nope", 0) and not Store.skill_awakened("nope", 0), "读不认识的 id：全是「没有」")
	ok(Store.bind("nope") != "" and Store.equipped() == "hualong", "吃下不认识的拒绝", Store.last_err)
	ok(Store.bind("hualong") == Defs.BOUND_HINT and Store.equip("hualong") == Defs.BOUND_HINT, "已是本命的再吃 → 拒绝「%s」" % Defs.BOUND_HINT)
	Store.grant("tayun_bu", 1, 0, false)
	ok(Store.bind("tayun_bu", true) == "传承未启，暂不能吃下" and Store.equipped() == "hualong" and Store.cnt("tayun_bu") == 1, "未开放的不能吃、不扣份数")
	ok(Store.bind("zhusha_pilidan") == "尚未得到这枚传承", "没拥有的不能吃")
	ok(Store.unequip() == "" and Store.equipped() == "" and Store.unequip() == "" and Store.bind("hualong") == Defs.NO_COPY_HINT and Store.equipped() == "",
			"放弃本命 / 再放弃 / 再吃要份数（化龙 ×0 → 拒绝）")
	Store.grant("hualong", 1, 0, false, 1)
	ok(Store.equip("hualong") == "" and Store.equipped() == "hualong" and Store.cnt("hualong") == 0, "没有本命时：老名字 equip = 直接吃下（花一份）")
	var m := Store.mat("shougu")
	Store.add_mats({"nope": 50, "shougu": 0})
	var sh0 := Store.shard_arr()
	Store.add_shards(9, 5)
	Store.add_shards(-1, 5)
	ok(Store.mat("shougu") == m and Store.mat("nope") == 0 and Store.shard_arr() == sh0, "不认识的材料 / 越界品阶忽略")
	Store.add_shard(2)
	ok(Store.shards(0) == int(sh0[0]) + 2, "老接口 add_shard(n) 记成凡阶")
	Store.add_mats({"shougu": -99999})
	for t in Defs.TIERS.size():
		Store.add_shards(t, -99999)
	ok(Store.mat("shougu") == 0 and Store.shards() == 0, "扣成负数夹到 0")
	ok(Store.is_new("hualong"), "化龙标 NEW")
	Store.clear_new("hualong")
	Store.clear_new("hualong")
	Store.clear_new("nope")
	ok(not Store.is_new("hualong") and Store.is_new("tayun_bu") and Store.any_new(), "清 NEW（重复清没事）")
	Store.clear_all_new()
	ok(not Store.any_new() and not Store.has_news(), "全清后没有红点（材料也空了）")
	var n0 := int(Store.owned("tayun_bu")["n"])
	Store.grant("tayun_bu", 3, 1, false)
	Store.grant("tayun_bu", 2, 0, false)
	var o := Store.owned("tayun_bu")
	ok(int(o["n"]) == n0 and o["lv"] == 3 and o["aw"] == 1 and o["cnt"] == 1, "grant 重复调只往上抬、不加份数", str(o))
	o["lv"] = 99
	ok(Store.lv("tayun_bu") == 3, "owned() 给的是拷贝")


static func _t_cmdline() -> void:
	print("== 自检开关")
	fresh()
	var s := Store.apply_cmdline(PackedStringArray(["--inherit-max", "--inherit-grant=liuxia_fuxianling:12:2", "--inherit-grant=nope:3", "--inherit-grant=tayun_bu:2:1:7", "--inherit-mats=50", "--other"]))
	info(s)
	ok(Store.lv("hualong") == 30 and Store.aw("hualong") == 4 and Store.equipped() == "hualong" and Store.cnt("hualong") == 99, "--inherit-max：化龙满级满觉醒、本命、×99 份")
	ok(Store.lv("liuxia_fuxianling") == 12 and Store.aw("liuxia_fuxianling") == 2 and Store.cnt("liuxia_fuxianling") == 1 and not Store.is_owned("nope"),
			"--inherit-grant=id:lv:aw（新得 ×1；不认识的忽略、未开放的不装配）")
	ok(Store.lv("tayun_bu") == 2 and Store.aw("tayun_bu") == 1 and Store.cnt("tayun_bu") == 7, "--inherit-grant=id:lv:aw:cnt（份数直接设）")
	Store.apply_cmdline(PackedStringArray(["--inherit-grant=hualong:1:0:0"]))
	ok(Store.cnt("hualong") == 0 and Store.lv("hualong") == 30 and Store.equipped() == "hualong", "--inherit-grant 份数可以设成 0（lv / aw 照旧只往上抬）")
	ok(Store.mat("shougu") == 50 and Store.mat("guhun") == 50 and Store.shard_arr() == _pad([50 * Store.SHARD_TEST_K, 50 * Store.SHARD_TEST_K, 50 * Store.SHARD_TEST_K, 50 * Store.SHARD_TEST_K, 50 * Store.SHARD_TEST_K, 50 * Store.SHARD_TEST_K]) and Store.SHARD_TEST_K == Defs.SHARD_K,
			"--inherit-mats=50（各阶碎片各 50 × %d，含帝阶；§二十五 量级 ×%d）" % [Store.SHARD_TEST_K, Defs.SHARD_K], str(Store.shard_arr()))
	ok(Store.apply_cmdline(PackedStringArray(["--raid-shot"])) == "", "没有开关 → 什么都不做")


# ---------- 存读档往返 ----------

static func _load_file() -> void:
	Profile._d = {}
	Profile.data()
	Store.data()


static func _t_roundtrip() -> void:
	print("== 存读档往返（JSON 数字 → int）")
	_rm()
	Store.autosave = true
	_load_file()
	ok(FileAccess.file_exists(SIM_PATH) and Store.equipped() == "hualong" and Store.mat("shougu") == int(Defs.STARTER["mats"]["shougu"]), "新文件：见面礼已发并写盘")
	Store.seed_rng(31337)
	Store.draw(10, 1)
	Store.add_shard(77)
	Store.add_shards(3, 5)
	Store.add_shard(int(Defs.SYNTH_COST[0]) * 2)
	Store.synth("tayun_bu")
	Store.synth("tayun_bu")
	Store.add_exp("hualong", 1234.5)
	Store.add_mats({"shougu": 13, "guhun": 2})
	var snap: Dictionary = Store.data().duplicate(true)
	_load_file()
	var h := Store.data()
	var same := true
	var bad_t: Array = []
	for k: String in ["eq", "bound", "draws", "granted", "shard_tiers", "shard_k"]:
		if h[k] != snap[k]:
			same = false
			info("不一致 %s：%s ≠ %s" % [k, str(h[k]), str(snap[k])])
	if h["mats"] != snap["mats"] or h["pity"] != snap["pity"] or h.has("shards") or h.has("shard"):
		same = false
		info("材料 / 碎片 / 保底不一致")
	for id: String in (snap["owned"] as Dictionary).keys():
		var a: Dictionary = snap["owned"][id]
		var b: Dictionary = (h["owned"] as Dictionary).get(id, {})
		for k: String in ["n", "cnt", "perm", "lv", "aw", "new"]:
			if b.get(k) != a[k]:
				same = false
				info("%s.%s：%s ≠ %s" % [id, k, str(b.get(k)), str(a[k])])
			if k != "new" and k != "perm" and typeof(b.get(k)) != TYPE_INT:
				bad_t.append("%s.%s" % [id, k])
		if absf(float(b.get("xp", -1.0)) - float(a["xp"])) > 1e-6 or typeof(b.get("xp")) != TYPE_FLOAT:
			same = false
			info("%s.xp" % id)
	for k: String in (h["mats"] as Dictionary).keys():
		if typeof(h["mats"][k]) != TYPE_INT:
			bad_t.append("mats." + k)
	for t in Defs.TIERS.size():
		if typeof(h["shard_tiers"][t]) != TYPE_INT:
			bad_t.append("shard_tiers.%d" % t)
	for k: String in ["since_hi", "since_top"]:
		if typeof(h["pity"][k]) != TYPE_INT:
			bad_t.append("pity." + k)
	if typeof(h["draws"]) != TYPE_INT:
		bad_t.append("draws")
	ok(same, "读回来和存进去的一样（%d 枚传承）" % (snap["owned"] as Dictionary).size())
	ok(bad_t.is_empty(), "计数字段读回来都是 int（xp 是 float）", str(bad_t))
	ok(Store.lv("hualong") == 4 and absf(Store.xp("hualong") - (1234.5 - float(Defs.xp_total(4)))) < 1e-6, "经验小数也保住", "Lv%d xp %.1f" % [Store.lv("hualong"), Store.xp("hualong")])
	var txt := FileAccess.get_file_as_string(SIM_PATH)
	ok(txt.contains("\"inherit\"") and txt.contains("\"granted\":true"), "存档文件里有 inherit 键")


# ---------- 老存档迁移 / 坏数据 ----------

static func _write(d: Dictionary) -> void:
	var f := FileAccess.open(SIM_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f = null


static func _t_migrate() -> void:
	print("== 老存档迁移 / 坏数据")
	Store.autosave = true
	var old := Profile._fresh()
	old.erase("inherit")
	old["lingshi"] = 4321
	old["realm"] = 4
	_write(old)
	Profile._d = {}
	Profile.data()
	ok(Profile.data()["inherit"] is Dictionary and (Profile.data()["inherit"] as Dictionary).is_empty() and Profile.lingshi() == 4321, "没有 inherit 键的老存档：读进来是空的 {}、别的照旧")
	Store.data()
	ok(Store.equipped() == "hualong" and Store.lv("hualong") == 1 and Store.mat("shougu") == int(Defs.STARTER["mats"]["shougu"]) and Store.mat("guhun") == 1, "补发一次见面礼")
	Store.draw(10, 1)
	_load_file()
	ok(Store.mat("shougu") == 0 and Store.mat("guhun") == 0 and Store.is_owned("hualong") and Profile.lingshi() == 4321, "再读：不重发（材料还是 0），化龙还在")
	# 坏数据
	var junk := Profile._fresh()
	junk["inherit"] = {"owned": {"hualong": {"n": -3.0, "spare": -2.0, "lv": 99.0, "xp": -5.0, "aw": 9.0, "new": "yes"},
			"ghost_id": {"n": 2.0, "lv": 4.0}, "liuxia_fuxianling": "bad", "tayun_bu": {"lv": 3.0, "xp": 1e9}},
			"eq": "ghost_id", "mats": {"shougu": -10.0, "lingjing": 5.5, "zzz": 3}, "shards": [2.0, -2.0, "x"],
			"pity": {"since_hi": 999.0, "since_top": -4.0}, "draws": -1, "granted": true}
	_write(junk)
	_load_file()
	var o := Store.owned("hualong")
	ok(o["n"] == 1 and o["cnt"] == 3 and not o.has("spare") and o["perm"] == false and o["lv"] == 30 and o["xp"] == 0.0 and o["aw"] == 4 and o["new"] == false, "坏字段夹回范围（spare -2 → 份数保底 3）", str(o))
	ok(Store.collect_count() == 1 + 1 and not Store.is_owned("ghost_id") and Store.owned("ghost_id").is_empty() and not Store.is_owned("liuxia_fuxianling"), "不认识的 id 留着但不算、坏条目丢掉")
	ok(Store.lv("tayun_bu") == 30, "经验超过需求的接着升（到满级为止）")
	ok(Store.equipped() == "" and Store.mat("shougu") == 0 and Store.mat("lingjing") == 5 and Store.shard_arr() == _pad([int(floor(2.0 * float(Defs.SHARD_V2_RATE[0]) + 0.0001)), 0, 0, 0, 0]),
			"本命（迁自 eq）不认识 → 空；材料转 int、负数夹 0；老的分阶碎片 [2, -2, x] → 凡阶 2 × %s（负数 / 坏值当 0）" % str(Defs.SHARD_V2_RATE[0]), str(Store.shard_arr()))
	var p := Store.pity()
	ok(p["since_hi"] == Defs.PITY_HI - 1 and p["since_top"] == 0 and p["draws"] == 0, "保底计数夹回范围", str(p))
	Store.grant("hualong", 1, 0, false, 1)
	ok(Store.bind("hualong") == "" and Store.equipped() == "hualong" and Store.cnt("hualong") == 0, "修好以后能吃下（花一份）")
	var junk2 := Profile._fresh()
	junk2["inherit"] = "garbage"
	_write(junk2)
	_load_file()
	ok(Store.equipped() == "hualong" and Store.mat("shougu") == int(Defs.STARTER["mats"]["shougu"]), "inherit 不是字典 → 当新的、补发见面礼")


# ---------- 掉落表估算 ----------

static func _t_drops() -> void:
	print("== 局内掉落（每种来源 × 每个地区掷 10 万次）")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var per := {}
	for src: String in Defs.DROPS.keys():
		var sum := {"shougu": 0, "lingjing": 0, "guhun": 0}
		for i in 100000:
			var d := Defs.roll_drop(src, rng, 0)
			for k: String in sum.keys():
				sum[k] = int(sum[k]) + int(d.get(k, 0))
		var avg := {}
		for k: String in sum.keys():
			avg[k] = float(sum[k]) / 100000.0
		per[src] = avg
		info("%-12s 平均每次：兽骨 %.4f  灵晶 %.4f  古魂 %.4f" % [src, avg["shougu"], avg["lingjing"], avg["guhun"]])
	var want_m := {}
	for src: String in Defs.DROPS.keys():
		var w := {"shougu": 0.0, "lingjing": 0.0, "guhun": 0.0}
		for m: Array in (Defs.DROPS[src] as Dictionary).get("mats", []):
			w[m[0]] = float(w[m[0]]) + float(m[1]) * (float(m[2]) + float(m[3])) * 0.5
		want_m[src] = w
	var mat_ok := true
	for src: String in per.keys():
		for k: String in ["shougu", "lingjing", "guhun"]:
			var wv := float(want_m[src][k])
			if absf(float(per[src][k]) - wv) > 0.01 + 0.03 * wv:
				mat_ok = false
	ok(mat_ok, "材料掉率和 DROPS 表一致")
	# 碎片（§十八 五阶）：巢穴 Boss 一次掉「基数」个，每个按地区表各掷品阶；各阶占比对得上 SHARD_TIER，高阶越往后越多、哪儿都稀有
	var base_n := int((Defs.DROPS["boss_lair"] as Dictionary)["shard"][1])      # 巢穴 Boss 最少 = 最多（§二十五 40 个）
	var share_ok := true
	var hist_all: Array = []
	for ri in 5:
		var hits := 0
		var gh := [0, 0, 0, 0, 0]
		var cnt_bad := 0
		for i in 60000:
			var d := Defs.roll_drop("boss_lair", rng, ri)
			if d.has("shards"):
				hits += 1
				var arr: Array = d["shards"]
				var sm := 0
				for t in 5:
					gh[t] += int(arr[t])
					sm += int(arr[t])
				if sm != base_n or int(d.get("shard", 0)) != base_n or arr.size() != 5:
					cnt_bad += 1
		hist_all.append(gh)
		var n_all := float(maxi(hits * base_n, 1))
		var line: Array = []
		for t in 5:
			var p := float(gh[t]) / n_all
			var w := Defs.shard_share(ri, t)
			line.append("%.2f%%（表 %.2f%%）" % [p * 100.0, w * 100.0])
			share_ok = share_ok and absf(p - w) < 0.004 + 0.06 * w
		share_ok = share_ok and cnt_bad == 0 and hits == 60000
		info("地区 %d 巢穴 Boss 碎片 %d 个 / 次：%s" % [ri, base_n, " / ".join(line)])
	ok(share_ok, "碎片每个按地区表掷品阶、一次正好基数个（巢穴 Boss %d 个）" % base_n)
	var rise := true
	for ri in range(1, 5):
		for t in [2, 3, 4]:
			rise = rise and Defs.shard_share(ri, t) >= Defs.shard_share(ri - 1, t)
		rise = rise and Defs.shard_share(ri, 0) <= Defs.shard_share(ri - 1, 0)
	ok(rise and Defs.shard_share(0, 4) < 0.01 and Defs.shard_share(4, 4) <= 0.05 and Defs.shard_share(4, 4) >= 0.02 and Defs.shard_share(4, 3) < 0.08,
			"高阶碎片越往后越多（神阶 %.1f%% → %.1f%%）、哪儿都稀有（终局神阶 2~5%%、天阶 < 8%%），凡阶越往后越少" % [Defs.shard_share(0, 4) * 100.0, Defs.shard_share(4, 4) * 100.0])
	# 局内 _inh_roll 的样子：同阶合成一堆（一次最多 5 堆）
	var piles_ok := true
	for i in 2000:
		var d2 := Defs.roll_drop("boss_lair", rng, 4)
		var arr2: Array = d2.get("shards", [])
		var np := 0
		for t in arr2.size():
			if int(arr2[t]) > 0:
				np += 1
				var it := Defs.shard_item(t, int(arr2[t]))
				piles_ok = piles_ok and int(it["tier"]) == t and int(it["n"]) == int(arr2[t]) and str(it["name"]) == Defs.shard_name(t)
		piles_ok = piles_ok and np >= 1 and np <= base_n
	ok(piles_ok, "同阶的碎片合成一堆（shard_item(t, n)，名字「X阶碎片」）")
	ok(Defs.roll_drop("nope", rng).is_empty() and Defs.roll_drop("mob", null).is_empty(), "不认识的来源 / 没有 rng → 空")
	var mi := Defs.mat_item("guhun", 2)
	var si := Defs.shard_item(3, 16)
	ok(mi["kind"] == "inh_mat" and mi["name"] == "古魂" and si["kind"] == "inh_shard" and si["name"] == "天阶碎片" and si["tier"] == 3 and si["n"] == 16, "局内物品：inh_mat / inh_shard（「天阶碎片」，tier = 品阶）", "%s %s" % [mi, si])


# ---------- 份数（2026-11-27 消耗品，DESIGN §十三）----------

static func _disk_cnt(id: String) -> int:
	var js: Variant = JSON.parse_string(FileAccess.get_file_as_string(SIM_PATH)) if FileAccess.file_exists(SIM_PATH) else null
	if js is Dictionary and (js as Dictionary).get("inherit") is Dictionary:
		var own: Variant = ((js as Dictionary)["inherit"] as Dictionary).get("owned")
		if own is Dictionary and (own as Dictionary).get(id) is Dictionary:
			return int(((own as Dictionary)[id] as Dictionary).get("cnt", -1))
	return -1


static func _t_copies() -> void:
	print("== 份数：见面礼 / 用光再得 / 永久 / 上限（§十四：化龙不花份数，份数是存货）")
	_rm()
	fresh(true)
	ok(Store.cnt("hualong") == 0 and Store.copies("hualong") == 0 and not Store.can_use("hualong") and not Store.perm("hualong") and Store.bound_id() == "hualong",
			"见面礼化龙：已是本命、×0 份、不是永久")
	ok(_disk_cnt("hualong") == 0, "见面礼写盘了", str(_disk_cnt("hualong")))
	ok(not Store.use_one("nope") and not Store.use_one("tayun_bu") and Store.cnt("nope") == 0 and Store.cnt("tayun_bu") == 0 and not Store.can_use("tayun_bu"),
			"不认识 / 没拥有的：份数 0（老接口 use_one 照样拒绝）")
	Store.add_exp("hualong", 700.0)
	var lv1 := Store.lv("hualong")
	Store.add_shards(4, int(Defs.SYNTH_COST[4]))
	var r := Store.synth("hualong")
	ok(r.get("outcome") == "awaken" and int(r.get("cnt", 0)) == 1 and Store.cnt("hualong") == 1 and Store.lv("hualong") == lv1 and lv1 >= 2,
			"再得一份（碎片合成）：×1、觉醒下一招、熟练 Lv%d 照旧" % lv1, str(r))
	var e: Dictionary = (Store.data()["owned"] as Dictionary)["hualong"]
	e["perm"] = true
	e["cnt"] = 0
	ok(Store.perm("hualong") and Store.can_use("hualong") and Store.bind_cost("hualong") == 0, "永久的：0 份也能吃下、吃下不花（bind_cost 0）")
	e["perm"] = false
	e["cnt"] = 4
	ok(Store.keep_n("hualong") == 0 and Store.spendable("hualong") == 4 and Store.keep_n("hualong", true) == 0 and Store.bind_cost("hualong") == 1,
			"本命那枚：不再留一份，融合 / 分解全能动")
	var g0 := Store.grant("tayun_bu", 1, 0, false, Defs.MAX_CNT + 500)
	ok(g0 and Store.cnt("tayun_bu") == Defs.MAX_CNT, "grant 份数夹到上限 %d" % Defs.MAX_CNT)
	Store.autosave = false


static func _t_copy_migrate() -> void:
	print("== 老存档（v1 余份 spare）迁成份数 cnt")
	Store.autosave = true
	var old := Profile._fresh()
	old["inherit"] = {"v": 1, "owned": {
			"hualong": {"n": 6.0, "spare": 2.0, "lv": 5.0, "xp": 10.0, "aw": 4.0, "new": false},
			"tayun_bu": {"n": 1.0, "spare": 0.0, "lv": 1.0, "xp": 0.0, "aw": 0.0, "new": true},
			"liuxia_fuxianling": {"n": 3.0, "lv": 1.0, "aw": 2.0},
			"luoying_huifeng": {"n": 2.0, "cnt": 0.0, "spare": 5.0, "lv": 1.0, "aw": 1.0},
			"baiyou_dunxing": {"n": 2.0, "cnt": -4.0, "perm": 1.0, "lv": 1.0, "aw": 1.0},
			"feihua_dunying": {"n": 2.0, "cnt": 1.0e9, "perm": "yes", "lv": 1.0, "aw": 1.0}},
			"eq": "hualong", "mats": {"shougu": 3.0, "lingjing": 1.0, "guhun": 0.0}, "shards": [0, 0, 0, 0, 0],
			"pity": {"since_hi": 2.0, "since_top": 3.0}, "draws": 12.0, "granted": true}
	_write(old)
	_load_file()
	ok(Store.cnt("hualong") == 3 and Store.cnt("tayun_bu") == 3 and Store.cnt("liuxia_fuxianling") == 3, "老档迁移保底 3 份：spare 2 → ×3、spare 0 → ×3、两个键都没有 → ×3",
			"%d / %d / %d" % [Store.cnt("hualong"), Store.cnt("tayun_bu"), Store.cnt("liuxia_fuxianling")])
	ok(Store.cnt("luoying_huifeng") == 0 and Store.cnt("baiyou_dunxing") == 0 and Store.cnt("feihua_dunying") == Defs.MAX_CNT, "已经有 cnt 的不再迁（0 还是 0）、负数夹 0、太大夹上限")
	ok(Store.perm("baiyou_dunxing") and not Store.perm("feihua_dunying") and not Store.perm("hualong"), "perm：数字 1 = 真、字符串 / 没有 = 假")
	var no_spare := true
	for id: String in (Store.data()["owned"] as Dictionary).keys():
		if ((Store.data()["owned"] as Dictionary)[id] as Dictionary).has("spare"):
			no_spare = false
	ok(no_spare and int(Store.data()["v"]) == Store.V, "迁完没有 spare 键、版本 %d" % Store.V)
	ok(Store.lv("hualong") == 5 and Store.aw("hualong") == 4 and Store.mat("shougu") == 3 and int(Store.pity()["draws"]) == 12, "别的字段不动（granted 在：不补见面礼）")
	# 幂等：再核对一次 / 存盘再读，都还是 3（不会每读一次加一）
	Store._ref = {}
	Store.data()
	ok(Store.cnt("hualong") == 3, "再核对一次：还是 ×3")
	ok(Store.bound_id() == "hualong", "v1 的 eq 迁成本命")
	Store.decompose("hualong", 1)
	_load_file()
	_load_file()
	ok(Store.cnt("hualong") == 2 and _disk_cnt("hualong") == 2 and not FileAccess.get_file_as_string(SIM_PATH).contains("\"spare\""), "分解一份、读两遍盘：×2，盘上没有 spare")


# ---------- §十四 本命传承（照 Blox Fruits）----------

static func _t_bind() -> void:
	print("== 本命传承：吃下 = 花一份绑定 / 替换 / 永久 / 历练锁")
	fresh()
	ok(Store.bound_id() == "hualong" and Store.cnt("hualong") == 0, "新档：化龙是本命、×0")
	ok(Store.bind("hualong") == Defs.BOUND_HINT and Store.cnt("hualong") == 0, "已是本命的不能再吃")
	# 白盒：把第二枚神阶摆成「能用」不现实（只有化龙开放），用放弃本命 → 再吃 / 替换走一遍
	Store.grant("hualong", 1, 0, false, 2)
	ok(Store.unequip() == "" and Store.bound_id() == "" and Store.cnt("hualong") == 2, "放弃本命：能力没了、份数不动")
	ok(Store.bind("hualong") == "" and Store.bound_id() == "hualong" and Store.cnt("hualong") == 1 and str(Store.data()["eq"]) == "hualong",
			"没有本命时吃下：花一份（2 → 1）、绑定（eq 也抄一份）")
	ok(Store.bind("hualong", true) == Defs.BOUND_HINT and Store.cnt("hualong") == 1, "带 force 也不能重复吃")
	# 替换：另一枚「能用」的传承——白盒把 def 缓存塞给一枚灵阶，模拟以后开放的第二枚
	var other := "tianyu_jianjue"
	Defs._def_cache[other] = Defs.get_def("hualong")
	Store.grant(other, 1, 2, false, 1)
	Store.add_exp("hualong", 900.0)
	var lv_h := Store.lv("hualong")
	var aw_h := Store.aw("hualong")
	var e1 := Store.bind(other)
	ok(e1.begins_with(Defs.BIND_HINT) and e1.contains("化龙") and Store.last_replace and Store.bound_id() == "hualong" and Store.cnt(other) == 1,
			"要替换本命、没带 force → 拒绝「%s」、last_replace、不扣" % e1)
	ok(Store.bind(other, true) == "" and Store.bound_id() == other and Store.cnt(other) == 0 and not Store.last_replace and Store.rate_up_id() == "",
			"确认替换（force）：花一份、本命换成它（灵阶不定向）")
	ok(Store.lv("hualong") == lv_h and Store.aw("hualong") == aw_h and Store.is_owned("hualong") and not Defs.RESET_ON_SWAP,
			"RESET_ON_SWAP = false：被换下的化龙熟练 Lv%d / 觉醒 %d 留着" % [lv_h, aw_h])
	ok(Store.bind("hualong", true) == "" and Store.bound_id() == "hualong" and Store.cnt("hualong") == 0, "换回化龙：再花它一份（1 → 0）")
	ok(Store.bind(other, true) == Defs.NO_COPY_HINT and Store.bound_id() == "hualong", "没份数就换不回去：「%s」" % Defs.NO_COPY_HINT)
	var oe: Dictionary = (Store.data()["owned"] as Dictionary)[other]
	oe["perm"] = true
	ok(Store.bind(other, true) == "" and Store.bound_id() == other and Store.cnt(other) == 0 and Store.bind("hualong", true) == Defs.NO_COPY_HINT,
			"永久的：0 份也能随时切成本命、不花份数")
	oe["perm"] = false
	Store.grant("hualong", 1, 0, false, 1)
	Store.bind("hualong", true)
	Defs._def_cache.erase(other)
	ok(Store.bind("tayun_bu", true) != "" and Store.bound_id() == "hualong", "未开放 / 没得到的不能吃")
	# 历练中不能换
	Store.grant("hualong", 1, 0, false, 3)
	Store.unequip()
	Profile.data()["live"] = {"gear": [], "carry": []}
	ok(Store.bind("hualong") == Store.LOCK_EQUIP and Store.bound_id() == "" and Store.cnt("hualong") == 3, "历练中不能吃下：" + Store.LOCK_EQUIP)
	Profile.data()["live"] = null
	Store.bind("hualong")
	ok(Store.bound_id() == "hualong" and Store.cnt("hualong") == 2, "出来以后能吃")
	# 结算 / 身死不动本命
	Store.settle(false, "hualong", 10.0, {}, 0)
	ok(Store.bound_id() == "hualong" and Store.cnt("hualong") == 2, "身死结算：本命还在、份数不动")


static func _t_bind_migrate() -> void:
	print("== 老存档（v2 装配 eq）迁成本命 bound")
	Store.autosave = true
	var old := Profile._fresh()
	old["inherit"] = {"v": 2, "owned": {
			"hualong": {"n": 4.0, "cnt": 0.0, "perm": false, "lv": 7.0, "xp": 0.0, "aw": 3.0, "new": false},
			"tayun_bu": {"n": 1.0, "cnt": 2.0, "lv": 1.0, "aw": 0.0}},
			"eq": "hualong", "mats": {"shougu": 30.0, "lingjing": 4.0, "guhun": 0.0}, "shards": [0, 0, 0, 0, 0],
			"pity": {"since_hi": 3.0, "since_top": 70.0}, "draws": 40.0, "granted": true}
	_write(old)
	_load_file()
	ok(Store.bound_id() == "hualong" and str(Store.data()["bound"]) == "hualong" and Store.cnt("hualong") == 0 and Store.cnt("tayun_bu") == 2,
			"eq → bound；份数原样留作存货（化龙 ×0 照样是本命）")
	ok(Store.lv("hualong") == 7 and Store.aw("hualong") == 3 and Store.mat("shougu") == 30 and int(Store.pity()["since_top"]) == 70 and int(Store.data()["v"]) == Store.V,
			"别的字段不动、不补见面礼、版本 %d" % Store.V)
	# 迁过了：之后再改 eq 不影响 bound（bound 才是本体）
	Store.data()["eq"] = ""
	Store._ref = {}
	Store.data()
	ok(Store.bound_id() == "hualong" and str(Store.data()["eq"]) == "hualong", "只迁一次（再核对：bound 不跟着老 eq 变，eq 抄回 bound）")
	# eq 为空的 v2 → bound 也空（玩家当时卸下了）
	var old2 := Profile._fresh()
	old2["inherit"] = {"v": 2, "owned": {"hualong": {"n": 1.0, "cnt": 3.0, "lv": 1.0, "aw": 0.0}}, "eq": "", "mats": {}, "shards": [], "pity": {}, "draws": 3.0, "granted": true}
	_write(old2)
	_load_file()
	ok(Store.bound_id() == "" and Store.cnt("hualong") == 3 and Store.bind("hualong") == "" and Store.cnt("hualong") == 2, "eq 空 → 没有本命；吃下一份就有")
	Store.autosave = false


static func _t_shard_migrate() -> void:
	print("== 老存档的碎片折成五阶（§十八：v3 统一碎片 → 凡阶；v2 分阶碎片留着按本阶价值折；只折一次）")
	Store.autosave = true
	# 一、v2 的分阶碎片（老价 20 / 30 / 50 / 80 / 100）：留在本阶，按 × 新价 / 老价 折
	var old := Profile._fresh()
	old["inherit"] = {"v": 2, "owned": {"hualong": {"n": 1.0, "cnt": 1.0, "lv": 1.0, "aw": 0.0}}, "eq": "hualong",
			"mats": {}, "shards": [10.0, 7.0, 3.0, 2.0, 100.0], "pity": {}, "draws": 3.0, "granted": true}
	_write(old)
	_load_file()
	var olds := [10, 7, 3, 2, 100]
	var want: Array = []
	for t in 5:
		want.append(int(floor(float(olds[t]) * float(Defs.SHARD_V2_RATE[t]) + 0.0001)))
	ok(Store.shard_arr() == _pad(want) and not Store.data().has("shards") and not Store.data().has("shard") and int(Store.data()["v"]) == Store.V,
			"v2 [10, 7, 3, 2, 100] → %s（本阶 ×%s）、删掉 shards 键、版本 %d" % [str(want), str(Defs.SHARD_V2_RATE), Store.V], str(Store.shard_arr()))
	var keep_val := true
	var old_cost := [20, 30, 50, 80, 100]
	for t in 5:
		keep_val = keep_val and absf(float(old_cost[t]) * float(Defs.SHARD_V2_RATE[t]) - float(Defs.SYNTH_COST[t])) < 1e-6
	ok(keep_val, "按本阶合成价折：老档够合成一份的，折完还是刚好够一份（老价 20 / 30 / 50 / 80 / 100 → %s）" % str(Defs.SYNTH_COST))
	ok(Store.shards(4) == int(Defs.SYNTH_COST[4]) and Store.synth("chiya_longshi").get("ok", false) and Store.shards(4) == 0, "老档 100 个神阶碎片 → 折完正好够合成一份神阶")
	var s1 := Store.shard_arr()
	Store._ref = {}
	Store.data()
	_load_file()
	_load_file()
	var disk := FileAccess.get_file_as_string(SIM_PATH)
	ok(Store.shard_arr() == s1 and not disk.contains("\"shards\"") and not disk.contains("\"shard\"") and disk.contains("\"shard_tiers\""), "存盘再读两遍：不重复折算、盘上只有 shard_tiers")
	# 二、v3 的统一碎片：全折成凡阶（按价值：统一价凡阶 30 → 凡阶 20），不凭空变出高阶
	var old3 := Profile._fresh()
	old3["inherit"] = {"v": 3, "owned": {"hualong": {"n": 1.0, "cnt": 0.0, "lv": 4.0, "aw": 1.0}}, "bound": "hualong", "eq": "hualong",
			"mats": {"shougu": 5.0}, "shard": 4321.0, "pity": {}, "draws": 30.0, "granted": true}
	_write(old3)
	_load_file()
	var w3 := int(floor(4321.0 * Defs.SHARD_UNI_TO_FAN + 0.0001))
	ok(Store.shard_arr() == _pad([w3, 0, 0, 0, 0]) and not Store.data().has("shard") and Store.lv("hualong") == 4 and Store.bound_id() == "hualong" and Store.mat("shougu") == 5,
			"v3 统一碎片 4321 → 凡阶 %d（×%.3f），灵 / 玄 / 天 / 神 0；别的字段不动" % [w3, Defs.SHARD_UNI_TO_FAN], str(Store.shard_arr()))
	ok(int(floor(30.0 * Defs.SHARD_UNI_TO_FAN + 0.0001)) == int(Defs.SYNTH_COST[0]), "按价值：统一碎片够合成一份凡阶的（30），折完正好够一份（%d）" % int(Defs.SYNTH_COST[0]))
	Store.add_shards(2, 1)      # 写一次盘
	_load_file()
	_load_file()
	ok(Store.shard_arr() == _pad([w3, 0, 1, 0, 0]), "v3 折完存盘再读两遍：不重复折", str(Store.shard_arr()))
	# 三、新老混着（新版写过 shard_tiers、之后又被老版本跑过、记了点统一碎片）：已有的分阶不动，统一碎片加进凡阶
	var mix := Profile._fresh()
	mix["inherit"] = {"v": 3, "owned": {}, "bound": "", "mats": {}, "shard_tiers": [1.0, 2.0, 3.0, 4.0, 5.0], "shard": 30.0, "pity": {}, "draws": 0.0, "granted": true}
	_write(mix)
	_load_file()
	ok(Store.shard_arr() == _pad([210, 20, 30, 40, 50]), "shard_tiers 留着（§二十五 老量级 ×10）+ 统一碎片 30 → 凡阶 +200（老档只有五格：帝阶补 0）", str(Store.shard_arr()))
	# 四、坏的 shard_tiers：长度不对 / 负数 / 不是数
	var bad3 := Profile._fresh()
	bad3["inherit"] = {"v": 4, "owned": {}, "mats": {}, "shard_tiers": [-3.0, "x", 7.0], "pity": {}, "granted": true}
	_write(bad3)
	_load_file()
	ok(Store.shard_arr() == _pad([0, 0, 70, 0, 0]), "坏的 shard_tiers 夹回 %d 个非负整数（v4 的老量级 ×10）" % Defs.TIERS.size(), str(Store.shard_arr()))
	Store.autosave = false


# ---------- §二十五 碎片量级 ×SHARD_K（2026-12-08：掉落约 ×10、合成 / 分解价 ×10，老档余额一次 ×10）----------

static func _t_shard_x10() -> void:
	print("== §二十五 碎片量级 ×%d：v4 老档的分阶余额只放大一次（看 shard_k 键），传承本身不动" % Defs.SHARD_K)
	Store.autosave = true
	var K := Defs.SHARD_K
	var old := Profile._fresh()
	old["inherit"] = {"v": 4, "owned": {
			"hualong": {"n": 5.0, "cnt": 2.0, "perm": false, "lv": 17.0, "xp": 123.5, "aw": 3.0, "new": false},
			"tayun_bu": {"n": 1.0, "cnt": 4.0, "perm": false, "lv": 3.0, "xp": 0.0, "aw": 1.0, "new": true}},
			"bound": "hualong", "eq": "hualong", "mats": {"shougu": 30.0, "lingjing": 7.0, "guhun": 1.0},
			"shard_tiers": [37.0, 9.0, 3.0, 1.0, 2.0, 0.0], "pity": {"since_hi": 4.0, "since_top": 66.0}, "draws": 50.0, "granted": true}
	_write(old)
	_load_file()
	var want := _pad([37 * K, 9 * K, 3 * K, 1 * K, 2 * K, 0])
	ok(Store.shard_arr() == want and int(Store.data().get("shard_k", 0)) == K and int(Store.data()["v"]) == Store.V and Store.V == 5,
			"v4 [37, 9, 3, 1, 2, 0] → 各阶 ×%d = %s、写上 shard_k、版本 %d" % [K, str(want), Store.V], str(Store.shard_arr()))
	var frac_ok := true
	var old_cost := [20, 25, 30, 40, 50, 80]
	var old_bal := [37, 9, 3, 1, 2, 0]
	for t in Defs.TIERS.size():
		frac_ok = frac_ok and absf(float(old_bal[t]) / float(old_cost[t]) - float(Store.shards(t)) / float(Defs.SYNTH_COST[t])) < 1e-9
	ok(frac_ok, "每阶「攒了几分之几份」不变（余额 / 合成价，老 20 / 25 / 30 / 40 / 50 / 80 → %s）" % str(Defs.SYNTH_COST))
	ok(Store.lv("hualong") == 17 and absf(Store.xp("hualong") - 123.5) < 1e-6 and Store.aw("hualong") == 3 and Store.cnt("hualong") == 2 and Store.bound_id() == "hualong"
			and Store.cnt("tayun_bu") == 4 and Store.lv("tayun_bu") == 3 and Store.aw("tayun_bu") == 1
			and Store.mat("shougu") == 30 and Store.mat("lingjing") == 7 and Store.mat("guhun") == 1 and int(Store.pity()["since_top"]) == 66 and int(Store.pity()["draws"]) == 50,
			"化龙 Lv17 / 觉醒 3 / ×2 / 本命、踏云步 ×4、材料、保底都不动")
	Store._ref = {}
	Store.data()
	ok(Store.shard_arr() == want, "再核对一次（_normalize 再跑）：不再乘", str(Store.shard_arr()))
	Store.add_shards(0, 1)      # 写一次盘
	_load_file()
	_load_file()
	var want2 := want.duplicate()
	want2[0] = int(want2[0]) + 1
	var disk := FileAccess.get_file_as_string(SIM_PATH)
	ok(Store.shard_arr() == want2 and disk.contains("\"shard_k\""), "存盘再读两遍：不再乘、盘上有 shard_k", str(Store.shard_arr()))
	# 老版本（V = 4 的包）读写过这份 v5 存档：版本号被写回 4，但它不认识 shard_k、原样留着 → 新版本再读也不再乘
	var js: Variant = JSON.parse_string(disk)
	((js as Dictionary)["inherit"] as Dictionary)["v"] = 4.0
	_write(js)
	_load_file()
	ok(Store.shard_arr() == want2 and int(Store.data()["v"]) == Store.V, "老版本写回 v4（shard_k 还在）：照样不再乘", str(Store.shard_arr()))
	# 新档：直接是新量级
	_rm()
	_load_file()
	ok(int(Store.data().get("shard_k", 0)) == K and Store.shard_total() == 0 and Store.equipped() == "hualong", "新档：shard_k = %d、碎片 0、化龙本命" % K)
	Store.autosave = false


# ---------- §十四 稀缺度对标（和 _tasks/inherit/econ_model.py 同一套产出 / 目标）----------

const HOUR := {"mob": 900.0, "elite": 35.0, "boss_lair": 1.0, "boss_wander": 1.0, "rival": 3.0, "site": 10.0, "chest": 2.0}

static func _t_scarcity() -> void:
	print("== 稀缺度（每分钟约 15 只怪：每小时普通 900 / 精英 35 / 巢穴 Boss 1 / 游荡 Boss 1 / AI 3 / 搜点 10 / 宝箱 2）")
	ok(float(Defs.ODDS[4]) <= 0.6 and Defs.PITY_TOP >= 150 and Defs.PITY_TOP <= 250 and Defs.SOFT_TOP < Defs.PITY_TOP and Defs.PITY_HI >= 25 and Defs.PITY_HI <= 40,
			"神阶 ≤ 0.6%%（%.2f）、硬保底约 200（%d，软保底 %d 起）、天阶以上保底约 30（%d）" % [float(Defs.ODDS[4]), Defs.PITY_TOP, Defs.SOFT_TOP, Defs.PITY_HI])
	var eff: Dictionary = Store.effective_odds()
	info("概率公示「长期」（单抽不加持）：%s，平均 %.1f 抽一个神阶" % [_fmt(eff["p"]), float(eff["cycle"])])
	ok(float(eff["cycle"]) >= 90.0 and float(eff["p"][4]) <= 1.2, "长期 ≥ 90 抽一个神阶（%.1f）" % float(eff["cycle"]))
	# 每小时材料 → 抽数
	var m := {"shougu": 0.0, "lingjing": 0.0, "guhun": 0.0}
	var base_sh := 0.0
	for src: String in HOUR.keys():
		var d: Dictionary = Defs.DROPS[src]
		for mm: Array in d.get("mats", []):
			m[mm[0]] = float(m[mm[0]]) + float(HOUR[src]) * float(mm[1]) * (float(mm[2]) + float(mm[3])) * 0.5
		base_sh += float(HOUR[src]) * Defs.shard_avg(src)      # §二十五：[概率, 最少, 最多]
	var D := minf(float(m["shougu"]) / float(Defs.DRAW_COST["shougu"]), float(m["lingjing"]) / float(Defs.DRAW_COST["lingjing"]))
	var g := minf(float(m["guhun"]) / maxf(D, 0.001), 1.0)
	info("每小时：兽骨 %.1f 灵晶 %.1f 古魂 %.2f → %.2f 抽，古魂加持约 %.0f%% 的抽" % [m["shougu"], m["lingjing"], m["guhun"], D, g * 100.0])
	# 真实流程：十连 + 古魂（store.draw，含首抽 / 十连 / 保底 / 加持），25000 次十连
	fresh()
	Store.seed_rng(14141)
	const B := 25000
	Store.add_mats(_mats(10 * B, B * 10))
	var rr := RandomNumberGenerator.new()
	rr.seed = 99
	var h := [0, 0, 0, 0, 0]
	for b in B:
		var nb := 0
		for j in 10:
			if rr.randf() < g:
				nb += 1
		for c: Dictionary in Store.draw(10, nb):
			h[int(c["tier"])] += 1
	var eo: Array = []
	for t in 5:
		eo.append(float(h[t]) / float(B * 10))
	info("十连 + 加持实测：%s%%（%.1f 抽一个神阶）" % [_fmt(eo.map(func(x: float) -> float: return x * 100.0)), 1.0 / maxf(float(eo[4]), 1e-9)])
	info("§十八 五阶碎片：每小时共 %.2f 个，每个按地区表掷品阶；合成花本阶 %s" % [base_sh, str(Defs.SYNTH_COST)])
	info("地区      神阶碎片/时 天阶碎片/时 | 玄阶 h 天阶 h 神阶 h | 指定神阶(碎片) h | 觉醒满本命神阶 h")
	var rows: Array = []
	var names := ["木兰草原", "黄枫谷", "血色禁地", "云梦山", "坠魔谷"]
	for ri in 5:
		var S: Array = []
		for t in 5:
			S.append(base_sh * Defs.shard_share(ri, t))
		var tot: Array = []
		for t in 5:
			var v := D * float(eo[t]) + float(S[t]) / float(Defs.SYNTH_COST[t])
			if t >= 1:
				v += D * float(eo[t - 1]) / float(Defs.fuse_n(t - 1))
			tot.append(v)
		var nt := float(Defs.ids_by_tier(4).size())
		var spec := D * float(eo[4]) * (Defs.RATE_UP + (1.0 - Defs.RATE_UP) / nt) + D * float(eo[3]) / float(Defs.fuse_n(3)) / nt + float(S[4]) / float(Defs.SYNTH_COST[4])
		var row := [S, 1.0 / float(tot[2]), 1.0 / float(tot[3]), 1.0 / float(tot[4]), float(Defs.SYNTH_COST[4]) / float(S[4]), 4.0 / spec]
		rows.append(row)
		info("%s  %10.2f %10.2f | %5.2f %6.2f %6.1f | %15.1f | %15.1f" % [names[ri], float(S[4]), float(S[3]), row[1], row[2], row[3], row[4], row[5]])
	var last: Array = rows[4]
	var first: Array = rows[0]
	# 真掷：按每小时的来源表跑 300 小时 roll_drop（坠魔谷 / 木兰草原），神阶碎片的实际产出要和表算的对得上
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 2718
	for ri in [4, 0]:
		var got := [0, 0, 0, 0, 0]
		const HRS := 300
		for hh in HRS:
			for src: String in HOUR.keys():
				for i in int(HOUR[src]):
					var d := Defs.roll_drop(src, rng2, ri)
					if d.has("shards"):
						for t in 5:
							got[t] += int((d["shards"] as Array)[t])
		var row2: Array = rows[ri]
		var per4 := float(got[4]) / float(HRS)
		var h_synth := float(Defs.SYNTH_COST[4]) / maxf(per4, 1e-9)
		info("真掷 %d 小时 %s：五阶碎片 %s（每小时 神 %.2f / 天 %.2f）→ 指定神阶 %.1f 小时（表算 %.1f）" % [HRS, names[ri], str(got), per4, float(got[3]) / float(HRS), h_synth, float(row2[4])])
		var exp4 := float(Defs.SYNTH_COST[4]) / float(row2[4]) * float(HRS)
		ok(absf(float(got[4]) - exp4) < 3.5 * sqrt(exp4 * 1.3) + 2.0, "%s 真掷的神阶碎片 %d 片、表算期望 %.0f 片（3.5σ 内）" % [names[ri], int(got[4]), exp4])
	ok(float(last[3]) >= 19.0, "随机一份神阶（抽 + 天阶全拿去融合 + 碎片全拿去合成，终局最快）≥ 约 20 小时：%.1f" % float(last[3]))
	ok(float(last[2]) >= 4.3 and float(first[2]) <= 7.0, "随机一份天阶约 5~6 小时：%.2f~%.2f" % [float(last[2]), float(first[2])])
	ok(float(last[1]) >= 1.1 and float(first[1]) <= 2.0, "随机一份玄阶约 1.5 小时：%.2f~%.2f" % [float(last[1]), float(first[1])])
	ok(float(last[4]) >= 45.0 and float(last[4]) <= 65.0 and float(first[4]) >= 100.0, "指定神阶（碎片）终局 50~60 小时、草原 100 小时以上：%.1f / %.1f" % [float(last[4]), float(first[4])])
	ok(float(last[5]) >= 100.0, "觉醒满本命神阶（再要 4 份）远超 100 小时：%.1f" % float(last[5]))
