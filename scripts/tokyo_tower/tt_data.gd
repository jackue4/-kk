extends RefCounted
## TT-01 东京铁塔一带的烘焙数据（_tasks/tokyo_tower/bake.py 出的 content/map_tokyo_tower/data/）+ 碰撞查询。
## 坐标：x 往东、z 往南（-z 是北），原点 = 1 公里数据窗口中心，y = 海拔米。核心区 [-512, 512]²。
## 高度：核心 1 米格（u16）→ 外圈 16 米格（u16），都双线性；u16 = (海拔 + h_off) × 100。
## 碰撞（1 米格，u16 同编码、0 = 没有）：
##   实心柱顶 solid —— 楼、桥墩、铁塔塔脚：从地面一直实到这个高度
##   板 slab（底 / 顶）—— 首都高桥面、铁塔塔身和展望台：底下是空的（能从桥下 / 塔底走过）
## 故意不写 class_name：用 preload 引用。

const PACK := "map_tokyo_tower"
const N := 1024
const HALF := 512.0

var meta: Dictionary = {}
var sea := 0.3
var h_off := 20.0
var c_n := 1025
var c_h := PackedByteArray()
var f_x0 := -3200.0
var f_res := 16.0
var f_n := 401
var f_h := PackedByteArray()
var col_s := PackedByteArray()
var col_b := PackedByteArray()
var col_t := PackedByteArray()
var lo := Vector2(-HALF, -HALF)
var hi := Vector2(HALF, HALF)
var load_ms := 0.0
var solid_cells := 0
var slab_cells := 0


# 下载后的文件各有独立缓存路径，不能从元数据目录推导其他文件的位置。
static func file_path(path: String) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var content := tree.root.get_node_or_null("Content") if tree != null else null
	return str(content.call("file_path", PACK, "data/" + path)) if content != null else ""


func load_all() -> bool:
	var t0 := Time.get_ticks_usec()
	# 本地内容包也可能缺文件，切场前拒绝不完整的烘焙结果。
	var path := file_path("meta.json")
	if path.is_empty():
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.get("core") is Dictionary or not parsed.get("far") is Dictionary or not parsed.get("tower") is Dictionary:
		push_error("[tokyo] meta.json 读不到")
		return false
	meta = parsed
	sea = float(meta.get("sea", 0.3))
	h_off = float(meta.get("h_off", 20.0))
	c_n = int(meta["core"]["size"]) + 1
	var far: Dictionary = meta["far"]
	f_x0 = float(far["x0"])
	f_res = float(far["res"])
	f_n = int(far["n"])
	c_h = _gz("core_h.bin.gz")
	f_h = _gz("far_h.bin.gz")
	if c_h.size() != c_n * c_n * 2 or f_h.size() != f_n * f_n * 2:
		push_error("[tokyo] 高度数据大小不对 %d / %d" % [c_h.size(), f_h.size()])
		return false
	var c := _gz("coll.bin.gz")
	var one := N * N * 2
	if c.size() != one * 3:
		push_error("[tokyo] 碰撞数据大小不对 %d" % c.size())
		return false
	col_s = c.slice(0, one)
	col_b = c.slice(one, one * 2)
	col_t = c.slice(one * 2, one * 3)
	load_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return true


func _gz(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(file_path(path)).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)


# ---------- 地形 ----------

func terrain(x: float, z: float) -> float:
	var u := x + HALF
	var v := z + HALF
	if u >= 0.0 and v >= 0.0 and u < float(c_n - 1) and v < float(c_n - 1):
		return _bil16(c_h, c_n, u, v)
	u = clampf((x - f_x0) / f_res, 0.0, float(f_n) - 1.001)
	v = clampf((z - f_x0) / f_res, 0.0, float(f_n) - 1.001)
	return _bil16(f_h, f_n, u, v)


## 人脚下的地（核心里的河、池子按地形走：水面是画出来的）
func height(x: float, z: float) -> float:
	return terrain(x, z)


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
	return absf(x) < HALF and absf(z) < HALF


func in_data(x: float, z: float, edge: float) -> bool:
	return absf(x) <= HALF - edge and absf(z) <= HALF - edge


func clamp_in(x: float, z: float, edge: float) -> Vector2:
	return Vector2(clampf(x, -HALF + edge, HALF - edge), clampf(z, -HALF + edge, HALF - edge))


func tier(x: float, z: float) -> int:
	return 0 if in_core(x, z) else 2


# ---------- 碰撞 ----------

func _cell(x: float, z: float) -> int:
	var i := floori(x + HALF)
	var j := floori(z + HALF)
	if i < 0 or j < 0 or i >= N or j >= N:
		return -1
	return j * N + i


func _dec(a: PackedByteArray, k: int) -> float:
	var v := a.decode_u16(k * 2)
	return -INF if v == 0 else float(v) * 0.01 - h_off


## (x, z) 处底面低于 below 的实心里最高的顶（同 ny_data.solid_h）；没有返回 -INF
func solid_h(x: float, z: float, below := 1.0e9) -> float:
	var k := _cell(x, z)
	if k < 0:
		return -INF
	var best := _dec(col_s, k)
	var sb := _dec(col_b, k)
	if sb > -INF and sb < below:
		best = maxf(best, _dec(col_t, k))
	return best


## (x, z) 处底面不低于 y 的最低实心底（头顶的天花板：桥面、铁塔塔身底）；没有返回 INF
func solid_ceil(x: float, z: float, y: float) -> float:
	var k := _cell(x, z)
	if k < 0:
		return INF
	var sb := _dec(col_b, k)
	if sb > -INF and sb >= y:
		return sb
	return INF


func solid_at(p: Vector3) -> bool:
	if p.y < terrain(p.x, p.z):
		return true
	var k := _cell(p.x, p.z)
	if k < 0:
		return false
	if p.y <= _dec(col_s, k):
		return true
	var sb := _dec(col_b, k)
	return sb > -INF and p.y >= sb and p.y <= _dec(col_t, k)


## 板（底, 顶）；没有返回 (INF, -INF)
func slab_at(x: float, z: float) -> Vector2:
	var k := _cell(x, z)
	if k < 0:
		return Vector2(INF, -INF)
	var sb := _dec(col_b, k)
	if sb == -INF:
		return Vector2(INF, -INF)
	return Vector2(sb, _dec(col_t, k))


func solid_top(x: float, z: float) -> float:
	var k := _cell(x, z)
	return -INF if k < 0 else _dec(col_s, k)
