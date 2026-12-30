extends SceneTree
## 同帧移除、下一轮同号不同生命。旧路径只在探针保留，正式房间永远走同一个移除入口。
const Actors := preload("res://scripts/net_v2/room_actors.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")
const Data := preload("res://scripts/raid_data.gd")
const Mob := preload("res://scripts/raid_mob.gd")
var old := OS.get_cmdline_user_args().has("--sv23-old")
var errors := []
var labels := {}
var mirrors := {}
var shells := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, key: String) -> void:
	if not ok and not errors.has(key):
		errors.append(key)


func _remove(a: Actors, id: int, tag: Label3D) -> void:
	if old:
		tag.queue_free()
		a.forget(id)
	else:
		a.call("retire", id, tag)


func _run() -> void:
	var a := Actors.new()
	# 这里逐个核对完整木偶和节点数，远处假人另有自检
	a.set("_crowd_on", false)
	var s := Sync.new()
	var stage := Node3D.new()
	root.add_child(stage)
	stage.add_child(a)
	a.set_process(false)
	s.round_id = 1
	s.self_id = 0
	s._birth[0] = 1
	var peak := 0
	var parked := []
	var build_us := []
	var remove_us := []
	var start_nodes := get_node_count()
	# 四十席含自己，另放两只怪。总数始终低于正式木偶上限。
	for gen in 4:
		var tags := {}
		var dest := {}
		var rows := []
		var roster := []
		var slots := {}
		for id: int in range(1, 40) + [Sync.PLAYERS, Sync.PLAYERS + 1]:
			var tag := a.take_badge()
			if not tag.is_inside_tree():
				stage.add_child(tag)
			labels[tag.get_instance_id()] = true
			_check(tag.text == "" and not tag.has_meta(&"room_hp") and tag.modulate == Color.WHITE, "badge")
			s._birth[id] = 4294967300 + gen * 100 + id
			tags[id] = tag
			dest[id] = Vector3(id * 2, 2, gen * 12)
			if id < Sync.PLAYERS:
				roster.append({"id": id, "name": "道友%d号%d" % [gen, id]})
				slots[id] = id
				rows.append({"kind": "player", "id": id, "incarnation": s._birth[id]})
			else:
				rows.append({"kind": "city_rune" if gen % 2 == 0 else "city_bat",
						"id": id, "incarnation": s._birth[id], "size": 1.0 + gen * 0.2, "elite": gen % 2 == 0})
		a.presence({"list": roster, "entities": slots})
		a.models({"rows": rows})
		a.heartbeat()
		a.advance(0.016, tags, dest, s, Vector3.ZERO, 0.0)
		var t := Time.get_ticks_usec()
		for j in 41:
			a._process(0.016)
			_check(a._nodes.size() == j + 1, "quota")
		build_us.append(Time.get_ticks_usec() - t)
		await _write(a, tags, dest, s, 0.0)
		peak = maxi(peak, get_node_count() - start_nodes)
		for id in tags:
			var node: Node3D = a._nodes[id]
			var tag: Label3D = tags[id]
			_check(node.visible and node.rotation.is_zero_approx() and node.global_position == dest[id] - Vector3.UP * 2, "pose")
			if id < Sync.PLAYERS:
				var peer := node as Actors.Remote
				mirrors[peer.get_instance_id()] = true
				_check(tag.text == roster[id - 1].name and peer.visual.visible and not peer.stealthed(), "identity")
				_check(peer._stride_time == 0.0 and peer.rig.play_n == 0 and peer.rig.w_up_target == 0, "motion")
				a.face(id, 1.2, "f_point")
				peer.room_stride(0.2, 8.0)
				peer.room_veil(true, 12.0, 0.5)
			else:
				shells[node.get_instance_id()] = true
				var row: Dictionary = rows[id - 1 if id < Sync.PLAYERS else id - Sync.PLAYERS + 39]
				var expected := Mob._meshes(Data.mob_def(Data.ex_def(row.kind)))
				_check(node.scale.is_equal_approx(Vector3.ONE * row.size), "scale")
				# PF-182：三块网格按关节偏移合成一块。旧脚本对照仍是三块。
				if node.get_child_count() == 1:
					_check(expected.size() == 6 and node.get_child(0).mesh == expected[5], "mesh")
				else:
					for k in 3:
						_check(node.get_child(k).mesh == expected[k], "mesh")
						if k > 0:
							_check(node.get_child(k).position == expected[k + 2], "joint")
				node.rotation.y = 2.0
			tag.set_meta(&"room_hp", " · 1")
			tag.modulate = Color.RED
		t = Time.get_ticks_usec()
		for id in tags:
			s._birth[id] = 0
			_remove(a, id, tags[id])
		remove_us.append(Time.get_ticks_usec() - t)
		_check(a._pending.is_empty() and a._nodes.is_empty() and a._tracks.is_empty(), "removed")
		await process_frame
		parked.append(get_node_count() - start_nodes)
	# 静置时应分帧清空，不能在同一帧大量析构；换图后连仍在空闲池里的对象也要清掉。
	for i in 160:
		a._process(0.05)
	await process_frame
	var idle := get_node_count() - start_nodes
	_check(idle == 0, "idle")
	if not old:
		_check(labels.size() < 164 and mirrors.size() < 156 and shells.size() < 8, "reuse")
		await _isolation()
	stage.queue_free()
	await process_frame
	_check(get_node_count() <= start_nodes - 2, "exit")
	print("SV23 ", JSON.stringify({"old": old, "errors": errors, "peak_nodes": peak, "idle": idle,
			"created": [labels.size(), mirrors.size(), shells.size()], "parked": parked,
			"build_us": build_us, "remove_us": remove_us}))
	quit(0 if errors.is_empty() else 1)


# 昵称要排队备字（桌面档在后台线程里做），备齐才写上名牌。走真实帧等它写完，等不到由外面的断言报错
func _write(a: Actors, tags: Dictionary, dest: Dictionary, s: Sync, step: float) -> void:
	for i in 600:
		a.advance(step, tags, dest, s, Vector3.ZERO, 0.0)
		a._process(step)
		if i > 0 and a._spell.is_empty():
			return
		await process_frame


# 测量窗口外再做拒收与抢先重连。预热木偶和名牌挂在地图上，仅释放视图时也必须清掉借用物。
func _isolation() -> void:
	var view := Actors.new()
	var warm := Node3D.new()
	root.add_child(warm)
	root.add_child(view)
	view.set_process(false)
	for cause in ["fx", "gear", "signal", "aid", "ride", "actor"]:
		var peer := Actors.Remote.new()
		peer.room_mirror = true
		view.add_child(peer)
		view._nodes[1] = peer
		match cause:
			"fx":
				peer.set("room_fx_borrowed", true)
			"gear":
				peer.rig.weapon.add_child(Node3D.new())
			"signal":
				peer.tree_exiting.connect(func(): pass)
			"aid":
				view._name_aid(peer, "助战 · 旧名")
			"ride":
				peer.hero.hide()
			"actor":
				peer.peer_id = 99
		_remove(view, 1, null)
		_check(peer.is_queued_for_deletion(), cause)
	var p := Actors.Remote.new()
	p.room_mirror = true
	p.hide()
	warm.add_child(p)
	var label := Label3D.new()
	label.hide()
	warm.add_child(label)
	view.use_pool(warm)
	var s := Sync.new()
	s.round_id = 3
	s._birth[1] = 8
	view.presence({"list": [{"id": "a", "name": "旧名"}], "entities": {"a": 1}})
	await _write(view, {1: view.take_badge()}, {}, s, 0.016)
	_check(view._nodes.get(1) == p and label.text == "旧名", "warm")
	_remove(view, 1, label)
	_check(not p.visible and not p.can_process(), "park")
	s._birth[1] = 9
	var tag := view.take_badge()
	view.heartbeat()
	view.advance(0.016, {1: tag}, {}, s, Vector3.ZERO, 0.0)
	_check(tag == label and tag.text != "旧名" and view._pending.is_empty(), "stale")
	view.presence({"list": [{"id": "b", "name": "新名"}], "entities": {"b": 1}})
	await _write(view, {1: tag}, {}, s, 0.016)
	_check(view._nodes.get(1) == p and tag.text == "新名" and p.can_process(), "new")
	_remove(view, 1, tag)
	root.remove_child(view)
	view.queue_free()
	var reconnect := Actors.new()
	root.add_child(reconnect)
	reconnect.use_pool(warm)
	_check(reconnect._tags.is_empty() and reconnect._spares.is_empty(), "reconnect")
	await process_frame
	_check(warm.get_child_count() == 0, "warm_exit")
	reconnect.queue_free()
	warm.queue_free()
	await process_frame
