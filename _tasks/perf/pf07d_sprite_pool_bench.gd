extends SceneTree
## 在同一窗口对照命中与下砸的面片分配，沿用 PF-07b 的真实时间命中闸。

const ACTIVE_US := 10_000_000
const SLAM_US := 300_000
const IDLE_SECONDS := 3.0
const FRAME_TOLERANCE := 1.10
const TEST_SEED := 707_004
const HIT_AT := Vector3(0.0, 1.0, 0.0)
const HIT_COLOR := Color(0.37, 0.66, 1.0)
const SLAM_COLOR := Color(1.0, 0.63, 0.31)


class AllocationCounts extends RefCounted:
	var meshes := {}
	var materials := {}


	func on_added(node: Node, host: Node3D) -> void:
		if node.get_parent() != host or not node is MeshInstance3D:
			return
		# 换父节点也可能触发 node_added，按实例 ID 只数首次出现的节点和材质。
		var mesh := node as MeshInstance3D
		meshes[mesh.get_instance_id()] = true
		if mesh.material_override is ShaderMaterial:
			materials[mesh.material_override.get_instance_id()] = true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("PF07D RESULT pass=false reason=window_required")
		quit(1)
		return
	Engine.max_fps = 60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0.0, 3.0, 8.0)
	camera.look_at(Vector3(0.0, 0.7, 0.0))
	camera.make_current()
	var pool_first := OS.get_cmdline_user_args().has("--pool-first")
	print("PF07D setup engine=%s renderer=%s size=%s seed=%d max_fps=%d pool_first=%s" % [
		Engine.get_version_info()["string"], RenderingServer.get_current_rendering_method(),
		root.size, TEST_SEED, Engine.max_fps, pool_first])

	var passed := true
	for lite: bool in [false, true]:
		Vfx.lite = lite
		Vfx.lights = not lite
		var baseline: Dictionary
		var pooled: Dictionary
		if pool_first:
			pooled = await _sample(true)
			baseline = await _sample(false)
		else:
			baseline = await _sample(false)
			pooled = await _sample(true)
		var alloc_ok := int(pooled["new_mesh_p95"]) < int(baseline["new_mesh_p95"]) \
				and int(pooled["new_material_p95"]) < int(baseline["new_material_p95"])
		var drained := int(baseline["idle_nodes"]) == 0 and int(pooled["idle_active"]) == 0 \
				and bool(pooled["pool_drained"])
		var timing_ok := true
		for metric: String in ["p50_ms", "p95_ms", "p99_ms", "longest_ms"]:
			timing_ok = timing_ok and float(pooled[metric]) <= float(baseline[metric]) * FRAME_TOLERANCE
		var lifecycle_ok := await _check_lifecycle()
		var capacity_ok := await _check_capacity(Vfx.SPRITE_CAP_LITE if lite else Vfx.SPRITE_CAP_DESKTOP)
		passed = passed and alloc_ok and drained and timing_ok and lifecycle_ok and capacity_ok
		print("PF07D tier=%s alloc=%s drained=%s timing_10pct=%s lifecycle=%s capacity=%s" % [
			"lite" if lite else "desktop", alloc_ok, drained, timing_ok, lifecycle_ok, capacity_ok])

	Vfx.root = null
	print("PF07D RESULT pass=%s tolerance=%.0f%%" % [passed, (FRAME_TOLERANCE - 1.0) * 100.0])
	quit(0 if passed else 1)


func _make_fx_root() -> Node3D:
	var host := Node3D.new()
	root.add_child(host)
	Vfx.root = host
	return host


func _emit_combo(with_slam: bool) -> void:
	Vfx.impact(HIT_AT + Vector3.LEFT * 0.4, Vector3.RIGHT, HIT_COLOR, 2)
	Vfx.impact(HIT_AT + Vector3.RIGHT * 0.4, Vector3.LEFT, SLAM_COLOR, 4)
	if with_slam:
		Vfx.dun_slam(Vector3.ZERO, SLAM_COLOR)


func _sample(pooled: bool) -> Dictionary:
	Vfx._sprite_pool_enabled = pooled
	# 先让这一分支画一帧，再用全新的特效根和固定种子开始计时，排除首次着色器编译。
	var prime := _make_fx_root()
	_emit_combo(true)
	await RenderingServer.frame_post_draw
	prime.free()
	var host := _make_fx_root()
	await process_frame
	seed(TEST_SEED)

	var counts := AllocationCounts.new()
	var on_add := counts.on_added.bind(host)
	node_added.connect(on_add)
	var frame_ms := PackedFloat64Array()
	var new_meshes := PackedInt32Array()
	var new_materials := PackedInt32Array()
	var peak_nodes := 0
	var peak_active := 0
	var slams := 0
	var start := Time.get_ticks_usec()
	var now := start
	var next_slam := start
	while now - start < ACTIVE_US:
		var with_slam := now >= next_slam
		if with_slam:
			# 降帧也只在这一帧补放一次，避免一帧集中播放过去的下砸。
			next_slam = now + SLAM_US - (now - start) % SLAM_US
			slams += 1
		var meshes_before := counts.meshes.size()
		var materials_before := counts.materials.size()
		_emit_combo(with_slam)
		new_meshes.append(counts.meshes.size() - meshes_before)
		new_materials.append(counts.materials.size() - materials_before)
		var shelf := Vfx._sprite_pool
		var has_pool := is_instance_valid(shelf)
		var direct := host.get_child_count()
		# Vfx 根的普通枚举跳过内部容器，峰值须另计容器和空闲面片。
		peak_nodes = maxi(peak_nodes, direct + (1 + shelf.get_child_count() if has_pool else 0))
		peak_active = maxi(peak_active, direct)
		await process_frame
		var next := Time.get_ticks_usec()
		frame_ms.append(float(next - now) / 1000.0)
		now = next

	node_added.disconnect(on_add)
	await create_timer(IDLE_SECONDS, true, false, true).timeout
	var shelf := Vfx._sprite_pool
	var has_pool := is_instance_valid(shelf)
	var idle_free := shelf.get_child_count() if has_pool else 0
	var idle_active := host.get_child_count()
	frame_ms.sort()
	new_meshes.sort()
	new_materials.sort()
	var stats := {
		"frames": frame_ms.size(), "slams": slams, "peak_nodes": peak_nodes, "peak_active": peak_active,
		"idle_nodes": idle_active + (1 + idle_free if has_pool else 0), "idle_active": idle_active, "idle_free": idle_free,
		"pool_drained": has_pool and _all_parked(shelf, idle_free) and idle_free > 0,
		"new_mesh_p95": new_meshes[_percentile_index(new_meshes.size(), 0.95)],
		"new_material_p95": new_materials[_percentile_index(new_materials.size(), 0.95)],
		"p50_ms": frame_ms[_percentile_index(frame_ms.size(), 0.50)],
		"p95_ms": frame_ms[_percentile_index(frame_ms.size(), 0.95)],
		"p99_ms": frame_ms[_percentile_index(frame_ms.size(), 0.99)],
		"longest_ms": frame_ms[-1],
	}
	print("PF07D tier=%s mode=%s %s" % ["lite" if Vfx.lite else "desktop", "pool" if pooled else "baseline", stats])
	host.free()
	return stats


func _percentile_index(count: int, p: float) -> int:
	return clampi(ceili(float(count) * p) - 1, 0, count - 1)


func _all_parked(pool: Vfx.SpritePool, count: int) -> bool:
	if pool.size != count or pool.get_child_count() != count or count > pool.capacity or pool.visible:
		return false
	for child in pool.get_children():
		var slot := child as Vfx.SpriteSlot
		if slot == null or slot.tween != null or slot.visible or slot.is_queued_for_deletion():
			return false
	return true


func _check_lifecycle() -> bool:
	var previous := _make_fx_root()
	previous.position = Vector3(-2.0, 0.25, 1.0)
	Vfx._sprite_pool_enabled = false
	var reference := Vfx._transient_sprite(HIT_AT, HIT_COLOR, 1, 0.35, true)
	Vfx._sprite_pool_enabled = true
	var first := Vfx._transient_sprite(Vector3.ZERO, SLAM_COLOR, 3, 1.5, false) as Vfx.SpriteSlot
	var sibling := Vfx._transient_sprite(Vector3.ZERO, SLAM_COLOR, 2, 0.5, false) as Vfx.SpriteSlot
	var old_pool := Vfx._sprite_pool
	var first_material := first.material_override as ShaderMaterial
	var sibling_material := sibling.material_override as ShaderMaterial
	var independent := first_material != sibling_material
	first.rotation = Vector3(0.3, 0.6, 0.7)
	Vfx._fade(first, Vector3.ONE * 2.0, 0.02)
	var stale := first.recycle.bind(first.tween.get_instance_id())
	await create_timer(0.12, true, false, true).timeout

	# 重放首次完成回调，分别检查空闲和重新租出后都没有多一次回收。
	var parked_ok := old_pool.size == 2 and old_pool.get_child_count() == 1 and first.get_parent() == old_pool
	stale.call()
	parked_ok = parked_ok and old_pool.get_child_count() == 1 and first.tween == null and not first.visible
	independent = independent and is_equal_approx(float(sibling_material.get_shader_parameter("alpha")), 1.0)
	var reused := Vfx._transient_sprite(HIT_AT, HIT_COLOR, 1, 0.35, true) as Vfx.SpriteSlot
	var material := reused.material_override as ShaderMaterial
	var reference_material := reference.material_override as ShaderMaterial
	var reset_ok := reused == first and material == first_material and reused.visible \
			and reused.global_transform.is_equal_approx(reference.global_transform)
	for param: String in ["color", "alpha", "mode", "billboard"]:
		reset_ok = reset_ok and material.get_shader_parameter(param) == reference_material.get_shader_parameter(param)
	Vfx._fade(reused, Vector3.ONE, 0.22)
	var current_tween := reused.tween
	stale.call()
	var stale_ok := reused.tween == current_tween and reused.get_parent() == previous and old_pool.get_child_count() == 0
	Vfx._fade(sibling, Vector3.ONE, 0.3)
	var stopped := sibling.tween
	sibling.recycle(stopped.get_instance_id())
	var killed_ok := not stopped.is_valid() and sibling.get_parent() == old_pool

	# 保留旧根和仍在播放的槽，确认换根会清掉空闲槽，旧补间结束也不会污染新池。
	var next := _make_fx_root()
	var new_slot := Vfx._transient_sprite(HIT_AT, HIT_COLOR, 0, 0.4)
	var new_pool := Vfx._sprite_pool
	Vfx._fade(new_slot, Vector3.ONE, 0.02)
	await create_timer(0.55, true, false, true).timeout
	var switched_ok := is_instance_valid(previous) and not is_instance_valid(old_pool) \
			and not is_instance_valid(sibling) and not is_instance_valid(reused) \
			and new_pool.get_parent() == next and _all_parked(new_pool, 1)
	previous.free()
	next.free()
	print("PF07D lifecycle unique_material=%s reset=%s parked=%s stale=%s killed=%s switched=%s" % [
		independent, reset_ok, parked_ok, stale_ok, killed_ok, switched_ok])
	return independent and reset_ok and parked_ok and stale_ok and killed_ok and switched_ok


func _check_capacity(capacity: int) -> bool:
	var host := _make_fx_root()
	for i in capacity:
		var mi := Vfx._transient_sprite(HIT_AT, HIT_COLOR, 0, 0.3)
		Vfx._fade(mi, Vector3.ONE, 0.02)
	var pool := Vfx._sprite_pool
	var overflow := Vfx._transient_sprite(HIT_AT, HIT_COLOR, 0, 0.3)
	var overflow_ok := pool.size == capacity and pool.capacity == capacity and not overflow is Vfx.SpriteSlot
	Vfx._fade(overflow, Vector3.ONE, 0.02)
	var external := [
		Vfx._sprite(HIT_AT, HIT_COLOR, 0, 0.3),
		Vfx.persistent_sprite(HIT_COLOR, 2),
		Vfx.marker_sprite(HIT_COLOR, 1, 0.3),
		Vfx._streak(HIT_AT, Vector3.RIGHT, HIT_COLOR, 0.45, 0.15),
	]
	var external_ok := true
	for mi: MeshInstance3D in external:
		external_ok = external_ok and not mi is Vfx.SpriteSlot and mi.get_parent() == host
		Vfx._fade(mi, Vector3.ONE, 0.02)
	await create_timer(0.12, true, false, true).timeout
	overflow_ok = overflow_ok and not is_instance_valid(overflow) and _all_parked(pool, capacity)
	for mi in external:
		external_ok = external_ok and not is_instance_valid(mi)

	# 模拟预热回收标记：即使空闲槽还在树里，也不能把待删除节点再次借出。
	var removed := pool.get_child(-1)
	removed.queue_free()
	var fallback := Vfx._transient_sprite(HIT_AT, HIT_COLOR, 0, 0.3)
	var cleanup_ok := fallback != removed and not fallback.is_queued_for_deletion()
	Vfx._fade(fallback, Vector3.ONE, 0.02)
	await create_timer(0.12, true, false, true).timeout
	cleanup_ok = cleanup_ok and not is_instance_valid(removed) and _all_parked(pool, capacity - 1)
	host.free()
	print("PF07D capacity slots=%d overflow=%s external=%s cleanup=%s" % [
		capacity, overflow_ok, external_ok, cleanup_ok])
	return overflow_ok and external_ok and cleanup_ok
