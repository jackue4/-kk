extends "res://_tasks/perf/pf110_residency.gd"
## 共用两张实图原始栅格与墙面采样。只手动推进表现层，不连接房间，不写玩家配置。
## godot --headless --path . -s res://_tasks/perf/pf111_consistency.gd -- --dk-tier=2 --quality=none
## 低中高极高、过载、远看、远离再返回同一事件序列。既存瓦砾和连锁差异单列，不能当作几何一致通过。

const Quality := preload("res://scripts/quality.gd")
const Bridge := preload("res://scripts/destruct_kit/dk_level.gd")
const Show := preload("res://scripts/destruct_kit/dk_show.gd")
const STEP := 0.05
var _diffs := 0


# 同种子新旧实物对照只固定出生时钟，保留真实池、抽样、颜色回调和两种随机流。避免运行时墙钟污染缓冲字节。
class FixedChips extends "res://scripts/destruct_kit/dk_debris.gd":
	var clock := 0.0

	func now() -> float:
		return clock


func _chips_only() -> void:
	var w := World.new()
	w.g = Grid.new()
	w.g.setup()
	w.g.r_w = 16
	w.g.r_h = 16
	w.g.raster.resize(16 * 16 * 2)
	for i in 256:
		w.g.raster.encode_u16(i * 2, 1 + i % 7)
	w.g.op_c = PackedVector3Array([Vector3(3, 5, 4), Vector3(9, 10, 11)])
	w._op_pow = PackedFloat32Array([0.8, 1.2])
	w._op_dir = PackedVector3Array([Vector3.FORWARD, Vector3.LEFT])
	w._op_fx = PackedInt64Array([48579, -1])
	w._fx_rng.seed = 111222
	w.period = 1920.0
	var fx := FixedChips.new()
	w.debris = fx
	# 建池含材质与初始页提交，单列墙钟，避免把入场成本算进固定时钟的碎块回放。
	var setup_start := Time.get_ticks_usec()
	fx.setup(300, 1, 1, false)
	var setup_us := Time.get_ticks_usec() - setup_start
	var pool := fx.chips
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var elapsed := 0
	var words := PackedInt64Array([-1, 1 << 63, 1, 0x0101010101010101, -6148914691236517206, 0x7FFFFFFFFFFFFFFF])
	# 冻结版仍用单参回放。新旧使用完全相同的日志和随机流，额外计数核验放在计时区外。
	var playback: Variant = w
	var supports_prefix := w.get_method_argument_count("_chips_from_log") == 2
	seed(11222)
	for packet in 32:
		fx.clock = 0.05 * packet
		# 跨页、环回、稀疏和密集字、距外过滤。颜色也消耗全局随机数，能捕捉漏调或重排。
		if packet % 3 != 0:
			w.color_fn = func(part: int) -> Color: return Color(float(part) * 0.1, randf(), 0.8)
		else:
			w.color_fn = Callable()
		fx.near_only = (func(pos: Vector3) -> bool: return pos.x < 12.0) if packet % 4 == 1 else Callable()
		w.g.rem_log.clear()
		for j in 24:
			var k := Grid.key(60 if j < 2 else (j >> 3) & 1, 0, (j >> 3) & 1)
			w.g.rem_log.append_array(PackedInt64Array([k, j & 7, words[(j + packet) % words.size()], (j / 8 + packet) & 1]))
		w._chip_left = 6 if packet % 5 == 0 else 96
		# 覆盖全新、先前读格留下一段、全旧且本次不记日志，以及单参独立回放。
		var before := (packet % 4) * 8 * 4
		var expected := 0
		var added := 0
		for offset in range(0, w.g.rem_log.size(), 4):
			var count := Grid.pop64(w.g.rem_log[offset + 2])
			expected += count
			if offset >= before:
				added += count
		w.g.log_rem = packet % 4 != 2
		if not w.g.log_rem:
			before = w.g.rem_log.size()
		w.g.last_removed = added
		var previous := int(w.stats["chips"])
		var use_prefix := supports_prefix and packet % 4 != 3
		var begin := Time.get_ticks_usec()
		if use_prefix:
			playback._chips_from_log(Vector3.ZERO, before)
		else:
			playback._chips_from_log(Vector3.ZERO)
		elapsed += Time.get_ticks_usec() - begin
		check(int(w.stats["chips"]) - previous == expected, "旧日志前缀与本次挖除数合计错误")
		digest.update(var_to_bytes([pool.buf, pool.head, pool.spawned, pool.lo, pool.hi, pool.expires, pool.next_expiry,
			pool.dirty.keys(), pool.active.keys(), w.stats["chips"], w._chip_left, w._fx_rng.state, randi()]))
		fx._process(0.0)
		check(pool.dirty.is_empty(), "碎块页没有按时提交")
	check(pool.spawned > pool.cap and pool.active.size() == 2, "碎块未跨页或未环回")
	fx.clock = 100.0
	fx._process(0.0)
	check(pool.active.is_empty() and pool.dirty.is_empty() and fx.live_chips() == 0, "过期页未回收")
	print("PF111 CHIPS ok=", not failed, " spawned=", pool.spawned, " sha=", digest.finish().hex_encode(), " us=", elapsed, " setup_us=", setup_us)
	fx.free()
	w.free()


# 纽约没有镜像，另用涩谷的真实程序和周期建一批区域。只量建区，上传后核对独立材质与共用纹理。
func _mirror_uploads() -> void:
	var ren := World.Render.new()
	ren.shader = City.SH_QUAD
	ren.mirror_half = 960.0
	ren.mirror_range = City.MIRROR_RANGE
	for z in range(-1, 2):
		for x in range(-1, 2):
			if x != 0 or z != 0:
				ren.mirrors.append(Vector3(x, 0, z) * 1920.0)
	var tex := ImageTexture.create_from_image(Image.create_empty(1, 1, false, Image.FORMAT_RG8))
	ren.common = {"dk_bid": tex, "bdata": tex, "signs": tex, "dk_r0": Vector2i(-576, -576),
			"dk_rsz": Vector2i(1152, 1152), "srgb_in": true, "far_win": Vector2(160, 230),
			"m_grad_h": 55.0, "m_sign_glow": 0.5}
	root.add_child(ren)
	var q := PackedInt32Array([12, 34, 56])
	for x in range(-2, 3):
		for z in range(-2, 3):
			ren.set_chunk(Grid.key(24 * x, 0, 24 * z), q)
	ren.flush()
	var seen := {}
	for r: World.Render.Region in ren.regions.values():
		for mi: MultiMeshInstance3D in r.mir:
			var mat := mi.material_override as ShaderMaterial
			check(mat != r.mat and not seen.has(mat) and mat.shader == ren.shader, "镜像未持有独立的涩谷材质")
			seen[mat] = true
			check(mi.multimesh == r.mm and mat.get_shader_parameter("dk_org") == r.org
					and mat.get_shader_parameter("dk_shift") == mi.position
					and mat.get_shader_parameter("dk_quads") == r.tex, "镜像原点、平移或四边形纹理不符")
			for key: String in ren.common:
				check(mat.get_shader_parameter(key) == ren.common[key], "镜像公共参数不符 " + key)
	check(ren.regions.size() == 25 and seen.size() == ren.stats.mirror_inst and seen.size() == 156, "缺少镜像区域")
	print("PF111 MIRRORS n=", seen.size(), " newreg_us=", ren.stats.newreg_us, " max=", ren.stats.newreg_max_us)
	ren.free()


# 独立统计纽约实图连击。每次消费一个真队位后刷新，让跨步的邻面重排不会被同一批上传遮住。
# 固定步数只用来检查上传和可见内容，不代表实际帧率或整场命中率。
func _uploads_only() -> void:
	_mirror_uploads()
	var w := World.new()
	w.g = Grid.new()
	if NySrc.fill(w.g, "res://content/map_nyc/data/dk.bin.gz").is_empty():
		check(false, "纽约栅格缺失")
		w.free()
		return
	var wall := _wall(w.g)
	if not wall.is_finite():
		check(false, "未找到真实墙体")
		w.free()
		return
	w.quad_shader = NyLevel.SH_DK_QUAD
	w.process_mode = Node.PROCESS_MODE_DISABLED
	w._cam = wall
	root.add_child(w)
	var ren := w.render
	var dirty := 0
	var same_count := 0
	var skipped := 0
	var neighbor := 0
	var walked := 0
	for i in 24:
		var pos := wall + Vector3((i / 6) * 2, (i % 3) * 3, ((i / 3) % 2) * 4 - 2)
		w._blast_now(pos, 3.25, 1.0, Vector3.ZERO, true, 111240 + i, 111240 + i)
		while not w._queued.is_empty() and walked < 2048:
			var k := -1
			for bucket: Array in w._buckets:
				if not bucket.is_empty():
					k = bucket.pop_back()
					break
			if not w._queued.has(k):
				check(false, "爆点重排没有可消费的队位")
				w.free()
				return
			var flags: int = w._queued[k]
			w._queued.erase(k)
			w._work(k, flags, wall, Vector3.INF)
			walked += 1
			if not ren.has_dirty():
				continue
			check(ren._dirty.size() == 1, "单块重排污染别的区域")
			var region: World.Render.Region = ren.regions[ren._dirty.keys()[0]]
			var q := PackedInt32Array()
			for key: int in region.keys:
				q.append_array(ren.chunk_q[key])
			dirty += 1
			same_count += int(q.size() == region.n)
			var before: int = ren.stats.uploads
			ren.flush()
			if ren.stats.uploads == before:
				skipped += 1
				neighbor += int(flags == 2)
			check(region.n == q.size() and region.mm.visible_instance_count == q.size()
					and region.img.get_data().slice(0, q.size() * 4) == q.to_byte_array(), "实图区域与待画四边形不一致")
	check(walked < 2048 and dirty > 0 and w._queued.is_empty(), "真实命中未收敛")
	print("PF111 UPLOADS real_steps=", walked, " dirty=", dirty, " same_count=", same_count,
			" actual=", ren.stats.uploads, " skipped=", skipped, " neighbor_skipped=", neighbor)
	# 独立区域模拟连续写入、同帧回撤、可变引用和释放重建，不混入上面的真实命中统计。
	var k := Grid.key(200, 0, 200)
	var rk := World.Render.rkey_of(k)
	var q := PackedInt32Array([12, 34, 56])
	var count: int = ren.stats.uploads
	ren.set_chunk(k, q)
	ren.flush()
	count += 1
	check(ren.stats.uploads == count, "首传被跳过")
	await process_frame
	ren.set_chunk(k, q.duplicate())
	ren.flush()
	check(ren.stats.uploads == count, "跨帧重复上传")
	var restore: PackedInt32Array = ren.chunk_q[k]
	ren.set_chunk(k, PackedInt32Array([78, 34, 56]))
	ren.set_chunk(k, restore)
	check(ren._dirty.has(rk), "同帧回撤丢失脏标记")
	ren.flush()
	check(ren.stats.uploads == count, "回撤后仍重传")
	restore[2] = 90
	ren.set_chunk(k, restore)
	ren.set_chunk(k, restore)
	ren.flush()
	count += 1
	check(ren.stats.uploads == count and ren.regions[rk].img.get_data().decode_s32(8) == 90, "等长原地改动漏传")
	ren.set_chunk(k, PackedInt32Array())
	check(not ren.regions.has(rk) and not ren._dirty.has(rk), "空区域未回收")
	ren.set_chunk(k, restore)
	ren.flush()
	check(ren.stats.uploads == count + 1, "复用池纹理漏传")
	print("PF111 UPLOADS ok=", not failed)
	w.free()


func _run() -> void:
	if OS.get_cmdline_user_args().has("--pf111-uploads-only"):
		await _uploads_only()
		quit(1 if failed else 0)
		return
	if OS.get_cmdline_user_args().has("--pf111-chips-only"):
		_chips_only()
		quit(1 if failed else 0)
		return
	Quality.baseline = false
	Quality._items.clear()
	await _replay(true)
	await _replay(false)
	print("PF111 RESULT probe_ok=", not failed, " geometry_difference_cases=", _diffs)
	quit(1 if failed else 0)


func _select(id: String) -> void:
	# 只改本进程读取缓存，避免画质面板把测试值写入磁盘。
	Quality._id = id
	Quality._preset = Quality.PRESETS.get(id, {})


func _clone(source: Grid) -> Grid:
	var g := Grid.new()
	for key: String in ["r_x0", "r_z0", "r_w", "r_h", "raster", "raster_offset", "raster_stride", "raster_core",
		"p_base", "p_top", "p_floor", "p_bld", "b_top", "b_rect", "cy_min", "cy_max"]:
		g.set(key, source.get(key))
	g.setup()
	return g


func _replay(city: bool) -> void:
	var source := Grid.new()
	var level: Node
	var label := "city" if city else "nyc"
	if city:
		var cw := CityWorld.new()
		cw.d = CityWorld.CityData.new()
		if not await cw.d.load_all(null, self):
			check(false, "涩谷数据缺失")
			cw.free()
			return
		var img := await City.DkSrcCity.prepare_room(cw.d, City.HALF_M, root)
		City.DkSrcCity.fill(source, cw.d, City.HALF_M, img)
		level = cw
	else:
		var ny := NyLevel.new()
		ny.data = NyLevel.NyData.new()
		if not ny.data.load_all() or NySrc.fill(source, NyLevel.NyData.file_path("dk.bin.gz")).is_empty():
			check(false, "纽约数据缺失")
			ny.free()
			return
		level = ny
	var wall := _wall(source)
	if not wall.is_finite():
		check(false, "实图没有命中墙")
		level.free()
		return
	var baseline: Array = []
	for id: String in ["mid", "low", "high", "smooth", "ultra"]:
		_select(id)
		var row := await _impact(label, source, wall, 98765)
		if baseline.is_empty():
			baseline = row
		else:
			check(baseline == row, label + id + "近处挖孔结果或首个碎块不一致")
	# 单独改变表现种子及全局随机流，几何不变，同种子时首个碎块应能重放。
	var again := await _impact(label, source, wall, 98765, true)
	var changed := await _impact(label, source, wall, 12345, true)
	check(again == baseline, label + "同种子延后消费不一致")
	check(changed[0] == baseline[0] and changed[1] != baseline[1], label + "独立种子未生效")
	if city:
		var group := _choose_buildings(source)
		if group.size() < 4:
			check(false, "涩谷未找到四栋相邻真楼")
		else:
			var base: Dictionary = {}
			for mode: String in ["near", "low", "high", "smooth", "ultra", "overload", "far", "return"]:
				_select(mode if mode in Quality.ORDER else "mid")
				var result := await _collapse(level as CityWorld, source, group, mode)
				if base.is_empty():
					base = result
				var delta: Array[String] = []
				for key: String in base:
					if base[key] != result[key]:
						delta.append(key)
				if not delta.is_empty():
					_diffs += 1
				print("PF111 COMPARE ", mode, " versus_near=", delta, " states=", JSON.stringify(result))
	level.free()


func _impact(label: String, source: Grid, at: Vector3, fx: int, deferred := false) -> Array:
	seed(44 if deferred else 19)
	var w := World.new()
	w.g = _clone(source)
	w.quad_shader = City.SH_QUAD if label == "city" else NyLevel.SH_DK_QUAD
	w.view_cull = false
	w._cam = at
	w.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(w)
	var f := w.debris
	var q := Quality.dk_limits(w.tier, 1400.0)
	check(f.chips.cap == int(q.chips) and f.dust.cap == int(q.dust), label + "容量")
	if Quality.current() == "low":
		check(f.chips.cap == 48 and f.dust.cap == 130 and w.debris_dist == 150.0 and w.dust_dist == 150.0, "低档真实上限")
		var far := at + Vector3.RIGHT * 151.0
		f.chip(far, Vector3.ZERO, 0.1, 0.1, at.y, Color.WHITE, false)
		f.puff(far, Vector3.ZERO, 0.1, 0.1, at.y, Color.WHITE)
		check(f.chips.spawned == 0 and f.dust.spawned == 0, "低档远处仍出碎块")
	# 首领同步预算必须扣除玩家已经花掉的部分，过载时仍留着原队列。
	w._sync_frame = Engine.get_process_frames()
	w._sync_spent = w.blast_budget_us - 17
	check(w.wreck_remaining_us() == 17, "共享额度")
	w._sync_spent = w.blast_budget_us if deferred else 0
	var center := Grid.key(floori(at.x / 8.0), floori(at.y / 8.0), floori(at.z / 8.0))
	var start := Time.get_ticks_usec()
	Bridge.blast(w, at, 2.25, 1.0, Vector3.ZERO, {"quiet": true, "debris_seed": fx})
	check(w.blasts_pending() == int(deferred), "爆点入队状态")
	var tick := 0
	var first := -1
	var ms := -1.0
	# 以命中块重排并交完本次遮挡页为准。单发测试没有其他来源的脏页，远块不拿来充数。
	while tick < 120:
		await process_frame
		tick += 1
		w._process(STEP)
		f._process(STEP)
		if first < 0 and w.shown.has(center) and w._cols_dirty.is_empty() and int(w.stats.get("col_pages", 0)) > 0:
			first = tick
			ms = float(Time.get_ticks_usec() - start) / 1000.0
		if tick > 2 and w.backlog() == 0 and w.blasts_pending() == 0:
			break
	check(first > 0 and f.chips.spawned > 0 and w.vox(at) == 0, label + "命中块未交付")
	var surface := [w.vox(at), w.top_below(at.x, at.z, at.y), w.bottom_above(at.x, at.z, at.y), hash(w.g.b_cut), hash(w.g.op_s)]
	# 不比较上传时刻，只比较起点、速度、尺寸、寿命和旋转种子。
	var chip := [f.chips.buf.slice(0, 3), f.chips.buf.slice(4, 9), f.chips.buf[11]]
	print("PF111 IMPACT ", label, " quality=", Quality.current(), " tier=", w.tier, " cap=", f.chips.cap, "/", f.dust.cap,
		" sync_us=", w.stats.sync_max_us, " max_us=", w.stats.frame_max_us, " hit_frames=", first, " elapsed_ms=", ms,
		" within_2=", first > 0 and first <= 2, " deferred=", deferred, " fx=", fx, " chip=", hash(chip))
	# 运行中切档不得重建物理世界、改变下落名额或重置已经出现的洞。
	var slots := w.max_falls
	var pool := f.chips.cap
	var bound := w.g
	var selected := Quality.current()
	_select("low" if selected != "low" else "high")
	w.apply_quality()
	check(w.g == bound and w.vox(at) == 0 and w.max_falls == slots and f.chips.cap == pool, "切档改动碰撞或重建池")
	check(w.compact == (Quality.current() == "low"), "切档没有更新表现档")
	_select(selected)
	w.free()
	return [surface, chip]


func _choose_buildings(g: Grid) -> Array[int]:
	# 挑一组靠近市心、层高足够的实楼。四栋同时入队，桌面三个名额也会发生溢出。
	var ids: Array[int] = []
	for b in range(1, g.b_top.size()):
		var p := _point(g, b)
		if absf(p.x) > 160.0 or absf(p.z) > 160.0 or g.part_at(p.x, p.z) != b:
			continue
		if g.b_top[b] - g.p_base[b] < 32.0 or g.b_top[b] - g.p_base[b] > 95.0:
			continue
		ids.append(b)
		if ids.size() == 4:
			break
	return ids


func _point(g: Grid, b: int) -> Vector3:
	var x := (g.b_rect[b * 4] + g.b_rect[b * 4 + 2] + 1) * 0.5
	var z := (g.b_rect[b * 4 + 1] + g.b_rect[b * 4 + 3] + 1) * 0.5
	return Vector3(x, g.p_base[b] + 0.5, z)


func _collapse(cw: CityWorld, source: Grid, ids: Array[int], mode: String) -> Dictionary:
	seed(1216111)
	var city := City.new()
	city.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(city)
	var w := World.new()
	w.g = _clone(source)
	w.quad_shader = City.SH_QUAD
	w.view_cull = false
	w._cam = _point(w.g, ids[0])
	if mode in ["far", "return"]:
		w._cam += Vector3.RIGHT * 1200.0
	w.load_k = 0.45 if mode == "overload" else 1.0
	city.add_child(w)
	cw.cut.resize(cw.d.count)
	cw.cut.fill(1.0e6)
	cw._rb_reset(true)
	cw.dk = w
	city.d = cw.d
	city.world = cw
	city.dk = w
	city.g = w.g
	city._rng.seed = 20261210
	var show := Show.new()
	show.bind(w, {"chain": true, "shake": false, "wave": true, "wrap": cw.d.wrap, "ground": cw.d.height})
	w.add_child(show)
	city.show = show
	w.collapse_begin.connect(city._on_begin)
	w.collapse_end.connect(city._on_end)
	var animated: Array = []
	w.collapse_begin.connect(func(b: int, _h: float, on: bool) -> void: animated.append([b, on]))
	for b in ids:
		w.queue_cut(b, floorf(w.g.p_base[b] / 8.0) * 8.0)
	var trace := {"animated": animated, "chain": []}
	var ticks := [10, 30, 45, 60, 80]
	for tick in range(1, 81):
		await process_frame
		if mode == "return" and tick == 15:
			w._cam = _point(w.g, ids[0])
		city._process(STEP)
		w._process(STEP)
		var old := int(show.stats.chain)
		show._process(STEP)
		# 只有真实演出的邻楼命中才计入连锁目标，不用坍塌总数代替。
		if int(show.stats.chain) > old:
			for j in range(old, int(show.stats.chain)):
				var point := w.g.op_c[j] if j < w.g.op_c.size() else Vector3.INF
				trace.chain.append([tick, w.g.part_at(point.x, point.z) if point.is_finite() else -1])
		# 测试树只有当前夹具。暂停引擎自动推进的瓦砾淡出，用相同的 20 Hz 步长触发清除回调。
		for tween: Tween in get_processed_tweens():
			tween.pause()
			if not tween.custom_step(STEP):
				tween.kill()
		if tick not in ticks:
			continue
		var cuts := []
		var rubble := []
		var floor_h := []
		var solid := []
		for b in ids:
			var p := _point(w.g, b)
			cuts.append(w.cut_of(b))
			rubble.append(cw.rubble_at(p.x, p.z))
			floor_h.append(cw.floor_at(p.x, p.z, p.y))
			solid.append(cw.solid_at(p))
		trace[str(tick)] = [cuts, rubble, floor_h, solid]
	check(w.collapses_pending() == 0 and animated.size() >= 4, "坍塌未消费")
	print("PF111 FALL ", mode, " ids=", ids, " slots=", w.max_falls, " collapse_max_us=", w.stats.colf_max_us,
		" cut_max_us=", w.stats.cut_max_us, " falls=", animated, " chain=", show.stats.chain)
	# 手动推进到相同模拟时点，结束时释放界面计时器和网格，不把清理时间算入下一组。
	city.free()
	for n: Node in cw.get_children():
		n.free()
	return trace
