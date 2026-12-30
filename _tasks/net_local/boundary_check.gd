extends SceneTree
## 实测联机地形参数和 GDScript 单精度落点，交给服务端逐轴反算预算。
const Motion := preload("res://scripts/net_v2/motion.gd")
const Effective := preload("res://_tasks/net_shared/city_effective.gd")
const CITY := [[0,0], [-0.25,0.75], [-512,-512], [-100.5,293.75], [187.125,-256.375], [511.875,511.75],
		[512,512], [799.5,-471.25], [960,0], [-830,62.125], [-1950.25,-1148], [4399,6302], [-9999,-8888],
		[959.5,-959.75], [-960.5,960.25], [959.875,959.875], [6719.25,-9599.5]]


# 用真实 SceneTree 调度验证预测落在人物与地形之间，断线换轮和受击没有重复折算。
class Walker extends Player:
	func _ready() -> void:
		pass

	func _process(_dt: float) -> void:
		global_position += Vector3(4.0, 1.0, 0.5)


class Terrain extends Node:
	var walker: Walker
	var observed := Vector3.ZERO
	func _process(_dt: float) -> void:
		observed = walker.global_position


func _live() -> bool:
	var motion := Motion.new()
	var walker := Walker.new()
	var terrain := Terrain.new()
	terrain.walker = walker
	terrain.process_priority = 10
	var wall := Motion.Wall.new()
	wall.name = "RoomWall"
	wall.low = Vector2(-492, -492)
	wall.high = Vector2(492, 492)
	wall.process_priority = 5
	terrain.add_child(wall)
	walker.cam = CameraRig.new()
	walker.cam.floor_fn = Callable(terrain, "_process")
	root.add_child(walker)
	root.add_child(terrain)
	var ok := true
	await process_frame
	for phase in 4:
		motion.baseline(phase + 1, false, 0)
		motion.set_enabled(phase != 1)
		motion._interval = 1.0
		walker.room_forced = phase == 2
		walker.global_position = Vector3(417, 30, 0)
		motion.step(0.016, null, walker)
		await process_frame
		var want := 421.0 if phase in [1, 2] else Motion.Wall.axis(417, 421, -492, 492)
		ok = ok and terrain.observed == Vector3(want, 31, 0.5)
	walker.cam.cam.free()
	walker.cam.free()
	walker.free()
	terrain.free()
	return ok


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0].replace("\\", "/").simplify_path() if args.size() == 1 else ""
	if not path.is_absolute_path() or not path.ends_with(".json") or FileAccess.file_exists(path) \
			or path.contains("://") or ProjectSettings.localize_path(path).begins_with("res://"):
		quit(1)
		return
	if not await _live():
		printerr("SV34 逐帧预测顺序有误")
		quit(4)
		return
	var rows := []
	for id: String in ["sfgate", "tokyo_tower"]:
		var prefix := "res://scripts/sfgate/sf_" if id == "sfgate" else "res://scripts/tokyo_tower/tt_"
		var level: Node3D = (load(prefix + "level.gd") as GDScript).new()
		var data: RefCounted = (load(prefix + "data.gd") as GDScript).new()
		# 东京范围由类初始化给出，旧金山按真实远层栅格赋值，不创建相机、角色和渲染资源。
		if id == "sfgate":
			var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/map_sfgate/data/meta.json"))
			var far: Dictionary = meta["far"]
			var lo := Vector2(far["x0"], far["z0"])
			data.set("lo", lo)
			data.set("hi", lo + Vector2(far["w"], far["h"]))
		Motion.Wall.install(level, data)
		var wall := level.get_node("RoomWall") as Motion.Wall
		for axis in 2:
			var low := wall.low[axis]
			var high := wall.high[axis]
			for signum: float in [-1.0, 1.0]:
				var edge := low if signum < 0 else high
				for gap: float in [0.0, 0.25, 2.0, 75.0, 149.0, 150.0, 151.0, 180.0]:
					for meters: float in [-18.75, 0.0, 0.54, 1.5, 8.0, 12.5, 18.75, 120.0]:
						var a := edge - gap * signum
						var end := Vector2(Motion.Wall.axis(a, a + signum * meters, low, high), 0.0).x
						var split := a
						for i in 3:
							var step := Vector2(split + signum * meters / 3.0, 0.0).x
							split = Vector2(Motion.Wall.axis(split, step, low, high), 0.0).x
						rows.append([id, axis, low, high, a, signum * meters, end, split])
		level.free()
	# 同时独立复核旧四图样点，防止把涩谷旧循环区的高度错当成当前海岸期望。
	var scene := await Effective.offline_geo(self)
	if scene.is_empty():
		quit(2)
		return
	var lv: Node = scene["level"]
	var d: RefCounted = lv.get("data")
	var city := []
	for p: Array in CITY:
		city.append([p[0], p[1], d.call("height", p[0], p[1])])
	lv.free()
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		quit(3)
		return
	out.store_string(JSON.stringify({"rows":rows, "city":city}, "", true, true) + "\r\n")
	out.close()
	print("SV34 live=4 wall=", rows.size(), " city=", city.size())
	quit(0)
