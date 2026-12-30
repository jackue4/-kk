extends RefCounted
## 房间只测离树建实例和真实剑气表现。不得改真实角色、档案、Vfx 根、相机、联网出招或冷却。

const SWORD := "res://scripts/heroes/kit_canghong3.gd"
const Warm := preload("res://scripts/warmup.gd")


static func _live(main: Node, lv: Node) -> bool:
	return is_instance_valid(main) and is_instance_valid(lv) and lv.is_inside_tree() and not lv.is_queued_for_deletion() \
			and main.get("level") == lv and not main.get("_switching") and is_instance_valid(Vfx.root) and Vfx.root.is_inside_tree()


static func _cast(script: GDScript, viewport: SubViewport, tree: SceneTree) -> Dictionary:
	# 保留原根的缓存和精灵池。同步生成后仅把这一步的网格移入隔离视口，波本身留在原树，
	# 否则重挂时它的退树回调会提前释放拖尾。quiet 保证不触发判中、音效、地形或镜头扰动。
	var fx := Vfx.root
	var first := fx.get_child_count()
	var start := Time.get_ticks_usec()
	script.call("qi_fx", Vector3(0, 0, -1), Vector3.FORWARD, 0.5, false, false, Color.CYAN, null, Callable(), false, true)
	var sync := Time.get_ticks_usec() - start
	var wave: Node3D
	var pieces: Array[WeakRef] = []
	for i in range(fx.get_child_count() - 1, first - 1, -1):
		var n := fx.get_child(i)
		if n is MeshInstance3D:
			pieces.append(weakref(n))
			n.reparent(viewport)
		elif n.get_script() != null and n.get_script().resource_path == "res://scripts/heroes/cg_wave.gd":
			wave = n as Node3D
			var blade := wave.get("_mi") as MeshInstance3D
			if is_instance_valid(blade):
				pieces.append(weakref(blade))
				blade.reparent(viewport)
				wave.tree_exited.connect(blade.queue_free, CONNECT_ONE_SHOT)
	var setup := Time.get_ticks_usec() - start - sync
	var issued := is_instance_valid(wave) and bool(wave.get("quiet")) and pieces.size() == 4
	var last := start
	var peak := 0
	var distance := 0.0
	var frames := 0
	var intervals := []
	while frames < 6 or is_instance_valid(wave):
		await tree.process_frame
		var now := Time.get_ticks_usec()
		var span := now - last
		last = now
		if frames < 6:
			peak = maxi(peak, span)
			intervals.append(span)
		frames += 1
		if is_instance_valid(wave):
			distance = maxf(distance, float(wave.get("_dist")))
		if now - start > 4000000:
			break
	var finished := not is_instance_valid(wave)
	if not finished:
		wave.queue_free()
	await tree.process_frame
	await tree.process_frame
	for ref in pieces:
		finished = finished and ref.get_ref() == null
	return {"issued": issued, "cleared": finished, "moved": distance, "cast_us": sync, "isolate_us": setup,
			"peak_us": peak, "frames_us": intervals, "valid": issued and finished and distance > 0.0 and frames >= 6}


static func run(main: Node, lv: Node, tree: SceneTree) -> Dictionary:
	if not _live(main, lv):
		return {"valid": false, "reason": "实景未就绪"}
	var player := main.get("player") as Player
	if not is_instance_valid(player) or not player.weapon_open("sword"):
		return {"valid": false, "reason": "本席尚未解锁剑"}
	var before := player.weapon
	var report := {"valid": false, "baseline": OS.get_cmdline_user_args().has("--pf158-baseline"),
			"low_mem": Warm.low_mem, "warm": Warm.hero_stats.duplicate(), "weapon": before, "round": main.get("_room_round"),
			"cached": ResourceLoader.has_cached(SWORD), "casts": []}
	var vp := SubViewport.new()
	var ref: WeakRef = weakref(vp)
	vp.own_world_3d = true
	vp.size = Vector2i(256, 144)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = lv.get_viewport().msaa_3d
	vp.screen_space_aa = lv.get_viewport().screen_space_aa
	vp.gui_disable_input = true
	tree.root.add_child(vp)
	var eye := Camera3D.new()
	var active := lv.get_viewport().get_camera_3d()
	eye.environment = active.environment if active != null and active.environment != null else lv.get_viewport().find_world_3d().environment
	eye.position = Vector3(0, 0, 6)
	vp.add_child(eye)
	eye.current = true
	await tree.process_frame
	await tree.process_frame
	for i in 2:
		if not _live(main, lv) or main.get("_room_round") != report.round:
			break
		var cached := ResourceLoader.has_cached(SWORD)
		var t := Time.get_ticks_usec()
		var script := load(SWORD) as GDScript
		var read := Time.get_ticks_usec() - t
		if script == null:
			break
		t = Time.get_ticks_usec()
		var kit := script.new() as Node
		var instance := Time.get_ticks_usec() - t
		var detached: bool = kit.get_parent() == null and kit.get("_qi_t") == 0.0
		kit.free()
		var row := await _cast(script, vp, tree)
		row.merge({"read_us": read, "cached": cached, "instance_us": instance, "instance_freed": not is_instance_valid(kit)})
		row.valid = row.valid and detached and row.instance_freed
		report.casts.append(row)
		if not row.valid:
			break
	vp.queue_free()
	await tree.process_frame
	await tree.process_frame
	report["released"] = ref.get_ref() == null
	report["cached_after"] = ResourceLoader.has_cached(SWORD)
	report.valid = report.released and report.casts.size() == 2 and report.casts[1].valid and _live(main, lv) \
			and main.get("_room_round") == report.round and is_instance_valid(player) and player.weapon == before
	return report
