extends RefCounted
## NY-01 纽约曼哈顿中城关卡的烘焙数据（_tasks/nyc/bake.py 出的 content/map_nyc/data/）+ 实心盒子的查询。
## 坐标：**按曼哈顿街网转正**（x = 沿横街往东、z = 沿大道往下城，-z 是上城不是真北），原点 = 1 公里核心区中心，y = 海拔米。
## 高度：核心区 1 米格（u16）→ 外圈 4 米格（u16，整张数据的外接框，数据外是模糊过的衬底），都双线性；u16 = (海拔 + h_off) × 100。海面 = sea。
## 实心盒子：楼的屋顶矩形 / 设备间 / 水塔 / 尖顶 / 车，全是轴对齐盒子（x0 z0 x1 z1 y0 y1），16 米哈希格（偏移表 + 编号表）烘焙时就排好。
## 故意不写 class_name：用 preload 引用。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
# 同包对照保留旧解压路径，普通进图按高度层和盒子列分别读取，避免重复扩容。
const NyStream := preload("res://scripts/nyc/ny_stream.gd")
const PACK := "map_nyc"

# 总开关与单项对照需共用PF-113a 的取值。
var baseline := PerfFlags.baseline("PF-113a")
var meta: Dictionary = {}
var sea := 0.0
var h_off := 20.0
# 核心区
var c_x0 := -512.0
var c_z0 := -512.0
var c_n := 1025
var c_h := PackedByteArray()
# 外圈
var f_x0 := 0.0
var f_z0 := 0.0
var f_nx := 1171
var f_nz := 1171
var f_res := 4.0
var f_h := PackedByteArray()
# 整张数据（图像像素坐标）：p = O + x·S + z·D，在 [EDGE, N - EDGE] 里才能去
var _o := Vector2.ZERO
var _s := Vector2.RIGHT
var _d := Vector2.DOWN
var _n := 3456.0
var lo := Vector2.ZERO           # 外接框（只给镜头 / 统计用）
var hi := Vector2.ZERO
var load_ms := 0.0
# 实心盒子
var bxd := PackedFloat32Array()  # 每个 6 个数
var _hoff := PackedInt32Array()
var _hids := PackedInt32Array()
var _hx := 0
var _hz := 0
var _hx0 := 0.0
var _hz0 := 0.0
var _hc := 16.0
var bpart := PackedInt32Array()  # 每个盒子：>0 能拆的楼体（DK 部件号，打过的列由 DK 管）/ <0 -DK 楼号（楼顶的东西，楼塌了跟着没）/ 0 独立（车、不能拆的楼）


# 下载后的文件各有独立缓存路径，不能从元数据目录推导其他文件的位置。
static func file_path(path: String) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var content := tree.root.get_node_or_null("Content") if tree != null else null
	return str(content.call("file_path", PACK, "data/" + path)) if content != null else ""


func load_all() -> bool:
	var t0 := Time.get_ticks_usec()
	var path := file_path("meta.json")
	var parsed: Variant = null if path.is_empty() else JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get("core") is Dictionary or not parsed.get("far") is Dictionary or not parsed.get("frame") is Dictionary:
		push_error("[nyc] meta.json 读不到")
		return false
	meta = parsed
	sea = float(meta.get("sea", 0.0))
	h_off = float(meta.get("h_off", 20.0))
	var core: Dictionary = meta["core"]
	c_x0 = float(core["x0"])
	c_z0 = float(core["z0"])
	c_n = int(core["size"]) + 1
	var far: Dictionary = meta["far"]
	f_res = float(far["res"])
	f_nx = int(far["nx"])
	f_nz = int(far["nz"])
	f_x0 = float(far["x0"])
	f_z0 = float(far["z0"])
	lo = Vector2(f_x0, f_z0)
	hi = lo + Vector2(float(far["w"]), float(far["h"]))
	var fm: Dictionary = meta["frame"]
	_o = Vector2(float(fm["O"][0]), float(fm["O"][1]))
	_s = Vector2(float(fm["S"][0]), float(fm["S"][1]))
	_d = Vector2(float(fm["D"][0]), float(fm["D"][1]))
	_n = float(fm["N"])
	c_h = layer("core_h.bin.gz", c_n * c_n * 2)
	f_h = layer("far_h.bin.gz", f_nx * f_nz * 2)
	if c_h.size() != c_n * c_n * 2 or f_h.size() != f_nx * f_nz * 2:
		push_error("[nyc] 高度数据大小不对 %d / %d" % [c_h.size(), f_h.size()])
		return false
	# 盒子流在读取部件编号前关闭，跨文件只保留碰撞查询所需的最终数组。
	var old_boxes := _gz("boxes.bin.gz") if baseline else PackedByteArray()
	var nb := _baseline_boxes(old_boxes) if baseline else _read_boxes()
	if nb <= 0:
		push_error("[nyc] 实心盒子数据不完整")
		return false
	if not file_path("box_part.bin.gz").is_empty():
		bpart = layer("box_part.bin.gz", nb * 4).to_int32_array()
		if bpart.size() != nb:
			push_error("[nyc] box_part 个数对不上 %d / %d" % [bpart.size(), nb])
			bpart = PackedInt32Array()
	load_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return true


func _read_boxes() -> int:
	var stream := NyStream.new()
	if not stream.open(file_path("boxes.bin.gz"), 2097152):
		return 0
	var header := stream.read(24)
	if header.is_empty():
		stream.close()
		return 0
	var nb := header.decode_u32(0)
	_hx = header.decode_u32(4)
	_hz = header.decode_u32(8)
	_hx0 = header.decode_float(12)
	_hz0 = header.decode_float(16)
	_hc = header.decode_float(20)
	bxd = stream.read(nb * 24).to_float32_array()
	_hoff = stream.read((_hx * _hz + 1) * 4).to_int32_array()
	_hids = stream.read(stream.remaining).to_int32_array()
	stream.close()
	return 0 if stream.failed or _hoff[-1] != _hids.size() else nb


func _baseline_boxes(b: PackedByteArray) -> int:
	if b.size() < 24:
		push_error("[nyc] 实心盒子数据读不到")
		return 0
	var nb := b.decode_u32(0)
	_hx = b.decode_u32(4)
	_hz = b.decode_u32(8)
	_hx0 = b.decode_float(12)
	_hz0 = b.decode_float(16)
	_hc = b.decode_float(20)
	var o := 24
	bxd = b.slice(o, o + nb * 24).to_float32_array()
	o += nb * 24
	_hoff = b.slice(o, o + (_hx * _hz + 1) * 4).to_int32_array()
	o += (_hx * _hz + 1) * 4
	_hids = b.slice(o).to_int32_array()
	return nb


# 高度和地类每文件正好一层，直接解到已知尺寸的最终数组，免去动态解压的扩容和收尾拷贝。
func layer(path: String, size: int) -> PackedByteArray:
	if baseline:
		return _gz(path)
	var compressed := FileAccess.get_file_as_bytes(file_path(path))
	if compressed.size() < 18 or compressed.decode_u32(compressed.size() - 4) != size:
		return PackedByteArray()
	return compressed.decompress(size, FileAccess.COMPRESSION_GZIP)


func _gz(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(file_path(path)).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)


# ---------- 地形 ----------

## 地形本身（不含水面），双线性
func terrain(x: float, z: float) -> float:
	var u := x - c_x0
	var v := z - c_z0
	if u >= 0.0 and v >= 0.0 and u < float(c_n - 1) and v < float(c_n - 1):
		return _bil16(c_h, c_n, u, v)
	u = clampf((x - f_x0) / f_res, 0.0, float(f_nx) - 1.001)
	v = clampf((z - f_z0) / f_res, 0.0, float(f_nz) - 1.001)
	return _bil16(f_h, f_nx, u, v)


## 人脚下的「地」：地形和水面取高的（站在河面上）
func height(x: float, z: float) -> float:
	return maxf(terrain(x, z), sea)


func _bil16(a: PackedByteArray, nx: int, u: float, v: float) -> float:
	var i := int(u)
	var j := int(v)
	var fu := u - float(i)
	var fv := v - float(j)
	var k := (j * nx + i) * 2
	var r := nx * 2
	var h00 := float(a.decode_u16(k))
	var h10 := float(a.decode_u16(k + 2))
	var h01 := float(a.decode_u16(k + r))
	var h11 := float(a.decode_u16(k + r + 2))
	return lerpf(lerpf(h00, h10, fu), lerpf(h01, h11, fu), fv) * 0.01 - h_off


func in_core(x: float, z: float) -> bool:
	return x >= c_x0 and z >= c_z0 and x < c_x0 + float(c_n - 1) and z < c_z0 + float(c_n - 1)


## 0 核心区、1 外圈（数据里）、2 数据外（衬底）
func tier(x: float, z: float) -> int:
	if in_core(x, z):
		return 0
	return 1 if in_data(x, z, 0.0) else 2


## 关卡坐标 → 数据图像像素坐标
func to_px(x: float, z: float) -> Vector2:
	return _o + _s * x + _d * z


func from_px(p: Vector2) -> Vector2:
	var d := p - _o
	return Vector2(d.dot(_s), d.dot(_d))


func in_data(x: float, z: float, edge: float) -> bool:
	var p := to_px(x, z)
	return p.x >= edge and p.y >= edge and p.x <= _n - edge and p.y <= _n - edge


## 夹回数据范围（数据是个转了 28° 的方块：在图像坐标里夹）
func clamp_in(x: float, z: float, edge: float) -> Vector2:
	var p := to_px(x, z)
	var q := Vector2(clampf(p.x, edge, _n - edge), clampf(p.y, edge, _n - edge))
	if q == p:
		return Vector2(x, z)
	return from_px(q)


# ---------- 实心盒子 ----------

func box_count() -> int:
	return bxd.size() / 6


func _cell(x: float, z: float) -> int:
	var gi := floori((x - _hx0) / _hc)
	var gj := floori((z - _hz0) / _hc)
	if gi < 0 or gj < 0 or gi >= _hx or gj >= _hz:
		return -1
	return gj * _hx + gi


## (x, z) 处底面低于 below 的实心盒子里最高的顶（同 city_world.solid_h / sf_data.solid_h）；没有返回 -INF
func solid_h(x: float, z: float, below := 1.0e9) -> float:
	var c := _cell(x, z)
	if c < 0:
		return -INF
	var best := -INF
	for k in range(_hoff[c], _hoff[c + 1]):
		var o := _hids[k] * 6
		if bxd[o + 4] >= below:
			continue
		if x < bxd[o] or x > bxd[o + 2] or z < bxd[o + 1] or z > bxd[o + 3]:
			continue
		best = maxf(best, bxd[o + 5])
	return best


## (x, z) 处底面不低于 y 的最低实心底（头顶的天花板：水塔底下、广告屏没有碰撞）；没有返回 INF
func solid_ceil(x: float, z: float, y: float) -> float:
	var c := _cell(x, z)
	if c < 0:
		return INF
	var best := INF
	for k in range(_hoff[c], _hoff[c + 1]):
		var o := _hids[k] * 6
		if bxd[o + 4] < y:
			continue
		if x < bxd[o] or x > bxd[o + 2] or z < bxd[o + 1] or z > bxd[o + 3]:
			continue
		best = minf(best, bxd[o + 4])
	return best


# ---------- 打过的列（DK 接管楼体）：跳过楼体盒子、跳过塌掉的楼顶上的东西 ----------

func _gone(k: int, cut: PackedFloat32Array) -> bool:
	if bpart.is_empty():
		return false
	var bp := bpart[k]
	if bp > 0:
		return true
	if bp < 0:
		return cut[-bp] < bxd[k * 6 + 4] + 0.5
	return false


## 同 solid_h，但楼体盒子不算（DK 那边按体素答）、塌了的楼顶上的东西不算。cut = DK 的 b_cut
func solid_h_dk(x: float, z: float, below: float, cut: PackedFloat32Array) -> float:
	var c := _cell(x, z)
	if c < 0:
		return -INF
	var best := -INF
	for k in range(_hoff[c], _hoff[c + 1]):
		var id := _hids[k]
		var o := id * 6
		if bxd[o + 4] >= below:
			continue
		if x < bxd[o] or x > bxd[o + 2] or z < bxd[o + 1] or z > bxd[o + 3]:
			continue
		if _gone(id, cut):
			continue
		best = maxf(best, bxd[o + 5])
	return best


func solid_ceil_dk(x: float, z: float, y: float, cut: PackedFloat32Array) -> float:
	var c := _cell(x, z)
	if c < 0:
		return INF
	var best := INF
	for k in range(_hoff[c], _hoff[c + 1]):
		var id := _hids[k]
		var o := id * 6
		if bxd[o + 4] < y:
			continue
		if x < bxd[o] or x > bxd[o + 2] or z < bxd[o + 1] or z > bxd[o + 3]:
			continue
		if _gone(id, cut):
			continue
		best = minf(best, bxd[o + 4])
	return best


func solid_at_dk(p: Vector3, cut: PackedFloat32Array) -> bool:
	if p.y < terrain(p.x, p.z):
		return true
	var c := _cell(p.x, p.z)
	if c < 0:
		return false
	for k in range(_hoff[c], _hoff[c + 1]):
		var id := _hids[k]
		var o := id * 6
		if p.y < bxd[o + 4] or p.y > bxd[o + 5]:
			continue
		if p.x < bxd[o] or p.x > bxd[o + 2] or p.z < bxd[o + 1] or p.z > bxd[o + 3]:
			continue
		if _gone(id, cut):
			continue
		return true
	return false


func solid_any(x: float, z: float, _r: float) -> bool:
	var c := _cell(x, z)
	return c >= 0 and _hoff[c + 1] > _hoff[c]


func solid_at(p: Vector3) -> bool:
	if p.y < terrain(p.x, p.z):
		return true
	var c := _cell(p.x, p.z)
	if c < 0:
		return false
	for k in range(_hoff[c], _hoff[c + 1]):
		var o := _hids[k] * 6
		if p.y < bxd[o + 4] or p.y > bxd[o + 5]:
			continue
		if p.x < bxd[o] or p.x > bxd[o + 2] or p.z < bxd[o + 1] or p.z > bxd[o + 3]:
			continue
		return true
	return false
