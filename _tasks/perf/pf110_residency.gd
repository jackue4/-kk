extends SceneTree
# 两张实图各自加载地图包。固定镜头、手动推进 DK，排除渲染设备和帧率对查询对照的干扰。
const City := preload("res://scripts/city/city_dk.gd")
const CityWorld := preload("res://scripts/city/city_world.gd")
const NyLevel := preload("res://scripts/nyc/ny_level.gd")
const NySrc := preload("res://scripts/destruct_kit/dk_src_ny.gd")
const World := preload("res://scripts/destruct_kit/dk_world.gd")
const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, why: String) -> void:
	if not ok:
		failed = true
		push_error("PF110 " + why)


func _run() -> void:
	for city: bool in [true, false]:
		await _map(city)
		await process_frame
	print("PF110 ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


# 取真实外墙格；向内偏半米，避免以界外空格误证查询一致。
func _wall(g: Grid) -> Vector3:
	for b in range(1, g.b_top.size()):
		var x0 := g.b_rect[4 * b]
		var z0 := g.b_rect[4 * b + 1]
		var x1 := g.b_rect[4 * b + 2]
		var z1 := g.b_rect[4 * b + 3]
		if x1 - x0 < 12 or z1 - z0 < 12:
			continue
		var z := (z0 + z1) >> 1
		for x in range(x0, x1 + 1):
			var p := g.part_at(x, z)
			if p > 0 and g.p_bld[p] == b and g.p_top[p] - g.p_base[p] > 20.0:
				return Vector3(x + 0.5, floorf(g.p_base[p]) + 8.5, z + 0.5)
	return Vector3.INF


func _sample(w: World, level: Node, at: Vector3) -> Array:
	var out := []
	for dx in range(-2, 12):
		for dz in range(-5, 6):
			var p := at + Vector3(dx, 0, dz)
			out.append(level.call("solid_at", p))
			out.append(level.call("floor_at", p.x, p.z, p.y))
			out.append(w.vox(p))
			if w.g.part_at(p.x, p.z) > 0:
				out.append(w.top_below(p.x, p.z, p.y))
				out.append(w.bottom_above(p.x, p.z, p.y))
			if level is CityWorld:
				out.append(level.rubble_at(p.x, p.z))
	return out


func _drain(w: World) -> void:
	for i in 500:
		# 上传按真实渲染帧限频；手动调度也须跨帧才允许提交下一页。
		await process_frame
		w._process(0.05)
		if i > 8 and w.backlog_view() == 0 and w.blasts_pending() == 0 and w.collapses_pending() == 0:
			return
	check(false, "调度未收敛")


# 在全新格网上保留每次原始球的独立对照。第 256 次之后换落点和种子，
# 另留一组未消费的远端块，检查其共享操作槽不会被近处误用。
func _stress(g: Grid, at: Vector3, b: int, label: String) -> void:
	var hot := Grid.new()
	var direct := Grid.new()
	for grid: Grid in [hot, direct]:
		for field: String in ["r_x0", "r_z0", "r_w", "r_h", "raster", "raster_offset", "raster_stride",
			"raster_core", "p_base", "p_top", "p_floor", "p_bld", "b_top", "b_rect", "cy_min", "cy_max"]:
			grid.set(field, g.get(field))
		grid.setup()
	var expected := {}
	var history := []
	var reuse := 0
	var delayed := -1
	var hot_key := Grid.key(floori(at.x / 8.0), floori(at.y / 8.0), floori(at.z / 8.0))
	for i in 600:
		var pos := at + Vector3(0.0, float(i % 3) - 1.0, float(i % 5) * 0.25)
		if i >= 256:
			pos += Vector3(float((i / 11) % 6), float(i % 7) * 0.75, float(i % 9) - 4.0)
		var r := 1.25 + (i % 5) * 0.125
		if i == 0:
			r = 7.0
		var seed_i := 37 * i
		var prev := hot.op_s.size()
		var hit := hot.blast(pos, r, seed_i)
		var oid: int = hit.op
		if oid < 0:
			continue
		if oid < prev:
			reuse += 1
		check(hot.op_s[oid] == seed_i, label + "操作种子串用")
		history.append([pos, r, seed_i, hit.keys])
		for k: int in hit.keys:
			if not expected.has(k):
				expected[k] = direct.voxelize(k)
			direct.carve(expected[k], k, pos, r, seed_i)
			if i == 0 and delayed < 0 and k != hot_key:
				delayed = k
		if i % 8 == 7:
			for k: int in expected:
				if k == delayed:
					continue
				check(hot.ensure(k) == expected[k], label + "分批挖孔不一致")
				hot.release_chunk(k)
				check(hot.ensure(k) == expected[k], label + "冷读掩码不一致")
	check(reuse > 0 and hot.op_s.size() == 256 and delayed >= 0, label + "未覆盖槽复用")
	for k: int in expected:
		check(hot.ensure(k) == expected[k], label + "旧爆点被提前释放")
	# 截断会新生封口，回放全部原球比对 48 个字，避免只记被挖掉的旧实心格。
	var cut := floorf(at.y) + 3.0
	hot.set_cut(b, cut)
	direct.set_cut(b, cut)
	for k: int in expected:
		expected[k] = direct.voxelize(k)
	for item: Array in history:
		for k: int in item[3]:
			direct.carve(expected[k], k, item[0], item[1], item[2])
	for k: int in expected:
		hot.release_chunk(k)
		check(hot.ensure(k) == expected[k], label + "截断后重放不一致")
	print("PF110 ", label, " 连炸=", history.size(), " 复用=", reuse, " 操作槽=", hot.op_s.size())


func _map(city: bool) -> void:
	var g := Grid.new()
	var w := World.new()
	var label := "涩谷" if city else "纽约"
	var level: Node
	if city:
		var cw := CityWorld.new()
		cw.d = CityWorld.CityData.new()
		if not await cw.d.load_all(null, self):
			check(false, "涩谷加载失败")
			cw.free()
			w.free()
			return
		cw.cut.resize(cw.d.count)
		cw.cut.fill(1.0e6)
		cw._rb_reset(true)
		cw.dk = w
		level = cw
		var image := await City.DkSrcCity.prepare_room(cw.d, City.HALF_M, root)
		City.DkSrcCity.fill(g, cw.d, City.HALF_M, image)
		check(image.size() == g.r_w * g.r_h * 2, "核心图尺寸")
		for j in range(0, g.r_h, 5):
			for i in range(0, g.r_w, 3):
				if g._pixel(i, j) != image.decode_u16((j * g.r_w + i) * 2):
					check(false, "楼号窗口与上传图不同")
					break
		w.quad_shader = City.SH_QUAD
		w.period = cw.d.period
	else:
		var ny := NyLevel.new()
		ny.data = NyLevel.NyData.new()
		if not ny.data.load_all() or NySrc.fill(g, NyLevel.NyData.file_path("dk.bin.gz")).is_empty():
			check(false, "纽约加载失败")
			ny.free()
			w.free()
			return
		ny.dk = w
		level = ny
		w.quad_shader = NyLevel.SH_DK_QUAD
	w.g = g
	w.view_cull = false
	w.room_authority = true
	root.add_child(w)
	w.set_process(false)
	var at := _wall(g)
	if not at.is_finite():
		check(false, label + "未找到测试墙")
		w.free()
		level.free()
		return
	w._cam = at
	var p := g.part_at(at.x, at.z)
	var b := g.p_bld[p]
	_stress(g, at, b, label)
	# 先改远端，再连续改近端同一页的两个位。只有新页可让近处插队，旧页必须按时排空。
	var far_x := w._area.x + w._area.z - 1
	var far_z := w._area.y + w._area.w - 1
	var far_page := (w._area.z * w._area.w * 8 - 1) / World.PAGE_BYTES
	w._cam = Vector3(w._area.x, g.cy_min, w._area.y) * Grid.CS
	var start := int(w.stats.get("col_pages", 0))
	w._set_col(far_x, g.cy_min + 63, far_z, true)
	for bit in [0, 1, 1]:
		w._set_col(w._area.x, g.cy_min + bit, w._area.y, true)
	check(w._cols[0] == 3 and w._cols_dirty.size() == 2, label + "同页合并或立即写入失败")
	w._process(0.05)
	w._process(0.05)
	check(int(w.stats.get("col_pages", 0)) == start + 1 and w._cols_dirty.has(far_page) and w._cols_dirty.size() == 1, label + "近场优先或同帧限流失败")
	await process_frame
	w._set_col(w._area.x, g.cy_min + 2, w._area.y, true)
	w._process(0.05)
	check(int(w.stats.get("col_pages", 0)) == start + 2 and w._cols_dirty.has(0) and w._cols_dirty.size() == 1, label + "新近场抢占旧页")
	# 排队中的页覆盖写，以最终值提交。两帧恰好清掉两页。
	for bit in 3:
		w._set_col(w._area.x, g.cy_min + bit, w._area.y, false)
	w._set_col(far_x, g.cy_min + 63, far_z, false)
	for step in 2:
		await process_frame
		w._process(0.05)
		check(int(w.stats.get("col_pages", 0)) == start + 3 + step and w._cols_dirty.size() == 1 - step, label + "跨页未按帧排空")
	check(w._cols[0] == 0 and w.backlog() == 0, label + "清理后仍有积压")
	w._cam = at
	if city:
		var cw := level as CityWorld
		var plan := cw.rubble_plan(b, g.p_base[p], 3.0)
		while not cw.rubble_plan_step(plan, Time.get_ticks_usec() + 2000):
			pass
		cw.rubble_apply(plan, 1.0)
		check(cw.rubble_at(at.x, at.z) > -999.0, "瓦砾样本为空")
	# 第一次已形成表面，后两次在回收期间到达。每轮都比对远端直接查询和返回后的显示。
	var away := at + Vector3(860, 0, 0)
	for cycle in 3:
		w.blast(at + Vector3(cycle * 2, 0, 0), 5.5, 1.0, Vector3.ZERO, true, 100 + cycle)
		await _drain(w)
		check(w.vox(at) == 0 and not w.shown.is_empty(), label + "未挖穿外墙")
		var before := _sample(w, level, at)
		var cols := w._cols.duplicate()
		var faces := w.render.chunk_q.duplicate()
		w._cam = away
		await _drain(w)
		check(w.backlog() == 0 and w.shown.is_empty() and w.render.regions.is_empty() and w.render.chunk_q.is_empty(), label + "远块未释放")
		check(before == _sample(w, level, at), label + "远端查询变化")
		w._cam = at
		await _drain(w)
		check(before == _sample(w, level, at) and cols == w._cols and faces == w.render.chunk_q, label + "返回后碰撞、遮挡或表面变化")
		w._cam = away
		await _drain(w)
		w.blast(at + Vector3(0, 1, cycle), 3.5, 1.0, Vector3.ZERO, true, 200 + cycle)
		await _drain(w)
		w._cam = at
	# 缩小缓存强制打满，验证满载不越界且最靠近的孔洞仍可查询。
	w.shown_cap = 4
	for k: int in g._spare.keys():
		g.release_chunk(k)
	g.cache_cap = 4
	await _drain(w)
	check(w.shown.size() <= 4 and g.mat.size() <= 8 and w.vox(at) == 0, label + "常驻上限")
	# 整张地图所有合法编号排满，重复高低截面只留最低；第二轮验证环回绕。
	for cycle in 2:
		for id in range(1, g.b_cut.size()):
			for h: float in [16.0, 8.0, 24.0]:
				w.room_cut(id, h, [])
		check(w.collapses_pending() == g.b_cut.size() - 1, label + "队列漏记")
		for id in range(1, g.b_cut.size()):
			check(w._col_pend[w._col_head] == id and w._col_cut[id] == 8.0, label + "顺序或最低断面错误")
			w._pop_cut(id)
			w._room_falls.erase(id)
	w.room_cut(b, 16.0, [])
	w.room_cut(b, 8.0, [])
	await _drain(w)
	check(g.b_cut[b] == 8.0 and w.collapses_pending() == 0, label + "实际断面未落地")
	check(w.stats["col_pages"] == w.stats["col_frames"] and World.PAGE_BYTES == 32768 and w._cols_dirty.is_empty(), label + "分页超额或未排空")
	print("PF110 ", label, " 低内存=", w.low_memory, " 墙=", at, " 回收=", g.evictions, " 队列容量=", w._col_pend.size(), " 上传页=", w.stats.get("col_pages", 0), " 上传帧=", w.stats.get("col_frames", 0), " 单页=", World.PAGE_BYTES)
	w.free()
	level.free()
