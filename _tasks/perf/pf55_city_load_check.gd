extends SceneTree
## 走正式的涩谷入口，黑场用墙钟采样，亮场后再核对旧包导出的固定数据。

const CITY_SCENE := "res://scripts/city_boss/boss_test.tscn"
## PF-55c：默认改走主场景，等开机预热结束、黑幕揭开后由探针调 main._enter_level("city")（和正式游玩一样人在主城才进图）。
## boss_test.tscn 的 cb_boot.gd 只等 1.2 s 就进图，手机档开机预热（warmup.gd 英雄招式建样一帧 7.4–7.6 s）
## 会和涩谷载入交错在同一段黑幕里，黑场最长帧 7.7–8.1 s 记到涩谷头上；开机预热自己的黑幕还会在涩谷载入中途揭开，
## 采样也会被截断。加 --pf55-race 仍走旧入口复现。逐帧归因见 pf55c_black_frames.gd。
const MAIN_SCENE := "res://scenes/main.tscn"
const OLD_COUNTS := {"lamps": 1336, "trees": 3271, "poles": 61, "signals": 940, "stripes": 21727,
	"dashes": 24659, "hedges": 310, "boards": 404, "roof": 895, "elevated": 145}
# 每行依次为 x、z、查询 y、地面高、关卡落脚高、楼号；含高架、楼顶、普通路面和同一个周期接缝的两像。
const OLD_POINTS := [
	[22.0, 26.0, INF, -0.01, -0.01, 0],
	[-18.0, -44.0, INF, 0.1525, 46.0, 48],
	[-18.0, -44.0, 0.0, 0.1525, 46.0, 48],
	[36.0, -45.0, INF, 0.485, 34.5, 32],
	[959.75, 36.5, INF, 15.42, 15.42, 0],
	[-960.25, 36.5, INF, 15.42, 15.42, 0],
	[102.25, -128.75, INF, 0.5625, 0.5625, 0],
	[-68.5, 83.75, 2.0, 0.6025, 51.0, 114],
	[-13.15, 94.455, INF, 0.7892075, 9.17, 0],
]
var _failures := PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var race := OS.get_cmdline_user_args().has("--pf55-race")
	if DisplayServer.get_name() == "headless" or change_scene_to_file(CITY_SCENE if race else MAIN_SCENE) != OK:
		_finish(false, "reason=window_or_scene")
		return
	if not race and not await _enter_after_boot():
		_finish(false, "reason=boot_timeout")
		return
	var baseline := OS.get_cmdline_user_args().has("--pf55-baseline")
	var deadline := Time.get_ticks_msec() + 240_000
	var last := Time.get_ticks_usec()
	var black_from := 0
	var black_ms := 0.0
	var frames := PackedFloat64Array()
	var city: Node
	var active := false
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var now := Time.get_ticks_usec()
		if is_instance_valid(current_scene):
			var ui := current_scene.get("level_ui") as Node
			if ui != null:
				var shade := ui.get("_fade") as ColorRect
				var hint := ui.get("_loading") as Label
				var covered := shade.color.a >= 0.999 and not hint.text.is_empty()
				# 采样前一帧到当前帧，含遮罩刚盖住时可能同步阻塞的那一帧。
				if covered and not active and black_from == 0:
					black_from = last
				if active or covered:
					frames.append(float(now - last) / 1000.0)
				if active and not covered:
					black_ms = float(now - black_from) / 1000.0
				active = covered
			city = current_scene.get("level") as Node
			if is_instance_valid(city) and not bool(current_scene.get("_switching")):
				break
		last = now
	if not is_instance_valid(city) or bool(current_scene.get("_switching")) or not bool(city.get("_load_ready")):
		_finish(false, "reason=load_failed_or_timeout")
		return
	var data: Object = city.get("data")
	var world: Node = city.get("world")
	var profile: Object = city.get("load_timings")
	var mobile := bool(city.get("mobile"))
	var expected_mobile := OS.get_cmdline_user_args().has("--touch") or DisplayServer.is_touchscreen_available()
	_check(mobile == expected_mobile, "profile")
	_check(bool(data.get("layered_grid")) != baseline, "package_format")
	_check(int(data.get("count")) == 951 and int((data.get("meta") as Dictionary).get("core_buildings", 0)) == 380, "buildings")
	_check((data.get("tiles") as Array).size() == 342, "building_data")
	var building_meshes := 0
	var ground_meshes := 0
	var fine_meshes := 0
	for child: Node in world.get_children():
		var mesh := child as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		var label := String(mesh.name)
		if label.begins_with("T"):
			building_meshes += 1
		elif label.begins_with("G"):
			ground_meshes += 1
			if label.ends_with("_2"):
				fine_meshes += 1
	_check(building_meshes == 342 and ground_meshes == 306 and fine_meshes == 81, "mesh_counts")
	_check(_check_ground(world, "G-576_-576_2", 2) and _check_ground(world, "G-64_-64_2", 2)
		and _check_ground(world, "G832_832_8", 8), "ground_geometry")
	for entry: Array in OLD_POINTS:
		var height := float(world.call("height", entry[0], entry[1]))
		var floor_height := float(city.call("floor_at", entry[0], entry[1], entry[2]))
		var bid := int(data.call("bid_at", entry[0], entry[1]))
		_check(absf(height - float(entry[3])) <= 0.0001 and absf(floor_height - float(entry[4])) <= 0.0001
			and bid == int(entry[5]), "point_%s_%s" % [entry[0], entry[1]])
	_check_props(world.get("props") as Node, data.call("props") as Dictionary, str(data.get("package_dir")))

	frames.sort()
	var worst := frames[-1] if not frames.is_empty() else 0.0
	var budget_ok := worst > 0.0 and worst <= 100.0
	_check(black_ms > 0.0 and float(profile.get("wall_ms")) > 0.0, "black_samples")
	if not baseline:
		_check(budget_ok, "black_frame_budget")
	print("PF55 BLACK mode=%s mobile=%s total_ms=%.2f city_ms=%.2f p50=%.2f p95=%.2f p99=%.2f worst=%.2f samples=%d budget=%s" % [
		"baseline" if baseline else "on", mobile, black_ms, float(profile.get("wall_ms")),
		_percentile(frames, 0.50), _percentile(frames, 0.95), _percentile(frames, 0.99), worst, frames.size(), budget_ok])
	_finish(_failures.is_empty(), "buildings=%d building_meshes=%d ground_meshes=%d fine_meshes=%d failures=%s" % [
		int(data.get("count")) - 1, building_meshes, ground_meshes, fine_meshes, ",".join(_failures)])


## 等主场景就绪、开机预热跑完（黑幕揭开、载入字清空、不在切场、没有关卡；至少 1.2 s，同 cb_boot 口径），再进涩谷。
func _enter_after_boot() -> bool:
	var deadline := Time.get_ticks_msec() + 240_000
	var main: Node = null
	var since := 0
	while Time.get_ticks_msec() < deadline:
		await process_frame
		main = current_scene
		if not is_instance_valid(main) or main.get("level_ui") == null or main.get("player") == null:
			continue
		if since == 0:
			since = Time.get_ticks_msec()
		var ui := main.get("level_ui") as Node
		var shade := ui.get("_fade") as ColorRect
		var hint := ui.get("_loading") as Label
		if Time.get_ticks_msec() - since >= 1200 and shade.color.a <= 0.001 and hint.text.is_empty() \
				and not bool(main.get("_switching")) and main.get("level") == null:
			main.call("_enter_level", "city")
			return true
	return false


func _check_ground(world: Node, label: String, step: int) -> bool:
	var mi := world.get_node_or_null(NodePath(label)) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return false
	var surface := mi.mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	var side := 128 / step
	var stride := side + 1
	var core_vertices := stride * stride
	if pos.size() != core_vertices + 8 * side or nrm.size() != pos.size() or idx.size() != (side * side + side * 4) * 6:
		return false
	# 连裙边第一个三角都比对，以免移植时反绕或换了裙边顺序。
	if idx.slice(0, 6) != PackedInt32Array([0, 1, stride, 1, stride + 1, stride]):
		return false
	var skirt := side * side * 6
	if idx.slice(skirt, skirt + 6) != PackedInt32Array([0, core_vertices, 1, 1, core_vertices, core_vertices + 1]):
		return false
	if pos[core_vertices].distance_to(pos[0] - Vector3(0.0, 1.5, 0.0)) > 0.0001:
		return false
	for i: int in [0, side, core_vertices / 2, core_vertices - 1]:
		var p := pos[i] + mi.position
		var x := mi.position.x - 64.0 + float(i % stride) * step
		var z := mi.position.z - 64.0 + float(i / stride) * step
		var h := float(world.call("height", x, z))
		var hx := float(world.call("height", x - 1.0, z)) - float(world.call("height", x + 1.0, z))
		var hz := float(world.call("height", x, z - 1.0)) - float(world.call("height", x, z + 1.0))
		if p.distance_to(Vector3(x, h, z)) > 0.0001 or nrm[i].distance_to(Vector3(hx, 2.0, hz).normalized()) > 0.0002:
			return false
	return true


func _check_props(props: Node, rows: Dictionary, package_dir: String) -> void:
	for kind: String in OLD_COUNTS:
		var entries: Array = rows.get(kind, [])
		_check(entries.size() == int(OLD_COUNTS[kind]), "props_" + kind)
	var counts := {}
	for node: Node in props.get_children():
		var instance := node as MultiMeshInstance3D
		if instance == null or instance.multimesh == null or String(instance.name).ends_with("_lo"):
			continue
		var kind := String(instance.name).get_slice("_", 0)
		counts[kind] = int(counts.get(kind, 0)) + instance.multimesh.instance_count
	var signs := int(OLD_COUNTS["boards"])
	for row: Array in rows.get("boards", []):
		if int(row[8]) == 2:
			signs += 1
	# 跟随实际加载的数据目录，因为下载缓存和自定义对照包不在工程资源路径。
	var args := OS.get_cmdline_user_args()
	var paint_baked: bool = (FileAccess.file_exists(package_dir.path_join("road_paint.bin"))
		and not args.has("--pf55-baseline") and not args.has("--pf52b-baseline"))
	var expected := {"lamp": 1336, "tree": 3271, "pole": 61, "signal": 940, "hedge": 310,
		"Markings": 0 if paint_baked else 46386, "Boards": signs, "BoardFrames": 404, "RoofUnits": 895}
	for kind: String in expected:
		_check(int(counts.get(kind, 0)) == int(expected[kind]), "instances_" + kind)
	print("PF55 PROPS source=%s instances=%s" % [JSON.stringify(OLD_COUNTS), JSON.stringify(counts)])


func _percentile(sorted: PackedFloat64Array, q: float) -> float:
	return sorted[clampi(ceili(sorted.size() * q) - 1, 0, sorted.size() - 1)] if not sorted.is_empty() else 0.0


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures.append(name)


func _finish(pass_check: bool, note: String) -> void:
	print("PF55 RESULT pass=%s %s" % [pass_check, note])
	quit(0 if pass_check else 1)
