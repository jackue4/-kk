extends SceneTree
## PF-182：手机档把首领战的助战也算进完整模型名额。核对名额、低模、名牌不丢不重、离场后不留东西。
## 跑法：Godot --headless --path . -s res://_tasks/perf/pf182_aid_far.gd -- --web-tier --low-mem --pf182-lite --quality=low

const Actors := preload("res://scripts/net_v2/room_actors.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")
const CrowdFar := preload("res://scripts/net_v2/crowd_far.gd")

var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_bad += 1
	print("PF182AID %s %s" % ["过" if ok else "不对", what])


func _names(body: Node) -> Array:
	return body.get_children().filter(func(n: Node) -> bool: return n is Label3D).map(func(n: Label3D) -> String: return n.text)


func _run() -> void:
	Vfx.lite = true
	await CrowdFar.warm(root.get_child(0) as Node3D if root.get_child_count() > 0 and root.get_child(0) is Node3D else _stage(), false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var actors := Actors.new()
	root.add_child(actors)
	actors.set_process(false)
	var tl := Sync.new()
	tl.round_id = 1
	tl.self_id = 0
	var tags := {}
	var targets := {}
	var list := []
	var entities := {}
	var rows := []
	var ids: Array = range(1, 7) + range(70, 82) + range(90, 93)
	for id: int in ids:
		tl._birth[id] = id
		tags[id] = Label3D.new()
		root.add_child(tags[id])
		targets[id] = Vector3(rng.randf_range(-40, 40), 2, rng.randf_range(-40, 40))
		if id < 40:
			list.append({"id": "p%d" % id, "name": "道友%d" % id})
			entities["p%d" % id] = id
		rows.append({"id": id, "incarnation": id, "size": 1.0, "elite": false, "name": "帮手%d" % id,
				"kind": "player" if id < 40 else "aid" if id < 90 else "city_rune"})
	actors.models({"rows": rows})
	actors.presence({"list": list, "entities": entities})
	var swaps := 0
	var was := 0
	for f in 1500:
		if f % 3 == 0:
			for id: int in ids:
				targets[id] = Vector3(cos(f * 0.004 + id), 0, sin(f * 0.004 + id * 1.7)) * (12.0 + id % 9 * 4.0) + Vector3.UP * 2.0
			actors.heartbeat()
		actors.advance(0.016, tags, targets, tl, Vector3.ZERO, 1920.0)
		actors._process(0.016)
		await process_frame
		if f > 200 and f % 50 == 0:
			var full := 0
			for id: int in ids:
				if id < 90 and not actors._far.has(id):
					full += 1
				if id >= 70 and id < 90 and _names(actors._nodes[id]) != ["助战 · 帮手%d" % id]:
					_check(false, "第 %d 帧 %d 号的名牌 %s" % [f, id, _names(actors._nodes[id])])
			if full > actors._keep + 1:
				_check(false, "第 %d 帧完整模型 %d 个，名额 %d" % [f, full, actors._keep])
			swaps += absi(actors._far.hash() - was) % 2
			was = actors._far.hash()
	var near := ids.filter(func(id: int) -> bool: return id < 90 and not actors._far.has(id))
	_check(near.size() <= actors._keep + 1 and near.size() >= actors._keep, "完整模型 %s，名额 %d，低模 %d" % [near, actors._keep, actors._far.size()])
	_check(range(90, 93).all(func(id: int) -> bool: return not actors._far.has(id)), "怪物不占名额也不换低模")
	for id: int in ids:
		if id >= 70:
			_check(is_instance_valid(actors._nodes[id]) and actors._nodes[id].visible, "%d 号在场" % id) if not actors._nodes[id].visible else null
	# 离场：低模不能混进怪物外壳的回收池，名牌跟着没
	for id: int in range(70, 82):
		tl._birth[id] = 0
		actors.retire(id, tags[id])
		tags.erase(id)
		targets.erase(id)
	for i in 5:
		actors.advance(0.016, tags, targets, tl, Vector3.ZERO, 1920.0)
		await process_frame
	_check(actors._idle_mobs.is_empty() and actors._aid_on.is_empty() and actors._far.keys().all(func(id: int) -> bool: return id < 40), "离场后不留助战，也没进怪物回收池")
	_check(actors._idle_peers.all(func(p: Node) -> bool: return _names(p).is_empty()), "回收的木偶身上没有旧名牌")
	print("PF182AID 完成 errors=%d" % _bad)
	quit(1 if _bad else 0)


func _stage() -> Node3D:
	var n := Node3D.new()
	root.add_child(n)
	return n
