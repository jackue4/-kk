extends SceneTree
## 只生成独立验收样本，不进地图包。以真实查询入口记录墙线两侧、分区角点和坡面。
const Offline := preload("res://_tasks/net_shared/city_effective.gd")
const Effective := preload("res://scripts/city/city_effective.gd")
const CityLevel := preload("res://scripts/city/city_level.gd")
const Zones := preload("res://scripts/city_ext/ce_zones.gd")
const McData := preload("res://scripts/city_machi/mc_data.gd")

var rows := []
var walls := []


func _initialize() -> void:
	_run.call_deferred()


func _sample(lv: CityLevel, x: float, z: float) -> void:
	var d := lv.data
	var k := d._idx(x, z)
	var b := d.bid_at(x, z)
	rows.append([x, z, b, d.ground_clear_byte(k), lv.ground(x, z), lv.floor_at(x, z)])


func _wall(lv: CityLevel, from: Vector2i, to: Vector2i, b: int) -> bool:
	var d := lv.data
	if d.bid_px(from.x, from.y) != 0 or d.bid_px(to.x, to.y) != b or not d.is_core(b):
		return false
	var x := float(from.x - d.half) + 0.5
	var z := float(from.y - d.half) + 0.5
	var tx := float(to.x - d.half) + 0.5
	var tz := float(to.y - d.half) + 0.5
	var y := d.b_top[b] - 2.0
	var outside := Vector3(x, y, z)
	var inside := Vector3(tx, y, tz)
	var w := lv.world
	if w.solid_at(outside) or not w.solid_at(inside) or y < maxf(d.height(x, z), d.height(tx, tz)) + 3.0:
		return false
	# 同一列按房间截断高坍塌再恢复，便于验证被清空的墙线不会重新变成挡墙。
	var previous := w.cut[b]
	w.cut[b] = d.b_base[b]
	var open := not w.solid_at(inside)
	w.cut[b] = previous
	if not open or not w.solid_at(inside):
		return false
	_sample(lv, x, z)
	_sample(lv, tx, tz)
	walls.append([x, z, tx, tz, y, b])
	return true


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
	var lv: CityLevel = env["level"]
	var d := lv.data
	var twice := await Effective.apply(d, self)
	if not twice.is_empty():
		lv.free()
		quit(1)
		return
	for zone: Dictionary in Zones.DISTRICTS:
		var r: Rect2 = zone["rect"]
		for x: float in [r.position.x, r.end.x]:
			for z: float in [r.position.y, r.end.y]:
				for dx: float in [-0.5, 0.0, 0.5]:
					for dz: float in [-0.5, 0.0, 0.5]:
						_sample(lv, x + dx, z + dz)
		for i in range(-1, int(r.size.x) + 2):
			_sample(lv, r.position.x + i + 0.25, r.get_center().y + 0.75)
	var hr: McData = d.get_meta("hero")
	var pixels := hr.block("trim.px").to_int32_array()
	var seen := {}
	for i in range(0, pixels.size(), 2):
		var b := pixels[i + 1]
		if seen.has(b):
			continue
		var p := Vector2i(pixels[i] % d.n, pixels[i] / d.n)
		for off: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if _wall(lv, p, p + off, b):
				seen[b] = true
				break
	lv.free()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null or walls.is_empty():
		quit(1)
		return
	f.store_string(JSON.stringify({"rows": rows, "walls": walls}, "", true, true) + "\r\n")
	f.close()
	print("SV35 samples=", rows.size(), " walls=", walls.size(), " duplicate=rejected")
	quit(0)
