extends RefCounted
## 仅供显式压力路线和离线脚本使用。独立视口与独立队列避免测试破坏、相机或材质留在当前房间。
const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
const World := preload("res://scripts/destruct_kit/dk_world.gd")
const City := preload("res://scripts/city/city_dk.gd")
const NyLevel := preload("res://scripts/nyc/ny_level.gd")
const NySrc := preload("res://scripts/destruct_kit/dk_src_ny.gd")
const SfLevel := preload("res://scripts/sfgate/sf_level.gd")
const LIMIT_US := 1200

# 沿用 PF-110 网页 24 栋的楼号、断高、顺序和种子。现版 63、114 的旧锚点已成空地，
# 259、29、1 经联机图层修补后旧格也已清空，改取仍属同楼的真实栅格，命中检查不放宽。
# 开始前检查楼号、部件和断高，末尾检查同批桌面摘要，换地图数据后必须重新核实两端。
const EVENTS := {
	"city": [
		[63, Vector3(168.5, 0.0, 87.5)], [114, Vector3(-57.5, 2.5, 69.5)],
		[259, Vector3(-21.5, 8.0, 170.5)], [619, Vector3(-81.5, 18.5, 393.5)],
		[750, Vector3(393.5, 8.0, 42.5)], [141, Vector3(-73.5, 10.5, -232.5)],
		[515, Vector3(-460.5, 16.0, 135.5)], [516, Vector3(-408.5, 18.5, 136.5)],
		[709, Vector3(311.5, 8.0, -295.5)], [560, Vector3(-295.5, 18.5, 499.5)],
		[29, Vector3(46.5, 0.0, -135.5)], [1, Vector3(114.5, 2.5, 91.5)],
	],
	"nyc": [
		[1968, Vector3(-133.5, 16.0, 420.5)], [1965, Vector3(-444.5, 18.5, -313.5)],
		[1962, Vector3(-696.5, 16.0, 417.5)], [1957, Vector3(356.5, 18.5, -705.5)],
		[1950, Vector3(366.5, 16.0, -136.5)], [1683, Vector3(-557.5, 18.5, 13.5)],
		[1928, Vector3(592.5, 16.0, -59.5)], [1805, Vector3(-677.5, 18.5, -223.5)],
		[1310, Vector3(266.5, 24.0, 131.5)], [1534, Vector3(-750.5, 10.5, 687.5)],
		[843, Vector3(-283.5, 16.0, 60.5)], [545, Vector3(381.5, 18.5, 692.5)],
	],
}
const EXPECT := {
	"city": {"cuts": 12, "forced": 1504, "order": 3071182318, "geometry": 1388526863, "voxels": 2805121273, "signals": 1796113385},
	"nyc": {"cuts": 12, "forced": 2715, "order": 172545780, "geometry": 644655499, "voxels": 3894298964, "signals": 3433150462},
}


# 只在独立夹具量原入队调用。候选数保留重复键和旧队位，不能当成新增块数。
class TimedWorld extends World:
	var enqueue_us := -1
	var enqueue_candidates := -1
	var enqueue_calls := 0

	func _enqueue_cut(redo: PackedInt64Array, local_only := false) -> void:
		var start := Time.get_ticks_usec()
		super._enqueue_cut(redo, local_only)
		enqueue_us = Time.get_ticks_usec() - start
		enqueue_candidates = redo.size()
		enqueue_calls += 1


# 不复用上一轮的洞、受损列与承重表。离线及网页走同一组原始数据、相同时间边界和摘要。
static func cut(id: String, tree: SceneTree, source: Grid, period: float, keep: Callable) -> Dictionary:
	var host := SubViewport.new()
	host.size = Vector2i(2, 2)
	host.own_world_3d = true
	host.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.process_mode = Node.PROCESS_MODE_DISABLED
	tree.root.add_child(host)
	var w := TimedWorld.new()
	w.g = Grid.new()
	for key: String in ["r_x0", "r_z0", "r_w", "r_h", "raster", "raster_offset", "raster_stride", "raster_core",
			"p_base", "p_top", "p_floor", "p_bld", "b_top", "b_rect", "cy_min", "cy_max"]:
		w.g.set(key, source.get(key))
	w.g.setup()
	w.period = period
	w.room_authority = true
	w.tier = 2
	w.quad_shader = City.SH_QUAD if id == "city" else NyLevel.SH_DK_QUAD
	host.add_child(w)
	w.set_process(false)
	var result := await _cut_run(id, tree, keep, w)
	result["tier"] = w.tier
	result["low_memory"] = w.low_memory
	host.free()
	result["released"] = not is_instance_valid(w)
	return result


static func _cut_run(id: String, tree: SceneTree, keep: Callable, w: TimedWorld) -> Dictionary:
	var g := w.g
	var seen := []
	w.collapse_begin.connect(func(b: int, y: float, anim: bool) -> void: seen.append([b, y, anim]))
	w.collapse_end.connect(func(b: int, y: float) -> void: seen.append([b, y]))
	var rows := []
	var samples := []
	var ticks: Array[int] = []
	var cuts: Array[int] = []
	var enqueues: Array[int] = []
	var limit := Time.get_ticks_msec() + 120000
	for event: Array in EVENTS[id]:
		await tree.process_frame
		if not keep.call() or Time.get_ticks_msec() > limit:
			return {"ok": false, "reason": "切图或超时", "rows": rows}
		var b: int = event[0]
		var at: Vector3 = event[1]
		var cut := at.y
		var part := g.part_at(at.x, at.z)
		if part <= 0 or g.p_bld[part] != b or g.p_top[part] <= cut + 3.0:
			return {"ok": false, "reason": "楼号或断高与实图快照不符", "building": b}
		# 与桌面固定样本相同的球形破坏、共享种子和高低断面合并，均在同步截断计时之外。
		w._cam = at
		var hit := g.blast(at, 5.0, 11000 + b)
		if hit["keys"].is_empty():
			return {"ok": false, "reason": "预挖未命中", "building": b}
		for k: int in hit["keys"]:
			g.ensure(k)
		g.integrity(b, floori(cut / Grid.CS))
		w.room_cut(b, cut + 1.0, [])
		w.room_cut(b, cut, [])
		if w.collapses_pending() != 1:
			return {"ok": false, "reason": "截断未合并", "building": b}
		# 前缀复用会改变每次准备能做的列数。另加总耗时，避免只看最后一步把工作转移误认为节省。
		var queued_before := w._queued.size()
		var prep_start := int(w.stats["prep_us"])
		var ticks_total := 0
		var prep_steps := 0
		var prefix_max := 0
		while w.collapses_pending() > 0:
			await tree.process_frame
			if not keep.call() or Time.get_ticks_msec() > limit:
				return {"ok": false, "reason": "列准备中切图或超时", "building": b, "rows": rows}
			var p0 := int(w.stats["prep_us"])
			var c0 := int(w.stats["cut_us"])
			var t0 := Time.get_ticks_usec()
			w._tick_collapse()
			var dt := Time.get_ticks_usec() - t0
			ticks_total += dt
			if w.collapses_pending() > 0:
				if w.enqueue_calls != rows.size() or w._queued.size() != queued_before or g.b_cut[b] < 1.0e6 or seen.size() != rows.size() * 2:
					return {"ok": false, "reason": "准备步已提前入队", "building": b, "rows": rows}
				prefix_max = maxi(prefix_max, dt)
				prep_steps += 1
				continue
			var prep := int(w.stats["prep_us"]) - p0
			var grid_us := int(w.stats["cut_us"]) - c0
			# 入队属于原余项，保留旧口径。网页计时可能单次为零，用调用次数防止沿用上栋读数。
			if w.enqueue_calls != rows.size() + 1 or w.enqueue_us < 0 or w.enqueue_us > dt - prep - grid_us \
					or w.enqueue_candidates < w._queued.size() - queued_before:
				return {"ok": false, "reason": "入队次数、计时或候选数量异常", "building": b, "rows": rows,
						"calls": w.enqueue_calls, "enqueue_us": w.enqueue_us, "enqueue_candidates": w.enqueue_candidates,
						"other_us": dt - prep - grid_us, "added": w._queued.size() - queued_before}
			ticks.append(dt)
			cuts.append(grid_us)
			enqueues.append(w.enqueue_us)
			rows.append({"b": b, "prefix_max_us": prefix_max, "prep_steps": prep_steps, "prep_tail_us": prep, "cut_us": grid_us,
					"tick_us": dt, "other_us": dt - prep - grid_us,
					"enqueue_us": w.enqueue_us, "enqueue_candidates": w.enqueue_candidates,
					"prep_total_us": int(w.stats["prep_us"]) - prep_start, "ticks_total_us": ticks_total})
		if g.b_cut[b] != cut or w._cut.decode_u16(b * 4) != roundi((cut + 64.0) * 4.0) or not g._preparing.is_empty() \
				or seen.size() != rows.size() * 2 or seen[-2] != [b, cut, false] or seen[-1] != [b, cut]:
			return {"ok": false, "reason": "断面或起落回调不符", "building": b, "rows": rows}
		await tree.process_frame
		for dx in range(-2, 12):
			var x := at.x + dx
			samples.append([g.top_below(x, at.z, cut + 16.0), g.bottom_above(x, at.z, cut - 12.0),
					g.vox_at(floori(x), floori(cut), floori(at.z))])
	# 本夹具只由截断入队且不消费，首次强制顺序就是队序。拆出实际强制位后仍对照旧版四项摘要。
	var keys := w._queued.keys()
	var flags := w._queued.values()
	var forced := []
	for i in keys.size():
		var bits := int(flags[i])
		if bits & World.FORCE_CUT:
			forced.append(keys[i])
		flags[i] = bits & ~World.FORCE_CUT
	var order := hash([keys, flags, forced, w._buckets])
	var geometry := hash([g.b_cut, w._cut, samples, g.chunk_ops.keys(), g.col_dmg.keys(), g.applied, g.lat_b, g._lat_evicted, g.b_total])
	# 保留桌面顺序逐块验证，验算分帧，不把它记进提交耗时。
	var voxels := 0
	var until := Time.get_ticks_usec() + 2500
	for k: int in g.chunk_ops.keys():
		voxels = hash([voxels, k, g.ensure(k)])
		if Time.get_ticks_usec() >= until:
			await tree.process_frame
			if not keep.call() or Time.get_ticks_msec() > limit:
				return {"ok": false, "reason": "验算中切图或超时", "rows": rows}
			until = Time.get_ticks_usec() + 2500
	var proof := {"cuts": rows.size(), "forced": forced.size(), "order": order, "geometry": geometry, "voxels": voxels, "signals": hash(seen)}
	return {"ok": proof == EXPECT[id] and forced == keys and w._cut_wait.is_empty() and w._cut_dirty and int(w.stats["collapse_inst"]) == rows.size(),
			"evidence": proof, "budget_us": LIMIT_US, "tick_us": _cut_dist(ticks), "cut_us": _cut_dist(cuts),
			"enqueue_us": _cut_dist(enqueues), "rows": rows}


static func _cut_dist(values: Array[int]) -> Dictionary:
	values.sort()
	var over := 0
	for v: int in values:
		if v > LIMIT_US:
			over += 1
	var n := values.size()
	return {"n": n, "p50": values[ceili(n * 0.50) - 1], "p95": values[ceili(n * 0.95) - 1], "max": values[-1], "over": over}


# 旧版对照也通过同一入口，避免另换加载路线。探针只读实图静态数据，禁止向房间注入破坏事件。
static func run(main: Node, lv: Node, tree: SceneTree) -> Dictionary:
	var id := str(main.get("_level_id"))
	var keep := func() -> bool:
		return is_instance_valid(main) and is_instance_valid(lv) and main.get("level") == lv and lv.is_inside_tree() and not lv.is_queued_for_deletion()
	if not keep.call() or id not in ["city", "nyc", "sfgate"]:
		return {"valid": false, "reason": "地图不可用"}
	var scene := lv.get("_scene") as Node if id == "sfgate" and not lv.has_method("dk_test_point") else lv
	if not is_instance_valid(scene):
		return {"valid": false, "reason": "缺少场景"}
	var mem0 := _mem()
	var src := Grid.new()
	var period := 0.0
	var params := {}
	var start := Time.get_ticks_usec()
	if id == "city":
		var data := lv.get("data") as Object
		if data == null or (data.get("bid") as PackedByteArray).is_empty():
			return {"valid": false, "reason": "缺少涩谷栅格"}
		City.DkSrcCity.fill(src, data, City.HALF_M)
		period = float(data.get("period"))
	elif id == "nyc":
		params = NySrc.fill(src, NyLevel.NyData.file_path("dk.bin.gz"))
	elif id == "sfgate":
		params = SfLevel.DkSrcSf.fill(src, SfLevel.SfData.file_path("dk.bin.gz"), scene.get("_bld_wc"))
	if id != "city" and params.is_empty():
		return {"valid": false, "reason": "缺少破坏栅格"}
	var out := {"valid": true, "map": id, "init_us": Time.get_ticks_usec() - start}
	if id != "sfgate":
		var result := await cut(id, tree, src, period, keep)
		out["cut"] = result
		out.valid = bool(result.ok) and bool(result.released)
	if OS.get_cmdline_user_args().has("--pf159-cut-only"):
		out.valid = bool(out.valid) and out.has("cut")
		return out
	if not keep.call():
		return {"valid": false, "reason": "已离场"}
	var host := SubViewport.new()
	host.size = Vector2i(lv.get_viewport().get_visible_rect().size)
	host.own_world_3d = true
	host.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(host)
	var stress := await _stress(host, lv, scene, id, tree, src, period, params, keep)
	host.free()
	src = null
	params.clear()
	await tree.process_frame
	out["stress"] = stress
	out["before"] = mem0
	out["after"] = _mem()
	out["released"] = not is_instance_valid(host)
	out.valid = bool(out.valid) and bool(stress.valid) and bool(out.released) and keep.call()
	return out


static func _mem() -> Dictionary:
	return {"bytes": OS.get_static_memory_usage(), "video": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
			"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))}


# 只跟随当前场景的稳帧系数、帧头时刻、软预算，不替换房间的 DK 绑定或抢镜。
class StressWorld extends World:
	var pk: Node
	var begin := 0
	var points: Array[Vector3] = []
	var issued := 0
	var peak := 0
	var over := 0
	var bucket_over := 0
	var min_bus := 1000000
	var max_bus := 0
	var hottest := {}
	var peak_us := -1

	func _process(dt: float) -> void:
		if is_instance_valid(pk):
			load_k = float(pk.get("fx_k"))
			soft_us = int(pk.get("soft_us"))
			frame_t0 = int(pk.get("_f0"))
		if begin == 0:
			super._process(dt)
			return
		var elapsed := Time.get_ticks_usec() - begin
		# 同 PF-111 的 20 Hz / 600 发。即使发生长帧也最多追两发，压力到时停止发射，不能在清场期补数。
		if elapsed < 30000000:
			var due := mini(600, elapsed / 50000 + 1)
			for i in range(issued, mini(issued + 2, due)):
				blast(points[i % points.size()], 5.5, 1.0, Vector3.ZERO, false, 10000 + i)
				issued += 1
		var cpu := int(stats.frame_us)
		var buckets := int(stats.sched_us)
		var mesh := int(stats.meshed)
		var count := int(stats.processed)
		var flush := int(stats.flush_us)
		var tex := int(stats.tex_us)
		var upload := int(render.stats.upload_us)
		var replay := int(g.stats.carve_us)
		var vox := int(g.stats.vox_us)
		super._process(dt)
		cpu = int(stats.frame_us) - cpu
		buckets = int(stats.sched_us) - buckets
		over += int(cpu > last_budget_us)
		bucket_over += int(buckets > last_budget_us)
		min_bus = mini(min_bus, last_budget_us)
		max_bus = maxi(max_bus, last_budget_us)
		peak = maxi(peak, shown.size())
		if cpu > peak_us:
			peak_us = cpu
			hottest = {"cpu_us": cpu, "bus_us": last_budget_us, "bucket_us": buckets, "meshed": int(stats.meshed) - mesh,
					"processed": int(stats.processed) - count, "flush_us": int(stats.flush_us) - flush,
					"upload_us": int(render.stats.upload_us) - upload, "state_us": int(stats.tex_us) - tex,
					"carve_us": int(g.stats.carve_us) - replay, "vox_us": int(g.stats.vox_us) - vox}

	func pending() -> Dictionary:
		return {"near": backlog_near(), "visible": backlog_view(), "queue": _queued.size(), "offview": _offview.size(),
				"parked": _parked, "pending": blasts_pending(), "pages": _cols_dirty.size(), "shown": shown.size(),
				"consumed": stats.blasts, "total": backlog()}


static func _stress(host: SubViewport, lv: Node, scene: Node, id: String, tree: SceneTree, src: Grid,
		period: float, params: Dictionary, keep: Callable) -> Dictionary:
	var w := StressWorld.new()
	var sp: Vector3 = scene.call("dk_test_point") if id == "sfgate" else lv.call("spawn_point")
	# 旧金山出生在桥上，沿用 DK 自检的南岸草地。另两图从出生点按原 96 条射线向外找实墙。
	for i in 96:
		var ray := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 96.0)
		for distance in range(8, 240, 2):
			var p := sp + distance * ray
			var part := src.part_at(p.x, p.z)
			if part > 0 and src.p_top[part] - src.p_base[part] >= 8.0:
				p.y = src.p_base[part] + minf(4.0 + 7.0 * (i % 5), src.p_top[part] - src.p_base[part] - 1.0)
				w.points.append(p)
				break
	if w.points.is_empty():
		w.free()
		return {"valid": false, "reason": "采样未命中实墙"}
	w.g = src
	w.room_authority = true
	w.process_priority = 50
	w.pk = lv.get_node_or_null("PkLevel")
	w.tier = 2
	if id == "city":
		var data := lv.get("data") as Object
		var world := lv.get("world") as Object
		var pixels := await City.DkSrcCity.prepare_room(data, City.HALF_M, lv)
		if not keep.call() or pixels.is_empty():
			w.free()
			return {"valid": false, "reason": "城市纹理未完成"}
		var bid := ImageTexture.create_from_image(Image.create_from_data(src.r_w, src.r_h, false, Image.FORMAT_RG8, pixels))
		w.quad_shader = City.SH_QUAD
		w.quad_params = {"bdata": world.get("_bdata_tex"), "dk_bid": bid, "dk_r0": Vector2i(src.r_x0, src.r_z0),
				"dk_rsz": Vector2i(src.r_w, src.r_h)}
		var material := world.get("mat_bldg") as ShaderMaterial
		for param: String in ["signs", "far_win"]:
			var value: Variant = material.get_shader_parameter(param)
			if value != null:
				w.quad_params[param] = value
		w.chip_life = City.CHIP_LIFE
		w.big_life = City.BIG_LIFE
		w.period = period
		w.mirror_half = period * 0.5
		if period > 0.0:
			for iz in range(-1, 2):
				for ix in range(-1, 2):
					if ix != 0 or iz != 0:
						w.mirrors.append(Vector3(ix * period, 0, iz * period))
	elif id == "nyc":
		w.quad_shader = NyLevel.SH_DK_QUAD
		w.quad_params = {"dk_part": params.part_tex, "dk_ptab": params.ptab_tex, "dk_r0": params.r0, "dk_rsz": params.rsz}
	else:
		w.quad_shader = SfLevel.SH_DK_QUAD
		w.quad_params = {"dk_tidx": params.tidx_tex, "dk_atlas": params.atlas_tex, "dk_ptab": params.ptab_tex,
				"dk_r0": params.r0, "dk_tn": params.tn}
	w.quad_params["srgb_in"] = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	var eye := Camera3D.new()
	var old := lv.get_viewport().get_camera_3d()
	if is_instance_valid(old):
		eye.fov = old.fov
		eye.far = old.far
	host.add_child(eye)
	eye.global_transform = Transform3D(Basis.from_euler(Vector3(-0.5, float(lv.call("spawn_yaw")), 0.0)), sp + Vector3.UP * 90.0)
	host.add_child(w)
	var settle := Time.get_ticks_usec()
	while Time.get_ticks_usec() - settle < 2000000:
		await tree.process_frame
		if not keep.call():
			return {"valid": false, "reason": "稳镜时已离场"}
	w.reset_stats()
	var ft: Array[int] = []
	w.begin = Time.get_ticks_usec()
	var prev := w.begin
	while prev - w.begin < 30000000:
		await tree.process_frame
		if not keep.call():
			return {"valid": false, "reason": "压力中已离场"}
		var now := Time.get_ticks_usec()
		ft.append(now - prev)
		prev = now
	var elapsed := prev - w.begin
	w.begin = 0
	ft.sort()
	var p95 := ft[floori((ft.size() - 1) * 0.95)]
	var sample := {"valid": false, "elapsed_us": elapsed, "frames": ft.size(), "p50_us": ft[(ft.size() - 1) / 2],
			"p95_us": p95, "max_us": ft[-1], "points": w.points.size(), "points_hash": hash(w.points),
			"issued": w.issued, "peak": w.peak, "tier": w.tier, "low_memory": w.low_memory, "size": str(host.size),
			"pk": is_instance_valid(w.pk), "min_us": w.min_bus, "max_budget_us": w.max_bus, "cpu_over": w.over,
			"sched_over": w.bucket_over, "peak_frame": w.hottest, "stats": w.stats.duplicate(), "end": w.pending(),
			"grid": src.stats.duplicate(), "render": w.render.stats.duplicate(), "debris": w.debris.stats.duplicate(), "mem": _mem()}
	while Time.get_ticks_usec() - prev < 5000000:
		await tree.process_frame
		if not keep.call():
			return {"valid": false, "reason": "排空中已离场"}
	sample["rest"] = w.pending()
	sample.valid = p95 <= 40000 and w.issued == 600 and int(w.stats.blasts) == 600 and int(w.stats.hit) > 0 and w.peak > 0 \
			and w.blasts_pending() == 0 and w.backlog_near() == 0 and w.backlog_view() == 0 and w.collapses_pending() == 0
	return sample
