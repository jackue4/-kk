extends SceneTree
## PF-96 用实际视口计数，逐组隐藏街景来包含视锥外的投影和引擎实际提交的图元。
## 窗口运行：-s res://_tasks/perf/pf96_city_draws.gd -- --max-lv --web-tier --touch
## 加 --pf96-baseline 切回旧表现，--pf96-census 归因，--pf96-shots=<标签> 保存对照图。
## 加 --pf96-compare=<基线标签> 做逐像素对比，日志末行给出通过状态。

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const SETTLE_FRAMES := 4
const SAMPLE_FRAMES := 120
const GROUP_FRAMES := 12

var _args := OS.get_cmdline_user_args()
var _city: Node
var _world: Node3D
var _props: Node3D
var _camera: Camera3D
var _groups := {}
var _mirrored_props := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(909)
	if DisplayServer.get_name() == "headless" or change_scene_to_file(CITY_SCENE) != OK:
		_finish(false, "window_or_scene")
		return
	var deadline := Time.get_ticks_msec() + 240_000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(current_scene) and not bool(current_scene.get("_switching")):
			_city = current_scene.get("level") as Node
			if is_instance_valid(_city) and bool(_city.get("_load_ready")):
				break
	if not is_instance_valid(_city) or not bool(_city.get("_load_ready")):
		_finish(false, "city_load_timeout")
		return
	_world = _city.get("world") as Node3D
	_props = _world.get("props") as Node3D
	_place_camera()
	var sun := _city.get("sun") as DirectionalLight3D
	print("PF96 SETUP ", JSON.stringify({
		"baseline": _args.has("--pf96-baseline"), "mobile": bool(_city.get("mobile")),
		"renderer": RenderingServer.get_current_rendering_method(),
		"gpu": RenderingServer.get_video_adapter_name(), "window": str(DisplayServer.window_get_size()),
		"viewport": str(root.get_visible_rect().size), "scale3d": root.scaling_3d_scale,
		"vsync": DisplayServer.window_get_vsync_mode(), "max_fps": Engine.max_fps,
		"sun_mode": sun.directional_shadow_mode, "sun_m": sun.directional_shadow_max_distance,
	}))
	var street_y := float(_city.call("ground", 22.0, 26.0)) + 2.5
	var views := [
		["far", Vector3(-160.0, 200.0, 260.0), Vector3(20.0, 12.0, -40.0)],
		["mid", Vector3(150.0, 55.0, 170.0), Vector3(-60.0, 18.0, -40.0)],
		["near", Vector3(22.0, street_y, 26.0), Vector3(-14.0, street_y + 4.0, -34.0)],
	]
	for view: Array in views:
		var key: String = view[0]
		await _move(view)
		var full := await _measure(SAMPLE_FRAMES)
		print("PF96 VIEW %s %s" % [key, JSON.stringify(full)])
		if int(full["draw_visible"]) <= 0 or int(full["tri_visible"]) <= 0:
			_finish(false, "empty_view_" + key)
			return
		if _args.has("--pf96-census") and not await _census(key, sun):
			_finish(false, "unstable_census_" + key)
			return
	var tag := _arg("--pf96-shots=")
	var ok := true
	if not tag.is_empty():
		ok = await _shots(views, tag, _arg("--pf96-compare="))
	if _args.has("--pf96-census"):
		ok = _verify_prop_cells() and ok
	_finish(ok, "complete" if ok else "screenshots_or_cells")


func _place_camera() -> void:
	var previous := root.get_camera_3d()
	_camera = Camera3D.new()
	_camera.fov = previous.fov
	_camera.near = previous.near
	_camera.far = previous.far
	_camera.cull_mask = previous.cull_mask
	_city.add_child(_camera)
	_camera.make_current()
	# 静止主角，确保固定机位比较不受输入和移动影响；主视口采样仍保留正常界面。
	(_city.get("player") as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_city.set_physics_process(false)


func _move(view: Array) -> void:
	_camera.look_at_from_position(view[1], view[2])
	# 保留远树与镜像更新，等时间门限和延迟挂载都收敛后再采样。
	await create_timer(1.0, true, false, true).timeout
	await _settle()


func _settle() -> void:
	for i in SETTLE_FRAMES:
		await RenderingServer.frame_post_draw


func _measure(count: int) -> Dictionary:
	var draws := PackedInt32Array()
	var shadow := PackedInt32Array()
	var tris := PackedInt32Array()
	var shadow_tris := PackedInt32Array()
	var total_draws := PackedInt32Array()
	var frame_ms := PackedFloat64Array()
	var last := Time.get_ticks_usec()
	for i in count:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if i > 0:
			frame_ms.append(float(now - last) / 1000.0)
		last = now
		draws.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		shadow.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		tris.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
		shadow_tris.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
		total_draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	draws.sort()
	shadow.sort()
	tris.sort()
	shadow_tris.sort()
	total_draws.sort()
	frame_ms.sort()
	var mid := _quantile_index(count, 0.5)
	return {
		"draw_visible": draws[mid], "draw_shadow": shadow[mid],
		"tri_visible": tris[mid], "tri_shadow": shadow_tris[mid], "draw_engine": total_draws[mid],
		"ms_p50": frame_ms[_quantile_index(frame_ms.size(), 0.50)],
		"ms_p95": frame_ms[_quantile_index(frame_ms.size(), 0.95)],
		"ms_p99": frame_ms[_quantile_index(frame_ms.size(), 0.99)],
		"ms_max": frame_ms[-1],
	}


static func _quantile_index(n: int, q: float) -> int:
	return maxi(0, ceili(float(n) * q) - 1)


func _census(view: String, sun: DirectionalLight3D) -> bool:
	_groups.clear()
	_mirrored_props.clear()
	_collect(_props, false)
	_collect(root, true)
	var keys := ["draw_visible", "draw_shadow", "tri_visible", "tri_shadow"]
	var base := await _measure(GROUP_FRAMES)
	var sum := {}
	for key: String in keys:
		sum[key] = 0
	for group: String in _groups:
		var nodes: Array = _groups[group]
		for gi: GeometryInstance3D in nodes:
			gi.hide()
		await _settle()
		var hidden := await _measure(GROUP_FRAMES)
		for gi: GeometryInstance3D in nodes:
			gi.show()
		await _settle()
		var row := {}
		for key: String in keys:
			row[key] = int(base[key]) - int(hidden[key])
			sum[key] += row[key]
		# 本机 GL Compatibility 将投影次数计入可见计数栏，独立栏为零；关闭本类投影后取该栏差值。
		var casters := {}
		for gi: GeometryInstance3D in nodes:
			if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				casters[gi] = gi.cast_shadow
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cast_delta := 0
		if not casters.is_empty():
			await _settle()
			var no_cast := await _measure(GROUP_FRAMES)
			cast_delta = int(base["draw_visible"]) - int(no_cast["draw_visible"])
			for gi: GeometryInstance3D in casters:
				gi.cast_shadow = casters[gi]
			await _settle()
		row["draw_cast_delta"] = cast_delta
		row["draw_color_delta"] = int(row["draw_visible"]) - cast_delta
		print("PF96 GROUP %s %s %s" % [view, group, JSON.stringify(row)])
	var restored := await _measure(GROUP_FRAMES)
	var residue := {}
	var stable := true
	for key: String in keys:
		residue[key] = int(base[key]) - int(sum[key])
		stable = stable and int(restored[key]) == int(base[key])
	# 单独关闭日光阴影，核对所有投影的整帧变化及视口计数读法。
	sun.shadow_enabled = false
	await _settle()
	var no_sun_shadow := await _measure(GROUP_FRAMES)
	sun.shadow_enabled = true
	await _settle()
	print("PF96 SUN_OFF %s %s" % [view, JSON.stringify(no_sun_shadow)])
	# 保留天空和其他视口开销的余量，分组之和不强行凑整。
	print("PF96 RESIDUE %s %s restored=%s" % [view, JSON.stringify(residue), stable])
	return stable


func _collect(parent: Node, all: bool) -> void:
	if all and parent == _props:
		return
	for child: Node in parent.get_children():
		var gi := child as GeometryInstance3D
		if gi != null and gi.is_visible_in_tree():
			var group := _classify(gi) if all else String(gi.name).get_slice("_", 0)
			if not all:
				var mmi := gi as MultiMeshInstance3D
				if mmi != null and mmi.multimesh != null:
					# 邻格复制体会失去源节点名称，按共享 MultiMesh 归回同一类。
					_mirrored_props[mmi.multimesh] = group
			if not _groups.has(group):
				_groups[group] = []
			(_groups[group] as Array).append(gi)
		_collect(child, all)


func _classify(gi: GeometryInstance3D) -> String:
	if not _world.is_ancestor_of(gi):
		return "scene"
	var mmi := gi as MultiMeshInstance3D
	if mmi != null and _mirrored_props.has(mmi.multimesh):
		return _mirrored_props[mmi.multimesh]
	var nm := String(gi.name)
	if gi.get_parent() == _world:
		if nm.begins_with("T"):
			return "buildings"
		if nm.begins_with("G"):
			return "ground"
		if nm == "Elevated":
			return "elevated"
	if String(gi.get_parent().name) == "FarBldg" or nm == "Building":
		return "buildings"
	if gi.get_parent() == _world.get("debris"):
		return "debris"
	return "other_world"


## 在绘制和截图之后核对受合批影响的三套主表，直接检查旧隐藏入口能否找到新格内的实例。
func _verify_prop_cells() -> bool:
	var nodes := {}
	for child: Node in _props.get_children():
		var mi := child as MultiMeshInstance3D
		if mi != null:
			nodes[mi.multimesh] = mi
	var cells: Dictionary = _props.get("_cells")
	for prop: String in ["_boards", "_frames", "_roof"]:
		var master := _props.get(prop) as MultiMesh
		var mapping: Dictionary = cells.get(master, {})
		if mapping.is_empty() or master.instance_count == 0:
			return false
		var groups: Array = mapping["g"]
		var group_ids: PackedInt32Array = mapping["ci"]
		var local_ids: PackedInt32Array = mapping["li"]
		for i in master.instance_count:
			var mm := groups[group_ids[i]][0] as MultiMesh
			var cell := nodes[mm] as MultiMeshInstance3D
			var slot := local_ids[i]
			var a := master.get_instance_transform(i)
			var b := cell.transform * mm.get_instance_transform(slot)
			if not a.basis.is_equal_approx(b.basis) or a.origin.distance_to(b.origin) > 0.001:
				return false
			if master.use_custom_data and not master.get_instance_custom_data(i).is_equal_approx(mm.get_instance_custom_data(slot)):
				return false
			if master.use_colors and not master.get_instance_color(i).is_equal_approx(mm.get_instance_color(slot)):
				return false
		var i := master.instance_count / 2
		_props.call("_hide", master, i)
		var mapped := groups[group_ids[i]][0] as MultiMesh
		if master.get_instance_transform(i).basis.get_scale() != Vector3.ZERO \
				or mapped.get_instance_transform(local_ids[i]).basis.get_scale() != Vector3.ZERO:
			return false
		print("PF96 CELL %s instances=%d groups=%d hide=true" % [prop, master.instance_count, groups.size()])
	return true


func _shots(views: Array, tag: String, compare: String) -> bool:
	# 只在截图时隐藏触屏控件、FPS 和调试计数，免得界面闪动污染街景差异。
	root.canvas_cull_mask = 0
	var out := ProjectSettings.globalize_path("res://../artifacts/pf96")
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		return false
	var material := _props.get("board_mat") as ShaderMaterial
	var original := material.shader
	var still := Shader.new()
	# 广告照常显示，但两边用同一换片相位，避免 TIME 差被当成街景变化。
	still.code = original.code.replace("TIME / 7.0", "0.0")
	var atlas: Texture2D = material.get_shader_parameter("atlas")
	material.shader = still
	material.set_shader_parameter("atlas", atlas)
	var ok := true
	for view: Array in views:
		await _move(view)
		var key: String = view[0]
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		ok = (img.save_png("%s/%s_%s.png" % [out, tag, key]) == OK) and ok
		if not compare.is_empty():
			var base := Image.load_from_file("%s/%s_%s.png" % [out, compare, key])
			ok = _diff(base, img, "%s/diff_%s_%s.png" % [out, tag, key], key) and ok
	return ok


func _diff(base: Image, img: Image, path: String, view: String) -> bool:
	if base == null or base.get_size() != img.get_size():
		return false
	base.convert(Image.FORMAT_RGB8)
	var a := base.get_data()
	var b := img.get_data()
	var w := img.get_width()
	var h := img.get_height()
	var diff := PackedByteArray()
	diff.resize(w * h)
	var total := 0
	var peak := 0
	var over := 0
	for i in w * h:
		var o := i * 3
		var r := absi(int(a[o]) - int(b[o]))
		var g := absi(int(a[o + 1]) - int(b[o + 1]))
		var bl := absi(int(a[o + 2]) - int(b[o + 2]))
		var m := maxi(r, maxi(g, bl))
		total += r + g + bl
		peak = maxi(peak, m)
		over += int(m > 8)
		diff[i] = mini(m * 8, 255)
	print("PF96 DIFF %s mean=%.5f max=%d over8=%.5f%% pixels_over8=%d" % [
		view, float(total) / float(a.size()), peak, 100.0 * float(over) / float(w * h), over,
	])
	return Image.create_from_data(w, h, false, Image.FORMAT_L8, diff).save_png(path) == OK


func _arg(prefix: String) -> String:
	for arg: String in _args:
		if arg.begins_with(prefix):
			return arg.substr(prefix.length()).validate_filename()
	return ""


func _finish(ok: bool, reason: String) -> void:
	print("PF96 RESULT pass=%s %s" % [ok, reason])
	quit(0 if ok else 1)
