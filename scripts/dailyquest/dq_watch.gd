extends Control
## QUEST-01 局内追踪条：平时不占屏幕，任务往前走了才在小地图下面冒几秒（样子沿用 qs_track.gd），做完了打勾划掉。
## 数量少的任务每动一下都报，数量多的只在 25% / 50% / 75% 报，免得打怪时一直挂着。
## 由 ph_ctl.gd 建，只在联机关卡里跑，每 0.5 秒看一次。新手引导、大地图、任务页、背包开着时不出来。
## 故意不写 class_name。

const D := preload("res://scripts/dailyquest/dq_data.gd")
const Season := preload("res://scripts/season/sp_data.gd")
const Track := preload("res://scripts/quest/qs_track.gd")
const WorldPage := preload("res://scripts/worldmap/world_map.gd")
const Sfx := preload("res://scripts/sfx.gd")

const POLL := 0.5
const HOLD := 4.0
const FEW := 5                  # 目标不超过这个数：每次都报
const AT := Vector2(14.0, 254.0)      # 和新手任务同一个位置，两个不会同时出现

var main: Node
var _track: Track
var _last := {}                 # 编号 → [任务名, 进度, 状态]
var _round := -1
var _stamp := 0
var _queue: Array[Dictionary] = []      # 做完的排队报，最多三条
var _show := {}
var _t := 0.0
var _poll := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	name = "QuestWatch"


func _process(dt: float) -> void:
	if _t > 0.0:
		_t -= dt
		if _t <= 0.0:
			_next()
		elif not _show.is_empty() and _t < 0.3:
			_track.modulate.a = _t / 0.3
	_poll -= dt
	if _poll > 0.0:
		return
	_poll = POLL
	if _track != null:
		_track.visible = _clear()
	var a := D.Profile.remote_actions()
	if a == null or not is_instance_valid(main.get("level")) or not D.open_level():
		_reset(-1)
		return
	if a.round_id() != _round:
		_reset(a.round_id())
	var st := hash([D.stamp(), Season.stamp()])
	if st == _stamp:
		return
	_stamp = st
	feed(entries(D.state(), Season.state()))


func _reset(r: int) -> void:
	_round = r
	_last.clear()
	_stamp = 0
	_queue.clear()
	if not _show.is_empty():
		_show = {}
		_t = 0.0
		_track.show_quest({})


## 屏幕上现在能不能放
func _clear() -> bool:
	return not D.page_open and not Season.page_open and not WorldPage.showing and get_tree().get_first_node_in_group("newbie_quest") == null \
			and not bool(main.call("_level_bag_open"))


## 每日任务和都市计划的任务放一起报
static func entries(s: Dictionary, p: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not s.is_empty():
		out = D.dailies(s)
	if not p.is_empty():
		out.append_array(Season.all_tasks(p))
	return out


## 和上一份比，挑出该报的。第一份只记不报
func feed(list: Array[Dictionary]) -> void:
	if list.is_empty():
		return
	var first := _last.is_empty()
	var best := {}
	var best_k := -1.0
	for e: Dictionary in list:
		var at := str(e["at"])
		var id := str(e["id"]) + str(e["metric"])
		var was: Variant = _last.get(at)
		_last[at] = [id, int(e["have"]), int(e["st"])]
		if first or not was is Array or str(was[0]) != id:
			continue
		if int(was[2]) == D.OPEN and int(e["st"]) == D.READY:
			if _queue.size() < 3:
				_queue.append(e)
			continue
		if int(e["st"]) != D.OPEN or int(e["have"]) <= int(was[1]) or not worth(int(was[1]), int(e["have"]), int(e["need"])):
			continue
		var k := float(e["have"]) / float(e["need"])
		if k > best_k:
			best_k = k
			best = e
	if not _queue.is_empty():
		if _show.is_empty() or int(_show["st"]) == D.OPEN:
			_next()
	elif not best.is_empty():
		_put(best)


static func worth(was: int, now: int, need: int) -> bool:
	return need <= FEW or floori(float(was) * 4.0 / float(need)) != floori(float(now) * 4.0 / float(need))


func _next() -> void:
	if not _queue.is_empty():
		_put(_queue.pop_front())
	elif not _show.is_empty():
		_show = {}
		if not _track.busy():
			_track.show_quest({})


func _put(e: Dictionary) -> void:
	if _track == null:
		_track = Track.new()
		add_child(_track)
		_track.place(AT)
	_track.visible = _clear()
	_track.modulate.a = 1.0
	var same := not _show.is_empty() and str(_show["at"]) == str(e["at"])
	_show = e
	_t = HOLD
	if not same:
		_track.show_quest({"goal": str(e["title"]), "side": true})
	_track.set_count(int(e["have"]), int(e["need"]))
	if int(e["st"]) == D.READY:
		_t = 2.4
		_track.set_note("搞定！手机里领奖")
		if _track.visible:
			Sfx.play("ui_toast", -7.0)
		var id := e
		get_tree().create_timer(1.3).timeout.connect(func() -> void:
			if is_same(_show, id):
				_track.complete({}))
