extends SceneTree
## 名单和形象「按人核对」与「整份重来」（--bs-room-old）必须摆出同一个场面。
## 两套 RoomActors 吃同一串随机包：进出、换名、换命、陨落再起、休战、隐身、骑龙、断流、换近像，每一步逐人比对。
##   godot --headless --path . -s res://_tasks/sim_test/bs4s_room100_diff.gd

const Actors := preload("res://scripts/net_v2/room_actors.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")
const N := Sync.PLAYERS - 1
const MOBS := 30


class Seat extends RefCounted:
	var by_row := false
	var actors := Actors.new()
	var tags := {}
	var roster := {}
	var full := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Vfx.lite = true
	# 先烘好骨骼表，近处名额满了的才会用上低模假人
	var host := Node3D.new()
	root.add_child(host)
	await Actors.CrowdFar.warm(host, false)
	var bad := 0
	var checked := 0
	for seed_no: int in [11, 27, 93, 140, 512]:
		var d: Array = await _one(seed_no)
		bad += int(d[0])
		checked += int(d[1])
	print("ROOM100 DIFF ", "PASS" if bad == 0 else "FAIL", " 比对=", checked, " 不一致=", bad)
	quit(0 if bad == 0 else 1)


func _one(seed_no: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_no
	var sync := Sync.new()
	sync.round_id = 1
	sync.self_id = 0
	sync._birth[0] = 7
	var sides: Array[Seat] = [Seat.new(), Seat.new()]
	sides[0].by_row = true
	for s in sides:
		root.add_child(s.actors)
		s.actors.set_process(false)
	var targets := {}
	var font: Font = Actors.VK.body()
	var people := {}       # 槽 → {id, name, lv}
	var looks := {}        # 槽 → 形象行
	var birth := 100
	var revision := 1
	var sent := {}         # 名单上次发出时的样子
	var bad := 0
	var checked := 0
	var ghosts := 0
	var walked := 0
	var twins := {}
	var waited := 0
	# 最后几十步不再有变动，排队的必须全部写完
	for step in 960:
		var changed := {}
		var gone: Array = []
		var near := {}
		var far: Array = []
		var dirty_looks := step == 0
		# 房间里的变动
		for k in (rng.randi_range(0, 3) if step < 900 else 0):
			var slot := rng.randi_range(1, N)
			match rng.randi_range(0, 6):
				0, 1:
					if not people.has(slot):
						birth += 1
						people[slot] = {"id": "m%d" % birth, "name": "人%d" % rng.randi_range(0, 9), "lv": 1}
						sync._birth[slot] = birth
						sync._dead[slot] = 0
						looks[slot] = {"id": slot, "incarnation": birth, "kind": "player", "alive": true}
						targets[slot] = Vector3(rng.randf_range(-60, 60), 2, rng.randf_range(-60, 60))
						dirty_looks = true
				2:
					if people.has(slot):
						# 有时位置先走、名单后到，有时名单先到
						people.erase(slot)
						looks.erase(slot)
						sync._birth[slot] = 0
						targets.erase(slot)
						for s in sides:
							Actors._by_row = s.by_row
							var tag: Label3D = s.tags.get(slot)
							s.tags.erase(slot)
							s.actors.retire(slot, tag)
						dirty_looks = true
				3:
					if people.has(slot):
						people[slot] = people[slot].duplicate()
						people[slot].name = "改%d" % rng.randi_range(0, 9)
				4:
					if people.has(slot):
						# 同一个人原槽换了命，名单不一定动
						birth += 1
						sync._birth[slot] = birth
						sync._dead[slot] = 0
						looks[slot] = looks[slot].duplicate()
						looks[slot].incarnation = birth
						looks[slot].alive = true
						for s in sides:
							Actors._by_row = s.by_row
							var tag: Label3D = s.tags.get(slot)
							s.tags.erase(slot)
							s.actors.retire(slot, tag)
						dirty_looks = true
						ghosts += 1
				5:
					if people.has(slot):
						sync._dead[slot] = 1 - sync._dead[slot]
						looks[slot] = looks[slot].duplicate()
						looks[slot].alive = sync._dead[slot] == 0
						dirty_looks = true
				6:
					if people.has(slot):
						looks[slot] = looks[slot].duplicate()
						for flag: String in ["truce", "veiled", "riding", "awake"]:
							if rng.randf() < 0.3:
								looks[slot][flag] = true
							else:
								looks[slot].erase(flag)
						dirty_looks = true
		if step % 40 == 0:
			for i in MOBS:
				var id: int = Sync.PLAYERS + i
				if rng.randf() < 0.3 and sync._birth[id] > 0:
					sync._birth[id] = 0
					looks.erase(id)
					targets.erase(id)
					for s in sides:
						Actors._by_row = s.by_row
						var tag: Label3D = s.tags.get(id)
						s.tags.erase(id)
						s.actors.retire(id, tag)
				elif sync._birth[id] == 0:
					birth += 1
					sync._birth[id] = birth
					sync._dead[id] = 0
					looks[id] = {"id": id, "incarnation": birth, "kind": "city_rune" if i % 7 else "rival", "size": 1.0, "elite": i % 5 == 0}
					targets[id] = Vector3(rng.randf_range(-60, 60), 2, rng.randf_range(-60, 60))
			dirty_looks = true
		# 坐标：一部分人动
		var packet := step % 3 != 1 and step % 300 < 280
		if packet:
			for id: int in targets:
				if rng.randf() < 0.4:
					targets[id] += Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1))
		# 名单补丁。换了命的不进补丁，等下一份对时
		var want_roster := step == 0 or step % 7 == 0
		var msg := {"tick": step, "worldMs": step * 50}
		if want_roster:
			var now := {}
			for slot: int in people:
				now[people[slot].id] = [slot, people[slot]]
			if step == 0:
				msg.list = []
				msg.entities = {}
				for id: String in now:
					msg.list.append(now[id][1])
					msg.entities[id] = now[id][0]
			else:
				for id: String in now:
					if not sent.has(id):
						near[id] = now[id][0]
					if not sent.has(id) or not is_same(sent[id][1], now[id][1]):
						changed[id] = now[id][1]
				for id: String in sent:
					if not now.has(id):
						gone.append(id)
						far.append(id)
				if not near.is_empty() or not far.is_empty():
					msg.near = near
					msg.far = far
				if not changed.is_empty() or not gone.is_empty():
					revision += 1
					msg.revision = revision
					msg.rows = changed.values()
					msg.gone = gone
			sent = now
		var origin := Vector3(0.0 if step % 200 < 100 else 990.0, 0, 0)
		for s in sides:
			Actors._by_row = s.by_row
			for id: int in targets:
				if not s.tags.has(id):
					var tag := s.actors.take_badge()
					tag.layers = 1
					tag.text = "道友 %d" % id
					if not tag.is_inside_tree():
						tag.font = font
						root.add_child(tag)
					tag.global_position = targets[id]
					s.tags[id] = tag
			if dirty_looks:
				s.actors.models({"rows": looks.values().map(func(r: Dictionary) -> Dictionary: return r.duplicate())})
			if want_roster:
				s.roster = Actors.merge_roster(s.roster, msg)
				if s.actors.wants(msg):
					s.actors.presence(s.roster, msg)
			if packet:
				s.actors.heartbeat()
			s.actors.advance(0.016 if step % 300 < 280 else 0.2, s.tags, targets, sync, origin, 2000.0)
			for k in 3:
				s.actors._process(0.016)
		# 名单补丁并出来的内容必须等于整份
		if want_roster:
			var got := {}
			for row: Dictionary in sides[0].roster.list:
				got[row.id] = row
			if got.size() != people.size() or sides[0].roster.entities.size() != people.size() or sides[0].roster.list != sides[1].roster.list:
				bad += 1
			for slot: int in people:
				if got.get(people[slot].id) != people[slot] or sides[0].roster.entities.get(people[slot].id) != slot:
					bad += 1
		# 换过命的要等下一份对时才重新绑名，旧做法也是，所以只在同一时刻比
		for id: int in targets:
			var a: Label3D = sides[0].tags[id]
			var b: Label3D = sides[1].tags[id]
			var na: Variant = sides[0].actors._nodes.get(id)
			var nb: Variant = sides[1].actors._nodes.get(id)
			checked += 1
			var same := a.visible == b.visible and a.global_position == b.global_position
			# 新名字要排队备字，备好以前收着不画。写上了就必须和旧做法一字不差
			if sides[0].actors._spell.has(id):
				waited += 1
				same = same and a.layers == 0
			else:
				same = same and a.text == b.text
			# 木偶分帧建，两边先后可能差几帧，有没有名额要一致
			same = same and (is_instance_valid(na) or sides[0].actors._pending.has(id)) == (is_instance_valid(nb) or sides[1].actors._pending.has(id))
			if is_instance_valid(na) and is_instance_valid(nb):
				same = same and na.visible == nb.visible
				# 都是完整模型的，走到的地方也要一样。假人按墙钟走，刚换回来的先让它跟到位再比
				var pair: Array = [na, nb]
				if na is Actors.Remote and nb is Actors.Remote and na.visible:
					if twins.get(id, [null, null, 0]).slice(0, 2) != pair:
						twins[id] = pair + [step]
					elif step - int(twins[id][2]) > 30:
						walked += 1
						same = same and na.global_position.distance_to(nb.global_position) < 0.05
				else:
					twins.erase(id)
			for table: String in ["_names", "_truces", "_veils", "_riders", "_awake", "_labels", "_births", "_bodies"]:
				same = same and (sides[0].actors.get(table) as Dictionary).get(id) == (sides[1].actors.get(table) as Dictionary).get(id)
			same = same and sides[0].actors.fajue_looks.get(id) == sides[1].actors.fajue_looks.get(id)
			# 收绘制层的只能是没名字的真人
			same = same and (a.layers != 0 or sides[0].actors._spell.has(id) or id < Sync.PLAYERS and not sides[0].actors._names.has(id) or not sync.known(id))
			if not same:
				bad += 1
				if bad < 6:
					print("步 ", step, " 槽 ", id, " 新 ", [a.visible, a.text, na, sides[0].actors._names.get(id), a.layers, is_instance_valid(na) and na.visible, sync._dead[id]], " 旧 ", [b.visible, b.text, nb, sides[1].actors._names.get(id), is_instance_valid(nb) and nb.visible])
		# 备字按真实帧排队（还可能在后台线程里），收尾这段每步走一帧，才和游戏里一样
		if step % 50 == 0 or step >= 900:
			await process_frame
	# 倒下和隐身的名牌收着，不急着写
	var left := 0
	for id: int in sides[0].actors._spell:
		if sides[0].tags[id].visible:
			left += 1
	if left > 0:
		bad += 1
		print("还有没写完的名字 ", left)
	print("种子 ", seed_no, " 人 ", people.size(), " 换命 ", ghosts, " 比过站位 ", walked, " 等字 ", waited, " 假人 ", sides[0].actors._far.size(), "/", sides[1].actors._far.size())
	for s in sides:
		for tag: Label3D in s.tags.values():
			tag.queue_free()
		s.actors.queue_free()
	await process_frame
	return [bad, checked]
