extends RefCounted
## SEASON-01 都市计划数据的客户端入口：核对服务端发来的视图，拼成界面要的条目。只读，不算经验、不改存档。
## 来源有两份：大厅里看本人档的 season 字段；局内任务进度看 game:raid-state 的 tasks（note_live），等级和奖励仍以本人档为准。
## 界面只调 state()，没有数据时是空字典。故意不写 class_name。

const Rules := preload("res://scripts/season/sp_rules.gd")
const D := preload("res://scripts/dailyquest/dq_data.gd")
const Txt := preload("res://scripts/season/sp_text.gd")
const Profile := D.Profile
const Unl := D.Unl

const LEVELS := 60
const OPEN := 0
const READY := 1
const DONE := 2
const LOCKED := 3                # 到级了，但没解锁进阶档
const LIVE: Array[String] = ["day", "week", "tq", "t", "ts", "wq", "w", "ws", "ch", "e", "es"]

static var page_open := false
static var _live := {}
static var _live_round := 0
static var _live_rev := 0
static var _key: Array = []
static var _cache := {}
static var _n := 0
static var _start := -1


## 局内任务进度到了（raid_view.gd 收到 game:raid-state 时调）
static func note_live(raw: Variant) -> void:
	var a := Profile.remote_actions()
	if a == null or not raw is Dictionary or (raw as Dictionary).size() != LIVE.size():
		return
	_live = raw
	_live_round = a.round_id()
	_live_rev = a.view_installs()
	_n += 1


static func open_level() -> bool:
	return D.open_level()


static func state() -> Dictionary:
	var a := Profile.remote_actions()
	if a == null:
		return {}
	# 局内那份只在同一轮、本人档没更新过时算数，理由同 dq_data.gd
	var live := not _live.is_empty() and _live_round == a.round_id() and _live_rev == a.view_installs()
	var key := [a.view_installs(), a.round_id(), _n if live else -1]
	if key != _key or _cache.is_empty():
		_key = key
		var raw := Profile.remote_season()
		var own: Variant = raw.get("day")
		# 局内跨进了新一季：等级、奖励还是上一季的，任务不能混着用
		if live and not raw.is_empty() and maxi(floori(float(int(_live.get("week", 0)) - start_week()) / float(weeks())), 0) == int(raw.get("s", -1)):
			raw = raw.duplicate()
			raw.merge(_live, true)
		_cache = read(raw)
		if not _cache.is_empty():
			_cache["own"] = int(own)
	return _cache


static func stamp() -> int:
	return hash(state())


static func _digits(v: Variant, top: int) -> Array[int]:
	var out: Array[int] = []
	if not v is String or (v as String).length() != LEVELS:
		return out
	for i in LEVELS:
		var n := (v as String).unicode_at(i) - 48
		if n < 0 or n > top:
			out.clear()
			return out
		out.append(n)
	return out


## 纯函数：服务端视图 → 整数化的副本；缺项、越界整份不认
static func read(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var r: Dictionary = raw
	var R := Rules.RULES
	var out := {}
	var ks: Array[String] = ["v", "s", "lv", "xp", "wk", "bank", "tier", "box", "boxc", "intro", "pay", "day", "week", "ch"]
	var one := D.ints(ks.map(func(k: String) -> Variant: return r.get(k)), ks.size())
	if one.is_empty():
		return {}
	for i in ks.size():
		out[ks[i]] = one[i]
	if int(out["v"]) != 1 or int(out["lv"]) > LEVELS or int(out["tier"]) > 2 or int(out["pay"]) > 1 or int(out["wk"]) > int(R["WEEK_CAP"]):
		return {}
	var ev: Dictionary = D.Rules.RULES["EVENT"]
	var weekly: Array = D.Rules.RULES["WEEKLY"]
	var daily: Array = R["DAILY"]
	var goals := int(ev["chapters"]) * int(ev["perWeek"])
	if int(out["ch"]) < 1 or int(out["ch"]) > int(ev["chapters"]):
		return {}
	var shape := {"tq": [daily.size(), 99], "t": [daily.size(), 1 << 50], "ts": [daily.size(), 2], "wq": [weekly.size(), 99], "ws": [weekly.size(), 2],
			"e": [goals, 1 << 50], "es": [goals, 2]}
	for k: String in shape:
		var got := D.ints(r.get(k), int(shape[k][0]), int(shape[k][1]))
		if got.is_empty():
			return {}
		out[k] = got
	for i in daily.size():
		if int(out["tq"][i]) >= (daily[i]["pool"] as Array).size():
			return {}
	if not r.get("w") is Array or (r["w"] as Array).size() != weekly.size():
		return {}
	var w: Array = []
	for i in weekly.size():
		var pool: Array = weekly[i]["pool"]
		if int(out["wq"][i]) >= pool.size():
			return {}
		var got := D.ints(r["w"][i], (pool[int(out["wq"][i])]["goals"] as Array).size())
		if got.is_empty():
			return {}
		w.append(got)
	out["w"] = w
	for k: String in ["f", "p", "r"]:
		var got := _digits(r.get(k), 9 if k == "r" else 2)
		if got.is_empty():
			return {}
		out[k] = got
	out["gift"] = str(r.get("gift", ""))
	var old: Variant = r.get("old")
	if not old is Array:
		return {}
	out["old"] = D.ints(old, (old as Array).size())
	out["last"] = D.ints(r.get("last"), 4)
	out["left"] = pack(r.get("left"))
	return out


## 一堆东西（往季没领的、一次领到的）：形状不对当成没有。gear 是装备编号，往季的是 "q品质"
static func pack(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var r: Dictionary = raw
	var one := D.ints([r.get("d"), r.get("c"), r.get("shard"), r.get("reveal"), r.get("rune")], 5)
	var pk := D.ints(r.get("picks"), 3)
	if one.is_empty() or pk.is_empty() or not r.get("gear") is Array or not r.get("skills") is Array:
		return {}
	var skills: Array = []
	for row: Variant in r["skills"]:
		if row is Array and (row as Array).size() == 2 and D.Inh.has(str(row[0])):
			skills.append([str(row[0]), int(row[1])])
	return {"d": one[0], "c": one[1], "shard": one[2], "reveal": one[3], "rune": one[4], "gear": (r["gear"] as Array).duplicate(), "skills": skills, "picks": pk}


# ---------------------------------------------------------------- 等级和奖励
static func theme(season: int) -> Dictionary:
	var list: Array = Rules.RULES["THEMES"]
	return list[season % list.size()]


static func theme_id(s: Dictionary) -> String:
	return str(theme(int(s["s"]))["id"])


## 从 lv 升到下一级要多少经验；满级后是一个补给箱
static func level_xp(lv: int) -> int:
	return int(Rules.RULES["BOX"]["xp"]) if lv >= LEVELS else int(Rules.RULES["XP"][floori(lv / 10.0)])


static func col_key(plus: bool) -> String:
	return "PLUS" if plus else "FREE"


## 第 i 格（从 0 起）的状态
static func cell(s: Dictionary, plus: bool, i: int) -> int:
	var st := int(s["p" if plus else "f"][i])
	return LOCKED if plus and st == READY and int(s["tier"]) == 0 else st


## 第 i 格里有什么：[[种类, 编号, 数量], …]。信用点按升到那一级时的档位算，没到的按现在的估
static func rewards(s: Dictionary, plus: bool, i: int) -> Array[Array]:
	var rk := int(s["r"][i]) if int(s["r"][i]) > 0 else D.rank()
	return resolve(Rules.RULES[col_key(plus)][i], theme(int(s["s"])), rk)


static func resolve(list: Array, th: Dictionary, rk: int) -> Array[Array]:
	var out: Array[Array] = []
	for r: Array in list:
		match str(r[0]):
			"d":
				out.append(["d", "", int(r[1])])
			"c":
				out.append(["c", "", int(r[1]) * rk])
			"shard", "reveal", "rune":
				out.append([str(r[0]), "", int(r[1])])
			"gear":
				out.append(["gear", "q%d" % int(r[1]), 1])
			"skill":
				out.append(["skill", str(th["skills"][int(r[1])]), int(r[2])])
			"pick":
				out.append(["pick", str(int(r[1])), 1])
	return out


## 一堆东西摊成同样的条目
static func items(g: Dictionary) -> Array[Array]:
	var out: Array[Array] = []
	if g.is_empty():
		return out
	if int(g["d"]) > 0:
		out.append(["d", "", int(g["d"])])
	if int(g["shard"]) > 0:
		out.append(["shard", "", int(g["shard"])])
	for i in [2, 1, 0]:
		if int(g["picks"][i]) > 0:
			out.append(["pick", str(i), int(g["picks"][i])])
	for row: Array in g["skills"]:
		out.append(["skill", str(row[0]), int(row[1])])
	var gear: Array = g["gear"]
	var sum := {}
	for u: Variant in gear:
		if str(u).length() == 2 and str(u).begins_with("q"):
			sum[str(u)] = int(sum.get(str(u), 0)) + 1
		else:
			out.append(["item", str(u), 1])
	for q: String in ["q4", "q3", "q2", "q1", "q0"]:
		if sum.has(q):
			out.append(["gear", q, int(sum[q])])
	for k: String in ["reveal", "rune"]:
		if int(g[k]) > 0:
			out.append([k, "", int(g[k])])
	if int(g["c"]) > 0:
		out.append(["c", "", int(g["c"])])
	return out


## 几格加起来一共有什么，购买页和规则页用
static func total(s: Dictionary, plus: bool, from: int, to: int) -> Dictionary:
	var g := {"d": 0, "c": 0, "shard": 0, "reveal": 0, "rune": 0, "gear": [], "skills": [], "picks": [0, 0, 0]}
	for i in range(from, mini(to, LEVELS)):
		for r: Array in rewards(s, plus, i):
			match str(r[0]):
				"d", "c", "shard", "reveal", "rune":
					g[r[0]] = int(g[r[0]]) + int(r[2])
				"gear":
					(g["gear"] as Array).append(str(r[1]))
				"skill":
					var hit := false
					for row: Array in g["skills"]:
						if row[0] == r[1]:
							row[1] = int(row[1]) + int(r[2])
							hit = true
					if not hit:
						(g["skills"] as Array).append([str(r[1]), int(r[2])])
				"pick":
					g["picks"][int(r[1])] = int(g["picks"][int(r[1])]) + 1
	return g


## 两档合起来的
static func both(s: Dictionary, from: int, to: int) -> Dictionary:
	var g := total(s, false, from, to)
	var p := total(s, true, from, to)
	for k: String in ["d", "c", "shard", "reveal", "rune"]:
		g[k] = int(g[k]) + int(p[k])
	(g["gear"] as Array).append_array(p["gear"])
	(g["skills"] as Array).append_array(p["skills"])
	for i in 3:
		g["picks"][i] = int(g["picks"][i]) + int(p["picks"][i])
	return g


## 现在能领几格（含补给箱和往季的）
static func claimable(s: Dictionary) -> int:
	var n := (s["f"] as Array).count(READY)
	if int(s["tier"]) > 0:
		n += (s["p"] as Array).count(READY)
	return n + (1 if int(s["box"]) > 0 else 0) + (0 if (s["left"] as Dictionary).is_empty() else 1)


# ---------------------------------------------------------------- 任务
static func _with(e: Dictionary, xp: int) -> Dictionary:
	e["xp"] = xp
	return e


static func today(s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list: Array = Rules.RULES["DAILY"]
	for i in list.size():
		var q: Dictionary = list[i]["pool"][int(s["tq"][i])]
		out.append(_with(D.entry("t%d" % i, str(q["id"]), q["goals"], [s["t"][i]], int(s["ts"][i]), 0, 0), int(list[i]["xp"])))
	return out


static func weekly(s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list: Array = D.Rules.RULES["WEEKLY"]
	for i in list.size():
		var q: Dictionary = list[i]["pool"][int(s["wq"][i])]
		out.append(_with(D.entry("w%d" % i, str(q["id"]), q["goals"], s["w"][i], int(s["ws"][i]), 0, 0), int(Rules.RULES["WEEKLY_XP"][i])))
	return out


## 本季第 ch 章（从 0 起）的三条
static func chapter(s: Dictionary, ch: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var per := int(D.Rules.RULES["EVENT"]["perWeek"])
	var evs: Array = D.Rules.RULES["EVENTS"]
	var goals: Array = evs[int(s["s"]) % evs.size()]["goals"]
	for i in range(ch * per, (ch + 1) * per):
		out.append(_with(D.entry("e%d" % i, "", [goals[i]], [s["e"][i]], int(s["es"][i]), 0, 0), int(Rules.RULES["EVENT_XP"][ch])))
	return out


static func all_tasks(s: Dictionary) -> Array[Dictionary]:
	var out := today(s)
	out.append_array(weekly(s))
	for i in int(s["ch"]):
		out.append_array(chapter(s, i))
	return out


static func find_task(s: Dictionary, at: String) -> Dictionary:
	for e: Dictionary in all_tasks(s):
		if str(e["at"]) == at:
			return e
	return {}


## 做完没换的，[今日, 本周, 本季]
static func ready_subs(s: Dictionary) -> Array[int]:
	return [(s["ts"] as Array).count(READY), (s["ws"] as Array).count(READY), (s["es"] as Array).count(READY)]


static func tasks_ready(s: Dictionary) -> int:
	var r := ready_subs(s)
	return r[0] + r[1] + r[2]


## 三个页签各有没有事做：[等级回馈, 都市任务, 都市赠礼]
static func ready_tabs(s: Dictionary) -> Array[bool]:
	if s.is_empty():
		return [false, false, false]
	return [claimable(s) > 0 or picks() > 0, tasks_ready(s) > 0, gift_open(s) or not (s["old"] as Array).is_empty()]


static func gift_open(s: Dictionary) -> bool:
	return int(s["tier"]) > 0 and str(s["gift"]) == "" and int(s["lv"]) >= int(Rules.RULES["GIFT_LEVEL"])


## 等级奖励送的自选还剩几次（开户送的那次在任务页挑）
static func picks() -> int:
	var q := D.state()
	return D.picks(q) - int(q["picks"][0]) if not q.is_empty() else 0


static func news() -> bool:
	if not open_level():
		return false
	var s := state()
	return not s.is_empty() and (ready_tabs(s).has(true) or fresh(s))


## 这一季的介绍还没看过
static func fresh(s: Dictionary) -> bool:
	return int(s["intro"]) <= int(s["s"])


# ---------------------------------------------------------------- 时间（只用服务端时间）
## 第 0 季第一周的周序号
static func start_week() -> int:
	if _start < 0:
		var t := Time.get_unix_time_from_datetime_string(str(D.Rules.RULES["EVENT"]["start"]).left(19)) - 8 * 3600
		_start = floori(((float(t) * 1000.0 + D.SHIFT_MS) / D.DAY_MS + 3.0) / 7.0)
	return _start


static func weeks() -> int:
	return int(D.Rules.RULES["EVENT"]["weeks"])


## 本季第几周，从 0 数
static func week_no(s: Dictionary) -> int:
	return clampi(int(s["week"]) - start_week() - int(s["s"]) * weeks(), 0, weeks() - 1)


## 这一季的最后一周：多做的经验没有下周可补，季末折成信用点
static func last_week(s: Dictionary) -> bool:
	return week_no(s) == weeks() - 1


static func season_end(s: Dictionary) -> int:
	return D.week_end(s, weeks() - week_no(s))


static func left_ms(s: Dictionary) -> int:
	return maxi(season_end(s) - D.now_ms(), 0)


## 等级、上限这些只在本人档里，所以看本人档是哪天的，不看局内那份
static func stale(s: Dictionary) -> bool:
	return not s.is_empty() and D.stale(s.merged({"day": s["own"]}, true))
