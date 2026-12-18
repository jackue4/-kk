extends SceneTree
## 窗口模式对照旧版逐次分配和共享池。固定镜头、种子和目标帧率，按真实时间跑同一套连招。

const ACTIVE_US := 10_000_000
const CRATER_US := 200_000
const IDLE_SEC := 3.0
const FRAME_TOLERANCE := 1.10
const TEST_SEED := 707_002
const CHIPS := [Color(0.75, 0.48, 0.32), Color(0.35, 0.58, 0.88)]
const POSITION := Vector3(0.0, 0.9, 0.0)


# 旧版脚本副本，保证基线独立于新版共享的模拟函数。
class LegacyDebris extends MultiMeshInstance3D:
	const Sfx := preload("res://scripts/sfx.gd")
	const GRAV := 22.0
	const MAX_DT := 1.0 / 30.0

	static var _mesh: BoxMesh
	static var total_live := 0
	var _live := 0

	var floor_y := 0.0
	var _p := PackedVector3Array()
	var _v := PackedVector3Array()
	var _w := PackedVector3Array()   # 角速度：轴 * 弧度/秒
	var _q: Array[Basis] = []
	var _s := PackedFloat32Array()
	var _life := PackedFloat32Array()
	var _bounce := PackedInt32Array()
	var _t := 0.0
	var _sound := true


	static func cube_mesh() -> BoxMesh:
		if _mesh == null:
			_mesh = BoxMesh.new()
			_mesh.size = Vector3.ONE
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.85
			_mesh.material = m
		return _mesh


	func _init() -> void:
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		custom_aabb = AABB(Vector3(-2000.0, -50.0, -2000.0), Vector3(4000.0, 200.0, 4000.0))
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = cube_mesh()


	func _alloc(n: int) -> void:
		# 只在原循环内加计数，保留改动前的分配、运动和 MultiMesh 写入。
		total_live += n - _live
		_live = n
		multimesh.instance_count = n
		_p.resize(n)
		_v.resize(n)
		_w.resize(n)
		_s.resize(n)
		_life.resize(n)
		_bounce.resize(n)
		_q.resize(n)
		for i in n:
			_bounce[i] = 0
			_q[i] = Basis(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(), randf() * TAU)


	## 命中碎块：沿 dir 向外喷，带一点向上的初速度
	func burst(pos: Vector3, dir: Vector3, colors: Array, n: int, speed: float, size := 1.0) -> void:
		_alloc(n)
		var d := dir.normalized() if dir.length_squared() > 1e-6 else Vector3.UP
		for i in n:
			var r := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
			_p[i] = pos + r * 0.07
			_v[i] = (d * 0.8 + r * 0.6 + Vector3.UP * 0.55).normalized() * speed * randf_range(0.45, 1.0)
			_w[i] = r.normalized() * randf_range(8.0, 22.0)
			_s[i] = randf_range(0.04, 0.075) * size
			_life[i] = randf_range(0.75, 1.1)
			multimesh.set_instance_color(i, MeshLib.vcol(colors[randi() % colors.size()] as Color))
		_place_all()


	## 方块尘土：贴地向四周滚开，弹得低、消失得快
	func dust(pos: Vector3, n: int, speed: float, size := 1.0) -> void:
		_alloc(n)
		_sound = false
		var cols := [Color(0.66, 0.64, 0.6), Color(0.52, 0.5, 0.47), Color(0.76, 0.74, 0.7), Color(0.6, 0.55, 0.48)]
		for i in n:
			var a := TAU * float(i) / float(n) + randf_range(-0.25, 0.25)
			var h := Vector3(cos(a), 0.0, sin(a))
			_p[i] = Vector3(pos.x, floor_y, pos.z) + h * randf_range(0.15, 0.45) + Vector3(0.0, 0.05, 0.0)
			_v[i] = h * speed * randf_range(0.5, 1.0) + Vector3.UP * randf_range(1.5, 4.5)
			_w[i] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(5.0, 14.0)
			_s[i] = randf_range(0.05, 0.09) * size
			_life[i] = randf_range(0.45, 0.75)
			multimesh.set_instance_color(i, MeshLib.vcol(cols[randi() % cols.size()] as Color))
		_place_all()


	func _place_all() -> void:
		for i in _p.size():
			multimesh.set_instance_transform(i, Transform3D(_q[i].scaled(Vector3.ONE * _s[i]), _p[i]))


	func _process(dt: float) -> void:
		dt = minf(dt, MAX_DT)
		_t += dt
		var alive := 0
		for i in _p.size():
			var life := _life[i]
			if _t >= life:
				multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), _p[i]))
				continue
			alive += 1
			var v := _v[i]
			v.y -= GRAV * dt
			var p := _p[i] + v * dt
			var half := _s[i] * 0.5
			var w := _w[i]
			if p.y < floor_y + half:
				p.y = floor_y + half
				if v.y < -1.2 and _bounce[i] < 1:
					# 触地轻跳一下
					v = Vector3(v.x * 0.6, -v.y * 0.36, v.z * 0.6)
					w *= 0.5
					_bounce[i] += 1
					if _sound:
						_sound = false
						Sfx.play("chip", -13.0, randf_range(0.9, 1.2))
				else:
					var f := exp(-9.0 * dt)
					v = Vector3(v.x * f, 0.0, v.z * f)
					w *= exp(-10.0 * dt)
			_p[i] = p
			_v[i] = v
			_w[i] = w
			var q := _q[i]
			var wl := w.length()
			if wl > 0.01:
				q = q.rotated(w / wl, wl * dt).orthonormalized()
				_q[i] = q
			var k := 1.0 - smoothstep(life - 0.22, life, _t)
			multimesh.set_instance_transform(i, Transform3D(q.scaled(Vector3.ONE * _s[i] * k), p))
		total_live += alive - _live
		_live = alive
		if alive == 0:
			queue_free()


	func _exit_tree() -> void:
		total_live -= _live



func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("PF07B RESULT pass=false reason=window_required")
		quit(1)
		return
	Engine.max_fps = 60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees = Vector3(-55.0, -25.0, 0.0)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0.0, 3.0, 8.0)
	camera.look_at(Vector3(0.0, 0.4, 0.0))
	camera.make_current()
	# 占位钩子让两边同走「已有实际地形坑」分支，排除 7 秒裂纹和埋石对 3 秒回收判定的影响。
	Vfx.terrain_hook = func(_at: Vector3, _radius: float) -> bool: return true
	var pool_first := OS.get_cmdline_user_args().has("--pool-first")
	print("PF07B setup renderer=%s size=%s seed=%d max_fps=%d pool_first=%s" % [
		RenderingServer.get_current_rendering_method(), root.size, TEST_SEED, Engine.max_fps, pool_first])
	var passed := true
	for lite: bool in [false, true]:
		Vfx.lite = lite
		Vfx.lights = not lite
		var legacy: Dictionary
		var pool: Dictionary
		if pool_first:
			pool = await _sample(true)
			legacy = await _sample(false)
		else:
			legacy = await _sample(false)
			pool = await _sample(true)
		var nodes_ok := int(pool["peak_nodes"]) < int(legacy["peak_nodes"]) and int(pool["new_p95"]) < int(legacy["new_p95"])
		var drained := int(legacy["idle_nodes"]) == 0 and int(pool["idle_nodes"]) == 1 and bool(pool["drained"])
		var capacity := Vfx.DEBRIS_CAP_LITE if lite else Vfx.DEBRIS_CAP_DESKTOP
		var counts_ok := int(legacy["peak_live"]) > capacity and int(pool["peak_live"]) == capacity
		var timing_ok := true
		for key: String in ["p50_ms", "p95_ms", "p99_ms", "longest_ms"]:
			timing_ok = timing_ok and float(pool[key]) <= float(legacy[key]) * FRAME_TOLERANCE
		var gate_ok := await _check_gate()
		var lifecycle_ok := await _check_pool(capacity, camera)
		passed = passed and nodes_ok and drained and counts_ok and timing_ok and gate_ok and lifecycle_ok
		print("PF07B tier=%s nodes=%s drained=%s counts=%s timing_10pct=%s gate=%s lifecycle=%s" % [
			"lite" if lite else "desktop", nodes_ok, drained, counts_ok, timing_ok, gate_ok, lifecycle_ok])
	Vfx.root = null
	Vfx.terrain_hook = Callable()
	print("PF07B RESULT pass=%s tolerance=%.0f%%" % [passed, (FRAME_TOLERANCE - 1.0) * 100.0])
	quit(0 if passed else 1)


func _make_fx_root() -> Node3D:
	var holder := Node3D.new()
	root.add_child(holder)
	Vfx.root = holder
	return holder


func _emit_combo(pooled: bool, with_crater: bool) -> void:
	for i in 3:
		var at := POSITION + Vector3(0.65 * float(i - 1), 0.0, 0.0)
		if pooled:
			Vfx.debris(at, Vector3.RIGHT, CHIPS)
		else:
			_legacy_debris(at, Vector3.RIGHT, CHIPS, 8, 5.0, 1.0)
	if pooled:
		Vfx.dust(Vector3.ZERO)
		if with_crater:
			Vfx.crater(Vector3.ZERO)
	else:
		var dust := LegacyDebris.new()
		Vfx.root.add_child(dust)
		dust.dust(Vector3.ZERO, 12, 4.0)
		if with_crater:
			_legacy_crater(Vector3.ZERO)


func _sample(pooled: bool) -> Dictionary:
	# 各路径先画一次，等渲染结束再丢掉预热节点，避免首次着色器编译污染计时。
	var prime := _make_fx_root()
	_emit_combo(pooled, true)
	await RenderingServer.frame_post_draw
	prime.free()
	var holder := _make_fx_root()
	await process_frame
	seed(TEST_SEED)
	var frame_ms := PackedFloat64Array()
	var nodes_created := PackedInt32Array()
	var peak_nodes := 0
	var peak_live := 0
	var craters := 0
	var start := Time.get_ticks_usec()
	var now := start
	var next_crater := start
	while now - start < ACTIVE_US:
		var with_crater := now >= next_crater
		if with_crater:
			next_crater += CRATER_US
			craters += 1
		var before := holder.get_child_count()
		_emit_combo(pooled, with_crater)
		var after := holder.get_child_count()
		nodes_created.append(after - before)
		peak_nodes = maxi(peak_nodes, after)
		var live_count := LegacyDebris.total_live if not pooled else (Vfx._debris_pool.live if is_instance_valid(Vfx._debris_pool) else 0)
		peak_live = maxi(peak_live, live_count)
		await process_frame
		var next := Time.get_ticks_usec()
		frame_ms.append(float(next - now) / 1000.0)
		now = next
	await create_timer(IDLE_SEC, true, false, true).timeout
	frame_ms.sort()
	nodes_created.sort()
	var drained := LegacyDebris.total_live == 0
	if pooled:
		var pool := Vfx._debris_pool
		drained = is_instance_valid(pool) and pool.live == 0 and pool.multimesh.visible_instance_count == 0
	var stats := {
		"frames": frame_ms.size(), "craters": craters, "peak_nodes": peak_nodes,
		"idle_nodes": holder.get_child_count(), "new_p95": nodes_created[_percentile_index(nodes_created.size(), 0.95)],
		"p50_ms": frame_ms[_percentile_index(frame_ms.size(), 0.50)],
		"p95_ms": frame_ms[_percentile_index(frame_ms.size(), 0.95)],
		"p99_ms": frame_ms[_percentile_index(frame_ms.size(), 0.99)],
		"longest_ms": frame_ms[-1], "peak_live": peak_live,
		"drained": drained,
	}
	print("PF07B tier=%s mode=%s %s" % ["lite" if Vfx.lite else "desktop", "pool" if pooled else "legacy", stats])
	holder.free()
	return stats


func _percentile_index(count: int, p: float) -> int:
	return clampi(ceili(float(count) * p) - 1, 0, count - 1)


func _check_gate() -> bool:
	var holder := _make_fx_root()
	var ok := true
	for frame_count in [1, 5]:
		await create_timer(0.12, true, false, true).timeout
		var times: Array[int] = []
		var ranks: Array[int] = []
		var counts: Array[int] = []
		var crossed_frame := false
		for i in 10:
			if frame_count == 5 and i > 0 and i % 2 == 0:
				await process_frame
			var before := holder.get_child_count()
			Vfx.impact(POSITION, Vector3.RIGHT, Color.CORNFLOWER_BLUE, 0)
			if Vfx._hit_times.is_empty():
				holder.free()
				return false
			var rank := Vfx._hit_times.size() - Vfx._hit_head - 1
			var stamp: int = Vfx._hit_times.back()
			# 用十次调用的时间戳独立算期望名次，慢帧超过 100 ms 也按真实过期处理。
			var expected := 0
			for previous in times:
				if stamp - previous < 100_000:
					expected += 1
			var created := holder.get_child_count() - before
			var limit := 2 if Vfx.lite else 7
			ok = ok and rank == expected and ((created == 2) == (expected >= limit))
			if frame_count == 5 and i > 0 and i % 2 == 0 and rank > 0:
				crossed_frame = true
			times.append(stamp)
			ranks.append(rank)
			counts.append(created)
		ok = ok and (frame_count == 1 or crossed_frame)
		print("PF07B gate tier=%s frames=%d ranks=%s created=%s span_us=%d" % [
			"lite" if Vfx.lite else "desktop", frame_count, ranks, counts, times[-1] - times[0]])
	# 让第一发过期，同时保留第二发；整段重置窗口也会被这组命中识别出来。
	var rolling_ok := await _check_partial_window()
	holder.free()
	return ok and rolling_ok


func _check_partial_window() -> bool:
	await create_timer(0.12, true, false, true).timeout
	Vfx.impact(POSITION, Vector3.RIGHT, Color.CORNFLOWER_BLUE, 0)
	if Vfx._hit_times.is_empty():
		return false
	var oldest: int = Vfx._hit_times.back()
	await create_timer(0.060, true, false, true).timeout
	Vfx.impact(POSITION, Vector3.RIGHT, Color.CORNFLOWER_BLUE, 0)
	var recent: int = Vfx._hit_times.back()
	await create_timer(0.052, true, false, true).timeout
	Vfx.impact(POSITION, Vector3.RIGHT, Color.CORNFLOWER_BLUE, 0)
	var newest: int = Vfx._hit_times.back()
	var rank := Vfx._hit_times.size() - Vfx._hit_head - 1
	var pass_window := newest - oldest >= 100_000 and newest - recent < 100_000 and rank == 1
	print("PF07B sliding tier=%s rank=%d span_us=%d recent_us=%d pass=%s" % [
		"lite" if Vfx.lite else "desktop", rank, newest - oldest, newest - recent, pass_window])
	return pass_window


func _check_pool(capacity: int, camera: Camera3D) -> bool:
	var previous := _make_fx_root()
	Vfx.debris(camera.global_position + Vector3.RIGHT * 141.0, Vector3.UP, CHIPS)
	var ok := previous.get_child_count() == 0
	Vfx.crater(Vector3.ZERO)
	var pool := Vfx._debris_pool
	if not is_instance_valid(pool):
		previous.free()
		return false
	ok = ok and pool.get_parent() == previous and pool.live == (25 if Vfx.lite else 50)
	Vfx.debris(POSITION, Vector3.UP, CHIPS, capacity)
	var oldest := pool._ring[pool._first]
	Vfx.dust(Vector3.ZERO, 1)
	ok = ok and pool.live == capacity and pool._burst_ids[oldest] == 0 and pool._ring[pool._first] != oldest
	var next := _make_fx_root()
	# 上一个根节点仍在树里，让池自己在发现换根后退场。
	await process_frame
	await process_frame
	ok = ok and not is_instance_valid(pool)
	Vfx.dust(Vector3.ZERO, 1)
	ok = ok and Vfx._debris_pool.get_parent() == next and Vfx._debris_pool.live == 1
	previous.free()
	next.free()
	var wind := Vfx.wind_stream(Color.WHITE)
	ok = ok and (wind == null) == (Vfx.lite or not Vfx.USE_GPU_TRAILS)
	if wind != null:
		wind.free()
	return ok


func _legacy_debris(pos: Vector3, dir: Vector3, colors: Array, amount: int, speed: float, size: float) -> void:
	var burst := LegacyDebris.new()
	Vfx.root.add_child(burst)
	burst.burst(pos, dir, colors, amount, speed, size)


# 旧砸地仍新建七组碎块，其他表现调用现有的同一套函数，便于比较节点成本。
func _legacy_crater(pos: Vector3, power := 1.0) -> void:
	var rock: Array = [Color(0.42, 0.43, 0.47), Color(0.32, 0.33, 0.37), Color(0.55, 0.55, 0.58), Color(0.25, 0.26, 0.3)]
	_legacy_debris(pos + Vector3(0.0, 0.3, 0.0), Vector3.UP, rock, int(26.0 * power), 9.0 * power, 1.9)
	var a0 := randf() * TAU
	for i in 6:
		var a := a0 + TAU * float(i) / 6.0
		var o := Vector3(cos(a), 0.0, sin(a)) * 1.6 * power
		_legacy_debris(pos + o + Vector3(0.0, 0.2, 0.0), o.normalized() + Vector3.UP * 1.6, rock, 4, 6.0 * power, 1.5)
	var ring := Vfx._sprite(pos + Vector3(0.0, 0.07, 0.0), Color(1.0, 0.97, 0.9), 1, 0.5, false)
	ring.rotation.x = -PI * 0.5
	Vfx._fade(ring, Vector3.ONE * 6.5 * power, 0.55)
	Vfx.line_sparks(pos + Vector3(0.0, 0.2, 0.0), Vector3.UP, Color(0.9, 0.88, 0.8), 16, 13.0 * power, 50.0, 0.5)
	# 地形真的被砸出坑时，不再贴假的裂纹和半埋的石块（会悬在坑上面）
	if not Vfx.quake(pos, 2.6 + 1.8 * power):
		Vfx.ground_break(pos, power)
