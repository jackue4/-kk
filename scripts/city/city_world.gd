extends "res://scripts/city/city_world_scene.gd"
## 涩谷关卡的城市：完整楼体网格 + 碰撞查询 + 瓦砾可踩高度表；楼的破坏全部走 DK（city_dk.gd 接上后调 use_dk）。
##
## · 完整的楼：烘好的网格（一栋一段，按 64 米格子合批），平时挂完好版材质；DK 把挨打 / 塌了的楼格换成 city_bldg_dk 的材质
##   （已经换成体素画的块、截断高以上丢掉），完整网格从来不用重建。
## · 查询（关卡移动 / 镜头 / 碎块落地）：height / solid_h / solid_at / solid_ceil / solid_any。能拆的楼在 DK 打过的列按 DK 体素答，
##   没打过的列按楼表（底 / 顶 / 截断高）答。
## · 瓦砾：DK 坍塌演出（city_dk.gd）开塌时 rubble_plan / rubble_plan_step 分帧算堆形，按下落进度 rubble_apply 抬高可踩高度，
##   沉没以后 rubble_clear 排队分帧清掉（PF-100 稀疏格）。
## 故意不写 class_name：用 preload 引用。

## PF-55e：本文件是继承链的最上层（对外的入口，city_level.gd 照旧 preload 它）。只留 setup、查询、瓦砾、杂项、_process 和统计；
## 其余按层拆到 city_world_base / scene.gd，层次和规则见 city_world_base.gd 开头。
## 2026-12-12：老的 0.5 米体素破坏（体素化 / 挖 / 重排 / 承重坍塌 / 封顶 / 分帧调度，PF-53 / 54 / 58 / 92 的老路径部分）和
## --city-old-destruct 开关整个删掉，DK 是唯一路径。

func setup(data: CityData, timings: CityData.LoadTimings, sliced: bool) -> bool:
	d = data
	# 查询和镜像更新要等楼表、落脚和道具索引全部可用。
	set_process(false)
	var tree := get_tree()
	var t := Time.get_ticks_usec()
	cut.resize(d.count)
	cut.fill(1.0e6)
	# PF-100：瓦砾表默认用 32 米块的稀疏格（常驻 −5 MB）；--pf100-baseline 回到整张表
	# 总开关与单项对照需共用PF-100 的取值。
	_rb_reset(not PerfFlags.baseline("PF-100"))
	_build_materials()
	timings.mark("楼体材质与楼表", t)
	if sliced:
		await tree.process_frame
	await _build_tiles(timings, sliced)
	if sliced:
		await tree.process_frame
	if not await _build_ground(timings, sliced):
		return false
	# CO-01：地面网格按原来的循环格铺完，从这里起世界不再循环，四边接海岸（不建邻格复制体）
	if d.coast != null:
		d.period = 0.0
		coast = d.coast
	# PF-114：分层包已在解压时压成 RG8。旧包和贴图对照仍需等纹理上传，避免提前丢掉原始通道。
	t = Time.get_ticks_usec()
	if d.compact_ground():
		timings.mark("地表栅格压缩", t)
	if sliced:
		await tree.process_frame
	t = Time.get_ticks_usec()
	_build_elevated()
	timings.mark("高架及落脚索引", t)
	if sliced:
		await tree.process_frame
	t = Time.get_ticks_usec()
	debris = Debris.new()
	debris.name = "Debris"
	debris.world = self
	debris.mobile = mobile
	add_child(debris)
	timings.mark("碎块池", t)
	if sliced:
		await tree.process_frame
	t = Time.get_ticks_usec()
	props = Props.new()
	props.name = "Props"
	props.world = self
	add_child(props)
	# 等所有道具格就绪再建镜像，分段计时只累计构建工作。
	t += await props.build(tree if sliced else null)
	timings.mark("道具及图集", t)
	# PF-89：道具建完，meta.json 的大块摆点表没人再读，放掉（只留高架小表）。放在镜像合批之前，那一段的临时峰值也跟着降
	t = Time.get_ticks_usec()
	if d.release_bulk_props():
		timings.mark("释放摆点表", t)
	if sliced:
		await tree.process_frame
	t = Time.get_ticks_usec()
	_build_mirrors()
	timings.mark("镜像合批与索引", t)
	set_process(true)
	return true


# ---------- 查询（和 GridWorld 同一套口径）----------

func height(x: float, z: float) -> float:
	return d.height(x, z)


# 房间按四米格发可站高度，不能让本地堆形或镜头距离改写碰撞。
var _room_live := false
## PF-182：瓦砾、截断高、破坏系统接入改过几次。镜头没动时靠它判断上一帧的遮挡结果还能不能用
var geo_rev := 0
var _room_rubble := {}
var _room_columns := {}


func room_geometry(batch: Dictionary) -> void:
	geo_rev += 1
	_room_live = true
	if batch.full:
		cut.fill(1.0e6)
		_room_rubble.clear()
		_room_columns.clear()
		if dk != null:
			dk.g.room_blocks.clear()
	for b: int in batch.cuts:
		cut[b] = minf(cut[b], float(batch.cuts[b][3]) * 8.0)
	if dk != null:
		dk.g.room_blocks.merge(batch.blocks, true)
		dk.g.room_cut = cut
		for key: Vector4i in batch.blocks:
			_room_columns[Vector2i(key.y, key.w)] = true
	for cell: Vector2i in batch.rubble:
		if batch.rubble[cell] == null:
			_room_rubble.erase(cell)
		else:
			_room_rubble[cell] = batch.rubble[cell]


func rubble_at(x: float, z: float) -> float:
	if _room_live:
		return float(_room_rubble.get(Vector2i(floori(d.wrap1(x) / 4.0), floori(d.wrap1(z) / 4.0)), -1000.0))
	var i := int(floor(x)) + _rb_n / 2
	var j := int(floor(z)) + _rb_n / 2
	if i < 0 or j < 0 or i >= _rb_n or j >= _rb_n:
		return -1000.0
	if _rb_sparse:
		# PF-100：没分配的块整块都是 -1000（和原表一样）；分配过的块里存的就是原表那一格的 float32
		var o := _rb_idx[(i >> RB_SH) + (j >> RB_SH) * _rb_bw]
		if o < 0:
			return -1000.0
		return _rb_pool[o + (i & RB_MASK) + ((j & RB_MASK) << RB_SH)]
	return _rubble[i + j * _rb_n]


## PF-100：按模式清空瓦砾表。sparse = true：稀疏格（块表全 -1，不分配块）；false：旧写法的整张表（全 -1000）。
## setup 调一次；探针（_tasks/perf/pf100_rubble_bench.gd）切模式对照时也调它，两种模式的写入和查询结果逐格相同
func _rb_reset(sparse: bool) -> void:
	geo_rev += 1
	_rb_sparse = sparse
	_rb_bw = (_rb_n + RB_MASK) >> RB_SH
	_rb_pool = PackedFloat32Array()
	if sparse:
		_rubble = PackedFloat32Array()
		_rb_idx.resize(_rb_bw * _rb_bw)
		_rb_idx.fill(-1)
		if _rb_blank.size() != RB_CELLS:
			_rb_blank.resize(RB_CELLS)
			_rb_blank.fill(-1000.0)
	else:
		_rb_idx = PackedInt32Array()
		_rubble.resize(_rb_n * _rb_n)
		_rubble.fill(-1000.0)


## 能拆的楼在 (x, z) 这一列是不是 DK 打过的（打过的按 DK 体素答碰撞，没打过的按楼表答）。DK 接上之前一律算没打过
func _dk_col(x: float, z: float) -> bool:
	# 战斗帧可能先于表现队列完成，已知变化列须立即走房间查询。
	if dk == null:
		return false
	var u := d.wrap1(x)
	var v := d.wrap1(z)
	return dk.touched(u, v) or (_room_live and _room_columns.has(Vector2i(floori(u / 8.0), floori(v / 8.0))))


## 点在不在楼 / 瓦砾 / 高架里（不含地形）
func solid_box_at(p: Vector3) -> bool:
	if p.y < rubble_at(p.x, p.z):
		return true
	var b := d.bid_at(p.x, p.z)
	if b != 0 and p.y >= d.b_base[b] and p.y < d.b_top[b]:
		if not d.is_core(b):
			return true
		if p.y < cut[b]:
			var q := d.wrap(p)
			if not _dk_col(q.x, q.z) or dk.vox(q) != 0:
				return true
	for e: Array in _elev_at(p.x, p.z):
		if p.y <= float(e[0]) and p.y >= float(e[1]):
			return true
	if machi != null and machi.solid_box_at(p):
		return true
	if up_sites != null and up_sites.solid_box_at(p):
		return true
	return coast != null and coast.solid_box_at(p)


## 粗看这一点挡不挡视线：只问地形、楼的外形和海岸
func sight_solid(p: Vector3) -> bool:
	var b := d.bid_at(p.x, p.z)
	if b != 0 and p.y >= d.b_base[b] and p.y < (minf(d.b_top[b], cut[b]) if d.is_core(b) else d.b_top[b]):
		return true
	return p.y < d.height(p.x, p.z) - 0.05 or (machi != null and machi.solid_box_at(p)) or (coast != null and coast.solid_box_at(p))


func solid_at(p: Vector3) -> bool:
	return p.y < d.height(p.x, p.z) - 0.05 or solid_box_at(p)


## (x, z) 这一列：底面低于 below 的实心段里，最高那段的顶（没有 = -1e9）。另一个参数 lim 兼容 GridWorld（不用）
func solid_h(x: float, z: float, below := 1.0e9, _lim := 1.0e9) -> float:
	var best := -1.0e9
	var rb := rubble_at(x, z)
	if rb > -999.0 and d.height(x, z) < below:
		best = rb
	var b := d.bid_at(x, z)
	if b != 0 and d.b_base[b] < below:
		if d.is_core(b) and _dk_col(x, z):
			var t := dk.top_below(d.wrap1(x), d.wrap1(z), below)
			if not is_nan(t):
				best = maxf(best, t)
		else:
			var top := minf(d.b_top[b], cut[b]) if d.is_core(b) else d.b_top[b]
			if top > d.b_base[b]:
				best = maxf(best, top)
	for e: Array in _elev_at(x, z):
		if float(e[1]) < below:
			best = maxf(best, float(e[0]))
	if coast != null:
		best = maxf(best, coast.solid_h(x, z, below))
	if machi != null:
		best = maxf(best, machi.solid_h(x, z, below))
	if up_sites != null:
		best = maxf(best, up_sites.solid_h(x, z, below))
	return best


## 头顶：above 以上第一块实心的底（没有 = 1e9）
func solid_ceil(x: float, z: float, above: float) -> float:
	var best := 1.0e9
	var b := d.bid_at(x, z)
	if b != 0:
		var top := minf(d.b_top[b], cut[b]) if d.is_core(b) else d.b_top[b]
		# 整栋截掉后不再留下旧楼底。
		if _room_live and top <= d.b_base[b]:
			pass
		elif d.b_base[b] >= above:
			best = d.b_base[b]
		elif top > above and d.is_core(b):
			if _dk_col(x, z):
				var t := dk.bottom_above(d.wrap1(x), d.wrap1(z), above)
				if not is_nan(t):
					best = minf(best, t)
			else:
				best = above      # 在完整楼里（不该在）：别往上顶
	for e: Array in _elev_at(x, z):
		if float(e[1]) >= above:
			best = minf(best, float(e[1]))
	if coast != null:
		best = minf(best, coast.solid_ceil(x, z, above))
	if machi != null:
		best = minf(best, machi.solid_ceil(x, z, above))
	if up_sites != null:
		best = minf(best, up_sites.solid_ceil(x, z, above))
	return best


## PF-182：走路时每帧问好几次，绝大多数时候周围是空地。按 4 米格记住「连同半径在内都空」的格子，
## 楼、瓦砾、截断高一变（geo_rev）就整批作废。会动的列车每次照问。
var _bare := {}
var _bare_rev := -1
var _bare_r := -1.0
var _bare_up: RefCounted = null
var _bare_mc: RefCounted = null


func solid_any(x: float, z: float, r: float) -> bool:
	# 建场途中新场地和樱丘才挂上，挂上那一刻也要重记
	if _bare_rev != geo_rev or _bare_r != r or _bare_up != up_sites or _bare_mc != machi or _bare.size() > 512:
		_bare_rev = geo_rev
		_bare_up = up_sites
		_bare_mc = machi
		_bare_r = r
		_bare.clear()
	var cell := Vector2i(floori(x * 0.25), floori(z * 0.25))
	var bare: Variant = _bare.get(cell)
	if bare == null:
		bare = _cell_bare(cell, r)
		_bare[cell] = bare
	if bare:
		return coast != null and coast.solid_any(x, z)
	return _solid_any(x, z, r)


## 这一格里任何一点按半径 r 去问都碰不到静止的东西。宁可漏判成「不空」，不能反过来
func _cell_bare(cell: Vector2i, r: float) -> bool:
	var x0 := float(cell.x) * 4.0
	var z0 := float(cell.y) * 4.0
	for gz in range(floori(z0 / 16.0), floori((z0 + 4.0) / 16.0) + 1):
		for gx in range(floori(x0 / 16.0), floori((x0 + 4.0) / 16.0) + 1):
			if _elev_hash.has(Vector2i(gx, gz)):
				return false
	for j in range(floori(z0 - r), ceili(z0 + 4.0 + r) + 1):
		for i in range(floori(x0 - r), ceili(x0 + 4.0 + r) + 1):
			var px := float(i)
			var pz := float(j)
			if d.bid_at(px, pz) != 0 or rubble_at(px, pz) > -999.0 or (up_sites != null and up_sites.solid_any(px, pz)) \
					or (machi != null and machi.solid_any(px, pz)):
				return false
	return true


func _solid_any(x: float, z: float, r: float) -> bool:
	for dz: float in [-r, 0.0, r]:
		for dx: float in [-r, 0.0, r]:
			if d.bid_at(x + dx, z + dz) != 0 or rubble_at(x + dx, z + dz) > -999.0:
				return true
			if up_sites != null and up_sites.solid_any(x + dx, z + dz):      # CU-01：新场地的格子也按半径看（8 米格）
				return true
	return not _elev_at(x, z).is_empty() or (machi != null and machi.solid_any(x, z)) or (coast != null and coast.solid_any(x, z))


## PF-182：这块水平范围里挡镜头的东西的版本。-1 = 有列车经过，这一帧别复用。
## 打过的楼也能复用：每记一炸、每截断一次 dk.g.edits 都加一。洞是晚几帧才挖的，但查询会当场补挖，答案只跟记过哪些炸有关。
func occl_rev(x0: float, z0: float, x1: float, z1: float) -> int:
	if coast != null and coast.dyn_over(x0, z0, x1, z1):
		return -1
	return geo_rev if dk == null else geo_rev + dk.g.edits


## PF-182：镜头遮挡走线用。4 米格 → 格里的地面、楼顶最高到哪（不看截断，只会偏高）；有高架、街区、场地、海岸实心物的格子记 INF。
## 视线在这一格里的几点都比它高，就不用逐点问了，结果和逐点问一样。这些东西建好就不再变，所以记住一直用；
## 会变的只有瓦砾（现查）和列车（sky_open 先挡掉）。
var _sky := {}
var _sky_from: Array = []


## 这一片能不能用 sky_cap
func sky_open(x0: float, z0: float, x1: float, z1: float) -> bool:
	if not _room_live or d.period > 0.0 or coast == null or coast.dyn_over(x0, z0, x1, z1):
		return false
	if _sky_from.is_empty() or _sky_from[0] != machi or _sky_from[1] != up_sites or _sky_from[2] != coast.fair or _sky.size() > 1024:
		_sky_from = [machi, up_sites, coast.fair]
		_sky.clear()
	return true


func sky_cap(cell: Vector2i) -> float:
	var top: Variant = _sky.get(cell)
	if top == null:
		top = _cell_top(cell)
		_sky[cell] = top
	return maxf(top, float(_room_rubble.get(cell, -1000.0)))


func _cell_top(cell: Vector2i) -> float:
	var x0 := cell.x * 4
	var z0 := cell.y * 4
	# 出了老城（地形换成海床）照旧逐点问
	if x0 < -952 or z0 < -952 or x0 > 948 or z0 > 948 or _elev_hash.has(Vector2i(x0 >> 4, z0 >> 4)):
		return INF
	# 这几张表的格子都在 8 米以上，看四个角就够
	for q in 4:
		var x := float(x0 + (q & 1) * 4)
		var z := float(z0 + (q >> 1) * 4)
		if coast.still_any(x, z) or (machi != null and machi.solid_any(x, z)) or (up_sites != null and up_sites.solid_any(x, z)):
			return INF
	var n := d.n
	var peak := 0
	var best := -1.0e9
	var last := 0
	for j in range(z0 + d.half - 1, z0 + d.half + 5):
		var row := j * n + x0 + d.half
		for i in range(row - 1, row + 5):
			peak = maxi(peak, d.terr.decode_u16(i * 2))
			var b := d.bid.decode_u16(i * 2)
			if b != 0 and b != last:
				last = b
				best = maxf(best, d.b_top[b])
	return maxf(best, float(peak - 5000) * 0.01 + 0.001)


func ceil_at(_x: float, _z: float) -> float:
	return 1.0e9


## 脚在 y 的东西在 (x, z) 踩多高（碎块落地也用它）
func floor_at(x: float, z: float, y := 1.0e9) -> float:
	var h := d.height(x, z)
	return maxf(h, solid_h(x, z, (maxf(y, h) + 0.6) if y < 1.0e8 else 1.0e9))


# ---------- 瓦砾（DK 坍塌演出用，city_dk.gd） ----------

func _rubble_bounds(b: int) -> Rect2i:
	var lo := Vector2i(d.b_box[b * 4], d.b_box[b * 4 + 1]) - Vector2i.ONE * (d.half + 4)
	var hi := Vector2i(d.b_box[b * 4 + 2], d.b_box[b * 4 + 3]) - Vector2i.ONE * (d.half - 5)
	return Rect2i(lo, hi - lo)


## 瓦砾堆沉没以后清掉这栋楼占地一圈的可踩高度（排队，_process 里按行分帧清）
func rubble_clear(b: int) -> void:
	# 联机可站面只听消退差分。
	if _room_live:
		return
	var box := _rubble_bounds(b)
	_rubble_jobs.append({"b": b, "box": box, "row": box.position.y})


## DK 演出用（city_dk.gd，origin/develop 合并进来）：开塌时算一遍堆形存起来（rubble_plan_step 分帧算），之后按下落进度只做乘加（rubble_apply）。
## fp / in / x / z 给瓦砾堆的方块摆位置用。合并：idx 存整表下标（ii + jj * _rb_n），写入时按 PF-100 稀疏格换算（rubble_apply）
func rubble_plan(b: int, cut_y: float, h_max: float) -> Dictionary:
	var x0 := d.b_box[b * 4] - d.half - 4
	var z0 := d.b_box[b * 4 + 1] - d.half - 4
	var x1 := d.b_box[b * 4 + 2] - d.half + 5
	var z1 := d.b_box[b * 4 + 3] - d.half + 5
	return {"b": b, "cut": cut_y, "h": h_max, "x0": x0, "x1": x1, "z1": z1, "j": z0, "done": false,
		"cx": float(x0 + x1) * 0.5, "cz": float(z0 + z1) * 0.5,
		"rx": maxf(float(x1 - x0) * 0.5, 2.0), "rz": maxf(float(z1 - z0) * 0.5, 2.0),
		"idx": PackedInt32Array(), "base": PackedFloat32Array(), "w": PackedFloat32Array(), "fp": PackedFloat32Array(),
		"in": PackedByteArray(), "x": PackedInt32Array(), "z": PackedInt32Array()}


## 往下算几行，到 deadline（Time.get_ticks_usec）为止；算完返回 true
func rubble_plan_step(plan: Dictionary, deadline: int) -> bool:
	if bool(plan["done"]):
		return true
	var b := int(plan["b"])
	var cut_y := float(plan["cut"])
	var h_max := float(plan["h"])
	var x0 := int(plan["x0"])
	var x1 := int(plan["x1"])
	var z1 := int(plan["z1"])
	var cxm := float(plan["cx"])
	var czm := float(plan["cz"])
	var rx := float(plan["rx"])
	var rz := float(plan["rz"])
	var idx: PackedInt32Array = plan["idx"]
	var base: PackedFloat32Array = plan["base"]
	var w: PackedFloat32Array = plan["w"]
	var fp: PackedFloat32Array = plan["fp"]
	var ins: PackedByteArray = plan["in"]
	var xs: PackedInt32Array = plan["x"]
	var zs: PackedInt32Array = plan["z"]
	var j := int(plan["j"])
	while j < z1:
		var jj := j + _rb_n / 2
		if jj >= 0 and jj < _rb_n:
			for i in range(x0, x1):
				var ii := i + _rb_n / 2
				if ii < 0 or ii >= _rb_n:
					continue
				var o := d.bid_px(i + d.half, j + d.half)
				var inside := o == b
				if not inside and o != 0:
					continue
				var f := clampf(1.0 - Vector2((float(i) + 0.5 - cxm) / rx, (float(j) + 0.5 - czm) / rz).length() * 0.85, 0.0, 1.0)
				if not inside:
					f *= 0.45
				if f <= 0.0:
					continue
				var hsh := float(((i * 73856093) ^ (j * 19349663)) & 255) / 255.0
				var ground := d.height(float(i) + 0.5, float(j) + 0.5)
				var pf := pow(f, 0.7)
				idx.append(ii + jj * _rb_n)
				base.append(maxf(ground, cut_y) if inside else ground)
				w.append(h_max * pf * (0.75 + 0.5 * hsh))
				fp.append(pf)
				ins.append(1 if inside else 0)
				xs.append(i)
				zs.append(j)
		j += 1
		if Time.get_ticks_usec() >= deadline:
			break
	# Packed 数组是值语义：改完写回
	plan["j"] = j
	plan["idx"] = idx
	plan["base"] = base
	plan["w"] = w
	plan["fp"] = fp
	plan["in"] = ins
	plan["x"] = xs
	plan["z"] = zs
	plan["done"] = j >= z1
	return j >= z1


func rubble_apply(plan: Dictionary, k: float) -> void:
	# 联机堆形仅作演出，不回写可站面。
	if _room_live:
		return
	geo_rev += 1
	var idx: PackedInt32Array = plan["idx"]
	var base: PackedFloat32Array = plan["base"]
	var w: PackedFloat32Array = plan["w"]
	if not _rb_sparse:
		for i in idx.size():
			var tgt := base[i] + w[i] * k
			if tgt > _rubble[idx[i]]:
				_rubble[idx[i]] = tgt
		return
	# PF-100 稀疏格：块第一次有瓦砾才在池尾拷一块全 -1000 的模板
	for i in idx.size():
		var tgt := base[i] + w[i] * k
		var ii := idx[i] % _rb_n
		var jj := idx[i] / _rb_n
		var bk := (ii >> RB_SH) + (jj >> RB_SH) * _rb_bw
		var o := _rb_idx[bk]
		var cell := (ii & RB_MASK) + ((jj & RB_MASK) << RB_SH)
		if o < 0:
			if tgt <= -1000.0:
				continue
			o = _rb_pool.size()
			_rb_pool.append_array(_rb_blank)
			_rb_idx[bk] = o
		if tgt > _rb_pool[o + cell]:
			_rb_pool[o + cell] = tgt


## 清瓦砾任务往下清一行（先进先出）
func _step_rubble() -> void:
	geo_rev += 1
	var job: Dictionary = _rubble_jobs[0]
	var box: Rect2i = job["box"]
	var j: int = job["row"]
	var jj := j + _rb_n / 2
	if jj >= 0 and jj < _rb_n:
		for i in range(box.position.x, box.end.x):
			var ii := i + _rb_n / 2
			if ii < 0 or ii >= _rb_n:
				continue
			if not _rb_sparse:
				_rubble[ii + jj * _rb_n] = -1000.0
				continue
			# PF-100 稀疏格：块没分配时整块本来就全是 -1000，不用动；块留着不回收
			var o := _rb_idx[(ii >> RB_SH) + (jj >> RB_SH) * _rb_bw]
			if o >= 0:
				_rb_pool[o + (ii & RB_MASK) + ((jj & RB_MASK) << RB_SH)] = -1000.0
	job["row"] = j + 1
	if j + 1 >= box.end.y:
		_rubble_jobs.pop_front()


## 清瓦砾任务到 deadline（Time.get_ticks_usec）为止，至少清一行
func _tick_rubble(deadline: int) -> void:
	_step_rubble()
	while not _rubble_jobs.is_empty() and Time.get_ticks_usec() < deadline:
		_step_rubble()


# ---------- 每帧 ----------

func _process(dt: float) -> void:
	if _mat_dk != null:
		_dk_poll_t -= dt
		if _dk_poll_t <= 0.0:
			_dk_poll_t = 0.4
			_dk_mark_damage()
	if not _rubble_jobs.is_empty():
		_tick_rubble(Time.get_ticks_usec() + RUBBLE_BUDGET_US)
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		_tick_mirrors(to_local(camera.global_position))


## DK 接上（city_dk.gd）：碰撞改按 DK 答（见 solid_*），邻格的楼在象限挨过打以后换成 DK 的完整楼材质（_dk_mark_damage）。
## origin/develop 的写法是邻格四个象限一接上就全换 DK 材质；合并后没挨过打的象限照旧挂完好版 / 远景版（PF-52a / PF-55h，不带 discard）
func use_dk(node: DkWorld, mat_dk: ShaderMaterial) -> void:
	geo_rev += 1
	dk = node
	_mat_dk = mat_dk
	if _mat_intact == null:
		# 对照档（--pf52a-baseline / -no-shader）没有完好版：邻格楼体一律用 DK 材质（同 origin/develop）
		for key: Vector3i in _mirror_static:
			var building := (_mirror_static[key] as Node3D).get_node_or_null("Building") as MeshInstance3D
			if building != null:
				building.material_override = _mat_dk
	_dk_mark_damage()


## 稳帧套件（scripts/perf_kit/pk_level.gd）要收画面时，这关自己能收的：离人 MIRROR_NEAR 米以外的邻格复制体（循环世界的远景）先不挂。
## 走到接缝边上的那几格照画（不然看得见世界的边）。合并：本地的邻格复制体本来就按镜头距离挂载（PF-52a / PF-52d），这一档只是把半径收小
func perf_steps() -> Array:
	if _mirror_offsets.is_empty() or not _lazy_mirrors:
		return []
	return [["远处邻格的复制体", func(on: bool) -> void:
		_mirror_cut = on
		_mirror_camera = Vector3.INF]]      # 下一帧整轮重算挂载


## 2026-12-15 场景复原（city_dk.reset）：截断高、可踩的瓦砾高度清掉
func clear_damage() -> void:
	# 换房重建时同步清掉查询索引。
	_room_rubble.clear()
	_room_columns.clear()
	cut.fill(1.0e6)
	_rubble_jobs.clear()
	_rb_reset(_rb_sparse)
	# 挨过打换成 DK 材质的邻格楼体也换回完好版（PF-52a）；远景版下次重算挂载时自己换
	for key: Vector3i in _mirror_static:
		if _mat_intact != null and _damaged_quadrants.has(key.y):
			var building := (_mirror_static[key] as Node3D).get_node_or_null("Building") as MeshInstance3D
			if building != null:
				building.material_override = _mat_intact
	_damaged_quadrants.clear()
	_mirror_camera = Vector3.INF


func stats_text() -> String:
	return dk.stats_text() if dk != null else "DK 还没接上"
