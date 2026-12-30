extends RefCounted
## 联机买车自检 / 截图共用的假账号：只在内存里收发，走真实的账号门面（net_v2/account_actions.gd），不连服、不碰存档。

const Profile := preload("res://scripts/raid_profile.gd")


class Transport:
	extends RefCounted
	signal received(kind: String, header: Dictionary, positions: PackedFloat32Array)
	var ready := true
	var sent: Array[Dictionary] = []

	func account_action(intent: Dictionary) -> bool:
		sent.append(intent.duplicate(true))
		return true

	func deliver(kind: String, payload: Dictionary) -> void:
		received.emit(kind, payload, PackedFloat32Array())


var t := Transport.new()
var revision := 1
var view := {"format": 2, "lv": 17, "realm": 1, "xp": 0.5, "weapon": "fist", "lingshi": 0, "diamonds": 0,
		"wxp": {"fist": [5, 0], "sword": [1, 0], "fajue": [1, 0]},
		"stats": {"raids": 2, "out": 0, "dead": 0, "best": 0, "kills": 0, "pk_kills": 0, "arena_wins": 0},
		"stash": [], "stash_cap": 60, "garage": [], "weekly": [0, 0, 0, 0], "gear": [], "ring_cap": 1, "ring": [], "carry": []}


## 绑定假传输；ready = false 时账号还没下发
func bind(credits: int, own: Array = [], loaded := true) -> void:
	view.lingshi = credits
	view.garage = own.duplicate()
	Profile.bind_remote(t)
	t.deliver("baseline", {"recoveryId": 1, "scene": {"mapId": "lobby"}})
	if loaded:
		_push("")


func _push(request: String) -> void:
	t.deliver("game:account", {"recoveryId": 1, "baseRevision": 0, "revision": revision, "requestId": request,
			"body": JSON.stringify(view), "index": 0, "count": 1})


func _result(request: String, code: String) -> void:
	t.deliver("game:account-result", {"version": 1, "requestId": request, "code": code, "recoveryId": 1, "revision": revision})


## 按服务端的做法扣钱、记车，再回执
func confirm_buy(price: int) -> void:
	var req: Dictionary = t.sent.back()
	view.lingshi = int(view.lingshi) - price
	(view.garage as Array).append(str(req.action.id))
	revision += 1
	_push(req.requestId)
	_result(req.requestId, "OK")


func reject(code: String) -> void:
	_result(str((t.sent.back() as Dictionary).requestId), code)


## 对账：原样再发一份当前账号
func refresh_done() -> void:
	var req: Dictionary = t.sent.back()
	_push(req.requestId)
	_result(req.requestId, "OK")
