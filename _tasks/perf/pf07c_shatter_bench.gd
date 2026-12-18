extends SceneTree
## 用同一窗口、模型、种子对照两版碎裂，另量资源查询和隐藏血条的开销。

const Shatter := preload("res://scripts/voxel_shatter.gd")
const Kit := preload("res://scripts/kit_base.gd")
const RaidMob := preload("res://scripts/raid_mob.gd")
const SOURCES := 20
const WAVES := 4
const WAVE_INTERVAL_FRAMES := 12
const FRAME_SAMPLES := 120
const MOBS := 50
const LOOKUPS := 1000
const LOOKUP_ROUNDS := 7
const TEST_SEED := 707_003
const TOLERANCE := 1.10
const EDGES := [Color(1.0, 0.65, 0.3), Color(0.4, 0.7, 1.0)]


class Allocations extends RefCounted:
	# 池里借出的资源可能在同一波多次出现，按实例 ID 只数首次。
	var nodes := {}
	var materials := {}
	var meshes := {}

	func record(shard: MultiMeshInstance3D) -> int:
		nodes[shard.get_instance_id()] = true
		materials[shard.material_override.get_instance_id()] = true
		var mm := shard.multimesh
		meshes[mm.get_instance_id()] = true
		return mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count

	func totals() -> Vector3i:
		return Vector3i(nodes.size(), materials.size(), meshes.size())


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("PF07C RESULT pass=false reason=window_required")
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 6, 11)
	camera.look_at(Vector3(0, 1, 0))
	camera.make_current()
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees = Vector3(-55, -25, 0)
	var current_first := OS.get_cmdline_user_args().has("--current-first")
	print("PF07C setup engine=%s renderer=%s viewport=%s seed=%d waves=%d samples=%d current_first=%s" % [
		Engine.get_version_info()["string"], RenderingServer.get_current_rendering_method(),
		root.size, TEST_SEED, WAVES, FRAME_SAMPLES, current_first])

	var passed := true
	var desktop_peak := 0
	for lite: bool in [false, true]:
		Vfx.lite = lite
		Vfx.lights = not lite
		var before: Dictionary
		var after: Dictionary
		if current_first:
			after = await _sample(false)
			before = await _sample(true)
		else:
			before = await _sample(true)
			after = await _sample(false)
		var timings_ok := true
		# 最长帧随统计输出，验收只比较分位数。
		for metric: String in ["p50_ms", "p95_ms", "p99_ms"]:
			timings_ok = timings_ok and float(after[metric]) <= float(before[metric]) * TOLERANCE
		var old_alloc: Vector3i = before["new_allocations"]
		var new_alloc: Vector3i = after["new_allocations"]
		var alloc_ok := old_alloc.x == SOURCES * WAVES and new_alloc.x == old_alloc.x 				and new_alloc.y < old_alloc.y and new_alloc.z < old_alloc.z
		var peak := int(after["peak_cubes"])
		var budget_ok := peak <= Shatter.cube_budget() and peak < int(before["peak_cubes"])
		if lite:
			budget_ok = budget_ok and peak * 2 <= desktop_peak
		else:
			desktop_peak = peak
		var emitted_ok := bool(after["all_emitted"]) and bool(after["counts_match"])
		var release_ok := bool(after["cleared"]) and bool(before["cleared"])
		var reuse_ok := await _check_reuse()
		passed = passed and timings_ok and alloc_ok and budget_ok and emitted_ok and release_ok and reuse_ok
		print("PF07C tier=%s timing_10pct=%s allocations=%s budget=%s every_death=%s cleared=%s reuse=%s" % [
			_tier(), timings_ok, alloc_ok, budget_ok, emitted_ok, release_ok, reuse_ok])
	passed = _bench_lookup() and passed
	passed = _bench_mobs() and passed
	print("PF07C RESULT pass=%s tolerance_pct=10" % str(passed).to_lower())
	quit(0 if passed else 1)


func _tier() -> String:
	return "lite" if Vfx.lite else "desktop"


func _make_root() -> Node3D:
	var host := Node3D.new()
	root.add_child(host)
	Vfx.root = host
	return host


func _make_sources(host: Node3D) -> Array[Node3D]:
	var container := Node3D.new()
	host.add_child(container)
	var sources: Array[Node3D] = []
	var box := BoxMesh.new()
	box.size = Vector3(1.8, 2.0, 1.4)
	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.surface_get_arrays(0))
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.36
	capsule.height = 1.5
	var cells := {}
	for x in range(-3, 3):
		for y in range(-5, 6):
			for z in range(-2, 2):
				if absi(x) + absi(z) + absi(y) / 3.0 <= 5.0:
					cells[Vector3i(x, y, z)] = EDGES[1]
	for i in SOURCES:
		var model := Node3D.new()
		model.position = Vector3(float(i % 5 - 2) * 1.65, 1.1, floorf(float(i) / 5.0) * 1.4 - 2.1)
		container.add_child(model)
		var source := MeshInstance3D.new()
		source.mesh = array_mesh if i == 0 else capsule
		# 收集体素要检查树内可见性，使用渲染层隐藏母体以免干扰测量。
		source.layers = 0
		if i >= 10:
			source.set_meta("vox_cells", cells)
			source.set_meta("vox_unit", 0.12)
			source.set_meta("vox_pivot", Vector3.ZERO)
		model.add_child(source)
		sources.append(model)
	return sources


func _emit(model: Node3D, host: Node3D, index: int, legacy: bool) -> MultiMeshInstance3D:
	# 两版沿用 Vfx.shatter 的收集顺序和并发粗化，只量碎裂核心。
	var shard: MultiMeshInstance3D = LegacyShatter.new() if legacy else Shatter.new()
	var edge: Color = EDGES[index % EDGES.size()]
	shard.set("edge", edge)
	host.add_child(shard)
	var active := LegacyShatter.active() if legacy else Shatter.active()
	var source := model.get_child(0) as MeshInstance3D
	if source.has_meta("vox_cells"):
		shard.call("collect_voxels", model, 2 if active < 4 else 3)
		shard.call("add_cube", source.global_transform, 0.18, edge)
	else:
		shard.call("collect_volume", source, edge, 0.11 * (1.5 if active >= 6 else 1.0))
	shard.call("start", source.global_position, Vector3.FORWARD)
	return shard


func _sample(legacy: bool) -> Dictionary:
	# 各档各版从空缓存预热，将先前用例留在池中的资源排除出本轮分配统计。
	Shatter._idle_meshes.clear()
	Shatter._edge_materials.clear()
	var prime := _make_root()
	var prime_sources := _make_sources(prime)
	var allocations := Allocations.new()
	# 各版先画一波预热着色器，并保存已见过的材质及缓冲 ID。
	seed(TEST_SEED)
	for i in SOURCES:
		var shard := _emit(prime_sources[i], prime, i, legacy)
		if shard.multimesh != null and shard.material_override != null:
			allocations.record(shard)
	await RenderingServer.frame_post_draw
	Vfx.root = null
	prime.free()
	var known := allocations.totals()
	var host := _make_root()
	var sources := _make_sources(host)
	await process_frame
	seed(TEST_SEED)

	var frame_ms := PackedFloat64Array()
	var peak := 0
	var all_emitted := true
	var counts_match := true
	var wave_logs: Array[Vector4i] = []
	for frame in FRAME_SAMPLES:
		var begin := Time.get_ticks_usec()
		if frame < WAVES * WAVE_INTERVAL_FRAMES and frame % WAVE_INTERVAL_FRAMES == 0:
			var old := allocations.totals()
			var total := _visible_cubes(host)
			for i in SOURCES:
				var shard := _emit(sources[i], host, i, legacy)
				var emitted := 0
				if shard.multimesh != null and shard.material_override != null:
					emitted = allocations.record(shard)
				all_emitted = all_emitted and emitted > 0
				total = total + emitted if legacy else Shatter._active_cubes
				peak = maxi(peak, total)
			counts_match = counts_match and total == _visible_cubes(host)
			var added := allocations.totals() - old
			wave_logs.append(Vector4i(added.x, added.y, added.z, total))
		await process_frame
		frame_ms.append(float(Time.get_ticks_usec() - begin) / 1000.0)

	Vfx.root = null
	host.free()
	# 离开场景必须归还额度，下一档不能沿用上一轮的占用。
	var cleared := Shatter.active() == 0 and LegacyShatter.active() == 0 and Shatter._active_cubes == 0
	frame_ms.sort()
	var stats := {
		"peak_cubes": peak, "new_allocations": allocations.totals() - known,
		"all_emitted": all_emitted, "counts_match": counts_match, "cleared": cleared,
		"p50_ms": _percentile(frame_ms, 0.50), "p95_ms": _percentile(frame_ms, 0.95),
		"p99_ms": _percentile(frame_ms, 0.99), "longest_ms": frame_ms[-1],
	}
	var mode := "baseline" if legacy else "current"
	for i in wave_logs.size():
		var wave := wave_logs[i]
		print("PF07C tier=%s mode=%s wave=%d new_nodes=%d new_materials=%d new_multimeshes=%d cubes_after=%d" % [
			_tier(), mode, i + 1, wave.x, wave.y, wave.z, wave.w])
	print("PF07C tier=%s mode=%s %s" % [_tier(), mode, stats])
	return stats


func _one_cube(host: Node3D, color: Color) -> Shatter:
	# 擂台的起身特效直接走单块入口，低档也应保留这一块。
	var shard := Shatter.new()
	shard.edge = color
	shard.floor_y = 0.7
	host.add_child(shard)
	shard.add_cube(Transform3D(Basis.IDENTITY, Vector3.UP), 0.05, color)
	shard.start(Vector3.UP, Vector3.DOWN, 0.2)
	return shard


func _check_reuse() -> bool:
	var host := _make_root()
	var first := _one_cube(host, EDGES[0])
	var same_color := _one_cube(host, EDGES[0])
	var other_color := _one_cube(host, EDGES[1])
	var shared := first.material_override == same_color.material_override 			and first.material_override != other_color.material_override
	var mm := first.multimesh
	first.free()
	var next := _one_cube(host, EDGES[0])
	var reused := next.multimesh == mm and next.multimesh != same_color.multimesh
	# 推进这一个碎裂到消融结束，验证自然删除也归还额度。
	next._step(4.0)
	await process_frame
	var released := not is_instance_valid(next) and Shatter._active_cubes == 2
	Vfx.root = null
	host.free()
	return shared and reused and released and Shatter._active_cubes == 0


func _visible_cubes(host: Node3D) -> int:
	var count := 0
	for node in host.get_children():
		var shard := node as MultiMeshInstance3D
		if (shard is Shatter or shard is LegacyShatter) and shard.multimesh != null:
			var mm := shard.multimesh
			count += mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	return count


func _percentile(values: PackedFloat64Array, p: float) -> float:
	return values[clampi(ceili(float(values.size()) * p) - 1, 0, values.size() - 1)]


func _legacy_destruct() -> GDScript:
	if ResourceLoader.exists("res://scripts/destruct.gd"):
		return load("res://scripts/destruct.gd") as GDScript
	return null


func _bench_lookup() -> bool:
	# 暖掉首次加载，各轮交替测 1000 次，并核对返回的是同一脚本。
	var expected := _legacy_destruct()
	var same := expected != null and Kit._destruct() == expected
	var before := PackedFloat64Array()
	var after := PackedFloat64Array()
	for round_index in LOOKUP_ROUNDS:
		for j in 2:
			var legacy := (round_index + j) % 2 == 0
			var matches := 0
			var begin := Time.get_ticks_usec()
			if legacy:
				for i in LOOKUPS:
					matches += int(_legacy_destruct() == expected)
			else:
				for i in LOOKUPS:
					matches += int(Kit._destruct() == expected)
			var elapsed := float(Time.get_ticks_usec() - begin) / 1000.0
			if legacy:
				before.append(elapsed)
			else:
				after.append(elapsed)
			same = same and matches == LOOKUPS
	before.sort()
	after.sort()
	var old_ms := _percentile(before, 0.50)
	var new_ms := _percentile(after, 0.50)
	var passed := same and new_ms <= old_ms * TOLERANCE
	print("PF07C lookup calls=%d rounds=%d baseline_p50_ms=%.4f current_p50_ms=%.4f same=%s pass=%s" % [
		LOOKUPS, LOOKUP_ROUNDS, old_ms, new_ms, same, passed])
	return passed


func _bench_mobs() -> bool:
	var host := Node3D.new()
	root.add_child(host)
	var current := 0
	var baseline := 0
	var barless := true
	for i in MOBS:
		var mob := RaidMob.new()
		mob.def = {"name": "量具小怪", "size": 1.0, "shape": "beast", "ranged": false, "spd": 1.0}
		mob.model_key = "-"
		host.add_child(mob)
		current += _count_nodes(mob)
		barless = barless and mob.get("_bar") == null      # 2026-12-17 raid_mob 的空 _bar 变量连同判空删了
		# 在同样的怪物根下补回旧血条，避免模型差异干扰节点数。
		_add_legacy_bar(mob)
		baseline += _count_nodes(mob)
	host.free()
	var passed := barless and baseline - current == MOBS
	print("PF07C mobs count=%d baseline_nodes=%d current_nodes=%d barless=%s pass=%s" % [
		MOBS, baseline, current, barless, passed])
	return passed


func _count_nodes(node: Node) -> int:
	var n := 1
	for child in node.get_children():
		n += _count_nodes(child)
	return n


func _add_legacy_bar(mob: Node3D) -> void:
	var bar := MeshInstance3D.new()
	var size := maxf(float(mob.get("_size")), 1.0)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.2 * size, 0.09 * size)
	bar.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.95, 0.3, 0.25)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.no_depth_test = true
	bar.material_override = material
	bar.position.y = float(mob.call("top_y")) + 0.35
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.visible = bool(mob.get("boss")) or bool(mob.get("elite"))
	bar.layers = 0
	mob.add_child(bar)


# 保留原碎裂源码作基线，运行时无需增加实验开关。
class LegacyShatter extends MultiMeshInstance3D:
	const SHADER := preload("res://shaders/voxel_dissolve.gdshader")
	const Sfx := preload("res://scripts/sfx.gd")
	const GRAV := 20.0
	const MAX_DT := 1.0 / 30.0
	const WAVE := 0.11          # 裂纹波每米的延迟（秒）

	static var _mesh: BoxMesh
	static var _active := 0     # 同时存在的碎裂数：太多时调用方用更粗的块

	var floor_y := 0.0
	var edge := Color(1.0, 0.45, 0.2)

	var _rest: Array[Transform3D] = []
	var _col := PackedColorArray()
	var _p := PackedVector3Array()
	var _v := PackedVector3Array()
	var _w := PackedVector3Array()
	var _q: Array[Basis] = []
	var _s := PackedFloat32Array()
	var _delay := PackedFloat32Array()
	var _melt := PackedFloat32Array()
	var _mdur := PackedFloat32Array()
	var _seed := PackedFloat32Array()
	var _landed := PackedByteArray()
	var _t := 0.0
	var _chips := 0
	var _embers := 0
	var _melt_at := 0.0
	var _center := Vector3.ZERO


	static func active() -> int:
		return _active


	static func cube_mesh() -> BoxMesh:
		if _mesh == null:
			_mesh = BoxMesh.new()
			_mesh.size = Vector3.ONE
		return _mesh


	func _init() -> void:
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		custom_aabb = AABB(Vector3(-2000.0, -50.0, -2000.0), Vector3(4000.0, 200.0, 4000.0))
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.use_custom_data = true
		multimesh.mesh = cube_mesh()
		var m := ShaderMaterial.new()
		m.shader = SHADER
		material_override = m


	func _enter_tree() -> void:
		_active += 1


	func _exit_tree() -> void:
		_active -= 1


	func add_cube(xf: Transform3D, size: float, color: Color) -> void:
		_rest.append(Transform3D(xf.basis.orthonormalized(), xf.origin))
		_s.append(size)
		_col.append(color)


	## 体素角色：src 下所有带 vox_cells 元数据（见 voxel_hero.gd 的 _part）的可见网格，按 group^3 合块
	func collect_voxels(src: Node3D, group := 2) -> void:
		for n in src.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if not mi.has_meta("vox_cells") or not mi.is_visible_in_tree():
				continue
			var cells: Dictionary = mi.get_meta("vox_cells")
			var unit: float = mi.get_meta("vox_unit")
			var pivot: Vector3 = mi.get_meta("vox_pivot")
			var xf := mi.global_transform
			var sc := xf.basis.get_scale().x
			var chunks := {}
			for k: Vector3i in cells:
				var ck := Vector3i(floori(k.x / float(group)), floori(k.y / float(group)), floori(k.z / float(group)))
				if not chunks.has(ck):
					chunks[ck] = [Vector3.ZERO, 0, cells[k]]
				var e: Array = chunks[ck]
				e[0] += Vector3(k) + Vector3(0.5, 0.5, 0.5)
				e[1] += 1
			var full := float(group * group * group)
			for ck: Vector3i in chunks:
				var e: Array = chunks[ck]
				var cnt: int = e[1]
				var local: Vector3 = (e[0] as Vector3) / float(cnt) - pivot
				var size := unit * group * sc * clampf(pow(float(cnt) / full, 0.33), 0.55, 1.0) * 0.93
				add_cube(Transform3D(xf.basis, xf * (local * unit)), size, e[2])


	## 基本体网格（胶囊 / 球 / 圆柱 / 圆环 / 其它按包围盒）：在体积内按 cell 网格采样
	func collect_volume(mi: MeshInstance3D, color: Color, cell: float) -> void:
		var mesh := mi.mesh
		if mesh == null:
			return
		var box := mesh.get_aabb()
		var xf := mi.global_transform
		var nx := maxi(int(ceil(box.size.x / cell)), 1)
		var ny := maxi(int(ceil(box.size.y / cell)), 1)
		var nz := maxi(int(ceil(box.size.z / cell)), 1)
		for ix in nx:
			for iy in ny:
				for iz in nz:
					var p := box.position + Vector3(ix + 0.5, iy + 0.5, iz + 0.5) * cell
					if _inside(mesh, p):
						add_cube(Transform3D(xf.basis, xf * p), cell * 0.92, color)


	static func _inside(mesh: Mesh, p: Vector3) -> bool:
		if mesh is CapsuleMesh:
			var c := mesh as CapsuleMesh
			var hy := maxf(c.height * 0.5 - c.radius, 0.0)
			var q := Vector3(p.x, clampf(p.y, -hy, hy), p.z)
			return p.distance_to(q) <= c.radius
		if mesh is SphereMesh:
			var s := mesh as SphereMesh
			return Vector3(p.x / s.radius, p.y / (s.height * 0.5), p.z / s.radius).length() <= 1.0
		if mesh is CylinderMesh:
			var cy := mesh as CylinderMesh
			var u := clampf(p.y / cy.height + 0.5, 0.0, 1.0)
			return Vector2(p.x, p.z).length() <= lerpf(cy.bottom_radius, cy.top_radius, u)
		if mesh is TorusMesh:
			var t := mesh as TorusMesh
			var mid := (t.inner_radius + t.outer_radius) * 0.5
			var r := (t.outer_radius - t.inner_radius) * 0.5
			return Vector2(Vector2(p.x, p.z).length() - mid, p.y).length() <= r
		return true


	## 开始碎裂：hit 为命中点（裂纹波从这里扫开），dir 为冲击方向，power 冲击强度
	func start(hit: Vector3, dir: Vector3, power := 1.0) -> void:
		var n := _rest.size()
		multimesh.instance_count = n
		_p.resize(n)
		_v.resize(n)
		_w.resize(n)
		_q.resize(n)
		_delay.resize(n)
		_melt.resize(n)
		_mdur.resize(n)
		_seed.resize(n)
		_landed.resize(n)
		_center = Vector3.ZERO
		for i in n:
			_center += _rest[i].origin
		_center /= maxf(float(n), 1.0)
		var d := Vector3(dir.x, 0.0, dir.z)
		d = d.normalized() if d.length_squared() > 1e-4 else Vector3.ZERO
		_melt_at = INF
		for i in n:
			var p := _rest[i].origin
			_p[i] = p
			_q[i] = _rest[i].basis
			var hd := p.distance_to(hit)
			_delay[i] = hd * WAVE + randf() * 0.03
			var out := Vector3(p.x - _center.x, 0.0, p.z - _center.z)
			out = out.normalized() if out.length_squared() > 1e-4 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
			var near := 1.0 / (1.0 + hd * 1.5)
			_v[i] = (out * randf_range(0.6, 2.4) + d * randf_range(0.8, 3.2) * (0.6 + near)) * power \
					+ Vector3.UP * randf_range(0.3, 2.6) * power
			_w[i] = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(3.0, 11.0)
			_melt[i] = _delay[i] + randf_range(0.6, 1.15) + clampf(p.y - floor_y, 0.0, 2.5) * 0.12
			_mdur[i] = randf_range(0.5, 0.85)
			_melt_at = minf(_melt_at, _melt[i])
			_seed[i] = randf()
			_landed[i] = 0
			multimesh.set_instance_color(i, MeshLib.vcol(_col[i]))
		mat_edge(edge)
		_step(0.0)


	func mat_edge(c: Color) -> void:
		(material_override as ShaderMaterial).set_shader_parameter("edge_color", c)


	func _process(dt: float) -> void:
		_step(minf(dt, MAX_DT))


	func _step(dt: float) -> void:
		_t += dt
		var alive := false
		for i in _p.size():
			var m := clampf((_t - _melt[i]) / _mdur[i], 0.0, 1.0)
			if m >= 1.0:
				multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), _p[i]))
				continue
			alive = true
			var size := _s[i]
			var crack := 0.0
			var since := _t - _delay[i]
			if since < 0.0:
				# 还没崩开：原位不动，裂纹光快到时先亮起来
				crack = smoothstep(-0.12, 0.0, since)
				multimesh.set_instance_transform(i, Transform3D(_q[i].scaled(Vector3.ONE * size), _p[i]))
				multimesh.set_instance_custom_data(i, Color(0.0, _seed[i], crack, 0.0))
				continue
			crack = 1.0 - smoothstep(0.0, 0.25, since)
			var v := _v[i]
			var w := _w[i]
			v.y -= GRAV * dt * (1.0 - m)
			if m > 0.0:
				# 消融中：速度散掉，往上飘一点
				var f := exp(-6.0 * dt)
				v = Vector3(v.x * f, lerpf(v.y, 0.7, 1.0 - exp(-5.0 * dt)), v.z * f)
			var p := _p[i] + v * dt
			var half := size * 0.5
			if p.y < floor_y + half:
				p.y = floor_y + half
				if v.y < -1.5 and _landed[i] < 2:
					v = Vector3(v.x * 0.55, -v.y * 0.32, v.z * 0.55)
					w *= 0.5
					_landed[i] += 1
					if _chips < 3:
						_chips += 1
						Sfx.play("chip", -11.0 - 3.0 * _chips, randf_range(0.8, 1.15))
				else:
					var f2 := exp(-10.0 * dt)
					v = Vector3(v.x * f2, maxf(v.y, 0.0), v.z * f2)
					w *= exp(-12.0 * dt)
			_p[i] = p
			_v[i] = v
			_w[i] = w
			var q := _q[i]
			var wl := w.length()
			if wl > 0.01 and dt > 0.0:
				q = q.rotated(w / wl, wl * dt).orthonormalized()
				_q[i] = q
			var k := 1.0 - 0.45 * m * m
			multimesh.set_instance_transform(i, Transform3D(q.scaled(Vector3.ONE * size * k), p))
			multimesh.set_instance_custom_data(i, Color(m, _seed[i], crack, 0.0))
		# 消融开始后，碎块堆上方飘起两拨余烬细丝
		if _embers < 2 and _t >= _melt_at + 0.15 + 0.35 * _embers:
			_embers += 1
			var c := Vector3(_center.x, floor_y + 0.35, _center.z)
			Vfx.ribbon_burst(c, Vector3.UP, edge, 7, 3.5, 55.0, 0.9, Vector3(0, 1.5, 0))
		if not alive:
			queue_free()
