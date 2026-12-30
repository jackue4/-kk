extends SceneTree

const Actors := preload("res://scripts/net_v2/room_actors.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var actors := Actors.new()
	root.add_child(actors)
	var timeline := Sync.new()
	timeline.round_id = 3
	# 死亡、跨轮晚包和同轮再起必须按真实顺序改变输入资格。
	timeline.self_id = 0
	timeline._birth[0] = 101
	timeline.life_state({"recoveryId": 3, "tick": 5, "hp": 0})
	assert(not timeline.known(0))
	timeline.life_state({"recoveryId": 2, "tick": 9, "hp": 100})
	timeline.life_state({"recoveryId": 3, "tick": 4, "hp": 100})
	assert(not timeline.known(0))
	timeline.life_state({"recoveryId": 3, "tick": 65, "hp": 100})
	assert(timeline.known(0))
	# 同席复活没有新出生号。过期、串号和伪造本人行都不能提前恢复显示。
	timeline._birth[1] = 102
	var peer_life := {"id": 1, "incarnation": 102, "alive": false, "kind": "player"}
	timeline.peer_lives({"recoveryId": 3, "tick": 70, "rows": [peer_life, {"id": 0, "incarnation": 101, "alive": false, "kind": "player"}]})
	assert(not timeline.known(1) and timeline.known(0))
	peer_life.alive = true
	timeline.peer_lives({"recoveryId": 3, "tick": 69, "rows": [peer_life]})
	timeline.peer_lives({"recoveryId": 2, "tick": 131, "rows": [peer_life]})
	peer_life.incarnation = 101
	timeline.peer_lives({"recoveryId": 3, "tick": 72, "rows": [peer_life]})
	assert(not timeline.known(1))
	peer_life.incarnation = 102
	timeline.peer_lives({"recoveryId": 3, "tick": 130, "rows": [peer_life]})
	assert(timeline.known(1))
	var tags := {}
	var targets := {}
	var rows := []
	# 首包集中进入时要限制建模量，随后插值、断流与移除不得把旧代木偶带回来。
	const MOB := Sync.PLAYERS
	for id in range(MOB, MOB + 70):
		timeline._birth[id] = id
		var label := Label3D.new()
		root.add_child(label)
		tags[id] = label
		targets[id] = Vector3(1, 2, 0)
		rows.append({"id": id, "incarnation": id, "size": 1.0, "elite": false, "kind": "city_rune"})
	actors.models({"rows": rows})
	actors.advance(0.016, tags, targets, timeline, Vector3.ZERO, 2000)
	assert(actors._pending.size() == Actors.MAX_PUPPETS)
	actors._process(0.016)
	assert(actors._nodes.size() == 1)
	var peer: Node3D = actors._nodes[MOB]
	# 模拟收到新的位置帧，未收包时按缓存目标平滑。
	actors.heartbeat()
	targets[MOB] = Vector3(1999, 2, 0)
	actors.advance(0.016, tags, targets, timeline, Vector3.ZERO, 2000)
	assert(peer.global_position.x < 1 and peer.global_position.x > -1)
	# 模拟收到新的位置帧，未收包时按缓存目标平滑。
	actors.heartbeat()
	targets[MOB] = Vector3(80, 2, 0)
	actors.advance(0.016, tags, targets, timeline, Vector3.ZERO, 2000)
	assert(peer.global_position.x == 80)
	actors.advance(2.0, tags, targets, timeline, Vector3.ZERO, 2000)
	assert(not peer.is_visible_in_tree() and not tags[MOB].visible)
	actors.heartbeat()
	# 断流后回到近处也应直接定位，不能拖着上一帧的残影移动。
	targets[MOB] = Vector3(85, 2, 0)
	actors.advance(0.016, tags, targets, timeline, Vector3.ZERO, 2000)
	assert(peer.global_position.x == 85)
	timeline._dead[MOB] = 1
	actors.advance(0.016, tags, targets, timeline, Vector3.ZERO, 2000)
	assert(not tags[MOB].visible)
	timeline._birth[MOB] += 1
	actors.advance(0.016, tags, targets, timeline, Vector3.ZERO, 2000)
	assert(not actors._nodes.has(MOB) and peer.is_queued_for_deletion())
	actors.forget(MOB + 1)
	assert(not actors._pending.has(MOB + 1))
	print("PF42C2 ACTORS PASS")
	quit()
