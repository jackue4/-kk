extends SceneTree
## 仅在隔离工程放入旧 dk_grid.gd 的副本（不复制 UID）。两版同进程顺序回放，逐步比较原始结果，不用哈希代替相等。
## godot --headless --path . -s res://_tasks/perf/pf110_diff.gd -- --pf110-old=res://_tasks/perf/pf110_grid_old.gd --pf110-series=16 --pf110-seed=110207
const Grid := preload("res://scripts/destruct_kit/dk_grid.gd")
const City := preload("res://scripts/city/city_dk.gd")
const CityWorld := preload("res://scripts/city/city_world.gd")
const NyLevel := preload("res://scripts/nyc/ny_level.gd")
const NySrc := preload("res://scripts/destruct_kit/dk_src_ny.gd")
const OLD_PATH := "res://_tasks/perf/pf110_grid_old.gd"
const SOURCE := ["r_x0", "r_z0", "r_w", "r_h", "raster", "raster_offset", "raster_stride", "raster_core",
		"p_base", "p_top", "p_floor", "p_bld", "b_top", "b_rect", "cy_min", "cy_max"]
# 字典内容相同但插入顺序不同也会影响淘汰，须另查键序。耗时和新增的上界表不参与对照。
const STATE := ["b_cut", "applied", "mat", "_spare", "lat", "lat_b", "_lat_evicted", "col_dmg", "chunk_ops",
		"b_total", "b_lost", "_coverage", "_refs", "_free_ops", "_fold", "vis_dirty", "op_s", "evictions", "cols", "_preparing"]
var reference: GDScript = Grid
var rng := RandomNumberGenerator.new()
var label := "SELF-SMOKE"
var steps := 0
var duplicates := 0
var dropped := 0
var paired_nan := 0
var prep_error := ""
var error := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var series := 16
	var seed_value := 110207
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pf110-old="):
			var path := arg.trim_prefix("--pf110-old=")
			if path != OLD_PATH or not ResourceLoader.exists(path):
				_fail("旧版脚本缺失或路径不符")
				return
			# 预加载脚本常量按类型解析，不能直接读实例源码属性。文件文本会统一换行，避免同版仅因行尾差异冒充旧版。
			var original := FileAccess.get_file_as_string(path)
			var current := FileAccess.get_file_as_string("res://scripts/destruct_kit/dk_grid.gd")
			reference = load(path) as GDScript
			if reference == null or reference == Grid or not reference.can_instantiate() or original.is_empty() or current.is_empty() \
					or original.replace("\r", "") == current.replace("\r", ""):
				_fail("要求独立旧版脚本，拒绝以当前版本冒充旧版")
				return
			label = "OLD-VS-B"
		elif arg.begins_with("--pf110-series="):
			series = clampi(int(arg.get_slice("=", 1)), 1, 128)
		elif arg.begins_with("--pf110-seed="):
			seed_value = int(arg.get_slice("=", 1))
	if label == "SELF-SMOKE":
		print("PF110DIFF SELF-SMOKE 仅同版冒烟，不能作为新旧等价证据")
	if not _column_cases():
		_fail(error)
		return
	rng.seed = seed_value
	print("PF110DIFF ", label, " seed=", seed_value, " series=", series)
	# 首轮先强制命中旧实现保留的重复项；随机序列另含负高程、容差边缘及反复下降。
	for i in series:
		var src := _mixed(i)
		var cap := 1 if i % 3 == 0 else rng.randi_range(2, 9)
		var at := Vector3(-4.5, -13.5, -5.5)
		var events := [["mixed", 1, at, true]]
		if i % 4 == 1:
			events.append(["cut", 1, Vector3(-4.5, -504, -5.5), false])
		else:
			for y: float in [-15.98, -15.995, -16.0, -24.0]:
				var pos := Vector3(rng.randf_range(-7.0, 5.0), rng.randf_range(-23.0, 74.0), rng.randf_range(-7.0, -1.0))
				events.append(["hit", 2, pos, rng.randi_range(0, 3), rng.randi_range(1, 999999), rng.randf_range(2.0, 6.0)])
				events.append(["cut", 1 if y != -16.0 else 2, Vector3(at.x, y, at.z), rng.randi_range(0, 1) == 1])
		if not _compare("mixed-%d" % i, src, cap, events):
			_fail(error)
			return
		await process_frame
	if duplicates != series:
		_fail("混楼重复项覆盖不足")
		return
	# 每次只热一列再给负预算，稳定地停在下一次冷列前，不依赖两版的运行速度。
	var plans := ["half", "resume", "switch", "other", "extent", "dynamic", "alias", "lower", "late_lower", "late_hit", "late_layers", "old_layers"]
	for plan: String in plans:
		var src := _mixed(0)
		var at := Vector3(-4.5, -13.5, -5.5)
		var first := 2 if plan == "other" else 1
		var events := [["prep", first, at, plan], ["cut", 2, Vector3(-1.5, -18.0, -5.5), true]]
		# 已有缓存用五槽留到主列准备，确保复用。晚写例仍以单槽覆盖驱逐。
		if not _compare("prep-" + plan, src, 5 if plan == "old_layers" else 1, events):
			_fail(error)
			return
	print("PF110DIFF prefix cases=", plans.size())
	for city: bool in [true, false]:
		var src := Grid.new()
		var points: Array
		if city:
			var data := CityWorld.CityData.new()
			if not await data.load_all(null, self):
				_fail("涩谷加载失败")
				return
			City.DkSrcCity.fill(src, data, City.HALF_M)
			# 现版旧锚点楼号为零；用 PF-159 同楼首个有效格，避免差分在对照前就打到空地。
			points = [[63, Vector3(168.5, 0.0, 87.5)], [515, Vector3(-460.5, 16, 135.5)], [516, Vector3(-408.5, 18.5, 136.5)]]
		else:
			var data := NyLevel.NyData.new()
			if not data.load_all() or NySrc.fill(src, NyLevel.NyData.file_path("dk.bin.gz")).is_empty():
				_fail("纽约加载失败")
				return
			points = [[1968, Vector3(-133.5, 16, 420.5)], [843, Vector3(-283.5, 16, 60.5)], [545, Vector3(381.5, 18.5, 692.5)]]
		var events := []
		for point: Array in points:
			var b: int = point[0]
			var at: Vector3 = point[1]
			var part := src.part_at(at.x, at.z)
			if part <= 0 or src.p_bld[part] != b:
				_fail("真实栅格与固定楼号不符")
				return
			var hi := minf(at.y + 18.0, src.p_top[part] - 0.5)
			for y: float in [hi, (hi + at.y) * 0.5, at.y]:
				var p := Vector3(at.x, y, at.z)
				events.append(["hit", b, p, rng.randi_range(0, 3), rng.randi_range(1, 999999), 5.0])
				events.append(["cut", b, p, y != at.y])
		var name := "city" if city else "nyc"
		if not _compare(name, src, 16, events):
			_fail(error)
			return
		print("PF110DIFF ", label, " ", name, " steps=", events.size())
		await process_frame
	if dropped == 0:
		_fail("未覆盖回收")
		return
	print("PF110DIFF ", label, " PASS steps=", steps, " mixed_duplicates=", duplicates, " evictions=", dropped, " paired_outside_nan=", paired_nan)
	quit()


func _fail(reason: String) -> void:
	push_error("PF110DIFF " + label + " " + reason)
	quit(1)


# 网格查询只采部分承重点，另验整列九项和淘汰次序，覆盖共用带偏移图、普通紧排图、稀疏缺块。
func _column_cases() -> bool:
	var checked := 0
	for mode in 3:
		var old: Variant = reference.new()
		var fresh := Grid.new()
		for g: Variant in [old, fresh]:
			g.r_x0 = -69
			g.r_z0 = -71
			g.r_w = 131
			g.r_h = 133
			g.cache_cap = 2
			g.tiled = mode == 2
			if mode == 1:
				g.raster_offset = 11
				g.raster_stride = 140
				g.raster_core = PackedByteArray([0, 1, 0, 1, 1, 1, 0, 1])
			if mode == 2:
				g.r_tidx = {0: 0, 1: 1, 65536: 2, 131074: 3}
				g.r_pool.resize(8192 * 4)
			else:
				g.raster.resize(140 * 134 * 2)
			for z in 133:
				for x in 131:
					# 高位楼号检验有符号八字节比较；局部仅最后两格变化，防止只比较一行的前十六字节。
					var part := ((x >> 3) + (z >> 2)) % 9
					if x % 17 == 0:
						part = 65535 if z % 7 == 0 else 0
					if mode == 2:
						var tile: int = g.r_tidx.get(((z >> 6) << 16) | (x >> 6), -1)
						if tile >= 0:
							g.r_pool.encode_u16(tile * 8192 + ((z & 63) * 64 + (x & 63)) * 2, part)
					else:
						var index := z * 131 + x if mode == 0 else 11 + z * 140 + x
						g.raster.encode_u16(index * 2, part)
		for cx in range(-10, 10):
			for cz in range(-10, 10):
				var a: Array = old._col(cx, cz)
				var b := fresh._col(cx, cz)
				if a != b or old.cols.keys() != fresh.cols.keys():
					error = "列对照 %d (%d,%d) " % [mode, cx, cz] + _difference("ci", a, b)
					return false
				checked += 1
		if mode == 2:
			continue
		# 原样本混合行较多。补齐整窗同号、非核心、越界高位、两号交替及各柱位相位，防止误判整窗。
		for value: int in [0, 1, 2, 65535, -1]:
			for g: Variant in [old, fresh]:
				g.cols.clear()
				for z in range(62, 88):
					for x in range(60, 86):
						var at := z * 131 + x if mode == 0 else 11 + z * 140 + x
						g.raster.encode_u16(at * 2, value if value >= 0 else 1 + (x & 1) * 2)
			for cx in range(-1, 2):
				for cz in range(-1, 2):
					var a: Array = old._col(cx, cz)
					var b := fresh._col(cx, cz)
					if a != b or old.cols.keys() != fresh.cols.keys():
						error = "整窗对照 %d 值 %d (%d,%d) " % [mode, value, cx, cz] + _difference("ci", a, b)
						return false
					checked += 1
	print("PF110DIFF column cases=", checked)
	return true


func _mixed(i: int) -> Grid:
	# 两栋楼在同一列内交界。第一栋含两个部件，外圈还能看到第二栋，在邻墙重排时和首轮失效区重叠。
	var g := Grid.new()
	g.r_x0 = -8
	g.r_z0 = -8
	g.r_w = 16
	g.r_h = 8
	g.raster.resize(256)
	for j in 128:
		var first := j % 16 < 5
		g.raster.encode_u16(j * 2, (1 if j < 64 else 3) if first else 2)
	var top := 1528.0 if i % 4 == 1 else 96.0
	g.p_base = PackedFloat32Array([0, -512, -32, -32])
	g.p_top = PackedFloat32Array([0, top, 120, 96])
	g.p_floor = PackedFloat32Array([0, 3, 3, 4])
	g.p_bld = PackedInt32Array([0, 1, 2, 1])
	g.b_top = PackedFloat32Array([0, top, 120])
	g.b_rect = PackedInt32Array([0, 0, 0, 0, -8, -8, -4, -1, -3, -8, 7, -1])
	g.cy_min = -64
	g.cy_max = 191
	return g


func _compare(name: String, src: Grid, cap: int, events: Array) -> bool:
	var old: Variant = reference.new()
	var fresh := Grid.new()
	for g: Variant in [old, fresh]:
		for field: String in SOURCE:
			g.set(field, src.get(field))
		g.cache_cap = cap
		g.setup()
	for i in events.size():
		var event: Array = events[i]
		error = "%s #%d %s" % [name, i, str(event)]
		var a := _step(old, event)
		var b := _step(fresh, event)
		if not prep_error.is_empty():
			error += " " + prep_error
			return false
		_compare_outside(old, fresh, event[2], a, b)
		if a != b:
			error += " " + _difference("step", a, b)
			return false
		if event[0] == "prep":
			# 旧版没有辅助字段；新版验证截断后不保留候选列和楼号，不要求旧副本声明它们。
			if not fresh._prep_main.is_empty() or fresh._prep_cy != -1000:
				error += " 主列候选未清"
				return false
			var keys: Variant = fresh.get("_prep_walls")
			if keys != null and (not keys.is_empty() or fresh.get("_prep_b") != -1 or fresh.get("_prep_rect") != Vector4i()):
				error += " 前缀状态未清"
				return false
		if event[0] == "mixed":
			var redo: PackedInt64Array = a[0]
			if redo.count(Grid.key(-1, 9, -1)) != 2:
				error += " 未覆盖无操作游标的旧版重复重排"
				return false
			duplicates += 1
		for field: String in STATE:
			var left: Variant = old.get(field)
			var right: Variant = fresh.get(field)
			if left != right:
				error += " " + _difference(field, left, right)
				return false
			if left is Dictionary and left.keys() != right.keys():
				error += " " + _difference(field + ".keys", left.keys(), right.keys())
				return false
		steps += 1
	dropped += fresh.evictions
	return true


func _compare_outside(a_grid: Variant, b_grid: Grid, p: Vector3, a: Array, b: Array) -> void:
	# 只在两侧都确认归属为空且两个返回值均为 NaN 时，统一对应查询的局部比较副本。
	# 负无穷、正无穷、任一侧单独 NaN 或归属有效时的 NaN 都不豁免。
	if a.size() != b.size():
		return
	for i in 3:
		var x := p.x + float(i * 2 - 2)
		if a_grid.part_at(x, p.z) != 0 or b_grid.part_at(x, p.z) != 0:
			continue
		var old_row: Array = a[i - 3]
		var new_row: Array = b[i - 3]
		for j in 2:
			var old_value: float = old_row[j]
			var new_value: float = new_row[j]
			if is_nan(old_value) and is_nan(new_value):
				if paired_nan < 2:
					print("PF110DIFF ", error, " xz=", Vector2(x, p.z), " field=", "top_below" if j == 0 else "bottom_above",
							" part=0/0 old=", old_value, " new=", new_value)
				paired_nan += 1
				old_row[j] = "outside"
				new_row[j] = "outside"


func _difference(field: String, a: Variant, b: Variant) -> String:
	# 大数组仅打印首个差异的完整路径和值，避免截断日志后看不到错误发生在哪个键。
	if typeof(a) == typeof(b):
		if a is Dictionary:
			for key: Variant in a:
				if not b.has(key):
					return "%s[%s] 新版缺键" % [field, key]
				if a[key] != b[key]:
					return _difference("%s[%s]" % [field, key], a[key], b[key])
			for key: Variant in b:
				if not a.has(key):
					return "%s[%s] 旧版缺键" % [field, key]
		elif a is Array or a is PackedInt32Array or a is PackedInt64Array or a is PackedFloat32Array:
			if a.size() != b.size():
				return "%s.size old=%s new=%s" % [field, a.size(), b.size()]
			for i in a.size():
				if a[i] != b[i]:
					return _difference("%s[%d]" % [field, i], a[i], b[i])
	return "%s old=%s new=%s" % [field, str(a).left(140), str(b).left(140)]


func _prep_case(g: Variant, plan: String, out: Array) -> void:
	# 单槽反复淘汰，强制同时覆盖行中断点、换行和连续完成。板块编号越界时只核对原扫描输出。
	# 只填层花样，不写游标。分别覆盖邻面在准备后填缓存、预先有缓存的列被沿用两种情况。
	if plan in ["late_layers", "old_layers"]:
		if plan == "old_layers":
			g.layers(g._col(-1, -1), -2)
		var ready: bool = g.prep_cols(1, 100000, -13.5) if g.get_script() == Grid else g.prep_cols(1, 100000)
		if not ready:
			prep_error = "主列未准备完成"
			return
		var ci: Array = g._col(-1, -1)
		if plan == "late_layers":
			g.layers(ci, -2)
		if not ci[8].has(-2):
			prep_error = "未覆盖层花样回填"
		# 单槽驱逐后仍持有原表，确保旧缓存被原地清掉。
		out.append(ci[8])
		return
	if plan == "alias":
		var rect: PackedInt32Array = g.b_rect.duplicate()
		rect[5] = -8192
		rect[7] = -8185
		g.b_rect = rect
		while not g.prep_cols(1, 100000):
			pass
		out.append(g._preparing.keys())
		return
	var limit := 4 if plan == "half" else (5 if plan == "switch" else 9)
	for i in limit:
		g._col(-2 + floori(float(i) / 3.0), -2 + i % 3)
		# 第五个键是主列。分别在备列中途、完成后降低一层，并保留无第三参的旧版对照。
		var y := -5.5 if plan == "late_lower" or (plan == "lower" and i < 5) else -13.5
		var ready: bool = g.prep_cols(1, -1, y) if g.get_script() == Grid else g.prep_cols(1, -1)
		out.append([ready, g._preparing.keys()])
		if ready != (i == 8) or g._preparing.size() != i + 1:
			prep_error = "单列推进或行间断点错误 %d" % i
	if g.get_script() == Grid and plan in ["lower", "late_lower", "late_hit"]:
		if (plan == "lower" and (g._prep_cy != -1000 or not g._prep_main.is_empty())) or (plan != "lower" and g._prep_main.size() != 1):
			prep_error = "断高切换后主列候选失效不符"
	if plan == "late_hit":
		# 备列完成后插入新爆点并只消费一个块，同时覆盖新游标和未消费操作。
		var hit: Dictionary = g.blast(Vector3(-4.5, -13.5, -5.5), 5.0, 11026)
		out.append(hit)
		if hit["keys"].size() < 2:
			prep_error = "备列后爆点未覆盖两个块"
		else:
			out.append(g.ensure(hit["keys"][0]))
	if plan == "switch":
		while not g.prep_cols(2, 100000):
			pass
		while not g.prep_cols(1, 100000):
			pass
	elif plan == "resume":
		if not g.prep_cols(1, -1):
			prep_error = "相同范围重复完成时丢失预建列"
	elif plan == "extent":
		var rect: PackedInt32Array = g.b_rect.duplicate()
		rect[6] = 7
		g.b_rect = rect
		while not g.prep_cols(1, 100000):
			pass
	elif plan == "dynamic":
		# 邻楼已提前降低，完成预建不应冻结其旧高度。
		g.b_cut[2] = -32.0
	out.append(g._preparing.keys())


func _step(g: Variant, event: Array) -> Array:
	var b: int = event[1]
	var p: Vector3 = event[2]
	var out := []
	if event[0] == "hit":
		# 一部分立即消费后释放，另一部分保留未消费日志，迫使后续截断同时遇到旧洞和新洞。
		var hit: Dictionary = g.blast(p, event[5], event[4])
		out.append(hit)
		for k: int in hit["keys"]:
			if (k & 3) != int(event[3]):
				out.append(g.ensure(k))
				if (k & 1) == 0:
					g.release_chunk(k)
	else:
		if event[0] == "mixed":
			var cold := Grid.key(-1, 9, -1)
			g.voxelize(cold)
			g.release_chunk(cold)
			var high := 191 if g.b_top[1] > 1000.0 else 10
			var k := Grid.key(-1, high, -1)
			g._lat_b(k, g._col(-1, -1), high)
			g.lat[k] = -2
			# 同槽写入更低层并触发归属表淘汰，随后重复初始化，不应丢掉原高层记录。
			g._lat_b(Grid.key(0, -4, -132), g._col(0, -132), -4)
			g.setup()
		if event[0] == "prep":
			_prep_case(g, event[3], out)
		elif event[3] and g.get_script() == Grid:
			# 只有候选版接收断高，基线仍用原入口，强制比较压缩主列路径与原逐列输出。
			while not g.prep_cols(b, 100000, p.y):
				pass
		elif event[3]:
			while not g.prep_cols(b, 100000):
				pass
		var redo: PackedInt64Array = g.set_cut(b, p.y)
		if event[0] == "prep" and event[3] in ["late_layers", "old_layers"] and not out.is_empty() and not out[0].is_empty():
			prep_error = "提交后原层表未清空"
		out.append(redo)
		for k: int in redo:
			out.append(g.ensure(k))
	var cy := floori(p.y / Grid.CS)
	out.append(g.integrity(b, cy))
	out.append(g.weak_dir(b, cy))
	for dx in [-2, 0, 2]:
		out.append([g.top_below(p.x + dx, p.z, p.y + 12.0), g.bottom_above(p.x + dx, p.z, p.y - 8.0),
				g.vox_at(floori(p.x + dx), floori(p.y), floori(p.z))])
	return out
