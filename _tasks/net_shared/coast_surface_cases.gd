extends SceneTree
## 使用客户端实际查询采样，防止服务端和导出工具复用同一套错误的高度或旋转计算。
const CoData := preload("res://scripts/city_coast/co_data.gd")
const Train := preload("res://scripts/city_coast/co_train.gd")
var data := CoData.new()
var rows := []


func take(x: float, z: float, y: float, tag: String) -> void:
	var p := Vector3(x, y, z)
	rows.append([p.x, p.z, p.y, data.height(p.x, p.z), data.solid_h(p.x, p.z, p.y + 1.6),
			data.solid_ceil(p.x, p.z, p.y), data.solid_box_at(p), tag])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0].replace("\\", "/").simplify_path() if args.size() == 1 else ""
	if not path.is_absolute_path() or not path.ends_with(".json") or FileAccess.file_exists(path) \
			or path.contains("://") or ProjectSettings.localize_path(path).begins_with("res://"):
		quit(1)
		return
	var train := Train.new()
	if not data.open("res://content/map_shibuya/data/coast.bin") or not train.setup_collision(data):
		train.free()
		quit(1)
		return
	train.sample_collision(12.345)
	for x in [-2010.0, -1350.25, -960.25, -960.0, 960.0, 960.25, 1854.75, 2010.0]:
		for z in range(-2010, 2011, 67):
			take(x, z, data.height(x, z), "edge")
	# 桥面两端有坡度。额外检查桥板下方，区分“顶板”和“可站的高处”。
	var s: PackedFloat32Array = data._s
	for i in range(0, s.size(), maxi(1, s.size() / 2700) * 9):
		for f in [-0.77, 0.69]:
			var u: float = s[i + 4] * f
			var top := lerpf(s[i + 6], s[i + 7], f * 0.5 + 0.5)
			for y in [s[i + 8] - 2.0, (top + s[i + 8]) * 0.5, top + 0.2]:
				take(s[i] + u * s[i + 2], s[i + 1] + u * s[i + 3], y, "deck")
	for t: Array in data._tun:
		var n := 0
		for i in range(0, int(t[2]) * int(t[3]), 3):
			var x: float = (int(t[0]) + i % int(t[2])) * 2.0 - 2047.5
			var z: float = (int(t[1]) + int(i / int(t[2]))) * 2.0 - 2047.25
			var pair := data._lid(x, z)
			if pair.x < -1e6:
				continue
			for y in [pair.y - 2.0, (pair.x + pair.y) * 0.5, pair.x + 0.2]:
				take(x, z, y, "tunnel")
			n += 1
			if n >= 120:
				break
		if not n:
			train.free()
			quit(2)
			return
	train.free()
	data.close()
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		quit(3)
		return
	out.store_string(JSON.stringify(rows, "", true, true) + "\r\n")
	out.close()
	print("SV36 surface rows=", rows.size())
	quit(0)
