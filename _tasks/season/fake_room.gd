extends RefCounted
## 任务页和都市计划自检共用的假服务端：只在内存里发账号视图和回执，不连服、不写存档。
## quest 和 season 是两份视图的原样，改完调 push()；页面发来的意图在 t.sent 里，answer() 按最后一条回。

const Profile := preload("res://scripts/raid_profile.gd")
const Rules := preload("res://scripts/dailyquest/dq_rules.gd")
const DAY0 := 20816              # 2026-12-29，第 0 季第一周的星期二
const WEEK0 := 2974


class Transport:
	extends RefCounted
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := true
	var sent: Array[Dictionary] = []

	func account_action(intent: Dictionary) -> bool:
		sent.append(intent.duplicate(true))
		return true


var t := Transport.new()
var rev := 0
var now := 0
var round_no := 1
var quest := {"v": 1, "day": DAY0, "week": WEEK0, "dq": [0, 1, 1, 2, 0], "d": [2, 1, 10, 0, 1], "ds": [0, 1, 2, 0, 1], "sw": 0, "pot": [24, 600, 10], "picks": [1, 0, 0, 0]}
var season := {}
var row := {"format": 2, "lv": 26, "realm": 2, "xp": 0.5, "weapon": "fist", "lingshi": 12840, "diamonds": 2360, "shards": 640,
		"wxp": {"fist": [5, 0], "sword": [1, 0], "fajue": [1, 0]}, "stash_cap": 60, "garage": [], "weekly": [0, 0, 0, 1, 0],
		"stats": {"raids": 2, "out": 0, "dead": 0, "best": 0, "kills": 0, "pk_kills": 0, "arena_wins": 0},
		"stash": [], "gear": [], "ring_cap": 1, "ring": [], "carry": []}


func _init() -> void:
	set_day(0)
	season = blank()


func set_day(n: int) -> void:
	now = (DAY0 + n) * 86400000 + 6 * 3600000
	for s: Dictionary in [quest, season]:
		if not s.is_empty():
			s["day"] = DAY0 + n
			s["week"] = WEEK0 + floori((n + 1) / 7.0)


## 刚开季的空白一份
static func blank() -> Dictionary:
	return {"v": 1, "day": DAY0, "week": WEEK0, "s": 0, "lv": 0, "xp": 0, "wk": 0, "bank": 0, "tier": 0,
			"f": "0".repeat(60), "p": "0".repeat(60), "r": "0".repeat(60), "box": 0, "boxc": 0, "gift": "", "old": [], "intro": 1, "pay": 1,
			"tq": [0, 0, 0, 0], "t": [0, 0, 0, 0], "ts": [0, 0, 0, 0], "wq": [0, 0, 0, 0, 0], "w": Rules.RULES["WEEKLY"].map(func(o: Dictionary) -> Array: return (o["pool"][0]["goals"] as Array).map(func(_g: Array) -> int: return 0)), "ws": [0, 0, 0, 0, 0], "ch": 1,
			"e": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "es": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]}


## 到了 lv 级，前 got 格领过
func level(lv: int, got: int, got_plus := 0) -> void:
	season["lv"] = lv
	season["f"] = "2".repeat(got) + "1".repeat(lv - got) + "0".repeat(60 - lv)
	season["p"] = "2".repeat(got_plus) + "1".repeat(lv - got_plus) + "0".repeat(60 - lv)
	season["r"] = "2".repeat(lv) + "0".repeat(60 - lv)


func bind() -> bool:
	Profile.path_override = OS.get_temp_dir().path_join("xiuxian-fake-none-%d.json" % OS.get_process_id())
	Profile.bind_remote(t)
	scene("lobby")
	push()
	return Profile.remote_ready()


func emit(kind: String, d: Dictionary) -> void:
	t.received.emit(kind, d, PackedFloat32Array())


func scene(map: String) -> void:
	emit("baseline", {"recoveryId": round_no, "scene": {"mapId": map}})


func push(request := "") -> void:
	rev += 1
	row["quest"] = quest
	row["season"] = season
	emit("game:account", {"recoveryId": round_no, "baseRevision": 0, "revision": rev, "requestId": request,
			"body": JSON.stringify(row), "index": 0, "count": 1, "serverTimeMs": now})


func answer(code := "OK", detail := {}, key := "quest") -> void:
	var id := str(t.sent[-1]["requestId"])
	if code == "OK":
		push(id)
	var r := {"version": 1, "requestId": id, "code": code, "recoveryId": round_no, "revision": rev}
	if not detail.is_empty():
		r[key] = detail
	emit("game:account-result", r)
