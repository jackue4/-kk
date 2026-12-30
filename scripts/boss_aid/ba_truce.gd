extends RefCounted
## Boss 战里玩家之间不许互相打（BA-01，2026-12-15）。负责人：「处于 boss 战时，玩家之间不允许发生 pvp，boss 战结束后，等待 10 秒后才允许 pvp」。
## · 我在 Boss 战里（ba_aid 每帧报 hold(key)），或者离开 / 打完不到 HOLD 秒 → active()；
## · 别人是不是这样由他自己广播（"ba_tr" 小消息，变了就发、平时两秒报一次），记在 _peers；
## · blocks(对方 id) = 两个人里有一个在休战 → 打不着：net.gd 的发送 / 接收两头都问它，remote_player 靠它退出索敌分组（招不会被人挡走、锁不到人）。
## 时间按真实时间走（慢动作不拉长）。故意不写 class_name。

## 野外图（RoomMode.on，NET-01）首领在本机打：照单机计时和自报，再和服务端下发的取长的那个。
## 旧的服务端模拟里休战由服务端按真实参战状态裁定：这边不计时、不自报、不信别的客户端报来的，
## 只记 net_v2/raid_view.gd 从本人状态里读到的剩余秒数。对方是否休战见 net_v2/room_actors.gd 的 truced()。

const Profile := preload("res://scripts/raid_profile.gd")
const RoomMode := preload("res://scripts/net_v2/room_mode.gd")

const HOLD := 10.0

static var _until := {}        # 战斗 key → 到什么时候（毫秒）；还在打的每帧往后推
static var _live := {}         # 正在打的 key → 上次报到的毫秒
static var _peers := {}        # peer id → 到什么时候（毫秒）
static var stat := {"out": 0, "in": 0}      # 自检：拦下了几次


static var _room := 0         # 房间服：我休战到什么时候（毫秒），只由服务端状态写


## 服务端下发的本人剩余秒数（没有休战时是 0）。断流时自己数完，不会一直挂着
static func room_set(sec: float) -> void:
	_room = _ms() + int(clampf(sec, 0.0, HOLD) * 1000.0) if sec > 0.0 and is_finite(sec) else 0


## 休战只听服务端的
static func _ruled() -> bool:
	return Profile.is_remote() and not RoomMode.on


static func _ms() -> int:
	return Time.get_ticks_msec()


## 还在打：每帧调
static func hold(key: String) -> void:
	if _ruled():
		return
	_live[key] = _ms()
	_until[key] = _ms() + int(HOLD * 1000.0)


## 打完 / 脱战：从现在起数 HOLD 秒（没打过的 key 不理）
static func release(key: String) -> void:
	if not _ruled() and _live.has(key):
		_live.erase(key)
		_until[key] = _ms() + int(HOLD * 1000.0)


static func fighting() -> bool:
	var n := _ms()
	for k: String in _live.keys():
		if n - int(_live[k]) < 600:
			return true
		_live.erase(k)
	return false


## 还要多少秒才能打人（正在打 Boss 时恒为 HOLD）
static func left() -> float:
	var n := _ms()
	var best := maxi(_room - n, 0)
	if _ruled():
		return float(best) * 0.001
	for k: String in _until.keys():
		var d := int(_until[k]) - n
		if d <= 0:
			_until.erase(k)
		best = maxi(best, d)
	return float(best) * 0.001


static func active() -> bool:
	return left() > 0.0


## 别人报来的：他还要休战多少秒（0 = 没有）
static func peer_set(id: int, sec: float) -> void:
	if _ruled():
		return
	_peers[id] = _ms() + int(clampf(sec, 0.0, HOLD) * 1000.0)


static func peer_active(id: int) -> bool:
	return int(_peers.get(id, 0)) > _ms()


static func blocks(id: int) -> bool:
	return active() or peer_active(id)


static func reset() -> void:
	_room = 0
	_until.clear()
	_live.clear()
	_peers.clear()
