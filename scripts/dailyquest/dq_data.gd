extends RefCounted
## QUEST-01 每日任务数据的客户端入口：核对服务端发来的视图，拼成界面要的条目。只读，不算进度、不改存档。
## 每周和本季任务 2026-12-29 起归都市计划（scripts/season/sp_data.gd），那边也用这里的 entry() 和 ints()。
## 来源有两份：大厅里看本人档的 quest 字段；局内本人档不会随击杀下发，看 game:raid-state 里那份（note_live）。
## 界面只调 state()，它返回已经核对过的字典，没有数据时是空字典。故意不写 class_name。

const Rules := preload("res://scripts/dailyquest/dq_rules.gd")
const Txt := preload("res://scripts/dailyquest/dq_text.gd")
const Profile := preload("res://scripts/raid_profile.gd")
const Econ := preload("res://scripts/economy/econ_rules.gd")
const Unl := preload("res://scripts/unlocks.gd")
const Inh := preload("res://scripts/inherit/inherit_defs.gd")

const DAY_MS := 86400000
const SHIFT_MS := 14400000        # 北京时间 04:00 换日，在 UTC 上就是前移四小时
const OPEN := 0
const READY := 1                  # 做完了，能领
const DONE := 2                   # 领过了
const PICKS: Array[String] = ["first", "common", "t2", "t3"]

static var page_open := false     # 任务页开着没有：触屏层让出触摸、追踪条收起都看它
static var _live := {}
static var _live_round := 0
static var _live_rev := 0
static var _key: Array = []
static var _cache := {}
static var _n := 0


## 局内进度到了（raid_view.gd 收到 game:raid-state 时调）
static func note_live(raw: Variant) -> void:
	var a := Profile.remote_actions()
	if a == null or not raw is Dictionary:
		return
	_live = raw
	_live_round = a.round_id()
	_live_rev = a.view_installs()
	_n += 1


static func open_level() -> bool:
	return Profile.is_remote() and Unl.has("quest")


## 核对过的视图；没连上、没开放、形状不对都是 {}
static func state() -> Dictionary:
	var a := Profile.remote_actions()
	if a == null:
		return {}
	# 局内那份只在同一轮、本人档没更新过时算数：领了奖本人档会先到，不能被旧进度盖回去
	var live := not _live.is_empty() and _live_round == a.round_id() and _live_rev == a.view_installs()
	var key := [a.view_installs(), a.round_id(), _n if live else -1]
	if key != _key or _cache.is_empty():
		_key = key
		_cache = read(_live if live else Profile.remote_quest())
	return _cache


## 变没变：界面和红点拿它比
static func stamp() -> int:
	return hash(state())


static func ints(v: Variant, n: int, top := 1 << 50) -> Array[int]:
	var out: Array[int] = []
	if not v is Array or (v as Array).size() != n:
		return out
	for x: Variant in v:
		if not (x is int or x is float) or float(x) != floorf(float(x)) or float(x) < 0.0 or float(x) > float(top):
			out.clear()
			return out
		out.append(int(x))
	return out


## 纯函数：服务端视图 → 整数化的副本；缺项、越界整份不认
static func read(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var r: Dictionary = raw
	var slots: Array = Rules.RULES["DAILY_SLOTS"]
	var out := {}
	var one := ints([r.get("v"), r.get("day"), r.get("week"), r.get("sw")], 4)
	if one.is_empty() or one[0] != 1 or one[3] > 1:
		return {}
	var ks: Array[String] = ["v", "day", "week", "sw"]
	for i in ks.size():
		out[ks[i]] = one[i]
	var shape := {"dq": [slots.size(), 99], "d": [slots.size(), 1 << 50], "ds": [slots.size(), 2], "pot": [3, 1 << 50], "picks": [PICKS.size(), 1 << 50]}
	for k: String in shape:
		var got := ints(r.get(k), int(shape[k][0]), int(shape[k][1]))
		if got.is_empty():
			return {}
		out[k] = got
	for i in slots.size():
		if int(out["dq"][i]) >= (slots[i]["pool"] as Array).size():
			return {}
	return out


# ---------------------------------------------------------------- 条目
## 一条任务：{at 领奖编号, id, title, goal, icon, metric, have, need, st, gain [星钻, 信用点, 觉醒碎片], alt 另一个可选目标或 {}, swap 换任务的位置名或 ""}
static func entry(at: String, id: String, goals: Array, have: Array, st: int, diamonds: int, credits: int, shards := 0) -> Dictionary:
	# 两个目标做一个就行：拿离完成更近的那个当主目标
	var best := 0
	for i in goals.size():
		if float(have[i]) / float(goals[i][1]) > float(have[best]) / float(goals[best][1]):
			best = i
	var m := str(goals[best][0])
	var need := int(goals[best][1])
	var alt := {}
	if goals.size() > 1:
		var j := 1 - best
		alt = {"goal": Txt.goal(str(goals[j][0]), int(goals[j][1])), "metric": str(goals[j][0]), "have": int(have[j]), "need": int(goals[j][1])}
	return {"at": at, "id": id, "title": Txt.title(id, m, need), "goal": Txt.goal(m, need), "icon": Txt.icon(m), "metric": m,
			"have": need if st != OPEN else mini(int(have[best]), need), "need": need, "st": st, "gain": [diamonds, credits * rank(), shards], "alt": alt, "swap": ""}


static func rank() -> int:
	return Econ.player_rank(Unl.lv())


static func dailies(s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pay: Dictionary = Rules.RULES["DAILY"]
	var slots: Array = Rules.RULES["DAILY_SLOTS"]
	for i in slots.size():
		var q: Dictionary = slots[i]["pool"][int(s["dq"][i])]
		var e := entry("d%d" % i, str(q["id"]), q["goals"], [s["d"][i]], int(s["ds"][i]), int(pay["diamonds"]), int(pay["credits"]), int(pay["shards"]))
		e["slot"] = str(slots[i]["slot"])
		if bool(slots[i]["swap"]) and int(s["sw"]) == 0 and int(e["st"]) == OPEN:
			e["swap"] = str(slots[i]["slot"])
		out.append(e)
	return out


## 一列里做完了几条
static func done_n(col: Array) -> int:
	var n := 0
	for v: int in col:
		n += 1 if v != OPEN else 0
	return n


## 还有几次自选没挑。first 那次在任务页里挑，其余的跟着都市计划走
static func picks(s: Dictionary, first_only := false) -> int:
	var n := 0
	for i in (s.get("picks", []) as Array).size():
		n += int(s["picks"][i]) if i == 0 or not first_only else 0
	return n


## 下一次该挑哪种："" = 没有
static func next_pick(s: Dictionary, first_only := false) -> String:
	for i in (s.get("picks", []) as Array).size():
		if int(s["picks"][i]) > 0 and (i == 0 or not first_only):
			return PICKS[i]
	return ""


static func pick_ids(kind: String) -> Array:
	match kind:
		"first":
			return Rules.RULES["FIRST"]
		"common":
			return Inh.released_ids(0) + Inh.released_ids(1)
		"t2":
			return Inh.released_ids(2)
		"t3":
			return Inh.released_ids(3)
	return []


## 一键能领几项
static func claimable(s: Dictionary) -> int:
	return (s["ds"] as Array).count(READY) + (1 if (s["pot"] as Array).any(func(n: int) -> bool: return n > 0) else 0)


static func news() -> bool:
	if not open_level():
		return false
	var s := state()
	return not s.is_empty() and (claimable(s) > 0 or picks(s, true) > 0)


# ---------------------------------------------------------------- 时间（只用服务端时间）
static func now_ms() -> int:
	return Profile.remote_now_ms()


static func day_end(s: Dictionary) -> int:
	return (int(s["day"]) + 1) * DAY_MS - SHIFT_MS


static func week_end(s: Dictionary, weeks := 1) -> int:
	# 第 n 周的星期一是日序号 n × 7 - 3
	return ((int(s["week"]) + weeks) * 7 - 3) * DAY_MS - SHIFT_MS


## 跨了日界，手里这份已经过期
static func stale(s: Dictionary) -> bool:
	var t := now_ms()
	return t > 0 and not s.is_empty() and t >= day_end(s)
