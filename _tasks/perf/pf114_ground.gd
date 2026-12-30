extends SceneTree
## PF-114：不建整关、不写点表。与原始 RGBA 层逐像素对照，再走实际点表和清缓存回退。
## --headless --path 游戏源码 --script res://_tasks/perf/pf114_ground.gd
const CityData := preload("res://scripts/city/city_data.gd")
const CityGeo := preload("res://scripts/city_raid/city_geo.gd")
const Lib := preload("res://_tasks/net_shared/map_points_lib.gd")
const Points := preload("res://scripts/raid_kit/rk_points.gd")
const RkGeo := preload("res://scripts/raid_kit/rk_geo.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var env: Dictionary = await Lib.offline_geo(self, "city", true)
	if env.is_empty():
		printerr("PF114 FAIL 无法读取涩谷地图")
		quit(1)
		return
	var level: Node3D = env["level"]
	var data: CityData = level.get("data")
	var error := _verify(data, env["geo"])
	RkGeo._pts_cache.clear()
	level.free()
	if not error.is_empty():
		printerr("PF114 FAIL ", error)
		quit(1)
		return
	print("PF114 PASS")
	quit()


# 独立从 CSG2 取原层，只给此探针作基准。对照输入不计作运行时峰值。
func _verify(data: CityData, geo: CityGeo) -> String:
	var nn := data.n * data.n
	if not data.layered_grid or data.ground_stride != 2 or data.ground.size() != nn * 2:
		return "读完未压缩，必须用默认分层包，无对照开关"
	if data._ground_gb == null or not data._ground_b.is_empty():
		return "预备贴图缺失或离楼距离提前常驻"
	var src := data._read_layer(2)
	if src.size() != nn * 4 or data.ground_clear_byte(nn - 1) != src[nn * 4 - 2]:
		return "上传前末像素错误"
	var gb := data.take_ground_gb()
	if gb == null or gb.get_format() != Image.FORMAT_RG8 or data.take_ground_gb() != null or data.compact_ground():
		return "GB 未正确移交或重复压缩"
	var upload := gb.get_data()
	var cpu := data.ground
	if upload.size() != nn * 2 or data.take_ground_classes().size() != nn:
		return "上传数据尺寸错误"
	for i in nn:
		var a := i * 4
		var b := i * 2
		if cpu[b] != src[a] or cpu[b + 1] != src[a + 1] or upload[b] != src[a + 1] or upload[b + 1] != src[a + 2]:
			return "地表第 %d 像素 R/G 或 G/B 不等" % i
	RkGeo._pts_cache.clear()
	if not Points.prime(geo) or Points.last != "table":
		return "未真正命中静态点表"
	var table := Lib.collect(geo)
	if not data._ground_b.is_empty() or data._ground_gb != null:
		return "点表命中后仍持有额外 B 或 GB"
	print("PF114 地表像素=", nn, " RG=", cpu.size(), " GB=", upload.size(),
			" 正常 CPU 地面层=", data.ground.size(), " 数据加载毫秒=", data.load_ms)
	# 缺表时用真实的 open_at 重扫，地类文件已关，必须能重新读出同一张图的 B。
	RkGeo._pts_cache.clear()
	var scan := Lib.collect(geo)
	if data._ground_b.size() != nn or data.ground_clear_byte(nn - 1) != src[nn * 4 - 2]:
		return "回退未还原单通道 B 或末像素错误"
	for i in nn:
		if data._ground_b[i] != src[4 * i + 2]:
			return "离楼距离第 %d 像素不同" % i
	var diff := Lib.diff_all(table, scan)
	if not diff.is_empty():
		return "点表和重扫不同 " + "；".join(diff)
	print("PF114 缺表 B=", data._ground_b.size(), " 出生=", scan["spawns"].size(), " 撤离=", scan["gates"].size(),
			" 搜点=", scan["sites"].size(), " 营地=", scan["camps"].size())
	return _verify_small()


# 用非对称字节验证无文件的临时图，特别是末像素和 CE-01 在内存里改过的距离。
func _verify_small() -> String:
	for direct: bool in [true, false]:
		var d := CityData.new()
		d.n = 2
		d.half = 1
		d.ground = PackedByteArray([1, 2, 3, 4, 9, 8, 7, 6, 10, 11, 12, 13, 14, 15, 252, 17])
		if direct:
			if d.take_ground_gb() == null:
				return "原地拆层失败"
		elif not d.compact_ground():
			return "旧包压缩失败"
		if d.ground_clear_byte(3) != 252 or d.ground_clear_byte(0) != 3 or d.land_at(0, 0) != 14 or d.road_cov(0, 0) != 15.0 / 255.0:
			return "内存修改后的地类、覆盖或离楼距离不等"
		# 真实循环地图会把末像素折回格内。这里关掉循环，让 open_at 确实走到最后一个下标。
		d.bid.resize(8)
		d.bid.fill(0)
		d.terr.resize(8)
		d.terr.fill(0)
		var level := Lib.Shibuya.PointsLevel.new()
		level.data = d
		level.world = Lib.Shibuya.CityWorld.new()
		level.world.d = d
		level.add_child(level.world)
		var geo := CityGeo.new(level)
		var hit := geo.open_at(0.0, 0.0)
		var miss := geo.open_at(-1.0, -1.0)
		level.free()
		if hit != Vector2(-50.0, 252.0 / 32.0) or miss.x != -INF:
			return "首末像素空地判定不等"
	return ""
