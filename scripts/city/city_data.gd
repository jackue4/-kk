extends RefCounted
## 涩谷关卡的烘焙数据（_tasks/tokyo/tools/city_bake.py 出的 assets/city/shibuya/）：地形 / 楼号 / 地面图 / 楼表 / 楼体网格 / 摆点。
## 只读；破坏后的状态在 city_world.gd。坐标：原点 = 涩谷全向十字路口，x 东 z 南，1 单位 = 1 米。
## 故意不写 class_name：用 preload 引用。

const DIR := "res://assets/city/shibuya/"

var n := 2048
var half := 1024
var core := 512.0
var chunk := 8.0
var voxel := 0.5
## 12-09 晚：循环世界（_tasks/tokyo/tools/city_layout.py 的 PERIOD）：世界按 period 米首尾相接，可玩范围 [-period/2, period/2)；
## 地形 / 楼号 / 地面图的查询先把坐标折回这一格。0 = 老数据、不循环
var period := 0.0
var meta: Dictionary = {}

var terr := PackedByteArray()      # u16：海拔厘米 + 5000（相对路口）
var bid := PackedByteArray()       # u16：楼号，0 = 没楼
var ground := PackedByteArray()    # RGBA8：地类 / 路面覆盖率 / 离楼距离 / 离路距离

# 楼表（下标 = 楼号，0 空着）
var count := 0
var b_base := PackedFloat32Array()
var b_top := PackedFloat32Array()
var b_floor := PackedFloat32Array()
var b_style := PackedByteArray()
var b_col := PackedColorArray()
var b_core := PackedByteArray()
var b_seed := PackedByteArray()
var b_box := PackedInt32Array()    # 每栋 4 个：像素 x0 z0 x1 z1（含）
var b_area := PackedInt32Array()

## 楼体网格：每格 {tx, tz, size, core, pieces: PackedInt32Array（每 4 个：块号, 楼号, 起, 数）, pos, nrm, uv2}
var tiles: Array = []
var load_ms := 0.0


func load_all() -> bool:
	var t0 := Time.get_ticks_usec()
	# 自检对照用：-- --city-dir=<绝对路径/> 换一份烘焙数据来读（不用动工程里的 assets；正式启动不会带这个参数）
	var dir := DIR
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--city-dir="):
			dir = a.substr(11).replace("\\", "/").trim_suffix("/") + "/"
			print("[city] 数据目录换成 ", dir)
	meta = JSON.parse_string(FileAccess.get_file_as_string(dir + "meta.json"))
	if meta == null or meta.is_empty():
		push_error("[city] meta.json 读不到")
		return false
	n = int(meta["N"])
	half = n / 2
	core = float(meta["core"])
	chunk = float(meta["chunk"])
	voxel = float(meta["voxel"])
	period = float(meta.get("period", 0.0))
	var g := FileAccess.get_file_as_bytes(dir + "grid.bin.gz").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var nn := n * n
	if g.size() != nn * 8:
		push_error("[city] grid 大小不对 %d" % g.size())
		return false
	terr = g.slice(0, nn * 2)
	bid = g.slice(nn * 2, nn * 4)
	ground = g.slice(nn * 4, nn * 8)
	_load_table(FileAccess.get_file_as_bytes(dir + "bldg.bin"))
	_load_mesh(FileAccess.get_file_as_bytes(dir + "mesh.bin.gz").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP))
	load_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return true


func _load_table(b: PackedByteArray) -> void:
	count = b.decode_u32(0)
	b_base.resize(count)
	b_top.resize(count)
	b_floor.resize(count)
	b_style.resize(count)
	b_col.resize(count)
	b_core.resize(count)
	b_seed.resize(count)
	b_box.resize(count * 4)
	b_area.resize(count)
	var o := 4
	for i in count:
		b_base[i] = b.decode_float(o)
		b_top[i] = b.decode_float(o + 4)
		b_floor[i] = b.decode_float(o + 8)
		b_style[i] = b[o + 12]
		b_col[i] = Color8(b[o + 13], b[o + 14], b[o + 15])
		b_core[i] = b[o + 16]
		b_seed[i] = b[o + 17]
		b_box[i * 4] = b.decode_u16(o + 18)
		b_box[i * 4 + 1] = b.decode_u16(o + 20)
		b_box[i * 4 + 2] = b.decode_u16(o + 22)
		b_box[i * 4 + 3] = b.decode_u16(o + 24)
		b_area[i] = b.decode_u32(o + 28)
		o += 32


func _load_mesh(b: PackedByteArray) -> void:
	tiles.clear()
	if b.size() < 8 or b.slice(0, 4).get_string_from_ascii() != "CTY1":
		push_error("[city] mesh.bin 坏了")
		return
	var nt := b.decode_u32(4)
	var o := 8
	for _t in nt:
		var tx := b.decode_s32(o)
		var tz := b.decode_s32(o + 4)
		var size := b.decode_u32(o + 8)
		var is_core := b.decode_u32(o + 12)
		var np := b.decode_u32(o + 16)
		var nv := b.decode_u32(o + 20)
		o += 24
		var pcs := b.slice(o, o + np * 16).to_int32_array()
		o += np * 16
		var pos := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var nrm := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var uv2 := b.slice(o, o + nv * 8).to_vector2_array()
		o += nv * 8
		tiles.append({"tx": tx, "tz": tz, "size": size, "core": is_core == 1, "pieces": pcs, "pos": pos, "nrm": nrm, "uv2": uv2})


## 楼表做成纹理给楼的着色器：每栋两格 (底, 顶, 层高, 样式) (r, g, b, 种子)
func table_texture() -> ImageTexture:
	var rows := int(ceil(float(count) / 256.0)) * 2
	var img := Image.create_empty(256, maxi(rows, 2), false, Image.FORMAT_RGBAF)
	for i in count:
		var x := i % 256
		var y := (i / 256) * 2
		img.set_pixel(x, y, Color(b_base[i], b_top[i], b_floor[i], float(b_style[i])))
		var c := b_col[i]
		img.set_pixel(x, y + 1, Color(c.r, c.g, c.b, float(b_seed[i]) / 255.0))
	return ImageTexture.create_from_image(img)


# ---------- 栅格查询 ----------

## 坐标折回循环的那一格 [-period/2, period/2)（不循环原样返回）
func wrap1(v: float) -> float:
	if period <= 0.0:
		return v
	return fposmod(v + period * 0.5, period) - period * 0.5


func wrap(p: Vector3) -> Vector3:
	return Vector3(wrap1(p.x), p.y, wrap1(p.z))


## 固定点 p 离 ref 最近的那个「像」（循环世界里比距离 / 朝向前先用它）
func near(p: Vector3, ref: Vector3) -> Vector3:
	if period <= 0.0:
		return p
	return Vector3(ref.x + wrap1(p.x - ref.x), p.y, ref.z + wrap1(p.z - ref.z))


func _idx(x: float, z: float) -> int:
	x = wrap1(x)
	z = wrap1(z)
	var i := clampi(int(floor(x)) + half, 0, n - 1)
	var j := clampi(int(floor(z)) + half, 0, n - 1)
	return j * n + i


## 地形高（双线性）
func height(x: float, z: float) -> float:
	x = wrap1(x)
	z = wrap1(z)
	var fx := x + float(half) - 0.5
	var fz := z + float(half) - 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var ax := clampf(fx - float(i), 0.0, 1.0)
	var az := clampf(fz - float(j), 0.0, 1.0)
	var k := (j * n + i) * 2
	var h00 := float(terr.decode_u16(k))
	var h10 := float(terr.decode_u16(k + 2))
	var h01 := float(terr.decode_u16(k + n * 2))
	var h11 := float(terr.decode_u16(k + n * 2 + 2))
	return (lerpf(lerpf(h00, h10, ax), lerpf(h01, h11, ax), az) - 5000.0) * 0.01


func bid_at(x: float, z: float) -> int:
	return bid.decode_u16(_idx(x, z) * 2)


## 像素坐标直接取楼号（越界 = 0）
func bid_px(i: int, j: int) -> int:
	if i < 0 or j < 0 or i >= n or j >= n:
		return 0
	return bid.decode_u16((j * n + i) * 2)


func land_at(x: float, z: float) -> int:
	return ground[_idx(x, z) * 4]


func road_cov(x: float, z: float) -> float:
	return float(ground[_idx(x, z) * 4 + 1]) / 255.0


func is_core(b: int) -> bool:
	return b > 0 and b < count and b_core[b] == 1


func props() -> Dictionary:
	return meta.get("props", {})
