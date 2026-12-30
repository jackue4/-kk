extends SceneTree
## 小型相邻双楼覆盖实图不一定同时遇到的负楼层、冷块和碰撞。无索引组仍用同一个截断函数，另逐块核对预期重排顺序。
const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
var failed := false


func _initialize() -> void:
	Grid.init_tables()
	_check_walls()
	for cut: float in [-16.0, -15.995, -15.98, -13.5]:
		var full := _case(cut, false)
		var bounded := _case(cut, true)
		_check(full == bounded, "有界和全高扫描的查询或几何不同")
		print("PF110GUARD y=", cut, " hash=", hash(full))
	print("PF110GUARD ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _check(ok: bool, why: String) -> void:
	if not ok:
		failed = true
		push_error("PF110GUARD " + why)


func _check_walls() -> void:
	var g := Grid.new()
	# 保留旧快照对照入口。只有新版才有位图，旧版明确跳过本项，不能把整份通过当成已验位图。
	if not g.has_method("_wall_layers"):
		print("PF110GUARD walls=SKIP 无位图入口")
		return
	# 逐层对照原查询。整层缝、略跨层缝、层间空隙和重叠楼体都要测，外圈单独出现的部件不能补墙。
	var pieces := PackedInt32Array([1, 2, 3, 4, 5, 6])
	g.p_base = PackedFloat32Array([0, -248, -16, -8.001, 7.999, 24, 240])
	g.p_top = PackedFloat32Array([0, -240, -8, 0, 16.001, 40, 248])
	var checked := 0
	for inner in range(1, 64):
		var ci := [pieces, null, null, null, null, null, null, inner]
		for count: int in [2, 3, 61, 62, 63, 64]:
			var first := -31 if count >= 61 else -2
			var mask: int = g.call("_wall_layers", pieces, inner, first, first + count)
			if count > 62 or count < 3:
				_check(mask == -1, "超长或短列未回落")
				continue
			_check(mask >= 0, "有效列未生成覆盖位图")
			for i in count:
				var expected := g._has_content(ci, first + i)
				_check(expected == ((mask & (1 << i)) != 0), "邻墙不符 inner=%d count=%d i=%d" % [inner, count, i])
				checked += 1
	_check(g.call("_wall_layers", pieces, 1, -65, -60) == -1, "负层越界未回落")
	_check(g.call("_wall_layers", pieces, 1, 188, 193) == -1, "正层越界未回落")
	g.p_base[1] = NAN
	_check(g.call("_wall_layers", pieces, 1, 0, 8) == -1, "无效楼底未回落")
	print("PF110GUARD walls=", checked)


func _case(cut: float, indexed: bool) -> Array:
	var g := Grid.new()
	g.r_x0 = -8
	g.r_z0 = -8
	g.r_w = 16
	g.r_h = 8
	g.raster.resize(16 * 8 * 2)
	for i in 128:
		g.raster.encode_u16(i * 2, 1 if i % 16 < 8 else 2)
	g.p_base = PackedFloat32Array([0, -32, -32])
	g.p_top = PackedFloat32Array([0, 96, 120])
	g.p_floor = PackedFloat32Array([0, 3, 3])
	g.p_bld = PackedInt32Array([0, 1, 2])
	g.b_top = g.p_top
	g.b_rect = PackedInt32Array([0, 0, 0, 0, -8, -8, -1, -1, 0, -8, 7, -1])
	g.cy_min = -4
	g.cy_max = 15
	g.cache_cap = 1
	if indexed:
		g.setup()
	else:
		# 和临时网格一样不走 setup，仅补初始断高，让未跟踪的列全高扫描。
		g.b_cut = PackedFloat32Array([1.0e6, 1.0e6, 1.0e6])
	var cold := Grid.key(-1, 9, -1)
	g.voxelize(cold)
	g.release_chunk(cold)
	var col := g._col(-1, -1)
	var old := Grid.key(-1, 10, -1)
	g._lat_b(old, col, 10)
	g.lat[old] = -2
	# 横向增加 1、纵向减少 131 会命中同一槽。后写低层不可盖掉前面高层，缓存只留一条以逼出转存。
	g._lat_b(Grid.key(0, -4, -132), g._col(0, -132), -4)
	var recent := Grid.key(-1, 8, -1)
	g._lat_b(recent, col, 8)
	_check(g._lat_evicted.has(old) and g.lat_b.has(recent) and g.applied.has(cold) and not g.mat.has(cold), "前置缓存状态错误")
	if indexed:
		g.setup()
		while not g.prep_cols(1, 300):
			pass
	var actual := g.set_cut(1, cut)
	var expected := PackedInt64Array([Grid.key(-1, -3, -1)])
	if cut > -15.99:
		expected.append(Grid.key(-1, -2, -1))
	expected.append(cold)
	# 邻楼右墙从断口层一直显露到原楼顶，不能被未访问楼层的索引截短。
	for cy in range(-2, 12):
		expected.append(Grid.key(0, cy, -1))
	_check(actual == expected, "封顶、冷块或邻墙重排有误")
	_check(not g._lat_evicted.has(old) and not g.lat_b.has(recent) and not g.applied.has(cold), "未清掉已转存或已回收的层")
	var out := [actual, g.b_cut, g.chunk_ops.keys(), g.col_dmg.keys(), g.top_below(-1.5, -2.5, 120.0), g.bottom_above(0.5, -5.5, -25.0)]
	for k: int in g.chunk_ops:
		out.append(g.ensure(k))
	# 断口和邻墙同次建表。分别只打一个块并留着未消费日志，避免先消费把串写掩盖掉。
	var cap := Grid.key(-1, -3, -1)
	var wall := Grid.key(0, -2, -1)
	var untouched := Grid.key(0, -1, -1)
	var first := g.blast(Vector3(-4, -20, -4), 1.0, 101)
	_check(first["keys"] == PackedInt64Array([cap]) and g.chunk_ops[cap] == PackedInt32Array([first["op"]])
			and g.chunk_ops[wall] == PackedInt32Array(), "封口首次追加污染邻墙")
	var second := g.blast(Vector3(4, -12, -4), 1.0, 102)
	_check(second["keys"] == PackedInt64Array([wall]) and g.chunk_ops[wall] == PackedInt32Array([second["op"]])
			and g.chunk_ops[cap] == PackedInt32Array([first["op"]]) and g.chunk_ops[untouched] == PackedInt32Array(),
			"邻墙首次追加污染封口或未命中块")
	return out
