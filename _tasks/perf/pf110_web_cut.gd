extends "res://_tasks/sim_test/map_route.gd"
## 只在测量副本中给原 map_route.gd 改名 pf110_base.gd，再用本脚本替换入口并将首行改为继承 pf110_base.gd。
## --map-route=city,nyc --mr-rounds=1 --mr-secs=1 --mr-settle=1 --dk-tier=2
## 复用真实进图已有的内容包，不触发正式场景的首击、不往房间发送破坏。纽约只测独立夹具。
const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
const World := preload("res://scripts/destruct_kit/dk_world.gd")
const City := preload("res://scripts/city/city_dk.gd")
const NyLevel := preload("res://scripts/nyc/ny_level.gd")
const NySrc := preload("res://scripts/destruct_kit/dk_src_ny.gd")
const LIMIT_US := 1200

# 固定 pf110_cut.gd 的 cut54-a1 实图事件，无需在游戏里再建一个会重设随机序列的 SceneTree。
# 开始前检查楼号、部件和断高，末尾检查同批桌面摘要，换地图数据后必须重新核实两端。
const EVENTS := {
	"city": [
		[63, Vector3(165.5, 0.0, 83.5)], [114, Vector3(-51.5, 2.5, 63.5)],
		[259, Vector3(-21.5, 8.0, 169.5)], [619, Vector3(-81.5, 18.5, 393.5)],
		[750, Vector3(393.5, 8.0, 42.5)], [141, Vector3(-73.5, 10.5, -232.5)],
		[515, Vector3(-460.5, 16.0, 135.5)], [516, Vector3(-408.5, 18.5, 136.5)],
		[709, Vector3(311.5, 8.0, -295.5)], [560, Vector3(-295.5, 18.5, 499.5)],
		[29, Vector3(46.5, 0.0, -136.5)], [1, Vector3(114.5, 2.5, 90.5)],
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
	"city": {"cuts": 12, "forced": 1936, "order": 754582507, "geometry": 222527148, "voxels": 246778579, "signals": 1796113385},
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


func _shot(tag: String) -> void:
	await super._shot(tag)
	if tag not in ["city_far", "nyc_far"]:
		return
	var id := tag.trim_suffix("_far")
	var lv := m.get("level") as Node
	if not is_instance_valid(lv):
		_emit(id + ".cut", {"ok": false, "reason": "当前地图不可用"})
		return
	var start := Time.get_ticks_usec()
	var g := Grid.new()
	var period := 0.0
	if id == "city":
		var data := lv.get("data") as Object
		if data == null or (data.get("bid") as PackedByteArray).is_empty():
			_emit(id + ".cut", {"ok": false, "reason": "当前涩谷栅格不可用"})
			return
		City.DkSrcCity.fill(g, data, City.HALF_M)
		period = float(data.get("period"))
	elif NySrc.fill(g, NyLevel.NyData.file_path("dk.bin.gz")).is_empty():
		_emit(id + ".cut", {"ok": false, "reason": "当前纽约内容包缺少破坏栅格"})
		return
	# 独立视口不绘制也不复用玩家相机。自动调度关闭，只手动走单次真实坍塌步骤。
	var host := SubViewport.new()
	host.size = Vector2i(2, 2)
	host.own_world_3d = true
	host.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(host)
	var w := TimedWorld.new()
	w.g = g
	w.period = period
	w.room_authority = true
	w.tier = 2
	w.quad_shader = City.SH_QUAD if id == "city" else NyLevel.SH_DK_QUAD
	host.add_child(w)
	w.set_process(false)
	var init_us := Time.get_ticks_usec() - start
	var result := await _cut_run(id, lv, w)
	result["init_us"] = init_us
	result["wall_ms"] = _round(float(Time.get_ticks_usec() - start) / 1000.0)
	result["tier"] = w.tier
	result["low_memory"] = w.low_memory
	host.queue_free()
	await get_tree().process_frame
	_emit(id + ".cut", result)


func _cut_run(id: String, lv: Node, w: TimedWorld) -> Dictionary:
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
		await get_tree().process_frame
		if not is_instance_valid(lv) or m.get("level") != lv or Time.get_ticks_msec() > limit:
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
		while w.collapses_pending() > 0:
			await get_tree().process_frame
			if not is_instance_valid(lv) or m.get("level") != lv or Time.get_ticks_msec() > limit:
				return {"ok": false, "reason": "列准备中切图或超时", "building": b, "rows": rows}
			var p0 := int(w.stats["prep_us"])
			var c0 := int(w.stats["cut_us"])
			var t0 := Time.get_ticks_usec()
			w._tick_collapse()
			var dt := Time.get_ticks_usec() - t0
			ticks_total += dt
			if w.collapses_pending() > 0:
				if w.enqueue_calls != rows.size():
					return {"ok": false, "reason": "准备步已提前入队", "building": b, "rows": rows}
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
			rows.append({"b": b, "prep_steps": prep_steps, "prep_tail_us": prep, "cut_us": grid_us,
					"tick_us": dt, "other_us": dt - prep - grid_us,
					"enqueue_us": w.enqueue_us, "enqueue_candidates": w.enqueue_candidates,
					"prep_total_us": int(w.stats["prep_us"]) - prep_start, "ticks_total_us": ticks_total})
		if g.b_cut[b] != cut or w._cut.decode_u16(b * 4) != roundi((cut + 64.0) * 4.0) or not g._preparing.is_empty() \
				or seen.size() != rows.size() * 2 or seen[-2] != [b, cut, false] or seen[-1] != [b, cut]:
			return {"ok": false, "reason": "断面或起落回调不符", "building": b, "rows": rows}
		await get_tree().process_frame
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
			await get_tree().process_frame
			if not is_instance_valid(lv) or m.get("level") != lv or Time.get_ticks_msec() > limit:
				return {"ok": false, "reason": "验算中切图或超时", "rows": rows}
			until = Time.get_ticks_usec() + 2500
	var proof := {"cuts": rows.size(), "forced": forced.size(), "order": order, "geometry": geometry, "voxels": voxels, "signals": hash(seen)}
	return {"ok": proof == EXPECT[id] and forced == keys and w._cut_wait.is_empty() and w._cut_dirty and int(w.stats["collapse_inst"]) == rows.size(),
			"evidence": proof, "budget_us": LIMIT_US, "tick_us": _cut_dist(ticks), "cut_us": _cut_dist(cuts),
			"enqueue_us": _cut_dist(enqueues), "rows": rows}


func _cut_dist(values: Array[int]) -> Dictionary:
	values.sort()
	var over := 0
	for v: int in values:
		if v > LIMIT_US:
			over += 1
	var n := values.size()
	return {"n": n, "p50": values[ceili(n * 0.50) - 1], "p95": values[ceili(n * 0.95) - 1], "max": values[-1], "over": over}
