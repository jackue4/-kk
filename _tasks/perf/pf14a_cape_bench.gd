extends SceneTree
## 固定路线和步长，每组只渲染 30 件。热身、读回和逐帧计数都放在计时之外。

const Cape := preload("res://scripts/cape_cloth.gd")
const CAPES := 30
const FRAMES := 300
const WARMUP_FRAMES := 16
const CHECK_FRAMES := [0, 60, 120, 180, 240]
const STEP := 1.0 / 60.0
const EPSILON := 1e-5
const TIME_TOLERANCE := 1.10


class BenchCape extends Cape:
	var submissions := 0

	func _rebuild(origin: Vector3) -> void:
		super._rebuild(origin)
		# 在实际提交入口计数，跳过帧只移动挂点也不会计入。
		submissions += 1


class LegacyCape extends BenchCape:
	func _submit_surface() -> void:
		# 保留改前完整重建的提交路径，两组共享同样的布料求解、法线和描边。
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _verts
		arrays[Mesh.ARRAY_NORMAL] = _norms
		arrays[Mesh.ARRAY_COLOR] = _cols
		arrays[Mesh.ARRAY_TEX_UV] = _uvs
		arrays[Mesh.ARRAY_INDEX] = _idx
		_amesh.clear_surfaces()
		_amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# 无头后端不能验证实际顶点缓冲，必须在窗口读取曲面。
	if DisplayServer.get_name() == "headless":
		printerr("PF14A 需要窗口渲染器读回顶点缓冲")
		print("PF14A RESULT pass=false renderer=headless")
		quit(1)
		return

	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(1.0, 5.5, 16.0)
	camera.look_at(Vector3(1.0, 1.4, 0.0))
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-47.0, 21.0, 0.0)
	root.add_child(light)

	var saved_lite := Vfx.lite
	# 旧实现无手机档分支，同一组基线供桌面原地更新及 lite 两组比较。
	var old: Dictionary = await _run_pass("old", true, false, [])
	var desktop: Dictionary = await _run_pass("new_desktop", false, false, old.samples)
	var lite: Dictionary = await _run_pass("new_lite", false, true, [])
	Vfx.lite = saved_lite

	var desktop_time_ok := _within_tolerance(old.elapsed, desktop.elapsed)
	var lite_time_ok := _within_tolerance(old.elapsed, lite.elapsed)
	var counts_ok: bool = old.counts_ok and desktop.counts_ok and lite.counts_ok
	var clocks_ok: bool = old.clocks_ok and desktop.clocks_ok and lite.clocks_ok
	var geometry_ok: bool = desktop.geometry_ok
	var passed := geometry_ok and counts_ok and clocks_ok and desktop_time_ok and lite_time_ok
	print("PF14A RESULT pass=%s desktop_geometry=%s counts_ok=%s clocks_ok=%s desktop_within_10pct=%s lite_within_10pct=%s" % [
		passed, geometry_ok, counts_ok, clocks_ok, desktop_time_ok, lite_time_ok])
	quit(0 if passed else 1)


func _run_pass(label: String, legacy: bool, lite: bool, reference: Array) -> Dictionary:
	Vfx.lite = lite
	var fixture := Node3D.new()
	root.add_child(fixture)
	var capes: Array[BenchCape] = []
	for i in CAPES:
		var driver := Node3D.new()
		fixture.add_child(driver)
		var hip := _joint(driver, Vector3(0.0, 0.74, 0.0))
		var cape: BenchCape = LegacyCape.new() if legacy else BenchCape.new()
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
	elapsed.resize(FRAMES)
	var counts := PackedInt32Array()
	counts.resize(FRAMES)
	var initial_counts := PackedInt32Array()
	initial_counts.resize(CAPES)
	var initial_clocks := PackedFloat64Array()
	initial_clocks.resize(CAPES)
	var samples: Array = []
	var geometry_ok := true
	var counts_ok := true
	var previous_total := 0
	var expected_count := CAPES >> 1 if lite else CAPES
	for frame in range(-WARMUP_FRAMES, FRAMES):
		await process_frame
		_pose(capes, frame)
		if frame == 0:
			for i in CAPES:
				initial_counts[i] = capes[i].submissions
				initial_clocks[i] = capes[i]._t
				previous_total += initial_counts[i]

		var before := Time.get_ticks_usec()
		for cape in capes:
			cape.tick(STEP)
		var duration := Time.get_ticks_usec() - before
		if frame < 0:
			continue

		elapsed[frame] = duration
		var total := 0
		for cape in capes:
			total += cape.submissions
		counts[frame] = total - previous_total
		previous_total = total
		counts_ok = counts_ok and counts[frame] == expected_count

		var check_index := CHECK_FRAMES.find(frame)
		if check_index >= 0 and not lite:
			var frame_samples: Array = []
			for i in CAPES:
				var surface := capes[i].mesh as ArrayMesh
				var arrays := surface.surface_get_arrays(0) if surface.get_surface_count() == 1 else []
				if legacy:
					frame_samples.append(arrays)
				elif not _same_surface(reference[check_index][i], arrays, capes[i].custom_aabb):
					printerr("PF14A 桌面曲面或包围盒不一致 frame=%d cape=%d" % [frame, i])
					geometry_ok = false
			if legacy:
				samples.append(frame_samples)

	# 单件提交次数与模拟时间一起验证，排除总数正确却有披风掉队或摆动变慢。
	var clocks_ok := true
	var expected_per_cape := FRAMES >> 1 if lite else FRAMES
	for i in CAPES:
		counts_ok = counts_ok and capes[i].submissions - initial_counts[i] == expected_per_cape
		clocks_ok = clocks_ok and absf(capes[i]._t - initial_clocks[i] - FRAMES * STEP) <= EPSILON
	if lite:
		for frame in FRAMES:
			print("PF14A lite frame=%d submitted=%d" % [frame, counts[frame]])

	elapsed.sort()
	print("PF14A %s capes=%d frames=%d p50_us=%d p95_us=%d p99_us=%d max_us=%d" % [
		label, CAPES, FRAMES, _percentile(elapsed, 0.50), _percentile(elapsed, 0.95),
		_percentile(elapsed, 0.99), elapsed[-1]])
	# 一次只保留一组网格，避免另一组的渲染改变窗口负载。
	fixture.free()
	return {
		"elapsed": elapsed, "samples": samples, "geometry_ok": geometry_ok,
		"counts_ok": counts_ok, "clocks_ok": clocks_ok,
	}


func _joint(parent: Node3D, offset: Vector3) -> Node3D:
	var joint := Node3D.new()
	parent.add_child(joint)
	joint.position = offset
	return joint


func _pose(capes: Array[BenchCape], frame: int) -> void:
	# 各组重复同一条地面摆动、腾空和转身路线，输入不取真实帧时。
	var now := float(frame) * STEP
	var flying := frame >= 120 and frame < 240
	for i in CAPES:
		var cape := capes[i]
		var phase := now * 2.2 + float(i) * 0.37
		var lift := 1.5 + 0.5 * sin(now * 3.0) if flying else 0.0
		var column := float(i % 6) - 2.5
		var row := floorf(float(i) / 6.0) - 2.0
		cape.root.position = Vector3(column * 2.2 + sin(phase) * 1.1, lift, row * 2.2 + cos(phase))
		cape.root.rotation.y = phase + 0.35 * sin(phase * 2.0)
		cape.upper.rotation.x = 0.22 * sin(phase)
		cape.grounded = not flying


func _same_surface(old: Array, current: Array, bounds: AABB) -> bool:
	if old.size() != Mesh.ARRAY_MAX or current.size() != Mesh.ARRAY_MAX:
		return false
	for slot: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		if old[slot] == null or current[slot] == null:
			return false
		var expected: PackedVector3Array = old[slot]
		var actual: PackedVector3Array = current[slot]
		if expected.size() != Cape.N * 2 or actual.size() != expected.size():
			return false
		for i in actual.size():
			if not actual[i].is_finite() or actual[i].distance_to(expected[i]) > EPSILON:
				return false
			if slot == Mesh.ARRAY_VERTEX and not bounds.has_point(actual[i]):
				return false
	# 连静态流一起读回，确认覆盖范围没有串到颜色、UV 或索引。
	return (old[Mesh.ARRAY_COLOR] == current[Mesh.ARRAY_COLOR]
		and old[Mesh.ARRAY_TEX_UV] == current[Mesh.ARRAY_TEX_UV]
		and old[Mesh.ARRAY_INDEX] == current[Mesh.ARRAY_INDEX])


func _within_tolerance(old: PackedInt64Array, current: PackedInt64Array) -> bool:
	# p50 和 p95 作有 10% 容差的门槛，p99 和最长值留给审查尖刺。
	return (_percentile(current, 0.50) <= _percentile(old, 0.50) * TIME_TOLERANCE
		and _percentile(current, 0.95) <= _percentile(old, 0.95) * TIME_TOLERANCE)


func _percentile(sorted: PackedInt64Array, fraction: float) -> int:
	return sorted[ceili(sorted.size() * fraction) - 1]
