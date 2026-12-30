extends SceneTree
## NET-01：随账号走的进度（客户端这一侧）、存档抖动不冻人、单机存档写一半不坏档。只用假传输和临时文件，不碰玩家的档。
## 跑法：Godot --headless --path 游戏源码 -s res://_tasks/net_local/account/notes_selftest.gd

const Profile := preload("res://scripts/raid_profile.gd")
const Proxy := preload("res://scripts/net_v2/profile_proxy.gd")
const QStore := preload("res://scripts/quest/qs_store.gd")
const Own := preload("res://scripts/vehicle/vh_own.gd")
const Store := preload("res://scripts/worldmap/map_store.gd")
const Explore := preload("res://scripts/worldmap/map_explore.gd")
const WHO := "0123456789abcdef"


class FakeTransport:
	extends RefCounted
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := true
	var sent: Array[Dictionary] = []

	func account_action(intent: Dictionary) -> bool:
		# 和真的桥一样过一遍文字，数字类型、不能转的内容都会在这里露出来
		sent.append(JSON.parse_string(JSON.stringify(intent)))
		return true

	func deliver(kind: String, payload: Dictionary) -> void:
		received.emit(kind, JSON.parse_string(JSON.stringify(payload)), PackedFloat32Array())


class Sheet:
	extends RefCounted
	var id := "city"
	var fog := true
	var rect := Rect2(-2048.0, -2048.0, 4096.0, 4096.0)
	var cell := 32.0
	var cols := 128
	var rows := 128
	var land := PackedByteArray()


var _bad := 0
var _net: FakeTransport
var _round := 0


func _initialize() -> void:
	_run.call_deferred()


func _is(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
		push_error("没过：" + what)


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _last(k: String) -> Dictionary:
	for i in range(_net.sent.size() - 1, -1, -1):
		var m: Dictionary = _net.sent[i]
		if str(m["op"]) == "note" and str(m["action"]["k"]) == k:
			return m
	return {}


func _reply(m: Dictionary, code := "OK") -> void:
	_net.deliver("game:account-result", {"version": 1, "requestId": m["requestId"], "code": code, "recoveryId": _round})


func _base() -> void:
	_round += 1
	_net.deliver("baseline", {"recoveryId": _round, "scene": {"mapId": "lobby"}})
	var view := {"format": 2, "lv": 1, "realm": 0, "xp": 0, "weapon": "fist", "lingshi": 300, "diamonds": 1000, "stash_cap": 60,
			"garage": ["wolf"], "weekly": [1, 0, 0, 0], "wxp": {"fist": [1, 0], "sword": [1, 0], "fajue": [1, 0]},
			"stats": {"raids": 0, "out": 0, "dead": 0, "best": 0, "kills": 0, "pk_kills": 0, "arena_wins": 0},
			"stash": [], "gear": [], "ring_cap": 1, "ring": [], "carry": [], "field_from_a_newer_server": {"x": 1}}
	_net.deliver("game:account", {"recoveryId": _round, "baseRevision": 0, "revision": _round * 100, "requestId": "", "index": 0, "count": 1,
			"body": JSON.stringify(view)})


func _notes(newbie: Dictionary, ride: Dictionary) -> void:
	_net.deliver("game:notes", {"recoveryId": _round, "who": WHO, "newbie": newbie, "ride": ride, "badges": null})


func _run() -> void:
	_save_file()
	_net = FakeTransport.new()
	Profile.bind_remote(_net)
	_base()
	await _wait(0.1)
	_is(Profile.remote_ready(), "多出一个不认识的字段就拒收整份账号")
	_is(_net.sent.is_empty() and not QStore.enabled() and not Store.online(), "没开新房间也发了进度")
	await _notes_flow()
	await _freeze_flow()
	await _map_flow()
	Profile.unbind_remote()
	_map_local()
	print("NOTES RESULT pass=%s bad=%d" % [_bad == 0, _bad])
	quit(0 if _bad == 0 else 1)


func _notes_flow() -> void:
	Profile.bind_remote(_net, true)
	_net.sent.clear()
	_round = 0
	_base()
	await process_frame
	await process_frame
	var open := _last("open")
	_is(not open.is_empty() and int(open["recoveryId"]) == _round, "本人档到了没去要进度")
	_is(not QStore.enabled() and QStore.cur() == "" and not Own.ride_ready(), "没收到进度就当成新号")
	var fresh := {"cur": "1-1", "done": [], "seen": [], "life": [], "later": [], "back": "", "skip": false}
	_notes(fresh, {"car": "", "skins": {}})
	_reply(open)
	_is(QStore.enabled() and QStore.cur() == "1-1" and QStore.active(), "新号没从第一条开始")
	QStore.mark_done("1-1")
	QStore.mark_life("bag")
	QStore.set_cur("1-2")
	QStore.mark_seen("attack")
	var first := _last("newbie")
	_is(first["action"]["state"]["life"] == ["bag"] and first["action"]["state"]["done"] == ["1-1"], "任务进度的写法不对")
	_is(_net.sent.size() == 2, "上一份没确认就又发了")
	_reply(first)
	var second := _last("newbie")
	_is(second["action"]["state"]["cur"] == "1-2" and second["action"]["state"]["seen"] == ["attack"], "攒着的改动没合成最新一份")
	# 没等到回执就断线：重连后先重新打开，再补送；服务端给的旧进度不能盖掉本机的
	_net.deliver("state", {"state": "reconnecting"})
	_is(not Profile.remote_playable(), "断线了还能动")
	_net.deliver("state", {"state": "ready"})
	_base()
	await process_frame
	await process_frame
	_is(_net.sent.back()["action"]["k"] == "open", "重连后没重新打开")
	_notes({"cur": "1-1", "done": ["1-1"], "seen": [], "life": ["bag"], "later": [], "back": "", "skip": false}, {"car": "", "skins": {}})
	_is(QStore.cur() == "1-2" and QStore.seen("attack"), "重连把还没送到的进度冲掉了")
	_reply(_net.sent.back())
	_is(_net.sent.back()["action"]["k"] == "newbie", "没补送")
	_reply(_net.sent.back())
	# 座驾
	_is(Own.ride_ready() and Own.ride_car() == "cat" and Own.ride_skin("wolf") == 0, "默认座驾")
	Own.save_ride("wolf", {"wolf": 2, "tank": 1})
	_is(Own.ride_car() == "wolf" and Own.ride_skin("wolf") == 2, "换车没有立刻生效")
	_is(_last("ride")["action"]["state"] == {"car": "wolf", "skins": {"wolf": 2.0}}, "座驾的写法不对")
	_reply(_last("ride"), "NOT_OWNED")
	var n := _net.sent.size()
	Own.save_ride("jet", {})
	Own.save_ride("wolf", {"wolf": 2})
	_is(_net.sent.size() == n, "没有的车、没变的内容也送了")
	# 服务端一时不行：自己再送
	QStore.mark_seen("dodge")
	_reply(_last("newbie"), "STORE_UNAVAILABLE")
	n = _net.sent.size()
	await _wait(4.3)
	_is(_net.sent.size() == n + 1 and _last("newbie")["action"]["state"]["seen"].has("dodge"), "没有自己重试")
	_reply(_last("newbie"))


func _freeze_flow() -> void:
	var n := _net.sent.size()
	_net.deliver("game:save-error", {"code": "COMMIT_UNKNOWN"})
	_is(not Profile.remote_ready() and Profile.remote_playable(), "存档抖动时应该只挡买卖、不挡走路出招")
	await _wait(1.3)
	_is(_net.sent.size() == n + 1 and _net.sent.back()["op"] == "refresh", "没有自己去核对账号")
	_net.deliver("game:account-result", {"version": 1, "requestId": _net.sent.back()["requestId"], "code": "COMMIT_UNKNOWN", "recoveryId": _round})
	await _wait(3.4)
	_is(_net.sent.size() == n + 2, "一次没成就不再核对")
	var id := str(_net.sent.back()["requestId"])
	_net.deliver("game:account", {"recoveryId": _round, "baseRevision": 0, "revision": _round * 100 + 1, "requestId": id, "index": 0, "count": 1, "body": JSON.stringify(
			{"format": 2, "lv": 1, "realm": 0, "xp": 0, "weapon": "fist", "lingshi": 250, "diamonds": 1000, "stash_cap": 60, "garage": ["wolf"],
			"weekly": [1, 0, 0, 0], "wxp": {"fist": [1, 0], "sword": [1, 0], "fajue": [1, 0]},
			"stats": {"raids": 0, "out": 0, "dead": 0, "best": 0, "kills": 0, "pk_kills": 0, "arena_wins": 0},
			"stash": [], "gear": [], "ring_cap": 1, "ring": [], "carry": []})})
	_net.deliver("game:account-result", {"version": 1, "requestId": id, "code": "OK", "recoveryId": _round, "revision": _round * 100 + 1})
	_is(Profile.remote_ready() and Profile.lingshi() == 250, "对上账后没解冻")
	_net.deliver("game:save-error", {"code": "LEASE_LOST"})
	_is(not Profile.remote_playable(), "号已经在别处登录，这边还能玩")
	n = _net.sent.size()
	await _wait(1.3)
	_is(_net.sent.size() == n, "号都没了还在核对")
	_base()
	await process_frame
	await process_frame
	_reply(_net.sent.back())
	_is(Profile.remote_playable(), "重新进房后没恢复")


func _map_flow() -> void:
	Store.path_override = OS.get_temp_dir().path_join("xiuxian-map-%d.json" % OS.get_process_id())
	Store.forget()
	var sheet := Sheet.new()
	sheet.land.resize(2048)
	sheet.land.fill(255)
	var e := Explore.new()
	e.setup(sheet)
	var ask := _last("map-get")
	_is(ask["action"]["level"] == "city", "进图没去要探索进度")
	e.tick(Vector2(0, 0), 0.1)
	e.pins.append([10.0, 20.0, 1])
	var here := e.opened
	_is(here > 0 and _last("map").is_empty(), "没拿到服务端那份就先送了")
	# 服务端已经有另一处开过、也有插点
	var far := PackedByteArray()
	far.resize(2048)
	far[0] = 1
	var none := PackedByteArray()
	none.resize(2048)
	var count := ceili(2048.0 / 720.0)
	for i in count:
		var to := mini((i + 1) * 720, 2048)
		_net.deliver("game:map", {"recoveryId": _round, "level": "city", "index": i, "count": count, "at": i * 720,
				"grid": {"cols": 128, "rows": 128, "x0": -2048, "z0": -2048, "cell": 32}, "pins": [[1, 2, 0]],
				"seen": Marshalls.raw_to_base64(far.slice(i * 720, to)), "shown": Marshalls.raw_to_base64(none.slice(i * 720, to))})
	_reply(ask)
	e.tick(Vector2(0, 0), 0.1)
	_is(e.seen[0] == 1 and e.opened == here + 1, "两边没有取并集")
	_is(e.pins.size() == 1 and e.pins[0][0] == 10.0, "刚插的点被旧的盖掉了")
	var got := []
	while _last("map") != {} and not got.has(_last("map")["requestId"]):
		got.append(_last("map")["requestId"])
		_is(JSON.stringify(_last("map")).length() <= 3072, "一条超过了桥的上限")
		_reply(_last("map"))
	_is(got.size() == 2, "只该送变过的那一段和插点，送了 %d 条" % got.size())
	_is(_last("map")["action"]["pins"] == [[10.0, 20.0, 1.0]], "插点没送")
	# 再走远一点只送变过的段；重开时先用本机缓存画，不等服务端
	e.tick(Vector2(1500, 1500), 0.1)
	e.save()
	_is(_last("map")["action"]["at"] == 1440.0, "段的位置不对")
	_reply(_last("map"))
	var again := Explore.new()
	again.setup(sheet)
	_is(again.opened == e.opened and again.pins.size() == 1, "本机缓存没读回来")
	_reply(_last("map-get"))
	var n := _net.sent.size()
	again.tick(Vector2(-1e6, 0), 0.1)
	_is(_net.sent.size() == n + 1, "服务端没有这张图时要把本机的整份补上去")
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Store.path_override))
	_is(all["who"].keys() == ["u:" + WHO], "缓存没按账号分开")
	DirAccess.remove_absolute(Store.path_override)
	Store.path_override = ""
	Store.forget()


# 不联机：探索照旧只存本机、记在 local 名下
func _map_local() -> void:
	Store.path_override = OS.get_temp_dir().path_join("xiuxian-map-l-%d.json" % OS.get_process_id())
	Store.forget()
	var sheet := Sheet.new()
	sheet.land.resize(2048)
	sheet.land.fill(255)
	var e := Explore.new()
	e.setup(sheet)
	e.tick(Vector2(0, 0), 0.1)
	e.commit()
	e.pins.append([1.0, 2.0, 0])
	e.save()
	Store.forget()
	var again := Explore.new()
	again.setup(sheet)
	_is(again.seen == e.seen and again.shown == e.shown and again.opened == e.opened and again.opened > 0 and again.pins == e.pins, "单机探索读写")
	_is(Store.who() == "local", "单机进度换了名下")
	DirAccess.remove_absolute(Store.path_override)
	Store.path_override = ""
	Store.forget()


# 单机存档：写一半、换名换到一半、内容坏掉，都要能读回最近一份好的
func _save_file() -> void:
	var p := OS.get_temp_dir().path_join("xiuxian-save-%d.json" % OS.get_process_id())
	Profile.path_override = p
	var put := func(path: String, text: String) -> void:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	var reload := func() -> int:
		Profile._d = {}
		return Profile.lingshi()
	Profile._d = {}
	Profile.data()["lingshi"] = 111
	Profile.save()
	Profile.data()["lingshi"] = 222
	Profile.save()
	var text := FileAccess.get_file_as_string(p)
	_is(JSON.parse_string(text) == JSON.parse_string(JSON.stringify(Profile._d)), "存档格式变了")
	_is(reload.call() == 222 and not FileAccess.file_exists(p + ".tmp"), "正常存读")
	put.call(p + ".tmp", text.left(40))
	_is(reload.call() == 222, "旁边那份写了一半，正式的还在")
	put.call(p, text.left(60))
	_is(reload.call() == 111 and FileAccess.file_exists(p + ".bad"), "正式的坏了没用留底")
	put.call(p, "")
	_is(reload.call() == 111, "正式的是空的没用留底")
	DirAccess.remove_absolute(p)
	put.call(p + ".tmp", text)
	_is(reload.call() == 222, "换名换到一半没接上")
	Profile.save()
	_is(FileAccess.file_exists(p) and reload.call() == 222, "接上以后没写回正式的")
	DirAccess.remove_absolute(p)
	_is(reload.call() not in [111, 222], "玩家自己删了档，不能拿留底变回来")
	for x: String in ["", ".bak", ".bad", ".tmp"]:
		DirAccess.remove_absolute(p + x)
	Profile._d = {}
