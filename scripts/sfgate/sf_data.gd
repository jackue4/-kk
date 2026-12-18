extends RefCounted
## SF-01 金门大桥关卡的烘焙数据（_tasks/sfgate/bake.py 出的 content/map_sfgate/data/）+ 实心盒子（楼 / 桥面 / 塔）的查询。
## 坐标：原点 = 1 公里核心区中心（Fort Point 东南一点），x 东 z 南，y = 海拔米。
## 高度：核心区 1 米格（float）→ 城区精细层 2 米格（u16，普雷西迪奥窗口）→ 远景 4 米格（u16，两份数据拼起来的整张），都双线性；
## u16 = 厘米 + h_off 米。海面 = SEA（人站在水面上）。
## 故意不写 class_name：用 preload 引用。

const PACK := "map_sfgate"
const CELL := 16.0               # 实心盒子的空间哈希格

var meta: Dictionary = {}
var sea := 0.0
# 核心区
var c_x0 := 0.0
var c_z0 := 0.0
var c_n := 1025                  # 高度格点数（含右 / 下边）
var c_h := PackedFloat32Array()
# 城区精细层（u16）
var m_x0 := 0.0
var m_z0 := 0.0
var m_n := 1725
var m_res := 2.0
var m_h := PackedByteArray()
# 远景（u16，格点在 4 米的倍数上）
var f_x0 := 0.0
var f_z0 := 0.0
var f_nx := 1126
var f_nz := 1446
var f_res := 4.0
var f_h := PackedByteArray()
var h_off := 10.0
var lo := Vector2.ZERO           # 可活动范围（整张数据）
var hi := Vector2.ZERO
var load_ms := 0.0

# 实心盒子：每个 = 中心 (x, z)、半宽 (hx, hz)、朝向 cos/sin（局部 x 轴在世界里的方向）、底 y0、顶 y1a → y1b（沿局部 x 线性，桥面的坡）
var bx := PackedFloat32Array()
var bz := PackedFloat32Array()
var bhx := PackedFloat32Array()
var bhz := PackedFloat32Array()
var bc := PackedFloat32Array()
var bs := PackedFloat32Array()
var by0 := PackedFloat32Array()
var by1a := PackedFloat32Array()
var by1b := PackedFloat32Array()
var _grid := {}                  # Vector2i → PackedInt32Array
var bdk := PackedInt32Array()    # 盒子 → DK 楼号（0 = 不归 DK 管：桥 / 道具 / 战损块）；2026-12-14 DK-02
# 引桥渲染要按原顺序避让楼体，不能让提前载入的柱子挡住自身。
var first_pier := 0
var collision_digest := ""


# 下载后的文件各有独立缓存路径，不能从元数据目录推导其他文件的位置。
static func file_path(path: String) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var content := tree.root.get_node_or_null("Content") if tree != null else null
	return str(content.call("file_path", PACK, "data/" + path)) if content != null else ""


func load_all() -> bool:
	var t0 := Time.get_ticks_usec()
	var path := file_path("meta.json")
	var parsed: Variant = null if path.is_empty() else JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get("core") is Dictionary or not parsed.get("mid") is Dictionary or not parsed.get("far") is Dictionary:
		push_error("[sfgate] meta.json 读不到")
		return false
	meta = parsed
	sea = float(meta.get("sea", 0.0))
	var core: Dictionary = meta["core"]
	c_x0 = float(core["x0"])
	c_z0 = float(core["z0"])
	c_n = int(core["size"]) + 1
	h_off = float(meta.get("h_off", 10.0))
	var mid: Dictionary = meta["mid"]
	m_x0 = float(mid["x0"])
	m_z0 = float(mid["z0"])
	m_n = int(mid["n"])
	m_res = float(mid["res"])
	var far: Dictionary = meta["far"]
	f_res = float(far["res"])
	f_nx = int(far["nx"])
	f_nz = int(far["nz"])
	f_x0 = float(far["x0"])
	f_z0 = float(far["z0"])
	lo = Vector2(float(far["x0"]), float(far["z0"]))
	hi = lo + Vector2(float(far["w"]), float(far["h"]))
	c_h = _gz("core_h.bin.gz").to_float32_array()
	m_h = _gz("mid_h.bin.gz")
	f_h = _gz("far_h.bin.gz")
	if c_h.size() != c_n * c_n or m_h.size() != m_n * m_n * 2 or f_h.size() != f_nx * f_nz * 2:
		push_error("[sfgate] 高度数据大小不对 %d / %d / %d" % [c_h.size(), m_h.size(), f_h.size()])
		return false
	# 在大厅完成校验，下载失败或旧包缺表时仍能走原有的退回和重试流程。
	var path_boxes := file_path("collision.bin.gz")
	if path_boxes.is_empty() or not _read_collision(FileAccess.get_file_as_bytes(path_boxes).decompress_dynamic(4 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)):
		push_error("[sfgate] 固定碰撞表缺失或损坏")
		return false
	load_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return true


# ---------- 地形 ----------

## 地形本身（不含海面），双线性
func terrain(x: float, z: float) -> float:
	var u := x - c_x0
	var v := z - c_z0
	if u >= 0.0 and v >= 0.0 and u < float(c_n - 1) and v < float(c_n - 1):
		return _bil(c_h, c_n, u, v)
	u = (x - m_x0) / m_res
	v = (z - m_z0) / m_res
	if u >= 0.0 and v >= 0.0 and u < float(m_n - 1) and v < float(m_n - 1):
		return _bil16(m_h, m_n, u, v)
	u = clampf((x - f_x0) / f_res, 0.0, float(f_nx) - 1.001)
	v = clampf((z - f_z0) / f_res, 0.0, float(f_nz) - 1.001)
	return _bil16(f_h, f_nx, u, v)


## 人脚下的「地」：地形和海面取高的（站在水面上）
func height(x: float, z: float) -> float:
	return maxf(terrain(x, z), sea)


static func _bil(a: PackedFloat32Array, n: int, u: float, v: float) -> float:
	var i := int(u)
	var j := int(v)
	var fu := u - float(i)
	var fv := v - float(j)
	var k := j * n + i
	var h00 := a[k]
	var h10 := a[k + 1]
	var h01 := a[k + n]
	var h11 := a[k + n + 1]
	return lerpf(lerpf(h00, h10, fu), lerpf(h01, h11, fu), fv)


## u16 高度（厘米 + h_off）的双线性；nx = 每行几个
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


func _gz(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(file_path(path)).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)


## 在哪一层：0 核心区、1 城区精细层、2 远景
func tier(x: float, z: float) -> int:
	if in_core(x, z):
		return 0
	if x >= m_x0 and z >= m_z0 and x < m_x0 + float(m_n - 1) * m_res and z < m_z0 + float(m_n - 1) * m_res:
		return 1
	return 2


func in_core(x: float, z: float) -> bool:
	return x >= c_x0 and z >= c_z0 and x < c_x0 + float(c_n - 1) and z < c_z0 + float(c_n - 1)


# ---------- 实心盒子 ----------

# 固定盒与离线服务端共用 SFC1 小端记录。先核验整表，防止损坏的数据留下半张可行走地图。
func _read_collision(raw: PackedByteArray) -> bool:
	if raw.size() < 64 or raw.decode_u32(0) != 0x31434653 or not bx.is_empty():
		return false
	var buildings := raw.decode_u32(4)
	var total := buildings + raw.decode_u32(8)
	var limit: int = meta["buildings"].size()
	if buildings < limit or limit < 1 or total <= buildings or raw.size() != 64 + total * 44:
		return false
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(raw.slice(0, raw.size() - 32))
	var digest := ctx.finish()
	if digest != raw.slice(raw.size() - 32):
		return false
	var previous_kind := 1
	var previous_id := 0
	for i in total:
		var p := 32 + i * 44
		var kind := raw.decode_u32(p)
		var id := raw.decode_u32(p + 4)
		if i < buildings:
			if kind != 1 or id < 1 or id > limit or id < previous_id or id > previous_id + 1:
				return false
		else:
			if i == buildings and previous_id != limit:
				return false
			if kind < 2 or kind > 5 or kind < previous_kind or id != (previous_id + 1 if kind == previous_kind else 1):
				return false
		var half := Vector2(raw.decode_float(p + 16), raw.decode_float(p + 20))
		var axis := Vector2(raw.decode_float(p + 24), raw.decode_float(p + 28))
		if half.x <= 0 or half.y <= 0 or half.x > 4096 or half.y > 4096 or absf(axis.length_squared() - 1.0) >= 0.00001:
			return false
		if raw.decode_float(p + 32) > minf(raw.decode_float(p + 36), raw.decode_float(p + 40)):
			return false
		for off in range(8, 44, 4):
			if not is_finite(raw.decode_float(p + off)):
				return false
		previous_kind = kind
		previous_id = id
	first_pier = total
	for i in total:
		var p := 32 + i * 44
		if raw.decode_u32(p) == 5 and first_pier == total:
			first_pier = i
		# 表中已是单精度轴，重新转角度再求正余弦会移动破洞边缘。
		_append_box(Vector2(raw.decode_float(p + 8), raw.decode_float(p + 12)),
				Vector2(raw.decode_float(p + 16), raw.decode_float(p + 20)),
				raw.decode_float(p + 24), raw.decode_float(p + 28), raw.decode_float(p + 32),
				raw.decode_float(p + 36), raw.decode_float(p + 40), raw.decode_u32(p + 4) if i < buildings else 0)
	collision_digest = digest.hex_encode()
	return true


## 加一个朝向盒子：c = 中心 xz，half = 半宽（局部 x、z），ang = 局部 x 轴相对世界 x 轴绕 y 转的角（从上往下看 x 右 z 下，顺时针为正），
## y0 底、y1a / y1b = 局部 x 负端 / 正端的顶（一样就是平顶）。返回编号
func add_box(c: Vector2, half: Vector2, ang: float, y0: float, y1a: float, y1b := NAN) -> int:
	# 战损道具仍按运行时摆放登记，楼号为零，不能套用可拆楼体的扣除逻辑。
	return _append_box(c, half, cos(ang), sin(ang), y0, y1a, y1a if is_nan(y1b) else y1b, 0)


func _append_box(c: Vector2, half: Vector2, axis_x: float, axis_z: float, y0: float, y1a: float, y1b: float, building_id: int) -> int:
	var i := bx.size()
	bx.append(c.x)
	bz.append(c.y)
	bhx.append(half.x)
	bhz.append(half.y)
	bc.append(axis_x)
	bs.append(axis_z)
	by0.append(y0)
	by1a.append(y1a)
	by1b.append(y1b)
	bdk.append(building_id)
	# 登记进覆盖到的格子（按外接圆）
	var r := half.length()
	var g0 := Vector2i(floori((c.x - r) / CELL), floori((c.y - r) / CELL))
	var g1 := Vector2i(floori((c.x + r) / CELL), floori((c.y + r) / CELL))
	for gz in range(g0.y, g1.y + 1):
		for gx in range(g0.x, g1.x + 1):
			var key := Vector2i(gx, gz)
			var arr: PackedInt32Array = _grid.get(key, PackedInt32Array())
			arr.append(i)
			_grid[key] = arr
	return i


func box_count() -> int:
	return bx.size()


## 作废一个盒子（DK-04 道具打碎了）：脚印缩成负的，_top_at 永远不中
func kill_box(i: int) -> void:
	if i >= 0 and i < bhx.size():
		bhx[i] = -1.0
		bhz[i] = -1.0


## 点 (x, z) 在盒子 i 的脚印里就返回顶高，不在返回 NAN
func _top_at(i: int, x: float, z: float) -> float:
	var dx := x - bx[i]
	var dz := z - bz[i]
	var lx := dx * bc[i] + dz * bs[i]
	var lz := -dx * bs[i] + dz * bc[i]
	if absf(lx) > bhx[i] or absf(lz) > bhz[i]:
		return NAN
	var t := (lx / bhx[i]) * 0.5 + 0.5
	return lerpf(by1a[i], by1b[i], t)


## (x, z) 处底面低于 below 的实心盒子里最高的顶（同 city_world.solid_h：人站的高度 + 头高传进来，
## 底在头顶以下的都算挡着 / 托着，返回它的顶；顶比 below 高 = 撞墙）；没有返回 -INF
func solid_h(x: float, z: float, below := 1.0e9, before := 0x7fffffff) -> float:
	var arr: PackedInt32Array = _grid.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedInt32Array())
	var best := -INF
	for i in arr:
		# 格内编号递增，搭引桥时只查询原本在当前柱子之前登记的盒。
		if i >= before:
			break
		if by0[i] >= below:
			continue
		var top := _top_at(i, x, z)
		if is_nan(top):
			continue
		best = maxf(best, top)
	return best


## (x, z) 处底面不低于 y 的最低实心底（头顶的天花板）；没有返回 INF
func solid_ceil(x: float, z: float, y: float) -> float:
	var arr: PackedInt32Array = _grid.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedInt32Array())
	var best := INF
	for i in arr:
		if by0[i] < y:
			continue
		var top := _top_at(i, x, z)
		if is_nan(top):
			continue
		best = minf(best, by0[i])
	return best


## 附近 r 米内有没有实心盒子（瓦砾坡判断用的快速排除）
func solid_any(x: float, z: float, _r: float) -> bool:
	return _grid.has(Vector2i(floori(x / CELL), floori(z / CELL)))


func solid_at(p: Vector3) -> bool:
	if p.y < terrain(p.x, p.z):
		return true
	var arr: PackedInt32Array = _grid.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), PackedInt32Array())
	for i in arr:
		if p.y < by0[i]:
			continue
		var top := _top_at(i, p.x, p.z)
		if not is_nan(top) and p.y <= top:
			return true
	return false


# ---------- DK-02：打过的列（楼体由 DK 按体素答，这里只答不归 DK 管的盒子） ----------

func solid_h_dk(x: float, z: float, below := 1.0e9) -> float:
	var arr: PackedInt32Array = _grid.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedInt32Array())
	var best := -INF
	for i in arr:
		if bdk[i] > 0 or by0[i] >= below:
			continue
		var top := _top_at(i, x, z)
		if is_nan(top):
			continue
		best = maxf(best, top)
	return best


func solid_ceil_dk(x: float, z: float, y: float) -> float:
	var arr: PackedInt32Array = _grid.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedInt32Array())
	var best := INF
	for i in arr:
		if bdk[i] > 0 or by0[i] < y:
			continue
		var top := _top_at(i, x, z)
		if is_nan(top):
			continue
		best = minf(best, by0[i])
	return best


func solid_at_dk(p: Vector3) -> bool:
	if p.y < terrain(p.x, p.z):
		return true
	var arr: PackedInt32Array = _grid.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), PackedInt32Array())
	for i in arr:
		if bdk[i] > 0 or p.y < by0[i]:
			continue
		var top := _top_at(i, p.x, p.z)
		if not is_nan(top) and p.y <= top:
			return true
	return false
