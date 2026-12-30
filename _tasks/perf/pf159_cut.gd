extends SceneTree
## 桌面与网页按同一张楼表回放，避免动态排名替换了受测楼还把变化当成优化。
const Probe := preload("res://_tasks/sim_test/pf159_room.gd")
const CityData := preload("res://scripts/city/city_data.gd")
const EffectiveCity := preload("res://scripts/city/city_effective.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rounds := 1
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pf159-rounds="):
			rounds = clampi(int(a.get_slice("=", 1)), 1, 12)
	var valid := _check_walls()
	for id: String in ["city", "nyc"]:
		var src := Probe.Grid.new()
		var period := 0.0
		if id == "city":
			var data := CityData.new()
			if not await data.load_all(null, self):
				quit(1)
				return
			# 原始楼表没有房间的三层占地修补。按房间应用一次，沿用 city_world.setup 的海岸非循环条件。
			var layers := await EffectiveCity.apply(data, self)
			if layers.is_empty() or data.coast == null:
				push_error("PF159 房间有效图层缺失")
				quit(1)
				return
			data.period = 0.0
			Probe.City.DkSrcCity.fill(src, data, Probe.City.HALF_M)
			period = data.period
		elif Probe.NySrc.fill(src, Probe.NyLevel.NyData.file_path("dk.bin.gz")).is_empty():
			quit(1)
			return
		if not _mesh_check(id, src):
			quit(1)
			return
		for i in rounds:
			var d := await Probe.cut(id, self, src, period, func() -> bool: return true)
			print("PF159CUT ", id, " ", i, " ", JSON.stringify(d))
			valid = valid and bool(d.ok) and bool(d.released)
	print("PF159CUT valid=", valid)
	quit(0 if valid else 1)


# 同一栋可有多个部件、混楼也可有两个邻居。对照不备列的直接提交，模拟备列后断高变化和已挖旧层。
func _check_walls() -> bool:
	var tested := 0
	# 冷墙、热墙、同槽异列和后到爆点都与直接提交逐项对照，避免只测到常规回退。
	for mode in 6:
		for third: int in [1, 2, 3]:
			for clipped in 4:
				for y: float in [-0.5, 0.0, 0.009, 0.011, 8.0]:
					var direct := _wall_case(false, third, clipped, y, mode)
					var prepared := _wall_case(true, third, clipped, y, mode)
					if direct != prepared or direct.is_empty():
						push_error("PF159 邻墙直扫与备列不一致 " + str([third, clipped, y, mode]))
						return false
					tested += 1
	print("PF159WALL checks=", tested)
	return true


func _wall_case(prepare: bool, third: int, clipped: int, y: float, mode: int) -> Array:
	var g := Probe.Grid.new()
	g.r_x0 = -8
	g.r_z0 = -8
	g.r_w = 16
	g.r_h = 8
	g.raster.resize(256)
	for i in 128:
		g.raster.encode_u16(i * 2, 1 if i % 16 < 8 else (2 if i % 16 < 11 else 3))
	g.p_base = PackedFloat32Array([0, -8, 0, 16])
	g.p_top = PackedFloat32Array([0, 64, 8, 48])
	g.p_floor = PackedFloat32Array([0, 3, 3, 3])
	g.p_bld = PackedInt32Array([0, 1, 2, third])
	g.b_top = PackedFloat32Array([0, 64, 48, 48])
	g.b_rect = PackedInt32Array([0, 0, 0, 0, -8, -8, -1, -1, 0, -8, 7, -1, 0, -8, 7, -1])
	g.cy_min = -1
	g.cy_max = 9
	# 原例两块墙中间空一层，另一组刚好拼满六层。检查候选是否进入补墙分支，避免空样本也通过。
	if mode in [1, 2, 3, 4]:
		g.p_base[3] = 8
	g.setup()
	if prepare:
		if not g.prep_cols(1, 1000000, 0.0):
			return []
		if mode == 1 and third == 2 and g._prep_walls.size() != 1:
			push_error("PF159 未覆盖六层连续邻墙")
			return []
	# 提交前才落地的邻楼不能误补墙，两个邻楼只塌一栋时也不能漏补。
	for b in [2, 3]:
		if clipped & (1 << (b - 2)):
			g.b_cut[b] = y
	# 保留原有热层，另验同槽碰撞、实际洞与楼顶变更。空洞例有意留在冷态。
	match mode:
		0:
			g.voxelize(Probe.Grid.key(0, 4, -1))
		2:
			g.voxelize(Probe.Grid.key(1, 6, -132))
		3:
			var hit := g.blast(Vector3(4.5, 24.5, -4.5), 1.4, 15903)
			if hit["keys"].is_empty():
				return []
		4:
			g.b_top[1] = 32
	var redo := g.set_cut(1, y)
	var result := [redo, g.chunk_ops.keys(), g.col_dmg.keys(), g.applied.duplicate(), g.top_below(-1.5, -2.5, 80.0)]
	for k: int in g.chunk_ops:
		result.append(g.ensure(k))
	return result


# 在真实挖孔后枚举六面邻块的 64 种显示组合。冷列与整层缓存的完整四边形序列必须逐码相同。
func _mesh_check(id: String, source: Probe.Grid) -> bool:
	var g := Probe.Grid.new()
	for key: String in ["r_x0", "r_z0", "r_w", "r_h", "raster", "raster_offset", "raster_stride", "raster_core",
			"p_base", "p_top", "p_floor", "p_bld", "b_top", "b_rect", "cy_min", "cy_max"]:
		g.set(key, source.get(key))
	g.setup()
	var checks := 0
	var cold_layers := 0
	var cold_us := 0
	var quads := 0
	var proof := 0
	for i in 3:
		var event: Array = Probe.EVENTS[id][i]
		var at: Vector3 = event[1]
		var x := floori(at.x / Probe.Grid.CS)
		var y := floori(at.y / Probe.Grid.CS)
		var z := floori(at.z / Probe.Grid.CS)
		var k := Probe.Grid.key(x, y, z)
		var neighbors := [Probe.Grid.key(x, y - 1, z), Probe.Grid.key(x, y + 1, z), Probe.Grid.key(x - 1, y, z),
				Probe.Grid.key(x + 1, y, z), Probe.Grid.key(x, y, z - 1), Probe.Grid.key(x, y, z + 1)]
		for nk: int in neighbors:
			g.voxelize(nk)
		g.voxelize(k)
		var hit := g.blast(at, 5.0, 11000 + int(event[0]))
		if k not in hit["keys"]:
			push_error("PF159 制网探针未命中")
			return false
		for nk: int in hit["keys"]:
			g.ensure(nk)
		var ci := g._col(x, z)
		for mask in 64:
			var shown := {k: true}
			for j in 6:
				if mask & (1 << j):
					shown[neighbors[j]] = true
			# 事先填满所有邻层以获得原算法输出；只使上下两个完整邻块的缓存失效。
			g.layers(ci, y - 1)
			g.layers(ci, y + 1)
			var reference := Probe.World.Mesher.mesh(g, k, shown)
			(ci[8] as Dictionary).erase(y - 1)
			(ci[8] as Dictionary).erase(y + 1)
			var before := int(g.stats.pat_hit) + int(g.stats.pat_miss)
			var t0 := Time.get_ticks_usec()
			var actual := Probe.World.Mesher.mesh(g, k, shown)
			cold_us += Time.get_ticks_usec() - t0
			cold_layers += int(g.stats.pat_hit) + int(g.stats.pat_miss) - before
			if actual != reference:
				push_error("PF159 制网输出不一致 " + str([id, i, mask]))
				return false
			quads += actual.size()
			checks += 1
			proof = hash([proof, actual])
	print("PF159MESH ", id, " checks=", checks, " quads=", quads, " hash=", proof, " cold_layers=", cold_layers, " us=", cold_us)
	return checks == 192 and quads > 0 and cold_layers > 0
