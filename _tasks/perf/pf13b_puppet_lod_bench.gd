extends SceneTree
## 窗口里对照真实木偶的 `_process`。两组喂同样的 10 Hz 快照，以固定步长推进，计时只围住木偶处理。

const Remote := preload("res://scripts/remote_player.gd")
const PUPPETS := 40
const NEAREST := 5
const FRAMES := 300
const WARMUP := 30
const STEP := 1.0 / 60.0
const EPSILON := 1.0e-4
const TIME_TOLERANCE := 1.10
const CAMERA_POS := Vector3(0.0, 1.2, 0.0)


class MeasuredRemote extends Remote:
	var posed := false

	func _apply_pose(dt: float, rig_dt: float, flat: float) -> void:
		super._apply_pose(dt, rig_dt, flat)
		# 在实际摆姿势的入口记数，避免用分档公式重复推算测量结果。
		posed = true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("PF13B RESULT pass=false renderer=headless")
		quit(1)
		return
	var camera := Camera3D.new()
	camera.position = CAMERA_POS
	camera.far = 400.0
	root.add_child(camera)
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	root.add_child(light)

	var counts_ok := true
	var timing_ok := true
	var max_pos_error := 0.0
	var max_yaw_error := 0.0
	print("PF13B renderer=%s viewport=%s puppets=%d frames=%d warmup=%d dt=%.6f seed=1302" % [
		RenderingServer.get_current_rendering_method(), str(root.size), PUPPETS, FRAMES, WARMUP, STEP])
	for lite: bool in [true, false]:
		Vfx.lite = lite
		Vfx.lights = not lite
		var baseline := await _measure(lite, false)
		var current := await _measure(lite, true)
		var a_pos: PackedVector3Array = baseline["pos"]
		var b_pos: PackedVector3Array = current["pos"]
		var a_yaw: PackedFloat64Array = baseline["yaw"]
		var b_yaw: PackedFloat64Array = current["yaw"]
		for i in a_pos.size():
			max_pos_error = maxf(max_pos_error, a_pos[i].distance_to(b_pos[i]))
			max_yaw_error = maxf(max_yaw_error, absf(angle_difference(a_yaw[i], b_yaw[i])))
		var a: PackedInt64Array = baseline["us"]
		var b: PackedInt64Array = current["us"]
		var within := (_percentile(b, 0.50) <= _percentile(a, 0.50) * TIME_TOLERANCE
			and _percentile(b, 0.95) <= _percentile(a, 0.95) * TIME_TOLERANCE
			and b[-1] <= a[-1] * TIME_TOLERANCE)
		timing_ok = timing_ok and within
		counts_ok = counts_ok and bool(baseline["counts_ok"]) and bool(current["counts_ok"])
		print("PF13B lite=%s within_10pct=%s" % [lite, within])

	var transforms_ok := max_pos_error <= EPSILON and max_yaw_error <= EPSILON
	var passed := transforms_ok and counts_ok and timing_ok
	print("PF13B RESULT pass=%s near_pos_error=%.8f near_yaw_error=%.8f counts_ok=%s within_10pct=%s" % [
		passed, max_pos_error, max_yaw_error, counts_ok, timing_ok])
	quit(0 if passed else 1)


func _measure(lite: bool, lod_on: bool) -> Dictionary:
	seed(1302)
	var stage := Node3D.new()
	root.add_child(stage)
	var puppets: Array[MeasuredRemote] = []
	var origins := PackedVector3Array()
	var tangents := PackedVector3Array()
	for i in PUPPETS:
		# 从镜头量出等间隔的半径，把木偶分散在视野里以免叠成一条线。
		var ray := Vector3((float(i % 8) - 3.5) * 0.11, (floorf(float(i) / 8.0) - 2.0) * 0.095 - 0.05, -1.0).normalized()
		origins.append(CAMERA_POS + ray * lerpf(5.0, 300.0, float(i) / float(PUPPETS - 1)))
		tangents.append(Vector3(-ray.z, 0.0, ray.x).normalized())
		var puppet := MeasuredRemote.new()
		stage.add_child(puppet)
		puppet.set_info({"name": "练习木偶"}, true)
		# 手动驱动同一段运行时代码，让采样能排除快照解包和渲染提交。
		puppet.set_process(false)
		if not lod_on:
			puppet._pose_lod_phase = -1
		puppets.append(puppet)

	var elapsed := PackedInt64Array()
	elapsed.resize(FRAMES)
	var posed_per_frame := PackedInt32Array()
	posed_per_frame.resize(FRAMES)
	var posed_per_puppet := PackedInt32Array()
	posed_per_puppet.resize(PUPPETS)
	var positions := PackedVector3Array()
	positions.resize(FRAMES * NEAREST)
	var yaws := PackedFloat64Array()
	yaws.resize(FRAMES * NEAREST)
	var max_posed := 0
	for frame in range(-WARMUP, FRAMES):
		await process_frame
		for puppet in puppets:
			puppet.posed = false
		if frame % 6 == 0:
			_push_samples(puppets, origins, tangents, frame)

		var start := Time.get_ticks_usec()
		for puppet in puppets:
			puppet._process(STEP)
		var us := Time.get_ticks_usec() - start
		if frame < 0:
			continue
		elapsed[frame] = us
		var count := 0
		for i in PUPPETS:
			if puppets[i].posed:
				count += 1
				posed_per_puppet[i] += 1
		posed_per_frame[frame] = count
		max_posed = maxi(max_posed, count)
		for i in NEAREST:
			var index := frame * NEAREST + i
			positions[index] = puppets[i].global_position
			yaws[index] = puppets[i].visual.rotation.y

	var counts_ok := not lod_on or max_posed < PUPPETS
	for i in PUPPETS:
		var every := _expected_interval(i, lite) if lod_on else 1
		var expected := float(FRAMES) / float(every)
		if posed_per_puppet[i] < floori(expected) or posed_per_puppet[i] > ceili(expected):
			printerr("PF13B lite=%s lod=%s index=%d ticks=%d expected=%g" % [
				lite, lod_on, i, posed_per_puppet[i], expected])
			counts_ok = false
	elapsed.sort()
	print("PF13B lite=%s lod=%s p50_us=%d p95_us=%d p99_us=%d max_us=%d posed_per_frame=%s" % [
		lite, lod_on, _percentile(elapsed, 0.50), _percentile(elapsed, 0.95), _percentile(elapsed, 0.99),
		elapsed[-1], str(posed_per_frame)])
	stage.queue_free()
	await process_frame
	return {"us": elapsed, "counts_ok": counts_ok, "pos": positions, "yaw": yaws}


func _push_samples(puppets: Array[MeasuredRemote], origins: PackedVector3Array, tangents: PackedVector3Array, frame: int) -> void:
	for i in PUPPETS:
		# 沿视线的切向来回走，保持档位稳定；朝向和速度都在变，便于逐帧比对。
		var angle := 2.0 * float(frame) * STEP + float(i) * 0.71
		var pos := origins[i] + tangents[i] * (0.65 * sin(angle))
		var vel := tangents[i] * (1.30 * cos(angle))
		# 各木偶错时换姿势序号，覆盖新包覆盖旧动作时的计时路径。
		var pose_n := floori(float(frame + WARMUP + i) / 60.0)
		puppets[i].push_state(pos, angle, 0, 0, 100.0, "f_idle", pose_n, 1, vel, 0)


func _expected_interval(i: int, lite: bool) -> int:
	# 40 个等间距半径对应的分档边界。切向位移不会跨线。
	if not lite:
		return 1 if i < 21 else 2
	if i < 1:
		return 1
	if i < 4:
		return 2
	if i < 8:
		return 4
	return 8


func _percentile(sorted: PackedInt64Array, fraction: float) -> int:
	return sorted[ceili(sorted.size() * fraction) - 1]
