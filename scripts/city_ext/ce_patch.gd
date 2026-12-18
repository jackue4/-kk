extends RefCounted
## 涩谷外圈分区（CE-01）· 数据补丁：数据包载入后、世界搭建前，在内存里改 CityData。
##   1. 挖：分区矩形里的外圈合成楼（不能拆的那种）整栋去掉（楼号像素清零 + 楼体网格里按 UV2.x 丢掉它的三角形 + 道具表里去掉）；
##   2. 整地：重铺区先整平，再做各自的地形（神宫的石台 + 台阶、池子和拱桥；道玄坂整块抬成一条坡，西头和两侧是挡土墙）；
##   3. 加：按布局表摆楼 / 摊位 / 矮墙 / 树干 —— 这里只写碰撞（楼表 + 楼号栅格），外观全由 ce_house / ce_shrine / ce_take / ce_dogen 画；
##   4. 地面层补：分区里清掉路面覆盖、重算「离楼距离」（搜打撤扫空地读它）。
## 新加的碰撞体都是非核心（b_core = 0）：和外圈原来的合成楼一样不能拆、DK 不认，走现有的两层几何查询契约（bid / b_top / b_base）。
## 结果写进 data.meta["ce"]（ce_build.gd 读：车道线 / 楼的位置 / 神社落点）。
## 全部确定性（固定种子），联机各端补出来一样。故意不写 class_name。

const Zones := preload("res://scripts/city_ext/ce_zones.gd")
const CityData := preload("res://scripts/city/city_data.gd")

var d: CityData
var half := 1024
var _rng := RandomNumberGenerator.new()
var _removed := {}                 # 被挖掉的楼号
var report := {"removed": 0, "added": 0, "tris_dropped": 0, "districts": {}}


## tree 不空 = 每一步之间让一帧（进图黑幕里用）
static func apply(data: CityData, tree: SceneTree = null) -> Dictionary:
	var p: RefCounted = (load("res://scripts/city_ext/ce_patch.gd") as GDScript).new()
	var r: Dictionary = await p.call("_run", data, tree)
	return r


func _run(data: CityData, tree: SceneTree) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	d = data
	half = d.half
	report["districts"] = {}
	var worst := 0.0
	for job: Callable in [_cut_buildings, _filter_tiles, _filter_props, _clear_ground, _shrine.bind(Zones.district("shrine")),
			_takeshita.bind(Zones.district("takeshita")), _dogenzaka.bind(Zones.district("dogenzaka")), _fix_clear.bind(0, 4), _fix_clear.bind(1, 4), _fix_clear.bind(2, 4), _fix_clear.bind(3, 4)]:
		var t1 := Time.get_ticks_usec()
		job.call()
		var ms := float(Time.get_ticks_usec() - t1) / 1000.0
		worst = maxf(worst, ms)
		if OS.get_cmdline_user_args().has("--ce-steps"):
			print("[ce-step] 补丁 %s %.0f ms" % [job.get_method(), ms])
		if tree != null:
			await tree.process_frame
	report["worst_ms"] = worst
	d.meta["ce"] = report
	report["ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[city-ext] 补丁：挖掉 %d 栋外圈楼（丢 %d 个三角形）、新加 %d 栋、%.0f ms（最长一步 %.0f ms）" % [int(report["removed"]), int(report["tris_dropped"]), int(report["added"]), float(report["ms"]), worst])
	return report


# ---------- 1. 挖 ----------

func _in_any(x: float, z: float) -> bool:
	# 分区矩形 + 异象口袋的圆（口袋在路口上：把路口四角的楼挖掉，露出一块空地）
	return not Zones.district_at(x, z).is_empty() or not Zones.pocket_at(x, z, 6.0).is_empty()


## 道具（路灯 / 行道树 / 电线杆…）只去掉重铺区里的，四边马路上的留着
func _in_site(x: float, z: float) -> bool:
	return Zones.site_at(x, z) or not Zones.pocket_at(x, z, -8.0).is_empty()


func _cut_buildings() -> void:
	for b in range(1, d.count):
		if d.b_core[b] == 1:
			continue
		var x0 := d.b_box[b * 4]
		var z0 := d.b_box[b * 4 + 1]
		var x1 := d.b_box[b * 4 + 2]
		var z1 := d.b_box[b * 4 + 3]
		var cx := float(x0 + x1) * 0.5 - float(half) + 0.5
		var cz := float(z0 + z1) * 0.5 - float(half) + 0.5
		if not _in_any(cx, cz):
			continue
		_removed[b] = true
		for pz in range(z0, z1 + 1):
			for px in range(x0, x1 + 1):
				var i := pz * d.n + px
				if d.bid.decode_u16(i * 2) == b:
					d.bid.encode_u16(i * 2, 0)
	report["removed"] = _removed.size()


func _filter_tiles() -> void:
	if _removed.is_empty():
		return
	var near := Zones.DISTRICTS.map(func(z: Dictionary) -> Rect2: return (z["rect"] as Rect2).grow(260.0))
	for pk: Dictionary in Zones.POCKETS:
		var pc: Vector2 = pk["c"]
		near.append(Rect2(pc, Vector2.ZERO).grow(float(pk["r"]) + 260.0))
	for t: Dictionary in d.tiles:
		if bool(t["core"]):
			continue
		var pos: PackedVector3Array = t["pos"]
		if pos.is_empty():
			continue
		var hit := false
		for r: Rect2 in near:
			if r.has_point(Vector2(pos[0].x, pos[0].z)):
				hit = true
				break
		if not hit:
			continue
		var uv: PackedVector2Array = t["uv2"]
		var nrm: PackedVector3Array = t["nrm"]
		var np := PackedVector3Array()
		var nn := PackedVector3Array()
		var nu := PackedVector2Array()
		var dropped := 0
		for i in range(0, pos.size(), 3):
			if _removed.has(int(uv[i].x + 0.5)):
				dropped += 1
				continue
			np.append_array([pos[i], pos[i + 1], pos[i + 2]])
			nn.append_array([nrm[i], nrm[i + 1], nrm[i + 2]])
			nu.append_array([uv[i], uv[i + 1], uv[i + 2]])
		if dropped > 0:
			t["pos"] = np
			t["nrm"] = nn
			t["uv2"] = nu
			report["tris_dropped"] = int(report["tris_dropped"]) + dropped


func _filter_props() -> void:
	var pr: Variant = d.meta.get("props")
	if not pr is Dictionary:
		return
	# [x, y, z, …] 的几类用 (0, 2)；boards / roof 第 0 项是楼号，位置在 (1, 3)
	for k: String in ["lamps", "trees", "poles", "signals", "hedges", "stripes", "dashes"]:
		if (pr as Dictionary).has(k):
			var keep: Array = []
			for row: Array in pr[k]:
				if not _in_site(float(row[0]), float(row[2])):
					keep.append(row)
			pr[k] = keep
	for k: String in ["boards", "roof"]:
		if (pr as Dictionary).has(k):
			var keep2: Array = []
			for row: Array in pr[k]:
				if not _removed.has(int(row[0])) and not _in_site(float(row[1]), float(row[3])):
					keep2.append(row)
			pr[k] = keep2


# ---------- 4. 地面层 ----------

func _clear_ground() -> void:
	# 分区里：路面覆盖清零（原来的路在这里被我们的路 / 林盖掉），离楼距离先当作都很远，新楼加完再补
	if d.ground_stride != 4:
		return
	for z: Dictionary in Zones.DISTRICTS:
		var r := Zones.site(z)
		for pz in range(int(r.position.y) + half, int(r.end.y) + half):
			for px in range(int(r.position.x) + half, int(r.end.x) + half):
				var o := (pz * d.n + px) * 4
				d.ground[o + 1] = 0
				d.ground[o + 2] = 255


## 新楼周围的「离楼距离」补上；分 parts 份、这次做第 part 份
func _fix_clear(part: int, parts: int) -> void:
	if d.ground_stride != 4:
		return
	var ids: Array = report.get("new_ids", [])
	for bi in range(ids.size() * part / parts, ids.size() * (part + 1) / parts):
		var b: int = ids[bi]
		var x0 := d.b_box[b * 4]
		var z0 := d.b_box[b * 4 + 1]
		var x1 := d.b_box[b * 4 + 2] + 1
		var z1 := d.b_box[b * 4 + 3] + 1
		for pz in range(z0 - 9, z1 + 9):
			for px in range(x0 - 9, x1 + 9):
				if px < 0 or pz < 0 or px >= d.n or pz >= d.n:
					continue
				var dx := maxf(maxf(float(x0 - px) - 0.5, float(px - x1) + 0.5), 0.0)
				var dz := maxf(maxf(float(z0 - pz) - 0.5, float(pz - z1) + 0.5), 0.0)
				var dist := sqrt(dx * dx + dz * dz)
				var o := (pz * d.n + px) * 4 + 2
				d.ground[o] = mini(int(d.ground[o]), mini(255, int(dist * 32.0)))


# ---------- 3. 加楼 ----------

## 加一块碰撞：整米矩形 [x0, x1) × [z0, z1)，顶 = top（世界高）。返回楼号
func _add(x0: int, z0: int, x1: int, z1: int, top: float) -> int:
	var b := d.count
	d.count += 1
	d.b_base.resize(d.count)
	d.b_top.resize(d.count)
	d.b_floor.resize(d.count)
	d.b_style.resize(d.count)
	d.b_col.resize(d.count)
	d.b_core.resize(d.count)
	d.b_seed.resize(d.count)
	d.b_box.resize(d.count * 4)
	d.b_area.resize(d.count)
	var low := INF
	for q: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1), Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5)]:
		low = minf(low, d.height(q.x, q.y))
	var base := low - 0.2
	d.b_base[b] = base
	d.b_top[b] = top
	d.b_floor[b] = 3.6
	d.b_style[b] = 1
	d.b_col[b] = Color(0.9, 0.9, 0.9)
	d.b_core[b] = 0
	d.b_seed[b] = _rng.randi() & 255
	d.b_box[b * 4] = x0 + half
	d.b_box[b * 4 + 1] = z0 + half
	d.b_box[b * 4 + 2] = x1 + half - 1
	d.b_box[b * 4 + 3] = z1 + half - 1
	d.b_area[b] = (x1 - x0) * (z1 - z0)
	for pz in range(z0 + half, z1 + half):
		for px in range(x0 + half, x1 + half):
			d.bid.encode_u16((pz * d.n + px) * 2, b)
	var ids: Array = report.get("new_ids", [])
	ids.append(b)
	report["new_ids"] = ids
	report["added"] = int(report["added"]) + 1
	return b


## 一块小碰撞（摊位 / 柱子 / 树干）：中心 + 宽深 + 高
func _solid(x: float, z: float, w: float, dp: float, h: float) -> void:
	var x0 := roundi(x - w * 0.5)
	var z0 := roundi(z - dp * 0.5)
	_add(x0, z0, x0 + maxi(1, roundi(w)), z0 + maxi(1, roundi(dp)), d.height(x, z) + h)


## 一栋楼的地：faces = 临街面掩码（1 北 / 2 东 / 4 南 / 8 西）
func _lot(out: Array, x0: float, z0: float, x1: float, z1: float, h: float, faces: int) -> void:
	var a := roundi(x0)
	var b := roundi(z0)
	var c := roundi(x1)
	var e := roundi(z1)
	if c - a < 4 or e - b < 4:
		return
	var lo := INF
	var hi := -INF
	for q: Vector2 in [Vector2(a + 0.6, b + 0.6), Vector2(c - 0.6, b + 0.6), Vector2(c - 0.6, e - 0.6), Vector2(a + 0.6, e - 0.6)]:
		var y := d.height(q.x, q.y)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	_add(a, b, c, e, hi + h)
	out.append({"x0": float(a), "z0": float(b), "x1": float(c), "z1": float(e), "y": hi + 0.08, "low": lo - 0.6, "h": h, "faces": faces, "seed": _rng.randi() & 0xffffff})


## 一条边上切地块
func _cuts(a: float, b: float, wmin: float, wmax: float) -> Array:
	var out: Array = [a]
	var cur := a
	while b - cur > wmax:
		cur += _rng.randf_range(wmin, wmax)
		if b - cur < wmin:
			cur = b - wmin
		out.append(cur)
	out.append(b)
	return out


## 一个街块：四边一圈楼、中间留后院；窄的街块两排背靠背。gaps = [[边(1/2/4/8), 世界坐标, 宽]…] 通后院的口子
func _block(out: Array, r: Rect2, dp: float, hmin: float, hmax: float, gaps: Array = [], faces := 15) -> void:
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	var dx := dp
	var dz := dp
	if r.size.x < dp * 2.0 + 10.0:
		dx = r.size.x * 0.5
	if r.size.y < dp * 2.0 + 10.0:
		dz = r.size.y * 0.5
	var ok := func(side: int, p0: float, p1: float) -> bool:
		for g: Array in gaps:
			if int(g[0]) == side and p1 > float(g[1]) - float(g[2]) * 0.5 and p0 < float(g[1]) + float(g[2]) * 0.5:
				return false
		return true
	# 南北两排占满整宽，东西两排补中间
	for side: int in [1, 4]:
		var cs := _cuts(x0, x1, 9.0, 14.0)
		for i in cs.size() - 1:
			var f := side
			if i == 0:
				f |= 8
			if i == cs.size() - 2:
				f |= 2
			if ok.call(side, cs[i], cs[i + 1]):
				_lot(out, cs[i], z0 if side == 1 else z1 - dz, cs[i + 1], z0 + dz if side == 1 else z1, _rng.randf_range(hmin, hmax), f & faces)
	if z1 - z0 - dz * 2.0 < 5.0:
		return
	for side2: int in [8, 2]:
		var cs2 := _cuts(z0 + dz, z1 - dz, 9.0, 14.0)
		for i in cs2.size() - 1:
			if ok.call(side2, cs2[i], cs2[i + 1]):
				_lot(out, x0 if side2 == 8 else x1 - dx, cs2[i], x0 + dx if side2 == 8 else x1, cs2[i + 1], _rng.randf_range(hmin, hmax), side2 & faces)


## 整平：重铺区里的高度 = fn(x, z, 基准高)。基准高 = 四边平均
func _grade(r: Rect2, fn: Callable, follow := false) -> float:
	# follow = 四边插值（Coons 面）：里面平顺地接上四条边，不是压成一个平面
	var eg: Array[PackedFloat32Array] = []
	if follow:
		for side in 4:
			var ln := int(r.size.x if side < 2 else r.size.y) + 1
			var raw := PackedFloat32Array()
			for i in ln:
				var q := Vector2(r.position.x + float(i), r.position.y + 0.5 if side == 0 else r.end.y - 0.5) if side < 2 else Vector2(r.position.x + 0.5 if side == 2 else r.end.x - 0.5, r.position.y + float(i))
				raw.append(d.height(q.x, q.y))
			eg.append(raw)
	var sum := 0.0
	var cnt := 0
	for k in 33:
		var t := float(k) / 32.0
		for q: Vector2 in [Vector2(lerpf(r.position.x, r.end.x, t), r.position.y), Vector2(lerpf(r.position.x, r.end.x, t), r.end.y), Vector2(r.position.x, lerpf(r.position.y, r.end.y, t)), Vector2(r.end.x, lerpf(r.position.y, r.end.y, t))]:
			sum += d.height(q.x, q.y)
			cnt += 1
	var base := sum / float(cnt)
	for pz in range(int(r.position.y) + half, int(r.end.y) + half):
		for px in range(int(r.position.x) + half, int(r.end.x) + half):
			var x := float(px - half) + 0.5
			var z := float(pz - half) + 0.5
			var o := (pz * d.n + px) * 2
			var old := float(d.terr.decode_u16(o)) * 0.01 - 50.0
			var e := minf(minf(x - r.position.x, r.end.x - x), minf(z - r.position.y, r.end.y - z))
			var y: float
			if follow:
				var i := mini(int(x - r.position.x), eg[0].size() - 1)
				var j := mini(int(z - r.position.y), eg[2].size() - 1)
				var u := (x - r.position.x) / r.size.x
				var v := (z - r.position.y) / r.size.y
				var nx := eg[0].size() - 1
				y = lerpf(eg[0][i], eg[1][i], v) + lerpf(eg[2][j], eg[3][j], u) - lerpf(lerpf(eg[0][0], eg[0][nx], u), lerpf(eg[1][0], eg[1][nx], u), v)
			else:
				y = lerpf(old, base, smoothstep(0.0, 16.0, e))
			y += float(fn.call(x, z))
			d.terr.encode_u16(o, clampi(roundi(y * 100.0) + 5000, 0, 65535))
	return base


# ---------- 神宫参道 ----------
# 中轴 x = -720：南口大鸟居 → 20 米宽石板参道（两侧祭典摊位）→ 石板广场 → 台阶 → 石台上的社殿。广场西边池子 + 拱桥，东边神乐舞台。

const SX := -720.0
const TERRACE_H := 2.4
const POND := Vector2(-800.0, -722.0)
const POND_R := Vector2(21.0, 27.0)
const STAGE := Vector2(-640.0, -722.0)
const PAGODA := Vector2(-794.0, -652.0)
const SENBON := Vector2(-646.0, -626.0)      # 千本鸟居：东草坪上一条从南往北的小路，两座之间 SENBON_D 米
const SENBON_D := 3.0
const SENBON_N := 21

static func shrine_h(x: float, z: float) -> float:
	var h := 0.0
	if x > -802.0 and x < -638.0 and z < -760.0 and z > -828.0:
		h = TERRACE_H * smoothstep(0.0, 1.0, clampf((-760.0 - z) / 8.0, 0.0, 1.0))
		if absf(x - SX) > 22.0 and z > -767.0:
			h = 0.0           # 台阶只在中间 44 米，两边是挡土墙
	var q := Vector2((x - POND.x) / POND_R.x, (z - POND.y) / POND_R.y).length()
	if q < 1.0:
		h -= 0.9 * smoothstep(1.0, 0.82, q)
	# 拱桥：东西向跨池子，桥面 5 米宽
	if absf(z - POND.y) < 2.6 and absf(x - POND.x) < POND_R.x + 3.0:
		h = maxf(h, bridge_h(x))
	return h


static func bridge_h(x: float) -> float:
	var t := clampf(absf(x - POND.x) / (POND_R.x + 3.0), 0.0, 1.0)
	return 2.2 * (1.0 - t * t)


func _shrine(z: Dictionary) -> void:
	_rng.seed = 1101
	var r := Zones.site(z)
	var base := _grade(r, shrine_h)
	# 社殿 + 两翼回廊
	var ty := base + TERRACE_H
	_add(-744, -823, -696, -799, ty + 18.0)
	for s: float in [-1.0, 1.0]:
		_solid(SX + s * 52.0, -814.0, 50.0, 6.0, 5.6)
		_solid(SX + s * 10.0, -616.0, 2.0, 2.0, 18.0)          # 大鸟居的柱
	_solid(STAGE.x, STAGE.y, 16.0, 14.0, 1.2)                      # 神乐舞台的台子（站得上去）
	var stalls: Array = []
	for s: float in [-1.0, 1.0]:
		for k in 6:
			var p := Vector2(SX + s * 20.0, -630.0 - float(k) * 10.0)
			stalls.append([p, s, k])
			_solid(p.x, p.y, 3.0, 4.0, 3.2)
	_solid(PAGODA.x, PAGODA.y, 11.0, 11.0, 24.0)                    # 三重塔
	for k in SENBON_N:                                              # 千本鸟居的柱子
		for s: float in [-1.0, 1.0]:
			_solid(SENBON.x + s * 2.5, SENBON.y - float(k) * SENBON_D, 1.0, 1.0, 5.0)
	# 树：只在边角，离参道 / 广场的打斗区都有距离；[位置, 种类（0 樱 1 银杏 2 松）, 大小]
	var trees: Array = [[Vector2(-752.0, -616.0), 0, 1.15], [Vector2(-688.0, -616.0), 0, 1.15], [Vector2(-816.0, -622.0), 0, 1.0], [Vector2(-624.0, -622.0), 0, 1.0],
			[Vector2(-826.0, -690.0), 0, 1.25], [Vector2(-826.0, -756.0), 2, 1.0], [Vector2(-614.0, -686.0), 0, 1.1], [Vector2(-614.0, -760.0), 2, 1.0],
			[Vector2(-817.0, -806.0), 1, 1.2], [Vector2(-623.0, -806.0), 1, 1.2], [Vector2(-778.0, -752.0), 0, 0.9]]
	for t: Array in trees:
		_solid((t[0] as Vector2).x, (t[0] as Vector2).y, 1.0, 1.0, 4.0)
	# 玉垣：南、东、西三面矮墙，中间留口子
	var walls: Array = []
	for w: Array in [[-830, -609, -760, -608], [-680, -609, -610, -608], [-832, -826, -831, -770], [-832, -744, -831, -664], [-832, -640, -831, -609], [-609, -826, -608, -770], [-609, -744, -608, -664], [-609, -640, -608, -609]]:
		_add(w[0], w[1], w[2], w[3], maxf(d.height(w[0] + 0.5, w[1] + 0.5), d.height(w[2] - 0.5, w[3] - 0.5)) + 1.5)
		walls.append(w)
	(report["districts"] as Dictionary)["shrine"] = {"base": base, "hall": Vector3(SX, ty, -811.0), "stalls": stalls, "trees": trees, "walls": walls}


# ---------- 竹下通 ----------
# 南口拱门 → 16 米主街 → 中央广场（136 × 52）→ 正对主街的扭蛋塔 → 塔两侧两条街通到北边的林荫大道。两侧各一条 8 米小巷，街块里有后院。

const TX := 720.0
const GACHA := Vector2(720.0, -644.0)

func _takeshita(z: Dictionary) -> void:
	_rng.seed = 2202
	var r := Zones.site(z)
	var base := _grade(r, func(_x: float, _z: float) -> float: return 0.0, true)
	var lots: Array = []
	for s: float in [-1.0, 1.0]:
		var bx := func(a: float, b: float, za: float, zb: float) -> Rect2:
			var p := TX + s * a
			var q := TX + s * b
			return Rect2(minf(p, q), za, absf(q - p), zb - za)
		var lane := 2 if s < 0.0 else 8              # 朝主街的那一边
		var alley := 8 if s < 0.0 else 2
		_block(lots, bx.call(8.0, 68.0, -580.0, -498.0), 15.0, 8.5, 14.5, [[lane, -536.0, 6.0], [alley, -548.0, 6.0]])
		_block(lots, bx.call(76.0, 110.0, -598.0, -498.0), 15.0, 8.0, 13.0, [])
		_block(lots, bx.call(27.0, 68.0, -688.0, -632.0), 14.0, 9.0, 15.0, [[alley, -660.0, 8.0]])
		_block(lots, bx.call(76.0, 110.0, -688.0, -614.0), 15.0, 8.0, 13.0, [])
	_block(lots, Rect2(707.0, -690.0, 26.0, 34.0), 13.0, 10.0, 15.0)
	_solid(GACHA.x, GACHA.y, 12.0, 12.0, 20.0)
	# 拱门柱、广场上两间小亭子、树池、长街上的摊位
	for s: float in [-1.0, 1.0]:
		_solid(TX + s * 9.0, -496.0 - 2.0, 1.0, 1.0, 9.0)
	var kiosks: Array = [[Vector2(678.0, -606.0), 0], [Vector2(762.0, -606.0), 1]]
	for k: Array in kiosks:
		_solid((k[0] as Vector2).x, (k[0] as Vector2).y, 10.0, 8.0, 5.0)
	var trees: Array = [[Vector2(700.0, -624.0), 0, 0.8], [Vector2(740.0, -624.0), 0, 0.8], [Vector2(660.0, -590.0), 0, 0.8], [Vector2(780.0, -590.0), 0, 0.8],
			[Vector2(628.0, -699.0), 1, 0.9], [Vector2(672.0, -699.0), 1, 0.9], [Vector2(768.0, -699.0), 1, 0.9], [Vector2(812.0, -699.0), 1, 0.9]]
	for t: Array in trees:
		_solid((t[0] as Vector2).x, (t[0] as Vector2).y, 1.0, 1.0, 4.0)
	(report["districts"] as Dictionary)["takeshita"] = {"base": base, "lots": lots, "kiosks": kiosks, "trees": trees, "main_x": TX, "main_w": 16.0, "count": lots.size()}


# ---------- 道玄坂 ----------
# 主路 z = 600、宽 18 米，从东（坡脚）往西升 11 米，坡顶 52 × 60 的广场正中是圆筒屏幕塔（一路都看得见）。西头和南北两侧是石挡土墙。

const DZ := 600.0
const HILL_H := 11.0
const DRUM := Vector2(-806.0, 600.0)
const DRUM_R := 10.0

static func hill_h(x: float, _z: float) -> float:
	return HILL_H * smoothstep(0.0, 1.0, clampf((-614.0 - x) / 130.0, 0.0, 1.0))


func _dogenzaka(z: Dictionary) -> void:
	_rng.seed = 3303
	var r := Zones.site(z)
	var base := _grade(r, hill_h, true)
	# 三面挡土墙：一米厚，顶比坡面高 1.1 米（人不会从坡上直接走下悬崖，也不能从下面走上来）
	var wx := -832
	while wx < -624:
		_add(wx, 496, wx + 8, 497, maxf(d.height(wx + 0.5, 499.0), d.height(wx + 7.5, 499.0)) + 1.1)
		_add(wx, 703, wx + 8, 704, maxf(d.height(wx + 0.5, 701.0), d.height(wx + 7.5, 701.0)) + 1.1)
		wx += 8
	var wz := 497
	while wz < 703:
		_add(-832, wz, -831, mini(wz + 8, 703), d.height(-829.0, float(wz) + 3.0) + 1.1)
		wz += 8
	var lots: Array = []
	var n_rows := [[498.0, 540.0], [548.0, 591.0], [609.0, 652.0], [660.0, 702.0]]
	for i in 4:
		var za: float = n_rows[i][0]
		var zb: float = n_rows[i][1]
		var tall := 22.0 if i == 1 or i == 2 else 17.0
		# 坡脚街块：南边主路这块只盖一半，另一半是露天停车场
		if i == 2:
			_block(lots, Rect2(-664.0, za, 22.0, zb - za), 14.0, 12.0, tall)
		else:
			_block(lots, Rect2(-664.0, za, 52.0, zb - za), 14.0, 12.0, tall, [[8, (za + zb) * 0.5, 7.0]])
		# 半坡街块：北边主路这块是 Live House + 门前小广场
		if i != 1:
			_block(lots, Rect2(-736.0, za, 64.0, zb - za), 14.0, 13.0, tall + 3.0, [[2, (za + zb) * 0.5, 7.0]])
		# 坡顶
		if i == 0:
			_block(lots, Rect2(-828.0, za, 84.0, zb - za), 14.0, 12.0, 18.0, [[2, (za + zb) * 0.5, 7.0]])
		elif i == 3:
			_block(lots, Rect2(-828.0, za, 84.0, zb - za), 14.0, 12.0, 18.0, [[2, (za + zb) * 0.5, 7.0]])
		elif i == 1:
			_block(lots, Rect2(-828.0, za, 84.0, 22.0), 22.0, 14.0, 22.0)
		else:
			_block(lots, Rect2(-828.0, zb - 22.0, 84.0, 22.0), 22.0, 14.0, 22.0)
	# Live House：一整栋，正面朝东对着小广场、南面朝主路
	var live := Rect2(-736.0, 556.0, 28.0, 35.0)
	_lot([], live.position.x, live.position.y, live.end.x, live.end.y, 17.0, 6)
	# 圆筒塔：按圆写楼号
	var db := _add(int(DRUM.x - DRUM_R), int(DRUM.y - DRUM_R), int(DRUM.x + DRUM_R), int(DRUM.y + DRUM_R), base + HILL_H + 40.0)
	for pz in range(int(DRUM.y - DRUM_R) + half, int(DRUM.y + DRUM_R) + half):
		for px in range(int(DRUM.x - DRUM_R) + half, int(DRUM.x + DRUM_R) + half):
			if Vector2(float(px - half) + 0.5, float(pz - half) + 0.5).distance_to(DRUM) > DRUM_R:
				d.bid.encode_u16((pz * d.n + px) * 2, 0)
	var cars: Array = []
	for k in 8:
		var p := Vector2(-637.0 + float(k % 4) * 6.4, 618.0 if k < 4 else 640.0)
		if k == 2 or k == 5:
			continue
		cars.append([p, k])
		_solid(p.x, p.y, 2.0, 4.0, 1.5)
	var trees: Array = [[Vector2(-752.0, 574.0), 0, 0.9], [Vector2(-752.0, 626.0), 0, 0.9], [Vector2(-780.0, 574.0), 0, 0.9], [Vector2(-780.0, 626.0), 0, 0.9]]
	for t: Array in trees:
		_solid((t[0] as Vector2).x, (t[0] as Vector2).y, 1.0, 1.0, 4.0)
	(report["districts"] as Dictionary)["dogenzaka"] = {"base": base, "lots": lots, "live": live, "cars": cars, "trees": trees, "drum_id": db, "main_z": DZ, "main_w": 18.0, "count": lots.size()}
