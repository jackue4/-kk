extends RefCounted
## VH-01 载具 · 脚下是公路还是草地（0 = 铺装路面，1 = 草地 / 泥地）。城里问地类图；城外（海岸、盘山）按离哪条公路的中心线多远算，
## 路线表进图黑场里从 coast.bin 读一次。没有这些数据的图一律算公路。故意不写 class_name。

const CELL := 12.0
const GREEN := 3               # city_data 的地类编号：草地

var level: Node3D
var _data: Object
var _grid := {}                # 12 米格 → [x, z, 半宽, …]
var _coast := false


func setup(lv: Node3D) -> void:
	level = lv
	var d: Variant = lv.get("data")
	_data = d if d is Object and (d as Object).has_method("land_at") else null
	if _data == null or lv.get("coast") == null:
		return
	var f := FileAccess.open(str(_data.get("package_dir")) + "coast.bin", FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "CST1":
		return
	var ln := f.get_32()
	var h: Variant = JSON.parse_string(f.get_buffer(ln).get_string_from_utf8())
	if not h is Dictionary:
		return
	var roads: Dictionary = (h as Dictionary).get("roads", {})
	for b: Array in (h as Dictionary)["blocks"]:
		var nm := str(b[0]).trim_prefix("road.")
		if not str(b[0]).begins_with("road.") or not roads.has(nm):
			continue
		f.seek(8 + ln + int(b[1]))
		var pts := f.get_buffer(int(b[2])).decompress(int(b[3]), FileAccess.COMPRESSION_GZIP).to_vector3_array()
		var hw := float((roads[nm] as Dictionary)["w"]) * 0.5 + 2.6      # 算上路肩
		for i in range(0, pts.size(), 2):
			var k := Vector2i(floori(pts[i].x / CELL), floori(pts[i].z / CELL))
			var a: PackedFloat32Array = _grid.get(k, PackedFloat32Array())
			a.append_array(PackedFloat32Array([pts[i].x, pts[i].z, hw]))
			_grid[k] = a
	_coast = not _grid.is_empty()


func at(p: Vector3) -> float:
	if _data == null:
		return 0.0
	if maxf(absf(p.x), absf(p.z)) < 958.0:
		return 1.0 if int(_data.call("land_at", p.x, p.z)) == GREEN else 0.0
	if not _coast:
		return 0.0
	var k := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for j in range(-1, 2):
		for i in range(-1, 2):
			var a: Variant = _grid.get(k + Vector2i(i, j))
			if a == null:
				continue
			var q: PackedFloat32Array = a
			for n in range(0, q.size(), 3):
				var dx := q[n] - p.x
				var dz := q[n + 1] - p.z
				if dx * dx + dz * dz < q[n + 2] * q[n + 2]:
					return 0.0
	return 1.0
