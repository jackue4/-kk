extends "res://scripts/raid_camps.gd"
## NET-01：联机时刷怪点各人自己建、自己打，旁边有没有别的玩家都不让。其余和单机一样。


func _lower_peer_near(_cp: Vector2, _r: float) -> bool:
	return false


func _remote_near(_cp: Vector2, _r: float) -> bool:
	return false


## 房间说这只还没到重生时间（重连或换人接着玩）。正打着的不收，免得当面消失
func room_dead(id: int, slot: int, left: float) -> void:
	if left <= 0.0 or not _cache.has(id):
		return
	var c: Dictionary = _cache[id]
	var el: Array = c["elite"]
	if slot < 0 or slot >= el.size():
		return
	for it: Dictionary in _live.get(id, []):
		var m: Variant = it["node"]
		if int(it["slot"]) == slot and is_instance_valid(m) and (int(m.state) != 0 or m.hp < m.hp_max - 0.01):
			return
	var back := float(RESPAWN[int(c["ri"])]) * (2.0 if bool(el[slot]) else 1.0)
	on_dead(id, slot, _now() + minf(left, back) - back, false, true)
