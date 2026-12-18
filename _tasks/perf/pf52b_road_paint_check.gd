extends SceneTree
## PF-52b 路面漆烘焙探针（窗口跑，不能 headless）：进涩谷，打印加载分段里「道具及图集」、道具实例计数（Markings），
## 固定机位（十字路口近景、车道线近景、半空远景）量绘制调用 / 图元并截图，末行 PF52B RESULT。
##
## 用法（在 游戏源码/ 下；基线和优化各起一个进程，避免预热缓存串用）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf52b_road_paint_check.gd -- --max-lv --pf52b-baseline
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf52b_road_paint_check.gd -- --max-lv --pf52b-compare=base
##   手机档两条都再加 --touch。
## 截图：_shots/pf52b_<base|on>_<desktop|touch>_<机位>.png，缩略图 _shots/preview/ 同名 .jpg；读数存 _shots/pf52b_<同上>.json。
## --pf52b-compare=base：读同档基线的 json 打印两边的差（只打印，不判失败；帧时和绘制读数由主控按规范第 4 节比）。

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const SHOT_DIR := "res://_shots"
const MARKINGS := 46386
# 和 pf55_city_load_check.gd 同一份口径：路面漆以外的道具实例不能因为本卡变
const OTHER_PROPS := {"lamp": 1336, "tree": 3271, "pole": 61, "signal": 940, "hedge": 310, "BoardFrames": 404, "RoofUnits": 895}

var _args := OS.get_cmdline_user_args()
var _baseline := _args.has("--pf52b-baseline")
var _camera: Camera3D
var _city: Node
var _world: Node
var _tag := ""
var _rows := {}
var _failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or change_scene_to_file(CITY_SCENE) != OK:
		_finish("reason=window_or_scene")
		return
	var deadline := Time.get_ticks_msec() + 240_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(current_scene) and not bool(current_scene.get("_switching")):
			_city = current_scene.get("level") as Node
			if is_instance_valid(_city) and _city.get("world") != null and bool(_city.get("_load_ready")):
				break
	if not is_instance_valid(_city) or _city.get("world") == null or not bool(_city.get("_load_ready")):
		_finish("reason=city_load_timeout")
		return
	_world = _city.get("world")
	var mobile := bool(_city.get("mobile"))
	_check(mobile == (OS.has_feature("web") or _args.has("--touch") or DisplayServer.is_touchscreen_available()), "profile")
	_tag = ("base" if _baseline else "on") + ("_touch" if mobile else "_desktop")
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR + "/preview")) != OK:
		_finish("reason=shot_directory")
		return

	# ---- 加载分段（city_level 在黑场里已打印完整一行 [city] 加载分段，这里单拎道具段方便对照）----
	var timings: Object = _city.get("load_timings")
	var sections: Dictionary = timings.get("sections")
	var props_ms := float(sections.get("道具及图集", 0)) / 1000.0
	var ordered := PackedStringArray()
	for key: String in sections:
		ordered.append("%s=%.2f" % [key, float(sections[key]) / 1000.0])
	_check(props_ms > 0.0, "load_sections")
	print("PF52B LOAD mode=%s props_ms=%.2f work_ms=%.2f wall_ms=%.2f worst_frame_ms=%.2f sections=%s" % [
		_tag, props_ms, float(timings.call("work_ms")), float(timings.get("wall_ms")), float(timings.get("worst_ms")), ",".join(ordered)])

	# ---- 道具实例计数 ----
	var props := _world.get("props") as Node
	var counts := {}
	for node: Node in props.get_children():
		var mmi := node as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or String(mmi.name).ends_with("_lo"):
			continue
		var kind := String(mmi.name).get_slice("_", 0)
		counts[kind] = int(counts.get(kind, 0)) + mmi.multimesh.instance_count
	var markings := int(counts.get("Markings", 0))
	var baked := bool(props.get("road_paint"))
	var mat := _world.get("mat_ground") as ShaderMaterial
	var shader_on: bool = mat != null and mat.get_shader_parameter("paint_on") == true
	if _baseline:
		_check(not baked and not shader_on and markings == MARKINGS, "baseline_instances")
	else:
		_check(baked and shader_on and markings == 0, "baked_no_instances")
		_check(mat != null and mat.get_shader_parameter("paint_idx") is Texture2D and mat.get_shader_parameter("paint_data") is Texture2D, "paint_textures")
	for kind: String in OTHER_PROPS:
		_check(int(counts.get(kind, 0)) == int(OTHER_PROPS[kind]), "instances_" + kind)
	print("PF52B PROPS mode=%s road_paint=%s shader_paint_on=%s Markings=%d instances=%s" % [_tag, baked, shader_on, markings, JSON.stringify(counts)])

	# ---- 固定机位：绘制调用 / 图元 / 帧时 + 截图 ----
	_place_camera()
	var hud := current_scene.get("hud") as CanvasItem
	if hud != null:
		hud.visible = false       # FPS 读数等会让两边截图逐像素对不上
	var cy := float(_city.call("ground", 0.0, 0.0))
	var ly := float(_city.call("ground", -50.0, -6.0))
	var views := [
		["near", Vector3(16.0, cy + 3.0, 14.0), Vector3(-4.0, cy, -6.0)],          # 全向十字路口斑马线近景
		["lane", Vector3(-38.0, ly + 1.7, -3.5), Vector3(-70.0, ly, -7.5)],         # 车道线（0.15 米宽）贴地近看
		["far", Vector3(-160.0, 200.0, 260.0), Vector3(20.0, 12.0, -40.0)],        # 半空远景（同 PF-52a air）
	]
	var shots_ok := true
	for view: Array in views:
		_camera.look_at_from_position(view[1], view[2])
		await create_timer(1.0, true, false, true).timeout
		var key: String = view[0]
		_rows[key] = await _measure_view()
		print("PF52B VIEW mode=%s %s %s" % [_tag, key, JSON.stringify(_rows[key])])
		shots_ok = await _shot(key) and shots_ok
	_check(shots_ok, "shots")
	_rows["props_ms"] = props_ms
	_rows["markings"] = markings
	var f := FileAccess.open("%s/pf52b_%s.json" % [SHOT_DIR, _tag], FileAccess.WRITE)
	_check(f != null, "save_metrics")
	if f != null:
		f.store_string(JSON.stringify(_rows, "\t"))
		f = null
	_compare(_arg("--pf52b-compare=", ""), mobile)
	_finish("mode=%s mobile=%s road_paint=%s markings=%d props_ms=%.2f near_draw=%s far_draw=%s near_prims=%s far_prims=%s" % [
		_tag, mobile, baked, markings, props_ms, _rows["near"]["draw_p50"], _rows["far"]["draw_p50"],
		_rows["near"]["primitives_p50"], _rows["far"]["primitives_p50"]])


func _place_camera() -> void:
	# 独立相机，避免角色移动、镜头平滑影响两次对照；投影和远裁面沿用本关相机
	var current := root.get_camera_3d()
	_camera = Camera3D.new()
	if current != null:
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
	var prims := PackedFloat64Array()
	var prev := Time.get_ticks_usec()
	var until := prev + 3_000_000
	while prev < until:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append(float(now - prev) / 1000.0)
		draw.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		prims.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
		prev = now
	frames.sort()
	draw.sort()
	prims.sort()
	return {"frames": frames.size(), "p50_ms": _q(frames, 0.5), "p95_ms": _q(frames, 0.95), "p99_ms": _q(frames, 0.99),
		"max_ms": frames[-1], "draw_p50": _q(draw, 0.5), "primitives_p50": _q(prims, 0.5)}


func _shot(key: String) -> bool:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := "%s/pf52b_%s_%s.png" % [SHOT_DIR, _tag, key]
	var ok := img.save_png(path) == OK
	# 预览图给人看（CLAUDE.md：不直接读 _shots/*.png）
	var small := img.duplicate() as Image
	small.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	ok = small.save_jpg("%s/preview/pf52b_%s_%s.jpg" % [SHOT_DIR, _tag, key], 0.85) == OK and ok
	print("PF52B SHOT %s saved=%s" % [path, ok])
	return ok


func _compare(base_tag: String, mobile: bool) -> void:
	if base_tag.is_empty():
		return
	var other := "%s/pf52b_%s%s.json" % [SHOT_DIR, base_tag, "_touch" if mobile else "_desktop"]
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(other))
	if not data is Dictionary:
		print("PF52B COMPARE missing=", other)
		return
	print("PF52B COMPARE props_ms %.2f -> %.2f markings %d -> %d" % [
		float(data.get("props_ms", 0.0)), float(_rows["props_ms"]), int(data.get("markings", 0)), int(_rows["markings"])])
	for key: String in ["near", "lane", "far"]:
		if not data.has(key):
			continue
		for metric: String in ["draw_p50", "primitives_p50", "p50_ms", "p95_ms", "p99_ms", "max_ms"]:
			print("PF52B COMPARE %s %s %.2f -> %.2f" % [key, metric, float(data[key][metric]), float(_rows[key][metric])])


func _arg(prefix: String, fallback: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return fallback


func _q(values: PackedFloat64Array, fraction: float) -> float:
	return values[clampi(ceili(values.size() * fraction) - 1, 0, values.size() - 1)] if not values.is_empty() else 0.0


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures.append(name)


func _finish(note: String) -> void:
	var ok := _failures.is_empty() and not note.begins_with("reason=")
	print("PF52B RESULT pass=%s %s failures=%s" % [ok, note, ",".join(_failures)])
	quit(0 if ok else 1)
