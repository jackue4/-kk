extends RefCounted
## 涩谷海岸（CO-01）· 数据：读 content/map_shibuya/data/coast.bin（CST1，_tasks/city_coast/bake_coast.py 烘的）。
## 城市方块（±960 米）外面的地形高、隧道的盖子、桥 / 站台 / 房子这些实心盒、公路和列车的路线、要画的网格都在这一个文件里，按块读、用完就放。
## 规则（碰撞 / 高度）只看这里，画面分档不影响它。列车这种会动的实心物体登记在 dyn 里。故意不写 class_name。

const PACK := "map_shibuya"
const FILE := "data/coast.bin"
const Harbor := preload("res://scripts/city_harbor/hb_data.gd")
var harbor: Harbor
var concourse: Harbor
var plaza: Harbor
var fair: Harbor

var head := {}
var sea := 2.0
var city := 960.0
var limit := 2010.0
var n := 2049
var cell := 2.0
var half := 2048.0
var load_ms := 0.0
## 会动的实心盒（列车车厢）：每个 = [中心 x, z, 长边方向 x, z, 半长, 半宽, 中间的顶, 中间的底, 坡度（沿长边每米升多少）]；co_train 每个物理帧改
var dyn: Array[PackedFloat32Array] = []:
	set(v):
		# 整张换掉的（自检里清空列车）没有分段，当成一段全图范围的来查，co_train 下次采样会重排
		dyn = v
		dyn_rect = [Vector4(-INF, -INF, INF, INF)]
		dyn_at = PackedInt32Array([0, v.size()])
		dyn_old = PackedByteArray([0])
		dyn_fill = Callable()
## PF-182 列车粗筛，和 dyn 一起由 co_train 写。每列一个水平外接矩形 (x0, z0, x1, z1)，点在矩形外就整列跳过，结果和逐盒比相同。
## dyn_at = 每列的盒子从 dyn 第几个开始，末尾多一个总数。dyn_old = 矩形已是新的、盒子还没算，查到这一列才叫 dyn_fill 补上，直接读 dyn 前要先 dyn_ready
var dyn_rect: Array[Vector4] = []
var dyn_at := PackedInt32Array([0])
var dyn_old := PackedByteArray()
var dyn_fill := Callable()
var dyn_pose := false              # 有车模跟着碰撞车摆位：每次采样都要全部车厢的位姿

var _f: FileAccess
var _base := 0
var _blocks := {}
var _h := PackedByteArray()
var _tun: Array = []               # [i0, j0, w, h, 字节]
var _s := PackedFloat32Array()     # 实心盒，每个 9 个数：x z ux uz 半长 半宽 头顶高 尾顶高 底
var _cs := PackedInt32Array()
var _ci := PackedInt32Array()
var _cn := 260


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--city-coast=off")


func open(path: String) -> bool:
	var t0 := Time.get_ticks_usec()
	_f = FileAccess.open(path, FileAccess.READ)
	if _f == null or _f.get_buffer(4).get_string_from_ascii() != "CST1":
		push_error("[city-coast] coast.bin 缺失或版本不对：" + path)
		return false
	var ln := _f.get_32()
	var parsed: Variant = JSON.parse_string(_f.get_buffer(ln).get_string_from_utf8())
	if not parsed is Dictionary:
		push_error("[city-coast] coast.bin 的头读不出来")
		return false
	head = parsed
	_base = 8 + ln
	for b: Array in head["blocks"]:
		_blocks[str(b[0])] = b
	sea = float(head["sea"])
	city = float(head["city"])
	limit = float(head["limit"])
	n = int(head["n"])
	cell = float(head["cell"])
	half = float(head["half"])
	_cn = int(head["cells"])
	_h = block("height")
	for i in (head["tunnels"] as Array).size():
		var t: Array = head["tunnels"][i]
		_tun.append([int(t[0]), int(t[1]), int(t[2]), int(t[3]), block("tun%d" % i)])
	_s = block("solids").to_float32_array()
	_cs = block("cell_start").to_int32_array()
	_ci = block("cell_idx").to_int32_array()
	load_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return _h.size() == n * n * 2 and _cs.size() == _cn * _cn + 1


func has_block(nm: String) -> bool:
	return _blocks.has(nm)


func block(nm: String) -> PackedByteArray:
	var b: Array = _blocks.get(nm, [])
	if b.is_empty() or _f == null:
		return PackedByteArray()
	_f.seek(_base + int(b[1]))
	return _f.get_buffer(int(b[2])).decompress(int(b[3]), FileAccess.COMPRESSION_GZIP)


func close() -> void:
	_f = null


func outside(x: float, z: float) -> bool:
	return x > city or x < -city or z > city or z < -city


# ---------- 高度 ----------

## 地形 / 海床的真实高度（双线性）
func bed(x: float, z: float) -> float:
	if harbor != null and z >= harbor.surface.position.y and harbor.contains(x, z):
		var y: float = harbor.ground(x, z)
		if y > 0.0:
			return y
	var fx := clampf((x + half) / cell, 0.0, float(n - 1) - 0.001)
	var fz := clampf((z + half) / cell, 0.0, float(n - 1) - 0.001)
	var i := int(fx)
	var j := int(fz)
	var ax := fx - float(i)
	var az := fz - float(j)
	var k := (j * n + i) * 2
	var m := k + n * 2
	return (lerpf(lerpf(float(_h.decode_u16(k)), float(_h.decode_u16(k + 2)), ax), lerpf(float(_h.decode_u16(m)), float(_h.decode_u16(m + 2)), ax), az) - 2000.0) * 0.01


## 能站的地面高：海里踩着水面（水没过脚踝），不会沉下去
func height(x: float, z: float) -> float:
	return maxf(bed(x, z), sea - 0.22)


func in_water(x: float, z: float) -> bool:
	return outside(x, z) and bed(x, z) < sea - 0.1


## 隧道上面的山体：(顶, 底)；不在隧道上 = (-1e9, 1e9)
func _lid(x: float, z: float) -> Vector2:
	var fx := (x + half) / cell
	var fz := (z + half) / cell
	for t: Array in _tun:
		var i := int(floor(fx)) - int(t[0])
		var j := int(floor(fz)) - int(t[1])
		var w := int(t[2])
		if i < 0 or j < 0 or i >= w - 1 or j >= int(t[3]) - 1:
			continue
		var b: PackedByteArray = t[4]
		var ax := fx - floorf(fx)
		var az := fz - floorf(fz)
		var top := 0.0
		var bot := 0.0
		var wt := 0.0
		for q in 4:
			var o := ((j + (q >> 1)) * w + i + (q & 1)) * 4
			var v := b.decode_u16(o)
			if v == 0:
				continue
			var k := (ax if q & 1 else 1.0 - ax) * (az if q >> 1 else 1.0 - az) + 1e-4
			top += float(v) * k
			bot += float(b.decode_u16(o + 2)) * k
			wt += k
		if wt < 0.45:
			continue
		return Vector2(top / wt * 0.01 - 20.0, bot / wt * 0.01 - 20.0)
	return Vector2(-1.0e9, 1.0e9)


# ---------- 实心盒 ----------

func _cell_of(x: float, z: float) -> int:
	var i := int(floor((x + 2080.0) / 16.0))
	var j := int(floor((z + 2080.0) / 16.0))
	if i < 0 or j < 0 or i >= _cn or j >= _cn:
		return -1
	return j * _cn + i


## 底面低于 below 的实心段里最高那段的顶（没有 = -1e9）
func solid_h(x: float, z: float, below: float) -> float:
	var best := -1.0e9
	if harbor != null and z >= harbor.z0:
		best = harbor.solid_h(x, z, below)
	elif concourse != null and z >= -24. and z <= 32. and x >= 40. and x <= 96.:
		best = concourse.solid_h(x,z,below)
	# 东湾引桥让海岸索引向北伸至 z=232，和老城南半部的花园索引有交集。
	if plaza != null and absf(x)<956. and absf(z)<956.:
		best = maxf(best,plaza.solid_h(x,z,below))
	if x > 1340. and fair != null and z > -650. and z < 250.:
		best = maxf(best,fair.solid_h(x,z,below))
	var c := _cell_of(x, z)
	if c >= 0:
		for q in range(_cs[c], _cs[c + 1]):
			var o := _ci[q] * 9
			if _s[o + 8] >= below:
				continue
			var dx := x - _s[o]
			var dz := z - _s[o + 1]
			var u := dx * _s[o + 2] + dz * _s[o + 3]
			var hl := _s[o + 4]
			if absf(u) > hl or absf(dz * _s[o + 2] - dx * _s[o + 3]) > _s[o + 5]:
				continue
			best = maxf(best, lerpf(_s[o + 6], _s[o + 7], u / hl * 0.5 + 0.5))
	if outside(x, z):
		var l := _lid(x, z)
		if l.y < below:
			best = maxf(best, l.x)
	for k in dyn_rect.size():
		var a := dyn_rect[k]
		if x < a.x or x > a.z or z < a.y or z > a.w:
			continue
		if dyn_old[k]:
			dyn_ready(k)
		for i in range(dyn_at[k], dyn_at[k + 1]):
			var d := dyn[i]
			if d[7] - 1.2 < below and _in_dyn(d, x, z):
				var r := ((x - d[0]) * d[2] + (z - d[1]) * d[3]) * d[8]
				if d[7] + r < below:
					best = maxf(best, d[6] + r)
	return best


## above 以上第一块实心的底（没有 = 1e9）
func solid_ceil(x: float, z: float, above: float) -> float:
	var best := 1.0e9
	if harbor != null and z >= harbor.z0:
		best = harbor.solid_ceil(x, z, above)
	elif concourse != null and z >= -24. and z <= 32. and x >= 40. and x <= 96.:
		best = concourse.solid_ceil(x,z,above)
	if plaza != null and absf(x)<956. and absf(z)<956.:
		best = minf(best,plaza.solid_ceil(x,z,above))
	if x > 1340. and fair != null and z > -650. and z < 250.:
		best = minf(best,fair.solid_ceil(x,z,above))
	var c := _cell_of(x, z)
	if c >= 0:
		for q in range(_cs[c], _cs[c + 1]):
			var o := _ci[q] * 9
			if _s[o + 8] < above or _s[o + 8] >= best:
				continue
			var dx := x - _s[o]
			var dz := z - _s[o + 1]
			if absf(dx * _s[o + 2] + dz * _s[o + 3]) <= _s[o + 4] and absf(dz * _s[o + 2] - dx * _s[o + 3]) <= _s[o + 5]:
				best = _s[o + 8]
	if outside(x, z):
		var l := _lid(x, z)
		if l.y >= above:
			best = minf(best, l.y)
	for k in dyn_rect.size():
		var a := dyn_rect[k]
		if x < a.x or x > a.z or z < a.y or z > a.w:
			continue
		if dyn_old[k]:
			dyn_ready(k)
		for i in range(dyn_at[k], dyn_at[k + 1]):
			var d := dyn[i]
			if d[7] + 1.2 >= above and _in_dyn(d, x, z):
				var r := d[7] + ((x - d[0]) * d[2] + (z - d[1]) * d[3]) * d[8]
				if r >= above and r < best:
					best = r
	return best


func solid_box_at(p: Vector3) -> bool:
	if p.x > 1340. and fair != null and p.z > -650. and p.z < 250. and fair.solid_box_at(p):
		return true
	if plaza != null and absf(p.x)<956. and absf(p.z)<956. and plaza.solid_box_at(p):
		return true
	if concourse != null and p.z>=-24. and p.z<=32. and p.x>=40. and p.x<=96. and concourse.solid_box_at(p):
		return true
	if harbor != null and p.z >= harbor.z0 and harbor.solid_box_at(p):
		return true
	var c := _cell_of(p.x, p.z)
	if c >= 0:
		for q in range(_cs[c], _cs[c + 1]):
			var o := _ci[q] * 9
			if p.y < _s[o + 8]:
				continue
			var dx := p.x - _s[o]
			var dz := p.z - _s[o + 1]
			var u := dx * _s[o + 2] + dz * _s[o + 3]
			var hl := _s[o + 4]
			if absf(u) <= hl and absf(dz * _s[o + 2] - dx * _s[o + 3]) <= _s[o + 5] and p.y <= lerpf(_s[o + 6], _s[o + 7], u / hl * 0.5 + 0.5):
				return true
	if outside(p.x, p.z):
		var l := _lid(p.x, p.z)
		if p.y >= l.y and p.y <= l.x:
			return true
	for k in dyn_rect.size():
		var a := dyn_rect[k]
		if p.x < a.x or p.x > a.z or p.z < a.y or p.z > a.w:
			continue
		if dyn_old[k]:
			dyn_ready(k)
		for i in range(dyn_at[k], dyn_at[k + 1]):
			var d := dyn[i]
			if _in_dyn(d, p.x, p.z):
				var r := ((p.x - d[0]) * d[2] + (p.z - d[1]) * d[3]) * d[8]
				if p.y >= d[7] + r and p.y <= d[6] + r:
					return true
	return false


## 附近有没有实心盒（走路贴缓坡用，粗查）
func solid_any(x: float, z: float) -> bool:
	if x > 1340. and fair != null and z > -650. and z < 250. and fair.solid_any(x,z):
		return true
	if plaza != null and absf(x)<956. and absf(z)<956. and plaza.solid_any(x,z):
		return true
	if concourse != null and z>=-24. and z<=32. and x>=40. and x<=96. and concourse.solid_any(x,z):
		return true
	if harbor != null and z >= harbor.z0 and harbor.solid_any(x, z):
		return true
	var c := _cell_of(x, z)
	if c >= 0 and _cs[c + 1] > _cs[c]:
		return true
	for k in dyn_rect.size():
		var a := dyn_rect[k]
		if x < a.x - 12.0 or x > a.z + 12.0 or z < a.y - 12.0 or z > a.w + 12.0:
			continue
		if dyn_old[k]:
			dyn_ready(k)
		for i in range(dyn_at[k], dyn_at[k + 1]):
			var d := dyn[i]
			if absf(x - d[0]) < 12.0 and absf(z - d[1]) < 12.0:
				return true
	return false


## PF-182：只问不会动的东西，给按格记一次、一直用的表（city_world.gd 的 sky_cap）。车一直在开，不能记
func still_any(x: float, z: float) -> bool:
	if x > 1340. and fair != null and z > -650. and z < 250. and fair.solid_any(x,z):
		return true
	if plaza != null and absf(x)<956. and absf(z)<956. and plaza.solid_any(x,z):
		return true
	if concourse != null and z>=-24. and z<=32. and x>=40. and x<=96. and concourse.solid_any(x,z):
		return true
	if harbor != null and z >= harbor.z0 and harbor.solid_any(x, z):
		return true
	var c := _cell_of(x, z)
	return c >= 0 and _cs[c + 1] > _cs[c]


## 第 k 段的盒子要用了：还没算就现在算
func dyn_ready(k: int) -> void:
	dyn_old[k] = 0
	if dyn_fill.is_valid():
		dyn_fill.call(k)


## 这块水平范围里有没有列车（按外接矩形，宁多勿漏）。镜头复用上一帧的遮挡结果前要问
func dyn_over(x0: float, z0: float, x1: float, z1: float) -> bool:
	for a: Vector4 in dyn_rect:
		if x1 >= a.x and x0 <= a.z and z1 >= a.y and z0 <= a.w:
			return true
	return false


static func _in_dyn(d: PackedFloat32Array, x: float, z: float) -> bool:
	var dx := x - d[0]
	var dz := z - d[1]
	return absf(dx * d[2] + dz * d[3]) <= d[4] and absf(dz * d[2] - dx * d[3]) <= d[5]


# ---------- 路线（给列车、街车、以后的载具系统用）----------

## 一条线的点（世界坐标，依次相连）：sky.<段> 列车、road.<路名> 公路中心线、loop 外圈环线
func path(nm: String) -> PackedVector3Array:
	return block(nm).to_vector3_array()


## 公路表：名字 → {w 宽, len 长, min_r 最小弯道半径, max_grade 最大坡度, tunnels}
func roads() -> Dictionary:
	return head.get("roads", {})
