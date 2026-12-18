extends SceneTree
## 同一条固定路线比较 PF-14a 与距离分档，姿势输入、顶点对照和日志都在计时区间之外。

const Cape := preload("res://scripts/cape_cloth.gd")
const DISTANCES := [
	3.0, 5.0, 7.0, 10.0, 13.0, 15.0, 16.0, 17.5, 19.0, 20.7,
	22.0, 23.0, 24.0, 25.0, 26.0, 27.0, 28.0, 29.0, 31.0, 34.0,
	38.0, 42.0, 47.0, 55.0, 66.0, 75.0, 85.0, 96.0, 105.0, 120.0,
]
const FRAMES := 300
const WARMUP_FRAMES := 30
const STEP := 1.0 / 60.0
const EPSILON := 1e-5
const RECOVERY_LIMIT := 0.5
const TARGET_RATIO := 0.80
const TIME_TOLERANCE := 1.10


class BenchCape extends Cape:
	var solved := false

	func _simulate(dt: float, xf: Transform3D, anchor: Vector3) -> void:
		super._simulate(dt, xf, anchor)
		# 在求解入口计数，远处首建曲面和跟肩平移都不算一次模拟。
		solved = dt >= 1e-5


class BaselineCape extends BenchCape:
	var _old_far := false
	var _old_skip := 0

	func _enter_tree() -> void:
		# PF-14a 没有候选扫描和排序，对照组也跳过注册。
		pass

	func _exit_tree() -> void:
		pass

	func tick(dt: float) -> void:
		# 保留 PF-14a 的 45 米截断和远处每四次重摆，防止用全速 30 件高估收益。
		if upper == null or not is_inside_tree() or not upper.is_inside_tree():
			_lite_dt = 0.0
			return
		if not is_visible_in_tree():
			_ok = false
			_lite_dt = 0.0
			return
		var xf := upper.global_transform
		var sc := xf.basis.get_scale().y
		if sc < 0.05:
			_ok = false
			_lite_dt = 0.0
			return
		var anchor := xf * PIN
		var camera := get_viewport().get_camera_3d()
		if camera != null and camera.global_position.distance_squared_to(anchor) > 45.0 * 45.0:
			_lite_dt = 0.0
			_old_skip += 1
			if _old_far and _old_skip % 4 != 0:
				return
			_settle(xf, sc)
			_ok = false
			_old_far = true
			_last = anchor
			_rebuild(anchor)
			return
		_old_far = false
		_tick_near(dt, xf, sc, anchor)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("PF14B 需要窗口渲染器")
		print("PF14B RESULT pass=false renderer=headless")
		quit(1)
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0.0, 1.5, 0.0)
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-47.0, 21.0, 0.0)
	root.add_child(light)

	var saved_lite := Vfx.lite
	var desktop_ok := await _compare("desktop", false)
	var lite_ok := await _compare("lite", true)
	Vfx.lite = saved_lite
	var passed := desktop_ok and lite_ok
	print("PF14B RESULT pass=%s desktop=%s lite=%s" % [passed, desktop_ok, lite_ok])
	quit(0 if passed else 1)


func _compare(tier: String, lite: bool) -> bool:
	Vfx.lite = lite
	var baseline := await _run_pass(tier + "_off", false, [])
	var lod := await _run_pass(tier + "_on", true, baseline.samples)
	# p50、p95 至少应接近降低两成的目标，比较阈值留 10% 相对容差。
	var p50_limit := float(baseline.p50) * TARGET_RATIO * TIME_TOLERANCE
	var p95_limit := float(baseline.p95) * TARGET_RATIO * TIME_TOLERANCE
	var time_ok: bool = lod.p50 <= p50_limit and lod.p95 <= p95_limit
	print("PF14B %s time_ok=%s geometry_ok=%s counts_ok=%s recovery_ok=%s registry_ok=%s" % [
		tier, time_ok, lod.geometry_ok, baseline.counts_ok and lod.counts_ok, lod.recovery_ok, lod.registry_ok])
	return time_ok and lod.geometry_ok and baseline.counts_ok and lod.counts_ok and lod.recovery_ok and lod.registry_ok


func _run_pass(label: String, lod: bool, reference: Array) -> Dictionary:
	var fixture := Node3D.new()
	root.add_child(fixture)
	var capes: Array[BenchCape] = []
	for i in DISTANCES.size():
		var driver := Node3D.new()
		if i == 0:
			driver.add_to_group("player")
		fixture.add_child(driver)
		var hip := _joint(driver, Vector3(0.0, 0.74, 0.0))
		var cape: BenchCape = BenchCape.new() if lod else BaselineCape.new()
		cape.upper = _joint(hip, Vector3(0.0, 0.39, 0.0))
		cape.lower = hip
		cape.root = driver
		for side: float in [-1.0, 1.0]:
			var thigh := _joint(hip, Vector3(side * 0.19, 0.0, 0.0))
			var shin := _joint(thigh, Vector3(0.0, -0.34, -0.04))
			var foot := _joint(shin, Vector3(0.0, -0.34, 0.04))
			cape.legs.append([thigh, shin, foot])
		driver.add_child(cape)
		cape.set_outline(0.7, Color(0.6, 0.8, 1.0))
		capes.append(cape)

	var elapsed := PackedInt64Array()
	var counts := PackedInt32Array()
	var per_cape := PackedInt32Array()
	per_cape.resize(capes.size())
	var samples: Array = []
	var max_error := 0.0
	for frame in range(-WARMUP_FRAMES, FRAMES):
		await process_frame
		_pose(capes, frame)
		for cape in capes:
			cape.solved = false
		var start := Time.get_ticks_usec()
		for cape in capes:
			cape.tick(STEP)
		var duration := Time.get_ticks_usec() - start
		if frame < 0:
			continue

		elapsed.append(duration)
		var count := 0
		for i in capes.size():
			if capes[i].solved:
				count += 1
				per_cape[i] += 1
		counts.append(count)
		for i in 3:
			# 记录实际提交所用的顶点，避开逐帧 GPU 读回对窗口测时的干扰。
			var cape := capes[i]
			if lod:
				max_error = maxf(max_error, _vertex_delta(reference[frame * 3 + i], cape))
			else:
				samples.append(cape._verts.duplicate())

	elapsed.sort()
	var counts_ok := _check_counts(lod, counts, per_cape)
	print("PF14B %s p50_us=%d p95_us=%d p99_us=%d max_us=%d near_max_error=%.8f counts_ok=%s" % [
		label, _percentile(elapsed, 0.50), _percentile(elapsed, 0.95), _percentile(elapsed, 0.99),
		elapsed[-1], max_error, counts_ok])
	print("PF14B %s solves_per_frame=%s" % [label, str(counts)])
	var recovery_ok := true
	if lod:
		recovery_ok = await _check_recovery(label, capes[3])
		recovery_ok = (await _check_player(capes[0])) and recovery_ok
	fixture.queue_free()
	await process_frame
	return {
		"p50": _percentile(elapsed, 0.50),
		"p95": _percentile(elapsed, 0.95),
		"counts_ok": counts_ok,
		"geometry_ok": max_error <= EPSILON,
		"recovery_ok": recovery_ok,
		"registry_ok": Cape._budgets.is_empty(),
		"samples": samples,
	}


func _joint(parent: Node3D, offset: Vector3) -> Node3D:
	var joint := Node3D.new()
	parent.add_child(joint)
	joint.position = offset
	return joint


func _pose(capes: Array[BenchCape], frame: int) -> void:
	# 以固定 60 Hz 输入移动、转身、腾空，距离组不依赖真实帧时或随机数。
	var now := float(frame) * STEP
	var flying := frame >= 120 and frame < 240
	for i in capes.size():
		var cape := capes[i]
		var depth: float = DISTANCES[i]
		var phase := now * 2.2 + float(i) * 0.37
		var lift := 0.8 + 0.25 * sin(now * 3.0) if flying else 0.0
		var side := float(i % 5 - 2) * 0.08 * depth
		cape.root.position = Vector3(side + sin(phase) * 0.28, lift, -depth + cos(phase) * 0.24)
		cape.root.rotation.y = phase + 0.35 * sin(phase * 2.0)
		cape.upper.rotation.x = 0.22 * sin(phase)
		cape.grounded = not flying


func _check_counts(lod: bool, counts: PackedInt32Array, per_cape: PackedInt32Array) -> bool:
	var near_expected := FRAMES >> 1 if Vfx.lite else FRAMES
	for i in 3:
		if per_cape[i] != near_expected:
			return false
	if not lod:
		# 路线固定有 22 件在原 45 米求解区，验证对照组确实沿用旧档位。
		var old_expected := 11 if Vfx.lite else 22
		return counts.count(old_expected) == FRAMES
	var cap := Cape.LITE_CAP if Vfx.lite else Cape.DESKTOP_CAP
	var middle_index := 4 if Vfx.lite else 10
	var middle_expected := FRAMES >> 2 if Vfx.lite else FRAMES >> 1
	var excluded := 9 if Vfx.lite else 17
	# 分别核对中档降频、近邻名额被占满后的冻结以及 120 米处的冻结。
	for count in counts:
		if count > cap:
			return false
	return per_cape[middle_index] == middle_expected and per_cape[excluded] == 0 and per_cape[-1] == 0


func _check_recovery(label: String, cape: BenchCape) -> bool:
	# 先让一件已求解的披风冻结，再转身返回，保存的形状应继续跟着肩部移动。
	var previous := cape._verts.duplicate()
	var near_pos := cape.root.position
	cape.root.position = Vector3(0.0, 0.0, -80.0)
	cape.root.rotation.y += PI
	cape.solved = false
	cape.tick(STEP)
	var frozen_ok := cape._frozen and not cape.solved and _vertex_delta(previous, cape) <= EPSILON

	await process_frame
	cape.root.position.x += 0.10
	# 模拟斗法场跳过一次 tick，冻结曲面也应跟到新钉点。
	await process_frame
	frozen_ok = frozen_ok and cape.global_position.distance_to(cape.upper.global_transform * Cape.PIN) <= EPSILON \
		and _vertex_delta(previous, cape) <= EPSILON

	cape.root.position = near_pos
	var first_jump := INF
	# 回到近处后等候一次预算重排；用钉点局部坐标量恢复跳变，剔除路线本身的瞬移。
	for i in 60:
		await process_frame
		cape.solved = false
		cape.tick(STEP)
		if not cape._frozen and cape.solved:
			first_jump = _vertex_delta(previous, cape)
			break
		frozen_ok = frozen_ok and _vertex_delta(previous, cape) <= EPSILON
	print("PF14B %s frozen_ok=%s first_solved_jump_m=%.5f" % [label, frozen_ok, first_jump])
	return frozen_ok and first_jump <= RECOVERY_LIMIT


func _check_player(cape: BenchCape) -> bool:
	# 拉远本机主角的镜头距离，确认仍有求解机会且没有进入冻结。
	cape.root.position.z = -100.0
	var solved := false
	for i in 4:
		await process_frame
		cape.solved = false
		cape.tick(STEP)
		solved = solved or cape.solved
		if cape._frozen:
			return false
	return solved


func _vertex_delta(reference: PackedVector3Array, cape: BenchCape) -> float:
	if reference.size() != Cape.N * 2 or cape._verts.size() != reference.size():
		return INF
	var worst := 0.0
	for i in reference.size():
		var vertex := cape._verts[i]
		if not vertex.is_finite() or not reference[i].is_finite():
			return INF
		worst = maxf(worst, vertex.distance_to(reference[i]))
	return worst


func _percentile(sorted: PackedInt64Array, fraction: float) -> int:
	return sorted[ceili(sorted.size() * fraction) - 1]
