extends SceneTree
## 固定采样和相机以隔离网格重建成本。每帧交替前后顺序，读回检查放在计时之外。

const Trail := preload("res://scripts/trail_3d.gd")
const TRAILS := 30
const SAMPLES := 24
const FRAMES := 300
const WARMUP_FRAMES := 12
const CHECK_FRAMES := [0, 60, 120, 180, 240]
const STEP := 1.0 / 60.0
const EPSILON := 0.00001
const TIME_TOLERANCE := 1.10


# 保留旧版 ImmediateMesh 绘制路径，避免基线借用新版缓存或 lite 降档。
class LegacyTrail extends MeshInstance3D:
	var lifetime := 0.5
	var width := 0.1
	var min_px := 0.0
	var taper := 1.0
	var tint := Color.WHITE
	var smooth := 3
	var pts := PackedVector3Array()
	var born := PackedFloat32Array()
	var _im := ImmediateMesh.new()

	func _init() -> void:
		mesh = _im
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func redraw(now: float) -> void:
		var n := pts.size()
		var cam := get_viewport().get_camera_3d()
		_im.clear_surfaces()
		var cpos := cam.global_position
		var cfwd := -cam.global_basis.z
		var px_k := 0.0
		if min_px > 0.0:
			var vh := maxf(get_viewport().get_visible_rect().size.y, 1.0)
			px_k = min_px * 2.0 * tan(deg_to_rad(cam.fov) * 0.5) / vh
		var pbuf := pts
		var us := PackedFloat32Array()
		us.resize(n)
		for j in n:
			us[j] = clampf((now - born[j]) / lifetime, 0.0, 1.0)
		if smooth > 0:
			var sp := PackedVector3Array()
			var su := PackedFloat32Array()
			for j in n - 1:
				var a := pts[maxi(j - 1, 0)]
				var b := pts[j]
				var c := pts[j + 1]
				var d := pts[mini(j + 2, n - 1)]
				for s in smooth + 1:
					var f := float(s) / float(smooth + 1)
					sp.append(b.cubic_interpolate(c, a, d, f))
					su.append(lerpf(us[j], us[j + 1], f))
			sp.append(pts[n - 1])
			su.append(us[n - 1])
			pbuf = sp
			us = su
			n = pbuf.size()
		_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in n:
			var j := n - 1 - i
			var p := pbuf[j]
			var u := us[j]
			var tg := pbuf[mini(j + 1, n - 1)] - pbuf[maxi(j - 1, 0)]
			var side := tg.cross(cpos - p)
			if side.length_squared() < 1e-10:
				side = Vector3.UP
			var full := maxf(width, px_k * maxf((p - cpos).dot(cfwd), 0.1))
			var w := full * 0.5 * smoothstep(0.0, 0.05, u + 0.004) * pow(1.0 - u, taper)
			side = side.normalized() * w
			_im.surface_set_color(tint)
			_im.surface_set_uv(Vector2(u, 0.0))
			_im.surface_add_vertex(p + side)
			_im.surface_set_color(tint)
			_im.surface_set_uv(Vector2(u, 1.0))
			_im.surface_add_vertex(p - side)
		_im.surface_end()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# 用实际渲染器读回两种 Mesh 的提交结果，无头 dummy 后端无法提供同等的几何读回。
	if DisplayServer.get_name() == "headless":
		printerr("PF08C 需要窗口渲染器以读回网格，请去掉 --headless")
		print("PF08C RESULT pass=false renderer=headless")
		quit(1)
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0.0, 6.0, 20.0)
	camera.look_at(Vector3(0.0, 2.0, 0.0))
	camera.make_current()

	var legacy: Array[LegacyTrail] = []
	var current: Array[Trail] = []
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	for i in TRAILS:
		var old := LegacyTrail.new()
		var trail := Trail.new()
		root.add_child(old)
		root.add_child(trail)
		# 停止常规采样，让计时只覆盖相同输入上的绘制，两条路径共用探针材质。
		trail.set_process(false)
		trail.smooth = old.smooth
		trail.width = 0.07 + 0.015 * float(i % 5)
		trail.min_px = 2.2 if i % 2 == 0 else 0.0
		trail.taper = 0.8 + 0.2 * float(i % 4)
		trail.tint = Color(0.23 + 0.02 * i, 0.71, 0.92, 0.81)
		trail.material_override = material
		old.width = trail.width
		old.min_px = trail.min_px
		old.taper = trail.taper
		old.tint = trail.tint
		old.material_override = material
		current.append(trail)
		legacy.append(old)

	var same := true
	var counts_ok := true
	var timing_ok := true
	var saved_lite := Vfx.lite
	for lite: bool in [false, true]:
		Vfx.lite = lite
		var old_us := PackedInt64Array()
		var new_us := PackedInt64Array()
		old_us.resize(FRAMES)
		new_us.resize(FRAMES)
		var old_points := (SAMPLES - 1) * 4 + 1
		var expected_points := (SAMPLES - 1) * 2 + 1 if lite else old_points
		var points := 0
		for frame in range(-WARMUP_FRAMES, FRAMES):
			await process_frame
			var now := float(frame) * STEP
			for i in TRAILS:
				var trail := current[i]
				_set_samples(trail, now, i, SAMPLES)
				legacy[i].pts = trail._pts
				legacy[i].born = trail._born

			var elapsed_old: int
			var elapsed_new: int
			if frame % 2 == 0:
				elapsed_old = _time_old(legacy, now)
				elapsed_new = _time_new(current)
			else:
				elapsed_new = _time_new(current)
				elapsed_old = _time_old(legacy, now)
			if frame < 0:
				continue
			old_us[frame] = elapsed_old
			new_us[frame] = elapsed_new

			if frame in CHECK_FRAMES:
				for i in TRAILS:
					var new_mesh := current[i].mesh as ArrayMesh
					var expected_vertices := expected_points * 2
					var actual_vertices := new_mesh.surface_get_array_len(0) if new_mesh.get_surface_count() == 1 else 0
					points = actual_vertices >> 1
					if actual_vertices != expected_vertices:
						printerr("PF08C lite=%s frame=%d trail=%d vertices=%d expected=%d" % [
							lite, frame, i, actual_vertices, expected_vertices])
						counts_ok = false
					if not lite and not _compare_mesh(legacy[i].mesh, new_mesh, expected_vertices):
						printerr("PF08C desktop frame=%d trail=%d mesh mismatch" % [frame, i])
						same = false

		print("PF08C lite=%s trails=%d frames=%d samples=%d old_points_per_trail=%d new_points_per_trail=%d" % [
			lite, TRAILS, FRAMES, SAMPLES, old_points, points])
		old_us.sort()
		new_us.sort()
		_print_stats("old", old_us)
		_print_stats("new", new_us)
		var within_tolerance := (_percentile(new_us, 0.50) <= _percentile(old_us, 0.50) * TIME_TOLERANCE
			and _percentile(new_us, 0.95) <= _percentile(old_us, 0.95) * TIME_TOLERANCE)
		timing_ok = timing_ok and within_tolerance
		if not within_tolerance:
			printerr("PF08C lite=%s p50/p95 超过旧版的 110%%" % lite)

	var edges_ok := _check_lite_edges(current[0])
	Vfx.lite = saved_lite
	var passed := same and counts_ok and timing_ok and edges_ok
	print("PF08C RESULT pass=%s desktop_equal=%s counts_ok=%s within_10pct=%s lite_edges_ok=%s" % [
		passed, same, counts_ok, timing_ok, edges_ok])
	quit(0 if passed else 1)


func _set_samples(trail: Trail, now: float, index: int, count: int) -> void:
	# 以固定 60 Hz 时间在螺旋线上取样，避免真实帧率改变曲线或年龄。
	trail._time = now
	trail._pts.resize(count)
	trail._born.resize(count)
	var offset := float(index) * 0.37
	var radius := 1.0 + float(index % 6) * 0.27
	for j in count:
		var t := now - float(count - 1 - j) * STEP
		var angle := t * 8.0 + offset
		trail._born[j] = t
		trail._pts[j] = Vector3(
			sin(angle) * radius + float(index % 5) - 2.0,
			1.0 + t * 0.54 + 0.3 * sin(offset),
			cos(angle) * radius)


func _time_old(trails: Array[LegacyTrail], now: float) -> int:
	var before := Time.get_ticks_usec()
	for trail in trails:
		trail.redraw(now)
	return Time.get_ticks_usec() - before


func _time_new(trails: Array[Trail]) -> int:
	var before := Time.get_ticks_usec()
	for trail in trails:
		trail._redraw()
	return Time.get_ticks_usec() - before


func _compare_mesh(old_mesh: Mesh, new_mesh: ArrayMesh, size: int) -> bool:
	if old_mesh.get_surface_count() != 1 or new_mesh.get_surface_count() != 1:
		return false
	if new_mesh.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLE_STRIP:
		return false
	# 两边同时读回渲染器编码后的颜色，避免将原始 tint 与量化后的 RGBA8 混比。
	var old := old_mesh.surface_get_arrays(0)
	var current := new_mesh.surface_get_arrays(0)
	if old.size() != Mesh.ARRAY_MAX or current.size() != Mesh.ARRAY_MAX:
		return false
	for slot: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		if old[slot] == null or current[slot] == null:
			return false
		if old[slot].size() != size or current[slot].size() != size:
			return false
		for i in size:
			var a: Variant = old[slot][i]
			var b: Variant = current[slot][i]
			if not _elements_match(a, b):
				printerr("PF08C slot=%d vertex=%d old=%s new=%s" % [slot, i, a, b])
				return false
	return true


func _elements_match(a: Variant, b: Variant) -> bool:
	if a is Vector3 and b is Vector3:
		var dv: Vector3 = (a - b).abs()
		return maxf(dv.x, maxf(dv.y, dv.z)) <= EPSILON
	if a is Vector2 and b is Vector2:
		var duv: Vector2 = (a - b).abs()
		return maxf(duv.x, duv.y) <= EPSILON
	if a is Color and b is Color:
		var dc: Color = a - b
		return maxf(maxf(absf(dc.r), absf(dc.g)), maxf(absf(dc.b), absf(dc.a))) <= EPSILON
	return false


func _check_lite_edges(trail: Trail) -> bool:
	# 常态 24 点触不到上限，补测有插值和无插值的超限路径及较短拖尾恢复。
	trail.lifetime = 2.0
	var trail_mesh := trail.mesh as ArrayMesh
	for test: Array in [[40, 3, 64], [80, 0, 64], [24, 0, 24]]:
		var raw_count: int = test[0]
		var expected: int = test[2]
		trail.smooth = test[1]
		_set_samples(trail, 2.0, 0, raw_count)
		trail._redraw()
		if trail_mesh.get_surface_count() != 1 or trail_mesh.surface_get_array_len(0) != expected * 2:
			printerr("PF08C lite cap raw=%d smooth=%d expected=%d" % test)
			return false
		var arrays := trail_mesh.surface_get_arrays(0)
		if arrays.size() != Mesh.ARRAY_MAX or arrays[Mesh.ARRAY_TEX_UV] == null:
			return false
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var oldest_u := (trail._time - trail._born[0]) / trail.lifetime
		if uvs.size() != expected * 2 or absf(uvs[0].x) > EPSILON or absf(uvs[-1].x - oldest_u) > EPSILON:
			printerr("PF08C lite cap 丢失首尾采样年龄")
			return false
		print("PF08C lite edge raw_points=%d smooth=%d draw_points=%d" % test)
	trail.clear()
	trail._redraw()
	return trail_mesh.get_surface_count() == 0


func _print_stats(label: String, elapsed: PackedInt64Array) -> void:
	print("PF08C %s p50_us=%d p95_us=%d p99_us=%d max_us=%d" % [
		label, _percentile(elapsed, 0.50), _percentile(elapsed, 0.95),
		_percentile(elapsed, 0.99), elapsed[-1]])


func _percentile(sorted: PackedInt64Array, fraction: float) -> int:
	return sorted[ceili(sorted.size() * fraction) - 1]
