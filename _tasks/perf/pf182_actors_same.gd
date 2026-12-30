extends SceneTree
## PF-182：只来新位置时不再从头核对每个人，这条近路要和原来一模一样。
## 同一串随机事件（走动、站住、受伤、死亡、换代、名册、休战隐身、断流、跨缝）跑一遍，逐帧记下位置、朝向、显隐和名牌文字。
## 加 --pf182-baseline 走原来的写法，两次打印的指纹应当相同。
## 跑法：Godot --headless --path . -s res://_tasks/perf/pf182_actors_same.gd [-- --pf182-baseline]

const Actors := preload("res://scripts/net_v2/room_actors.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1822
	var actors := Actors.new()
	actors._crowd_on = false      # 假人只在新写法里有，这里只比完整模型
	actors._aid_far = false
	root.add_child(actors)
	actors.set_process(false)
	var tl := Sync.new()
	tl.round_id = 1
	tl.self_id = 0
	var tags := {}
	var targets := {}
	var names := {}
	var ids: Array = range(1, 9) + range(40, 70) + range(70, 80)      # 最后十个是助战
	for id: int in ids:
		tl._birth[id] = id
		var tag := Label3D.new()
		root.add_child(tag)
		tags[id] = tag
		targets[id] = Vector3(rng.randf_range(-60, 60), 2, rng.randf_range(-60, 60))
		tag.global_position = targets[id]
		if id < 40:
			names[id] = {"id": "p%d" % id, "name": "道友%d" % id}
	var truce := {}
	var veil := {}
	var models := func() -> void:
		var rows := []
		for id: int in ids:
			var row := {"id": id, "incarnation": tl._birth[id], "size": 1.0, "elite": id % 5 == 0, "kind": "aid" if id >= 70 else "city_rune", "name": "帮手%d" % id}
			if id < 40:
				row = {"id": id, "incarnation": tl._birth[id], "kind": "player", "truce": truce.has(id), "veiled": veil.has(id)}
			rows.append(row)
		actors.models({"rows": rows})
	var roster := func() -> void:
		var list := []
		var entities := {}
		for id: int in names:
			list.append(names[id])
			entities[names[id].id] = id
		actors.presence({"list": list, "entities": entities})
	models.call()
	roster.call()
	var origin := Vector3.ZERO
	var sum := HashingContext.new()
	sum.start(HashingContext.HASH_MD5)
	var moves := {}
	var dump: FileAccess = null
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--dump="):
			dump = FileAccess.open(arg.trim_prefix("--dump="), FileAccess.WRITE)      # 指纹不同的时候逐行比
	var texts := 0
	for f in 4000:
		var dt := 0.016 if f % 97 else 0.12
		var k := rng.randi_range(0, 999)
		var id: int = ids[rng.randi_range(0, ids.size() - 1)]
		var tag: Label3D = tags[id]
		# 随机事件：和 main.gd 的写法一致
		if k < 60 and tl._dead[id] == 0:
			tag.set_meta("room_hp", " · %.1f" % rng.randf_range(1, 100))
			tag.text = ("妖兽 %d%s" if id >= 40 else "道友 %d%s") % [id, tag.get_meta("room_hp")]
		elif k < 75:
			tag.hide()
			if tag.has_meta("room_hp"):
				tag.remove_meta("room_hp")
			tl._dead[id] = 1
		elif k < 95:
			tl._dead[id] = 0
		elif k < 105:
			tl._dead[id] = 0
			tl._birth[id] += 1000
			models.call()
		elif k < 115:
			roster.call()
		elif k < 125 and id < 40:
			if truce.has(id):
				truce.erase(id)
			else:
				truce[id] = true
			models.call()
		elif k < 135 and id < 40:
			if veil.has(id):
				veil.erase(id)
			else:
				veil[id] = true
			models.call()
		elif k < 140:
			origin = Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))
		elif k < 145:
			targets[id] = Vector3(rng.randf_range(-900, 900), 2, rng.randf_range(-900, 900))
		if f % 3 == 0:
			for who: int in ids:
				if rng.randf() < 0.02:
					moves[who] = Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6)) if rng.randf() < 0.6 else Vector3.ZERO
				var v: Vector3 = moves.get(who, Vector3.ZERO)
				if v != Vector3.ZERO:
					targets[who] = (targets[who] as Vector3) + v
			if f < 2000 or f > 2150:
				actors.heartbeat()
		actors.advance(dt, tags, targets, tl, origin, 1920.0)
		actors._process(dt)
		var row := PackedStringArray()
		for who: int in ids:
			# 助战原来每帧都从头核对，现在和别人一样等下一个位置包，瞬移时晚一两帧，不进指纹（另见 pf182_aid_far.gd）
			if who >= 70:
				continue
			var t: Label3D = tags[who]
			var n: Variant = actors._nodes.get(who)
			row.append("%d|%s|%s|%s" % [who, t.global_position, t.visible, t.text])
			if is_instance_valid(n):
				row.append("%s|%s|%s|%d" % [n.global_position, n.rotation.y, n.visible, n.get_child_count() if who >= 70 else 0])
			texts += int(t.text.contains("禁止互攻"))
		sum.update("\n".join(row).to_utf8_buffer())
		if dump != null:
			dump.store_line("F%d " % f + ("\nF%d " % f).join(row))
		if f % 1000 == 999:
			print("PF182 同步 第 %d 帧 近路=%d" % [f + 1, actors._plain.size()])
	print("PF182 同步指纹 ", sum.finish().hex_encode(), " 休战字=", texts, " 木偶=", actors._nodes.size())
	quit()
