extends RefCounted
## PF-182 进房提速：涩谷联机房的建场结果离线算好（_tasks/perf/bs4s_room_bake.py），这里只贴回去。
##   data/room_city.bin = EffectiveCity.apply 的结果（地形、楼号、地表、楼表、摆点、补丁报告）和 DK 的占地裁剪图；
##   data/room_mesh.bin = 房间里外圈分区的网格表面，直接交给显存，不再用脚本逐面拼。
## 输入变了、开关动过、文件缺了都返回空，调用方照旧现算。--bs-entry=old 或 PF-182 回退 = 不用。
## 离线几何、端服导出仍走 EffectiveCity 原路，这里不参与。故意不写 class_name。

const CityData := preload("res://scripts/city/city_data.gd")
const CoData := preload("res://scripts/city_coast/co_data.gd")
const McData := preload("res://scripts/city_machi/mc_data.gd")
const PerfFlags := preload("res://scripts/perf_flags.gd")
const CityArt := preload("res://scripts/city_harbor/palette.gd")
const CITY := "room_city.bin"
const MESH := "room_mesh.bin"
const MAGIC := "RBK1"
const VERSION := 1
## 这些脚本决定补丁和网格长什么样。源码在手时逐个核对，改过没重烘就退回现算；导出包由出包检查把关。
const CITY_CODE: Array[String] = ["city/city_effective", "city_ext/ce_zones", "city_ext/ce_patch", "city_machi/mc_patch", "city_hero/hr_patch"]
const MESH_CODE: Array[String] = ["city_ext/ce_zones", "city_ext/ce_mesh", "city_ext/ce_geom", "city_ext/ce_kit", "city_ext/ce_house", "city_ext/ce_shrine",
	"city_ext/ce_take", "city_ext/ce_front", "city_ext/ce_dogen", "city_ext/ce_pocket", "city_ext/ce_far", "city_harbor/distance_mesh", "city_ext/ce_patch",
	"city_ext/ce_build#_cut_ground", "city_machi/mc_build#_cut_ground", "city/city_world_scene#_street_far", "city/city_world_scene#_add_ground_tile"]
## 只看其中几个函数的脚本写成「路径#函数」，别处改动不用重烘
const CO_CODE: Array[String] = ["city_coast/co_build#_roof_spots", "city_coast/co_build#_grass_zone", "city_coast/co_build#_noise"]
## 命令行动过这些分区就不是默认那座城
const TOGGLES: Array[String] = ["--city-districts", "--city-coast", "--city-machi", "--city-hero", "--city-up", "--city-dir"]

var head := {}
var _f: FileAccess
var _base := 0


static func on() -> bool:
	var args := OS.get_cmdline_user_args()
	if PerfFlags.baseline("PF-182", args) or args.has("--bs-entry=old"):
		return false
	for a in args:
		for t in TOGGLES:
			if a.begins_with(t):
				return false
	return true


# ---------- 容器：魔数、头的原长和压后长、头（块表 JSON + var_to_bytes）、各块，都是 ZSTD ----------

func open(path: String, code: Array[String]) -> bool:
	if not FileAccess.file_exists(path):
		return false
	_f = FileAccess.open(path, FileAccess.READ)
	if _f == null or _f.get_length() < 12 or _f.get_buffer(4).get_string_from_ascii() != MAGIC:
		_f = null
		return false
	var raw := _f.get_32()
	var packed := _f.get_32()
	_base = 12 + packed
	if raw <= 0 or raw > 16 << 20 or _base > _f.get_length():
		_f = null
		return false
	var body := _f.get_buffer(packed).decompress(raw, FileAccess.COMPRESSION_ZSTD)
	if body.size() != raw:
		_f = null
		return false
	var at := 4 + body.decode_u32(0)
	var table: Variant = JSON.parse_string(body.slice(4, at).get_string_from_utf8())
	var parsed: Variant = bytes_to_var(body.slice(at))
	if not table is Dictionary or not parsed is Dictionary or int((parsed as Dictionary).get("version", 0)) != VERSION:
		_f = null
		return false
	# 块读到一半才发现缺尾巴就晚了，那时地形已经改了一半，退不回现算。
	for b: Array in (table as Dictionary).values():
		if _base + int(b[0]) + int(b[1]) > _f.get_length():
			_f = null
			return false
	head = parsed
	head["blocks"] = table
	if head["code"] != code_stamp(code):
		push_warning("[city] %s 不是用现在的脚本烘的，这次现算。重烘：python _tasks/perf/bs4s_room_bake.py" % path.get_file())
		_f = null
		return false
	return true


func block(nm: String) -> PackedByteArray:
	var b: Array = (head["blocks"] as Dictionary).get(nm, [])
	if b.is_empty() or _f == null:
		return PackedByteArray()
	_f.seek(_base + int(b[0]))
	return _f.get_buffer(int(b[1])).decompress(int(b[2]), FileAccess.COMPRESSION_ZSTD)


func close() -> void:
	_f = null


## 导出包里脚本是二进制，没有源码可比，返回烘焙时的值等于跳过
func code_stamp(code: Array[String]) -> Dictionary:
	var out := {}
	for k in code:
		var path := "res://scripts/%s.gd" % k.get_slice("#", 0)
		if not FileAccess.file_exists(path):
			return head["code"]
		var text := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
		if k.contains("#"):
			var from := text.find("\nfunc %s(" % k.get_slice("#", 1))
			text = text.substr(from, text.find("\nfunc ", from + 1) - from)
		out[k] = text.md5_text()
	return out


# ---------- 城 ----------

## 输入指纹。用文件原字节和小表，不扫解压后的大数组；全部输入的 SHA-256 由出包检查比
static func stamp(d: CityData) -> Array:
	var out: Array = [d.n, d.count, d.pf89b_compact_meta, str(d.meta.get("pf89b_source_sha256", ""))]
	out.append(hash(FileAccess.get_file_as_bytes(d.package_dir + "grid_layers.bin")))
	out.append(hash(FileAccess.get_file_as_bytes(d.package_dir + "hero.bin")))
	var f := FileAccess.open(d.package_dir + "machi.bin", FileAccess.READ)
	if f == null:
		return []
	f.seek(4)
	out.append(hash(f.get_buffer(f.get_32())))
	out.append(f.get_length())
	for t: PackedByteArray in [d.b_base.to_byte_array(), d.b_top.to_byte_array(), d.b_core, d.b_box.to_byte_array()]:
		out.append(hash(t))
	for t: Dictionary in d.tiles:
		out.append((t["pos"] as PackedVector3Array).size())
		out.append(hash((t["pieces"] as PackedInt32Array).to_byte_array()))
	var pr := d.props()
	for k: String in pr:
		out.append((pr[k] as Array).size())
	return out


## 同 EffectiveCity.apply，返回 {coast, machi, grid}；空 = 没用上，数据还没动过，可以接着走原路
static func apply(d: CityData, tree: SceneTree) -> Dictionary:
	if not on() or d.has_meta("city_patch_started") or d.meta.has("ce") or d.coast != null or d.has_meta("hero") \
			or not d.layered_grid or d.ground_stride != 4 or d.period != 1920.0 or d.n != 2048 or not d.pf89b_compact_meta:
		return {}
	var t0 := Time.get_ticks_usec()
	var me: RefCounted = (load("res://scripts/city/city_baked.gd") as GDScript).new()
	if not me.call("open", d.package_dir + CITY, CITY_CODE):
		return {}
	var h: Dictionary = me.get("head")
	if h["stamp"] != stamp(d):
		push_warning("[city] room_city.bin 和现在的地图数据对不上，这次现算")
		return {}
	await tree.process_frame
	# 三个大件先都打开，缺一个就原样退回，不留半截补丁
	var co := CoData.new()
	if not co.open(d.package_dir + "coast.bin"):
		return {}
	await tree.process_frame
	var mc := McData.new()
	var hr := McData.new()
	if not mc.open(d.package_dir + "machi.bin") or not hr.open(d.package_dir + "hero.bin"):
		return {}
	d.set_meta("city_patch_started", true)
	mc.own = mc.block("own")
	var mr: Array = mc.head["rect"]
	mc.rect = Rect2i(int(mr[0]), int(mr[1]), int(mr[2]), int(mr[3]))
	await tree.process_frame
	me.call("_tables", d, hr)
	await tree.process_frame
	d.terr = paste(d.terr, d, "terr", Image.FORMAT_RG8, h["rects"]["terr"], me.call("block", "terr"))
	d.bid = paste(d.bid, d, "bid", Image.FORMAT_RG8, h["rects"]["bid"], me.call("block", "bid"))
	await tree.process_frame
	d.ground = paste(d.ground, d, "ground", Image.FORMAT_RGBA8, h["rects"]["ground"], me.call("block", "ground"))
	# DK 的裁剪图：核心窗口整块取，非核心楼压在窗口里的那几块换成清过的
	var x0: int = h["grid_from"]
	var w: int = h["grid_size"]
	var grid := Image.create_from_data(d.n, d.n, false, Image.FORMAT_RG8, d.bid).get_region(Rect2i(x0, x0, w, w)).get_data()
	grid = blit(grid, w, Image.FORMAT_RG8, h["rects"]["grid"], me.call("block", "grid"))
	d.coast = co
	var report: Dictionary = h["ce"]
	report["ms"] = float(Time.get_ticks_usec() - t0) / 1000.0
	report["worst_ms"] = 0.0
	d.meta["ce"] = report
	d.set_meta("hero", hr)
	d.set_meta("hero_trim", h["trim"])
	d.set_meta("room_stamp", h["stamp"])
	me.call("close")
	print("[city] 补丁用现成结果：%.0f ms（含让帧）" % float(report["ms"]))
	return {"coast": co, "machi": mc, "grid": grid}


## 大数组先从 CityData 上摘下来再改，免得写时整份复制
static func paste(px: PackedByteArray, d: CityData, key: String, fmt: Image.Format, rects: PackedInt32Array, body: PackedByteArray) -> PackedByteArray:
	d.set(key, PackedByteArray())
	return blit(px, d.n, fmt, rects, body)


static func blit(px: PackedByteArray, w: int, fmt: Image.Format, rects: PackedInt32Array, body: PackedByteArray) -> PackedByteArray:
	var im := Image.create_from_data(w, w, false, fmt, px)
	px = PackedByteArray()
	var unit := 2 if fmt == Image.FORMAT_RG8 else 4
	var at := 0
	for i in range(0, rects.size(), 4):
		var size := Vector2i(rects[i + 2], rects[i + 3])
		var bytes := size.x * size.y * unit
		im.blit_rect(Image.create_from_data(size.x, size.y, false, fmt, body.slice(at, at + bytes)), Rect2i(Vector2i.ZERO, size), Vector2i(rects[i], rects[i + 1]))
		at += bytes
	return im.get_data()


func _tables(d: CityData, hr: McData) -> void:
	# 新加的楼：各列接在后面
	var rows: Dictionary = head["rows"]
	d.b_base.append_array(rows["b_base"])
	d.b_top.append_array(rows["b_top"])
	d.b_floor.append_array(rows["b_floor"])
	d.b_style.append_array(rows["b_style"])
	d.b_col.append_array(rows["b_col"])
	d.b_core.append_array(rows["b_core"])
	d.b_seed.append_array(rows["b_seed"])
	d.b_box.append_array(rows["b_box"])
	d.b_area.append_array(rows["b_area"])
	d.count = d.b_base.size()
	# 楼体网格：挖掉的楼不在保留段里，按段拼
	for cut: Array in head["tiles"]:
		var t: Dictionary = d.tiles[int(cut[0])]
		var keep: PackedInt32Array = cut[1]
		var pos: PackedVector3Array = t["pos"]
		var nrm: PackedVector3Array = t["nrm"]
		var uv2: PackedVector2Array = t["uv2"]
		var np := PackedVector3Array()
		var nn := PackedVector3Array()
		var nu := PackedVector2Array()
		for i in range(0, keep.size(), 2):
			np.append_array(pos.slice(keep[i], keep[i + 1]))
			nn.append_array(nrm.slice(keep[i], keep[i + 1]))
			nu.append_array(uv2.slice(keep[i], keep[i + 1]))
		t["pos"] = np
		t["nrm"] = nn
		t["uv2"] = nu
		if cut.size() > 2:
			t["pieces"] = cut[2]
	# 摆点：同样按保留段拼，新大屏接在后面
	var pr := d.props()
	for k: String in head["props"]:
		var keep: PackedInt32Array = head["props"][k]
		var old: Array = pr[k]
		var kept: Array = []
		for i in range(0, keep.size(), 2):
			kept.append_array(old.slice(keep[i], keep[i + 1]))
		pr[k] = kept
	for row: Variant in hr.head.get("boards", []):
		if row is Array and (row as Array).size() >= 10:
			(pr["boards"] as Array).append(row)


# ---------- 让帧与贴图 ----------

## 房间进图黑幕盖严时每帧最多干多久（微秒），由 city_view 给；0 = 各模块照自己的老节奏。
## 手机让一次帧要搭上整帧的界面和提交，活切得越碎白等越多。
static func slice_us(lv: Object) -> int:
	var v: Variant = lv.get("build_slice_us") if lv != null else null
	return v if v is int else 0


## 建场要用的贴图先一张张读进来，后面各模块取的都是缓存，不会一步里连读好几张。引用由内容票拿着。
## 贴图数组一张就是上百层，读到一半停不下来，所以按这台机器前几张的快慢估，这一帧装不下就先让
static func fetch_art(d: CityData, tree: SceneTree, slice: int) -> void:
	var me: RefCounted = (load("res://scripts/city/city_baked.gd") as GDScript).new()
	if not on() or not d.has_meta("room_stamp") or not me.call("open", d.package_dir + CITY, CITY_CODE):
		return
	var content := tree.root.get_node_or_null("Content")
	var t := Time.get_ticks_usec()
	var pace := 0.0      # 微秒每百万像素
	var worst := 0
	var slow := ""
	for row: Array in (me.get("head") as Dictionary)["art"]:
		if content == null or not ResourceLoader.exists("res://content/map_shibuya/" + str(row[0])):
			continue
		if float(Time.get_ticks_usec() - t) + pace * float(row[2]) > float(slice) and Time.get_ticks_usec() - t > 2000:
			await tree.process_frame
			t = Time.get_ticks_usec()
			if not bool(content.call("is_ready", CityArt.PACK)):      # 等的时候退图了，票已经还掉
				return
		var from := Time.get_ticks_usec()
		CityArt.fetch(content, row[0], row[1])
		var cost := Time.get_ticks_usec() - from
		pace = maxf(pace, float(cost) / maxf(float(row[2]), 0.25))
		if cost > worst:
			worst = cost
			slow = str(row[0]).get_file()
	if Time.get_ticks_usec() - t > 2000:
		await tree.process_frame
	print("[city] 贴图先读完，最慢一张 %s %.0f ms" % [slow, worst / 1000.0])


# ---------- 网格 ----------

## 打开网格库（只有手机档的）。地形不是贴回来的那一份就不用，楼脚会对不上地
static func meshes(d: CityData, mobile: bool) -> RefCounted:
	if not mobile or not on() or not d.has_meta("room_stamp"):
		return null
	var me: RefCounted = (load("res://scripts/city/city_baked.gd") as GDScript).new()
	if not me.call("open", d.package_dir + MESH, MESH_CODE + CO_CODE) or (me.get("head") as Dictionary)["stamp"] != d.get_meta("room_stamp"):
		return null
	return me


## 分区公用件（ce_kit）这次的开关和烘焙时一样才能用现成网格
func fits(kit: RefCounted) -> bool:
	var kind: Dictionary = head["kind"]
	for k: String in kind:
		if kit.get(k) != kind[k]:
			return false
	return true


## 一份现成网格：表面按引擎自己的存法放着，不经过逐顶点打包。mat 空 = 不挂材质
func mesh(nm: String, mat: Material = null) -> ArrayMesh:
	var s: Dictionary = ((head["mesh"] as Dictionary)[nm] as Dictionary).duplicate()
	var body := block(nm)
	var at := 0
	for k: String in ["vertex_data", "attribute_data", "index_data"]:
		if not s.has(k):      # 不带索引的网格
			continue
		var size: int = s[k]
		s[k] = body.slice(at, at + size)
		at += size
	var lods: Array = []
	for l: Array in s.get("lods", []):
		lods.append(l[0])
		lods.append(body.slice(at, at + int(l[1])))
		at += int(l[1])
	if not lods.is_empty():
		s["lods"] = lods
	var m := ArrayMesh.new()
	m.set("_surfaces", [s])
	if mat != null:
		m.surface_set_material(0, mat)
	return m


## 海岸楼顶小件的摆点：{(格 x, 格 z, 种类): 实例表}，次序同现算
func roofs() -> Dictionary:
	var out := {}
	var body := block("co.roofs").to_float32_array()
	var at := 0
	for row: Array in head["roofs"]:
		out[row[0]] = body.slice(at, at + int(row[1]))
		at += int(row[1])
	return out


## 这个 8 米格的顶点，近处有没有 2 米格替它：单格看可见距离，合并的远景网格看顶点里记的格中心（_street_far 的 tag）
static func paired(mi: GeometryInstance3D, arr: Array, i: int) -> bool:
	if mi.visibility_range_begin > 0.0:
		return true
	var uv: Variant = arr[Mesh.ARRAY_TEX_UV]
	return uv != null and (uv as PackedVector2Array).size() > i and (uv as PackedVector2Array)[i].x > 1000.0


## 按烘好的保留段挖原地面，同 ce_build / mc_build 各自的 _cut_ground：索引按段拼，压低的顶点只动那几段。
## 没有这一格，或顶点数、索引数对不上的不动：弱显卡手机的远处地面合得更大（city_world_scene 的 _far_side），名字和内容都不同。
## 处理过的记进 done，调用方看少了就把剩下的照旧现挖。返回去掉的三角形数
static func cut_ground(world: Node, cuts: Dictionary, step: Callable, done: Dictionary) -> int:
	var dropped := 0
	for nm: String in cuts:
		if not is_instance_valid(world):      # 让帧时退了图，地面已经没了
			return dropped
		var mi := world.get_node_or_null(NodePath(nm)) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var cut: Dictionary = cuts[nm]
		var keep: PackedInt32Array = cut["keep"]
		if mi.mesh.surface_get_array_len(0) != int(cut["n"][0]) or mi.mesh.surface_get_array_index_len(0) != int(cut["n"][1]):
			continue
		done[nm] = true
		if keep.is_empty():
			mi.visible = false
			dropped += int(cut["n"][1]) / 3
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var idx := _runs(arr[Mesh.ARRAY_INDEX], keep)
		dropped += (int(cut["n"][1]) - idx.size()) / 3
		arr[Mesh.ARRAY_INDEX] = idx
		var low: PackedInt32Array = cut["low"]
		if not low.is_empty():
			var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var coarse := nm.ends_with("_8")
			for r in range(0, low.size(), 2):
				for i in range(low[r], low[r + 1]):
					pos[i].y -= 1.2 if coarse and paired(mi, arr, i) else .085
			arr[Mesh.ARRAY_VERTEX] = pos
		var lods := {}
		for far: float in cut["lod"]:
			lods[far] = _runs((mi.mesh.get_meta(&"street_joint") as Dictionary)[far], cut["lod"][far])
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods)
		am.surface_set_material(0, mi.mesh.surface_get_material(0))
		mi.mesh = am
		await step.call()
	return dropped


static func _runs(ids: PackedInt32Array, keep: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in range(0, keep.size(), 2):
		out.append_array(ids.slice(keep[i], keep[i + 1]))
	return out
