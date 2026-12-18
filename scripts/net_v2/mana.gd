extends Node
## 把涩谷房间下发的权威蓝量对齐到 player.mp（PF-59b1）。两端各自预测扣蓝和回蓝，这里只修正长期累积的差。
## 挂在当前涩谷视图下面，离图随视图一起释放，换房后不会拿上一房的步号挡住新消息。
## game:raid-state 每 4 步（0.2 秒）发一次，单位和 player.mp 相同，都是 combat_stats.gd 的 MP_UNITS。

const NODE := "RoomMana"
# 下行到达时已经过期。只要权威值落在本机最近这段时间出现过的范围里，就当作在途延迟，不动蓝条。
# 刚起飞、刚出招时旧消息的蓝更高，也靠它避免先加回去再扣掉。
const WINDOW_MS := 800
# 超出范围不到上限的百分之一也不修，免得蓝条来回跳。权威值到零时例外，必须马上脱力。
const DEADBAND := 0.01

var player: Player
var _round := 0
var _tick := -1
var _times := PackedInt64Array()
var _values := PackedFloat64Array()


static func receive(view: Node, who: Player, msg: Dictionary) -> void:
	var node := view.get_node_or_null(NODE)
	if node == null:
		node = new()
		node.name = NODE
		node.player = who
		view.add_child(node)
	node.align(msg, Time.get_ticks_msec())


func _process(_dt: float) -> void:
	if is_instance_valid(player):
		_sample(Time.get_ticks_msec())


func _sample(now: int) -> void:
	_times.append(now)
	_values.append(player.mp)
	var old := 0
	while now - _times[old] > WINDOW_MS:
		old += 1
	if old > 0:
		_times = _times.slice(old)
		_values = _values.slice(old)


func _clear() -> void:
	_times.clear()
	_values.clear()


func align(msg: Dictionary, now: int) -> void:
	var round_id := int(msg.get("recoveryId", 0))
	var tick := int(msg.get("tick", -1))
	if not is_instance_valid(player) or round_id <= 0 or (round_id == _round and tick <= _tick):
		return
	if round_id != _round:
		_clear()
	_round = round_id
	_tick = tick
	var mp: Variant = msg.get("mp")
	# 陨落、撤离和再起之间，两端的蓝各自重置。等双方都活着再从头比，不能把上条命的蓝写进新局。
	if float(msg.get("hp", 0.0)) <= 0.0 or msg.get("result") != null or player.dead:
		_clear()
		return
	if not (mp is float or mp is int) or not is_finite(mp) or mp < 0:
		return
	_sample(now)
	var top := player.mp_max()
	var authority := minf(float(mp), top)
	var low := player.mp
	var high := player.mp
	for value in _values:
		low = minf(low, value)
		high = maxf(high, value)
	var change := 0.0
	if authority < low:
		change = authority - low
	elif authority > high:
		change = authority - high
	if change == 0.0 or (absf(change) < top * DEADBAND and authority > 0.0):
		return
	player.mp = clampf(player.mp + change, 0.0, top)
	# 在途的下一条消息还没看到这次修正，历史一起平移，避免同一差额修两遍。
	for i in _values.size():
		_values[i] = clampf(_values[i] + change, 0.0, top)
