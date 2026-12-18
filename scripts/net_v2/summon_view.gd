extends RefCounted
## 房间里召出的飞龙。木偶沿用单机联机那一份（dragon_summon.gd 的 puppet 分支），这里只把服务端的行换成它认的状态包。
## 只画不判：不进可攻击名单，血量、伤害和目标都在服务端。

const Summon := preload("res://scripts/heroes/dragon_summon.gd")
const Loop := preload("res://scripts/raid_data.gd")
const COLUMNS := 10      # 主人席位、出生号、龙头三轴、速度三轴、阶段、动作（加 16 是觉醒配色）
const STEP := 0.05


# dragon_summon 用它找挂载点和队伍。队伍与本机相同，木偶就不会被本机准星锁定。
class Host extends Node:
	var raid: Node3D
	var players := {}

	func my_team() -> int:
		return 1


var _host: Host
var _rows := {}      # [主人, 出生号] → 最近一行，收尾时要用


func clear() -> void:
	if is_instance_valid(_host):
		var tree := _host.get_tree()
		if tree != null:
			for key: Array in _rows:
				var pet := Summon.puppet_of(tree, key[0], key[1])
				if pet != null:
					pet.queue_free()
		_host.queue_free()
	_host = null
	_rows.clear()


func receive(rows: Variant, tick: int, level: Node3D, near: Vector3) -> void:
	if not rows is Array or rows.size() % COLUMNS != 0:
		return
	if not is_instance_valid(_host) or _host.raid != level:
		clear()
		_host = Host.new()
		_host.raid = level
		level.add_child(_host)
	var live := {}
	for i in range(0, rows.size(), COLUMNS):
		var r: Array = rows.slice(i, i + COLUMNS)
		if not r.all(func(v: Variant) -> bool: return (v is int or v is float) and is_finite(v)):
			return
		var key := [int(r[0]), int(r[1])]
		live[key] = r
		_push(key, r, tick, near, int(r[8]))
	for key: Array in _rows:
		if not live.has(key):
			# 名单里没了就是归巢或被打散，按收尾阶段走一遍淡出。
			_push(key, _rows[key], tick, near, Summon.Ph.GONE)
	_rows = live


func _push(key: Array, r: Array, tick: int, near: Vector3, phase: int) -> void:
	var head := Vector3(r[2], r[3], r[4]) / 32.0
	var act := int(r[9])
	_host.players[key[0]] = {"team": 1}
	# 编号、龙头、速度、阶段配色动作、血量比例、事件、熟练、境界、血量上限、时刻。没有血量下行，恒填满，血条不出现。
	var state := [key[1], head, Vector3(r[5], r[6], r[7]) / 32.0, phase + (8 if act >= 16 else 0) + ((act % 16) << 5), 1.0, [], 1, 0, 1.0, tick * STEP]
	Summon.net_state(_host, key[0], state, Loop.near(head, near) - head)
