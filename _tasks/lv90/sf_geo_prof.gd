extends SceneTree
## 旧金山搜打撤几何（scripts/sf_raid/sf_raid_geo.gd）各步用时：只读 SF 数据、不建关卡。
## `--headless --path . -s res://_tasks/lv90/sf_geo_prof.gd`。故意不写 class_name。

const SfData := preload("res://scripts/sfgate/sf_data.gd")
const SfGeo := preload("res://scripts/sf_raid/sf_raid_geo.gd")


class FakeLevel extends Node3D:
	var data: SfData
	func floor_at(x: float, z: float, y := INF) -> float:
		var h := data.height(x, z)
		var below := (maxf(y, h) + 2.0) if y < 1.0e8 else 1.0e9
		return maxf(h, data.solid_h(x, z, below))
	func spawn_point() -> Vector3:
		return Vector3.ZERO


func _initialize() -> void:
	# 地图数据在内容包里，要等 Content 节点进树后才能取路径
	_run.call_deferred()


func _run() -> void:
	var d := SfData.new()
	var t := Time.get_ticks_usec()
	d.load_all()
	print("load %.0f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var lv := FakeLevel.new()
	lv.data = d
	var g: RefCounted = SfGeo.new(lv)
	for f: String in ["_cells", "spawn_points", "lairs", "camp_points", "search_points", "gates", "bake_map"]:
		t = Time.get_ticks_usec()
		var r: Variant = g.call(f)
		print("%-14s %6.0f ms  %s" % [f, (Time.get_ticks_usec() - t) / 1000.0, str((r as Array).size()) if r is Array else str(r)])
	lv.free()
	quit()
