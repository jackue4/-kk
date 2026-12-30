extends SceneTree
## PF-52c 涩谷 Web 档远景减量 + 碎块池收口探针（窗口跑，不能 headless）。
## 进涩谷后：
##   1. 远 / 中 / 近三个固定机位各静置 1 秒、采 2 秒：绘制调用、图元 p50，帧时分位，提交给 GPU 的树实例（整模 / 低模）、
##      400 米内实际画出的低模树、可见楼格 / 外圈合并组 / 镜像楼体数；
##   2. 「大招」：同一帧在一栋楼上打 12 下 7 米爆破，采 3 秒：碎块活跃峰值、跳过 / 顶掉的碎块、最长帧；
##   3. 「坍塌」：走游戏原有坍塌队列塌一栋，采到塌完（最多 20 秒）：同上；
##   每段一张截图（共 5 张），基线 / 优化各跑一遍就是 5 对。末行 PF52C RESULT pass=<bool> …
##
## 用法（在 游戏源码/ 下；基线和优化各起一个进程，避免预热缓存和受损状态串用；手机档加 --touch）：
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf52c_far_lod_check.gd -- --max-lv --touch --pf52c-baseline
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf52c_far_lod_check.gd -- --max-lv --touch --pf52c-compare=base
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf52c_far_lod_check.gd -- --max-lv --pf52c-baseline
##   godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 -s res://_tasks/perf/pf52c_far_lod_check.gd -- --max-lv --pf52c-compare=base
## 截图：_shots/pf52c/pf52c_<base|on>_<desktop|touch>_<far|mid|near|ult|collapse>.png，缩略图 _shots/preview/ 下同名 .jpg；
## 读数：_shots/pf52c/pf52c_<同上>.json。--pf52c-tag=<名> 改 base/on 这一段（多轮复测用）。
## --pf52c-compare=<基线 tag>：读同档基线 json 打印差值，并判：手机档远 / 中机位绘制调用和图元都要比基线低；
##   桌面档三机位绘制调用、图元和基线差在 2% 内（桌面档画面必须不变）。不给就只判本轮自身。

const CITY_SCENE := "res://scripts/city/city_test.tscn"
const SHOT_DIR := "res://_shots/pf52c"
const PREVIEW_DIR := "res://_shots/preview"
const ULT_AT := Vector2(34.0, -83.0)          # 大招打的楼（同 PF-52a 的第 3 个打点）
const COLLAPSE_AT := Vector2(-18.0, -44.0)    # 塌的楼（同 PF-52a 的第 1 栋）
const DESKTOP_TOLERANCE := 0.02

var _args := OS.get_cmdline_user_args()
var _baseline := _args.has("--pf52c-baseline")
var _camera: Camera3D
var _city: Node
var _world: Node
var _props: Node
var _debris: Node
var _mobile := false
var _tag := ""
var _rows := {}
var _failures := PackedStringArray()
var _tree_meshes := {}          # 树格 / 近处整模用到的 MultiMesh → "hi" / "lo"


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
	_props = _world.get("props") as Node
	_debris = _world.get("debris") as Node
	_mobile = bool(_city.get("mobile"))
	_check(_mobile == (OS.has_feature("web") or _args.has("--touch") or DisplayServer.is_touchscreen_available()), "profile")
	_tag = _arg("--pf52c-tag=", "base" if _baseline else "on") + ("_touch" if _mobile else "_desktop")
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR)) != OK \
			or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PREVIEW_DIR)) != OK:
		_finish("reason=shot_directory")
		return
	# 等黑场后的预热、道具显示和第一轮远景切换稳定下来
	await create_timer(2.0, true, false, true).timeout

	# ---- 开关状态：lite 档开、桌面档和基线都不开 ----
	var tree_lod := bool(_props.get("tree_lod"))
	var far_stats: Dictionary = _world.call("far_lod_stats")
	var cap := int(_debris.get("_cap"))
	var expect_on := _mobile and not _baseline
	var expect_cap := (420 if _mobile else 1600) if _baseline else (96 if _mobile else 240)
	_check(tree_lod == expect_on, "tree_lod_switch")
	_check(bool(far_stats.get("on")) == expect_on, "building_lod_switch")
	_check(not expect_on or int(far_stats.get("groups", 0)) > 0, "far_groups_built")
	_check(cap == expect_cap, "debris_cap")
	print("PF52C SETUP mode=%s tree_lod=%s far=%s debris_cap=%d" % [_tag, tree_lod, JSON.stringify(far_stats), cap])
	_index_tree_meshes()

	# ---- 三机位 ----
	_place_camera()
	var hud := current_scene.get("hud") as CanvasItem
	if hud != null:
		hud.visible = false       # FPS 读数会让两边截图对不上
	var street_y := float(_city.call("ground", 22.0, 26.0)) + 2.5
	var views := [
		["far", Vector3(-160.0, 200.0, 260.0), Vector3(20.0, 12.0, -40.0)],      # 半空俯瞰（同 PF-52a air），外圈环带和远树都在画面里
		["mid", Vector3(150.0, 55.0, 170.0), Vector3(-60.0, 18.0, -40.0)],       # 楼顶高度斜看，120 / 400 米切换带横穿画面
		["near", Vector3(22.0, street_y, 26.0), Vector3(-14.0, street_y + 4.0, -34.0)],   # 街道（同 PF-52a street）
	]
	var shots_ok := true
	for view: Array in views:
		_camera.look_at_from_position(view[1], view[2])
		await create_timer(1.0, true, false, true).timeout
		var key: String = view[0]
		var row := await _measure_view()
		row.merge(_count_visible())
		_rows[key] = row
		print("PF52C VIEW mode=%s %s %s" % [_tag, key, JSON.stringify(row)])
		shots_ok = await _shot(key) and shots_ok

	# ---- 大招 + 坍塌：碎块峰值和最长帧 ----
	var ult := await _ult()
	_rows["ult"] = ult
	shots_ok = bool(ult.get("shot")) and shots_ok
	var col := await _collapse()
	_rows["collapse"] = col
	shots_ok = bool(col.get("shot")) and shots_ok
	_check(shots_ok, "shots")
	for key: String in ["ult", "collapse"]:
		var r: Dictionary = _rows[key]
		_check(int(r["peak"]) > 0, key + "_debris_spawned")
		_check(int(r["peak"]) <= cap, key + "_debris_peak_le_cap")

	var f := FileAccess.open("%s/pf52c_%s.json" % [SHOT_DIR, _tag], FileAccess.WRITE)
	_check(f != null, "save_metrics")
	if f != null:
		f.store_string(JSON.stringify(_rows, "\t"))
		f = null
	_compare(_arg("--pf52c-compare=", ""))
	_finish("mode=%s mobile=%s cap=%d far_draw=%s far_prims=%s mid_draw=%s mid_prims=%s near_draw=%s near_prims=%s ult_peak=%d ult_max_ms=%.2f collapse_peak=%d collapse_max_ms=%.2f" % [
		_tag, _mobile, cap, _rows["far"]["draw_p50"], _rows["far"]["primitives_p50"], _rows["mid"]["draw_p50"], _rows["mid"]["primitives_p50"],
		_rows["near"]["draw_p50"], _rows["near"]["primitives_p50"], int(ult["peak"]), float(ult["max_ms"]), int(col["peak"]), float(col["max_ms"])])


func _place_camera() -> void:
	# 独立相机，避免角色移动、镜头平滑影响对照；投影和远裁面沿用本关相机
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
	var until := prev + 2_000_000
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


# ---------- 可见树 / 楼 ----------

## 记下哪些 MultiMesh 是树：道具主表切出来的格（近 / 远两档或 lite 的单档低模）和 lite 的近处整模
func _index_tree_meshes() -> void:
	_tree_meshes.clear()
	var kinds: Dictionary = _props.get("_kinds")
	if not kinds.has("tree"):
		return
	var master: MultiMesh = (kinds["tree"] as Dictionary)["mm"]
	var cells: Dictionary = _props.get("_cells")
	if cells.has(master):
		for g: Array in (cells[master] as Dictionary)["g"]:
			for lv in g.size():
				# 桌面 / 基线：[整模, 低模]；lite：只有低模一档
				_tree_meshes[g[lv]] = "lo" if (lv == 1 or bool(_props.get("tree_lod"))) else "hi"
	var near := _props.get("_tree_near") as MultiMeshInstance3D
	if near != null:
		_tree_meshes[near.multimesh] = "near"


func _count_visible() -> Dictionary:
	var planes := _camera.get_frustum()
	var cp := _camera.global_position
	var out := {"trees_hi": 0, "trees_lo": 0, "trees_lo_shown": 0, "tree_nodes": 0,
		"bldg_tiles": 0, "bldg_far_groups": 0, "mirror_bldg_far": 0, "mirror_bldg_full": 0}
	var far_mat: Variant = _world.get("_mat_far")
	var consts: Dictionary = _props.get_script().get_script_constant_map()
	var lite_far := float(consts.get("TREE_FAR_LITE", 400.0)) if bool(_props.get("tree_lod")) else 0.0
	var stack: Array[Node] = [_world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch: Node in n.get_children():
			stack.append(ch)
		var gi := n as GeometryInstance3D
		if gi == null or not gi.is_visible_in_tree():
			continue
		var box := gi.global_transform * gi.get_aabb()
		if not _in_frustum(box, planes):
			continue
		var dist := box.get_center().distance_to(cp)
		if (gi.visibility_range_begin > 0.0 and dist < gi.visibility_range_begin) or (gi.visibility_range_end > 0.0 and dist >= gi.visibility_range_end):
			continue
		var mmi := gi as MultiMeshInstance3D
		if mmi != null and _tree_meshes.has(mmi.multimesh):
			var tier: String = _tree_meshes[mmi.multimesh]
			var mm := mmi.multimesh
			var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			out["tree_nodes"] = int(out["tree_nodes"]) + 1
			if tier == "lo":
				out["trees_lo"] = int(out["trees_lo"]) + count
				if lite_far > 0.0:
					# 低模格里还要过着色器的逐棵远端（lod_far）和近处藏掉（零缩放）
					for i in count:
						var t := mm.get_instance_transform(i)
						if t.basis.get_scale().x > 0.0 and (gi.global_transform * t.origin).distance_to(cp) < lite_far:
							out["trees_lo_shown"] = int(out["trees_lo_shown"]) + 1
				else:
					out["trees_lo_shown"] = int(out["trees_lo_shown"]) + count
			else:
				out["trees_hi"] = int(out["trees_hi"]) + count
			continue
		var mi := gi as MeshInstance3D
		if mi == null:
			continue
		var nm := String(mi.name)
		if mi.get_parent() == _world and nm.begins_with("T"):
			out["bldg_tiles"] = int(out["bldg_tiles"]) + 1
		elif mi.get_parent() != null and mi.get_parent().name == &"FarBldg":
			out["bldg_far_groups"] = int(out["bldg_far_groups"]) + 1
		elif nm == "Building":
			var key := "mirror_bldg_far" if far_mat != null and mi.material_override == far_mat else "mirror_bldg_full"
			out[key] = int(out[key]) + 1
	return out


static func _in_frustum(box: AABB, planes: Array[Plane]) -> bool:
	for pl: Plane in planes:
		# 包围盒朝平面法线最远的角都在外侧 → 整个在视锥外
		var corner := Vector3(box.end.x if pl.normal.x >= 0.0 else box.position.x,
			box.end.y if pl.normal.y >= 0.0 else box.position.y,
			box.end.z if pl.normal.z >= 0.0 else box.position.z)
		if pl.distance_to(corner) < 0.0:
			return false
	return true


# ---------- 大招 / 坍塌 ----------

func _ult() -> Dictionary:
	var data: Object = _world.get("d")
	var b := int(data.call("bid_at", ULT_AT.x, ULT_AT.y))
	var bases: PackedFloat32Array = data.get("b_base")
	var tops: PackedFloat32Array = data.get("b_top")
	var y := lerpf(bases[b], tops[b], 0.45) if b > 0 else float(_city.call("ground", ULT_AT.x, ULT_AT.y)) + 10.0
	var c := Vector3(ULT_AT.x + 0.5, y, ULT_AT.y + 0.5)
	_camera.look_at_from_position(c + Vector3(55.0, 22.0, 45.0), c)
	await create_timer(1.0, true, false, true).timeout
	_reset_debris()
	var accepted := 0
	# 同一帧 12 下：中心一下 + 两圈，模拟大招一次铺满一栋楼的爆点
	for i in 12:
		var ang := TAU * float(i) / 11.0
		var off := Vector3.ZERO if i == 0 else Vector3(cos(ang), (float(i % 3) - 1.0) * 0.8, sin(ang)) * (4.0 if i < 6 else 8.0)
		if bool(_city.call("dx_city_blast", c + off, 7.0, 2.0, Vector3.ZERO, {})):
			accepted += 1
	var row := await _sample_debris(3_000_000, 350_000, "ult", false)
	row["hits"] = accepted
	print("PF52C ULT mode=%s %s" % [_tag, JSON.stringify(row)])
	return row


func _collapse() -> Dictionary:
	var data: Object = _world.get("d")
	var b := int(data.call("bid_at", COLLAPSE_AT.x, COLLAPSE_AT.y))
	var row := {}
	if b <= 0:
		row = {"peak": 0, "max_ms": 0.0, "shot": false, "reason": "no_building"}
		print("PF52C COLLAPSE mode=%s %s" % [_tag, JSON.stringify(row)])
		return row
	var bases: PackedFloat32Array = data.get("b_base")
	var tops: PackedFloat32Array = data.get("b_top")
	var c := Vector3(COLLAPSE_AT.x, lerpf(bases[b], tops[b], 0.5), COLLAPSE_AT.y)
	_camera.look_at_from_position(c + Vector3(-70.0, 30.0, 60.0), c)
	await create_timer(1.0, true, false, true).timeout
	_reset_debris()
	var dk: Node = _city.get("dk")
	var old_cut := float(dk.call("cut_of", b))
	# 2026-12-12 删涩谷老体素破坏（没有 _request_collapse 了）：楼脚打一圈（同 --city-shot），让 DK 判承重塌掉
	var box: PackedInt32Array = data.get("b_box")
	var half: int = data.get("half")
	var x0 := float(box[b * 4] - half)
	var z0 := float(box[b * 4 + 1] - half)
	var x1 := float(box[b * 4 + 2] - half + 1)
	var z1 := float(box[b * 4 + 3] - half + 1)
	var ctr := Vector3((x0 + x1) * 0.5, 0.0, (z0 + z1) * 0.5)
	for i in 8:
		var a := float(i) / 8.0 * TAU
		var p := ctr + Vector3(cos(a) * (x1 - x0) * 0.42, bases[b] + 3.0 + float(i % 2) * 4.0, sin(a) * (z1 - z0) * 0.42)
		_city.call("dx_city_blast", p, 8.0, 1.6, (p - ctr).normalized(), {})
	row = await _sample_debris(20_000_000, 1_500_000, "collapse", true)
	row["fell"] = float(dk.call("cut_of", b)) < old_cut
	_check(bool(row["fell"]), "collapse_happened")
	print("PF52C COLLAPSE mode=%s %s" % [_tag, JSON.stringify(row)])
	return row


func _reset_debris() -> void:
	var rng := _debris.get("_rng") as RandomNumberGenerator
	rng.seed = 52                 # 两边同一串随机数，截图里碎块分布可比
	_debris.set("live_peak", int(_debris.get("live")))
	_debris.set("skipped", 0)
	_debris.set("evicted", 0)


## 采样到时长用完（drain = true 时塌完、碎块落定也提前收）；shot_after 微秒时截一张
func _sample_debris(span_us: int, shot_after: int, key: String, drain: bool) -> Dictionary:
	var frames := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	var prev := start
	var shot := false
	var shot_ok := false
	var peak_seen := 0
	while prev - start < span_us:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append(float(now - prev) / 1000.0)
		prev = now
		peak_seen = maxi(peak_seen, int(_debris.get("live")))
		if not shot and now - start >= shot_after:
			shot = true
			shot_ok = await _shot(key)
			prev = Time.get_ticks_usec()       # 截图读回不算进帧时
		# 只读取排空条件，避免在采样中首次载入整套压测依赖。
		if drain and shot and now - start > 3_000_000 and bool((load("res://_tasks/perf/pf117b_idle.gd") as GDScript).call("idle", _city)) \
				and int(_debris.get("live")) == 0:
			break
	if not shot:
		shot_ok = await _shot(key)
	frames.sort()
	var peak := maxi(peak_seen, int(_debris.get("live_peak")))
	return {"peak": peak, "skipped": int(_debris.get("skipped")), "evicted": int(_debris.get("evicted")),
		"frames": frames.size(), "p50_ms": _q(frames, 0.5), "p95_ms": _q(frames, 0.95),
		"max_ms": frames[-1] if not frames.is_empty() else 0.0, "shot": shot_ok}


# ---------- 截图、对照 ----------

func _shot(key: String) -> bool:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var name := "pf52c_%s_%s" % [_tag, key]
	var ok := img.save_png("%s/%s.png" % [SHOT_DIR, name]) == OK
	# 预览图给人看（CLAUDE.md：不直接读 _shots/*.png）
	var small := img.duplicate() as Image
	small.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	ok = small.save_jpg("%s/%s.jpg" % [PREVIEW_DIR, name], 0.85) == OK and ok
	print("PF52C SHOT %s/%s.png saved=%s" % [SHOT_DIR, name, ok])
	return ok


func _compare(base_tag: String) -> void:
	if base_tag.is_empty():
		return
	var path := "%s/pf52c_%s%s.json" % [SHOT_DIR, base_tag, "_touch" if _mobile else "_desktop"]
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		print("PF52C COMPARE missing=", path)
		_check(false, "compare_baseline_missing")
		return
	var base: Dictionary = data
	for key: String in ["far", "mid", "near"]:
		if not base.has(key):
			_check(false, "compare_" + key)
			continue
		for metric: String in ["draw_p50", "primitives_p50", "trees_hi", "trees_lo", "trees_lo_shown", "bldg_tiles", "bldg_far_groups", "p50_ms", "p95_ms", "max_ms"]:
			print("PF52C COMPARE %s %s %.2f -> %.2f" % [key, metric, float(base[key].get(metric, 0.0)), float(_rows[key].get(metric, 0.0))])
		var bd := float(base[key]["draw_p50"])
		var bp := float(base[key]["primitives_p50"])
		var ad := float(_rows[key]["draw_p50"])
		var ap := float(_rows[key]["primitives_p50"])
		if _mobile and not _baseline and key != "near":
			_check(ad < bd and ap < bp, "lite_%s_reduced" % key)
		elif not _mobile and not _baseline:
			_check(absf(ad - bd) <= bd * DESKTOP_TOLERANCE and absf(ap - bp) <= bp * DESKTOP_TOLERANCE, "desktop_%s_unchanged" % key)
	for key: String in ["ult", "collapse"]:
		if base.has(key):
			print("PF52C COMPARE %s peak %d -> %d max_ms %.2f -> %.2f" % [key, int(base[key]["peak"]), int(_rows[key]["peak"]),
				float(base[key]["max_ms"]), float(_rows[key]["max_ms"])])


func _arg(prefix: String, fallback: String) -> String:
	for a: String in _args:
		if a.begins_with(prefix):
			return a.substr(prefix.length()).validate_filename()
	return fallback


func _q(values: PackedFloat64Array, fraction: float) -> float:
	return values[clampi(ceili(values.size() * fraction) - 1, 0, values.size() - 1)] if not values.is_empty() else 0.0


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures.append(name)


func _finish(note: String) -> void:
	var ok := _failures.is_empty() and not note.begins_with("reason=")
	print("PF52C RESULT pass=%s %s failures=%s" % [ok, note, ",".join(_failures)])
	quit(0 if ok else 1)
