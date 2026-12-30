extends RefCounted
## 同一录制在隔离副本里跑两遍。只读正式房间的包计数，禁止向真玩家的会话注入回放。

const Sync := preload("res://scripts/net_v2/sync.gd")
const Actors := preload("res://scripts/net_v2/room_actors.gd")
const Transport := preload("res://scripts/net_v2/transport.gd")
# 席位数和实体总数跟着正式代码走，录制也按服务端的满员数生成
const SEATS := Sync.PLAYERS
const ACTORS := Sync.ACTORS


class Prior extends Sync:
	# 冻结旧实现，防止优化后两组回放意外落到同一段校验代码。
	func _rows(header: Dictionary, positions: PackedFloat32Array) -> bool:
		# 引用仅按首见坐标的相对次序出现，普通移动不再携带代次。损坏片整轮关闭，不使用半套视图。
		var actors: Variant = header.get("actors")
		if positions.size() % 4 != 0 or (actors != null and not actors is Array):
			return false
		var count: int = actors.size() if actors is Array else 0
		var index := 0
		for i in range(0, positions.size(), 4):
			# 坐标流已有单精度类型，热路径直接校验整值，不重复装箱再解析为通用消息字段。
			var raw := positions[i]
			if not is_finite(raw) or raw < 0.0 or raw >= ACTORS or raw != floorf(raw):
				return false
			var id := int(raw)
			var row: Variant = actors[index] if index < count else null
			if row is Dictionary and _number(row.get("id"), ACTORS - 1) == id:
				var life := _number(row.get("incarnation"), SAFE_INT)
				if life < 1 or _birth[id] != 0:
					return false
				_birth[id] = life
				_dead[id] = 0
				index += 1
			elif not _birth[id]:
				return false
		return index == count


static func _rejects(s: Sync, h: Dictionary, p: PackedFloat32Array) -> bool:
	var move := {"tick": 22, "recoveryId": 2, "state": true}
	for bad in [NAN, INF, -1.0, 0.5, float(SEATS), float(ACTORS), null]:
		if not s.baseline(h, p):
			return false
		var row := PackedFloat32Array([0, 1, 2, 3])
		if bad == null:
			row.resize(3)
		else:
			row[0] = bad
		if s.frame(move, row) or s.round_id != 0:
			return false
	# 旧轮次和截断的基线都不能冒充可用视图，异常后需完整快照才能恢复。
	if s.baseline(h, p.slice(0, -1)) or not s.baseline(h, p):
		return false
	if s.frame({"tick": 99, "recoveryId": 1, "state": true}, p) or s.round_id != 2:
		return false
	var fake := move.duplicate()
	fake.actors = [{"id": 0, "incarnation": 999}]
	return not s.frame(fake, p) and s.round_id == 0 and s.baseline(h, p)


static func _measure(s: Sync, h: Dictionary, p: PackedFloat32Array, repeat: int) -> float:
	var start := Time.get_ticks_usec()
	for i in repeat:
		if not s._rows(h, p):
			return -1.0
	return float(Time.get_ticks_usec() - start) / repeat


static func replay(rows: Array) -> Dictionary:
	var a := Prior.new()
	var b := Sync.new()
	var before := []
	var after := []
	a.notice.connect(func(e: Dictionary): before.append(e))
	b.notice.connect(func(e: Dictionary): after.append(e))
	var errors := []
	var baseline := {}
	var full := PackedFloat32Array()
	var sample := {}
	var seats := PackedFloat32Array()
	var first_us := 0
	var us := [0, 0, 0]
	if rows.size() != 107:
		return {"valid": false, "count": rows.size()}
	for i in rows.size():
		var r: Array = rows[i]
		var bytes := Marshalls.base64_to_raw(r[2])
		var start := Time.get_ticks_usec()
		var h: Dictionary = JSON.parse_string(r[1])
		var parsed := Time.get_ticks_usec()
		var p := bytes.to_float32_array()
		var copied := Time.get_ticks_usec()
		var base: bool = r[0] == "baseline"
		var old := a.baseline(h, p) if base else a.frame(h, p)
		var done := Time.get_ticks_usec()
		var current := b.baseline(h, p) if base else b.frame(h, p)
		if base:
			baseline = h
			full = p
			if i == 0:
				first_us = done - start
		elif i <= 100:
			us[0] += parsed - start
			us[1] += copied - parsed
			us[2] += done - copied
			if i == 3:
				sample = h
				seats = p
		if old != current or current != (i != 103 and i != 104) or before != after \
				or a._latest != b._latest or a._last_frame != b._last_frame or a.round_id != b.round_id \
				or a._birth != b._birth or a._dead != b._dead or a._effects != b._effects:
			errors.append(i)
		if i == 0 and (p.size() != ACTORS * 4 or b._birth[ACTORS - 1] != 4294967296 + ACTORS) \
				or i == 101 and b.known(SEATS - 1) or i == 102 and b._birth[SEATS - 1] != 1099511627775 + SEATS:
			errors.append(i)
	if not _rejects(a, baseline, full) or not _rejects(b, baseline, full):
		errors.append("reject")
	# 交错运行抵消热身和轮序偏差。以下只量坐标校验，不把录制读取、断言或解码算在里面。
	var runs := []
	for j in 4:
		var x := _measure(a if j % 2 else b, sample, seats, 2000)
		var y := _measure(b if j % 2 else a, sample, seats, 2000)
		if minf(x, y) < 0:
			errors.append("rows")
		if j > 0:
			runs.append([x, y] if j % 2 else [y, x])
	return {"valid": errors.is_empty() and after.size() == 20 and seats.size() == SEATS * 4,
			"events": after.size(), "errors": errors, "rows_us": runs,
			"sum100_json_copy_sync_us": us, "baseline_us": first_us}


# 网页按同一条 100 步移动生成 8 个周期块和一个空块，制作数组不计入跨桥耗时。
static func _block(n: int, phase: int) -> JavaScriptObject:
	# 跨桥对象的静态下标只接受属性名，使用类型数组规范的十进制索引字符串。
	var js: JavaScriptObject = JavaScriptBridge.create_object("Float32Array", n * 4)
	for id in n:
		js[str(4 * id)] = id
		js[str(4 * id + 1)] = id - n / 2.0 + phase / 8.0
		js[str(4 * id + 2)] = 2
		js[str(4 * id + 3)] = -id
	return JavaScriptBridge.create_object("Uint8Array", js.buffer)


static func _header(i: int) -> String:
	var events := []
	if i % 10 == 1:
		events.append({"kind": 2, "id": ACTORS, "x": 1, "y": 2, "z": 0, "source": 0,
				"effect": 2, "dx": 1, "dy": 0, "dz": 0, "speed": 1, "seed": 33, "tick": 30 + i})
	elif i % 10 == 2:
		events.append({"kind": 3, "id": ACTORS})
	return JSON.stringify({"tick": 30 + i, "recoveryId": 1, "lastReceivedInputSeq": 4,
			"lastProcessedInputSeq": 4, "events": events, "state": true, "offset": -1}, "", false)


static func _stats(v: Array) -> Array:
	if v.is_empty():
		return []
	v.sort()
	var total := 0
	for t: int in v:
		total += t
	return [float(total) / v.size(), v[ceili(v.size() * 0.95) - 1], v.back()]


static func run(main: Node, lv: Node, tree: SceneTree) -> Dictionary:
	# --bs-room100 换成百人同屏的表现层压力，不需要真房间，单机进图也能量
	for a: String in OS.get_cmdline_user_args():
		if a == "--bs-room100" or a.begins_with("--bs-room100="):
			return await (load("res://_tasks/sim_test/bs4s_room100.gd") as GDScript).call("run", main, lv, tree)
	var real: Object = main.get("_room_transport")
	if not OS.has_feature("web") or real == null or main.get("_room_state") != "ready":
		return {"valid": false, "error": "room"}
	var blocks := []
	for k in 8:
		blocks.append(_block(SEATS, k))
		await tree.process_frame
	blocks.append(_block(0, 0))
	var refs := []
	for id in SEATS:
		refs.append({"id": id, "incarnation": 4294967297 + id})
	var baseline := {"combat": true, "motion": true, "baselineTick": 20, "tickMs": 50,
			"selfEntityId": 0, "recoveryId": 1, "entityCount": SEATS, "actors": refs, "lastReceivedInputSeq": 4}
	var s := Sync.new()
	var prior := Prior.new()
	var sim := Transport.new()
	sim._bridge = RefCounted.new()
	var state := {"live": 0, "replay": 0, "events": 0, "errors": 0}
	var listen := func(kind: String, _h: Dictionary, _p: PackedFloat32Array):
		if kind == "frame":
			state.live += 1
	var targets := {}
	var tags := {}
	# 放入独立隐藏父节点，使用正式标签和插值，空模型不加载装备也不改房间目标。
	var holder := Node3D.new()
	holder.visible = false
	tree.root.add_child(holder)
	var actors := Actors.new()
	holder.add_child(actors)
	for id in range(1, SEATS):
		var tag := Label3D.new()
		actors.add_child(tag)
		tags[id] = tag
		actors._nodes[id] = Node3D.new()
		actors.add_child(actors._nodes[id])
		actors._names[id] = "道友"
	var costs := {"bridge": [], "sync": [], "targets": [], "advance": [], "total": [], "prior": []}
	s.notice.connect(func(_e: Dictionary): state.events += 1)
	sim.received.connect(func(kind: String, h: Dictionary, p: PackedFloat32Array):
		if kind == "baseline":
			if not s.baseline(h, p) or not prior.baseline(h, p):
				state.errors += 1
			return
		var decoded := Time.get_ticks_usec()
		var ok := s.frame(h, p)
		var synced := Time.get_ticks_usec()
		actors.heartbeat()
		for j in range(4, p.size(), 4):
			targets[int(p[j])] = Vector3(p[j + 1], p[j + 2] + 2, p[j + 3])
		var moved := Time.get_ticks_usec()
		actors.advance(0.05, tags, targets, s, Vector3.ZERO, 0.0)
		var done := Time.get_ticks_usec()
		var prev := prior.frame(h, p)
		var compared := Time.get_ticks_usec()
		if not ok or not prev or s._birth != prior._birth or s._effects != prior._effects \
				or p.size() != (0 if (int(h.tick) - 30) % 20 == 0 else SEATS * 4):
			state.errors += 1
		costs.bridge.append(decoded - state.start)
		costs.sync.append(synced - decoded)
		costs.targets.append(moved - synced)
		costs.advance.append(done - moved)
		costs.total.append(done - state.start)
		costs.prior.append(compared - done)
		state.replay += 1)
	sim._receive(["baseline", JSON.stringify(baseline), blocks[0]])
	real.connect("received", listen)
	var begin := Time.get_ticks_usec()
	for i in range(1, 101):
		while Time.get_ticks_usec() - begin < i * 50000:
			await tree.process_frame
		if not is_instance_valid(lv) or not lv.is_inside_tree() or main.get("_room_transport") != real:
			state.errors += 1
			break
		var args := ["frame", _header(i), blocks[(30 + i) % 8 if i % 20 else 8]]
		state.start = Time.get_ticks_usec()
		sim._receive(args)
	real.disconnect("received", listen)
	holder.free()
	state.erase("start")
	state.ms = (Time.get_ticks_usec() - begin) / 1000.0
	state.valid = state.errors == 0 and state.live > 0 and state.replay == 100 and state.events == 20
	for name: String in costs:
		state[name + "_us"] = _stats(costs[name])
	return state
