extends SceneTree
## 用涩谷窗口走同一机位和 20 次定点爆破。基线和优化各起独立进程，避免受损状态或预热缓存串用。
## 2026-12-12 删涩谷老体素破坏：破坏段改走 DK（定点 20 炸 + 两栋楼脚打一圈让它塌、等 DK 积压排空），
## 老体素网格的读数（体素块 / 合批 / 受损盒 / 同屏上限 64）随老系统删掉。

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const HIT_POINTS: Array[Vector2i] = [
	Vector2i(-77, -59), Vector2i(-34, -105), Vector2i(34, -83), Vector2i(107, -42), Vector2i(90, -9),
	Vector2i(72, 58), Vector2i(43, 83), Vector2i(-20, 81), Vector2i(-60, 65), Vector2i(-100, 20),
	Vector2i(-124, -33), Vector2i(-153, -69), Vector2i(-79, -142), Vector2i(36, -145), Vector2i(122, -135),
	Vector2i(146, -61), Vector2i(167, 45), Vector2i(98, 116), Vector2i(-72, 124), Vector2i(-68, -42),
]
const COLLAPSE_POINTS: Array[Vector2i] = [Vector2i(-18, -44), Vector2i(-49, 47)]
const SHOT_DIR := "res://_shots"
const FRAME_REGRESSION := 1.10

var _args := OS.get_cmdline_user_args()
var _camera: Camera3D
var _city: Node
var _world: Node
var _debris: Node
var _tag := ""
var _mobile := false
var _rows := {}
var _during := PackedFloat64Array()
var _peak_debris := 0
var _prefix_ok := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_finish(false, "reason=headless")
		return
	_tag = _arg("--pf52a-tag=", "baseline" if _args.has("--pf52a-baseline") else "on")
	if change_scene_to_file(CITY_SCENE) != OK:
		_finish(false, "reason=scene_load")
		return
	var deadline := Time.get_ticks_msec() + 240_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(current_scene) and not bool(current_scene.get("_switching")):
			_city = current_scene.get("level") as Node
			if is_instance_valid(_city) and _city.get("world") != null:
				break
	if not is_instance_valid(_city) or _city.get("world") == null:
		_finish(false, "reason=city_entry_timeout")
		return
	_world = _city.get("world")
	_debris = _world.get("debris")
	_mobile = bool(_city.get("mobile"))
	var expect_mobile := OS.has_feature("web") or _args.has("--touch") or DisplayServer.is_touchscreen_available()
	if _mobile != expect_mobile or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR)) != OK:
		_finish(false, "reason=profile_or_shot_directory")
		return
	_tag += "_touch" if _mobile else "_desktop"
	_place_camera()
	var h := float(_city.call("period")) * 0.5
	var street_y := float(_city.call("ground", 22.0, 26.0)) + 2.5
	var edge_y := float(_city.call("ground", h - 18.0, 48.0)) + 15.0
	var views := [
		["street", Vector3(22.0, street_y, 26.0), Vector3(-14.0, street_y + 4.0, -34.0)],
		["air", Vector3(-160.0, 200.0, 260.0), Vector3(20.0, 12.0, -40.0)],
		["seam", Vector3(h - 18.0, edge_y, 48.0), Vector3(h + 200.0, edge_y - 16.0, -65.0)],
		["boss", Vector3(62.0, 24.0, 46.0), Vector3(0.0, 8.0, 0.0)],
	]
	var shots_ok := true
	var mirrors_less := false
	for view: Array in views:
		_camera.look_at_from_position(view[1], view[2])
		await create_timer(1.0, true, false, true).timeout
		var key: String = view[0]
		_rows[key] = await _measure_view()
		var quadrants: Dictionary = _world.get("_mirror_static")
		mirrors_less = mirrors_less or quadrants.size() < 32
		print("PF52A VIEW %s %s mirror_quadrants=%d" % [key, JSON.stringify(_rows[key]), quadrants.size()])
		shots_ok = await _shot(key) and shots_ok

	var damage_ok := await _damage(views[1])
	_rows["damage"] = _frame_summary(_during)
	shots_ok = await _shot("damage") and shots_ok
	var ab_ok := _compare(_arg("--pf52a-compare=", ""))
	var saved := _save_metrics()
	var eager := _args.has("--pf52a-baseline") or _args.has("--pf52a-no-mirrors")
	var optimizations_ok := _prefix_ok and (eager or (not (_world.get("_mirror_static") as Dictionary).is_empty() and mirrors_less))
	_finish(shots_ok and damage_ok and ab_ok and saved and optimizations_ok,
		"mobile=%s tag=%s shots=%s damage=%s prefix=%s compare=%s saved=%s" % [
			_mobile, _tag, shots_ok, damage_ok, _prefix_ok, ab_ok, saved])


func _place_camera() -> void:
	# 独立相机避免角色移动、摇杆和镜头平滑影响两次对照，沿用本关相机的投影与远裁面。
	var current := root.get_camera_3d()
	_camera = Camera3D.new()
	_camera.fov = current.fov
	_camera.near = current.near
	_camera.far = current.far
	_camera.cull_mask = current.cull_mask
	_city.add_child(_camera)
	_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var player := _city.get("player") as Node
	if player != null:
		player.process_mode = Node.PROCESS_MODE_DISABLED
	_city.set_physics_process(false)


func _measure_view() -> Dictionary:
	var frames := PackedFloat64Array()
	var draw := PackedFloat64Array()
	var triangles := PackedFloat64Array()
	var prev := Time.get_ticks_usec()
	var until := prev + 3_000_000
	while prev < until:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append(float(now - prev) / 1000.0)
		draw.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		triangles.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		prev = now
	var row := _frame_summary(frames)
	draw.sort()
	triangles.sort()
	row["draw_p50"] = _quantile(draw, 0.5)
	row["primitives_p50"] = _quantile(triangles, 0.5)
	return row


func _damage(view: Array) -> bool:
	_camera.look_at_from_position(view[1], view[2])
	await create_timer(1.0, true, false, true).timeout
	var data: Object = _world.get("d")
	var bases: PackedFloat32Array = data.get("b_base")
	var tops: PackedFloat32Array = data.get("b_top")
	var rng := _debris.get("_rng") as RandomNumberGenerator
	rng.seed = 52
	var accepted := 0
	var last := Time.get_ticks_usec()
	for point: Vector2i in HIT_POINTS:
		var b := int(data.call("bid_at", float(point.x), float(point.y)))
		var y := lerpf(bases[b], tops[b], 0.53)
		if bool(_city.call("dx_city_blast", Vector3(point.x + 0.5, y, point.y + 0.5), 5.0, 1.0, Vector3.ZERO, {})):
			accepted += 1
		for i in 6:
			last = await _sample_damage_frame(last)
	var collapsed: Array[int] = []
	var dk: Node = _city.get("dk")
	# 固定两栋在楼脚打一圈（同 --city-shot），让 DK 判承重塌掉
	for point: Vector2i in COLLAPSE_POINTS:
		var b := int(data.call("bid_at", float(point.x), float(point.y)))
		if b > 0:
			collapsed.append(b)
			_ring_blast(data, b)
	var until := last + 45_000_000
	var settle_until := last + 3_000_000
	while last < until:
		last = await _sample_damage_frame(last)
		if last >= settle_until and _queues_drained():
			break
	var fell := 0
	for b in collapsed:
		if float(dk.call("cut_of", b)) < 1.0e5:
			fell += 1
	var samples := _frame_summary(_during)
	print("PF52A DAMAGE hits=%d/%d collapsed=%d peak_debris=%d %s | %s" % [
		accepted, HIT_POINTS.size(), fell, _peak_debris, JSON.stringify(samples), str(_city.call("stats_text")).replace("\n", " | ")])
	return accepted >= 16 and fell == 2 and _peak_debris > 0 and _queues_drained()


func _ring_blast(data: Object, b: int) -> void:
	var box: PackedInt32Array = data.get("b_box")
	var half: int = data.get("half")
	var x0 := float(box[b * 4] - half)
	var z0 := float(box[b * 4 + 1] - half)
	var x1 := float(box[b * 4 + 2] - half + 1)
	var z1 := float(box[b * 4 + 3] - half + 1)
	var ctr := Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5)
	var base: float = (data.get("b_base") as PackedFloat32Array)[b]
	for i in 8:
		var a := float(i) / 8.0 * TAU
		var p := ctr + Vector3(cos(a) * (x1 - x0) * 0.42, base + 3.0 + float(i % 2) * 4.0, sin(a) * (z1 - z0) * 0.42)
		_city.call("dx_city_blast", p, 8.0, 1.6, (p - ctr).normalized(), {})


func _queues_drained() -> bool:
	# 只读取排空条件，避免在采样中首次载入整套压测依赖。
	return bool((load("res://_tasks/perf/pf117b_idle.gd") as GDScript).call("idle", _city))


func _sample_damage_frame(last: int) -> int:
	# 在节点处理和实际绘制后比前缀，避免把刚发出、还没推进到渲染槽的碎块算成故障。
	await RenderingServer.frame_post_draw
	var now := Time.get_ticks_usec()
	_during.append(float(now - last) / 1000.0)
	var active := int(_debris.get("live"))
	var mm := _debris.get("_mm") as MultiMesh
	var dk_deb: Node = (_city.get("dk") as Node).get("debris")
	_peak_debris = maxi(_peak_debris, active + int(dk_deb.call("live_chips")))
	_prefix_ok = _prefix_ok and (mm.visible_instance_count == (mm.instance_count if bool(_debris.get("_full_draw")) else active))
	return now


func _shot(key: String) -> bool:
	await RenderingServer.frame_post_draw
	var path := "%s/pf52a_%s_%s.png" % [SHOT_DIR, _tag, key]
	# 稳态截图用原尺寸，方便逐个核查边缘、投影和瓦砾；广告动画相位单独目视。
	var ok := root.get_texture().get_image().save_png(path) == OK
	print("PF52A SHOT %s saved=%s" % [path, ok])
	return ok


func _frame_summary(raw: PackedFloat64Array) -> Dictionary:
	var frames := raw.duplicate()
	frames.sort()
	return {
		"frames": frames.size(), "p50_ms": _quantile(frames, 0.50), "p95_ms": _quantile(frames, 0.95),
		"p99_ms": _quantile(frames, 0.99), "max_ms": frames[-1],
	}


func _quantile(values: PackedFloat64Array, fraction: float) -> float:
	return values[ceili(values.size() * fraction) - 1]


func _compare(baseline_tag: String) -> bool:
	if baseline_tag.is_empty():
		print("PF52A COMPARE skipped")
		return true
	var profile := "_touch" if _mobile else "_desktop"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/pf52a_%s%s.json" % [SHOT_DIR, baseline_tag, profile]))
	if not data is Dictionary:
		print("PF52A COMPARE missing_baseline=", baseline_tag)
		return false
	var within := true
	for key: String in _rows:
		if not data.has(key):
			return false
		for metric: String in ["p50_ms", "p95_ms", "p99_ms", "max_ms"]:
			var before := float(data[key][metric])
			var after := float(_rows[key][metric])
			var ok := after <= before * FRAME_REGRESSION
			print("PF52A COMPARE %s %s %.2f -> %.2f within_10pct=%s" % [key, metric, before, after, ok])
			within = within and ok
	return within


func _save_metrics() -> bool:
	var f := FileAccess.open("%s/pf52a_%s.json" % [SHOT_DIR, _tag], FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(_rows))
	return f.get_error() == OK


func _arg(prefix: String, fallback: String) -> String:
	for arg: String in _args:
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix).validate_filename()
	return fallback


func _finish(ok: bool, details: String) -> void:
	print("PF52A RESULT pass=%s %s" % [ok, details])
	quit(0 if ok else 1)
