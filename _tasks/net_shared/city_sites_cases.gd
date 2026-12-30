extends SceneTree
## 独立采样实际 CityWorld、CityGeo 的查询，验证樱丘和新城不依赖建模阶段挂接。
const Offline := preload("res://_tasks/net_shared/city_effective.gd")
const Level := preload("res://scripts/city/city_level.gd")
const Geo := preload("res://scripts/city_raid/city_geo.gd")
const Train := preload("res://scripts/city_coast/co_train.gd")
const McData := preload("res://scripts/city_machi/mc_data.gd")
var rows := []


func _initialize() -> void:
	_run.call_deferred()


func _sample(lv: Level, geo: Geo, x: float, z: float, y: float, tag: String) -> void:
	var w := lv.world
	var d := lv.data
	var open := geo.open_at(x, z)
	var p := Vector3(x, y, z)
	# 盒内用 Vector3 单精度实际点，其他接口仍按独立坐标传参，避免在边界错用取整。
	rows.append([tag, x, z, y, d.land_at(x, z), d.bid_at(x, z), d.height(x, z),
			w.solid_h(x, z, y + 1.6), w.solid_ceil(x, z, y), w.solid_at(p), w.solid_any(x, z, 0.42),
			open.x if is_finite(open.x) else null, open.y])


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
	var env := await Offline.offline_geo(self)
	if env.is_empty():
		quit(1)
		return
	var lv: Level = env["level"]
	var geo: Geo = env["geo"]
	geo.wild._mark()
	# 真实世界的 solid_any 还会扫动态列车，双方必须固定到同一毫秒才能比对。
	var train := Train.new()
	if not train.setup_collision(lv.world.coast):
		train.free()
		lv.free()
		quit(1)
		return
	train.sample_collision(0.0)
	for site: McData in [lv.machi, lv.world.up_sites]:
		var name := "mc" if site == lv.machi else "cu"
		var v := site._s
		for i in range(0, v.size(), 9 * 13):
			var x := v[i]
			var z := v[i + 1]
			var base := v[i + 8]
			var top := (v[i + 6] + v[i + 7]) * 0.5
			_sample(lv, geo, x, z, base - 2.0, name + "-under")
			_sample(lv, geo, x, z, (base + top) * 0.5, name + "-inside")
			_sample(lv, geo, x, z, top + 0.1, name + "-above")
			var side := v[i + 5] + 0.05
			_sample(lv, geo, x - v[i + 3] * side, z + v[i + 2] * side, (base + top) * 0.5, name + "-edge")
	for b in [657, 658]:
		var box := lv.data.b_box
		for j in range(box[b * 4 + 1], box[b * 4 + 3] + 1, 4):
			for i in range(box[b * 4], box[b * 4 + 2] + 1, 4):
				_sample(lv, geo, float(i) - 1023.5, float(j) - 1023.5, lv.data.b_top[b] - 1.0, "cleared")
	# 覆盖盒间空地和城外占用图，防止把整个街区或整岛一律禁放也通过碰撞对照。
	for r: Rect2i in [Rect2i(-130, 210, 260, 448), Rect2i(980, -712, 960, 976)]:
		for z in range(r.position.y, r.end.y, 23):
			for x in range(r.position.x, r.end.x, 19):
				_sample(lv, geo, x, z, lv.ground(x, z) + 0.5, "grid")
	train.free()
	lv.free()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		quit(1)
		return
	f.store_string(JSON.stringify(rows, "", true, true) + "\r\n")
	f.close()
	print("SV37 samples=", rows.size())
	quit(0)
