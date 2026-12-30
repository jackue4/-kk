extends RefCounted
## PF-182 百人同屏的联机表现层压力。按房间真实的下行节奏（20 赫兹坐标、每秒一次对时、名单补丁、形象整表），
## 把 12 / 39 / 99 个旁人喂进 Transport → Sync → RoomActors，分项记每帧脚本耗时和整帧间隔。
## 全程用隔离的对象，不碰真房间的会话，也不往外发包。
##   手机路线：--map-route=city --mr-sv22 --bs-room100[=12,39,99]（sv22_room.gd 转到这里，单机进涩谷也能跑）
##   本机：    godot --headless --path . -s res://_tasks/sim_test/bs4s_room100_check.gd -- --bs-room100
## 其他参数：--bs-room-secs=6 每档秒数 · --bs-room-mobs=40 同屏怪物 · --bs-room-old 名单和形象退回整份重来（对照用）
##           --bs-room-ab=3 每档新旧两种做法在同一局里轮着各测几遍，机器忙闲和温度对两边一样
## 摆放：旁人按黄金角散在 4~45 米内，全部以 5 米每秒绕小圈走，是比真实对局更重的情况。

const Sync := preload("res://scripts/net_v2/sync.gd")
const Actors := preload("res://scripts/net_v2/room_actors.gd")
const Transport := preload("res://scripts/net_v2/transport.gd")
const Motion := preload("res://scripts/net_v2/motion.gd")
# 走一圈的步数，坐标块按圈预制，喂的时候不占计时
const LAP := 64
const STAGES: Array[String] = ["receive", "sync", "people", "presence", "models", "tags", "advance"]


static func _text(prefix: String, dflt: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return dflt


## 浏览器外没有 JS 缓冲，解码那一步照 transport.gd 走一遍，其余入口相同
class Wire extends Transport:
	func feed(kind: String, text: String, data: Variant) -> void:
		if OS.has_feature("web"):
			_receive([kind, text, data])
			return
		var header: Dictionary = JSON.parse_string(text)
		var positions := PackedFloat32Array()
		if kind == "baseline" or kind == "frame":
			positions = (data as PackedByteArray).to_float32_array()
		received.emit(kind, header, positions)


class Room extends RefCounted:
	var n := 0
	var mobs := 0
	var center := Vector3.ZERO
	var origin := Vector3.ZERO
	var font: Font
	var wire := Wire.new()
	var sync := Sync.new()
	var actors: Actors
	var holder: Node3D
	var tags := {}
	var targets := {}
	var roster := {}
	var tick := 30
	var blocks: Array = []
	var full: Variant
	var refs: Array = []
	var cost := {}
	var frame_cost := {}
	var errors := 0
	var lap := 0
	var tag_wait := 0.0
	var batch := 0
	static var opened := 0

	func at(id: int, k: int) -> Vector3:
		if id == 0:
			return origin
		var far := id >= Sync.PLAYERS
		var i := id - Sync.PLAYERS + 200 if far else id
		var r := sqrt(float(i - 200 if far else i) / float(maxi(mobs if far else n, 1))) * 41.0 + 4.0
		var base := center + Vector3(cos(i * 2.3999632), 0.0, sin(i * 2.3999632)) * r
		# 四分之三的怪站着
		if far and i % 4 != 0:
			return base
		var a := TAU * k / LAP + i
		return base + Vector3(cos(a), 0.0, sin(a)) * 2.55

	func pack(ids: Array[int], k: int) -> Variant:
		var row := PackedFloat32Array()
		for id in ids:
			var p := at(id, k)
			row.append_array([float(id), p.x, p.y, p.z])
		if not OS.has_feature("web"):
			return row.to_byte_array()
		var js: JavaScriptObject = JavaScriptBridge.create_object("Float32Array", row.size())
		for i in row.size():
			js[str(i)] = row[i]
		return JavaScriptBridge.create_object("Uint8Array", js.buffer)

	func build(tree: SceneTree) -> void:
		var all: Array[int] = [0]
		for i in n:
			all.append(i + 1)
		for i in mobs:
			all.append(Sync.PLAYERS + i)
		for id in all:
			refs.append({"id": id, "incarnation": 4294967297 + id})
		full = pack(all, 0)
		for k in LAP:
			var due: Array[int] = [0]
			for id in all:
				if id == 0:
					continue
				# 房间的发送规则：身边不到 48 人时每步都发，再多就只有 30 米内的每步发，怪和远处的人两步一发
				var every := 1 if id < Sync.PLAYERS and (n < 48 or at(id, k).distance_to(origin) < 30.0) else 2
				if (k + id) % every == 0 and (id < Sync.PLAYERS or id % 4 == Sync.PLAYERS % 4):
					due.append(id)
			blocks.append(pack(due, k))
			if k % 4 == 3:
				await tree.process_frame

	# 昵称每人四个不重样的常用字，每一档换一批：字形没备过才是真实的进场
	func member(i: int, lv: int) -> Dictionary:
		var name_ := ""
		for k in 4:
			name_ += String.chr(0x4e00 + (batch * 400 + i * 4 + k) * 7 % 6000)
		return {"id": "seat-%03d-abcdefghijkl" % i, "name": name_, "lv": lv, "power": 1200 + lv * 7, "map": "city", "online": true}

	func open(tree: SceneTree) -> void:
		batch = opened
		opened += 1
		holder = Node3D.new()
		tree.root.add_child(holder)
		actors = Actors.new()
		holder.add_child(actors)
		wire._bridge = RefCounted.new()
		wire.received.connect(_packet)
		wire.feed("baseline", JSON.stringify({"combat": true, "motion": true, "baselineTick": 20, "tickMs": 50, "selfEntityId": 0,
				"recoveryId": 1, "entityCount": refs.size(), "actors": refs, "lastReceivedInputSeq": 4}), full)
		var list := []
		var slots := {}
		for i in n + 1:
			list.append(member(i, 10 + i % 60))
			slots[list[i].id] = i
		wire.feed("game:presence", JSON.stringify({"recoveryId": 1, "tick": 21, "revision": 1, "worldMs": 1000, "self": list[0].id, "total": n + 1,
				"counts": {"city": n + 1}, "list": list, "shown": slots.keys(), "entities": slots}), null)
		looks()

	func looks() -> void:
		var rows := []
		for i in range(1, n + 1):
			var row := {"id": i, "incarnation": 4294967297 + i, "kind": "player", "alive": true}
			# 每份换两个人的状态，其余原样重发
			if i % maxi(n, 1) == lap % maxi(n, 1) or i % maxi(n, 1) == (lap + 7) % maxi(n, 1):
				row["awake"] = true
			rows.append(row)
		var kinds := Actors.Data.ExMobs.IDS.filter(func(k: Variant) -> bool: return str(k).begins_with("city_"))
		for i in mobs:
			rows.append({"id": Sync.PLAYERS + i, "incarnation": 4294967297 + Sync.PLAYERS + i, "kind": kinds[i % kinds.size()], "size": 1.0, "elite": i % 9 == 0})
		lap += 1
		wire.feed("game:actors", JSON.stringify({"recoveryId": 1, "tick": tick, "rows": rows}), null)

	func add(stage: String, from: int) -> int:
		var now := Time.get_ticks_usec()
		frame_cost[stage] = int(frame_cost.get(stage, 0)) + now - from
		return now

	## 一个房间步。包先拼好再计时，量的只有客户端收下以后的活。
	func step() -> void:
		tick += 1
		var events := []
		for j in 3:
			events.append({"kind": 2 if tick % 2 else 3, "id": Sync.ACTORS + j, "x": 1, "y": 2, "z": 0, "source": 0,
					"effect": 2, "dx": 1, "dy": 0, "dz": 0, "speed": 1, "seed": 33, "tick": tick})
		var text := JSON.stringify({"tick": tick, "recoveryId": 1, "lastReceivedInputSeq": 4, "lastProcessedInputSeq": 4, "events": events,
				"state": true, "offset": -1}, "", false)
		_send("frame", text, blocks[tick % LAP])
		if tick % 20 == 5:
			_send("game:presence", JSON.stringify({"recoveryId": 1, "tick": tick, "worldMs": tick * 50}), null)
		elif tick % 20 == 15:
			var who := 1 + tick / 20 % maxi(n, 1)
			_send("game:presence", JSON.stringify({"recoveryId": 1, "tick": tick, "worldMs": tick * 50, "revision": tick, "total": n + 1,
					"counts": {"city": n + 1}, "rows": [member(who, tick % 90)], "gone": []}), null)
		if tick % 10 == 0:
			looks()

	func _send(kind: String, text: String, data: Variant) -> void:
		var from := Time.get_ticks_usec()
		var before := 0
		for s: String in frame_cost:
			before += int(frame_cost[s])
		wire.feed(kind, text, data)
		var inner := -before
		for s: String in frame_cost:
			inner += int(frame_cost[s])
		frame_cost["receive"] = int(frame_cost.get("receive", 0)) + Time.get_ticks_usec() - from - inner

	func _packet(kind: String, header: Dictionary, positions: PackedFloat32Array) -> void:
		var from := Time.get_ticks_usec()
		match kind:
			"baseline":
				if not sync.baseline(header, positions):
					errors += 1
				people(positions)
			"frame":
				if not sync.frame(header, positions):
					errors += 1
				from = add("sync", from)
				people(positions)
				add("people", from)
			"game:presence":
				# 和 main.gd 收名单同一套：只对时的包不惊动木偶
				roster = Actors.merge_roster(roster, header)
				if not roster.is_empty() and actors.wants(header):
					actors.presence(roster, header)
				add("presence", from)
			"game:actors":
				sync.peer_lives(header)
				actors.models(header)
				add("models", from)

	## main.gd _update_room_people 里跟人数有关的那一段
	func people(positions: PackedFloat32Array) -> void:
		actors.heartbeat()
		for i in range(0, positions.size(), 4):
			var id := int(positions[i])
			if id == 0 or not sync.known(id):
				continue
			var offset := Vector3(positions[i + 1], positions[i + 2], positions[i + 3])
			if not offset.is_finite():
				continue
			var target := offset + Vector3.UP * 2.0
			var badge := tags.get(id) as Label3D
			var first := badge == null
			if first:
				badge = actors.take_badge()
				badge.layers = 1
				badge.text = ("妖兽 %d" if sync.monster(id) else "道友 %d") % id
				if not badge.is_inside_tree():
					badge.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
					badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
					badge.font = font
					holder.add_child(badge)
				tags[id] = badge
			targets[id] = target
			if id >= Sync.PLAYERS:
				actors.track(id, offset, tick, Motion.CITY_WRAP)
			if first:
				badge.global_position = target

	func frame(dt: float) -> void:
		var from := Time.get_ticks_usec()
		actors.advance(dt, tags, targets, sync, origin, Motion.CITY_WRAP)
		from = add("advance", from)
		tag_wait -= dt
		if tag_wait <= 0.0:
			tag_wait = 0.25
			if Vfx.lite:
				Actors.rank_tags(tags, origin, actors, Vector2(16.0, 80.0), -1)
			add("tags", from)
		var total := 0
		for s: String in STAGES:
			var us := int(frame_cost.get(s, 0))
			(cost.get_or_add(s, []) as Array).append(us)
			total += us
		(cost.get_or_add("total", []) as Array).append(total)
		frame_cost.clear()


static func stat(v: Array) -> Dictionary:
	if v.is_empty():
		return {}
	var s := v.duplicate()
	s.sort()
	var sum := 0
	for t: int in s:
		sum += t
	return {"avg_ms": snappedf(sum / 1000.0 / s.size(), 0.001), "p50": s[s.size() / 2] / 1000.0, "p95": s[int(s.size() * 0.95)] / 1000.0,
			"p99": s[int(s.size() * 0.99)] / 1000.0, "max": s[-1] / 1000.0}


static func run(main: Node, lv: Node, tree: SceneTree) -> Dictionary:
	var out := {"valid": true, "old": OS.get_cmdline_user_args().has("--bs-room-old"), "lite": Vfx.lite}
	var secs := float(_text("--bs-room-secs=", "6"))
	var mobs := int(_text("--bs-room-mobs=", "40"))
	var font: Font = main.get("font") if main != null else Actors.VK.body()
	var here := Vector3.ZERO
	var ahead := Vector3.FORWARD
	if lv != null and lv.has_method("spawn_point"):
		here = lv.call("spawn_point")
		var yaw: float = lv.call("spawn_yaw")
		ahead = Vector3(-sin(yaw), 0.0, -cos(yaw))
	# 真房间在进图黑幕里已经烘好假人、编好着色器
	var host := Node3D.new()
	tree.root.add_child(host)
	await Actors.CrowdFar.warm(host)
	host.queue_free()
	out["idle_frame"] = await _idle(tree, 2.0)
	var laps := int(_text("--bs-room-ab=", "0"))
	for one: String in _text("--bs-room100=", "12,39,99").split(",", false):
		if laps <= 0:
			await _phase(tree, out, one, int(one), mobs, font, here, ahead, secs)
			continue
		for k in laps * 2:
			# 按 新旧旧新 的次序排，越跑越热、字形图越用越大这类走势不会只算到一边头上
			var fresh: bool = (k + 1) / 2 % 2 == 0
			Actors._by_row = fresh
			await _phase(tree, out, "%s.%s%d" % [one, "new" if fresh else "old", k / 2 + 1], int(one), mobs, font, here, ahead, secs)
		Actors._by_row = true
	return out


static func _phase(tree: SceneTree, out: Dictionary, key: String, n: int, mobs: int, font: Font, here: Vector3, ahead: Vector3, secs: float) -> void:
	var live := DisplayServer.get_name() != "headless"
	var room := Room.new()
	room.n = mini(n, Sync.PLAYERS - 1)
	room.mobs = mobs
	room.font = font
	room.origin = here
	room.center = here + ahead * 26.0
	await room.build(tree)
	var began := Time.get_ticks_usec()
	room.open(tree)
	var opened := Time.get_ticks_usec() - began
	# 等人到齐：每帧只建一个模型，和真房间一样
	var settle := 0
	var arrive := []
	var mark := Time.get_ticks_usec()
	while settle < 1500:
		await tree.process_frame
		arrive.append(Time.get_ticks_usec() - mark)
		mark = Time.get_ticks_usec()
		settle += 1
		if settle % 3 == 0:
			room.step()
		room.frame(1.0 / 60.0)
		if settle > 180 and room.actors._pending.is_empty() and (room.actors._want.is_empty() if room.actors._ranked else room.actors._spell.is_empty()):
			break
	room.cost.clear()
	var frames := []
	var start := Time.get_ticks_usec()
	var last := start
	var steps := 0
	var i := 0
	while (Time.get_ticks_usec() - start < secs * 1000000.0) if live else i < int(secs * 60.0):
		await tree.process_frame
		var now := Time.get_ticks_usec()
		frames.append(now - last)
		var dt := (now - last) / 1000000.0 if live else 1.0 / 60.0
		last = now
		i += 1
		# 有画面时按墙钟每 50 毫秒来一包，无头时固定每三帧一包
		if live:
			var due := int((now - start) / 50000)
			for k in mini(due - steps, 4):
				room.step()
			steps = maxi(steps, due)
		elif i % 3 == 0:
			room.step()
		room.frame(dt)
	var d := {"others": room.n, "mobs": mobs, "frames": frames.size(), "open_ms": opened / 1000.0, "errors": room.errors, "frame": stat(frames), "arrive": stat(arrive)}
	for s: String in room.cost:
		d[s] = stat(room.cost[s])
	var a := room.actors
	var bodies := 0
	for id: int in a._nodes:
		if id < Sync.PLAYERS:
			bodies += 1
	var muted := 0
	for id: int in room.tags:
		if id < Sync.PLAYERS and (room.tags[id] as Label3D).layers == 0:
			muted += 1
	d["bodies"] = bodies
	d["fakes"] = a._far.size()
	d["tags_off"] = muted
	d["settle_frames"] = settle
	out[key] = d
	# --bs-room-shot=<目录>：每档收尾存一张图，只在本机带窗口跑时用
	var shot := _text("--bs-room-shot=", "")
	if live and not shot.is_empty():
		await RenderingServer.frame_post_draw
		tree.root.get_viewport().get_texture().get_image().save_png("%s/room100_%s.png" % [shot, key])
	if room.errors > 0 or bodies < mini(room.n, 64):
		out.valid = false
	room.holder.free()
	room.wire.received.disconnect(room._packet)
	room.wire._bridge = null
	for k in 10:
		await tree.process_frame


# 没有别人时的整帧间隔，用来从各档里扣掉关卡本身
static func _idle(tree: SceneTree, secs: float) -> Dictionary:
	var v := []
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < secs * 1000000.0:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		v.append(now - last)
		last = now
	return stat(v)
