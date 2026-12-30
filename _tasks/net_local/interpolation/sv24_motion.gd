extends SceneTree
## 固定一份按服务端步号生成的录制，分开量显示偏差和匀速段速度抖动。所有缓冲仅在此离线对照存在。
const Actors := preload("res://scripts/net_v2/room_actors.gd")
const Sync := preload("res://scripts/net_v2/sync.gd")
const Motion := preload("res://scripts/net_v2/motion.gd")
const DELAYS := [0, 20, 95, 10, 70, 35, 10, 130, 15, 0, 8, 25]
const MOB := Sync.PLAYERS
var errors := []


class Trial extends Actors:
	# 每次一只实测目标。假定时钟已完全对齐，短缓冲按原始步号线性插值，不外推、不叠加指数滤波。
	var lag := 0.0
	var now := 0.0
	var samples := []
	var life := 0
	var round_id := 0

	func accept(s: Sync, at: Vector3, period: float) -> void:
		heartbeat()
		track(MOB, at, s._latest, period)
		if lag == 0.0:
			return
		if s.round_id != round_id or not s.matches_birth(MOB, life) or not visible \
				or not _nodes.has(MOB) or not _nodes[MOB].visible:
			samples.clear()
		if not samples.is_empty():
			var prev: Vector3 = samples.back()[1]
			if Motion.nearest(prev, at, period).distance_squared_to(at) > 900.0:
				samples.clear()
		round_id = s.round_id
		life = s._birth[MOB]
		samples.append([s._latest * 0.05, at])
		if samples.size() > 4:
			samples.pop_front()

	func _follow(puppet: Node3D, to: Vector3, id: int, origin: Vector3, period: float, blend: float, dt: float) -> void:
		if lag == 0.0:
			super._follow(puppet, to, id, origin, period, blend, dt)
			return
		var sample_time := now - lag
		while samples.size() > 1 and samples[1][0] <= sample_time:
			samples.pop_front()
		var point := to
		if samples.size() >= 2 and to.distance_squared_to(Motion.nearest(puppet.global_position, origin, period)) <= 900.0:
			var a: Array = samples[0]
			var b: Array = samples[1]
			var weight := clampf((sample_time - a[0]) / (b[0] - a[0]), 0.0, 1.0)
			point = Motion.nearest(a[1], to, period).lerp(Motion.nearest(b[1], to, period), weight)
		super._follow(puppet, point, id, origin, period, 1.0, dt)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok and not errors.has(reason):
		errors.append(reason)


func _tape(speed: float, weak: bool) -> Array:
	var log_rows := []
	var last := 0
	for i in range(1, 121):
		# 弱网录制中每 17 步少发一次坐标，可靠事件不丢；按真实有序传输合并晚到的包。
		var delay: int = DELAYS[i % DELAYS.size()] if weak else 0
		last = maxi(last, i * 50 + delay)
		var events := []
		if i % 20 == 1:
			events.append({"kind": 2, "id": Sync.ACTORS})
		if i % 20 == 2:
			events.append({"kind": 3, "id": Sync.ACTORS})
		var rows := PackedFloat32Array()
		if not weak or i % 17 != 0:
			rows = PackedFloat32Array([MOB, speed * 0.05 * i, 0, 0])
		log_rows.append([last, {"tick": i, "state": true, "recoveryId": 1, "events": events}, rows])
	return log_rows


func _stage(lag: float) -> Trial:
	var a := Trial.new()
	root.add_child(a)
	a.set_process(false)
	a.lag = lag
	a.models({"rows": [{"id": MOB, "kind": "city_rune", "elite": false, "incarnation": 81, "size": 1.0}]})
	var node := Node3D.new()
	a.add_child(node)
	a._nodes[MOB] = node
	return a


func _clock() -> Sync:
	var s := Sync.new()
	var h := {"combat": true, "recoveryId": 1, "selfEntityId": 0, "baselineTick": 0,
			"lastReceivedInputSeq": 0, "tickMs": 50, "entityCount": 2,
			"actors": [{"id": 0, "incarnation": 10}, {"id": MOB, "incarnation": 81}]}
	_check(s.baseline(h, PackedFloat32Array([0, 0, 0, 0, MOB, 0, 0, 0])), "baseline")
	return s


func _score(tape: Array, fps: int, speed: float, lag: float, trace: Array) -> Array:
	var a := _stage(lag)
	var s := _clock()
	var hits := []
	s.notice.connect(func(e: Dictionary): hits.append(e.kind))
	var node: Node3D = a._nodes[MOB]
	var tag := Label3D.new()
	a.add_child(tag)
	var tags := {MOB: tag}
	var targets := {MOB: Vector3.UP * 2}
	var pos := 0
	var last := 0.0
	var distances := []
	var jitter := 0.0
	var sum := 0.0
	# 150 米档离镜头 100 米，按原交错周期的两帧位移测速，避免把有意分档算作网络抖动。
	var stride := 2 if speed == 150.0 else 1
	for f in range(1, 6 * fps + 1):
		a.now = float(f) / fps
		while pos < tape.size() and int(tape[pos][0]) * fps <= f * 1000:
			var frame: Array = tape[pos]
			pos += 1
			var rows: PackedFloat32Array = frame[2]
			_check(s.frame(frame[1], rows), "frame")
			a.heartbeat()
			if not rows.is_empty():
				var at := Vector3(rows[1], 0, 0)
				targets[MOB] = at + Vector3.UP * 2
				a.accept(s, at, 0)
		var expected := speed * a.now
		var eye := Vector3(expected - (100 if stride == 2 else 6), 0, 0)
		a.advance(1.0 / fps, tags, targets, s, eye, 0.0)
		_check(tag.global_position == targets[MOB], "authority")
		var seen := a.seen(MOB, targets[MOB] - Vector3.UP * 2, s._latest, 0.075, eye, 0.0)
		if lag == 0.0:
			trace.append([s._latest, hits.size(), seen])
		else:
			_check(trace[f - 1] == [s._latest, hits.size(), seen], "timing")
		if f % stride != 0:
			continue
		var x := node.global_position.x
		if f > fps:
			var d := absf(expected - x)
			distances.append(d)
			sum += d
			var delta := (x - last) * fps / stride - speed
			jitter += delta * delta
		last = x
	_check(hits.size() == 12, "events")
	a.free()
	distances.sort()
	var avg := sum / distances.size()
	return [snappedf(avg, 0.001), snappedf(distances[ceili(distances.size() * 0.95) - 1], 0.001),
			snappedf(sqrt(jitter / distances.size()), 0.001), snappedf(avg / speed * 1000.0, 0.1)]


func _resets(lag: float) -> void:
	var a := _stage(lag)
	var s := _clock()
	var node: Node3D = a._nodes[MOB]
	var tag := Label3D.new()
	a.add_child(tag)
	var tags := {MOB: tag}
	# 合成环面只查最近周期像；四张正式地图均采用无环坐标，不允许越边借用对岸位置。
	for period in [128.0, 0.0]:
		node.global_position = Vector3(127, 0, 0)
		for x in [127, 1]:
			s._latest += 1
			a.now = 0.05 * s._latest
			a.accept(s, Vector3(x, 0, 0), period)
			a.advance(0.016, tags, {MOB: Vector3(x, 2, 0)}, s, Vector3.ZERO, period)
		_check(absf(node.global_position.x) <= 1.001, "seam")
		if period == 0.0:
			_check(node.global_position.x == 1.0, "wall")
	# 断线超过隐藏时限，再可见时即使仅移动三米也须吸附；远距离瞬移同理。
	a.advance(1.6, tags, {MOB: Vector3(1, 2, 0)}, s, Vector3.ZERO, 0.0)
	_check(not node.visible and not tag.visible, "silence")
	for x in [4, 85]:
		s._latest += 1
		a.now = 0.05 * s._latest
		a.accept(s, Vector3(x, 0, 0), 0.0)
		a.advance(0.016, tags, {MOB: Vector3(x, 2, 0)}, s, Vector3.ZERO, 0.0)
		_check(node.visible and node.global_position.x == x, "resume")
	a.retire(MOB, tag)
	_check(a._tracks.is_empty() and a._nodes.is_empty(), "retire")
	s._birth[MOB] += 1
	a.accept(s, Vector3.ONE, 0.0)
	_check(a.samples.size() <= 1, "life")
	a.free()
	# 新地图重建视图，不用上一个场景的步号、轨迹或缓冲。
	a = _stage(lag)
	_check(a.samples.is_empty() and a._tracks.is_empty(), "switch")
	a.free()


func _run() -> void:
	var scores := {}
	for speed: float in [12.0, 80.0, 150.0]:
		var normal := _tape(speed, false)
		var weak := _tape(speed, true)
		for fps: int in [30, 60]:
			var t1 := []
			var t2 := []
			var good := _score(normal, fps, speed, 0.0, t1)
			var bad := _score(weak, fps, speed, 0.0, t2)
			var key := "%d_%d" % [int(speed), fps]
			scores[key] = [good, bad]
			# 只在这组轨迹上弱网速度误差确实增加时试短缓冲。分别试一拍和两拍。
			if bad[2] > good[2]:
				for lag: float in [0.05, 0.10]:
					scores[key].append(_score(normal, fps, speed, lag, t1))
					scores[key].append(_score(weak, fps, speed, lag, t2))
	for lag: float in [0.0, 0.05, 0.10]:
		_resets(lag)
	print("SV24 ", JSON.stringify({"scores": scores, "errors": errors, "valid": errors.is_empty()}))
	quit(0 if errors.is_empty() else 1)
