extends RefCounted
## 涩谷烘焙数据由 Content 提供可 seek 目录，进图时才取地形、楼号、地面图、楼表、楼体网格和摆点。
## 只读；破坏后的状态在 city_world.gd。坐标：原点 = 涩谷全向十字路口，x 东 z 南，1 单位 = 1 米。
## 故意不写 class_name：用 preload 引用。

# 共享参数解析结果，避免各入口在组合对照时选到不同路径。
const PerfFlags := preload("res://scripts/perf_flags.gd")
const PACK := "map_shibuya"
# 旧栅格仍留在原目录，PF-55 的本机对照需要它。
const PF55_LEGACY_DIR := "res://assets/city/shibuya/"
const META_FILE := "meta.json"
# PF-89b：完整表留给旧包回退和探针，正常加载只解析离线筛好的副本。
const PF89B_META_FILE := "meta_props_compact.json"

var n := 2048
var half := 1024
var core := 512.0
var chunk := 8.0
var voxel := 0.5
## 12-09 晚：循环世界（_tasks/tokyo/tools/city_layout.py 的 PERIOD）：世界按 period 米首尾相接，可玩范围 [-period/2, period/2)；
## 地形 / 楼号 / 地面图的查询先把坐标折回这一格。0 = 老数据、不循环
var period := 0.0
## CO-01 涩谷海岸（scripts/city_coast/co_data.gd）：不空 = 城市方块（±960 米）外面接海岸，地面建完以后 period 归零、不再循环
var coast: RefCounted = null
var meta: Dictionary = {}
# 记录加载阶段实际省掉的行数，PF-89 释放摆点表后探针仍可读取。
var pf89b_compact_meta := false
var pf89b_skipped_rows := 0

var terr := PackedByteArray()      # u16：海拔厘米 + 5000（相对路口）
var bid := PackedByteArray()       # u16：楼号，0 = 没楼
# PF-114：默认读出 RGBA8 就分成 CPU 的 RG 和待上传的 GB。普通进图用静态点表，不常驻第三通道。
var ground := PackedByteArray()
var ground_stride := 4
var _ground_gb: Image
var _ground_b := PackedByteArray()
var _ground_b_failed := false
## PF-89：release_bulk_props 放掉摆点表以后记下各类原来的条数（读数、路面漆条数核对用）；空 = 没放
var prop_counts := {}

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



# 回收操作绑定到本轮内容票，异步退场后不再触碰同名新文件。
var _discard_file: Callable
var package_dir: String
var layered_grid := false
var _grid: FileAccess
var _grid_whole: PackedByteArray
var _grid_sizes := PackedInt32Array()


# 各阶段只累计手里的活，跨帧等待单列，才能定位 CPU 工作与黑场耗时的差别。
class LoadTimings extends RefCounted:
	var started := Time.get_ticks_usec()
	var last_frame := started
	var sections := {}
	var frame_ms := PackedFloat64Array()
	var wall_ms := 0.0
	var worst_ms := 0.0
	var warm_wait_ms := 0.0

	func mark(label: String, since: int) -> int:
		var now := Time.get_ticks_usec()
		sections[label] = int(sections.get(label, 0)) + now - since
		return now

	func sample_frame() -> void:
		var now := Time.get_ticks_usec()
		var ms := float(now - last_frame) / 1000.0
		frame_ms.append(ms)
		worst_ms = maxf(worst_ms, ms)
		last_frame = now

	func work_ms() -> float:
		var total := 0
		for elapsed: int in sections.values():
			total += elapsed
		return float(total) / 1000.0

	func print_summary(mode: String) -> void:
		wall_ms = float(Time.get_ticks_usec() - started) / 1000.0
		var ordered := sections.keys()
		ordered.sort_custom(func(a: String, b: String) -> bool: return int(sections[a]) > int(sections[b]))
		var labels := PackedStringArray()
		for key: String in ordered:
			labels.append("%s=%.2f ms" % [key, float(sections[key]) / 1000.0])
		# Web 探针直接收控制台，也能在同一口径下比较阶段加载的帧分位。
		frame_ms.sort()
		print("[city] 加载分段：%s | 模式=%s 工作=%.2f ms 预热等待=%.2f ms 遮罩内加载=%.2f ms p50=%.2f p95=%.2f p99=%.2f 最长帧=%.2f ms 帧样本=%d" % [
			" · ".join(labels), mode, work_ms(), warm_wait_ms, wall_ms,
			_percentile(0.50), _percentile(0.95), _percentile(0.99), worst_ms, frame_ms.size()])

	func _percentile(q: float) -> float:
		return frame_ms[ceili(frame_ms.size() * q) - 1] if not frame_ms.is_empty() else 0.0


func load_all(profile: LoadTimings = null, tree: SceneTree = null, baseline := false) -> bool:
	if profile == null:
		profile = LoadTimings.new()
	# 对照包可独立指定路径，避免为了取基线覆盖正在用的工程数据。
	var args := OS.get_cmdline_user_args()
	_discard_file = Callable()
	package_dir = ""
	for a: String in args:
		if a.begins_with("--city-dir="):
			package_dir = a.substr(11).replace("\\", "/").trim_suffix("/") + "/"
			print("[city] 数据目录换成 ", package_dir)
	var default_dir: bool = package_dir.is_empty()
	if default_dir:
		# 入口持有已就绪的包，独立本地入口可直接解析路径。用自动加载节点兼容 -s 和 --check-only。
		var scene_tree: SceneTree = tree if tree != null else Engine.get_main_loop() as SceneTree
		var content: Node = scene_tree.root.get_node_or_null("Content") if scene_tree != null else null
		# 重连或预备重试可能沿用原票，缺失项必须先走原下载器校验和恢复，不能误退到旧格式。
		if OS.has_feature("web") and content != null:
			var serial: int = await content.call("prepare_city_data", get_instance_id())
			# RefCounted 实例号可带符号位，只有约定的 -1 表示补取失败，0 表示本地资源。
			if serial == -1:
				return false
			if serial != 0 and not baseline and not PerfFlags.baseline("PF-147", args):
				_discard_file = Callable(content, "discard_city_file").bind(serial, get_instance_id())
		var meta_path: String = content.call("file_path", PACK, "data/" + META_FILE) if content != null else ""
		if meta_path.is_empty():
			push_error("[city] 涩谷内容包的 meta.json 未就绪")
			return false
		package_dir = meta_path.get_base_dir() + "/"
	var sliced := tree != null and not baseline
	# 天空可能先于数据开始准备，保留原载入日志的纯数据口径。
	var previous_work := profile.work_ms()
	var t := Time.get_ticks_usec()
	pf89b_compact_meta = _pf89b_try_compact(args)
	var source := FileAccess.get_file_as_string(package_dir + (PF89B_META_FILE if pf89b_compact_meta else META_FILE))
	t = profile.mark("读取元数据", t)
	var parsed: Variant = JSON.parse_string(source)
	source = ""
	if pf89b_compact_meta and not _pf89b_valid_compact(parsed):
		# 重烘、缺文件或副本损坏时仍以完整表为准，避免把旧坐标混入新包。
		pf89b_compact_meta = false
		parsed = null
		parsed = JSON.parse_string(FileAccess.get_file_as_string(package_dir + META_FILE))
	if not parsed is Dictionary or parsed.is_empty():
		push_error("[city] meta.json 读不到")
		return false
	meta = parsed
	# 精简副本只在这里解析一次。完整表要保留到路面漆成功或标线回退完毕。
	if _discard_file.is_valid() and pf89b_compact_meta:
		_discard_file.call("data/" + PF89B_META_FILE)
	pf89b_skipped_rows = prop_count("stripes") + prop_count("dashes") - (props()["car_dashes"] as Array).size() if pf89b_compact_meta else 0
	n = int(meta["N"])
	half = n / 2
	core = float(meta["core"])
	chunk = float(meta["chunk"])
	voxel = float(meta["voxel"])
	period = float(meta.get("period", 0.0))
	profile.mark("解析元数据", t)
	if sliced:
		await tree.process_frame
	t = Time.get_ticks_usec()
	# 同一数据对象重载时，上一版的上传缓存和距离层不能混到新地图中。
	ground_stride = 4
	_ground_gb = null
	_ground_b = PackedByteArray()
	_ground_b_failed = false
	var legacy: String = package_dir + "grid.bin.gz"
	if baseline and default_dir and package_dir.begins_with("res://"):
		legacy = PF55_LEGACY_DIR + "grid.bin.gz"
	if baseline and FileAccess.file_exists(legacy + ".bak"):
		legacy += ".bak"
	layered_grid = FileAccess.file_exists(package_dir + "grid_layers.bin") and (not baseline or not FileAccess.file_exists(legacy))
	if layered_grid:
		# PF-63 只对照同一 CSG2 的整文件读取，PF-55 的旧栅格和同步建图另用原开关。
		# 总开关与单项对照需共用PF-63 的取值。
		if not _open_grid(PerfFlags.baseline("PF-63", args)):
			return false
		profile.mark("分层栅格索引", t)
		# 单独解压到查询使用的数组，避免 32 MiB 暂存与三份切层同驻。
		for i in 3:
			t = Time.get_ticks_usec()
			var layer := _read_layer(i)
			if layer.is_empty():
				_grid = null
				_grid_whole.clear()
				return false
			match i:
				0: terr = layer
				1: bid = layer
				2: ground = layer
			t = profile.mark(["解压地形", "解压楼号", "解压地表"][i], t)
			# CE-01 会在建城前改 G/B，RGBA 对照需要原图；其余分层包先断开临时引用，免得移位时复制整层。
			# 总开关与单项对照需共用PF-55n 的取值。
			if i == 2 and not PerfFlags.baseline("PF-55n", args) and not _patches_ground():
				layer = PackedByteArray()
				_ground_gb = take_ground_gb()
				if _ground_gb != null:
					profile.mark("地表栅格压缩", t)
			if sliced:
				await tree.process_frame
	else:
		if not _load_legacy_grid(legacy, profile, t):
			return false
		if sliced:
			await tree.process_frame
	t = Time.get_ticks_usec()
	var table := FileAccess.get_file_as_bytes(package_dir + "bldg.bin")
	if table.size() < 4 or table.size() != 4 + table.decode_u32(0) * 32:
		push_error("[city] bldg.bin 大小不对")
		return false
	_load_table(table)
	# 楼表与楼体切块已转入自己的查询数组，后续破坏按内存里的楼号访问。
	if _discard_file.is_valid():
		_discard_file.call("data/bldg.bin")
	profile.mark("楼表", t)
	if sliced:
		await tree.process_frame
	t = Time.get_ticks_usec()
	var mesh := FileAccess.get_file_as_bytes(package_dir + "mesh.bin.gz").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	t = profile.mark("解压楼体数据", t)
	if not _load_mesh(mesh):
		return false
	if _discard_file.is_valid():
		_discard_file.call("data/mesh.bin.gz")
	profile.mark("拆读楼体数组", t)
	load_ms = profile.work_ms() - previous_work
	return true


func _pf89b_try_compact(args: PackedStringArray) -> bool:
	# 保留旧基线和全表探针的读法；已知要建 Markings 时直接读取一次完整表。
	# 总开关与单项对照需共用PF-89b、PF-52b、PF-55 的取值。
	if PerfFlags.baseline("PF-89b", args) or pf89_base("props") or args.has("--pf89-keep-props") \
			or PerfFlags.baseline("PF-52b", args) or PerfFlags.baseline("PF-55", args) \
			or " ".join(OS.get_cmdline_args()).contains("pf55_city_load_check"):
		return false
	return FileAccess.file_exists(package_dir + PAINT_FILE) and FileAccess.file_exists(package_dir + PF89B_META_FILE)


func _pf89b_valid_compact(parsed: Variant) -> bool:
	if not parsed is Dictionary or not parsed.has_all(["N", "core", "chunk", "voxel", "counts", "props"]):
		return false
	var counts: Variant = parsed["counts"]
	var rows: Variant = parsed["props"]
	if not counts is Dictionary or not counts.has_all(["stripes", "dashes"]) \
			or not rows is Dictionary or not rows.get("car_dashes") is Array:
		return false
	# 以完整文件的哈希防止重烘后的旧副本被用上，不把完整 JSON 读成字符串或数组。
	var digest: Variant = parsed.get("pf89b_source_sha256")
	return digest is String and digest.length() == 64 and digest == FileAccess.get_sha256(package_dir + META_FILE)


func marking_props() -> Dictionary:
	if not pf89b_compact_meta:
		return props()
	# 路面漆通过完整解码前不能断定可用；失败时按需恢复原标线，其他临时摆点解析后随即释放。
	var full: Variant = JSON.parse_string(FileAccess.get_file_as_string(package_dir + META_FILE))
	if full is Dictionary and full.get("props") is Dictionary:
		var rows: Dictionary = full["props"]
		return {"stripes": rows.get("stripes", []), "dashes": rows.get("dashes", [])}
	push_error("[city] 路面漆回退时读不到完整摆点表")
	return {}


func _load_legacy_grid(path: String, profile: LoadTimings, t: int) -> bool:
	var g := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	t = profile.mark("解压旧栅格", t)
	var nn := n * n
	if g.size() != nn * 8:
		push_error("[city] grid 大小不对 %d" % g.size())
		return false
	terr = g.slice(0, nn * 2)
	bid = g.slice(nn * 2, nn * 4)
	ground = g.slice(nn * 4, nn * 8)
	profile.mark("旧栅格切层", t)
	return true


func _open_grid(read_whole: bool) -> bool:
	_grid_whole.clear()
	_grid = FileAccess.open(package_dir + "grid_layers.bin", FileAccess.READ)
	if _grid == null or _grid.get_length() < 20 or _grid.get_buffer(4).get_string_from_ascii() != "CSG2":
		push_error("[city] grid_layers.bin 缺失或版本错误")
		_grid = null
		return false
	_grid_sizes.clear()
	var length := 20
	for i in 4:
		var size := _grid.get_32()
		if size <= 0 or size > _grid.get_length() - length:
			_grid = null
			return false
		_grid_sizes.append(size)
		length += size
	if length != _grid.get_length():
		push_error("[city] grid_layers.bin 大小不对")
		_grid = null
		return false
	if read_whole:
		# 单独计入分层索引阶段，地面仍读原 CTG1，四层仍按原顺序分帧解压。
		_grid.seek(0)
		_grid_whole = _grid.get_buffer(length)
		_grid = null
		if _grid_whole.size() != length:
			_grid_whole.clear()
			return false
	return true


func _read_layer(index: int) -> PackedByteArray:
	var offset := 20
	for i in index:
		offset += _grid_sizes[i]
	# 默认只复制当前层的压缩段，避免整包压缩区与解压后的栅格叠在 wasm 堆上。
	var compressed: PackedByteArray
	if _grid_whole.is_empty():
		_grid.seek(offset)
		compressed = _grid.get_buffer(_grid_sizes[index])
	else:
		compressed = _grid_whole.slice(offset, offset + _grid_sizes[index])
	var wanted: int = n * n * [2, 2, 4, 1][index]
	var layer := compressed.decompress(wanted, FileAccess.COMPRESSION_GZIP)
	if layer.size() != wanted:
		push_error("[city] grid_layers.bin 第 %d 层大小不对" % index)
		return PackedByteArray()
	return layer


func take_ground_classes() -> PackedByteArray:
	# 地类只用于一次上传，释放文件和字节，不另留一份查询栅格。
	var layer := _read_layer(3)
	_grid = null
	_grid_whole.clear()
	return layer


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


func _load_mesh(b: PackedByteArray) -> bool:
	tiles.clear()
	if b.size() < 8 or b.slice(0, 4).get_string_from_ascii() != "CTY1":
		push_error("[city] mesh.bin 坏了")
		return false
	var nt := b.decode_u32(4)
	var o := 8
	# 分段长度先核对，损坏的数据包不会被当成可用楼体数组。
	for _t in nt:
		if o + 24 > b.size():
			return false
		var tx := b.decode_s32(o)
		var tz := b.decode_s32(o + 4)
		var size := b.decode_u32(o + 8)
		var is_core := b.decode_u32(o + 12)
		var np := b.decode_u32(o + 16)
		var nv := b.decode_u32(o + 20)
		o += 24
		if o + np * 16 + nv * 32 > b.size():
			return false
		var pcs := b.slice(o, o + np * 16).to_int32_array()
		o += np * 16
		var pos := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var nrm := b.slice(o, o + nv * 12).to_vector3_array()
		o += nv * 12
		var uv2 := b.slice(o, o + nv * 8).to_vector2_array()
		o += nv * 8
		tiles.append({"tx": tx, "tz": tz, "size": size, "core": is_core == 1, "pieces": pcs, "pos": pos, "nrm": nrm, "uv2": uv2})
	return o == b.size()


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
	if coast != null and (x > 960.0 or x < -960.0 or z > 960.0 or z < -960.0):
		return coast.height(x, z)
	x = wrap1(x)
	z = wrap1(z)
	var fx := x + float(half) - 0.5
	var fz := z + float(half) - 0.5
	var i := clampi(floori(fx), 0, n - 2)
	var j := clampi(floori(fz), 0, n - 2)
	var ax := clampf(fx - float(i), 0.0, 1.0)
	var az := clampf(fz - float(j), 0.0, 1.0)
	var k := (j * n + i) * 2
	# 两列已夹在同一行内。按小端一次读相邻两个厘米值，减少街景摆放逐点解码，不改变插值顺序。
	var top := terr.decode_u32(k)
	var bottom := terr.decode_u32(k + n * 2)
	var h00 := float(top & 0xffff)
	var h10 := float(top >> 16)
	var h01 := float(bottom & 0xffff)
	var h11 := float(bottom >> 16)
	return (lerpf(lerpf(h00, h10, ax), lerpf(h01, h11, ax), az) - 5000.0) * 0.01


func bid_at(x: float, z: float) -> int:
	if coast != null and (x > 960.0 or x < -960.0 or z > 960.0 or z < -960.0):
		return 0
	return bid.decode_u16(_idx(x, z) * 2)


## 像素坐标直接取楼号（越界 = 0）
func bid_px(i: int, j: int) -> int:
	if i < 0 or j < 0 or i >= n or j >= n:
		return 0
	return bid.decode_u16((j * n + i) * 2)


func land_at(x: float, z: float) -> int:
	if coast != null and (x > 960.0 or x < -960.0 or z > 960.0 or z < -960.0):
		return 3
	return ground[_idx(x, z) * ground_stride]


func road_cov(x: float, z: float) -> float:
	if coast != null and (x > 960.0 or x < -960.0 or z > 960.0 or z < -960.0):
		return 0.0
	return float(ground[_idx(x, z) * ground_stride + 1]) / 255.0


func is_core(b: int) -> bool:
	return b > 0 and b < count and b_core[b] == 1


func props() -> Dictionary:
	return meta.get("props", {})


# ---------- PF-89 进图内存（网页 wasm 堆只涨不缩：进图峰值定了堆的容量，常驻定了元气弹还剩多少余量）----------

## --pf89-baseline 关掉 PF-89 全部改动；--pf89-baseline-<项> 只关一项（gmap / ground / props / mirror / trim）
static func pf89_base(item: String) -> bool:
	var args := OS.get_cmdline_user_args()
	# 总开关与单项对照需共用PF-89 的取值。
	return PerfFlags.baseline("PF-89", args) or args.has("--pf89-baseline-" + item)


## 某类摆点原来有几条（放掉以后从 prop_counts 取）
func prop_count(kind: String) -> int:
	# 精简表省去标线行，烘焙漆仍须按完整表原条数核对。
	if pf89b_compact_meta and (kind == "stripes" or kind == "dashes"):
		return int(meta["counts"][kind])
	if prop_counts.has(kind):
		return int(prop_counts[kind])
	var list: Variant = props().get(kind)
	return (list as Array).size() if list is Array else 0


## 道具全部建完后调（city_world.setup）：meta.json 的摆点表（stripes / dashes 各 2 万多行，加树、灯、广告牌、屋顶等，
## 约 36.8 万个 JSON 节点、每行一个 Array 和若干 Variant）此后没有人再读，放掉，只留 elevated（145 行，高架落脚已建好，
## pf55i 截图对照还读）。道具的实例、点位、破坏索引都在 city_props.gd 自己的结构里，不受影响。
## 留着不放：--pf89-baseline(-props)、--pf89-keep-props，或正在跑 pf55_city_load_check（它在加载后逐类核对条数）。
func release_bulk_props() -> bool:
	var pr: Variant = meta.get("props")
	if not pr is Dictionary or not prop_counts.is_empty() or pf89_base("props") \
			or OS.get_cmdline_user_args().has("--pf89-keep-props") or " ".join(OS.get_cmdline_args()).contains("pf55_city_load_check"):
		return false
	var keep := {}
	for kind: String in (pr as Dictionary):
		var list: Variant = pr[kind]
		prop_counts[kind] = (list as Array).size() if list is Array else 0
	if (pr as Dictionary).has("elevated"):
		keep["elevated"] = pr["elevated"]
	meta["props"] = keep
	# 道具完成后路漆与标线回退均已结束，之后仅按保留的高架表和计数查询。
	if _discard_file.is_valid():
		_discard_file.call("data/" + PAINT_FILE)
		_discard_file.call("data/" + META_FILE)
	return true


## PF-114：分区在内存里修改过的距离不能从包中还原，只有这类图和无分层源的旧包需要额外保存实际 B。
func _patches_ground() -> bool:
	return preload("res://scripts/city_ext/ce_zones.gd").enabled()


func _can_restore_ground() -> bool:
	return layered_grid and _grid_sizes.size() == 4 and not _patches_ground()


## 输入是已经不再使用的四通道缓冲。向前移动后用原生格式转换提取 B，末尾只补被丢弃的通道。
func _extract_ground_b(bytes: PackedByteArray, shift: int) -> void:
	for _k in shift:
		bytes.remove_at(0)
		bytes.append(0)
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, bytes)
	img.convert(Image.FORMAT_R8)
	_ground_b = img.get_data()


## 只有点表不可用、主动重扫或离线出表才会问距离。尚未上传时直接读 GB，否则按需只重读地面层一次。
func ground_clear_byte(index: int) -> int:
	if ground_stride == 4:
		return ground[index * 4 + 2]
	if _ground_gb != null:
		return _ground_gb.get_data()[index * 2 + 1]
	if _ground_b.is_empty():
		if _ground_b_failed:
			return -1
		# 贴图上传后文件一般已关闭。若仍在加载，沿用现有分层文件，不能抢先关闭后续地类层。
		var reopen := _grid == null and _grid_whole.is_empty()
		if reopen and not _open_grid(false):
			_ground_b_failed = true
			return -1
		var rgba := _read_layer(2)
		if reopen:
			_grid = null
		if rgba.is_empty():
			_ground_b_failed = true
			return -1
		_extract_ground_b(rgba, 2)
	return _ground_b[index]


## 旧包和贴图对照上传完再压，保留地类、覆盖率和不可从磁盘还原的离楼距离。
## 不压：--pf89-baseline(-ground)、--city-look（city_boot 的取景工具按 4 字节步长直接读 ground）。
func compact_ground() -> bool:
	# CityWorld.setup 在整张地面网格读取成功、局部文件句柄释放后才走这里。
	# 分区关闭时仍可能重开第 2 层以恢复距离，只有地类已上传且距离副本实际存在才回收分层源。
	if _discard_file.is_valid() and layered_grid and _grid == null and _grid_whole.is_empty():
		_discard_file.call("data/ground_mesh.bin")
		if _ground_b.size() == n * n:
			_discard_file.call("data/grid_layers.bin")
	if ground_stride != 4 or ground.size() != n * n * 4 or pf89_base("ground") or OS.get_cmdline_user_args().has("--city-look"):
		return false
	var rgba := ground
	ground = PackedByteArray()
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, rgba)
	img.convert(Image.FORMAT_RG8)
	ground = img.get_data()
	ground_stride = 2
	if not _can_restore_ground():
		_extract_ground_b(rgba, 2)
	return true


## PF-89（与 PF-55n 的 gmap 段配合）：一次做两件事，给 _build_ground 新路径用——
##   1. CPU 查询栅格压成 RG8（R 地类 / G 路面覆盖率，同 compact_ground）；
##   2. 原 RGBA8 缓冲原地左移一个字节、末尾补 0，再转 RG8：每像素得到 (G, B)，和 PF-55n 的「slice(1) + append(0) + 转 RG8」逐字节相同。
## PF-55n 原写法：slice(1) 先拷一份 16 MB，append(0) 超出容量又按 1.5 倍重分配成 24 MB（重分配那一下新旧并存），
## 加上 d.ground 本身和转出的 8 MB，「地表贴图」这一段 wasm 临时峰值约 16 + 24(+16) + 8 MB。
## 这里不另拷：先转出 CPU 用的 8 MB，再在原缓冲上原地移位（引用计数为 1，remove_at 原地搬移、append 不超容量），
## 峰值约 16 + 8 + 8 = 32 MB，常驻 ground 直接是 8 MB。返回 RG8 的 Image（gmap 用）；条件不满足返回 null，调用方走原写法。
func take_ground_gb() -> Image:
	# 压缩提前后，第一次上传只转交引用；不能再次把 RG 当作 RGBA 移位。
	if _ground_gb != null:
		var prepared := _ground_gb
		_ground_gb = null
		return prepared
	if ground_stride != 4 or ground.size() != n * n * 4 or pf89_base("gmap") or pf89_base("ground") \
			or OS.get_cmdline_user_args().has("--city-look"):
		return null
	var rgba := ground
	ground = PackedByteArray()
	var cpu := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, rgba)
	cpu.convert(Image.FORMAT_RG8)          # (R, G)：新分配 8 MB，Image 放开对 rgba 的引用
	ground = cpu.get_data()
	cpu = null
	ground_stride = 2
	rgba.remove_at(0)                       # 只有 rgba 持有：原地前移一个字节，不分配
	rgba.append(0)                          # 还在原容量内，不重分配
	var gb := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, rgba)
	gb.convert(Image.FORMAT_RG8)
	if not _can_restore_ground():
		# 此时已移动过一字节，再移一字节就是修改后的 B，不能回到未打分区补丁的原图。
		_extract_ground_b(rgba, 1)
	return gb


# ---------- PF-52b 路面漆矢量贴图 ----------

const PAINT_FILE := "road_paint.bin"
const PAINT_MAX_TYPES := 8


## 读 city_bake.py 烘的 road_paint.bin（CRP1，格式见 write_road_paint）。返回空字典 = 没烘（旧包）、坏了，
## 或者条数和 meta.json 的 stripes / dashes 对不上（摆点重烘了、漆没跟着重烘）——调用方就照旧建实例，画面不会少漆。
## 成功返回 {index: Image(RGBA8), data: Image(RGBAH), cell, grid, span, data_w, entries, max_count, sizes: PackedVector2Array}
func load_road_paint() -> Dictionary:
	var path := package_dir + PAINT_FILE
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 52 or f.get_buffer(4).get_string_from_ascii() != "CRP1":
		push_warning("[city] %s 缺失或版本不对，路面漆退回实例" % PAINT_FILE)
		return {}
	var n_stripes := f.get_32()
	var n_dashes := f.get_32()
	# PF-89：摆点表放掉以后也按原条数核对
	if n_stripes != prop_count("stripes") or n_dashes != prop_count("dashes"):
		push_warning("[city] %s 的条数和 meta.json 对不上（要重跑 city_bake.py --bake-paint），路面漆退回实例" % PAINT_FILE)
		return {}
	var cell := f.get_float()
	var grid := f.get_32()
	var span := f.get_float()
	var data_w := f.get_32()
	var data_h := f.get_32()
	var entries := f.get_32()
	var max_count := f.get_32()
	var n_types := f.get_32()
	var paint_per := float(meta.get("period", period)) if coast != null else period      # 接了海岸后 period 已归零，漆还是按原来那一格烘的
	var span_ok := absf(span * 2.0 - paint_per) < 0.01 if paint_per > 0.0 else absf(span - float(half)) < 0.01
	if cell <= 0.0 or grid <= 0 or not span_ok or absf(float(grid) * cell - span * 2.0) > 0.01 			or data_w <= 0 or data_h <= 0 or entries > data_w * data_h or n_types < 1 or n_types > PAINT_MAX_TYPES:
		push_warning("[city] %s 头部参数不对，路面漆退回实例" % PAINT_FILE)
		return {}
	var sizes := PackedVector2Array()
	for i in n_types:
		var hx := f.get_float()
		sizes.append(Vector2(hx, f.get_float()))
	var index_len := f.get_32()
	var data_len := f.get_32()
	if f.get_position() + index_len + data_len != f.get_length():
		push_warning("[city] %s 大小不对，路面漆退回实例" % PAINT_FILE)
		return {}
	var index := f.get_buffer(index_len).decompress(grid * grid * 4, FileAccess.COMPRESSION_GZIP)
	var data := f.get_buffer(data_len).decompress(data_w * data_h * 8, FileAccess.COMPRESSION_GZIP)
	if index.size() != grid * grid * 4 or data.size() != data_w * data_h * 8:
		push_warning("[city] %s 解压大小不对，路面漆退回实例" % PAINT_FILE)
		return {}
	return {
		"index": Image.create_from_data(grid, grid, false, Image.FORMAT_RGBA8, index),
		"data": Image.create_from_data(data_w, data_h, false, Image.FORMAT_RGBAH, data),
		"cell": cell, "grid": grid, "span": span, "data_w": data_w, "entries": entries,
		"max_count": max_count, "sizes": sizes, "file_bytes": f.get_length(),
	}
