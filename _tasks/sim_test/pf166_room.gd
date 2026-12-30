extends RefCounted
## 在独立世界调用正式石环材质和实例入口。阵列固定、无全局随机数，不改角色、特效根或真实镜头。
const Fx := preload("res://scripts/hero_fx.gd")
const COLORS := [Color(0.4, 0.3, 0.2), Color(0.8, 0.5, 0.3), Color(0.6, 0.45, 0.32)]


static func _live(main: Node, lv: Node, epoch: int) -> bool:
	return is_instance_valid(main) and is_instance_valid(lv) and lv.is_inside_tree() and not lv.is_queued_for_deletion() \
			and main.get("level") == lv and not main.get("_switching") and main.get("_room_round") == epoch


static func _spawn(stage: Node3D, cube: ArrayMesh, count: int) -> int:
	# 与实战的三色循环相同，固定俯视排布便于同包比较画面。主线程计时不含逐实例查重。
	var start := Time.get_ticks_usec()
	for j in 40:
		var pos := Vector3(float(j % 8) * 3.0 - 10.5, float(int(j / 8)) * 3.0 - 6.0, 0.0)
		var slots: Array[StandardMaterial3D] = []
		for i in count:
			var a := TAU * float(i) / float(count)
			var spot := pos + Vector3(cos(a), sin(a), 0.0)
			Fx._ring_block(stage, cube, spot, Vector3.FORWARD, COLORS, i, slots, 0.45)
	return Time.get_ticks_usec() - start


static func _count(stage: Node3D, count: int, refs: Array[WeakRef]) -> int:
	var ids := {}
	for i in stage.get_child_count():
		var n := stage.get_child(i) as MeshInstance3D
		var m := n.material_override as StandardMaterial3D
		var key := m.get_instance_id()
		var seat := int(i / count)
		if not m.albedo_color.is_equal_approx(COLORS[(i % count) % COLORS.size()]) or m.next_pass != null or int(ids.get(key, seat)) != seat:
			return -1
		if not ids.has(key):
			refs.append(weakref(m))
			ids[key] = seat
	return ids.size()


static func run(main: Node, lv: Node, tree: SceneTree) -> Dictionary:
	if not is_instance_valid(main) or not _live(main, lv, int(main.get("_room_round"))):
		return {"valid": false, "reason": "实景未就绪"}
	var epoch := int(main.get("_room_round"))
	var baseline := OS.get_cmdline_user_args().has("--pf166-baseline")
	var count := 8 if Vfx.lite else 12
	var report := {"valid": false, "baseline": baseline, "lite": Vfx.lite, "slots": 40, "blocks": 40 * count}
	var vp := SubViewport.new()
	var refs: Array[WeakRef] = [weakref(vp)]
	vp.own_world_3d = true
	vp.size = Vector2i(320, 200)
	vp.gui_disable_input = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 15.0
	cam.position.z = 25.0
	vp.add_child(cam)
	cam.current = true
	var stage := Node3D.new()
	vp.add_child(stage)
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	Fx.add_box(builder, Vector3.ZERO, Vector3.ONE)
	var cube := builder.commit()
	await tree.process_frame
	await tree.process_frame
	report["spawn_us"] = _spawn(stage, cube, count)
	var times: Array[int] = []
	var last := Time.get_ticks_usec()
	for i in 30:
		await tree.process_frame
		if not _live(main, lv, epoch):
			break
		var now := Time.get_ticks_usec()
		times.append(now - last)
		last = now
	if times.size() == 30:
		times.sort()
		report["p95_us"] = times[28]
		report["peak_us"] = times.back()
		report["draws"] = vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		report["mats"] = _count(stage, count, refs)
		# 读回和资源计数留在采样窗口之后，防止同步栅栏抬高帧时。
		var picture := vp.get_texture().get_image()
		if picture != null and not picture.is_empty() and picture.get_used_rect().has_area():
			report["pixels"] = hash(picture.get_data())
			report.valid = report.mats == (40 * count if baseline else 120) and stage.get_child_count() == 40 * count
	vp.queue_free()
	await tree.process_frame
	await tree.process_frame
	var left := 0
	for ref in refs:
		if ref.get_ref() != null:
			left += 1
	report["left"] = left
	report.valid = report.valid and left == 0 and _live(main, lv, epoch)
	return report
