extends SceneTree
## 两图同一批实楼与种子。用同房入口排入并合并真实截断，逐步推进原调度函数，不让帧率、镜头或随机演出改变样本。
## godot --headless --path 游戏源码 -s res://_tasks/perf/pf110_cut.gd -- --dk-tier=2 --pf110-rounds=5
const City := preload("res://scripts/city/city_dk.gd")
const CityWorld := preload("res://scripts/city/city_world.gd")
const NyLevel := preload("res://scripts/nyc/ny_level.gd")
const NySrc := preload("res://scripts/destruct_kit/dk_src_ny.gd")
const World := preload("res://scripts/destruct_kit/dk_world.gd")
const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
const BUDGET := 1200
var failed := false
var rounds := 5
# 单独跑镜像对照，避免额外的旧版逐块入桶检查影响常规计时。
var mirror_check := OS.get_cmdline_user_args().has("--pf110-mirror")


# 镜像组会先塞入普通和回收任务，队序与首次强制顺序不同。仅在不计时的预热轮保留原始重排输入，
# 后续用原逐块入口建立参照，真正计时的世界不挂接记录逻辑。
var _trace: Array[PackedInt64Array] = []


class TraceWorld extends World:
	var batches: Array[PackedInt64Array] = []

	func _enqueue_cut(redo: PackedInt64Array, local_only := false) -> void:
		batches.append(redo)
		super._enqueue_cut(redo, local_only)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error("PF110CUT " + reason)
		failed = true


# 用真实消费入口验证两种未提交情况。零名额确保准入失败，不依赖渲染器或帧率。
func _check_forced() -> void:
	var w := World.new()
	w.g = Grid.new()
	w.shown_cap = 0
	for i in World.BUCKETS:
		w._buckets.append([])
	var k := Grid.key(0, 0, 0)
	var other := Grid.key(1, 0, 0)
	w._enqueue_cut(PackedInt64Array([k, k, other]))
	_check(w._buckets[0] == [k, other] and w._queued[k] == (1 | World.FORCE_CUT), "截断重复入桶或标志不符")
	var flags := int(w._queued[other])
	w._queued.erase(other)
	w._buckets[0].pop_back()
	w._work(other, flags, Vector3.ZERO, Vector3.INF)
	_check(w._cut_wait.has(other) and not w._queued.has(other), "空读出队丢失截断要求")
	# 下一次只带普通挖孔位。若忘掉上次空读的要求，无脏标志时会直接跳过，无法到达准入检查。
	var cells := PackedInt64Array()
	cells.resize(Grid.N * Grid.LW)
	w.g.mat[other] = cells
	w._work(other, 1, Vector3.ZERO, Vector3.INF)
	_check(w._queued.get(other) == (4 | 8) and w._cut_wait.has(other), "空读后新任务没有继承强制要求")
	flags = int(w._queued[k])
	w._queued.erase(k)
	w._buckets[0].pop_back()
	w.g.mat[k] = cells
	w._work(k, flags, Vector3.ZERO, Vector3.INF)
	_check(w._queued.get(k) == (4 | 8 | World.FORCE_CUT) and w._offview == [other, k] and w._parked == 2,
			"准入失败后未保留强制位或挂起顺序错误")
	w.free()


func _run() -> void:
	_check_forced()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf110-rounds="):
			rounds = clampi(int(arg.get_slice("=", 1)), 1, 30)
	for city: bool in [true, false]:
		var src := Grid.new()
		var period := 0.0
		if city:
			var data := CityWorld.CityData.new()
			if not await data.load_all(null, self):
				_check(false, "涩谷加载失败")
				break
			City.DkSrcCity.fill(src, data, City.HALF_M)
			period = data.period
		else:
			var data := NyLevel.NyData.new()
			if not data.load_all() or NySrc.fill(src, NyLevel.NyData.file_path("dk.bin.gz")).is_empty():
				_check(false, "纽约加载失败")
				break
		var events := _events(src)
		var label := "city" if city else "nyc"
		if events.size() != 12:
			_check(false, label + " 可测楼数不足")
			break
		print("PF110CUT events ", label, " ", events)
		var expected := {}
		for prepared: bool in [false, true]:
			var series := {"prep_steps": [], "prep_tail_us": [], "cut_us": [], "tick_us": [], "other_us": [], "prep_total_us": [], "ticks_total_us": []}
			for run in range(-1, rounds):
				# 首轮只建立参考结果及预热代码，随后每轮重建状态，不复用上一轮已截断的楼。
				var proof := _replay(src, period, city, events, prepared, series if run >= 0 else {})
				if expected.is_empty():
					expected = proof
				_check(proof == expected, label + " 冷热列或重复回放结果不一致")
				if failed:
					quit(1)
					return
				await process_frame
			var result := {"map": label, "prepared": prepared, "rounds": rounds, "evidence": expected, "budget_us": BUDGET}
			for key: String in series:
				result[key] = _dist(series[key], key == "tick_us" or key == "cut_us")
			print("PF110CUT result ", JSON.stringify(result))
	print("PF110CUT ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _events(g: Grid) -> Array:
	# 按外接框覆盖块数乘楼高分层取样，含负载最大的四栋，同分按楼号固定。只选实际落在本楼的有墙栅格。
	var scores: Array[int] = []
	for b in range(1, g.b_top.size()):
		if not g.raster_core.is_empty() and g.raster_core[b] != 1:
			continue
		var o := b * 4
		var nx := (g.b_rect[o + 2] >> 3) - (g.b_rect[o] >> 3) + 1
		var nz := (g.b_rect[o + 3] >> 3) - (g.b_rect[o + 1] >> 3) + 1
		if nx > 0 and nz > 0 and g.b_top[b] > 12.0:
			scores.append((nx * nz * ceili(g.b_top[b] / Grid.CS) << 24) | b)
	scores.sort()
	var events := []
	var seen := {}
	for rank: int in [0, 1, 2, 3, 10, 25, 50, 100, 200, 350, 500, 700]:
		var start := rank if rank < 4 else maxi(4, scores.size() * rank / 1000)
		for i in range(start, scores.size()):
			var b := scores[-1 - i] & 0xffffff
			if seen.has(b):
				continue
			seen[b] = true
			var hit := _anchor(g, b, events.size() % 2 == 1)
			if hit.is_finite():
				events.append([b, hit])
				break
	return events


func _anchor(g: Grid, b: int, middle: bool) -> Vector3:
	var o := b * 4
	for z in range(g.b_rect[o + 1], g.b_rect[o + 3] + 1):
		for x in range(g.b_rect[o], g.b_rect[o + 2] + 1):
			var p := g.part_at(x, z)
			if p <= 0 or g.p_bld[p] != b:
				continue
			var cut := (floorf(g.p_base[p] / Grid.CS) + 1.0) * Grid.CS + (2.5 if middle else 0.0)
			if g.p_top[p] > cut + 3.0:
				return Vector3(x + 0.5, cut, z + 0.5)
	return Vector3.INF


func _replay(src: Grid, period: float, city: bool, events: Array, prepared: bool, series: Dictionary) -> Dictionary:
	var g := Grid.new()
	for key: String in ["r_x0", "r_z0", "r_w", "r_h", "raster", "raster_offset", "raster_stride", "raster_core",
			"p_base", "p_top", "p_floor", "p_bld", "b_top", "b_rect", "cy_min", "cy_max"]:
		g.set(key, src.get(key))
	g.setup()
	var w: World
	if mirror_check and series.is_empty():
		var traced := TraceWorld.new()
		_trace = traced.batches
		w = traced
	else:
		w = World.new()
	w.g = g
	w.period = period
	w.room_authority = true
	w.quad_shader = City.SH_QUAD if city else NyLevel.SH_DK_QUAD
	root.add_child(w)
	w.set_process(false)
	var first_forced := {}
	var reference: World
	if mirror_check:
		# 参照世界只执行未优化的逐块 _enqueue，不挂玩家、相机或渲染器。
		reference = World.new()
		reference.period = period
		for i in World.BUCKETS:
			reference._buckets.append([])
		_check((period > 0.0) == city, "两图镜像周期与实际不符")
	var signals_seen := []
	w.collapse_begin.connect(func(b: int, cut: float, anim: bool) -> void: signals_seen.append([b, cut, anim]))
	w.collapse_end.connect(func(b: int, cut: float) -> void: signals_seen.append([b, cut]))
	var samples := []
	# 只在镜像预热轮用原入口独立计数。跳过已有队位，按各栋单次调用重置连续段，不能跨楼虚增复用。
	var count_runs := mirror_check and series.is_empty() and not prepared
	var bucket_runs := {}
	var n := 0
	for event: Array in events:
		var b: int = event[0]
		var at: Vector3 = event[1]
		var cut := at.y
		w._cam = at
		# 先真实打孔并消费挖洞记录，覆盖已体素化、断口封顶、邻楼露墙以及重放路径。
		var hit := g.blast(at, 5.0, 11000 + b)
		_check(not hit["keys"].is_empty(), "爆点未命中 %d" % b)
		for k: int in hit["keys"]:
			g.ensure(k)
		if mirror_check:
			# 涩谷跨正负多周期及半周期，纽约不循环。交替预置正在排队和远处已回收的块，核实只并标志。
			var side := 1.0 if n % 2 == 0 else -1.0
			var shift := 0.5 if n % 3 == 0 else 2.0
			w._cam += Vector3(side * (period * shift + 11.25), 45.75, -side * (period * 2.0 + 23.5))
			reference._cam = w._cam
			var count := 0
			for k: int in hit["keys"]:
				if count == 0:
					w._enqueue(k, 2)
					reference._enqueue(k, 2)
				elif count == 1:
					w._park(k)
					reference._park(k)
				count += 1
		g.integrity(b, floori(cut / Grid.CS))
		w.room_cut(b, cut + 1.0, [])
		w.room_cut(b, cut, [])
		_check(w.collapses_pending() == 1, "截断未合并")
		# 备列组把主动准备也计入总账，冷列组按每次真实调度相加；两组保留原同步提交分位口径。
		var prep_start := int(w.stats["prep_us"])
		var external_us := 0
		if prepared:
			var before := Time.get_ticks_usec()
			# 预建组也带实际断高，让两组完整计入相同的静态主列准备工作。
			while not g.prep_cols(b, w._prep_us, cut):
				pass
			external_us = Time.get_ticks_usec() - before
		var ticks_total := external_us
		var steps := 0
		while w.collapses_pending() and steps < 1000:
			steps += 1
			var prep0 := int(w.stats["prep_us"])
			var cut0 := int(w.stats["cut_us"])
			var start := Time.get_ticks_usec()
			w._tick_collapse()
			var tick := Time.get_ticks_usec() - start
			ticks_total += tick
			# 只统计真正同步提交的那一步，前序准备步数单列，避免越慢、空步越多反而拉低分位数。
			if w.collapses_pending() == 0 and not series.is_empty():
				var prep := int(w.stats["prep_us"]) - prep0
				var grid := int(w.stats["cut_us"]) - cut0
				series["prep_steps"].append(steps - 1)
				series["prep_tail_us"].append(prep)
				series["cut_us"].append(grid)
				series["tick_us"].append(tick)
				series["other_us"].append(tick - prep - grid)
				series["prep_total_us"].append(external_us + int(w.stats["prep_us"]) - prep_start)
				series["ticks_total_us"].append(ticks_total)
		if mirror_check:
			# 原始重排允许重复块。按原顺序逐项合并，实际队列的每个标志位都要与参考一致。
			var previous := -1
			var added := 0
			var reads := 0
			for k: int in _trace[n]:
				if count_runs and not reference._queued.has(k):
					var bi := reference._bucket(reference._cam.distance_to(reference._chunk_center(k)))
					added += 1
					if bi != previous:
						reads += 1
						previous = bi
				first_forced[k] = true
				reference._enqueue(k, 1)
			if count_runs:
				bucket_runs[b] = [added, reads]
			_check(w._buckets == reference._buckets and w._queued.keys() == reference._queued.keys()
					and w._offview == reference._offview and w._parked == reference._parked, "镜像入桶或远块顺序不同")
			for k: int in reference._queued:
				var expected := int(reference._queued[k]) | (World.FORCE_CUT if first_forced.has(k) else 0)
				_check(w._queued.get(k) == expected, "队列普通标志或截断强制位错误")
		n += 1
		_check(g.b_cut[b] == cut and w._cut.decode_u16(b * 4) == roundi((cut + 64.0) * 4.0), "实际断面错误")
		_check(signals_seen.size() == n * 2 and signals_seen[-2] == [b, cut, false] and signals_seen[-1] == [b, cut], "起落信号错误")
		_check(g._preparing.is_empty() and w.collapses_pending() == 0, "准备或等待未收束")
		for dx in range(-2, 12):
			var x := at.x + dx
			samples.append([g.top_below(x, at.z, cut + 16.0), g.bottom_above(x, at.z, cut - 12.0),
					g.vox_at(floori(x), floori(cut), floori(at.z))])
	if count_runs:
		print("PF110CUT bucket_reads ", JSON.stringify(bucket_runs))
	# 读出重排队列和全部受影响块的数据，避免只看断高而漏掉旧孔洞或邻楼掉面。
	# 从真实队列拆出旧标志与强制集合。纯截断和首次入队同序，镜像组按独立记录还原首次强制次序。
	var keys := w._queued.keys()
	var bits := w._queued.values()
	var forced := {}
	for i in keys.size():
		var flags := int(bits[i])
		if flags & World.FORCE_CUT:
			forced[keys[i]] = true
		bits[i] = flags & ~World.FORCE_CUT
	_check(w._cut_wait.is_empty() and (forced == first_forced if mirror_check else forced.keys() == keys), "截断强制集合不同")
	var order := hash([keys, bits, first_forced.keys() if mirror_check else forced.keys(), w._buckets])
	var geometry := hash([g.b_cut, w._cut, samples, g.chunk_ops.keys(), g.col_dmg.keys(), g.applied, g.lat_b, g._lat_evicted, g.b_total])
	var voxels := 0
	for k: int in g.chunk_ops:
		voxels = hash([voxels, k, g.ensure(k)])
	_check(not forced.is_empty() and w._cut_dirty and int(w.stats["collapse_inst"]) == events.size(), "未覆盖即时截断")
	var proof := {"cuts": n, "forced": forced.size(), "order": order, "geometry": geometry, "voxels": voxels, "signals": hash(signals_seen)}
	if mirror_check:
		_check(w._parked > 0, "未覆盖已回收的旧队列")
		proof["mirror_period"] = period
		proof["parked"] = w._parked
		reference.free()
	w.free()
	return proof


func _dist(values: Array, timed: bool) -> Dictionary:
	values.sort()
	var n := values.size()
	var out := {"n": n, "p50": values[ceili(n * 0.50) - 1], "p95": values[ceili(n * 0.95) - 1], "max": values[-1]}
	# 总和用于核实一轮所有楼的工作量，百分位不能相加代替。
	var total := 0
	for v: int in values:
		total += v
	out["sum"] = total
	if timed:
		var over := 0
		for value: int in values:
			if value > BUDGET:
				over += 1
		out["over"] = over
	return out
