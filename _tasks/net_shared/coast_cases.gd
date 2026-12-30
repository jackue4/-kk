extends SceneTree
## 定点采真实 co_data.dyn。包含整圈换路、停站栏杆开合、运行中观景台和重连跳时。
const CoData := preload("res://scripts/city_coast/co_data.gd")
const Train := preload("res://scripts/city_coast/co_train.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].begins_with("--samples="):
		quit(1)
		return
	var path := args[0].trim_prefix("--samples=").replace("\\", "/").simplify_path()
	if not path.is_absolute_path() or not path.ends_with(".json") or FileAccess.file_exists(path) \
			or path.contains("://") or ProjectSettings.localize_path(path).begins_with("res://"):
		quit(1)
		return
	var data := CoData.new()
	var train := Train.new()
	if not data.open("res://content/map_shibuya/data/coast.bin") or not train.setup_collision(data):
		train.free()
		quit(1)
		return
	var ticks := [0, 1, 12345, 299999, 300000, 599999, 600000, 899999, 900000,
			900001, 18234567, 97345123123, 97345123890, 97345123123]
	# 从运行路径的减速/停站段取边界前后样本，不能只抽样最常见的匀速段。
	var found := {}
	for lap in 80:
		var t := lap * Train.PERIOD
		var route := int(train.state(0, t)[0])
		if found.has(route):
			continue
		found[route] = true
		var segs: Array = train.routes[route]["segs"]
		for k in range(1, segs.size()):
			var depart := roundi((t + float(segs[k][0])) * 1000.0)
			for delta in [-18010, -17990, -9000, -10, 10, 2000]:
				ticks.append(depart + delta)
		if found.size() == Train.ROUTES.size():
			break
	var samples := []
	for ms: int in ticks:
		train.sample_collision(ms * 0.001)
		var boxes := []
		for box: PackedFloat32Array in data.dyn:
			boxes.append(Array(box))
		# 第二节为露天观景厢，验证车厢中心地板能踩，且车顶以上不再被这一层挡住。
		var deck: PackedFloat32Array = data.dyn[1]
		var x := deck[0]
		var z := deck[1]
		var top := data.solid_h(x, z, deck[6] + 0.1)
		var bottom := data.solid_ceil(x, z, deck[7] - 0.1)
		var occupied := data.solid_box_at(Vector3(x, (deck[6] + deck[7]) * 0.5, z))
		samples.append([ms, boxes, top, bottom, occupied])
	var lengths := []
	for route: Dictionary in train.routes:
		lengths.append([route["len"], route["stops"]])
	train.free()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null or found.size() != Train.ROUTES.size():
		quit(1)
		return
	f.store_string(JSON.stringify({"samples": samples, "routes": lengths}, "", true, true) + "\r\n")
	f.close()
	print("SV36 samples=", samples.size(), " routes=", found.size())
	quit(0)
